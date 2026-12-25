[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ProjectRoot = 'F:\codex',
    [string]$OutputPath = '',
    [string]$MarkdownPath = '',
    [string]$TokenUsagePath = '',
    [string]$CodexRolloutPath = '',
    [string]$CodexHome = '',
    [string]$AgentStatePath = '',
    [string]$RunId = '',
    [string]$TaskId = '',
    [string]$LlmProvider = '',
    [string]$LlmModel = '',
    [string]$Source = 'local-resource-ledger',
    [datetime]$TaskStartedAt = [datetime]::MinValue,
    [datetime]$TaskCompletedAt = [datetime]::MinValue,
    [string]$TaskTimingPath = '',
    [string[]]$ExcludedStorageDirectories = @('.git'),
    [string]$MemoryProcessNamePattern = '(?i)^(codex|codex-desktop|codebase-memory-mcp)$',
    [switch]$IncludeRepositoryTotal,
    [switch]$SkipCodexRolloutDiscovery,
    [switch]$SkipStorageSampling,
    [switch]$SkipSharedTimingLedger,
    [switch]$SkipProcessSampling,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $root '.codex\project\resource-management\comprehensive-resource-ledger.json' }
if ([string]::IsNullOrWhiteSpace($MarkdownPath)) { $MarkdownPath = Join-Path $root '.codex\project\resource-management\comprehensive-resource-ledger.md' }
if ([string]::IsNullOrWhiteSpace($RunId)) { $RunId = 'resource-ledger-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') }

$stopwatch = [Diagnostics.Stopwatch]::StartNew()

function Read-JsonFile([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
}

function ConvertTo-NullableInt64([object]$Value) {
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return $null }
    $number = 0L
    if ([Int64]::TryParse([string]$Value, [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$number) -and $number -ge 0) { return $number }
    throw "Resource ledger expects a non-negative integer, received: $Value"
}

function Get-FirstRecordValue([object]$Record, [string[]]$Names) {
    foreach ($name in $Names) {
        if ($Record -and $Record.PSObject.Properties.Name -contains $name -and $null -ne $Record.$name) { return $Record.$name }
    }
    return $null
}

function Get-NullableSum([object[]]$Rows, [string]$Property) {
    $values = @($Rows | Where-Object { $null -ne $_.$Property } | ForEach-Object { [Int64]$_.$Property })
    if ($values.Count -eq 0) { return $null }
    return [Int64](($values | Measure-Object -Sum).Sum)
}

function Get-RelativePath([string]$Base, [string]$Path) {
    return $Path.Substring($Base.Length).TrimStart('\', '/') -replace '\\', '/'
}

function Get-StorageScope([string]$Label, [string]$Path, [bool]$Aggregate, [string[]]$ExcludedDirectories) {
    $resolved = $null
    try { $resolved = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).Path } catch {
        return [ordered]@{ label=$Label; path=(Get-RelativePath $root $Path); status='not-found'; file_count=0; bytes=0; aggregate=$Aggregate; excluded_directories=@($ExcludedDirectories) }
    }
    $files = if (Test-Path -LiteralPath $resolved -PathType Leaf) { @(Get-Item -LiteralPath $resolved) } else { @(Get-ChildItem -LiteralPath $resolved -File -Recurse -Force -ErrorAction SilentlyContinue) }
    $count = 0L
    $bytes = 0L
    foreach ($file in $files) {
        $relative = Get-RelativePath $root $file.FullName
        $segments = @($relative -split '/')
        if (@($segments | Where-Object { $ExcludedDirectories -contains $_ }).Count -gt 0) { continue }
        $count++
        $bytes += [Int64]$file.Length
    }
    return [ordered]@{ label=$Label; path=(Get-RelativePath $root $resolved); status='observed'; file_count=$count; bytes=$bytes; aggregate=$Aggregate; excluded_directories=@($ExcludedDirectories); source='Get-ChildItem-file-length' }
}

function Get-ProcessMemorySnapshot([string]$Pattern) {
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $Pattern })) {
        try { [void]$rows.Add([ordered]@{ process_name=[string]$process.ProcessName; process_id=[int]$process.Id; working_set_bytes=[Int64]$process.WorkingSet64; private_memory_bytes=[Int64]$process.PrivateMemorySize64; peak_working_set_bytes=[Int64]$process.PeakWorkingSet64 }) } catch { }
    }
    $working = if ($rows.Count -gt 0) { [Int64](($rows | ForEach-Object { $_.working_set_bytes } | Measure-Object -Sum).Sum) } else { $null }
    $private = if ($rows.Count -gt 0) { [Int64](($rows | ForEach-Object { $_.private_memory_bytes } | Measure-Object -Sum).Sum) } else { $null }
    $peak = if ($rows.Count -gt 0) { [Int64](($rows | ForEach-Object { $_.peak_working_set_bytes } | Measure-Object -Sum).Sum) } else { $null }
    $processArray = $rows.ToArray()
    $memoryStatus = if ($rows.Count -gt 0) { 'observed-snapshot' } else { 'not-observed' }
    return [ordered]@{ status=$memoryStatus; source='Get-Process'; process_name_pattern=$Pattern; process_count=$rows.Count; working_set_bytes=$working; private_memory_bytes=$private; peak_working_set_bytes=$peak; processes=$processArray; note='Point-in-time process memory only; task peak and interval delta require start/end observations.' }
}

