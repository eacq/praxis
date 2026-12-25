. (Join-Path $PSScriptRoot 'UnitProbe.ps1')

Test-Unit 'agent/80-maintenance/Resolve-AgentFilesystemPath.ps1' 'projection' '投影按唯一编号定位，重复项与无关文件分别处理' 'local' {
    param($file,$dir)
    $json = '{"generated_by":"agent-filesystem-projection","projection_id":"local","kind":"fixture"}'
    $null = Set-ProbeFile (Join-Path $dir 'agent/a.json') $json
    $null = Set-ProbeFile (Join-Path $dir 'agent/b.json') '{}'
    $r = & $file -RepositoryRoot $dir -Id local | ConvertFrom-Json
    Assert-Probe ($r.path -eq 'agent/a.json') 'Unique projection'
    $null = Set-ProbeFile (Join-Path $dir 'agent/c.json') $json
    Assert-ProbeError { & $file -RepositoryRoot $dir -Id local } 'uniquely' 'Duplicate rejected'
}

Test-Unit 'skills/codex-file-organization/scripts/Invoke-FileOrganizationLifecycle.ps1' 'lifecycle' '缺策略时仅汇总数量，报告不泄漏本地文件名' 'local' {
    param($file,$dir)
    $p = Set-ProbeFile (Join-Path $dir '00-inbox/local-name.txt') 'local-content'
    $text = & $file -ProjectRoot $dir -WriteReview
    $r = $text | ConvertFrom-Json
    Assert-Probe ($r.inventory.item_count -eq 1 -and -not $r.apply_performed -and $r.result -eq 'policy-bootstrap-required') 'Inventory before moves'
    $report = Join-Path $dir '.codex/project/file-organization-review.json'
    Assert-Probe ([IO.File]::Exists($p) -and [IO.File]::ReadAllText($report) -notmatch 'local-name|local-content') 'No private names'
}

Test-Unit 'skills/codex-file-organization/scripts/New-FileOrganizationBackup.ps1' 'backup' '备份拒绝根目录内部、越界及受保护项，回读 ZIP 验证选中原件' 'local' {
    param($file,$dir)
    $source = Join-Path $dir 'input'
    $target = Join-Path $dir 'input-sibling'
    $p = Set-ProbeFile (Join-Path $source 'folder/a[2].txt') '备份原件'
    $null = Set-ProbeFile (Join-Path $source '.env.local') 'ignored'
    $null = Set-ProbeFile (Join-Path $dir 'outside.txt') 'ignored'
    & git -C $source init --quiet
    if ($LASTEXITCODE) { throw 'Local initialization failed' }
    Assert-ProbeError { & $file -Root $source -BackupRoot (Join-Path $source 'out') } 'outside' 'Nested destination'
    Assert-ProbeError { & $file -Root $source -BackupRoot $target -RelativePaths '../outside.txt' } 'outside|unsafe|relative' 'Escaping source'
    Assert-ProbeError { & $file -Root $source -BackupRoot $target -RelativePaths '.env.local' } 'protected' 'Private source'
    $r = & $file -Root $source -BackupRoot $target | ConvertFrom-Json
    Assert-Probe ($r.file_count -eq 1 -and -not (Test-Path -LiteralPath $target)) 'Preview excludes protected paths'
    $done = & $file -Root $source -BackupRoot $target -RelativePaths 'folder/a[2].txt' -Apply | ConvertFrom-Json
    $zip = Get-ChildItem -LiteralPath $target -Filter '*.zip'
    Assert-Probe ($done.file_count -eq 1 -and (Get-ProbeHash $zip.FullName) -eq $done.archive_sha256) 'Verified archive'
    $z = [IO.Compression.ZipFile]::OpenRead($zip.FullName)
    try {
        $reader = [IO.StreamReader]::new($z.GetEntry('folder/a[2].txt').Open())
        try { Assert-Probe ($z.Entries.Count -eq 1 -and $reader.ReadToEnd() -eq [IO.File]::ReadAllText($p)) 'Exact member' }
        finally { $reader.Dispose() }
    } finally { $z.Dispose() }
    $many = @(foreach ($n in 1..1001) {
        $name = "bulk/$n.txt"
        $null = Set-ProbeFile (Join-Path $source $name) "uncommitted-$n"
        $name
    })
    $batch = & $file -Root $source -BackupRoot $target -RelativePaths $many -Apply | ConvertFrom-Json
    Assert-Probe ($batch.backup_type -eq 'zip' -and $batch.file_count -eq 1001) 'Large selection uses working files'
    $z = [IO.Compression.ZipFile]::OpenRead((Join-Path $target $batch.archive_name))
    try {
        $reader = [IO.StreamReader]::new($z.GetEntry('bulk/1001.txt').Open())
        try { Assert-Probe ($reader.ReadToEnd() -eq 'uncommitted-1001' -and $z.Entries.Count -eq 1001) 'Bulk content readback' }
        finally { $reader.Dispose() }
    } finally { $z.Dispose() }
}

