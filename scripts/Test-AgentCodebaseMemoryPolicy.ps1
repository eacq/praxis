[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-JsonFile([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required file is missing: $RelativePath"
    }
    Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

$policy = Read-JsonFile 'config\agent-codebase-memory-policy.json'
if ($policy.schema_version -ne 2) { throw 'Codebase Memory policy schema must be version 2.' }
if ($policy.model -ne 'agent-codebase-memory-policy') { throw 'Codebase Memory policy model mismatch.' }
if ($policy.owner -ne 'codex-information-gathering') { throw 'Codebase Memory policy must be owned by codex-information-gathering.' }
if ($policy.entry_owner -ne 'codex-self-evolution') { throw 'Codebase Memory entry owner must be codex-self-evolution.' }
if ($policy.canonical_project.name -ne 'F-codex') { throw 'Canonical Codebase Memory project must be F-codex.' }
if ($policy.canonical_project.root_normalized -ne 'F:/codex') { throw 'Canonical Codebase Memory root must normalize to F:/codex.' }
if ($policy.canonical_project.default_mode -ne 'fast') { throw 'Canonical Codebase Memory default mode must be fast.' }
if ($policy.project_registry.model -ne 'managed-project-set') { throw 'Codebase Memory must use the managed project-set model.' }
$registered = @($policy.project_registry.projects)
$registeredNames = @($registered | ForEach-Object { [string]$_.name })
$expectedProjects = @{
    'F-codex' = 'F:/codex'
    'F-codex-gea-memory-lab' = 'F:/codex/projects/gea-memory-reconstruction-lab'
    'F-codex-gea-runtime-archive' = 'F:/codex/projects/global-experience-agent-runtime-archive'
}
foreach ($name in $expectedProjects.Keys) {
    $project = @($registered | Where-Object { $_.name -eq $name } | Select-Object -First 1)
    if (-not $project) { throw "Registered Codebase Memory project is missing: $name" }
    if ($project.root_normalized -ine $expectedProjects[$name]) { throw "Registered project root mismatch for $name." }
}
if (@($registeredNames | Select-Object -Unique).Count -ne $registeredNames.Count) { throw 'Registered Codebase Memory project names must be unique.' }
if ($policy.project_registry.unregistered_project_policy -ne 'reject') { throw 'Unregistered Codebase Memory projects must be rejected.' }
if (-not $policy.callable_discovery.registry_first) { throw 'Codebase Memory policy must require callable registry discovery first.' }
if ($policy.automatic_indexing.entry_trigger -ne 'structural-evidence-or-explicit-refresh') { throw 'F-codex entry refresh must require structural evidence or an explicit refresh.' }
if ($policy.automatic_indexing.auto_index_setting -ne $false) { throw 'Codebase Memory auto-indexing must be disabled.' }
if (@($policy.automatic_indexing.automatic_projects).Count -ne 1 -or $policy.automatic_indexing.automatic_projects[0].name -ne 'F-codex') { throw 'Automatic Codebase Memory indexing must be limited to F-codex.' }
if ($policy.automatic_indexing.explicit_c_drive_rule -notmatch 'temporary task-scoped project') { throw 'C-drive inspection must require a temporary task-scoped project.' }
if ($policy.project_selection.default -ne 'F-codex') { throw 'F-codex must remain the default project.' }
if ($policy.project_selection.cross_project_wildcard_allowed -ne $false) { throw 'Cross-project wildcard queries must be disabled.' }
if ($policy.experience_memory_mcp_integration.model -ne 'mcp-assisted-experience-memory-optimization-plane') { throw 'Experience and memory management must include the MCP optimization plane.' }
$integrationStages = @($policy.experience_memory_mcp_integration.stages | ForEach-Object { [string]$_.stage })
foreach ($requiredStage in @('capture','review','commit_projection','retrieval','consolidation','evaluation','evolution')) {
    if ($integrationStages -notcontains $requiredStage) { throw "Experience-memory MCP integration is missing stage: $requiredStage" }
}
if ($policy.experience_memory_mcp_integration.authority -notmatch 'Experience Service remains the authoritative writer') { throw 'The MCP optimization plane must not replace the Experience Service writer.' }
if (@($policy.experience_memory_mcp_integration.required_controls).Count -lt 6) { throw 'The MCP optimization plane must declare its privacy, provenance, verification, and writer controls.' }
if ($policy.experience_memory_mcp_integration.authorized_project_delivery.mode -ne 'direct-after-agent-authority') { throw 'Authorized MCP results must be directly deliverable only after Agent authority.' }
if (@($policy.experience_memory_mcp_integration.authorized_project_delivery.preconditions).Count -lt 4) { throw 'Authorized MCP delivery must bind project, capability scope, privacy, authority, and expiry.' }
if (@($policy.experience_memory_mcp_integration.authorized_project_delivery.result_contract).Count -lt 6) { throw 'Authorized MCP delivery must expose a provenance, relationship, freshness, and lease-bound result contract.' }
if ($policy.experience_memory_mcp_integration.authorized_project_delivery.result_selection -notmatch 'minimal authorized and relevant subset') { throw 'MCP delivery must not dump every graph match into project context.' }
if (@($policy.experience_memory_mcp_integration.authorized_project_delivery.selection_factors).Count -lt 6) { throw 'MCP delivery must filter by authority, relevance, freshness, budget, and coverage.' }
if ($policy.experience_memory_mcp_integration.authorized_project_delivery.fallback -notmatch 'authoritative local query') { throw 'MCP delivery must retain the slower authoritative local-query fallback.' }
if ($policy.experience_memory_mcp_integration.forgetting_and_revocation.immediate_effect -notmatch 'eligible result set') { throw 'Forget or revoke must immediately suppress scoped delivery.' }
if (@($policy.experience_memory_mcp_integration.forgetting_and_revocation.required_actions).Count -lt 6) { throw 'Forget or revoke must filter delivery, invalidate scoped context, constrain fallback, and preserve independent scope.' }
if ($policy.experience_memory_mcp_integration.forgetting_and_revocation.graph_and_physical_cleanup -notmatch 'do not delete or deactivate graph paths by default') { throw 'Scoped forgetting must not delete underlying graph paths by default.' }
if ($policy.experience_memory_mcp_integration.forgetting_and_revocation.re_enable -notmatch 'graph presence alone cannot reactivate delivery') { throw 'Graph presence must not bypass scoped exposure suppression.' }
if ($policy.experience_memory_mcp_integration.global_terminal_deletion.disposition -ne 'globally-useless-no-future-optimization-value') { throw 'Global deletion must require a terminal no-future-value disposition.' }
if (@($policy.experience_memory_mcp_integration.global_terminal_deletion.required_proof).Count -lt 7) { throw 'Global deletion must prove consumers, graph impact, future value, retention, replacement, rollback, and stable deprecation.' }
if (@($policy.experience_memory_mcp_integration.global_terminal_deletion.ordered_actions).Count -lt 6) { throw 'Global deletion must remove relationships and units in a validated order.' }
if ($policy.experience_memory_mcp_integration.global_terminal_deletion.rule -notmatch 'uncertainty resolves to retain') { throw 'Uncertain future value must not permit global deletion.' }
if ($policy.temporary_transformation_channel.project -ne 'F-codex-gea-memory-lab') { throw 'The temporary transformation channel must target the memory lab project.' }
if ($policy.temporary_transformation_channel.status -ne 'authorized-temporary') { throw 'The memory reconstruction channel must be explicitly temporary.' }
if (@($policy.temporary_transformation_channel.relaxed_rules).Count -lt 4) { throw 'The temporary transformation channel must state its relaxed rules.' }
if (@($policy.temporary_transformation_channel.non_waivable_rules).Count -lt 5) { throw 'The temporary transformation channel must retain non-waivable safety rules.' }
if ($policy.temporary_transformation_channel.current_system_connector.direct_write_to_current_agent_memory -ne $false) { throw 'The lab must not write directly to current Agent memory.' }
if ($policy.optimized_agent_runtime_project.project -ne 'F-codex-gea-runtime') { throw 'The historical Agent identifier has changed.' }
if ($policy.optimized_agent_runtime_project.lab_data_is_authoritative -ne $false) { throw 'Lab data must not become authoritative automatically.' }
if ($policy.optimized_agent_runtime_project.codebase_memory_use.status -ne 'required-after-promotion') { throw 'The optimized Agent runtime must require Codebase Memory after promotion.' }
if (@($policy.optimized_agent_runtime_project.codebase_memory_use.indexable_surfaces).Count -lt 4) { throw 'The optimized Agent runtime must declare memory-optimization index surfaces.' }
if (@($policy.optimized_agent_runtime_project.codebase_memory_use.excluded_surfaces).Count -lt 4) { throw 'The optimized Agent runtime must exclude private and mutable writer surfaces from its graph.' }
if ($policy.optimized_agent_runtime_project.codebase_memory_use.writeback -notmatch 'Experience Service') { throw 'Codebase Memory optimization writeback must remain behind the Experience Service gates.' }
if ($policy.optimized_agent_runtime_project.discussion_derived_experience.status -ne 'retained') { throw 'Discussion-derived experience capture must be retained.' }
if ($policy.optimized_agent_runtime_project.discussion_derived_experience.raw_transcript_as_memory -ne $false) { throw 'Raw discussion transcripts must not become memory records.' }
if (@($policy.optimized_agent_runtime_project.discussion_derived_experience.pipeline).Count -lt 7) { throw 'Discussion-derived experience must retain its reviewed capture and reuse pipeline.' }

$operationNames = @($policy.allowed_operations | ForEach-Object { [string]$_.name })
foreach ($requiredOperation in @('index_repository','get_graph_schema','get_architecture','search_code','trace_path')) {
    if ($operationNames -notcontains $requiredOperation) {
        throw "Codebase Memory policy is missing required operation: $requiredOperation"
    }
}
$indexOperation = @($policy.allowed_operations | Where-Object { $_.name -eq 'index_repository' } | Select-Object -First 1)
if (-not $indexOperation) { throw 'index_repository operation is missing.' }
if ($indexOperation.required_arguments.name -ne 'F-codex') { throw 'index_repository must target F-codex.' }
if ($indexOperation.required_arguments.repo_path -ne 'F:\codex') { throw 'index_repository must target F:\codex.' }
if ($indexOperation.required_arguments.mode -ne 'fast') { throw 'index_repository must use fast mode by default.' }
if (-not $indexOperation.required_arguments.persistence) { throw 'index_repository must request persistent artifact generation.' }

foreach ($phase in @('entry_refresh','coverage_inspection','route_evidence','source_verify','save_point_record')) {
    if (@($policy.agent_use_lifecycle | ForEach-Object { [string]$_.phase }) -notcontains $phase) {
        throw "Codebase Memory lifecycle is missing phase: $phase"
    }
}

$neverAllowed = @($policy.authority_boundary.never_allowed | ForEach-Object { [string]$_ })
foreach ($phrase in @('creating aliases for F:\codex','treating graph misses as absence proof without source verification','using graph evidence to bypass owner tool gates','automatically indexing Codex installation')) {
    if (-not ($neverAllowed | Where-Object { $_ -like "*$phrase*" })) {
        throw "Codebase Memory authority boundary is missing: $phrase"
    }
}
if ($policy.source_verification_rule -notmatch 'source files and tests') {
    throw 'Codebase Memory source verification rule must keep source files and tests as final proof.'
}
if ($policy.managed_project_validation.script -ne 'scripts/Test-CodebaseMemoryProjectScope.ps1') {
    throw 'Codebase Memory managed-project validation must use Test-CodebaseMemoryProjectScope.ps1.'
}
if ($policy.managed_project_validation.reject_unregistered_projects -ne $true) {
    throw 'Managed-project validation must reject unregistered projects.'
}

$scopeScript = Join-Path $root $policy.managed_project_validation.script
$allRegistered = $registered + @($policy.project_registry.external_projects)
$bindings = & (Join-Path $root 'scripts/Get-CodebaseMemoryProjectBinding.ps1') -Policy $policy -Inventory
$consumer = $bindings['consumer-sample-current']
$reference = $bindings['reference-sample-identity']
if ($consumer.lifecycle -cne 'consumer' -or $consumer.role -cne 'consumer-project' -or $consumer.authority -cne 'consumer' -or
    $consumer.activation -cne 'task-routed-on-demand' -or $reference.activation -cne 'reference-only' -or
    $reference.lifecycle -cne 'external-reference' -or $reference.authority -cne 'external-reference' -or
    $reference.role -cne 'external-worktree-index') { throw 'Consumer and reference project boundaries have changed.' }
$inventory = @($allRegistered | ForEach-Object { @{name=$_.name;root_path=$_.repo_path;git=@{root_exists=$true}} })
$inventoryJson = @{projects=$inventory} | ConvertTo-Json -Depth 5 -Compress
& $scopeScript -RepositoryRoot $root -ProjectListJson $inventoryJson -SelectedProject $policy.project_registry.current_agent_project -Purpose Runtime 6>$null
foreach ($doc in 'skills/codex-self-evolution/subskills/mcp-startup-preflight/SKILL.md','knowledge-vault/30-Knowledge/Codebase Memory MCP.md','knowledge-vault/20-Workflows/Codebase Graph Evidence Workflow.md') {
    $text = Get-Content -LiteralPath (Join-Path $root $doc) -Raw -Encoding UTF8
    foreach ($term in $policy.project_registry.current_agent_project,$policy.optimized_agent_runtime_project.reference_project,'root_agent.entrypoint') {
        if (-not $text.Contains($term)) { throw "Missing current registry reference in $doc ($term)" }
    }
}
$agentSystem = Read-JsonFile 'config\agent-system.json'
$informationUnits = @($agentSystem.resources.information_units | ForEach-Object { [string]$_ })
$functionalUnits = @($agentSystem.resources.functional_units | ForEach-Object { [string]$_ })
foreach ($requiredInfo in @('config/agent-codebase-memory-policy.json','knowledge-vault/30-Knowledge/Codebase Memory MCP.md','knowledge-vault/20-Workflows/Codebase Graph Evidence Workflow.md')) {
    if ($informationUnits -notcontains $requiredInfo) { throw "Agent system information units do not include $requiredInfo." }
}
foreach ($requiredFunction in @('config/agent-codebase-memory-policy.json','scripts/Test-AgentCodebaseMemoryPolicy.ps1')) {
    if ($functionalUnits -notcontains $requiredFunction) { throw "Agent system functional units do not include $requiredFunction." }
}

$stateReader = Join-Path $root 'agent\40-runtime\Get-AgentHarnessState.ps1'
$state = (& $stateReader -RepositoryRoot $root) | ConvertFrom-Json
if (-not $state.agent_codebase_memory) { throw 'Agent harness state does not expose agent_codebase_memory.' }
if ($state.agent_codebase_memory.automatic_indexing.entry_trigger -ne $policy.automatic_indexing.entry_trigger) { throw 'Agent harness state exposes the wrong Codebase Memory entry trigger.' }
if ($state.agent_codebase_memory.canonical_project.name -ne 'F-codex') {
    throw 'Agent harness state exposes the wrong Codebase Memory project.'
}
if (@($state.agent_codebase_memory.allowed_operations | ForEach-Object { [string]$_.name }) -notcontains 'index_repository') {
    throw 'Agent harness state does not expose index_repository as an allowed Codebase Memory operation.'
}

[pscustomobject]@{
    result = 'agent-codebase-memory-policy-passed'
    canonical_project = $policy.canonical_project.name
    registered_projects = @($allRegistered.name)
    current_agent_project = $policy.project_registry.current_agent_project
    reference_only_projects = @($allRegistered | Where-Object { $_.activation -eq 'reference-only' } | ForEach-Object { $_.name })
    temporary_channel = $policy.temporary_transformation_channel.id
    owner = $policy.owner
    operations = $operationNames
} | ConvertTo-Json -Depth 6
