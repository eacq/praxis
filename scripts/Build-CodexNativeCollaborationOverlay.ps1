[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$ApplyUpdate,
    [switch]$ForceRebuild
)

$ErrorActionPreference = 'Stop'

function Get-FileSha256 {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $getFileHash = Get-Command -Name Get-FileHash -ErrorAction SilentlyContinue
    if ($null -ne $getFileHash) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            return ([System.BitConverter]::ToString($sha256.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
        }
        finally {
            $stream.Dispose()
        }
    }
    finally {
        $sha256.Dispose()
    }
}
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$configPath = Join-Path $root 'config\codex-native-collaboration-overlay.json'
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json

function Set-AsarIntegrityFuseDisabled {
    param([string]$ChromeDllPath)
    $bytes = [IO.File]::ReadAllBytes($ChromeDllPath)
    $needle = [Text.Encoding]::ASCII.GetBytes('dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX')
    $idx = -1
    for ($i = 0; $i -le ($bytes.Length - $needle.Length); $i++) {
        $hit = $true
        for ($j = 0; $j -lt $needle.Length; $j++) { if ($bytes[$i + $j] -ne $needle[$j]) { $hit = $false; break } }
        if ($hit) { $idx = $i; break }
    }
    if ($idx -lt 0) { throw "ASAR integrity fuse sentinel not found in $ChromeDllPath" }
    $wire = $idx + $needle.Length
    $version = $bytes[$wire]
    $count = $bytes[$wire + 1]
    if ($version -ne 1) { throw "Unexpected ASAR fuse wire version $version" }
    if ($count -lt 5) { throw "ASAR fuse wire is too short ($count)" }
    $target = $wire + 2 + 4
    $current = [char]$bytes[$target]
    if ($current -eq '1') {
        $bytes[$target] = [byte][char]'0'
        [IO.File]::WriteAllBytes($ChromeDllPath, $bytes)
        return [pscustomobject][ordered]@{ patched = $true; already_disabled = $false; fuse_count = [int]$count }
    }
    if ($current -eq '0') {
        return [pscustomobject][ordered]@{ patched = $false; already_disabled = $true; fuse_count = [int]$count }
    }
    throw "Unexpected ASAR integrity fuse byte '$current'"
}


$candidates = @(Get-AppxPackage -Name ([string]$config.package_name) | Sort-Object -Property @{ Expression = { [version]$_.Version } } -Descending)
if ($candidates.Count -eq 0) { throw "No installed package matches $($config.package_name)." }
$package = $candidates[0]
$packageVersion = [string]$package.Version
$sourceApp = Join-Path $package.InstallLocation 'app'
$sourceAsar = Join-Path $sourceApp 'resources\app.asar'
if (-not (Test-Path -LiteralPath $sourceAsar -PathType Leaf)) { throw "Installed package has no app.asar: $sourceAsar" }
$sourceHash = Get-FileSha256 -Path $sourceAsar
$upstreamChanged = ([string]$config.package_version -ne $packageVersion) -or ([string]$config.source_asar_sha256 -ne $sourceHash)

$prefix = if ($config.PSObject.Properties['overlay_revision_prefix']) { [string]$config.overlay_revision_prefix } else { 'v1.85-native-' }
$majorMinor = ($packageVersion -replace '^(\d+)\.(\d+)\..*$', '$1.$2')
$revision = "$prefix$majorMinor-reanchor"
$hash8 = $sourceHash.Substring(0, 8)
$releaseDirectoryName = "$packageVersion-$hash8-overlay-$revision"
$release = Join-Path ([string]$config.release_root) $releaseDirectoryName
$manifestPath = Join-Path $release 'overlay-manifest.json'
$bridgeConfigPath = Join-Path $release 'bridge-config.json'
$targetApp = Join-Path $release 'app'
$targetAsar = Join-Path $targetApp 'resources\app.asar'
$anchorsPath = if ($config.PSObject.Properties['anchor_store']) { Join-Path $root ([string]$config.anchor_store) } else { Join-Path $root 'config\codex-native-collaboration-overlay-anchors.json' }

