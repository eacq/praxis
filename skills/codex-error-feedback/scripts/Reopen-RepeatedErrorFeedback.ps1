[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory)][string]$Module,
    [Parameter(Mandatory)][string]$Component,
    [Parameter(Mandatory)][string]$Symptom,
    [string]$ActualResult = '',
    [string]$RepairAttempt = '',
    [string]$RepairResult = '',
    [ValidateSet('not-run','failed','inconclusive','partial','succeeded-unverified','verified')]
    [string]$RepairOutcome = 'inconclusive',
    [string]$Verification = '',
    [string]$ReportDirectory = '',
    [ValidateSet('none','suspected','partial','primary','verified')]
    [string]$ExperienceSystemCausality = 'none',
    [string]$ExecutionEvidenceJson = '',
    [bool]$IndependentRepair = $true,
    [switch]$ArchitectureReviewApproved,
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$WorkItemId = '',
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$AttemptId = '',
    [string]$ArchitectureRoot = '',
    [switch]$MirrorToGlobalExperienceSystem
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$matches = if ($ReportDirectory) {
    $resolvedDirectory = [IO.Path]::GetFullPath($ReportDirectory)
    $resolvedJson = Join-Path $resolvedDirectory 'report.json'
    if (-not (Test-Path -LiteralPath $resolvedJson -PathType Leaf)) { throw "Matched report metadata was not found: $resolvedJson" }
    $resolvedReport = Get-Content -LiteralPath $resolvedJson -Raw -Encoding UTF8 | ConvertFrom-Json
    @([pscustomobject]@{ json=$resolvedJson; directory=$resolvedDirectory; report=$resolvedReport })
} else {
    @(Get-ChildItem -LiteralPath (Join-Path $root '.codex\errors') -Recurse -Filter 'report.json' -File -ErrorAction SilentlyContinue | ForEach-Object { $report = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; if ($report.module -eq $Module -and $report.component -eq $Component -and $report.symptom -eq $Symptom) { [pscustomobject]@{ json=$_.FullName; directory=$_.DirectoryName; report=$report } } })
}
if (@($matches).Count -gt 1) { throw 'Multiple originals match. Review copies and specify a single ReportDirectory.' }
if (@($matches).Count -eq 0) { throw 'No matching prior error report was found; create the initial report before reopening a repeated error.' }
$prior = $matches | Sort-Object { $_.report.created_at } | Select-Object -Last 1
$priorArchitecture = if ($prior.report.PSObject.Properties['architecture_review']) { $prior.report.architecture_review } else { $null }
if ($priorArchitecture -and $priorArchitecture.stop_signal -and -not $ArchitectureReviewApproved) {
    [ordered]@{
        result = 'architecture-review-stop'
        report = $prior.directory
        metadata = $prior.json
        repeat_count = if ($prior.report.repeat_count) { [int]$prior.report.repeat_count } else { 1 }
        blocked = $true
        stop_signal = $true
        architecture_review = $priorArchitecture
        reason = 'Three independent failed repairs require architecture review before repeated automatic reopening.'
    } | ConvertTo-Json -Depth 12
    return
}
$repeatCount = if ($prior.report.repeat_count) { [int]$prior.report.repeat_count + 1 } else { 2 }
$priorRepair = if ($prior.report.repair_result) { [string]$prior.report.repair_result } else { 'No prior repair was recorded; the earlier fallback did not restore the expected behavior.' }
$combinedAttempt = "Repeat #$repeatCount detected. Prior repair/mitigation is treated as failed evidence: $priorRepair`nNew repair: $RepairAttempt"
$updater = Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1'
$updatedReceipt = & $updater -ArchitectureRoot $ArchitectureRoot -MirrorToGlobalExperienceSystem:$MirrorToGlobalExperienceSystem -WorkItemId $WorkItemId -AttemptId $AttemptId -ProjectRoot $root -ReportDirectory $prior.directory -Status observed -RepairAttempt $combinedAttempt -RepairResult $RepairResult -RepairOutcome $RepairOutcome -Verification $Verification -ExperienceSystemCausality $ExperienceSystemCausality -ExecutionEvidenceJson $ExecutionEvidenceJson -IndependentRepair:$IndependentRepair -ArchitectureReviewApproved:$ArchitectureReviewApproved | Out-String
$updated = $updatedReceipt.Trim() | ConvertFrom-Json
if ($updated.result -eq 'architecture-review-stop') {
    $updated | ConvertTo-Json -Depth 12
    return
}
$updatedReport = Get-Content -LiteralPath $prior.json -Raw -Encoding UTF8 | ConvertFrom-Json
$history = @($updatedReport.repeat_history)
$history += [ordered]@{ detected_at=[DateTime]::UtcNow.ToString('o'); repeat=$repeatCount; prior_repair_treated_as_failed=$priorRepair; actual_result=$ActualResult; new_repair=$RepairAttempt; repair_outcome=$RepairOutcome; repair_result=$RepairResult; verification=$Verification }
$updatedReport | Add-Member -NotePropertyName repeat_count -NotePropertyValue $repeatCount -Force
$updatedReport | Add-Member -NotePropertyName repeat_history -NotePropertyValue $history -Force
[IO.File]::WriteAllText($prior.json, (($updatedReport | ConvertTo-Json -Depth 12) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
[ordered]@{ result='reopened-repeated-error'; report=$prior.directory; metadata=$prior.json; repeat_count=$repeatCount; prior_repair_treated_as_failed=$priorRepair; global_inbox_updated=[bool]$updated.global_inbox_updated; execution_evidence=$updated.execution_evidence; architecture_review=$updated.architecture_review } | ConvertTo-Json -Depth 12
