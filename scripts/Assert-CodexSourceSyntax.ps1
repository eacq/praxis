# Call after resolving the repository boundary and checking UTF-8.
function Assert-CodexSourceSyntax([string]$FullPath, [string]$Relative) {
    switch -Regex ($FullPath) {
        '\.(ps1|psm1|psd1)$' {
            $tokens = $null
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseFile($FullPath, [ref]$tokens, [ref]$errors)
            if ($errors) { throw "PowerShell syntax errors in $Relative. $($errors | Out-String)" }
            return
        }
        '\.py$' {
            # Compile the source without importing it or writing bytecode.
            $language = 'Python'
            $tool = 'python'
            $arguments = @('-I','-B','-X','utf8','-c',"import pathlib,sys; p=pathlib.Path(sys.argv[1]); compile(p.read_bytes(),str(p),'exec')")
        }
        '\.(js|mjs|cjs)$' {
            $language = 'Node'
            $tool = 'node'
            $arguments = @('--check')
        }
        '\.json$' {
            $language = 'JSON'
            $tool = 'python'
            $arguments = @('-I','-B','-X','utf8','-c',"import json,sys; json.load(open(sys.argv[1],encoding='utf-8-sig'))")
        }
        default { return }
    }
    try {
        $detail = & $tool @arguments $FullPath 2>&1
    } catch {
        # PowerShell 5.1 can raise on native stderr before setting the exit code.
        if ($_.FullyQualifiedErrorId -notmatch '^NativeCommand(Error|ExitException)') { throw }
        throw "$language syntax errors in $Relative. $($_.Exception.Message)"
    }
    if ($LASTEXITCODE -ne 0) { throw "$language syntax errors in $Relative. $($detail | Out-String)" }
}

# Use one isolated interpreter per inventory. Match the response to every request.
function Get-CodexPythonSourceReview([string]$Root, [string[]]$Paths) {
    $results = @{}
    if (-not $Paths.Count) { return $results }
    $helper = Join-Path $PSScriptRoot 'inspect_python_sources.py'
    $payload = ConvertTo-Json -InputObject @($Paths) -Compress
    $oldEncoding = $OutputEncoding
    try {
        $OutputEncoding = [Text.UTF8Encoding]::new($false)
        $raw = $payload | & python -I -B -X utf8 $helper $Root
        if ($LASTEXITCODE -ne 0 -or -not $raw) { throw 'Python source inspection did not complete.' }
    } finally { $OutputEncoding = $oldEncoding }
    foreach ($item in (ConvertFrom-Json -InputObject $raw)) {
        if (-not $item.path -or $results.ContainsKey($item.path) -or $item.syntax.status -notin @('passed','failed')) {
            throw 'Malformed Python source review result.'
        }
        $results[$item.path] = $item
    }
    if ($results.Count -ne $Paths.Count) { throw 'Incomplete Python source inspection.' }
    foreach ($key in $Paths) {
        if ($results[$key].path -cne $key) { throw "Python source review returned a different path: $key" }
    }
    return $results
}

