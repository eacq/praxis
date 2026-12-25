import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import type { WorkItem, WorkspaceSnapshot } from "../core/workspace";
import { WorkBoard } from "./work-board";

const NOW = Date.now();

function item(overrides: Partial<WorkItem> = {}): WorkItem {
  return {
    id: "wi-1",
    kind: "root-work-item",
    title: "Root item",
    status: "ready",
    workflow_status: "ready",
    agent_id: "codex-task-execution",
    assignee: { type: "agent", id: "codex-task-execution", role: "bounded-worker" },
    trigger: { type: "manual", operation: "create" },
    parent_id: null,
    attempt_count: 0,
    acceptance_criteria: [],
    merge_status: "none",
    human_review_required: false,
    created_at: "2026-10-28T08:00:00Z",
    updated_at: "2026-10-28T08:00:00Z",
    settings: { priority: "medium", labels: [], due_at: null, human_review_required: false, updated_at: null },
    ...overrides,
  } as WorkItem;
}

function workspace(overrides: Record<string, unknown> = {}): WorkspaceSnapshot {
  return {
    schema_version: 3,
    status: "active",
    generated_at: new Date(NOW - 60_000).toISOString(),
    work_items: [item()],
    interface_policy: { status: "ready" },
    task_recovery: { status: "ready", recovery_signal: { restart_required: false }, recommended_operation: "resume" },
    transport_recovery: { status: "ready" },
    resource_evidence: { status: "not-available" },
    ...overrides,
  } as unknown as WorkspaceSnapshot;
}

function render(snapshot: WorkspaceSnapshot): string {
  return renderToStaticMarkup(
    <WorkBoard
      workspace={snapshot}
      onAction={async () => {}}
      onOpenSettings={() => {}}
      onOpenMenu={() => {}}
      onSetHiddenStatuses={() => {}}
    />,
  );
}

describe("board six-state rendering", () => {
  it("marks the ready state without any state banner", () => {
    const html = render(workspace());
    expect(html).toContain('data-board-state="ready"');
    expect(html).not.toContain("board-stale-banner");
    expect(html).not.toContain("board-degraded-banner");
  });

  it("renders the empty state", () => {
    const html = render(workspace({ work_items: [] }));
    expect(html).toContain('data-board-state="empty"');
    expect(html).toContain('data-testid="board-empty-state"');
  });

  it("renders the stale state", () => {
    const generated = new Date(NOW - 45 * 60_000).toISOString();
    const html = render(workspace({ generated_at: generated }));
    expect(html).toContain('data-board-state="stale"');
    expect(html).toContain('data-testid="board-stale-banner"');
  });

  it("renders the degraded state", () => {
    const html = render(workspace({ status: "degraded" }));
    expect(html).toContain('data-board-state="degraded"');
    expect(html).toContain('data-testid="board-degraded-banner"');
  });

  it("renders the permission-limit state", () => {
    const html = render(workspace({ interface_policy: { status: "read-only" } }));
    expect(html).toContain('data-board-state="permission-limit"');
    expect(html).toContain('data-testid="board-permission-limit-banner"');
  });

  it("renders the restart-required state", () => {
    const html = render(
      workspace({ task_recovery: { status: "restart-required", recovery_signal: { restart_required: true }, recommended_operation: "resume" } }),
    );
    expect(html).toContain('data-board-state="restart-required"');
    expect(html).toContain('data-testid="board-restart-required-banner"');
  });

  it("flags projections newer than the supported schema", () => {
    const html = render(workspace({ schema_version: 4 }));
    expect(html).toContain('data-board-unknown-fields="true"');
    expect(html).toContain('data-testid="board-unknown-fields-notice"');
  });
});

describe("board decision badge", () => {
  it("renders the pending decision count on the card", () => {
    const html = render(
      workspace({ work_items: [item({ pending_decision_count: 2 })] }),
    );
    expect(html).toContain('data-machine-decision-pending="2"');
    expect(html).toContain("待决策 2");
  });

  it("omits the badge when nothing is pending", () => {
    const html = render(workspace());
    expect(html).not.toContain("data-machine-decision-pending");
  });
});

describe("parent re-evaluation hint", () => {
  it("renders the child-completed hint on a parent card", () => {
    const html = render(
      workspace({
        work_items: [
          item({
            id: "wi-parent",
            reevaluation: {
              parent_id: "wi-parent",
              required: true,
              trigger: "child-completed",
              child_ids: ["wi-child"],
              policy_ref: "config/agent-iteration-contract.json#reevaluation",
              since: "2026-10-28T08:00:00Z",
            },
          }),
        ],
      }),
    );
    expect(html).toContain('data-parent-reevaluation="child-completed"');
    expect(html).not.toContain("board-degraded-banner");
  });

  it("omits the hint when no child completion signal exists", () => {
    const html = render(workspace());
    expect(html).not.toContain("data-parent-reevaluation");
  });
});
