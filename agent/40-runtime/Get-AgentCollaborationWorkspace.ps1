[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$SessionId = '',
    [string]$StateRoot = '',
    [string]$RuntimeSourceProfilePath = '',
    [string]$OutputRoot = '',
    [string]$PhaseValidationEvidenceRootOverride = '',
    [string]$ProviderQuotaStatePathOverride = '',
    [string]$TaskPlanStorePath = '',
    [string]$TaskEvidencePath = '',
    [string]$TaskEvidenceProject = '',
    [string]$TaskEvidenceRoot = '',
    [string]$DecisionRequestsPath = '',
    [ValidateRange(0, 65535)]
    [int]$NativeCdpPort = 0,
    [switch]$SkipCodexProbe,
    [switch]$SkipView
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-collaboration-workspace-policy.json'
$optimizationContractPath = Join-Path $root 'config\agent-optimization-assessment-contract.json'
$taskSummaryContractPath = Join-Path $root 'config\agent-task-summary-contract.json'
$planningContractPath = Join-Path $root 'config\agent-work-item-planning-contract.json'
$ownerRegistryPath = Join-Path $root 'config\agent-owner-connections.json'
$capabilityRoutingPolicyPath = Join-Path $root 'config\agent-capability-routing-policy.json'
$memorySkillPolicyPath = Join-Path $root 'config\agent-memory-skill-policy.json'
$chunkingRetrievalPolicyPath = Join-Path $root 'config\agent-chunking-retrieval-policy.json'
$skillInvocationPolicyPath = Join-Path $root 'config\agent-skill-invocation-policy.json'
$intentPolicyPath = Join-Path $root 'config\agent-intent-policy.json'
$loopPolicyPath = Join-Path $root 'config\agent-loop-policy.json'
$autonomousCapabilityPolicyPath = Join-Path $root 'config\agent-autonomous-capability-decision-policy.json'
$interfacePolicyPath = Join-Path $root 'config\agent-interface-policy.json'
$transportRecoveryRuntimePath = Join-Path $root 'agent\40-runtime\TransportRecovery.ps1'
$relationSyncController = Join-Path $root 'agent\80-maintenance\Sync-AgentRelationEvolution.ps1'
$phaseProgressStatePath = Join-Path $root '.codex\project\agent-collaboration-workspace\phase-progress-state.json'
$phasePlanPath = Join-Path $root '.codex\project\agent-collaboration-workspace\phase-plan.json'
$resetManifestPath = Join-Path $root '.codex\project\agent-collaboration-workspace\reset-manifest.json'
$providerQuotaContractPath = Join-Path $root 'config\provider-quota-continuity-contract.json'
$providerQuotaStatePath = if ($ProviderQuotaStatePathOverride) {
    (Resolve-Path -LiteralPath $ProviderQuotaStatePathOverride).Path
} else {
    Join-Path $root '.codex\project\agent-collaboration-workspace\runtime\provider-quota-state.json'
}
$phaseValidationEvidenceRoot = if ($PhaseValidationEvidenceRootOverride) {
    (Resolve-Path -LiteralPath $PhaseValidationEvidenceRootOverride).Path
} else {
    Join-Path $root '.codex\project\agent-collaboration-workspace\evidence'
}
$workspaceSettingsPath = Join-Path $root '.codex\project\agent-collaboration-workspace\task-settings.json'
$decisionRequestsPath = if ([string]::IsNullOrWhiteSpace($DecisionRequestsPath)) { Join-Path $root '.codex\project\agent-collaboration-workspace\decision-requests.json' } else { [IO.Path]::GetFullPath($DecisionRequestsPath) }
$taskPlansPath = if ([string]::IsNullOrWhiteSpace($TaskPlanStorePath)) { Join-Path $root '.codex\project\agent-collaboration-workspace\task-plans.json' } else { [IO.Path]::GetFullPath($TaskPlanStorePath) }
$relationProvider = Join-Path $root 'agent\40-runtime\Get-AgentRelationSnapshot.ps1'
$runtimeSourceProvider = Join-Path $root 'agent\40-runtime\Get-AgentRuntimeSourceSnapshot.ps1'
$outlineSummaryProvider = Join-Path $root 'agent\40-runtime\Get-AgentWorkItemOutlineSummary.ps1'
$resourceOptimizationProvider = Join-Path $root 'agent\40-runtime\Get-AgentResourceOptimizationSnapshot.ps1'
$nativeCdpProbe = Join-Path $root 'scripts\Get-CodexNativeCdpObservation.ps1'
$viewRenderer = Join-Path $root 'agent\80-maintenance\New-AgentCollaborationWorkspaceView.ps1'
$warnings = New-Object System.Collections.Generic.List[string]
foreach ($path in @($policyPath, $optimizationContractPath, $taskSummaryContractPath, $planningContractPath, $ownerRegistryPath, $capabilityRoutingPolicyPath, $memorySkillPolicyPath, $chunkingRetrievalPolicyPath, $skillInvocationPolicyPath, $intentPolicyPath, $providerQuotaContractPath, $transportRecoveryRuntimePath, $relationSyncController, $relationProvider, $runtimeSourceProvider, $outlineSummaryProvider, $resourceOptimizationProvider, $nativeCdpProbe, $viewRenderer)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Agent collaboration workspace input is missing: $path" }
}
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.model -ne 'agent-collaboration-workspace-policy' -or $policy.status -ne 'active') { throw 'Agent collaboration workspace policy is invalid.' }
$optimizationContract = Get-Content -LiteralPath $optimizationContractPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($optimizationContract.model -ne 'agent-optimization-assessment-contract' -or $optimizationContract.status -ne 'active') { throw 'Optimization assessment contract is invalid.' }
function Get-AgentFileSha256([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant() }
    finally { $stream.Dispose(); $sha.Dispose() }
}
$optimizationContractText = [IO.File]::ReadAllText($optimizationContractPath, [Text.UTF8Encoding]::new($false))
$optimizationContractDigest = Get-AgentFileSha256 $optimizationContractPath
$taskSummaryContract = Get-Content -LiteralPath $taskSummaryContractPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($taskSummaryContract.model -ne 'agent-task-summary' -or $taskSummaryContract.status -ne 'active') { throw 'Task summary contract is invalid.' }
$planningContract = Get-Content -LiteralPath $planningContractPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($planningContract.model -ne 'agent-work-item-planning' -or $planningContract.status -ne 'active') { throw 'Work item planning contract is invalid.' }
$planningContractDigest = Get-AgentFileSha256 $planningContractPath
$ownerRegistry = Get-Content -LiteralPath $ownerRegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($ownerRegistry.model -ne 'global-experience-agent-owner-network' -or -not $ownerRegistry.owners) { throw 'Owner registry is invalid.' }
$capabilityRoutingPolicy = Get-Content -LiteralPath $capabilityRoutingPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($capabilityRoutingPolicy.model -ne 'global-experience-agent-capability-routing-policy' -or $capabilityRoutingPolicy.status -ne 'active') { throw 'Capability routing policy is invalid.' }
$memorySkillPolicy = Get-Content -LiteralPath $memorySkillPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($memorySkillPolicy.model -ne 'agent-memory-as-skill-policy' -or $memorySkillPolicy.status -ne 'active') { throw 'Agent memory skill policy is invalid.' }
$chunkingRetrievalPolicy = Get-Content -LiteralPath $chunkingRetrievalPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($chunkingRetrievalPolicy.model -ne 'agent-chunking-retrieval-policy' -or $chunkingRetrievalPolicy.status -ne 'active') { throw 'Agent chunking retrieval policy is invalid.' }
$skillInvocationPolicy = Get-Content -LiteralPath $skillInvocationPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($skillInvocationPolicy.model -ne 'global-experience-agent-skill-invocation-policy' -or $skillInvocationPolicy.status -ne 'active') { throw 'Agent skill invocation policy is invalid.' }
$intentPolicy = Get-Content -LiteralPath $intentPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($intentPolicy.model -ne 'global-experience-agent-intent-policy' -or $intentPolicy.status -ne 'active') { throw 'Agent intent policy is invalid.' }
$loopPolicy = Get-Content -LiteralPath $loopPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($loopPolicy.model -ne 'global-experience-agent-loop-policy' -or $loopPolicy.status -ne 'active') { throw 'Agent loop policy is invalid.' }
$autonomousCapabilityPolicy = Get-Content -LiteralPath $autonomousCapabilityPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($autonomousCapabilityPolicy.model -ne 'global-experience-agent-autonomous-capability-decision-policy' -or $autonomousCapabilityPolicy.status -ne 'active') { throw 'Autonomous capability decision policy is invalid.' }
$interfacePolicy = Get-Content -LiteralPath $interfacePolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($interfacePolicy.model -ne 'global-experience-agent-interface-policy' -or $interfacePolicy.status -ne 'active') { throw 'Agent interface policy is invalid.' }
$providerQuotaContract = Get-Content -LiteralPath $providerQuotaContractPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($providerQuotaContract.model -ne 'provider-quota-continuity-contract' -or -not $providerQuotaContract.states) { throw 'Provider quota continuity contract is invalid.' }
. (Join-Path $root 'agent\40-runtime\TransportRecovery.ps1')
$transportRecoveryPolicy = Get-AgentTransportRecoveryPolicy -RepositoryRoot $root
$resetManifest = [pscustomobject]@{ schema_version = ''; status = 'unavailable'; historical_authority = 'not-declared'; inherited_phase = $null; inherited_todo = $null; inherited_completion = 0; reset_at = $null }
$resetBoundaryActive = $false
if (Test-Path -LiteralPath $resetManifestPath -PathType Leaf) {
    try {
        $candidateResetManifest = Get-Content -LiteralPath $resetManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($candidateResetManifest.status -in @('ready_for_fresh_study','fresh_plan_active') -and $candidateResetManifest.historical_authority -eq 'reference_only_zero_score') {
            $resetManifest = $candidateResetManifest
            $resetBoundaryActive = $true
        } else { [void]$warnings.Add('workspace reset manifest was ignored because its reset boundary is not active') }
    } catch { [void]$warnings.Add('workspace reset manifest could not be parsed') }
}
$resetStartedAt = if ($resetBoundaryActive -and $resetManifest.reset_at) { [string]$resetManifest.reset_at } else { [DateTimeOffset]::Now.ToString('o') }
$phaseProgressStateAvailable = $false
$phaseProgressState = [pscustomobject]@{ schema_version = 0; status = 'awaiting-fresh-plan'; current_phase = 0; phase_name = 'pre-plan'; started_at = $resetStartedAt; expected_total_minutes = 0; desktop_scope = '1440x900'; mobile_in_scope = $false; phase_plan_path = $null }
if (Test-Path -LiteralPath $phaseProgressStatePath -PathType Leaf) {
    try {
        $candidateProgress = Get-Content -LiteralPath $phaseProgressStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($candidateProgress.schema_version -in @(1,2)) { $phaseProgressState = $candidateProgress; $phaseProgressStateAvailable = $true }
        else { [void]$warnings.Add('phase progress schema was ignored') }
    } catch { [void]$warnings.Add('phase progress state could not be parsed') }
}
$phasePlanAvailable = $false
$phasePlan = [pscustomobject]@{ schema_version = 0; kind = 'no-active-phase-plan'; phase_2 = [pscustomobject]@{}; reporting = [pscustomobject]@{} }
if (Test-Path -LiteralPath $phasePlanPath -PathType Leaf) {
    try {
        $candidatePhasePlan = Get-Content -LiteralPath $phasePlanPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($candidatePhasePlan.schema_version -in @(1,2) -and ($candidatePhasePlan.phase_2 -or $candidatePhasePlan.current_cycle)) { $phasePlan = $candidatePhasePlan; $phasePlanAvailable = $true }
        else { [void]$warnings.Add('phase plan schema was ignored') }
    } catch { [void]$warnings.Add('phase plan could not be parsed') }
}
if ($phaseProgressStateAvailable -xor $phasePlanAvailable) {
    [void]$warnings.Add('phase progress and phase plan are incomplete as a pair; pre-plan gates remain closed')
}

if (-not $StateRoot) { $StateRoot = Join-Path $root '.codex\project\agent-sessions' }

$workspaceSettings = [pscustomobject]@{ schema_version = 1; work_items = [pscustomobject]@{}; updated_at = $null }
if (Test-Path -LiteralPath $workspaceSettingsPath -PathType Leaf) {
    try {
        $candidateSettings = Get-Content -LiteralPath $workspaceSettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($candidateSettings.schema_version -eq 1 -and $candidateSettings.work_items) { $workspaceSettings = $candidateSettings }
        else { [void]$warnings.Add('workspace task settings schema was ignored') }
    } catch { [void]$warnings.Add('workspace task settings could not be parsed') }
}
$taskPlanStore = [pscustomobject]@{ schema_version = 1; work_items = @(); archived_work_items = @(); planned_work_items = @(); decompositions = @() }
if (Test-Path -LiteralPath $taskPlansPath -PathType Leaf) {
    try {
        $candidatePlans = Get-Content -LiteralPath $taskPlansPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$candidatePlans.schema_version -in @(1, 2)) {
            $taskPlanStore = $candidatePlans
            foreach ($collectionName in @('work_items', 'archived_work_items', 'planned_work_items', 'decompositions')) {
                if ($null -eq $taskPlanStore.PSObject.Properties[$collectionName] -or $null -eq $taskPlanStore.$collectionName) {
                    $taskPlanStore | Add-Member -NotePropertyName $collectionName -NotePropertyValue @() -Force
                }
            }
        } else {
            [void]$warnings.Add('task plan store schema was ignored')
        }
    } catch {
        [void]$warnings.Add('task plan store could not be parsed')
    }
}
$decisionRequests = @()
if (Test-Path -LiteralPath $decisionRequestsPath -PathType Leaf) {
    try {
        $decisionStorePayload = [IO.File]::ReadAllText($decisionRequestsPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
        if ([int]$decisionStorePayload.schema_version -eq 1 -and $null -ne $decisionStorePayload.requests) {
            $decisionRequests = @($decisionStorePayload.requests)
        } else {
            [void]$warnings.Add('decision request store schema was ignored')
        }
    } catch {
        [void]$warnings.Add('decision request store was unparsable')
    }
}

function Get-WorkspaceTaskSettings([string]$WorkItemId, [bool]$DefaultHumanReview) {
    $entry = $null
    if ($workspaceSettings.work_items.PSObject.Properties.Name -contains $WorkItemId) { $entry = $workspaceSettings.work_items.$WorkItemId }
    $labels = @()
    if ($entry -and $entry.labels -is [System.Array]) { $labels = @($entry.labels | Where-Object { $_ -is [string] }) }
    return [pscustomobject][ordered]@{
        priority = if ($entry -and $entry.priority -in @('low','medium','high','urgent')) { [string]$entry.priority } else { 'medium' }
        labels = $labels
        due_at = if ($entry -and $entry.due_at -is [string]) { [string]$entry.due_at } else { $null }
        human_review_required = if ($entry -and $entry.human_review_required -is [bool]) { [bool]$entry.human_review_required } else { $DefaultHumanReview }
        updated_at = if ($entry -and $entry.updated_at -is [string]) { [string]$entry.updated_at } else { $null }
    }
}
$stateRootFull = [IO.Path]::GetFullPath($StateRoot).TrimEnd('\')
if (-not (Test-Path -LiteralPath $stateRootFull -PathType Container)) { throw "Agent session root is missing: $stateRootFull" }

function Test-UsableSessionCandidate([string]$CandidateId) {
    if ([string]::IsNullOrWhiteSpace($CandidateId) -or $CandidateId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,180}$') { return $false }
    if ($CandidateId -match '(?i)(^|[-_.])(test|fixture)([-_.]|$)' -or $CandidateId -match '(?i)^minimal-template') { return $false }
    return (Test-Path -LiteralPath (Join-Path (Join-Path $stateRootFull $CandidateId) 'state.json') -PathType Leaf)
}

if (-not $SessionId) {
    $lastRunPath = Join-Path $root '.codex\project\global-experience-agent-last-run.json'
    if (Test-Path -LiteralPath $lastRunPath -PathType Leaf) {
        try {
            $lastRunCandidate = [string](Get-Content -LiteralPath $lastRunPath -Raw -Encoding UTF8 | ConvertFrom-Json).session_id
            if (Test-UsableSessionCandidate $lastRunCandidate) { $SessionId = $lastRunCandidate }
        } catch { }
    }
}
if (-not $SessionId) {
    $canonicalSession = @(Get-ChildItem -LiteralPath $stateRootFull -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^global-experience-\d{8}T\d{6}Z-[A-Za-z0-9]+$' -and (Test-UsableSessionCandidate $_.Name) } |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First 1)
    if ($canonicalSession.Count -eq 1) { $SessionId = [string]$canonicalSession[0].Name }
}
if (-not $SessionId) {
    $fallbackSession = @(Get-ChildItem -LiteralPath $stateRootFull -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'state.json') -PathType Leaf } |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First 1)
    if ($fallbackSession.Count -eq 1) { $SessionId = [string]$fallbackSession[0].Name }
    }
if (-not $SessionId -or $SessionId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,180}$') { throw 'A safe Agent SessionId is required.' }
$sessionPath = [IO.Path]::GetFullPath((Join-Path $stateRootFull $SessionId))
if (-not $sessionPath.StartsWith($stateRootFull + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Agent session path escapes StateRoot.' }

$statePath = Join-Path $sessionPath 'state.json'
$eventsPath = Join-Path $sessionPath 'events.jsonl'
$state = [pscustomobject]@{}
$stateStatus = 'missing'
if (Test-Path -LiteralPath $statePath -PathType Leaf) {
    try { $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json; $stateStatus = 'loaded' }
    catch { $stateStatus = 'malformed'; [void]$warnings.Add('durable state JSON could not be parsed') }
} else { [void]$warnings.Add('durable state file is missing') }

function Get-Optional([object]$Object, [string]$Name, $Default = $null) {
    if ($null -ne $Object -and $Object.PSObject.Properties.Name -contains $Name) { return $Object.$Name }
    return $Default
}

function New-AgentCapabilityRoutingSnapshot {
    $catalog = if ($capabilityRoutingPolicy.catalog) { $capabilityRoutingPolicy.catalog } else { [pscustomobject]@{} }
    $exposure = if ($capabilityRoutingPolicy.exposure) { $capabilityRoutingPolicy.exposure } else { [pscustomobject]@{} }
    $gates = if ($capabilityRoutingPolicy.gates) { $capabilityRoutingPolicy.gates } else { [pscustomobject]@{} }
    $source = if ($capabilityRoutingPolicy.source) { $capabilityRoutingPolicy.source } else { [pscustomobject]@{} }
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-capability-routing-snapshot'
        status = 'ready'
        owner = 'codex-self-evolution'
        policy_status = [string]$capabilityRoutingPolicy.status
        terminal_goal = [string]$capabilityRoutingPolicy.terminal_goal
        catalog = [ordered]@{
            read_mode = [string]$catalog.read_mode
            refresh_mode = [string]$catalog.refresh_mode
            unknown_cache = [string]$catalog.unknown_cache
            known_empty_cache = [string]$catalog.known_empty_cache
            stale_surface = [string]$catalog.stale_surface
            never_block_on_external_capability = [bool]$catalog.never_block_on_external_capability
            fields = @($catalog.catalog_fields | ForEach-Object { [string]$_ })
        }
        exposure = [ordered]@{
            pools = @($exposure.pools | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.id;meaning=[string]$_.meaning;defer_mode=[string]$_.defer_mode} })
            route_sequence = @($exposure.route_sequence | ForEach-Object { [string]$_ })
            meta_operations = @($exposure.meta_operations | ForEach-Object { [string]$_ })
            auto_defer_guard = [ordered]@{enabled=[bool]$exposure.auto_defer_guard.enabled;requires=@($exposure.auto_defer_guard.requires | ForEach-Object {[string]$_});fallback=[string]$exposure.auto_defer_guard.fallback}
        }
        gates = [ordered]@{approval_required_capabilities=[string]$gates.approval_required_capabilities;deferred_route_may_bypass_gate=[bool]$gates.deferred_route_may_bypass_gate;intent_labels_grant_authority=[bool]$gates.intent_labels_grant_authority;arbitrary_code_execution=[string]$gates.arbitrary_code_execution;external_mcp_refresh=[string]$gates.external_mcp_refresh}
        resource_versions = $capabilityRoutingPolicy.resource_versions
        durable_sources = @('config/agent-capability-routing-policy.json','config/agent-owner-connections.json')
        state_contract = 'read-only cache-first routing projection; unknown, known-empty, and stale catalog states remain distinct; no capability is invoked by rendering.'
        failure_boundary = 'missing or malformed policy degrades this snapshot only; it never blocks startup, exposes hidden approval-gated capabilities, bypasses owner gates, or invents a live catalog.'
        proving_validator = 'scripts/Test-AgentCapabilityRoutingPolicy.ps1'
        extension_points = [ordered]@{panel='workspace.capability-routing.panel.v1';renderer='workspace.capability-routing.renderer.v1';navigation='workspace.capability-routing.search-inspect-invoke-navigation.v1';action_adapter='workspace.typed-action-bridge.capability-routing';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='config/agent-capability-routing-policy.json';source_commit=[string]$source.commit;generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted policy fields only'}
        authority_boundary = '只读路由契约投影；检索、检查、调用和任何审批能力仍必须通过 GEA、owner 与独立 gate。'
    }
}

function New-AgentMemorySkillSnapshot {
    $contract = if ($memorySkillPolicy.contract) { $memorySkillPolicy.contract } else { [pscustomobject]@{} }
    $operations = if ($memorySkillPolicy.operations) { $memorySkillPolicy.operations } else { [pscustomobject]@{} }
    $diagnostics = if ($memorySkillPolicy.diagnostics) { $memorySkillPolicy.diagnostics } else { [pscustomobject]@{} }
    $memoryRoot = Join-Path $root '.codex\project\agent-memory'
    $dbPath = Join-Path $memoryRoot 'memory.db'
    $snapshotPath = Join-Path $memoryRoot 'frozen-snapshot.md'
    $dbExists = Test-Path -LiteralPath $dbPath -PathType Leaf
    $snapshotExists = Test-Path -LiteralPath $snapshotPath -PathType Leaf
    $dbBytes = if ($dbExists) { [int64](Get-Item -LiteralPath $dbPath).Length } else { $null }
    $snapshotBytes = if ($snapshotExists) { [int64](Get-Item -LiteralPath $snapshotPath).Length } else { $null }
    $operationRows = @('StoreMemory','SearchMemory','ConsolidateMemory','RenderMemorySnapshot') | ForEach-Object {
        $definition = Get-Optional $operations $_ ([pscustomobject]@{})
        [pscustomobject][ordered]@{ id=$_; action=[string](Get-Optional $definition 'action' 'registered-memory-operation'); owner=[string](Get-Optional $definition 'owner' ''); authority='owner-routed'; read_before_write=($_ -eq 'StoreMemory' -and ([string](Get-Optional $definition 'preference' '') -match 'SearchMemory first')) }
    }
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-memory-as-skill-snapshot'
        status = if ($memorySkillPolicy.status -eq 'active') { 'ready' } else { 'degraded' }
        owner = [string](Get-Optional $contract 'concept_agent' 'experience-memory-agent')
        authority_owner = [string](Get-Optional $contract 'owner' 'global-experience-agent')
        policy_status = [string]$memorySkillPolicy.status
        capability_kind = [string](Get-Optional $contract 'capability_kind' 'registered-functional-unit')
        operations = @($operationRows)
        memory_state = [ordered]@{ root='.codex/project/agent-memory'; database_status=if ($dbExists) {'available'} else {'missing'}; snapshot_status=if ($snapshotExists) {'available'} else {'missing'}; database_bytes=$dbBytes; snapshot_bytes=$snapshotBytes; content_exposed=$false }
        memory_types = @('preference','decision','fix','workflow','context','tool-result','error','candidate','scaffold')
        memory_layers = @('working','episodic','semantic','procedural','frozen','archived')
        diagnostics = @((Get-Optional $diagnostics 'metrics' @()) | ForEach-Object { [string](Get-Optional $_ 'id' '') } | Where-Object { $_ })
        durable_sources = @('config/agent-memory-skill-policy.json','agent/40-runtime/Invoke-AgentMemoryStore.py','.codex/project/agent-memory/memory.db','.codex/project/agent-memory/frozen-snapshot.md')
        state_contract = 'read-only aggregate memory capability projection; operation availability and storage presence are shown without exposing memory content.'
        failure_boundary = 'missing policy or local memory state degrades this projection only; rendering never searches, stores, consolidates, renders, or changes memory structure.'
        proving_validator = 'scripts/Test-AgentMemorySystem.ps1; scripts/Test-AgentMemoryAsSkillPolicy.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [ordered]@{panel='workspace.agent-memory.panel.v1';renderer='workspace.agent-memory.renderer.v1';navigation='workspace.agent-memory.operation-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-memory';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='config/agent-memory-skill-policy.json';backend='agent/40-runtime/Invoke-AgentMemoryStore.py';generated_at=[DateTime]::UtcNow.ToString('o');redaction='aggregate paths, sizes, operations, and policy fields only'}
        authority_boundary = '记忆能力仅通过 Global Experience Agent 注册操作和 owner gate 使用；工作区投影不授予结构变更、凭据或任意写入权限。'
    }
}

