[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$OutputDirectory,
    [switch]$Apply,
    [switch]$Summary,
    [Parameter(DontShow)][System.Collections.IDictionary]$SourceIndex
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root '.codex\project\candidate-reports' }
if ($null -ne $SourceIndex -and ($Apply -or $Summary -or $SourceIndex.Count)) {
    throw 'The in-memory source index requires an empty dictionary and a full read-only report.'
}
$candidateChineseHeading = [string]([char]0x5019) + [char]0x9009 + [char]0x7ECF + [char]0x9A8C
function Decode-Base64Utf8([string]$Value) { return [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Value)) }
$zh = [ordered]@{
    project_experience = Decode-Base64Utf8 '6aG555uu57uP6aqM'
    experience_ledger = Decode-Base64Utf8 '57uP6aqM5oC76LSm'
    linked_knowledge = Decode-Base64Utf8 '5YWz6IGU55+l6K+G'
    workflow_learning = Decode-Base64Utf8 '5bel5L2c5rWB5a2m5Lmg'
    error_feedback = Decode-Base64Utf8 '6ZSZ6K+v5Y+N6aaI'
    other = Decode-Base64Utf8 '5YW25LuW5YCZ6YCJ5p2l5rqQ'
    external_action = Decode-Base64Utf8 '5aaC6ZyA5a6J6KOF44CB5pu05paw44CB6L+Q6KGM546v5aKD5oiW6YeN5paw6YWN572u77yM6K+35YWI5b6B5rGC55So5oi35piO56Gu5o6I5p2D44CC'
    ordinary_action = Decode-Base64Utf8 '6K+355Sx55So5oi35Yaz5a6a77ya5L+d55WZ44CB6aqM6K+B6K+V55So44CB5q2j5byP5o6o5bm/5oiW5reY5rGw44CC'
    external_boundary = Decode-Base64Utf8 '5pys5oql5ZGK5LiN5o6I5p2D5aSW6YOo5a6J6KOF44CB5pu05paw5oiW6YeN5paw6YWN572u44CC'
    ordinary_boundary = Decode-Base64Utf8 '5pys5oql5ZGK5LiN6Ieq5Yqo5o6o5bm/5YCZ6YCJ77yM5Lmf5LiN5omn6KGM5aSW6YOo5pON5L2c44CC'
    title = Decode-Base64Utf8 'IyDlhajlsYDov63ku6PlgJnpgInmiqXlkYo='
    generated = Decode-Base64Utf8 '55Sf5oiQ5pe26Ze077ya'
    count = Decode-Base64Utf8 '5YCZ6YCJ5oC76YeP77ya'
    advisory = Decode-Base64Utf8 'PiDmnKzmiqXlkYrku4XkvpvlhrPnrZblj4LogIPvvJrkuI3kvJroh6rliqjmjqjlub/lgJnpgInvvIzkuZ/kuI3kvJrmjojmnYPmiJbmiafooYzlronoo4XjgIHmm7TmlrDjgIHphY3nva7jgIHlj5HluIPjgIHliKDpmaTnrYnlpJbpg6jmk43kvZzjgII='
    reading_heading = Decode-Base64Utf8 'IyMg57uZ55So5oi355qE6ZiF6K+76K+05piO'
    reading_primary = Decode-Base64Utf8 'LSDmnKzpobXkuK3mloflhoXlrrnmmK/kuLvmiqXlkYrvvJvor7flhYjnnIvmr4/pobnnmoTigJzlu7rorq7lhrPnrZbigJ3lkozigJzmjojmnYPovrnnlYzigJ3jgII='
    reading_source = Decode-Base64Utf8 'LSDlgJnpgInmkZjopoHkv53mjIHmnaXmupDljp/mlofvvIzpgb/lhY3oh6rliqjnv7vor5HpgKDmiJDlkKvkuYnmvILnp7vvvJvlrozmlbTkuIrkuIvmloflj6/mjInigJzmnaXmupDigJ3lrprkvY3jgII='
    reading_appendix = Decode-Base64Utf8 'LSDmiqXlkYrmnKvlsL7pmYTmnInkvpvlpKfmqKHlnovnu4/pqozns7vnu5/nqLPlrprop6PmnpDnmoToi7Hmlofnu5PmnoTljJbpmYTlvZXjgII='
    none = Decode-Base64Utf8 '5b2T5YmN5rKh5pyJ5Y+R546w6ZyA6KaB5Yaz562W55qE5YCZ6YCJ6aG344CC'
    summary = Decode-Base64Utf8 '5YCZ6YCJ5pGY6KaB77ya'
    source = Decode-Base64Utf8 '5p2l5rqQ77ya'
    evidence = Decode-Base64Utf8 '6K+B5o2u77ya'
    decision = Decode-Base64Utf8 '5bu66K6u5Yaz562W77ya'
    boundary = Decode-Base64Utf8 '5o6I5p2D6L6555WM77ya'
}
$categoryLabels = [ordered]@{
    'project-experience' = $zh.project_experience
    'experience-ledger' = $zh.experience_ledger
    'linked-knowledge' = $zh.linked_knowledge
    'workflow-learning' = $zh.workflow_learning
    'error-feedback' = $zh.error_feedback
}

