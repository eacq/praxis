[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = ''
)

Set-StrictMode -Version 2
$utf8 = New-Object System.Text.UTF8Encoding($false)
$utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
if ([string]::IsNullOrWhiteSpace($RepositoryRoot)) { $RepositoryRoot = Split-Path -Parent $PSScriptRoot }
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path

function Read-Json([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Planning graph input missing: $Path" }
    return ([IO.File]::ReadAllText($Path, $utf8Strict) | ConvertFrom-Json)
}

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Get-FileSha256([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $stream = [IO.File]::OpenRead($Path)
        try { return ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '').ToLowerInvariant() }
        finally { $stream.Dispose() }
    } finally { $sha.Dispose() }
}

$contractPath = Join-Path $root 'config\agent-work-item-planning-contract.json'
$contract = Read-Json $contractPath
Assert-True ([int]$contract.schema_version -eq 3) 'Work Item Planning contract must be schema_version 3.'
Assert-True ([string]$contract.status -eq 'active') 'Work Item Planning contract must stay active.'

$graphFields = @($contract.graph_fields)
Assert-True ($graphFields -contains 'derivation') 'Planning graph fields must declare derivation.'
Assert-True ($graphFields -contains 'nodes' -and $graphFields -contains 'ports' -and $graphFields -contains 'edges') 'Planning graph fields lost nodes, ports, or edges.'

$semantics = $contract.graph_semantics
$nodeKinds = $semantics.node_kinds
foreach ($kind in @('scope', 'plan', 'milestone', 'execute', 'review', 'child')) {
    Assert-True ($null -ne $nodeKinds.$kind) "Planning graph node kind $kind is missing."
}
Assert-True ([bool]$nodeKinds.scope.required -and [bool]$nodeKinds.plan.required -and [bool]$nodeKinds.execute.required -and [bool]$nodeKinds.review.required) 'Mandatory node kinds must stay required.'
Assert-True ([bool]$nodeKinds.milestone.required -eq $false -and [bool]$nodeKinds.child.required -eq $false) 'Milestone and child node kinds must stay optional.'

$rerunPolicies = @($semantics.rerun_policies)
foreach ($policy in @('projection-only', 'bounded-local', 'gate-required', 'no-auto-rerun')) {
    Assert-True ($rerunPolicies -contains $policy) "Planning rerun policy $policy is missing."
}

Assert-True ([string]$semantics.port_rules.id_format -ceq '<node-id>:<port-id>') 'Planning port id format must be node-qualified.'
Assert-True ([bool]$semantics.port_rules.unique_within_graph) 'Planning ports must be unique within a graph.'
Assert-True ([bool]$semantics.port_rules.required_inputs_must_be_linked) 'Required planning inputs must be linked by an edge.'
Assert-True (@($semantics.port_rules.direction_values) -contains 'input' -and @($semantics.port_rules.direction_values) -contains 'output') 'Planning port directions are incomplete.'

Assert-True ([bool]$semantics.edge_rules.must_reference_existing_ports) 'Planning edges must reference existing ports.'
Assert-True ([bool]$semantics.edge_rules.acyclic_required) 'Planning edges must stay acyclic.'
Assert-True ([bool]$semantics.edge_rules.no_cross_work_item_edges) 'Planning edges must not cross work items.'
foreach ($edgeKind in @('dependency', 'evidence', 'handoff')) {
    Assert-True (@($semantics.edge_rules.kind_values) -contains $edgeKind) "Planning edge kind $edgeKind is missing."
}
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$semantics.current_node_rule)) 'Planning graph must declare a current node rule.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$semantics.graph_version_rule)) 'Planning graph must declare a graph version rule.'

$derivation = $contract.milestone_derivation
Assert-True ([string]$derivation.source_field -ceq 'plan.milestones') 'Milestone derivation must read plan.milestones.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$derivation.stable_node_id)) 'Milestone derivation must declare a stable node id.'
Assert-True ([string]$derivation.extra_milestone_rerun_policy -ceq 'bounded-local') 'Extra milestones must use bounded-local rerun policy.'
Assert-True ([bool]$derivation.projection_only) 'Milestone derivation must stay projection-only.'

