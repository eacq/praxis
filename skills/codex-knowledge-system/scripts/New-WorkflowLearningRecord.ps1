[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string[]]$EvidencePaths,
    [switch]$Apply,
    [string]$EvidenceReviewPath,
    [string]$EvidenceScope
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$workflowPath = Join-Path $root '.codex\project\WORKFLOWS.md'
if (-not (Test-Path -LiteralPath $workflowPath)) { throw "Workflow authority is missing: $workflowPath" }
$content = Get-Content -LiteralPath $workflowPath -Raw -Encoding UTF8
$hash = (Get-FileHash -LiteralPath $workflowPath -Algorithm SHA256).Hash.ToLowerInvariant()
$skillsRoot = Join-Path $root 'skills'
$owners = if (Test-Path -LiteralPath $skillsRoot) { @(Get-ChildItem -LiteralPath $skillsRoot -Directory | Where-Object { $content -match [regex]::Escape($_.Name) } | ForEach-Object Name) } else { @() }
$record = [ordered]@{
    schema_version = 1
    workflow_path = '.codex/project/WORKFLOWS.md'
    workflow_sha256 = $hash
    related_owners = $owners
    evidence_paths = @($EvidencePaths)
    declared_evidence_count = @($EvidencePaths | Where-Object { $_ }).Count
    architecture_action = 'compare triggers, artifacts, ownership, and safety boundaries before revise, merge, split, add, deprecate, or delete'
    raw_workflow_stored = $false
}
if ([bool]$EvidenceReviewPath -ne [bool]$EvidenceScope) {
    throw 'EvidenceReviewPath and EvidenceScope must be supplied together.'
}
if ($EvidenceReviewPath) {
    $record.evidence_review_path = $EvidenceReviewPath
    $record.evidence_scope = $EvidenceScope
}
# The path list records the declaration. A reviewed source is a separate fact.
$assessor = Join-Path $PSScriptRoot '../../codex-experience-capture/scripts/Get-WorkflowCandidateEvidence.ps1'
. $assessor
$assessment = Get-WorkflowCandidateEvidence $root ([pscustomobject]$record)
$record.knowledge_status = $assessment.knowledge_status
$record.experience_status = $assessment.experience_status
$record.independent_sources = $assessment.independent_sources
$record.evidence_gaps = @($assessment.gaps)
if ($Apply) {
    $recordPath = Join-Path $root '.codex\project\workflow-learning.json'
    $content = ($record | ConvertTo-Json -Depth 6) + [Environment]::NewLine
    $same = [IO.File]::Exists($recordPath) -and
        [string]::Equals([IO.File]::ReadAllText($recordPath), $content, [StringComparison]::Ordinal)
    if (-not $same -and $PSCmdlet.ShouldProcess($recordPath, 'write workflow learning record')) {
        [IO.File]::WriteAllText($recordPath, $content, [Text.UTF8Encoding]::new($false))
    }
}
$record | ConvertTo-Json -Depth 6
