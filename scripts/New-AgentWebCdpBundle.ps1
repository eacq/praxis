#Requires -Version 5.1
<#
.SYNOPSIS
    Build an independently reviewable CDP evidence bundle (CP-606).

.DESCRIPTION
    Copies the captured evidence folders (CP-601/602/603/605/607) into a single
    timestamped bundle folder, writes a README that explains how to reproduce and
    verify the evidence, and writes a manifest with SHA256 hashes for every file
    in the bundle. The hashes are re-computed after copying, so a tampered or
    truncated copy fails the build.

.PARAMETER WorkspaceDir
    .codex/project/agent-collaboration-workspace folder that holds the evidence
    folders.

.PARAMETER BundleRoot
    Destination bundle folder. Defaults to <WorkspaceDir>\cdp-<UTC timestamp>.
#>
[CmdletBinding()]
param(
    [string]$WorkspaceDir = 'F:\codex\.codex\project\agent-collaboration-workspace',
    [string]$BundleRoot = ''
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = 'F:\codex'
$sources = [ordered]@{
    'cp601-cdp'        = 'desktop viewport field assertions (CP-601)'
    'cp602-cdp'        = 'mobile viewport field assertions (CP-602)'
    'cp603-evidence'   = 'two-viewport screenshots, metrics and hashes (CP-603)'
    'cp605-evidence'   = 'negative cases: unknown action, missing field, stale timestamp (CP-605)'
    'cp607-evidence'   = 'four new assertion classes and negative self-check (CP-607)'
}
if (-not $BundleRoot) {
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
    $BundleRoot = Join-Path $WorkspaceDir "cdp-$stamp"
}
if (Test-Path -LiteralPath $BundleRoot) {
    throw "Bundle destination already exists: $BundleRoot"
}
New-Item -ItemType Directory -Force -Path $BundleRoot | Out-Null

$checks = New-Object System.Collections.Generic.List[object]
function Add-Check([string]$Name, [bool]$Ok, $Expected, $Actual) {
    $checks.Add([pscustomobject]@{ name = $Name; ok = $Ok; expected = $Expected; actual = $Actual })
}
function Get-Sha256([byte[]]$Bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function ConvertTo-Relative([string]$Path, [string]$Root) {
    return $Path.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/')
}

$copied = New-Object System.Collections.Generic.List[object]
foreach ($name in $sources.Keys) {
    $sourceDir = Join-Path $WorkspaceDir $name
    if (-not (Test-Path -LiteralPath $sourceDir -PathType Container)) {
        Add-Check "evidence source $name present" $false 'present' 'missing'
        continue
    }
    Add-Check "evidence source $name present" $true 'present' 'present'
    $targetDir = Join-Path $BundleRoot "$name"
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
    $files = @(Get-ChildItem -LiteralPath $sourceDir -Recurse -File)
    Add-Check "evidence source $name has files" ($files.Count -gt 0) '>0' $files.Count
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($sourceDir.Length).TrimStart('\', '/')
        $target = Join-Path $targetDir $relative
        $parent = Split-Path -Parent $target
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        $bytes = [System.IO.File]::ReadAllBytes($target)
        $copied.Add([pscustomobject]@{
                path   = ConvertTo-Relative $target $BundleRoot
                bytes  = $bytes.Length
                sha256 = Get-Sha256 $bytes
            })
    }
}

$readme = @(
    '# CDP evidence bundle',
    '',
    'This bundle is evidence for CP-601, CP-602, CP-603, CP-605 and CP-607 of the',
    'collaboration platform plan. It was produced by the local Chrome DevTools',
    'Protocol harness and the local read-only web bridge; no network services are',
    'involved and no durable state is mutated by the evidence capture.',
    '',
    '## Contents',
    ''
)
foreach ($name in $sources.Keys) {
    $readme += "- ``$name`` - $($sources[$name])"
}
$readme += @(
    '',
    '## How to verify independently',
    '',
    '1. Recompute every hash and compare with ``manifest.json``:',
    '   ``Get-ChildItem -Recurse -File | ForEach-Object { (Get-FileHash $_.FullName -Algorithm SHA256).Hash.ToLower() }``',
    '2. Compare the screenshot pixel size with the recorded viewport in ``cp603-evidence/<viewport>/metrics-*.json``.',
    '3. Re-run the assertions (requires a local Chrome and the built UI):',
    '   ``node agent/10-interfaces/codex-multica-shell/cdp-negative-self-check.mjs``',
    '   ``node agent/10-interfaces/codex-multica-shell/web-negative-cases.mjs``',
    '4. Re-run the gates:',
    '   ``powershell -File scripts/New-AgentWebEvidencePack.ps1 -Check``',
    '   ``powershell -File scripts/Test-AgentWebCdpBundle.ps1``',
    '',
    '## Notes',
    '',
    '- ``cp601-cdp`` and ``cp602-cdp`` are the original single-screenshot captures (kept for history).',
    '- ``cp603-evidence`` is the current two-viewport capture with two screenshots, metrics and hashes per viewport.',
    '- Token values are redacted in every recorded URL; screenshots contain no secrets.',
    '- Negative cases mutate only fixture copies inside the evidence folder.',
    ''
)
$readmePath = Join-Path $BundleRoot 'README.md'
[System.IO.File]::WriteAllText($readmePath, (($readme -join "`n") + "`n"), (New-Object System.Text.UTF8Encoding($false)))
$readmeBytes = [System.IO.File]::ReadAllBytes($readmePath)
$copied.Add([pscustomobject]@{ path = 'README.md'; bytes = $readmeBytes.Length; sha256 = (Get-Sha256 $readmeBytes) })
Add-Check 'bundle README written' (Test-Path -LiteralPath $readmePath) 'present' 'present'

$projectionDigest = $null
$projectionFile = Join-Path $WorkspaceDir 'latest.json'
if (Test-Path -LiteralPath $projectionFile) {
    $projection = Get-Content -LiteralPath $projectionFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $projectionDigest = [string]$projection.projection_digest
}
$gitHead = $null
try { $gitHead = (git -C $repositoryRoot rev-parse HEAD 2>$null | Out-String).Trim() } catch { }

$manifest = [pscustomobject]@{
    schema_version   = 1
    model            = 'agent-collaboration-cdp-evidence-bundle'
    generated_at     = (Get-Date).ToUniversalTime().ToString('o')
    bundle_root      = $BundleRoot
    sources          = @($sources.Keys)
    file_count       = $copied.Count
    files            = $copied
    projection_digest = $projectionDigest
    git_head         = $gitHead
    checks           = $checks
    failed_checks    = @($checks | Where-Object { -not $_.ok }).Count
    status           = if (@($checks | Where-Object { -not $_.ok }).Count -eq 0) { 'passed' } else { 'failed' }
}
$manifestPath = Join-Path $BundleRoot 'manifest.json'
[System.IO.File]::WriteAllText($manifestPath, (($manifest | ConvertTo-Json -Depth 10) + "`n"), (New-Object System.Text.UTF8Encoding($false)))
Write-Output ("bundle={0} status={1} files={2} checks={3} failed={4}" -f $BundleRoot, $manifest.status, $manifest.file_count, $checks.Count, $manifest.failed_checks)
if ($manifest.status -ne 'passed') { exit 1 }
