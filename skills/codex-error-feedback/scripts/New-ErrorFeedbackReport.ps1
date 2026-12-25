[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$Module = 'unrouted',
    [string]$Component = 'unspecified',
    [string]$CodeLocation = '',
    [string]$CodeFile = '',
    [int]$StartLine = 0,
    [int]$EndLine = 0,
    [string]$CodeExcerpt = '',
    [string]$Symptom,
    [string]$UserReport = '',
    [string]$UserReportFile = '',
    [string]$ExpectedResult = '',
    [string]$ActualResult = '',
    [string]$Features = '',
    [string]$SuspectedCauses = '',
    [string]$PossibleOutcomes = '',
    [string]$Solutions = '',
    [string]$Verification = '',
    [ValidateSet('info','low','medium','high','critical')]
    [string]$Severity = 'medium',
    [ValidateSet('low','medium','high')]
    [string]$Confidence = 'medium',
    [ValidateSet('observed','triaged','fixed','verified','candidate')]
    [string]$Status = 'observed',
    [string]$Trigger = '',
    [string]$OriginProjectRoot = '',
    [string]$OriginProjectName = '',
    [string]$OriginWorkflow = '',
    [string[]]$GlobalExperienceFunctions = @(),
    [ValidateSet('none','suspected','partial','primary','verified')]
    [string]$ExperienceSystemCausality = 'none',
    [string]$ArchitectureRoot = '',
    [switch]$MirrorToGlobalExperienceSystem,
    [string]$RepairAttempt = '',
    [string]$RepairResult = '',
    [ValidateSet('not-run','failed','inconclusive','partial','succeeded-unverified','verified')]
    [string]$RepairOutcome = 'not-run',
    [string]$RepairFailureReason = '',
    [string]$ReportDirectory = '',
    [string]$ReusableLesson = '',
    [switch]$UpdateExperienceCandidates,
    [switch]$DisableRepeatDetection,
    [string]$ExecutionEvidenceJson = '',
    [string]$OriginalCommand = '',
    [string]$WorkingDirectory = '',
    [int]$NativeExitCode = -1,
    [string]$PowerShellStatus = '',
    [string]$StdOut = '',
    [string]$StdErr = '',
    [string]$FailureClass = '',
    [string]$RootCause = '',
    [string]$RepairAction = '',
    [string]$OriginalCommandReplay = '',
    [string]$DirectRegression = '',
    [string]$RollbackStatus = '',
    [string]$ArchitectureReviewStatus = '',
    [bool]$IndependentRepair = $true,
    [switch]$ArchitectureReviewApproved,
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$WorkItemId = '',
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$AttemptId = ''
)

$ErrorActionPreference = 'Stop'
$utf8Boundary = Join-Path $PSScriptRoot '..\..\..\scripts\Initialize-CodexUtf8Boundary.ps1'
if (Test-Path -LiteralPath $utf8Boundary -PathType Leaf) { & $utf8Boundary | Out-Null }
. (Join-Path $PSScriptRoot 'ErrorFeedbackClassification.ps1')

if ($AttemptId -and -not $WorkItemId) { throw 'An attempt needs its work item.' }
$taskLink = if ($WorkItemId) {
    [ordered]@{
        work_item_ref = Get-ErrorFeedbackHash $WorkItemId 64
        attempt_ref = if ($AttemptId) { Get-ErrorFeedbackHash "$WorkItemId|$AttemptId" 64 } else { $null }
    }
} else { $null }

if ($UserReportFile) {
    if (-not (Test-Path -LiteralPath $UserReportFile -PathType Leaf)) { throw "User report file not found: $UserReportFile" }
    $UserReport = Get-Content -LiteralPath $UserReportFile -Raw -Encoding UTF8
}

function Get-SafeFileName([string]$Value) {
    $name = ($Value -replace '[^\p{L}\p{Nd}\._-]+', '-').Trim([char[]]'-.')
    if (-not $name) { return 'error-feedback' }
    if ($name.Length -gt 80) { return $name.Substring(0, 80).Trim([char[]]'-.') }
    return $name
}

function Redact-Text([string]$Text) {
    if (-not $Text) { return '' }
    $redacted = $Text
    $redacted = [regex]::Replace($redacted, '(?i)(api[_-]?key|token|secret|password|cookie|authorization)\s*[:=]\s*["'']?[^"''\s]+', '$1=[REDACTED]')
    $redacted = [regex]::Replace($redacted, 'sk-[A-Za-z0-9_\-]{12,}', '[REDACTED_OPENAI_KEY]')
    $redacted = [regex]::Replace($redacted, '(?i)bearer\s+[A-Za-z0-9._\-]+', 'Bearer [REDACTED]')
    return $redacted
}

