[CmdletBinding()]
param(
    [string]$ProjectRoot = (Get-Location).Path,
    [Parameter(Mandatory = $true)][string]$Owner,
    [Parameter(Mandatory = $true)][string]$Name,
    [Parameter(Mandatory = $true)][string]$Trigger,
    [Parameter(Mandatory = $true)][ValidateRange(1, 1000)][int]$ObservedOccurrences,
    [Parameter(Mandatory = $true)][string[]]$Inputs,
    [Parameter(Mandatory = $true)][string]$Validation,
    [ValidateSet('PowerShell','Python','Node','Shell','Go','Rust','CSharp','ExistingScript')]
    [string]$Language = 'PowerShell',
    [ValidateSet('ReadOnly','LocalReversible','ExternalOrIrreversible')]
    [string]$Risk = 'ReadOnly',
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path
if ($Inputs.Count -eq 0 -or @($Inputs | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) { throw 'Automation candidates require explicit stable inputs.' }
if ([string]::IsNullOrWhiteSpace($Validation)) { throw 'Automation candidates require a validation command or observable check.' }
if ([string]::IsNullOrWhiteSpace($Owner) -or [string]::IsNullOrWhiteSpace($Trigger) -or
    $Name -notmatch '[\p{L}\p{Nd}]') { throw 'Supply an owner, trigger and recognizable candidate name.' }

$status = if ($Risk -eq 'ExternalOrIrreversible') {
    'requires-explicit-authorization'
} elseif ($ObservedOccurrences -ge 2) {
    'eligible-for-script-trial'
} else {
    'candidate-needs-repeat-evidence'
}
$slug = ($Name.ToLowerInvariant() -replace '[^a-z0-9]+','-').Trim('-')
# Preserve the existing English identifiers. Mixed and non-Latin names must
# not collapse to a shared ASCII suffix (or an empty Windows filename).
if ($Name -match '[^\x00-\x7f]' -or $slug.Length -gt 100 -or $slug -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])$') {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $key = [Text.Encoding]::UTF8.GetBytes($Owner + [char]0 + $Name.Normalize())
        $slug = 'workflow-' + [BitConverter]::ToString($sha.ComputeHash($key)).Replace('-','').ToLowerInvariant().Substring(0,24)
    } finally { $sha.Dispose() }
}
$relative = ".codex/project/automation-candidates/$slug.json"
$record = [ordered]@{
    schema_version = 1
    name = $Name
    owner = $Owner
    trigger = $Trigger
    observed_occurrences = $ObservedOccurrences
    inputs = @($Inputs)
    validation = $Validation
    language = $Language
    risk = $Risk
    status = $status
    script_trial_rule = 'Treat the script as a first-class owner asset. It may be split, merged, refactored, or moved to a more suitable language only with explicit caller contracts, baseline/equivalence evidence, and the same authorization boundary. Preserve explicit authorization for external, irreversible, credential, installation, publication, or destructive actions.'
    created_at = [DateTime]::UtcNow.ToString('o')
}
if ($Apply) {
    $path = Join-Path $root $relative
    $previous = $null
    foreach ($part in '.codex','.codex/project','.codex/project/automation-candidates',$relative) {
        $item = Get-Item -LiteralPath (Join-Path $root $part) -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Refusing a linked candidate path.' }
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $previous = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($previous.name -cne $Name -or $previous.owner -cne $Owner) { throw 'Candidate identity collision. Preserve both sources.' }
        $record.created_at = $previous.created_at
        if (($previous | ConvertTo-Json -Depth 5 -Compress) -ceq ($record | ConvertTo-Json -Depth 5 -Compress)) {
            $record['path'] = $relative
            $record | ConvertTo-Json -Depth 5
            return
        }
    }
    $temp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    [IO.File]::WriteAllText($temp, (($record | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    if ($previous) {
        [IO.File]::Replace($temp, $path, ($path + '.' + [guid]::NewGuid().ToString('N') + '.bak'))
    } else {
        [IO.File]::Move($temp, $path)
    }
    $record['path'] = $relative
}
$record | ConvertTo-Json -Depth 5
