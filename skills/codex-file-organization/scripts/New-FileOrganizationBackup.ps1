[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Root,
    [Parameter(Mandatory=$true)][string]$BackupRoot,
    [string[]]$RelativePaths = @(),
    [switch]$Apply,
    [switch]$IncludeInventory
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'OrganizationPaths.ps1')
$source = (Resolve-Path -LiteralPath $Root).Path
$backup = [IO.Path]::GetFullPath($BackupRoot).TrimEnd('\','/')
$prefix = $source.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
if ($backup -eq $source -or $backup.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) {
    throw 'BackupRoot must be outside the selected root.'
}
Assert-OrganizationNoLink $source
Assert-OrganizationNoLink $backup
$selected = $PSBoundParameters.ContainsKey('RelativePaths')
if ($selected -and -not $RelativePaths.Count) { throw 'Select at least one backup candidate.' }
$stamp = (Get-Date -Format 'yyyyMMdd-HHmmss-fffffff') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
$label = 'file-organization-backup-' + $stamp
$manifest = [ordered]@{
    schema_version=2; source='user-selected-root'; file_count=0; total_bytes=0; protected_paths_excluded=$true
    backup_root=if ($Apply) { 'user-selected-backup-root' } else { 'not-created' }
    apply_performed=$false; created_at=[DateTime]::UtcNow.ToString('o')
}

# A history bundle cannot restore uncommitted working files. Use it only for an
# explicitly full, clean repository, never to back up a set selected for moving.
if ($Apply -and -not $selected -and -not $IncludeInventory -and (Test-Path -LiteralPath (Join-Path $source '.git'))) {
    $tracked = @(& git --no-optional-locks -C $source -c core.quotePath=false ls-files --cached)
    if ($LASTEXITCODE) { throw 'Git inventory failed.' }
    if ($tracked.Count -gt 1000 -and -not @($tracked | Where-Object { Test-OrganizationProtected $_ }).Count) {
        $dirty = @(& git --no-optional-locks -C $source status --porcelain=v1 --untracked-files=all --ignored)
        if ($LASTEXITCODE) { throw 'Git state unavailable.' }
        if (-not $dirty.Count) {
            [void][IO.Directory]::CreateDirectory($backup)
            $bundle = Join-Path $backup ($label + '.bundle')
            & git -C $source bundle create $bundle HEAD
            if ($LASTEXITCODE) { throw 'Git bundle backup failed.' }
            $tip = & git -C $source rev-parse HEAD
            $refs = @(& git -C $source bundle list-heads $bundle)
            if ($LASTEXITCODE -or "$tip HEAD" -notin $refs) { throw 'Bundle verification failed.' }
            $manifest.file_count = $tracked.Count
            $manifest.total_bytes = $null
            $manifest.backup_type = 'git-bundle'
            $manifest.scope = 'committed-head-with-history'
            $manifest.file_inventory = 'git-ls-files-cached-fast-path'
            $manifest.archive_sha256 = Get-OrganizationHash $bundle
            $manifest.apply_performed = $true
            $manifest | ConvertTo-Json -Depth 4
            return
        }
    }
}
$files = @(if ($selected) {
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $RelativePaths) {
        $path = Resolve-OrganizationChild $source $name
        if (-not [IO.File]::Exists($path)) { throw "Backup candidate is missing: $name" }
        if ($seen.Add($path)) { Get-Item -LiteralPath $path -Force }
    }
} else { Get-OrganizationFiles $source })
$manifest.file_count = $files.Count
$manifest.total_bytes = [long](($files | Measure-Object -Property Length -Sum).Sum)
if ($Apply) {
    if (-not $files.Count) { throw 'No files in the authorized backup scope.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [void][IO.Directory]::CreateDirectory($backup)
    $archive = Join-Path $backup ($label + '.zip')
    $partial = $archive + '.partial'
    $digests = @{}
    try {
        $zip = [IO.Compression.ZipFile]::Open($partial, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($file in $files) {
                $relative = $file.FullName.Substring($prefix.Length).Replace('\','/')
                $digests[$relative] = Get-OrganizationHash $file.FullName
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.FullName, $relative)
            }
        } finally { $zip.Dispose() }
        $test = [IO.Compression.ZipFile]::OpenRead($partial)
        try {
            if ($test.Entries.Count -ne $digests.Count) { throw 'Incomplete backup inventory.' }
            foreach ($entry in $test.Entries) {
                if ((Get-OrganizationEntryHash $entry) -ne $digests[$entry.FullName]) { throw 'Backup member changed.' }
            }
        } finally { $test.Dispose() }
        [IO.File]::Move($partial,$archive)
    } finally {
        if ([IO.File]::Exists($partial)) { [IO.File]::Delete($partial) }
    }
    $manifest.backup_type = 'zip'
    $manifest.archive_name = [IO.Path]::GetFileName($archive)
    $manifest.archive_sha256 = Get-OrganizationHash $archive
    $manifest.apply_performed = $true
    if ($IncludeInventory) { $manifest.members = @($digests.Keys | Sort-Object | ForEach-Object { @{relative=$_;sha256=$digests[$_]} }) }
}
$manifest | ConvertTo-Json -Depth 5
