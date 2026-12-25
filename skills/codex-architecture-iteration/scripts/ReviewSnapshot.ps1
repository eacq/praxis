# Read existing results only. Never run reviewed subjects during topology inspection.
function Get-CurrentUnitChecks([string]$ArchitectureRoot) {
    $index = @{}
    $verifier = Join-Path $ArchitectureRoot 'scripts/unit_checks/verify_records.py'
    $reviewed = Join-Path $ArchitectureRoot 'scripts/unit_checks/reviewed.json'
    if (-not [IO.File]::Exists($verifier) -or -not [IO.File]::Exists($reviewed)) { return $index }
    $python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $python) { return $index }
    $json = & $python.Source -I -B -X utf8 $verifier --current
    if ($LASTEXITCODE -ne 0) { throw 'Could not verify local test records.' }
    $result = $json | ConvertFrom-Json -ErrorAction Stop
    if ($result.status -notin 'passed','stale','invalid' -or $result.count -ne @($result.valid).Count) {
        throw 'Invalid local test record verification result.'
    }
    if ($result.status -eq 'invalid') { return $index }
    foreach ($item in $result.valid) {
        if ($index.ContainsKey($item.target) -or $item.binding -cnotmatch '^[a-f0-9]{64}$') {
            throw 'Duplicate or incomplete local evidence.'
        }
        $index[$item.target] = $item
    }
    return $index
}

