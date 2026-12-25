$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$localRuntimeConfig = Join-Path $root '.codex\project\validation-runtime.json'
$configuredPython = if (Test-Path -LiteralPath $localRuntimeConfig) {
    (Get-Content -LiteralPath $localRuntimeConfig -Raw -Encoding UTF8 | ConvertFrom-Json).python_path
} else { $null }
$pythonCandidates = @(
    $env:CODEX_PYTHON,
    $configuredPython,
    (Join-Path $root '.runtime\envs\codex-foundation\python.exe'),
    'python'
) | Where-Object { $_ } | Select-Object -Unique
$python = $null
foreach ($candidate in $pythonCandidates) {
    if ([IO.Path]::IsPathRooted($candidate) -and -not (Test-Path -LiteralPath $candidate)) { continue }
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $candidate -s -c "import yaml" 2>$null
    $candidateExitCode = $LASTEXITCODE
    $ErrorActionPreference = $previousErrorAction
    if ($candidateExitCode -eq 0) { $python = $candidate; break }
}
$validator = if ($env:CODEX_SKILL_VALIDATOR) { $env:CODEX_SKILL_VALIDATOR } else { Join-Path $HOME '.codex\skills\.system\skill-creator\scripts\quick_validate.py' }
$env:PYTHONUTF8 = '1'
if (-not $python) { throw 'No validation Python runtime can import PyYAML. Set CODEX_PYTHON or write a local-only .codex/project/validation-runtime.json python_path.' }

