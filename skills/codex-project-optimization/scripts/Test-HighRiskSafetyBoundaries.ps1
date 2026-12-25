[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$output = & python (Join-Path $root 'skills\codex-project-optimization\scripts\initialize_project.py') --project-root $root --dry-run 2>&1
if ($LASTEXITCODE -ne 0) { throw "Project initialization dry-run failed: $output" }
$payload = $output | ConvertFrom-Json
if ($payload.mode -ne 'dry-run' -or $payload.files_written -ne $false) { throw 'Project initialization dry-run did not prove a no-write boundary.' }
[ordered]@{ validator = 'project-optimization'; initialize_project_dry_run = 'passed'; files_written = $false } | ConvertTo-Json -Depth 4
