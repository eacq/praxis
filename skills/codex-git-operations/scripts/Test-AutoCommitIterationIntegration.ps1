$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$iteration = Get-Content -LiteralPath (Join-Path $root 'scripts\Invoke-CompleteGlobalExperienceIteration.ps1') -Raw -Encoding UTF8
$commit = Get-Content -LiteralPath (Join-Path $root 'skills\codex-git-operations\scripts\Invoke-VerifiedPrivateCommit.ps1') -Raw -Encoding UTF8
$lockRecovery = Get-Content -LiteralPath (Join-Path $root 'skills\codex-git-operations\scripts\Repair-CodexGitIndexLock.ps1') -Raw -Encoding UTF8
$presentationAudit = Get-Content -LiteralPath (Join-Path $root 'skills\codex-git-operations\scripts\New-GlobalReadmePresentationAudit.ps1') -Raw -Encoding UTF8
if ($lockRecovery -match '(?m)^\s*exit\s+0\s*$') { throw 'Git lock recovery can terminate its parent publication controller.' }
if ($presentationAudit -match '(?m)^\s*exit\s+0\s*$') { throw 'README presentation audit can terminate its parent publication controller.' }
if ($iteration -notmatch '\[switch\]\$AutoCommit') { throw 'Complete global iteration does not expose the AutoCommit gate.' }
if ($iteration -notmatch '\[switch\]\$CandidateOnly') { throw 'Complete global iteration does not expose the candidate-only fast path.' }
if ($iteration -notmatch 'full Git worktree has no tracked, staged, or untracked repository changes') { throw 'Candidate-only mode does not reject repository changes.' }
if ($iteration -notmatch 'step_timings') { throw 'Complete global iteration does not record timing telemetry.' }
$isolated = Get-Content -LiteralPath (Join-Path $root 'scripts\Invoke-IsolatedGlobalExperienceIteration.ps1') -Raw -Encoding UTF8
if ($isolated -notmatch 'step_timings') { throw 'Isolated global iteration does not record internal timing telemetry.' }
if ($isolated -notmatch 'validate replaced global system pass 1') { throw 'Isolated global iteration does not split post-replacement validation timing.' }
if ($isolated -notmatch 'ReducedDuplicateValidation' -or $isolated -notmatch 'full-plus-balanced-stability') { throw 'Isolated global iteration does not expose the guarded duplicate-validation candidate.' }
if ($iteration -notmatch 'ReducedDuplicateValidation:\$false') { throw 'Complete global iteration does not force the Full closeout validation profile.' }
if ($isolated -notmatch 'LightweightDirectoryCleanup') { throw 'Isolated global iteration does not use lightweight active cleanup.' }
if ($isolated -notmatch 'Copy-ChangedPathOverlay') { throw 'Isolated global iteration does not use changed-path sandbox overlay.' }
if ($isolated -match 'robocopy \$root \$sandbox') { throw 'Isolated global iteration still overlays the full active tree into the sandbox.' }
if ($isolated -match 'core\.autocrlf=false clone') { throw 'Isolated global iteration forces LF checkout during sandbox clone.' }
if ($isolated -match 'config core\.autocrlf false') { throw 'Isolated global iteration forces sandbox checkout policy away from the repository policy.' }
if ($iteration -notmatch 'AutoCommit requires -Staged') { throw 'AutoCommit does not require an explicit staged scope.' }
if ($iteration -notmatch '-SkipCompleteIteration -CommitOnly') { throw 'AutoCommit does not reuse the verified iteration proof for local-only commit.' }
$cleanup = Get-Content -LiteralPath (Join-Path $root 'skills\codex-file-organization\scripts\Remove-UnnecessaryOrganizationArtifacts.ps1') -Raw -Encoding UTF8
if ($cleanup -notmatch '--ignored' -or $cleanup -notmatch '--exclude-standard') { throw 'Cleanup does not consider ignored disposable cache files.' }
if ($cleanup -notmatch '\(exclude\)\.runtime/\*\*' -or $cleanup -notmatch '\(exclude\)\.codex/\*\*') { throw 'Cleanup does not exclude protected roots at the Git pathspec layer.' }
if ($cleanup -notmatch 'candidate-parents-only') { throw 'Cleanup does not expose candidate-parent directory cleanup telemetry.' }
$rollback = Get-Content -LiteralPath (Join-Path $root 'skills\codex-file-organization\scripts\New-PreIterationRollbackSnapshot.ps1') -Raw -Encoding UTF8
if ($rollback -notmatch 'git-tracked-untracked-ignored') { throw 'Rollback snapshot does not record Git-backed file inventory.' }
if ($rollback -notmatch 'robocopy-filtered-tree') { throw 'Rollback snapshot does not record filtered robocopy copy engine.' }
if ($rollback -notmatch 'dotnet-sha256-stream') { throw 'Rollback snapshot does not record the optimized .NET hash engine.' }
if ($rollback -notmatch 'short-prefix') { throw 'Rollback snapshot does not preserve the short path-budget snapshot naming policy.' }
if ($rollback -notmatch 'private-skill-config') { throw 'Rollback snapshot does not exclude private local profile roots.' }
if ($rollback -notmatch '\(exclude\)\.runtime/\*\*' -or $rollback -notmatch '\(exclude\)\.codex/\*\*') { throw 'Rollback snapshot does not exclude protected roots at the Git pathspec layer.' }
$gate = Get-Content -LiteralPath (Join-Path $root 'scripts\Test-ExperienceIterationGate.ps1') -Raw -Encoding UTF8
if ($gate -notmatch 'Candidate-only global iteration proof cannot satisfy the Git publication gate') { throw 'Git publication gate does not reject candidate-only proof.' }
if ($gate -notmatch 'Reduced duplicate validation is preliminary-only') { throw 'Git publication gate does not reject reduced duplicate-validation proof.' }
if ($gate -notmatch 'ls-files --others --exclude-standard') { throw 'Git publication gate does not consider untracked paths in non-staged mode.' }
if ($commit -notmatch '\[switch\]\$CommitOnly') { throw 'Verified private commit does not expose local-only commit mode.' }
if ($commit -notmatch 'if \(-not \$CommitOnly\)') { throw 'Local-only commit mode does not protect the push boundary.' }
if ($commit -notmatch 'mixed worktree') { throw 'Verified private commit does not guard complete replacement in mixed worktrees.' }
if ($commit -notmatch 'Get-CodexGitChangedPaths\.ps1' -or $commit -match 'git -C \$root diff --name-only') { throw 'Verified private commit does not use the canonical Unicode-safe changed-path collector.' }
if ($commit -notmatch 'write-tree' -or $commit -notmatch 'read-tree' -or $commit -notmatch 'Restore-RecoveryFiles' -or $commit -notmatch '\$commitCreated') { throw 'Verified private commit does not isolate staging and recover generated metadata after a pre-commit failure.' }
# Inspect executable nodes so a comment or string cannot supply a missing step.
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($commit, [ref]$null, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'Private commit controller has syntax errors.' }
$commands = $ast.FindAll({ param($node) $node -is [Management.Automation.Language.CommandAst] }, $true)
$presentation = @($commands | Where-Object {
    $_.CommandElements[0].Extent.Text.Replace('\','/') -eq '(Join-Path $root ''skills/codex-git-operations/scripts/New-GlobalReadmePresentationAudit.ps1'')'
})
$admission = @($commands | Where-Object {
    $_.CommandElements[0].Extent.Text.Replace('\','/') -eq '(Join-Path $root ''skills/codex-architecture-iteration/scripts/Invoke-AgentTerminologyAdmissionGate.ps1'')'
})
$stageCalls = @($commands | Where-Object { $_.GetCommandName() -eq 'Stage-PublicationPaths' })
$stageBody = @($ast.FindAll({ param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Stage-PublicationPaths'
}, $true))
$gitCalls = @($commands | Where-Object { $_.GetCommandName() -eq 'git' })
$stage = @($gitCalls | Where-Object { $_.CommandElements.Extent.Text -contains 'add' })
$reset = @($gitCalls | Where-Object { $_.CommandElements.Extent.Text -contains 'reset' })
if ($presentation.Count -ne 1 -or $admission.Count -ne 1 -or $stage.Count -ne 1 -or $stageBody.Count -ne 1 -or
    $stageCalls.Count -lt 1 -or $admission[0].Extent.StartOffset -le $presentation[0].Extent.StartOffset -or
    $stageCalls[0].Extent.StartOffset -le $admission[0].Extent.StartOffset -or
    $stage[0].Extent.StartOffset -le $stageBody[0].Body.Extent.StartOffset -or
    $stage[0].Extent.EndOffset -gt $stageBody[0].Body.Extent.EndOffset) {
    throw 'Verified private commit must run admission after generated metadata and before staging.'
}
if ($admission[0].Extent.Text -notmatch '-ProjectRoot \$root\b.+-EvidencePath \$selected\b.+-Apply\b') {
    throw 'Verified private metadata must bind terminology review to the selected project and paths.'
}
if ($reset.Count -ne 1 -or
    ($stage[0].CommandElements.Extent.Text -join ' ') -cne 'git --literal-pathspecs -C $root add --pathspec-from-file=$pathspecFile --pathspec-file-nul' -or
    ($reset[0].CommandElements.Extent.Text -join ' ') -cne 'git --literal-pathspecs -C $root reset -q $commit --pathspec-from-file=$pathspecFile --pathspec-file-nul') {
    throw 'Both staging and reconciliation must use the selected literal NUL-delimited paths.'
}
if ($commit -notmatch 'publication-envelope\.json') { throw 'Verified private commit does not write a publication envelope.' }
if ($commit -notmatch 'Test-CurrentCompleteIterationProof') { throw 'Verified private commit cannot reuse a current complete iteration proof.' }
if ($commit -notmatch 'Get-ExperienceVersion\.ps1') { throw 'Verified private commit does not route automatic version allocation through the collision-aware version calculator.' }
if ($commit -notmatch '\$iterationStatusReady = Test-Path' -or $commit -match '\$selected -contains ''docs/ITERATION-STATUS\.md''') { throw 'Verified private commit still conflates iteration-status freshness with selected-path membership.' }
if ($commit -notmatch 'Test-GitPublicationMetadata\.ps1''\) -RepositoryRoot \$root -Staged \| Out-Null') { throw 'Verified private commit can leak publication metadata output into the parent JSON stream.' }
if ($commit -notmatch 'git -C \$root commit -m \$Message \| Out-Null') { throw 'Verified private commit can leak git commit output into the parent JSON stream.' }
if ($commit -notmatch 'push origin HEAD \| Out-Null') { throw 'Verified private commit can leak git push output into the parent JSON stream.' }
if ($commit -notmatch 'Repair-CodexGitStatusNoise\.ps1') { throw 'Verified private commit does not safely refresh post-commit status-only entries.' }
if ($commit -notmatch 'staged-git-paths-only') { throw 'Publication envelope does not define a staged-only publication surface.' }
$metadata = Get-Content -LiteralPath (Join-Path $root 'scripts\Test-GitPublicationMetadata.ps1') -Raw -Encoding UTF8
if ($metadata -notmatch 'publication-envelope\.json') { throw 'Publication metadata gate does not require the publication envelope.' }
if ($metadata -notmatch 'local/private-state boundary') { throw 'Publication metadata gate does not verify the publication privacy boundary.' }
if ($metadata -match 'changed -notcontains \$auditPath' -or $metadata -notmatch 'Get-Content -LiteralPath \$auditFullPath') { throw 'Publication metadata gate still requires a changed audit path instead of accepting a matching current audit.' }
$validate = Get-Content -LiteralPath (Join-Path $root 'scripts\validate.ps1') -Raw -Encoding UTF8
if ($validate -notmatch 'validate_skills\.py') { throw 'Repository validation does not use the batch skill validator.' }
$scriptOptimization = Get-Content -LiteralPath (Join-Path $root 'skills\codex-workflow-design\scripts\Invoke-ScriptAssetOptimization.ps1') -Raw -Encoding UTF8
if ($scriptOptimization -notmatch 'isolated-global-iteration\.json') { throw 'Script asset optimization does not inspect isolated iteration step timings.' }
$scan = Get-Content -LiteralPath (Join-Path $root 'scripts\scan_repository.py') -Raw -Encoding UTF8
if ($scan -notmatch 'ls-files') { throw 'Repository scan does not use Git path authority.' }
if ($scan -notmatch 'iter_filesystem_candidate_files') { throw 'Repository scan does not keep a filesystem fallback.' }
if ($scan -notmatch 'EXCLUDED') { throw 'Repository scan does not preserve protected-root exclusions.' }
Write-Host 'Auto-commit iteration integration test passed.'
