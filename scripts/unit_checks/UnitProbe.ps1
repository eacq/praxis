# Run individual subjects in distinct disposable directories. No real account or registry writes.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$script:repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$script:scratch = (Get-Location).Path
$temporaryRoot = & (Join-Path $script:repo 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $script:repo -Kind tmp -IgnoreConfiguredRoot
if ([IO.Path]::GetDirectoryName($script:scratch) -ne $temporaryRoot -or
    [IO.Path]::GetFileName($script:scratch) -notlike 'unit-*' -or
    $env:USERPROFILE -ne $script:scratch) { throw 'Use native_checks.py.' }
$script:rows = [Collections.Generic.List[object]]::new()

function Get-ProbeHash([string]$File) {
    return (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Set-ProbeFile([string]$File, [string]$Text) {
    $full = [IO.Path]::GetFullPath($File)
    if (-not $full.StartsWith(($script:scratch + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Fixture outside test directory'
    }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($full))
    [IO.File]::WriteAllText($full, $Text, [Text.UTF8Encoding]::new($false))
    return $full
}

function Assert-Probe($Value, [string]$Label) {
    if (-not $Value) { throw "Check failed: $Label" }
    [void]$script:checks.Add($Label)
}

function Assert-ProbeError([scriptblock]$Action, [string]$Pattern, [string]$Label) {
    try { $null = & $Action }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        Assert-Probe $true $Label
        return
    }
    throw "Expected rejection: $Label"
}

function Get-ProbeAst([string]$File) {
    $tokens = $null
    $errors = $null
    $tree = [Management.Automation.Language.Parser]::ParseFile($File,[ref]$tokens,[ref]$errors)
    if ($errors.Count) { throw $errors[0].Message }
    return $tree
}

function Get-ProbeFunctions([string]$File, [string[]]$Names) {
    $tree = Get-ProbeAst $File
    $selected = @($tree.EndBlock.Statements | Where-Object {
        $_ -is [Management.Automation.Language.FunctionDefinitionAst] -and $_.Name -in $Names
    })
    if ($selected.Count -ne $Names.Count) { throw 'Function selection mismatch' }
    return [scriptblock]::Create(($selected.Extent.Text -join [Environment]::NewLine))
}

function Test-Unit([string]$Target,[string]$Name,[string]$Summary,[string]$Scope,[scriptblock]$Action) {
    $file = (Resolve-Path -LiteralPath (Join-Path $script:repo $Target)).Path
    if (-not $file.StartsWith($script:repo + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw $Target }
    $temp = Join-Path $script:scratch $Name
    if ($Name -notmatch '^[a-z0-9-]+$' -or (Test-Path -LiteralPath $temp)) { throw $Name }
    [void][IO.Directory]::CreateDirectory($temp)
    $script:checks = [Collections.Generic.List[string]]::new()
    $record = [ordered]@{target=$Target; sha256=(Get-ProbeHash $file); case=$Name; scope=$Scope; summary=$Summary}
    $timer = [Diagnostics.Stopwatch]::StartNew()
    Push-Location -LiteralPath $temp
    try {
        $null = & $Action $file $temp
        if (@($script:checks | Sort-Object -Unique).Count -lt 2) { throw 'Expected two distinct assertions' }
        if ((Get-ProbeHash $file) -ne $record.sha256) { throw 'Source changed' }
        $record.status = 'passed'
    } catch {
        $record.status = 'failed'
        $record.trace = $_.Exception.Message + ' / ' + $_.ScriptStackTrace
    } finally {
        Pop-Location
        $record.elapsed = $timer.Elapsed.TotalSeconds
        $record.checks = @($script:checks.ToArray())
        $script:rows.Add($record)
    }
}

function Complete-Probes([string]$Driver) {
    $name = [IO.Path]::GetFileNameWithoutExtension($Driver).Substring(5)
    [ordered]@{suite=$name;validator=(Get-ProbeHash $Driver);shell=$PSVersionTable.PSVersion.ToString();rows=@($script:rows.ToArray())} | ConvertTo-Json -Depth 9 -Compress
    if (@($script:rows | Where-Object { $_.status -ne 'passed' }).Count) { exit 1 }
}
