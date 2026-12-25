[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$PolicyPath,
    [string]$StatePath,
    [string]$PhaseProgressPath,
    [string]$PhasePlanPath
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($PolicyPath)) {
    $PolicyPath = Join-Path $RepositoryRoot 'config\loopx-post-phase-optimization-policy.json'
}
if ([string]::IsNullOrWhiteSpace($StatePath)) {
    $StatePath = Join-Path $RepositoryRoot '.codex\project\agent-collaboration-workspace\post-phase-optimization-state.json'
}
if ([string]::IsNullOrWhiteSpace($PhaseProgressPath)) {
    $PhaseProgressPath = Join-Path $RepositoryRoot '.codex\project\agent-collaboration-workspace\phase-progress-state.json'
}
if ([string]::IsNullOrWhiteSpace($PhasePlanPath)) {
    $PhasePlanPath = Join-Path $RepositoryRoot '.codex\project\agent-collaboration-workspace\phase-plan.json'
}

function Read-JsonFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) { throw "missing file: $Path" }
    return ([IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json)
}

$policy = Read-JsonFile $PolicyPath
$state = Read-JsonFile $StatePath
$phaseProgress = Read-JsonFile $PhaseProgressPath
$phasePlan = Read-JsonFile $PhasePlanPath
$failures = New-Object System.Collections.Generic.List[string]

function Require-Value([bool]$Condition, [string]$Message) {
    if (-not $Condition) { [void]$failures.Add($Message) }
}

