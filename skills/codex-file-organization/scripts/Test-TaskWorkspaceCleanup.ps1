[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Workspace,
    [switch]$AllowActive,
    [switch]$ExitOnFail
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Workspace -PathType Container)) { throw "Workspace not found: $Workspace" }
$ws = (Resolve-Path -LiteralPath $Workspace).Path.TrimEnd('\')
$manifestPath = Join-Path $ws 'manifest.json'
$allowedDirs = @('00-inbox', '10-active', '20-reference', '30-output', '40-archive')
$problems = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    $problems.Add('manifest.json is missing')
}
else {
    try {
        $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ([int]$manifest.schema_version -lt 1) { $problems.Add('manifest schema_version is invalid') }
        if ([string]::IsNullOrWhiteSpace([string]$manifest.task_id)) { $problems.Add('manifest task_id is empty') }
    }
    catch { $problems.Add('manifest.json is not valid JSON') }
}

Get-ChildItem -LiteralPath $ws -Force | ForEach-Object {
    $name = [string]$_.Name
    if ($_.PSIsContainer) {
        if ($name -notin $allowedDirs) { $problems.Add("Unregistered directory at workspace root: $name") }
        foreach ($protected in @('.git', '.codex')) {
            if (Test-Path -LiteralPath (Join-Path $_.FullName $protected)) { $problems.Add("Protected nested path inside workspace: $name\$protected") }
        }
    }
    else {
        if ($name -ne 'manifest.json' -and $name -notlike '*.timing.json') { $problems.Add("Stray file at workspace root: $name") }
    }
}

if (-not $AllowActive) {
    foreach ($d in @('00-inbox', '10-active', '20-reference')) {
        $dirPath = Join-Path $ws $d
        if (Test-Path -LiteralPath $dirPath -PathType Container) {
            Get-ChildItem -LiteralPath $dirPath -Recurse -File -Force | ForEach-Object {
                $problems.Add("Unarchived residue under $d : $($_.FullName.Substring($ws.Length + 1))")
            }
        }
    }
}

$passed = $problems.Count -eq 0
$result = [pscustomobject]@{
    passed = $passed
    workspace = $ws
    problem_count = $problems.Count
    problems = @($problems)
}
$json = $result | ConvertTo-Json -Depth 4
Write-Output $json
if ($ExitOnFail -and -not $passed) { throw 'Task workspace cleanup gate failed.' }