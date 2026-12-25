[CmdletBinding()]
param([string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ReviewSnapshot.ps1')
$path = 'skills/codex-architecture-iteration/scripts/Invoke-UnitTopologyReview.ps1'
$hash = (Get-FileHash -LiteralPath (Join-Path $RepositoryRoot $path) -Algorithm SHA256).Hash
$rows = @('functional','registered-information' | ForEach-Object {
    @{path=$path;unit_type=$_;fit_status='aligned';content_hash=$hash}
})
$snapshot = Get-ReviewSnapshot $RepositoryRoot $rows
$topology = @{architecture_fit_review=@{rows=$rows};snapshot=$snapshot}
Assert-CurrentTopology $RepositoryRoot $topology
function Assert-Stale($Topology) {
    $failed = $false
    try { Assert-CurrentTopology $RepositoryRoot $Topology }
    catch { if ($_.Exception.Message -notmatch 'Missing, changed|Refresh topology') { throw }; $failed = $true }
    if (-not $failed) { throw 'Stale topology was accepted.' }
}
Assert-Stale @{architecture_fit_review=@{rows=$rows}}
Assert-Stale @{architecture_fit_review=@{rows=@($rows[0])};snapshot=$snapshot}
$rows[0].content_hash = 'changed'
Assert-Stale $topology
$rows[0].content_hash = $hash
$rows[1].review_owner = 'changed'
Assert-Stale $topology
$rows[1].Remove('review_owner')
$rows[0].policy_validators = @('wrong-validator.ps1')
Assert-Stale $topology
$rows[0].Remove('policy_validators')
$rows[1].related_functional_units = @(@{path='wrong.ps1'})
Assert-Stale $topology
$rows[1].Remove('related_functional_units')
$proof = @{scope='local';case='one';validator='test_one.py';binding=('a'*64)}
$testIndex = @{}
$testIndex[$path] = $proof.Clone()
$testIndex[$path].owner = 'owner'
if (-not (Get-UnitCheckReference $rows[0] $testIndex 'owner') -or
    (Get-UnitCheckReference $rows[0] $testIndex 'another') -or
    (Get-UnitCheckReference $rows[0] $testIndex 'owner' -Historical)) { throw 'Owner or history mismatch accepted.' }
$rows[0].local_verification = $proof
Assert-Stale $topology
$copy = $rows[0].Clone()
$copy.local_verification = $proof.Clone()
if (-not (Test-ReviewRows @{rows=@($copy)} $rows -Full)) { throw 'Matching local evidence was lost.' }
foreach ($field in 'scope','case','validator','binding') {
    $copy.local_verification[$field] = 'changed'
    if (Test-ReviewRows @{rows=@($copy)} $rows -Full) { throw "Stale local evidence accepted: $field" }
    $copy.local_verification[$field] = $proof[$field]
}
$copy.Remove('local_verification')
if (Test-ReviewRows @{rows=@($copy)} $rows -Full) { throw 'A dropped review result was accepted.' }
$copy.actual_function_evidence = @{local_verification=$proof.Clone()}
if (-not (Test-ReviewRows @{rows=@($copy)} $rows -Full -Normalized)) { throw 'Normalized evidence was lost.' }
$copy.actual_function_evidence.local_verification.case = 'swapped'
if (Test-ReviewRows @{rows=@($copy)} $rows -Full -Normalized) { throw 'Swapped case was accepted.' }
$rows[0].Remove('local_verification')
Assert-CurrentTopology $RepositoryRoot $topology
if (-not (Test-ReviewRows @{rows=$rows} $rows -AllUnits) -or
    (Test-ReviewRows @{rows=@($rows[0],$rows[0])} $rows -AllUnits) -or
    (Test-ReviewRows @{rows=@(@{path=$path})} $rows -Full) -or
    (Test-ReviewRows @{rows=@()} $rows -Full)) { throw 'Duplicate or incomplete evidence passed.' }
$old = Get-ReviewSummary @{checked=$true;checked_count=597} @{result='analyzed'} $snapshot
if ($old.checked -or $old.checked_count -or $old.historical.checked_count -ne 597) { throw 'Historical totals leaked into the current summary.' }
$report = @{result='analyzed';snapshot=$snapshot}
if ((Get-ReviewSummary @{checked=$true} $report $snapshot $false).checked) { throw 'A broken dependency was accepted.' }
if ((Get-ReviewSummary @{checked=$true} $report $snapshot).status -ne 'current') { throw 'Matching evidence was lost.' }
if ((Get-ReviewSummary $null $null $snapshot).status -ne 'unavailable') { throw 'A missing report was accepted.' }
# Only emit success after the source, identity and risk checks have all passed.

$flagged = @{
    path='one.ps1'; content_hash=$hash; owner='owner'; risk_flags=@('external-or-process')
    validator_scope='owner-suite-only'; validator_paths=@('Test-Owner.ps1')
}
$decision = $flagged.Clone()
$decision += @{
    next_authority_boundary='owner'; resolution_status='owner-gated-live-side-effect'
    live_side_effect_attempted=$false; promotion_eligible=$false; validator_execution='not-run-by-review'
}
$evidence = @{rows=@($flagged)}
$risk = @{summary=@{total_risk_marked_rows=1;blocked_missing_validator_count=0;live_side_effect_attempted=$false};rows=@($decision)}
if (-not (Test-RiskCoverage $risk $evidence)) { throw 'Independent owner boundary was lost.' }
foreach ($bad in @(@{path='other.ps1'},@{resolution_status='owner-gated-local-write'},@{promotion_eligible=$true},
    @{live_side_effect_attempted='false'},@{validator_paths=@()},@{risk_flags=@()},@{next_authority_boundary='someone-else'})) {
    $invalid = $decision.Clone()
    foreach ($key in $bad.Keys) { $invalid[$key] = $bad[$key] }
    $risk.rows = @($invalid)
    if (Test-RiskCoverage $risk $evidence) { throw 'Mismatched risk evidence was accepted.' }
}
$risk.rows = @()
if (Test-RiskCoverage $risk $evidence) { throw 'Missing boundary was accepted.' }
return [pscustomobject]@{
    status = 'passed'
    snapshot = $snapshot.id
    identities = $rows.Count
    risk_omission_rejected = $true
}
