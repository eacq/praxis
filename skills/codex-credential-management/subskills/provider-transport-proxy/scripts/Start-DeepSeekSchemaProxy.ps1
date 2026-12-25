[CmdletBinding()]
param(
    [string]$Python = 'python',
    [ValidateRange(1,65535)][int]$Port = 17888
)
$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$proxy = Join-Path $scriptDir 'deepseek_schema_proxy.py'
if (-not (Test-Path -LiteralPath $proxy -PathType Leaf)) { throw "Proxy script missing: $proxy" }
$listener = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue
if ($listener) {
    $owners = @($listener.OwningProcess | Sort-Object -Unique)
    if ($owners.Count -ne 1) { throw "Port $Port is occupied by multiple processes." }
    $processId = [int]$owners[0]
    $record = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId=$processId" -ErrorAction SilentlyContinue
    $proxyPathPattern = '(?i)(?:^|\s)"?' + [regex]::Escape($proxy) + '"?(?:\s|$)'
    if (-not $record -or [string]$record.CommandLine -notmatch $proxyPathPattern) {
        throw "Port $Port is occupied by a different or unverified process."
    }
    $proc = Get-Process -Id $processId -ErrorAction SilentlyContinue
    [pscustomobject]@{
        status = 'already-running'
        port = $Port
        pid = $processId
        process = $proc.ProcessName
        proxy = $proxy
    } | ConvertTo-Json -Depth 4
    return
}
$p = Start-Process -FilePath $Python -ArgumentList @(('"'+$proxy+'"'), '--port', "$Port") -WindowStyle Hidden -PassThru
Start-Sleep -Seconds 2
$after = Get-NetTCPConnection -State Listen -LocalPort $Port -ErrorAction SilentlyContinue
if (-not $after -or @($after | Where-Object { $_.OwningProcess -ne $p.Id }).Count) { throw "Proxy process $($p.Id) did not own port $Port." }
[pscustomobject]@{
    status = 'started'
    port = $Port
    pid = $p.Id
    proxy = $proxy
} | ConvertTo-Json -Depth 4