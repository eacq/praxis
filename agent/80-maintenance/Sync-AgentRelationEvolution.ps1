[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-relation-evolution-policy.json'
$templatePath = Join-Path $root 'config\minimal-agent-template.json'
$registryPath = Join-Path $root 'config\global-experience-agent-registry.json'
$manifestPath = Join-Path $root 'config\agent-system.json'
foreach ($path in @($policyPath,$templatePath,$registryPath,$manifestPath)) { if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Relation synchronization input is missing: $path" } }

$policy = Get-Content $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$template = Get-Content $templatePath -Raw -Encoding UTF8 | ConvertFrom-Json
$registry = Get-Content $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.model -ne 'agent-relation-evolution-policy') { throw 'Relation synchronization policy model is invalid.' }

function Set-Property([object]$Object,[string]$Name,[object]$Value) {
    if ($Object.PSObject.Properties.Name -contains $Name) { $Object.$Name = $Value } else { $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value }
}
function Add-Unique([object[]]$Values,[string[]]$Additions) {
    # Keep the declared order across Windows PowerShell and PowerShell 7 cultures.
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in @($Values) + @($Additions)) {
        if ($entry -and $seen.Add([string]$entry)) { [string]$entry }
    }
}

$contract = [pscustomobject][ordered]@{
    source = 'config/agent-relation-evolution-policy.json'
    model = [string]$policy.model
    layers = @($policy.layers.id)
    relation_types = @($policy.relation_types.id)
    shared_information_units = @($policy.shared_information_units.id)
    shared_functional_units = @($policy.shared_functional_units.id)
    collaboration_modes = @($policy.collaboration_modes.id)
    snapshot_provider = [string]$policy.verification.snapshot_provider
    workspace_policy = 'config/agent-collaboration-workspace-policy.json'
    workspace_projection = 'agent/40-runtime/Get-AgentCollaborationWorkspace.ps1'
    synchronization_controller = [string]$policy.verification.synchronization_controller
    evolution_mode = [string]$policy.evolution.projection_mode
    canonical_change_gate = [string]$policy.evolution.canonical_change_gate
}
Set-Property $template 'relation_evolution' $contract
if ('relation_evolution' -notin @($template.required_units.PSObject.Properties.Name)) {
    Set-Property $template.required_units 'relation_evolution' @('relation_snapshot','shared_information_units','shared_functional_units','collaboration_mode','evidence_subscription','affiliation','independent_verifier')
}
Set-Property $registry 'relation_evolution' $contract
Set-Property $registry.dynamic_subagents 'relation_evolution' ([pscustomobject][ordered]@{
    snapshot_provider = [string]$policy.verification.snapshot_provider
    refresh = 'at every delegation and explicit relation review'
    shared_error_rule = [string]$policy.error_feedback_exchange.write_rule
    collaboration_mode_rule = [string]$policy.mode_selection.rule
    authority_rule = 'derived relations and collaboration modes never expand inherited authority'
})
foreach ($profile in @($registry.child_agent_profiles)) {
    Set-Property $profile 'relation_profile' ([pscustomobject][ordered]@{
        status = 'adaptive'
        parent_concept = [string]$profile.parent_concept
        owners = @($profile.owners)
        shared_information_units = @($policy.shared_information_units.id)
        shared_functional_units = @($policy.shared_functional_units.id)
        collaboration_modes = @($policy.collaboration_modes | Where-Object { 'child' -in @($_.applies_to) } | ForEach-Object id)
        snapshot_provider = [string]$policy.verification.snapshot_provider
        authority_boundary = [string]$profile.authority_boundary
    })
}
foreach ($profile in @($manifest.subagents.named_profiles)) {
    $registered = @($registry.child_agent_profiles | Where-Object id -eq $profile.id)
    if ($registered.Count -eq 1) { Set-Property $profile 'relation_profile' $registered[0].relation_profile }
}
Set-Property $manifest 'relation_evolution' $contract
Set-Property $manifest.subagents 'relation_evolution' ([pscustomobject][ordered]@{
    policy = 'config/agent-relation-evolution-policy.json'
    snapshot_provider = [string]$policy.verification.snapshot_provider
    synchronization_controller = [string]$policy.verification.synchronization_controller
    delegation_rule = 'inject a current adaptive relation snapshot alongside the structural optimization snapshot'
    shared_error_rule = [string]$policy.error_feedback_exchange.write_rule
    authority_rule = 'relation adaptation is derived evidence and never expands authority, ownership, affiliation, or write surfaces'
})
$manifest.resources.information_units = Add-Unique @($manifest.resources.information_units) @('config/agent-relation-evolution-policy.json','config/agent-collaboration-workspace-policy.json','knowledge-vault/30-Knowledge/Agent Relationship Evolution.md','knowledge-vault/30-Knowledge/Agent Collaboration Workspace.md')
$manifest.resources.functional_units = Add-Unique @($manifest.resources.functional_units) @('agent/40-runtime/Get-AgentRelationSnapshot.ps1','agent/40-runtime/Get-AgentRuntimeSourceSnapshot.ps1','agent/40-runtime/Get-AgentRuntimeSourceSnapshot.py','agent/40-runtime/Get-AgentCollaborationWorkspace.ps1','agent/80-maintenance/New-AgentCollaborationWorkspaceView.ps1','agent/80-maintenance/Sync-AgentRelationEvolution.ps1','scripts/Test-AgentRelationEvolution.ps1','scripts/Test-AgentRuntimeSourceAdapter.ps1','scripts/Test-AgentCollaborationWorkspace.ps1')

