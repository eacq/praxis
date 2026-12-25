import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";

const execFileAsync = promisify(execFile);
const repositoryRoot = path.resolve(process.env.F_CODEX_ROOT || "F:\\codex");
const workspaceHtmlPath = path.join(
  repositoryRoot,
  ".codex",
  "project",
  "agent-collaboration-workspace",
  "latest.html",
);
const workspaceJsonPath = path.join(
  repositoryRoot,
  ".codex",
  "project",
  "agent-collaboration-workspace",
  "latest.json",
);
const reactWorkspaceHtmlPath = path.join(
  repositoryRoot,
  "agent",
  "10-interfaces",
  "codex-multica-shell",
  "ui",
  "dist",
  "index.html",
);
const launcherPath = path.join(
  repositoryRoot,
  "scripts",
  "Open-AgentCollaborationWorkspace.ps1",
);
const actionScriptPath = path.join(
  repositoryRoot,
  "scripts",
  "Invoke-AgentCollaborationWorkspaceAction.ps1",
);
const resourceUri = "ui://agent-collaboration-workspace/index.html";

function safeErrorMessage(error) {
  const value = error instanceof Error ? error.message : String(error);
  return value.replace(/[\r\n]+/g, " ").slice(0, 300);
}

async function refreshProjection() {
  if (process.env.F_CODEX_WORKSPACE_REFRESH === "0") return;
  await execFileAsync(
    "powershell.exe",
    [
      "-NoLogo",
      "-NoProfile",
      "-NonInteractive",
      "-ExecutionPolicy",
      "Bypass",
      "-File",
      launcherPath,
      "-RepositoryRoot",
      repositoryRoot,
      "-NoOpen",
    ],
    {
      cwd: repositoryRoot,
      encoding: "utf8",
      timeout: 60_000,
      windowsHide: true,
      maxBuffer: 1024 * 1024,
    },
  );
}

async function readWorkspaceHtml() {
  try {
    await refreshProjection();
  } catch (error) {
    process.stderr.write(
      `[agent-collaboration-shell] refresh degraded: ${safeErrorMessage(error)}\n`,
    );
  }

  try {
    let html;
    try {
      const [reactHtml, workspaceJson] = await Promise.all([
        readFile(reactWorkspaceHtmlPath, "utf8"),
        readFile(workspaceJsonPath, "utf8"),
      ]);
      const workspace = JSON.parse(workspaceJson);
      const bootstrap = JSON.stringify(workspace)
        .replaceAll("<", "\\u003c")
        .replaceAll("\u2028", "\\u2028")
        .replaceAll("\u2029", "\\u2029");
      html = reactHtml.replace(
        "<head>",
        `<head><script>window.__CODEX_MULTICA_WORKSPACE__=${bootstrap};</script>`,
      );
    } catch {
      html = await readFile(workspaceHtmlPath, "utf8");
    }
    if (process.env.F_CODEX_HOST_COMPAT !== "degraded") return html;
    return html.replace(
      "<body>",
      '<body><div style="padding:10px 14px;background:#fff3cd;color:#664d03;border-bottom:1px solid #ffecb5;font:13px system-ui">Codex 宿主能力探针未通过：界面以兼容回退模式显示，未修改签名安装包。请重新运行安装验证。</div>',
    );
  } catch {
    return `<!doctype html><html lang="zh-CN"><meta charset="utf-8"><title>智能体协作工作台</title><style>body{font:14px/1.6 system-ui;margin:32px;color:#222}code{background:#f3f3f3;padding:2px 5px;border-radius:4px}</style><h1>智能体协作工作台</h1><p>协作投影尚未生成。请在 Codex 任务中运行 <code>$agent-collaboration-workspace</code>，然后重新打开此板块。</p></html>`;
  }
}

async function runWorkspaceAction(action, payload = {}) {
  const allowedActions = new Set(["Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList", "MoveWorkItem", "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem", "RepairError", "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"]);
  if (!allowedActions.has(action)) throw new Error(`Unsupported workspace action: ${action}`);
  const owner = String(payload.owner || "");
  if (action === "RouteOwner" && !/^codex-[a-z0-9-]+$/.test(owner)) {
    throw new Error("RouteOwner requires a registered owner id.");
  }
  if (action === "MoveWorkItem" && (!payload.workItemId || !payload.targetStatus || !Number.isInteger(payload.position))) throw new Error("MoveWorkItem requires workItemId, targetStatus, and integer position.");
  if (action === "UpdateWorkItemSettings" && (!payload.workItemId || !payload.settings || typeof payload.settings !== "object")) throw new Error("UpdateWorkItemSettings requires workItemId and settings.");
  if (action === "AskWorkItem" && (!payload.workItemId || typeof payload.question !== "string" || payload.question.trim().length === 0 || payload.question.trim().length > 2000)) throw new Error("AskWorkItem requires workItemId and a question of 2000 characters or fewer.");
  if (action === "SaveWorkItem" && !payload.workItemId) throw new Error("SaveWorkItem requires workItemId.");
  if (action === "RepairError" && (!payload.errorId || !/^[A-Za-z0-9][A-Za-z0-9._:-]{0,80}$/.test(String(payload.errorId)))) throw new Error("RepairError requires a valid errorId.");
  if (action === "RepairErrorCluster" && (!payload.clusterKey || String(payload.clusterKey).trim().length === 0 || String(payload.clusterKey).length > 80)) throw new Error("RepairErrorCluster requires a clusterKey.");
  if (action === "CreateWorkItem" && (!String(payload.title || payload.goal || "").trim() || String(payload.title || payload.goal).length > 200)) throw new Error("CreateWorkItem requires a title of 200 characters or fewer.");
  if (["ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"].includes(action) && !payload.workItemId) throw new Error(`${action} requires workItemId.`);
  const args = [
    "-NoLogo",
    "-NoProfile",
    "-NonInteractive",
    "-ExecutionPolicy",
    "Bypass",
    "-File",
    actionScriptPath,
    "-Action",
    action,
    "-RepositoryRoot",
    repositoryRoot,
    "-Apply",
  ];
  if (owner) args.push("-Owner", owner);
  if (payload.workItemId) args.push("-WorkItemId", String(payload.workItemId));
  if (payload.targetStatus) args.push("-TargetStatus", String(payload.targetStatus));
  if (Number.isInteger(payload.position)) args.push("-Position", String(payload.position));
  if (payload.settings) args.push("-SettingsJson", JSON.stringify(payload.settings));
  if (payload.question) args.push("-Question", String(payload.question));
  if (payload.errorId) args.push("-ErrorId", String(payload.errorId));
  if (payload.clusterKey) args.push("-ClusterKey", String(payload.clusterKey));
  if (payload.title) args.push("-Title", String(payload.title));
  if (payload.goal) args.push("-Goal", String(payload.goal));
  if (payload.parentWorkItemId) args.push("-ParentWorkItemId", String(payload.parentWorkItemId));
  if (payload.reason) args.push("-Reason", String(payload.reason));
  const { stdout, stderr } = await execFileAsync("powershell.exe", args, {
    cwd: repositoryRoot,
    encoding: "utf8",
    timeout: 120_000,
    windowsHide: true,
    maxBuffer: 8 * 1024 * 1024,
  });
  const jsonLine = stdout
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line.startsWith("{"))
    .at(-1);
  if (!jsonLine) throw new Error(`Workspace action returned no JSON result: ${safeErrorMessage(stderr)}`);
  return JSON.parse(jsonLine);
}

