[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$IngressClass = 'mixed',
    [string]$SourceOperation = 'manual-terminology-admission',
    [string[]]$EvidencePath = @(),
    [switch]$Bootstrap,
    [switch]$SkipReviewRefresh,
    [switch]$SummaryOnly,
    [switch]$Apply,
    [switch]$PrepareReview,
    [ValidateNotNullOrEmpty()][string]$ReviewManifestPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\','/')
. (Join-Path $PSScriptRoot 'TerminologyAdmissionReview.ps1')
if (($PrepareReview -or $ReviewManifestPath) -and ($Bootstrap -or $IngressClass -eq 'bootstrap')) {
    throw 'A reviewed transition requires an existing baseline.'
}
if ($PrepareReview -and ($Apply -or $ReviewManifestPath)) { throw 'Prepare the review separately before applying it.' }
if ($ReviewManifestPath -and -not $SkipReviewRefresh) { throw 'Reviewed admission requires -SkipReviewRefresh.' }
if ($ReviewManifestPath -and -not (Test-Path -LiteralPath $ReviewManifestPath -PathType Leaf)) {
    throw 'Missing admission review manifest.'
}
$policyPath = Join-Path $root 'config\agent-terminology-normalization-policy.json'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw 'Terminology normalization policy is missing.' }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$gate = $policy.admission_gate
if (-not $gate -or $gate.status -ne 'mandatory') { throw 'Terminology admission gate is not mandatory.' }
if ($IngressClass -notin @($gate.ingress_classes)) { throw "Unsupported terminology ingress class: $IngressClass" }

