import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { spawn } from "node:child_process";
import process from "node:process";

const host = "127.0.0.1";
const port = Number(process.env.CODEX_NATIVE_COLLAB_PORT || 9764);
const token = process.env.CODEX_NATIVE_COLLAB_TOKEN || "";
const repositoryRoot = process.env.CODEX_NATIVE_COLLAB_ROOT || "F:\\codex";
const workspaceFile = process.env.CODEX_NATIVE_COLLAB_WORKSPACE || `${repositoryRoot}\\.codex\\project\\agent-collaboration-workspace\\latest.json`;
const projector = process.env.CODEX_NATIVE_COLLAB_PROJECTOR || `${repositoryRoot}\\scripts\\Open-AgentCollaborationWorkspace.ps1`;
const actionScript = process.env.CODEX_NATIVE_COLLAB_ACTION || `${repositoryRoot}\\scripts\\Invoke-AgentCollaborationWorkspaceAction.ps1`;
const refreshMs = Number(process.env.CODEX_NATIVE_COLLAB_REFRESH_MS || 5000);
const idleExitMs = Number(process.env.CODEX_NATIVE_COLLAB_IDLE_EXIT_MS || 120000);
const allowedActions = new Set(["Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList", "MoveWorkItem", "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem", "RepairError", "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"]);
let lastRefresh = 0;
let refreshPromise = null;
let lastRequest = Date.now();

if (!/^[a-f0-9]{64}$/i.test(token)) throw new Error("A 32-byte hexadecimal bridge token is required.");
if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error("Invalid collaboration bridge port.");

function refreshProjection() {
  const now = Date.now();
  if (now - lastRefresh < refreshMs) return Promise.resolve();
  if (refreshPromise) return refreshPromise;
  refreshPromise = new Promise((resolve, reject) => {
    const child = spawn("powershell.exe", ["-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", projector, "-RepositoryRoot", repositoryRoot, "-SkipCodexProbe", "-NoOpen"], {
      cwd: repositoryRoot,
      windowsHide: true,
      stdio: ["ignore", "ignore", "pipe"],
    });
    let stderr = "";
    child.stderr.setEncoding("utf8");
    child.stderr.on("data", (chunk) => { stderr += chunk; if (stderr.length > 4096) stderr = stderr.slice(-4096); });
    child.on("error", reject);
    child.on("exit", (code) => code === 0 ? resolve() : reject(new Error(`Projection refresh failed (${code}): ${stderr.trim()}`)));
  }).finally(() => { lastRefresh = Date.now(); refreshPromise = null; });
  return refreshPromise;
}

function json(response, status, value) {
  response.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "X-Codex-Collaboration-Token, Content-Type",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "X-Content-Type-Options": "nosniff",
  });
  response.end(status === 204 ? "" : JSON.stringify(value));
}

function readRequestBody(request) {
  return new Promise((resolve, reject) => {
    let body = "";
    request.setEncoding("utf8");
    request.on("data", (chunk) => {
      body += chunk;
      if (body.length > 64 * 1024) reject(new Error("request body is too large"));
    });
    request.on("end", () => {
      try {
        const value = body ? JSON.parse(body) : {};
        resolve(value && typeof value === "object" && !Array.isArray(value) ? value : {});
      } catch {
        reject(new Error("request body must be a JSON object"));
      }
    });
    request.on("error", reject);
  });
}

