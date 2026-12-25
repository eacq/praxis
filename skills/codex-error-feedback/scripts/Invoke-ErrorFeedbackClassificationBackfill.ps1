[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [switch]$Apply,
    [int]$MaxRelatedErrors = 12
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ErrorFeedbackClassification.ps1')

function Write-Utf8NoBom {
    param([string]$Path, [string]$Value)
    $parent = Split-Path -Parent $Path
    if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    [IO.File]::WriteAllText($Path, $Value, [Text.UTF8Encoding]::new($false))
}

function Set-ClassificationManagedBlock {
    param([string]$Path, [object]$Report)
    $begin = '<!-- BEGIN MANAGED BLOCK: error-classification -->'
    $end = '<!-- END MANAGED BLOCK: error-classification -->'
    $related = @($Report.related_errors)
    $relationSummary = if ($related.Count) {
        ($related | Select-Object -First 5 | ForEach-Object { "- $($_.error_id): $($_.relation_types -join ', ') [$($_.confidence)]" }) -join [Environment]::NewLine
    } else { '- No related error has enough evidence yet.' }
    $block = @"
$begin
## Classification And Relations

- Error ID: $($Report.id)
- Incident family: $($Report.incident_family) [$($Report.incident_family_confidence)]
- Runtime boundary: $($Report.incident_boundary)
- Root-cause family: $($Report.root_cause_family) [$($Report.root_cause_confidence), $($Report.root_cause_status)]
- Remediation strategy: $($Report.remediation_strategy)
- Causal cluster: $($Report.clusters.causal_cluster_id)
- Symptom cluster: $($Report.clusters.symptom_cluster_id)
- Remediation cluster: $($Report.clusters.remediation_cluster_id)

Related errors are evidence links, not proof that two records are the same incident.

$relationSummary
$end
"@
    $content = if (Test-Path -LiteralPath $Path) { Get-Content -LiteralPath $Path -Raw -Encoding UTF8 } else { "# Error Feedback Report`r`n" }
    $pattern = '(?s)' + [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
    if ($content -match $pattern) { $content = [regex]::Replace($content, $pattern, $block.TrimEnd()) }
    else { $content = $content.TrimEnd() + [Environment]::NewLine + [Environment]::NewLine + $block.TrimEnd() }
    Write-Utf8NoBom -Path $Path -Value ($content.TrimEnd() + [Environment]::NewLine)
}

function Get-NormalizedRepairAttemptHistory {
    param([Parameter(Mandatory)][object]$Report)
    $source = if ($Report.PSObject.Properties['repair_attempt_history']) { @($Report.repair_attempt_history | Where-Object { $null -ne $_ }) } else { @() }
    if ($source.Count -eq 0) {
        $legacyAttempt = if ($Report.PSObject.Properties['repair_attempt']) { [string]$Report.repair_attempt } else { '' }
        $legacyResult = if ($Report.PSObject.Properties['repair_result']) { [string]$Report.repair_result } else { '' }
        if ($legacyAttempt -or $legacyResult) {
            $source = @([pscustomobject]@{ attempt=$legacyAttempt; result=$legacyResult })
        }
    }
    $normalized = @($source | ForEach-Object {
        $attempt = if ($_.PSObject.Properties['attempt']) { [string]$_.attempt } elseif ($_.PSObject.Properties['new_repair']) { [string]$_.new_repair } elseif ($_.PSObject.Properties['repair_attempt']) { [string]$_.repair_attempt } else { '' }
        $result = if ($_.PSObject.Properties['result']) { [string]$_.result } elseif ($_.PSObject.Properties['repair_result']) { [string]$_.repair_result } else { '' }
        $verification = if ($_.PSObject.Properties['verification']) { [string]$_.verification } elseif ($Report.PSObject.Properties['verification']) { [string]$Report.verification } else { '' }
        $outcome = if ($_.PSObject.Properties['outcome'] -and $_.outcome) { [string]$_.outcome } elseif ($_.PSObject.Properties['repair_outcome'] -and $_.repair_outcome) { [string]$_.repair_outcome } elseif ([string]$Report.status -eq 'verified' -and $result -and $verification) { 'verified' } elseif ([string]$Report.status -eq 'fixed') { 'succeeded-unverified' } elseif ($result -match '(?i)(fail|error|exception|did not|unable|\u5931\u8d25|\u62a5\u9519|\u672a\u4fee\u590d)') { 'failed' } else { 'inconclusive' }
        [ordered]@{
            attempted_at = if ($_.PSObject.Properties['attempted_at'] -and $_.attempted_at) { [string]$_.attempted_at } elseif ($Report.PSObject.Properties['updated_at'] -and $Report.updated_at) { [string]$Report.updated_at } else { [string]$Report.created_at }
            attempt = $attempt
            outcome = $outcome
            result = $result
            failure_reason = if ($_.PSObject.Properties['failure_reason']) { [string]$_.failure_reason } else { '' }
            verification = $verification
            reusable = [bool]($outcome -eq 'verified')
            migration_note = if ($_.PSObject.Properties['attempted_at'] -and $_.PSObject.Properties['outcome']) { '' } else { 'Normalized from legacy repair evidence; outcome was not promoted beyond report status and available verification.' }
        }
    })
    return $normalized
}

$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
$errorsRoot = Join-Path $root '.codex\errors'
$items = New-Object System.Collections.Generic.List[object]
if (Test-Path -LiteralPath $errorsRoot -PathType Container) {
    Get-ChildItem -LiteralPath $errorsRoot -Recurse -Filter report.json -File -ErrorAction SilentlyContinue | Sort-Object FullName | ForEach-Object {
        try { $report = Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { throw "Invalid error metadata JSON: $($_.FullName): $($_.Exception.Message)" }
        $classification = Get-ErrorFeedbackClassification -Report $report
        $stableId = Get-ErrorFeedbackStableId -Report $report -MetadataPath $_.FullName
        $items.Add([pscustomobject][ordered]@{
            metadata = $_.FullName
            markdown = Join-Path $_.DirectoryName 'report.md'
            report = $report
            id = $stableId
            classification = $classification
        })
    }
}

$itemArray = $items.ToArray()
$duplicateIds = @($itemArray | Group-Object id | Where-Object Count -gt 1)
if ($duplicateIds.Count) { throw "Stable error ID collision detected: $($duplicateIds.Name -join ', ')" }

foreach ($item in $itemArray) {
    $report = $item.report
    if ($report.PSObject.Properties['id'] -and $report.id -and [string]$report.id -ne $item.id) {
        $legacy = @($report.legacy_ids) + @([string]$report.id)
        $report | Add-Member -NotePropertyName legacy_ids -NotePropertyValue @($legacy | Where-Object { $_ } | Select-Object -Unique) -Force
    }
    $report | Add-Member -NotePropertyName schema_version -NotePropertyValue 3 -Force
    $report | Add-Member -NotePropertyName id -NotePropertyValue $item.id -Force
    foreach ($property in $item.classification.PSObject.Properties) {
        $report | Add-Member -NotePropertyName $property.Name -NotePropertyValue $property.Value -Force
    }
    $report | Add-Member -NotePropertyName repair_attempt_history -NotePropertyValue @(Get-NormalizedRepairAttemptHistory -Report $report) -Force
}

foreach ($left in $itemArray) {
    $relations = New-Object System.Collections.Generic.List[object]
    foreach ($right in $itemArray) {
        if ($left.metadata -eq $right.metadata) { continue }
        $relation = Get-ErrorFeedbackRelation -LeftReport $left.report -LeftClassification $left.classification -RightReport $right.report -RightClassification $right.classification
        if ($relation.score -le 0) { continue }
        $relations.Add([pscustomobject][ordered]@{
            error_id = $right.id
            relation_types = @($relation.relation_types)
            confidence = $relation.confidence
            score = $relation.score
            reasons = @($relation.reasons)
            may_auto_reopen = $relation.may_auto_reopen
        })
    }
    $ranked = @($relations.ToArray() | Sort-Object -Property @{Expression='may_auto_reopen';Descending=$true}, @{Expression='score';Descending=$true}, @{Expression='error_id';Descending=$false} | Select-Object -First $MaxRelatedErrors)
    $left.report | Add-Member -NotePropertyName related_errors -NotePropertyValue $ranked -Force
}

$familyCounts = @($itemArray | Group-Object { $_.classification.incident_family } | Sort-Object Count -Descending | ForEach-Object { [ordered]@{ name=$_.Name; count=$_.Count } })
$rootCounts = @($itemArray | Group-Object { $_.classification.root_cause_family } | Sort-Object Count -Descending | ForEach-Object { [ordered]@{ name=$_.Name; count=$_.Count } })
$remediationCounts = @($itemArray | Group-Object { $_.classification.remediation_strategy } | Sort-Object Count -Descending | ForEach-Object { [ordered]@{ name=$_.Name; count=$_.Count } })
$relationCounts = @($itemArray | ForEach-Object { @($_.report.related_errors) } | ForEach-Object { @($_.relation_types) } | Group-Object | Sort-Object Count -Descending | ForEach-Object { [ordered]@{ name=$_.Name; count=$_.Count } })
$index = @($itemArray | ForEach-Object {
    [ordered]@{
        id = $_.id
        created_at = $_.report.created_at
        status = $_.report.status
        severity = $_.report.severity
        module = $_.report.module
        component = $_.report.component
        symptom = $_.report.symptom
        incident_family = $_.classification.incident_family
        incident_type_id = $_.classification.incident_type_id
        root_cause_family = $_.classification.root_cause_family
        root_cause_type_id = $_.classification.root_cause_type_id
        remediation_strategy = $_.classification.remediation_strategy
        remediation_type_id = $_.classification.remediation_type_id
        metadata = $_.metadata
    }
})
$summary = [ordered]@{
    schema_version = 1
    generated_at = [DateTime]::UtcNow.ToString('o')
    mode = if ($Apply) { 'apply' } else { 'preview' }
    total_reports = $items.Count
    stable_id_coverage = @($itemArray | Where-Object { $_.id -match '^ERR-\d{8}-[A-F0-9]{8}$' }).Count
    classified_coverage = @($itemArray | Where-Object { $_.classification.incident_family -and $_.classification.incident_family -ne 'unclassified' }).Count
    source_analysis_coverage = @($itemArray | Where-Object { $_.classification.error_source_analysis.analysis_status -eq 'candidate-sources-recorded' }).Count
    reports_with_related_errors = @($itemArray | Where-Object { @($_.report.related_errors).Count -gt 0 }).Count
    auto_reopen_relationships = @($itemArray | ForEach-Object { @($_.report.related_errors) } | Where-Object may_auto_reopen).Count
    family_counts = $familyCounts
    root_cause_counts = $rootCounts
    remediation_counts = $remediationCounts
    relation_counts = $relationCounts
    safety_rule = 'Only same-incident relations may auto-reopen. Shared remediation, symptom, owner, or root-cause family alone never auto-merges records.'
}

if ($Apply) {
    foreach ($item in $itemArray) {
        Write-Utf8NoBom -Path $item.metadata -Value (($item.report | ConvertTo-Json -Depth 12) + [Environment]::NewLine)
        Set-ClassificationManagedBlock -Path $item.markdown -Report $item.report
    }
    $projectDir = Join-Path $root '.codex\project'
    $summaryPath = Join-Path $projectDir 'error-feedback-classification-review.json'
    $indexPath = Join-Path $projectDir 'error-feedback-index.json'
    $markdownPath = Join-Path $projectDir 'error-feedback-classification-review.md'
    Write-Utf8NoBom -Path $summaryPath -Value (($summary | ConvertTo-Json -Depth 10) + [Environment]::NewLine)
    Write-Utf8NoBom -Path $indexPath -Value (([ordered]@{ schema_version=1; generated_at=$summary.generated_at; errors=$index } | ConvertTo-Json -Depth 8) + [Environment]::NewLine)
    $familyLines = ($familyCounts | ForEach-Object { "- $($_.name): $($_.count)" }) -join [Environment]::NewLine
    $markdown = @"
# Error Feedback Classification Review

Generated at: $($summary.generated_at)

- Reports: $($summary.total_reports)
- Stable error IDs: $($summary.stable_id_coverage)
- Classified reports: $($summary.classified_coverage)
- Source analyses: $($summary.source_analysis_coverage)
- Reports with related errors: $($summary.reports_with_related_errors)
- Auto-reopen relationships: $($summary.auto_reopen_relationships)

## Incident Families

$familyLines

## Safety Boundary

$($summary.safety_rule)
"@
    Write-Utf8NoBom -Path $markdownPath -Value ($markdown.TrimEnd() + [Environment]::NewLine)
}

[pscustomobject]$summary | ConvertTo-Json -Depth 10
