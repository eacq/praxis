[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory)][string]$Module,
    [Parameter(Mandatory)][string]$Component,
    [Parameter(Mandatory)][string]$Symptom,
    [string]$ActualResult = '',
    [string]$UserReport = '',
    [string]$Features = '',
    [string]$SuspectedCauses = '',
    [string]$Solutions = '',
    [string]$CodeLocation = '',
    [switch]$ClassifyOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
. (Join-Path $PSScriptRoot 'ErrorFeedbackClassification.ps1')

$observedReport = [pscustomobject]@{
    module = $Module
    component = $Component
    symptom = $Symptom
    actual_result = $ActualResult
    user_report = $UserReport
    features = $Features
    suspected_causes = $SuspectedCauses
    solutions = $Solutions
    code_location = $CodeLocation
}
$observed = Get-ErrorFeedbackClassification -Report $observedReport
if ($ClassifyOnly) {
    [pscustomobject][ordered]@{
        result = 'incident-classified'
        incident_family = $observed.incident_family
        incident_family_confidence = $observed.incident_family_confidence
        incident_boundary = $observed.incident_boundary
        incident_fingerprint = $observed.incident_fingerprint
        root_cause_family = $observed.root_cause_family
        root_cause_signature = $observed.root_cause_signature
        root_cause_confidence = $observed.root_cause_confidence
        remediation_strategy = $observed.remediation_strategy
        error_source_analysis = $observed.error_source_analysis
        clusters = $observed.clusters
    } | ConvertTo-Json -Depth 8
    return
}

$errorsRoot = Join-Path $root '.codex\errors'
$reportCount = @{}
$candidates = New-Object System.Collections.Generic.List[object]
if (Test-Path -LiteralPath $errorsRoot -PathType Container) {
    Get-ChildItem -LiteralPath $errorsRoot -Recurse -Filter report.json -File -ErrorAction SilentlyContinue | ForEach-Object {
        try { $report = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return }
        if ($report.id) { $reportCount[[string]$report.id]++ }
        $prior = Get-ErrorFeedbackClassification -Report $report
        $relation = Get-ErrorFeedbackRelation -LeftReport $observedReport -LeftClassification $observed -RightReport $report -RightClassification $prior
        if ($relation.score -gt 0) {
            $candidates.Add([pscustomobject][ordered]@{
                score = $relation.score
                confidence = $relation.confidence
                relation_types = @($relation.relation_types)
                reasons = @($relation.reasons)
                may_auto_reopen = $relation.may_auto_reopen
                report = $report
                metadata = $_.FullName
                directory = $_.DirectoryName
                classification = $prior
            })
        }
    }
}

# An automatic reopen needs one unambiguous writable original, even for identical copies.
foreach ($candidate in $candidates) {
    if ([string]$candidate.report.id -notmatch '^ERR-\d{8}-[A-F0-9]{8}$' -or $reportCount[[string]$candidate.report.id] -ne 1) {
        $candidate.may_auto_reopen = $false
    }
}
$ranked = @($candidates.ToArray() | Sort-Object -Property @{Expression='may_auto_reopen';Descending=$true}, @{Expression='score';Descending=$true}, @{Expression={ if ($_.report.updated_at) { [datetime]$_.report.updated_at } else { [datetime]$_.report.created_at } };Descending=$true})
$bestRepeat = @($ranked | Where-Object may_auto_reopen | Select-Object -First 1)
$bestRelated = @($ranked | Select-Object -First 12)
$result = [ordered]@{
    result = if ($bestRepeat.Count -gt 0) { 'repeated-error-match' } else { 'no-high-confidence-repeat' }
    confidence = if ($bestRepeat.Count -gt 0) { 'high' } elseif ($bestRelated.Count -gt 0) { [string]$bestRelated[0].confidence } else { 'none' }
    incident_family = $observed.incident_family
    incident_family_confidence = $observed.incident_family_confidence
    incident_boundary = $observed.incident_boundary
    incident_fingerprint = $observed.incident_fingerprint
    root_cause_family = $observed.root_cause_family
    root_cause_signature = $observed.root_cause_signature
    root_cause_confidence = $observed.root_cause_confidence
    remediation_strategy = $observed.remediation_strategy
    error_source_analysis = $observed.error_source_analysis
    clusters = $observed.clusters
    candidate_count = $candidates.Count
    match = $null
    related_candidates = @($bestRelated | ForEach-Object {
        [ordered]@{
            error_id = if ($_.report.id) { [string]$_.report.id } else { Get-ErrorFeedbackStableId -Report $_.report -MetadataPath $_.metadata }
            metadata = [string]$_.metadata
            relation_types = @($_.relation_types)
            confidence = [string]$_.confidence
            score = [int]$_.score
            reasons = @($_.reasons)
            may_auto_reopen = [bool]$_.may_auto_reopen
        }
    })
}
if ($bestRepeat.Count -gt 0) {
    $candidate = $bestRepeat[0]
    $result.match = [ordered]@{
        error_id = if ($candidate.report.id) { [string]$candidate.report.id } else { Get-ErrorFeedbackStableId -Report $candidate.report -MetadataPath $candidate.metadata }
        score = $candidate.score
        reasons = @($candidate.reasons)
        relation_types = @($candidate.relation_types)
        module = [string]$candidate.report.module
        component = [string]$candidate.report.component
        symptom = [string]$candidate.report.symptom
        status = [string]$candidate.report.status
        report_directory = [string]$candidate.directory
        metadata = [string]$candidate.metadata
        prior_family = [string]$candidate.classification.incident_family
        prior_boundary = [string]$candidate.classification.incident_boundary
        prior_root_cause_signature = [string]$candidate.classification.root_cause_signature
    }
}
[pscustomobject]$result | ConvertTo-Json -Depth 10
