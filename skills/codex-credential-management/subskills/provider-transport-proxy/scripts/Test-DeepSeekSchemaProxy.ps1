[CmdletBinding()]
param([string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..\..')).Path)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$proxyPy = Join-Path $scriptDir 'deepseek_schema_proxy.py'
$testPy = Join-Path $scriptDir 'Test-DeepSeekSchemaProxy.py'
$fixture = Join-Path $scriptDir 'fixtures\automation-update-parameters-schema.json'
$routing = Join-Path $scriptDir 'routing.json'
foreach ($p in @($proxyPy, $testPy, $fixture, $routing)) {
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { throw "Missing $p" }
}
$pyOut = & python -B $testPy $proxyPy $fixture $routing 2>&1
if ($LASTEXITCODE -ne 0) { throw "DeepSeek schema proxy test failed: $pyOut" }
$result = $pyOut | ConvertFrom-Json
if ([int]$result.assertion_count -le 0) { throw 'No provider schema assertions were executed.' }
if (-not $result.passed) { throw "Provider-transport-proxy assertions failed: $($result.failures -join '; ')" }
$secretScan = Get-ChildItem -LiteralPath (Join-Path $scriptDir '..') -Recurse -File |
    Where-Object { $_.Extension -in '.ps1','.py','.json','.md' } |
    Select-String -Pattern 'experimental_bearer_token\s*=\s*"[^"]+"|sk-[A-Za-z0-9]{20,}' -List
if ($secretScan) { throw "Secret literal found in provider-transport-proxy skill: $($secretScan.Path)" }
[pscustomobject]@{
    schema_version = 1
    result = 'provider-transport-proxy-test'
    status = 'passed'
    fixture = 'automation-update-parameters-schema.json'
    assertion_count = [int]$result.assertion_count
    failure_count = @($result.failures).Count
    goal = 'avoid Invalid schema for function automation_update: got type null'
    secret_scan = 'passed'
} | ConvertTo-Json -Depth 4