function New-AgentChunkingRetrievalSnapshot {
    $inputContract = if ($chunkingRetrievalPolicy.input_contract) { $chunkingRetrievalPolicy.input_contract } else { [pscustomobject]@{} }
    $localExecutable = if ($chunkingRetrievalPolicy.local_executable) { $chunkingRetrievalPolicy.local_executable } else { [pscustomobject]@{} }
    $calibration = if ($chunkingRetrievalPolicy.rerank_calibration_contract) { $chunkingRetrievalPolicy.rerank_calibration_contract } else { [pscustomobject]@{} }
    $evaluation = if ($chunkingRetrievalPolicy.evaluation_contract) { $chunkingRetrievalPolicy.evaluation_contract } else { [pscustomobject]@{} }
    $authority = if ($chunkingRetrievalPolicy.authority_boundary) { $chunkingRetrievalPolicy.authority_boundary } else { [pscustomobject]@{} }
    $runnerPath = Join-Path $root ([string](Get-Optional $localExecutable 'runner' 'skills/codex-information-gathering/scripts/Invoke-AgentChunkingRetrieval.ps1') -replace '/', '\')
    $runnerExists = Test-Path -LiteralPath $runnerPath -PathType Leaf
    $layers = @($chunkingRetrievalPolicy.layer_policy | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.layer;name=[string]$_.name;default=[bool]$_.default;strategies=@($_.strategies | ForEach-Object {[string]$_});local_baseline=[string](Get-Optional $_ 'local_baseline' '');gate=[string](Get-Optional $_ 'gate' '');use_when=[string](Get-Optional $_ 'use_when' '')} })
    $defaultLayer = @($chunkingRetrievalPolicy.layer_policy | Where-Object { [bool]$_.default } | Select-Object -First 1)
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-chunking-retrieval-snapshot'
        status = if ($chunkingRetrievalPolicy.status -eq 'active' -and $runnerExists) { 'ready' } else { 'degraded' }
        owner = [string]$chunkingRetrievalPolicy.owner
        policy_status = [string]$chunkingRetrievalPolicy.status
        capability_kind = 'retrieval-evidence-functional-unit'
        input_contract = [ordered]@{preferred_source=[string](Get-Optional $inputContract 'preferred_source' '');accepted_sources=@($inputContract.accepted_sources | ForEach-Object {[string]$_});required_chunk_fields=@($inputContract.required_chunk_fields | ForEach-Object {[string]$_});optional_chunk_fields=@($inputContract.optional_chunk_fields | ForEach-Object {[string]$_})}
        layers = $layers
        local_baseline = [string](Get-Optional $defaultLayer 'local_baseline' 'recursive chunking plus BM25-lite lexical retrieval')
        runner = [ordered]@{path=[string](Get-Optional $localExecutable 'runner' '');python=[string](Get-Optional $localExecutable 'python' '');test=[string](Get-Optional $localExecutable 'test' '');dependencies=[string](Get-Optional $localExecutable 'dependencies' '');status=if ($runnerExists) {'available'} else {'missing'}}
        calibration = [ordered]@{steps=@($calibration.steps | ForEach-Object {[string]$_});local_rerank=[string](Get-Optional $calibration 'local_rerank' '');default_temperature=[double](Get-Optional $calibration.calibration 'default_temperature' 1.0);default_refusal_threshold=[double](Get-Optional $calibration.calibration 'default_refusal_threshold' 0.35);refusal_rule=[string](Get-Optional $calibration 'refusal_rule' '')}
        metrics = @($evaluation.metrics | ForEach-Object {[string]$_})
        minimum_baseline = [ordered]@{recall_at_3=[double](Get-Optional $evaluation.minimum_for_agent_baseline 'recall_at_3' 1.0);mrr=[double](Get-Optional $evaluation.minimum_for_agent_baseline 'mrr' 0.5);false_accept_rate=[double](Get-Optional $evaluation.minimum_for_agent_baseline 'false_accept_rate' 0.0)}
        authority = [ordered]@{allowed_without_extra_gate=@($authority.allowed_without_extra_gate | ForEach-Object {[string]$_});requires_owner_gate=@($authority.requires_owner_gate | ForEach-Object {[string]$_});privacy_rule=[string](Get-Optional $authority 'privacy_rule' '');source_verification_rule=[string](Get-Optional $authority 'source_verification_rule' '')}
        durable_sources = @('config/agent-chunking-retrieval-policy.json','skills/codex-information-gathering/scripts/Invoke-AgentChunkingRetrieval.ps1','skills/codex-information-gathering/scripts/Invoke-AgentChunkingRetrieval.py','scripts/Test-AgentChunkingRetrieval.ps1')
        state_contract = 'read-only retrieval capability projection; runner and policy metadata are exposed without indexing private task content or treating retrieved chunks as final proof.'
        failure_boundary = 'missing policy or runner degrades this snapshot only; retrieval refusal, reranker, embedding, GraphRAG, RAPTOR, ontology, and external-provider gates remain explicit and no answer is fabricated.'
        proving_validator = 'scripts/Test-AgentChunkingRetrieval.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [ordered]@{panel='workspace.agent-chunking-retrieval.panel.v1';renderer='workspace.agent-chunking-retrieval.renderer.v1';navigation='workspace.agent-chunking-retrieval.query-evidence-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-chunking-retrieval';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='config/agent-chunking-retrieval-policy.json';runner=[string](Get-Optional $localExecutable 'runner' '');generated_at=[DateTime]::UtcNow.ToString('o');redaction='policy, runner, calibration, metrics, and authority metadata only'}
        authority_boundary = '检索只负责缩小证据范围；当前源文件、解析验证和测试仍是最终证明，外部 reranker、embedding、GraphRAG、RAPTOR 与 ontology 路径必须经 owner gate。'
    }
}

function New-AgentSkillInvocationGovernanceSnapshot {
    $source = if ($skillInvocationPolicy.source) { $skillInvocationPolicy.source } else { [pscustomobject]@{} }
    $contract = if ($skillInvocationPolicy.contract) { $skillInvocationPolicy.contract } else { [pscustomobject]@{} }
    $hierarchy = if ($skillInvocationPolicy.information_hierarchy) { $skillInvocationPolicy.information_hierarchy } else { [pscustomobject]@{} }
    $surface = if ($hierarchy.model_visible_surface) { $hierarchy.model_visible_surface } else { [pscustomobject]@{} }
    $dynamic = if ($surface.dynamic_adjustment) { $surface.dynamic_adjustment } else { [pscustomobject]@{} }
    $bounds = if ($dynamic.bounds) { $dynamic.bounds } else { [pscustomobject]@{} }
    $classes = @('model_invoked','user_invoked') | ForEach-Object {
        $entry = Get-Optional $skillInvocationPolicy.invocation_classes $_ ([pscustomobject]@{})
        [pscustomobject][ordered]@{id=$_;local_mapping=[string](Get-Optional $entry 'local_mapping' '');allowed_callers=@($entry.allowed_callers | ForEach-Object {[string]$_});description_rule=[string](Get-Optional $entry 'description_rule' '');context_or_cognitive_load_rule=[string](Get-Optional $entry 'context_load_rule' (Get-Optional $entry 'cognitive_load_rule' ''))}
    }
    $workflow = @($skillInvocationPolicy.workflow_adaptations.PSObject.Properties | ForEach-Object { $entry=$_.Value; [pscustomobject][ordered]@{id=$_.Name;source_pattern=[string](Get-Optional $entry 'source_pattern' '');local_owner=[string](Get-Optional $entry 'local_owner' '');rule=[string](Get-Optional $entry 'rule' '')} })
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-skill-invocation-governance-snapshot'
        status = if ($skillInvocationPolicy.status -eq 'active') {'ready'} else {'degraded'}
        owner = [string](Get-Optional $contract 'owner' 'codex-self-evolution')
        architecture_owner = [string](Get-Optional $contract 'architecture_owner' 'codex-architecture-iteration')
        policy_status = [string]$skillInvocationPolicy.status
        capability_kind = [string](Get-Optional $contract 'capability_kind' 'skill-invocation-governance')
        source = [ordered]@{primary=[string](Get-Optional $source 'primary' '');commit=[string](Get-Optional $source 'commit' '');adaptation=[string](Get-Optional $source 'adaptation' '');installation_decision=[string](Get-Optional $source 'installation_decision' '')}
        invocation_classes = @($classes)
        information_hierarchy = [ordered]@{active_top_level_owner_count=[int](Get-Optional $surface 'active_top_level_owner_count' 0);max_recommended_description_chars=[int](Get-Optional $surface 'max_recommended_description_chars' 240);max_owner_internal_description_chars=[int](Get-Optional $surface 'max_owner_internal_description_chars' 220);max_imported_wrapper_description_chars=[int](Get-Optional $surface 'max_imported_wrapper_description_chars' 140);dynamic_adjustment_enabled=[bool](Get-Optional $dynamic 'enabled' $false);bounds=[ordered]@{recommended_floor=[int](Get-Optional $bounds.recommended 'floor' 120);recommended_ceiling=[int](Get-Optional $bounds.recommended 'ceiling' 400);owner_internal_floor=[int](Get-Optional $bounds.owner_internal 'floor' 160);owner_internal_ceiling=[int](Get-Optional $bounds.owner_internal 'ceiling' 400);imported_wrapper_floor=[int](Get-Optional $bounds.imported_wrapper 'floor' 80);imported_wrapper_ceiling=[int](Get-Optional $bounds.imported_wrapper 'ceiling' 200)}}
        workflow_adaptations = @($workflow)
        rejected_or_deferred = @($skillInvocationPolicy.rejected_or_deferred | ForEach-Object {[pscustomobject][ordered]@{item=[string]$_.item;reason=[string]$_.reason}})
        terminal_goal_contribution = @($contract.terminal_goal_contribution | ForEach-Object {[string]$_})
        durable_sources = @('config/agent-skill-invocation-policy.json','knowledge-vault/30-Knowledge/Agent Skill Invocation Governance.md','scripts/Test-AgentSkillInvocationPolicy.ps1','config/agent-interface-policy.json')
        state_contract = 'read-only invocation-governance projection; caller classes, description economy, owner routing, workflow adaptations, and deferred items are shown without invoking skills or changing authority.'
        failure_boundary = 'missing or malformed policy degrades this snapshot only; projection never auto-invokes human-only workflows, installs upstream skills, expands owner authority, or bypasses interface gates.'
        proving_validator = 'scripts/Test-AgentSkillInvocationPolicy.ps1; scripts/Test-AgentHarnessContract.ps1; scripts/Test-AgentSystemTopology.ps1'
        extension_points = [ordered]@{panel='workspace.agent-skill-invocation.panel.v1';renderer='workspace.agent-skill-invocation.renderer.v1';navigation='workspace.agent-skill-invocation.class-owner-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-skill-invocation';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='config/agent-skill-invocation-policy.json';source_commit=[string](Get-Optional $source 'commit' '');generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted policy, caller, economy, workflow, and gate metadata only'}
        authority_boundary = '技能治理只描述可达性、调用边界和验证要求；实际调用仍必须经过 Global Experience Agent、owner、接口权限与独立 side-effect gate。'
    }
}

function New-AgentIntentRecognitionSnapshot {
    $bands = if ($intentPolicy.confidence_bands) { $intentPolicy.confidence_bands } else { [pscustomobject]@{} }
    $terminology = if ($intentPolicy.terminology) { $intentPolicy.terminology } else { [pscustomobject]@{} }
    $grill = if ($intentPolicy.grill_me) { $intentPolicy.grill_me } else { [pscustomobject]@{} }
    $guidance = if ($intentPolicy.final_response_guidance) { $intentPolicy.final_response_guidance } else { [pscustomobject]@{} }
    $safety = if ($intentPolicy.safety) { $intentPolicy.safety } else { [pscustomobject]@{} }
    $deliberation = if ($intentPolicy.deliberation_rules) { $intentPolicy.deliberation_rules } else { [pscustomobject]@{} }
    $layers = @($intentPolicy.layers | ForEach-Object {[pscustomobject][ordered]@{id=[string]$_.id;name=[string]$_.name;purpose=[string]$_.purpose;status=[string](Get-Optional $_ 'status' 'active');side_effect=[string](Get-Optional $_ 'side_effect' 'none')}})
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-intent-recognition-snapshot'
        status = if ($intentPolicy.status -eq 'active') {'ready'} else {'degraded'}
        owner = [string](Get-Optional $intentPolicy 'owner' 'codex-self-evolution')
        architecture_owner = [string](Get-Optional $intentPolicy 'architecture_owner' 'codex-architecture-iteration')
        policy_status = [string]$intentPolicy.status
        capability_kind = 'intent-routing-functional-unit'
        source = [ordered]@{repository=[string](Get-Optional $intentPolicy.source 'repository' '');path=[string](Get-Optional $intentPolicy.source 'path' '');adaptation=[string](Get-Optional $intentPolicy.source 'adaptation' '');runtime=[string](Get-Optional $intentPolicy 'runtime' '')}
        principles = @($intentPolicy.principles | ForEach-Object {[string]$_})
        layers = @($layers)
        confidence_bands = [ordered]@{direct_execute=[double](Get-Optional $bands 'direct_execute' 0.8);execute_with_review=[double](Get-Optional $bands 'execute_with_review' 0.6);clarify_below=[double](Get-Optional $bands 'clarify_below' 0.6);out_of_domain_below=[double](Get-Optional $bands 'out_of_domain_below' 0.4);reasoning_checkpoint=[double](Get-Optional $bands 'reasoning_checkpoint' 0.55)}
        terminology = [ordered]@{source=[string](Get-Optional $terminology 'source' '');required_fields=@($terminology.required_fields | ForEach-Object {[string]$_});normalization_rule=[string](Get-Optional $terminology 'normalization_rule' '');ambiguity_rule=[string](Get-Optional $terminology 'ambiguity_rule' '')}
        grill_me = [ordered]@{enabled=[bool](Get-Optional $grill 'enabled' $false);name=[string](Get-Optional $grill 'name' 'Intent Clarification Grill-me');max_questions=[int](Get-Optional $grill 'max_questions' 3);trigger=@($grill.trigger.when | ForEach-Object {[string]$_});not_when=@($grill.trigger.not_when | ForEach-Object {[string]$_});question_order=@($grill.question_order | ForEach-Object {[string]$_})}
        final_response_guidance = [ordered]@{enabled=[bool](Get-Optional $guidance 'enabled' $false);name=[string](Get-Optional $guidance 'name' 'Recommended Expression');required_in_every_ordinary_final_response=[bool](Get-Optional $guidance 'required_in_every_ordinary_final_response' $false);display_label=[string](Get-Optional $guidance 'display_label' '');placement=[string](Get-Optional $guidance.render_contract 'placement' '');exact_output_exception=[string](Get-Optional $guidance 'exact_output_exception' '')}
        safety = [ordered]@{llm_adapter_status=[string](Get-Optional $safety 'llm_adapter_status' '');intent_labels_grant_authority=[bool](Get-Optional $safety 'intent_labels_grant_authority' $false);low_confidence_action=[string](Get-Optional $safety 'low_confidence_action' '')}
        deliberation = [ordered]@{source=[string](Get-Optional $deliberation 'source' '');trigger_operations=@($deliberation.trigger_operations | ForEach-Object {[string]$_});checkpoint_checks=@($deliberation.checkpoint_checks | ForEach-Object {[pscustomobject][ordered]@{id=[string]$_.id;question=[string]$_.question;lens=[string]$_.lens}})}
        durable_sources = @('config/agent-intent-policy.json','agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1','docs/SKILL-TERMINOLOGY.md','scripts/Test-AgentIntentRecognition.ps1')
        state_contract = 'read-only intent-routing capability projection; layers, confidence bands, terminology ambiguity, Grill-me, and deliberation checkpoints are shown without classifying input or invoking an operation.'
        failure_boundary = 'missing or malformed policy degrades this snapshot only; low confidence remains clarification or safe StartWork, intent labels never grant authority, and LLM classification stays disabled by default.'
        proving_validator = 'scripts/Test-AgentIntentRecognition.ps1; scripts/Test-AgentHarnessContract.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [ordered]@{panel='workspace.agent-intent-recognition.panel.v1';renderer='workspace.agent-intent-recognition.renderer.v1';navigation='workspace.agent-intent-recognition.layer-confidence-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-intent-recognition';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='config/agent-intent-policy.json';runtime=[string](Get-Optional $intentPolicy 'runtime' '');generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted routing, confidence, terminology, clarification, and safety metadata only'}
        authority_boundary = '意图分类只建议路由和澄清；真实操作仍须通过 Global Experience Agent、接口权限、owner 与独立副作用 gate。'
    }
}

function New-AgentLoopControlSnapshot {
    $control = if ($loopPolicy.control_plane) { $loopPolicy.control_plane } else { [pscustomobject]@{} }; $contract = if ($loopPolicy.loop_contract) { $loopPolicy.loop_contract } else { [pscustomobject]@{} }; $points = if ($loopPolicy.control_points) { $loopPolicy.control_points } else { [pscustomobject]@{} }; $authority = if ($loopPolicy.authority_boundary) { $loopPolicy.authority_boundary } else { [pscustomobject]@{} }; $evaluation = if ($loopPolicy.evaluation_contract) { $loopPolicy.evaluation_contract } else { [pscustomobject]@{} }
    return [pscustomobject][ordered]@{
        schema_version=1; model='agent-loop-control-snapshot'; status=if ($loopPolicy.status -eq 'active') {'ready'} else {'degraded'}; owner=[string](Get-Optional $loopPolicy 'owner' 'codex-self-evolution'); policy_status=[string]$loopPolicy.status; capability_kind='bounded-agent-loop-control-plane'; source=[ordered]@{repository=[string](Get-Optional $loopPolicy.source 'repository' '');path=[string](Get-Optional $loopPolicy.source 'path' '');adaptation=[string](Get-Optional $loopPolicy.source 'adaptation' '')}; purpose=[string](Get-Optional $loopPolicy 'purpose' ''); control_plane=[ordered]@{relationship_to_data_plane=[string](Get-Optional $control 'relationship_to_c01_c05' '');local_runtime=[string](Get-Optional $control 'local_runtime' '');state_projection=[string](Get-Optional $control 'state_projection' '');test=[string](Get-Optional $control 'test' '')}; phases=@($contract.phases | ForEach-Object {[string]$_}); phase_mapping=@($contract.phase_mapping.PSObject.Properties | ForEach-Object {[pscustomobject][ordered]@{phase=$_.Name;events=@($_.Value | ForEach-Object {[string]$_})}}); one_step_rule=[string](Get-Optional $contract 'one_step_rule' ''); owner_rule=[string](Get-Optional $contract 'owner_rule' ''); control_points=[ordered]@{max_iterations_default=[int](Get-Optional $points.max_iterations 'default' 10);max_iterations_hard_rule=[string](Get-Optional $points.max_iterations 'hard_rule' '');overflow_behavior=[string](Get-Optional $points.max_iterations 'overflow_behavior' '');termination_stop_conditions=@($points.termination.stop_conditions | ForEach-Object {[string]$_});termination_failure_behavior=[string](Get-Optional $points.termination 'failure_behavior' '');transport_recovery_rule=[string](Get-Optional $points.transport_recovery 'rule' '');host_watchdog_threshold_seconds=[int](Get-Optional $points.host_watchdog 'threshold_seconds' 180);context_budget_minimum_retained_turns=[int](Get-Optional $points.context_budget 'minimum_retained_turns' 3)}; harness_requirements=[ordered]@{configuration=@($loopPolicy.harness_requirements.configuration | ForEach-Object {[string]$_});tracing=@($loopPolicy.harness_requirements.tracing | ForEach-Object {[string]$_});error_handler=[string](Get-Optional $loopPolicy.harness_requirements 'error_handler' '')}; authority=[ordered]@{allowed_without_extra_gate=@($authority.allowed_without_extra_gate | ForEach-Object {[string]$_});requires_owner_gate=@($authority.requires_owner_gate | ForEach-Object {[string]$_});privacy_rule=[string](Get-Optional $authority 'privacy_rule' '');source_verification_rule=[string](Get-Optional $authority 'source_verification_rule' '')}; evaluation=[ordered]@{required_checks=@($evaluation.required_checks | ForEach-Object {[string]$_});max_iterations=[int](Get-Optional $evaluation.minimum_baseline 'max_iterations' 10);termination_conditions=[int](Get-Optional $evaluation.minimum_baseline 'termination_conditions' 3);owner_gate_preserved=[bool](Get-Optional $evaluation.minimum_baseline 'owner_gate_preserved' $true);raw_private_trace_in_git=[bool](Get-Optional $evaluation.minimum_baseline 'raw_private_trace_in_git' $false)}; durable_sources=@('config/agent-loop-policy.json','agent/40-runtime/Invoke-GlobalExperienceAgent.ps1','agent/40-runtime/Get-AgentHarnessState.ps1','scripts/Test-AgentLoopPolicy.ps1'); state_contract='read-only bounded-loop control projection; phases, ceilings, termination, recovery, context budget, tracing, and owner gates are shown without advancing the loop.'; failure_boundary='missing or malformed policy degrades this snapshot only; projection never starts a background runner, retries non-idempotent work, exposes raw prompts, or bypasses owner gates.'; proving_validator='scripts/Test-AgentLoopPolicy.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'; extension_points=[ordered]@{panel='workspace.agent-loop-control.panel.v1';renderer='workspace.agent-loop-control.renderer.v1';navigation='workspace.agent-loop-control.phase-transition-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-loop-control';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}; provenance=[ordered]@{source='config/agent-loop-policy.json';runtime=[string](Get-Optional $control 'local_runtime' '');generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted loop, recovery, tracing, context, and authority metadata only'}; authority_boundary='Loop projection only describes bounded control behavior; continuation and side effects still require the existing GEA, owner, interface, and recovery gates.'
    }
}

function New-AgentAutonomousCapabilityDecisionSnapshot {
    $contract = if ($autonomousCapabilityPolicy.contract) { $autonomousCapabilityPolicy.contract } else { [pscustomobject]@{} }
    $decisionClasses = @($autonomousCapabilityPolicy.decision_classes | ForEach-Object {
        [pscustomobject][ordered]@{id=[string]$_.id;meaning=[string]$_.meaning;execution=[string]$_.execution}
    })
    $capabilities = @($autonomousCapabilityPolicy.capabilities | ForEach-Object {
        [pscustomobject][ordered]@{
            id=[string]$_.id
            owner=[string]$_.owner
            decision_class=[string]$_.decision_class
            trigger_count=@($_.trigger_phrases).Count
            keyword_count=@($_.keywords).Count
            negative_trigger_count=@($_.negative_phrases).Count
            suppress_on_negative=[bool](Get-Optional $_ 'suppress_on_negative' $false)
            threshold=[double](Get-Optional $_ 'threshold' 0)
            cost_class=[string](Get-Optional $_ 'cost_class' '')
            activation=[string](Get-Optional $_ 'activation' '')
            gate=[string](Get-Optional $_ 'gate' '')
            verification=[string](Get-Optional $_ 'verification' '')
        }
    })
    $conflict = if ($autonomousCapabilityPolicy.conflict_policy) { $autonomousCapabilityPolicy.conflict_policy } else { [pscustomobject]@{} }
    $verification = if ($autonomousCapabilityPolicy.verification) { $autonomousCapabilityPolicy.verification } else { [pscustomobject]@{} }
    return [pscustomobject][ordered]@{
        schema_version=1
        model='agent-autonomous-capability-decision-snapshot'
        status=if ($autonomousCapabilityPolicy.status -eq 'active') {'ready'} else {'degraded'}
        owner=[string](Get-Optional $autonomousCapabilityPolicy 'owner' 'codex-self-evolution')
        policy_status=[string]$autonomousCapabilityPolicy.status
        capability_kind='autonomous-capability-selection'
        purpose=[string](Get-Optional $autonomousCapabilityPolicy 'purpose' '')
        contract=[ordered]@{
            default_mode=[string](Get-Optional $contract 'default_mode' '')
            output=[string](Get-Optional $contract 'output' '')
            selection_is_not_authority=[bool](Get-Optional $contract 'selection_is_not_authority' $true)
            smallest_sufficient_set=[bool](Get-Optional $contract 'smallest_sufficient_set' $true)
            learned_capability_admission=[string](Get-Optional $contract 'learned_capability_admission' '')
            unknown_handling=[string](Get-Optional $contract 'unknown_handling' '')
            explicit_operation_precedence=[string](Get-Optional $contract 'explicit_operation_precedence' '')
        }
        decision_classes=$decisionClasses
        capabilities=$capabilities
        conflict_policy=[ordered]@{
            negative_trigger_wins=[bool](Get-Optional $conflict 'negative_trigger_wins' $true)
            simple_task_floor=[string](Get-Optional $conflict 'simple_task_floor' '')
            high_risk_override=[string](Get-Optional $conflict 'high_risk_override' '')
            multiple_capabilities=[string](Get-Optional $conflict 'multiple_capabilities' '')
        }
        pressure_tests=@($verification.pressure_tests | ForEach-Object {[string]$_})
        required_evidence=@($verification.required_evidence | ForEach-Object {[string]$_})
        invalidation_conditions=@($verification.invalidation_conditions | ForEach-Object {[string]$_})
        durable_sources=@('config/agent-autonomous-capability-decision-policy.json','agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1','config/agent-interface-policy.json','scripts/Test-AgentAutonomousCapabilityDecision.ps1')
        state_contract='read-only capability-selection projection; allowlisted decision classes, trigger safeguards, cost, owner gates, and verification requirements are visible without selecting or executing a capability.'
        failure_boundary='missing or malformed policy degrades this snapshot only; negative triggers win, unknown input stays bounded StartWork or recommendation, and capability selection never grants authority or performs side effects.'
        proving_validator='scripts/Test-AgentAutonomousCapabilityDecision.ps1; scripts/Test-AgentCollaborationWorkspace.ps1; scripts/Test-AgentInterfacePolicy.ps1'
        extension_points=[ordered]@{panel='workspace.agent-autonomous-capability.panel.v1';renderer='workspace.agent-autonomous-capability.renderer.v1';navigation='workspace.agent-autonomous-capability.decision-class-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-autonomous-capability';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance=[ordered]@{source='config/agent-autonomous-capability-decision-policy.json';runtime='agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1';generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted capability ids, trigger counts, cost, gate, and verification metadata only'}
        authority_boundary='Capability selection is planning evidence only; explicit operations, owner gates, interface permissions, credential, structural, publication, destructive, and production gates remain independent.'
    }
}

function New-AgentInterfacePolicySnapshot {
    $authority = if ($interfacePolicy.authority_contract) { $interfacePolicy.authority_contract } else { [pscustomobject]@{} }
    $permissions = @($interfacePolicy.permission_classes | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.id;description=[string]$_.description} })
    $interfaces = @($interfacePolicy.interfaces | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.id;audience=[string]$_.audience;permissions=@($_.permissions | ForEach-Object {[string]$_});structural_mutation=[string]$_.structural_mutation;rule=[string]$_.rule} })
    $operations = @($interfacePolicy.operation_permissions.PSObject.Properties | ForEach-Object { [pscustomobject][ordered]@{operation=$_.Name;permission=[string]$_.Value} })
    $exits = @($interfacePolicy.exits | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.id;audience=@($_.audience | ForEach-Object {[string]$_});status=[string]$_.status} })
    return [pscustomobject][ordered]@{
        schema_version=1; model='agent-interface-policy-snapshot'; status=if ($interfacePolicy.status -eq 'active') {'ready'} else {'degraded'}; owner=[string](Get-Optional $interfacePolicy 'policy_owner' 'codex-architecture-iteration'); runtime_controller=[string](Get-Optional $interfacePolicy 'runtime_controller' 'codex-self-evolution'); policy_status=[string]$interfacePolicy.status; default_decision=[string](Get-Optional $interfacePolicy 'default_decision' 'deny'); capability_kind='typed-interface-authority'; authority_contract=[ordered]@{default_scope=[string](Get-Optional $authority 'default_scope' 'functional');scopes=@($authority.scopes | ForEach-Object {[string]$_});rules=@($authority.rules | ForEach-Object {[string]$_});evidence_rule=[string](Get-Optional $authority 'evidence_rule' '')}; permission_classes=$permissions; interfaces=$interfaces; operation_permissions=$operations; structural_surface_count=@($interfacePolicy.structural_surfaces).Count; exit_contract=[ordered]@{required_fields=@($interfacePolicy.exit_contract.required_fields | ForEach-Object {[string]$_});rule=[string](Get-Optional $interfacePolicy.exit_contract 'rule' '')}; exits=$exits; durable_sources=@('config/agent-interface-policy.json','agent/40-runtime/Invoke-GlobalExperienceAgent.ps1','scripts/Test-AgentInterfacePolicy.ps1'); state_contract='read-only interface-policy projection; scopes, caller permissions, operation permissions, structural boundary, and typed exits are visible without granting authority.'; failure_boundary='missing or malformed policy degrades this snapshot only; projection cannot grant structural mutation, bypass owner gates, or execute an operation.'; proving_validator='scripts/Test-AgentInterfacePolicy.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'; extension_points=[ordered]@{panel='workspace.agent-interface-policy.panel.v1';renderer='workspace.agent-interface-policy.renderer.v1';navigation='workspace.agent-interface-policy.scope-operation-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-interface-policy';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}; provenance=[ordered]@{source='config/agent-interface-policy.json';runtime='agent/40-runtime/Invoke-GlobalExperienceAgent.ps1';generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted interface, scope, permission, gate, and exit metadata only'}; authority_boundary='Interface labels never grant authority; structural changes remain global-control and owner-gated, and all operations retain typed exits.'
    }
}

