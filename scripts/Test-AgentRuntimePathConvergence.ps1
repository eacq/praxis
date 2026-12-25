[CmdletBinding()]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$stalePattern = 'global-experience-agent-runtime-next'
$scannedRoots = @('config', 'agent', 'scripts')
$allowIn = @(
    'scripts\Test-AgentRuntimePathConvergence.ps1'
)
$findings = New-Object System.Collections.Generic.List[object]
$scannedFiles = 0
foreach ($relative in $scannedRoots) {
    $directory = Join-Path $root $relative
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $directory -Recurse -File -Include *.json,*.ps1,*.psm1,*.md) {
        $scannedFiles++
        if ($file.FullName.Replace($root + '\', '') -in $allowIn) { continue }
        $matches = @(Select-String -LiteralPath $file.FullName -Pattern $stalePattern -SimpleMatch -ErrorAction SilentlyContinue)
        foreach ($match in $matches) {
            $findings.Add([pscustomobject][ordered]@{
                path = $file.FullName.Replace($root + '\', '')
                line = [int]$match.LineNumber
                text = ([string]$match.Line).Trim()
            })
        }
    }
}
if ($findings.Count -gt 0) {
    $finding = @($findings | Select-Object -First 5 | ForEach-Object { "$($_.path):$($_.line)" }) -join '; '
    throw "Stale retired runtime path references remain in governed surfaces: $finding"
}

$canonicalRuntime = Join-Path $root 'agent\40-runtime\Invoke-GlobalExperienceAgentRuntime.ps1'
if (-not (Test-Path -LiteralPath $canonicalRuntime -PathType Leaf)) { throw 'Canonical Agent runtime entry is missing.' }
$runtimeText = [IO.File]::ReadAllText($canonicalRuntime, [Text.UTF8Encoding]::new($true))
foreach ($marker in @('task_started_at_input_source', 'task_started_at_input_text', 'GEA_EXPERIENCE_CONTEXT')) {
    if (-not $runtimeText.Contains($marker)) { throw "Canonical runtime entry lost a reconciled capability: $marker" }
}

$archiveName = 'projects\global-experience-agent-runtime-archive'
$archiveRoot = Join-Path $root $archiveName
$archiveSource = 'checkout'
# A distributable snapshot does not include a second copy of the retired runtime.
# Once a local archive exists, an incomplete or corrupt copy must fail in place.
if (-not (Test-Path -LiteralPath $archiveRoot) -and $env:CODEX_VALIDATION_RUNTIME_ROOT) {
    $archiveRoot = Join-Path (Resolve-Path -LiteralPath $env:CODEX_VALIDATION_RUNTIME_ROOT).Path $archiveName
    $archiveSource = 'validation-runtime'
}
$manifestPath = Join-Path $archiveRoot 'ARCHIVE-MANIFEST.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Retired runtime archive manifest is missing.' }
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($manifest.superseded_by -ne 'agent/40-runtime') { throw 'Retired runtime archive does not point at the canonical runtime.' }
$verified = 0
$archiveFiles = @{}
$archivedRuntimeRoot = Join-Path $archiveRoot 'runtime'
if ($manifest.files -isnot [array] -or -not $manifest.files.Count) { throw 'Retired runtime archive manifest has no files.' }
foreach ($entry in @($manifest.files)) {
    $name = [string]$entry.name
    if ([string]::IsNullOrWhiteSpace($name) -or $name -in @('.', '..') -or $name -match '[/\\:*?<>|"]' -or
        $archiveFiles.ContainsKey($name) -or [string]$entry.sha256 -notmatch '\A[0-9a-f]{64}\z') {
        throw 'Invalid or repeated runtime archive entry.'
    }
    $archiveFiles[$name] = $true
    $archived = Join-Path $archivedRuntimeRoot $name
    if (-not (Test-Path -LiteralPath $archived -PathType Leaf)) { throw "Archived runtime file is missing: $($entry.name)" }
    $hash = (Get-FileHash -LiteralPath $archived -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($hash -ne [string]$entry.sha256) { throw "Archived runtime file hash mismatch: $($entry.name)" }
    $verified++
}

$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
$workspacePolicy = Get-Content -LiteralPath (Join-Path $root 'config\agent-collaboration-workspace-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$snapshotSources = @($workspacePolicy.verification.runtime_source_snapshot, $workspacePolicy.verification.workspace_projection, $workspacePolicy.verification.attempt_queue_slice)
foreach ($source in $snapshotSources) {
    if ([string]::IsNullOrWhiteSpace([string]$source)) { throw 'Workspace policy verification sources are incomplete.' }
    if (-not (Test-Path -LiteralPath (Join-Path $root ([string]$source -replace '/', '\')) -PathType Leaf)) { throw "Workspace policy verification source does not resolve: $source" }
}

[pscustomobject][ordered]@{
    status = 'passed'
    model = 'agent-runtime-path-convergence'
    scanned_files = $scannedFiles
    stale_references = 0
    canonical_runtime = 'agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1'
    reconciled_capabilities = 3
    archive_source = $archiveSource
    archived_files_verified = $verified
    projector = $projector.Replace($root + '\', '')
} | ConvertTo-Json -Depth 4