function Get-RelativePath([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    $prefix = $root.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return $full }
    return $full.Substring($prefix.Length).Replace('\','/')
}

function Get-VsCodeFileUri([string]$Path) {
    $normalized = $Path -replace '\\', '/'
    return 'vscode://file/' + [Uri]::EscapeUriString($normalized)
}

function New-CandidateItem([string]$Category, [string]$Title, [string]$Summary, [string]$Source, [string]$Evidence) {
    $externalChange = $Summary -match '(?i)install|runtime|upgrade|reconfigure'
    $recommendedAction = if ($externalChange) { 'request explicit authorization before external change' } else { 'review: retain, test, promote, or retire' }
    $authorizationBoundary = if ($externalChange) { 'external install/update/reconfiguration requires explicit approval' } else { 'no automatic promotion or external action' }
    return [pscustomobject][ordered]@{
        category = $Category
        title = $Title
        summary = $Summary
        source = $Source
        evidence = $Evidence
        recommended_action = $recommendedAction
        authorization_boundary = $authorizationBoundary
        user_view = [ordered]@{
            category = if ($categoryLabels.Contains($Category)) { $categoryLabels[$Category] } else { $zh.other }
            recommended_action = if ($externalChange) { $zh.external_action } else { $zh.ordinary_action }
            authorization_boundary = if ($externalChange) { $zh.external_boundary } else { $zh.ordinary_boundary }
        }
        model_view = [ordered]@{
            category_label = if ($categoryLabels.Contains($Category)) { $Category } else { 'other-candidate-source' }
            content_language = 'source-preserved'
            summary_note = 'Candidate wording is preserved verbatim for auditability; use the source path for full context.'
            recommended_action = $recommendedAction
            authorization_boundary = $authorizationBoundary
        }
    }
}

# The processor receives only the matched sources. The public JSON never includes input text.
function Register-ReportSource([string]$Path, [string]$Category, [string]$Text, [int[]]$Lines = @()) {
    if ($null -eq $SourceIndex) { return }
    $name = Get-RelativePath $Path
    $SourceIndex.Add($name, [pscustomobject]@{ category=$Category; path=$Path; text=$Text; lines=$Lines })
}

function Get-CandidateBullets([string]$Path, [string]$Category) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return }
    $body = [IO.File]::ReadAllText($Path)
    $lines = $body -split '\r?\n'
    $heading = -1
    $fence = ''
    $matched = [Collections.Generic.HashSet[int]]::new()
    $ambiguous = [Collections.Generic.HashSet[int]]::new()
    for ($i=0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($fence) {
            if ($line -match $fence) { $fence = '' }
            continue
        }
        if ($line -match '^ {0,3}(`{3,}|~{3,})') {
            $marker = $Matches[1]
            $fence = '^ {0,3}' + [regex]::Escape($marker.Substring(0,1)) + '{' + $marker.Length + ',}\s*$'
            if ($heading -ge 0) { [void]$ambiguous.Add($heading) }
            continue
        }
        if ($line -match '^#{1,6}\s+') {
            $heading = -1
            if ($line -match "^##\s+(Candidates|$candidateChineseHeading)\s*$") { $heading = $i }
            continue
        }
        if ($heading -lt 0 -or -not $line.Trim()) { continue }
        if ($line -notmatch '^\s*-\s+(\S.*)$') { [void]$ambiguous.Add($heading); continue }
        $summary = $Matches[1].Trim()
        $title = $summary
        if ($summary.Length -gt 96) {
            $end = if ([char]::IsHighSurrogate($summary[95])) { 95 } else { 96 }
            $title = $summary.Substring(0, $end) + '...'
        }
        [void]$matched.Add($heading)
        New-CandidateItem $Category $title $summary (Get-RelativePath $Path) 'candidate-section bullet'
    }
    if ($matched.Count) {
        if ($null -ne $SourceIndex -and $matched.Overlaps($ambiguous)) {
            throw 'A candidate section includes unparsed content. Review the source before processing.'
        }
        Register-ReportSource $Path $Category $body @($matched)
    }
}

