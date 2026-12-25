. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

function Initialize-ProbeRepository([string]$Directory) {
    & git -C $Directory init --quiet
    if ($LASTEXITCODE -ne 0) { throw 'Local repository creation failed' }
}

Test-Unit 'skills/codex-git-operations/scripts/Get-ExperienceVersionSeries.ps1' 'series' '旧仓库保持无前缀，按系列生成独立路径并拒绝非法配置' 'local' {
    param($file,$dir)
    $old = & $file -RepositoryRoot $dir
    Assert-Probe ($old.prefix -ceq '' -and $old.heading -ceq '') 'Preserve legacy layout'
    $path = Join-Path $dir 'config/experience-version-series.json'
    $null = Set-ProbeFile $path '{"schema_version":1,"series":"praxis"}'
    $active = & $file -RepositoryRoot $dir
    Assert-Probe ($active.prefix -ceq 'praxis-' -and $active.heading -ceq ' [praxis]') 'Use a distinct tag, file and changelog namespace'
    foreach ($sample in @('private','public','Praxis','../outside','')) {
        $null = Set-ProbeFile $path (@{schema_version=1;series=$sample} | ConvertTo-Json -Compress)
        Assert-ProbeError { & $file -RepositoryRoot $dir } 'Invalid experience version series' 'Invalid series identifier'
    }
    $null = Set-ProbeFile $path '{"schema_version":2,"series":"praxis"}'
    Assert-ProbeError { & $file -RepositoryRoot $dir } 'Invalid experience version series' 'Unknown schema'
}

Test-Unit 'skills/codex-git-operations/scripts/Get-ExperienceVersion.ps1' 'versions' '用离线历史跳过占用版本，拒绝不完整的四段版本号' 'local' {
    param($file,$dir)
    $call = @{RepositoryRoot=$dir;Action='AutoFix';UseProvidedReleaseRows=$true;UseProvidedOccupiedVersions=$true;OccupiedVersions=@('2.1.4.2','2.1.4.3')}
    $next = & $file @call -CurrentVersion '2.1.4.1' | ConvertFrom-Json
    Assert-Probe ($next.version -eq '2.1.4.4' -and $next.occupied_version_collision_count -eq 2) 'Skip two occupied versions'
    Assert-ProbeError { & $file @call -CurrentVersion '2.1.4' } 'four-part' 'Ambiguous version'
    $seriesFile = Set-ProbeFile (Join-Path $dir 'config/experience-version-series.json') '{"schema_version":1,"series":"praxis"}'
    $history = @{RepositoryRoot=$dir;UseProvidedReleaseRows=$true;UseProvidedOccupiedVersions=$true
                 PublicReleaseRows=@('v2.0','v1.0');PrivateReleaseRows=@('private-v2.1','private-v1.0')}
    $fresh = & $file @history -Action Initialize | ConvertFrom-Json
    Assert-Probe ($fresh.version -eq '1.0.0.0' -and $fresh.release_tag -eq 'praxis-v1.0') 'Independent baseline'
    $first = & $file @history -Action PublicRelease | ConvertFrom-Json
    Assert-Probe ($first.release_tag -eq 'praxis-v1.0') 'First public release preserves the series baseline'
    $history.PublicReleaseRows += 'praxis-v1.0'
    $history.PrivateReleaseRows += 'private-praxis-v1.0'
    $next = & $file @history -Action PrivateRelease | ConvertFrom-Json
    Assert-Probe ($next.version -eq '1.1.0.0' -and $next.release_tag -eq 'praxis-v1.1') 'Only matching release tags advance the series'
    $history.PublicReleaseRows += 'praxis-v2.0'
    $reset = & $file @history -Action PrivateRelease | ConvertFrom-Json
    Assert-Probe ($reset.version -eq '2.0.0.0') 'Private minor resets at a new public major'
    Initialize-ProbeRepository $dir
    $null = Set-ProbeFile (Join-Path $dir 'docs/release-notes/v1.0.0.1.md') 'archived'
    $history.UseProvidedOccupiedVersions = $false
    $fix = & $file @history -Action AutoFix -CurrentVersion '1.0.0.0' | ConvertFrom-Json
    Assert-Probe ($fix.version -eq '1.0.0.1') 'Legacy notes do not consume version numbers'
    $null = Set-ProbeFile (Join-Path $dir 'docs/release-notes/praxis-v1.0.0.1.md') 'current'
    $fix = & $file @history -Action AutoFix -CurrentVersion '1.0.0.0' | ConvertFrom-Json
    Assert-Probe ($fix.version -eq '1.0.0.2') 'Skip occupied notes in the active series'
    $null = Set-ProbeFile (Join-Path $dir 'config/experience-version-series.json') '{"schema_version":1,"series":"../bad"}'
    Assert-ProbeError { & $file @history } 'Invalid experience version series' 'Reject path fragments'
}

