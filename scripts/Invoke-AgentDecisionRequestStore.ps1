[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('New', 'Answer', 'Expire', 'List')]
    [string]$Action,
    [string]$RepositoryRoot = '',
    [string]$StorePath,
    [string]$WorkItemId,
    [string]$Question,
    [ValidateSet('ask', 'approve', 'choose', 'confirm-destructive')]
    [string]$Kind = 'ask',
    [string]$AnswerText,
    [string]$ResponseValue,
    [string]$Reason,
    [string]$RequestId,
    [string]$IdempotencyKey,
    [int]$NowOffsetHours = 0,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)

if (-not $Apply -and $Action -in @('New', 'Answer', 'Expire')) { throw 'Decision request store mutations require -Apply.' }

$contractPath = Join-Path $root 'config\agent-decision-request-contract.json'
if (-not (Test-Path -LiteralPath $contractPath -PathType Leaf)) { throw 'Decision request contract is missing.' }
$contract = [IO.File]::ReadAllText($contractPath, $utf8Strict) | ConvertFrom-Json
$retentionHours = [int]$contract.retention.max_age_hours
$duplicateBehavior = [string]$contract.idempotency.duplicate_behavior
$conflictBehavior = [string]$contract.idempotency.conflict_behavior
if ($retentionHours -le 0) { throw 'Decision request contract must declare a positive retention window.' }
if ($duplicateBehavior -cne 'return-existing') { throw 'Decision request contract must return existing records for duplicate keys.' }
if ($conflictBehavior -cne 'reject') { throw 'Decision request contract must reject conflicting duplicate keys.' }

if ([string]::IsNullOrWhiteSpace($StorePath)) {
    $StorePath = Join-Path $root '.codex\project\agent-collaboration-workspace\decision-requests.json'
}
$storeFile = [IO.Path]::GetFullPath($StorePath)

function New-Store {
    return [pscustomobject][ordered]@{
        schema_version = 1
        model = 'agent-decision-request-store'
        authority = 'workspace-decision-request-store'
        updated_at = [DateTime]::UtcNow.ToString('o')
        requests = @()
        idempotency = [pscustomobject]@{}
    }
}

