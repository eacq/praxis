[CmdletBinding()]
param([string]$RepositoryRoot = (Get-Location).Path)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$zh = Get-Content -LiteralPath (Join-Path $root 'README.md') -Raw -Encoding UTF8
$en = Get-Content -LiteralPath (Join-Path $root 'README.en.md') -Raw -Encoding UTF8
if ($zh -notmatch '\(CHANGELOG\.md\)' -or $en -notmatch '\(CHANGELOG\.md\)') { throw 'Both README files must link to CHANGELOG.md.' }
if ($zh -notmatch 'ITERATION-STATUS\.md' -or $en -notmatch 'ITERATION-STATUS\.md') { throw 'Both README files must link to iteration status.' }
$zhFlow = [char[]]@(0x4E00,0x6B21,0x4EFB,0x52A1,0x600E,0x6837,0x5B8C,0x6210) -join ''
if (-not $zh.Contains("## $zhFlow") -or $en -notmatch '## How it works') { throw 'Missing README workflow section.' }
& (Join-Path $root 'scripts/Test-ReaderFacingVisualDelivery.ps1') -RepositoryRoot $root | Out-Null
$python = if ($env:CODEX_PYTHON) { $env:CODEX_PYTHON } else { 'python' }
$python = (Get-Command -Name $python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$mapReport = & $python -I -B -X utf8 (Join-Path $root 'scripts/build_skill_map.py') --check
if ($LASTEXITCODE -ne 0) { throw 'The skill map, handoff index or interactive README is stale.' }
$map = $mapReport | ConvertFrom-Json
$catalog = (Get-Content -LiteralPath (Join-Path $root 'docs/readme-design-system.json') -Raw -Encoding UTF8 | ConvertFrom-Json).readme_figures.catalog
if ($map.owners -ne $catalog.owners -or $map.connections -ne $catalog.connections -or $map.branches -ne $catalog.on_demand) {
    throw 'Skill map coverage differs from the reviewed README inventory.'
}
$commonDocs = @('docs/CONTEXT-EFFICIENCY.md','docs/WORKFLOW-REUSE.md','docs/SKILL-DEPENDENCIES.md','docs/SKILL-CATALOG.md','docs/catalog.md','docs/troubleshooting/README.md')
foreach ($doc in $commonDocs) {
    if (-not $zh.Contains("]($doc)") -or -not $en.Contains("]($doc)") -or
            -not (Test-Path -LiteralPath (Join-Path $root $doc) -PathType Leaf)) {
        throw "Both READMEs must link to the current guide: $doc"
    }
}
$usage = Get-Content -LiteralPath (Join-Path $root 'docs/WORKFLOW-REUSE.md') -Raw -Encoding UTF8
foreach ($guideEntry in 'skill_discovery.py','review_alignment.py','--owner','--lookup','--changed') {
    if (-not $usage.Contains($guideEntry)) { throw "Missing on-demand lookup or impact example: $guideEntry" }
}
$documentPaths = @('README.md','README.en.md','CHANGELOG.md','docs/ITERATION-STATUS.md','scripts/Sync-IterationDocumentation.ps1')
$sync = & (Join-Path $root 'scripts/Sync-IterationDocumentation.ps1') -RepositoryRoot $root -ChangedPaths $documentPaths | ConvertFrom-Json
if (-not $sync.status_current -or -not $sync.ready -or $sync.applied) {
    throw 'The generated bilingual iteration status is stale or incomplete.'
}
$sample = Join-Path $root 'docs/examples/context-comparison.json'
$data = Get-Content -LiteralPath $sample -Raw -Encoding UTF8 | ConvertFrom-Json
if (@($data.baseline).Count -ne 2 -or @($data.candidate).Count -ne 2) {
    throw 'Expected a paired, two-order context example.'
}
$guide = Get-Content -LiteralPath (Join-Path $root $commonDocs[0]) -Raw -Encoding UTF8
foreach ($link in @('skills/codex-information-gathering/scripts/read_evidence.py','skills/codex-self-evolution/subskills/resource-economy/compare_context.py')) {
    if (-not $guide.Contains("](../$link)") -or -not (Test-Path -LiteralPath (Join-Path $root $link) -PathType Leaf)) {
        throw "Missing documented entry: $link"
    }
}
[pscustomobject]@{ readmes = @('README.md','README.en.md'); checks = @('changelog link','iteration status link','collaboration model','reader-facing labeled visual assets','bilingual status','context examples','package dependencies'); result = 'readme-iteration-alignment-passed' } | ConvertTo-Json
