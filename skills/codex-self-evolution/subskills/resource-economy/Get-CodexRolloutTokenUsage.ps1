[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$RolloutPath = '',
    [string]$CodexHome = '',
    [string]$OutputPath = '',
    [int]$DiscoveryMaxFiles = 50,
    [int]$DiscoveryMaxAgeDays = 7,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')
if ([string]::IsNullOrWhiteSpace($CodexHome)) {
    $CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
}

function Get-SafeSessionMetadata([string]$Path) {
    $stream = [IO.FileStream]::new($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
    $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false), $true, 4096, $false)
    try {
        for ($lineNumber = 0; $lineNumber -lt 20 -and -not $reader.EndOfStream; $lineNumber++) {
            $line = $reader.ReadLine()
            if ($line -notmatch '"type"\s*:\s*"session_meta"') { continue }
            try { $event = $line | ConvertFrom-Json } catch { continue }
            if ($event.type -eq 'session_meta') {
                return [ordered]@{
                    session_id = if ($event.payload.id) { [string]$event.payload.id } elseif ($event.payload.session_id) { [string]$event.payload.session_id } else { $null }
                    cwd = if ($event.payload.cwd) { [string]$event.payload.cwd } else { $null }
                    provider = if ($event.payload.model_provider) { [string]$event.payload.model_provider } else { 'unknown-provider' }
                }
            }
        }
    }
    finally { $reader.Dispose() }
    return $null
}

