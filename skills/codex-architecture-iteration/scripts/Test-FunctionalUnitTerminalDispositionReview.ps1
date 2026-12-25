[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$ReportPath = ''
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($ReportPath)) {
    $ReportPath = Join-Path $ProjectRoot '.codex\project\functional-unit-terminal-disposition-review.json'
}

if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) {
    throw "Terminal disposition report not found: $ReportPath"
}

$report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows)
$missingDisposition = @($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.terminal_disposition) })
$missingBoundary = @($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.next_authority_boundary) })
$incomplete = @($rows | Where-Object { -not [bool]$_.review_complete })

if ($report.result -ne 'passed-with-explicit-boundaries') { throw "Unexpected result: $($report.result)" }
if (@($rows | Where-Object { $_.promotion_eligible -and
    ($_.validator_scope -ne 'targeted-reference' -or $_.targeted_validator_count -le 0 -or $_.independent_validator_count -le 0 -or $_.risk_flag_count -gt 0)
}).Count) { throw 'Static owner links or risks cannot qualify a functional unit for promotion.' }
$fit = (Get-Content -LiteralPath (Join-Path $ProjectRoot '.codex/project/unit-topology-review.json') -Raw -Encoding UTF8 |
    ConvertFrom-Json).architecture_fit_review.rows
$byPath = @{}
foreach ($item in $fit) {
    if ($item.unit_type -eq 'functional') { $byPath[$item.path.Replace('\','/')] = $item }
}
foreach ($row in $rows | Where-Object promotion_eligible) {
    $kinds = @($byPath[$row.path.Replace('\','/')].actual_function_evidence | Where-Object { $_ -and $_ -notin 'verified-owner-route','verified-policy-validator','verified-local-behavior','python-package-marker' })
    if ($kinds.Count -lt 2) { throw 'A structural route alone cannot enable promotion.' }
}
if ($report.summary.safety_blocked_count -ne 0 -or $report.summary.unresolved_repair_count -ne 0) {
    throw 'Repair or safety blocks must prevent a passing review.'
}
if ($rows.Count -eq 0) { throw 'No rows were reviewed.' }
if ($missingDisposition.Count -gt 0) { throw "Rows missing terminal dispositions: $($missingDisposition.Count)" }
if ($missingBoundary.Count -gt 0) { throw "Rows missing authority boundaries: $($missingBoundary.Count)" }
if ($incomplete.Count -gt 0) { throw "Rows marked incomplete: $($incomplete.Count)" }
if ([bool]$report.summary.high_risk_execution_attempted) { throw 'High-risk execution was unexpectedly attempted.' }

Write-Output "Functional unit terminal disposition review test passed: $($rows.Count) rows; safety-blocked=$($report.summary.safety_blocked_count); repair-required=$($report.summary.unresolved_repair_count)."
