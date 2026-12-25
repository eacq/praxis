[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$CcSwitchRoot = '',
    [string]$ProfilePath = '',
    [string]$OutputPath = '',
    [switch]$SkipCodexProbe
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$backend = Join-Path $root 'agent\40-runtime\Get-AgentRuntimeSourceSnapshot.py'
if (-not (Test-Path -LiteralPath $backend -PathType Leaf)) { throw "Runtime source backend is missing: $backend" }

if (-not $ProfilePath) { $ProfilePath = Join-Path $root '.codex\project\runtime-source-profile.json' }
if (-not $CcSwitchRoot -and (Test-Path -LiteralPath $ProfilePath -PathType Leaf)) {
    try {
        $profile = Get-Content -LiteralPath $ProfilePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$profile.authority -eq 'read-only' -and $profile.cc_switch_root) { $CcSwitchRoot = [string]$profile.cc_switch_root }
    } catch { }
}

function Resolve-AgentPython {
    $runtimeConfig = Join-Path $root '.codex\project\validation-runtime.json'
    $configuredPython = if (Test-Path -LiteralPath $runtimeConfig -PathType Leaf) {
        try { [string](Get-Content -LiteralPath $runtimeConfig -Raw -Encoding UTF8 | ConvertFrom-Json).python_path } catch { '' }
    } else { '' }
    $candidates = @(
        $env:CODEX_PYTHON,
        $configuredPython,
        (Join-Path $root '.codex\runtime\env\python.exe'),
        (Join-Path $root '.runtime\envs\codex-foundation\python.exe'),
        'python'
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
    foreach ($candidate in $candidates) {
        if ([IO.Path]::IsPathRooted($candidate) -and -not (Test-Path -LiteralPath $candidate -PathType Leaf)) { continue }
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        & $candidate -s -c 'import sqlite3, sys' 2>$null
        $exitCode = $LASTEXITCODE
        $ErrorActionPreference = $previous
        if ($exitCode -eq 0) { return $candidate }
    }
    throw 'Runtime source snapshot requires a usable Python runtime with sqlite3.'
}

$python = Resolve-AgentPython
$arguments = @('-s', $backend)
if ($CcSwitchRoot) { $arguments += @('--cc-switch-root', $CcSwitchRoot) }
if ($SkipCodexProbe) { $arguments += '--skip-codex-probe' }
$previousEnvironment = @{
    PYTHONUTF8 = $env:PYTHONUTF8
    PYTHONIOENCODING = $env:PYTHONIOENCODING
    PYTHONNOUSERSITE = $env:PYTHONNOUSERSITE
}
try {
    $env:PYTHONUTF8 = '1'
    $env:PYTHONIOENCODING = 'utf-8'
    $env:PYTHONNOUSERSITE = '1'
    $raw = (& $python @arguments 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0) { throw "Runtime source backend failed: $raw" }
} finally {
    $env:PYTHONUTF8 = $previousEnvironment.PYTHONUTF8
    $env:PYTHONIOENCODING = $previousEnvironment.PYTHONIOENCODING
    $env:PYTHONNOUSERSITE = $previousEnvironment.PYTHONNOUSERSITE
}
$snapshot = $raw | ConvertFrom-Json
if ($snapshot.model -ne 'agent-runtime-source-snapshot') { throw 'Runtime source backend returned an invalid model.' }

if ($OutputPath) {
    $outputFull = [IO.Path]::GetFullPath($OutputPath)
    $rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\')
    if (-not $outputFull.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Runtime source output must remain inside RepositoryRoot.' }
    $parent = Split-Path -Parent $outputFull
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [IO.File]::WriteAllText($outputFull, (($snapshot | ConvertTo-Json -Depth 16) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
$snapshot | ConvertTo-Json -Depth 16
