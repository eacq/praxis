# Behavior reference: Multica task lifecycle and daemon claim semantics,
# https://github.com/multica-ai/multica at commit 90eadd94.
# This is an independent implementation; no Multica source code is copied.
# It is a host execution projection for Global Experience Agent child attempts.
# It is not an Issue source of truth, authority controller, or owner-gate bypass.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Enqueue','Get','List','Claim','RenewLease','Start','Complete','Fail','Cancel','AddComment','ReadEvents','ReadComments')]
    [string]$Operation,

    [Parameter(Mandatory = $true)]
    [string]$StorePath,

    [string]$AttemptId,
    [string]$ParentSessionId,
    [string]$ParentSavePointId,
    [string]$ChildId,
    [string]$WorkItemId,
    [string]$OwnerGateReference,
    [string]$IdempotencyKey,
    [int]$Priority = 0,
    [string]$PayloadJson = '{}',
    [string]$WorkerId,
    [string]$LeaseToken,
    [int]$LeaseSeconds = 300,
    [long]$ExpectedAttemptRevision = -1,
    [string]$ResultJson = '{}',
    [string]$FailureJson = '{}',
    [string]$AuthorizedBy,
    [string]$CommentId,
    [string]$CommentType = 'comment',
    [string]$CommentContent,
    [string]$ParentCommentId,
    [string]$ActorType = 'agent',
    [string]$ActorId,
    [string]$NowUtc
)

$ErrorActionPreference = 'Stop'
$terminalStatuses = @('completed','failed','cancelled')

function Get-NowUtc {
    if ($NowUtc) {
        $parsed = [datetimeoffset]::MinValue
        if (-not [datetimeoffset]::TryParse($NowUtc, [ref]$parsed)) { throw "NowUtc is not a valid timestamp: $NowUtc" }
        return $parsed.ToUniversalTime()
    }
    return [datetimeoffset]::UtcNow
}

function ConvertTo-IsoUtc([datetimeoffset]$Value) {
    return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
}

function Get-Sha256([string]$Value) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Value)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Assert-Value([string]$Name, [string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { throw "$Name is required for $Operation." }
}

function ConvertFrom-ObjectJson([string]$Name, [string]$Json) {
    try { $value = $Json | ConvertFrom-Json } catch { throw "$Name must be valid JSON: $($_.Exception.Message)" }
    if ($null -eq $value -or $value -is [array] -or $value -is [string] -or $value -is [ValueType]) {
        throw "$Name must be a JSON object."
    }
    return $value
}

function New-QueueState {
    $stamp = ConvertTo-IsoUtc (Get-NowUtc)
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'gea_child_attempt_host_queue'
        projection_role = 'child_attempt_execution_host'
        source_of_truth = 'global_experience_agent'
        controller_authority = 'none'
        revision = [long]0
        next_enqueue_sequence = [long]1
        created_at = $stamp
        updated_at = $stamp
        attempts = @()
    }
}

function Read-QueueState([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return New-QueueState }
    try { $state = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json } catch {
        throw "Queue state is unreadable: $($_.Exception.Message)"
    }
    if ([int]$state.schema_version -ne 1 -or [string]$state.model -ne 'gea_child_attempt_host_queue') {
        throw 'Queue state has an unsupported schema or model.'
    }
    if ([string]$state.source_of_truth -ne 'global_experience_agent' -or [string]$state.controller_authority -ne 'none') {
        throw 'Queue state does not preserve the Global Experience Agent authority boundary.'
    }
    return $state
}

function Write-QueueState([string]$Path, $State) {
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
    }
    $temp = Join-Path $directory ((Split-Path -Leaf $Path) + '.' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        $json = ($State | ConvertTo-Json -Depth 30) + [Environment]::NewLine
        [IO.File]::WriteAllText($temp, $json, [Text.UTF8Encoding]::new($false))
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            $backup = $Path + '.' + [guid]::NewGuid().ToString('N') + '.bak'
            try {
                [IO.File]::Replace($temp, $Path, $backup)
            } finally {
                if (Test-Path -LiteralPath $backup -PathType Leaf) { Remove-Item -LiteralPath $backup -Force }
            }
        } else {
            [IO.File]::Move($temp, $Path)
        }
    } finally {
        if (Test-Path -LiteralPath $temp -PathType Leaf) { Remove-Item -LiteralPath $temp -Force }
    }
}

function Add-Utf8JsonLine([string]$Path, $Value) {
    $line = ($Value | ConvertTo-Json -Depth 20 -Compress) + [Environment]::NewLine
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes($line)
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::Read)
    try {
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    } finally {
        $stream.Dispose()
    }
}

