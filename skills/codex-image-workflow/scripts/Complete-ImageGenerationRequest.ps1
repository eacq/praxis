[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$RequestFile,
    [Parameter(Mandatory = $true)]
    [string]$OutputImage,
    [Parameter(Mandatory = $true)]
    [ValidateSet('accepted', 'rejected')]
    [string]$QaVerdict,
    [Parameter(Mandatory = $true)]
    [ValidateSet('manual', 'host-vision', 'user-inspection')]
    [string]$QaMethod,
    [Parameter(Mandatory = $true)]
    [string]$QaSummary,
    [Parameter(Mandatory = $true)]
    [string[]]$QaChecks,
    [string[]]$Issues = @(),
    [string]$ManualEdits = '',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$requiredChecks = @('content','terminology','legibility','crop','layout','artifacts','prohibited-elements')

function Resolve-FullPath([string]$Path, [string]$BasePath = '') {
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    if ($BasePath) { return [IO.Path]::GetFullPath((Join-Path $BasePath $Path)) }
    return [IO.Path]::GetFullPath($Path)
}

function Test-WithinRoot([string]$Root, [string]$Candidate) {
    $rootFull = (Resolve-FullPath $Root).TrimEnd('\')
    $candidateFull = Resolve-FullPath $Candidate
    return $candidateFull.Equals($rootFull, [StringComparison]::OrdinalIgnoreCase) -or $candidateFull.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)
}

function Test-Bytes([byte[]]$Bytes, [byte[]]$Signature, [int]$Offset = 0) {
    if ($Bytes.Length -lt ($Offset + $Signature.Length)) { return $false }
    for ($index = 0; $index -lt $Signature.Length; $index++) {
        if ($Bytes[$Offset + $index] -ne $Signature[$index]) { return $false }
    }
    return $true
}

function ConvertFrom-LittleEndianUInt16([byte[]]$Bytes, [int]$Offset) {
    return [int]($Bytes[$Offset] -bor ([int]$Bytes[$Offset + 1] -shl 8))
}

function ConvertFrom-BigEndianUInt16([byte[]]$Bytes, [int]$Offset) {
    return [int](([int]$Bytes[$Offset] -shl 8) -bor $Bytes[$Offset + 1])
}

function ConvertFrom-BigEndianUInt32([byte[]]$Bytes, [int]$Offset) {
    return [int](([int]$Bytes[$Offset] -shl 24) -bor ([int]$Bytes[$Offset + 1] -shl 16) -bor ([int]$Bytes[$Offset + 2] -shl 8) -bor $Bytes[$Offset + 3])
}

function Get-ImageMetadata([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $format = 'unknown'
    $width = 0
    $height = 0
    if (Test-Bytes $bytes ([byte[]](0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a))) {
        if ($bytes.Length -ge 24) {
            $format = 'png'; $width = ConvertFrom-BigEndianUInt32 $bytes 16; $height = ConvertFrom-BigEndianUInt32 $bytes 20
        }
    } elseif ((Test-Bytes $bytes ([byte[]](0x47,0x49,0x46,0x38,0x37,0x61))) -or (Test-Bytes $bytes ([byte[]](0x47,0x49,0x46,0x38,0x39,0x61)))) {
        if ($bytes.Length -ge 10) {
            $format = 'gif'; $width = ConvertFrom-LittleEndianUInt16 $bytes 6; $height = ConvertFrom-LittleEndianUInt16 $bytes 8
        }
    } elseif (Test-Bytes $bytes ([byte[]](0xff,0xd8))) {
        $format = 'jpeg'; $offset = 2
        while ($offset -lt ($bytes.Length - 8)) {
            while ($offset -lt $bytes.Length -and $bytes[$offset] -ne 0xff) { $offset++ }
            while ($offset -lt $bytes.Length -and $bytes[$offset] -eq 0xff) { $offset++ }
            if ($offset -ge $bytes.Length) { break }
            $marker = $bytes[$offset]; $offset++
            if ($marker -in @(0xd8,0xd9)) { continue }
            if ($offset + 1 -ge $bytes.Length) { break }
            $segmentLength = ConvertFrom-BigEndianUInt16 $bytes $offset
            if ($segmentLength -lt 2 -or ($offset + $segmentLength) -gt $bytes.Length) { break }
            if (($marker -ge 0xc0 -and $marker -le 0xc3) -or ($marker -ge 0xc5 -and $marker -le 0xc7) -or ($marker -ge 0xc9 -and $marker -le 0xcb) -or ($marker -ge 0xcd -and $marker -le 0xcf)) {
                $height = ConvertFrom-BigEndianUInt16 $bytes ($offset + 3); $width = ConvertFrom-BigEndianUInt16 $bytes ($offset + 5); break
            }
            $offset += $segmentLength
        }
    } elseif ((Test-Bytes $bytes ([byte[]](0x52,0x49,0x46,0x46))) -and (Test-Bytes $bytes ([byte[]](0x57,0x45,0x42,0x50)) 8)) {
        $format = 'webp'
        if ($bytes.Length -ge 30 -and (Test-Bytes $bytes ([byte[]](0x56,0x50,0x38,0x58)) 12)) {
            $width = 1 + $bytes[24] + ([int]$bytes[25] -shl 8) + ([int]$bytes[26] -shl 16)
            $height = 1 + $bytes[27] + ([int]$bytes[28] -shl 8) + ([int]$bytes[29] -shl 16)
        }
    }
    if ($format -eq 'png' -and ($bytes.Length -lt 57 -or
        -not (Test-Bytes $bytes ([byte[]](0,0,0,0,73,69,78,68,174,66,96,130)) ($bytes.Length - 12)))) {
        throw 'Truncated or invalid PNG.'
    }
    if ($format -eq 'gif' -and $bytes[-1] -ne 0x3b) { throw 'Truncated GIF.' }
    if ($format -eq 'jpeg' -and ($bytes[-2] -ne 0xff -or $bytes[-1] -ne 0xd9)) { throw 'Truncated JPEG.' }
    if ($format -eq 'webp') {
        if ($bytes.Length -lt 26 -or [BitConverter]::ToUInt32($bytes,4) -ne ($bytes.Length - 8)) { throw 'Truncated WebP.' }
        $offset = 12
        $frame = $false
        while ($offset + 8 -le $bytes.Length) {
            $type = [Text.Encoding]::ASCII.GetString($bytes,$offset,4)
            $size = [long][BitConverter]::ToUInt32($bytes,$offset + 4)
            $offset += 8
            if ($size -gt $bytes.Length - $offset) { throw 'Truncated WebP payload.' }
            if ($type -ceq 'VP8 ' -and $size -gt 10 -and (Test-Bytes $bytes ([byte[]](157,1,42)) ($offset + 3))) {
                $frame = $true
                if (-not $width) {
                    $width = (ConvertFrom-LittleEndianUInt16 $bytes ($offset + 6)) -band 0x3fff
                    $height = (ConvertFrom-LittleEndianUInt16 $bytes ($offset + 8)) -band 0x3fff
                }
            } elseif ($type -ceq 'VP8L' -and $size -gt 5 -and $bytes[$offset] -eq 47) {
                $frame = $true
                if (-not $width) {
                    $bits = [BitConverter]::ToUInt32($bytes,$offset + 1)
                    $width = 1 + ($bits -band 0x3fff)
                    $height = 1 + (($bits -shr 14) -band 0x3fff)
                }
            } elseif ($type -ceq 'ANMF' -and $size -gt 24) { $frame = $true }
            $offset += $size + ($size % 2)
        }
        if (-not $frame -or $offset -ne $bytes.Length) { throw 'Incomplete WebP frame.' }
    }
    if ($format -eq 'unknown' -or $width -le 0 -or $height -le 0) { throw "Unable to validate image format or dimensions: $Path" }
    if ($format -ne 'webp' -and [Environment]::OSVersion.Platform -eq 'Win32NT') {
        Add-Type -AssemblyName System.Drawing
        $stream = [IO.MemoryStream]::new($bytes,$false)
        try {
            $decoded = [Drawing.Image]::FromStream($stream,$false,$true)
            try {
                if ($decoded.Width -ne $width -or $decoded.Height -ne $height) { throw 'Image dimensions disagree.' }
            } finally { $decoded.Dispose() }
        } catch { throw 'Invalid or corrupt image stream.' }
        finally { $stream.Dispose() }
    }
    [ordered]@{ format=$format; width=$width; height=$height; bytes=$bytes.Length; sha256=(Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
}

function Normalize-Check([string]$Value) { return (($Value.Trim().ToLowerInvariant()) -replace '[ _]+', '-') }
function Write-Utf8NoBom([string]$Path, [string]$Content) { [IO.File]::WriteAllText($Path, $Content, [Text.UTF8Encoding]::new($false)) }
function Set-ObjectProperty($Object, [string]$Name, $Value) {
    if ($Object.PSObject.Properties[$Name]) { $Object.$Name = $Value }
    else { $Object | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force }
}
function Write-AtomicJson([string]$Path, $Value) {
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    Write-Utf8NoBom $temporary (($Value | ConvertTo-Json -Depth 12) + [Environment]::NewLine)
    Move-Item -LiteralPath $temporary -Destination $Path -Force
}

$requestFullPath = Resolve-FullPath $RequestFile
if (-not (Test-Path -LiteralPath $requestFullPath -PathType Leaf)) { throw "Request file not found: $requestFullPath" }
$requestHash = (Get-FileHash -LiteralPath $requestFullPath).Hash
$request = Get-Content -LiteralPath $requestFullPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($request.provider -ne 'chatgpt-plus-visible-session') { throw 'Only ChatGPT Plus visible-session requests are supported by this completion gate.' }
if ($request.delegated_by -ne 'visual-design-agent') { throw 'Request is missing the visual-design-agent delegation boundary.' }
if ($request.status -ne 'requested') { throw "Request is not pending completion: $($request.status)" }

$projectRoot = Resolve-FullPath ([string]$request.project_root)
$outputFullPath = Resolve-FullPath $OutputImage $projectRoot
if (-not (Test-WithinRoot $projectRoot $outputFullPath)) { throw "Output image escaped request project root: $outputFullPath" }
if (-not (Test-Path -LiteralPath $outputFullPath -PathType Leaf)) { throw "Output image not found: $outputFullPath" }
if (-not (Test-WithinRoot $projectRoot $requestFullPath)) { throw 'Request file outside the declared project.' }
if ($request.destination -and $request.destination -ne 'unspecified') {
    $expected = Resolve-FullPath $request.destination $projectRoot
    if ($expected -ne $outputFullPath -and -not ([IO.Directory]::Exists($expected) -and (Test-WithinRoot $expected $outputFullPath))) {
        throw 'The output does not match the requested destination.'
    }
}
foreach ($candidate in $outputFullPath,$requestFullPath) {
    $cursor = $candidate
    while ($cursor -and $cursor -ne $projectRoot) {
        if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked image or request path.' }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
}
$metadata = Get-ImageMetadata $outputFullPath
$extension = [IO.Path]::GetExtension($outputFullPath).ToLowerInvariant()
if ($extension -notin @('.png','.jpg','.jpeg','.gif','.webp')) { throw "Unsupported output image extension: $extension" }
if ($metadata.format -eq 'jpeg' -and $extension -notin @('.jpg','.jpeg')) { throw 'JPEG content must use a .jpg or .jpeg extension.' }
if ($metadata.format -ne 'jpeg' -and $metadata.format -ne $extension.TrimStart('.')) { throw "Image content format does not match output extension: $($metadata.format) vs $extension" }

$normalizedChecks = @($QaChecks | ForEach-Object { Normalize-Check $_ } | Where-Object { $_ } | Select-Object -Unique)
$missingChecks = @($requiredChecks | Where-Object { $_ -notin $normalizedChecks })
if ($missingChecks.Count -gt 0) { throw "Visual QA is incomplete; missing checks: $($missingChecks -join ', ')" }
if ([string]::IsNullOrWhiteSpace($QaSummary)) { throw 'Visual QA summary is required.' }
if ($QaVerdict -eq 'rejected' -and @($Issues | Where-Object { $_ }).Count -eq 0) { throw 'Rejected visual results require at least one issue.' }
if ($QaVerdict -eq 'accepted' -and @($Issues | Where-Object { $_ }).Count -gt 0) { throw 'Accepted visual results cannot contain unresolved issues.' }

$timestamp = [DateTime]::UtcNow.ToString('o')
$requestDirectory = Split-Path -Parent $requestFullPath
$completionPath = Join-Path $requestDirectory 'completion.json'
$qaPath = Join-Path $requestDirectory 'visual-qa.json'
$provenancePath = Join-Path $requestDirectory 'provenance.md'
$relativeOutput = $outputFullPath.Substring($projectRoot.TrimEnd('\').Length).TrimStart('\') -replace '\\', '/'
$acceptance = [ordered]@{
    schema_version=1; completed_at=$timestamp; verdict=$QaVerdict; method=$QaMethod; summary=$QaSummary; checks=$normalizedChecks
    issues=@($Issues | Where-Object { $_ }); manual_edits=$ManualEdits
    output=[ordered]@{ path=$relativeOutput; format=$metadata.format; width=$metadata.width; height=$metadata.height; bytes=$metadata.bytes; sha256=$metadata.sha256 }
}
$result = [ordered]@{ result=if ($Apply) { 'completed' } else { 'preview' }; request=$requestFullPath; output=$outputFullPath; verdict=$QaVerdict; completion=$completionPath; visual_qa=$qaPath; provenance=$provenancePath; acceptance=$acceptance }

if ($Apply) {
    if ((Get-FileHash -LiteralPath $outputFullPath).Hash -ne $metadata.sha256 -or
        (Get-FileHash -LiteralPath $requestFullPath).Hash -ne $requestHash) { throw 'Request or output changed during inspection.' }
    Write-AtomicJson $completionPath $acceptance
    Write-AtomicJson $qaPath $acceptance
    $provenance = @"
# Image Generation Provenance

- Provider: $($request.provider)
- Delegated by: $($request.delegated_by)
- Purpose: $($request.purpose)
- Prompt: $($request.prompt_file)
- Output: $relativeOutput
- Format: $($metadata.format)
- Dimensions: $($metadata.width)x$($metadata.height)
- SHA-256: $($metadata.sha256)
- Completed at: $timestamp
- QA verdict: $QaVerdict
- QA method: $QaMethod
- Manual edits: $(if ($ManualEdits) { $ManualEdits } else { 'none recorded' })

## Visual QA Summary

$QaSummary

## Checks

$(( $normalizedChecks | ForEach-Object { "- $_" } ) -join "`n")

## Issues

$(if (@($Issues | Where-Object { $_ }).Count -gt 0) { (($Issues | ForEach-Object { "- $_" }) -join "`n") } else { '- none' })
"@
    Write-Utf8NoBom $provenancePath ($provenance.TrimEnd() + [Environment]::NewLine)
    Set-ObjectProperty $request 'status' $QaVerdict
    Set-ObjectProperty $request 'completed_at' $timestamp
    Set-ObjectProperty $request 'output' $acceptance.output
    Set-ObjectProperty $request 'acceptance' $acceptance
    Set-ObjectProperty $request 'completion_file' $completionPath
    Set-ObjectProperty $request 'visual_qa_file' $qaPath
    Set-ObjectProperty $request 'provenance_file' $provenancePath
    Write-AtomicJson $requestFullPath $request
}
[pscustomobject]$result
