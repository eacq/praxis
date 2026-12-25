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

function Read-Json([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) "Owner card input is missing: $RelativePath"
    return [IO.File]::ReadAllText($path, $utf8Strict) | ConvertFrom-Json
}

$contract = Read-Json 'config\agent-owner-card-contract.json'
$registry = Read-Json 'module-registry.json'
$cards = Read-Json 'config\agent-owner-cards.json'
$connections = Read-Json 'config\agent-owner-connections.json'

Assert-True ([int]$contract.schema_version -eq 1) 'Owner card contract schema_version must be 1.'
Assert-True ([string]$contract.status -ceq 'active') 'Owner card contract must be active.'
$requiredFields = @($contract.required_card_fields)
$allFields = @($contract.card_fields)
Assert-True ($requiredFields.Count -ge 9) 'Owner card contract must require at least nine fields.'
Assert-True ((@($allFields) -join ',') -eq (@($contract.card_fields) -join ',')) 'Owner card field list must be stable.'

Assert-True ([int]$cards.schema_version -eq 1) 'Owner cards document must declare schema_version 1.'
Assert-True ([string]$cards.model -ceq 'agent-owner-cards') 'Owner cards document must declare the model name.'
Assert-True ([string]$cards.generated_by -ceq 'scripts/New-AgentOwnerCards.ps1') 'Owner cards must record their generator.'
Assert-True (@($cards.derived_from).Count -eq 3) 'Owner cards must record the three derivation sources.'

$registryNames = @($registry.modules | ForEach-Object { [string]$_.name })
$cardNames = @($cards.cards | ForEach-Object { [string]$_.owner })
Assert-True ($registryNames.Count -eq 23) "Module registry must list 23 owners, found $($registryNames.Count)."
Assert-True ($cardNames.Count -eq $registryNames.Count) 'Owner cards must cover every registry owner.'
foreach ($name in $registryNames) {
    Assert-True ($cardNames -contains $name) "Owner cards are missing $name."
}
foreach ($name in $cardNames) {
    Assert-True ($registryNames -contains $name) "Owner cards contain an unknown owner: $name."
}
Assert-True ([int]$cards.owner_count -eq $cardNames.Count) 'owner_count must match the stored card count.'

$connectionMap = @{}
foreach ($owner in @($connections.owners)) { $connectionMap[[string]$owner.owner] = $owner }

$costClasses = @()
foreach ($card in @($cards.cards)) {
    $owner = [string]$card.owner
    foreach ($field in $allFields) {
        $property = $card.PSObject.Properties[$field]
        Assert-True ($null -ne $property) "Card $owner is missing field $field."
    }
    foreach ($field in $requiredFields) {
        $value = $card.PSObject.Properties[$field].Value
        if ($value -is [string]) {
            Assert-True (-not [string]::IsNullOrWhiteSpace($value)) "Card $owner has an empty required field $field."
        }
    }
    Assert-True ([int]$card.card_version -eq 1) "Card $owner must declare card_version 1."
    Assert-True ([string]$card.invocation_class -ceq 'model-invoked') "Card $owner must be model-invoked."
    Assert-True ([string]$card.status -ceq 'active') "Card $owner must carry the registry status."
    Assert-True (@('low', 'medium', 'high') -contains [string]$card.cost_class) "Card $owner has an unknown cost class."
    Assert-True ([string]$card.cost_class -ceq [string]$connectionMap[$owner].capability.cost_class) "Card $owner cost class drifted from the capability block."
    Assert-True ([string]$card.verifier -ceq [string]$connectionMap[$owner].capability.verifier) "Card $owner verifier drifted from the capability block."
    Assert-True (@($card.non_triggers).Count -eq 2) "Card $owner must carry two non-trigger boundaries."
    Assert-True ([int]$card.subskill_count -ge 0) "Card $owner must carry a non-negative subskill count."
    $skillPath = Join-Path $root ([string]$card.skill).Replace('/', '\')
    Assert-True (Test-Path -LiteralPath $skillPath -PathType Leaf) "Card $owner points at a missing skill: $($card.skill)"
    $verifierParts = ([string]$card.verifier).Split(' ')
    $verifierScript = $verifierParts[0]
    if ($verifierScript -match '\.ps1$') {
        Assert-True (Test-Path -LiteralPath (Join-Path $root $verifierScript.Replace('/', '\')) -PathType Leaf) "Card $owner verifier script is missing: $verifierScript"
    }
    $costClasses += [string]$card.cost_class
}
$distribution = @{}
foreach ($class in @('low', 'medium', 'high')) { $distribution[$class] = @($costClasses | Where-Object { $_ -ceq $class }).Count }
Assert-True ($distribution['low'] + $distribution['medium'] + $distribution['high'] -eq 23) 'Owner card cost classes must cover all nodes.'
Assert-True ($distribution['high'] -ge 1) 'At least one owner must be cost class high.'

Write-Output ("Agent owner card schema test passed: {0} cards, cost classes low={1} medium={2} high={3}." -f $cardNames.Count, $distribution['low'], $distribution['medium'], $distribution['high'])
