[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$TopologyPath = '',
    [string]$DeepEvidencePath = '',
    [string]$FunctionalTerminalPath = '',
    [string]$OutputPath = ''
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($TopologyPath)) { $TopologyPath = Join-Path $ProjectRoot '.codex\project\unit-topology-review.json' }
if ([string]::IsNullOrWhiteSpace($DeepEvidencePath)) { $DeepEvidencePath = Join-Path $ProjectRoot '.codex\project\functional-unit-deep-evidence-review.json' }
if ([string]::IsNullOrWhiteSpace($FunctionalTerminalPath)) { $FunctionalTerminalPath = Join-Path $ProjectRoot '.codex\project\functional-unit-terminal-disposition-review.json' }
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $ProjectRoot '.codex\project\information-functional-unit-terminal-disposition-review.json' }

foreach ($path in @($TopologyPath, $DeepEvidencePath, $FunctionalTerminalPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required review report not found: $path" }
}

$topology = Get-Content -LiteralPath $TopologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$deepEvidence = Get-Content -LiteralPath $DeepEvidencePath -Raw -Encoding UTF8 | ConvertFrom-Json
$functionalTerminal = Get-Content -LiteralPath $FunctionalTerminalPath -Raw -Encoding UTF8 | ConvertFrom-Json

function Normalize-UnitKey([string]$Value) {
    return (($Value -replace '/', '\').Trim()).ToLowerInvariant()
}

. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
Assert-CurrentTopology $ProjectRoot $topology
$inputAccepted = $topology.input_quality_gate.accepted_for_learning -is [bool] -and $topology.input_quality_gate.accepted_for_learning
$chainCurrent = $deepEvidence.snapshot.id -eq $topology.snapshot.id -and
    $functionalTerminal.snapshot.id -eq $topology.snapshot.id -and
    $deepEvidence.result -eq 'analyzed' -and $functionalTerminal.result -eq 'passed-with-explicit-boundaries' -and
    $deepEvidence.checked_count -eq @($deepEvidence.rows).Count -and
    $functionalTerminal.summary.checked_count -eq @($functionalTerminal.rows).Count -and
    (Test-ReviewRows $deepEvidence $topology.architecture_fit_review.rows) -and
    (Test-ReviewRows $functionalTerminal $topology.architecture_fit_review.rows) -and
    $functionalTerminal.source_sha256 -eq (Get-FileHash -LiteralPath $DeepEvidencePath -Algorithm SHA256).Hash
$deepByPath = @{}
$sourceByPath = @{}
foreach ($row in @($deepEvidence.rows)) {
    $key = Normalize-UnitKey ([string]$row.path)
    if ($sourceByPath.ContainsKey($key)) { throw "Duplicate deep evidence: $key" }
    $sourceByPath[$key] = $row
}
foreach ($row in @($functionalTerminal.rows)) {
    $key = Normalize-UnitKey ([string]$row.path)
    if ($deepByPath.ContainsKey($key)) { throw "Duplicate disposition: $key" }
    $deepByPath[$key] = $row
}
$fitRows = @($topology.architecture_fit_review.rows)
$rows = foreach ($fit in $fitRows) {
    $path = [string]$fit.path
    $normalizedPath = Normalize-UnitKey $path
    if ($fit.unit_type -eq 'functional' -and $chainCurrent -and
        $fit.content_hash -eq $sourceByPath[$normalizedPath].content_hash -and
        $fit.content_hash -eq $deepByPath[$normalizedPath].content_hash) {
        $deep = $deepByPath[$normalizedPath]
        [ordered]@{
            unit_type = [string]$fit.unit_type
            path = $path
            content_hash = [string]$fit.content_hash
            fit_status = [string]$fit.fit_status
            evidence_source = 'functional-unit-deep-evidence-review plus functional-unit-terminal-disposition-review'
            evidence_basis = @('source-evidence', 'syntax-or-contract-evidence', 'owner-boundary-evidence', 'terminal-disposition-review')
            terminal_disposition = [string]$deep.terminal_disposition
            review_complete = $deep.review_complete -is [bool] -and $deep.review_complete
            promotion_eligible = $inputAccepted -and $fit.fit_status -eq 'aligned' -and
                $deep.independent_validator_count -gt 0 -and $deep.promotion_eligible -is [bool] -and $deep.promotion_eligible -and $deep.review_complete -is [bool] -and $deep.review_complete
            reason = [string]$deep.reason
            next_authority_boundary = [string]$deep.next_authority_boundary
            validator_link_count = [int]$deep.validator_link_count
            validator_scope = $deep.validator_scope
            independent_validator_count = [int]$deep.independent_validator_count
            targeted_validator_count = $deep.targeted_validator_count
            validator_execution = $deep.validator_execution
            local_verification = $fit.local_verification
            strict_information_link_count = [int]$deep.strict_information_link_count
            risk_flag_count = [int]$deep.risk_flag_count
            actual_function_evidence_score = if ($fit.unit_type -eq 'functional') { [int]$fit.actual_function_evidence_score } else { $null }
            actual_function_evidence = @($fit.actual_function_evidence)
            timing_metrics = if ($fit.unit_type -eq 'functional') { $fit.timing_metrics } else { $null }
            related_information_units = $fit.related_information_units
        }
        continue
    }

    $ownerResolved = -not [string]::IsNullOrWhiteSpace([string]$fit.review_owner)
    $authority = if ($ownerResolved) { $fit.review_owner } else { 'Global Experience Agent owner routing' }
    $unitType = [string]$fit.unit_type
    # A path shared by an information unit and a function is two distinct decisions.
    $pending = $unitType -eq 'functional'
    if ($pending) {
        $disposition = 'review-required'
        $basis = @('missing-or-stale-functional-evidence')
        $reason = 'No current matching functional disposition. Refresh all sources, including aligned units.'
    } elseif ($fit.fit_status -ne 'aligned' -or -not $ownerResolved) {
        $disposition = 'information-owner-review-required'
        $basis = @('information-content-check','owner-review-required')
        if ($fit.local_verification.scope -eq 'historical') { $basis += 'verified-historical-source' }
        $reason = if ($fit.local_verification.scope -eq 'historical' -and $fit.fit_status -eq 'aligned') {
            'Historical source and limits checked. Any current use requires new evidence and owner review.'
        } elseif ($fit.historical_edition) {
            $basis += 'historical-source-only'
            'Archived edition identity checked. Its claims require current evidence before use.'
        } elseif ($ownerResolved) { 'Topology identified an information review target. Keep this item quarantined.' }
            else { 'No unambiguous active owner declaration. Route for owner review before any promotion.' }
    } else {
        $disposition = 'retained-current-information-owner-governance'
        $basis = @('information-content-check','architecture-fit-aligned','owner-or-concept-boundary-evidence')
        $reason = 'The current topology review marked this information unit aligned.'
    }
    [ordered]@{
        unit_type = $unitType
        path = $path
        content_hash = [string]$fit.content_hash
        fit_status = [string]$fit.fit_status
        evidence_source = if ($pending) { 'missing-or-stale' } else { 'unit-topology-review' }
        evidence_basis = $basis
        local_verification = $fit.local_verification
        terminal_disposition = $disposition
        review_complete = -not $pending
        promotion_eligible = -not $pending -and $ownerResolved -and $fit.fit_status -eq 'aligned' -and $inputAccepted
        reason = $reason
        next_authority_boundary = $authority
        validator_link_count = 0
        strict_information_link_count = @($fit.related_functional_units).Count
        risk_flag_count = 0
        actual_function_evidence_score = if ($unitType -eq 'functional') { [int]$fit.actual_function_evidence_score } else { $null }
        actual_function_evidence = @($fit.actual_function_evidence)
        timing_metrics = if ($unitType -eq 'functional') { $fit.timing_metrics } else { $null }
        related_information_units = $fit.related_information_units
    }
}

$counts = [ordered]@{}
foreach ($row in $rows) {
    $key = [string]$row.terminal_disposition
    if (-not $counts.Contains($key)) { $counts[$key] = 0 }
    $counts[$key]++
}
$summary = [ordered]@{
    total_checked_count = $rows.Count
    information_unit_count = @($rows | Where-Object { $_.unit_type -in @('knowledge-information', 'registered-information') }).Count
    functional_unit_count = @($rows | Where-Object { $_.unit_type -eq 'functional' }).Count
    direct_deep_evidence_count = @($rows | Where-Object { $_.evidence_source -like 'functional-unit-deep-evidence-review*' }).Count
    topology_retained_count = @($rows | Where-Object { $_.evidence_source -eq 'unit-topology-review' }).Count
    review_complete_count = @($rows | Where-Object { $_.review_complete }).Count
    promotion_eligible_count = @($rows | Where-Object { $_.promotion_eligible }).Count
    safety_blocked_count = @($rows | Where-Object { $_.terminal_disposition -eq 'safety-blocked-owner-execution-required' }).Count
    safe_validator_owner_gated_count = @($rows | Where-Object { $_.terminal_disposition -eq 'retained-safe-validator-owner-gated' }).Count
    unresolved_repair_count = @($rows | Where-Object { $_.terminal_disposition -like 'repair-required-*' }).Count
    timing_metric_row_count = @($rows | Where-Object { $_.unit_type -eq 'functional' -and $null -ne $_.timing_metrics }).Count
    timing_metric_observed_count = @($rows | Where-Object { $_.unit_type -eq 'functional' -and $_.timing_metrics.status -eq 'observed' }).Count
    timing_metric_unmapped_count = @($rows | Where-Object { $_.unit_type -eq 'functional' -and $_.timing_metrics.status -eq 'unmapped' }).Count
    all_rows_have_terminal_disposition = (@($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.terminal_disposition) }).Count -eq 0)
    all_rows_have_authority_boundary = (@($rows | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.next_authority_boundary) }).Count -eq 0)
    high_risk_execution_attempted = $false
    completion_definition = 'all current knowledge, registered-information, and functional rows have an explicit evidence source, terminal disposition, reason, and next authority boundary; terminal review does not imply promotion or high-risk execution'
}

