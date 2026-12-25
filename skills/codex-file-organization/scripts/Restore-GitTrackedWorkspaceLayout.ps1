[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$ScopeScript = (Join-Path $PSScriptRoot 'OrganizationPaths.ps1')
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$manifestPath = Join-Path $root '.codex\project\file-organization-move-manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath)) {
    [pscustomobject]@{ restored=0; removed_relocated_copies=0; result='no-local-move-manifest' } | ConvertTo-Json
    return
}
. $ScopeScript
Assert-OrganizationNoLink $manifestPath
$expectedManifest = Get-OrganizationHash $manifestPath
$manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
if ($manifest.schema_version -ne 2 -or $manifest.state -notin 'prepared','applied','restored' -or -not $manifest.members) {
    throw 'Unverified legacy or invalid move manifest. Retain both locations and recover using a verified backup.'
}
if ($manifest.state -eq 'restored') {
    [pscustomobject]@{ restored=0; removed_relocated_copies=0; result='already-restored' } | ConvertTo-Json
    return
}
$policyPath = Join-Path $root '.codex\project\file-organization.json'
Assert-OrganizationNoLink $policyPath
$policy = [IO.File]::ReadAllText($policyPath) | ConvertFrom-Json
$backup = Get-OrganizationBackupRoot $root $policy
if ($manifest.archive_name -notmatch '^file-organization-backup-[0-9a-f-]+\.zip$') { throw 'Invalid manifest archive name.' }
$archive = Join-Path $backup $manifest.archive_name
Assert-OrganizationNoLink $archive
if ((Get-OrganizationHash $archive) -ne $manifest.archive_sha256) { throw 'Backup changed.' }

# First verify every path, ZIP member and current digest. Do not overwrite any
# newer local edits or replace working copies with a different revision from Git.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
$changes = [Collections.Generic.List[object]]::new()
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$restored = 0
try {
    if ($zip.Entries.Count -ne $manifest.members.Count) { throw 'Incomplete manifest.' }
    foreach ($row in $manifest.members) {
        $source = Resolve-OrganizationChild $root $row.relative
        $dest = Resolve-OrganizationChild $root $row.final
        if (-not $seen.Add($source) -or ($dest -ne $source -and -not $seen.Add($dest))) { throw 'Duplicate manifest path.' }
        if ($source -ne $dest -and $row.final -notmatch '^(00-inbox|20-reference|30-output|40-archive)[\\/]') {
            throw 'Destination outside managed scope.'
        }
        $entry = $zip.GetEntry($row.relative.Replace('\','/'))
        if (-not $entry -or (Get-OrganizationEntryHash $entry) -ne $row.sha256) { throw 'Unverified backup member.' }
        if ($dest -ne $source -and (Test-Path -LiteralPath $dest) -and (Test-Path -LiteralPath $source)) {
            throw 'Restore conflict: both locations exist.'
        }
        $current = if ([IO.File]::Exists($source)) { $source } else { $dest }
        if (-not [IO.File]::Exists($current)) { throw 'Missing local file. Inspect the original ZIP before manual recovery.' }
        $digest = Get-OrganizationHash $current
        if ($digest -ne $row.applied_sha256 -and $digest -ne $row.sha256) { throw 'Current file changed after organization.' }
        if ($current -ne $source -or $digest -ne $row.sha256) {
            $changes.Add(@{source=$source; current=$current; entry=$entry; digest=$digest; original=$row.sha256})
        }
    }
    $affected = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $seen) { [void]$affected.Add($path.Substring($root.TrimEnd('\','/').Length + 1)) }
    Assert-OrganizationUntracked $root $affected
    foreach ($item in $changes) {
        if ((Get-OrganizationHash $item.current) -ne $item.digest) { throw 'Current file changed during restoration.' }
        if ($item.source -ne $item.current) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($item.source))
            [IO.File]::Move($item.current,$item.source)
        }
        if ($item.digest -ne $item.original) {
            $stream = $item.entry.Open()
            $bytes = [IO.MemoryStream]::new()
            try {
                $stream.CopyTo($bytes)
                Set-OrganizationData $item.source $bytes.ToArray() $item.digest
            } finally { $bytes.Dispose(); $stream.Dispose() }
        }
        if ((Get-OrganizationHash $item.source) -ne $item.original) { throw 'Restored bytes do not match backup.' }
        $restored++
    }
} finally { $zip.Dispose() }
$manifest.state = 'restored'
$null = Set-OrganizationManifest $manifestPath $manifest $expectedManifest
[pscustomobject]@{restored=$restored; removed_relocated_copies=0; result='git-tracked-layout-restored'} | ConvertTo-Json