function runWorkspaceAction(action, payload = {}) {
  if (!allowedActions.has(action)) return Promise.reject(new Error(`unsupported workspace action: ${action}`));
  const owner = String(payload.owner || "");
  if (action === "RouteOwner" && !/^codex-[a-z0-9-]+$/.test(owner)) return Promise.reject(new Error("RouteOwner requires a registered owner id."));
  if (action !== "RouteOwner" && owner) return Promise.reject(new Error("owner is only valid for RouteOwner."));
  if (action === "MoveWorkItem" && (!payload.workItemId || !payload.targetStatus || !Number.isInteger(payload.position))) return Promise.reject(new Error("MoveWorkItem requires workItemId, targetStatus, and integer position."));
  if (action === "UpdateWorkItemSettings" && (!payload.workItemId || !payload.settings || typeof payload.settings !== "object")) return Promise.reject(new Error("UpdateWorkItemSettings requires workItemId and settings."));
  if (action === "AskWorkItem" && (!payload.workItemId || typeof payload.question !== "string" || payload.question.trim().length === 0 || payload.question.trim().length > 2000)) return Promise.reject(new Error("AskWorkItem requires workItemId and a question of 2000 characters or fewer."));
  if (action === "CreateWorkItem" && (!String(payload.title || payload.goal || "").trim() || String(payload.title || payload.goal).trim().length > 200)) return Promise.reject(new Error("CreateWorkItem requires a title of 200 characters or fewer."));
  if (["ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"].includes(action) && !payload.workItemId) return Promise.reject(new Error(`${action} requires workItemId.`));
  if (["CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"].includes(action) && payload.owner) return Promise.reject(new Error("owner is not valid for this workspace action."));
  const args = ["-NoLogo", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", actionScript, "-Action", action, "-RepositoryRoot", repositoryRoot, "-Apply"];
  if (owner) args.push("-Owner", owner);
  if (payload.workItemId) args.push("-WorkItemId", String(payload.workItemId));
  if (payload.targetStatus) args.push("-TargetStatus", String(payload.targetStatus));
  if (Number.isInteger(payload.position)) args.push("-Position", String(payload.position));
  if (payload.settings) args.push("-SettingsJson", JSON.stringify(payload.settings));
  if (payload.title) args.push("-Title", String(payload.title));
  if (payload.goal) args.push("-Goal", String(payload.goal));
  if (payload.parentWorkItemId) args.push("-ParentWorkItemId", String(payload.parentWorkItemId));
  if (payload.reason) args.push("-Reason", String(payload.reason));
  return new Promise((resolve, reject) => {
    const child = spawn("powershell.exe", args, { cwd: repositoryRoot, windowsHide: true, stdio: ["ignore", "pipe", "pipe"] });
    let stdout = "";
    let stderr = "";
    child.stdout.setEncoding("utf8");
    child.stderr.setEncoding("utf8");
    child.stdout.on("data", (chunk) => { stdout += chunk; if (stdout.length > 8 * 1024 * 1024) child.kill(); });
    child.stderr.on("data", (chunk) => { stderr += chunk; if (stderr.length > 4096) stderr = stderr.slice(-4096); });
    child.on("error", reject);
    child.on("exit", (code) => {
      if (code !== 0) return reject(new Error(`workspace action failed (${code}): ${stderr.trim()}`));
      const line = stdout.split(/\r?\n/).map((value) => value.trim()).filter((value) => value.startsWith("{")).at(-1);
      if (!line) return reject(new Error("workspace action returned no JSON result"));
      try { resolve(JSON.parse(line)); } catch (error) { reject(error); }
    });
  });
}

export function createNativeService() {
  return createServer(async (request, response) => {
    lastRequest = Date.now();
    if (request.method === "OPTIONS") return json(response, 204, {});
    const url = new URL(request.url || "/", `http://${host}:${port}`);
    if (request.method !== "GET" && !(request.method === "POST" && url.pathname === "/api/actions")) return json(response, 405, { status: "method-not-allowed", readOnly: request.method !== "POST" });
    if (url.pathname === "/health") return json(response, 200, { status: "ready", model: "codex-native-collaboration-bridge", projectionReadOnly: true, mutationEndpoints: true, actionEndpoint: "/api/actions", actionAllowlist: [...allowedActions] });
    if (url.pathname === "/api/actions") {
      if (request.headers["x-codex-collaboration-token"] !== token) return json(response, 403, { status: "forbidden" });
      try {
        const body = await readRequestBody(request);
        const result = await runWorkspaceAction(String(body.action || ""), body);
        return json(response, 200, result);
      } catch (error) {
        return json(response, 502, { status: "action-failed", message: error instanceof Error ? error.message : String(error) });
      }
    }
    if (url.pathname !== "/api/workspace") return json(response, 404, { status: "not-found" });
    if (request.headers["x-codex-collaboration-token"] !== token) return json(response, 403, { status: "forbidden" });
    try {
      await refreshProjection();
      const raw = await readFile(workspaceFile, "utf8");
      const workspace = JSON.parse(raw);
      const file = await stat(workspaceFile);
      return json(response, 200, { ...workspace, native_bridge: { projection_read_only: true, mutation_endpoints: true, projection_mtime: file.mtime.toISOString(), source_of_truth: "global-experience-agent", action_endpoint: "/api/actions" } });
    } catch (error) {
      return json(response, 503, { status: "projection-unavailable", message: error instanceof Error ? error.message : String(error) });
    }
  });
}

if (process.env.NODE_ENV !== "test") {
  const server = createNativeService();
  server.listen(port, host, () => process.stdout.write(JSON.stringify({ status: "ready", host, port, pid: process.pid, readOnly: true }) + "\n"));
  const idleTimer = setInterval(() => {
    if (Date.now() - lastRequest > idleExitMs) server.close(() => process.exit(0));
  }, Math.min(30000, Math.max(5000, Math.floor(idleExitMs / 4))));
  idleTimer.unref();
}
