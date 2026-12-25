. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

Test-Unit 'skills/codex-self-evolution/subskills/resource-economy/Invoke-TaskResourceCloseout.ps1' 'resources' '只在临时目录回读任务用时，跳过的采样不能冒充实测' 'local' {
    param($file,$dir)
    $opts = @{ProjectRoot=$dir;TaskId='local';Isolated=$true;SkipTokenUsage=$true;SkipCodexRolloutDiscovery=$true;SkipStorageSampling=$true;SkipProcessSampling=$true}
    $preview = & $file @opts | ConvertFrom-Json
    Assert-Probe ($preview.apply_required -and -not [IO.File]::Exists($preview.ledger_path)) 'No preview write'
    Assert-ProbeError { & $file @opts -OutputRoot (Split-Path $dir) } 'inside ProjectRoot' 'Output scope'
    $start = [datetime]::UtcNow.AddMinutes(-1)
    $r = & $file @opts -TaskStartedAt $start -TaskCompletedAt $start.AddSeconds(23) -Apply | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'persisted' -and $r.measurement.time.seconds -eq 23 -and (Get-ProbeHash $r.hint_path) -eq (Get-ProbeHash $r.latest_hint_path)) 'Actual interval and identical copies'
    Assert-Probe ($r.measurement.tokens.status -eq 'not-measured' -and $r.measurement.storage.status -eq 'not-measured' -and $r.measurement.memory.status -eq 'not-measured') 'Skipped measurements'
}

Test-Unit 'skills/codex-self-evolution/subskills/resource-economy/Start-TaskTiming.ps1' 'start' '同一任务保留首次起点，默认任务和当前指针不能串用其他任务' 'local' {
    param($file,$dir)
    $opt = @{ProjectRoot=$dir;TaskId='fixture'}
    $r = & $file @opt -NoWrite | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'ready' -and -not [IO.File]::Exists($r.would_write_path)) 'No write'
    $a = & $file @opt | ConvertFrom-Json
    $h = Get-ProbeHash $a.path
    $b = & $file @opt | ConvertFrom-Json
    Assert-Probe ($b.status -eq 'already-started' -and (Get-ProbeHash $a.path) -eq $h) 'Keep first clock'
    $c = & $file -ProjectRoot $dir | ConvertFrom-Json
    Assert-Probe ($c.status -eq 'started' -and $c.path -ne $c.current_pointer_path -and ([IO.File]::ReadAllText($c.path)|ConvertFrom-Json).task_id -eq 'current') 'Pointer is not a task'
    Assert-ProbeError { & $file @opt -TimingDir (Split-Path $dir) } 'inside' 'Timing scope'
}

Test-Unit 'skills/codex-skill-portability/scripts/Initialize-PortableSkillConfig.ps1' 'profile' '跳过提供商时保留空配置，不收集密钥，已有配置不覆盖' 'local' {
    param($file,$dir)
    $call = @{ConfigRoot=(Join-Path $dir 'profile');NonInteractive=$true}
    $null = & $file @call
    $p = Join-Path $call.ConfigRoot 'portable-skill.json'
    $profile = [IO.File]::ReadAllText($p) | ConvertFrom-Json
    Assert-Probe (-not $profile.provider.display_name -and $profile.provider.auth_preference -eq 'skip' -and -not $profile.provider.api_key_environment_variable) 'Skip remains unconfigured'
    $null = Set-ProbeFile $p '{"local":"fixture"}'
    $null = & $file @call
    Assert-Probe ([IO.File]::ReadAllText($p) -ceq '{"local":"fixture"}') 'Prior choices retained'
}

Test-Unit 'skills/codex-skill-portability/scripts/Test-SkillPortability.ps1' 'portability' '可移植性报告只给出类别和位置，不回显值或覆盖输入' 'local' {
    param($file,$dir)
    $path = Set-ProbeFile (Join-Path $dir 'SKILL.md') 'DEMO_API_KEY=value-fixture https://example.invalid/scope'
    $hash = Get-ProbeHash $path
    $text = & $file -SkillPath $dir
    $a = $text | ConvertFrom-Json
    Assert-Probe ($a.finding_count -eq 2 -and 'credential_variable' -in $a.findings.category -and 'endpoint' -in $a.findings.category) 'Location signatures'
    Assert-Probe ($text -notmatch 'value-fixture|example.invalid') 'No values'
    Assert-ProbeError { & $file -SkillPath $dir -OutputPath $path } 'source|input|overwrite|exists' 'Input protected'
    Assert-Probe ((Get-ProbeHash $path) -eq $hash) 'Original bytes'
}

