[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$templatePath = Join-Path $root 'config\agent-owner-self-assessment-template.json'
$recordName = '.codex\project\collaboration-platform\owner-self-assessment-trial-20261028.json'
$recordPath = Join-Path $root $recordName
# An isolated checkout can read the original trial without shipping local records.
# Never mask a corrupt local record. Always check its evidence against this checkout.
if (-not (Test-Path -LiteralPath $recordPath) -and $env:CODEX_VALIDATION_RUNTIME_ROOT) {
    $recordPath = Join-Path (Resolve-Path -LiteralPath $env:CODEX_VALIDATION_RUNTIME_ROOT).Path $recordName
}
$ownersPath = Join-Path $root 'config\agent-owner-cards.json'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Read-Json([string]$Path) {
    Assert-True (Test-Path -LiteralPath $Path -PathType Leaf) ("Missing JSON file: {0}" -f $Path)
    return ([IO.File]::ReadAllText($Path, (New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json)
}

$template = Read-Json $templatePath
Assert-True ([int]$template.schema_version -eq 1) 'Unexpected self-assessment template schema version.'
Assert-True ([string]$template.model -eq 'agent-owner-self-assessment-template') 'Unexpected template model.'
$required = @($template.required_fields)
foreach ($field in @('candidate_id', 'owner_id', 'hypothesis', 'evidence', 'rollback_plan', 'decision', 'promotion', 'trial')) {
    Assert-True ($required -contains $field) ("The template must require field: {0}" -f $field)
}
$statusValues = @($template.validation.decision_status_enum)
foreach ($status in @('proposed', 'approved', 'rejected', 'rolled_back')) {
    Assert-True ($statusValues -contains $status) ("Missing decision status: {0}" -f $status)
}
Assert-True ([bool]$template.validation.evidence_sources_must_exist) 'Template must require existing evidence sources.'
Assert-True ([bool]$template.validation.promotion_requires_approved_decision) 'Template must gate promotion on an approved decision.'

$record = Read-Json $recordPath
Assert-True ([string]$record.model -eq 'agent-owner-self-assessment-record') 'Unexpected self-assessment record model.'
foreach ($field in @('candidate_id', 'owner_id', 'hypothesis', 'evidence', 'rollback_plan', 'decision', 'promotion', 'trial')) {
    Assert-True ($null -ne $record.$field) ("The trial record is missing field: {0}" -f $field)
}

$owners = Read-Json $ownersPath
$ownerIds = @($owners.cards | ForEach-Object { [string]$_.owner })
Assert-True ($ownerIds -contains [string]$record.owner_id) ("The record owner is not in config/agent-owner-cards.json: {0}" -f $record.owner_id)

$evidence = @($record.evidence)
Assert-True ($evidence.Count -ge 2) 'The record must carry at least two evidence entries.'
foreach ($entry in $evidence) {
    $source = [string]$entry.source
    Assert-True (-not [string]::IsNullOrWhiteSpace($source)) 'Every evidence entry must name a source.'
    Assert-True (Test-Path -LiteralPath (Join-Path $root $source) -PathType Leaf) ("Evidence source does not exist: {0}" -f $source)
    Assert-True ([bool]$entry.verified) ("Evidence entry is not verified: {0}" -f $source)
}

Assert-True (-not [string]::IsNullOrWhiteSpace([string]$record.rollback_plan.command)) 'The record must carry an executable rollback command.'
$verification = [string]$record.rollback_plan.verification
Assert-True ($verification -match 'Test-AgentCollaborationWorkspace\.ps1') 'The rollback verification must point at the workspace gate.'
$gateMatch = [regex]::Match($verification, 'F:\\codex\\scripts\\[A-Za-z0-9\-\.]+\.ps1')
if ($gateMatch.Success) {
    $gatePath = $gateMatch.Value -replace '\\\\', '\'
    Assert-True (Test-Path -LiteralPath $gatePath -PathType Leaf) ("Rollback verification script does not exist: {0}" -f $gatePath)
}

$decisionStatus = [string]$record.decision.status
Assert-True ($statusValues -contains $decisionStatus) ("Invalid decision status: {0}" -f $decisionStatus)
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$record.decision.basis)) 'The decision must carry a basis.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$record.promotion.target)) 'The promotion target must be named.'
Assert-True (@($record.promotion.preconditions).Count -ge 1) 'The promotion must declare at least one precondition.'

$start = [datetime]::MinValue
$end = [datetime]::MinValue
Assert-True ([datetime]::TryParse([string]$record.trial.window.start, [ref]$start)) 'The trial window start must be ISO-8601.'
Assert-True ([datetime]::TryParse([string]$record.trial.window.end, [ref]$end)) 'The trial window end must be ISO-8601.'
Assert-True ($end -gt $start) 'The trial window end must be after its start.'

Write-Output ('Agent owner self-assessment test passed (template v{0}, record {1}, {2} verified evidence entries).' -f $template.schema_version, $record.candidate_id, $evidence.Count)
exit 0
