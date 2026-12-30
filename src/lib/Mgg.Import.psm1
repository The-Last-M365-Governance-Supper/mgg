# Mgg.Import.psm1 - landing rows that a script (not a collector) hands over, through the store contract only (DESIGN.md section 4b).
# Used by src\Import-MggRows.ps1. No SQL, no driver: every call is a function of the store contract, so it works with any store provider.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Modes = @{ Replace = 'sweep'; Append = 'delta'; Upsert = 'delta' }
$script:BatchSize = 500

function Get-MggImportFeedName([string]$Table) { 'import-' + ($Table.ToLowerInvariant() -replace '_', '-') }

function Open-MggImport {
    # Checks the request, registers the feed of the table (and the feed of its reject table), starts the load. Returns the context the other functions take.
    # Replace: a sweep, the load is the whole content; a failed run leaves the previous content. Append and Upsert: a delta feed (the first run is its baseline).
    # Upsert identity = -Key; Append identity = the column ImportKey that this module fills with a new GUID for every row.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][ValidateSet('Replace', 'Append', 'Upsert')][string]$Mode,
          [string[]]$Key, [int]$CadenceMinutes = 1440, [switch]$AllowEmpty)
    $Key = @($Key | Where-Object { $_ })
    if ($Table -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,52}$') { throw "Invalid table name '$Table': letters, digits and _, starting with a letter, at most 53 characters (the reject table is $Table_Reject)." }
    if ($Key.Count -gt 0 -and $Mode -ne 'Upsert') { throw "-Key is for -Mode Upsert only." }
    if ($Mode -eq 'Upsert') {
        if ($Key.Count -eq 0) { throw '-Mode Upsert needs -Key (the columns that identify a row).' }
        foreach ($k in $Key) { if ($k -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$') { throw "Invalid key column name '$k'." } }
        if (@($Key | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $Key.Count) { throw '-Key names a column twice.' }
    }
    $rejectTable = $Table + '_Reject'
    $feed = Get-MggImportFeedName $Table
    $shape = $script:Modes[$Mode]
    $existing = @(Get-MggFeed -Store $Store -Name $feed)
    if ($existing.Count -gt 0 -and [string]$existing[0].Shape -ne $shape) { throw "Table $Table was imported with a $($existing[0].Shape) feed; -Mode $Mode needs a $shape feed. Import it under another table name." }
    $identity = switch ($Mode) { 'Upsert' { @{ $Table = [string[]]$Key } } 'Append' { @{ $Table = [string[]]@('ImportKey') } } default { $null } }
    $reg = @{ Store = $Store; Name = $feed; Shape = $shape; Connector = 'import'; CadenceMinutes = $CadenceMinutes; Tables = @($Table); Description = "Rows of $Table imported by a script (Import-MggRows -Mode $Mode)." }
    if ($identity) { $reg['Identity'] = $identity }
    Register-MggFeed @reg
    Register-MggFeed -Store $Store -Name "$feed-reject" -Shape sweep -Connector import -CadenceMinutes $CadenceMinutes -Tables @($rejectTable) -Description "Rows of $Table that could not be stored, with the reason."
    $baseline = ($shape -eq 'delta' -and @((Get-MggFeedState -Store $Store -Feed $feed).Keys).Count -eq 0)
    $load = if ($baseline) { Start-MggLoad -Store $Store -Feed $feed -Baseline } else { Start-MggLoad -Store $Store -Feed $feed }
    $rejectLoad = Start-MggLoad -Store $Store -Feed "$feed-reject"
    @{ Store = $Store; Table = $Table; Mode = $Mode; Key = @($Key); Feed = $feed; RejectTable = $rejectTable; LoadId = [long]$load; RejectLoadId = [long]$rejectLoad
       Buffer = [System.Collections.Generic.List[object]]::new(); Written = 0; Rejected = 0; Seen = 0; Rejects = [System.Collections.Generic.List[object]]::new(); AllowEmpty = [bool]$AllowEmpty; Done = $false }
}

function Add-MggImportRow {
    # One object (or hashtable) of the pipeline. Its properties become columns as they come: values are landed as received, nothing is guessed from a name.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Context, [Parameter(Mandatory)][AllowNull()]$InputObject)
    $Context.Seen++
    $n = $Context.Seen
    try {
        if ($null -eq $InputObject -or ($InputObject -isnot [System.Collections.IDictionary] -and (Test-MggScalarValue $InputObject))) { throw 'the row is not an object with properties' }
        if ($InputObject -is [System.Collections.IDictionary]) { $row = [ordered]@{}; foreach ($e in $InputObject.GetEnumerator()) { $row[[string]$e.Key] = $e.Value } }
        else { $row = ConvertTo-MggRowFromObject $InputObject }
        if ($row.Count -eq 0) { throw 'the row has no property' }
        foreach ($k in @($row.Keys)) { if ([string]$k -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$') { throw "column name '$k' is not a plain name (letters, digits and _, starting with a letter, at most 61 characters)" } }
        if ($Context.Mode -eq 'Upsert') {
            foreach ($k in $Context.Key) {
                $hit = @($row.Keys | Where-Object { $_ -ieq $k })
                if ($hit.Count -eq 0 -or $null -eq $row[$hit[0]] -or [string]$row[$hit[0]] -eq '') { throw "the key column '$k' has no value" }
            }
        }
        if ($Context.Mode -eq 'Append') { $row['ImportKey'] = [guid]::NewGuid().ToString() }
    } catch { Add-MggImportReject $Context $n $_.Exception.Message $InputObject; return }
    $Context.Buffer.Add(@{ N = $n; Row = $row; Source = $InputObject })
    if ($Context.Buffer.Count -ge $script:BatchSize) { Send-MggImportBuffer $Context }
}

function Add-MggImportReject($Context, [long]$Number, [string]$Reason, $Source) {
    $Context.Rejected++
    $json = try { [string](ConvertTo-Json -InputObject $Source -Compress -Depth 4 -WarningAction SilentlyContinue) } catch { [string]$Source }
    if ($json.Length -gt 4000) { $json = $json.Substring(0, 4000) }
    $Context.Rejects.Add([ordered]@{ RowNumber = $Number; Reason = $(if ($Reason.Length -gt 500) { $Reason.Substring(0, 500) } else { $Reason }); RowJson = $json })
}

function Send-MggImportBuffer($Context) {
    # A batch is written in one transaction (the sink's own). If the store refuses it, the batch rolled back: every row is tried alone and the ones refused are rejected.
    if ($Context.Buffer.Count -eq 0) { return }
    $batch = @($Context.Buffer); $Context.Buffer.Clear()
    $rows = @($batch | ForEach-Object { $_.Row })
    try { $null = Write-MggRows -Store $Context.Store -Table $Context.Table -Rows $rows -LoadId $Context.LoadId; $Context.Written += $batch.Count; return }
    catch { if ($batch.Count -eq 1) { Add-MggImportReject $Context $batch[0].N $_.Exception.Message $batch[0].Source; return } }
    foreach ($b in $batch) {
        try { $null = Write-MggRows -Store $Context.Store -Table $Context.Table -Rows @($b.Row) -LoadId $Context.LoadId; $Context.Written++ }
        catch { Add-MggImportReject $Context $b.N $_.Exception.Message $b.Source }
    }
}

function Complete-MggImport {
    # Ends the run. Complete when at least one row was stored (and, unless -AllowEmpty, rows came); otherwise Failed, and the previous content stays.
    # -Failure: the run is abandoned (the text says why). Returns the counts.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Context, [string]$Failure)
    if ($Context.Done) { return }
    $Context.Done = $true
    $c = $Context; $store = $c.Store
    $status = 'Complete'; $err = $null
    try {
        if (-not $Failure) { Send-MggImportBuffer $c }
        if ($Failure) { $status = 'Failed'; $err = $Failure }
        elseif ($c.Seen -eq 0 -and -not $c.AllowEmpty) { $status = 'Failed'; $err = 'no row came in; the previous content is kept (-AllowEmpty accepts an empty input)' }
        elseif ($c.Seen -gt 0 -and $c.Written -eq 0) { $status = 'Failed'; $err = "none of the $($c.Seen) rows could be stored; the previous content is kept (see $($c.RejectTable))" }
        # the rejects of this run are the whole content of the reject table
        if ($c.Rejects.Count -gt 0) { $null = Write-MggRows -Store $store -Table $c.RejectTable -Rows @($c.Rejects) -LoadId $c.RejectLoadId }
        Complete-MggLoad -Store $store -LoadId $c.RejectLoadId -Status Complete
        if ($status -eq 'Complete') {
            if ($script:Modes[$c.Mode] -eq 'delta') { Complete-MggLoad -Store $store -LoadId $c.LoadId -Status Complete -State @{ importedUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") } }
            else { Complete-MggLoad -Store $store -LoadId $c.LoadId -Status Complete }
        } else { Complete-MggLoad -Store $store -LoadId $c.LoadId -Status Failed -Error $err }
        foreach ($f in $c.Feed, "$($c.Feed)-reject") { $null = Update-MggCurrentView -Store $store -Feed $f }
    } catch {
        try { Complete-MggLoad -Store $store -LoadId $c.LoadId -Status Failed -Error $_.Exception.Message } catch { }
        throw
    }
    [pscustomobject]@{ Table = $c.Table; Mode = $c.Mode; Feed = $c.Feed; Status = $status; Received = $c.Seen; Written = $(if ($status -eq 'Complete') { $c.Written } else { 0 }); Rejected = $c.Rejected
                       RejectTable = $c.RejectTable; LoadId = $c.LoadId; Error = $err }
}

Export-ModuleMember -Function Open-MggImport, Add-MggImportRow, Complete-MggImport
