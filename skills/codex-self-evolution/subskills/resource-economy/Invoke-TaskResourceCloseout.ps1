[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory)][string]$TaskId,
    [string]$TaskTimingPath = '',
    [datetime]$TaskStartedAt = [datetime]::MinValue,
    [datetime]$TaskCompletedAt = [datetime]::MinValue,
    [string]$OutputRoot = '',
    [string]$AgentStatePath = '',
    [string]$RolloutPath = '',
    [switch]$Isolated,
    [switch]$SkipTokenUsage,
    [switch]$SkipCodexRolloutDiscovery,
    [switch]$SkipStorageSampling,
    [switch]$SkipProcessSampling,
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')
if ($TaskId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,100}$') { throw 'TaskId contains unsupported characters.' }
if (-not $OutputRoot) { $OutputRoot = Join-Path $root '.codex\project\resource-management' }
$outputFull = [IO.Path]::GetFullPath($OutputRoot)
$rootFull = [IO.Path]::GetFullPath($root)
if (-not ($outputFull -eq $rootFull -or $outputFull.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase))) { throw 'OutputRoot must be inside ProjectRoot.' }
if ($TaskTimingPath) {
    $timingFull = [IO.Path]::GetFullPath($TaskTimingPath)
    if (-not $timingFull.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'TaskTimingPath must be inside ProjectRoot.' }
}
if ($TaskCompletedAt -eq [datetime]::MinValue) { $TaskCompletedAt = [DateTime]::UtcNow }
$safeId = ($TaskId -replace '[^A-Za-z0-9._-]', '-')
$taskStartedAtArg = if ($TaskStartedAt -ne [datetime]::MinValue) { $TaskStartedAt.ToUniversalTime() } else { $null }
$taskCompletedAtArg = $TaskCompletedAt.ToUniversalTime()
$taskDir = Join-Path $OutputRoot 'tasks'
$ledgerPath = Join-Path $taskDir ($safeId + '.json')
$ledgerMarkdownPath = Join-Path $taskDir ($safeId + '.md')
$hintPath = Join-Path $taskDir ($safeId + '-usage-hint.json')
$hintMarkdownPath = Join-Path $taskDir ($safeId + '-usage-hint.md')
$latestLedgerPath = Join-Path $OutputRoot 'comprehensive-resource-ledger.json'
$latestLedgerMarkdownPath = Join-Path $OutputRoot 'comprehensive-resource-ledger.md'
$latestHintPath = Join-Path $OutputRoot 'resource-usage-hint.json'
$latestHintMarkdownPath = Join-Path $OutputRoot 'resource-usage-hint.md'

function Write-Utf8NoBom([string]$Path, [string]$Value) {
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [IO.File]::WriteAllText($Path, $Value, [Text.UTF8Encoding]::new($false))
}

if (-not $Apply) {
    [ordered]@{ status='preview'; task_id=$TaskId; ledger_path=$ledgerPath; hint_path=$hintPath; apply_required=$true } | ConvertTo-Json -Depth 8
    return
}

$ledgerScript = Join-Path $PSScriptRoot 'Invoke-ComprehensiveResourceLedger.ps1'
$hintScript = Join-Path $PSScriptRoot 'Get-TaskResourceUsageHint.ps1'
$ledgerArgs = @{ ProjectRoot=$root; OutputPath=$ledgerPath; MarkdownPath=$ledgerMarkdownPath; TaskId=$TaskId; TaskTimingPath=$TaskTimingPath; TaskCompletedAt=$taskCompletedAtArg; AgentStatePath=$AgentStatePath; Apply=$true }
if ($taskStartedAtArg) { $ledgerArgs['TaskStartedAt'] = $taskStartedAtArg }
$ledgerArgs['SkipCodexRolloutDiscovery'] = $true
if ($Isolated) { $ledgerArgs['SkipSharedTimingLedger'] = $true }
if ($RolloutPath -and -not $SkipTokenUsage -and -not $SkipCodexRolloutDiscovery) {
    $ledgerArgs['CodexRolloutPath'] = $RolloutPath
}
if ($SkipStorageSampling) { $ledgerArgs['SkipStorageSampling'] = $true }
if ($SkipProcessSampling) { $ledgerArgs['SkipProcessSampling'] = $true }
$ledger = (& $ledgerScript @ledgerArgs | ConvertFrom-Json)

