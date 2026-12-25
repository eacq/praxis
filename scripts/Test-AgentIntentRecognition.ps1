[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$ResponseGuidanceOnly
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$policyPath = Join-Path $root 'config\agent-intent-policy.json'
$controller = Join-Path $root 'agent\40-runtime\Invoke-GlobalExperienceAgent.ps1'
if (-not (Test-Path -LiteralPath $policyPath -PathType Leaf)) { throw 'Agent intent policy is missing.' }
if (-not (Test-Path -LiteralPath $controller -PathType Leaf)) { throw 'Global Experience Agent controller is missing.' }

$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$capabilityPolicy = Get-Content -LiteralPath (Join-Path $root 'config\agent-autonomous-capability-decision-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.model -ne 'global-experience-agent-intent-policy' -or $policy.status -ne 'active') {
    throw 'Agent intent policy header is invalid.'
}
foreach ($layer in @('L0', 'L1', 'L2', 'L3')) {
    if ($layer -notin @($policy.layers.id)) { throw "Agent intent policy is missing layer: $layer" }
}
foreach ($operation in @('CandidateReport', 'CompleteIteration', 'SearchMemory', 'StoreMemory', 'DescribeInterfaces', 'RequestStructureChange')) {
    if ($operation -notin @($policy.routes.operation)) { throw "Agent intent policy is missing operation route: $operation" }
}
if ($policy.safety.llm_adapter_status -ne 'not-implemented') {
    throw 'Local Agent intent recognition must not require an LLM adapter by default.'
}
if ($policy.terminology.source -ne 'docs/SKILL-TERMINOLOGY.md' -or -not $policy.grill_me.enabled -or $policy.grill_me.max_questions -gt 3) {
    throw 'Intent recognition does not expose the shared terminology source and bounded grill-me contract.'
}
$testRoot = Join-Path $root ('.runtime\tmp\agent-intent-' + [guid]::NewGuid().ToString('N'))
$stateRoot = Join-Path $testRoot 'state'
try {
    New-Item -ItemType Directory -Force -Path $testRoot | Out-Null

    $guidanceCases = @(
        @{ id = 'ordinary-qa'; text = 'What is 23 times 19?'; requested = $false }
        @{ id = 'read-only-diagnosis'; text = '只读诊断这个 Git 仓库，找出当前测试失败的原因。'; requested = $false }
        @{ id = 'term-mentioned'; text = '把「推荐表达」从固定尾注改为按需输出。'; requested = $false }
        @{ id = 'prompt-zh'; text = '请写一条可复用提示词，用于只读诊断 Git 仓库。'; requested = $true }
        @{ id = 'words-zh'; text = '请给出一条规范表述，用于报告检验结果。'; requested = $true }
        @{ id = 'handoff-en'; text = 'Draft handoff language for the next shift.'; requested = $true }
        @{ id = 'terminology-request'; text = '如何用正确的术语输入'; requested = $true; canonical = 'Recommended Expression' }
        @{ id = 'raw-json'; text = '请写一条可复用提示词。只返回纯 JSON。'; requested = $false }
        @{ id = 'fixed-template'; text = '请起草一段交接措辞。严格按以下固定模板输出。'; requested = $false }
        @{ id = 'verbatim'; text = 'Please give me a reusable prompt. Return exactly "READY".'; requested = $false }
    )
    $guidanceResults = foreach ($case in $guidanceCases) {
        $testOutput = Join-Path $testRoot ($case.id + '.json')
        $classification = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId $case.id -StateRoot $stateRoot -OutputPath $testOutput -Query $case.text -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
        $decision = $classification.tool_result.decision
        $expression = $decision.recommended_expression
        if ($classification.status -ne 'passed' -or [bool]$expression -ne $case.requested) {
            throw "Response guidance scenario failed: $($case.id)"
        }
        if ($case.requested -and ($expression.status -ne 'requested' -or
            $expression.surface_form -cne $case.text -or $expression.placement -ne 'requested deliverable')) {
            throw "Requested wording metadata differs for $($case.id)."
        }
        if ($case.canonical -and $case.canonical -notin @($expression.canonical_terms)) {
            throw "Requested wording lost its canonical term for $($case.id)."
        }
        if (-not $classification.tool_result.evidence_only -or $classification.tool_result.side_effect_executed) {
            throw "Classification executed an operation for $($case.id)."
        }
        [ordered]@{ scenario = $case.id; wording_requested = [bool]$expression }
    }
    if ($ResponseGuidanceOnly) {
        [pscustomobject]@{ status = 'passed'; response_guidance_cases = @($guidanceResults) } | ConvertTo-Json -Depth 5
        return
    }

    $l0 = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-l0' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'l0.json') -Query '/verify' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($l0.status -ne 'passed' -or $l0.tool_result.decision.layer -ne 'L0' -or $l0.tool_result.decision.operation -ne 'VerifyAgent' -or $l0.tool_result.side_effect_executed) {
        throw 'L0 intent classification did not resolve /verify as evidence-only VerifyAgent.'
    }

    $l0Review = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-l0-review' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'l0-review.json') -Query '/review' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($l0Review.status -ne 'passed' -or $l0Review.tool_result.decision.layer -ne 'L0' -or $l0Review.tool_result.decision.operation -ne 'ReviewAgent' -or $l0Review.tool_result.side_effect_executed) {
        throw 'L0 intent classification did not resolve /review as evidence-only ReviewAgent.'
    }

    $l1 = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-l1' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'l1.json') -Goal 'please generate the current candidate report' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($l1.status -ne 'passed' -or $l1.tool_result.decision.layer -ne 'L1' -or $l1.tool_result.decision.operation -ne 'CandidateReport' -or $l1.tool_result.decision.llm_called) {
        throw 'L1 intent classification did not resolve the candidate-report route without an LLM call.'
    }
    if ($l1.tool_result.decision.terminology_source -ne 'docs/SKILL-TERMINOLOGY.md' -or $l1.tool_result.decision.grill_me.status -ne 'not-needed') {
        throw 'Clear intent classification did not consume terminology or suppress unnecessary grill-me questions.'
    }
    if ($l1.tool_result.decision.terminology_external_evidence.status -ne 'not-queried' -or @($l1.tool_result.decision.terminology_external_evidence.allowed_source_types).Count -lt 4) {
        throw 'Intent classification did not expose the safe external terminology evidence boundary.'
    }

    $reviewIterationGoal = [string]$capabilityPolicy.verification.regression_prompts.review_and_iteration_zh
    $reviewIteration = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-review-iteration-zh' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'review-iteration-zh.json') -Goal $reviewIterationGoal -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    $reviewIterationDecision = $reviewIteration.tool_result.decision
    if ($reviewIteration.status -ne 'passed' -or $reviewIterationDecision.layer -ne 'L1' -or $reviewIterationDecision.operation -ne 'CompleteIteration' -or $reviewIterationDecision.grill_me.status -ne 'not-needed') {
        throw 'Chinese review-and-iteration request did not route to CompleteIteration without redundant Grill-me questions.'
    }
    foreach ($expected in @('evidence-review-mode','verified-memory-writeback')) {
        if ($expected -notin @($reviewIterationDecision.capability_plan.selected_ids)) { throw "Chinese review-and-iteration intent did not include capability: $expected" }
    }

    $relationGoal = [string]$capabilityPolicy.verification.regression_prompts.agent_relation_evolution_zh
    $relation = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-agent-relation-zh' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'agent-relation-zh.json') -Goal $relationGoal -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    $relationDecision = $relation.tool_result.decision
    if ($relation.status -ne 'passed' -or $relationDecision.layer -ne 'L1' -or $relationDecision.operation -ne 'RequestStructureChange' -or $relationDecision.grill_me.status -ne 'not-needed') {
        throw 'Agent relation request did not route to RequestStructureChange without redundant Grill-me questions.'
    }
    if ('agent-relation-evolution' -notin @($relationDecision.capability_plan.selected_ids)) {
        throw 'Agent relation request did not select its architecture capability.'
    }

    $fallback = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-fallback' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'fallback.json') -Goal 'unregistered random request fixture' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($fallback.status -ne 'passed' -or $fallback.tool_result.decision.layer -ne 'L3' -or $fallback.tool_result.decision.operation -ne 'StartWork' -or -not $fallback.tool_result.decision.fallback_needed) {
        throw 'L3 fallback did not produce a bounded StartWork route.'
    }

    $feature = & $controller -RepositoryRoot $root -Mode Run -Operation ClassifyIntent -SessionId 'intent-feature-grill-me' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'feature-grill-me.json') -Goal 'please build a new feature that uses an LLM provider and model for automatic terminology optimization' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($feature.status -ne 'passed' -or $feature.tool_result.decision.layer -ne 'L3' -or $feature.tool_result.decision.grill_me.status -ne 'needed' -or $feature.tool_result.decision.grill_me.question_count -lt 1 -or $feature.tool_result.decision.grill_me.question_count -gt 3) {
        throw 'Implementation-like low-confidence intent did not emit a bounded grill-me contract.'
    }
    if (@($feature.tool_result.decision.terminology_ambiguities).Count -lt 1 -or 'Context-dependent Model Term' -notin @($feature.tool_result.decision.terminology_mappings.canonical_term)) {
        throw 'Provider/model/LLM ambiguity was not preserved in terminology evidence.'
    }
    if (-not $feature.tool_result.decision.grill_me.implementation_prompt -or $feature.tool_result.decision.grill_me.questions[0].answer_format -eq $null) {
        throw 'Grill-me output is missing its implementation prompt or answer format.'
    }

    $auto = & $controller -RepositoryRoot $root -Mode Run -Operation Auto -SessionId 'intent-auto' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'auto.json') -Goal 'please generate the current candidate report' -Interface human -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($auto.status -ne 'passed' -or $auto.operation -ne 'CandidateReport') {
        throw 'Auto operation did not use intent classification to select CandidateReport.'
    }
    $autoEvents = @(Get-Content -LiteralPath (Join-Path $stateRoot 'intent-auto\events.jsonl') -Encoding UTF8 | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json })
    if ('intent_classified' -notin @($autoEvents.type)) {
        throw 'Auto operation did not persist intent_classified evidence.'
    }

    $blocked = & $controller -RepositoryRoot $root -Mode Run -Operation Auto -SessionId 'intent-structure-denied' -StateRoot $stateRoot -OutputPath (Join-Path $testRoot 'blocked.json') -Goal 'change agent structure' -Interface llm -AuthorityScope functional -Apply | ConvertFrom-Json
    if ($blocked.status -ne 'blocked' -or $blocked.operation -ne 'RequestStructureChange' -or $blocked.durable_session_mutated) {
        throw 'Intent classification bypassed structural interface denial.'
    }

    $result = [ordered]@{
        status = 'passed'
        model = $policy.model
        source = $policy.source.repository
        layers = @($policy.layers).Count
        routes = @($policy.routes).Count
        l0_operation = $l0.tool_result.decision.operation
        l0_review_operation = $l0Review.tool_result.decision.operation
        l1_operation = $l1.tool_result.decision.operation
        relation_operation = $relationDecision.operation
        relation_capability = 'agent-relation-evolution'
        fallback_operation = $fallback.tool_result.decision.operation
        feature_grill_me = $feature.tool_result.decision.grill_me.status
        feature_question_count = $feature.tool_result.decision.grill_me.question_count
        terminology_source = $feature.tool_result.decision.terminology_source
        response_guidance_cases = @($guidanceResults)
        auto_operation = $auto.operation
        denied_structure_mutation = $true
    }
    [pscustomobject]$result | ConvertTo-Json -Depth 8
} finally {
    if (Test-Path -LiteralPath $testRoot) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    }
}
