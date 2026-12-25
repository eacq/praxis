[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$PolicyPath = 'config/agent-terminology-normalization-policy.json',
    [string]$NormalizationReport = '.codex/project/terminology-normalization/agent-unit-terminology-normalization.json',
    [string]$RefinementInputPath = '',
    [string]$SourceOperation = 'automatic-terminology-refinement',
    [switch]$SummaryOnly,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$utf8NoBom = [Text.UTF8Encoding]::new($false)

function Resolve-ProjectPath([string]$RelativePath) {
    return Join-Path $root ([string]$RelativePath).Replace('/', '\')
}

function Read-Json([string]$Path) {
    return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Write-JsonNoBom([string]$Path, [object]$Value) {
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($Path, (($Value | ConvertTo-Json -Depth 40) + [Environment]::NewLine), $utf8NoBom)
}

function Get-TextSha256([string]$Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Normalize-RelativePath([string]$Path) {
    return ([string]$Path).Replace('\', '/').TrimStart('/')
}

$policyFull = Resolve-ProjectPath $PolicyPath
if (-not (Test-Path -LiteralPath $policyFull -PathType Leaf)) { throw 'Terminology normalization policy is missing.' }
$policyOriginal = [IO.File]::ReadAllText($policyFull, [Text.Encoding]::UTF8)
$policy = $policyOriginal | ConvertFrom-Json
$refinement = $policy.refinement
if (-not $refinement -or $refinement.status -ne 'active' -or $refinement.mode -ne 'evidence-driven-automatic-refinement') {
    throw 'Evidence-driven automatic terminology refinement is not active.'
}

if ([string]::IsNullOrWhiteSpace($RefinementInputPath)) { $RefinementInputPath = [string]$refinement.pending_input }
$pendingFull = Resolve-ProjectPath $RefinementInputPath
$pending = if (Test-Path -LiteralPath $pendingFull -PathType Leaf) { Read-Json $pendingFull } else { $null }
$pendingRows = if ($pending) { @($pending.refinements) } else { @() }
$allowedLayers = @($refinement.automatic_policy_layers)
$requiredFields = @($refinement.required_refinement_fields)
$invalidRows = [Collections.Generic.List[object]]::new()
$seenIds = @{}
$seenTargets = @{}

foreach ($row in $pendingRows) {
    $missing = @($requiredFields | Where-Object { $null -eq $row.PSObject.Properties[$_] -or [string]::IsNullOrWhiteSpace([string]$row.$_) })
    if ($missing.Count -gt 0) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=[string]$row.refinement_id; reason='missing-required-fields'; fields=$missing })
        continue
    }
    $id = [string]$row.refinement_id
    if ($seenIds.ContainsKey($id)) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='duplicate-refinement-id'; fields=@() })
        continue
    }
    $seenIds[$id] = $true
    $target = "$($row.target_layer):$($row.key)"
    if ($seenTargets.ContainsKey($target)) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='duplicate-refinement-target'; fields=@('target_layer','key') })
        continue
    }
    $seenTargets[$target] = $true
    if ([string]$row.target_layer -notin $allowedLayers) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='target-layer-not-automatic'; fields=@('target_layer') })
        continue
    }
    if ([string]$row.authority_effect -ne 'none' -or $row.identifier_change -isnot [bool] -or $row.identifier_change -or
        $row.structural_change -isnot [bool] -or $row.structural_change) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='independent-authority-or-structure-gate-required'; fields=@('authority_effect','identifier_change','structural_change') })
        continue
    }
    $evidencePaths = @($row.evidence_paths)
    if ($evidencePaths.Count -lt 1) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='missing-evidence'; fields=@('evidence_paths') })
        continue
    }
    $missingEvidence = @($evidencePaths | Where-Object { -not (Test-Path -LiteralPath (Resolve-ProjectPath (Normalize-RelativePath $_)) -PathType Leaf) })
    if ($missingEvidence.Count -gt 0) {
        $invalidRows.Add([pscustomobject]@{ refinement_id=$id; reason='evidence-path-missing'; fields=$missingEvidence })
    }
}
if ($invalidRows.Count -gt 0) { throw "Terminology refinement rejected $($invalidRows.Count) unsafe or incomplete pending record(s)." }

