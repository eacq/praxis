[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Get-Location).Path,
    [string[]]$Paths,
    [string]$Message,
    [ValidateSet('Feature', 'Refinement')]
    [string]$ChangeClass = 'Feature',
    [switch]$PreserveVersion,
    [switch]$SkipCompleteIteration,
    [switch]$ForceProxy,
    [switch]$CommitOnly,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Resolve-Path -LiteralPath $RepositoryRoot).Path).TrimEnd('\\')
$series = & (Join-Path $PSScriptRoot 'Get-ExperienceVersionSeries.ps1') -RepositoryRoot $root
$gitRoot = [IO.Path]::GetFullPath(((& git -C $root rev-parse --show-toplevel).Trim() -replace '/', '\\')).TrimEnd('\\')
if ($gitRoot -ne $root) { throw "Repository root mismatch: expected '$root', got '$gitRoot'." }
if ($Apply -and (-not $Paths -or $Paths.Count -eq 0)) { throw 'Apply requires explicit -Paths so unrelated worktree changes cannot be committed.' }
if ($SkipCompleteIteration -and -not $CommitOnly) { throw 'SkipCompleteIteration is allowed only with CommitOnly; normal private auto-Git must retain the complete iteration gate.' }
$changedPathCollector = (Resolve-Path (Join-Path $root 'scripts\Get-CodexGitChangedPaths.ps1')).Path
function Get-AllChangedPaths {
    $previousOptionalLocks = $env:GIT_OPTIONAL_LOCKS
    try {
        $env:GIT_OPTIONAL_LOCKS = '0'
        return @(& $changedPathCollector -RepositoryRoot $root | Where-Object { $_ } | Sort-Object -Unique)
    } finally {
        $env:GIT_OPTIONAL_LOCKS = $previousOptionalLocks
    }
}
$allChanged = @(Get-AllChangedPaths)
$selected = if ($Paths -and $Paths.Count -gt 0) { @($Paths) } else { @($allChanged) }
if ($selected.Count -eq 0) { throw 'No changed paths are available for an auto-Git decision.' }
$unexpected = @($selected | Where-Object { $_ -notin $allChanged })
if ($unexpected.Count -gt 0) { throw "Selected paths are not changed or untracked: $($unexpected -join ', ')" }

$commitCreated = $false
$originalIndex = $env:GIT_INDEX_FILE
$publicationIndex = $null
$pathspecFile = $null
$outsideSelected = @($allChanged | Where-Object { $_ -notin $selected })
$head = (& git -C $root rev-parse HEAD).Trim()
$recoveryFiles = [ordered]@{}
function Add-RecoveryFile([string]$RelativePath) {
    $normalized = $RelativePath.Replace('\', '/')
    if ($recoveryFiles.Contains($normalized)) { return }
    $fullPath = Join-Path $root $normalized
    $exists = Test-Path -LiteralPath $fullPath -PathType Leaf
    $recoveryFiles[$normalized] = [ordered]@{
        existed = $exists
        content_base64 = if ($exists) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($fullPath)) } else { $null }
    }
}
function Restore-RecoveryFiles {
    foreach ($entry in $recoveryFiles.GetEnumerator()) {
        $fullPath = Join-Path $root ([string]$entry.Key)
        if ([bool]$entry.Value.existed) {
            $parent = Split-Path -Parent $fullPath
            if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
            [IO.File]::WriteAllBytes($fullPath, [Convert]::FromBase64String([string]$entry.Value.content_base64))
        } elseif (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            Remove-Item -LiteralPath $fullPath -Force
        }
    }
}
if ($Apply) {
    if ($originalIndex) { throw 'Run verified private commit with the repository index and explicit -Paths.' }

}

