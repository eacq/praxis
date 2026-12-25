[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidatePattern('^[A-Za-z0-9_.-]+$')][string]$ProcessName = 'node_repl',
    [ValidateNotNullOrEmpty()][string]$ScopePattern = 'OpenAI\Codex\runtimes\cua_node',
    [ValidateRange(0, 2147483647)][int]$MinAgeSeconds = 600,
    [switch]$Apply,
    [object[]]$ProcessTable
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

# Even an empty or null fixture is a simulation. Never query or terminate live PIDs for it.
$simulated = $PSBoundParameters.ContainsKey('ProcessTable')
if ([string]::IsNullOrWhiteSpace($ScopePattern)) { throw 'A literal task scope is required.' }
$ProcessName = $ProcessName -replace '\.exe$', ''
if (-not $ProcessName) { throw 'A process name is required.' }

$protectedPatterns = @(
    'codex.exe',
    'codebase-memory-mcp',
    'YouTuCore',
    'Adobe',
    'mcp/server.mjs',
    'mcp\server.mjs',
    'proxy'
)

function Get-ProcessRecords {
    param([string]$NameFilter)
    if ($simulated) {
        return @($ProcessTable | Where-Object { [string]$_.Name -in @($NameFilter, "$NameFilter.exe") })
    }
    $records = @()
    Get-CimInstance Win32_Process -Filter "Name='$NameFilter.exe'" -ErrorAction Stop | ForEach-Object {
        $records += [pscustomobject]@{
            ProcessId = $_.ProcessId
            Name = $_.Name
            CommandLine = [string]$_.CommandLine
            CreationDate = $_.CreationDate
        }
    }
    return $records
}

function Test-Protected([string]$Name, [string]$CommandLine) {
    foreach ($token in $protectedPatterns) {
        if ($Name -like "*$token*" -or $CommandLine -like "*$token*") { return $true }
    }
    return $false
}

$now = [DateTime]::UtcNow
$eligible = @()
foreach ($record in Get-ProcessRecords -NameFilter $ProcessName) {
    $commandLine = [string]$record.CommandLine
    if ($commandLine.IndexOf($ScopePattern, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
    if (Test-Protected -Name ([string]$record.Name) -CommandLine $commandLine) { continue }
    if (-not $record.CreationDate -or [long]$record.ProcessId -le 0 -or $record.ProcessId -eq $PID) { continue }
    $start = [datetime]$record.CreationDate
    $ageSeconds = ($now - $start.ToUniversalTime()).TotalSeconds
    if ($ageSeconds -lt $MinAgeSeconds) { continue }
    $eligible += $record
}

$planned = @()
$terminated = @()
foreach ($record in $eligible) {
    $row = [pscustomobject]@{
        process_id = $record.ProcessId
        name = $record.Name
        command_line = '[omitted]'
        dry_run = $simulated -or -not $Apply
    }
    $planned += $row
    if (-not $Apply -or $simulated) { continue }

    # Bind the process object to the creation time observed through CIM. CIM has microsecond precision.
    $live = Get-Process -Id $record.ProcessId -ErrorAction Stop
    $created = ([datetime]$record.CreationDate).ToUniversalTime()
    if ($live.ProcessName -ne $ProcessName -or [Math]::Abs(($live.StartTime.ToUniversalTime() - $created).Ticks) -ge 10) {
        throw "Process identity changed for PID $($record.ProcessId). Repeat the preview."
    }
    Stop-Process -InputObject $live -Force -ErrorAction Stop
    $terminated += $row
}

[pscustomobject]@{
    schema_version = 1
    result = if (-not $Apply) { 'dry-run' } elseif ($simulated) { 'simulated' } else { 'released' }
    simulated = $simulated
    repository_root = $root
    process_name = $ProcessName
    scope_pattern = $ScopePattern
    min_age_seconds = $MinAgeSeconds
    protected_patterns = $protectedPatterns
    eligible_count = @($eligible).Count
    planned = @($planned)
    # Keep the original preview field for existing consumers. Applied simulations never report a real stop.
    terminated = if ($Apply) { ,@($terminated) } else { ,@($planned) }
} | ConvertTo-Json -Depth 6
