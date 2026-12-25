// CP-601: field-level CDP assertions for the Agent Collaboration Workspace web shell.
// Launches headless Chrome, opens the served shell, and compares DOM data-* attributes
// against the /api/workspace projection. Also captures a screenshot for evidence.
//
// Usage: node cdp-field-assert.mjs <url> [--out <dir>] [--viewport 1440x900] [--chrome <path>]

import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdir, writeFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import { resolve } from "node:path";

const CHROME_CANDIDATES = [
  process.env.GEA_CHROME,
  "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
  "C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe",
  "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
].filter(Boolean);

const VALID_STATES = ["ready", "empty", "stale", "degraded", "permission-limit", "restart-required"];
const SUPPORTED_SCHEMA_VERSION = 3;
const STALE_AFTER_MINUTES = 30;

function parseArgs(argv) {
  const args = { url: null, out: null, viewport: "1440x900", chrome: null, cdpPort: null };
  for (let i = 0; i < argv.length; i += 1) {
    const value = argv[i];
    if (value === "--out") args.out = argv[++i];
    else if (value === "--viewport") args.viewport = argv[++i];
    else if (value === "--chrome") args.chrome = argv[++i];
    else if (value === "--cdp-port") args.cdpPort = Number(argv[++i]);
    else if (!value.startsWith("--")) args.url = value;
  }
  return args;
}

function parseViewport(value) {
  const match = /^(\d+)x(\d+)$/.exec(value);
  if (!match) throw new Error(`Invalid viewport: ${value}`);
  return { width: Number(match[1]), height: Number(match[2]) };
}

function chromePath(explicit) {
  if (explicit && existsSync(explicit)) return explicit;
  for (const candidate of CHROME_CANDIDATES) if (candidate && existsSync(candidate)) return candidate;
  throw new Error("No Chrome/Edge binary found; pass --chrome or set GEA_CHROME");
}

function launchChrome(binary) {
  const userDataDir = resolve(process.env.TEMP || ".", `cp601-chrome-${Date.now()}`);
  const child = spawn(binary, [
    "--headless=new",
    "--remote-debugging-port=0",
    `--user-data-dir=${userDataDir}`,
    "--no-first-run",
    "--disable-gpu",
    "--disable-extensions",
    "--no-default-browser-check",
    "--disable-background-networking",
    "about:blank",
  ], { stdio: ["ignore", "ignore", "pipe"] });
  return new Promise((resolvePromise, rejectPromise) => {
    let buffer = "";
    const timer = setTimeout(() => rejectPromise(new Error("Chrome DevTools endpoint timeout")), 20000);
    child.stderr.on("data", (chunk) => {
      buffer += chunk.toString();
      const match = /DevTools listening on (ws:\/\/[^\s]+)/.exec(buffer);
      if (match) {
        clearTimeout(timer);
        resolvePromise({ child, endpoint: match[1] });
      }
    });
    child.on("error", (error) => { clearTimeout(timer); rejectPromise(error); });
  });
}

function cdpClient(endpoint) {
  const socket = new WebSocket(endpoint);
  let nextId = 1;
  const pending = new Map();
  const listeners = new Set();
  const ready = new Promise((resolveReady, rejectReady) => {
    socket.addEventListener("open", () => resolveReady());
    socket.addEventListener("error", (event) => rejectReady(new Error(`CDP socket error: ${event.message || "unknown"}`)));
  });
  socket.addEventListener("message", (event) => {
    const message = JSON.parse(event.data);
    if (message.id && pending.has(message.id)) {
      const { resolveSend, rejectSend } = pending.get(message.id);
      pending.delete(message.id);
      if (message.error) rejectSend(new Error(`${message.error.message} (${message.error.code})`));
      else resolveSend(message.result);
      return;
    }
    for (const listener of listeners) listener(message);
  });
  return {
    ready,
    send(method, params = {}, sessionId) {
      const id = nextId++;
      const payload = { id, method, params };
      if (sessionId) payload.sessionId = sessionId;
      return new Promise((resolveSend, rejectSend) => {
        pending.set(id, { resolveSend, rejectSend });
        socket.send(JSON.stringify(payload));
      });
    },
    waitFor(method, timeoutMs = 15000) {
      return new Promise((resolveWait, rejectWait) => {
        const timer = setTimeout(() => { listeners.delete(listener); rejectWait(new Error(`Timeout waiting for ${method}`)); }, timeoutMs);
        const listener = (message) => {
          if (message.method === method) {
            clearTimeout(timer);
            listeners.delete(listener);
            resolveWait(message.params);
          }
        };
        listeners.add(listener);
      });
    },
    close() { try { socket.close(); } catch { /* ignore */ } },
  };
}

