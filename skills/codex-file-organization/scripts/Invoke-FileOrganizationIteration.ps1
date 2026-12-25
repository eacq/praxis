[CmdletBinding()]
param(
  [string]$ProjectRoot = (Get-Location).Path,
  [ValidateSet('global-iteration','project-initialization','ongoing-work')][string]$Phase = 'ongoing-work',
  [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $ProjectRoot).Path.TrimEnd('\\')
. (Join-Path $PSScriptRoot 'OrganizationPaths.ps1')
$rgPath = (Get-Command rg -ErrorAction SilentlyContinue).Source
$project = Join-Path $root '.codex\project'
$policyPath = Join-Path $project 'file-organization.json'
if (-not (Test-Path -LiteralPath $policyPath)) { throw 'File-organization policy is missing.' }
$policy = Get-Content -LiteralPath $policyPath -Raw -Encoding UTF8 | ConvertFrom-Json
$managedRoots = @($policy.managed_roots | Where-Object { $_ })
if ($managedRoots.Count -eq 0) { $managedRoots = @('00-inbox') }
$planArgs = @{ Root = $root; ManagedRoots = $managedRoots }
if ($Phase -eq 'global-iteration') { $planArgs['OnlyUntracked'] = $true }
$plan = & (Join-Path $PSScriptRoot 'New-FileOrganizationPlan.ps1') @planArgs | ConvertFrom-Json
$moves = @($plan.items | Where-Object { $_.source -ne $_.proposed })
$rewrites = [Collections.Generic.List[object]]::new()
# ripgrep builds one fixed-string automaton for every source path. JSON output
# preserves both the matching file and exact matched spelling without an O(N*M)
# PowerShell comparison loop.
$replacementByOld = @{}
foreach ($move in $moves) {
  $old = [string]$move.source; $new = [string]$move.proposed
  $replacementByOld[$old] = $new
  $replacementByOld[$old.Replace('\','/')] = $new.Replace('\','/')
}
if ($moves.Count -gt 0) {
  if (-not $rgPath) { throw 'rg is required to check references before moving files.' }
  $patterns = @($replacementByOld.Keys | Where-Object { $_ } | Sort-Object -Unique)
  $OutputEncoding = [Text.UTF8Encoding]::new($false)
  $rgOutput = @($patterns | & $rgPath --json --fixed-strings --file - --hidden --glob '*.md' --glob '*.txt' --glob '*.json' --glob '*.yaml' --glob '*.yml' --glob '*.toml' --glob '*.ps1' --glob '*.py' --glob '*.js' --glob '*.ts' --glob '*.cmd' --glob '*.bat' --glob '*.xml' --glob '!**/{.git,.codex,.sandbox-secrets,private-skill-config,.ssh,.aws,.gnupg,.azure,90-private-local,node_modules,.venv,codex-home}/**' --glob '!**/auth.json' --glob '!**/.env*' $root)
  if ($LASTEXITCODE -gt 1) { throw "Reference index failed with rg exit code $LASTEXITCODE." }
  $seenRewrite = @{}
  foreach ($line in $rgOutput) {
    $event = $line | ConvertFrom-Json
    if ($event.type -ne 'match') { continue }
    $reportedPath = [string]$event.data.path.text
    $file = if ([IO.Path]::IsPathRooted($reportedPath)) { $reportedPath } else { Join-Path $root $reportedPath }
    if (-not $file.StartsWith(($root + '\'),[StringComparison]::OrdinalIgnoreCase)) { throw 'Reference outside project scope.' }
    $relative = $file.Substring($root.Length + 1)
    $null = Resolve-OrganizationChild $root $relative
    foreach ($submatch in @($event.data.submatches)) {
      $old = [string]$submatch.match.text
      if (-not $replacementByOld.ContainsKey($old)) { continue }
      $key = "$file`0$old"
      if (-not $seenRewrite.ContainsKey($key)) {
        $rewrites.Add([pscustomobject]@{ file=$file; old=$old; new=$replacementByOld[$old] })
        $seenRewrite[$key] = $true
      }
    }
  }
}
$backupRoot = Get-OrganizationBackupRoot $root $policy
$record = [ordered]@{ schema_version=3; phase=$Phase; managed_roots=$managedRoots; candidate_scope=$plan.candidate_scope; planned_moves=$moves.Count; reference_updates=$rewrites.Count; backup='not-needed'; moved=0; result='passed'; completed_at=[DateTime]::UtcNow.ToString('o') }
if ($Apply -and $moves.Count -gt 0) {
  $manifestPath = Join-Path $project 'file-organization-move-manifest.json'
  Assert-OrganizationNoLink $manifestPath
  $oldManifest = ''
  if (Test-Path -LiteralPath $manifestPath) {
    $oldManifest = Get-OrganizationHash $manifestPath
    $prior = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
    if ($prior.state -eq 'prepared') { throw 'Resolve the interrupted move manifest first.' }
    if ($prior.state -ne 'restored' -and ($prior.moves -or $prior.rewrites -or $prior.members)) {
      $saved = Join-Path $project ('file-organization-move-manifest-' + $oldManifest + '.json')
      if (-not [IO.File]::Exists($saved)) { [IO.File]::Copy($manifestPath,$saved) }
      if ((Get-OrganizationHash $saved) -ne $oldManifest) { throw 'Previous manifest backup failed.' }
    }
  }
  $final = @{}
  $sources = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  $destinations = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
  foreach ($move in $moves) {
    $original = Resolve-OrganizationChild $root $move.source
    $destination = Resolve-OrganizationChild $root $move.proposed
    if (-not [IO.File]::Exists($original) -or -not $sources.Add($move.source)) { throw 'Missing or duplicate source.' }
    if ((Test-Path -LiteralPath $destination) -or -not $destinations.Add($move.proposed)) { throw 'Destination conflict.' }
    $final[$move.source] = $move.proposed
  }
  $edits = @{}
  foreach ($rewrite in $rewrites) {
    $name = $rewrite.file.Substring($root.Length + 1)
    if ($managedRoots -contains '.' -and $name -match '^([^\\/]+)[\\/]' -and
        (Test-OrganizationOwnedDirectory $Matches[1])) { throw 'A reference in an owner-managed directory requires review.' }
    [void]$sources.Add($name)
    if (-not $edits.ContainsKey($name)) { $edits[$name] = [Collections.Generic.List[string]]::new() }
    $edits[$name].Add($rewrite.old)
  }
  $affected = [Collections.Generic.HashSet[string]]::new($sources,[StringComparer]::OrdinalIgnoreCase)
  $affected.UnionWith($destinations)
  Assert-OrganizationUntracked $root $affected
  $backup = & (Join-Path $PSScriptRoot 'New-FileOrganizationBackup.ps1') -Root $root -BackupRoot $backupRoot -RelativePaths @($sources) -Apply -IncludeInventory | ConvertFrom-Json
  if ($backup.members.Count -ne $sources.Count -or (Get-OrganizationHash (Join-Path $backupRoot $backup.archive_name)) -ne $backup.archive_sha256) {
    throw 'Required pre-move backup failed verification.'
  }
  $utf8 = [Text.UTF8Encoding]::new($false,$true)
  $pending = @{}
  $members = @(foreach ($member in $backup.members) {
    $relative = $member.relative.Replace('/','\')
    $path = Resolve-OrganizationChild $root $relative
    $hash = $member.sha256
    if ($edits.ContainsKey($relative)) {
      $bytes = [IO.File]::ReadAllBytes($path)
      if ((Get-OrganizationBytesHash $bytes) -ne $hash) { throw 'Reference changed during backup.' }
      $text = $utf8.GetString($bytes)
      $keys = @($edits[$relative] | Sort-Object Length -Descending | ForEach-Object { [regex]::Escape($_) })
      $updated = [regex]::Replace($text, ($keys -join '|'), [Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $replacementByOld[$match.Value]
      })
      $pending[$relative] = $utf8.GetBytes($updated)
      $hash = Get-OrganizationBytesHash $pending[$relative]
    }
    [ordered]@{ relative=$relative; final=if ($final.ContainsKey($relative)) { $final[$relative] } else { $relative }; sha256=$member.sha256; applied_sha256=$hash }
  })
  $manifest = [ordered]@{ schema_version=2; state='prepared'; members=$members; archive_name=$backup.archive_name; archive_sha256=$backup.archive_sha256; created_at=[DateTime]::UtcNow.ToString('o') }
  $prepared = Set-OrganizationManifest $manifestPath $manifest $oldManifest
  try {
    foreach ($item in $members) {
      $path = Resolve-OrganizationChild $root $item.relative
      if ((Get-OrganizationHash $path) -ne $item.sha256) { throw 'Source changed after backup.' }
      if ($pending.ContainsKey($item.relative)) { Set-OrganizationData $path $pending[$item.relative] $item.sha256 }
      if ($item.final -ne $item.relative) {
        $destination = Resolve-OrganizationChild $root $item.final
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
        [IO.File]::Move($path,$destination)
      }
    }
    foreach ($command in @($policy.validation_commands | Where-Object { $_ })) {
      $LASTEXITCODE = 0
      $null = Invoke-Expression ([string]$command)
      if ($LASTEXITCODE -ne 0) { throw 'Configured validation failed.' }
    }
    foreach ($item in $members) {
      $path = Resolve-OrganizationChild $root $item.final
      if ((Get-OrganizationHash $path) -ne $item.applied_sha256) { throw 'File changed after move.' }
    }
    $manifest.state = 'applied'
    $null = Set-OrganizationManifest $manifestPath $manifest $prepared
  } catch {
    $failure = $_
    try { $null = & (Join-Path $PSScriptRoot 'Restore-GitTrackedWorkspaceLayout.ps1') -ProjectRoot $root }
    catch { throw "Rollback incomplete. Preserve the move manifest and ZIP. $($_.Exception.Message)" }
    throw $failure
  }
  $record.backup='created'; $record.backup_sha256=$backup.archive_sha256; $record.moved=$moves.Count
}
if ($Apply) {
  [IO.File]::WriteAllText((Join-Path $project 'file-organization-iteration.json'), (($record | ConvertTo-Json -Depth 5) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
}
$record | ConvertTo-Json -Depth 5
