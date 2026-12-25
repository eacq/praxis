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
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Owner capability input missing: $Path" }
    return ([IO.File]::ReadAllText($Path, $utf8Strict) | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$contract = Read-Json (Join-Path $root 'config\agent-owner-capability-contract.json')
Assert-True ([int]$contract.schema_version -eq 1) 'Owner capability contract must be schema_version 1.'
Assert-True ([string]$contract.status -eq 'active') 'Owner capability contract must stay active.'

foreach ($field in @('capability_class', 'cost_class', 'subskill_count', 'non_triggers', 'resource_needs', 'verifier', 'rollback', 'next_authority_boundary')) {
    Assert-True (@($contract.capability_fields) -contains $field) "Capability field $field is missing from the contract."
}
foreach ($value in @('low', 'medium', 'high')) {
    Assert-True (@($contract.cost_class_values) -contains $value) "Cost class $value is missing from the contract."
}
Assert-True ([string]$contract.derivation.non_triggers.format -ceq '<owner-id>: <peer first trigger>') 'Non trigger format drifted.'
Assert-True ([int]$contract.derivation.non_triggers.peer_window -eq 2) 'Non trigger peer window must stay 2.'
Assert-True ([bool]$contract.derivation.non_triggers.self_reference_forbidden) 'Non triggers must forbid self reference.'
Assert-True ([string]$contract.derivation.resource_needs.basis_required -ceq 'derived-from-cost-class; not measured') 'Resource basis wording drifted.'
Assert-True ([string]$contract.derivation.verifier.gated -ceq 'scripts/Test-AgentHarnessContract.ps1') 'Gated verifier path drifted.'
Assert-True ([string]$contract.derivation.verifier.ungated -ceq 'scripts/Test-AgentOwnerConnections.ps1') 'Ungated verifier path drifted.'
Assert-True ([bool]$contract.compatibility.descriptors_do_not_grant_authority) 'Descriptors must not grant authority.'
Assert-True ([bool]$contract.compatibility.resource_needs_are_not_measurements) 'Resource needs must not be measurements.'
Assert-True ([bool]$contract.compatibility.derived_fields_are_recomputable) 'Derived fields must stay recomputable.'

$connections = Read-Json (Join-Path $root 'config\agent-owner-connections.json')
Assert-True ([int]$connections.schema_version -eq 2) 'Owner connections must be schema_version 2 after capability v2.'
$model = $connections.capability_model
Assert-True ([string]$model.contract -ceq 'config/agent-owner-capability-contract.json') 'Owner connections must point at the capability contract.'
Assert-True ([bool]$model.descriptor_projection_only) 'Capability model must stay projection-only.'
Assert-True ([bool]$model.descriptors_do_not_grant_authority) 'Capability model must not grant authority.'

$owners = @($connections.owners)
Assert-True ($owners.Count -eq 23) 'Owner registry must keep 23 owners.'
$ownerIds = @($owners | ForEach-Object { [string]$_.owner })
Assert-True (@($ownerIds | Sort-Object -Unique).Count -eq 23) 'Owner ids must stay unique.'

$costByClass = @{
    low = @(15, 8000)
    medium = @(45, 25000)
    high = @(90, 50000)
}
$expectedClasses = @{}
for ($i = 0; $i -lt $owners.Count; $i++) {
    $owner = $owners[$i]
    $id = [string]$owner.owner
    $capability = $owner.capability
    Assert-True ($null -ne $capability) "Owner $id lost its capability descriptor."
    foreach ($field in @('capability_class', 'cost_class', 'subskill_count', 'non_triggers', 'resource_needs', 'verifier', 'rollback', 'next_authority_boundary')) {
        Assert-True ($null -ne $capability.$field) "Owner $id capability field $field is missing."
    }

    $gate = [string]$owner.tool_gate
    $subskills = [int]$capability.subskill_count
    $expectedCost = if ($gate) { 'high' } elseif ($subskills -ge 4) { 'medium' } else { 'low' }
    Assert-True ([string]$capability.cost_class -ceq $expectedCost) "Owner $id cost class is not recomputable from its gate and subskill count."
    $expectedClasses[$id] = $expectedCost

    $expectedSubskills = 0
    $subskillRoot = Join-Path $root ('skills\' + $id + '\subskills')
    if (Test-Path -LiteralPath $subskillRoot -PathType Container) {
        $expectedSubskills = @(Get-ChildItem -LiteralPath $subskillRoot -Directory).Count
    }
    Assert-True ($subskills -eq $expectedSubskills) "Owner $id subskill count drifted from the skills directory."

    $expectedVerifier = if ($gate) { 'scripts/Test-AgentHarnessContract.ps1' } else { 'scripts/Test-AgentOwnerConnections.ps1' }
    Assert-True ([string]$capability.verifier -ceq $expectedVerifier) "Owner $id verifier does not follow its gate class."
    Assert-True (Test-Path -LiteralPath (Join-Path $root ([string]$capability.verifier)) -PathType Leaf) "Owner $id verifier path does not exist."

    $needs = $capability.resource_needs
    Assert-True ([string]$needs.basis -ceq 'derived-from-cost-class; not measured') "Owner $id resource basis must stay derived, not measured."
    $expected = $costByClass[[string]$capability.cost_class]
    Assert-True ([int]$needs.time_minutes -eq $expected[0]) "Owner $id time estimate does not follow its cost class."
    Assert-True ([int]$needs.tokens -eq $expected[1]) "Owner $id token estimate does not follow its cost class."

    $nonTriggers = @($capability.non_triggers)
    Assert-True ($nonTriggers.Count -eq 2) "Owner $id must declare exactly two non trigger peers."
    $peerIds = @($owners[($i + 1) % 23].owner, $owners[($i + 2) % 23].owner)
    for ($n = 0; $n -lt 2; $n++) {
        $entry = [string]$nonTriggers[$n]
        Assert-True ($entry -match '^[a-z0-9-]+: .+$') "Owner $id non trigger entry is malformed: $entry"
        $peer = ($entry -split ':', 2)[0].Trim()
        Assert-True ($peer -ceq $peerIds[$n]) "Owner $id non trigger peer does not follow the declared window."
        Assert-True ($peer -ne $id) "Owner $id must not list itself as a non trigger peer."
        Assert-True ($ownerIds -contains $peer) "Owner $id non trigger peer $peer is not a registered owner."
    }

    Assert-True ([string]$capability.rollback -match 'typed action') "Owner $id rollback must mention the typed action boundary."
    Assert-True ([string]$capability.next_authority_boundary -match 'gates') "Owner $id next authority boundary must mention gates."
    Assert-True (([string]$capability.rollback).Length -gt 20 -and ([string]$capability.next_authority_boundary).Length -gt 20) "Owner $id rollback or authority boundary is too thin."

    Assert-True ([string]$capability.capability_class -ceq [string]$owner.plane) "Owner $id capability class must mirror its plane."
}

$gated = @($owners | Where-Object { [string]$_.tool_gate }).Count
$ungated = $owners.Count - $gated
Assert-True ($gated -ge 1 -and $ungated -ge 1) 'Owner registry must keep both gated and ungated owners for verifier coverage.'

Write-Output 'Agent owner capability v2 contract test passed.'
