[CmdletBinding()]
param([string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path)
$ErrorActionPreference = 'Stop'

# Run each suite in a fresh interpreter. Detect writes outside its scratch directory
# and unexpected real process launches, including ones caught by the test itself.
$scratchRoot = & (Join-Path $RepositoryRoot 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $RepositoryRoot -Kind tmp -Create
$probe = @"
import os, sys, tempfile, unittest
from pathlib import Path

target = Path(sys.argv[1]).resolve(strict=True)
sys.path.insert(0, str(target.parent))
with tempfile.TemporaryDirectory(dir=sys.argv[2]) as scratch:
    base = Path(scratch).resolve()
    tempfile.tempdir = scratch
    violations = []
    def check(event, args):
        if event == "open":
            path, _, flags = args
            if isinstance(path, int) or not flags & (os.O_WRONLY | os.O_RDWR | os.O_CREAT | os.O_TRUNC):
                return
            if Path(os.fsdecode(path)).resolve().is_relative_to(base):
                return
        elif event not in ("subprocess.Popen", "os.system"):
            return
        violations.append(event)
        raise AssertionError("Unexpected fixture side effect: " + event)
    sys.addaudithook(check)
    tests = unittest.defaultTestLoader.discover(str(target.parent), pattern=target.name)
    outcome = unittest.TextTestRunner(stream=sys.stdout).run(tests)
    if violations or not outcome.wasSuccessful() or outcome.testsRun == len(outcome.skipped):
        raise SystemExit(1)
"@
foreach ($suite in 'skills/codex-conversation-continuity/scripts/test_build_context_inheritance.py',
                   'skills/codex-project-optimization/scripts/test_initialize_project.py') {
    $probe | & python -I -B -X utf8 - (Join-Path $RepositoryRoot $suite) $scratchRoot
    if ($LASTEXITCODE -ne 0) { throw "Offline fixture check failed for $suite" }
}

$skill = Join-Path $RepositoryRoot 'skills/codex-skill-portability'
$fixture = Join-Path $skill 'templates'
function Get-FixtureHashes {
    @(Get-ChildItem -LiteralPath $fixture -Recurse -File | Sort-Object FullName |
        ForEach-Object { $_.FullName + '=' + (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }) -join '|'
}
$before = Get-FixtureHashes
$audit = Join-Path $RepositoryRoot 'skills/codex-skill-portability/scripts/Test-SkillPortability.ps1'
$result = & $audit -SkillPath $fixture | ConvertFrom-Json
if (-not $before -or $before -ne (Get-FixtureHashes) -or $result.skill_path -ne $fixture -or
    $result.finding_count -ne 0 -or @($result.findings).Count -ne 0) {
    throw 'The portable example must remain unchanged and pass the default read-only audit.'
}
$sandbox = & (Join-Path $RepositoryRoot 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $RepositoryRoot -Kind tmp -ChildPath ('skill-portability-' + [Guid]::NewGuid().ToString('N')) -Create
$seed = Join-Path $sandbox 'sample.md'
try {
    [IO.File]::WriteAllLines($seed, [string[]]@('Q:\example\file','https://example.invalid','TEST_API_KEY','EXAMPLE_SECRET'))
    $beforeSeed = (Get-FileHash -LiteralPath $seed).Hash
    $issue = & $audit -SkillPath $sandbox | ConvertFrom-Json
    if ($issue.finding_count -ne 3 -or ($issue.findings.category -join ',') -cne 'machine_path,endpoint,credential_variable' -or
        ($issue.findings.line -join ',') -ne '1,2,4' -or (Get-FileHash -LiteralPath $seed).Hash -ne $beforeSeed -or
        @(Get-ChildItem -LiteralPath $sandbox -Force).Count -ne 1) { throw 'Portability audit missed a finding, misflagged a placeholder or changed its input.' }
} finally {
    if ([IO.File]::Exists($seed)) { [IO.File]::Delete($seed) }
    [IO.Directory]::Delete($sandbox, $false)
}
$knowledge = & (Join-Path $RepositoryRoot 'skills/codex-knowledge-system/scripts/Test-HighRiskSafetyBoundaries.ps1') | ConvertFrom-Json
$installer = & (Join-Path $RepositoryRoot 'skills/codex-tool-installation/scripts/Test-HighRiskSafetyBoundaries.ps1') | ConvertFrom-Json
if ($knowledge.check_only_builds -ne 'passed' -or $installer.plan_only -ne 'passed') { throw 'Plan-only checks failed.' }
foreach ($flag in @($knowledge.plugin_network_requests, $knowledge.capture_written, $knowledge.public_candidate_written,
                      $installer.execute, $installer.installer_started)) {
    if ($flag -isnot [bool] -or $flag) { throw 'A preview reported a side effect or lacked a boolean receipt.' }
}
& python -B -X utf8 (Join-Path $RepositoryRoot 'scripts/test_offline_owner_contracts.py')
if ($LASTEXITCODE -ne 0) { throw 'Offline owner contract checks failed.' }
'Offline project initialization, context inheritance and portability fixtures passed.'
