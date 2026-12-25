[CmdletBinding()]
param([string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$hint = Join-Path $PSScriptRoot 'Get-TaskResourceUsageHint.ps1'
$startTiming = Join-Path $PSScriptRoot 'Start-TaskTiming.ps1'
$tokenFixture = Join-Path $PSScriptRoot 'tests\fixtures\codex-rollout-token-count.jsonl'
$sessionFixture = Join-Path $PSScriptRoot 'tests\fixtures\session-state-timing.json'
$ledgerFixture = Join-Path $PSScriptRoot 'tests\fixtures\functional-unit-timing-ledger.json'
$timingFixture = Join-Path $PSScriptRoot 'tests\fixtures\task-timing-current.json'
foreach ($p in @($hint, $startTiming, $tokenFixture, $sessionFixture, $ledgerFixture, $timingFixture)) { if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "Missing $p" } }

$units = @(
    'skills/resource-economy/Get-TaskResourceUsageHint.ps1',
    'skills/resource-economy/Test-TaskResourceUsageHint.ps1',
    'scripts/Invoke-CompleteGlobalExperienceIteration.ps1'
)

# 1. Caller start: measured with source task-wall-clock
$start = [datetime]::UtcNow.AddMinutes(-5)
$r1 = & $hint -ProjectRoot $root -RolloutPath $tokenFixture -SessionStatePath $sessionFixture -TimingLedgerPath $ledgerFixture -FunctionalUnitPaths $units -TaskStartedAt $start -TaskCompletedAt ([datetime]::UtcNow) | ConvertFrom-Json
if ($r1.comprehensive_time.status -ne 'measured' -or $r1.comprehensive_time.total_time_source -ne 'task-wall-clock') { throw 'Caller start should yield task-wall-clock total time.' }
if ($r1.comprehensive_time.composite_time_seconds -ne 32.5 -or $r1.comprehensive_time.composite_status -ne 'partial') { throw 'Ledger composite incorrect.' }
if ($r1.comprehensive_time.max_functional_unit.seconds -ne 20.0 -or $r1.comprehensive_time.max_functional_unit.path -notmatch 'Invoke-CompleteGlobalExperienceIteration') { throw 'Max functional unit selection is incorrect.' }
if ($r1.comprehensive_time.layers.agent_session_wall_clock_seconds.seconds -ne 5114.124) { throw 'Agent session layer incorrect.' }
if ($r1.tokens.status -ne 'measured') { throw 'Token usage should be measured from the fixture.' }

# 2. Auto task timing: no caller start, timing record read -> task-wall-clock-auto
$r2 = & $hint -ProjectRoot $root -RolloutPath $tokenFixture -SessionStatePath $sessionFixture -TimingLedgerPath $ledgerFixture -FunctionalUnitPaths $units -TaskTimingPath $timingFixture | ConvertFrom-Json
if ($r2.task_wall_clock.status -ne 'measured' -or $r2.task_wall_clock.source -ne 'task-wall-clock-auto' -or $r2.task_wall_clock.wall_clock_seconds -le 0) { throw 'Auto task timing should be measured from the timing record.' }
if ($r2.comprehensive_time.total_time_source -ne 'task-wall-clock-auto') { throw 'Comprehensive total should use the auto task-wall-clock source.' }

# 3. Honest not-measured: no caller start, missing timing record, no ledger units, tokens skipped
$r3 = & $hint -ProjectRoot $root -SkipTokenUsage -SessionStatePath (Join-Path $PSScriptRoot 'tests\fixtures\missing-state.json') -TimingLedgerPath $ledgerFixture -TaskTimingPath (Join-Path $PSScriptRoot 'tests\fixtures\missing-timing.json') | ConvertFrom-Json
if ($r3.comprehensive_time.status -ne 'not-measured' -or $null -ne $r3.comprehensive_time.total_time_seconds) { throw 'Comprehensive time must stay not-measured without evidence.' }

# 4. Start-TaskTiming preview contract (no write)
$preview = & $startTiming -ProjectRoot $root -TaskId 'fixture-preview' -NoWrite | ConvertFrom-Json
if ($preview.status -ne 'ready' -or -not $preview.would_write_path -or -not $preview.task_started_at) { throw 'Start-TaskTiming preview contract failed.' }

# 5. Markdown renders Chinese report with total and max unit
$md = & $hint -ProjectRoot $root -RolloutPath $tokenFixture -SessionStatePath $sessionFixture -TimingLedgerPath $ledgerFixture -FunctionalUnitPaths $units -TaskTimingPath $timingFixture -Markdown
if ($md -notmatch '资源占用提示' -or $md -notmatch '总时间' -or $md -notmatch '最大耗时功能元' -or $md -notmatch '令牌\[') { throw 'Chinese markdown report missing required sections.' }

# 6. Privacy boundary
if ($r1.privacy.raw_session_content_retained -or $r1.privacy.credentials_read -or $r1.privacy.prompts_or_responses_written -or $r1.privacy.inferred_tokens_from_text_or_time) { throw 'Resource hint privacy boundary was violated.' }

[pscustomobject]@{
    schema_version = 1
    result = 'task-resource-usage-hint-test'
    status = 'passed'
    caller_start_source = 'task-wall-clock'
    auto_start_source = 'task-wall-clock-auto'
    composite_seconds = 32.5
    max_unit_seconds = 20.0
    start_timing_preview = 'ready'
    language = 'chinese-report'
    privacy = 'passed'
} | ConvertTo-Json -Depth 4