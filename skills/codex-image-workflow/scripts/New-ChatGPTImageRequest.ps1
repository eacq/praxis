[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('visual-design-agent')]
    [string]$DelegatedBy,
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$Prompt,
    [string]$PromptFile,
    [string]$Template,
    [string[]]$Set = @(),
    [string]$Purpose = 'project visual',
    [string]$AspectRatio = 'unspecified',
    [string]$Destination = 'unspecified',
    [string]$ChatGPTUrl = 'https://chatgpt.com/',
    [switch]$OpenBrowser,
    [switch]$CopyPromptToClipboard,
    [switch]$InvokeCodexCli
)

$ErrorActionPreference = 'Stop'
$privatePattern = '(?i)(api[_-]?key|access[_-]?token|bearer\s+[A-Za-z0-9._-]+|token|secret|password|cookie|auth\.json|private[_-]?key|[A-Za-z]:\\Users\\|https?://[^/\s]+@)'

function Assert-NoPrivateImageInput([string]$Label, [string]$Value) {
    if ($Value -and $Value -match $privatePattern) {
        throw "Image request $Label contains private or credential-like content; summarize it before generation."
    }
}

function Get-SafeFileName([string]$Value) {
    $name = ($Value -replace '[^\p{L}\p{Nd}\._-]+', '-').Trim('-')
    if (-not $name) { return 'chatgpt-image-request' }
    if ($name.Length -gt 64) { return $name.Substring(0, 64).Trim('-') }
    return $name
}

function Get-TemplatePath([string]$TemplateName) {
    $templateRoot = Join-Path $PSScriptRoot '..\prompt-templates'
    $candidate = Join-Path $templateRoot "$TemplateName.md"
    if (Test-Path -LiteralPath $candidate) { return (Resolve-Path -LiteralPath $candidate).Path }
    throw "Template not found: $TemplateName"
}

function ConvertTo-VariableMap([string[]]$Assignments) {
    $map = @{}
    foreach ($assignment in $Assignments) {
        $parts = $assignment -split '=', 2
        if ($parts.Count -ne 2 -or -not $parts[0]) {
            throw "Template variables must use key=value syntax: $assignment"
        }
        $map[$parts[0]] = $parts[1]
    }
    return $map
}

function Expand-Template([string]$TemplateText, [hashtable]$Variables) {
    $expanded = $TemplateText
    foreach ($key in $Variables.Keys) {
        $pattern = '{{' + [regex]::Escape($key) + '}}'
        $value = [string]$Variables[$key]
        $expanded = [regex]::Replace($expanded, $pattern, { param($match) $value })
    }
    return $expanded
}

