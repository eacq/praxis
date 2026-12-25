import { describe, expect, it } from "vitest";
import {
  EXPLICIT_CONFIRMATION_ACTIONS,
  actionConfirmation,
  isIrreversibleAction,
} from "./action-confirmation";

describe("destructive action confirmation", () => {
  it("matches the policy annotations for explicit confirmation", () => {
    expect([...EXPLICIT_CONFIRMATION_ACTIONS]).toEqual(["ArchiveWorkItem", "Continue", "Resume"]);
  });

  it("requires confirmation for executing actions", () => {
    expect(actionConfirmation("Continue")?.irreversible).toBe(true);
    expect(actionConfirmation("Resume")?.irreversible).toBe(true);
    expect(isIrreversibleAction("Continue")).toBe(true);
    expect(isIrreversibleAction("Resume")).toBe(true);
  });

  it("requires confirmation but stays reversible for archive", () => {
    const confirmation = actionConfirmation("ArchiveWorkItem");
    expect(confirmation).not.toBeNull();
    expect(confirmation?.irreversible).toBe(false);
    expect(confirmation?.detail).toContain("archived_work_items");
  });

  it("does not gate mutating actions without an explicit confirmation rule", () => {
    for (const action of ["PlanWorkItem", "DecomposeWorkItem", "MoveWorkItem", "SaveWorkItem", "Refresh"] as const) {
      expect(actionConfirmation(action)).toBeNull();
      expect(isIrreversibleAction(action)).toBe(false);
    }
  });
});
