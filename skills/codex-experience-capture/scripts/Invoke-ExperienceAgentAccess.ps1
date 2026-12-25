[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$RepositoryRoot = 'F:\codex',
    [ValidateSet('StartWork', 'StartBrief', 'StartAndRoute', 'StartAndRetrieve', 'Continue', 'Resume', 'SearchMemory', 'StoreMemory', 'RenderMemorySnapshot', 'RouteOwner', 'CandidateReport', 'DescribeInterfaces', 'EvaluateAccess')]
    [string]$Access = 'StartWork',
    [string]$SessionId,
    [string]$StateRoot,
    [string]$Goal = 'Global Experience Agent access',
    [string]$Authority = 'current caller has bounded functional authority',
    [ValidateSet('human', 'llm', 'internal-functional-unit', 'global-control')]
    [string]$Interface = 'human',
    [ValidateSet('none', 'functional', 'gated', 'global-structure')]
    [string]$AuthorityScope = 'functional',
    [switch]$GlobalStructure,
    [string]$Query,
    [string]$Owner,
    [string]$ResultSummary,
    [string[]]$ResultEvidence = @(),
    [string[]]$WriteSurface = @(),
    [string[]]$AcceptanceCriteria = @(),
    [string[]]$NextTurn = @(),
    [string]$RequestedOperation,
    [string[]]$RequestedSurfaces = @(),
    [ValidateSet('context', 'lesson', 'procedure', 'decision', 'error')]
    [string]$MemoryType = 'context',
    [ValidateSet('episodic', 'semantic', 'procedural')]
    [string]$MemoryLayer = 'episodic',
    [int]$Priority = 5,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $RepositoryRoot).Path
$controller = Join-Path $root 'agent\40-runtime\Invoke-GlobalExperienceAgent.ps1'
if (-not (Test-Path -LiteralPath $controller -PathType Leaf)) {
    throw 'Global Experience Agent controller is missing.'
}

if ($GlobalStructure) {
    $Interface = 'global-control'
    $AuthorityScope = 'global-structure'
}

