[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$DemoHost = '127.0.0.1',
    [int]$Port = 4173,
    [int]$WaitSeconds = 20,
    [switch]$Open
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }

if ($Port -lt 1 -or $Port -gt 65535) { throw "Port must be between 1 and 65535: $Port" }
if ($WaitSeconds -lt 1 -or $WaitSeconds -gt 120) { throw "WaitSeconds must be between 1 and 120: $WaitSeconds" }

$shellRoot = Join-Path $root 'agent\10-interfaces\codex-multica-shell'
$packageJson = Join-Path $shellRoot 'package.json'
if (-not (Test-Path -LiteralPath $packageJson -PathType Leaf)) { throw 'The Agent Collaboration shell package is missing.' }

$runtimeRoot = Join-Path $root '.codex\project\agent-collaboration-workspace\runtime'
New-Item -ItemType Directory -Path $runtimeRoot -Force | Out-Null
$stdoutPath = Join-Path $runtimeRoot ("demo-vite-{0}.out.log" -f $Port)
$stderrPath = Join-Path $runtimeRoot ("demo-vite-{0}.err.log" -f $Port)
$url = "http://{0}:{1}/" -f $DemoHost, $Port

function Get-Listener {
    Get-NetTCPConnection -State Listen -LocalAddress $DemoHost -LocalPort $Port -ErrorAction SilentlyContinue |
        Select-Object -First 1
}

function Test-DemoHealth {
    try {
        $response = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 5
        return [pscustomobject]@{
            reachable = $true
            status_code = [int]$response.StatusCode
            content_type = [string]$response.Headers['Content-Type']
            title_present = ([string]$response.Content -match '<title>')
        }
    } catch {
        return [pscustomobject]@{
            reachable = $false
            status_code = $null
            content_type = $null
            title_present = $false
            error = $_.Exception.Message
        }
    }
}

$listener = Get-Listener
$started = $false
$processId = $null
if ($listener) {
    $processId = [int]$listener.OwningProcess
} else {
    $npm = (Get-Command npm.cmd -ErrorAction Stop).Source
    $process = Start-Process -WindowStyle Hidden -FilePath $npm -ArgumentList @(
        'run', 'dev:ui', '--', '--host', $DemoHost, '--port', [string]$Port, '--strictPort'
    ) -WorkingDirectory $shellRoot -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath -PassThru
    $processId = [int]$process.Id
    $started = $true
}

$deadline = [DateTime]::UtcNow.AddSeconds($WaitSeconds)
do {
    $listener = Get-Listener
    $health = Test-DemoHealth
    if ($listener -and $health.reachable) { break }
    Start-Sleep -Milliseconds 250
} while ([DateTime]::UtcNow -lt $deadline)

$listener = Get-Listener
$health = Test-DemoHealth
if ($listener) { $processId = [int]$listener.OwningProcess }
if (-not $health.reachable) {
    $stderrTail = if (Test-Path -LiteralPath $stderrPath) { (Get-Content -LiteralPath $stderrPath -Tail 20 -ErrorAction SilentlyContinue) -join "`n" } else { '' }
    throw "Demo did not become reachable at $url. pid=$processId stderr=$stderrTail"
}

if ($Open) { Start-Process $url | Out-Null }

[pscustomobject][ordered]@{
    status = 'ready'
    model = 'agent-collaboration-demo-launch'
    url = $url
    host = $DemoHost
    port = $Port
    pid = $processId
    started = $started
    reused_existing_listener = (-not $started)
    health = $health
    entrypoint = 'npm run dev:ui -- --host 127.0.0.1 --port 4173 --strictPort'
    mcp_transport = 'server.mjs uses stdio and remains separate from this HTTP demo'
    logs = [ordered]@{ stdout = $stdoutPath; stderr = $stderrPath }
    opened_in_default_browser = [bool]$Open
} | ConvertTo-Json -Depth 6
