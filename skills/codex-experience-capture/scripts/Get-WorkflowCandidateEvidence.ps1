function Resolve-WorkflowEvidenceFile([string]$ProjectRoot, [string]$RelativePath) {
    if ([string]::IsNullOrWhiteSpace($RelativePath) -or [IO.Path]::IsPathRooted($RelativePath)) { return }
    try { $full = [IO.Path]::GetFullPath((Join-Path $ProjectRoot $RelativePath)) } catch { return }
    $prefix = $ProjectRoot.TrimEnd([char]'\', [char]'/') + [IO.Path]::DirectorySeparatorChar
    if (-not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { return }
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return }
    $relative = $full.Substring($prefix.Length) -replace '\\', '/'
    $cursor = $ProjectRoot
    foreach ($part in ($relative -split '/')) {
        $cursor = Join-Path $cursor $part
        if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { return }
    }
    return [pscustomobject]@{ path = $relative; full = $full }
}

function Get-WorkflowCandidateEvidence([string]$ProjectRoot, $Workflow) {
    $receipt = $null
    $verified = [Collections.Generic.List[object]]::new()
    $gaps = [Collections.Generic.List[object]]::new()
    $workflowFile = Resolve-WorkflowEvidenceFile $ProjectRoot $Workflow.workflow_path
    $reviewFile = Resolve-WorkflowEvidenceFile $ProjectRoot $Workflow.evidence_review_path
    $workflowHash = if ($workflowFile) { (Get-FileHash -LiteralPath $workflowFile.full).Hash }
    $gate = if (-not $workflowFile -or $workflowHash -ne $Workflow.workflow_sha256) { 'workflow-hash-mismatch' }
        elseif (-not $reviewFile -or -not [string]$Workflow.evidence_scope) { 'missing-workflow-review' }
    if (-not $gate) {
        try { $receipt = Get-Content -LiteralPath $reviewFile.full -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { $gate = 'invalid-workflow-review' }
        if (-not $gate -and $receipt.workflow_sha256 -ne $workflowHash) { $gate = 'review-workflow-hash-mismatch' }
        if (-not $gate -and $receipt.scope -cne $Workflow.evidence_scope) { $gate = 'scope-mismatch' }
    }
    if ($gate) { $gaps.Add([pscustomobject]@{ path = $Workflow.workflow_path; reason = $gate }) }
    $seenPaths = @{}
    foreach ($entered in $Workflow.evidence_paths) {
        $file = Resolve-WorkflowEvidenceFile $ProjectRoot $entered
        $source = $null
        $digest = $null
        $gap = if (-not $file) { 'missing-or-unsafe-file' } elseif ($seenPaths.ContainsKey($file.path)) { 'same-path' }
        if ($file) { $seenPaths[$file.path] = $true }
        if (-not $gap -and -not $gate) {
            $matches = @($receipt.sources | Where-Object { $_.path -eq $file.path })
            if ($matches.Count -ne 1) { $gap = 'missing-or-ambiguous-source-review' }
            else {
                $source = $matches[0]
                $digest = (Get-FileHash -LiteralPath $file.full).Hash
                if ($source.sha256 -ne $digest) { $gap = 'source-hash-mismatch' }
                elseif ($source.scope -cne $Workflow.evidence_scope) { $gap = 'source-scope-mismatch' }
                elseif ([string]::IsNullOrWhiteSpace($source.source)) { $gap = 'missing-source-identity' }
                else {
                    $locators = @($source.source_locators | Where-Object {
                        $_.path -eq $file.path -and (-not $_.sha256 -or $_.sha256 -eq $digest) -and
                        (($_.page -as [int]) -gt 0 -or -not [string]::IsNullOrWhiteSpace($_.locator))
                    })
                    $roles = @($locators | ForEach-Object { $_.roles })
                    if ($locators.Count -ne @($source.source_locators).Count) { $gap = 'invalid-source-locator' }
                    elseif ('claim' -notin $roles) { $gap = 'missing-claim-locator' }
                    elseif ('applicability' -notin $roles) { $gap = 'missing-applicability-locator' }
                    elseif ($source.status -ne 'verified' -or [string]::IsNullOrWhiteSpace($source.verification)) { $gap = 'source-review-pending' }
                    else {
                        $verified.Add([pscustomobject]@{
                            path = $file.path
                            source = $source.source.Trim()
                            sha256 = $digest.ToLowerInvariant()
                            locators = $locators
                        })
                    }
                }
            }
        }
        if ($gap) { $gaps.Add([pscustomobject]@{ path = [string]$entered; reason = $gap }) }
    }

    # A byte-identical copy and a different revision of the same reviewed source
    # can link two groups. Merge every matching group before counting evidence.
    $groups = [Collections.Generic.List[object]]::new()
    foreach ($source in $verified) {
        $matching = @($groups | Where-Object { $source.source -in $_.members.source -or $source.sha256 -in $_.members.sha256 })
        $group = @($source)
        foreach ($match in $matching) {
            $group += $match.members
            [void]$groups.Remove($match)
        }
        $groups.Add([pscustomobject]@{ members = $group })
        if ($matching.Count) { $gaps.Add([pscustomobject]@{ path = $source.path; reason = 'same-source-or-copy' }) }
    }
    if ($groups.Count -lt 2) { $gaps.Add([pscustomobject]@{ path = $Workflow.workflow_path; reason = 'needs-independent-evidence' }) }
    return [pscustomobject][ordered]@{
        scope = $Workflow.evidence_scope
        workflow_sha256 = $Workflow.workflow_sha256
        review_path = $Workflow.evidence_review_path
        independent_sources = $groups.Count
        verified_sources = @($verified.ToArray())
        knowledge_status = if ($groups.Count -ge 1) { 'candidate-for-linked-knowledge' } else { 'workflow-only' }
        experience_status = if ($groups.Count -ge 2) { 'candidate-for-verified-experience' } else { 'needs-independent-evidence' }
        gaps = @($gaps.ToArray())
    }
}