$baselinePath = Join-Path $root ([string]$gate.baseline).Replace('/', '\')
$predecessor = Get-AdmissionFileDigest $baselinePath
$registryKey = [string]$policy.refinement.registry
$initialRegistry = Join-Path $root $registryKey
. (Join-Path $PSScriptRoot 'TerminologyContentHash.ps1')
$initialRegistryHash = if (Test-Path -LiteralPath $initialRegistry -PathType Leaf) { Get-FileHashLower $initialRegistry }
if ($Apply -and -not $predecessor -and -not ($Bootstrap -and $IngressClass -eq 'bootstrap')) {
    throw 'Terminology admission baseline is missing. Use an explicit paired bootstrap.'
}
if ($Apply -and $predecessor -and ($Bootstrap -or $IngressClass -eq 'bootstrap')) {
    throw 'Bootstrap cannot replace a shared baseline. Prepare a reviewed transition.'
}

function Normalize-RelativePath([string]$Path) {
    return (($Path -replace '\\', '/').TrimStart('/'))
}

function ConvertTo-RelativePath([string]$FullPath) {
    $resolved = (Resolve-Path -LiteralPath $FullPath).Path
    if (-not $resolved.StartsWith(($root + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase)) { throw "Governed path escaped project root: $resolved" }
    return Normalize-RelativePath $resolved.Substring($root.Length)
}

function ConvertTo-DisplayWords([string]$Value) {
    $leaf = (($Value -replace '\\', '/') -split '/')[-1]
    $leaf = $leaf -replace '\.[^.]+$', ''
    $leaf = [regex]::Replace($leaf, '([a-z0-9])([A-Z])', '$1 $2')
    $leaf = ($leaf -replace '[-_]+', ' ' -replace '\s+', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($leaf)) { return 'Unnamed' }
    return [Globalization.CultureInfo]::InvariantCulture.TextInfo.ToTitleCase($leaf.ToLowerInvariant())
}

function Get-CanonicalSurfaceTerm([string]$Path) {
    $normalized = Normalize-RelativePath $Path
    $extension = [IO.Path]::GetExtension($normalized).ToLowerInvariant()
    if ($normalized -match '^config/') { return 'Agent Configuration Information Unit' }
    if ($normalized -match '^agent/' -and $extension -in @('.ps1','.py','.js','.mjs','.ts')) { return 'Agent Runtime Functional Unit' }
    if ($normalized -match '^agent/') { return 'Agent Runtime Information Unit' }
    if ($normalized -match '^scripts/') { return 'Repository Control Functional Unit' }
    if ($normalized -match '^skills/.+/scripts/') { return 'Owner-internal Functional Unit' }
    if ($normalized -match '^skills/.+/references/') { return 'Owner Reference Information Unit' }
    if ($normalized -match '^skills/') { return 'Skill Contract Information Unit' }
    if ($normalized -match '^knowledge-vault/10-Modules/') { return 'Module Information Unit' }
    if ($normalized -match '^knowledge-vault/20-Workflows/') { return 'Workflow Information Unit' }
    if ($normalized -match '^knowledge-vault/30-Knowledge/') { return 'Knowledge Information Unit' }
    if ($normalized -match '^knowledge-vault/50-Learning/') { return 'Learning Information Unit' }
    if ($normalized -match '^docs/assets/.+\.provenance\.md$') { return 'Presentation Provenance Information Unit' }
    if ($normalized -match '^docs/' -or $normalized -match '^README') { return 'Presentation Information Unit' }
    if ($normalized -match '^\.codex/project/') { return 'Lifecycle Information Unit' }
    if ($normalized -eq 'module-registry.json') { return 'Owner Registry Information Unit' }
    return 'Governed Experience Agent Information Unit'
}

function Test-Excluded([string]$Path) {
    foreach ($pattern in @($gate.governed_surfaces.excluded_path_patterns)) {
        if ($Path -match [string]$pattern) { return $true }
    }
    return $false
}

function Get-GovernedSourcePaths {
    $governedPaths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($relative in @($gate.governed_surfaces.exact_paths)) {
        $full = Join-Path $root ([string]$relative).Replace('/', '\')
        if (Test-Path -LiteralPath $full -PathType Leaf) { [void]$governedPaths.Add((ConvertTo-RelativePath $full)) }
    }
    foreach ($rule in @($gate.governed_surfaces.recursive_roots)) {
        $surfaceRoot = Join-Path $root ([string]$rule.path).Replace('/', '\')
        if (-not (Test-Path -LiteralPath $surfaceRoot -PathType Container)) { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $surfaceRoot -Recurse -File)) {
            $relative = ConvertTo-RelativePath $file.FullName
            if (Test-Excluded $relative) { continue }
            $matchesSuffix = $false
            foreach ($suffix in @($rule.extensions)) {
                if ($relative.EndsWith([string]$suffix, [StringComparison]::OrdinalIgnoreCase)) { $matchesSuffix = $true; break }
            }
            if ($matchesSuffix) { [void]$governedPaths.Add($relative) }
        }
    }
    return ,$governedPaths
}

$previous = $null
if ($predecessor) { $previous = Get-Content -LiteralPath $baselinePath -Raw -Encoding UTF8 | ConvertFrom-Json }
$previousByIdentity = Get-AdmissionRowsByIdentity $previous.entries
if ($Apply -and $previous -and -not $SkipReviewRefresh) {
    # Reject out-of-scope source edits before a controller can regenerate the registry.
    $currentPaths = Get-GovernedSourcePaths
    $priorHashes = @{}
    foreach ($entry in $previous.entries) {
        $key = [string]$entry.path
        if ($key -match '(^[/\\]|:|(^|[/\\])\.\.?([/\\]|$))') { throw 'Invalid baseline path.' }
        $priorHashes[$key] = $entry.content_sha256
        [void]$currentPaths.Add($key)
    }
    $pending = @(foreach ($key in $currentPaths) {
        $file = Join-Path $root $key
        if (-not [IO.File]::Exists($file) -or $priorHashes[$key] -cne (Get-FileHashLower $file)) {
            @{unit_identity="source::$key";action='changed'}
        }
    })
    Assert-AdmissionSourceScope $pending $EvidencePath ''
}

. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
$topologyPath = Join-Path $root '.codex/project/unit-topology-review.json'
$reviewPasses = 0
if (-not $SkipReviewRefresh) {
    $initialInventory = $null
    if (Test-Path -LiteralPath $topologyPath -PathType Leaf) {
        try { $initialInventory = (Get-Content -LiteralPath $topologyPath -Raw -Encoding UTF8 | ConvertFrom-Json).inventory_snapshot }
        catch { $initialInventory = $null }
    }
    $topology = Invoke-AdmissionReview -Root $root -Inventory $initialInventory
    $reviewPasses++
}

$normalizationPath = Join-Path $root ([string]$policy.report).Replace('/', '\')
if (-not (Test-Path -LiteralPath $normalizationPath -PathType Leaf)) { throw 'Terminology normalization report is missing.' }
$normalization = Get-Content -LiteralPath $normalizationPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($normalization.result -ne 'normalized') { throw 'Current information, functional, or Agent-role terminology is not normalized.' }

$reviewStatus = 'current'
try {
    if ($SkipReviewRefresh) {
        $topology = Get-Content -LiteralPath $topologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $links = Get-AdmissionReviewLinks $root $topology
    }
    Assert-CurrentNormalization $root $topology $normalization
} catch {
    if ($Apply -or $PrepareReview -or $ReviewManifestPath -or -not $SkipReviewRefresh) { throw }
    $reviewStatus = 'refresh-required'
}

$refinementController = Join-Path $root ([string]$policy.refinement.controller).Replace('/', '\')
if (-not (Test-Path -LiteralPath $refinementController -PathType Leaf)) { throw 'Terminology refinement controller is missing.' }
$refinementResult = & $refinementController -ProjectRoot $root -SourceOperation $SourceOperation -Apply:(($Apply -or $PrepareReview) -and -not $SkipReviewRefresh) -SummaryOnly | ConvertFrom-Json
if ($refinementResult.status -ne 'passed') {
    throw "Terminology refinement must be applied before admission: $($refinementResult.result)"
}
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$gate = $policy.admission_gate

# The refinement registry itself is a registered information unit. If it changes,
# review its new bytes against the ORIGINAL inventory before writing any baseline.
if ($refinementResult.result -eq 'terminology-refined') {
    if ($refinementResult.policy_change_count -gt 0) { $reviewPasses++ }
    $topology = Invoke-AdmissionReview -Root $root -Inventory $initialInventory
    $reviewPasses++
    $normalization = Get-Content -LiteralPath $normalizationPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($normalization.result -ne 'normalized') { throw 'Normalization failed after refinement.' }
    Assert-CurrentNormalization $root $topology $normalization
    $settled = & $refinementController -ProjectRoot $root -SourceOperation $SourceOperation -SummaryOnly | ConvertFrom-Json
    if ($settled.result -ne 'terminology-refinement-current') { throw 'Terminology changed again during review. No baseline written.' }
}
$normalizedRows = @($normalization.rows)
$expectedNormalizedUnitCount = @($normalization.rows).Count
$normalizedRowsByPath = @{}
foreach ($row in $normalizedRows) {
    $key = (Normalize-RelativePath ([string]$row.path)).ToLowerInvariant()
    if (-not $normalizedRowsByPath.ContainsKey($key)) { $normalizedRowsByPath[$key] = [Collections.Generic.List[object]]::new() }
    $normalizedRowsByPath[$key].Add($row)
}
$duplicateNormalizedIdentities = @($normalizedRows | Group-Object { "$( [string]$_.unit_type )::$((Normalize-RelativePath ([string]$_.path)).ToLowerInvariant())" } | Where-Object Count -gt 1)
if ($duplicateNormalizedIdentities.Count -gt 0) {
    throw "Terminology normalization contains $($duplicateNormalizedIdentities.Count) duplicate logical unit identity row(s)."
}

$governedPaths = Get-GovernedSourcePaths
foreach ($row in $normalizedRows) { [void]$governedPaths.Add((Normalize-RelativePath ([string]$row.path))) }

$entries = [Collections.Generic.List[object]]::new()
$hashByPath = @{}
foreach ($relative in @($governedPaths | Sort-Object)) {
    $full = Join-Path $root $relative.Replace('/', '\')
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
    $key = $relative.ToLowerInvariant()
    $rowsForPath = if ($normalizedRowsByPath.ContainsKey($key)) { @($normalizedRowsByPath[$key]) } else { @('__governed_surface__') }
    $fileDigest = Get-FileHashLower $full
    $hashByPath[$relative] = $fileDigest
    foreach ($rowCandidate in $rowsForPath) {
        $normalizedRow = if ($rowCandidate -is [string] -and $rowCandidate -eq '__governed_surface__') { $null } else { $rowCandidate }
        $term = if ($normalizedRow) { [string]$normalizedRow.canonical_term } else { Get-CanonicalSurfaceTerm $relative }
        $expression = if ($normalizedRow) { [string]$normalizedRow.canonical_expression } else { "$(ConvertTo-DisplayWords $relative) - $term" }
        $disposition = if ($normalizedRow) { [string]$normalizedRow.terminology_normalization_disposition } else { 'canonical-expression-attached-governed-surface-retained' }
        $reason = if ($normalizedRow) { [string]$normalizedRow.reason } else { 'The artifact is a governed Experience Agent surface and is admitted through its current content hash, surface class, canonical term, and authority boundary.' }
        $authority = if ($normalizedRow) { [string]$normalizedRow.next_authority_boundary } else { 'owning specialist Agent plus terminology admission gate' }
        $actualEvidence = if ($normalizedRow) { $normalizedRow.actual_function_evidence } else { [ordered]@{ classification = 'governed-surface-contract'; source_exists = $true; content_hash = $fileDigest } }
        $unitIdentity = if ($normalizedRow) { "$([string]$normalizedRow.unit_type)::$relative" } else { "governed-surface::$relative" }
        $entries.Add([pscustomobject][ordered]@{
            unit_identity = $unitIdentity
            unit_type = if ($normalizedRow) { [string]$normalizedRow.unit_type } else { 'governed-surface' }
            path = $relative
            machine_identifier = $relative
            content_sha256 = $fileDigest
            canonical_term = $term
            canonical_expression = $expression
            terminology_normalization_disposition = $disposition
            actual_function_evidence = $actualEvidence
            reason = $reason
            next_authority_boundary = $authority
            normalized_unit = [bool]$normalizedRow
        })
    }
}

$missingFields = @($entries | Where-Object {
    [string]::IsNullOrWhiteSpace($_.machine_identifier) -or
    [string]::IsNullOrWhiteSpace($_.canonical_term) -or
    [string]::IsNullOrWhiteSpace($_.canonical_expression) -or
    [string]::IsNullOrWhiteSpace($_.terminology_normalization_disposition) -or
    $null -eq $_.actual_function_evidence -or
    [string]::IsNullOrWhiteSpace($_.reason) -or
    [string]::IsNullOrWhiteSpace($_.next_authority_boundary)
})
if ($missingFields.Count -gt 0) { throw "Terminology admission found $($missingFields.Count) governed artifact(s) without required fields." }
$linkedNormalizedUnitCount = @($entries | Where-Object normalized_unit).Count
$normalizationLinkGapCount = $expectedNormalizedUnitCount - $linkedNormalizedUnitCount
if ($normalizationLinkGapCount -ne 0) {
    throw "Terminology admission failed to link $normalizationLinkGapCount normalized unit row(s) to governed artifacts."
}
$coveredArtifactCount = @($entries.path | Sort-Object -Unique).Count
$governedArtifactLinkGapCount = $governedPaths.Count - $coveredArtifactCount
if ($governedArtifactLinkGapCount -ne 0) {
    throw "Terminology admission failed to link $governedArtifactLinkGapCount governed artifact(s) to admission entries."
}

$consumerMissing = @()
foreach ($relative in @($gate.consumer_contracts)) {
    $full = Join-Path $root ([string]$relative).Replace('/', '\')
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { $consumerMissing += [string]$relative; continue }
    $text = Get-Content -LiteralPath $full -Raw -Encoding UTF8
    if ($text -notmatch [regex]::Escape([string]$gate.marker)) { $consumerMissing += [string]$relative }
}
if (($Apply -or $PrepareReview -or $ReviewManifestPath) -and $consumerMissing.Count -gt 0) {
    throw "Terminology admission cannot update its baseline because $($consumerMissing.Count) mandatory consumer contract(s) are missing."
}

if ($predecessor -cne (Get-AdmissionFileDigest $baselinePath)) { throw 'Admission baseline changed during review.' }
$currentByIdentity = Get-AdmissionRowsByIdentity $entries.ToArray()
$changes = @(Get-AdmissionChangeSet $previousByIdentity $currentByIdentity)
$added = @($changes | Where-Object action -eq 'added' | ForEach-Object { $currentByIdentity[$_.unit_identity] })
$changed = @($changes | Where-Object action -eq 'changed' | ForEach-Object { $currentByIdentity[$_.unit_identity] })
$removed = @($changes | Where-Object action -eq 'removed' | ForEach-Object { $previousByIdentity[$_.unit_identity] })
$metadata = @($changes | Where-Object action -eq 'metadata' | ForEach-Object { $currentByIdentity[$_.unit_identity] })
$driftCount = $changes.Count

$plan = $null
$manifestDigest = $null
if ($PrepareReview -or $ReviewManifestPath) {
    if (-not $previous) { throw 'Missing admission review predecessor.' }
    $plan = [ordered]@{
        schema_version = 1
        source_operation = $SourceOperation
        ingress_class = $IngressClass
        snapshot_id = [string]$topology.snapshot.id
        baseline_sha256 = $predecessor
        entries_sha256 = Get-TermTextDigest ([Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $entries.ToArray() -Depth 30 -Compress)))
        changes = $changes
    }
    if ($ReviewManifestPath) {
        $manifestDigest = Get-AdmissionFileDigest $ReviewManifestPath
        $manifest = Get-Content -LiteralPath $ReviewManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        Assert-AdmissionReview $plan $manifest
    }
}
if ($Apply -and $previous -and $driftCount -and -not $ReviewManifestPath) {
    if ($SkipReviewRefresh) { throw 'Use -PrepareReview and supply an exact reviewed manifest before applying a shared transition.' }
    $generated = ''
    if ($refinementResult.result -eq 'terminology-refined' -and $initialRegistryHash) {
        $registryEntry = $previousByIdentity["registered-information::$registryKey"]
        if ($registryEntry -and $initialRegistryHash -ceq $registryEntry.content_sha256) { $generated = $registryKey }
    }
    Assert-AdmissionSourceScope $changes $EvidencePath $generated
}

$baseline = [pscustomobject][ordered]@{
    schema_version = 1
    result = 'terminology-admission-baseline'
    content_hash_basis = 'sha256-line-ending-normalized-text-raw-binary-bom-preserved'
    policy = 'config/agent-terminology-normalization-policy.json'
    governed_artifact_count = $governedPaths.Count
    entry_count = $entries.Count
    expected_normalized_unit_count = $expectedNormalizedUnitCount
    normalized_unit_count = $linkedNormalizedUnitCount
    normalization_link_gap_count = $normalizationLinkGapCount
    governed_artifact_link_gap_count = $governedArtifactLinkGapCount
    governed_surface_count = @($entries | Where-Object { -not $_.normalized_unit }).Count
    entries = @($entries)
    generated_at = [DateTime]::UtcNow.ToString('o')
}

$admissionRecord = $null
$recordPath = $null
if ($Apply -and ($driftCount -gt 0 -or -not $previous -or $Bootstrap)) {
    if ($previous -and $driftCount -gt 0) {
        # Check new subjects against the predecessor before replacing that baseline.
        $alignment = Invoke-OwnerAlignmentCheck -ArchitectureRoot $root
        if ($alignment.snapshot -cne $topology.snapshot.id -or $alignment.governed_paths -ne $governedPaths.Count -or $alignment.findings -ne 0) {
            throw 'Review owner alignment against the same topology before admission.'
        }
    }
    $baselineDirectory = Split-Path -Parent $baselinePath
    if (-not (Test-Path -LiteralPath $baselineDirectory)) { New-Item -ItemType Directory -Path $baselineDirectory -Force | Out-Null }
    if ($ReviewManifestPath -and $manifestDigest -cne (Get-AdmissionFileDigest $ReviewManifestPath)) {
        throw 'Admission review manifest changed.'
    }
    Assert-CurrentTopology $root $topology
    $latestPaths = Get-GovernedSourcePaths
    foreach ($row in $normalizedRows) { [void]$latestPaths.Add((Normalize-RelativePath ([string]$row.path))) }
    if (-not $latestPaths.SetEquals($governedPaths)) { throw 'Governed file inventory changed during review.' }
    foreach ($path in $governedPaths) {
        $sourcePath = Join-Path $root $path
        if ((Get-FileHashLower $sourcePath) -cne $hashByPath[$path]) { throw "Governed source changed during review: $path" }
    }
    $admissionDirectory = Join-Path $root ([string]$gate.admission_directory).Replace('/', '\')
    if (-not (Test-Path -LiteralPath $admissionDirectory)) { New-Item -ItemType Directory -Path $admissionDirectory -Force | Out-Null }
    $recordId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ') + '-' + ($IngressClass -replace '[^A-Za-z0-9-]', '-')
    $recordPath = Join-Path $admissionDirectory ($recordId + '.json')
    $admissionRecord = [pscustomobject][ordered]@{
        schema_version = 1
        result = 'terminology-admitted'
        admission_id = $recordId
        ingress_class = $IngressClass
        source_operation = $SourceOperation
        terminology_refinement = $refinementResult.result
        terminology_refinement_registry = [string]$policy.refinement.registry
        required_stages = @($gate.required_stages)
        expected_normalized_unit_count = $expectedNormalizedUnitCount
        normalized_unit_count = $linkedNormalizedUnitCount
        normalization_link_gap_count = $normalizationLinkGapCount
        governed_artifact_link_gap_count = $governedArtifactLinkGapCount
        governed_artifact_count = $governedPaths.Count
        admission_entry_count = $entries.Count
        governed_surface_count = @($entries | Where-Object { -not $_.normalized_unit }).Count
        baseline_predecessor_sha256 = $predecessor
        review_manifest_sha256 = $manifestDigest
        review_snapshot_id = $topology.snapshot.id
        reviewed_entries_sha256 = $plan.entries_sha256
        metadata_only = @($metadata)
        added = @($added)
        changed = @($changed)
        removed = @($removed)
        evidence_paths = @($EvidencePath | ForEach-Object { Normalize-RelativePath $_ })
        baseline = [string]$gate.baseline
        decision = 'admit-current-normalized-state'
        supersedes = $null
        next_authority_boundary = 'independent owner and side-effect gates remain in force'
        created_at = [DateTime]::UtcNow.ToString('o')
    }
    $admissionRecord | Add-Member -NotePropertyName record_path -NotePropertyValue (Normalize-RelativePath $recordPath.Substring($root.Length))
    Set-AdmissionBaseline $baselinePath $predecessor $baseline $recordPath $admissionRecord
}

$resultName = if ($reviewStatus -ne 'current') { 'review-refresh-required' } elseif (-not $previous -and -not $Apply) { 'bootstrap-required' } elseif ($driftCount -gt 0 -and -not $Apply) { 'admission-required' } elseif ($Apply -and ($driftCount -gt 0 -or -not $previous -or $Bootstrap)) { 'admitted' } else { 'admission-current' }
$result = [pscustomobject][ordered]@{
    schema_version = 1
    result = $resultName
    review_status = $reviewStatus
    review_passes = $reviewPasses
    status = if ($reviewStatus -eq 'current' -and $missingFields.Count -eq 0 -and $consumerMissing.Count -eq 0 -and ($Apply -or $driftCount -eq 0) -and ($previous -or $Apply)) { 'passed' } else { 'review-required' }
    ingress_class = $IngressClass
    source_operation = $SourceOperation
    terminology_refinement = $refinementResult.result
    terminology_refinement_registry = [string]$policy.refinement.registry
    governed_artifact_count = $governedPaths.Count
    admission_entry_count = $entries.Count
    expected_normalized_unit_count = $expectedNormalizedUnitCount
    normalized_unit_count = $linkedNormalizedUnitCount
    normalization_link_gap_count = $normalizationLinkGapCount
    governed_artifact_link_gap_count = $governedArtifactLinkGapCount
    governed_surface_count = @($entries | Where-Object { -not $_.normalized_unit }).Count
    added_count = $added.Count
    changed_count = $changed.Count
    removed_count = $removed.Count
    metadata_only_count = $metadata.Count
    drift_count = $driftCount
    review_manifest_sha256 = $manifestDigest
    missing_required_field_count = $missingFields.Count
    missing_consumer_contract_count = $consumerMissing.Count
    missing_consumer_contracts = @($consumerMissing)
    all_current_artifacts_terminology_admitted = ($reviewStatus -eq 'current' -and $missingFields.Count -eq 0 -and $consumerMissing.Count -eq 0 -and ($Apply -or $driftCount -eq 0) -and ($previous -or $Apply))
    baseline = [string]$gate.baseline
    admission_record = if ($admissionRecord) { $admissionRecord.record_path } else { $null }
    next_authority_boundary = 'owner validation and independent installation, credential, publication, destructive, Git, release, and production gates'
}

if ($PrepareReview) { $result | Add-Member -NotePropertyName review_plan -NotePropertyValue $plan }
if ($SummaryOnly) { $result | ConvertTo-Json -Compress -Depth 12 } else { $result | ConvertTo-Json -Depth 12 }