$policyChanges = [Collections.Generic.List[object]]::new()
foreach ($row in $pendingRows) {
    $layerName = [string]$row.target_layer
    $key = [string]$row.key
    $preferred = ([string]$row.preferred_term).Trim()
    if ($preferred.Length -lt 2 -or $preferred.Length -gt 100) { throw "Terminology refinement has an invalid preferred term length: $($row.refinement_id)" }
    $layer = $policy.$layerName
    if ($null -eq $layer) { throw "Terminology refinement target layer is missing: $layerName" }
    $property = $layer.PSObject.Properties[$key]
    if (-not $property -and $layerName -eq 'agent_role_terms') { throw "A new Agent role term requires the independent structure gate: $key" }
    $current = if ($property) { [string]$property.Value } else { $null }
    if ($current -eq $preferred) { continue }
    $policyChanges.Add([pscustomobject][ordered]@{
        refinement_id = [string]$row.refinement_id
        semantic_key = "$layerName`:$key"
        target_layer = $layerName
        key = $key
        previous_term = $current
        preferred_term = $preferred
        reason = [string]$row.reason
        evidence_paths = @($row.evidence_paths | ForEach-Object { Normalize-RelativePath $_ })
    })
    if ($Apply) {
        if ($property) { $property.Value = $preferred }
        else { $layer | Add-Member -NotePropertyName $key -NotePropertyValue $preferred }
    }
}

