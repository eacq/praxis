[CmdletBinding(PositionalBinding = $false)]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$registryPath = Join-Path $root 'config\global-experience-agent-registry.json'
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$entrypoint = [IO.Path]::GetFullPath([string]$registry.root_agent.entrypoint)
if (-not (Test-Path -LiteralPath $entrypoint -PathType Leaf)) { throw "Registered entrypoint is missing: $entrypoint" }

$tokens = $null
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile($entrypoint, [ref]$tokens, [ref]$parseErrors)
if (@($parseErrors).Count -gt 0) { throw "Registered entrypoint has parse errors: $(@($parseErrors).Message -join '; ')" }
$parameterNames = @($ast.ParamBlock.Parameters.Name.VariablePath.UserPath)
foreach ($required in @('AllowedMemoryIds', 'AllowedToolCapabilityIds', 'ExperienceServiceBaseUrl', 'ExperienceServiceTimeoutSeconds')) {
    if ($required -notin $parameterNames) { throw "Registered entrypoint lacks required service parameter: $required" }
}

$source = Get-Content -LiteralPath $entrypoint -Raw -Encoding UTF8
$leaseIndex = $source.IndexOf("-Path '/mcp-lease'", [StringComparison]::Ordinal)
$queryIndex = $source.IndexOf("-Path '/query'", [StringComparison]::Ordinal)
$forgetIndex = $source.IndexOf("-Path '/forget'", [StringComparison]::Ordinal)
if ($leaseIndex -lt 0 -or $queryIndex -le $leaseIndex -or $forgetIndex -le $queryIndex) { throw 'Service flow is not lease -> query -> forget.' }
foreach ($requiredFragment in @('subject_scope = $leaseScope.subject_scope', 'purpose = $leaseScope.purpose', 'lease_id = $experienceLease.lease_id', 'allowed_memory_ids = @($AllowedMemoryIds)', 'allowed_tool_capability_ids = @($AllowedToolCapabilityIds)')) {
    if (-not $source.Contains($requiredFragment)) { throw "Scope-bound service flow is missing: $requiredFragment" }
}
if ($source.Contains("lease_id = 'task-flow-auto'")) { throw 'Forget still uses the synthetic task-flow lease.' }

$offlineResult = & $entrypoint -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -Goal 'offline service entry fixture' -CallerId 'offline-fixture' -HostId 'offline-fixture' -AllowedMemoryIds 'fixture-memory' -AllowedToolCapabilityIds 'fixture-tool' -ForgetTargetIds 'fixture-memory' -ExperienceServiceBaseUrl 'http://127.0.0.1:1' -ExperienceServiceTimeoutSeconds 1 | ConvertFrom-Json
if ($offlineResult.model -ne 'global-experience-agent' -or $offlineResult.status -notin @('preview', 'passed')) { throw 'Experience Service offline state blocked the Codex runtime path.' }

[pscustomobject][ordered]@{
    status = 'passed'
    model = 'global-experience-agent-service-entry-test'
    registry_entrypoint = $entrypoint
    lease_query_forget_order = 'passed'
    explicit_allowlists = 'passed'
    offline_nonblocking = 'passed'
} | ConvertTo-Json -Depth 5
