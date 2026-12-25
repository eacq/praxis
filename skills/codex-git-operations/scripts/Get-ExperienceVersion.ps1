[CmdletBinding()]
param(
    [ValidateSet('Initialize', 'AutoFeature', 'AutoFix', 'PrivateRelease', 'PublicRelease')]
    [string]$Action = 'Initialize',
    [string]$PublicRepository = '',
    [string]$PrivateRepository = '',
    [string]$RepositoryRoot = (Get-Location).Path,
    [string]$CurrentVersion = '',
    [string[]]$PublicReleaseRows = @(),
    [string[]]$PrivateReleaseRows = @(),
    [switch]$UseProvidedReleaseRows,
    [string[]]$OccupiedVersions = @(),
    [switch]$UseProvidedOccupiedVersions
)

$ErrorActionPreference = 'Stop'
$series = & (Join-Path $PSScriptRoot 'Get-ExperienceVersionSeries.ps1') -RepositoryRoot $RepositoryRoot
$prefix = $series.prefix
$tagPattern = '^(?:private-)?' + [regex]::Escape($prefix) + 'v(?<first>\d+)\.(?<second>\d+)$'
$githubCommand = Join-Path $PSScriptRoot 'Invoke-GitHubNetworkCommand.ps1'
function Get-RepoFromRemote([string]$Remote) {
    $url = @(& git -C $RepositoryRoot remote get-url $Remote 2>$null)
    if ($LASTEXITCODE -ne 0 -or $url.Count -ne 1) { throw "Cannot derive GitHub repository from local '$Remote' remote." }
    $url = $url[0].Trim()
    $match = [regex]::Match($url, 'github\.com[:/](?<name>[^/]+/[^/.]+)')
    if (-not $match.Success) { throw "Cannot derive GitHub repository from local '$Remote' remote." }
    return $match.Groups['name'].Value
}
# A supplied release history is an offline input, including an explicitly empty history.
if (-not $UseProvidedReleaseRows -and $PublicReleaseRows.Count -eq 0 -and -not $PublicRepository) { $PublicRepository = Get-RepoFromRemote 'public' }
if (-not $UseProvidedReleaseRows -and $PrivateReleaseRows.Count -eq 0 -and -not $PrivateRepository) { $PrivateRepository = Get-RepoFromRemote 'origin' }
function Get-ReleaseParts([string]$Repository, [string[]]$ProvidedRows, [bool]$UseProvidedRows) {
    $rows = if ($UseProvidedRows -or $ProvidedRows.Count -gt 0) { @($ProvidedRows) } else { @(& $githubCommand -RepositoryRoot $RepositoryRoot -Tool gh release list --repo $Repository --limit 100 --json tagName --jq '.[].tagName') }
    if (-not $UseProvidedRows -and $ProvidedRows.Count -eq 0 -and $LASTEXITCODE -ne 0) { throw 'Release history lookup failed.' }
    $parts = @()
    foreach ($row in $rows) {
        # gh returns a tag per line. Offline fixtures also accept the previous table format.
        $fields = @($row.Trim() -split '\s+')
        $tag = if ($fields.Count -gt 1 -and $fields[-1] -match '^\d{4}-\d\d-\d\d') { $fields[-2] } else { $fields[0] }
        if ($tag -cmatch $tagPattern) { $parts += [pscustomobject]@{ First = [int]$Matches.first; Second = [int]$Matches.second } }
    }
    return @($parts | Sort-Object First, Second -Descending)
}
$public = @(Get-ReleaseParts $PublicRepository $PublicReleaseRows $UseProvidedReleaseRows)
$privateReleases = @(Get-ReleaseParts $PrivateRepository $PrivateReleaseRows $UseProvidedReleaseRows)
$publicFirst = if ($public.Count -gt 0) { $public[0].First } else { 1 }
$privateReleases = @($privateReleases | Where-Object { $_.First -eq $publicFirst })
$privateSecond = if ($privateReleases.Count -gt 0 -and $privateReleases[0].First -eq $publicFirst) { $privateReleases[0].Second } else { 0 }
if (-not $CurrentVersion) { $CurrentVersion = "$publicFirst.$privateSecond.0.0" }
if ($CurrentVersion -notmatch '^(?<first>\d+)\.(?<second>\d+)\.(?<third>\d+)\.(?<fourth>\d+)$') { throw "Current version must be four-part: $CurrentVersion" }
$current = [pscustomobject]@{ First = [int]$Matches.first; Second = [int]$Matches.second; Third = [int]$Matches.third; Fourth = [int]$Matches.fourth }

