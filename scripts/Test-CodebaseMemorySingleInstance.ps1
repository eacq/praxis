[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

$listeners = @(Get-NetTCPConnection -State Listen -LocalPort 9749 -ErrorAction SilentlyContinue |
    Select-Object -ExpandProperty OwningProcess -Unique)
if ($listeners.Count -ne 1) {
    throw "Codebase Memory single-instance failed: expected exactly one listener on 9749, found $($listeners.Count)."
}

$mcp = @(Get-CimInstance Win32_Process -Filter "Name='codebase-memory-mcp.exe'" |
    Where-Object { $_.CommandLine -match '--port=9749' })
if ($mcp.Count -gt 2) {
    throw "Codebase Memory single-instance failed: $($mcp.Count) codebase-memory-mcp.exe --port=9749 processes; expected at most 2 (one listener plus at most one app-server MCP spawn)."
}

$nonListener = @($mcp | Where-Object { $_.ProcessId -notin $listeners })
Write-Output ("PASS: 9749 listener PID=$($listeners[0]); total --port=9749 processes=$($mcp.Count); non-listener processes=$($nonListener.Count).")
exit 0