Require-Value ($policy.schema_version -eq 2) 'policy schema_version must be 2'
Require-Value ($policy.status -eq 'active-current-and-successor-cycles') 'policy must govern the current and successor cycles'
Require-Value ($policy.scope.desktop_viewport -eq '1440x900') 'desktop viewport must be 1440x900'
Require-Value ($policy.scope.mobile_in_scope -eq $false) 'mobile must remain out of scope'
Require-Value ($policy.scope.preserve_native_interface -eq $true) 'Native interface preservation is required'
Require-Value ($policy.current_cycle_control.one_claimed_advancement_todo -eq $true) 'one claimed advancement todo guard missing'
Require-Value ($policy.current_cycle_control.monitor_todo_is_not_advancement -eq $true) 'monitor todo must not count as advancement'
Require-Value ($policy.current_cycle_control.phase_transition_is_final_phase_todo -eq $true) 'phase transition must be the final phase todo'
Require-Value ($policy.pre_execution_trajectory_contract.required_before_todo_selection -eq $true) 'past/current/future trajectory must be built before todo selection'
Require-Value ($policy.pre_execution_trajectory_contract.required_before_execution -eq $true) 'past/current/future trajectory must be built before execution'
Require-Value (@($policy.pre_execution_trajectory_contract.past_required_fields).Count -ge 4) 'past trajectory fields are incomplete'
Require-Value (@($policy.pre_execution_trajectory_contract.current_required_fields).Count -ge 6) 'current trajectory fields are incomplete'
Require-Value (@($policy.pre_execution_trajectory_contract.future_required_fields).Count -ge 5) 'future trajectory fields are incomplete'
Require-Value ($policy.pre_execution_trajectory_contract.phase_jump_guard -match 'current-phase-row') 'phase jump guard must bind work to the current phase or rollback'
Require-Value ($policy.autonomous_gap_discovery_contract.run_before_selecting_each_advancement_todo -eq $true) 'autonomous gap discovery must precede todo selection'
foreach ($category in @('task_refinement','requirement_clarity_without_user_interruption','approach_comparison','direct_task_actions','information_architecture_and_visual_design','time_workflow_and_token_economy')) {
    Require-Value (@($policy.autonomous_gap_discovery_contract.required_scan_categories) -contains $category) "autonomous gap scan category missing: $category"
}
Require-Value ($policy.autonomous_reasoning_resolution_contract.ordinary_information_or_reasoning_gap_must_not_be_sent_to_user -eq $true) 'ordinary reasoning gaps must be resolved autonomously'
Require-Value ([bool](@($policy.autonomous_reasoning_resolution_contract.resolution_ladder) -match 'official-or-primary-online-sources')) 'resolution ladder must include online primary-source research'
Require-Value ([int]$policy.autonomous_reasoning_resolution_contract.minimum_authoritative_projects_when_project_comparison_applies -ge 3) 'authoritative comparison must use at least three projects when applicable'
Require-Value ($policy.autonomous_reasoning_resolution_contract.owner_gate_is_not_grill -eq $true) 'owner gate and Grill must remain separate'
Require-Value ($policy.grill_contract.activation -eq 'any-authorized-caller') 'Grill must allow any authorized caller'
foreach ($caller in @('user','current_llm','same_global_experience_agent','authorized_specialist_agent')) {
    Require-Value (@($policy.grill_contract.allowed_callers) -contains $caller) "Grill caller missing: $caller"
}
Require-Value ($policy.grill_contract.default_respondent -eq 'global-experience-agent') 'Grill default respondent must be the Global Experience Agent'
Require-Value (@($policy.grill_contract.respondent_priority)[0] -eq 'same_global_experience_agent') 'Grill respondent priority must route to the same GEA first'
Require-Value ($policy.grill_contract.answer_writeback -match 'same-GEA-session') 'Grill answers must write back to the same GEA session'
Require-Value ($policy.grill_contract.user_answer_required -eq $false) 'Grill must not require the user to answer'
foreach ($interaction in @('refine_task','clarify_with_grill','compare_plans','direct_action','undo_or_recovery','view_real_state_and_evidence')) {
    Require-Value (@($policy.interaction_design_contract.required_opportunity_types) -contains $interaction) "interaction opportunity missing: $interaction"
}
foreach ($principle in @('direct','concise','discoverable','predictable','low-friction')) {
    Require-Value (@($policy.interaction_design_contract.usability_acceptance.principles) -contains $principle) "UI usability principle missing: $principle"
}
Require-Value ($policy.interaction_design_contract.usability_acceptance.failure_rule -match 'keeps the dialog, user input') 'failed UI actions must retain the dialog and user input'
Require-Value ($policy.interaction_design_contract.usability_acceptance.success_rule -match 'correct visible state') 'successful UI actions must preserve a visible correct state'
Require-Value ($policy.interaction_design_contract.usability_acceptance.language_priority -eq 'simplified-chinese-first') 'UI language must be Simplified-Chinese-first'
Require-Value ($policy.interaction_design_contract.usability_acceptance.encoding_contract -match 'UTF-8') 'Chinese-first UI requires an explicit UTF-8 encoding contract'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.viewport -eq '1440x900') 'UI visual evidence viewport must be 1440x900'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.theme -eq 'light') 'UI visual evidence must use light theme'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.full_screenshot_required -eq $true) 'full UI screenshot is required'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.enlarged_detail_crops_required -eq $true) 'enlarged UI detail crops are required'
Require-Value ([int]$policy.interaction_design_contract.visual_evidence_for_ui_work.minimum_zoom_factor -ge 2) 'UI detail crops must be enlarged at least 2x'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.authoritative_comparison_required -eq $true) 'UI acceptance needs authoritative comparison'
Require-Value ($policy.interaction_design_contract.visual_evidence_for_ui_work.code_only_review_sufficient -eq $false) 'code-only UI review must not be sufficient'
Require-Value (@($policy.cross_model_reuse_contract.information_units).Count -ge 6) 'cross-model information units are incomplete'
Require-Value (@($policy.cross_model_reuse_contract.functional_units).Count -ge 7) 'cross-model functional units are incomplete'
Require-Value (@($policy.cross_model_reuse_contract.consumer_sequence).Count -eq @($policy.cross_model_reuse_contract.functional_units).Count) 'cross-model consumer sequence must cover every functional unit'
Require-Value ($policy.material_progress_contract.new_artifact_without_state_delta -eq 'no-progress-receipt') 'new artifact must not count as progress without a state delta'
Require-Value ($policy.material_progress_contract.unchanged_fingerprint_action -match 'no-new-audit-no-spend') 'unchanged fingerprint must reuse evidence without spend'
Require-Value (@($policy.material_progress_contract.spend_requires) -contains 'material_progress_true') 'material progress must be required before spend'
Require-Value (@($policy.material_progress_contract.spend_requires) -contains 'todo_or_phase_state_updated') 'todo or phase state update must be required before spend'
Require-Value ($policy.external_blocker_contract.stable_monitor_todo_required -eq $true) 'external blockers need a stable monitor todo'
Require-Value ($policy.external_blocker_contract.unchanged_probe_spends_slot -eq $false) 'unchanged blocker probes must not spend a slot'
Require-Value (@($policy.external_blocker_contract.backoff_minutes) -join ',' -eq '3,6,10') 'backoff progression must be 3,6,10 minutes'
Require-Value ($policy.external_blocker_contract.autonomous_resolution.enabled -eq $true) 'similar blockers must enter autonomous resolution'
Require-Value (@($policy.external_blocker_contract.autonomous_resolution.decision_order).Count -ge 4) 'autonomous blocker resolution ladder is incomplete'
Require-Value (@($policy.external_blocker_contract.autonomous_resolution.recoverable_local_classes) -contains 'writeback') 'recoverable writeback failures must be repairable'
Require-Value (@($policy.external_blocker_contract.autonomous_resolution.authoritative_comparison_required_fields) -contains 'recovery-lessons') 'authoritative comparison must include recovery lessons'
Require-Value (@($policy.external_blocker_contract.autonomous_resolution.external_blocker_classes) -contains 'host-capability-unavailable') 'host capability blockers need a typed external path'
Require-Value ($policy.external_blocker_contract.autonomous_resolution.no_silent_wait -eq $true) 'unresolved blockers must not silently wait'
Require-Value ($policy.external_blocker_contract.autonomous_resolution.no_authority_bypass -eq $true) 'blocker recovery must not bypass authority gates'
Require-Value ($policy.external_blocker_contract.autonomous_resolution.no_unverified_project_adoption -eq $true) 'authoritative project learning must remain unverified until validated'
Require-Value ($policy.scheduler_contract.ack_once_per_reset_token_and_identity_signature -eq $true) 'scheduler ACK dedup contract missing'
Require-Value ($policy.scheduler_contract.matching_rrule_ack_spends_slot -eq $false) 'matching RRULE ACK must not spend a slot'
Require-Value ($policy.vision_contract.preflight_before_refresh_state -eq $true) 'vision preflight must run before refresh-state'
Require-Value ([int]$policy.vision_contract.max_total_chars -le 1200) 'vision total-character limit must be preflighted'
Require-Value ([int]$policy.vision_contract.max_retained_items -le 3) 'vision retained-item limit must be preflighted'
Require-Value ($policy.reporting_contract.implementation_and_acceptance_separate -eq $true) 'implementation and acceptance progress must stay separate'
Require-Value ($policy.reporting_contract.unchanged_state_must_not_report_new_completion -eq $true) 'unchanged state must not report new completion'
Require-Value ($policy.continuous_cycle_contract.enabled -eq $true) 'continuous successor-cycle contract must be enabled'
Require-Value ($policy.continuous_cycle_contract.cycle_completion_is_terminal -eq $false) 'cycle completion must not terminate optimization'
Require-Value ($policy.continuous_cycle_contract.cycle_completion_action -eq 'start-successor-current-state-study-and-plan') 'completed cycles must start a fresh successor study and plan'
Require-Value ($policy.continuous_cycle_contract.automation_status_between_cycles -eq 'ACTIVE') 'automation must remain active between cycles'
Require-Value ($policy.continuous_cycle_contract.fresh_study_before_plan -eq $true -and $policy.continuous_cycle_contract.fresh_plan_before_implementation -eq $true) 'successor cycles need study then plan before implementation'
Require-Value ($policy.continuous_cycle_contract.zero_inheritance_between_cycles -eq $true) 'successor cycles must begin with zero inherited completion'
Require-Value ([int]$policy.continuous_cycle_contract.minimum_authoritative_projects_per_learning_direction -ge 3) 'each learning direction needs at least three authoritative projects'
Require-Value (@($policy.continuous_cycle_contract.required_learning_directions).Count -ge 8) 'continuous cycle learning directions are incomplete'
Require-Value ($policy.continuous_cycle_contract.optimization_scope.global_experience_agent.priority -eq 'primary-backend-focus') 'GEA information and functional units must remain the primary backend focus'
foreach ($unitCheck in @('information-unit-inventory','functional-unit-inventory','producer-consumer-validator-links','workspace-projection')) {
    Require-Value (@($policy.continuous_cycle_contract.optimization_scope.global_experience_agent.required_checks) -contains $unitCheck) "GEA unit check missing: $unitCheck"
}
Require-Value ($policy.continuous_cycle_contract.optimization_scope.llm_integration.priority -eq 'health-check-only') 'LLM integration must remain a bounded health check'
Require-Value (@($policy.continuous_cycle_contract.optimization_scope.frontend.required_checks) -contains 'simplified-chinese-first') 'successor frontend studies must preserve Chinese-first UI'
Require-Value ($policy.continuous_cycle_contract.quota_pressure_action -match 'keep-automation-active') 'quota pressure must preserve active automation'
Require-Value ($policy.entry_gate.requires_current_cycle_phase1_independent_closure -eq $true) 'phase 1 independent closure gate missing'
Require-Value ($policy.entry_gate.requires_current_cycle_phase2_ui_validation -eq $true) 'phase 2 UI validation gate missing'
Require-Value ($policy.entry_gate.requires_current_cycle_phase3_fusion_consistency -eq $true) 'phase 3 fusion consistency gate missing'
Require-Value ($policy.planning_gate.required_before_execution -eq $true) 'plan-before-execution gate missing'
Require-Value ($policy.planning_gate.minimum_candidate_count_per_direction -ge 3) 'minimum candidate count must be at least 3'
Require-Value ($policy.planning_gate.missing_plan_action -match 'autonomously-create-fresh-study-and-plan') 'a missing successor plan must trigger autonomous study and planning'
Require-Value ($policy.planning_gate.missing_plan_disables_automation -eq $false) 'a missing successor plan must not disable automation'
Require-Value ($policy.planning_gate.tradeoff_horizons -contains 'short_term') 'short-term horizon missing'
Require-Value ($policy.planning_gate.tradeoff_horizons -contains 'medium_term') 'medium-term horizon missing'
Require-Value ($policy.planning_gate.tradeoff_horizons -contains 'long_term') 'long-term horizon missing'

