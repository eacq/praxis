[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
)

$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'Invoke-ComprehensiveResourceLedger.ps1'
$fixture = Join-Path $PSScriptRoot 'tests\fixtures\resource-usage.json'
$rolloutFixture = Join-Path $PSScriptRoot 'tests\fixtures\codex-rollout-token-count.jsonl'
$result = & $script -ProjectRoot $ProjectRoot -TokenUsagePath $fixture -SkipStorageSampling -SkipProcessSampling | ConvertFrom-Json
if ($result.result -ne 'resource-ledger-generated') { throw 'Resource ledger did not generate a result.' }
if ($result.tokens.status -ne 'measured') { throw 'Fixture token usage was not fully measured.' }
if ([int64]$result.tokens.total_tokens -ne 250) { throw "Unexpected fixture total token count: $($result.tokens.total_tokens)" }
if (@($result.tokens.records | Where-Object { $_.provider -eq 'fixture-provider' -and $_.model -eq 'fixture-model' }).Count -ne 1) { throw 'Provider/model distinction is missing.' }
if (@($result.tokens.provider_totals | Where-Object { $_.provider -eq 'fixture-provider' -and $_.cache_hit_tokens -eq 40 -and $_.cache_miss_tokens -eq 60 -and $_.cache_status -eq 'measured' }).Count -ne 1) { throw 'Provider cache hit/miss split is missing.' }
if (@($result.tokens.provider_totals | Where-Object { $_.provider -eq 'second-provider' -and $_.cache_hit_tokens -eq 0 -and $_.cache_miss_tokens -eq 80 }).Count -ne 1) { throw 'Second provider cache miss record is missing.' }
if (@($result.tokens.provider_totals).Count -ne 2) { throw 'Provider aggregation is missing.' }
if ($result.memory.status -ne 'not-sampled') { throw 'Memory skip boundary was not preserved.' }
if ($result.storage.status -ne 'not-sampled') { throw 'Storage skip boundary was not preserved.' }
if ($result.safety.credentials_read -or $result.safety.network_requests_sent -or $result.safety.auto_optimization_applied) { throw 'Resource ledger safety boundary was violated.' }
$rolloutResult = & $script -ProjectRoot $ProjectRoot -CodexRolloutPath $rolloutFixture -SkipStorageSampling -SkipProcessSampling | ConvertFrom-Json
if ($rolloutResult.tokens.status -ne 'measured' -or $rolloutResult.tokens.total_tokens -ne 230 -or $rolloutResult.tokens.measurement.validation_status -ne 'exact-cumulative-match') { throw 'Codex rollout telemetry was not integrated into the comprehensive ledger.' }
if (@($rolloutResult.tokens.records | Where-Object { $_.model -eq 'model-a' -and $_.cache_hit_tokens -eq 80 -and $_.cache_miss_tokens -eq 80 }).Count -ne 1) { throw 'Codex rollout model/cache split was not preserved by the ledger.' }
Write-Output "Comprehensive resource ledger test passed: tokens=$($result.tokens.total_tokens); providers=$(@($result.tokens.provider_totals).Count); cache-hit/miss=40/60; time-status=$($result.time.task_status)."
