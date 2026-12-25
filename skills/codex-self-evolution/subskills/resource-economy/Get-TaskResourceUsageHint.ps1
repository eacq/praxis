[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [datetime]$TaskStartedAt = [datetime]::MinValue,
    [datetime]$TaskCompletedAt = [datetime]::Now,
    [Nullable[double]]$OperationSeconds,
    [string]$RolloutPath = '',
    [string]$TaskId = '',
    [switch]$SkipTimingDiscovery,
    [string]$SessionStatePath = '',
    [string]$TimingLedgerPath = '',
    [string]$TaskTimingPath = '',
    [string[]]$FunctionalUnitPaths = @(),
    [switch]$SkipTokenUsage,
    [switch]$Markdown,
    [switch]$Apply,
    [string]$OutputPath = ''
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')
$tokenParser = Join-Path $PSScriptRoot 'Get-CodexRolloutTokenUsage.ps1'
if (-not (Test-Path -LiteralPath $tokenParser -PathType Leaf)) { throw "Missing token usage parser: $tokenParser" }

function New-Layer {
    param([object]$Value)
    if ($null -eq $Value) { return [ordered]@{ status='not-measured'; seconds=$null } }
    return [ordered]@{ status='measured'; seconds=[math]::Round([double]$Value, 3) }
}

# 任务墙钟：仅在调用方提供真实开始时间时才算测量。
$wallSeconds = $null
$taskWallSource = 'task-wall-clock'
$wallStartedAt = $null
if ($TaskStartedAt -gt [datetime]::MinValue) {
    $wallSeconds = [math]::Round((($TaskCompletedAt.ToUniversalTime() - $TaskStartedAt.ToUniversalTime()).TotalSeconds), 3)
    $wallStartedAt = $TaskStartedAt.ToString('o')
} elseif (-not $TaskTimingPath -and $TaskId -and -not $SkipTimingDiscovery) {
    $TaskTimingPath = Join-Path $root '.codex\project\runtime-evidence\task-timing\current.json'
}
if ($null -eq $wallSeconds -and $TaskTimingPath -and (Test-Path -LiteralPath $TaskTimingPath -PathType Leaf)) {
    $timingRecord = Get-Content -LiteralPath $TaskTimingPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($timingRecord.task_started_at -and (-not $TaskId -or $timingRecord.task_id -eq $TaskId)) {
        try {
            $ts = ([datetime]$timingRecord.task_started_at).ToUniversalTime()
            if ($ts -gt [datetime]::MinValue) {
                $wallSeconds = [math]::Round((($TaskCompletedAt.ToUniversalTime() - $ts).TotalSeconds), 3)
                $wallStartedAt = $ts.ToString('o')
                $taskWallSource = 'task-wall-clock-auto'
            }
        } catch { }
    }
}
$wall = [ordered]@{
    status = if ($null -ne $wallSeconds) { 'measured' } else { 'not-measured' }
    started_at = $wallStartedAt
    completed_at = $TaskCompletedAt.ToString('o')
    wall_clock_seconds = $wallSeconds
    source = $taskWallSource
    note = if ($null -ne $wallSeconds) { '' } else { 'caller-task-start-required or task-timing record required; never inferred from an operation timer' }
}

# 会话计时层（独立视图，用于诊断；报告只展示总时间与最大耗时功能元）。
$sessionState = $null
if (-not $SessionStatePath -and -not $TaskId) {
    $candidate = Get-ChildItem -LiteralPath (Join-Path $root '.codex\project\agent-sessions') -Filter 'state.json' -Recurse -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if ($candidate) { $SessionStatePath = $candidate.FullName }
}
if ($SessionStatePath -and (Test-Path -LiteralPath $SessionStatePath -PathType Leaf)) {
    $sessionState = Get-Content -LiteralPath $SessionStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
}
$timing = if ($sessionState -and $sessionState.PSObject.Properties.Name -contains 'timing') { $sessionState.timing } else { $null }
$sessionLayer = New-Layer $(if ($timing) { $timing.agent_session_wall_clock_seconds } else { $null })
$controllerLayer = New-Layer $(if ($timing) { $timing.controller_wall_clock_seconds } else { $null })
$operationLayer = if ($null -ne $OperationSeconds) { New-Layer $OperationSeconds } elseif ($timing) { New-Layer $timing.operation_wall_clock_seconds } else { New-Layer $null }
$taskLayerSeconds = $null
if ($null -ne $wallSeconds) { $taskLayerSeconds = $wallSeconds }
elseif (-not $TaskId -and $timing -and $timing.task_time_available -and $null -ne $timing.task_wall_clock_seconds) { $taskLayerSeconds = $timing.task_wall_clock_seconds }
$taskLayer = New-Layer $taskLayerSeconds
$hostLayer = New-Layer $(if ($timing -and $timing.host_worked_status -and $timing.host_worked_status -ne 'not-provided' -and $null -ne $timing.host_reported_worked_seconds) { $timing.host_reported_worked_seconds } else { $null })
$clientLayer = New-Layer $(if ($timing -and $timing.client_timing -and $timing.client_timing.available -and $null -ne $timing.client_timing.client_turn_duration_sum_seconds) { $timing.client_timing.client_turn_duration_sum_seconds } else { $null })

# 功能元计时台账：总时间（composite 合计）与最大耗时功能元。
$composite = [ordered]@{ status='not-measured'; seconds=$null; matched_units=0; observed_units=0; max_unit=$null }
if ($TimingLedgerPath -and (Test-Path -LiteralPath $TimingLedgerPath -PathType Leaf)) {
    $ledger = Get-Content -LiteralPath $TimingLedgerPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $ledgerUnits = @($ledger.functional_units)
    $compositeSeconds = 0.0
    $maxUnit = $null
    foreach ($unitPath in @($FunctionalUnitPaths)) {
        $norm = ([string]$unitPath) -replace '\\', '/'
        $row = @($ledgerUnits | Where-Object { (([string]$_.path) -replace '\\', '/') -eq $norm } | Select-Object -First 1)
        if ($row.Count -eq 0) { continue }
        $composite.matched_units++
        $tm = $row[0].timing_metrics
        if ($tm -and $tm.status -eq 'observed' -and $null -ne $tm.composite_time_seconds) {
            $compositeSeconds += [double]$tm.composite_time_seconds
            $composite.observed_units++
            if ($null -eq $maxUnit -or [double]$tm.composite_time_seconds -gt [double]$maxUnit.seconds) {
                $maxUnit = [ordered]@{ path = [string]$row[0].path; seconds = [math]::Round([double]$tm.composite_time_seconds, 3) }
            }
        }
    }
    if ($composite.matched_units -gt 0 -and $composite.observed_units -gt 0) {
        $composite.seconds = [math]::Round($compositeSeconds, 3)
        $composite.status = if ($composite.observed_units -lt $composite.matched_units) { 'partial' } else { 'measured' }
        $composite.max_unit = $maxUnit
    }
}

# 总时间：任务墙钟 > 会话墙钟 > 功能元台账 composite 合计。
$totalSeconds = $null
$totalSource = $null
if ($null -ne $wallSeconds) { $totalSeconds = $wallSeconds; $totalSource = $taskWallSource }
elseif ($sessionLayer.status -eq 'measured') { $totalSeconds = $sessionLayer.seconds; $totalSource = 'agent-session-wall-clock' }
elseif ($composite.status -in @('measured','partial') -and $null -ne $composite.seconds) { $totalSeconds = $composite.seconds; $totalSource = 'functional-unit-ledger-composite' }

$comprehensive = [ordered]@{
    status = if ($null -ne $totalSeconds) { 'measured' } else { 'not-measured' }
    total_time_seconds = $totalSeconds
    total_time_source = $totalSource
    max_functional_unit = $composite.max_unit
    composite_status = $composite.status
    composite_time_seconds = $composite.seconds
    composite_matched_units = $composite.matched_units
    composite_observed_units = $composite.observed_units
    layers = [ordered]@{
        agent_session_wall_clock_seconds = $sessionLayer
        controller_wall_clock_seconds = $controllerLayer
        operation_wall_clock_seconds = $operationLayer
        task_wall_clock_seconds = $taskLayer
        host_reported_worked_seconds = $hostLayer
        client_turn_duration_sum_seconds = $clientLayer
    }
    source = 'agent-session-timing + functional-unit-timing-ledger'
    note = '报告只展示总时间与最大耗时功能元；layers 为诊断用独立视图，不互相加总。'
}

# 令牌用量（provider 原始计数，绝不从文本/时间推断）。
$tokens = $null
if (-not $SkipTokenUsage) {
    if ($RolloutPath) {
        $tokens = & $tokenParser -ProjectRoot $root -RolloutPath $RolloutPath | ConvertFrom-Json
    } elseif (-not $TaskId) {
        $tokens = & $tokenParser -ProjectRoot $root | ConvertFrom-Json
    }
}
$tokenSummary = [ordered]@{
    status = if ($null -eq $tokens -or $tokens.status -notin @('measured','partial')) { 'not-measured' } else { [string]$tokens.status }
    source = if ($null -eq $tokens) { 'skipped' } else { [string]$tokens.source }
    session_id = if ($null -eq $tokens) { $null } else { [string]$tokens.session_id }
    validation = if ($null -eq $tokens) { $null } else { [string]$tokens.validation.status }
    records = if ($null -eq $tokens) { @() } else { @($tokens.records) }
    totals = if ($null -eq $tokens) { $null } else { $tokens.validation.aggregated_records }
    note = if ($null -eq $tokens) { 'token usage skipped or unavailable' } else { 'provider-primary cumulative counters; no text/time inference' }
}

$result = [ordered]@{
    schema_version = 1
    result = 'task-resource-usage-hint'
    project_root = $root
    task_wall_clock = $wall
    comprehensive_time = $comprehensive
    tokens = $tokenSummary
    privacy = [ordered]@{
        raw_session_content_retained = $false
        credentials_read = $false
        prompts_or_responses_written = $false
        inferred_tokens_from_text_or_time = $false
    }
    generated_at = [DateTime]::UtcNow.ToString('o')
}
if ($Apply -and $OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($OutputPath, (($result | ConvertTo-Json -Depth 14) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
if ($Markdown) {
    $lines = @()
    $lines += '**资源占用提示**'
    if ($comprehensive.status -eq 'measured') {
        $sourceLabel = switch ($totalSource) {
            'task-wall-clock' { '任务墙钟' }
            'task-wall-clock-auto' { '任务墙钟（自动记录）' }
            'agent-session-wall-clock' { 'Agent 会话墙钟' }
            'functional-unit-ledger-composite' { '功能元台账合计' }
            default { $totalSource }
        }
        $lines += ("- 总时间：{0}s（来源：{1}）" -f $comprehensive.total_time_seconds, $sourceLabel)
    } else {
        $lines += '- 总时间：未测量（需要真实任务开始时间或可用计时证据）'
    }
    if ($comprehensive.max_functional_unit) {
        $lines += ("- 最大耗时功能元：{0}，{1}s" -f $comprehensive.max_functional_unit.path, $comprehensive.max_functional_unit.seconds)
    } else {
        $lines += '- 最大耗时功能元：未测量（无已观测的功能元计时样本）'
    }
    if ($tokenSummary.status -in @('measured','partial')) {
        foreach ($rec in @($tokenSummary.records)) {
            $lines += ("- 令牌[{0}/{1}]：输入 {2}（缓存命中 {3} / 未命中 {4}）、输出 {5}、总计 {6}（校验：{7}）" -f $rec.provider, $rec.model, $rec.input_tokens, $(if ($null -ne $rec.cache_hit_tokens) { $rec.cache_hit_tokens } else { '未测量' }), $(if ($null -ne $rec.cache_miss_tokens) { $rec.cache_miss_tokens } else { '未测量' }), $rec.output_tokens, $rec.total_tokens, $tokenSummary.validation)
        }
    } else {
        $lines += '- 令牌：未测量（无 provider 原始计数；不从文本/时间推断）'
    }
    $src = if ($tokenSummary.status -in @('measured','partial')) { $tokenSummary.source } else { '计时/运行数据' }
    $lines += ("- 数据来源：" + $src)
    return ($lines -join "`n")
}
$result | ConvertTo-Json -Depth 14