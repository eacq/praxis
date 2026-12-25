// CP-607 negative self-check: the CDP assertion harness must fail a fixture whose
// schema_version is newer than the UI supports (that is the negative case the
// harness is expected to catch). A positive run over the real projection proves
// the four new assertion classes (columns, terminal columns, decision badges,
// inspector evidence surfaces) still pass.
// Usage: node cdp-negative-self-check.mjs [--out <dir>]
import { spawn } from "node:child_process";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import process from "node:process";

const shellRoot = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1"));
const repositoryRoot = "F:\\codex";
const workspaceDir = path.join(repositoryRoot, ".codex", "project", "agent-collaboration-workspace");
const evidenceRoot = path.join(workspaceDir, "cp607-evidence");
const outIndex = process.argv.indexOf("--out");
const outDir = outIndex >= 0 ? process.argv[outIndex + 1] : evidenceRoot;
const fixtureDir = path.join(outDir, "fixtures");
const token = Array.from({ length: 64 }, () => "0123456789abcdef"[Math.floor(Math.random() * 16)]).join("");
const port = 9920 + Math.floor(Math.random() * 20);
const results = [];
const record = (name, ok, expected, actual) => results.push({ name, ok, expected, actual });
const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function startService(workspaceFile) {
  await mkdir(fixtureDir, { recursive: true });
  const noopProjector = path.join(fixtureDir, "noop-projector.ps1");
  await writeFile(noopProjector, "exit 0\n", "utf8");
  const child = spawn("node", ["web-service.mjs"], {
    cwd: shellRoot,
    env: {
      ...process.env,
      GEA_WEB_PORT: String(port),
      GEA_WEB_TOKEN: token,
      GEA_WEB_WORKSPACE: workspaceFile,
      GEA_WEB_PROJECTOR: noopProjector,
      GEA_WEB_REFRESH_MS: "600000",
    },
    stdio: ["ignore", "pipe", "pipe"],
  });
  let stderr = "";
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  for (let attempt = 0; attempt < 60; attempt += 1) {
    await delay(250);
    try {
      const health = await fetch(`http://127.0.0.1:${port}/health`);
      if (health.ok) return { child, stderr: () => stderr };
    } catch { /* keep waiting */ }
  }
  child.kill();
  throw new Error(`web-service did not become ready: ${stderr.trim()}`);
}

function stopService(service) {
  service.child.kill("SIGTERM");
}

function runHarness(url, out) {
  return new Promise((resolve) => {
    const child = spawn("node", ["cdp-field-assert.mjs", url, "--out", out, "--viewport", "1440x900"], { cwd: shellRoot, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => { stdout += chunk; });
    child.stderr.on("data", (chunk) => { stderr += chunk; });
    child.on("exit", (code) => resolve({ code, stdout, stderr }));
  });
}

async function main() {
  await mkdir(path.join(outDir, "positive"), { recursive: true });
  const base = JSON.parse(await readFile(path.join(workspaceDir, "latest.json"), "utf8"));

  // Positive run over the real projection: all assertion classes must pass.
  let service = await startService(path.join(workspaceDir, "latest.json"));
  try {
    const positive = await runHarness(`http://127.0.0.1:${port}/?token=${token}`, path.join(outDir, "positive"));
    const resultFile = path.join(outDir, "positive", "field-assertions-1440x900.json");
    const payload = JSON.parse(await readFile(resultFile, "utf8"));
    const names = payload.checks.map((check) => check.name);
    record("positive run passes", positive.code === 0 && payload.status === "passed", "exit 0 passed", { code: positive.code, status: payload.status });
    const required = [
      "board renders seven workflow columns",
      "terminal workflow columns are present",
      "decision badges render for pending items",
      "inspector exposes evidence surfaces for the selected item",
    ];
    record("four new assertion classes are present", required.every((name) => names.includes(name)), required, names);
    record("four new assertion classes pass", required.every((name) => payload.checks.find((check) => check.name === name)?.ok === true), "all true", payload.checks.filter((check) => required.includes(check.name)));
  } finally {
    stopService(service);
  }

  // Negative run: newer schema_version must make the harness fail.
  const unsupported = { ...base, schema_version: Number(base.schema_version || 3) + 1 };
  const fixtureFile = path.join(fixtureDir, "unsupported-schema.json");
  await writeFile(fixtureFile, `${JSON.stringify(unsupported, null, 2)}\n`, "utf8");
  service = await startService(fixtureFile);
  try {
    const negative = await runHarness(`http://127.0.0.1:${port}/?token=${token}`, path.join(outDir, "negative"));
    const resultFile = path.join(outDir, "negative", "field-assertions-1440x900.json");
    const payload = JSON.parse(await readFile(resultFile, "utf8"));
    const failing = payload.checks.filter((check) => !check.ok).map((check) => check.name);
    record("negative run fails on unsupported schema", negative.code === 1 && payload.status === "failed", "exit 1 failed", { code: negative.code, status: payload.status });
    record("negative run names the schema mismatch", failing.includes("projection schema version is supported"), "projection schema version is supported", failing);
  } finally {
    stopService(service);
  }

  const status = results.every((result) => result.ok) ? "passed" : "failed";
  const pack = {
    schema_version: 1,
    model: "agent-collaboration-cdp-negative-self-check",
    generated_at: new Date().toISOString(),
    fixture_dir: fixtureDir,
    case_count: results.length,
    failed_count: results.filter((result) => !result.ok).length,
    cases: results,
    status,
  };
  const indexPath = path.join(outDir, "negative-self-check.json");
  await writeFile(indexPath, `${JSON.stringify(pack, null, 2)}\n`, "utf8");
  for (const result of results) {
    console.log(`${result.ok ? "PASS" : "FAIL"} ${result.name}`);
    if (!result.ok) console.log(`     expected=${JSON.stringify(result.expected)} actual=${JSON.stringify(result.actual)}`);
  }
  console.log(JSON.stringify({ status, result: indexPath, cases: results.length }));
  if (status !== "passed") process.exitCode = 1;
}

await main();