$completedAt = if ($TaskCompletedAt -ne [datetime]::MinValue) { $TaskCompletedAt.ToUniversalTime() } else { [DateTime]::UtcNow }
$taskTimingPath = if ($TaskTimingPath) { $TaskTimingPath } elseif (-not $TaskId) { Join-Path $root '.codex\project\task-timing-last.json' }
$functionalTimingPath = Join-Path $root '.codex\project\timing-analysis\functional-unit-timing-ledger.json'
$taskTiming = Read-JsonFile $taskTimingPath
if ($taskTiming -and $TaskId -and $taskTiming.task_id -ne $TaskId) { $taskTiming = $null }
$functionalTiming = if (-not $SkipSharedTimingLedger) { Read-JsonFile $functionalTimingPath }
if ([string]::IsNullOrWhiteSpace($AgentStatePath) -and -not $TaskId) {
    $sessionRoot = Join-Path $root '.codex\project\agent-sessions'
    $latest = @(Get-ChildItem -LiteralPath $sessionRoot -Filter state.json -File -Recurse -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1)
    if ($latest.Count -gt 0) { $AgentStatePath = $latest[0].FullName }
}
$agentState = Read-JsonFile $AgentStatePath

$modelLabels = New-Object System.Collections.Generic.List[string]
if ($LlmProvider -and $LlmModel) { [void]$modelLabels.Add("$LlmProvider/$LlmModel") }
if ($agentState -and $agentState.model_history) { foreach ($label in @($agentState.model_history)) { if ($label) { [void]$modelLabels.Add([string]$label) } } }
if ($agentState -and $agentState.caller_context -and $agentState.caller_context.model_provider -and $agentState.caller_context.model_id) { [void]$modelLabels.Add("$($agentState.caller_context.model_provider)/$($agentState.caller_context.model_id)") }
$modelLabels = @($modelLabels | Select-Object -Unique)

