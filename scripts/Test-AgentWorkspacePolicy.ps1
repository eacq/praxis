[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Workspace policy input missing: $Path" }
    return ([IO.File]::ReadAllText($Path, $utf8Strict) | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$policyPath = Join-Path $root 'config\agent-collaboration-workspace-policy.json'
$policy = Read-Json $policyPath
Assert-True ([int]$policy.schema_version -eq 4) 'Workspace policy must be schema_version 4.'
Assert-True ([string]$policy.status -eq 'active') 'Workspace policy must stay active.'
Assert-True ([string]$policy.unregistered_contract_behavior -ceq 'reject-with-explicit-error') 'Unregistered contract behavior must reject explicitly.'

$registry = @($policy.contract_registry)
Assert-True ($registry.Count -eq 5) 'Workspace policy must register exactly five platform contracts.'
$registryIds = @($registry | ForEach-Object { [string]$_.id })
Assert-True (@($registryIds | Sort-Object -Unique).Count -eq 5) 'Registered contract ids must be unique.'
foreach ($required in @('agent-optimization-assessment', 'agent-work-item-planning', 'agent-decision-request', 'agent-resource-evidence', 'agent-owner-capability')) {
    Assert-True ($registryIds -contains $required) "Workspace policy does not register $required."
}

$registeredVersions = @{}
foreach ($entry in $registry) {
    $id = [string]$entry.id
    $path = Join-Path $root ([string]$entry.path)
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) "Registered contract path is missing for $id."
    $contract = Read-Json $path
    $liveVersion = [int]$contract.schema_version
    Assert-True ($liveVersion -eq [int]$entry.schema_version) "Registered schema version for $id is stale against the contract file."
    Assert-True ([string]$contract.status -ceq 'active') "Contract $id must be active."
    Assert-True ([string]$entry.owner -match '^codex-[a-z-]+$') "Registry entry $id must name a codex owner."
    Assert-True ($registryIds -contains $id) "Registry entry $id lost its identity."
    $registeredVersions[$id] = $liveVersion
}

$allowlist = $policy.extension_allowlist
Assert-True ($null -ne $allowlist) 'Workspace policy must declare an extension allowlist.'
Assert-True ([string]$allowlist.behavior_on_unregistered -ceq 'reject-with-explicit-error') 'Unknown extension kinds must be rejected.'
$kinds = @($allowlist.kinds)
Assert-True ($kinds.Count -ge 6) 'Extension allowlist must keep at least six kinds.'
$kindNames = @($kinds | ForEach-Object { [string]$_.kind })
Assert-True (@($kindNames | Sort-Object -Unique).Count -eq $kindNames.Count) 'Extension kind names must be unique.'
foreach ($kind in $kinds) {
    Assert-True ($registryIds -contains [string]$kind.contract) "Extension kind $($kind.kind) points at an unregistered contract."
}
foreach ($requiredKind in @('graph_provider', 'rerun_policy_provider', 'decision_request_kind', 'resource_evidence_kind', 'capability_descriptor_field')) {
    Assert-True ($kindNames -contains $requiredKind) "Extension allowlist lost $requiredKind."
}

$verification = $policy.verification
$contractTests = @($verification.contract_tests)
Assert-True ($contractTests.Count -eq 5) 'Workspace policy must list five contract tests.'
foreach ($test in $contractTests) {
    Assert-True (Test-Path -LiteralPath (Join-Path $root ([string]$test)) -PathType Leaf) "Contract test path is missing: $test"
}
$workspaceTests = @($verification.tests)
Assert-True ($workspaceTests.Count -ge 7) 'Workspace verification must keep the existing test set.'
$requiredChecks = @($verification.required_checks)
Assert-True ($requiredChecks.Count -ge 14) 'Workspace verification must keep at least fourteen required checks.'
foreach ($pathField in @('runtime_source_snapshot', 'workspace_projection', 'react_host_view', 'static_view_fallback', 'attempt_queue_slice', 'launcher')) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$verification.$pathField)) "Workspace verification field $pathField must stay populated."
}