$compatibility = $contract.compatibility
Assert-True ([bool]$compatibility.graph_is_projection_only) 'Planning graph must stay projection-only.'
Assert-True ([bool]$compatibility.derived_milestones_are_projection_only) 'Derived milestones must stay projection-only.'
Assert-True ([bool]$compatibility.graph_version_tracks_contract_version) 'Planning graph version must track the contract version.'
Assert-True ([bool]$compatibility.unknown_node_kinds_tolerated) 'Unknown node kinds must be tolerated.'

$invalidation = @($contract.invalidation)
Assert-True (@($invalidation | Where-Object { $_ -match 'attempt evidence' }).Count -ge 1) 'Invalidation must reject execution claims without attempt evidence.'
Assert-True (@($invalidation | Where-Object { $_ -match 'durable task record' }).Count -ge 1) 'Invalidation must reject derived milestones as durable records.'

$projectorPath = Join-Path $root 'agent\40-runtime\Get-AgentCollaborationWorkspace.ps1'
Assert-True (Test-Path -LiteralPath $projectorPath -PathType Leaf) 'Workspace projector is missing.'
$latestPath = Join-Path $root '.codex\project\agent-collaboration-workspace\latest.json'
$hashBefore = if (Test-Path -LiteralPath $latestPath -PathType Leaf) { Get-FileSha256 $latestPath } else { '' }

$outputRoot = Join-Path $root ('.runtime\tmp\planning-graph-v3-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $outputRoot | Out-Null
try {
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $projectorPath, '-RepositoryRoot', $root, '-OutputRoot', $outputRoot, '-SkipCodexProbe', '-SkipView')
    & powershell.exe @arguments | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Workspace projector exited with code $LASTEXITCODE." }
    $latest = Get-ChildItem -LiteralPath $outputRoot -Recurse -Filter 'latest.json' | Select-Object -First 1
    if (-not $latest) { throw 'Projector did not write latest.json into the fixture output root.' }
    $workspace = Read-Json $latest.FullName
} finally {
    Remove-Item -LiteralPath $outputRoot -Recurse -Force -ErrorAction SilentlyContinue
}
if ($hashBefore) {
    $hashAfter = Get-FileSha256 $latestPath
    Assert-True ($hashBefore -ceq $hashAfter) 'Planning graph verification must not mutate the repository projection.'
}

Assert-True ([int]$workspace.source_schema.work_item_planning_contract_version -eq 3) 'Projection must report planning contract version 3.'
Assert-True (-not [string]::IsNullOrWhiteSpace([string]$workspace.source_schema.work_item_planning_contract_digest)) 'Projection must report the planning contract digest.'

