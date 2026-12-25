[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$AutomationId = 'automation'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$resolver = Join-Path $root 'scripts\Resolve-LoopXHeartbeatRecoveryAction.ps1'

function Invoke-RecoveryFixture {
    param([hashtable]$Overrides = @{})

    $parameters = @{
        ManifestSessionId = 'fixture-session'
        DurableSessionId = 'fixture-session'
        Phase = 'idle'
        SavepointAccepted = $true
        PendingWriteCount = 0
        McpIndexState = 'healthy'
    }
    foreach ($key in $Overrides.Keys) {
        $parameters[$key] = $Overrides[$key]
    }
    return ((& $resolver @parameters | Out-String).Trim() | ConvertFrom-Json)
}

$stable = Invoke-RecoveryFixture
if (-not $stable.state_inheritance_allowed -or $stable.resume_required) {
    throw 'Accepted idle zero-pending state was not inherited.'
}
if ($stable.mcp_refresh_required -or -not $stable.baseline_quota_allowed) {
    throw 'Stable state incorrectly requested MCP refresh or blocked the baseline quota call.'
}

$firstUnchanged = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 1
}
if ($firstUnchanged.no_progress_action -ne 'record_once_no_spend' -or $firstUnchanged.slot_spend_allowed) {
    throw 'The first unchanged eligible attempt did not stop without slot spend.'
}

$secondUnchanged = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
}
if ($secondUnchanged.no_progress_action -ne 'diagnose_and_repair') {
    throw 'Two unchanged eligible attempts did not trigger causal diagnosis and repair.'
}
if (-not $secondUnchanged.no_progress_repair_required -or $secondUnchanged.no_progress_exit_allowed) {
    throw 'Two unchanged eligible attempts did not forbid an unchanged no-progress exit.'
}
if ($secondUnchanged.same_fingerprint_noop_allowed) {
    throw 'Two unchanged eligible attempts still allow the same fingerprint to exit as a no-op.'
}
if ($secondUnchanged.frontier_repair_contract.material_transition -ne 'close_or_reclassify_the_repeated_todo_and_claim_or_materialize_a_distinct_executable_successor') {
    throw 'No-progress recovery does not require a distinct executable successor transition.'
}
if ($secondUnchanged.quota_reentry_allowed -or $secondUnchanged.slot_spend_allowed) {
    throw 'Unchanged state incorrectly allowed quota reentry or slot spend.'
}

$unclassifiedTransition = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    VerifiedMaterialTransition = $true
}
if ($unclassifiedTransition.no_progress_exit_allowed) {
    throw 'An unclassified material-transition flag released the repeated no-progress exit gate.'
}

$retryWithoutWake = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    NoProgressDisposition = 'retry_after_backoff'
    RetryableFailureClassified = $true
}
if ($retryWithoutWake.no_progress_exit_allowed) {
    throw 'A retry disposition without persisted backoff and writeback released the no-progress gate.'
}

$scheduledRetry = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    NoProgressDisposition = 'retry_after_backoff'
    RetryableFailureClassified = $true
    ReentryConditionPersisted = $true
    DispositionWritebackVerified = $true
}
if ($scheduledRetry.no_progress_action -ne 'retry_scheduled' -or -not $scheduledRetry.no_progress_exit_allowed) {
    throw 'A classified retry with persisted backoff did not release the bounded attempt.'
}
if (-not $scheduledRetry.same_fingerprint_reentry_allowed -or $scheduledRetry.quota_reentry_allowed) {
    throw 'A scheduled retry must permit later same-fingerprint reentry without immediate quota reentry.'
}

$repairedTransition = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    NoProgressDisposition = 'advance_to_successor'
    VerifiedMaterialTransition = $true
    DistinctExecutableSuccessorClaimed = $true
    DispositionWritebackVerified = $true
}
if ($repairedTransition.no_progress_action -ne 'repair_verified_rematch' -or -not $repairedTransition.no_progress_exit_allowed) {
    throw 'A verified distinct-successor repair did not release the no-progress exit gate.'
}
if (-not $repairedTransition.quota_reentry_allowed -or $repairedTransition.slot_spend_allowed) {
    throw 'A verified frontier repair must permit one rematch quota call without spending a slot yet.'
}

$deferred = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    NoProgressDisposition = 'defer_until_event'
    ReentryConditionPersisted = $true
    DispositionWritebackVerified = $true
}
if ($deferred.no_progress_action -ne 'deferred_until_event' -or -not $deferred.no_progress_exit_allowed) {
    throw 'A verified deferred wake condition did not release the bounded attempt.'
}
if ($deferred.quota_reentry_allowed -or $deferred.slot_spend_allowed) {
    throw 'A deferred wait incorrectly allowed quota reentry or slot spend.'
}

