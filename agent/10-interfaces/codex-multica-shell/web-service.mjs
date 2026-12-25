// Agent Collaboration Workspace — standalone web surface.
//
// Serves the built React workspace UI on a local HTTP port and exposes the
// same read-only projection + typed-action bridge the native Codex overlay
// uses. The Global Experience Agent durable state remains the only source of
// truth; this service is a projection/adapter and never writes durable state
// directly.
//
// Environment contract (prefix GEA_WEB_*):
//   GEA_WEB_PORT            default 9765
//   GEA_WEB_TOKEN           required 64-char lowercase hex session token
//   GEA_WEB_ROOT            default F:\codex
//   GEA_WEB_WORKSPACE       default <root>\.codex\project\agent-collaboration-workspace\latest.json
//   GEA_WEB_PROJECTOR       default <root>\scripts\Open-AgentCollaborationWorkspace.ps1
//   GEA_WEB_ACTION          default <root>\scripts\Invoke-AgentCollaborationWorkspaceAction.ps1
//   GEA_WEB_UI              default <root>\agent\10-interfaces\codex-multica-shell\ui\dist\index.html
//   GEA_WEB_REFRESH_MS      default 5000
//   GEA_WEB_IDLE_EXIT_MS    default 0 (disabled; a user-facing web app stays up)

import { createServer } from "node:http";
import { readFile, stat } from "node:fs/promises";
import { spawn } from "node:child_process";
import path from "node:path";
import process from "node:process";

const host = "127.0.0.1";
const port = Number(process.env.GEA_WEB_PORT || 9765);
const token = process.env.GEA_WEB_TOKEN || "";
const repositoryRoot = path.resolve(process.env.GEA_WEB_ROOT || "F:\\codex");
const workspaceFile = process.env.GEA_WEB_WORKSPACE || path.join(repositoryRoot, ".codex", "project", "agent-collaboration-workspace", "latest.json");
const projector = process.env.GEA_WEB_PROJECTOR || path.join(repositoryRoot, "scripts", "Open-AgentCollaborationWorkspace.ps1");
const actionScript = process.env.GEA_WEB_ACTION || path.join(repositoryRoot, "scripts", "Invoke-AgentCollaborationWorkspaceAction.ps1");
const uiHtml = process.env.GEA_WEB_UI || path.join(repositoryRoot, "agent", "10-interfaces", "codex-multica-shell", "ui", "dist", "index.html");
const refreshMs = Number(process.env.GEA_WEB_REFRESH_MS || 5000);
const idleExitMs = Number(process.env.GEA_WEB_IDLE_EXIT_MS || 0);

const COOKIE_NAME = "gea_web_session";
const STALE_PROJECTION_SECONDS = 30 * 60;
const allowedActions = new Set([
  "Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList",
  "MoveWorkItem", "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem",
  "RepairError", "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem",
  "PlanWorkItem", "DecomposeWorkItem",
]);
const vaultPrefixes = [
  { prefix: "knowledge-vault/", abs: path.join(repositoryRoot, "knowledge-vault") },
  { prefix: "docs/", abs: path.join(repositoryRoot, "docs") },
];

let lastRefresh = 0;
let refreshPromise = null;
let lastRequest = Date.now();

if (!/^[a-f0-9]{64}$/i.test(token)) throw new Error("A 32-byte hexadecimal web session token is required.");
if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error("Invalid collaboration web port.");

function safeEqual(a, b) {
  const ba = Buffer.from(String(a));
  const bb = Buffer.from(String(b));
  if (ba.length !== bb.length) return false;
  let diff = 0;
  for (let i = 0; i < ba.length; i += 1) diff |= ba[i] ^ bb[i];
  return diff === 0;
}

function refreshProjection() {
  const now = Date.now();
  if (now - lastRefresh < refreshMs) return Promise.resolve();
  if (refreshPromise) return refreshPromise;
  refreshPromise = new Promise((resolve, reject) => {
    const child = spawn(
      "powershell.exe",
      ["-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", projector, "-RepositoryRoot", repositoryRoot, "-SkipCodexProbe", "-NoOpen"],
      { cwd: repositoryRoot, windowsHide: true, stdio: ["ignore", "ignore", "pipe"] },
    );
    let stderr = "";
    child.stderr.setEncoding("utf8");
    child.stderr.on("data", (chunk) => { stderr += chunk; if (stderr.length > 4096) stderr = stderr.slice(-4096); });
    child.on("error", reject);
    child.on("exit", (code) => (code === 0 ? resolve() : reject(new Error(`Projection refresh failed (${code}): ${stderr.trim()}`))));
  }).finally(() => { lastRefresh = Date.now(); refreshPromise = null; });
  return refreshPromise;
}

function json(response, status, value, extraHeaders = {}) {
  response.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "X-Codex-Collaboration-Token, Content-Type",
    "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
    "X-Content-Type-Options": "nosniff",
    ...extraHeaders,
  });
  response.end(status === 204 ? "" : JSON.stringify(value));
}

function readCookie(request, name) {
  const header = request.headers.cookie || "";
  for (const part of header.split(";")) {
    const [rawKey, ...rawValue] = part.trim().split("=");
    if (rawKey === name) return decodeURIComponent(rawValue.join("="));
  }
  return null;
}

