[CmdletBinding(SupportsShouldProcess = $true, PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$configPath = Join-Path $root 'config\codex-native-collaboration-overlay.json'
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
$releaseRoot = [System.IO.Path]::GetFullPath([string]$config.release_root).TrimEnd('\')
$expectedRoot = [System.IO.Path]::GetFullPath((Join-Path $root '.runtime\software\codex-native-collaboration-shell\releases')).TrimEnd('\')
if (-not $releaseRoot.Equals($expectedRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'Configured release root is outside the repository-owned overlay release directory.'
}

$keepPath = [System.IO.Path]::GetFullPath((Join-Path $releaseRoot ([string]$config.release_directory_name))).TrimEnd('\')
if (-not (Test-Path -LiteralPath $keepPath -PathType Container)) {
    throw 'The configured current overlay release is missing; refusing cleanup.'
}

$prefix = "{0}-{1}-overlay-v" -f [string]$config.package_version, ([string]$config.source_asar_sha256).Substring(0, 8)
$candidates = @(Get-ChildItem -LiteralPath $releaseRoot -Directory -Force | Where-Object {
    $_.Name.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase) -and
    -not $_.FullName.Equals($keepPath, [System.StringComparison]::OrdinalIgnoreCase)
})
$removed = @()
foreach ($candidate in $candidates) {
    $target = [System.IO.Path]::GetFullPath($candidate.FullName).TrimEnd('\')
    if (-not $target.StartsWith($releaseRoot + '\', [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Cleanup target escaped the release root: $target"
    }
    $active = @(Get-CimInstance Win32_Process | Where-Object {
        $_.ExecutablePath -and [System.IO.Path]::GetFullPath($_.ExecutablePath).StartsWith($target + '\', [System.StringComparison]::OrdinalIgnoreCase)
    })
    if ($active.Count -gt 0) {
        throw "A stale overlay candidate still owns active processes: $target"
    }
    $bytes = (Get-ChildItem -LiteralPath $target -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
    if ($PSCmdlet.ShouldProcess($target, 'Remove stale generated Codex overlay release')) {
        $deleteTarget = if ($target.StartsWith('\\?\', [System.StringComparison]::Ordinal)) { $target } else { '\\?\' + $target }
        Remove-Item -LiteralPath $deleteTarget -Recurse -Force
        $removed += [pscustomobject][ordered]@{ path = $target; bytes = [long]$bytes }
    }
}

[pscustomobject][ordered]@{
    status = 'completed'
    kept = $keepPath
    removed_count = $removed.Count
    reclaimed_bytes = [long](($removed | Measure-Object -Property bytes -Sum).Sum)
    removed = $removed
} | ConvertTo-Json -Depth 5
