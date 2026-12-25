# Map each byte to exactly one character. Never decode as UTF-8 or strip a BOM.
function Get-TermTextDigest([byte[]]$Bytes) {
    if ([Array]::IndexOf($Bytes, [byte]13) -ge 0) {
        $binary = [Text.Encoding]::GetEncoding(28591)
        $Bytes = $binary.GetBytes($binary.GetString($Bytes).Replace("`r`n","`n").Replace("`r","`n"))
    }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Get-FileHashLower([string]$Path) {
    $extension = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    $textExtensions = @('.md','.txt','.ps1','.psm1','.psd1','.py','.js','.mjs','.ts','.json','.jsonl','.yaml','.yml','.toml','.xml','.svg','.drawio','.html','.css','.csv')
    if ($extension -notin $textExtensions) {
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return Get-TermTextDigest ([IO.File]::ReadAllBytes($Path))
}
