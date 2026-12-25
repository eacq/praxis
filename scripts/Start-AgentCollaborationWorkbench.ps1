[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidateSet('Web', 'Desktop', 'Both')]
    [string]$Mode = 'Both',
    [ValidateRange(1024, 65535)]
    [int]$Port = 9765,
    [switch]$NoOpen,
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

$webLauncher = Join-Path $root 'scripts\Start-AgentCollaborationWeb.ps1'
$desktopLauncher = Join-Path $root 'scripts\Start-AgentCollaborationDesktop.ps1'
if (-not (Test-Path -LiteralPath $webLauncher -PathType Leaf)) { throw 'Web launcher is missing.' }
if (-not (Test-Path -LiteralPath $desktopLauncher -PathType Leaf)) { throw 'Desktop launcher is missing.' }

$webResult = $null
$desktopResult = $null

if ($Mode -in @('Web', 'Both')) {
    $webArgs = @{ RepositoryRoot = $root; Port = $Port }
    if ($Mode -eq 'Both' -or $NoOpen) { $webArgs['NoOpen'] = $true }
    if ($ValidateOnly) { $webArgs['ValidateOnly'] = $true }
    $webResult = (& $webLauncher @webArgs | ConvertFrom-Json)
}

if ($Mode -in @('Desktop', 'Both')) {
    $desktopArgs = @{ RepositoryRoot = $root }
    if ($ValidateOnly) { $desktopArgs['ValidateOnly'] = $true }
    $desktopResult = (& $desktopLauncher @desktopArgs | ConvertFrom-Json)
}

if ($ValidateOnly) {
    [pscustomobject][ordered]@{
        status = 'validated'
        model = 'agent-collaboration-workbench-launch'
        mode = $Mode
        shared_core = 'agent/10-interfaces/codex-multica-shell/ui'
        shared_backend = 'agent/10-interfaces/codex-multica-shell/web-service.mjs'
        source_of_truth = 'global-experience-agent'
    } | ConvertTo-Json -Depth 5
    return
}

[pscustomobject][ordered]@{
    status = 'started'
    model = 'agent-collaboration-workbench-launch'
    mode = $Mode
    web = $(if ($webResult) { $webResult } else { $null })
    desktop = $(if ($desktopResult) { $desktopResult } else { $null })
    source_of_truth = 'global-experience-agent'
} | ConvertTo-Json -Depth 6
