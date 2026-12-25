[CmdletBinding()]
param([string]$ProjectRoot = (Get-Location).Path, [string]$AuthorizationPath = '', [switch]$Apply)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not $AuthorizationPath) { $AuthorizationPath = Join-Path $root '.codex\project\candidate-processing-authorization.json' }
function Write-Utf8($Path, $Text) { $parent = Split-Path -Parent $Path; if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }; [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
function Rel($Path) { ($Path.Substring($root.Length).TrimStart([char]'\', [char]'/') -replace '\\', '/') }
function Archive($Path, $ArchiveRoot) { $r = Rel $Path; $d = Join-Path $ArchiveRoot ($r -replace '/', [string][IO.Path]::DirectorySeparatorChar); New-Item -ItemType Directory -Force -Path (Split-Path -Parent $d) | Out-Null; Copy-Item -LiteralPath $Path -Destination $d -Force; $r }
function Get-AuthorizationMode($Authorization) {
  if ($Authorization.PSObject.Properties.Name -contains 'processing_mode' -and $Authorization.processing_mode) { return [string]$Authorization.processing_mode }
  if ($Authorization.PSObject.Properties.Name -contains 'mode' -and $Authorization.mode) { return [string]$Authorization.mode }
  return 'guarded'
}
function Confirm-FormalPromotionAuthorization($Authorization, $candidateReport) {
  if (-not ($Authorization.PSObject.Properties.Name -contains 'verification_records')) {
    throw 'Formal promotion requires verification_records in the authorization.'
  }
  $records = @($Authorization.verification_records)
  if ([int]$candidateReport.candidate_count -le 0) { throw 'Formal promotion requires at least one current candidate.' }
  if ($records.Count -ne [int]$candidateReport.candidate_count) {
    throw "Formal promotion verification count does not match current candidates: expected $($candidateReport.candidate_count), got $($records.Count)."
  }
  $verifiedEvidence = New-Object System.Collections.Generic.List[string]
  foreach ($candidate in @($candidateReport.candidates)) {
    if ($candidate.category -eq 'workflow-learning' -and $candidate.workflow_evidence.experience_status -ne 'candidate-for-verified-experience') {
      $reasons = ($candidate.workflow_evidence.gaps | ForEach-Object { "$($_.path): $($_.reason)" }) -join ', '
      throw "Formal promotion workflow evidence is pending: $reasons"
    }
    $matching = @($records | Where-Object {
      $_.source -is [string] -and $_.summary -is [string] -and
      [string]::Equals($_.source, $candidate.source, [StringComparison]::Ordinal) -and
      [string]::Equals($_.summary, $candidate.summary, [StringComparison]::Ordinal)
    })
    if ($matching.Count -ne 1) { throw "Formal promotion requires one exact verification record for candidate: $($candidate.summary)" }
    $record = $matching[0]
    if ($record.status -cne 'verified' -or $record.verification -isnot [string] -or [string]::IsNullOrWhiteSpace($record.verification)) {
      throw "Formal promotion verification record is not verified: $($candidate.summary)"
    }
    $evidencePaths = @($record.evidence_paths)
    if ($evidencePaths.Count -eq 0) { throw "Formal promotion requires evidence paths for candidate: $($candidate.summary)" }
    $authorizedEvidence = @(
      foreach ($path in $evidencePaths) {
        if ($path -isnot [string]) { throw 'A verification requires a project-relative file.' }
        $file = Resolve-WorkflowEvidenceFile $root $path
        if (-not $file) { throw "Unsafe or missing authorized evidence: $path" }
        if (-not $verifiedEvidence.Contains($file.path)) { $verifiedEvidence.Add($file.path) }
        $file.path
      }
    )
    if ($candidate.category -eq 'workflow-learning') {
      $reviewed = @($candidate.workflow_evidence.verified_sources.path)
      if (@($authorizedEvidence | Sort-Object -Unique).Count -ne $authorizedEvidence.Count -or
          @(Compare-Object -ReferenceObject $reviewed -DifferenceObject $authorizedEvidence).Count) {
        throw 'Formal promotion authorization must match the reviewed workflow evidence paths without repetitions.'
      }
    }
  }
  return [pscustomobject][ordered]@{
    candidate_count = [int]$candidateReport.candidate_count
    records = $records
    workflow_evidence = ($candidateReport.candidates | Where-Object category -eq 'workflow-learning').workflow_evidence
    evidence_paths = @($verifiedEvidence)
  }
}
function New-StructuralOptimizationRecord($WorkflowPath, $ArchiveRoot, $Authorization) {
  if (-not (Test-Path -LiteralPath $WorkflowPath)) { return $null }
  $workflow = Get-Content -LiteralPath $WorkflowPath -Raw -Encoding UTF8 | ConvertFrom-Json
  . (Join-Path $PSScriptRoot 'Get-WorkflowCandidateEvidence.ps1')
  $assessment = Get-WorkflowCandidateEvidence $root $workflow
  $relative = Archive $WorkflowPath $ArchiveRoot
  $recordRoot = Join-Path $root '.codex\project\structural-optimization-records'
  $recordName = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-' + $Authorization.authorization_id + '.json'
  $recordPath = Join-Path $recordRoot $recordName
  $record = [ordered]@{
    schema_version = 1
    authorization_id = $Authorization.authorization_id
    authorization_source = $Authorization.authorization_source
    processing_mode = 'structural-optimization'
    processed_at = [DateTime]::UtcNow.ToString('o')
    source = $relative
    workflow_path = $workflow.workflow_path
    workflow_sha256 = $workflow.workflow_sha256
    related_owners = @($workflow.related_owners)
    evidence_paths = @($workflow.evidence_paths)
    knowledge_status = $assessment.knowledge_status
    experience_status = $assessment.experience_status
    workflow_evidence = $assessment
    architecture_action = $workflow.architecture_action
    structural_disposition = 'accepted-as-architecture-iteration-input'
    required_handoff = @(
      'codex-experience-capture',
      'codex-knowledge-system',
      'codex-architecture-iteration'
    )
    validation = @(
      'authorized-candidate-processing-test',
      'knowledge-build',
      'global-validation'
    )
    rollback_boundary = 'recorded source archive plus local repository diff'
  }
  Write-Utf8 $recordPath (($record | ConvertTo-Json -Depth 8) + [Environment]::NewLine)
  return @{ source=$relative; action='recorded-structural-optimization-input'; output=(Rel $recordPath) }
}
function Confirm-ReportInput($Source) {
  $relative = Rel $Source.path
  $file = Resolve-WorkflowEvidenceFile $root $relative
  if (-not $file -or -not [string]::Equals([IO.File]::ReadAllText($file.full), $Source.text, [StringComparison]::Ordinal)) {
    throw "Missing or changed report input: $relative"
  }
}

function Set-CandidateText($Source, $Heading, $Note) {
  # Preserve body examples, other sections and line endings.
  $parts = [regex]::Split($Source.text, '(\r\n|\n)')
  foreach ($line in $Source.lines) {
    $i = 2 * $line
    $newline = if ($i+1 -lt $parts.Length) { $parts[$i+1] } else { [Environment]::NewLine }
    if ($Source.category -eq 'linked-knowledge') {
      $promotion = if ($mode -eq 'formal-promotion') { 'verified' } else { 'guarded' }
      $parts[$i] = "status: promoted-$promotion" + $newline + "promotion_authority: $($auth.authorization_id)" + $newline + "promotion_status: $promotion"
    } else {
      $parts[$i] = "## $Heading" + $newline + $newline + $Note
    }
  }
  Confirm-ReportInput $Source
  $relative = Archive $Source.path $archiveRoot
  Confirm-ReportInput $Source
  Write-Utf8 $Source.path ($parts -join '')
  return $relative
}

function Promote-Sections($Path, $ArchiveRoot, $Heading, $Note) {
  $name = Rel $Path
  if ($sources.ContainsKey($name)) { Set-CandidateText $sources[$name] $Heading $Note }
}

$AuthorizationPath = [IO.Path]::GetFullPath($AuthorizationPath)
if (-not $AuthorizationPath.StartsWith($root.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Candidate authorization must be local to the project.'
}
$result = [ordered]@{ result='skipped-no-authorization'; processed=@(); archive=$null; authorization=(Rel $AuthorizationPath) }
if (-not (Test-Path -LiteralPath $AuthorizationPath)) { $result | ConvertTo-Json -Depth 6; return }
. (Join-Path $PSScriptRoot 'Get-WorkflowCandidateEvidence.ps1')
$authority = [pscustomobject]@{ path=$AuthorizationPath; text=[IO.File]::ReadAllText($AuthorizationPath) }
Confirm-ReportInput $authority
$auth = $authority.text | ConvertFrom-Json
if ($auth.status -ne 'authorized' -or $auth.scope -ne 'all-candidate-records') { $result.result='skipped-authorization-not-active'; $result | ConvertTo-Json -Depth 6; return }
if (-not $Apply) { $result.result='ready'; $result | ConvertTo-Json -Depth 6; return }
$mode = Get-AuthorizationMode $auth
$allowedModes = @('guarded', 'structural-optimization', 'formal-promotion')
if ($mode -notin $allowedModes) { throw "Unsupported candidate processing mode: $mode" }
if ($auth.authorization_id -isnot [string] -or $auth.authorization_id -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9_.-]{0,127}\z') {
  throw 'Expected a local authorization identifier.'
}
# Use the report snapshot for both permission checks and selection.
$sources = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
$candidateReport = & (Join-Path $PSScriptRoot 'New-GlobalIterationCandidateReport.ps1') -ProjectRoot $root -SourceIndex $sources
$formalProof = if ($mode -eq 'formal-promotion') { Confirm-FormalPromotionAuthorization $auth $candidateReport } else { $null }
foreach ($candidate in $candidateReport.candidates) {
  if (-not $sources.ContainsKey($candidate.source)) { throw 'Missing candidate source in the report snapshot.' }
}
foreach ($entry in $sources.Values) {
  Confirm-ReportInput $entry
  if ($entry.category -eq 'error-feedback') {
    $md = Join-Path (Split-Path -Parent $entry.path) 'report.md'
    if ((Test-Path -LiteralPath $md) -and -not (Resolve-WorkflowEvidenceFile $root (Rel $md))) { throw 'Unsafe report companion.' }
  }
}
foreach ($name in @('.codex\project\candidate-archive','.codex\project\structural-optimization-records','.codex\project\formal-promotion-records')) {
  $folder = Join-Path $root $name
  if ((Test-Path -LiteralPath $folder) -and ((Get-Item -LiteralPath $folder -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Candidate output must stay inside the project.'
  }
}
Confirm-ReportInput $authority
$archiveRoot = Join-Path $root ('.codex\project\candidate-archive\' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-' + $auth.authorization_id); New-Item -ItemType Directory -Path $archiveRoot -ErrorAction Stop | Out-Null; $processed=@()
$sectionHeading = if ($mode -eq 'formal-promotion') { 'Promoted verified experience' } else { 'Promoted guarded experience' }
$sectionNote = if ($mode -eq 'formal-promotion') {
  '> Formally promoted under explicit user authorization after exact candidate-to-evidence matching. Original wording is preserved in the local archive. This is verified reusable experience; owner, safety, and external-action gates still apply.'
} else {
  '> Processed under explicit user authorization. Original wording is preserved in the local archive; this is guarded guidance, not independently verified.'
}
$sectionAction = if ($mode -eq 'formal-promotion') { 'promoted-verified-section' } else { 'promoted-guarded-section' }
$item = Promote-Sections (Join-Path $root '.codex\project\EXPERIENCE.md') $archiveRoot $sectionHeading $sectionNote; if ($item) { $processed += @{source=$item;action=$sectionAction} }
$ledgerHeading = [string]([char]0x5DF2) + [char]0x63A8 + [char]0x5E7F + [char]0x7684 + [char]0x53D7 + [char]0x9650 + [char]0x7ECF + [char]0x9A8C
$ledgerPromotionHeading = if ($mode -eq 'formal-promotion') { 'Formally promoted verified experience' } else { $ledgerHeading }
$item = Promote-Sections (Join-Path $root 'knowledge\experience-ledger.md') $archiveRoot $ledgerPromotionHeading $sectionNote; if ($item) { $processed += @{source=$item;action=$sectionAction} }
foreach ($entry in $sources.Values) {
  if ($entry.category -ne 'linked-knowledge') { continue }
  $relative = Set-CandidateText $entry
  $knowledgeAction = if ($mode -eq 'formal-promotion') { 'promoted-verified-linked-knowledge' } else { 'promoted-guarded-linked-knowledge' }
  $processed += @{source=$relative;action=$knowledgeAction}
}
$workflow=Join-Path $root '.codex\project\workflow-learning.json'; if ($sources.ContainsKey('.codex/project/workflow-learning.json')) { Confirm-ReportInput $sources['.codex/project/workflow-learning.json']; if ($mode -eq 'structural-optimization') { $processed += New-StructuralOptimizationRecord $workflow $archiveRoot $auth } else { $r=Archive $workflow $archiveRoot; $processed += @{source=$r;action='archived-and-cleared-derived-candidate-record'} }; Remove-Item -LiteralPath $workflow -Force }
$errors=Join-Path $root '.codex\errors'; if (Test-Path -LiteralPath $errors) { Get-ChildItem -LiteralPath $errors -Recurse -Filter 'report.json' -File | ForEach-Object { $key = Rel $_.FullName; if (-not $sources.ContainsKey($key)) { return }; Confirm-ReportInput $sources[$key]; $rawReport=Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8; if ($rawReport -notmatch '"status"\s*:\s*"candidate"') { return }; $report=$rawReport|ConvertFrom-Json; if ($report.status -ne 'candidate') { return }; $r=Archive $_.FullName $archiveRoot; $markdownPath=Join-Path $_.DirectoryName 'report.md'; if (Test-Path -LiteralPath $markdownPath) { Archive $markdownPath $archiveRoot | Out-Null; Remove-Item -LiteralPath $markdownPath -Force }; Remove-Item -LiteralPath $_.FullName -Force; $processed += @{source=$r;action='archived-and-cleared-candidate-error-record'} } }
$externalActions = if ($mode -eq 'structural-optimization') { 'local structure optimization authorized by this record; external irreversible actions still require their owning controller proof' } else { 'not authorized by candidate processing' }
if ($mode -eq 'formal-promotion') {
  $promotionRoot = Join-Path $root '.codex\project\formal-promotion-records'
  $promotionPath = Join-Path $promotionRoot ([DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ') + '-' + $auth.authorization_id + '.json')
  $promotionRecord = [ordered]@{schema_version=1;authorization_id=$auth.authorization_id;authorization_source=$auth.authorization_source;processing_mode=$mode;promoted_at=[DateTime]::UtcNow.ToString('o');candidate_count=$formalProof.candidate_count;verification_records=$formalProof.records;workflow_evidence=$formalProof.workflow_evidence;evidence_paths=$formalProof.evidence_paths;archive=(Rel $archiveRoot);source_actions=@($processed);external_actions=$externalActions}
  Write-Utf8 $promotionPath (($promotionRecord | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
  $processed += @{source='.codex/project/candidate-processing-authorization.json';action='recorded-formal-promotion-proof';output=(Rel $promotionPath)}
}
$decision=[ordered]@{schema_version=2;authorization_id=$auth.authorization_id;authorization_source=$auth.authorization_source;processed_at=[DateTime]::UtcNow.ToString('o');scope=$auth.scope;processing_mode=$mode;external_actions=$externalActions;formal_verification=$formalProof;actions=$processed}; Write-Utf8 (Join-Path $archiveRoot 'decision.json') (($decision|ConvertTo-Json -Depth 12)+[Environment]::NewLine)
Confirm-ReportInput $authority
$auth.status='consumed'; $auth|Add-Member processed_at $decision.processed_at -Force; $auth|Add-Member archive (Rel $archiveRoot) -Force; Write-Utf8 $AuthorizationPath (($auth|ConvertTo-Json -Depth 6)+[Environment]::NewLine)
$result.result='processed';$result.processed=$processed;$result.archive=Rel $archiveRoot;$result.processed_at=$decision.processed_at;$result|ConvertTo-Json -Depth 8
