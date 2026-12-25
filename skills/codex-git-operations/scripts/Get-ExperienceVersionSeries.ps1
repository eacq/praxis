[CmdletBinding()]
param([Parameter(Mandatory)][string]$RepositoryRoot)
$ErrorActionPreference = 'Stop'
$path = Join-Path $RepositoryRoot 'config/experience-version-series.json'
# Repositories predating series retain their existing tag and documentation layout.
$name = ''
if (Test-Path -LiteralPath $path) {
    $record = Get-Content -LiteralPath $path -Encoding UTF8 -Raw | ConvertFrom-Json
    if ($record.schema_version -ne 1 -or $record.series -isnot [string] -or
        $record.series -cnotmatch '\A[a-z][a-z0-9]{0,31}\z' -or $record.series -in @('private','public')) {
        throw 'Invalid experience version series. Expected a short lower-case identifier.'
    }
    $name = $record.series
}
[pscustomobject]@{
    name = $name
    prefix = if ($name) { "$name-" } else { '' }
    heading = if ($name) { " [$name]" } else { '' }
}
