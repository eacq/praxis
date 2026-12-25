# Import one synthetic mode twice. Never read a real user profile or import a tool.
[CmdletBinding()]
param([string]$Root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path)
$ErrorActionPreference = 'Stop'
$scratch = & (Join-Path $Root 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $Root -Kind tmp -Create
$fixture = Join-Path $scratch ("import-test-" + [Guid]::NewGuid().ToString('N'))
$package = 'codex-fixture'
$stub = Join-Path $fixture 'local/skills/example'
$dest = Join-Path $fixture 'skills/codex-fixture/subskills/imported-codex-home/example'
$entry = Join-Path $Root 'scripts/Migrate-CodexHomeSkills.ps1'
$params = @{RepositoryRoot=$fixture;CodexHome=(Join-Path $fixture 'local');Confirm=$false}
$utf = [Text.UTF8Encoding]::new($false)
function Write-ImportFixture([string]$Relative, [string]$Text) {
    $path = Join-Path $fixture $Relative
    New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
    [IO.File]::WriteAllText($path, $Text, $utf)
}
try {
    Write-ImportFixture 'module-registry.json' '{"modules":[{"name":"codex-fixture","status":"active"}]}'
    Write-ImportFixture 'config/local-skill-consolidation.json' '{"packages":{"example":"codex-fixture"},"exclusions":{"directories":[],"files":[".env"],"extensions":[]},"excluded_roots":[]}'
    Write-ImportFixture 'config/agent-skill-invocation-policy.json' '{"discovery":{"default":"active-owners","internal":"explicit-or-owner","implicit_exceptions":{},"retired_routes":{}}}'
    Write-ImportFixture "skills/$package/SKILL.md" (@('---','name: codex-fixture','description: Fixture','---','Owner') -join [Environment]::NewLine)
    foreach ($file in 'scripts/validate_skills.py', 'skills/codex-skill-packaging/scripts/skill_discovery.py') {
        Write-ImportFixture $file ([IO.File]::ReadAllText((Join-Path $Root $file)))
    }
    $text = @('---','name: example','description: Fixture','---','Body') -join [Environment]::NewLine
    Write-ImportFixture 'local/skills/example/SKILL.md' $text
    Write-ImportFixture 'local/skills/example/.env' 'excluded fixture'
    & $entry @params -WhatIf -Apply | Out-Null
    if ((Test-Path $dest) -or (Test-Path (Join-Path $fixture 'local/private-skill-config'))) { throw 'Preview wrote a file.' }
    $original = (Get-FileHash -LiteralPath "$stub/SKILL.md").Hash
    foreach ($attempt in 1,2) {
        & $entry @params -Apply | Out-Null
        if ((Test-Path $stub) -or (Test-Path "$dest/upstream/.env")) { throw 'Unverified transfer.' }
        if ((Get-FileHash -LiteralPath "$dest/upstream/SKILL.md").Hash -ne $original) { throw 'Unexpected content change.' }
        foreach ($rel in 'agents/openai.yaml','upstream/agents/openai.yaml') {
            if ((Get-Content -Raw -LiteralPath (Join-Path $dest $rel)) -notmatch 'allow_implicit_invocation: false') {
                throw 'An imported entry was exposed.'
            }
        }
        $receipt = Get-Content -Raw -LiteralPath "$fixture/local/private-skill-config/global-experience-skill-migration.json" |
            ConvertFrom-Json
        $archive = Join-Path $receipt.backup_root 'example'
        if (-not (Test-Path "$archive/.env") -or (Get-FileHash -LiteralPath "$archive/SKILL.md").Hash -ne $original) {
            throw 'Missing rollback source.'
        }
        Copy-Item -LiteralPath $archive -Destination $stub -Recurse
    }
    Write-ImportFixture 'local/skills/example/SKILL.md' "$text changed"
    $refused = $false
    try { & $entry @params -Apply | Out-Null } catch {
        if ($_.Exception.Message -notlike 'Existing imported package differs*') { throw }
        $refused = $true
    }
    if (-not $refused -or -not (Test-Path $stub) -or (Get-FileHash "$dest/upstream/SKILL.md").Hash -ne $original) {
        throw 'Source mismatch was not preserved.'
    }
    Write-Host 'Scoped import preview, repeated import, recovery, private data and conflict checks passed.'
} finally {
    if (Test-Path -LiteralPath $fixture) {
        $actual = (Resolve-Path -LiteralPath $fixture).Path
        $base = (Resolve-Path -LiteralPath $scratch).Path
        if ((Split-Path -Parent $actual) -ne $base -or (Split-Path -Leaf $actual) -notmatch '^import-test-[a-f0-9]{32}$' -or
            (Get-Item -LiteralPath $actual).LinkType) { throw 'Unexpected scratch location.' }
        Remove-Item -LiteralPath $actual -Recurse -Force
    }
}
