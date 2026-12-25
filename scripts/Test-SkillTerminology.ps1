[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$terminologyPath = Join-Path $root 'docs\SKILL-TERMINOLOGY.md'
$requirementSkillPath = Join-Path $root 'skills\codex-requirement-authoring\SKILL.md'
$contractPath = Join-Path $root 'skills\codex-requirement-authoring\references\normalized-requirement-contract.md'
$intentPolicyPath = Join-Path $root 'config\agent-intent-policy.json'
$intentRuntimePath = Join-Path $root 'agent\40-runtime\Invoke-GlobalExperienceAgentRuntime.ps1'
$intentKnowledgePath = Join-Path $root 'knowledge-vault\30-Knowledge\Agent Intent Recognition System.md'
$selfEvolutionPath = Join-Path $root 'skills\codex-self-evolution\references\executable-agent-harness.md'
$experienceCapturePath = Join-Path $root 'skills\codex-experience-capture\SKILL.md'

foreach ($path in @($terminologyPath, $requirementSkillPath, $contractPath, $intentPolicyPath, $intentRuntimePath, $intentKnowledgePath, $selfEvolutionPath, $experienceCapturePath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required file is missing: $path"
    }
}

$terminology = [IO.File]::ReadAllText($terminologyPath, [Text.UTF8Encoding]::new($false))
$skill = [IO.File]::ReadAllText($requirementSkillPath, [Text.UTF8Encoding]::new($false))
$contract = [IO.File]::ReadAllText($contractPath, [Text.UTF8Encoding]::new($false))
$intentPolicy = [IO.File]::ReadAllText($intentPolicyPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
$intentRuntime = [IO.File]::ReadAllText($intentRuntimePath, [Text.UTF8Encoding]::new($false))
$intentKnowledge = [IO.File]::ReadAllText($intentKnowledgePath, [Text.UTF8Encoding]::new($false))
$selfEvolution = [IO.File]::ReadAllText($selfEvolutionPath, [Text.UTF8Encoding]::new($false))
$experienceCapture = [IO.File]::ReadAllText($experienceCapturePath, [Text.UTF8Encoding]::new($false))

$requiredTerms = @(
    'Collaboration Terminology',
    'Three-party Collaboration',
    'Requirement Brief',
    'Completion Boundary',
    'Authority Gate',
    'Verification Evidence',
    'Project-local Vocabulary',
    'Git Milestone',
    'Agent Harness',
    'Agent Resource',
    'Agent Tool Gate',
    'Save Point',
    'Extension Surface',
    'Project Trust',
    'Model Provider',
    'Intent Clarification Grill-me',
    'Cache Hit',
    'Cache Miss',
    'Integrated Timing Metric',
    'Routing',
    'Execution',
    'Capability Plan',
    'Authority Gate',
    'External Terminology Evidence',
    'official provider/model documentation',
    'peer-reviewed paper or academic database',
    'professional dictionary or terminology database',
    'not-queried',
    'Terminology Admission Gate',
    'Terminology Plan',
    'Terminology Admission Baseline',
    'Provisional Addition',
    'Actual-function Normalization',
    'Terminology Refinement',
    'Term Version',
    'Terminology Refinement Record',
    'Terminology Evolution Trigger',
    'Pending Terminology Refinement',
    'Recommended Expression',
    'Error Feedback Recurrence Fingerprint',
    'Changed-path Encoding Preflight',
    'UTF-8 Process Boundary',
    'Review Scope Coverage'
)

$missingTerms = @($requiredTerms | Where-Object { $terminology -notmatch [regex]::Escape($_) })
if ($missingTerms.Count -gt 0) {
    throw "Terminology document is missing required terms: $($missingTerms -join ', ')"
}

if ($skill -notmatch [regex]::Escape('docs\SKILL-TERMINOLOGY.md')) {
    throw 'Requirement authoring skill does not reference the shared terminology document.'
}

if ($contract -notmatch [regex]::Escape('docs/SKILL-TERMINOLOGY.md')) {
    throw 'Normalized requirement contract does not reference the shared terminology document.'
}

if ($intentPolicy.terminology.source -ne 'docs/SKILL-TERMINOLOGY.md' -or -not $intentPolicy.grill_me.enabled -or $intentPolicy.grill_me.max_questions -gt 3 -or @($intentPolicy.terminology.external_evidence.allowed_source_types).Count -lt 4 -or $intentPolicy.final_response_guidance.required_in_every_ordinary_final_response -ne $false) {
    throw 'Intent policy does not consume the shared terminology source with a bounded grill-me contract.'
}
if ($intentRuntime -notmatch [regex]::Escape('docs\SKILL-TERMINOLOGY.md') -or $intentRuntime -notmatch 'terminology_mappings' -or $intentRuntime -notmatch 'terminology_external_evidence' -or $intentRuntime -notmatch 'grill_me' -or $intentRuntime -notmatch 'recommended_expression') {
    throw 'Intent runtime does not load and emit the shared terminology and grill-me contract.'
}
foreach ($consumer in @(@{ name='intent knowledge'; text=$intentKnowledge }, @{ name='self evolution'; text=$selfEvolution }, @{ name='experience capture'; text=$experienceCapture })) {
    if ($consumer.text -notmatch 'SKILL-TERMINOLOGY.md' -or $consumer.text -notmatch 'canonical') {
        throw "$($consumer.name) does not describe active shared terminology consumption."
    }
}

$requiredDistinctions = @('Model Provider vs Model', 'Information Unit vs Functional Unit', 'Routing vs Execution', 'Capability Plan vs Authority Gate', 'Cache Hit vs Cache Miss', 'Recommended Expression vs Intent Clarification Grill-me')
foreach ($distinction in $requiredDistinctions) {
    if ($terminology -notmatch [regex]::Escape($distinction)) { throw "Terminology document is missing strict distinction: $distinction" }
}

[pscustomobject]@{
    status = 'passed'
    terminology_path = $terminologyPath
    required_terms = $requiredTerms.Count
    intent_policy_source = $intentPolicy.terminology.source
    grill_me_max_questions = $intentPolicy.grill_me.max_questions
    external_terminology_source_types = @($intentPolicy.terminology.external_evidence.allowed_source_types).Count
    global_consumers_checked = 5
} | ConvertTo-Json -Compress
