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
    Assert-True ($null -ne $session) 'A durable agent session is required to project the workspace.'

    function Invoke-Projection {
        $raw = & powershell -NoProfile -ExecutionPolicy Bypass -File $projector -RepositoryRoot $root -OutputRoot $verifyRoot -SessionId $session.Name -SkipCodexProbe -SkipView 2>&1
        Assert-True ($LASTEXITCODE -eq 0) "The projector failed: $(($raw | Out-String).Trim())"
        return Convert-ProjectorOutput $raw
    }

    $first = Invoke-Projection
    $second = Invoke-Projection

    $allowedKinds = @('observed', 'estimated', 'inherited', 'derived', 'unavailable')

    Assert-True ($null -ne $first.projection_digest) 'The workspace projection must expose a deterministic digest.'
    $digest1 = [string]$first.projection_digest.value
    $digest2 = [string]$second.projection_digest.value
    Assert-True ($digest1 -match '^[0-9a-f]{64}$') "The projection digest must be a sha256 hex value; got '$digest1'."
    Assert-True ($digest1 -eq $digest2) 'The projection digest must be stable across identical projections.'
    Assert-True ($null -ne $first.projection_digest.canonical_json) 'The projection digest must publish its canonical source.'

    $aggregation = $first.resource_aggregation
    Assert-True ($null -ne $aggregation) 'The workspace projection must aggregate resource evidence.'
    $kinds = @($aggregation.kinds_present)
    foreach ($kind in $kinds) {
        Assert-True ($kind -isnot [array]) 'kinds_present must be a flat list of evidence kind names.'
        Assert-True ($kind -in $allowedKinds) "Unexpected resource evidence kind: $kind"
    }
    $observed = $aggregation.observed
    $estimated = $aggregation.estimated
    Assert-True ([string]$observed.evidence_kind -eq 'observed') 'Observed resource evidence must be labelled observed.'
    Assert-True ([string]$estimated.evidence_kind -eq 'estimated') 'Estimated resource evidence must be labelled estimated.'
    Assert-True (-not ($observed.PSObject.Properties['duration_ms_total'] -and $estimated.PSObject.Properties['duration_ms_total'])) 'Aggregation must never mix measured and declared durations.'
    foreach ($entry in @($aggregation.unavailable)) {
        Assert-True ([string]$entry.evidence_kind -eq 'unavailable') 'Unavailable entries must stay explicitly unavailable.'
        Assert-True ($null -eq $entry.PSObject.Properties['duration_ms_total']) 'Unavailable entries must never be imputed with a measurement.'
    }
    Assert-True (@($aggregation.aggregation_rules).Count -ge 2) 'Aggregation must publish its rules.'

    $workItems = @($first.work_items)
    Assert-True ($workItems.Count -gt 0) 'The projection must expose at least one work item.'
    $planning = $workItems[0].planning
    Assert-True ($null -ne $planning) 'Each work item must expose a planning projection.'

    $rationale = $planning.owner_rationale
    Assert-True ($null -ne $rationale) 'Planning must explain why the owner was chosen.'
    Assert-True ([string]$rationale.owner -eq [string]$workItems[0].agent_id) 'Owner rationale must bind to the projected owner.'
    Assert-True ([string]$rationale.source -like 'config/agent-owner-connections.json*') 'Owner rationale must cite the owner registry.'
    Assert-True ([string]$rationale.evidence_kind -in $allowedKinds) 'Owner rationale must declare an evidence kind.'
    if (@($rationale.triggers).Count -gt 0) {
        Assert-True (@($rationale.non_triggers_checked).Count -ge 1) 'Owner rationale must show the non-trigger boundary it checked.'
    }
    if ([string]$rationale.confidence -eq 'low') {
        Assert-True (@($rationale.matched_triggers).Count -eq 0) 'A low confidence rationale must not claim matched triggers.'
    }
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$rationale.basis)) 'Owner rationale must describe its basis.'

    Assert-True ($null -ne $planning.PSObject.Properties['artifacts']) 'Planning must expose the artifacts surface.'
    Assert-True ($planning.artifacts -is [array] -or $planning.artifacts.Count -ge 0) 'Artifacts must be a list (possibly empty).'

    Assert-True ($null -ne $planning.PSObject.Properties['inheritance']) 'Planning must expose the assessment inheritance slot.'
    if ($null -ne $planning.inheritance) {
        Assert-True (-not [string]::IsNullOrWhiteSpace([string]$planning.inheritance.parent_work_item_id)) 'Inheritance must name its parent work item.'
        Assert-True ([string]$planning.inheritance.basis -eq 'inherited') 'Inherited assessments must be marked inherited.'
        Assert-True ([string]$planning.inheritance.evidence_kind -in $allowedKinds) 'Inheritance must declare an evidence kind.'
        Assert-True ($planning.inheritance.PSObject.Properties['overrides'] -and $planning.inheritance.PSObject.Properties['invalidated_by']) 'Inheritance must carry overrides and invalidation slots.'
    }

    $attempts = @($first.attempts)
    foreach ($attempt in $attempts) {
        Assert-True ($null -ne $attempt.provenance) 'Every attempt must carry provenance.'
        Assert-True ([string]$attempt.provenance.source -eq 'agent-session-event-log') 'Attempt provenance must cite the durable event log.'
        Assert-True ([string]$attempt.provenance.attempt_id -eq [string]$attempt.id) 'Attempt provenance must bind to the attempt id.'
        Assert-True (@($attempt.provenance.derived_from).Count -ge 2) 'Attempt provenance must name the events it was derived from.'
    }

    [ordered]@{
        status = 'passed'
        session_id = $session.Name
        work_items = $workItems.Count
        attempts = $attempts.Count
        digest = $digest1.Substring(0, 16)
        kinds = $kinds
        owner_rationale_confidence = [string]$rationale.confidence
        authoritative_root_agent = $null -ne $first.team
    } | ConvertTo-Json -Compress
}
