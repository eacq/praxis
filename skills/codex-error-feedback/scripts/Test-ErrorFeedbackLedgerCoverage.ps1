[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [switch]$RepairMissingClassification,
    [switch]$FailOnIncomplete
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if ($RepairMissingClassification) {
    & (Join-Path $PSScriptRoot 'Invoke-ErrorFeedbackClassificationBackfill.ps1') -ProjectRoot $root -Apply | Out-Null
}

$folder = Join-Path $root '.codex\errors'
$available = Test-Path -LiteralPath $folder -PathType Container
$files = @(if ($available) {
    # A failed directory enumeration must not be reported as complete coverage.
    Get-ChildItem -LiteralPath $folder -Recurse -Filter report.json -File -ErrorAction Stop
})
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$rows = @(foreach ($file in $files) {
    $findings = [Collections.Generic.List[string]]::new()
    try {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked report.' }
        $text = $utf8.GetString([IO.File]::ReadAllBytes($file.FullName)).TrimStart([char]0xFEFF)
        if (-not $text.TrimStart().StartsWith('{')) { throw 'Expected a report object.' }
        $report = ConvertFrom-Json -InputObject $text
    } catch {
        [pscustomobject]@{ metadata=$file.FullName; id=''; status='invalid-json'; findings=@('unreadable-or-invalid-report') }
        continue
    }
    if (-not $report.id -or [string]$report.id -notmatch '^ERR-\d{8}-[A-F0-9]{8}$') { $findings.Add('missing-or-invalid-stable-id') }
    if (-not $report.incident_family -or $report.incident_family -eq 'unclassified') { $findings.Add('missing-incident-family') }
    if (-not $report.incident_type_id -or [string]$report.incident_type_id -notmatch '^EFC-INC-\d{3}$') { $findings.Add('missing-controlled-incident-type') }
    if (-not $report.incident_boundary) { $findings.Add('missing-incident-boundary') }
    if (-not $report.root_cause_family -or -not $report.root_cause_signature -or -not $report.root_cause_confidence) { $findings.Add('missing-root-cause-analysis') }
    if (-not $report.root_cause_type_id -or [string]$report.root_cause_type_id -notmatch '^EFC-CAUSE-\d{3}$') { $findings.Add('missing-controlled-root-cause-type') }
    if (-not $report.remediation_strategy) { $findings.Add('missing-remediation-strategy') }
    if (-not $report.remediation_type_id -or [string]$report.remediation_type_id -notmatch '^EFC-REM-\d{3}$') { $findings.Add('missing-controlled-remediation-type') }
    if (-not $report.error_source_analysis -or -not $report.error_source_analysis.analysis_status) { $findings.Add('missing-source-analysis') }
    foreach ($clusterField in @('causal_cluster_id','symptom_cluster_id','remediation_cluster_id','source_cluster_id')) {
        if (-not $report.clusters -or -not $report.clusters.PSObject.Properties[$clusterField] -or -not $report.clusters.$clusterField) { $findings.Add("missing-cluster:$clusterField") }
    }
    foreach ($related in $report.related_errors) {
        if ($null -eq $related) { continue }
        # Some legacy reports store {} for an empty list. Do not enumerate every valid relation.
        if (-not $related.error_id -and @($related.PSObject.Properties).Count -eq 0) { continue }
        if (-not $related.error_id -or @($related.relation_types).Count -eq 0 -or $related.may_auto_reopen -isnot [bool]) { $findings.Add('invalid-related-error') }
        if ($related.may_auto_reopen -and 'same-incident' -notin @($related.relation_types)) { $findings.Add('unsafe-auto-reopen-relation') }
    }
    foreach ($attempt in $report.repair_attempt_history) {
        if ($null -eq $attempt) { continue }
        if (-not $attempt.attempted_at -or -not $attempt.outcome) { $findings.Add('invalid-repair-attempt-history') }
        if ($attempt.reusable -and $attempt.outcome -ne 'verified') { $findings.Add('unverified-attempt-marked-reusable') }
    }
    [pscustomobject]@{
        metadata = $file.FullName
        id = [string]$report.id
        status = if ($findings.Count -eq 0) { 'covered' } else { 'incomplete' }
        findings = $findings.ToArray()
    }
})
$duplicates = @($rows | Where-Object id | Group-Object id | Where-Object Count -gt 1 | ForEach-Object Name)
$incomplete = @($rows | Where-Object status -ne 'covered')
$result = [ordered]@{
    schema_version = 1
    result = 'error-feedback-ledger-coverage'
    status = if (-not $rows.Count) { 'unavailable' } elseif ($incomplete.Count -or $duplicates.Count) { 'failed' } else { 'passed' }
    coverage_gap = if (-not $available) { 'missing-ledger' } elseif (-not $rows.Count) { 'empty-ledger' } else { $null }
    report_count = $rows.Count
    covered_count = @($rows | Where-Object status -eq 'covered').Count
    incomplete_count = $incomplete.Count
    duplicate_error_ids = $duplicates
    findings = @($incomplete | Select-Object metadata,id,findings)
    rule = 'Retrospective closeout requires stable IDs, taxonomy, source analysis, relation clusters, safe auto-reopen semantics, and explicit repair-attempt outcomes for every current error record.'
}
$json = $result | ConvertTo-Json -Depth 8
if ($FailOnIncomplete -and $result.status -ne 'passed') { throw "Error-feedback ledger coverage failed: $json" }
$json
