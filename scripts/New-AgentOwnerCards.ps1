[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = '',
    [string]$OutputPath = '',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $root 'config\agent-owner-cards.json' }

foreach ($required in @('module-registry.json', 'config\agent-owner-connections.json', 'config\agent-owner-capability-contract.json')) {
    $candidate = Join-Path $root $required
    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { throw "Owner card derivation input is missing: $required" }
}

$registry = [IO.File]::ReadAllText((Join-Path $root 'module-registry.json'), $utf8Strict) | ConvertFrom-Json
$connections = [IO.File]::ReadAllText((Join-Path $root 'config\agent-owner-connections.json'), $utf8Strict) | ConvertFrom-Json

$connectionMap = @{}
foreach ($owner in @($connections.owners)) { $connectionMap[[string]$owner.owner] = $owner }

function Get-OptionalProperty($Object, [string]$Name, $Fallback = '') {
    if ($null -eq $Object) { return $Fallback }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $Fallback }
    return $property.Value
}

$cards = New-Object System.Collections.Generic.List[object]
foreach ($module in @($registry.modules)) {
    $name = [string]$module.name
    $connection = $connectionMap[$name]
    if ($null -eq $connection) { throw "Active module $name has no owner connection entry." }
    $capability = $connection.capability
    if ($null -eq $capability) { throw "Owner $name has no capability block." }

    $subskillCount = 0
    $skillPath = Join-Path $root ([string]$connection.skill).Replace('/', '\')
    if (Test-Path -LiteralPath $skillPath -PathType Leaf) {
        $skillDir = Split-Path -Parent $skillPath
        foreach ($sub in @(Get-ChildItem -LiteralPath $skillDir -Recurse -File -Filter 'SKILL.md' -ErrorAction SilentlyContinue)) {
            if ($sub.Directory.FullName -ne $skillDir) { $subskillCount++ }
        }
    }

    $toolGate = ''
    $toolGateProperty = $connection.PSObject.Properties['tool_gate']
    if ($null -ne $toolGateProperty -and -not [string]::IsNullOrWhiteSpace([string]$toolGateProperty.Value)) { $toolGate = [string]$toolGateProperty.Value }

    $card = [pscustomobject][ordered]@{
        card_version = 1
        owner = $name
        status = [string]$module.status
        role = [string](Get-OptionalProperty $module 'role')
        plane = [string]$connection.plane
        stage = [string]$connection.stage
        skill = [string]$connection.skill
        invocation_class = 'model-invoked'
        subskill_count = $subskillCount
        cost_class = [string](Get-OptionalProperty $capability 'cost_class')
        resource_needs = (Get-OptionalProperty $capability 'resource_needs' $null)
        triggers_count = @($connection.triggers).Count
        non_triggers = @(Get-OptionalProperty $capability 'non_triggers' @())
        verifier = [string](Get-OptionalProperty $capability 'verifier')
        rollback = [string](Get-OptionalProperty $capability 'rollback')
        next_authority_boundary = [string](Get-OptionalProperty $capability 'next_authority_boundary')
        tool_gate = $toolGate
    }
    $cards.Add($card)
}

$documentObject = [ordered]@{}
$documentObject['schema_version'] = 1
$documentObject['model'] = 'agent-owner-cards'
$documentObject['generated_by'] = 'scripts/New-AgentOwnerCards.ps1'
$documentObject['derived_from'] = @('module-registry.json', 'config/agent-owner-connections.json', 'config/agent-owner-capability-contract.json')
$documentObject['owner_count'] = $cards.Count
$documentObject['cards'] = $cards.ToArray()
$document = [pscustomobject]$documentObject

$json = $document | ConvertTo-Json -Depth 12
if ($Apply) {
    [IO.File]::WriteAllText($OutputPath, $json + "`n", $utf8)
    Write-Output ("Owner cards written: {0} cards -> {1}" -f $cards.Count, $OutputPath)
    return
}

$existing = ''
if (Test-Path -LiteralPath $OutputPath -PathType Leaf) { $existing = [IO.File]::ReadAllText($OutputPath, $utf8Strict) }
$normalizedNew = $json.Trim()
$normalizedOld = $existing.Trim()
if ($normalizedOld -ceq $normalizedNew) {
    Write-Output ("Owner cards are current: {0} cards" -f $cards.Count)
    exit 0
}

Write-Output 'Owner card drift detected. Regenerate with: scripts\New-AgentOwnerCards.ps1 -Apply'
exit 1