function Read-JsonLines([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @() }
    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($line in Get-Content -LiteralPath $Path -Encoding UTF8) {
        if (-not $line.Trim()) { continue }
        try { [void]$rows.Add(($line | ConvertFrom-Json)) } catch { throw "Append-only log contains malformed JSON: $Path" }
    }
    return @($rows.ToArray())
}

function Find-Attempt($State, [string]$Id) {
    Assert-Value 'AttemptId' $Id
    $matches = @($State.attempts | Where-Object { [string]$_.id -eq $Id })
    if ($matches.Count -ne 1) { throw "Child attempt was not found: $Id" }
    return $matches[0]
}

function Assert-Revision($Attempt) {
    if ($ExpectedAttemptRevision -lt 0) { throw "ExpectedAttemptRevision is required for $Operation." }
    if ([long]$Attempt.revision -ne $ExpectedAttemptRevision) {
        throw "CAS revision mismatch for $($Attempt.id): expected $ExpectedAttemptRevision, actual $($Attempt.revision)."
    }
}

function Assert-Lease($Attempt) {
    Assert-Value 'LeaseToken' $LeaseToken
    if ($null -eq $Attempt.lease -or [string]$Attempt.lease.token -ne $LeaseToken) {
        throw "Lease was lost for child attempt: $($Attempt.id)"
    }
}

function Assert-OwnerAuthority($Attempt) {
    Assert-Value 'AuthorizedBy' $AuthorizedBy
    if ([string]$Attempt.owner_gate_reference -ne $AuthorizedBy) {
        throw "Owner gate mismatch for child attempt: $($Attempt.id)"
    }
}

function New-Event($Attempt, [string]$Type, [string]$Status, $Data, [string]$EventActorType, [string]$EventActorId, [string]$Timestamp) {
    return [pscustomobject][ordered]@{
        schema_version = 1
        event_id = 'event-' + [guid]::NewGuid().ToString('N')
        type = $Type
        timestamp = $Timestamp
        parent_session_id = [string]$Attempt.parent_session_id
        parent_save_point_id = [string]$Attempt.parent_save_point_id
        child_id = [string]$Attempt.child_id
        work_item_id = [string]$Attempt.work_item_id
        attempt_id = [string]$Attempt.id
        status = $Status
        attempt_revision = [long]$Attempt.revision
        actor = [pscustomobject][ordered]@{ type = $EventActorType; id = $EventActorId }
        data = $Data
    }
}

function Save-Transition($State, $Attempt, [string]$Type, $Data, [string]$EventActorType, [string]$EventActorId, [string]$Timestamp, [string]$StatePath, [string]$EventPath) {
    $State.revision = [long]$State.revision + 1
    $State.updated_at = $Timestamp
    $event = New-Event $Attempt $Type ([string]$Attempt.status) $Data $EventActorType $EventActorId $Timestamp
    $event | Add-Member -NotePropertyName store_revision -NotePropertyValue ([long]$State.revision)
    Write-QueueState $StatePath $State
    Add-Utf8JsonLine $EventPath $event
    return [pscustomobject][ordered]@{
        status = 'ok'
        operation = $Operation
        idempotent = $false
        store_revision = [long]$State.revision
        attempt = $Attempt
        event = $event
    }
}

$resolvedStorePath = [IO.Path]::GetFullPath($StorePath)
if ([IO.Path]::GetExtension($resolvedStorePath) -ne '.json') { throw 'StorePath must name a JSON state file.' }
$storeDirectory = Split-Path -Parent $resolvedStorePath
if (-not (Test-Path -LiteralPath $storeDirectory -PathType Container)) {
    New-Item -ItemType Directory -Force -Path $storeDirectory | Out-Null
}
$eventsPath = Join-Path $storeDirectory 'child-attempt-events.jsonl'
$commentsPath = Join-Path $storeDirectory 'child-attempt-comments.jsonl'
$mutexName = 'Local\CodexGeaChildAttemptQueue-' + (Get-Sha256 $resolvedStorePath).Substring(0, 32)
$mutex = [Threading.Mutex]::new($false, $mutexName)
$hasMutex = $false

