$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$reportPath = Join-Path $root '.codex\project\functional-unit-deep-evidence-review.json'
if (-not (Test-Path -LiteralPath $reportPath -PathType Leaf)) { throw "Missing deep evidence report: $reportPath" }
# Literal references may identify a file, never a whole family of namesakes.
. (Join-Path $PSScriptRoot 'ReviewSourceBindings.ps1')
$sample = New-ReviewReferenceIndex @(
    @{path='skills/one/SKILL.md'}, @{path='skills/two/SKILL.md'},
    @{path='scripts/check.py'}, @{path='scripts/c4.py'}, @{path='scripts/test_check.py'}
)
$positive = @(Get-ReviewUnitReferences $sample 'skills\one\SKILL.md and check.py. Also scripts/check.py' 'scripts/test_check.py')
if (($positive.path -join ',') -cne 'skills/one/SKILL.md,scripts/check.py') { throw 'Valid references were lost or counted twice.' }
$import = @(Get-ReviewUnitReferences $sample '../../scripts/c4.py ../../wrong/check.py ../../../scripts/check.py' 'skills/one/entry.md')
if ($import.Count -ne 1 -or $import[0].path -cne 'scripts/c4.py') { throw 'Relative paths resolved to the wrong unit.' }
$negative = 'skill SKILL.md c4 C400 check.py.bak /wrong/check.py wrong/skills/one/SKILL.md scripts/test_check.py'
if (@(Get-ReviewUnitReferences $sample $negative 'scripts/test_check.py').Count) { throw 'Ambiguous or self reference.' }
$sampleValidator = 'scripts/Test-Policy.ps1'
$samplePolicy = 'config/example.json'
$reading = 'Get-Content -LiteralPath (Join-Path $root "config\example.json") | ConvertFrom-Json'
$checked = $reading + '; if (-not $valid) { throw "missing" }'
if (-not (Test-ReviewPolicyReference $checked $sampleValidator $samplePolicy) -or
    (Test-ReviewPolicyReference $reading $sampleValidator $samplePolicy) -or
    (Test-ReviewPolicyReference $checked 'scripts/Invoke-Agent.ps1' $samplePolicy) -or
    (Test-ReviewPolicyReference $checked $sampleValidator 'other/example.json') -or
    (Test-ReviewPolicyReference 'throw "config/example.json"' $sampleValidator $samplePolicy) -or
    (Test-ReviewPolicyReference ('throw "missing" # ' + $reading) $sampleValidator $samplePolicy) -or
    (Test-ReviewPolicyReference ($checked + ' {') $sampleValidator $samplePolicy)) {
    throw 'Policy validation must point to the configuration and declare a failure condition.'
}
$known = @('codex-one','codex-two')
if ((Get-InformationReviewOwner 'note.md' "codex-one`nowner: codex-two" $known) -or
    (Get-InformationReviewOwner 'note.md' "---`nowner: codex-one`nowner: codex-two`n---" $known) -or
    (Get-InformationReviewOwner 'note.md' "---`nowner: codex-two`n---`ncodex-one" $known) -ne 'codex-two' -or
    (Get-InformationReviewOwner 'policy.json' '{"entry_owner":"codex-one","owner":"codex-two"}' $known) -ne 'codex-two') {
    throw 'Review ownership was inferred from references or ignored the declaration.'
}
. (Join-Path $root 'scripts/SkillMetadata.ps1')
$parent = 'skills/codex-knowledge-system/SKILL.md'
$local = 'skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/SKILL.md'
$upstream = $local.Replace('/SKILL.md','/upstream/SKILL.md')
$all = @(@{path=$parent}, @{path=$local}, @{path=$upstream})
$owner = @('codex-knowledge-system')
$valid = Get-SkillRouteIndex $root $all $owner @{} @{}
$absentParent = Get-SkillRouteIndex $root $all[1..2] $owner @{} @{}
$absentSource = Get-SkillRouteIndex $root $all[0..1] $owner @{} @{}
if ($valid.routes[$upstream] -ne 'contained-upstream' -or $valid.routes[$local] -ne 'owner-wrapper' -or
    $absentParent.routes.Count -ne 0 -or $absentSource.routes.ContainsKey($local)) {
    throw 'Imported entry escaped a required parent or source dependency.'
}
$report = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows)
$policyLinks = Get-PolicyReviewBindings $root
foreach ($key in $policyLinks.Keys) {
    $unitRow = @($rows | Where-Object path -CEQ $key)
    $evidence = $policyLinks[$key]
    if ($unitRow.Count -ne 1 -or -not $evidence.validators.Count -or $unitRow[0].owner -cne $evidence.owner -or
        $unitRow[0].classification -ne 'current-owner-policy-candidate' -or
        @(Compare-Object $evidence.validators $unitRow[0].direct_validator_paths -CaseSensitive).Count) {
        throw "Missing or misattributed policy validator: $key"
    }
}
$observedReviewers = @{}
foreach ($row in $rows) { $observedReviewers[$row.path.Replace('\','/')] = $row.owner }
$system = Get-Content -LiteralPath (Join-Path $root 'config/agent-system.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$fs = $system.filesystem
if ($observedReviewers[$fs.projection_sync] -cne $fs.owner -or
    $observedReviewers[$fs.drift_test] -cne $fs.owner -or
    $observedReviewers[$fs.state_reader] -cne $system.harness.owner -or
    $observedReviewers['scripts/Test-AgentDocParsePipeline.ps1'] -cne 'codex-office-cli' -or
    $observedReviewers['scripts/Test-AgentCareerPlanningAgent.ps1'] -cne 'codex-requirement-authoring' -or
    $observedReviewers['scripts/Test-AgentChunkingRetrieval.ps1'] -cne 'codex-information-gathering' -or
    $observedReviewers['scripts/Test-AgentCodebaseMemoryPolicy.ps1'] -cne 'codex-information-gathering') {
    throw 'A dedicated reviewer was lost or a shared runtime was reassigned to its reader.'
}
if ($report.result -ne 'analyzed' -or $rows.Count -lt 1) { throw 'Deep evidence report is empty or not analyzed.' }
if ($report.missing_source_count -ne 0 -or $report.syntax_unavailable_count -ne 0 -or $report.syntax_failed_count -ne 0) { throw 'Deep evidence report found missing sources, unavailable parsers or invalid syntax.' }
if (@($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.classification) -or [string]::IsNullOrWhiteSpace([string]$_.action) }).Count -gt 0) { throw 'Deep evidence rows have missing classification or action.' }
if (@($rows | Where-Object { $_.execution_boundary -notmatch 'owner gate|read-only static' }).Count -gt 0) { throw 'Deep evidence rows have an invalid execution boundary.' }
$classificationTotal = @($report.classification_counts | Measure-Object -Property count -Sum).Sum
if ([int]$classificationTotal -ne $rows.Count) { throw 'Classification counts do not cover every deep evidence row.' }
if ($report.targeted_reference_count + $report.owner_suite_only_count + $report.no_validator_count -ne $rows.Count) {
    throw 'Validator scope counts must partition the review.'
}
# Recreate the bounded owner sample from the complete candidate set. Sorting
# only the already selected links would not detect membership changes.
$ownerPool = @{}
$inventory = @(& git -C $root -c core.quotePath=false ls-files --cached --others --exclude-standard -- skills)
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the owner test inventory.' }
foreach ($location in $inventory) {
    if ($location -notmatch '/(?:(?:Test-|test_)[^/]+|[^/]+\.test)\.(?:ps1|py|js|mjs|ts)$' -or
        [IO.Path]::GetFileName($location) -eq 'Test-HighRiskSafetyBoundaries.ps1' -or
        $location -notmatch '^skills/([^/]+)/' -or -not [IO.File]::Exists((Join-Path $root $location))) { continue }
    $ownerKey = $Matches[1]
    if (-not $ownerPool.ContainsKey($ownerKey)) {
        $ownerPool[$ownerKey] = [Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    }
    [void]$ownerPool[$ownerKey].Add($location)
}
foreach ($row in $rows) {
    $ownerSample = @($ownerPool[[string]$row.owner] | Where-Object { $_ -and $_ -ine $row.path } | Select-Object -First 10)
    $expected = @($ownerSample | Where-Object { $_ -notin $row.direct_validator_paths })
    if (($row.owner_regression_paths -join '|') -cne ($expected -join '|')) {
        throw "Owner sample depends on inventory order or is incomplete for $($row.path)."
    }
    if ($row.validator_execution -ne 'not-run-by-review' -or $row.path -in $row.validator_paths) {
        throw 'Static review counted execution or a file as its own validator.'
    }
    if (($row.validator_scope -eq 'targeted-reference') -ne (@($row.direct_validator_paths).Count -gt 0)) {
        throw 'Owner regression links were confused with targeted references.'
    }
}
if ($report.include_aligned) {
    $requiredLinks = @{
        'skills/codex-learning/scripts/measure_batch.py' = 'test_solution_search.py'
        'skills/codex-knowledge-system/scripts/build_mindmaps.py' = 'test_knowledge_sources.py'
        'skills/codex-skill-packaging/scripts/skill_discovery.py' = 'test_skill_discovery.py'
        'skills/codex-experience-capture/scripts/evaluate_lesson.py' = 'test_evaluate_lesson.py'
        'skills/codex-self-evolution/subskills/resource-economy/compare_context.py' = 'test_compare_context.py'
    }
    foreach ($target in $requiredLinks.Keys) {
        $item = @($rows | Where-Object path -eq $target)
        $expected = $target.Substring(0, $target.LastIndexOf('/') + 1) + $requiredLinks[$target]
        if ($item.Count -ne 1 -or $expected -notin @($item[0].direct_validator_paths)) {
            throw "Missing targeted validator: $expected -> $target"
        }
    }
}
if ($report.include_aligned) {
    $progress = @($rows | Where-Object path -eq 'skills/codex-experience-capture/scripts/review_progress.py')
    $crossOwner = @($rows | Where-Object path -eq 'skills/codex-learning/scripts/test_solution_search.py')
    if ($progress.Count -ne 1 -or $crossOwner.Count -ne 1 -or 'review_progress' -notin $crossOwner[0].used_modules -or
        $crossOwner[0].path -notin $progress[0].direct_validator_paths) {
        throw 'Cross-owner import evidence does not reach the progress reader.'
    }
}
$taskReader = @($rows | Where-Object path -eq 'skills/codex-task-execution/scripts/task_outcomes.py')
if ($report.include_aligned -and ($taskReader.Count -ne 1 -or
    'skills/codex-task-execution/scripts/test_task_outcomes.py' -notin $taskReader[0].direct_validator_paths)) {
    throw 'The task evidence reader lost its dedicated validator.'
}
$pureClassifier = @($rows | Where-Object path -eq 'skills/codex-error-feedback/scripts/ErrorFeedbackClassification.ps1')
if ($pureClassifier.Count -ne 1 -or @($pureClassifier[0].risk_flags).Count -ne 0) { throw 'Quoted taxonomy terms were mistaken for executable process, network, or write behavior.' }
$backfillWriter = @($rows | Where-Object path -eq 'skills/codex-error-feedback/scripts/Invoke-ErrorFeedbackClassificationBackfill.ps1')
if ($backfillWriter.Count -ne 1 -or 'filesystem-write' -notin @($backfillWriter[0].risk_flags)) { throw 'Actual error-ledger write behavior was not retained as a filesystem-write boundary.' }
Write-Host "Functional deep evidence review test passed: $($rows.Count) rows; syntax passed=$($report.syntax_passed_count); validators=$($report.validator_link_count); information-links=$($report.information_link_count)."
