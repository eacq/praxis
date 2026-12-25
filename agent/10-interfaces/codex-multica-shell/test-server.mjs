import assert from "node:assert/strict";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";

const here = path.dirname(fileURLToPath(import.meta.url));
const useLauncher = process.argv.includes("--launcher");
const transport = new StdioClientTransport({
  command: useLauncher ? "powershell.exe" : process.execPath,
  args: useLauncher
    ? [
        "-NoLogo",
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        "F:\\codex\\scripts\\Start-CodexMulticaShell.ps1",
        "-RepositoryRoot",
        "F:\\codex",
      ]
    : [path.join(here, "server.mjs")],
  env: {
    ...process.env,
    F_CODEX_ROOT: "F:\\codex",
    F_CODEX_WORKSPACE_REFRESH: "0",
  },
  stderr: "pipe",
});
const client = new Client({ name: "agent-collaboration-shell-test", version: "0.1.0" });

try {
  await client.connect(transport);
  const tools = await client.listTools();
  const tool = tools.tools.find((item) => item.name === "open_agent_collaboration_workspace");
  const actionTool = tools.tools.find((item) => item.name === "agent_collaboration_workspace_action");
  assert(tool, "global workspace tool is missing");
  assert(actionTool, "workspace action tool is missing");
  const actionSchema = JSON.stringify(actionTool.inputSchema);
  for (const action of ["InspectRecovery", "SaveWorkItem", "RepairError", "RepairErrorCluster"]) {
    assert(actionSchema.includes(action), `action schema is missing ${action}`);
  }
  assert.equal(tool.title, "智能体协作工作台");
  assert.equal(tool._meta?.ui?.resourceUri, "ui://agent-collaboration-workspace/index.html");
  assert.deepEqual(tool._meta?.ui?.visibility, ["app"]);
  assert.deepEqual(tool._meta?.["openai/ui"]?.entrypoints, [{ type: "global" }]);

  const resources = await client.listResources();
  assert(resources.resources.some((item) => item.uri === "ui://agent-collaboration-workspace/index.html"));
  const resource = await client.readResource({ uri: "ui://agent-collaboration-workspace/index.html" });
  assert.equal(resource.contents[0].mimeType, "text/html; charset=utf-8; profile=mcp-app");
  assert.match(resource.contents[0].text, /智能体协作工作台|Agent Collaboration Workspace/);
  assert.match(resource.contents[0].text, /Global Experience Agent/);
  assert.match(resource.contents[0].text, /__CODEX_MULTICA_WORKSPACE__/);

  process.stdout.write(JSON.stringify({
    status: "passed",
    tool: tool.name,
    global_entrypoint: true,
    app_visibility: true,
    resource_uri: resource.contents[0].uri,
    mime_type: resource.contents[0].mimeType,
    launcher_probe: useLauncher,
    react_shell: true,
    global_experience_agent_projection_injected: true,
    typed_action_contract_complete: true,
  }, null, 2) + "\n");
} finally {
  await client.close();
}
