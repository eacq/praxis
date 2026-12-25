[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [string]$Vault = $(Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path 'knowledge-vault'),
    [switch]$Execute
)

$ErrorActionPreference = 'Stop'
$plugins = @(
    @{ Id = 'obsidian-git'; Base = 'https://github.com/Vinzent03/obsidian-git/releases/download/2.38.6'; Files = @('main.js', 'manifest.json', 'styles.css') },
    @{ Id = 'dataview'; Base = 'https://github.com/blacksmithgu/obsidian-dataview/releases/download/0.5.70'; Files = @('main.js', 'manifest.json', 'styles.css') },
    @{ Id = 'omnisearch'; Base = 'https://github.com/scambier/obsidian-omnisearch/releases/download/1.29.3'; Files = @('main.js', 'manifest.json', 'styles.css') }
)
$pluginPlan = @()

foreach ($plugin in $plugins) {
    $target = Join-Path $Vault ".obsidian\plugins\$($plugin.Id)"
    $pluginPlan += [ordered]@{
        id = $plugin.Id
        target = $target
        urls = @($plugin.Files | ForEach-Object { "$($plugin.Base)/$_" })
    }
}

$result = [ordered]@{
    mode = 'preview'; vault = $Vault; network_request_sent = $false
    plugins = $pluginPlan; verified_files = 0
}
if (-not $Execute) { $result | ConvertTo-Json -Depth 6; return }
$base = Join-Path (Resolve-Path -LiteralPath $Vault).Path '.obsidian'
if (-not $PSCmdlet.ShouldProcess($base, 'Download and verify the complete plugin set before replacing files')) {
    $result.mode = 'skipped'
    $result | ConvertTo-Json -Depth 6
    return
}
$manifestPath = Join-Path $base 'plugin-manifest.json'
$manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
$batch = Join-Path $base ('.plugin-stage-' + [guid]::NewGuid().ToString('N'))
$items = @(foreach ($plugin in $plugins) {
    $folder = Join-Path $base ('plugins\' + $plugin.Id)
    foreach ($file in $plugin.Files) {
        $expected = $manifest.($plugin.Id).sha256.$file
        if ($expected -notmatch '^[A-Fa-f0-9]{64}$') { throw "Missing digest for $($plugin.Id)/$file" }
        $target = Join-Path $folder $file
        foreach ($part in $base,(Join-Path $base 'plugins'),$folder,$target) {
            if ((Test-Path -LiteralPath $part) -and ((Get-Item -LiteralPath $part -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Linked plugin path is outside the install scope.'
            }
        }
        $old = if ([IO.File]::Exists($target)) { (Get-FileHash -LiteralPath $target).Hash }
        $stage = Join-Path $batch ($plugin.Id + '-' + $file)
        [pscustomobject]@{uri="$($plugin.Base)/$file";target=$target;stage=$stage;expected=$expected;original=$old;backup=($stage + '.old')}
    }
})
$installed = [Collections.Generic.List[object]]::new()
$keep = $false
[void][IO.Directory]::CreateDirectory($batch)
try {
    foreach ($item in $items) {
        $result.network_request_sent = $true
        $null = Invoke-WebRequest -Uri $item.uri -OutFile $item.stage
        if ((Get-FileHash -LiteralPath $item.stage).Hash -ne $item.expected) { throw "Hash mismatch: $($item.uri)" }
    }
    foreach ($item in $items) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($item.target))
        if ($item.original) {
            if ((Get-FileHash -LiteralPath $item.target).Hash -ne $item.original) { throw 'Installed plugin changed before replacement.' }
            [IO.File]::Replace($item.stage,$item.target,$item.backup)
        } else { [IO.File]::Move($item.stage,$item.target) }
        $installed.Add($item)
        if ((Get-FileHash -LiteralPath $item.target).Hash -ne $item.expected) { throw 'Installed plugin readback failed.' }
        if ($item.original -and (Get-FileHash -LiteralPath $item.backup).Hash -ne $item.original) { throw 'Concurrent plugin edit.' }
        $result.verified_files++
    }
    $result.mode = 'installed'
} catch {
    $failure = $_
    for ($i = $installed.Count - 1; $i -ge 0; $i--) {
        $item = $installed[$i]
        try {
            if ((Get-FileHash -LiteralPath $item.target).Hash -ne $item.expected) { throw 'Concurrent edit.' }
            if ($item.original) { [IO.File]::Replace($item.backup,$item.target,$item.stage) }
            else { [IO.File]::Move($item.target,$item.stage) }
        } catch { $keep = $true }
    }
    if ($keep) { throw "Rollback conflict. Original files retained for review at $batch" }
    throw $failure
} finally {
    if (-not $keep) {
        foreach ($item in $items) {
            foreach ($path in $item.stage,$item.backup) {
                if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
            }
        }
        [IO.Directory]::Delete($batch)
    }
}
$result | ConvertTo-Json -Depth 6
