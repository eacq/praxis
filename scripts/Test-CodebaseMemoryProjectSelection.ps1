[CmdletBinding()]
param([string]$RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path)
$ErrorActionPreference = 'Stop'
$script = Join-Path $RepositoryRoot 'scripts/Test-CodebaseMemoryProjectScope.ps1'
$before = & $script -RepositoryRoot $RepositoryRoot -ArtifactState
$after = & $script -RepositoryRoot $RepositoryRoot -ArtifactState -ExpectedState $before
if ($after -cne $before -or ($before | ConvertFrom-Json).root -ne (Resolve-Path -LiteralPath $RepositoryRoot).Path) {
    throw 'Graph artifact receipt is unstable or bound to the wrong root.'
}
try {
    & $script -RepositoryRoot $RepositoryRoot -ArtifactState -ExpectedState '{"files":{"changed":"yes"}}'
    throw 'Stale graph receipt was accepted.'
} catch { if ($_.Exception.Message -notlike 'Graph artifacts changed.*') { throw } }
$policy = Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot 'config/agent-codebase-memory-policy.json') -Encoding UTF8 | ConvertFrom-Json
$all = @($policy.project_registry.projects) + @($policy.project_registry.external_projects)
$inventory = @($all | ForEach-Object { @{name=$_.name;root_path=$_.root_normalized;git=@{root_exists=$true}} })
function Test-Selection($Name, $Purpose, [array]$Items, [string]$Failure = '') {
    $json = @{projects=$Items} | ConvertTo-Json -Depth 5 -Compress
    try { & $script -RepositoryRoot $RepositoryRoot -ProjectListJson $json -SelectedProject $Name -Purpose $Purpose 6>$null }
    catch {
        if ($Failure -and $_.Exception.Message -match $Failure) { return }
        throw
    }
    if ($Failure) { throw "Expected refusal for $Name $Purpose ($Failure)" }
}
$archive = $policy.optimized_agent_runtime_project.reference_project
$lab = ($all | Where-Object role -eq 'memory-reconstruction-experiment').name
$active = $policy.project_registry.current_agent_project
$main = @($inventory | Where-Object name -eq $policy.canonical_project.name)
foreach ($entry in $all) { Test-Selection $entry.name Inspect $inventory }
Test-Selection $active Runtime $inventory
Test-Selection $archive Runtime $inventory 'inspection only'
Test-Selection $archive Refresh $inventory 'inspection only'
Test-Selection $lab Runtime $inventory 'current Agent project'
Test-Selection $lab Refresh $main
Test-Selection $active Inspect $main 'absent'
Test-Selection $policy.optimized_agent_runtime_project.project Inspect $inventory 'Unregistered project selection'
Test-Selection $main[0].name Inspect ($main+$main) 'Duplicate active'
Test-Selection $main[0].name Inspect ($main+@(@{name='unknown';root_path=$main[0].root_path;git=@{root_exists=$true}})) 'unregistered projects'
Test-Selection $main[0].name Inspect @(@{name=$main[0].name;root_path='X:/elsewhere';git=@{root_exists=$true}}) 'root mismatch'
Test-Selection $main[0].name Inspect @(@{name=$main[0].name;root_path=$main[0].root_path;git=@{root_exists='false'}}) 'does not exist'
Test-Selection $main[0].name Inspect @() 'Required Codebase Memory project is missing'
$bindingReader = Join-Path $RepositoryRoot 'scripts/Get-CodebaseMemoryProjectBinding.ps1'
foreach ($entry in $all) {
    $actual = & $bindingReader -Policy $policy -Name $entry.name -Purpose Inspect -IndexRoot $entry.repo_path
    if ($actual.name -cne $entry.name) { throw 'Graph binding did not preserve the registered name.' }
}
Test-Selection $main[0].name Inspect @(@{name=$main[0].name.ToUpperInvariant();root_path=$main[0].root_path;git=@{root_exists=$true}}) 'Noncanonical'
Test-Selection $main[0].name Inspect ($main+@(@{name='retired';root_path=$main[0].root_path;git=@{root_exists=$true}})) 'same root as F-codex'
foreach ($reference in @($all | Where-Object activation -eq 'reference-only')) {
    Test-Selection $reference.name Refresh $inventory 'inspection only'
    Test-Selection $reference.name Runtime $inventory 'inspection only'
}
Test-Selection 'consumer-sample-current' Refresh $inventory
Test-Selection 'consumer-sample-current' Runtime $inventory 'current Agent project'

function Test-InvalidRegistration([scriptblock]$Mutate, [string]$Failure) {
    $copy = $policy | ConvertTo-Json -Depth 40 | ConvertFrom-Json
    $item = $copy.project_registry.external_projects[0]
    & $Mutate $copy $item
    foreach ($selection in @(@{Inventory=$true}, @{Name=$policy.canonical_project.name;Purpose='Refresh'})) {
        try { $null = & $bindingReader -Policy $copy @selection }
        catch {
            if ($_.Exception.Message -match $Failure) { continue }
            throw
        }
        throw "Expected invalid registry refusal ($Failure)"
    }
}
Test-InvalidRegistration { param($p,$row) $row.root_normalized='f:/CODEX/'; $row.repo_path='F:\codex' } 'Duplicate registered Codebase Memory root'
Test-InvalidRegistration { param($p,$row) $row.root_normalized='F:/a/../codex'; $row.repo_path=$row.root_normalized } 'Invalid registered'
Test-InvalidRegistration { param($p,$row) $row.repo_path='F:\different' } 'Invalid registered'
Test-InvalidRegistration { param($p,$row) $row.name='F-CODEX' } 'Duplicate registered'
Test-InvalidRegistration { param($p,$row) $row.automatic_refresh='false' } 'Invalid project activation'
Test-InvalidRegistration { param($p,$row) $row.automatic_refresh=$true } 'Invalid project activation'
Test-InvalidRegistration { param($p,$row) $row.activation='unknown' } 'Invalid project activation'
Test-InvalidRegistration { param($p,$row) $row.root_normalized = $null } 'Invalid registered'
Test-InvalidRegistration { param($p,$row) $row.name = 'bad/name' } 'Invalid registered'
Test-InvalidRegistration { param($p) $p.project_registry.projects[2].activation='always' } 'Invalid project activation'
Test-InvalidRegistration { param($p) $p.project_selection.same_root_aliases_allowed=$true } 'registration policy'
Test-InvalidRegistration { param($p) $p.project_registry.unregistered_project_policy='allow' } 'registration policy'
Test-InvalidRegistration { param($p) $p.automatic_indexing.auto_index_setting='false' } 'automatic indexing scope'
Test-InvalidRegistration { param($p) $p.managed_project_validation.allowed_project_names+=@('unknown') } 'validation names disagree'
Test-InvalidRegistration { param($p) $p.project_registry.current_agent_project='F-codex' } 'validation names disagree'

# All three must fail inside the launcher, before any UI or indexing operation.
$starter = Join-Path $RepositoryRoot 'scripts/Start-CodebaseMemoryGraphUi.ps1'
foreach ($case in @(
    @{name='unknown';error='Unregistered project selection'},
    @{name=$archive;error='inspection only'},
    @{name=$active;error='root mismatch'}
)) {
    $refused=$false
    try { & $starter -RepositoryRoot $RepositoryRoot -ProjectName $case.name -IndexRoot (Join-Path $RepositoryRoot 'config') | Out-Null }
    catch { if ($_.Exception.Message -match $case.error) { $refused=$true } else { throw } }
    if (-not $refused) { throw 'Unsafe graph launch request was accepted.' }
}
'Registered graph selection and refusal checks passed without starting any project.'
