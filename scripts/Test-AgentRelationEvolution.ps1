[CmdletBinding()]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-relation-evolution-policy.json'
$snapshotProvider = Join-Path $root 'agent\40-runtime\Get-AgentRelationSnapshot.ps1'
$syncController = Join-Path $root 'agent\80-maintenance\Sync-AgentRelationEvolution.ps1'
foreach($path in @($policyPath,$snapshotProvider,$syncController)){if(-not(Test-Path -LiteralPath $path -PathType Leaf)){throw "Agent relation test input is missing: $path"}}
$policy=Get-Content $policyPath -Raw -Encoding UTF8|ConvertFrom-Json
foreach($kind in @('root','specialist','concept','child')){if($kind -notin @($policy.layers.id)){throw "Agent relation policy is missing layer: $kind"}}
foreach($relation in @('affiliation','composition','delegation','handoff','evidence-subscription','verification','return')){if($relation -notin @($policy.relation_types.id)){throw "Agent relation policy is missing relation type: $relation"}}
foreach($mode in @('single-owner','sequential-handoff','parallel-isolated','proposer-executor-verifier','lead-specialist-reviewer-recorder','long-trajectory')){if($mode -notin @($policy.collaboration_modes.id)){throw "Agent relation policy is missing collaboration mode: $mode"}}
if(@($policy.shared_information_units).Count -ne 4 -or @($policy.shared_functional_units).Count -ne 4 -or @($policy.collaboration_modes).Count -ne 6){throw 'Agent relation evolution changed the stable 4 information unit, 4 functional unit, or 6 collaboration mode topology.'}
$workspacePolicyPath=Join-Path $root 'config\agent-collaboration-workspace-policy.json'
$workspacePolicy=Get-Content $workspacePolicyPath -Raw -Encoding UTF8|ConvertFrom-Json
if($workspacePolicy.model -ne 'agent-collaboration-workspace-policy' -or -not $workspacePolicy.ui.mutation_endpoints -or [string]$workspacePolicy.native_runtime_overlay.bridge -notmatch 'action channel'){throw 'Agent Collaboration Workspace policy is invalid or missing its bounded action adapter.'}
$projectionUnit=@($policy.shared_functional_units|Where-Object id -eq 'shared-relation-projection')[0]
foreach($source in @('config/agent-collaboration-workspace-policy.json','agent/40-runtime/Get-AgentRuntimeSourceSnapshot.ps1','agent/40-runtime/Get-AgentCollaborationWorkspace.ps1','agent/80-maintenance/New-AgentCollaborationWorkspaceView.ps1')){if($source -notin @($projectionUnit.sources)){throw "Shared relation projection is missing workspace source: $source"}}
if(-not $policy.mode_selection.mode_is_not_authority -or 'expand authority' -notin @($policy.evolution.automatic_changes_forbidden) -or 'switch a provider or mutate live runtime routing' -notin @($policy.evolution.automatic_changes_forbidden)){throw 'Agent relation evolution can be mistaken for authority or provider-routing expansion.'}

