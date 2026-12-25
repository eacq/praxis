# Shared lexical and physical scope checks for inventory, backup, apply and recovery.
function Test-OrganizationProtected([string]$Relative) {
    return ($Relative -match '(^|[\\/])(\.git|\.codex|\.env[^\\/]*|\.sandbox-secrets|private-skill-config|auth\.json|\.ssh|\.aws|\.gnupg|\.azure|\.npmrc|\.netrc|90-private-local|node_modules|\.venv|codex-home)([\\/]|$)')
}

function Assert-OrganizationNoLink([string]$FullPath) {
    $cursor = [IO.Path]::GetFullPath($FullPath)
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw 'Linked paths are outside organization scope.'
            }
        }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
}

function Resolve-OrganizationChild([string]$Base,[string]$Relative) {
    if ([string]::IsNullOrWhiteSpace($Relative) -or [IO.Path]::IsPathRooted($Relative) -or
        $Relative -match '(^|[\\/])\.\.([\\/]|$)|[:*?]') { throw 'Unsafe relative path.' }
    $prefix = $Base.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar
    $full = [IO.Path]::GetFullPath([IO.Path]::Combine($prefix,$Relative))
    if (-not $full.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or $full.Length -le $prefix.Length) {
        throw 'Outside selected root.'
    }
    $suffix = $full.Substring($prefix.Length)
    if (Test-OrganizationProtected $suffix) { throw 'Protected file or folder.' }
    $cursor = $Base
    foreach ($part in ($suffix -split '[\\/]')) {
        if ($part -match '[. ]$') { throw 'Unsafe relative path component.' }
        $cursor = [IO.Path]::Combine($cursor,$part)
        if ((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Linked item outside organization scope.'
        }
    }
    return $full
}

# Broad discovery must leave project trees with their owners. An explicit managed
# subdirectory can still be inventoried under the normal tracked and privacy checks.
function Test-OrganizationOwnedDirectory([string]$Name) {
    return $Name -in @('agent','skills','scripts','config','plugins','projects','docs','knowledge','knowledge-vault',
        'src','lib','tests','runtime-environments','.runtime','.artifacts','artifacts','.agents','.vscode')
}

function Assert-OrganizationUntracked([string]$Root, $Paths) {
    $repo = @(& git --no-optional-locks -C $Root rev-parse --show-toplevel 2>$null)
    if ($LASTEXITCODE -or $repo.Count -ne 1) {
        if (Test-Path -LiteralPath (Join-Path $Root '.git')) { throw 'Git scope unavailable.' }
        return
    }
    $tracked = @(& git --no-optional-locks -C $Root -c core.quotePath=false ls-files --cached)
    if ($LASTEXITCODE) { throw 'Git tracked paths unavailable.' }
    foreach ($item in $tracked) {
        if ($Paths.Contains($item.Replace('/','\'))) { throw 'Tracked paths require owner review before organization.' }
    }
}

function Get-OrganizationFiles([string]$Directory,[switch]$SkipBuckets) {
    $queue = [Collections.Generic.Stack[string]]::new()
    $queue.Push($Directory)
    while ($queue.Count) {
        $current = $queue.Pop()
        foreach ($entry in Get-ChildItem -LiteralPath $current -Force) {
            if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or (Test-OrganizationProtected $entry.Name)) { continue }
            if ($entry.PSIsContainer) {
                if ($SkipBuckets -and $current -eq $Directory -and
                    ($entry.Name -in @('00-inbox','10-active','20-reference','30-output','40-archive') -or
                     (Test-OrganizationOwnedDirectory $entry.Name))) { continue }
                $queue.Push($entry.FullName)
            } else { $entry }
        }
    }
}

function Get-OrganizationHash([string]$File) {
    return (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-OrganizationEntryHash($Entry) {
    $stream = $Entry.Open()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose(); $stream.Dispose() }
}


function Get-OrganizationBackupRoot([string]$Base,$Policy) {
    if ($Policy.backup_root) {
        if (-not [IO.Path]::IsPathRooted([string]$Policy.backup_root)) { throw 'Use an absolute backup root.' }
        return [IO.Path]::GetFullPath([string]$Policy.backup_root)
    }
    return Join-Path (Split-Path -Parent $Base) ('.' + (Split-Path -Leaf $Base) + '-codex-backups')
}

function Get-OrganizationBytesHash([byte[]]$Data) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Data)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Set-OrganizationData([string]$File,[byte[]]$Data,[string]$Expected) {
    $stage = $File + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    $previous = $stage + '.old'
    try {
        [IO.File]::WriteAllBytes($stage,$Data)
        if ($Expected) {
            if ((Get-OrganizationHash $File) -ne $Expected) { throw 'Data changed before replacement.' }
            [IO.File]::Replace($stage,$File,$previous)
            if ((Get-OrganizationHash $previous) -ne $Expected) { throw "Concurrent edit preserved: $previous" }
            [IO.File]::Delete($previous)
        } else { [IO.File]::Move($stage,$File) }
    } finally { if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) } }
}

function Set-OrganizationManifest([string]$File,$Record,[string]$Expected) {
    $json = ($Record | ConvertTo-Json -Depth 8) + [Environment]::NewLine
    $data = [Text.UTF8Encoding]::new($false).GetBytes($json)
    Set-OrganizationData $File $data $Expected
    return Get-OrganizationBytesHash $data
}
