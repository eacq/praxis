[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Decision request contract missing: $Path" }
    $text = [IO.File]::ReadAllText($Path, $utf8Strict)
    if ($text.Length -eq 0) { throw "Decision request contract empty: $Path" }
    return ($text | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$contractPath = Join-Path $root 'config\agent-decision-request-contract.json'
$contract = Read-Json $contractPath

Assert-True ($contract.schema_version -eq 2) 'Decision request contract schema_version must be 2.'
Assert-True ($contract.status -eq 'active') 'Decision request contract status must be active.'
Assert-True ($contract.model -ceq 'agent-decision-request-contract') 'Decision request contract model must be agent-decision-request-contract.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$contract.canonical_term)) 'Decision request contract needs a canonical_term.'

$statuses = @($contract.statuses)
Assert-True ($statuses.Count -eq 5) 'Decision request contract must declare 5 statuses.'
foreach ($required in @('pending', 'answered', 'expired', 'cancelled', 'superseded')) {
    Assert-True ($statuses -contains $required) "Decision request contract is missing status $required."
}

$transitions = @($contract.transitions)
Assert-True ($transitions.Count -ge 4) 'Decision request contract needs at least 4 transitions.'
$terminal = @('answered', 'expired', 'cancelled', 'superseded')
$reachable = New-Object System.Collections.Generic.HashSet[string]
foreach ($transition in $transitions) {
    Assert-True ($statuses -contains $transition.from) "Unknown transition source: $($transition.from)"
    Assert-True ($statuses -contains $transition.to) "Unknown transition target: $($transition.to)"
    Assert-True ($transition.from -eq 'pending') "Only pending requests may transition; found $($transition.from)."
    Assert-True ($terminal -contains $transition.to) "Transition target must be terminal; found $($transition.to)."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$transition.action)) 'Transition needs an action name.'
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$transition.authority)) 'Transition needs an authority.'
    $null = $reachable.Add([string]$transition.to)
}
foreach ($status in $terminal) {
    Assert-True ($reachable.Contains($status)) "Terminal status $status is not reachable."
}

$kinds = @($contract.request_kinds)
Assert-True ($kinds.Count -eq 4) 'Decision request contract must declare 4 request kinds.'
$fields = @($contract.request_fields)
$stable = @($contract.stable_fields)
foreach ($kind in $kinds) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$kind.id)) 'Request kind needs an id.'
    Assert-True (@($kind.required).Count -gt 0) "Request kind $($kind.id) needs required fields."
    foreach ($requiredField in @($kind.required)) {
        Assert-True ($fields -contains $requiredField) "Request kind $($kind.id) requires undeclared field $requiredField."
    }
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$kind.response_shape)) "Request kind $($kind.id) needs a response_shape."
}
foreach ($field in $fields) { Assert-True ($stable -contains $field) "stable_fields must include request field $field." }
Assert-True ($stable -contains 'response') 'stable_fields must include the response envelope.'
foreach ($field in @($contract.response_fields)) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$field)) 'Response field names must be non-empty.'
}
foreach ($field in @($contract.scope_fields)) { Assert-True (-not [string]::IsNullOrWhiteSpace([string]$field)) 'Scope field names must be non-empty.' }

$idempotency = $contract.idempotency
Assert-True ([string]$idempotency.key_field -ceq 'idempotency_key') 'Idempotency key field must be idempotency_key.'
Assert-True ([string]$idempotency.duplicate_behavior -ceq 'return-existing') 'Duplicate requests must return the existing request.'
Assert-True ([string]$idempotency.conflict_behavior -ceq 'reject') 'Conflicting duplicate requests must be rejected.'
Assert-True ([int]$idempotency.window_hours -gt 0) 'Idempotency window must be positive.'

$retention = $contract.retention
Assert-True ($statuses -contains [string]$retention.expired_status) 'Retention expired_status must be a declared status.'
Assert-True ([string]$retention.prune_behavior -ceq 'mark-expired-not-delete') 'Retention must mark expired requests instead of deleting them.'
Assert-True ([int]$retention.max_age_hours -gt 0) 'Retention max_age_hours must be positive.'

$authority = $contract.authority
Assert-True ([string]$authority.execution -ceq 'never-implied-by-a-response') 'A decision response must never imply execution authority.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$authority.note)) 'Authority note must explain the boundary.'