function Get-LinkedCandidate([string]$Path) {
    $relative = Get-RelativePath $Path
    if ($relative -match '^knowledge-vault/Templates/') { return }
    $reader = [IO.File]::OpenText($Path)
    try {
        if ($reader.ReadLine() -notmatch '^---\s*$') { return }
        $statusLine = -1
        $learning = ''
        $hasPriorPromotion = $false
        $closed = $false
        $lineNo = 0
        while ($null -ne ($line = $reader.ReadLine())) {
            $lineNo++
            if ($line -match '^---\s*$') { $closed = $true; break }
            if ($line -match '^status:\s*(.*?)\s*$') {
                if ($Matches[1] -ne 'candidate' -or $statusLine -ge 0) { return }
                $statusLine = $lineNo
            }
            if ($line -match '^promotion_(authority|status):') { $hasPriorPromotion = $true }
            if ($line -match '^codex_learning:\s*(.+)$') { $learning = $Matches[1].Trim().Trim('"', "'") }
        }
        if (-not $closed -or $statusLine -lt 0) { return }
        $itemTitle = [IO.Path]::GetFileNameWithoutExtension($Path)
        for ($i=0; $i -lt 20 -and $null -ne ($line = $reader.ReadLine()); $i++) {
            if ($line -match '^#\s+(.+)$') { $itemTitle = $Matches[1].Trim(); break }
        }
        if ($null -ne $SourceIndex) {
            if ($hasPriorPromotion) { throw "Review existing promotion metadata first: $relative" }
            Register-ReportSource $Path 'linked-knowledge' ([IO.File]::ReadAllText($Path)) @($statusLine)
        }
        New-CandidateItem 'linked-knowledge' $itemTitle "Candidate linked knowledge: $learning" $relative 'knowledge status=candidate'
    } finally { $reader.Dispose() }
}

$items = @(Get-CandidateBullets (Join-Path $root '.codex\project\EXPERIENCE.md') 'project-experience')
$items += @(Get-CandidateBullets (Join-Path $root 'knowledge\experience-ledger.md') 'experience-ledger')
$vault = Join-Path $root 'knowledge-vault'
if (Test-Path -LiteralPath $vault) {
    $items += @(Get-ChildItem -LiteralPath $vault -Recurse -Filter '*.md' -File | ForEach-Object {
        Get-LinkedCandidate $_.FullName
    })
}

