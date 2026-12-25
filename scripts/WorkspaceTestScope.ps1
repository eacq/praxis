# Shared isolation for workspace persistence, recovery and projection tests.
function Invoke-WorkspaceTestScope {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepositoryRoot,
        [Parameter(Mandatory)][scriptblock]$Run
    )
    $basePath = (Resolve-Path -LiteralPath $RepositoryRoot).Path
    foreach ($directory in '.runtime','tmp') {
        $basePath = Join-Path $basePath $directory
        if (-not (Test-Path -LiteralPath $basePath)) {
            New-Item -ItemType Directory -Path $basePath -Force | Out-Null
        }
        $folder = Get-Item -LiteralPath $basePath -Force
        if (-not $folder.PSIsContainer -or ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Workspace fixture requires a local, unlinked temporary root.'
        }
    }
    $token = 'workspace-' + [guid]::NewGuid().ToString('N')
    $scratch = Join-Path $basePath $token
    New-Item -ItemType Directory -Path $scratch -ErrorAction Stop | Out-Null
    try {
        & $Run $scratch
    } finally {
        $actual = Get-Item -LiteralPath $scratch -Force
        if ($actual.Parent.FullName -ine $basePath -or $actual.Name -cne $token -or
            ($actual.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            ((Resolve-Path -LiteralPath $scratch).Path -ine [IO.Path]::GetFullPath($scratch))) {
            throw 'Unexpected workspace test directory. Preserving it for inspection.'
        }
        Remove-Item -LiteralPath $actual.FullName -Recurse -Force
    }
}
