// CP-605 negative cases for the read-only web projection bridge.
//   1. unknown action   -> POST /api/actions must be refused with action-failed.
//   2. missing field    -> a projection without work_items must degrade (503 projection-degraded).
//   3. stale timestamp  -> an old generated_at must surface projection_stale=true.
// Usage: node web-negative-cases.mjs [--out <dir>]
import { spawn } from "node:child_process";
import { copyFile, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import process from "node:process";

const shellRoot = path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1"));
const repositoryRoot = "F:\\codex";
const evidenceRoot = path.join(repositoryRoot, ".codex", "project", "agent-collaboration-workspace", "cp605-evidence");
const baseProjection = path.join(repositoryRoot, ".codex", "project", "agent-collaboration-workspace", "latest.json");
const token = Array.from({ length: 64 }, () => "0123456789abcdef"[Math.floor(Math.random() * 16)]).join("");
const port = 9890 + Math.floor(Math.random() * 20);

const outIndex = process.argv.indexOf("--out");
const outDir = outIndex >= 0 ? process.argv[outIndex + 1] : evidenceRoot;
const fixtureDir = path.join(outDir, "fixtures");
const results = [];
const record = (name, ok, expected, actual) => results.push({ name, ok, expected, actual });

const delay = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function writeFixture(name, mutate) {
  const projection = JSON.parse(await readFile(baseProjection, "utf8"));
  mutate(projection);
  const target = path.join(fixtureDir, `${name}.json`);
  await writeFile(target, `${JSON.stringify(projection, null, 2)}\n`, "utf8");
  return target;
}

async function startService(workspaceFile) {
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

async function stopService(service) {
  service.child.kill("SIGTERM");
  await delay(300);
  if (!service.child.killed) service.child.kill("SIGKILL");
}

const cookieHeader = { cookie: `gea_web_session=${token}` };

async function request(service, pathname, init = {}) {
  const response = await fetch(`http://127.0.0.1:${port}${pathname}`, {
    ...init,
    headers: { ...cookieHeader, ...(init.headers || {}) },
  });
  const body = await response.json().catch(() => ({}));
  return { status: response.status, body };
}

async function main() {
  await mkdir(fixtureDir, { recursive: true });
  await copyFile(baseProjection, path.join(fixtureDir, "baseline.json"));

  const currentFixture = path.join(fixtureDir, "baseline.json");
  const missingFixture = await writeFixture("missing-field", (projection) => { delete projection.work_items; });
  const staleFixture = await writeFixture("stale-timestamp", (projection) => {
    projection.generated_at = new Date(Date.now() - 2 * 60 * 60 * 1000).toISOString();
  });

  let service = await startService(currentFixture);
  try {
    const unknown = await request(service, "/api/actions", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ action: "NotARealAction" }),
    });
    record(
      "unknown action is refused",
      unknown.status === 502 && unknown.body.status === "action-failed" && /unsupported workspace action/i.test(String(unknown.body.message)),
      "502 action-failed unsupported workspace action",
      { status: unknown.status, body: unknown.body },
    );
    const health = await request(service, "/health");
    record("health stays ready for allowed GET endpoints", health.status === 200 && health.body.status === "ready", "200 ready", health.status);
  } finally {
    await stopService(service);
  }

  service = await startService(missingFixture);
  try {
    const degraded = await request(service, "/api/workspace");
    record(
      "missing work_items degrades the projection",
      degraded.status === 503 && degraded.body.status === "projection-degraded" && Array.isArray(degraded.body.missing_fields) && degraded.body.missing_fields.includes("work_items"),
      "503 projection-degraded missing work_items",
      { status: degraded.status, body: degraded.body },
    );
  } finally {
    await stopService(service);
  }

  service = await startService(staleFixture);
  try {
    const stale = await request(service, "/api/workspace");
    record(
      "stale generated_at surfaces projection_stale",
      stale.status === 200 && stale.body.web_bridge && stale.body.web_bridge.projection_stale === true && Number(stale.body.web_bridge.projection_age_seconds) >= 7200,
      "200 projection_stale=true age>=7200",
      { status: stale.status, web_bridge: stale.body.web_bridge },
    );
  } finally {
    await stopService(service);
  }

  const status = results.every((result) => result.ok) ? "passed" : "failed";
  const pack = {
    schema_version: 1,
    model: "agent-collaboration-web-negative-cases",
    generated_at: new Date().toISOString(),
    url: `http://127.0.0.1:${port}/?token=[redacted]`,
    fixture_dir: fixtureDir,
    case_count: results.length,
    failed_count: results.filter((result) => !result.ok).length,
    cases: results,
    status,
  };
  const indexPath = path.join(outDir, "negative-cases.json");
  await writeFile(indexPath, `${JSON.stringify(pack, null, 2)}\n`, "utf8");
  for (const result of results) {
    console.log(`${result.ok ? "PASS" : "FAIL"} ${result.name}`);
    if (!result.ok) console.log(`     expected=${JSON.stringify(result.expected)} actual=${JSON.stringify(result.actual)}`);
  }
  console.log(JSON.stringify({ status, result: indexPath, cases: results.length }));
  if (status !== "passed") process.exitCode = 1;
}

await main();
