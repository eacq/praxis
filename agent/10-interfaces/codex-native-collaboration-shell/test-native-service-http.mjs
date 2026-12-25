import assert from "node:assert/strict";
import test from "node:test";

process.env.NODE_ENV = "test";
process.env.CODEX_NATIVE_COLLAB_TOKEN = "a".repeat(64);
process.env.CODEX_NATIVE_COLLAB_PORT = "9766";
process.env.CODEX_NATIVE_COLLAB_ROOT = "F:\\codex";
process.env.CODEX_NATIVE_COLLAB_REFRESH_MS = "0";

const { createNativeService } = await import("./native-service.mjs");
const server = createNativeService();
await new Promise((resolve) => server.listen(9766, "127.0.0.1", resolve));
test.after(() => new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve())));

test("native HTTP bridge authenticates and executes only bounded workspace actions", async () => {
  const health = await fetch("http://127.0.0.1:9766/health");
  assert.equal(health.status, 200);
  const healthBody = await health.json();
  assert.equal(healthBody.projectionReadOnly, true);
  assert.equal(healthBody.mutationEndpoints, true);
  assert.deepEqual(healthBody.actionAllowlist, ["Refresh", "InspectRecovery", "Resume", "Continue", "RouteOwner", "QueueList", "MoveWorkItem", "UpdateWorkItemSettings", "AskWorkItem", "SaveWorkItem", "RepairError", "RepairErrorCluster", "CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem"]);

  const forbidden = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ action: "Refresh" }),
  });
  assert.equal(forbidden.status, 403);

  const action = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "Refresh" }),
  });
  assert.equal(action.status, 200);
  const actionBody = await action.json();
  assert.equal(actionBody.status, "passed");
  assert.equal(actionBody.action, "Refresh");
  assert.equal(actionBody.authority, "global-experience-agent");
  assert.match(actionBody.projection.session_id, /^global-experience-[A-Za-z0-9-]+$/);

  const unknown = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "Unknown" }),
  });
  assert.equal(unknown.status, 502);
  assert.equal((await unknown.json()).status, "action-failed");

  const missingMovePayload = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "MoveWorkItem" }),
  });
  assert.equal(missingMovePayload.status, 502);
  assert.match((await missingMovePayload.json()).message, /MoveWorkItem requires/);

  const missingSettingsPayload = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "UpdateWorkItemSettings", workItemId: "fixture" }),
  });
  assert.equal(missingSettingsPayload.status, 502);
  assert.match((await missingSettingsPayload.json()).message, /UpdateWorkItemSettings requires/);

  const missingPlanPayload = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "PlanWorkItem" }),
  });
  assert.equal(missingPlanPayload.status, 502);
  assert.match((await missingPlanPayload.json()).message, /PlanWorkItem requires workItemId/);

  const missingCreatePayload = await fetch("http://127.0.0.1:9766/api/actions", {
    method: "POST",
    headers: { "Content-Type": "application/json", "X-Codex-Collaboration-Token": "a".repeat(64) },
    body: JSON.stringify({ action: "CreateWorkItem" }),
  });
  assert.equal(missingCreatePayload.status, 502);
  assert.match((await missingCreatePayload.json()).message, /CreateWorkItem requires/);
});
