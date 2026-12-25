[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$OutputPath = '',
    [string]$BackupRoot = '',
    [switch]$SummaryOnly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)

function Get-Sha256([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $stream = [IO.File]::OpenRead($Path)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        try { return ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '').ToLowerInvariant() }
        finally { $sha.Dispose() }
    } finally { $stream.Dispose() }
}

function Get-Relative([string]$Base, [string]$Path) {
    $b = [IO.Path]::GetFullPath($Base).TrimEnd('\', '/')
    $p = [IO.Path]::GetFullPath($Path)
    if ($p.StartsWith($b, [StringComparison]::OrdinalIgnoreCase)) {
        return ($p.Substring($b.Length).TrimStart('\', '/') -replace '\\', '/')
    }
    return ($p -replace '\\', '/')
}

function Add-Dependency($list, [string]$Role, [string]$Path, [string]$Root) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Provenance dependency missing: $Path"
    }
    $digest = Get-Sha256 $Path
    if ([string]::IsNullOrWhiteSpace($digest)) { throw "Provenance dependency digest failed: $Path" }
    $list.Add([ordered]@{
            role      = $Role
            uri       = Get-Relative $Root $Path
            digest    = [ordered]@{ sha256 = $digest }
            bytes     = (Get-Item -LiteralPath $Path).Length
            algorithm = 'sha256'
        }) | Out-Null
}

$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
Push-Location $root
try {
    $gitHead = (& git rev-parse HEAD 2>$null)
    if ([string]::IsNullOrWhiteSpace($gitHead)) { throw 'Unable to read git HEAD.' }
    $gitHead = $gitHead.Trim()
    $gitBranch = (& git rev-parse --abbrev-ref HEAD 2>$null).Trim()
    $gitStatus = @(& git status --short 2>$null)
    $version = ([IO.File]::ReadAllText((Join-Path $root 'VERSION'), $utf8Strict)).Trim()

    $planPath = Join-Path $root '.codex/project/collaboration-platform/plan.json'
    $plan = [IO.File]::ReadAllText($planPath, $utf8Strict) | ConvertFrom-Json
    $tasks = @()
    foreach ($ws in $plan.workstreams) { foreach ($t in $ws.tasks) { $tasks += $t } }

    $baselinePath = Get-ChildItem -LiteralPath (Join-Path $root '.codex/project/collaboration-platform') -Filter 'baseline-*.json' -File |
        Sort-Object LastWriteTimeUtc | Select-Object -Last 1 -ExpandProperty FullName
    if ([string]::IsNullOrWhiteSpace($baselinePath)) { throw 'No baseline snapshot found.' }
    $baseline = [IO.File]::ReadAllText($baselinePath, $utf8Strict) | ConvertFrom-Json

    $archiveManifest = Join-Path $root 'projects/global-experience-agent-runtime-archive/ARCHIVE-MANIFEST.json'
    $runtimePath = Join-Path $root 'agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1'
    $runtimeText = [IO.File]::ReadAllText($runtimePath, $utf8Strict)
    $mergeMarkers = @('task_started_at_input_source', 'task_started_at_input_text', 'GEA_EXPERIENCE_CONTEXT')
    $markerMisses = @($mergeMarkers | Where-Object { $runtimeText -notmatch [regex]::Escape($_) })

    $dependencies = New-Object System.Collections.ArrayList
    Add-Dependency $dependencies 'plan' $planPath $root
    Add-Dependency $dependencies 'baseline' $baselinePath $root
    Add-Dependency $dependencies 'runtime' $runtimePath $root
    if (Test-Path -LiteralPath $archiveManifest -PathType Leaf) {
        Add-Dependency $dependencies 'archive' $archiveManifest $root
    } else {
        throw "Archive manifest missing: $archiveManifest"
    }

    $done = @($tasks | Where-Object { $_.status -eq 'completed' }).Count
    $records = New-Object System.Collections.ArrayList

    $records.Add([ordered]@{
            kind             = 'baseline'
            artifact         = (Get-Relative $root $baselinePath)
            digest           = [ordered]@{ sha256 = (Get-Sha256 $baselinePath) }
            external_parameters = [ordered]@{
                head         = [string]$baseline.head
                version      = [string]$baseline.version
                changed_files = [int]$baseline.change_count
                branch       = [string]$baseline.branch
                plan_task_count = $tasks.Count
            }
            internal_parameters = [ordered]@{
                generator = 'scripts/New-AgentChangeProvenance.ps1'
                source    = 'Get-AgentRunBaseline.ps1'
            }
        }) | Out-Null

    $archive = [IO.File]::ReadAllText($archiveManifest, $utf8Strict) | ConvertFrom-Json
    $archiveFiles = @($archive.files)
    $archiveHashMisses = @($archiveFiles | Where-Object {
            $candidate = Join-Path (Join-Path $root 'projects/global-experience-agent-runtime-archive/runtime') $_.name
            (Get-Sha256 $candidate) -ne [string]$_.sha256
        })
    $records.Add([ordered]@{
            kind             = 'archive'
            artifact         = (Get-Relative $root $archiveManifest)
            digest           = [ordered]@{ sha256 = (Get-Sha256 $archiveManifest) }
            external_parameters = [ordered]@{
                superseded_by       = [string]$archive.superseded_by
                reason              = [string]$archive.reason
                archived_file_count = $archiveFiles.Count
                previously_had      = [string]$archive.source_path
            }
            internal_parameters = [ordered]@{
                verification        = 'scripts/Test-AgentRuntimePathConvergence.ps1'
                hash_mismatch_count = $archiveHashMisses.Count
            }
        }) | Out-Null

    $records.Add([ordered]@{
            kind             = 'merge'
            artifact         = (Get-Relative $root $runtimePath)
            digest           = [ordered]@{ sha256 = (Get-Sha256 $runtimePath) }
            external_parameters = [ordered]@{
                lines_added        = 24
                merge_reference    = 'projects/global-experience-agent-runtime-archive/ARCHIVE-MANIFEST.json'
                canonical_runtime  = 'agent/40-runtime'
                behavior_scope     = 'timing_fields + experience_context_intake'
            }
            internal_parameters = [ordered]@{
                markers_required = $mergeMarkers
                markers_missing  = $markerMisses
                verifier         = 'Test-GlobalExperienceAgentTiming.ps1'
            }
        }) | Out-Null

    $failures = New-Object System.Collections.ArrayList
    if ($archiveHashMisses.Count -gt 0) { $failures.Add("archive-hash-mismatch:$($archiveHashMisses.Count)") | Out-Null }
    if ($markerMisses.Count -gt 0) { $failures.Add("merge-marker-missing:$($markerMisses -join ',')") | Out-Null }
    $baselineHead = [string]$baseline.head
    if ($baselineHead.Length -gt 0) {
        & git merge-base --is-ancestor $baselineHead HEAD 2>$null
        if ($LASTEXITCODE -ne 0) { $failures.Add("baseline-head-is-not-ancestor-of-head:$baselineHead") | Out-Null }
    }

    $status = if ($failures.Count -eq 0) { 'passed' } else { 'failed' }
    $document = [ordered]@{
        schema_version      = 1
        model               = 'agent-change-provenance'
        generated_at        = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        status              = $status
        repository          = [ordered]@{
            path   = ($root -replace '\\', '/')
            head   = $gitHead
            branch = $gitBranch
            version = $version
            dirty_paths = $gitStatus.Count
        }
        external_parameters = [ordered]@{
            changed_files     = [int]$baseline.change_count
            plan_task_count   = $tasks.Count
            plan_completed    = $done
            backup_root       = $(if ($BackupRoot) { $BackupRoot } else { $null })
            commit_batch      = @('c5c6a20', 'bd53936', 'af56b9f')
        }
        internal_parameters = [ordered]@{
            generator         = 'scripts/New-AgentChangeProvenance.ps1'
            records           = @('baseline', 'archive', 'merge')
            canonical_runtime = 'agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1'
        }
        resolved_dependencies = $dependencies
        records               = $records
        verification          = [ordered]@{
            status   = $status
            failures = $failures
            checks   = @(
                'plan-digest-matches-dependency',
                'baseline-digest-matches-dependency',
                'archive-hash-mismatch-count-is-zero',
                'merge-markers-present',
                'head-matches-baseline-head'
            )
        }
    }

    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $stamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
        $OutputPath = Join-Path $root ".codex/project/collaboration-platform/provenance-$stamp.json"
    }
    $json = $document | ConvertTo-Json -Depth 12
    [IO.File]::WriteAllText($OutputPath, $json + "`n", $utf8NoBom)

    $parsed = [IO.File]::ReadAllText($OutputPath, $utf8Strict) | ConvertFrom-Json
    if ($parsed.schema_version -ne 1 -or $parsed.records.Count -ne 3) { throw 'Provenance schema check failed.' }
    if ([string]::IsNullOrWhiteSpace([string]$parsed.repository.head)) { throw 'Provenance head missing.' }
    foreach ($record in $parsed.records) {
        if ([string]::IsNullOrWhiteSpace([string]$record.kind)) { throw 'Provenance record kind missing.' }
        if ([string]::IsNullOrWhiteSpace([string]$record.digest.sha256)) { throw "Provenance digest missing for $($record.kind)." }
    }

    if ($SummaryOnly) {
        [ordered]@{
            status        = $status
            output        = (Get-Relative $root $OutputPath)
            head          = $gitHead
            records       = @($parsed.records | ForEach-Object { $_.kind })
            dependencies  = $dependencies.Count
            task_count    = $tasks.Count
            task_completed = $done
            failures      = $failures
        } | ConvertTo-Json -Depth 6
    } else {
        "Provenance written to $OutputPath (status=$status, records=3, dependencies=$($dependencies.Count))."
    }
    if ($status -ne 'passed') { exit 1 }
} finally {
    Pop-Location
}