Test-Unit 'skills/codex-task-execution/subskills/imported-codex-home/screenshot/upstream/scripts/take_screenshot.ps1' 'screenshot' '截屏预览不读取屏幕或创建路径，提前拒绝无效格式和区域' 'local' {
    param($file,$dir)
    $path = Join-Path $dir 'preview/test.png'
    $a = & $file -Path $path -Region '-20,10,200,300' -DryRun | ConvertFrom-Json
    Assert-Probe (-not $a.native_capture_started -and -not $a.file_written -and -not [IO.Directory]::Exists((Split-Path $path))) 'No native capture'
    Assert-ProbeError { & $file -Path $path -Region '1,2,0,0' -DryRun } 'positive' 'Dimensions'
    Assert-ProbeError { & $file -Path $path -Format 'invalid' -DryRun } 'format' 'Format'
}

Test-Unit 'skills/codex-text-style/scripts/New-AcademicResearchManifest.ps1' 'research' '研究计划保留来源和未核实状态，显式输出拒绝覆盖' 'local' {
    param($file,$dir)
    function Get-Date { [datetime]::Parse('2026-01-04T01:02:03Z') }
    $opts = @{ProjectRoot=$dir;Mode='EvidenceSynthesis';Goal='结构核对';Source=@('a','b');Deliverable=@('draft.md')}
    $path = & $file @opts
    $a = [IO.File]::ReadAllText($path) | ConvertFrom-Json
    Assert-Probe ($a.status -eq 'planned' -and $a.sources.Count -eq 2 -and 'pending' -in $a.evidence_contract.allowed_statuses -and $a.evidence_contract.requires_source_locator) 'Evidence boundary'
    Assert-ProbeError { & $file @opts -OutputPath $path } 'exists' 'No overwrite'
    $other = & $file @opts
    Assert-Probe ($other -ne $path -and [IO.File]::Exists($path)) 'Independent plans'
}

Test-Unit 'skills/codex-tool-installation/scripts/install_software.ps1' 'software' '软件安装模拟不能把旧程序当作本次产物，版本和目录参数分别核验' 'adapter' {
    param($file,$dir)
    $env:SOFTWARE_ARCHIVE_ROOT=Join-Path $dir 'archives'
    $env:SOFTWARE_INSTALL_ROOT=Join-Path $dir 'apps'
    $opts = @{ProductName='Example Local';PackageId='Example.Local';Version='1.2.3'}
    $state = @{write=$false;calls=0}
    function winget {
        $state.calls++
        if ('--version' -notin $args -or '1.2.3' -notin $args) { throw 'Missing version' }
        if ('install' -in $args -and $state.write) {
            $target = $args[[Array]::IndexOf($args,'--location')+1]
            if (-not $target.StartsWith($env:SOFTWARE_INSTALL_ROOT)) { throw 'Wrong target' }
            [IO.File]::WriteAllText((Join-Path $target 'test.exe'),'placeholder')
        }
        $global:LASTEXITCODE=0
    }
    try {
        $r = & $file @opts | ConvertFrom-Json
        Assert-Probe (-not $r.execute -and $state.calls -eq 0 -and -not [IO.Directory]::Exists($r.install_directory)) 'Preview only'
        $old = Set-ProbeFile (Join-Path $r.install_directory 'old.exe') 'old'
        Assert-ProbeError { & $file @opts -Execute -Confirm:$false } 'unchanged|no new|verification|no executable' 'Stale file'
        $state.write=$true
        $null = & $file @opts -Execute -Confirm:$false
        $record = [IO.File]::ReadAllText((Join-Path $env:SOFTWARE_ARCHIVE_ROOT '_records/Example-Local.json')) | ConvertFrom-Json
        Assert-Probe ($record.location_verified -and $record.version_requested -eq '1.2.3' -and $state.calls -eq 4 -and [IO.File]::ReadAllText($old) -eq 'old') 'Mock install readback'
    } finally {
        foreach ($key in 'SOFTWARE_ARCHIVE_ROOT','SOFTWARE_INSTALL_ROOT') { [Environment]::SetEnvironmentVariable($key,$null,'Process') }
    }
}

Complete-Probes $PSCommandPath