$tokenInput = Read-JsonFile $TokenUsagePath
$tokenDiscovery = [ordered]@{
    status = if ($tokenInput) { 'caller-supplied-token-usage' } else { 'not-attempted' }
    source = if ($tokenInput) { 'TokenUsagePath' } else { $null }
    session_id = $null
    rollout_file = $null
    validation_status = $null
    raw_session_content_retained = $false
}
if ($null -eq $tokenInput -and (-not [string]::IsNullOrWhiteSpace($CodexRolloutPath) -or (-not $TaskId -and -not $SkipCodexRolloutDiscovery))) {
    $rolloutAdapter = Join-Path $PSScriptRoot 'Get-CodexRolloutTokenUsage.ps1'
    try {
        $adapterArgs = @{ ProjectRoot=$root }
        if (-not [string]::IsNullOrWhiteSpace($CodexRolloutPath)) { $adapterArgs['RolloutPath'] = $CodexRolloutPath }
        if (-not [string]::IsNullOrWhiteSpace($CodexHome)) { $adapterArgs['CodexHome'] = $CodexHome }
        $rolloutUsage = & $rolloutAdapter @adapterArgs | ConvertFrom-Json
        $tokenDiscovery = [ordered]@{
            status = [string]$rolloutUsage.status
            source = [string]$rolloutUsage.source
            session_id = if ($rolloutUsage.session_id) { [string]$rolloutUsage.session_id } else { $null }
            rollout_file = if ($rolloutUsage.rollout_file) { [string]$rolloutUsage.rollout_file } else { $null }
            validation_status = if ($rolloutUsage.validation) { [string]$rolloutUsage.validation.status } else { $null }
            raw_session_content_retained = [bool]$rolloutUsage.privacy.raw_session_content_retained
        }
        if (@($rolloutUsage.records).Count -gt 0) { $tokenInput = $rolloutUsage }
    }
    catch {
        if (-not [string]::IsNullOrWhiteSpace($CodexRolloutPath)) { throw }
        $tokenDiscovery = [ordered]@{ status='discovery-failed'; source='codex-rollout-token-count-cumulative-delta'; session_id=$null; rollout_file=$null; validation_status=$null; raw_session_content_retained=$false; error=$_.Exception.Message }
    }
}
$tokenRecords = New-Object System.Collections.Generic.List[object]
$inputRecords = if ($null -eq $tokenInput) { @() } elseif ($tokenInput.records) { @($tokenInput.records) } elseif ($tokenInput.runs) { @($tokenInput.runs) } elseif ($tokenInput -is [System.Array]) { @($tokenInput) } else { @($tokenInput) }
foreach ($record in $inputRecords) {
    $providerValue = Get-FirstRecordValue $record @('provider', 'llm_provider')
    $modelValue = Get-FirstRecordValue $record @('model', 'llm_model')
    $provider = if ($providerValue) { [string]$providerValue } else { 'unknown-provider' }
    $model = if ($modelValue) { [string]$modelValue } else { $null }
    $inputTokens = ConvertTo-NullableInt64 $record.input_tokens
    $outputTokens = ConvertTo-NullableInt64 $record.output_tokens
    $cacheHitTokens = ConvertTo-NullableInt64 (Get-FirstRecordValue $record @('cache_hit_tokens', 'cached_input_tokens', 'cache_read_input_tokens'))
    if ($null -eq $cacheHitTokens -and $record.prompt_tokens_details) { $cacheHitTokens = ConvertTo-NullableInt64 (Get-FirstRecordValue $record.prompt_tokens_details @('cached_tokens')) }
    if ($null -eq $cacheHitTokens -and $record.input_token_details) { $cacheHitTokens = ConvertTo-NullableInt64 (Get-FirstRecordValue $record.input_token_details @('cached_tokens')) }
    $cacheMissTokens = ConvertTo-NullableInt64 (Get-FirstRecordValue $record @('cache_miss_tokens', 'uncached_input_tokens', 'input_tokens_without_cache'))
    $cacheWriteTokens = ConvertTo-NullableInt64 (Get-FirstRecordValue $record @('cache_write_tokens', 'cache_creation_input_tokens'))
    $reasoningTokens = ConvertTo-NullableInt64 $record.reasoning_tokens
    $totalTokens = ConvertTo-NullableInt64 $record.total_tokens
    $cacheBasis = 'not-measured'
    if ($null -ne $cacheHitTokens -and $null -ne $cacheMissTokens) { $cacheBasis = 'provider-reported' }
    elseif ($null -ne $cacheHitTokens -and $null -ne $inputTokens) {
        $cacheMissTokens = $inputTokens - $cacheHitTokens
        if ($cacheMissTokens -lt 0) { throw "Cache hit tokens cannot exceed input tokens for provider $provider." }
        $cacheBasis = 'derived-input-minus-cache-hit'
    }
    if ($null -eq $inputTokens -and $null -ne $cacheHitTokens -and $null -ne $cacheMissTokens) { $inputTokens = $cacheHitTokens + $cacheMissTokens; $cacheBasis = "$cacheBasis-plus-cache-components" }
    if ($null -eq $totalTokens -and $null -ne $inputTokens -and $null -ne $outputTokens) { $totalTokens = $inputTokens + $outputTokens }
    $cacheStatus = if ($null -ne $cacheHitTokens -and $null -ne $cacheMissTokens) { 'measured' } elseif ($null -ne $cacheHitTokens -or $null -ne $cacheMissTokens) { 'partial' } else { 'not-measured' }
    $cacheDenominator = if ($null -ne $cacheHitTokens -and $null -ne $cacheMissTokens) { $cacheHitTokens + $cacheMissTokens } else { $null }
    $cacheHitRate = if ($null -ne $cacheDenominator -and $cacheDenominator -gt 0) { [math]::Round(([double]$cacheHitTokens / [double]$cacheDenominator), 6) } else { $null }
    $tokenStatus = if ($null -ne $totalTokens) { 'measured' } elseif ($null -ne $inputTokens -or $null -ne $outputTokens) { 'partial' } else { 'not-measured' }
    [void]$tokenRecords.Add([ordered]@{ run_id=if($record.run_id){[string]$record.run_id}else{$RunId}; provider=$provider; model=$model; input_tokens=$inputTokens; cache_hit_tokens=$cacheHitTokens; cache_miss_tokens=$cacheMissTokens; cache_write_tokens=$cacheWriteTokens; cache_hit_rate=$cacheHitRate; cache_status=$cacheStatus; cache_breakdown_basis=$cacheBasis; output_tokens=$outputTokens; reasoning_tokens=$reasoningTokens; total_tokens=$totalTokens; status=$tokenStatus; source=if($record.source){[string]$record.source}else{'caller-supplied-provider-usage'}; pricing_status='not-configured'; monetary_cost=$null })
}
if ($tokenRecords.Count -eq 0) {
    foreach ($label in $modelLabels) {
        $parts = $label -split '/', 2
        [void]$tokenRecords.Add([ordered]@{ run_id=$RunId; provider=if($parts.Count -gt 0){$parts[0]}else{'unknown-provider'}; model=if($parts.Count -gt 1){$parts[1]}else{$null}; input_tokens=$null; cache_hit_tokens=$null; cache_miss_tokens=$null; cache_write_tokens=$null; cache_hit_rate=$null; cache_status='not-measured'; cache_breakdown_basis='not-measured'; output_tokens=$null; reasoning_tokens=$null; total_tokens=$null; status='not-measured'; source='agent-state-provider-model-history'; pricing_status='not-configured'; monetary_cost=$null })
    }
}
$measuredTokenRows = @($tokenRecords | Where-Object { $_.status -in @('measured','partial') })
$totalTokenSum = if (@($tokenRecords | Where-Object { $null -ne $_.total_tokens }).Count -gt 0) { [Int64](($tokenRecords | Where-Object { $null -ne $_.total_tokens } | ForEach-Object { $_.total_tokens } | Measure-Object -Sum).Sum) } else { $null }
$tokenRecordArray = $tokenRecords.ToArray()
$providerTotals = foreach ($providerName in @($tokenRecordArray | ForEach-Object { $_.provider } | Select-Object -Unique)) {
    $rows = @($tokenRecordArray | Where-Object { $_.provider -eq $providerName })
    $hit = Get-NullableSum $rows 'cache_hit_tokens'
    $miss = Get-NullableSum $rows 'cache_miss_tokens'
    $denominator = if ($null -ne $hit -and $null -ne $miss) { $hit + $miss } else { $null }
    $providerCacheStatus = if (@($rows | Where-Object { $_.cache_status -eq 'measured' }).Count -eq $rows.Count) { 'measured' } else { 'partial-or-not-measured' }
    [ordered]@{ provider=[string]$providerName; record_count=$rows.Count; input_tokens=(Get-NullableSum $rows 'input_tokens'); cache_hit_tokens=$hit; cache_miss_tokens=$miss; cache_write_tokens=(Get-NullableSum $rows 'cache_write_tokens'); cache_hit_rate=if($null -ne $denominator -and $denominator -gt 0){[math]::Round(([double]$hit/[double]$denominator),6)}else{$null}; output_tokens=(Get-NullableSum $rows 'output_tokens'); reasoning_tokens=(Get-NullableSum $rows 'reasoning_tokens'); total_tokens=(Get-NullableSum $rows 'total_tokens'); cache_status=$providerCacheStatus }
}

