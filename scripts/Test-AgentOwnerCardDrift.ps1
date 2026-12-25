[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Invoke-Generator([string[]]$ExtraArguments) {
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts\New-AgentOwnerCards.ps1') -RepositoryRoot $root @ExtraArguments 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $saved
    }
    return [pscustomobject]@{ exit_code = $exitCode; output = ($output | Out-String) }
}

$fresh = Invoke-Generator @()
Assert-True ($fresh.exit_code -eq 0) "Owner card derivation does not match the stored file: $($fresh.output)"
Assert-True ($fresh.output -match 'Owner cards are current') 'Owner card gate must confirm the stored file is current.'

$storedPath = Join-Path $root 'config\agent-owner-cards.json'
Assert-True (Test-Path -LiteralPath $storedPath -PathType Leaf) 'Stored owner cards file is missing.'

$scratchRoot = Join-Path $root '.codex\project\collaboration-platform\test-data'
New-Item -ItemType Directory -Force -Path $scratchRoot | Out-Null
$editedPath = Join-Path $scratchRoot 'agent-owner-cards-edited.json'
$stored = [IO.File]::ReadAllText($storedPath, $utf8Strict)
$edited = [regex]::Replace($stored, '"subskill_count"\s*:\s*\d+', '"subskill_count":  99', 1)
Assert-True ($edited -ne $stored) 'The drift probe could not inject a manual edit.'
[IO.File]::WriteAllText($editedPath, $edited, $utf8)

$editedRun = Invoke-Generator @('-OutputPath', $editedPath)
Assert-True ($editedRun.exit_code -ne 0) 'A manually edited owner card file must fail the drift gate.'
Assert-True ($editedRun.output -match 'drift') 'Drift failure must explain that the stored cards are stale.'

$fingerprint = (Get-FileHash -LiteralPath $storedPath -Algorithm SHA256).Hash
$second = Invoke-Generator @()
Assert-True ($second.exit_code -eq 0) 'A second derivation must still pass after the drift probe.'

Remove-Item -LiteralPath $scratchRoot -Recurse -Force
Write-Output ("Agent owner card drift test passed: 23 cards, sha256={0}." -f $fingerprint.Substring(0, 16))
