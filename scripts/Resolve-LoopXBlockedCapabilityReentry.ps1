[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$GoalId = 'codex-agent-workbench-continuous-iteration',
    [string]$AgentId = 'codex-workbench-auto-iteration',
    [string]$AutomationId = 'automation',
    [Parameter(Mandatory = $true)]
    [string]$TodoId,
    [Parameter(Mandatory = $true)]
    [string[]]$AvailableCapability,
    [Parameter(Mandatory = $true)]
    [string]$HostCapabilityEvidencePath,
    [string]$ManifestPath,
    [string]$GeaStatePath,
    [string]$TodoSnapshotPath,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
if (-not $ManifestPath) {
    $ManifestPath = Join-Path $root '.codex\project\agent-collaboration-workspace\reset-manifest.json'
}
$manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.goal_id -cne $GoalId -or $manifest.agent_id -cne $AgentId) {
    throw 'Reset manifest goal or agent identity does not match the requested blocked-todo repair.'
}
$geaSessionId = [string]$manifest.gea_session_id
if (-not $geaSessionId) {
    throw 'Reset manifest does not identify the existing GEA session.'
}
if (-not $GeaStatePath) {
    $GeaStatePath = Join-Path $root ('.codex\project\agent-sessions\{0}\state.json' -f $geaSessionId)
}
$geaState = Get-Content -LiteralPath $GeaStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$geaState.session_id -cne $geaSessionId) {
    throw 'Durable GEA state does not match the reset-manifest session id.'
}
if ([string]$geaState.phase -cne 'idle' -or @($geaState.pending_writes).Count -ne 0) {
    throw 'Blocked-todo repair requires the same GEA session to be idle with zero pending writes.'
}

$queueTodoId = $null
$queueItems = @($geaState.queues.nextTurn)
for ($index = $queueItems.Count - 1; $index -ge 0 -and -not $queueTodoId; $index--) {
    $matches = [regex]::Matches([string]$queueItems[$index], 'todo_[0-9a-f]{12}')
    if ($matches.Count -gt 0) {
        $queueTodoId = $matches[$matches.Count - 1].Value
    }
}
if (-not $queueTodoId -or $queueTodoId -cne $TodoId) {
    throw "Latest GEA nextTurn todo id '$queueTodoId' does not match requested todo '$TodoId'."
}

if ($TodoSnapshotPath) {
    $todoPayload = Get-Content -LiteralPath $TodoSnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
} else {
    $loopx = Join-Path $root 'scripts\Invoke-LoopX.ps1'
    $todoRaw = (& $loopx --format json todo list --goal-id $GoalId --role agent --todo-id $TodoId | Out-String).Trim()
    $todoPayload = $todoRaw | ConvertFrom-Json
}
$todos = @($todoPayload.todos | Where-Object { $_.todo_id -ceq $TodoId })
if ($todos.Count -ne 1) {
    throw "Expected exactly one current LoopX todo for '$TodoId'; found $($todos.Count)."
}
$todo = $todos[0]
if ([string]$todo.claimed_by -cne $AgentId) {
    throw 'Current LoopX todo is not claimed by the configured automation agent.'
}
if ([string]$todo.task_class -cne 'advancement_task') {
    throw 'Blocked capability reentry is limited to a claimed advancement todo.'
}

$requiredCapabilities = @($todo.required_capabilities | ForEach-Object { [string]$_ })
if ($requiredCapabilities.Count -eq 0) {
    throw 'Current LoopX todo does not project required capabilities.'
}
if (@($requiredCapabilities | Group-Object | Where-Object { $_.Count -gt 1 }).Count -gt 0) {
    throw 'Current LoopX todo projects duplicate capability IDs.'
}
foreach ($capability in $requiredCapabilities) {
    if ($capability -cnotmatch '^[a-z][a-z0-9_]*$') {
        throw "Current LoopX todo contains a non-canonical capability id: $capability"
    }
}
$providedCapabilities = @($AvailableCapability | ForEach-Object { [string]$_ })
if (($providedCapabilities -join "`n") -cne ($requiredCapabilities -join "`n")) {
    throw 'Available capabilities must exactly equal the current todo required capabilities in canonical order.'
}

