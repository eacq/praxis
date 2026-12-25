<#
.SYNOPSIS
Derives child-completion re-evaluation signals for parent work items (CP-801).
.DESCRIPTION
Pure function: given a list of work items it returns one signal per parent that has at
least one completed child and is not completed itself. The collaboration projection
attaches the signal to the parent item and raises a parent-reevaluation attention entry.
#>
[CmdletBinding()]
param(
    [object[]]$WorkItems = @()
)

$ErrorActionPreference = 'Stop'
$completedStatuses = @('completed', 'done', 'merged', 'verified')

function Get-Field([object]$Item, [string]$Name) {
    if ($null -eq $Item) { return $null }
    $property = $Item.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

$items = @($WorkItems | Where-Object { $null -ne $_ })
$signals = New-Object System.Collections.Generic.List[object]
foreach ($parent in $items) {
    $parentId = [string](Get-Field $parent 'id')
    if ([string]::IsNullOrWhiteSpace($parentId)) { continue }
    $children = @($items | Where-Object { [string](Get-Field $_ 'parent_id') -eq $parentId })
    if ($children.Count -eq 0) { continue }
    $completedChildren = @($children | Where-Object {
        $workflow = [string](Get-Field $_ 'workflow_status')
        $legacy = [string](Get-Field $_ 'status')
        ($completedStatuses -contains $workflow) -or ($completedStatuses -contains $legacy)
    })
    if ($completedChildren.Count -eq 0) { continue }
    $parentStatus = [string](Get-Field $parent 'workflow_status')
    if ([string]::IsNullOrWhiteSpace($parentStatus)) { $parentStatus = [string](Get-Field $parent 'status') }
    if ($completedStatuses -contains $parentStatus) { continue }
    $childIds = @($completedChildren | ForEach-Object { [string](Get-Field $_ 'id') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $since = (@($completedChildren | ForEach-Object { [string](Get-Field $_ 'updated_at') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object) | Select-Object -Last 1)
    [void]$signals.Add([pscustomobject][ordered]@{
        parent_id = $parentId
        required = $true
        trigger = 'child-completed'
        child_ids = $childIds
        policy_ref = 'config/agent-iteration-contract.json#reevaluation'
        since = if ([string]::IsNullOrWhiteSpace($since)) { $null } else { $since }
    })
}
@($signals.ToArray())