const delay = (ms) => new Promise((resolveDelay) => setTimeout(resolveDelay, ms));

const EVALUATION = `(async () => {
  const response = await fetch("/api/workspace", { cache: "no-store" });
  if (!response.ok) throw new Error("projection fetch failed: " + response.status);
  const projection = await response.json();
  const board = document.querySelector("[data-board-state]");
  const cards = Array.from(document.querySelectorAll("[data-work-item-id]")).map((element) => ({
    id: element.getAttribute("data-work-item-id"),
    status: element.getAttribute("data-machine-status"),
    kind: element.querySelector(".card-kind") ? element.querySelector(".card-kind").getAttribute("data-machine-value") : null,
    pending: Number(element.querySelector("[data-machine-decision-pending]") ? element.querySelector("[data-machine-decision-pending]").getAttribute("data-machine-decision-pending") : 0),
  }));
  const bannerTestIds = [
    "board-stale-banner", "board-degraded-banner", "board-permission-limit-banner",
    "board-restart-required-banner", "board-unknown-fields-notice", "board-empty-state",
  ].filter((testId) => document.querySelector('[data-testid="' + testId + '"]'));
  return {
    projection: {
      schema_version: projection.schema_version,
      generated_at: projection.generated_at,
      status: projection.status,
      interface_policy: projection.interface_policy ? projection.interface_policy.status : null,
      restart_required: Boolean(projection.task_recovery && projection.task_recovery.recovery_signal && projection.task_recovery.recovery_signal.restart_required),
      empty: Array.isArray(projection.work_items) && projection.work_items.length === 0,
      work_items: Array.isArray(projection.work_items) ? projection.work_items.length : 0,
      items: Array.isArray(projection.work_items)
        ? projection.work_items.map((item) => ({
            id: item.id,
            status: item.workflow_status,
            kind: item.kind,
            pending: Number(item.pending_decision_count || 0),
          }))
        : [],
    },
    dom: {
      boardState: board ? board.getAttribute("data-board-state") : null,
      unknownFields: board ? board.getAttribute("data-board-unknown-fields") : null,
      cards,
      bannerTestIds,
      columns: Array.from(document.querySelectorAll(".board-column[data-status]")).map((element) => element.getAttribute("data-status")),
      decisionBadges: Array.from(document.querySelectorAll("[data-machine-decision-pending]")).map((element) => ({
        value: Number(element.getAttribute("data-machine-decision-pending")),
        text: (element.textContent || "").trim(),
      })),
      consoleErrorCount: window.__cp601ConsoleErrors ? window.__cp601ConsoleErrors.length : 0,
    },
  };
})()`;

