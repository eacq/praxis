[CmdletBinding()]
param([string]$RepositoryRoot = (Get-Location).Path)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$controller = Join-Path $root 'skills\codex-architecture-iteration\scripts\Invoke-AgentTerminologyNormalizationReview.ps1'
$policyPath = Join-Path $root 'config\agent-terminology-normalization-policy.json'
if (-not (Test-Path -LiteralPath $controller -PathType Leaf)) { throw 'Terminology normalization controller is missing.' }
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw 'Terminology normalization policy is missing.' }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($required in @('Machine Identifier vs Display Name','Canonical Term vs Compatibility Alias','Information Unit vs Functional Unit','Review vs Repair','Route vs Execute','Model Provider vs Model','Cache Hit vs Cache Miss')) {
    if ($required -notin @($policy.strict_distinctions)) { throw "Terminology normalization policy lacks strict distinction: $required" }
}
if (-not $policy.admission_gate -or $policy.admission_gate.status -ne 'mandatory' -or $policy.admission_gate.decision_on_missing -ne 'reject-admission') {
    throw 'Terminology normalization policy does not enforce mandatory future-addition admission.'
}
if (-not $policy.refinement -or $policy.refinement.status -ne 'active' -or $policy.refinement.mode -ne 'evidence-driven-automatic-refinement') {
    throw 'Terminology normalization policy does not permit evidence-driven automatic refinement.'
}
foreach ($requiredClass in @('learning-result','installation-integration','experience-capture','skill-generation','script-generation','agent-registration','information-unit','functional-unit','workflow-or-knowledge','configuration-or-policy','presentation')) {
    if ($requiredClass -notin @($policy.admission_gate.ingress_classes)) { throw "Terminology normalization policy lacks future ingress class: $requiredClass" }
}
$result = & $controller -ProjectRoot $root -Apply -SummaryOnly | ConvertFrom-Json
if ($result.result -ne 'normalized') { throw "Terminology normalization review is not complete: $($result | ConvertTo-Json -Compress -Depth 8)" }
if (-not $result.summary.all_current_units_normalized -or -not $result.summary.all_agent_relations_resolved) { throw 'Terminology normalization does not cover every current unit and Agent relation.' }
if ($result.summary.total_unit_count -ne ($result.summary.information_unit_count + $result.summary.functional_unit_count)) { throw 'Terminology normalization unit counts are inconsistent.' }
if ($result.summary.missing_source_path_count -ne 0) { throw 'Terminology normalization contains stale, corrupted, or missing source paths.' }
if ($result.summary.functional_unit_count -lt 1 -or $result.summary.missing_functional_timing_count -ne 0) { throw 'Every functional unit must retain integrated timing metrics.' }
if ($result.summary.root_agent_count -ne 1 -or $result.summary.specialist_agent_count -ne 23 -or $result.summary.concept_agent_count -lt 1 -or $result.summary.child_agent_count -lt 1) { throw 'Terminology normalization does not cover the complete Agent role topology.' }

[pscustomobject][ordered]@{
    status = 'passed'
    units = $result.summary.total_unit_count
    information_units = $result.summary.information_unit_count
    functional_units = $result.summary.functional_unit_count
    agent_roles = $result.summary.agent_role_count
    compatibility_identifiers = $result.summary.compatibility_identifier_count
    orphan_child_agents = $result.summary.orphan_child_agent_count
    missing_sources = $result.summary.missing_source_path_count
    missing_timing = $result.summary.missing_functional_timing_count
} | ConvertTo-Json -Compress
