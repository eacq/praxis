. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

Test-Unit 'skills/codex-image-workflow/scripts/cleanup_quarantine.ps1' 'quarantine' '隔离清理仅预览到期且经摘要验证的批次，保留外来和修改过的文件' 'adapter' {
    param($file,$dir)
    function Remove-Item { throw 'Unexpected deletion' }
    $q = Join-Path $dir 'quarantine'
    $name = '20260102T123456000000Z'
    $batch = Join-Path $q $name
    $path = Set-ProbeFile (Join-Path $batch 'sample.png') 'fixture'
    $other = Set-ProbeFile (Join-Path $q 'unrelated/keep.txt') 'other'
    $receipt = @{provider='bilibili-article-cover';status='committed';created_at=$name;entries=@(@{source='sample.png';sha256=(Get-ProbeHash $path)})}
    $null = Set-ProbeFile (Join-Path $batch '.migration.json') ($receipt | ConvertTo-Json -Depth 6)
    Assert-ProbeError { & $file -QuarantineRoot $q -RetentionDays -1 } 'RetentionDays' 'Invalid retention'
    $fresh = @(& $file -QuarantineRoot $q)
    Assert-Probe ($fresh.Count -eq 0) 'Fresh batch retained'
    $old = (Get-Date).AddDays(-10)
    foreach ($x in Get-ChildItem -LiteralPath $q -Force -Recurse) { $x.LastWriteTime = $old }
    $a = @(& $file -QuarantineRoot $q)
    Assert-Probe ($a.Count -eq 1 -and $a[0].candidate -eq $name -and -not $a[0].applied) 'Eligible batch only'
    $null = & $file -QuarantineRoot $q -Apply -WhatIf
    [IO.File]::AppendAllText($path,'later')
    [IO.File]::SetLastWriteTime($path,$old)
    Assert-Probe (@(& $file -QuarantineRoot $q).Count -eq 0 -and [IO.File]::Exists($other)) 'Changed bytes protected'
}

Test-Unit 'skills/codex-image-workflow/scripts/configure_bilibili_credentials.ps1' 'consent' '凭据入口拒绝未确认和空输入，未读取任何真实值' 'adapter' {
    param($file,$dir)
    $state = @{reply='no'}
    function Read-Host {
        param([string]$Prompt,[switch]$AsSecureString)
        if ($AsSecureString) { return [Security.SecureString]::new() }
        return $state.reply
    }
    $opts = @{CredentialPath=(Join-Path $dir 'private.json');StatePath=(Join-Path $dir 'state.json')}
    Assert-ProbeError { & $file @opts } 'Refresh' 'Refusal'
    $state.reply='YES'
    Assert-ProbeError { & $file @opts } 'both' 'No empty values'
    Assert-Probe (-not [IO.File]::Exists($opts.CredentialPath) -and -not [IO.File]::Exists($opts.StatePath)) 'No changes'
}

Test-Unit 'skills/codex-image-workflow/scripts/run_bilibili_migration.ps1' 'retention' '迁移预览及执行均保留原件，独立删除开关和错误分支恢复进程环境' 'adapter' {
    param($file,$dir)
    $state = @{calls=0;fail=$false}
    function Invoke-ProbeMigration {
        $state.calls++
        $state.arguments = @($args)
        $global:LASTEXITCODE = if ($state.fail) { 1 } else { 0 }
    }
    function ConvertTo-SecureString {
        $s = [Security.SecureString]::new()
        $s.AppendChar('x')
        return $s
    }
    $env:CODEX_PYTHON='Invoke-ProbeMigration'
    $env:BILIBILI_IMAGE_COOKIE='fixture'
    $cfg = Set-ProbeFile (Join-Path $dir 'local.json') '{"bili_jct_dpapi":"abc","sessdata_dpapi":"def"}'
    $ok = Set-ProbeFile (Join-Path $dir 'state.json') '{"rotation_confirmed":true}'
    $opts = @{Root=$dir;CredentialPath=$cfg;StatePath=$ok}
    try {
        $null = & $file @opts
        Assert-Probe ('--apply' -notin $state.arguments) 'Preview'
        Assert-ProbeError { & $file @opts -DeleteLocal } 'requires' 'Separate deletion decision'
        $null = & $file @opts -Apply
        Assert-Probe ('--apply' -in $state.arguments -and '--delete-local' -notin $state.arguments -and $env:BILIBILI_IMAGE_COOKIE -eq 'fixture') 'Keep by default'
        $state.fail=$true
        Assert-ProbeError { & $file @opts -Apply -DeleteLocal } 'migration failed' 'Simulated failure'
        Assert-Probe ('--delete-local' -in $state.arguments -and $env:BILIBILI_IMAGE_COOKIE -eq 'fixture') 'Restore previous value'
    } finally {
        [Environment]::SetEnvironmentVariable('CODEX_PYTHON',$null,'Process')
        [Environment]::SetEnvironmentVariable('BILIBILI_IMAGE_COOKIE',$null,'Process')
    }
}

