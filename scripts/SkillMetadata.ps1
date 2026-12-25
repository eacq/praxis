# Shared helpers for reading owner-skill frontmatter and writing deterministic text.
# ASCII only; used by Build-SkillCatalog.ps1, Test-SkillCatalogDrift.ps1 and
# Test-SkillTriggerQuality.ps1.

function Read-SkillFrontmatter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path
    )

    $lines = [IO.File]::ReadAllLines($Path, [Text.Encoding]::UTF8)
    if ($lines.Count -lt 3 -or $lines[0].Trim() -ne '---') {
        throw "Missing YAML frontmatter: $Path"
    }
    $end = -1
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -eq '---') { $end = $i; break }
    }
    if ($end -lt 0) { throw "Unterminated YAML frontmatter: $Path" }

    $name = ''
    $description = ''
    $license = ''
    $metadata = @{}
    $inMetadata = $false
    for ($i = 1; $i -lt $end; $i++) {
        $line = $lines[$i]
        if ($line -match '^([A-Za-z][A-Za-z0-9_-]*):\s*(.*)$') {
            $key = $matches[1]
            $value = $matches[2].Trim().Trim('"').Trim("'")
            $inMetadata = $false
            switch ($key) {
                'name' { $name = $value }
                'description' { $description = $value }
                'license' { $license = $value }
                'metadata' { $inMetadata = $true }
            }
        }
        elseif ($inMetadata -and $line -match '^\s+([A-Za-z][A-Za-z0-9_-]*):\s*(.*)$') {
            $metadata[$matches[1]] = $matches[2].Trim().Trim('"').Trim("'")
        }
    }

    $bodyLineCount = 0
    for ($i = $end + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -ne '') { $bodyLineCount++ }
    }

    [pscustomobject]@{
        Path          = $Path
        Name          = $name
        Description   = $description
        License       = $license
        Metadata      = $metadata
        BodyLineCount = $bodyLineCount
        TotalLines    = $lines.Count
    }
}

function Get-OwnerSkillDirectories {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$SkillsRoot
    )

    if (-not (Test-Path -LiteralPath $SkillsRoot)) { return @() }
    return @(
        Get-ChildItem -LiteralPath $SkillsRoot -Directory |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf } |
            Sort-Object Name
    )
}

function Get-OwnerSkillFileCounts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$OwnerDirectory
    )

    $subskills = 0
    $wrappers = 0
    $upstream = 0
    $subskillRoot = Join-Path $OwnerDirectory 'subskills'
    if (Test-Path -LiteralPath $subskillRoot) {
        $skillFiles = @(Get-ChildItem -LiteralPath $subskillRoot -Recurse -Filter 'SKILL.md' -File)
        $subskills = $skillFiles.Count
        # A compatibility entry and the corresponding upstream package are separate files.
        foreach ($file in $skillFiles) {
            $relative = $file.FullName.Substring($subskillRoot.Length).TrimStart('\', '/').Replace('\', '/')
            if ($relative -match '^imported-codex-home/[^/]+/SKILL\.md$') { $wrappers++ }
            elseif ($relative -match '^imported-codex-home/[^/]+/upstream/SKILL\.md$') { $upstream++ }
        }
    }

    $references = 0
    $referenceRoot = Join-Path $OwnerDirectory 'references'
    if (Test-Path -LiteralPath $referenceRoot) {
        $references = @(Get-ChildItem -LiteralPath $referenceRoot -Recurse -File).Count
    }

    [pscustomobject]@{
        Subskills       = $subskills
        LocalSubskills  = $subskills - $wrappers - $upstream
        ImportedWrappers = $wrappers
        UpstreamSkills  = $upstream
        References      = $references
    }
}

function Write-TextFileNoBom {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][AllowEmptyCollection()][string[]]$Lines
    )

    $directory = Split-Path -Parent $Path
    if ($directory -and -not (Test-Path -LiteralPath $directory)) {
        New-Item -ItemType Directory -Path $directory -Force | Out-Null
    }
    $text = ($Lines -join "`n") + "`n"
    $utf8 = [Text.UTF8Encoding]::new($false)
    if ([IO.File]::Exists($Path) -and [string]::Equals($utf8.GetString([IO.File]::ReadAllBytes($Path)), $text, [StringComparison]::Ordinal)) { return }
    [IO.File]::WriteAllText($Path, $text, $utf8)
}