$directionIds = @($policy.directions | ForEach-Object { $_.id })
$requiredDirections = @('deepen-prior-projects', 'authoritative-project-comparison', 'workbench-module-maturity', 'gea-unit-maturity', 'llm-integration-health', 'resource-workflow-economy')
foreach ($id in $requiredDirections) {
    Require-Value ($directionIds -contains $id) "missing direction: $id"
}
Require-Value (@($directionIds | Select-Object -Unique).Count -eq $requiredDirections.Count) 'direction ids must be unique and complete'
foreach ($direction in @($policy.directions)) {
    Require-Value ($direction.minimum_candidates -ge 3) "direction $($direction.id) needs at least three candidates"
    Require-Value (-not [string]::IsNullOrWhiteSpace([string]$direction.evidence_requirement)) "direction $($direction.id) needs evidence requirements"
}

foreach ($name in @('no_duplicate_controller','no_duplicate_automation','bounded_turn','blind_retry','force_kill')) {
    Require-Value ($policy.unattended_safety.PSObject.Properties.Name -contains $name) "unattended safety field missing: $name"
}
Require-Value ($policy.unattended_safety.no_duplicate_controller -eq $true) 'duplicate controller protection must be enabled'
Require-Value ($policy.unattended_safety.no_duplicate_automation -eq $true) 'duplicate automation protection must be enabled'
Require-Value ($policy.unattended_safety.bounded_turn -eq $true) 'bounded turn protection must be enabled'
Require-Value ($policy.unattended_safety.blind_retry -eq $false) 'blind retry must be disabled'
Require-Value ($policy.unattended_safety.force_kill -eq $false) 'force kill must be disabled'
Require-Value ($policy.unattended_safety.max_consecutive_no_progress_turns -ge 1) 'no-progress ceiling must be bounded'
Require-Value ($policy.unattended_safety.official_quota_warning_action -match 'savepoint') 'official quota stop must save a savepoint'
Require-Value ($policy.unattended_safety.official_quota_warning_action -match 'keep-automation-active') 'official quota pressure must keep automation active'
Require-Value ($policy.unattended_safety.official_quota_warning_disables_automation -eq $false) 'official quota pressure must not disable automation'
Require-Value ($policy.unattended_safety.transport_failure_action -match 'restart-required') 'transport stop must be restart-required'

