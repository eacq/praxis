[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'

$policyPath = Join-Path $RepositoryRoot 'config\agent-codebase-memory-policy.json'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw "Codebase Memory policy is missing: $policyPath" }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json

$channel = $policy.temporary_transformation_channel
if ($null -eq $channel) { throw 'temporary_transformation_channel is missing from policy.' }
if ($channel.id -ne 'gea-memory-reconstruction-channel') { throw "Temporary channel id mismatch: $($channel.id)" }
if ($channel.status -ne 'authorized-temporary') { throw "Temporary channel status mismatch: $($channel.status)" }

$labName = [string]$channel.project
$project = @($policy.project_registry.projects | Where-Object { $_.name -eq $labName })
if ($project.Count -ne 1) { throw "Temporary channel project not uniquely registered: $labName" }
$labRoot = [string]$project[0].repo_path
if (-not (Test-Path -LiteralPath $labRoot -PathType Container)) { throw "Lab root missing: $labRoot" }

$labLog = Join-Path $labRoot 'transformation-log'
if (-not (Test-Path -LiteralPath $labLog -PathType Container)) { throw "Lab transformation-log missing: $labLog" }

$statePath = 'F:\experience-agent\config\temporary-channel-state.json'
if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { throw "Temporary channel state missing: $statePath" }
$state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace([string]$state.expires_at)) { throw 'Temporary channel state has no expires_at.' }
if ([datetime]$state.expires_at -lt [DateTime]::UtcNow) { throw "Temporary channel expired: $($state.expires_at)" }

foreach ($root in @('F:\experience-agent', 'F:\codex\agent\40-runtime')) {
    $candidate = Join-Path $root 'transformation-log'
    if (Test-Path -LiteralPath $candidate -PathType Container) { throw "transformation-log found outside Lab: $candidate" }
}

Write-Host "Temporary Transformation Channel policy test passed ($labRoot)."
