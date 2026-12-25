param([string]$PythonPath)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$initializer = Join-Path $root 'scripts\Initialize-CodexUtf8Boundary.ps1'
$priorInput = [Console]::InputEncoding
$priorOutput = [Console]::OutputEncoding
$priorPipeline = $global:OutputEncoding
try {
    [Console]::InputEncoding = [Text.Encoding]::GetEncoding(936)
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding(936)
    $global:OutputEncoding = [Text.Encoding]::ASCII
    $result = & $initializer -PassThru
    if ($result.console_input_code_page -ne 65001 -or $result.console_output_code_page -ne 65001 -or $result.pipeline_output_code_page -ne 65001) {
        throw "UTF-8 boundary initialization failed: $($result | ConvertTo-Json -Compress)"
    }
    if ($result.scope -ne 'current-process' -or $result.durable_data_encoding -ne 'UTF-8-no-BOM') { throw 'UTF-8 boundary contract metadata is incomplete.' }

    # A UTF-8 code page can still emit a BOM when Windows PowerShell opens native stdin.
    [Console]::InputEncoding = [Text.UTF8Encoding]::new($true)
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($true)
    $global:OutputEncoding = [Text.UTF8Encoding]::new($true)
    & $initializer
    foreach ($encoding in @([Console]::InputEncoding, [Console]::OutputEncoding, $global:OutputEncoding)) {
        if ($encoding.CodePage -ne 65001 -or $encoding.GetPreamble().Length -ne 0) {
            throw 'A UTF-8 preamble survived initialization.'
        }
    }
    $again = & $initializer -PassThru
    if ($again.changed.Count -ne 0) { throw 'The UTF-8 initializer is not idempotent.' }
    if ($PythonPath) {
        $sample = '{"value":"' + (-join [char[]]@(0x4E2D, 0x6587, 0x03B1, 0x00B1, 0x03B2)) + '"}'
        $expected = [BitConverter]::ToString([Text.Encoding]::UTF8.GetBytes($sample)).Replace('-', '')
        $observed = $sample | & $PythonPath -I -B -X utf8 -c 'import json, sys; raw = sys.stdin.buffer.read().rstrip(); json.loads(raw.decode()); print(raw.hex())'
        if ($LASTEXITCODE -ne 0 -or $observed -ne $expected) { throw 'UTF-8 JSON changed at native stdin.' }
    }
    Write-Host 'Codex UTF-8 process-boundary test passed.'
}
finally {
    try { [Console]::InputEncoding = $priorInput } catch {}
    try { [Console]::OutputEncoding = $priorOutput } catch {}
    $global:OutputEncoding = $priorPipeline
}
