[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$ScratchRoot = (Join-Path $RepositoryRoot 'artifacts\runtime-command-tests')
)
# Windows PowerShell 5.1 and PowerShell 7. The fixture executable has no pip, network or credential access.
$ErrorActionPreference = 'Stop'
$compiler = Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not [IO.File]::Exists($compiler)) { throw 'The Windows .NET Framework C# compiler is required for this offline fixture.' }
$null = [IO.Directory]::CreateDirectory($ScratchRoot)
$scratch = (Resolve-Path -LiteralPath $ScratchRoot).ProviderPath
$leaf = 'test-' + [guid]::NewGuid().ToString('N')
$test = Join-Path $scratch $leaf
$project = Join-Path $test 'project [A]'
$runtime = Join-Path $project '.codex\runtime'
$bin = Join-Path $runtime 'env'
$catalog = Join-Path $test 'runtime-environments'
$ledger = Join-Path $catalog 'usage-ledger.json'
$managerName = 'skills\codex-runtime-environments\scripts\Manage-CodexEnvironment.ps1'
$helperName = 'project [A]\.codex\runtime\Test-CodexRuntimeSecret.ps1'
$manager = Join-Path $test $managerName
$helper = Join-Path $test $helperName
$lock = Join-Path $runtime 'requirements.lock.txt'
$mode = Join-Path $bin 'case.txt'
$utf = [Text.UTF8Encoding]::new($false, $true)
$previousProfile = $env:CODEX_PORTABLE_SKILL_PROFILE
$previousNativeStatus = $global:LASTEXITCODE
$previousEnvironment = @($env:PYTHONNOUSERSITE, $env:PYTHONUTF8, $env:PYTHONIOENCODING, [Console]::OutputEncoding.CodePage)
$compilerInput = Join-Path $test 'stub.cs'
$stub = Join-Path $bin 'python.exe'
$checks = [System.Collections.Generic.List[string]]::new()
function Assert-Outcome([bool]$Verified, [string]$Name) {
    if (-not $Verified) { throw "Offline runtime check failed for $Name" }
    $checks.Add($Name)
}
function Read-Ledger {
    ([IO.File]::ReadAllText($ledger, $utf) | ConvertFrom-Json).events
}
try {
    $env:CODEX_PORTABLE_SKILL_PROFILE = Join-Path $test 'no-profile.json'
    foreach ($folder in @($bin, $catalog, [IO.Path]::GetDirectoryName($manager))) {
        $null = [IO.Directory]::CreateDirectory($folder)
    }
    [IO.File]::Copy((Join-Path $PSScriptRoot 'Manage-CodexEnvironment.ps1'), $manager)
    [IO.File]::WriteAllText($helper, 'param([string]$Name) if ($Name -eq "err") { throw "fixture" } if ($Name -eq "exit") { exit 7 } "ok"', $utf)
    [IO.File]::WriteAllText((Join-Path $catalog 'tool-profiles.json'),
        '{"profiles":[{"name":"sample","packages":[{"package":"one","requirement":"one==1"},{"package":"two","requirement":"two==2"}]}]}', $utf)
    $null = & (Join-Path $RepositoryRoot 'scripts\Initialize-CodexUtf8Boundary.ps1')
    $scan = & (Join-Path $RepositoryRoot 'scripts\Test-RepositoryTextEncoding.ps1') -RepositoryRoot $test -ChangedPath @($managerName, $helperName) -RecordErrorFeedback -LocalErrorFeedbackOnly | ConvertFrom-Json
    Assert-Outcome ($scan.status -eq 'passed' -and $scan.scanned -eq 2) 'fixture-encoding'
    $mock = @"
using System;
using System.IO;
using System.Text;
class MockPython {
    static int Main(string[] args) {
        if (args.Length < 3 || args[0] != "-m" || args[1] != "pip") return 80;
        if (Environment.GetEnvironmentVariable("PYTHONNOUSERSITE") != "1" ||
            Environment.GetEnvironmentVariable("PYTHONUTF8") != "1" ||
            Environment.GetEnvironmentVariable("PYTHONIOENCODING") != "utf-8") return 81;
        var root = AppDomain.CurrentDomain.BaseDirectory;
        var mode = File.ReadAllText(Path.Combine(root, "case.txt"));
        Console.OutputEncoding = new UTF8Encoding(false);
        Console.Error.WriteLine("fixture warning: TEST_PRIVATE");
        if (args[2] == "install") {
            for (int i = 0; i < 100; i++) Console.WriteLine("TEST_PRIVATE");
            return mode == "install" ? 6 : 0;
        }
        if (args[2] != "freeze") return 82;
        if (mode == "race") File.WriteAllText(Path.Combine(root, "..", "requirements.lock.txt"), "concurrent change");
        if (mode == "empty") return 0;
        Console.WriteLine("one==1");
        Console.WriteLine("two==2");
        Console.WriteLine("# \u4e2d\u6587");
        return mode == "freeze" ? 7 : 0;
    }
}
"@
    [IO.File]::WriteAllText($compilerInput, $mock, $utf)
    # The fixture needs framework references only. Do not inherit a workstation's VS library paths.
    $previousLib = $env:LIB
    try {
        Remove-Item -LiteralPath Env:\LIB -ErrorAction SilentlyContinue
        $diagnostics = @(& $compiler /nologo /target:exe "/out:$stub" $compilerInput)
        $compileStatus = $LASTEXITCODE
    } finally {
        if ($null -ne $previousLib) { $env:LIB = $previousLib }
    }
    if ($diagnostics.Count -or $compileStatus -ne 0) { throw "Fixture compiler returned $compileStatus. $($diagnostics -join ' ')" }
    Assert-Outcome ([IO.File]::Exists($stub) -and $env:LIB -ceq $previousLib) 'fixture-compiled'
    foreach ($name in @('empty','stale','err','exit')) {
        $global:LASTEXITCODE = if ($name -eq 'empty') { $null } else { 13 }
        $succeeded = $false
        try { $succeeded = ((& $manager test-secret -ProjectRoot $project -SecretName $name) -eq 'ok') }
        catch { if ($name -in @('empty','stale')) { throw } }
        Assert-Outcome ($succeeded -eq ($name -in @('empty','stale'))) "pure-script-$name"
    }
    $status = & $manager status -ProjectRoot $project
    Assert-Outcome ($status.project_ready -and -not $status.manifest) 'literal-brackets'
    foreach ($action in @('add','add-profile')) {
        $count = if ($action -eq 'add') { 1 } else { 2 }
        foreach ($case in @('install','freeze','race','success')) {
            [IO.File]::WriteAllText($lock, 'original', $utf)
            [IO.File]::WriteAllText($mode, $case, $utf)
            $problem = ''
            $output = @()
            try {
                $output = @(& $manager $action -ProjectRoot $project -Package one -Requirement 'one==1' -Profile sample -Apply *>&1)
            } catch { $problem = $_.Exception.Message }
            $expected = switch ($case) { 'install' { 'exit 6' } 'freeze' { 'exit 7' } 'race' { 'changed during' } default { '^$' } }
            Assert-Outcome ($problem -match $expected) "$action-$case-status"
            $events = @(Read-Ledger | Select-Object -Last $count)
            $outcome = if ($case -eq 'success') { 'success' } else { 'failed' }
            Assert-Outcome ($events.Count -eq $count -and @($events | Where-Object outcome -ne $outcome).Count -eq 0) "$action-$case-ledger"
            $value = [IO.File]::ReadAllText($lock, $utf)
            Assert-Outcome (($value + ($output -join '') + $problem + [IO.File]::ReadAllText($ledger)) -notmatch 'TEST_PRIVATE') "$action-$case-quiet"
            if ($case -eq 'success') {
                $ending = [string][char]0x4e2d + [char]0x6587
                Assert-Outcome ($value.TrimEnd().EndsWith($ending) -and [IO.File]::ReadAllBytes($lock)[0] -eq 111) "$action-utf8"
            } elseif ($case -eq 'race') {
                Assert-Outcome ($value -eq 'concurrent change') "$action-keep-changes"
            } else {
                Assert-Outcome ($value -eq 'original') "$action-$case-preserve"
            }
        }
    }
    # Preserve all prior bytes, including timestamps, embedded brackets and a second nested array.
    $prefix = '{"nested":{"events":[1]},"events": [  {"note":"quoted \" ] } [","recorded_at":"2026-07-23T15:32:14.4955290Z"}'
    $suffix = '  ],"other":["events",{"after":1}]}'
    [IO.File]::WriteAllText($ledger, ($prefix + $suffix), $utf)
    $label = [string][char]0x590d + [char]0x6838 + ' " ]'
    & $manager record-use -ProjectRoot $project -Package three -Outcome success -Verification $label
    $next = [IO.File]::ReadAllText($ledger, $utf)
    $data = @(Read-Ledger)
    Assert-Outcome ($next.StartsWith($prefix + ',') -and $next.EndsWith($suffix)) 'ledger-preserve-history'
    Assert-Outcome ($data.Count -eq 2 -and $data[-1].verification -ceq $label) 'ledger-append-utf8'
    foreach ($invalid in @('{"events":null}', '{"events":{}}', '{"nested":{"events":[]}}', '{"events":[],"events":[]}')) {
        [IO.File]::WriteAllText($ledger, $invalid, $utf)
        $rejected = $false
        try { & $manager record-use -ProjectRoot $project -Package three -Outcome success }
        catch { $rejected = $true }
        Assert-Outcome ($rejected -and [IO.File]::ReadAllText($ledger, $utf) -ceq $invalid) 'ledger-reject-invalid-shape'
    }
    [IO.File]::WriteAllText($ledger, '{"events":[]}', $utf)
    & {
        function Get-FileHash { throw 'Hash cmdlet unavailable in child host.' }
        & $manager record-use -ProjectRoot $project -Package four -Outcome unverified
    }
    Assert-Outcome (@(Read-Ledger).Count -eq 1 -and (Read-Ledger).package -ceq 'four') 'ledger-empty-array-without-hash-cmdlet'
    $req = [IO.File]::ReadAllLines((Join-Path $runtime 'requirements.in'), $utf)
    Assert-Outcome ($req.Count -eq 3 -and $req[1] -eq 'one==1' -and $req[2] -eq 'two==2') 'requirements-deduplicated'
    $current = @($env:PYTHONNOUSERSITE, $env:PYTHONUTF8, $env:PYTHONIOENCODING, [Console]::OutputEncoding.CodePage)
    Assert-Outcome (($previousEnvironment -join '|') -ceq ($current -join '|')) 'environment-restored'
    Assert-Outcome (@(Get-ChildItem -LiteralPath $test -Filter '*.tmp' -Recurse -Force).Count -eq 0) 'no-partial-file'
    [pscustomobject]@{
        status = 'passed'
        powershell = $PSVersionTable.PSVersion.ToString()
        manager_sha256 = (Get-FileHash -LiteralPath $manager).Hash.ToLowerInvariant()
        checks = $checks.ToArray()
        external_calls = 0
    } | ConvertTo-Json -Depth 3
} finally {
    $global:LASTEXITCODE = $previousNativeStatus
    if ($null -eq $previousProfile) { Remove-Item -LiteralPath Env:\CODEX_PORTABLE_SKILL_PROFILE -ErrorAction SilentlyContinue }
    else { $env:CODEX_PORTABLE_SKILL_PROFILE = $previousProfile }
    if ([IO.Directory]::Exists($test)) {
        $resolved = (Resolve-Path -LiteralPath $test).ProviderPath
        if ([IO.Path]::GetDirectoryName($resolved) -ne $scratch -or [IO.Path]::GetFileName($resolved) -ne $leaf -or
            ((Get-Item -LiteralPath $resolved -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Unexpected offline fixture path. Cleanup refused.'
        }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