$workflowPath = Join-Path $root '.codex\project\workflow-learning.json'
if (Test-Path -LiteralPath $workflowPath) {
    $workflowText = [IO.File]::ReadAllText($workflowPath)
    $workflow = $workflowText | ConvertFrom-Json
    Register-ReportSource $workflowPath 'workflow-learning' $workflowText
    . (Join-Path $PSScriptRoot 'Get-WorkflowCandidateEvidence.ps1')
    # Re-evaluate the original declaration. A prior success can expire.
    $assessment = Get-WorkflowCandidateEvidence $root $workflow
    $item = New-CandidateItem 'workflow-learning' 'Current workflow-learning record' "Knowledge: $($assessment.knowledge_status); experience: $($assessment.experience_status)." '.codex/project/workflow-learning.json' 'hash-based workflow-learning record'
    $item | Add-Member -NotePropertyName workflow_evidence -NotePropertyValue $assessment
    foreach ($view in $item.model_view, $item.user_view) {
        $view.knowledge_status = $assessment.knowledge_status
        $view.experience_status = $assessment.experience_status
        $view.independent_sources = $assessment.independent_sources
    }
    if ($assessment.experience_status -eq 'needs-independent-evidence') {
        $item.recommended_action = 'retain pending workflow experience and verify the listed evidence gaps'
        $item.model_view.recommended_action = $item.recommended_action
        $item.user_view.recommended_action = Decode-Base64Utf8 '5L+d55WZ5b6F6KGl6K+B55qE5bel5L2c5rWB57uP6aqM77yM5qC45a+55omA5YiX57y65Y+j44CC'
    }
    $items += $item
}

$errorsRoot = Join-Path $root '.codex\errors'
if (Test-Path -LiteralPath $errorsRoot) {
    Get-ChildItem -LiteralPath $errorsRoot -Recurse -Filter 'report.json' -File | ForEach-Object {
        $rawErrorReport = [IO.File]::ReadAllText($_.FullName)
        if ($rawErrorReport -notmatch '"status"\s*:\s*"candidate"') { return }
        $errorReport = $rawErrorReport | ConvertFrom-Json
        if ($errorReport.status -eq 'candidate') {
            Register-ReportSource $_.FullName 'error-feedback' $rawErrorReport
            $items += New-CandidateItem 'error-feedback' "Candidate error feedback: $($errorReport.module)" $errorReport.symptom (Get-RelativePath $_.FullName) 'error report status=candidate'
        }
    }
}

# Match the formal proof identity. The display title may be truncated or case-dependent.
$seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
$deduped = @($items | Where-Object { $seen.Add($_.source + [char]0 + $_.summary) })
$report = [ordered]@{
    schema_version = 2
    result = 'generated'
    generated_at = [DateTime]::UtcNow.ToString('o')
    project_root = '.'
    candidate_count = $deduped.Count
    category_counts = [ordered]@{}
    decision_rule = 'Advisory only. The report never promotes, installs, updates, configures, publishes, or deletes anything.'
    human_reading_rule = 'Chinese is the primary user-facing report. Candidate wording remains source-preserved to avoid changing its meaning.'
    model_reading_rule = 'The English model appendix uses stable English fields. Candidate wording is source-preserved for auditability and may be Chinese; follow source paths for full context.'
    candidates = $deduped
}
foreach ($group in @($deduped | Group-Object category)) { $report.category_counts[$group.Name] = $group.Count }

if ($null -ne $SourceIndex) { return [pscustomobject]$report }

