$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$fixture = & (Join-Path $root 'scripts\Resolve-CodexRunRoot.ps1') -ArchitectureRoot $root -Kind tmp -ChildPath ("codex-candidate-report-" + [guid]::NewGuid().ToString('N')) -Create
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $fixture '.codex\project'), (Join-Path $fixture 'knowledge'), (Join-Path $fixture 'knowledge-vault\30-Knowledge'), (Join-Path $fixture 'knowledge-vault\Templates') | Out-Null
    @('# Project Experience', '', '## Global optimization evaluates scriptification candidates', '', '- This verified lesson is not a candidate section.', '', '## Candidates', '', '- Install candidate needs a runtime check.') | Set-Content -LiteralPath (Join-Path $fixture '.codex\project\EXPERIENCE.md') -Encoding UTF8
    $candidateChineseHeading = [string]([char]0x5019) + [char]0x9009 + [char]0x7ECF + [char]0x9A8C
    @('# Experience Ledger', '', ('## ' + $candidateChineseHeading), '', '- Keep this candidate under review.') | Set-Content -LiteralPath (Join-Path $fixture 'knowledge\experience-ledger.md') -Encoding UTF8
    @('---', 'id: test-candidate', 'status: candidate', 'codex_learning: Verify a candidate before adoption.', '---', '', '# Fixture Candidate') | Set-Content -LiteralPath (Join-Path $fixture 'knowledge-vault\30-Knowledge\Fixture Candidate.md') -Encoding UTF8
    @('---', 'status: candidate', '---', '', '# Template Candidate') | Set-Content -LiteralPath (Join-Path $fixture 'knowledge-vault\Templates\Template Candidate.md') -Encoding UTF8
    @{ knowledge_status = 'candidate-for-linked-knowledge'; experience_status = 'candidate-for-verified-experience' } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $fixture '.codex\project\workflow-learning.json') -Encoding UTF8
    $result = & (Join-Path $PSScriptRoot 'New-GlobalIterationCandidateReport.ps1') -ProjectRoot $fixture -Apply | ConvertFrom-Json
    if ($result.result -ne 'generated' -or $result.candidate_count -lt 4) { throw 'Candidate report did not collect every expected candidate source.' }
    $markdownPath = Join-Path $fixture '.codex\project\candidate-reports\latest.md'
    if (-not (Test-Path -LiteralPath $markdownPath)) { throw 'Candidate Markdown report was not created.' }
    if (($result.candidates | Where-Object { $_.category -eq 'project-experience' }).recommended_action -notmatch 'authorization') { throw 'Install-like candidate did not retain its authorization boundary.' }
    if ($result.schema_version -ne 2) { throw 'Candidate report schema was not upgraded for bilingual views.' }
    if ($result.candidates.summary -contains 'This verified lesson is not a candidate section.') { throw 'Candidate report collected a non-candidate heading that only contains the word candidates.' }
    if ($result.candidates.source -contains 'knowledge-vault/Templates/Template Candidate.md') { throw 'Candidate report must not collect knowledge-vault templates.' }
    if (-not (($result.candidates | Where-Object { $_.category -eq 'project-experience' }).user_view.recommended_action -match ([string]([char]0x6388) + [char]0x6743))) { throw 'Candidate report does not contain the Chinese user decision view.' }
    $markdown = Get-Content -LiteralPath $markdownPath -Raw -Encoding UTF8
    $chineseTitle = [string]([char]0x5168) + [char]0x5C40 + [char]0x8FED + [char]0x4EE3 + [char]0x5019 + [char]0x9009 + [char]0x62A5 + [char]0x544A
    if ($markdown -notmatch $chineseTitle -or $markdown -notmatch 'English appendix for the experience system') { throw 'Candidate Markdown report does not contain the required Chinese-primary and English appendix structure.' }
    if ($markdown -notmatch 'Codex-chat delivery: render this report directly' -or $markdown -match 'Launch the current report') { throw 'Candidate report does not declare the correct in-chat delivery behavior.' }
    if ($result.vscode_uri -notmatch '^vscode://file/') { throw 'Candidate report does not retain a VS Code URI for manual local tooling.' }
    if ($markdown.Contains('Open-LatestGlobalIterationCandidateReport.cmd')) { throw 'Report recommends a removed launcher.' }
    $projectFile = Join-Path $fixture '.codex\project\EXPERIENCE.md'
    $prefix = 'shared title ' * 10
    @('# Fixture', '## Candidates', ('- '+$prefix+'A'), ('- '+$prefix+'B'), ('- '+$prefix+'A')) | Set-Content -LiteralPath $projectFile -Encoding UTF8
    $indexPath = Join-Path $fixture '.codex\project\candidate-reports\latest.json'
    $before = (Get-FileHash -LiteralPath $indexPath).Hash
    $generator = Join-Path $PSScriptRoot 'New-GlobalIterationCandidateReport.ps1'
    $preview = & $generator -ProjectRoot $fixture -Summary | ConvertFrom-Json
    if ($preview.written -or $preview.category_counts.'project-experience' -ne 2 -or $preview.PSObject.Properties['candidates']) { throw 'Preview lost a distinct candidate or returned the full list.' }
    if ((Get-FileHash -LiteralPath $indexPath).Hash -ne $before) { throw 'Preview overwrote the previous report.' }
    $brief = & $generator -ProjectRoot $fixture -Summary -Apply | ConvertFrom-Json
    $full = Get-Content -LiteralPath $indexPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $brief.written -or $full.candidates.Count -ne $brief.candidate_count -or $full.candidates.summary -cnotcontains ($prefix+'B')) { throw 'Summary does not point to the complete source-preserved report.' }
    Write-Host 'Global iteration candidate report test passed.'
}
finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