$output = [ordered]@{
    schema_version = 'information_functional_unit_terminal_disposition_review_v1'
    snapshot = $topology.snapshot
    deep_evidence_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $DeepEvidencePath).Hash.ToLowerInvariant()
    functional_terminal_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $FunctionalTerminalPath).Hash.ToLowerInvariant()
    result = if (-not $summary.all_rows_have_terminal_disposition -or -not $summary.all_rows_have_authority_boundary) { 'failed' }
             elseif (-not $chainCurrent -or $summary.review_complete_count -ne $rows.Count -or -not $inputAccepted) { 'review-required' }
             else { 'passed-full-current-snapshot' }
    source_reports = [ordered]@{
        topology = (Resolve-Path -LiteralPath $TopologyPath).Path
        deep_evidence = (Resolve-Path -LiteralPath $DeepEvidencePath).Path
        functional_terminal = (Resolve-Path -LiteralPath $FunctionalTerminalPath).Path
    }
    summary = $summary
    disposition_counts = $counts
    rows = @($rows)
    generated_at = (Get-Date).ToUniversalTime().ToString('o')
}

$parent = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
$json = $output | ConvertTo-Json -Depth 12
$outputAbsolutePath = [IO.Path]::GetFullPath($OutputPath)
[IO.File]::WriteAllText($outputAbsolutePath, $json + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
$output | ConvertTo-Json -Depth 12
