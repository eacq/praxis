. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

function New-ProbeIncident([string]$ScriptFile, [string]$HomeFolder) {
    $reporter = Join-Path (Split-Path $ScriptFile) 'New-ErrorFeedbackReport.ps1'
    $call = @{ProjectRoot=$HomeFolder; ArchitectureRoot=$HomeFolder; Module='codex-error-feedback'; Component='fixture'; Symptom='Local text missing from fixture.'; ActualResult='Empty'; ExpectedResult='Text'; ExperienceSystemCausality='none'}
    return (& $reporter @call | ConvertFrom-Json)
}

Test-Unit 'skills/codex-architecture-iteration/scripts/TerminologyContentHash.ps1' 'digest' '文本摘要统一换行，同时保留 BOM 和二进制差异' 'local' {
    param($file,$dir)
    . $file
    $a = Get-TermTextDigest ([byte[]]@(65,13,10,66))
    Assert-Probe ($a -eq (Get-TermTextDigest ([byte[]]@(65,10,66))) -and $a -eq (Get-TermTextDigest ([byte[]]@(65,13,66)))) 'Canonical newlines'
    Assert-Probe ($a -ne (Get-TermTextDigest ([byte[]]@(239,187,191,65,10,66)))) 'BOM retained'
    $bin = Join-Path $dir 'bytes.bin'
    [IO.File]::WriteAllBytes($bin,[byte[]]@(65,13,10,66))
    Assert-Probe ((Get-FileHashLower $bin) -ne $a -and (Get-FileHashLower $bin) -eq (Get-ProbeHash $bin)) 'Opaque bytes'
}

Test-Unit 'skills/codex-credential-management/subskills/provider-transport-proxy/scripts/Start-DeepSeekSchemaProxy.ps1' 'port' '端口已被其他程序占用时拒绝，启动后回读监听进程' 'adapter' {
    param($file,$dir)
    $state = @{owner=111;starts=0;expected=$false}
    function Get-NetTCPConnection { if ($state.owner) { [pscustomobject]@{OwningProcess=$state.owner} } }
    function Get-Process { [pscustomobject]@{ProcessName='python'} }
    function Get-CimInstance {
        $cmd = if ($state.expected) { 'python "' + (Join-Path (Split-Path $file) 'deepseek_schema_proxy.py') + '" --port 16662' } else { 'python unrelated.py' }
        [pscustomobject]@{CommandLine=$cmd}
    }
    function Start-Sleep {}
    function Start-Process {
        $state.starts++
        $state.owner = if ($state.hijack) { 111 } else { 223 }
        [pscustomobject]@{Id=223}
    }
    Assert-ProbeError { & $file -Port 16662 } 'occupied|in use|different|unrelated' 'Foreign owner rejected'
    $state.expected = $true
    $r = & $file -Port 16662 | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'already-running' -and $state.starts -eq 0) 'Reuse verified listener'
    $state.owner = 0
    $r = & $file -Port 16662 | ConvertFrom-Json
    Assert-Probe ($r.status -eq 'started' -and $r.pid -eq 223 -and $state.starts -eq 1) 'Listener matches new process'
    $state.owner = 0
    $state.hijack = $true
    Assert-ProbeError { & $file -Port 16662 } 'pid|process|listen' 'Changed owner rejected'
}

Test-Unit 'skills/codex-error-feedback/scripts/Complete-ErrorFeedbackRepair.ps1' 'repair' '修复预览不写，应用后复核本地状态和阻塞计数' 'local' {
    param($file,$dir)
    $created = New-ProbeIncident $file $dir
    $before = Get-ProbeHash $created.metadata
    $call = @{ProjectRoot=$dir;ArchitectureRoot=$dir;ReportDirectory=(Split-Path $created.metadata);RepairAttempt='Restored';RepairResult='Success';Verification='Re-read text'}
    $plan = & $file @call | ConvertFrom-Json
    Assert-Probe (-not $plan.apply -and (Get-ProbeHash $created.metadata) -eq $before) 'Plan only'
    $done = & $file @call -Apply | ConvertFrom-Json
    $meta = [IO.File]::ReadAllText($created.metadata) | ConvertFrom-Json
    Assert-Probe ($done.result -eq 'error-feedback-closed' -and $meta.status -eq 'verified' -and $done.blocking_incoming_count -eq 0) 'Receipt and metadata agree'
}

Test-Unit 'skills/codex-error-feedback/scripts/Find-RepeatedErrorFeedback.ps1' 'repeat' '相同错误定位唯一原始记录，复制品不允许自动重开' 'local' {
    param($file,$dir)
    $created = New-ProbeIncident $file $dir
    $call = @{ProjectRoot=$dir;Module='codex-error-feedback';Component='fixture';Symptom='Local text missing from fixture.'}
    $a = & $file @call | ConvertFrom-Json
    Assert-Probe ($a.result -eq 'repeated-error-match' -and $a.match.metadata -eq $created.metadata) 'Unique repeat'
    $null = Set-ProbeFile (Join-Path $dir '.codex/errors/copy/report.json') ([IO.File]::ReadAllText($created.metadata))
    $b = & $file @call | ConvertFrom-Json
    Assert-Probe ($b.result -eq 'no-high-confidence-repeat' -and -not $b.match) 'Ambiguity blocks reopen'
}

