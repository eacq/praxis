[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Resource evidence input missing: $Path" }
    $text = [IO.File]::ReadAllText($Path, $utf8Strict)
    if ($text.Length -eq 0) { throw "Resource evidence input empty: $Path" }
    return ($text | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$contractPath = Join-Path $root 'config\agent-resource-evidence-contract.json'
$contract = Read-Json $contractPath

Assert-True ($contract.schema_version -eq 1) 'Resource evidence contract schema_version must be 1.'
Assert-True ($contract.status -eq 'active') 'Resource evidence contract status must be active.'
Assert-True ($contract.model -ceq 'agent-resource-evidence-contract') 'Resource evidence contract model is wrong.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$contract.canonical_term)) 'Resource evidence contract needs canonical_term.'

$kinds = $contract.evidence_kinds.PSObject.Properties
$kindNames = @($kinds | ForEach-Object { $_.Name })
foreach ($required in @('observed', 'estimated', 'budget', 'quota', 'unavailable')) {
    Assert-True ($kindNames -contains $required) "Resource evidence kind $required is missing."
}
Assert-True ($kindNames.Count -eq 5) 'Resource evidence contract must declare exactly 5 kinds.'
$trusts = @('measured', 'inferred', 'declared', 'unknown')
foreach ($kind in $kinds) {
    Assert-True ($trusts -contains [string]$kind.Value.trust) "Kind $($kind.Name) has an unknown trust level."
    Assert-True (@($kind.Value.requires).Count -gt 0) "Kind $($kind.Name) must declare required fields."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$kind.Value.aggregation)) "Kind $($kind.Name) must declare aggregation."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$kind.Value.note)) "Kind $($kind.Name) must be documented."
}
Assert-True ([string]$contract.evidence_kinds.unavailable.aggregation -ceq 'never-imputed') 'Unavailable evidence must never be imputed.'
Assert-True ([string]$contract.evidence_kinds.estimated.trust -ceq 'inferred') 'Estimated evidence must stay inferred.'

$dimensionIds = @($contract.dimensions | ForEach-Object { $_.id })
foreach ($required in @('time_minutes', 'tokens', 'memory_mb', 'storage_mb', 'api_cost_usd', 'concurrency')) {
    Assert-True ($dimensionIds -contains $required) "Dimension $required is missing."
}
foreach ($dimension in @($contract.dimensions)) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$dimension.unit)) "Dimension $($dimension.id) needs a unit."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$dimension.aggregation)) "Dimension $($dimension.id) needs an aggregation rule."
}

$fields = @($contract.evidence_fields)
foreach ($required in @('evidence_id', 'kind', 'dimension', 'source', 'source_kind', 'scope', 'freshness', 'provenance')) {
    Assert-True ($fields -contains $required) "Evidence field $required is missing."
}
foreach ($source in @('runtime-measurement', 'provider-usage', 'owner-estimate', 'child-rollup', 'unavailable')) {
    Assert-True (@($contract.source_kinds) -contains $source) "Source kind $source is missing."
}

$freshness = $contract.freshness
Assert-True ([int]$freshness.observed_max_age_hours -gt 0) 'Observed freshness window must be positive.'
Assert-True ([int]$freshness.estimated_max_age_hours -ge [int]$freshness.observed_max_age_hours) 'Estimated freshness must not be shorter than observed.'
Assert-True ([string]$freshness.stale_behavior -ceq 'mark-stale-never-fabricate') 'Stale evidence must be marked, never fabricated.'
Assert-True ([string]$freshness.recompute_trigger -ceq 'new-attempt') 'Freshness recompute trigger must be new-attempt.'

$aggregation = $contract.aggregation
Assert-True ([string]$aggregation.unavailable_policy -ceq 'never-imputed') 'Aggregation must never impute unavailable dimensions.'
Assert-True ([string]$aggregation.estimated_vs_observed -ceq 'separate-series') 'Estimates and observations must stay in separate series.'
Assert-True ([string]$aggregation.budget_vs_consumed -ceq 'separate-series') 'Budget and consumption must stay in separate series.'
Assert-True ([string]$aggregation.child_rollup -ceq 'sum-with-scope-flag') 'Child rollup must keep a scope flag.'

$budget = $contract.budget
Assert-True ([string]$budget.exhausted_behavior -ceq 'block-new-attempts') 'An exhausted budget must block new attempts.'
Assert-True ([double]$budget.reserve_ratio -ge 0 -and [double]$budget.reserve_ratio -lt 1) 'Reserve ratio must be in [0,1).'

$compatibility = $contract.compatibility
Assert-True ($compatibility.unknown_fields_tolerated -eq $true) 'Unknown evidence fields must be tolerated.'
Assert-True ($compatibility.estimated_never_silently_promoted -eq $true) 'Estimates must never be silently promoted.'
Assert-True ($compatibility.unavailable_is_not_zero -eq $true) 'Unavailable must not be treated as zero.'
Assert-True ($compatibility.aggregation_never_mixes_kinds -eq $true) 'Aggregation must never mix kinds.'
Assert-True ($compatibility.layer_is_read_only -eq $true) 'The evidence layer must stay read-only.'