$hintArgs = @{ ProjectRoot=$root; TaskId=$TaskId; SessionStatePath=$AgentStatePath; SkipTimingDiscovery=$true; TaskTimingPath=$TaskTimingPath; TaskCompletedAt=$taskCompletedAtArg; OutputPath=$hintPath; Apply=$true }
if ($taskStartedAtArg) { $hintArgs['TaskStartedAt'] = $taskStartedAtArg }
if ($ledgerArgs['CodexRolloutPath']) { $hintArgs['RolloutPath'] = $RolloutPath }
else { $hintArgs['SkipTokenUsage'] = $true }
$hint = (& $hintScript @hintArgs | ConvertFrom-Json)
$markdownArgs = @{ ProjectRoot=$root; TaskId=$TaskId; SessionStatePath=$AgentStatePath; SkipTimingDiscovery=$true; TaskTimingPath=$TaskTimingPath; TaskCompletedAt=$taskCompletedAtArg; Markdown=$true }
if ($taskStartedAtArg) { $markdownArgs['TaskStartedAt'] = $taskStartedAtArg }
if ($ledgerArgs['CodexRolloutPath']) { $markdownArgs['RolloutPath'] = $RolloutPath }
else { $markdownArgs['SkipTokenUsage'] = $true }
$markdown = (& $hintScript @markdownArgs | Out-String).Trim()
$markdown += [Environment]::NewLine + ("- Memory: {0}; working set bytes {1}; private memory bytes {2}." -f $ledger.memory.status, $ledger.memory.working_set_bytes, $ledger.memory.private_memory_bytes)
$markdown += [Environment]::NewLine + ("- Storage: {0}; aggregate bytes {1}; aggregate files {2}." -f $ledger.storage.status, $ledger.storage.aggregate_bytes, $ledger.storage.aggregate_file_count)
Write-Utf8NoBom -Path $hintMarkdownPath -Value ($markdown + [Environment]::NewLine)

Copy-Item -LiteralPath $ledgerPath -Destination $latestLedgerPath -Force
Copy-Item -LiteralPath $ledgerMarkdownPath -Destination $latestLedgerMarkdownPath -Force
Copy-Item -LiteralPath $hintPath -Destination $latestHintPath -Force
Copy-Item -LiteralPath $hintMarkdownPath -Destination $latestHintMarkdownPath -Force

$measurement = [ordered]@{
    time = [ordered]@{ status=if($hint.comprehensive_time.status -eq 'measured'){'measured'}else{'not-measured'}; source=$hint.comprehensive_time.total_time_source; seconds=$hint.comprehensive_time.total_time_seconds }
    tokens = [ordered]@{ status=if($hint.tokens.status -in @('measured','partial')){[string]$hint.tokens.status}else{'not-measured'}; source=$hint.tokens.source; total_tokens=$hint.tokens.totals }
    memory = [ordered]@{ status=if($ledger.memory.status -eq 'observed-snapshot'){'measured'}else{'not-measured'}; scope=[string]$ledger.memory.status; working_set_bytes=$ledger.memory.working_set_bytes; private_memory_bytes=$ledger.memory.private_memory_bytes }
    storage = [ordered]@{ status=if($ledger.storage.status -eq 'observed'){'measured'}else{'not-measured'}; scope=[string]$ledger.storage.status; aggregate_bytes=$ledger.storage.aggregate_bytes; aggregate_file_count=$ledger.storage.aggregate_file_count }
}
[ordered]@{
    schema_version = 1
    status = 'persisted'
    task_id = $TaskId
    task_timing_path = $TaskTimingPath
    ledger_path = $ledgerPath
    latest_ledger_path = $latestLedgerPath
    hint_path = $hintPath
    latest_hint_path = $latestHintPath
    measurement = $measurement
    resource_usage_markdown = $markdown
    privacy = [ordered]@{ credentials_read=$false; network_requests_sent=$false; raw_session_content_retained=$false; prompts_or_responses_written=$false; inferred_tokens_from_text_or_time=$false }
    auto_optimization_applied = [bool]$ledger.safety.auto_optimization_applied
} | ConvertTo-Json -Depth 16
