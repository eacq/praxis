[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$sessionsRoot = Join-Path $root '.codex\project\agent-sessions'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Convert-ProjectorOutput([object[]]$Lines) {
    $text = (@($Lines) | ForEach-Object { [string]$_ }) -join "`n"
    $start = $text.IndexOf('{')
    Assert-True ($start -ge 0) "The projector produced no JSON payload: $text"
    return ($text.Substring($start) | ConvertFrom-Json)
}

. (Join-Path $PSScriptRoot 'WorkspaceTestScope.ps1')
Invoke-WorkspaceTestScope -RepositoryRoot $root -Run {
    param($verifyRoot)
    $session = Get-ChildItem -LiteralPath $sessionsRoot -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'state.json') -PathType Leaf } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    Assert-True ($null -ne $session) 'A durable agent session is required to project authored planning.'
    $sessionId = $session.Name

    $storePath = Join-Path $verifyRoot 'plan-store-authored-fixture.json'
    $itemId = 'workspace-task-authored-fixture'
    $store = [ordered]@{
        schema_version = 2
        updated_at = [DateTime]::UtcNow.ToString('o')
        work_items = @(
            [ordered]@{
                id = $itemId
                title = 'Authored plan fixture'
                goal = 'Prove the projection prefers an authored plan over the synthesised four-stage fallback.'
                parent_id = $null
                created_at = [DateTime]::UtcNow.ToString('o')
                updated_at = [DateTime]::UtcNow.ToString('o')
                status = 'ready'
                workflow_status = 'ready'
                agent_id = 'global-experience-agent'
                acceptance_criteria = @('projection reports the authored milestones')
                depends_on = @()
                milestones = @()
                settings = [ordered]@{ priority = 'medium'; labels = @('fixture'); due_at = $null; human_review_required = $true; updated_at = $null }
                planning = [ordered]@{
                    schema_version = 3
                    authored_at = [DateTime]::UtcNow.ToString('o')
                    source = 'fixture'
                    authority_boundary = 'proposal only'
                    plan = [ordered]@{
                        charter = [ordered]@{ goal = 'Authored goal'; scope = @('fixture scope'); non_goals = @('no execution'); acceptance = @('authored acceptance') }
                        milestones = @(
                            [ordered]@{ id = "$itemId-cache"; title = 'Warm the cache'; status = 'completed'; owner = 'codex-task-execution'; depends_on = @(); checkpoint = 'cache warm checkpoint' },
                            [ordered]@{ id = "$itemId-load"; title = 'Load the data'; status = 'in_progress'; owner = 'codex-task-execution'; depends_on = @("$itemId-cache"); checkpoint = 'load checkpoint' }
                        )
                        dependencies = [ordered]@{ blocked_by = @(); blocks = @() }
                    }
                    provenance = [ordered]@{ source = 'fixture'; projection_only = $true }
                }
            }
        )
        archived_work_items = @()
        planned_work_items = @()
        decompositions = @()
        idempotency = [ordered]@{ entries = @() }
    }
    [IO.File]::WriteAllText($storePath, ($store | ConvertTo-Json -Depth 16), (New-Object System.Text.UTF8Encoding($false)))

    try {
        $raw = & powershell -NoProfile -ExecutionPolicy Bypass -File $projector -RepositoryRoot $root -OutputRoot $verifyRoot -SessionId $sessionId -TaskPlanStorePath $storePath -SkipCodexProbe -SkipView 2>&1
        Assert-True ($LASTEXITCODE -eq 0) "The projector failed: $(($raw | Out-String).Trim())"
        $workspace = Convert-ProjectorOutput $raw
        $item = @($workspace.work_items | Where-Object { [string]$_.id -eq $itemId }) | Select-Object -First 1
        Assert-True ($null -ne $item) 'The projection did not include the authored fixture work item.'
        $planning = $item.planning
        Assert-True ($null -ne $planning) 'The projection dropped the authored planning block.'
        Assert-True ([string]$planning.status -eq 'planned-authored') "The projection status must be planned-authored, got '$($planning.status)'."
        Assert-True ([string]$planning.provenance.planning_source -eq 'authored-plan-store') "The projection must record planning_source=authored-plan-store, got '$($planning.provenance.planning_source)'."
        $milestoneIds = @($planning.plan.milestones | ForEach-Object { [string]$_.id })
        Assert-True ($milestoneIds.Count -eq 2) "The projection must expose the two authored milestones; found $($milestoneIds.Count)."
        Assert-True ($milestoneIds -contains "$itemId-cache") 'The authored milestone cache is missing.'
        Assert-True ($milestoneIds -contains "$itemId-load") 'The authored milestone load is missing.'
        $graphNodeIds = @($planning.workflow.graph.nodes | ForEach-Object { [string]$_.id })
        Assert-True ($graphNodeIds -contains "$itemId-milestone-cache") 'The planning graph did not derive a node for the authored cache milestone.'
        Assert-True ($graphNodeIds -contains "$itemId-milestone-load") 'The planning graph did not derive a node for the authored load milestone.'
        Assert-True ([string]$planning.charter.goal -ne 'Authored plan fixture') 'The projection must prefer the authored charter goal.'

        $fallbackRaw = & powershell -NoProfile -ExecutionPolicy Bypass -File $projector -RepositoryRoot $root -OutputRoot $verifyRoot -SessionId $sessionId -SkipCodexProbe -SkipView 2>&1
        Assert-True ($LASTEXITCODE -eq 0) "The fallback projection failed: $(($fallbackRaw | Out-String).Trim())"
        $fallback = Convert-ProjectorOutput $fallbackRaw
        $fallbackItem = @($fallback.work_items | Where-Object { [string]$_.id -eq $itemId }) | Select-Object -First 1
        if ($null -ne $fallbackItem -and $null -ne $fallbackItem.planning) {
            Assert-True ([string]$fallbackItem.planning.status -ne 'planned-authored') 'Without a store the projection must fall back to the synthesised plan.'
        }

        [ordered]@{
            status = 'passed'
            session_id = $sessionId
            authored_milestones = $milestoneIds
            graph_nodes = @($graphNodeIds | Where-Object { $_ -like '*milestone*' })
            fallback_verified = $true
        } | ConvertTo-Json -Depth 6 -Compress
    } finally {
        Remove-Item -LiteralPath $storePath -Force -ErrorAction SilentlyContinue
    }
}
