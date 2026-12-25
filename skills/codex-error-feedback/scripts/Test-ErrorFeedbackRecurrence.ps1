$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('error-feedback-recurrence-' + [guid]::NewGuid().ToString('N')) -Create
$reporter = Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1'
$finder = Join-Path $PSScriptRoot 'Find-RepeatedErrorFeedback.ps1'

try {
    $changedPathClassification = & $finder -ProjectRoot $fixture -Module 'codex-git-operations' -Component 'changed-path-normalization' -Symptom 'A changed path was rejected.' -ActualResult 'The changed-path collector disagreed.' -ClassifyOnly | ConvertFrom-Json
    if ($changedPathClassification.incident_family -in @('timeout-stall','unclassified')) { throw 'Changed-path evidence was misclassified by matching the hang substring inside changed.' }

    $first = ((& $reporter -ProjectRoot $fixture -Module 'codex-self-evolution' -Component 'utf8-runtime-boundary' -Symptom 'Cross-runtime UTF-8 source decoding failure.' -UserReport 'An encoding failure occurred.' -ExpectedResult 'UTF-8 is preserved.' -ActualResult 'A PowerShell source literal was decoded with the legacy code page and displayed mojibake.' | Out-String).Trim() | ConvertFrom-Json)
    if ($first.repeat_detected -or -not (Test-Path -LiteralPath $first.metadata)) { throw 'Initial encoding report was not created normally.' }

    $second = ((& $reporter -ProjectRoot $fixture -Module 'codex-runtime-environments' -Component 'PowerShell parser' -Symptom 'BOM-free PowerShell source displayed mojibake.' -UserReport 'The encoding problem happened again.' -ExpectedResult 'PowerShell source parses consistently.' -ActualResult 'A non-ASCII source literal was decoded with the legacy code page.' | Out-String).Trim() | ConvertFrom-Json)
    if ($second.repeat_detected -or $second.metadata -eq $first.metadata) { throw 'Cross-component encoding similarity was incorrectly treated as the same incident.' }
    $relatedEncoding = Get-Content -LiteralPath $second.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($relatedEncoding.related_errors | Where-Object { 'shared-root-cause' -in @($_.relation_types) }).Count -lt 1) {
        throw 'Cross-component encoding failures were not retained in the shared root-cause cluster.'
    }

    $third = ((& $reporter -ProjectRoot $fixture -Module 'codex-task-execution' -Component 'independent timeout' -Symptom 'An unrelated worker timed out.' -UserReport 'A worker timed out.' -ExpectedResult 'Worker completes.' -ActualResult 'Timeout.' | Out-String).Trim() | ConvertFrom-Json)
    if ($third.repeat_detected) { throw 'An unrelated timeout was incorrectly merged with the encoding incident.' }

    $unclassifiedFirst = ((& $reporter -ProjectRoot $fixture -Module 'codex-git-operations' -Component 'unspecified' -Symptom 'A command selector name differed from its documentation.' -UserReport 'The command did not accept the documented selector.' -ExpectedResult 'The documented selector works.' -ActualResult 'A parameter selector was rejected.' | Out-String).Trim() | ConvertFrom-Json)
    $unclassifiedSecond = ((& $reporter -ProjectRoot $fixture -Module 'codex-git-operations' -Component 'unspecified' -Symptom 'A generated checkpoint omitted an optional label.' -UserReport 'The checkpoint label was absent.' -ExpectedResult 'The optional label is present.' -ActualResult 'A process argument report omitted the label.' | Out-String).Trim() | ConvertFrom-Json)
    if ($unclassifiedFirst.repeat_detected -or $unclassifiedSecond.repeat_detected -or $unclassifiedFirst.metadata -eq $unclassifiedSecond.metadata) {
        throw 'Fallback-classified incidents were incorrectly aggregated by owner, component, or runtime boundary.'
    }

    $timeoutFirst = ((& $reporter -ProjectRoot $fixture -Module 'codex-git-operations' -Component 'snapshot-script' -Symptom 'A PowerShell snapshot command timed out.' -UserReport 'The snapshot command timed out.' -ExpectedResult 'Snapshot completes.' -ActualResult 'The PowerShell snapshot script timed out.' | Out-String).Trim() | ConvertFrom-Json)
    $timeoutSecond = ((& $reporter -ProjectRoot $fixture -Module 'codex-git-operations' -Component 'commit-script' -Symptom 'A different PowerShell commit command timed out.' -UserReport 'The commit command timed out.' -ExpectedResult 'Commit completes.' -ActualResult 'The PowerShell commit script timed out.' | Out-String).Trim() | ConvertFrom-Json)
    if ($timeoutFirst.repeat_detected -or $timeoutSecond.repeat_detected -or $timeoutFirst.metadata -eq $timeoutSecond.metadata) {
        throw 'Generic family, boundary, and owner similarity incorrectly merged incidents without causal identity evidence.'
    }
    $reports = @(Get-ChildItem -LiteralPath (Join-Path $fixture '.codex\errors') -Recurse -Filter report.json -File)
    if ($reports.Count -ne 7) { throw "Expected seven incident reports after advisory encoding clustering plus unrelated fallback and generic-family failures; found $($reports.Count)." }
    $aggregate = Join-Path $PSScriptRoot 'Get-ErrorFeedbackEvidence.ps1'
    $review = Join-Path $PSScriptRoot 'Invoke-WorkflowErrorReview.ps1'
    $ledger = Join-Path $fixture 'versions'
    function Write-FeedbackFixture([string]$Name,$Record) {
        $target = Join-Path $ledger ".codex/errors/$Name"
        [void][IO.Directory]::CreateDirectory($target)
        [IO.File]::WriteAllText((Join-Path $target 'report.json'),($Record | ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
    }
    $original = Get-Content -LiteralPath $first.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    $original.status = 'verified'
    $original.repair_attempt_history = @([pscustomobject]@{
        outcome='verified'; reusable=$true; result='fixture passed'; verification='paired fixture'
    })
    Write-FeedbackFixture 'first' $original
    Write-FeedbackFixture 'copy' $original
    $original.id = 'ERR-20000101-11111111'
    Write-FeedbackFixture 'other-task' $original
    $original.id = 'ERR-20000101-22222222'
    Write-FeedbackFixture 'current' $original
    $current = Join-Path $ledger '.codex/errors/current'
    $comparison = & $review -ProjectRoot $ledger -ReportDirectory $current | ConvertFrom-Json
    if ($comparison.verified_similar_reports -ne 2 -or $comparison.verified_context_related_reports -ne 2) {
        throw 'Identical copies inflated the review or a separate same-symptom incident was lost.'
    }
    $original.status = 'observed'
    Write-FeedbackFixture 'current-old' $original
    $original.id = $null
    Write-FeedbackFixture 'unnumbered-a' $original
    Write-FeedbackFixture 'unnumbered-b' $original
    $raw = & $aggregate -ProjectRoot @($ledger,$ledger)
    $summary = $raw | ConvertFrom-Json
    if ($summary.file_count -ne 7 -or $summary.unidentified_count -ne 2 -or $summary.distinct_report_ids -ne 3 -or
        $summary.multiple_copy_ids -ne 2 -or $summary.multiple_version_ids -ne 1 -or $summary.conflicting_status_ids -ne 1 -or
        $raw.Contains($fixture) -or $raw.Contains([string]$original.symptom)) { throw 'Copy aggregation lost evidence, merged missing IDs or leaked a private field.' }
    $conflictReview = & $review -ProjectRoot $ledger -ReportDirectory (Join-Path $ledger '.codex/errors/other-task') | ConvertFrom-Json
    if ($conflictReview.verified_similar_reports -ne 1 -or $conflictReview.excluded_unresolved_groups -ne 3) {
        throw 'An ambiguous version or missing ID was counted as a verified incident.'
    }
    $original.id = 'ERR-20000101-33333333'
    $original.status = 'fixed'
    Write-FeedbackFixture 'not-verified' $original
    $original.id = 'ERR-20000101-44444444'
    $original.status = 'verified'
    $original.repair_attempt_history += [pscustomobject]@{ outcome='failed'; reusable=$false }
    Write-FeedbackFixture 'last-attempt-failed' $original
    $original.id = 'ERR-20000101-55555555'
    $original.repair_attempt_history = @()
    Write-FeedbackFixture 'no-proof' $original
    $latest = & $review -ProjectRoot $ledger -ReportDirectory (Join-Path $ledger '.codex/errors/other-task') | ConvertFrom-Json
    if ($latest.verified_similar_reports -ne 1 -or $latest.excluded_unverified_reports -ne 3) {
        throw 'A fixed, contradicted or unsupported report entered verified workflow evidence.'
    }
    $newRoot = Join-Path $fixture 'linked'
    [void][IO.Directory]::CreateDirectory($newRoot)
    $localArchitecture = Join-Path $fixture 'architecture'
    $fixtureOwner = Join-Path $localArchitecture 'skills\codex-self-evolution'
    [void][IO.Directory]::CreateDirectory($fixtureOwner)
    [IO.File]::WriteAllText((Join-Path $localArchitecture 'module-registry.json'), '{}')
    [IO.File]::WriteAllText((Join-Path $fixtureOwner 'SKILL.md'), 'fixture')
    $receipt = & $reporter -ArchitectureRoot $localArchitecture -ProjectRoot $newRoot -Module 'test' -Component 'regression' -Symptom 'A bounded fixture failed.' -WorkItemId 'task-alpha' -AttemptId 'a1' | ConvertFrom-Json
    $repeat = & (Join-Path $PSScriptRoot 'Reopen-RepeatedErrorFeedback.ps1') -ArchitectureRoot $localArchitecture -ProjectRoot $newRoot -Module 'test' -Component 'regression' -Symptom 'A bounded fixture failed.' -ReportDirectory (Split-Path $receipt.metadata -Parent) -WorkItemId 'task-beta' -AttemptId 'a1' | ConvertFrom-Json
    $repeatedRecord = Get-Content -LiteralPath $repeat.metadata -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($repeat.global_inbox_updated -ne $false -or $repeatedRecord.experience_system_causality -ne 'none' -or
        (Test-Path -LiteralPath (Join-Path $localArchitecture '.codex\project\incoming-error-feedback.jsonl'))) {
        throw 'Local recurrence must preserve the original cause and leave the inbox untouched.'
    }
    $linked = & $aggregate -ProjectRoot $newRoot | ConvertFrom-Json
    $links = $linked.groups[0].observations[0].task_links
    if ($linked.distinct_report_ids -ne 1 -or $links.Count -ne 2 -or $links[0].work_item_ref -eq $links[1].work_item_ref -or
        $links[0].attempt_ref -eq $links[1].attempt_ref) { throw 'Reopened report lost a distinct work item or retry.' }
    Write-Host 'Error-feedback recurrence detection test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
