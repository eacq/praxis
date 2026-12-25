import { spawn } from "node:child_process";
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath, pathToFileURL } from "node:url";

const CHROME = "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe";
const here = dirname(fileURLToPath(import.meta.url));
const uiRoot = resolve(here, "../codex-multica-shell");
const demoUrl = pathToFileURL(join(uiRoot, "ui/dist/index.html")).href;
const workspace = resolve(here, "../../../.codex/project/agent-collaboration-workspace");
const outDir = join(workspace, "cdp-evidence");

async function buildHarness(directory) {
  const projection = JSON.parse(await readFile(join(workspace, "latest.json"), "utf8"));
  const extras = { mcp_servers: projection.mcp_servers || [], error_reports: projection.error_reports || [], vault_file: projection.vault_file || null };
  const source = await readFile(join(here, "harness-native.html"), "utf8");
  // Use the checkout's preview dependencies. Keep projection data out of source and logs.
  const require = createRequire(join(uiRoot, "package.json"));
  const { build } = createRequire(require.resolve("vite/package.json"))("esbuild");
  await build({
    stdin: {
      resolveDir: uiRoot,
      contents: 'window.React=window.b1c=require("react");window.ReactDOM=require("react-dom/client");window.v7=require("react/jsx-runtime")',
    },
    define: { "process.env.NODE_ENV": '"production"' },
    bundle: true, outfile: join(directory, "react-local.js"),
  });
  const values = { __PROJECTION__: projection, __EXTRAS__: extras };
  const harness = source.replace(/__PROJECTION__|__EXTRAS__/g, key => JSON.stringify(values[key]).replaceAll("<", "\\u003c"));
  const page = join(directory, "index.html");
  await copyFile(join(here, "native-page-source.js"), join(directory, "native-page-source.js"));
  await writeFile(page, harness, "utf8");
  return pathToFileURL(page).href;
}

async function launch(userDataDir) {
  const chrome = spawn(CHROME, ["--headless=new", "--disable-background-networking", "--remote-debugging-port=0", `--user-data-dir=${userDataDir}`, "--no-first-run", "--disable-gpu", "--disable-extensions", "about:blank"], { stdio: "ignore" });
  let port = null;
  for (let i = 0; i < 120; i += 1) {
    try { port = Number((await readFile(join(userDataDir, "DevToolsActivePort"), "utf8")).split(/\r?\n/)[0]); if (port) break; } catch { /* wait */ }
    await new Promise((r) => setTimeout(r, 250));
  }
  if (!port) { chrome.kill(); throw new Error("no cdp port"); }
  return { chrome, port };
}

async function connect(port, url) {
  const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  const page = targets.find((t) => t.type === "page");
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => { ws.addEventListener("open", resolve, { once: true }); ws.addEventListener("error", reject, { once: true }); });
  let id = 0;
  const pending = new Map();
  ws.addEventListener("message", (ev) => { const m = JSON.parse(String(ev.data)); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } });
  const send = (method, params = {}) => new Promise((resolve) => { const mid = ++id; pending.set(mid, resolve); ws.send(JSON.stringify({ id: mid, method, params })); });
  await send("Page.enable");
  await send("Runtime.enable");
  await send("Emulation.setDeviceMetricsOverride", { width: 1440, height: 900, deviceScaleFactor: 1, mobile: false });
  await send("Page.addScriptToEvaluateOnNewDocument", { source:
    "window.renderErrors=[];window.addEventListener('error',()=>window.renderErrors.push('error'));window.addEventListener('unhandledrejection',()=>window.renderErrors.push('rejection'))"
  });
  const navigation = await send("Page.navigate", { url });
  if (navigation.error || navigation.result?.errorText) { ws.close(); throw new Error("Local page failed to navigate"); }
  for (let i = 0; i < 100; i += 1) {
    const r = await send("Runtime.evaluate", { expression: `location.href === ${JSON.stringify(url)} && document.readyState === 'complete' && !!document.querySelector('.app-shell')`, returnByValue: true });
    if (r.result?.result?.value) break;
    await new Promise((r2) => setTimeout(r2, 250));
  }
  await new Promise((r) => setTimeout(r, 2500));
  const summary = await send("Runtime.evaluate", {
    expression: `(() => {
      const errors = window.renderErrors || ['missing observer'];
      const workItems = [];
      for (const el of document.querySelectorAll('*')) {
        const t = (el.childNodes.length && [...el.childNodes].some(n => n.nodeType === 3 && n.textContent.includes('工作项'))) ? el.textContent.includes('工作项') : false;
        if (t || (el.className && String(el.className).includes('工作项'))) {
          const r = el.getBoundingClientRect();
          workItems.push({ tag: el.tagName, cls: String(el.className).slice(0, 50), top: Math.round(r.top), bottom: Math.round(r.bottom), height: Math.round(r.height), textLength: el.textContent.length });
        }
      }
      const bottomish = [];
      for (const el of document.querySelectorAll('*')) {
        if (el.children.length === 0) continue;
        const r = el.getBoundingClientRect();
        if (r.bottom > window.innerHeight - 60 && r.bottom < window.innerHeight + 2 && r.width > 120) {
          bottomish.push({ tag: el.tagName, cls: String(el.className).slice(0, 50), top: Math.round(r.top), bottom: Math.round(r.bottom), textLength: el.textContent.length });
        }
      }
      return {
        errors,
        appShell: !!document.querySelector('.app-shell'),
        loader: !!document.querySelector('.workspace-loader'),
        inner: [window.innerWidth, window.innerHeight],
        workItems: workItems.slice(0, 40),
        bottomish: bottomish.slice(0, 30),
        rootChildren: [...document.querySelectorAll('#root, body')].map(e => e.tagName).slice(0, 5),
      };
    })()`,
    returnByValue: true,
  });
  ws.close();
  return { value: summary.result?.result?.value, error: summary.error || null, exception: summary.result?.exceptionDetails || null };
}

const userDataDir = await mkdtemp(join(tmpdir(), "workspace-check-"));
let chrome;
try {
  const nativeUrl = await buildHarness(userDataDir);
  const launched = await launch(userDataDir);
  chrome = launched.chrome;
  const { port } = launched;
  const native = await connect(port, nativeUrl);
  const demo = await connect(port, demoUrl);
  await mkdir(outDir, { recursive: true });
  await writeFile(join(outDir, "render-compare.json"), JSON.stringify({ native, demo }, null, 2));
  for (const [name, result] of Object.entries({ native, demo })) {
    if (result.error || result.exception || !result.value?.appShell || result.value.loader || result.value.errors.length) {
      throw new Error(name + " did not render a healthy local workspace");
    }
    console.log(name + " workspace rendered at " + result.value.inner.join("x"));
  }
} finally {
  chrome?.kill();
  await rm(userDataDir, { recursive: true, force: true }).catch(() => {});
}