try {
if ($Apply) {
    function Assert-GeneratedPathAvailable([string]$RelativePath) {
        if ($RelativePath -in $outsideSelected) {
            throw "Publication metadata would overwrite an unselected change: $RelativePath."
        }
    }
    & (Join-Path $PSScriptRoot 'Test-CodexGitRecoveryPreflight.ps1') -RepositoryRoot $root | Out-Null
    if (-not $PreserveVersion) {
        $versionAction = if ($ChangeClass -eq 'Feature') { 'AutoFeature' } else { 'AutoFix' }
        $currentVersion = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -Encoding UTF8).Trim()
        $versionPlan = & (Join-Path $root 'skills\codex-git-operations\scripts\Get-ExperienceVersion.ps1') -Action $versionAction -RepositoryRoot $root -CurrentVersion $currentVersion | ConvertFrom-Json
        $autoNote = "docs/release-notes/$($series.prefix)v$($versionPlan.version).md"
        foreach ($metadataPath in @('VERSION', 'CHANGELOG.md', $autoNote)) {
            Assert-GeneratedPathAvailable $metadataPath
            Add-RecoveryFile $metadataPath
        }
        Add-RecoveryFile $autoNote
        Set-Content -LiteralPath (Join-Path $root 'VERSION') -Value $versionPlan.version -Encoding UTF8
        $autoNotePath = Join-Path $root $autoNote
        if (-not (Test-Path -LiteralPath $autoNotePath)) {
            $chineseHeading = ([char[]]@(0x4E2D, 0x6587) -join '')
            $chineseBody = ([char[]]@(0x5DF2, 0x9A8C, 0x8BC1, 0x7684, 0x81EA, 0x52A8, 0x8FED, 0x4EE3, 0x8FC7, 0x7A0B, 0x3002) -join '')
            @("# v$($versionPlan.version)", '', '## English', '', "Verified automatic $ChangeClass iteration.", '', "## Chinese / $chineseHeading", '', $chineseBody) | Set-Content -LiteralPath $autoNotePath -Encoding UTF8
        }
        $selected = @($selected + 'VERSION' + $autoNote | Sort-Object -Unique)
        & (Join-Path $root 'skills\codex-git-operations\scripts\Update-ExperienceChangelog.ps1') -RepositoryRoot $root -Version $versionPlan.version -ChangedPaths $selected -ChangeClass $ChangeClass -Apply | Out-Null
        $selected = @($selected + 'CHANGELOG.md' | Sort-Object -Unique)
    }
    if (-not $SkipCompleteIteration) {
        Assert-GeneratedPathAvailable 'docs/ITERATION-STATUS.md'
        Add-RecoveryFile 'docs/ITERATION-STATUS.md'
        $syncScript = Join-Path $root 'scripts\Sync-IterationDocumentation.ps1'
        & $syncScript -RepositoryRoot $root -ChangedPaths $selected -Apply | Out-Null
        $selected = @($selected + 'docs/ITERATION-STATUS.md' | Sort-Object -Unique)
    }
    $presentationVersion = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -Encoding UTF8).Trim()
    $presentationPath = "docs/readme-presentation-audits/$($series.prefix)v$presentationVersion.json"
    Assert-GeneratedPathAvailable $presentationPath
    Add-RecoveryFile $presentationPath
    $presentationAudit = & (Join-Path $root 'skills\codex-git-operations\scripts\New-GlobalReadmePresentationAudit.ps1') -RepositoryRoot $root -Version $presentationVersion -ChangedPaths $selected -Apply | ConvertFrom-Json
    if ($presentationAudit.required) {
        $selected = @($selected + $presentationAudit.generated_path | Sort-Object -Unique)
    }
    $terminologyAdmission = & (Join-Path $root 'skills\codex-architecture-iteration\scripts\Invoke-AgentTerminologyAdmissionGate.ps1') -ProjectRoot $root -IngressClass mixed -SourceOperation 'verified-private-commit-generated-metadata' -EvidencePath $selected -Apply | ConvertFrom-Json
    if ($terminologyAdmission.status -ne 'passed' -or -not $terminologyAdmission.all_current_artifacts_terminology_admitted) {
        throw "Generated publication metadata did not pass terminology admission: $($terminologyAdmission | ConvertTo-Json -Compress -Depth 6)"
    }
}
$hasImplementation = @($selected | Where-Object { $_ -match '^(skills/|scripts/|config/|codex-provider-switch/|module-registry\.json$)' }).Count -gt 0
$hasDocs = @($selected | Where-Object { $_ -eq 'README.md' -or $_ -match '^(docs/|CHANGELOG\.md$)' }).Count -gt 0
$hasVersion = $selected -contains 'VERSION'
$classification = if ($hasImplementation) { 'minor' } elseif ($hasDocs) { 'patch' } else { 'none' }
$originUrl = (& git -C $root remote get-url origin).Trim()
if (-not $originUrl) { throw 'The private origin remote is missing.' }
$repoMatch = [regex]::Match($originUrl, 'github\.com[:/](?<repo>[^/]+/[^/.]+)')
$githubCommand = Join-Path $PSScriptRoot 'Invoke-GitHubNetworkCommand.ps1'
$privateConfirmed = $false
$privacyReason = 'GitHub CLI or GitHub remote identity is unavailable.'
if ($repoMatch.Success -and (Get-Command gh -ErrorAction SilentlyContinue)) {
    try { $privateConfirmed = ((& $githubCommand -RepositoryRoot $root -ForceProxy:$ForceProxy -Tool gh repo view $repoMatch.Groups['repo'].Value --json isPrivate --jq .isPrivate 2>$null).Trim() -eq 'true'); $privacyReason = if ($privateConfirmed) { 'GitHub CLI confirmed origin is private.' } else { 'GitHub CLI did not confirm origin as private.' } } catch { $privacyReason = 'GitHub CLI could not verify origin visibility.' }
}
$currentVersion = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -Encoding UTF8).Trim()
$hasReleaseNote = $selected -ccontains "docs/release-notes/$($series.prefix)v$currentVersion.md"
$heading = [regex]::Escape($currentVersion + $series.heading)
$changelogReady = (Test-Path -LiteralPath (Join-Path $root 'CHANGELOG.md')) -and
    ((Get-Content -LiteralPath (Join-Path $root 'CHANGELOG.md') -Raw -Encoding UTF8) -cmatch "(?m)^##\s+$heading(?=\s|$)")