$testRoot=Join-Path $root ('.runtime\tmp\agent-relation-'+[guid]::NewGuid().ToString('N'))
$fixtureIndex=Join-Path $testRoot 'error-index.json'
$stateRoot=Join-Path $testRoot 'state'
New-Item -ItemType Directory -Force -Path $testRoot|Out-Null
try{
    $fixture=[ordered]@{schema_version=1;generated_at=[DateTime]::UtcNow.ToString('o');errors=@(
        [ordered]@{id='ERR-20260810-ABCDEF01';created_at='2026-08-10T00:00:00Z';status='verified';severity='high';module='codex-error-feedback';component='child-route';symptom='PRIVATE TEXT MUST NOT ENTER SNAPSHOT';incident_family='agent-routing-lifecycle';root_cause_family='ownership-or-scope-mismatch';remediation_strategy='targeted-code-fix'},
        [ordered]@{id='ERR-20260810-ABCDEF02';created_at='2026-08-10T00:00:01Z';status='observed';severity='high';module='codex-image-workflow';component='encoding';symptom='ANOTHER PRIVATE TEXT';incident_family='encoding-decoding';root_cause_family='encoding-contract-mismatch';remediation_strategy='source-encoding-normalization'}
    )}
    [IO.File]::WriteAllText($fixtureIndex,(($fixture|ConvertTo-Json -Depth 8)+[Environment]::NewLine),[Text.UTF8Encoding]::new($false))
    $child=& $snapshotProvider -RepositoryRoot $root -AgentId 'issue-fix-agent' -Goal 'repair an Agent child relationship routing failure' -ErrorFeedbackIndexPath $fixtureIndex|ConvertFrom-Json
    if($child.status -ne 'adaptive' -or $child.agent_kind -ne 'child' -or $child.parent_concept -ne 'long-running-trajectory-agent'){throw 'Named child relation snapshot did not preserve affiliation.'}
    if('shared-error-taxonomy' -notin @($child.shared_information_units.id) -or 'shared-error-feedback-routing' -notin @($child.shared_functional_units.id)){throw 'Child relation snapshot did not receive shared error units.'}
    if('proposer-executor-verifier' -notin @($child.collaboration_modes.id)){throw 'Child relation snapshot did not expose eligible collaboration modes.'}
    foreach($requiredRelation in @('affiliation','delegation','verification','return','evidence-subscription')){if($requiredRelation -notin @($child.relations.type)){throw "Child relation snapshot is missing relation: $requiredRelation"}}
    $unknownRelations=@($child.relations.type|Where-Object{$_ -notin @($policy.relation_types.id)}|Sort-Object -Unique)
    if($unknownRelations.Count -gt 0){throw "Child relation snapshot emitted undeclared relation types: $($unknownRelations -join ', ')"}
    if('ERR-20260810-ABCDEF01' -notin @($child.error_feedback_exchange.similar_verified_errors.id)){throw 'Child relation snapshot did not share the similar verified error reference.'}
    $snapshotText=$child|ConvertTo-Json -Depth 14
    if($snapshotText -match 'PRIVATE TEXT|ANOTHER PRIVATE TEXT'){throw 'Agent relation snapshot leaked raw error wording.'}
    if(-not $child.authority.inherited_not_expanded -or $child.authority.write_surface_expansion){throw 'Agent relation snapshot expanded child authority or write surfaces.'}

    $rootSnapshot=& $snapshotProvider -RepositoryRoot $root -AgentId 'global-experience-agent' -Goal 'coordinate Agent collaboration' -ErrorFeedbackIndexPath $fixtureIndex|ConvertFrom-Json
    $concept=& $snapshotProvider -RepositoryRoot $root -AgentId 'experience-memory-agent' -Goal 'share error learning' -ErrorFeedbackIndexPath $fixtureIndex|ConvertFrom-Json
    $specialist=& $snapshotProvider -RepositoryRoot $root -AgentId 'codex-error-feedback' -Goal 'classify similar errors' -ErrorFeedbackIndexPath $fixtureIndex|ConvertFrom-Json
    if($rootSnapshot.agent_kind -ne 'root' -or $concept.agent_kind -ne 'concept' -or $specialist.agent_kind -ne 'specialist'){throw 'Agent relation snapshot did not resolve all registered Agent layers.'}
    if(@($concept.relations|Where-Object type -eq 'composition').Count -lt 1 -or @($specialist.relations|Where-Object type -eq 'handoff').Count -lt 1){throw 'Concept composition or specialist handoff relations are missing.'}
    if($concept.selected_mode -ne 'lead-specialist-reviewer-recorder'){throw 'Multi-owner concept did not adapt to its coordination mode.'}
    $trajectory=& $snapshotProvider -RepositoryRoot $root -AgentId 'issue-fix-agent' -Goal 'continue this multi-turn repair with quota and heartbeat until complete' -ErrorFeedbackIndexPath $fixtureIndex|ConvertFrom-Json
    if($trajectory.selected_mode -ne 'long-trajectory'){throw 'Child relation snapshot did not adapt to long-trajectory collaboration.'}

    $sync=& $syncController -RepositoryRoot $root|ConvertFrom-Json
    if($sync.status -ne 'synchronized' -or @($sync.changed_surfaces).Count -ne 0){throw 'Agent relation canonical surfaces are not synchronized.'}

    $fixtureConfig=Join-Path $testRoot 'config'
    New-Item -ItemType Directory -Force -Path $fixtureConfig | Out-Null
    foreach($file in 'agent-relation-evolution-policy.json','minimal-agent-template.json','global-experience-agent-registry.json','agent-system.json','agent-autonomous-capability-decision-policy.json','agent-intent-policy.json'){
        Copy-Item -LiteralPath (Join-Path $root "config/$file") -Destination $fixtureConfig
    }
    $intentPath=Join-Path $fixtureConfig 'agent-intent-policy.json'
    $fixtureIntent=Get-Content $intentPath -Raw -Encoding UTF8|ConvertFrom-Json
    $fixtureIntent|ConvertTo-Json -Depth 60 -Compress|Set-Content $intentPath -Encoding UTF8
    $formatted=& $syncController -RepositoryRoot $testRoot | ConvertFrom-Json
    if($formatted.status -ne 'synchronized'){throw 'JSON layout alone triggered a relation rewrite.'}
    $targetRoute=@($fixtureIntent.routes | Where-Object intent -eq 'request-agent-relation-evolution')[0]
    $targetRoute.utterances=@($targetRoute.utterances|Where-Object {$_ -cne $policy.verification.regression_prompt_zh})
    $fixtureIntent|ConvertTo-Json -Depth 60 -Compress|Set-Content $intentPath -Encoding UTF8
    $missing=& $syncController -RepositoryRoot $testRoot | ConvertFrom-Json
    if($missing.status -ne 'drift' -or @($missing.changed_surfaces).Count -ne 1 -or $missing.changed_surfaces[0] -ne 'config/agent-intent-policy.json'){
        throw 'Missing regression request was not isolated to the intent policy.'
    }

    [pscustomobject][ordered]@{status='passed';model=$policy.model;layers=@($policy.layers).Count;relation_types=@($policy.relation_types).Count;shared_information_units=@($policy.shared_information_units).Count;shared_functional_units=@($policy.shared_functional_units).Count;collaboration_modes=@($policy.collaboration_modes).Count;redacted_similar_error_sharing=$true;authority_expansion=$false}|ConvertTo-Json -Depth 6
}finally{if(Test-Path -LiteralPath $testRoot){Remove-Item -LiteralPath $testRoot -Recurse -Force}}