# Inspect parsed commands and calls, so an example in a string does not act as a write.
function Get-CodexPowerShellSourceReview([string]$FullPath) {
    $FullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FullPath)
    $tokens = $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile($FullPath, [ref]$tokens, [ref]$errors)
    $effects = [Collections.Generic.HashSet[string]]::new()
    $nodes = $ast.FindAll({ param($n)
        $n -is [Management.Automation.Language.CommandAst] -or
        $n -is [Management.Automation.Language.InvokeMemberExpressionAst] -or
        $n -is [Management.Automation.Language.FileRedirectionAst]
    }, $true)
    foreach ($node in $nodes) {
        if ($node -is [Management.Automation.Language.CommandAst]) {
            $command = ([string]$node.GetCommandName() -split '[\\/]')[-1] -replace '\.exe$',''
            # The local feedback commands persist reports even when the caller only
            # rethrows an exception. Accept literals and a direct Join-Path invocation.
            $callee = $command
            if (-not $callee -and $node.CommandElements[0] -is [Management.Automation.Language.ParenExpressionAst]) {
                $pipeline = $node.CommandElements[0].Pipeline
                if ($pipeline -is [Management.Automation.Language.PipelineAst] -and $pipeline.PipelineElements.Count -eq 1) {
                    $part = $pipeline.PipelineElements[0]
                    if ($part -is [Management.Automation.Language.CommandAst] -and $part.GetCommandName() -eq 'Join-Path' -and
                        $part.CommandElements[-1] -is [Management.Automation.Language.StringConstantExpressionAst]) {
                        $callee = ($part.CommandElements[-1].Value -split '[\\/]')[-1]
                    }
                }
            }
            # A command variable is an executable only here, at an invocation site.
            # Do not infer a process from a quoted example or path assignment.
            $invokedPython = $node.InvocationOperator -eq [Management.Automation.Language.TokenKind]::Ampersand -and
                $node.CommandElements[0] -is [Management.Automation.Language.VariableExpressionAst] -and
                $node.CommandElements[0].VariablePath.UserPath -in 'python','pythonExe','pythonPath','pythonExecutable'
            if ($invokedPython -or $command -eq 'Assert-OrganizationUntracked') {
                [void]$effects.Add('external-or-process')
            }
            if ($invokedPython -or $command -in 'python','python3') {
                $forwardsRemoval = $false
                foreach ($arg in $node.CommandElements) {
                    if ($arg -is [Management.Automation.Language.StringConstantExpressionAst] -and $arg.Value -ceq '--delete-local') {
                        $forwardsRemoval = $true
                    }
                    if ($arg -isnot [Management.Automation.Language.VariableExpressionAst] -or -not $arg.Splatted) { continue }
                    $name = $arg.VariablePath.UserPath
                    $assignments = $ast.FindAll({ param($n)
                        $n -is [Management.Automation.Language.AssignmentStatementAst] -and
                        $n.Left -is [Management.Automation.Language.VariableExpressionAst] -and
                        $n.Left.VariablePath.UserPath -eq $name -and $n.Extent.StartOffset -lt $node.Extent.StartOffset
                    }, $true)
                    foreach ($assignment in $assignments) {
                        if ($assignment.Right.Find({ param($argNode)
                            $argNode -is [Management.Automation.Language.StringConstantExpressionAst] -and
                            $argNode.Value -ceq '--delete-local'
                        }, $true)) { $forwardsRemoval = $true }
                    }
                }
                if ($forwardsRemoval) {
                    [void]$effects.Add('filesystem-write')
                    [void]$effects.Add('installation-or-destructive-intent')
                }
            }
            if ($callee -in 'Register-TaskFailure.ps1','New-ErrorFeedbackReport.ps1') {
                [void]$effects.Add('filesystem-write')
            }
            if ($command -in 'New-Item','Set-Content','Add-Content','Clear-Content','Out-File','Export-Csv','Export-Clixml','Copy-Item','Move-Item','Remove-Item','Rename-Item') {
                [void]$effects.Add('filesystem-write')
            }
            if ($command -in 'Remove-Item','Move-Item','Rename-Item','Copy-Item','Clear-Content','winget','pip','npm') {
                [void]$effects.Add('installation-or-destructive-intent')
            }
            if ($command -in 'Invoke-WebRequest','Invoke-RestMethod','Start-Process','git','node','python','python3','pwsh','powershell','dotnet','winget','pip','npm') {
                [void]$effects.Add('external-or-process')
            }
        } elseif ($node -is [Management.Automation.Language.FileRedirectionAst]) {
            if ($node.Location.Extent.Text -ne '$null') { [void]$effects.Add('filesystem-write') }
        } elseif ($node.Static) {
            if ($node.Expression -isnot [Management.Automation.Language.TypeExpressionAst] -or
                $node.Member -isnot [Management.Automation.Language.StringConstantExpressionAst]) { continue }
            $type = $node.Expression.TypeName.FullName
            $method = $node.Member.Value
            if ($type -match '^(System\.)?IO\.(File|Directory|FileStream|StreamWriter)$') {
                if ($method -match '^(WriteAll|AppendAll|AppendText|Create|Delete|Move|Copy|Replace|OpenWrite)' -or
                    ($method -in 'Open','new' -and $node.Extent.Text -match '(Write|Append|Truncate|Create|DeleteOnClose|StreamWriter)')) {
                    [void]$effects.Add('filesystem-write')
                }
                if ($method -in 'Delete','Move','Replace') { [void]$effects.Add('installation-or-destructive-intent') }
            }
            if ($type -match '^(System\.)?Diagnostics\.Process$' -and $method -eq 'Start') {
                [void]$effects.Add('external-or-process')
            }
        }
    }
    return @{
        syntax = [ordered]@{status=if ($errors.Count) {'failed'} else {'passed'};error_count=$errors.Count;errors=@($errors | ForEach-Object Message)}
        effects = @($effects | Sort-Object)
    }
}

# Review direct calls to the local browser transfer adapter without running JavaScript.
function Get-CodexBrowserTransferEffects([string]$Source) {
    if ($Source -notmatch '(?m)^\s*import\s*\{[^}]*\}\s*from\s*["''][^"'']*/pdf-utils\.mjs["'']') { return }
    $prefix = '(?m)^\s*(?:(?:const|let|var)\s+\w+\s*=\s*|return\s+)?await\s+'
    if ($Source -cmatch ($prefix + '(fetchToBuffer|fetchAnyToFile|streamToDisk)\s*\(')) { 'external-or-process' }
    if ($Source -cmatch ($prefix + '(fetchAnyToFile|streamToDisk)\s*\(')) { 'filesystem-write' }
}
