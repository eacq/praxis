# Fail when the committed skill catalog drifts from the owner SKILL.md files.
# Read-only: the catalog is generated under the run root and compared.

[CmdletBinding()]
param(
    [string]$RepositoryRoot
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) {
    $RepositoryRoot = Split-Path -Parent $PSScriptRoot
}
$RepositoryRoot = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$catalogPath = Join-Path $RepositoryRoot 'docs\SKILL-CATALOG.md'
if (-not (Test-Path -LiteralPath $catalogPath -PathType Leaf)) {
    Write-Error "Missing generated skill catalog: $catalogPath. Run scripts/Build-SkillCatalog.ps1."
    exit 1
}

$temporaryRoot = & (Join-Path $PSScriptRoot 'Resolve-CodexRunRoot.ps1') -ArchitectureRoot $RepositoryRoot -Kind tmp -ChildPath ('skill-catalog-' + [guid]::NewGuid().ToString('N')) -IgnoreConfiguredRoot -Create
$temporaryPath = Join-Path $temporaryRoot 'SKILL-CATALOG.md'
try {
    & (Join-Path $PSScriptRoot 'Build-SkillCatalog.ps1') -RepositoryRoot $RepositoryRoot -OutputPath $temporaryPath | Out-Null
    if (-not (Test-Path -LiteralPath $temporaryPath -PathType Leaf)) {
        Write-Error 'Skill catalog generation produced no output.'
        exit 1
    }

    $fixed = [datetime]::new(2020,1,2,3,4,5,[DateTimeKind]::Utc)
    [IO.File]::SetLastWriteTimeUtc($temporaryPath, $fixed)
    & (Join-Path $PSScriptRoot 'Build-SkillCatalog.ps1') -RepositoryRoot $RepositoryRoot -OutputPath $temporaryPath | Out-Null
    if ([IO.File]::GetLastWriteTimeUtc($temporaryPath) -ne $fixed) { throw 'An unchanged catalog was rewritten.' }
    $expected = [IO.File]::ReadAllText($catalogPath, [Text.Encoding]::UTF8)
    $actual = [IO.File]::ReadAllText($temporaryPath, [Text.Encoding]::UTF8)
    if (-not [string]::Equals($expected, $actual, [StringComparison]::Ordinal)) {
        $expectedLines = $expected -split "`n"
        $actualLines = $actual -split "`n"
        $limit = [math]::Min($expectedLines.Count, $actualLines.Count)
        $index = 0
        while ($index -lt $limit -and $expectedLines[$index] -ceq $actualLines[$index]) { $index++ }
        $expectedLine = if ($index -lt $expectedLines.Count) { $expectedLines[$index] } else { '<missing>' }
        $actualLine = if ($index -lt $actualLines.Count) { $actualLines[$index] } else { '<missing>' }
        Write-Host ('First catalog difference at line {0}:' -f ($index + 1))
        Write-Host ('  catalog: {0}' -f $expectedLine)
        Write-Host ('  owners:  {0}' -f $actualLine)
        Write-Error 'docs/SKILL-CATALOG.md is stale. Run scripts/Build-SkillCatalog.ps1 and commit the result.'
        exit 1
    }

    Write-Host ('Skill catalog is current: {0} bytes, identical after regeneration.' -f $expected.Length)
}
finally {
    if (Test-Path -LiteralPath $temporaryRoot) { Remove-Item -LiteralPath $temporaryRoot -Recurse -Force }
}
