export type WorkflowStatus =
  | "backlog"
  | "ready"
  | "in_progress"
  | "review"
  | "attention"
  | "completed"
  | "cancelled";

export interface WorkItem {
  id: string;
  kind: string;
  title: string;
  status: string;
  workflow_status: WorkflowStatus;
  agent_id: string;
  assignee: { type: string; id: string; role: string };
  trigger: { type: string; operation: string };
  parent_id: string | null;
  attempt_count: number;
  acceptance_criteria: string[];
  merge_status: string;
  human_review_required: boolean;
  created_at: string;
  updated_at: string;
  settings: WorkItemSettings;
  summary?: TaskSummary;
  outline_summary?: WorkItemOutlineSummary;
  summary_details?: WorkItemSummaryDetail[];
  summary_timeline?: WorkItemSummaryTimelineEntry[];
  planning?: WorkItemPlanning;
  optimization_assessment?: OptimizationAssessment;
  pending_decision_count?: number;
  reevaluation?: WorkItemReevaluation;
  decision_requests?: DecisionRequest[];
}


export interface WorkItemReevaluation {
  parent_id?: string;
  required?: boolean;
  trigger?: string;
  child_ids?: string[];
  policy_ref?: string;
  since?: string | null;
}


export interface WorkItemReevaluation {
  parent_id?: string;
  required?: boolean;
  trigger?: string;
  child_ids?: string[];
  policy_ref?: string;
  since?: string | null;
}

export interface DecisionRequest {
  request_id: string;
  kind: string;
  status: string;
  question: string;
  options: string[];
  answer_text: string | null;
  response_value: string | null;
  created_at: string;
  expires_at: string | null;
}

export interface WorkItemOutlineSummary {
  schema_version: number;
  model: "agent-work-item-outline-summary" | string;
  status: "ready" | "degraded" | string;
  work_item_id: string;
  headline: string;
  status_line: string;
  current_focus: string;
  detail_count: number;
  timeline_count: number;
  attempt_count: number;
  owner: string;
  functional_unit: string;
  state_contract: string;
  failure_boundary: string;
  extension_points: {
    panel: string;
    renderer: string;
    navigation: string;
    action_adapter: string;
    validator: string;
  };
  provenance: { source: string; source_refs: string[]; generated_at: string | null };
  authority_boundary: string;
}

export interface OwnerRationale {
  owner: string;
  source: string;
  triggers: string[];
  non_triggers_checked: string[];
  matched_triggers: string[];
  basis: string;
  evidence_kind: string;
  confidence: string;
}

export interface AssessmentInheritance {
  parent_work_item_id: string;
  inherited_stage: string;
  basis: string;
  evidence_kind: string;
  overrides: Record<string, unknown>;
  invalidated_by: string[];
}

export interface WorkItemSummaryDetail {
  id: string;
  summary: string;
  items: string[];
  source_refs: string[];
}

export interface WorkItemSummaryTimelineEntry {
  type: string;
  timestamp: string;
  summary: string;
}

export interface WorkItemPlanning {
  status: "planned" | "partial" | "not-planned";
  charter: { goal: string; scope: string[]; non_goals: string[]; acceptance: string[] };
  plan: { summary: string; milestones: PlanningMilestone[]; checkpoints: string[]; rollback: string };
  workflow: { pattern: string; current_stage: string; stages: PlanningStage[]; recovery: string; graph?: PlanningGraph };
  dependencies: { blocked_by: string[]; blocks: string[]; related: string[] };
  skills: PlanningSkill[];
  resource_estimate: { status: string; basis: string; time_minutes: number | null; tokens: number | null; memory_mb: number | null; storage_mb: number | null };
  provenance: { source: string; generated_at: string | null; contract_version: number; evidence: string[] };
  authority_boundary: string;
  owner_rationale?: OwnerRationale;
  artifacts?: string[];
  inheritance?: AssessmentInheritance;
}
export interface PlanningMilestone { id: string; title: string; status: string; owner: string; depends_on: string[]; checkpoint: string }
export interface PlanningStage { id: string; label: string; status: string; owner: string; exit_criteria: string }
export interface PlanningSkill { id: string; label: string; owner: string; reason: string; status: string; evidence: string }
export interface PlanningPort { id: string; direction: "input" | "output" | string; label: string; type: string; required: boolean }
export interface PlanningNode {
  id: string;
  kind: string;
  title: string;
  status: string;
  owner: string;
  inputs: PlanningPort[];
  outputs: PlanningPort[];
  depends_on: string[];
  acceptance: string[];
  resource_estimate: { status: string; basis: string; time_minutes?: number | null; tokens?: number | null };
  attempt_ref: string | null;
  rerun_policy: string;
}
export interface PlanningEdge { id: string; from: string; to: string; kind: string; status: string }
export interface PlanningGraph {
  version: number;
  nodes: PlanningNode[];
  ports: PlanningPort[];
  edges: PlanningEdge[];
  groups: Array<{ id: string; label: string; node_ids: string[]; reusable: boolean; source: string }>;
  current_node: string;
  layout: { type: string; direction: string; renderer: string; zoom?: number };
  provenance: { source: string; contract_version: number; contract_digest?: string; projection_only: boolean };
}

export type TaskSummaryStatus = { id: string; label: string };
export type TaskSummaryProgress = {
  phase: string;
  percent: number | null;
  attempts_completed: number;
  attempts_total: number;
  save_point_status: string;
};
export type TaskSummaryRound = { current: number; total: number | null; display: string; known: boolean };
export type TaskSummaryStage = { id: string; label: string; detail: string; next_transition: string };
export type TaskSummaryResources = {
  status: string;
  source: string | null;
  time: { status?: string; source?: string; seconds?: number } | null;
  tokens: { status?: string; source?: string; input_tokens?: number; output_tokens?: number; total_tokens?: number; cache_hit_tokens?: number } | null;
  memory: { status?: string; working_set_bytes?: number; private_memory_bytes?: number } | null;
  storage: { status?: string; aggregate_bytes?: number; aggregate_file_count?: number } | null;
};
export type TaskSummaryAcceptanceItem = { text: string; status: string };
export type TaskSummary = {
  work_item_id: string;
  title: string;
  goal: string;
  status: TaskSummaryStatus;
  progress: TaskSummaryProgress;
  round: TaskSummaryRound;
  stage: TaskSummaryStage;
  resources: TaskSummaryResources;
  current_focus: string;
  latest_activity: { type: string; timestamp: string; summary: string } | null;
  key_decisions: string[];
  blockers: string[];
  risks: string[];
  next_actions: string[];
  outputs: string[];
  acceptance: {
    status: string;
    total: number;
    completed: number;
    pending: number;
    items: TaskSummaryAcceptanceItem[];
  };
  provenance: {
    source: string;
    generated_at: string | null;
    projection_schema_version: number;
    contract_version: number;
  };
  authority_boundary: string;
};

export type WorkItemPriority = "low" | "medium" | "high" | "urgent";

export interface WorkItemSettings {
  priority: WorkItemPriority;
  labels: string[];
  due_at: string | null;
  human_review_required: boolean;
  updated_at: string | null;
}

export interface Attempt {
  id: string;
  turn: number;
  status: string;
  execution_state: string;
  operation: string;
  work_item_id: string;
  started_at: string;
  finished_at: string;
}

export interface RunEvent {
  type: string;
  timestamp: string;
  data: Record<string, unknown>;
}

export interface TaskDiscussionEntry {
  id: string;
  work_item_id: string;
  role: "user" | "agent" | "system" | string;
  content: string;
  timestamp: string;
  stage: string;
  resource_summary?: string;
  authority_boundary?: string;
}

export interface Owner {
  id: string;
  plane?: string;
  stage?: string;
  status?: string;
  produces?: string[];
  skill_path?: string | null;
  agent_path?: string | null;
  description_path?: string | null;
  triggers?: string[];
  consumes?: string[];
  verification?: string;
  tool_gate?: string | null;
  provenance?: string;
}

export interface AgentDocumentation {
  id: string;
  name: string;
  path: string;
  summary: string;
  content: string;
  source?: string;
}

export interface SharedUnit {
  id: string;
  label?: string;
  status?: string;
  owner?: string;
  evidence?: string;
  operation?: string;
}

export interface McpServer {
  name: string;
  command: string;
  args?: string;
  status: string;
}

export interface ErrorReport {
  id: string;
  created_at: string;
  module: string;
  component: string;
  incident_family: string;
  status: string;
  symptom: string;
  path: string;
}

export interface TerminologyAdmission {
  status: string;
  canonical_term?: string;
  disposition?: string;
  evidence?: string;
  version?: string;
}

export type OptimizationHorizon = "short" | "medium" | "long";
export type OptimizationDecision = "trial" | "adopt" | "defer" | "reject" | "review";

export interface OptimizationFactor {
  id: string;
  label: string;
  value: string;
  impact: "positive" | "neutral" | "negative";
  evidence: string;
  evidence_kind?: "observed" | "estimated" | "inherited" | "derived" | "unavailable" | string;
}

export interface OptimizationStage {
  id: OptimizationHorizon;
  label: string;
  window: string;
  decision: OptimizationDecision;
  score: number;
  confidence: "low" | "medium" | "high";
  rationale: string;
  evidence: string[];
  evidence_kind?: "observed" | "estimated" | "inherited" | "derived" | "unavailable" | string;
  basis?: string;
  reversible: boolean;
  owner: string;
  next_review: string;
  gates?: string[];
  inherited_from?: string | null;
  overrides?: string[];
  invalidated_by?: string[];
}

export interface OptimizationExtensionDescriptor {
  id: string;
  provider: string;
  input: string[];
  output: string[];
  status: string;
  evidence: string[];
  cost_class: string;
  authority_boundary: string;
}

export interface OptimizationAssessment {
  status: "available" | "provisional" | "not-available";
  recommendation: string;
  overall_score: number | null;
  confidence: "low" | "medium" | "high" | "unknown";
  factors: OptimizationFactor[];
  stages: OptimizationStage[];
  extension_points: string[];
  extension_descriptors?: OptimizationExtensionDescriptor[];
  scope?: { kind: string; work_item_id: string | null; parent_work_item_id: string | null; agent_id: string };
  evidence_summary?: { work_items: number; attempts: number; child_agents: number; attention_items: number; runtime_status: string; relation_status: string };
  provenance?: { source: string; source_schema_version: number; contract_digest: string; state_digest: string; generated_at: string; redaction: string };
  contract?: { name: string; version: string; source: string; digest?: string };
  generated_at: string | null;
}

export interface ResourceOptimizationStrategy {
  id: string;
  label: string;
  status: string;
  summary: string;
  action: string;
  reversible: boolean;
  evidence: string[];
  authority_boundary: string;
}