$deferredStall = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    ConsecutiveDeferredWakeUnchangedAttempts = 3
    NoProgressDisposition = 'defer_until_event'
    ReentryConditionPersisted = $true
    DispositionWritebackVerified = $true
}
if ($deferredStall.no_progress_action -ne 'autonomous_cycle_recovery_required') {
    throw 'A deferred wake that remained unchanged through the recovery threshold did not require autonomous cycle recovery.'
}
if (-not $deferredStall.autonomous_cycle_recovery_required -or -not $deferredStall.no_progress_repair_required -or $deferredStall.no_progress_exit_allowed) {
    throw 'A stalled deferred wake incorrectly remained a terminal no-progress wait.'
}
if ($deferredStall.quota_reentry_allowed -or $deferredStall.slot_spend_allowed) {
    throw 'A stalled deferred wake incorrectly allowed quota reentry or slot spend before a material successor.'
}

$autonomousRecovery = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    ConsecutiveDeferredWakeUnchangedAttempts = 3
    NoProgressDisposition = 'advance_to_successor'
    VerifiedMaterialTransition = $true
    DistinctExecutableSuccessorClaimed = $true
    DispositionWritebackVerified = $true
}
if ($autonomousRecovery.no_progress_action -ne 'repair_verified_rematch' -or -not $autonomousRecovery.no_progress_exit_allowed -or -not $autonomousRecovery.quota_reentry_allowed) {
    throw 'A validated autonomous successor did not release exactly one quota rematch.'
}

$typedBlocker = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    ConsecutiveEligibleUnchangedAttempts = 2
    NoProgressDisposition = 'typed_blocker'
    TypedBlockerPersisted = $true
    ReentryConditionPersisted = $true
    DispositionWritebackVerified = $true
}
if ($typedBlocker.no_progress_action -ne 'typed_blocker_persisted' -or -not $typedBlocker.no_progress_exit_allowed) {
    throw 'A persisted typed blocker did not release the current bounded attempt.'
}
if ($typedBlocker.quota_reentry_allowed -or $typedBlocker.slot_spend_allowed) {
    throw 'A typed blocker incorrectly allowed quota reentry or slot spend.'
}

$transition = Invoke-RecoveryFixture -Overrides @{
    BaselineQuotaAlreadyRun = $true
    VerifiedMaterialTransition = $true
    MaterialProgressValidated = $true
    StoreMemoryAccepted = $true
    LoopXStateRefreshed = $true
    VisionPreflightPassed = $true
}
if (-not $transition.quota_reentry_allowed -or -not $transition.slot_spend_allowed) {
    throw 'A fully validated material transition did not allow one quota reentry and slot spend.'
}

$restart = Invoke-RecoveryFixture -Overrides @{ HostBoundaryChanged = $true }
if (-not $restart.resume_required -or $restart.state_inheritance_allowed) {
    throw 'A changed host boundary did not require Resume.'
}

$staleIndex = Invoke-RecoveryFixture -Overrides @{
    SourceStructureNeeded = $true
    McpIndexState = 'stale'
}
if (-not $staleIndex.mcp_refresh_required) {
    throw 'Source work with a stale F-codex index did not request refresh.'
}

$automationPath = Join-Path $env:USERPROFILE ('.codex\automations\{0}\automation.toml' -f $AutomationId)
if (-not (Test-Path -LiteralPath $automationPath -PathType Leaf)) {
    throw "Automation definition not found: $automationPath"
}
$automation = Get-Content -LiteralPath $automationPath -Raw -Encoding UTF8
foreach ($line in @('status = "ACTIVE"', 'rrule = "FREQ=MINUTELY;INTERVAL=3"')) {
    if ($automation.IndexOf($line, [StringComparison]::Ordinal) -lt 0) {
        throw "Automation liveness contract is missing: $line"
    }
}
$promptLine = @($automation -split "`r?`n" | Where-Object { $_ -like 'prompt = *' })
if ($promptLine.Count -ne 1) {
    throw "Expected one automation prompt field; found $($promptLine.Count)."
}
$prompt = $promptLine[0].Substring('prompt = '.Length) | ConvertFrom-Json
foreach ($fragment in @(
        'Do not Resume by default.',
        'Resolve-LoopXHeartbeatRecoveryAction.ps1',
        'at most one baseline quota call per heartbeat',
        'StoreMemory exactly once',
        'Do not start or refresh F-codex by default.',
        'no_progress_exit_allowed=false',
        'distinct executable successor',
        'retry_after_backoff',
        'defer_until_event'
    )) {
    if ($prompt.IndexOf($fragment, [StringComparison]::Ordinal) -lt 0) {
        throw "Automation resource-economy contract is missing: $fragment"
    }
}

[pscustomobject]@{
    status = 'passed'
    state_inheritance_without_resume = $true
    first_unchanged_action = $firstUnchanged.no_progress_action
    second_unchanged_action = $secondUnchanged.no_progress_action
    unchanged_exit_forbidden = -not $secondUnchanged.no_progress_exit_allowed
    classified_retry_requires_backoff = $true
    deferred_wait_requires_wake_condition = $true
    repaired_frontier_reentry_allowed = [bool]$repairedTransition.quota_reentry_allowed
    typed_blocker_exit_allowed = [bool]$typedBlocker.no_progress_exit_allowed
    quota_reentry_requires_material_transition = $true
    mcp_refresh_is_conditional = $true
    automation_active = $true
    automation_rrule_preserved = $true
} | ConvertTo-Json -Depth 6