Test-Unit 'skills/codex-file-organization/scripts/New-FileOrganizationPlan.ps1' 'layout' '收件箱按类型归档，冲突生成新名称，拒绝目录外扫描' 'local' {
    param($file,$dir)
    $source = Join-Path $dir 'project'
    $a = Set-ProbeFile (Join-Path $source '00-inbox/项目.md') 'new'
    $b = Set-ProbeFile (Join-Path $source '20-reference/项目.md') 'old'
    $null = Set-ProbeFile (Join-Path $source '00-inbox/.codex/state.json') 'private'
    $null = Set-ProbeFile (Join-Path $dir 'outside/skip.txt') 'outside'
    $r = & $file -Root $source | ConvertFrom-Json
    Assert-Probe ($r.items.Count -eq 1 -and $r.items[0].proposed -match '^20-reference[\\/]项目-1\.md$') 'One noncolliding destination'
    Assert-Probe ([IO.File]::ReadAllText($a) -eq 'new' -and [IO.File]::ReadAllText($b) -eq 'old') 'No move on preview'
    Assert-ProbeError { & $file -Root $source -ManagedRoots '../outside' } 'outside|unsafe|relative' 'No traversal'
    & git -C $source init --quiet
    foreach ($folder in 'scripts','skills','agent','config','knowledge-vault','docs','projects','artifacts','src') {
        $null = Set-ProbeFile (Join-Path $source "$folder/new.txt") 'owned'
    }
    $null = Set-ProbeFile (Join-Path $source 'loose.md') 'loose'
    $wide = & $file -Root $source -ManagedRoots '.' -OnlyUntracked | ConvertFrom-Json
    Assert-Probe ($wide.items.Count -eq 1 -and $wide.items[0].source -eq 'loose.md') 'Owner trees excluded from broad discovery'
    $chosen = & $file -Root $source -ManagedRoots 'docs' -OnlyUntracked | ConvertFrom-Json
    Assert-Probe ($chosen.items.Count -eq 1 -and $chosen.items[0].source -match '^docs[\\/]new.txt$') 'Explicit subdirectory remains selectable'
    $null = Set-ProbeFile (Join-Path $source 'docs/new.txt') 'see loose.md'
    $null = Set-ProbeFile (Join-Path $source '.codex/project/file-organization.json') '{"managed_roots":["."]}'
    $apply = Join-Path (Split-Path $file) 'Invoke-FileOrganizationIteration.ps1'
    Assert-ProbeError { & $apply -ProjectRoot $source -Phase global-iteration -Apply } 'owner-managed' 'Do not rewrite an owner reference'
    Assert-Probe ([IO.File]::Exists((Join-Path $source 'loose.md'))) 'Original loose file unchanged'
}

