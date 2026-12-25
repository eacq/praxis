[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$policyPath = Join-Path $root 'config\agent-collaboration-workspace-policy.json'
$decisionContractPath = Join-Path $root 'config\agent-decision-request-contract.json'
$actionScriptPath = Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1'
$decisionStorePath = Join-Path $root 'scripts\Invoke-AgentDecisionRequestStore.ps1'
$plansPath = Join-Path $root '.codex\project\agent-collaboration-workspace\task-plans.json'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

foreach ($path in @($policyPath, $decisionContractPath, $actionScriptPath, $decisionStorePath)) {
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) "Required workspace action file is missing: $path"
}

$policy = [IO.File]::ReadAllText($policyPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
$contract = [IO.File]::ReadAllText($decisionContractPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
$actionScript = [IO.File]::ReadAllText($actionScriptPath, [Text.UTF8Encoding]::new($false))
$decisionStore = [IO.File]::ReadAllText($decisionStorePath, [Text.UTF8Encoding]::new($false))

# 1. Every typed action in the policy carries a complete annotation.
$handler = $policy.action_annotations
$actions = $handler.actions.PSObject.Properties
$names = @($actions.Name)
Assert-True ($names.Count -ge 20) "The workspace policy must annotate at least 20 typed actions; found $($names.Count)."
Assert-True ([int]$handler.action_count -eq $names.Count) 'action_count must match the annotated action list.'
foreach ($actionName in @('AskWorkItem', 'AnswerDecision', 'CreateWorkItem', 'ArchiveWorkItem', 'Continue')) {
    Assert-True ($names -contains $actionName) "The workspace policy must annotate the '$actionName' action."
}
foreach ($property in $actions) {
    $action = [string]$property.Name
    $annotation = $property.Value
    foreach ($field in @('kind', 'confirmation', 'reversible', 'durability')) {
        $fieldProperty = $annotation.PSObject.Properties[$field]
        Assert-True ($null -ne $fieldProperty -and -not [string]::IsNullOrWhiteSpace([string]$fieldProperty.Value)) "Action '$action' is missing annotation field '$field'."
    }
    $kind = [string]$annotation.kind
    Assert-True ($kind -in @('read-only', 'mutating', 'executing')) "Action '$action' has an unsupported annotated kind '$kind'."
    Assert-True ([string]$annotation.confirmation -in @('none', 'explicit')) "Action '$action' has an unsupported confirmation policy '$($annotation.confirmation)'."
}
Assert-True (@($handler.destructive_actions) -contains 'Continue') 'Continue must stay in the destructive action list.'
foreach ($destructive in @($handler.destructive_actions)) {
    $entry = $handler.actions.PSObject.Properties[[string]$destructive]
    Assert-True ($null -ne $entry) "Destructive action '$destructive' has no annotation."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$entry.Value.rollback_hint)) "Destructive action '$destructive' must explain how to recover."
}

# 2. The action bridge exposes the decision lifecycle and reuses the decision store.
foreach ($needle in @('AnswerDecision', 'Invoke-DecisionStore', 'decision_request_id', 'AcceptanceCriteriaJson', 'DependsOnJson', 'MilestonesJson')) {
    Assert-True ($actionScript.Contains($needle)) "The action bridge does not implement '$needle'."
}
Assert-True ($actionScript.Contains("'-Kind', 'ask'")) 'AskWorkItem must persist a decision request of kind ask.'
Assert-True ($actionScript.Contains('execution_authorized = $false')) 'Answering a decision must record that it does not authorize execution.'

# 3. The decision store stays the single writer for decision requests.
foreach ($needle in @('decision-requests.json', 'pending', 'answered', 'expired')) {
    Assert-True ($decisionStore.Contains($needle)) "The decision store does not reference '$needle'."
}

# 4. Decision contract response rules cover every response shape.
$responseRules = $contract.response_rules
Assert-True ($null -ne $responseRules) 'The decision request contract is missing response_rules.'
foreach ($ruleName in @('answer', 'approved-or-rejected', 'selected-option', 'confirmed-or-declined', 'invariant')) {
    Assert-True ($null -ne $responseRules.PSObject.Properties[$ruleName]) "The decision contract is missing response rules for '$ruleName'."
}
Assert-True (@($responseRules.answer.required) -contains 'answer_text') 'An answer response must require answer_text.'
Assert-True (@($responseRules.'approved-or-rejected'.reject_requires) -contains 'reason') 'A rejected approval must require a reason.'
Assert-True (@($responseRules.'confirmed-or-declined'.decline_requires) -contains 'reason') 'A declined confirmation must require a reason.'
Assert-True ([string]$responseRules.invariant -match 'never implies') 'Response rules must state that a response never implies executed authority.'
$requestKinds = @($contract.request_kinds | ForEach-Object { if ($_ -is [string]) { $_ } else { $k = $_.PSObject.Properties["kind"]; if ($k) { [string]$k.Value } else { $i = $_.PSObject.Properties["id"]; if ($i) { [string]$i.Value } else { [string]$_.name } } } })

# 5. The plan store keeps authored planning input (acceptance, dependencies, milestones) verbatim.
if (Test-Path -LiteralPath $plansPath -PathType Leaf) {
    $store = [IO.File]::ReadAllText($plansPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
    Assert-True ([int]$store.schema_version -eq 2) 'The task plan store must stay on schema version 2.'
    foreach ($item in @($store.work_items)) {
        foreach ($field in @('acceptance_criteria', 'depends_on', 'milestones')) {
            $property = $item.PSObject.Properties[$field]
            if ($null -eq $property) { continue }
            Assert-True ($property.Value -isnot [string]) "Work item '$($item.id)' field '$field' must stay a structured list."
        }
    }
}

$summary = [ordered]@{
    status = 'passed'
    annotated_actions = $names.Count
    decision_kinds = $requestKinds
    destructive_actions = @($handler.destructive_actions)
    bridge_features = @('ask-persistence', 'answer-decision', 'authored-planning-input')
}
$summary | ConvertTo-Json -Depth 6 -Compress
