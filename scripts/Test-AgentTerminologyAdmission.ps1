[CmdletBinding()]
param([string]$RepositoryRoot = (Get-Location).Path)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-terminology-normalization-policy.json'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw 'Terminology normalization policy is missing.' }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$gate = $policy.admission_gate
if (-not $gate -or $gate.status -ne 'mandatory' -or $gate.decision_on_missing -ne 'reject-admission') { throw 'Terminology admission is not a mandatory reject-on-missing gate.' }

foreach ($requiredClass in @('learning-result','installation-integration','experience-capture','skill-generation','script-generation','agent-registration','information-unit','functional-unit','workflow-or-knowledge','configuration-or-policy','presentation','mixed','bootstrap')) {
    if ($requiredClass -notin @($gate.ingress_classes)) { throw "Terminology admission lacks ingress class: $requiredClass" }
}
foreach ($requiredStage in @('pre-write-terminology-plan','post-write-actual-function-normalization','evidence-driven-terminology-refinement','pre-admission-validation')) {
    if ($requiredStage -notin @($gate.required_stages)) { throw "Terminology admission lacks required stage: $requiredStage" }
}
foreach ($requiredField in @('machine_identifier','canonical_term','canonical_expression','terminology_normalization_disposition','actual_function_evidence','reason','next_authority_boundary')) {
    if ($requiredField -notin @($gate.required_fields)) { throw "Terminology admission lacks required field: $requiredField" }
}

