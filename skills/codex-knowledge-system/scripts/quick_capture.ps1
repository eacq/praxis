[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Title,
    [Parameter(Mandatory)]
    [string]$Content,
    [string]$Vault = $(Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path 'knowledge-vault'),
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$inbox = Join-Path $Vault '01-Inbox'
$stamp = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,12)
$safeTitle = ($Title -replace '[<>:"/\\|?*]', '-').Trim()
if (-not $safeTitle) { $safeTitle = 'untitled' }
if ($safeTitle.Length -gt 120) { $safeTitle = $safeTitle.Substring(0,120).TrimEnd([char[]](0xd800..0xdbff)) }
$path = Join-Path $inbox "$stamp-$safeTitle.md"
$body = @"
---
id: inbox-$stamp
type: inbox
status: candidate
source: quick-capture
verified: false
---

# $Title

$Content

## Processing

- Owning module:
- Related workflow:
- Evidence:
- Promote, merge, or discard:
"@
$plan = [ordered]@{
  mode = if ($Apply) { 'apply' } else { 'preview' }
  title = $Title
  path = $path
  file_written = [bool]$Apply
}
if (-not $Apply) {
  $plan | ConvertTo-Json -Depth 4
  exit 0
}
New-Item -ItemType Directory -Force -Path $inbox | Out-Null
$stream = [IO.File]::Open($path,'CreateNew','Write','None')
try {
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes($body + [Environment]::NewLine)
    $stream.Write($bytes,0,$bytes.Length)
} finally { $stream.Dispose() }
Write-Output $path
