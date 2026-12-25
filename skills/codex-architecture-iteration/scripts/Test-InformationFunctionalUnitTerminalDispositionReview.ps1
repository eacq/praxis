[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$ReportPath = '',
    [string]$TopologyPath = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ReportPath)) { $ReportPath = Join-Path $ProjectRoot '.codex\project\information-functional-unit-terminal-disposition-review.json' }
if ([string]::IsNullOrWhiteSpace($TopologyPath)) { $TopologyPath = Join-Path $ProjectRoot '.codex\project\unit-topology-review.json' }
if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) { throw "Full terminal disposition report not found: $ReportPath" }
if (-not (Test-Path -LiteralPath $TopologyPath -PathType Leaf)) { throw "Topology report not found: $TopologyPath" }

$report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$topology = Get-Content -LiteralPath $TopologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows)
$topologyRows = @($topology.architecture_fit_review.rows)
# References in the body do not establish the owner. Review anchored declarations only.
. (Join-Path $PSScriptRoot 'ReviewSourceBindings.ps1')
$activeOwners = @((Get-Content -LiteralPath (Join-Path $ProjectRoot 'module-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json).modules |
    Where-Object status -eq 'active' | ForEach-Object name)
foreach ($info in $rows | Where-Object unit_type -ne 'functional') {
    $path = Join-Path $ProjectRoot $info.path
    $expectedOwner = Get-InformationReviewOwner $info.path ([IO.File]::ReadAllText($path)) $activeOwners
    if ($expectedOwner) {
        if ($expectedOwner -cne $info.next_authority_boundary) { throw "Declared owner mismatch: $($info.path)" }
    } elseif ($info.next_authority_boundary -ne 'Global Experience Agent owner routing' -or $info.promotion_eligible -or
        $info.terminal_disposition -ne 'information-owner-review-required') { throw "Unassigned information owner passed unchecked: $($info.path)" }
}
if (@($rows | Where-Object { $_.unit_type -eq 'functional' -and $_.promotion_eligible -and
    ($_.independent_validator_count -le 0 -or $_.risk_flag_count -gt 0) }).Count) {
    throw 'Functional promotion lost the independent evidence or risk constraint.'
}
$expectedInformation = @($topologyRows | Where-Object { $_.unit_type -in @('knowledge-information', 'registered-information') }).Count
$expectedFunctional = @($topologyRows | Where-Object { $_.unit_type -eq 'functional' }).Count
$missingDisposition = @($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.terminal_disposition) })
$missingAuthority = @($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.next_authority_boundary) })
$incomplete = @($rows | Where-Object { -not [bool]$_.review_complete })
$functionalRows = @($rows | Where-Object { $_.unit_type -eq 'functional' })
$missingTiming = @($functionalRows | Where-Object { $null -eq $_.timing_metrics })
$bom = $false
$bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $ReportPath).Path)
if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { $bom = $true }

if ($report.result -ne 'passed-full-current-snapshot') { throw "Unexpected report result: $($report.result)" }
if ($rows.Count -ne $topologyRows.Count) { throw "Expected $($topologyRows.Count) current rows, found $($rows.Count)." }
if ($report.summary.information_unit_count -ne $expectedInformation) { throw "Expected $expectedInformation information rows, found $($report.summary.information_unit_count)." }
if ($report.summary.functional_unit_count -ne $expectedFunctional) { throw "Expected $expectedFunctional functional rows, found $($report.summary.functional_unit_count)." }
if ($missingDisposition.Count -gt 0) { throw "Rows missing terminal disposition: $($missingDisposition.Count)" }
if ($missingAuthority.Count -gt 0) { throw "Rows missing authority boundary: $($missingAuthority.Count)" }
if ($incomplete.Count -gt 0) { throw "Rows marked incomplete: $($incomplete.Count)" }
if ($missingTiming.Count -gt 0) { throw "Functional rows missing timing metrics: $($missingTiming.Count)" }
if ($report.summary.timing_metric_row_count -ne $expectedFunctional) { throw "Expected timing metrics for $expectedFunctional functional rows, found $($report.summary.timing_metric_row_count)." }
if ($bom) { throw 'Full terminal disposition report contains a UTF-8 BOM.' }
if ([bool]$report.summary.high_risk_execution_attempted) { throw 'High-risk execution was unexpectedly attempted.' }

Write-Output "Full information/functional terminal disposition review test passed: $($rows.Count) rows; information=$($report.summary.information_unit_count); functional=$($report.summary.functional_unit_count); deep=$($report.summary.direct_deep_evidence_count); topology-retained=$($report.summary.topology_retained_count)."
