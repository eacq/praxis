[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$script = Join-Path $root 'scripts\Invoke-ExperienceAgentFunctionalUnitAnalysis.ps1'
$result = & $script -RepositoryRoot $root -Apply | ConvertFrom-Json
$units = @($result.functional_units)

if ($result.result -ne 'analyzed' -or $result.schema_version -lt 2) {
    throw 'Functional unit analysis did not return the composite timing schema.'
}
if ($units.Count -ne [int]$result.analyzed_functional_unit_count) {
    throw 'Functional unit analysis count does not match the returned unit rows.'
}
$missingMetrics = @($units | Where-Object {
    $null -eq $_.timing_metrics -or
    [string]::IsNullOrWhiteSpace([string]$_.timing_metrics.status) -or
    [string]$_.timing_metrics.status -notin @('observed','unobserved','unmapped')
})
if ($missingMetrics.Count -gt 0) {
    throw "Composite timing metrics are missing or invalid for $($missingMetrics.Count) functional units."
}
if ([int]$result.timing_metric_coverage.total_functional_units -ne $units.Count) {
    throw 'Timing metric coverage total does not match functional unit count.'
}
if ([int]$result.timing_metric_coverage.observed_functional_units -ne @($units | Where-Object { $_.timing_metrics.status -eq 'observed' }).Count) {
    throw 'Timing metric observed coverage does not match unit statuses.'
}
$unobservedWithFabricatedSeconds = @($units | Where-Object {
    $_.timing_metrics.status -in @('unobserved','unmapped') -and $null -ne $_.timing_metrics.composite_time_seconds
})
if ($unobservedWithFabricatedSeconds.Count -gt 0) {
    throw 'Unobserved functional units must not receive fabricated composite seconds.'
}
Write-Host ('Functional unit composite timing test passed: ' + $units.Count + ' units; observed=' + $result.observed_functional_unit_count + '; unobserved=' + $result.unobserved_functional_unit_count + '.')
