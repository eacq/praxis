[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$ArchitectureRoot = '',
    [object]$ComparisonInventory,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$project = (Resolve-Path -LiteralPath $ProjectRoot).Path
if ([string]::IsNullOrWhiteSpace($ArchitectureRoot)) {
    $scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
    $ArchitectureRoot = (Resolve-Path -LiteralPath (Join-Path $scriptRoot '..\..\..')).Path
}
$architecture = (Resolve-Path -LiteralPath $ArchitectureRoot).Path
$registryPath = Join-Path $architecture 'module-registry.json'
$principlePath = Join-Path $architecture 'knowledge-vault\30-Knowledge\Information and Functional Unit Principle.md'
$knowledgeRoot = Join-Path $architecture 'knowledge-vault\30-Knowledge'
$skillsRoot = Join-Path $architecture 'skills'

foreach ($path in @($registryPath, $principlePath, $knowledgeRoot, $skillsRoot)) {
    if (-not (Test-Path -LiteralPath $path)) { throw "Unit topology review is missing required source: $path" }
}

function ConvertTo-RelativePath([string]$BasePath, [string]$FullPath) {
    $baseUri = [Uri]((Resolve-Path -LiteralPath $BasePath).Path.TrimEnd('\') + '\')
    $fullUri = [Uri](Resolve-Path -LiteralPath $FullPath).Path
    return [Uri]::UnescapeDataString($baseUri.MakeRelativeUri($fullUri).ToString()).Replace('/', '\')
}

function Test-TextReference([string]$Text, [string[]]$Terms) {
    foreach ($term in $Terms) {
        if ([string]::IsNullOrWhiteSpace($term)) { continue }
        if ($Text -match [regex]::Escape($term)) { return $true }
    }
    return $false
}

function Get-FileSha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-TextSha256([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes([string]$Text)
        return (([BitConverter]::ToString($sha.ComputeHash($bytes))) -replace '-', '').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

$gitVisiblePaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($gitPath in @(& git -C $architecture -c core.quotePath=false ls-files --cached --others --exclude-standard)) {
    if (-not [string]::IsNullOrWhiteSpace([string]$gitPath)) {
        [void]$gitVisiblePaths.Add(([string]$gitPath).Replace('\', '/'))
    }
}
if ($LASTEXITCODE -ne 0) { throw 'Unit topology review could not read the Git-visible file inventory.' }

function Test-GitVisibleFile([string]$FullPath) {
    $relative = (ConvertTo-RelativePath $architecture $FullPath).Replace('\', '/')
    return $gitVisiblePaths.Contains($relative)
}

function Compare-InventorySnapshot {
    param(
        [object[]]$Current,
        [object[]]$Previous,
        [string]$Identity = 'path'
    )
    $currentRows = @($Current)
    $previousRows = @($Previous)
    $currentMap = @{}
    $previousMap = @{}
    foreach ($row in $currentRows) { $currentMap[[string]$row.$Identity] = $row }
    foreach ($row in $previousRows) { $previousMap[[string]$row.$Identity] = $row }
    $added = @($currentRows | Where-Object { -not $previousMap.ContainsKey([string]$_.${Identity}) })
    $removed = @($previousRows | Where-Object { -not $currentMap.ContainsKey([string]$_.${Identity}) })
    $changed = @($currentRows | Where-Object {
        $key = [string]$_.${Identity}
        $previousMap.ContainsKey($key) -and [string]$previousMap[$key].content_hash -ne [string]$_.content_hash
    })
    [ordered]@{
        added = @($added)
        removed = @($removed)
        changed = @($changed)
        added_count = @($added).Count
        removed_count = @($removed).Count
        changed_count = @($changed).Count
    }
}

$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$agentRegistryPath = Join-Path $architecture 'config\global-experience-agent-registry.json'
$informationCatalogPath = Join-Path $architecture 'agent\30-resources\information\catalog.json'
$functionalCatalogPath = Join-Path $architecture 'agent\30-resources\functional\catalog.json'
$agentRegistry = Get-Content -LiteralPath $agentRegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$informationCatalog = Get-Content -LiteralPath $informationCatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$functionalCatalog = Get-Content -LiteralPath $functionalCatalogPath -Raw -Encoding UTF8 | ConvertFrom-Json
$timingInventoryPath = Join-Path $project '.codex\project\timing-analysis\functional-unit-timing-ledger.json'
if (-not (Test-Path -LiteralPath $timingInventoryPath -PathType Leaf)) {
    $timingInventoryPath = Join-Path $project '.codex\project\timing-analysis\experience-agent-functional-unit-inventory.json'
}
$timingInventory = $null
if (Test-Path -LiteralPath $timingInventoryPath -PathType Leaf) {
    try { $timingInventory = Get-Content -LiteralPath $timingInventoryPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $timingInventory = $null }
}
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
$timingIndex = Get-ObservedTimingIndex $timingInventory
$modules = @($registry.modules)
$activeOwners = @($modules | Where-Object { $_.status -eq 'active' } | Sort-Object name)
$deprecatedOwners = @($modules | Where-Object { $_.status -eq 'deprecated' } | Sort-Object name)
$ownerNames = @($modules | ForEach-Object { [string]$_.name })
$activeOwnerNames = @($activeOwners | ForEach-Object { [string]$_.name })

$knowledgeNotes = @(Get-ChildItem -LiteralPath $knowledgeRoot -Filter '*.md' -File | Where-Object { Test-GitVisibleFile $_.FullName })
$ownerSkillFiles = @(Get-ChildItem -LiteralPath $skillsRoot -Directory | ForEach-Object {
    $skillFile = Join-Path $_.FullName 'SKILL.md'
    if ((Test-Path -LiteralPath $skillFile) -and (Test-GitVisibleFile $skillFile)) { Get-Item -LiteralPath $skillFile }
})
$subskillFiles = @(Get-ChildItem -LiteralPath $skillsRoot -Recurse -Filter 'SKILL.md' -File | Where-Object { $_.FullName -match '\\subskills\\' -and (Test-GitVisibleFile $_.FullName) })
$scriptExtensions = @('.ps1', '.py', '.js', '.mjs', '.ts')
$scriptFiles = @(Get-ChildItem -LiteralPath $skillsRoot -Recurse -File | Where-Object { $_.Extension -in $scriptExtensions -and (Test-GitVisibleFile $_.FullName) })
$testFiles = @($scriptFiles | Where-Object { $_.Name -match '(^Test-|^test_|\.test\.)' })
$registeredFunctionalFiles = @($functionalCatalog.units | ForEach-Object {
    $full = Join-Path $architecture ([string]$_).Replace('/', '\')
    if ((Test-Path -LiteralPath $full -PathType Leaf) -and (Test-GitVisibleFile $full)) { Get-Item -LiteralPath $full }
})
$registeredFunctionalPathSet = @{}
foreach ($file in $registeredFunctionalFiles) { $registeredFunctionalPathSet[(ConvertTo-RelativePath $architecture $file.FullName).Replace('/', '\').ToLowerInvariant()] = $true }

$informationUnits = @($knowledgeNotes | ForEach-Object {
    $text = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8
    [pscustomobject]@{
        name = $_.BaseName
        path = ConvertTo-RelativePath $architecture $_.FullName
        references_functional_unit = (Test-TextReference $text $ownerNames)
        content_hash = Get-FileSha256 $_.FullName
        references_principle = ($_.BaseName -eq 'Information and Functional Unit Principle' -or $text -match 'Information and Functional Unit Principle|information units|functional units')
    }
})

$functionalTerms = @('Information and Functional Unit Principle', 'Global Experience System', 'Learning Governance', 'Experience and Knowledge Architecture', 'Agent Skill Evolution Optimization', 'REQUIREMENTS.md', 'WORKFLOWS.md', 'EXPERIENCE.md', 'module-registry.json')
$functionalUnits = @($ownerSkillFiles + $subskillFiles + $scriptFiles + $registeredFunctionalFiles | Sort-Object FullName -Unique | ForEach-Object {
    $text = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8
    $relativePath = ConvertTo-RelativePath $architecture $_.FullName
    $isRegisteredFunctional = $registeredFunctionalPathSet.ContainsKey($relativePath.Replace('/', '\').ToLowerInvariant())
    $kind = if ($_.Name -eq 'SKILL.md' -and $_.FullName -notmatch '\\subskills\\') { 'owner-skill' } elseif ($_.Name -eq 'SKILL.md') { 'owner-internal-subskill' } elseif ($_.Name -match '(^Test-|^test_|\.test\.)') { 'test-or-validator' } elseif ($isRegisteredFunctional -and $relativePath -notmatch '^skills[\\/]') { 'registered-functional-contract' } else { 'script-or-implementation' }
    [pscustomobject]@{
        name = $_.BaseName
        kind = $kind
        path = $relativePath
        content_hash = Get-FileSha256 $_.FullName
        references_information_unit = (Test-TextReference $text $functionalTerms)
    }
})

$registeredInformationUnits = @($informationCatalog.units | ForEach-Object {
    $relative = ([string]$_).Replace('/', '\')
    $full = Join-Path $architecture $relative
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        [ordered]@{ path = ([string]$_).Replace('\', '/'); content_hash = Get-FileSha256 $full }
    }
} | Sort-Object path)
# Archived inputs retain their bytes. A current digest confirms identity only.
$archivedNotes = @{}
$archivePath = Join-Path $architecture 'knowledge-vault\90-Sources\historical-notes.json'
$archive = Get-Content -LiteralPath $archivePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($archive.schema_version -ne 1 -or $archive.scope -cne 'historical-source-only') { throw 'Invalid archive classification.' }
foreach ($edition in @($archive.entries)) {
    $path = 'knowledge-vault/' + $edition.path
    if ($path -cnotmatch '^knowledge-vault/30-Knowledge/(?:figures/)?[^/\\:]+\.md$' -or $archivedNotes.ContainsKey($path) -or
        $edition.sha256 -cnotmatch '^[a-f0-9]{64}$' -or $edition.edition -cnotmatch '^R[0-9]+$' -or
        (Get-FileSha256 (Join-Path $architecture $path)) -cne $edition.sha256) { throw "Review changed archive source: $path" }
    $archivedNotes[$path] = $edition.edition
}
$childAgentSnapshot = @($agentRegistry.child_agent_profiles | ForEach-Object {
    $profile = $_ | ConvertTo-Json -Depth 30 -Compress
    [ordered]@{
        id = [string]$_.id
        parent_concept = [string]$_.parent_concept
        owner = [string]$_.owner
        skill = [string]$_.skill
        content_hash = Get-TextSha256 $profile
    }
} | Sort-Object id)
$conceptAgentSnapshot = @($agentRegistry.concept_agents | ForEach-Object {
    $profile = $_ | ConvertTo-Json -Depth 30 -Compress
    [ordered]@{ id = [string]$_.id; content_hash = Get-TextSha256 $profile }
} | Sort-Object id)

$missingOwnerSkills = @($activeOwners | Where-Object { -not (Test-Path -LiteralPath (Join-Path $skillsRoot "$($_.name)\SKILL.md")) } | ForEach-Object { [string]$_.name })
$deprecatedWithoutReplacement = @($deprecatedOwners | Where-Object { -not $_.replaced_by } | ForEach-Object { [string]$_.name })
$duplicateOwnerNames = @($ownerNames | Group-Object | Where-Object Count -gt 1 | ForEach-Object Name)
$informationWithoutFunctionalRefs = @($informationUnits | Where-Object { -not $_.references_functional_unit } | Select-Object -First 25)
$functionalWithoutInformationRefs = @($functionalUnits | Where-Object { -not $_.references_information_unit } | Select-Object -First 25)

$previousReviewPath = Join-Path $project '.codex\project\unit-topology-review.json'
$previousSnapshot = $ComparisonInventory
if (-not $PSBoundParameters.ContainsKey('ComparisonInventory') -and (Test-Path -LiteralPath $previousReviewPath -PathType Leaf)) {
    try { $previousSnapshot = (Get-Content -LiteralPath $previousReviewPath -Raw -Encoding UTF8 | ConvertFrom-Json).inventory_snapshot }
    catch { $previousSnapshot = $null }
}
$currentInformationSnapshot = @($informationUnits | ForEach-Object { [ordered]@{ path = $_.path.Replace('\', '/'); content_hash = $_.content_hash } } | Sort-Object path)
$currentFunctionalSnapshot = @($functionalUnits | ForEach-Object { [ordered]@{ path = $_.path.Replace('\', '/'); content_hash = $_.content_hash } } | Sort-Object path)
$previousInformationSnapshot = @()
$previousRegisteredInformationSnapshot = @()
$previousFunctionalSnapshot = @()
$previousChildSnapshot = @()
$previousConceptSnapshot = @()
if ($previousSnapshot) {
    $previousInformationSnapshot = @($previousSnapshot.information_units)
    $previousRegisteredInformationSnapshot = @($previousSnapshot.registered_information_units)
    $previousFunctionalSnapshot = @($previousSnapshot.functional_units)
    $previousChildSnapshot = @($previousSnapshot.child_agents)
    $previousConceptSnapshot = @($previousSnapshot.concept_agents)
}
$informationChanges = Compare-InventorySnapshot -Current $currentInformationSnapshot -Previous $previousInformationSnapshot
$registeredInformationChanges = Compare-InventorySnapshot -Current $registeredInformationUnits -Previous $previousRegisteredInformationSnapshot
$functionalChanges = Compare-InventorySnapshot -Current $currentFunctionalSnapshot -Previous $previousFunctionalSnapshot
$childChanges = Compare-InventorySnapshot -Current $childAgentSnapshot -Previous $previousChildSnapshot -Identity 'id'
$conceptChanges = Compare-InventorySnapshot -Current $conceptAgentSnapshot -Previous $previousConceptSnapshot -Identity 'id'
$changeSignals = @(
    @($functionalChanges.added + $functionalChanges.changed | ForEach-Object path),
    @($functionalChanges.removed | ForEach-Object path),
    @($childChanges.added + $childChanges.changed | ForEach-Object { $_.id; $_.skill; $_.owner }),
    @($childChanges.removed | ForEach-Object { $_.id; $_.skill; $_.owner })
) | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
$affectedRegisteredInformationUnits = @($registeredInformationUnits | ForEach-Object {
    $relative = ([string]$_.path).Replace('/', '\')
    $full = Join-Path $architecture $relative
    $text = if (Test-Path -LiteralPath $full -PathType Leaf) { Get-Content -LiteralPath $full -Raw -Encoding UTF8 } else { '' }
    $matchedSignals = @($changeSignals | Where-Object { $text -match [regex]::Escape($_) })
    if ($matchedSignals.Count -gt 0) { [ordered]@{ path = $_.path; matched_change_signals = $matchedSignals } }
})
$currentArchitectureTokens = @(
    [string]$agentRegistry.root_agent.id
    @($activeOwnerNames)
    @($agentRegistry.concept_agents | ForEach-Object { [string]$_.id })
    @($agentRegistry.child_agent_profiles | ForEach-Object { [string]$_.id })
) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
$legacyArchitectureTokens = @($deprecatedOwners | ForEach-Object { [string]$_.name }) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
. (Join-Path $PSScriptRoot 'ReviewSourceBindings.ps1')
. (Join-Path $architecture 'scripts/SkillMetadata.ps1')
$referenceIndex = New-ReviewReferenceIndex $functionalUnits
$skillIndex = Get-SkillRouteIndex $architecture $functionalUnits $activeOwnerNames $agentRegistry $functionalCatalog
$declaredReviewers = Get-RegisteredUnitReviewOwners $architecture $activeOwnerNames
$policyBindings = Get-PolicyReviewBindings $architecture
$localChecks = Get-CurrentUnitChecks $architecture
$functionalEvidenceRows = @()
foreach ($unit in $functionalUnits) {
    $fullPath = Join-Path $architecture ([string]$unit.path).Replace('/', '\')
    $text = if (Test-Path -LiteralPath $fullPath -PathType Leaf) { Get-Content -LiteralPath $fullPath -Raw -Encoding UTF8 } else { '' }
    $extension = [IO.Path]::GetExtension([string]$unit.path).ToLowerInvariant()
    $codeMarkers = @()
    if ($scriptExtensions -contains $extension) {
        foreach ($pattern in @('(?m)^\s*param\s*\(', '(?m)^\s*(function|def|class)\s+\w+', '(?m)\b(import|from)\s+\w+', '(?m)\b(Invoke-|Write-|Set-|New-|Get-|Test-|Remove-)', '(?m)\b(argparse|subprocess|sys\.argv|ConvertFrom-Json|ConvertTo-Json)')) {
            if ($text -match $pattern) { $codeMarkers += $pattern }
        }
    }
    $contractMarkers = @()
    foreach ($pattern in @('(?im)^#{1,4}\s*(trigger|use|inputs?|outputs?|workflow|verification|gate|route|boundary|acceptance|safety|recovery)', '(?i)Global Experience Agent|owner|child Agent|tool gate|save point|rollback|validation')) {
        if ($text -match $pattern) { $contractMarkers += $pattern }
    }
    $isSkillDocument = ([IO.Path]::GetFileName([string]$unit.path) -eq 'SKILL.md')
    $route = $null
    $typedContract = $false
    if ($isSkillDocument) {
        $skillKey = $unit.path.Replace('\','/')
        $frontmatter = $skillIndex.documents[$skillKey].header
        $typedContract = $frontmatter.Name -and $frontmatter.Description -and $frontmatter.BodyLineCount -gt 0
        if ($typedContract) {
            $contractMarkers += 'skill-frontmatter-contract'
            $route = $skillIndex.routes[$skillKey]
        }
    }
    if ($isSkillDocument -and $text -match '(?i)\b(use|trigger|always|never|must|should|step|route|verification|contract)\b') { $contractMarkers += 'skill-behavior-contract' }
    $testMarkers = @()
    if ($unit.kind -eq 'test-or-validator') {
        foreach ($pattern in @('(?i)throw\s+', '(?i)assert|Should|Test-Path|Write-Host')) { if ($text -match $pattern) { $testMarkers += $pattern } }
    }
    $relatedInformation = @($informationUnits | Where-Object {
        $name = [string]$_.name
        (-not [string]::IsNullOrWhiteSpace($name)) -and ($text -match [regex]::Escape($name))
    } | ForEach-Object { [ordered]@{ name = $_.name; path = $_.path } })
    $inferredOwner = Get-InformationReviewOwner $unit.path $text $activeOwnerNames
    if (-not $inferredOwner -and $registeredFunctionalPathSet.ContainsKey($unit.path.Replace('/', '\'))) {
        $inferredOwner = $declaredReviewers[$unit.path.Replace('\','/')]
        if (-not $inferredOwner) { $inferredOwner = 'codex-self-evolution' }
    }
    $ownerAligned = $activeOwnerNames -ccontains $inferredOwner
    $definition = $policyBindings[$unit.path.Replace('\','/')]
    $policyChecks = @()
    if ($definition) {
        if ($definition.owner -cne $inferredOwner) { throw "Reviewer disagrees with policy owner: $($unit.path)" }
        $policyChecks = @($definition.validators)
    }
    $evidenceKinds = @()
    $localCheck = if ($ownerAligned) { Get-UnitCheckReference $unit $localChecks $inferredOwner }
    if ($localCheck) {
        $evidenceKinds += 'verified-local-behavior'
        # A docstring-only Python package marker can provide import discovery without executable code.
        if ($localCheck.scope -eq 'package' -and $codeMarkers.Count -eq 0 -and
            [IO.Path]::GetFileName($unit.path) -ceq '__init__.py' -and
            [IO.File]::Exists((Join-Path (Split-Path $fullPath) 'test_mcp_tools.py'))) {
            $evidenceKinds += 'python-package-marker'
        }
    }
    if ($policyChecks.Count) { $evidenceKinds += 'verified-policy-validator' }
    if ($codeMarkers.Count -gt 0) { $evidenceKinds += 'executable-structure' }
    if ($contractMarkers.Count -gt 0) { $evidenceKinds += 'current-contract-language' }
    if ($route) { $evidenceKinds += 'verified-owner-route' }
    if ($testMarkers.Count -gt 0) { $evidenceKinds += 'verification-effect' }
    if ($relatedInformation.Count -gt 0) { $evidenceKinds += 'information-link' }
    $functionalEvidenceRows += [pscustomobject]@{
        path = $unit.path
        kind = $unit.kind
        inferred_owner = $inferredOwner
        owner_aligned = $ownerAligned
        code_marker_count = $codeMarkers.Count
        contract_marker_count = $contractMarkers.Count
        typed_skill_contract = $typedContract
        skill_route = $route
        policy_validators = $policyChecks
        local_verification = $localCheck
        test_marker_count = $testMarkers.Count
        evidence_kinds = @($evidenceKinds | Sort-Object -Unique)
        evidence_score = @($evidenceKinds | Sort-Object -Unique).Count
        related_information_units = $relatedInformation
    }
}
$scoresByPath = @{}
foreach ($row in $functionalEvidenceRows) { $scoresByPath[$row.path] = $row.evidence_score }
$architectureFitRows = @()
foreach ($unit in @($informationUnits | ForEach-Object { [pscustomobject]@{ unit_type = 'knowledge-information'; path = $_.path; content_hash = $_.content_hash } } ) + @($registeredInformationUnits | ForEach-Object { [pscustomobject]@{ unit_type = 'registered-information'; path = $_.path; content_hash = $_.content_hash } })) {
    $fullPath = Join-Path $architecture ([string]$unit.path).Replace('/', '\')
    $text = if (Test-Path -LiteralPath $fullPath -PathType Leaf) { Get-Content -LiteralPath $fullPath -Raw -Encoding UTF8 } else { '' }
    $currentRefs = @($currentArchitectureTokens | Where-Object { $text -match [regex]::Escape($_) })
    $legacyRefs = @($legacyArchitectureTokens | Where-Object { $text -match [regex]::Escape($_) })
    $contentQualityStatus = if ([string]::IsNullOrWhiteSpace($text) -or $text.Length -lt 120) { 'insufficient-content' } else { 'sufficient-content' }
    $semanticArchitectureAnchor = $text -match '(?i)global experience|experience agent|agent|owner|child|skill|workflow|route|contract|boundary|verified|invalidation|links|project'
    $reviewOwner = Get-InformationReviewOwner $unit.path $text $activeOwnerNames
    $relatedFunctionalUnits = @(Get-ReviewUnitReferences $referenceIndex $text $unit.path | Sort-Object path | ForEach-Object {
        [ordered]@{ path = $_.path; evidence_score = $scoresByPath[$_.path] }
    })
    $historicalCheck = if ($unit.unit_type -eq 'knowledge-information' -and -not $reviewOwner) {
        Get-UnitCheckReference $unit $localChecks '' -Historical
    }
    $edition = $archivedNotes[([string]$unit.path).Replace('\','/')]
    $relationStatus = if ($historicalCheck) { 'verified-historical-source' } elseif ($edition) { 'historical-source-only' } elseif ($relatedFunctionalUnits.Count -gt 0) { 'linked-to-functional-evidence' } elseif ($semanticArchitectureAnchor) { 'concept-or-boundary-governed' } else { 'unlinked-review-target' }
    $fitStatus = if ($legacyRefs.Count -gt 0 -or $contentQualityStatus -eq 'insufficient-content') { 'needs-repair' } elseif ($currentRefs.Count -gt 0 -or $semanticArchitectureAnchor -or $historicalCheck -or $edition) { 'aligned' } else { 'review-needed' }
    $action = if ($fitStatus -eq 'needs-repair') { 'repair-and-validate' } elseif ($fitStatus -eq 'review-needed') { 'inspect-for-current-architecture-fit' } else { 'retain-after-current-architecture-check' }
    $repairDirection = if ($fitStatus -eq 'needs-repair') { 'local-to-owner' } elseif ($relationStatus -eq 'unlinked-review-target') { 'local-to-owner' } else { 'global-to-local-check-complete' }
    $optimizationSuggestion = if ($fitStatus -eq 'needs-repair') { 'repair metadata/content, then rerun owner and knowledge validation' } elseif ($relationStatus -eq 'unlinked-review-target') { 'inspect related functional consumers and add a semantic link only when the dependency is real' } else { 'retain after current global boundary and local content checks' }
    if (($historicalCheck -or $edition) -and $fitStatus -eq 'aligned') {
        $action = 'retain-as-history-only'
        $optimizationSuggestion = 'Retain the checked revision and its limits. Current use requires new evidence and an owner.'
    }
    $architectureFitRows += [ordered]@{
        historical_edition = $edition
        local_verification = $historicalCheck
        unit_type = $unit.unit_type
        path = $unit.path
        content_hash = $unit.content_hash
        current_architecture_references = $currentRefs
        legacy_architecture_references = $legacyRefs
        content_quality_status = $contentQualityStatus
        semantic_architecture_anchor = $semanticArchitectureAnchor
        relation_status = $relationStatus
        review_owner = $reviewOwner
        related_functional_units = $relatedFunctionalUnits
        repair_direction = $repairDirection
        optimization_suggestion = $optimizationSuggestion
        fit_status = $fitStatus
        optimization_action = $action
        checked = $true
    }
}
foreach ($unit in $functionalUnits) {
    $fullPath = Join-Path $architecture ([string]$unit.path).Replace('/', '\')
    $text = if (Test-Path -LiteralPath $fullPath -PathType Leaf) { Get-Content -LiteralPath $fullPath -Raw -Encoding UTF8 } else { '' }
    $currentRefs = @($currentArchitectureTokens | Where-Object { $text -match [regex]::Escape($_) })
    $legacyRefs = @($legacyArchitectureTokens | Where-Object { $text -match [regex]::Escape($_) })
    $functionalEvidence = @($functionalEvidenceRows | Where-Object { $_.path -eq $unit.path } | Select-Object -First 1)
    $inferredOwner = if ($functionalEvidence.Count -gt 0) { $functionalEvidence[0].inferred_owner } else { $null }
    $ownerAligned = if ($functionalEvidence.Count -gt 0) { $functionalEvidence[0].owner_aligned } else { $false }
    $evidenceScore = if ($functionalEvidence.Count -gt 0) { $functionalEvidence[0].evidence_score } else { 0 }
    $evidenceKinds = if ($functionalEvidence.Count -gt 0) { $functionalEvidence[0].evidence_kinds } else { @() }
    $relatedInformationUnits = if ($functionalEvidence.Count -gt 0) { $functionalEvidence[0].related_information_units } else { @() }
    $timingMatch = $timingIndex[([string]$unit.path).Replace('/','\')]
    $timingMetrics = if (Test-CurrentTiming $timingMatch $unit.content_hash) {
        $timingMatch.timing_metrics
    } else {
        [ordered]@{
            schema_version = 1
            status = 'unobserved'
            composite_time_seconds = $null
            mean_time_seconds = $null
            max_time_seconds = $null
            sample_count = 0
            mapped_operation_count = 0
            mapped_operations = @()
            source = 'functional-unit-timing-ledger'
            is_estimate = $false
            note = 'Functional unit is present in the integrated timing ledger, but no observed duration exists; seconds remain null and are never fabricated.'
        }
    }
    $fitStatus = if ($legacyRefs.Count -gt 0 -or -not $ownerAligned) { 'needs-repair' } elseif ($evidenceScore -ge 2) { 'aligned' } else { 'review-needed' }
    $action = if ($fitStatus -eq 'needs-repair') { 'repair-and-validate' } elseif ($fitStatus -eq 'review-needed') { 'inspect-for-current-architecture-fit' } else { 'retain-after-current-architecture-check' }
    $repairDirection = if ($fitStatus -eq 'needs-repair') { 'local-to-owner' } elseif ($fitStatus -eq 'review-needed') { 'local-to-owner-then-global-impact' } elseif (@($relatedInformationUnits).Count -eq 0) { 'local-to-owner-link-review' } else { 'global-to-local-check-complete' }
    $optimizationSuggestion = if ($fitStatus -eq 'needs-repair') { 'repair the actual function or owner boundary, then rerun the owning validator' } elseif ($fitStatus -eq 'review-needed') { 'inspect entrypoints, outputs, tests, linked information, and child/owner impact before any edit' } elseif (@($relatedInformationUnits).Count -eq 0) { 'check whether an information-unit link is semantically required; do not add a cosmetic link' } else { 'retain after bidirectional global/local validation' }
    $architectureFitRows += [ordered]@{
        unit_type = 'functional'
        path = $unit.path
        content_hash = $unit.content_hash
        inferred_owner = $inferredOwner
        owner_aligned = $ownerAligned
        current_architecture_references = $currentRefs
        legacy_architecture_references = $legacyRefs
        typed_skill_contract = [bool]$functionalEvidence[0].typed_skill_contract
        skill_route = $functionalEvidence[0].skill_route
        policy_validators = @($functionalEvidence[0].policy_validators)
        local_verification = $functionalEvidence[0].local_verification
        actual_function_evidence_score = $evidenceScore
        actual_function_evidence = $evidenceKinds
        timing_metrics = $timingMetrics
        related_information_units = $relatedInformationUnits
        repair_direction = $repairDirection
        optimization_suggestion = $optimizationSuggestion
        fit_status = $fitStatus
        optimization_action = $action
        checked = $true
    }
}
$fitNeedsRepair = @($architectureFitRows | Where-Object { $_.fit_status -eq 'needs-repair' })
$fitNeedsReview = @($architectureFitRows | Where-Object { $_.fit_status -eq 'review-needed' })
$architectureFitReview = [ordered]@{
    baseline = [ordered]@{
        root_agent = [string]$agentRegistry.root_agent.id
        active_owner_count = $activeOwnerNames.Count
        concept_agent_count = @($agentRegistry.concept_agents).Count
        child_agent_count = @($agentRegistry.child_agent_profiles).Count
        source = 'config/global-experience-agent-registry.json plus module-registry.json'
    }
    checked = $true
    checked_unit_count = @($architectureFitRows).Count
    aligned_count = @($architectureFitRows | Where-Object { $_.fit_status -eq 'aligned' }).Count
    review_needed_count = $fitNeedsReview.Count
    needs_repair_count = $fitNeedsRepair.Count
    rows = $architectureFitRows
    interpretation = 'Every current information and functional unit is checked against the current root, active owners, concept Agents, child Agents, and owner path. review-needed is a review target, not an automatic defect; needs-repair requires evidence and validation before any rollback or edit.'
    retention_rule = 'Retain correct current-architecture optimizations. Revert or repair only a change disproved by current boundary evidence or failed validation; do not revert solely because a content hash changed.'
}
$inputQualityFindings = @()
$requiredInputFiles = @(
    $registryPath,
    $agentRegistryPath,
    $informationCatalogPath,
    (Join-Path $architecture 'config\agent-terminology-normalization-policy.json'),
    (Join-Path $architecture 'config\agent-owner-connections.json'),
    (Join-Path $architecture 'config\agent-system.json')
)
foreach ($requiredInput in $requiredInputFiles) {
    if (-not (Test-Path -LiteralPath $requiredInput -PathType Leaf)) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'missing-input-source'; path = $requiredInput }
    }
}
foreach ($group in @($ownerNames | Group-Object | Where-Object { $_.Count -gt 1 })) {
    $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'duplicate-owner-id'; value = [string]$group.Name }
}
foreach ($group in @($agentRegistry.child_agent_profiles | ForEach-Object { [string]$_.id } | Group-Object | Where-Object { $_.Count -gt 1 })) {
    $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'duplicate-child-agent-id'; value = [string]$group.Name }
}
foreach ($child in @($agentRegistry.child_agent_profiles)) {
    $conceptIds = @($agentRegistry.concept_agents.id)
    if ([string]$child.parent_concept -notin $conceptIds) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'child-parent-concept-not-registered'; child_agent = [string]$child.id; parent_concept = [string]$child.parent_concept }
    }
    if ($activeOwnerNames -notcontains [string]$child.owner) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'child-owner-not-active'; child_agent = [string]$child.id; owner = [string]$child.owner }
    }
    $childSkillPath = Join-Path $architecture ([string]$child.skill).Replace('/', '\')
    if (-not (Test-Path -LiteralPath $childSkillPath -PathType Leaf)) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'child-skill-missing'; child_agent = [string]$child.id; path = [string]$child.skill }
    }
}
foreach ($registered in @($registeredInformationUnits)) {
    $registeredPath = Join-Path $architecture ([string]$registered.path).Replace('/', '\')
    if (-not (Test-Path -LiteralPath $registeredPath -PathType Leaf)) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'registered-information-missing'; path = [string]$registered.path }
    }
}
foreach ($fitRow in @($architectureFitRows)) {
    if ([string]::IsNullOrWhiteSpace([string]$fitRow.content_hash)) {
        $inputQualityFindings += [ordered]@{ severity = 'error'; code = 'missing-content-hash'; unit_type = [string]$fitRow.unit_type; path = [string]$fitRow.path }
    }
}
$quarantinedFitRows = @($architectureFitRows | Where-Object { $_.fit_status -ne 'aligned' })
$inputQualityStatus = if (@($inputQualityFindings).Count -gt 0) { 'failed' } elseif ($quarantinedFitRows.Count -gt 0) { 'passed-with-quarantine' } else { 'passed' }
$inputQualityGate = [ordered]@{
    status = $inputQualityStatus
    checked = $true
    source_files_checked = $requiredInputFiles.Count
    structural_error_count = @($inputQualityFindings).Count
    quarantined_unit_count = $quarantinedFitRows.Count
    learning_eligible_unit_count = @($architectureFitRows | Where-Object { $_.fit_status -eq 'aligned' }).Count
    accepted_for_learning = (@($inputQualityFindings).Count -eq 0)
    quarantine_rule = 'Rows with missing/invalid structure, stale architecture references, or unresolved current-architecture fit never enter self-improvement memory as validated evidence; they remain review candidates until repaired and revalidated.'
    failure_action = 'Stop learning writes for failed rows, preserve the redacted report, repair only through the owning gate, then rerun the full review.'
    findings = $inputQualityFindings
    quarantined_rows = $quarantinedFitRows
}
$knowledgeMetadataRows = @()
foreach ($unit in $informationUnits) {
    $fullPath = Join-Path $architecture ([string]$unit.path).Replace('/', '\')
    $text = if (Test-Path -LiteralPath $fullPath -PathType Leaf) { Get-Content -LiteralPath $fullPath -Raw -Encoding UTF8 } else { '' }
    $text = if ($text -match '\A---[ \t]*\r?\n(?<header>[\s\S]*?)\r?\n---[ \t]*(?:\r?\n|$)') { $Matches.header } else { '' }
    $idMatch = [regex]::Match($text, '(?m)^id:\s*(\S+)')
    $typeMatch = [regex]::Match($text, '(?m)^type:\s*(\S+)')
    $statusMatch = [regex]::Match($text, '(?m)^status:\s*(\S+)')
    $verifiedMatch = [regex]::Match($text, '(?m)^verified:\s*(\S+)')
    $knowledgeMetadataRows += [ordered]@{
        path = $unit.path
        id = if ($idMatch.Success) { $idMatch.Groups[1].Value } else { $null }
        type = if ($typeMatch.Success) { $typeMatch.Groups[1].Value } else { $null }
        status = if ($statusMatch.Success) { $statusMatch.Groups[1].Value } else { $null }
        verified = if ($verifiedMatch.Success) { $verifiedMatch.Groups[1].Value } else { $null }
        historical_source = $archivedNotes.ContainsKey(([string]$unit.path).Replace('\','/'))
        metadata_complete = ($idMatch.Success -and $typeMatch.Success -and $statusMatch.Success -and $verifiedMatch.Success)
    }
}
$structuralFindings = @()
$informationIdMap = @{}
foreach ($metadataRow in $knowledgeMetadataRows) {
    if ([string]::IsNullOrWhiteSpace([string]$metadataRow.id)) { continue }
    if ($informationIdMap.ContainsKey([string]$metadataRow.id)) {
        $structuralFindings += [ordered]@{ severity = 'error'; code = 'duplicate-information-id'; value = [string]$metadataRow.id; paths = @([string]$informationIdMap[[string]$metadataRow.id], [string]$metadataRow.path) }
    } else { $informationIdMap[[string]$metadataRow.id] = [string]$metadataRow.path }
}
foreach ($row in @($knowledgeMetadataRows | Where-Object {
    -not $_.metadata_complete -and -not $_.historical_source
})) {
    $structuralFindings += [ordered]@{ severity = 'error'; code = 'incomplete-information-metadata'; path = $row.path }
}
$conceptIds = @($agentRegistry.concept_agents | ForEach-Object { [string]$_.id })
foreach ($child in @($agentRegistry.child_agent_profiles)) {
    if ([string]::IsNullOrWhiteSpace([string]$child.parent_concept)) { $structuralFindings += [ordered]@{ severity = 'error'; code = 'child-parent-concept-missing'; child_agent = [string]$child.id; parent_concept = [string]$child.parent_concept } }
}
$unlinkedInformationRows = @($architectureFitRows | Where-Object { $_.unit_type -ne 'functional' -and $_.relation_status -eq 'unlinked-review-target' })
$unlinkedFunctionalRows = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and @($_.related_information_units).Count -eq 0 })
$actualFunctionReviewRows = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and [int]$_.actual_function_evidence_score -lt 2 })
$structuralWarnings = @()
if ($unlinkedInformationRows.Count -gt 0) { $structuralWarnings += [ordered]@{ severity = 'warning'; code = 'information-without-functional-link'; count = $unlinkedInformationRows.Count; paths = @($unlinkedInformationRows | ForEach-Object path) } }
if ($unlinkedFunctionalRows.Count -gt 0) { $structuralWarnings += [ordered]@{ severity = 'warning'; code = 'functional-without-information-link'; count = $unlinkedFunctionalRows.Count; paths = @($unlinkedFunctionalRows | Select-Object -First 50 | ForEach-Object path); sampled = $true } }
if ($actualFunctionReviewRows.Count -gt 0) { $structuralWarnings += [ordered]@{ severity = 'warning'; code = 'functional-evidence-below-threshold'; count = $actualFunctionReviewRows.Count; threshold = 2; sampled = $true } }
$scopeCoverageController = Join-Path $architecture 'skills\codex-self-evolution\subskills\self-deep-check\scripts\Invoke-SelfDeepCheckScopeCoverage.ps1'
$scopeCoverage = if (Test-Path -LiteralPath $scopeCoverageController -PathType Leaf) {
    & $scopeCoverageController -ProjectRoot $architecture -SummaryOnly | ConvertFrom-Json
} else {
    [pscustomobject]@{ status = 'failed'; mechanism = 'codex-error-feedback'; required_scope_count = 0; covered_scope_count = 0; incomplete_scope_count = 1; missing_scope_ids = @('scope-coverage-controller'); top_down_covered = 0; bottom_up_covered = 0; rule = 'Review scope coverage controller is required.' }
}
if ($scopeCoverage.status -ne 'passed') {
    $structuralFindings += [ordered]@{ severity = 'error'; code = 'self-deep-check-scope-incomplete'; mechanism = [string]$scopeCoverage.mechanism; missing_scope_ids = @($scopeCoverage.missing_scope_ids); incomplete_scope_count = [int]$scopeCoverage.incomplete_scope_count; incomplete_scope_ids = @($scopeCoverage.incomplete_scope_ids) }
}
$structuralReasonablenessReview = [ordered]@{
    status = if (@($structuralFindings).Count -gt 0) { 'failed' } elseif (@($structuralWarnings).Count -gt 0) { 'passed-with-review-targets' } else { 'passed' }
    checked = $true
    root_agent = [string]$agentRegistry.root_agent.id
    active_owner_count = $activeOwnerNames.Count
    concept_agent_count = $conceptIds.Count
    child_agent_count = @($agentRegistry.child_agent_profiles).Count
    information_metadata_checked = @($knowledgeMetadataRows).Count
    information_metadata_complete = @($knowledgeMetadataRows | Where-Object metadata_complete).Count
    information_historical_sources = @($knowledgeMetadataRows | Where-Object historical_source).Count
    actual_function_evidence_checked = @($architectureFitRows | Where-Object unit_type -eq 'functional').Count
    actual_function_evidence_aligned = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.fit_status -eq 'aligned' }).Count
    actual_function_evidence_review_needed = $actualFunctionReviewRows.Count
    linked_information_units = @($architectureFitRows | Where-Object { $_.unit_type -ne 'functional' -and $_.relation_status -eq 'linked-to-functional-evidence' }).Count
    unlinked_information_units = $unlinkedInformationRows.Count
    linked_functional_units = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and @($_.related_information_units).Count -gt 0 }).Count
    unlinked_functional_units = $unlinkedFunctionalRows.Count
    errors = $structuralFindings
    review_targets = $structuralWarnings
    decision_rule = 'Structural reasonableness requires valid root/owner/concept/child topology, complete information metadata, actual functional evidence, and inspectable information-functional relations. A link gap is a review target, not an automatic defect; path placement alone never proves functional fit.'
}
$selfDeepCheck = [ordered]@{
    owner = 'codex-self-evolution/self-deep-check'
    owner_level = 'owner-internal'
    checked = $true
    boundary = 'Review and route findings; codex-error-feedback owns confirmed-error repair, and codex-architecture-iteration owns structural or contract changes.'
    top_down = [ordered]@{
        checked = $true
        root_agent_checked = $true
        active_owners_checked = $activeOwnerNames.Count
        concept_agents_checked = $conceptIds.Count
        child_agents_checked = @($agentRegistry.child_agent_profiles).Count
        information_units_checked = @($architectureFitRows | Where-Object { $_.unit_type -ne 'functional' }).Count
        functional_units_checked = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' }).Count
        timing_metric_rows = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.timing_metrics }).Count
        timing_metric_observed_rows = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.timing_metrics.status -eq 'observed' }).Count
        timing_metric_unmapped_rows = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.timing_metrics.status -eq 'unmapped' }).Count
        hard_structural_errors = @($structuralFindings | Where-Object { $_.severity -eq 'error' }).Count
        result = if (@($structuralFindings | Where-Object { $_.severity -eq 'error' }).Count -eq 0) { 'passed-with-review-targets' } else { 'failed' }
        rule = 'Propagate current root, owner, concept, child, contract, metadata, and timing expectations downward; do not infer functional fit from path placement.'
    }
    bottom_up = [ordered]@{
        checked = $true
        functional_behavior_evidence_checked = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' }).Count
        functional_units_meeting_evidence_threshold = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.fit_status -eq 'aligned' }).Count
        information_units_with_detected_functional_relation = @($architectureFitRows | Where-Object { $_.unit_type -ne 'functional' -and $_.relation_status -eq 'linked-to-functional-evidence' }).Count
        functional_units_with_detected_information_relation = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and @($_.related_information_units).Count -gt 0 }).Count
        functional_units_quarantined = @($architectureFitRows | Where-Object { $_.unit_type -eq 'functional' -and $_.fit_status -ne 'aligned' }).Count
        review_targets = @($structuralWarnings).Count
        result = if (@($structuralFindings | Where-Object { $_.severity -eq 'error' }).Count -eq 0) { 'passed-with-review-targets' } else { 'failed' }
        rule = 'Trace actual behavior and validation upward through semantic information links, owner boundaries, concepts, children, and the root; unresolved evidence remains quarantined.'
    }
    repair_routes = [ordered]@{
        local_to_owner = @($architectureFitRows | Where-Object { $_.repair_direction -eq 'local-to-owner' }).Count
        local_to_owner_then_global_impact = @($architectureFitRows | Where-Object { $_.repair_direction -eq 'local-to-owner-then-global-impact' }).Count
        global_to_local_check_complete = @($architectureFitRows | Where-Object { $_.repair_direction -eq 'global-to-local-check-complete' }).Count
        error_feedback_peer = 'codex-error-feedback'
        architecture_iteration_peer = 'codex-architecture-iteration'
    }
    scope_coverage = [ordered]@{
        status = [string]$scopeCoverage.status
        mechanism = [string]$scopeCoverage.mechanism
        required_scope_count = [int]$scopeCoverage.required_scope_count
        covered_scope_count = [int]$scopeCoverage.covered_scope_count
        incomplete_scope_count = [int]$scopeCoverage.incomplete_scope_count
        missing_scope_ids = @($scopeCoverage.missing_scope_ids)
        missing_dimension_values = @($scopeCoverage.missing_dimension_values)
        top_down_covered = [int]$scopeCoverage.top_down_covered
        bottom_up_covered = [int]$scopeCoverage.bottom_up_covered
        resource_metrics = $scopeCoverage.resource_metrics
        rule = [string]$scopeCoverage.rule
    }
    retention_rule = 'Retain evidence-validated improvements; quarantine unresolved rows; revert only changes disproved by current behavior, boundary evidence, or validation.'
    error_report_rule = 'Confirmed wrong behavior or failed validation creates a redacted error-feedback report; an evidence gap creates an adjustment proposal and does not enter validated learning.'
}
# All consumers see the same final decision, including late scope failures.
$inputQualityGate.findings = @($inputQualityFindings + $structuralFindings)
$inputQualityGate.structural_error_count = @($inputQualityGate.findings | Where-Object { $_.severity -eq 'error' }).Count
$inputQualityGate.accepted_for_learning = ($inputQualityGate.structural_error_count -eq 0)
if (-not $inputQualityGate.accepted_for_learning) {
    $inputQualityGate.status = 'failed'
    $inputQualityGate.learning_eligible_unit_count = 0
}
$hasBaseline = $null -ne $previousSnapshot
$hasChanges = @($informationChanges.added,$informationChanges.removed,$informationChanges.changed,$registeredInformationChanges.added,$registeredInformationChanges.removed,$registeredInformationChanges.changed,$functionalChanges.added,$functionalChanges.removed,$functionalChanges.changed,$childChanges.added,$childChanges.removed,$childChanges.changed,$conceptChanges.added,$conceptChanges.removed,$conceptChanges.changed | Where-Object { @($_).Count -gt 0 }).Count -gt 0
$informationChangeReview = [ordered]@{
    status = if (-not $hasBaseline) { 'baseline_initialized' } elseif ($hasChanges) { 'changed' } else { 'no_change' }
    baseline_available = $hasBaseline
    baseline_source = if ($hasBaseline) { '.codex/project/unit-topology-review.json from the previous review' } else { $null }
    knowledge_information_units = $informationChanges
    registered_information_units = $registeredInformationChanges
    functional_units = $functionalChanges
    child_agents = $childChanges
    concept_agents = $conceptChanges
    affected_registered_information_units = $affectedRegisteredInformationUnits
    change_detection_rule = 'Compare content hashes and identities at each review; use text matches only as a review-target heuristic for likely information-unit impact, never as automatic proof of semantic change.'
    no_change_rule = 'When no new feature, functional unit, child Agent, or content hash change is detected, record no_change only after every information unit is still checked for current-architecture fit; retain only units that pass that check.'
    every_review_checks_information_units = $true
    current_architecture_fit_checked = $true
    related_information_optimization = [ordered]@{
        checked = $true
        affected_by_change_count = @($affectedRegisteredInformationUnits).Count
        rule = 'A functional-unit or child-Agent change triggers optimization review for related information units; absence of a detected change never skips the information-unit check.'
        affected_registered_information_units = $affectedRegisteredInformationUnits
    }
}

$topOwnerDisposition = if ($missingOwnerSkills.Count -eq 0 -and $deprecatedWithoutReplacement.Count -eq 0 -and $duplicateOwnerNames.Count -eq 0) {
    'retain-current-top-owner-surface'
} else {
    'requires-owner-boundary-review'
}

$namingReview = [ordered]@{
    required = $true
    disposition = 'evaluate-naming-clarity-separately-from-owner-boundary'
    rule = 'If a naming-only change improves user, model, and local experience-system collaboration while preserving the owner contract, trigger, artifacts, maintained knowledge, parent, and safety boundary, route it through config/skill-name-migrations.json with a compatibility entry and validation.'
    evidence_required = @(
        'actual contract evidence',
        'user-recognizable task language',
        'verified experience or repeated routing evidence',
        'reference and global-interface update plan',
        'Test-SkillNameMigrations.ps1 and validate-global-install.ps1'
    )
    current_candidate_policy = 'This review does not invent rename candidates by itself. It requires evidence that the current name causes ambiguity, routing friction, or collaboration loss, or that a new name measurably improves shared understanding.'
}
$snapshot = Get-ReviewSnapshot $architecture $architectureFitRows
$linked = Get-LinkedReviewSummaries $project $snapshot $architectureFitRows $inputQualityGate.accepted_for_learning
$review = [ordered]@{
    schema_version = 3
    result = 'analyzed'
    snapshot = $snapshot
    principle = 'information-functional-unit'
    information_unit_count = $informationUnits.Count
    registered_information_unit_count = $registeredInformationUnits.Count
    total_information_unit_count = $informationUnits.Count + $registeredInformationUnits.Count
    functional_unit_count = $functionalUnits.Count
    top_owner = [ordered]@{
        active_count = $activeOwners.Count
        deprecated_count = $deprecatedOwners.Count
        disposition = $topOwnerDisposition
        missing_owner_skills = $missingOwnerSkills
        duplicate_owner_names = $duplicateOwnerNames
        deprecated_without_replacement = $deprecatedWithoutReplacement
        decision_rule = 'Change top-level owners only with current authorization, boundary evidence, rollback or migration conditions, and validation. Retain the current surface when gaps are link-level or owner-internal.'
    }
    naming_review = $namingReview
    bidirectional_link_health = [ordered]@{
        information_units_with_functional_refs = @($informationUnits | Where-Object references_functional_unit).Count
        functional_units_with_information_refs = @($functionalUnits | Where-Object references_information_unit).Count
        sampled_information_gaps = @($informationWithoutFunctionalRefs | ForEach-Object { [ordered]@{ name = $_.name; path = $_.path } })
        sampled_functional_gaps = @($functionalWithoutInformationRefs | ForEach-Object { [ordered]@{ kind = $_.kind; path = $_.path } })
        interpretation = 'A sampled gap is a review target, not an automatic defect. Imported upstream material, tests, and small helper scripts may remain indirectly governed by their parent owner when duplication would add more maintenance cost than retrieval value.'
    }
    information_change_review = $informationChangeReview
    architecture_fit_review = $architectureFitReview
    structural_reasonableness_review = $structuralReasonablenessReview
    self_deep_check = $selfDeepCheck
    deep_evidence_review = $linked.deep_evidence_review
    terminal_disposition_review = $linked.terminal_disposition_review
    full_terminal_disposition_review = $linked.full_terminal_disposition_review
    input_quality_gate = $inputQualityGate
    inventory_snapshot = [ordered]@{
        information_units = $currentInformationSnapshot
        registered_information_units = $registeredInformationUnits
        functional_units = $currentFunctionalSnapshot
        child_agents = $childAgentSnapshot
        concept_agents = $conceptAgentSnapshot
    }
    recommendations = @(
        'Retain the current top-level owner surface unless the same trigger, artifact lifecycle, maintained knowledge, and safety boundary overlap is proven across independent use cases.',
        'Evaluate naming separately from owner-boundary changes. Apply a naming-only migration when it improves three-party collaboration and all migration evidence, compatibility, and validation gates pass.',
        'Prefer adding or repairing links between information units and functional units before moving files or changing owner boundaries.',
        'Use this review before material owner add, merge, split, deprecation, deletion, or large skill refactoring.',
        'Promote only validated link patterns into skills or knowledge; keep weak link gaps as project-local review input.',
        'On every review, compare information-unit, functional-unit, child-Agent, and concept-Agent snapshots; retain correct changes and revert only changes disproved by evidence and validation.'
    )
    generated_at = [DateTime]::UtcNow.ToString('o')
}

if ($Apply) {
    $outputDirectory = Join-Path $project '.codex\project'
    New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
    $output = Join-Path $outputDirectory 'unit-topology-review.json'
    [IO.File]::WriteAllText($output, (($review | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $review['output'] = '.codex/project/unit-topology-review.json'
}

$review | ConvertTo-Json -Depth 8