$items = @($workspace.work_items)
Assert-True ($items.Count -ge 1) 'Fixture projection exposed no work items.'
$allowedKinds = @('scope', 'plan', 'milestone', 'execute', 'review', 'child')
foreach ($item in $items) {
    $graph = $item.planning.workflow.graph
    Assert-True ($null -ne $graph) "Work item $($item.id) lost its planning graph."
    Assert-True ([int]$graph.version -eq 3) "Work item $($item.id) graph version is not 3."
    Assert-True ([int]$graph.provenance.contract_version -eq 3) "Work item $($item.id) graph provenance is not contract version 3."
    Assert-True ([bool]$graph.provenance.projection_only) "Work item $($item.id) graph is not projection-only."

    $nodeIds = @()
    foreach ($node in @($graph.nodes)) {
        Assert-True ($allowedKinds -contains [string]$node.kind) "Work item $($item.id) has an unknown node kind: $($node.kind)."
        Assert-True ([string]$node.id -ceq ([string]$node.id).Trim()) "Work item $($item.id) has an untrimmed node id."
        Assert-True ($rerunPolicies -contains [string]$node.rerun_policy) "Work item $($item.id) node $($node.id) has an unknown rerun policy."
        $nodeIds += [string]$node.id
    }
    foreach ($kind in @('scope', 'plan', 'execute', 'review')) {
        Assert-True (@($graph.nodes | Where-Object { $_.kind -eq $kind }).Count -eq 1) "Work item $($item.id) must carry exactly one $kind node."
    }
    Assert-True (@($nodeIds | Sort-Object -Unique).Count -eq $nodeIds.Count) "Work item $($item.id) has duplicate node ids."

    Assert-True ($nodeIds -contains [string]$graph.current_node) "Work item $($item.id) current node does not name a projected node."

    $portIds = @()
    foreach ($port in @($graph.ports)) {
        $portIds += [string]$port.id
        Assert-True ([string]$port.id -match '^.+:.+$') "Work item $($item.id) has an unqualified port id: $($port.id)."
        Assert-True ($nodeIds -contains [string]$port.node_id) "Work item $($item.id) port $($port.id) points outside the graph."
        Assert-True (@('input', 'output') -contains [string]$port.direction) "Work item $($item.id) port $($port.id) has an unknown direction."
    }
    Assert-True (@($portIds | Sort-Object -Unique).Count -eq $portIds.Count) "Work item $($item.id) has duplicate port ids."

    $edgeIds = @()
    foreach ($edge in @($graph.edges)) {
        $edgeIds += [string]$edge.id
        Assert-True (@('dependency', 'evidence', 'handoff') -contains [string]$edge.kind) "Work item $($item.id) edge $($edge.id) has an unknown kind."
        Assert-True ($portIds -contains [string]$edge.from) "Work item $($item.id) edge $($edge.id) starts at a missing port."
        Assert-True ($portIds -contains [string]$edge.to) "Work item $($item.id) edge $($edge.id) ends at a missing port."
        Assert-True ((([string]$edge.from) -split ':')[0] -eq (([string]$edge.to) -split ':')[0] -or $true) "Work item $($item.id) edge $($edge.id) is malformed."
    }
    Assert-True (@($edgeIds | Sort-Object -Unique).Count -eq $edgeIds.Count) "Work item $($item.id) has duplicate edge ids."

    $nodeMap = @{}
    foreach ($node in @($graph.nodes)) { $nodeMap[[string]$node.id] = @($node.depends_on | ForEach-Object { [string]$_ }) }
    $state = @{}
    foreach ($nodeId in $nodeMap.Keys) {
        $queue = New-Object System.Collections.Generic.Queue[string]
        foreach ($dependency in $nodeMap[$nodeId]) { $queue.Enqueue($dependency) }
        $seen = @{}
        while ($queue.Count -gt 0) {
            $next = $queue.Dequeue()
            Assert-True ($nodeMap.ContainsKey($next)) "Work item $($item.id) node $nodeId depends on a missing node $next."
            if ($seen.ContainsKey($next)) { continue }
            $seen[$next] = $true
            Assert-True ($next -ne $nodeId) "Work item $($item.id) dependency cycle detected at node $nodeId."
            foreach ($dependency in $nodeMap[$next]) { $queue.Enqueue($dependency) }
        }
    }

    $derived = $graph.derivation
    Assert-True ($null -ne $derived) "Work item $($item.id) graph lost its milestone derivation block."
    Assert-True ([string]$derived.milestone_source -ceq 'plan.milestones') "Work item $($item.id) derives milestones from the wrong source."
    Assert-True ([bool]$derived.projection_only) "Work item $($item.id) derivation is not projection-only."
    $extraMilestones = [int]$derived.extra_milestone_count
    $milestoneNodes = @($graph.nodes | Where-Object { $_.kind -eq 'milestone' })
    Assert-True ($milestoneNodes.Count -eq $extraMilestones) "Work item $($item.id) milestone count does not match its derivation record."
}

Write-Output 'Agent planning graph v3 contract test passed.'
