<#
.SYNOPSIS  Benchmark: joins over two or three <Table>_Current views on a text key (a user principal name), for all three view shapes.
           Not a test (nothing is checked, no exit code): it prints how long each query takes with each way of making them fast.
           Plain pwsh. Needs the SQLite driver in lib\sqlite.
READS:     src\lib\Mgg.Store.psm1, src\sql\schema.sql, the SQLite driver.
WRITES:    a synthetic store under a new folder of $env:TEMP (or -Dir), removed at the end unless -Keep.
Why it exists: on a large store, joining two _Current views (many current rows each, inside tables that also hold older loads) on a
text key ran for minutes: the planner used the _LoadId index of the inner table, so every outer row scanned the whole current load.
This script builds a store with that shape and measures the query with each variant, so the choice of the fix rests on numbers.

  pwsh -NoProfile -File tests\Bench-CurrentJoin.ps1                      about 70,000 current rows per table, 5 loads, all variants
  pwsh -NoProfile -File tests\Bench-CurrentJoin.ps1 -Rows 5000 -TimeoutSeconds 20     a quick look
  pwsh -NoProfile -File tests\Bench-CurrentJoin.ps1 -Variants baseline,key-index      only these

Variants (each runs on its own copy of the same database):
  baseline        the store as it is (no indexes besides the engine's own, no statistics)
  analyze         ANALYZE only
  key-first       index (key COLLATE NOCASE, _LoadId) on the join key of every table, no ANALYZE
  key-first+an    the same, then ANALYZE
  load-first      index (_LoadId, key COLLATE NOCASE), no ANALYZE
  load-first+an   the same, then ANALYZE
  view-plus       option b: the view rewritten so that the planner cannot use the _LoadId index (+t._LoadId), no index, no ANALYZE
  view-plus+an    the same, then ANALYZE
  materialised    option c: a table with the current rows of every landing table, indexed on the key (join runs over these)
  engine          what the product does: the indexes declared with Register-MggFeed -Indexes, built by Sync-MggIndexes (key, _LoadId, and for a visit
                  table _ItemKey), which also runs ANALYZE; the time of that call is the time to build the indexes
Query results are compared between variants (row counts must be equal), so a variant that is fast because it is wrong shows up.
#>
[CmdletBinding()]
param(
    [int]$Rows = 70000,                 # rows of the newest load of each table, before the churn (about 95% of them are current)
    [int]$Loads = 5,                    # loads per table; the older ones are what makes the table 4-5 times its current rows
    [int]$TimeoutSeconds = 120,         # a query that runs longer is interrupted and reported as a timeout
    [string[]]$Variants = @('baseline', 'analyze', 'key-first', 'key-first+an', 'load-first', 'load-first+an', 'view-plus', 'view-plus+an', 'materialised', 'engine'),
    [string]$Dir,
    [switch]$Keep,
    [switch]$Plans                      # also print EXPLAIN QUERY PLAN of the two-view join per shape and variant
)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$Variants = @(@($Variants) | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force
$inv = [Globalization.CultureInfo]::InvariantCulture
if (-not $Dir) { $Dir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-bench-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
$Dir = [IO.Path]::GetFullPath($Dir)
$null = New-Item -ItemType Directory -Force -Path $Dir

# A timer that interrupts the running statement (sqlite3_interrupt) after the timeout. C#, because a PowerShell script block cannot run on a timer thread.
if (-not ('MggBenchInterrupter' -as [type])) {
    Add-Type -ReferencedAssemblies (Join-Path $driver 'SQLitePCLRaw.core.dll'), (Join-Path ([Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()) 'netstandard.dll') -TypeDefinition @'
using System;
using System.Threading;
public sealed class MggBenchInterrupter : IDisposable {
    private readonly Timer _timer;
    public volatile bool Fired;
    public MggBenchInterrupter(SQLitePCL.sqlite3 handle, int milliseconds) {
        _timer = new Timer(delegate { Fired = true; SQLitePCL.raw.sqlite3_interrupt(handle); }, null, milliseconds, Timeout.Infinite);
    }
    public void Dispose() { _timer.Dispose(); }
}
'@
}

# ---------------------------------------------------------------- the synthetic store
# Three tables per shape (A, B, C). The key is a user principal name, in a different case in each table (User000042@Contoso.com,
# user000042@contoso.com, USER000042@CONTOSO.COM), so the join needs COLLATE NOCASE. B lacks every 10th user, C every 7th (a LEFT JOIN
# has something to keep); every load drops another 5% of the users (churn), so the older loads differ from the newest.
# The physical order of the rows is shuffled (multiplication by a prime), as an API returns them.
$shapes = @('sweep', 'visit', 'delta')
$letters = @('A', 'B', 'C')
$prefix = @{ sweep = 'Sw'; visit = 'Vi'; delta = 'De' }
$skipRule = @{ A = '0'; B = '(k % 10) = 0'; C = '(k % 7) = 0' }
$keyFormat = @{ A = 'User%06d@Contoso.com'; B = 'user%06d@contoso.com'; C = 'USER%06d@CONTOSO.COM' }
$dataCols = 'Id', 'Upn', 'DisplayName', 'Department', 'Company', 'Country', 'City', 'JobTitle', 'Created', 'Size'
function Tn([string]$Shape, [string]$L) { $prefix[$Shape] + '_' + $L }

function Q($Store, [string]$Sql, $P = @{}) { , @(Invoke-MggQuery -Store $Store -Sql $Sql -Parameters $P) }
function Run($Store, [string]$Sql, $P = @{}) { $null = Invoke-MggNonQuery -Store $Store -Sql $Sql -Parameters $P }

function New-BenchBase([string]$Path) {
    $s = Open-MggStore -Path $Path -DriverPath $driver
    $now = '2026-01-01T00:00:00Z'
    foreach ($shape in $shapes) {
        foreach ($l in $letters) {
            $feed = "bench-$shape-$($l.ToLowerInvariant())"; $table = Tn $shape $l
            if ($shape -eq 'delta') { Register-MggFeed -Store $s -Name $feed -Shape delta -Connector graph -CadenceMinutes 60 -Tables $table -Identity @{ $table = @('Id') } }
            elseif ($shape -eq 'visit') { Register-MggFeed -Store $s -Name $feed -Shape visit -Connector graph -CadenceMinutes 60 -Tables $table -KeysSql 'SELECT 1 AS ItemKey' }
            else { Register-MggFeed -Store $s -Name $feed -Shape sweep -Connector graph -CadenceMinutes 60 -Tables $table }
            $row = [ordered]@{ Id = 'seed'; Upn = 'seed@contoso.com'; DisplayName = 'seed'; Department = 'x'; Company = 'x'; Country = 'x'; City = 'x'; JobTitle = 'x'; Created = $now; Size = 1 }
            $skip = $skipRule[$l]
            $select = "printf('id-%08x', k), printf('$($keyFormat[$l])', k), printf('Display Name %d of Contoso', k), printf('Department %d', k % 20), 'Contoso Retail', printf('Country %d', k % 30), printf('City %d', k % 200), printf('Job title %d', k % 50), '2024-03-05T10:11:12Z', k"
            $insert = "INSERT INTO `"$table`" (_LoadId, _ItemKey, _CollectedUtc, " + (($dataCols | ForEach-Object { '"' + $_ + '"' }) -join ', ') + ') ' +
                      'WITH RECURSIVE n(j) AS (SELECT 1 UNION ALL SELECT j + 1 FROM n WHERE j < @n) ' +
                      "SELECT @load, $(if ($shape -eq 'visit') { "printf('$($keyFormat[$l])', k)" } else { 'NULL' }), @utc, $select FROM (SELECT ((j * 7919) % @n) + 1 AS k FROM n) WHERE NOT ($skip) AND ((k + @load) % 20) <> 0 "
            if ($shape -eq 'delta') { $insert += 'AND (@load = 1 OR ((k + @load) % 10) <> 0)' }        # a later delta load changes 90% of the identities
            if ($shape -eq 'visit') { $insert += 'AND (@load <= 4 OR (k % 5) <> 0)' }                   # the items with k % 5 = 0 were last visited in load 4
            for ($load = 1; $load -le $Loads; $load++) {
                $id = Start-MggLoad -Store $s -Feed $feed -Baseline:($shape -eq 'delta' -and $load -eq 1)
                if ($load -eq 1) {
                    # the sink makes the table, its columns and its _Current view; the seed row is removed again
                    if ($shape -eq 'visit') { $null = Write-MggRows -Store $s -Table $table -Rows @($row) -LoadId $id -ItemKey 'seed@contoso.com' }
                    else { $null = Write-MggRows -Store $s -Table $table -Rows @($row) -LoadId $id }
                    Run $s "DELETE FROM `"$table`""
                }
                Use-MggTransaction -Store $s -Script { Run $s $insert @{ load = $id; utc = $now; n = $Rows } }
                Complete-MggLoad -Store $s -LoadId $id -Status Complete
            }
            if ($shape -eq 'visit') {
                # every item that has rows; the last successful load is the newest load that wrote a row of the item
                $itemSql = "INSERT INTO VisitItem (Feed, ItemKey, Status, Attempts, DueUtc, Present, FirstSeenUtc, LastSuccessUtc, LastLoadId) " +
                           "SELECT @feed, _ItemKey, 'Done', 0, '2099-01-01T00:00:00Z', 1, @now, @now, MAX(_LoadId) FROM `"$table`" GROUP BY _ItemKey"
                Run $s $itemSql @{ feed = $feed; now = $now }
            }
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }
    }
    $null = Q $s 'PRAGMA wal_checkpoint(TRUNCATE)'
    Close-MggStore $s
}

# ---------------------------------------------------------------- variants
function Get-MggBenchViewSql($Store, [string]$Table, [bool]$Plus) {
    # the engine's own definition of <Table>_Current, optionally with the _LoadId comparison made opaque to the planner (option b)
    $f = @(Q $Store 'SELECT t.Feed, f.Shape, f.Identity FROM FeedTable t JOIN Feed f ON f.Name = t.Feed WHERE t.TableName = @t' @{ t = $Table })[0][0]
    $cols = @(Q $Store 'SELECT name FROM pragma_table_info(@t) ORDER BY cid' @{ t = $Table })[0] | ForEach-Object { [string]$_.name }
    $idc = $null; if ($f.Shape -eq 'delta') { $idc = @('Id') }
    $sql = Get-MggCurrentViewSql -Table $Table -Feed ([string]$f.Feed) -Shape ([string]$f.Shape) -Columns $cols -Identity $idc
    if ($Plus) {
        $sql = $sql.Replace('t."_LoadId" = (SELECT', '+t."_LoadId" = (SELECT').Replace('AND v.LastLoadId = t."_LoadId"', 'AND v.LastLoadId = +t."_LoadId"')
    }
    $sql
}

function Add-KeyIndexes($Store, [string]$Order) {
    foreach ($shape in $shapes) { foreach ($l in $letters) {
        $t = Tn $shape $l
        $cols = if ($Order -eq 'key-first') { '"Upn" COLLATE NOCASE, "_LoadId"' } else { '"_LoadId", "Upn" COLLATE NOCASE' }
        Run $Store "CREATE INDEX `"IX_${t}_Key_Upn`" ON `"$t`" ($cols)"
    } }
}

function Apply-Variant($Store, [string]$Name) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $note = ''
    switch -Regex ($Name) {
        '^baseline$' { }
        '^analyze$' { Run $Store 'ANALYZE' }
        '^(key-first|load-first)(\+an)?$' { Add-KeyIndexes $Store $Matches[1]; if ($Matches[2]) { $sw.Stop(); $ix = $sw.Elapsed.TotalSeconds; $sw.Start(); Run $Store 'ANALYZE'; $note = ('indexes {0:N1}s, ANALYZE {1:N1}s' -f $ix, ($sw.Elapsed.TotalSeconds - $ix)) } }
        '^view-plus(\+an)?$' {
            foreach ($shape in $shapes) { foreach ($l in $letters) {
                $t = Tn $shape $l
                Run $Store (Get-MggBenchViewSql $Store $t $true)
            } }
            if ($Matches[1]) { Run $Store 'ANALYZE' }
        }
        '^engine$' {
            foreach ($shape in $shapes) { foreach ($l in $letters) {
                $t = Tn $shape $l; $feed = "bench-$shape-$($l.ToLowerInvariant())"
                $reg = @{ Store = $Store; Name = $feed; Shape = $shape; Connector = 'graph'; CadenceMinutes = 60; Tables = @($t); Indexes = @(@{ Table = $t; Columns = @('Upn') }) }
                if ($shape -eq 'delta') { $reg['Identity'] = @{ $t = @('Id') } } elseif ($shape -eq 'visit') { $reg['KeysSql'] = 'SELECT 1 AS ItemKey' }
                Register-MggFeed @reg
            } }
            $sw.Restart()
            $made = @(Sync-MggIndexes -Store $Store)
            $note = "$($made.Count) indexes built and analysed"
        }
        '^materialised$' {
            foreach ($shape in $shapes) { foreach ($l in $letters) {
                $t = Tn $shape $l
                Run $Store "CREATE TABLE `"${t}_Cur`" AS SELECT * FROM `"${t}_Current`""
                Run $Store "CREATE INDEX `"IX_${t}_Cur_Upn`" ON `"${t}_Cur`" (`"Upn`" COLLATE NOCASE)"
            } }
        }
        default { throw "unknown variant '$Name'" }
    }
    $sw.Stop()
    [pscustomobject]@{ Seconds = $sw.Elapsed.TotalSeconds; Note = $note }
}

# ---------------------------------------------------------------- queries
function New-BenchQueries([string]$Shape, [string]$Suffix) {
    $a = (Tn $Shape 'A') + $Suffix; $b = (Tn $Shape 'B') + $Suffix; $c = (Tn $Shape 'C') + $Suffix
    [ordered]@{
        'join'      = "SELECT a.Upn, a.Department, b.Department AS DeptB FROM $a a JOIN $b b ON b.Upn = a.Upn COLLATE NOCASE"
        'left join' = "SELECT a.Upn, a.Department, b.Department AS DeptB FROM $a a LEFT JOIN $b b ON b.Upn = a.Upn COLLATE NOCASE"
        'three'     = "SELECT a.Upn, b.Department, c.Country FROM $a a JOIN $b b ON b.Upn = a.Upn COLLATE NOCASE JOIN $c c ON c.Upn = a.Upn COLLATE NOCASE"
        'scan'      = "SELECT a.Upn, a.Department FROM $a a"
        'group by'  = "SELECT a.Department, COUNT(*) AS N, COUNT(b.Upn) AS Matched FROM $a a LEFT JOIN $b b ON b.Upn = a.Upn COLLATE NOCASE GROUP BY a.Department"
    }
}

function Measure-Query($Store, [string]$Sql) {
    # seconds and rows; $null seconds = interrupted at the timeout. The rows are read and counted, not kept.
    $cmd = $Store.Connection.CreateCommand(); $cmd.CommandText = $Sql
    $timer = [MggBenchInterrupter]::new($Store.Connection.Handle, $TimeoutSeconds * 1000)
    $sw = [Diagnostics.Stopwatch]::StartNew(); $n = 0; $sum = 0L
    try {
        $r = $cmd.ExecuteReader()
        try { while ($r.Read()) { $n++; if ($r.FieldCount -gt 1 -and $r.GetFieldType(1) -eq [long]) { $sum += $r.GetInt64(1) } } } finally { $r.Dispose() }
        $sw.Stop()
        return [pscustomobject]@{ Seconds = $sw.Elapsed.TotalSeconds; Rows = $n; Timeout = $false }
    } catch {
        $sw.Stop()
        if ($timer.Fired) { return [pscustomobject]@{ Seconds = $null; Rows = $n; Timeout = $true } }
        throw
    } finally { $timer.Dispose(); $cmd.Dispose() }
}

function Format-Seconds($R) { if ($R.Timeout) { ">$TimeoutSeconds (timeout)" } else { '{0:N2}' -f $R.Seconds } }

# ---------------------------------------------------------------- main
$results = [System.Collections.Generic.List[object]]::new()
$base = Join-Path $Dir 'base.db'
try {
    Write-Host "Bench-CurrentJoin: $Rows rows per newest load, $Loads loads per table, timeout $TimeoutSeconds s, folder $Dir"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    New-BenchBase $base
    Write-Host ('built the synthetic store in {0:N0} s, {1:N1} MB' -f $sw.Elapsed.TotalSeconds, ((Get-Item $base).Length / 1MB))
    $s = Open-MggStore -Path $base -DriverPath $driver
    foreach ($shape in $shapes) { foreach ($l in $letters) {
        $t = Tn $shape $l
        $all = Q $s "SELECT COUNT(*) AS n FROM `"$t`""; $cur = Q $s "SELECT COUNT(*) AS n FROM `"${t}_Current`""
        Write-Host ('  {0,-6} rows in table {1,8:N0}   current {2,8:N0}   ({3:N1}x)' -f $t, $all[0][0].n, $cur[0][0].n, ($all[0][0].n / [math]::Max(1, $cur[0][0].n)))
    } }
    Close-MggStore $s
    $baseSize = (Get-Item $base).Length

    foreach ($v in $Variants) {
        $file = Join-Path $Dir ("v-" + ($v -replace '[^A-Za-z0-9]', '_') + '.db')
        Copy-Item -LiteralPath $base -Destination $file
        $s = Open-MggStore -Path $file -DriverPath $driver
        $applied = Apply-Variant $s $v
        $null = Q $s 'PRAGMA wal_checkpoint(TRUNCATE)'
        $suffix = if ($v -eq 'materialised') { '_Cur' } else { '_Current' }
        Write-Host ''
        Write-Host ("== {0}: set up in {1:N1} s{2}" -f $v, $applied.Seconds, $(if ($applied.Note) { " ($($applied.Note))" } else { '' }))
        foreach ($shape in $shapes) {
            $q = New-BenchQueries $shape $suffix
            if ($Plans) {
                Write-Host "   plan ($shape, join):"
                foreach ($p in @(Q $s ('EXPLAIN QUERY PLAN ' + $q['join']))[0]) { Write-Host ('     ' + $p.detail) }
            }
            foreach ($name in $q.Keys) {
                $r = Measure-Query $s $q[$name]
                Write-Host ('   {0,-6} {1,-10} {2,22} s   {3,8:N0} rows' -f $shape, $name, (Format-Seconds $r), $r.Rows)
                $results.Add([pscustomobject]@{ Variant = $v; Shape = $shape; Query = $name; Seconds = $r.Seconds; Timeout = $r.Timeout; Rows = $r.Rows })
            }
        }
        Close-MggStore $s
        Write-Host ('   database {0:N1} MB (before {1:N1} MB)' -f ((Get-Item $file).Length / 1MB), ($baseSize / 1MB))
        $results.Add([pscustomobject]@{ Variant = $v; Shape = '-'; Query = 'size'; Seconds = $applied.Seconds; Timeout = $false; Rows = (Get-Item $file).Length })
    }

    # the answers must not depend on the variant
    Write-Host ''
    $bad = 0
    foreach ($g in @($results | Where-Object { $_.Query -ne 'size' -and -not $_.Timeout } | Group-Object Shape, Query)) {
        if (@($g.Group | ForEach-Object { $_.Rows } | Select-Object -Unique).Count -gt 1) { $bad++; Write-Host "ROW COUNTS DIFFER for $($g.Name): $(($g.Group | ForEach-Object { "$($_.Variant)=$($_.Rows)" }) -join ', ')" }
    }
    if ($bad -eq 0) { Write-Host 'Row counts agree between all variants that finished.' }

    Write-Host ''
    Write-Host 'Seconds per query (T = timeout):'
    $names = @($results | Where-Object { $_.Query -ne 'size' } | ForEach-Object { "$($_.Shape) $($_.Query)" } | Select-Object -Unique)
    Write-Host (('{0,-14}' -f 'variant') + (($names | ForEach-Object { '{0,16}' -f $_ }) -join ''))
    foreach ($v in $Variants) {
        $line = '{0,-14}' -f $v
        foreach ($n in $names) {
            $r = @($results | Where-Object { $_.Variant -eq $v -and "$($_.Shape) $($_.Query)" -eq $n })[0]
            $line += '{0,16}' -f $(if (-not $r) { '' } elseif ($r.Timeout) { "T>$TimeoutSeconds" } else { '{0:N2}' -f $r.Seconds })
        }
        Write-Host $line
    }
}
finally {
    if (-not $Keep) { Remove-Item -LiteralPath $Dir -Recurse -Force -ErrorAction SilentlyContinue }
    else { Write-Host "kept: $Dir" }
}