function Resolve-PromptText {
    if ($PromptFile) {
        if (-not (Test-Path -LiteralPath $PromptFile)) { throw "Prompt file not found: $PromptFile" }
        return Get-Content -Raw -LiteralPath $PromptFile -Encoding UTF8
    }
    if ($Template) {
        $templatePath = Get-TemplatePath $Template
        $templateText = Get-Content -Raw -LiteralPath $templatePath -Encoding UTF8
        $variables = ConvertTo-VariableMap $Set
        $required = @([regex]::Matches($templateText, '\{\{([A-Za-z_][A-Za-z0-9_-]*)\}\}') |
            ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        if ($required -contains 'aspect_ratio') {
            $templateRatio = ([string]$variables['aspect_ratio']).Trim()
            $optionRatio = ([string]$AspectRatio).Trim()
            $hasOptionRatio = -not [string]::IsNullOrWhiteSpace($optionRatio) -and $optionRatio -ne 'unspecified'
            if ($templateRatio -and $hasOptionRatio -and $templateRatio -ne $optionRatio) {
                throw 'Conflicting aspect ratio inputs: use the same value or specify it only once.'
            }
            if (-not $templateRatio -and $hasOptionRatio) { $templateRatio = $optionRatio }
            if ($templateRatio) {
                $variables['aspect_ratio'] = $templateRatio
                $script:EffectiveAspectRatio = $templateRatio
            }
        }
        $missing = @($required | Where-Object {
            -not $variables.ContainsKey($_) -or [string]::IsNullOrWhiteSpace([string]$variables[$_])
        })
        if ($missing.Count -gt 0) {
            throw ('Missing template fields for {0}: {1}. Use -Set key=value.' -f $Template, ($missing -join ', '))
        }
        return Expand-Template $templateText $variables
    }
    if ($Prompt) { return $Prompt }
    throw 'Provide one of -Prompt, -PromptFile, or -Template.'
}

function Resolve-OutputDestination([string]$Value, [string]$Root) {
    if (-not $Value -or $Value -eq 'unspecified') { return 'unspecified' }
    $candidate = if ([IO.Path]::IsPathRooted($Value)) { $Value } else { Join-Path $Root $Value }
    $resolved = [IO.Path]::GetFullPath($candidate)
    $rootPrefix = $Root.TrimEnd('\') + '\'
    if ($resolved.Equals($Root, [StringComparison]::OrdinalIgnoreCase) -or -not $resolved.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Destination must resolve inside ProjectRoot: $Value"
    }
    return $resolved
}

function ConvertTo-ProjectRelativePath([string]$Value, [string]$Root) {
    if (-not $Value -or $Value -eq 'unspecified') { return 'project-local destination recorded in request.json' }
    return $Value.Substring($Root.Length).TrimStart('\') -replace '\\', '/'
}

function Get-RecordedPromptSource([string]$Value, [string]$Root) {
    if (-not $Value) { return $null }
    $candidate = [IO.Path]::GetFullPath($Value)
    $rootPrefix = $Root.TrimEnd('\') + '\'
    if ($candidate.StartsWith($rootPrefix, [StringComparison]::OrdinalIgnoreCase)) {
        return $candidate.Substring($Root.Length).TrimStart('\') -replace '\\', '/'
    }
    return 'external-source-redacted'
}

function Invoke-CodexImageHandoff([string]$HandoffPath) {
    $command = Get-Command codex.exe -ErrorAction SilentlyContinue
    if (-not $command) { $command = Get-Command codex -ErrorAction SilentlyContinue }
    if (-not $command) { return 'codex-cli-not-found' }

    $handoff = Get-Content -Raw -LiteralPath $HandoffPath -Encoding UTF8
    try {
        & $command.Source exec --skip-git-repo-check --ask-for-approval never $handoff
        if ($LASTEXITCODE -eq 0) { return 'codex-cli-invoked' }
        return "codex-cli-exit-$LASTEXITCODE"
    }
    catch {
        return "codex-cli-error: $($_.Exception.Message)"
    }
}

$root = [IO.Path]::GetFullPath($ProjectRoot).TrimEnd('\')
if (-not (Test-Path -LiteralPath $root -PathType Container)) { throw "ProjectRoot does not exist: $ProjectRoot" }
Assert-NoPrivateImageInput 'prompt file path' $PromptFile
$script:EffectiveAspectRatio = $AspectRatio
$resolvedPrompt = Resolve-PromptText
Assert-NoPrivateImageInput 'prompt' $resolvedPrompt
Assert-NoPrivateImageInput 'purpose' $Purpose
Assert-NoPrivateImageInput 'aspect ratio' $AspectRatio
$resolvedDestination = Resolve-OutputDestination $Destination $root
$handoffDestination = ConvertTo-ProjectRelativePath $resolvedDestination $root
$recordedPromptSource = Get-RecordedPromptSource $PromptFile $root
$timestamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
$requestId = '{0}-{1}' -f $timestamp, ([Guid]::NewGuid().ToString('N').Substring(0, 12))
$requestName = Get-SafeFileName $Purpose
$requestDir = Join-Path $root ".codex\images\chatgpt-plus\$requestId-$requestName"
New-Item -ItemType Directory -Path $requestDir -ErrorAction Stop | Out-Null

$promptPath = Join-Path $requestDir 'prompt.md'
$requestPath = Join-Path $requestDir 'request.json'
$handoffPath = Join-Path $requestDir 'codex-handoff.md'

$promptText = @"
# ChatGPT Plus Image Prompt

Purpose: $Purpose
Aspect ratio: $script:EffectiveAspectRatio
Destination: $resolvedDestination
Template: $Template

## Prompt

$resolvedPrompt
"@
Set-Content -LiteralPath $promptPath -Value $promptText -Encoding UTF8

$handoffText = @"
# Codex Image Generation Handoff

Delegated by: $DelegatedBy

Use the logged-in OpenAI/ChatGPT state available to this Codex environment. Read the prompt below, generate one raster image, and save the selected output to:

$handoffDestination

Do not read, export, copy, or store browser cookies, access tokens, passwords, browser profile files, or ChatGPT conversation exports.

Prompt file: prompt.md (same request directory)

## Prompt

$resolvedPrompt
"@
Set-Content -LiteralPath $handoffPath -Value $handoffText -Encoding UTF8

$requestRecord = [ordered]@{
    schema_version = 1
    request_id = $requestId
    provider = 'chatgpt-plus-visible-session'
    delegated_by = $DelegatedBy
    project_root = $root
    purpose = $Purpose
    aspect_ratio = $script:EffectiveAspectRatio
    destination = $resolvedDestination
    template = $Template
    source_prompt_file = $recordedPromptSource
    prompt_file = $promptPath
    handoff_file = $handoffPath
    credential_boundary = 'use existing visible ChatGPT browser login only; do not read or store cookies, tokens, passwords, or account files'
    codex_cli_status = 'not-requested'
    created_at = [DateTime]::UtcNow.ToString('o')
    status = 'requested'
}
$requestRecord | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $requestPath -Encoding UTF8

$codexCliStatus = 'not-requested'
if ($InvokeCodexCli) {
    $codexCliStatus = Invoke-CodexImageHandoff $handoffPath
}
$requestRecord.codex_cli_status = $codexCliStatus
$requestRecord.cli_completed_at = [DateTime]::UtcNow.ToString('o')
$requestRecord | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $requestPath -Encoding UTF8

if ($CopyPromptToClipboard) {
    Set-Clipboard -Value $resolvedPrompt
}

if ($OpenBrowser) {
    Start-Process $ChatGPTUrl
}

[pscustomobject]@{
    request_id = $requestId
    request = $requestPath
    delegated_by = $DelegatedBy
    prompt = $promptPath
    handoff = $handoffPath
    opened_browser = [bool]$OpenBrowser
    copied_prompt = [bool]$CopyPromptToClipboard
    codex_cli_status = $codexCliStatus
}
