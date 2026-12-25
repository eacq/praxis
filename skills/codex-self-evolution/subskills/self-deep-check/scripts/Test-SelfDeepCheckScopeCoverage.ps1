$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..\..')).Path
$controller = Join-Path $PSScriptRoot 'Invoke-SelfDeepCheckScopeCoverage.ps1'
$contractPath = Join-Path $PSScriptRoot '..\references\review-scope-coverage-contract.json'
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('self-deep-check-scope-' + [guid]::NewGuid().ToString('N')) -Create

try {
    $baseline = & $controller -ProjectRoot $root -ContractPath $contractPath | ConvertFrom-Json
    if ($baseline.status -ne 'passed' -or $baseline.covered_scope_count -ne $baseline.required_scope_count -or $baseline.top_down_covered -ne $baseline.required_scope_count -or $baseline.bottom_up_covered -ne $baseline.required_scope_count) {
        throw 'Canonical self-deep-check scope coverage did not pass.'
    }
    $summary = & $controller -ProjectRoot $root -ContractPath $contractPath -SummaryOnly | ConvertFrom-Json
    if ($summary.status -ne 'passed' -or $summary.detail -ne 'summary' -or $summary.PSObject.Properties.Name -contains 'rows' -or $summary.resource_metrics.files_read -ge $summary.resource_metrics.evidence_checks -or $summary.resource_metrics.provider_token_usage -ne 'measured-by-comprehensive-resource-ledger') {
        throw 'Scope coverage summary/resource-economy contract failed.'
    }

    $contract = Get-Content -LiteralPath $contractPath -Raw -Encoding UTF8 | ConvertFrom-Json
    # Mutate only the local declaration. Other scopes are immaterial to this focused fixture.
    $consumer = Join-Path $fixture 'skills/codex-error-feedback/SKILL.md'
    New-Item -ItemType Directory -Force -Path (Split-Path $consumer) | Out-Null
    $skill = Get-Content -LiteralPath (Join-Path $root 'skills/codex-error-feedback/SKILL.md') -Raw -Encoding UTF8
    $synonym = $skill -replace 'Before repair, use', 'Start the incident record with'
    $cases = [ordered]@{
        paraphrase = $synonym
        noRegistration = $skill.Replace('<!-- action:register -->','')
        missingTool = $skill.Replace('scripts/New-ErrorFeedbackReport.ps1','removed')
        reversed = $skill.Replace(':register -->',':swap -->').Replace(':repair -->',':register -->').Replace(':swap -->',':repair -->')
        noRepair = $skill.Replace('<!-- action:repair -->','')
        noVerification = $skill.Replace('<!-- action:verify -->','')
        proseOnly = 'Create the initial report before repair'
    }
    foreach ($case in $cases.GetEnumerator()) {
        [IO.File]::WriteAllText($consumer, $case.Value, [Text.UTF8Encoding]::new($false))
        $one = & $controller -ProjectRoot $fixture -ContractPath $contractPath | ConvertFrom-Json
        $signal = @($one.rows | Where-Object id -eq 'user-report-ingress' | ForEach-Object evidence | Where-Object role -eq 'consumer')
        if ($signal.Count -ne 1 -or $signal[0].matched -ne ($case.Key -eq 'paraphrase')) { throw "Incorrect report action check: $($case.Key)" }
    }

    $contract.scopes = @($contract.scopes | Where-Object id -ne 'fixture-local-isolation')
    $omittedPath = Join-Path $fixture 'omitted-scope.json'
    [IO.File]::WriteAllText($omittedPath, (($contract | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $omitted = & $controller -ProjectRoot $root -ContractPath $omittedPath | ConvertFrom-Json
    if ($omitted.status -ne 'failed' -or 'fixture-local-isolation' -notin @($omitted.missing_scope_ids)) {
        throw 'The omitted-scope fixture was not rejected.'
    }

    $contract = Get-Content -LiteralPath $contractPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $contract.scopes = @($contract.scopes | Where-Object id -ne 'classification-ledger-coverage')
    $omittedLedgerPath = Join-Path $fixture 'omitted-classification-ledger-scope.json'
    [IO.File]::WriteAllText($omittedLedgerPath, (($contract | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $omittedLedger = & $controller -ProjectRoot $root -ContractPath $omittedLedgerPath | ConvertFrom-Json
    if ($omittedLedger.status -ne 'failed' -or 'classification-ledger-coverage' -notin @($omittedLedger.missing_scope_ids)) {
        throw 'The omitted error-classification ledger scope was not rejected.'
    }

    $contract = Get-Content -LiteralPath $contractPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $contract.scopes[0].evidence[0].contains = 'content-that-must-not-exist'
    $evidencePath = Join-Path $fixture 'missing-evidence.json'
    [IO.File]::WriteAllText($evidencePath, (($contract | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $missingEvidence = & $controller -ProjectRoot $root -ContractPath $evidencePath | ConvertFrom-Json
    if ($missingEvidence.status -ne 'failed' -or $missingEvidence.incomplete_scope_count -lt 1) {
        throw 'The missing-evidence fixture was not rejected.'
    }

    $contract = Get-Content -LiteralPath $contractPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $contract.scopes[0].review_directions = @('top-down')
    $directionPath = Join-Path $fixture 'missing-direction.json'
    [IO.File]::WriteAllText($directionPath, (($contract | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $missingDirection = & $controller -ProjectRoot $root -ContractPath $directionPath | ConvertFrom-Json
    if ($missingDirection.status -ne 'failed' -or $missingDirection.incomplete_scope_count -lt 1) {
        throw 'The missing bottom-up direction fixture was not rejected.'
    }
    Write-Host 'Self-deep-check scope coverage and omitted-scope fixtures passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
