[CmdletBinding()]
param([string]$RepositoryRoot = (Get-Location).Path)

# TERMINOLOGY-ADMISSION-GATE

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-terminology-normalization-policy.json'
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$refinement = $policy.refinement
if (-not $refinement -or $refinement.status -ne 'active' -or $refinement.mode -ne 'evidence-driven-automatic-refinement') {
    throw 'Terminology refinement must be active and evidence-driven.'
}
foreach ($trigger in @('actual-function-or-contract-change','repeated-user-expression-or-corrected-meaning','verified-authoritative-definition','near-synonym-confusion','term-no-longer-matches-current-architecture')) {
    if ($trigger -notin @($refinement.triggers)) { throw "Terminology refinement lacks trigger: $trigger" }
}
foreach ($action in @('refine-definition','add-term','split-ambiguous-term','merge-equivalent-synonym','change-canonical-term-with-alias','deprecate-term-with-migration')) {
    if ($action -notin @($refinement.allowed_actions)) { throw "Terminology refinement lacks action: $action" }
}
foreach ($boundary in @('machine identifier','authority','previous canonical term','versioned')) {
    if ((@($refinement.hard_boundaries) -join ' ') -notmatch [regex]::Escape($boundary)) { throw "Terminology refinement lacks boundary evidence: $boundary" }
}

$controller = Join-Path $root ([string]$refinement.controller).Replace('/', '\')
if (-not (Test-Path -LiteralPath $controller -PathType Leaf)) { throw 'Terminology refinement controller is missing.' }
$source = Get-Content -LiteralPath $controller -Raw -Encoding UTF8
foreach ($contract in @('authority_effect','identifier_change','structural_change','compatibility_aliases','evidence_signature','policyChanges','policyOriginal')) {
    if ($source -notmatch [regex]::Escape($contract)) { throw "Terminology refinement controller lacks contract: $contract" }
}

$fixtureRoot = Join-Path $root ('.runtime\work\terminology-refinement-validator-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureRoot -Force | Out-Null
try {
    $safePending = Join-Path $fixtureRoot 'safe-pending.json'
    $safe = [ordered]@{
        schema_version = 1
        status = 'evidence-ready'
        refinements = @([ordered]@{
            refinement_id = 'fixture-safe-semantic-refinement'
            target_layer = 'functional_terms'
            key = 'controller'
            preferred_term = 'Controller Refined Fixture'
            reason = 'fixture proves a semantic-only preferred term is detected without mutating the real policy'
            evidence_paths = @('docs/SKILL-TERMINOLOGY.md','scripts/Test-AgentTerminologyRefinement.ps1')
            authority_effect = 'none'
            identifier_change = $false
            structural_change = $false
        })
    }
    [IO.File]::WriteAllText($safePending, (($safe | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $safeRelative = $safePending.Substring($root.Length).TrimStart('\').Replace('\','/')
    $safeResult = & $controller -ProjectRoot $root -RefinementInputPath $safeRelative -SourceOperation 'safe-refinement-fixture' -SummaryOnly | ConvertFrom-Json
    if ($safeResult.result -ne 'terminology-refinement-required' -or $safeResult.policy_change_count -ne 1 -or $safeResult.status -ne 'review-required') {
        throw 'Terminology refinement did not detect a safe semantic-only pending change.'
    }

    $duplicate = @{}
    foreach ($key in $safe.refinements[0].Keys) { $duplicate[$key] = $safe.refinements[0][$key] }
    $duplicate.refinement_id = 'fixture-conflicting-target'
    $duplicate.preferred_term = 'Different Test Name'
    $conflicting = @{ refinements=@($safe.refinements[0], $duplicate) }
    [IO.File]::WriteAllText($safePending, ($conflicting | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    $denied = $false
    try { & $controller -ProjectRoot $root -RefinementInputPath $safeRelative -SummaryOnly | Out-Null }
    catch { if ($_.Exception.Message -notmatch 'rejected') { throw }; $denied = $true }
    if (-not $denied) { throw 'One semantic target cannot have competing updates in the same batch.' }

    $unsafePending = Join-Path $fixtureRoot 'unsafe-pending.json'
    $unsafe = [ordered]@{
        schema_version = 1
        status = 'evidence-ready'
        refinements = @([ordered]@{
            refinement_id = 'fixture-unsafe-authority-refinement'
            target_layer = 'functional_terms'
            key = 'controller'
            preferred_term = 'Authority Expanding Controller'
            reason = 'fixture must be rejected because terminology cannot expand authority'
            evidence_paths = @('docs/SKILL-TERMINOLOGY.md')
            authority_effect = 'expanded'
            identifier_change = $false
            structural_change = $false
        })
    }
    [IO.File]::WriteAllText($unsafePending, (($unsafe | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $unsafeRelative = $unsafePending.Substring($root.Length).TrimStart('\').Replace('\','/')
    $unsafeRejected = $false
    try { & $controller -ProjectRoot $root -RefinementInputPath $unsafeRelative -SourceOperation 'unsafe-refinement-fixture' -SummaryOnly | Out-Null }
    catch { $unsafeRejected = $_.Exception.Message -match 'rejected' }
    if (-not $unsafeRejected) { throw 'Terminology refinement did not reject an authority-expanding pending change.' }
} finally {
    if (Test-Path -LiteralPath $fixtureRoot -PathType Container) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
}

$result = & $controller -ProjectRoot $root -SourceOperation 'terminology-refinement-validator' -SummaryOnly | ConvertFrom-Json
if ($result.result -ne 'terminology-refinement-current' -or $result.status -ne 'passed' -or -not $result.automatically_refinable -or $result.immutable_terms) {
    throw "Terminology refinement registry is stale or immutable: $($result | ConvertTo-Json -Compress -Depth 8)"
}

$registryPath = Join-Path $root ([string]$refinement.registry).Replace('/', '\')
if (-not (Test-Path -LiteralPath $registryPath -PathType Leaf)) { throw 'Terminology refinement registry is missing.' }
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$terms = @($registry.terms)
if ($terms.Count -lt 1 -or $terms.Count -ne $result.term_mapping_count) { throw 'Terminology refinement registry has incomplete term mappings.' }
if (@($terms | Where-Object { [int]$_.version -lt 1 -or [string]::IsNullOrWhiteSpace([string]$_.evidence_signature) -or [string]::IsNullOrWhiteSpace([string]$_.invalidation_condition) }).Count -gt 0) {
    throw 'Terminology refinement term versions, evidence signatures, or invalidation conditions are incomplete.'
}

[pscustomobject][ordered]@{
    status = 'passed'
    mode = $result.mode
    term_mappings = $terms.Count
    registry_changes = $result.registry_change_count
    automatic_refinement = $result.automatically_refinable
    immutable_terms = $result.immutable_terms
    hard_boundaries = @($refinement.hard_boundaries).Count
} | ConvertTo-Json -Compress
