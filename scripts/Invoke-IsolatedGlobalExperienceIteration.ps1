[CmdletBinding()]
param(
  [string]$RepositoryRoot = (Get-Location).Path,
  [switch]$Apply,
  [switch]$Replace,
  [switch]$ContinuousDiagnosis,
  [string]$RepairScript = '',
  [ValidateRange(0, 1000)][int]$MaxRepairAttempts = 0,
  [switch]$InjectPostReplacementFailureForTest,
  [switch]$IncludeAllGitRefs,
  [switch]$ReducedDuplicateValidation,
  [switch]$Resume,
  [string]$SourceIndexPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path.TrimEnd('\\')
if ($SourceIndexPath) {
  if ($Resume -or $ContinuousDiagnosis) { throw 'An explicit source index is supported only for a fresh iteration.' }
  $SourceIndexPath = (Resolve-Path -LiteralPath $SourceIndexPath).Path
} else {
  $SourceIndexPath = Join-Path $root '.git\index'
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
# A preview is read-only. Each fresh run has its own backup and checkout.
$base = if ($env:CODEX_ITERATION_BACKUP_ROOT) {
  [IO.Path]::GetFullPath($env:CODEX_ITERATION_BACKUP_ROOT)
} else { Join-Path ([IO.Path]::GetPathRoot($root)) '.ci' }
if ($base.TrimEnd('\') -eq $root -or $base.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'The iteration backup must be outside the source checkout.'
}
$hasher = [Security.Cryptography.SHA256]::Create()
try { $repoId = ([BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($root.ToUpperInvariant())))).Replace('-', '').Substring(0, 12) }
finally { $hasher.Dispose() }
$container = Join-Path $base $repoId
$pointer = Join-Path $container 'last-run.txt'
$runId = if ($Resume) {
  if (-not (Test-Path -LiteralPath $pointer -PathType Leaf)) { throw 'No isolated iteration found for this repository.' }
  (Get-Content -LiteralPath $pointer -Raw -Encoding UTF8).Trim()
} else { [guid]::NewGuid().ToString('N').Substring(0, 12) }
if ($runId -cnotmatch '\A[a-f0-9]{12}\z') { throw 'Invalid isolation run identifier.' }
$backupRoot = Join-Path $container $runId
$sandbox = Join-Path $backupRoot 'sandbox'
$resumeStatePath = Join-Path $backupRoot 'resume.json'
$script:completedSteps = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($path in @($base,$container,$backupRoot,$pointer,$sandbox,$resumeStatePath)) {
  if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'An isolation path cannot be a reparse point.'
  }
}
if ($Resume) {
  $resumeState = Get-Content -LiteralPath $resumeStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($resumeState.sandbox -ne $sandbox -or $resumeState.source -ne $root) { throw 'Resume state belongs to another checkout.' }
  foreach ($name in @($resumeState.completed_steps)) { [void]$script:completedSteps.Add([string]$name) }
} elseif ($Apply) {
  New-Item -ItemType Directory -Path $backupRoot -ErrorAction Stop | Out-Null
  [IO.File]::WriteAllText($pointer, $runId, [Text.UTF8Encoding]::new($false))
}
$statePath = Join-Path $root '.codex\project\state.json'
function Write-Step([string]$Name) { Write-Host "[$([DateTime]::Now.ToString('HH:mm:ss'))] $Name" }
$stepTimings = New-Object System.Collections.Generic.List[object]
function Invoke-Step {
  param(
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $true)][scriptblock]$Script
  )
  if ($script:completedSteps.Contains($Name)) {
    Write-Step "skip $Name (resumed)"
    return
  }
  Write-Step $Name
  $started = [DateTime]::UtcNow
  try {
    & $Script
    [void]$script:completedSteps.Add($Name)
    $resumeRecord = [ordered]@{ source = $root; sandbox = $sandbox; updated_at = [DateTime]::UtcNow.ToString('o'); completed_steps = @($script:completedSteps) }
    $resumeDir = Split-Path -Parent $resumeStatePath
    if (-not (Test-Path -LiteralPath $resumeDir -PathType Container)) { New-Item -ItemType Directory -Force -Path $resumeDir | Out-Null }
    [IO.File]::WriteAllText($resumeStatePath, ($resumeRecord | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
  } finally {
    $ended = [DateTime]::UtcNow
    [void]$stepTimings.Add([pscustomobject]@{
      name = $Name
      started_at = $started.ToString('o')
      ended_at = $ended.ToString('o')
      duration_seconds = [math]::Round(($ended - $started).TotalSeconds, 3)
    })
  }
}
function Normalize-GitPath([string]$Path) {
  return $Path.Trim('"').Replace('\', '/')
}
function Test-ProtectedOverlayPath([string]$RelativePath) {
  return ($RelativePath -match '(^|/)(\.git|\.codex|\.runtime|\.validation-codex-home|\.sandbox-secrets|private-skill-config)(/|$)|(^|/)(auth\.json|.*\.dpapi|\.env($|\.))')
}
function Copy-ChangedPathOverlay {
  param(
    [Parameter(Mandatory = $true)][string]$SourceRoot,
    [Parameter(Mandatory = $true)][string]$TargetRoot
  )
  $collector = Join-Path $SourceRoot 'scripts\Get-CodexGitChangedPaths.ps1'
  if (-not (Test-Path -LiteralPath $collector)) { throw 'Shared Git changed-path collector is missing from the source root.' }
  $paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  foreach ($path in @(& $collector -RepositoryRoot $SourceRoot)) {
    if ($path) { [void]$paths.Add((Normalize-GitPath $path)) }
  }
  $copied = 0
  $removed = 0
  foreach ($relative in $paths) {
    if (-not $relative -or (Test-ProtectedOverlayPath $relative)) { continue }
    $source = [IO.Path]::GetFullPath((Join-Path $SourceRoot ($relative.Replace('/', '\'))))
    $target = [IO.Path]::GetFullPath((Join-Path $TargetRoot ($relative.Replace('/', '\'))))
    if (-not $source.StartsWith($SourceRoot + '', [StringComparison]::OrdinalIgnoreCase) -or -not $target.StartsWith($TargetRoot + '', [StringComparison]::OrdinalIgnoreCase)) { throw "Sandbox overlay path escaped root: $relative" }
    if ([IO.File]::Exists($source)) {
      [IO.Directory]::CreateDirectory((Split-Path -Parent $target)) | Out-Null
      Copy-Item -LiteralPath $source -Destination $target -Force
      $copied += 1
    } elseif ([IO.File]::Exists($target)) {
      [IO.File]::Delete($target)
      $removed += 1
    } elseif ([IO.Directory]::Exists($target) -and -not [IO.Directory]::Exists($source)) {
      Remove-Item -LiteralPath $target -Recurse -Force
      $removed += 1
    }
  }
  return [pscustomobject]@{ changed_paths = $paths.Count; copied = $copied; removed = $removed }
}
function Mount-ValidationRuntimeOverlay {
  $mounts = @(
    [pscustomobject]@{
      source = Join-Path $root '.runtime\work\network-learning-ppt-master'
      target = Join-Path $sandbox '.runtime\work\network-learning-ppt-master'
    },
    [pscustomobject]@{
      source = Join-Path $root '.runtime\work\network-learning\ppt-master'
      target = Join-Path $sandbox '.runtime\work\network-learning\ppt-master'
    },
    [pscustomobject]@{
      source = Join-Path $root '.runtime\work\agent-ppt-decks'
      target = Join-Path $sandbox '.runtime\work\agent-ppt-decks'
    },
    [pscustomobject]@{
      source = Join-Path $root '.runtime\work\network-learning\santifer-career-ops-main'
      target = Join-Path $sandbox '.runtime\work\network-learning\santifer-career-ops-main'
    }
  )
  foreach ($mount in $mounts) {
    if (-not (Test-Path -LiteralPath $mount.source -PathType Container)) {
      throw "Required validation runtime source is missing: $($mount.source)"
    }
    $sourceFull = [IO.Path]::GetFullPath($mount.source)
    $targetFull = [IO.Path]::GetFullPath($mount.target)
    if (-not $targetFull.StartsWith($sandbox + '\', [StringComparison]::OrdinalIgnoreCase)) {
      throw "Validation runtime mount escaped sandbox: $($mount.target)"
    }
    if (Test-Path -LiteralPath $mount.target) {
      throw "Validation runtime mount target already exists: $($mount.target)"
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $mount.target) | Out-Null
    New-Item -ItemType Junction -Path $mount.target -Target $sourceFull | Out-Null
  }
  return @($mounts)
}
function Dismount-ValidationRuntimeOverlay([object[]]$Mounts) {
  foreach ($mount in @($Mounts)) {
    if (-not $mount) { continue }
    $targetFull = [IO.Path]::GetFullPath([string]$mount.target)
    if (-not $targetFull.StartsWith($sandbox + '\', [StringComparison]::OrdinalIgnoreCase)) {
      throw "Validation runtime unmount escaped sandbox: $($mount.target)"
    }
    if (Test-Path -LiteralPath $mount.target) {
      $item = Get-Item -LiteralPath $mount.target -Force
      if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        Remove-Item -LiteralPath $mount.target -Force
      } else {
        throw "Validation runtime mount target is not a junction: $($mount.target)"
      }
    }
  }
}
if ($ContinuousDiagnosis) {
  & (Join-Path $root 'scripts\Invoke-ContinuousIterationDiagnosis.ps1') -RepositoryRoot $root -Target global-iteration -RepairScript $RepairScript -MaxRepairAttempts $MaxRepairAttempts -Apply:$Apply
  if (-not $?) { exit 1 }
  exit 0
}
if (-not $Apply) {
  [pscustomobject]@{ sandbox=$sandbox; replacement='blocked-until-Apply'; result='plan-only' } | ConvertTo-Json
  exit 0
}
$rollbackSnapshot = $null
$replacementStarted = $false
try {
if ($Replace -and (Test-Path -LiteralPath $statePath)) {
  $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
  $state.pending_sync = $true
  $state.updated_at = [DateTime]::Now.ToString('o')
  $state | Add-Member -NotePropertyName active_iteration -NotePropertyValue $stamp -Force
  [IO.File]::WriteAllText($statePath, (($state | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
# A local shared clone supplies the Git baseline without re-adding thousands of
# files. Keep the repository's checkout conversion policy so active replacement
# does not create line-ending-only Git status noise on Windows. Overlay the
# current worktree so the isolated iteration also tests the uncommitted
# architecture repair being developed.
Invoke-Step 'clone sandbox' {
  # The first checkout must preserve the reviewed bytes. Reconfiguring an existing
  # checkout leaves files whose index timestamps still match in the previous format.
  $sourceAutoCrlf = ([string](& git -C $root config --get core.autocrlf 2>$null)).Trim()
  if (-not $sourceAutoCrlf) { $sourceAutoCrlf = 'false' }
  & git clone --shared --quiet --config "core.autocrlf=$sourceAutoCrlf" $root $sandbox
  if ($LASTEXITCODE -ne 0) { throw 'Sandbox shared clone failed.' }
  $originUrl = (& git -C $root remote get-url origin 2>$null).Trim()
  if ($originUrl) { & git -C $sandbox remote set-url origin $originUrl }
  $publicUrl = (& git -C $root remote get-url public 2>$null).Trim()
  if ($publicUrl) { & git -C $sandbox remote add public $publicUrl }
  $script:sandboxOverlay = Copy-ChangedPathOverlay -SourceRoot $root -TargetRoot $sandbox
  $projectCopySource = Join-Path $root '.codex\project'
  $projectCopyTarget = Join-Path $sandbox '.codex\project'
  & robocopy $projectCopySource $projectCopyTarget /E /XD runtime-evidence /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -gt 7) { throw "Sandbox .codex project copy failed with robocopy exit code $LASTEXITCODE." }
  $softwareInstallSource = Join-Path $root '.codex\software-install\codebase-memory-mcp-ui'
  $softwareInstallTarget = Join-Path $sandbox '.codex\software-install\codebase-memory-mcp-ui'
  if (Test-Path -LiteralPath $softwareInstallSource -PathType Container) {
    & robocopy $softwareInstallSource $softwareInstallTarget /E /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -gt 7) { throw "Sandbox software-install copy failed with robocopy exit code $LASTEXITCODE." }
  }
  $script:trackedAuthority = Join-Path $sandbox '.codex\project\isolation-source-tracked.txt'
  $trackedFiles = (& git -C $root ls-files) -join [Environment]::NewLine
  [IO.File]::WriteAllText($trackedAuthority, ($trackedFiles + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
  # Reuse the source repository's exact staged index instead of re-running a
  # single git add over 13k+ files (which is pathologically slow on this
  # Windows tree and can exceed command timeouts). The shared clone has the
  # same HEAD and the robocopy overlay has already mirrored the worktree.
  Copy-Item -LiteralPath $SourceIndexPath -Destination (Join-Path $sandbox '.git\index') -Force
  & git -C $sandbox -c user.name='Codex Iteration Sandbox' -c user.email='iteration@local.invalid' commit --allow-empty -m 'sandbox current-worktree baseline' | Out-Null
}
Invoke-Step 'backup sandbox baseline' {
  & (Join-Path $sandbox 'skills\codex-file-organization\scripts\New-FileOrganizationBackup.ps1') -Root $sandbox -BackupRoot $backupRoot -Apply | Out-Null
  $script:externalRestoreRunner = Join-Path $backupRoot "restore-git-layout-$stamp.ps1"
  Copy-Item -LiteralPath (Join-Path $sandbox 'skills\codex-file-organization\scripts\Restore-GitTrackedWorkspaceLayout.ps1') -Destination $externalRestoreRunner -Force
}
Invoke-Step 'organize sandbox' {
  & (Join-Path $sandbox 'skills\codex-file-organization\scripts\Invoke-FileOrganizationLifecycle.ps1') -ProjectRoot $sandbox -Phase global-iteration -Apply | Out-Null
}
Invoke-Step 'restore Git layout' {
  $scopeScript = Join-Path $root 'skills\codex-file-organization\scripts\OrganizationPaths.ps1'
  & $externalRestoreRunner -ProjectRoot $sandbox -ScopeScript $scopeScript | Out-Null
  Remove-Item -LiteralPath $externalRestoreRunner -Force
}
$script:validationRuntimeRootPrevious = [Environment]::GetEnvironmentVariable('CODEX_VALIDATION_RUNTIME_ROOT', 'Process')
$script:validationRuntimeRootSet = $false
Invoke-Step 'validate sandbox' {
  if (-not $script:validationRuntimeRootPrevious) { [Environment]::SetEnvironmentVariable('CODEX_VALIDATION_RUNTIME_ROOT', $root, 'Process') }
  $script:validationRuntimeRootSet = $true
  $sandboxChangedPaths = @(& git -C $sandbox -c core.quotePath=false diff --name-only HEAD^ HEAD | Where-Object { $_ } | Sort-Object -Unique)
  & (Join-Path $sandbox 'scripts\Invoke-CodexVerification.ps1') -RepositoryRoot $sandbox -Mode Balanced -ChangedPaths $sandboxChangedPaths | Out-Host
  if ($LASTEXITCODE -ne 0) { throw 'Sandbox global validation failed; current system is unchanged.' }
}
$validationHome = Join-Path $sandbox '.validation-codex-home'
Invoke-Step 'validate sandbox global interfaces' {
  & (Join-Path $sandbox 'scripts\install-global.ps1') -CodexHome $validationHome -Mode Junction | Out-Null
  & (Join-Path $sandbox 'scripts\validate-global-install.ps1') -CodexHome $validationHome | Out-Host
  if ($LASTEXITCODE -ne 0) { throw 'Sandbox global interface validation failed; current system is unchanged.' }
}
Invoke-Step 'restore validation runtime environment' {
  if ($null -eq $script:validationRuntimeRootPrevious) {
    Remove-Item Env:CODEX_VALIDATION_RUNTIME_ROOT -ErrorAction SilentlyContinue
  } else {
    [Environment]::SetEnvironmentVariable('CODEX_VALIDATION_RUNTIME_ROOT', $script:validationRuntimeRootPrevious, 'Process')
  }
  $script:validationRuntimeRootSet = $false
}
Invoke-Step 'quarantine and delete unnecessary sandbox artifacts' {
  $script:cleanup = & (Join-Path $sandbox 'skills\codex-file-organization\scripts\Remove-UnnecessaryOrganizationArtifacts.ps1') -ProjectRoot $sandbox -BackupRoot $backupRoot -TrackedPathsFile $trackedAuthority -Apply | ConvertFrom-Json
  if ($cleanup.result -ne 'completed') { throw 'Isolated cleanup did not complete.' }
}
$activeCleanupBefore = $null
$activeCleanupAfter = $null
if ($Replace) {
  Invoke-Step 'create exact pre-iteration rollback snapshot' {
    $script:rollbackSnapshot = & (Join-Path $root 'skills\codex-file-organization\scripts\New-PreIterationRollbackSnapshot.ps1') -ProjectRoot $root -BackupRoot $backupRoot -Apply | ConvertFrom-Json
    if (-not $rollbackSnapshot.snapshot_root -or -not $rollbackSnapshot.manifest) { throw 'Pre-iteration rollback snapshot is incomplete.' }
    $bundleRef = 'HEAD'
    if ($IncludeAllGitRefs) { $bundleRef = '--all' }
    & git -C $root bundle create (Join-Path $backupRoot "pre-replace-$stamp.bundle") $bundleRef
    if ($LASTEXITCODE -ne 0) { throw 'Pre-replacement Git bundle failed.' }
  }
  $replacementStarted = $true
  Invoke-Step 'replace active tree' {
    & robocopy $sandbox $root /E /XD .git .codex .runtime .validation-codex-home /XF auth.json *.dpapi | Out-Null
    if ($LASTEXITCODE -gt 7) { throw "Replacement copy failed with robocopy exit code $LASTEXITCODE." }
  }
  if ($InjectPostReplacementFailureForTest) { throw 'Injected post-replacement failure for rollback verification.' }
  Invoke-Step 'quarantine and delete unnecessary active artifacts' {
    $script:activeCleanupBefore = & (Join-Path $root 'skills\codex-file-organization\scripts\Remove-UnnecessaryOrganizationArtifacts.ps1') -ProjectRoot $root -BackupRoot $backupRoot -LightweightDirectoryCleanup -Apply | ConvertFrom-Json
    if ($activeCleanupBefore.result -ne 'completed') { throw 'Pre-validation active cleanup did not complete.' }
  }
  Invoke-Step 'validate replaced global system pass 1' {
    $validationMode = if ($ReducedDuplicateValidation) { 'Balanced' } else { 'Full' }
    & (Join-Path $root 'scripts\Invoke-CodexVerification.ps1') -RepositoryRoot $root -Mode $validationMode | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'First post-replacement global validation failed.' }
  }
  $stabilityStep = if ($ReducedDuplicateValidation) { 'validate replaced global system balanced stability profile' } else { 'validate replaced global system full stability profile' }
  Invoke-Step $stabilityStep {
    $validationMode = if ($ReducedDuplicateValidation) { 'Balanced' } else { 'Full' }
    $script:stabilityValidation = & (Join-Path $root 'scripts\Invoke-CodexVerification.ps1') -RepositoryRoot $root -Mode $validationMode | ConvertFrom-Json
    if ($stabilityValidation.result -ne 'passed' -or $stabilityValidation.effective_mode -ne $validationMode) {
      throw "$validationMode post-replacement stability validation failed."
    }
  }
  Invoke-Step 'remove validation-regenerated disposable artifacts' {
    $script:activeCleanupAfter = & (Join-Path $root 'skills\codex-file-organization\scripts\Remove-UnnecessaryOrganizationArtifacts.ps1') -ProjectRoot $root -BackupRoot $backupRoot -LightweightDirectoryCleanup -Apply | ConvertFrom-Json
    if ($activeCleanupAfter.result -ne 'completed') { throw 'Post-validation active cleanup did not complete.' }
  }
  Invoke-Step 'refresh and validate real global interfaces' {
    & (Join-Path $root 'scripts\install-global.ps1') -Mode Junction | Out-Host
    if (-not $?) { throw 'Post-replacement global interface refresh failed.' }
    & (Join-Path $root 'scripts\validate-global-install.ps1') | Out-Host
    if (-not $?) { throw 'Post-replacement global interface validation failed.' }
  }
}
$result = [ordered]@{
  schema_version = 1
  sandbox = $sandbox
  validated = $true
  replaced = [bool]$Replace
  post_replacement_validated = [bool]$Replace
  post_replacement_validation_profile = if ($ReducedDuplicateValidation) { 'balanced' } else { 'full' }
  post_replacement_full_validation_passes = if ($ReducedDuplicateValidation) { 0 } else { 2 }
  guarded_duplicate_validation_candidate = 'full-plus-balanced-stability'
  reduced_duplicate_validation = [bool]$ReducedDuplicateValidation
  full_closeout_required = [bool]$ReducedDuplicateValidation
  lifecycle_written_back = [bool]$Replace
  rollback_ready = [bool]($Replace -and $rollbackSnapshot)
  continuous_diagnosis_supported = (Test-Path -LiteralPath (Join-Path $root 'scripts\Invoke-ContinuousIterationDiagnosis.ps1'))
  cleanup = $null
  result = 'completed'
  step_timings = @($stepTimings.ToArray())
  completed_at = [DateTime]::UtcNow.ToString('o')
}
$activeFilesDeleted = 0
$regeneratedFilesDeleted = 0
$activeEmptyDirectoriesDeleted = 0
$regeneratedEmptyDirectoriesDeleted = 0
if ($activeCleanupBefore) {
  $activeFilesDeleted = [int]$activeCleanupBefore.files_deleted
  $activeEmptyDirectoriesDeleted = [int]$activeCleanupBefore.empty_directories_deleted
}
if ($activeCleanupAfter) {
  $regeneratedFilesDeleted = [int]$activeCleanupAfter.files_deleted
  $regeneratedEmptyDirectoriesDeleted = [int]$activeCleanupAfter.empty_directories_deleted
}
$result.cleanup = [ordered]@{
  sandbox_files_deleted = [int]$cleanup.files_deleted
  active_files_deleted = $activeFilesDeleted
  regenerated_files_deleted = $regeneratedFilesDeleted
  empty_directories_deleted = $activeEmptyDirectoriesDeleted + $regeneratedEmptyDirectoriesDeleted
  quarantine_created = [bool]($cleanup.quarantine_created -or ($activeCleanupBefore -and $activeCleanupBefore.quarantine_created) -or ($activeCleanupAfter -and $activeCleanupAfter.quarantine_created))
}
$proofPath = Join-Path $root '.codex\project\isolated-global-iteration.json'
[IO.File]::WriteAllText($proofPath, (($result | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
if ($Replace) {
  $failureRecord = [ordered]@{
    schema_version = 2
    phase = 'post-replacement-global-iteration'
    cleanup = $result.cleanup
    replacement = [ordered]@{ validated = $true; applied = $true }
    rollback = [ordered]@{ ready = $result.rollback_ready; git_bundle_scope = if ($IncludeAllGitRefs) { 'all-refs' } else { 'head-only' }; failure_policy = 'restore-continuous-diagnosis-rerun-or-critical-error' }
    diagnostics = [ordered]@{ continuous_mode = $result.continuous_diagnosis_supported; targets = @('file-organization','global-iteration') }
    validation = [ordered]@{
      repository_runs = $result.post_replacement_full_validation_passes
      profile = $result.post_replacement_validation_profile
      preliminary_only = $result.full_closeout_required
      global_interfaces = 'passed'
    }
    step_timings = $result.step_timings
    lifecycle_writeback = 'completed'
    result = 'passed'
    completed_at = $result.completed_at
  } | ForEach-Object { [IO.File]::WriteAllText((Join-Path $root '.codex\project\file-organization-review.json'), (($_ | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false)) }
  if (Test-Path -LiteralPath $statePath) {
    $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $state.updated_at = [DateTime]::Now.ToString('o')
    $state.last_observed_head = (& git -C $root rev-parse HEAD).Trim()
    $state.last_completed_iteration = 'transactional-cleanup-post-replacement-validation'
    $state.pending_sync = $false
    $state | Add-Member -NotePropertyName last_iteration_status -NotePropertyValue 'completed' -Force
    $state.PSObject.Properties.Remove('active_iteration')
    [IO.File]::WriteAllText($statePath, (($state | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
  }
  $candidateReport = & (Join-Path $root 'skills\codex-experience-capture\scripts\New-GlobalIterationCandidateReport.ps1') -ProjectRoot $root -Apply | ConvertFrom-Json
  if ($candidateReport.result -ne 'generated') { throw 'Global iteration candidate report generation failed.' }
  $result | Add-Member -NotePropertyName candidate_report -NotePropertyValue $candidateReport.output -Force
    [IO.File]::WriteAllText($proofPath, (($result | ConvertTo-Json -Depth 8) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
$result | ConvertTo-Json
} catch {
  if ($script:validationRuntimeRootSet) {
    if ($null -eq $script:validationRuntimeRootPrevious) {
      Remove-Item Env:CODEX_VALIDATION_RUNTIME_ROOT -ErrorAction SilentlyContinue
    } else {
      [Environment]::SetEnvironmentVariable('CODEX_VALIDATION_RUNTIME_ROOT', $script:validationRuntimeRootPrevious, 'Process')
    }
  }
  $iterationFailure = $_.Exception.Message
  $rollbackResult = 'not-required-before-replacement'
  $rollbackVerified = $false
  $rollbackFailure = $null
  if ($Replace -and $replacementStarted -and $rollbackSnapshot) {
    try {
      Write-Step 'rollback failed iteration to exact pre-iteration snapshot'
      $rollback = & (Join-Path $rollbackSnapshot.snapshot_root 'restore.ps1') -ProjectRoot $root -SnapshotRoot $rollbackSnapshot.snapshot_root -Apply | ConvertFrom-Json
      if ($rollback.result -ne 'rolled-back' -or -not $rollback.hash_verified) { throw 'Rollback executor did not verify the restored snapshot.' }
      & (Join-Path $root 'scripts\install-global.ps1') -Mode Junction | Out-Host
      if (-not $?) { throw 'Global interface refresh failed after rollback.' }
      & (Join-Path $root 'scripts\validate-global-install.ps1') | Out-Host
      if (-not $?) { throw 'Global interface validation failed after rollback.' }
      $rollbackResult = 'rolled-back-to-pre-iteration-snapshot'
      $rollbackVerified = $true
    } catch {
      $rollbackResult = 'rollback-failed'
      $rollbackFailure = $_.Exception.Message
    }
  }
  $failureRecord = [ordered]@{
    schema_version = 1
    iteration = $stamp
    failure = $iterationFailure
    replacement_started = $replacementStarted
    rollback_result = $rollbackResult
    rollback_verified = $rollbackVerified
    rollback_failure = $rollbackFailure
    next_action = if ($rollbackResult -eq 'rollback-failed') { 'stop-and-report-critical-error' } else { 'enter-continuous-diagnosis-repair-owner-and-rerun-complete-probe' }
    failed_at = [DateTime]::UtcNow.ToString('o')
  }
  $failurePath = Join-Path $root '.codex\project\last-iteration-failure.json'
  [IO.File]::WriteAllText($failurePath, (($failureRecord | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
  if (Test-Path -LiteralPath $statePath) {
    $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $state.updated_at = [DateTime]::Now.ToString('o')
    $state.pending_sync = ($rollbackResult -eq 'rollback-failed')
    $state | Add-Member -NotePropertyName last_iteration_status -NotePropertyValue $rollbackResult -Force
    $state.PSObject.Properties.Remove('active_iteration')
    [IO.File]::WriteAllText($statePath, (($state | ConvertTo-Json -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
  }
  if ($rollbackResult -eq 'rollback-failed') { throw "Global iteration failed and rollback also failed. Iteration error: $iterationFailure Rollback error: $rollbackFailure" }
  throw "Global iteration failed; active content is unchanged or has been restored. Repair the owning error and rerun the complete iteration. Cause: $iterationFailure"
}