$updated = $false
if ($Apply) {
    $markdown = @($zh.title, '', "$($zh.generated)$($report.generated_at)", "$($zh.count)$($report.candidate_count)", '', $zh.advisory, '', $zh.reading_heading, '', $zh.reading_primary, $zh.reading_source, $zh.reading_appendix, '')
    if ($deduped.Count -eq 0) {
        $markdown += $zh.none
    } else {
        foreach ($group in @($deduped | Group-Object category | Sort-Object Name)) {
            $categoryLabel = if ($categoryLabels.Contains($group.Name)) { $categoryLabels[$group.Name] } else { $zh.other }
            $markdown += "## $categoryLabel"
            $markdown += ''
            foreach ($item in $group.Group) {
                $markdown += "- **$($item.title)**"
                if ($item.category -eq 'workflow-learning') {
                    $assessment = $item.workflow_evidence
                    $markdown += "  - $($zh.evidence)Knowledge: $($assessment.knowledge_status), experience: $($assessment.experience_status), independent sources: $($assessment.independent_sources)"
                    foreach ($gap in $assessment.gaps) {
                        $markdown += "    - $($gap.path) | $($gap.reason)"
                    }
                } else {
                    $markdown += "  - $($zh.summary)$($item.summary)"
                }
                $markdown += "  - $($zh.source)$($item.source)"
                $markdown += "  - $($zh.evidence)$($item.evidence)"
                $markdown += "  - $($zh.decision)$($item.user_view.recommended_action)"
                $markdown += "  - $($zh.boundary)$($item.user_view.authorization_boundary)"
            }
            $markdown += ''
        }
    }

    $markdown += @('## English appendix for the experience system', '', '> Machine-reading contract: stable English field names are in `latest.json`. Candidate wording is source-preserved for auditability and may remain Chinese.', '')
    foreach ($group in @($deduped | Group-Object category | Sort-Object Name)) {
        $markdown += "### $($group.Name)"
        $markdown += ''
        foreach ($item in $group.Group) {
            $markdown += "- title: $($item.title)"
            $markdown += "  - source: $($item.source)"
            $markdown += "  - evidence: $($item.evidence)"
            $markdown += "  - recommended_action: $($item.model_view.recommended_action)"
            $markdown += "  - authorization_boundary: $($item.model_view.authorization_boundary)"
            $markdown += "  - content_language: $($item.model_view.content_language)"
        }
        $markdown += ''
    }

    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $jsonPath = Join-Path $OutputDirectory 'latest.json'
    $markdownPath = Join-Path $OutputDirectory 'latest.md'
    $report.output = [ordered]@{ json = Get-RelativePath $jsonPath; markdown = Get-RelativePath $markdownPath }
    $report.open_uri = 'codex-report://latest'
    $report.vscode_uri = Get-VsCodeFileUri $markdownPath
    $utf8NoBom = [Text.UTF8Encoding]::new($false)
    $json = ($report | ConvertTo-Json -Depth 8) + [Environment]::NewLine
    # A fresh assessment has already run. Keep the previous generation time
    # only when every other byte of the canonical view is unchanged.
    $previous = if ([IO.File]::Exists($jsonPath)) { [IO.File]::ReadAllText($jsonPath) } else { [string]::Empty }
    $match = [regex]::Match([string]$previous, '(?m)^[ \t]+"generated_at":\s*"([0-9T:.Z-]+)"')
    $prior = [DateTimeOffset]::MinValue
    $reuse = $false
    if ($match.Success -and [DateTimeOffset]::TryParse($match.Groups[1].Value, [ref]$prior) -and
        $prior -le [DateTimeOffset]::UtcNow) {
        $fresh = $report.generated_at
        $report.generated_at = $match.Groups[1].Value
        $same = ($report | ConvertTo-Json -Depth 8) + [Environment]::NewLine
        $reuse = [string]::Equals($same, $previous, [StringComparison]::Ordinal)
        if ($reuse) { $markdown[2] = "$($zh.generated)$($report.generated_at)" }
        else { $report.generated_at = $fresh }
    }
    if (-not $reuse) {
        [IO.File]::WriteAllText($jsonPath, $json, $utf8NoBom)
        $updated = $true
    }
    $markdown = @($markdown[0..3] + '> Codex-chat delivery: render this report directly in the assistant response. For local review, read this Markdown file or the adjacent latest.json without refreshing or processing candidates.' + '' + $markdown[4..($markdown.Count - 1)])
    $content = ($markdown -join [Environment]::NewLine) + [Environment]::NewLine
    if (-not [IO.File]::Exists($markdownPath) -or
        -not [string]::Equals([IO.File]::ReadAllText($markdownPath), $content, [StringComparison]::Ordinal)) {
        [IO.File]::WriteAllText($markdownPath, $content, $utf8NoBom)
        $updated = $true
    }
}
if ($Summary) {
    [ordered]@{
        schema_version=$report.schema_version
        result=$report.result
        candidate_count=$report.candidate_count
        category_counts=$report.category_counts
        decision_rule=$report.decision_rule
        written=[bool]$Apply
        updated=$updated
        output=$report.output
        expand='Read the written latest.json, or omit -Summary for a full preview without -Apply.'
    } | ConvertTo-Json -Depth 4
} else { $report | ConvertTo-Json -Depth 8 }
