[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$assessmentContractVersion = [int]((Get-Content -LiteralPath (Join-Path $root 'config\agent-optimization-assessment-contract.json') -Raw -Encoding UTF8 | ConvertFrom-Json).schema_version)
$planningContractVersion = [int]((Get-Content -LiteralPath (Join-Path $root 'config\agent-work-item-planning-contract.json') -Raw -Encoding UTF8 | ConvertFrom-Json).schema_version)
$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$testRoot = Join-Path $root ('.runtime\tmp\agent-collaboration-workspace-' + [guid]::NewGuid().ToString('N'))
$stateRoot = Join-Path $testRoot 'sessions'
$sessionId = 'fixture-session'
$sessionRoot = Join-Path $stateRoot $sessionId
$outputRoot = Join-Path $testRoot 'output'
$phaseEvidenceRoot = Join-Path $testRoot 'phase-evidence'
$profilePath = Join-Path $testRoot 'missing-runtime-source-profile.json'
$providerQuotaStatePath = Join-Path $testRoot 'provider-quota-state.json'
$phaseProgressStatePath = Join-Path $root '.codex\project\agent-collaboration-workspace\phase-progress-state.json'
$phasePlanPath = Join-Path $root '.codex\project\agent-collaboration-workspace\phase-plan.json'
$resetManifestPath = Join-Path $root '.codex\project\agent-collaboration-workspace\reset-manifest.json'
$hasAuthoritativePhaseState = ((Test-Path -LiteralPath $phaseProgressStatePath -PathType Leaf) -and (Test-Path -LiteralPath $phasePlanPath -PathType Leaf))
$phaseProgressState = if ($hasAuthoritativePhaseState) { Get-Content -LiteralPath $phaseProgressStatePath -Raw -Encoding UTF8 | ConvertFrom-Json } else { $null }
New-Item -ItemType Directory -Force -Path $sessionRoot | Out-Null
New-Item -ItemType Directory -Force -Path $phaseEvidenceRoot | Out-Null

try {
    $state = [pscustomobject][ordered]@{
        schema_version = 999
        model = 'global-experience-agent-state'
        agent_id = 'global-experience-agent'
        session_id = $sessionId
        status = 'active'
        phase = 'running'
        goal = 'Verify a schema-tolerant read-only collaboration workspace'
        created_at = '2026-08-11T00:00:00Z'
        updated_at = '2026-08-11T00:01:00Z'
        turn_count = 1
        future_state_field = 'ignored-future-value'
        pending_writes = @('fixture-pending-write')
        queues = [pscustomobject]@{steer=@();followUp=@('later');nextTurn=@()}
        work = [pscustomobject]@{status='running';project_id='workspace-fixture';requirement_version=2;deliverable_version='v1';acceptance_criteria=@('read-only','secret-redacted')}
        children = @([pscustomobject]@{
            id = 'child-fixture'
            session_id = 'child-fixture'
            agent_id = 'review-child-agent'
            status = 'completed'
            merge_status = 'pending'
            created_at = '2026-08-11T00:00:20Z'
            updated_at = '2026-08-11T00:00:50Z'
            secret_child_payload = 'fixture-secret-child'
        })
        last_save_point = [pscustomobject]@{id='save-fixture';accepted=$false;operation='Run';snapshot_id='snapshot-fixture';git_head='fixture-head'}
    }
    $statePath = Join-Path $sessionRoot 'state.json'
    [IO.File]::WriteAllText($statePath, (($state | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

    $eventRows = @(
        ([pscustomobject]@{type='turn_started';timestamp='2026-08-11T00:00:10Z';data=[pscustomobject]@{turn=1;raw_payload='fixture-secret-turn'}} | ConvertTo-Json -Depth 8 -Compress),
        ([pscustomobject]@{type='turn_snapshot_created';timestamp='2026-08-11T00:00:11Z';data=[pscustomobject]@{id='snapshot-fixture';turn=1;goal_sha256='fixture-goal-hash';authority_sha256='fixture-authority-hash';resources=@('fixture-source.ps1');raw_payload='fixture-secret-source'}} | ConvertTo-Json -Depth 8 -Compress),
        ([pscustomobject]@{type='tool_result_recorded';timestamp='2026-08-11T00:00:30Z';data=[pscustomobject]@{operation='Run';result=[pscustomobject]@{result='fixture-output';report='evidence/fixture.json';raw_payload='fixture-secret-output'}}} | ConvertTo-Json -Depth 8 -Compress),
        ([pscustomobject]@{type='future_event';timestamp='2026-08-11T00:00:15Z';data=[pscustomobject]@{future='fixture-secret-future-event'}} | ConvertTo-Json -Depth 8 -Compress),
        ([pscustomobject]@{type='turn_finished';timestamp='2026-08-11T00:00:40Z';data=[pscustomobject]@{turn=1;operation='Run';status='passed';raw_payload='fixture-secret-finished'}} | ConvertTo-Json -Depth 8 -Compress),
        ([pscustomobject]@{type='save_point_committed';timestamp='2026-08-11T00:00:41Z';data=[pscustomobject]@{id='save-fixture';accepted=$false;operation='Run';snapshot_id='snapshot-fixture';git_head='fixture-head';created_at='2026-08-11T00:00:41Z';raw_payload='fixture-secret-evidence'}} | ConvertTo-Json -Depth 8 -Compress),
        '{malformed-event-row'
    )
    $eventsPath = Join-Path $sessionRoot 'events.jsonl'
    [IO.File]::WriteAllText($eventsPath, (($eventRows -join [Environment]::NewLine) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

    $staleBlocker = [pscustomobject][ordered]@{
        schema_version = 1
        cycle_id = 'stale-cycle-fixture'
        status = 'blocked'
        goal_id = 'fixture-goal'
        agent_id = 'fixture-agent'
        todo_id = 'todo_stale_fixture'
        blocker_type = 'native_cdp'
        scope = [pscustomobject]@{viewport='1440x900'}
        recovery = [pscustomobject]@{resume_when='capacity_available:native_cdp_channel';slot_spend='none'}
    }
    $staleBlockerPath = Join-Path $phaseEvidenceRoot 'phase2-evidence-preflight-native-cdp-blocker-stale-fixture.json'
    [IO.File]::WriteAllText($staleBlockerPath, (($staleBlocker | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

    $providerQuotaState = [pscustomobject][ordered]@{
        schema_version = 'provider_quota_continuity_v1'
        provider_quota_state = 'exhausted'
        observed = $true
        source = 'host_provider_signal'
        blocker = [pscustomobject]@{type='provider_quota_exhausted';reason='fixture usage limit reached';secret_payload='must-not-survive'}
        attempt_action = 'stop_current_attempt'
        automation_status_after_decision = 'ACTIVE'
        allow_immediate_retry = $false
        poll_allowed = $false
        loopx_slot_spend_allowed = $false
        reentry_condition = [pscustomobject]@{mode='event';event='provider_quota_state_changed_to_available';explicit_signal_required=$true;poll_allowed=$false;same_state_action='hold_current_attempt_without_polling';secret_payload='must-not-survive'}
        secret_payload = 'must-not-survive'
    }
    [IO.File]::WriteAllText($providerQuotaStatePath, (($providerQuotaState | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

    $stateHashBefore = (Get-FileHash -LiteralPath $statePath -Algorithm SHA256).Hash
    $workspace = & $projector -RepositoryRoot $root -SessionId $sessionId -StateRoot $stateRoot -RuntimeSourceProfilePath $profilePath -OutputRoot $outputRoot -PhaseValidationEvidenceRootOverride $phaseEvidenceRoot -ProviderQuotaStatePathOverride $providerQuotaStatePath -SkipCodexProbe | ConvertFrom-Json
    $stateHashAfter = (Get-FileHash -LiteralPath $statePath -Algorithm SHA256).Hash
    # Match a partial acceptance to the same work item without altering its workflow status.
    $evidencePath = Join-Path $testRoot 'task-evidence.json'
    $receipt = @{
        schema_version=1
        work_items=@(@{
            project_id='workspace-fixture';work_item_id=$sessionId;requirement_version=2
            criteria=@(@{id='read-only';environment='offline'},@{id='secret-redacted';environment='offline'})
            attempts=@(@{attempt_id='check-1';sequence=1;deliverable_version='v1';checks=@(
                @{criterion_id='read-only';environment='offline';status='passed'
                  evidence=@{id='e1';path=$statePath.Substring($testRoot.TrimEnd('\').Length + 1);sha256=$stateHashBefore.ToLowerInvariant()}}
            )})
        })
    }
    [IO.File]::WriteAllText($evidencePath, ($receipt | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    $autoOutputRoot = Join-Path $testRoot 'auto-output'
    $autoWorkspace = & $projector -TaskEvidencePath $evidencePath -TaskEvidenceProject workspace-fixture -RepositoryRoot $root -StateRoot $stateRoot -RuntimeSourceProfilePath $profilePath -OutputRoot $autoOutputRoot -PhaseValidationEvidenceRootOverride $phaseEvidenceRoot -ProviderQuotaStatePathOverride $providerQuotaStatePath -SkipCodexProbe | ConvertFrom-Json

    $evidenceProjector = @{
        RepositoryRoot=$root;SessionId=$sessionId;StateRoot=$stateRoot;RuntimeSourceProfilePath=$profilePath
        OutputRoot=(Join-Path $testRoot 'stale-output');PhaseValidationEvidenceRootOverride=$phaseEvidenceRoot
        ProviderQuotaStatePathOverride=$providerQuotaStatePath;SkipCodexProbe=$true;SkipView=$true
        TaskEvidenceProject='workspace-fixture';TaskEvidencePath=$evidencePath;TaskEvidenceRoot=$testRoot
    }
    foreach ($staleField in 'requirement_version','deliverable_version') {
        $oldReceipt = $receipt | ConvertTo-Json -Depth 12 | ConvertFrom-Json
        if ($staleField -eq 'requirement_version') { $oldReceipt.work_items[0].requirement_version = 1 }
        else { $oldReceipt.work_items[0].attempts[0].deliverable_version = 'v0' }
        [IO.File]::WriteAllText($evidencePath,($oldReceipt|ConvertTo-Json -Depth 12),[Text.UTF8Encoding]::new($false))
        $stale = & $projector @evidenceProjector | ConvertFrom-Json
        $rechecked = @($stale.work_items | Where-Object kind -eq 'root-work-item')[0].summary.acceptance
        if ($rechecked.status -ne 'unverified' -or $rechecked.completed -ne 0) {
            throw "The projector reused an older $staleField."
        }
    }
    $doneId = 'completed-no-proof'
    $doneRoot = Join-Path $stateRoot $doneId
    [void][IO.Directory]::CreateDirectory($doneRoot)
    $doneState = [pscustomobject]@{session_id=$doneId;status='completed';phase='idle';work=@{status='completed';acceptance_criteria=@('offline')}}
    [IO.File]::WriteAllText((Join-Path $doneRoot 'state.json'),($doneState | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
    $doneProjection = & $projector -SessionId $doneId -RepositoryRoot $root -StateRoot $stateRoot -RuntimeSourceProfilePath $profilePath -OutputRoot (Join-Path $testRoot 'done-output') -PhaseValidationEvidenceRootOverride $phaseEvidenceRoot -ProviderQuotaStatePathOverride $providerQuotaStatePath -SkipCodexProbe -SkipView | ConvertFrom-Json
    $done = @($doneProjection.work_items | Where-Object kind -eq 'root-work-item')[0]
    if ($done.status -ne 'completed' -or $done.summary.acceptance.status -ne 'unverified' -or $done.summary.acceptance.completed -ne 0) {
        throw 'Workflow completion was confused with verified acceptance.'
    }
    if ($workspace.model -ne 'agent-collaboration-workspace' -or $workspace.status -ne 'degraded') { throw 'Workspace projection did not return the expected schema-tolerant degraded model.' }
    if ($autoWorkspace.session_id -ne $sessionId) { throw 'Automatic session selection did not reject stale test-run metadata and choose the usable durable session.' }
    if ($workspace.source_schema.state_schema_version -ne 999 -or $workspace.source_schema.malformed_event_rows -ne 1) { throw 'Workspace projection did not preserve safe schema evidence.' }
    $child = @($workspace.work_items | Where-Object id -eq 'child-fixture')[0]
    if ($child.status -ne 'review') { throw 'Completed child with a pending merge was not projected into review.' }
    if ($child.workflow_status -ne 'in_review' -or -not $child.human_review_required) { throw 'Child Work Item did not preserve the Multica-style review and accountable-verifier contract.' }
    $rootItem = @($workspace.work_items | Where-Object kind -eq 'root-work-item')[0]
    $autoAcceptance = @($autoWorkspace.work_items | Where-Object kind -eq 'root-work-item')[0].summary.acceptance
    if ($autoAcceptance.status -ne 'partial' -or $autoAcceptance.completed -ne 1 -or $autoAcceptance.pending -ne 1 -or
        $autoAcceptance.items[0].evidence_id -ne 'e1' -or $autoAcceptance.items[1].status -ne 'unverified' -or
        $autoAcceptance.requirement_version -ne 2 -or $autoAcceptance.deliverable_version -ne 'v1') {
        throw 'Scoped task receipt was not bound to the projected acceptance.'
    }
    if ($rootItem.summary.acceptance.status -ne 'unverified' -or $rootItem.summary.acceptance.completed -ne 0) {
        throw 'A task without evidence must not report acceptance.'
    }
    if ($rootItem.workflow_status -ne 'in_progress' -or $rootItem.trigger.type -ne 'explicit-user-request') { throw 'Root Work Item did not expose the expected durable workflow status and trigger.' }
    if (-not $rootItem.outline_summary -or $rootItem.outline_summary.model -ne 'agent-work-item-outline-summary' -or $rootItem.outline_summary.schema_version -ne 1 -or $rootItem.outline_summary.status -ne 'ready') { throw 'Root Work Item did not expose the learned outline-summary capability.' }
    if (@($rootItem.summary_details).Count -lt 6 -or @($rootItem.summary_timeline).Count -lt 3) { throw 'Outline summary details or timeline did not bind real projected task evidence.' }
    if ($rootItem.outline_summary.owner -ne 'codex-self-evolution' -or $rootItem.outline_summary.extension_points.action_adapter -ne 'workspace.typed-action-bridge' -or [string]::IsNullOrWhiteSpace([string]$rootItem.outline_summary.failure_boundary)) { throw 'Outline summary owner, action boundary, or failure contract is incomplete.' }
    if ([int]$workspace.source_schema.work_item_outline_summary_schema_version -ne 1) { throw 'Workspace source schema omitted the outline-summary additive contract.' }
    if ([int]$workspace.source_schema.resource_optimization_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the resource-optimization additive contract.' }
    if ($workspace.resource_optimization.model -ne 'agent-resource-optimization-snapshot' -or $workspace.resource_optimization.owner -ne 'codex-self-evolution') { throw 'Resource optimization capability was not projected.' }
    if (-not $workspace.resource_optimization.state_contract -or -not $workspace.resource_optimization.failure_boundary -or -not $workspace.resource_optimization.proving_validator) { throw 'Resource optimization owner/state/failure/validator contract is incomplete.' }
    if (@($workspace.resource_optimization.timing_layers).Count -ne 7 -or @($workspace.resource_optimization.strategies).Count -lt 2) { throw 'Resource optimization policy or strategies were not projected.' }
    if ($workspace.resource_optimization.extension_points.panel -ne 'workspace.resource-optimization.panel.v1') { throw 'Resource optimization extension points were not projected.' }
    if ([int]$workspace.source_schema.task_recovery_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the task-recovery additive contract.' }
    if ($workspace.task_recovery.model -ne 'agent-task-recovery-snapshot' -or $workspace.task_recovery.owner -ne 'codex-self-evolution') { throw 'Task recovery capability was not projected.' }
    if ($workspace.task_recovery.status -ne 'attention' -or $workspace.task_recovery.pending_write_count -ne 1 -or $workspace.task_recovery.recommended_operation -ne 'Resume') { throw 'Task recovery did not bind the fixture pending-write and unaccepted-checkpoint state.' }
    if ($workspace.task_recovery.checkpoint.id -ne 'save-fixture' -or $workspace.task_recovery.checkpoint.accepted -ne $false) { throw 'Task recovery checkpoint binding is incomplete.' }
    if (-not $workspace.task_recovery.state_contract -or -not $workspace.task_recovery.failure_boundary -or $workspace.task_recovery.extension_points.panel -ne 'workspace.task-recovery.panel.v1' -or $workspace.task_recovery.extension_points.action_adapter -ne 'workspace.typed-action-bridge.Resume-or-Continue') { throw 'Task recovery state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.provider_quota_snapshot_schema_version -ne 1 -or $workspace.provider_quota.model -ne 'agent-provider-quota-snapshot') { throw 'Workspace source schema omitted the provider quota snapshot.' }
    if ($workspace.provider_quota.status -ne 'blocked' -or $workspace.provider_quota.provider_state -ne 'exhausted' -or $workspace.provider_quota.blocker.type -ne 'provider_quota_exhausted') { throw 'Provider quota blocker was not projected as a typed read-only state.' }
    if ($workspace.provider_quota.automation_status -ne 'ACTIVE' -or $workspace.provider_quota.allow_immediate_retry -or $workspace.provider_quota.poll_allowed -or $workspace.provider_quota.loopx_slot_spend_allowed -or -not $workspace.provider_quota.loopx_slots_are_separate) { throw 'Provider quota projection weakened automation, retry, polling, or LoopX slot separation.' }
    if ($workspace.provider_quota.reentry_condition.event -ne 'provider_quota_state_changed_to_available' -or -not $workspace.provider_quota.reentry_condition.explicit_signal_required) { throw 'Provider quota projection lost the explicit event wake contract.' }
    if (($workspace.provider_quota | ConvertTo-Json -Depth 12) -match 'must-not-survive') { throw 'Provider quota projection leaked an unknown payload.' }
    if ($workspace.provider_quota.extension_points.action_adapter -ne 'workspace.typed-action-bridge.InspectRecovery') { throw 'Provider quota projection omitted the typed recovery inspection adapter.' }

    $inspectionRoot = Join-Path $testRoot 'inspection-action'
    $inspectionWorkspaceRoot = Join-Path $inspectionRoot '.codex\project\agent-collaboration-workspace'
    $inspectionSessionRoot = Join-Path $inspectionRoot '.codex\project\agent-sessions\fixture-session'
    New-Item -ItemType Directory -Force -Path $inspectionWorkspaceRoot, $inspectionSessionRoot | Out-Null
    $inspectionProjection = [pscustomobject][ordered]@{session_id='fixture-session';provider_quota=$workspace.provider_quota;task_recovery=$workspace.task_recovery}
    $inspectionWorkspacePath = Join-Path $inspectionWorkspaceRoot 'latest.json'
    $inspectionStatePath = Join-Path $inspectionSessionRoot 'state.json'
    [IO.File]::WriteAllText($inspectionWorkspacePath, (($inspectionProjection | ConvertTo-Json -Depth 20) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText($inspectionStatePath, (([pscustomobject]@{session_id='fixture-session';goal='Inspect recovery without state mutation'} | ConvertTo-Json) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $inspectionWorkspaceHashBefore = (Get-FileHash -LiteralPath $inspectionWorkspacePath -Algorithm SHA256).Hash
    $inspectionStateHashBefore = (Get-FileHash -LiteralPath $inspectionStatePath -Algorithm SHA256).Hash
    $inspectionRaw = & (Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1') -Action InspectRecovery -RepositoryRoot $inspectionRoot -SessionId 'fixture-session' -Apply
    $inspection = @($inspectionRaw | Where-Object { $_ -is [string] -and $_.TrimStart().StartsWith('{') } | Select-Object -Last 1) | ConvertFrom-Json
    if ($inspection.status -ne 'passed' -or $inspection.action -ne 'InspectRecovery' -or $inspection.operation.result -ne 'recovery-inspected' -or -not $inspection.operation.read_only) { throw 'Typed recovery inspection did not return its read-only result contract.' }
    if ($inspection.operation.decision.disposition -ne 'defer_until_event' -or $inspection.operation.decision.recommended_operation -ne 'wait_for_explicit_provider_signal' -or -not $inspection.operation.decision.recommendation_is_allowlisted -or $inspection.operation.decision.execution_authorized) { throw 'Blocked provider inspection did not return the allowlisted defer decision.' }
    if ($inspection.operation.provider.reentry_event -ne 'provider_quota_state_changed_to_available' -or $inspection.operation.provider.poll_allowed -or $inspection.operation.loopx.slot_spend_allowed) { throw 'Recovery inspection lost its event wake, no-poll, or no-spend boundary.' }
    if ($inspection.operation.state_transition.from -ne 'projected' -or $inspection.operation.state_transition.to -ne 'inspected' -or $inspection.operation.state_transition.durable_state_changed -or $inspection.operation.state_transition.provider_state_changed -or $inspection.operation.state_transition.polling_triggered -or $inspection.operation.state_transition.retry_triggered -or $inspection.operation.state_transition.loopx_slot_spend -ne 'none') { throw 'Recovery inspection reported an invalid state transition.' }
    if ($inspectionWorkspaceHashBefore -ne (Get-FileHash -LiteralPath $inspectionWorkspacePath -Algorithm SHA256).Hash -or $inspectionStateHashBefore -ne (Get-FileHash -LiteralPath $inspectionStatePath -Algorithm SHA256).Hash) { throw 'Recovery inspection mutated its workspace projection or durable session fixture.' }
    $inspectionSourcePaths = @(
        'agent\10-interfaces\codex-multica-shell\server.mjs',
        'agent\10-interfaces\codex-multica-shell\ui\src\core\workspace.ts',
        'agent\10-interfaces\codex-multica-shell\ui\src\views\workspace-secondary-views.tsx',
        'agent\10-interfaces\codex-native-collaboration-shell\native-service.mjs',
        'agent\10-interfaces\codex-native-collaboration-shell\native-page-source.js',
        'agent\10-interfaces\codex-native-collaboration-shell\overlay-builder.mjs'
    )
    foreach ($relativePath in $inspectionSourcePaths) {
        if ([IO.File]::ReadAllText((Join-Path $root $relativePath), [Text.UTF8Encoding]::new($false)) -notmatch 'InspectRecovery') { throw "Recovery inspection parity is missing from $relativePath" }
    }
    if ([int]$workspace.source_schema.source_output_evidence_trace_schema_version -ne 1) { throw 'Workspace source schema omitted the source-output-evidence trace contract.' }
    if ($workspace.evidence_trace.model -ne 'agent-source-output-evidence-trace' -or $workspace.evidence_trace.owner -ne 'codex-experience-capture' -or $workspace.evidence_trace.status -ne 'ready') { throw 'Source-output-evidence trace capability was not projected.' }
    $fixtureTrace = @($workspace.evidence_trace.traces)[0]
    if ($fixtureTrace.source.snapshot_id -ne 'snapshot-fixture' -or $fixtureTrace.output.result_kind -ne 'fixture-output' -or $fixtureTrace.evidence.save_point_id -ne 'save-fixture' -or @($fixtureTrace.links).Count -ne 2) { throw 'Source-output-evidence trace did not link the fixture source, output, and evidence stages.' }
    if (-not $workspace.evidence_trace.state_contract -or -not $workspace.evidence_trace.failure_boundary -or $workspace.evidence_trace.extension_points.panel -ne 'workspace.evidence-trace.panel.v1') { throw 'Evidence trace state, failure, or extension-point contract is incomplete.' }
    if ([int]$workspace.source_schema.capability_routing_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the capability-routing additive contract.' }
    if ($workspace.capability_routing.model -ne 'agent-capability-routing-snapshot' -or $workspace.capability_routing.owner -ne 'codex-self-evolution' -or $workspace.capability_routing.status -ne 'ready') { throw 'Capability routing snapshot was not projected.' }
    if ($workspace.capability_routing.catalog.read_mode -ne 'cache-first' -or $workspace.capability_routing.catalog.never_block_on_external_capability -ne $true) { throw 'Capability routing catalog policy was not projected.' }
    if (@($workspace.capability_routing.exposure.meta_operations) -notcontains 'search' -or @($workspace.capability_routing.exposure.meta_operations) -notcontains 'inspect' -or @($workspace.capability_routing.exposure.meta_operations) -notcontains 'invoke') { throw 'Capability routing search-inspect-invoke route was not projected.' }
    if ($workspace.capability_routing.gates.deferred_route_may_bypass_gate -ne $false -or $workspace.capability_routing.gates.intent_labels_grant_authority -ne $false) { throw 'Capability routing approval and authority gates were weakened.' }
    if (-not $workspace.capability_routing.state_contract -or -not $workspace.capability_routing.failure_boundary -or $workspace.capability_routing.extension_points.panel -ne 'workspace.capability-routing.panel.v1' -or $workspace.capability_routing.extension_points.action_adapter -ne 'workspace.typed-action-bridge.capability-routing') { throw 'Capability routing state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.memory_skill_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the memory-skill additive contract.' }
    if ($workspace.memory_skill.model -ne 'agent-memory-as-skill-snapshot' -or $workspace.memory_skill.owner -ne 'experience-memory-agent' -or $workspace.memory_skill.authority_owner -ne 'global-experience-agent') { throw 'Memory-as-skill capability was not projected with its owner boundary.' }
    if (@($workspace.memory_skill.operations).Count -ne 4 -or @($workspace.memory_skill.operations | Where-Object id -eq 'SearchMemory').Count -ne 1 -or @($workspace.memory_skill.operations | Where-Object id -eq 'RenderMemorySnapshot').Count -ne 1) { throw 'Memory-as-skill operations were not projected.' }
    if ($workspace.memory_skill.memory_state.content_exposed -ne $false -or $workspace.memory_skill.extension_points.panel -ne 'workspace.agent-memory.panel.v1') { throw 'Memory projection exposed content or omitted its panel extension point.' }
    if (-not $workspace.memory_skill.state_contract -or -not $workspace.memory_skill.failure_boundary -or $workspace.memory_skill.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-memory') { throw 'Memory-as-skill state, failure, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.chunking_retrieval_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the chunking-retrieval additive contract.' }
    if ($workspace.chunking_retrieval.model -ne 'agent-chunking-retrieval-snapshot' -or $workspace.chunking_retrieval.owner -ne 'codex-information-gathering' -or $workspace.chunking_retrieval.status -ne 'ready') { throw 'Chunking-retrieval capability was not projected with its owner and runner binding.' }
    if ($workspace.chunking_retrieval.local_baseline -notmatch 'BM25-lite' -or $workspace.chunking_retrieval.calibration.default_refusal_threshold -ne 0.35 -or @($workspace.chunking_retrieval.metrics | Where-Object { $_ -eq 'expected_calibration_error' }).Count -ne 1) { throw 'Chunking-retrieval baseline or calibration contract was not projected.' }
    if (-not $workspace.chunking_retrieval.state_contract -or -not $workspace.chunking_retrieval.failure_boundary -or $workspace.chunking_retrieval.extension_points.panel -ne 'workspace.agent-chunking-retrieval.panel.v1' -or $workspace.chunking_retrieval.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-chunking-retrieval') { throw 'Chunking-retrieval state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.skill_invocation_governance_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the skill-invocation governance additive contract.' }
    if ($workspace.skill_invocation_governance.model -ne 'agent-skill-invocation-governance-snapshot' -or $workspace.skill_invocation_governance.owner -ne 'codex-self-evolution' -or $workspace.skill_invocation_governance.status -ne 'ready') { throw 'Skill-invocation governance capability was not projected with its owner boundary.' }
    if (@($workspace.skill_invocation_governance.invocation_classes).Count -ne 2 -or @($workspace.skill_invocation_governance.workflow_adaptations).Count -lt 6 -or $workspace.skill_invocation_governance.information_hierarchy.dynamic_adjustment_enabled -ne $true) { throw 'Skill-invocation caller classes, workflow adaptations, or dynamic description economy were not projected.' }
    if (-not $workspace.skill_invocation_governance.state_contract -or -not $workspace.skill_invocation_governance.failure_boundary -or $workspace.skill_invocation_governance.extension_points.panel -ne 'workspace.agent-skill-invocation.panel.v1' -or $workspace.skill_invocation_governance.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-skill-invocation') { throw 'Skill-invocation governance state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.intent_recognition_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the intent-recognition additive contract.' }
    if ($workspace.intent_recognition.model -ne 'agent-intent-recognition-snapshot' -or $workspace.intent_recognition.owner -ne 'codex-self-evolution' -or $workspace.intent_recognition.status -ne 'ready') { throw 'Intent-recognition capability was not projected with its owner boundary.' }
    if (@($workspace.intent_recognition.layers).Count -ne 4 -or $workspace.intent_recognition.grill_me.enabled -ne $true -or $workspace.intent_recognition.grill_me.max_questions -gt 3 -or $workspace.intent_recognition.safety.intent_labels_grant_authority -ne $false) { throw 'Intent layers, bounded Grill-me, or authority safety contract was not projected.' }
    if (-not $workspace.intent_recognition.state_contract -or -not $workspace.intent_recognition.failure_boundary -or $workspace.intent_recognition.extension_points.panel -ne 'workspace.agent-intent-recognition.panel.v1' -or $workspace.intent_recognition.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-intent-recognition') { throw 'Intent-recognition state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.loop_control_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the loop-control additive contract.' }
    if ($workspace.loop_control.model -ne 'agent-loop-control-snapshot' -or $workspace.loop_control.owner -ne 'codex-self-evolution' -or $workspace.loop_control.status -ne 'ready') { throw 'Loop-control capability was not projected with its owner boundary.' }
    if (@($workspace.loop_control.phases).Count -ne 5 -or $workspace.loop_control.control_points.max_iterations_default -ne 10 -or @($workspace.loop_control.control_points.termination_stop_conditions).Count -lt 3 -or $workspace.loop_control.evaluation.owner_gate_preserved -ne $true) { throw 'Loop phases, bounded ceiling, termination, or owner-gate contract was not projected.' }
    if (-not $workspace.loop_control.state_contract -or -not $workspace.loop_control.failure_boundary -or $workspace.loop_control.extension_points.panel -ne 'workspace.agent-loop-control.panel.v1' -or $workspace.loop_control.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-loop-control') { throw 'Loop-control state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.autonomous_capability_decision_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the autonomous capability decision additive contract.' }
    if ($workspace.autonomous_capability_decision.model -ne 'agent-autonomous-capability-decision-snapshot' -or $workspace.autonomous_capability_decision.owner -ne 'codex-self-evolution' -or $workspace.autonomous_capability_decision.status -ne 'ready') { throw 'Autonomous capability decision policy was not projected with its owner boundary.' }
    if (@($workspace.autonomous_capability_decision.decision_classes).Count -lt 4 -or @($workspace.autonomous_capability_decision.capabilities).Count -lt 5 -or $workspace.autonomous_capability_decision.contract.selection_is_not_authority -ne $true -or $workspace.autonomous_capability_decision.conflict_policy.negative_trigger_wins -ne $true) { throw 'Autonomous capability decision classes, capability catalog, or authority safeguards were not projected.' }
    if (-not $workspace.autonomous_capability_decision.state_contract -or -not $workspace.autonomous_capability_decision.failure_boundary -or $workspace.autonomous_capability_decision.extension_points.panel -ne 'workspace.agent-autonomous-capability.panel.v1' -or $workspace.autonomous_capability_decision.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-autonomous-capability') { throw 'Autonomous capability decision state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.interface_policy_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the interface-policy additive contract.' }
    if ($workspace.interface_policy.model -ne 'agent-interface-policy-snapshot' -or $workspace.interface_policy.owner -ne 'codex-architecture-iteration' -or $workspace.interface_policy.status -ne 'ready' -or $workspace.interface_policy.default_decision -ne 'deny') { throw 'Interface policy was not projected with its owner and deny-by-default boundary.' }
    if (@($workspace.interface_policy.interfaces).Count -lt 4 -or @($workspace.interface_policy.permission_classes).Count -lt 5 -or $workspace.interface_policy.authority_contract.default_scope -ne 'functional' -or $workspace.interface_policy.structural_surface_count -lt 10) { throw 'Interface scopes, permissions, authority contract, or structural boundary were not projected.' }
    if (-not $workspace.interface_policy.state_contract -or -not $workspace.interface_policy.failure_boundary -or $workspace.interface_policy.extension_points.panel -ne 'workspace.agent-interface-policy.panel.v1' -or $workspace.interface_policy.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-interface-policy') { throw 'Interface policy state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.transport_recovery_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the transport-recovery additive contract.' }
    if ($workspace.transport_recovery.model -ne 'agent-transport-recovery-snapshot' -or $workspace.transport_recovery.owner -ne 'codex-self-evolution' -or $workspace.transport_recovery.status -ne 'ready') { throw 'Transport recovery policy was not projected with its owner boundary.' }
    if ($workspace.transport_recovery.recovery.exit_type -ne 'restart-required' -or $workspace.transport_recovery.recovery.preserve_session -ne $true -or $workspace.transport_recovery.recovery.preserve_pending_writes -ne $true -or $workspace.transport_recovery.detection.host_watchdog.never_force_kill -ne $true) { throw 'Transport recovery restart, persistence, or host safety contract was not projected.' }
    if (-not $workspace.transport_recovery.state_contract -or -not $workspace.transport_recovery.failure_boundary -or $workspace.transport_recovery.extension_points.panel -ne 'workspace.agent-transport-recovery.panel.v1' -or $workspace.transport_recovery.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-transport-recovery') { throw 'Transport recovery state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.relation_evolution_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the relation-evolution additive contract.' }
    if ($workspace.relation_evolution.model -ne 'agent-relation-evolution-snapshot' -or $workspace.relation_evolution.owner -ne 'codex-architecture-iteration' -or $workspace.relation_evolution.status -notin @('adaptive','active')) { throw 'Relation evolution was not projected with its owner and adaptive status.' }
    if (@($workspace.relation_evolution.relations).Count -lt 1 -or @($workspace.relation_evolution.shared_information_units).Count -lt 1 -or @($workspace.relation_evolution.shared_functional_units).Count -lt 1 -or $workspace.relation_evolution.authority.mode_is_not_authority -ne $true -or $workspace.relation_evolution.authority.owner_gates_preserved -ne $true -or $workspace.relation_evolution.authority.write_surface_expansion -ne $false) { throw 'Relation graph, shared units, or authority safeguards were not projected.' }
    if (-not $workspace.relation_evolution.state_contract -or -not $workspace.relation_evolution.failure_boundary -or $workspace.relation_evolution.extension_points.panel -ne 'workspace.agent-relation-evolution.panel.v1' -or $workspace.relation_evolution.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-relation-evolution') { throw 'Relation evolution state, failure, panel, or action-adapter contract is incomplete.' }
    if ([int]$workspace.source_schema.phase_progress_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the phase-progress additive contract.' }
    if ([int]$workspace.source_schema.optimization_recovery_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the optimization-recovery additive contract.' }
    if ([int]$workspace.source_schema.native_cdp_evidence_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the Native CDP evidence additive contract.' }
    if ($workspace.native_runtime_evidence.model -ne 'native-cdp-evidence-snapshot' -or $workspace.native_runtime_evidence.status -ne 'unavailable' -or $workspace.native_runtime_evidence.evidence_kind -ne 'not_requested' -or $workspace.native_runtime_evidence.projectable -ne $false -or @($workspace.native_runtime_evidence.available_capabilities).Count -ne 0) { throw 'Ordinary local Workspace projection incorrectly required or declared Native CDP.' }
    if ($workspace.native_runtime_evidence.provider_routing_independent -ne $true -or $workspace.capability_routing.status -ne 'ready') { throw 'Unavailable Native CDP changed the independent Provider/capability routing projection.' }
    if (-not $workspace.native_runtime_evidence.state_contract -or -not $workspace.native_runtime_evidence.failure_boundary -or -not $workspace.native_runtime_evidence.proving_validator) { throw 'Native CDP evidence state, failure, or validator contract is incomplete.' }
    if ([int]$workspace.source_schema.fusion_projection_snapshot_schema_version -ne 1) { throw 'Workspace source schema omitted the fusion projection parity contract.' }
    $fusion = $workspace.fusion_projection
    if ($fusion.model -ne 'agent-fusion-projection-parity-snapshot' -or $fusion.owner -ne 'codex-self-evolution' -or $fusion.status -ne 'attention') { throw 'Fusion projection did not preserve the fixture recovery state as attention.' }
    if ($fusion.cycle.cycle_id -ne $phaseProgressState.current_cycle.cycle_id -or $fusion.cycle.plan_cycle_id -ne $phaseProgressState.current_cycle.cycle_id -or $fusion.cycle.bound -ne $true) { throw 'Fusion projection cycle and plan identity are not bound to current authority.' }
    if ($fusion.stable_contracts.task_summary_v2.preserved -ne $true -or $fusion.stable_contracts.optimization_assessment_v3.preserved -ne $true -or [int]$fusion.stable_contracts.optimization_assessment_v3.version -ne [int]$assessmentContractVersion -or $fusion.stable_contracts.work_item_planning_v3.preserved -ne $true -or [int]$fusion.stable_contracts.work_item_planning_v3.version -ne $planningContractVersion -or $fusion.stable_contracts.work_item_planning_v3.projection_only -ne $true) { throw 'Fusion projection drifted from a preserved v2 contract.' }
    if ($fusion.gea_runtime.phase -ne 'running' -or $fusion.gea_runtime.pending_write_count -ne 1 -or $fusion.gea_runtime.save_point.accepted -ne $false -or $fusion.gea_runtime.queue_and_savepoint_stable -ne $false) { throw 'Fusion projection hid the fixture GEA queue/savepoint recovery boundary.' }
    if ($fusion.continuation_alignment.aligned -ne $false -or $fusion.continuation_alignment.status -notin @('attention','unavailable') -or $fusion.continuation_alignment.gea_next_todo_id -ne '') { throw 'Fusion projection invented continuation alignment for a fixture without a GEA next-turn todo.' }
    $mismatch = $fusion.continuation_alignment.mismatch_diagnostics
    if ($mismatch.status -ne 'diagnosed' -or $mismatch.reason_code -ne 'source_missing' -or @($mismatch.disagreeing_sources).Count -ne 1 -or $mismatch.disagreeing_sources[0] -ne 'gea_next_turn') { throw 'Fusion projection did not identify the missing GEA continuation source.' }
    if ($mismatch.reentry_condition.mode -ne 'event' -or $mismatch.reentry_condition.event -ne 'continuation_sources_changed' -or $mismatch.reentry_condition.retry_allowed -ne $false -or $mismatch.reentry_condition.provider_mutation_allowed -ne $false -or $mismatch.reentry_condition.native_probe_required -ne $false -or $mismatch.reentry_condition.loopx_slot_spend_allowed -ne $false) { throw 'Continuation mismatch reentry weakened retry, Provider, Native, or LoopX slot boundaries.' }
    if (($fusion.continuation_alignment | ConvertTo-Json -Depth 8) -match 'secret|raw_payload') { throw 'Fusion continuation alignment leaked non-allowlisted state.' }
    if ($fusion.native_interface.status -ne 'unavailable' -or $fusion.native_interface.projectable -ne $false -or $fusion.llm_integration.independent_from_native -ne $true -or $fusion.llm_integration.status -ne 'blocked') { throw 'Fusion projection coupled unavailable Native evidence to Provider routing or hid the typed quota blocker.' }
    if ($fusion.llm_integration.status -ne 'blocked' -or $fusion.llm_integration.official_usage_limits.status -ne 'blocked' -or $fusion.llm_integration.official_usage_limits.provider_state -ne 'exhausted' -or $fusion.llm_integration.official_usage_limits.blocker_type -ne 'provider_quota_exhausted' -or $fusion.llm_integration.official_usage_limits.loopx_slots_are_separate -ne $true -or $fusion.llm_integration.official_usage_limits.loopx_slot_spend_allowed -ne $false -or $fusion.llm_integration.official_usage_limits.polling_from_projection -ne $false -or $fusion.llm_integration.privacy_and_credentials.credential_values_projected -ne $false -or $fusion.llm_integration.streaming_and_transport.restart_required_exit -ne 'restart-required') { throw 'Fusion projection weakened usage-limit, privacy, credential, or transport boundaries.' }
    $quotaSeparationCheck = @($fusion.cross_layer_checks | Where-Object id -eq 'provider-quota-slot-separation')
    if ($quotaSeparationCheck.Count -ne 1 -or $quotaSeparationCheck[0].passed -ne $true) { throw 'Fusion projection omitted provider quota and LoopX slot separation evidence.' }
    $continuationCheck = @($fusion.cross_layer_checks | Where-Object id -eq 'continuation-todo-alignment')
    if ($continuationCheck.Count -ne 1 -or $continuationCheck[0].passed -ne $false) { throw 'Fusion projection omitted the negative continuation-alignment fixture.' }
    if (@($fusion.cross_layer_checks).Count -lt 6 -or -not $fusion.state_contract -or -not $fusion.failure_boundary -or $fusion.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-fusion-projection') { throw 'Fusion projection cross-layer, state, failure, or typed-action contract is incomplete.' }
    if (-not $workspace.phase_progress.phase_plan -or $workspace.phase_progress.phase_plan.reporting_rule -notmatch 'historical completion is reference-only' -or $workspace.phase_progress.phase_plan.transition_rule -notmatch 'accepted savepoint' -or $workspace.phase_progress.phase_plan.rollback_rule -notmatch 'rollback') { throw 'Cycle-aware phase plan non-carry-forward reporting, transition rule, or rollback rule is incomplete.' }
    if ($workspace.phase_progress.model -ne 'agent-phase-progress-snapshot' -or $workspace.phase_progress.desktop_scope -ne '1440x900' -or $workspace.phase_progress.mobile_in_scope -ne $false) { throw 'Phase-progress scope or model contract is invalid.' }
    if ($hasAuthoritativePhaseState) {
        if ([int]$workspace.source_schema.phase_plan_snapshot_schema_version -ne 2 -or [int]$workspace.phase_progress.phase -notin @(1,2,3)) { throw 'Active cycle phase plan or phase identity is invalid.' }
        if ($workspace.phase_progress.projection_coverage.total -lt 1 -or $workspace.phase_progress.projection_coverage.completed -lt 0 -or $workspace.phase_progress.projection_coverage.completed -gt $workspace.phase_progress.projection_coverage.total -or $workspace.phase_progress.remaining_gaps.total -lt 1 -or $workspace.phase_progress.remaining_gaps.count -lt 0 -or $workspace.phase_progress.remaining_gaps.count -gt $workspace.phase_progress.remaining_gaps.total -or $workspace.phase_progress.remaining_gaps.percent -lt 0 -or $workspace.phase_progress.remaining_gaps.percent -gt 100) { throw 'Phase-progress coverage or remaining-gap metrics are invalid.' }
        $currentPhaseNumber = [int]$workspace.phase_progress.current_phase.number
        $currentPhaseReady = [string]$workspace.phase_progress.current_phase.status -eq 'ready'
        $phase2Expected = if ($currentPhaseNumber -gt 2) { $true } elseif ($currentPhaseNumber -eq 2) { $currentPhaseReady } else { $currentPhaseReady }
        $phase3Expected = if ($currentPhaseNumber -gt 2) { $true } elseif ($currentPhaseNumber -eq 2) { $currentPhaseReady } else { $false }
        if ($workspace.phase_progress.phase2_allowed -ne $phase2Expected -or $workspace.phase_progress.phase3_allowed -ne $phase3Expected) { throw 'Active phase gates drifted from current phase evidence.' }
        if ($workspace.phase_progress.current_phase.gate -eq 'native_cdp_channel') {
            if ($workspace.optimization_recovery.status -ne 'blocked' -or $workspace.optimization_recovery.blocker_type -ne 'native_cdp' -or $workspace.optimization_recovery.resume_when -ne 'capacity_available:native_cdp_channel' -or $workspace.optimization_recovery.slot_spend -ne 'none') { throw 'Current-cycle Native recovery blocker, resume condition, or no-spend contract is incomplete.' }
        } elseif ($workspace.optimization_recovery.status -ne 'unavailable' -or -not [string]::IsNullOrWhiteSpace([string]$workspace.optimization_recovery.blocker_type)) {
            throw 'A non-Native current phase projected stale Native recovery evidence.'
        }
        if ($workspace.optimization_recovery.cycle_filter.current_cycle_id -ne $phaseProgressState.current_cycle.cycle_id -or $workspace.optimization_recovery.cycle_filter.selected_current_cycle -ne $false -or [int]$workspace.optimization_recovery.cycle_filter.current_cycle_candidate_count -ne 0 -or [int]$workspace.optimization_recovery.cycle_filter.ignored_noncurrent_candidate_count -ne 1 -or [int]$workspace.optimization_recovery.cycle_filter.malformed_candidate_count -ne 0) {
            throw 'Current-cycle Native blocker isolation did not reject the stale-cycle negative fixture.'
        }
    } else {
        $resetManifest = Get-Content -LiteralPath $resetManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$workspace.source_schema.phase_plan_snapshot_schema_version -ne 0 -or [int]$workspace.phase_progress.phase -ne 0 -or $workspace.phase_progress.phase_name -ne 'pre-plan' -or $workspace.phase_progress.status -ne 'awaiting-fresh-plan') { throw 'Clean reset did not project an explicit pre-plan state.' }
        if ($workspace.phase_progress.reset_boundary.active -ne $true -or $workspace.phase_progress.reset_boundary.status -notin @('ready_for_fresh_study','fresh_plan_active') -or $workspace.phase_progress.reset_boundary.historical_authority -ne 'reference_only_zero_score' -or $workspace.phase_progress.reset_boundary.inherited_phase -ne $null -or $workspace.phase_progress.reset_boundary.inherited_todo -ne $null -or [int]$workspace.phase_progress.reset_boundary.inherited_completion -ne 0) { throw 'Clean-reset zero-inheritance boundary was not projected.' }
        if ($resetManifest.status -ne $workspace.phase_progress.reset_boundary.status -or $workspace.phase_progress.phase_plan.path -ne $null -or $workspace.phase_progress.phase_plan.status -ne 'absent-awaiting-fresh-plan') { throw 'Clean-reset manifest and absent phase-plan projection drifted.' }
        if ([int]$workspace.phase_progress.projection_coverage.completed -ne 0 -or [int]$workspace.phase_progress.projection_coverage.total -ne 0 -or [int]$workspace.phase_progress.current_phase.number -ne 0 -or $workspace.phase_progress.current_phase.status -ne 'awaiting-plan' -or $workspace.phase_progress.phase2_allowed -ne $false -or $workspace.phase_progress.phase3_allowed -ne $false) { throw 'Clean reset inherited phase progress or opened a later gate.' }
        if ($workspace.optimization_recovery.status -ne 'unavailable' -or -not [string]::IsNullOrWhiteSpace([string]$workspace.optimization_recovery.blocker_type)) { throw 'Clean reset retained a stale Native recovery blocker.' }
    }
    if (-not $workspace.phase_progress.state_contract -or -not $workspace.phase_progress.failure_boundary -or $workspace.phase_progress.extension_points.panel -ne 'workspace.agent-phase-progress.panel.v1') { throw 'Phase-progress state, failure, or extension contract is incomplete.' }
    if ($workspace.optimization_recovery.model -ne 'agent-optimization-recovery-snapshot') { throw 'Optimization recovery model contract is incomplete.' }
    if (-not $workspace.optimization_recovery.state_contract -or -not $workspace.optimization_recovery.failure_boundary -or $workspace.optimization_recovery.extension_points.panel -ne 'workspace.agent-optimization-recovery.panel.v1' -or $workspace.optimization_recovery.extension_points.action_adapter -ne 'workspace.typed-action-bridge.agent-optimization-recovery') { throw 'Optimization recovery state, failure, panel, or action-adapter contract is incomplete.' }
    if (-not $workspace.phase_progress.current_phase -or [int]$workspace.phase_progress.current_phase.number -lt 0 -or -not $workspace.phase_progress.current_phase.name -or -not $workspace.phase_progress.current_phase.status -or -not $workspace.phase_progress.current_phase.gate) { throw 'Current-phase report projection is incomplete.' }
    $currentPhaseProof = $workspace.phase_progress.current_phase.proof
    if (-not $currentPhaseProof -or [int]$currentPhaseProof.completed -lt 0 -or [int]$currentPhaseProof.total -lt 0 -or [int]$currentPhaseProof.remaining -lt 0 -or [double]$currentPhaseProof.percent -lt 0 -or [double]$currentPhaseProof.percent -gt 100) { throw 'Current-phase proof ratio is invalid.' }
    $currentPhaseImplementation = $workspace.phase_progress.current_phase.implementation
    $currentPhaseAcceptance = $workspace.phase_progress.current_phase.acceptance
    if (-not $currentPhaseImplementation -or -not $currentPhaseAcceptance -or [int]$currentPhaseImplementation.total -lt 1 -or [int]$currentPhaseImplementation.remaining -lt 0 -or [double]$currentPhaseImplementation.percent -lt 0 -or [double]$currentPhaseImplementation.percent -gt 100 -or [int]$currentPhaseAcceptance.total -lt 1 -or [int]$currentPhaseAcceptance.remaining -lt 0 -or [double]$currentPhaseAcceptance.percent -lt 0 -or [double]$currentPhaseAcceptance.percent -gt 100) { throw 'Current-phase implementation and acceptance progress are incomplete or invalid.' }
    if ($hasAuthoritativePhaseState) {
        $cycleProgress = $phaseProgressState.current_cycle
        if ([int]$workspace.phase_progress.current_phase.number -ne [int]$cycleProgress.current_phase -or [int]$currentPhaseImplementation.completed -ne [int]$cycleProgress.implementation.completed -or [int]$currentPhaseImplementation.total -ne [int]$cycleProgress.implementation.total -or [int]$currentPhaseAcceptance.completed -ne [int]$cycleProgress.acceptance.completed -or [int]$currentPhaseAcceptance.total -ne [int]$cycleProgress.acceptance.total) { throw 'Current phase projection drifted from the independent current-cycle authority.' }
        $currentCycleRowCount = @($cycleProgress.current_phase_state.rows).Count
        $expectedZeroBaseline = "0-of-$currentCycleRowCount"
        if ($cycleProgress.historical_completion_carries_forward -ne $false -or $currentCycleRowCount -lt 1 -or $cycleProgress.initial_baseline.implementation -ne $expectedZeroBaseline -or $cycleProgress.initial_baseline.acceptance -ne $expectedZeroBaseline) { throw 'Fresh cycle did not preserve its independent dynamic zero baseline.' }
        $futureGateOpenedEarly = if ([int]$cycleProgress.current_phase -eq 1 -and $currentPhaseAcceptance.remaining -gt 0) {
            $workspace.phase_progress.phase2_allowed -ne $false -or $workspace.phase_progress.phase3_allowed -ne $false
        } elseif ([int]$cycleProgress.current_phase -eq 2 -and $currentPhaseAcceptance.remaining -gt 0) {
            $workspace.phase_progress.phase3_allowed -ne $false
        } else {
            $false
        }
        if ([int]$workspace.phase_progress.remaining_gaps.count -ne [int]$cycleProgress.acceptance.remaining -or $futureGateOpenedEarly) { throw 'Historical completion incorrectly changed current-cycle gaps or opened a future phase gate.' }
    }
    if ([int]$workspace.phase_progress.current_phase.number -eq 2 -and $workspace.phase_progress.current_phase.gate -eq 'native_cdp_channel') {
        $phase2EvidencePath = [string]$workspace.phase_progress.current_phase.evidence_path
        if ([string]::IsNullOrWhiteSpace($phase2EvidencePath) -or -not (Test-Path -LiteralPath (Join-Path $root $phase2EvidencePath) -PathType Leaf)) { throw 'Phase-2 current-phase report did not bind an existing validation evidence artifact.' }
    }
    $attempt = @($workspace.attempts)[0]
    if ($attempt.execution_state -ne 'completed' -or $attempt.work_item_id -ne $sessionId) { throw 'Attempt execution state was not separated from Work Item completion.' }
    if (-not $workspace.workflow.work_item_completion_independent_from_attempt -or -not $workspace.workflow.leader_stops_after_dispatch -or -not $workspace.workflow.final_accountable_review_required) { throw 'Workspace workflow does not preserve the learned leader and completion protocol.' }
    if ([int]$workspace.source_schema.optimization_assessment_contract_version -ne $assessmentContractVersion -or [string]::IsNullOrWhiteSpace([string]$workspace.source_schema.optimization_assessment_contract_digest)) { throw 'Optimization Assessment contract v2 provenance is missing.' }
    if ([int]$workspace.source_schema.work_item_planning_contract_version -ne $planningContractVersion -or [string]::IsNullOrWhiteSpace([string]$workspace.source_schema.work_item_planning_contract_digest)) { throw 'Work Item Planning contract v2 provenance is missing.' }
    $rootAssessment = $rootItem.optimization_assessment
    if (-not $rootAssessment -or $rootAssessment.contract.version -ne [string]$assessmentContractVersion -or $rootAssessment.scope.work_item_id -ne $rootItem.id -or @($rootAssessment.stages).Count -ne 3 -or @($rootAssessment.extension_descriptors).Count -lt 2) { throw 'Root Work Item did not expose the scoped Optimization Assessment v2 contract.' }
    $graph = $rootItem.planning.workflow.graph
    if (-not $graph -or @($graph.nodes).Count -lt 4 -or @($graph.edges).Count -lt 3 -or @($graph.ports).Count -lt 8 -or $graph.provenance.projection_only -ne $true -or [int]$graph.version -ne $planningContractVersion -or -not $graph.derivation -or [bool]$graph.derivation.projection_only -ne $true) { throw 'Work Item Planning v2 graph projection is incomplete or not projection-only.' }
    if ($graph.current_node -notmatch [regex]::Escape($rootItem.id)) { throw 'Planning graph current node is not scoped to the Work Item.' }
    $futureEvent = @($workspace.run_events | Where-Object type -eq 'future_event')[0]
    if ($null -eq $futureEvent -or @($futureEvent.data.PSObject.Properties).Count -ne 0) { throw 'Unknown event payload was not discarded.' }
    if ($stateHashBefore -ne $stateHashAfter -or -not $workspace.compatibility.active_run_snapshot_immutable) { throw 'Workspace projection mutated an active durable state snapshot.' }
    if ($workspace.compatibility.mutation_endpoints -or $workspace.compatibility.provider_switch_from_projection -or -not $workspace.team.authority_inherited_not_expanded) { throw 'Workspace projection expanded authority or exposed mutation behavior.' }

    $jsonPath = Join-Path $outputRoot 'latest.json'
    $htmlPath = Join-Path $outputRoot 'latest.html'
    if (-not (Test-Path -LiteralPath $jsonPath -PathType Leaf) -or -not (Test-Path -LiteralPath $htmlPath -PathType Leaf)) { throw 'Workspace JSON or static HTML output is missing.' }
    $renderedText = [IO.File]::ReadAllText($jsonPath) + [IO.File]::ReadAllText($htmlPath)
    foreach ($secret in @('fixture-secret-child','fixture-secret-turn','fixture-secret-source','fixture-secret-output','fixture-secret-evidence','fixture-secret-future-event','fixture-secret-finished','ignored-future-value')) {
        if ($renderedText -match [regex]::Escape($secret)) { throw "Workspace leaked forbidden fixture data: $secret" }
    }
    foreach ($mutationSurface in @('<form','fetch(','XMLHttpRequest','WebSocket(','provider-switch','credential-input')) {
        if ($renderedText -match [regex]::Escape($mutationSurface)) { throw "Static workspace exposed a mutation surface: $mutationSurface" }
    }
    foreach ($requiredSurface in @('Codex 智能体团队','工作项','执行记录','在 Codex 中操作','完成约束','data-work-id','data-machine-value','Content-Security-Policy','inspector-title','lang="zh-CN"')) {
        if ($renderedText -notmatch [regex]::Escape($requiredSurface)) { throw "Workspace omitted a required Multica/Codex interaction surface: $requiredSurface" }
    }

    [pscustomobject][ordered]@{
        status = 'passed'
        model = 'agent-collaboration-workspace-test'
        work_items = @($workspace.work_items).Count
        attempts = @($workspace.attempts).Count
        unknown_state_fields_tolerated = $true
        unknown_event_payloads_ignored = $true
        malformed_events_degraded = $true
        active_snapshot_immutable = $true
        work_item_attempt_separation = $true
        leader_stop_after_dispatch = $true
        final_accountable_review = $true
        codex_shell_visual_contract = $true
        chinese_presentation_with_stable_machine_values = $true
        read_only_work_item_inspector = $true
        secret_redaction = $true
        mutation_endpoints = $false
        usable_session_auto_selection = $true
        optimization_assessment_v3 = $true
        planning_graph_projection = $true
        work_item_outline_summary_v1 = $true
        outline_real_data_binding = $true
        outline_extension_points = $true
        resource_optimization_snapshot_v1 = $true
        resource_optimization_real_data_binding = $true
        resource_optimization_extension_points = $true
        task_recovery_snapshot_v1 = $true
        task_recovery_real_state_binding = $true
        task_recovery_extension_points = $true
        provider_quota_snapshot_v1 = $true
        provider_quota_loopx_slot_separation = $true
        provider_quota_event_wake = $true
        typed_recovery_inspection = $true
        recovery_inspection_no_poll_retry_or_spend = $true
        recovery_inspection_three_surface_parity = $true
        fusion_continuation_alignment = $true
        source_output_evidence_trace_v1 = $true
        evidence_trace_real_state_binding = $true
        evidence_trace_extension_points = $true
        capability_routing_snapshot_v1 = $true
        capability_routing_policy_binding = $true
        capability_routing_extension_points = $true
        memory_skill_snapshot_v1 = $true
        memory_skill_policy_binding = $true
        memory_skill_extension_points = $true
        chunking_retrieval_snapshot_v1 = $true
        chunking_retrieval_policy_binding = $true
        chunking_retrieval_extension_points = $true
        skill_invocation_governance_snapshot_v1 = $true
        skill_invocation_governance_policy_binding = $true
        skill_invocation_governance_extension_points = $true
        intent_recognition_snapshot_v1 = $true
        intent_recognition_policy_binding = $true
        intent_recognition_extension_points = $true
        loop_control_snapshot_v1 = $true
        loop_control_policy_binding = $true
        loop_control_extension_points = $true
        autonomous_capability_decision_snapshot_v1 = $true
        autonomous_capability_decision_policy_binding = $true
        autonomous_capability_decision_extension_points = $true
        interface_policy_snapshot_v1 = $true
        interface_policy_binding = $true
        interface_policy_extension_points = $true
        transport_recovery_snapshot_v1 = $true
        transport_recovery_policy_binding = $true
        transport_recovery_extension_points = $true
        relation_evolution_snapshot_v1 = $true
        relation_evolution_policy_binding = $true
        relation_evolution_extension_points = $true
        phase_progress_snapshot_v1 = $true
        phase_progress_metrics = $true
        phase_progress_evidence_binding = $true
        phase_progress_extension_points = $true
    } | ConvertTo-Json -Depth 5
} finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
