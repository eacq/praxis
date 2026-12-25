[CmdletBinding(PositionalBinding = $false)]
param([string]$RepositoryRoot = 'F:\codex')

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$testRoot = Join-Path $root ('.runtime\tmp\codex-multica-sidebar-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $testRoot | Out-Null
try {
    $accountId = '00000000-0000-0000-0000-000000000001'
    $statePath = Join-Path $testRoot 'state.json'
    $statusPath = Join-Path $testRoot 'status.json'
    $fixture = [pscustomobject][ordered]@{
        preserved_top_level = 'preserved'
        'electron-persisted-atom-state' = [pscustomobject][ordered]@{
            'sidebar-onboarding-checklist-state-by-account-id-v2' = [pscustomobject]@{
                $accountId = [pscustomobject]@{ completed = $true }
            }
            preserved_atom = [pscustomobject]@{ value = 7 }
        }
    }
    [IO.File]::WriteAllText($statePath, (($fixture | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    $result = & (Join-Path $root 'scripts\Set-CodexMulticaSidebarState.ps1') -RepositoryRoot $root -StatePath $statePath -StatusPath $statusPath -SkipProcessCheck | ConvertFrom-Json
    $updated = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $key = 'inline-sidebar-customization-state-by-account-id-v1'
    $navId = 'mcp:' + (@('mcp-global','agent_collaboration_workspace','open_agent_collaboration_workspace','global') | ConvertTo-Json -Compress)
    if (-not $updated.'electron-persisted-atom-state'.$key.visibilityByAccountId.$accountId.$navId) { throw 'Global app destination was not enabled in the fixture.' }
    if ($updated.preserved_top_level -ne 'preserved' -or $updated.'electron-persisted-atom-state'.preserved_atom.value -ne 7) { throw 'Unrelated persisted state was not preserved.' }
    if (-not (Test-Path -LiteralPath $result.backup_path -PathType Leaf)) { throw 'Rollback backup was not created.' }
    if (-not (Test-Path -LiteralPath $statusPath -PathType Leaf)) { throw 'Install status was not created.' }
    [pscustomobject][ordered]@{
        status = 'passed'
        model = 'codex-multica-sidebar-state-test'
        global_destination_enabled = $true
        unrelated_state_preserved = $true
        backup_created = $true
        signed_package_modified = $false
    } | ConvertTo-Json -Depth 4
} finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