export interface ResourceOptimizationSnapshot {
  schema_version: number;
  model: "agent-resource-optimization-snapshot" | string;
  status: "ready" | "partial" | "unavailable" | string;
  owner: string;
  durable_source: string;
  policy_source: string;
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  scope: string;
  quality_floor: string[];
  timing_layers: string[];
  metrics: {
    observed_dimensions: string[];
    observed_count: number;
    time_seconds: number | null;
    input_tokens: number | null;
    cache_hit_tokens: number | null;
    cache_miss_tokens: number | null;
    cache_hit_percent: number | null;
    output_tokens: number | null;
    total_tokens: number | null;
    working_set_bytes: number | null;
    private_memory_bytes: number | null;
    storage_bytes: number | null;
    storage_file_count: number | null;
  };
  strategies: ResourceOptimizationStrategy[];
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; source_status: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface TaskRecoverySnapshot {
  schema_version: number;
  model: "agent-task-recovery-snapshot" | string;
  status: "ready" | "attention" | "restart-required" | "unavailable" | string;
  owner: string;
  session_id: string;
  phase: string;
  work_status: string;
  turn_count: number;
  pending_write_count: number;
  queue_counts: { steer: number; follow_up: number; next_turn: number };
  checkpoint: { id: string; accepted: boolean; operation: string; snapshot_id: string; created_at: string } | null;
  recovery_signal: { restart_required: boolean; interrupted_operation: boolean; recent_event: { type: string; timestamp: string; resume_boundary: string } | null };
  recommended_operation: string;
  reasons: string[];
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; source_status: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface ProviderQuotaSnapshot {
  schema_version: number;
  model: "agent-provider-quota-snapshot" | string;
  status: "ready" | "blocked" | "unavailable" | string;
  owner: string;
  provider_state: "unknown" | "available" | "exhausted" | "temporarily_unavailable" | string;
  observed: boolean;
  source: string;
  blocker: { type: string; reason: string } | null;
  attempt_action: string;
  automation_status: string;
  allow_immediate_retry: boolean;
  poll_allowed: boolean;
  loopx_slots_are_separate: boolean;
  loopx_slot_spend_allowed: boolean;
  reentry_condition: { mode: string; event: string; explicit_signal_required: boolean; poll_allowed: boolean; same_state_action: string } | null;
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; action_adapter: string; validator: string };
  provenance: { source: string; source_status: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface FusionProjectionSnapshot {
  schema_version: number;
  model: "agent-fusion-projection-parity-snapshot" | string;
  status: "ready" | "attention" | string;
  owner: string;
  cycle: { cycle_id: string; plan_cycle_id: string; current_phase_id: string; plan_phase_id: string; bound: boolean; accepted_rows: number; total_rows: number };
  workspace_service: { projection_status: string; typed_action_bridge: string; mutation_from_projection: boolean; state_transition_source: string };
  gea_runtime: { session_id: string; phase: string; latest_queue_todo_id: string; pending_write_count: number; save_point: { id: string; accepted: boolean; operation: string } | null; queue_and_savepoint_stable: boolean };
  continuation_alignment: {
    status: "aligned" | "attention" | "unavailable" | string;
    gea_next_todo_id: string;
    phase_next_todo_id: string;
    loopx_active_todo_id: string;
    aligned: boolean;
    loopx_source_status: string;
    required_capabilities: string[];
    capability_source: string;
    mismatch_diagnostics: {
      status: "clear" | "diagnosed" | string;
      reason_code: string;
      disagreeing_sources: string[];
      reentry_condition: { mode: string; event: string; condition: string; retry_allowed: boolean; provider_mutation_allowed: boolean; native_probe_required: boolean; loopx_slot_spend_allowed: boolean };
    };
  };
  llm_integration: {
    status: string;
    independent_from_native: boolean;
    provider_and_model_routing: { status: string; source: string; credentials_projected: boolean };
    tool_schema_compatibility: { status: string; source: string; unknown_capability_invented: boolean };
    streaming_and_transport: { status: string; restart_required_exit: string; automatic_retry: string };
    context_and_tokens: { status: string; source: string; completion_claim_from_missing_usage: boolean };
    official_usage_limits: { status: string; provider_state: string; blocker_type: string; loopx_slots_are_separate: boolean; loopx_slot_spend_allowed: boolean; polling_from_projection: boolean };
    privacy_and_credentials: { status: string; credential_values_projected: boolean; raw_private_trace_projected: boolean };
    retries_and_fallback: { status: string; blind_retry: boolean; native_codex_fallback: boolean; transport_recovery_owner: string };
    observability: { status: string; runtime_source_status: string; resource_evidence_status: string; continuation_alignment_status: string; cycle_id: string; session_id: string };
  };
  cross_layer_checks: Array<{ id: string; passed: boolean; layers: string[] }>;
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; action_adapter: string; validator: string };
  provenance: { source: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface EvidenceTraceSnapshot {
  schema_version: number;
  model: "agent-source-output-evidence-trace" | string;
  status: "ready" | "partial" | "empty" | "unavailable" | string;
  owner: string;
  session_id: string;
  trace_count: number;
  complete_trace_count: number;
  traces: Array<{
    trace_id: string;
    turn: number;
    operation: string;
    status: "complete" | "partial" | string;
    source: { node_id: string; snapshot_id: string; goal_sha256: string; authority_sha256: string; resource_refs: string[]; created_at: string } | null;
    output: { node_id: string; operation: string; result_kind: string; artifact_refs: string[]; recorded_at: string } | null;
    evidence: { node_id: string; save_point_id: string; accepted: boolean; snapshot_id: string; git_head: string; created_at: string } | null;
    links: Array<{ from: string; to: string; relation: string }>;
  }>;
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; source_status: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface CapabilityRoutingSnapshot {
  schema_version: number;
  model: "agent-capability-routing-snapshot" | string;
  status: "ready" | "degraded" | "unavailable" | string;
  owner: string;
  policy_status: string;
  terminal_goal: string;
  catalog: {
    read_mode: string;
    refresh_mode: string;
    unknown_cache: string;
    known_empty_cache: string;
    stale_surface: string;
    never_block_on_external_capability: boolean;
    fields: string[];
  };
  exposure: {
    pools: Array<{ id: string; meaning: string; defer_mode: string }>;
    route_sequence: string[];
    meta_operations: string[];
    auto_defer_guard: { enabled: boolean; requires: string[]; fallback: string };
  };
  gates: {
    approval_required_capabilities: string;
    deferred_route_may_bypass_gate: boolean;
    intent_labels_grant_authority: boolean;
    arbitrary_code_execution: string;
    external_mcp_refresh: string;
  };
  resource_versions: Record<string, unknown>;
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; source_commit: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentMemorySkillSnapshot {
  schema_version: number;
  model: "agent-memory-as-skill-snapshot" | string;
  status: "ready" | "degraded" | "unavailable" | string;
  owner: string;
  authority_owner: string;
  policy_status: string;
  capability_kind: string;
  operations: Array<{ id: string; action: string; owner: string; authority: string; read_before_write: boolean }>;
  memory_state: { root: string; database_status: string; snapshot_status: string; database_bytes: number | null; snapshot_bytes: number | null; content_exposed: boolean };
  memory_types: string[];
  memory_layers: string[];
  diagnostics: string[];
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; backend: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentChunkingRetrievalSnapshot {
  schema_version: number;
  model: "agent-chunking-retrieval-snapshot" | string;
  status: "ready" | "degraded" | "unavailable" | string;
  owner: string;
  policy_status: string;
  capability_kind: string;
  input_contract: { preferred_source: string; accepted_sources: string[]; required_chunk_fields: string[]; optional_chunk_fields: string[] };
  layers: Array<{ id: string; name: string; default: boolean; strategies: string[]; local_baseline: string; gate: string; use_when: string }>;
  local_baseline: string;
  runner: { path: string; python: string; test: string; dependencies: string; status: string };
  calibration: { steps: string[]; local_rerank: string; default_temperature: number; default_refusal_threshold: number; refusal_rule: string };
  metrics: string[];
  minimum_baseline: { recall_at_3: number; mrr: number; false_accept_rate: number };
  authority: { allowed_without_extra_gate: string[]; requires_owner_gate: string[]; privacy_rule: string; source_verification_rule: string };
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; runner: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentSkillInvocationGovernanceSnapshot {
  schema_version: number;
  model: "agent-skill-invocation-governance-snapshot" | string;
  status: "ready" | "degraded" | "unavailable" | string;
  owner: string;
  architecture_owner: string;
  policy_status: string;
  capability_kind: string;
  source: { primary: string; commit: string; adaptation: string; installation_decision: string };
  invocation_classes: Array<{ id: string; local_mapping: string; allowed_callers: string[]; description_rule: string; context_or_cognitive_load_rule: string }>;
  information_hierarchy: { active_top_level_owner_count: number; max_recommended_description_chars: number; max_owner_internal_description_chars: number; max_imported_wrapper_description_chars: number; dynamic_adjustment_enabled: boolean; bounds: Record<string, number> };
  workflow_adaptations: Array<{ id: string; source_pattern: string; local_owner: string; rule: string }>;
  rejected_or_deferred: Array<{ item: string; reason: string }>;
  terminal_goal_contribution: string[];
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; source_commit: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentIntentRecognitionSnapshot {
  schema_version: number;
  model: "agent-intent-recognition-snapshot" | string;
  status: "ready" | "degraded" | "unavailable" | string;
  owner: string;
  architecture_owner: string;
  policy_status: string;
  capability_kind: string;
  source: { repository: string; path: string; adaptation: string; runtime: string };
  principles: string[];
  layers: Array<{ id: string; name: string; purpose: string; status: string; side_effect: string }>;
  confidence_bands: Record<string, number>;
  terminology: { source: string; required_fields: string[]; normalization_rule: string; ambiguity_rule: string };
  grill_me: { enabled: boolean; name: string; max_questions: number; trigger: string[]; not_when: string[]; question_order: string[] };
  final_response_guidance: { enabled: boolean; name: string; required_in_every_ordinary_final_response: boolean; display_label: string; placement: string; exact_output_exception: string };
  safety: { llm_adapter_status: string; intent_labels_grant_authority: boolean; low_confidence_action: string };
  deliberation: { source: string; trigger_operations: string[]; checkpoint_checks: Array<{ id: string; question: string; lens: string }> };
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; runtime: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentLoopControlSnapshot {
  schema_version: number; model: "agent-loop-control-snapshot" | string; status: string; owner: string; policy_status: string; capability_kind: string; source: { repository: string; path: string; adaptation: string }; purpose: string; control_plane: { relationship_to_data_plane: string; local_runtime: string; state_projection: string; test: string }; phases: string[]; phase_mapping: Array<{ phase: string; events: string[] }>; one_step_rule: string; owner_rule: string; control_points: { max_iterations_default: number; max_iterations_hard_rule: string; overflow_behavior: string; termination_stop_conditions: string[]; termination_failure_behavior: string; transport_recovery_rule: string; host_watchdog_threshold_seconds: number; context_budget_minimum_retained_turns: number }; harness_requirements: { configuration: string[]; tracing: string[]; error_handler: string }; authority: { allowed_without_extra_gate: string[]; requires_owner_gate: string[]; privacy_rule: string; source_verification_rule: string }; evaluation: { required_checks: string[]; max_iterations: number; termination_conditions: number; owner_gate_preserved: boolean; raw_private_trace_in_git: boolean }; durable_sources: string[]; state_contract: string; failure_boundary: string; proving_validator: string; extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string }; provenance: { source: string; runtime: string; generated_at: string | null; redaction: string }; authority_boundary: string;
}

export interface AgentAutonomousCapabilityDecisionSnapshot {
  schema_version: number;
  model: "agent-autonomous-capability-decision-snapshot" | string;
  status: string;
  owner: string;
  policy_status: string;
  capability_kind: string;
  purpose: string;
  contract: { default_mode: string; output: string; selection_is_not_authority: boolean; smallest_sufficient_set: boolean; learned_capability_admission: string; unknown_handling: string; explicit_operation_precedence: string };
  decision_classes: Array<{ id: string; meaning: string; execution: string }>;
  capabilities: Array<{ id: string; owner: string; decision_class: string; trigger_count: number; keyword_count: number; negative_trigger_count: number; suppress_on_negative: boolean; threshold: number; cost_class: string; activation: string; gate: string; verification: string }>;
  conflict_policy: { negative_trigger_wins: boolean; simple_task_floor: string; high_risk_override: string; multiple_capabilities: string };
  pressure_tests: string[];
  required_evidence: string[];
  invalidation_conditions: string[];
  durable_sources: string[];
  state_contract: string;
  failure_boundary: string;
  proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; runtime: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentInterfacePolicySnapshot {
  schema_version: number; model: "agent-interface-policy-snapshot" | string; status: string; owner: string; runtime_controller: string; policy_status: string; default_decision: string; capability_kind: string;
  authority_contract: { default_scope: string; scopes: string[]; rules: string[]; evidence_rule: string };
  permission_classes: Array<{ id: string; description: string }>;
  interfaces: Array<{ id: string; audience: string; permissions: string[]; structural_mutation: string; rule: string }>;
  operation_permissions: Array<{ operation: string; permission: string }>;
  structural_surface_count: number;
  exit_contract: { required_fields: string[]; rule: string };
  exits: Array<{ id: string; audience: string[]; status: string }>;
  durable_sources: string[]; state_contract: string; failure_boundary: string; proving_validator: string;
  extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string };
  provenance: { source: string; runtime: string; generated_at: string | null; redaction: string };
  authority_boundary: string;
}

export interface AgentTransportRecoverySnapshot {
  schema_version: number; model: "agent-transport-recovery-snapshot" | string; status: string; owner: string; supporting_owners: string[]; policy_status: string; capability_kind: string; purpose: string; applies_to: string[];
  detection: { only_before_completion: boolean; fatal_pattern_count: number; completed_markers: string[]; host_watchdog: { enabled: boolean; snapshot_source: string; stall_threshold_seconds: number; classification: string; automatic_action: string; never_force_kill: boolean } };
  recovery: { automatic_retry: string; state_status: string; exit_type: string; preserve_session: boolean; preserve_pending_writes: boolean; child_propagation: string; resume_boundary: string };
  user_prompt: { language: string; required_fields: string[]; never_include: string[] }; verification: { classifier: string; host_detector: string; runtime: string; test: string; host_test: string };
  durable_sources: string[]; state_contract: string; failure_boundary: string; proving_validator: string; extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string }; provenance: { source: string; runtime: string; generated_at: string | null; redaction: string }; authority_boundary: string;
}

export interface AgentRelationEvolutionSnapshot {
  schema_version: number; model: "agent-relation-evolution-snapshot" | string; status: string; owner: string; experience_owner: string; error_owner: string; capability_kind: string; agent_id: string; agent_kind: string; selected_mode: string; selected_mode_reason: string;
  relations: Array<{ type: string; from: string; to: string; authority: string }>;
  shared_information_units: Array<{ id: string; access: string; source_count: number; consumer_rule: string }>;
  shared_functional_units: Array<{ id: string; invocation: string; source_count: number; write_rule: string }>;
  collaboration_mode_count: number;
  evolution: { mode: string; automatic_changes_allowed: string[]; automatic_changes_forbidden: string[]; canonical_change_gate: string };
  authority: { inherited_not_expanded: boolean; mode_is_not_authority: boolean; owner_gates_preserved: boolean; write_surface_expansion: boolean };
  sources: { policy: string; registry: string; owner_network: string; error_feedback_index: string };
  durable_sources: string[]; state_contract: string; failure_boundary: string; proving_validator: string; extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string }; provenance: { source: string; runtime: string; generated_at: string | null; redaction: string }; authority_boundary: string;
}

export interface AgentPhaseProgressSnapshot {
  schema_version: number; model: "agent-phase-progress-snapshot" | string; status: string; owner: string; phase: number; phase_name: string; desktop_scope: string; mobile_in_scope: boolean;
  projection_coverage: { completed: number; total: number; percent: number };
  independent_closure: { accepted: number; total: number; percent: number; pending: string[] };
  remaining_gaps: { count: number; total: number; percent: number; items: string[] };
  elapsed_minutes: number; expected_total_minutes: number; estimated_remaining_minutes: number | null; estimate_status: string; owner_gate_wait_minutes: number; estimate_basis: string; estimate_confidence: string; pending_capabilities: string[]; phase2_allowed: boolean; phase3_allowed: boolean;
  durable_sources: string[]; state_contract: string; failure_boundary: string; proving_validator: string; extension_points: { panel: string; renderer: string; navigation: string; action_adapter: string; validator: string }; provenance: { source: string; generated_at: string | null; redaction: string }; authority_boundary: string;
  current_phase: { number: number; name: string; status: string; proof: { completed: number; total: number; remaining: number; percent: number }; gate: string; gate_reason: string; evidence_path: string; phase3_status: string };
}

export function describePhaseProgress(progress: AgentPhaseProgressSnapshot) {
  const current = progress.current_phase;
  const nextPhase = current.number + 1;
  const nextAllowed = nextPhase === 2 ? progress.phase2_allowed : nextPhase === 3 ? progress.phase3_allowed : false;
  const currentStatus = current.status === "ready"
    ? "验证完成"
    : current.status === "blocked"
      ? "等待验证"
      : "不可用";
  return {
    headline: `阶段 ${current.number} · ${current.name}`,
    current: `当前阶段 ${current.number}：${currentStatus} · 验收证据缺口 ${current.proof.remaining}/${current.proof.total}（剩余 ${Math.max(0, 100 - current.proof.percent)}%）· ${current.gate_reason}`,
    transition: nextPhase <= 3 ? `阶段 ${nextPhase} ${nextAllowed ? "已开放" : "门禁"}` : "当前计划已到最终阶段",
  };
}

export interface WorkspaceSnapshot {
  schema_version: number;
  status: string;
  model: string;
  generated_at: string;
  session_id: string;
  work_items: WorkItem[];
  task_summaries: TaskSummary[];
  attempts: Attempt[];
  run_events: RunEvent[];
  discussions?: TaskDiscussionEntry[];
  save_point: {
    id: string;
    accepted: boolean;
    operation: string;
    snapshot_id: string;
    git_head: string;
  } | null;
  attention_items: Array<{ severity: string; kind: string; summary: string }>;
  team: {
    root_agent: string;
    selected_collaboration_mode: string;
    relations: Array<Record<string, unknown>>;
    child_count: number;
    authority_inherited_not_expanded: boolean;
  };
  runtime_sources: Record<string, unknown>;
  resource_evidence: { status: string; source: string | null; summary: string | null };
  /** Optional for compatibility with projections emitted before resource optimization snapshots were added. */
  resource_optimization?: ResourceOptimizationSnapshot;
  /** Optional for compatibility with projections emitted before task recovery snapshots were added. */
  task_recovery?: TaskRecoverySnapshot;
  /** Optional for compatibility with projections emitted before provider quota snapshots were added. */
  provider_quota?: ProviderQuotaSnapshot;
  /** Optional for compatibility with projections emitted before three-layer continuation parity was exposed to the frontend. */
  fusion_projection?: FusionProjectionSnapshot;
  /** Optional for compatibility with projections emitted before source-output-evidence traces were added. */
  evidence_trace?: EvidenceTraceSnapshot;
  /** Optional for compatibility with projections emitted before capability-routing snapshots were added. */
  capability_routing?: CapabilityRoutingSnapshot;
  /** Optional for compatibility with projections emitted before the memory-as-skill snapshot was added. */
  memory_skill?: AgentMemorySkillSnapshot;
  /** Optional for compatibility with projections emitted before the chunking-retrieval snapshot was added. */
  chunking_retrieval?: AgentChunkingRetrievalSnapshot;
  /** Optional for compatibility with projections emitted before skill-invocation governance was added. */
  skill_invocation_governance?: AgentSkillInvocationGovernanceSnapshot;
  /** Optional for compatibility with projections emitted before intent recognition was added. */
  intent_recognition?: AgentIntentRecognitionSnapshot;
  /** Optional for compatibility with projections emitted before loop control was added. */
  loop_control?: AgentLoopControlSnapshot;
  /** Optional for compatibility with projections emitted before autonomous capability decision was added. */
  autonomous_capability_decision?: AgentAutonomousCapabilityDecisionSnapshot;
  /** Optional for compatibility with projections emitted before interface policy was added. */
  interface_policy?: AgentInterfacePolicySnapshot;
  /** Optional for compatibility with projections emitted before transport recovery was added. */
  transport_recovery?: AgentTransportRecoverySnapshot;
  /** Optional for compatibility with projections emitted before relation evolution was added. */
  relation_evolution?: AgentRelationEvolutionSnapshot;
  /** Optional for compatibility with projections emitted before phase progress reporting was added. */
  phase_progress?: AgentPhaseProgressSnapshot;
  workflow: Record<string, unknown>;
  owners: Owner[];
  information_units: SharedUnit[];
  functional_units: SharedUnit[];
  terminology_admission: TerminologyAdmission;
  optimization_assessment: OptimizationAssessment;
  mcp_servers: McpServer[];
  error_reports: ErrorReport[];
  vault_file: { path: string; content: string } | null;
  vault_files: Array<{ path: string; name: string; folder: string; source: string }>;
  /** Optional for compatibility with projections emitted before documentation was added. */
  agent_documentation?: AgentDocumentation[];
}

export type WorkspaceDataSource = "injected" | "bridge" | "demo";

export type WorkspaceAction = "Refresh" | "InspectRecovery" | "Resume" | "Continue" | "RouteOwner" | "QueueList" | "MoveWorkItem" | "UpdateWorkItemSettings" | "AskWorkItem" | "SaveWorkItem" | "RepairError" | "RepairErrorCluster" | "CreateWorkItem" | "ArchiveWorkItem" | "PlanWorkItem" | "DecomposeWorkItem" | "SetWorkItemPlan" | "AnswerDecision";

export interface WorkspaceActionPayload {
  requestId?: string;
  responseValue?: string;
  answerText?: string;
  idempotencyKey?: string;
  acceptanceCriteria?: string[];
  dependsOn?: string[];
  milestones?: Array<{ id: string; title: string; status?: string; owner?: string; depends_on?: string[] }>;
  planningJson?: unknown;
  owner?: string;
  workItemId?: string;
  targetStatus?: WorkflowStatus;
  position?: number;
  settings?: Omit<WorkItemSettings, "updated_at">;
  question?: string;
  errorId?: string;
  clusterKey?: string;
  title?: string;
  goal?: string;
  parentWorkItemId?: string;
  reason?: string;
}

export interface WorkspaceActionResult {
  status: string;
  action?: WorkspaceAction;
  session_id?: string;
  operation?: unknown;
  projection?: unknown;
  message?: string;
}

export interface RecoveryInspectionResult {
  schema_version: 1;
  result: "recovery-inspected";
  read_only: true;
  provider: { status: string; state: string; blocker_type: string; reentry_event: string; poll_allowed: false };
  gea: { status: string; phase: string; recommended_operation: string; pending_write_count: number; checkpoint_accepted: boolean };
  loopx: { slots_are_separate: boolean; slot_spend_allowed: false };
  decision: { disposition: "defer_until_event" | "inspection_complete"; recommended_operation: string; recommendation_allowlist: string[]; recommendation_is_allowlisted: boolean; execution_authorized: false };
  state_transition: { from: "projected"; to: "inspected"; durable_state_changed: false; provider_state_changed: false; polling_triggered: false; retry_triggered: false; loopx_slot_spend: "none" };
}

export function inspectRecoverySnapshot(workspace: WorkspaceSnapshot): RecoveryInspectionResult {
  const provider = workspace.provider_quota;
  const recovery = workspace.task_recovery;
  const providerBlocked = provider?.status === "blocked";
  const recommendationAllowlist = ["Continue", "Resume", "restart_host_then_resume", "wait_for_explicit_provider_signal", "inspect_durable_state"];
  const projectedRecommendation = recovery?.recommended_operation || "inspect_durable_state";
  const recommendedOperation = providerBlocked
    ? "wait_for_explicit_provider_signal"
    : recovery?.recovery_signal.restart_required
      ? "restart_host_then_resume"
      : ["Continue", "Resume"].includes(projectedRecommendation)
        ? projectedRecommendation
        : "inspect_durable_state";
  return {
    schema_version: 1,
    result: "recovery-inspected",
    read_only: true,
    provider: { status: provider?.status || "unavailable", state: provider?.provider_state || "unknown", blocker_type: provider?.blocker?.type || "", reentry_event: provider?.reentry_condition?.event || "", poll_allowed: false },
    gea: { status: recovery?.status || "unavailable", phase: recovery?.phase || "unknown", recommended_operation: projectedRecommendation, pending_write_count: recovery?.pending_write_count || 0, checkpoint_accepted: recovery?.checkpoint?.accepted || false },
    loopx: { slots_are_separate: provider?.loopx_slots_are_separate ?? true, slot_spend_allowed: false },
    decision: { disposition: providerBlocked ? "defer_until_event" : "inspection_complete", recommended_operation: recommendedOperation, recommendation_allowlist: recommendationAllowlist, recommendation_is_allowlisted: recommendationAllowlist.includes(recommendedOperation), execution_authorized: false },
    state_transition: { from: "projected", to: "inspected", durable_state_changed: false, provider_state_changed: false, polling_triggered: false, retry_triggered: false, loopx_slot_spend: "none" },
  };
}

export interface LoadedWorkspace {
  snapshot: WorkspaceSnapshot;
  source: WorkspaceDataSource;
  cache?: "fresh" | "miss";
}

const WORKSPACE_CACHE_KEY = "codex.agent-collaboration-workspace.v2";
const WORKSPACE_CACHE_TTL_MS = 5 * 60 * 1000;
const VAULT_ASSET_CACHE_KEY = "codex.agent-collaboration-vault-assets.v1";
const VAULT_ASSET_CACHE_TTL_MS = 30 * 60 * 1000;
type WorkspaceCacheRecord = { schema_version: 2; generated_at: string; projection_digest: string; source: WorkspaceDataSource; snapshot: WorkspaceSnapshot };
type VaultAssetCacheEntry = { generated_at: string; projection_digest: string; path: string; status: "hit" | "miss"; data_url: string | null };
type VaultAssetCacheRecord = { schema_version: 1; entries: VaultAssetCacheEntry[] };
let activeProjectionDigest = "unscoped";

function projectionDigest(value: unknown): string {
  const input = JSON.stringify(value);
  let hash = 2166136261;
  for (let index = 0; index < input.length; index += 1) {
    hash ^= input.charCodeAt(index);
    hash = Math.imul(hash, 16777619);
  }
  return (hash >>> 0).toString(16).padStart(8, "0");
}

function readWorkspaceCache(): WorkspaceCacheRecord | null {
  if (typeof window === "undefined") return null;
  try {
    const raw = window.localStorage.getItem(WORKSPACE_CACHE_KEY);
    if (!raw) return null;
    const record = JSON.parse(raw) as Partial<WorkspaceCacheRecord>;
    if (record.schema_version !== 2 || !record.snapshot || !record.generated_at || typeof record.projection_digest !== "string") return null;
    const age = Date.now() - Date.parse(record.generated_at);
    if (!Number.isFinite(age) || age < 0 || age > WORKSPACE_CACHE_TTL_MS) return null;
    if (record.projection_digest !== projectionDigest(record.snapshot)) return null;
    return record as WorkspaceCacheRecord;
  } catch {
    return null;
  }
}

export function readCachedWorkspace(): LoadedWorkspace | null {
  const cached = readWorkspaceCache();
  if (cached) activeProjectionDigest = projectionDigest(cached.snapshot);
  return cached ? { snapshot: normalizeWorkspace(cached.snapshot), source: cached.source, cache: "fresh" } : null;
}

function writeWorkspaceCache(snapshot: WorkspaceSnapshot, source: WorkspaceDataSource): void {
  if (typeof window === "undefined") return;
  try {
    const record: WorkspaceCacheRecord = { schema_version: 2, generated_at: new Date().toISOString(), projection_digest: projectionDigest(snapshot), source, snapshot };
    window.localStorage.setItem(WORKSPACE_CACHE_KEY, JSON.stringify(record));
  } catch {
    // Storage is an optimization only; projection loading must remain functional without it.
  }
}

export function clearWorkspaceCache(): void {
  if (typeof window === "undefined") return;
  try { window.localStorage.removeItem(WORKSPACE_CACHE_KEY); } catch { /* cache cleanup is best-effort */ }
}

export function persistWorkspaceCache(snapshot: WorkspaceSnapshot, source: WorkspaceDataSource): void {
  activeProjectionDigest = projectionDigest(snapshot);
  writeWorkspaceCache(snapshot, source);
}

function readVaultAssetCache(): VaultAssetCacheRecord {
  if (typeof window === "undefined") return { schema_version: 1, entries: [] };
  try {
    const record = JSON.parse(window.localStorage.getItem(VAULT_ASSET_CACHE_KEY) || "null") as Partial<VaultAssetCacheRecord> | null;
    if (record?.schema_version !== 1 || !Array.isArray(record.entries)) return { schema_version: 1, entries: [] };
    const now = Date.now();
    return { schema_version: 1, entries: record.entries.filter((entry): entry is VaultAssetCacheEntry => Boolean(entry && typeof entry.path === "string" && typeof entry.generated_at === "string" && (entry.status === "hit" || entry.status === "miss") && (typeof entry.data_url === "string" || entry.data_url === null) && now - Date.parse(entry.generated_at) >= 0 && now - Date.parse(entry.generated_at) <= VAULT_ASSET_CACHE_TTL_MS)) };
  } catch { return { schema_version: 1, entries: [] }; }
}

function writeVaultAssetCache(record: VaultAssetCacheRecord): void {
  if (typeof window === "undefined") return;
  try { window.localStorage.setItem(VAULT_ASSET_CACHE_KEY, JSON.stringify(record)); } catch { /* cache is optional */ }
}

function cacheVaultAsset(path: string, dataUrl: string | null): void {
  const record = readVaultAssetCache();
  const entry: VaultAssetCacheEntry = { generated_at: new Date().toISOString(), projection_digest: activeProjectionDigest, path, status: dataUrl ? "hit" : "miss", data_url: dataUrl };
  record.entries = [entry, ...record.entries.filter((candidate) => !(candidate.path === path && candidate.projection_digest === activeProjectionDigest))].slice(0, 24);
  writeVaultAssetCache(record);
}

export function clearVaultAssetCache(): void {
  if (typeof window === "undefined") return;
  try { window.localStorage.removeItem(VAULT_ASSET_CACHE_KEY); } catch { /* cache cleanup is best-effort */ }
}

const statusOrder: WorkflowStatus[] = [
  "backlog",
  "ready",
  "in_progress",
  "review",
  "attention",
  "completed",
  "cancelled",
];

export const workflowStatuses = statusOrder;

export const workflowStatusLabels: Record<WorkflowStatus, string> = {
  backlog: "待规划",
  ready: "待开始",
  in_progress: "进行中",
  review: "待复核",
  attention: "需关注",
  completed: "已完成",
  cancelled: "已取消",
};

export const machineLabels: Record<string, string> = {
  active: "正常",
  degraded: "降级",
  loaded: "已载入",
  accepted: "已接纳",
  pending: "待处理",
  none: "无",
  running: "运行中",
  queued: "排队中",
  completed: "已完成",
  failed: "失败",
  cancelled: "已取消",
  "root-work-item": "根工作项",
  "child-work-item": "子工作项",
  "explicit-user-request": "用户明确请求",
  "leader-delegation": "负责人委派",
  "accountable-leader": "最终负责者",
  "bounded-worker": "有界执行者",
  "accepted-save-point": "已接纳保存点",
  "unaccepted-save-point": "未接纳保存点",
  admitted: "已准入",
  provisional: "暂定",
};

export function localizeMachineValue(value: string | null | undefined): string {
  if (!value) return "—";
  return machineLabels[value] ?? workflowStatusLabels[value as WorkflowStatus] ?? value;
}

function record(value: unknown): Record<string, unknown> {
  return value && typeof value === "object" && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : {};
}

function text(value: unknown, fallback = ""): string {
  return typeof value === "string" ? value : fallback;
}

function numberValue(value: unknown, fallback = 0): number {
  return typeof value === "number" && Number.isFinite(value) ? value : fallback;
}

function nullableNumber(value: unknown): number | null {
  return value === null ? null : numberValue(value);
}

function optionalNumberValue(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

function normalizeTaskSummaryRound(value: unknown, fallbackCurrent: number): TaskSummaryRound {
  const source = record(value);
  const current = Math.max(1, numberValue(source.current, fallbackCurrent));
  const candidateTotal = numberValue(source.total, 0);
  const total = candidateTotal >= current ? candidateTotal : null;
  const known = total !== null && source.known === true;
  return {
    current,
    total: known ? total : null,
    display: known ? `第 ${current}/${total} 轮` : `第 ${current} 轮 · 总轮次待确定`,
    known,
  };
}

function booleanValue(value: unknown, fallback = false): boolean {
  return typeof value === "boolean" ? value : fallback;
}

function list(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function stringList(value: unknown): string[] {
  return list(value).filter((entry): entry is string => typeof entry === "string");
}

function phaseStringList(value: unknown): string[] {
  return typeof value === "string" ? (value ? [value] : []) : stringList(value);
}

export function toWorkflowStatus(value: unknown): WorkflowStatus {
  const candidate = text(value);
  if (statusOrder.includes(candidate as WorkflowStatus)) return candidate as WorkflowStatus;
  if (candidate === "todo") return "ready";
  if (["done", "complete", "passed", "joined", "settled"].includes(candidate)) return "completed";
  if (["blocked", "failed", "error", "restart-required"].includes(candidate)) return "attention";
  if (["in_review", "awaiting_review"].includes(candidate)) return "review";
  return "backlog";
}

export function summarizePlanGraph(graph?: PlanningGraph | null): { nodes: number; edges: number; current: string; currentKind: string; rerunNodeIds: string[] } {
  if (!graph || !Array.isArray(graph.nodes)) return { nodes: 0, edges: 0, current: "", currentKind: "", rerunNodeIds: [] };
  const currentNode = graph.nodes.find((node) => node.id === graph.current_node);
  return {
    nodes: graph.nodes.length,
    edges: Array.isArray(graph.edges) ? graph.edges.length : 0,
    current: graph.current_node || "",
    currentKind: currentNode ? currentNode.kind : "",
    rerunNodeIds: graph.nodes.filter((node) => (node.rerun_policy || "").trim().length > 0).map((node) => node.id),
  };
}

export function planNodeState(node: PlanningNode, graph?: PlanningGraph | null): "current" | "done" | "pending" | "blocked" {
  if (graph && node.id === graph.current_node) return "current";
  if (node.status === "completed") return "done";
  if (node.status === "blocked" || node.status === "failed") return "blocked";
  return "pending";
}

export function breadcrumbTrail(item: WorkItem): string[] {
  const trail: string[] = [];
  if (item.parent_id) trail.push(item.parent_id);
  trail.push(item.title || item.id);
  const graph = item.planning?.workflow?.graph;
  if (graph && graph.current_node) {
    const currentNode = graph.nodes.find((node) => node.id === graph.current_node);
    trail.push(currentNode ? currentNode.title || currentNode.kind || graph.current_node : graph.current_node);
  }
  return trail;
}

export function resourceEvidenceBadges(item: WorkItem): Array<{ state: "observed" | "estimated" | "unavailable"; label: string; detail: string }> {
  const badges: Array<{ state: "observed" | "estimated" | "unavailable"; label: string; detail: string }> = [];
  const estimate = item.planning?.resource_estimate;
  if (estimate && estimate.status === "estimate") {
    badges.push({ state: "estimated", label: "估算", detail: estimate.basis || "declared estimate, not a measurement" });
  }
  if (item.attempt_count > 0) {
    badges.push({ state: "observed", label: `观测 ${item.attempt_count} 次`, detail: "derived from durable attempt records" });
  }
  if (!estimate || estimate.status === "not-planned" || badges.length === 0) {
    badges.push({ state: "unavailable", label: "无证据", detail: "no measured or declared resource evidence" });
  }
  return badges;
}

export function describeOwnerRationale(planning?: WorkItemPlanning | null): { owner: string; basis: string; confidence: string; matched: string[]; nonTriggers: string[]; evidenceKind: string } | null {
  const rationale = planning?.owner_rationale;
  if (!rationale || !rationale.owner) return null;
  return {
    owner: rationale.owner,
    basis: rationale.basis || rationale.source || "",
    confidence: rationale.confidence || "unknown",
    matched: Array.isArray(rationale.matched_triggers) ? rationale.matched_triggers : [],
    nonTriggers: Array.isArray(rationale.non_triggers_checked) ? rationale.non_triggers_checked : [],
    evidenceKind: rationale.evidence_kind || "derived",
  };
}

export function normalizeDecisionRequests(value: unknown): DecisionRequest[] {
  return list(value)
    .map((entry) => {
      const raw = record(entry);
      return {
        request_id: text(raw.request_id ?? raw.requestId ?? raw.id),
        kind: text(raw.kind, "ask"),
        status: text(raw.status, "pending"),
        question: text(raw.question),
        options: stringList(raw.options),
        answer_text: typeof raw.answer_text === "string" ? raw.answer_text : null,
        response_value: typeof raw.response_value === "string" ? raw.response_value : null,
        created_at: text(raw.created_at),
        expires_at: typeof raw.expires_at === "string" ? raw.expires_at : null,
      };
    })
    .filter((entry) => entry.request_id.length > 0);
}

function normalizeWorkItem(value: unknown, index: number): WorkItem {
  const item = record(value);
  const assignee = record(item.assignee);
  const trigger = record(item.trigger);
  const settings = record(item.settings);
  const labels = stringList(settings.labels).slice(0, 8).filter((label) => label.length <= 32);
  const priority = text(settings.priority, "medium");
  const summary = normalizeTaskSummary(item.summary, text(item.id, `work-item-${index + 1}`), text(item.title, "未命名工作项"));
  const outlineSummary = normalizeWorkItemOutlineSummary(item.outline_summary, text(item.id, `work-item-${index + 1}`));
  const summaryDetails = normalizeWorkItemSummaryDetails(item.summary_details);
  const summaryTimeline = normalizeWorkItemSummaryTimeline(item.summary_timeline);
  const planning = normalizeWorkItemPlanning(item.planning, text(item.id, `work-item-${index + 1}`), text(item.title, "未命名工作项")) ?? createFallbackWorkItemPlanning(text(item.id, `work-item-${index + 1}`), text(item.title, "未命名工作项"), text(item.agent_id, text(assignee.id, "global-experience-agent")), stringList(item.acceptance_criteria));
  return {
    id: text(item.id, `work-item-${index + 1}`),
    kind: text(item.kind, "root-work-item"),
    title: text(item.title, "未命名工作项"),
    status: text(item.status, "unknown"),
    workflow_status: toWorkflowStatus(item.workflow_status ?? item.status),
    agent_id: text(item.agent_id, text(assignee.id, "unassigned")),
    assignee: {
      type: text(assignee.type, "agent"),
      id: text(assignee.id, text(item.agent_id, "unassigned")),
      role: text(assignee.role, "bounded-worker"),
    },
    trigger: {
      type: text(trigger.type, "unknown"),
      operation: text(trigger.operation),
    },
    parent_id: typeof item.parent_id === "string" ? item.parent_id : null,
    attempt_count: numberValue(item.attempt_count),
    pending_decision_count: numberValue(item.pending_decision_count),
    decision_requests: normalizeDecisionRequests(item.decision_requests),
    acceptance_criteria: stringList(item.acceptance_criteria),
    merge_status: text(item.merge_status, "none"),
    human_review_required: booleanValue(item.human_review_required),
    created_at: text(item.created_at),
    updated_at: text(item.updated_at),
    settings: {
      priority: ["low", "medium", "high", "urgent"].includes(priority) ? priority as WorkItemPriority : "medium",
      labels,
      due_at: typeof settings.due_at === "string" ? settings.due_at : null,
      human_review_required: booleanValue(settings.human_review_required, booleanValue(item.human_review_required)),
      updated_at: typeof settings.updated_at === "string" ? settings.updated_at : null,
    },
    summary,
    outline_summary: outlineSummary,
    summary_details: summaryDetails,
    summary_timeline: summaryTimeline,
    planning,
  };
}

function normalizeWorkItemOutlineSummary(value: unknown, fallbackId: string): WorkItemOutlineSummary | undefined {
  const source = record(value);
  if (Object.keys(source).length === 0) return undefined;
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 1),
    model: text(source.model, "agent-work-item-outline-summary"),
    status: text(source.status, "degraded"),
    work_item_id: text(source.work_item_id, fallbackId),
    headline: text(source.headline, "未命名工作项"),
    status_line: text(source.status_line, "状态待确定"),
    current_focus: text(source.current_focus, "当前焦点待确定"),
    detail_count: numberValue(source.detail_count),
    timeline_count: numberValue(source.timeline_count),
    attempt_count: numberValue(source.attempt_count),
    owner: text(source.owner, "codex-self-evolution"),
    functional_unit: text(source.functional_unit),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    extension_points: {
      panel: text(extensions.panel, "workspace.outline.panel.v1"),
      renderer: text(extensions.renderer, "workspace.outline.section-renderer.v1"),
      navigation: text(extensions.navigation, "workspace.outline.work-item-navigation.v1"),
      action_adapter: text(extensions.action_adapter, "workspace.typed-action-bridge"),
      validator: text(extensions.validator, "scripts/Test-AgentWorkItemOutlineSummary.ps1"),
    },
    provenance: {
      source: text(provenance.source, "agent-collaboration-workspace projection"),
      source_refs: stringList(provenance.source_refs).slice(0, 8),
      generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null,
    },
    authority_boundary: text(source.authority_boundary, "Read-only summary projection."),
  };
}

function normalizeWorkItemSummaryDetails(value: unknown): WorkItemSummaryDetail[] {
  return list(value).map((entry) => {
    const detail = record(entry);
    return {
      id: text(detail.id, "detail"),
      summary: text(detail.summary),
      items: stringList(detail.items).slice(0, 8),
      source_refs: stringList(detail.source_refs).slice(0, 6),
    };
  }).filter((detail) => detail.id.length <= 64).slice(0, 12);
}

function normalizeWorkItemSummaryTimeline(value: unknown): WorkItemSummaryTimelineEntry[] {
  return list(value).map((entry) => {
    const event = record(entry);
    return {
      type: text(event.type, "unknown"),
      timestamp: text(event.timestamp),
      summary: text(event.summary, text(event.type, "unknown")),
    };
  }).slice(-12);
}

function normalizeWorkItemPlanning(value: unknown, fallbackId: string, fallbackTitle: string): WorkItemPlanning | undefined {
  const source = record(value);
  if (Object.keys(source).length === 0) return undefined;
  const charter = record(source.charter);
  const plan = record(source.plan);
  const workflow = record(source.workflow);
  const dependencies = record(source.dependencies);
  const estimate = record(source.resource_estimate);
  const provenance = record(source.provenance);
  const milestones = list(plan.milestones).map((entry) => { const item = record(entry); return { id: text(item.id), title: text(item.title, "未命名里程碑"), status: text(item.status, "ready"), owner: text(item.owner, "unassigned"), depends_on: stringList(item.depends_on), checkpoint: text(item.checkpoint, "待定义检查点") }; }).slice(0, 12);
  const stages = list(workflow.stages).map((entry) => { const item = record(entry); return { id: text(item.id), label: text(item.label, "未命名阶段"), status: text(item.status, "ready"), owner: text(item.owner, "unassigned"), exit_criteria: text(item.exit_criteria, "待定义退出条件") }; }).slice(0, 8);
  const skills = list(source.skills).map((entry) => { const item = record(entry); return { id: text(item.id), label: text(item.label, text(item.id, "未命名 Skill")), owner: text(item.owner, "unassigned"), reason: text(item.reason, "未提供选择依据"), status: text(item.status, "unknown"), evidence: text(item.evidence, "未提供证据") }; }).slice(0, 12);
  const status = text(source.status, "not-planned");
  return {
    status: status === "planned" || status === "partial" ? status : "not-planned",
    charter: { goal: text(charter.goal, fallbackTitle), scope: stringList(charter.scope), non_goals: stringList(charter.non_goals), acceptance: stringList(charter.acceptance) },
    plan: { summary: text(plan.summary, "任务方案待制定"), milestones, checkpoints: stringList(plan.checkpoints), rollback: text(plan.rollback, "回滚边界待定义") },
    workflow: { pattern: text(workflow.pattern, "dependency-aware-task-workflow"), current_stage: text(workflow.current_stage, stages[0]?.id ?? "scope"), stages, recovery: text(workflow.recovery, "恢复边界待定义") },
    dependencies: { blocked_by: stringList(dependencies.blocked_by), blocks: stringList(dependencies.blocks), related: stringList(dependencies.related) },
    skills,
    resource_estimate: { status: text(estimate.status, "not-estimated"), basis: text(estimate.basis, "暂无估算依据"), time_minutes: typeof estimate.time_minutes === "number" ? estimate.time_minutes : null, tokens: typeof estimate.tokens === "number" ? estimate.tokens : null, memory_mb: typeof estimate.memory_mb === "number" ? estimate.memory_mb : null, storage_mb: typeof estimate.storage_mb === "number" ? estimate.storage_mb : null },
    provenance: { source: text(provenance.source, "workspace projection"), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, contract_version: numberValue(provenance.contract_version, 1), evidence: stringList(provenance.evidence) },
    authority_boundary: text(source.authority_boundary, "规划为只读投影，执行必须通过 typed action bridge。"),
  };
}

function createFallbackWorkItemPlanning(id: string, title: string, owner: string, acceptance: string[]): WorkItemPlanning {
  const skill = owner.startsWith("codex-") ? owner : "codex-task-execution";
  const stages: PlanningStage[] = [
    { id: "scope", label: "目标与范围", status: acceptance.length ? "completed" : "ready", owner: "codex-requirement-authoring", exit_criteria: "目标、非目标和验收标准明确" },
    { id: "plan", label: "方案与依赖", status: "in_progress", owner: "codex-workflow-design", exit_criteria: "技能、负责人、资源和前置任务已识别" },
    { id: "execute", label: "执行与验证", status: "ready", owner, exit_criteria: "窄范围验证通过并留下可读证据" },
    { id: "review", label: "复核与沉淀", status: "ready", owner: "codex-experience-capture", exit_criteria: "验收、保存点与回滚边界完成" },
  ];
  const milestones: PlanningMilestone[] = stages.map((stage, index) => ({ id: `${id}-${stage.id}`, title: stage.label, status: stage.status, owner: stage.owner, depends_on: index ? [`${id}-${stages[index - 1].id}`] : [], checkpoint: stage.exit_criteria }));
  return {
    status: "partial",
    charter: { goal: title, scope: ["当前工作项及其受控子任务"], non_goals: ["不直接修改 Agent durable state", "不自动执行规划建议"], acceptance },
    plan: { summary: `围绕“${title}”按目标、方案、执行、复核四阶段推进。`, milestones, checkpoints: ["方案确认前检查依赖与权限", "执行阶段检查窄范围证据", "完成前检查验收与保存点"], rollback: "规划投影可重建；真实任务状态只能通过 typed action bridge 回滚或归档。" },
    workflow: { pattern: "dependency-aware-task-workflow", current_stage: "plan", stages, recovery: "失败或宿主中断时保留当前阶段和恢复边界，再由 Resume/Continue 继续。" },
    dependencies: { blocked_by: [], blocks: [], related: [] },
    skills: [
      { id: skill, label: skill === owner ? owner : "任务执行与验证", owner, reason: "根据当前工作项负责人和任务阶段投影", status: "registered", evidence: "config/agent-owner-connections.json" },
      { id: "codex-workflow-design", label: "工作流设计", owner: "codex-workflow-design", reason: "任务规划需要阶段、依赖、检查点和恢复边界", status: "registered", evidence: "skills/codex-workflow-design/SKILL.md" },
    ],
    resource_estimate: { status: "estimate", basis: "projection heuristic; not observed measurement", time_minutes: null, tokens: null, memory_mb: null, storage_mb: null },
    provenance: { source: "demo projection fallback", generated_at: new Date().toISOString(), contract_version: 1, evidence: ["work item owner", "acceptance criteria", "workflow policy"] },
    authority_boundary: "只读任务规划投影；创建、归档、拆解、修改方案和执行工作流必须通过 typed action bridge。",
  };
}

function normalizeTaskSummary(value: unknown, fallbackId: string, fallbackTitle: string): TaskSummary | undefined {
  const source = record(value);
  if (Object.keys(source).length === 0) return undefined;
  const status = record(source.status);
  const progress = record(source.progress);
  const round = record(source.round);
  const stage = record(source.stage);
  const resources = record(source.resources);
  const latest = record(source.latest_activity);
  const acceptance = record(source.acceptance);
  const provenance = record(source.provenance);
  return {
    work_item_id: text(source.work_item_id, fallbackId),
    title: text(source.title, fallbackTitle),
    goal: text(source.goal, fallbackTitle),
    status: { id: text(status.id, "unknown"), label: text(status.label, "待规划") },
    progress: {
      phase: text(progress.phase, "unknown"),
      percent: typeof progress.percent === "number" ? Math.max(0, Math.min(100, progress.percent)) : null,
      attempts_completed: numberValue(progress.attempts_completed),
      attempts_total: numberValue(progress.attempts_total),
      save_point_status: text(progress.save_point_status, "not-available"),
    },
    round: {
      current: Math.max(1, numberValue(round.current, numberValue(progress.attempts_total, 1))),
      total: typeof round.total === "number" ? round.total : null,
      display: text(round.display, `第 ${Math.max(1, numberValue(round.current, 1))} 轮 · 总轮次待确定`),
      known: round.known === true,
    },
    stage: {
      id: text(stage.id, "planning"),
      label: text(stage.label, "任务规划"),
      detail: text(stage.detail, "正在确认当前任务阶段。"),
      next_transition: text(stage.next_transition, "阶段证据明确后进入对应流程"),
    },
    resources: {
      status: text(resources.status, "not-available"),
      source: typeof resources.source === "string" ? resources.source : null,
      time: Object.keys(record(resources.time)).length ? record(resources.time) as TaskSummaryResources["time"] : null,
      tokens: Object.keys(record(resources.tokens)).length ? record(resources.tokens) as TaskSummaryResources["tokens"] : null,
      memory: Object.keys(record(resources.memory)).length ? record(resources.memory) as TaskSummaryResources["memory"] : null,
      storage: Object.keys(record(resources.storage)).length ? record(resources.storage) as TaskSummaryResources["storage"] : null,
    },
    current_focus: text(source.current_focus, "等待任务摘要"),
    latest_activity: Object.keys(latest).length === 0 ? null : {
      type: text(latest.type, "unknown"),
      timestamp: text(latest.timestamp),
      summary: text(latest.summary, "暂无最近活动"),
    },
    key_decisions: stringList(source.key_decisions).slice(0, 8),
    blockers: stringList(source.blockers).slice(0, 8),
    risks: stringList(source.risks).slice(0, 8),
    next_actions: stringList(source.next_actions).slice(0, 8),
    outputs: stringList(source.outputs).slice(0, 8),
    acceptance: {
      status: text(acceptance.status, "not-available"),
      total: numberValue(acceptance.total),
      completed: numberValue(acceptance.completed),
      pending: numberValue(acceptance.pending),
      items: list(acceptance.items).map((entry) => {
        const item = record(entry);
        return { text: text(item.text, "未命名验收项"), status: text(item.status, "not-evaluated") };
      }).slice(0, 20),
    },
    provenance: {
      source: text(provenance.source, "workspace projection"),
      generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null,
      projection_schema_version: numberValue(provenance.projection_schema_version, 1),
      contract_version: numberValue(provenance.contract_version, 1),
    },
    authority_boundary: text(source.authority_boundary, "只读展示与恢复辅助；下一步不会自动执行。"),
  };
}

export function createFallbackTaskSummary(item: WorkItem): TaskSummary {
  const statusLabel = workflowStatusLabels[item.workflow_status] ?? item.workflow_status;
  return {
    work_item_id: item.id,
    title: item.title,
    goal: item.title,
    status: { id: item.workflow_status, label: statusLabel },
    progress: { phase: item.workflow_status, percent: null, attempts_completed: 0, attempts_total: item.attempt_count, save_point_status: "not-available" },
    round: { current: Math.max(1, item.attempt_count), total: null, display: `第 ${Math.max(1, item.attempt_count)} 轮 · 总轮次待确定`, known: false },
    stage: { id: "planning", label: "任务规划", detail: "正在确认当前任务阶段。", next_transition: "阶段证据明确后进入对应流程" },
    resources: { status: "not-available", source: null, time: null, tokens: null, memory: null, storage: null },
    current_focus: item.workflow_status === "completed" ? "保留完成证据" : item.title,
    latest_activity: null,
    key_decisions: [],
    blockers: [],
    risks: [],
    next_actions: ["等待后端任务摘要或补充下一次授权动作。"],
    outputs: [],
    acceptance: {
      status: item.acceptance_criteria.length ? "not-evaluated" : "not-available",
      total: item.acceptance_criteria.length,
      completed: 0,
      pending: item.acceptance_criteria.length,
      items: item.acceptance_criteria.map((text) => ({ text, status: "not-evaluated" })),
    },
    provenance: { source: "legacy work item fallback", generated_at: null, projection_schema_version: 1, contract_version: 2 },
    authority_boundary: "只读展示与恢复辅助；下一步不会自动执行。",
  };
}

function normalizeAttempt(value: unknown, index: number): Attempt {
  const attempt = record(value);
  return {
    id: text(attempt.id, `attempt-${index + 1}`),
    turn: numberValue(attempt.turn, index + 1),
    status: text(attempt.status, "unknown"),
    execution_state: text(attempt.execution_state, "queued"),
    operation: text(attempt.operation),
    work_item_id: text(attempt.work_item_id),
    started_at: text(attempt.started_at),
    finished_at: text(attempt.finished_at),
  };
}

function normalizeOwner(value: unknown, index: number): Owner {
  const owner = record(value);
  return {
    id: text(owner.id, text(owner.owner, `owner-${index + 1}`)),
    plane: text(owner.plane),
    stage: text(owner.stage),
    status: text(owner.status, "registered"),
    produces: stringList(owner.produces),
    skill_path: typeof owner.skill_path === "string" ? owner.skill_path : null,
    agent_path: typeof owner.agent_path === "string" ? owner.agent_path : null,
    description_path: typeof owner.description_path === "string" ? owner.description_path : null,
    triggers: stringList(owner.triggers),
    consumes: stringList(owner.consumes),
    verification: text(owner.verification),
    tool_gate: typeof owner.tool_gate === "string" ? owner.tool_gate : null,
    provenance: text(owner.provenance),
  };
}

function normalizeUnit(value: unknown, index: number): SharedUnit {
  if (typeof value === "string") return { id: value, status: "available" };
  const unit = record(value);
  return {
    id: text(unit.id, text(unit.path, `unit-${index + 1}`)),
    label: text(unit.label, text(unit.name)),
    status: text(unit.status, "available"),
    owner: text(unit.owner),
    evidence: text(unit.evidence, text(unit.source)),
    operation: text(unit.operation),
  };
}

function normalizeOptimizationAssessment(value: unknown): OptimizationAssessment {
  const source = record(value);
  const stages = list(source.stages).map((entry, index) => {
    const stage = record(entry);
    const id = text(stage.id, ["short", "medium", "long"][index] ?? "short") as OptimizationHorizon;
    const decision = text(stage.decision, "review") as OptimizationDecision;
    const confidence = text(stage.confidence, "unknown") as OptimizationStage["confidence"];
    return {
      id: ["short", "medium", "long"].includes(id) ? id : "short",
      label: text(stage.label, id === "short" ? "短期优化" : id === "medium" ? "中期优化" : "长期优化"),
      window: text(stage.window, "待定义"),
      decision: ["trial", "adopt", "defer", "reject", "review"].includes(decision) ? decision : "review",
      score: Math.max(0, Math.min(100, numberValue(stage.score, 0))),
      confidence: ["low", "medium", "high"].includes(confidence) ? confidence : "low",
      rationale: text(stage.rationale, "等待证据"),
      evidence: stringList(stage.evidence).slice(0, 6),
      reversible: booleanValue(stage.reversible, true),
      owner: text(stage.owner, "codex-self-evolution"),
      next_review: text(stage.next_review, "待安排"),
    };
  });
  const factors = list(source.factors).map((entry, index) => {
    const factor = record(entry);
    const impact = text(factor.impact, "neutral") as OptimizationFactor["impact"];
    return {
      id: text(factor.id, `factor-${index + 1}`),
      label: text(factor.label, "未命名因素"),
      value: text(factor.value, "待评估"),
      impact: ["positive", "neutral", "negative"].includes(impact) ? impact : "neutral",
      evidence: text(factor.evidence, "未提供证据"),
    };
  });
  const confidence = text(source.confidence, "unknown") as OptimizationAssessment["confidence"];
  return {
    status: source.status === "available" || source.status === "provisional" ? source.status : "not-available",
    recommendation: text(source.recommendation, "暂无分阶段优化判断"),
    overall_score: typeof source.overall_score === "number" ? Math.max(0, Math.min(100, source.overall_score)) : null,
    confidence: ["low", "medium", "high"].includes(confidence) ? confidence : "unknown",
    factors,
    stages,
    extension_points: stringList(source.extension_points).slice(0, 8),
    contract: {
      name: text(record(source.contract).name, "Optimization Assessment"),
      version: text(record(source.contract).version, "2"),
      source: text(record(source.contract).source, "config/agent-optimization-assessment-contract.json"),
      digest: text(record(source.contract).digest),
    },
    generated_at: typeof source.generated_at === "string" ? source.generated_at : null,
  };
}

function normalizeResourceOptimization(value: unknown): ResourceOptimizationSnapshot {
  const source = record(value);
  const metrics = record(source.metrics);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  const optionalNumber = (value: unknown) => typeof value === "number" && Number.isFinite(value) ? value : null;
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-resource-optimization-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-self-evolution"),
    durable_source: text(source.durable_source),
    policy_source: text(source.policy_source),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    scope: text(source.scope, "workspace"),
    quality_floor: stringList(source.quality_floor).slice(0, 16),
    timing_layers: stringList(source.timing_layers).slice(0, 12),
    metrics: {
      observed_dimensions: stringList(metrics.observed_dimensions).slice(0, 8),
      observed_count: numberValue(metrics.observed_count),
      time_seconds: optionalNumber(metrics.time_seconds),
      input_tokens: optionalNumber(metrics.input_tokens),
      cache_hit_tokens: optionalNumber(metrics.cache_hit_tokens),
      cache_miss_tokens: optionalNumber(metrics.cache_miss_tokens),
      cache_hit_percent: optionalNumber(metrics.cache_hit_percent),
      output_tokens: optionalNumber(metrics.output_tokens),
      total_tokens: optionalNumber(metrics.total_tokens),
      working_set_bytes: optionalNumber(metrics.working_set_bytes),
      private_memory_bytes: optionalNumber(metrics.private_memory_bytes),
      storage_bytes: optionalNumber(metrics.storage_bytes),
      storage_file_count: optionalNumber(metrics.storage_file_count),
    },
    strategies: list(source.strategies).slice(0, 8).map((entry, index) => {
      const strategy = record(entry);
      return { id: text(strategy.id, `strategy-${index + 1}`), label: text(strategy.label), status: text(strategy.status, "candidate"), summary: text(strategy.summary), action: text(strategy.action), reversible: booleanValue(strategy.reversible, true), evidence: stringList(strategy.evidence).slice(0, 8), authority_boundary: text(strategy.authority_boundary) };
    }),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), source_status: text(provenance.source_status), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackResourceOptimization(): ResourceOptimizationSnapshot {
  return normalizeResourceOptimization(undefined);
}

function normalizeTaskRecovery(value: unknown): TaskRecoverySnapshot {
  const source = record(value);
  const queueCounts = record(source.queue_counts);
  const checkpoint = record(source.checkpoint);
  const recoverySignal = record(source.recovery_signal);
  const recentEvent = record(recoverySignal.recent_event);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-task-recovery-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-self-evolution"),
    session_id: text(source.session_id),
    phase: text(source.phase, "unknown"),
    work_status: text(source.work_status, "unknown"),
    turn_count: numberValue(source.turn_count),
    pending_write_count: numberValue(source.pending_write_count),
    queue_counts: { steer: numberValue(queueCounts.steer), follow_up: numberValue(queueCounts.follow_up), next_turn: numberValue(queueCounts.next_turn) },
    checkpoint: Object.keys(checkpoint).length ? { id: text(checkpoint.id), accepted: booleanValue(checkpoint.accepted), operation: text(checkpoint.operation), snapshot_id: text(checkpoint.snapshot_id), created_at: text(checkpoint.created_at) } : null,
    recovery_signal: { restart_required: booleanValue(recoverySignal.restart_required), interrupted_operation: booleanValue(recoverySignal.interrupted_operation), recent_event: Object.keys(recentEvent).length ? { type: text(recentEvent.type), timestamp: text(recentEvent.timestamp), resume_boundary: text(recentEvent.resume_boundary) } : null },
    recommended_operation: text(source.recommended_operation, "Resume"),
    reasons: stringList(source.reasons).slice(0, 8),
    durable_sources: stringList(source.durable_sources).slice(0, 8),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), source_status: text(provenance.source_status), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackTaskRecovery(): TaskRecoverySnapshot {
  return normalizeTaskRecovery(undefined);
}

function normalizeProviderQuota(value: unknown): ProviderQuotaSnapshot {
  const source = record(value);
  const blocker = record(source.blocker);
  const reentry = record(source.reentry_condition);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-provider-quota-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-runtime-environments"),
    provider_state: text(source.provider_state, "unknown"),
    observed: booleanValue(source.observed),
    source: text(source.source, "unavailable"),
    blocker: Object.keys(blocker).length ? { type: text(blocker.type), reason: text(blocker.reason) } : null,
    attempt_action: text(source.attempt_action, "wait_for_explicit_provider_signal"),
    automation_status: text(source.automation_status, "ACTIVE"),
    allow_immediate_retry: booleanValue(source.allow_immediate_retry),
    poll_allowed: booleanValue(source.poll_allowed),
    loopx_slots_are_separate: booleanValue(source.loopx_slots_are_separate, true),
    loopx_slot_spend_allowed: booleanValue(source.loopx_slot_spend_allowed),
    reentry_condition: Object.keys(reentry).length ? { mode: text(reentry.mode, "event"), event: text(reentry.event), explicit_signal_required: booleanValue(reentry.explicit_signal_required, true), poll_allowed: booleanValue(reentry.poll_allowed), same_state_action: text(reentry.same_state_action, "hold_current_attempt_without_polling") } : null,
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), source_status: text(provenance.source_status), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackProviderQuota(): ProviderQuotaSnapshot {
  return normalizeProviderQuota(undefined);
}

function normalizeFusionProjection(value: unknown): FusionProjectionSnapshot {
  const source = record(value);
  const cycle = record(source.cycle);
  const workspaceService = record(source.workspace_service);
  const geaRuntime = record(source.gea_runtime);
  const savePoint = record(geaRuntime.save_point);
  const alignment = record(source.continuation_alignment);
  const mismatch = record(alignment.mismatch_diagnostics);
  const mismatchReentry = record(mismatch.reentry_condition);
  const llm = record(source.llm_integration);
  const routing = record(llm.provider_and_model_routing);
  const toolSchema = record(llm.tool_schema_compatibility);
  const transport = record(llm.streaming_and_transport);
  const context = record(llm.context_and_tokens);
  const usage = record(llm.official_usage_limits);
  const privacy = record(llm.privacy_and_credentials);
  const retry = record(llm.retries_and_fallback);
  const observability = record(llm.observability);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version), model: text(source.model, "agent-fusion-projection-parity-snapshot"), status: text(source.status, "attention"), owner: text(source.owner, "codex-self-evolution"),
    cycle: { cycle_id: text(cycle.cycle_id), plan_cycle_id: text(cycle.plan_cycle_id), current_phase_id: text(cycle.current_phase_id), plan_phase_id: text(cycle.plan_phase_id), bound: booleanValue(cycle.bound), accepted_rows: numberValue(cycle.accepted_rows), total_rows: numberValue(cycle.total_rows) },
    workspace_service: { projection_status: text(workspaceService.projection_status), typed_action_bridge: text(workspaceService.typed_action_bridge), mutation_from_projection: booleanValue(workspaceService.mutation_from_projection), state_transition_source: text(workspaceService.state_transition_source) },
    gea_runtime: { session_id: text(geaRuntime.session_id), phase: text(geaRuntime.phase, "unknown"), latest_queue_todo_id: text(geaRuntime.latest_queue_todo_id), pending_write_count: numberValue(geaRuntime.pending_write_count), save_point: Object.keys(savePoint).length ? { id: text(savePoint.id), accepted: booleanValue(savePoint.accepted), operation: text(savePoint.operation) } : null, queue_and_savepoint_stable: booleanValue(geaRuntime.queue_and_savepoint_stable) },
    continuation_alignment: {
      status: text(alignment.status, "unavailable"), gea_next_todo_id: text(alignment.gea_next_todo_id), phase_next_todo_id: text(alignment.phase_next_todo_id), loopx_active_todo_id: text(alignment.loopx_active_todo_id), aligned: booleanValue(alignment.aligned), loopx_source_status: text(alignment.loopx_source_status, "missing"), required_capabilities: stringList(alignment.required_capabilities).slice(0, 12), capability_source: text(alignment.capability_source),
      mismatch_diagnostics: {
        status: text(mismatch.status, "diagnosed"), reason_code: text(mismatch.reason_code, "source_missing"), disagreeing_sources: stringList(mismatch.disagreeing_sources).filter((sourceName) => ["gea_next_turn", "phase_continuation", "loopx_claimed_advancement"].includes(sourceName)).slice(0, 3),
        reentry_condition: { mode: text(mismatchReentry.mode, "event"), event: text(mismatchReentry.event, "continuation_sources_changed"), condition: text(mismatchReentry.condition, "gea_next_turn_phase_continuation_and_loopx_claimed_advancement_are_present_and_equal"), retry_allowed: booleanValue(mismatchReentry.retry_allowed), provider_mutation_allowed: booleanValue(mismatchReentry.provider_mutation_allowed), native_probe_required: booleanValue(mismatchReentry.native_probe_required), loopx_slot_spend_allowed: booleanValue(mismatchReentry.loopx_slot_spend_allowed) },
      },
    },
    llm_integration: {
      status: text(llm.status, "attention"), independent_from_native: booleanValue(llm.independent_from_native),
      provider_and_model_routing: { status: text(routing.status, "attention"), source: text(routing.source), credentials_projected: booleanValue(routing.credentials_projected) },
      tool_schema_compatibility: { status: text(toolSchema.status, "attention"), source: text(toolSchema.source), unknown_capability_invented: booleanValue(toolSchema.unknown_capability_invented) },
      streaming_and_transport: { status: text(transport.status, "attention"), restart_required_exit: text(transport.restart_required_exit), automatic_retry: text(transport.automatic_retry) },
      context_and_tokens: { status: text(context.status, "not-available"), source: text(context.source), completion_claim_from_missing_usage: booleanValue(context.completion_claim_from_missing_usage) },
      official_usage_limits: { status: text(usage.status, "unavailable"), provider_state: text(usage.provider_state, "unknown"), blocker_type: text(usage.blocker_type), loopx_slots_are_separate: booleanValue(usage.loopx_slots_are_separate, true), loopx_slot_spend_allowed: booleanValue(usage.loopx_slot_spend_allowed), polling_from_projection: booleanValue(usage.polling_from_projection) },
      privacy_and_credentials: { status: text(privacy.status, "gated"), credential_values_projected: booleanValue(privacy.credential_values_projected), raw_private_trace_projected: booleanValue(privacy.raw_private_trace_projected) },
      retries_and_fallback: { status: text(retry.status, "bounded"), blind_retry: booleanValue(retry.blind_retry), native_codex_fallback: booleanValue(retry.native_codex_fallback), transport_recovery_owner: text(retry.transport_recovery_owner) },
      observability: { status: text(observability.status, "degraded"), runtime_source_status: text(observability.runtime_source_status), resource_evidence_status: text(observability.resource_evidence_status), continuation_alignment_status: text(observability.continuation_alignment_status, "attention"), cycle_id: text(observability.cycle_id), session_id: text(observability.session_id) },
    },
    cross_layer_checks: list(source.cross_layer_checks).slice(0, 12).map((entry) => { const row = record(entry); return { id: text(row.id), passed: booleanValue(row.passed), layers: stringList(row.layers).slice(0, 6) }; }),
    state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackFusionProjection(): FusionProjectionSnapshot { return normalizeFusionProjection(undefined); }

function normalizeEvidenceTrace(value: unknown): EvidenceTraceSnapshot {
  const source = record(value);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-source-output-evidence-trace"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-experience-capture"),
    session_id: text(source.session_id),
    trace_count: numberValue(source.trace_count),
    complete_trace_count: numberValue(source.complete_trace_count),
    traces: list(source.traces).slice(0, 6).map((entry, index) => {
      const trace = record(entry);
      const sourceNode = record(trace.source);
      const outputNode = record(trace.output);
      const evidenceNode = record(trace.evidence);
      return {
        trace_id: text(trace.trace_id, `trace-${index + 1}`),
        turn: numberValue(trace.turn),
        operation: text(trace.operation),
        status: text(trace.status, "partial"),
        source: Object.keys(sourceNode).length ? { node_id: text(sourceNode.node_id), snapshot_id: text(sourceNode.snapshot_id), goal_sha256: text(sourceNode.goal_sha256), authority_sha256: text(sourceNode.authority_sha256), resource_refs: stringList(sourceNode.resource_refs).slice(0, 8), created_at: text(sourceNode.created_at) } : null,
        output: Object.keys(outputNode).length ? { node_id: text(outputNode.node_id), operation: text(outputNode.operation), result_kind: text(outputNode.result_kind), artifact_refs: stringList(outputNode.artifact_refs).slice(0, 8), recorded_at: text(outputNode.recorded_at) } : null,
        evidence: Object.keys(evidenceNode).length ? { node_id: text(evidenceNode.node_id), save_point_id: text(evidenceNode.save_point_id), accepted: booleanValue(evidenceNode.accepted), snapshot_id: text(evidenceNode.snapshot_id), git_head: text(evidenceNode.git_head), created_at: text(evidenceNode.created_at) } : null,
        links: list(trace.links).slice(0, 4).map((link) => { const row = record(link); return { from: text(row.from), to: text(row.to), relation: text(row.relation) }; }),
      };
    }),
    durable_sources: stringList(source.durable_sources).slice(0, 8),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), source_status: text(provenance.source_status), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackEvidenceTrace(): EvidenceTraceSnapshot {
  return normalizeEvidenceTrace(undefined);
}

function normalizeCapabilityRouting(value: unknown): CapabilityRoutingSnapshot {
  const source = record(value);
  const catalog = record(source.catalog);
  const exposure = record(source.exposure);
  const gates = record(source.gates);
  const deferGuard = record(exposure.auto_defer_guard);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-capability-routing-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-self-evolution"),
    policy_status: text(source.policy_status),
    terminal_goal: text(source.terminal_goal),
    catalog: {
      read_mode: text(catalog.read_mode),
      refresh_mode: text(catalog.refresh_mode),
      unknown_cache: text(catalog.unknown_cache),
      known_empty_cache: text(catalog.known_empty_cache),
      stale_surface: text(catalog.stale_surface),
      never_block_on_external_capability: booleanValue(catalog.never_block_on_external_capability),
      fields: stringList(catalog.fields).slice(0, 24),
    },
    exposure: {
      pools: list(exposure.pools).slice(0, 8).map((entry) => {
        const pool = record(entry);
        return { id: text(pool.id), meaning: text(pool.meaning), defer_mode: text(pool.defer_mode) };
      }),
      route_sequence: stringList(exposure.route_sequence).slice(0, 16),
      meta_operations: stringList(exposure.meta_operations).slice(0, 8),
      auto_defer_guard: {
        enabled: booleanValue(deferGuard.enabled),
        requires: stringList(deferGuard.requires).slice(0, 8),
        fallback: text(deferGuard.fallback),
      },
    },
    gates: {
      approval_required_capabilities: text(gates.approval_required_capabilities),
      deferred_route_may_bypass_gate: booleanValue(gates.deferred_route_may_bypass_gate),
      intent_labels_grant_authority: booleanValue(gates.intent_labels_grant_authority),
      arbitrary_code_execution: text(gates.arbitrary_code_execution),
      external_mcp_refresh: text(gates.external_mcp_refresh),
    },
    resource_versions: record(source.resource_versions),
    durable_sources: stringList(source.durable_sources).slice(0, 8),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: {
      panel: text(record(source.extension_points).panel),
      renderer: text(record(source.extension_points).renderer),
      navigation: text(record(source.extension_points).navigation),
      action_adapter: text(record(source.extension_points).action_adapter),
      validator: text(record(source.extension_points).validator),
    },
    provenance: {
      source: text(provenance.source),
      source_commit: text(provenance.source_commit),
      generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null,
      redaction: text(provenance.redaction),
    },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackCapabilityRouting(): CapabilityRoutingSnapshot {
  return normalizeCapabilityRouting(undefined);
}

function normalizeAgentMemorySkill(value: unknown): AgentMemorySkillSnapshot {
  const source = record(value);
  const memoryState = record(source.memory_state);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-memory-as-skill-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "experience-memory-agent"),
    authority_owner: text(source.authority_owner, "global-experience-agent"),
    policy_status: text(source.policy_status),
    capability_kind: text(source.capability_kind, "registered-functional-unit"),
    operations: list(source.operations).slice(0, 8).map((entry) => {
      const operation = record(entry);
      return { id: text(operation.id), action: text(operation.action), owner: text(operation.owner), authority: text(operation.authority, "owner-routed"), read_before_write: booleanValue(operation.read_before_write) };
    }),
    memory_state: {
      root: text(memoryState.root),
      database_status: text(memoryState.database_status, "unknown"),
      snapshot_status: text(memoryState.snapshot_status, "unknown"),
      database_bytes: optionalNumberValue(memoryState.database_bytes),
      snapshot_bytes: optionalNumberValue(memoryState.snapshot_bytes),
      content_exposed: booleanValue(memoryState.content_exposed),
    },
    memory_types: stringList(source.memory_types).slice(0, 16),
    memory_layers: stringList(source.memory_layers).slice(0, 12),
    diagnostics: stringList(source.diagnostics).slice(0, 12),
    durable_sources: stringList(source.durable_sources).slice(0, 8),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), backend: text(provenance.backend), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentMemorySkill(): AgentMemorySkillSnapshot {
  return normalizeAgentMemorySkill(undefined);
}

function normalizeAgentChunkingRetrieval(value: unknown): AgentChunkingRetrievalSnapshot {
  const source = record(value);
  const input = record(source.input_contract);
  const runner = record(source.runner);
  const calibration = record(source.calibration);
  const minimum = record(source.minimum_baseline);
  const authority = record(source.authority);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0),
    model: text(source.model, "agent-chunking-retrieval-snapshot"),
    status: text(source.status, "unavailable"),
    owner: text(source.owner, "codex-information-gathering"),
    policy_status: text(source.policy_status),
    capability_kind: text(source.capability_kind, "retrieval-evidence-functional-unit"),
    input_contract: { preferred_source: text(input.preferred_source), accepted_sources: stringList(input.accepted_sources).slice(0, 8), required_chunk_fields: stringList(input.required_chunk_fields).slice(0, 8), optional_chunk_fields: stringList(input.optional_chunk_fields).slice(0, 12) },
    layers: list(source.layers).slice(0, 6).map((entry) => { const layer = record(entry); return { id: text(layer.id), name: text(layer.name), default: booleanValue(layer.default), strategies: stringList(layer.strategies).slice(0, 16), local_baseline: text(layer.local_baseline), gate: text(layer.gate), use_when: text(layer.use_when) }; }),
    local_baseline: text(source.local_baseline),
    runner: { path: text(runner.path), python: text(runner.python), test: text(runner.test), dependencies: text(runner.dependencies), status: text(runner.status, "unknown") },
    calibration: { steps: stringList(calibration.steps).slice(0, 8), local_rerank: text(calibration.local_rerank), default_temperature: numberValue(calibration.default_temperature, 1), default_refusal_threshold: numberValue(calibration.default_refusal_threshold, 0.35), refusal_rule: text(calibration.refusal_rule) },
    metrics: stringList(source.metrics).slice(0, 16),
    minimum_baseline: { recall_at_3: numberValue(minimum.recall_at_3, 1), mrr: numberValue(minimum.mrr, 0.5), false_accept_rate: numberValue(minimum.false_accept_rate, 0) },
    authority: { allowed_without_extra_gate: stringList(authority.allowed_without_extra_gate).slice(0, 16), requires_owner_gate: stringList(authority.requires_owner_gate).slice(0, 16), privacy_rule: text(authority.privacy_rule), source_verification_rule: text(authority.source_verification_rule) },
    durable_sources: stringList(source.durable_sources).slice(0, 8),
    state_contract: text(source.state_contract),
    failure_boundary: text(source.failure_boundary),
    proving_validator: text(source.proving_validator),
    extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) },
    provenance: { source: text(provenance.source), runner: text(provenance.runner), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) },
    authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentChunkingRetrieval(): AgentChunkingRetrievalSnapshot {
  return normalizeAgentChunkingRetrieval(undefined);
}

function normalizeAgentSkillInvocationGovernance(value: unknown): AgentSkillInvocationGovernanceSnapshot {
  const source = record(value);
  const policySource = record(source.source);
  const hierarchy = record(source.information_hierarchy);
  const bounds = record(hierarchy.bounds);
  const extensions = record(source.extension_points);
  const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-skill-invocation-governance-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), architecture_owner: text(source.architecture_owner, "codex-architecture-iteration"), policy_status: text(source.policy_status), capability_kind: text(source.capability_kind, "skill-invocation-governance"),
    source: { primary: text(policySource.primary), commit: text(policySource.commit), adaptation: text(policySource.adaptation), installation_decision: text(policySource.installation_decision) },
    invocation_classes: list(source.invocation_classes).slice(0, 4).map((entry) => { const item = record(entry); return { id: text(item.id), local_mapping: text(item.local_mapping), allowed_callers: stringList(item.allowed_callers).slice(0, 8), description_rule: text(item.description_rule), context_or_cognitive_load_rule: text(item.context_or_cognitive_load_rule) }; }),
    information_hierarchy: { active_top_level_owner_count: numberValue(hierarchy.active_top_level_owner_count, 0), max_recommended_description_chars: numberValue(hierarchy.max_recommended_description_chars, 240), max_owner_internal_description_chars: numberValue(hierarchy.max_owner_internal_description_chars, 220), max_imported_wrapper_description_chars: numberValue(hierarchy.max_imported_wrapper_description_chars, 140), dynamic_adjustment_enabled: booleanValue(hierarchy.dynamic_adjustment_enabled), bounds: Object.entries(bounds).reduce<Record<string, number>>((acc, [key, value]) => { if (typeof value === "number" && Number.isFinite(value)) acc[key] = value; return acc; }, {}) },
    workflow_adaptations: list(source.workflow_adaptations).slice(0, 12).map((entry) => { const item = record(entry); return { id: text(item.id), source_pattern: text(item.source_pattern), local_owner: text(item.local_owner), rule: text(item.rule) }; }),
    rejected_or_deferred: list(source.rejected_or_deferred).slice(0, 8).map((entry) => { const item = record(entry); return { item: text(item.item), reason: text(item.reason) }; }),
    terminal_goal_contribution: stringList(source.terminal_goal_contribution).slice(0, 8), durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), source_commit: text(provenance.source_commit), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentSkillInvocationGovernance(): AgentSkillInvocationGovernanceSnapshot {
  return normalizeAgentSkillInvocationGovernance(undefined);
}

function normalizeAgentIntentRecognition(value: unknown): AgentIntentRecognitionSnapshot {
  const source = record(value); const policySource = record(source.source); const terminology = record(source.terminology); const grill = record(source.grill_me); const guidance = record(source.final_response_guidance); const safety = record(source.safety); const deliberation = record(source.deliberation); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-intent-recognition-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), architecture_owner: text(source.architecture_owner, "codex-architecture-iteration"), policy_status: text(source.policy_status), capability_kind: text(source.capability_kind, "intent-routing-functional-unit"), source: { repository: text(policySource.repository), path: text(policySource.path), adaptation: text(policySource.adaptation), runtime: text(policySource.runtime) }, principles: stringList(source.principles).slice(0, 12), layers: list(source.layers).slice(0, 8).map((entry) => { const item = record(entry); return { id: text(item.id), name: text(item.name), purpose: text(item.purpose), status: text(item.status), side_effect: text(item.side_effect, "none") }; }), confidence_bands: Object.entries(record(source.confidence_bands)).reduce<Record<string, number>>((acc, [key, value]) => { if (typeof value === "number" && Number.isFinite(value)) acc[key] = value; return acc; }, {}), terminology: { source: text(terminology.source), required_fields: stringList(terminology.required_fields).slice(0, 8), normalization_rule: text(terminology.normalization_rule), ambiguity_rule: text(terminology.ambiguity_rule) }, grill_me: { enabled: booleanValue(grill.enabled), name: text(grill.name, "Intent Clarification Grill-me"), max_questions: numberValue(grill.max_questions, 3), trigger: stringList(grill.trigger).slice(0, 8), not_when: stringList(grill.not_when).slice(0, 8), question_order: stringList(grill.question_order).slice(0, 8) }, final_response_guidance: { enabled: booleanValue(guidance.enabled), name: text(guidance.name, "Recommended Expression"), required_in_every_ordinary_final_response: booleanValue(guidance.required_in_every_ordinary_final_response), display_label: text(guidance.display_label), placement: text(guidance.placement), exact_output_exception: text(guidance.exact_output_exception) }, safety: { llm_adapter_status: text(safety.llm_adapter_status), intent_labels_grant_authority: booleanValue(safety.intent_labels_grant_authority), low_confidence_action: text(safety.low_confidence_action) }, deliberation: { source: text(deliberation.source), trigger_operations: stringList(deliberation.trigger_operations).slice(0, 8), checkpoint_checks: list(deliberation.checkpoint_checks).slice(0, 8).map((entry) => { const item = record(entry); return { id: text(item.id), question: text(item.question), lens: text(item.lens) }; }) }, durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentIntentRecognition(): AgentIntentRecognitionSnapshot {
  return normalizeAgentIntentRecognition(undefined);
}

function normalizeAgentLoopControl(value: unknown): AgentLoopControlSnapshot {
  const source = record(value); const policySource = record(source.source); const control = record(source.control_plane); const points = record(source.control_points); const harness = record(source.harness_requirements); const authority = record(source.authority); const evaluation = record(source.evaluation); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return { schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-loop-control-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), policy_status: text(source.policy_status), capability_kind: text(source.capability_kind, "bounded-agent-loop-control-plane"), source: { repository: text(policySource.repository), path: text(policySource.path), adaptation: text(policySource.adaptation) }, purpose: text(source.purpose), control_plane: { relationship_to_data_plane: text(control.relationship_to_data_plane), local_runtime: text(control.local_runtime), state_projection: text(control.state_projection), test: text(control.test) }, phases: stringList(source.phases).slice(0, 8), phase_mapping: list(source.phase_mapping).slice(0, 8).map((entry) => { const item = record(entry); return { phase: text(item.phase), events: stringList(item.events).slice(0, 12) }; }), one_step_rule: text(source.one_step_rule), owner_rule: text(source.owner_rule), control_points: { max_iterations_default: numberValue(points.max_iterations_default, 10), max_iterations_hard_rule: text(points.max_iterations_hard_rule), overflow_behavior: text(points.overflow_behavior), termination_stop_conditions: stringList(points.termination_stop_conditions).slice(0, 12), termination_failure_behavior: text(points.termination_failure_behavior), transport_recovery_rule: text(points.transport_recovery_rule), host_watchdog_threshold_seconds: numberValue(points.host_watchdog_threshold_seconds, 180), context_budget_minimum_retained_turns: numberValue(points.context_budget_minimum_retained_turns, 3) }, harness_requirements: { configuration: stringList(harness.configuration).slice(0, 8), tracing: stringList(harness.tracing).slice(0, 12), error_handler: text(harness.error_handler) }, authority: { allowed_without_extra_gate: stringList(authority.allowed_without_extra_gate).slice(0, 12), requires_owner_gate: stringList(authority.requires_owner_gate).slice(0, 12), privacy_rule: text(authority.privacy_rule), source_verification_rule: text(authority.source_verification_rule) }, evaluation: { required_checks: stringList(evaluation.required_checks).slice(0, 12), max_iterations: numberValue(evaluation.max_iterations, 10), termination_conditions: numberValue(evaluation.termination_conditions, 3), owner_gate_preserved: booleanValue(evaluation.owner_gate_preserved), raw_private_trace_in_git: booleanValue(evaluation.raw_private_trace_in_git) }, durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary) };
}

