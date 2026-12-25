// Capture real Native interaction evidence from the running overlay via CDP.
// Usage: node capture-native-evidence.mjs [port] [initialRoute]
const port = process.argv[2] || "9334";
const initialRoute = process.argv[3] || "/agent-collaboration";

function rpc(ws) {
  let next = 1;
  const pending = new Map();
  ws.addEventListener("message", (event) => {
    const msg = JSON.parse(event.data);
    if (msg.id && pending.has(msg.id)) {
      const { resolve, reject } = pending.get(msg.id);
      pending.delete(msg.id);
      if (msg.error) reject(new Error(msg.error.message));
      else resolve(msg.result);
    }
  });
  return (method, params = {}) =>
    new Promise((resolve, reject) => {
      const id = next++;
      pending.set(id, { resolve, reject });
      ws.send(JSON.stringify({ id, method, params }));
    });
}

async function evaluate(ws, expression) {
  const result = await rpc(ws)("Runtime.evaluate", {
    expression,
    returnByValue: true,
    awaitPromise: true,
  });
  if (result.exceptionDetails) {
    throw new Error(result.exceptionDetails.text || "evaluate failed");
  }
  return result.result?.value;
}

const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = list.find((t) => t.type === "page" && t.url === "app://-/index.html");
if (!page) {
  console.log(JSON.stringify({ ok: false, reason: "native_target_missing", targets: list.map((t) => t.url) }, null, 2));
  process.exit(1);
}

const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((resolve, reject) => {
  ws.addEventListener("open", resolve, { once: true });
  ws.addEventListener("error", reject, { once: true });
});

const title = await evaluate(ws, "document.title");
const hashBefore = await evaluate(ws, "location.hash || location.pathname");
const navigateResult = await evaluate(
  ws,
  `(async () => { try { location.hash = '#${initialRoute}'; return { requested: '#${initialRoute}' }; } catch (e) { return { error: String(e) }; } })()`
);
await new Promise((r) => setTimeout(r, 1200));
const hashAfter = await evaluate(ws, "location.hash || location.pathname");
const nativeMarker = await evaluate(
  ws,
  `(() => { const t = document.body && document.body.innerText || ''; return { hasAgentCollaborationText: /智能体协作工作台|Agent Collaboration/i.test(t), bodyTextSnippet: t.slice(0, 240) }; })()`
);

const evidence = {
  ok: true,
  port: Number(port),
  target_url: page.url,
  title,
  initial_route: initialRoute,
  hash_before: hashBefore,
  hash_after: hashAfter,
  navigation: navigateResult,
  native_marker: nativeMarker,
  captured_at: new Date().toISOString(),
};
console.log(JSON.stringify(evidence, null, 2));
ws.close();
