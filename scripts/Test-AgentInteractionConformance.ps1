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

$controls = @($workspace.ui.interactive_controls)
$requiredControls = @(
    'same-column drag reorder',
    'cross-column drag creates a GEA-governed Work Item Move Request',
    'context menu exposes typed workspace actions',
    'sidebar and inspector widths are bounded local layout preferences'
)
foreach ($c in $requiredControls) {
    if (-not ($controls -join ' | ' -match [regex]::Escape($c))) { throw "interactive_control missing: $c" }
}

$opportunities = @($post.interaction_design_contract.required_opportunity_types)
$requiredOpportunities = @('refine_task', 'clarify_with_grill', 'compare_plans', 'direct_action', 'toggle_or_fold', 'focus_and_return', 'undo_or_recovery', 'view_real_state_and_evidence')
foreach ($o in $requiredOpportunities) {
    if ($opportunities -notcontains $o) { throw "interaction opportunity missing: $o" }
}

if ($post.interaction_design_contract.usability_acceptance.failure_rule -notmatch 'keeps the dialog, user input') {
    throw 'failure rule must preserve dialog and user input.'
}
if ($post.interaction_design_contract.usability_acceptance.success_rule -notmatch 'correct visible state') {
    throw 'success rule must preserve a correct visible state.'
}

[pscustomobject]@{
    status = 'passed'
    model = 'agent-interaction-conformance-test'
    native_required = $false
    degraded = $true
    interactive_controls_checked = $requiredControls.Count
    opportunity_types_checked = $requiredOpportunities.Count
    note = 'contract-level interaction conformance passed; real interaction evidence remains gated behind Native CDP or Browser CDP'
} | ConvertTo-Json -Depth 3

exit 0
