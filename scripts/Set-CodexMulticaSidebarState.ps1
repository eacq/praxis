[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [switch]$WaitForCodexExit,
    [string]$StatePath = '',
    [string]$StatusPath = '',
    [switch]$SkipProcessCheck
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$defaultStatePath = Join-Path $env:USERPROFILE '.codex\.codex-global-state.json'
if (-not $StatePath) { $StatePath = $defaultStatePath }
if (-not $StatusPath) { $StatusPath = Join-Path $root '.codex\project\agent-collaboration-workspace\sidebar-install-status.json' }
$statePath = [IO.Path]::GetFullPath($StatePath)
$statusPath = [IO.Path]::GetFullPath($StatusPath)
$isFixture = $statePath.StartsWith($root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)
if ($statePath -ne [IO.Path]::GetFullPath($defaultStatePath) -and -not $isFixture) { throw 'A custom StatePath must remain inside RepositoryRoot.' }
if ($SkipProcessCheck -and -not $isFixture) { throw 'SkipProcessCheck is permitted only for a repository-local fixture.' }

if ($SkipProcessCheck) {
    # Repository-local validation fixture only.
} elseif ($WaitForCodexExit) {
    while (@(Get-Process -Name ChatGPT -ErrorAction SilentlyContinue).Count -gt 0) { Start-Sleep -Seconds 2 }
} elseif (@(Get-Process -Name ChatGPT -ErrorAction SilentlyContinue).Count -gt 0) {
    throw 'Codex is running. Use -WaitForCodexExit or close Codex before changing persisted sidebar state.'
}

$probe = & (Join-Path $root 'scripts\Probe-CodexMulticaShell.ps1') | ConvertFrom-Json
if (-not $probe.capability_supported) { throw 'Codex host capability probe failed; sidebar state was not changed.' }
if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { throw 'Codex global state file was not found.' }

$stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
$backupRoot = Join-Path $root ('.codex\project\agent-collaboration-workspace\backups\' + $stamp)
New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
$backupPath = Join-Path $backupRoot '.codex-global-state.json'
Copy-Item -LiteralPath $statePath -Destination $backupPath -Force

$state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
$atoms = $state.'electron-persisted-atom-state'
if (-not $atoms) { throw 'Codex persisted atom state is missing.' }
$accountSource = $atoms.'sidebar-onboarding-checklist-state-by-account-id-v2'
if (-not $accountSource) { $accountSource = $atoms.'electron:onboarding-conversational-completed-by-account-id' }
$accountIds = @($accountSource.PSObject.Properties.Name)
if ($accountIds.Count -eq 0) { $accountIds = @('anonymous') }
if ($accountIds.Count -ne 1) { throw 'Sidebar auto-enable requires exactly one active account state; no state was changed.' }
$accountId = $accountIds[0]

$stateKey = 'inline-sidebar-customization-state-by-account-id-v1'
$customization = $atoms.$stateKey
if (-not $customization) {
    $customization = [pscustomobject][ordered]@{ orderByAccountId = [pscustomobject]@{}; version = 1; visibilityByAccountId = [pscustomobject]@{} }
    $atoms | Add-Member -NotePropertyName $stateKey -NotePropertyValue $customization
}
if (-not $customization.orderByAccountId) { $customization | Add-Member -NotePropertyName orderByAccountId -NotePropertyValue ([pscustomobject]@{}) -Force }
if (-not $customization.visibilityByAccountId) { $customization | Add-Member -NotePropertyName visibilityByAccountId -NotePropertyValue ([pscustomobject]@{}) -Force }

$navParts = @('mcp-global', 'agent_collaboration_workspace', 'open_agent_collaboration_workspace', 'global')
$navId = 'mcp:' + ($navParts | ConvertTo-Json -Compress)
$visibility = $customization.visibilityByAccountId.$accountId
if (-not $visibility) {
    $visibility = [pscustomobject]@{}
    $customization.visibilityByAccountId | Add-Member -NotePropertyName $accountId -NotePropertyValue $visibility
}
$visibility | Add-Member -NotePropertyName $navId -NotePropertyValue $true -Force

$tempPath = $statePath + '.agent-collaboration.tmp'
[IO.File]::WriteAllText($tempPath, (($state | ConvertTo-Json -Depth 100 -Compress) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
$verified = Get-Content -LiteralPath $tempPath -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not $verified.'electron-persisted-atom-state'.$stateKey.visibilityByAccountId.$accountId.$navId) {
    Remove-Item -LiteralPath $tempPath -Force
    throw 'Sidebar state verification failed; the original state remains unchanged.'
}
Move-Item -LiteralPath $tempPath -Destination $statePath -Force

$result = [pscustomobject][ordered]@{
    status = 'enabled'
    model = 'codex-multica-sidebar-state'
    applied_at = [DateTime]::UtcNow.ToString('o')
    nav_id = $navId
    account_scope = 'single-active-account'
    backup_path = $backupPath
    package_version = $probe.package_version
    app_asar_sha256 = $probe.app_asar_sha256
    signed_package_modified = $false
    restart_required = $true
}
$statusParent = Split-Path -Parent $statusPath
if (-not (Test-Path -LiteralPath $statusParent -PathType Container)) { New-Item -ItemType Directory -Force -Path $statusParent | Out-Null }
[IO.File]::WriteAllText($statusPath, (($result | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
$result | ConvertTo-Json -Depth 5
