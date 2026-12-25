[CmdletBinding()]
param(
    [string]$RepositoryRoot = 'F:\codex'
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($RepositoryRoot)
$helper = Join-Path $root 'agent\40-runtime\Get-AgentParentReevaluationSignal.ps1'
$projector = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function New-Item([string]$Id, [string]$ParentId, [string]$WorkflowStatus, [string]$UpdatedAt) {
    [pscustomobject][ordered]@{
        id = $Id
        parent_id = $ParentId
        workflow_status = $WorkflowStatus
        status = $WorkflowStatus
        updated_at = $UpdatedAt
    }
}

Assert-True (Test-Path -LiteralPath $helper -PathType Leaf) 'The parent re-evaluation helper is missing.'
Assert-True (Test-Path -LiteralPath $projector -PathType Leaf) 'The collaboration workspace projector is missing.'

$cases = @(
    @{
        name = 'completed-child-signals-pending-parent'
        items = @(
            (New-Item -Id 'parent-1' -ParentId $null -WorkflowStatus 'ready' -UpdatedAt '2026-10-28T08:00:00Z'),
            (New-Item -Id 'child-1' -ParentId 'parent-1' -WorkflowStatus 'completed' -UpdatedAt '2026-10-28T07:00:00Z')
        )
        expect = 1
    },
    @{
        name = 'completed-parent-does-not-require-reevaluation'
        items = @(
            (New-Item -Id 'parent-2' -ParentId $null -WorkflowStatus 'completed' -UpdatedAt '2026-10-28T08:00:00Z'),
            (New-Item -Id 'child-2' -ParentId 'parent-2' -WorkflowStatus 'completed' -UpdatedAt '2026-10-28T07:00:00Z')
        )
        expect = 0
    },
    @{
        name = 'in-progress-child-does-not-signal'
        items = @(
            (New-Item -Id 'parent-3' -ParentId $null -WorkflowStatus 'ready' -UpdatedAt '2026-10-28T08:00:00Z'),
            (New-Item -Id 'child-3' -ParentId 'parent-3' -WorkflowStatus 'in_progress' -UpdatedAt '2026-10-28T07:00:00Z')
        )
        expect = 0
    },
    @{
        name = 'multiple-completed-children-are-listed'
        items = @(
            (New-Item -Id 'parent-4' -ParentId $null -WorkflowStatus 'ready' -UpdatedAt '2026-10-28T08:00:00Z'),
            (New-Item -Id 'child-4a' -ParentId 'parent-4' -WorkflowStatus 'completed' -UpdatedAt '2026-10-28T06:00:00Z'),
            (New-Item -Id 'child-4b' -ParentId 'parent-4' -WorkflowStatus 'completed' -UpdatedAt '2026-10-28T07:30:00Z')
        )
        expect = 1
    }
)

foreach ($case in $cases) {
    $signals = @(& $helper -WorkItems $case.items)
    Assert-True ($signals.Count -eq $case.expect) ("Case {0}: expected {1} signal(s), got {2}." -f $case.name, $case.expect, $signals.Count)
    foreach ($signal in $signals) {
        Assert-True ([bool]$signal.required) ("Case {0}: the signal must be required." -f $case.name)
        Assert-True ([string]$signal.trigger -eq 'child-completed') ("Case {0}: unexpected trigger {1}." -f $case.name, $signal.trigger)
        Assert-True ([string]$signal.policy_ref -eq 'config/agent-iteration-contract.json#reevaluation') ("Case {0}: unexpected policy_ref." -f $case.name)
        Assert-True (@($signal.child_ids).Count -ge 1) ("Case {0}: the signal must list completed child ids." -f $case.name)
    }
    if ($case.name -eq 'multiple-completed-children-are-listed') {
        $signal = @($signals)[0]
        Assert-True (@($signal.child_ids).Count -eq 2) 'Both completed children must be listed.'
        Assert-True ([string]$signal.since -eq '2026-10-28T07:30:00Z') ('The signal must use the latest child update as since; got {0}.' -f $signal.since)
    }
}

$projectorText = [IO.File]::ReadAllText($projector, (New-Object System.Text.UTF8Encoding($false)))
Assert-True ($projectorText.Contains('Get-AgentParentReevaluationSignal.ps1')) 'The projector does not call the re-evaluation helper.'
Assert-True ($projectorText.Contains('parent-reevaluation')) 'The projector does not raise the parent-reevaluation attention kind.'
Assert-True ($projectorText.Contains("Add-Member -NotePropertyName reevaluation")) 'The projector does not attach the reevaluation marker to the parent work item.'

$configPath = Join-Path $root 'config\agent-iteration-contract.json'
Assert-True (Test-Path -LiteralPath $configPath -PathType Leaf) 'The iteration contract is missing; CP-801 depends on its reevaluation section.'
$contract = [IO.File]::ReadAllText($configPath, (New-Object System.Text.UTF8Encoding($false))) | ConvertFrom-Json
Assert-True ([string]$contract.reevaluation.policy_ref -eq '#reevaluation') 'The iteration contract must expose the reevaluation policy anchor.'

Write-Output ('Parent reevaluation signal test passed ({0} helper case(s)).' -f $cases.Count)
exit 0
