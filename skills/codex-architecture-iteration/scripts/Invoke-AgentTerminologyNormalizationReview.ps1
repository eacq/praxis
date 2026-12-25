[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$TerminalReport = '.codex/project/information-functional-unit-terminal-disposition-review.json',
    [string]$DeepEvidenceReport = '.codex/project/functional-unit-deep-evidence-review.json',
    [string]$TopologyReport = '.codex/project/unit-topology-review.json',
    [string]$TimingLedger = '.codex/project/timing-analysis/functional-unit-timing-ledger.json',
    [string]$PolicyPath = 'config/agent-terminology-normalization-policy.json',
    [string]$OutputPath = '.codex/project/terminology-normalization/agent-unit-terminology-normalization.json',
    [switch]$SummaryOnly,
    [switch]$Apply,
    [string]$RiskReport = '.codex/project/risk-marked-functional-unit-resolution.json'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path

function Resolve-ProjectFile([string]$RelativePath) {
    $path = Join-Path $root ($RelativePath -replace '/', '\')
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required terminology-normalization source is missing: $RelativePath" }
    return $path
}

function Read-Json([string]$RelativePath) {
    return Get-Content -LiteralPath (Resolve-ProjectFile $RelativePath) -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Normalize-Path([string]$Path) { return ($Path -replace '\\', '/').TrimStart('/') }

function ConvertTo-DisplayWords([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return 'Unnamed' }
    $text = (($Value -replace '\\', '/') -split '/')[-1]
    $text = $text -replace '\.[^.]+$', ''
    $text = [regex]::Replace($text, '([a-z0-9])([A-Z])', '$1 $2')
    $text = ($text -replace '[-_]+', ' ' -replace '\s+', ' ').Trim()
    return [Globalization.CultureInfo]::InvariantCulture.TextInfo.ToTitleCase($text.ToLowerInvariant())
}

function Get-FrontmatterValue([string]$Path, [string]$Name) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    $pattern = '(?m)^' + [regex]::Escape($Name) + ':\s*([^\r\n]+)'
    if ($text -match $pattern) { return $matches[1].Trim() }
    return $null
}

function Get-ScriptTerm([string]$Stem, [object]$Policy) {
    foreach ($property in $Policy.script_verb_terms.PSObject.Properties) {
        if ($Stem -match ('^' + [regex]::Escape($property.Name) + '[-_]')) { return [string]$property.Value }
    }
    $lower = $Stem.ToLowerInvariant()
    if ($lower -match '(^|[-_])(test|validate|check)([-_]|$)') { return 'Validator' }
    if ($lower -match '(^|[-_])(build|new|generate|create)([-_]|$)') { return 'Generator' }
    if ($lower -match '(^|[-_])(sync|update|refresh)([-_]|$)') { return 'Synchronizer' }
    if ($lower -match '(^|[-_])(convert|transform)([-_]|$)') { return 'Converter' }
    if ($lower -match '(^|[-_])install([-_]|$)') { return 'Installer' }
    return 'Executable Functional Unit'
}

$policy = Read-Json $PolicyPath
$terminal = Read-Json $TerminalReport
$deep = Read-Json $DeepEvidenceReport
$topology = Read-Json $TopologyReport
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
Assert-CurrentTopology $root $topology
if ($terminal.result -ne 'passed-full-current-snapshot' -or $deep.snapshot.id -ne $topology.snapshot.id -or
    $terminal.snapshot.id -ne $topology.snapshot.id -or $deep.result -ne 'analyzed' -or
    $terminal.deep_evidence_sha256 -ne (Get-FileHash -Algorithm SHA256 -LiteralPath (Resolve-ProjectFile $DeepEvidenceReport)).Hash -or
    -not (Test-ReviewRows $terminal $topology.architecture_fit_review.rows -AllUnits) -or
    -not (Test-ReviewRows $deep $topology.architecture_fit_review.rows -Full)) {
    throw 'Only same-snapshot terminal and deep evidence can be normalized. Refresh the reviews first.'
}
$timing = Read-Json $TimingLedger
if ($timing.snapshot.id -ne $topology.snapshot.id -or
    -not (Test-ReviewRows @{rows=$timing.functional_units} $topology.architecture_fit_review.rows -Full -ContentOnly)) {
    throw 'The timing ledger is stale or incomplete. Refresh the full review.'
}
$registry = Read-Json 'config/global-experience-agent-registry.json'
$owners = Read-Json 'config/agent-owner-connections.json'

$deepByPath = @{}
foreach ($row in @($deep.rows)) { $deepByPath[(Normalize-Path $row.path).ToLowerInvariant()] = $row }
$timingByPath = @{}
foreach ($row in @($timing.functional_units)) { $timingByPath[(Normalize-Path $row.path).ToLowerInvariant()] = $row }

$unitRows = [Collections.Generic.List[object]]::new()
foreach ($sourceRow in @($terminal.rows)) {
    $path = Normalize-Path ([string]$sourceRow.path)
    $key = $path.ToLowerInvariant()
    $isFunctional = $sourceRow.unit_type -eq 'functional'
    $deepRow = if ($isFunctional -and $deepByPath.ContainsKey($key)) { $deepByPath[$key] } else { $null }
    $timingRow = if ($isFunctional -and $timingByPath.ContainsKey($key)) { $timingByPath[$key] } else { $null }
    $absolutePath = $null
    $sourceExists = $false
    try {
        $absolutePath = Join-Path $root ($path -replace '/', '\')
        $sourceExists = Test-Path -LiteralPath $absolutePath -PathType Leaf
    } catch {
        $sourceExists = $false
    }
    $leafName = (($path -replace '\\', '/') -split '/')[-1]
    $baseName = $leafName -replace '\.[^.]+$', ''
    $declaredName = $null
    $canonicalName = $baseName
    $displayName = ConvertTo-DisplayWords $baseName
    $canonicalTerm = $null
    $disposition = $null
    $compatibilityAlias = $null
    $reason = $null

    if (-not $isFunctional) {
        $canonicalTerm = [string]$policy.information_terms.($sourceRow.unit_type)
        if ([string]::IsNullOrWhiteSpace($canonicalTerm)) { $canonicalTerm = 'Information Unit' }
        $canonicalName = $baseName
        $disposition = 'canonical-expression-attached-identifier-retained'
        $reason = 'The information unit is normalized by its current content-bearing title and registered information class; its path remains an inventory coordinate.'
    } elseif ($path -match '/SKILL\.md$') {
        $declaredName = Get-FrontmatterValue $absolutePath 'name'
        $parts = $path -split '/'
        if ($path -match '/upstream/SKILL\.md$') {
            $canonicalTerm = 'Upstream Material'
            $canonicalName = if ($declaredName) { $declaredName } else { $baseName }
            $disposition = 'upstream-preserved-local-owner-normalized'
            $reason = 'The upstream contract is preserved verbatim; local terminology and authority are supplied by its owner wrapper.'
        } elseif ($parts.Count -eq 3 -and $parts[0] -eq 'skills') {
            $canonicalTerm = 'Owner Skill'
            $canonicalName = $parts[1]
            if ($declaredName -eq $canonicalName) {
                $disposition = 'retained-canonical-identifier'
                $reason = 'The declared skill name matches the active owner identity and current contract.'
            } else {
                $compatibilityAlias = $declaredName
                $disposition = 'live-identifier-migration-required'
                $reason = 'The active owner declaration differs from its canonical owner identity and requires a migration before activation.'
            }
        } else {
            $canonicalTerm = 'Owner-internal Subskill'
            $owner = if ($deepRow -and $deepRow.owner) { [string]$deepRow.owner } elseif ($parts.Count -gt 1) { $parts[1] } else { 'unrouted-owner' }
            $capability = if ($path -match '^skills/[^/]+/subskills/imported-codex-home/([^/]+)/SKILL\.md$') { $matches[1] } elseif ($path -match '^skills/[^/]+/subskills/([^/]+)/SKILL\.md$') { $matches[1] } else { $baseName }
            $canonicalName = "$owner-$capability"
            if ($declaredName -eq $canonicalName) {
                $disposition = 'retained-canonical-identifier'
                $reason = 'The declared subskill name exposes its owner and actual capability.'
            } else {
                $compatibilityAlias = $declaredName
                $disposition = 'semantic-normalized-compatibility-identifier-retained'
                $reason = 'The owner-prefixed canonical name is recorded, while the current callable identifier is retained until a complete live-interface migration is proven.'
            }
        }
        if ($declaredName) { $displayName = ConvertTo-DisplayWords $canonicalName }
    } else {
        $canonicalTerm = Get-ScriptTerm $baseName $policy
        $owner = if ($deepRow -and $deepRow.owner) { [string]$deepRow.owner } else { 'unrouted-owner' }
        $canonicalName = "$owner/$baseName"
        $displayName = ConvertTo-DisplayWords $baseName
        $disposition = 'canonical-expression-attached-identifier-retained'
        $reason = 'The executable is classified from its command contract and current deep-evidence row; the filename remains a stable machine identifier.'
    }

    $evidenceBasis = if ($deepRow) { @($deepRow.evidence_kinds) } else { @($sourceRow.evidence_basis) }
    if ($evidenceBasis.Count -eq 0) { $evidenceBasis = @('current-contract-and-topology-evidence') }
    $actualFunctionEvidence = if ($deepRow) {
        [ordered]@{
            classification = $deepRow.classification
            evidence_count = $deepRow.evidence_count
            validator_count = @($deepRow.validator_paths).Count
            validator_scope = $deepRow.validator_scope
            targeted_validator_count = @($deepRow.direct_validator_paths).Count
            validator_execution = $deepRow.validator_execution
            information_link_count = @($deepRow.information_paths).Count
            syntax_status = $deepRow.syntax.status
            risk_flags = @($deepRow.risk_flags)
        }
    } else {
        [ordered]@{
            classification = $sourceRow.fit_status
            evidence_count = @($evidenceBasis).Count
            validator_count = $sourceRow.validator_link_count
            information_link_count = $sourceRow.strict_information_link_count
            syntax_status = 'not-applicable'
            risk_flags = @()
        }
    }

    if ($sourceRow.local_verification) {
        $actualFunctionEvidence['local_verification'] = $sourceRow.local_verification
    }
    $unitRows.Add([pscustomobject][ordered]@{
        unit_type = [string]$sourceRow.unit_type
        content_hash = $sourceRow.content_hash
        path = $path
        machine_identifier = $path
        source_exists = $sourceExists
        declared_name = $declaredName
        canonical_name = $canonicalName
        display_name = $displayName
        canonical_term = $canonicalTerm
        canonical_expression = "$displayName — $canonicalTerm"
        compatibility_alias = $compatibilityAlias
        terminology_normalization_disposition = $disposition
        actual_function_evidence = $actualFunctionEvidence
        evidence_basis = @($evidenceBasis)
        terminal_disposition = $sourceRow.terminal_disposition
        timing_metrics = if ($timingRow) { $timingRow.timing_metrics } else { $null }
        reason = $reason
        next_authority_boundary = $sourceRow.next_authority_boundary
        external_evidence_status = [string]$policy.external_evidence_policy.default_status
    })
}

$agentRows = [Collections.Generic.List[object]]::new()
function Add-AgentRow([string]$Id, [string]$Role, [string[]]$AgentOwners, [string]$Purpose, [string]$ParentConcept, [string[]]$Aliases) {
    $term = [string]$policy.agent_role_terms.$Role
    $display = if ($Id -eq 'global-experience-agent') { 'Global Experience Agent' } else { (ConvertTo-DisplayWords ($Id -replace '-agent$', '')) + ' ' + $term }
    $agentRows.Add([pscustomobject][ordered]@{
        agent_id = $Id
        machine_identifier = $Id
        role = $Role
        canonical_term = $term
        display_name = $display
        canonical_expression = "$display — $term"
        owners = @($AgentOwners)
        parent_concept = $ParentConcept
        compatibility_aliases = @($Aliases)
        purpose = $Purpose
        naming_disposition = 'canonical-display-name-attached-machine-identifier-retained'
        next_authority_boundary = if ($Role -eq 'root') { 'codex-self-evolution' } elseif ($Role -eq 'concept') { 'Global Experience Agent owner routing' } else { @($AgentOwners | Select-Object -First 1)[0] }
    })
}

Add-AgentRow -Id $registry.root_agent.id -Role 'root' -AgentOwners @($registry.root_agent.owner) -Purpose $registry.root_agent.purpose -ParentConcept $null -Aliases @('local-experience-system')
foreach ($ownerEntry in @($owners.owners)) {
    Add-AgentRow -Id $ownerEntry.owner -Role 'specialist' -AgentOwners @($ownerEntry.owner) -Purpose $ownerEntry.responsibility -ParentConcept $null -Aliases @()
}
foreach ($concept in @($registry.concept_agents)) {
    Add-AgentRow -Id $concept.id -Role 'concept' -AgentOwners @($concept.owners) -Purpose $concept.purpose -ParentConcept $null -Aliases @()
}
foreach ($child in @($registry.child_agent_profiles)) {
    Add-AgentRow -Id $child.id -Role 'child' -AgentOwners @($child.owners) -Purpose $child.authority_boundary -ParentConcept $child.parent_concept -Aliases @($child.legacy_ids)
}

$conceptIds = @($registry.concept_agents.id)
$orphanChildren = @($registry.child_agent_profiles | Where-Object { $_.parent_concept -notin $conceptIds } | ForEach-Object id)
$functionalRows = @($unitRows | Where-Object unit_type -eq 'functional')
$informationRows = @($unitRows | Where-Object unit_type -ne 'functional')
$missingFields = @($unitRows | Where-Object {
    [string]::IsNullOrWhiteSpace($_.canonical_term) -or
    [string]::IsNullOrWhiteSpace($_.canonical_expression) -or
    [string]::IsNullOrWhiteSpace($_.terminology_normalization_disposition) -or
    [string]::IsNullOrWhiteSpace($_.reason) -or
    [string]::IsNullOrWhiteSpace($_.next_authority_boundary)
})
$missingTiming = @($functionalRows | Where-Object { $null -eq $_.timing_metrics })
$missingSources = @($unitRows | Where-Object { -not $_.source_exists })

$summary = [pscustomobject][ordered]@{
    total_unit_count = $unitRows.Count
    information_unit_count = $informationRows.Count
    functional_unit_count = $functionalRows.Count
    agent_role_count = $agentRows.Count
    root_agent_count = @($agentRows | Where-Object role -eq 'root').Count
    specialist_agent_count = @($agentRows | Where-Object role -eq 'specialist').Count
    concept_agent_count = @($agentRows | Where-Object role -eq 'concept').Count
    child_agent_count = @($agentRows | Where-Object role -eq 'child').Count
    compatibility_identifier_count = @($unitRows | Where-Object compatibility_alias).Count
    upstream_preserved_count = @($unitRows | Where-Object terminology_normalization_disposition -eq 'upstream-preserved-local-owner-normalized').Count
    missing_required_field_count = $missingFields.Count
    missing_source_path_count = $missingSources.Count
    missing_functional_timing_count = $missingTiming.Count
    orphan_child_agent_count = $orphanChildren.Count
    orphan_child_agents = @($orphanChildren)
    external_evidence_required_count = @($unitRows | Where-Object external_evidence_status -eq 'required').Count
    all_current_units_normalized = ($unitRows.Count -eq @($terminal.rows).Count -and $missingFields.Count -eq 0 -and $missingSources.Count -eq 0 -and $missingTiming.Count -eq 0)
    all_agent_relations_resolved = ($orphanChildren.Count -eq 0)
}

$report = [pscustomobject][ordered]@{
    schema_version = 1
    result = if ($summary.all_current_units_normalized -and $summary.all_agent_relations_resolved) { 'normalized' } else { 'review-required' }
    snapshot = $topology.snapshot
    risk_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath (Resolve-ProjectFile $RiskReport)).Hash.ToLowerInvariant()
    timing_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath (Resolve-ProjectFile $TimingLedger)).Hash.ToLowerInvariant()
    terminal_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath (Resolve-ProjectFile $TerminalReport)).Hash.ToLowerInvariant()
    canonical_source = $policy.canonical_source
    policy = $PolicyPath
    sources = [ordered]@{ terminal_review=$TerminalReport; deep_evidence=$DeepEvidenceReport; topology=$TopologyReport; timing_ledger=$TimingLedger; agent_registry='config/global-experience-agent-registry.json'; owner_network='config/agent-owner-connections.json' }
    summary = $summary
    strict_distinctions = @($policy.strict_distinctions)
    agent_rows = @($agentRows)
    rows = @($unitRows)
    generated_at = [DateTime]::UtcNow.ToString('o')
}

