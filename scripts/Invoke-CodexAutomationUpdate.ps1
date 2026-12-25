[CmdletBinding(PositionalBinding = $false)]
param(
    [ValidateSet('view', 'create', 'update', 'delete')]
    [string]$Mode = 'view',

    [string]$Id,

    [string]$Name,

    [string]$Prompt,

    [string]$Rrule,

    [ValidateSet('ACTIVE', 'PAUSED')]
    [string]$Status,

    [ValidateSet('heartbeat', 'cron')]
    [string]$Kind = 'heartbeat',

    [ValidateSet('local', 'thread')]
    [string]$Destination = 'thread',

    [string]$TargetThreadId,

    [string]$NotificationPolicy,

    [string]$AutomationHome = $(if ($env:CODEX_HOME) { Join-Path $env:CODEX_HOME 'automations' } else { Join-Path $HOME '.codex/automations' }),

    [string]$DefaultTargetThreadId = ''
)

$ErrorActionPreference = 'Stop'
$automationHomePath = (Resolve-Path -LiteralPath $AutomationHome).Path

function Get-AutomationTomlPath {
    param([string]$AutomationId)
    if (-not $AutomationId) { throw 'Automation id is required.' }
    return (Join-Path $automationHomePath (Join-Path $AutomationId 'automation.toml'))
}

function Read-AutomationRecord {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Automation record not found: $Path" }
    $text = [System.IO.File]::ReadAllText($Path, (New-Object System.Text.UTF8Encoding($false)))
    return $text
}

