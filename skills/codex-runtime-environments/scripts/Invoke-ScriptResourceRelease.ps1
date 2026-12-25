[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$Apply,
    [string]$TmpRoot,
    [ValidateRange(0, 2147483647)][int]$TmpRetentionHours = 24,
    [string]$WorkspaceRoot,
    [int]$WorkspaceRetentionDays = 30,
    [switch]$SkipProcesses,
    [string]$ProcessName = 'node_repl',
    [string]$ScopePattern = 'OpenAI\Codex\runtimes\cua_node',
    [object[]]$ProcessTable
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
if (-not $TmpRoot) { $TmpRoot = Join-Path $root '.runtime\tmp' }
if (-not $WorkspaceRoot) { $WorkspaceRoot = Join-Path $root '.runtime\work' }
$tmpFull = [IO.Path]::GetFullPath($TmpRoot)
$workFull = [IO.Path]::GetFullPath($WorkspaceRoot)

# Validate the deletion scope before any side effect, including process release.
function Assert-DisposableScope([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    $boundary = [IO.Path]::GetFullPath((Join-Path $root '.runtime\tmp')).TrimEnd('\')
    $work = $workFull.TrimEnd('\')
    if (($full -ne $boundary -and -not $full.StartsWith($boundary + '\', [StringComparison]::OrdinalIgnoreCase)) -or
        $full -eq $work -or $full.StartsWith($work + '\', [StringComparison]::OrdinalIgnoreCase) -or
        $work.StartsWith($full + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Cleanup is confined to the disposable runtime tmp tree and must exclude workspaces.'
    }
    for ($cursor = $full; $cursor -and $cursor -ne $root.TrimEnd('\'); $cursor = [IO.Path]::GetDirectoryName($cursor)) {
        if ((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Cleanup through a link or junction is not allowed.'
        }
    }
}

function Test-ExpiredTree($Item, [datetime]$Cutoff) {
    # Never descend through links. Directory timestamps can predate the latest child edit.
    if (($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $Item.LastWriteTimeUtc -ge $Cutoff) {
        return $false
    }
    if (-not $Item.PSIsContainer) { return $true }
    $pending = [System.Collections.Generic.Stack[string]]::new()
    $pending.Push($Item.FullName)
    while ($pending.Count) {
        foreach ($child in Get-ChildItem -LiteralPath ($pending.Pop()) -Force) {
            if (($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $child.LastWriteTimeUtc -ge $Cutoff) {
                return $false
            }
            if ($child.PSIsContainer) { $pending.Push($child.FullName) }
        }
    }
    return $true
}

if ($Apply) { Assert-DisposableScope $tmpFull }

$releaseScript = Join-Path $root 'skills\codex-runtime-environments\scripts\Release-UsedTaskProcesses.ps1'
$processResult = $null
if (-not $SkipProcesses -and (Test-Path -LiteralPath $releaseScript -PathType Leaf)) {
    $releaseArgs = @{
        RepositoryRoot = $root
        ProcessName = $ProcessName
        ScopePattern = $ScopePattern
    }
    if ($PSBoundParameters.ContainsKey('ProcessTable')) { $releaseArgs.ProcessTable = $ProcessTable }
    if ($Apply) { $releaseArgs.Apply = $true }
    $processResult = & $releaseScript @releaseArgs | ConvertFrom-Json
}

$now = [DateTime]::UtcNow
$tmpCutoff = $now.AddHours(-[double]$TmpRetentionHours)
$workCutoff = $now.AddDays(-[double]$WorkspaceRetentionDays)
$tmpCandidates = @()
$tmpCleaned = @()
$tmpBytes = 0
if (Test-Path -LiteralPath $tmpFull -PathType Container) {
    foreach ($item in Get-ChildItem -LiteralPath $tmpFull -Force) {
        if (Test-ExpiredTree $item $tmpCutoff) {
            $tmpBytes += [long]$item.Length
            $tmpCandidates += [pscustomobject]@{ name = $item.Name; kind = if ($item.PSIsContainer) { 'directory' } else { 'file' }; last_write = $item.LastWriteTime.ToString('o'); bytes = $item.Length }
            if ($Apply) {
                Assert-DisposableScope $item.FullName
                $current = Get-Item -LiteralPath $item.FullName -Force
                if (-not (Test-ExpiredTree $current $tmpCutoff) -or $current.PSIsContainer -ne $item.PSIsContainer) { continue }
                if ($item.PSIsContainer) {
                    Assert-DisposableScope $item.FullName
                    Remove-Item -LiteralPath $item.FullName -Recurse -Force
                }
                else { Remove-Item -LiteralPath $item.FullName -Force }
                $tmpCleaned += $item.Name
            }
        }
    }
}

$workspaceCandidates = @()
if (Test-Path -LiteralPath $workFull -PathType Container) {
    foreach ($dir in Get-ChildItem -LiteralPath $workFull -Directory -Force) {
        if ($dir.LastWriteTime.ToUniversalTime() -lt $workCutoff) {
            $workspaceCandidates += [pscustomobject]@{ name = $dir.Name; last_write = $dir.LastWriteTime.ToString('o') }
        }
    }
}

[pscustomobject]@{
    schema_version = 1
    result = if ($Apply) { 'released' } else { 'dry-run' }
    repository_root = $root
    tmp_root = $tmpFull
    tmp_retention_hours = $TmpRetentionHours
    workspace_root = $workFull
    workspace_retention_days = $WorkspaceRetentionDays
    processes = $processResult
    tmp_candidate_count = @($tmpCandidates).Count
    tmp_candidates = $tmpCandidates
    tmp_cleaned = $tmpCleaned
    workspace_stale_candidate_count = @($workspaceCandidates).Count
    workspace_stale_candidates = $workspaceCandidates
    estimated_bytes = $tmpBytes
    estimated_mb = [math]::Round($tmpBytes / 1MB, 2)
    note = 'Workspace candidates are advisory only and are never deleted automatically; processes and disposable tmp files are released only with -Apply.'
} | ConvertTo-Json -Depth 8
