[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$output = & (Join-Path $root 'skills\codex-tool-installation\scripts\install_software.ps1') -PackageId 'Validator.NoInstall' -ProductName 'Validator Preview' 2>&1
if ($LASTEXITCODE -ne 0) { throw "Software installation plan failed: $output" }
$payload = $output | ConvertFrom-Json
if ($payload.execute -ne $false) { throw 'Software installation plan unexpectedly requested execution.' }
[ordered]@{ validator = 'tool-installation'; execute = $false; installer_started = $false; plan_only = 'passed' } | ConvertTo-Json -Depth 4
