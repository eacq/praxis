[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$ValidateOnly,
    [switch]$PlanOnly,
    [switch]$IsolatedTest,
    [ValidateRange(0, 65535)]
    [int]$RemoteDebuggingPort = 0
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

    # Windows PowerShell installations can expose the Utility module without
    # Get-FileHash. Keep the launcher usable from a .cmd entry point by using
    # the framework API as a compatibility fallback.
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
$config = Get-Content -LiteralPath (Join-Path $root 'config\codex-native-collaboration-overlay.json') -Raw | ConvertFrom-Json
$candidates = @(Get-AppxPackage -Name ([string]$config.package_name) | Sort-Object -Property @{ Expression = { [version]$_.Version } } -Descending)
if ($candidates.Count -eq 0) { throw 'Supported Codex package not found. The overlay was not started.' }
$package = $candidates[0]

$officialAsar = Join-Path $package.InstallLocation 'app\resources\app.asar'
$officialHash = Get-FileSha256 -Path $officialAsar
if ($officialHash -ne [string]$config.source_asar_sha256) { throw 'Official Codex ASAR hash changed. Refusing an unknown renderer.' }

$release = Join-Path ([string]$config.release_root) ([string]$config.release_directory_name)
$manifest = Get-Content -LiteralPath (Join-Path $release 'overlay-manifest.json') -Raw | ConvertFrom-Json
$overlayAsar = Join-Path $release 'app\resources\app.asar'
$overlayExe = Join-Path $release 'app\ChatGPT.exe'
if (-not (Test-Path -LiteralPath $overlayExe -PathType Leaf)) { $overlayExe = Join-Path $release 'app\Codex.exe' }
$overlayHash = Get-FileSha256 -Path $overlayAsar
if ($overlayHash -ne [string]$manifest.overlayAsarSha256) { throw 'Overlay ASAR hash mismatch. Refusing to start.' }
if ([string]$manifest.sourceAsarSha256 -ne $officialHash) { throw "Overlay source binding does not match the installed official Codex $($package.Version). Run Build-CodexNativeCollaborationOverlay.ps1 -ApplyUpdate to re-anchor it." }
if ([string]$manifest.packageVersion -ne [string]$package.Version) { throw "Overlay was built for Codex $($manifest.packageVersion) but the installed version is $($package.Version). Run Build-CodexNativeCollaborationOverlay.ps1 -ApplyUpdate to re-anchor it." }
if ([string]$manifest.bridge.kind -ne 'electron-ipc' -or [string]$manifest.bridge.projectionChannel -ne 'xnc:workspace' -or [string]$manifest.bridge.actionChannel -ne 'xnc:workspace-action' -or $manifest.bridge.projectionReadOnly -ne $true) { throw 'Native IPC bridge manifest is invalid.' }
if (@($manifest.bridge.actionAllowlist) -notcontains 'Continue' -or @($manifest.bridge.actionAllowlist) -notcontains 'Resume' -or @($manifest.bridge.actionAllowlist) -notcontains 'RouteOwner') { throw 'Native IPC action allowlist is incomplete.' }
if (-not (Test-Path -LiteralPath $overlayExe -PathType Leaf)) { throw 'Overlay executable is missing.' }

# Launch from one stable path across revisions so Windows Security (firewall,
# SmartScreen) only needs to authorize a single executable location.
$activeRoot = Join-Path ([string]$config.release_root) 'active'
$activeApp = Join-Path $activeRoot 'app'
$activeAsar = Join-Path $activeApp 'resources\app.asar'
$activeExe = Join-Path $activeApp (Split-Path -Leaf $overlayExe)
$activeSyncNeeded = $true
if ((Test-Path -LiteralPath $activeAsar -PathType Leaf) -and (Test-Path -LiteralPath $activeExe -PathType Leaf)) {
    $activeHash = Get-FileSha256 -Path $activeAsar
    if ($activeHash -eq $overlayHash) { $activeSyncNeeded = $false }
}

$validation = [pscustomobject][ordered]@{
    status = 'validated'
    release = $release
    package_version = [string]$package.Version
    official_asar_sha256 = $officialHash
    overlay_asar_sha256 = $overlayHash
    native_route = [string]$manifest.nativeRoute
    native_sidebar_id = [string]$manifest.nativeSidebarId
    bridge_kind = [string]$manifest.bridge.kind
    projection_channel = [string]$manifest.bridge.projectionChannel
    action_channel = [string]$manifest.bridge.actionChannel
    projection_read_only = [bool]$manifest.bridge.projectionReadOnly
    remote_debugging_supported = $true
    official_package_modified = $false
}
if ($ValidateOnly) { $validation | ConvertTo-Json -Depth 5; return }

$arguments = @()
if ($IsolatedTest) {
    $profile = Join-Path $release 'test-profile'
    $arguments += "--user-data-dir=$profile"
}
if ($RemoteDebuggingPort -gt 0) { $arguments += "--remote-debugging-port=$RemoteDebuggingPort" }
if ($PlanOnly) {
    [pscustomobject][ordered]@{
        status = 'planned'
        executable = $activeExe
        active_sync_required = $activeSyncNeeded
        arguments = @($arguments)
        isolated_test = [bool]$IsolatedTest
        remote_debugging_port = $(if ($RemoteDebuggingPort -gt 0) { [int]$RemoteDebuggingPort } else { $null })
    } | ConvertTo-Json -Depth 5
    return
}

if (-not $IsolatedTest) {
    $officialRoot = [System.IO.Path]::GetFullPath((Join-Path $package.InstallLocation 'app'))
    $activeOfficial = @(Get-Process -Name ChatGPT,Codex -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and [string]::Equals([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($_.Path)), $officialRoot, [StringComparison]::OrdinalIgnoreCase)
    })
    if ($activeOfficial.Count -gt 0) { throw 'Official Codex is still running. Close every Codex window, then run this launcher again.' }
}

