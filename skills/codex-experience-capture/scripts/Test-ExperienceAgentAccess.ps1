[CmdletBinding()]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$skill = Join-Path $root 'skills\codex-experience-capture\subskills\experience-agent-access\SKILL.md'
$script = Join-Path $root 'skills\codex-experience-capture\scripts\Invoke-ExperienceAgentAccess.ps1'

foreach ($path in @($skill, $script)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Required experience Agent access file is missing: $path"
    }
}

$text = Get-Content -LiteralPath $skill -Raw -Encoding UTF8
foreach ($required in @(
    'name: codex-experience-capture-experience-agent-access',
    'description:',
    'not a new Agent, owner, or controller',
    'Invoke-ExperienceAgentAccess.ps1',
    'RouteOwner',
    'GlobalStructure'
)) {
    if ($text -notmatch [regex]::Escape($required)) {
        throw "Experience Agent access skill is missing required text: $required"
    }
}

$parseErrors = $null
[System.Management.Automation.Language.Parser]::ParseFile($script, [ref]$null, [ref]$parseErrors) | Out-Null
if ($parseErrors) {
    throw "Experience Agent access script has PowerShell syntax errors: $($parseErrors | Out-String)"
}

$parent = [IO.Path]::GetFullPath((Join-Path $root '.runtime\tmp'))
$fixture = Join-Path $parent ('access-' + [guid]::NewGuid().ToString('N'))
if ((Test-Path -LiteralPath $fixture) -or (Test-Path -LiteralPath $parent) -and
    ([IO.File]::GetAttributes($parent) -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid test directory.' }
New-Item -ItemType Directory -Path $fixture -Force | Out-Null
try {
$result = & $script -RepositoryRoot $root -Access DescribeInterfaces -StateRoot $fixture | ConvertFrom-Json
if ($result.status -ne 'passed' -or $result.model -ne 'global-experience-agent') {
    throw 'Experience Agent access DescribeInterfaces smoke check did not return the Agent response.'
}
if ($result.authorization_decision.decision -ne 'allow') {
    throw 'Experience Agent access smoke check did not preserve interface authorization.'
}
$brief = & $script -RepositoryRoot $root -Access StartBrief -Goal 'Workflow automation' -StateRoot $fixture -Apply | ConvertFrom-Json
if ($brief.steps.Count -ne 1 -or $brief.steps[0].operation -ne 'StartWork' -or
    $brief.local_practice.status -notin @('ok','no-reports') -or -not (Test-Path -LiteralPath $brief.steps[0].receipt)) {
    throw 'The short startup receipt must retain discovery and the full evidence path.'
}
foreach ($access in 'StartAndRoute','StartAndRetrieve') {
    $arguments = @{Access=$access; RepositoryRoot=$root; Goal='Workflow automation'; StateRoot=$fixture; SessionId=$access}
    if ($access -eq 'StartAndRoute') { $arguments.Owner = 'codex-workflow-design' } else { $arguments.Query = 'Batch search' }
    $blocked = $false
    try { & $script @arguments | Out-Null } catch { $blocked = $_.Exception.Message -match 'requires an explicit goal and -Apply' }
    if (-not $blocked -or (Test-Path -LiteralPath (Join-Path $fixture $access))) { throw 'Combined access requires Apply.' }
    $response = & $script @arguments -Apply | ConvertFrom-Json
    $expected = if ($access -eq 'StartAndRoute') { 'RouteOwner' } else { 'RetrieveContext' }
    if ($response.status -ne 'passed' -or $response.steps.Count -ne 2 -or
        $response.steps[0].operation -ne 'StartWork' -or $response.steps[1].operation -ne $expected -or
        $response.local_practice.reuse.scripts[0].id -ne 'workflow-review') { throw 'Combined access lost an operation or local check.' }
    foreach ($step in $response.steps) {
        $receipt = Get-Content -LiteralPath $step.receipt -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($receipt.session_id -ne $access -or $receipt.save_point.id -ne $step.save_point -or
            -not $receipt.save_point.accepted -or $receipt.authorization_decision.decision -ne 'allow') {
            throw 'Combined access lost an original permission or save point.'
        }
    }
    if (($access -eq 'StartAndRoute' -and $response.route.owner -ne $arguments.Owner) -or
        ($access -eq 'StartAndRetrieve' -and $response.context.reuse.scripts[0].id -ne 'batch-practice')) {
        throw 'Combined access returned the wrong operation result.'
    }
    $blocked = $false
    try { & $script @arguments -Apply | Out-Null } catch { $blocked = $_.Exception.Message -match 'Session exists' }
    if (-not $blocked) { throw 'Existing state must never be overwritten by a combined start.' }
}
} finally {
    $checked = (Resolve-Path -LiteralPath $fixture).Path
    if ($checked -ne $fixture -or (Split-Path -Parent $checked) -ne $parent -or
        ([IO.File]::GetAttributes($checked) -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe fixture cleanup.' }
    Remove-Item -LiteralPath $checked -Recurse -Force
}

[pscustomobject][ordered]@{
    status = 'passed'
    model = 'experience-agent-access'
    skill = 'skills/codex-experience-capture/subskills/experience-agent-access/SKILL.md'
    script = 'skills/codex-experience-capture/scripts/Invoke-ExperienceAgentAccess.ps1'
    smoke = 'DescribeInterfaces'
    combinations = @('StartBrief','StartAndRoute','StartAndRetrieve')
} | ConvertTo-Json -Compress
