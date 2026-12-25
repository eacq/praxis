[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$ContractPath = '',
    [string]$OutputPath = '',
    [switch]$Apply,
    [switch]$SummaryOnly,
    [switch]$FailOnIncomplete
)

$ErrorActionPreference = 'Stop'
$stopwatch = [Diagnostics.Stopwatch]::StartNew()
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not $ContractPath) {
    $ContractPath = Join-Path $PSScriptRoot '..\references\review-scope-coverage-contract.json'
}
$contractFull = (Resolve-Path -LiteralPath $ContractPath).Path
$contract = Get-Content -LiteralPath $contractFull -Raw -Encoding UTF8 | ConvertFrom-Json
if ($contract.model -ne 'review-scope-coverage') { throw 'Review scope coverage contract model is invalid.' }
$ledgerCoverageScript = Join-Path $root 'skills\codex-error-feedback\scripts\Test-ErrorFeedbackLedgerCoverage.ps1'
$ledgerWatch = [Diagnostics.Stopwatch]::StartNew()
$ledgerCoverage = if (Test-Path -LiteralPath $ledgerCoverageScript -PathType Leaf) {
    & $ledgerCoverageScript -ProjectRoot $root | ConvertFrom-Json
} else {
    [pscustomobject]@{ status='failed'; report_count=0; covered_count=0; incomplete_count=1; findings=@('missing-ledger-coverage-validator') }
}

$ledgerWatch.Stop()

function Resolve-GovernedPath([string]$RelativePath) {
    $full = [IO.Path]::GetFullPath((Join-Path $root $RelativePath))
    if (-not $full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Review scope evidence escaped project root: $RelativePath"
    }
    return $full
}

# Bind evidence to the numbered workflow, not to a sentence in one language.
function Test-ReportActionOrder([string]$Text, [string[]]$Actions) {
    if (($Actions -join ',') -cne 'register,repair,verify') { return $false }
    $steps = [regex]::Matches($Text, '(?m)^[ \t]*(\d+)\.[ \t]+<!-- action:(register|repair|verify) -->[ \t]+([^\r\n]+)')
    if ($steps.Count -ne $Actions.Count) { return $false }
    $lastNumber = 0
    for ($i=0; $i -lt $steps.Count; $i++) {
        $step = $steps[$i]
        $number = [int]$step.Groups[1].Value
        $action = $step.Groups[2].Value
        $description = $step.Groups[3].Value
        if ($number -le $lastNumber -or $action -cne $Actions[$i] -or -not $description.Trim()) { return $false }
        if ($action -eq 'register' -and $description -notmatch '`scripts/New-ErrorFeedbackReport\.ps1(?:\s|`)') { return $false }
        if ($action -eq 'verify' -and $description -notmatch '`scripts/Complete-ErrorFeedbackRepair\.ps1(?:\s|`)') { return $false }
        $lastNumber = $number
    }
    return $true
}

