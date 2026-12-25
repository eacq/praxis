[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidateSet('unknown', 'available', 'exhausted', 'temporarily_unavailable')]
    [string]$Signal = '',
    [string]$Reason = '',
    [datetime]$ReentryAt = [datetime]::MinValue,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$contractPath = Join-Path $root 'config\provider-quota-continuity-contract.json'
$statePath = Join-Path $root '.codex\project\agent-collaboration-workspace\runtime\provider-quota-state.json'
$utf8NoBom = [Text.UTF8Encoding]::new($false)

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return ([IO.File]::ReadAllText($Path, $utf8NoBom) | ConvertFrom-Json)
}

$contract = Read-Json $contractPath
$existing = Read-Json $statePath
$state = if ($Signal) { $Signal } elseif ($existing) { [string]$existing.provider_quota_state } else { 'unknown' }
$reasonText = if ($Reason) { $Reason } elseif ($existing) { [string]$existing.reason } else { '' }
$reentryText = if ($ReentryAt -ne [datetime]::MinValue) { $ReentryAt.ToUniversalTime().ToString('o') } elseif ($existing) { [string]$existing.reentry_condition.not_before } else { $null }
$now = [DateTime]::UtcNow
$blocked = $state -in @('exhausted', 'temporarily_unavailable')
$blockerType = if ($state -eq 'exhausted') { 'provider_quota_exhausted' } elseif ($state -eq 'temporarily_unavailable') { 'provider_quota_temporarily_unavailable' } else { $null }
$wakeEvent = 'provider_quota_state_changed_to_available'

$result = [ordered]@{
    schema_version = 'provider_quota_continuity_v1'
    provider_quota_state = $state
    observed = [bool]$Signal
    source = if ($Signal) { 'host_provider_signal' } elseif ($existing) { 'durable_runtime_state' } else { 'unobserved' }
    blocker = if ($blocked) { [ordered]@{ type = $blockerType; status = 'persisted'; reason = $reasonText } } else { $null }
    attempt_action = if ($blocked) { 'stop_current_attempt' } else { 'continue_only_after_normal_quota_gate' }
    automation_status_after_decision = 'ACTIVE'
    allow_immediate_retry = $false
    poll_allowed = $false
    loopx_slot_spend_allowed = $false
    reentry_condition = if ($blocked) {
        [ordered]@{
            mode = 'event'
            event = $wakeEvent
            not_before = $reentryText
            explicit_signal_required = $true
            poll_allowed = $false
            same_state_action = 'hold_current_attempt_without_polling'
        }
    } else { $null }
    state_path = $statePath
    contract_path = $contractPath
    evaluated_at = $now.ToString('o')
}

if ($Apply) {
    $parent = Split-Path -Parent $statePath
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    [IO.File]::WriteAllText($statePath, (($result | ConvertTo-Json -Depth 12) + [Environment]::NewLine), $utf8NoBom)
    $result['writeback'] = 'accepted'
} else {
    $result['writeback'] = 'preview'
}

$result | ConvertTo-Json -Depth 12