$marker = [string]$gate.marker
$missingConsumers = @()
foreach ($relative in @($gate.consumer_contracts)) {
    $full = Join-Path $root ([string]$relative -replace '/', '\')
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { $missingConsumers += [string]$relative; continue }
    $text = Get-Content -LiteralPath $full -Raw -Encoding UTF8
    if ($text -notmatch [regex]::Escape($marker)) { $missingConsumers += [string]$relative }
}
if ($missingConsumers.Count -gt 0) { throw "Terminology admission consumer contract missing: $($missingConsumers -join ', ')" }

$controller = Join-Path $root ([string]$gate.controller -replace '/', '\')
if (-not (Test-Path -LiteralPath $controller -PathType Leaf)) { throw 'Terminology admission controller is missing.' }
$controllerText = Get-Content -LiteralPath $controller -Raw -Encoding UTF8
if ($controllerText -notmatch 'sha256-line-ending-normalized-text-raw-binary-bom-preserved' -or
    $controllerText -notmatch 'Get-FileHashLower \$full') { throw 'The admission content-hash contract is missing.' }
. (Join-Path (Split-Path $controller -Parent) 'TerminologyContentHash.ps1')
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $cases = @(
        @{input=[byte[]]@();expected=[byte[]]@()},
        @{input=[byte[]](239,187,191,228,184,173,13,10,13,0,255,13);expected=[byte[]](239,187,191,228,184,173,10,10,0,255,10)},
        @{input=[byte[]](13,13,10,10,13);expected=[byte[]](10,10,10,10)},
        @{input=[byte[]](0..255);expected=[byte[]](0..12 + @(10) + 14..255)}
    )
    foreach ($case in $cases) {
        $expectedHash = [BitConverter]::ToString($sha.ComputeHash($case.expected)).Replace('-', '').ToLowerInvariant()
        if ((Get-TermTextDigest $case.input) -cne $expectedHash) { throw 'Text normalization changed source bytes beyond CRLF/CR.' }
    }
} finally { $sha.Dispose() }
. (Join-Path (Split-Path $controller -Parent) 'TerminologyAdmissionReview.ps1')
# Two logical identities sharing one file must remain independently reviewable.
$oldEntries = @(
    @{unit_identity='functional::shared.md';path='shared.md';content_sha256='h1';next_authority_boundary='one'},
    @{unit_identity='registered-information::shared.md';path='shared.md';content_sha256='h1';next_authority_boundary='one'}
)
$newEntries = @(
    @{unit_identity='functional::shared.md';path='shared.md';content_sha256='h1';next_authority_boundary='two'},
    @{unit_identity='governed-surface::new.md';path='new.md';content_sha256='h2';next_authority_boundary='one'}
)
$diff = @(Get-AdmissionChangeSet (Get-AdmissionRowsByIdentity $oldEntries) (Get-AdmissionRowsByIdentity $newEntries))
if ((@($diff.action | Sort-Object) -join ',') -ne 'added,metadata,removed') { throw 'Review missed an identity or metadata change.' }
$plan = @{schema_version=1;source_operation='fixture';ingress_class='mixed';snapshot_id='s';baseline_sha256='b';entries_sha256='e';changes=$diff}
$approval = $plan | ConvertTo-Json -Depth 8 | ConvertFrom-Json
foreach ($row in $approval.changes) { $row.reviewed=$true; $row.evidence='fixture evidence' }
Assert-AdmissionReview $plan $approval
Assert-AdmissionSourceScope $diff @('shared.md','new.md') ''
function Test-Refusal([scriptblock]$Case, [string]$Reason) {
    $copy = $approval | ConvertTo-Json -Depth 8 | ConvertFrom-Json
    try { & $Case $copy }
    catch {
        if ($_.Exception.Message -like "*$Reason*") { return }
        throw
    }
    throw "Unexpected terminology acceptance: $Reason"
}
Test-Refusal { param($m) $m.changes=$m.changes[0..1]; Assert-AdmissionReview $plan $m } 'Incomplete'
Test-Refusal { param($m) $m.changes[1]=$m.changes[0]; Assert-AdmissionReview $plan $m } 'duplicate'
Test-Refusal { param($m) $m.changes[0].reviewed='true'; Assert-AdmissionReview $plan $m } 'Missing admission'
Test-Refusal { param($m) $m.changes[0].evidence=' '; Assert-AdmissionReview $plan $m } 'Missing admission'
foreach ($name in 'snapshot_id','baseline_sha256','entries_sha256','source_operation','ingress_class') {
    Test-Refusal { param($m) $m.$name='stale'; Assert-AdmissionReview $plan $m } 'mismatched admission'
}
foreach ($name in 'action','prior_owner','current_owner','prior_sha256','current_sha256') {
    Test-Refusal { param($m) $m.changes[0].$name='stale'; Assert-AdmissionReview $plan $m } 'mismatch in'
}
Test-Refusal { Assert-AdmissionSourceScope $diff @('new.md') '' } 'outside admission scope'
Test-Refusal { Assert-AdmissionSourceScope $diff @('*.md') '' } 'exact project-relative'
$ownerOnly = @($diff | Where-Object action -eq 'metadata')
Test-Refusal { Assert-AdmissionSourceScope $ownerOnly @('new.md') '' } 'outside admission scope'
Assert-AdmissionSourceScope $ownerOnly @('shared.md') ''
Test-Refusal { $null=Get-AdmissionRowsByIdentity ($oldEntries + $oldEntries) } 'duplicate admission identity'

$result = & $controller -ProjectRoot $root -IngressClass mixed -SourceOperation 'terminology-admission-validator' -SkipReviewRefresh -SummaryOnly | ConvertFrom-Json
if ($result.review_status -ne 'current' -or $result.result -ne 'admission-current' -or $result.status -ne 'passed' -or -not $result.all_current_artifacts_terminology_admitted) {
    throw "Terminology admission baseline is stale or incomplete: $($result | ConvertTo-Json -Compress -Depth 8)"
}
if ($result.drift_count -ne 0 -or $result.missing_required_field_count -ne 0 -or $result.missing_consumer_contract_count -ne 0) {
    throw 'Terminology admission validation found drift or incomplete fields.'
}
if ($result.terminology_refinement -ne 'terminology-refinement-current' -or [string]::IsNullOrWhiteSpace([string]$result.terminology_refinement_registry)) {
    throw 'Terminology admission did not verify the current evidence-driven refinement registry.'
}
if ($result.normalized_unit_count -lt 1 -or $result.normalized_unit_count -ne $result.expected_normalized_unit_count -or $result.normalization_link_gap_count -ne 0 -or $result.governed_artifact_link_gap_count -ne 0) {
    throw 'Terminology admission did not link every normalized information or functional unit to the governed baseline.'
}

[pscustomobject][ordered]@{
    status = 'passed'
    governed_artifacts = $result.governed_artifact_count
    normalized_units = $result.normalized_unit_count
    governed_surfaces = $result.governed_surface_count
    ingress_classes = @($gate.ingress_classes).Count
    required_stages = @($gate.required_stages).Count
    terminology_refinement = $result.terminology_refinement
    drift = $result.drift_count
} | ConvertTo-Json -Compress
