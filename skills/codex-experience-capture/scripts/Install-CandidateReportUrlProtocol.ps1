[CmdletBinding()]
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$scheme = 'codex-report'
$key = "HKCU:\Software\Classes\$scheme"
if ($Uninstall) {
    if (Test-Path -LiteralPath $key) { Remove-Item -LiteralPath $key -Recurse -Force }
    [pscustomobject]@{ result='uninstalled'; scheme=$scheme } | ConvertTo-Json
    return
}
$launcher = Join-Path $PSScriptRoot 'Open-LatestGlobalIterationCandidateReport.cmd'
if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
    throw 'The optional CMD launcher is missing. Leave the URI handler unregistered. Read the existing candidate-reports/latest.md or use Open-LatestGlobalIterationCandidateReport.ps1 -ProjectRoot <root> -NoRefresh.'
}
New-Item -Path $key -Force | Out-Null
New-ItemProperty -Path $key -Name '(Default)' -Value 'URL:Codex Candidate Report' -Force | Out-Null
New-ItemProperty -Path $key -Name 'URL Protocol' -Value '' -Force | Out-Null
$commandKey = Join-Path $key 'shell\open\command'
New-Item -Path $commandKey -Force | Out-Null
# The URI handler is optional. Reports must work without a registered handler.
$command = '"' + $env:ComSpec + '" /d /s /c ""' + $launcher + '" "%1""'
New-ItemProperty -Path $commandKey -Name '(Default)' -Value $command -Force | Out-Null
[pscustomobject]@{ result='installed'; scheme=$scheme; uri='codex-report://latest'; command=$command } | ConvertTo-Json -Depth 3