function Get-ExecutionEvidence([object]$ExistingEvidence = $null, [string]$FallbackRoot = '') {
    $evidence = [ordered]@{}
    if ($ExistingEvidence) {
        foreach ($property in $ExistingEvidence.PSObject.Properties) { $evidence[$property.Name] = $property.Value }
    }
    if ($ExecutionEvidenceJson) {
        try { $incoming = $ExecutionEvidenceJson | ConvertFrom-Json } catch { throw "ExecutionEvidenceJson is not valid JSON: $($_.Exception.Message)" }
        if ($incoming -is [System.Array]) { throw 'ExecutionEvidenceJson must contain one JSON object.' }
        foreach ($property in $incoming.PSObject.Properties) { $evidence[$property.Name] = $property.Value }
    }
    $effectiveWorkingDirectory = if ($WorkingDirectory) { $WorkingDirectory } elseif ($evidence.Contains('working_directory')) { [string]$evidence['working_directory'] } elseif ($FallbackRoot) { $FallbackRoot } else { (Get-Location).Path }
    $evidence['original_command'] = if ($OriginalCommand) { $OriginalCommand } elseif ($evidence.Contains('original_command')) { [string]$evidence['original_command'] } else { '' }
    $evidence['working_directory'] = $effectiveWorkingDirectory
    $evidence['native_exit_code'] = if ($NativeExitCode -ne -1) { $NativeExitCode } elseif ($evidence.Contains('native_exit_code')) { $evidence['native_exit_code'] } else { $null }
    $evidence['powershell_status'] = if ($PowerShellStatus) { $PowerShellStatus } elseif ($evidence.Contains('powershell_status')) { [string]$evidence['powershell_status'] } else { 'not-captured' }
    $evidence['stdout'] = if ($StdOut) { $StdOut } elseif ($evidence.Contains('stdout')) { [string]$evidence['stdout'] } else { '' }
    $evidence['stderr'] = if ($StdErr) { $StdErr } elseif ($evidence.Contains('stderr')) { [string]$evidence['stderr'] } else { '' }
    $evidence['failure_class'] = if ($FailureClass) { $FailureClass } elseif ($evidence.Contains('failure_class')) { [string]$evidence['failure_class'] } else { '' }
    $evidence['root_cause'] = if ($RootCause) { $RootCause } elseif ($evidence.Contains('root_cause')) { [string]$evidence['root_cause'] } elseif ($SuspectedCauses) { $SuspectedCauses } else { '' }
    $evidence['repair_action'] = if ($RepairAction) { $RepairAction } elseif ($evidence.Contains('repair_action')) { [string]$evidence['repair_action'] } elseif ($Solutions) { $Solutions } else { '' }
    $evidence['original_command_replay'] = if ($OriginalCommandReplay) { $OriginalCommandReplay } elseif ($evidence.Contains('original_command_replay')) { [string]$evidence['original_command_replay'] } else { 'not-run' }
    $evidence['direct_regression'] = if ($DirectRegression) { $DirectRegression } elseif ($evidence.Contains('direct_regression')) { [string]$evidence['direct_regression'] } else { 'not-run' }
    $evidence['rollback_status'] = if ($RollbackStatus) { $RollbackStatus } elseif ($evidence.Contains('rollback_status')) { [string]$evidence['rollback_status'] } else { 'not-run' }
    $evidence['architecture_review_status'] = if ($ArchitectureReviewStatus) { $ArchitectureReviewStatus } elseif ($evidence.Contains('architecture_review_status')) { [string]$evidence['architecture_review_status'] } else { 'not-required' }
    foreach ($name in @('original_command','working_directory','powershell_status','stdout','stderr','failure_class','root_cause','repair_action','original_command_replay','direct_regression','rollback_status','architecture_review_status')) {
        $evidence[$name] = Redact-Text ([string]$evidence[$name])
    }
    return [pscustomobject]$evidence
}

