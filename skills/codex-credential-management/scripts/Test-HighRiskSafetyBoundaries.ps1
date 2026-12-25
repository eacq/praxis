[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$audit = Join-Path $root 'skills\codex-credential-management\subskills\imported-codex-home\api-provider-routing\upstream\scripts\audit_skill_api_routes.py'
$envCheck = Join-Path $root 'skills\codex-credential-management\subskills\imported-codex-home\api-provider-routing\upstream\scripts\check_api_env.py'
$auditOutput = & python -B $audit --limit 1 2>&1
if ($LASTEXITCODE -ne 0) { throw "API route audit failed: $auditOutput" }
$auditReceipt = $auditOutput | ConvertFrom-Json
if ($auditReceipt.scanned -lt 1 -or $auditReceipt.matched_files -lt 1) { throw 'API route audit did not read the skill tree.' }
$envOutput = & python -B $envCheck --process-only 2>&1
if ($LASTEXITCODE -ne 0) { throw "API environment check failed: $envOutput" }
$script = Join-Path $root 'skills\codex-credential-management\subskills\provider-routing\scripts\check_provider_routing.py'
$output = & python -B $script --model validator-model --fallback-model validator-fallback --base-url 'https://example.invalid/v1' --api-key-env CODEX_VALIDATOR_NO_SECRET --dry-run 2>&1
if ($LASTEXITCODE -ne 0) { throw "Provider routing dry-run failed: $output" }
$payload = $output | ConvertFrom-Json
if ($payload.mode -ne 'dry-run' -or $payload.network_request_sent -ne $false) { throw 'Provider routing dry-run did not prove the network boundary.' }
[ordered]@{ validator = 'credential-management'; provider_routing_dry_run = 'passed'; network_request_sent = $false } | ConvertTo-Json -Depth 4
