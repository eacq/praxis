import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

test("native bridge keeps the projection read-only and exposes a bounded loopback action adapter", async () => {
  const source = await readFile(new URL("./native-service.mjs", import.meta.url), "utf8");
  assert.match(source, /const host = "127\.0\.0\.1"/);
  assert.match(source, /request\.method !== "GET"/);
  assert.match(source, /x-codex-collaboration-token/);
  assert.match(source, /request\.method === "POST"/);
  assert.match(source, /Refresh.*InspectRecovery.*Resume.*Continue.*RouteOwner.*QueueList.*CreateWorkItem.*ArchiveWorkItem.*PlanWorkItem.*DecomposeWorkItem/);
  assert.match(source, /owner is only valid for RouteOwner/);
  assert.match(source, /Invoke-AgentCollaborationWorkspaceAction\.ps1/);
  assert.match(source, /projectionReadOnly: true/);
  assert.doesNotMatch(source, /listen\([^,]+,\s*["']0\.0\.0\.0/);
});
