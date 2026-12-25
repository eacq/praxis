. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

Test-Unit 'skills/codex-runtime-environments/scripts/Invoke-DataLifecycleCleanup.ps1' 'retention' '保留策略只圈定带时间标识的快照和运行日志，保护其他证据' 'local' {
    param($file,$dir)
    $logs = Join-Path $dir '.codex/project/iteration-runs'
    foreach ($name in 'run-000001.log','run-000002.log','run-000003.log','receipt.json') {
        $null = Set-ProbeFile (Join-Path $logs $name) $name
    }
    foreach ($name in '20260224-000001','20260224-000002','20260224-000003','notes') {
        $null = Set-ProbeFile (Join-Path $dir ".codex/project/local-codex-backups/iterations/$name/marker.json") $name
    }
    $protected = Set-ProbeFile (Join-Path $dir '.codex/project/agent-sessions/keep.json') '{}'
    $args1 = @{RepositoryRoot=$dir;BackupSnapshotKeepLatest=2;IterationLogKeepLatest=2}
    $r = & $file @args1 | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'dry-run' -and $r.backup_snapshot_candidate_count -eq 1 -and $r.iteration_log_candidate_count -eq 1) 'Recognized entries only'
    Assert-Probe ($r.iteration_log_candidates[0].name -eq 'run-000001.log' -and 'agent-sessions' -in $r.protected_preserved -and [IO.File]::Exists($protected)) 'Durable records untouched'
    Assert-ProbeError { & $file -RepositoryRoot $dir -BackupSnapshotKeepLatest -1 } 'BackupSnapshotKeepLatest' 'Negative retention'
}

Test-Unit 'skills/codex-runtime-environments/scripts/Invoke-ScriptResourceRelease.ps1' 'temporary' '过期目录包含近期文件时保留，拒绝把工作目录作为清理目标' 'local' {
    param($file,$dir)
    $a = Set-ProbeFile (Join-Path $dir '.runtime/tmp/expired.log') 'expired'
    $b = Set-ProbeFile (Join-Path $dir '.runtime/tmp/mixed/fresh.txt') 'recent'
    $c = Set-ProbeFile (Join-Path $dir '.runtime/work/preserve.txt') 'important'
    [IO.File]::SetLastWriteTimeUtc($a,[datetime]::UtcNow.AddDays(-4))
    [IO.Directory]::SetLastWriteTimeUtc((Split-Path $b),[datetime]::UtcNow.AddDays(-4))
    $r = & $file -RepositoryRoot $dir -SkipProcesses | ConvertFrom-Json
    Assert-Probe ($r.tmp_candidate_count -eq 1 -and $r.tmp_cleaned.Count -eq 0 -and [IO.File]::Exists($a)) 'Fresh descendants protected'
    Assert-ProbeError { & $file -RepositoryRoot $dir -SkipProcesses -TmpRoot (Split-Path $c) -Apply } 'disposable|exclude' 'Workspace not disposable'
    Assert-Probe ([IO.File]::Exists($b) -and [IO.File]::Exists($c)) 'Workspace unchanged'
}

Test-Unit 'skills/codex-runtime-environments/scripts/Manage-CodexEnvironment.ps1' 'environment' '项目环境追加依赖去重，拒绝覆盖新版本并保留历史账本原文' 'isolated' {
    param($file,$dir)
    . (Get-ProbeFunctions $file @('Add-RequirementLine','Get-RuntimeTextHash','Write-RuntimeText','Add-RuntimeUsageEntry'))
    $path = Set-ProbeFile (Join-Path $dir 'requirements.txt') 'one==1.0'
    $prior = Get-RuntimeTextHash $path
    Add-RequirementLine $path 'two==2.0'
    Add-RequirementLine $path 'two==2.0'
    Assert-Probe (([IO.File]::ReadAllLines($path) -join ',') -eq 'one==1.0,two==2.0') 'Unique requirements'
    Assert-ProbeError { Write-RuntimeText $path 'old' $prior } 'changed' 'Stale update'
    $event = '{"name":"one","nested":[1,2],"at":"2026-02-21T11:22:33Z"}'
    $log = Add-RuntimeUsageEntry ('{"events":['+$event+']}') @{name='two'}
    Assert-Probe ($log.Contains($event) -and ($log | ConvertFrom-Json).events.Count -eq 2) 'Existing bytes preserved'
    Assert-ProbeError { Add-RuntimeUsageEntry '{"events":{}}' @{} } 'array' 'Ledger shape'
}

Test-Unit 'skills/codex-runtime-environments/scripts/Release-UsedTaskProcesses.ps1' 'processes' '进程释放只模拟指定名称和范围，命令行不落盘，保留受保护进程' 'adapter' {
    param($file,$dir)
    function Stop-Process { throw 'Unexpected process stop' }
    function Get-CimInstance { throw 'Unexpected process discovery' }
    $table = @(foreach ($number in 1..3) {
        $cmd = @('ignored','local-scope private-fixture','local-scope proxy','other-scope')[$number]
        [pscustomobject]@{Name='node_repl.exe';ProcessId=(102030+$number);CommandLine=$cmd;CreationDate=[datetime]::UtcNow.AddHours(-1)}
    })
    $text = & $file -RepositoryRoot $dir -ProcessTable $table -ScopePattern 'local-scope' -Apply
    $r = $text | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'simulated' -and $r.planned.Count -eq 1 -and $r.planned[0].process_id -eq 102031 -and -not $r.terminated.Count) 'Synthetic table only'
    Assert-Probe ($text -notmatch 'private-fixture') 'No raw arguments'
    $zero = & $file -RepositoryRoot $dir -ProcessTable @() -Apply | ConvertFrom-Json
    Assert-Probe ($zero.simulated -and $zero.eligible_count -eq 0) 'Empty simulation'
}

