[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory)][string]$Module,
    [Parameter(Mandatory)][string]$Component,
    [Parameter(Mandatory)][string]$Symptom,
    [Parameter(Mandatory)][scriptblock]$Action,
    [string]$ExpectedResult = '',
    [ValidateSet('command','tool','validation','agent','workflow','unknown')]
    [string]$FailureKind = 'workflow'
)

$ErrorActionPreference = 'Stop'
try {
    & $Action
}
catch {
    # Keep diagnostic context with the caller. Neither the script body nor an
    # arbitrary exception message should be copied into a persistent report.
    $failureType = $_.Exception.GetType().FullName
    try {
        & (Join-Path $PSScriptRoot 'Register-TaskFailure.ps1') -ProjectRoot $ProjectRoot `
            -Module $Module -Component $Component -Symptom $Symptom -ExpectedResult $ExpectedResult `
            -FailureMessage "The $FailureKind action failed ($failureType)." `
            -FailedAttempt 'Executed the supplied action.' -FailureReason $failureType `
            -FailureKind $FailureKind | Out-Null
    } catch {
        # A failed reporter must not replace the exception that led us here.
        Write-Warning 'Could not record the failure. The original exception follows.' -WarningAction Continue
    }
    throw
}
