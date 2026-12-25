# Verify the trigger corpus and the machine-readable owner descriptions.
# Checks: every owner has a trigger section, four positive and four negative
# queries, no duplicate or over-long queries, and descriptions obey the
# single-line, trigger-first contract.

[CmdletBinding()]
param(
    [string]$RepositoryRoot,
    [string]$LocalSkillsRoot = ''
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) {
    $RepositoryRoot = Split-Path -Parent $PSScriptRoot
}
$RepositoryRoot = (Resolve-Path -LiteralPath $RepositoryRoot).Path
. (Join-Path $PSScriptRoot 'SkillMetadata.ps1')

$failures = New-Object System.Collections.Generic.List[string]
$casesPath = Join-Path $RepositoryRoot 'docs\skill-trigger-cases.md'
if (-not (Test-Path -LiteralPath $casesPath -PathType Leaf)) {
    Write-Error "Missing trigger corpus: $casesPath"
    exit 1
}

$registry = Get-Content -LiteralPath (Join-Path $RepositoryRoot 'module-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$canonical = @($registry.modules | Where-Object status -eq 'active' | ForEach-Object { [string]$_.name })
$localExamples = @('codex-review', 'eac-desktop-tips', 'hatch-pet')
$expectedOwners = $canonical + $localExamples
if ($canonical.Count -eq 0 -or @($expectedOwners | Sort-Object -Unique).Count -ne $expectedOwners.Count) {
    throw 'Active owner or external trigger names are empty or ambiguous.'
}
$ownerLookup = @{}
foreach ($owner in $expectedOwners) { $ownerLookup[$owner] = $true }

$sections = [ordered]@{}
$current = $null
$queries = @{}
foreach ($line in [IO.File]::ReadAllLines($casesPath, [Text.Encoding]::UTF8)) {
    if ($line -match '^##\s+(\S+)\s*$') {
        $current = $matches[1]
        if ($sections.Contains($current)) { $failures.Add("Duplicate trigger section: $current") }
        else { $sections[$current] = [pscustomobject]@{ Positive = 0; Negative = 0 } }
        continue
    }
    if ($line -match '^-\s+(POS|NEG):\s*(.*)$') {
        if (-not $current) { $failures.Add('Trigger query before the first section heading.'); continue }
        $kind = $matches[1]
        $query = $matches[2].Trim()
        if ($query.Length -eq 0) { $failures.Add("Empty $kind query under $current"); continue }
        if ($query.Length -gt 160) { $failures.Add("Over-long $kind query under $current ($($query.Length) chars)") }
        if ($query.Contains('<') -or $query.Contains('>')) { $failures.Add("Angle bracket in $kind query under $current") }
        $key = $query.ToLowerInvariant()
        if ($queries.ContainsKey($key)) { $failures.Add("Duplicate trigger query: $query") }
        else { $queries[$key] = $true }
        if ($kind -eq 'POS') { $sections[$current].Positive++ } else { $sections[$current].Negative++ }
    }
}

foreach ($owner in $expectedOwners) {
    if (-not $sections.Contains($owner)) {
        $failures.Add("Missing trigger section: $owner")
        continue
    }
    $section = $sections[$owner]
    if ($section.Positive -lt 4) { $failures.Add("$owner has $($section.Positive) positive queries; expected at least 4") }
    if ($section.Negative -lt 4) { $failures.Add("$owner has $($section.Negative) negative queries; expected at least 4") }
}
foreach ($sectionName in $sections.Keys) {
    if (-not $ownerLookup.ContainsKey($sectionName)) { $failures.Add("Unknown trigger section: $sectionName") }
}

$descriptions = @{}
$skillsRoot = Join-Path $RepositoryRoot 'skills'
foreach ($ownerDirectory in Get-OwnerSkillDirectories -SkillsRoot $skillsRoot) {
    $frontmatter = Read-SkillFrontmatter -Path (Join-Path $ownerDirectory.FullName 'SKILL.md')
    $name = $ownerDirectory.Name
    if ($canonical -cnotcontains $name) { $failures.Add("Unregistered owner folder: $name") }
    if ($frontmatter.Name -ne $name) { $failures.Add("$name frontmatter name '$($frontmatter.Name)' differs from its folder") }
    if ($frontmatter.Description.Length -gt 240) { $failures.Add("$name description has $($frontmatter.Description.Length) chars; maximum is 240") }
    if ($frontmatter.Description -notlike '*Use when*') { $failures.Add("$name description has no 'Use when' trigger branch") }
    if ($frontmatter.Description.Contains('<') -or $frontmatter.Description.Contains('>')) { $failures.Add("$name description contains angle brackets") }
    if ($frontmatter.BodyLineCount -gt 180) { $failures.Add("$name body has $($frontmatter.BodyLineCount) non-blank lines; maximum is 180") }
    if ($descriptions.ContainsKey($frontmatter.Description)) { $failures.Add("Duplicate description shared by $name and $($descriptions[$frontmatter.Description])") }
    else { $descriptions[$frontmatter.Description] = $name }
    if (-not $sections.Contains($name)) { $failures.Add("Owner $name is missing from the trigger corpus") }
}

foreach ($name in $canonical) {
    if (-not (Test-Path -LiteralPath (Join-Path $skillsRoot "$name/SKILL.md") -PathType Leaf)) {
        $failures.Add("Missing registered owner: $name")
    }
}
if ($LocalSkillsRoot -and (Test-Path -LiteralPath $LocalSkillsRoot -PathType Container)) {
    foreach ($localName in $localExamples) {
        $localSkill = Join-Path (Join-Path $LocalSkillsRoot $localName) 'SKILL.md'
        if (-not (Test-Path -LiteralPath $localSkill -PathType Leaf)) {
            $failures.Add("Local skill is missing: $localSkill")
            continue
        }
        $localFrontmatter = Read-SkillFrontmatter -Path $localSkill
        if ($localFrontmatter.Description.Length -gt 240) { $failures.Add("$localName description has $($localFrontmatter.Description.Length) chars; maximum is 240") }
        if ($localFrontmatter.Description -notlike '*Use when*') { $failures.Add("$localName description has no 'Use when' trigger branch") }
        if ($localFrontmatter.BodyLineCount -gt 180) { $failures.Add("$localName body has $($localFrontmatter.BodyLineCount) non-blank lines; maximum is 180") }
    }
}

if ($failures.Count -gt 0) {
    foreach ($failure in $failures) { Write-Host ("FAIL {0}" -f $failure) }
    Write-Error ("Skill trigger quality failed with {0} issue(s)." -f $failures.Count)
    exit 1
}

$descriptionChars = 0
foreach ($description in $descriptions.Keys) { $descriptionChars += $description.Length }
Write-Host ('Skill trigger quality: {0} sections, {1} canonical owners, {2} unique description characters.' -f $sections.Count, $descriptions.Count, $descriptionChars)
