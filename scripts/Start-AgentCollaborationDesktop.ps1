[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$ElectronExe = '',
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

$appDir = Join-Path $root 'agent\10-interfaces\codex-collaboration-desktop'
$mainJs = Join-Path $appDir 'main.js'
if (-not (Test-Path -LiteralPath $mainJs -PathType Leaf)) { throw 'Agent Collaboration desktop main.js is missing.' }

if (-not $ElectronExe) {
    $candidates = @(
        (Join-Path $root '.codex\project\runtime-evidence\deepseek-harness\upstream-eac-reference\dsh-desktop\node_modules\electron\dist\electron.exe'),
        (Join-Path $root '.codex\project\runtime-evidence\deepseek-harness\upstream-eac-reference\dsh-desktop\dist\win-unpacked\Deepseek Harness EAC.exe')
    )
    $ElectronExe = @($candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)
}
if (-not $ElectronExe -or -not (Test-Path -LiteralPath $ElectronExe -PathType Leaf)) {
    throw 'Electron runtime was not found. Pass -ElectronExe to an electron.exe path.'
}

$env:GEA_COLLAB_ROOT = $root
if ($ValidateOnly) {
    [pscustomobject][ordered]@{
        status = 'validated'
        model = 'agent-collaboration-desktop-launch'
        app_dir = $appDir
        electron_exe = $ElectronExe
        shared_backend = 'agent/10-interfaces/codex-multica-shell/web-service.mjs'
        shared_ui = 'agent/10-interfaces/codex-multica-shell/ui'
    } | ConvertTo-Json -Depth 5
    return
}

$process = Start-Process -FilePath $ElectronExe -ArgumentList @($appDir) -WorkingDirectory $appDir -PassThru
Start-Sleep -Seconds 2
if ($process.HasExited) { throw "Agent Collaboration desktop exited during startup with code $($process.ExitCode)." }

[pscustomobject][ordered]@{
    status = 'started'
    model = 'agent-collaboration-desktop-launch'
    app_dir = $appDir
    electron_exe = $ElectronExe
    pid = [int]$process.Id
    window_title = 'Agent Collaboration Workbench'
    shared_backend = 'agent/10-interfaces/codex-multica-shell/web-service.mjs'
    source_of_truth = 'global-experience-agent'
} | ConvertTo-Json -Depth 5