Test-Unit 'skills/codex-error-feedback/scripts/Get-ErrorFeedbackEvidence.ps1' 'inventory' '按错误编号汇总副本，损坏记录必须显示不完整' 'local' {
    param($file,$dir)
    $created = New-ProbeIncident $file $dir
    $copy = Set-ProbeFile (Join-Path $dir '.codex/errors/copy/report.json') ([IO.File]::ReadAllText($created.metadata))
    $a = & $file -ProjectRoot $dir -SummaryOnly | ConvertFrom-Json
    Assert-Probe ($a.file_count -eq 2 -and $a.distinct_report_ids -eq 1 -and $a.multiple_copy_ids -eq 1) 'Deduplicate copies'
    [IO.File]::WriteAllText($copy,'{')
    $b = & $file -ProjectRoot $dir | ConvertFrom-Json
    Assert-Probe ($b.status -eq 'incomplete' -and $b.unreadable_count -eq 1) 'Unreadable copy visible'
}

Test-Unit 'skills/codex-error-feedback/scripts/Reopen-RepeatedErrorFeedback.ps1' 'reopen' '重复故障沿用原始记录、保留停止信号，按指定范围追加反馈' 'local' {
    param($file,$dir)
    $call = @{ProjectRoot=$dir;Module='codex-error-feedback';Component='fixture';Symptom='Local text missing from fixture.';ExperienceSystemCausality='none'}
    Assert-ProbeError { & $file @call } 'No matching' 'Missing original rejected'
    $created = New-ProbeIncident $file $dir
    $a = & $file @call -RepairAttempt 'Local reproduction' | ConvertFrom-Json
    $meta = [IO.File]::ReadAllText($created.metadata) | ConvertFrom-Json
    Assert-Probe ($a.repeat_count -eq 2 -and $a.metadata -eq $created.metadata -and $meta.repeat_history[-1].prior_repair_treated_as_failed) 'Prior result retained'
    $meta.architecture_review.stop_signal = $true
    $null = Set-ProbeFile $created.metadata ($meta | ConvertTo-Json -Depth 20)
    $before = Get-ProbeHash $created.metadata
    $blocked = & $file @call -ReportDirectory (Split-Path $created.metadata) | ConvertFrom-Json
    Assert-Probe ($blocked.stop_signal -and (Get-ProbeHash $created.metadata) -eq $before) 'Stop leaves report unchanged'

    # Keep a valid fallback inside this test even if the reporter regresses.
    $envBefore = $env:ARCHITECTURE_ROOT
    $fallback = Join-Path $dir 'fallback'
    $requested = Join-Path $dir 'requested'
    foreach ($where in @($fallback,$requested)) {
        $null = Set-ProbeFile (Join-Path $where 'module-registry.json') '{}'
        $null = Set-ProbeFile (Join-Path $where 'skills/codex-self-evolution/SKILL.md') 'fixture'
    }
    $inbox = '.codex/project/incoming-error-feedback.jsonl'
    $selected = Join-Path $requested $inbox
    $foreign = Join-Path $fallback $inbox
    $reporter = Join-Path (Split-Path $file) 'New-ErrorFeedbackReport.ps1'
    try {
        $env:ARCHITECTURE_ROOT = $fallback
        $source = Join-Path $dir 'local'
        [void][IO.Directory]::CreateDirectory($source)
        $incident = New-ProbeIncident $file $source
        $argsLocal = @{ProjectRoot=$source;Module=$call.Module;Component=$call.Component;Symptom=$call.Symptom}
        $local = & $file @argsLocal | ConvertFrom-Json
        $state = [IO.File]::ReadAllText($incident.metadata) | ConvertFrom-Json
        Assert-Probe ($state.experience_system_causality -eq 'none' -and $local.global_inbox_updated -eq $false -and
            -not (Test-Path -LiteralPath $foreign)) 'Local recurrence stays local by default'
        $forced = & $reporter @argsLocal -ArchitectureRoot $requested -MirrorToGlobalExperienceSystem | ConvertFrom-Json
        Assert-Probe ($forced.repeat_detected -and $forced.global_inbox_updated -and $forced.metadata -eq $incident.metadata -and
            [IO.File]::ReadAllLines($selected).Count -eq 1) 'Automatic recurrence preserves explicit mirror'
        $firstLine = [IO.File]::ReadAllText($selected).TrimEnd() + '  '
        $null = Set-ProbeFile $selected $firstLine
        $direct = & $file @argsLocal -ArchitectureRoot $requested -ExperienceSystemCausality partial | ConvertFrom-Json
        Assert-Probe ($direct.global_inbox_updated -and [IO.File]::ReadAllLines($selected).Count -eq 2) 'Explicit destination survives direct reopening'
        Assert-Probe ([IO.File]::ReadAllLines($selected)[0] -ceq $firstLine) 'Preserve prior bytes when a record lacks a newline'
        $auto = & $reporter @argsLocal -ArchitectureRoot $requested | ConvertFrom-Json
        $history = @([IO.File]::ReadAllLines($selected) | ForEach-Object { $_ | ConvertFrom-Json })
        Assert-Probe ($auto.repeat_detected -and $auto.global_inbox_updated -and $history.Count -eq 3 -and
            $history[-1].report_metadata -eq $incident.metadata -and $history[-1].experience_system_causality -eq 'partial') 'Inherited cause and receipt match'
        $unavailable = & $reporter @argsLocal -ArchitectureRoot (Join-Path $dir 'absent') -MirrorToGlobalExperienceSystem | ConvertFrom-Json
        Assert-Probe ($unavailable.repeat_detected -and $unavailable.global_inbox_updated -eq $false -and
            [IO.File]::ReadAllLines($selected).Count -eq 3 -and -not (Test-Path -LiteralPath $foreign)) 'Unavailable destination never redirects'
    } finally {
        $env:ARCHITECTURE_ROOT = $envBefore
    }
}

