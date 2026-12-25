[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$AutomationId = 'automation',
    [string]$TodoId = 'todo_5317db2d1275',
    [string]$HostCapabilityEvidencePath = 'F:\codex\.codex\project\agent-collaboration-workspace\evidence\blocked-capability-reentry-host-evidence-20260815.json',
    [switch]$VerifyLiveReentry
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$automationPath = Join-Path $env:USERPROFILE ('.codex\automations\{0}\automation.toml' -f $AutomationId)
if (-not (Test-Path -LiteralPath $automationPath -PathType Leaf)) {
    throw "Automation definition not found: $automationPath"
}
$automation = Get-Content -LiteralPath $automationPath -Raw -Encoding UTF8
$promptLine = @($automation -split "`r?`n" | Where-Object { $_ -like 'prompt = *' })
if ($promptLine.Count -ne 1) {
    throw "Expected one prompt field in automation definition; found $($promptLine.Count)."
}
$prompt = $promptLine[0].Substring('prompt = '.Length) | ConvertFrom-Json
foreach ($fragment in @(
        'Resolve-LoopXBlockedCapabilityReentry.ps1',
        'current_agent_claimed_advancement_items',
        'first_open_items',
        'capability_gate runnable_candidates or blocked_candidates',
        '--host-surface codex_app',
        '--scheduler-owner host_automation',
        '--execution-mode hosted_automation'
    )) {
    if ($prompt.IndexOf($fragment, [StringComparison]::Ordinal) -lt 0) {
        throw "Automation prompt is missing the capability repair fragment: $fragment"
    }
}
if ($prompt.IndexOf('selected_executable.required_capabilities', [StringComparison]::Ordinal) -ge 0) {
    throw 'Automation prompt still references selected_executable.required_capabilities.'
}

$resolver = Join-Path $root 'scripts\Resolve-LoopXBlockedCapabilityReentry.ps1'
$liveTodoRaw = (& (Join-Path $root 'scripts\Invoke-LoopX.ps1') --format json todo list `
    --goal-id codex-agent-workbench-continuous-iteration --role agent --todo-id $TodoId | Out-String).Trim()
$liveTodoPayload = $liveTodoRaw | ConvertFrom-Json
$requiredCapabilities = @($liveTodoPayload.todo.required_capabilities | ForEach-Object { [string]$_ })
if ($requiredCapabilities.Count -eq 0) {
    throw 'Live todo does not project required capabilities.'
}
$positive = (& $resolver -RepositoryRoot $root -AutomationId $AutomationId -TodoId $TodoId `
    -AvailableCapability $requiredCapabilities -HostCapabilityEvidencePath $HostCapabilityEvidencePath | Out-String).Trim() | ConvertFrom-Json
if ($positive.status -cne 'passed' -or $positive.todo_id -cne $TodoId) {
    throw 'Blocked capability reentry dry-run did not pass for the exact current todo.'
}

$fixtureRoot = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') `
    -ArchitectureRoot $root -Kind work `
    -ChildPath ('loopx-blocked-reentry-fixture-' + [Guid]::NewGuid().ToString('N')) -Create
$manifestPath = Join-Path $fixtureRoot 'manifest.json'
$geaStatePath = Join-Path $fixtureRoot 'gea-state.json'
$todoSnapshotPath = Join-Path $fixtureRoot 'todo.json'
$evidencePath = Join-Path $fixtureRoot 'host-evidence.json'

$fixtureManifest = [ordered]@{ goal_id = 'fixture-goal'; agent_id = 'fixture-agent'; gea_session_id = 'fixture-gea' }
$fixtureState = [ordered]@{
    session_id = 'fixture-gea'; phase = 'idle'; pending_writes = @()
    queues = [ordered]@{ nextTurn = @('Execute LoopX todo todo_aaaaaaaaaaaa now.') }
}
$fixtureTodo = [ordered]@{
    ok = $true
    todos = @([ordered]@{
            todo_id = 'todo_aaaaaaaaaaaa'; status = 'blocked'; role = 'agent'
            task_class = 'advancement_task'; claimed_by = 'fixture-agent'
            required_capabilities = @('shell', 'agent_todos')
            resume_when = 'capacity_available:agent_todos'
        })
}
$fixtureEvidence = [ordered]@{
    status = 'verified'; goal_id = 'fixture-goal'; agent_id = 'fixture-agent'; todo_id = 'todo_aaaaaaaaaaaa'
    host = [ordered]@{ host_surface = 'codex_app'; scheduler_owner = 'host_automation'; execution_mode = 'hosted_automation' }
    verified_capabilities = @('shell', 'agent_todos')
    sources = [ordered]@{ shell = 'fixture shell callsite'; agent_todos = 'fixture todo callsite' }
}
$fixtureManifest | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
$fixtureState | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $geaStatePath -Encoding UTF8
$fixtureTodo | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $todoSnapshotPath -Encoding UTF8
$fixtureEvidence | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $evidencePath -Encoding UTF8

function Test-ExpectedFailure {
    param([scriptblock]$Action, [string]$Name)
    try {
        & $Action | Out-Null
        throw "Negative fixture '$Name' unexpectedly passed."
    } catch {
        if ($_.Exception.Message -like "Negative fixture '$Name' unexpectedly passed.*") { throw }
    }
}

Test-ExpectedFailure -Name 'incomplete-capability-set' -Action {
    & $resolver -RepositoryRoot $root -GoalId fixture-goal -AgentId fixture-agent -TodoId todo_aaaaaaaaaaaa `
        -AvailableCapability shell -HostCapabilityEvidencePath $evidencePath `
        -ManifestPath $manifestPath -GeaStatePath $geaStatePath -TodoSnapshotPath $todoSnapshotPath
}

$unverified = $fixtureEvidence | ConvertTo-Json -Depth 8 | ConvertFrom-Json
$unverified.status = 'observed'
$unverified | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $evidencePath -Encoding UTF8
Test-ExpectedFailure -Name 'unverified-host-evidence' -Action {
    & $resolver -RepositoryRoot $root -GoalId fixture-goal -AgentId fixture-agent -TodoId todo_aaaaaaaaaaaa `
        -AvailableCapability shell,agent_todos -HostCapabilityEvidencePath $evidencePath `
        -ManifestPath $manifestPath -GeaStatePath $geaStatePath -TodoSnapshotPath $todoSnapshotPath
}

$fixtureState.queues.nextTurn = @('Execute LoopX todo todo_bbbbbbbbbbbb now.')
$fixtureState | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $geaStatePath -Encoding UTF8
$fixtureEvidence.status = 'verified'
$fixtureEvidence | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $evidencePath -Encoding UTF8
Test-ExpectedFailure -Name 'gea-loopx-todo-mismatch' -Action {
    & $resolver -RepositoryRoot $root -GoalId fixture-goal -AgentId fixture-agent -TodoId todo_aaaaaaaaaaaa `
        -AvailableCapability shell,agent_todos -HostCapabilityEvidencePath $evidencePath `
        -ManifestPath $manifestPath -GeaStatePath $geaStatePath -TodoSnapshotPath $todoSnapshotPath
}

$liveReentry = $null
if ($VerifyLiveReentry) {
    $baseArgs = @(
        '--format', 'json', 'quota', 'should-run',
        '--goal-id', 'codex-agent-workbench-continuous-iteration',
        '--agent-id', 'codex-workbench-auto-iteration',
        '--host-surface', 'codex_app',
        '--scheduler-owner', 'host_automation',
        '--execution-mode', 'hosted_automation',
        '--codex-app-current-rrule', 'FREQ=MINUTELY;INTERVAL=3',
        '--source', 'heartbeat', '--include-detail', 'all'
    )
    foreach ($capability in $requiredCapabilities) {
        $baseArgs += @('--available-capability', $capability)
    }
    $liveReentry = ((& (Join-Path $root 'scripts\Invoke-LoopX.ps1') @baseArgs | Out-String).Trim()) | ConvertFrom-Json
    if (-not $liveReentry.should_run -or -not $liveReentry.normal_delivery_allowed -or $liveReentry.recovery_delivery_allowed) {
        throw 'The single post-repair quota reentry did not restore normal bounded delivery.'
    }
    $matched = @($liveReentry.agent_todo_summary.current_agent_claimed_advancement_items | Where-Object { $_.todo_id -ceq $TodoId })
    if ($matched.Count -ne 1) {
        throw 'The repaired todo did not return to the current claimed advancement lane.'
    }
    $runnable = @($liveReentry.capability_gate.runnable_candidates | Where-Object { $_.todo_id -ceq $TodoId })
    if ($runnable.Count -ne 1) {
        throw 'The repaired todo did not return as exactly one runnable capability candidate.'
    }
}

[pscustomobject]@{
    status = 'passed'
    automation_id = $AutomationId
    todo_id = $TodoId
    blocked_reentry_dry_run = $true
    required_capabilities = $requiredCapabilities
    incomplete_capability_rejected = $true
    unverified_host_evidence_rejected = $true
    gea_loopx_mismatch_rejected = $true
    live_reentry_verified = [bool]$VerifyLiveReentry
    normal_delivery_allowed = if ($liveReentry) { [bool]$liveReentry.normal_delivery_allowed } else { $null }
} | ConvertTo-Json -Depth 8