& $python -I -B -X utf8 (Join-Path $root 'skills\codex-skill-packaging\scripts\skill_discovery.py')
if ($LASTEXITCODE -ne 0) { throw 'Owner discovery policy drift.' }
& $python -I -B -X utf8 (Join-Path $root 'skills\codex-skill-packaging\scripts\test_skill_discovery.py')
if ($LASTEXITCODE -ne 0) { throw 'Skill lookup and packaging checks failed.' }
& (Join-Path $root 'skills\codex-skill-packaging\scripts\Test-ScopedImport.ps1') -Root $root
if (-not $?) { throw 'Scoped import checks failed.' }
$batchSkillValidator = Join-Path $PSScriptRoot 'validate_skills.py'
if (Test-Path -LiteralPath $batchSkillValidator) {
    & $python $batchSkillValidator (Join-Path $PSScriptRoot '..\skills')
    if ($LASTEXITCODE -ne 0) { throw 'Skill validation failed.' }
} else {
    $failed = @()
    Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '..\skills') -Directory | ForEach-Object {
        & $python $validator $_.FullName
        if ($LASTEXITCODE -ne 0) { $failed += $_.Name }
    }
    if ($failed.Count -gt 0) { throw "Skill validation failed: $($failed -join ', ')" }
}
# Exercise the default privacy boundary without replacing a developer's history catalog.
$historyRoot = & (Join-Path $root 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -Create
$probePath = Join-Path $historyRoot ('verify-history-' + [guid]::NewGuid().ToString('N') + '.json')
try {
    & $python (Join-Path $PSScriptRoot 'index_history.py') --output $probePath
    if ($LASTEXITCODE -ne 0) { throw 'History indexing failed.' }
    $catalog = Get-Content -LiteralPath $probePath -Encoding UTF8 -Raw | ConvertFrom-Json
    if ($catalog.schema_version -ne 2 -or $catalog.session_count -ne 0 -or
        $catalog.sessions -isnot [array] -or @($catalog.sessions).Count) {
        throw 'Default history indexing must return an empty catalog.'
    }
} finally {
    if (Test-Path -LiteralPath $probePath -PathType Leaf) { Remove-Item -LiteralPath $probePath -Force }
}
& $python (Join-Path $PSScriptRoot 'scan_repository.py')
if ($LASTEXITCODE -ne 0) { throw 'Repository placeholder or secret scan failed.' }
$registry = Get-Content -LiteralPath (Join-Path $root 'module-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$registered = @($registry.modules | ForEach-Object name | Sort-Object)
$skillNames = @(Get-ChildItem -LiteralPath (Join-Path $root 'skills') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') -PathType Leaf } | ForEach-Object Name | Sort-Object)
$delta = Compare-Object $registered $skillNames
if ($delta) { throw "Module registry differs from skill folders: $($delta | Out-String)" }
& (Join-Path $root 'scripts\Test-SkillNameMigrations.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Skill-name migration validation failed.' }
$runtimeManager = Join-Path $root 'skills\codex-runtime-environments\scripts\Manage-CodexEnvironment.ps1'
$parseErrors = $null
[System.Management.Automation.Language.Parser]::ParseFile($runtimeManager, [ref]$null, [ref]$parseErrors) | Out-Null
if ($parseErrors) { throw "Runtime environment manager has PowerShell syntax errors: $($parseErrors | Out-String)" }
& $runtimeManager status | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Runtime environment status check failed.' }
Get-Content -LiteralPath (Join-Path $root 'runtime-environments\tool-profiles.json') -Raw -Encoding UTF8 | ConvertFrom-Json | Out-Null
& $runtimeManager profiles | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Runtime environment profile check failed.' }
if ($configuredPython -and (Test-Path -LiteralPath $configuredPython) -and $configuredPython.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
    & $configuredPython -s -c "import yaml, docx, pptx, pypdf, PIL, lxml, xlsxwriter"
    if ($LASTEXITCODE -ne 0) { throw 'Configured project Python is not self-contained for validation and Office/media imports.' }
}
Get-ChildItem -LiteralPath (Join-Path $root 'skills') -Recurse -Filter '*.ps1' | ForEach-Object {
    $scriptParseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$scriptParseErrors) | Out-Null
    if ($scriptParseErrors) { throw "PowerShell script has syntax errors in $($_.FullName): $($scriptParseErrors | Out-String)" }
}
& $python -I -B -X utf8 (Join-Path $root 'skills\codex-knowledge-system\scripts\test_knowledge_sources.py')
if ($LASTEXITCODE -ne 0) { throw 'Knowledge source checks failed.' }
& $python -B (Join-Path $root 'skills\codex-knowledge-system\scripts\build_knowledge.py')
if ($LASTEXITCODE -ne 0) { throw 'Knowledge graph validation failed.' }
& $python -B (Join-Path $root 'skills\codex-knowledge-system\scripts\build_mindmaps.py')
if ($LASTEXITCODE -ne 0) { throw 'Mind-map generation failed.' }
$previousValidationErrorAction = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$imageWorkflowTestOutput = @(& $python -m unittest discover -s (Join-Path $root 'skills\codex-image-workflow\scripts') -p 'test_*.py' 2>&1)
$imageWorkflowTestExitCode = $LASTEXITCODE
$ErrorActionPreference = $previousValidationErrorAction
$imageWorkflowTestOutput | Out-Host
if ($imageWorkflowTestExitCode -ne 0) { throw 'Image workflow tests failed.' }
& (Join-Path $root 'skills\codex-image-workflow\scripts\Test-SolutionVisualizationPlan.ps1')
if (-not $?) { throw 'Solution visualization planner test failed.' }
& (Join-Path $root 'skills\codex-image-workflow\scripts\Test-ImageGenerationRouteContract.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Image generation route and visual self-check contract test failed.' }
& (Join-Path $root 'skills\codex-image-workflow\subskills\figure-optimization\scripts\Test-ScientificFigureWorkflow.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Scientific figure workflow test failed.' }
$previousValidationErrorAction = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
$conversationContinuityTestOutput = @(& $python -m unittest discover -s (Join-Path $root 'skills\codex-conversation-continuity\scripts') -p 'test_*.py' 2>&1)
$conversationContinuityTestExitCode = $LASTEXITCODE
$ErrorActionPreference = $previousValidationErrorAction
$conversationContinuityTestOutput | Out-Host
if ($conversationContinuityTestExitCode -ne 0) { throw 'Conversation continuity tests failed.' }
& (Join-Path $root 'skills\codex-file-organization\scripts\Test-FileOrganizationCleanup.ps1')
if (-not $?) { throw 'File-organization cleanup test failed.' }
& (Join-Path $root 'skills\codex-file-organization\scripts\Test-FileOrganizationNoMoveFastPath.ps1')
if (-not $?) { throw 'File-organization no-move fast-path test failed.' }
& (Join-Path $root 'skills\codex-file-organization\scripts\Test-FileOrganizationGlobalIterationScope.ps1')
if (-not $?) { throw 'File-organization global-iteration scope test failed.' }
& (Join-Path $root 'skills\codex-file-organization\scripts\Test-FileOrganizationBackupGitFastPath.ps1')
if (-not $?) { throw 'File-organization Git backup fast-path test failed.' }
& (Join-Path $root 'skills\codex-file-organization\scripts\Test-PreIterationRollback.ps1')
if (-not $?) { throw 'Pre-iteration rollback test failed.' }
& (Join-Path $root 'scripts\Test-ContinuousIterationDiagnosis.ps1')
if (-not $?) { throw 'Continuous iteration diagnosis test failed.' }
& (Join-Path $root 'scripts\Test-ReleaseReadmeAndVisuals.ps1')
if (-not $?) { throw 'Release README and visual refresh test failed.' }
& (Join-Path $root 'scripts\Test-ExperienceReleasePathSet.ps1')
if (-not $?) { throw 'Experience release path-set test failed.' }
& (Join-Path $root 'scripts\Test-RunRootPolicy.ps1')
if (-not $?) { throw 'Run-root policy test failed.' }
& (Join-Path $root 'scripts\Test-PortableIteration.ps1') -RepositoryRoot $root -PythonPath $python
if (-not $?) { throw 'Portable iteration checks failed.' }
& (Join-Path $root 'skills\codex-image-workflow\scripts\Test-ChatGPTImageRequest.ps1') -RepositoryRoot $root | Out-Null
if (-not $?) { throw 'Offline request validation failed.' }
# The active series must not borrow a pre-existing audit for a missing release.
$missingAudit = $false
try {
    & (Join-Path $root 'skills\codex-git-operations\scripts\Test-ReleaseReadmeOptimization.ps1') -RepositoryRoot $root -Version '0.0.0.0' | Out-Null
} catch {
    $layout = & (Join-Path $root 'skills\codex-git-operations\scripts\Get-ExperienceVersionSeries.ps1') -RepositoryRoot $root
    $missingAudit = $_.Exception.Message -eq "Release README optimization audit is missing: docs/release-readme-audits/$($layout.prefix)v0.0.0.0.json"
    if (-not $missingAudit) { throw }
}
if (-not $missingAudit) { throw 'An absent release audit unexpectedly passed validation.' }
& (Join-Path $root 'scripts\Test-CodexVerification.ps1')
if (-not $?) { throw 'Codex verification controller test failed.' }
& (Join-Path $root 'scripts\Test-CodebaseMemoryProjectSelection.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Codebase Memory project selection test failed.' }
# The candidate owns the binding tests. The shared cache belongs to the registered runtime.
$runtimeRoot = if ($env:CODEX_VALIDATION_RUNTIME_ROOT) {
    (Resolve-Path -LiteralPath $env:CODEX_VALIDATION_RUNTIME_ROOT).Path
} else { $root }
& (Join-Path $root 'scripts\Test-CodebaseMemoryProjectScope.ps1') -RepositoryRoot $runtimeRoot
if (-not $?) { throw 'Codebase Memory project-scope test failed.' }
& (Join-Path $root 'skills\codex-learning\scripts\Test-HistoricalLearningReconciliation.ps1') -ProjectRoot $root
if (-not $?) { throw 'Historical learning reconciliation failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-CodexGitWorkflow.ps1')
if (-not $?) { throw 'Codex Git workflow test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-GitHubNetworkCommandArgumentBinding.ps1')
if (-not $?) { throw 'GitHub network command argument-binding test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-GitIndexLockRecovery.ps1')
if (-not $?) { throw 'Git index-lock recovery test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-ExperienceVersion.ps1')
if (-not $?) { throw 'Experience version test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-LocalReleaseTagCollision.ps1')
if (-not $?) { throw 'Local release tag collision test failed.' }
& (Join-Path $root 'scripts\Test-PublicReleaseSafetyRules.ps1')
if (-not $?) { throw 'Public release safety rules test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-ExperienceReleasePublicationResume.ps1')
if (-not $?) { throw 'Experience release publication resume test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-ExperienceChangeCloseout.ps1')
if (-not $?) { throw 'Experience change closeout wrapper test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-PrivateExperienceReleaseEvidence.Fixture.ps1')
if (-not $?) { throw 'Private experience release evidence test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-GitRecoveryFastPath.ps1')
if (-not $?) { throw 'Git recovery fast-path test failed.' }
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-GitStatusNoiseRepair.ps1')
if (-not $?) { throw 'Git status-noise repair test failed.' }
& (Join-Path $root 'skills\codex-error-feedback\scripts\Test-ErrorFeedbackUtf8Input.ps1')
& (Join-Path $root 'skills\codex-error-feedback\scripts\Test-ErrorFeedbackRecurrence.ps1')
& (Join-Path $root 'scripts\Test-EncodingErrorFeedbackAutomation.ps1')
& (Join-Path $root 'scripts\Test-CodexUtf8Boundary.ps1') -PythonPath $python
if (-not $?) { throw 'Error-feedback UTF-8 file-input test failed.' }
& (Join-Path $root 'skills\codex-error-feedback\scripts\Test-GlobalErrorFeedbackInbox.ps1')
if (-not $?) { throw 'Global error-feedback inbox test failed.' }
& (Join-Path $root 'skills\codex-error-feedback\scripts\Test-ErrorFeedbackCloseout.ps1')
if (-not $?) { throw 'Error-feedback closeout test failed.' }
& (Join-Path $root 'skills\codex-self-evolution\subskills\self-deep-check\scripts\Test-SelfDeepCheckScopeCoverage.ps1')
if (-not $?) { throw 'Self-deep-check scope coverage test failed.' }
& (Join-Path $root 'skills\codex-requirement-authoring\scripts\Test-BrainstormingLite.ps1')
if (-not $?) { throw 'Brainstorming Lite contract test failed.' }
& (Join-Path $root 'scripts\Test-SkillTerminology.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Skill terminology contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentTerminologyNormalization.ps1') -RepositoryRoot $root
& (Join-Path $root 'scripts\Test-AgentTerminologyRefinement.ps1') -RepositoryRoot $root
& (Join-Path $root 'scripts\Test-AgentTerminologyAdmission.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent terminology normalization test failed.' }
& (Join-Path $root 'scripts\Test-AgentHarnessContract.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent harness contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentSystemTopology.ps1') -RepositoryRoot $root
& (Join-Path $root 'scripts\Test-AgentStructuralOptimizationPropagation.ps1') -RepositoryRoot $root
& (Join-Path $root 'scripts\Test-AgentRelationEvolution.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent system topology test failed.' }
& (Join-Path $root 'scripts\Test-AgentRuntimePathConvergence.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent runtime path convergence gate failed.' }
& (Join-Path $root 'scripts\Test-AgentRuntimeSourceAdapter.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent runtime source adapter test failed.' }
& $python -B -X utf8 (Join-Path $root 'skills\codex-task-execution\scripts\test_task_outcomes.py')
if ($LASTEXITCODE -ne 0) { throw 'Task outcome projection checks failed.' }
& $python -B -X utf8 (Join-Path $root 'skills\codex-error-feedback\scripts\test_feedback_history.py')
if ($LASTEXITCODE -ne 0) { throw 'Historical feedback checks failed.' }
& $python -B -X utf8 (Join-Path $root 'skills\codex-learning\scripts\test_solution_search.py')
if ($LASTEXITCODE -ne 0) { throw 'Local discovery and outcome review checks failed.' }
& $python -I -B -X utf8 (Join-Path $root 'skills\codex-workflow-design\scripts\test_workflow_reuse.py')
if ($LASTEXITCODE -ne 0) { throw 'Workflow script evidence checks failed.' }
& $python -B -X utf8 (Join-Path $root 'skills\codex-experience-capture\scripts\test_evaluate_lesson.py')
if ($LASTEXITCODE -ne 0) { throw 'Local experience outcome checks failed.' }
& (Join-Path $root 'scripts\Test-AgentCollaborationWorkspace.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent collaboration workspace test failed.' }
& (Join-Path $root 'scripts\Test-AgentWorkspacePolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace policy contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentTaskPlanStore.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent task plan store contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentWorkspaceConsistency.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace consistency test failed.' }

& (Join-Path $root 'scripts\Compare-AgentWorkspaceSurfaces.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace surface comparison failed.' }
& (Join-Path $root 'scripts\Test-AgentConsistencyReport.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent consistency report gate failed.' }

& (Join-Path $root 'scripts\Test-AgentWorkspaceActions.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace actions test failed.' }

& (Join-Path $root 'scripts\Test-AgentWorkItemPlan.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent authored work item planning test failed.' }

& (Join-Path $root 'scripts\Test-AgentDecisionProjection.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent decision projection test failed.' }

& (Join-Path $root 'scripts\Test-AgentWorkspaceProjectionV3.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace projection v3 test failed.' }

& (Join-Path $root 'scripts\Test-AgentWebEvidence.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent web evidence pack test failed.' }

& (Join-Path $root 'scripts\Test-AgentWebCdpBundle.ps1') -WorkspaceDir (Join-Path $root '.codex\project\agent-collaboration-workspace')
if (-not $?) { throw 'Agent CDP evidence bundle test failed.' }

& (Join-Path $root 'scripts\Test-AgentActionAllowlist.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent action allowlist parity test failed.' }

& (Join-Path $root 'scripts\Test-AgentPlatformPlanManifest.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent collaboration platform plan manifest test failed.' }

& (Join-Path $root 'scripts\Sync-AgentCollaborationPlatformPlan.ps1') -RepositoryRoot $root -Verify
if (-not $?) { throw 'Agent collaboration platform plan board drift detected.' }
& (Join-Path $root 'scripts\Test-AgentDecisionRequest.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent decision request contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentResourceEvidence.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent resource evidence contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentOptimizationAssessmentV3.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent optimization assessment v3 contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentPlanningGraphV3.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent planning graph v3 contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentOwnerConnections.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent owner connection test failed.' }
& (Join-Path $root 'scripts\Test-AgentOwnerCapability.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent owner capability contract test failed.' }
& (Join-Path $root 'scripts\Test-AgentOwnerCardSchema.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent owner card schema test failed.' }
& (Join-Path $root 'scripts\Test-AgentOwnerCardDrift.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent owner card drift test failed.' }
& (Join-Path $root 'scripts\Test-AgentDecisionRequestStore.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent decision request store test failed.' }
& (Join-Path $root 'scripts\Test-AgentDecisionRecovery.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent decision recovery test failed.' }
& (Join-Path $root 'scripts\Test-AgentParentReevaluationSignal.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent parent reevaluation signal test failed.' }
& (Join-Path $root 'scripts\Test-AgentOwnerSelfAssessment.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent owner self-assessment test failed.' }
& (Join-Path $root 'scripts\Test-AgentCollaborationIterationContract.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent collaboration iteration contract test failed.' }
& (Join-Path $root 'scripts\Compare-AgentWorkspaceSurfaces.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent workspace surface comparison failed.' }
& (Join-Path $root 'scripts\Test-AgentInterfacePolicy.ps1')
if (-not $?) { throw 'Agent interface policy test failed.' }
& (Join-Path $root 'scripts\Test-AgentIntentRecognition.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent intent recognition test failed.' }
& (Join-Path $root 'scripts\Test-AgentCapabilitySelector.ps1') -RepositoryRoot $root
& (Join-Path $root 'scripts\Test-AgentAutonomousCapabilityDecision.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent autonomous capability decision test failed.' }
& (Join-Path $root 'scripts\Test-AgentLoopPolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent loop policy test failed.' }
& (Join-Path $root 'scripts\Test-AgentCodebaseMemoryPolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent Codebase Memory policy test failed.' }
& (Join-Path $root 'scripts\Test-AgentChunkingRetrieval.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent chunking retrieval test failed.' }
& (Join-Path $root 'scripts\Test-AgentDocParsePipeline.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent document parse pipeline test failed.' }
& (Join-Path $root 'skills\codex-office-cli\subskills\ppt-deck-factory\scripts\Test-AgentPptDeckFactory.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent PPT deck factory test failed.' }
& (Join-Path $root 'scripts\Test-AgentCareerPlanningAgent.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent career planning child test failed.' }
& (Join-Path $root 'agent\80-maintenance\Test-AgentFilesystem.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent filesystem projection test failed.' }
& (Join-Path $root 'scripts\Test-GlobalExperienceAgentRegistry.ps1')
if (-not $?) { throw 'Global experience Agent registry test failed.' }
& (Join-Path $root 'scripts\Test-GlobalExperienceAgent.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Global experience agent test failed.' }
& (Join-Path $root 'scripts\Test-AgentMemorySystem.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent memory system test failed.' }
& (Join-Path $root 'scripts\Test-AgentMemoryAsSkillPolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent memory-as-skill policy test failed.' }
& (Join-Path $root 'scripts\Test-AgentSkillInvocationPolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Agent skill invocation policy test failed.' }
& (Join-Path $root 'scripts\Test-ReadmeIterationAlignment.ps1') -RepositoryRoot $root | Out-Null
if (-not $?) { throw 'README and iteration documentation are out of sync.' }
& (Join-Path $root 'scripts\Test-SkillCatalogDrift.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Skill catalog drift test failed.' }
& (Join-Path $root 'scripts\Test-SkillTriggerQuality.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Skill trigger quality test failed.' }
& (Join-Path $root 'scripts\Test-AgentArchitectureDiagram.ps1')
if (-not $?) { throw 'Agent architecture diagram test failed.' }
& (Join-Path $root 'skills\codex-workflow-design\scripts\Test-WritingPlanLite.ps1')
if (-not $?) { throw 'Writing Plan Lite contract test failed.' }
& (Join-Path $root 'skills\codex-workflow-design\scripts\Test-ScriptAutomationCandidate.ps1')
if (-not $?) { throw 'Script automation candidate test failed.' }
& (Join-Path $root 'skills\codex-workflow-design\scripts\Test-ScriptAssetOptimization.ps1')
if (-not $?) { throw 'Script asset optimization test failed.' }
& $python -B -I -X utf8 (Join-Path $root 'skills\codex-architecture-iteration\scripts\test_review_alignment.py')
if ($LASTEXITCODE -ne 0) { throw 'Iteration alignment tests failed.' }
& (Join-Path $root 'skills\codex-architecture-iteration\scripts\Test-OwnerSelfIterationReview.ps1')
if (-not $?) { throw 'Owner self-iteration review test failed.' }
& (Join-Path $root 'scripts\Test-OfflineSkillFixtures.ps1') -RepositoryRoot $root
$reviewScripts = Join-Path $root 'skills\codex-architecture-iteration\scripts'
$snapshotResult = & (Join-Path $reviewScripts 'Test-ReviewSnapshot.ps1') -RepositoryRoot $root
if ($snapshotResult.status -ne 'passed' -or $snapshotResult.snapshot -notmatch '^[a-f0-9]{64}$' -or
    $snapshotResult.identities -ne 2 -or $snapshotResult.risk_omission_rejected -ne $true) {
    throw 'Missing review snapshot identity or risk coverage checks.'
}
foreach ($reviewTest in 'Test-UnitTopologyReview','Test-FunctionalUnitDeepEvidenceReview',
    'Test-RiskMarkedFunctionalUnitResolution','Test-FunctionalUnitTerminalDispositionReview',
    'Test-InformationFunctionalUnitTerminalDispositionReview') {
    & (Join-Path $reviewScripts "$reviewTest.ps1")
    if (-not $?) { throw "$reviewTest failed." }
}
& (Join-Path $root 'skills\codex-architecture-iteration\scripts\Test-FunctionalUnitTimingLedger.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Functional-unit timing ledger evidence-retention test failed.' }
& (Join-Path $root 'skills\codex-architecture-iteration\scripts\Test-DeepArchitectureAudit.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Deep architecture audit test failed.' }
& $python -B -X utf8 (Join-Path $root 'skills\codex-self-evolution\subskills\resource-economy\test_compare_context.py')
if ($LASTEXITCODE -ne 0) { throw 'Matched cost and acceptance checks failed.' }
& (Join-Path $root 'skills\codex-self-evolution\subskills\resource-economy\Test-ResourceModePolicy.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Resource mode policy test failed.' }
& (Join-Path $root 'skills\codex-self-evolution\subskills\resource-economy\Test-TaskResourceCloseout.ps1') -ProjectRoot $root
if (-not $?) { throw 'Task resource closeout test failed.' }
& (Join-Path $root 'scripts\Test-LoopXTrajectory.ps1') -RepositoryRoot $root
if (-not $?) { throw 'LoopX trajectory resource-version test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-ExperienceAgentAccess.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Experience Agent access test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-MinimalAgentTemplate.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Minimal Agent template test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-MethodologySkillDistillation.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Methodology skill distillation test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-SkillEvolutionOptimization.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Skill evolution optimization test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-ExperienceBookShelfLearning.ps1') -RepositoryRoot $root
if (-not $?) { throw 'Experience book shelf learning test failed.' }
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-GlobalIterationCandidateReport.ps1')
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-WorkflowEvidenceConsistency.ps1')
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-AuthorizedCandidateProcessing.ps1')
& (Join-Path $root 'skills\codex-experience-capture\scripts\Test-CandidateAuthorizationInheritance.ps1')
& (Join-Path $root 'skills\codex-git-operations\scripts\Test-AutoCommitIterationIntegration.ps1')
if (-not $?) { throw 'Auto-commit iteration integration test failed.' }
& (Join-Path $root 'scripts\Test-RepositoryTextEncoding.ps1') -RepositoryRoot $root -IncludeAgentRuntimeState -RecordErrorFeedback
if (-not $?) { throw 'Repository UTF-8 encoding contract test failed.' }
Write-Host 'All skills, history indexing, module registry, knowledge graph, mind-map views, image workflow tests, cleanup tests, rollback tests, continuous diagnosis tests, Git recovery tests, error-feedback tests, terminology, brainstorming and writing-plan contract tests, unit topology review, and global error-feedback inbox tests validated.'
