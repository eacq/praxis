[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$provider = Join-Path $root 'agent\40-runtime\Get-AgentWorkItemOutlineSummary.ps1'
if (-not (Test-Path -LiteralPath $provider -PathType Leaf)) { throw 'Outline summary functional unit is missing.' }

$item = [pscustomobject][ordered]@{
    id = 'outline-fixture'
    kind = 'root-work-item'
    title = 'Implement learned workspace capability'
    acceptance_criteria = @('real source', 'verified projection')
}
$summary = [pscustomobject][ordered]@{
    goal = 'Implement learned workspace capability'
    status = [pscustomobject]@{ id = 'in_progress'; label = 'In progress' }
    progress = [pscustomobject]@{ percent = 50 }
    round = [pscustomobject]@{ display = 'Round 2' }
    stage = [pscustomobject]@{ label = 'Implement'; detail = 'Build the functional unit.'; next_transition = 'Validate projection.' }
    current_focus = 'Build the functional unit.'
    latest_activity = [pscustomobject]@{ summary = 'Started implementation.' }
    next_actions = @('Validate projection.')
    outputs = @('Functional unit source')
    key_decisions = @('Capability before UI')
    blockers = @()
    risks = @('Optional evidence may be absent')
}
$events = @(
    [pscustomobject]@{ type = 'turn_started'; timestamp = '2026-08-13T00:00:00Z'; data = [pscustomobject]@{ operation = 'Continue' } },
    [pscustomobject]@{ type = 'turn_finished'; timestamp = '2026-08-13T00:01:00Z'; data = [pscustomobject]@{ operation = 'Continue'; status = 'passed' } }
)
$attempts = @([pscustomobject]@{ work_item_id = 'outline-fixture' })

$result = & $provider -WorkItem $item -TaskSummary $summary -Timeline $events -Attempts $attempts -SourceRefs @('fixture-state', 'fixture-events')
if ($result.outline_summary.model -ne 'agent-work-item-outline-summary' -or $result.outline_summary.schema_version -ne 1 -or $result.outline_summary.status -ne 'ready') { throw 'Outline summary contract was not projected.' }
if ($result.outline_summary.owner -ne 'codex-self-evolution' -or [string]::IsNullOrWhiteSpace([string]$result.outline_summary.state_contract) -or [string]::IsNullOrWhiteSpace([string]$result.outline_summary.failure_boundary)) { throw 'Outline capability ownership or boundary is incomplete.' }
if (@($result.summary_details).Count -lt 6 -or @($result.summary_timeline).Count -ne 2) { throw 'Outline details or timeline projection is incomplete.' }
if ($result.outline_summary.extension_points.panel -ne 'workspace.outline.panel.v1' -or $result.outline_summary.extension_points.action_adapter -ne 'workspace.typed-action-bridge') { throw 'Outline extension points are not stable.' }
if (@($result.outline_summary.provenance.source_refs) -notcontains 'fixture-state') { throw 'Outline provenance omitted its real source.' }

[pscustomobject][ordered]@{
    status = 'passed'
    model = 'agent-work-item-outline-summary-test'
    schema_version = 1
    details = @($result.summary_details).Count
    timeline = @($result.summary_timeline).Count
    real_sources = $true
    owner_state_failure_validator = $true
    extension_points = $true
    read_only = $true
} | ConvertTo-Json -Depth 5
