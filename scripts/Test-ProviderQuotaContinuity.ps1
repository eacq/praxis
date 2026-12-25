[CmdletBinding(PositionalBinding = $false)]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$resolver = Join-Path $root 'scripts\Resolve-ProviderQuotaContinuity.ps1'
$statePath = Join-Path $root '.codex\project\agent-collaboration-workspace\runtime\provider-quota-state.json'

function Invoke-Resolver {
    param([hashtable]$Arguments = @{})
    return ((& $resolver -RepositoryRoot $root @Arguments | Out-String).Trim() | ConvertFrom-Json)
}

$blocked = Invoke-Resolver -Arguments @{ Signal = 'exhausted'; Reason = 'provider usage limit reached'; Apply = $true }
if ($blocked.provider_quota_state -ne 'exhausted' -or $blocked.blocker.type -ne 'provider_quota_exhausted') { throw 'Exhausted provider signal was not typed.' }
if ($blocked.automation_status_after_decision -ne 'ACTIVE') { throw 'Provider blocker disabled the automation.' }
if ($blocked.allow_immediate_retry -or $blocked.poll_allowed -or $blocked.loopx_slot_spend_allowed) { throw 'Provider blocker allowed retry, polling, or LoopX slot spend.' }
if ($blocked.reentry_condition.mode -ne 'event' -or $blocked.reentry_condition.event -ne 'provider_quota_state_changed_to_available') { throw 'Provider blocker did not persist an event wake condition.' }
if (-not $blocked.reentry_condition.explicit_signal_required -or $blocked.reentry_condition.poll_allowed -or $blocked.reentry_condition.same_state_action -ne 'hold_current_attempt_without_polling') { throw 'Provider blocker did not enforce event-only wake without polling.' }

$held = Invoke-Resolver
if ($held.provider_quota_state -ne 'exhausted' -or $held.source -ne 'durable_runtime_state') { throw 'Durable provider blocker was not retained.' }
if ($held.allow_immediate_retry -or $held.poll_allowed -or $held.loopx_slot_spend_allowed) { throw 'Durable provider blocker permitted an unchanged retry.' }
if ($held.reentry_condition.mode -ne 'event' -or $held.reentry_condition.event -ne 'provider_quota_state_changed_to_available') { throw 'Durable provider blocker lost its event wake condition.' }

$restored = Invoke-Resolver -Arguments @{ Signal = 'available'; Reason = 'provider usage limit restored'; Apply = $true }
if ($restored.provider_quota_state -ne 'available' -or $restored.blocker) { throw 'Explicit provider recovery did not clear the blocker.' }
if ($restored.automation_status_after_decision -ne 'ACTIVE') { throw 'Provider recovery changed automation ownership.' }
if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { throw 'Provider quota state was not durably written.' }

[pscustomobject]@{
    status = 'passed'
    typed_blocker = $blocked.blocker.type
    durable_hold = $held.provider_quota_state
    explicit_reentry = $restored.provider_quota_state
    automation_status = $restored.automation_status_after_decision
    immediate_retry = $false
    polling = $false
    loopx_slot_spend = $false
} | ConvertTo-Json -Depth 8
