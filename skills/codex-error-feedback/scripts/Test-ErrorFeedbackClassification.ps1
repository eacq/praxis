$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('error-feedback-classification-' + [guid]::NewGuid().ToString('N')) -Create
$reporter = Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1'
$register = Join-Path $PSScriptRoot 'Register-TaskFailure.ps1'
$backfill = Join-Path $PSScriptRoot 'Invoke-ErrorFeedbackClassificationBackfill.ps1'
$coverage = Join-Path $PSScriptRoot 'Test-ErrorFeedbackLedgerCoverage.ps1'

try {
    $isolated = Join-Path $fixture 'no-history'
    [void][IO.Directory]::CreateDirectory($isolated)
    $missing = & $coverage -ProjectRoot $isolated | ConvertFrom-Json
    [void][IO.Directory]::CreateDirectory((Join-Path $isolated '.codex/errors/sample'))
    $empty = & $coverage -ProjectRoot $isolated | ConvertFrom-Json
    if ($missing.status -ne 'unavailable' -or $missing.coverage_gap -ne 'missing-ledger' -or
        $empty.status -ne 'unavailable' -or $empty.coverage_gap -ne 'empty-ledger') {
        throw 'A missing or empty ledger must not certify retrospective coverage.'
    }
    $broken = Join-Path $isolated '.codex/errors/sample/report.json'
    [IO.File]::WriteAllText($broken, '{invalid', [Text.UTF8Encoding]::new($false))
    $unreadable = & $coverage -ProjectRoot $isolated | ConvertFrom-Json
    if ($unreadable.status -ne 'failed' -or $unreadable.incomplete_count -ne 1 -or $unreadable.findings[0].metadata -ne $broken) {
        throw 'An invalid report must retain its locator for repair.'
    }
    $first = ((& $reporter -ProjectRoot $fixture -Module 'sample-owner' -Component 'network-client' -Symptom 'The remote request failed after a connection reset.' -ActualResult 'TLS connection reset.' -Solutions 'Retry after transport recovery.' | Out-String).Trim() | ConvertFrom-Json)
    $firstReport = Get-Content -LiteralPath $first.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($firstReport.incident_type_id -notmatch '^EFC-INC-' -or $firstReport.root_cause_type_id -notmatch '^EFC-CAUSE-' -or $firstReport.remediation_type_id -notmatch '^EFC-REM-' -or $firstReport.taxonomy_authority.vocabulary_id -ne 'EFC') {
        throw 'The controlled vocabulary authority IDs were not written separately from the occurrence Error ID.'
    }
    $second = ((& $reporter -ProjectRoot $fixture -Module 'sample-owner' -Component 'json-reader' -Symptom 'The local metadata parser rejected a missing field.' -ActualResult 'JSON schema validation failed.' -Solutions 'Retry after regenerating the metadata.' | Out-String).Trim() | ConvertFrom-Json)
    if ($first.repeat_detected -or $second.repeat_detected) { throw 'Remediation similarity does not auto-reopen unrelated incidents.' }
    $secondReport = Get-Content -LiteralPath $second.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    $remediationLinks = @($secondReport.related_errors | Where-Object { 'remediation-similarity' -in @($_.relation_types) })
    if ($remediationLinks.Count -lt 1 -or @($remediationLinks | Where-Object may_auto_reopen).Count -gt 0) { throw 'Remediation similarity was not retained as an advisory cluster.' }

    $rootFirst = ((& $reporter -ProjectRoot $fixture -Module 'schema-owner' -Component 'state-reader' -Symptom 'State record omitted required field alpha.' -ActualResult 'Schema mismatch: missing field alpha.' | Out-String).Trim() | ConvertFrom-Json)
    $rootSecond = ((& $reporter -ProjectRoot $fixture -Module 'schema-owner' -Component 'state-reader' -Symptom 'State record omitted required field beta.' -ActualResult 'Schema mismatch: missing field beta.' | Out-String).Trim() | ConvertFrom-Json)
    if (-not $rootSecond.repeat_detected -or $rootSecond.metadata -ne $rootFirst.metadata) { throw 'A strong shared root cause in the same component did not reopen the incident.' }

    $captured = ((& $register -ProjectRoot $fixture -Module 'task-owner' -Component 'validation-command' -Symptom 'A proving command returned a nonzero exit code.' -FailureMessage 'Validation failed.' -FailedCommand 'test-command' -ExitCode 1 -ExpectedResult 'Validation passes.' -FailedAttempt 'Ran the proving command.' -FailureReason 'nonzero-exit' -FailureKind validation | Out-String).Trim() | ConvertFrom-Json)
    $capturedReport = Get-Content -LiteralPath $captured.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($capturedReport.repair_attempt_history).Count -ne 1 -or $capturedReport.repair_attempt_history[0].outcome -ne 'failed' -or $capturedReport.repair_attempt_history[0].reusable) {
        throw 'The automatic task-failure capture did not prove that failed attempts are not reusable.'
    }
    & $reporter -ProjectRoot $fixture -ReportDirectory (Split-Path -Parent $captured.metadata) -Status observed -RepairAttempt 'A second repair attempt.' -RepairResult 'The second attempt also failed.' -RepairOutcome failed -RepairFailureReason 'fixture' | Out-Null
    $capturedReport = Get-Content -LiteralPath $captured.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($capturedReport.repair_attempt_history).Count -ne 2) { throw 'A one-item repair history was not safely extended as an object array.' }
    $skipped = ((& $register -ProjectRoot $fixture -Module 'task-owner' -Component 'negative-probe' -Symptom 'Expected fixture rejection.' -ExpectedFailure | Out-String).Trim() | ConvertFrom-Json)
    if ($skipped.result -ne 'expected-failure-not-recorded') { throw 'Expected negative probes were recorded as operational errors.' }

    $old = Get-Content -LiteralPath $first.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($name in @('id','incident_family','root_cause_family','root_cause_signature','root_cause_confidence','remediation_strategy','error_source_analysis','clusters','related_errors')) { $old.PSObject.Properties.Remove($name) }
    [IO.File]::WriteAllText($first.metadata, (($old | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $before = & $coverage -ProjectRoot $fixture | ConvertFrom-Json
    if ($before.status -ne 'failed' -or $before.incomplete_count -lt 1) { throw 'The classification ledger coverage gate did not reject a legacy incomplete report.' }
    $preview = & $backfill -ProjectRoot $fixture | ConvertFrom-Json
    if ($preview.mode -ne 'preview' -or $preview.stable_id_coverage -ne $preview.total_reports) { throw 'Classification backfill preview did not calculate full target coverage.' }
    & $backfill -ProjectRoot $fixture -Apply | Out-Null
    $after = & $coverage -ProjectRoot $fixture | ConvertFrom-Json
    if ($after.status -ne 'passed' -or $after.covered_count -ne $after.report_count) { throw 'Classification ledger coverage did not pass after backfill.' }
    $firstHash = (Get-FileHash -LiteralPath $first.metadata -Algorithm SHA256).Hash
    & $backfill -ProjectRoot $fixture -Apply | Out-Null
    $secondHash = (Get-FileHash -LiteralPath $first.metadata -Algorithm SHA256).Hash
    if ($firstHash -ne $secondHash) { throw 'Classification backfill changed report metadata on a second identical apply.' }
    $afterSecond = & $coverage -ProjectRoot $fixture | ConvertFrom-Json
    if ($afterSecond.status -ne 'passed') { throw 'Classification backfill was not idempotent at the semantic coverage level.' }

    Write-Host 'Error-feedback controlled vocabulary, classification, source analysis, relation clustering, automatic task-failure capture, failed-attempt safety, and classification ledger coverage test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
