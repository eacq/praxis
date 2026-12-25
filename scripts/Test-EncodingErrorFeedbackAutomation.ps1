$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('encoding-error-feedback-' + [guid]::NewGuid().ToString('N')) -Create
$scanner = Join-Path $root 'scripts\Test-RepositoryTextEncoding.ps1'
$reporter = Join-Path $root 'skills\codex-error-feedback\scripts\New-ErrorFeedbackReport.ps1'
$globalInbox = Join-Path $root '.codex\project\incoming-error-feedback.jsonl'
$globalInboxBefore = if (Test-Path -LiteralPath $globalInbox) { Get-Content -LiteralPath $globalInbox -Raw -Encoding UTF8 } else { $null }

try {
    $named = @('one.md','two files.json','three[1].txt','four.ps1')
    $absolute = @(foreach ($name in $named) {
        $targetPath = Join-Path $fixture $name
        [IO.File]::WriteAllText($targetPath, 'ok', [Text.UTF8Encoding]::new($false))
        $targetPath
    })
    $mixed = @($named + $absolute)
    $coverage = & $scanner -RepositoryRoot $fixture -ChangedPath $mixed | ConvertFrom-Json
    if ($coverage.scanned -ne 4 -or $coverage.removed_text_paths -ne 0) { throw 'Literal path coverage mismatch.' }
    foreach ($invalid in @(' missing.md',' two files.json','one.md,two files.json','missing.json','..\other.ps1',
                           $PSCommandPath, '\\host\untrusted\file.txt')) {
        $rejected = $false
        try { & $scanner -RepositoryRoot $fixture -ChangedPath @('one.md',$invalid) | Out-Null }
        catch { $rejected = $true }
        if (-not $rejected) { throw 'Malformed or missing paths silently reduced the coverage of the byte check.' }
    }
    # An actual removal is distinct from a typo. Use a private, empty index
    # and an index-only entry, without deleting files or committing changes.
    if (-not $env:GIT_DIR -and -not $env:GIT_WORK_TREE -and -not $env:GIT_INDEX_FILE) {
        & git -C $fixture init --quiet
        if ($LASTEXITCODE) { throw 'Could not initialize the deletion sample.' }
        $object = & git -C $fixture hash-object -w -- 'one.md'
        if ($LASTEXITCODE) { throw 'Could not store a fixture object.' }
        & git -C $fixture -c core.hooksPath=disabled-hooks update-index --add --cacheinfo "100644,$object,removed.txt"
        if ($LASTEXITCODE) { throw 'Could not create an index-only file.' }
        $deletion = & $scanner -RepositoryRoot $fixture -ChangedPath @('one.md','removed.txt') | ConvertFrom-Json
        if ($deletion.scanned -ne 1 -or $deletion.removed_text_paths -ne 1) { throw 'Removed file was not accounted for.' }
    }
    [IO.File]::WriteAllBytes($absolute[0], [byte[]]@(0xff,0xfe,0x00))
    $rejected = $false
    try { & $scanner -RepositoryRoot $fixture -ChangedPath $absolute | Out-Null }
    catch { if ($_.Exception.Message -notmatch 'Invalid UTF-8') { throw }; $rejected = $true }
    if (-not $rejected) { throw 'An absolute path skipped the actual byte check.' }
    [IO.File]::WriteAllText($absolute[0], 'ok', [Text.UTF8Encoding]::new($false))
    foreach ($suffix in 'js','cjs','mjs','jsx','ts','tsx','py') {
        $name = "module.$suffix"
        $sample = Join-Path $fixture $name
        [IO.File]::WriteAllText($sample, 'OK', [Text.UTF8Encoding]::new($false))
        $check = & $scanner -RepositoryRoot $fixture -ChangedPath $name | ConvertFrom-Json
        if ($check.scanned -ne 1) { throw "Encoding gate skipped $suffix." }
        [IO.File]::WriteAllBytes($sample, [byte[]]@(0xff,0xfe,0x00))
        $denied = $false
        try { & $scanner -RepositoryRoot $fixture -ChangedPath $name | Out-Null }
        catch { if ($_.Exception.Message -notmatch 'Invalid UTF-8') { throw }; $denied = $true }
        if (-not $denied) { throw "Malformed $suffix bytes passed the encoding gate." }
    }
    $badPath = Join-Path $fixture 'bad.json'
    [IO.File]::WriteAllText($badPath, '{"status":"fixture"}', [Text.UTF8Encoding]::new($true))
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        $failed = $false
        try {
            & $scanner -RepositoryRoot $fixture -ChangedPath @('bad.json') -RecordErrorFeedback -ErrorFeedbackController $reporter -LocalErrorFeedbackOnly | Out-Null
        } catch {
            $failed = $_.Exception.Message -match 'cross-runtime UTF-8 contract'
        }
        if (-not $failed) { throw "Encoding fixture attempt $attempt did not fail at the byte-level gate." }
    }
    $reports = @(Get-ChildItem -LiteralPath (Join-Path $fixture '.codex\errors') -Recurse -Filter report.json -File)
    if ($reports.Count -ne 1) { throw "Encoding gate created duplicate reports instead of one repeated incident: $($reports.Count)" }
    $report = Get-Content -LiteralPath $reports[0].FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($report.repeat_count -ne 2 -or $report.status -ne 'observed') { throw 'Encoding gate did not automatically reopen the repeated incident.' }
    $globalInboxAfter = if (Test-Path -LiteralPath $globalInbox) { Get-Content -LiteralPath $globalInbox -Raw -Encoding UTF8 } else { $null }
    if ($globalInboxAfter -cne $globalInboxBefore) { throw 'Local-only encoding fixture polluted the global error-feedback inbox.' }
    Write-Host 'Encoding error-feedback automation test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
