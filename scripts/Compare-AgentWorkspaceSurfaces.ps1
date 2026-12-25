[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = '',
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $root '.codex\project\collaboration-platform\consistency-report.json' }
$reportDir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $reportDir -PathType Container)) { New-Item -ItemType Directory -Force -Path $reportDir | Out-Null }

function Read-Json([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Workspace surface input is missing: $RelativePath" }
    return [IO.File]::ReadAllText($path, $utf8Strict) | ConvertFrom-Json
}

$issues = New-Object System.Collections.Generic.List[string]
$surfaces = New-Object System.Collections.Generic.List[object]

function Add-Surface([string]$Name, [string]$Source, [bool]$Consistent, [string]$Detail) {
    $surfaces.Add([pscustomobject][ordered]@{
            surface = $Name
            source = $Source
            consistent = $Consistent
            detail = $Detail
        })
    if (-not $Consistent) { $issues.Add("${Name}: $Detail") }
}

$fixture = Read-Json 'config\agent-workspace-consistency-fixture.json'
$policy = Read-Json 'config\agent-collaboration-workspace-policy.json'
$overlay = Read-Json 'config\codex-native-collaboration-overlay.json'

$registryVersions = @{}
foreach ($entry in @($policy.contract_registry)) { $registryVersions[[string]$entry.id] = [int]$entry.schema_version }

$contractCount = 0
foreach ($expectation in @($fixture.expectations)) {
    $id = [string]$expectation.id
    $contract = Read-Json ([string]$expectation.contract)
    $contractCount++
    $liveVersion = [int]$contract.schema_version
    $ok = ($liveVersion -eq [int]$expectation.schema_version) -and $registryVersions.ContainsKey($id) -and ($registryVersions[$id] -eq $liveVersion)
    Add-Surface 'contracts' ([string]$expectation.contract) $ok ("live={0} fixture={1} registry={2}" -f $liveVersion, [int]$expectation.schema_version, $(if ($registryVersions.ContainsKey($id)) { $registryVersions[$id] } else { 'missing' }))
}

$uiPath = Join-Path $root ([string]$fixture.ui_source)
$uiOk = $true
$missingAttributes = @()
$uiAttributes = @($fixture.ui_contract_attributes)
foreach ($attribute in $uiAttributes) {
    $present = (Select-String -LiteralPath $uiPath -SimpleMatch -Pattern ([string]$attribute) -Quiet)
    if (-not $present) { $uiOk = $false; $missingAttributes += [string]$attribute }
}
Add-Surface 'ui' ([string]$fixture.ui_source) $uiOk ("attributes={0} missing={1}" -f $uiAttributes.Count, ($(if ($missingAttributes.Count -eq 0) { 'none' } else { $missingAttributes -join ',' })))

$manifest = Read-Json 'config\codex-native-collaboration-overlay.json'
$overlayOk = ([string]$policy.native_runtime_overlay.revision -ceq [string]$manifest.overlay_revision) -and
    ([string]$policy.native_runtime_overlay.source_asar_sha256 -ceq [string]$manifest.source_asar_sha256)
Add-Surface 'native' 'config/codex-native-collaboration-overlay.json' $overlayOk ("policy={0} manifest={1}" -f [string]$policy.native_runtime_overlay.revision, [string]$manifest.overlay_revision)

$projectionPath = Join-Path $root ([string]$fixture.projection_file)
$projectionOk = Test-Path -LiteralPath $projectionPath -PathType Leaf
$projectionDetail = "file={0}" -f [string]$fixture.projection_file
if ($projectionOk) {
    $projection = [IO.File]::ReadAllText($projectionPath, $utf8Strict) | ConvertFrom-Json
    $missingSections = @()
    foreach ($section in @('work_items', 'attempts', 'attention_items')) {
        if ($null -eq $projection.PSObject.Properties[$section]) { $missingSections += $section }
    }
    $projectionOk = $missingSections.Count -eq 0
    $projectionDetail += " work_items=$(@($projection.work_items).Count) missing=$(if ($missingSections.Count -eq 0) { 'none' } else { $missingSections -join ',' })"
}
Add-Surface 'projection' ([string]$fixture.projection_file) $projectionOk $projectionDetail

$cardsDocument = Read-Json 'config\agent-owner-cards.json'
$registry = Read-Json 'module-registry.json'
$cardNames = @($cardsDocument.cards | ForEach-Object { [string]$_.owner })
$registryNames = @($registry.modules | ForEach-Object { [string]$_.name })
$cardsOk = (@($cardNames | Where-Object { $registryNames -contains $_ }).Count -eq $registryNames.Count) -and (@($registryNames | Where-Object { $cardNames -contains $_ }).Count -eq $cardNames.Count)
Add-Surface 'owner-cards' 'config/agent-owner-cards.json + module-registry.json' $cardsOk ("cards={0} registry={1}" -f $cardNames.Count, $registryNames.Count)

$decisionContract = Read-Json 'config\agent-decision-request-contract.json'
$decisionContractOk = ([int]$decisionContract.schema_version -eq 2) -and
    (@($decisionContract.response_rules.PSObject.Properties).Count -ge 4) -and
    ([string]$decisionContract.authority.execution -ceq 'never-implied-by-a-response')
Add-Surface 'decision-contract' 'config/agent-decision-request-contract.json' $decisionContractOk ("version={0} response_rules={1}" -f [int]$decisionContract.schema_version, @($decisionContract.response_rules.PSObject.Properties).Count)

$resource = Read-Json 'config/agent-resource-evidence-contract.json'
$resourceKinds = @($resource.evidence_kinds.PSObject.Properties | ForEach-Object { [string]$_.Name })
$resourceOk = ($resourceKinds.Count -eq 5) -and ($resourceKinds -contains 'unavailable')
Add-Surface 'resource-evidence' 'config/agent-resource-evidence-contract.json' $resourceOk ("kinds={0}" -f $resourceKinds.Count)

$status = if ($issues.Count -eq 0) { 'passed' } else { 'failed' }
$report = [pscustomobject][ordered]@{
    schema_version = 1
    model = 'agent-workspace-surface-consistency-report'
    generated_at = [DateTime]::UtcNow.ToString('o')
    repository = $root
    status = $status
    contract_count = $contractCount
    surface_count = $surfaces.Count
    issue_count = $issues.Count
    issues = @($issues)
    surfaces = $surfaces.ToArray()
}

[IO.File]::WriteAllText($OutputPath, ($report | ConvertTo-Json -Depth 8) + "`n", $utf8)
Write-Output ("Workspace surface comparison: {0}; {1} surfaces, {2} issues -> {3}" -f $status, $surfaces.Count, $issues.Count, $OutputPath)
if ($issues.Count -gt 0) { exit 1 }
