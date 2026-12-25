[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$TopologyPath = '',
    [string]$ObservedInventoryPath = '',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($TopologyPath)) { $TopologyPath = Join-Path $ProjectRoot '.codex\project\unit-topology-review.json' }
if (-not (Test-Path -LiteralPath $TopologyPath -PathType Leaf)) { throw "Topology review not found: $TopologyPath" }
$topology = Get-Content -LiteralPath $TopologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($topology.architecture_fit_review.rows | Where-Object { $_.unit_type -eq 'functional' })

if ([string]::IsNullOrWhiteSpace($ObservedInventoryPath)) {
    $ObservedInventoryPath = Join-Path $ProjectRoot '.codex\project\timing-analysis\experience-agent-functional-unit-inventory.json'
}
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
$observedInventory = if (Test-Path -LiteralPath $ObservedInventoryPath -PathType Leaf) {
    Get-Content -LiteralPath $ObservedInventoryPath -Raw -Encoding UTF8 | ConvertFrom-Json
}
$observedByPath = Get-ObservedTimingIndex $observedInventory

$units = foreach ($row in $rows) {
    $pathKey = ([string]$row.path).Replace('/', '\')
    $source = $observedByPath[$pathKey]
    $metrics = if (Test-CurrentTiming $source $row.content_hash) { $source.timing_metrics }
        elseif (-not $observedByPath.ContainsKey($pathKey) -and (Test-CurrentTiming $row $row.content_hash)) { $row.timing_metrics }
        else { $null }
    if ($null -eq $metrics) {
        $metrics = [ordered]@{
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
            note = 'No observed duration exists; seconds remain null and are never fabricated.'
        }
    }
    [ordered]@{
        path = [string]$row.path
        content_hash = $row.content_hash
        historical_only = ($observedByPath.ContainsKey($pathKey) -and $metrics.status -ne 'observed')
        owner = [string]$row.inferred_owner
        timing_metrics = $metrics
        terminal_measurement_status = if ($metrics.status -eq 'observed') { 'observed' } else { 'baseline-required' }
        next_measurement_authority = if ($metrics.status -eq 'observed') { 'session-timing-ledger' } else { [string]$row.inferred_owner }
        observed_evidence_source = if ($metrics.status -eq 'observed') { [string]$metrics.source } else { $null }
    }
}

$result = [ordered]@{
    schema_version = 1
    result = 'integrated-ledger-generated'
    snapshot = $topology.snapshot
    historical_only_count = @($units | Where-Object historical_only).Count
    generated_at = [DateTime]::UtcNow.ToString('o')
    scope = 'all-current-functional-units-in-unit-topology-review'
    source = '.codex/project/unit-topology-review.json'
    observed_inventory_source = if (Test-Path -LiteralPath $ObservedInventoryPath -PathType Leaf) { $ObservedInventoryPath } else { $null }
    total_functional_units = @($units).Count
    observed_functional_units = @($units | Where-Object { $_.timing_metrics.status -eq 'observed' }).Count
    baseline_required_functional_units = @($units | Where-Object { $_.timing_metrics.status -ne 'observed' }).Count
    rule = 'Every current functional unit has a composite timing metric object. Only session observations populate seconds; missing observations remain explicit and are never fabricated.'
    functional_units = @($units)
}

if ($Apply) {
    $outputDir = Join-Path $ProjectRoot '.codex\project\timing-analysis'
    New-Item -ItemType Directory -Force -Path $outputDir | Out-Null
    $outputPath = Join-Path $outputDir 'functional-unit-timing-ledger.json'
    [IO.File]::WriteAllText($outputPath, (($result | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $result['output'] = '.codex/project/timing-analysis/functional-unit-timing-ledger.json'
}
$result | ConvertTo-Json -Depth 12
