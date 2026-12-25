[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$fixtureRoot = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('resource-closeout-' + [guid]::NewGuid().ToString('N')) -Create
$taskId = 'fixture-closeout-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
$timingRoot = Join-Path $fixtureRoot 'timing'
$resourceRoot = Join-Path $fixtureRoot 'resource-management'
try {
    $start = & (Join-Path $root 'skills\codex-self-evolution\subskills\resource-economy\Start-TaskTiming.ps1') -ProjectRoot $root -TaskId $taskId -TimingDir $timingRoot -CurrentPointerPath (Join-Path $timingRoot 'current.json') | ConvertFrom-Json
    if ($start.status -ne 'started' -or $start.task_id -ne $taskId -or -not (Test-Path -LiteralPath $start.path -PathType Leaf)) { throw 'Unique task timing record was not created.' }

    $closeout = & (Join-Path $root 'skills\codex-self-evolution\subskills\resource-economy\Invoke-TaskResourceCloseout.ps1') -ProjectRoot $root -TaskId $taskId -TaskTimingPath $start.path -OutputRoot $resourceRoot -SkipTokenUsage -SkipStorageSampling -SkipProcessSampling -Apply | ConvertFrom-Json
    if ($closeout.status -ne 'persisted' -or $closeout.task_id -ne $taskId) { throw 'Task resource closeout did not persist.' }
    if ($closeout.measurement.time.status -ne 'measured' -or $closeout.measurement.tokens.status -ne 'not-measured' -or $closeout.measurement.memory.status -ne 'not-measured' -or $closeout.measurement.storage.status -ne 'not-measured') { throw 'Resource measurement status normalization is incorrect.' }
    foreach ($path in @($closeout.ledger_path, $closeout.latest_ledger_path, $closeout.hint_path, $closeout.latest_hint_path)) { if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing persisted resource artifact: $path" } }
    $resourceHintMarker = ([char]0x8D44) + ([char]0x6E90) + ([char]0x5360) + ([char]0x7528) + ([char]0x63D0) + ([char]0x793A)
    if ([string]::IsNullOrWhiteSpace([string]$closeout.resource_usage_markdown) -or $closeout.resource_usage_markdown -notmatch [regex]::Escape($resourceHintMarker)) { throw 'Persisted resource Markdown is missing the user-facing hint.' }

    Write-Host 'Task resource closeout test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
}