$compatibility = $contract.compatibility
Assert-True ($compatibility.unknown_fields_tolerated -eq $true) 'Unknown decision request fields must be tolerated.'
Assert-True ($compatibility.state_is_append_only -eq $true) 'Decision request state must be append-only.'
Assert-True ($compatibility.transition_requires_typed_action -eq $true) 'Transitions must require a typed action.'
Assert-True ($compatibility.duplicate_request_returns_existing -eq $true) 'Duplicate requests must return the existing record.'

$extensions = $contract.extension_points
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$extensions.descriptor_contract)) 'Extension points need a descriptor contract.'
foreach ($property in $extensions.PSObject.Properties) {
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$property.Value)) "Extension point $($property.Name) must be described."
}
Assert-True (@($contract.invalidation_conditions).Count -ge 3) 'Contract needs at least 3 invalidation conditions.'

function Test-RequestShape($request, $kindId) {
    $kind = @($kinds | Where-Object { $_.id -eq $kindId })[0]
    foreach ($requiredField in @($kind.required)) {
        $value = $request.$requiredField
        if ($null -eq $value -or ([string]$value).Length -eq 0) { throw "Request of kind $kindId is missing $requiredField." }
    }
    if ($request.kind -ne $kindId) { throw "Request kind mismatch: $($request.kind) vs $kindId." }
    return $true
}

$goodFixture = [pscustomobject]@{
    request_id     = 'DR-20261028-0001'
    kind           = 'ask'
    status         = 'pending'
    scope          = [pscustomobject]@{ work_item_id = 'WORK-1'; owner = 'codex-architecture-iteration' }
    requester      = [pscustomobject]@{ kind = 'owner'; id = 'codex-architecture-iteration' }
    question       = 'Should the projection expose the planning graph before the contract lands?'
    options        = @()
    created_at     = '2026-10-28T01:00:00Z'
    expires_at     = '2026-11-04T01:00:00Z'
    idempotency_key = 'work-1-ask-graph-before-contract'
    evidence       = @()
}
$null = Test-RequestShape $goodFixture 'ask'

$unknownTolerated = $goodFixture.PSObject.Copy()
$unknownTolerated | Add-Member -NotePropertyName future_extension -NotePropertyValue 'kept' -Force
$null = Test-RequestShape $unknownTolerated 'ask'

$rejected = $false
try {
    $badFixture = $goodFixture.PSObject.Copy()
    $badFixture.PSObject.Properties.Remove('question')
    $null = Test-RequestShape $badFixture 'ask'
} catch { $rejected = $true }
Assert-True $rejected 'A request missing its question must be rejected.'

$actionBridge = Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1'
Assert-True (Test-Path -LiteralPath $actionBridge -PathType Leaf) 'Workspace action bridge is missing.'
$bridgeText = [IO.File]::ReadAllText($actionBridge, $utf8Strict)
Assert-True ($bridgeText -match "'AskWorkItem'") 'Workspace action bridge must still accept AskWorkItem.'
Assert-True ($bridgeText -match "'SaveWorkItem'") 'Workspace action bridge must still accept SaveWorkItem.'

$validation = New-Object System.Collections.Generic.List[string]
$validation.Add('schema-version-2') | Out-Null
$validation.Add('statuses-terminal-and-reachable') | Out-Null
$validation.Add('request-kinds-cover-required-fields') | Out-Null
$validation.Add('idempotency-conflict-rejects') | Out-Null
$validation.Add('retention-marks-expired') | Out-Null
$validation.Add('authority-never-implies-execution') | Out-Null
$validation.Add('unknown-field-tolerated') | Out-Null
$validation.Add('missing-required-field-rejected') | Out-Null
$validation.Add('action-bridge-ask-work-item-present') | Out-Null

[pscustomobject]@{
    status              = 'passed'
    model               = 'agent-decision-request-contract'
    contract            = 'config/agent-decision-request-contract.json'
    schema_version      = [int]$contract.schema_version
    request_kind_count  = $kinds.Count
    status_count        = $statuses.Count
    transition_count    = $transitions.Count
    checks              = $validation
} | ConvertTo-Json -Depth 5
