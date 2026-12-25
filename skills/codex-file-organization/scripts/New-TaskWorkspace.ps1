[CmdletBinding()]
param(
    [string]$TaskId = '',
    [string]$Slug = 'task',
    [string]$Owner = '',
    [string]$ProjectRoot = (Get-Location).Path,
    [ValidateSet('tmp', 'retained')]
    [string]$Retention = 'tmp',
    [switch]$StartTiming,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\')

if (-not $TaskId) {
    $now = [DateTime]::UtcNow
    $stamp = $now.ToString('yyyyMMddTHHmmssZ')
    $safeSlug = (($Slug -replace '[^A-Za-z0-9._-]', '-') -replace '^-+|-+$', '')
    if ([string]::IsNullOrWhiteSpace($safeSlug)) { $safeSlug = 'task' }
    $TaskId = "$stamp-$safeSlug"
}
else {
    $TaskId = (($TaskId -replace '[^A-Za-z0-9._-]', '-') -replace '^-+|-+$', '')
}
if ([string]::IsNullOrWhiteSpace($TaskId)) { throw 'TaskId is empty after sanitization.' }

if ($Retention -eq 'retained') {
    $workspaceBase = Join-Path $root 'artifacts\tasks'
}
else {
    $workspaceBase = Join-Path $root '.runtime\tmp'
}
$workspace = Join-Path $workspaceBase $TaskId

if ((Test-Path -LiteralPath $workspace -PathType Container) -and -not $Force) {
    throw "Task workspace already exists: $workspace (pass -Force only to reuse without deleting content)"
}

$subdirs = @('00-inbox', '10-active', '20-reference', '30-output', '40-archive')
[IO.Directory]::CreateDirectory($workspace) | Out-Null
foreach ($d in $subdirs) {
    [IO.Directory]::CreateDirectory((Join-Path $workspace $d)) | Out-Null
}

$manifest = [ordered]@{
    schema_version = 1
    task_id = $TaskId
    created_at_utc = [DateTime]::UtcNow.ToString('o')
    owner = $Owner
    retention = $Retention
    allowed_subdirs = $subdirs
    lifecycle_contract = 'docs/file-storage-and-naming-standard.md sections 4 and 6'
}
$manifestPath = Join-Path $workspace 'manifest.json'
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))

$timingPath = ''
if ($StartTiming) {
    $timingScript = Join-Path $PSScriptRoot '..\..\..\skills\codex-self-evolution\subskills\resource-economy\Start-TaskTiming.ps1'
    $timing = & $timingScript -ProjectRoot $root -TaskId $TaskId -Force | ConvertFrom-Json
    $timingPath = [string]$timing.path
}

[pscustomobject]@{
    status = 'created'
    task_id = $TaskId
    workspace = $workspace
    manifest = $manifestPath
    timing_record = $timingPath
} | ConvertTo-Json -Depth 4