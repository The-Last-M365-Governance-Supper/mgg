<#
.SYNOPSIS  Benchmark: how long does the findings update (Update-MggFindingHistory, docs\reports.md, "The findings loop") take on a large synthetic store?
           Builds a store with ten packs of -PerPack findings each (default 30,000, so 300,000 in all) as views over data tables, then times: the first update of every pack (everything is new),
           an update after a data state in which 5 percent of the findings went, 5 percent are new and 5 percent changed their text, an update on the same data again (changes nothing),
           and a read of Mgg_FindingState for one pack. Prints seconds, and exits 1 when the first update of a pack takes more than -MaxSecondsPerPack (default 30).
           NOT part of the default suite (tools\Invoke-MggTests.ps1 runs Test-*.ps1 only).
READS:  src\lib\*.psm1, src\sql\schema.sql, the SQLite driver in lib\sqlite.   WRITES: one store under $env:TEMP (removed at the end unless -Keep). Invented data only.
.EXAMPLE
pwsh -NoProfile -File tests\Bench-FindingLoop.ps1
pwsh -NoProfile -File tests\Bench-FindingLoop.ps1 -PerPack 5000
#>
[CmdletBinding()]
param([int]$PerPack = 30000, [int]$Packs = 10, [double]$MaxSecondsPerPack = 30, [string]$DriverPath, [switch]$Keep)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll'))) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$inv = [Globalization.CultureInfo]::InvariantCulture
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-floop-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'
function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
$now = [datetime]::UtcNow
$bad = 0
try {
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    $names = 1..$Packs | ForEach-Object { 'B{0:D2}' -f $_ }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        Register-MggFeed -Store $s -Name 'bench-feed' -Shape sweep -Connector graph -CadenceMinutes 100000 -Tables @($names | ForEach-Object { "${_}_Data" })
        $pos = 0
        foreach ($n in $names) {
            $pos++; $pack = $n.ToLowerInvariant()
            $null = Invoke-MggNonQuery -Store $s -Sql "CREATE TABLE ${n}_Data (K TEXT NOT NULL, Rule TEXT NOT NULL, Name TEXT, Gen INTEGER NOT NULL DEFAULT 0, Gone INTEGER NOT NULL DEFAULT 0)"
            $null = Invoke-MggNonQuery -Store $s -Sql "WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM c WHERE i < $PerPack) INSERT INTO ${n}_Data (K, Rule, Name) SELECT lower(hex(randomblob(8))) || '-' || i, 'RULE' || (i % 12), 'Object ' || i FROM c"
            $null = Invoke-MggNonQuery -Store $s -Sql "CREATE INDEX IX_${n}_Data ON ${n}_Data (K)"
            $null = Invoke-MggNonQuery -Store $s -Sql "CREATE VIEW ${n}_ActionAll AS SELECT '$pack' AS Pack, Rule AS Rule, 2 AS Priority, 'Object' AS ObjectType, K AS ObjectKey, Name AS ObjectName, 'Finding of ' || Rule || ' version ' || Gen AS Detail, 'Do something about ' || Name AS WhatToDo FROM ${n}_Data WHERE Gone = 0"
            $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO FeedTable (Feed, TableName, CreatedUtc) VALUES ('bench-feed', '${n}_Data', '$(Iso $now)')"
            $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO KeptResult (Name, Report, Position, Landing) VALUES ('${n}_ActionAll', '$pack', 1, '$($n.ToLowerInvariant())_data')"
        }
        $id = Start-MggLoad -Store $s -Feed 'bench-feed' -NowUtc $now.AddHours(-3); Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $now.AddHours(-3).AddMinutes(1)
        $r = Update-MggFindingViews -Store $s
    } finally { Close-MggStore -Store $s }
    Write-Host ("built {0} packs of {1:N0} findings ({2:N0} in all), followed: {3}, in {4:N1} s" -f $Packs, $PerPack, ($Packs * $PerPack), @($r.Packs).Count, $sw.Elapsed.TotalSeconds)

    function Pass([string]$Label, [datetime]$AsOf) {
        $s = Open-MggStore -Path $db -DriverPath $DriverPath
        try {
            $id = Start-MggLoad -Store $s -Feed 'bench-feed' -NowUtc $AsOf; Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $AsOf.AddMinutes(1)
            $worst = 0.0; $total = [Diagnostics.Stopwatch]::StartNew(); $sum = @{ Opened = 0; Closed = 0; Reopened = 0 }
            foreach ($n in $names) {
                $one = [Diagnostics.Stopwatch]::StartNew()
                $u = Update-MggFindingHistory -Store $s -Pack $n.ToLowerInvariant()
                $sec = $one.Elapsed.TotalSeconds; if ($sec -gt $worst) { $worst = $sec }
                $sum.Opened += $u.Opened; $sum.Closed += $u.Closed; $sum.Reopened += $u.Reopened
                if ($u.Result -ne 'applied') { Write-Host "  $n $($u.Result): $($u.Reason)" }
            }
            Write-Host ("{0,-46} {1,7:N1} s in all, slowest pack {2,5:N1} s   opened {3:N0} closed {4:N0} reopened {5:N0}" -f $Label, $total.Elapsed.TotalSeconds, $worst, $sum.Opened, $sum.Closed, $sum.Reopened)
            $worst
        } finally { Close-MggStore -Store $s }
    }
    $w1 = Pass 'first update (every finding is new)' $now.AddHours(-2)
    if ($w1 -gt $MaxSecondsPerPack) { $bad++; Write-Host "FAIL the first update of a pack took $([math]::Round($w1, 1)) s (limit $MaxSecondsPerPack)" }
    # the next data state: 5 percent gone, 5 percent new, 5 percent with another text
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        foreach ($n in $names) {
            $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE ${n}_Data SET Gone = 1 WHERE rowid % 20 = 0"
            $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE ${n}_Data SET Gen = 1 WHERE rowid % 20 = 1"
            $null = Invoke-MggNonQuery -Store $s -Sql "WITH RECURSIVE c(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM c WHERE i < $([int]($PerPack / 20))) INSERT INTO ${n}_Data (K, Rule, Name) SELECT 'new-' || i, 'RULE' || (i % 12), 'New object ' || i FROM c"
        }
    } finally { Close-MggStore -Store $s }
    $null = Pass 'second update (5% gone, 5% new, 5% changed)' $now.AddHours(-1)
    $null = Pass 'third update (same data, one data time later)' $now
    # the same data time again: nothing at all changes
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $t = [Diagnostics.Stopwatch]::StartNew(); foreach ($n in $names) { $null = Update-MggFindingHistory -Store $s -Pack $n.ToLowerInvariant() }
        Write-Host ("{0,-46} {1,7:N1} s in all" -f 'fourth update (the same data time again)', $t.Elapsed.TotalSeconds)
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql "SELECT State, COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'b01' GROUP BY State")
        Write-Host ("{0,-46} {1,7:N1} s   {2}" -f 'Mgg_FindingState of one pack, grouped', $t.Elapsed.TotalSeconds, (($c | ForEach-Object { "$($_.State) $($_.N)" }) -join ', '))
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Mgg_FindingState')
        Write-Host ("{0,-46} {1,7:N1} s   {2:N0} rows" -f 'Mgg_FindingState of all packs, counted', $t.Elapsed.TotalSeconds, $c[0].N)
        # Mgg_Action over the same findings: the union of the packs' action views, with the exception check (no exception, then 3)
        foreach ($n in $names) { $null = Invoke-MggNonQuery -Store $s -Sql "CREATE VIEW IF NOT EXISTS ${n}_Action AS SELECT Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM ${n}_ActionAll" }
        $null = Update-MggContractViews -Store $s
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Mgg_Action')
        Write-Host ('{0,-46} {1,7:N1} s   {2:N0} rows' -f 'Mgg_Action, no exception', $t.Elapsed.TotalSeconds, $c[0].N)
        $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO Setup_Exception (Pack, Rule, Kind, ObjectKey, Reason, ApprovedBy, EndsOn) VALUES ('b01', '*', 'ObjectKey', 'nothing', 'bench', 'bench', date('now', '+30 days')), ('b02', 'RULE1', 'ObjectKey', 'nothing', 'bench', 'bench', date('now', '+30 days')), ('b03', '*', 'NamePattern', 'Object 1*', 'bench', 'bench', date('now', '+30 days'))"
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Mgg_Action')
        Write-Host ('{0,-46} {1,7:N1} s   {2:N0} rows' -f 'Mgg_Action, three exceptions (one a pattern)', $t.Elapsed.TotalSeconds, $c[0].N)
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE State = ''Accepted''')
        Write-Host ('{0,-46} {1,7:N1} s   {2:N0} accepted' -f 'Mgg_FindingState, accepted, three exceptions', $t.Elapsed.TotalSeconds, $c[0].N)
        $t = [Diagnostics.Stopwatch]::StartNew(); $c = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Mgg_FindingTrend')
        Write-Host ("{0,-46} {1,7:N1} s   {2:N0} rows" -f 'Mgg_FindingTrend', $t.Elapsed.TotalSeconds, $c[0].N)
    } finally { Close-MggStore -Store $s }
}
finally { if (-not $Keep) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "kept: $tmp" } }
exit $bad