function Write-AutomationRecord {
    param([string]$Path, [string]$Text)
    $parent = Split-Path -Parent $Path
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function ConvertTo-TomlValue {
    param([string]$Value)
    if ([string]::IsNullOrEmpty($Value)) { return '' }
    return ($Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n'))
}

function ConvertFrom-TomlValue {
    param([string]$Value)
    if ($null -eq $Value) { return '' }
    return ($Value.Replace('\n', "`n").Replace('\r', "`r").Replace('\"', '"').Replace('\\', '\'))
}

function Get-AutomationId {
    param([string]$AutomationId, [string]$AutomationName)
    if (-not [string]::IsNullOrWhiteSpace($AutomationId)) { return $AutomationId.Trim() }
    if (-not [string]::IsNullOrWhiteSpace($AutomationName)) {
        return ($AutomationName.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    }
    throw 'Automation id or name is required.'
}

switch ($Mode) {
    'view' {
        if ($Id) {
            $path = Get-AutomationTomlPath -AutomationId $Id
            $record = Read-AutomationRecord -Path $path
            [pscustomobject][ordered]@{
                mode = 'view'
                id = $Id
                path = $path
                automation = $record
            } | ConvertTo-Json -Depth 4
        }
        else {
            $list = @()
            if (Test-Path -LiteralPath $automationHomePath) {
                foreach ($dir in (Get-ChildItem -LiteralPath $automationHomePath -Directory -ErrorAction SilentlyContinue)) {
                    $toml = Join-Path $dir.FullName 'automation.toml'
                    if (Test-Path -LiteralPath $toml -PathType Leaf) {
                        $list += [pscustomobject][ordered]@{ id = $dir.Name; path = $toml; modified_utc = (Get-Item -LiteralPath $toml).LastWriteTimeUtc.ToString('o') }
                    }
                }
            }
            [pscustomobject][ordered]@{ mode = 'view'; automations = @($list) } | ConvertTo-Json -Depth 4
        }
    }

    'create' {
        if (-not $Name) { throw 'name is required for create.' }
        if (-not $Prompt) { throw 'prompt is required for create.' }
        if (-not $Rrule) { throw 'rrule is required for create.' }
        if ($Kind -ne 'heartbeat') { throw 'Only heartbeat automation create is supported by this adapter.' }
        $automationId = Get-AutomationId -AutomationId $Id -AutomationName $Name
        $path = Get-AutomationTomlPath -AutomationId $automationId
        if (Test-Path -LiteralPath $path -PathType Leaf) { throw "Automation already exists: $automationId" }
        $threadId = if ($TargetThreadId) { $TargetThreadId } else { $DefaultTargetThreadId }
        if ([string]::IsNullOrWhiteSpace($threadId)) { throw 'An explicit target thread is required.' }
        $effectiveStatus = if ($Status) { $Status } else { 'ACTIVE' }
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $toml = @(
            'version = 1'
            ('id = "{0}"' -f (ConvertTo-TomlValue $automationId))
            ('kind = "{0}"' -f (ConvertTo-TomlValue $Kind))
            ('name = "{0}"' -f (ConvertTo-TomlValue $Name))
            ('prompt = "{0}"' -f (ConvertTo-TomlValue $Prompt))
            ('status = "{0}"' -f (ConvertTo-TomlValue $effectiveStatus))
            ('rrule = "{0}"' -f (ConvertTo-TomlValue $Rrule))
            ('target_thread_id = "{0}"' -f (ConvertTo-TomlValue $threadId))
            if ($NotificationPolicy) { ('notification_policy = "{0}"' -f (ConvertTo-TomlValue $NotificationPolicy)) }
            ('created_at = {0}' -f $now)
            ('updated_at = {0}' -f $now)
        ) -join "`n"
        Write-AutomationRecord -Path $path -Text ($toml + "`n")
        [pscustomobject][ordered]@{
            mode = 'create'
            id = $automationId
            kind = $Kind
            status = $effectiveStatus
            target_thread_id = $threadId
            path = $path
        } | ConvertTo-Json -Depth 4
    }

    'update' {
        $automationId = Get-AutomationId -AutomationId $Id -AutomationName $Name
        $path = Get-AutomationTomlPath -AutomationId $automationId
        $record = Read-AutomationRecord -Path $path
        $linePattern = '(?m)^\s*(?<key>[a-z_]+)\s*=\s*"(?<value>[^"]*)"\s*$'
        $fields = [ordered]@{}
        foreach ($m in [regex]::Matches($record, $linePattern)) {
            $fields[$m.Groups['key'].Value] = ConvertFrom-TomlValue $m.Groups['value'].Value
        }
        $intPattern = '(?m)^\s*(?<key>[a-z_]+)\s*=\s*(?<value>[0-9]+)\s*$'
        foreach ($m in [regex]::Matches($record, $intPattern)) {
            if (-not $fields.Contains($m.Groups['key'].Value)) {
                $fields[$m.Groups['key'].Value] = $m.Groups['value'].Value
            }
        }
        $updates = [ordered]@{}
        if ($Name) { $updates['name'] = $Name }
        if ($Prompt) { $updates['prompt'] = $Prompt }
        if ($Rrule) { $updates['rrule'] = $Rrule }
        if ($Status) { $updates['status'] = $Status }
        if ($Kind) { $updates['kind'] = $Kind }
        if ($NotificationPolicy) { $updates['notification_policy'] = $NotificationPolicy }
        if ($TargetThreadId) { $updates['target_thread_id'] = $TargetThreadId }
        foreach ($key in $updates.Keys) { $fields[$key] = $updates[$key] }
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $fields['updated_at'] = [string]$now
        $lines = @('version = 1')
        foreach ($key in $fields.Keys) {
            if ($key -eq 'version') { continue }
            if ($key -in @('created_at', 'updated_at')) {
                $lines += ('{0} = {1}' -f $key, $fields[$key])
            }
            else {
                $lines += ('{0} = "{1}"' -f $key, (ConvertTo-TomlValue ([string]$fields[$key])))
            }
        }
        Write-AutomationRecord -Path $path -Text (($lines -join "`n") + "`n")
        [pscustomobject][ordered]@{
            mode = 'update'
            id = $automationId
            changed_fields = @($updates.Keys)
            path = $path
        } | ConvertTo-Json -Depth 4
    }

    'delete' {
        $automationId = Get-AutomationId -AutomationId $Id -AutomationName $Name
        $path = Get-AutomationTomlPath -AutomationId $automationId
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Automation record not found: $automationId" }
        $dir = Split-Path -Parent $path
        Remove-Item -LiteralPath $dir -Recurse -Force
        [pscustomobject][ordered]@{ mode = 'delete'; id = $automationId; delete_status = 'deleted' } | ConvertTo-Json -Depth 4
    }
}