const WORKFLOW_STATUSES = ["backlog", "ready", "in_progress", "review", "attention", "completed", "cancelled"];
function toWorkflowStatus(value) {
  const candidate = String(value ?? "");
  if (WORKFLOW_STATUSES.includes(candidate)) return candidate;
  if (candidate === "todo") return "ready";
  if (["done", "complete", "passed", "joined", "settled"].includes(candidate)) return "completed";
  if (["blocked", "failed", "error", "restart-required"].includes(candidate)) return "attention";
  if (["in_review", "awaiting_review"].includes(candidate)) return "review";
  return "backlog";
}
function expectedBoardState(projection) {
  if (projection.restart_required) return "restart-required";
  if (projection.interface_policy === "read-only") return "permission-limit";
  if (projection.status === "degraded") return "degraded";
  if (projection.empty) return "empty";
  const generated = Date.parse(projection.generated_at || "");
  if (Number.isFinite(generated) && Date.now() - generated > STALE_AFTER_MINUTES * 60_000) return "stale";
  return "ready";
}


function pngSize(buffer) {
  if (buffer.length < 24 || buffer.toString("ascii", 12, 16) !== "IHDR") return null;
  return { width: buffer.readUInt32BE(16), height: buffer.readUInt32BE(20) };
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args.url) {
    console.error("Usage: node cdp-field-assert.mjs <url> [--out <dir>] [--viewport 1440x900] [--chrome <path>]");
    process.exit(2);
  }
  const viewport = parseViewport(args.viewport);
  const outDir = resolve(args.out || "F:\\codex\\.codex\\project\\agent-collaboration-workspace\\cp601-cdp");
  await mkdir(outDir, { recursive: true });

  const { child, endpoint } = await launchChrome(chromePath(args.chrome));
  const client = cdpClient(endpoint);
  const checks = [];
  const record = (name, ok, expected, actual) => checks.push({ name, ok, expected, actual });
  try {
    await client.ready;
    const { targetId } = await client.send("Target.createTarget", { url: "about:blank" });
    const { sessionId } = await client.send("Target.attachToTarget", { targetId, flatten: true });
    const session = (method, params = {}) => client.send(method, params, sessionId);
    await session("Page.enable");
    await session("Runtime.enable");
    await session("Emulation.setDeviceMetricsOverride", { width: viewport.width, height: viewport.height, deviceScaleFactor: 1, mobile: viewport.width < 600 });
    await session("Page.addScriptToEvaluateOnNewDocument", {
      source: 'window.__cp601ConsoleErrors = []; window.addEventListener("error", (event) => window.__cp601ConsoleErrors.push(String(event.message)));',
    });
    const loaded = client.waitFor("Page.loadEventFired", 20000);
    await session("Page.navigate", { url: args.url });
    await loaded;
    await delay(1500);

    const evaluated = await session("Runtime.evaluate", { expression: EVALUATION, awaitPromise: true, returnByValue: true });
    if (evaluated.exceptionDetails) throw new Error(`page evaluation failed: ${JSON.stringify(evaluated.exceptionDetails)}`);
    const { projection, dom } = evaluated.result.value;
    const expectedState = expectedBoardState(projection);

    record("board exposes data-board-state", VALID_STATES.includes(dom.boardState), VALID_STATES.join("|"), dom.boardState);
    record("board state matches projection derivation", dom.boardState === expectedState, expectedState, dom.boardState);
    record("projection schema version is supported", projection.schema_version === SUPPORTED_SCHEMA_VERSION, SUPPORTED_SCHEMA_VERSION, projection.schema_version);
    record("unknown-fields flag mirrors schema support", (dom.unknownFields === "true") === (projection.schema_version > SUPPORTED_SCHEMA_VERSION), projection.schema_version > SUPPORTED_SCHEMA_VERSION ? "true" : "absent", dom.unknownFields);

    const domIds = dom.cards.map((card) => card.id).sort();
    const expectedIds = projection.items.map((item) => item.id).sort();
    record("rendered card count matches projection work_items", dom.cards.length === projection.work_items, projection.work_items, dom.cards.length);
    record("rendered card ids match projection ids", JSON.stringify(domIds) === JSON.stringify(expectedIds), expectedIds, domIds);

    const byId = new Map(projection.items.map((item) => [item.id, item]));
    const statusMismatch = dom.cards.filter((card) => !byId.has(card.id) || toWorkflowStatus(byId.get(card.id).status) !== toWorkflowStatus(card.status));
    record("each card data-machine-status matches UI-normalized projection workflow_status", statusMismatch.length === 0, "no mismatches", statusMismatch);

    const kindMismatch = dom.cards.filter((card) => !byId.has(card.id) || byId.get(card.id).kind !== card.kind);
    record("each card data-machine-value matches projection kind", kindMismatch.length === 0, "no mismatches", kindMismatch);

    const pendingMismatch = dom.cards.filter((card) => !byId.has(card.id) || byId.get(card.id).pending !== card.pending);
    record("each card data-machine-decision-pending matches projection", pendingMismatch.length === 0, "no mismatches", pendingMismatch);

    const expectedBanners = [];
    if (expectedState === "empty") expectedBanners.push("board-empty-state");
    if (expectedState === "degraded") expectedBanners.push("board-degraded-banner");
    if (expectedState === "permission-limit") expectedBanners.push("board-permission-limit-banner");
    if (expectedState === "restart-required") expectedBanners.push("board-restart-required-banner");
    if (expectedState === "stale") expectedBanners.push("board-stale-banner");
    record("state-specific banners render", expectedBanners.every((id) => dom.bannerTestIds.includes(id)), expectedBanners, dom.bannerTestIds);
    record("no uncaught page errors", dom.consoleErrorCount === 0, 0, dom.consoleErrorCount);

    const expectedColumns = ["backlog", "ready", "in_progress", "review", "attention", "completed", "cancelled"];
    record("board renders seven workflow columns", expectedColumns.every((status) => dom.columns.includes(status)) && dom.columns.length === expectedColumns.length, expectedColumns, dom.columns);
    record("terminal workflow columns are present", ["completed", "cancelled"].every((status) => dom.columns.includes(status)), ["completed", "cancelled"], dom.columns);
    const pendingItems = projection.items.filter((item) => item.pending > 0);
    const badgeMatch = pendingItems.length === dom.decisionBadges.length
      && pendingItems.every((item) => dom.decisionBadges.some((badge) => badge.value === item.pending && /待决策/.test(badge.text)));
    record("decision badges render for pending items", badgeMatch, pendingItems.map((item) => ({ id: item.id, pending: item.pending })), dom.decisionBadges);

    await session("Page.bringToFront");
    const boardShot = await session("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    const boardPath = resolve(outDir, `board-${viewport.width}x${viewport.height}.png`);
    await writeFile(boardPath, Buffer.from(boardShot.data, "base64"));

    const detailOpened = await session("Runtime.evaluate", {
      expression: `(() => {
        const card = document.querySelector("[data-work-item-id]") || document.querySelector(".cb-card");
        if (!card) return { opened: false, reason: "no-card" };
        card.click();
        return { opened: true };
      })()`,
      returnByValue: true,
    });
    await delay(900);
    record("detail view opens for first card", !dom.cards.length || Boolean(detailOpened.result.value?.opened), "opened", detailOpened.result.value);
    const detailShot = await session("Page.captureScreenshot", { format: "png", captureBeyondViewport: false });
    const detailPath = resolve(outDir, `board-${viewport.width}x${viewport.height}-detail.png`);
    await writeFile(detailPath, Buffer.from(detailShot.data, "base64"));

    const inspectorEval = await session("Runtime.evaluate", {
      expression: `(() => {
        const panels = Array.from(document.querySelectorAll(".inspector-section, [data-testid='task-summary-card'], [data-testid='evidence-trace'], [data-testid='task-recovery'], [data-testid='resource-optimization']"));
        const artifactRefs = Array.from(document.querySelectorAll("[data-testid='evidence-trace'] code")).map((element) => (element.textContent || "").trim()).filter(Boolean);
        const selected = document.querySelector(".work-board [data-work-item-id][data-selected='true'], .work-board [data-work-item-id].is-selected, .board-column [data-work-item-id]");
        return {
          open: panels.length > 0,
          panel_count: panels.length,
          panel_testids: panels.map((element) => element.getAttribute("data-testid") || (element.className || "").split(" ")[0]).slice(0, 12),
          artifact_refs: artifactRefs.slice(0, 12),
          selected_id: selected ? selected.getAttribute("data-work-item-id") : null,
        };
      })()`,
      returnByValue: true,
    });
    const inspector = inspectorEval.result.value;
    record("inspector exposes evidence surfaces for the selected item", !dom.cards.length || (inspector.open && inspector.panel_count >= 1), { open: true, panel_count: ">=1" }, inspector);

    const metricsEval = await session("Runtime.evaluate", {
      expression: `(() => ({
        viewport: { width: window.innerWidth, height: window.innerHeight, dpr: window.devicePixelRatio },
        document: { scroll_width: document.documentElement.scrollWidth, scroll_height: document.documentElement.scrollHeight },
        board_state: document.querySelector("[data-board-state]")?.getAttribute("data-board-state") ?? null,
        work_item_cards: document.querySelectorAll("[data-work-item-id]").length,
        inspector_visible: Boolean(document.querySelector("[data-testid='work-item-inspector'], [data-testid='item-detail'], .cb-inspector, [role='dialog']")),
        console_error_count: window.__cp601ConsoleErrors ? window.__cp601ConsoleErrors.length : 0,
      }))()`,
      returnByValue: true,
    });
    const metrics = metricsEval.result.value;
    const boardBuffer = Buffer.from(boardShot.data, "base64");
    const detailBuffer = Buffer.from(detailShot.data, "base64");
    const boardSha = createHash("sha256").update(boardBuffer).digest("hex");
    const detailSha = createHash("sha256").update(detailBuffer).digest("hex");
    const browserVersion = await client.send("Browser.getVersion");
    const screenshots = {
      board: { path: boardPath, sha256: boardSha, bytes: boardBuffer.length, pixels: pngSize(boardBuffer) },
      detail: { path: detailPath, sha256: detailSha, bytes: detailBuffer.length, pixels: pngSize(detailBuffer) },
    };
    const metricsPath = resolve(outDir, `metrics-${viewport.width}x${viewport.height}.json`);
    await writeFile(metricsPath, `${JSON.stringify({ viewport, screenshots, metrics, chrome: browserVersion.product, checked_at: new Date().toISOString() }, null, 2)}
`, "utf8");

    const result = {
      status: checks.every((check) => check.ok) ? "passed" : "failed",
      url: args.url.replace(/([?&]token=)[0-9a-f]{64}/i, "$1[redacted]"),
      viewport,
      checked_at: new Date().toISOString(),
      checks,
      screenshots,
      metrics_path: metricsPath,
      metrics,
      chrome: browserVersion.product,
      projection_summary: {
        schema_version: projection.schema_version,
        status: projection.status,
        work_items: projection.work_items,
        generated_at: projection.generated_at,
      },
    };
    const resultPath = resolve(outDir, `field-assertions-${viewport.width}x${viewport.height}.json`);
    await writeFile(resultPath, `${JSON.stringify(result, null, 2)}\n`, "utf8");
    for (const check of checks) {
      console.log(`${check.ok ? "PASS" : "FAIL"} ${check.name}`);
      if (!check.ok) console.log(`     expected=${JSON.stringify(check.expected)} actual=${JSON.stringify(check.actual)}`);
    }
    console.log(JSON.stringify({ status: result.status, result: resultPath, screenshots: { board: boardPath, detail: detailPath }, metrics: metricsPath }));
    if (result.status !== "passed") process.exitCode = 1;
  } finally {
    client.close();
    child.kill();
  }
}

await main();
