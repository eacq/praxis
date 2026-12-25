[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$requestScript = Join-Path $root 'skills\codex-image-workflow\scripts\New-ChatGPTImageRequest.ps1'
$fixtureRoot = Join-Path $root '.runtime\tests\chatgpt-image-request'

try {
    New-Item -ItemType Directory -Force -Path $fixtureRoot | Out-Null

    $source = Get-Content -LiteralPath $requestScript -Raw -Encoding UTF8
    $metadataWrite = $source.IndexOf("Set-Content -LiteralPath `$requestPath")
    $cliBranch = $source.IndexOf('if ($InvokeCodexCli)')
    if ($metadataWrite -lt 0 -or $cliBranch -lt 0 -or $metadataWrite -gt $cliBranch) {
        throw 'Request metadata is not written before the optional Codex CLI branch.'
    }

    $first = & $requestScript -DelegatedBy visual-design-agent -ProjectRoot $fixtureRoot -Prompt 'Create a clean abstract architecture visual with readable labels.' -Purpose 'same purpose' -Destination 'images\generated.png'
    $second = & $requestScript -DelegatedBy visual-design-agent -ProjectRoot $fixtureRoot -Prompt 'Create a clean abstract architecture visual with readable labels.' -Purpose 'same purpose' -Destination 'images\generated.png'
    $firstRequest = Get-Content -LiteralPath $first.request -Raw -Encoding UTF8 | ConvertFrom-Json
    $secondRequest = Get-Content -LiteralPath $second.request -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($firstRequest.status -ne 'requested' -or $secondRequest.status -ne 'requested') { throw 'Safe requests must remain requested until visual completion.' }
    if ($firstRequest.codex_cli_status -ne 'not-requested' -or $secondRequest.codex_cli_status -ne 'not-requested') { throw 'The local fixture must not invoke the Codex CLI.' }
    if ($firstRequest.delegated_by -ne 'visual-design-agent' -or $secondRequest.delegated_by -ne 'visual-design-agent') { throw 'Delegation metadata was not persisted.' }
    if ($firstRequest.request_id -eq $secondRequest.request_id -or $first.request -eq $second.request) { throw 'Repeated purposes must receive unique request IDs and directories.' }
    if (-not (Test-Path -LiteralPath $first.prompt -PathType Leaf) -or -not (Test-Path -LiteralPath $first.handoff -PathType Leaf)) { throw 'Safe request artifacts are incomplete.' }
    $handoff = Get-Content -LiteralPath $first.handoff -Raw -Encoding UTF8
    if ($handoff.Contains($fixtureRoot) -or $handoff.Contains('prompt file: ' + $first.prompt)) { throw 'Handoff leaked an absolute local artifact path.' }
    if ($firstRequest.destination -ne [IO.Path]::GetFullPath((Join-Path $fixtureRoot 'images\generated.png'))) { throw 'Destination was not normalized under the project root.' }

    $privateRejected = $false
    try { & $requestScript -DelegatedBy visual-design-agent -ProjectRoot $fixtureRoot -Prompt ('Use C:' + '\Users\fixture\private\reference.png as the source.') -Purpose 'private prompt' | Out-Null } catch { $privateRejected = $_.Exception.Message -match 'private or credential-like' }
    if (-not $privateRejected) { throw 'Private prompt content must be rejected before request artifacts are written.' }

    $escapedRejected = $false
    try { & $requestScript -DelegatedBy visual-design-agent -ProjectRoot $fixtureRoot -Prompt 'Create a safe abstract visual.' -Purpose 'escaped destination' -Destination ([IO.Path]::GetFullPath((Join-Path $fixtureRoot '..\escaped.png'))) | Out-Null } catch { $escapedRejected = $_.Exception.Message -match 'inside ProjectRoot' }
    if (-not $escapedRejected) { throw 'Destination outside ProjectRoot must be rejected.' }

    Write-Host 'ChatGPT Plus request orchestration contract test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixtureRoot) { Remove-Item -LiteralPath $fixtureRoot -Recurse -Force }
}
