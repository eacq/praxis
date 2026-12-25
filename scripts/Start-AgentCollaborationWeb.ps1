[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidateRange(1024, 65535)]
    [int]$Port = 9765,
    [switch]$NoOpen,
    [switch]$ValidateOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

$shellDir = Join-Path $root 'agent\10-interfaces\codex-multica-shell'
$servicePath = Join-Path $shellDir 'web-service.mjs'
$uiHtml = Join-Path $shellDir 'ui\dist\index.html'
$stateDir = Join-Path $root '.codex\project\agent-collaboration-workspace'
$tokenPath = Join-Path $stateDir 'web-bridge-token.txt'

if (-not (Test-Path -LiteralPath $servicePath -PathType Leaf)) { throw 'Agent Collaboration web service is missing: agent/10-interfaces/codex-multica-shell/web-service.mjs' }
if (-not (Test-Path -LiteralPath $uiHtml -PathType Leaf)) { throw "Agent Collaboration workspace UI is not built. Run: npm run build:ui in $shellDir" }

New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
$token = $null
if (Test-Path -LiteralPath $tokenPath -PathType Leaf) {
    $existing = (Get-Content -LiteralPath $tokenPath -Raw -Encoding ascii).Trim()
    if ($existing -match '^[a-f0-9]{64}$') { $token = $existing.ToLowerInvariant() }
}
if (-not $token) {
    $token = ([guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')).ToLowerInvariant()
    Set-Content -LiteralPath $tokenPath -Value $token -Encoding ascii -NoNewline
}

$healthUrl = "http://127.0.0.1:$Port/health"
$bootstrapUrl = "http://127.0.0.1:$Port/?token=$token"

function Test-WebServiceHealthy {
    try {
        $health = Invoke-RestMethod -Uri $healthUrl -Method Get -TimeoutSec 3 -ErrorAction Stop
        return $health.status -eq 'ready'
    } catch {
        return $false
    }
}

$alreadyRunning = Test-WebServiceHealthy
if (-not $alreadyRunning) {
    $env:GEA_WEB_PORT = [string]$Port
    $env:GEA_WEB_TOKEN = $token
    $env:GEA_WEB_ROOT = $root
    $env:GEA_WEB_WORKSPACE = Join-Path $stateDir 'latest.json'
    $env:GEA_WEB_PROJECTOR = Join-Path $root 'scripts\Open-AgentCollaborationWorkspace.ps1'
    $env:GEA_WEB_ACTION = Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1'
    $env:GEA_WEB_UI = $uiHtml
    $env:GEA_WEB_IDLE_EXIT_MS = '0'
    $node = (Get-Command node -ErrorAction Stop).Source
    $process = Start-Process -FilePath $node -ArgumentList @($servicePath) -WorkingDirectory $shellDir -WindowStyle Hidden -PassThru

    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt += 1) {
        Start-Sleep -Milliseconds 500
        if ($process.HasExited) { throw "Agent Collaboration web service exited during startup with code $($process.ExitCode)." }
        if (Test-WebServiceHealthy) { $ready = $true; break }
    }
    if (-not $ready) { throw 'Agent Collaboration web service did not become healthy within 15 seconds.' }
} else {
    $process = $null
}

if ($ValidateOnly) {
    [pscustomobject][ordered]@{
        status = 'validated'
        model = 'agent-collaboration-web-launch'
        port = $Port
        localhost_only = $true
        ui_built = $true
        service_path = $servicePath
        running = $alreadyRunning
    } | ConvertTo-Json -Depth 5
    return
}

$opened = $false
if (-not $NoOpen) {
    Start-Process -FilePath $bootstrapUrl
    $opened = $true
}

[pscustomobject][ordered]@{
    status = 'ready'
    model = 'agent-collaboration-web-launch'
    url = $bootstrapUrl
    port = $Port
    localhost_only = $true
    session_token_persisted = $tokenPath
    opened_in_default_browser = $opened
    pid = $(if ($process) { [int]$process.Id } else { $null })
    projection_read_only = $true
    mutation_endpoints = $true
    action_endpoint = '/api/actions'
    workspace_endpoint = '/api/workspace'
    source_of_truth = 'global-experience-agent'
} | ConvertTo-Json -Depth 5
