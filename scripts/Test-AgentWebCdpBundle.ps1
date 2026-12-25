#Requires -Version 5.1
<#
.SYNOPSIS
    Verify the newest timestamped CDP evidence bundle (CP-606).

.DESCRIPTION
    Reads the newest cdp-<timestamp> bundle manifest, checks the bundle status
    and re-computes every recorded SHA256. The gate is skipped when no bundle was
    produced in this checkout.
#>
[CmdletBinding()]
param([string]$WorkspaceDir = 'F:\codex\.codex\project\agent-collaboration-workspace')

$ErrorActionPreference = 'Stop'
function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Get-Sha256([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try { return ([System.BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '').ToLowerInvariant() }
        finally { $stream.Dispose() }
    }
    finally { $sha.Dispose() }
}

# cdp-evidence is the renderer comparison directory. A broken timestamped bundle must still fail.
$bundles = @(Get-ChildItem -LiteralPath $WorkspaceDir -Directory -Filter 'cdp-*' |
    Where-Object { $_.Name -cmatch '^cdp-[0-9]{8}T[0-9]{6}Z$' } | Sort-Object Name -Descending)
if ($bundles.Count -eq 0) {
    Write-Output 'skipped: no CDP evidence bundle captured in this checkout'
    return
}
$bundle = $bundles[0]
$manifestPath = Join-Path $bundle.FullName 'manifest.json'
Assert-True (Test-Path -LiteralPath $manifestPath -PathType Leaf) "Bundle manifest missing: $manifestPath"
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True ([int]$manifest.schema_version -eq 1) 'Bundle manifest must be schema_version 1.'
Assert-True ([string]$manifest.model -ceq 'agent-collaboration-cdp-evidence-bundle') 'Bundle manifest model drifted.'
Assert-True ([string]$manifest.status -ceq 'passed') "Bundle status is $($manifest.status)."
Assert-True ([int]$manifest.failed_checks -eq 0) "Bundle has $($manifest.failed_checks) failed checks."
Assert-True ([int]$manifest.file_count -ge 5) 'Bundle must contain at least five files.'
Assert-True (Test-Path -LiteralPath (Join-Path $bundle.FullName 'README.md') -PathType Leaf) 'Bundle README is missing.'

Assert-True (@($manifest.files).Count -eq [int]$manifest.file_count) 'Bundle file count is inconsistent.'
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$mismatched = New-Object System.Collections.Generic.List[object]
foreach ($file in @($manifest.files)) {
    $relative = ([string]$file.path).Replace('\','/')
    Assert-True ($relative -and $relative -notmatch '^/|:|(^|/)\.{1,2}(/|$)|//|/$' -and $seen.Add($relative)) 'Invalid or duplicate bundle path.'
    $path = Join-Path $bundle.FullName $relative
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        $mismatched.Add([pscustomobject]@{ path = $file.path; reason = 'missing' })
        continue
    }
    $length = (Get-Item -LiteralPath $path).Length
    if ($length -ne [int]$file.bytes) {
        $mismatched.Add([pscustomobject]@{ path = $file.path; reason = "bytes $length != $($file.bytes)" })
        continue
    }
    $sha = Get-Sha256 $path
    if ($sha -ne [string]$file.sha256) {
        $mismatched.Add([pscustomobject]@{ path = $file.path; reason = 'sha256 mismatch' })
    }
}
Assert-True ($mismatched.Count -eq 0) ("Bundle hash mismatch: " + (($mismatched | ForEach-Object { "$($_.path) ($($_.reason))" }) -join '; '))

Write-Output ("CDP evidence bundle passed: {0} files verified, viewports from cp603-evidence, manifest {1}." -f $manifest.file_count, $manifestPath)
