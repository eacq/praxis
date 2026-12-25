# Bind a review to a specific predecessor, current report, logical identity and content.
# A path can be shared by several units. File content alone also misses owner changes.
function Get-AdmissionRowsByIdentity([object[]]$Rows) {
    $result = @{}
    foreach ($row in $Rows) {
        $key = if ($row.unit_identity) { [string]$row.unit_identity } else { "legacy-path::$($row.path)" }
        if (-not $row.path -or $result.ContainsKey($key)) { throw "Missing or duplicate admission identity: $key" }
        $result[$key] = $row
    }
    return $result
}

function Get-AdmissionChangeSet($Previous, $Current) {
    $keys = @(@($Previous.Keys) + @($Current.Keys) | Sort-Object -Unique)
    foreach ($key in $keys) {
        $prior = $Previous[$key]
        $next = $Current[$key]
        $action = if ($null -eq $prior) { 'added' }
            elseif ($null -eq $next) { 'removed' }
            elseif ($prior.content_sha256 -cne $next.content_sha256) { 'changed' }
            elseif (($prior | ConvertTo-Json -Compress -Depth 30) -cne ($next | ConvertTo-Json -Compress -Depth 30)) { 'metadata' }
            else { continue }
        [pscustomobject][ordered]@{
            unit_identity = [string]$key
            action = $action
            prior_sha256 = [string]$prior.content_sha256
            current_sha256 = [string]$next.content_sha256
            prior_owner = [string]$prior.next_authority_boundary
            current_owner = [string]$next.next_authority_boundary
            reviewed = $false
            evidence = ''
        }
    }
}

function Assert-AdmissionReview($Plan, $Manifest) {
    if ($Manifest.schema_version -ne 1 -or $Manifest.changes -isnot [array]) {
        throw 'Invalid admission review manifest.'
    }
    foreach ($field in 'snapshot_id','baseline_sha256','entries_sha256','ingress_class','source_operation') {
        if ($Manifest.$field -isnot [string] -or [string]::IsNullOrWhiteSpace($Manifest.$field) -or
            $Manifest.$field -cne $Plan.$field) { throw "Stale or mismatched admission review: $field" }
    }
    $expected = @{}
    foreach ($row in $Plan.changes) { $expected[$row.unit_identity] = $row }
    foreach ($row in $Manifest.changes) {
        if ($row.unit_identity -isnot [string] -or -not $expected.ContainsKey($row.unit_identity)) {
            throw "Unexpected or duplicate admission review identity: $($row.unit_identity)"
        }
        $match = $expected[$row.unit_identity]
        foreach ($field in 'unit_identity','action','prior_sha256','current_sha256','prior_owner','current_owner') {
            if ($row.$field -isnot [string] -or $row.$field -cne $match.$field) {
                throw "Admission review mismatch in $field for $($match.unit_identity)"
            }
        }
        if ($row.reviewed -isnot [bool] -or -not $row.reviewed -or $row.evidence -isnot [string] -or
            [string]::IsNullOrWhiteSpace($row.evidence)) { throw "Missing admission review evidence: $($match.unit_identity)" }
        $expected.Remove($row.unit_identity)
    }
    if ($expected.Count) { throw "Incomplete admission review: $($expected.Count) missing identities." }
}

function Assert-AdmissionSourceScope($Changes, [string[]]$EvidencePath, [string]$DerivedRegistry) {
    # Automatic callers must name each changed source. Updated derived counts and owner
    # evidence stay in the receipt. An unrelated earlier edit cannot ride on that receipt.
    $scope = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $EvidencePath) {
        if (-not $path) { continue }
        $key = $path.Replace('\','/') -replace '^\./',''
        if ($key -match '(^/|:|(^|/)\.\.?(/|$)|[*?])') { throw "Expected an exact project-relative admission path: $path" }
        [void]$scope.Add($key)
    }
    if ($DerivedRegistry) { [void]$scope.Add($DerivedRegistry) }
    $missing = @($Changes | Where-Object {
        # Validator counts can change on unchanged files. A new reviewer is a separate decision.
        ($_.action -ne 'metadata' -or $_.prior_owner -cne $_.current_owner) -and
            -not $scope.Contains(($_.unit_identity -split '::',2)[1])
    })
    if ($missing.Count -or ($Changes.Count -and -not $scope.Count)) {
        $sample = @($missing | Select-Object -First 3 | ForEach-Object unit_identity) -join ', '
        throw "Changes outside admission scope. Prepare and review the complete transition: $sample"
    }
}

function Get-AdmissionFileDigest([string]$Path) {
    if ([IO.File]::Exists($Path)) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
    return ''
}

# Stage a complete file in the same directory. All writers check the predecessor while
# holding an exclusive handle. A failed replace leaves the preceding baseline intact.
function Set-AdmissionBaseline([string]$Path, [string]$Predecessor, $Baseline, [string]$RecordPath, $Record) {
    $pending = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    $lock = [IO.FileStream]::new("$Path.lock",[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,1,[IO.FileOptions]::DeleteOnClose)
    $utf8 = [Text.UTF8Encoding]::new($false)
    $wroteRecord = $false
    try {
        [IO.File]::WriteAllText($pending, (($Baseline | ConvertTo-Json -Depth 30) + [Environment]::NewLine), $utf8)
        if ((Get-AdmissionFileDigest $Path) -cne $Predecessor) { throw 'Baseline changed during admission. Review again.' }
        if ($Record) {
            $payload = $utf8.GetBytes((($Record | ConvertTo-Json -Depth 30) + [Environment]::NewLine))
            $stream = [IO.File]::Open($RecordPath, 'CreateNew', 'Write', 'None')
            $wroteRecord = $true
            try { $stream.Write($payload, 0, $payload.Length) } finally { $stream.Dispose() }
        }
        if ($Predecessor) { [IO.File]::Replace($pending, $Path, [NullString]::Value) }
        else { [IO.File]::Move($pending, $Path) }
    } catch {
        if ($wroteRecord) { [IO.File]::Delete($RecordPath) }
        throw
    } finally {
        $lock.Dispose()
        if ([IO.File]::Exists($pending)) { [IO.File]::Delete($pending) }
    }
}
