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
    $storePath = Join-Path $dataRoot 'decision-requests.json'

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
        return [pscustomobject]@{ exit_code = $exitCode; payload = $payload; raw = $output }
    }

    $base = @('-StorePath', $storePath, '-Apply')
    $created = Invoke-Store (@('-Action', 'New', '-Question', 'Which owner should verify the R5 UI chain?', '-WorkItemId', 'workspace-task-probe-1', '-IdempotencyKey', 'decision-key-0001') + $base)
    Assert-True ($created.exit_code -eq 0) "Decision request creation failed: $($created.raw | Out-String)"
    $requestId = [string]$created.payload.request.id
    Assert-True (-not [string]::IsNullOrWhiteSpace($requestId)) 'Decision request has no id.'
    Assert-True ([string]$created.payload.request.status -ceq 'pending') 'New decision request must be pending.'
    Assert-True ([int]$created.payload.request.retention_hours -eq 168) 'Decision request retention must follow the contract (168 hours).'
    Assert-True ([bool]$created.payload.request.authority_executed -eq $false) 'A pending request must not claim executed authority.'
    Assert-True ([string]$created.payload.request.expires_at -ne '') 'Decision request must carry an expiry timestamp.'

    $replayed = Invoke-Store (@('-Action', 'New', '-Question', 'Which owner should verify the R5 UI chain?', '-WorkItemId', 'workspace-task-probe-1', '-IdempotencyKey', 'decision-key-0001') + $base)
    Assert-True ($replayed.exit_code -eq 0) 'Decision request replay failed.'
    Assert-True ([bool]$replayed.payload.replayed) 'Repeated idempotency key must be reported as a replay.'
    Assert-True ([string]$replayed.payload.request.id -ceq $requestId) 'Replay returned a different request id.'

    $conflict = Invoke-Store (@('-Action', 'New', '-Question', 'A different question for the same key.', '-IdempotencyKey', 'decision-key-0001') + $base)
    Assert-True ($conflict.exit_code -ne 0) 'Reusing an idempotency key with different content must be rejected.'
    Assert-True ((($conflict.raw | Out-String)) -match 'conflicting') 'Conflict rejection did not explain the conflict.'

    $answered = Invoke-Store (@('-Action', 'Answer', '-RequestId', $requestId, '-AnswerText', 'codex-architecture-iteration', '-IdempotencyKey', 'decision-key-0002') + $base)
    Assert-True ($answered.exit_code -eq 0) 'Answering a decision request failed.'
    Assert-True ([string]$answered.payload.request.status -ceq 'answered') 'Answered request must move to answered.'
    Assert-True ([bool]$answered.payload.request.authority_executed -eq $false) 'A response must never claim executed authority.'

    $secondAnswer = Invoke-Store (@('-Action', 'Answer', '-RequestId', $requestId, '-AnswerText', 'codex-task-execution', '-IdempotencyKey', 'decision-key-0003') + $base)
    Assert-True ($secondAnswer.exit_code -ne 0) 'Answered requests must not accept a second answer.'

    $expirePending = Invoke-Store @('-Action', 'Expire', '-StorePath', $storePath, '-NowOffsetHours', '0', '-Apply')
    Assert-True ($expirePending.exit_code -eq 0) 'Expiry pass failed.'
    Assert-True ([int]$expirePending.payload.expired_count -eq 0) 'Answered requests must not be expired.'

    $pending = Invoke-Store (@('-Action', 'New', '-Question', 'Should the archive be pruned later?', '-IdempotencyKey', 'decision-key-0004') + $base)
    $pendingId = [string]$pending.payload.request.id
    $expired = Invoke-Store @('-Action', 'Expire', '-StorePath', $storePath, '-NowOffsetHours', '169', '-Apply')
    Assert-True ($expired.exit_code -eq 0) 'Expiry pass over an aged store failed.'
    Assert-True ([int]$expired.payload.expired_count -eq 1) 'A pending request older than the retention window must be expired.'
    $listed = Invoke-Store @('-Action', 'List', '-StorePath', $storePath)
    $expiredRequest = @($listed.payload.requests | Where-Object { [string]$_.id -eq $pendingId })
    Assert-True ($expiredRequest.Count -eq 1 -and [string]$expiredRequest[0].status -ceq 'expired') 'Expired request was not marked expired in place.'
    $expiredListed = @($listed.payload.requests | Where-Object { [string]$_.status -ceq 'expired' })
    Assert-True ($expiredListed.Count -eq 1) 'Expired requests must be marked, not deleted.'

    $raw = [IO.File]::ReadAllText($storePath, $utf8Strict)
    [IO.File]::WriteAllText($storePath, $raw.Substring(0, [Math]::Max(20, [int]($raw.Length / 2))), $utf8)
    $corrupt = Invoke-Store @('-Action', 'List', '-StorePath', $storePath)
    Assert-True ($corrupt.exit_code -ne 0) 'A malformed decision store must be refused, not overwritten.'
    Assert-True ((($corrupt.raw | Out-String)) -match 'malformed') 'Malformed store rejection did not explain the refusal.'
}
Write-Output 'Agent decision request store contract test passed.'
