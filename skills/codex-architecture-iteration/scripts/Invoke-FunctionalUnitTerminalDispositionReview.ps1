[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$EvidenceReport = '',
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($EvidenceReport)) {
    $EvidenceReport = Join-Path $ProjectRoot '.codex\project\functional-unit-deep-evidence-review.json'
}
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $ProjectRoot '.codex\project\functional-unit-terminal-disposition-review.json'
}

if (-not (Test-Path -LiteralPath $EvidenceReport -PathType Leaf)) {
    throw "Evidence report not found: $EvidenceReport"
}

$report = Get-Content -LiteralPath $EvidenceReport -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows)
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
$topologyPath = Join-Path $ProjectRoot '.codex\project\unit-topology-review.json'
$topology = Get-Content -LiteralPath $topologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-CurrentTopology $ProjectRoot $topology
if ($report.snapshot.id -ne $topology.snapshot.id -or $report.result -ne 'analyzed') {
    throw 'Deep evidence is not current. Regenerate the evidence before disposition.'
}
if ($report.include_aligned -isnot [bool] -or $rows.Count -ne $report.checked_count -or
    -not (Test-ReviewRows $report $topology.architecture_fit_review.rows -Full:$report.include_aligned)) {
    throw 'Missing, duplicate or changed functional evidence. Refresh the source inventory.'
}
$aligned = @{}
foreach ($item in $topology.architecture_fit_review.rows) {
    if ($item.unit_type -eq 'functional') {
        # Structural owner routing alone cannot create a behavioral promotion candidate.
        $independent = @($item.actual_function_evidence | Where-Object { $_ -and $_ -notin 'verified-owner-route','verified-policy-validator','verified-local-behavior','python-package-marker' })
        $aligned[$item.path.Replace('\','/')] = $item.fit_status -eq 'aligned' -and $independent.Count -ge 2
    }
}

function Join-Reason([object[]]$Parts) {
    return (($Parts | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }) -join '; ')
}

$terminalRows = foreach ($row in $rows) {
    $riskFlags = @($row.risk_flags)
    $validatorPaths = @($row.validator_paths)
    $independentChecks = @($row.direct_validator_paths | Where-Object { $_ -and $_.Replace('\','/') -ne 'scripts/validate.ps1' })
    $infoPaths = @($row.information_paths)
    $syntaxStatus = [string]$row.syntax.status
    $riskBlocked = $riskFlags.Count -gt 0 -and $validatorPaths.Count -eq 0
    $riskOwnerGated = $riskFlags.Count -gt 0 -and $validatorPaths.Count -gt 0
    $syntaxFailure = $syntaxStatus -eq 'failed'

    if (-not [bool]$row.exists) {
        $disposition = 'repair-required-missing-source'
        $authority = 'codex-architecture-iteration-owner'
        $reason = 'source does not exist'
        $promotionEligible = $false
    } elseif ($syntaxFailure) {
        $disposition = 'repair-required-syntax-failure'
        $authority = 'codex-architecture-iteration-owner'
        $reason = Join-Reason @('syntax evidence failed', ([string]$row.action))
        $promotionEligible = $false
    } elseif ($riskBlocked) {
        $disposition = 'safety-blocked-owner-execution-required'
        $authority = [string]$row.owner
        $reason = Join-Reason @('static risk marker present', (($riskFlags | Select-Object -First 4) -join ', '), 'no linked validator; high-risk execution was not attempted')
        $promotionEligible = $false
    } elseif ($riskOwnerGated) {
        $disposition = 'retained-safe-validator-owner-gated'
        $authority = [string]$row.owner
        $reason = Join-Reason @('static risk marker present', (($riskFlags | Select-Object -First 4) -join ', '), "linked_validator_count=$($validatorPaths.Count)", "validator_scope=$($row.validator_scope)", 'Any live side effect still requires the owning module to verify its conditions.')
        $promotionEligible = $false
    } elseif ([string]$row.classification -eq 'upstream-review-target') {
        $disposition = 'upstream-owner-review-required'
        $authority = [string]$row.owner
        $reason = Join-Reason @('upstream containment or ownership requires parent-owner confirmation', ([string]$row.action))
        $promotionEligible = $false
    } elseif ($row.validator_scope -ne 'targeted-reference' -or -not $independentChecks.Count) {
        $disposition = 'owner-review-required'
        $authority = [string]$row.owner
        $reason = Join-Reason @("validator_scope=$($row.validator_scope)", 'Independent owner validation is required before promotion.')
        $promotionEligible = $false
    } elseif ([string]$row.classification -eq 'indirectly-owner-governed-contract') {
        $disposition = 'retained-under-parent-owner-governance'
        $authority = [string]$row.owner
        $reason = Join-Reason @('source and syntax/contract evidence reviewed', 'governed through the owning parent contract', ([string]$row.action))
        $promotionEligible = $true
    } elseif ([string]$row.classification -eq 'current-owner-contract-candidate') {
        $disposition = 'retained-current-owner-contract-candidate'
        $authority = [string]$row.owner
        $reason = Join-Reason @('source and contract structure reviewed', 'linked validator inventory recorded', ([string]$row.action))
        $promotionEligible = $true
    } elseif ($row.classification -notin @('behavior-evidence-candidate','current-owner-policy-candidate') -or $syntaxStatus -eq 'unavailable') {
        $disposition = 'owner-review-required'
        $authority = [string]$row.owner
        $reason = 'Insufficient evidence or unavailable syntax validator. No automatic promotion.'
        $promotionEligible = $false
    } else {
        $disposition = 'retained-behavior-evidence-candidate'
        $authority = [string]$row.owner
        $reason = Join-Reason @('source and executable/syntax evidence reviewed', "validator_links=$($validatorPaths.Count)", "strict_information_links=$($infoPaths.Count)", ([string]$row.action))
        $promotionEligible = $true
    }

    [ordered]@{
        path = [string]$row.path
        content_hash = $row.content_hash
        owner = [string]$row.owner
        upstream = [bool]$row.upstream
        kind = [string]$row.kind
        classification = [string]$row.classification
        terminal_disposition = $disposition
        review_complete = $true
        promotion_eligible = $promotionEligible -and $aligned[$row.path.Replace('\','/')] -and
            $topology.input_quality_gate.accepted_for_learning -is [bool] -and $topology.input_quality_gate.accepted_for_learning
        reason = $reason
        next_authority_boundary = $authority
        validator_link_count = $validatorPaths.Count
        validator_scope = $row.validator_scope
        targeted_validator_count = @($row.direct_validator_paths).Count
        independent_validator_count = $independentChecks.Count
        validator_execution = $row.validator_execution
        local_verification = $row.local_verification
        strict_information_link_count = $infoPaths.Count
        risk_flag_count = $riskFlags.Count
        execution_boundary = [string]$row.execution_boundary
    }
}

$counts = [ordered]@{}
foreach ($row in $terminalRows) {
    $key = [string]$row.terminal_disposition
    if (-not $counts.Contains($key)) { $counts[$key] = 0 }
    $counts[$key]++
}

$summary = [ordered]@{
    checked_count = $terminalRows.Count
    terminal_disposition_count = $counts.Count
    review_complete_count = @($terminalRows | Where-Object { $_.review_complete }).Count
    unresolved_repair_count = @($terminalRows | Where-Object { $_.terminal_disposition -like 'repair-required-*' }).Count
    safety_blocked_count = @($terminalRows | Where-Object { $_.terminal_disposition -eq 'safety-blocked-owner-execution-required' }).Count
    safe_validator_owner_gated_count = @($terminalRows | Where-Object { $_.terminal_disposition -eq 'retained-safe-validator-owner-gated' }).Count
    owner_boundary_count = @($terminalRows | Where-Object { $_.next_authority_boundary }).Count
    promotion_eligible_count = @($terminalRows | Where-Object { $_.promotion_eligible }).Count
    all_rows_have_terminal_disposition = (@($terminalRows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.terminal_disposition) }).Count -eq 0)
    all_rows_have_authority_boundary = (@($terminalRows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.next_authority_boundary) }).Count -eq 0)
    high_risk_execution_attempted = $false
    completion_definition = 'every reviewed row has an explicit terminal disposition, evidence reason, and next authority boundary; risk-marked rows remain owner-gated even when safe/static validator evidence is linked'
}

$output = [ordered]@{
    schema_version = 'functional_unit_terminal_disposition_review_v1'
    result = if (-not $summary.all_rows_have_terminal_disposition -or -not $summary.all_rows_have_authority_boundary) { 'failed' }
             elseif ($summary.unresolved_repair_count -or $summary.safety_blocked_count) { 'review-required' }
             else { 'passed-with-explicit-boundaries' }
    snapshot = $report.snapshot
    include_aligned = $report.include_aligned
    source_sha256 = (Get-FileHash -LiteralPath $EvidenceReport -Algorithm SHA256).Hash.ToLowerInvariant()
    source = (Resolve-Path -LiteralPath $EvidenceReport).Path
    summary = $summary
    disposition_counts = $counts
    rows = @($terminalRows)
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
}

$parent = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
}
$json = $output | ConvertTo-Json -Depth 12
[IO.File]::WriteAllText([IO.Path]::GetFullPath($OutputPath), $json + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))

$output | ConvertTo-Json -Depth 12
