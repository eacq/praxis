[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)] [object]$WorkItem,
    [Parameter(Mandatory = $true)] [object]$TaskSummary,
    [object[]]$Timeline = @(),
    [object[]]$Attempts = @(),
    [string[]]$SourceRefs = @()
)

$ErrorActionPreference = 'Stop'

function Get-OutlineValue([object]$Object, [string]$Name, $Default = $null) {
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) {
        return $Object.$Name
    }
    return $Default
}

function New-OutlineDetail([string]$Id, [string]$Summary, [object[]]$Items, [string[]]$Refs) {
    return [pscustomobject][ordered]@{
        id = $Id
        summary = $Summary
        items = @($Items | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 8)
        source_refs = @($Refs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique -First 6)
    }
}

$itemId = [string](Get-OutlineValue $WorkItem 'id' '')
$title = [string](Get-OutlineValue $WorkItem 'title' 'Untitled work item')
$summaryStatus = Get-OutlineValue $TaskSummary 'status' ([pscustomobject]@{ id = 'unknown'; label = 'Unknown' })
$progress = Get-OutlineValue $TaskSummary 'progress' ([pscustomobject]@{})
$round = Get-OutlineValue $TaskSummary 'round' ([pscustomobject]@{})
$stage = Get-OutlineValue $TaskSummary 'stage' ([pscustomobject]@{})
$latest = Get-OutlineValue $TaskSummary 'latest_activity' $null
$progressPercent = Get-OutlineValue $progress 'percent' $null
$progressText = if ($null -eq $progressPercent) { 'progress pending' } else { "${progressPercent}%" }
$stageLabel = [string](Get-OutlineValue $stage 'label' 'Stage pending')
$roundDisplay = [string](Get-OutlineValue $round 'display' 'Round pending')
$currentFocus = [string](Get-OutlineValue $TaskSummary 'current_focus' $title)

$details = @(
    New-OutlineDetail 'goal' ([string](Get-OutlineValue $TaskSummary 'goal' $title)) @((Get-OutlineValue $WorkItem 'acceptance_criteria' @())) @('durable_state.work.acceptance_criteria', 'workspace.work_items')
    New-OutlineDetail 'progress' $currentFocus @([string](Get-OutlineValue $stage 'detail' ''), [string](Get-OutlineValue $stage 'next_transition' '')) @('workspace.task_summaries.progress', 'workspace.attempts')
    New-OutlineDetail 'next_actions' $stageLabel @((Get-OutlineValue $TaskSummary 'next_actions' @())) @('workspace.task_summaries.next_actions')
    New-OutlineDetail 'evidence' $(if ($latest) { [string](Get-OutlineValue $latest 'summary' '') } else { 'No projected activity yet.' }) @((Get-OutlineValue $TaskSummary 'outputs' @())) @('workspace.run_events', 'workspace.save_point')
    New-OutlineDetail 'decisions' 'Projected decisions and recovery boundaries.' @((Get-OutlineValue $TaskSummary 'key_decisions' @())) @('workspace.run_events')
    New-OutlineDetail 'risks' 'Projected blockers and risks.' @(@((Get-OutlineValue $TaskSummary 'blockers' @())) + @((Get-OutlineValue $TaskSummary 'risks' @()))) @('workspace.attention_items')
)

$timelineRows = New-Object System.Collections.Generic.List[object]
foreach ($event in @($Timeline | Select-Object -Last 8)) {
    $type = [string](Get-OutlineValue $event 'type' 'unknown')
    $timestamp = [string](Get-OutlineValue $event 'timestamp' '')
    $data = Get-OutlineValue $event 'data' ([pscustomobject]@{})
    $operation = [string](Get-OutlineValue $data 'operation' '')
    $status = [string](Get-OutlineValue $data 'status' '')
    $labelParts = @($type, $operation, $status) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    [void]$timelineRows.Add([pscustomobject][ordered]@{
        type = $type
        timestamp = $timestamp
        summary = ($labelParts -join ' / ')
    })
}

$attemptCount = @($Attempts | Where-Object { [string](Get-OutlineValue $_ 'work_item_id' '') -eq $itemId -or [string](Get-OutlineValue $WorkItem 'kind' '') -eq 'root-work-item' }).Count
$resolvedSources = @($SourceRefs + @('durable Agent state', 'append-only safe event projection', 'Task Summary v2')) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique -First 8

[pscustomobject][ordered]@{
    outline_summary = [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-work-item-outline-summary'
        status = if ($itemId) { 'ready' } else { 'degraded' }
        work_item_id = $itemId
        headline = $title
        status_line = "${roundDisplay} | ${stageLabel} | ${progressText}"
        current_focus = $currentFocus
        detail_count = $details.Count
        timeline_count = $timelineRows.Count
        attempt_count = $attemptCount
        owner = 'codex-self-evolution'
        functional_unit = 'agent/40-runtime/Get-AgentWorkItemOutlineSummary.ps1'
        state_contract = 'read-only projection from durable work item, Task Summary v2, attempts, and allowlisted events'
        failure_boundary = 'missing optional evidence degrades one section; it never mutates Agent state or invents completion'
        extension_points = [pscustomobject][ordered]@{
            panel = 'workspace.outline.panel.v1'
            renderer = 'workspace.outline.section-renderer.v1'
            navigation = 'workspace.outline.work-item-navigation.v1'
            action_adapter = 'workspace.typed-action-bridge'
            validator = 'scripts/Test-AgentWorkItemOutlineSummary.ps1'
        }
        provenance = [pscustomobject][ordered]@{
            source = 'agent-collaboration-workspace projection'
            source_refs = @($resolvedSources)
            generated_at = [DateTime]::UtcNow.ToString('o')
        }
        authority_boundary = 'Read-only summary projection. Expansion, selection, and navigation do not grant execution authority.'
    }
    summary_details = @($details)
    summary_timeline = @($timelineRows.ToArray())
}