Assert-True (-not [string]::IsNullOrWhiteSpace([string]$contract.extension_points.descriptor_contract)) 'Extension points need a descriptor contract.'
foreach ($property in $contract.extension_points.PSObject.Properties) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$property.Value)) "Extension point $($property.Name) must be described."
}
Assert-True (@($contract.invalidation_conditions).Count -ge 3) 'Contract needs at least 3 invalidation conditions.'

$integration = $contract.integration
foreach ($relative in @($integration.quota_source, $integration.timing_source)) {
    Assert-True (Test-Path -LiteralPath (Join-Path $root $relative) -PathType Leaf) "Integration source missing: $relative"
}
$projectionPath = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$projectionText = [IO.File]::ReadAllText($projectionPath, $utf8Strict)
Assert-True ($projectionText -match 'provider-quota-continuity-contract\.json') 'Projection must keep loading the quota contract.'
Assert-True ($projectionText -match 'resource') 'Projection must keep a resource section.'

function Test-EvidenceShape($evidence) {
    foreach ($requiredField in @('evidence_id', 'kind', 'dimension', 'source', 'source_kind', 'scope')) {
        $value = $evidence.$requiredField
        if ($null -eq $value -or ([string]$value).Length -eq 0) { throw "Evidence is missing $requiredField." }
    }
    if (-not ($kindNames -contains [string]$evidence.kind)) { throw "Evidence kind $($evidence.kind) is not declared." }
    if (-not ($dimensionIds -contains [string]$evidence.dimension)) { throw "Evidence dimension $($evidence.dimension) is not declared." }
    if ([string]$evidence.kind -eq 'unavailable') {
        if ($null -ne $evidence.value) { throw 'Unavailable evidence must not carry a value.' }
        if ([string]::IsNullOrWhiteSpace([string]$evidence.reason)) { throw 'Unavailable evidence needs a reason.' }
    }
    if ([string]$evidence.kind -eq 'estimated' -and $null -eq $evidence.value) { throw 'Estimated evidence needs a value.' }
    if ([string]$evidence.kind -eq 'budget' -and $null -eq $evidence.limit) { throw 'Budget evidence needs a limit.' }
    return $true
}

$observed = [pscustomobject]@{
    evidence_id = 'RE-0001'
    kind        = 'observed'
    dimension   = 'time_minutes'
    value       = 42.5
    unit        = 'minutes'
    source      = 'agent-session-timing'
    source_kind = 'runtime-measurement'
    scope       = [pscustomobject]@{ work_item_id = 'WORK-1'; attempt_id = 'A-1' }
    observed_at = '2026-10-28T02:00:00Z'
    freshness   = 'fresh'
}
$null = Test-EvidenceShape $observed

$unavailable = [pscustomobject]@{
    evidence_id = 'RE-0002'
    kind        = 'unavailable'
    dimension   = 'tokens'
    value       = $null
    reason      = 'provider did not report usage'
    source      = 'provider-usage'
    source_kind = 'unavailable'
    scope       = [pscustomobject]@{ work_item_id = 'WORK-1' }
    freshness   = 'unknown'
}
$null = Test-EvidenceShape $unavailable

$rejectedUnavailable = $false
try {
    $badUnavailable = $unavailable.PSObject.Copy()
    $badUnavailable.value = 0
    $null = Test-EvidenceShape $badUnavailable
} catch { $rejectedUnavailable = $true }
Assert-True $rejectedUnavailable 'Unavailable evidence carrying a zero value must be rejected.'

$rejectedUnknownKind = $false
try {
    $badKind = $observed.PSObject.Copy()
    $badKind.kind = 'guessed'
    $null = Test-EvidenceShape $badKind
} catch { $rejectedUnknownKind = $true }
Assert-True $rejectedUnknownKind 'An undeclared evidence kind must be rejected.'

$rejectedMissingSource = $false
try {
    $badSource = $observed.PSObject.Copy()
    $badSource.PSObject.Properties.Remove('source')
    $null = Test-EvidenceShape $badSource
} catch { $rejectedMissingSource = $true }
Assert-True $rejectedMissingSource 'Evidence without a source must be rejected.'

$checks = New-Object System.Collections.Generic.List[string]
foreach ($name in @(
        'kind-count-5',
        'unavailable-never-imputed',
        'estimated-stays-inferred',
        'dimensions-have-units-and-aggregation',
        'freshness-bounds',
        'aggregation-separates-series',
        'budget-blocks-new-attempts',
        'compatibility-flags',
        'integration-sources-exist',
        'fixture-observed-accepted',
        'fixture-unavailable-without-value-accepted',
        'negative-unavailable-zero-rejected',
        'negative-unknown-kind-rejected',
        'negative-missing-source-rejected'
    )) { $checks.Add($name) | Out-Null }

[pscustomobject]@{
    status             = 'passed'
    model              = 'agent-resource-evidence-contract'
    contract           = 'config/agent-resource-evidence-contract.json'
    schema_version     = [int]$contract.schema_version
    evidence_kind_count = $kindNames.Count
    dimension_count    = $dimensionIds.Count
    checks             = $checks
} | ConvertTo-Json -Depth 5