$taskWallSeconds = $null
$taskStatus = 'not-measured'
$taskSource = $null
if ($TaskStartedAt -ne [datetime]::MinValue) {
    $taskWallSeconds = [math]::Round(($completedAt - $TaskStartedAt.ToUniversalTime()).TotalSeconds, 3)
    $taskStatus = 'measured-current-run'
    $taskSource = 'caller-task-start'
} elseif ($taskTiming -and $taskTiming.task_started_at) {
    try {
        $taskStartFromRecord = ([datetime]$taskTiming.task_started_at).ToUniversalTime()
        $taskWallSeconds = [math]::Round(($completedAt - $taskStartFromRecord).TotalSeconds, 3)
        $taskStatus = if ($TaskTimingPath -and $TaskTimingPath -notmatch 'task-timing-last\.json$') { 'measured-from-task-timing-record' } else { 'latest-persisted-record-not-current-run' }
        $taskSource = if ($taskTiming.record_path) { [string]$taskTiming.record_path } else { $TaskTimingPath }
    } catch { }
} elseif ($taskTiming -and $null -ne $taskTiming.task_wall_clock_seconds) {
    $taskWallSeconds = [double]$taskTiming.task_wall_clock_seconds
    $taskStatus = 'latest-persisted-record-not-current-run'
    $taskSource = '.codex/project/task-timing-last.json'
}
$time = [ordered]@{ task_id=$TaskId; task_wall_clock_seconds=$taskWallSeconds; host_reported_worked_seconds=if($taskTiming -and $null -ne $taskTiming.host_reported_worked_seconds){[double]$taskTiming.host_reported_worked_seconds}else{$null}; task_status=$taskStatus; task_source=$taskSource; task_completed_at=$completedAt.ToString('o'); functional_unit_count=if($functionalTiming){[int]$functionalTiming.total_functional_units}else{0}; functional_unit_observed_count=if($functionalTiming){[int]$functionalTiming.observed_functional_units}else{0}; functional_unit_baseline_required_count=if($functionalTiming){[int]$functionalTiming.baseline_required_functional_units}else{0}; functional_unit_source=if($functionalTiming){'.codex/project/timing-analysis/functional-unit-timing-ledger.json'}else{$null} }

