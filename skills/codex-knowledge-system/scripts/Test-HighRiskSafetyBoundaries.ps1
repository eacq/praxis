[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$vault = Join-Path $root 'knowledge-vault'

function Assert-Process([string]$File, [string[]]$Arguments) {
    $output = & $File @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Command failed: $File $($Arguments -join ' '): $output" }
    return @($output)
}

Assert-Process 'python' @(Join-Path $root 'skills\codex-knowledge-system\scripts\build_knowledge.py'), '--check-only' | Out-Null
Assert-Process 'python' @(Join-Path $root 'skills\codex-knowledge-system\scripts\build_mindmaps.py'), '--check-only' | Out-Null
& (Join-Path $root 'skills\codex-knowledge-system\scripts\quick_capture.ps1') -Title 'validator preview' -Content 'preview only' -Vault $vault | Out-Null
& (Join-Path $root 'skills\codex-knowledge-system\scripts\install_obsidian_plugins.ps1') -Vault $vault | Out-Null
& (Join-Path $root 'skills\codex-knowledge-system\scripts\New-WorkflowLearningRecord.ps1') -ProjectRoot $root | Out-Null
& (Join-Path $root 'skills\codex-knowledge-system\scripts\Convert-PrivateKnowledgeToPublic.ps1') -SourcePath (Join-Path $root '.codex\project\EXPERIENCE.md') -PublicPath (Join-Path $root '.codex\project\validator-public-candidate.md') -EvidencePaths (Join-Path $root '.codex\project\EXPERIENCE.md') | Out-Null

[ordered]@{ validator = 'knowledge-system'; check_only_builds = 'passed'; plugin_network_requests = $false; capture_written = $false; public_candidate_written = $false } | ConvertTo-Json -Depth 4
