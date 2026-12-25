[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$ReportPath = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ReportPath)) { $ReportPath = Join-Path $ProjectRoot '.codex\project\risk-marked-functional-unit-resolution.json' }
if (-not (Test-Path -LiteralPath $ReportPath -PathType Leaf)) { throw "Risk resolution report not found: $ReportPath" }
$report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows)
if ($report.result -ne 'all-risk-rows-explicitly-owner-resolved') { throw "Risk rows remain unresolved: $($report.result)" }
if (@($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.resolution_status) -or [string]::IsNullOrWhiteSpace([string]$_.next_authority_boundary) }).Count -gt 0) { throw 'Risk resolution rows have missing status or authority.' }
if (@($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.validation_basis) }).Count -gt 0) { throw 'Risk resolution rows have missing validation basis.' }
if ([bool]$report.summary.live_side_effect_attempted) { throw 'Risk resolution report claims a live side effect was attempted.' }
if (@($rows | Where-Object { [bool]$_.live_side_effect_attempted -or [bool]$_.promotion_eligible }).Count -gt 0) { throw 'Risk rows must remain non-executable and non-promotable.' }
Write-Output "Risk-marked functional unit resolution test passed: $($rows.Count) rows; live-side-effect-attempted=$($report.summary.live_side_effect_attempted)."
