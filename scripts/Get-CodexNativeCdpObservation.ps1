[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',

    [ValidateRange(0, 65535)]
    [int]$CdpPort = 0,

    [ValidateSet('Live', 'PolicyFixture')]
    [string]$ProbeMode = 'Live',

    [string]$ExpectedExecutablePath = '',
    [string]$ListenerExecutablePath = '',
    [object[]]$Targets = @()
)

$ErrorActionPreference = 'Stop'

function Test-NativeCdpObservation {
    [CmdletBinding(PositionalBinding = $false)]
    param(
        [Parameter(Mandatory = $true)][string]$ExpectedExecutablePath,
        [string]$ListenerExecutablePath,
        [object[]]$Targets = @()
    )

    if ([string]::IsNullOrWhiteSpace($ListenerExecutablePath)) {
        return [pscustomobject][ordered]@{ available = $false; reason = 'no_listener'; target_url = $null }
    }
    $expected = [System.IO.Path]::GetFullPath($ExpectedExecutablePath)
    $actual = [System.IO.Path]::GetFullPath($ListenerExecutablePath)
    if (-not $actual.Equals($expected, [System.StringComparison]::OrdinalIgnoreCase)) {
        return [pscustomobject][ordered]@{ available = $false; reason = 'unexpected_listener_executable'; target_url = $null }
    }
    $target = @($Targets | Where-Object { [string]$_.type -eq 'page' -and [string]$_.url -eq 'app://-/index.html' } | Select-Object -First 1)
    if ($target.Count -ne 1 -or [string]::IsNullOrWhiteSpace([string]$target[0].webSocketDebuggerUrl)) {
        return [pscustomobject][ordered]@{ available = $false; reason = 'native_target_missing'; target_url = $null }
    }
    return [pscustomobject][ordered]@{ available = $true; reason = 'verified'; target_url = [string]$target[0].url }
}

if ($ProbeMode -eq 'PolicyFixture') {
    if ([string]::IsNullOrWhiteSpace($ExpectedExecutablePath)) {
        throw 'PolicyFixture requires ExpectedExecutablePath.'
    }
    $fixtureObservation = Test-NativeCdpObservation -ExpectedExecutablePath $ExpectedExecutablePath -ListenerExecutablePath $ListenerExecutablePath -Targets $Targets
    [pscustomobject][ordered]@{
        schema_version = 1
        model = 'native-cdp-evidence-snapshot'
        status = 'fixture-only'
        probe_mode = 'policy_fixture'
        evidence_kind = 'synthetic_policy_fixture'
        projectable = $false
        cdp_port = $null
        native_cdp = $fixtureObservation
        available_capabilities = @()
        provider_routing_independent = $true
    } | ConvertTo-Json -Depth 6
    return
}

$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$observation = [pscustomobject][ordered]@{ available = $false; reason = 'not_requested'; target_url = $null }
if ($CdpPort -gt 0) {
    $overlayConfigPath = Join-Path $root 'config\codex-native-collaboration-overlay.json'
    $overlayConfig = Get-Content -LiteralPath $overlayConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedNativeExe = [System.IO.Path]::GetFullPath((Join-Path ([string]$overlayConfig.release_root) 'active\app\ChatGPT.exe'))
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort $CdpPort -ErrorAction SilentlyContinue)
    if ($listeners.Count -eq 1) {
        $listenerProcess = Get-CimInstance Win32_Process -Filter "ProcessId = $([int]$listeners[0].OwningProcess)" -ErrorAction SilentlyContinue
        $listenerPath = [string]$listenerProcess.ExecutablePath
        $pathObservation = Test-NativeCdpObservation -ExpectedExecutablePath $expectedNativeExe -ListenerExecutablePath $listenerPath -Targets @()
        if ($pathObservation.reason -eq 'native_target_missing') {
            try {
                $targets = @(Invoke-RestMethod -Uri "http://127.0.0.1:$CdpPort/json/list" -Method Get -TimeoutSec 2)
                $observation = Test-NativeCdpObservation -ExpectedExecutablePath $expectedNativeExe -ListenerExecutablePath $listenerPath -Targets $targets
            } catch {
                $observation = [pscustomobject][ordered]@{ available = $false; reason = 'target_probe_failed'; target_url = $null }
            }
        } else {
            $observation = $pathObservation
        }
    } elseif ($listeners.Count -gt 1) {
        $observation = [pscustomobject][ordered]@{ available = $false; reason = 'ambiguous_listener'; target_url = $null }
    } else {
        $observation = Test-NativeCdpObservation -ExpectedExecutablePath $expectedNativeExe -ListenerExecutablePath '' -Targets @()
    }
}

$verifiedLive = $CdpPort -gt 0 -and [bool]$observation.available -and [string]$observation.reason -eq 'verified'
[pscustomobject][ordered]@{
    schema_version = 1
    model = 'native-cdp-evidence-snapshot'
    status = if ($verifiedLive) { 'ready' } else { 'unavailable' }
    owner = 'codex-runtime-environments'
    probe_mode = 'live'
    evidence_kind = if ($verifiedLive) { 'verified_live_probe' } elseif ($CdpPort -gt 0) { 'live_probe_unavailable' } else { 'not_requested' }
    projectable = [bool]$verifiedLive
    cdp_port = $(if ($CdpPort -gt 0) { [int]$CdpPort } else { $null })
    native_cdp = $observation
    available_capabilities = @($(if ($verifiedLive) { 'native_cdp_channel' }))
    provider_routing_independent = $true
    state_contract = 'read-only Native capability projection from a verified live probe of the configured Overlay executable and app://-/index.html target.'
    failure_boundary = 'missing, ambiguous, synthetic, wrong-executable, wrong-target, or failed probe evidence projects no native_cdp_channel and does not block non-Native or Provider work.'
    proving_validator = 'scripts/Test-CodexNativeCollaborationOverlay.ps1; scripts/Test-AgentCollaborationWorkspace.ps1'
    authority_boundary = 'Native CDP availability is evidence only; it never grants Provider, credential, execution, publication, or owner authority.'
} | ConvertTo-Json -Depth 6