Test-Unit 'skills/codex-experience-capture/scripts/Get-WorkflowCandidateEvidence.ps1' 'evidence' '工作流拒绝目录外文件、重复来源与摘要不一致的证据' 'local' {
    param($file,$dir)
    . $file
    $wf = Set-ProbeFile (Join-Path $dir 'workflow.md') 'proposal'
    $row = @{workflow_path='workflow.md'; workflow_sha256=(Get-ProbeHash $wf); evidence_paths=@('a.md','b.md','../other.md'); evidence_review_path='review.json'; evidence_scope='local'}
    $items = foreach ($name in 'a.md','b.md') {
        $source = Set-ProbeFile (Join-Path $dir $name) 'same'
        @{path=$name;source=$name;scope='local';status='verified';verification='read';sha256=(Get-ProbeHash $source);source_locators=@(@{path=$name;locator='L1';roles=@('claim','applicability')})}
    }
    $null = Set-ProbeFile (Join-Path $dir 'review.json') (@{scope='local';workflow_sha256=$row.workflow_sha256;sources=$items} | ConvertTo-Json -Depth 9)
    $a = Get-WorkflowCandidateEvidence $dir $row
    Assert-Probe ($a.independent_sources -eq 1 -and 'same-source-or-copy' -in $a.gaps.reason -and 'missing-or-unsafe-file' -in $a.gaps.reason) 'Scope and independence'
    [IO.File]::AppendAllText($wf,'changed')
    $b = Get-WorkflowCandidateEvidence $dir $row
    Assert-Probe ($b.independent_sources -eq 0 -and 'workflow-hash-mismatch' -in $b.gaps.reason) 'Source changed'
}

Test-Unit 'skills/codex-experience-capture/scripts/Install-CandidateReportUrlProtocol.ps1' 'protocol' '缺少启动器时拒绝注册，无处理器的卸载不写注册表' 'adapter' {
    param($file,$dir)
    function Test-Path { return $false }
    function New-Item { throw 'Unexpected registry write' }
    function New-ItemProperty { throw 'Unexpected property write' }
    function Remove-Item { throw 'Unexpected registry removal' }
    Assert-ProbeError { & $file } 'launcher is missing' 'Missing launcher'
    $r = & $file -Uninstall | ConvertFrom-Json
    Assert-Probe ($r.result -eq 'uninstalled' -and $r.scheme -eq 'codex-report') 'Idempotent absence'
}

Test-Unit 'skills/codex-experience-capture/scripts/New-GlobalIterationCandidateReport.ps1' 'candidate' '空白项目可预览，显式写出后回读双格式候选报告' 'local' {
    param($file,$dir)
    $base = Join-Path $dir '.codex/project/candidate-reports'
    $p = & $file -ProjectRoot $dir -Summary | ConvertFrom-Json
    Assert-Probe (-not $p.written -and -not (Test-Path -LiteralPath $base)) 'No default writes'
    $r = & $file -ProjectRoot $dir -Apply -Summary | ConvertFrom-Json
    $j = [IO.File]::ReadAllText((Join-Path $base 'latest.json')) | ConvertFrom-Json
    Assert-Probe ($r.written -and $j.candidate_count -eq 0 -and [IO.File]::Exists((Join-Path $base 'latest.md'))) 'Both views'
}

Test-Unit 'skills/codex-experience-capture/scripts/Open-LatestGlobalIterationCandidateReport.ps1' 'editor' '仅读报告不调用编辑器，找不到文稿时拒绝打开' 'adapter' {
    param($file,$dir)
    function Get-Command { [pscustomobject]@{Source='mock-editor'} }
    function mock-editor { throw 'Unexpected invocation' }
    Assert-ProbeError { & $file -ProjectRoot $dir -NoRefresh } 'not found' 'Missing report'
    $source = Set-ProbeFile (Join-Path $dir '.codex/project/candidate-reports/latest.md') 'unchanged'
    $r = & $file -ProjectRoot $dir -NoRefresh | ConvertFrom-Json
    Assert-Probe (-not $r.opened -and $r.report -eq $source -and [IO.File]::ReadAllText($source) -eq 'unchanged') 'Preview only'
}

Complete-Probes $PSCommandPath