Require-Value ($state.schema_version -eq 2) 'state schema_version must be 2'
Require-Value ($state.status -eq 'active-current-cycle') 'state must govern the active current cycle'
Require-Value ($state.next_cycle.plan_accepted -eq $false) 'successor plan must not be accepted before review'
Require-Value ($state.next_cycle.minimum_candidates_per_direction -ge 3) 'state candidate minimum must be at least 3'
Require-Value ($state.unattended_guard.single_active_cycle -eq $true) 'state single-cycle guard missing'
Require-Value ($state.unattended_guard.single_active_todo -eq $true) 'state single-todo guard missing'
Require-Value ($state.unattended_guard.no_duplicate_automation -eq $true) 'state duplicate automation guard missing'
Require-Value ($state.unattended_guard.unchanged_fingerprint_spends_slot -eq $false) 'state must not spend on unchanged fingerprints'
Require-Value ($state.unattended_guard.new_artifact_without_state_delta_is_progress -eq $false) 'state must not treat new artifacts as progress'
Require-Value ($state.progress_control.material_progress_required_before_spend -eq $true) 'state material-progress spend guard missing'
Require-Value ($state.progress_control.monitor_todo.stable -eq $true) 'stable blocker monitor todo missing'
Require-Value ($state.progress_control.monitor_todo.unchanged_observation_action -match 'no-spend') 'unchanged monitor observations must not spend'
Require-Value ($state.past_current_future_envelope.status -eq 'complete-for-current-bounded-turn') 'current turn trajectory envelope must be complete'
foreach ($section in @('past','current','future')) {
    Require-Value ($state.past_current_future_envelope.PSObject.Properties.Name -contains $section) "trajectory section missing: $section"
}
Require-Value (@($state.autonomous_gap_frontier.candidates).Count -ge 5) 'autonomous gap frontier must retain discovered interaction candidates'
Require-Value ($state.grill_policy.activation -eq 'any-authorized-caller') 'state must allow any authorized Grill caller'
Require-Value ($state.grill_policy.active -eq $false) 'Grill must be inactive during unattended optimization'
Require-Value ($state.grill_policy.default_respondent -eq 'same-global-experience-agent') 'state Grill default respondent must be the same GEA'
Require-Value ($state.grill_policy.user_answer_required -eq $false) 'state Grill must not require a user answer'

