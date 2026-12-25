$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$controller = Join-Path $root 'scripts\Invoke-CodexVerification.ps1'
$content = Get-Content -LiteralPath $controller -Raw -Encoding UTF8
$uiStarter = Get-Content -LiteralPath (Join-Path $root 'scripts\Start-CodebaseMemoryGraphUi.ps1') -Raw -Encoding UTF8

$tokens = $null; $errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($controller, [ref]$tokens, [ref]$errors)
if ($errors) { throw "Verification controller has PowerShell syntax errors: $($errors | Out-String)" }
if ($content -notmatch "ValidateSet\('Auto','Fast','Balanced','Full'\)") { throw 'Verification controller must expose Auto, Fast, Balanced, and Full modes.' }
if ($content -notmatch 'codebase-memory-ui-preflight') { throw 'Fast verification must retain the Codebase Memory UI preflight.' }
if ($content -notmatch 'changed-script-syntax') { throw 'Fast verification must check changed script syntax.' }
if ($content -notmatch 'verification-last-run\.json') { throw 'Verification controller must record timing evidence by default.' }
if ($content -notmatch 'elapsed_wall_clock_seconds') { throw 'Verification controller must record end-to-end wall-clock timing.' }
if ($content -notmatch 'task_wall_clock_seconds') { throw 'Verification controller must record the complete task wall-clock time.' }
if ($content -notmatch 'host_reported_worked_seconds') { throw 'Verification controller must accept host-reported worked time.' }
if ($content -notmatch 'controller_wall_clock_seconds') { throw 'Verification controller must distinguish controller time from task time.' }
if ($content -notmatch 'operation_wall_clock_seconds') { throw 'Verification controller must expose local operation time separately.' }
if ($content -notmatch 'task_time_status') { throw 'Verification controller must label whether complete task timing was actually measured.' }
if ($content -notmatch 'caller-task-start-required') { throw 'Verification controller must refuse to infer complete task timing from controller start.' }
if ($content -notmatch "Balanced") { throw 'Verification controller must expose the balanced preliminary execution version.' }
if ($content -notmatch 'preliminary-evidence-only') { throw 'Balanced verification must declare that Full remains required for global closeout.' }
if ($content -notmatch 'unaccounted_time_seconds') { throw 'Verification controller must expose the gap between step timings and end-to-end time.' }
if ($content -notmatch 'verification_profiles') { throw 'Verification controller must use the resource policy verification profiles.' }
if ($content -notmatch 'high_risk_fallback') { throw 'Auto verification must retain a high-risk Full fallback.' }
if ($uiStarter -notmatch '(?s)\$health = \$null.*?Get-UiJson.*?Get-NetTCPConnection') { throw 'Codebase Memory UI starter must probe HTTP health before enumerating TCP listeners.' }

