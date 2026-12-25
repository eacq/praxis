[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$AgentId = 'global-experience-agent',
    [string]$Goal = '',
    [string]$ErrorFeedbackIndexPath = ''
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-relation-evolution-policy.json'
$registryPath = Join-Path $root 'config\global-experience-agent-registry.json'
$networkPath = Join-Path $root 'config\agent-owner-connections.json'
foreach ($path in @($policyPath, $registryPath, $networkPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Agent relation snapshot input is missing: $path" }
}

$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$registry = Get-Content -LiteralPath $registryPath -Raw -Encoding UTF8 | ConvertFrom-Json
$network = Get-Content -LiteralPath $networkPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.model -ne 'agent-relation-evolution-policy' -or $policy.status -ne 'active') { throw 'Agent relation evolution policy is invalid.' }

function Get-NormalizedSha256([string]$Path) {
    $text = [IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($false)) -replace "`r`n", "`n" -replace "`r", "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

$kind = ''
$owners = @()
$resources = @()
$parentConcept = $null
if ($AgentId -eq $registry.root_agent.id) {
    $kind = 'root'; $owners = @([string]$registry.root_agent.owner); $resources = @($registry.root_agent.resources)
} else {
    $concept = @($registry.concept_agents | Where-Object id -eq $AgentId)
    $child = @($registry.child_agent_profiles | Where-Object id -eq $AgentId)
    $specialist = @($network.owners | Where-Object owner -eq $AgentId)
    if ($concept.Count -eq 1) {
        $kind = 'concept'; $owners = @($concept[0].owners); $resources = @($concept[0].resources)
    } elseif ($child.Count -eq 1) {
        $kind = 'child'; $owners = @($child[0].owners); $resources = @($child[0].resources); $parentConcept = [string]$child[0].parent_concept
    } elseif ($specialist.Count -eq 1) {
        $kind = 'specialist'; $owners = @([string]$specialist[0].owner); $resources = @([string]$specialist[0].skill)
    } else { throw "Agent relation snapshot cannot resolve registered Agent: $AgentId" }
}

$relations = New-Object System.Collections.Generic.List[object]
if ($kind -eq 'child') {
    [void]$relations.Add([pscustomobject][ordered]@{type='affiliation';from=$AgentId;to=$parentConcept;authority='registered-parent-concept'})
    [void]$relations.Add([pscustomobject][ordered]@{type='delegation';from=$parentConcept;to=$AgentId;authority='inherited-without-expansion'})
    [void]$relations.Add([pscustomobject][ordered]@{type='verification';from=$parentConcept;to=$AgentId;authority='independent-parent-merge-verifier'})
    [void]$relations.Add([pscustomobject][ordered]@{type='return';from=$AgentId;to='global-experience-agent';authority='parent-save-point'})
}
if ($kind -eq 'concept') {
    foreach ($owner in $owners) { [void]$relations.Add([pscustomobject][ordered]@{type='composition';from=$AgentId;to=[string]$owner;authority='owner-contract-preserved'}) }
}
if ($kind -eq 'specialist') {
    foreach ($link in @($network.connections | Where-Object { $_.from -eq $AgentId -or $_.to -eq $AgentId })) {
        [void]$relations.Add([pscustomobject][ordered]@{type='handoff';from=[string]$link.from;to=[string]$link.to;artifact=[string]$link.artifact;event=[string]$link.event;authority='evidence-only-owner-route'})
    }
}
$sharedInformation = @($policy.shared_information_units | Where-Object { $kind -in @($_.applies_to) } | ForEach-Object {
    [pscustomobject][ordered]@{id=[string]$_.id;sources=@($_.sources);access=[string]$_.access;consumer_rule=[string]$_.consumer_rule}
})
$sharedFunctional = @($policy.shared_functional_units | Where-Object { $kind -in @($_.applies_to) } | ForEach-Object {
    [pscustomobject][ordered]@{id=[string]$_.id;sources=@($_.sources);invocation=[string]$_.invocation;write_rule=[string]$_.write_rule}
})
foreach ($unit in @($sharedInformation + $sharedFunctional)) {
    [void]$relations.Add([pscustomobject][ordered]@{type='evidence-subscription';from=[string]$unit.id;to=$AgentId;authority='read-or-owner-routed-only'})
}
$collaborationModes = @($policy.collaboration_modes | Where-Object { $kind -in @($_.applies_to) } | ForEach-Object {
    [pscustomobject][ordered]@{id=[string]$_.id;use_when=[string]$_.use_when;requires=@($_.requires);forbids=@($_.forbids)}
})
$selectedMode = [string]$policy.mode_selection.default
$modeReason = 'smallest sufficient mode for one bounded owner route'
if ($Goal -match 'parallel|independent lane|disjoint write|concurrent') {
    if ('parallel-isolated' -in @($collaborationModes.id)) { $selectedMode = 'parallel-isolated'; $modeReason = 'goal requests independent lanes and the profile permits isolated parallel work' }
} elseif ($Goal -match 'quota|heartbeat|multi-turn|long-running|continue until|resume') {
    if ('long-trajectory' -in @($collaborationModes.id)) { $selectedMode = 'long-trajectory'; $modeReason = 'goal contains durable multi-turn trajectory signals' }
} elseif ($Goal -match 'propos|executor|verif|independent review') {
    if ('proposer-executor-verifier' -in @($collaborationModes.id)) { $selectedMode = 'proposer-executor-verifier'; $modeReason = 'goal requires separated proposal, execution, and verification' }
} elseif ($Goal -match 'handoff|cross-owner|sequential') {
    if ('sequential-handoff' -in @($collaborationModes.id)) { $selectedMode = 'sequential-handoff'; $modeReason = 'goal crosses owner boundaries in a named order' }
} elseif ($owners.Count -gt 1 -and 'lead-specialist-reviewer-recorder' -in @($collaborationModes.id)) {
    $selectedMode = 'lead-specialist-reviewer-recorder'
    $modeReason = 'profile composes multiple canonical owners and needs explicit coordination and recording'
}

if ([string]::IsNullOrWhiteSpace($ErrorFeedbackIndexPath)) { $ErrorFeedbackIndexPath = Join-Path $root ([string]$policy.error_feedback_exchange.index) }
$familySignals = @($policy.goal_family_patterns | Where-Object { -not [string]::IsNullOrWhiteSpace($Goal) -and $Goal -match [string]$_.pattern } | ForEach-Object { [string]$_.family } | Sort-Object -Unique)
$similarErrors = @()
$activeAlerts = @()
$indexStatus = 'missing'
if (Test-Path -LiteralPath $ErrorFeedbackIndexPath -PathType Leaf) {
    $index = Get-Content -LiteralPath $ErrorFeedbackIndexPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $indexStatus = 'loaded'
    $scored = @(
        foreach ($error in @($index.errors)) {
            $basis = New-Object System.Collections.Generic.List[string]
            $score = 0
            if ([string]$error.module -in $owners) { $score += 4; [void]$basis.Add('same-owner') }
            if ([string]$error.incident_family -in $familySignals) { $score += 3; [void]$basis.Add('goal-incident-family') }
            if ([string]$error.root_cause_family -and [string]$error.root_cause_family -ne 'undetermined-cause') { $score += 1; [void]$basis.Add('classified-root-cause') }
            if ($score -le 0) { continue }
            [pscustomobject][ordered]@{
                id = [string]$error.id
                status = [string]$error.status
                severity = [string]$error.severity
                module = [string]$error.module
                component = [string]$error.component
                incident_family = [string]$error.incident_family
                root_cause_family = [string]$error.root_cause_family
                remediation_strategy = [string]$error.remediation_strategy
                relation_basis = @($basis.ToArray())
                relation_score = $score
                created_at = [string]$error.created_at
            }
        }
    )
    $limit = [int]$policy.error_feedback_exchange.maximum_references_per_snapshot
    $similarErrors = @($scored | Where-Object status -in @($policy.error_feedback_exchange.reusable_statuses) | Sort-Object @{Expression='relation_score';Descending=$true}, @{Expression='created_at';Descending=$true} | Select-Object -First $limit)
    $activeAlerts = @($scored | Where-Object status -in @($policy.error_feedback_exchange.active_alert_statuses) | Sort-Object @{Expression='relation_score';Descending=$true}, @{Expression='created_at';Descending=$true} | Select-Object -First $limit)
}

[pscustomobject][ordered]@{
    schema_version = 1
    status = 'adaptive'
    model = 'agent-relation-snapshot'
    generated_at = [DateTime]::UtcNow.ToString('o')
    agent_id = $AgentId
    agent_kind = $kind
    owners = @($owners)
    parent_concept = $parentConcept
    profile_resources = @($resources)
    relations = @($relations.ToArray())
    shared_information_units = $sharedInformation
    shared_functional_units = $sharedFunctional
    collaboration_modes = $collaborationModes
    selected_mode = $selectedMode
    selected_mode_reason = $modeReason
    error_feedback_exchange = [ordered]@{
        index_status = $indexStatus
        family_signals = $familySignals
        similar_verified_errors = $similarErrors
        active_alerts = $activeAlerts
        privacy_rule = [string]$policy.error_feedback_exchange.privacy_rule
        reuse_rule = [string]$policy.error_feedback_exchange.reuse_rule
        write_rule = [string]$policy.error_feedback_exchange.write_rule
    }
    evolution = [ordered]@{
        mode = [string]$policy.evolution.projection_mode
        automatic_changes_allowed = @($policy.evolution.automatic_changes_allowed)
        automatic_changes_forbidden = @($policy.evolution.automatic_changes_forbidden)
        canonical_change_gate = [string]$policy.evolution.canonical_change_gate
    }
    authority = [ordered]@{
        inherited_not_expanded = $true
        mode_is_not_authority = [bool]$policy.mode_selection.mode_is_not_authority
        owner_gates_preserved = $true
        write_surface_expansion = $false
    }
    sources = [ordered]@{
        policy = 'config/agent-relation-evolution-policy.json'
        policy_sha256 = Get-NormalizedSha256 $policyPath
        registry = 'config/global-experience-agent-registry.json'
        registry_sha256 = Get-NormalizedSha256 $registryPath
        owner_network = 'config/agent-owner-connections.json'
        owner_network_sha256 = Get-NormalizedSha256 $networkPath
        error_feedback_index = if ($indexStatus -eq 'loaded' -and $ErrorFeedbackIndexPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { ($ErrorFeedbackIndexPath.Substring($root.Length).TrimStart('\') -replace '\\','/') } else { $ErrorFeedbackIndexPath }
    }
} | ConvertTo-Json -Depth 14
