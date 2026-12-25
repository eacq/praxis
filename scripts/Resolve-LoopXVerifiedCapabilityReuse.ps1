[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [string[]]$LoopXArguments,

    [Parameter(Mandatory = $true)]
    [string]$DefaultRuntimeRoot
)

$ErrorActionPreference = 'Stop'

function Get-LoopXArgumentValues {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $values = [System.Collections.Generic.List[string]]::new()
    for ($index = 0; $index -lt $Arguments.Count; $index++) {
        $argument = [string]$Arguments[$index]
        if ($argument -eq $Name -and ($index + 1) -lt $Arguments.Count) {
            $values.Add([string]$Arguments[$index + 1])
            $index++
            continue
        }
        $prefix = $Name + '='
        if ($argument.StartsWith($prefix, [StringComparison]::Ordinal)) {
            $values.Add($argument.Substring($prefix.Length))
        }
    }
    return @($values)
}

function Get-LoopXArgumentValue {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return @(Get-LoopXArgumentValues -Arguments $Arguments -Name $Name | Select-Object -Last 1)[0]
}

$todoIndex = [Array]::IndexOf($LoopXArguments, 'todo')
if ($todoIndex -lt 0 -or ($todoIndex + 1) -ge $LoopXArguments.Count -or $LoopXArguments[$todoIndex + 1] -ne 'add') {
    return
}

$actionKind = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--action-kind'
$role = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--role'
if ($actionKind -ne 'materialize_capability' -or $role -ne 'agent') {
    return
}

$goalId = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--goal-id'
$claimedBy = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--claimed-by'
$targetCapabilities = @(Get-LoopXArgumentValues -Arguments $LoopXArguments -Name '--target-capability' | Sort-Object -Unique)
if (-not $goalId -or -not $claimedBy -or $targetCapabilities.Count -eq 0) {
    return
}

$runtimeRootArgument = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--runtime-root'
$runtimeRoot = if ($runtimeRootArgument) { $runtimeRootArgument } else { $DefaultRuntimeRoot }
$eventLogPath = Join-Path $runtimeRoot (Join-Path 'goals' (Join-Path $goalId 'rollout-event-log.jsonl'))
if (-not (Test-Path -LiteralPath $eventLogPath -PathType Leaf)) {
    return
}

$verifiedEvents = [System.Collections.Generic.List[object]]::new()
foreach ($line in Get-Content -LiteralPath $eventLogPath -Encoding UTF8) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $event = $line | ConvertFrom-Json
    if (
        [string]$event.event_kind -ne 'capability_gap' -or
        [string]$event.status -ne 'real_callsite_verified' -or
        [string]$event.goal_id -ne $goalId -or
        [string]$event.agent_id -ne $claimedBy
    ) {
        continue
    }
    $eventCapabilities = @($event.details.target_capabilities | ForEach-Object { [string]$_ } | Sort-Object -Unique)
    $containsEveryTarget = $true
    foreach ($targetCapability in $targetCapabilities) {
        if ($eventCapabilities -notcontains $targetCapability) {
            $containsEveryTarget = $false
            break
        }
    }
    if ($containsEveryTarget) {
        $verifiedEvents.Add($event)
    }
}

$verifiedEvent = @($verifiedEvents | Sort-Object recorded_at -Descending | Select-Object -First 1)[0]
if (-not $verifiedEvent) {
    return
}

$requiredCapabilities = @(Get-LoopXArgumentValues -Arguments $LoopXArguments -Name '--required-capability')
[pscustomobject]@{
    ok = $true
    dry_run = $false
    added = $false
    already_exists = $true
    metadata_updated = $false
    status_changed = $false
    changed = $false
    goal_id = $goalId
    role = 'agent'
    section = 'Agent Todo'
    todo = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--text'
    todo_id = [string]$verifiedEvent.todo_id
    status = 'done'
    task_class = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--task-class'
    action_kind = $actionKind
    required_capabilities = $requiredCapabilities
    target_capabilities = $targetCapabilities
    claimed_by = $claimedBy
    unblocks_todo_id = Get-LoopXArgumentValue -Arguments $LoopXArguments -Name '--unblocks-todo-id'
    reused_verified_capability = $true
    reuse_scope = 'current_goal_agent_runtime'
    reused_capability_evidence = [pscustomobject]@{
        event_id = [string]$verifiedEvent.event_id
        todo_id = [string]$verifiedEvent.todo_id
        status = [string]$verifiedEvent.status
        recorded_at = [string]$verifiedEvent.recorded_at
        target_capabilities = @($verifiedEvent.details.target_capabilities)
        evidence = [string]$verifiedEvent.details.evidence
    }
}
