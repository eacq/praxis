[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Get-Location).Path
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$designSystemPath = Join-Path $root 'docs/readme-design-system.json'
if (-not (Test-Path -LiteralPath $designSystemPath)) { throw 'Reader-facing visual delivery requires docs/readme-design-system.json.' }
$designSystem = Get-Content -LiteralPath $designSystemPath -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace($designSystem.in_image_text.decision_rule) -or
    [string]::IsNullOrWhiteSpace($designSystem.in_image_text.typography) -or
    [string]::IsNullOrWhiteSpace($designSystem.in_image_text.language_policy) -or
    @($designSystem.in_image_text.quality_gate).Count -lt 3) {
    throw 'Reader-facing visual delivery requires a complete in-image-text contract in the README design system.'
}

# Bind the displayed language, order and bytes to the reviewed diagram sources.
$gallery = $designSystem.readme_figures
$topics = @('network','workflow','skills','reuse','dependencies','recovery','history')
if (@($gallery.items).Count -ne 2 * $topics.Count -or
    -not (Test-Path -LiteralPath (Join-Path $root $gallery.provenance) -PathType Leaf)) {
    throw 'Missing README figure inventory or provenance.'
}
$registry = [IO.File]::ReadAllText((Join-Path $root 'config/agent-owner-connections.json')).Replace([string][char]13 + [char]10, [string][char]10)
$digest = [Security.Cryptography.SHA256]::Create()
try { $registryHash = [BitConverter]::ToString($digest.ComputeHash([Text.Encoding]::UTF8.GetBytes($registry))).Replace('-','') }
finally { $digest.Dispose() }
if ($registryHash -ne $gallery.registry_sha256) { throw 'Recheck the skill map and handoff index against the updated registry.' }
$entries = @(Get-ChildItem -LiteralPath (Join-Path $root 'skills') -Recurse -File -Filter 'SKILL.md')
$owners = @($entries | Where-Object { $_.Directory.Parent.FullName -eq (Join-Path $root 'skills') })
if ($entries.Count -ne $gallery.catalog.total -or $owners.Count -ne $gallery.catalog.owners) {
    throw 'Skill inventory changed. Recheck both localized discovery charts.'
}
foreach ($lang in 'zh','en') {
    $doc = if ($lang -eq 'zh') { 'README.md' } else { 'README.en.md' }
    $text = [IO.File]::ReadAllText((Join-Path $root $doc))
    $images = [regex]::Matches($text, '!\[(?<alt>[^\]\r\n]+)\]\((?<url>[^)\s]+)\)')
    if ($images.Count -ne $topics.Count) { throw "Review image count and alt text in $doc." }
    for ($n = 0; $n -lt $topics.Count; $n++) {
        $topic = $topics[$n]
        $entry = @($gallery.items | Where-Object { $_.lang -ceq $lang -and $_.topic -ceq $topic })
        $name = "docs/assets/praxis/$topic-$lang"
        if ($entry.Count -ne 1 -or $entry[0].path -cne "$name.png" -or $entry[0].source -cne "$name.svg" -or
            $images[$n].Groups['url'].Value -cne "$name.png" -or -not $images[$n].Groups['alt'].Value.Trim()) {
            throw "Wrong language, order or source for $topic in $doc."
        }
        $source = [IO.File]::ReadAllText((Join-Path $root "$name.svg")).Replace([string][char]13 + [char]10, [string][char]10)
        $digest = [Security.Cryptography.SHA256]::Create()
        try { $hash = [BitConverter]::ToString($digest.ComputeHash([Text.Encoding]::UTF8.GetBytes($source))).Replace('-','') }
        finally { $digest.Dispose() }
        if ($hash -ne $entry[0].source_sha256 -or
            (Get-FileHash -LiteralPath (Join-Path $root "$name.png") -Algorithm SHA256).Hash -ne $entry[0].sha256) {
            throw "Unreviewed README figure change for $name. Check the source and export together."
        }
    }
}

$readerDocuments = New-Object System.Collections.Generic.List[string]
foreach ($name in @('README.md','README.en.md','CHANGELOG.md')) {
    $path = Join-Path $root $name
    if (Test-Path -LiteralPath $path) { $readerDocuments.Add($path) }
}
if (Test-Path -LiteralPath (Join-Path $root 'docs')) {
    Get-ChildItem -LiteralPath (Join-Path $root 'docs') -Recurse -File -Filter '*.md' | Where-Object {
        $_.FullName -notmatch '[\\/](assets|release-visual-plans|readme-presentation-audits|release-readme-audits)[\\/]'
    } | ForEach-Object { $readerDocuments.Add($_.FullName) }
}

$violations = New-Object System.Collections.Generic.List[string]
$missingAssets = New-Object System.Collections.Generic.List[string]
foreach ($document in @($readerDocuments | Sort-Object -Unique)) {
    $content = Get-Content -LiteralPath $document -Raw -Encoding UTF8
    if ($content -match '(?im)!?\[[^\]]*\]\([^\)]*\.(mmd|svg)(?:[?#][^\)]*)?\)' -or
        $content -match '(?im)<(?:img|object|embed)[^>]+(?:src|data)=["''][^"'']*\.(mmd|svg)(?:[?#][^"'']*)?["'']') {
        $violations.Add((Resolve-Path -LiteralPath $document).Path)
    }
    foreach ($match in [regex]::Matches($content, '(?im)!?\[[^\]]*\]\((?<target>[^\s\)]+\.(?:png|jpe?g|webp|gif|mmd|svg)(?:[?#][^\)]*)?)\)')) {
        $target = $match.Groups['target'].Value -replace '[?#].*$',''
        if ($target -match '^[a-z][a-z0-9+.-]*:' -or $target.StartsWith('#')) { continue }
        $candidate = Join-Path (Split-Path -Parent $document) ($target -replace '/','\\')
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            $missingAssets.Add("$document -> $target")
        }
    }
}
if ($violations.Count -gt 0) {
    throw ('Reader-facing Markdown links to an unsupported editable visual format: ' + (($violations | Sort-Object -Unique) -join '; '))
}
if ($missingAssets.Count -gt 0) {
    throw ('Reader-facing Markdown references a missing visual asset: ' + (($missingAssets | Sort-Object -Unique) -join '; '))
}

foreach ($requiredLabeledAsset in @('architecture_overview','file_organization','file_organization_concept','release_visual')) {
    $asset = $designSystem.visual_assets.$requiredLabeledAsset
    if ($asset.text_mode -ne 'labeled' -or @($asset.exact_labels).Count -lt 3) {
        throw "Design system requires a labeled explanatory visual for $requiredLabeledAsset."
    }
    if (-not (Test-Path -LiteralPath (Join-Path $root $asset.path) -PathType Leaf)) {
        throw "Design-system visual asset is missing: $($asset.path)"
    }
}

[ordered]@{
    result = 'reader-facing-visual-delivery-passed'
    documents_checked = @($readerDocuments | Sort-Object -Unique).Count
    reader_delivery = 'PNG/JPG/WebP, plus reviewed user-requested GIF motion derivatives; Mermaid and SVG are maintainer sources.'
    in_image_text_contract = 'present'
    labeled_explanations = @('architecture_overview','file_organization','file_organization_concept','release_visual')
} | ConvertTo-Json -Depth 4