Test-Unit 'skills/codex-git-operations/scripts/Invoke-CodexGitWorkflow.ps1' 'staging' '临时仓库按字面路径暂存，保留中文和相似文件名' 'local' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    $name = '项目[2].txt'
    $other = '项目2.txt'
    $null = Set-ProbeFile (Join-Path $dir $name) 'selected'
    $null = Set-ProbeFile (Join-Path $dir $other) 'other'
    $select = @{RepositoryRoot=$dir;Action='Stage';Paths=@($name)}
    Assert-ProbeError { & $file @select } 'Apply' 'Requires explicit apply'
    $r = & $file -RepositoryRoot $dir -Action Inspect | ConvertFrom-Json
    Assert-Probe ($r.changed_paths -contains $name -and $r.changed_paths -contains $other) 'Unicode initial scope'
    $r = & $file @select -Apply | ConvertFrom-Json
    $staged = @(& git -C $dir -c core.quotepath=false diff --cached --name-only)
    Assert-Probe ($staged.Count -eq 1 -and $staged[0] -ceq $name -and $r.staged_paths[0] -ceq $name) 'Only literal name staged'
}

Test-Unit 'skills/codex-git-operations/scripts/Invoke-GitHubNetworkCommand.ps1' 'argument' '参数规范化只改变 gh 的 JSON 字段，不发起网络动作' 'local' {
    param($file,$dir)
    $opts = @{RepositoryRoot=$dir;NormalizeOnly=$true}
    $p = & $file @opts -Tool gh -Arguments @('repo','view','--json','name url','--jq','.name') | ConvertFrom-Json
    $q = & $file @opts -Tool git -Arguments @('show','a b.txt') | ConvertFrom-Json
    Assert-Probe ($p.arguments[3] -eq 'name,url' -and $p.arguments[5] -eq '.name') 'Normalize fields only'
    Assert-Probe ($q.arguments[1] -eq 'a b.txt' -and $q.arguments.Count -eq 2) 'Preserve spaces'
}

Test-Unit 'skills/codex-git-operations/scripts/Repair-CodexGitIndexLock.ps1' 'lock' '无锁、正在使用及非空锁分别判定，不删除锁文件' 'adapter' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    $state = @{active=$true}
    function Get-CimInstance { if ($state.active) { [pscustomobject]@{Name='git.exe'} } }
    $a = & $file -RepositoryRoot $dir | ConvertFrom-Json
    Assert-Probe ($a.result -eq 'no-lock') 'No lock'
    $lockPath = Set-ProbeFile (Join-Path $dir '.git/index.lock') ''
    [IO.File]::SetLastWriteTime($lockPath,(Get-Date).AddMinutes(-10))
    $b = & $file -RepositoryRoot $dir | ConvertFrom-Json
    Assert-Probe ($b.retained_reason -eq 'active-git-processes-present' -and -not $b.eligible) 'Active process'
    $state.active=$false
    $c = & $file -RepositoryRoot $dir | ConvertFrom-Json
    Assert-Probe ($c.eligible -and -not $c.repaired -and [IO.File]::Exists($lockPath)) 'Preview never deletes'
    [IO.File]::WriteAllText($lockPath,'state')
    $d = & $file -RepositoryRoot $dir | ConvertFrom-Json
    Assert-Probe ($d.retained_reason -eq 'lock-is-not-empty') 'Nonempty lock'
}