if (Test-Path -LiteralPath $manifestPath -PathType Leaf) {
    $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
    $targetHash = if (Test-Path -LiteralPath $targetAsar -PathType Leaf) { Get-FileSha256 -Path $targetAsar } else { '' }
    if (-not $ForceRebuild -and $targetHash -eq [string]$manifest.overlayAsarSha256 -and (Test-Path -LiteralPath (Join-Path $targetApp 'codex.exe') -PathType Leaf)) {
        $existingChrome = Join-Path $targetApp 'chrome.dll'
        $existingFuse = Set-AsarIntegrityFuseDisabled -ChromeDllPath $existingChrome
        [pscustomobject][ordered]@{ status = 'already-built'; release = $release; package_version = $packageVersion; upstream_changed = $upstreamChanged; native_route = [string]$config.native_route; overlay_asar_sha256 = $targetHash; fuse_already_disabled = [bool]$existingFuse.already_disabled } | ConvertTo-Json -Depth 4
        return
    }
    if (-not $ForceRebuild) { throw 'A partial or mismatched release already exists. Pass -ForceRebuild to replace it.' }
    Remove-Item -LiteralPath $release -Recurse -Force
}

New-Item -ItemType Directory -Path (Split-Path -Parent $targetAsar) -Force | Out-Null
$builder = Join-Path $root 'agent\10-interfaces\codex-native-collaboration-shell\overlay-builder.mjs'
$workRoot = Join-Path $root '.runtime\tmp'
& node $builder --sourceAsar $sourceAsar --outputAsar $targetAsar --manifestPath $manifestPath --configPath $bridgeConfigPath --anchorsPath $anchorsPath --packageVersion $packageVersion --appVersion $packageVersion --workRoot $workRoot | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Overlay builder failed with exit code $LASTEXITCODE." }

& robocopy $sourceApp $targetApp /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /XF app.asar /NP /NFL /NDL /NJH /NJS | Out-Null
$copyCode = $LASTEXITCODE
if ($copyCode -ge 8) { throw "Runtime copy failed with robocopy exit code $copyCode." }
$global:LASTEXITCODE = 0

$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$targetHash = (Get-FileHash -LiteralPath $targetAsar -Algorithm SHA256).Hash.ToLowerInvariant()
if ($targetHash -ne [string]$manifest.overlayAsarSha256) { throw 'Overlay ASAR changed after the runtime copy.' }

$chromeDll = Join-Path $targetApp 'chrome.dll'

$fuseState = Set-AsarIntegrityFuseDisabled -ChromeDllPath $chromeDll
Write-Verbose ("ASAR integrity fuse disabled for {0}" -f $chromeDll)

if ($ApplyUpdate) {
    $config.package_version = $packageVersion
    $config.package_full_name = [string]$package.PackageFullName
    $config.app_version = $packageVersion
    $config.source_asar_sha256 = $sourceHash
    $config.release_directory_name = $releaseDirectoryName
    $config.overlay_revision = $revision
    $json = $config | ConvertTo-Json -Depth 8
    [IO.File]::WriteAllText($configPath, $json + "`n", (New-Object System.Text.UTF8Encoding($false)))
}

[pscustomobject][ordered]@{
    status = 'built'
    release = $release
    package_version = $packageVersion
    package_full_name = [string]$package.PackageFullName
    upstream_changed = $upstreamChanged
    release_directory = $releaseDirectoryName
    overlay_revision = $revision
    native_route = [string]$config.native_route
    source_asar_sha256 = $sourceHash
    overlay_asar_sha256 = $targetHash
    fuse_patched = [bool]$fuseState.patched
    anchors = $anchorsPath
    config_updated = [bool]$ApplyUpdate
    official_package_modified = $false
} | ConvertTo-Json -Depth 4
