$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('unit-topology-review-' + [guid]::NewGuid().ToString('N')) -Create
$script = Join-Path $root 'skills\codex-architecture-iteration\scripts\Invoke-UnitTopologyReview.ps1'
$scriptText = Get-Content -LiteralPath $script -Raw -Encoding UTF8
if ($scriptText -notmatch 'ls-files --cached --others --exclude-standard' -or $scriptText -notmatch 'Test-GitVisibleFile') {
    throw 'Unit topology review does not constrain canonical units to the Git-visible inventory.'
}

try {
    $review = & $script -ProjectRoot $fixture -ArchitectureRoot $root -Apply | ConvertFrom-Json
    if ($review.result -ne 'analyzed' -or $review.principle -ne 'information-functional-unit') {
        throw 'Unit topology review did not establish the information/functional unit contract.'
    }
    if ($review.information_unit_count -lt 1 -or $review.functional_unit_count -lt 1) {
        throw 'Unit topology review did not detect both information and functional units.'
    }
    $registeredRuntime = @($review.architecture_fit_review.rows | Where-Object { $_.unit_type -eq 'functional' -and ([string]$_.path).Replace('\','/') -eq 'agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1' })
    if ($registeredRuntime.Count -ne 1 -or $registeredRuntime[0].actual_function_evidence_score -lt 1) {
        throw 'Unit topology review omitted the registered Agent runtime functional unit or its actual-function evidence.'
    }
    . (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
    $checks = Get-CurrentUnitChecks $root
    foreach ($fit in $review.architecture_fit_review.rows) {
        $proof = $fit.local_verification
        $current = $checks[$fit.path.Replace('\','/')]
        $isFunction = $fit.unit_type -eq 'functional'
        $applicable = $null -ne $current -and (
            ($isFunction -and $fit.owner_aligned -and $fit.inferred_owner -ceq $current.owner -and $current.scope -ne 'historical') -or
            ($fit.unit_type -eq 'knowledge-information' -and -not $fit.review_owner -and $current.scope -eq 'historical' -and -not $current.owner)
        )
        if ([bool]$proof -ne $applicable) { throw "Missing or misapplied check: $($fit.path)" }
        if ($isFunction -and ($fit.actual_function_evidence -contains 'verified-local-behavior') -ne $applicable) {
            throw "Incorrect behavioral evidence: $($fit.path)"
        }
        if (-not $proof) { continue }
        foreach ($field in 'scope','case','validator','binding') {
            if ($proof.$field -cne $current.$field) { throw "Stale $field in review: $($fit.path)" }
        }
        if (-not $isFunction -and ($fit.relation_status -ne 'verified-historical-source' -or
            ($fit.fit_status -eq 'aligned' -and $fit.optimization_action -ne 'retain-as-history-only'))) {
            throw "Historical scope was lost: $($fit.path)"
        }
    }
    if ($review.top_owner.active_count -lt 1 -or $review.top_owner.disposition -notin @('retain-current-top-owner-surface', 'requires-owner-boundary-review')) {
        throw 'Unit topology review did not report a valid top-owner disposition.'
    }
    if (-not $review.naming_review.required -or $review.naming_review.rule -notmatch 'user, model, and local experience-system collaboration') {
        throw 'Unit topology review did not require separate naming clarity evaluation.'
    }
    if (($review.top_owner.decision_rule -notmatch 'current authorization') -or ($review.naming_review.rule -notmatch 'config/skill-name-migrations.json') -or ($review.bidirectional_link_health.interpretation -notmatch 'not an automatic defect')) {
        throw 'Unit topology review weakened owner authorization, naming migration, or link-gap interpretation.'
    }
    if (-not $review.information_change_review.every_review_checks_information_units -or -not $review.information_change_review.current_architecture_fit_checked) {
        throw 'Unit topology review did not check information units on every review against the current Agent architecture.'
    }
    if ($review.architecture_fit_review.checked_unit_count -lt ($review.information_unit_count + $review.functional_unit_count)) {
        throw 'Unit topology review did not inspect every detected information and functional unit for current-architecture fit.'
    }
    if ($review.input_quality_gate.status -notin @('passed', 'passed-with-quarantine') -or $review.input_quality_gate.structural_error_count -ne 0 -or -not $review.input_quality_gate.accepted_for_learning) {
        throw 'Unit topology review input-quality gate did not protect learning inputs.'
    }
    if ($review.structural_reasonableness_review.status -eq 'failed' -or $review.structural_reasonableness_review.actual_function_evidence_checked -lt $review.functional_unit_count -or $review.structural_reasonableness_review.decision_rule -notmatch 'path placement alone never proves functional fit') {
        throw 'Unit topology review did not perform structural reasonableness and actual-function checks.'
    }
    if (-not $review.self_deep_check.checked -or $review.self_deep_check.owner -ne 'codex-self-evolution/self-deep-check' -or -not $review.self_deep_check.top_down.checked -or -not $review.self_deep_check.bottom_up.checked -or $review.self_deep_check.top_down.timing_metric_rows -lt $review.functional_unit_count -or $review.self_deep_check.repair_routes.error_feedback_peer -ne 'codex-error-feedback') {
        throw 'Self-deep-check owner route is missing or not connected to the error-feedback peer.'
    }
    if ($review.self_deep_check.scope_coverage.status -ne 'passed' -or $review.self_deep_check.scope_coverage.covered_scope_count -ne $review.self_deep_check.scope_coverage.required_scope_count -or $review.self_deep_check.scope_coverage.top_down_covered -ne $review.self_deep_check.scope_coverage.required_scope_count -or $review.self_deep_check.scope_coverage.bottom_up_covered -ne $review.self_deep_check.scope_coverage.required_scope_count) {
        throw 'Self-deep-check did not prove complete error-feedback review-scope coverage.'
    }
    $missingTiming = @($review.architecture_fit_review.rows | Where-Object { $_.unit_type -eq 'functional' -and -not $_.timing_metrics })
    if ($missingTiming.Count -gt 0) { throw "Functional units missing timing metrics: $($missingTiming.Count)" }
    if (-not (Test-Path -LiteralPath (Join-Path $fixture $review.output))) {
        throw 'Unit topology review did not persist its project-local output.'
    }
    Write-Host 'Unit topology review test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
