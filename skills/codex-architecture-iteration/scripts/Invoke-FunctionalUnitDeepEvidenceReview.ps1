[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$ArchitectureRoot = '',
    [switch]$IncludeAligned,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath $ProjectRoot).Path
if ([string]::IsNullOrWhiteSpace($ArchitectureRoot)) { $ArchitectureRoot = $project }
$architecture = (Resolve-Path -LiteralPath $ArchitectureRoot).Path
$topologyPath = Join-Path $project '.codex\project\unit-topology-review.json'
if (-not (Test-Path -LiteralPath $topologyPath -PathType Leaf)) { throw "Missing topology review: $topologyPath" }
$topology = Get-Content -LiteralPath $topologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
Assert-CurrentTopology $architecture $topology
$rows = @($topology.architecture_fit_review.rows | Where-Object { $_.unit_type -eq 'functional' -and ($IncludeAligned -or $_.fit_status -ne 'aligned') })

. (Join-Path $PSScriptRoot '../../../scripts/Assert-CodexSourceSyntax.ps1')
function Test-InterpretedSyntax([string]$Path) {
    try {
        Assert-CodexSourceSyntax $Path ([IO.Path]::GetFileName($Path))
        [ordered]@{ status = 'passed'; error_count = 0; errors = @() }
    } catch [System.Management.Automation.CommandNotFoundException] {
        [ordered]@{ status = 'unavailable'; error_count = 0; errors = @([string]$_.Exception.Message) }
    } catch {
        [ordered]@{ status = 'failed'; error_count = 1; errors = @([string]$_.Exception.Message) }
    }
}

function Get-MatchCount([string]$Text, [string]$Pattern) {
    return [regex]::Matches($Text, $Pattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [Text.RegularExpressions.RegexOptions]::Multiline).Count
}

