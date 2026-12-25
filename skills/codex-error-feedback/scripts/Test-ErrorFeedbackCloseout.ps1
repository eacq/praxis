$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('error-feedback-closeout-' + [guid]::NewGuid().ToString('N')) -Create
$source = Join-Path $fixture 'source'
$architecture = Join-Path $fixture 'architecture'

try {
    New-Item -ItemType Directory -Force -Path (Join-Path $source '.codex\project') | Out-Null
    $fixtureOwner = Join-Path $architecture 'skills\codex-self-evolution'
    New-Item -ItemType Directory -Force -Path $fixtureOwner | Out-Null
    New-Item -ItemType Directory -Force -Path (Join-Path $architecture '.codex\project') | Out-Null
    '{}' | Set-Content -LiteralPath (Join-Path $architecture 'module-registry.json') -Encoding UTF8
    '---' | Set-Content -LiteralPath (Join-Path $fixtureOwner 'SKILL.md') -Encoding UTF8
    $wrapper = Join-Path $PSScriptRoot 'Invoke-WithErrorFeedback.ps1'
    $testRoot = Join-Path $fixture 'wrapped'
    [void][IO.Directory]::CreateDirectory($testRoot)
    $detail = @{ProjectRoot=$testRoot;Module='codex-error-feedback';Component='action-wrapper';Symptom='Synthetic action failure'}
    if ((& $wrapper @detail -Action { 'preserved output' }) -ne 'preserved output' -or
        (Test-Path -LiteralPath (Join-Path $testRoot '.codex/errors'))) { throw 'Successful action changed the ledger or output.' }
    $seen = $null
    try { & $wrapper @detail -Action { $example = 'private-source-marker'; throw 'original synthetic exception' } }
    catch { $seen = $_.Exception.Message }
    $entries = @(Get-ChildItem -LiteralPath $testRoot -Filter report.json -File -Recurse)
    if ($seen -cne 'original synthetic exception' -or $entries.Count -ne 1) { throw 'Expected the primary exception and one incident.' }
    foreach ($file in (Get-ChildItem -LiteralPath $entries[0].DirectoryName -File -Recurse)) {
        if ([IO.File]::ReadAllText($file.FullName) -match 'private-source-marker|original synthetic exception') {
            throw 'Automatic feedback persisted the supplied action or raw error.'
        }
    }
    $occupied = Join-Path $testRoot 'file.txt'
    [IO.File]::WriteAllText($occupied, 'fixture')
    $detail.ProjectRoot = $occupied
    $seen = $null
    try { & $wrapper @detail -Action { throw 'original synthetic exception' } 3>$null }
    catch { $seen = $_.Exception.Message }
    if ($seen -cne 'original synthetic exception') { throw 'An unavailable report directory obscured the original error.' }

    # A closeout without a registered incident cannot repair or create history.
    $emptyReport = Join-Path $source 'empty-report'
    New-Item -ItemType Directory -Path $emptyReport | Out-Null
    $refused = $false
    try {
        & (Join-Path $PSScriptRoot 'Complete-ErrorFeedbackRepair.ps1') -ProjectRoot $source -ArchitectureRoot $architecture `
            -ReportDirectory $emptyReport -RepairAttempt 'Premature' -RepairResult 'Unverified' -Verification 'None' -Apply | Out-Null
    } catch {
        if ($_.Exception.Message -notlike 'Existing report is incomplete:*') { throw }
        $refused = $true
    }
    if (-not $refused -or (Test-Path (Join-Path $emptyReport 'report.json'))) { throw 'A repair was recorded before registration.' }
    $created = ((& (Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1') `
        -ProjectRoot $source `
        -ArchitectureRoot $architecture `
        -Module 'codex-git-operations' `
        -Component 'fixture' `
        -UserReport 'Fixture release failure.' `
        -ExpectedResult 'Fixture succeeds.' `
        -ActualResult 'Fixture failed.' `
        -Severity high `
        -ExperienceSystemCausality primary | Out-String).Trim() | ConvertFrom-Json)
    $initial = Get-Content -LiteralPath $created.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $initial.id -or $initial.status -ne 'observed') { throw 'Registration must precede the verified repair.' }
    $initialText = [IO.File]::ReadAllText($created.report)
    if (-not $initialText.Contains('Status: not-required')) { throw 'Missing independent review status.' }
    $result = & (Join-Path $PSScriptRoot 'Complete-ErrorFeedbackRepair.ps1') `
        -ProjectRoot $source `
        -ArchitectureRoot $architecture `
        -ReportDirectory (Split-Path -Parent $created.metadata) `
        -Status verified `
        -RepairAttempt 'Fixture repair.' `
        -RepairResult 'Fixture result.' `
        -Verification 'Fixture verification.' `
        -Apply | ConvertFrom-Json
    $after = Get-Content -LiteralPath $created.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($after.id -ne $initial.id -or $after.status -ne 'verified') { throw 'Repair did not verify the original incident.' }
    $closedText = [IO.File]::ReadAllText($created.report)
    if (-not $closedText.StartsWith($initialText.TrimEnd().Replace('Status: observed', 'Status: verified'), [StringComparison]::Ordinal)) {
        throw 'Summary update changed an earlier review or unrelated Markdown.'
    }
    if ($result.result -ne 'error-feedback-closed' -or $result.status -ne 'verified' -or -not $result.global_inbox_updated) {
        throw 'Error-feedback closeout did not update the report and global inbox.'
    }
    if ($result.blocking_incoming_count -ne 0 -or $result.workflow_review.report -notmatch 'report\.json$') {
        throw "Error-feedback closeout did not complete workflow review and blocking-inbox audit: $($result | ConvertTo-Json -Depth 6 -Compress)"
    }
    if ($result.workflow_review.incident_family -eq 'unclassified' -and ($result.workflow_review.verified_similar_reports -ne 0 -or $result.workflow_review.decision -ne 'candidate-monitor')) {
        throw 'Unclassified reports were incorrectly aggregated into a cross-report workflow-change candidate.'
    }
    if (@($result.scripted_steps).Count -ne 3 -or $result.duration_ms -le 0) { throw 'Error-feedback closeout did not report script telemetry.' }
    $null = & (Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1') -ProjectRoot $source -ArchitectureRoot $architecture `
        -ReportDirectory (Split-Path -Parent $created.metadata) -Status observed -RepairAttempt 'Recheck fixture.' -RepairOutcome inconclusive
    $again = [IO.File]::ReadAllText($created.report)
    $beforeHeader = $closedText.IndexOf('Status: verified', [StringComparison]::Ordinal)
    $expectedText = $closedText.Remove($beforeHeader, 'Status: verified'.Length).Insert($beforeHeader, 'Status: observed')
    if (-not $again.StartsWith($expectedText.TrimEnd(), [StringComparison]::Ordinal)) {
        throw 'Reopening rewrote a historical result.'
    }
    Write-Host "Error-feedback closeout test passed in $($result.duration_ms)ms."
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
