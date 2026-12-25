[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [string]$ReportRoot = '',
    [switch]$MirrorToGlobalExperienceSystem,
    [switch]$Probe,
    [switch]$FailFast
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$reportRoot = if ($ReportRoot) { (Resolve-Path -LiteralPath $ReportRoot).Path } else { $root }
$register = Join-Path $root 'skills\codex-error-feedback\scripts\Register-TaskFailure.ps1'
if (-not (Test-Path -LiteralPath $register -PathType Leaf)) { throw "Register-TaskFailure.ps1 not found: $register" }

$shellDir = Join-Path $root 'agent\10-interfaces\codex-native-collaboration-shell'
$uiDir = Join-Path $root 'agent\10-interfaces\codex-multica-shell'
if (-not (Test-Path -LiteralPath $shellDir -PathType Container)) { throw "Native shell directory not found: $shellDir" }
if (-not (Test-Path -LiteralPath $uiDir -PathType Container)) { throw "React shell directory not found: $uiDir" }

$steps = @(
    [ordered]@{ name = 'native-shell-tests'; module = 'codex-native-collaboration-shell'; component = 'npm test (overlay builder + native service)'; cwd = $shellDir; command = 'npm test'; action = { & npm test } },
    [ordered]@{ name = 'react-ui-tests'; module = 'codex-multica-shell'; component = 'npm run test:ui'; cwd = $uiDir; command = 'npm run test:ui'; action = { & npm run test:ui } },
    [ordered]@{ name = 'react-ui-build'; module = 'codex-multica-shell'; component = 'npm run build:ui'; cwd = $uiDir; command = 'npm run build:ui'; action = { & npm run build:ui } },
    [ordered]@{ name = 'render-align'; module = 'codex-native-collaboration-shell'; component = 'render-align.mjs (native vs demo alignment)'; cwd = $shellDir; command = 'node render-align.mjs'; action = { & node render-align.mjs } }
)
if ($Probe) {
    $steps += [ordered]@{ name = 'auto-report-probe'; module = 'codex-error-feedback'; component = 'Invoke-AgentCollaborationWorkspaceCheck.ps1 -Probe'; cwd = $root; command = 'node -e "process.exit(7)"'; action = { & node -e "process.exit(7)" } }
}

function Get-ErrorIdFromRegistration([string]$ReportRootPath) {
    $errorRoot = Join-Path $ReportRootPath '.codex\errors'
    if (Test-Path -LiteralPath $errorRoot -PathType Container) {
        $latest = Get-ChildItem -LiteralPath $errorRoot -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($latest) {
            $jsonPath = Join-Path $latest.FullName 'report.json'
            if (Test-Path -LiteralPath $jsonPath -PathType Leaf) {
                $report = Get-Content -LiteralPath $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($report.id) { return $report.id }
            }
        }
    }
    return ''
}

$results = @()
foreach ($step in $steps) {
    $result = [ordered]@{ name = $step.name; exit_code = 0; failed = $false; registered_error_id = '' }
    $output = ''
    $exit = 0
    try {
        Push-Location -LiteralPath $step.cwd
        $output = & $step.action 2>&1 | Out-String
        $exit = $LASTEXITCODE
        Pop-Location
    } catch {
        $exit = 1
        $output = $_.Exception.Message
        try { Pop-Location } catch { }
    }
    if ($exit -ne 0) {
        $result.failed = $true
        $result.exit_code = $exit
        $registerArgs = @{
            ProjectRoot = $reportRoot
            Module = $step.module
            Component = $step.component
            Symptom = "Agent Collaboration Workspace verification step failed: " + $step.name
            FailureMessage = $output.Trim()
            FailedCommand = $step.command
            ExitCode = $exit
            ExpectedResult = 'The workspace verification step completes successfully'
            FailureKind = 'validation'
            Verification = 'Re-run Invoke-AgentCollaborationWorkspaceCheck.ps1 after the repair'
        }
        if ($MirrorToGlobalExperienceSystem) { $registerArgs.MirrorToGlobalExperienceSystem = $true }
        $registrationOutput = ''
        try {
            $registrationOutput = & $register @registerArgs 2>&1 | Out-String
        } catch {
            $registrationOutput = $_.Exception.Message
        }
        $result.registered_error_id = Get-ErrorIdFromRegistration -ReportRootPath $reportRoot
        if ($FailFast) { throw ("Workspace verification step failed and was auto-registered: " + $step.name + " (" + $result.registered_error_id + ")") }
    }
    $results += [pscustomobject]$result
}

$failedSteps = @($results | Where-Object failed)
[pscustomobject][ordered]@{
    status = if ($failedSteps.Count -eq 0) { 'passed' } else { 'failed' }
    model = 'agent-collaboration-workspace-check'
    report_root = $reportRoot
    mirror_to_global_experience_system = [bool]$MirrorToGlobalExperienceSystem
    steps = $results
    failed_count = $failedSteps.Count
    auto_registered_error_ids = @($failedSteps | ForEach-Object registered_error_id | Where-Object { $_ })
} | ConvertTo-Json -Depth 6
