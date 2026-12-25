$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('script-asset-optimization-' + [guid]::NewGuid().ToString('N')) -Create
$script = Join-Path $root 'skills\codex-workflow-design\scripts\Invoke-ScriptAssetOptimization.ps1'

try {
    New-Item -ItemType Directory -Force -Path (Join-Path $fixture '.codex\project') | Out-Null
    [IO.File]::WriteAllText((Join-Path $fixture '.codex\project\global-experience-iteration.json'), (([ordered]@{ step_timings = @(@{ name = 'fast check'; duration_seconds = 0.1 }, @{ name = 'create rollback snapshot'; duration_seconds = 2.5 }) } | ConvertTo-Json -Depth 4) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $review = & $script -ProjectRoot $fixture -Apply | ConvertFrom-Json
    if ($review.result -ne 'analyzed' -or $review.asset_class -ne 'first-class-script-asset' -or $review.measurement_count -ne 2) { throw 'Script asset optimization review did not retain its first-class contract.' }
    if ($review.hotspots[0].operation -ne 'create rollback snapshot' -or $review.hotspots[0].recommended_focus -notmatch 'hash-verified rollback') { throw 'Script asset optimization review did not rank rollback timing correctly.' }
    if (-not (Test-Path -LiteralPath (Join-Path $fixture $review.output))) { throw 'Script asset optimization review did not persist its output.' }
    $reuse = $review.workflow_reuse
    if ($reuse.execution -ne $false -or $reuse.checked_sessions -ne 0 -or $reuse.registered -lt 3 -or
        $reuse.unavailable.Count -or -not (Test-Path -LiteralPath (Join-Path $fixture $reuse.report))) {
        throw 'Workflow script review failed or silently lost an implementation.'
    }
    $again = & $script -ProjectRoot $fixture -Apply | ConvertFrom-Json
    if ($again.workflow_reuse.snapshot -ne $reuse.snapshot) { throw 'Unchanged workflow evidence must produce a stable review.' }
    Write-Host 'Script asset optimization test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
