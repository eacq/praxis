import { describe, expect, it } from "vitest";
import type { WorkspaceSnapshot } from "./workspace";
import {
  STALE_AFTER_MINUTES,
  SUPPORTED_PROJECTION_SCHEMA_VERSION,
  deriveBoardState,
} from "./board-state";

const NOW = Date.parse("2026-10-28T06:00:00Z");

function snapshot(overrides: Record<string, unknown> = {}): WorkspaceSnapshot {
  return {
    schema_version: SUPPORTED_PROJECTION_SCHEMA_VERSION,
    status: "active",
    generated_at: new Date(NOW - 60_000).toISOString(),
    work_items: [{ id: "workspace-task-1" }],
    interface_policy: { status: "ready" },
    task_recovery: { status: "ready", recovery_signal: { restart_required: false } },
    transport_recovery: { status: "ready" },
    resource_evidence: { status: "not-available" },
    ...overrides,
  } as unknown as WorkspaceSnapshot;
}

describe("deriveBoardState", () => {
  it("reports ready for a fresh projection", () => {
    const report = deriveBoardState(snapshot(), NOW);
    expect(report.state).toBe("ready");
    expect(report.unknown_fields).toBe(false);
    expect(report.stale_minutes).toBeCloseTo(1, 1);
  });

  it("reports empty when no work items are projected", () => {
    expect(deriveBoardState(snapshot({ work_items: [] }), NOW).state).toBe("empty");
  });

  it("reports stale after the freshness boundary", () => {
    const generated = new Date(NOW - (STALE_AFTER_MINUTES + 5) * 60_000).toISOString();
    const report = deriveBoardState(snapshot({ generated_at: generated }), NOW);
    expect(report.state).toBe("stale");
    expect(report.stale_minutes).toBeGreaterThan(STALE_AFTER_MINUTES);
  });

  it("reports restart-required for either recovery snapshot", () => {
    const viaTask = deriveBoardState(
      snapshot({ task_recovery: { status: "restart-required", recovery_signal: { restart_required: true } } }),
      NOW,
    );
    expect(viaTask.state).toBe("restart-required");

    const viaTransport = deriveBoardState(snapshot({ transport_recovery: { status: "restart-required" } }), NOW);
    expect(viaTransport.state).toBe("restart-required");
  });

  it("reports permission-limit for a non-ready interface policy", () => {
    const report = deriveBoardState(snapshot({ interface_policy: { status: "read-only" } }), NOW);
    expect(report.state).toBe("permission-limit");
  });

  it("reports degraded when a projection source degrades", () => {
    expect(deriveBoardState(snapshot({ status: "degraded" }), NOW).state).toBe("degraded");
    expect(
      deriveBoardState(snapshot({ task_recovery: { status: "unavailable", recovery_signal: { restart_required: false } } }), NOW)
        .state,
    ).toBe("degraded");
  });

  it("flags projections newer than the supported schema without blocking rendering", () => {
    const report = deriveBoardState(
      snapshot({ schema_version: SUPPORTED_PROJECTION_SCHEMA_VERSION + 1 }),
      NOW,
    );
    expect(report.unknown_fields).toBe(true);
    expect(report.state).toBe("ready");
  });

  it("keeps restart-required above other states", () => {
    const report = deriveBoardState(
      snapshot({
        status: "degraded",
        interface_policy: { status: "read-only" },
        task_recovery: { status: "restart-required", recovery_signal: { restart_required: true } },
      }),
      NOW,
    );
    expect(report.state).toBe("restart-required");
  });
});
