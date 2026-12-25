import { describe, expect, it } from "vitest";
import { breadcrumbTrail, describeOwnerRationale, planNodeState, resourceEvidenceBadges, summarizePlanGraph } from "../core/workspace";
import type { DecisionRequest, PlanningEdge, PlanningGraph, PlanningNode, WorkItem } from "../core/workspace";

function node(id: string, overrides: Partial<PlanningNode> = {}): PlanningNode {
  return {
    id,
    kind: "execute",
    title: id,
    status: "pending",
    owner: "codex-task-execution",
    inputs: [],
    outputs: [],
    depends_on: [],
    acceptance: [],
    resource_estimate: { status: "estimate", basis: "declared" },
    attempt_ref: null,
    rerun_policy: "",
    ...overrides,
  };
}

function graph(nodes: PlanningNode[], edges: PlanningEdge[], current: string): PlanningGraph {
  return { version: 3, nodes, ports: [], edges, groups: [], current_node: current, layout: { type: "flow", direction: "left-to-right", renderer: "shell-owned" } } as unknown as PlanningGraph;
}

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

describe("Plan graph surfaces", () => {
  it("summarizes nodes, edges and the current node", () => {
    const g = graph([node("a"), node("b")], [{ id: "e1", from: "a", to: "b", kind: "depends", status: "ready" }], "b");
    expect(summarizePlanGraph(g)).toMatchObject({ nodes: 2, edges: 1, current: "b", currentKind: "execute" });
  });

  it("returns an empty summary for a missing graph", () => {
    expect(summarizePlanGraph(undefined)).toEqual({ nodes: 0, edges: 0, current: "", currentKind: "", rerunNodeIds: [] });
    expect(summarizePlanGraph(null)).toEqual({ nodes: 0, edges: 0, current: "", currentKind: "", rerunNodeIds: [] });
  });

  it("lists nodes that declare a local rerun policy", () => {
    const g = graph([node("a", { rerun_policy: "local only" }), node("b")], [], "a");
    expect(summarizePlanGraph(g).rerunNodeIds).toEqual(["a"]);
  });

  it("marks the current node", () => {
    const g = graph([node("a"), node("b")], [], "b");
    expect(planNodeState(g.nodes[1], g)).toBe("current");
  });

  it("marks completed and blocked nodes", () => {
    expect(planNodeState(node("a", { status: "completed" }), null)).toBe("done");
    expect(planNodeState(node("a", { status: "blocked" }), null)).toBe("blocked");
    expect(planNodeState(node("a", { status: "failed" }), null)).toBe("blocked");
  });

  it("falls back to pending for unknown node states", () => {
    expect(planNodeState(node("a", { status: "queued" }), null)).toBe("pending");
  });

  it("builds a breadcrumb from parent, title and current node", () => {
    const g = graph([node("a"), node("b", { title: "Execute" })], [], "b");
    const trail = breadcrumbTrail(item({ parent_id: "parent-1", planning: { workflow: { graph: g } } as never }));
    expect(trail).toEqual(["parent-1", "Root item", "Execute"]);
  });

  it("keeps the breadcrumb minimal without a graph", () => {
    expect(breadcrumbTrail(item())).toEqual(["Root item"]);
  });
});

describe("Resource evidence badges", () => {
  it("labels a declared estimate as estimated", () => {
    const badges = resourceEvidenceBadges(item({ planning: { resource_estimate: { status: "estimate", basis: "declared estimate" } } as never }));
    expect(badges.map((badge) => badge.state)).toEqual(["estimated"]);
  });

  it("labels durable attempts as observed", () => {
    const badges = resourceEvidenceBadges(item({ attempt_count: 2, planning: { resource_estimate: { status: "estimate", basis: "b" } } as never }));
    expect(badges[1]).toMatchObject({ state: "observed", label: "观测 2 次" });
  });

  it("never imputes numbers for unavailable evidence", () => {
    const badges = resourceEvidenceBadges(item({ planning: { resource_estimate: { status: "not-planned", basis: "" } } as never }));
    expect(badges).toEqual([{ state: "unavailable", label: "无证据", detail: "no measured or declared resource evidence" }]);
  });
});

describe("Owner rationale", () => {
  const planning = {
    owner_rationale: {
      owner: "codex-task-execution",
      source: "config/agent-owner-connections.json#capability",
      triggers: ["implementation"],
      non_triggers_checked: ["codex-architecture-iteration: boundaries"],
      matched_triggers: ["implementation"],
      basis: "longest trigger match",
      evidence_kind: "derived",
      confidence: "medium",
    },
  } as never;

  it("describes the chosen owner with its basis", () => {
    expect(describeOwnerRationale(planning)).toMatchObject({ owner: "codex-task-execution", confidence: "medium", evidenceKind: "derived" });
  });

  it("returns null when the projection has no rationale", () => {
    expect(describeOwnerRationale(undefined)).toBeNull();
    expect(describeOwnerRationale({} as never)).toBeNull();
  });

  it("keeps the non-trigger boundaries it checked", () => {
    const rationale = describeOwnerRationale(planning);
    expect(rationale?.nonTriggers).toEqual(["codex-architecture-iteration: boundaries"]);
  });

  it("defaults missing matched triggers to an empty list", () => {
    const rationale = describeOwnerRationale({ owner_rationale: { owner: "x", basis: "b" } } as never);
    expect(rationale?.matched).toEqual([]);
    expect(rationale?.evidenceKind).toBe("derived");
  });
});

describe("Decision badge counting", () => {
  it("counts only pending decisions for the badge", () => {
    const requests: DecisionRequest[] = [
      { request_id: "a", kind: "ask", status: "pending", question: "q", options: [], answer_text: null, response_value: null, created_at: "", expires_at: null },
      { request_id: "b", kind: "ask", status: "answered", question: "q", options: [], answer_text: "ok", response_value: "approve", created_at: "", expires_at: null },
    ];
    expect(requests.filter((request) => request.status === "pending")).toHaveLength(1);
  });

  it("treats a missing pending count as zero", () => {
    expect(item().pending_decision_count ?? 0).toBe(0);
  });
});