$functionalRows = @($topology.architecture_fit_review.rows | Where-Object unit_type -eq 'functional')
$pythonPaths = @($functionalRows | Where-Object {
    $_.path -like '*.py' -and ($IncludeAligned -or $_.fit_status -ne 'aligned' -or $_.path -match '[\\/]test_[^\\/]+\.py$')
} | ForEach-Object path)
$pythonReview = Get-CodexPythonSourceReview $architecture $pythonPaths
$testImports = @{}
foreach ($path in $pythonReview.Keys) {
    $key = $path.Replace('\','/')
    if ($key -match '/test_[^/]+\.py$') { $testImports[$key] = @($pythonReview[$path].used_modules) }
}

# Direct references and an owner's broader regression suite are different evidence.
# Index test sources once. A unit cannot act as its own external validator.
[string[]]$tests = @(& git -C $architecture -c core.quotePath=false ls-files --cached --others --exclude-standard -- skills scripts agent/80-maintenance)
if ($LASTEXITCODE -ne 0) { throw 'Cannot establish the validator inventory.' }
# git ls-files groups untracked paths before tracked paths. Keep the bounded
# owner sample independent of the index, checkout state and current culture.
[Array]::Sort($tests, [StringComparer]::Ordinal)
$testByOwner = @{}
. (Join-Path $PSScriptRoot 'ReviewSourceBindings.ps1')
$referenceIndex = New-ReviewReferenceIndex $functionalRows
$validatorsByUnit = @{}
foreach ($test in $tests) {
    # Reviewed checks are bound separately. Source literals in their fixtures are not promotion evidence.
    if ($test -like 'scripts/unit_checks/*') { continue }
    if ($test -ne 'scripts/validate.ps1' -and $test -notmatch '/(?:(?:Test-|test_)[^/]+|[^/]+\.test)\.(?:ps1|py|js|mjs|ts)$') { continue }
    $location = Join-Path $architecture $test
    if (-not [IO.File]::Exists($location)) { continue }
    $text = [IO.File]::ReadAllText($location, [Text.Encoding]::UTF8)
    if ($test -eq 'scripts/validate.ps1') {
        # Only direct test invocations are evidence. Ignore source lists and comments.
        $text = ($text -split '\r?\n' | Where-Object {
            $_ -match '^\s*& (?:\$python (?:-\S+ |utf8 )*)?\(Join-Path \$root .*[/\\](?:Test-[^/\\]+\.ps1|test_[^/\\]+\.py)[''"]\)'
        }) -join [Environment]::NewLine
    } elseif ($test -eq 'skills/codex-architecture-iteration/scripts/Test-FunctionalUnitDeepEvidenceReview.ps1') {
        # This test inspects report links, not the behavior of the implementations named as expectations.
        $text = ''
    }
    # Prefer the real sibling. Cross-owner references require a unique local module and a used symbol.
    # Neither text nor an import declares that the test has run.
    $importTargets = @()
    if ($testImports.ContainsKey($test)) {
        $directory = $test.Substring(0, $test.LastIndexOf('/') + 1)
        foreach ($module in @($testImports[$test])) {
            $sibling = "$directory$module.py"
            if (-not $module -or $sibling -eq $test) { continue }
            if ($referenceIndex.paths.ContainsKey($sibling)) {
                $importTargets += $referenceIndex.paths[$sibling]
            } elseif ($test -notmatch '/upstream/' -and $module -cmatch '^[a-zA-Z_]\w*$') {
                $resolved = $referenceIndex.unique["$module.py"]
                if ($resolved -and $resolved -notmatch '/upstream/' -and $resolved -cne $test -and
                    [IO.Path]::GetFileName($resolved) -ceq "$module.py") {
                    $importTargets += $referenceIndex.paths[$resolved]
                }
            }
        }
    }
    if ($test -match '^skills/([^/]+)/' -and [IO.Path]::GetFileName($test) -ne 'Test-HighRiskSafetyBoundaries.ps1') {
        $testByOwner[$Matches[1]] = @($testByOwner[$Matches[1]] | Where-Object { $_ }) + $test
    }
    foreach ($target in @(Get-ReviewUnitReferences $referenceIndex $text $test) + $importTargets) {
        $path = $target.path.Replace('\','/')
        if (-not $validatorsByUnit.ContainsKey($path)) { $validatorsByUnit[$path] = [Collections.Generic.List[string]]::new() }
        $validatorsByUnit[$path].Add($test)
    }
}
$infoRows = @($topology.architecture_fit_review.rows | Where-Object { $_.unit_type -ne 'functional' })
$policyEvidenceMap = Get-PolicyReviewBindings $architecture
# Reuse exact information references from this verified topology snapshot.
$informationByUnit = @{}
foreach ($info in $infoRows) {
    foreach ($link in $info.related_functional_units) {
        $key = $link.path.Replace('\','/')
        if (-not $informationByUnit.ContainsKey($key)) { $informationByUnit[$key] = [Collections.Generic.HashSet[string]]::new() }
        [void]$informationByUnit[$key].Add([string]$info.path)
    }
}
$results = @()
foreach ($row in $rows) {
    $relative = ([string]$row.path).Replace('/', '\')
    $relativeKey = $relative.Replace('\', '/').ToLowerInvariant()
    $explicitPolicyEvidence = if ($policyEvidenceMap.ContainsKey($relativeKey)) { $policyEvidenceMap[$relativeKey] } else { $null }
    $fullPath = Join-Path $architecture $relative
    $exists = Test-Path -LiteralPath $fullPath -PathType Leaf
    $text = if ($exists) { Get-Content -LiteralPath $fullPath -Raw -Encoding UTF8 } else { '' }
    $extension = [IO.Path]::GetExtension($relative).ToLowerInvariant()
    $isUpstream = $relative -match '\\upstream\\'
    $isScript = $extension -in @('.ps1', '.py', '.js', '.mjs', '.ts')
    $isSkill = [IO.Path]::GetFileName($relative) -eq 'SKILL.md'
    $owner = [string]$row.inferred_owner
    if ([string]::IsNullOrWhiteSpace($owner) -and $explicitPolicyEvidence) { $owner = [string]$explicitPolicyEvidence.owner }
    $ownerSkill = if ($owner) { Join-Path $architecture "skills\$owner\SKILL.md" } else { $null }
    $ownerContract = if ($ownerSkill -and (Test-Path -LiteralPath $ownerSkill -PathType Leaf)) { Get-Content -LiteralPath $ownerSkill -Raw -Encoding UTF8 } else { '' }
    $syntax = [ordered]@{ status = 'not-applicable'; error_count = 0; errors = @() }
    $parsedEffects = @()
    if ($exists -and $extension -eq '.ps1') {
        $inspection = Get-CodexPowerShellSourceReview $fullPath
        $syntax = $inspection.syntax
        $parsedEffects = $inspection.effects
    } elseif ($exists -and $extension -eq '.py') {
        $inspection = $pythonReview[$row.path]
        if (-not $inspection -or $inspection.sha256 -ne $row.content_hash) { throw "Python review source changed: $relative" }
        $syntax = $inspection.syntax
        $parsedEffects = @($inspection.storage_effects)
    } elseif ($exists -and $extension -in @('.js', '.mjs')) { $syntax = Test-InterpretedSyntax $fullPath }
    $entrypointEvidence = Get-MatchCount $text '^\s*(param\s*\(|function\s+|def\s+|class\s+|if\s+__name__\s*==|module\.exports|export\s+|main\s*\(|Invoke-|New-|Test-|Get-|Set-|Write-|return\b)'
    $outputEvidence = Get-MatchCount $text '(Write-Output|Write-Host|ConvertTo-Json|return\b|print\(|console\.|module\.exports|export\s+)'
    $contractEvidence = Get-MatchCount $text '(^---\s*$|^name:\s*\S+|^description:\s*\S+|trigger|route|input|output|verification|acceptance|boundary|contract|workflow|quality)'
    $sectionEvidence = Get-MatchCount $text '^#{1,4}\s+[^\r\n]+'
    $ownerTestEvidence = @($testByOwner[$owner] | Where-Object { $_ -and $_ -ine $relativeKey } | Select-Object -First 10)
    $mappedValidatorEvidence = @()
    if ($explicitPolicyEvidence) {
        if ($explicitPolicyEvidence.owner -cne $owner -or
            ($explicitPolicyEvidence.validators -join '|') -cne (@($row.policy_validators | Where-Object { $_ }) -join '|')) {
            throw "Policy owner or validator changed after topology review: $relativeKey"
        }
        $mappedValidatorEvidence = @($explicitPolicyEvidence.validators)
    }
    $targeted = @(
        if ($validatorsByUnit.ContainsKey($relativeKey)) { $validatorsByUnit[$relativeKey] }
    )
    # A policy needs a declared validator backed by an actual source reference.
    # Other checks may mention it as an example or a routing dependency.
    [string[]]$directPaths = if ($explicitPolicyEvidence) { @($mappedValidatorEvidence | Sort-Object -Unique) }
        else { @($targeted | Sort-Object -Unique) }
    $directPaths = [string[]]@($directPaths | Where-Object { $_ })
    [Array]::Sort($directPaths, [StringComparer]::Ordinal)
    $ownerPaths = @($ownerTestEvidence | Where-Object { $_ -notin $directPaths })
    $linkScope = if ($directPaths.Count) { 'targeted-reference' } elseif ($ownerPaths.Count) { 'owner-suite-only' } else { 'none' }
    $informationEvidence = @(if ($exists -and $informationByUnit.ContainsKey($relativeKey)) {
        $informationByUnit[$relativeKey] | Sort-Object
    })
    $evidenceKinds = @()
    if ($exists -and $isScript -and $syntax.status -eq 'passed') { $evidenceKinds += 'source-syntax-passed' }
    if ($entrypointEvidence -gt 0) { $evidenceKinds += 'callable-or-entrypoint-structure' }
    if ($outputEvidence -gt 0) { $evidenceKinds += 'observable-output-or-return' }
    if ($isSkill -and $row.typed_skill_contract -is [bool] -and $row.typed_skill_contract) { $evidenceKinds += 'typed-contract-frontmatter' }
    if ($isSkill -and $sectionEvidence -ge 3 -and $contractEvidence -ge 4) { $evidenceKinds += 'contract-sections' }
    if ($ownerContract) { $evidenceKinds += 'owner-contract-present' }
    if ($explicitPolicyEvidence) { $evidenceKinds += 'explicit-policy-owner-mapping' }
    if ($directPaths.Count) { $evidenceKinds += 'validator-link' }
    elseif ($ownerPaths.Count) { $evidenceKinds += 'owner-regression-suite' }
    if ($informationEvidence.Count -gt 0) { $evidenceKinds += 'semantic-information-link' }
    if ($isUpstream) { $evidenceKinds += 'upstream-contained-under-owner' }
    $riskFlags = @()
    if ($isScript) {
        $isSelfEvidenceDetector = $relative.Replace('\', '/') -eq 'skills/codex-architecture-iteration/scripts/Invoke-FunctionalUnitDeepEvidenceReview.ps1'
        $credentialAccess =
            (-not $isSelfEvidenceDetector -and $text -match '(?i)(os\.environ(?:\.get)?\(|os\.getenv\(|GetEnvironmentVariable\(|Get-Item\s+env:|\$env:)[^\r\n]{0,160}(api[_-]?key|secret|password|token|cookie)') -or
            ($text -match '(?i)(Authorization|Bearer)[^\r\n]{0,160}(requests\.|urllib\.request|fetch\(|axios|headers|header)') -or
            (-not $isSelfEvidenceDetector -and $text -match '(?i)(ProtectData|UnprotectData|ConvertTo-SecureString|Set-Secret|CredentialManager)') -or
            ($text -match '(?i)ENV_VARS' -and $text -match '(?i)os\.getenv\(\s*name\s*\)') -or
            ($text -match '(?i)credential_candidates' -and $text -match '(?i)os\.environ\.get')
        if ($credentialAccess) { $riskFlags += 'credential-or-auth' }
        $riskFlags += $parsedEffects
        if ($extension -ne '.ps1') {
            if ($text -match '(?i)urllib\.request|requests\.|urlopen\(|subprocess|fetch\(|axios') { $riskFlags += 'external-or-process' }
            if ($text -match '(?i)(pip\s+install|npm\s+install)') { $riskFlags += 'installation-or-destructive-intent' }
        }
        if ($extension -in '.js','.mjs','.ts') {
            $riskFlags += @(Get-CodexBrowserTransferEffects $text)
            if ($text -match '\b(writeFile|appendFile|mkdir|copyFile|createWriteStream|unlink|rename|rm|rmdir)(Sync)?\(') {
                $riskFlags += 'filesystem-write'
            }
            if ($text -match '\b(unlink|rename|rm|rmdir)(Sync)?\(') { $riskFlags += 'installation-or-destructive-intent' }
        }
    }
    $hardError = -not $exists -or $syntax.status -eq 'failed'
    $policyEvidenceCandidate = $exists -and $explicitPolicyEvidence -and $mappedValidatorEvidence.Count -gt 0
    $classification = if ($hardError) { 'error-or-broken-source' }
        elseif ($policyEvidenceCandidate) { 'current-owner-policy-candidate' }
        elseif ($isScript -and $syntax.status -eq 'passed' -and ($outputEvidence -gt 0 -or $directPaths.Count -gt 0)) { 'behavior-evidence-candidate' }
        elseif ($isSkill -and $contractEvidence -ge 4 -and $ownerContract) { if ($isUpstream) { 'indirectly-owner-governed-contract' } else { 'current-owner-contract-candidate' } }
        elseif ($isUpstream -and $exists) { 'upstream-review-target' }
        else { 'evidence-insufficient' }
    $results += [ordered]@{
        path = $relative.Replace('\', '/')
        content_hash = $row.content_hash
        owner = $owner
        upstream = $isUpstream
        skill_route = $row.skill_route
        kind = if ($isScript) { 'script-or-implementation' } elseif ($isSkill) { 'skill-contract' } else { 'other' }
        exists = $exists
        syntax = $syntax
        used_modules = @(if ($extension -eq '.py' -and -not $isUpstream) { $inspection.used_modules })
        evidence_kinds = @($evidenceKinds | Sort-Object -Unique)
        evidence_count = @($evidenceKinds | Sort-Object -Unique).Count
        validator_paths = @($directPaths + $ownerPaths)
        validator_scope = $linkScope
        direct_validator_paths = $directPaths
        owner_regression_paths = $ownerPaths
        validator_execution = 'not-run-by-review'
        local_verification = $row.local_verification
        information_paths = @($informationEvidence | Select-Object -Unique)
        risk_flags = @($riskFlags | Select-Object -Unique)
        execution_boundary = if ($riskFlags.Count -gt 0) { 'do-not-auto-execute; require owner gate and safe/dry-run verification' } else { 'read-only static evidence is sufficient for this pass; runtime execution remains owner-gated' }
        classification = $classification
        action = if ($classification -eq 'error-or-broken-source') { 'route-to-codex-error-feedback-and-repair' } elseif ($classification -in @('behavior-evidence-candidate', 'current-owner-policy-candidate', 'current-owner-contract-candidate')) { 'owner-validate-before-release' } elseif ($classification -eq 'indirectly-owner-governed-contract') { 'retain-as-candidate-and-check-parent-owner' } else { 'keep-quarantined-and-request-specific-evidence' }
    }
}
Assert-CurrentTopology $architecture $topology
$summary = [ordered]@{
    snapshot = $topology.snapshot
    include_aligned = [bool]$IncludeAligned
    schema_version = 1
    result = 'analyzed'
    source = if ($IncludeAligned) { '.codex/project/unit-topology-review.json all functional rows (aligned and review-needed)' } else { '.codex/project/unit-topology-review.json quarantined functional rows' }
    checked_count = $results.Count
    missing_source_count = @($results | Where-Object { -not $_.exists }).Count
    syntax_unavailable_count = @($results | Where-Object { $_.syntax.status -eq 'unavailable' }).Count
    syntax_failed_count = @($results | Where-Object { $_.syntax.status -eq 'failed' }).Count
    syntax_passed_count = @($results | Where-Object { $_.syntax.status -eq 'passed' }).Count
    validator_link_count = @($results | Where-Object { @($_.validator_paths).Count -gt 0 }).Count
    targeted_reference_count = @($results | Where-Object validator_scope -eq 'targeted-reference').Count
    owner_suite_only_count = @($results | Where-Object validator_scope -eq 'owner-suite-only').Count
    no_validator_count = @($results | Where-Object validator_scope -eq 'none').Count
    information_link_count = @($results | Where-Object { @($_.information_paths).Count -gt 0 }).Count
    classification_counts = @($results | ForEach-Object { [string]$_.classification } | Group-Object | Sort-Object Name | ForEach-Object { $groupName = [string]$_.Name; $groupCount = [int]$_.Count; [ordered]@{ classification = $groupName; count = $groupCount } })
    owner_counts = @($results | ForEach-Object { [string]$_.owner } | Group-Object | Sort-Object Count -Descending | ForEach-Object { $groupName = [string]$_.Name; $groupCount = [int]$_.Count; [ordered]@{ owner = $groupName; count = $groupCount } })
    decision_rule = 'Broken sources require repair. Syntax plus output or a targeted reference identifies a behavior candidate. A reference records a possible check, never an executed test. Upstream material remains under its parent owner.'
    rows = $results
    generated_at = [DateTime]::UtcNow.ToString('o')
}
if ($Apply) {
    $dir = Join-Path $project '.codex\project'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $out = Join-Path $dir 'functional-unit-deep-evidence-review.json'
    [IO.File]::WriteAllText($out, (($summary | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $summary['output'] = '.codex/project/functional-unit-deep-evidence-review.json'
}
$summary | ConvertTo-Json -Depth 10