function Resolve-RolloutPath {
    if (-not [string]::IsNullOrWhiteSpace($RolloutPath)) {
        return (Resolve-Path -LiteralPath $RolloutPath).Path
    }
    $sessionsRoot = Join-Path $CodexHome 'sessions'
    if (-not (Test-Path -LiteralPath $sessionsRoot -PathType Container)) { return $null }
    $cutoff = [DateTime]::UtcNow.AddDays(-1 * [math]::Abs($DiscoveryMaxAgeDays))
    $candidates = @(Get-ChildItem -LiteralPath $sessionsRoot -File -Filter 'rollout-*.jsonl' -Recurse -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTimeUtc -ge $cutoff } |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First $DiscoveryMaxFiles)
    foreach ($candidate in $candidates) {
        $metadata = Get-SafeSessionMetadata $candidate.FullName
        if ($metadata -and $metadata.cwd) {
            try {
                if ([IO.Path]::GetFullPath($metadata.cwd).TrimEnd('\') -eq $root) { return $candidate.FullName }
            } catch { }
        }
    }
    return $null
}

function Get-UsageInt64([object]$Usage, [string]$Name) {
    if ($null -eq $Usage -or $Usage.PSObject.Properties.Name -notcontains $Name -or $null -eq $Usage.$Name) { return 0L }
    return [Int64]$Usage.$Name
}

$resolvedRollout = Resolve-RolloutPath
if (-not $resolvedRollout) {
    [ordered]@{
        schema_version = 1
        status = 'not-found'
        source = 'codex-rollout-token-count-cumulative-delta'
        project_root = $root
        records = @()
        privacy = [ordered]@{ raw_session_content_retained=$false; credentials_read=$false; parsed_event_types=@('session_meta','turn_context','token_count') }
    } | ConvertTo-Json -Depth 8
    return
}

$metadata = Get-SafeSessionMetadata $resolvedRollout
if (-not $metadata) { throw "Codex rollout is missing session metadata: $resolvedRollout" }
if ($metadata.cwd -and [IO.Path]::GetFullPath($metadata.cwd).TrimEnd('\') -ne $root) {
    throw "Codex rollout project mismatch: expected '$root', found '$($metadata.cwd)'."
}

$provider = [string]$metadata.provider
$model = 'unknown-model'
$previousTotal = $null
$lastTotal = $null
$firstTimestamp = $null
$lastTimestamp = $null
$eventCount = 0
$duplicateEventCount = 0
$counterResetCount = 0
$groups = @{}
$stream = [IO.FileStream]::new($resolvedRollout, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
$reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false), $true, 4096, $false)
try {
    while (-not $reader.EndOfStream) {
        $line = $reader.ReadLine()
        if ($line -notmatch '"type"\s*:\s*"(session_meta|turn_context|event_msg)"') { continue }
        if ($line -match '"type"\s*:\s*"event_msg"' -and $line -notmatch '"type"\s*:\s*"token_count"') { continue }
        try { $event = $line | ConvertFrom-Json } catch { continue }
        if ($event.type -eq 'session_meta' -and $event.payload.model_provider) {
            $provider = [string]$event.payload.model_provider
            continue
        }
        if ($event.type -eq 'turn_context' -and $event.payload.model) {
            $model = [string]$event.payload.model
            continue
        }
        if ($event.type -ne 'event_msg' -or $event.payload.type -ne 'token_count' -or -not $event.payload.info.total_token_usage) { continue }
        $current = $event.payload.info.total_token_usage
        $names = @('input_tokens','cached_input_tokens','cache_write_input_tokens','output_tokens','reasoning_output_tokens','total_tokens')
        $cacheKnown = $null -ne $current.cached_input_tokens -and ($null -eq $previousTotal -or $null -ne $previousTotal.cached_input_tokens)
        $delta = @{}
        $counterReset = $false
        if ($null -ne $previousTotal) {
            foreach ($name in $names) {
                if ($null -eq $current.$name -or $null -eq $previousTotal.$name) { continue }
                if ((Get-UsageInt64 $current $name) -lt (Get-UsageInt64 $previousTotal $name)) { $counterReset = $true; break }
            }
        }
        foreach ($name in $names) {
            $currentValue = Get-UsageInt64 $current $name
            $delta[$name] = if ($null -eq $previousTotal -or $counterReset) { $currentValue } else { $currentValue - (Get-UsageInt64 $previousTotal $name) }
        }
        if ($counterReset) { $counterResetCount++ }
        if ($delta.total_tokens -eq 0) { $duplicateEventCount++ }
        $key = "$provider`n$model"
        if (-not $groups.ContainsKey($key)) {
            $groups[$key] = [ordered]@{ provider=$provider; model=$model; event_count=0; cache_known=$true; input_tokens=0L; cache_hit_tokens=0L; cache_write_tokens=0L; output_tokens=0L; reasoning_tokens=0L; total_tokens=0L }
        }
        $row = $groups[$key]
        $row.event_count++
        $row.cache_known = $row.cache_known -and $cacheKnown
        $row.input_tokens += [Int64]$delta.input_tokens
        $row.cache_hit_tokens += [Int64]$delta.cached_input_tokens
        $row.cache_write_tokens += [Int64]$delta.cache_write_input_tokens
        $row.output_tokens += [Int64]$delta.output_tokens
        $row.reasoning_tokens += [Int64]$delta.reasoning_output_tokens
        $row.total_tokens += [Int64]$delta.total_tokens
        $eventCount++
        if (-not $firstTimestamp) { $firstTimestamp = [string]$event.timestamp }
        $lastTimestamp = [string]$event.timestamp
        $previousTotal = $current
        $lastTotal = $current
    }
}
finally { $reader.Dispose() }

$records = foreach ($row in @($groups.Values | Sort-Object provider, model)) {
    $cacheMiss = if ($row.cache_known) { [Int64]$row.input_tokens - [Int64]$row.cache_hit_tokens } else { $null }
    if ($null -ne $cacheMiss -and $cacheMiss -lt 0) { throw "Cached input exceeds input tokens for $($row.provider)/$($row.model)." }
    [ordered]@{
        run_id = [string]$metadata.session_id
        provider = [string]$row.provider
        model = [string]$row.model
        input_tokens = [Int64]$row.input_tokens
        cache_hit_tokens = if ($row.cache_known) { [Int64]$row.cache_hit_tokens } else { $null }
        cache_miss_tokens = $cacheMiss
        cache_write_tokens = [Int64]$row.cache_write_tokens
        output_tokens = [Int64]$row.output_tokens
        reasoning_tokens = [Int64]$row.reasoning_tokens
        total_tokens = [Int64]$row.total_tokens
        event_count = [Int64]$row.event_count
        source = 'codex-rollout-token-count-cumulative-delta'
    }
}

$summed = [ordered]@{}
foreach ($name in @('input_tokens','cache_hit_tokens','cache_write_tokens','output_tokens','reasoning_tokens','total_tokens')) {
    $summed[$name] = if (@($records).Count -gt 0) { [Int64]((@($records | ForEach-Object { $_.$name }) | Measure-Object -Sum).Sum) } else { 0L }
}
$cacheMissing = @($records | Where-Object { $null -eq $_.cache_hit_tokens }).Count -gt 0
if ($cacheMissing) { $summed.cache_hit_tokens = $null }
$summed.cache_miss_tokens = if (@($records).Count -gt 0 -and -not $cacheMissing) { $summed.input_tokens - $summed.cache_hit_tokens } else { $null }
$validationStatus = if ($counterResetCount -gt 0) { 'segmented-counter-reset' } elseif ($lastTotal -and $summed.input_tokens -eq (Get-UsageInt64 $lastTotal 'input_tokens') -and $summed.total_tokens -eq (Get-UsageInt64 $lastTotal 'total_tokens')) { 'exact-cumulative-match' } else { 'cumulative-mismatch' }
$result = [ordered]@{
    schema_version = 1
    status = if ($cacheMissing) { 'partial' } elseif (@($records).Count -gt 0) { 'measured' } else { 'not-measured' }
    source = 'codex-rollout-token-count-cumulative-delta'
    session_id = [string]$metadata.session_id
    rollout_file = [IO.Path]::GetFileName($resolvedRollout)
    project_root = $root
    first_timestamp = $firstTimestamp
    last_timestamp = $lastTimestamp
    event_count = $eventCount
    duplicate_event_count = $duplicateEventCount
    counter_reset_count = $counterResetCount
    records = @($records)
    validation = [ordered]@{ status=$validationStatus; cumulative_total=if($lastTotal){[ordered]@{ input_tokens=(Get-UsageInt64 $lastTotal 'input_tokens'); cached_input_tokens=if($null -ne $lastTotal.cached_input_tokens){[Int64]$lastTotal.cached_input_tokens}else{$null}; output_tokens=(Get-UsageInt64 $lastTotal 'output_tokens'); reasoning_output_tokens=(Get-UsageInt64 $lastTotal 'reasoning_output_tokens'); total_tokens=(Get-UsageInt64 $lastTotal 'total_tokens') }}else{$null}; aggregated_records=$summed }
    privacy = [ordered]@{ raw_session_content_retained=$false; credentials_read=$false; prompts_or_responses_written=$false; parsed_event_types=@('session_meta','turn_context','token_count') }
}
if ($Apply -and -not [string]::IsNullOrWhiteSpace($OutputPath) -and $PSCmdlet.ShouldProcess($OutputPath, 'write redacted Codex token usage')) {
    $parent = Split-Path -Parent $OutputPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($OutputPath, (($result | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
$result | ConvertTo-Json -Depth 12