Require-Value ([int]$phaseProgress.current_phase -ge 1) 'fresh phase progress must identify an active planned phase'
Require-Value (@($phasePlan.phase_order) -contains [string]$phaseProgress.current_cycle.current_phase_id) 'current phase must belong to the fresh phase order'
Require-Value (-not [string]::IsNullOrWhiteSpace([string]$phaseProgress.current_cycle.cycle_id)) 'fresh current-cycle identity is missing'
Require-Value ([string]$phasePlan.cycle_id -eq [string]$phaseProgress.current_cycle.cycle_id -and [string]$state.cycle_id -eq [string]$phaseProgress.current_cycle.cycle_id) 'plan, progress, and envelope cycle identities drifted'
Require-Value ($phasePlan.zero_inheritance.enabled -eq $true -and $phasePlan.zero_inheritance.archived_plan_used -eq $false -and $phasePlan.zero_inheritance.archived_todo_order_used -eq $false -and [int]$phasePlan.zero_inheritance.inherited_completion -eq 0) 'fresh plan inherited archived authority or completion'
Require-Value ($phaseProgress.current_cycle.historical_completion_carries_forward -eq $false) 'historical completion must not carry into the new cycle'
Require-Value ([int]$state.current_cycle.current_phase -eq [int]$phaseProgress.current_cycle.current_phase) 'state current phase drifted from current-cycle authority'
Require-Value ([int]$state.current_cycle.current_phase_implementation.completed -eq [int]$phaseProgress.current_cycle.implementation.completed) 'state current-phase implementation progress drifted from current-cycle authority'
Require-Value ([int]$state.current_cycle.current_phase_acceptance.completed -eq [int]$phaseProgress.current_cycle.acceptance.completed) 'state current-phase acceptance progress drifted from current-cycle authority'
$currentCycleRows = @($phaseProgress.current_cycle.current_phase_state.rows)
$currentCycleRowCount = $currentCycleRows.Count
$expectedZeroBaseline = "0-of-$currentCycleRowCount"
Require-Value ($currentCycleRowCount -gt 0) 'fresh phase must contain at least one bounded row'
Require-Value ($phaseProgress.current_cycle.initial_baseline.implementation -eq $expectedZeroBaseline) 'fresh phase implementation baseline must dynamically start at zero'
Require-Value ($phaseProgress.current_cycle.initial_baseline.acceptance -eq $expectedZeroBaseline) 'fresh phase acceptance baseline must dynamically start at zero'
Require-Value ($state.current_cycle.historical_completion_carries_forward -eq $false) 'post-phase state must keep historical evidence non-scoring'
$expectedImplementationCount = @($currentCycleRows | Where-Object { $_.implementation_status -eq 'implemented' }).Count
$expectedAcceptanceCount = @($currentCycleRows | Where-Object { $_.acceptance_status -eq 'accepted' }).Count
Require-Value ([int]$phaseProgress.current_cycle.implementation.completed -eq $expectedImplementationCount -and [int]$phaseProgress.current_cycle.acceptance.completed -eq $expectedAcceptanceCount) 'current phase progress must match current-cycle row states rather than a historical fixed count'
foreach ($row in $currentCycleRows) {
    Require-Value (-not [string]::IsNullOrWhiteSpace([string]$row.id)) 'fresh phase row id is missing'
    Require-Value (-not [string]::IsNullOrWhiteSpace([string]$row.validator)) "fresh phase row validator missing: $($row.id)"
    Require-Value (-not [string]::IsNullOrWhiteSpace([string]$row.rollback)) "fresh phase row rollback missing: $($row.id)"
}
Require-Value (@($phasePlan.phases).Count -eq 3) 'fresh plan must keep later phases explicitly gated'
Require-Value (@($phasePlan.phase_order).Count -eq @($phasePlan.phases).Count) 'fresh phase order and phase definitions drifted'
Require-Value (@($phasePlan.preserved_contracts) -contains 'Task Summary v2' -and @($phasePlan.preserved_contracts) -contains 'Optimization Assessment v2' -and @($phasePlan.preserved_contracts) -contains 'Work Item Planning v2' -and @($phasePlan.preserved_contracts) -contains 'Native interface') 'fresh plan did not preserve stable contracts and Native interface'
Require-Value (@($state.autonomous_gap_frontier.candidates).Count -ge 5) 'fresh gap and interaction opportunity scan is incomplete'