Test-Unit 'skills/codex-git-operations/scripts/Repair-CodexGitStatusNoise.ps1' 'noise' '保留真实变动，状态刷新和回退只选择含方括号的指定路径' 'local' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    foreach ($helper in 'Get-CodexGitChangedPaths.ps1','Initialize-CodexUtf8Boundary.ps1','Resolve-CodexRunRoot.ps1') {
        [void][IO.Directory]::CreateDirectory((Join-Path $dir 'scripts'))
        [IO.File]::Copy((Join-Path $script:repo "scripts/$helper"),(Join-Path $dir "scripts/$helper"))
    }
    $path = Set-ProbeFile (Join-Path $dir 'file.txt') 'first'
    & git -C $dir add -- 'file.txt'
    $index = & git -C $dir ls-files -s
    [IO.File]::AppendAllText($path,'-changed')
    $r = & $file -RepositoryRoot $dir -Apply | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'real-changes-retained' -and $r.real_change_count -ge 3 -and -not $r.refreshed_paths.Count) 'Real changes retained'
    Assert-Probe ((& git -C $dir ls-files -s) -ceq $index -and [IO.File]::ReadAllText($path) -eq 'first-changed') 'Index content unchanged'

    # Simulate a status-only entry which becomes a real edit during the refresh.
    $probe = @{ added=$false; restored=$false; name='临时[12].txt' }
    function git {
        $global:LASTEXITCODE = 0
        if ($args -contains 'ls-files') { return }
        if ($args -contains 'diff') {
            if ($probe.added -and $args -contains '--cached') { return $probe.name }
            return
        }
        if ($args -contains 'status') { return (' M ' + $probe.name + [char]0) }
        if ($args -notcontains '--literal-pathspecs') { throw 'Missing literal selection' }
        $list = @($args | Where-Object { $_ -like '--pathspec-from-file=*' })
        if ($list.Count -ne 1) { throw 'Expected one path list' }
        $selected = [IO.File]::ReadAllLines($list[0].Substring('--pathspec-from-file='.Length))
        if ($selected.Count -ne 1 -or $selected[0] -cne $probe.name) { throw 'Unexpected refresh target' }
        if ($args -contains 'add') { $probe.added=$true; return }
        if ($args -contains 'reset' -and $args -contains 'HEAD') { $probe.restored=$true; return }
        throw 'Unexpected Git operation'
    }
    Assert-ProbeError { & $file -RepositoryRoot $dir -Apply } 'was reverted' 'Edit exposed by refresh'
    Assert-Probe ($probe.added -and $probe.restored) 'Literal paths used during refresh and recovery'
}

Test-Unit 'skills/codex-git-operations/scripts/Repair-PublicReleaseSnapshotPrivacy.ps1' 'snapshot' '公开副本脱敏保留 BOM 和二进制，预览无写入' 'local' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    $path = Join-Path $dir 'note.md'
    [IO.File]::WriteAllText($path,'example/private',[Text.UTF8Encoding]::new($true))
    $binary = Set-ProbeFile (Join-Path $dir 'file.bin') ("example/private" + [char]0)
    & git -C $dir add -- 'note.md' 'file.bin'
    $before = Get-ProbeHash $path
    $other = Get-ProbeHash $binary
    $opts = @{RepositoryRoot=$dir;PrivateRepositoryName='example/private';PublicRepositoryName='example/public'}
    $plan = & $file @opts | ConvertFrom-Json
    Assert-Probe ($plan.changed_count -eq 1 -and (Get-ProbeHash $path) -eq $before) 'Read-only preview'
    $null = & $file @opts -Apply
    Assert-Probe ([IO.File]::ReadAllText($path) -ceq 'example/public' -and (Get-ProbeHash $binary) -eq $other) 'Only intended text'
    Assert-Probe ([IO.File]::ReadAllBytes($path)[0] -eq 239) 'Preserve byte order marker'
}

