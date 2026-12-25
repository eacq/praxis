[CmdletBinding(PositionalBinding = $false)]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$launcherPath = Join-Path $root 'scripts\Open-AgentCollaborationWorkspace.ps1'
$skillPath = Join-Path $root 'plugins\agent-collaboration-workspace\skills\agent-collaboration-workspace\SKILL.md'

$launcher = Get-Content -LiteralPath $launcherPath -Raw -Encoding UTF8
$skill = Get-Content -LiteralPath $skillPath -Raw -Encoding UTF8

if ($launcher -notmatch 'if \(\$OpenFallbackBrowser -and -not \$NoOpen\)') {
    throw 'Browser launch is not protected by explicit fallback opt-in.'
}
if ($launcher -notmatch "primary_surface = 'codex-central-content'") {
    throw 'The canonical Codex central surface is not declared.'
}
if ($skill -notmatch 'Never open the workspace in the right-side in-app Browser by default') {
    throw 'The installed skill does not prohibit the right-side browser default.'
}

$result = & $launcherPath -RepositoryRoot $root -SkipCodexProbe | ConvertFrom-Json
if ($result.opened_in_default_browser) { throw 'Default launcher unexpectedly opened a browser.' }
if ($result.primary_surface -ne 'codex-central-content') { throw 'Default launcher did not select the central surface contract.' }
if (-not $result.browser_fallback_requires_explicit_opt_in) { throw 'Explicit browser fallback contract is missing.' }

[pscustomobject][ordered]@{
    status = 'passed'
    default_browser_opened = [bool]$result.opened_in_default_browser
    primary_surface = $result.primary_surface
    primary_route = $result.primary_codex_route
    explicit_fallback_only = [bool]$result.browser_fallback_requires_explicit_opt_in
} | ConvertTo-Json -Depth 4