if ($content -notmatch 'Assert-CodexSourceSyntax') { throw 'Fast verification must invoke its source parser.' }
. (Join-Path $root 'scripts/Assert-CodexSourceSyntax.ps1')
$fixture = & (Join-Path $root 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('syntax-' + [guid]::NewGuid().ToString('N')) -Create
try {
    foreach ($suffix in 'py','js','mjs','cjs','json') {
        $path = Join-Path $fixture "syntax sample.$suffix"
        $bad = if ($suffix -eq 'py') { 'return 1' } elseif ($suffix -eq 'json') { '{' } else { 'const x = ;' }
        [IO.File]::WriteAllText($path, $bad, [Text.UTF8Encoding]::new($false))
        $rejected = $false
        try { Assert-CodexSourceSyntax $path "syntax sample.$suffix" }
        catch { if ($_.Exception.Message -notmatch 'syntax errors in') { throw }; $rejected = $true }
        if (-not $rejected) { throw "Invalid $suffix passed syntax verification." }
        # The examples are valid but executing any of the scripts would raise.
        $good = if ($suffix -eq 'py') { 'raise RuntimeError()' } elseif ($suffix -eq 'json') { '{}' } else { 'throw new Error()' }
        [IO.File]::WriteAllText($path, $good, [Text.UTF8Encoding]::new($false))
        Assert-CodexSourceSyntax $path "syntax sample.$suffix"
    }
    $pyCases = [ordered]@{
        'compile only.py' = 'raise RuntimeError("must never execute")'
        'invalid.py' = 'return 1'
        'write.py' = 'with open("ignored", "w") as target: target.write("x")'
        'comment.py' = '# Path("sample").write_text("x")'
        'replace.py' = 'payload.replace("a", "b")'
        'move.py' = 'Path("sample").replace(output)'
        'append.py' = 'Path("sample").open(mode="a")'
        'flags.py' = 'os.open(name, os.O_RDWR | os.O_CREAT)'
        '中文.py' = 'Path("样例").open("rb")'
    }
    foreach ($name in $pyCases.Keys) { [IO.File]::WriteAllText((Join-Path $fixture $name), $pyCases[$name]) }
    $batch = Get-CodexPythonSourceReview $fixture @($pyCases.Keys)
    foreach ($name in $pyCases.Keys) {
        $row = $batch[$name]
        if (($row.syntax.status -eq 'failed') -ne ($name -eq 'invalid.py') -or
            ($row.storage_effects -contains 'filesystem-write') -ne ($name -in 'write.py','move.py','append.py','flags.py') -or
            ($row.storage_effects -contains 'installation-or-destructive-intent') -ne ($name -eq 'move.py')) {
            throw "Python batch misclassified $name"
        }
    }
    $probe = Join-Path $fixture 'effects.txt'
    [IO.File]::WriteAllText($probe, "'[IO.File]::Delete(x)'")
    if ((Get-CodexPowerShellSourceReview $probe).effects.Count) { throw 'Quoted write example was treated as a call.' }
    [IO.File]::WriteAllText($probe, '[IO.File]::WriteAllText($path,"x"); [IO.File]::Replace($a,$b,$null)')
    $effects = (Get-CodexPowerShellSourceReview $probe).effects
    [IO.File]::WriteAllText($probe, '$a = "--delete-local"; "Assert-OrganizationUntracked"; ''& $python @a''')
    if ((Get-CodexPowerShellSourceReview $probe).effects.Count) { throw 'Quoted or uncalled adapter was treated as a live command.' }
    [IO.File]::WriteAllText($probe, '$unused = "--delete-local"; & $PythonPath @arguments')
    if (((Get-CodexPowerShellSourceReview $probe).effects -join ',') -ne 'external-or-process') { throw 'Process or unused argument misclassified.' }
    [IO.File]::WriteAllText($probe, '$opts = @("tool.py"); if ($apply) { $opts += "--delete-local" }; & $python @opts')
    $forwarded = (Get-CodexPowerShellSourceReview $probe).effects
    foreach ($flag in 'external-or-process','filesystem-write','installation-or-destructive-intent') {
        if ($flag -notin $forwarded) { throw "Missing forwarded effect: $flag" }
    }
    [IO.File]::WriteAllText($probe, 'Assert-OrganizationUntracked $root $paths')
    if ('external-or-process' -notin (Get-CodexPowerShellSourceReview $probe).effects) { throw 'Git helper was missed.' }
    $transfer = 'import { fetchToBuffer, streamToDisk } from "./lib/pdf-utils.mjs";' + [Environment]::NewLine
    if (@(Get-CodexBrowserTransferEffects ($transfer + '"await streamToDisk(a)"')).Count) { throw 'Quoted transfer was misclassified.' }
    if ((@(Get-CodexBrowserTransferEffects ($transfer + 'const meta = await fetchToBuffer(x);')) -join ',') -ne 'external-or-process') {
        throw 'Browser fetch signal was lost.'
    }
    if (@(Get-CodexBrowserTransferEffects ($transfer + 'await streamToDisk(a);')).Count -ne 2) { throw 'Disk transfer signal was lost.' }
    [IO.File]::WriteAllText($probe, '& (Join-Path $PSScriptRoot "Register-TaskFailure.ps1")')
    if ('filesystem-write' -notin (Get-CodexPowerShellSourceReview $probe).effects) { throw 'A feedback writer escaped the storage review.' }
    if ('filesystem-write' -notin $effects -or 'installation-or-destructive-intent' -notin $effects) {
        throw 'Direct .NET filesystem effects were missed.'
    }
} finally {
    foreach ($name in @($pyCases.Keys) + @('effects.txt')) {
        if ($name -and [IO.File]::Exists((Join-Path $fixture $name))) { [IO.File]::Delete((Join-Path $fixture $name)) }
    }
    foreach ($suffix in 'py','js','mjs','cjs','json') {
        $path = Join-Path $fixture "syntax sample.$suffix"
        if (Test-Path -LiteralPath $path -PathType Leaf) { Remove-Item -LiteralPath $path }
    }
    [IO.Directory]::Delete($fixture, $false)
}
Write-Host 'Codex verification controller test passed.'
