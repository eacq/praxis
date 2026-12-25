[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Read-Json([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    Assert-True (Test-Path -LiteralPath $path -PathType Leaf) ("Missing JSON file: {0}" -f $RelativePath)
    $text = [IO.File]::ReadAllText($path, (New-Object System.Text.UTF8Encoding($false)))
    return $text | ConvertFrom-Json
}

$contract = Read-Json 'config\agent-iteration-contract.json'
Assert-True ([string]$contract.model -eq 'agent-collaboration-iteration-contract') 'Unexpected iteration contract model.'
Assert-True ([string]$contract.status -eq 'active') 'The iteration contract must be active.'

$loop = $contract.iteration_loop
Assert-True ([int]$loop.stage_count -eq 6) 'The iteration loop must declare six stages.'
$stageIds = @($loop.stages | ForEach-Object { [string]$_.id })
Assert-True ($stageIds.Count -eq 6) 'The iteration loop must materialize six stage objects.'
foreach ($expected in @('observe', 'propose', 'review', 'apply', 'verify', 'record')) {
    Assert-True ($stageIds -contains $expected) ("Missing iteration stage: {0}" -f $expected)
}
Assert-True (@($loop.stages | Where-Object { -not [bool]$_.required }).Count -eq 0) 'Every iteration stage must be required.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$loop.entry_gate)) 'The iteration loop must declare an entry gate.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$loop.exit_gate)) 'The iteration loop must declare an exit gate.'

$reevaluation = $contract.reevaluation
Assert-True ([string]$reevaluation.trigger -eq 'child-completed') 'Unexpected reevaluation trigger.'
Assert-True ([string]$reevaluation.policy_ref -eq '#reevaluation') 'Unexpected reevaluation policy anchor.'
foreach ($field in @('parent_id', 'required', 'trigger', 'child_ids', 'policy_ref', 'since')) {
    Assert-True (@($reevaluation.signal_fields) -contains $field) ("The reevaluation signal must declare field: {0}" -f $field)
}

$evidenceKinds = @($contract.evidence.required_kinds)
foreach ($kind in @('decision-evidence', 'consistency-report', 'projection-digest', 'attempt-provenance')) {
    Assert-True ($evidenceKinds -contains $kind) ("Missing required evidence kind: {0}" -f $kind)
}
Assert-True ([string]$contract.evidence.missing_evidence_behavior -eq 'block-promotion') 'Missing evidence must block promotion.'

Assert-True ([bool]$contract.rollback.required) 'Rollback must be required.'
foreach ($field in @('command', 'verification', 'recorded_at')) {
    Assert-True (@($contract.rollback.record_fields) -contains $field) ("The rollback record must declare field: {0}" -f $field)
}
foreach ($example in @($contract.rollback.verification_examples)) {
    $relative = ([string]$example -replace '^scripts/', '' -replace '\s.*$', '').Trim()
    Assert-True (Test-Path -LiteralPath (Join-Path $root ('scripts\' + $relative)) -PathType Leaf) ("Rollback verification script is missing: {0}" -f $relative)
}

$promotionRequires = @($contract.promotion.requires)
Assert-True ($promotionRequires -contains 'rollback') 'Promotion must require a rollback record.'
Assert-True ([string]$contract.compatibility.unknown_version_behavior -eq 'refuse') 'Unknown contract versions must be refused.'

# The projection helper referenced by the contract must exist and be wired into the projector.
$helperPath = Join-Path $root 'agent\40-runtime\Get-AgentParentReevaluationSignal.ps1'
Assert-True (Test-Path -LiteralPath $helperPath -PathType Leaf) 'The reevaluation helper is missing.'
$projectorText = [IO.File]::ReadAllText((Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'), (New-Object System.Text.UTF8Encoding($false)))
Assert-True ($projectorText.Contains('Get-AgentParentReevaluationSignal.ps1')) 'The projector does not call the reevaluation helper.'
Assert-True ($projectorText.Contains('parent-reevaluation')) 'The projector does not raise the parent-reevaluation attention kind.'

Write-Output 'Agent collaboration iteration contract test passed (6 stages, 4 evidence kinds, rollback + reevaluation wired).'
exit 0
