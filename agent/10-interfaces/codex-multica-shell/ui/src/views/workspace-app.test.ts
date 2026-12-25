import { describe, expect, it, vi } from "vitest";
import { closeAfterSuccessfulAction, normalizeWorkspaceActionProjection } from "./workspace-app";

describe("Workspace action recovery", () => {
  it("keeps the active dialog and its input available when an action fails", async () => {
    const close = vi.fn();
    await expect(closeAfterSuccessfulAction(async () => false, close)).resolves.toBe(false);
    expect(close).not.toHaveBeenCalled();
  });

  it("closes the dialog only after the state transition succeeds", async () => {
    const close = vi.fn();
    await expect(closeAfterSuccessfulAction(async () => true, close)).resolves.toBe(true);
    expect(close).toHaveBeenCalledOnce();
  });

  it("normalizes raw post-action states before replacing the board projection", () => {
    const projection = normalizeWorkspaceActionProjection({ work_items: [{ id: "root-1", title: "Root", workflow_status: "todo" }] });
    expect(projection.work_items[0].workflow_status).toBe("ready");
  });
});
