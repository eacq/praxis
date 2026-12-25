[CmdletBinding(DefaultParameterSetName='PathsOnly')]
param(
    [Parameter(Mandatory, Position=0)]
    [string]$RepositoryRoot,
    [Parameter(ParameterSetName='Summary')]
    [switch]$Summary,
    [Parameter(ParameterSetName='Summary')]
    [string[]]$Paths = @(),
    [Parameter(ParameterSetName='Summary')]
    [switch]$TrackedOnly
)

$ErrorActionPreference = 'Stop'
if ($PSCmdlet.ParameterSetName -eq 'Summary' -and -not $Summary) { throw 'Specify -Summary when filtering Git status.' }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).ProviderPath
$utf8Boundary = Join-Path $PSScriptRoot 'Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary }

function ConvertTo-GitLiteralPath([string]$Path) {
    $p = $Path.Replace('\', '/')
    if (-not $p -or [IO.Path]::IsPathRooted($p) -or $p -match '(^|/)\.{1,2}(/|$)|//|/$|[\x00\r\n]' -or $p.StartsWith(':')) {
        throw 'Expected a literal repository-relative file path.'
    }
    return $p
}

$arguments = @('--no-optional-locks', '-C', $root)
$options = @('status', '--porcelain=v1', '-z', '--untracked-files=all')
if ($Summary) {
    $top = @(& git @arguments rev-parse --show-toplevel)
    if ($LASTEXITCODE -ne 0 -or $top.Count -ne 1 -or -not $top[0]) { throw 'Unable to resolve Git root.' }
    if ([IO.Path]::GetFullPath($top[0]).TrimEnd('\','/') -ne $root.TrimEnd('\','/')) { throw 'Git repository root mismatch.' }
    $wanted = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($p in $Paths) { [void]$wanted.Add((ConvertTo-GitLiteralPath $p)) }
    $missing = [Collections.Generic.HashSet[string]]::new($wanted, [StringComparer]::Ordinal)
    $selected = [Collections.Generic.List[object]]::new()
    $counts = [ordered]@{ total=0; staged=0; unstaged=0; untracked=0; conflicts=0 }
    $otherStaged = $otherConflicts = 0
    $options += '--branch'
    if ($TrackedOnly) {
        $options[3] = '--untracked-files=no'
        $counts.untracked = $null
    }
}

# Keep NUL record boundaries. A split native line must never create a different filename.
$lines = @(& git @arguments @options)
if ($LASTEXITCODE -ne 0) { throw 'Unable to read Git status.' }
if ($lines.Count -gt 1) { throw 'Unsupported line break in Git status.' }
# A clean tree emits no path record. Casting an empty pipeline can still yield null.
$raw = if ($lines.Count) { [string]$lines[0] } else { '' }
$records = $raw.Split([char]0)
if ($records[-1].Length) { throw 'Incomplete NUL-terminated Git status.' }
$changed = [Collections.Generic.List[string]]::new()
$index = 0
if ($Summary) {
    if ($records[0] -notmatch '^## .+') { throw 'Missing Git branch status.' }
    $branch = $records[0].Substring(3)
    $index++
}
while ($index -lt $records.Length - 1) {
    $row = $records[$index++]
    if ($row -notmatch '^(?:\?\?|[ MADRCUT][ MADRCUT]) .' -or $row.StartsWith('  ')) { throw 'Unexpected Git porcelain record.' }
    $xy = $row.Substring(0,2)
    if ($xy.Contains('U') -and $xy -notin @('AU','UD','UA','DU','UU')) { throw 'Unexpected unmerged Git status.' }
    $path = ConvertTo-GitLiteralPath $row.Substring(3)
    $from = $null
    if ($xy -match '[RC]') {
        if ($index -ge $records.Length - 1) { throw 'Missing original Git path.' }
        $from = ConvertTo-GitLiteralPath $records[$index++]
    }
    if (-not $Summary) { $changed.Add($path); continue }

    $matched = $wanted.Contains($path) -or ($from -and $wanted.Contains($from))
    $counts.total++
    if ($xy -eq '??') {
        if ($TrackedOnly) { throw 'Unexpected untracked record in a tracked-only view.' }
        $counts.untracked++
    } elseif ($xy -in @('DD','AU','UD','UA','DU','AA','UU')) {
        $counts.conflicts++
        if (-not $matched) { $otherConflicts++ }
    } else {
        if ($xy[0] -ne ' ') {
            $counts.staged++
            if (-not $matched) { $otherStaged++ }
        }
        if ($xy[1] -ne ' ') { $counts.unstaged++ }
    }
    if ($matched) {
        [void]$missing.Remove($path)
        if ($from) { [void]$missing.Remove($from) }
        $selected.Add([pscustomobject]@{ xy=$xy; path=$path; original_path=$from })
    }
}
if (-not $Summary) { $changed | Sort-Object -Unique; return }
[pscustomobject]@{
    root=$root
    branch_status=$branch
    tracked_only=[bool]$TrackedOnly
    counts=[pscustomobject]$counts
    other_staged=$otherStaged
    other_conflicts=$otherConflicts
    selected=$selected.ToArray()
    unmatched=@($missing)
    omitted=$counts.total-$selected.Count
    expand=if ($TrackedOnly) {
        'Untracked files not checked. Repeat -Summary without -TrackedOnly before claiming a clean tree. Use -Paths for exact files.'
    } else {
        'Use -Summary -Paths <exact repo-relative files> for XY, or omit all switches for changed paths. Verify the full staged diff before commit.'
    }
}