Test-Unit 'skills/codex-image-workflow/subskills/figure-optimization/scripts/Validate-ScientificFigureSource.ps1' 'figures' '图表代码检查识别跨语言混用和缺少可编辑输出，不运行绘图' 'local' {
    param($file,$dir)
    $a = Set-ProbeFile (Join-Path $dir 'fixture.py') "plt.savefig('example.png')"
    $r = & $file -Path $a -Json | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'passed' -and 'png-only-export' -in $r.findings.code) 'Raster-only warning'
    $r = & $file -Path $a -Json -Strict | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'failed') 'Strict mode rejects warnings'
    $null = Set-ProbeFile $a 'library(ggplot2)'
    $r = & $file -Path $a -Json | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'failed' -and 'cross-backend-r-in-python' -in $r.findings.code) 'Wrong language'
}

Test-Unit 'skills/codex-image-workflow/subskills/visual-design-agent/scripts/Invoke-UiUxProMaxDesignSystem.ps1' 'design' '设计系统按本次产物回读，只存在旧文件时拒绝成功' 'adapter' {
    param($file,$dir)
    $out = Join-Path $dir 'out'
    $call = @{Query='fixture';SourceRoot=$dir;OutputRoot=$out;ProjectName='probe'}
    $outputFile = [IO.Path]::GetFullPath((Join-Path $out 'design-system/probe/MASTER.md'))
    if (-not $outputFile.StartsWith(($dir + [IO.Path]::DirectorySeparatorChar),[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Invalid simulated output'
    }
    $state = @{write=$false;target=$outputFile}
    function git { $global:LASTEXITCODE=0; '0123456' }
    function python {
        $global:LASTEXITCODE=0
        if ($state.write) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($state.target))
            [IO.File]::WriteAllText($state.target,'current')
        }
    }
    Assert-ProbeError { & $file @call } 'source is unavailable' 'Missing generator'
    $null = Set-ProbeFile (Join-Path $dir 'src/ui-ux-pro-max/scripts/search.py') 'fixture'
    $null = Set-ProbeFile (Join-Path $out 'design-system/other/MASTER.md') 'old'
    Assert-ProbeError { & $file @call } 'MASTER.md' 'Stale result rejected'
    $state.write=$true
    $r = & $file @call | ConvertFrom-Json
    Assert-Probe ([IO.File]::ReadAllText($r.master) -eq 'current' -and $r.design_dials.motion -eq 2) 'Fresh output'
}


