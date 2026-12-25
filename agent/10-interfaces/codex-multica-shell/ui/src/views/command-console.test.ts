import { describe, expect, it } from "vitest";
import { Circle } from "lucide-react";
import { buildConsoleCommands, filterConsoleCommands, type ConsoleCommand } from "./command-console";
import type { WorkspaceSnapshot } from "../core/workspace";

const command = (label: string, keywords = label): ConsoleCommand => ({
  id: label,
  label,
  detail: "detail",
  group: "group",
  keywords,
  icon: Circle,
  run: () => undefined,
});

const workspace = {
  schema_version: 2,
  status: "active",
  model: "global-experience-agent",
  generated_at: "2026-08-12T00:00:00.000Z",
  session_id: "session-test",
  task_summaries: [],
  work_items: [{
    id: "root-1",
    kind: "root-work-item",
    title: "Review overlay",
    status: "active",
    workflow_status: "in_progress",
    agent_id: "codex-task-execution",
    assignee: { type: "agent", id: "codex-task-execution", role: "bounded-worker" },
    trigger: { type: "user", operation: "StartWork" },
    parent_id: null,
    attempt_count: 1,
    acceptance_criteria: [],
    merge_status: "none",
    human_review_required: false,
    created_at: "",
    updated_at: "",
    settings: { priority: "medium", labels: [], due_at: null, human_review_required: false, updated_at: null },
  }],
  attempts: [],
  run_events: [],
  save_point: null,
  attention_items: [],
  team: { root_agent: "global-experience-agent", selected_collaboration_mode: "single-owner", relations: [], child_count: 0, authority_inherited_not_expanded: true },
  runtime_sources: {},
  resource_evidence: { status: "available", source: null, summary: null },
  workflow: {},
  owners: [],
  information_units: [],
  functional_units: [],
  terminology_admission: { status: "admitted" },
  optimization_assessment: { status: "not-available", recommendation: "", overall_score: null, confidence: "unknown", factors: [], stages: [], extension_points: [], generated_at: null },
  mcp_servers: [],
  error_reports: [],
  vault_file: null,
  vault_files: [],
} as WorkspaceSnapshot;

describe("Unified Task Control Console", () => {
  it("filters by command labels and keywords", () => {
    expect(filterConsoleCommands([command("Resume"), command("Move task", "status in progress")], "status")).toHaveLength(1);
    expect(filterConsoleCommands([command("Resume"), command("Move task")], "")).toHaveLength(2);
  });

  it("builds context-aware mutation commands and keeps demo mutations disabled", () => {
    const selected = workspace.work_items[0];
    const args = { workspace, selected, setActiveView: () => undefined, selectWorkItem: () => undefined, onAction: async () => undefined, onOpenSettings: () => undefined, onOpenQuestion: () => undefined };
    const bridgeCommands = buildConsoleCommands({ ...args, source: "bridge" });
    const demoCommands = buildConsoleCommands({ ...args, source: "demo" });
    expect(bridgeCommands.some((entry) => entry.id === "move:root-1:review" && !entry.disabled)).toBe(true);
    expect(bridgeCommands.some((entry) => entry.id === "ask:root-1" && !entry.disabled)).toBe(true);
    expect(demoCommands.find((entry) => entry.id === "move:root-1:review")?.disabled).toBe(true);
    expect(demoCommands.find((entry) => entry.id === "ask:root-1")?.disabled).toBe(true);
  });

  it("caps results while typing and honors CJK keyword matching", () => {
    const many = Array.from({ length: 30 }, (_, index) => command(`任务 ${index + 1}`, `task ${index + 1} 任务`));
    const all = filterConsoleCommands(many, "");
    const filtered = filterConsoleCommands(many, "任务 3");
    expect(all).toHaveLength(12);
    expect(filtered.every((entry) => /任务 3/.test(entry.label))).toBe(true);
    expect(filtered.length).toBeLessThanOrEqual(12);
  });

  it("keeps read-only demo commands from mutating through the console", () => {
    const selected = workspace.work_items[0];
    const args = { workspace, selected, setActiveView: () => undefined, selectWorkItem: () => undefined, onAction: async () => undefined, onOpenSettings: () => undefined, onOpenQuestion: () => undefined };
    const demoCommands = buildConsoleCommands({ ...args, source: "demo" });
    for (const entry of demoCommands) {
      if (entry.id.startsWith("move:") || entry.id.startsWith("ask:") || entry.id.startsWith("settings:")) {
        expect(entry.disabled).toBe(true);
      }
    }
  });
});
