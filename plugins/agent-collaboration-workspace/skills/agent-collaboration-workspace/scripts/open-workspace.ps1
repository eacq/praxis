[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$SessionId = '',
    [switch]$SkipCodexProbe,
    [switch]$NoOpen,
    [switch]$OpenFallbackBrowser
)

$ErrorActionPreference = 'Stop'
$launcher = Join-Path $RepositoryRoot 'scripts\Open-AgentCollaborationWorkspace.ps1'
if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) { throw 'Canonical Agent Collaboration Workspace launcher is missing.' }
& $launcher -RepositoryRoot $RepositoryRoot -SessionId $SessionId -SkipCodexProbe:$SkipCodexProbe -NoOpen:$NoOpen -OpenFallbackBrowser:$OpenFallbackBrowser
