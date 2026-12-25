[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$work = Join-Path $root 'skills/codex-knowledge-system/scripts/New-WorkflowLearningRecord.ps1'
$report = Join-Path $PSScriptRoot 'New-GlobalIterationCandidateReport.ps1'
. (Join-Path $PSScriptRoot 'Get-WorkflowCandidateEvidence.ps1')
$project = & (Join-Path $root 'scripts/Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ('workflow-proof-' + [guid]::NewGuid().ToString('N')) -Create
$encoding = [Text.UTF8Encoding]::new($false)
function Write-CaseFile([string]$Name, [string]$Text) {
    [IO.File]::WriteAllText((Join-Path $project $Name), $Text, $encoding)
}
function Get-CaseHash([string]$Name) { (Get-FileHash -LiteralPath (Join-Path $project $Name)).Hash.ToLowerInvariant() }
function Test-Conclusion([int]$Count, [string]$Expected) {
    $row = (& $report -ProjectRoot $project | ConvertFrom-Json).candidates | Where-Object category -eq 'workflow-learning'
    $observed = $row.workflow_evidence
    $record = Get-Content -LiteralPath "$project/.codex/project/workflow-learning.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $assessment = Get-WorkflowCandidateEvidence $project $record
    if ($assessment.independent_sources -ne $Count -or $assessment.experience_status -ne $Expected) {
        throw 'The standalone assessor disagrees with the report.'
    }
    if ($observed.independent_sources -ne $Count -or $observed.experience_status -ne $Expected -or
        $row.summary -notlike "*experience: $Expected.*" -or
        $row.user_view.experience_status -ne $Expected -or $row.model_view.experience_status -ne $Expected -or
        $row.model_view.recommended_action -ne $row.recommended_action) {
        throw "Inconsistent workflow decision for $Count sources. $($row.summary) Assessment $($observed.experience_status)"
    }
}
try {
    $null = New-Item -ItemType Directory -Path (Join-Path $project '.codex/project') -Force
    Write-CaseFile '.codex/project/WORKFLOWS.md' 'workflow for fixture'
    Write-CaseFile 'a.txt' 'first'
    Write-CaseFile 'b.txt' 'second'
    $inputs = @{ProjectRoot=$project; EvidencePaths=@('a.txt','b.txt'); Apply=$true}
    $pending = 'needs-independent-evidence'
    $ready = 'candidate-for-verified-experience'
    $declared = & $work @inputs | ConvertFrom-Json
    Test-Conclusion 0 $pending
    if ($declared.experience_status -ne $pending -or $declared.declared_evidence_count -ne 2) { throw 'An assertion was counted as a verified source.' }
    $inputs.EvidenceReviewPath = 'receipt.json'
    $inputs.EvidenceScope = 'offline'
    foreach ($case in 'duplicate-path','same-bytes','same-source','wrong-scope','independent') {
        Write-CaseFile 'b.txt' $(if ($case -eq 'same-bytes') { 'first' } else { 'second' })
        $inputs.EvidencePaths = if ($case -eq 'duplicate-path') { @('a.txt','a.txt') } else { @('a.txt','b.txt') }
        $sources = foreach ($name in 'a.txt','b.txt') {
            [ordered]@{
                path = $name; sha256 = Get-CaseHash $name
                source = if ($case -eq 'same-source') { 'origin' } else { $name }
                status = 'verified'; verification = 'fixture'; scope = 'offline'
                source_locators = @(@{path=$name; locator='line 1'; roles=@('claim','applicability')})
            }
        }
        $receipt = @{workflow_sha256=$declared.workflow_sha256; scope='offline'; sources=$sources}
        if ($case -eq 'wrong-scope') { $receipt.scope = 'another' }
        Write-CaseFile 'receipt.json' ($receipt | ConvertTo-Json -Depth 10)
        $result = & $work @inputs | ConvertFrom-Json
        $expected = if ($case -eq 'independent') { $ready } else { $pending }
        $count = if ($case -eq 'independent') { 2 } elseif ($case -eq 'wrong-scope') { 0 } else { 1 }
        if ($result.experience_status -ne $expected -or $result.independent_sources -ne $count) { throw "Wrong record in $case" }
        Test-Conclusion $count $expected
    }
    $saved = Get-CaseHash '.codex/project/workflow-learning.json'
    $initial = & $report -ProjectRoot $project -Apply -Summary | ConvertFrom-Json
    $records = @('.codex/project/workflow-learning.json', $initial.output.json, $initial.output.markdown)
    $stamp = [datetime]::UtcNow.AddDays(-2).Date
    foreach ($file in $records) { [IO.File]::SetLastWriteTimeUtc((Join-Path $project $file), $stamp) }
    & $work @inputs | Out-Null
    $second = & $report -ProjectRoot $project -Apply -Summary | ConvertFrom-Json
    if (-not $initial.updated -or $second.updated) { throw 'Repeated assessment rewrote an identical report.' }
    foreach ($file in $records) {
        if ([IO.File]::GetLastWriteTimeUtc((Join-Path $project $file)) -ne $stamp) { throw "Rewrote $file" }
    }
    Write-CaseFile 'b.txt' 'changed after verification'
    $changed = & $report -ProjectRoot $project -Apply -Summary | ConvertFrom-Json
    if (-not $changed.updated) { throw 'Changed evidence was ignored.' }
    Test-Conclusion 1 $pending
    Write-CaseFile '.codex/project/WORKFLOWS.md' 'new workflow'
    Test-Conclusion 0 $pending
    if ($saved -ne (Get-CaseHash '.codex/project/workflow-learning.json')) { throw 'Report rewrote the original declaration.' }
    Write-Host 'Workflow evidence consistency passed (8 evidence scenarios and repeat-write checks).'
} finally {
    $target = (Resolve-Path -LiteralPath $project).Path
    if ($target.StartsWith($root.TrimEnd('\') + '\',[StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path $target -Leaf) -match '^workflow-proof-[a-f0-9]{32}$') { Remove-Item -LiteralPath $target -Recurse -Force }
}
