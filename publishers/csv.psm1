# csv.psm1 - the reference publisher (docs\publishing.md). Writes the rows of a load as CSV files. Small on purpose: copy it to write your own.
#
#   settings.path   the folder the files go to (required; a relative path is relative to the config file's folder)
#
#   <path>\<Table>\<Table>_<loadId>.csv    one file per table and load
#   <path>\<Table>\<Table>_latest.csv      only when the load is the complete content of the table (mode 'replace', a sweep): the same rows again
#
# UTF-8 without byte order mark, CRLF, a header line, RFC 4180 quoting, an empty field for NULL. Every file is written under a temporary name
# in its folder and renamed when it is complete, so a reader never sees half a file. The rows are streamed, never held in memory.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:Utf8 = [Text.UTF8Encoding]::new($false)

function Get-CsvFolder($Settings, [string]$ConfigDir) {
    $p = if ($Settings -is [System.Collections.IDictionary]) { [string]$Settings['path'] } else { '' }
    if ([string]::IsNullOrWhiteSpace($p)) { throw "setting 'path' is required: the folder the CSV files go to" }
    if ([IO.Path]::IsPathRooted($p) -or -not $ConfigDir) { return [IO.Path]::GetFullPath($p) }
    [IO.Path]::GetFullPath((Join-Path $ConfigDir $p))
}

function ConvertTo-CsvField($Value) {
    if ($null -eq $Value) { return '' }
    $t = if ($Value -is [IFormattable]) { $Value.ToString($null, $script:Inv) } else { [string]$Value }
    if ($t.IndexOfAny([char[]]@(',', '"', "`r", "`n")) -ge 0 -or $t.StartsWith(' ') -or $t.EndsWith(' ')) { return '"' + $t.Replace('"', '""') + '"' }
    $t
}

function Write-CsvTable($Table, [string]$File) {
    # one table of the load into $File, through a temporary file
    $tmp = Join-Path (Split-Path -Parent $File) ('.' + [IO.Path]::GetFileName($File) + '.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
    $writer = [IO.StreamWriter]::new($tmp, $false, $script:Utf8)
    $n = 0
    try {
        $writer.Write((@($Table.columns | ForEach-Object { ConvertTo-CsvField $_ }) -join ',') + "`r`n")
        if ($Table.WriteCsv) {
            # the engine's row writer (compiled, or PowerShell when it cannot compile): the same bytes as the loop below, many times faster on a large table
            $n = [long](& $Table.WriteCsv $writer)
        }
        else {
            # a context without WriteCsv (an older engine): the plain loop, which defines the format
            foreach ($row in (& $Table.GetRows)) {                         # forward-only: one row at a time
                $writer.Write((@($row.Values | ForEach-Object { ConvertTo-CsvField $_ }) -join ',') + "`r`n")
                $n++
            }
        }
        $writer.Dispose()
        [IO.File]::Move($tmp, $File, $true)
    }
    catch { try { $writer.Dispose() } catch { }; Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; throw }
    $n
}

function Test-MggPublisher {
    # Called once, before the first feed. ConfigDir is optional: a provider that declares it is given the config file's folder.
    param($Settings, [string]$ConfigDir)
    $folder = Get-CsvFolder $Settings $ConfigDir
    $null = New-Item -ItemType Directory -Force -Path $folder
}

function Publish-MggLoad {
    param($Context)
    $root = Get-CsvFolder $Context.settings $Context.configDir
    $total = 0
    foreach ($t in $Context.tables) {
        $dir = Join-Path $root $t.name
        $null = New-Item -ItemType Directory -Force -Path $dir
        $file = Join-Path $dir ('{0}_{1}.csv' -f $t.name, $Context.loadId)
        $n = Write-CsvTable $t $file
        if ($Context.mode -eq 'replace') {
            $latest = Join-Path $dir ($t.name + '_latest.csv')
            $tmp = Join-Path $dir ('.' + $t.name + '_latest.' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
            Copy-Item -LiteralPath $file -Destination $tmp
            [IO.File]::Move($tmp, $latest, $true)
        }
        $total += $n
    }
    @{ rows = $total }
}

Export-ModuleMember -Function 'Publish-MggLoad', 'Test-MggPublisher'
