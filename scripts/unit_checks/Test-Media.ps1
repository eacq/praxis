. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

Test-Unit 'skills/codex-image-workflow/scripts/Capture-ImagePromptExperience.ps1' 'followup' '同一时间的相同反馈各自留档，默认停留在候选状态' 'local' {
    param($file,$dir)
    $r = & $file -ProjectRoot $dir -FollowupRequirement '调整标签' -ObservedProblems 'first'
    $before = Get-ProbeHash $r.metadata
    $s = & $file -ProjectRoot $dir -FollowupRequirement '调整标签' -ObservedProblems 'second'
    $result = [IO.File]::ReadAllText($s.metadata) | ConvertFrom-Json
    Assert-Probe ($r.review -ne $s.review -and (Get-ProbeHash $r.metadata) -eq $before) 'Two independent records'
    Assert-Probe ($result.promotion_status -eq 'candidate' -and -not $s.experience_candidates_updated) 'Candidate only'
}

Test-Unit 'skills/codex-image-workflow/scripts/Complete-ImageGenerationRequest.ps1' 'acceptance' '检查已有样例的真实尺寸、请求目标和必填项，截断文件不能通过' 'local' {
    param($file,$dir)
    $photo = Join-Path $dir 'existing.png'
    $original = Join-Path $script:repo 'docs/assets/codebase-memory-mcp-labeled.png'
    [IO.File]::Copy($original,$photo)
    $data = @{project_root=$dir;destination=$photo;provider='chatgpt-plus-visible-session';delegated_by='visual-design-agent';status='requested'}
    $req = Set-ProbeFile (Join-Path $dir 'request.json') ($data|ConvertTo-Json)
    $call = @{RequestFile=$req;QaVerdict='accepted';QaMethod='manual';QaSummary='test fixture only'}
    $checks = @('content','terminology','legibility','crop','layout','artifacts','prohibited-elements')
    $r = & $file @call -OutputImage $photo -QaChecks $checks
    Assert-Probe ($r.result -eq 'preview' -and $r.acceptance.output.width -eq 1600 -and $r.acceptance.output.height -eq 900) 'Full-width integer dimensions'
    Assert-ProbeError { & $file @call -OutputImage $photo -QaChecks 'content' } 'incomplete' 'QA fields required'
    $other = Join-Path $dir 'other.png'
    [IO.File]::Copy($original,$other)
    Assert-ProbeError { & $file @call -OutputImage $other -QaChecks $checks } 'destination' 'Wrong request target'
    [IO.File]::WriteAllBytes($photo,[IO.File]::ReadAllBytes($original)[0..23])
    Assert-ProbeError { & $file @call -OutputImage $photo -QaChecks $checks } 'truncat|invalid|format|incomplete|corrupt' 'Header only'
    Assert-Probe (-not [IO.File]::Exists($r.completion)) 'No false completion'
}

Test-Unit 'skills/codex-image-workflow/scripts/New-ChatGPTImageRequest.ps1' 'request' '仅生成项目内请求记录，拒绝越界路径和合成私密字段' 'local' {
    param($file,$dir)
    function Start-Process { throw 'Unexpected browser' }
    function Set-Clipboard { throw 'Unexpected clipboard' }
    $opt = @{ProjectRoot=$dir;DelegatedBy='visual-design-agent'}
    Assert-ProbeError { & $file @opt -Prompt 'token=value' } 'private' 'Private input rejected'
    Assert-ProbeError { & $file @opt -Prompt 'local fixture' -Destination '../outside.png' } 'inside ProjectRoot' 'Outside rejected'
    $r = & $file @opt -Prompt 'local fixture' -Destination 'safe.png'
    $state = [IO.File]::ReadAllText($r.request) | ConvertFrom-Json
    Assert-Probe ($state.status -eq 'requested' -and $state.codex_cli_status -eq 'not-requested' -and [IO.File]::Exists($r.handoff)) 'Local record only'
}

Test-Unit 'skills/codex-image-workflow/scripts/New-SolutionVisualizationPlan.ps1' 'solution' '简单问题保留文字，几何关系使用可编辑图形，拦截私密输入' 'local' {
    param($file,$dir)
    $a = & $file -Subject '单个结论' | ConvertFrom-Json
    $b = & $file -Subject '三点关系' -ProblemType geometry -Complexity 3 | ConvertFrom-Json
    Assert-Probe (-not $a.visual_needed -and $b.format -eq 'svg') 'Conditional geometry plan'
    Assert-ProbeError { & $file -Subject 'test' -Labels 'password' } 'private' 'Private label'
    $null = & $file -Subject '预览' -Apply
    Assert-Probe ([IO.File]::Exists((Join-Path $dir '.codex/project/solution-visual-plan.json'))) 'First write on fresh project'
}

Test-Unit 'skills/codex-image-workflow/scripts/New-UnderstandingVisualPlan.ps1' 'understanding' '知识关系按变更类别选择保留或解除关联，拒绝敏感术语' 'local' {
    param($file,$dir)
    $a = & $file -Subject '关系' -Relationships @('a','b') -Kind knowledge | ConvertFrom-Json
    $b = & $file -Subject '旧图' -Change removed -Kind workflow | ConvertFrom-Json
    Assert-Probe ($a.action -eq 'use-svg-or-mermaid' -and $b.action -eq 'delete-or-unlink-visual') 'Change handling'
    Assert-ProbeError { & $file -Subject '计划' -PrivateTerms 'cookie' } 'private' 'Private input'
    $null = & $file -Subject '本地计划' -Kind knowledge -Apply
    Assert-Probe ([IO.File]::Exists((Join-Path $dir '.codex/project/visual-plan.json'))) 'First write on fresh project'
}

Test-Unit 'skills/codex-image-workflow/scripts/Resolve-DrawioRuntime.ps1' 'drawio' '按项目路径解析程序，缺失解释器时拒绝，测试不启动程序' 'local' {
    param($file,$dir)
    $a = Set-ProbeFile (Join-Path $dir '.runtime/software/drawio/draw.io.exe') 'fixture'
    $g = Set-ProbeFile (Join-Path $dir '.runtime/software/graphviz/bin/dot.exe') 'fixture'
    Assert-ProbeError { & $file -ProjectRoot $dir } 'Python' 'Missing runtime'
    $p = Set-ProbeFile (Join-Path $dir '.codex/runtime/env/python.exe') 'fixture'
    $r = & $file -ProjectRoot $dir -RequireGraphviz | ConvertFrom-Json
    Assert-Probe ($r.graphviz_executable -eq $g -and $r.python_executable -eq $p -and $r.drawio_executable -eq $a) 'Path precedence'
}


Complete-Probes $PSCommandPath
