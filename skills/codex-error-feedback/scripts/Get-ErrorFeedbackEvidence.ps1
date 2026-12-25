[CmdletBinding()]
param([Parameter(Mandatory)][string[]]$ProjectRoot,[switch]$SummaryOnly)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ErrorFeedbackClassification.ps1')
$inventory = Read-ErrorFeedbackInventory $ProjectRoot
$identified = @($inventory.groups | Where-Object id)
$result = [ordered]@{
    schema_version = 1
    status = if ($inventory.unreadable -or $inventory.missing_ledgers) { 'incomplete' } else { 'read' }
    file_count = $inventory.files
    unreadable_count = $inventory.unreadable
    missing_ledgers = $inventory.missing_ledgers
    distinct_report_ids = $identified.Count
    unidentified_count = $inventory.groups.Count - $identified.Count
    multiple_copy_ids = @($identified | Where-Object { $_.copies.Count -gt 1 }).Count
    multiple_version_ids = @($identified | Where-Object { $_.versions -gt 1 }).Count
    conflicting_status_ids = @($identified | Where-Object status_conflict).Count
    rule = 'Report IDs group copies. A symptom or matching file does not prove a recurrence. Review divergent versions and unnumbered files separately.'
}
if (-not $SummaryOnly) {
    $result.groups = @(foreach ($item in $inventory.groups) {
        [ordered]@{
            report_id=$item.id;version_count=$item.versions;status_conflict=$item.status_conflict
            review_required=$item.review_required
            observations=@(foreach ($copy in $item.copies) {
                $report = $copy.report
                $status = if ($report.status -in @('observed','triaged','verified','fixed','repaired','resolved','blocked-external-dependency')) {
                    [string]$report.status
                } else { 'unknown' }
                [ordered]@{
                    project_ref=$copy.project;source_ref=$copy.source;sha256=$copy.version;status=$status
                    incident_ref=if ($report.incident_fingerprint) { Get-ErrorFeedbackHash ([string]$report.incident_fingerprint) 64 } else { $null }
                    attempt_count=if ($null -ne $report.repair_attempt_history) { @($report.repair_attempt_history).Count } else { $null }
                    task_links=@(
                        $seenLinks = @{}
                        foreach ($link in @($report.task_link) + @($report.repair_attempt_history | ForEach-Object { $_.task_link })) {
                            if ([string]$link.work_item_ref -notmatch '^[A-F0-9]{64}$') { continue }
                            $attempt = if ([string]$link.attempt_ref -match '^[A-F0-9]{64}$') { [string]$link.attempt_ref } else { $null }
                            $key = "$($link.work_item_ref)|$attempt"
                            if ($seenLinks.ContainsKey($key)) { continue }
                            $seenLinks[$key] = $true
                            [ordered]@{work_item_ref=[string]$link.work_item_ref;attempt_ref=$attempt}
                        }
                    )
                }
            })
        }
    })
}
$result | ConvertTo-Json -Depth 8
