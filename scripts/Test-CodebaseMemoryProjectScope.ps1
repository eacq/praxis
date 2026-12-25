[CmdletBinding(DefaultParameterSetName='Scope')]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [Parameter(ParameterSetName='Scope')][string]$ProjectListJson,
    [Parameter(ParameterSetName='Scope')][string]$SelectedProject,
    [Parameter(ParameterSetName='Scope')][ValidateSet('Inspect','Refresh','Runtime')][string]$Purpose = 'Inspect',
    [Parameter(ParameterSetName='Artifacts',Mandatory)][switch]$ArtifactState,
    [Parameter(ParameterSetName='Artifacts')][ValidateNotNullOrEmpty()][string]$ExpectedState
)

$ErrorActionPreference = 'Stop'

$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
# Read-only before/after receipt. This mode neither selects a project nor launches a service.
if ($PSCmdlet.ParameterSetName -eq 'Artifacts') {
    $store = Join-Path $root '.codebase-memory'
    $items = [ordered]@{}
    if (Test-Path -LiteralPath $store) {
        $directory = Get-Item -LiteralPath $store -Force
        if (-not $directory.PSIsContainer -or ($directory.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Graph artifact directory must be a local directory.'
        }
        foreach ($item in (Get-ChildItem -LiteralPath $store -Force | Sort-Object Name)) {
            if ($item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Inspect unexpected nested graph storage separately.'
            }
            $items[$item.Name] = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        }
    }
    $state = [ordered]@{root=$root; files=$items} | ConvertTo-Json -Compress
    if ($PSBoundParameters.ContainsKey('ExpectedState') -and $state -cne $ExpectedState) {
        throw 'Graph artifacts changed. Retain both versions and verify ownership before any restoration.'
    }
    return $state
}
$globalAgentPath = Join-Path $root 'config\global-AGENTS.md'
$preflightPath = Join-Path $root 'skills\codex-self-evolution\subskills\mcp-startup-preflight\SKILL.md'
foreach ($path in @($globalAgentPath, $preflightPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Codebase Memory startup authority is missing: $path" }
}
$startupAuthority = (Get-Content -LiteralPath $globalAgentPath -Raw -Encoding UTF8) + (Get-Content -LiteralPath $preflightPath -Raw -Encoding UTF8)
if ($startupAuthority -notmatch 'callable capability registry' -or $startupAuthority -notmatch 'index_repository') {
    throw 'Codebase Memory startup policy must check deferred capability discovery before skipping indexing.'
}
$policyPath = Join-Path $root 'config\agent-codebase-memory-policy.json'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw "Codebase Memory policy is missing: $policyPath" }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$bindingReader = Join-Path $PSScriptRoot 'Get-CodebaseMemoryProjectBinding.ps1'
$registeredByName = & $bindingReader -Policy $policy -Inventory
$required = @($policy.project_registry.required_project_names)
$active = $registeredByName[[string]$policy.project_registry.current_agent_project]
$historical = $registeredByName[[string]$policy.optimized_agent_runtime_project.reference_project]
$registry = Get-Content -LiteralPath (Join-Path $root 'config/global-experience-agent-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$entrypoint = ([string]$registry.root_agent.entrypoint).Replace('\','/')
if ($active.lifecycle -ne 'durable' -or $active.role -ne 'current-experience-agent-architecture-and-scripts' -or
    $active.root_normalized -ine "$($policy.canonical_project.root_normalized)/agent" -or
    $entrypoint -cne 'agent/40-runtime/Invoke-GlobalExperienceAgent.ps1' -or
    -not (Test-Path -LiteralPath (Join-Path $root $entrypoint) -PathType Leaf)) { throw 'Current Agent registry and graph root disagree.' }
if ($historical.lifecycle -ne 'archived-reference' -or $historical.activation -ne 'reference-only' -or
    $historical.automatic_refresh -isnot [bool] -or $historical.automatic_refresh -or
    $policy.optimized_agent_runtime_project.promotion_status -ne 'archived' -or
    $registeredByName.ContainsKey([string]$policy.optimized_agent_runtime_project.project)) { throw 'The retired Agent graph must remain historical.' }
if ($Purpose -ne 'Inspect' -and -not $SelectedProject) { throw 'Specify a selected project for this purpose.' }
if ($SelectedProject) {
    $null = & $bindingReader -Policy $policy -Name $SelectedProject -Purpose $Purpose
}

if (-not [string]::IsNullOrWhiteSpace($ProjectListJson)) {
    $projects = @((ConvertFrom-Json -InputObject $ProjectListJson).projects)
} else {
    $configPath = Join-Path $HOME '.codex\config.toml'
    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        Write-Host 'Codebase Memory project-scope test skipped: Codex config.toml is unavailable.'
        if ($SelectedProject) { throw 'Cannot verify the selected project without an inventory.' }
        return
    }

    $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8
    $commandMatch = [regex]::Match($config, '(?ms)\[mcp_servers\.codebase-memory-mcp\].*?command\s*=\s*''(?<command>[^'']+)''')
    if (-not $commandMatch.Success) {
        Write-Host 'Codebase Memory project-scope test skipped: MCP server is not configured.'
        if ($SelectedProject) { throw 'Cannot verify the selected project without an inventory.' }
        return
    }

    $cacheMatch = [regex]::Match($config, '(?ms)\[mcp_servers\.codebase-memory-mcp\.env\].*?CBM_CACHE_DIR\s*=\s*''(?<cache>[^'']+)''')
    $exe = $commandMatch.Groups['command'].Value
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
        Write-Host "Codebase Memory project-scope test skipped: executable missing: $exe"
        if ($SelectedProject) { throw 'Cannot verify the selected project without an inventory.' }
        return
    }

    $previousCache = $env:CBM_CACHE_DIR
    $previousErrorAction = $ErrorActionPreference
    try {
        if ($cacheMatch.Success) { $env:CBM_CACHE_DIR = $cacheMatch.Groups['cache'].Value }
        $ErrorActionPreference = 'Continue'
        $raw = & $exe cli list_projects 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
        $env:CBM_CACHE_DIR = $previousCache
    }
    if ($exitCode -ne 0) {
        throw "Codebase Memory list_projects failed: $($raw -join "`n")"
    }

    $jsonLine = @($raw | Where-Object { $_ -match '^\s*\{' } | Select-Object -Last 1)
    if (-not $jsonLine) { throw "Codebase Memory list_projects returned no JSON: $($raw -join "`n")" }
    $projects = @(($jsonLine | ConvertFrom-Json).projects)
}
$unregistered = @($projects | Where-Object { -not $registeredByName.ContainsKey([string]$_.name) })
if ($unregistered.Count -gt 0) {
    $unknown = foreach ($item in $unregistered) {
        $path = ([string]$item.root_path).Replace('\','/').TrimEnd('/')
        $sameRoot = $registeredByName.Values | Where-Object { $_.root_normalized.TrimEnd('/') -ieq $path }
        if ($sameRoot) { "$($item.name) (same root as $($sameRoot.name))" } else { [string]$item.name }
    }
    throw "Global Codebase Memory cache contains unregistered projects: $($unknown -join ', ')"
}
if (@($projects | Group-Object name | Where-Object Count -gt 1).Count) { throw 'Duplicate active project name.' }
foreach ($requiredName in $required) {
    if (-not ($projects | Where-Object { $_.name -eq $requiredName })) {
        throw "Required Codebase Memory project is missing: $requiredName"
    }
}
foreach ($project in $projects) {
    $registration = $registeredByName[[string]$project.name]
    if ($project.name -isnot [string] -or $project.name -cne $registration.name) {
        throw "Noncanonical Codebase Memory project name: $($project.name)"
    }
    $rootPath = ([string]$project.root_path).Replace('\','/').TrimEnd('/')
    if ($rootPath -ine ([string]$registration.root_normalized).TrimEnd('/')) {
        throw "Codebase Memory root mismatch for $($project.name): expected $($registration.root_normalized), got $($project.root_path)."
    }
    if ($project.git.root_exists -isnot [bool] -or -not $project.git.root_exists) {
        throw "Codebase Memory project root does not exist: $($project.name) -> $($project.root_path)"
    }
}

if ($SelectedProject -and $Purpose -ne 'Refresh' -and $projects.name -notcontains $SelectedProject) {
    throw 'Selected project is absent from the inventory.'
}
# This validates a possible selection. It never launches, refreshes, or grants access.
Write-Host "Codebase Memory managed-project scope test passed ($($projects.Count) active, $($registeredByName.Count) registered)."
