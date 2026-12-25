[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$storeScript = Join-Path $root 'scripts\Invoke-AgentDecisionRequestStore.ps1'
Assert-True (Test-Path -LiteralPath $storeScript -PathType Leaf) 'Decision request store script is missing.'

. (Join-Path $PSScriptRoot 'WorkspaceTestScope.ps1')
Invoke-WorkspaceTestScope -RepositoryRoot $root -Run {
    param($dataRoot)
    $storePath = Join-Path $dataRoot 'decision-recovery.json'

    function Invoke-Store([string[]]$Arguments) {
        $saved = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $storeScript -RepositoryRoot $root @Arguments 2>&1
            $exitCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $saved
        }
        $json = @($output | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1)
        $payload = $null
        if ($json.Count -gt 0) { $payload = $json[0] | ConvertFrom-Json }
        return [pscustomobject]@{ exit_code = $exitCode; payload = $payload; raw = ($output | Out-String) }
    }

    $first = Invoke-Store @('-Action', 'New', '-Question', 'Should the R5 chain resume from the accepted save point?', '-IdempotencyKey', 'recovery-key-0001', '-StorePath', $storePath, '-Apply')
    Assert-True ($first.exit_code -eq 0) 'Seeding a pending decision failed.'
    $pendingId = [string]$first.payload.request.id

    $crashScript = Join-Path $dataRoot 'crash-writer.ps1'
    $crashBody = @'
param([string]$StoreScript, [string]$StorePath)
for ($i = 0; $i -lt 200; $i++) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File $StoreScript -Action New -Question "Crash probe $i" -IdempotencyKey ("crash-key-{0:D4}" -f $i) -StorePath $StorePath -Apply | Out-Null
}
'@
    [IO.File]::WriteAllText($crashScript, $crashBody, $utf8)
    $process = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $crashScript), '-StoreScript', ('"{0}"' -f $storeScript), '-StorePath', ('"{0}"' -f $storePath)) -PassThru -WindowStyle Hidden
    Start-Sleep -Milliseconds 900
    if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force }
    Write-Output 'crash simulated'

    $storeText = [IO.File]::ReadAllText($storePath, $utf8Strict)
    $recovered = $storeText | ConvertFrom-Json
    Assert-True ($null -ne $recovered.requests) 'The store lost its requests collection after a crash.'
    $surviving = @($recovered.requests | Where-Object { [string]$_.id -eq $pendingId })
    Assert-True ($surviving.Count -eq 1) 'The seeded pending decision must survive a crash.'

    $tempFiles = @(Get-ChildItem -LiteralPath $dataRoot -Filter 'decision-recovery.json.writing-*' -File -ErrorAction SilentlyContinue)
    foreach ($temp in $tempFiles) { Remove-Item -LiteralPath $temp.FullName -Force }

    $listed = Invoke-Store @('-Action', 'List', '-StorePath', $storePath)
    Assert-True ($listed.exit_code -eq 0) 'A restarted process could not read the store.'
    $pending = @($listed.payload.requests | Where-Object { [string]$_.status -ceq 'pending' })
    Assert-True ($pending.Count -ge 1) 'A restarted process must see the surviving pending decision.'

    $answered = Invoke-Store @('-Action', 'Answer', '-RequestId', $pendingId, '-AnswerText', 'resume-from-accepted-save-point', '-IdempotencyKey', 'recovery-key-0002', '-StorePath', $storePath, '-Apply')
    Assert-True ($answered.exit_code -eq 0) 'A restarted process could not answer the surviving pending decision.'
    Assert-True ([string]$answered.payload.request.status -ceq 'answered') 'The surviving pending decision did not move to answered.'
    Assert-True ([bool]$answered.payload.request.authority_executed -eq $false) 'Recovery must not claim executed authority.'

    $final = [IO.File]::ReadAllText($storePath, $utf8Strict) | ConvertFrom-Json
    $finalAnswer = @($final.requests | Where-Object { [string]$_.id -eq $pendingId })[0]
    Assert-True ([string]$finalAnswer.answer_text -ceq 'resume-from-accepted-save-point') 'The recovered answer was not persisted.'
    Assert-True ([string]$finalAnswer.status -ceq 'answered') 'The recovered answer lost its terminal status.'
}
Write-Output 'Agent decision recovery test passed. Pending decision survived and was answered after restart.'
