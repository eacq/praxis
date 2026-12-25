[CmdletBinding()]
param([string]$RepositoryRoot)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('RepositoryRoot')) {
    $RepositoryRoot = Join-Path $PSScriptRoot '..\..\..'
}
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$completion = Join-Path $root 'skills\codex-image-workflow\scripts\Complete-ImageGenerationRequest.ps1'
$fixtureRoot = Join-Path $root '.runtime\tests\image-generation-acceptance'
$requestRoot = Join-Path $fixtureRoot 'project'
$requestDirectory = Join-Path $requestRoot '.codex\images\chatgpt-plus\fixture-request'
$rejectedRequestDirectory = Join-Path $requestRoot '.codex\images\chatgpt-plus\fixture-rejected-request'
$requestPath = Join-Path $requestDirectory 'request.json'
$rejectedRequestPath = Join-Path $rejectedRequestDirectory 'request.json'
$outputPath = Join-Path $requestRoot 'accepted.png'
$rejectedOutputPath = Join-Path $requestRoot 'rejected.png'
$checks = @('content','terminology','legibility','crop','layout','artifacts','prohibited-elements')
New-Item -ItemType Directory -Force -Path $requestDirectory | Out-Null
New-Item -ItemType Directory -Force -Path $rejectedRequestDirectory | Out-Null
$request = [ordered]@{ schema_version=1; provider='chatgpt-plus-visible-session'; delegated_by='visual-design-agent'; project_root=$requestRoot; purpose='acceptance-fixture'; prompt_file=(Join-Path $requestDirectory 'prompt.md'); handoff_file=(Join-Path $requestDirectory 'codex-handoff.md'); status='requested' }
$request | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $requestPath -Encoding UTF8
$rejectedRequest = [ordered]@{
    schema_version = 1
    provider = 'chatgpt-plus-visible-session'
    delegated_by = 'visual-design-agent'
    project_root = $requestRoot
    purpose = 'rejection-fixture'
    prompt_file = Join-Path $rejectedRequestDirectory 'prompt.md'
    handoff_file = Join-Path $rejectedRequestDirectory 'codex-handoff.md'
    status = 'requested'
}
$rejectedRequest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $rejectedRequestPath -Encoding UTF8
# Small valid PNG fixture: a 1x1 opaque pixel.
$png = [Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
[IO.File]::WriteAllBytes($outputPath, $png)
[IO.File]::WriteAllBytes($rejectedOutputPath, $png)
$preview = & $completion -RequestFile $requestPath -OutputImage $outputPath -QaVerdict accepted -QaMethod manual -QaSummary 'All required visual checks passed in the fixture review.' -QaChecks $checks
if ($preview.result -ne 'preview') { throw 'Expected acceptance preview result.' }
$missingCheckFailed = $false
try { & $completion -RequestFile $requestPath -OutputImage $outputPath -QaVerdict accepted -QaMethod manual -QaSummary 'Incomplete fixture.' -QaChecks @('content') | Out-Null } catch { $missingCheckFailed = $true }
if (-not $missingCheckFailed) { throw 'Expected incomplete visual QA checks to fail.' }
$applied = & $completion -RequestFile $requestPath -OutputImage $outputPath -QaVerdict accepted -QaMethod manual -QaSummary 'All required visual checks passed in the fixture review.' -QaChecks $checks -Apply
if ($applied.result -ne 'completed') { throw 'Expected acceptance completion result.' }
$completedRequest = Get-Content -LiteralPath $requestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($completedRequest.status -ne 'accepted') { throw 'Accepted request status was not persisted.' }
foreach ($path in @($applied.completion, $applied.visual_qa, $applied.provenance)) { if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing acceptance artifact: $path" } }
$rejected = & $completion -RequestFile $rejectedRequestPath -OutputImage $rejectedOutputPath -QaVerdict rejected -QaMethod manual -QaSummary 'The fixture contains a deliberately rejected visual result.' -QaChecks $checks -Issues 'Deliberate fixture rejection: label legibility is below the acceptance threshold.' -Apply
if ($rejected.result -ne 'completed') { throw 'Expected rejected completion result.' }
$rejectedRequestState = Get-Content -LiteralPath $rejectedRequestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($rejectedRequestState.status -ne 'rejected') { throw 'Rejected request status was not persisted.' }
Write-Host 'Image generation acceptance workflow test passed.'