$storageScopes = New-Object System.Collections.Generic.List[object]
if (-not $SkipStorageSampling) {
    if ($IncludeRepositoryTotal) {
        [void]$storageScopes.Add((Get-StorageScope 'project-total-excluding-git' $root $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'durable-project-state' (Join-Path $root '.codex\project') $false $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'skills' (Join-Path $root 'skills') $false $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'agent-runtime' (Join-Path $root 'agent') $false $ExcludedStorageDirectories))
    } else {
        [void]$storageScopes.Add((Get-StorageScope 'durable-project-state' (Join-Path $root '.codex\project') $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'skills' (Join-Path $root 'skills') $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'agent-runtime' (Join-Path $root 'agent') $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'config' (Join-Path $root 'config') $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'scripts' (Join-Path $root 'scripts') $true $ExcludedStorageDirectories))
        [void]$storageScopes.Add((Get-StorageScope 'knowledge-vault' (Join-Path $root 'knowledge-vault') $true $ExcludedStorageDirectories))
    }
}
$aggregateStorageRows = @($storageScopes | Where-Object { $_.aggregate -and $_.status -eq 'observed' })
$aggregateStorage = if ($aggregateStorageRows.Count -gt 0) { [ordered]@{ bytes=[Int64](($aggregateStorageRows | ForEach-Object { $_.bytes } | Measure-Object -Sum).Sum); file_count=[Int64](($aggregateStorageRows | ForEach-Object { $_.file_count } | Measure-Object -Sum).Sum); labels=@($aggregateStorageRows | ForEach-Object { $_.label }) } } else { $null }
$memory = if ($SkipProcessSampling) { [ordered]@{ status='not-sampled'; source=$null; process_name_pattern=$MemoryProcessNamePattern; process_count=0; working_set_bytes=$null; private_memory_bytes=$null; peak_working_set_bytes=$null; processes=@(); note='Process sampling was explicitly skipped.' } } else { Get-ProcessMemorySnapshot $MemoryProcessNamePattern }