if ($Access -in @('StartBrief', 'StartAndRoute', 'StartAndRetrieve')) {
    # Only these fixed operations can be combined. Resolve the same registered
    # authority as the normal caller and keep every original receipt.
    if (-not $Apply -or -not $PSBoundParameters.ContainsKey('Goal') -or [string]::IsNullOrWhiteSpace($Goal)) {
        throw 'A combined start requires an explicit goal and -Apply.'
    }
    if ($GlobalStructure -or $AuthorityScope -ne 'functional' -or $Interface -eq 'global-control' -or
        $NextTurn.Count -or $RequestedOperation -or $RequestedSurfaces.Count -or $ResultSummary -or $ResultEvidence.Count) {
        throw 'Use the original single-operation entry for other scopes or queued work.'
    }
    foreach ($manifest in 'config/agent-system.json','agent/agent-filesystem.json','config/agent-interface-policy.json') {
        $null = Get-Content -LiteralPath (Join-Path $root $manifest) -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    $registry = Get-Content -LiteralPath (Join-Path $root 'config/global-experience-agent-registry.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $owners = Get-Content -LiteralPath (Join-Path $root 'config/agent-owner-connections.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($registry.root_agent.entrypoint.Replace('\','/') -cne 'agent/40-runtime/Invoke-GlobalExperienceAgent.ps1') {
        throw 'The registered controller changed. Revalidate the adapter.'
    }
    $controller = Join-Path $root $registry.root_agent.entrypoint
    if ($Access -eq 'StartAndRoute') {
        if ($Query -or -not $Owner -or $Owner -cnotin @($owners.owners.owner)) { throw 'Specify one registered owner and no query.' }
        $second = 'RouteOwner'
    } elseif ($Access -eq 'StartAndRetrieve') {
        if ($Owner -or [string]::IsNullOrWhiteSpace($Query)) { throw 'Specify a query and no owner.' }
        $second = 'RetrieveContext'
    } else {
        if ($Owner -or $Query) { throw 'Use StartAndRoute or StartAndRetrieve when another operation is required.' }
        $second = $null
    }
    if (-not $SessionId) { $SessionId = 'workflow-' + [guid]::NewGuid().ToString('N') }
    if ($SessionId -notmatch '^[a-z0-9][a-z0-9_.-]{0,100}$' -or $SessionId.EndsWith('.') -or
        $SessionId -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)') { throw 'Invalid session ID.' }
    if (-not $StateRoot) { $StateRoot = Join-Path $root '.codex/project/agent-sessions' }
    $StateRoot = [IO.Path]::GetFullPath($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($StateRoot)).TrimEnd('\','/')
    if (-not $StateRoot.StartsWith($root.TrimEnd('\','/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Use a local state root inside the repository.'
    }
    $dir = Join-Path $StateRoot $SessionId
    if (Test-Path -LiteralPath $dir) { throw 'Session exists. Use Continue or Resume with the original session.' }
    for ($p = $StateRoot; $p -and $p -ne $root; $p = Split-Path -Parent $p) {
        if ((Test-Path -LiteralPath $p) -and ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Linked state roots are not supported for combined starts.'
        }
    }
    $common = @{
        RepositoryRoot=$root; SessionId=$SessionId; StateRoot=$StateRoot; Goal=$Goal
        Interface=$Interface; Authority=$Authority; AuthorityScope=$AuthorityScope
        WriteSurface=$WriteSurface; AcceptanceCriteria=$AcceptanceCriteria; Apply=$true
    }
    if ($PSBoundParameters.ContainsKey('StateRoot') -and $StateRoot -ne (Join-Path $root '.codex\project\agent-sessions')) {
        $common.ResourceOutputRoot = Join-Path $dir 'resources'
    }
    $receipts = @()
    $expected = @{StartWork='work-started'; RouteOwner='owner-routed'; RetrieveContext='context-retrieved'}
    $steps = @('StartWork')
    if ($second) { $steps += $second }
    foreach ($step in $steps) {
        $output = Join-Path $dir "$step.json"
        $params = @{Mode='Run'; Operation=$step; OutputPath=$output}
        if ($step -ne 'StartWork') {
            $params.Mode = 'Continue'
            if ($step -eq 'RouteOwner') { $params.Owner = $Owner } else { $params.Query = $Query }
        }
        try {
            $result = & $controller @common @params | ConvertFrom-Json
            if ($result.session_id -cne $SessionId -or $result.operation -cne $step -or
                $result.status -ne 'passed' -or $result.exit.status -ne 'passed' -or
                $result.authorization_decision.decision -ne 'allow' -or $result.durable_state.phase -ne 'idle' -or
                $result.save_point.accepted -isnot [bool] -or -not $result.save_point.accepted -or
                $result.save_point.operation -cne $step -or -not $result.save_point.id -or
                $result.tool_result.result -ne $expected[$step] -or -not (Test-Path -LiteralPath $output -PathType Leaf)) {
                throw 'Unconfirmed operation.'
            }
            if ($step -eq 'RouteOwner' -and ($result.tool_result.owner -cne $Owner -or
                $result.tool_result.side_effect_executed -ne $false)) { throw 'Unexpected owner result.' }
            if ($step -eq 'StartWork') {
                $practice = $result.tool_result.local_practice
                $matches = @($result.tool_result.relevant_records).Count
                if ($second -and $practice.status -notin @('ok','no-reports')) {
                    throw 'Local practice is incomplete. Check the saved evidence before continuing.'
                }
            }
            $receipts += [ordered]@{
                operation=$step; save_point=$result.save_point.id; receipt=$output
                authority=$result.exit.next_authority_boundary; resources=$result.resource_usage.status
            }
        } catch {
            throw "Stopped at $step for session $SessionId. Inspect $output and the original state before continuing. $($_.Exception.Message)"
        }
    }
    $response = [ordered]@{status='passed'; session_id=$SessionId; state_root=$StateRoot; steps=$receipts
                           local_practice=$practice; relevant_records=$matches}
    if ($second -eq 'RouteOwner') {
        $response.route = $result.tool_result
    } elseif ($second -eq 'RetrieveContext') {
        $response.context = $result.tool_result.local_practice
        $response.record_count = @($result.tool_result.records).Count
    }
    $response | ConvertTo-Json -Depth 24 -Compress
    return
}

$mode = 'Continue'
$operation = $Access
switch ($Access) {
    'StartWork' { $mode = 'Run'; $operation = 'StartWork' }
    'Continue' { $mode = 'Continue'; $operation = 'RetrieveContext' }
    'Resume' { $mode = 'Resume'; $operation = 'RetrieveContext' }
    'SearchMemory' { $mode = 'Continue'; $operation = 'SearchMemory' }
    'StoreMemory' { $mode = 'Continue'; $operation = 'StoreMemory' }
    'RenderMemorySnapshot' { $mode = 'Continue'; $operation = 'RenderMemorySnapshot' }
    'RouteOwner' { $mode = 'Continue'; $operation = 'RouteOwner' }
    'CandidateReport' { $mode = 'Continue'; $operation = 'CandidateReport' }
    'DescribeInterfaces' { $mode = 'Inspect'; $operation = 'DescribeInterfaces' }
    'EvaluateAccess' { $mode = 'Continue'; $operation = 'EvaluateAccess' }
}

if ($Access -ne 'StartWork' -and $Access -ne 'DescribeInterfaces' -and [string]::IsNullOrWhiteSpace($SessionId)) {
    throw "$Access requires -SessionId."
}
if ($Access -eq 'SearchMemory' -and [string]::IsNullOrWhiteSpace($Query)) {
    throw 'SearchMemory requires -Query.'
}
if ($Access -eq 'StoreMemory' -and [string]::IsNullOrWhiteSpace($ResultSummary)) {
    throw 'StoreMemory requires -ResultSummary.'
}
if ($Access -eq 'RouteOwner' -and [string]::IsNullOrWhiteSpace($Owner)) {
    throw 'RouteOwner requires -Owner.'
}
if ($Access -eq 'EvaluateAccess' -and [string]::IsNullOrWhiteSpace($RequestedOperation)) {
    throw 'EvaluateAccess requires -RequestedOperation.'
}

& $controller `
    -RepositoryRoot $root `
    -Mode $mode `
    -Operation $operation `
    -SessionId $SessionId `
    -StateRoot $StateRoot `
    -Goal $Goal `
    -Authority $Authority `
    -Interface $Interface `
    -AuthorityScope $AuthorityScope `
    -Query $Query `
    -Owner $Owner `
    -ResultSummary $ResultSummary `
    -ResultEvidence $ResultEvidence `
    -WriteSurface $WriteSurface `
    -AcceptanceCriteria $AcceptanceCriteria `
    -NextTurn $NextTurn `
    -RequestedOperation $RequestedOperation `
    -RequestedSurfaces $RequestedSurfaces `
    -MemoryType $MemoryType `
    -MemoryLayer $MemoryLayer `
    -Priority $Priority `
    -Apply:$Apply