$iterationStatusReady = Test-Path -LiteralPath (Join-Path $root 'docs\ITERATION-STATUS.md')
$metadataReady = $changelogReady -and $hasDocs -and ((-not $hasImplementation) -or $iterationStatusReady) -and ((-not $hasVersion) -or $hasReleaseNote)
$eligible = $classification -ne 'none' -and $metadataReady -and $privateConfirmed
$plan = [ordered]@{ repository_root = $root; branch = (& git -C $root branch --show-current).Trim(); origin = $originUrl; selected_paths = $selected; classification = $classification; recommended_semver_bump = $classification; private_origin_confirmed = $privateConfirmed; privacy_reason = $privacyReason; metadata_ready = $metadataReady; eligible = $eligible; decision = if ($eligible) { 'eligible-for-private-commit' } else { 'needs-human-or-metadata-completion' } }
if (-not $Apply) { $plan | ConvertTo-Json -Depth 5; exit 0 }
if (-not $eligible) { throw ($plan | ConvertTo-Json -Depth 5) }
if (-not $Message) { $Message = "chore: verified $classification architecture update" }

function Get-PathSetSha256([string[]]$Values) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($Values | Sort-Object) -join "`n")
        return (([BitConverter]::ToString($sha.ComputeHash($bytes))) -replace '-', '').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

function Get-StagedPublicationPaths {
    $output = @(& git -C $root -c core.quotePath=false diff --cached --name-only)
    if ($LASTEXITCODE -ne 0) { throw 'Could not read staged publication paths.' }
    return @($output | Where-Object { $_ } | Sort-Object -Unique)
}

function Test-CurrentCompleteIterationProof([string]$ExpectedHash, [string]$ExpectedTree) {
    $globalProofPath = Join-Path $root '.codex\project\global-experience-iteration.json'
    $isolatedProofPath = Join-Path $root '.codex\project\isolated-global-iteration.json'
    if (-not (Test-Path -LiteralPath $globalProofPath) -or -not (Test-Path -LiteralPath $isolatedProofPath)) { return $false }
    $proofHead = (& git -C $root rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $proofHead -ne $head) { return $false }
    try {
        $globalProof = Get-Content -LiteralPath $globalProofPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $isolatedProof = Get-Content -LiteralPath $isolatedProofPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return $false
    }
    if ($globalProof.result -ne 'passed' -or $globalProof.mode -ne 'complete-replacement') { return $false }
    if (-not $globalProof.staged -or $globalProof.head_at_start -ne $proofHead -or $globalProof.staged_paths_sha256 -ne $ExpectedHash -or $globalProof.staged_tree -ne $ExpectedTree) { return $false }
    if ($isolatedProof.result -ne 'completed' -or -not $isolatedProof.validated -or -not $isolatedProof.replaced -or -not $isolatedProof.post_replacement_validated -or -not $isolatedProof.lifecycle_written_back -or -not $isolatedProof.rollback_ready) { return $false }
    return $true
}

