#Requires -Version 5.1
<#
.SYNOPSIS
    Build and verify the two-viewport web evidence pack (CP-603).

.DESCRIPTION
    Each viewport folder under the evidence root must contain exactly two PNG
    screenshots (board + detail) plus a metrics JSON produced by
    cdp-field-assert.mjs. The script re-hashes every image, compares the digest
    with the recorded value, checks the PNG pixel size against the viewport and
    writes an evidence-pack.json manifest with file hashes, viewport metrics,
    projection digest and runtime versions.

.PARAMETER EvidenceRoot
    Folder that contains one sub folder per viewport.

.PARAMETER OutFile
    Destination of the evidence pack manifest. Defaults to
    <EvidenceRoot>\evidence-pack.json.

.PARAMETER Check
    Do not write the manifest; only verify a previously written pack against
    the current files. Exits non-zero on any mismatch.
#>
[CmdletBinding()]
param(
    [string]$EvidenceRoot = 'F:\codex\.codex\project\agent-collaboration-workspace\cp603-evidence',
    [string]$OutFile = '',
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = 'F:\codex'

if (-not (Test-Path -LiteralPath $EvidenceRoot)) {
    throw "Evidence root not found: $EvidenceRoot"
}
if (-not $OutFile) {
    $OutFile = Join-Path $EvidenceRoot 'evidence-pack.json'
}

$checks = New-Object System.Collections.Generic.List[object]
function Add-Check([string]$Name, [bool]$Ok, $Expected, $Actual) {
    $checks.Add([pscustomobject]@{
            name     = $Name
            ok       = $Ok
            expected = $Expected
            actual   = $Actual
        })
}

function Get-Sha256([byte[]]$Bytes) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Get-PngSize([byte[]]$Bytes) {
    if ($Bytes.Length -lt 24) { return $null }
    if (-not ($Bytes[12] -eq 0x49 -and $Bytes[13] -eq 0x48 -and $Bytes[14] -eq 0x44 -and $Bytes[15] -eq 0x52)) { return $null }
    $width = ([int]$Bytes[16] -shl 24) -bor ([int]$Bytes[17] -shl 16) -bor ([int]$Bytes[18] -shl 8) -bor [int]$Bytes[19]
    $height = ([int]$Bytes[20] -shl 24) -bor ([int]$Bytes[21] -shl 16) -bor ([int]$Bytes[22] -shl 8) -bor [int]$Bytes[23]
    return [pscustomobject]@{ width = $width; height = $height }
}

$viewportEntries = New-Object System.Collections.Generic.List[object]
$files = New-Object System.Collections.Generic.List[object]
$viewportDirs = @(Get-ChildItem -LiteralPath $EvidenceRoot -Directory | Sort-Object Name)
Add-Check 'evidence has at least two viewport folders' ($viewportDirs.Count -ge 2) '>=2' $viewportDirs.Count

foreach ($dir in $viewportDirs) {
    $metricsFile = @(Get-ChildItem -LiteralPath $dir.FullName -Filter 'metrics-*.json' -File | Sort-Object Name)
    Add-Check "viewport $($dir.Name) records metrics" ($metricsFile.Count -eq 1) 1 $metricsFile.Count
    if ($metricsFile.Count -ne 1) { continue }
    $metrics = Get-Content -LiteralPath $metricsFile[0].FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    $width = [int]$metrics.viewport.width
    $height = [int]$metrics.viewport.height
    $pngs = @(Get-ChildItem -LiteralPath $dir.FullName -Filter '*.png' -File | Sort-Object Name)
    Add-Check "viewport $($dir.Name) has two screenshots" ($pngs.Count -eq 2) 2 $pngs.Count

    $images = New-Object System.Collections.Generic.List[object]
    foreach ($png in $pngs) {
        $bytes = [System.IO.File]::ReadAllBytes($png.FullName)
        $sha = Get-Sha256 $bytes
        $size = Get-PngSize $bytes
        $images.Add([pscustomobject]@{
                file   = $png.Name
                bytes  = $bytes.Length
                sha256 = $sha
                width  = if ($size) { $size.width } else { 0 }
                height = if ($size) { $size.height } else { 0 }
            })
        $files.Add([pscustomobject]@{
                path   = $png.FullName
                size   = $bytes.Length
                sha256 = $sha
                kind   = 'screenshot'
            })
    }

    $recorded = @()
    foreach ($property in $metrics.screenshots.PSObject.Properties) {
        $recorded += [pscustomobject]@{
            view   = $property.Name
            sha256 = [string]$property.Value.sha256
            bytes  = [int]$property.Value.bytes
            width  = [int]$property.Value.pixels.width
            height = [int]$property.Value.pixels.height
        }
    }
    Add-Check "viewport $($dir.Name) records two hashes" ($recorded.Count -eq 2) 2 $recorded.Count
    foreach ($entry in $recorded) {
        $match = @($images | Where-Object { $_.sha256 -eq $entry.sha256 })
        Add-Check "viewport $($dir.Name) $($entry.view) hash matches metrics" ($match.Count -eq 1) $entry.sha256 $images.sha256
        if ($match.Count -eq 1) {
            Add-Check "viewport $($dir.Name) $($entry.view) bytes match metrics" ($match[0].bytes -eq $entry.bytes) $entry.bytes $match[0].bytes
            Add-Check "viewport $($dir.Name) $($entry.view) pixels match viewport" ($match[0].width -eq $width -and $match[0].height -eq $height) "${width}x${height}" "$($match[0].width)x$($match[0].height)"
        }
    }
    Add-Check "viewport $($dir.Name) metrics viewport size" ($width -gt 0 -and $height -gt 0) '>0' "${width}x$($height)"

    $viewportEntries.Add([pscustomobject]@{
            name          = $dir.Name
            width         = $width
            height        = $height
            dpr           = $metrics.viewport.dpr
            chrome        = $metrics.chrome
            checked_at    = $metrics.checked_at
            board_state   = $metrics.metrics.board_state
            cards         = $metrics.metrics.work_item_cards
            console_errors = $metrics.metrics.console_error_count
            images        = $images
        })
    $files.Add([pscustomobject]@{
            path   = $metricsFile[0].FullName
            size   = $metricsFile[0].Length
            sha256 = (Get-Sha256 ([System.IO.File]::ReadAllBytes($metricsFile[0].FullName)))
            kind   = 'metrics'
        })
    $assertions = @(Get-ChildItem -LiteralPath $dir.FullName -Filter 'field-assertions-*.json' -File)
    foreach ($assertion in $assertions) {
        $files.Add([pscustomobject]@{
                path   = $assertion.FullName
                size   = $assertion.Length
                sha256 = (Get-Sha256 ([System.IO.File]::ReadAllBytes($assertion.FullName)))
                kind   = 'assertions'
            })
        $assertionPassed = $false
        try {
            $assertionData = Get-Content -LiteralPath $assertion.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $assertionPassed = ([string]$assertionData.status -eq 'passed')
        }
        catch { $assertionPassed = $false }
        Add-Check "viewport $($dir.Name) assertions passed" $assertionPassed 'passed' $(if ($assertionPassed) { 'passed' } else { 'failed' })
    }
}

$projectionFile = Join-Path $repositoryRoot '.codex\project\agent-collaboration-workspace\latest.json'
$projectionDigest = $null
$projectionSchema = $null
$projectionStatus = $null
if (Test-Path -LiteralPath $projectionFile) {
    $projection = Get-Content -LiteralPath $projectionFile -Raw -Encoding UTF8 | ConvertFrom-Json
    $projectionDigest = [string]$projection.projection_digest
    $projectionSchema = $projection.schema_version
    $projectionStatus = [string]$projection.status
}
$gitHead = $null
try { $gitHead = (git -C $repositoryRoot rev-parse HEAD 2>$null | Out-String).Trim() } catch { }
$nodeVersion = $null
try { $nodeVersion = (node --version 2>$null | Out-String).Trim() } catch { }

$failed = @($checks | Where-Object { -not $_.ok })
$pack = [pscustomobject]@{
    schema_version   = 1
    model            = 'agent-collaboration-web-evidence-pack'
    generated_at     = (Get-Date).ToUniversalTime().ToString('o')
    evidence_root    = $EvidenceRoot
    evidence_mode    = if ($Check) { 'verified' } else { 'written' }
    viewport_count   = $viewportEntries.Count
    viewports        = $viewportEntries
    files            = $files
    checks           = $checks
    check_count      = $checks.Count
    failed_checks    = $failed.Count
    projection       = [pscustomobject]@{
        path           = $projectionFile
        schema_version = $projectionSchema
        digest         = $projectionDigest
        status         = $projectionStatus
    }
    runtime          = [pscustomobject]@{
        node           = $nodeVersion
        git_head       = $gitHead
        repository_root = $repositoryRoot
    }
    status           = if ($failed.Count -eq 0) { 'passed' } else { 'failed' }
}

if (-not $Check) {
    $json = $pack | ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($OutFile, $json + "`n", (New-Object System.Text.UTF8Encoding($false)))
    Write-Output ("evidence_pack={0} status={1} viewports={2} checks={3} failed={4}" -f $OutFile, $pack.status, $pack.viewport_count, $pack.check_count, $pack.failed_checks)
}
elseif (Test-Path -LiteralPath $OutFile) {
    $existing = Get-Content -LiteralPath $OutFile -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-Check 'existing pack status is passed' ($existing.status -eq 'passed') 'passed' $existing.status
    Add-Check 'existing pack viewport count matches' ([int]$existing.viewport_count -eq $viewportEntries.Count) $viewportEntries.Count $existing.viewport_count
    $failed = @($checks | Where-Object { -not $_.ok })
    Write-Output ("evidence_check={0} status={1} failed={2}" -f $OutFile, $(if ($failed.Count -eq 0) { 'passed' } else { 'failed' }), $failed.Count)
}

if ($failed.Count -gt 0) {
    foreach ($check in $failed) {
        Write-Output ("FAIL {0} expected={1} actual={2}" -f $check.name, ($check.expected | Out-String).Trim(), ($check.actual | Out-String).Trim())
    }
    exit 1
}
