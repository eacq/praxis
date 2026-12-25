[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-Json([string]$RelativePath) {
    $path = Join-Path $root $RelativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "missing file: $RelativePath" }
    Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
}

$workspace = Read-Json 'config/agent-collaboration-workspace-policy.json'
$post = Read-Json 'config/loopx-post-phase-optimization-policy.json'

$visualContract = [string]$workspace.ui.visual_contract
$requiredTerms = @('Multica', 'semantic design tokens', 'compact density', 'selected-state')
foreach ($term in $requiredTerms) {
    if ($visualContract -notmatch [regex]::Escape($term)) { throw "visual_contract is missing the required term: $term" }
}

$dims = @($post.design_quality_priority_contract.visual_conformance_evidence.dimensions)
$requiredDims = @('design-token-parity', 'compact-density', 'selected-state', 'viewport-overflow-1440x900', 'typography-scaling')
foreach ($dim in $requiredDims) {
    if ($dims -notcontains $dim) { throw "visual-conformance dimension missing: $dim" }
}

if ([string]$post.interaction_design_contract.visual_evidence_for_ui_work.viewport -ne '1440x900') {
    throw 'UI visual evidence viewport must remain 1440x900.'
}
if ($post.interaction_design_contract.visual_evidence_for_ui_work.full_screenshot_required -ne $true) {
    throw 'Full 1440x900 UI screenshot is required.'
}
if ($post.interaction_design_contract.visual_evidence_for_ui_work.enlarged_detail_crops_required -ne $true) {
    throw 'Enlarged detail crops are required.'
}
if ([int]$post.interaction_design_contract.visual_evidence_for_ui_work.minimum_zoom_factor -lt 2) {
    throw 'Detail crops must be enlarged at least 2x.'
}
if ($post.interaction_design_contract.visual_evidence_for_ui_work.authoritative_comparison_required -ne $true) {
    throw 'Authoritative visual comparison is required.'
}
if ($post.interaction_design_contract.visual_evidence_for_ui_work.code_only_review_sufficient -ne $false) {
    throw 'Code-only UI review must not be sufficient.'
}
if (-not $post.design_quality_priority_contract.visual_conformance_evidence.degraded_path) {
    throw 'A degraded non-Native visual evidence path is required.'
}
if ($post.design_quality_priority_contract.native_cdp_decoupling.restore_native_channel_as_pre_todo -ne $true) {
    throw 'Native CDP channel recovery must be required as a pre-todo.'
}

[pscustomobject]@{
    status = 'passed'
    model = 'agent-visual-conformance-test'
    native_required = $false
    degraded = $true
    dimensions_checked = $requiredDims.Count
    visual_contract_terms_checked = $requiredTerms.Count
    layout_evidence_checks = 6
    note = 'contract-level visual-conformance passed; real Native CDP evidence remains gated behind native_cdp_channel'
} | ConvertTo-Json -Depth 3

exit 0
