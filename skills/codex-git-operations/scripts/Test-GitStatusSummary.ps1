[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).ProviderPath
$script = Join-Path $root 'scripts\Get-CodexGitChangedPaths.ps1'
$fixture = @{ root=$root; branch='HEAD (no branch)'; body=''; rootCode=0; statusCode=0; calls=0 }
function Invoke-MockedStatusGit {
    if ($args[0] -ne '--no-optional-locks' -or $args[1] -ne '-C' -or $args[2] -ne $root) { throw 'Unexpected Git invocation.' }
    if ($args[3] -eq 'rev-parse' -and $args[4] -eq '--show-toplevel') {
        Set-Variable -Name LASTEXITCODE -Value $fixture.rootCode -Scope 1
        return $fixture.root
    }
    if ($args[3] -ne 'status' -or $args -notcontains '--porcelain=v1' -or $args -notcontains '-z') { throw 'Expected only read-only status.' }
    $fixture.calls++
    $fixture.tracked = ($args -contains '--untracked-files=no')
    Set-Variable -Name LASTEXITCODE -Value $fixture.statusCode -Scope 1
    if ($args -contains '--branch') { return "## $($fixture.branch)`0$($fixture.body)" }
    return $fixture.body
}
Set-Alias -Name git -Value Invoke-MockedStatusGit -Scope Local
function Confirm-StatusRejection([hashtable]$Options, [string]$Reason) {
    try { $null = & $script -RepositoryRoot $root @Options }
    catch { if ($_.Exception.Message -match $Reason) { return }; throw }
    throw "Expected rejection $Reason."
}

$unicode = [string][char]0x4E2D + [char]0x6587
$fixture.body = "M  outside`0MM both`0 D gone`0?? $unicode file`0R  new path`0a/[old]`0 C copied`0origin`0"
foreach ($pair in @('UU','AA','DD','UD','DU','AU','UA')) { $fixture.body += "$pair $pair`0" }
$out = & $script -RepositoryRoot $root -Summary -Paths @('both','a\[old]','UU',"$unicode file",'BOTH','*.ps1')
if ($fixture.calls -ne 1 -or $fixture.tracked -or $out.counts.total -ne 13 -or $out.counts.staged -ne 3 -or $out.counts.unstaged -ne 3 -or $out.counts.conflicts -ne 7 -or $out.counts.untracked -ne 1) { throw 'Inconsistent XY counts.' }
if ($out.selected.Count -ne 4 -or $out.omitted -ne 9 -or $out.other_staged -ne 1 -or $out.other_conflicts -ne 6 -or $out.unmatched.Count -ne 2) { throw 'Selection lost a boundary.' }
if ($out.selected[2].original_path -cne 'a/[old]' -or $out.selected[2].path -cne 'new path' -or $out.selected[1].path -cne "$unicode file" -or $out.branch_status -ne $fixture.branch) { throw 'Lost a literal path or branch.' }
if (($out | ConvertTo-Json -Depth 5) -match 'outside|origin"|copied') { throw 'A hidden row was exposed.' }
$old = @(& $script $root)
if ($old.Count -ne 13 -or $old -notcontains 'copied' -or $old -contains 'origin' -or $old -contains 'a/[old]' -or $old -notcontains 'new path') { throw 'Legacy path output changed.' }
$fixture.body = ''
$fixture.branch = 'No commits yet on main'
$clean = & $script $root -Summary -TrackedOnly
if (-not $fixture.tracked -or $clean.counts.total -or $null -ne $clean.counts.untracked -or $clean.expand -notmatch 'not checked' -or $clean.omitted -or $clean.selected.Count -or $clean.branch_status -ne $fixture.branch -or @(& $script $root).Count) { throw 'Empty status changed.' }

foreach ($bad in @('../bad','x/../y','x//y','./file','x/','/root',':(glob)foo')) {
    Confirm-StatusRejection @{Summary=$true;Paths=@($bad)} 'repository-relative'
}
Confirm-StatusRejection @{Paths=@('x')} 'Specify -Summary'
$fixture.rootCode = 1
Confirm-StatusRejection @{Summary=$true} 'resolve Git root'
$fixture.rootCode = 0
$fixture.root = Join-Path $root 'other'
Confirm-StatusRejection @{Summary=$true} 'root mismatch'
$fixture.root = $root
$fixture.statusCode = 1
Confirm-StatusRejection @{Summary=$true} 'read Git status'
$fixture.statusCode = 0
foreach ($bad in @("R  no-source`0","MM missing-end","Z  bad`0","U  bad`0","M  ../escape`0","R  dest`0../bad`0")) {
    $fixture.body = $bad
    Confirm-StatusRejection @{Summary=$true} 'Git path|NUL-terminated|porcelain record|unmerged|repository-relative'
}
Write-Output 'Git status summary tests passed.'
