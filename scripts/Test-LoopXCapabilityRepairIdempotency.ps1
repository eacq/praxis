[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$fixtureRoot = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') `
    -ArchitectureRoot $root `
    -Kind work `
    -ChildPath ('loopx-capability-reuse-fixture-' + [Guid]::NewGuid().ToString('N')) `
    -Create
$runtimeRoot = Join-Path $fixtureRoot 'runtime'
$goalId = 'fixture-capability-reuse'
$agentId = 'fixture-agent'
$eventDirectory = Join-Path $runtimeRoot (Join-Path 'goals' $goalId)
New-Item -ItemType Directory -Path $eventDirectory -Force | Out-Null
$eventLogPath = Join-Path $eventDirectory 'rollout-event-log.jsonl'
$verifiedEvent = [ordered]@{
    schema_version = 'loopx_rollout_event_v0'
    event_id = 'fixture-verified-event'
    event_kind = 'capability_gap'
    goal_id = $goalId
    agent_id = $agentId
    todo_id = 'todo_fixture_verified'
    recorded_at = '2026-08-15T00:00:00Z'
    status = 'real_callsite_verified'
    details = [ordered]@{
        target_capabilities = 'benchmark_runner'
        evidence = 'fixture real callsite passed'
    }
}
$verifiedEvent | ConvertTo-Json -Compress -Depth 8 | Set-Content -LiteralPath $eventLogPath -Encoding UTF8
$beforeHash = (Get-FileHash -LiteralPath $eventLogPath -Algorithm SHA256).Hash

$resultRaw = (& (Join-Path $root 'scripts\Invoke-LoopX.ps1') `
    --registry (Join-Path $runtimeRoot 'registry.json') `
    --runtime-root $runtimeRoot `
    --format json `
    todo add `
    --goal-id $goalId `
    --role agent `
    --task-class advancement_task `
    --action-kind materialize_capability `
    --required-capability shell `
    --target-capability benchmark_runner `
    --claimed-by $agentId `
    --unblocks-todo-id todo_new_blocked `
    --text '[P1] Observe or materialize benchmark_runner for a new blocked todo.' | Out-String).Trim()
$result = $resultRaw | ConvertFrom-Json
$afterHash = (Get-FileHash -LiteralPath $eventLogPath -Algorithm SHA256).Hash

if (-not $result.ok) { throw 'Capability reuse result was not successful.' }
if (-not $result.already_exists -or $result.added -or $result.changed) {
    throw 'Verified capability reuse did not preserve already_exists idempotency.'
}
if (-not $result.reused_verified_capability) {
    throw 'Verified capability reuse marker is missing.'
}
if ($result.todo_id -ne 'todo_fixture_verified') {
    throw "Unexpected reused todo id: $($result.todo_id)"
}
if ($beforeHash -ne $afterHash) {
    throw 'Capability reuse mutated the event log.'
}

$negativeResult = & (Join-Path $root 'scripts\Resolve-LoopXVerifiedCapabilityReuse.ps1') `
    -DefaultRuntimeRoot $runtimeRoot `
    -LoopXArguments @(
        'todo', 'add',
        '--goal-id', $goalId,
        '--role', 'agent',
        '--task-class', 'advancement_task',
        '--action-kind', 'materialize_capability',
        '--required-capability', 'shell',
        '--target-capability', 'scheduler',
        '--claimed-by', $agentId,
        '--unblocks-todo-id', 'todo_new_blocked',
        '--text', 'Materialize an unverified capability.'
    )
if ($negativeResult) {
    throw 'An unverified target capability was incorrectly reused.'
}

[pscustomobject]@{
    status = 'passed'
    reused_todo_id = $result.todo_id
    already_exists = [bool]$result.already_exists
    event_log_unchanged = $beforeHash -eq $afterHash
    unverified_target_reused = $false
} | ConvertTo-Json -Depth 6
