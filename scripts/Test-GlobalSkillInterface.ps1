# Uses two synthetic owners. Neither the installer nor the user's configuration is invoked.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$base = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$fixture = & (Join-Path $PSScriptRoot 'Resolve-CodexRunRoot.ps1') -ArchitectureRoot $base -Kind tmp -ChildPath ('interface-test-' + [guid]::NewGuid().ToString('N')) -Create
$fixture = (Resolve-Path -LiteralPath $fixture).Path
$prefix = $fixture.TrimEnd('\') + '\'
$links = [Collections.Generic.List[string]]::new()
function Add-TestLink([string]$Path,[string]$Target) {
    foreach ($p in $Path,$Target) {
        if (-not [IO.Path]::GetFullPath($p).StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) {
            throw 'Test link escaped fixture.'
        }
    }
    $null = New-Item -ItemType Junction -Path $Path -Target $Target
    $links.Add($Path)
}
$passed = [Collections.Generic.List[string]]::new()
function Test-Layout([string]$Label,[string]$ProfileRoot,[string]$Selected,[string]$Expected) {
    try { $result = (& $probe -CodexHome $Selected -UserHome $ProfileRoot).kind }
    catch { $result = $_.Exception.Message }
    if ($result -notlike $Expected) { throw "$Label expected $Expected, got $result" }
    $passed.Add($Label)
}
try {
    $probe = Join-Path $fixture 'scripts\Get-GlobalSkillInterface.ps1'
    $profileDir = Join-Path $fixture 'user'
    $homeDir = Join-Path $fixture 'codex-home'
    $default = Join-Path $profileDir '.codex'
    $source = Join-Path $fixture 'skills'
    foreach ($child in 'scripts','codex-home\skills\.system','skills\alpha','skills\beta','user\.agents','other','sandbox\skills','wrong\.agents','shadow\.agents\skills\alpha') {
        $null = New-Item -ItemType Directory -Path (Join-Path $fixture $child) -Force
    }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Get-GlobalSkillInterface.ps1') -Destination $probe
    foreach ($name in 'alpha','beta') {
        Set-Content -LiteralPath (Join-Path $source "$name\SKILL.md") -Value $name -Encoding ASCII
    }
    Set-Content -LiteralPath (Join-Path $fixture 'module-registry.json') -Value '{"modules":[{"name":"alpha","status":"active"},{"name":"beta","status":"active"}]}' -Encoding ASCII
    Add-TestLink $default $homeDir
    Test-Layout 'classic home' $profileDir $default 'owner-junctions'
    Add-TestLink (Join-Path $profileDir '.agents\skills') $source
    Test-Layout 'profile root' $profileDir $default 'source-junction'
    Test-Layout 'resolved home' $profileDir $homeDir 'source-junction'
    Test-Layout 'custom home' $profileDir (Join-Path $fixture 'sandbox') 'owner-junctions'
    # Use only this fixture's files, even if a preview ever writes unexpectedly.
    $installer = Join-Path $fixture 'scripts\install-global.ps1'
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'install-global.ps1') -Destination $installer
    $null = New-Item -ItemType Directory -Path (Join-Path $fixture 'config')
    Set-Content -LiteralPath (Join-Path $fixture 'config\global-AGENTS.md') -Value 'fixture' -Encoding ASCII
    $sandbox = Join-Path $fixture 'sandbox'
    $stale = Join-Path $sandbox 'skills\retired'
    Add-TestLink $stale (Join-Path $fixture 'other')
    $preview = @(& $installer -CodexHome $sandbox -Mode Junction -WhatIf 6>&1 | ForEach-Object { "$_" })
    if (($preview -join ' ') -notmatch 'Preview only' -or ($preview -join ' ') -match 'skills installed|interfaces verified' -or
        -not (Test-Path -LiteralPath $stale) -or (Test-Path -LiteralPath (Join-Path $sandbox 'AGENTS.md')) -or
        @(Get-ChildItem -LiteralPath (Join-Path $sandbox 'skills') -Force).Count -ne 1) {
        throw 'Preview wrote files or reported an installation.'
    }
    $passed.Add('preview preserves stale and reports no change')
    $bad = Join-Path $fixture 'wrong'
    Add-TestLink (Join-Path $bad '.agents\skills') (Join-Path $fixture 'other')
    Test-Layout 'wrong root' $bad (Join-Path $bad '.codex') 'Unexpected user skill root*'
    $shadow = Join-Path $fixture 'shadow'
    Test-Layout 'name collision' $shadow (Join-Path $shadow '.codex') 'An owner*shadow*'
    Add-TestLink (Join-Path $homeDir 'skills\alpha') (Join-Path $source 'alpha')
    Test-Layout 'mixed roots' $profileDir $homeDir 'Duplicate or stale*'
    Set-Content -LiteralPath (Join-Path $fixture 'module-registry.json') -Value '{"modules":[{"name":"beta","status":"active"}]}' -Encoding ASCII
    Test-Layout 'registry mismatch' $profileDir $homeDir 'Active module names*'
    [pscustomobject]@{status='passed';cases=$passed.ToArray()} | ConvertTo-Json -Compress
} finally {
    foreach ($linkPath in $links) {
        $item = Get-Item -LiteralPath $linkPath -Force
        if (-not $item.FullName.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or $item.LinkType -ne 'Junction' -or
            -not ([string]$item.Target).StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { throw 'Unexpected test link.' }
        [IO.Directory]::Delete($item.FullName,$false)
    }
    if ((Split-Path $fixture -Leaf) -notmatch '^interface-test-[a-f0-9]{32}$' -or (Get-Item -LiteralPath $fixture -Force).LinkType -or
        @(Get-ChildItem -LiteralPath $fixture -Recurse -Force | Where-Object { $_.LinkType }).Count) { throw 'Unexpected fixture path.' }
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
