[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Split-Path -Parent $PSScriptRoot),
    [string]$Source
)
if ([string]::IsNullOrWhiteSpace($Source)) {
    $Source = Join-Path $RepositoryRoot 'agent\40-runtime\Invoke-GlobalExperienceAgentRuntime.ps1'
}
# Extract only the pure decision functions. Do not start the runtime or read its active state.
$ErrorActionPreference='Stop'
$root='C:\synthetic'
$autonomousCapabilityPolicyPath='C:\synthetic\policy.json'
$t=$null;$err=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($Source,[ref]$t,[ref]$err)
if($err.Count){throw 'Failed to parse source'}
$names=@('ConvertTo-AgentIntentText','ConvertTo-AgentPath','Get-AgentCapabilityDecision')
$defs=@($ast.FindAll({param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -in $names},$false))
if($defs.Count -ne 3){throw 'Expected exact functions not found'}
foreach($def in $defs){. ([scriptblock]::Create($def.Extent.Text))}
$autonomousCapabilityPolicy=[pscustomobject]@{contract=@{default_mode='synthetic'};capabilities=@(
 [pscustomobject]@{id='fixture-auto';decision_class='auto-select';trigger_phrases=@('synthetic opt in');negative_phrases=@('skip it');suppress_on_negative=$true;threshold=0.5},
 [pscustomobject]@{id='fixture-never';decision_class='never-auto';trigger_phrases=@('synthetic opt in');threshold=0.5},
 [pscustomobject]@{id='fixture-owner';decision_class='owner-gated';trigger_phrases=@('synthetic opt in');threshold=0.5}
)}
$a=Get-AgentCapabilityDecision -RequestedText 'synthetic opt in' -RequestedOperation Auto -RequestedOwner ''
$b=Get-AgentCapabilityDecision -RequestedText 'synthetic opt in; skip it' -RequestedOperation Auto -RequestedOwner ''
$c=Get-AgentCapabilityDecision -RequestedText 'fix one typo' -RequestedOperation Auto -RequestedOwner ''
$checks = [ordered]@{neverExcluded=('fixture-never' -notin $a.selected_ids);autoKept=('fixture-auto' -in $a.selected_ids);ownerGatePreserved=(@($a.selected|Where-Object {$_.id -eq 'fixture-owner' -and $_.next_authority_boundary -eq 'named owner gate'}).Count -eq 1);negativeSuppresses=('fixture-auto' -notin $b.selected_ids);ordinaryTaskEmpty=($c.selected_count -eq 0);noElevationStatement=($a.authority_rule -match 'never grant authority')}
$failed = @($checks.GetEnumerator() | Where-Object { -not $_.Value } | ForEach-Object Key)
if ($failed.Count) { throw ('Capability selector regression: ' + ($failed -join ', ')) }
[ordered]@{status='passed';cases=$checks.Count;checks=$checks} | ConvertTo-Json -Compress