[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Refresh', 'InspectRecovery', 'Resume', 'Continue', 'RouteOwner', 'QueueList', 'MoveWorkItem', 'UpdateWorkItemSettings', 'AskWorkItem', 'SaveWorkItem', 'RepairError', 'RepairErrorCluster', 'CreateWorkItem', 'ArchiveWorkItem', 'PlanWorkItem', 'DecomposeWorkItem', 'AnswerDecision', 'SetWorkItemPlan', 'DecisionRequestNew')]
    [string]$Action,
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [string]$SessionId,
    [string]$Owner,
    [string]$WorkItemId,
    [ValidateSet('backlog', 'ready', 'in_progress', 'review', 'attention', 'completed', 'cancelled')]
    [string]$TargetStatus,
    [int]$Position = -1,
    [string]$SettingsJson,
    [string]$Question,
    [string]$RequestId,
    [string]$ResponseValue,
    [string]$AnswerText,
    [string]$AcceptanceCriteriaJson,
    [string]$DependsOnJson,
    [string]$MilestonesJson,
    [string]$ErrorId,
    [string]$ClusterKey,
    [string]$Title,
    [string]$Goal,
    [string]$ParentWorkItemId,
    [string]$Reason,
    [string]$IdempotencyKey,
    [string]$PlanningJson,
    [ValidateSet('ask', 'approve', 'choose', 'confirm-destructive')]
    [string]$DecisionKind = 'ask',
    [string]$TaskPlanStorePath,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8Boundary = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary }
if (-not $Apply) { throw 'Workspace actions require -Apply.' }

function Read-JsonFile([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Required workspace file is missing: $Path" }
    # Windows PowerShell 5.1 can misparse large UTF-8 JSON when it is read
    # through Get-Content (especially after multilingual projection fields).
    # Read the durable bytes directly so workspace actions keep the same
    # source-bound report instead of silently losing the progress projection.
    $text = [IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($false))
    return $text | ConvertFrom-Json
}

function Write-Result($Value) {
    $Value | ConvertTo-Json -Depth 30 -Compress
}

function Get-OptionalValue([object]$Object, [string]$Name, $Fallback) {
    if ($null -eq $Object) { return $Fallback }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $Fallback }
    return $property.Value
}

$workspaceRoot = Join-Path $root '.codex\project\agent-collaboration-workspace'
$workspacePath = Join-Path $workspaceRoot 'latest.json'
$stateRoot = Join-Path $root '.codex\project\agent-sessions'
$lastRunPath = Join-Path $root '.codex\project\global-experience-agent-last-run.json'
$queuePath = Join-Path $workspaceRoot 'child-attempt-queue.json'
$agentScript = Join-Path $root 'agent\40-runtime\Invoke-GlobalExperienceAgent.ps1'
$projector = Join-Path $root 'scripts\Open-AgentCollaborationWorkspace.ps1'
$queueScript = Join-Path $root 'agent\40-runtime\Invoke-AgentChildAttemptQueue.ps1'
$plansPath = if ([string]::IsNullOrWhiteSpace($TaskPlanStorePath)) { Join-Path $workspaceRoot 'task-plans.json' } else { [IO.Path]::GetFullPath($TaskPlanStorePath) }
$decisionStoreScript = Join-Path $root 'scripts\Invoke-AgentDecisionRequestStore.ps1'

function Invoke-DecisionStore([string[]]$Arguments) {
    if (-not (Test-Path -LiteralPath $decisionStoreScript -PathType Leaf)) { throw 'Decision request store script is missing.' }
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $decisionStoreScript @Arguments -RepositoryRoot $root 2>&1
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $saved
    }
    if ($exitCode -ne 0) { throw "Decision request store failed: $(($output | Out-String).Trim())" }
    $json = @($output | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1)
    if ($json.Count -eq 0) { throw 'Decision request store returned no JSON payload.' }
    return ($json[0] | ConvertFrom-Json)
}

$workspace = if (Test-Path -LiteralPath $workspacePath -PathType Leaf) { Read-JsonFile $workspacePath } else { $null }
if (-not $SessionId -and $workspace) { $SessionId = [string]$workspace.session_id }
if (-not $SessionId -and (Test-Path -LiteralPath $lastRunPath -PathType Leaf)) { $SessionId = [string](Read-JsonFile $lastRunPath).session_id }
if ([string]::IsNullOrWhiteSpace($SessionId) -or $SessionId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,180}$') { throw 'A safe workspace SessionId is required.' }