Test-Unit 'skills/codex-knowledge-system/scripts/install_obsidian_plugins.ps1' 'plugins' '插件只用模拟下载，摘要不匹配时保留全部已安装版本' 'adapter' {
    param($file,$dir)
    $state = @{calls=0;bad=$true}
    function Invoke-WebRequest {
        param($Uri,$OutFile)
        $state.calls++
        if (-not $OutFile.StartsWith($dir)) { throw 'Unexpected output path' }
        $bytes = if ($state.bad -and $state.calls -eq 4) { 'broken' } else { 'expected' }
        [IO.File]::WriteAllText($OutFile,$bytes)
    }
    $plan = & $file -Vault $dir | ConvertFrom-Json
    Assert-Probe ($plan.mode -eq 'preview' -and $plan.plugins.Count -eq 3 -and -not $state.calls -and -not [IO.Directory]::Exists((Join-Path $dir '.obsidian'))) 'No network or installation'
    $manifest = @{}
    $digest = Get-ProbeHash (Set-ProbeFile (Join-Path $dir 'fixture.txt') 'expected')
    $paths = @(foreach ($plugin in $plan.plugins) {
        $hashes = @{}
        foreach ($url in $plugin.urls) {
            $leaf = ($url -split '/')[-1]
            $hashes[$leaf]=$digest
            Set-ProbeFile (Join-Path $plugin.target $leaf) 'original'
        }
        $manifest[$plugin.id] = @{sha256=$hashes}
    })
    $null = Set-ProbeFile (Join-Path $dir '.obsidian/plugin-manifest.json') ($manifest|ConvertTo-Json -Depth 6)
    Assert-ProbeError { & $file -Vault $dir -Execute -Confirm:$false } 'hash mismatch' 'Corruption rejected'
    Assert-Probe (-not @($paths|Where-Object { [IO.File]::ReadAllText($_) -ne 'original' }).Count) 'No partial installation'
    $state.bad=$false
    $lock = [IO.File]::Open($paths[4],'Open','Read','Read')
    try { Assert-ProbeError { & $file -Vault $dir -Execute -Confirm:$false } 'Replace|in use|access|process|占用|使用' 'Locked destination' }
    finally { $lock.Dispose() }
    Assert-Probe (-not @($paths|Where-Object { [IO.File]::ReadAllText($_) -ne 'original' }).Count) 'Replacement rollback'
    $result = & $file -Vault $dir -Execute -Confirm:$false | ConvertFrom-Json
    Assert-Probe ($result.network_request_sent -and $result.verified_files -eq 9 -and -not @($paths|Where-Object { (Get-ProbeHash $_) -ne $digest }).Count) 'All nine verified'
}

Test-Unit 'skills/codex-knowledge-system/scripts/quick_capture.ps1' 'capture' '同标题同一秒的两次记录分别保存，草稿保持未验证状态' 'local' {
    param($file,$dir)
    function Get-Date { '20261001-120000' }
    $opts = @{Title='说明/示例';Vault=$dir}
    $preview = & $file @opts -Content 'first' | ConvertFrom-Json
    Assert-Probe (-not $preview.file_written -and -not [IO.Directory]::Exists((Join-Path $dir '01-Inbox'))) 'Preview only'
    $a = & $file @opts -Content 'first' -Apply
    $b = & $file @opts -Content 'second' -Apply
    Assert-Probe ($a -ne $b -and [IO.File]::ReadAllText($a).Contains('first') -and [IO.File]::ReadAllText($b).Contains('second')) 'Distinct entries'
    Assert-Probe ([IO.File]::ReadAllText($b).Contains('verified: false')) 'No promotion'
}

Test-Unit 'skills/codex-office-cli/scripts/Get-OfficeCliPath.ps1' 'office' '办公程序路径要求真实文件，目录无效时继续尝试本地路径' 'adapter' {
    param($file,$dir)
    function Get-Command { return $null }
    $env:OFFICECLI_EXE=$dir
    try {
        Assert-ProbeError { & $file -RepositoryRoot $dir } 'not found' 'Folder is not an executable'
        $app = Set-ProbeFile (Join-Path $dir '.codex/software-install/OfficeCLI/officecli.exe') 'fixture'
        $path = & $file -RepositoryRoot $dir
        Assert-Probe ($path -eq $app) 'File fallback'
    } finally { [Environment]::SetEnvironmentVariable('OFFICECLI_EXE',$null,'Process') }
}

Complete-Probes $PSCommandPath
