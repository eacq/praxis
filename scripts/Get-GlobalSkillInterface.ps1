# Read-only. A custom validation home must never inherit the user's skill links.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CodexHome,
    [string]$UserHome = $HOME
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$source = Join-Path $root 'skills'
$owners = @(Get-ChildItem -LiteralPath $source -Directory | Where-Object {
    Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf
})
$registry = Get-Content -LiteralPath (Join-Path $root 'module-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$active = @($registry.modules | Where-Object { $_.status -eq 'active' } | ForEach-Object { $_.Name })
if (-not $owners.Count -or -not $active.Count -or (Compare-Object $active @($owners.Name))) {
    throw 'Active module names and canonical skill directories differ.'
}

function Get-InterfacePath([string]$Path) {
    $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path).TrimEnd('\')
}
$defaultHome = Join-Path $UserHome '.codex'
$selected = Get-InterfacePath $CodexHome
$activeHome = $selected -ieq (Get-InterfacePath $defaultHome)
if (-not $activeHome -and (Test-Path -LiteralPath $defaultHome -PathType Container)) {
    $homeItem = Get-Item -LiteralPath $defaultHome -Force
    $activeHome = $homeItem.LinkType -eq 'Junction' -and $selected -ieq ([string]$homeItem.Target).TrimEnd('\')
}
$profileSkills = Join-Path $UserHome '.agents\skills'
$legacy = Join-Path $selected 'skills'
$kind = 'owner-junctions'
if ($activeHome -and (Test-Path -LiteralPath $profileSkills -PathType Container)) {
    $link = Get-Item -LiteralPath $profileSkills -Force
    if ($link.LinkType) {
        if ($link.LinkType -ne 'Junction' -or ([string]$link.Target).TrimEnd('\') -ine $source.TrimEnd('\')) {
            throw 'Unexpected user skill root. Check the .agents\skills junction target.'
        }
        $kind = 'source-junction'
    } elseif (@(Get-ChildItem -LiteralPath $profileSkills -Force | Where-Object { $_.Name -in $active }).Count) {
        throw 'An owner in .agents\skills could shadow the Codex Home interface.'
    }
}
if (Test-Path -LiteralPath $legacy) {
    $legacyItem = Get-Item -LiteralPath $legacy -Force
    if ($legacyItem.LinkType -or -not $legacyItem.PSIsContainer) {
        throw 'Expected a regular Codex Home skills directory.'
    }
    if ($kind -eq 'source-junction' -and @(Get-ChildItem -LiteralPath $legacy -Force | Where-Object {
        $_.Name -in $active -or $_.LinkType -eq 'Junction'
    }).Count) {
        throw 'Duplicate or stale Codex Home interfaces alongside the user skill root.'
    }
}
[pscustomobject]@{
    kind = $kind
    owners = $owners
    interface_root = if ($kind -eq 'source-junction') { $profileSkills } else { $legacy }
}
