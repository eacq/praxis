[CmdletBinding()]
param(
    [string]$RepositoryRoot
)

$ErrorActionPreference = 'Stop'
if (-not $PSBoundParameters.ContainsKey('RepositoryRoot')) {
    $RepositoryRoot = Join-Path $PSScriptRoot '..\..\..'
}
$skillPath = Join-Path $RepositoryRoot 'skills\codex-image-workflow\SKILL.md'
$requestScriptPath = Join-Path $RepositoryRoot 'skills\codex-image-workflow\scripts\New-ChatGPTImageRequest.ps1'
$text = Get-Content -LiteralPath $skillPath -Raw -Encoding UTF8
$requestScript = Get-Content -LiteralPath $requestScriptPath -Raw -Encoding UTF8
$normalized = [regex]::Replace($text, '\s+', ' ').Trim()
$required = @(
    'image_gen',
    'default backend',
    'visually inspect the actual result',
    'successful tool completion alone is never image acceptance evidence',
    'every image generation or image-edit request',
    'visual-design-agent',
    'DelegateSubagent',
    'parent must not call an image backend',
    'provenance',
    'privacy'
)
foreach ($phrase in $required) {
    if (-not $normalized.Contains($phrase)) { throw "Image workflow is missing required route or QA contract: $phrase" }
}
if ($normalized -notmatch 'unavailable, lacks a required function, or the user explicitly requests another backend') {
    throw 'Image workflow does not bound fallback from the built-in image generation route.'
}
foreach ($phrase in @('DelegatedBy', 'ValidateSet(''visual-design-agent'')', 'delegated_by')) {
    if (-not $requestScript.Contains($phrase)) { throw "ChatGPT Plus request script is missing delegated child gate: $phrase" }
}
foreach ($phrase in @('Complete-ImageGenerationRequest.ps1', 'visual QA', 'completion.json', 'visual-qa.json')) {
    if (-not $normalized.Contains($phrase)) { throw "Image workflow is missing completion-loop contract: $phrase" }
}
Write-Host 'Image generation route and visual self-check contract test passed.'
