[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$SessionId = '',
    [string]$TaskPlanStorePath = '',
    [string]$DecisionRequestsPath = '',
    [switch]$SkipCodexProbe,
    [switch]$NoOpen,
    [switch]$OpenFallbackBrowser
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
if (-not (Test-Path -LiteralPath $projector -PathType Leaf)) { throw 'Agent Collaboration Workspace projector is missing.' }

$projectorArgs = @{
    RepositoryRoot = $root
    SkipCodexProbe = $SkipCodexProbe
}
if (-not [string]::IsNullOrWhiteSpace($SessionId)) { $projectorArgs.SessionId = $SessionId }
if (-not [string]::IsNullOrWhiteSpace($TaskPlanStorePath)) { $projectorArgs.TaskPlanStorePath = $TaskPlanStorePath }
if (-not [string]::IsNullOrWhiteSpace($DecisionRequestsPath)) { $projectorArgs.DecisionRequestsPath = $DecisionRequestsPath }
$workspace = & $projector @projectorArgs | ConvertFrom-Json
$htmlPath = Join-Path $root ([string]$workspace.outputs.html -replace '/', '\')
$jsonPath = Join-Path $root ([string]$workspace.outputs.json -replace '/', '\')
if (-not (Test-Path -LiteralPath $htmlPath -PathType Leaf)) { throw 'Agent Collaboration Workspace HTML was not generated.' }

$opened = $false
if ($OpenFallbackBrowser -and -not $NoOpen) {
    Start-Process -FilePath $htmlPath
    $opened = $true
}

[pscustomobject][ordered]@{
    status = 'ready'
    model = 'agent-collaboration-workspace-launch'
    session_id = $workspace.session_id
    workspace_status = $workspace.status
    html_path = $htmlPath
    json_path = $jsonPath
    file_url = ([Uri]$htmlPath).AbsoluteUri
    opened_in_default_browser = $opened
    primary_codex_entry = 'global-host-app'
    primary_codex_route = '/mcp-app/agent_collaboration_workspace/open_agent_collaboration_workspace'
    primary_surface = 'codex-central-content'
    external_browser_mode = 'explicit-fallback-only'
    browser_fallback_requires_explicit_opt_in = $true
    codex_restart_required_for_new_host_entry = $false
    mutation_endpoints = $false
} | ConvertTo-Json -Depth 5
