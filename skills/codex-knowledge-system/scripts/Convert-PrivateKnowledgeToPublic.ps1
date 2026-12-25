[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourcePath,
    [Parameter(Mandatory = $true)]
    [string]$PublicPath,
    [Parameter(Mandatory = $true)]
    [string[]]$EvidencePaths,
    [string]$EvidenceReviewPath,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Get-LocalPath([string]$Path) {
    if ($Path -match '^[\\/]{2}') { throw 'Only local filesystem paths are supported.' }
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if ($full -match '^[\\/]{2}' -or -not [IO.Path]::IsPathRooted($full) -or
        $full.Substring([IO.Path]::GetPathRoot($full).Length).Contains(':')) { throw 'Use a regular local filesystem path.' }
    for ($part = $full; $part; $part = [IO.Path]::GetDirectoryName($part)) {
        if ((Test-Path -LiteralPath $part) -and
            ((Get-Item -LiteralPath $part -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Symbolic links and reparse points are not allowed in conversion paths.'
        }
    }
    return $full
}

function Get-RequiredFile([string]$Path) {
    $full = Get-LocalPath $Path
    if (-not [IO.File]::Exists($full) -or [IO.FileInfo]::new($full).Length -eq 0) {
        throw 'Use an existing, nonempty local file.'
    }
    return $full
}

function Assert-EvidenceReview([string]$SourceHash) {
    if ($EvidencePaths.Count -lt 2) { throw 'Apply requires at least two independent verified evidence paths.' }
    if (-not $EvidenceReviewPath) { throw 'Apply requires -EvidenceReviewPath for the independent verification record.' }
    $record = Get-RequiredFile $EvidenceReviewPath
    try { $review = [IO.File]::ReadAllText($record, $utf8) | ConvertFrom-Json -ErrorAction Stop }
    catch { throw 'Invalid JSON in the evidence review.' }
    if ($review.source_sha256 -isnot [string] -or $review.source_sha256 -ne $SourceHash) {
        throw 'Review does not match the current source.'
    }
    if ($review.independent_verified -isnot [bool] -or -not $review.independent_verified -or
        $review.sanitized_verified -isnot [bool] -or -not $review.sanitized_verified) {
        throw 'Both independence and sanitization must have been verified in the review.'
    }
    if ($review.cases -isnot [array] -or $review.cases.Count -ne $EvidencePaths.Count) {
        throw 'Review case count must match the supplied evidence.'
    }
    $hashes = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $origins = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $EvidencePaths) {
        $file = Get-RequiredFile $path
        $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        if ($hash -eq $SourceHash -or $file -eq $record) { throw 'The source and review cannot serve as evidence.' }
        if (-not $hashes.Add($hash)) { throw 'Identical evidence cannot establish independence.' }
    }
    foreach ($case in $review.cases) {
        if ($case.origin_id -isnot [string] -or [string]::IsNullOrWhiteSpace($case.origin_id) -or
            -not $origins.Add($case.origin_id.Trim().Normalize())) { throw 'Each case requires a distinct origin ID.' }
        if ($case.sha256 -isnot [string] -or -not $hashes.Remove($case.sha256)) {
            throw 'Duplicate evidence or evidence does not match the reviewed hashes.'
        }
    }
}

$source = Get-RequiredFile $SourcePath
$public = Get-LocalPath $PublicPath
$bytes = [IO.File]::ReadAllBytes($source)
$content = $utf8.GetString($bytes).TrimStart([char]0xfeff)
if ([string]::IsNullOrWhiteSpace($content) -or $content.Contains([char]0)) { throw 'Expected nonempty UTF-8 text.' }
$privatePatterns = @(
    '(?i)(?:https?|wss?|file|ftp)://|(?:localhost|127\.0\.0\.1):[0-9]+',
    '(?i)(?:[A-Z]:[\\/]|/Users/|/home/|\\\\[^\\]+\\|~/|%USERPROFILE%)',
    '(?i)(?:api[_-]?key|token|password|passwd|cookie|authorization|secret)["'']?\s*[:=]|bearer\s+\S+|-----BEGIN [A-Z ]*PRIVATE KEY-----',
    '(?i)replacement_history|auth\.json|browser[ _-]state|session_meta|response_item|user_message',
    '(?i)\b[\w.+-]+@[\w.-]+\.\w+\b'
)
$findings = @($privatePatterns | Where-Object { $content -match $_ }).Count
$plan = [ordered]@{
    source = $source
    public_path = $public
    evidence_paths = @($EvidencePaths)
    private_pattern_count = $findings
    status = if ($findings -gt 0) { 'candidate-needs-sanitization' } else { 'candidate-ready-for-public-review' }
    apply_requires = @('two independent verified evidence paths', 'EvidenceReviewPath binding source and evidence hashes', 'no raw history or personal data', 'sanitized content', 'knowledge link/build validation')
}
if (-not $Apply) { $plan | ConvertTo-Json -Depth 5; return }
if ($findings) { throw 'Private markers found. Sanitize the source and have it reviewed again before applying.' }
$sha = [Security.Cryptography.SHA256]::Create()
try { $digest = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') }
finally { $sha.Dispose() }
Assert-EvidenceReview $digest
if (Test-Path -LiteralPath $public) { throw 'Public path already exists.' }
if (-not $PSCmdlet.ShouldProcess($public, 'create reviewed public knowledge candidate')) { return }
$null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($public))
$stream = [IO.File]::Open($public, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
try { $stream.Write($bytes, 0, $bytes.Length) }
finally { $stream.Dispose() }
$plan.status = 'sanitized-public-candidate-created'
$plan | ConvertTo-Json -Depth 5