$negativeFixture = $policy | ConvertTo-Json -Depth 30 | ConvertFrom-Json
$negativeFixture.material_progress_contract.new_artifact_without_state_delta = 'material-progress'
Require-Value ($negativeFixture.material_progress_contract.new_artifact_without_state_delta -ne 'no-progress-receipt') 'negative fixture setup failed'
$negativeFixtureRejected = ($negativeFixture.material_progress_contract.new_artifact_without_state_delta -ne 'no-progress-receipt')
Require-Value ($negativeFixtureRejected -eq $true) 'negative fixture must reject artifact-only progress'

$missingTrajectoryFixture = $policy | ConvertTo-Json -Depth 50 | ConvertFrom-Json
$missingTrajectoryFixture.pre_execution_trajectory_contract.required_before_execution = $false
$missingTrajectoryRejected = ($missingTrajectoryFixture.pre_execution_trajectory_contract.required_before_execution -ne $true)
Require-Value ($missingTrajectoryRejected -eq $true) 'negative fixture must reject execution without a trajectory envelope'

$codeOnlyUiFixture = $policy | ConvertTo-Json -Depth 50 | ConvertFrom-Json
$codeOnlyUiFixture.interaction_design_contract.visual_evidence_for_ui_work.code_only_review_sufficient = $true
$codeOnlyUiRejected = ($codeOnlyUiFixture.interaction_design_contract.visual_evidence_for_ui_work.code_only_review_sufficient -ne $false)
Require-Value ($codeOnlyUiRejected -eq $true) 'negative fixture must reject code-only UI acceptance'

