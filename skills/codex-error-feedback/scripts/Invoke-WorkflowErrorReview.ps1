[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReportDirectory,
    [string]$ProjectRoot = '',
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ErrorFeedbackClassification.ps1')

$currentReportPath = Join-Path $ReportDirectory 'report.json'
$report = Get-Content -LiteralPath $currentReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$currentClass = Get-ErrorFeedbackClassification -Report $report
$root = if ($ProjectRoot) { (Resolve-Path -LiteralPath $ProjectRoot).Path } else { (Resolve-Path (Join-Path $ReportDirectory '..\..\..')).Path }
$inventory = Read-ErrorFeedbackInventory @($root)
$excludedUnverified = 0
$currentReportPath = (Resolve-Path -LiteralPath $currentReportPath).Path
$all = @(foreach ($group in $inventory.groups) {
    # Count exact copies once. A conflicting status or revision cannot authorize reuse.
    if ($group.review_required -or $group.id -eq $report.id) { continue }
    $copy = $group.copies[0]
    $candidate = $copy.report
    if ($copy.metadata -eq $currentReportPath -or $candidate.status -notin @('fixed','verified')) { continue }
    # A status label alone is not a reusable repair. Preserve failed and
    # legacy reports for diagnosis without counting them as verified.
    $last = @($candidate.repair_attempt_history)[-1]
    if ($candidate.status -cne 'verified' -or $last.outcome -cne 'verified' -or
        $last.reusable -isnot [bool] -or -not $last.reusable -or
        $last.result -isnot [string] -or [string]::IsNullOrWhiteSpace($last.result) -or
        $last.verification -isnot [string] -or [string]::IsNullOrWhiteSpace($last.verification) -or
        $candidate.architecture_review.stop_signal) {
        $excludedUnverified++
        continue
    }
    $candidateClass = Get-ErrorFeedbackClassification -Report $candidate
    $relation = Get-ErrorFeedbackRelation -LeftReport $report -LeftClassification $currentClass -RightReport $candidate -RightClassification $candidateClass
    if ($relation.score -gt 0) {
        [pscustomobject]@{ metadata=$copy.metadata;report=$candidate;classification=$candidateClass;relation=$relation }
    }
})
$sameIncident = @($all | Where-Object { 'same-incident' -in @($_.relation.relation_types) }).Count
$sharedRootCause = @($all | Where-Object { 'shared-root-cause' -in @($_.relation.relation_types) }).Count
$sameRemediation = @($all | Where-Object { 'remediation-similarity' -in @($_.relation.relation_types) }).Count
$sameSymptom = @($all | Where-Object {
    'symptom-similarity' -in $_.relation.relation_types -or 'symptom-family-similarity' -in $_.relation.relation_types
}).Count
$sameContext = @($all | Where-Object {
    'context-similarity' -in $_.relation.relation_types -or 'owner-similarity' -in $_.relation.relation_types
}).Count
$recommendation = if ($sharedRootCause -ge 1) { 'reuse-verified-root-cause-playbook-then-retest' } elseif ($sameRemediation -ge 2) { 'evaluate-shared-remediation-playbook' } elseif ($sameSymptom -ge 2) { 'add-family-specific-diagnostic-preflight' } else { 'monitor-and-classify-next-occurrence' }
$decision = if ($sameIncident -ge 1 -or $sharedRootCause -ge 1 -or $sameRemediation -ge 2) { 'candidate-for-workflow-change' } else { 'candidate-monitor' }
$review = [ordered]@{
    report = $currentReportPath
    error_id = if ($report.id) { $report.id } else { Get-ErrorFeedbackStableId -Report $report -MetadataPath $currentReportPath }
    module = $report.module
    component = $report.component
    incident_family = $currentClass.incident_family
    incident_boundary = $currentClass.incident_boundary
    incident_fingerprint = $currentClass.incident_fingerprint
    root_cause_family = $currentClass.root_cause_family
    remediation_strategy = $currentClass.remediation_strategy
    verified_similar_reports = @($all).Count
    excluded_unverified_reports = $excludedUnverified
    excluded_unresolved_groups = @($inventory.groups | Where-Object review_required).Count
    unreadable_reports = $inventory.unreadable
    verified_same_incident_reports = $sameIncident
    verified_shared_root_cause_reports = $sharedRootCause
    verified_same_remediation_reports = $sameRemediation
    verified_symptom_related_reports = $sameSymptom
    verified_context_related_reports = $sameContext
    recommendation = $recommendation
    decision = $decision
    rule = 'Similarity is advisory. Reuse a repair only after the current incident reproduces the same preconditions and passes its own proving check.'
}
if ($Apply) {
    $json = ($review | ConvertTo-Json -Depth 6) + [Environment]::NewLine
    [IO.File]::WriteAllText((Join-Path $ReportDirectory 'workflow-review.json'), $json, [Text.UTF8Encoding]::new($false))
}
$review | ConvertTo-Json -Depth 6
