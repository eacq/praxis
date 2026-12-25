[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$overlayPath = Join-Path $root 'config\codex-native-collaboration-overlay.json'
$actionPath = Join-Path $root 'scripts\Invoke-AgentCollaborationWorkspaceAction.ps1'
$policyPath = Join-Path $root 'config\agent-collaboration-workspace-policy.json'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

foreach ($required in @($overlayPath, $actionPath, $policyPath)) {
    Assert-True (Test-Path -LiteralPath $required -PathType Leaf) "Required file is missing: $required"
}

$overlay = [IO.File]::ReadAllText($overlayPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
$policy = [IO.File]::ReadAllText($policyPath, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
$actionText = [IO.File]::ReadAllText($actionPath, [Text.UTF8Encoding]::new($false))

$match = [regex]::Match($actionText, "\[ValidateSet\(([^\)]*)\)\]")
Assert-True $match.Success 'The action bridge must declare a ValidateSet for its action parameter.'
$actionSet = @([regex]::Matches([string]$match.Groups[1].Value, "'([A-Za-z]+)'") | ForEach-Object { [string]$_.Groups[1].Value })
Assert-True ($actionSet.Count -ge 15) "The action bridge must expose at least 15 typed actions; found $($actionSet.Count)."

$allowlist = @($overlay.action_allowlist | ForEach-Object { [string]$_ })
Assert-True ($allowlist.Count -gt 0) 'The native overlay must declare a non-empty action allowlist.'

$missing = @($actionSet | Where-Object { $_ -notin $allowlist })
$extra = @($allowlist | Where-Object { $_ -notin $actionSet })
Assert-True ($missing.Count -eq 0) "The overlay allowlist is missing typed actions: $($missing -join ', ')"
Assert-True ($extra.Count -eq 0) "The overlay allowlist advertises actions the bridge does not expose: $($extra -join ', ')"
Assert-True (@($allowlist | Sort-Object -Unique).Count -eq $allowlist.Count) 'The overlay allowlist must not contain duplicates.'

$annotationMap = $policy.action_annotations.actions
Assert-True ($null -ne $annotationMap) 'The workspace policy must annotate the typed action surface.'
$annotationKeys = @($annotationMap.PSObject.Properties | ForEach-Object { [string]$_.Name })
$unannotated = @($actionSet | Where-Object { $_ -notin $annotationKeys })
Assert-True ($unannotated.Count -eq 0) "Actions without annotations: $($unannotated -join ', ')"

$destructive = @($policy.action_annotations.destructive_actions | ForEach-Object { [string]$_ })
Assert-True ($destructive.Count -ge 3) 'Destructive actions must stay explicitly listed.'
Assert-True (@($destructive | Where-Object { $_ -notin $actionSet }).Count -eq 0) 'Destructive annotations must reference typed actions only.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$policy.action_annotations.confirmation_rule)) 'Destructive actions need a confirmation rule.'
Assert-True ([bool]$overlay.projection_read_only) 'The overlay projection must stay read-only.'
Assert-True ([string]$overlay.unknown_version_behavior -eq 'refuse') 'Unknown native versions must be refused.'
Assert-True (-not [bool]$overlay.official_package_mutation_allowed) 'The official Codex package must never be mutated.'

[ordered]@{
    status = 'passed'
    typed_actions = $actionSet.Count
    allowlist = $allowlist.Count
    annotated_actions = $annotationKeys.Count
    destructive_actions = $destructive.Count
    overlay_revision = [string]$overlay.overlay_revision
} | ConvertTo-Json -Compress
