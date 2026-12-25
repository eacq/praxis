[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Root,
    [string]$OutputPath,
    [string[]]$ManagedRoots = @('00-inbox'),
    [switch]$OnlyUntracked
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'OrganizationPaths.ps1')
$root = (Resolve-Path -LiteralPath $Root).Path
Assert-OrganizationNoLink $root
$prefix = $root.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
$untracked = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
if ($OnlyUntracked) {
    $names = @(& git --no-optional-locks -C $root -c core.quotePath=false ls-files --others --exclude-standard 2>$null)
    if ($LASTEXITCODE) { throw 'Git untracked inventory unavailable.' }
    foreach ($path in $names) { if ($path) { [void]$untracked.Add(([string]$path).Replace('/','\')) } }
}
$files = @(foreach ($scope in $ManagedRoots) {
    $managed = if ($scope -eq '.') { $root } else { Resolve-OrganizationChild $root $scope }
    if (-not [IO.Directory]::Exists($managed)) { continue }
    $zone = $managed.Substring($root.Length).Trim('\','/') -split '[\\/]'
    if ($zone[0] -in @('10-active','20-reference','30-output','40-archive')) { continue }
    Get-OrganizationFiles $managed -SkipBuckets:($managed -eq $root)
})
$assigned = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$rows = @(foreach ($file in @($files | Sort-Object -Property FullName -Unique)) {
    $source = $file.FullName.Substring($prefix.Length)
    if ($OnlyUntracked -and -not $untracked.Contains($source.Replace('/','\'))) { continue }
    $bucket = if ($file.Extension -in '.md','.pdf','.docx','.txt') { '20-reference' }
        elseif ($file.Extension -in '.png','.jpg','.jpeg','.svg','.mmd') { '30-output/assets' }
        elseif ($file.Extension -in '.zip','.7z','.bak') { '40-archive' }
        else { '00-inbox' }
    $suffix = $source -replace '^00-inbox[\\/]',''
    $target = Join-Path $bucket $suffix
    if ($source -eq $target) { continue }
    $stem = $target.Substring(0,$target.Length - $file.Extension.Length)
    $counter = 0
    while ((Test-Path -LiteralPath (Join-Path $root $target)) -or -not $assigned.Add($target)) {
        $counter++
        $target = "$stem-$counter" + $file.Extension
    }
    [ordered]@{source=$source;proposed=$target;reason='extension-and-lifecycle';privacy='uninspected-metadata-only'}
})
$plan = [ordered]@{
    schema_version=4; root='user-selected-root'; managed_roots=$ManagedRoots
    candidate_scope=if($OnlyUntracked){'git-untracked'}else{'managed-root-files'}
    items=$rows; generated_at=[DateTime]::UtcNow.ToString('o')
}
if ($OutputPath) {
    $destination = [IO.Path]::GetFullPath($OutputPath)
    if (Test-OrganizationProtected $destination) { throw 'Refusing to write a plan inside a protected path.' }
    Assert-OrganizationNoLink $destination
    if (Test-Path -LiteralPath $destination) { throw 'Plan output already exists.' }
    $stream = [IO.File]::Open($destination,'CreateNew','Write','None')
    try {
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes(($plan | ConvertTo-Json -Depth 5))
        $stream.Write($bytes,0,$bytes.Length)
    } finally { $stream.Dispose() }
}
$plan | ConvertTo-Json -Depth 5