export function createFallbackAgentLoopControl(): AgentLoopControlSnapshot { return normalizeAgentLoopControl(undefined); }

function normalizeAgentAutonomousCapabilityDecision(value: unknown): AgentAutonomousCapabilityDecisionSnapshot {
  const source = record(value); const contract = record(source.contract); const conflict = record(source.conflict_policy); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-autonomous-capability-decision-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), policy_status: text(source.policy_status), capability_kind: text(source.capability_kind, "autonomous-capability-selection"), purpose: text(source.purpose),
    contract: { default_mode: text(contract.default_mode), output: text(contract.output), selection_is_not_authority: booleanValue(contract.selection_is_not_authority, true), smallest_sufficient_set: booleanValue(contract.smallest_sufficient_set, true), learned_capability_admission: text(contract.learned_capability_admission), unknown_handling: text(contract.unknown_handling), explicit_operation_precedence: text(contract.explicit_operation_precedence) },
    decision_classes: list(source.decision_classes).slice(0, 8).map((entry) => { const item = record(entry); return { id: text(item.id), meaning: text(item.meaning), execution: text(item.execution) }; }),
    capabilities: list(source.capabilities).slice(0, 64).map((entry) => { const item = record(entry); return { id: text(item.id), owner: text(item.owner), decision_class: text(item.decision_class), trigger_count: numberValue(item.trigger_count), keyword_count: numberValue(item.keyword_count), negative_trigger_count: numberValue(item.negative_trigger_count), suppress_on_negative: booleanValue(item.suppress_on_negative), threshold: numberValue(item.threshold), cost_class: text(item.cost_class), activation: text(item.activation), gate: text(item.gate), verification: text(item.verification) }; }),
    conflict_policy: { negative_trigger_wins: booleanValue(conflict.negative_trigger_wins, true), simple_task_floor: text(conflict.simple_task_floor), high_risk_override: text(conflict.high_risk_override), multiple_capabilities: text(conflict.multiple_capabilities) },
    pressure_tests: stringList(source.pressure_tests).slice(0, 12), required_evidence: stringList(source.required_evidence).slice(0, 12), invalidation_conditions: stringList(source.invalidation_conditions).slice(0, 12), durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentAutonomousCapabilityDecision(): AgentAutonomousCapabilityDecisionSnapshot { return normalizeAgentAutonomousCapabilityDecision(undefined); }

