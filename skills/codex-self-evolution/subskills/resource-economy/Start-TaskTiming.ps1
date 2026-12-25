[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$TaskId = 'current',
    [string]$TimingDir = '',
    [datetime]$TaskStartedAt = [datetime]::MinValue,
    [string]$CurrentPointerPath = '',
    [switch]$Force,
    [switch]$NoWrite
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')
if (-not $TimingDir) { $TimingDir = Join-Path $root '.codex\project\runtime-evidence\task-timing' }
if (-not $CurrentPointerPath) { $CurrentPointerPath = Join-Path $TimingDir 'current.json' }
$rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\', '/')
foreach ($candidatePath in @($TimingDir, $CurrentPointerPath)) {
    $candidateFull = [IO.Path]::GetFullPath($candidatePath).TrimEnd('\', '/')
    if (-not $candidateFull.StartsWith($rootFull + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Timing paths must be inside ProjectRoot.' }
}
if ($TaskId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,100}$') { throw 'TaskId contains unsupported characters.' }
$safeId = $TaskId
$path = Join-Path $TimingDir ($safeId + '.json')
if ([IO.Path]::GetFullPath($path) -eq [IO.Path]::GetFullPath($CurrentPointerPath)) {
    if ($safeId -ne 'current') { throw 'The task record and pointer must be distinct.' }
    $path = Join-Path $TimingDir '_current.json'
}
$now = if ($TaskStartedAt -ne [datetime]::MinValue) { $TaskStartedAt.ToUniversalTime() } else { [DateTime]::UtcNow }
$payload = [ordered]@{
    schema_version = 1
    task_id = $safeId
    task_started_at = $now.ToString('o')
    source = 'controller-task-start'
    record_path = $path
    note = 'Recorded at task acceptance; consumed by Get-TaskResourceUsageHint.ps1 as the real task wall-clock start.'
}
if ((Test-Path -LiteralPath $path -PathType Leaf) -and -not $Force) {
    $existing = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($existing.task_id -ne $TaskId -or -not $existing.task_started_at) { throw 'The saved task timing record does not match this task.' }
    [pscustomobject]@{
        status = 'already-started'
        task_id = $safeId
        task_started_at = [string]$existing.task_started_at
        path = $path
        current_pointer_path = $CurrentPointerPath
    } | ConvertTo-Json -Depth 4
    return
}
if ($NoWrite) {
    [pscustomobject]@{
        status = 'ready'
        task_id = $safeId
        would_write_path = $path
        task_started_at = $now.ToString('o')
        current_pointer_path = $CurrentPointerPath
    } | ConvertTo-Json -Depth 4
    return
}
New-Item -ItemType Directory -Path $TimingDir -Force | Out-Null
[IO.Directory]::CreateDirectory((Split-Path -Parent $CurrentPointerPath)) | Out-Null
[IO.File]::WriteAllText($path, (($payload | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($CurrentPointerPath, (($payload | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
[pscustomobject]@{
    status = 'started'
    task_id = $safeId
    task_started_at = $now.ToString('o')
    path = $path
    current_pointer_path = $CurrentPointerPath
} | ConvertTo-Json -Depth 4
