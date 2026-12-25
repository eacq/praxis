[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [string]$ManifestSessionId,

    [Parameter(Mandatory = $true)]
    [string]$DurableSessionId,

    [Parameter(Mandatory = $true)]
    [string]$Phase,

    [Parameter(Mandatory = $true)]
    [bool]$SavepointAccepted,

    [Parameter(Mandatory = $true)]
    [ValidateRange(0, [int]::MaxValue)]
    [int]$PendingWriteCount,

    [switch]$HostBoundaryChanged,
    [switch]$InterruptedOperation,
    [switch]$StateConflict,
    [switch]$TransportRecoveryRequired,
    [switch]$SourceStructureNeeded,

    [ValidateSet('healthy', 'missing', 'stale', 'unhealthy', 'unknown')]
    [string]$McpIndexState = 'unknown',

    [switch]$MaterialWritebackPending,
    [switch]$BaselineQuotaAlreadyRun,
    [switch]$VerifiedMaterialTransition,
    [switch]$TypedBlockerPersisted,

    [ValidateSet('unclassified', 'retry_after_backoff', 'advance_to_successor', 'defer_until_event', 'typed_blocker')]
    [string]$NoProgressDisposition = 'unclassified',

    [switch]$RetryableFailureClassified,
    [switch]$DistinctExecutableSuccessorClaimed,
    [switch]$ReentryConditionPersisted,
    [switch]$DispositionWritebackVerified,

    [ValidateRange(0, [int]::MaxValue)]
    [int]$ConsecutiveEligibleUnchangedAttempts = 0,

    [ValidateRange(0, [int]::MaxValue)]
    [int]$ConsecutiveDeferredWakeUnchangedAttempts = 0,

    [ValidateRange(1, [int]::MaxValue)]
    [int]$DeferredStallRecoveryThreshold = 3,

    [switch]$MaterialProgressValidated,
    [switch]$StoreMemoryAccepted,
    [switch]$LoopXStateRefreshed,
    [switch]$VisionPreflightPassed
)

$ErrorActionPreference = 'Stop'

$sessionMatches = $ManifestSessionId -ceq $DurableSessionId
$recoveryReasons = [System.Collections.Generic.List[string]]::new()

if (-not $sessionMatches) { $recoveryReasons.Add('session_conflict') }
if ($Phase -cne 'idle') { $recoveryReasons.Add('phase_not_idle') }
if (-not $SavepointAccepted) { $recoveryReasons.Add('savepoint_unverified') }
if ($PendingWriteCount -gt 0) { $recoveryReasons.Add('pending_writes') }
if ($HostBoundaryChanged) { $recoveryReasons.Add('host_boundary_changed') }
if ($InterruptedOperation) { $recoveryReasons.Add('interrupted_operation') }
if ($StateConflict) { $recoveryReasons.Add('state_conflict') }
if ($TransportRecoveryRequired) { $recoveryReasons.Add('transport_recovery') }

$resumeRequired = $recoveryReasons.Count -gt 0
$stateInheritanceAllowed = -not $resumeRequired
$mcpRefreshRequired = $SourceStructureNeeded -and $McpIndexState -ne 'healthy'

$repeatedUnchanged = $ConsecutiveEligibleUnchangedAttempts -ge 2
$retryDispositionVerified = (
    $NoProgressDisposition -ceq 'retry_after_backoff' -and
    $RetryableFailureClassified -and
    $ReentryConditionPersisted -and
    $DispositionWritebackVerified
)
$successorDispositionVerified = (
    $NoProgressDisposition -ceq 'advance_to_successor' -and
    $VerifiedMaterialTransition -and
    $DistinctExecutableSuccessorClaimed -and
    $DispositionWritebackVerified
)
$deferDispositionVerified = (
    $NoProgressDisposition -ceq 'defer_until_event' -and
    $ReentryConditionPersisted -and
    $DispositionWritebackVerified
)
$typedBlockerDispositionVerified = (
    $NoProgressDisposition -ceq 'typed_blocker' -and
    $TypedBlockerPersisted -and
    $ReentryConditionPersisted -and
    $DispositionWritebackVerified
)
$frontierResolutionVerified = (
    $retryDispositionVerified -or
    $successorDispositionVerified -or
    $deferDispositionVerified -or
    $typedBlockerDispositionVerified
)
$deferredWakeStalled = (
    $NoProgressDisposition -ceq 'defer_until_event' -and
    $ConsecutiveDeferredWakeUnchangedAttempts -ge $DeferredStallRecoveryThreshold
)
$frontierRepairRequired = (
    ($repeatedUnchanged -and -not $frontierResolutionVerified) -or
    ($deferredWakeStalled -and -not $successorDispositionVerified)
)