# Both preview modes and the official-process guard must finish before any copy.
if ($activeSyncNeeded) {
    New-Item -ItemType Directory -Path (Split-Path -Parent $activeExe) -Force | Out-Null
    & robocopy (Join-Path $release 'app') $activeApp /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NP /NFL /NDL /NJH /NJS | Out-Null
    $activeCopyCode = $LASTEXITCODE
    if ($activeCopyCode -ge 8) { throw "Active runtime sync failed with robocopy exit code $activeCopyCode." }
    $global:LASTEXITCODE = 0
    $activeHashAfter = Get-FileSha256 -Path $activeAsar
    if ($activeHashAfter -ne $overlayHash) { throw 'Active runtime sync verification failed.' }
}
if (-not (Test-Path -LiteralPath $activeExe -PathType Leaf)) { throw 'Active overlay executable is missing after sync.' }
$overlayExe = $activeExe

$refresh = & (Join-Path $root 'scripts\Open-AgentCollaborationWorkspace.ps1') -RepositoryRoot $root -SkipCodexProbe -NoOpen | ConvertFrom-Json
if ([string]$refresh.status -ne 'ready') { throw 'Global Experience Agent workspace projection refresh failed.' }

if ($IsolatedTest) {
    $profile = Join-Path $release 'test-profile'
    New-Item -ItemType Directory -Path $profile -Force | Out-Null
}
$appProcess = if ($arguments.Count -gt 0) {
    Start-Process -FilePath $overlayExe -ArgumentList $arguments -WorkingDirectory (Split-Path -Parent $overlayExe) -PassThru
} else {
    Start-Process -FilePath $overlayExe -WorkingDirectory (Split-Path -Parent $overlayExe) -PassThru
}
Start-Sleep -Seconds 2
if ($appProcess.HasExited) { throw "The Codex overlay exited during startup with code $($appProcess.ExitCode)." }

[pscustomobject][ordered]@{
    status = 'started'
    release = $release
    app_pid = $appProcess.Id
    native_route = [string]$manifest.nativeRoute
    native_sidebar_id = [string]$manifest.nativeSidebarId
    bridge = [string]$manifest.bridge.kind
    isolated_test = [bool]$IsolatedTest
    remote_debugging_port = $(if ($RemoteDebuggingPort -gt 0) { [int]$RemoteDebuggingPort } else { $null })
    cdp_requested = [bool]($RemoteDebuggingPort -gt 0)
    official_package_modified = $false
} | ConvertTo-Json -Depth 5
