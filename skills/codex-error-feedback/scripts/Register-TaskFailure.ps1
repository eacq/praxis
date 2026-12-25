[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory)][string]$Module,
    [Parameter(Mandatory)][string]$Component,
    [Parameter(Mandatory)][string]$Symptom,
    [string]$FailureMessage = '',
    [string]$FailedCommand = '',
    [int]$ExitCode = -1,
    [string]$ExpectedResult = '',
    [string]$FailedAttempt = '',
    [string]$FailureReason = '',
    [string]$Verification = '',
    [string]$ReportDirectory = '',
    [ValidateSet('command','tool','validation','agent','workflow','unknown')]
    [string]$FailureKind = 'unknown',
    [switch]$ExpectedFailure,
    [switch]$MirrorToGlobalExperienceSystem,
    [string]$WorkingDirectory = '',
    [string]$StdOut = '',
    [string]$StdErr = '',
    [string]$PowerShellStatus = 'failed',
    [string]$RootCause = '',
    [string]$RepairAction = '',
    [string]$OriginalCommandReplay = 'not-run',
    [string]$DirectRegression = 'not-run',
    [string]$RollbackStatus = 'not-run',
    [string]$ArchitectureReviewStatus = '',
    [string]$ExecutionEvidenceJson = '',
    [bool]$IndependentRepair = $true,
    [switch]$ArchitectureReviewApproved,
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$WorkItemId = '',
    [ValidatePattern('^[a-zA-Z0-9_.-]{0,128}$')][string]$AttemptId = ''
)

$ErrorActionPreference = 'Stop'
if ($ExpectedFailure) {
    [ordered]@{ result='expected-failure-not-recorded'; reason='Expected negative probes are validation evidence, not operational errors.' } | ConvertTo-Json -Depth 5
    return
}

$reporter = Join-Path $PSScriptRoot 'New-ErrorFeedbackReport.ps1'
$attempt = if ($FailedAttempt) { $FailedAttempt } elseif ($FailedCommand) { "Executed: $FailedCommand" } else { 'A task action failed before completion.' }
$actual = @($FailureMessage, $(if ($ExitCode -ge 0) { "Exit code: $ExitCode" }), $(if ($FailedCommand) { "Command: $FailedCommand" })) | Where-Object { $_ } | ForEach-Object { $_.Trim() }
$features = "Failure kind: $FailureKind. Captured automatically from a non-expected task failure."
$common = @{
    WorkItemId = $WorkItemId
    AttemptId = $AttemptId
    ProjectRoot = $ProjectRoot
    Module = $Module
    Component = $Component
    Symptom = $Symptom
    ActualResult = ($actual -join [Environment]::NewLine)
    ExpectedResult = $ExpectedResult
    Features = $features
    RepairAttempt = $attempt
    RepairResult = 'The attempt did not complete the expected result.'
    RepairOutcome = 'failed'
    RepairFailureReason = $FailureReason
    Verification = $Verification
    Status = 'observed'
    Confidence = 'high'
    OriginalCommand = if ($FailedCommand) { $FailedCommand } else { $FailedAttempt }
    WorkingDirectory = if ($WorkingDirectory) { $WorkingDirectory } else { (Get-Location).Path }
    NativeExitCode = $ExitCode
    PowerShellStatus = $PowerShellStatus
    StdOut = $StdOut
    StdErr = $StdErr
    FailureClass = $FailureKind
    RootCause = if ($RootCause) { $RootCause } else { $FailureReason }
    RepairAction = if ($RepairAction) { $RepairAction } else { $FailedAttempt }
    OriginalCommandReplay = $OriginalCommandReplay
    DirectRegression = $DirectRegression
    RollbackStatus = $RollbackStatus
    ArchitectureReviewStatus = $ArchitectureReviewStatus
    ExecutionEvidenceJson = $ExecutionEvidenceJson
    IndependentRepair = $IndependentRepair
    ArchitectureReviewApproved = $ArchitectureReviewApproved
}
if ($MirrorToGlobalExperienceSystem) { $common.MirrorToGlobalExperienceSystem = $true }
if ($ReportDirectory) { $common.ReportDirectory = $ReportDirectory }

$receiptText = (& $reporter @common | Out-String).Trim()
if (-not $receiptText) { throw 'New-ErrorFeedbackReport.ps1 returned an empty receipt.' }
$receipt = $receiptText | ConvertFrom-Json
$receipt | ConvertTo-Json -Depth 12
