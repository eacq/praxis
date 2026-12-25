[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,
    [string]$PythonPath = $env:CODEX_PYTHON
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$python = if ($PythonPath) { $PythonPath } else { 'python' }
$run = & (Join-Path $root 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -IgnoreConfiguredRoot -ChildPath ('portable-' + [guid]::NewGuid().ToString('N')) -Create
$oldBase = $env:CODEX_ITERATION_BACKUP_ROOT
$oldHome = $env:CODEX_HOME
try {
    $env:CODEX_HOME = $run
    $store = New-Item -ItemType Directory -Path (Join-Path $run 'automations')
    $view = & (Join-Path $root 'scripts/Invoke-CodexAutomationUpdate.ps1') -Mode view | ConvertFrom-Json
    if ($view.mode -ne 'view' -or @($view.automations).Count -or (Get-ChildItem -LiteralPath $store -Force)) {
        throw 'An empty, isolated automation store must be read without a write.'
    }
    $env:CODEX_HOME = $oldHome
    $source = New-Item -ItemType Directory -Path (Join-Path $run 'source')
    $env:CODEX_ITERATION_BACKUP_ROOT = Join-Path $run 'backups'
    $old = New-Item -ItemType Directory -Path (Join-Path $env:CODEX_ITERATION_BACKUP_ROOT 'sandbox')
    $file = Join-Path $old 'earlier.txt'
    [IO.File]::WriteAllText($file, 'preserve')
    $before = (Get-FileHash -LiteralPath $file).Hash
    $preview = & (Join-Path $root 'scripts/Invoke-IsolatedGlobalExperienceIteration.ps1') -RepositoryRoot $source.FullName | ConvertFrom-Json
    if ($preview.result -ne 'plan-only' -or (Test-Path -LiteralPath $preview.sandbox) -or
        (Get-FileHash -LiteralPath $file).Hash -ne $before -or @(Get-ChildItem -LiteralPath $env:CODEX_ITERATION_BACKUP_ROOT -Recurse -Force).Count -ne 2) {
        throw 'The iteration preview modified the previous run.'
    }
    $fixturePlan = New-Item -ItemType Directory -Path (Join-Path $source '.codex/project/collaboration-platform')
    [IO.File]::WriteAllText((Join-Path $fixturePlan 'plan.json'), '{"workstreams":[]}')
    [IO.File]::WriteAllText((Join-Path $source 'VERSION'), '1.0.0.0')
    $rejected = $false
    try {
        & (Join-Path $root 'scripts/New-AgentChangeProvenance.ps1') -RepositoryRoot $source.FullName -SummaryOnly | Out-Null
    } catch {
        if ($_.Exception.Message -notlike '*No baseline snapshot found*') { throw }
        $rejected = $true
    }
    if (-not $rejected) { throw 'Provenance accepted a missing baseline.' }
} finally {
    $env:CODEX_ITERATION_BACKUP_ROOT = $oldBase
    $env:CODEX_HOME = $oldHome
    $expected = [IO.Path]::GetFullPath((Join-Path $root '.runtime/tmp'))
    $resolved = (Resolve-Path -LiteralPath $run).Path
    if ((Split-Path -Parent $resolved) -ne $expected -or (Split-Path -Leaf $resolved) -notmatch '^portable-[0-9a-f]{32}$' -or
        ((Get-Item -LiteralPath $resolved -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected temporary folder.' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}

$fast = & (Join-Path $root 'scripts/Invoke-CodexVerification.ps1') -RepositoryRoot $root -ChangedPaths @('scripts/Test-PortableIteration.ps1') -Mode Fast -NoRecord | ConvertFrom-Json
if ($fast.result -ne 'passed' -or $fast.effective_mode -ne 'Fast') { throw 'Fast verification must return one machine-readable result.' }
& $python -I -B -X utf8 (Join-Path $root 'scripts/test_document_evidence.py')
if ($LASTEXITCODE -ne 0) { throw 'Document evidence fixtures failed.' }
& $python -I -B -X utf8 (Join-Path $root 'scripts/unit_checks/verify_records.py')
if ($LASTEXITCODE -ne 0) { throw 'Module input digests are stale.' }
& $python -I -B -X utf8 (Join-Path $root 'scripts/unit_checks/check_bindings.py')
if ($LASTEXITCODE -ne 0) { throw 'Module binding tests failed.' }
$gitChecks = Get-Content -LiteralPath (Join-Path $root 'scripts/unit_checks/Test-GitPaths.ps1') -Raw -Encoding UTF8
if ($gitChecks -notmatch "Test-Unit 'skills/codex-git-operations/scripts/Get-ExperienceVersionSeries.ps1' 'series'" -or
    $gitChecks -notmatch 'Preserve legacy layout') { throw 'Git series validation is missing.' }
$historyCheck = @'
import runpy, sys
from pathlib import Path
path = Path(sys.argv[1])
sys.path.insert(0, str(path.parent))
from probe import CASES
runpy.run_path(str(path))
if len(CASES) < 3 or any(mode != "historical" for _, _, mode in CASES.values()):
    raise ValueError("Expected historical cases with explicit limits")
if "knowledge-vault/90-Sources/historical-notes.json" not in CASES:
    raise ValueError("Missing source manifest integrity check")
'@
& $python -I -B -X utf8 -c $historyCheck (Join-Path $root 'scripts/unit_checks/test_history.py')
if ($LASTEXITCODE -ne 0) { throw 'History driver registration failed.' }
Write-Host 'Portable iteration checks passed.'