$evidence = Get-Content -LiteralPath $HostCapabilityEvidencePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]$evidence.status -cne 'verified' -or
    [string]$evidence.goal_id -cne $GoalId -or
    [string]$evidence.agent_id -cne $AgentId -or
    [string]$evidence.todo_id -cne $TodoId) {
    throw 'Host capability evidence is not verified for the exact current goal, agent, and todo.'
}
if ([string]$evidence.host.host_surface -cne 'codex_app' -or
    [string]$evidence.host.scheduler_owner -cne 'host_automation' -or
    [string]$evidence.host.execution_mode -cne 'hosted_automation') {
    throw 'Host capability evidence does not match the current hosted automation tuple.'
}
$verifiedCapabilities = @($evidence.verified_capabilities | ForEach-Object { [string]$_ })
if (($verifiedCapabilities -join "`n") -cne ($requiredCapabilities -join "`n")) {
    throw 'Verified host capabilities do not exactly match the current todo requirements.'
}
foreach ($capability in $requiredCapabilities) {
    $source = $evidence.sources.PSObject.Properties[$capability]
    if (-not $source -or -not [string]$source.Value) {
        throw "Host capability evidence is missing a real-callsite source for '$capability'."
    }
}

$alreadyReady = ([string]$todo.status -ceq 'open' -and -not [string]$todo.resume_when)
if (-not $alreadyReady) {
    $expectedResumeWhen = 'capacity_available:{0}' -f $requiredCapabilities[$requiredCapabilities.IndexOf('agent_todos')]
    if ([string]$todo.status -cne 'blocked' -or
        [string]$todo.resume_when -cne $expectedResumeWhen) {
        throw 'Todo is not the supported self-sealing agent_todos capability wait.'
    }
}
if ($Apply -and $TodoSnapshotPath) {
    throw 'Apply is not permitted with a fixture todo snapshot.'
}

$changed = $false
$updateResult = $null
if ($Apply -and -not $alreadyReady) {
    $loopx = Join-Path $root 'scripts\Invoke-LoopX.ps1'
    $resolvedEvidencePath = (Resolve-Path -LiteralPath $HostCapabilityEvidencePath).Path
    $rootPrefix = $root.TrimEnd('\') + '\'
    $relativeEvidencePath = if ($resolvedEvidencePath.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        $resolvedEvidencePath.Substring($rootPrefix.Length).Replace('\', '/')
    } else {
        $resolvedEvidencePath.Replace('\', '/')
    }
    $updateArgs = @(
        '--format', 'json',
        'todo', 'update',
        '--goal-id', $GoalId,
        '--role', 'agent',
        '--todo-id', $TodoId,
        '--status', 'open',
        '--clear-resume-when',
        '--note', 'Verified local capability reentry repaired the self-sealing blocked projection; continue the same bounded todo.',
        '--evidence', $relativeEvidencePath,
        '--reason', 'local_capability_projection_repaired: exact required capabilities verified on the current hosted automation callsite',
        '--agent-id', $AgentId,
        '--authority-reason', 'Repair the current agent-owned todo after exact same-session and host-capability verification.'
    )
    $updateRaw = (& $loopx @updateArgs | Out-String).Trim()
    $updateResult = $updateRaw | ConvertFrom-Json
    if (-not $updateResult.ok) {
        throw 'LoopX rejected the blocked capability reentry update.'
    }
    $changed = $true

    $verifyRaw = (& $loopx --format json todo list --goal-id $GoalId --role agent --todo-id $TodoId | Out-String).Trim()
    $verifiedTodo = ($verifyRaw | ConvertFrom-Json).todo
    if ([string]$verifiedTodo.status -cne 'open' -or [string]$verifiedTodo.resume_when) {
        throw 'LoopX todo readback did not confirm open status with the stale resume condition removed.'
    }
}

[pscustomobject]@{
    status = 'passed'
    repair_kind = 'blocked_capability_reentry'
    automation_id = $AutomationId
    goal_id = $GoalId
    agent_id = $AgentId
    gea_session_id = $geaSessionId
    todo_id = $TodoId
    gea_next_turn_todo_id = $queueTodoId
    before_status = [string]$todo.status
    required_capabilities = $requiredCapabilities
    verified_capabilities = $verifiedCapabilities
    resume_when = [string]$todo.resume_when
    already_ready = [bool]$alreadyReady
    changed = [bool]$changed
    apply = [bool]$Apply
    update_ok = if ($updateResult) { [bool]$updateResult.ok } else { $null }
} | ConvertTo-Json -Depth 8