$recommendations = New-Object System.Collections.Generic.List[object]
if ($measuredTokenRows.Count -eq 0) { [void]$recommendations.Add([ordered]@{ priority='high'; resource='tokens'; finding='No token telemetry record was resolved for the current ledger run.'; action='Use guarded Codex rollout discovery or supply a redacted provider usage snapshot; keep numeric usage and provider/model labels only, never credentials or prompts.'; authority='local host telemetry or provider usage export'; auto_apply=$false }) }
$cacheMeasuredRows = @($tokenRecords | Where-Object { $_.cache_status -eq 'measured' })
if ($measuredTokenRows.Count -gt 0 -and $cacheMeasuredRows.Count -eq 0) { [void]$recommendations.Add([ordered]@{ priority='high'; resource='cache'; finding='Token usage exists but no provider record separates cache-hit and cache-miss input tokens.'; action='Require provider-native cache_hit_tokens and cache_miss_tokens, or an auditable input-minus-hit derivation, before cache optimization.'; authority='resource-economy owner with provider usage evidence'; auto_apply=$false }) }
if ($memory.status -eq 'observed-snapshot') { [void]$recommendations.Add([ordered]@{ priority='medium'; resource='memory'; finding='Memory is measured only as a point-in-time process snapshot.'; action='Add start/end sampling around equivalent owner operations before changing batching, concurrency, or model routing.'; authority='resource-economy owner with equivalent validation'; auto_apply=$false }) } else { [void]$recommendations.Add([ordered]@{ priority='medium'; resource='memory'; finding='Task peak memory and interval delta are not measured.'; action='Capture bounded start/end process snapshots for the next safe local benchmark.'; authority='resource-economy owner'; auto_apply=$false }) }
if ($functionalTiming -and [int]$functionalTiming.observed_functional_units -eq 0) { [void]$recommendations.Add([ordered]@{ priority='medium'; resource='time'; finding='Structural functional-unit timing is schema-covered but has no observed seconds.'; action='Measure only an equivalent, owner-approved operation before selecting a time optimization.'; authority='owner-gated observation'; auto_apply=$false }) }
if ($aggregateStorage -and [Int64]$aggregateStorage.bytes -gt 0) { [void]$recommendations.Add([ordered]@{ priority='low'; resource='storage'; finding='Repository storage is measured, but no retention baseline or growth delta is yet recorded.'; action='Keep a dated storage snapshot and review large generated/cache scopes before any quarantine or cleanup.'; authority='file-organization owner; deletion remains separately gated'; auto_apply=$false }) }

