[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$sessionsRoot = Join-Path $root '.codex\project\agent-sessions'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Convert-ProjectorOutput([object[]]$Lines) {
    $text = (@($Lines) | ForEach-Object { [string]$_ }) -join "`n"
    $start = $text.IndexOf('{')
    Assert-True ($start -ge 0) "The projector produced no JSON payload: $text"
    return ($text.Substring($start) | ConvertFrom-Json)
}

function Invoke-Projection([string[]]$ExtraArguments) {
    $arguments = @('-RepositoryRoot', $root, '-SessionId', $script:sessionId, '-OutputRoot', $verifyRoot, '-SkipCodexProbe', '-SkipView') + $ExtraArguments
    $raw = & powershell -NoProfile -ExecutionPolicy Bypass -File $projector @arguments 2>&1
    Assert-True ($LASTEXITCODE -eq 0) "The projector failed: $(($raw | Out-String).Trim())"
    return Convert-ProjectorOutput $raw
}

. (Join-Path $PSScriptRoot 'WorkspaceTestScope.ps1')
Invoke-WorkspaceTestScope -RepositoryRoot $root -Run {
    param($verifyRoot)
    $session = Get-ChildItem -LiteralPath $sessionsRoot -Directory |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'state.json') -PathType Leaf } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    Assert-True ($null -ne $session) 'A durable agent session is required to project decision requests.'
    $script:sessionId = $session.Name

    $baseline = Invoke-Projection @()
    $workItem = @($baseline.work_items) | Select-Object -First 1
    Assert-True ($null -ne $workItem) 'The workspace projection must expose at least one work item.'
    $workItemId = [string]$workItem.id

    $requestsPath = Join-Path $verifyRoot 'decision-requests-fixture.json'
    $now = [DateTime]::UtcNow.ToString('o')
    $fixture = [ordered]@{
        schema_version = 1
        updated_at = $now
        requests = @(
            [ordered]@{ id = 'decision-fixture-pending'; kind = 'ask'; status = 'pending'; work_item_id = $workItemId; question = 'Should the fixture milestone be split?'; created_at = $now; expires_at = [DateTime]::UtcNow.AddHours(48).ToString('o') },
            [ordered]@{ id = 'decision-fixture-answered'; kind = 'approve'; status = 'answered'; work_item_id = $workItemId; question = 'Approve the fixture change?'; created_at = $now; answered_at = $now; response_value = 'approved' },
            [ordered]@{ id = 'decision-fixture-orphan'; kind = 'ask'; status = 'pending'; work_item_id = 'workspace-task-unknown-fixture'; question = 'Orphan decision request'; created_at = $now }
        )
    }
    [IO.File]::WriteAllText($requestsPath, ($fixture | ConvertTo-Json -Depth 8), (New-Object System.Text.UTF8Encoding($false)))

    try {
        $projected = Invoke-Projection @('-DecisionRequestsPath', $requestsPath)
        $target = @($projected.work_items | Where-Object { [string]$_.id -eq $workItemId }) | Select-Object -First 1
        Assert-True ($null -ne $target) 'The projected work item disappeared after adding decision requests.'
        $requests = @($target.decision_requests)
        Assert-True ($requests.Count -eq 2) "The work item must expose its two decision requests; found $($requests.Count)."
        Assert-True (@($requests | ForEach-Object { [string]$_.id }) -contains 'decision-fixture-pending') 'The pending decision request is missing from the work item.'
        Assert-True (@($requests | ForEach-Object { [string]$_.id }) -contains 'decision-fixture-answered') 'The answered decision request is missing from the work item history.'
        Assert-True ([int]$target.pending_decision_count -eq 1) "pending_decision_count must be 1; got $($target.pending_decision_count)."

        $decisionAttention = @($projected.attention_items | Where-Object { [string]$_.kind -eq 'decision-request' })
        Assert-True ($decisionAttention.Count -eq 2) "Both pending decision requests must raise attention; found $($decisionAttention.Count)."
        $attached = @($decisionAttention | Where-Object { [string]$_.request_id -eq 'decision-fixture-pending' }) | Select-Object -First 1
        Assert-True ($null -ne $attached) 'The pending decision request did not raise attention.'
        Assert-True ([string]$attached.work_item_id -eq $workItemId) 'Decision attention lost its work item binding.'
        Assert-True ([string]$attached.summary -like '*Should the fixture milestone be split?*') 'Decision attention hides the question text.'
        Assert-True (@($decisionAttention | ForEach-Object { [string]$_.request_id }) -contains 'decision-fixture-orphan') 'A pending request without a known work item must still raise attention.'

        $clean = Invoke-Projection @()
        $cleanTarget = @($clean.work_items | Where-Object { [string]$_.id -eq $workItemId }) | Select-Object -First 1
        if ($null -ne $cleanTarget.PSObject.Properties['decision_requests']) {
            Assert-True (@($cleanTarget.decision_requests).Count -eq 0) 'Without a store the projection must not invent decision requests.'
        }

        [ordered]@{
            status = 'passed'
            session_id = $sessionId
            work_item_id = $workItemId
            attached_requests = @($requests | ForEach-Object { [string]$_.id })
            attention_entries = @($decisionAttention | ForEach-Object { [string]$_.request_id })
            pending_count = [int]$target.pending_decision_count
        } | ConvertTo-Json -Depth 6 -Compress
    } finally {
        Remove-Item -LiteralPath $requestsPath -Force -ErrorAction SilentlyContinue
    }
}
