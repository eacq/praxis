[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$CodexHome = (Join-Path $HOME '.codex'),
    [ValidateSet('Junction', 'Copy')]
    [string]$Mode = 'Junction'
)

$ErrorActionPreference = 'Stop'
$layout = & (Join-Path $PSScriptRoot 'Get-GlobalSkillInterface.ps1') -CodexHome $CodexHome
$targetRoot = $layout.interface_root
if ($layout.kind -eq 'source-junction' -and $Mode -ne 'Junction') {
    throw 'A source junction already supplies these skills. Do not create duplicate copies.'
}

function Remove-JunctionInterface {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$ExpectedRoot
    )
    $resolvedRoot = (Resolve-Path -LiteralPath $ExpectedRoot).Path.TrimEnd('\')
    $resolvedPath = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
    if (-not $resolvedPath.StartsWith($resolvedRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove global skill interface outside target root: $resolvedPath"
    }
    $item = Get-Item -LiteralPath $resolvedPath -Force
    if ($item.LinkType -ne 'Junction') {
        throw "Refusing to remove non-junction stale skill interface: $resolvedPath"
    }
    [System.IO.Directory]::Delete($resolvedPath, $false)
}

if ($layout.kind -eq 'source-junction') {
    Write-Host 'Using the existing .agents\skills junction. No per-owner links are needed.'
} else {
    $sourceSkillDirectories = @($layout.owners)
    $sourceSkillNames = @($sourceSkillDirectories | ForEach-Object { $_.Name })
    if (Test-Path -LiteralPath $targetRoot) {
        Get-ChildItem -LiteralPath $targetRoot -Directory -Force | ForEach-Object {
            if ($sourceSkillNames -notcontains $_.Name -and $_.LinkType -eq 'Junction' -and
                $PSCmdlet.ShouldProcess($_.FullName, 'Remove retired owner junction')) {
                Remove-JunctionInterface -Path $_.FullName -ExpectedRoot $targetRoot
                Write-Host "Removed retired global skill interface $($_.Name)"
            }
        }
    } elseif ($PSCmdlet.ShouldProcess($targetRoot, 'Create skill directory')) {
        New-Item -ItemType Directory -Force -Path $targetRoot | Out-Null
    }

    $sourceSkillDirectories | ForEach-Object {
        $source = (Resolve-Path -LiteralPath $_.FullName).Path
        $target = Join-Path $targetRoot $_.Name
        if ($PSCmdlet.ShouldProcess($target, "Install skill from $source using $Mode mode")) {
            $alreadyLinked = $false
            if (Test-Path -LiteralPath $target) {
                $existing = Get-Item -LiteralPath $target -Force
                $existingTarget = if ($existing.LinkType -eq 'Junction') { [string]$existing.Target } else { '' }
                if ($Mode -eq 'Junction' -and $existing.LinkType -eq 'Junction' -and $existingTarget.TrimEnd('\') -ieq $source.TrimEnd('\')) {
                    Write-Host "Linked $($_.Name) -> $source"
                    $alreadyLinked = $true
                } else {
                    if ($existing.LinkType -ne 'Junction') {
                        throw "Refusing to replace a user directory or unrelated link: $target"
                    }
                    Remove-JunctionInterface -Path $target -ExpectedRoot $targetRoot
                }
            }
            if (-not $alreadyLinked) {
                if ($Mode -eq 'Junction') {
                    New-Item -ItemType Junction -Path $target -Target $source | Out-Null
                    Write-Host "Linked $($_.Name) -> $source"
                } else {
                    Copy-Item -LiteralPath $source -Destination $target -Recurse
                    Write-Host "Copied $($_.Name)"
                }
            }
        }
    }
}

$guidanceSource = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\config\global-AGENTS.md')).Path
$guidanceTarget = Join-Path $CodexHome 'AGENTS.md'
if ($PSCmdlet.ShouldProcess($guidanceTarget, "Link global project lifecycle guidance to $guidanceSource")) {
    $createGuidanceLink = $true
    if (Test-Path -LiteralPath $guidanceTarget) {
        $existingGuidance = Get-Item -LiteralPath $guidanceTarget -Force
        $existingGuidanceTarget = if ($existingGuidance.LinkType -eq 'SymbolicLink') { [string]$existingGuidance.Target } else { '' }
        if ($existingGuidance.LinkType -eq 'SymbolicLink' -and $existingGuidanceTarget.TrimEnd('\') -ieq $guidanceSource.TrimEnd('\')) {
            $createGuidanceLink = $false
        } elseif (-not $existingGuidance.LinkType) {
            $existingContent = if ($existingGuidance.Length -gt 0) {
                Get-Content -LiteralPath $guidanceTarget -Raw -Encoding UTF8
            } else {
                ''
            }
            $isManagedGuidance = $existingContent.StartsWith('<!-- managed-source:') -and $existingContent.Contains('\config\global-AGENTS.md -->')
            if ($existingGuidance.Length -eq 0 -or $isManagedGuidance) {
                Remove-Item -LiteralPath $guidanceTarget -Force
            } else {
                throw "Refusing to replace non-empty user global guidance: $guidanceTarget"
            }
        } else {
            throw "Refusing to replace non-empty or unrelated global guidance: $guidanceTarget"
        }
    }
    if ($createGuidanceLink) {
        try {
            New-Item -ItemType SymbolicLink -Path $guidanceTarget -Target $guidanceSource -ErrorAction Stop | Out-Null
        } catch [System.UnauthorizedAccessException] {
            Copy-Item -LiteralPath $guidanceSource -Destination $guidanceTarget
            Write-Warning 'File symbolic links require unavailable privileges; installed a managed global-guidance interface copy instead.'
        }
    }
    Write-Host "Installed global guidance interface -> $guidanceSource"
}

if ($WhatIfPreference) {
    Write-Host 'Preview only. No skill links or global guidance were changed.'
    return
}
& (Join-Path $PSScriptRoot 'validate-global-install.ps1') -CodexHome $CodexHome
if (-not $?) { throw 'Global skill installation validation failed.' }
Write-Host "Global skill interfaces verified ($($layout.kind)). Reload Codex after any approved changes."
