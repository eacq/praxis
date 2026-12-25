[CmdletBinding(PositionalBinding = $false)]
param()

$ErrorActionPreference = 'Stop'

function Find-AsarFileNode {
    param([Parameter(Mandatory)]$Node, [string]$Prefix = '')
    foreach ($property in $Node.files.PSObject.Properties) {
        $path = if ($Prefix) { $Prefix + '/' + $property.Name } else { $property.Name }
        if ($property.Value.PSObject.Properties.Name -contains 'files') {
            $found = Find-AsarFileNode -Node $property.Value -Prefix $path
            if ($found) { return $found }
        } elseif ($path -match '^webview/assets/app-initial-[^/]+\.js$') {
            return [pscustomobject]@{ path = $path; node = $property.Value }
        }
    }
    return $null
}

$package = Get-AppxPackage -Name 'OpenAI.Codex' | Sort-Object Version -Descending | Select-Object -First 1
if (-not $package) { throw 'OpenAI.Codex AppX package was not found.' }
$asarPath = Join-Path $package.InstallLocation 'app\resources\app.asar'
if (-not (Test-Path -LiteralPath $asarPath -PathType Leaf)) { throw 'Codex app.asar was not found.' }

$stream = [IO.File]::OpenRead($asarPath)
try {
    $prefix = New-Object byte[] 16
    if ($stream.Read($prefix, 0, 16) -ne 16) { throw 'Codex app.asar header is truncated.' }
    $headerSize = [BitConverter]::ToUInt32($prefix, 4)
    $jsonSize = [BitConverter]::ToUInt32($prefix, 12)
    if ($jsonSize -lt 2 -or $jsonSize -gt 64MB) { throw 'Codex app.asar header size is outside the supported boundary.' }
    $jsonBytes = New-Object byte[] $jsonSize
    if ($stream.Read($jsonBytes, 0, $jsonBytes.Length) -ne $jsonBytes.Length) { throw 'Codex app.asar JSON header is truncated.' }
    $header = ([Text.Encoding]::UTF8.GetString($jsonBytes)).Trim([char]0) | ConvertFrom-Json
    $asset = Find-AsarFileNode -Node $header
    if (-not $asset) { throw 'Codex renderer app-initial asset was not found.' }
    $size = [int64]$asset.node.size
    if ($size -lt 1 -or $size -gt 64MB) { throw 'Codex renderer asset size is outside the supported boundary.' }
    $assetBytes = New-Object byte[] ([int]$size)
    $assetStart = 8 + [int64]$headerSize + [int64]$asset.node.offset
    [void]$stream.Seek($assetStart, [IO.SeekOrigin]::Begin)
    if ($stream.Read($assetBytes, 0, $assetBytes.Length) -ne $assetBytes.Length) { throw 'Codex renderer asset is truncated.' }
    $renderer = [Text.Encoding]::UTF8.GetString($assetBytes)
} finally {
    $stream.Dispose()
}

$anchors = [ordered]@{
    global_app_route = $renderer.Contains('/mcp-app/')
    global_entrypoint = $renderer.Contains('mcp-global')
    default_visibility_contract = $renderer.Contains('visibleByDefault')
    sidebar_customization_state = $renderer.Contains('inline-sidebar-customization-state-by-account-id-v1')
}
$supported = -not (@($anchors.Values | Where-Object { -not $_ }).Count)

[pscustomobject][ordered]@{
    status = if ($supported) { 'supported' } else { 'degraded' }
    model = 'codex-multica-shell-capability-probe'
    package_name = $package.Name
    package_full_name = $package.PackageFullName
    package_version = [string]$package.Version
    install_location = $package.InstallLocation
    app_asar_sha256 = (Get-FileHash -LiteralPath $asarPath -Algorithm SHA256).Hash.ToLowerInvariant()
    renderer_asset = $asset.path
    anchors = $anchors
    capability_supported = $supported
    signed_package_modified = $false
} | ConvertTo-Json -Depth 5