function Write-PublicationEnvelope([string[]]$StagedPaths, [string]$Hash, [string]$Tree, [bool]$ReusedProof) {
    $version = (Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw -Encoding UTF8).Trim()
    $releaseNote = "docs/release-notes/$($series.prefix)v$version.md"
    $auditPath = "docs/readme-presentation-audits/$($series.prefix)v$version.json"
    $envelope = [ordered]@{
        schema_version = 1
        head = $head
        branch = (& git -C $root branch --show-current).Trim()
        staged_paths_sha256 = $Hash
        staged_tree = $Tree
        staged_paths = $StagedPaths
        version = $version
        release_note = if ($StagedPaths -contains $releaseNote) { $releaseNote } else { $null }
        presentation_audit = if ($StagedPaths -contains $auditPath) { $auditPath } else { $null }
        privacy_boundary = [ordered]@{
            publication_surface = 'staged-git-paths-only'
            local_state_excluded = @('.codex','.git','.runtime','.validation-codex-home','.sandbox-secrets','private-skill-config','auth.json','*.dpapi','.env*')
            scan_rule = 'Publication metadata scans staged publishable files and consumes redacted local lifecycle proofs.'
        }
        complete_iteration_proof_reused = $ReusedProof
        complete_iteration_required_on_miss = $true
        created_at = [DateTime]::UtcNow.ToString('o')
        result = 'publication-envelope-ready'
    }
    $envelopePath = Join-Path $root '.codex\project\publication-envelope.json'
    [IO.File]::WriteAllText($envelopePath, ($envelope | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))
    return $envelope
}

$selected = @($selected | Sort-Object -Unique)
$lockRepair = Join-Path $PSScriptRoot 'Repair-CodexGitIndexLock.ps1'
$lockResult = & $lockRepair -RepositoryRoot $root -Apply | ConvertFrom-Json
if ($lockResult.result -eq 'lock-retained') {
    throw "Git commit staging is blocked by index lock: $($lockResult.retained_reason)."
}
$runRoot = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -Create
$attemptId = [guid]::NewGuid().ToString('N')
$publicationIndex = Join-Path $runRoot "codex-git-index-$attemptId"
$pathspecFile = Join-Path $runRoot "codex-git-pathspec-$attemptId"
[IO.File]::WriteAllText($pathspecFile, (($selected -join [char]0) + [char]0), [Text.UTF8Encoding]::new($false))
$env:GIT_INDEX_FILE = $publicationIndex
& git -C $root read-tree $head
if ($LASTEXITCODE -ne 0) { throw 'Could not seed the publication index from HEAD.' }

function Stage-PublicationPaths {
    & git --literal-pathspecs -C $root add --pathspec-from-file=$pathspecFile --pathspec-file-nul
    if ($LASTEXITCODE -ne 0) { throw 'Git staging failed for the selected paths.' }
}
function Get-PublicationTree {
    $tree = ([string](& git -C $root write-tree)).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $tree) { throw 'Could not identify the publication index tree.' }
    return $tree
}