$stable = $policy.stable_projection
Assert-True ([string]$stable.completion_rule -match 'Attempt') 'Stable projection must keep the attempt-completion rule.'
Assert-True ([int]$stable.maximum_timeline_events -ge 200) 'Stable projection must keep a bounded timeline.'
Assert-True (@($stable.work_item_statuses).Count -ge 7) 'Stable projection must keep the work item vocabulary.'
Assert-True (@($stable.attempt_statuses).Count -ge 8) 'Stable projection must keep the attempt vocabulary.'

$interaction = $policy.interaction_model
Assert-True (@($interaction.operation_mapping.PSObject.Properties).Count -ge 8) 'Interaction model must keep at least eight typed operations.'
$actions = @($interaction.operation_mapping.PSObject.Properties | ForEach-Object { [string]$_.Name })
Assert-True ($actions -contains 'final_review') 'Interaction model must keep the final review action.'

$overlay = $policy.native_runtime_overlay
Assert-True ([string]$overlay.unknown_version_behavior -ceq 'refuse') 'Native overlay must refuse unknown versions.'
Assert-True (-not [bool]$overlay.official_package_modified) 'Native overlay must not modify the official package.'
Assert-True ([string]$overlay.native_route -match '^/') 'Native overlay must keep an absolute native route.'

$dynamic = $policy.dynamic_evolution
Assert-True (@($dynamic.lifecycle).Count -ge 6) 'Dynamic evolution lifecycle must keep its stages.'
Assert-True (@($dynamic.automatic_changes_forbidden).Count -ge 6) 'Dynamic evolution must keep its forbidden automatic changes.'

$annotations = $policy.action_annotations
Assert-True ($null -ne $annotations) 'Workspace policy must declare action annotations.'
$actionMap = $annotations.actions
$expectedActions = @('Refresh', 'InspectRecovery', 'QueueList', 'CreateWorkItem', 'ArchiveWorkItem', 'PlanWorkItem', 'DecomposeWorkItem', 'MoveWorkItem', 'UpdateWorkItemSettings', 'AskWorkItem', 'SaveWorkItem', 'Continue', 'Resume', 'RouteOwner', 'RepairError', 'RepairErrorCluster', 'DecisionRequestNew', 'DecisionRequestAnswer', 'DecisionRequestExpire')
Assert-True (@($actionMap.PSObject.Properties).Count -ge 20) 'Action annotations must cover every typed action, including AnswerDecision.'
foreach ($action in $expectedActions) {
    $entry = $actionMap.PSObject.Properties[$action]
    Assert-True ($null -ne $entry) "Action annotation is missing for $action."
    $kind = [string]$entry.Value.kind
    $confirmation = [string]$entry.Value.confirmation
    $durability = [string]$entry.Value.durability
    Assert-True (@($annotations.kinds) -contains $kind) "Action $action has an unknown kind: $kind"
    Assert-True (@('none', 'explicit') -contains $confirmation) "Action $action has an unknown confirmation mode: $confirmation"
    Assert-True (@('none', 'plan-store', 'durable-state') -contains $durability) "Action $action has an unknown durability: $durability"
    if ($kind -eq 'read-only') {
        Assert-True ([bool]$entry.Value.reversible) "Read-only action $action must stay reversible."
        Assert-True ($durability -eq 'none') "Read-only action $action must not claim durability."
    }
}
$destructive = @($annotations.destructive_actions)
foreach ($action in @('ArchiveWorkItem', 'Continue', 'Resume')) {
    Assert-True ($destructive -contains $action) "Destructive action list lost $action."
    Assert-True ([string]$actionMap.PSObject.Properties[$action].Value.confirmation -ceq 'explicit') "Destructive action $action must require explicit confirmation."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$actionMap.PSObject.Properties[$action].Value.rollback_hint)) "Destructive action $action must carry a rollback hint."
}
Assert-True ([string]$actionMap.PSObject.Properties['QueueList'].Value.kind -ceq 'read-only') 'QueueList must stay read-only.'
Write-Output 'Agent workspace policy v4 contract test passed.'