$sessionPath = Join-Path $stateRoot $SessionId
if (-not [IO.Path]::GetFullPath($sessionPath).StartsWith(([IO.Path]::GetFullPath($stateRoot).TrimEnd('\') + '\'), [StringComparison]::OrdinalIgnoreCase)) { throw 'Workspace SessionId escapes the session root.' }
$statePath = Join-Path $sessionPath 'state.json'
$state = Read-JsonFile $statePath
$goal = [string]$state.goal
$callerId = 'codex-workspace-ui'
$authorization = "User clicked '$Action' in the Codex Agent Collaboration Workspace."

function Invoke-Agent([string]$Mode, [string]$Operation = 'Auto', [string]$RouteOwner = '', [string[]]$Steer = @()) {
    $arguments = @{
        RepositoryRoot = $root
        Mode = $Mode
        Operation = $Operation
        SessionId = $SessionId
        Goal = $goal
        CallerId = $callerId
        ModelProvider = 'host-managed'
        ModelId = 'codex-workspace-ui'
        HostId = 'codex-desktop'
        Interface = 'human'
        AuthorityScope = 'functional'
        AuthorizationEvidence = $authorization
        Apply = $true
    }
    if ($RouteOwner) { $arguments.Owner = $RouteOwner }
    if ($Steer.Count -gt 0) { $arguments.Steer = $Steer }
    $raw = & $agentScript @arguments
    if ($LASTEXITCODE -ne 0) { throw "Global Experience Agent action failed: $Mode/$Operation" }
    $json = @($raw | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1)
    if (-not $json) { throw 'Global Experience Agent action returned no JSON result.' }
    return $json | ConvertFrom-Json
}

function Get-WorkItem([string]$Id) {
    if ([string]::IsNullOrWhiteSpace($Id) -or $Id -notmatch '^[A-Za-z0-9][A-Za-z0-9._:-]{0,180}$') { throw 'A safe Work Item id is required.' }
    $item = @($workspace.work_items | Where-Object { [string]$_.id -eq $Id })
    if ($item.Count -ne 1) { throw "Work Item was not found in the current GEA projection: $Id" }
    return $item[0]
}

function Read-SettingsPayload {
    if ([string]::IsNullOrWhiteSpace($SettingsJson)) { throw 'UpdateWorkItemSettings requires a JSON settings payload.' }
    try { $payload = $SettingsJson | ConvertFrom-Json } catch { throw 'SettingsJson must be a JSON object.' }
    if (-not $payload -or $payload -is [System.Array]) { throw 'SettingsJson must be a JSON object.' }
    $allowed = @('priority', 'labels', 'due_at', 'human_review_required')
    $unknown = @($payload.PSObject.Properties.Name | Where-Object { $_ -notin $allowed })
    if ($unknown.Count -gt 0) { throw "Unsupported Work Item setting(s): $($unknown -join ', ')" }
    $priority = [string]$payload.priority
    if ($priority -notin @('low', 'medium', 'high', 'urgent')) { throw 'priority must be low, medium, high, or urgent.' }
    $labels = @($payload.labels)
    if ($labels.Count -gt 8 -or @($labels | Where-Object { $_ -isnot [string] -or $_.Length -gt 32 }).Count -gt 0) { throw 'labels must contain at most 8 strings of 32 characters or fewer.' }
    $dueAt = $null
    if ($null -ne $payload.due_at -and -not [string]::IsNullOrWhiteSpace([string]$payload.due_at)) {
        try { $dueAt = ([DateTimeOffset]::Parse([string]$payload.due_at)).ToUniversalTime().ToString('o') } catch { throw 'due_at must be an ISO-8601 timestamp or empty.' }
    }
    if ($payload.human_review_required -isnot [bool]) { throw 'human_review_required must be boolean.' }
    return [ordered]@{ priority = $priority; labels = @($labels); due_at = $dueAt; human_review_required = [bool]$payload.human_review_required; updated_at = [DateTime]::UtcNow.ToString('o') }
}

function Write-WorkspaceSettings([string]$Id, [hashtable]$Settings) {
    $settingsRoot = Join-Path $workspaceRoot 'task-settings.json'
    $existing = [ordered]@{}
    if (Test-Path -LiteralPath $settingsRoot -PathType Leaf) {
        try {
            $current = Read-JsonFile $settingsRoot
            foreach ($property in @($current.work_items.PSObject.Properties)) { $existing[$property.Name] = $property.Value }
        } catch { throw 'Existing workspace task settings are malformed; refusing to overwrite them.' }
    }
    $existing[$Id] = [pscustomobject]$Settings
    $document = [ordered]@{ schema_version = 1; authority = 'workspace-action-adapter'; session_id = $SessionId; updated_at = [DateTime]::UtcNow.ToString('o'); work_items = $existing }
    [IO.File]::WriteAllText($settingsRoot, (($document | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $auditPath = Join-Path $workspaceRoot 'commands.jsonl'
    $audit = [ordered]@{ timestamp = [DateTime]::UtcNow.ToString('o'); action = 'UpdateWorkItemSettings'; work_item_id = $Id; settings = $Settings; authority = 'global-experience-agent' }
    Add-Content -LiteralPath $auditPath -Value (($audit | ConvertTo-Json -Depth 8 -Compress)) -Encoding UTF8
}

function Read-QuestionPayload([string]$Id) {
    if ([string]::IsNullOrWhiteSpace($Question)) { throw 'AskWorkItem requires a question.' }
    $value = $Question.Trim()
    if ($value.Length -gt 2000) { throw 'Question must be 2000 characters or fewer.' }
    return "workspace.ask_work_item work_item=$Id question=$value"
}

function Write-Audit([string]$ActionName, [hashtable]$Fields) {
    $auditPath = Join-Path $workspaceRoot 'commands.jsonl'
    $audit = [ordered]@{ timestamp = [DateTime]::UtcNow.ToString('o'); action = $ActionName; authority = 'global-experience-agent' }
    foreach ($key in @($Fields.Keys | Sort-Object)) { $audit[$key] = $Fields[$key] }
    Add-Content -LiteralPath $auditPath -Value (($audit | ConvertTo-Json -Depth 8 -Compress)) -Encoding UTF8
}

function New-TaskPlanStore {
    return [pscustomobject][ordered]@{
        schema_version = 2
        authority = 'workspace-task-plan-store'
        updated_at = [DateTime]::UtcNow.ToString('o')
        work_items = @()
        archived_work_items = @()
        planned_work_items = @()
        decompositions = @()
        idempotency = [pscustomobject]@{}
    }
}

function Read-TaskPlanStore {
    if (-not (Test-Path -LiteralPath $plansPath -PathType Leaf)) { return New-TaskPlanStore }
    $stored = $null
    try { $stored = Read-JsonFile $plansPath } catch { throw 'Existing task-plans.json is malformed; refusing to overwrite it.' }
    $version = [int](Get-OptionalValue $stored 'schema_version' 1)
    if ($version -eq 1) {
        $upgraded = New-TaskPlanStore
        $upgraded.work_items = @(Get-OptionalValue $stored 'work_items' @())
        $upgraded.archived_work_items = @(Get-OptionalValue $stored 'archived_work_items' @())
        $upgraded.planned_work_items = @(Get-OptionalValue $stored 'planned_work_items' @())
        $upgraded.decompositions = @(Get-OptionalValue $stored 'decompositions' @())
        $upgraded.updated_at = [string](Get-OptionalValue $stored 'updated_at' $upgraded.updated_at)
        return $upgraded
    }
    if ($version -ne 2) { throw "task-plans.json schema_version $version is not supported." }
    foreach ($field in @('work_items', 'archived_work_items', 'planned_work_items', 'decompositions')) {
        if ($null -eq (Get-OptionalValue $stored $field $null)) { $stored | Add-Member -NotePropertyName $field -NotePropertyValue @() -Force }
    }
    if ($null -eq $stored.PSObject.Properties['idempotency']) {
        $stored | Add-Member -NotePropertyName idempotency -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    return $stored
}

function Write-TaskPlanStore([object]$Store) {
    $Store.schema_version = 2
    $Store.updated_at = [DateTime]::UtcNow.ToString('o')
    $parent = Split-Path -Parent $plansPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [IO.File]::WriteAllText($plansPath, (($Store | ConvertTo-Json -Depth 24) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}

function Assert-IdempotencyKey([string]$Key) {
    if ([string]::IsNullOrWhiteSpace($Key)) { return }
    if ($Key -notmatch '^[A-Za-z0-9][A-Za-z0-9._:-]{7,127}$') {
        throw 'IdempotencyKey must be 8-128 characters of letters, digits, dot, underscore, colon, or hyphen.'
    }
}

function Get-IdempotentResult([object]$Store, [string]$Key) {
    if ([string]::IsNullOrWhiteSpace($Key)) { return $null }
    $property = $Store.idempotency.PSObject.Properties[$Key]
    if ($null -eq $property) { return $null }
    return [pscustomobject][ordered]@{
        result = 'idempotent-replay'
        replay_of = [string]$property.Value.action
        target_id = [string]$property.Value.target_id
        idempotency_key = $Key
        record = $property.Value.record
    }
}

function Set-IdempotencyKey([object]$Store, [string]$Key, [string]$ActionName, [object]$Record) {
    if ([string]::IsNullOrWhiteSpace($Key)) { return }
    $targetId = [string](Get-OptionalValue $Record 'work_item_id' (Get-OptionalValue $Record 'id' ''))
    $entry = [pscustomobject][ordered]@{
        action = $ActionName
        target_id = $targetId
        created_at = [DateTime]::UtcNow.ToString('o')
        record = $Record
    }
    $Store.idempotency | Add-Member -NotePropertyName $Key -NotePropertyValue $entry -Force
}

function Require-ShortText([string]$Value, [string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value.Trim().Length -gt 200) { throw "$Name must be non-empty and 200 characters or fewer." }
    return $Value.Trim()
}

function Refresh-Projection {
    # A PowerShell script does not reset the exit code from the last native process.
    $raw = & $projector -RepositoryRoot $root -SessionId $SessionId -SkipCodexProbe -NoOpen
    if (-not $?) { throw 'Workspace projection refresh failed.' }
    $receipt = $raw | ConvertFrom-Json
    if ($receipt.status -ne 'ready' -or $receipt.session_id -cne $SessionId -or
        [IO.Path]::GetFullPath([string]$receipt.json_path) -ine [IO.Path]::GetFullPath($workspacePath)) {
        throw 'Workspace projection does not match the requested session and root.'
    }
    $updated = Read-JsonFile $workspacePath
    if ($updated.session_id -cne $SessionId) { throw 'Stale workspace projection.' }
    return $updated
}

$idempotentActions = @('CreateWorkItem', 'ArchiveWorkItem', 'PlanWorkItem', 'DecomposeWorkItem', 'MoveWorkItem', 'UpdateWorkItemSettings', 'AskWorkItem', 'SaveWorkItem', 'SetWorkItemPlan', 'DecisionRequestNew')
if ($Action -in $idempotentActions -and -not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
    Assert-IdempotencyKey $IdempotencyKey
    $priorResult = Get-IdempotentResult (Read-TaskPlanStore) $IdempotencyKey
    if ($null -ne $priorResult) {
        Write-Result ([ordered]@{
            status = 'passed'
            action = $Action
            session_id = $SessionId
            operation = $priorResult
            idempotent_replay = $true
            authority = 'global-experience-agent'
            mutation_surface = 'typed-workspace-action'
        })
        exit 0
    }
}

$operationResult = $null
switch ($Action) {
    'Refresh' {
        $operationResult = [pscustomobject]@{ result = 'projection-refreshed'; read_only = $true }
    }
    'InspectRecovery' {
        if ($null -eq $workspace) { throw 'InspectRecovery requires an existing workspace projection.' }
        $provider = Get-OptionalValue $workspace 'provider_quota' ([pscustomobject]@{})
        $taskRecovery = Get-OptionalValue $workspace 'task_recovery' ([pscustomobject]@{})
        $providerStatus = [string](Get-OptionalValue $provider 'status' 'unavailable')
        $providerState = [string](Get-OptionalValue $provider 'provider_state' 'unknown')
        $blocker = Get-OptionalValue $provider 'blocker' $null
        $reentry = Get-OptionalValue $provider 'reentry_condition' $null
        $checkpoint = Get-OptionalValue $taskRecovery 'checkpoint' $null
        $providerBlocked = $providerStatus -eq 'blocked'
        $projectedRecommendation = [string](Get-OptionalValue $taskRecovery 'recommended_operation' 'inspect_durable_state')
        $recommendationAllowlist = @('Continue', 'Resume', 'restart_host_then_resume', 'wait_for_explicit_provider_signal', 'inspect_durable_state')
        $recommendedOperation = if ($providerBlocked) {
            'wait_for_explicit_provider_signal'
        } elseif ([bool](Get-OptionalValue (Get-OptionalValue $taskRecovery 'recovery_signal' ([pscustomobject]@{})) 'restart_required' $false)) {
            'restart_host_then_resume'
        } elseif ($projectedRecommendation -in @('Continue', 'Resume')) {
            $projectedRecommendation
        } else {
            'inspect_durable_state'
        }
        $operationResult = [pscustomobject][ordered]@{
            schema_version = 1
            result = 'recovery-inspected'
            read_only = $true
            provider = [pscustomobject][ordered]@{
                status = $providerStatus
                state = $providerState
                blocker_type = if ($blocker) { [string](Get-OptionalValue $blocker 'type' '') } else { '' }
                reentry_event = if ($reentry) { [string](Get-OptionalValue $reentry 'event' '') } else { '' }
                poll_allowed = $false
            }
            gea = [pscustomobject][ordered]@{
                status = [string](Get-OptionalValue $taskRecovery 'status' 'unavailable')
                phase = [string](Get-OptionalValue $taskRecovery 'phase' 'unknown')
                recommended_operation = $projectedRecommendation
                pending_write_count = [int](Get-OptionalValue $taskRecovery 'pending_write_count' 0)
                checkpoint_accepted = if ($checkpoint) { [bool](Get-OptionalValue $checkpoint 'accepted' $false) } else { $false }
            }
            loopx = [pscustomobject][ordered]@{
                slots_are_separate = [bool](Get-OptionalValue $provider 'loopx_slots_are_separate' $true)
                slot_spend_allowed = $false
            }
            decision = [pscustomobject][ordered]@{
                disposition = if ($providerBlocked) { 'defer_until_event' } else { 'inspection_complete' }
                recommended_operation = $recommendedOperation
                recommendation_allowlist = $recommendationAllowlist
                recommendation_is_allowlisted = $recommendedOperation -in $recommendationAllowlist
                execution_authorized = $false
            }
            state_transition = [pscustomobject][ordered]@{
                from = 'projected'
                to = 'inspected'
                durable_state_changed = $false
                provider_state_changed = $false
                polling_triggered = $false
                retry_triggered = $false
                loopx_slot_spend = 'none'
            }
        }
    }
    'Resume' {
        $operationResult = Invoke-Agent 'Resume'
    }
    'Continue' {
        $operationResult = Invoke-Agent 'Continue' 'StartWork'
    }
    'RouteOwner' {
        if ([string]::IsNullOrWhiteSpace($Owner) -or $Owner -notmatch '^codex-[a-z0-9-]+$') { throw 'RouteOwner requires a registered owner id.' }
        $operationResult = Invoke-Agent 'Continue' 'RouteOwner' $Owner
    }
    'MoveWorkItem' {
        $item = Get-WorkItem $WorkItemId
        if ([string]$item.workflow_status -in @('archived','cancelled')) { throw "MoveWorkItem refused: work item $($item.id) is in terminal state $($item.workflow_status)." }
        if ([string]::IsNullOrWhiteSpace($TargetStatus)) { throw 'MoveWorkItem requires TargetStatus.' }
        if ($Position -lt 0 -or $Position -gt 10000) { throw 'Position must be between 0 and 10000.' }
        $command = "workspace.move_work_item work_item=$($item.id) from=$($item.workflow_status) to=$TargetStatus position=$Position"
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($command)
    }
    'UpdateWorkItemSettings' {
        $item = Get-WorkItem $WorkItemId
        $settings = Read-SettingsPayload
        $summary = "workspace.update_work_item_settings work_item=$($item.id) priority=$($settings.priority) human_review_required=$($settings.human_review_required)"
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($summary)
        Write-WorkspaceSettings $item.id $settings
    }
    'AskWorkItem' {
        $item = Get-WorkItem $WorkItemId
        $command = Read-QuestionPayload $item.id
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($command)
        $decisionArguments = @('-Action', 'New', '-Kind', 'ask', '-Question', [string]$Question, '-WorkItemId', [string]$item.id, '-Apply')
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) { $decisionArguments += @('-IdempotencyKey', ('ask-' + ($IdempotencyKey -replace '[^A-Za-z0-9._:-]', '-'))) }
        $decision = Invoke-DecisionStore $decisionArguments
        $requestId = [string]$decision.request.id
        if ($null -ne $operationResult) { $operationResult | Add-Member -NotePropertyName decision_request_id -NotePropertyValue $requestId -Force }
        Write-Audit 'task_question_submitted' @{ work_item_id = $item.id; question = $Question; decision_request_id = $requestId; stage = [string]($item.summary.stage.id); authority = 'typed-action-bridge' }
    }
    'AnswerDecision' {
        if ([string]::IsNullOrWhiteSpace($RequestId) -or $RequestId -notmatch '^decision-[A-Za-z0-9.:-]+$') { throw 'AnswerDecision requires a valid RequestId.' }
        if ([string]::IsNullOrWhiteSpace($AnswerText)) { throw 'AnswerDecision requires AnswerText.' }
        $answerArguments = @('-Action', 'Answer', '-RequestId', $RequestId, '-AnswerText', [string]$AnswerText, '-Apply')
        if (-not [string]::IsNullOrWhiteSpace($ResponseValue)) { $answerArguments += @('-ResponseValue', [string]$ResponseValue) }
        if (-not [string]::IsNullOrWhiteSpace($Reason)) { $answerArguments += @('-Reason', [string]$Reason) }
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) { $answerArguments += @('-IdempotencyKey', ('answer-' + ($IdempotencyKey -replace '[^A-Za-z0-9._:-]', '-'))) }
        $decision = Invoke-DecisionStore $answerArguments
        Write-Audit 'AnswerDecision' @{ request_id = $RequestId; status = [string]$decision.request.status; authority = 'typed-action-bridge'; execution_authorized = $false }
        $operationResult = $decision
    }
    'DecisionRequestNew' {
        if ([string]::IsNullOrWhiteSpace($Question) -or $Question.Trim().Length -gt 2000) { throw 'DecisionRequestNew requires a bounded question.' }
        if ($DecisionKind -notin @('ask', 'approve', 'choose', 'confirm-destructive')) { throw 'DecisionRequestNew requires a supported DecisionKind.' }
        $decisionArguments = @('-Action', 'New', '-Kind', [string]$DecisionKind, '-Question', [string]$Question, '-Apply')
        if (-not [string]::IsNullOrWhiteSpace($WorkItemId)) { $decisionArguments += @('-WorkItemId', [string]$WorkItemId) }
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) { $decisionArguments += @('-IdempotencyKey', ('decide-' + ($IdempotencyKey -replace '[^A-Za-z0-9._:-]', '-'))) }
        $decision = Invoke-DecisionStore $decisionArguments
        Write-Audit 'DecisionRequestNew' @{ request_id = [string]$decision.request.id; kind = [string]$decision.request.kind; authority = 'typed-action-bridge'; execution_authorized = $false }
        $operationResult = $decision
    }
    'SetWorkItemPlan' {
        $item = Get-WorkItem $WorkItemId
        if ([string]::IsNullOrWhiteSpace($PlanningJson)) { throw 'SetWorkItemPlan requires PlanningJson.' }
        $payload = $PlanningJson | ConvertFrom-Json
        $rawMilestones = @((Get-OptionalValue $payload 'milestones' @()))
        $milestones = New-Object System.Collections.Generic.List[object]
        foreach ($milestone in $rawMilestones) {
            if ($null -eq $milestone) { continue }
            $milestoneId = [string](Get-OptionalValue $milestone 'id' '')
            if ([string]::IsNullOrWhiteSpace($milestoneId) -or $milestoneId -notmatch '^[A-Za-z0-9][A-Za-z0-9._:-]{0,120}$') { throw 'SetWorkItemPlan milestones require a safe id.' }
            $milestoneStatus = [string](Get-OptionalValue $milestone 'status' 'ready')
            if ($milestoneStatus -notin @('ready', 'in_progress', 'completed', 'blocked', 'failed', 'cancelled')) { throw "Unsupported milestone status: $milestoneStatus" }
            $milestones.Add([pscustomobject][ordered]@{
                id = $milestoneId
                title = [string](Get-OptionalValue $milestone 'title' $milestoneId)
                status = $milestoneStatus
                owner = [string](Get-OptionalValue $milestone 'owner' '')
                depends_on = @((Get-OptionalValue $milestone 'depends_on' @()))
                checkpoint = [string](Get-OptionalValue $milestone 'checkpoint' '阶段检查点已记录')
            })
        }
        if ($milestones.Count -eq 0) { throw 'SetWorkItemPlan requires at least one milestone.' }
        $charter = Get-OptionalValue $payload 'charter' $null
        $dependencies = Get-OptionalValue $payload 'dependencies' $null
        $store = Read-TaskPlanStore
        $record = @($store.work_items | Where-Object { [string](Get-OptionalValue $_ 'id' '') -eq [string]$item.id }) | Select-Object -Last 1
        if (-not $record) { throw 'SetWorkItemPlan requires an existing plan-store work item; create it first with CreateWorkItem.' }
        $planning = [pscustomobject][ordered]@{
            schema_version = 3
            authored_at = [DateTime]::UtcNow.ToString('o')
            source = 'typed-action-bridge'
            authority_boundary = 'authored planning is a proposal; it grants no execution authority and is not durable execution state'
            plan = [pscustomobject][ordered]@{
                charter = if ($charter) { $charter } else { [pscustomobject][ordered]@{ goal = [string]$item.title; scope = @(); non_goals = @(); acceptance = @() } }
                milestones = $milestones.ToArray()
                dependencies = if ($dependencies) { $dependencies } else { [pscustomobject][ordered]@{ blocked_by = @(); blocks = @() } }
            }
            provenance = [pscustomobject][ordered]@{ source = 'typed action bridge'; action = 'SetWorkItemPlan'; projection_only = $true }
        }
        $record | Add-Member -NotePropertyName planning -NotePropertyValue $planning -Force
        Write-TaskPlanStore $store
        Write-Audit 'SetWorkItemPlan' @{ work_item_id = $item.id; milestone_count = $milestones.Count }
        $operationResult = [pscustomobject][ordered]@{ work_item_id = $item.id; milestone_count = $milestones.Count; planning_source = 'authored-plan-store' }
    }
    'SaveWorkItem' {
        $item = Get-WorkItem $WorkItemId
        $command = "workspace.save_work_item work_item=$($item.id) title=$([string]$item.title)"
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($command)
        Write-Audit 'SaveWorkItem' @{ work_item_id = $item.id }
    }
    'RepairError' {
        if ([string]::IsNullOrWhiteSpace($ErrorId) -or $ErrorId -notmatch '^[A-Za-z0-9][A-Za-z0-9._:-]{0,80}$') { throw 'RepairError requires a valid Error ID.' }
        $report = @($workspace.error_reports | Where-Object { [string]$_.id -eq $ErrorId })
        if ($report.Count -ne 1) { throw "Error report was not found in the current GEA projection: $ErrorId" }
        $r = $report[0]
        $command = "workspace.repair_error id=$($r.id) module=$([string]$r.module) component=$([string]$r.component)"
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($command)
        Write-Audit 'RepairError' @{ error_id = $r.id; module = [string]$r.module; component = [string]$r.component }
    }
    'RepairErrorCluster' {
        if ([string]::IsNullOrWhiteSpace($ClusterKey) -or $ClusterKey.Length -gt 80) { throw 'RepairErrorCluster requires a cluster key.' }
        $cluster = @($workspace.error_reports | Where-Object { [string]$_."incident_family" -eq $ClusterKey -or [string]$_."module" -eq $ClusterKey -or [string]$_."component" -eq $ClusterKey })
        $ids = @($cluster | Select-Object -First 12 | ForEach-Object { [string]$_.id })
        if ($ids.Count -eq 0) { throw 'No error reports matched the cluster key.' }
        $command = "workspace.repair_error_cluster key=$ClusterKey count=$($ids.Count) ids=$($ids -join ',')"
        $operationResult = Invoke-Agent 'Continue' 'StartWork' '' @($command)
        Write-Audit 'RepairErrorCluster' @{ cluster_key = $ClusterKey; count = $ids.Count; error_ids = $ids }
    }
    'QueueList' {
        $raw = & $queueScript -Operation List -StorePath $queuePath
        if ($LASTEXITCODE -ne 0) { throw 'Child attempt queue read failed.' }
        $operationResult = @($raw | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1) | ConvertFrom-Json
    }
    'CreateWorkItem' {
        $titleInput = if ($Title) { $Title } else { $Goal }
        $titleValue = Require-ShortText $titleInput 'Title'
        $goalValue = if ($Goal) { $Goal.Trim() } else { $titleValue }
        $parentValue = if ($ParentWorkItemId) { $ParentWorkItemId.Trim() } else { $null }
        $createReason = if ($Reason) { $Reason.Trim() } else { 'user-created' }
        $store = Read-TaskPlanStore
        $newId = 'workspace-task-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        $createdAt = [DateTime]::UtcNow.ToString('o')
        $recordSettings = [pscustomobject][ordered]@{
            priority = 'medium'
            labels = @('workbench-created')
            due_at = $null
            human_review_required = $true
            updated_at = $null
        }
        $record = [pscustomobject][ordered]@{
            id = $newId
            title = $titleValue
            goal = $goalValue
            parent_id = $parentValue
            created_at = $createdAt
            updated_at = $createdAt
            status = 'ready'
            workflow_status = 'ready'
            agent_id = 'global-experience-agent'
            acceptance_criteria = if ([string]::IsNullOrWhiteSpace($AcceptanceCriteriaJson)) { @() } else { @($AcceptanceCriteriaJson | ConvertFrom-Json) }
            depends_on = if ([string]::IsNullOrWhiteSpace($DependsOnJson)) { @() } else { @($DependsOnJson | ConvertFrom-Json) }
            milestones = if ([string]::IsNullOrWhiteSpace($MilestonesJson)) { @() } else { @($MilestonesJson | ConvertFrom-Json) }
            settings = $recordSettings
        }
        $store.work_items = @($store.work_items) + $record
        Write-TaskPlanStore $store
        Write-Audit 'CreateWorkItem' @{ work_item_id = $newId; title = $titleValue; reason = $createReason }
        $operationResult = [pscustomobject][ordered]@{
            result = 'work-item-created'
            work_item_id = $newId
            reversible = $true
            recovery = 'archive or restore through a future typed action'
        }
    }
    'ArchiveWorkItem' {
        $item = Get-WorkItem $WorkItemId
        if ([string]$item.workflow_status -eq 'archived') { throw "ArchiveWorkItem refused: work item $($item.id) is already archived." }
        $archiveReason = if ($Reason) { $Reason.Trim() } else { 'user-requested archive' }
        $store = Read-TaskPlanStore
        $entry = [pscustomobject][ordered]@{
            work_item_id = $item.id
            previous_status = $item.workflow_status
            reason = $archiveReason
            archived_at = [DateTime]::UtcNow.ToString('o')
            recovery = 'restore through a future typed recovery action'
        }
        $store.archived_work_items = @($store.archived_work_items) + $entry
        Write-TaskPlanStore $store
        Write-Audit 'ArchiveWorkItem' @{ work_item_id = $item.id; previous_status = $item.workflow_status; reason = $entry.reason }
        $operationResult = $entry
    }
    'PlanWorkItem' {
        $item = Get-WorkItem $WorkItemId
        $store = Read-TaskPlanStore
        if (-not [string]::IsNullOrWhiteSpace($PlanningJson) -and $PlanningJson.Length -gt 4000) {
            throw 'PlanningJson must be 4000 characters or fewer.'
        }
        $planPayload = if (-not [string]::IsNullOrWhiteSpace($PlanningJson)) {
            try { $PlanningJson | ConvertFrom-Json } catch { throw 'PlanningJson must be a JSON object.' }
        } else {
            [pscustomobject][ordered]@{
                summary = $item.title
                milestones = @()
                checkpoints = @()
                rollback = 'archive the plan and re-plan; execution requires a typed action'
            }
        }
        $entry = [pscustomobject][ordered]@{
            work_item_id = $item.id
            planned_at = [DateTime]::UtcNow.ToString('o')
            planner = 'codex-workflow-design'
            status = 'planned'
            authority = 'projection plan only'
            planning = [pscustomobject][ordered]@{
                contract = 'config/agent-work-item-planning-contract.json'
                schema_version = 3
                status = 'planned'
                plan = $planPayload
                workflow = [pscustomobject][ordered]@{
                    pattern = 'four-stage'
                    current_stage = 'plan'
                    stages = @('scope', 'plan', 'execute', 'review')
                    graph = $null
                }
                authority_boundary = 'projection plan only; execution requires a typed action'
                provenance = [pscustomobject][ordered]@{
                    generator = 'workspace-action-adapter'
                    generated_at = [DateTime]::UtcNow.ToString('o')
                    contract_version = 3
                }
            }
        }
        $store.planned_work_items = @($store.planned_work_items | Where-Object { [string]$_.work_item_id -ne $item.id }) + $entry
        Write-TaskPlanStore $store
        Write-Audit 'PlanWorkItem' @{ work_item_id = $item.id }
        $operationResult = $entry
    }
    'DecomposeWorkItem' {
        $item = Get-WorkItem $WorkItemId
        $store = Read-TaskPlanStore
        $entry = [pscustomobject][ordered]@{
            work_item_id = $item.id
            requested_at = [DateTime]::UtcNow.ToString('o')
            status = 'requested'
            children = @()
            authority = 'child creation requires bounded Agent lifecycle and later join'
        }
        $store.decompositions = @($store.decompositions | Where-Object { [string]$_.work_item_id -ne $item.id }) + $entry
        Write-TaskPlanStore $store
        Write-Audit 'DecomposeWorkItem' @{ work_item_id = $item.id }
        $operationResult = $entry
    }
}

if ($Action -in $idempotentActions -and -not [string]::IsNullOrWhiteSpace($IdempotencyKey) -and $null -ne $operationResult) {
    Assert-IdempotencyKey $IdempotencyKey
    $finalStore = Read-TaskPlanStore
    if ($null -eq (Get-IdempotentResult $finalStore $IdempotencyKey)) {
        Set-IdempotencyKey $finalStore $IdempotencyKey $Action $operationResult
        Write-TaskPlanStore $finalStore
    }
}

$projection = if ($Action -eq 'InspectRecovery') { $workspace } else { Refresh-Projection }
Write-Result ([ordered]@{
    status = 'passed'
    action = $Action
    session_id = $SessionId
    operation = $operationResult
    projection = $projection
    message = if ($Action -eq 'InspectRecovery') { "Recovery inspection completed: $($operationResult.decision.disposition) / $($operationResult.decision.recommended_operation)." } else { $null }
    authority = 'global-experience-agent'
    mutation_surface = if ($Action -in @('Resume', 'Continue', 'RouteOwner', 'MoveWorkItem', 'UpdateWorkItemSettings', 'AskWorkItem', 'SaveWorkItem', 'RepairError', 'RepairErrorCluster', 'CreateWorkItem', 'ArchiveWorkItem', 'PlanWorkItem', 'DecomposeWorkItem', 'AnswerDecision', 'SetWorkItemPlan')) { 'typed-workspace-action' } else { 'read-only-projection' }
})