try {
    try { $hasMutex = $mutex.WaitOne([TimeSpan]::FromSeconds(30)) } catch [Threading.AbandonedMutexException] { $hasMutex = $true }
    if (-not $hasMutex) { throw 'Timed out waiting for the child-attempt queue lock.' }

    $state = Read-QueueState $resolvedStorePath
    $now = Get-NowUtc
    $timestamp = ConvertTo-IsoUtc $now

    switch ($Operation) {
        'Get' {
            $attempt = Find-Attempt $state $AttemptId
            [pscustomobject][ordered]@{status='ok';operation='Get';store_revision=[long]$state.revision;attempt=$attempt}
            break
        }
        'List' {
            $ordered = @($state.attempts | Sort-Object @{Expression={[int]$_.priority};Descending=$true}, @{Expression={[long]$_.enqueue_sequence};Descending=$false})
            [pscustomobject][ordered]@{
                status = 'ok'
                operation = 'List'
                store_revision = [long]$state.revision
                source_of_truth = [string]$state.source_of_truth
                controller_authority = [string]$state.controller_authority
                attempts = $ordered
            }
            break
        }
        'ReadEvents' {
            [pscustomobject][ordered]@{status='ok';operation='ReadEvents';events=@(Read-JsonLines $eventsPath)}
            break
        }
        'ReadComments' {
            [pscustomobject][ordered]@{status='ok';operation='ReadComments';comments=@(Read-JsonLines $commentsPath)}
            break
        }
        'Enqueue' {
            foreach ($required in @(
                @('ParentSessionId',$ParentSessionId), @('ParentSavePointId',$ParentSavePointId),
                @('ChildId',$ChildId), @('WorkItemId',$WorkItemId),
                @('OwnerGateReference',$OwnerGateReference), @('IdempotencyKey',$IdempotencyKey)
            )) { Assert-Value $required[0] $required[1] }
            $existing = @($state.attempts | Where-Object { [string]$_.idempotency_key -eq $IdempotencyKey })
            if ($existing.Count -gt 0) {
                $same = $existing[0]
                if ([string]$same.parent_session_id -ne $ParentSessionId -or [string]$same.child_id -ne $ChildId -or [string]$same.work_item_id -ne $WorkItemId) {
                    throw 'IdempotencyKey is already bound to a different GEA child attempt.'
                }
                [pscustomobject][ordered]@{status='ok';operation='Enqueue';idempotent=$true;store_revision=[long]$state.revision;attempt=$same}
                break
            }
            if (-not $AttemptId) { $AttemptId = 'attempt-' + [guid]::NewGuid().ToString('N') }
            if (@($state.attempts | Where-Object { [string]$_.id -eq $AttemptId }).Count -gt 0) { throw "AttemptId already exists: $AttemptId" }
            $payload = ConvertFrom-ObjectJson 'PayloadJson' $PayloadJson
            $attempt = [pscustomobject][ordered]@{
                schema_version = 1
                id = $AttemptId
                parent_session_id = $ParentSessionId
                parent_save_point_id = $ParentSavePointId
                child_id = $ChildId
                work_item_id = $WorkItemId
                owner_gate_reference = $OwnerGateReference
                authority_mode = 'inherited_not_expanded'
                projection_only = $true
                idempotency_key = $IdempotencyKey
                status = 'queued'
                revision = [long]1
                priority = $Priority
                enqueue_sequence = [long]$state.next_enqueue_sequence
                attempt_count = 0
                enqueued_at = $timestamp
                updated_at = $timestamp
                started_at = $null
                finished_at = $null
                lease = $null
                payload = $payload
                terminal = $null
            }
            $state.next_enqueue_sequence = [long]$state.next_enqueue_sequence + 1
            $state.attempts = @($state.attempts) + @($attempt)
            Save-Transition $state $attempt 'child_attempt:queued' ([pscustomobject]@{priority=$Priority;projection_only=$true}) 'controller' $OwnerGateReference $timestamp $resolvedStorePath $eventsPath
            break
        }
        'Claim' {
            Assert-Value 'WorkerId' $WorkerId
            if ($LeaseSeconds -lt 1 -or $LeaseSeconds -gt 86400) { throw 'LeaseSeconds must be between 1 and 86400.' }
            if ($AttemptId) {
                $attempt = Find-Attempt $state $AttemptId
            } else {
                $attempt = @($state.attempts | Where-Object { [string]$_.status -eq 'queued' } | Sort-Object @{Expression={[int]$_.priority};Descending=$true}, @{Expression={[long]$_.enqueue_sequence};Descending=$false} | Select-Object -First 1)[0]
                if ($null -eq $attempt) { [pscustomobject]@{status='empty';operation='Claim';store_revision=[long]$state.revision}; break }
            }
            Assert-Revision $attempt
            $reclaimed = $false
            if ([string]$attempt.status -ne 'queued') {
                if (@('claimed','running') -notcontains [string]$attempt.status -or $null -eq $attempt.lease) { throw "Attempt is not claimable from status: $($attempt.status)" }
                $expires = [datetimeoffset]::Parse([string]$attempt.lease.expires_at)
                if ($expires -gt $now) { throw "Attempt lease is still active: $($attempt.id)" }
                $reclaimed = $true
            }
            $token = [guid]::NewGuid().ToString('N')
            $attempt.status = 'claimed'
            $attempt.revision = [long]$attempt.revision + 1
            $attempt.attempt_count = [int]$attempt.attempt_count + 1
            $attempt.updated_at = $timestamp
            $attempt.lease = [pscustomobject][ordered]@{
                token = $token
                worker_id = $WorkerId
                acquired_at = $timestamp
                renewed_at = $timestamp
                expires_at = ConvertTo-IsoUtc ($now.AddSeconds($LeaseSeconds))
            }
            Save-Transition $state $attempt 'child_attempt:claimed' ([pscustomobject]@{worker_id=$WorkerId;lease_seconds=$LeaseSeconds;reclaimed=$reclaimed;attempt_count=[int]$attempt.attempt_count}) 'worker' $WorkerId $timestamp $resolvedStorePath $eventsPath
            break
        }
        'RenewLease' {
            Assert-Value 'WorkerId' $WorkerId
            if ($LeaseSeconds -lt 1 -or $LeaseSeconds -gt 86400) { throw 'LeaseSeconds must be between 1 and 86400.' }
            $attempt = Find-Attempt $state $AttemptId
            Assert-Revision $attempt
            Assert-Lease $attempt
            if (@('claimed','running') -notcontains [string]$attempt.status) { throw "Lease cannot be renewed from status: $($attempt.status)" }
            if ([string]$attempt.lease.worker_id -ne $WorkerId) { throw "Worker does not own the lease: $WorkerId" }
            $attempt.revision = [long]$attempt.revision + 1
            $attempt.updated_at = $timestamp
            $attempt.lease.renewed_at = $timestamp
            $attempt.lease.expires_at = ConvertTo-IsoUtc ($now.AddSeconds($LeaseSeconds))
            Save-Transition $state $attempt 'child_attempt:lease_renewed' ([pscustomobject]@{worker_id=$WorkerId;lease_seconds=$LeaseSeconds}) 'worker' $WorkerId $timestamp $resolvedStorePath $eventsPath
            break
        }
        'Start' {
            Assert-Value 'WorkerId' $WorkerId
            $attempt = Find-Attempt $state $AttemptId
            if ([string]$attempt.status -eq 'running' -and $null -ne $attempt.lease -and [string]$attempt.lease.token -eq $LeaseToken) {
                [pscustomobject][ordered]@{status='ok';operation='Start';idempotent=$true;store_revision=[long]$state.revision;attempt=$attempt}; break
            }
            Assert-Revision $attempt
            Assert-Lease $attempt
            if ([string]$attempt.status -ne 'claimed') { throw "Attempt cannot start from status: $($attempt.status)" }
            if ([string]$attempt.lease.worker_id -ne $WorkerId) { throw "Worker does not own the lease: $WorkerId" }
            if ([datetimeoffset]::Parse([string]$attempt.lease.expires_at) -le $now) { throw "Attempt lease expired before start: $($attempt.id)" }
            $attempt.status = 'running'
            $attempt.revision = [long]$attempt.revision + 1
            $attempt.updated_at = $timestamp
            if (-not $attempt.started_at) { $attempt.started_at = $timestamp }
            Save-Transition $state $attempt 'child_attempt:running' ([pscustomobject]@{worker_id=$WorkerId}) 'worker' $WorkerId $timestamp $resolvedStorePath $eventsPath
            break
        }
        { $_ -in @('Complete','Fail') } {
            $attempt = Find-Attempt $state $AttemptId
            $desiredStatus = if ($Operation -eq 'Complete') { 'completed' } else { 'failed' }
            $terminalJson = if ($Operation -eq 'Complete') { $ResultJson } else { $FailureJson }
            $terminalObject = ConvertFrom-ObjectJson ($Operation + 'Json') $terminalJson
            $terminalHash = Get-Sha256 ($terminalObject | ConvertTo-Json -Depth 20 -Compress)
            $leaseTokenHash = Get-Sha256 $LeaseToken
            if ([string]$attempt.status -eq $desiredStatus -and $null -ne $attempt.terminal -and [string]$attempt.terminal.payload_hash -eq $terminalHash -and [string]$attempt.terminal.lease_token_hash -eq $leaseTokenHash) {
                [pscustomobject][ordered]@{status='ok';operation=$Operation;idempotent=$true;store_revision=[long]$state.revision;attempt=$attempt}; break
            }
            Assert-Revision $attempt
            Assert-Lease $attempt
            if ([string]$attempt.status -ne 'running') { throw "Attempt cannot become $desiredStatus from status: $($attempt.status)" }
            if ([datetimeoffset]::Parse([string]$attempt.lease.expires_at) -le $now) { throw "Attempt lease expired before terminal write: $($attempt.id)" }
            $attempt.status = $desiredStatus
            $attempt.revision = [long]$attempt.revision + 1
            $attempt.updated_at = $timestamp
            $attempt.finished_at = $timestamp
            $workerOwner = [string]$attempt.lease.worker_id
            $attempt.terminal = [pscustomobject][ordered]@{kind=$desiredStatus;payload=$terminalObject;payload_hash=$terminalHash;lease_token_hash=$leaseTokenHash;authorized_by=[string]$attempt.owner_gate_reference}
            $attempt.lease = $null
            $type = 'child_attempt:' + $desiredStatus
            Save-Transition $state $attempt $type ([pscustomobject]@{payload_hash=$terminalHash;owner_gate_reference=[string]$attempt.owner_gate_reference}) 'worker' $workerOwner $timestamp $resolvedStorePath $eventsPath
            break
        }
        'Cancel' {
            $attempt = Find-Attempt $state $AttemptId
            Assert-OwnerAuthority $attempt
            if ([string]$attempt.status -eq 'cancelled' -and $null -ne $attempt.terminal -and [string]$attempt.terminal.authorized_by -eq $AuthorizedBy) {
                [pscustomobject][ordered]@{status='ok';operation='Cancel';idempotent=$true;store_revision=[long]$state.revision;attempt=$attempt}; break
            }
            Assert-Revision $attempt
            if ($terminalStatuses -contains [string]$attempt.status) { throw "Terminal attempt cannot be cancelled from status: $($attempt.status)" }
            $attempt.status = 'cancelled'
            $attempt.revision = [long]$attempt.revision + 1
            $attempt.updated_at = $timestamp
            $attempt.finished_at = $timestamp
            $attempt.terminal = [pscustomobject][ordered]@{kind='cancelled';payload=[pscustomobject]@{};payload_hash=(Get-Sha256 '{}');lease_token_hash=$null;authorized_by=$AuthorizedBy}
            $attempt.lease = $null
            Save-Transition $state $attempt 'child_attempt:cancelled' ([pscustomobject]@{owner_gate_reference=$AuthorizedBy}) 'controller' $AuthorizedBy $timestamp $resolvedStorePath $eventsPath
            break
        }
        'AddComment' {
            foreach ($required in @(@('AttemptId',$AttemptId),@('CommentId',$CommentId),@('CommentContent',$CommentContent),@('ActorId',$ActorId))) { Assert-Value $required[0] $required[1] }
            $attempt = Find-Attempt $state $AttemptId
            $comments = @(Read-JsonLines $commentsPath)
            $existing = @($comments | Where-Object { [string]$_.comment_id -eq $CommentId })
            if ($existing.Count -gt 0) {
                if ([string]$existing[0].attempt_id -ne $AttemptId -or [string]$existing[0].content_hash -ne (Get-Sha256 $CommentContent)) { throw 'CommentId is already bound to different content or attempt.' }
                [pscustomobject][ordered]@{status='ok';operation='AddComment';idempotent=$true;comment=$existing[0]}; break
            }
            $comment = [pscustomobject][ordered]@{
                schema_version = 1
                comment_id = $CommentId
                type = $CommentType
                timestamp = $timestamp
                parent_session_id = [string]$attempt.parent_session_id
                parent_save_point_id = [string]$attempt.parent_save_point_id
                child_id = [string]$attempt.child_id
                work_item_id = [string]$attempt.work_item_id
                attempt_id = [string]$attempt.id
                parent_comment_id = if ($ParentCommentId) { $ParentCommentId } else { $null }
                actor = [pscustomobject][ordered]@{type=$ActorType;id=$ActorId}
                content = $CommentContent
                content_hash = Get-Sha256 $CommentContent
            }
            Add-Utf8JsonLine $commentsPath $comment
            $event = New-Event $attempt 'child_attempt:commented' ([string]$attempt.status) ([pscustomobject]@{comment_id=$CommentId;comment_type=$CommentType;content_hash=[string]$comment.content_hash}) $ActorType $ActorId $timestamp
            $event | Add-Member -NotePropertyName store_revision -NotePropertyValue ([long]$state.revision)
            Add-Utf8JsonLine $eventsPath $event
            [pscustomobject][ordered]@{status='ok';operation='AddComment';idempotent=$false;comment=$comment;event=$event}
            break
        }
    }
} finally {
    if ($hasMutex) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
