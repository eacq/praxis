[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$probePath = Join-Path $root 'scripts\Probe-CodexMulticaShell.ps1'
$serverPath = Join-Path $root 'agent\10-interfaces\codex-multica-shell\server.mjs'
$statusPath = Join-Path $root '.codex\project\agent-collaboration-workspace\host-shell-status.json'
$node = (Get-Command node -ErrorAction Stop).Source
$probe = & $probePath | ConvertFrom-Json
$env:F_CODEX_ROOT = $root
$env:F_CODEX_HOST_COMPAT = if ($probe.capability_supported) { 'supported' } else { 'degraded' }

$status = [pscustomobject][ordered]@{
    checked_at = [DateTime]::UtcNow.ToString('o')
    status = $env:F_CODEX_HOST_COMPAT
    package_version = $probe.package_version
    app_asar_sha256 = $probe.app_asar_sha256
    capability_supported = [bool]$probe.capability_supported
    signed_package_modified = $false
}
$statusParent = Split-Path -Parent $statusPath
if (-not (Test-Path -LiteralPath $statusParent -PathType Container)) { New-Item -ItemType Directory -Force -Path $statusParent | Out-Null }
[IO.File]::WriteAllText($statusPath, (($status | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

& $node $serverPath
exit $LASTEXITCODE