if ($Apply) {
    $out = Join-Path $root ($OutputPath -replace '/', '\')
    $parent = Split-Path -Parent $out
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    [IO.File]::WriteAllText($out, (($report | ConvertTo-Json -Depth 20) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $md = [IO.Path]::ChangeExtension($out, '.md')
    $lines = @(
        '# Agent 与单元术语规范化报告', '',
        "- 结果：$($report.result)",
        "- 信息元：$($summary.information_unit_count)",
        "- 功能元：$($summary.functional_unit_count)",
        "- Agent 角色：$($summary.agent_role_count)",
        "- 兼容标识保留：$($summary.compatibility_identifier_count)",
        "- 上游原名保留：$($summary.upstream_preserved_count)",
        "- 孤立子 Agent：$($summary.orphan_child_agent_count)",
        "- 缺失综合时间指标：$($summary.missing_functional_timing_count)", '',
        '## 处置原则', '',
        '- 机器标识、规范术语、显示名称和兼容别名分层管理。',
        '- 真实功能证据优先于路径和文件名。',
        '- 上游材料保留原名，通过本地 owner 包装器规范化。',
        '- 活跃调用名只有在迁移记录、兼容入口和验证齐全时才物理改名。', '',
        '## Agent 规范名', ''
    )
    $lines += @($agentRows | ForEach-Object { "- `$($_.agent_id)` → $($_.canonical_expression)" })
    [IO.File]::WriteAllText($md, (($lines -join [Environment]::NewLine) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}

if ($SummaryOnly) {
    [pscustomobject][ordered]@{ result=$report.result; summary=$summary; output=if($Apply){$OutputPath}else{$null} } | ConvertTo-Json -Depth 8
} else {
    $report | ConvertTo-Json -Depth 20
}
