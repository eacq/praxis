[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$adapter = Join-Path $root 'agent\40-runtime\Get-AgentRuntimeSourceSnapshot.ps1'
$policyPath = Join-Path $root 'config\agent-collaboration-workspace-policy.json'
foreach ($path in @($adapter, $policyPath)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Runtime Source Adapter test input is missing: $path" }
}
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ($policy.runtime_source_adapters.cc_switch.mode -ne 'read-only-capability-discovery') { throw 'CC Switch adapter is not read-only.' }

$pythonCommand = Get-Command python -ErrorAction Stop
$python = $pythonCommand.Source
$testRoot = Join-Path $root ('.runtime\tmp\agent-runtime-source-' + [guid]::NewGuid().ToString('N'))
$validRoot = Join-Path $testRoot 'valid'
$missingRoot = Join-Path $testRoot 'missing'
$malformedRoot = Join-Path $testRoot 'malformed'
New-Item -ItemType Directory -Force -Path $validRoot, $missingRoot, $malformedRoot | Out-Null

try {
    $database = Join-Path $validRoot 'cc-switch.db'
    $fixtureCode = @'
import sqlite3
import sys

database = sys.argv[1]
connection = sqlite3.connect(database)
connection.executescript("""
PRAGMA user_version = 16;
CREATE TABLE providers (
    id TEXT,
    app_type TEXT,
    is_current INTEGER,
    in_failover_queue INTEGER,
    settings_config TEXT,
    meta TEXT,
    endpoint TEXT,
    future_column TEXT
);
INSERT INTO providers VALUES ('p1', 'codex', 1, 0, 'fixture-secret-settings', 'fixture-secret-meta', 'https://fixture-secret-endpoint.invalid', 'future-ok');
CREATE TABLE proxy_config (
    app_type TEXT,
    proxy_enabled INTEGER,
    auto_failover_enabled INTEGER,
    live_takeover_active INTEGER,
    future_proxy_column TEXT
);
INSERT INTO proxy_config VALUES ('codex', 0, 0, 0, 'future-ok');
CREATE TABLE skills (id TEXT, enabled_codex INTEGER, content TEXT);
INSERT INTO skills VALUES ('s1', 1, 'fixture-secret-skill-content');
CREATE TABLE mcp_servers (id TEXT, enabled_codex INTEGER, server_config TEXT);
INSERT INTO mcp_servers VALUES ('m1', 1, 'fixture-secret-server-config');
""")
connection.commit()
connection.close()
'@
    $fixtureCode | & $python - $database
    if ($LASTEXITCODE -ne 0) { throw 'Could not create the CC Switch SQLite fixture.' }

    $valid = & $adapter -RepositoryRoot $root -CcSwitchRoot $validRoot -SkipCodexProbe | ConvertFrom-Json
    $ccSwitch = @($valid.sources | Where-Object id -eq 'cc-switch')[0]
    if ($valid.model -ne 'agent-runtime-source-snapshot' -or $ccSwitch.status -ne 'available') { throw 'Valid CC Switch fixture was not available.' }
    if ($ccSwitch.schema_version -ne 16 -or $ccSwitch.managed_apps[0].provider_count -ne 1 -or $ccSwitch.codex_skill_count -ne 1 -or $ccSwitch.codex_mcp_count -ne 1) { throw 'Safe CC Switch aggregate evidence was not projected.' }
    if (-not $valid.authority.plan_only -or $valid.authority.provider_switch_authorized -or $valid.authority.credential_access_authorized) { throw 'Runtime Source Adapter expanded authority.' }
    if (-not $valid.privacy.read_only -or $valid.privacy.credentials_read -or $valid.privacy.provider_payloads_read -or $valid.privacy.endpoint_urls_read -or $valid.privacy.request_logs_read) { throw 'Runtime Source Adapter privacy contract failed.' }

    $validText = $valid | ConvertTo-Json -Depth 20
    foreach ($secret in @('fixture-secret-settings','fixture-secret-meta','fixture-secret-endpoint','fixture-secret-skill-content','fixture-secret-server-config')) {
        if ($validText -match [regex]::Escape($secret)) { throw "Runtime Source Adapter leaked forbidden fixture data: $secret" }
    }

    $missing = & $adapter -RepositoryRoot $root -CcSwitchRoot $missingRoot -SkipCodexProbe | ConvertFrom-Json
    $missingCcSwitch = @($missing.sources | Where-Object id -eq 'cc-switch')[0]
    if ($missing.status -ne 'degraded' -or $missingCcSwitch.status -ne 'unavailable') { throw 'Missing CC Switch source did not degrade safely.' }

    [IO.File]::WriteAllBytes((Join-Path $malformedRoot 'cc-switch.db'), [byte[]](1,2,3,4,5))
    $malformed = & $adapter -RepositoryRoot $root -CcSwitchRoot $malformedRoot -SkipCodexProbe | ConvertFrom-Json
    $malformedCcSwitch = @($malformed.sources | Where-Object id -eq 'cc-switch')[0]
    if ($malformed.status -ne 'degraded' -or $malformedCcSwitch.status -ne 'degraded') { throw 'Malformed CC Switch source did not degrade safely.' }

    [pscustomobject][ordered]@{
        status = 'passed'
        model = 'agent-runtime-source-adapter-test'
        schema_version = $ccSwitch.schema_version
        safe_provider_count = $ccSwitch.managed_apps[0].provider_count
        secret_redaction = $true
        unknown_column_tolerance = $true
        missing_source_degradation = $true
        malformed_source_degradation = $true
        provider_switch_authorized = $false
    } | ConvertTo-Json -Depth 5
} finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