function isAuthorized(request) {
  return safeEqual(String(request.headers["x-codex-collaboration-token"] || ""), token)
    || safeEqual(String(readCookie(request, COOKIE_NAME) || ""), token);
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

function resolveVaultFile(requestedPath) {
  const normalized = String(requestedPath || "").replace(/\\/g, "/").replace(/^\/+/, "");
  if (!normalized || normalized.includes("..") || !normalized.endsWith(".md")) return null;
  const match = vaultPrefixes.find((entry) => normalized.startsWith(entry.prefix));
  if (!match) return null;
  const abs = path.resolve(match.abs, normalized.slice(match.prefix.length));
  if (abs !== match.abs && !abs.startsWith(match.abs + path.sep)) return null;
  return abs;
}

async function readVaultFile(requestedPath) {
  const abs = resolveVaultFile(requestedPath);
  if (!abs) return null;
  const content = await readFile(abs, "utf8");
  if (Buffer.byteLength(content, "utf8") > 512 * 1024) throw new Error("vault file exceeds the 512 KB read limit");
  return { path: requestedPath.replace(/\\/g, "/").replace(/^\/+/, ""), content };
}

function serveHtml(response) {
  readFile(uiHtml).then((html) => {
    response.writeHead(200, {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "no-referrer",
    });
    response.end(html);
  }).catch(() => {
    json(response, 503, { status: "ui-unavailable", message: "The workspace UI was not built. Run `npm run build:ui` in agent/10-interfaces/codex-multica-shell." });
  });
}

export function createWebService() {
  return createServer(async (request, response) => {
    lastRequest = Date.now();
    if (request.method === "OPTIONS") return json(response, 204, {});
    const url = new URL(request.url || "/", `http://${host}:${port}`);

    if (request.method === "GET" && url.pathname === "/") {
      // Bootstrap: a valid ?token= sets the session cookie; the page itself is not secret.
      if (safeEqual(String(url.searchParams.get("token") || ""), token)) {
        response.setHeader("Set-Cookie", `${COOKIE_NAME}=${token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=86400`);
      }
      return serveHtml(response);
    }

    if (request.method === "GET" && url.pathname === "/health") {
      return json(response, 200, { status: "ready", model: "agent-collaboration-web-service", host, port, localhost_only: true, projectionReadOnly: true, mutationEndpoints: true, actionEndpoint: "/api/actions", workspaceEndpoint: "/api/workspace", actionAllowlist: [...allowedActions] });
    }

    if (request.method !== "GET" && !(request.method === "POST" && url.pathname === "/api/actions")) {
      return json(response, 405, { status: "method-not-allowed", readOnly: request.method !== "POST" });
    }

    if (!isAuthorized(request)) {
      return json(response, 403, { status: "forbidden", message: "a valid local web session token is required" });
    }

    if (request.method === "POST" && url.pathname === "/api/actions") {
      try {
        const body = await readRequestBody(request);
        const result = await runWorkspaceAction(String(body.action || ""), body);
        return json(response, 200, result);
      } catch (error) {
        return json(response, 502, { status: "action-failed", message: error instanceof Error ? error.message : String(error) });
      }
    }

    if (request.method === "GET" && url.pathname === "/api/workspace") {
      try {
        await refreshProjection();
        const raw = await readFile(workspaceFile, "utf8");
        const workspace = JSON.parse(raw);
        const missingFields = [];
        if (!Array.isArray(workspace.work_items)) missingFields.push("work_items");
        if (!workspace.generated_at || !Number.isFinite(Date.parse(String(workspace.generated_at)))) missingFields.push("generated_at");
        if (missingFields.length) {
          return json(response, 503, { status: "projection-degraded", missing_fields: missingFields, source_of_truth: "global-experience-agent" });
        }
        const file = await stat(workspaceFile);
        const generatedMs = Date.parse(String(workspace.generated_at));
        const ageSeconds = Math.max(0, Math.round((Date.now() - generatedMs) / 1000));
        const stale = ageSeconds > STALE_PROJECTION_SECONDS;
        return json(response, 200, {
          ...workspace,
          web_bridge: {
            projection_read_only: true,
            mutation_endpoints: true,
            projection_mtime: file.mtime.toISOString(),
            projection_age_seconds: ageSeconds,
            projection_stale: stale,
            source_of_truth: "global-experience-agent",
            action_endpoint: "/api/actions",
            vault_file_endpoint: "/api/vault-file",
          },
        });
      } catch (error) {
        return json(response, 503, { status: "projection-unavailable", message: error instanceof Error ? error.message : String(error) });
      }
    }

    if (request.method === "GET" && url.pathname === "/api/vault-file") {
      try {
        const result = await readVaultFile(url.searchParams.get("path") || "");
        if (!result) return json(response, 404, { status: "not-found", message: "vault path is outside the allowlisted knowledge-vault/** or docs/** markdown boundary" });
        return json(response, 200, result);
      } catch (error) {
        return json(response, 502, { status: "vault-read-failed", message: error instanceof Error ? error.message : String(error) });
      }
    }

    return json(response, 404, { status: "not-found" });
  });
}

if (process.env.NODE_ENV !== "test") {
  const server = createWebService();
  server.listen(port, host, () => process.stdout.write(JSON.stringify({ status: "ready", model: "agent-collaboration-web-service", host, port, pid: process.pid, localhost_only: true, projection_read_only: true }) + "\n"));
  if (idleExitMs > 0) {
    const idleTimer = setInterval(() => {
      if (Date.now() - lastRequest > idleExitMs) server.close(() => process.exit(0));
    }, Math.min(30000, Math.max(5000, Math.floor(idleExitMs / 4))));
    idleTimer.unref();
  }
}
