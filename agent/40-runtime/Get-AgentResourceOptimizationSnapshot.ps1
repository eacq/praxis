[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [Parameter(Mandatory = $true)]
    [object]$ResourceEvidence
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\loopx-resource-policy.json'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw "Resource policy is missing: $policyPath" }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.model -ne 'loopx-resource-policy' -or $policy.owner -ne 'codex-self-evolution') { throw 'Resource policy is invalid.' }

function Get-Field([object]$Value, [string]$Name, [object]$Default = $null) {
    if ($null -eq $Value) { return $Default }
    $property = $Value.PSObject.Properties[$Name]
    if ($null -eq $property) { return $Default }
    return $property.Value
}

function Get-Number([object]$Value) {
    if ($null -eq $Value) { return $null }
    $parsed = 0.0
    if ([double]::TryParse([string]$Value, [Globalization.NumberStyles]::Any, [Globalization.CultureInfo]::InvariantCulture, [ref]$parsed)) { return $parsed }
    return $null
}

$measurement = Get-Field $ResourceEvidence 'measurement' $null
$time = Get-Field $measurement 'time' $null
$tokens = Get-Field $measurement 'tokens' $null
$tokenTotals = Get-Field $tokens 'total_tokens' $null
$memory = Get-Field $measurement 'memory' $null
$storage = Get-Field $measurement 'storage' $null

$inputTokens = Get-Number (Get-Field $tokenTotals 'input_tokens' $null)
$cacheHitTokens = Get-Number (Get-Field $tokenTotals 'cache_hit_tokens' $null)
$outputTokens = Get-Number (Get-Field $tokenTotals 'output_tokens' $null)
$totalTokens = Get-Number (Get-Field $tokenTotals 'total_tokens' $null)
$cacheMissTokens = if ($null -ne $inputTokens -and $null -ne $cacheHitTokens) { [math]::Max(0, $inputTokens - $cacheHitTokens) } else { $null }
$cacheHitPercent = if ($inputTokens -and $inputTokens -gt 0 -and $null -ne $cacheHitTokens) { [math]::Round(($cacheHitTokens / $inputTokens) * 100, 2) } else { $null }

$observedDimensions = @(
    if ($null -ne (Get-Number (Get-Field $time 'seconds' $null))) { 'time' }
    if ($null -ne $totalTokens) { 'tokens' }
    if ($null -ne (Get-Number (Get-Field $memory 'working_set_bytes' $null))) { 'memory' }
    if ($null -ne (Get-Number (Get-Field $storage 'aggregate_bytes' $null))) { 'storage' }
)
$status = if ($observedDimensions.Count -eq 4) { 'ready' } elseif ($observedDimensions.Count -gt 0) { 'partial' } else { 'unavailable' }
$contextReuseStatus = if ($null -eq $cacheHitPercent) { 'insufficient-evidence' } elseif ($cacheHitPercent -ge 70) { 'effective' } else { 'review' }
$contextReuseSummary = if ($null -eq $cacheHitPercent) {
    'Token cache evidence is unavailable; keep the current session but do not claim a resource improvement.'
} elseif ($cacheHitPercent -ge 70) {
    "Incremental context reuse is effective: $cacheHitPercent% of measured input tokens were cache hits."
} else {
    "Incremental context reuse needs review: measured cache hits are $cacheHitPercent% of input tokens."
}

[pscustomobject][ordered]@{
    schema_version = 1
    model = 'agent-resource-optimization-snapshot'
    status = $status
    owner = 'codex-self-evolution'
    durable_source = '.codex/project/global-experience-agent-last-run.json'
    policy_source = 'config/loopx-resource-policy.json'
    state_contract = 'Read-only derivation from the current GEA resource ledger and canonical resource policy; no parallel measurements or automatic tuning.'
    failure_boundary = 'Missing or malformed optional measurements degrade only the affected metric and strategy; quality, privacy, rollback, authority, and validation floors remain unchanged.'
    proving_validator = 'scripts/Test-AgentResourceOptimizationSnapshot.ps1'
    scope = 'workspace'
    quality_floor = @($policy.speed_quality_contract.quality_floor)
    timing_layers = @($policy.timing_optimization_contract.layers)
    metrics = [pscustomobject][ordered]@{
        observed_dimensions = @($observedDimensions)
        observed_count = $observedDimensions.Count
        time_seconds = Get-Number (Get-Field $time 'seconds' $null)
        input_tokens = $inputTokens
        cache_hit_tokens = $cacheHitTokens
        cache_miss_tokens = $cacheMissTokens
        cache_hit_percent = $cacheHitPercent
        output_tokens = $outputTokens
        total_tokens = $totalTokens
        working_set_bytes = Get-Number (Get-Field $memory 'working_set_bytes' $null)
        private_memory_bytes = Get-Number (Get-Field $memory 'private_memory_bytes' $null)
        storage_bytes = Get-Number (Get-Field $storage 'aggregate_bytes' $null)
        storage_file_count = Get-Number (Get-Field $storage 'aggregate_file_count' $null)
    }
    strategies = @(
        [pscustomobject][ordered]@{
            id = 'incremental-context-reuse'
            label = 'Incremental context reuse'
            status = $contextReuseStatus
            summary = $contextReuseSummary
            action = 'continue-same-session'
            reversible = $true
            evidence = @('metrics.cache_hit_percent','metrics.cache_miss_tokens','durable_source')
            authority_boundary = 'Recommendation only; it does not skip mandatory Resume, validation, or durable writeback.'
        },
        [pscustomobject][ordered]@{
            id = 'bounded-evidence-loading'
            label = 'Bounded evidence loading'
            status = if ($observedDimensions.Count -ge 3) { 'adopt' } else { 'candidate' }
            summary = 'Prefer incremental durable state and targeted evidence reads; broaden retrieval only when the next decision cannot be made from current evidence.'
            action = 'load-targeted-evidence'
            reversible = $true
            evidence = @('policy_source','metrics.observed_dimensions')
            authority_boundary = 'Evidence routing only; it does not remove required capability, safety, rollback, or validation gates.'
        }
    )
    extension_points = [pscustomobject][ordered]@{
        panel = 'workspace.resource-optimization.panel.v1'
        renderer = 'workspace.resource-optimization.renderer.v1'
        navigation = 'workspace.resource-optimization.navigation.v1'
        action_adapter = 'workspace.resource-optimization.action-adapter.v1'
        validator = 'scripts/Test-AgentResourceOptimizationSnapshot.ps1'
    }
    provenance = [pscustomobject][ordered]@{
        source = [string](Get-Field $ResourceEvidence 'source' '')
        source_status = [string](Get-Field $ResourceEvidence 'status' 'not-available')
        generated_at = [DateTime]::UtcNow.ToString('o')
        redaction = 'allowlisted aggregate metrics only'
    }
    authority_boundary = 'Read-only recommendation; execution levels, defaults, installation, credentials, publication, Git, release, and production remain independently gated.'
}
