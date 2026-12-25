# Resolve literal references in one pass per source, independently of Git enumeration order.
# The result is a candidate relationship. It does not prove a test ran or assign authority.
function New-ReviewReferenceIndex([object[]]$Rows) {
    $paths = @{}
    $unique = @{}
    foreach ($row in $Rows) {
        $key = $row.path.Replace('\','/')
        if ($paths.ContainsKey($key)) { throw "Duplicate functional path: $key" }
        $paths[$key] = $row
        $leaf = [IO.Path]::GetFileName($key)
        if ($unique.ContainsKey($leaf) -or $leaf -in 'SKILL.md','README.md') { $unique[$leaf] = $null }
        else { $unique[$leaf] = $key }
    }
    return @{paths=$paths; unique=$unique}
}

function Get-ReviewUnitReferences($Index, [string]$Text, [string]$SourcePath) {
    $seen = @{}
    $source = $SourcePath.Replace('\','/')
    $pattern = '(?i)(?<![\w./:-])(?:F:/codex/)?(?<path>(?:[\w.-]+/)*[\w.-]+\.(?:ps1|py|js|mjs|ts|json|md))(?![\w/-]|\.[\w.-])'
    # Accept Windows, JSON-escaped Windows, and repository-relative paths. A mismatched
    # directory is never rescued by treating its final component as a plain filename.
    $normalized = $Text.Replace('\\','/').Replace('\','/')
    foreach ($mention in [regex]::Matches($normalized, $pattern)) {
        $path = $mention.Groups['path'].Value
        if ($path.StartsWith('./') -or $path.StartsWith('../')) {
            $parent = [IO.Path]::GetDirectoryName($source)
            $base = 'F:/codex/'
            $resolved = [IO.Path]::GetFullPath("$base$parent/$path").Replace('\','/')
            if (-not $resolved.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) { continue }
            $path = $resolved.Substring($base.Length)
        }
        if (-not $path.Contains('/')) { $path = $Index.unique[$path] }
        if (-not $path -or $path -eq $source -or $seen.ContainsKey($path) -or -not $Index.paths.ContainsKey($path)) { continue }
        $seen[$path] = $true
        $Index.paths[$path]
    }
}

function Get-InformationReviewOwner([string]$Path, [string]$Text, [string[]]$ActiveOwners) {
    # Documents often mention many agents. Mentions, titles and sort order confer no authority.
    $key = $Path.Replace('\','/')
    $declared = $null
    if ($key -match '^skills/([^/]+)/') { $declared = $Matches[1] }
    elseif ($key.EndsWith('.json')) {
        $policy = ConvertFrom-Json -InputObject $Text
        $declared = $policy.owner
        # Read only explicit policy contracts. Multi-owner tables do not elect a reviewer.
        if (-not $declared -and $key -eq 'config/agent-interface-policy.json') { $declared = $policy.policy_owner }
        if (-not $declared -and $key -eq 'config/agent-skill-invocation-policy.json') { $declared = $policy.contract.owner }
        if ($null -ne $declared -and ($declared -isnot [string] -or $declared -cnotin $ActiveOwners)) {
            throw "Unknown declared review owner: $key"
        }
    }
    elseif ($key.EndsWith('.md') -and $Text -match '\A---[ \t]*\r?\n(?<metadata>[\s\S]*?)\r?\n---[ \t]*(?:\r?\n|$)') {
        $owners = [regex]::Matches($Matches.metadata, '(?m)^owner:[ \t]*([^\r\n]*)')
        if ($owners.Count -eq 1) { $declared = $owners[0].Groups[1].Value.Trim().Trim('"').Trim("'") }
    }
    if ($declared -is [string] -and $declared -cin $ActiveOwners) { return $declared }
    return $null
}

# Independent route evidence comes from the active registry plus the enclosing
# owner, child registration, or local wrapper. A label in the unit alone is insufficient.
function Get-SkillRouteIndex([string]$Root, [object[]]$Units, [string[]]$ActiveOwners, $AgentRegistry, $Catalog) {
    $network = Get-Content -LiteralPath (Join-Path $Root 'config/agent-owner-connections.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $documents = @{}
    $bindings = @{}
    foreach ($unit in $Units) {
        $key = $unit.path.Replace('\','/')
        if (-not $key.EndsWith('/SKILL.md')) { continue }
        $file = Join-Path $Root $key
        $documents[$key] = @{
            header = Read-SkillFrontmatter -Path $file
            text = [IO.File]::ReadAllText($file)
        }
    }
    foreach ($owner in $ActiveOwners) {
        $key = "skills/$owner/SKILL.md"
        $header = $documents[$key].header
        $match = @($network.owners | Where-Object { $_.owner -ceq $owner -and $_.skill -ceq $key })
        if ($match.Count -eq 1 -and $header.Name -ceq $owner -and $header.Metadata.owner -ceq $owner -and
            $header.Metadata.entry -ceq $key -and $header.Description -and $header.BodyLineCount -gt 0) {
            $bindings[$key] = 'registered-owner'
        }
    }
    foreach ($key in $documents.Keys) {
        if ($key -cnotmatch '^skills/([^/]+)/(subskills/([^/]+)/SKILL\.md)$') { continue }
        $owner,$suffix,$folder = $Matches[1],$Matches[2],$Matches[3]
        $parent = "skills/$owner/SKILL.md"
        $name = $documents[$key].header.Name
        if (-not $bindings.ContainsKey($parent) -or $name -cnotin @($folder,"$owner-$folder")) { continue }
        $child = @($AgentRegistry.child_agent_profiles | Where-Object { $_.skill -ceq $key -and $_.owner -ceq $owner })
        if ($child.Count -eq 1) { $bindings[$key] = 'registered-child' }
        elseif ($key -cin $Catalog.units) { $bindings[$key] = 'functional-catalog' }
        elseif ($documents[$parent].text.Contains($suffix)) { $bindings[$key] = 'owner-entry' }
    }
    foreach ($key in $documents.Keys) {
        if ($key -cnotmatch '^skills/([^/]+)/subskills/imported-codex-home/([^/]+)/SKILL\.md$') { continue }
        $owner,$package = $Matches[1],$Matches[2]
        $parent = "skills/$owner/SKILL.md"
        $upstream = $key.Replace('/SKILL.md','/upstream/SKILL.md')
        $wrapper = $documents[$key]
        $body = $wrapper.text.Replace([string][char]96, '')
        if (-not $bindings.ContainsKey($parent)) { continue }
        $parentText = $documents[$parent].text
        $linked = $parentText -match 'subskills/imported-codex-home/(?:<package>/SKILL\.md|[`)\]])' -or
            $parentText.Contains("subskills/imported-codex-home/$package/SKILL.md")
        if ($linked -and
            $wrapper.header.Name -ceq "imported-$package" -and $body.Contains("**Owner:** $owner") -and
            $body -match '(?m)^\*\*Invocation:\*\* (parent-)?owner[- ]routed internal subskill' -and
            $body.Contains('upstream/') -and $documents[$upstream].header.Name -and
            $documents[$upstream].header.Name -cnotin $ActiveOwners) {
            $bindings[$key] = 'owner-wrapper'
            $bindings[$upstream] = 'contained-upstream'
        }
    }
    return @{routes=$bindings; documents=$documents}
}

# Select the reviewer of a shared implementation from its declared contract.
# Callers and readers (including the filesystem state reader) do not own their dependencies.
function Get-RegisteredUnitReviewOwners([string]$Root, [string[]]$ActiveOwners) {
    $map = @{}
    function Add-ReviewAssignment([string]$Owner, [string[]]$Paths) {
        if ($Owner -cnotin $ActiveOwners) { throw "Inactive unit reviewer: $Owner" }
        foreach ($path in $Paths) {
            if (-not $path -or $path -cnotmatch '^(?:scripts|agent)/[\w./-]+\.ps1$' -or $path.Contains('..')) {
                throw "Invalid registered review path: $path"
            }
            if ($map.ContainsKey($path) -and $map[$path] -cne $Owner) { throw "Conflicting declared reviewers: $path" }
            $map[$path] = $Owner
        }
    }
    $system = Get-Content -LiteralPath (Join-Path $Root 'config/agent-system.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $fs = $system.filesystem
    Add-ReviewAssignment $fs.owner @($fs.projection_sync, $fs.resolver, $fs.drift_test)
    $relation = Get-Content -LiteralPath (Join-Path $Root 'config/agent-relation-evolution-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-ReviewAssignment $relation.owner @($relation.verification.synchronization_controller, $relation.verification.test)
    $structure = Get-Content -LiteralPath (Join-Path $Root 'config/agent-structural-optimization-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-ReviewAssignment $structure.owner @($structure.synchronization_controller)
    $retrieval = Get-Content -LiteralPath (Join-Path $Root 'config/agent-chunking-retrieval-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-ReviewAssignment $retrieval.owner @($retrieval.local_executable.test)
    $graph = Get-Content -LiteralPath (Join-Path $Root 'config/agent-codebase-memory-policy.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-ReviewAssignment $graph.owner @($graph.agent_state_surface.test)

    # Require both a documented validator and the exact implementation in the validator.
    foreach ($pair in @(
        @('skills/codex-office-cli/SKILL.md','scripts/Test-AgentDocParsePipeline.ps1','scripts/Invoke-AgentDocParsePipeline.ps1'),
        @('skills/codex-requirement-authoring/subskills/career-planning-agent/SKILL.md','scripts/Test-AgentCareerPlanningAgent.ps1','scripts/New-AgentCareerPlanningPlan.ps1')
    )) {
        $entry, $test, $runner = $pair
        $skill = $entry -replace 'SKILL\.md$',''
        $owner = $entry.Split('/')[1]
        $contract = [IO.File]::ReadAllText((Join-Path $Root $entry)).Replace('\','/')
        $source = [IO.File]::ReadAllText((Join-Path $Root $test)).Replace('\','/')
        if (-not $contract.Contains($test) -or -not $source.Contains($skill + $runner) -or
            -not [IO.File]::Exists((Join-Path $Root ($skill + $runner)))) {
            throw "Unverified validator binding: $test"
        }
        Add-ReviewAssignment $owner @($test)
    }
    return $map
}

# Evaluate only named validation commands. An implementation consumer or a path
# mentioned in a comment cannot stand in for a check of that configuration.
function Test-ReviewPolicyReference([string]$Text, [string]$TestPath, [string]$PolicyPath) {
    if ([IO.Path]::GetFileName($TestPath) -notmatch '^Test-.+\.ps1$') { return $false }
    $tokens = $errors = $null
    $syntax = [Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
    if ($errors.Count -or -not $syntax.Find({param($n) $n -is [Management.Automation.Language.ThrowStatementAst]}, $true)) {
        return $false
    }
    $sibling = [IO.Path]::GetDirectoryName($TestPath) -ceq [IO.Path]::GetDirectoryName($PolicyPath)
    $commands = $syntax.FindAll({param($n)
        $n -is [Management.Automation.Language.CommandAst] -and
        $n.GetCommandName() -in 'Join-Path','Read-Json','Read-JsonFile','Get-Content'
    }, $true)
    foreach ($command in $commands) {
        $args1 = $command.CommandElements
        foreach ($atom in $args1) {
            if ($atom -isnot [Management.Automation.Language.StringConstantExpressionAst]) { continue }
            $literal = $atom.Value.Replace('\','/')
            if ($literal -ceq $PolicyPath) { return $true }
            if ($sibling -and $literal -ceq [IO.Path]::GetFileName($PolicyPath) -and $command.GetCommandName() -eq 'Join-Path' -and
                $args1.Count -ge 3 -and $args1[1].Extent.Text -in '$scriptDir','$PSScriptRoot') { return $true }
        }
    }
    return $false
}

function Get-PolicyReviewBindings([string]$Root) {
    $bindings = @{
        'agent/agent-filesystem.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('agent/80-maintenance/Test-AgentFilesystem.ps1') }
        'config/agent-autonomous-capability-decision-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentAutonomousCapabilityDecision.ps1') }
        'config/agent-capability-routing-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentCapabilityRoutingPolicy.ps1') }
        'config/agent-chunking-retrieval-policy.json' = [ordered]@{ owner = 'codex-information-gathering'; validators = @('scripts/Test-AgentChunkingRetrieval.ps1') }
        'config/agent-codebase-memory-policy.json' = [ordered]@{ owner = 'codex-information-gathering'; validators = @('scripts/Test-AgentCodebaseMemoryPolicy.ps1','scripts/Test-CodebaseMemoryProjectScope.ps1','scripts/Test-CodebaseMemoryProjectSelection.ps1') }
        'config/agent-intent-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentIntentRecognition.ps1') }
        'config/agent-loop-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentLoopPolicy.ps1') }
        'config/agent-memory-skill-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentMemoryAsSkillPolicy.ps1') }
        'config/agent-owner-connections.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentOwnerConnections.ps1') }
        'config/agent-review-lenses.json' = [ordered]@{ owner = 'codex-experience-capture'; validators = @('scripts/Test-AgentSystemTopology.ps1') }
        'config/agent-skill-invocation-policy.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-AgentSkillInvocationPolicy.ps1') }
        'config/candidate-processing-policy.json' = [ordered]@{ owner = 'codex-experience-capture'; validators = @('skills/codex-experience-capture/scripts/Test-CandidateAuthorizationInheritance.ps1') }
        'config/global-experience-agent-registry.json' = [ordered]@{ owner = 'codex-self-evolution'; validators = @('scripts/Test-GlobalExperienceAgentRegistry.ps1') }
        'skills/codex-credential-management/subskills/provider-transport-proxy/scripts/routing.json' = [ordered]@{ owner = 'codex-credential-management'; validators = @('skills/codex-credential-management/subskills/provider-transport-proxy/scripts/Test-DeepSeekSchemaProxy.ps1') }
    }
    foreach ($key in $bindings.Keys) {
        $entry = $bindings[$key]
        $entry.validators = @(foreach ($check in $entry.validators) {
            $file = Join-Path $Root $check
            if ([IO.File]::Exists($file) -and (Test-ReviewPolicyReference ([IO.File]::ReadAllText($file)) $check $key)) {
                $check
            }
        })
    }
    return $bindings
}