$capabilityPolicyPath = Join-Path $root 'config\agent-autonomous-capability-decision-policy.json'
$intentPolicyPath = Join-Path $root 'config\agent-intent-policy.json'
$capabilityPolicy = Get-Content $capabilityPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$intentPolicy = Get-Content $intentPolicyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$capability = @($capabilityPolicy.capabilities | Where-Object id -eq 'agent-relation-evolution')
if ($capability.Count -eq 0) {
    $capabilityPolicy.capabilities = @($capabilityPolicy.capabilities) + @([pscustomobject][ordered]@{
        id='agent-relation-evolution';owner='codex-architecture-iteration';decision_class='owner-gated'
        trigger_phrases=@('optimize agent and child agent relationships','shared information and functional units','share similar errors across agents','agent relation evolution')
        keywords=@('agent','subagent','child','relationship','shared','collaboration','evolution')
        negative_phrases=@('do not change agent structure','single child task')
        suppress_on_negative=$true;threshold=0.55;cost_class='medium'
        activation='review the current Agent Relationship Graph, adapt shared unit subscriptions and collaboration modes, and route material canonical changes through RequestStructureChange'
        gate='global-control plus global-structure authority for material canonical relation changes; derived read-only snapshots may refresh automatically'
        verification='relation snapshot, child affiliation, shared-unit producer/consumer links, error-reference redaction, mode prerequisites, and no-authority-expansion tests'
    })
}
$capability = @($capabilityPolicy.capabilities | Where-Object id -eq 'agent-relation-evolution')[0]
Set-Property $capability 'trigger_phrases' (Add-Unique @($capability.trigger_phrases) @($policy.verification.capability_trigger_phrases_zh))
Set-Property $capabilityPolicy.verification.regression_prompts 'agent_relation_evolution_zh' ([string]$policy.verification.regression_prompt_zh)
$route = @($intentPolicy.routes | Where-Object intent -eq 'request-agent-relation-evolution')
if ($route.Count -eq 0) {
    $intentPolicy.routes = @($intentPolicy.routes) + @([pscustomobject][ordered]@{
        intent='request-agent-relation-evolution';operation='RequestStructureChange';threshold=0.72
        utterances=@('agent relation evolution','optimize agent and child agent relationships','shared information and functional units across agents','share similar errors across agents',([string]$policy.verification.regression_prompt_zh))
        keywords=@('agent','subagent','relationship','affiliation','shared','collaboration mode','evolution')
    })
}
$route = @($intentPolicy.routes | Where-Object intent -eq 'request-agent-relation-evolution')[0]
# The intent consumes the whole regression request. Short phrases belong to the capability.
Set-Property $route 'utterances' (Add-Unique @($route.utterances) @(([string]$policy.verification.regression_prompt_zh)))

$changes = @()
$pairs = @(
    @{path=$templatePath;value=$template},@{path=$registryPath;value=$registry},@{path=$manifestPath;value=$manifest},
    @{path=$capabilityPolicyPath;value=$capabilityPolicy},@{path=$intentPolicyPath;value=$intentPolicy}
)
foreach ($pair in $pairs) {
    $current = [IO.File]::ReadAllText($pair.path) | ConvertFrom-Json | ConvertTo-Json -Depth 60 -Compress
    $expected = $pair.value | ConvertTo-Json -Depth 60 -Compress
    if ($current -cne $expected) {
        $changes += $pair.path
        if ($Apply) {
            $next = ($pair.value | ConvertTo-Json -Depth 60) + [Environment]::NewLine
            [IO.File]::WriteAllText($pair.path,$next,[Text.UTF8Encoding]::new($false))
        }
    }
}
if ($Apply) {
    $projection = & (Join-Path $root 'agent\80-maintenance\Sync-AgentFilesystem.ps1') -RepositoryRoot $root -Apply | ConvertFrom-Json
    if ($projection.status -ne 'synchronized') { throw 'Agent relation synchronization could not refresh Agent filesystem projections.' }
}
[pscustomobject][ordered]@{status=if($Apply -or $changes.Count -eq 0){'synchronized'}else{'drift'};applied=[bool]$Apply;changed_surfaces=@($changes|ForEach-Object{($_.Substring($root.Length).TrimStart('\') -replace '\\','/')});child_profiles=@($registry.child_agent_profiles).Count;capability='agent-relation-evolution';intent='request-agent-relation-evolution'}|ConvertTo-Json -Depth 6
