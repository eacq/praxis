[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$planPath = Join-Path $root '.codex\project\collaboration-platform\plan.json'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

Assert-True (Test-Path -LiteralPath $planPath -PathType Leaf) "Plan manifest not found: $planPath"
$plan = [IO.File]::ReadAllText($planPath, $utf8NoBom) | ConvertFrom-Json

foreach ($key in @('schema_version', 'status', 'model', 'generated_at', 'repository', 'source_document', 'baseline', 'phases', 'workstreams', 'assumptions', 'non_goals', 'acceptance_matrix', 'progress')) {
    Assert-True ($null -ne $plan.PSObject.Properties[$key]) "Plan manifest is missing the '$key' block."
}
Assert-True ([string]$plan.model -eq 'agent-collaboration-platform-delivery-plan') 'Plan manifest model must stay agent-collaboration-platform-delivery-plan.'

$phaseIds = @($plan.phases | ForEach-Object { [string]$_.id })
Assert-True ($phaseIds.Count -ge 7) 'The plan must declare the P0..P6 phases.'

$tasks = New-Object System.Collections.Generic.List[object]
foreach ($ws in @($plan.workstreams)) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$ws.id)) 'Every workstream needs an id.'
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$ws.title)) "Workstream $($ws.id) needs a title."
    Assert-True ($phaseIds -contains [string]$ws.phase) "Workstream $($ws.id) references unknown phase '$($ws.phase)'."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$ws.batch)) "Workstream $($ws.id) needs a batch label."
    Assert-True (@($ws.write_scopes).Count -ge 1) "Workstream $($ws.id) needs write scopes."
    foreach ($task in @($ws.tasks)) { $tasks.Add([pscustomobject]@{ Task = $task; Workstream = $ws.id }) }
}
Assert-True ($tasks.Count -eq 88) "The plan must carry exactly 88 tasks; found $($tasks.Count)."

$ids = New-Object System.Collections.Generic.List[string]
foreach ($entry in $tasks) {
    $task = $entry.Task
    $id = [string]$task.id
    Assert-True ($id -match '^CP-[0-9]{3}$') "Task id '$id' does not match CP-NNN."
    Assert-True ($ids -notcontains $id) "Duplicate task id: $id"
    $ids.Add($id)
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$task.title)) "Task $id needs a title."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$task.deliverable)) "Task $id needs a deliverable."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$task.acceptance)) "Task $id needs an acceptance criterion."
}

foreach ($entry in $tasks) {
    foreach ($dependency in @($entry.Task.depends_on)) {
        $dep = [string]$dependency
        if ($dep -eq 'root') { continue }
        Assert-True ($ids -contains $dep) "Task $($entry.Task.id) depends on unknown task '$dep'."
    }
}

$visited = New-Object System.Collections.Generic.HashSet[string]
$stack = New-Object System.Collections.Generic.HashSet[string]
function Test-Acyclic([string]$Id) {
    if ($stack.Contains($Id)) { throw "Dependency cycle detected at task $Id." }
    if ($visited.Contains($Id)) { return }
    [void]$stack.Add($Id)
    $task = ($tasks | Where-Object { [string]$_.Task.id -eq $Id } | Select-Object -First 1).Task
    foreach ($dependency in @($task.depends_on)) {
        $dep = [string]$dependency
        if ($dep -ne 'root') { Test-Acyclic $dep }
    }
    [void]$stack.Remove($Id)
    [void]$visited.Add($Id)
}
foreach ($id in $ids) { Test-Acyclic $id }

$completed = @($plan.progress.completed | ForEach-Object { [string]$_ })
foreach ($id in $completed) {
    Assert-True ($ids -contains $id) "progress.completed references unknown task '$id'."
}
foreach ($id in @($plan.progress.next | ForEach-Object { [string]$_ })) {
    Assert-True ($ids -contains $id) "progress.next references unknown task '$id'."
    Assert-True ($completed -notcontains $id) "progress.next must not list completed task '$id'."
}
Assert-True ($completed.Count -eq ((@($plan.workstreams | ForEach-Object { $_.tasks } | Where-Object { [string]$_.status -eq 'completed' })).Count)) 'progress.completed must match task statuses.'
Assert-True (($tasks | Where-Object { [string]$_.Task.status -eq 'completed' }).Count -eq $completed.Count) 'Completed count must reconcile with progress.completed.'

[ordered]@{
    status = 'passed'
    tasks = $tasks.Count
    workstreams = @($plan.workstreams).Count
    phases = $phaseIds.Count
    completed = $completed.Count
    acyclic = $true
} | ConvertTo-Json -Compress