$policyWritten = $false
try {
    if ($Apply) {
        . (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
        $topology = Read-Json (Resolve-ProjectPath '.codex/project/unit-topology-review.json')
        $null = Get-AdmissionReviewLinks $root $topology
        $priorNormalization = Read-Json (Resolve-ProjectPath $NormalizationReport)
        Assert-CurrentNormalization $root $topology $priorNormalization
    }
    if ($Apply -and $policyChanges.Count -gt 0) {
        $policyBefore = [IO.File]::ReadAllBytes($policyFull)
        if ([IO.File]::ReadAllText($policyFull, [Text.Encoding]::UTF8) -cne $policyOriginal) {
            throw 'Terminology policy changed during review.'
        }
        Write-JsonNoBom $policyFull $policy
        $policyWritten = $true
        $writtenHash = (Get-FileHash -LiteralPath $policyFull -Algorithm SHA256).Hash
        $topology = Invoke-AdmissionReview -Root $root -Inventory $topology.inventory_snapshot -PolicyPath $PolicyPath -NormalizationReport $NormalizationReport
    }

    $normalizationFull = Resolve-ProjectPath $NormalizationReport
    if (-not (Test-Path -LiteralPath $normalizationFull -PathType Leaf)) { throw 'Terminology normalization report is missing.' }
    $normalization = Read-Json $normalizationFull
    if ($Apply) { Assert-CurrentNormalization $root $topology $normalization }
    if ($normalization.result -ne 'normalized') { throw 'Terminology normalization must pass before terminology refinement.' }

    $registryFull = Resolve-ProjectPath ([string]$refinement.registry)
    $previous = if (Test-Path -LiteralPath $registryFull -PathType Leaf) { Read-Json $registryFull } else { $null }
    $previousByKey = @{}
    if ($previous) { foreach ($term in @($previous.terms)) { $previousByKey[[string]$term.semantic_key] = $term } }

    $mappingRows = [Collections.Generic.List[object]]::new()
    foreach ($layerName in $allowedLayers) {
        $layer = $policy.$layerName
        foreach ($property in @($layer.PSObject.Properties | Sort-Object Name)) {
            $mappingRows.Add([pscustomobject]@{ layer=$layerName; key=[string]$property.Name; canonical_term=[string]$property.Value })
        }
    }

    $terms = [Collections.Generic.List[object]]::new()
    $activeKeys = @{}
    $changeCounts = [ordered]@{ added=0; definition_refined=0; canonical_term_changed=0; deprecated=0; retained=0 }
    foreach ($mapping in $mappingRows) {
        $semanticKey = "$($mapping.layer):$($mapping.key)"
        $activeKeys[$semanticKey] = $true
        $observedRows = if ($mapping.layer -eq 'agent_role_terms') {
            @($normalization.agent_rows | Where-Object { [string]$_.role -eq [string]$mapping.key })
        } elseif ($mapping.layer -eq 'information_terms') {
            @($normalization.rows | Where-Object { [string]$_.unit_type -eq [string]$mapping.key })
        } elseif ($mapping.layer -eq 'script_verb_terms') {
            @($normalization.rows | Where-Object { [string]$_.canonical_term -eq [string]$mapping.canonical_term -and ([IO.Path]::GetFileName([string]$_.path) -match ('^' + [regex]::Escape([string]$mapping.key))) })
        } else {
            @($normalization.rows | Where-Object { [string]$_.canonical_term -eq [string]$mapping.canonical_term })
        }
        $classes = @($observedRows | ForEach-Object { if ($_.actual_function_evidence) { [string]$_.actual_function_evidence.classification } } | Where-Object { $_ } | Sort-Object -Unique)
        $boundaries = @($observedRows | ForEach-Object { [string]$_.next_authority_boundary } | Where-Object { $_ } | Sort-Object -Unique)
        $examples = @($observedRows | ForEach-Object { if ($_.path) { Normalize-RelativePath $_.path } elseif ($_.agent_id) { [string]$_.agent_id } } | Select-Object -First 8)
        $evidenceShape = [ordered]@{ semantic_key=$semanticKey; canonical_term=$mapping.canonical_term; observed_count=$observedRows.Count; classifications=$classes; authority_boundaries=$boundaries; examples=$examples }
        $signature = Get-TextSha256 ($evidenceShape | ConvertTo-Json -Depth 12 -Compress)
        $prior = if ($previousByKey.ContainsKey($semanticKey)) { $previousByKey[$semanticKey] } else { $null }
        $aliases = [Collections.Generic.List[string]]::new()
        if ($prior) { foreach ($alias in @($prior.compatibility_aliases)) { if ($alias -and $alias -notin $aliases) { $aliases.Add([string]$alias) } } }
        if ($prior -and [string]$prior.canonical_term -ne [string]$mapping.canonical_term -and [string]$prior.canonical_term -notin $aliases) { $aliases.Add([string]$prior.canonical_term) }
        $disposition = if (-not $prior) { 'term-added-from-current-evidence' } elseif ([string]$prior.canonical_term -ne [string]$mapping.canonical_term) { 'canonical-term-refined-previous-term-retained-as-alias' } elseif ([string]$prior.evidence_signature -ne $signature) { 'definition-and-usage-refined-from-current-evidence' } else { 'retained-current-evidence-aligned' }
        if (-not $prior) { $changeCounts.added++ }
        elseif ([string]$prior.canonical_term -ne [string]$mapping.canonical_term) { $changeCounts.canonical_term_changed++ }
        elseif ([string]$prior.evidence_signature -ne $signature) { $changeCounts.definition_refined++ }
        else { $changeCounts.retained++ }
        $changed = $disposition -ne 'retained-current-evidence-aligned'
        $version = if ($prior) { [int]$prior.version + $(if ($changed) { 1 } else { 0 }) } else { 1 }
        $definition = if ($observedRows.Count -gt 0) {
            "$($mapping.canonical_term) is the current canonical term for $semanticKey and is evidenced by $($observedRows.Count) current normalized use(s); its meaning and scope are refined when actual-function, relation, consumer, or authority evidence changes."
        } else {
            "$($mapping.canonical_term) is an available canonical mapping for $semanticKey with no current normalized use; it remains reviewable and may be refined or deprecated when evidence changes."
        }
        $terms.Add([pscustomobject][ordered]@{
            semantic_key = $semanticKey
            mapping_layer = [string]$mapping.layer
            mapping_key = [string]$mapping.key
            canonical_term = [string]$mapping.canonical_term
            definition = $definition
            status = if ($observedRows.Count -gt 0) { 'active-observed' } else { 'active-unobserved' }
            version = $version
            compatibility_aliases = @($aliases)
            observed_count = $observedRows.Count
            actual_function_classifications = $classes
            authority_boundaries = $boundaries
            example_identifiers = $examples
            evidence_signature = $signature
            refinement_disposition = $disposition
            previous_evidence_signature = if ($prior) { [string]$prior.evidence_signature } else { $null }
            invalidation_condition = 'refine when current user meaning, actual function, Agent relation, consumer behavior, validator evidence, or authoritative definition no longer matches'
        })
    }

    if ($previous) {
        foreach ($prior in @($previous.terms | Where-Object { -not $activeKeys.ContainsKey([string]$_.semantic_key) })) {
            $changeCounts.deprecated++
            $terms.Add([pscustomobject][ordered]@{
                semantic_key = [string]$prior.semantic_key
                mapping_layer = [string]$prior.mapping_layer
                mapping_key = [string]$prior.mapping_key
                canonical_term = [string]$prior.canonical_term
                definition = [string]$prior.definition
                status = 'deprecated-mapping-retained-for-compatibility'
                version = [int]$prior.version + 1
                compatibility_aliases = @($prior.compatibility_aliases)
                observed_count = 0
                actual_function_classifications = @()
                authority_boundaries = @($prior.authority_boundaries)
                example_identifiers = @($prior.example_identifiers)
                evidence_signature = [string]$prior.evidence_signature
                refinement_disposition = 'deprecated-with-history-retained'
                previous_evidence_signature = [string]$prior.evidence_signature
                invalidation_condition = 'retain until compatibility consumers and migration evidence prove removal safe'
            })
        }
    }

    $registryChangeCount = $changeCounts.added + $changeCounts.definition_refined + $changeCounts.canonical_term_changed + $changeCounts.deprecated
    $registry = [pscustomobject][ordered]@{
        schema_version = 1
        result = 'terminology-refinement-registry'
        status = 'active'
        refinement_mode = [string]$refinement.mode
        stability_rule = [string]$refinement.stability_rule
        policy = $PolicyPath
        normalization_report = $NormalizationReport
        source_operation = $SourceOperation
        summary = [ordered]@{
            term_mapping_count = $terms.Count
            active_observed_count = @($terms | Where-Object status -eq 'active-observed').Count
            active_unobserved_count = @($terms | Where-Object status -eq 'active-unobserved').Count
            deprecated_count = @($terms | Where-Object status -like 'deprecated-*').Count
            added_count = $changeCounts.added
            definition_refined_count = $changeCounts.definition_refined
            canonical_term_changed_count = $changeCounts.canonical_term_changed
            retained_count = $changeCounts.retained
            registry_change_count = $registryChangeCount
            pending_refinement_count = $pendingRows.Count
            applied_policy_change_count = if ($Apply) { $policyChanges.Count } else { 0 }
        }
        applied_policy_changes = if ($Apply) { @($policyChanges) } else { @() }
        hard_boundaries = @($refinement.hard_boundaries)
        terms = @($terms | Sort-Object semantic_key)
        updated_at = if ($registryChangeCount -gt 0 -or -not $previous -or $policyChanges.Count -gt 0) { [DateTime]::UtcNow.ToString('o') } else { [string]$previous.updated_at }
    }

    if ($Apply -and ($registryChangeCount -gt 0 -or -not $previous -or $policyChanges.Count -gt 0)) {
        $historyDirectory = Resolve-ProjectPath ([string]$refinement.history_directory)
        if (-not (Test-Path -LiteralPath $historyDirectory -PathType Container)) { New-Item -ItemType Directory -Path $historyDirectory -Force | Out-Null }
        $historyId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-terminology-refinement.json'
        $history = [pscustomobject][ordered]@{
            schema_version = 1
            result = 'terminology-refinement-recorded'
            source_operation = $SourceOperation
            policy_changes = if ($Apply) { @($policyChanges) } else { @() }
            registry_change_count = $registryChangeCount
            summary = $registry.summary
            rollback = [ordered]@{ policy_sha256_before = Get-TextSha256 $policyOriginal; previous_registry_available = [bool]$previous; previous_terms = if ($previous) { @($previous.terms) } else { @() } }
            next_authority_boundary = 'machine identifier, owner, Agent structure, authority, external action, Git, release, and publication gates remain independent'
            created_at = [DateTime]::UtcNow.ToString('o')
        }
        # History must be writable before changing the registry. Preserve any prior
        # version on a failed write, without overwriting a concurrent edit.
        $previousBytes = if ($previous) { [IO.File]::ReadAllBytes($registryFull) } else { $null }
        Write-JsonNoBom $registryFull $registry
        $registryHash = (Get-FileHash -LiteralPath $registryFull -Algorithm SHA256).Hash
        try { Write-JsonNoBom (Join-Path $historyDirectory $historyId) $history }
        catch {
            if ($previousBytes -and (Get-FileHash -LiteralPath $registryFull -Algorithm SHA256).Hash -eq $registryHash) {
                [IO.File]::WriteAllBytes($registryFull, $previousBytes)
            }
            throw
        }
    }

    $requiresApply = ($policyChanges.Count -gt 0 -or $registryChangeCount -gt 0 -or -not $previous)
    $result = [pscustomobject][ordered]@{
        schema_version = 1
        result = if ($requiresApply -and -not $Apply) { 'terminology-refinement-required' } elseif ($Apply -and $requiresApply) { 'terminology-refined' } else { 'terminology-refinement-current' }
        status = if ($requiresApply -and -not $Apply) { 'review-required' } else { 'passed' }
        mode = [string]$refinement.mode
        term_mapping_count = $terms.Count
        policy_change_count = $policyChanges.Count
        registry_change_count = $registryChangeCount
        canonical_term_changed_count = $changeCounts.canonical_term_changed
        definition_refined_count = $changeCounts.definition_refined
        compatibility_alias_count = @($terms | ForEach-Object compatibility_aliases).Count
        invalid_pending_count = $invalidRows.Count
        registry = [string]$refinement.registry
        pending_input = [string]$refinement.pending_input
        automatically_refinable = $true
        immutable_terms = $false
        next_authority_boundary = 'independent machine-identifier, Agent-structure, authority, external-action, Git, release, and publication gates'
    }
    if ($SummaryOnly) { $result | ConvertTo-Json -Compress -Depth 12 } else { $result | ConvertTo-Json -Depth 12 }
} catch {
    if ($policyWritten) {
        if ($writtenHash -and (Get-FileHash -LiteralPath $policyFull -Algorithm SHA256).Hash -eq $writtenHash) {
            [IO.File]::WriteAllBytes($policyFull, $policyBefore)
        }
        # Derived reports for the abandoned policy are stale. Leave the baseline
        # untouched and require a full refresh instead of hiding a recovery error.
    }
    throw
}