function Get-ArchitectureReviewState([object[]]$History, [string]$Status, [string]$EffectiveOutcome, [string]$ExistingStatus = '') {
    $failed = @($History | Where-Object { $_.outcome -eq 'failed' -and $_.independent -ne $false }).Count
    $verified = ($Status -in @('fixed','verified') -and $EffectiveOutcome -in @('verified','succeeded-unverified'))
    if ($verified) {
        return [ordered]@{ status='cleared'; failed_independent_repairs=0; stop_signal=$false; automatic_repair_allowed=$true; trigger='verified-repair'; previous_status=$ExistingStatus }
    }
    if ($failed -ge 3) {
        return [ordered]@{ status='required'; failed_independent_repairs=$failed; stop_signal=$true; automatic_repair_allowed=$false; trigger='three-independent-failed-repairs'; previous_status=$ExistingStatus }
    }
    if ($failed -gt 0) {
        return [ordered]@{ status='pending'; failed_independent_repairs=$failed; stop_signal=$false; automatic_repair_allowed=$true; trigger='failed-repair-recorded'; previous_status=$ExistingStatus }
    }
    return [ordered]@{ status='not-required'; failed_independent_repairs=0; stop_signal=$false; automatic_repair_allowed=$true; trigger='no-failed-repair'; previous_status=$ExistingStatus }
}

function Write-Utf8NoBom([string]$Path, [string]$Value) {
    [IO.File]::WriteAllText($Path, $Value, [Text.UTF8Encoding]::new($false))
}

function Add-Utf8NoBomLine([string]$Path, [string]$Value) {
    $parent = Split-Path -Parent $Path
    if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    # Serialize writers without rereading, trimming or rewriting earlier JSON lines.
    $stream = $null
    for ($attempt = 0; -not $stream; $attempt++) {
        try {
            $stream = [IO.File]::Open($Path, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::Read)
        } catch [IO.IOException] {
            if ($attempt -ge 80 -or ($_.Exception.HResult -band 0xffff) -notin @(11,32,33)) { throw }
            Start-Sleep -Milliseconds 25
        }
    }
    try {
        $separator = ''
        if ($stream.Length -gt 0) {
            $stream.Position = $stream.Length - 1
            $last = $stream.ReadByte()
            if ($last -eq 13) { $separator = [string][char]10 }
            elseif ($last -ne 10) { $separator = [Environment]::NewLine }
        }
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes($separator + $Value + [Environment]::NewLine)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    } finally {
        $stream.Dispose()
    }
}

function Get-ReportedIssues([string]$Text) {
    if (-not $Text) { return @() }
    $markers = '(?i)(error|failed|failure|exception|bug|wrong|broken|cannot|unable|not work|\u9519\u8bef|\u62a5\u9519|\u5931\u8d25|\u5f02\u5e38|\u95ee\u9898|\u65e0\u6cd5|\u4e0d\u80fd|\u4e0d\u5de5\u4f5c|\u6ca1\u53cd\u5e94|\u4e0d\u6b63\u786e|\u4e22\u5931)'
    $parts = $Text -split '[\n\u3002\uFF01\uFF1F!?\uFF1B;]+' |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ }
    $issues = @($parts | Where-Object { $_ -match $markers })
    if ($issues.Count -eq 0) { $issues = @($Text.Trim()) }
    return @($issues | Select-Object -Unique)
}

function Get-CodeExcerptFromFile([string]$Path, [int]$Start, [int]$End) {
    if (-not $Path) { return '' }
    if (-not (Test-Path -LiteralPath $Path)) { return "Code file not found: $Path" }
    $lines = Get-Content -LiteralPath $Path -Encoding UTF8
    if ($Start -le 0) { $Start = 1 }
    if ($End -le 0 -or $End -lt $Start) { $End = [Math]::Min($Start + 20, $lines.Count) }
    $End = [Math]::Min($End, $lines.Count)
    $selected = for ($i = $Start; $i -le $End; $i++) {
        $line = [string]$lines[$i - 1]
        if ($line.Length -eq 0) { '{0}:' -f $i } else { '{0}: {1}' -f $i, $line }
    }
    return ($selected -join "`r`n")
}

function Add-CandidateLesson([string]$ExperiencePath, [string]$Lesson) {
    if (-not $Lesson) { return $false }
    $content = Get-Content -Raw -LiteralPath $ExperiencePath -Encoding UTF8
    if ($content.Contains($Lesson)) { return $false }
    $candidate = "- Error feedback candidate: $Lesson"
    if ($content -match '(?m)^## Candidates\s*$') {
        $updated = $content -replace '(?m)^## Candidates\s*$', "## Candidates`r`n`r`n$candidate"
    }
    else {
        $updated = $content.TrimEnd() + "`r`n`r`n## Candidates`r`n`r`n$candidate"
    }
    Write-Utf8NoBom $ExperiencePath (($updated.TrimEnd()) + [Environment]::NewLine)
    return $true
}

function Get-PathHash([string]$Path) {
    if (-not $Path) { return '' }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Path)
        return (([BitConverter]::ToString($sha.ComputeHash($bytes))) -replace '-','').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