Stage-PublicationPaths
$stagedPublicationPaths = @(Get-StagedPublicationPaths)
if ($stagedPublicationPaths.Count -eq 0) { throw 'No selected paths differ from HEAD.' }
$publishedOutsideSelection = @($stagedPublicationPaths | Where-Object { $_ -notin $selected })
if ($publishedOutsideSelection.Count -gt 0) {
    throw "Publication index contains unselected paths: $($publishedOutsideSelection -join ', ')."
}
$plan['selected_paths'] = $stagedPublicationPaths
$stagedPublicationHash = Get-PathSetSha256 $stagedPublicationPaths
$stagedTree = Get-PublicationTree
$textEncodingPreflight = Join-Path $root 'scripts\Test-RepositoryTextEncoding.ps1'
if (Test-Path -LiteralPath $textEncodingPreflight -PathType Leaf) {
    & $textEncodingPreflight -RepositoryRoot $root -IncludeAgentRuntimeState | Out-Null
}
$reusedCompleteProof = Test-CurrentCompleteIterationProof -ExpectedHash $stagedPublicationHash -ExpectedTree $stagedTree
if (-not $reusedCompleteProof) {
    if ($SkipCompleteIteration) { throw 'SkipCompleteIteration requires current complete proof for HEAD and the publication tree.' }
    if ($outsideSelected.Count -gt 0) {
        throw 'A complete replacement requires a dedicated worktree for a mixed worktree publication scope. Obtain current scoped proof before retrying.'
    }
    # Pass the scoped index explicitly so nested repositories keep their own index.
    $env:GIT_INDEX_FILE = $originalIndex
    & (Join-Path $root 'scripts\Invoke-CompleteGlobalExperienceIteration.ps1') -RepositoryRoot $root -Staged -StagedIndexPath $publicationIndex -Apply | Out-Null
    $env:GIT_INDEX_FILE = $publicationIndex
    Stage-PublicationPaths
    if ((Get-PublicationTree) -ne $stagedTree -or -not (Test-CurrentCompleteIterationProof -ExpectedHash $stagedPublicationHash -ExpectedTree $stagedTree)) {
        throw 'Complete replacement did not prove the current publication tree.'
    }
}
foreach ($receiptPath in @('.codex/project/publication-envelope.json', '.codex/project/git-iteration-gate.json')) {
    Add-RecoveryFile $receiptPath
}
$publicationEnvelope = Write-PublicationEnvelope -StagedPaths $stagedPublicationPaths -Hash $stagedPublicationHash -Tree $stagedTree -ReusedProof $reusedCompleteProof
$plan['complete_iteration_proof_reused'] = $reusedCompleteProof
$plan['publication_envelope'] = $publicationEnvelope
& (Join-Path $root 'scripts\Test-ExperienceIterationGate.ps1') -RepositoryRoot $root -Staged -Apply | Out-Null
& (Join-Path $root 'scripts\Test-GitPublicationMetadata.ps1') -RepositoryRoot $root -Staged | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Publication metadata validation failed.' }
if ((& git -C $root rev-parse HEAD).Trim() -ne $head -or (Get-PublicationTree) -ne $stagedTree) {
    throw 'HEAD or the publication tree changed after validation.'
}
& git -C $root commit -m $Message | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Git commit failed.' }
$commitCreated = $true
$commit = (& git -C $root rev-parse HEAD).Trim()
$env:GIT_INDEX_FILE = $originalIndex
if ((& git -C $root rev-parse "$commit^{tree}").Trim() -ne $stagedTree -or
    (& git -C $root rev-parse "$commit^").Trim() -ne $head) {
    throw "Commit $commit differs from the validated parent or tree."
}
& git --literal-pathspecs -C $root reset -q $commit --pathspec-from-file=$pathspecFile --pathspec-file-nul
if ($LASTEXITCODE -ne 0) { throw "Commit $commit exists, but selected index entries could not be reconciled." }
if (-not $CommitOnly) {
    & $githubCommand -RepositoryRoot $root -ForceProxy:$ForceProxy -Tool git -C $root push origin HEAD | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Commit $commit exists, but the private push failed." }
}
$statusRefresh = if ($outsideSelected.Count -eq 0) {
    & (Join-Path $PSScriptRoot 'Repair-CodexGitStatusNoise.ps1') -RepositoryRoot $root -Apply | ConvertFrom-Json
} else {
    [ordered]@{ result = 'real-changes-retained'; scoped_status_refresh_skipped = $true }
}
& git -C $root config codex.route.repo-root $root
& git -C $root config codex.route.branch $plan.branch
& git -C $root config codex.last.commit $commit
& git -C $root config codex.last.version ((Get-Content -LiteralPath (Join-Path $root 'VERSION') -Raw).Trim())
& git -C $root config codex.last.recorded-at ([DateTime]::UtcNow.ToString('o'))
$plan['commit'] = $commit
$plan['status_refresh'] = $statusRefresh
$releaseScript = Join-Path $root 'skills\codex-runtime-environments\scripts\Invoke-DataLifecycleCleanup.ps1'
if (-not (Test-Path -LiteralPath $releaseScript -PathType Leaf)) {
    $releaseScript = Join-Path $root 'skills\codex-runtime-environments\scripts\Invoke-ScriptResourceRelease.ps1'
}
$resourceCleanup = $null
if (Test-Path -LiteralPath $releaseScript -PathType Leaf) {
    try {
        $resourceCleanup = & $releaseScript -RepositoryRoot $root -TmpRetentionHours 1 -Apply | ConvertFrom-Json
    } catch {
        $resourceCleanup = [ordered]@{ result = 'failed'; error = $_.Exception.Message }
    }
}
$plan['resource_cleanup'] = $resourceCleanup
$plan['decision'] = if ($CommitOnly) { 'committed-locally-no-push' } else { 'committed-and-pushed-private-origin' }
$plan | ConvertTo-Json -Depth 5
}
catch {
    $originalFailure = $_
    if ($Apply -and -not $commitCreated) {
        $env:GIT_INDEX_FILE = $originalIndex
        try {
            Restore-RecoveryFiles
        }
        catch {
            throw "Private commit failed and pre-commit metadata recovery also failed. Original: $($originalFailure.Exception.Message) Recovery: $($_.Exception.Message)"
        }
    }
    throw $originalFailure
}
finally {
    $env:GIT_INDEX_FILE = $originalIndex
    foreach ($temporaryPath in @($publicationIndex, $pathspecFile)) {
        if ($temporaryPath -and [IO.File]::Exists($temporaryPath)) { [IO.File]::Delete($temporaryPath) }
    }
}