$stopwatch.Stop()
$runProvider = if ($LlmProvider) { $LlmProvider } else { $null }
$runModel = if ($LlmModel) { $LlmModel } else { $null }
$tokenStatus = if ($tokenRecords.Count -gt 0 -and @($tokenRecords | Where-Object { $_.status -ne 'measured' }).Count -eq 0) { 'measured' } elseif ($measuredTokenRows.Count -gt 0) { 'partial' } else { 'not-measured' }
$storageStatus = if ($storageScopes.Count -gt 0) { 'observed' } else { 'not-sampled' }
$aggregateBytes = if ($aggregateStorage) { [Int64]$aggregateStorage.bytes } else { $null }
$aggregateFileCount = if ($aggregateStorage) { [Int64]$aggregateStorage.file_count } else { $null }
$aggregateStorageLabels = if ($aggregateStorage) { @($aggregateStorage.labels) } else { @() }
$tokenRecordArray = $tokenRecords.ToArray()
$storageScopeArray = $storageScopes.ToArray()
$recommendationArray = $recommendations.ToArray()
$runInfo = [ordered]@{ run_id=$RunId; task_id=$TaskId; source=$Source; resource_llm_dimension='provider'; provider=$runProvider; model=$runModel }
$tokenInfo = [ordered]@{ status=$tokenStatus; total_tokens=$totalTokenSum; measurement=$tokenDiscovery; records=$tokenRecordArray; provider_totals=$providerTotals; pricing_status='not-configured'; note='Provider is the primary LLM dimension and model is retained per measured rollout context. Cache-hit and cache-miss input tokens are separate fields; Codex rollout measurements use cumulative counter deltas to remove duplicate events.' }
$storageInfo = [ordered]@{ status=$storageStatus; aggregate_bytes=$aggregateBytes; aggregate_file_count=$aggregateFileCount; aggregate_scope_labels=$aggregateStorageLabels; scopes=$storageScopeArray; note=if($IncludeRepositoryTotal){'Aggregate is the full project excluding configured directories; diagnostic scopes are not added.'}else{'Aggregate is the sum of disjoint resource domains; use -IncludeRepositoryTotal for a full project scan.'} }
$controllerInfo = [ordered]@{ ledger_generation_wall_clock_seconds=[math]::Round($stopwatch.Elapsed.TotalSeconds,3); source='local-controller-stopwatch'; task_wall_clock_status='not-measured; caller-task-start-required' }
$safetyInfo = [ordered]@{ credentials_read=$false; network_requests_sent=$false; installs_started=$false; destructive_actions=$false; publication_attempted=$false; auto_optimization_applied=$false }
$limitations = @('Current persisted task timing may describe an earlier task unless a caller supplies current task timing.',$(if($tokenStatus -eq 'not-measured'){'Token counts remain null only when neither guarded Codex rollout telemetry nor an explicit usage record can be resolved.'}else{'Token counts are measured from a local telemetry snapshot; monetary pricing remains null until a pricing policy is configured.'}),'Process memory is a snapshot, not a task peak, unless start/end observations are captured.','Optimization recommendations are advisory and do not authorize model switching, cleanup, deletion, installation, publication, or production actions.')
$ledger = [ordered]@{ schema_version=1; result='resource-ledger-generated'; generated_at=[DateTime]::UtcNow.ToString('o'); run=$runInfo; time=$time; tokens=$tokenInfo; memory=$memory; storage=$storageInfo; optimization_recommendations=$recommendationArray; controller=$controllerInfo; safety=$safetyInfo; limitations=$limitations }

if ($Apply -and $PSCmdlet.ShouldProcess($OutputPath, 'write comprehensive resource ledger')) {
    $parent = Split-Path -Parent $OutputPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    $ledger['output'] = (Get-RelativePath $root $OutputPath)
    $ledger['markdown_output'] = (Get-RelativePath $root $MarkdownPath)
    [IO.File]::WriteAllText($OutputPath, (($ledger | ConvertTo-Json -Depth 16) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $markdown = @('# Comprehensive Resource Ledger','',"Generated: $($ledger.generated_at)",'','## Current coverage','',"- Time: functional units $($ledger.time.functional_unit_count); observed $($ledger.time.functional_unit_observed_count); baseline-required $($ledger.time.functional_unit_baseline_required_count).","- Tokens: provider dimension; status $($ledger.tokens.status); provider records $(@($ledger.tokens.provider_totals).Count); total tokens $($ledger.tokens.total_tokens).","- Cache: provider totals retain cache-hit and cache-miss input tokens as separate fields.","- Memory: $($ledger.memory.status); process count $($ledger.memory.process_count); working set bytes $($ledger.memory.working_set_bytes).","- Storage: $($ledger.storage.status); aggregate bytes $($ledger.storage.aggregate_bytes); aggregate files $($ledger.storage.aggregate_file_count).",'','## Optimization candidates','',@($ledger.optimization_recommendations | ForEach-Object { "- [$($_.priority)] $($_.resource): $($_.finding) Action: $($_.action)" }),'','## Safety','','- This snapshot performs no network, credential, installation, deletion, publication, or production action.','- Recommendations remain owner-gated and non-automatic.') -join [Environment]::NewLine
    [IO.File]::WriteAllText($MarkdownPath, $markdown + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
}
$ledger | ConvertTo-Json -Depth 16