$noProgressAction = if ($frontierRepairRequired) {
    if ($deferredWakeStalled) { 'autonomous_cycle_recovery_required' } else { 'diagnose_and_repair' }
}
elseif ($repeatedUnchanged -and $retryDispositionVerified) {
    'retry_scheduled'
}
elseif ($repeatedUnchanged -and $successorDispositionVerified) {
    'repair_verified_rematch'
}
elseif ($repeatedUnchanged -and $deferDispositionVerified) {
    'deferred_until_event'
}
elseif ($repeatedUnchanged -and $typedBlockerDispositionVerified) {
    'typed_blocker_persisted'
}
elseif ($ConsecutiveEligibleUnchangedAttempts -eq 1) {
    'record_once_no_spend'
}
else {
    'advance'
}

$quotaReentryAllowed = (
    $BaselineQuotaAlreadyRun -and
    $(if ($repeatedUnchanged) { $successorDispositionVerified } else { $VerifiedMaterialTransition })
)
$noProgressExitAllowed = -not $frontierRepairRequired
$frontierTransitionKind = if ($retryDispositionVerified) {
    'retry_after_backoff'
}
elseif ($successorDispositionVerified) {
    'distinct_executable_successor'
}
elseif ($deferDispositionVerified) {
    'defer_until_event'
}
elseif ($typedBlockerDispositionVerified) {
    'typed_blocker_writeback'
}
elseif ($frontierRepairRequired) {
    'required_before_exit'
}
else {
    'not_required'
}
$slotSpendAllowed = (
    $ConsecutiveEligibleUnchangedAttempts -eq 0 -and
    $VerifiedMaterialTransition -and
    $MaterialProgressValidated -and
    $StoreMemoryAccepted -and
    $LoopXStateRefreshed -and
    $VisionPreflightPassed
)

[pscustomobject]@{
    schema_version = 'loopx_heartbeat_recovery_action_v1'
    state_inheritance_allowed = [bool]$stateInheritanceAllowed
    resume_required = [bool]$resumeRequired
    resume_reasons = @($recoveryReasons)
    mcp_refresh_required = [bool]$mcpRefreshRequired
    store_memory_required = [bool]$MaterialWritebackPending
    baseline_quota_allowed = [bool](-not $BaselineQuotaAlreadyRun)
    quota_reentry_allowed = [bool]$quotaReentryAllowed
    no_progress_action = $noProgressAction
    autonomous_cycle_recovery_required = [bool]$deferredWakeStalled
    deferred_wake_unchanged_attempts = $ConsecutiveDeferredWakeUnchangedAttempts
    deferred_stall_recovery_threshold = $DeferredStallRecoveryThreshold
    no_progress_repair_required = [bool]$frontierRepairRequired
    no_progress_exit_allowed = [bool]$noProgressExitAllowed
    same_fingerprint_noop_allowed = [bool](-not $repeatedUnchanged)
    same_fingerprint_reentry_allowed = [bool]$retryDispositionVerified
    no_progress_disposition = $NoProgressDisposition
    no_progress_disposition_verified = [bool]$frontierResolutionVerified
    frontier_transition_kind = $frontierTransitionKind
    frontier_repair_contract = [ordered]@{
        required = [bool]$frontierRepairRequired
        unchanged_exit_forbidden = [bool]$frontierRepairRequired
        repair_target = 'automation_or_todo_selection_or_capability_projection_or_writeback'
        retry_transition = 'classify_a_retryable_failure_and_persist_backoff_or_wake_condition_before_same_todo_reentry'
        material_transition = 'close_or_reclassify_the_repeated_todo_and_claim_or_materialize_a_distinct_executable_successor'
        defer_transition = 'persist_a_material_wake_condition_and_release_the_execution_slot_until_that_event_changes_state'
        blocker_transition = 'persist_a_typed_external_blocker_with_reentry_condition'
        autonomous_recovery_transition = 'write_a_fresh_zero_inheritance_plan_then_claim_a_distinct_material_successor_and_validate_artifact_before_rematch'
        accepted_terminal_conditions = @(
            'retry_after_backoff_with_typed_failure_and_reentry_condition',
            'distinct_executable_successor_with_verified_writeback',
            'defer_until_event_with_persisted_wake_condition',
            'typed_blocker_with_persisted_reentry_condition'
        )
        automation_status_after_attempt = 'ACTIVE'
    }
    slot_spend_allowed = [bool]$slotSpendAllowed
} | ConvertTo-Json -Depth 6