function normalizeAgentInterfacePolicy(value: unknown): AgentInterfacePolicySnapshot {
  const source = record(value); const authority = record(source.authority_contract); const exitContract = record(source.exit_contract); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return {
    schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-interface-policy-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-architecture-iteration"), runtime_controller: text(source.runtime_controller, "codex-self-evolution"), policy_status: text(source.policy_status), default_decision: text(source.default_decision, "deny"), capability_kind: text(source.capability_kind, "typed-interface-authority"),
    authority_contract: { default_scope: text(authority.default_scope, "functional"), scopes: stringList(authority.scopes).slice(0, 8), rules: stringList(authority.rules).slice(0, 12), evidence_rule: text(authority.evidence_rule) },
    permission_classes: list(source.permission_classes).slice(0, 12).map((entry) => { const item = record(entry); return { id: text(item.id), description: text(item.description) }; }),
    interfaces: list(source.interfaces).slice(0, 8).map((entry) => { const item = record(entry); return { id: text(item.id), audience: text(item.audience), permissions: stringList(item.permissions).slice(0, 8), structural_mutation: text(item.structural_mutation), rule: text(item.rule) }; }),
    operation_permissions: list(source.operation_permissions).slice(0, 64).map((entry) => { const item = record(entry); return { operation: text(item.operation), permission: text(item.permission) }; }),
    structural_surface_count: numberValue(source.structural_surface_count), exit_contract: { required_fields: stringList(exitContract.required_fields).slice(0, 12), rule: text(exitContract.rule) }, exits: list(source.exits).slice(0, 12).map((entry) => { const item = record(entry); return { id: text(item.id), audience: stringList(item.audience).slice(0, 8), status: text(item.status) }; }), durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary),
  };
}

