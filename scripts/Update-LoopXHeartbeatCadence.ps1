[CmdletBinding()]
param(
    [string]$RepositoryRoot = "F:\codex",
    [string]$PolicyPath = "",
    [switch]$Apply
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Read-Utf8Json {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Missing JSON file: $Path"
    }
    $raw = [System.IO.File]::ReadAllText($Path, (New-Object System.Text.UTF8Encoding($false)))
    return ($raw | ConvertFrom-Json)
}

function Get-UtcNowEpochMs {
    return [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
}

$repo = (Resolve-Path -LiteralPath $RepositoryRoot).Path

if ([string]::IsNullOrWhiteSpace($PolicyPath)) {
    $PolicyPath = Join-Path $repo "config\loopx-heartbeat-cadence-policy.json"
}

$policy = Read-Utf8Json -Path $PolicyPath
$windowMinutes = [double]$policy.material_transition_window_minutes
$nowUtc = [DateTime]::UtcNow
$nowEpochMs = Get-UtcNowEpochMs

$materialTransitionUtc = $null
foreach ($rel in $policy.state_sources) {
    $path = Join-Path $repo $rel
    if (Test-Path -LiteralPath $path) {
        $last = (Get-Item -LiteralPath $path).LastWriteTimeUtc
        if ($null -eq $materialTransitionUtc -or $last -gt $materialTransitionUtc) {
            $materialTransitionUtc = $last
        }
    }
}

$activeRecently = $false
if ($null -ne $materialTransitionUtc) {
    $activeRecently = (($nowUtc - $materialTransitionUtc).TotalMinutes -le $windowMinutes)
}

$progressPath = Join-Path $repo ".codex\project\agent-collaboration-workspace\phase-progress-state.json"
$blockers = @()
if (Test-Path -LiteralPath $progressPath) {
    $progress = Read-Utf8Json -Path $progressPath
    if ($null -ne $progress.blockers) {
        $blockers = @($progress.blockers)
    }
}

$blockerTypes = @($blockers | ForEach-Object { $_.type } | Where-Object { $_ } | Sort-Object -Unique)

$level = "stable_idle"
$reason = "no_material_transition_within_window_and_no_typed_blocker"
if ($blockerTypes -contains "transport" -or $blockerTypes -contains "restart_required") {
    $level = "transport_recovery"
    $reason = "transport_failure_restart_required"
}
elseif ($blockerTypes -contains "quota" -or $blockerTypes -contains "official_quota") {
    $level = "quota_pressure"
    $reason = "official_quota_near_exhaustion_or_unavailable"
}
elseif ($blockerTypes.Count -gt 0) {
    $level = "blocked"
    $reason = "typed_blocker_persisted"
}
elseif ($activeRecently) {
    $level = "active"
    $reason = "verified_material_transition_within_window"
}

$targets = @()
foreach ($automationId in $policy.automations.PSObject.Properties.Name) {
    $role = $policy.automations.$automationId.role
    $levelRule = $policy.cadence_levels.$level
    $rrule = $null
    if ($null -ne $levelRule) {
        if ($role -eq "primary_worker") {
            $rrule = $levelRule.primary
        }
        elseif ($role -eq "stall_detector") {
            $rrule = $levelRule.fallback
        }
    }

    $tomlPath = Join-Path $policy.automation_store "$automationId\automation.toml"
    $targets += [pscustomobject]@{
        automation_id = $automationId
        role = $role
        toml_path = $tomlPath
        current_rrule = $null
        target_rrule = $rrule
        exists = $false
        changed = $false
    }
}

foreach ($target in $targets) {
    if (Test-Path -LiteralPath $target.toml_path) {
        $target.exists = $true
        $raw = [System.IO.File]::ReadAllText($target.toml_path, (New-Object System.Text.UTF8Encoding($false)))
        $match = [regex]::Match($raw, '(?m)^\s*rrule\s*=\s*"(?<value>[^"]*)"\s*$')
        if ($match.Success) {
            $target.current_rrule = $match.Groups["value"].Value
        }
    }
}

$applied = @()
foreach ($target in $targets) {
    if (-not $target.exists) {
        continue
    }
    if ($null -eq $target.target_rrule) {
        continue
    }
    if ($target.current_rrule -eq $target.target_rrule) {
        continue
    }

    $raw = [System.IO.File]::ReadAllText($target.toml_path, (New-Object System.Text.UTF8Encoding($false)))
    $newRaw = [regex]::Replace($raw, '(?m)^\s*rrule\s*=\s*"[^"]*"\s*$', ('rrule = "{0}"' -f $target.target_rrule))

    if ($newRaw -ne $raw) {
        if ($Apply) {
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($target.toml_path, $newRaw, $utf8NoBom)
        }
        $target.changed = $true
        $applied += [pscustomobject]@{
            automation_id = $target.automation_id
            from = $target.current_rrule
            to = $target.target_rrule
            applied = [bool]$Apply
        }
    }
}

[pscustomobject]@{
    schema_version = "loopx_heartbeat_cadence_report_v1"
    generated_at_utc = $nowUtc.ToString("o")
    generated_at_epoch_ms = $nowEpochMs
    level = $level
    reason = $reason
    blocker_types = $blockerTypes
    material_transition_utc = if ($null -ne $materialTransitionUtc) { $materialTransitionUtc.ToString("o") } else { $null }
    apply_requested = [bool]$Apply
    automations = @($targets)
    changes = @($applied)
} | ConvertTo-Json -Depth 8
