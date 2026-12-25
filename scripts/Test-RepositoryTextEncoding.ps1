[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$IncludeAgentRuntimeState,
    [string[]]$ChangedPath = @(),
    [switch]$RecordErrorFeedback,
    [string]$ErrorFeedbackController = '',
    [switch]$LocalErrorFeedbackOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary }
$textExtensions = @(
    '.bat', '.cfg', '.cmd', '.css', '.csv', '.html', '.ini', '.js', '.cjs', '.mjs', '.jsx', '.json',
    '.jsonl', '.lock', '.md', '.mermaid', '.mmd', '.ps1', '.psd1', '.psm1', '.py',
    '.sh', '.svg', '.toml', '.ts', '.tsx', '.tsv', '.txt', '.xml', '.yaml', '.yml'
)
$specialNames = @('.editorconfig', '.gitattributes', '.gitignore')
$archivePrefixes = @(
    'backups/',
    'docs/readme-presentation-audits/',
    'docs/release-notes/',
    'docs/release-readme-audits/',
    'docs/release-visual-plans/'
)

function Test-TextCandidate([string]$RelativePath) {
    $normalized = $RelativePath -replace '\\', '/'
    if (@($archivePrefixes | Where-Object { $normalized.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { return $false }
    if ($normalized -match '(^|/)node_modules(/|$)') { return $false }
    $extension = [IO.Path]::GetExtension($normalized).ToLowerInvariant()
    return $extension -in $textExtensions -or [IO.Path]::GetFileName($normalized) -in $specialNames
}

# Interpret an explicit list as literal names. Never join an absolute name
# to a second root or silently accept an empty set after a binding error.
function ConvertTo-RepositoryTextPath([string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Name) -or $Name -cne $Name.Trim()) {
        throw 'Pass -ChangedPath once with an array of clean literal file names.'
    }
    $namePath = $Name.Replace('/','\')
    if ($namePath.StartsWith('\') -or $namePath -match '^[A-Za-z]:(?!\\)' -or
        $namePath -match '(^|\\)\.\.(\\|$)' -or $namePath -match '[\x00-\x1f]') {
        throw 'Use project-relative paths or fully qualified local files under RepositoryRoot.'
    }
    $fullName = [IO.Path]::GetFullPath([IO.Path]::Combine($root, $namePath))
    $prefix = $root.TrimEnd('\') + '\'
    if (-not $fullName.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Encoding candidate escaped repository root.'
    }
    $within = $fullName.Substring($prefix.Length)
    if ($within.Contains(':')) { throw 'Encoding candidates must be regular files.' }
    $within.Replace('\','/')
}

function Test-RepositoryTextDeletion([string]$Name) {
    if (-not (Test-Path -LiteralPath (Join-Path $root '.git'))) { return $false }
    # A worktree deletion may still be in the index. A staged deletion
    # (including the old side of a rename) is visible against HEAD instead.
    $removed = @(& git -C $root --literal-pathspecs -c core.quotePath=false ls-files --deleted -- $Name)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot verify removed paths in the index.' }
    if ($removed -ccontains $Name) { return $true }
    $staged = @(& git -C $root --literal-pathspecs -c core.quotePath=false diff --cached --name-only --no-renames --diff-filter=D -- $Name)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot verify staged path removal.' }
    return $staged -ccontains $Name
}

$removedCount = 0
$relativePaths = if ($ChangedPath.Count -gt 0) {
    @($ChangedPath | ForEach-Object { ConvertTo-RepositoryTextPath $_ } | Sort-Object -Unique)
} else {
    $gitPaths = @(& git -C $root -c core.quotePath=false ls-files --cached --others --exclude-standard)
    if ($LASTEXITCODE -ne 0) { throw 'Repository text-encoding check could not enumerate Git-managed paths.' }
    $gitPaths
}
$paths = New-Object System.Collections.Generic.List[string]
foreach ($relative in $relativePaths) {
    if (-not (Test-TextCandidate $relative)) { continue }
    $full = [IO.Path]::GetFullPath((Join-Path $root $relative))
    if (-not $full.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { throw "Encoding candidate escaped repository root: $relative" }
    if ($ChangedPath.Count -gt 0) {
        $partPath = $root
        foreach ($part in $relative.Split('/')) {
            $partPath = [IO.Path]::Combine($partPath, $part)
            $partInfo = Get-Item -LiteralPath $partPath -Force -ErrorAction SilentlyContinue
            if ($null -eq $partInfo) { break }
            if (($partInfo.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                throw 'Encoding candidate uses a link. Supply its canonical in-project path.'
            }
        }
    }
    if (Test-Path -LiteralPath $full -PathType Leaf) {
        $paths.Add($full)
    } elseif ($ChangedPath.Count -gt 0) {
        if (-not (Test-RepositoryTextDeletion $relative)) {
            throw 'Requested text file not found. Check RepositoryRoot and pass -ChangedPath once with a string array.'
        }
        $removedCount++
    }
}
if ($IncludeAgentRuntimeState) {
    $projectStateRoot = Join-Path $root '.codex\project'
    $stateExclusions = @('(^|/)node_modules(/|$)', '(^|/)runtime-evidence(/|$)')
    if (Test-Path -LiteralPath $projectStateRoot -PathType Container) {
        $pending = New-Object 'System.Collections.Generic.Stack[string]'
        $pending.Push($projectStateRoot)
        while ($pending.Count -gt 0) {
            $current = $pending.Pop()
            foreach ($directory in @(Get-ChildItem -LiteralPath $current -Directory -ErrorAction SilentlyContinue)) {
                $normalizedDirectory = $directory.FullName -replace '\\', '/'
                if (@($stateExclusions | Where-Object { $normalizedDirectory -match $_ }).Count -gt 0) { continue }
                if ($directory.FullName.Length -gt 200) { continue }
                $pending.Push($directory.FullName)
            }
            foreach ($file in @(Get-ChildItem -LiteralPath $current -File -ErrorAction SilentlyContinue)) {
                if ($file.Extension.ToLowerInvariant() -notin @('.json', '.jsonl', '.md', '.txt', '.yaml', '.yml')) { continue }
                $normalized = $file.FullName -replace '\\', '/'
                $isArchiveCopy = @($archivePrefixes | Where-Object { $normalized.Contains($_) }).Count -gt 0
                if ($isArchiveCopy) { continue }
                $paths.Add($file.FullName)
            }
        }
    }
}

$strictUtf8 = [Text.UTF8Encoding]::new($false, $true)
$bomPaths = New-Object System.Collections.Generic.List[string]
$invalidPaths = New-Object System.Collections.Generic.List[string]
$powerShellBomRequired = New-Object System.Collections.Generic.List[string]
$uniquePaths = @($paths | Sort-Object -Unique)
$nonAsciiPattern = [regex]'(?s)[^\x00-\x7F]'
foreach ($path in $uniquePaths) {
    $bytes = [IO.File]::ReadAllBytes($path)
    $display = if ($path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
        ($path.Substring($root.Length).TrimStart('\', '/') -replace '\\', '/')
    } else { $path }
    $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $extension = [IO.Path]::GetExtension($path).ToLowerInvariant()
    try {
        $text = $strictUtf8.GetString($bytes)
        if ($extension -in @('.ps1', '.psm1', '.psd1')) {
            $hasNonAscii = $text.Length -gt 0 -and $nonAsciiPattern.IsMatch($text)
            if ($hasNonAscii -and -not $hasBom) { $powerShellBomRequired.Add($display) }
        }
        elseif ($hasBom) { $bomPaths.Add($display) }
    }
    catch { $invalidPaths.Add($display) }
}

if ($bomPaths.Count -gt 0 -or $invalidPaths.Count -gt 0 -or $powerShellBomRequired.Count -gt 0) {
    $details = @(
        if ($bomPaths.Count -gt 0) { "Data file UTF-8 BOM: $($bomPaths -join ', ')" }
        if ($invalidPaths.Count -gt 0) { "Invalid UTF-8: $($invalidPaths -join ', ')" }
        if ($powerShellBomRequired.Count -gt 0) { "PowerShell 5.1 source with non-ASCII but no UTF-8 BOM: $($powerShellBomRequired -join ', ')" }
    ) -join [Environment]::NewLine
    $message = "Repository text encoding violates the cross-runtime UTF-8 contract.$([Environment]::NewLine)$details"
    if ($RecordErrorFeedback) {
        $reporter = if ($ErrorFeedbackController) { $ErrorFeedbackController } else { Join-Path $root 'skills\codex-error-feedback\scripts\New-ErrorFeedbackReport.ps1' }
        if (Test-Path -LiteralPath $reporter -PathType Leaf) {
            try {
                $causality = if ($LocalErrorFeedbackOnly) { 'none' } else { 'primary' }
                $recorded = ((& $reporter -ProjectRoot $root -Module 'codex-self-evolution' -Component 'utf8-runtime-boundary' -Symptom 'Cross-runtime UTF-8 encoding violations recur across PowerShell, Python, and durable Agent state.' -UserReport 'The repository encoding gate autonomously detected a recurring encoding violation.' -ExpectedResult 'Managed text satisfies the byte-level UTF-8 contract before downstream parsing or execution.' -ActualResult $message -Features 'Byte-level encoding gate failure; classification distinguishes data BOM, invalid UTF-8, and PowerShell 5.1 source BOM requirements.' -SuspectedCauses 'A writer, source-edit path, or cross-process boundary bypassed the canonical encoding contract.' -PossibleOutcomes 'Parser failure, mojibake, strict JSON/YAML rejection, or corrupted durable Agent evidence.' -Solutions 'Repair the owning writer or source boundary, then rerun the changed-path encoding preflight and complete repository validation.' -Verification 'Pending repair and rerun of Test-RepositoryTextEncoding.ps1.' -Severity high -Confidence high -ExperienceSystemCausality $causality | Out-String).Trim() | ConvertFrom-Json)
                Write-Host "Encoding error feedback recorded: $($recorded.metadata)"
            } catch {
                Write-Warning "Encoding error-feedback recording failed without hiding the original encoding violation: $($_.Exception.Message)"
            }
        }
    }
    throw $message
}

[pscustomobject]@{
    status = 'passed'
    encoding = 'UTF-8'
    data_bom = 'forbidden'
    powershell_non_ascii_bom = 'required-for-Windows-PowerShell-5.1'
    scanned = $uniquePaths.Count
    removed_text_paths = $removedCount
    archive_prefixes_excluded = $archivePrefixes
    agent_runtime_state_included = [bool]$IncludeAgentRuntimeState
    scope = if ($ChangedPath.Count -gt 0) { 'changed-paths' } else { 'repository' }
} | ConvertTo-Json -Compress
