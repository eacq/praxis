[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$ElectronRuntime = '',
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

$appDir = Join-Path $root 'agent\10-interfaces\codex-collaboration-desktop'
$mainJs = Join-Path $appDir 'main.js'
$appPkg = Join-Path $appDir 'package.json'
if (-not (Test-Path -LiteralPath $mainJs -PathType Leaf)) { throw 'Agent Collaboration desktop main.js is missing.' }
if (-not (Test-Path -LiteralPath $appPkg -PathType Leaf)) { throw 'Agent Collaboration desktop package.json is missing.' }

if (-not $ElectronRuntime) {
    $ElectronRuntime = Join-Path $root '.codex\project\runtime-evidence\deepseek-harness\upstream-eac-reference\dsh-desktop\node_modules\electron\dist'
}
if (-not (Test-Path -LiteralPath (Join-Path $ElectronRuntime 'electron.exe') -PathType Leaf)) {
    throw "Electron runtime was not found under: $ElectronRuntime"
}

$outDir = Join-Path $appDir 'dist\win-unpacked'
# ASCII executable name (PowerShell 5.1 reads BOM-less .ps1 as ANSI; keep the
# Chinese display name in main.js / the UI instead of the filename).
$productName = 'Agent-Collaboration-Workbench'
$productExe = Join-Path $outDir "$productName.exe"

if ($ValidateOnly) {
    [pscustomobject][ordered]@{
        status = 'validated'
        model = 'agent-collaboration-desktop-package'
        electron_runtime = $ElectronRuntime
        output_dir = $outDir
        product_exe = $productExe
        app_dir = $appDir
    } | ConvertTo-Json -Depth 5
    return
}

New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$appOut = Join-Path $outDir 'resources\app'
New-Item -ItemType Directory -Path $appOut -Force | Out-Null

# Copy the Electron runtime (exe, DLLs, paks, locales, default_app.asar).
& robocopy $ElectronRuntime $outDir /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /XJ /NP /NFL /NDL /NJH /NJS | Out-Null
$copyCode = $LASTEXITCODE
if ($copyCode -ge 8) { throw "Electron runtime copy failed with robocopy exit code $copyCode." }
$global:LASTEXITCODE = 0

# Install the desktop app as the packaged app payload.
Copy-Item -LiteralPath $appPkg -Destination (Join-Path $appOut 'package.json') -Force
Copy-Item -LiteralPath $mainJs -Destination (Join-Path $appOut 'main.js') -Force

# Produce the double-clickable product exe from the Electron runtime binary.
Copy-Item -LiteralPath (Join-Path $outDir 'electron.exe') -Destination $productExe -Force

$exe = Get-Item -LiteralPath $productExe
[pscustomobject][ordered]@{
    status = 'packaged'
    model = 'agent-collaboration-desktop-package'
    product_exe = $productExe
    product_name = $productName
    exe_bytes = $exe.Length
    app_payload = (Join-Path $appOut 'main.js')
    runtime_source = $ElectronRuntime
    launch_hint = "Start-Process -FilePath '$productExe'"
    source_of_truth = 'global-experience-agent'
} | ConvertTo-Json -Depth 5