function Resolve-ArchitectureRoot([string]$RequestedRoot, [string]$CurrentRoot) {
    # An explicit destination bounds the mirror. A missing destination keeps the report local.
    $candidates = if ($RequestedRoot) { @($RequestedRoot) } else { @($env:ARCHITECTURE_ROOT, $CurrentRoot, 'F:\codex') }
    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        try {
            $full = [IO.Path]::GetFullPath($candidate).TrimEnd('\')
            if ((Test-Path -LiteralPath (Join-Path $full 'module-registry.json') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $full 'skills\codex-self-evolution\SKILL.md') -PathType Leaf)) {
                return $full
            }
        } catch {
        }
    }
    return ''
}

function Write-GlobalExperienceInbox([string]$ArchitectureRoot, [hashtable]$Entry) {
    if (-not $ArchitectureRoot) { return $false }
    $inbox = Join-Path $ArchitectureRoot '.codex\project\incoming-error-feedback.jsonl'
    $json = ($Entry | ConvertTo-Json -Depth 6 -Compress)
    Add-Utf8NoBomLine $inbox $json
    return $true
}

$root = [IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\')
$resolvedArchitectureRoot = Resolve-ArchitectureRoot $ArchitectureRoot $root
if ($ReportDirectory) {
    $reportDir = [IO.Path]::GetFullPath($ReportDirectory)
    $jsonPath = Join-Path $reportDir 'report.json'
    $reportPath = Join-Path $reportDir 'report.md'
    if (-not (Test-Path -LiteralPath $jsonPath) -or -not (Test-Path -LiteralPath $reportPath)) {
        throw "Existing report is incomplete: $reportDir"
    }
    $existing = Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $existingArchitecture = if ($existing.PSObject.Properties['architecture_review']) { $existing.architecture_review } else { $null }
    if ($existingArchitecture -and $existingArchitecture.stop_signal -and -not $ArchitectureReviewApproved) {
        [ordered]@{
            result = 'architecture-review-stop'
            report = $reportPath
            metadata = $jsonPath
            updated_existing_report = $false
            blocked = $true
            stop_signal = $true
            architecture_review = $existingArchitecture
            reason = 'Three independent failed repairs require architecture review before any further automatic modification.'
        } | ConvertTo-Json -Depth 12
        return
    }
    $RepairAttempt = Redact-Text $RepairAttempt
    $RepairResult = Redact-Text $RepairResult
    $RepairFailureReason = Redact-Text $RepairFailureReason
    $Verification = if ($Verification) { Redact-Text $Verification } else { [string]$existing.verification }
    $existing.status = $Status
    $existing.verification = $Verification
    if ($ExperienceSystemCausality -ne 'none') { $existing | Add-Member -NotePropertyName experience_system_causality -NotePropertyValue $ExperienceSystemCausality -Force }
    $existing | Add-Member -NotePropertyName repair_attempt -NotePropertyValue $RepairAttempt -Force
    $existing | Add-Member -NotePropertyName repair_result -NotePropertyValue $RepairResult -Force
    if ($RepairOutcome -eq 'not-run' -and $RepairAttempt) {
        $RepairOutcome = if ($Status -eq 'verified') { 'verified' } elseif ($Status -eq 'fixed') { 'succeeded-unverified' } elseif ($RepairResult -match '(?i)(fail|error|exception|did not|unable|\u5931\u8d25|\u62a5\u9519|\u672a\u4fee\u590d|\u4e0d\u80fd)') { 'failed' } else { 'inconclusive' }
    }
    [object[]]$attemptHistory = if ($existing.PSObject.Properties['repair_attempt_history']) { @($existing.repair_attempt_history | Where-Object { $null -ne $_ }) } else { @() }
    $priorExecutionEvidence = if ($existing.PSObject.Properties['execution_evidence']) { $existing.execution_evidence } else { $null }
    $executionEvidence = Get-ExecutionEvidence $priorExecutionEvidence $root
    if ($RepairAttempt -or $RepairResult -or $RepairFailureReason) {
        $attemptHistory += [ordered]@{
            task_link = $taskLink
            attempted_at = [DateTime]::UtcNow.ToString('o')
            attempt = $RepairAttempt
            outcome = $RepairOutcome
            result = $RepairResult
            failure_reason = $RepairFailureReason
            verification = $Verification
            reusable = [bool]($RepairOutcome -eq 'verified')
            independent = [bool]$IndependentRepair
            execution_evidence = $executionEvidence
        }
    }
    $existing | Add-Member -NotePropertyName repair_attempt_history -NotePropertyValue $attemptHistory -Force
    $existingArchitectureStatus = if ($existingArchitecture) { [string]$existingArchitecture.status } else { '' }
    $architectureReview = Get-ArchitectureReviewState $attemptHistory $Status $RepairOutcome $existingArchitectureStatus
    if ($ArchitectureReviewStatus) { $architectureReview.status = $ArchitectureReviewStatus }
    $existing | Add-Member -NotePropertyName execution_evidence -NotePropertyValue $executionEvidence -Force
    $existing | Add-Member -NotePropertyName architecture_review -NotePropertyValue $architectureReview -Force
    $existing | Add-Member -NotePropertyName updated_at -NotePropertyValue ([DateTime]::UtcNow.ToString('o')) -Force
    $existingClassification = Get-ErrorFeedbackClassification -Report $existing
    foreach ($property in $existingClassification.PSObject.Properties) { $existing | Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value -Force }
    if (-not $executionEvidence.failure_class) { $executionEvidence.failure_class = [string]$existingClassification.incident_family }
    if (-not $existing.PSObject.Properties['id'] -or -not $existing.id) { $existing | Add-Member -NotePropertyName id -NotePropertyValue (Get-ErrorFeedbackStableId -Report $existing -MetadataPath $jsonPath) -Force }
    Write-Utf8NoBom $jsonPath (($existing | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
    $update = @"

## Repair Update

Status: $Status

### Attempt

$RepairAttempt

### Result

$RepairResult

Outcome: $RepairOutcome

Failure reason: $RepairFailureReason

### Verification

$Verification

## Execution Evidence

```json
$($executionEvidence | ConvertTo-Json -Depth 8)
```

## Architecture Review

Status: $($architectureReview.status)
Failed independent repairs: $($architectureReview.failed_independent_repairs)
Stop signal: $($architectureReview.stop_signal)
Automatic repair allowed: $($architectureReview.automatic_repair_allowed)
"@
    $existingMarkdown = Get-Content -LiteralPath $reportPath -Raw -Encoding UTF8
    # Only the first status is the report header. Preserve historical
    # attempts, architecture decisions and original line endings verbatim.
    $header = [regex]::new('(?m)^Status:[ \t]*(?:observed|triaged|candidate|fixed|verified)[ \t]*(?=\r?$)')
    $existingMarkdown = $header.Replace($existingMarkdown, "Status: $Status", 1)
    Write-Utf8NoBom $reportPath ($existingMarkdown.TrimEnd() + "`r`n" + $update.TrimStart() + [Environment]::NewLine)
    $mirrored = $false
    $effectiveCausality = if ($ExperienceSystemCausality -ne 'none') { $ExperienceSystemCausality } else { [string]$existing.experience_system_causality }
    if (($MirrorToGlobalExperienceSystem -or $effectiveCausality -ne 'none') -and $resolvedArchitectureRoot) {
        $entry = [ordered]@{
            schema_version = 1
            recorded_at = [DateTime]::UtcNow.ToString('o')
            report_metadata = $jsonPath
            origin_project = if ($existing.origin_project.name) { $existing.origin_project.name } else { Split-Path -Leaf $root }
            origin_project_hash = if ($existing.origin_project.path_hash) { $existing.origin_project.path_hash } else { Get-PathHash $root }
            origin_workflow = $existing.origin_workflow
            module = $existing.module
            component = $existing.component
            severity = $existing.severity
            status = $Status
            experience_system_causality = $effectiveCausality
            global_experience_functions = @($existing.global_experience_functions)
            symptom = $existing.symptom
            actual_result = $existing.actual_result
            repair_attempt = $RepairAttempt
            repair_result = $RepairResult
            verification = $Verification
        }
        $mirrored = Write-GlobalExperienceInbox $resolvedArchitectureRoot $entry
    }
    [ordered]@{
        result = 'error-feedback-report-updated'
        report = $reportPath
        metadata = $jsonPath
        experience_candidates_updated = $false
        updated_existing_report = $true
        global_inbox_updated = $mirrored
        execution_evidence = $executionEvidence
        architecture_review = $architectureReview
        stop_signal = [bool]$architectureReview.stop_signal
    } | ConvertTo-Json -Depth 12
    return
}

if (-not $Symptom -and -not $UserReport) {
    throw 'Provide -Symptom or -UserReport so the report contains a concrete observed problem.'
}
if (-not $Symptom) { $Symptom = (Get-ReportedIssues $UserReport) -join ' / ' }

$classificationInput = [pscustomobject]@{
    module = $Module; component = $Component; symptom = $Symptom; actual_result = $ActualResult
    user_report = $UserReport; features = $Features; suspected_causes = $SuspectedCauses
    solutions = $Solutions; code_location = $CodeLocation
}
$classification = Get-ErrorFeedbackClassification -Report $classificationInput

$recurrence = $null
if (-not $DisableRepeatDetection) {
    $finder = Join-Path $PSScriptRoot 'Find-RepeatedErrorFeedback.ps1'
    $reopener = Join-Path $PSScriptRoot 'Reopen-RepeatedErrorFeedback.ps1'
    if ((Test-Path -LiteralPath $finder -PathType Leaf) -and (Test-Path -LiteralPath $reopener -PathType Leaf)) {
        $recurrence = & $finder -ProjectRoot $root -Module $Module -Component $Component -Symptom $Symptom -ActualResult $ActualResult -UserReport $UserReport -Features $Features -SuspectedCauses $SuspectedCauses -Solutions $Solutions -CodeLocation $CodeLocation | ConvertFrom-Json
        if ($recurrence.result -eq 'repeated-error-match' -and $recurrence.confidence -eq 'high') {
            $reopened = & $reopener -ArchitectureRoot $ArchitectureRoot -MirrorToGlobalExperienceSystem:$MirrorToGlobalExperienceSystem -WorkItemId $WorkItemId -AttemptId $AttemptId -ProjectRoot $root -Module ([string]$recurrence.match.module) -Component ([string]$recurrence.match.component) -Symptom ([string]$recurrence.match.symptom) -ActualResult $ActualResult -RepairAttempt "Automatic recurrence detection matched $($recurrence.incident_fingerprint); a duplicate report was not created. $Solutions" -RepairOutcome inconclusive -Verification $Verification -ExperienceSystemCausality $ExperienceSystemCausality -ReportDirectory ([string]$recurrence.match.report_directory) -ExecutionEvidenceJson $ExecutionEvidenceJson -ArchitectureReviewApproved:$ArchitectureReviewApproved -IndependentRepair:$IndependentRepair | ConvertFrom-Json
            if ($reopened.result -eq 'architecture-review-stop') {
                $reopened | ConvertTo-Json -Depth 12
                return
            }
            [ordered]@{
                result = 'error-feedback-report-updated'
                report = Join-Path ([string]$reopened.report) 'report.md'
                metadata = Join-Path ([string]$reopened.report) 'report.json'
                experience_candidates_updated = $false
                global_inbox_updated = [bool]$reopened.global_inbox_updated
                updated_existing_report = $true
                repeat_detected = $true
                repeat_count = [int]$reopened.repeat_count
                incident_family = [string]$recurrence.incident_family
                incident_boundary = [string]$recurrence.incident_boundary
                incident_fingerprint = [string]$recurrence.incident_fingerprint
                execution_evidence = $reopened.execution_evidence
                architecture_review = $reopened.architecture_review
                stop_signal = [bool]$reopened.architecture_review.stop_signal
            } | ConvertTo-Json -Depth 12
            return
        }
    }
}
$timestamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
$slugInput = if ($Symptom) { $Symptom } else { $UserReport }
$slug = Get-SafeFileName "$Module-$Component-$slugInput"
$reportDir = Join-Path $root ".codex\errors\$timestamp-$slug"
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null

if (-not $CodeExcerpt -and $CodeFile) {
    $CodeExcerpt = Get-CodeExcerptFromFile $CodeFile $StartLine $EndLine
}
if (-not $CodeLocation -and $CodeFile) {
    $CodeLocation = $CodeFile
    if ($StartLine -gt 0) { $CodeLocation = "${CodeFile}:$StartLine" }
}
if (-not $Features) { $Features = 'Not yet classified; inspect the report evidence and update this field.' }
if (-not $SuspectedCauses) { $SuspectedCauses = 'Unknown; requires triage.' }
if (-not $PossibleOutcomes) { $PossibleOutcomes = 'May recur or mislead future experience capture if left untracked.' }
if (-not $Solutions) { $Solutions = 'Triage owner module, reproduce with minimal evidence, patch the smallest owning surface, then verify.' }
if (-not $Verification) { $Verification = 'Run the smallest relevant validation plus scripts\\validate.ps1 when architecture files changed.' }
if (-not $ReusableLesson) {
    $ReusableLesson = "Unexpected behavior in $Module should produce a structured error report before being promoted to experience or skill changes."
}

$CodeExcerpt = Redact-Text $CodeExcerpt
$Trigger = Redact-Text $Trigger
$OriginWorkflow = Redact-Text $OriginWorkflow
$UserReport = Redact-Text $UserReport
$ExpectedResult = Redact-Text $ExpectedResult
$ActualResult = Redact-Text $ActualResult
$Symptom = Redact-Text $Symptom
$Features = Redact-Text $Features
$SuspectedCauses = Redact-Text $SuspectedCauses
$Solutions = Redact-Text $Solutions
$reportedIssues = @(Get-ReportedIssues $UserReport | ForEach-Object { Redact-Text $_ })
$originName = if ($OriginProjectName) { Redact-Text $OriginProjectName } elseif ($OriginProjectRoot) { Split-Path -Leaf ([IO.Path]::GetFullPath($OriginProjectRoot).TrimEnd('\')) } else { Split-Path -Leaf $root }
$originHash = Get-PathHash $(if ($OriginProjectRoot) { [IO.Path]::GetFullPath($OriginProjectRoot).TrimEnd('\') } else { $root })
$globalFunctions = @($GlobalExperienceFunctions | Where-Object { $_ } | ForEach-Object { Redact-Text $_ } | Select-Object -Unique)

$reportPath = Join-Path $reportDir 'report.md'
$jsonPath = Join-Path $reportDir 'report.json'
$createdAt = [DateTime]::UtcNow.ToString('o')
$identityReport = [pscustomobject]@{ created_at=$createdAt; module=$Module; component=$Component; symptom=$Symptom }
$errorId = Get-ErrorFeedbackStableId -Report $identityReport -MetadataPath $jsonPath
$initialRepairOutcome = $RepairOutcome
if ($initialRepairOutcome -eq 'not-run' -and $RepairAttempt) {
    $initialRepairOutcome = if ($Status -eq 'verified') { 'verified' } elseif ($Status -eq 'fixed') { 'succeeded-unverified' } elseif ($RepairResult -match '(?i)(fail|error|exception|did not|unable|\u5931\u8d25|\u62a5\u9519|\u672a\u4fee\u590d|\u4e0d\u80fd)') { 'failed' } else { 'inconclusive' }
}
$executionEvidence = Get-ExecutionEvidence $null $root
if (-not $executionEvidence.failure_class) { $executionEvidence.failure_class = [string]$classification.incident_family }
$initialRepairHistory = @()
if ($RepairAttempt -or $RepairResult -or $RepairFailureReason) {
    $initialRepairHistory = @([ordered]@{
        task_link = $taskLink
        attempted_at = $createdAt
        attempt = (Redact-Text $RepairAttempt)
        outcome = $initialRepairOutcome
        result = (Redact-Text $RepairResult)
        failure_reason = (Redact-Text $RepairFailureReason)
        verification = $Verification
        reusable = [bool]($initialRepairOutcome -eq 'verified')
        independent = [bool]$IndependentRepair
        execution_evidence = $executionEvidence
    })
}
$architectureReview = Get-ArchitectureReviewState $initialRepairHistory $Status $initialRepairOutcome

$markdown = @"
# Error Feedback Report

Error ID: $errorId
Date: $([DateTime]::UtcNow.ToString('yyyy-MM-dd'))
Module: $Module
Component: $Component
Severity: $Severity
Confidence: $Confidence
Status: $Status

## Trigger

$Trigger

## Origin And Global Experience Causality

Origin project: $originName
Origin workflow: $OriginWorkflow
Global experience functions: $($globalFunctions -join ', ')
Experience-system causality: $ExperienceSystemCausality

## User-Reported Problem

$UserReport

## Extracted Error Statements

$($reportedIssues | ForEach-Object { "- $_" } | Out-String)

## Error List

| Field | Detail |
|---|---|
| Module | $Module |
| Component | $Component |
| Incident family | $($classification.incident_family) |
| Incident type ID | $($classification.incident_type_id) |
| Runtime boundary | $($classification.incident_boundary) |
| Incident fingerprint | $($classification.incident_fingerprint) |
| Root-cause family | $($classification.root_cause_family) |
| Root-cause type ID | $($classification.root_cause_type_id) |
| Remediation strategy | $($classification.remediation_strategy) |
| Remediation type ID | $($classification.remediation_type_id) |
| Code location | $CodeLocation |
| Expected result | $ExpectedResult |
| Actual result | $ActualResult |
| Symptom | $Symptom |
| Concrete features | $Features |
| Suspected causes | $SuspectedCauses |
| Possible outcomes | $PossibleOutcomes |
| Possible solutions | $Solutions |
| Verification | $Verification |

## Code Or Output Excerpt

~~~text
$CodeExcerpt
~~~

## Reusable Lesson

$ReusableLesson

## Promotion Status

Candidate until the diagnosis is reproduced, fixed, or independently observed
again.

## Execution Evidence

```json
$($executionEvidence | ConvertTo-Json -Depth 8)
```

## Architecture Review

Status: $($architectureReview.status)
Failed independent repairs: $($architectureReview.failed_independent_repairs)
Stop signal: $($architectureReview.stop_signal)
Automatic repair allowed: $($architectureReview.automatic_repair_allowed)
"@
Write-Utf8NoBom $reportPath ($markdown + [Environment]::NewLine)

[ordered]@{
    schema_version = 3
    id = $errorId
    task_link = $taskLink
    created_at = $createdAt
    module = $Module
    component = $Component
    incident_family = $classification.incident_family
    incident_type_id = $classification.incident_type_id
    incident_preferred_label = $classification.incident_preferred_label
    incident_family_confidence = $classification.incident_family_confidence
    incident_boundary = $classification.incident_boundary
    incident_fingerprint = $classification.incident_fingerprint
    root_cause_family = $classification.root_cause_family
    root_cause_type_id = $classification.root_cause_type_id
    root_cause_preferred_label = $classification.root_cause_preferred_label
    root_cause_signature = $classification.root_cause_signature
    root_cause_confidence = $classification.root_cause_confidence
    root_cause_status = $classification.root_cause_status
    remediation_strategy = $classification.remediation_strategy
    remediation_type_id = $classification.remediation_type_id
    remediation_preferred_label = $classification.remediation_preferred_label
    taxonomy_authority = $classification.taxonomy_authority
    error_source_analysis = $classification.error_source_analysis
    clusters = $classification.clusters
    related_errors = if ($recurrence) { @($recurrence.related_candidates) } else { @() }
    code_location = $CodeLocation
    code_excerpt = $CodeExcerpt
    symptom = $Symptom
    user_report = $UserReport
    reported_issues = $reportedIssues
    expected_result = $ExpectedResult
    actual_result = $ActualResult
    features = $Features
    suspected_causes = $SuspectedCauses
    possible_outcomes = $PossibleOutcomes
    solutions = $Solutions
    verification = $Verification
    severity = $Severity
    confidence = $Confidence
    status = $Status
    trigger = $Trigger
    origin_project = [ordered]@{
        name = $originName
        path_hash = $originHash
    }
    origin_workflow = $OriginWorkflow
    global_experience_functions = $globalFunctions
    experience_system_causality = $ExperienceSystemCausality
    reusable_lesson = $ReusableLesson
    promotion_status = 'candidate'
    repair_attempt = (Redact-Text $RepairAttempt)
    repair_result = (Redact-Text $RepairResult)
    repair_attempt_history = $initialRepairHistory
    execution_evidence = $executionEvidence
    architecture_review = $architectureReview
} | ConvertTo-Json -Depth 10 | ForEach-Object { Write-Utf8NoBom $jsonPath ($_ + [Environment]::NewLine) }

$experienceUpdated = $false
if ($UpdateExperienceCandidates) {
    $experiencePath = Join-Path $root '.codex\project\EXPERIENCE.md'
    $experienceUpdated = Add-CandidateLesson $experiencePath $ReusableLesson
}

$mirrored = $false
if (($MirrorToGlobalExperienceSystem -or $ExperienceSystemCausality -ne 'none') -and $resolvedArchitectureRoot) {
    $entry = [ordered]@{
        schema_version = 1
        recorded_at = [DateTime]::UtcNow.ToString('o')
        report_metadata = $jsonPath
        origin_project = $originName
        origin_project_hash = $originHash
        origin_workflow = $OriginWorkflow
        module = $Module
        component = $Component
        severity = $Severity
        status = $Status
        experience_system_causality = $ExperienceSystemCausality
        global_experience_functions = $globalFunctions
        symptom = $Symptom
        actual_result = $ActualResult
        reusable_lesson = $ReusableLesson
    }
    $mirrored = Write-GlobalExperienceInbox $resolvedArchitectureRoot $entry
}

[ordered]@{
    result = 'error-feedback-report-created'
    report = $reportPath
    metadata = $jsonPath
    experience_candidates_updated = $experienceUpdated
    global_inbox_updated = $mirrored
    repeat_detected = $false
    execution_evidence = $executionEvidence
    architecture_review = $architectureReview
    stop_signal = [bool]$architectureReview.stop_signal
} | ConvertTo-Json -Depth 12
