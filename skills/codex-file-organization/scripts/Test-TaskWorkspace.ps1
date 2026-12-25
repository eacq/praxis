$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('task-workspace-test-' + [guid]::NewGuid().ToString('N')) -Create
try {
    $created = & (Join-Path $PSScriptRoot 'New-TaskWorkspace.ps1') -ProjectRoot $fixture -Slug 'demo' -Owner 'test-owner' -Retention tmp | ConvertFrom-Json
    if ($created.status -ne 'created') { throw 'New-TaskWorkspace did not report created.' }
    $ws = [string]$created.workspace
    foreach ($item in @('00-inbox', '10-active', '20-reference', '30-output', '40-archive', 'manifest.json')) {
        if (-not (Test-Path -LiteralPath (Join-Path $ws $item))) { throw "Workspace missing $item" }
    }
    Set-Content -LiteralPath (Join-Path $ws '10-active\scratch.txt') -Value 'x' -Encoding UTF8
    $check = & (Join-Path $PSScriptRoot 'Test-TaskWorkspaceCleanup.ps1') -Workspace $ws | ConvertFrom-Json
    if ($check.passed) { throw 'Cleanup gate passed despite residue in 10-active.' }
    [IO.Directory]::CreateDirectory((Join-Path $ws '99-junk')) | Out-Null
    $check2 = & (Join-Path $PSScriptRoot 'Test-TaskWorkspaceCleanup.ps1') -Workspace $ws | ConvertFrom-Json
    if ($check2.passed) { throw 'Cleanup gate passed despite unregistered directory.' }
    Move-Item -LiteralPath (Join-Path $ws '10-active\scratch.txt') -Destination (Join-Path $ws '30-output\scratch.txt')
    Remove-Item -LiteralPath (Join-Path $ws '99-junk') -Force
    $check3 = & (Join-Path $PSScriptRoot 'Test-TaskWorkspaceCleanup.ps1') -Workspace $ws | ConvertFrom-Json
    if (-not $check3.passed) { throw 'Cleanup gate failed after archiving: ' + ($check3.problems -join '; ') }
    [IO.Directory]::CreateDirectory((Join-Path $ws '10-active\.git')) | Out-Null
    $check4 = & (Join-Path $PSScriptRoot 'Test-TaskWorkspaceCleanup.ps1') -Workspace $ws -AllowActive | ConvertFrom-Json
    if ($check4.passed) { throw 'Cleanup gate passed despite nested .git.' }
    Write-Host 'Task workspace and cleanup gate test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}