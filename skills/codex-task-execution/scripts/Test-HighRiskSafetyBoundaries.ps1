[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path

function Assert-Process([string]$File, [string[]]$Arguments) {
    $output = & $File @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Command failed: $File $($Arguments -join ' '): $output" }
}

Assert-Process 'python' @(Join-Path $root 'skills\codex-task-execution\subskills\imported-codex-home\jupyter-notebook\upstream\scripts\new_notebook.py'), '--title', 'validator preview', '--dry-run', '--out', (Join-Path $root '.codex\project\validator-notebook.ipynb')
Assert-Process 'python' @(Join-Path $root 'skills\codex-task-execution\subskills\imported-codex-home\screenshot\upstream\scripts\take_screenshot.py'), '--dry-run', '--path', (Join-Path $root '.codex\project\validator-shot.png')
& (Join-Path $root 'skills\codex-task-execution\subskills\imported-codex-home\screenshot\upstream\scripts\take_screenshot.ps1') -DryRun -Path (Join-Path $root '.codex\project\validator-shot.png') | Out-Null
Assert-Process 'python' @(Join-Path $root 'skills\codex-task-execution\subskills\imported-codex-home\transcribe\upstream\scripts\transcribe_diarize.py'), '--help'

[ordered]@{ validator = 'task-execution'; notebook_written = $false; screenshot_written = $false; transcribe_network_call = $false } | ConvertTo-Json -Depth 4
