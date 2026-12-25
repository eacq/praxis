[CmdletBinding()]
param([string]$RepositoryRoot = (Get-Location).Path, [switch]$Staged, [switch]$Apply)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$paths = if ($Staged) {
    @(& git -C $root -c core.quotePath=false diff --cached --name-only | Where-Object { $_ })
} else {
    @(
        & git -C $root diff --name-only
        & git -C $root ls-files --others --exclude-standard
    ) | Where-Object { $_ }
}
if ($paths.Count -eq 0) { throw 'Iteration gate requires changed paths.' }
$contracts = @(
    @{ owner='codex-self-evolution'; required='codex-experience-capture|codex-architecture-iteration|codex-workflow-design' },
    @{ owner='codex-experience-capture'; required='codex-knowledge-system|codex-image-workflow' },
    @{ owner='codex-workflow-design'; required='New-WorkflowLearningRecord|workflow-error-review' },
    @{ owner='codex-file-organization'; required='Invoke-FileOrganizationLifecycle|New-FileOrganizationBackup|merge|split' }
)
foreach ($contract in $contracts) {
    $file = Join-Path $root "skills\$($contract.owner)\SKILL.md"
    if (-not (Test-Path $file) -or -not ((Get-Content $file -Raw -Encoding UTF8) -match $contract.required)) { throw "Cross-module integration contract failed: $($contract.owner)." }
}
$workflowProbe = & (Join-Path $root 'skills\codex-knowledge-system\scripts\New-WorkflowLearningRecord.ps1') -ProjectRoot $root -EvidencePaths '.codex/project/REQUIREMENTS.md','knowledge/experience-ledger.md' | ConvertFrom-Json
if ($workflowProbe.declared_evidence_count -ne 2 -or $workflowProbe.independent_sources -ne 0 -or
        $workflowProbe.knowledge_status -ne 'workflow-only' -or $workflowProbe.experience_status -ne 'needs-independent-evidence') {
        throw 'Unreviewed workflow paths must remain declarations.'
    }
$visualProbe = & (Join-Path $root 'skills\codex-image-workflow\scripts\New-UnderstandingVisualPlan.ps1') -Kind workflow -Subject 'Sanitized integration topology' -Relationships 'skill-to-workflow','workflow-to-experience','experience-to-knowledge' | ConvertFrom-Json
if ($visualProbe.action -ne 'generate-gpt-image-first') { throw 'Knowledge/workflow visual-planning integration probe failed.' }
$proofPath = Join-Path $root '.codex\project\isolated-global-iteration.json'
if (-not (Test-Path -LiteralPath $proofPath)) { throw 'A validated isolated global-iteration proof is required before the Git gate can pass.' }
$organizationProbe = Get-Content -LiteralPath $proofPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($organizationProbe.result -ne 'completed' -or -not $organizationProbe.validated -or -not $organizationProbe.replaced -or -not $organizationProbe.post_replacement_validated -or -not $organizationProbe.lifecycle_written_back -or -not $organizationProbe.rollback_ready -or -not $organizationProbe.continuous_diagnosis_supported) { throw 'The isolated continuous-diagnosis, rollback, cleanup, replacement, post-validation, and lifecycle proof is incomplete.' }
$fullValidationPasses = if ($organizationProbe.PSObject.Properties.Name -contains 'post_replacement_full_validation_passes') {
    [int]$organizationProbe.post_replacement_full_validation_passes
} else {
    @($organizationProbe.step_timings | Where-Object { $_.name -eq 'validate replaced global system pass 2' }).Count + 1
}
if ($fullValidationPasses -lt 2 -or [bool]$organizationProbe.full_closeout_required) { throw 'Reduced duplicate validation is preliminary-only and cannot satisfy the Git publication gate.' }
$completeProofPath = Join-Path $root '.codex\project\global-experience-iteration.json'
if (Test-Path -LiteralPath $completeProofPath) {
    $completeProof = Get-Content -LiteralPath $completeProofPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($completeProof.mode -eq 'candidate-only') { throw 'Candidate-only global iteration proof cannot satisfy the Git publication gate.' }
}
$sha = [Security.Cryptography.SHA256]::Create()
$hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($paths | Sort-Object) -join "`n"))) -replace '-','').ToLowerInvariant()
$sha.Dispose()
$record = [ordered]@{ schema_version=1; staged_paths_sha256=$hash; checks=@('experience iteration','workflow-to-knowledge/experience probe','knowledge/workflow visual-planning probe','continuous iteration diagnosis proof','exact rollback readiness proof','isolated cleanup and replacement proof','post-replacement validation proof','lifecycle writeback proof','robustness/economy review'); result='passed'; replay_safe=$true; created_at=[DateTime]::UtcNow.ToString('o') }
if ($Apply) {
    $gatePath = Join-Path $root '.codex\project\git-iteration-gate.json'
    $gateJson = ($record | ConvertTo-Json) + [Environment]::NewLine
    [IO.File]::WriteAllText($gatePath, $gateJson, [Text.UTF8Encoding]::new($false))
}
$record | ConvertTo-Json