$rows = New-Object System.Collections.Generic.List[object]
$contentCache = @{}
$filesRead = 0
$contentCacheHits = 0
$evidenceCheckCount = 0
$scopeIds = @($contract.scopes | ForEach-Object { [string]$_.id })
$missingScopeIds = @($contract.required_scope_ids | Where-Object { [string]$_ -notin $scopeIds })
$duplicateScopeIds = @($scopeIds | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
$missingDimensionValues = New-Object System.Collections.Generic.List[object]

foreach ($dimensionProperty in @($contract.required_dimension_values.PSObject.Properties)) {
    $observed = @($contract.scopes | ForEach-Object {
        $property = $_.coverage.PSObject.Properties[$dimensionProperty.Name]
        if ($property) { @($property.Value) }
    } | Where-Object { $_ } | ForEach-Object { [string]$_ } | Sort-Object -Unique)
    foreach ($requiredValue in @($dimensionProperty.Value)) {
        if ([string]$requiredValue -notin $observed) {
            $missingDimensionValues.Add([pscustomobject]@{ dimension = $dimensionProperty.Name; value = [string]$requiredValue })
        }
    }
}

foreach ($scope in @($contract.scopes)) {
    $scopeFindings = New-Object System.Collections.Generic.List[string]
    $directions = @($scope.review_directions | ForEach-Object { [string]$_ })
    foreach ($requiredDirection in @($contract.required_review_directions)) {
        if ([string]$requiredDirection -notin $directions) { $scopeFindings.Add("missing-review-direction:$requiredDirection") }
    }
    $roles = @($scope.evidence | ForEach-Object { [string]$_.role })
    foreach ($requiredRole in @($contract.required_evidence_roles)) {
        if ([string]$requiredRole -notin $roles) { $scopeFindings.Add("missing-evidence-role:$requiredRole") }
    }

    $evidenceRows = New-Object System.Collections.Generic.List[object]
    foreach ($evidence in @($scope.evidence)) {
        $evidenceCheckCount++
        $relative = ([string]$evidence.path).Replace('\','/')
        $full = Resolve-GovernedPath $relative
        $exists = Test-Path -LiteralPath $full -PathType Leaf
        $matched = $false
        if ($exists) {
            if ($contentCache.ContainsKey($full)) {
                $content = [string]$contentCache[$full]
                $contentCacheHits++
            } else {
                $content = Get-Content -LiteralPath $full -Raw -Encoding UTF8
                $contentCache[$full] = $content
                $filesRead++
            }
            if ($scope.id -eq 'user-report-ingress' -and $evidence.role -eq 'consumer') {
                $matched = $relative -eq 'skills/codex-error-feedback/SKILL.md' -and
                    (Test-ReportActionOrder $content @($evidence.ordered_actions))
            } else {
                $matched = -not [string]::IsNullOrWhiteSpace([string]$evidence.contains) -and
                    $content.Contains([string]$evidence.contains)
            }
        }
        if (-not $exists) { $scopeFindings.Add("missing-evidence-path:$relative") }
        elseif (-not $matched) { $scopeFindings.Add("missing-evidence-content:$relative") }
        $evidenceRows.Add([pscustomobject]@{
            role = [string]$evidence.role
            path = $relative
            required_content = if ($evidence.ordered_actions) { $evidence.ordered_actions -join ' -> ' } else { [string]$evidence.contains }
            exists = [bool]$exists
            matched = [bool]$matched
        })
    }

    $rows.Add([pscustomobject]@{
        id = [string]$scope.id
        status = if ($scopeFindings.Count -eq 0) { 'covered' } else { 'incomplete' }
        review_directions = $directions
        coverage = $scope.coverage
        evidence = @($evidenceRows | ForEach-Object { $_ })
        findings = @($scopeFindings | ForEach-Object { $_ })
    })
}

$incompleteRows = @($rows | Where-Object status -ne 'covered')
$status = if ($missingScopeIds.Count -eq 0 -and $duplicateScopeIds.Count -eq 0 -and $missingDimensionValues.Count -eq 0 -and $incompleteRows.Count -eq 0 -and $ledgerCoverage.status -eq 'passed') { 'passed' } else { 'failed' }
$stopwatch.Stop()
$result = [ordered]@{
    schema_version = 1
    result = 'review-scope-coverage'
    status = $status
    mechanism = [string]$contract.mechanism
    owner = [string]$contract.owner
    required_scope_count = @($contract.required_scope_ids).Count
    declared_scope_count = @($contract.scopes).Count
    covered_scope_count = @($rows | Where-Object status -eq 'covered').Count
    incomplete_scope_count = $incompleteRows.Count
    incomplete_scope_ids = @($incompleteRows | ForEach-Object id)
    missing_scope_ids = $missingScopeIds
    duplicate_scope_ids = $duplicateScopeIds
    missing_dimension_values = @($missingDimensionValues | ForEach-Object { $_ })
    top_down_covered = @($rows | Where-Object { 'top-down' -in @($_.review_directions) -and $_.status -eq 'covered' }).Count
    bottom_up_covered = @($rows | Where-Object { 'bottom-up' -in @($_.review_directions) -and $_.status -eq 'covered' }).Count
    error_feedback_ledger = [ordered]@{
        status = $ledgerCoverage.status
        coverage_gap = $ledgerCoverage.coverage_gap
        report_count = $ledgerCoverage.report_count
        covered_count = $ledgerCoverage.covered_count
        incomplete_count = $ledgerCoverage.incomplete_count
    }
    detail = if ($SummaryOnly) { 'summary' } else { 'full' }
    resource_metrics = [ordered]@{
        duration_ms = [math]::Round($stopwatch.Elapsed.TotalMilliseconds, 3)
        ledger_scan_ms = [math]::Round($ledgerWatch.Elapsed.TotalMilliseconds, 3)
        evidence_checks = $evidenceCheckCount
        files_read = $filesRead
        content_cache_hits = $contentCacheHits
        provider_token_usage = 'measured-by-comprehensive-resource-ledger'
    }
    rule = 'Review completeness requires explicit scope dimensions plus producer, consumer, validator, top-down, and bottom-up evidence. Complete row inventory alone is not complete review scope.'
    next_authority_boundary = if ($status -eq 'passed') { 'owner validation and terminology admission' } else { 'repair missing scope evidence before review closeout' }
}
if (-not $SummaryOnly) { $result['rows'] = @($rows | ForEach-Object { $_ }) }

if ($Apply) {
    if (-not $OutputPath) { $OutputPath = Join-Path $root '.codex\project\self-deep-check\review-scope-coverage.json' }
    $outputFull = [IO.Path]::GetFullPath($OutputPath)
    if (-not $outputFull.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Review scope output escaped project root.' }
    $directory = Split-Path -Parent $outputFull
    if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Force -Path $directory | Out-Null }
    [IO.File]::WriteAllText($outputFull, (($result | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $result.output = $outputFull.Substring($root.Length).TrimStart('\').Replace('\','/')
}

$json = $result | ConvertTo-Json -Depth 12
if ($FailOnIncomplete -and $status -ne 'passed') { throw "Self-deep-check scope coverage failed: $json" }
$json
