[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$queueScript = Join-Path $root 'agent\40-runtime\Invoke-AgentChildAttemptQueue.ps1'
$testRoot = Join-Path $root ('.runtime\tmp\agent-child-attempt-queue-' + [guid]::NewGuid().ToString('N'))
$storePath = Join-Path $testRoot 'queue.json'

function Invoke-Queue([hashtable]$Arguments) {
    $result = & $queueScript @Arguments
    if ($null -eq $result) { throw "Queue operation returned no result: $($Arguments.Operation)" }
    return $result
}

function Assert-Throws([scriptblock]$Action, [string]$Pattern) {
    $threw = $false
    try { & $Action | Out-Null } catch {
        $threw = $true
        if ($_.Exception.Message -notmatch $Pattern) { throw "Expected error matching '$Pattern', got: $($_.Exception.Message)" }
    }
    if (-not $threw) { throw "Expected operation to fail with: $Pattern" }
}

New-Item -ItemType Directory -Force -Path $testRoot | Out-Null
try {
    $common = @{StorePath=$storePath;AttemptId='attempt-1';ParentSessionId='gea-session-1';ParentSavePointId='save-1';ChildId='child-1';WorkItemId='work-1';OwnerGateReference='owner-gate-1';IdempotencyKey='enqueue-1';Priority=7;PayloadJson='{"scope":"fixture"}';NowUtc='2026-08-11T01:00:00Z'}
    $enqueued = Invoke-Queue (@{Operation='Enqueue'} + $common)
    if ($enqueued.attempt.status -ne 'queued' -or $enqueued.attempt.revision -ne 1 -or -not $enqueued.attempt.projection_only) { throw 'Enqueue did not create the expected projection-only queued attempt.' }
    if ($enqueued.attempt.parent_session_id -ne 'gea-session-1' -or $enqueued.attempt.parent_save_point_id -ne 'save-1' -or $enqueued.attempt.authority_mode -ne 'inherited_not_expanded') { throw 'Enqueue did not bind the attempt to GEA durable authority.' }

    $repeatEnqueue = Invoke-Queue (@{Operation='Enqueue'} + $common)
    if (-not $repeatEnqueue.idempotent -or $repeatEnqueue.attempt.id -ne 'attempt-1') { throw 'Enqueue idempotency failed.' }

    $claimed = Invoke-Queue @{Operation='Claim';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-a';ExpectedAttemptRevision=1;LeaseSeconds=60;NowUtc='2026-08-11T01:00:01Z'}
    if ($claimed.attempt.status -ne 'claimed' -or $claimed.attempt.attempt_count -ne 1 -or -not $claimed.attempt.lease.token) { throw 'Claim did not establish the first lease.' }
    $firstToken = [string]$claimed.attempt.lease.token

    Assert-Throws { Invoke-Queue @{Operation='Claim';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-b';ExpectedAttemptRevision=1;LeaseSeconds=60;NowUtc='2026-08-11T01:00:02Z'} } 'CAS revision mismatch'
    Assert-Throws { Invoke-Queue @{Operation='Claim';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-b';ExpectedAttemptRevision=2;LeaseSeconds=60;NowUtc='2026-08-11T01:00:02Z'} } 'lease is still active'

    $running = Invoke-Queue @{Operation='Start';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-a';LeaseToken=$firstToken;ExpectedAttemptRevision=2;NowUtc='2026-08-11T01:00:03Z'}
    if ($running.attempt.status -ne 'running' -or $running.attempt.revision -ne 3) { throw 'Start did not move the claimed attempt to running.' }
    $repeatStart = Invoke-Queue @{Operation='Start';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-a';LeaseToken=$firstToken;ExpectedAttemptRevision=2;NowUtc='2026-08-11T01:00:04Z'}
    if (-not $repeatStart.idempotent) { throw 'Start was not idempotent.' }

    $reclaimed = Invoke-Queue @{Operation='Claim';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-b';ExpectedAttemptRevision=3;LeaseSeconds=60;NowUtc='2026-08-11T01:01:02Z'}
    $secondToken = [string]$reclaimed.attempt.lease.token
    if ($reclaimed.attempt.status -ne 'claimed' -or $reclaimed.attempt.attempt_count -ne 2 -or $secondToken -eq $firstToken) { throw 'Expired lease reclaim did not rotate ownership and attempt count.' }
    Assert-Throws { Invoke-Queue @{Operation='Complete';StorePath=$storePath;AttemptId='attempt-1';LeaseToken=$firstToken;ExpectedAttemptRevision=4;ResultJson='{"ok":true}';NowUtc='2026-08-11T01:01:03Z'} } 'Lease was lost'

    $runningAgain = Invoke-Queue @{Operation='Start';StorePath=$storePath;AttemptId='attempt-1';WorkerId='daemon-b';LeaseToken=$secondToken;ExpectedAttemptRevision=4;NowUtc='2026-08-11T01:01:03Z'}
    $completed = Invoke-Queue @{Operation='Complete';StorePath=$storePath;AttemptId='attempt-1';LeaseToken=$secondToken;ExpectedAttemptRevision=5;ResultJson='{"ok":true}';NowUtc='2026-08-11T01:01:04Z'}
    if ($completed.attempt.status -ne 'completed' -or $completed.attempt.terminal.kind -ne 'completed' -or $null -ne $completed.attempt.lease -or -not $completed.attempt.terminal.lease_token_hash) { throw 'Complete did not persist a terminal result and retire its raw lease.' }
    $repeatComplete = Invoke-Queue @{Operation='Complete';StorePath=$storePath;AttemptId='attempt-1';LeaseToken=$secondToken;ExpectedAttemptRevision=5;ResultJson='{"ok":true}';NowUtc='2026-08-11T01:01:05Z'}
    if (-not $repeatComplete.idempotent) { throw 'Complete was not idempotent.' }
    Assert-Throws { Invoke-Queue @{Operation='Fail';StorePath=$storePath;AttemptId='attempt-1';LeaseToken=$secondToken;ExpectedAttemptRevision=6;FailureJson='{"reason":"late"}';NowUtc='2026-08-11T01:01:05Z'} } 'Lease was lost'

    $comment = Invoke-Queue @{Operation='AddComment';StorePath=$storePath;AttemptId='attempt-1';CommentId='comment-1';CommentType='result_note';CommentContent='verified fixture';ActorType='agent';ActorId='child-1';NowUtc='2026-08-11T01:01:06Z'}
    $repeatComment = Invoke-Queue @{Operation='AddComment';StorePath=$storePath;AttemptId='attempt-1';CommentId='comment-1';CommentType='result_note';CommentContent='verified fixture';ActorType='agent';ActorId='child-1';NowUtc='2026-08-11T01:01:07Z'}
    if ($comment.idempotent -or -not $repeatComment.idempotent) { throw 'Append-only comment idempotency failed.' }

    $second = Invoke-Queue @{Operation='Enqueue';StorePath=$storePath;AttemptId='attempt-2';ParentSessionId='gea-session-1';ParentSavePointId='save-1';ChildId='child-2';WorkItemId='work-2';OwnerGateReference='owner-gate-1';IdempotencyKey='enqueue-2';Priority=1;PayloadJson='{}';NowUtc='2026-08-11T01:02:00Z'}
    Assert-Throws { Invoke-Queue @{Operation='Cancel';StorePath=$storePath;AttemptId='attempt-2';ExpectedAttemptRevision=1;AuthorizedBy='wrong-gate';NowUtc='2026-08-11T01:02:01Z'} } 'Owner gate mismatch'
    $cancelled = Invoke-Queue @{Operation='Cancel';StorePath=$storePath;AttemptId='attempt-2';ExpectedAttemptRevision=1;AuthorizedBy='owner-gate-1';NowUtc='2026-08-11T01:02:01Z'}
    $repeatCancel = Invoke-Queue @{Operation='Cancel';StorePath=$storePath;AttemptId='attempt-2';ExpectedAttemptRevision=1;AuthorizedBy='owner-gate-1';NowUtc='2026-08-11T01:02:02Z'}
    if ($cancelled.attempt.status -ne 'cancelled' -or -not $repeatCancel.idempotent) { throw 'Owner-gated cancellation idempotency failed.' }

    $third = Invoke-Queue @{Operation='Enqueue';StorePath=$storePath;AttemptId='attempt-3';ParentSessionId='gea-session-1';ParentSavePointId='save-1';ChildId='child-3';WorkItemId='work-3';OwnerGateReference='owner-gate-1';IdempotencyKey='enqueue-3';Priority=2;PayloadJson='{}';NowUtc='2026-08-11T01:03:00Z'}
    $thirdClaim = Invoke-Queue @{Operation='Claim';StorePath=$storePath;AttemptId='attempt-3';WorkerId='daemon-c';ExpectedAttemptRevision=1;LeaseSeconds=30;NowUtc='2026-08-11T01:03:01Z'}
    $thirdToken = [string]$thirdClaim.attempt.lease.token
    $renewed = Invoke-Queue @{Operation='RenewLease';StorePath=$storePath;AttemptId='attempt-3';WorkerId='daemon-c';LeaseToken=$thirdToken;ExpectedAttemptRevision=2;LeaseSeconds=60;NowUtc='2026-08-11T01:03:02Z'}
    if ($renewed.attempt.lease.expires_at -ne '2026-08-11T01:04:02.000Z') { throw 'Lease renewal did not extend the owned lease.' }
    $thirdRunning = Invoke-Queue @{Operation='Start';StorePath=$storePath;AttemptId='attempt-3';WorkerId='daemon-c';LeaseToken=$thirdToken;ExpectedAttemptRevision=3;NowUtc='2026-08-11T01:03:03Z'}
    $failed = Invoke-Queue @{Operation='Fail';StorePath=$storePath;AttemptId='attempt-3';LeaseToken=$thirdToken;ExpectedAttemptRevision=4;FailureJson='{"reason":"fixture_failure"}';NowUtc='2026-08-11T01:03:04Z'}
    $repeatFail = Invoke-Queue @{Operation='Fail';StorePath=$storePath;AttemptId='attempt-3';LeaseToken=$thirdToken;ExpectedAttemptRevision=4;FailureJson='{"reason":"fixture_failure"}';NowUtc='2026-08-11T01:03:05Z'}
    if ($failed.attempt.status -ne 'failed' -or -not $repeatFail.idempotent) { throw 'Fail did not persist an idempotent terminal outcome.' }

    $events = Invoke-Queue @{Operation='ReadEvents';StorePath=$storePath}
    $comments = Invoke-Queue @{Operation='ReadComments';StorePath=$storePath}
    $eventTypes = @($events.events | ForEach-Object { [string]$_.type })
    foreach ($required in @('child_attempt:queued','child_attempt:claimed','child_attempt:lease_renewed','child_attempt:running','child_attempt:completed','child_attempt:failed','child_attempt:cancelled','child_attempt:commented')) {
        if ($eventTypes -notcontains $required) { throw "Append-only event log omitted: $required" }
    }
    if (@($comments.comments).Count -ne 1 -or @($events.events | Where-Object type -eq 'child_attempt:commented').Count -ne 1) { throw 'Comment retry appended a duplicate row or event.' }
    $eventBytes = [IO.File]::ReadAllBytes((Join-Path $testRoot 'child-attempt-events.jsonl'))
    if ($eventBytes.Length -ge 3 -and $eventBytes[0] -eq 0xEF -and $eventBytes[1] -eq 0xBB -and $eventBytes[2] -eq 0xBF) { throw 'Event log must be UTF-8 without BOM.' }

    $listed = Invoke-Queue @{Operation='List';StorePath=$storePath}
    if ($listed.source_of_truth -ne 'global_experience_agent' -or $listed.controller_authority -ne 'none') { throw 'Queue promoted itself into a second controller.' }
    if (@($listed.attempts).Count -ne 3) { throw 'Queue list did not return all child attempts.' }

    [pscustomobject][ordered]@{
        status = 'passed'
        model = 'agent-child-attempt-queue-test'
        source_of_truth = $listed.source_of_truth
        controller_authority = $listed.controller_authority
        enqueue_idempotent = $true
        cas_revision_guard = $true
        active_lease_guard = $true
        stale_lease_reclaim = $true
        lease_renewal = $true
        old_lease_terminal_rejected = $true
        running_idempotent = $true
        terminal_idempotent = $true
        failure_terminal_idempotent = $true
        owner_gated_cancel = $true
        append_only_events = @($events.events).Count
        append_only_comments = @($comments.comments).Count
        utf8_without_bom = $true
        real_codex_started = $false
    } | ConvertTo-Json -Depth 5
} finally {
    if (Test-Path -LiteralPath $testRoot -PathType Container) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