function Get-UnitCheckReference($Unit, [hashtable]$Index, [string]$Owner, [switch]$Historical) {
    $item = $Index[$Unit.path.Replace('\','/')]
    if (-not $item -or [string]$item.owner -cne $Owner -or ($item.scope -eq 'historical') -ne $Historical.IsPresent) { return }
    [ordered]@{
        scope = $item.scope
        case = $item.case
        validator = $item.validator
        binding = $item.binding
    }
}

# A review covers content, not just the last commit or the number of paths.
# Include validators and catalogues even when they have no separate unit row.
function Get-ReviewSnapshot([string]$ArchitectureRoot, [object[]]$Rows) {
    $base = (Resolve-Path -LiteralPath $ArchitectureRoot).Path.TrimEnd('\') + '\'
    $files = @{}
    $paths = @(& git -C $base -c core.quotePath=false ls-files --cached --others --exclude-standard -- skills scripts agent/40-runtime agent/80-maintenance knowledge-vault/30-Knowledge)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot establish review source inventory.' }
    $inputs = @('module-registry.json', 'config/agent-system.json', 'config/global-experience-agent-registry.json',
        'config/agent-owner-connections.json', 'config/agent-terminology-normalization-policy.json',
        'config/agent-task-summary-contract.json', 'config/agent-codebase-memory-policy.json',
        'config/agent-structural-optimization-policy.json', 'config/agent-relation-evolution-policy.json',
        'config/agent-chunking-retrieval-policy.json', 'config/agent-transport-recovery-policy.json',
        'config/owner-self-iteration-policy.json', 'config/agent-skill-invocation-policy.json', 'config/candidate-processing-policy.json',
        'knowledge-vault/90-Sources/historical-notes.json', 'scripts/unit_checks/reviewed.json', 'docs/assets/codebase-memory-mcp-labeled.png',
        'skills/codex-self-evolution/subskills/self-deep-check/references/review-scope-coverage-contract.json')
    foreach ($catalog in 'agent/30-resources/functional/catalog.json','agent/30-resources/information/catalog.json') {
        $inputs += $catalog
        $inputs += @((Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $base $catalog) | ConvertFrom-Json).units)
    }
    $inputs += @($paths | Where-Object { $_ -match '(?:^|/)SKILL\.md$|(?:^|/)agents/openai\.yaml$|\.(ps1|py|mjs|js|ts)$|^knowledge-vault/30-Knowledge/[^/]+\.md$' })
    # A revised archive attachment invalidates prior conclusions just like a changed test.
    $inputs += @($paths | Where-Object {
        $_ -match '^knowledge-vault/30-Knowledge/.+\.(?:csv|pdf|json|png)$'
    })
    $hasher = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($inputFile in $inputs) {
            $key = $inputFile.Replace('\','/').ToLowerInvariant()
            if ($files.ContainsKey($key)) { continue }
            $absolute = [IO.Path]::GetFullPath((Join-Path $base $inputFile))
            if (-not $absolute.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { throw "Review input outside architecture: $key" }
            if (-not [IO.File]::Exists($absolute)) { continue }
            $stream = [IO.File]::OpenRead($absolute)
            try { $files[$key] = [BitConverter]::ToString($hasher.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
            finally { $stream.Dispose() }
        }
        $units = @{}
        # Bind syntax validators as well as source. Tool availability affects the decision.
        foreach ($tool in 'python','node') {
            $cmd = Get-Command $tool -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            $files["tool|$tool"] = if ($cmd) { "$($cmd.Source)@$($cmd.Version)" } else { 'unavailable' }
        }
        $files['tool|powershell'] = $PSVersionTable.PSVersion.ToString()
        foreach ($row in $Rows) {
            $path = ([string]$row.path).Replace('\','/').ToLowerInvariant()
            $key = "$($row.unit_type)|$path"
            if ($units.ContainsKey($key) -or -not $files.ContainsKey($path) -or $files[$path] -ne $row.content_hash) {
                throw "Missing, changed or duplicate review input: $key. Refresh topology."
            }
            # These decisions are consumed downstream. Bind them alongside the source bytes.
            $units[$key] = ([ordered]@{
                fit = [string]$row.fit_status
                owner = [string]$row.inferred_owner
                review_owner = [string]$row.review_owner
                typed_contract = [bool]$row.typed_skill_contract
                skill_route = [string]$row.skill_route
                policy_validators = @($row.policy_validators | Where-Object { $_ })
                evidence = @($row.actual_function_evidence | Where-Object { $_ })
                score = [int]$row.actual_function_evidence_score
                local_verification = @([string]$row.local_verification.scope, [string]$row.local_verification.case,
                    [string]$row.local_verification.validator, [string]$row.local_verification.binding)
                references = @($row.related_functional_units | Where-Object path | ForEach-Object { $_.path.Replace('\','/') })
            } | ConvertTo-Json -Compress -Depth 4)
        }
        $entries = @($files.Keys | ForEach-Object { "$_=$($files[$_])" }) + @($units.Keys | ForEach-Object { "$_=$($units[$_])" })
        [Array]::Sort($entries, [StringComparer]::Ordinal)
        $bytes = [Text.Encoding]::UTF8.GetBytes(($entries -join "`n"))
        [ordered]@{
            id = [BitConverter]::ToString($hasher.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()
            source_count = $files.Count
            unit_count = $units.Count
        }
    } finally { $hasher.Dispose() }
}

function Assert-CurrentTopology([string]$ArchitectureRoot, $Topology) {
    $snapshot = Get-ReviewSnapshot $ArchitectureRoot @($Topology.architecture_fit_review.rows)
    if ($snapshot.unit_count -eq 0 -or $snapshot.id -ne $Topology.snapshot.id -or
        $snapshot.unit_count -ne $Topology.snapshot.unit_count -or $snapshot.source_count -ne $Topology.snapshot.source_count) {
        throw 'Topology lacks a matching source snapshot. Refresh topology before using review evidence.'
    }
}

# A partial analysis is useful on its own. Never silently count it as full coverage.
function Test-ReviewRows($Report, [object[]]$FitRows, [switch]$AllUnits, [switch]$Full, [switch]$ContentOnly, [switch]$Normalized) {
    $expected = @{}
    $checks = @{}
    foreach ($item in $FitRows) {
        if ($AllUnits -or $item.unit_type -eq 'functional') {
            $key = "$($item.unit_type)|$($item.path.Replace('\','/'))"
            $expected[$key] = $item.content_hash
            $checks[$key] = $item.local_verification
        }
    }
    foreach ($row in @($Report.rows)) {
        if (-not $row.path -or -not $row.content_hash) { return $false }
        $type = if ($AllUnits) { $row.unit_type } else { 'functional' }
        $key = "$type|$($row.path.Replace('\','/'))"
        if ($expected[$key] -ne $row.content_hash) { return $false }
        if (-not $ContentOnly) {
            $proof = if ($Normalized) { $row.actual_function_evidence.local_verification } else { $row.local_verification }
            if ([bool]$checks[$key] -ne [bool]$proof) { return $false }
            if ($proof) {
                foreach ($field in 'scope','case','validator','binding') {
                    if ($proof.$field -isnot [string] -or $proof.$field -cne $checks[$key].$field) { return $false }
                }
            }
        }
        $expected.Remove($key)
    }
    return (-not ($AllUnits -or $Full) -or $expected.Count -eq 0)
}

function Get-ReviewSummary($Summary, $Report, $Snapshot, [bool]$Compatible = $true) {
    if ($null -eq $Summary) { return [ordered]@{ checked=$false; status='unavailable' } }
    if (-not $Compatible -or -not $Report.snapshot.id -or $Report.snapshot.id -ne $Snapshot.id -or
        $Report.result -notin @('analyzed','passed-with-explicit-boundaries','passed-full-current-snapshot')) {
        $Summary.checked = $false
        return [ordered]@{ checked=$false; status='review-required'; generated_at=$Report.generated_at; historical=$Summary }
    }
    $Summary['snapshot_id'] = $Snapshot.id
    $Summary['status'] = 'current'
    $Summary['generated_at'] = $Report.generated_at
    return $Summary
}

# Read all links together. A new terminal file must never make a stale upstream report current.
function Get-LinkedReviewSummaries([string]$Project, $Snapshot, [object[]]$ArchitectureFitRows, [bool]$Accepted) {
    $deepEvidence = $terminalDisposition = $fullTerminalDisposition = $null
    $deepEvidencePath = Join-Path $project '.codex\project\functional-unit-deep-evidence-review.json'
    $deepEvidenceSummary = $null
    if (Test-Path -LiteralPath $deepEvidencePath -PathType Leaf) {
        try {
            $deepEvidence = Get-Content -LiteralPath $deepEvidencePath -Raw -Encoding UTF8 | ConvertFrom-Json
            $deepEvidenceSummary = [ordered]@{
                checked_count = $deepEvidence.checked_count
                include_aligned = $deepEvidence.include_aligned
                missing_source_count = $deepEvidence.missing_source_count
                syntax_failed_count = $deepEvidence.syntax_failed_count
                syntax_unavailable_count = $deepEvidence.syntax_unavailable_count
                syntax_passed_count = $deepEvidence.syntax_passed_count
                validator_link_count = $deepEvidence.validator_link_count
                risk_marked_count = @($deepEvidence.rows | Where-Object { @($_.risk_flags).Count }).Count
                targeted_reference_count = $deepEvidence.targeted_reference_count
                owner_suite_only_count = $deepEvidence.owner_suite_only_count
                no_validator_count = $deepEvidence.no_validator_count
                information_link_count = $deepEvidence.information_link_count
                classification_counts = $deepEvidence.classification_counts
                report = '.codex/project/functional-unit-deep-evidence-review.json'
                checked = $true
            }
        } catch { $deepEvidenceSummary = $null }
    }
    $terminalDispositionPath = Join-Path $project '.codex\project\functional-unit-terminal-disposition-review.json'
    $terminalDispositionSummary = $null
    if (Test-Path -LiteralPath $terminalDispositionPath -PathType Leaf) {
        try {
            $terminalDisposition = Get-Content -LiteralPath $terminalDispositionPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $terminalDispositionSummary = [ordered]@{
                checked_count = $terminalDisposition.summary.checked_count
                review_complete_count = $terminalDisposition.summary.review_complete_count
                safety_blocked_count = $terminalDisposition.summary.safety_blocked_count
                unresolved_repair_count = $terminalDisposition.summary.unresolved_repair_count
                all_rows_have_terminal_disposition = $terminalDisposition.summary.all_rows_have_terminal_disposition
                all_rows_have_authority_boundary = $terminalDisposition.summary.all_rows_have_authority_boundary
                disposition_counts = $terminalDisposition.disposition_counts
                report = '.codex/project/functional-unit-terminal-disposition-review.json'
                checked = $true
            }
        } catch { $terminalDispositionSummary = $null }
    }
    $fullTerminalDispositionPath = Join-Path $project '.codex\project\information-functional-unit-terminal-disposition-review.json'
    $fullTerminalDispositionSummary = $null
    if (Test-Path -LiteralPath $fullTerminalDispositionPath -PathType Leaf) {
        try {
            $fullTerminalDisposition = Get-Content -LiteralPath $fullTerminalDispositionPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $fullTerminalDispositionSummary = [ordered]@{
                total_checked_count = $fullTerminalDisposition.summary.total_checked_count
                information_unit_count = $fullTerminalDisposition.summary.information_unit_count
                functional_unit_count = $fullTerminalDisposition.summary.functional_unit_count
                direct_deep_evidence_count = $fullTerminalDisposition.summary.direct_deep_evidence_count
                topology_retained_count = $fullTerminalDisposition.summary.topology_retained_count
                review_complete_count = $fullTerminalDisposition.summary.review_complete_count
                safety_blocked_count = $fullTerminalDisposition.summary.safety_blocked_count
                unresolved_repair_count = $fullTerminalDisposition.summary.unresolved_repair_count
                timing_metric_row_count = $fullTerminalDisposition.summary.timing_metric_row_count
                timing_metric_observed_count = $fullTerminalDisposition.summary.timing_metric_observed_count
                timing_metric_unmapped_count = $fullTerminalDisposition.summary.timing_metric_unmapped_count
                all_rows_have_terminal_disposition = $fullTerminalDisposition.summary.all_rows_have_terminal_disposition
                all_rows_have_authority_boundary = $fullTerminalDisposition.summary.all_rows_have_authority_boundary
                disposition_counts = $fullTerminalDisposition.disposition_counts
                report = '.codex/project/information-functional-unit-terminal-disposition-review.json'
                checked = $true
            }
        } catch { $fullTerminalDispositionSummary = $null }
    }

    # Invalidate dependent summaries even if only the upstream report changed.
    $deepCurrent = $accepted -and $deepEvidence.snapshot.id -eq $snapshot.id -and
        $deepEvidence.result -eq 'analyzed' -and $deepEvidence.checked_count -eq @($deepEvidence.rows).Count -and
        (Test-ReviewRows $deepEvidence $architectureFitRows -Full:($deepEvidence.include_aligned -is [bool] -and $deepEvidence.include_aligned))
    $terminalCurrent = $deepCurrent -and $terminalDisposition.snapshot.id -eq $snapshot.id -and
        $terminalDisposition.result -eq 'passed-with-explicit-boundaries' -and
        $terminalDisposition.source_sha256 -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $deepEvidencePath).Hash -and
        $terminalDisposition.summary.checked_count -eq $deepEvidence.checked_count -and
        $terminalDisposition.summary.checked_count -eq @($terminalDisposition.rows).Count -and
        (Test-ReviewRows $terminalDisposition $architectureFitRows -Full:([bool]$deepEvidence.include_aligned))
    $fullCurrent = $terminalCurrent -and $fullTerminalDisposition.snapshot.id -eq $snapshot.id -and
        $fullTerminalDisposition.result -eq 'passed-full-current-snapshot' -and
        $fullTerminalDisposition.deep_evidence_sha256 -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $deepEvidencePath).Hash -and
        $fullTerminalDisposition.functional_terminal_sha256 -eq (Get-FileHash -Algorithm SHA256 -LiteralPath $terminalDispositionPath).Hash -and
        $fullTerminalDisposition.summary.total_checked_count -eq $snapshot.unit_count -and
        $fullTerminalDisposition.summary.review_complete_count -eq $snapshot.unit_count -and
        (Test-ReviewRows $fullTerminalDisposition $architectureFitRows -AllUnits)
    return [ordered]@{
        deep_evidence_review = Get-ReviewSummary $deepEvidenceSummary $deepEvidence $snapshot $deepCurrent
        terminal_disposition_review = Get-ReviewSummary $terminalDispositionSummary $terminalDisposition $snapshot $terminalCurrent
        full_terminal_disposition_review = Get-ReviewSummary $fullTerminalDispositionSummary $fullTerminalDisposition $snapshot $fullCurrent
    }
}

# Match the actual flagged rows, not just the number of decisions.
function Test-RiskCoverage($Risk, $Evidence) {
    $pending = @{}
    foreach ($item in $Evidence.rows) {
        if (@($item.risk_flags).Count) { $pending[$item.path] = $item }
    }
    if ($Risk.summary.total_risk_marked_rows -ne $pending.Count -or $Risk.summary.blocked_missing_validator_count -ne 0 -or
        $Risk.summary.live_side_effect_attempted -isnot [bool] -or $Risk.summary.live_side_effect_attempted) { return $false }
    foreach ($row in $Risk.rows) {
        if (-not $row.path -or -not $pending.ContainsKey($row.path)) { return $false }
        $source = $pending[$row.path]
        $live = @($source.risk_flags | Where-Object { $_ -in @('credential-or-auth','external-or-process','installation-or-destructive-intent') }).Count
        $expected = if ($live) { 'owner-gated-live-side-effect' } else { 'owner-gated-local-write' }
        if ($row.promotion_eligible -isnot [bool] -or $row.promotion_eligible -or
            $row.live_side_effect_attempted -isnot [bool] -or $row.live_side_effect_attempted -or
            $row.resolution_status -ne $expected -or -not $source.owner -or $row.owner -ne $source.owner -or
            $row.next_authority_boundary -ne $source.owner -or $row.content_hash -ne $source.content_hash -or
            $row.validator_execution -ne 'not-run-by-review' -or $row.validator_scope -ne $source.validator_scope -or
            $source.validator_scope -notin @('targeted-reference','owner-suite-only') -or
            -not $source.validator_paths -or $row.path -in $source.validator_paths -or
            ($row.validator_paths -join '|') -ne ($source.validator_paths -join '|') -or
            ($row.risk_flags -join '|') -ne ($source.risk_flags -join '|')) { return $false }
        $pending.Remove($row.path)
    }
    return ($pending.Count -eq 0)
}

function Get-AdmissionReviewLinks([string]$Root, $Topology) {
    Assert-CurrentTopology $Root $Topology
    $links = Get-LinkedReviewSummaries $Root $Topology.snapshot $Topology.architecture_fit_review.rows $Topology.input_quality_gate.accepted_for_learning
    foreach ($field in $links.Keys) {
        if ($links[$field].status -ne 'current' -or $links[$field].checked -ne $true) {
            throw "Missing or stale review dependency: $field. Refresh the full review."
        }
    }
    if ($links.deep_evidence_review.include_aligned -isnot [bool] -or -not $links.deep_evidence_review.include_aligned) {
        throw 'Admission requires full functional evidence, including aligned units.'
    }
    if ($links.deep_evidence_review.missing_source_count -ne 0 -or $links.deep_evidence_review.syntax_unavailable_count -ne 0 -or
        $links.deep_evidence_review.syntax_failed_count -ne 0 -or
        $links.terminal_disposition_review.unresolved_repair_count -ne 0 -or $links.terminal_disposition_review.safety_blocked_count -ne 0 -or
        $links.full_terminal_disposition_review.unresolved_repair_count -ne 0 -or $links.full_terminal_disposition_review.safety_blocked_count -ne 0) {
        throw 'Missing or stale review dependency: unresolved source, syntax or safety block.'
    }
    $riskPath = Join-Path $Root '.codex/project/risk-marked-functional-unit-resolution.json'
    $evidencePath = Join-Path $Root '.codex/project/functional-unit-deep-evidence-review.json'
    $risk = Get-Content -LiteralPath $riskPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($risk.snapshot.id -ne $Topology.snapshot.id -or
        $risk.source_sha256 -ne (Get-FileHash -LiteralPath $evidencePath -Algorithm SHA256).Hash -or
        $risk.result -ne 'all-risk-rows-explicitly-owner-resolved' -or
        @($risk.rows).Count -ne $links.deep_evidence_review.risk_marked_count -or
        -not (Test-RiskCoverage $risk (Get-Content -LiteralPath $evidencePath -Raw -Encoding UTF8 | ConvertFrom-Json)) -or
        -not (Test-ReviewRows $risk $Topology.architecture_fit_review.rows -ContentOnly)) {
        throw 'Missing or stale review dependency: risk resolution.'
    }
    return $links
}

function Assert-CurrentNormalization([string]$Root, $Topology, $Normalization) {
    $terminalPath = Join-Path $Root '.codex/project/information-functional-unit-terminal-disposition-review.json'
    $timingPath = Join-Path $Root '.codex/project/timing-analysis/functional-unit-timing-ledger.json'
    $riskPath = Join-Path $Root '.codex/project/risk-marked-functional-unit-resolution.json'
    if ($Normalization.risk_sha256 -ne (Get-FileHash -LiteralPath $riskPath -Algorithm SHA256).Hash -or
        $Normalization.timing_sha256 -ne (Get-FileHash -LiteralPath $timingPath -Algorithm SHA256).Hash -or
        -not $Normalization.snapshot.id -or $Normalization.snapshot.id -ne $Topology.snapshot.id -or
        $Normalization.terminal_sha256 -ne (Get-FileHash -LiteralPath $terminalPath -Algorithm SHA256).Hash -or
        -not (Test-ReviewRows $Normalization $Topology.architecture_fit_review.rows -AllUnits -Normalized)) {
        throw 'Normalization does not match the current terminal evidence. Refresh the full review.'
    }
}

# A path survives a rebuild. Only measured timings with the matching source digest
# can describe the current implementation. Leave legacy observations in their source.
function Get-ObservedTimingIndex($Inventory) {
    $index = @{}
    foreach ($item in @($Inventory.functional_units)) {
        if ($item.timing_metrics.status -ne 'observed' -or -not $item.path) { continue }
        $key = ([string]$item.path).Replace('/','\')
        if ($index.ContainsKey($key)) { $index[$key] = $null }
        else { $index[$key] = $item }
    }
    return $index
}

function Test-CurrentTiming($Observation, [string]$Hash) {
    if ($Hash -notmatch '^[a-f0-9]{64}$' -or $Observation.content_hash -ne $Hash) { return $false }
    $metrics = $Observation.timing_metrics
    $duration = $metrics.composite_time_seconds
    $count = $metrics.sample_count
    return ($metrics.status -eq 'observed' -and $metrics.is_estimate -is [bool] -and -not $metrics.is_estimate -and
        ($count -is [int] -or $count -is [long]) -and $count -gt 0 -and
        ($duration -is [int] -or $duration -is [long] -or $duration -is [double] -or $duration -is [decimal]) -and
        $duration -ge 0 -and -not [double]::IsInfinity([double]$duration))
}

# A policy update changes a registered input too. Both callers must rebuild the
# same dependency chain before the new terms are used as evidence.
function Invoke-AdmissionReview(
    [string]$Root, $Inventory,
    [string]$PolicyPath = 'config/agent-terminology-normalization-policy.json',
    [string]$NormalizationReport = '.codex/project/terminology-normalization/agent-unit-terminology-normalization.json'
) {
    $topologyPath = Join-Path $Root '.codex/project/unit-topology-review.json'
    $scripts = Join-Path $root 'skills\codex-architecture-iteration\scripts'
    & (Join-Path $scripts 'Invoke-UnitTopologyReview.ps1') -ProjectRoot $root -ComparisonInventory $Inventory -Apply | Out-Null
    & (Join-Path $scripts 'Invoke-FunctionalUnitDeepEvidenceReview.ps1') -ProjectRoot $root -IncludeAligned -Apply | Out-Null
    & (Join-Path $scripts 'Invoke-FunctionalUnitTimingLedger.ps1') -ProjectRoot $root -Apply | Out-Null
    & (Join-Path $scripts 'Invoke-RiskMarkedFunctionalUnitResolution.ps1') -ProjectRoot $root -Apply | Out-Null
    & (Join-Path $scripts 'Invoke-FunctionalUnitTerminalDispositionReview.ps1') -ProjectRoot $root | Out-Null
    & (Join-Path $scripts 'Invoke-InformationFunctionalUnitTerminalDispositionReview.ps1') -ProjectRoot $root | Out-Null
    # Refresh only downstream summaries so the first inventory delta remains visible.
    $topology = Get-Content -LiteralPath $topologyPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $links = Get-AdmissionReviewLinks $root $topology
    foreach ($field in $links.Keys) { $topology.$field = $links[$field] }
    [IO.File]::WriteAllText($topologyPath, (($topology | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    & (Join-Path $scripts 'Invoke-AgentTerminologyNormalizationReview.ps1') -ProjectRoot $root -PolicyPath $PolicyPath -OutputPath $NormalizationReport -Apply | Out-Null
    return $topology
}

function Invoke-OwnerAlignmentCheck([string]$ArchitectureRoot, [switch]$Record) {
    $root = (Resolve-Path -LiteralPath $ArchitectureRoot).Path
    $python = if ($env:CODEX_PYTHON) { $env:CODEX_PYTHON }
        elseif (Test-Path -LiteralPath (Join-Path $root '.codex/runtime/env/python.exe')) { Join-Path $root '.codex/runtime/env/python.exe' }
        else { 'python' }
    $options = @('-I', '-B', '-X', 'utf8', (Join-Path $PSScriptRoot 'review_alignment.py'))
    if ($Record) { $options += '--record' }
    $reviewLines = & $python @options
    if ($LASTEXITCODE -ne 0) { throw "Owner alignment requires attention. $($reviewLines -join ' ')" }
    return ($reviewLines | ConvertFrom-Json)
}
