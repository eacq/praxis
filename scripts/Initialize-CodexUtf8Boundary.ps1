[CmdletBinding()]
param([switch]$PassThru)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$changes = New-Object System.Collections.Generic.List[string]

# Windows PowerShell can prefix native stdin with a BOM even at code page 65001.
try {
    if ([Console]::InputEncoding.CodePage -ne 65001 -or [Console]::InputEncoding.GetPreamble().Length -gt 0) {
        [Console]::InputEncoding = $utf8
        $changes.Add('console-input')
    }
} catch {
}
try {
    if ([Console]::OutputEncoding.CodePage -ne 65001 -or [Console]::OutputEncoding.GetPreamble().Length -gt 0) {
        [Console]::OutputEncoding = $utf8
        $changes.Add('console-output')
    }
} catch {
}
if ($global:OutputEncoding.CodePage -ne 65001 -or $global:OutputEncoding.GetPreamble().Length -gt 0) {
    $global:OutputEncoding = $utf8
    $changes.Add('pipeline-output')
}

if ($PassThru) {
    $inputCodePage = $null
    $outputCodePage = $null
    try { $inputCodePage = [Console]::InputEncoding.CodePage } catch {}
    try { $outputCodePage = [Console]::OutputEncoding.CodePage } catch {}
    [pscustomobject]@{
        status = 'initialized'
        console_input_code_page = $inputCodePage
        console_output_code_page = $outputCodePage
        pipeline_output_code_page = $global:OutputEncoding.CodePage
        changed = @($changes)
        scope = 'current-process'
        durable_data_encoding = 'UTF-8-no-BOM'
        powershell_source_rule = 'ASCII-or-UTF-8-BOM-for-non-ASCII-on-Windows-PowerShell-5.1'
    }
}
