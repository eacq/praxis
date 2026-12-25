import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { viteSingleFile } from "vite-plugin-singlefile";
import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import { promisify } from "node:util";
import { fileURLToPath } from "node:url";
import { ensureUtf8HtmlContentType } from "./src/encoding-boundary";
import { isAllowedVaultMarkdownPath } from "./src/vault-file-boundary";

const uiRoot = fileURLToPath(new URL(".", import.meta.url));
const projectionPath = resolve(
  uiRoot,
  "../../../../.codex/project/agent-collaboration-workspace/latest.json",
);
const repositoryRoot = resolve(uiRoot, "../../../..");
const actionScriptPath = resolve(repositoryRoot, "scripts/Invoke-AgentCollaborationWorkspaceAction.ps1");
const execFileAsync = promisify(execFile);
const allowedWorkspaceActions = new Set([
  "Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList", "MoveWorkItem",
  "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem", "RepairError",
  "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem",
]);

async function readJsonBody(request: any): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request) {
    const bytes = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += bytes.length;
    if (size > 1_000_000) throw new Error("Workspace action payload exceeds 1 MB.");
    chunks.push(bytes);
  }
  const body = JSON.parse(Buffer.concat(chunks).toString("utf8") || "{}");
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new Error("Workspace action payload must be an object.");
  return body;
}

async function runWorkspaceAction(payload: Record<string, unknown>) {
  const action = String(payload.action || "");
  if (!allowedWorkspaceActions.has(action)) throw new Error(`Unsupported workspace action: ${action || "missing"}`);
  const args = [
    "-NoLogo", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
    "-File", actionScriptPath, "-Action", action, "-RepositoryRoot", repositoryRoot, "-Apply",
  ];
  const stringArguments: Array<[string, string]> = [
    ["owner", "-Owner"], ["workItemId", "-WorkItemId"], ["targetStatus", "-TargetStatus"],
    ["question", "-Question"], ["errorId", "-ErrorId"], ["clusterKey", "-ClusterKey"],
    ["title", "-Title"], ["goal", "-Goal"], ["parentWorkItemId", "-ParentWorkItemId"], ["reason", "-Reason"],
  ];
  for (const [field, flag] of stringArguments) {
    if (typeof payload[field] === "string" && payload[field]) args.push(flag, String(payload[field]));
  }
  if (Number.isInteger(payload.position)) args.push("-Position", String(payload.position));
  if (payload.settings && typeof payload.settings === "object" && !Array.isArray(payload.settings)) {
    args.push("-SettingsJson", JSON.stringify(payload.settings));
  }
  const { stdout, stderr } = await execFileAsync("powershell.exe", args, {
    cwd: repositoryRoot,
    encoding: "utf8",
    timeout: 120_000,
    windowsHide: true,
    maxBuffer: 8 * 1024 * 1024,
  });
  const jsonLine = stdout.split(/\r?\n/).map((line) => line.trim()).filter((line) => line.startsWith("{")).at(-1);
  if (!jsonLine) throw new Error(`Workspace action returned no JSON result${stderr.trim() ? `: ${stderr.trim()}` : "."}`);
  return JSON.parse(jsonLine);
}

function workspaceProjectionApi() {
  return {
    name: "workspace-projection-api",
    configureServer(server: { middlewares: { use: (path: string, handler: Function) => void } }) {
      // Make the browser boundary explicit. The HTML meta tag is still kept in
      // index.html, but a response header prevents host/CDP clients from
      // choosing a legacy code page before the document is parsed.
      server.middlewares.use((request: any, response: any, next: () => void) => {
        const pathname = String(request.url || "").split("?", 1)[0];
        if (pathname === "/" || pathname.endsWith(".html")) {
          const writeHead = response.writeHead.bind(response);
          response.writeHead = (statusCode: number, ...args: any[]) => {
            const contentType = response.getHeader("Content-Type");
            const normalized = ensureUtf8HtmlContentType(typeof contentType === "string" ? contentType : undefined);
            if (normalized) response.setHeader("Content-Type", normalized);
            return writeHead(statusCode, ...args);
          };
          response.setHeader("Content-Type", "text/html; charset=utf-8");
        }
        next();
      });
      server.middlewares.use("/api/workspace", async (request: any, response: any, next: () => void) => {
        if (request.method !== "GET") {
          next();
          return;
        }

        try {
          const projection = await readFile(projectionPath, "utf8");
          JSON.parse(projection);
          response.statusCode = 200;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.setHeader("Cache-Control", "no-store");
          response.end(projection);
        } catch {
          response.statusCode = 503;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.end(JSON.stringify({ error: "workspace projection unavailable" }));
        }
      });
      server.middlewares.use("/api/actions", async (request: any, response: any, next: () => void) => {
        if (request.method !== "POST") {
          next();
          return;
        }

        try {
          const result = await runWorkspaceAction(await readJsonBody(request));
          response.statusCode = 200;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.setHeader("Cache-Control", "no-store");
          response.end(JSON.stringify(result));
        } catch (error) {
          response.statusCode = 422;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.end(JSON.stringify({ error: "workspace_action_failed", message: error instanceof Error ? error.message : String(error) }));
        }
      });
      server.middlewares.use("/api/vault-file", async (request: any, response: any, next: () => void) => {
        if (request.method !== "GET") {
          next();
          return;
        }

        const requestedPath = new URL(String(request.url || ""), "http://127.0.0.1").searchParams.get("path");
        try {
          const projection = JSON.parse(await readFile(projectionPath, "utf8"));
          const listed = Array.isArray(projection.vault_files)
            && projection.vault_files.some((entry: any) => entry?.path === requestedPath);
          if (!listed || !isAllowedVaultMarkdownPath(requestedPath)) {
            response.statusCode = 404;
            response.setHeader("Content-Type", "application/json; charset=utf-8");
            response.end(JSON.stringify({ error: "vault file unavailable" }));
            return;
          }

          const filePath = resolve(repositoryRoot, requestedPath);
          const rootPrefix = `${repositoryRoot.toLowerCase()}\\`;
          if (!filePath.toLowerCase().startsWith(rootPrefix)) throw new Error("vault path escaped repository root");
          const content = await readFile(filePath, "utf8");
          response.statusCode = 200;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.setHeader("Cache-Control", "no-store");
          response.end(JSON.stringify({ path: requestedPath, content }));
        } catch {
          response.statusCode = 404;
          response.setHeader("Content-Type", "application/json; charset=utf-8");
          response.end(JSON.stringify({ error: "vault file unavailable" }));
        }
      });
    },
  };
}

export default defineConfig({
  root: uiRoot,
  base: "./",
  plugins: [workspaceProjectionApi(), react(), viteSingleFile()],
  build: {
    outDir: resolve(uiRoot, "dist"),
    emptyOutDir: true,
    target: "es2022",
    cssCodeSplit: false,
    assetsInlineLimit: 100_000_000,
  },
});