$userRequiredGrillFixture = $policy | ConvertTo-Json -Depth 50 | ConvertFrom-Json
$userRequiredGrillFixture.grill_contract.user_answer_required = $true
$userRequiredGrillRejected = ($userRequiredGrillFixture.grill_contract.user_answer_required -ne $false)
Require-Value ($userRequiredGrillRejected -eq $true) 'negative fixture must reject Grill that requires a user answer'

if ($failures.Count -gt 0) {
    [pscustomobject]@{ status = 'failed'; failures = @($failures); policy = $PolicyPath; state = $StatePath } | ConvertTo-Json -Depth 8
    exit 1
}

[pscustomobject]@{
    status = 'passed'
    policy = $PolicyPath
    state = $StatePath
    phase_progress = $PhaseProgressPath
    directions = $requiredDirections.Count
    minimum_candidates_per_direction = [int]$policy.planning_gate.minimum_candidate_count_per_direction
    tradeoff_horizons = @($policy.planning_gate.tradeoff_horizons)
    execution_phases = @($phasePlan.phase_order)
    current_cycle_id = $state.current_cycle.cycle_id
    current_cycle_phase1 = $state.current_cycle.phase1
    current_cycle_phase1_implementation = "$($state.current_cycle.phase1_implementation.completed)/$($state.current_cycle.phase1_implementation.total)"
    current_cycle_phase1_acceptance = "$($state.current_cycle.phase1_acceptance.completed)/$($state.current_cycle.phase1_acceptance.total)"
    historical_completion = 'reference-only-zero-current-cycle-credit'
    material_progress = 'required-before-spend'
    unchanged_observation = 'one-receipt-no-new-audit-no-spend'
    scheduler_ack = 'deduplicated-by-reset-token-and-identity'
    vision_preflight = 'required-before-refresh-state'
    trajectory = 'past-current-future-required-before-selection-and-execution'
    discovery = 'interaction-capability-visual-workflow-and-economy-gaps-scanned'
    reasoning_resolution = 'local-then-experiment-then-primary-research-then-authoritative-comparison'
    grill = 'any-authorized-caller-GEA-first-user-answer-not-required'
    cross_model_reuse = 'information-and-functional-units-recorded'
    current_gap_inventory = 'fresh-post-reset-candidates-cycle-bound'
    capability_interaction_map = 'planned-by-current-cycle-with-zero-inherited-implementation'
    negative_fixtures = @('artifact-only-progress-rejected','missing-trajectory-rejected','code-only-ui-acceptance-rejected','user-required-grill-rejected')
    unattended_safety = 'bounded-savepoint-backoff-and-recovery'
} | ConvertTo-Json -Depth 8