function Read-Store {
    if (-not (Test-Path -LiteralPath $storeFile -PathType Leaf)) { return New-Store }
    try {
        $store = [IO.File]::ReadAllText($storeFile, $utf8Strict) | ConvertFrom-Json
    } catch {
        throw 'Existing decision-requests.json is malformed; refusing to overwrite it.'
    }
    if ([int]$store.schema_version -ne 1) { throw 'Decision request store schema_version 1 is required.' }
    if ($null -eq $store.PSObject.Properties['requests']) {
        $store | Add-Member -NotePropertyName requests -NotePropertyValue @() -Force
    }
    if ($null -eq $store.PSObject.Properties['idempotency']) {
        $store | Add-Member -NotePropertyName idempotency -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    return $store
}

function Write-Store([object]$Store) {
    $Store.updated_at = [DateTime]::UtcNow.ToString('o')
    $parent = Split-Path -Parent $storeFile
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
    $payload = (($Store | ConvertTo-Json -Depth 20) + [Environment]::NewLine)
    $tempFile = "$storeFile.writing-$PID"
    [IO.File]::WriteAllText($tempFile, $payload, $utf8)
    if (Test-Path -LiteralPath $storeFile -PathType Leaf) {
        Move-Item -LiteralPath $tempFile -Destination $storeFile -Force
    } else {
        Move-Item -LiteralPath $tempFile -Destination $storeFile
    }
}

function Get-ContentHash([string]$Value) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Value))
    } finally {
        $sha.Dispose()
    }
    return (($bytes | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Assert-Key([string]$Key) {
    if ([string]::IsNullOrWhiteSpace($Key)) { return }
    if ($Key -notmatch '^[A-Za-z0-9][A-Za-z0-9._:-]{7,127}$') {
        throw 'IdempotencyKey must be 8-128 characters of letters, digits, dot, underscore, colon, or hyphen.'
    }
}

function Read-JsonBody {
    return [pscustomobject][ordered]@{}
}

Assert-Key $IdempotencyKey

$result = $null
switch ($Action) {
    'New' {
        if ([string]::IsNullOrWhiteSpace($Question) -or $Question.Trim().Length -gt 2000) { throw 'Question must be non-empty and 2000 characters or fewer.' }
        $store = Read-Store
        $contentHash = Get-ContentHash ("new|{0}|{1}|{2}" -f $Kind, $WorkItemId, $Question.Trim())
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
            $prior = $store.idempotency.PSObject.Properties[$IdempotencyKey]
            if ($null -ne $prior) {
                if ([string]$prior.Value.content_hash -cne $contentHash) { throw 'IdempotencyKey was reused with different content; conflicting duplicates are rejected.' }
                $existing = @($store.requests | Where-Object { [string]$_.id -eq [string]$prior.Value.request_id })
                if ($existing.Count -ne 1) { throw 'Idempotency registry points at a request that is no longer stored.' }
                $result = [pscustomobject][ordered]@{ status = 'passed'; replayed = $true; request = $existing[0] }
                break
            }
        }
        $createdAt = [DateTime]::UtcNow.ToString('o')
        $expiresAt = [DateTime]::UtcNow.AddHours($retentionHours).ToString('o')
        $request = [pscustomobject][ordered]@{
            id = 'decision-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
            kind = $Kind
            status = 'pending'
            work_item_id = if ([string]::IsNullOrWhiteSpace($WorkItemId)) { $null } else { $WorkItemId.Trim() }
            question = $Question.Trim()
            created_at = $createdAt
            expires_at = $expiresAt
            retention_hours = $retentionHours
            answered_at = $null
            answer_text = $null
            authority_executed = $false
            contract = 'config/agent-decision-request-contract.json'
            contract_version = [int]$contract.schema_version
        }
        $store.requests = @($store.requests) + $request
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
            $entry = [pscustomobject][ordered]@{ request_id = $request.id; content_hash = $contentHash; action = 'New'; created_at = $createdAt }
            $store.idempotency | Add-Member -NotePropertyName $IdempotencyKey -NotePropertyValue $entry -Force
        }
        Write-Store $store
        $result = [pscustomobject][ordered]@{ status = 'passed'; replayed = $false; request = $request }
    }
    'Answer' {
        if ([string]::IsNullOrWhiteSpace($RequestId)) { throw 'Answer requires RequestId.' }
        if ($AnswerText.Length -gt 4000) { throw 'AnswerText must be 4000 characters or fewer.' }
        $store = Read-Store
        $matches = @($store.requests | Where-Object { [string]$_.id -eq $RequestId })
        if ($matches.Count -ne 1) { throw "Decision request was not found: $RequestId" }
        $request = $matches[0]
        $contentHash = Get-ContentHash ("answer|{0}|{1}" -f $RequestId, $AnswerText.Trim())
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
            $prior = $store.idempotency.PSObject.Properties[$IdempotencyKey]
            if ($null -ne $prior) {
                if ([string]$prior.Value.content_hash -cne $contentHash) { throw 'IdempotencyKey was reused with different content; conflicting duplicates are rejected.' }
                $result = [pscustomobject][ordered]@{ status = 'passed'; replayed = $true; request = $request }
                break
            }
        }
        if ([string]$request.status -cne 'pending') { throw "Only pending requests may be answered; current status is $($request.status)." }
        $kind = [string]$request.kind
        if ($kind -in @('ask', 'choose') -and [string]::IsNullOrWhiteSpace($AnswerText)) { throw 'AnswerText is required for ask and choose decisions.' }
        $value = [string]$ResponseValue
        $reason = [string]$Reason
        if ($kind -in @('approve', 'confirm-destructive')) {
            $allowed = @('approved', 'rejected', 'confirmed', 'declined')
            if ($value -notin $allowed) { throw "Kind $kind requires ResponseValue in $($allowed -join ', ')." }
            if ($value -in @('rejected', 'declined')) {
                if ([string]::IsNullOrWhiteSpace($reason) -or $reason.Trim().Length -lt 10) { throw "A rejected or declined decision requires a Reason of at least ten characters." }
            }
        } elseif ($kind -ceq 'choose') {
            if ([string]::IsNullOrWhiteSpace($value)) { throw 'Kind choose requires ResponseValue to name the selected option.' }
        }
        $request.status = 'answered'
        $request.answered_at = [DateTime]::UtcNow.ToString('o')
        $request.answer_text = $AnswerText.Trim()
        $request | Add-Member -NotePropertyName response_value -NotePropertyValue $value -Force
        $request | Add-Member -NotePropertyName reason -NotePropertyValue $reason -Force
        $request.authority_executed = $false
        $store.requests = @($store.requests | ForEach-Object { if ([string]$_.id -eq $RequestId) { $request } else { $_ } })
        if (-not [string]::IsNullOrWhiteSpace($IdempotencyKey)) {
            $entry = [pscustomobject][ordered]@{ request_id = $RequestId; content_hash = $contentHash; action = 'Answer'; created_at = [DateTime]::UtcNow.ToString('o') }
            $store.idempotency | Add-Member -NotePropertyName $IdempotencyKey -NotePropertyValue $entry -Force
        }
        Write-Store $store
        $result = [pscustomobject][ordered]@{ status = 'passed'; replayed = $false; request = $request }
    }
    'Expire' {
        $store = Read-Store
        $now = [DateTime]::UtcNow.AddHours($NowOffsetHours)
        $expired = 0
        foreach ($request in @($store.requests)) {
            if ([string]$request.status -cne 'pending') { continue }
            $expires = [DateTime]::MinValue
            $styles = [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal
            if (-not [DateTime]::TryParse([string]$request.expires_at, [Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$expires)) { continue }
            if ($expires -le $now) {
                $request.status = 'expired'
                $expired++
            }
        }
        if ($expired -gt 0) { Write-Store $store }
        $result = [pscustomobject][ordered]@{ status = 'passed'; expired_count = $expired; now_offset_hours = $NowOffsetHours }
    }
    'List' {
        $store = Read-Store
        $pending = @($store.requests | Where-Object { [string]$_.status -eq 'pending' }).Count
        $result = [pscustomobject][ordered]@{ status = 'passed'; store = $storeFile; requests = @($store.requests); pending_count = $pending }
    }
}

$result | ConvertTo-Json -Depth 20 -Compress