Test-Unit 'skills/codex-git-operations/scripts/Resolve-ExperienceReleasePathSet.ps1' 'scope' '发布范围识别中文路径和未选择项，拒绝跨根路径' 'local' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    $null = Set-ProbeFile (Join-Path $dir '方案.md') 'draft'
    $null = Set-ProbeFile (Join-Path $dir 'other.txt') 'unselected'
    & git -C $dir add -- '方案.md'
    $a = & $file -RepositoryRoot $dir -Paths @('方案.md') | ConvertFrom-Json
    Assert-Probe ($a.has_commit_paths -and $a.commit_paths -contains '方案.md' -and -not $a.complete -and $a.unselected_paths.Count -eq 1) 'Chinese name retained'
    $b = & $file -RepositoryRoot $dir -Paths @('方案.md') -GeneratedPaths @('other.txt') | ConvertFrom-Json
    Assert-Probe ($b.complete -and $b.commit_paths.Count -eq 2) 'Include generated file'
    Assert-ProbeError { & $file -RepositoryRoot $dir -Paths @('../elsewhere') } 'invalid|relative' 'Outside root'
}

Test-Unit 'skills/codex-git-operations/scripts/Resolve-LocalReleaseTagCollision.ps1' 'tag' '没有本地标签不做改动，非法引用提前拒绝' 'local' {
    param($file,$dir)
    Initialize-ProbeRepository $dir
    $r = & $file -RepositoryRoot $dir -Tag 'v1.2' | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'no-local-tag-collision') 'No local tag'
    Assert-ProbeError { & $file -RepositoryRoot $dir -Tag 'not..a-ref' } 'Invalid release tag' 'Bad ref'
}

Test-Unit 'skills/codex-git-operations/scripts/Resume-ExperienceReleasePublication.ps1' 'publish' '恢复发布的预览只核验本地版本，禁止访问远端或声称已发布' 'adapter' {
    param($file,$dir)
    $call = @{RepositoryRoot=$dir;Mode='Private';Version='2.3.4.5';Tag='v2.3'}
    $null = Set-ProbeFile (Join-Path $dir 'VERSION') '2.3.4.5'
    Assert-ProbeError { & $file @call } 'Release note is missing' 'Notes required'
    $null = Set-ProbeFile (Join-Path $dir 'docs/release-notes/v2.3.4.5.md') 'test'
    function git {
        $global:LASTEXITCODE = 0
        if ($args -contains 'rev-parse') { return 'abcdef0' }
        if ($args -contains 'status' -or $args -contains 'check-ref-format') { return }
        throw 'Unexpected remote or mutation'
    }
    function gh { throw 'Unexpected client' }
    $r = & $file @call | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'release-publication-plan' -and -not $r.applied -and $r.remote_verification -eq 'not-run') 'Offline preview'
    $null = Set-ProbeFile (Join-Path $dir 'VERSION') '1.0.0.0'
    Assert-ProbeError { & $file @call } 'Version mismatch' 'Stale version'
}

Test-Unit 'skills/codex-git-operations/scripts/Test-CodexScopedProxyIsolation.ps1' 'network' '代理诊断跳过联网，分开活动与残留连接并隐藏认证字段' 'adapter' {
    param($file,$dir)
    $proxySample = 'http' + '://user:synthetic@example.invalid:80'
    function Get-ItemProperty { [pscustomobject]@{ProxyEnable=0;ProxyServer=$proxySample} }
    function Get-NetAdapter {}
    function Get-Process { [pscustomobject]@{Id=22;ProcessName='fixture';Path='fixture'} }
    function Get-NetTCPConnection {
        param($OwningProcess)
        if ($OwningProcess) {
            foreach ($state in 'Established','CloseWait') {
                [pscustomobject]@{RemoteAddress='127.0.0.1';RemotePort=7892;State=$state}
            }
        }
    }
    function curl.exe { throw 'Unexpected request' }
    $env:HTTPS_PROXY=$proxySample
    try { $text = & $file -RepositoryRoot $dir -GameProcessPattern 'fixture' -SkipNetwork }
    finally { [Environment]::SetEnvironmentVariable('HTTPS_PROXY',$null,'Process') }
    $r = $text | ConvertFrom-Json
    Assert-Probe (-not $r.network_probes.Count -and $r.game_proxy_summary[0].active_local_proxy_connections -eq 1 -and $r.game_proxy_summary[0].stale_local_proxy_connections -eq 1) 'No external probes'
    Assert-Probe ($text -notmatch 'synthetic') 'No proxy user information'
}

Complete-Probes $PSCommandPath
