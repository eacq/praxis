[CmdletBinding()]
param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path,
    [string]$EvidencePath = '',
    [string]$OutputPath = '',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($EvidencePath)) { $EvidencePath = Join-Path $ProjectRoot '.codex\project\functional-unit-deep-evidence-review.json' }
if ([string]::IsNullOrWhiteSpace($OutputPath)) { $OutputPath = Join-Path $ProjectRoot '.codex\project\risk-marked-functional-unit-resolution.json' }
if (-not (Test-Path -LiteralPath $EvidencePath -PathType Leaf)) { throw "Deep evidence report not found: $EvidencePath" }

$report = Get-Content -LiteralPath $EvidencePath -Raw -Encoding UTF8 | ConvertFrom-Json
$rows = @($report.rows | Where-Object { @($_.risk_flags).Count -gt 0 })
$resolvedRows = foreach ($row in $rows) {
    $flags = @($row.risk_flags)
    $validators = @($row.validator_paths)
    $hasLiveBoundary = $flags | Where-Object { $_ -in @('credential-or-auth', 'external-or-process', 'installation-or-destructive-intent') }
    $hasTargetedSafetyValidator = @($validators | Where-Object { [IO.Path]::GetFileName([string]$_) -eq 'Test-HighRiskSafetyBoundaries.ps1' }).Count -gt 0
    $status = if ($validators.Count -eq 0) { 'blocked-missing-validator' }
        elseif (@($hasLiveBoundary).Count -gt 0) { 'owner-gated-live-side-effect' }
        else { 'owner-gated-local-write' }
    [ordered]@{
        path = [string]$row.path
        content_hash = $row.content_hash
        owner = [string]$row.owner
        risk_flags = $flags
        validator_paths = $validators
        validator_scope = $row.validator_scope
        validator_execution = $row.validator_execution
        validation_basis = if ($hasTargetedSafetyValidator) { 'targeted-safe-validator' } elseif ($row.validator_scope -eq 'targeted-reference') { 'targeted-reference' } elseif ($validators.Count -gt 0) { 'owner-regression-validator' } else { 'missing-validator' }
        resolution_status = $status
        live_side_effect_attempted = $false
        promotion_eligible = $false
        next_authority_boundary = if ($validators.Count -gt 0) { [string]$row.owner } else { 'codex-architecture-iteration-owner' }
        reason = if ($status -eq 'blocked-missing-validator') { 'risk marker has no linked validator; retain hard block' } elseif ($status -eq 'owner-gated-live-side-effect') { 'Risk marker retained. Static links do not demonstrate a successful validator run. Live effects remain owner-gated.' } else { 'local filesystem write remains explicit and owner-gated; no external side effect is inferred' }
    }
}

$summary = [ordered]@{
    total_risk_marked_rows = @($resolvedRows).Count
    owner_gated_live_side_effect_count = @($resolvedRows | Where-Object { $_.resolution_status -eq 'owner-gated-live-side-effect' }).Count
    owner_gated_local_write_count = @($resolvedRows | Where-Object { $_.resolution_status -eq 'owner-gated-local-write' }).Count
    blocked_missing_validator_count = @($resolvedRows | Where-Object { $_.resolution_status -eq 'blocked-missing-validator' }).Count
    live_side_effect_attempted = $false
    rule = 'Risk markers are resolved by explicit disposition and authority, not by deleting the marker. Safe validation never authorizes live credential, network, install, delete, publish, or production behavior.'
}
$output = [ordered]@{
    schema_version = 1
    snapshot = $report.snapshot
    source_sha256 = (Get-FileHash -LiteralPath $EvidencePath -Algorithm SHA256).Hash.ToLowerInvariant()
    result = if ($summary.blocked_missing_validator_count -eq 0) { 'all-risk-rows-explicitly-owner-resolved' } else { 'risk-rows-remain-blocked' }
    source = (Resolve-Path -LiteralPath $EvidencePath).Path
    summary = $summary
    rows = @($resolvedRows)
    generated_at = [DateTime]::UtcNow.ToString('o')
}

if ($Apply) {
    $parent = Split-Path -Parent $OutputPath
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($OutputPath, (($output | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $output['output'] = '.codex/project/risk-marked-functional-unit-resolution.json'
}
$output | ConvertTo-Json -Depth 12
