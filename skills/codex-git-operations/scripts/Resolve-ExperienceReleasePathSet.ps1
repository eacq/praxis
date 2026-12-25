[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Get-Location).Path,
    [string[]]$Paths = @(),
    [string[]]$GeneratedPaths = @()
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Normalize-RepoPath([string]$Path) {
    $relative = $Path.Replace('\','/') -replace '^\./',''
    if (-not $relative -or [IO.Path]::IsPathRooted($Path) -or $relative -match '(^|/)\.\.(/|$)|[\x00-\x1F]') {
        throw 'Invalid repository-relative path.'
    }
    return $relative
}

$scope = @($Paths + $GeneratedPaths |
    Where-Object { $_ } |
    ForEach-Object { Normalize-RepoPath $_ } |
    Sort-Object -Unique)

$changed = @(@(
    & git -C $root -c core.quotePath=false diff --no-renames --name-only
    if ($LASTEXITCODE) { throw "Working tree inventory failed." }
    & git -C $root -c core.quotePath=false diff --cached --no-renames --name-only
    if ($LASTEXITCODE) { throw "Staged inventory failed." }
    & git -C $root -c core.quotePath=false ls-files --others --exclude-standard
    if ($LASTEXITCODE) { throw "Untracked inventory failed." }
) | Where-Object { $_ } | ForEach-Object { Normalize-RepoPath $_ } | Sort-Object -Unique)

$unselected = @($changed | Where-Object { $_ -notin $scope })
$commitPaths = @($changed | Where-Object { $_ -in $scope })

[ordered]@{
    all_paths = $scope
    all_changed = $changed
    unselected_paths = $unselected
    commit_paths = $commitPaths
    complete = $unselected.Count -eq 0
    has_commit_paths = $commitPaths.Count -gt 0
} | ConvertTo-Json -Depth 5
