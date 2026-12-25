[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
)

$ErrorActionPreference = 'Stop'
$parser = Join-Path $PSScriptRoot 'Get-CodexRolloutTokenUsage.ps1'
$fixture = Join-Path $PSScriptRoot 'tests\fixtures\codex-rollout-token-count.jsonl'
$fixtureStream = [IO.FileStream]::new($fixture, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
try { $result = & $parser -ProjectRoot $ProjectRoot -RolloutPath $fixture | ConvertFrom-Json }
finally { $fixtureStream.Dispose() }
if ($result.status -ne 'measured' -or $result.validation.status -ne 'exact-cumulative-match') { throw 'Codex rollout token usage did not produce an exact measured result.' }
if ($result.event_count -ne 4 -or $result.duplicate_event_count -ne 1) { throw 'Codex rollout event and duplicate counts are incorrect.' }
$modelA = @($result.records | Where-Object { $_.provider -eq 'fixture-openai' -and $_.model -eq 'model-a' })
$modelB = @($result.records | Where-Object { $_.provider -eq 'fixture-openai' -and $_.model -eq 'model-b' })
if ($modelA.Count -ne 1 -or $modelA[0].input_tokens -ne 160 -or $modelA[0].cache_hit_tokens -ne 80 -or $modelA[0].cache_miss_tokens -ne 80 -or $modelA[0].total_tokens -ne 180) { throw 'Model A token aggregation is incorrect.' }
if ($modelB.Count -ne 1 -or $modelB[0].input_tokens -ne 40 -or $modelB[0].cache_hit_tokens -ne 20 -or $modelB[0].cache_miss_tokens -ne 20 -or $modelB[0].total_tokens -ne 50) { throw 'Model B token aggregation is incorrect.' }
if ($result.privacy.raw_session_content_retained -or $result.privacy.credentials_read -or $result.privacy.prompts_or_responses_written) { throw 'Codex rollout privacy boundary was violated.' }
Write-Output 'Codex rollout token usage test passed.'
