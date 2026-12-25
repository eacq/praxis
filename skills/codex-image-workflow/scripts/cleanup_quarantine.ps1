[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$QuarantineRoot = $(if ($env:CODEX_IMAGE_QUARANTINE_ROOT) { $env:CODEX_IMAGE_QUARANTINE_ROOT } else { Join-Path $PSScriptRoot '..\..\..\knowledge-vault\.image-hosting\quarantine' }),
    [ValidateRange(1,36500)][int]$RetentionDays = 7,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $QuarantineRoot)) { return }
$resolved = (Resolve-Path -LiteralPath $QuarantineRoot).Path
if ((Split-Path -Leaf $resolved) -ne 'quarantine') {
    throw "Unexpected quarantine path: $resolved"
}
if ((Get-Item -LiteralPath $resolved -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked quarantine root is not supported.' }
$cutoff = (Get-Date).AddDays(-$RetentionDays)
Get-ChildItem -LiteralPath $resolved -Directory | Where-Object LastWriteTime -lt $cutoff | ForEach-Object {
    $batch = $_
    if ($batch.Name -notmatch '^\d{8}T\d{12}Z$' -or ($batch.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    $marker = Join-Path $batch.FullName '.migration.json'
    if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) { return }
    if ((Get-Item -LiteralPath $marker -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    try { $receipt = [IO.File]::ReadAllText($marker) | ConvertFrom-Json } catch { return }
    if ($receipt.provider -ne 'bilibili-article-cover' -or $receipt.status -ne 'committed' -or
        $receipt.created_at -ne $batch.Name -or -not $receipt.entries) { return }
    $items = @(Get-ChildItem -LiteralPath $batch.FullName -Recurse -Force)
    if (@($items | Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $_.LastWriteTime -ge $cutoff }).Count) { return }
    $files = @($items | Where-Object { -not $_.PSIsContainer -and $_.FullName -ne $marker })
    if ($files.Count -ne @($receipt.entries).Count) { return }
    $byName = @{}
    foreach ($item in $receipt.entries) {
        if (-not $item.source -or $byName.ContainsKey($item.source)) { return }
        $byName[$item.source] = $item.sha256
    }
    foreach ($file in $files) {
        $name = $file.FullName.Substring($batch.FullName.Length + 1)
        if ($name -notmatch '\.(png|jpe?g|gif|webp|bmp)$' -or (Get-FileHash -LiteralPath $file.FullName).Hash -ne $byName[$name]) { return }
    }
    if (-not $Apply) { [pscustomobject]@{ candidate=$batch.Name; files=$files.Count; applied=$false }; return }
    if ($PSCmdlet.ShouldProcess($_.FullName, "Delete expired image quarantine")) {
        Remove-Item -LiteralPath $_.FullName -Recurse -Force
    }
}
