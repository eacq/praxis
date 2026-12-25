#Requires -Version 5.1
<#
.SYNOPSIS
    Read the workspace surface consistency report and assert mismatch=0 (CP-604).

.DESCRIPTION
    The report is produced by Compare-AgentWorkspaceSurfaces.ps1. This gate
    asserts the report exists, is schema version 1, status=passed, has zero
    issues, and pins at least five contracts and five surfaces.
#>
[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$ReportPath = ''
)

$ErrorActionPreference = 'Stop'
if (-not $ReportPath) {
    $ReportPath = Join-Path $RepositoryRoot '.codex\project\collaboration-platform\consistency-report.json'
}
function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

Assert-True (Test-Path -LiteralPath $ReportPath -PathType Leaf) "Consistency report missing: $ReportPath"
$report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([int]$report.schema_version -eq 1) 'Consistency report must be schema_version 1.'
Assert-True ([string]$report.model -ceq 'agent-workspace-surface-consistency-report') 'Consistency report model drifted.'
Assert-True ([string]$report.status -ceq 'passed') "Consistency report status is $($report.status)."
Assert-True ([int]$report.issue_count -eq 0) "Consistency report has $($report.issue_count) issues."
Assert-True (@($report.issues).Count -eq 0) 'Consistency report issues array is not empty.'
Assert-True ([int]$report.contract_count -ge 5) 'Consistency report must cover at least five contracts.'
Assert-True ([int]$report.surface_count -ge 5) 'Consistency report must cover at least five surfaces.'
$generated = [datetime]::MinValue
Assert-True ([datetime]::TryParse([string]$report.generated_at, [ref]$generated)) 'Consistency report generated_at is not a timestamp.'

Write-Output ("Consistency report passed: {0} contracts, {1} surfaces, mismatch={2}, generated_at {3}." -f $report.contract_count, $report.surface_count, $report.issue_count, $report.generated_at)
