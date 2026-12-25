[CmdletBinding()]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$provider = Join-Path $RepositoryRoot 'agent\40-runtime\Get-AgentResourceOptimizationSnapshot.ps1'
$evidence = [pscustomobject]@{
    status = 'persisted'
    source = '.codex/project/global-experience-agent-last-run.json'
    measurement = [pscustomobject]@{
        time = [pscustomobject]@{ seconds = 2.5 }
        tokens = [pscustomobject]@{ total_tokens = [pscustomobject]@{ input_tokens = 1000; cache_hit_tokens = 800; output_tokens = 100; total_tokens = 1100 } }
        memory = [pscustomobject]@{ working_set_bytes = 512MB; private_memory_bytes = 400MB }
        storage = [pscustomobject]@{ aggregate_bytes = 2GB; aggregate_file_count = 200 }
    }
}
$result = & $provider -RepositoryRoot $RepositoryRoot -ResourceEvidence $evidence
if ($result.model -ne 'agent-resource-optimization-snapshot' -or $result.schema_version -ne 1 -or $result.status -ne 'ready') { throw 'Resource optimization snapshot contract failed.' }
if ($result.metrics.cache_hit_percent -ne 80 -or $result.metrics.cache_miss_tokens -ne 200 -or $result.metrics.observed_count -ne 4) { throw 'Resource optimization metrics failed.' }
if (@($result.strategies).Count -lt 2 -or $result.strategies[0].status -ne 'effective') { throw 'Resource optimization strategies failed.' }
if ($result.owner -ne 'codex-self-evolution' -or -not $result.state_contract -or -not $result.failure_boundary -or -not $result.proving_validator) { throw 'Owner, state, failure, or validator contract failed.' }
if ($result.extension_points.panel -ne 'workspace.resource-optimization.panel.v1' -or $result.extension_points.action_adapter -ne 'workspace.resource-optimization.action-adapter.v1') { throw 'Resource optimization extension points failed.' }
if (@($result.quality_floor).Count -lt 5 -or @($result.timing_layers).Count -ne 7) { throw 'Resource policy projection failed.' }

$degraded = & $provider -RepositoryRoot $RepositoryRoot -ResourceEvidence ([pscustomobject]@{ status='not-available'; source=$null; measurement=$null })
if ($degraded.status -ne 'unavailable' -or $degraded.strategies[0].status -ne 'insufficient-evidence') { throw 'Missing evidence did not degrade safely.' }

[pscustomobject]@{
    status = 'passed'
    model = 'agent-resource-optimization-snapshot-test'
    cache_hit_percent = $result.metrics.cache_hit_percent
    cache_miss_tokens = $result.metrics.cache_miss_tokens
    timing_layers = @($result.timing_layers).Count
    owner_state_failure_validator = $true
    extension_points = $true
    degraded_boundary = $true
    read_only = $true
} | ConvertTo-Json -Depth 4
