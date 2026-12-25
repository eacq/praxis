import { describe, expect, it } from "vitest";
import { createDemoWorkspace, normalizeWorkspace, describePhaseProgress, inspectRecoverySnapshot, loadWorkspace, toWorkflowStatus, clearVaultAssetCache, persistWorkspaceCache, readVaultAsset, readVaultFile, runWorkspaceAction } from "./workspace";
import { isAllowedVaultMarkdownPath } from "../vault-file-boundary";

function assertUtf8SafeText(value: unknown, path = "projection"): void {
  if (typeof value === "string") {
    expect(value, `${path} contains a Unicode replacement character`).not.toContain("\uFFFD");
    expect(value, `${path} contains a common Chinese mojibake marker`).not.toMatch(/鏅鸿兘|鍗忎綔|浣滃伐|瀹夸富|鈥|锛/);
    return;
  }
  if (Array.isArray(value)) {
    value.forEach((entry, index) => assertUtf8SafeText(entry, `${path}[${index}]`));
    return;
  }
  if (value && typeof value === "object") {
    Object.entries(value).forEach(([key, entry]) => assertUtf8SafeText(entry, `${path}.${key}`));
  }
}

describe("workspace projection normalization", () => {
  it("returns typed action failures from the local HTTP bridge", async () => {
    const originalBridge = window.electronBridge;
    const originalOpenAI = window.openai;
    const originalFetch = globalThis.fetch;
    window.electronBridge = undefined;
    window.openai = undefined;
    globalThis.fetch = async () => new Response(JSON.stringify({ error: "workspace_action_failed", message: "The action input can be corrected and retried." }), { status: 422, headers: { "Content-Type": "application/json" } });
    try {
      await expect(runWorkspaceAction("UpdateWorkItemSettings", { workItemId: "root-1", settings: { priority: "medium", labels: [], due_at: null, human_review_required: false } })).rejects.toThrow("The action input can be corrected and retried.");
    } finally {
      window.electronBridge = originalBridge;
      window.openai = originalOpenAI;
      globalThis.fetch = originalFetch;
    }
  });

  it("loads a selected vault file through the local HTTP boundary outside Electron", async () => {
    const originalBridge = window.electronBridge;
    const originalFetch = globalThis.fetch;
    window.electronBridge = undefined;
    globalThis.fetch = async (input) => {
      expect(String(input)).toBe("/api/vault-file?path=knowledge-vault%2F30-Knowledge%2FAgent%20Collaboration%20Workspace.md");
      return new Response(JSON.stringify({ path: "knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md", content: "# Real note\n\n## Runtime Source Adapter" }), { status: 200, headers: { "Content-Type": "application/json" } });
    };
    try {
      await expect(readVaultFile("knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md")).resolves.toEqual({
        path: "knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md",
        content: "# Real note\n\n## Runtime Source Adapter",
      });
    } finally {
      window.electronBridge = originalBridge;
      globalThis.fetch = originalFetch;
    }
  });

  it("only admits repository Markdown paths from the projected knowledge and docs roots", () => {
    expect(isAllowedVaultMarkdownPath("knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md")).toBe(true);
    expect(isAllowedVaultMarkdownPath("docs/agent-maintenance/workbench.md")).toBe(true);
    expect(isAllowedVaultMarkdownPath("knowledge-vault/../config/agent-system.json")).toBe(false);
    expect(isAllowedVaultMarkdownPath("Z:\\outside\\private.md")).toBe(false);
  });

  it("reuses successful vault assets for the same projection", async () => {
    clearVaultAssetCache();
    const original = window.electronBridge;
    let calls = 0;
    window.electronBridge = { readAgentCollaborationVaultAsset: async () => { calls += 1; return { path: "attachments/diagram.png", data_url: "data:image/png;base64,abc" }; } };
    persistWorkspaceCache(createDemoWorkspace(), "demo");
    await expect(readVaultAsset("attachments/diagram.png")).resolves.toEqual({ path: "attachments/diagram.png", dataUrl: "data:image/png;base64,abc" });
    await expect(readVaultAsset("attachments/diagram.png")).resolves.toEqual({ path: "attachments/diagram.png", dataUrl: "data:image/png;base64,abc" });
    expect(calls).toBe(1);
    window.electronBridge = original;
    clearVaultAssetCache();
  });

  it("retries a cached miss only after the projection changes", async () => {
    clearVaultAssetCache();
    const original = window.electronBridge;
    let calls = 0;
    window.electronBridge = { readAgentCollaborationVaultAsset: async () => { calls += 1; return null; } };
    persistWorkspaceCache(createDemoWorkspace(), "demo");
    await expect(readVaultAsset("attachments/missing.png")).resolves.toBeNull();
    await expect(readVaultAsset("attachments/missing.png")).resolves.toBeNull();
    expect(calls).toBe(1);
    persistWorkspaceCache({ ...createDemoWorkspace(), status: "degraded" }, "demo");
    await expect(readVaultAsset("attachments/missing.png")).resolves.toBeNull();
    expect(calls).toBe(2);
    window.electronBridge = original;
    clearVaultAssetCache();
  });
  it("treats untrusted fields defensively", () => {
    const workspace = normalizeWorkspace({
      status: 4,
      work_items: [{ id: "one", title: "任务", workflow_status: "unknown", acceptance_criteria: "bad" }],
      owners: [{ owner: "codex-self-evolution" }],
    });
    expect(workspace.status).toBe("degraded");
    expect(workspace.work_items[0].workflow_status).toBe("backlog");
    expect(workspace.work_items[0].acceptance_criteria).toEqual([]);
    expect(workspace.owners[0].id).toBe("codex-self-evolution");
  });

  it("maps the backend todo state to the frontend ready column", () => {
    expect(toWorkflowStatus("todo")).toBe("ready");
  });

  it("keeps the automatic phase-gap report source-bound for the board renderer", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      phase_progress: {
        schema_version: 1,
        phase: 1,
        phase_name: "capability-completion",
        remaining_gaps: { count: 1, total: 14, percent: 7.1, items: "relation-evolution" },
        elapsed_minutes: 197,
        expected_total_minutes: 210,
        estimated_remaining_minutes: 13,
        estimate_confidence: "provisional-owner-gate",
        phase2_allowed: false,
        phase3_allowed: false,
        current_phase: {
          number: 2,
          name: "unified-desktop-ui-interaction",
          status: "blocked",
          proof: { completed: 2, total: 3, remaining: 1, percent: 66.7 },
          gate: "native_cdp_channel",
          gate_reason: "live evidence pending",
          evidence_path: "evidence/phase2.json",
          phase3_status: "gated",
        },
      },
    });
    expect(workspace.phase_progress?.remaining_gaps).toEqual({ count: 1, total: 14, percent: 7.1, items: ["relation-evolution"] });
    expect(workspace.phase_progress?.elapsed_minutes).toBe(197);
    expect(workspace.phase_progress?.estimated_remaining_minutes).toBe(13);
    expect(workspace.phase_progress?.expected_total_minutes).toBe(210);
    expect(workspace.phase_progress?.estimate_confidence).toBe("provisional-owner-gate");
    expect(workspace.phase_progress?.phase2_allowed).toBe(false);
    expect(workspace.phase_progress?.phase3_allowed).toBe(false);
    expect(workspace.phase_progress?.current_phase.proof).toEqual({ completed: 2, total: 3, remaining: 1, percent: 66.7 });
    expect(workspace.phase_progress?.current_phase.gate).toBe("native_cdp_channel");
    const expiredEstimate = normalizeWorkspace({ phase_progress: { remaining_gaps: { count: 1, total: 14, percent: 7.1 }, estimated_remaining_minutes: null } });
    expect(expiredEstimate.phase_progress?.estimated_remaining_minutes).toBeNull();
    expect(expiredEstimate.phase_progress?.estimate_status).toBe("unknown");
    expect(expiredEstimate.phase_progress?.current_phase.status).toBe("unavailable");
    expect(expiredEstimate.phase_progress?.current_phase.proof).toEqual({ completed: 0, total: 0, remaining: 0, percent: 0 });
  });

  it("derives phase language from the current plan projection", () => {
    const phaseOne = normalizeWorkspace({ phase_progress: { phase2_allowed: true, phase3_allowed: false, current_phase: { number: 1, name: "automation-continuity", status: "ready", proof: { completed: 3, total: 3, remaining: 0, percent: 100 }, gate_reason: "phase 1 accepted" } } }).phase_progress!;
    expect(describePhaseProgress(phaseOne)).toEqual({
      headline: "阶段 1 · automation-continuity",
      current: "当前阶段 1：验证完成 · 验收证据缺口 0/3（剩余 0%）· phase 1 accepted",
      transition: "阶段 2 已开放",
    });

    const phaseTwo = normalizeWorkspace({ phase_progress: { phase2_allowed: true, phase3_allowed: false, current_phase: { number: 2, name: "workspace-state-interaction", status: "blocked", proof: { completed: 0, total: 2, remaining: 2, percent: 0 }, gate_reason: "visual evidence pending" } } }).phase_progress!;
    expect(describePhaseProgress(phaseTwo).transition).toBe("阶段 3 门禁");
  });

  it("admits the learned outline projection through the safe normalization boundary", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      work_items: [{
        id: "outline-task",
        title: "任务大纲",
        outline_summary: {
          schema_version: 1,
          model: "agent-work-item-outline-summary",
          status: "ready",
          work_item_id: "outline-task",
          headline: "任务大纲",
          status_line: "第 2 轮 | 执行 | 50%",
          current_focus: "验证真实投射",
          detail_count: 1,
          timeline_count: 1,
          owner: "codex-self-evolution",
          state_contract: "read-only projection",
          failure_boundary: "missing optional evidence degrades one section",
          extension_points: { panel: "workspace.outline.panel.v1", action_adapter: "workspace.typed-action-bridge" },
          provenance: { source: "workspace projection", source_refs: ["durable-state"] },
          secret_payload: "must-not-survive",
        },
        summary_details: [{ id: "goal", summary: "真实目标", items: ["验收"], source_refs: ["durable-state"], secret_payload: "must-not-survive" }],
        summary_timeline: [{ type: "turn_finished", timestamp: "2026-08-13T00:01:00Z", summary: "passed", secret_payload: "must-not-survive" }],
      }],
    });
    const item = workspace.work_items[0];
    expect(item.outline_summary?.model).toBe("agent-work-item-outline-summary");
    expect(item.outline_summary?.extension_points.panel).toBe("workspace.outline.panel.v1");
    expect(item.summary_details?.[0]).toEqual({ id: "goal", summary: "真实目标", items: ["验收"], source_refs: ["durable-state"] });
    expect(item.summary_timeline?.[0].type).toBe("turn_finished");
    expect(JSON.stringify(item)).not.toContain("must-not-survive");
  });

  it("admits aggregate resource optimization metrics and drops unknown payloads", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      resource_optimization: {
        schema_version: 1,
        model: "agent-resource-optimization-snapshot",
        status: "ready",
        owner: "codex-self-evolution",
        durable_source: ".codex/project/global-experience-agent-last-run.json",
        policy_source: "config/loopx-resource-policy.json",
        state_contract: "read-only ledger derivation",
        failure_boundary: "missing metrics degrade locally",
        proving_validator: "scripts/Test-AgentResourceOptimizationSnapshot.ps1",
        scope: "workspace",
        quality_floor: ["required_validation"],
        timing_layers: ["user_outcome", "agent_session", "controller_operation", "tool_wait", "recovery_retry", "validation_writeback", "resource_version"],
        metrics: { observed_dimensions: ["time", "tokens", "memory", "storage"], observed_count: 4, time_seconds: 1.5, cache_hit_percent: 80, cache_miss_tokens: 200, working_set_bytes: 1024, secret_payload: "must-not-survive" },
        strategies: [{ id: "incremental-context-reuse", label: "Incremental context reuse", status: "effective", summary: "80% cache hit", action: "continue-same-session", reversible: true, evidence: ["metrics.cache_hit_percent"], authority_boundary: "recommendation only", secret_payload: "must-not-survive" }],
        extension_points: { panel: "workspace.resource-optimization.panel.v1", renderer: "workspace.resource-optimization.renderer.v1", navigation: "workspace.resource-optimization.navigation.v1", action_adapter: "workspace.resource-optimization.action-adapter.v1", validator: "scripts/Test-AgentResourceOptimizationSnapshot.ps1" },
        provenance: { source: "durable-ledger", source_status: "persisted", generated_at: "2026-08-13T00:00:00Z", redaction: "allowlisted aggregate metrics only" },
        authority_boundary: "read-only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.resource_optimization?.schema_version).toBe(1);
    expect(workspace.resource_optimization?.metrics.cache_hit_percent).toBe(80);
    expect(workspace.resource_optimization?.strategies[0].action).toBe("continue-same-session");
    expect(workspace.resource_optimization?.extension_points.panel).toBe("workspace.resource-optimization.panel.v1");
    expect(JSON.stringify(workspace.resource_optimization)).not.toContain("must-not-survive");
  });

  it("admits allowlisted task recovery state and drops unknown payloads", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      task_recovery: {
        schema_version: 1,
        model: "agent-task-recovery-snapshot",
        status: "ready",
        owner: "codex-self-evolution",
        session_id: "global-experience-demo",
        phase: "idle",
        work_status: "ready",
        turn_count: 63,
        pending_write_count: 0,
        queue_counts: { steer: 0, follow_up: 0, next_turn: 2, secret_payload: "must-not-survive" },
        checkpoint: { id: "save-1", accepted: true, operation: "StoreMemory", snapshot_id: "snapshot-1", created_at: "2026-08-13T00:00:00Z", secret_payload: "must-not-survive" },
        recovery_signal: { restart_required: false, interrupted_operation: false, recent_event: { type: "recovery_completed", timestamp: "2026-08-13T00:00:01Z", resume_boundary: "accepted save point", secret_payload: "must-not-survive" } },
        recommended_operation: "Continue",
        reasons: ["accepted save point is ready"],
        durable_sources: ["durable session state"],
        state_contract: "read-only recovery derivation",
        failure_boundary: "missing evidence degrades locally",
        proving_validator: "scripts/Test-AgentCollaborationWorkspace.ps1",
        extension_points: { panel: "workspace.task-recovery.panel.v1", renderer: "workspace.task-recovery.renderer.v1", navigation: "workspace.task-recovery.overview-navigation.v1", action_adapter: "workspace.typed-action-bridge.Resume-or-Continue", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "selected durable GEA session", source_status: "loaded", generated_at: "2026-08-13T00:00:00Z", redaction: "allowlisted recovery metadata only" },
        authority_boundary: "recommendation only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.task_recovery?.schema_version).toBe(1);
    expect(workspace.task_recovery?.recommended_operation).toBe("Continue");
    expect(workspace.task_recovery?.checkpoint?.accepted).toBe(true);
    expect(workspace.task_recovery?.extension_points.panel).toBe("workspace.task-recovery.panel.v1");
    expect(JSON.stringify(workspace.task_recovery)).not.toContain("must-not-survive");
  });

  it("keeps provider quota and LoopX slot authority separate", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      provider_quota: {
        schema_version: 1,
        model: "agent-provider-quota-snapshot",
        status: "blocked",
        owner: "codex-runtime-environments",
        provider_state: "exhausted",
        observed: true,
        source: "host_provider_signal",
        blocker: { type: "provider_quota_exhausted", reason: "usage limit reached", secret_payload: "must-not-survive" },
        attempt_action: "stop_current_attempt",
        automation_status: "ACTIVE",
        allow_immediate_retry: false,
        poll_allowed: false,
        loopx_slots_are_separate: true,
        loopx_slot_spend_allowed: false,
        reentry_condition: { mode: "event", event: "provider_quota_state_changed_to_available", explicit_signal_required: true, poll_allowed: false, same_state_action: "hold_current_attempt_without_polling", secret_payload: "must-not-survive" },
        state_contract: "read-only provider quota projection",
        failure_boundary: "no polling, retry, or slot spend",
        proving_validator: "scripts/Test-ProviderQuotaContinuity.ps1",
        extension_points: { panel: "workspace.agent-provider-quota.panel.v1", renderer: "workspace.agent-provider-quota.renderer.v1", action_adapter: "workspace.typed-action-bridge.InspectRecovery", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "provider-quota-state.json", source_status: "loaded", generated_at: "2026-08-15T00:00:00Z", redaction: "allowlisted metadata only" },
        authority_boundary: "read-only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.provider_quota?.status).toBe("blocked");
    expect(workspace.provider_quota?.provider_state).toBe("exhausted");
    expect(workspace.provider_quota?.loopx_slots_are_separate).toBe(true);
    expect(workspace.provider_quota?.loopx_slot_spend_allowed).toBe(false);
    expect(workspace.provider_quota?.reentry_condition?.event).toBe("provider_quota_state_changed_to_available");
    expect(workspace.provider_quota?.extension_points.action_adapter).toBe("workspace.typed-action-bridge.InspectRecovery");
    expect(JSON.stringify(workspace.provider_quota)).not.toContain("must-not-survive");
  });

  it("normalizes three-layer recovery parity without admitting unknown payloads", () => {
    const workspace = normalizeWorkspace({ fusion_projection: {
      schema_version: 1, model: "agent-fusion-projection-parity-snapshot", status: "ready", owner: "codex-self-evolution",
      cycle: { cycle_id: "cycle-r3", plan_cycle_id: "cycle-r3", current_phase_id: "phase3", plan_phase_id: "phase3", bound: true, accepted_rows: 1, total_rows: 1 },
      workspace_service: { projection_status: "active", typed_action_bridge: "bridge.ps1", mutation_from_projection: false, state_transition_source: "durable state" },
      gea_runtime: { session_id: "session-1", phase: "idle", latest_queue_todo_id: "todo_phase3", pending_write_count: 0, save_point: { id: "save-1", accepted: true, operation: "StoreMemory", secret_payload: "must-not-survive" }, queue_and_savepoint_stable: true },
      continuation_alignment: { status: "aligned", gea_next_todo_id: "todo_phase3", phase_next_todo_id: "todo_phase3", loopx_active_todo_id: "todo_phase3", aligned: true, loopx_source_status: "loaded", required_capabilities: ["shell", "filesystem_write", "agent_todos", "goal_boundary"], capability_source: "current todo", mismatch_diagnostics: { status: "clear", reason_code: "aligned", disagreeing_sources: [], reentry_condition: { mode: "event", event: "continuation_sources_changed", condition: "gea_next_turn_phase_continuation_and_loopx_claimed_advancement_are_present_and_equal", retry_allowed: false, provider_mutation_allowed: false, native_probe_required: false, loopx_slot_spend_allowed: false }, secret_payload: "must-not-survive" }, secret_payload: "must-not-survive" },
      llm_integration: { status: "bounded-ready", independent_from_native: true, provider_and_model_routing: { status: "ready", source: "routing", credentials_projected: false }, tool_schema_compatibility: { status: "ready", source: "typed interface", unknown_capability_invented: false }, streaming_and_transport: { status: "ready", restart_required_exit: "restart-required", automatic_retry: "disabled_after_classification" }, context_and_tokens: { status: "measured", source: "ledger", completion_claim_from_missing_usage: false }, official_usage_limits: { status: "ready", provider_state: "available", blocker_type: "", loopx_slots_are_separate: true, loopx_slot_spend_allowed: false, polling_from_projection: false }, privacy_and_credentials: { status: "gated", credential_values_projected: false, raw_private_trace_projected: false }, retries_and_fallback: { status: "bounded", blind_retry: false, native_codex_fallback: true, transport_recovery_owner: "codex-self-evolution" }, observability: { status: "ready", runtime_source_status: "active", resource_evidence_status: "measured", continuation_alignment_status: "aligned", cycle_id: "cycle-r3", session_id: "session-1" }, raw_prompt: "must-not-survive" },
      cross_layer_checks: [{ id: "continuation-todo-alignment", passed: true, layers: ["GEA", "Workspace", "LoopX"], secret_payload: "must-not-survive" }],
      state_contract: "read-only", failure_boundary: "attention on drift", proving_validator: "workspace.test.ts", extension_points: { panel: "panel", renderer: "renderer", action_adapter: "adapter", validator: "validator" }, provenance: { source: "current sources", generated_at: "2026-08-15T00:00:00Z", redaction: "allowlisted" }, authority_boundary: "evidence only",
    } });
    expect(workspace.fusion_projection?.continuation_alignment).toMatchObject({ aligned: true, loopx_active_todo_id: "todo_phase3", required_capabilities: ["shell", "filesystem_write", "agent_todos", "goal_boundary"] });
    expect(workspace.fusion_projection?.llm_integration).toMatchObject({ status: "bounded-ready", streaming_and_transport: { restart_required_exit: "restart-required", automatic_retry: "disabled_after_classification", status: "ready" }, privacy_and_credentials: { credential_values_projected: false, raw_private_trace_projected: false, status: "gated" } });
    expect(JSON.stringify(workspace.fusion_projection)).not.toContain("must-not-survive");
  });

  it("normalizes typed continuation mismatch diagnostics without granting recovery authority", () => {
    const workspace = normalizeWorkspace({ fusion_projection: {
      continuation_alignment: {
        status: "attention", gea_next_todo_id: "todo_gea", phase_next_todo_id: "todo_phase", loopx_active_todo_id: "todo_loopx", aligned: false, loopx_source_status: "loaded", required_capabilities: ["shell"], capability_source: "current todo",
        mismatch_diagnostics: { status: "diagnosed", reason_code: "todo_id_mismatch", disagreeing_sources: ["gea_next_turn", "phase_continuation", "loopx_claimed_advancement", "provider_secret"], reentry_condition: { mode: "event", event: "continuation_sources_changed", condition: "gea_next_turn_phase_continuation_and_loopx_claimed_advancement_are_present_and_equal", retry_allowed: false, provider_mutation_allowed: false, native_probe_required: false, loopx_slot_spend_allowed: false, raw_trace: "must-not-survive" }, secret_payload: "must-not-survive" },
      },
    } });
    expect(workspace.fusion_projection?.continuation_alignment.mismatch_diagnostics).toMatchObject({ status: "diagnosed", reason_code: "todo_id_mismatch", disagreeing_sources: ["gea_next_turn", "phase_continuation", "loopx_claimed_advancement"], reentry_condition: { event: "continuation_sources_changed", retry_allowed: false, provider_mutation_allowed: false, native_probe_required: false, loopx_slot_spend_allowed: false } });
    expect(JSON.stringify(workspace.fusion_projection?.continuation_alignment)).not.toContain("must-not-survive");
    expect(JSON.stringify(workspace.fusion_projection?.continuation_alignment)).not.toContain("provider_secret");
  });

  it("inspects a blocked provider without polling, retrying, mutating state, or spending a LoopX slot", () => {
    const workspace = createDemoWorkspace();
    if (!workspace.provider_quota) throw new Error("demo provider quota fixture is missing");
    workspace.provider_quota.status = "blocked";
    workspace.provider_quota.provider_state = "exhausted";
    workspace.provider_quota.blocker = { type: "provider_quota_exhausted", reason: "usage limit reached" };
    workspace.provider_quota.reentry_condition = { mode: "event", event: "provider_quota_state_changed_to_available", explicit_signal_required: true, poll_allowed: false, same_state_action: "hold_current_attempt_without_polling" };
    const before = JSON.stringify(workspace);
    const result = inspectRecoverySnapshot(workspace);
    expect(result.decision.disposition).toBe("defer_until_event");
    expect(result.decision.recommended_operation).toBe("wait_for_explicit_provider_signal");
    expect(result.decision.recommendation_is_allowlisted).toBe(true);
    expect(result.decision.execution_authorized).toBe(false);
    expect(result.provider.reentry_event).toBe("provider_quota_state_changed_to_available");
    expect(result.provider.poll_allowed).toBe(false);
    expect(result.loopx.slot_spend_allowed).toBe(false);
    expect(result.state_transition).toMatchObject({ from: "projected", to: "inspected", durable_state_changed: false, provider_state_changed: false, polling_triggered: false, retry_triggered: false, loopx_slot_spend: "none" });
    expect(JSON.stringify(workspace)).toBe(before);
  });

  it("uses the same typed recovery inspection in demo mode", async () => {
    const originalBridge = window.electronBridge;
    const originalOpenAI = window.openai;
    const originalFetch = globalThis.fetch;
    window.electronBridge = undefined;
    window.openai = undefined;
    globalThis.fetch = async () => { throw new Error("demo fixture has no HTTP bridge"); };
    try {
      await loadWorkspace({ bypassCache: true });
      const result = await runWorkspaceAction("InspectRecovery");
      expect(result.status).toBe("passed");
      expect(result.action).toBe("InspectRecovery");
      expect(result.operation).toMatchObject({ result: "recovery-inspected", read_only: true, state_transition: { from: "projected", to: "inspected", polling_triggered: false, loopx_slot_spend: "none" } });
    } finally {
      window.electronBridge = originalBridge;
      window.openai = originalOpenAI;
      globalThis.fetch = originalFetch;
    }
  });

  it("admits allowlisted source-output-evidence links and drops raw payloads", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      evidence_trace: {
        schema_version: 1,
        model: "agent-source-output-evidence-trace",
        status: "ready",
        owner: "codex-experience-capture",
        session_id: "global-experience-demo",
        trace_count: 1,
        complete_trace_count: 1,
        traces: [{ trace_id: "trace-1", turn: 7, operation: "StoreMemory", status: "complete", source: { node_id: "source-1", snapshot_id: "snapshot-1", goal_sha256: "goal-hash", authority_sha256: "authority-hash", resource_refs: ["source.ps1"], secret_payload: "must-not-survive" }, output: { node_id: "output-1", operation: "StoreMemory", result_kind: "memory-stored", artifact_refs: ["memory.db"], secret_payload: "must-not-survive" }, evidence: { node_id: "evidence-1", save_point_id: "save-1", accepted: true, snapshot_id: "snapshot-1", git_head: "head", secret_payload: "must-not-survive" }, links: [{ from: "source-1", to: "output-1", relation: "produced", secret_payload: "must-not-survive" }, { from: "output-1", to: "evidence-1", relation: "proved_by" }] }],
        durable_sources: ["append-only GEA turn events"],
        state_contract: "read-only linkage",
        failure_boundary: "partial stages stay partial",
        proving_validator: "scripts/Test-AgentCollaborationWorkspace.ps1",
        extension_points: { panel: "workspace.evidence-trace.panel.v1", renderer: "workspace.evidence-trace.renderer.v1", navigation: "workspace.evidence-trace.attempt-navigation.v1", action_adapter: "workspace.read-only-evidence-navigation", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "selected durable events", source_status: "loaded", generated_at: "2026-08-13T00:00:00Z", redaction: "allowlisted metadata" },
        authority_boundary: "read-only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.evidence_trace?.traces[0].source?.snapshot_id).toBe("snapshot-1");
    expect(workspace.evidence_trace?.traces[0].output?.result_kind).toBe("memory-stored");
    expect(workspace.evidence_trace?.traces[0].evidence?.save_point_id).toBe("save-1");
    expect(workspace.evidence_trace?.traces[0].links).toHaveLength(2);
    expect(JSON.stringify(workspace.evidence_trace)).not.toContain("must-not-survive");
  });

  it("projects the adopted cache-first capability routing contract without exposing raw policy payloads", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      capability_routing: {
        schema_version: 1,
        model: "agent-capability-routing-snapshot",
        status: "ready",
        owner: "codex-self-evolution",
        policy_status: "active",
        terminal_goal: "Route the smallest useful capability on demand",
        catalog: {
          read_mode: "cache-first",
          refresh_mode: "explicit-or-background",
          unknown_cache: "return-known-empty",
          known_empty_cache: "valid-empty",
          stale_surface: "eventually-consistent",
          never_block_on_external_capability: true,
          fields: ["capability_id", "owner"],
        },
        exposure: {
          pools: [{ id: "deferred", meaning: "on-demand", defer_mode: "auto" }],
          route_sequence: ["classify-intent", "read-cached-capability-catalog", "invoke"],
          meta_operations: ["search", "inspect", "invoke"],
          auto_defer_guard: { enabled: true, requires: ["no_approval_gated_capability_is_hidden"], fallback: "keep-inline" },
        },
        gates: {
          approval_required_capabilities: "always-inline",
          deferred_route_may_bypass_gate: false,
          intent_labels_grant_authority: false,
          arbitrary_code_execution: "disabled-by-default",
          external_mcp_refresh: "on-demand",
        },
        resource_versions: { economy: { default_surface: "inline" } },
        durable_sources: ["config/agent-capability-routing-policy.json"],
        state_contract: "read-only cache-first routing projection",
        failure_boundary: "missing policy degrades locally",
        proving_validator: "scripts/Test-AgentCapabilityRoutingPolicy.ps1",
        extension_points: { panel: "workspace.capability-routing.panel.v1", renderer: "workspace.capability-routing.renderer.v1", navigation: "workspace.capability-routing.search-inspect-invoke-navigation.v1", action_adapter: "workspace.typed-action-bridge.capability-routing", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "config/agent-capability-routing-policy.json", source_commit: "abc123", generated_at: "2026-08-14T00:00:00Z", redaction: "allowlisted policy fields only" },
        authority_boundary: "read-only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.capability_routing?.catalog.read_mode).toBe("cache-first");
    expect(workspace.capability_routing?.exposure.meta_operations).toEqual(["search", "inspect", "invoke"]);
    expect(workspace.capability_routing?.gates.deferred_route_may_bypass_gate).toBe(false);
    expect(workspace.capability_routing?.extension_points.panel).toBe("workspace.capability-routing.panel.v1");
    expect(JSON.stringify(workspace.capability_routing)).not.toContain("must-not-survive");
  });

  it("projects memory as a registered skill while keeping content and structure writes out of the snapshot", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      memory_skill: {
        schema_version: 1,
        model: "agent-memory-as-skill-snapshot",
        status: "ready",
        owner: "experience-memory-agent",
        authority_owner: "global-experience-agent",
        policy_status: "active",
        capability_kind: "registered-functional-unit",
        operations: [
          { id: "StoreMemory", action: "write-or-upsert", owner: "codex-experience-capture", authority: "owner-routed", read_before_write: true },
          { id: "SearchMemory", action: "read", owner: "codex-conversation-continuity", authority: "owner-routed", read_before_write: false },
        ],
        memory_state: { root: ".codex/project/agent-memory", database_status: "available", snapshot_status: "available", database_bytes: 128, snapshot_bytes: 256, content_exposed: false },
        memory_types: ["decision", "workflow"],
        memory_layers: ["episodic", "frozen"],
        diagnostics: ["write_search_ratio"],
        durable_sources: ["config/agent-memory-skill-policy.json", "agent/40-runtime/Invoke-AgentMemoryStore.py"],
        state_contract: "read-only aggregate memory capability projection",
        failure_boundary: "missing state degrades locally",
        proving_validator: "scripts/Test-AgentMemorySystem.ps1",
        extension_points: { panel: "workspace.agent-memory.panel.v1", renderer: "workspace.agent-memory.renderer.v1", navigation: "workspace.agent-memory.operation-navigation.v1", action_adapter: "workspace.typed-action-bridge.agent-memory", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "config/agent-memory-skill-policy.json", backend: "agent/40-runtime/Invoke-AgentMemoryStore.py", generated_at: "2026-08-14T00:00:00Z", redaction: "aggregate only" },
        authority_boundary: "registered operations only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.memory_skill?.operations[0].read_before_write).toBe(true);
    expect(workspace.memory_skill?.memory_state.content_exposed).toBe(false);
    expect(workspace.memory_skill?.extension_points.action_adapter).toBe("workspace.typed-action-bridge.agent-memory");
    expect(JSON.stringify(workspace.memory_skill)).not.toContain("must-not-survive");
  });

  it("projects chunking retrieval as source-bound evidence narrowing with explicit refusal and owner gates", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      chunking_retrieval: {
        schema_version: 1,
        model: "agent-chunking-retrieval-snapshot",
        status: "ready",
        owner: "codex-information-gathering",
        policy_status: "active",
        capability_kind: "retrieval-evidence-functional-unit",
        input_contract: { preferred_source: "Document/Chunk", accepted_sources: ["plain text"], required_chunk_fields: ["id", "text"], optional_chunk_fields: ["page"] },
        layers: [{ id: "L1", name: "flat chunking and retrieval", default: true, strategies: ["recursive"], local_baseline: "recursive chunking plus BM25-lite lexical retrieval", gate: "", use_when: "standard RAG" }],
        local_baseline: "recursive chunking plus BM25-lite lexical retrieval",
        runner: { path: "runner.ps1", python: "runner.py", test: "test.ps1", dependencies: "python standard library only", status: "available" },
        calibration: { steps: ["retrieve_top_k", "apply_refusal_threshold"], local_rerank: "deterministic", default_temperature: 1, default_refusal_threshold: 0.35, refusal_rule: "refuse below threshold" },
        metrics: ["recall_at_3", "mrr", "expected_calibration_error"],
        minimum_baseline: { recall_at_3: 1, mrr: 0.5, false_accept_rate: 0 },
        authority: { allowed_without_extra_gate: ["local retrieval"], requires_owner_gate: ["embedding provider use"], privacy_rule: "private local", source_verification_rule: "source remains proof" },
        durable_sources: ["config/agent-chunking-retrieval-policy.json"],
        state_contract: "read-only projection",
        failure_boundary: "refuse when confidence is low",
        proving_validator: "scripts/Test-AgentChunkingRetrieval.ps1",
        extension_points: { panel: "workspace.agent-chunking-retrieval.panel.v1", renderer: "workspace.agent-chunking-retrieval.renderer.v1", navigation: "workspace.agent-chunking-retrieval.query-evidence-navigation.v1", action_adapter: "workspace.typed-action-bridge.agent-chunking-retrieval", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "config/agent-chunking-retrieval-policy.json", runner: "runner.ps1", generated_at: "2026-08-14T00:00:00Z", redaction: "policy only" },
        authority_boundary: "retrieval narrows evidence only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.chunking_retrieval?.local_baseline).toContain("BM25-lite");
    expect(workspace.chunking_retrieval?.calibration.default_refusal_threshold).toBe(0.35);
    expect(workspace.chunking_retrieval?.extension_points.action_adapter).toBe("workspace.typed-action-bridge.agent-chunking-retrieval");
    expect(JSON.stringify(workspace.chunking_retrieval)).not.toContain("must-not-survive");
  });

  it("projects skill invocation governance without turning policy metadata into an invocation", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      skill_invocation_governance: {
        schema_version: 1,
        model: "agent-skill-invocation-governance-snapshot",
        status: "ready",
        owner: "codex-self-evolution",
        architecture_owner: "codex-architecture-iteration",
        policy_status: "active",
        capability_kind: "skill-invocation-governance",
        source: { primary: "https://github.com/mattpocock/skills", commit: "ed37663", adaptation: "method-source-only", installation_decision: "do-not-install-upstream-skills-by-default" },
        invocation_classes: [{ id: "model_invoked", local_mapping: "owner-routed", allowed_callers: ["human", "llm"], description_rule: "trigger-focused", context_or_cognitive_load_rule: "short" }, { id: "user_invoked", local_mapping: "human router", allowed_callers: ["human"], description_rule: "summary", context_or_cognitive_load_rule: "router" }],
        information_hierarchy: { active_top_level_owner_count: 23, max_recommended_description_chars: 240, max_owner_internal_description_chars: 220, max_imported_wrapper_description_chars: 140, dynamic_adjustment_enabled: true, bounds: { recommended_floor: 120 } },
        workflow_adaptations: [{ id: "implementation", source_pattern: "tdd", local_owner: "codex-task-execution", rule: "red-capable" }],
        rejected_or_deferred: [{ item: "raw upstream installation", reason: "overlap" }],
        terminal_goal_contribution: ["reduce accidental invocation"],
        durable_sources: ["config/agent-skill-invocation-policy.json"],
        state_contract: "read-only governance projection",
        failure_boundary: "never auto-invokes",
        proving_validator: "scripts/Test-AgentSkillInvocationPolicy.ps1",
        extension_points: { panel: "workspace.agent-skill-invocation.panel.v1", renderer: "workspace.agent-skill-invocation.renderer.v1", navigation: "workspace.agent-skill-invocation.class-owner-navigation.v1", action_adapter: "workspace.typed-action-bridge.agent-skill-invocation", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
        provenance: { source: "config/agent-skill-invocation-policy.json", source_commit: "ed37663", generated_at: "2026-08-14T00:00:00Z", redaction: "allowlisted" },
        authority_boundary: "metadata only",
        secret_payload: "must-not-survive",
      },
    });
    expect(workspace.skill_invocation_governance?.invocation_classes).toHaveLength(2);
    expect(workspace.skill_invocation_governance?.information_hierarchy.dynamic_adjustment_enabled).toBe(true);
    expect(workspace.skill_invocation_governance?.extension_points.action_adapter).toBe("workspace.typed-action-bridge.agent-skill-invocation");
    expect(JSON.stringify(workspace.skill_invocation_governance)).not.toContain("must-not-survive");
  });

  it("projects intent routing layers and bounded clarification without granting authority", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      intent_recognition: {
        schema_version: 1, model: "agent-intent-recognition-snapshot", status: "ready", owner: "codex-self-evolution", architecture_owner: "codex-architecture-iteration", policy_status: "active", capability_kind: "intent-routing-functional-unit",
        source: { repository: "source", path: "episodes/02-intent-recognition", adaptation: "deterministic", runtime: "runtime.ps1" }, principles: ["low confidence clarifies"], layers: [{ id: "L0", name: "explicit", purpose: "exact", status: "active", side_effect: "none" }, { id: "L1", name: "lexical", purpose: "local", status: "active", side_effect: "none" }, { id: "L2", name: "host", purpose: "future", status: "disabled-by-default", side_effect: "none" }, { id: "L3", name: "fallback", purpose: "safe", status: "active", side_effect: "none" }], confidence_bands: { direct_execute: 0.8 }, terminology: { source: "docs/SKILL-TERMINOLOGY.md", required_fields: ["surface_form"], normalization_rule: "preserve", ambiguity_rule: "ask" }, grill_me: { enabled: true, name: "Intent Clarification Grill-me", max_questions: 3, trigger: ["low confidence"], not_when: ["explicit"], question_order: ["goal-result"] }, final_response_guidance: { enabled: true, name: "Recommended Expression", required_in_every_ordinary_final_response: false, display_label: "Recommended Expression", placement: "requested deliverable", exact_output_exception: "literal" }, safety: { llm_adapter_status: "not-implemented", intent_labels_grant_authority: false, low_confidence_action: "clarify" }, deliberation: { source: "book-shelf", trigger_operations: ["RouteOwner"], checkpoint_checks: [{ id: "risk", question: "risk?", lens: "review" }] }, durable_sources: ["config/agent-intent-policy.json"], state_contract: "read-only", failure_boundary: "safe fallback", proving_validator: "scripts/Test-AgentIntentRecognition.ps1", extension_points: { panel: "workspace.agent-intent-recognition.panel.v1", renderer: "workspace.agent-intent-recognition.renderer.v1", navigation: "workspace.agent-intent-recognition.layer-confidence-navigation.v1", action_adapter: "workspace.typed-action-bridge.agent-intent-recognition", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" }, provenance: { source: "config/agent-intent-policy.json", runtime: "runtime.ps1", generated_at: "2026-08-14T00:00:00Z", redaction: "allowlisted" }, authority_boundary: "routing only", secret_payload: "must-not-survive",
      },
    });
    expect(workspace.intent_recognition?.layers).toHaveLength(4);
    expect(workspace.intent_recognition?.grill_me.max_questions).toBe(3);
    expect(workspace.intent_recognition?.final_response_guidance.required_in_every_ordinary_final_response).toBe(false);
    expect(workspace.intent_recognition?.final_response_guidance.placement).toBe("requested deliverable");
    expect(workspace.intent_recognition?.safety.intent_labels_grant_authority).toBe(false);
    expect(JSON.stringify(workspace.intent_recognition)).not.toContain("must-not-survive");
  });

  it("projects bounded loop control with termination and owner-gate evidence", () => {
    const workspace = normalizeWorkspace({ status: "active", loop_control: { schema_version: 1, model: "agent-loop-control-snapshot", status: "ready", owner: "codex-self-evolution", policy_status: "active", capability_kind: "bounded-agent-loop-control-plane", source: { repository: "source", path: "episodes/06-agent-loop", adaptation: "control-plane" }, purpose: "bounded", control_plane: { relationship_to_data_plane: "C01-C05", local_runtime: "runtime.ps1", state_projection: "state.ps1", test: "test.ps1" }, phases: ["plan", "act", "observe", "reflect", "settle"], phase_mapping: [{ phase: "plan", events: ["goal"] }], one_step_rule: "one operation", owner_rule: "owner gates", control_points: { max_iterations_default: 10, max_iterations_hard_rule: "no while true", overflow_behavior: "partial", termination_stop_conditions: ["finish_action", "save_point_settled", "authority_boundary_reached"], termination_failure_behavior: "typed partial", transport_recovery_rule: "restart-required", host_watchdog_threshold_seconds: 180, context_budget_minimum_retained_turns: 3 }, harness_requirements: { configuration: ["max_iterations"], tracing: ["iteration"], error_handler: "normalize" }, authority: { allowed_without_extra_gate: ["projection"], requires_owner_gate: ["background runner"], privacy_rule: "safe metadata", source_verification_rule: "runtime proof" }, evaluation: { required_checks: ["bounded_iteration_ceiling"], max_iterations: 10, termination_conditions: 3, owner_gate_preserved: true, raw_private_trace_in_git: false }, durable_sources: ["config/agent-loop-policy.json"], state_contract: "read-only", failure_boundary: "no runner", proving_validator: "scripts/Test-AgentLoopPolicy.ps1", extension_points: { panel: "workspace.agent-loop-control.panel.v1", renderer: "workspace.agent-loop-control.renderer.v1", navigation: "workspace.agent-loop-control.phase-transition-navigation.v1", action_adapter: "workspace.typed-action-bridge.agent-loop-control", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" }, provenance: { source: "config/agent-loop-policy.json", runtime: "runtime.ps1", generated_at: "2026-08-14T00:00:00Z", redaction: "allowlisted" }, authority_boundary: "projection only", secret_payload: "must-not-survive" } });
    expect(workspace.loop_control?.phases).toHaveLength(5);
    expect(workspace.loop_control?.control_points.max_iterations_default).toBe(10);
    expect(workspace.loop_control?.evaluation.owner_gate_preserved).toBe(true);
    expect(JSON.stringify(workspace.loop_control)).not.toContain("must-not-survive");
  });

  it("maps drifted runtime statuses into stable board columns", () => {
    expect(toWorkflowStatus("done")).toBe("completed");
    expect(toWorkflowStatus("restart-required")).toBe("attention");
    expect(toWorkflowStatus("in_review")).toBe("review");
  });

  it("keeps the 23 registered owner slots visible in demo mode", () => {
    expect(createDemoWorkspace().owners).toHaveLength(23);
  });

  it("keeps the demo vault fixture useful for real markdown rendering checks", () => {
    const content = createDemoWorkspace().vault_file?.content || "";
    expect(content).toContain("[[Agent Memory System]]");
    expect(content).toContain("https://images.example.test/workbench-cache.png?fit=cover&v=2");
  });

  it("keeps Chinese projection text free of decoder replacement or mojibake markers", () => {
    assertUtf8SafeText(createDemoWorkspace());
  });

  it("does not infer a planned round total from an unverified display", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      work_items: [{ id: "task-1", title: "摘要任务", kind: "root-work-item", status: "ready", attempt_count: 3 }],
      task_summaries: [{
        work_item_id: "task-1",
        title: "摘要任务",
        progress: { attempts_completed: 3, attempts_total: 3 },
        round: { current: 3, total: 5, known: false, display: "错误显示" },
      }],
    });

    expect(workspace.task_summaries[0].round).toEqual({
      current: 3,
      total: null,
      display: "第 3 轮 · 总轮次待确定",
      known: false,
    });
  });

  it("renders current/total only when the projection marks the total known", () => {
    const workspace = normalizeWorkspace({
      status: "active",
      work_items: [{ id: "task-1", title: "摘要任务", kind: "root-work-item", status: "ready", attempt_count: 3 }],
      task_summaries: [{
        work_item_id: "task-1",
        title: "摘要任务",
        progress: { attempts_completed: 3, attempts_total: 3 },
        round: { current: 3, total: 5, known: true, display: "旧显示" },
      }],
    });

    expect(workspace.task_summaries[0].round.display).toBe("第 3/5 轮");
  });
});