function Get-OccupiedFourPartVersions {
    $occupied = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($version in @($OccupiedVersions)) {
        if ([string]$version -match '^\d+\.\d+\.\d+\.\d+$') { [void]$occupied.Add([string]$version) }
    }
    if (-not $UseProvidedOccupiedVersions) {
        $releaseNoteRoot = Join-Path $RepositoryRoot 'docs\release-notes'
        if (Test-Path -LiteralPath $releaseNoteRoot -PathType Container) {
            foreach ($file in @(Get-ChildItem -LiteralPath $releaseNoteRoot -File -Filter "$($prefix)v*.md")) {
                if ($file.Name -cmatch ('^' + [regex]::Escape($prefix) + 'v(?<version>\d+\.\d+\.\d+\.\d+)\.md$')) { [void]$occupied.Add($Matches.version) }
            }
        }
        foreach ($tag in @(& git -C $RepositoryRoot tag --list "$($prefix)v*" "private-$($prefix)v*" 2>$null)) {
            if ([string]$tag -cmatch ('^(?:private-)?' + [regex]::Escape($prefix) + 'v(?<version>\d+\.\d+\.\d+\.\d+)$')) { [void]$occupied.Add($Matches.version) }
        }
    }
    return ,$occupied
}

$occupiedFourPartVersions = Get-OccupiedFourPartVersions
$skippedVersions = [Collections.Generic.List[string]]::new()
switch ($Action) {
    'Initialize' { $next = [pscustomobject]@{ First = $publicFirst; Second = $privateSecond; Third = 0; Fourth = 0 } }
    'AutoFeature' { $next = [pscustomobject]@{ First = $current.First; Second = $current.Second; Third = $current.Third + 1; Fourth = 0 } }
    'AutoFix' { $next = [pscustomobject]@{ First = $current.First; Second = $current.Second; Third = $current.Third; Fourth = $current.Fourth + 1 } }
    'PrivateRelease' { $next = [pscustomobject]@{ First = $publicFirst; Second = if ($privateReleases.Count -eq 0) { 0 } else { $privateSecond + 1 }; Third = 0; Fourth = 0 } }
    'PublicRelease' { $next = [pscustomobject]@{ First = if ($prefix -and $public.Count -eq 0) { 1 } else { $publicFirst + 1 }; Second = 0; Third = 0; Fourth = 0 } }
}
$candidateVersion = "$($next.First).$($next.Second).$($next.Third).$($next.Fourth)"
while ($Action -in @('AutoFeature','AutoFix') -and $occupiedFourPartVersions.Contains($candidateVersion)) {
    [void]$skippedVersions.Add($candidateVersion)
    if ($Action -eq 'AutoFeature') {
        $next.Third++
        $next.Fourth = 0
    } else {
        $next.Fourth++
    }
    $candidateVersion = "$($next.First).$($next.Second).$($next.Third).$($next.Fourth)"
}
[ordered]@{
    action = $Action
    public_release_component = $publicFirst
    private_release_component = $privateSecond
    auto_feature_component = $next.Third
    auto_fix_component = $next.Fourth
    version = $candidateVersion
    series = $series.name
    release_tag = "$($prefix)v$($next.First).$($next.Second)"
    occupied_version_collision_count = $skippedVersions.Count
    skipped_occupied_versions = @($skippedVersions)
} | ConvertTo-Json