export function createFallbackAgentInterfacePolicy(): AgentInterfacePolicySnapshot { return normalizeAgentInterfacePolicy(undefined); }

function normalizeAgentTransportRecovery(value: unknown): AgentTransportRecoverySnapshot {
  const source = record(value); const detection = record(source.detection); const watchdog = record(detection.host_watchdog); const recovery = record(source.recovery); const prompt = record(source.user_prompt); const verification = record(source.verification); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return { schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-transport-recovery-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), supporting_owners: stringList(source.supporting_owners).slice(0, 8), policy_status: text(source.policy_status), capability_kind: text(source.capability_kind, "restart-required-transport-recovery"), purpose: text(source.purpose), applies_to: stringList(source.applies_to).slice(0, 8), detection: { only_before_completion: booleanValue(detection.only_before_completion, true), fatal_pattern_count: numberValue(detection.fatal_pattern_count), completed_markers: stringList(detection.completed_markers).slice(0, 8), host_watchdog: { enabled: booleanValue(watchdog.enabled, true), snapshot_source: text(watchdog.snapshot_source), stall_threshold_seconds: numberValue(watchdog.stall_threshold_seconds, 180), classification: text(watchdog.classification, "host-stall-suspected"), automatic_action: text(watchdog.automatic_action, "persist-marker-and-prompt"), never_force_kill: booleanValue(watchdog.never_force_kill, true) } }, recovery: { automatic_retry: text(recovery.automatic_retry, "disabled_after_classification"), state_status: text(recovery.state_status, "blocked-restart-required"), exit_type: text(recovery.exit_type, "restart-required"), preserve_session: booleanValue(recovery.preserve_session, true), preserve_pending_writes: booleanValue(recovery.preserve_pending_writes, true), child_propagation: text(recovery.child_propagation, "parent-visible"), resume_boundary: text(recovery.resume_boundary) }, user_prompt: { language: text(prompt.language, "zh-CN"), required_fields: stringList(prompt.required_fields).slice(0, 8), never_include: stringList(prompt.never_include).slice(0, 12) }, verification: { classifier: text(verification.classifier), host_detector: text(verification.host_detector), runtime: text(verification.runtime), test: text(verification.test), host_test: text(verification.host_test) }, durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary) };
}

