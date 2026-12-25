[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidateRange(0, 65535)]
    [int]$CdpPort = 0
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$nativeCdpProbe = Join-Path $root 'scripts\Get-CodexNativeCdpObservation.ps1'
$result = & (Join-Path $root 'scripts\Start-CodexNativeCollaborationOverlay.ps1') -RepositoryRoot $root -ValidateOnly | ConvertFrom-Json
$normalLaunchPlan = & (Join-Path $root 'scripts\Start-CodexNativeCollaborationOverlay.ps1') -RepositoryRoot $root -PlanOnly -RemoteDebuggingPort 9334 | ConvertFrom-Json
$isolatedLaunchPlan = & (Join-Path $root 'scripts\Start-CodexNativeCollaborationOverlay.ps1') -RepositoryRoot $root -PlanOnly -IsolatedTest -RemoteDebuggingPort 9334 | ConvertFrom-Json
if (@($normalLaunchPlan.arguments) -notcontains '--remote-debugging-port=9334' -or @($normalLaunchPlan.arguments | Where-Object { $_ -like '--user-data-dir=*' }).Count -ne 0) { throw 'Normal single-instance Native launch plan does not expose the requested CDP port cleanly.' }
if (@($isolatedLaunchPlan.arguments) -notcontains '--remote-debugging-port=9334' -or @($isolatedLaunchPlan.arguments | Where-Object { $_ -like '--user-data-dir=*' }).Count -ne 1) { throw 'Isolated Native launch plan does not preserve its test profile and CDP port.' }
$manifest = Get-Content -LiteralPath (Join-Path $result.release 'overlay-manifest.json') -Raw | ConvertFrom-Json
if ([string]$manifest.nativeRoute -ne '/agent-collaboration') { throw 'Native route validation failed.' }
if ([string]$manifest.nativeSidebarId -ne 'builtin:agent-collaboration') { throw 'Native sidebar validation failed.' }
if ([string]$manifest.bridge.kind -ne 'electron-ipc' -or [string]$manifest.bridge.projectionChannel -ne 'xnc:workspace' -or [string]$manifest.bridge.actionChannel -ne 'xnc:workspace-action' -or $manifest.bridge.projectionReadOnly -ne $true) { throw 'Native IPC projection/action bridge validation failed.' }
if (@($manifest.bridge.actionAllowlist) -notcontains 'Continue' -or @($manifest.bridge.actionAllowlist) -notcontains 'Resume' -or @($manifest.bridge.actionAllowlist) -notcontains 'RouteOwner' -or @($manifest.bridge.actionAllowlist) -notcontains 'MoveWorkItem' -or @($manifest.bridge.actionAllowlist) -notcontains 'UpdateWorkItemSettings') { throw 'Native IPC action allowlist validation failed.' }
$contract = Get-Content -LiteralPath (Join-Path $root 'config\agent-optimization-assessment-contract.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ([int]$manifest.optimization_assessment_contract_version -ne [int]$contract.schema_version -or [string]$manifest.optimization_assessment_contract -ne 'config/agent-optimization-assessment-contract.json') { throw 'Optimization assessment contract alignment failed.' }
[pscustomobject]$nativeSource = [ordered]@{ path = (Join-Path $root 'agent\10-interfaces\codex-native-collaboration-shell\native-page-source.js') }
$sourceText = Get-Content -LiteralPath $nativeSource.path -Raw
if ($sourceText -notmatch 'data-testid.*optimization-view' -or $sourceText -notmatch 'optimizationDefaults' -or $sourceText -notmatch 'id:`short`' -or $sourceText -notmatch 'id:`medium`' -or $sourceText -notmatch 'id:`long`' -or $sourceText -notmatch '"data-stage":stage.id' -or $sourceText -notmatch 'optimization_assessment') { throw 'Native optimization view anchors are incomplete.' }
if ($sourceText -match 'runAction\(`(?:SaveWorkItem|RepairError|Continue|Resume)`[^\n]*optimization') { throw 'Optimization view must remain read-only.' }

$syntheticExpected = 'F:\codex\.runtime\software\codex-native-collaboration-shell\releases\active\app\ChatGPT.exe'
$syntheticTarget = [pscustomobject]@{ type = 'page'; url = 'app://-/index.html'; webSocketDebuggerUrl = 'ws://127.0.0.1/devtools/page/native' }
$acceptedFixture = & $nativeCdpProbe -ProbeMode PolicyFixture -ExpectedExecutablePath $syntheticExpected -ListenerExecutablePath $syntheticExpected -Targets @($syntheticTarget) | ConvertFrom-Json
$noListenerFixture = & $nativeCdpProbe -ProbeMode PolicyFixture -ExpectedExecutablePath $syntheticExpected -ListenerExecutablePath '' -Targets @() | ConvertFrom-Json
$chromeFixture = & $nativeCdpProbe -ProbeMode PolicyFixture -ExpectedExecutablePath $syntheticExpected -ListenerExecutablePath 'C:\Program Files\Google\Chrome\Application\chrome.exe' -Targets @($syntheticTarget) | ConvertFrom-Json
$wrongTargetFixture = & $nativeCdpProbe -ProbeMode PolicyFixture -ExpectedExecutablePath $syntheticExpected -ListenerExecutablePath $syntheticExpected -Targets @([pscustomobject]@{ type = 'page'; url = 'https://example.invalid/'; webSocketDebuggerUrl = 'ws://127.0.0.1/devtools/page/wrong' }) | ConvertFrom-Json
if (-not $acceptedFixture.native_cdp.available -or $noListenerFixture.native_cdp.available -or $chromeFixture.native_cdp.available -or $wrongTargetFixture.native_cdp.available) { throw 'Native CDP observation policy regression failed.' }
if ($acceptedFixture.projectable -or @($acceptedFixture.available_capabilities).Count -ne 0 -or $acceptedFixture.evidence_kind -ne 'synthetic_policy_fixture') { throw 'Synthetic Native policy evidence became projectable.' }

$nativeProbe = & $nativeCdpProbe -RepositoryRoot $root -CdpPort $CdpPort | ConvertFrom-Json
$cdpObservation = $nativeProbe.native_cdp
if ($nativeProbe.provider_routing_independent -ne $true) { throw 'Native CDP probe changed the independent Provider routing boundary.' }
if (@($nativeProbe.available_capabilities).Count -gt 0 -and ($nativeProbe.evidence_kind -ne 'verified_live_probe' -or $nativeProbe.projectable -ne $true -or -not $cdpObservation.available)) { throw 'Native CDP capability was projected without verified live probe evidence.' }

[pscustomobject][ordered]@{
    status = 'passed'
    release = [string]$result.release
    package_version = [string]$result.package_version
    official_asar_sha256 = [string]$result.official_asar_sha256
    overlay_asar_sha256 = [string]$result.overlay_asar_sha256
    native_route = [string]$result.native_route
    native_sidebar_id = [string]$result.native_sidebar_id
    bridge_kind = [string]$manifest.bridge.kind
    projection_channel = [string]$manifest.bridge.projectionChannel
    action_channel = [string]$manifest.bridge.actionChannel
    projection_read_only = [bool]$manifest.bridge.projectionReadOnly
    cdp_port = $(if ($CdpPort -gt 0) { [int]$CdpPort } else { $null })
    native_cdp = $cdpObservation
    native_evidence_kind = [string]$nativeProbe.evidence_kind
    native_evidence_projectable = [bool]$nativeProbe.projectable
    provider_routing_independent = [bool]$nativeProbe.provider_routing_independent
    available_capabilities = @($nativeProbe.available_capabilities)
    cdp_policy_regression_tests = 'passed'
    launch_plan_regression_tests = 'passed'
    official_package_modified = $false
} | ConvertTo-Json -Depth 6
