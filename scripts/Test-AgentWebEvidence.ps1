#Requires -Version 5.1
<#
.SYNOPSIS
    Verify the two-viewport CDP evidence pack (CP-603).

.DESCRIPTION
    Runs New-AgentWebEvidencePack.ps1 -Check against the captured evidence.
    The gate is skipped when no evidence was captured in this checkout, so a
    fresh clone is not blocked; when evidence exists every screenshot hash,
    byte size and pixel size must match the recorded metrics.
#>
[CmdletBinding()]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$evidenceRoot = Join-Path $RepositoryRoot '.codex\project\agent-collaboration-workspace\cp603-evidence'
if (-not (Test-Path -LiteralPath $evidenceRoot)) {
    Write-Output 'skipped: no CP-603 web evidence captured in this checkout'
    exit 0
}
$packFile = Join-Path $evidenceRoot 'evidence-pack.json'
$builder = Join-Path $RepositoryRoot 'scripts\New-AgentWebEvidencePack.ps1'
if (-not (Test-Path -LiteralPath $packFile)) {
    Write-Output "missing evidence pack: $packFile"
    exit 1
}
& $builder -EvidenceRoot $evidenceRoot -OutFile $packFile -Check
if (-not $?) { exit 1 }
exit 0