function New-AgentTransportRecoverySnapshot {
    $detection = if ($transportRecoveryPolicy.detection) { $transportRecoveryPolicy.detection } else { [pscustomobject]@{} }
    $watchdog = if ($detection.host_watchdog) { $detection.host_watchdog } else { [pscustomobject]@{} }
    $recovery = if ($transportRecoveryPolicy.recovery) { $transportRecoveryPolicy.recovery } else { [pscustomobject]@{} }
    $userPrompt = if ($transportRecoveryPolicy.user_prompt) { $transportRecoveryPolicy.user_prompt } else { [pscustomobject]@{} }
    $verification = if ($transportRecoveryPolicy.verification) { $transportRecoveryPolicy.verification } else { [pscustomobject]@{} }
    return [pscustomobject][ordered]@{
        schema_version=1; model='agent-transport-recovery-snapshot'; status=if ($transportRecoveryPolicy.status -eq 'active') {'ready'} else {'degraded'}; owner=[string](Get-Optional $transportRecoveryPolicy 'owner' 'codex-self-evolution'); supporting_owners=@($transportRecoveryPolicy.supporting_owners | ForEach-Object {[string]$_}); policy_status=[string]$transportRecoveryPolicy.status; capability_kind='restart-required-transport-recovery'; purpose=[string](Get-Optional $transportRecoveryPolicy 'purpose' ''); applies_to=@($transportRecoveryPolicy.applies_to | ForEach-Object {[string]$_}); detection=[ordered]@{only_before_completion=[bool](Get-Optional $detection 'only_before_completion' $true);fatal_pattern_count=@($detection.fatal_patterns).Count;completed_markers=@($detection.completed_markers | ForEach-Object {[string]$_});host_watchdog=[ordered]@{enabled=[bool](Get-Optional $watchdog 'enabled' $true);snapshot_source=[string](Get-Optional $watchdog 'snapshot_source' '');stall_threshold_seconds=[int](Get-Optional $watchdog 'stall_threshold_seconds' 180);classification=[string](Get-Optional $watchdog 'classification' 'host-stall-suspected');automatic_action=[string](Get-Optional $watchdog 'automatic_action' 'persist-marker-and-prompt');never_force_kill=[bool](Get-Optional $watchdog 'never_force_kill' $true)}}; recovery=[ordered]@{automatic_retry=[string](Get-Optional $recovery 'automatic_retry' 'disabled_after_classification');state_status=[string](Get-Optional $recovery 'state_status' 'blocked-restart-required');exit_type=[string](Get-Optional $recovery 'exit_type' 'restart-required');preserve_session=[bool](Get-Optional $recovery 'preserve_session' $true);preserve_pending_writes=[bool](Get-Optional $recovery 'preserve_pending_writes' $true);child_propagation=[string](Get-Optional $recovery 'child_propagation' 'parent-visible');resume_boundary=[string](Get-Optional $recovery 'resume_boundary' '')}; user_prompt=[ordered]@{language=[string](Get-Optional $userPrompt 'language' 'zh-CN');required_fields=@($userPrompt.required_fields | ForEach-Object {[string]$_});never_include=@($userPrompt.never_include | ForEach-Object {[string]$_})}; verification=[ordered]@{classifier=[string](Get-Optional $verification 'classifier' '');host_detector=[string](Get-Optional $verification 'host_detector' '');runtime=[string](Get-Optional $verification 'runtime' '');test=[string](Get-Optional $verification 'test' '');host_test=[string](Get-Optional $verification 'host_test' '')}; durable_sources=@('config/agent-transport-recovery-policy.json','agent/40-runtime/Get-AgentTransportRecoverySignal.ps1','agent/40-runtime/Get-AgentHostRecoverySignal.ps1','scripts/Test-AgentTransportRecovery.ps1','scripts/Test-AgentHostTransportRecovery.ps1'); state_contract='read-only transport-recovery projection; detection, restart-required status, preserved state, and Resume boundary are shown without retrying transport or editing session state.'; failure_boundary='missing or malformed recovery evidence degrades this snapshot only; known transport failures remain restart-required, no blind retry occurs, and host processes are never force-killed.'; proving_validator='scripts/Test-AgentTransportRecovery.ps1; scripts/Test-AgentHostTransportRecovery.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'; extension_points=[ordered]@{panel='workspace.agent-transport-recovery.panel.v1';renderer='workspace.agent-transport-recovery.renderer.v1';navigation='workspace.agent-transport-recovery.restart-resume-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-transport-recovery';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}; provenance=[ordered]@{source='config/agent-transport-recovery-policy.json';runtime='agent/40-runtime/Get-AgentTransportRecoverySignal.ps1';generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted detection, recovery, restart, and verification metadata only'}; authority_boundary='Transport recovery only records restart-required state and Resume boundary; it never retries unsafe requests, force-kills hosts, or expands authority.'
    }
}

function New-AgentRelationEvolutionSnapshot {
    $authority = if ($relation.authority) { $relation.authority } else { [pscustomobject]@{} }
    $evolution = if ($relation.evolution) { $relation.evolution } else { [pscustomobject]@{} }
    $sources = if ($relation.sources) { $relation.sources } else { [pscustomobject]@{} }
    return [pscustomobject][ordered]@{
        schema_version=1; model='agent-relation-evolution-snapshot'; status=[string](Get-Optional $relation 'status' 'degraded'); owner='codex-architecture-iteration'; experience_owner='codex-experience-capture'; error_owner='codex-error-feedback'; capability_kind='evidence-adaptive-agent-relationship-graph'; agent_id=[string](Get-Optional $relation 'agent_id' 'global-experience-agent'); agent_kind=[string](Get-Optional $relation 'agent_kind' 'root'); selected_mode=[string](Get-Optional $relation 'selected_mode' 'single-owner'); selected_mode_reason=[string](Get-Optional $relation 'selected_mode_reason' ''); relations=@($relation.relations | ForEach-Object {[pscustomobject][ordered]@{type=[string]$_.type;from=[string]$_.from;to=[string]$_.to;authority=[string]$_.authority}}); shared_information_units=@($relation.shared_information_units | ForEach-Object {[pscustomobject][ordered]@{id=[string]$_.id;access=[string]$_.access;source_count=@($_.sources).Count;consumer_rule=[string]$_.consumer_rule}}); shared_functional_units=@($relation.shared_functional_units | ForEach-Object {[pscustomobject][ordered]@{id=[string]$_.id;invocation=[string]$_.invocation;source_count=@($_.sources).Count;write_rule=[string]$_.write_rule}}); collaboration_mode_count=@($relation.collaboration_modes).Count; evolution=[ordered]@{mode=[string](Get-Optional $evolution 'mode' 'evidence-adaptive-at-runtime');automatic_changes_allowed=@($evolution.automatic_changes_allowed | ForEach-Object {[string]$_});automatic_changes_forbidden=@($evolution.automatic_changes_forbidden | ForEach-Object {[string]$_});canonical_change_gate=[string](Get-Optional $evolution 'canonical_change_gate' '')}; authority=[ordered]@{inherited_not_expanded=[bool](Get-Optional $authority 'inherited_not_expanded' $true);mode_is_not_authority=[bool](Get-Optional $authority 'mode_is_not_authority' $true);owner_gates_preserved=[bool](Get-Optional $authority 'owner_gates_preserved' $true);write_surface_expansion=[bool](Get-Optional $authority 'write_surface_expansion' $false)}; sources=[ordered]@{policy=[string](Get-Optional $sources 'policy' 'config/agent-relation-evolution-policy.json');registry=[string](Get-Optional $sources 'registry' 'config/global-experience-agent-registry.json');owner_network=[string](Get-Optional $sources 'owner_network' 'config/agent-owner-connections.json');error_feedback_index=[string](Get-Optional $sources 'error_feedback_index' '.codex/project/error-feedback-index.json')}; durable_sources=@('config/agent-relation-evolution-policy.json','agent/40-runtime/Get-AgentRelationSnapshot.ps1','agent/80-maintenance/Sync-AgentRelationEvolution.ps1','config/agent-owner-connections.json'); state_contract='read-only relation-evolution projection; derived relations, shared units, collaboration-mode eligibility, and authority safeguards are shown without changing identity, affiliation, ownership, or write surfaces.'; failure_boundary='missing or stale relation evidence degrades this snapshot only; canonical relation changes remain global-control and owner-gated, and derived snapshots never expand authority.'; proving_validator='scripts/Test-AgentRelationEvolution.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'; extension_points=[ordered]@{panel='workspace.agent-relation-evolution.panel.v1';renderer='workspace.agent-relation-evolution.renderer.v1';navigation='workspace.agent-relation-evolution.relation-mode-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-relation-evolution';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}; provenance=[ordered]@{source='agent/40-runtime/Get-AgentRelationSnapshot.ps1';runtime='agent/80-maintenance/Sync-AgentRelationEvolution.ps1';generated_at=[DateTime]::UtcNow.ToString('o');redaction='redacted relations, shared-unit references, mode eligibility, authority, and source paths only'}; authority_boundary='Derived relation evolution may refresh redacted subscriptions and mode eligibility; identity, affiliation, owner, authority, provider, credential, template, and structural changes remain gated.'
    }
}

function Get-AgentPhase2ValidationProjection {
    $fallback = [pscustomobject][ordered]@{
        status = 'unavailable'
        completed = 0
        total = 3
        remaining = 3
        percent = 0
        gate = 'evidence-unavailable'
        gate_reason = '阶段 2 的静态验证证据不可用；不得据此宣称完成。'
        evidence_path = $null
        implementation = [pscustomobject][ordered]@{completed=0;total=0;remaining=0;percent=0;remaining_items=@()}
        acceptance = [pscustomobject][ordered]@{completed=0;total=0;remaining=0;percent=0;remaining_items=@()}
        plan_path = $null
    }
    if (-not (Test-Path -LiteralPath $phasePlanPath -PathType Leaf)) { return $fallback }
    try { $plan = Get-Content -LiteralPath $phasePlanPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $fallback }
    $items = @($plan.phase_2.acceptance_items)
    if ($items.Count -eq 0) { return $fallback }
    $implementedItems = @($items | Where-Object { [string]$_.implementation_status -in @('implemented','completed') })
    $pendingImplementation = @($items | Where-Object { [string]$_.implementation_status -notin @('implemented','completed') } | ForEach-Object { [string]$_.id })
    $passedAcceptance = @($items | Where-Object { [string]$_.proof_status -in @('passed','completed') })
    $pendingAcceptance = @($items | Where-Object { [string]$_.proof_status -notin @('passed','completed') } | ForEach-Object { [string]$_.id })
    $candidate = Get-ChildItem -LiteralPath $phaseValidationEvidenceRoot -Filter '*phase2-desktop-interaction-validation-*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    $evidencePath = if ($candidate) { $candidate.FullName.Substring($root.Length + 1).Replace('\','/') } else { $null }
    $implementationTotal = $items.Count
    $acceptanceTotal = $items.Count
    $implementationPercent = [math]::Round(($implementedItems.Count / $implementationTotal) * 100, 1)
    $acceptancePercent = [math]::Round(($passedAcceptance.Count / $acceptanceTotal) * 100, 1)
    $ready = ($pendingImplementation.Count -eq 0 -and $pendingAcceptance.Count -eq 0)
    $gate = if ($ready) { 'phase2-validation-complete' } elseif ($pendingAcceptance.Count -gt 0) { 'phase2-plan-acceptance' } else { 'phase2-implementation-gaps' }
    $reason = if ($ready) { '阶段 2 计划中的设计、实现和验收项均已通过，仍需独立阶段收尾门禁。' } else { "阶段 2 仍有计划项未完成：实现缺口 $($pendingImplementation.Count)/$implementationTotal；验收缺口 $($pendingAcceptance.Count)/$acceptanceTotal。计数来自阶段计划，不再用组件/构建/浏览器三项冒充阶段进度。" }
    return [pscustomobject][ordered]@{
        status = if ($ready) { 'ready' } else { 'blocked' }
        completed = $passedAcceptance.Count
        total = $acceptanceTotal
        remaining = $pendingAcceptance.Count
        percent = $acceptancePercent
        gate = $gate
        gate_reason = $reason
        evidence_path = $evidencePath
        implementation = [pscustomobject][ordered]@{completed=$implementedItems.Count;total=$implementationTotal;remaining=$pendingImplementation.Count;percent=$implementationPercent;remaining_items=$pendingImplementation}
        acceptance = [pscustomobject][ordered]@{completed=$passedAcceptance.Count;total=$acceptanceTotal;remaining=$pendingAcceptance.Count;percent=$acceptancePercent;remaining_items=$pendingAcceptance}
        plan_path = $phasePlanPath.Substring($root.Length + 1).Replace('\','/')
    }
}

function New-AgentPhaseProgressSnapshot {
    if (-not $phaseProgressStateAvailable -or -not $phasePlanAvailable) {
        $prePlanReason = if ($resetBoundaryActive) {
            'The clean-reset boundary is active. Fresh source study and a new optimization plan must complete before any phase is activated.'
        } else {
            'No authoritative phase plan and progress state are available. Later phases remain gated until a new plan is validated.'
        }
        $prePlanProgress = [pscustomobject][ordered]@{completed=0;total=1;remaining=1;percent=0;remaining_items=@('fresh-optimization-plan')}
        return [pscustomobject][ordered]@{
            schema_version = 1
            model = 'agent-phase-progress-snapshot'
            status = 'awaiting-fresh-plan'
            owner = 'codex-self-evolution'
            phase = 0
            phase_name = 'pre-plan'
            desktop_scope = '1440x900'
            mobile_in_scope = $false
            projection_coverage = [ordered]@{completed=0;total=0;percent=0}
            independent_closure = [ordered]@{accepted=0;total=1;percent=0;pending=@('fresh-optimization-plan')}
            remaining_gaps = [ordered]@{count=1;total=1;percent=100;items=@('fresh-optimization-plan')}
            phase1_elapsed_minutes = 0
            elapsed_minutes = 0
            expected_total_minutes = 0
            estimated_remaining_minutes = $null
            estimate_status = 'not-estimated-before-plan'
            owner_gate_wait_minutes = 0
            estimate_basis = 'no estimate is authoritative before the fresh optimization plan exists'
            estimate_confidence = 'unavailable-before-plan'
            pending_capabilities = @('fresh-optimization-plan')
            phase2_allowed = $false
            phase3_allowed = $false
            current_phase = [ordered]@{
                number = 0
                name = 'pre-plan'
                status = 'awaiting-plan'
                implementation = $prePlanProgress
                acceptance = $prePlanProgress
                proof = [ordered]@{completed=0;total=1;remaining=1;percent=0}
                gate = 'fresh-study-and-plan'
                gate_reason = $prePlanReason
                evidence_path = if ($resetBoundaryActive) { '.codex/project/agent-collaboration-workspace/reset-manifest.json' } else { $null }
                plan_path = $null
                phase3_status = 'gated'
            }
            phase_plan = [ordered]@{
                path = $null
                schema_version = 0
                status = 'absent-awaiting-fresh-plan'
                reporting_rule = 'historical completion is reference-only and never scores a new cycle'
                transition_rule = 'fresh study + new plan + accepted savepoint + owner gate'
                rollback_rule = 'rollback may recover the clean-reset archive explicitly, but archived phase records never become active authority automatically'
            }
            reset_boundary = [ordered]@{
                active = $resetBoundaryActive
                status = [string]$resetManifest.status
                historical_authority = [string]$resetManifest.historical_authority
                inherited_phase = $resetManifest.inherited_phase
                inherited_todo = $resetManifest.inherited_todo
                inherited_completion = [int]$resetManifest.inherited_completion
                manifest_path = if ($resetBoundaryActive) { '.codex/project/agent-collaboration-workspace/reset-manifest.json' } else { $null }
            }
            durable_sources = @('.codex/project/agent-collaboration-workspace/reset-manifest.json','optional:.codex/project/agent-collaboration-workspace/phase-progress-state.json','optional:.codex/project/agent-collaboration-workspace/phase-plan.json','workspace capability snapshots','agent/80-maintenance/Sync-AgentRelationEvolution.ps1')
            state_contract = 'read-only reset-aware progress projection; an absent post-reset phase plan is a valid pre-plan state, never a reason to restore historical authority.'
            failure_boundary = 'missing or invalid reset authority degrades the projection; missing cycle files keep all phases gated and never inherit a historical phase, todo, count, score, or Native blocker.'
            proving_validator = 'scripts/Test-AgentCollaborationWorkspace.ps1; clean-reset live projector reproduction'
            extension_points = [ordered]@{panel='workspace.agent-phase-progress.panel.v1';renderer='workspace.agent-phase-progress.renderer.v1';navigation='workspace.agent-phase-progress.phase-gate-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-phase-progress';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
            provenance = [ordered]@{source='derived from the current reset boundary and absence of post-reset phase artifacts';generated_at=[DateTime]::UtcNow.ToString('o');redaction='reset status, zero-inheritance fields, gate reason, and source paths only'}
            authority_boundary = 'Pre-plan projection is reporting only; a new phase requires a validated fresh plan, accepted savepoint, and existing owner gates.'
        }
    }
    $projectionRows = @(
        [pscustomobject]@{id='work-item-outline-summary';ready=(@($workItems | Where-Object { $_.outline_summary }).Count -gt 0)}
        [pscustomobject]@{id='resource-optimization';ready=($resourceOptimization.status -eq 'ready')}
        [pscustomobject]@{id='task-recovery';ready=($taskRecovery.status -eq 'ready')}
        [pscustomobject]@{id='source-output-evidence-trace';ready=($evidenceTrace.status -in @('ready','partial'))}
        [pscustomobject]@{id='capability-routing';ready=($capabilityRouting.status -eq 'ready')}
        [pscustomobject]@{id='memory-as-skill';ready=($memorySkill.status -eq 'ready')}
        [pscustomobject]@{id='chunking-retrieval';ready=($chunkingRetrieval.status -eq 'ready')}
        [pscustomobject]@{id='skill-invocation-governance';ready=($skillInvocationGovernance.status -eq 'ready')}
        [pscustomobject]@{id='intent-recognition';ready=($intentRecognition.status -eq 'ready')}
        [pscustomobject]@{id='loop-control';ready=($loopControl.status -eq 'ready')}
        [pscustomobject]@{id='autonomous-capability-decision';ready=($autonomousCapabilityDecision.status -eq 'ready')}
        [pscustomobject]@{id='interface-policy';ready=($interfacePolicySnapshot.status -eq 'ready')}
        [pscustomobject]@{id='transport-recovery';ready=($transportRecoverySnapshot.status -eq 'ready')}
        [pscustomobject]@{id='relation-evolution';ready=($relationEvolutionSnapshot.status -in @('adaptive','active'))}
    )
    $projectionTotal = $projectionRows.Count
    $projectionCompleted = @($projectionRows | Where-Object ready).Count
    $relationClosed = [string](Get-Optional $relationSyncProbe 'status' 'unavailable') -eq 'synchronized'
    $independentTotal = $projectionTotal
    $independentCompleted = if ($relationClosed) { $projectionTotal } else { $projectionTotal - 1 }
    $pending = if ($relationClosed) { @() } else { @('relation-evolution') }
    $phase1StartedAt = [DateTimeOffset]::Parse([string](Get-Optional $phaseProgressState 'started_at' ([DateTimeOffset]::Now.ToString('o'))))
    $phase1Elapsed = [math]::Max(0, [int][math]::Floor(([DateTimeOffset]::Now - $phase1StartedAt).TotalMinutes))
    $expectedTotal = [int](Get-Optional $phaseProgressState 'expected_total_minutes' 210)
    $currentPhaseNumber = [int](Get-Optional $phaseProgressState 'current_phase' 1)
    $currentPhaseStartedAt = [DateTimeOffset]::Parse([string](Get-Optional $phaseProgressState 'current_phase_started_at' $phase1StartedAt.ToString('o')))
    $elapsed = [math]::Max(0, [int][math]::Floor(([DateTimeOffset]::Now - $currentPhaseStartedAt).TotalMinutes))
    $expectedTotal = [int](Get-Optional $phaseProgressState 'current_phase_expected_total_minutes' $expectedTotal)
    # Once the provisional time budget has elapsed while an owner-gated gap
    # remains, zero would be factually misleading. Null means "not estimable
    # until the owner gate settles"; it is not a completion signal.
    $estimateStatus = if ($expectedTotal -le 0) { 'evidence-bounded-no-time-target' } elseif ($pending.Count -gt 0 -and $elapsed -ge $expectedTotal) { 'owner-gate-wait' } else { 'active-estimate' }
    $ownerGateWait = if ($estimateStatus -eq 'owner-gate-wait') { $elapsed - $expectedTotal } else { 0 }
    $remaining = if ($estimateStatus -in @('owner-gate-wait','evidence-bounded-no-time-target')) { $null } else { [math]::Max(0, $expectedTotal - $elapsed) }
    $phase2 = Get-AgentPhase2ValidationProjection
    $currentCycle = Get-Optional $phaseProgressState 'current_cycle' ([pscustomobject]@{})
    $currentPhaseState = Get-Optional $currentCycle 'current_phase_state' ([pscustomobject]@{})
    $currentRows = @((Get-Optional $currentPhaseState 'rows' @()))
    if ($currentRows.Count -gt 0) {
        $implementedRows = @($currentRows | Where-Object { [string](Get-Optional $_ 'implementation_status' 'open') -in @('implemented','completed','passed','accepted') })
        $acceptedRows = @($currentRows | Where-Object { [string](Get-Optional $_ 'acceptance_status' 'pending') -in @('passed','completed','accepted') })
        $pendingImplementationRows = @($currentRows | Where-Object { [string](Get-Optional $_ 'implementation_status' 'open') -notin @('implemented','completed','passed','accepted') } | ForEach-Object { [string](Get-Optional $_ 'id' 'unknown') })
        $pendingAcceptanceRows = @($currentRows | Where-Object { [string](Get-Optional $_ 'acceptance_status' 'pending') -notin @('passed','completed','accepted') } | ForEach-Object { [string](Get-Optional $_ 'id' 'unknown') })
        $projectionTotal = $currentRows.Count
        $projectionCompleted = $implementedRows.Count
        $independentTotal = $currentRows.Count
        $independentCompleted = $acceptedRows.Count
        $pending = $pendingAcceptanceRows
        $implementationPercent = [math]::Round(($implementedRows.Count / $currentRows.Count) * 100, 1)
        $acceptancePercent = [math]::Round(($acceptedRows.Count / $currentRows.Count) * 100, 1)
        $currentImplementation = [pscustomobject][ordered]@{completed=$implementedRows.Count;total=$currentRows.Count;remaining=$pendingImplementationRows.Count;percent=$implementationPercent;remaining_items=$pendingImplementationRows}
        $currentAcceptance = [pscustomobject][ordered]@{completed=$acceptedRows.Count;total=$currentRows.Count;remaining=$pendingAcceptanceRows.Count;percent=$acceptancePercent;remaining_items=$pendingAcceptanceRows}
        $currentReady = ($pendingImplementationRows.Count -eq 0 -and $pendingAcceptanceRows.Count -eq 0)
        $currentStatus = if ($currentReady) { 'ready' } else { 'blocked' }
        $currentGate = [string](Get-Optional $currentPhaseState 'gate' 'current-cycle-phase-gate')
        $currentGateReason = [string](Get-Optional $currentPhaseState 'gate_reason' 'Current-cycle evidence remains open.')
        $currentEvidencePath = [string](Get-Optional $phaseProgressState 'phase_plan_path' '.codex/project/agent-collaboration-workspace/phase-plan.json')
    } else {
        $currentImplementation = $phase2.implementation
        $currentAcceptance = $phase2.acceptance
        $currentReady = ($phase2.status -eq 'ready')
        $currentStatus = $phase2.status
        $currentGate = $phase2.gate
        $currentGateReason = $phase2.gate_reason
        $currentEvidencePath = $phase2.evidence_path
    }
    $defaultPhaseName = switch ($currentPhaseNumber) { 1 {'capability-completion'} 2 {'unified-desktop-ui-interaction-redesign'} 3 {'fusion-sync-and-consistency'} default {'unknown'} }
    $currentPhaseName = [string](Get-Optional $currentPhaseState 'name' (Get-Optional $phaseProgressState 'phase_name' $defaultPhaseName))
    # A later phase may be reported as allowed only after the active phase has
    # closed. During phase 2, keep both later-phase gates closed until every
    # current implementation and acceptance row is complete.
    $phase2Allowed = if ($currentPhaseNumber -gt 2) { $true } elseif ($currentPhaseNumber -eq 2) { $currentReady } else { $currentReady }
    $phase3Allowed = if ($currentPhaseNumber -gt 2) { $true } elseif ($currentPhaseNumber -eq 2) { $currentReady } else { $false }
    return [pscustomobject][ordered]@{
        schema_version=1; model='agent-phase-progress-snapshot'; status=if ($currentReady) {'ready'} else {'attention'}; owner='codex-self-evolution'; phase=$currentPhaseNumber; phase_name=$currentPhaseName; desktop_scope='1440x900'; mobile_in_scope=$false; projection_coverage=[ordered]@{completed=$projectionCompleted;total=$projectionTotal;percent=[math]::Round(($projectionCompleted/$projectionTotal)*100,1)}; independent_closure=[ordered]@{accepted=$independentCompleted;total=$independentTotal;percent=[math]::Round(($independentCompleted/$independentTotal)*100,1);pending=$pending}; remaining_gaps=[ordered]@{count=$pending.Count;total=$independentTotal;percent=[math]::Round(($pending.Count/$independentTotal)*100,1);items=$pending}; phase1_elapsed_minutes=$phase1Elapsed; elapsed_minutes=$elapsed; expected_total_minutes=$expectedTotal; estimated_remaining_minutes=$remaining; estimate_status=$estimateStatus; owner_gate_wait_minutes=$ownerGateWait; estimate_basis=[string](Get-Optional $phaseProgressState 'current_phase_estimate_basis' 'current phase start timestamp plus bounded plan estimate'); estimate_confidence=if($pending.Count -gt 0){'provisional-current-cycle'}else{'verified'}; pending_capabilities=$pending; phase2_allowed=$phase2Allowed; phase3_allowed=$phase3Allowed; current_phase=[ordered]@{number=$currentPhaseNumber;name=$currentPhaseName;status=$currentStatus;implementation=$currentImplementation;acceptance=$currentAcceptance;proof=[ordered]@{completed=$currentAcceptance.completed;total=$currentAcceptance.total;remaining=$currentAcceptance.remaining;percent=$currentAcceptance.percent};gate=$currentGate;gate_reason=$currentGateReason;evidence_path=$currentEvidencePath;plan_path=[string](Get-Optional $phaseProgressState 'phase_plan_path' '.codex/project/agent-collaboration-workspace/phase-plan.json');phase3_status=if ($phase3Allowed) {'allowed-by-current-cycle-gate'} else {'gated'} }; phase_plan=[ordered]@{path='.codex/project/agent-collaboration-workspace/phase-plan.json';schema_version=2;reporting_rule='implementation and acceptance progress are reported separately; historical completion is reference-only and never scores a new cycle';transition_rule='current phase plan complete + acceptance passed + accepted savepoint + owner gate';rollback_rule='residual earlier-phase defects pause the later phase and require typed rollback, repair, revalidation, accepted savepoint, then resume'}; durable_sources=@('.codex/project/agent-collaboration-workspace/phase-progress-state.json','.codex/project/agent-collaboration-workspace/phase-plan.json','.codex/project/agent-collaboration-workspace/evidence/*phase2-desktop-interaction-validation-*.json','workspace capability snapshots','agent/80-maintenance/Sync-AgentRelationEvolution.ps1'); state_contract='read-only cycle-aware progress projection; prior-cycle evidence is reference-only and current implementation/acceptance scores come only from current-cycle rows.'; failure_boundary='missing cycle identity, current rows, plan, timing, sync, or current-phase evidence yields an explicit unavailable/blocked state and keeps later phases gated; counters never grant authority or mutate structure.'; proving_validator='scripts/Test-AgentCollaborationWorkspace.ps1; scripts/Test-LoopXPostPhaseOptimizationWorkflow.ps1; current-cycle row validators'; extension_points=[ordered]@{panel='workspace.agent-phase-progress.panel.v1';renderer='workspace.agent-phase-progress.renderer.v1';navigation='workspace.agent-phase-progress.phase-gate-navigation.v1';action_adapter='workspace.typed-action-bridge.agent-phase-progress';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}; provenance=[ordered]@{source='derived from current-cycle phase rows, real workspace snapshots, phase plan, and relation sync probe';generated_at=[DateTime]::UtcNow.ToString('o');redaction='cycle identity, current counts, remaining-gap percentages, timing estimate, gate reason, and evidence paths only'}; authority_boundary='Progress is reporting only; phase transitions still require independent validation and owner gates.'
    }
}

function New-AgentOptimizationRecoverySnapshot {
    if ($resetBoundaryActive -and (-not $phaseProgressStateAvailable -or -not $phasePlanAvailable)) {
        return [pscustomobject][ordered]@{
            schema_version = 1
            model = 'agent-optimization-recovery-snapshot'
            status = 'unavailable'
            owner = 'codex-self-evolution'
            cycle_filter = [ordered]@{current_cycle_id='';selected_current_cycle=$false;current_cycle_candidate_count=0;ignored_noncurrent_candidate_count=0;malformed_candidate_count=0}
            state_contract = 'read-only recovery projection from current-cycle typed blocker evidence; archived blockers never become active after a clean reset.'
            failure_boundary = 'the clean-reset pre-plan state suppresses historical phase and Native blocker evidence; only a blocker created by the new active plan may become current.'
            extension_points = [ordered]@{panel='workspace.agent-optimization-recovery.panel.v1';renderer='workspace.agent-optimization-recovery.renderer.v1';action_adapter='workspace.typed-action-bridge.agent-optimization-recovery';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
            provenance = [ordered]@{source='current clean-reset manifest';generated_at=[DateTime]::UtcNow.ToString('o')}
            authority_boundary = 'Recovery metadata is read-only; a new blocker requires current-plan evidence and retains the existing Resume/Continue and owner gates.'
        }
    }
    $currentCycle = Get-Optional $phaseProgressState 'current_cycle' ([pscustomobject]@{})
    $currentCycleId = [string](Get-Optional $currentCycle 'cycle_id' '')
    $candidate = $null
    $record = $null
    $currentCycleCandidateCount = 0
    $ignoredNoncurrentCandidateCount = 0
    $malformedCandidateCount = 0
    foreach ($possible in @(Get-ChildItem -LiteralPath $phaseValidationEvidenceRoot -Filter '*phase2-evidence-preflight-native-cdp-blocker-*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending)) {
        try {
            $possibleRecord = [IO.File]::ReadAllText($possible.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json
        } catch {
            $malformedCandidateCount++
            continue
        }
        if (-not [string]::IsNullOrWhiteSpace($currentCycleId) -and [string](Get-Optional $possibleRecord 'cycle_id' '') -eq $currentCycleId) {
            $currentCycleCandidateCount++
            if (-not $candidate) {
                $candidate = $possible
                $record = $possibleRecord
            }
        } else {
            $ignoredNoncurrentCandidateCount++
        }
    }
    $cycleFilter = [ordered]@{
        current_cycle_id = $currentCycleId
        selected_current_cycle = [bool]$candidate
        current_cycle_candidate_count = $currentCycleCandidateCount
        ignored_noncurrent_candidate_count = $ignoredNoncurrentCandidateCount
        malformed_candidate_count = $malformedCandidateCount
    }
    if (-not $candidate) {
        return [pscustomobject][ordered]@{
            schema_version = 1
            model = 'agent-optimization-recovery-snapshot'
            status = 'unavailable'
            owner = 'codex-self-evolution'
            cycle_filter = $cycleFilter
            state_contract = 'read-only recovery projection from the current typed blocker evidence; it never grants execution authority.'
            failure_boundary = 'missing, malformed, or non-current-cycle blocker evidence is explicit unavailable state and never becomes a completed optimization result.'
            extension_points = [ordered]@{panel='workspace.agent-optimization-recovery.panel.v1';renderer='workspace.agent-optimization-recovery.renderer.v1';action_adapter='workspace.typed-action-bridge.agent-optimization-recovery';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
            provenance = [ordered]@{source='current phase2 native-cdp blocker evidence';generated_at=[DateTime]::UtcNow.ToString('o')}
        }
    }
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-optimization-recovery-snapshot'
        status = [string](Get-Optional $record 'status' 'unavailable')
        owner = 'codex-self-evolution'
        cycle_filter = $cycleFilter
        goal_id = [string](Get-Optional $record 'goal_id' '')
        agent_id = [string](Get-Optional $record 'agent_id' '')
        todo_id = [string](Get-Optional $record 'todo_id' '')
        blocker_type = [string](Get-Optional $record 'blocker_type' '')
        viewport = [string](Get-Optional (Get-Optional $record 'scope' ([pscustomobject]@{})) 'viewport' '')
        evidence_path = '.codex/project/agent-collaboration-workspace/evidence/' + $candidate.Name
        resume_when = [string](Get-Optional (Get-Optional $record 'recovery' ([pscustomobject]@{})) 'resume_when' '')
        slot_spend = [string](Get-Optional (Get-Optional $record 'recovery' ([pscustomobject]@{})) 'slot_spend' 'none')
        state_contract = 'read-only recovery projection from the current typed blocker evidence; it never grants execution authority.'
        failure_boundary = 'a blocker remains a blocker until its resume condition is satisfied; no static or demo evidence is promoted to Native evidence.'
        extension_points = [ordered]@{panel='workspace.agent-optimization-recovery.panel.v1';renderer='workspace.agent-optimization-recovery.renderer.v1';action_adapter='workspace.typed-action-bridge.agent-optimization-recovery';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='current phase2 native-cdp blocker evidence';generated_at=[DateTime]::UtcNow.ToString('o')}
        authority_boundary = 'Recovery metadata is read-only; Resume/Continue, Native target use, and slot spending retain their existing gates.'
    }
}

function New-AgentProviderQuotaSnapshot {
    $record = [pscustomobject]@{}
    $sourceStatus = 'missing'
    if (Test-Path -LiteralPath $providerQuotaStatePath -PathType Leaf) {
        try {
            $record = [IO.File]::ReadAllText($providerQuotaStatePath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
            $sourceStatus = 'loaded'
        } catch {
            [void]$warnings.Add('provider quota state could not be parsed')
            $sourceStatus = 'malformed'
        }
    }

    $providerState = [string](Get-Optional $record 'provider_quota_state' 'unknown')
    if ($providerState -notin @($providerQuotaContract.states | ForEach-Object { [string]$_ })) {
        $providerState = 'unknown'
        $sourceStatus = 'invalid-state'
    }
    $blocked = $providerState -in @('exhausted','temporarily_unavailable')
    $blocker = Get-Optional $record 'blocker' $null
    $reentry = Get-Optional $record 'reentry_condition' $null
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-provider-quota-snapshot'
        status = if ($blocked) { 'blocked' } elseif ($providerState -eq 'available') { 'ready' } else { 'unavailable' }
        owner = 'codex-runtime-environments'
        provider_state = $providerState
        observed = [bool](Get-Optional $record 'observed' $false)
        source = [string](Get-Optional $record 'source' $sourceStatus)
        blocker = if ($blocker) { [ordered]@{type=[string](Get-Optional $blocker 'type' '');reason=[string](Get-Optional $blocker 'reason' '')} } else { $null }
        attempt_action = [string](Get-Optional $record 'attempt_action' 'wait_for_explicit_provider_signal')
        automation_status = [string](Get-Optional $record 'automation_status_after_decision' 'ACTIVE')
        allow_immediate_retry = [bool](Get-Optional $record 'allow_immediate_retry' $false)
        poll_allowed = [bool](Get-Optional $record 'poll_allowed' $false)
        loopx_slots_are_separate = $true
        loopx_slot_spend_allowed = [bool](Get-Optional $record 'loopx_slot_spend_allowed' $false)
        reentry_condition = if ($reentry) { [ordered]@{mode=[string](Get-Optional $reentry 'mode' 'event');event=[string](Get-Optional $reentry 'event' '');explicit_signal_required=[bool](Get-Optional $reentry 'explicit_signal_required' $true);poll_allowed=[bool](Get-Optional $reentry 'poll_allowed' $false);same_state_action=[string](Get-Optional $reentry 'same_state_action' 'hold_current_attempt_without_polling')} } else { $null }
        state_contract = 'read-only provider quota projection; official usage limits and LoopX slots remain independent authority and accounting surfaces.'
        failure_boundary = 'missing, malformed, or unknown provider state is unavailable; the projection never polls, retries, spends a LoopX slot, changes provider routing, or exposes credentials.'
        proving_validator = 'scripts/Test-ProviderQuotaContinuity.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [ordered]@{panel='workspace.agent-provider-quota.panel.v1';renderer='workspace.agent-provider-quota.renderer.v1';action_adapter='workspace.typed-action-bridge.InspectRecovery';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='.codex/project/agent-collaboration-workspace/runtime/provider-quota-state.json';source_status=$sourceStatus;generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted state, blocker type, retry, wake, automation, and slot-separation metadata only'}
        authority_boundary = [string](Get-Optional $providerQuotaContract 'authority_boundary' 'Provider quota projection is read-only and grants no provider access.')
    }
}

$events = New-Object System.Collections.Generic.List[object]
$malformedEventCount = 0
if (Test-Path -LiteralPath $eventsPath -PathType Leaf) {
    foreach ($line in Get-Content -LiteralPath $eventsPath -Encoding UTF8) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { [void]$events.Add(($line | ConvertFrom-Json)) } catch { $malformedEventCount++ }
    }
} else { [void]$warnings.Add('append-only event file is missing') }
if ($malformedEventCount -gt 0) { [void]$warnings.Add("$malformedEventCount malformed event row(s) were skipped") }

function New-AgentTaskRecoverySnapshot([object]$State, [object[]]$EventRows, [string]$StateStatus, [string]$SessionId) {
    $queues = Get-Optional $State 'queues' ([pscustomobject]@{})
    $pendingWrites = @((Get-Optional $State 'pending_writes' @()))
    $savePoint = Get-Optional $State 'last_save_point' $null
    $recovery = Get-Optional $State 'recovery' ([pscustomobject]@{})
    $activeOperation = Get-Optional $State 'active_operation' $null
    $phase = [string](Get-Optional $State 'phase' 'unknown')
    $work = Get-Optional $State 'work' ([pscustomobject]@{})
    $workStatus = [string](Get-Optional $work 'status' (Get-Optional $State 'status' 'unknown'))
    $restartRequired = [bool](Get-Optional $recovery 'restart_required' $false)
    $savePointAccepted = $null -ne $savePoint -and [bool](Get-Optional $savePoint 'accepted' $false)
    $recentRecovery = @($EventRows | Where-Object { [string](Get-Optional $_ 'type' '') -in @('recovery_started','recovery_completed','transport_recovery_required','host_stall_suspected') } | Select-Object -Last 1)
    $recentRecoveryEvent = if ($recentRecovery.Count -gt 0) { $recentRecovery[0] } else { $null }
    $recentRecoveryData = if ($recentRecoveryEvent) { Get-Optional $recentRecoveryEvent 'data' ([pscustomobject]@{}) } else { [pscustomobject]@{} }
    $interruptedOperation = $null -ne $activeOperation -or [bool](Get-Optional $recentRecoveryData 'interrupted_operation_marked' $false)
    $recommendedOperation = if ($restartRequired) { 'Resume after host restart' } elseif ($interruptedOperation -or -not $savePointAccepted) { 'Resume' } else { 'Continue' }
    $status = if ($restartRequired) { 'restart-required' } elseif ($StateStatus -ne 'loaded') { 'unavailable' } elseif ($pendingWrites.Count -gt 0 -or -not $savePointAccepted) { 'attention' } else { 'ready' }
    $reasons = New-Object System.Collections.Generic.List[string]
    if ($restartRequired) { [void]$reasons.Add('The durable recovery signal requires a host restart before Resume.') }
    if ($pendingWrites.Count -gt 0) { [void]$reasons.Add("$($pendingWrites.Count) pending write(s) must remain durable before continuation.") }
    if (-not $savePointAccepted) { [void]$reasons.Add('No accepted save point is available; reconstruct with Resume before Continue.') }
    if ($savePointAccepted -and -not $restartRequired -and -not $interruptedOperation) { [void]$reasons.Add('The accepted save point is idle and can continue in the same session.') }
    if ($reasons.Count -eq 0) { [void]$reasons.Add('Recovery evidence is partial; inspect the durable session before acting.') }
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-task-recovery-snapshot'
        status = $status
        owner = 'codex-self-evolution'
        session_id = $SessionId
        phase = $phase
        work_status = $workStatus
        turn_count = [int](Get-Optional $State 'turn_count' 0)
        pending_write_count = $pendingWrites.Count
        queue_counts = [pscustomobject][ordered]@{
            steer = @((Get-Optional $queues 'steer' @())).Count
            follow_up = @((Get-Optional $queues 'followUp' @())).Count
            next_turn = @((Get-Optional $queues 'nextTurn' @())).Count
        }
        checkpoint = if ($savePoint) { [pscustomobject][ordered]@{
            id = [string](Get-Optional $savePoint 'id' '')
            accepted = [bool](Get-Optional $savePoint 'accepted' $false)
            operation = [string](Get-Optional $savePoint 'operation' '')
            snapshot_id = [string](Get-Optional $savePoint 'snapshot_id' '')
            created_at = [string](Get-Optional $savePoint 'created_at' '')
        } } else { $null }
        recovery_signal = [pscustomobject][ordered]@{
            restart_required = $restartRequired
            interrupted_operation = $interruptedOperation
            recent_event = if ($recentRecoveryEvent) { [pscustomobject][ordered]@{
                type = [string](Get-Optional $recentRecoveryEvent 'type' '')
                timestamp = [string](Get-Optional $recentRecoveryEvent 'timestamp' '')
                resume_boundary = [string](Get-Optional $recentRecoveryData 'resume_boundary' '')
            } } else { $null }
        }
        recommended_operation = $recommendedOperation
        reasons = @($reasons.ToArray())
        durable_sources = @('durable session state','append-only recovery events','accepted save point')
        state_contract = 'read-only recovery derivation from the selected durable GEA session; the snapshot never becomes lifecycle authority'
        failure_boundary = 'missing or malformed optional recovery evidence degrades this snapshot only; it never edits state, retries transport, starts a second session, or claims recovery completed'
        proving_validator = 'scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [pscustomobject][ordered]@{
            panel = 'workspace.task-recovery.panel.v1'
            renderer = 'workspace.task-recovery.renderer.v1'
            navigation = 'workspace.task-recovery.overview-navigation.v1'
            action_adapter = 'workspace.typed-action-bridge.Resume-or-Continue'
            validator = 'scripts/Test-AgentCollaborationWorkspace.ps1'
        }
        provenance = [pscustomobject][ordered]@{
            source = 'selected durable GEA session'
            source_status = $StateStatus
            generated_at = [DateTime]::UtcNow.ToString('o')
            redaction = 'allowlisted recovery metadata only'
        }
        authority_boundary = 'The snapshot recommends Resume or Continue but does not execute either operation or expand authority.'
    }
}

function New-AgentEvidenceTraceSnapshot([object[]]$EventRows, [string]$StateStatus, [string]$SessionId) {
    $tracesByTurn = @{}
    $currentTurn = 0
    foreach ($event in $EventRows) {
        $type = [string](Get-Optional $event 'type' '')
        $data = Get-Optional $event 'data' ([pscustomobject]@{})
        if ($type -eq 'turn_started') {
            $currentTurn = [int](Get-Optional $data 'turn' 0)
            if ($currentTurn -gt 0 -and -not $tracesByTurn.ContainsKey($currentTurn)) {
                $tracesByTurn[$currentTurn] = [ordered]@{ turn=$currentTurn; operation=''; status='running'; source=$null; output=$null; evidence=$null }
            }
        }
        if ($currentTurn -le 0 -or -not $tracesByTurn.ContainsKey($currentTurn)) { continue }
        $trace = $tracesByTurn[$currentTurn]
        switch ($type) {
            'turn_snapshot_created' {
                $snapshotId = [string](Get-Optional $data 'id' '')
                $resourceRefs = @((Get-Optional $data 'resources' @()) | Where-Object { $_ -is [string] } | Select-Object -First 8)
                $trace.source = [pscustomobject][ordered]@{
                    node_id = if ($snapshotId) { "source-$snapshotId" } else { "source-turn-$currentTurn" }
                    snapshot_id = $snapshotId
                    goal_sha256 = [string](Get-Optional $data 'goal_sha256' '')
                    authority_sha256 = [string](Get-Optional $data 'authority_sha256' '')
                    resource_refs = $resourceRefs
                    created_at = [string](Get-Optional $data 'created_at' (Get-Optional $event 'timestamp' ''))
                }
            }
            'tool_result_recorded' {
                $operation = [string](Get-Optional $data 'operation' '')
                $result = Get-Optional $data 'result' ([pscustomobject]@{})
                $resultKind = if ($result -is [string]) { [string]$result } else { [string](Get-Optional $result 'result' 'recorded') }
                $artifactRefs = New-Object System.Collections.Generic.List[string]
                if ($result -isnot [string]) {
                    foreach ($field in @('db','state','events','report','json_path','markdown_path','output_path')) {
                        $candidate = [string](Get-Optional $result $field '')
                        if ($candidate) { [void]$artifactRefs.Add($candidate) }
                    }
                }
                $trace.operation = $operation
                $trace.output = [pscustomobject][ordered]@{
                    node_id = "output-turn-$currentTurn-$operation"
                    operation = $operation
                    result_kind = $resultKind
                    artifact_refs = @($artifactRefs.ToArray() | Select-Object -Unique)
                    recorded_at = [string](Get-Optional $event 'timestamp' '')
                }
            }
            'save_point_committed' {
                $savePointId = [string](Get-Optional $data 'id' '')
                $trace.evidence = [pscustomobject][ordered]@{
                    node_id = if ($savePointId) { "evidence-$savePointId" } else { "evidence-turn-$currentTurn" }
                    save_point_id = $savePointId
                    accepted = [bool](Get-Optional $data 'accepted' $false)
                    snapshot_id = [string](Get-Optional $data 'snapshot_id' '')
                    git_head = [string](Get-Optional $data 'git_head' '')
                    created_at = [string](Get-Optional $data 'created_at' (Get-Optional $event 'timestamp' ''))
                }
            }
            'turn_finished' {
                $trace.operation = [string](Get-Optional $data 'operation' $trace.operation)
                $trace.status = [string](Get-Optional $data 'status' 'settled')
            }
        }
    }
    $traceRows = New-Object System.Collections.Generic.List[object]
    foreach ($turn in @($tracesByTurn.Keys | Sort-Object -Descending | Select-Object -First 6)) {
        $trace = $tracesByTurn[$turn]
        $links = New-Object System.Collections.Generic.List[object]
        if ($trace.source -and $trace.output) { [void]$links.Add([pscustomobject][ordered]@{from=$trace.source.node_id;to=$trace.output.node_id;relation='produced'}) }
        if ($trace.output -and $trace.evidence) { [void]$links.Add([pscustomobject][ordered]@{from=$trace.output.node_id;to=$trace.evidence.node_id;relation='proved_by'}) }
        $completeness = @($trace.source, $trace.output, $trace.evidence | Where-Object { $null -ne $_ }).Count
        [void]$traceRows.Add([pscustomobject][ordered]@{
            trace_id = "trace-$SessionId-turn-$turn"
            turn = [int]$turn
            operation = [string]$trace.operation
            status = if ($completeness -eq 3) { 'complete' } else { 'partial' }
            source = $trace.source
            output = $trace.output
            evidence = $trace.evidence
            links = @($links.ToArray())
        })
    }
    $completeCount = @($traceRows.ToArray() | Where-Object status -eq 'complete').Count
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-source-output-evidence-trace'
        status = if ($StateStatus -ne 'loaded') { 'unavailable' } elseif ($completeCount -gt 0) { 'ready' } elseif ($traceRows.Count -gt 0) { 'partial' } else { 'empty' }
        owner = 'codex-experience-capture'
        session_id = $SessionId
        trace_count = $traceRows.Count
        complete_trace_count = $completeCount
        traces = @($traceRows.ToArray())
        durable_sources = @('append-only GEA turn events','immutable turn snapshots','recorded tool results','committed save points')
        state_contract = 'read-only allowlisted linkage from durable GEA turn events; source, output, and evidence nodes retain stable ids and explicit relations'
        failure_boundary = 'missing or malformed optional event stages produce a partial trace only; the projector never invents nodes, reads raw private payloads, or treats a trace as execution authority'
        proving_validator = 'scripts/Test-AgentCollaborationWorkspace.ps1'
        extension_points = [pscustomobject][ordered]@{
            panel = 'workspace.evidence-trace.panel.v1'
            renderer = 'workspace.evidence-trace.renderer.v1'
            navigation = 'workspace.evidence-trace.attempt-navigation.v1'
            action_adapter = 'workspace.read-only-evidence-navigation'
            validator = 'scripts/Test-AgentCollaborationWorkspace.ps1'
        }
        provenance = [pscustomobject][ordered]@{source='selected durable GEA session events';source_status=$StateStatus;generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted source/output/evidence metadata only'}
        authority_boundary = 'The trace explains provenance and proof; it cannot replay an operation, mutate an artifact, or accept a save point.'
    }
}

$goal = [string](Get-Optional $state 'goal' '')
$relation = [pscustomobject]@{status='degraded';selected_mode=$null;relations=@();authority=[pscustomobject]@{inherited_not_expanded=$true}}
try { $relation = & $relationProvider -RepositoryRoot $root -AgentId 'global-experience-agent' -Goal $goal | ConvertFrom-Json }
catch { [void]$warnings.Add('Agent Relation Snapshot was unavailable') }
$relationSyncProbe = [pscustomobject]@{status='unavailable';applied=$false;changed_surfaces=@()}
try { $relationSyncProbe = & $relationSyncController -RepositoryRoot $root | ConvertFrom-Json }
catch { [void]$warnings.Add('Agent Relation synchronization probe was unavailable') }

if (-not $RuntimeSourceProfilePath) { $RuntimeSourceProfilePath = Join-Path $root '.codex\project\runtime-source-profile.json' }
$runtimeSources = [pscustomobject]@{status='degraded';model='agent-runtime-source-snapshot';sources=@();authority=[pscustomobject]@{plan_only=$true}}
try {
    $runtimeSources = & $runtimeSourceProvider -RepositoryRoot $root -ProfilePath $RuntimeSourceProfilePath -SkipCodexProbe:$SkipCodexProbe | ConvertFrom-Json
} catch { [void]$warnings.Add('Runtime Source Adapter snapshot was unavailable') }

function Convert-WorkStatus([string]$WorkStatus, [string]$Phase, [string]$MergeStatus = '') {
    if ($MergeStatus -eq 'pending' -and $WorkStatus -in @('completed','complete','joined','verified','passed')) { return 'review' }
    if ($MergeStatus -eq 'accepted' -or $WorkStatus -in @('completed','complete','joined','verified','passed')) { return 'completed' }
    if ($WorkStatus -in @('cancelled','canceled','aborted','stopped')) { return 'cancelled' }
    if ($WorkStatus -in @('blocked','failed','restart-required','blocked-restart-required')) { return 'attention' }
    if ($Phase -in @('running','active','in-progress') -or $WorkStatus -in @('running','active','in-progress')) { return 'in_progress' }
    return 'ready'
}

function Convert-WorkflowStatus([string]$LegacyStatus, [string]$SourceStatus = '') {
    if ($SourceStatus -eq 'backlog') { return 'backlog' }
    switch ($LegacyStatus) {
        'ready' { return 'todo' }
        'in_progress' { return 'in_progress' }
        'attention' { return 'blocked' }
        'review' { return 'in_review' }
        'completed' { return 'done' }
        'cancelled' { return 'cancelled' }
        default { return 'todo' }
    }
}

function Convert-AttemptStatus([string]$Status) {
    if ($Status -in @('running','active','in_progress','in-progress')) { return 'running' }
    if ($Status -in @('passed','completed','complete','settled','joined','verified')) { return 'completed' }
    if ($Status -in @('cancelled','canceled','aborted','stopped')) { return 'cancelled' }
    if ($Status -in @('blocked','failed','restart-required','blocked-restart-required','error')) { return 'failed' }
    return 'queued'
}

$work = Get-Optional $state 'work' ([pscustomobject]@{})
$parentWorkStatus = [string](Get-Optional $work 'status' (Get-Optional $state 'status' 'unknown'))
$phase = [string](Get-Optional $state 'phase' 'unknown')
$savePoint = Get-Optional $state 'last_save_point' $null
$taskRecovery = New-AgentTaskRecoverySnapshot $state @($events.ToArray()) $stateStatus $SessionId
$evidenceTrace = New-AgentEvidenceTraceSnapshot @($events.ToArray()) $stateStatus $SessionId
$workItems = New-Object System.Collections.Generic.List[object]
$rootLegacyStatus = Convert-WorkStatus $parentWorkStatus $phase
$acceptanceSources = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$acceptanceSources[$SessionId] = $work
[void]$workItems.Add([pscustomobject][ordered]@{
    id = $SessionId
    kind = 'root-work-item'
    title = if ($goal) { $goal } else { 'Global Experience Agent work item' }
    status = $rootLegacyStatus
    workflow_status = Convert-WorkflowStatus $rootLegacyStatus $parentWorkStatus
    agent_id = [string](Get-Optional $state 'agent_id' 'global-experience-agent')
    assignee = [pscustomobject]@{type='agent';id=[string](Get-Optional $state 'agent_id' 'global-experience-agent');role='accountable-leader'}
    trigger = [pscustomobject]@{type='explicit-user-request';operation='StartWork'}
    parent_id = $null
    attempt_count = [int](Get-Optional $state 'turn_count' 0)
    acceptance_criteria = @((Get-Optional $work 'acceptance_criteria' @()))
    merge_status = if ($savePoint) { if ([bool](Get-Optional $savePoint 'accepted' $false)) { 'accepted-save-point' } else { 'unaccepted-save-point' } } else { 'none' }
    human_review_required = (Get-WorkspaceTaskSettings $SessionId ($rootLegacyStatus -in @('review','completed'))).human_review_required
    settings = Get-WorkspaceTaskSettings $SessionId ($rootLegacyStatus -in @('review','completed'))
    created_at = [string](Get-Optional $state 'created_at' '')
    updated_at = [string](Get-Optional $state 'updated_at' '')
})
foreach ($child in @((Get-Optional $state 'children' @()))) {
    $childStatus = [string](Get-Optional $child 'status' 'unknown')
    $mergeStatus = [string](Get-Optional $child 'merge_status' 'pending')
    $childLegacyStatus = Convert-WorkStatus $childStatus '' $mergeStatus
    [void]$workItems.Add([pscustomobject][ordered]@{
        id = [string](Get-Optional $child 'id' (Get-Optional $child 'session_id' 'unknown-child'))
        kind = 'child-work-item'
        title = [string](Get-Optional $child 'agent_id' 'child Agent')
        status = $childLegacyStatus
        workflow_status = Convert-WorkflowStatus $childLegacyStatus $childStatus
        agent_id = [string](Get-Optional $child 'agent_id' '')
        assignee = [pscustomobject]@{type='agent';id=[string](Get-Optional $child 'agent_id' '');role='bounded-worker'}
        trigger = [pscustomobject]@{type='leader-delegation';operation='DelegateSubagent'}
        parent_id = $SessionId
        attempt_count = 0
        acceptance_criteria = @()
        merge_status = $mergeStatus
        human_review_required = (Get-WorkspaceTaskSettings ([string](Get-Optional $child 'id' (Get-Optional $child 'session_id' 'unknown-child'))) ($mergeStatus -eq 'pending')).human_review_required
        settings = Get-WorkspaceTaskSettings ([string](Get-Optional $child 'id' (Get-Optional $child 'session_id' 'unknown-child'))) ($mergeStatus -eq 'pending')
        created_at = [string](Get-Optional $child 'created_at' '')
        updated_at = [string](Get-Optional $child 'updated_at' '')
    })
}

foreach ($plannedItem in @($taskPlanStore.work_items)) {
    $plannedId = [string](Get-Optional $plannedItem 'id' '')
    if (-not $plannedId -or @($workItems.ToArray() | Where-Object { $_.id -eq $plannedId }).Count -gt 0) { continue }
    $plannedStatus = [string](Get-Optional $plannedItem 'workflow_status' (Get-Optional $plannedItem 'status' 'backlog'))
    if ($plannedStatus -notin @('backlog','ready','in_progress','review','attention','completed','cancelled')) { $plannedStatus = 'backlog' }
    $plannedSettings = Get-WorkspaceTaskSettings $plannedId $true
    $acceptanceSources[$plannedId] = $plannedItem
    [void]$workItems.Add([pscustomobject][ordered]@{
        id = $plannedId
        kind = 'planned-work-item'
        title = [string](Get-Optional $plannedItem 'title' '未命名计划任务')
        status = $plannedStatus
        workflow_status = $plannedStatus
        agent_id = [string](Get-Optional $plannedItem 'agent_id' 'global-experience-agent')
        assignee = [pscustomobject]@{type='agent';id=[string](Get-Optional $plannedItem 'agent_id' 'global-experience-agent');role='planned-worker'}
        trigger = [pscustomobject]@{type='workspace-plan';operation='CreateWorkItem'}
        parent_id = if (Get-Optional $plannedItem 'parent_id' $null) { [string]$plannedItem.parent_id } else { $null }
        attempt_count = 0
        acceptance_criteria = @((Get-Optional $plannedItem 'acceptance_criteria' @()))
        planning = Get-Optional $plannedItem 'planning' $null
        merge_status = 'none'
        human_review_required = $plannedSettings.human_review_required
        settings = $plannedSettings
        created_at = [string](Get-Optional $plannedItem 'created_at' '')
        updated_at = [string](Get-Optional $plannedItem 'updated_at' '')
    })
}
foreach ($item in @($workItems.ToArray())) {
    $storedRecord = @($taskPlanStore.work_items | Where-Object { [string](Get-Optional $_ 'id' '') -eq [string]$item.id }) | Select-Object -Last 1
    if ($storedRecord) {
        $storedPlanning = Get-Optional $storedRecord 'planning' $null
        if ($null -ne $storedPlanning) { $item | Add-Member -NotePropertyName planning -NotePropertyValue $storedPlanning -Force }
    }
}
$archivedIds = @($taskPlanStore.archived_work_items | ForEach-Object { [string](Get-Optional $_ 'work_item_id' '') } | Where-Object { $_ })
foreach ($item in @($workItems.ToArray())) {
    if ($item.id -in $archivedIds) {
        $item.status = 'cancelled'
        $item.workflow_status = 'cancelled'
        $item.settings.labels = @($item.settings.labels) + @('已归档')
    }
}

$attemptsByTurn = @{}
foreach ($event in @($events.ToArray())) {
    $type = [string](Get-Optional $event 'type' '')
    $data = Get-Optional $event 'data' ([pscustomobject]@{})
    if ($type -eq 'turn_started') {
        $turn = [string](Get-Optional $data 'turn' '')
        if ($turn) { $attemptsByTurn[$turn] = [ordered]@{id="$SessionId-turn-$turn";turn=[int]$turn;status='in_progress';execution_state='running';operation='';work_item_id=$SessionId;started_at=[string](Get-Optional $event 'timestamp' '');finished_at=''} }
    } elseif ($type -eq 'turn_finished') {
        $turn = [string](Get-Optional $data 'turn' '')
        if (-not $attemptsByTurn.ContainsKey($turn)) { $attemptsByTurn[$turn] = [ordered]@{id="$SessionId-turn-$turn";turn=[int]$turn;status='unknown';execution_state='queued';operation='';work_item_id=$SessionId;started_at='';finished_at=''} }
        $attemptsByTurn[$turn].status = [string](Get-Optional $data 'status' 'settled')
        $attemptsByTurn[$turn].execution_state = Convert-AttemptStatus $attemptsByTurn[$turn].status
        $attemptsByTurn[$turn].operation = [string](Get-Optional $data 'operation' '')
        $attemptsByTurn[$turn].finished_at = [string](Get-Optional $event 'timestamp' '')
    }
}
$attempts = @($attemptsByTurn.Values | Sort-Object turn)
foreach ($attemptRecord in $attempts) {
    $attemptRecord['provenance'] = [pscustomobject][ordered]@{
        source = 'agent-session-event-log'
        session_id = [string]$SessionId
        attempt_id = [string]$attemptRecord['id']
        work_item_scope = [string]$attemptRecord['work_item_id']
        derived_from = @('turn_started','turn_finished')
        basis = 'observed event timestamps; not a recommendation'
    }
}

$safeEventFields = @{
    session = @('session_id','agent_id','model')
    operation_started = @('operation','phase','mode')
    operation_finished = @('operation','status')
    turn_started = @('turn')
    turn_finished = @('turn','operation','status')
    turn_snapshot_created = @('id','immutable','turn','operation','selected_owner','interface','authority_scope')
    tool_gate_requested = @('name','owner','required','decision')
    tool_call_started = @('operation','tool_gate')
    tool_call_finished = @('operation','is_error')
    interface_access_authorized = @('decision','operation','required_permission','authority_scope','labels_grant_authority','next_authority_boundary')
    save_point_committed = @('id','accepted','operation','snapshot_id','git_head','created_at')
    child_delegated = @('child_id','agent_id','status')
    child_completed = @('child_id','agent_id','status')
    child_joined = @('child_id','merge_disposition','status')
    child_cancelled = @('child_id','status')
}
$timeline = New-Object System.Collections.Generic.List[object]
$discussions = New-Object System.Collections.Generic.List[object]
$maximumEvents = [int]$policy.stable_projection.maximum_timeline_events
$eventWindow = @($events.ToArray() | Sort-Object timestamp | Select-Object -Last $maximumEvents)
foreach ($event in $eventWindow) {
    $type = [string](Get-Optional $event 'type' 'unknown')
    $data = Get-Optional $event 'data' ([pscustomobject]@{})
    $safeData = [ordered]@{}
    foreach ($field in @($safeEventFields[$type])) {
        if ($data.PSObject.Properties.Name -contains $field) { $safeData[$field] = $data.$field }
    }
    [void]$timeline.Add([pscustomobject][ordered]@{
        type = $type
        timestamp = [string](Get-Optional $event 'timestamp' '')
        data = [pscustomobject]$safeData
    })
    if ($type -eq 'task_question_submitted') {
        $workItemId = [string](Get-Optional $data 'work_item_id' $SessionId)
        $question = [string](Get-Optional $data 'question' '')
        if ($question) { [void]$discussions.Add([pscustomobject][ordered]@{id="discussion-$($discussions.Count + 1)";work_item_id=$workItemId;role='user';content=$question;timestamp=[string](Get-Optional $event 'timestamp' '');stage='current';resource_summary=[string](Get-Optional $data 'resource_summary' '');authority_boundary='typed action bridge; response remains pending review'}) }
    }
}

$attention = New-Object System.Collections.Generic.List[object]
$pendingWrites = @((Get-Optional $state 'pending_writes' @()))
if ($pendingWrites.Count -gt 0) { [void]$attention.Add([pscustomobject]@{severity='high';kind='pending-write';summary="$($pendingWrites.Count) pending write(s) require settlement"}) }
$queues = Get-Optional $state 'queues' ([pscustomobject]@{})
foreach ($queueName in @('steer','followUp','nextTurn')) {
    $count = @((Get-Optional $queues $queueName @())).Count
    if ($count -gt 0) { [void]$attention.Add([pscustomobject]@{severity='medium';kind='queued-action';summary="$count $queueName item(s) await a later turn"}) }
}
foreach ($child in @($workItems.ToArray() | Where-Object kind -eq 'child-work-item')) {
    if ($child.status -in @('ready','in_progress','review','attention')) { [void]$attention.Add([pscustomobject]@{severity='medium';kind='child-lifecycle';summary="Child $($child.id) is $($child.status) with merge status $($child.merge_status)"}) }
}
if ($stateStatus -ne 'loaded') { [void]$attention.Add([pscustomobject]@{severity='high';kind='state-compatibility';summary="Durable state is $stateStatus"}) }
foreach ($pendingRequest in @($decisionRequests | Where-Object { [string]$_.status -eq 'pending' })) {
    $requestSummary = [string]$pendingRequest.question
    if ([string]::IsNullOrWhiteSpace($requestSummary)) { $requestSummary = [string]$pendingRequest.kind }
    [void]$attention.Add([pscustomobject]@{severity='medium';kind='decision-request';summary=('待答复：' + $requestSummary);work_item_id=[string]$pendingRequest.work_item_id;request_id=[string]$pendingRequest.id;created_at=[string]$pendingRequest.created_at;expires_at=[string]$pendingRequest.expires_at})
}
foreach ($decisionItem in @($workItems.ToArray())) {
    $itemRequests = @($decisionRequests | Where-Object { [string]$_.work_item_id -eq [string]$decisionItem.id })
    if ($itemRequests.Count -eq 0) { continue }
    $decisionItem | Add-Member -NotePropertyName decision_requests -NotePropertyValue $itemRequests -Force
    $decisionItem | Add-Member -NotePropertyName pending_decision_count -NotePropertyValue (@($itemRequests | Where-Object { [string]$_.status -eq 'pending' }).Count) -Force
}

# CP-801: child-completed -> parent re-evaluation signal (projection event + UI hint).
$reevaluationSignals = @(& (Join-Path $PSScriptRoot 'Get-AgentParentReevaluationSignal.ps1') -WorkItems @($workItems.ToArray()))
foreach ($reevaluationSignal in $reevaluationSignals) {
    $reevaluationTarget = @($workItems.ToArray() | Where-Object { [string]$_.id -eq [string]$reevaluationSignal.parent_id }) | Select-Object -First 1
    if ($null -eq $reevaluationTarget) { continue }
    $reevaluationTarget | Add-Member -NotePropertyName reevaluation -NotePropertyValue $reevaluationSignal -Force
    [void]$attention.Add([pscustomobject]@{severity='medium';kind='parent-reevaluation';summary='Child work items completed; the parent item needs re-evaluation';work_item_id=[string]$reevaluationSignal.parent_id;child_ids=@($reevaluationSignal.child_ids)})
}
if ($runtimeSources.status -eq 'degraded') { [void]$attention.Add([pscustomobject]@{severity='low';kind='runtime-source';summary='One or more runtime-source probes are degraded; native Codex fallback remains required.'}) }
if ($relation.status -notin @('adaptive','active')) { [void]$attention.Add([pscustomobject]@{severity='medium';kind='relation-snapshot';summary='The Agent Relation Snapshot is degraded.'}) }

$resourceEvidence = [pscustomobject][ordered]@{status='not-available';source=$null;summary=$null;measurement=$null}
$lastRunPath = Join-Path $root '.codex\project\global-experience-agent-last-run.json'
if (Test-Path -LiteralPath $lastRunPath -PathType Leaf) {
    try {
        $lastRun = Get-Content -LiteralPath $lastRunPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([string]$lastRun.session_id -eq $SessionId -and $lastRun.resource_usage) {
            $resourceEvidence = [pscustomobject][ordered]@{status=[string]$lastRun.resource_usage.status;source='.codex/project/global-experience-agent-last-run.json';summary=[string]$lastRun.resource_usage.resource_usage_markdown;measurement=(Get-Optional $lastRun.resource_usage 'measurement' $null)}
        }
    } catch { [void]$warnings.Add('resource evidence could not be parsed') }
}
$resourceOptimization = & $resourceOptimizationProvider -RepositoryRoot $root -ResourceEvidence $resourceEvidence

$mcpServers = New-Object System.Collections.Generic.List[object]
$codexConfigPath = Join-Path $env:USERPROFILE '.codex\config.toml'
if (Test-Path -LiteralPath $codexConfigPath -PathType Leaf) {
    try {
        $configLines = Get-Content -LiteralPath $codexConfigPath -Encoding UTF8
        $currentName = $null
        $currentCommand = ''
        $currentArgs = @()
        $pendingEnv = $false
        foreach ($line in $configLines) {
            $trimmed = [string]$line
            if ($trimmed -match '^\s*\[mcp_servers\.([^\]]+)\]') {
                if ($currentName -and -not $pendingEnv) {
                    [void]$mcpServers.Add([pscustomobject][ordered]@{name=$currentName;command=$currentCommand;args=($currentArgs -join ' ');status='configured'})
                }
                $currentName = $Matches[1].Trim()
                $currentCommand = ''
                $currentArgs = @()
                $pendingEnv = $currentName -match '\.env$'
            } elseif ($trimmed -match '^\s*command\s*=\s*''(.*)''') {
                if ($currentName -and -not $pendingEnv) { $currentCommand = $Matches[1] }
            } elseif ($trimmed -match '^\s*args\s*=\s*\[(.*)\]') {
                if ($currentName -and -not $pendingEnv) {
                    $currentArgs = @($Matches[1] -split ',' | ForEach-Object { $_.Trim() -replace '^["'']|["'']$','' } | Where-Object { $_ -ne '' })
                }
            }
        }
        if ($currentName -and -not $pendingEnv) {
            [void]$mcpServers.Add([pscustomobject][ordered]@{name=$currentName;command=$currentCommand;args=($currentArgs -join ' ');status='configured'})
        }
    } catch { [void]$warnings.Add('MCP server inventory could not be parsed from config.toml') }
}

$errorReports = New-Object System.Collections.Generic.List[object]
$errorsRoot = Join-Path $root '.codex\errors'
if (Test-Path -LiteralPath $errorsRoot -PathType Container) {
    foreach ($entry in @(Get-ChildItem -LiteralPath $errorsRoot -Directory | Sort-Object Name -Descending)) {
        if ($errorReports.Count -ge 50) { break }
        $reportPath = Join-Path $entry.FullName 'report.json'
        if (-not (Test-Path -LiteralPath $reportPath -PathType Leaf)) { continue }
        try {
            $report = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8 | ConvertFrom-Json
            [void]$errorReports.Add([pscustomobject][ordered]@{
                id = [string](Get-Optional $report 'id' $entry.Name)
                created_at = [string](Get-Optional $report 'created_at' '')
                module = [string](Get-Optional $report 'module' '')
                component = [string](Get-Optional $report 'component' '')
                incident_family = [string](Get-Optional $report 'incident_family' (Get-Optional $report 'incident_preferred_label' 'unknown'))
                status = [string](Get-Optional $report 'status' 'observed')
                symptom = [string](Get-Optional $report 'symptom' '')
                path = ('.codex/errors/' + $entry.Name)
            })
        } catch { }
    }
}

$vaultFile = $null
$vaultHome = Join-Path $root 'knowledge-vault\00-Home\Global Experience System.md'
if (Test-Path -LiteralPath $vaultHome -PathType Leaf) {
    try {
        $vaultContent = [IO.File]::ReadAllText($vaultHome, [Text.UTF8Encoding]::new($false))
        if ($vaultContent.Length -gt 120000) { $vaultContent = $vaultContent.Substring(0, 120000) }
        $vaultFile = [pscustomobject][ordered]@{
            path = 'knowledge-vault/00-Home/Global Experience System.md'
            content = $vaultContent
        }
    } catch { [void]$warnings.Add('knowledge vault home note could not be read') }
}

$vaultFiles = @()
$vaultRoot = Join-Path $root 'knowledge-vault'
if (Test-Path -LiteralPath $vaultRoot -PathType Container) {
    try {
        function Get-VaultIndexEntries([string]$Directory, [string]$Folder) {
            $entries = @()
            $names = @(Get-ChildItem -LiteralPath $Directory -Force -ErrorAction SilentlyContinue | Sort-Object @{Expression={-not $_.PSIsContainer}}, Name)
            foreach ($entry in $names) {
                if ($entries.Count -ge 140) { break }
                if ($entry.Name.StartsWith('.')) { continue }
                if ($entry.PSIsContainer) {
                    $entries += Get-VaultIndexEntries $entry.FullName $entry.Name
                } elseif ($entry.Extension -eq '.md') {
                    $entries += [pscustomobject][ordered]@{
                        path = ('knowledge-vault/' + $entry.FullName.Substring($vaultRoot.Length).TrimStart('\').Replace('\', '/'))
                        name = $entry.BaseName
                        folder = $Folder
                        source = 'vault'
                    }
                }
            }
            return @($entries)
        }
        $vaultFiles = @(Get-VaultIndexEntries $vaultRoot '')
        $readmePath = Join-Path $root 'README.md'
        if ((Test-Path -LiteralPath $readmePath -PathType Leaf) -and $vaultFiles.Count -lt 140) {
            $vaultFiles += [pscustomobject][ordered]@{ path = 'README.md'; name = 'README'; folder = ''; source = 'docs' }
        }
        $docsRoot = Join-Path $root 'docs'
        if (Test-Path -LiteralPath $docsRoot -PathType Container) {
            foreach ($entry in @(Get-ChildItem -LiteralPath $docsRoot -File -Filter '*.md' -ErrorAction SilentlyContinue | Sort-Object Name)) {
                if ($vaultFiles.Count -ge 140) { break }
                $vaultFiles += [pscustomobject][ordered]@{ path = ('docs/' + $entry.Name); name = $entry.BaseName; folder = 'docs'; source = 'docs' }
            }
        }
    } catch { [void]$warnings.Add('knowledge vault index could not be enumerated') }
}

$agentDocumentation = @()
$documentationDefinitions = @(
    [pscustomobject][ordered]@{ id = 'root-global-experience-agent'; name = 'Global Experience Agent maintenance'; path = 'docs/agent-maintenance/global-experience-agent.md'; summary = 'Root runtime entry, extension contract, verification order, and resource discipline.' },
    [pscustomobject][ordered]@{ id = 'child-agent-template'; name = 'Child Agent template maintenance'; path = 'docs/agent-maintenance/child-agent-template.md'; summary = 'Bounded child lifecycle, profile adaptation, merge verification, and recovery boundary.' }
)
foreach ($definition in $documentationDefinitions) {
    $documentationFullPath = Join-Path $root ($definition.path -replace '/', '\')
    if (Test-Path -LiteralPath $documentationFullPath -PathType Leaf) {
        try {
            $content = [IO.File]::ReadAllText($documentationFullPath, [Text.UTF8Encoding]::new($false))
            if ($content.Length -gt 30000) { $content = $content.Substring(0, 30000) }
            $agentDocumentation += [pscustomobject][ordered]@{ id = $definition.id; name = $definition.name; path = $definition.path; summary = $definition.summary; content = $content; source = 'docs/agent-maintenance' }
        } catch { [void]$warnings.Add(('agent documentation could not be read: {0}' -f $definition.path)) }
    }
}

$ownerProjections = @($ownerRegistry.owners | ForEach-Object {
    $ownerId = [string](Get-Optional $_ 'owner' '')
    if (-not $ownerId) { return }
    $skillPath = [string](Get-Optional $_ 'skill' '')
    $agentPath = "agent/20-agents/specialists/$ownerId/agent.json"
    if (-not (Test-Path -LiteralPath (Join-Path $root ($agentPath -replace '/', '\')) -PathType Leaf)) {
        $agentPath = "agent/20-agents/children/$ownerId/agent.json"
    }
    $descriptionPath = if (Test-Path -LiteralPath (Join-Path $root ($skillPath -replace '/', '\')) -PathType Leaf) { $skillPath } elseif (Test-Path -LiteralPath (Join-Path $root ($agentPath -replace '/', '\')) -PathType Leaf) { $agentPath } else { $null }
    [pscustomobject][ordered]@{
        id = $ownerId
        plane = [string](Get-Optional $_ 'plane' '')
        stage = [string](Get-Optional $_ 'stage' '')
        status = 'registered'
        skill_path = if ($skillPath) { $skillPath } else { $null }
        agent_path = if (Test-Path -LiteralPath (Join-Path $root ($agentPath -replace '/', '\')) -PathType Leaf) { $agentPath } else { $null }
        description_path = $descriptionPath
        triggers = @((Get-Optional $_ 'triggers' @()))
        consumes = @((Get-Optional $_ 'consumes' @()))
        produces = @((Get-Optional $_ 'produces' @()))
        verification = [string](Get-Optional $_ 'verification' '')
        tool_gate = Get-Optional $_ 'tool_gate' $null
        provenance = 'config/agent-owner-connections.json'
    }
})

$terminologyState = Get-Optional $state 'terminology_admission' ([pscustomobject]@{})
$relationStatus = [string](Get-Optional $relation 'status' 'degraded')
$runtimeSourceStatus = [string](Get-Optional $runtimeSources 'status' 'degraded')
$terminologyStatus = [string](Get-Optional $terminologyState 'status' '')
$relationUnitStatus = 'degraded'
if ($relationStatus -in @('adaptive','active')) { $relationUnitStatus = 'available' }
$runtimeUnitStatus = 'degraded'
if ($runtimeSourceStatus -eq 'active') { $runtimeUnitStatus = 'available' }
$terminologyUnitStatus = 'provisional'
if ($terminologyStatus -eq 'admitted') { $terminologyUnitStatus = 'admitted' }
$vaultUnitStatus = 'degraded'
if ($vaultFile) { $vaultUnitStatus = 'available' }
$informationUnits = @(
    [pscustomobject][ordered]@{id='agent-relation-snapshot';label='Agent 关系快照';status=$relationUnitStatus;owner='global-experience-agent';evidence='agent/40-runtime/Get-AgentRelationSnapshot.ps1'}
    [pscustomobject][ordered]@{id='runtime-source-snapshot';label='运行时来源';status=$runtimeUnitStatus;owner='codex-runtime-environments';evidence='agent/40-runtime/Get-AgentRuntimeSourceSnapshot.ps1'}
    [pscustomobject][ordered]@{id='terminology-registry';label='术语登记';status=$terminologyUnitStatus;owner='codex-self-evolution';evidence='Invoke-AgentTerminologyAdmissionGate.ps1'}
    [pscustomobject][ordered]@{id='experience-records';label='已验证经验';status='available';owner='codex-experience-capture';evidence='skills/codex-experience-capture'}
    [pscustomobject][ordered]@{id='knowledge-vault';label='Obsidian 知识库';status=$vaultUnitStatus;owner='codex-knowledge-system';evidence='knowledge-vault/00-Home'}
)

$functionalUnits = @(
    [pscustomobject][ordered]@{id='continue-session';label='继续 GEA 会话';status='available';owner='global-experience-agent';operation='Continue'}
    [pscustomobject][ordered]@{id='resume-session';label='恢复 GEA 会话';status='available';owner='global-experience-agent';operation='Resume'}
    [pscustomobject][ordered]@{id='refresh-workspace';label='刷新工作台';status='available';owner='global-experience-agent';operation='Refresh'}
    [pscustomobject][ordered]@{id='route-owner';label='路由负责人';status='available';owner='global-experience-agent';operation='RouteOwner'}
    [pscustomobject][ordered]@{id='move-work-item';label='移动工作项';status='available';owner='global-experience-agent';operation='MoveWorkItem'}
    [pscustomobject][ordered]@{id='update-work-item-settings';label='更新任务设置';status='available';owner='global-experience-agent';operation='UpdateWorkItemSettings'}
    [pscustomobject][ordered]@{id='ask-work-item';label='询问当前任务';status='available';owner='global-experience-agent';operation='AskWorkItem'}
    [pscustomobject][ordered]@{id='optimization-assessment';label='分阶段优化判断';status='available';owner='codex-self-evolution';operation='RetrieveContext'}
)

function New-AssessmentAggregate([object[]]$Stages) {
    $known = @($Stages | Where-Object { $null -ne $_.score })
    $unknown = @($Stages | Where-Object { $null -eq $_.score })
    $mean = $null
    if ($known.Count -gt 0) { $mean = [Math]::Round((($known | Measure-Object -Property score -Average).Average), 1) }
    $confidenceOrder = @{ low = 0; medium = 1; high = 2 }
    $weakest = 'unknown'
    if ($known.Count -gt 0) {
        $weakest = @($known | Sort-Object { $confidenceOrder[[string]$_.confidence] })[0].confidence
    }
    [pscustomobject][ordered]@{
        level           = 'workspace'
        score_rule      = 'weighted-mean-of-known-only'
        unknown_policy  = 'excluded-not-zero'
        confidence_rule = 'min'
        known_count     = $known.Count
        unknown_count   = $unknown.Count
        mean_score      = $mean
        confidence      = $weakest
        levels          = @('workspace', 'workstream', 'work_item')
    }
}

function New-OptimizationAssessment([object]$ScopeItem = $null) {
    $attentionCount = @($attention.ToArray()).Count
    $scopedItems = if ($ScopeItem) { @($workItems.ToArray() | Where-Object { $_.id -eq $ScopeItem.id -or $_.parent_id -eq $ScopeItem.id }) } else { @($workItems.ToArray()) }
    $childCount = @($scopedItems | Where-Object kind -eq 'child-work-item').Count
    $attemptCount = if ($ScopeItem) { @($attempts | Where-Object { $_.work_item_id -eq $ScopeItem.id }).Count } else { @($attempts).Count }
    $runtimeHealthy = $runtimeSources.status -eq 'active'
    $relationHealthy = $relation.status -in @('adaptive','active')
    $runtimeAdjustment = if ($runtimeHealthy) { 5 } else { -8 }
    $relationAdjustment = if ($relationHealthy) { 4 } else { -8 }
    $repeatImpact = if ($attemptCount -ge 3) { 'positive' } else { 'neutral' }
    $baseScore = [Math]::Max(0, [Math]::Min(100, 78 + $runtimeAdjustment + $relationAdjustment - [Math]::Min(20, $attentionCount * 3)))
    $factorList = @(
        [pscustomobject][ordered]@{id='user-effort';label='用户工作量';value='集中展示阶段判断，减少重复比较';impact='positive';evidence='现有工作台已聚合工作项、Attempt、Attention 和保存点。';evidence_kind='derived'}
        [pscustomobject][ordered]@{id='reversibility';label='可逆性';value='短期 projection 试点可回滚';impact='positive';evidence='评估输出只读，真实 mutation 仍需 typed action bridge。';evidence_kind='observed'}
        [pscustomobject][ordered]@{id='repeatability';label='重复收益';value="$attemptCount 次 Attempt / $childCount 个子 Agent，仍需持续样本";impact=$repeatImpact;evidence='重复任务与恢复结果可在后续迭代中重新校准。';evidence_kind=if ($attemptCount -gt 0) {'observed'} else {'unavailable'}}
        [pscustomobject][ordered]@{id='coordination-cost';label='协作成本';value='前后端需共同遵守版本化 projection contract';impact='neutral';evidence='contract 允许未知字段并将缺失 assessment 降级为空。';evidence_kind='derived'}
        [pscustomobject][ordered]@{id='authority-risk';label='权限风险';value='长期结构优化仍需独立架构与人工 gate';impact='negative';evidence='推荐不等于授权，assessment 不扩大 owner、写面或工具权限。';evidence_kind='observed'}
    )
    $stageList = @(
        [pscustomobject][ordered]@{id='short';label='短期优化';window='当前迭代 · 0-2 周';decision='trial';score=[Math]::Max(0,[Math]::Min(100,$baseScore + 10));confidence='high';rationale='优先验证阶段判断是否减少当前工作台的重复决策。';evidence=@('复用现有 projection 与 Attention','只读演示端可快速回滚','不新增控制器');evidence_kind='derived';basis='当前 Work Item、Attempt、Attention 与 runtime evidence';reversible=$true;owner='codex-task-execution';next_review='完成 3 次真实工作台复核后';gates=@('typed-action-bridge');inherited_from=$null;overrides=@();invalidated_by=@('projection source stale')}
        [pscustomobject][ordered]@{id='medium';label='中期优化';window='1-3 个月';decision='review';score=[Math]::Max(0,[Math]::Min(100,$baseScore));confidence='medium';rationale='以真实任务、失败恢复和 owner 路由数据校准因素权重。';evidence=@('需要后端 schema 对齐','需要 CDP 多视口回归','需要观察真实桥接结果');evidence_kind='derived';basis='重复 Attempt、子 Agent 返回和验证结果';reversible=$true;owner='codex-self-evolution';next_review='累计 10 个可比较任务样本后';gates=@('experience-capture','human-review');inherited_from=if ($ScopeItem -and $ScopeItem.parent_id) {$ScopeItem.parent_id} else {$null};overrides=@();invalidated_by=@('insufficient comparable samples')}
        [pscustomobject][ordered]@{id='long';label='长期优化';window='3-12 个月';decision='defer';score=[Math]::Max(0,[Math]::Min(100,$baseScore - 14));confidence='low';rationale='跨项目证据稳定前，不把阶段判断升级为全局结构规则。';evidence=@('需要跨项目复用证据','需要失效条件与回滚记录','不得绕过 architecture iteration gate');evidence_kind='derived';basis='跨项目复用、回滚与结构 gate 尚未完成';reversible=$false;owner='codex-architecture-iteration';next_review='完成一次完整全局迭代后';gates=@('architecture-iteration','human-review','rollback');inherited_from=if ($ScopeItem -and $ScopeItem.parent_id) {$ScopeItem.parent_id} else {$null};overrides=@();invalidated_by=@('missing cross-project evidence')}
    )
    $gateOwners = @{
        'typed-action-bridge'    = [pscustomobject]@{ owner = 'global-experience-agent'; timing = 'pre'; blocking = $true }
        'experience-capture'     = [pscustomobject]@{ owner = 'codex-experience-capture'; timing = 'post'; blocking = $false }
        'human-review'           = [pscustomobject]@{ owner = 'human'; timing = 'pre'; blocking = $true }
        'architecture-iteration' = [pscustomobject]@{ owner = 'codex-architecture-iteration'; timing = 'pre'; blocking = $true }
        'rollback'               = [pscustomobject]@{ owner = 'codex-git-operations'; timing = 'post'; blocking = $false }
    }
    $reviewDays = @{ short = 14; medium = 90; long = 365 }
    $assessmentNow = [DateTime]::UtcNow
    $stageList = @($stageList | ForEach-Object {
            $stage = $_
            $gateRows = @($stage.gates | ForEach-Object {
                    $gateId = [string]$_
                    $meta = if ($gateOwners.ContainsKey($gateId)) { $gateOwners[$gateId] } else { [pscustomobject]@{ owner = 'unknown'; timing = 'pre'; blocking = $true } }
                    [pscustomobject][ordered]@{ id = $gateId; owner = $meta.owner; timing = $meta.timing; blocking = [bool]$meta.blocking }
                })
            $refs = @($stage.evidence)
            $basisKind = [string]$stage.evidence_kind
            if ([string]::IsNullOrWhiteSpace($basisKind)) { $basisKind = 'unavailable' }
            $stage | Add-Member -NotePropertyName basis_detail -NotePropertyValue ([pscustomobject][ordered]@{
                    evidence_kind = $basisKind
                    refs          = $refs
                    observed_at   = $assessmentNow.ToString('o')
                    note          = [string]$stage.basis
                }) -Force
            $stage | Add-Member -NotePropertyName gates_detail -NotePropertyValue $gateRows -Force
            $days = if ($reviewDays.ContainsKey([string]$stage.id)) { [int]$reviewDays[[string]$stage.id] } else { 30 }
            $stage | Add-Member -NotePropertyName next_review_at -NotePropertyValue $assessmentNow.AddDays($days).ToString('o') -Force
            $stage
        })

    [pscustomobject][ordered]@{
        status = 'available'
        recommendation = '先做短期可逆试点；中期用重复任务证据复核；长期结构调整必须单独过架构与人工确认边界。'
        overall_score = $baseScore
        confidence = if ($runtimeHealthy -and $relationHealthy) {'medium'} else {'low'}
        factors = $factorList
        stages = $stageList
        aggregate = New-AssessmentAggregate $stageList
        extension_points = @('可插拔权重策略：用户工作量、收益、风险、可逆性、证据新鲜度','可插拔阶段窗口：按项目类型覆盖默认时间范围','可插拔评估器：规则、统计或模型辅助，但输出必须带证据与置信度','可插拔决策出口：试点、采纳、延后、拒绝、人工复核')
        extension_descriptors = @(
            [pscustomobject][ordered]@{id='weight-strategy';provider='codex-self-evolution';input=@('factors','resource_evidence');output=@('bounded weights');status='available';evidence=@('config/agent-optimization-assessment-contract.json');cost_class='low';authority_boundary='evidence and recommendation only'},
            [pscustomobject][ordered]@{id='evidence-provider';provider='agent-relation-snapshot';input=@('relation','child_state','resource_evidence');output=@('redacted evidence references');status=if ($relationHealthy) {'available'} else {'degraded'};evidence=@('agent/40-runtime/Get-AgentRelationSnapshot.ps1');cost_class='low';authority_boundary='no owner or authority expansion'},
            [pscustomobject][ordered]@{id='decision-policy';provider='codex-architecture-iteration';input=@('stages','gates','evidence_summary');output=@('trial/adopt/defer/reject/review');status='available';evidence=@('config/agent-structural-optimization-policy.json');cost_class='medium';authority_boundary='long-term decision requires independent gate'}
        )
        scope = [pscustomobject][ordered]@{kind=if ($ScopeItem) {$ScopeItem.kind} else {'workspace'};work_item_id=if ($ScopeItem) {[string]$ScopeItem.id} else {$null};parent_work_item_id=if ($ScopeItem) {[string]$ScopeItem.parent_id} else {$null};agent_id=if ($ScopeItem) {[string]$ScopeItem.agent_id} else {'global-experience-agent'}}
        evidence_summary = [pscustomobject][ordered]@{work_items=$scopedItems.Count;attempts=$attemptCount;child_agents=$childCount;attention_items=$attentionCount;runtime_status=$runtimeSources.status;relation_status=$relation.status}
        provenance = [pscustomobject][ordered]@{source='agent-collaboration-workspace projection';source_schema_version=[int]$optimizationContract.schema_version;contract_digest=$optimizationContractDigest;state_digest=Get-AgentFileSha256 $statePath;generated_at=[DateTime]::UtcNow.ToString('o');redaction='allowlisted fields only'}
        generated_at = [DateTime]::UtcNow.ToString('o')
        contract = [ordered]@{name=$optimizationContract.canonical_term;version=[string]$optimizationContract.schema_version;source='config/agent-optimization-assessment-contract.json';digest=$optimizationContractDigest}
    }
}
$optimizationAssessment = New-OptimizationAssessment

function Get-SummaryStatusLabel([string]$Status) {
    switch ($Status) {
        'completed' { return '已完成' }
        'review' { return '待复核' }
        'attention' { return '需要关注' }
        'in_progress' { return '进行中' }
        'ready' { return '待开始' }
        'cancelled' { return '已取消' }
        default { return '待规划' }
    }
}

function Get-SummaryProgressPercent([string]$Status) {
    switch ($Status) {
        'completed' { return 100 }
        'review' { return 80 }
        'in_progress' { return 55 }
        'attention' { return 40 }
        'ready' { return 25 }
        'cancelled' { return 100 }
        default { return 10 }
    }
}

function Get-SummaryStage([string]$Status, [bool]$HasBlockers) {
    if ($HasBlockers -or $Status -in @('attention','failed')) {
        return [pscustomobject][ordered]@{id='recovery';label='阻塞与恢复';detail='正在确认阻塞原因、恢复边界与继续条件。';next_transition='解除阻塞后返回执行与验证'}
    }
    switch ($Status) {
        'completed' { return [pscustomobject][ordered]@{id='completed';label='完成沉淀';detail='结果已完成，当前重点是保留证据与可恢复上下文。';next_transition='等待新的明确任务或复用请求'} }
        'review' { return [pscustomobject][ordered]@{id='review';label='验收复核';detail='正在核对验收标准、输出证据与保存点状态。';next_transition='复核通过后进入完成沉淀'} }
        'in_progress' { return [pscustomobject][ordered]@{id='execution';label='执行与验证';detail='正在执行当前工作并用运行结果验证预期行为。';next_transition='证据充分后进入验收复核'} }
        'ready' { return [pscustomobject][ordered]@{id='planning';label='任务规划';detail='正在明确目标、边界、资源和下一项可执行动作。';next_transition='计划明确后进入执行与验证'} }
        'cancelled' { return [pscustomobject][ordered]@{id='cancelled';label='已停止';detail='任务已停止，保留已有状态与恢复边界。';next_transition='获得新的明确授权后再恢复'} }
        default { return [pscustomobject][ordered]@{id='planning';label='任务规划';detail='正在收集足够信息以确定当前执行阶段。';next_transition='阶段证据明确后进入对应流程'} }
    }
}

function Get-SummaryRound([object]$Item) {
    $current = [int](Get-Optional $Item 'attempt_count' 0)
    if ($Item.kind -eq 'root-work-item') { $current = [int](Get-Optional $state 'turn_count' $current) }
    if ($current -lt 1) { $current = 1 }
    $total = $null
    foreach ($field in @('total_turns','planned_turn_count','max_turns','expected_turns')) {
        $candidate = Get-Optional $state $field $null
        if ($null -ne $candidate -and [int]$candidate -ge $current) { $total = [int]$candidate; break }
    }
    $known = $null -ne $total
    $display = if ($known) { "第 $current/$total 轮" } else { "第 $current 轮 · 总轮次待确定" }
    return [pscustomobject][ordered]@{current=$current;total=$total;display=$display;known=$known}
}

function Get-SummaryResources {
    $measurement = Get-Optional $resourceEvidence 'measurement' $null
    if (-not $measurement) {
        return [pscustomobject][ordered]@{status=[string]$resourceEvidence.status;source=$resourceEvidence.source;time=$null;tokens=$null;memory=$null;storage=$null}
    }
    $tokenMeasurement = Get-Optional $measurement 'tokens' $null
    $tokenTotals = if ($tokenMeasurement) { Get-Optional $tokenMeasurement 'total_tokens' $null } else { $null }
    return [pscustomobject][ordered]@{
        status = [string]$resourceEvidence.status
        source = [string]$resourceEvidence.source
        time = Get-Optional $measurement 'time' $null
        tokens = if ($tokenMeasurement) { [pscustomobject][ordered]@{status=[string](Get-Optional $tokenMeasurement 'status' 'not-available');source=[string](Get-Optional $tokenMeasurement 'source' '');input_tokens=Get-Optional $tokenTotals 'input_tokens' $null;output_tokens=Get-Optional $tokenTotals 'output_tokens' $null;total_tokens=Get-Optional $tokenTotals 'total_tokens' $null;cache_hit_tokens=Get-Optional $tokenTotals 'cache_hit_tokens' $null} } else { $null }
        memory = Get-Optional $measurement 'memory' $null
        storage = Get-Optional $measurement 'storage' $null
    }
}

function Convert-SummaryEvent([object]$Event) {
    $type = [string](Get-Optional $Event 'type' 'unknown')
    $data = Get-Optional $Event 'data' ([pscustomobject]@{})
    $operation = [string](Get-Optional $data 'operation' '')
    $status = [string](Get-Optional $data 'status' '')
    $statusSuffix = if ($status) { "（$status）" } else { '' }
    $label = switch ($type) {
        'turn_started' { if ($operation) { "开始执行 $operation" } else { '开始新一轮执行' } }
        'turn_finished' { if ($operation) { "完成 $operation$statusSuffix" } else { '完成一轮执行' } }
        'save_point_committed' { '提交了一个保存点' }
        'child_delegated' { '委派了一个子 Agent' }
        'child_completed' { '子 Agent 返回了结果' }
        'child_joined' { '已处理子 Agent 合并结果' }
        'tool_gate_requested' { '请求了一项工具权限判断' }
        'interface_access_authorized' { '完成了一次接口权限判断' }
        default { if ($operation) { "$type · $operation" } else { $type } }
    }
    return [pscustomobject][ordered]@{type=$type;timestamp=[string](Get-Optional $Event 'timestamp' '');summary=$label}
}

# Load once, only for an explicitly scoped, local evidence projection.
$taskOutcomes = @()
if ($TaskEvidencePath -or $TaskEvidenceProject -or $TaskEvidenceRoot) {
    if (-not $TaskEvidenceProject -or -not $TaskEvidencePath) { throw 'Task evidence needs an explicit project and receipt path.' }
    $provider = 'skills/codex-task-execution/scripts/task_outcomes.py'
    if ($taskSummaryContract.acceptance_evidence.provider -cne $provider) { throw 'Unexpected acceptance provider.' }
    $receipt = (Resolve-Path -LiteralPath $TaskEvidencePath).Path
    $evidenceArgs = @($receipt)
    if ($TaskEvidenceRoot) {
        $base = (Resolve-Path -LiteralPath $TaskEvidenceRoot).Path
        if (-not (Test-Path -LiteralPath $base -PathType Container)) { throw 'Task evidence requires a directory.' }
        $evidenceArgs += @('--root', $base)
    }
    $resultJson = & python -I -B -X utf8 (Join-Path $root $provider) @evidenceArgs
    if ($LASTEXITCODE -ne 0) { throw 'Invalid task evidence. The projection cannot infer acceptance.' }
    $taskOutcomes = @(($resultJson | ConvertFrom-Json).work_items | Where-Object {
        $_.current -and $_.project_id -ceq $TaskEvidenceProject
    })
    if ($taskOutcomes.Count -eq 0) { throw 'Evidence does not contain the selected project.' }
}

function Get-TaskAcceptance([object]$Item) {
    $items = @($Item.acceptance_criteria | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object {
        [pscustomobject]@{text=[string]$_;status='unverified'}
    })
    $fallback = [pscustomobject][ordered]@{
        status=if ($items.Count) { 'unverified' } else { 'not-available' }
        total=$items.Count;completed=0;pending=$items.Count;items=$items
    }
    $matchesForItem = @($taskOutcomes | Where-Object { $_.work_item_id -ceq $Item.id })
    if ($matchesForItem.Count -ne 1 -or -not $items.Count) { return $fallback }
    $record = $matchesForItem[0]
    if (-not $acceptanceSources.ContainsKey($Item.id)) { return $fallback }
    $original = $acceptanceSources[$Item.id]
    # A receipt may fill absent legacy metadata. It cannot override explicit newer requirements.
    foreach ($field in 'project_id','requirement_version','deliverable_version','scope_sha256') {
        if ($original.PSObject.Properties.Name -contains $field -and
            ([string]::IsNullOrWhiteSpace([string]$original.$field) -or [string]$original.$field -cne [string]$record.$field)) {
            return $fallback
        }
    }
    $acceptance = $record.acceptance
    if ($acceptance.total -ne $items.Count) { return $fallback }
    $required = @($acceptance.items | Where-Object required)
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $verified = foreach ($itemRule in $items) {
            $digest = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($itemRule.text))).Replace('-','').ToLowerInvariant()
            $rule = @($required | Where-Object { $_.id -ceq $itemRule.text -or $_.id -ceq $digest })
            if ($rule.Count -ne 1 -or -not $seen.Add($rule[0].id)) { return $fallback }
            $rule[0] | Add-Member -NotePropertyName text -NotePropertyValue $itemRule.text -PassThru
        }
    } finally { $sha.Dispose() }
    [pscustomobject][ordered]@{
        status=$acceptance.status;total=$acceptance.total;completed=$acceptance.completed;pending=$acceptance.pending
        items=@($verified);requirement_version=$record.requirement_version;deliverable_version=$record.deliverable_version
        attempts=@($record.attempts).Count;retries=$record.retries;scope_sha256=$record.scope_sha256
    }
}

function New-AgentTaskSummary([object]$Item) {
    $itemId = [string](Get-Optional $Item 'id' '')
    $itemStatus = [string](Get-Optional $Item 'status' (Get-Optional $Item 'workflow_status' 'backlog'))
    $itemAttempts = @($attempts | Where-Object { $_.work_item_id -eq $itemId -or $Item.kind -eq 'root-work-item' })
    $completedAttempts = @($itemAttempts | Where-Object execution_state -eq 'completed').Count
    $runningAttempt = @($itemAttempts | Where-Object execution_state -eq 'running' | Select-Object -Last 1)[0]
    $runningOperation = if ($runningAttempt -and -not [string]::IsNullOrWhiteSpace([string]$runningAttempt.operation)) { [string]$runningAttempt.operation } else { '当前轮次' }
    $itemEvents = @($timeline.ToArray())
    $latestEvent = if ($itemEvents.Count -gt 0) { Convert-SummaryEvent ($itemEvents | Select-Object -Last 1) } else { $null }
    $itemAttention = @($attention.ToArray() | Where-Object { $_.severity -eq 'high' -or ($_.severity -eq 'medium' -and $_.kind -notin @('queued-action','child-lifecycle')) })
    $blockers = @($itemAttention | ForEach-Object { [string]$_.summary } | Select-Object -First 5)
    $risks = @($attention.ToArray() | Where-Object severity -eq 'low' | ForEach-Object { [string]$_.summary } | Select-Object -First 5)
    if ($runtimeSources.status -eq 'degraded' -and $risks.Count -lt 5) { $risks += '运行源存在降级，恢复时需要保留原生 Codex fallback。' }
    if ($relation.status -notin @('adaptive','active') -and $risks.Count -lt 5) { $risks += 'Agent Relation Snapshot 未处于健康状态。' }
    $nextActions = New-Object System.Collections.Generic.List[string]
    if ($blockers.Count -gt 0) { [void]$nextActions.Add('先处理当前阻塞项，再继续任务。') }
    if ($runningAttempt) { [void]$nextActions.Add("等待当前执行尝试完成：$runningOperation") }
    elseif ($itemStatus -in @('ready','in_progress','attention')) { [void]$nextActions.Add('继续当前工作项并记录下一次有效执行结果。') }
    if ($itemStatus -eq 'review' -or $itemStatus -eq 'completed') { [void]$nextActions.Add('由责任人复核验收证据并确认保存点状态。') }
    if ($nextActions.Count -eq 0) { [void]$nextActions.Add('补充任务证据或明确下一次授权动作。') }
    $outputList = New-Object System.Collections.Generic.List[string]
    if ($latestEvent -and $latestEvent.type -in @('save_point_committed','child_completed','child_joined')) { [void]$outputList.Add($latestEvent.summary) }
    if ($Item.merge_status -and $Item.merge_status -ne 'none') { [void]$outputList.Add("保存点状态：$($Item.merge_status)") }
    if ($outputList.Count -eq 0) { [void]$outputList.Add('当前 projection 尚未记录可展示产出。') }
    $acceptance = Get-TaskAcceptance $Item
    $focus = if ($blockers.Count -gt 0) { '处理阻塞与恢复边界' } elseif ($runningAttempt) { "跟踪执行：$runningOperation" } elseif ($itemStatus -eq 'review') { '复核验收证据与保存点' } elseif ($itemStatus -eq 'completed') { '保留完成证据并等待后续引用' } else { [string](Get-Optional $Item 'title' '明确任务目标') }
    $round = Get-SummaryRound $Item
    $stage = Get-SummaryStage $itemStatus ($blockers.Count -gt 0)
    return [pscustomobject][ordered]@{
        work_item_id = $itemId
        title = [string](Get-Optional $Item 'title' '未命名工作项')
        goal = [string](Get-Optional $Item 'title' '未明确任务目标')
        status = [pscustomobject][ordered]@{id=$itemStatus;label=(Get-SummaryStatusLabel $itemStatus)}
        progress = [pscustomobject][ordered]@{phase=$phase;percent=(Get-SummaryProgressPercent $itemStatus);attempts_completed=$completedAttempts;attempts_total=$itemAttempts.Count;save_point_status=if ($savePoint) { if ([bool](Get-Optional $savePoint 'accepted' $false)) { 'accepted' } else { 'pending' } } else { 'not-available' }}
        round = $round
        stage = $stage
        resources = Get-SummaryResources
        current_focus = $focus
        latest_activity = $latestEvent
        key_decisions = @($itemEvents | Where-Object type -in @('interface_access_authorized','tool_gate_requested','save_point_committed','child_joined') | ForEach-Object { (Convert-SummaryEvent $_).summary } | Select-Object -Last 5)
        blockers = $blockers
        risks = $risks
        next_actions = @($nextActions.ToArray())
        outputs = @($outputList.ToArray())
        acceptance = $acceptance
        provenance = [pscustomobject][ordered]@{source='agent-collaboration-workspace projection';generated_at=[DateTime]::UtcNow.ToString('o');projection_schema_version=3;contract_version=[int]$taskSummaryContract.schema_version}
        authority_boundary = '只读展示与恢复辅助；下一步不会自动执行，也不会扩大 Agent、Owner、写面或工具权限。'
    }
}

function New-PlanningGraph([object]$Item, [string]$CurrentStageId, [string]$Owner, [object[]]$Milestones = @()) {
    $itemId = [string](Get-Optional $Item 'id' '')
    $status = [string](Get-Optional $Item 'status' 'ready')
    $nodeStatus = if ($status -in @('completed','review')) { 'completed' } elseif ($status -in @('in_progress','attention')) { 'in_progress' } else { 'ready' }
    $scopeId = "${itemId}-scope"
    $planId = "${itemId}-plan"
    $executeId = "${itemId}-execute"
    $reviewId = "${itemId}-review"
    $stageIds = @('scope','plan','execute','review')
    $nodes = New-Object System.Collections.Generic.List[object]
    $nodes.Add([pscustomobject][ordered]@{id=$scopeId;kind='scope';title='明确目标与验收';status=if ($CurrentStageId -eq 'scope') {'in_progress'} elseif ($nodeStatus -eq 'completed') {'completed'} else {'ready'};owner='codex-requirement-authoring';inputs=@([pscustomobject][ordered]@{id='goal';direction='input';label='任务目标';type='goal';required=$true});outputs=@([pscustomobject][ordered]@{id='charter';direction='output';label='任务总纲';type='charter';required=$true});depends_on=@();acceptance=@('目标、范围、非目标和验收标准明确');resource_estimate=[pscustomobject][ordered]@{status='estimate';basis='planning heuristic';time_minutes=$null;tokens=$null};attempt_ref=$null;rerun_policy='projection-only'})
    $nodes.Add([pscustomobject][ordered]@{id=$planId;kind='plan';title='形成方案与依赖';status=if ($CurrentStageId -eq 'plan') {'in_progress'} elseif ($nodeStatus -eq 'completed') {'completed'} else {'ready'};owner=$Owner;inputs=@([pscustomobject][ordered]@{id='charter';direction='input';label='任务总纲';type='charter';required=$true});outputs=@([pscustomobject][ordered]@{id='workflow';direction='output';label='节点工作流';type='workflow';required=$true});depends_on=@($scopeId);acceptance=@('技能、负责人、依赖和资源估计已识别');resource_estimate=[pscustomobject][ordered]@{status='estimate';basis='planning heuristic';time_minutes=$null;tokens=$null};attempt_ref=$null;rerun_policy='projection-only'})
    $previousId = $planId
    $milestoneCount = 0
    foreach ($milestone in @($Milestones)) {
        if ($null -eq $milestone) { continue }
        $milestoneId = [string](Get-Optional $milestone 'id' '')
        if ([string]::IsNullOrWhiteSpace($milestoneId)) { continue }
        $suffix = $milestoneId
        $prefix = $itemId + '-'
        if ($suffix.StartsWith($prefix)) { $suffix = $suffix.Substring($prefix.Length) }
        if ($stageIds -contains $suffix) { continue }
        $milestoneCount++
        $milestoneNodeId = "${itemId}-milestone-${suffix}"
        $milestoneStatus = [string](Get-Optional $milestone 'status' 'ready')
        if ($milestoneStatus -notin @('ready','in_progress','completed','blocked','failed','cancelled')) { $milestoneStatus = 'ready' }
        $nodes.Add([pscustomobject][ordered]@{
            id = $milestoneNodeId
            kind = 'milestone'
            title = [string](Get-Optional $milestone 'title' $suffix)
            status = $milestoneStatus
            owner = [string](Get-Optional $milestone 'owner' $Owner)
            inputs = @([pscustomobject][ordered]@{id='previous';direction='input';label='前置节点';type='workflow';required=$true})
            outputs = @([pscustomobject][ordered]@{id='checkpoint';direction='output';label='阶段检查点';type='checkpoint';required=$true})
            depends_on = @($previousId)
            acceptance = @([string](Get-Optional $milestone 'checkpoint' '阶段检查点已记录'))
            resource_estimate = [pscustomobject][ordered]@{status='estimate';basis='milestone derivation; not an observed measurement';time_minutes=$null;tokens=$null}
            attempt_ref = $null
            rerun_policy = 'bounded-local'
        })
        $previousId = $milestoneNodeId
    }
    $nodes.Add([pscustomobject][ordered]@{id=$executeId;kind='execute';title='执行并验证';status=if ($CurrentStageId -eq 'execute') {'in_progress'} elseif ($nodeStatus -eq 'completed') {'completed'} else {'ready'};owner=$Owner;inputs=@([pscustomobject][ordered]@{id='workflow';direction='input';label='节点工作流';type='workflow';required=$true});outputs=@([pscustomobject][ordered]@{id='evidence';direction='output';label='验证证据';type='evidence';required=$true});depends_on=@($previousId);acceptance=@('每个阶段有退出证据');resource_estimate=[pscustomobject][ordered]@{status='estimate';basis='observed values supplied after execution';time_minutes=$null;tokens=$null};attempt_ref=if ($Item.attempt_count -gt 0) { "${itemId}-attempts" } else { $null };rerun_policy='gate-required'})
    $nodes.Add([pscustomobject][ordered]@{id=$reviewId;kind='review';title='复核、保存与沉淀';status=if ($CurrentStageId -eq 'review') {'in_progress'} elseif ($nodeStatus -eq 'completed') {'completed'} else {'ready'};owner='codex-experience-capture';inputs=@([pscustomobject][ordered]@{id='evidence';direction='input';label='验证证据';type='evidence';required=$true});outputs=@([pscustomobject][ordered]@{id='save-point';direction='output';label='保存点与经验';type='save-point';required=$true});depends_on=@($executeId);acceptance=@('验收、保存点、回滚边界和经验记录完成');resource_estimate=[pscustomobject][ordered]@{status='estimate';basis='planning heuristic';time_minutes=$null;tokens=$null};attempt_ref=$null;rerun_policy='no-auto-rerun'})
    $ports = New-Object System.Collections.Generic.List[object]
    foreach ($node in $nodes) {
        foreach ($port in @($node.inputs)) { $ports.Add([pscustomobject][ordered]@{id=($node.id + ':' + $port.id);port_id=[string]$port.id;node_id=[string]$node.id;direction='input';label=[string]$port.label;type=[string]$port.type;required=[bool]$port.required}) }
        foreach ($port in @($node.outputs)) { $ports.Add([pscustomobject][ordered]@{id=($node.id + ':' + $port.id);port_id=[string]$port.id;node_id=[string]$node.id;direction='output';label=[string]$port.label;type=[string]$port.type;required=[bool]$port.required}) }
    }
    $edges = New-Object System.Collections.Generic.List[object]
    $edges.Add([pscustomobject][ordered]@{id="${itemId}-edge-scope-plan";from=($scopeId + ':charter');to=($planId + ':charter');kind='dependency';status='ready'})
    $chain = @($planId) + @($nodes | Where-Object { $_.kind -eq 'milestone' } | ForEach-Object { $_.id }) + @($executeId)
    for ($i = 0; $i -lt ($chain.Count - 1); $i++) {
        $fromNode = [string]$chain[$i]
        $toNode = [string]$chain[$i + 1]
        $fromPort = if ($fromNode -eq $planId) { 'workflow' } elseif ($fromNode -eq $executeId) { 'evidence' } else { 'checkpoint' }
        $toPort = if ($toNode -eq $executeId) { 'workflow' } else { 'previous' }
        $edges.Add([pscustomobject][ordered]@{id=("${itemId}-edge-chain-" + ($i + 1));from=($fromNode + ':' + $fromPort);to=($toNode + ':' + $toPort);kind='dependency';status='ready'})
    }
    $edges.Add([pscustomobject][ordered]@{id="${itemId}-edge-execute-review";from=($executeId + ':evidence');to=($reviewId + ':evidence');kind='evidence';status='ready'})
    $groups = @([pscustomobject][ordered]@{id="${itemId}-core";label='核心任务流程';node_ids=@($nodes | ForEach-Object { $_.id });reusable=$true;source='agent-work-item-planning projection'})
    [pscustomobject][ordered]@{
        version = [int]$planningContract.schema_version
        nodes = $nodes.ToArray()
        ports = $ports.ToArray()
        edges = $edges.ToArray()
        groups = $groups
        current_node = "${itemId}-${CurrentStageId}"
        layout = [pscustomobject][ordered]@{type='flow';direction='left-to-right';renderer='shell-owned';zoom=1}
        derivation = [pscustomobject][ordered]@{milestone_source='plan.milestones';extra_milestone_count=$milestoneCount;stage_node_ids=@($scopeId,$planId,$executeId,$reviewId);projection_only=$true}
        provenance = [pscustomobject][ordered]@{source='agent-collaboration-workspace projection';contract_version=[int]$planningContract.schema_version;contract_digest=$planningContractDigest;projection_only=$true}
    }
}

function New-WorkItemPlanning([object]$Item) {
    $itemId = [string](Get-Optional $Item 'id' '')
    $title = [string](Get-Optional $Item 'title' '未命名工作项')
    $owner = [string](Get-Optional $Item 'agent_id' 'global-experience-agent')
    $itemStatus = [string](Get-Optional $Item 'status' 'ready')
    $criteria = @((Get-Optional $Item 'acceptance_criteria' @()) | ForEach-Object { [string]$_ } | Where-Object { $_ })
    $ownerSkill = switch -Regex ($owner) {
        'codex-workflow-design' { 'codex-workflow-design'; break }
        'codex-requirement-authoring' { 'codex-requirement-authoring'; break }
        'codex-error-feedback' { 'codex-error-feedback'; break }
        'codex-experience-capture' { 'codex-experience-capture'; break }
        'codex-knowledge-system' { 'codex-knowledge-system'; break }
        'codex-runtime-environments' { 'codex-runtime-environments'; break }
        default { 'codex-task-execution' }
    }
    $skillLabel = switch ($ownerSkill) {
        'codex-workflow-design' { '工作流设计' }
        'codex-requirement-authoring' { '需求与验收编排' }
        'codex-error-feedback' { '错误反馈与修复' }
        'codex-experience-capture' { '经验捕获' }
        'codex-knowledge-system' { '知识系统' }
        'codex-runtime-environments' { '运行时环境' }
        default { '任务执行与验证' }
    }
    $planningOwner = if ($owner -eq 'global-experience-agent') { 'codex-self-evolution' } else { $owner }
    $storedPlan = @($taskPlanStore.planned_work_items | Where-Object { [string](Get-Optional $_ 'work_item_id' '') -eq $itemId }) | Select-Object -Last 1
    $authoredCandidates = @()
    if ($storedPlan) { $authoredCandidates += (Get-Optional $storedPlan 'planning' $null) }
    $authoredCandidates += (Get-Optional $Item 'planning' $null)
    if ($Item.PSObject.Properties['authored_plan']) { $authoredCandidates += $Item.authored_plan }
    $authoredPlan = $null
    foreach ($candidate in $authoredCandidates) {
        if ($null -eq $candidate) { continue }
        $candidateVersion = Get-Optional $candidate 'schema_version' 0
        if ($candidateVersion -is [string]) { [int]::TryParse([string]$candidateVersion, [ref]$candidateVersion) | Out-Null }
        if ([int]$candidateVersion -lt 2) { continue }
        if ($null -eq (Get-Optional $candidate 'plan' $null)) { continue }
        $authoredPlan = $candidate
        break
    }
    $authoredCharter = $null
    $authoredMilestones = @()
    if ($null -ne $authoredPlan) {
        $authoredPlanBody = Get-Optional $authoredPlan 'plan' $null
        $authoredCharter = Get-Optional $authoredPlanBody 'charter' $null
        $authoredMilestones = @(@((Get-Optional $authoredPlanBody 'milestones' @())) | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string](Get-Optional $_ 'id' '')) } | ForEach-Object {
            [pscustomobject][ordered]@{
                id = [string](Get-Optional $_ 'id' '')
                title = [string](Get-Optional $_ 'title' ([string](Get-Optional $_ 'id' 'milestone')))
                status = [string](Get-Optional $_ 'status' 'ready')
                owner = [string](Get-Optional $_ 'owner' $owner)
                depends_on = @((Get-Optional $_ 'depends_on' @()))
                checkpoint = [string](Get-Optional $_ 'checkpoint' '阶段检查点已记录')
            }
        })
    }
    $planningSource = if ($authoredMilestones.Count -gt 0) { 'authored-plan-store' } else { 'synthesised-from-work-item' }
    $status = if ($authoredMilestones.Count -gt 0) { 'planned-authored' } elseif ($storedPlan -or $criteria.Count -gt 0) { 'planned' } else { 'partial' }
    $stageStatus = if ($itemStatus -in @('completed','review')) { 'completed' } elseif ($itemStatus -in @('in_progress','attention')) { 'in_progress' } else { 'ready' }
    $noDependencies = @()
    $relatedItems = @()
    if ($Item.parent_id) { $relatedItems = @([string]$Item.parent_id) }
    $synthesisedMilestones = @(
        [pscustomobject][ordered]@{id="${itemId}-scope";title='明确目标、范围与验收';status=if ($criteria.Count -gt 0) {'completed'} else {'ready'};owner='codex-requirement-authoring';depends_on=$noDependencies;checkpoint='验收标准可逐项核对'},
        [pscustomobject][ordered]@{id="${itemId}-plan";title='形成任务方案与依赖';status=$stageStatus;owner=$planningOwner;depends_on=@("${itemId}-scope");checkpoint='方案、前置条件和资源估计已记录'},
        [pscustomobject][ordered]@{id="${itemId}-execute";title='按阶段执行并验证';status=if ($itemStatus -eq 'completed') {'completed'} elseif ($itemStatus -eq 'in_progress') {'in_progress'} else {'ready'};owner=$owner;depends_on=@("${itemId}-plan");checkpoint='每个阶段有退出证据'},
        [pscustomobject][ordered]@{id="${itemId}-review";title='复核、保存与经验沉淀';status=if ($itemStatus -eq 'completed') {'completed'} elseif ($itemStatus -eq 'review') {'in_progress'} else {'ready'};owner='codex-experience-capture';depends_on=@("${itemId}-execute");checkpoint='保存点、回滚边界和经验记录已确认'}
    )
    $milestones = if ($authoredMilestones.Count -gt 0) { $authoredMilestones } else { $synthesisedMilestones }
    $stages = @(
        [pscustomobject][ordered]@{id='scope';label='目标与范围';status=$milestones[0].status;owner='codex-requirement-authoring';exit_criteria='目标、非目标和验收标准明确'},
        [pscustomobject][ordered]@{id='plan';label='方案与依赖';status=$milestones[1].status;owner=$planningOwner;exit_criteria='技能、负责人、资源和前置任务已识别'},
        [pscustomobject][ordered]@{id='execute';label='执行与验证';status=$milestones[2].status;owner=$owner;exit_criteria='窄范围验证通过并留下可读证据'},
        [pscustomobject][ordered]@{id='review';label='复核与沉淀';status=$milestones[3].status;owner='codex-experience-capture';exit_criteria='验收、保存点与回滚边界完成'}
    )
    $currentStage = @($stages | Where-Object status -eq 'in_progress' | Select-Object -First 1)
    if ($currentStage.Count -eq 0) { $currentStage = @($stages | Where-Object status -eq 'ready' | Select-Object -First 1) }
    $currentStageId = if ($currentStage.Count -gt 0) { [string]$currentStage[0].id } else { 'scope' }
    $charterGoal = if ($authoredCharter) { [string](Get-Optional $authoredCharter 'goal' $title) } else { $title }
    $charterScope = if ($authoredCharter) { @((Get-Optional $authoredCharter 'scope' @('当前工作项及其受控子任务')) | ForEach-Object { [string]$_ }) } else { @('当前工作项及其受控子任务') }
    $charterNonGoals = if ($authoredCharter) { @((Get-Optional $authoredCharter 'non_goals' @()) | ForEach-Object { [string]$_ }) } else { @('不直接修改 Global Experience Agent durable state','不自动执行 next_actions 或推荐') }
    $charterAcceptance = if ($authoredCharter -and @((Get-Optional $authoredCharter 'acceptance' @())).Count -gt 0) { @((Get-Optional $authoredCharter 'acceptance' @()) | ForEach-Object { [string]$_ }) } else { $criteria }

    $ownerCapability = $null
    if ($null -ne $ownerConnectionsPayload) {
        $ownerCapability = @($ownerConnectionsPayload.owners | Where-Object { [string](Get-Optional $_ 'owner' '') -eq $owner }) | Select-Object -First 1
    }
    $ownerTriggers = @()
    $ownerNonTriggers = @()
    if ($ownerCapability) {
        $ownerTriggers = @($ownerCapability.triggers)
        $ownerNonTriggers = @((Get-Optional (Get-Optional $ownerCapability 'capability' $null) 'non_triggers' @()))
    }
    $titleText = $title.ToLowerInvariant()
    $matchedTriggers = @($ownerTriggers | Where-Object {
        $triggerText = [string]$_
        $hit = $false
        foreach ($phrase in @($triggerText -split '[\s/,]+')) {
            if ($phrase.Length -ge 4 -and $titleText.Contains($phrase.ToLowerInvariant())) { $hit = $true; break }
        }
        if (-not $hit -and $triggerText.Length -ge 4 -and $titleText.Contains($triggerText.ToLowerInvariant())) { $hit = $true }
        $hit
    })
    $ownerRationale = [pscustomobject][ordered]@{
        owner = $owner
        source = 'config/agent-owner-connections.json#capability'
        triggers = @($ownerTriggers)
        non_triggers_checked = @($ownerNonTriggers)
        matched_triggers = @($matchedTriggers)
        basis = 'configured owner trigger surface with keyword overlap against the work item title; not an execution decision'
        evidence_kind = 'derived'
        confidence = if ($matchedTriggers.Count -gt 0) { 'high' } else { 'low' }
    }
    $artifacts = @()
    $authoredArtifacts = @((Get-Optional (Get-Optional $authoredPlan 'plan' $null) 'artifacts' @()))
    foreach ($artifactEntry in $authoredArtifacts) {
        if ($null -eq $artifactEntry) { continue }
        if ($artifactEntry -is [string]) {
            $artifacts += [pscustomobject][ordered]@{name=[string]$artifactEntry;kind='authored-reference';source='plan.artifacts'}
        } else {
            $artifacts += [pscustomobject][ordered]@{name=[string](Get-Optional $artifactEntry 'name' '');kind=[string](Get-Optional $artifactEntry 'kind' 'authored-reference');source='plan.artifacts'}
        }
    }
    $parentWorkItemId = [string](Get-Optional $Item 'parent_id' '')
    $inheritance = $null
    if (-not [string]::IsNullOrWhiteSpace($parentWorkItemId)) {
        $parentWorkItem = @($workItems.ToArray() | Where-Object { [string]$_.id -eq $parentWorkItemId }) | Select-Object -First 1
        $inheritedStage = ''
        if ($parentWorkItem -and $parentWorkItem.PSObject.Properties['optimization_assessment'] -and $parentWorkItem.optimization_assessment) {
            $inheritedStage = [string](Get-Optional (Get-Optional $parentWorkItem.optimization_assessment 'scope' $null) 'stage' '')
        }
        $inheritance = [pscustomobject][ordered]@{
            parent_work_item_id = $parentWorkItemId
            inherited_stage = $inheritedStage
            inherited_stage_source = if ($parentWorkItem) { 'parent-work-item' } else { 'parent-not-yet-projected' }
            basis = 'inherited'
            evidence_kind = 'inherited'
            overrides = @()
            invalidated_by = @()
            inherited_at = [DateTime]::UtcNow.ToString('o')
        }
    }
    return [pscustomobject][ordered]@{
        status=$status
        charter=[pscustomobject][ordered]@{goal=$charterGoal;scope=$charterScope;non_goals=$charterNonGoals;acceptance=$charterAcceptance}
        plan=[pscustomobject][ordered]@{summary=('围绕 {0} 按目标、方案、执行、复核四阶段推进。' -f $title);milestones=$milestones;checkpoints=@('方案确认前检查依赖与权限','执行阶段检查窄范围证据','完成前检查验收与保存点');rollback='规划投影可删除或重建；真实任务状态只能通过 typed action bridge 回滚或归档。'}
        workflow=[pscustomobject][ordered]@{pattern='dependency-aware-task-workflow';current_stage=$currentStageId;stages=$stages;graph=(New-PlanningGraph $Item $currentStageId $owner $milestones);recovery='发生失败、超时或宿主中断时保留当前阶段、审计记录和保存点，再由 Resume/Continue 继续。'}
        dependencies=[pscustomobject][ordered]@{blocked_by=$noDependencies;blocks=$noDependencies;related=$relatedItems}
        skills=@([pscustomobject][ordered]@{id=$ownerSkill;label=$skillLabel;owner=$owner;reason='根据当前工作项负责人和任务阶段投影';status='registered';evidence='config/agent-owner-connections.json'},[pscustomobject][ordered]@{id='codex-workflow-design';label='工作流设计';owner='codex-workflow-design';reason='任务规划需要阶段、依赖、检查点和恢复边界';status='registered';evidence='skills/codex-workflow-design/SKILL.md'})
        resource_estimate=[pscustomobject][ordered]@{status='estimate';basis='projection heuristic; not observed measurement';time_minutes=$null;tokens=$null;memory_mb=$null;storage_mb=$null}
        provenance=[pscustomobject][ordered]@{source='agent-collaboration-workspace projection';generated_at=[DateTime]::UtcNow.ToString('o');contract_version=[int]$planningContract.schema_version;contract_digest=$planningContractDigest;planning_source=$planningSource;evidence=@('work item status','acceptance criteria','owner registry','parent relation','workspace task plan store',$planningSource)}
        owner_rationale=$ownerRationale
        artifacts=@($artifacts)
        inheritance=$inheritance
        authority_boundary='只读任务规划投影；创建、归档、拆解、修改方案和执行工作流必须通过 typed action bridge，并保留审计与恢复边界。'
    }
}

function New-AgentFusionProjectionSnapshot {
    $currentCycle = Get-Optional $phaseProgressState 'current_cycle' ([pscustomobject]@{})
    $planCycle = Get-Optional $phasePlan 'current_cycle' ([pscustomobject]@{})
    $cycleId = [string](Get-Optional $currentCycle 'cycle_id' '')
    $planCycleId = [string](Get-Optional $planCycle 'cycle_id' (Get-Optional $phasePlan 'cycle_id' ''))
    $currentPhase = [string](Get-Optional $currentCycle 'current_phase_id' '')
    $planPhase = [string](Get-Optional $planCycle 'current_phase_id' '')
    $cycleBound = (-not [string]::IsNullOrWhiteSpace($cycleId) -and $cycleId -eq $planCycleId -and $currentPhase -eq $planPhase)

    $summaryInvalid = @($workItems.ToArray() | Where-Object {
        -not $_.summary -or [int](Get-Optional $_.summary.provenance 'contract_version' 0) -ne 2
    })
    $assessmentInvalid = @($workItems.ToArray() | Where-Object {
        $assessment = $_.optimization_assessment
        (-not $assessment) -or ([string]$assessment.contract.version -ne [string]$optimizationContract.schema_version) -or ([string]$assessment.scope.work_item_id -ne [string]$_.id)
    })
    $planningInvalid = @($workItems.ToArray() | Where-Object {
        $planning = $_.planning
        (-not $planning) -or ([int]$planning.provenance.contract_version -ne [int]$planningContract.schema_version) -or (-not $planning.workflow.graph) -or ([bool]$planning.workflow.graph.provenance.projection_only -ne $true)
    })
    $contractParity = ($workItems.Count -gt 0 -and $summaryInvalid.Count -eq 0 -and $assessmentInvalid.Count -eq 0 -and $planningInvalid.Count -eq 0)

    $queues = Get-Optional $state 'queues' ([pscustomobject]@{})
    $nextTurnRows = @((Get-Optional $queues 'nextTurn' @()) | ForEach-Object { [string]$_ })
    $queueTodoIds = @($nextTurnRows | ForEach-Object {
        foreach ($match in [regex]::Matches($_, 'todo_[a-z0-9]+')) { [string]$match.Value }
    })
    $latestQueueTodoId = if ($queueTodoIds.Count -gt 0) { [string]$queueTodoIds[-1] } else { '' }
    $phaseNextTodoId = [string](Get-Optional (Get-Optional $phaseProgressState 'next_phase' ([pscustomobject]@{})) 'todo_id' '')
    $goalId = [string](Get-Optional $phasePlan 'goal_id' '')
    $expectedAgentId = [string](Get-Optional $phasePlan 'agent_id' '')
    $loopxActiveTodoId = ''
    $loopxRequiredCapabilities = @()
    $loopxSourceStatus = 'missing'
    if (-not [string]::IsNullOrWhiteSpace($goalId)) {
        $loopxGoalStatePath = Join-Path $root ('.codex\goals\{0}\ACTIVE_GOAL_STATE.md' -f $goalId)
        if (Test-Path -LiteralPath $loopxGoalStatePath -PathType Leaf) {
            try {
                $loopxText = [IO.File]::ReadAllText($loopxGoalStatePath, [Text.UTF8Encoding]::new($false))
                $loopxCandidates = New-Object System.Collections.Generic.List[object]
                foreach ($match in [regex]::Matches($loopxText, '<!-- loopx:todo todo_id=(?<id>todo_[a-z0-9]+) status=open (?<metadata>.*?) -->')) {
                    $metadata = [string]$match.Groups['metadata'].Value
                    if ($metadata -notmatch 'task_class=advancement_task') { continue }
                    if ($expectedAgentId -and $metadata -notmatch ('claimed_by=' + [regex]::Escape($expectedAgentId) + '(?:\s|$)')) { continue }
                    $capabilityMatch = [regex]::Match($metadata, 'required_capabilities=(?<value>[^\s]+)')
                    $capabilities = if ($capabilityMatch.Success) {
                        @([Uri]::UnescapeDataString([string]$capabilityMatch.Groups['value'].Value).Split(',') | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    } else { @() }
                    [void]$loopxCandidates.Add([pscustomobject]@{id=[string]$match.Groups['id'].Value;required_capabilities=$capabilities})
                }
                if ($loopxCandidates.Count -eq 1) {
                    $loopxActiveTodoId = [string]$loopxCandidates[0].id
                    $loopxRequiredCapabilities = @($loopxCandidates[0].required_capabilities)
                    $loopxSourceStatus = 'loaded'
                } elseif ($loopxCandidates.Count -gt 1) {
                    $loopxSourceStatus = 'ambiguous'
                } else {
                    $loopxSourceStatus = 'no-current-agent-advancement-todo'
                }
            } catch {
                $loopxSourceStatus = 'malformed'
            }
        }
    }
    $continuationAligned = (-not [string]::IsNullOrWhiteSpace($latestQueueTodoId) -and $latestQueueTodoId -eq $phaseNextTodoId -and $latestQueueTodoId -eq $loopxActiveTodoId)
    $continuationSources = @(
        [pscustomobject]@{source='gea_next_turn';todo_id=$latestQueueTodoId},
        [pscustomobject]@{source='phase_continuation';todo_id=$phaseNextTodoId},
        [pscustomobject]@{source='loopx_claimed_advancement';todo_id=$loopxActiveTodoId}
    )
    $missingContinuationSources = @($continuationSources | Where-Object {
        [string]::IsNullOrWhiteSpace([string]$_.todo_id) -and
        ($_.source -ne 'loopx_claimed_advancement' -or $loopxSourceStatus -in @('malformed','ambiguous'))
    })
    $presentContinuationSources = @($continuationSources | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.todo_id) })
    $disagreeingContinuationSources = New-Object System.Collections.Generic.List[string]
    if (-not $continuationAligned) {
        foreach ($source in $missingContinuationSources) {
            if (-not $disagreeingContinuationSources.Contains([string]$source.source)) { [void]$disagreeingContinuationSources.Add([string]$source.source) }
        }
        $todoGroups = @($presentContinuationSources | Group-Object -Property todo_id | Sort-Object -Property Count -Descending)
        if ($todoGroups.Count -gt 0 -and [int]$todoGroups[0].Count -ge 2) {
            $majorityTodoId = [string]$todoGroups[0].Name
            foreach ($source in @($presentContinuationSources | Where-Object { [string]$_.todo_id -ne $majorityTodoId })) {
                if (-not $disagreeingContinuationSources.Contains([string]$source.source)) { [void]$disagreeingContinuationSources.Add([string]$source.source) }
            }
        } elseif ($presentContinuationSources.Count -gt 1) {
            foreach ($source in $presentContinuationSources) {
                if (-not $disagreeingContinuationSources.Contains([string]$source.source)) { [void]$disagreeingContinuationSources.Add([string]$source.source) }
            }
        }
        if ($loopxSourceStatus -in @('malformed','ambiguous') -and -not $disagreeingContinuationSources.Contains('loopx_claimed_advancement')) {
            [void]$disagreeingContinuationSources.Add('loopx_claimed_advancement')
        }
    }
    $continuationMismatchReason = if ($continuationAligned) {
        'aligned'
    } elseif ($missingContinuationSources.Count -gt 0) {
        'source_missing'
    } elseif ($loopxSourceStatus -ne 'loaded') {
        'loopx_source_unavailable'
    } else {
        'todo_id_mismatch'
    }
    $pendingWriteCount = @((Get-Optional $state 'pending_writes' @())).Count
    $lastSavePoint = Get-Optional $state 'last_save_point' $null
    $savePointAccepted = ($null -ne $lastSavePoint -and [bool](Get-Optional $lastSavePoint 'accepted' $false))
    $geaStable = ([string](Get-Optional $state 'phase' '') -eq 'idle' -and $pendingWriteCount -eq 0 -and $savePointAccepted)

    $currentRows = @((Get-Optional (Get-Optional $currentCycle 'current_phase_state' ([pscustomobject]@{})) 'rows' @()))
    $acceptedRows = @($currentRows | Where-Object {
        [string](Get-Optional $_ 'implementation_status' '') -in @('implemented','completed','passed','accepted') -and
        [string](Get-Optional $_ 'acceptance_status' '') -in @('passed','completed','accepted')
    })
    $cycleEvidence = @($currentRows | ForEach-Object {
        $row = $_
        @((Get-Optional $row 'evidence' @()) | ForEach-Object {
            [pscustomobject][ordered]@{cycle_id=$cycleId;row_id=[string](Get-Optional $row 'id' '');path=[string]$_}
        })
    })

    $nativeContractValid = ($nativeRuntimeEvidence.model -eq 'native-cdp-evidence-snapshot' -and $nativeRuntimeEvidence.provider_routing_independent -eq $true)
    $llmRoutingReady = ($capabilityRouting.status -eq 'ready')
    $transportReady = ($transportRecoverySnapshot.status -eq 'ready' -and $transportRecoverySnapshot.recovery.exit_type -eq 'restart-required')
    $llmBoundaryReady = ($llmRoutingReady -and $transportReady -and $nativeRuntimeEvidence.provider_routing_independent -eq $true)
    $providerQuotaReady = ($providerQuotaSnapshot.status -eq 'ready')
    $fusionReady = ($cycleBound -and $contractParity -and $nativeContractValid -and $llmBoundaryReady -and $providerQuotaReady -and $geaStable -and $continuationAligned -and $currentRows.Count -gt 0 -and $acceptedRows.Count -eq $currentRows.Count)

    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-fusion-projection-parity-snapshot'
        status = if ($fusionReady) { 'ready' } else { 'attention' }
        owner = 'codex-self-evolution'
        cycle = [ordered]@{
            cycle_id = $cycleId
            plan_cycle_id = $planCycleId
            current_phase_id = $currentPhase
            plan_phase_id = $planPhase
            bound = $cycleBound
            accepted_rows = $acceptedRows.Count
            total_rows = $currentRows.Count
            evidence = $cycleEvidence
        }
        stable_contracts = [ordered]@{
            task_summary_v2 = [ordered]@{version=2;item_count=$workItems.Count;invalid_item_count=$summaryInvalid.Count;preserved=($summaryInvalid.Count -eq 0)}
            optimization_assessment_v3 = [ordered]@{version=[int]$optimizationContract.schema_version;digest=$optimizationContractDigest;item_count=$workItems.Count;invalid_item_count=$assessmentInvalid.Count;preserved=($assessmentInvalid.Count -eq 0);superseded_v2=$true}
            work_item_planning_v3 = [ordered]@{version=[int]$planningContract.schema_version;digest=$planningContractDigest;item_count=$workItems.Count;invalid_item_count=$planningInvalid.Count;preserved=($planningInvalid.Count -eq 0);projection_only=$true}
        }
        workspace_service = [ordered]@{
            projection_status = $workspaceStatus
            typed_action_bridge = 'scripts/Invoke-AgentCollaborationWorkspaceAction.ps1'
            mutation_from_projection = $false
            state_transition_source = 'durable GEA state plus typed action audit events'
        }
        gea_runtime = [ordered]@{
            session_id = $SessionId
            phase = [string](Get-Optional $state 'phase' '')
            latest_queue_todo_id = $latestQueueTodoId
            pending_write_count = $pendingWriteCount
            save_point = if ($lastSavePoint) { [ordered]@{id=[string](Get-Optional $lastSavePoint 'id' '');accepted=$savePointAccepted;operation=[string](Get-Optional $lastSavePoint 'operation' '')} } else { $null }
            recovery = [ordered]@{status=[string](Get-Optional (Get-Optional $state 'recovery' ([pscustomobject]@{})) 'status' 'unavailable');restart_required=[bool](Get-Optional (Get-Optional $state 'recovery' ([pscustomobject]@{})) 'restart_required' $false);resume_boundary=[string]$transportRecoverySnapshot.recovery.resume_boundary}
            queue_and_savepoint_stable = $geaStable
            owner_routing = [ordered]@{root_agent=[string](Get-Optional $state 'agent_id' 'global-experience-agent');authority_inherited_not_expanded=[bool](Get-Optional (Get-Optional $relation 'authority' ([pscustomobject]@{})) 'inherited_not_expanded' $true)}
        }
        continuation_alignment = [ordered]@{
            status = if ($continuationAligned) { 'aligned' } elseif ($loopxSourceStatus -in @('missing','malformed','ambiguous')) { 'unavailable' } else { 'attention' }
            gea_next_todo_id = $latestQueueTodoId
            phase_next_todo_id = $phaseNextTodoId
            loopx_active_todo_id = $loopxActiveTodoId
            aligned = $continuationAligned
            loopx_source_status = $loopxSourceStatus
            required_capabilities = @($loopxRequiredCapabilities)
            capability_source = 'current claimed LoopX advancement todo only'
            mismatch_diagnostics = [ordered]@{
                status = if ($continuationAligned) { 'clear' } else { 'diagnosed' }
                reason_code = $continuationMismatchReason
                disagreeing_sources = @($disagreeingContinuationSources)
                reentry_condition = [ordered]@{
                    mode = 'event'
                    event = 'continuation_sources_changed'
                    condition = 'gea_next_turn_phase_continuation_and_loopx_claimed_advancement_are_present_and_equal'
                    retry_allowed = $false
                    provider_mutation_allowed = $false
                    native_probe_required = $false
                    loopx_slot_spend_allowed = $false
                }
            }
        }
        native_interface = [ordered]@{
            status = [string]$nativeRuntimeEvidence.status
            evidence_kind = [string]$nativeRuntimeEvidence.evidence_kind
            projectable = [bool]$nativeRuntimeEvidence.projectable
            provider_routing_independent = [bool]$nativeRuntimeEvidence.provider_routing_independent
            proving_validator = [string]$nativeRuntimeEvidence.proving_validator
        }
        llm_integration = [ordered]@{
            status = if ($providerQuotaSnapshot.status -eq 'blocked') { 'blocked' } elseif ($llmBoundaryReady -and $providerQuotaReady) { 'bounded-ready' } else { 'attention' }
            independent_from_native = [bool]$nativeRuntimeEvidence.provider_routing_independent
            provider_and_model_routing = [ordered]@{status=if ($llmRoutingReady) {'ready'} else {'attention'};source='capability_routing + durable caller_context/model_history';credentials_projected=$false}
            tool_schema_compatibility = [ordered]@{status=if ($llmRoutingReady) {'ready'} else {'attention'};source='capability routing policy and typed interface policy';unknown_capability_invented=$false}
            streaming_and_transport = [ordered]@{status=if ($transportReady) {'ready'} else {'attention'};restart_required_exit=[string]$transportRecoverySnapshot.recovery.exit_type;automatic_retry=[string]$transportRecoverySnapshot.recovery.automatic_retry}
            context_and_tokens = [ordered]@{status=if ($resourceEvidence.status -eq 'measured') {'measured'} else {'not-available'};source=[string]$resourceEvidence.source;completion_claim_from_missing_usage=$false}
            official_usage_limits = [ordered]@{status=[string]$providerQuotaSnapshot.status;provider_state=[string]$providerQuotaSnapshot.provider_state;blocker_type=if ($providerQuotaSnapshot.blocker) {[string]$providerQuotaSnapshot.blocker.type} else {''};loopx_slots_are_separate=[bool]$providerQuotaSnapshot.loopx_slots_are_separate;loopx_slot_spend_allowed=[bool]$providerQuotaSnapshot.loopx_slot_spend_allowed;polling_from_projection=[bool]$providerQuotaSnapshot.poll_allowed;reentry_condition=$providerQuotaSnapshot.reentry_condition}
            privacy_and_credentials = [ordered]@{status='gated';credential_values_projected=$false;raw_private_trace_projected=$false}
            retries_and_fallback = [ordered]@{status='bounded';blind_retry=$false;native_codex_fallback=$true;transport_recovery_owner=[string]$transportRecoverySnapshot.owner}
            observability = [ordered]@{status=if ($runtimeSources.status -eq 'active' -and $continuationAligned) {'ready'} else {'degraded'};runtime_source_status=[string]$runtimeSources.status;resource_evidence_status=[string]$resourceEvidence.status;continuation_alignment_status=if ($continuationAligned) {'aligned'} else {'attention'};cycle_id=$cycleId;session_id=$SessionId}
        }
        cross_layer_checks = @(
            [ordered]@{id='cycle-plan-evidence-binding';passed=$cycleBound;layers=@('Workspace','GEA')},
            [ordered]@{id='stable-contract-parity';passed=$contractParity;layers=@('Workspace','frontend-contracts')},
            [ordered]@{id='queue-savepoint-recovery';passed=$geaStable;layers=@('GEA','Workspace')},
            [ordered]@{id='continuation-todo-alignment';passed=$continuationAligned;layers=@('GEA','Workspace','LoopX')},
            [ordered]@{id='native-provider-independence';passed=[bool]$nativeRuntimeEvidence.provider_routing_independent;layers=@('Native','LLM')},
            [ordered]@{id='provider-quota-slot-separation';passed=([bool]$providerQuotaSnapshot.loopx_slots_are_separate -and -not [bool]$providerQuotaSnapshot.poll_allowed);layers=@('Workspace','LLM','LoopX')},
            [ordered]@{id='transport-usage-authority-separation';passed=$llmBoundaryReady;layers=@('GEA','LLM','LoopX')}
        )
        state_contract = 'read-only fusion projection over current-cycle Workspace contracts, durable GEA queue/savepoint/recovery state, exact LoopX continuation identity, Native evidence, provider quota state, and independent LLM integration boundaries.'
        failure_boundary = 'any cycle or continuation-todo mismatch, unaccepted row, unstable savepoint, contract drift, unavailable provider quota evidence, Native/provider coupling, or transport-boundary drift yields attention; projection never advances a todo, spends a slot, retries a provider, or grants authority.'
        proving_validator = 'scripts/Test-AgentCollaborationWorkspace.ps1; scripts/Test-LoopXPostPhaseOptimizationWorkflow.ps1; current-cycle fusion projection parity evidence'
        extension_points = [ordered]@{panel='workspace.agent-fusion-projection.panel.v1';renderer='workspace.agent-fusion-projection.renderer.v1';action_adapter='workspace.typed-action-bridge.agent-fusion-projection';validator='scripts/Test-AgentCollaborationWorkspace.ps1'}
        provenance = [ordered]@{source='current Workspace projection + durable GEA state + current-cycle plan/progress + current LoopX claimed todo + Native/provider/LLM boundary snapshots';generated_at=[DateTime]::UtcNow.ToString('o');redaction='identifiers, canonical capability ids, statuses, counts, contract digests, blocker types, wake conditions, and evidence paths only'}
        authority_boundary = 'Fusion parity is acceptance evidence only; queue mutation, phase transition, Provider or model changes, credentials, retries, Native probing, todo completion, and slot spend retain independent gates.'
    }
}

$taskSummaries = New-Object System.Collections.Generic.List[object]
$capabilityRouting = New-AgentCapabilityRoutingSnapshot
$memorySkill = New-AgentMemorySkillSnapshot
$chunkingRetrieval = New-AgentChunkingRetrievalSnapshot
$skillInvocationGovernance = New-AgentSkillInvocationGovernanceSnapshot
$intentRecognition = New-AgentIntentRecognitionSnapshot
$loopControl = New-AgentLoopControlSnapshot
$autonomousCapabilityDecision = New-AgentAutonomousCapabilityDecisionSnapshot
$interfacePolicySnapshot = New-AgentInterfacePolicySnapshot
$transportRecoverySnapshot = New-AgentTransportRecoverySnapshot
$relationEvolutionSnapshot = New-AgentRelationEvolutionSnapshot
$nativeRuntimeEvidence = & $nativeCdpProbe -RepositoryRoot $root -CdpPort $NativeCdpPort | ConvertFrom-Json
foreach ($item in @($workItems.ToArray())) {
    $summary = New-AgentTaskSummary $item
    $item | Add-Member -NotePropertyName summary -NotePropertyValue $summary -Force
    $outline = & $outlineSummaryProvider -WorkItem $item -TaskSummary $summary -Timeline @($timeline.ToArray()) -Attempts @($attempts) -SourceRefs @($statePath, $eventsPath)
    $item | Add-Member -NotePropertyName outline_summary -NotePropertyValue $outline.outline_summary -Force
    $item | Add-Member -NotePropertyName summary_details -NotePropertyValue @($outline.summary_details) -Force
    $item | Add-Member -NotePropertyName summary_timeline -NotePropertyValue @($outline.summary_timeline) -Force
    $item | Add-Member -NotePropertyName planning -NotePropertyValue (New-WorkItemPlanning $item) -Force
    $item | Add-Member -NotePropertyName optimization_assessment -NotePropertyValue (New-OptimizationAssessment $item) -Force
    [void]$taskSummaries.Add($summary)
}
$phaseProgressSnapshot = New-AgentPhaseProgressSnapshot
$optimizationRecoverySnapshot = New-AgentOptimizationRecoverySnapshot
$providerQuotaSnapshot = New-AgentProviderQuotaSnapshot

$workspaceStatus = if ($stateStatus -eq 'loaded' -and $relation.status -in @('adaptive','active') -and $runtimeSources.status -eq 'active') { 'active' } else { 'degraded' }
$fusionProjection = New-AgentFusionProjectionSnapshot
    $attemptObservations = @($attempts | Where-Object {
        $attemptStatus = [string](Get-Optional $_ 'status' '')
        $attemptDuration = Get-Optional $_ 'duration_ms' $null
        ($attemptStatus -in @('completed','failed','cancelled')) -and ($null -ne $attemptDuration)
    })
    $observedTotalMs = 0.0
    foreach ($attemptObservation in $attemptObservations) {
        $observedTotalMs += [double](Get-Optional $attemptObservation 'duration_ms' 0)
    }
    $estimatedWorkItems = @($workItems.ToArray() | Where-Object { $null -ne $_.resource_estimate -and [string]$_.resource_estimate.status -eq 'estimate' })
    $unavailableWorkItems = @($workItems.ToArray() | Where-Object { $null -eq $_.resource_estimate })
        $resourceKinds = @()
    if ($attemptObservations.Count -gt 0) { $resourceKinds += 'observed' }
    if ($estimatedWorkItems.Count -gt 0) { $resourceKinds += 'estimated' }
    if ($unavailableWorkItems.Count -gt 0) { $resourceKinds += 'unavailable' }
$resourceAggregation = [pscustomobject][ordered]@{
        status = 'estimate'
        basis = 'projection aggregation: observed attempts are measured, work item estimates are declared, unavailable entries are never imputed'
        kinds_present = @($resourceKinds)
        observed = [pscustomobject][ordered]@{evidence_kind='observed';attempt_count=$attemptObservations.Count;duration_ms_total=$observedTotalMs;sources=@('attempts[].duration_ms')}
        estimated = [pscustomobject][ordered]@{evidence_kind='estimated';work_item_count=$estimatedWorkItems.Count;sources=@('work_items[].resource_estimate')}
        unavailable = @($unavailableWorkItems | ForEach-Object { [pscustomobject][ordered]@{id=[string]$_.id;evidence_kind='unavailable';reason='resource estimate missing from projection'} })
        series = @()
        aggregation_rules = @('never sum across different evidence kinds','unavailable entries stay unavailable until a measurement lands','budget fields are declared by the enforcement layer, not this projection')
    }
    $digestItems = @($workItems.ToArray() | ForEach-Object {
        [pscustomobject][ordered]@{id=[string]$_.id;status=[string]$_.status;owner=[string]$_.agent_id;title=[string]$_.title}
    })
    $digestAttention = @($attention.ToArray() | ForEach-Object {
        [pscustomobject][ordered]@{kind=[string]$_.kind;severity=[string]$_.severity;work_item_id=[string]$_.work_item_id}
    })
    $digestSource = [pscustomobject][ordered]@{
        work_items = $digestItems
        attention = $digestAttention
        planning_contract_version = [int]$planningContract.schema_version
        assessment_contract_version = [int]$optimizationContract.schema_version
        decision_contract_version = 2
    }
    $digestJson = $digestSource | ConvertTo-Json -Depth 8 -Compress
    $digestAlgorithm = [System.Security.Cryptography.SHA256]::Create()
    $projectionDigestValue = -join ($digestAlgorithm.ComputeHash([Text.Encoding]::UTF8.GetBytes($digestJson)) | ForEach-Object { $_.ToString('x2') })
    $digestAlgorithm.Dispose()
    $projectionDigest = [pscustomobject][ordered]@{algorithm='sha256';scope='work-item ids/status/owner/title, attention kind/severity/work_item_id, contract versions';canonical_json=$digestJson;value=$projectionDigestValue}

$workspace = [pscustomobject][ordered]@{
    schema_version = 3
    status = $workspaceStatus
    model = 'agent-collaboration-workspace'
    generated_at = [DateTime]::UtcNow.ToString('o')
    session_id = $SessionId
     source_schema = [ordered]@{
        state_schema_version = Get-Optional $state 'schema_version' $null
        state_status = $stateStatus
        event_rows = $events.Count
        malformed_event_rows = $malformedEventCount
        policy_schema_version = $policy.schema_version
        optimization_assessment_contract_version = $optimizationContract.schema_version
        optimization_assessment_contract_digest = $optimizationContractDigest
         task_summary_contract_version = $taskSummaryContract.schema_version
         work_item_outline_summary_schema_version = 1
         resource_optimization_snapshot_schema_version = 1
         task_recovery_snapshot_schema_version = 1
         source_output_evidence_trace_schema_version = 1
         capability_routing_snapshot_schema_version = 1
         memory_skill_snapshot_schema_version = 1
         chunking_retrieval_snapshot_schema_version = 1
         skill_invocation_governance_snapshot_schema_version = 1
         intent_recognition_snapshot_schema_version = 1
         loop_control_snapshot_schema_version = 1
         autonomous_capability_decision_snapshot_schema_version = 1
         interface_policy_snapshot_schema_version = 1
         transport_recovery_snapshot_schema_version = 1
         relation_evolution_snapshot_schema_version = 1
         phase_progress_snapshot_schema_version = 1
         optimization_recovery_snapshot_schema_version = 1
          provider_quota_snapshot_schema_version = 1
          native_cdp_evidence_snapshot_schema_version = 1
          fusion_projection_snapshot_schema_version = 1
         phase_plan_snapshot_schema_version = [int](Get-Optional $phasePlan 'schema_version' 1)
         work_item_planning_contract_version = $planningContract.schema_version
        work_item_planning_contract_digest = $planningContractDigest
        owner_registry = 'config/agent-owner-connections.json'
    }
    work_items = @($workItems.ToArray())


    task_summaries = @($taskSummaries.ToArray())
    attempts = $attempts
    run_events = @($timeline.ToArray())
    discussions = @($discussions.ToArray())
    save_point = if ($savePoint) { [pscustomobject][ordered]@{id=[string](Get-Optional $savePoint 'id' '');accepted=[bool](Get-Optional $savePoint 'accepted' $false);operation=[string](Get-Optional $savePoint 'operation' '');snapshot_id=[string](Get-Optional $savePoint 'snapshot_id' '');git_head=[string](Get-Optional $savePoint 'git_head' '')} } else { $null }
    attention_items = @($attention.ToArray())
    team = [ordered]@{
        root_agent = [string](Get-Optional $state 'agent_id' 'global-experience-agent')
        selected_collaboration_mode = [string](Get-Optional $relation 'selected_mode' '')
        relations = @((Get-Optional $relation 'relations' @()))
        child_count = @((Get-Optional $state 'children' @())).Count
        authority_inherited_not_expanded = [bool](Get-Optional (Get-Optional $relation 'authority' ([pscustomobject]@{})) 'inherited_not_expanded' $true)
    }
    owners = @($ownerProjections)
    runtime_sources = $runtimeSources
    resource_evidence = $resourceEvidence
    resource_aggregation = $resourceAggregation
    projection_digest = $projectionDigest
    resource_optimization = $resourceOptimization
    task_recovery = $taskRecovery
    evidence_trace = $evidenceTrace
    capability_routing = $capabilityRouting
    memory_skill = $memorySkill
    chunking_retrieval = $chunkingRetrieval
    skill_invocation_governance = $skillInvocationGovernance
    intent_recognition = $intentRecognition
    loop_control = $loopControl
    autonomous_capability_decision = $autonomousCapabilityDecision
    interface_policy = $interfacePolicySnapshot
    transport_recovery = $transportRecoverySnapshot
    relation_evolution = $relationEvolutionSnapshot
    phase_progress = $phaseProgressSnapshot
    optimization_recovery = $optimizationRecoverySnapshot
    provider_quota = $providerQuotaSnapshot
    native_runtime_evidence = $nativeRuntimeEvidence
    fusion_projection = $fusionProjection
     optimization_assessment = $optimizationAssessment
     work_item_planning_contract = [ordered]@{name=$planningContract.canonical_term;version=[int]$planningContract.schema_version;source='config/agent-work-item-planning-contract.json';digest=$planningContractDigest}
    information_units = $informationUnits
    functional_units = $functionalUnits
    mcp_servers = @($mcpServers.ToArray())
    error_reports = @($errorReports.ToArray())
    vault_file = $vaultFile
    vault_files = @($vaultFiles)
    agent_documentation = @($agentDocumentation)
    workflow = [ordered]@{
        pattern = 'persistent-work-item-and-bounded-attempt'
        work_item_completion_independent_from_attempt = $true
        leader_stops_after_dispatch = $true
        child_return_requires_parent_re_evaluation = $true
        final_accountable_review_required = $true
        trigger_types = @('explicit-user-request','authorized-continuation','leader-delegation','child-return','manual-retry-after-repair')
        operations = $policy.interaction_model.operation_mapping
    }
    codex_entry = [ordered]@{
        plugin = 'agent-collaboration-workspace'
        marketplace = 'f-codex-local'
        launcher = 'scripts/Open-AgentCollaborationWorkspace.ps1'
        natural_language_triggers = @('open the Agent Collaboration Workspace','refresh the Agent work board','continue the current Agent Work Item','delegate a bounded child Agent')
        in_app_browser_preferred = $true
    }
    compatibility = [ordered]@{
        unknown_state_fields_tolerated = $true
        unknown_event_payloads_ignored = $true
        active_run_snapshot_immutable = $true
        native_codex_fallback = $true
        provider_switch_from_projection = $false
        mutation_endpoints = $false
        task_settings_projection = $true
        legacy_status_aliases_preserved = $true
        public_codex_plugin_boundary = $true
        optimization_assessment_extensions = $true
        assessment_recommendation_is_not_authorization = $true
        task_summaries_projection = $true
         task_summary_is_not_authorization = $true
         work_item_planning_is_projection_only = $true
         resource_estimates_are_not_measurements = $true
    }
    warnings = @($warnings.ToArray())
    sources = [ordered]@{
        state = if (Test-Path -LiteralPath $statePath) { ($statePath.Substring($root.Length).TrimStart('\') -replace '\\','/') } else { $null }
        events = if (Test-Path -LiteralPath $eventsPath) { ($eventsPath.Substring($root.Length).TrimStart('\') -replace '\\','/') } else { $null }
        relation_policy = 'config/agent-relation-evolution-policy.json'
        workspace_policy = 'config/agent-collaboration-workspace-policy.json'
        runtime_source_policy = 'config/agent-collaboration-workspace-policy.json'
        optimization_assessment_contract = 'config/agent-optimization-assessment-contract.json'
         task_summary_contract = 'config/agent-task-summary-contract.json'
        work_item_planning_contract = 'config/agent-work-item-planning-contract.json'
        owner_registry = 'config/agent-owner-connections.json'
    }
}

if (-not $OutputRoot) { $OutputRoot = Join-Path $root '.codex\project\agent-collaboration-workspace' }
$outputFull = [IO.Path]::GetFullPath($OutputRoot)
$rootFull = [IO.Path]::GetFullPath($root).TrimEnd('\')
if (-not $outputFull.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Agent collaboration workspace output must remain inside RepositoryRoot.' }
if (-not (Test-Path -LiteralPath $outputFull -PathType Container)) { New-Item -ItemType Directory -Force -Path $outputFull | Out-Null }
$jsonPath = Join-Path $outputFull 'latest.json'
$htmlPath = Join-Path $outputFull 'latest.html'
$workspace | Add-Member -NotePropertyName outputs -NotePropertyValue ([ordered]@{
    json = ($jsonPath.Substring($root.Length).TrimStart('\') -replace '\\','/')
    html = if ($SkipView) { $null } else { ($htmlPath.Substring($root.Length).TrimStart('\') -replace '\\','/') }
})
[IO.File]::WriteAllText($jsonPath, (($workspace | ConvertTo-Json -Depth 24) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
if (-not $SkipView) { & $viewRenderer -RepositoryRoot $root -WorkspacePath $jsonPath -OutputPath $htmlPath | Out-Null }
$workspace | ConvertTo-Json -Depth 24
