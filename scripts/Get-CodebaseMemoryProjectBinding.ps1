[CmdletBinding(DefaultParameterSetName='Selected')]
param(
    [Parameter(Mandatory)][object]$Policy,
    [Parameter(Mandatory,ParameterSetName='Inventory')][switch]$Inventory,
    [Parameter(Mandatory,ParameterSetName='Selected')][string]$Name,
    [Parameter(ParameterSetName='Selected')][ValidateSet('Inspect','Refresh','Runtime')][string]$Purpose = 'Inspect',
    [Parameter(ParameterSetName='Selected')][string]$IndexRoot
)

$ErrorActionPreference = 'Stop'
# Validate the complete registry before a direct launch as well as during an inventory check.
# Optional worktrees may be absent. Validate path syntax without traversing external roots.
$registry = $Policy.project_registry
$selection = $Policy.project_selection
$validation = $Policy.managed_project_validation
$indexing = $Policy.automatic_indexing
$canonical = $Policy.canonical_project
if ($registry.unregistered_project_policy -cne 'reject' -or
    $selection.same_root_aliases_allowed -isnot [bool] -or $selection.same_root_aliases_allowed -or
    $selection.cross_project_wildcard_allowed -isnot [bool] -or $selection.cross_project_wildcard_allowed -or
    $validation.reject_unregistered_projects -isnot [bool] -or -not $validation.reject_unregistered_projects -or
    $validation.verify_registered_root_binding -isnot [bool] -or -not $validation.verify_registered_root_binding) {
    throw 'Invalid Codebase Memory registration policy.'
}
if ($canonical.name -cne 'F-codex' -or $canonical.root_normalized -ine 'F:/codex' -or
    $selection.default -cne $canonical.name -or $indexing.auto_index_setting -isnot [bool] -or $indexing.auto_index_setting -or
    @($indexing.automatic_projects).Count -ne 1 -or $indexing.automatic_projects[0].name -cne $canonical.name -or
    $indexing.automatic_projects[0].repo_path -ine $canonical.repo_path) {
    throw 'Invalid automatic indexing scope.'
}
$byName = @{}
$roots = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($item in (@($registry.projects) + @($registry.external_projects))) {
    if ($item.name -isnot [string] -or $item.name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or
        $item.root_normalized -isnot [string] -or $item.repo_path -isnot [string]) {
        throw 'Invalid registered Codebase Memory project binding.'
    }
    $path = $item.root_normalized.TrimEnd('/')
    if ($path -notmatch '^[a-z]:/[^/]' -or $path -match '[\\*?"<>|\x00-\x1f]|//|[. ](/|$)' -or
        $path.Substring(2).Contains(':') -or $path -ine $item.repo_path.Replace('\','/').TrimEnd('/')) {
        throw "Invalid registered Codebase Memory project binding: $($item.name)"
    }
    if ($byName.ContainsKey($item.name)) { throw "Duplicate registered Codebase Memory project: $($item.name)" }
    if (-not $roots.Add($path)) { throw "Duplicate registered Codebase Memory root: $path" }
    if ($item.automatic_refresh -isnot [bool] -or $item.automatic_refresh -ne ($item.name -ceq $canonical.name) -or
        $item.activation -cnotin @('always','task-routed-on-demand','reference-only') -or
        ($item.lifecycle -eq 'archived-reference' -and $item.activation -cne 'reference-only')) {
        throw "Invalid project activation: $($item.name)"
    }
    $byName[$item.name] = $item
}
# Compatibility mirrors must agree exactly. They cannot grant access.
if ($byName[$canonical.name].root_normalized -ine $canonical.root_normalized -or
    $byName[$canonical.name].repo_path -ine $canonical.repo_path -or
    $byName[[string]$registry.current_agent_project].name -cne $registry.current_agent_project -or
    $byName[[string]$registry.current_agent_project].role -cne 'current-experience-agent-architecture-and-scripts' -or
    $byName[[string]$registry.current_agent_project].root_normalized -ine "$($canonical.root_normalized)/agent" -or
    (@($byName.Keys | Sort-Object) -join '|') -cne (@($validation.allowed_project_names | Sort-Object) -join '|') -or
    @($registry.required_project_names) -cnotcontains $canonical.name -or
    (@($registry.required_project_names | Sort-Object) -join '|') -cne (@($validation.required_project_names | Sort-Object) -join '|')) {
    throw 'Project registry and validation names disagree.'
}
foreach ($required in $registry.required_project_names) {
    if ($required -isnot [string] -or $byName[$required].name -cne $required) { throw 'Unregistered required project.' }
}
if ($PSCmdlet.ParameterSetName -eq 'Inventory') { return $byName }
$entry = $byName[$Name]
if (-not $entry -or $Name -cne $entry.name) {
    throw "Unregistered project selection or ambiguous binding: $Name"
}
$expected = $entry.root_normalized.TrimEnd('/')
if ($Purpose -ne 'Inspect' -and ($entry.lifecycle -eq 'archived-reference' -or $entry.activation -eq 'reference-only')) {
    throw 'Reference projects permit inspection only.'
}
if ($Purpose -eq 'Runtime' -and $Name -cne $Policy.project_registry.current_agent_project) {
    throw 'Runtime checks require the current Agent project.'
}
if ($PSBoundParameters.ContainsKey('IndexRoot') -and $IndexRoot.Replace('\','/').TrimEnd('/') -ine $expected) {
    throw "Codebase Memory root mismatch for $Name."
}
return $entry
