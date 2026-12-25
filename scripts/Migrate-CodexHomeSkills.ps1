[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$RepositoryRoot = (Split-Path $PSScriptRoot -Parent),
    [string]$CodexHome = (Join-Path $HOME '.codex'),
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$RepositoryRoot = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$manifestPath = Join-Path $RepositoryRoot 'config\local-skill-consolidation.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$sourceRoot = Join-Path $CodexHome 'skills'
if (-not (Test-Path -LiteralPath $sourceRoot -PathType Container)) { throw "Codex skills root is missing: $sourceRoot" }

function Test-ExcludedPath {
    param([System.IO.FileInfo]$File)
    $relativeParts = $File.FullName.Substring($script:sourceRoot.Length).TrimStart('\').Split([IO.Path]::DirectorySeparatorChar)
    if ($relativeParts | Where-Object { $manifest.exclusions.directories -contains $_ }) { return $true }
    if ($manifest.exclusions.files -contains $File.Name) { return $true }
    if ($manifest.exclusions.extensions -contains $File.Extension) { return $true }
    return $false
}

$packages = @($manifest.packages.psobject.Properties | ForEach-Object {
    [pscustomobject]@{ Name = $_.Name; Owner = [string]$_.Value; Source = Join-Path $sourceRoot $_.Name }
}) | Sort-Object Name
$missing = @($packages | Where-Object { -not (Test-Path -LiteralPath $_.Source -PathType Container) })
$unresolvedMissing = @($missing | Where-Object {
    $destination = Join-Path $RepositoryRoot (Join-Path 'skills' (Join-Path $_.Owner (Join-Path 'subskills' (Join-Path 'imported-codex-home' $_.Name))))
    -not (Test-Path -LiteralPath (Join-Path $destination 'upstream') -PathType Container)
})
if ($unresolvedMissing.Count) { throw "Mapped source packages are missing and have no verified canonical import: $($unresolvedMissing.Name -join ', ')" }
$unexpected = @(Get-ChildItem -LiteralPath $sourceRoot -Directory -Force | Where-Object {
    (Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf) -and -not $_.LinkType -and -not ($manifest.excluded_roots -contains $_.Name) -and -not ($manifest.packages.psobject.Properties.Name -contains $_.Name)
})
if ($unexpected.Count) { throw "Unmapped direct Codex Home skills require an explicit owner decision: $($unexpected.Name -join ', ')" }

$preview = foreach ($package in $packages) {
    $destination = Join-Path $RepositoryRoot (Join-Path 'skills' (Join-Path $package.Owner (Join-Path 'subskills' (Join-Path 'imported-codex-home' $package.Name))))
    if (Test-Path -LiteralPath $package.Source -PathType Container) {
        $fileCount = @(Get-ChildItem -LiteralPath $package.Source -File -Force -Recurse -ErrorAction Stop | Where-Object { -not (Test-ExcludedPath $_) }).Count
        $status = 'ready-to-migrate'
    } else {
        $fileCount = @(Get-ChildItem -LiteralPath (Join-Path $destination 'upstream') -File -Force -Recurse -ErrorAction Stop).Count
        $status = 'already-consolidated'
    }
    [pscustomobject]@{ source = $package.Name; owner = $package.Owner; destination = $destination; eligible_files = $fileCount; status = $status }
}
# -WhatIf must never perform a migration or write a profile.
if (-not $Apply -or $WhatIfPreference) {
    $preview | ConvertTo-Json -Depth 4
    Write-Host 'Preview only. Re-run with -Apply after reviewing the owner map.'
    return
}

$stamp = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$backupRoot = Join-Path $CodexHome (Join-Path 'skill-migration-backups' "global-experience-$stamp")
$profileRoot = Join-Path $CodexHome 'private-skill-config'
$profilePath = Join-Path $profileRoot 'global-experience-skill-migration.json'
New-Item -ItemType Directory -Path $backupRoot, $profileRoot -Force | Out-Null
$discovery = Join-Path $RepositoryRoot 'skills\codex-skill-packaging\scripts\skill_discovery.py'
$python = if ($env:CODEX_PYTHON) { $env:CODEX_PYTHON } else { 'python' }
$results = @()
foreach ($package in $packages) {
    $destination = Join-Path $RepositoryRoot (Join-Path 'skills' (Join-Path $package.Owner (Join-Path 'subskills' (Join-Path 'imported-codex-home' $package.Name))))
    $upstream = Join-Path $destination 'upstream'
    if (-not (Test-Path -LiteralPath $package.Source -PathType Container)) {
        $results += [pscustomobject]@{ source = $package.Name; owner = $package.Owner; destination = $destination.Substring($RepositoryRoot.Length).TrimStart('\\'); backup = $null; copied_files = @(Get-ChildItem -LiteralPath $upstream -File -Force -Recurse).Count; portable_config_files = @(); status = 'already-consolidated' }
        continue
    }
    if ($package.Name -cnotmatch '^[a-z0-9-]+$' -or $package.Owner -cnotmatch '^codex-[a-z0-9-]+$' -or
        (Get-Item -LiteralPath $package.Source -Force).LinkType -or
        (Get-Item -LiteralPath $backupRoot -Force).LinkType) { throw 'Unexpected migration scope.' }
    if (-not $PSCmdlet.ShouldProcess($package.Source, 'Verify import and back up this local skill')) { continue }
    $allFiles = Get-ChildItem -LiteralPath $package.Source -File -Force -Recurse -ErrorAction Stop
    if (@($allFiles | Where-Object LinkType).Count) { throw 'Linked import sources require review.' }
    $eligible = @($allFiles | Where-Object { -not (Test-ExcludedPath $_) })
    $destinationExisted = Test-Path -LiteralPath $destination -PathType Container
    if ($destinationExisted) {
        if (-not (Test-Path -LiteralPath $upstream -PathType Container)) {
            throw "Refusing to overwrite an existing imported package without an upstream payload: $destination"
        }
        $sourceManifest = @($eligible | ForEach-Object {
            $relative = $_.FullName.Substring($package.Source.Length).TrimStart('\\')
            "$relative|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
        } | Sort-Object)
        $targetManifest = @(Get-ChildItem -LiteralPath $upstream -File -Force -Recurse | ForEach-Object {
            $relative = $_.FullName.Substring($upstream.Length).TrimStart('\\')
            "$relative|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
        } | Sort-Object)
        $manifestDiff = Compare-Object -ReferenceObject $sourceManifest -DifferenceObject $targetManifest
        if ($manifestDiff -and @($manifestDiff | Where-Object { $_.InputObject -cnotmatch '^agents[\\/]openai\.yaml\|[A-Fa-f0-9]{64}$' }).Count -eq 0) {
            & $python -B -I -X utf8 $discovery --match-interface (Join-Path $package.Source 'agents/openai.yaml') (Join-Path $upstream 'agents/openai.yaml')
            if ($LASTEXITCODE -eq 0) { $manifestDiff = $null }
        }
        if ($manifestDiff) {
            throw "Existing imported package differs from the direct source; refusing to merge: $destination"
        }
        # A generated policy file is a local setting, not an additional source.
        $copiedFiles = $sourceManifest.Count
        Write-Host "Reusing verified existing import for $($package.Name): $destination"
    } else {
        New-Item -ItemType Directory -Path $upstream -Force | Out-Null
        foreach ($file in $eligible) {
            $relative = $file.FullName.Substring($package.Source.Length).TrimStart('\\')
            $target = Join-Path $upstream $relative
            New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $target -Force
        }
        $copiedFiles = @(Get-ChildItem -LiteralPath $upstream -File -Force -Recurse).Count
    }
    if ($copiedFiles -ne $eligible.Count) { throw "Copy verification failed for $($package.Name): expected $($eligible.Count), copied $copiedFiles" }
    $configFiles = @($eligible | Where-Object { $_.Name -match '(^|\.)(config|settings|env)(\.|$)' -or $_.Extension -in '.toml','.ini','.yaml','.yml','.json' } | ForEach-Object { $_.FullName.Substring($package.Source.Length).TrimStart('\\') })
    $wrapper = @"
---
name: imported-$($package.Name)
description: Codex Home import '$($package.Name)'; use through $($package.Owner), never as a top-level entry.
---

# Imported Codex Home Package: $($package.Name)

**Owner:** $($package.Owner)

**Invocation:** owner-routed internal subskill. Open [the local owner](../../../SKILL.md) first.

Apply the [import rules](../../../../codex-skill-packaging/references/subskill-contract.md#imported-material)
before reading [upstream material](upstream/SKILL.md). Respect owner limits
and private configuration. A package supplies no authority.
"@
    if (-not (Test-Path -LiteralPath (Join-Path $destination 'SKILL.md') -PathType Leaf)) {
        [IO.File]::WriteAllText((Join-Path $destination 'SKILL.md'), ($wrapper + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    }
    & $python -B -I -X utf8 $discovery --sync-import $package.Name | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Cannot verify discovery for $($package.Name). Source preserved." }
    $backup = [IO.Path]::GetFullPath((Join-Path $backupRoot $package.Name))
    if ((Split-Path -Parent $backup) -ne (Resolve-Path -LiteralPath $backupRoot).Path -or
        (Split-Path -Parent (Resolve-Path -LiteralPath $package.Source).Path) -ne (Resolve-Path -LiteralPath $sourceRoot).Path -or
        (Test-Path -LiteralPath $backup)) { throw 'Invalid or occupied migration backup path.' }
    Move-Item -LiteralPath $package.Source -Destination $backup
    $status = if ($destinationExisted) { 'moved-existing-verified-import' } else { 'migrated' }
    $results += [pscustomobject]@{ source = $package.Name; owner = $package.Owner; destination = $destination.Substring($RepositoryRoot.Length).TrimStart('\\'); backup = $backup; copied_files = $copiedFiles; portable_config_files = $configFiles; status = $status }
}
$profile = [pscustomobject]@{
    schema_version = 1
    created_at = (Get-Date).ToUniversalTime().ToString('o')
    purpose = 'Non-secret local migration record for canonical global skill consolidation.'
    backup_root = $backupRoot
    entries = $results | Select-Object source, owner, destination, backup, portable_config_files, status
    excluded = $manifest.exclusions
    secret_policy = 'No values from credentials, tokens, cookies, .env files, certificates, or private endpoints are copied or recorded.'
}
[IO.File]::WriteAllText($profilePath, (($profile | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
Write-Host "Migrated $($results.Count) direct Codex Home skills into canonical owner subskills. Backup: $backupRoot"
Write-Host "Wrote non-secret local configuration migration profile: $profilePath"
