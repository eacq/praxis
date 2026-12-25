[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Read-Json([string]$Path) {
    $text = [IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($false, $true))
    return ($text | ConvertFrom-Json)
}

$actionScript = Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1'
Assert-True (Test-Path -LiteralPath $actionScript -PathType Leaf) 'Workspace action adapter is missing.'

function Invoke-WorkspaceAction([string[]]$Arguments) {
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $actionScript @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $saved
    }
    $json = @($output | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1)
    $payload = $null
    if ($json.Count -gt 0) { $payload = $json[0] | ConvertFrom-Json }
    return [pscustomobject]@{ exit_code = $exitCode; payload = $payload; raw = $output }
}

# A separate store alone leaves the audit and both projections in the default repository.
# Exercise the actual adapter and projector using a disposable, self-contained workspace.
. (Join-Path $PSScriptRoot 'WorkspaceTestScope.ps1')
Invoke-WorkspaceTestScope -RepositoryRoot $root -Run {
    param($dataRoot)
    $session = 'plan-store-fixture'
    $project = Join-Path $dataRoot '.codex\project'
    $workspace = Join-Path $project 'agent-collaboration-workspace'
    $storePath = Join-Path $workspace 'task-plans.json'
    $sessionRoot = Join-Path $project "agent-sessions\$session"
    New-Item -ItemType Directory -Path $sessionRoot,$workspace -Force | Out-Null
    $state = @{session_id=$session; goal='Verify plan persistence in isolation'; status='idle'; phase='idle'; turn_count=0}
    [IO.File]::WriteAllText((Join-Path $sessionRoot 'state.json'), ($state | ConvertTo-Json), $utf8)
    foreach ($folder in 'config','agent\40-runtime','agent\80-maintenance','scripts') {
        $target = Join-Path $dataRoot $folder
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        $pattern = if ($folder -eq 'config') { '*.json' } else { '*.ps1' }
        foreach ($source in Get-ChildItem -LiteralPath (Join-Path $root $folder) -Filter $pattern -File) {
            if ($folder -eq 'scripts' -and $source.Name -notin @('Open-AgentCollaborationWorkspace.ps1',
                'Initialize-CodexUtf8Boundary.ps1','Get-CodexNativeCdpObservation.ps1')) { continue }
            Copy-Item -LiteralPath $source.FullName -Destination $target
        }
    }

    $baseArguments = @('-RepositoryRoot', $dataRoot, '-SessionId', $session, '-TaskPlanStorePath', $storePath, '-Apply')
    $first = Invoke-WorkspaceAction (@('-Action', 'CreateWorkItem', '-Title', 'store v2 probe', '-IdempotencyKey', 'test-key-0001') + $baseArguments)
    Assert-True ($first.exit_code -eq 0) "First create failed: $($first.raw | Out-String)"
    Assert-True ([string]$first.payload.operation.result -ceq 'work-item-created') 'First create did not report work-item-created.'
    $firstId = [string]$first.payload.operation.work_item_id
    Assert-True (-not [string]::IsNullOrWhiteSpace($firstId)) 'First create returned no work item id.'
    Assert-True (Test-Path -LiteralPath $storePath -PathType Leaf) 'Task plan store was not written.'

    $store = Read-Json $storePath
    Assert-True ([int]$store.schema_version -eq 2) 'Task plan store must be schema_version 2.'
    Assert-True ([string]$store.authority -ceq 'workspace-task-plan-store') 'Task plan store authority drifted.'
    Assert-True (@($store.work_items).Count -eq 1) 'Task plan store must hold exactly one created item.'
    Assert-True ($null -ne $store.idempotency.PSObject.Properties['test-key-0001']) 'Idempotency key was not recorded.'

    $replay = Invoke-WorkspaceAction (@('-Action', 'CreateWorkItem', '-Title', 'store v2 probe', '-IdempotencyKey', 'test-key-0001') + $baseArguments)
    Assert-True ($replay.exit_code -eq 0) 'Idempotent replay failed.'
    Assert-True ([bool]$replay.payload.idempotent_replay) 'Idempotent replay was not reported.'
    Assert-True ([string]$replay.payload.operation.result -ceq 'idempotent-replay') 'Replay did not report idempotent-replay.'
    Assert-True ([string]$replay.payload.operation.target_id -ceq $firstId) 'Replay target does not match the first work item.'
    $store = Read-Json $storePath
    Assert-True (@($store.work_items).Count -eq 1) 'Idempotent replay created a duplicate work item.'

    $second = Invoke-WorkspaceAction (@('-Action', 'CreateWorkItem', '-Title', 'second probe', '-IdempotencyKey', 'test-key-0002') + $baseArguments)
    Assert-True ($second.exit_code -eq 0) 'Second create failed.'
    $secondId = [string]$second.payload.operation.work_item_id
    Assert-True ($secondId -ne $firstId) 'Distinct idempotency keys must create distinct work items.'
    $store = Read-Json $storePath
    Assert-True (@($store.work_items).Count -eq 2) 'Task plan store must hold two created items.'
    Assert-True ((@($store.idempotency.PSObject.Properties.Name) | Sort-Object) -join ',' -ceq 'test-key-0001,test-key-0002') 'Idempotency registry drifted.'

    $bad = Invoke-WorkspaceAction (@('-Action', 'CreateWorkItem', '-Title', 'bad key', '-IdempotencyKey', 'short') + $baseArguments)
    Assert-True ($bad.exit_code -ne 0) 'Malformed idempotency keys must be rejected.'
    Assert-True ((($bad.raw | Out-String)) -match 'IdempotencyKey') 'Malformed key rejection did not name the idempotency key.'

    $legacy = [ordered]@{
        schema_version = 1
        work_items = @(
            [ordered]@{
                id = 'legacy-work-item-1'
                title = 'legacy item'
                goal = 'legacy item'
                parent_id = $null
                created_at = '2026-01-01T00:00:00Z'
                updated_at = '2026-01-01T00:00:00Z'
                status = 'ready'
                workflow_status = 'ready'
                agent_id = 'global-experience-agent'
                acceptance_criteria = @()
                settings = [ordered]@{ priority = 'medium'; labels = @(); due_at = $null; human_review_required = $true; updated_at = $null }
            }
        )
        archived_work_items = @()
        planned_work_items = @()
        decompositions = @()
    }
    [IO.File]::WriteAllText($storePath, (($legacy | ConvertTo-Json -Depth 12) + [Environment]::NewLine), $utf8)

    $upgrade = Invoke-WorkspaceAction (@('-Action', 'CreateWorkItem', '-Title', 'after upgrade', '-IdempotencyKey', 'test-key-0003') + $baseArguments)
    Assert-True ($upgrade.exit_code -eq 0) 'Create against a schema_version 1 store failed.'
    $store = Read-Json $storePath
    Assert-True ([int]$store.schema_version -eq 2) 'Schema version 1 store was not upgraded to version 2.'
    Assert-True (@($store.work_items).Count -eq 2) 'Upgrade lost or duplicated work items.'
    $ids = @($store.work_items | ForEach-Object { [string]$_.id })
    Assert-True ($ids -contains 'legacy-work-item-1') 'Upgrade dropped the legacy work item.'
    Assert-True ($null -ne $store.idempotency.PSObject.Properties['test-key-0003']) 'Upgrade did not record the new idempotency key.'

    $audit = @([IO.File]::ReadAllLines((Join-Path $workspace 'commands.jsonl'), $utf8) | ForEach-Object { $_ | ConvertFrom-Json })
    Assert-True ($audit.Count -eq 3 -and $audit[0].work_item_id -ceq $firstId -and $audit[1].work_item_id -ceq $secondId) 'Wrong fixture audit or duplicate operation.'
    $view = Read-Json (Join-Path $workspace 'latest.json')
    Assert-True ($view.session_id -ceq $session -and (Test-Path -LiteralPath (Join-Path $workspace 'latest.html') -PathType Leaf)) 'Projection escaped the plan fixture.'

    # Replace only the disposable launcher to verify a mismatched success receipt is refused.
    $wrong = 'param($RepositoryRoot,$SessionId,[switch]$SkipCodexProbe,[switch]$NoOpen)' + [Environment]::NewLine +
        '@{status="ready";session_id="other";json_path="ignored"} | ConvertTo-Json -Compress'
    [IO.File]::WriteAllText((Join-Path $dataRoot 'scripts\Open-AgentCollaborationWorkspace.ps1'), $wrong, $utf8)
    $mismatch = Invoke-WorkspaceAction (@('-Action', 'Refresh') + $baseArguments)
    Assert-True ($mismatch.exit_code -ne 0 -and ($mismatch.raw | Out-String) -match 'does not match') 'An unrelated workspace receipt was accepted.'
}
Write-Output 'Agent task plan store v2 contract test passed in an isolated workspace.'
