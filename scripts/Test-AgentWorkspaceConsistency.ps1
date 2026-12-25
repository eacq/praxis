[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Consistency input missing: $Path" }
    return ([IO.File]::ReadAllText($Path, $utf8Strict) | ConvertFrom-Json)
}

function Get-PathValue([object]$Object, [string]$Path) {
    $current = $Object
    foreach ($part in $Path.Split('.')) {
        if ($null -eq $current) { return $null }
        $property = $current.PSObject.Properties[$part]
        if ($null -eq $property) { return $null }
        $current = $property.Value
    }
    return $current
}

$fixturePath = Join-Path $root 'config\agent-workspace-consistency-fixture.json'
$fixture = Read-Json $fixturePath
Assert-True ([int]$fixture.schema_version -eq 1) 'Consistency fixture must be schema_version 1.'
Assert-True ([string]$fixture.model -ceq 'agent-workspace-consistency-fixture') 'Consistency fixture model drifted.'
$surfaces = @($fixture.surfaces)
Assert-True ($surfaces.Count -ge 5) 'Consistency fixture must pin at least five surfaces.'

$policy = Read-Json (Join-Path $root 'config\agent-collaboration-workspace-policy.json')
$registry = @($policy.contract_registry)
$registryVersions = @{}
foreach ($entry in $registry) { $registryVersions[[string]$entry.id] = [int]$entry.schema_version }

$expectations = @($fixture.expectations)
Assert-True ($expectations.Count -eq 5) 'Consistency fixture must pin exactly five platform contracts.'
foreach ($expectation in $expectations) {
    $id = [string]$expectation.id
    $contract = Read-Json (Join-Path $root ([string]$expectation.contract))
    $liveVersion = [int]$contract.schema_version
    Assert-True ($liveVersion -eq [int]$expectation.schema_version) "Contract $id drifted from the consistency fixture."
    Assert-True ($registryVersions.ContainsKey($id)) "Contract $id is missing from the workspace policy registry."
    Assert-True ($registryVersions[$id] -eq $liveVersion) "Policy registry version for $id does not match the live contract."
}

$projectionPath = Join-Path $root ([string]$fixture.projection_file)
$projectionChecked = 0
if (Test-Path -LiteralPath $projectionPath -PathType Leaf) {
    $projection = Read-Json $projectionPath
    foreach ($expectation in $expectations) {
        $field = [string]$expectation.projection_field
        if ([string]::IsNullOrWhiteSpace($field)) { continue }
        $value = Get-PathValue $projection $field
        if ($null -eq $value) { continue }
        $versionPath = [string]$expectation.projection_version_path
        $projectedVersion = if ([string]::IsNullOrWhiteSpace($versionPath)) { $null } else { Get-PathValue $value $versionPath }
        if ($null -ne $projectedVersion) {
            Assert-True ([int]$projectedVersion -eq [int]$expectation.schema_version) "Projection field $field exposes a stale contract version."
            $projectionChecked++
        }
    }
}

$uiPath = Join-Path $root ([string]$fixture.ui_source)
Assert-True (Test-Path -LiteralPath $uiPath -PathType Leaf) 'UI source surface is missing.'
$uiText = [IO.File]::ReadAllText($uiPath, $utf8Strict)
$attributes = @($fixture.ui_contract_attributes)
Assert-True ($attributes.Count -ge 6) 'Consistency fixture must pin at least six UI contract attributes.'
$uiChecked = 0
foreach ($attribute in $attributes) {
    if ($uiText.Contains([string]$attribute)) { $uiChecked++ }
}
Assert-True ($uiChecked -eq $attributes.Count) 'UI source no longer exposes every pinned contract attribute.'

$overlay = Read-Json (Join-Path $root 'config\codex-native-collaboration-overlay.json')
$policyOverlay = $policy.native_runtime_overlay
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$overlay.overlay_revision)) 'Native overlay manifest lost its revision.'
if (-not [string]::IsNullOrWhiteSpace([string]$policyOverlay.revision)) {
    Assert-True ([string]$overlay.overlay_revision -ceq [string]$policyOverlay.revision) 'Native overlay revision drifted between the manifest and the workspace policy.'
}
Assert-True ([bool]$overlay.projection_read_only) 'Native overlay must stay projection-only.'

$planStore = $fixture.plan_store
if ($null -ne $planStore) {
    $storePath = Join-Path $root ([string]$planStore.path)
    if (Test-Path -LiteralPath $storePath -PathType Leaf) {
        $store = Read-Json $storePath
        Assert-True ([int]$store.schema_version -eq [int]$planStore.schema_version) 'Task plan store drifted from the consistency fixture.'
    } elseif (-not [bool]$planStore.optional) {
        throw 'Task plan store is required by the consistency fixture but absent.'
    }
}

Write-Output ("Agent workspace consistency fixture passed: {0} contracts, {1} projection fields, {2} UI attributes, overlay {3}." -f $expectations.Count, $projectionChecked, $uiChecked, [string]$overlay.overlay_revision)
