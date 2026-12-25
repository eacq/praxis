[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [int]$Limit = 20
)

$ErrorActionPreference = 'Stop'
if ($Limit -lt 1) { throw 'Limit must be at least 1.' }

$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$sessionRoot = Join-Path $root '.codex\project\agent-sessions'
if (-not (Test-Path -LiteralPath $sessionRoot -PathType Container)) {
    throw "Agent session root is missing: $sessionRoot"
}

# Root sessions use the canonical global-experience timestamp/id form. Child
# sessions append `--<child-id>` and must never be parsed as root sessions.
$rootSessionPattern = '^global-experience-\d{8}T\d{6}Z-[0-9a-f]{8}$'
$rootCandidates = @(
    Get-ChildItem -LiteralPath $sessionRoot -Directory |
        Where-Object { $_.Name -match $rootSessionPattern } |
        Sort-Object LastWriteTime -Descending
)

$records = New-Object System.Collections.Generic.List[object]
$errors = New-Object System.Collections.Generic.List[object]
foreach ($directory in $rootCandidates) {
    $statePath = Join-Path $directory.FullName 'state.json'
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        $errors.Add([ordered]@{
            directory = $directory.Name
            error = 'state.json is missing'
        })
        continue
    }

    try {
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($state.model -ne 'global-experience-agent' -or $state.agent_id -ne 'global-experience-agent') {
            $errors.Add([ordered]@{
                directory = $directory.Name
                error = 'state.json does not identify the global-experience-agent root'
            })
            continue
        }

        $records.Add([ordered]@{
            session_id = [string]$state.session_id
            directory = $directory.Name
            status = [string]$state.status
            phase = [string]$state.phase
            pending_writes = @($state.pending_writes).Count
            active_operation = $state.active_operation
            save_point_accepted = [bool]$state.last_save_point.accepted
            updated_at = [string]$state.updated_at
        })
    } catch {
        $errors.Add([ordered]@{
            directory = $directory.Name
            error = $_.Exception.Message
        })
    }
}

$excluded = @(
    Get-ChildItem -LiteralPath $sessionRoot -Directory |
        Where-Object { $_.Name -notmatch $rootSessionPattern } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First $Limit -ExpandProperty Name
)
$recordArray = [object[]]$records.ToArray()
$errorArray = [object[]]$errors.ToArray()

[ordered]@{
    repository_root = $root
    session_root = $sessionRoot
    root_session_pattern = $rootSessionPattern
    root_session_count = $records.Count
    sessions = @($recordArray | Select-Object -First $Limit)
    errors = @($errorArray)
    excluded_count = @(
        Get-ChildItem -LiteralPath $sessionRoot -Directory |
            Where-Object { $_.Name -notmatch $rootSessionPattern }
    ).Count
    excluded_sample = $excluded
    status = if ($errors.Count -eq 0) { 'ok' } else { 'partial' }
} | ConvertTo-Json -Depth 8
