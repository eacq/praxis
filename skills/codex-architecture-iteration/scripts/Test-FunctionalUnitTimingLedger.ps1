[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
)

$ErrorActionPreference = 'Stop'
$fixture = & (Join-Path $RepositoryRoot 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $RepositoryRoot -Kind tmp -ChildPath ('functional-unit-timing-ledger-' + [guid]::NewGuid().ToString('N')) -Create
try {
    $projectDir = Join-Path $fixture '.codex\project'
    $timingDir = Join-Path $projectDir 'timing-analysis'
    New-Item -ItemType Directory -Force -Path $timingDir | Out-Null

    $topology = [ordered]@{
        architecture_fit_review = [ordered]@{
            rows = @(
                [ordered]@{ unit_type='functional'; path='scripts/Observed.ps1'; content_hash=('a'*64); inferred_owner='owner-a'; timing_metrics=[ordered]@{ status='unobserved'; mapped_operation_count=0; mapped_operations=@() } },
                [ordered]@{ unit_type='functional'; path='scripts/Unobserved.ps1'; inferred_owner='owner-b'; timing_metrics=[ordered]@{ status='unobserved'; mapped_operation_count=0; mapped_operations=@() } }
            )
        }
    }
    $inventory = [ordered]@{
        functional_units = @(
            [ordered]@{
                path = 'scripts\Observed.ps1'
                content_hash = ('a'*64)
                timing_metrics = [ordered]@{
                    schema_version = 1
                    status = 'observed'
                    composite_time_seconds = 12.5
                    mean_time_seconds = 6.25
                    max_time_seconds = 8.0
                    sample_count = 2
                    mapped_operation_count = 1
                    mapped_operations = @('FixtureOperation')
                    source = 'session-timing-ledger'
                    is_estimate = $false
                    note = 'fixture observation'
                }
            }
        )
    }
    $topologyPath = Join-Path $projectDir 'unit-topology-review.json'
    $inventoryPath = Join-Path $timingDir 'experience-agent-functional-unit-inventory.json'
    [IO.File]::WriteAllText($topologyPath, (($topology | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText($inventoryPath, (($inventory | ConvertTo-Json -Depth 10) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))

    $result = & (Join-Path $RepositoryRoot 'skills\codex-architecture-iteration\scripts\Invoke-FunctionalUnitTimingLedger.ps1') -ProjectRoot $fixture -TopologyPath $topologyPath -ObservedInventoryPath $inventoryPath -Apply | ConvertFrom-Json
    if ($result.total_functional_units -ne 2 -or $result.observed_functional_units -ne 1 -or $result.baseline_required_functional_units -ne 1) {
        throw 'Timing ledger did not retain one observed unit and one explicit unobserved unit.'
    }
    $observed = @($result.functional_units | Where-Object path -eq 'scripts/Observed.ps1')
    if ($observed.Count -ne 1 -or $observed[0].timing_metrics.status -ne 'observed' -or $observed[0].timing_metrics.composite_time_seconds -ne 12.5 -or $observed[0].observed_evidence_source -ne 'session-timing-ledger') {
        throw 'Observed timing evidence was not preserved by canonical path.'
    }
    $unobserved = @($result.functional_units | Where-Object path -eq 'scripts/Unobserved.ps1')
    if ($unobserved.Count -ne 1 -or $unobserved[0].timing_metrics.status -ne 'unobserved' -or $null -ne $unobserved[0].timing_metrics.composite_time_seconds) {
        throw 'Unmatched functional unit did not retain explicit null timing.'
    }
    foreach ($case in 'wrong-version','legacy','estimate','ambiguous') {
        $stale = $inventory | ConvertTo-Json -Depth 10 | ConvertFrom-Json
        switch ($case) {
            'wrong-version' { $stale.functional_units[0].content_hash = 'b'*64 }
            'legacy' { $stale.functional_units[0].PSObject.Properties.Remove('content_hash') }
            'estimate' { $stale.functional_units[0].timing_metrics.is_estimate = $true }
            'ambiguous' { $stale.functional_units += $stale.functional_units[0] }
        }
        $stale | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $inventoryPath -Encoding UTF8
        $checked = & (Join-Path $RepositoryRoot 'skills\codex-architecture-iteration\scripts\Invoke-FunctionalUnitTimingLedger.ps1') -ProjectRoot $fixture | ConvertFrom-Json
        if ($checked.observed_functional_units -or $checked.historical_only_count -ne 1 -or $null -ne $checked.functional_units[0].timing_metrics.composite_time_seconds) {
            throw "Invalid $case timing leaked into the current ledger."
        }
    }
    Write-Host 'Functional-unit timing ledger evidence-retention test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
