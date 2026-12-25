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
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Assessment input missing: $Path" }
    return ([IO.File]::ReadAllText($Path, $utf8Strict) | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

$contractPath = Join-Path $root 'config\agent-optimization-assessment-contract.json'
$contract = Read-Json $contractPath
Assert-True ([int]$contract.schema_version -eq 3) 'Optimization assessment contract must be schema_version 3.'
Assert-True ([string]$contract.status -eq 'active') 'Optimization assessment contract must stay active.'

$stageFields = @($contract.stage_fields)
foreach ($field in @('basis', 'basis_detail', 'gates', 'gates_detail', 'inherited_from', 'overrides', 'invalidated_by', 'next_review', 'next_review_at')) {
    Assert-True ($stageFields -contains $field) "Stage field $field is missing from the contract."
}

$semantics = $contract.stage_semantics
Assert-True (@($semantics.basis.required_fields) -contains 'evidence_kind') 'Basis semantics must require evidence_kind.'
Assert-True (@($semantics.basis.required_fields) -contains 'refs') 'Basis semantics must require refs.'
Assert-True ([bool]$semantics.basis.string_form_tolerated) 'Legacy string basis must stay tolerated.'
foreach ($field in @('id', 'owner', 'timing', 'blocking')) {
    Assert-True (@($semantics.gates.entry_fields) -contains $field) "Gate semantics must declare $field."
}
Assert-True (@($semantics.gates.timing_values) -contains 'pre' -and @($semantics.gates.timing_values) -contains 'post') 'Gate timing must cover pre and post.'
Assert-True ([string]$semantics.inheritance.mode -ceq 'read-only') 'Inheritance must stay read-only.'
Assert-True ([bool]$semantics.inheritance.requires_evidence) 'Inheritance must require evidence.'
Assert-True ([bool]$semantics.inheritance.cycles_forbidden) 'Inheritance cycles must be forbidden.'
Assert-True ([bool]$semantics.overrides.evidence_required) 'Overrides must require evidence.'
Assert-True ([bool]$semantics.overrides.authority_required) 'Overrides must require authority.'
Assert-True ([int]$semantics.overrides.max_per_stage -ge 1) 'Override cap must be positive.'
foreach ($window in @('short', 'medium', 'long')) {
    Assert-True ([int]$semantics.review.default_days.$window -gt 0) "Review window $window must be positive."
}
Assert-True ([string]$semantics.review.overdue_behavior -ceq 'mark-overdue-never-block') 'Overdue review must not block by itself.'

$aggregation = $contract.aggregation
Assert-True ([string]$aggregation.score_rule -ceq 'weighted-mean-of-known-only') 'Aggregation must use known-only mean.'
Assert-True ([string]$aggregation.unknown_policy -ceq 'excluded-not-zero') 'Unknown scores must be excluded, not zeroed.'
Assert-True ([string]$aggregation.confidence_rule -ceq 'min') 'Aggregate confidence must be the weakest stage.'
Assert-True ([bool]$aggregation.never_impute) 'Aggregation must never impute unknown scores.'
Assert-True (@($aggregation.levels) -contains 'workspace' -and @($aggregation.levels) -contains 'work_item') 'Aggregation must declare workspace and work_item levels.'

$compatibility = $contract.compatibility
Assert-True ([bool]$compatibility.v2_string_basis_tolerated) 'v2 string basis must stay readable.'
Assert-True ([bool]$compatibility.overrides_require_evidence) 'Compatibility must keep override evidence mandatory.'
Assert-True ([bool]$compatibility.inheritance_is_read_only) 'Compatibility must keep inheritance read-only.'

$projectorPath = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$projectorText = [IO.File]::ReadAllText($projectorPath, $utf8Strict)
foreach ($marker in @('New-AssessmentAggregate', 'basis_detail', 'gates_detail', 'next_review_at', 'weighted-mean-of-known-only', 'excluded-not-zero')) {
    Assert-True ($projectorText.Contains($marker)) "Projector is missing marker $marker."
}

$latestPath = Join-Path $root '.codex\project\agent-collaboration-workspace\latest.json'
$latestHashBefore = if (Test-Path -LiteralPath $latestPath -PathType Leaf) { (Get-FileHash -LiteralPath $latestPath -Algorithm SHA256).Hash } else { '' }
$outputRoot = Join-Path $root ('.runtime\tmp\assessment-v3-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $outputRoot | Out-Null
try {
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $projectorPath, '-RepositoryRoot', $root, '-OutputRoot', $outputRoot, '-SkipCodexProbe', '-SkipView')
    & powershell.exe $arguments | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Projector failed with exit code $LASTEXITCODE." }
    $latest = Get-ChildItem -LiteralPath $outputRoot -Recurse -Filter 'latest.json' | Select-Object -First 1
    if (-not $latest) { throw 'Projector did not write latest.json into the fixture output root.' }
    $workspace = [IO.File]::ReadAllText($latest.FullName, $utf8Strict) | ConvertFrom-Json
} finally {
    Remove-Item -LiteralPath $outputRoot -Recurse -Force -ErrorAction SilentlyContinue
}

$assessment = $workspace.optimization_assessment
Assert-True ($null -ne $assessment) 'Workspace projection lost its optimization assessment.'
Assert-True ([string]$assessment.contract.version -ceq '3') 'Projected assessment contract version must be 3.'
$unknownFieldCount = if ($assessment.PSObject.Properties.Name -contains 'unknown_fields') { @($assessment.unknown_fields).Count } else { 0 }
Assert-True ($unknownFieldCount -eq 0) 'Projected assessment must not report unknown fields.'
Assert-True (@($assessment.stages).Count -eq 3) 'Projected assessment must keep three stages.'

$expectedOwners = @{
    'typed-action-bridge'    = 'global-experience-agent'
    'experience-capture'     = 'codex-experience-capture'
    'human-review'           = 'human'
    'architecture-iteration' = 'codex-architecture-iteration'
    'rollback'               = 'codex-git-operations'
}
foreach ($stage in @($assessment.stages)) {
    Assert-True ($null -ne $stage.basis_detail) "Stage $($stage.id) must carry basis_detail."
    Assert-True (-not [string]::IsNullOrWhiteSpace([string]$stage.basis_detail.evidence_kind)) "Stage $($stage.id) basis_detail needs evidence_kind."
    Assert-True (@($stage.basis_detail.refs).Count -gt 0) "Stage $($stage.id) basis_detail needs at least one ref."
    Assert-True ($stage.basis -is [string]) "Stage $($stage.id) must keep the legacy string basis."
    Assert-True (@($stage.gates_detail).Count -eq @($stage.gates).Count) "Stage $($stage.id) gate detail count must match legacy gates."
    foreach ($gate in @($stage.gates_detail)) {
        Assert-True ($expectedOwners.ContainsKey([string]$gate.id)) "Stage $($stage.id) gate $($gate.id) is not a known gate."
        Assert-True ([string]$gate.owner -ceq $expectedOwners[[string]$gate.id]) "Gate $($gate.id) owner is wrong."
        Assert-True (@('pre', 'post') -contains [string]$gate.timing) "Gate $($gate.id) timing is invalid."
        Assert-True ($gate.blocking -is [bool] -or $gate.blocking -is [bool]) "Gate $($gate.id) needs a boolean blocking flag."
    }
    $focus = [datetime]::MinValue
    Assert-True ([datetime]::TryParse([string]$stage.next_review_at, [ref]$focus)) "Stage $($stage.id) needs a parseable next_review_at."
    Assert-True ($focus -gt [datetime]::UtcNow) "Stage $($stage.id) next_review_at must be in the future."
    Assert-True ($null -eq $stage.overrides -or @($stage.overrides).Count -eq 0) "Stage $($stage.id) should not invent overrides."
    Assert-True (@($stage.invalidated_by).Count -gt 0) "Stage $($stage.id) needs invalidation reasons."
}

Assert-True ($null -ne $assessment.aggregate) 'Assessment must carry an aggregate block.'
Assert-True ([string]$assessment.aggregate.score_rule -ceq 'weighted-mean-of-known-only') 'Aggregate score rule must be known-only.'
Assert-True ([string]$assessment.aggregate.unknown_policy -ceq 'excluded-not-zero') 'Aggregate unknown policy must exclude, not zero.'
Assert-True ([int]$assessment.aggregate.known_count -eq 3) 'Aggregate must count the three scored stages.'
Assert-True ($assessment.aggregate.mean_score -gt 0) 'Aggregate mean score must be positive for this fixture.'
Assert-True (@('low', 'medium', 'high') -contains [string]$assessment.aggregate.confidence) 'Aggregate confidence must be a known level.'
Assert-True (@($assessment.aggregate.levels).Count -eq 3) 'Aggregate must expose three levels.'

$childItems = @($workspace.work_items | Where-Object { $_.optimization_assessment })
foreach ($item in $childItems) {
    $itemAssessment = $item.optimization_assessment
    Assert-True ([string]$itemAssessment.contract.version -ceq '3') "Work item $($item.id) assessment must be v3."
    Assert-True ($null -ne $itemAssessment.stages[0].basis_detail) "Work item $($item.id) assessment must carry basis_detail."
    Assert-True ([string]$itemAssessment.scope.kind -ne '') "Work item $($item.id) assessment must keep its scope."
}

$latestHashAfter = if (Test-Path -LiteralPath $latestPath -PathType Leaf) { (Get-FileHash -LiteralPath $latestPath -Algorithm SHA256).Hash } else { '' }
Assert-True ($latestHashBefore -ceq $latestHashAfter) 'Assessment verification must not mutate the repository projection.'

[pscustomobject]@{
    status                  = 'passed'
    model                   = 'agent-optimization-assessment-v3'
    contract                = 'config/agent-optimization-assessment-contract.json'
    schema_version          = [int]$contract.schema_version
    stages                  = @($assessment.stages).Count
    gates                   = @($assessment.stages | ForEach-Object { $_.gates_detail }).Count
    aggregate_mean_score    = $assessment.aggregate.mean_score
    aggregate_confidence    = [string]$assessment.aggregate.confidence
    work_item_assessments   = $childItems.Count
} | ConvertTo-Json -Depth 5