export function createFallbackAgentTransportRecovery(): AgentTransportRecoverySnapshot { return normalizeAgentTransportRecovery(undefined); }

function normalizeAgentRelationEvolution(value: unknown): AgentRelationEvolutionSnapshot {
  const source = record(value); const evolution = record(source.evolution); const authority = record(source.authority); const sources = record(source.sources); const extensions = record(source.extension_points); const provenance = record(source.provenance);
  return { schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-relation-evolution-snapshot"), status: text(source.status, "degraded"), owner: text(source.owner, "codex-architecture-iteration"), experience_owner: text(source.experience_owner, "codex-experience-capture"), error_owner: text(source.error_owner, "codex-error-feedback"), capability_kind: text(source.capability_kind, "evidence-adaptive-agent-relationship-graph"), agent_id: text(source.agent_id, "global-experience-agent"), agent_kind: text(source.agent_kind, "root"), selected_mode: text(source.selected_mode, "single-owner"), selected_mode_reason: text(source.selected_mode_reason), relations: list(source.relations).slice(0, 32).map((entry) => { const item = record(entry); return { type: text(item.type), from: text(item.from), to: text(item.to), authority: text(item.authority) }; }), shared_information_units: list(source.shared_information_units).slice(0, 16).map((entry) => { const item = record(entry); return { id: text(item.id), access: text(item.access), source_count: numberValue(item.source_count), consumer_rule: text(item.consumer_rule) }; }), shared_functional_units: list(source.shared_functional_units).slice(0, 16).map((entry) => { const item = record(entry); return { id: text(item.id), invocation: text(item.invocation), source_count: numberValue(item.source_count), write_rule: text(item.write_rule) }; }), collaboration_mode_count: numberValue(source.collaboration_mode_count), evolution: { mode: text(evolution.mode, "evidence-adaptive-at-runtime"), automatic_changes_allowed: stringList(evolution.automatic_changes_allowed).slice(0, 12), automatic_changes_forbidden: stringList(evolution.automatic_changes_forbidden).slice(0, 16), canonical_change_gate: text(evolution.canonical_change_gate) }, authority: { inherited_not_expanded: booleanValue(authority.inherited_not_expanded, true), mode_is_not_authority: booleanValue(authority.mode_is_not_authority, true), owner_gates_preserved: booleanValue(authority.owner_gates_preserved, true), write_surface_expansion: booleanValue(authority.write_surface_expansion, false) }, sources: { policy: text(sources.policy), registry: text(sources.registry), owner_network: text(sources.owner_network), error_feedback_index: text(sources.error_feedback_index) }, durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), runtime: text(provenance.runtime), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary) };
}

export function createFallbackAgentRelationEvolution(): AgentRelationEvolutionSnapshot { return normalizeAgentRelationEvolution(undefined); }

function normalizeAgentPhaseProgress(value: unknown): AgentPhaseProgressSnapshot {
  const source = record(value); const projection = record(source.projection_coverage); const closure = record(source.independent_closure); const gaps = record(source.remaining_gaps); const extensions = record(source.extension_points); const provenance = record(source.provenance); const current = record(source.current_phase); const proof = record(current.proof);
  return { schema_version: numberValue(source.schema_version, 0), model: text(source.model, "agent-phase-progress-snapshot"), status: text(source.status, "unavailable"), owner: text(source.owner, "codex-self-evolution"), phase: numberValue(source.phase, 1), phase_name: text(source.phase_name, "capability-completion"), desktop_scope: text(source.desktop_scope, "1440x900"), mobile_in_scope: booleanValue(source.mobile_in_scope, false), projection_coverage: { completed: numberValue(projection.completed), total: numberValue(projection.total), percent: numberValue(projection.percent) }, independent_closure: { accepted: numberValue(closure.accepted), total: numberValue(closure.total), percent: numberValue(closure.percent), pending: phaseStringList(closure.pending).slice(0, 12) }, remaining_gaps: { count: numberValue(gaps.count), total: numberValue(gaps.total), percent: numberValue(gaps.percent), items: phaseStringList(gaps.items).slice(0, 12) }, elapsed_minutes: numberValue(source.elapsed_minutes), expected_total_minutes: numberValue(source.expected_total_minutes), estimated_remaining_minutes: nullableNumber(source.estimated_remaining_minutes), estimate_status: text(source.estimate_status, "unknown"), owner_gate_wait_minutes: numberValue(source.owner_gate_wait_minutes), estimate_basis: text(source.estimate_basis), estimate_confidence: text(source.estimate_confidence), pending_capabilities: phaseStringList(source.pending_capabilities).slice(0, 12), phase2_allowed: booleanValue(source.phase2_allowed), phase3_allowed: booleanValue(source.phase3_allowed), durable_sources: stringList(source.durable_sources).slice(0, 8), state_contract: text(source.state_contract), failure_boundary: text(source.failure_boundary), proving_validator: text(source.proving_validator), extension_points: { panel: text(extensions.panel), renderer: text(extensions.renderer), navigation: text(extensions.navigation), action_adapter: text(extensions.action_adapter), validator: text(extensions.validator) }, provenance: { source: text(provenance.source), generated_at: typeof provenance.generated_at === "string" ? provenance.generated_at : null, redaction: text(provenance.redaction) }, authority_boundary: text(source.authority_boundary), current_phase: { number: numberValue(current.number, 2), name: text(current.name, "unified-desktop-ui-interaction"), status: text(current.status, "unavailable"), proof: { completed: numberValue(proof.completed), total: numberValue(proof.total), remaining: numberValue(proof.remaining), percent: numberValue(proof.percent) }, gate: text(current.gate, "unknown"), gate_reason: text(current.gate_reason, "当前阶段证据不可用"), evidence_path: text(current.evidence_path), phase3_status: text(current.phase3_status, "gated") } };
}

export function createFallbackAgentPhaseProgress(): AgentPhaseProgressSnapshot { return normalizeAgentPhaseProgress(undefined); }

export function normalizeWorkspace(value: unknown): WorkspaceSnapshot {
  const source = record(value);
  const team = record(source.team);
  const savePoint = record(source.save_point);
  const resourceEvidence = record(source.resource_evidence);
  const terminology = record(source.terminology_admission);
  const normalizedItems = list(source.work_items).map(normalizeWorkItem);
  const summaryEntries = list(source.task_summaries).map((entry) => normalizeTaskSummary(entry, text(record(entry).work_item_id), text(record(entry).title, "未命名工作项"))).filter((entry): entry is TaskSummary => Boolean(entry));
  const summariesById = new Map(summaryEntries.map((entry) => [entry.work_item_id, entry]));
  normalizedItems.forEach((item) => { if (item.summary) summariesById.set(item.id, item.summary); });
  normalizedItems.forEach((item) => {
    item.summary = summariesById.get(item.id) ?? createFallbackTaskSummary(item);
    item.summary.round = normalizeTaskSummaryRound(item.summary.round, item.summary.progress.attempts_total || item.attempt_count || 1);
    summariesById.set(item.id, item.summary);
  });
  return {
    schema_version: numberValue(source.schema_version, 1),
    status: text(source.status, "degraded"),
    model: text(source.model, "agent-collaboration-workspace"),
    generated_at: text(source.generated_at),
    session_id: text(source.session_id, "unavailable"),
    work_items: normalizedItems,
    task_summaries: Array.from(summariesById.values()),
    attempts: list(source.attempts).map(normalizeAttempt),
    run_events: list(source.run_events).map((entry) => {
      const event = record(entry);
      return {
        type: text(event.type, "unknown"),
        timestamp: text(event.timestamp),
        data: record(event.data),
      };
    }),
    discussions: list(source.discussions).map((entry, index) => {
      const discussion = record(entry);
      return { id: text(discussion.id, `discussion-${index + 1}`), work_item_id: text(discussion.work_item_id), role: text(discussion.role, "system"), content: text(discussion.content), timestamp: text(discussion.timestamp), stage: text(discussion.stage), resource_summary: text(discussion.resource_summary), authority_boundary: text(discussion.authority_boundary) };
    }),
    save_point:
      Object.keys(savePoint).length === 0
        ? null
        : {
            id: text(savePoint.id),
            accepted: booleanValue(savePoint.accepted),
            operation: text(savePoint.operation),
            snapshot_id: text(savePoint.snapshot_id),
            git_head: text(savePoint.git_head),
          },
    attention_items: list(source.attention_items).map((entry) => {
      const item = record(entry);
      return {
        severity: text(item.severity, "medium"),
        kind: text(item.kind, "attention"),
        summary: text(item.summary),
      };
    }),
    team: {
      root_agent: text(team.root_agent, "global-experience-agent"),
      selected_collaboration_mode: text(team.selected_collaboration_mode, "single-owner"),
      relations: list(team.relations).map(record),
      child_count: numberValue(team.child_count),
      authority_inherited_not_expanded: booleanValue(team.authority_inherited_not_expanded, true),
    },
    runtime_sources: record(source.runtime_sources),
    resource_evidence: {
      status: text(resourceEvidence.status, "not-available"),
      source: typeof resourceEvidence.source === "string" ? resourceEvidence.source : null,
      summary: typeof resourceEvidence.summary === "string" ? resourceEvidence.summary : null,
    },
    resource_optimization: normalizeResourceOptimization(source.resource_optimization),
    task_recovery: normalizeTaskRecovery(source.task_recovery),
    provider_quota: normalizeProviderQuota(source.provider_quota),
    fusion_projection: normalizeFusionProjection(source.fusion_projection),
    evidence_trace: normalizeEvidenceTrace(source.evidence_trace),
    capability_routing: normalizeCapabilityRouting(source.capability_routing),
    memory_skill: normalizeAgentMemorySkill(source.memory_skill),
    chunking_retrieval: normalizeAgentChunkingRetrieval(source.chunking_retrieval),
    skill_invocation_governance: normalizeAgentSkillInvocationGovernance(source.skill_invocation_governance),
    intent_recognition: normalizeAgentIntentRecognition(source.intent_recognition),
    loop_control: normalizeAgentLoopControl(source.loop_control),
    autonomous_capability_decision: normalizeAgentAutonomousCapabilityDecision(source.autonomous_capability_decision),
    interface_policy: normalizeAgentInterfacePolicy(source.interface_policy),
    transport_recovery: normalizeAgentTransportRecovery(source.transport_recovery),
    relation_evolution: normalizeAgentRelationEvolution(source.relation_evolution),
    phase_progress: normalizeAgentPhaseProgress(source.phase_progress),
    workflow: record(source.workflow),
  owners: list(source.owners).map(normalizeOwner),
    information_units: list(source.information_units).map(normalizeUnit),
    functional_units: list(source.functional_units).map(normalizeUnit),
    terminology_admission: {
      status: text(terminology.status, "not-available"),
      canonical_term: text(terminology.canonical_term),
      disposition: text(terminology.disposition),
      evidence: text(terminology.evidence),
      version: text(terminology.version),
    },
    optimization_assessment: normalizeOptimizationAssessment(source.optimization_assessment),
    mcp_servers: list(source.mcp_servers).map((entry) => {
      const server = record(entry);
      return {
        name: text(server.name),
        command: text(server.command),
        args: text(server.args),
        status: text(server.status, "configured"),
      };
    }),
    error_reports: list(source.error_reports).map((entry) => {
      const report = record(entry);
      return {
        id: text(report.id),
        created_at: text(report.created_at),
        module: text(report.module),
        component: text(report.component),
        incident_family: text(report.incident_family, "unknown"),
        status: text(report.status, "observed"),
        symptom: text(report.symptom),
        path: text(report.path),
      };
    }),
    vault_file:
      Object.keys(record(source.vault_file)).length === 0
        ? null
        : {
            path: text(record(source.vault_file).path),
            content: text(record(source.vault_file).content),
          },
    vault_files: list(source.vault_files).map((entry) => {
      const note = record(entry);
      return {
        path: text(note.path),
        name: text(note.name),
        folder: text(note.folder),
        source: text(note.source, "vault"),
      };
    }),
    agent_documentation: list(source.agent_documentation).map((entry) => {
      const documentation = record(entry);
      return {
        id: text(documentation.id),
        name: text(documentation.name, "Agent maintenance documentation"),
        path: text(documentation.path),
        summary: text(documentation.summary),
        content: text(documentation.content),
        source: text(documentation.source, "docs/agent-maintenance"),
      };
    }),
  };
}

const ownerIds = [
  "codex-self-evolution",
  "codex-requirement-authoring",
  "codex-workflow-design",
  "codex-task-execution",
  "codex-architecture-iteration",
  "codex-information-gathering",
  "codex-learning",
  "codex-conversation-continuity",
  "codex-experience-capture",
  "codex-knowledge-system",
  "codex-error-feedback",
  "codex-exact-word-layout",
  "codex-image-workflow",
  "codex-office-cli",
  "codex-text-style",
  "codex-file-organization",
  "codex-credential-management",
  "codex-tool-installation",
  "codex-runtime-environments",
  "codex-git-operations",
  "codex-project-optimization",
  "codex-skill-packaging",
  "codex-skill-portability",
];

let demoWorkspaceState: WorkspaceSnapshot | null = null;
let activeWorkspaceDataSource: WorkspaceDataSource = "demo";

export function createDemoWorkspace(): WorkspaceSnapshot {
  const now = new Date().toISOString();
  const rootId = "global-experience-demo";
  const workItems: WorkItem[] = [
    {
      id: rootId,
      kind: "root-work-item",
      title: "融合 Multica 协作界面与 Global Experience Agent",
      status: "in_progress",
      workflow_status: "in_progress",
      agent_id: "global-experience-agent",
      assignee: { type: "agent", id: "global-experience-agent", role: "accountable-leader" },
      trigger: { type: "explicit-user-request", operation: "StartWork" },
      parent_id: null,
      attempt_count: 3,
      acceptance_criteria: ["Multica 视觉和交互保持一致", "Global Experience Agent 保持唯一控制器", "中文展示且英文机器字段可审计"],
      merge_status: "unaccepted-save-point",
      human_review_required: true,
      created_at: now,
      updated_at: now,
      settings: { priority: "medium", labels: [], due_at: null, human_review_required: true, updated_at: null },
    },
    {
      id: "child-ui",
      kind: "child-work-item",
      title: "实现 Multica 风格 React 工作台",
      status: "in_progress",
      workflow_status: "in_progress",
      agent_id: "codex-task-execution",
      assignee: { type: "agent", id: "codex-task-execution", role: "bounded-worker" },
      trigger: { type: "leader-delegation", operation: "DelegateSubagent" },
      parent_id: rootId,
      attempt_count: 1,
      acceptance_criteria: ["单 HTML 构建产物", "选择状态持久化"],
      merge_status: "pending",
      human_review_required: true,
      created_at: now,
      updated_at: now,
      settings: { priority: "medium", labels: [], due_at: null, human_review_required: true, updated_at: null },
    },
    {
      id: "child-runtime",
      kind: "child-work-item",
      title: "连接 Codex 与 GEA 运行时投影",
      status: "ready",
      workflow_status: "ready",
      agent_id: "codex-runtime-environments",
      assignee: { type: "agent", id: "codex-runtime-environments", role: "bounded-worker" },
      trigger: { type: "leader-delegation", operation: "DelegateSubagent" },
      parent_id: rootId,
      attempt_count: 0,
      acceptance_criteria: ["只消费 GEA 稳定投影"],
      merge_status: "pending",
      human_review_required: true,
      created_at: now,
      updated_at: now,
      settings: { priority: "medium", labels: [], due_at: null, human_review_required: true, updated_at: null },
    },
    {
      id: "review-terms",
      kind: "child-work-item",
      title: "完成术语准入与兼容性处置",
      status: "review",
      workflow_status: "review",
      agent_id: "codex-self-evolution",
      assignee: { type: "agent", id: "codex-self-evolution", role: "bounded-worker" },
      trigger: { type: "leader-delegation", operation: "DelegateSubagent" },
      parent_id: rootId,
      attempt_count: 1,
      acceptance_criteria: ["canonical term 有实际功能证据"],
      merge_status: "pending",
      human_review_required: true,
      created_at: now,
      updated_at: now,
      settings: { priority: "medium", labels: [], due_at: null, human_review_required: true, updated_at: null },
    },
  ];
  workItems.forEach((item) => { item.summary = createFallbackTaskSummary(item); });

  const demoWorkspace: WorkspaceSnapshot = {
    schema_version: 2,
    status: "active",
    model: "agent-collaboration-workspace",
    generated_at: now,
    session_id: rootId,
    work_items: workItems,
    task_summaries: workItems.map((item) => item.summary as TaskSummary),
    attempts: [
      { id: "turn-1", turn: 1, status: "settled", execution_state: "completed", operation: "StartWork", work_item_id: rootId, started_at: now, finished_at: now },
      { id: "turn-2", turn: 2, status: "in_progress", execution_state: "running", operation: "Continue", work_item_id: rootId, started_at: now, finished_at: "" },
    ],
    run_events: [
      { type: "session", timestamp: now, data: { agent_id: "global-experience-agent", model: "codex" } },
      { type: "child_delegated", timestamp: now, data: { child_id: "child-ui", agent_id: "codex-task-execution", status: "in_progress" } },
      { type: "save_point_committed", timestamp: now, data: { id: "save-point-demo", accepted: false, operation: "Continue" } },
    ],
    discussions: [],
    save_point: { id: "save-point-demo", accepted: false, operation: "Continue", snapshot_id: "snapshot-demo", git_head: "" },
    attention_items: [{ severity: "medium", kind: "human-review", summary: "术语准入和宿主壳层复核仍待完成。" }],
    team: {
      root_agent: "global-experience-agent",
      selected_collaboration_mode: "lead-specialist-reviewer-recorder",
      relations: [],
      child_count: 3,
      authority_inherited_not_expanded: true,
    },
    runtime_sources: { status: "active", selected: "codex-native" },
    resource_evidence: { status: "available", source: ".codex/project/global-experience-agent-last-run.json", summary: "演示模式：实时资源证据将由 GEA 稳定投影提供。" },
    resource_optimization: {
      schema_version: 1,
      model: "agent-resource-optimization-snapshot",
      status: "ready",
      owner: "codex-self-evolution",
      durable_source: ".codex/project/global-experience-agent-last-run.json",
      policy_source: "config/loopx-resource-policy.json",
      state_contract: "只读消费 GEA 资源账本，不建立并行事实源。",
      failure_boundary: "缺失指标仅降级对应建议。",
      proving_validator: "scripts/Test-AgentResourceOptimizationSnapshot.ps1",
      scope: "workspace",
      quality_floor: ["required_validation", "privacy_redaction", "rollback_boundary"],
      timing_layers: ["user_outcome", "agent_session", "controller_operation", "tool_wait", "recovery_retry", "validation_writeback", "resource_version"],
      metrics: { observed_dimensions: ["time", "tokens", "memory", "storage"], observed_count: 4, time_seconds: 0.8, input_tokens: 100000, cache_hit_tokens: 82000, cache_miss_tokens: 18000, cache_hit_percent: 82, output_tokens: 2000, total_tokens: 102000, working_set_bytes: 512 * 1024 * 1024, private_memory_bytes: 420 * 1024 * 1024, storage_bytes: 450 * 1024 * 1024, storage_file_count: 18000 },
      strategies: [{ id: "incremental-context-reuse", label: "增量上下文复用", status: "effective", summary: "缓存复用有效。", action: "continue-same-session", reversible: true, evidence: ["metrics.cache_hit_percent"], authority_boundary: "建议不跳过 Resume 与验证。" }],
      extension_points: { panel: "workspace.resource-optimization.panel.v1", renderer: "workspace.resource-optimization.renderer.v1", navigation: "workspace.resource-optimization.navigation.v1", action_adapter: "workspace.resource-optimization.action-adapter.v1", validator: "scripts/Test-AgentResourceOptimizationSnapshot.ps1" },
      provenance: { source: ".codex/project/global-experience-agent-last-run.json", source_status: "persisted", generated_at: now, redaction: "allowlisted aggregate metrics only" },
      authority_boundary: "只读资源建议；高风险动作仍需独立门禁。",
    },
    task_recovery: {
      schema_version: 1,
      model: "agent-task-recovery-snapshot",
      status: "ready",
      owner: "codex-self-evolution",
      session_id: "demo-session",
      phase: "idle",
      work_status: "ready",
      turn_count: 3,
      pending_write_count: 0,
      queue_counts: { steer: 0, follow_up: 0, next_turn: 2 },
      checkpoint: { id: "save-point-demo", accepted: true, operation: "StoreMemory", snapshot_id: "snapshot-demo", created_at: now },
      recovery_signal: { restart_required: false, interrupted_operation: false, recent_event: { type: "recovery_completed", timestamp: now, resume_boundary: "accepted save point" } },
      recommended_operation: "Continue",
      reasons: ["已接纳保存点处于空闲状态，可在同一会话继续。"],
      durable_sources: ["durable session state", "append-only recovery events", "accepted save point"],
      state_contract: "只读恢复状态推导，不建立第二生命周期事实源。",
      failure_boundary: "缺失恢复证据仅降级本快照；不修改状态、不盲重试、不启动第二会话。",
      proving_validator: "scripts/Test-AgentCollaborationWorkspace.ps1",
      extension_points: { panel: "workspace.task-recovery.panel.v1", renderer: "workspace.task-recovery.renderer.v1", navigation: "workspace.task-recovery.overview-navigation.v1", action_adapter: "workspace.typed-action-bridge.Resume-or-Continue", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
      provenance: { source: "selected durable GEA session", source_status: "loaded", generated_at: now, redaction: "allowlisted recovery metadata only" },
      authority_boundary: "恢复快照仅建议 Resume 或 Continue，不执行操作或扩大权限。",
    },
    provider_quota: {
      schema_version: 1,
      model: "agent-provider-quota-snapshot",
      status: "ready",
      owner: "codex-runtime-environments",
      provider_state: "available",
      observed: true,
      source: "demo-host-provider-signal",
      blocker: null,
      attempt_action: "continue_only_after_normal_quota_gate",
      automation_status: "ACTIVE",
      allow_immediate_retry: false,
      poll_allowed: false,
      loopx_slots_are_separate: true,
      loopx_slot_spend_allowed: false,
      reentry_condition: null,
      state_contract: "只读显示官方模型额度状态；LoopX 槽位保持独立。",
      failure_boundary: "演示数据不触发轮询、重试、额度消费或 Provider 路由变更。",
      proving_validator: "scripts/Test-AgentCollaborationWorkspace.ps1",
      extension_points: { panel: "workspace.agent-provider-quota.panel.v1", renderer: "workspace.agent-provider-quota.renderer.v1", action_adapter: "workspace.typed-action-bridge.InspectRecovery", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
      provenance: { source: "demo workspace snapshot", source_status: "demo", generated_at: now, redaction: "allowlisted quota metadata only" },
      authority_boundary: "演示投影不授予 Provider 访问权，也不改变官方额度。",
    },
    fusion_projection: {
      schema_version: 1,
      model: "agent-fusion-projection-parity-snapshot",
      status: "ready",
      owner: "codex-self-evolution",
      cycle: { cycle_id: "demo-cycle", plan_cycle_id: "demo-cycle", current_phase_id: "phase3-gea-llm-recovery", plan_phase_id: "phase3-gea-llm-recovery", bound: true, accepted_rows: 1, total_rows: 1 },
      workspace_service: { projection_status: "active", typed_action_bridge: "scripts/Invoke-AgentCollaborationWorkspaceAction.ps1", mutation_from_projection: false, state_transition_source: "demo typed action audit" },
      gea_runtime: { session_id: "demo-session", phase: "idle", latest_queue_todo_id: "todo_demo_phase3", pending_write_count: 0, save_point: { id: "save-point-demo", accepted: true, operation: "StoreMemory" }, queue_and_savepoint_stable: true },
      continuation_alignment: { status: "aligned", gea_next_todo_id: "todo_demo_phase3", phase_next_todo_id: "todo_demo_phase3", loopx_active_todo_id: "todo_demo_phase3", aligned: true, loopx_source_status: "demo", required_capabilities: ["shell", "filesystem_write", "agent_todos", "goal_boundary"], capability_source: "demo canonical capability fixture", mismatch_diagnostics: { status: "clear", reason_code: "aligned", disagreeing_sources: [], reentry_condition: { mode: "event", event: "continuation_sources_changed", condition: "gea_next_turn_phase_continuation_and_loopx_claimed_advancement_are_present_and_equal", retry_allowed: false, provider_mutation_allowed: false, native_probe_required: false, loopx_slot_spend_allowed: false } } },
      llm_integration: { status: "bounded-ready", independent_from_native: true, provider_and_model_routing: { status: "ready", source: "demo routing", credentials_projected: false }, tool_schema_compatibility: { status: "ready", source: "demo typed interface", unknown_capability_invented: false }, streaming_and_transport: { status: "ready", restart_required_exit: "restart-required", automatic_retry: "disabled_after_classification" }, context_and_tokens: { status: "measured", source: "demo resource evidence", completion_claim_from_missing_usage: false }, official_usage_limits: { status: "ready", provider_state: "available", blocker_type: "", loopx_slots_are_separate: true, loopx_slot_spend_allowed: false, polling_from_projection: false }, privacy_and_credentials: { status: "gated", credential_values_projected: false, raw_private_trace_projected: false }, retries_and_fallback: { status: "bounded", blind_retry: false, native_codex_fallback: true, transport_recovery_owner: "codex-self-evolution" }, observability: { status: "ready", runtime_source_status: "active", resource_evidence_status: "available", continuation_alignment_status: "aligned", cycle_id: "demo-cycle", session_id: "demo-session" } },
      cross_layer_checks: [{ id: "continuation-todo-alignment", passed: true, layers: ["GEA", "Workspace", "LoopX"] }],
      state_contract: "演示端只读展示与融合端相同的三层恢复字段。",
      failure_boundary: "演示状态不授权 Provider、GEA、LoopX 或 Native 副作用。",
      proving_validator: "ui/src/core/workspace.test.ts",
      extension_points: { panel: "workspace.agent-fusion-projection.panel.v1", renderer: "workspace.agent-fusion-projection.renderer.v1", action_adapter: "workspace.typed-action-bridge.agent-fusion-projection", validator: "ui/src/core/workspace.test.ts" },
      provenance: { source: "demo workspace snapshot", generated_at: now, redaction: "allowlisted parity fields only" },
      authority_boundary: "融合投影仅提供验收证据，不执行恢复或改变权限。",
    },
    evidence_trace: {
      schema_version: 1,
      model: "agent-source-output-evidence-trace",
      status: "ready",
      owner: "codex-experience-capture",
      session_id: "demo-session",
      trace_count: 1,
      complete_trace_count: 1,
      traces: [{ trace_id: "trace-demo-session-turn-3", turn: 3, operation: "StoreMemory", status: "complete", source: { node_id: "source-snapshot-demo", snapshot_id: "snapshot-demo", goal_sha256: "demo-goal-hash", authority_sha256: "demo-authority-hash", resource_refs: ["agent/40-runtime/Get-AgentCollaborationWorkspace.ps1"], created_at: now }, output: { node_id: "output-turn-3-StoreMemory", operation: "StoreMemory", result_kind: "memory-stored", artifact_refs: [".codex/project/agent-memory/memory.db"], recorded_at: now }, evidence: { node_id: "evidence-save-point-demo", save_point_id: "save-point-demo", accepted: true, snapshot_id: "snapshot-demo", git_head: "demo-head", created_at: now }, links: [{ from: "source-snapshot-demo", to: "output-turn-3-StoreMemory", relation: "produced" }, { from: "output-turn-3-StoreMemory", to: "evidence-save-point-demo", relation: "proved_by" }] }],
      durable_sources: ["append-only GEA turn events", "immutable turn snapshots", "recorded tool results", "committed save points"],
      state_contract: "只读连接来源、输出和保存点证据，不建立并行事实源。",
      failure_boundary: "缺失阶段只形成 partial trace；不补造节点、不读取原始私密载荷。",
      proving_validator: "scripts/Test-AgentCollaborationWorkspace.ps1",
      extension_points: { panel: "workspace.evidence-trace.panel.v1", renderer: "workspace.evidence-trace.renderer.v1", navigation: "workspace.evidence-trace.attempt-navigation.v1", action_adapter: "workspace.read-only-evidence-navigation", validator: "scripts/Test-AgentCollaborationWorkspace.ps1" },
      provenance: { source: "selected durable GEA session events", source_status: "loaded", generated_at: now, redaction: "allowlisted source/output/evidence metadata only" },
      authority_boundary: "追踪只解释来源与证明，不重放操作或接纳保存点。",
    },
    workflow: {
      pattern: "persistent-work-item-and-bounded-attempt",
      work_item_completion_independent_from_attempt: true,
      final_accountable_review_required: true,
    },
    owners: ownerIds.map((id, index) => ({ id, plane: index < 4 ? "control" : "delivery", status: "registered" })),
    information_units: [
      { id: "experience-records", label: "已验证经验", status: "available", owner: "codex-experience-capture" },
      { id: "relation-snapshot", label: "关系快照", status: "available", owner: "codex-self-evolution" },
      { id: "resource-evidence", label: "资源证据", status: "available", owner: "codex-runtime-environments" },
      { id: "terminology-registry", label: "术语登记", status: "provisional", owner: "codex-self-evolution" },
    ],
    functional_units: [
      { id: "start-work", label: "开始工作", status: "available", owner: "global-experience-agent", operation: "Continue" },
      { id: "resume-session", label: "恢复会话", status: "available", owner: "global-experience-agent", operation: "Resume" },
      { id: "refresh-workspace", label: "刷新工作台", status: "available", owner: "global-experience-agent", operation: "Refresh" },
      { id: "resource-observation", label: "资源观测", status: "available", owner: "codex-runtime-environments" },
    ],
    terminology_admission: {
      status: "provisional",
      canonical_term: "Agent Collaboration Workspace",
      disposition: "awaiting-actual-function-evidence",
      evidence: "Multica-style shell + GEA stable projection",
      version: "demo",
    },
    optimization_assessment: {
      status: "provisional",
      recommendation: "先做短期可逆试点；中期用重复任务证据复核；长期结构调整必须单独过架构与人工确认边界。",
      overall_score: 72,
      confidence: "medium",
      factors: [
        { id: "user-effort", label: "用户工作量", value: "短期可减少重复判断", impact: "positive", evidence: "工作台已集中展示工作项、队列和 Attention。" },
        { id: "reversibility", label: "可逆性", value: "短期高 / 长期中", impact: "positive", evidence: "先以投影和只读试点评估，不直接改变 Agent 结构。" },
        { id: "repeatability", label: "重复收益", value: "需要更多真实任务样本", impact: "neutral", evidence: "当前 demo 只有一组稳定投影，尚不足以证明跨项目收益。" },
        { id: "coordination-cost", label: "协作成本", value: "中期需增加后端字段与校验", impact: "negative", evidence: "前端字段必须与 action/projection contract 同步。" },
        { id: "authority-risk", label: "权限风险", value: "长期结构变更需独立 gate", impact: "negative", evidence: "优化判断不能扩大 owner、写面或工具权限。" },
      ],
      stages: [
        { id: "short", label: "短期优化", window: "当前迭代 · 0-2 周", decision: "trial", score: 86, confidence: "high", rationale: "把阶段判断呈现在同一工作台，先验证用户能否更快识别下一步。", evidence: ["使用现有 Attention 与保存点", "只读 demo 投影", "无需新增控制器"], reversible: true, owner: "codex-task-execution", next_review: "完成 3 次真实工作台复核后" },
        { id: "medium", label: "中期优化", window: "1-3 个月", decision: "review", score: 71, confidence: "medium", rationale: "将判断字段接入后端 projection，并用重复任务、失败恢复和 owner 路由数据校准权重。", evidence: ["需要后端 schema 对齐", "需要 CDP 多视口回归", "需要观察真实桥接结果"], reversible: true, owner: "codex-self-evolution", next_review: "累计 10 个可比较任务样本后" },
        { id: "long", label: "长期优化", window: "3-12 个月", decision: "defer", score: 58, confidence: "low", rationale: "只有在跨项目证据稳定后，才考虑把阶段判断纳入全局经验与结构优化流程。", evidence: ["需要跨项目复用证据", "需要失效条件与回滚记录", "不得绕过架构 iteration gate"], reversible: false, owner: "codex-architecture-iteration", next_review: "完成一次完整全局迭代后" },
      ],
      extension_points: ["可插拔权重策略：用户工作量、收益、风险、可逆性、证据新鲜度", "可插拔阶段窗口：按项目类型覆盖默认时间范围", "可插拔评估器：规则、统计或模型辅助，但输出必须带证据与置信度", "可插拔决策出口：试点、采纳、延后、拒绝、人工复核"],
      contract: { name: "Optimization Assessment", version: "2", source: "config/agent-optimization-assessment-contract.json", digest: "demo-contract-v2" },
      generated_at: now,
    },
    mcp_servers: [
      { name: "codebase-memory-mcp", command: "codebase-memory-mcp.exe", args: "--ui=true --port=9749", status: "available" },
      { name: "node_repl", command: "node_repl.exe", args: "", status: "configured" },
      { name: "officecli", command: "officecli.exe", args: "mcp", status: "configured" },
    ],
    error_reports: [
      { id: "ERR-DEMO-1", created_at: now, module: "codex-native-collaboration-shell", component: "native-page-source.js", incident_family: "ui-rendering", status: "verified", symptom: "渲染器崩溃：null props 传入 jsx runtime", path: ".codex/errors/ERR-DEMO-1" },
      { id: "ERR-DEMO-2", created_at: now, module: "codex-multica-shell", component: "command-console.tsx", incident_family: "ui-interaction", status: "observed", symptom: "命令面板高亮越界", path: ".codex/errors/ERR-DEMO-2" },
      { id: "ERR-DEMO-3", created_at: now, module: "codex-experience-capture", component: "overlay-builder.mjs", incident_family: "build-validation", status: "verified", symptom: "Overlay marker 校验失败", path: ".codex/errors/ERR-DEMO-3" },
    ],
    vault_file: {
      path: "knowledge-vault/00-Home/Global Experience System.md",
      content: "# Global Experience System\n\n## 原则\n\n- 每个条目都必须是**已验证**的经验\n- 术语通过准入门禁后才能成为规范术语\n\n```\nStartWork -> SavePoint -> Verify\n```\n\n> 参考：Agent Memory System",
    },
    vault_files: [
      { path: "knowledge-vault/00-Home/Global Experience System.md", name: "Global Experience System", folder: "00-Home", source: "vault" },
      { path: "knowledge-vault/30-Knowledge/Agent Memory System.md", name: "Agent Memory System", folder: "30-Knowledge", source: "vault" },
      { path: "knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md", name: "Agent Collaboration Workspace", folder: "30-Knowledge", source: "vault" },
      { path: "docs/SKILL-TERMINOLOGY.md", name: "SKILL-TERMINOLOGY", folder: "docs", source: "docs" },
    ],
    agent_documentation: [
      { id: "root-global-experience-agent", name: "Global Experience Agent maintenance", path: "docs/agent-maintenance/global-experience-agent.md", summary: "Root runtime entry, extension contract, verification order, and resource discipline.", content: "# Global Experience Agent maintenance\n\nUse Resume for an existing save point and keep mutations behind the typed action bridge.", source: "docs/agent-maintenance" },
      { id: "child-agent-template", name: "Child Agent template maintenance", path: "docs/agent-maintenance/child-agent-template.md", summary: "Bounded child lifecycle, profile adaptation, merge verification, and recovery boundary.", content: "# Child Agent template maintenance\n\nEvery child needs a bounded goal, isolated write surface, acceptance criteria, and merge verifier.", source: "docs/agent-maintenance" },
    ],
  };
  if (demoWorkspace.vault_file) {
    demoWorkspace.vault_file.content += "\n\n关联笔记：[[Agent Memory System]]\n\n![工作台缓存示意图](https://images.example.test/workbench-cache.png?fit=cover&v=2)";
  }
  return demoWorkspace;
}

declare global {
  interface Window {
    __CODEX_MULTICA_WORKSPACE__?: unknown;
    openai?: {
      callTool?: (input: { name: string; arguments?: Record<string, unknown> }) => Promise<unknown>;
    };
    electronBridge?: {
      getAgentCollaborationWorkspace?: () => Promise<unknown>;
      runAgentCollaborationAction?: (input: WorkspaceActionPayload & { action: WorkspaceAction }) => Promise<unknown>;
      readAgentCollaborationVaultFile?: (input: { path: string }) => Promise<unknown>;
      readAgentCollaborationVaultAsset?: (input: { path: string }) => Promise<unknown>;
    };
  }
}

export interface VaultFileContent { path: string; content: string }

export async function readVaultFile(path: string): Promise<VaultFileContent | null> {
  if (typeof window !== "undefined" && typeof window.electronBridge?.readAgentCollaborationVaultFile === "function") {
    const result = await window.electronBridge.readAgentCollaborationVaultFile({ path });
    const value = record(result);
    return typeof value.content === "string" ? { path: text(value.path, path), content: value.content } : null;
  }
  try {
    const response = await fetch(`/api/vault-file?path=${encodeURIComponent(path)}`, { headers: { Accept: "application/json" } });
    if (!response.ok) return null;
    const value = record(await response.json());
    return typeof value.content === "string" ? { path: text(value.path, path), content: value.content } : null;
  } catch {
    return null;
  }
}

export async function readVaultAsset(path: string): Promise<{ path: string; dataUrl: string } | null> {
  const cached = readVaultAssetCache().entries.find((entry) => entry.path === path && entry.projection_digest === activeProjectionDigest);
  if (cached) return cached.status === "hit" && cached.data_url ? { path: cached.path, dataUrl: cached.data_url } : null;
  if (typeof window !== "undefined" && typeof window.electronBridge?.readAgentCollaborationVaultAsset === "function") {
    try {
      const result = await window.electronBridge.readAgentCollaborationVaultAsset({ path });
      const value = record(result);
      const dataUrl = typeof value.data_url === "string" ? value.data_url : null;
      cacheVaultAsset(path, dataUrl);
      return dataUrl ? { path: text(value.path, path), dataUrl } : null;
    } catch {
      cacheVaultAsset(path, null);
      return null;
    }
  }
  return null;
}

function actionResult(value: unknown): WorkspaceActionResult {
  const candidate = value && typeof value === "object" ? (value as Record<string, unknown>) : {};
  const structured = candidate.structuredContent;
  if (structured && typeof structured === "object") return structured as unknown as WorkspaceActionResult;
  const content = Array.isArray(candidate.content) ? candidate.content : [];
  const text = content.find((entry) => entry && typeof entry === "object" && (entry as Record<string, unknown>).type === "text") as Record<string, unknown> | undefined;
  if (typeof text?.text === "string") {
    try {
      return JSON.parse(text.text) as WorkspaceActionResult;
    } catch {
      return { status: "passed", message: text.text } as WorkspaceActionResult;
    }
  }
  return candidate as unknown as WorkspaceActionResult;
}

export async function runWorkspaceAction(action: WorkspaceAction, payload: WorkspaceActionPayload = {}): Promise<WorkspaceActionResult> {
  if (typeof window === "undefined") throw new Error("工作台 action 只能在宿主页面中执行。");
  if (typeof window.electronBridge?.runAgentCollaborationAction === "function") {
    return actionResult(await window.electronBridge.runAgentCollaborationAction({ action, ...payload }));
  }
  if (typeof window.openai?.callTool === "function") {
    return actionResult(await window.openai.callTool({
      name: "agent_collaboration_workspace_action",
      arguments: { action, ...payload, ...(payload.settings ? { settings: payload.settings } : {}) },
    }));
  }
  if ((action === "InspectRecovery" && activeWorkspaceDataSource === "demo") || ["CreateWorkItem", "ArchiveWorkItem", "PlanWorkItem", "DecomposeWorkItem", "AskWorkItem"].includes(action)) {
    return runDemoWorkspaceAction(action, payload);
  }
  const response = await fetch("/api/actions", {
    method: "POST",
    headers: { Accept: "application/json", "Content-Type": "application/json" },
    body: JSON.stringify({ action, ...payload }),
  });
  if (!response.ok) {
    let message = `workspace action bridge returned ${response.status}`;
    try {
      const failure = record(await response.json());
      if (typeof failure.message === "string" && failure.message.trim()) message = failure.message.trim();
    } catch {
      // Keep the status-based fallback when the bridge did not return JSON.
    }
    throw new Error(message);
  }
  return actionResult(await response.json());
}

function runDemoWorkspaceAction(action: WorkspaceAction, payload: WorkspaceActionPayload): WorkspaceActionResult {
  const current = demoWorkspaceState ?? createDemoWorkspace();
  demoWorkspaceState = current;
  if (action === "InspectRecovery") {
    const operation = inspectRecoverySnapshot(current);
    return { status: "passed", action, operation, projection: current, message: `恢复检查完成：${operation.decision.disposition} / ${operation.decision.recommended_operation}` };
  }
  const id = payload.workItemId;
  if (action === "CreateWorkItem") {
    const title = (payload.title || payload.goal || "未命名演示任务").trim();
    if (!title || title.length > 200) throw new Error("CreateWorkItem requires a title of 200 characters or fewer.");
    const now = new Date().toISOString();
    const created: WorkItem = { id: `demo-task-${Date.now()}`, kind: "root-work-item", title, status: "ready", workflow_status: "ready", agent_id: "global-experience-agent", assignee: { type: "agent", id: "global-experience-agent", role: "accountable-leader" }, trigger: { type: "explicit-user-request", operation: "CreateWorkItem" }, parent_id: null, attempt_count: 0, acceptance_criteria: [], merge_status: "none", human_review_required: true, created_at: now, updated_at: now, settings: { priority: "medium", labels: ["演示新建"], due_at: null, human_review_required: true, updated_at: now } };
    created.summary = createFallbackTaskSummary(created);
    created.planning = createFallbackWorkItemPlanning(created.id, title, created.agent_id, []);
    current.work_items = [created, ...current.work_items];
    current.task_summaries = current.work_items.map((item) => item.summary as TaskSummary);
    return { status: "passed", action, projection: current, message: "演示任务已创建，当前数据保存在本地演示快照。" };
  }
  if (!id) throw new Error(`${action} requires workItemId.`);
  const item = current.work_items.find((candidate) => candidate.id === id);
  if (!item) throw new Error(`Work Item was not found: ${id}`);
  if (action === "AskWorkItem") {
    const question = (payload.question || "").trim();
    if (!question || question.length > 2000) throw new Error("AskWorkItem requires a question of 2000 characters or fewer.");
    const now = new Date().toISOString();
    current.run_events = [...current.run_events, { type: "task_question_submitted", timestamp: now, data: { work_item_id: item.id, question, authority: "typed-action-bridge" } }];
    current.discussions = [...(current.discussions ?? []), { id: `discussion-${Date.now()}`, work_item_id: item.id, role: "user", content: question, timestamp: now, stage: item.summary?.stage.id || "planning", authority_boundary: "demo typed action projection" }];
    item.updated_at = now;
    return { status: "passed", action, projection: current, message: "问题已写入演示投影，等待 Agent 返回可审阅建议。" };
  }
  if (action === "ArchiveWorkItem") {
    item.workflow_status = "cancelled"; item.status = "cancelled"; item.settings.labels = [...item.settings.labels, "已归档"]; item.updated_at = new Date().toISOString();
    return { status: "passed", action, projection: current, message: "演示任务已软归档，原任务 ID 与恢复边界保留。" };
  }
  if (action === "PlanWorkItem") {
    item.planning = createFallbackWorkItemPlanning(item.id, item.title, item.agent_id, item.acceptance_criteria);
    item.planning.status = "planned"; item.settings.labels = [...new Set([...item.settings.labels, "已规划"])];
    return { status: "passed", action, projection: current, message: "已为演示任务生成任务总纲、方案和工作流。" };
  }
  if (action === "DecomposeWorkItem") {
    const plan = item.planning ?? createFallbackWorkItemPlanning(item.id, item.title, item.agent_id, item.acceptance_criteria);
    const children = plan.plan.milestones.slice(0, 4).map((milestone, index) => { const child: WorkItem = { id: `${item.id}-sub-${index + 1}`, kind: "child-work-item", title: milestone.title, status: index === 0 ? "ready" : "backlog", workflow_status: index === 0 ? "ready" : "backlog", agent_id: milestone.owner, assignee: { type: "agent", id: milestone.owner, role: "bounded-worker" }, trigger: { type: "leader-delegation", operation: "DecomposeWorkItem" }, parent_id: item.id, attempt_count: 0, acceptance_criteria: [milestone.checkpoint], merge_status: "pending", human_review_required: true, created_at: new Date().toISOString(), updated_at: new Date().toISOString(), settings: { priority: "medium", labels: ["工作流拆解"], due_at: null, human_review_required: true, updated_at: new Date().toISOString() } }; child.summary = createFallbackTaskSummary(child); child.planning = createFallbackWorkItemPlanning(child.id, child.title, child.agent_id, child.acceptance_criteria); return child; });
    current.work_items = [...current.work_items, ...children]; current.task_summaries = current.work_items.map((entry) => entry.summary as TaskSummary);
    return { status: "passed", action, projection: current, message: `已按工作流拆解为 ${children.length} 个关联子任务。` };
  }
  return { status: "passed", action, projection: current };
}

export async function loadWorkspace(options: { bypassCache?: boolean } = {}): Promise<LoadedWorkspace> {
  if (typeof window !== "undefined" && window.__CODEX_MULTICA_WORKSPACE__) {
    const snapshot = normalizeWorkspace(window.__CODEX_MULTICA_WORKSPACE__);
    activeWorkspaceDataSource = "injected";
    writeWorkspaceCache(snapshot, "injected");
    return { snapshot, source: "injected", cache: "miss" };
  }

  if (typeof window !== "undefined" && typeof window.electronBridge?.getAgentCollaborationWorkspace === "function") {
    try {
      const projection = await window.electronBridge.getAgentCollaborationWorkspace();
      if (projection && typeof projection === "object") {
        const snapshot = normalizeWorkspace(projection as unknown);
        activeWorkspaceDataSource = "bridge";
        writeWorkspaceCache(snapshot, "bridge");
        return { snapshot, source: "bridge", cache: "miss" };
      }
    } catch {
      // Fall through to the HTTP bridge or the demo fixture.
    }
  }

  // Serve a verified projection snapshot immediately. The app refreshes this
  // result in the background, so reopening does not wait for the bridge.
  if (!options.bypassCache) {
    const cached = readCachedWorkspace();
    if (cached) { activeWorkspaceDataSource = cached.source; return cached; }
  }

  try {
    const response = await fetch("/api/workspace", { headers: { Accept: "application/json" } });
    if (!response.ok) throw new Error(`workspace bridge returned ${response.status}`);
    const snapshot = normalizeWorkspace(await response.json());
    activeWorkspaceDataSource = "bridge";
    writeWorkspaceCache(snapshot, "bridge");
    return { snapshot, source: "bridge", cache: "miss" };
  } catch {
    // Continue to the persisted projection cache before falling back to demo data.
  }

  const snapshot = demoWorkspaceState ?? createDemoWorkspace();
  demoWorkspaceState = snapshot;
  activeWorkspaceDataSource = "demo";
  writeWorkspaceCache(snapshot, "demo");
  return { snapshot, source: "demo", cache: "miss" };
}