Test-Unit 'agent/40-runtime/Get-AgentHostRecoverySignal.ps1' 'marker' '仅存恢复所需信号，保留诊断编号并去除线程标题和预览内容' 'local' {
    param($file,$dir)
    $marker = Join-Path $dir 'status/local.json'
    $snapshot = @{id='local';title='private-title';preview='private-input';status='active';latestTurn=@{status='inProgress';startedAt=[datetimeoffset]::UtcNow.AddMinutes(-10).ToUnixTimeSeconds()}}
    $a = & $file -RepositoryRoot $script:repo -SnapshotJson ($snapshot | ConvertTo-Json -Depth 5) -MarkerPath $marker | ConvertFrom-Json
    $text = [IO.File]::ReadAllText($marker)
    Assert-Probe ($a.restart_required -and ($text|ConvertFrom-Json).restart_threads[0].thread_id -eq 'local') 'Marker path and ID'
    Assert-Probe ($text -notmatch 'private-title|private-input') 'No private content in marker'
    $snapshot.preview = 'stream disconnected before completion'
    $snapshot.latestTurn.startedAt = [datetimeoffset]::UtcNow.ToUnixTimeSeconds()
    $clean = & $file -RepositoryRoot $script:repo -SnapshotJson ($snapshot | ConvertTo-Json -Depth 5) -MarkerPath $marker | ConvertFrom-Json
    Assert-Probe (-not $clean.restart_required) 'Preview text cannot trigger recovery'
    Assert-ProbeError { & $file -RepositoryRoot $script:repo -MarkerPath $marker } 'required' 'Input required'
}

Test-Unit 'agent/40-runtime/Get-AgentTransportRecoverySignal.ps1' 'transport' '完成前的传输中断返回恢复信号，完成后的同文不触发' 'local' {
    param($file,$dir)
    $args1 = @{RepositoryRoot=$script:repo;ErrorText='stream disconnected before completion: synthetic';Component='local'}
    $a = & $file @args1 -BeforeCompletion | ConvertFrom-Json
    $b = & $file @args1 | ConvertFrom-Json
    Assert-Probe ($a.detected -and -not $a.retry_allowed -and $a.preserve_pending_writes) 'Interrupted request'
    Assert-Probe (-not $b.restart_required -and $b.retry_allowed -and $b.error_sha256 -eq $a.error_sha256) 'Same text after completion'
}

Test-Unit 'agent/40-runtime/HostTransportRecovery.ps1' 'watchdog' '监测按最新轮次和工具时间判定，不把刚启动的工具当成长时间停滞' 'local' {
    param($file,$dir)
    . (Join-Path (Split-Path $file) 'TransportRecovery.ps1')
    . $file
    $policy = Get-AgentHostTransportRecoveryPolicy $script:repo
    $now = [datetimeoffset]::Parse('2026-01-01T10:00:00Z')
    $old = $now.AddMinutes(-10).ToUnixTimeSeconds()
    $fresh = $now.AddSeconds(-10).ToUnixTimeSeconds()
    $turn = @{status='inProgress';startedAt=$old;items=@()}
    $snap = @{status='active';id='local';latestTurn=$turn}
    $opts = @{Policy=$policy;NowUtc=$now.UtcDateTime;Snapshot=$snap;StallThresholdSeconds=180}
    Assert-Probe ((Get-AgentHostRecoverySignal @opts).restart_required) 'Silent old turn'
    $snap.latestToolMarker=@{status='inProgress';startedAt=$fresh}
    Assert-Probe (-not (Get-AgentHostRecoverySignal @opts).restart_required) 'New tool on old turn'
    $snap.latestToolMarker.startedAt = $old * 1000
    Assert-Probe ((Get-AgentHostRecoverySignal @opts).restart_required) 'Old milliseconds timestamp'
    $snap.latestToolMarker.status = 'completed'
    $turn.items = @(@{type='toolCall';status='inProgress';startedAt=$old})
    Assert-Probe (-not (Get-AgentHostRecoverySignal @opts).restart_required) 'Old markers superseded'
    $snapshot = @{turns=@(@{id='earlier';startedAt=$old},@{id='latest';startedAt=$fresh})}
    Assert-Probe ((Get-AgentHostLatestTurn $snapshot).id -eq 'latest') 'Chronological order'
}

Test-Unit 'agent/40-runtime/TransportRecovery.ps1' 'signals' '传输判定允许无关错误继续，摘要稳定且不回显原始报错' 'local' {
    param($file,$dir)
    . $file
    $policy = Get-AgentTransportRecoveryPolicy -RepositoryRoot $script:repo
    $text = 'error sending request for url private-fixture'
    $r = Get-AgentTransportRecoverySignal -Policy $policy -ErrorText $text -BeforeCompletion
    Assert-Probe ($r.classification -eq 'transport-send-failure' -and $r.error_sha256.Length -eq 64 -and $r.error_sha256 -eq (Get-AgentTransportRecoveryHash $text)) 'Stable classification'
    Assert-Probe (($r|ConvertTo-Json) -notmatch 'private-fixture') 'Redaction'
    Assert-Probe (-not (Get-AgentTransportRecoverySignal -Policy $policy -ErrorText 'local test' -BeforeCompletion).detected) 'Unrelated failure'
}

Complete-Probes $PSCommandPath