const server = new McpServer({
  name: "agent-collaboration-workspace",
  title: "智能体协作工作台",
  version: "0.2.0",
});

server.registerTool(
  "open_agent_collaboration_workspace",
  {
    title: "智能体协作工作台",
    description:
      "打开并刷新按 Multica 工作项、执行尝试、运行记录和复核机制组织的中文 Codex 智能体协作界面。",
    inputSchema: {},
    annotations: {
      title: "智能体协作工作台",
      readOnlyHint: true,
      destructiveHint: false,
      idempotentHint: true,
      openWorldHint: false,
    },
    _meta: {
      ui: {
        resourceUri,
        visibility: ["app"],
      },
      "ui/resourceUri": resourceUri,
      "openai/outputTemplate": resourceUri,
      "openai/ui": {
        entrypoints: [{ type: "global" }],
      },
    },
  },
  async () => ({
    content: [
      {
        type: "text",
        text: "智能体协作工作台已刷新。工作项、执行尝试和复核状态仍以 Global Experience Agent 的持久状态为准。",
      },
    ],
    structuredContent: {
      status: "ready",
      model: "agent-collaboration-workspace-shell",
      resource_uri: resourceUri,
      mutation_endpoints: true,
      action_tool: "agent_collaboration_workspace_action",
    },
  }),
);

server.registerTool(
  "agent_collaboration_workspace_action",
  {
    title: "Agent 协作工作台操作",
    description:
      "通过固定 action allowlist 调用现有 Global Experience Agent 操作或读取 child-attempt queue。UI 不直接写 durable state，也不创建第二个控制器。",
    inputSchema: {
      action: z.enum(["Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList", "MoveWorkItem", "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem", "RepairError", "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"]),
      owner: z.string().optional(),
      workItemId: z.string().optional(),
      targetStatus: z.enum(["backlog", "ready", "in_progress", "review", "attention", "completed", "cancelled"]).optional(),
      position: z.number().int().min(0).max(10000).optional(),
      settings: z.object({ priority: z.enum(["low", "medium", "high", "urgent"]), labels: z.array(z.string().max(32)).max(8), due_at: z.string().nullable(), human_review_required: z.boolean() }).optional(),
      question: z.string().max(2000).optional(),
      errorId: z.string().regex(/^[A-Za-z0-9][A-Za-z0-9._:-]{0,80}$/).optional(),
      clusterKey: z.string().max(80).optional(),
      title: z.string().max(200).optional(),
      goal: z.string().max(200).optional(),
      parentWorkItemId: z.string().max(180).optional(),
      reason: z.string().max(500).optional(),
    },
    annotations: {
      title: "Agent 协作工作台操作",
      readOnlyHint: false,
      destructiveHint: false,
      idempotentHint: false,
      openWorldHint: false,
    },
  },
  async ({ action, owner, workItemId, targetStatus, position, settings, question, errorId, clusterKey, title, goal, parentWorkItemId, reason }) => {
    const result = await runWorkspaceAction(String(action || ""), { owner, workItemId, targetStatus, position, settings, question, errorId, clusterKey, title, goal, parentWorkItemId, reason });
    return {
      content: [{ type: "text", text: JSON.stringify(result) }],
      structuredContent: result,
    };
  },
);

server.registerResource(
  "智能体协作工作台界面",
  resourceUri,
  {
    title: "智能体协作工作台",
    description: "Codex 宿主内的 Multica 风格中文协作工作区。",
      mimeType: "text/html; charset=utf-8; profile=mcp-app",
  },
  async () => ({
    contents: [
      {
        uri: resourceUri,
        mimeType: "text/html; charset=utf-8; profile=mcp-app",
        text: await readWorkspaceHtml(),
        _meta: {
          "openai/widgetDescription":
            "中文智能体协作工作台，展示工作项、子 Agent、执行尝试、复核、资源和运行来源。",
          "openai/widgetPrefersBorder": false,
        },
      },
    ],
  }),
);

const transport = new StdioServerTransport();
await server.connect(transport);