Test-Unit 'skills/codex-file-organization/scripts/Restore-GitTrackedWorkspaceLayout.ps1' 'restore' '恢复前统一核查冲突，保留已暂存版本、未提交正文和引用文件原始字节' 'local' {
    param($file,$dir)
    $project = Join-Path $dir 'project'
    $source = Set-ProbeFile (Join-Path $project 'incoming/笔记.txt') 'original'
    $reference = Set-ProbeFile (Join-Path $project 'readme.md') 'see incoming/笔记.txt'
    $outside = Set-ProbeFile (Join-Path $dir 'sibling.txt') 'outside'
    & git -C $project init --quiet
    $null = Set-ProbeFile (Join-Path $project 'tracked.txt') 'tracked'
    & git -C $project add -- 'tracked.txt'
    if ($LASTEXITCODE) { throw 'Local index setup failed' }
    $index = Get-ProbeHash (Join-Path $project '.git/index')
    [IO.File]::AppendAllText($source,'-unsaved')
    $orig = Get-ProbeHash $source
    $refHash = Get-ProbeHash $reference
    $plan = Join-Path $project '.codex/project/file-organization-move-manifest.json'
    $none = & $file -ProjectRoot $project | ConvertFrom-Json
    Assert-Probe ($none.restored -eq 0) 'Missing manifest no-op'
    $bad = @{moves=@(@{source='incoming/missing.txt';proposed='../sibling.txt'});rewrites=@()}
    $null = Set-ProbeFile $plan ($bad|ConvertTo-Json -Depth 5)
    Assert-ProbeError { & $file -ProjectRoot $project } 'outside|unsafe|relative|manifest|scope' 'Invalid manifest rejected'
    Assert-Probe ([IO.File]::Exists($outside)) 'Sibling retained'
    $null = Set-ProbeFile $plan '{"moves":[],"rewrites":[]}'
    $null = Set-ProbeFile (Join-Path $project '.codex/project/file-organization.json') '{"managed_roots":["incoming"],"validation_commands":[]}'
    $apply = Join-Path (Split-Path $file) 'Invoke-FileOrganizationIteration.ps1'
    $run = & $apply -ProjectRoot $project -Apply | ConvertFrom-Json
    $dest = Join-Path $project '20-reference/incoming/笔记.txt'
    Assert-Probe ($run.moved -eq 1 -and [IO.File]::Exists($dest) -and [IO.File]::ReadAllText($reference).Contains('20-reference/')) 'Applied in temporary repository'
    $priorIndex = $env:GIT_INDEX_FILE
    try {
        $env:GIT_INDEX_FILE = Join-Path $dir 'separate-index'
        & git -C $project add -- '20-reference'
        if ($LASTEXITCODE) { throw 'Local stage setup failed' }
        Assert-ProbeError { & $file -ProjectRoot $project } 'tracked paths' 'A newly staged destination blocks recovery'
        Assert-Probe ((Get-ProbeHash $dest) -eq $orig -and -not [IO.File]::Exists($source)) 'Preserve the staged destination'
    } finally { $env:GIT_INDEX_FILE = $priorIndex }
    [IO.File]::AppendAllText($reference,' new')
    Assert-ProbeError { & $file -ProjectRoot $project } 'changed|conflict' 'Later edits stop restore'
    Assert-Probe ((Get-ProbeHash $dest) -eq $orig -and -not [IO.File]::Exists($source)) 'No partial restore'
    $null = Set-ProbeFile $reference 'see 20-reference/incoming/笔记.txt'
    $r = & $file -ProjectRoot $project | ConvertFrom-Json
    Assert-Probe ($r.restored -ge 1 -and (Get-ProbeHash $source) -eq $orig -and (Get-ProbeHash $reference) -eq $refHash) 'Current local bytes recovered'
    Assert-Probe ((Get-ProbeHash (Join-Path $project '.git/index')) -eq $index) 'Staging retained'
    $again = & $file -ProjectRoot $project | ConvertFrom-Json
    Assert-Probe ($again.restored -eq 0) 'Second restore no-op'
    $policyFile = Join-Path $project '.codex/project/file-organization.json'
    $failure = @{managed_roots=@('incoming');validation_commands=@("throw 'fixture-validation'")}
    $null = Set-ProbeFile $policyFile ($failure | ConvertTo-Json)
    Assert-ProbeError { & $apply -ProjectRoot $project -Apply } 'fixture-validation' 'Failed post-move validation'
    Assert-Probe ((Get-ProbeHash $source) -eq $orig -and (Get-ProbeHash $reference) -eq $refHash -and -not [IO.File]::Exists($dest)) 'Automatic rollback'
    & git -C $project add -- 'incoming'
    $tracked = Get-ProbeHash (Join-Path $project '.git/index')
    Assert-ProbeError { & $apply -ProjectRoot $project -Apply } 'tracked paths' 'Reject tracked changes'
    Assert-Probe ((Get-ProbeHash (Join-Path $project '.git/index')) -eq $tracked -and (Get-ProbeHash $source) -eq $orig) 'Staged bytes retained'
}

Test-Unit 'skills/codex-file-organization/scripts/OrganizationPaths.ps1' 'scope' '共享路径检查拒绝上级和受保护内容，写入前发现变动保留原件' 'local' {
    param($file,$dir)
    . $file
    $p = Set-ProbeFile (Join-Path $dir 'same.txt') 'current'
    Assert-Probe ((Resolve-OrganizationChild $dir 'same.txt') -eq $p) 'Exact relative path'
    Assert-ProbeError { Resolve-OrganizationChild $dir 'a/../b' } 'unsafe' 'Parent traversal'
    Assert-ProbeError { Resolve-OrganizationChild $dir 'x/auth.json' } 'protected' 'Private data'
    Assert-ProbeError { Set-OrganizationData $p ([byte[]]@(1)) ('a'*64) } 'changed' 'Concurrent modification'
    Assert-Probe ([IO.File]::ReadAllText($p) -eq 'current') 'Original retained'
}

Complete-Probes $PSCommandPath
