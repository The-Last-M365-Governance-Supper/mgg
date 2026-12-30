<#
.SYNOPSIS  The shrink guard of a sweep (a load far smaller than the previous Complete load is HELD, not Complete), acceptShrink, and what a visit feed says about items whose last good data is old.
READS:  src\Invoke-Mgg.ps1 end to end with a temp config, a temp database and two test collectors that make no HTTP call; src\lib\Mgg.Collector.psm1 (Test-MggShrink); src\sql\schema.sql (Feed_Freshness, Mgg_PackFreshness).
WRITES: a temp folder under $env:TEMP, removed at the end. No network, no tenant. Exit code = number of failed checks. Without the SQLite driver: SKIPPED, exit 0.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }
foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$runner = Join-Path $root 'src\Invoke-Mgg.ps1'

# ------------------------------------------------------------ T: Test-MggShrink, pure
$v = Test-MggShrink -Rows 49 -Previous 100
Check 'T1 49 of 100 is fewer than 50 percent: held, and the message says N, M and acceptShrink' ($v.Held -and $v.Message -match 'has 49 rows' -and $v.Message -match 'previous had 100' -and $v.Message -match 'acceptShrink=true') $v.Message
Check 'T1 NC exactly 50 of 100 is not fewer than 50 percent: not held' (-not (Test-MggShrink -Rows 50 -Previous 100).Held)
Check 'T2 a first load (no previous) is never held, whatever its size' (-not (Test-MggShrink -Rows 0 -Previous $null).Held)
Check 'T3 a previous load of 19 rows is too small to judge: not held (the default is 20)' (-not (Test-MggShrink -Rows 1 -Previous 19).Held)
Check 'T3 NC a previous load of 20 rows is judged' ((Test-MggShrink -Rows 9 -Previous 20).Held)
Check 'T4 the percent is a setting: 10 percent holds 9 of 100, not 11 of 100' ((Test-MggShrink -Rows 9 -Previous 100 -MinPercent 10).Held -and -not (Test-MggShrink -Rows 11 -Previous 100 -MinPercent 10).Held)
Check 'T4 0 percent turns the guard off' (-not (Test-MggShrink -Rows 0 -Previous 100 -MinPercent 0).Held)
Check 'T5 growth is never held' (-not (Test-MggShrink -Rows 5000 -Previous 100).Held)

# ------------------------------------------------------------ temp deployment
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-shrink-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$cfgDir = Join-Path $tmp 'config'; $colDir = Join-Path $tmp 'collectors'; $logDir = Join-Path $tmp 'logs'
foreach ($d in $cfgDir, (Join-Path $cfgDir 'setups'), $colDir, $logDir) { $null = New-Item -ItemType Directory -Force -Path $d }
$cfgPath = Join-Path $cfgDir 'mgg.json'; $dbPath = Join-Path $tmp 'data\mgg.db'
$utf8 = [Text.UTF8Encoding]::new($false)
[IO.File]::WriteAllText((Join-Path $colDir 'test-sweep.ps1'), @'
<#mgg
name: test-sweep
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Test_Sweep
description: Test collector of Test-Shrink.ps1: writes settings.rows rows.
#>
param($Item, $Context)
for ($i = 1; $i -le [int]$Context.settings.rows; $i++) { Write-MggRow -Table Test_Sweep -Row @{ Id = "r$i" } }
'@, $utf8)
# the shrink limit of the four Power BI admin feeds, taken from their own headers (all four must agree): an empty list after rows is held
$pbiHeads = @('powerbi-capacities', 'powerbi-published-to-web', 'powerbi-shared-to-org', 'powerbi-scan') | ForEach-Object { Read-MggCollectorFile -Path (Join-Path $root "collectors\$_.ps1") -Connectors 'graph', 'spo', 'powerbi' }
$pbiHeader = "completeness: $($pbiHeads[0].Completeness)`nshrinkMinPercent: $($pbiHeads[0].ShrinkMinPercent)`nshrinkMinRows: $($pbiHeads[0].ShrinkMinRows)"
foreach ($spec in @(@('test-tight', 'Test_Tight', "completeness: list`nshrinkMinPercent: 90`nshrinkMinRows: 20"), @('test-wide', 'Test_Wide', "completeness: list"), @('test-roll', 'Test_Roll', "completeness: rolling"), @('test-pbi', 'Test_Pbi', $pbiHeader))) {
    [IO.File]::WriteAllText((Join-Path $colDir ($spec[0] + '.ps1')), ("<#mgg`nname: $($spec[0])`nshape: sweep`n$($spec[2])`nconnector: graph`ncadenceMinutes: 1`ntables: $($spec[1])`ndescription: Test collector of Test-Shrink.ps1: writes settings.rows rows, the limit of the header differs.`n#>`n" +
        "param(`$Item, `$Context)`nfor (`$i = 1; `$i -le [int]`$Context.settings.rows; `$i++) { Write-MggRow -Table $($spec[1]) -Row @{ Id = `"r`$i`" } }`n"), $utf8)
}
[IO.File]::WriteAllText((Join-Path $colDir 'test-keys.ps1'), @'
<#mgg
name: test-keys
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Test_Keys
description: Test collector of Test-Shrink.ps1: three keys for the visit feed.
#>
param($Item, $Context)
foreach ($k in 'a', 'b', 'c') { Write-MggRow -Table Test_Keys -Row @{ K = $k } }
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'test-vis.ps1'), @'
<#mgg
name: test-vis
shape: visit
connector: graph
cadenceMinutes: 1
tables: Test_Vis
keys: from Test_Keys_Current select K
maxAttempts: 1
description: Test collector of Test-Shrink.ps1: one row per item; the items named in settings.failKeys fail.
#>
param($Item, $Context)
if (@($Context.settings.failKeys) -contains $Item.key) { throw "the read of $($Item.key) failed (test)" }
Write-MggRow -Table Test_Vis -Row @{ K = $Item.key; Round = [int]$Context.settings.round }
'@, $utf8)

[IO.File]::WriteAllText((Join-Path $colDir 'test-case.ps1'), @'
<#mgg
name: test-case
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Test_Case
description: Test collector of Test-Shrink.ps1: three objects, two of them with names that differ only in letter case.
#>
param($Item, $Context)
foreach ($body in '{"Id":"a1","id":"a2","name":"x"}', '{"Id":"b1","ID":"b2","name":"y"}', '{"Id":"c1","name":"z"}') {
    $o = $body | ConvertFrom-Json -AsHashtable
    $row = [ordered]@{}
    foreach ($e in $o.GetEnumerator()) { $k = [string]$e.Key; if ($row.Contains($k)) { Set-MggRowField $row $k $e.Value } else { $row[$k] = $e.Value } }
    Write-MggRow -Table Test_Case -Row $row
}
'@ + "`n", $utf8)

[IO.File]::WriteAllText((Join-Path $colDir 'test-note.ps1'), @'
<#mgg
name: test-note
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Test_Note
description: Test collector of Test-Shrink.ps1: leaves two notes for the run log.
#>
param($Item, $Context)
Write-MggNote 'first collection: history before the window is not available' -Level WARN
Write-MggNote 'second note, info'
Write-MggRow -Table Test_Note -Row @{ Id = 'n1' }
'@ + "`n", $utf8)

[IO.File]::WriteAllText((Join-Path $colDir 'test-errc.ps1'), @'
<#mgg
name: test-errc
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Test_Errc
description: Test collector of Test-Shrink.ps1: fails the way an HTTP call does (status 404, service code itemNotFound).
#>
param($Item, $Context)
throw (& (Get-Module Mgg.Http) { New-MggHttpError 'graph' 404 'Terminal' 'GET' 'https://graph.microsoft.com/v1.0/things?$filter=secret' 'not found' 0 'itemNotFound' })
'@ + "`n", $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'test-errv.ps1'), @'
<#mgg
name: test-errv
shape: visit
connector: graph
cadenceMinutes: 1
tables: Test_Errv
keys: from Test_Keys_Current select K where K = 'a'
maxAttempts: 1
description: Test collector of Test-Shrink.ps1: the item fails like an HTTP call when settings.fail is set (403, accessDenied).
#>
param($Item, $Context)
if ($Context.settings.fail) { throw (& (Get-Module Mgg.Http) { New-MggHttpError 'graph' 403 'Terminal' 'GET' 'https://graph.microsoft.com/v1.0/x' 'denied' 0 'accessDenied' }) }
Write-MggRow -Table Test_Errv -Row @{ K = $Item.key }
'@ + "`n", $utf8)

function Write-Config([hashtable]$Collectors = @{}, [hashtable]$Runner = @{ maxItemsPerPass = 500 }) {
    $cfg = [ordered]@{
        tenantName = 'contoso'
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('AB' * 20) }
        database = '..\data\mgg.db'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        runner = $Runner; paths = @{ collectors = $colDir; logs = $logDir; driver = $driver }
        connectors = @{ graph = @{ retries = 0 } }
        collectors = $Collectors
    }
    [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), $utf8)
}
function Run-Mgg([string[]]$Feed) { $out = & $runner -ConfigPath $cfgPath -Feed $Feed *>&1 | Out-String; @{ code = $LASTEXITCODE; out = $out } }
function Q([string]$Sql, $Parameters = @{}) { $s = Open-MggStore -Path $dbPath -DriverPath $driver; try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $Parameters) } finally { Close-MggStore -Store $s } }
function NQ([string]$Sql, $Parameters = @{}) { $s = Open-MggStore -Path $dbPath -DriverPath $driver; try { $null = Invoke-MggNonQuery -Store $s -Sql $Sql -Parameters $Parameters } finally { Close-MggStore -Store $s } }
function Loads { , (Q 'SELECT LoadId, Status, "Rows", Error FROM "Load" WHERE Feed = ''test-sweep'' ORDER BY LoadId') }
function Setting([hashtable]$S) { $st = Open-MggStore -Path $dbPath -DriverPath $driver; try { Set-MggFeedSetting -Store $st -Feed 'test-sweep' -Settings $S } finally { Close-MggStore -Store $st } }

try {
    # ------------------------------------------------------------ S: the sweep feed
    Write-Config @{ 'test-sweep' = @{ rows = 100 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S1 a first load of 100 rows: Complete, exit 0' ($r.code -eq 0 -and (Loads)[0].Status -eq 'Complete' -and (Loads)[0].Rows -eq 100) "code=$($r.code) $($r.out)"
    $r = Run-Mgg 'test-sweep'
    Check 'S1 the second load of 100 rows: Complete' ((Loads).Count -eq 2 -and (Loads)[1].Status -eq 'Complete')

    Write-Config @{ 'test-sweep' = @{ rows = 40 } }
    $r = Run-Mgg 'test-sweep'
    $l = Loads
    Check 'S2 a load of 40 rows after 100: Held (not Complete), exit 1' ($r.code -eq 1 -and $l.Count -eq 3 -and $l[2].Status -eq 'Held') "code=$($r.code) status=$($l[2].Status) $($r.out)"
    Check 'S2 the Error of the held load says: this load has 40 rows, the previous had 100, it is held, run again with acceptShrink=true' ($l[2].Error -match 'has 40 rows' -and $l[2].Error -match 'previous had 100' -and $l[2].Error -match 'held' -and $l[2].Error -match 'acceptShrink=true') $l[2].Error
    Check 'S2 the run log says it plainly too: ONE WARN line with the feed, previous, rows, percent and how to accept it' ($r.out -match ' WARN load .*feed=test-sweep' -and $r.out -match 'status=Held' -and $r.out -match 'previous=100' -and $r.out -match ' rows=40' -and $r.out -match 'percent=40' -and $r.out -match 'acceptShrink=true') $r.out
    Check 'S2 the current view still shows the previous load: 100 rows, and the rows of the held load are in no view' ((Q 'SELECT COUNT(*) AS N FROM Test_Sweep_Current')[0].N -eq 100 -and (Q 'SELECT COUNT(*) AS N FROM Test_Sweep WHERE _LoadId = @l' @{ l = $l[2].LoadId })[0].N -eq 40)
    $fr = Q 'SELECT LastLoadStatus, LastLoadError, IsHeld, Note, "Rows" AS CompleteRows FROM Feed_Freshness WHERE Feed = ''test-sweep'''
    Check 'S2 the freshness view says it: LastLoadStatus Held, IsHeld 1, Note and LastLoadError hold the sentence, the Complete rows are still 100' ($fr[0].LastLoadStatus -eq 'Held' -and $fr[0].IsHeld -eq 1 -and $fr[0].Note -match 'has 40 rows' -and $fr[0].LastLoadError -match 'acceptShrink=true' -and $fr[0].CompleteRows -eq 100) ($fr | ConvertTo-Json -Compress)
    $pf = Q 'SELECT name FROM pragma_table_info(''Mgg_PackFreshness'')'
    Check 'S2 the pack freshness contract carries the same columns (IsHeld, StaleItems, OldestStaleAsOfUtc, StaleItemDays, Note)' (@('IsHeld', 'StaleItems', 'OldestStaleAsOfUtc', 'StaleItemDays', 'Note' | Where-Object { @($pf | ForEach-Object name) -notcontains $_ }).Count -eq 0)
    $r = Run-Mgg 'test-sweep'
    Check 'S2 NC a second run with the same short answer is held again (it is not accepted by being repeated)' ((Loads).Count -eq 4 -and (Loads)[3].Status -eq 'Held' -and (Q 'SELECT COUNT(*) AS N FROM Test_Sweep_Current')[0].N -eq 100)

    Write-Config @{ 'test-sweep' = @{ rows = 50 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S3 exactly 50 of 100 is not "fewer than 50 percent": Complete' ($r.code -eq 0 -and (Loads)[4].Status -eq 'Complete' -and (Q 'SELECT COUNT(*) AS N FROM Test_Sweep_Current')[0].N -eq 50)

    Write-Config @{ 'test-sweep' = @{ rows = 24 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S4 24 of 50: held' ((Loads)[5].Status -eq 'Held' -and $r.code -eq 1)
    Setting @{ acceptShrink = $true }
    $r = Run-Mgg 'test-sweep'
    Check 'S4 with acceptShrink = true for the feed the same load is accepted: Complete, the current view shows 24 rows, the log says it was accepted' ($r.code -eq 0 -and (Loads)[6].Status -eq 'Complete' -and (Q 'SELECT COUNT(*) AS N FROM Test_Sweep_Current')[0].N -eq 24 -and $r.out -match 'shrink-accepted') "code=$($r.code) $($r.out)"
    $st = Open-MggStore -Path $dbPath -DriverPath $driver; try { $left = Get-MggFeedSetting -Store $st -Feed 'test-sweep' } finally { Close-MggStore -Store $st }
    Check 'S4 acceptShrink is for ONE load: it is cleared once the load has ended Complete' (-not $left.ContainsKey('acceptShrink')) ($left | ConvertTo-Json -Compress)
    Write-Config @{ 'test-sweep' = @{ rows = 5 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S4 NC the next shrink (5 of 24) is held again: the acceptance did not stay on' ((Loads)[7].Status -eq 'Held' -and $r.code -eq 1)

    Write-Config @{ 'test-sweep' = @{ rows = 5; shrinkMinPercent = 10 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S5 the percent is a setting of the feed: 5 of 24 is 20 percent, more than a limit of 10: Complete' ($r.code -eq 0 -and (Loads)[8].Status -eq 'Complete')
    Write-Config @{ 'test-sweep' = @{ rows = 1 } }
    $r = Run-Mgg 'test-sweep'
    Check 'S6 the previous load had 5 rows (under 20): too small to judge, so 1 row is Complete' ($r.code -eq 0 -and (Loads)[9].Status -eq 'Complete')

    # ------------------------------------------------------------ P: the shrink limit of a SOURCE (docs\completeness.md): a list whose shortfall is an incident has its own, tighter limit
    function LoadsOf([string]$Feed) { , (Q 'SELECT LoadId, Status, "Rows", Error FROM "Load" WHERE Feed = @f ORDER BY LoadId' @{ f = $Feed }) }
    function CountOf([string]$Table) { (Q "SELECT COUNT(*) AS N FROM ${Table}_Current")[0].N }
    Write-Config @{ 'test-tight' = @{ rows = 100 }; 'test-wide' = @{ rows = 100 }; 'test-roll' = @{ rows = 100 } }
    $null = Run-Mgg 'test-tight', 'test-wide', 'test-roll'
    Check 'P0 the three feeds loaded 100 rows each as a first load' ((LoadsOf 'test-tight')[0].Status -eq 'Complete' -and (LoadsOf 'test-wide')[0].Status -eq 'Complete' -and (LoadsOf 'test-roll')[0].Status -eq 'Complete')
    $cm = Q 'SELECT Feed, Completeness FROM Feed_Freshness WHERE Feed IN (''test-tight'', ''test-wide'', ''test-roll'', ''test-vis'') ORDER BY Feed'
    Check 'P0 Feed_Freshness says what each feed is (list, list, rolling, and the visit feed is a loop by its shape)' ((@($cm | ForEach-Object { "$($_.Feed)=$($_.Completeness)" }) -join ',') -eq 'test-roll=rolling,test-tight=list,test-vis=loop,test-wide=list') (($cm | ForEach-Object { "$($_.Feed)=$($_.Completeness)" }) -join ',')
    Write-Config @{ 'test-tight' = @{ rows = 70 }; 'test-wide' = @{ rows = 70 }; 'test-roll' = @{ rows = 70 } }
    $r = Run-Mgg 'test-tight'
    $l = LoadsOf 'test-tight'
    Check 'P1 a 30 percent drop (100 to 70) in a list whose header limit is 90 percent is HELD, exit 1' ($r.code -eq 1 -and $l[1].Status -eq 'Held' -and (CountOf 'Test_Tight') -eq 100) "code=$($r.code) status=$($l[1].Status) $($r.out)"
    $r = Run-Mgg 'test-wide'
    Check 'P1 NC the same drop in a source with the global limit (50 percent) is NOT held' ($r.code -eq 0 -and (LoadsOf 'test-wide')[1].Status -eq 'Complete' -and (CountOf 'Test_Wide') -eq 70) "code=$($r.code) $($r.out)"
    $r = Run-Mgg 'test-roll'
    Check 'P1 NC the same drop in a rolling feed is not a list shortfall: Complete' ($r.code -eq 0 -and (LoadsOf 'test-roll')[1].Status -eq 'Complete')
    Check 'P1 the Error of the held load names rows, previous, percent and the limit of THIS feed' ($l[1].Error -match 'has 70 rows' -and $l[1].Error -match 'previous had 100' -and $l[1].Error -match '70 percent of it' -and $l[1].Error -match 'limit of this feed is 90 percent') $l[1].Error
    $r = Run-Mgg 'test-tight'
    $w = @($r.out -split "`r?`n" | Where-Object { $_ -match ' WARN load ' -and $_ -match 'action=held-shrink' })
    Check 'P2 one WARN line for the held load: feed, previous rows, new rows, percent, the limit, and how to accept it' ($w.Count -eq 1 -and $w[0] -match 'feed=test-tight' -and $w[0] -match 'previous=100' -and $w[0] -match ' rows=70' -and $w[0] -match 'percent=70' -and $w[0] -match 'limitPercent=90' -and $w[0] -match 'acceptShrink=true' -and $w[0] -match 'Accept a smaller load') ($w -join ' | ')
    Check 'P2 NC it is not an ERROR line any more and there is only that one line about the hold' (@($r.out -split "`r?`n" | Where-Object { $_ -match ' ERROR load ' -and $_ -match 'Held' }).Count -eq 0)
    $fr = Q 'SELECT IsHeld, Note, Completeness FROM Feed_Freshness WHERE Feed = ''test-tight'''
    Check 'P2 Feed_Freshness shows it: IsHeld 1 and the sentence in Note' ($fr[0].IsHeld -eq 1 -and $fr[0].Note -match 'limit of this feed is 90 percent' -and $fr[0].Completeness -eq 'list')
    Write-Config @{ 'test-tight' = @{ rows = 95 } }
    $r = Run-Mgg 'test-tight'
    Check 'P3 a 5 percent drop (95 of 100) is within the tight limit: Complete' ($r.code -eq 0 -and (LoadsOf 'test-tight')[3].Status -eq 'Complete' -and (CountOf 'Test_Tight') -eq 95)
    Write-Config @{ 'test-tight' = @{ rows = 66 } }
    $r = Run-Mgg 'test-tight'
    Check 'P3 NC 66 of 95 (69 percent) is held again by the header limit' ((LoadsOf 'test-tight')[4].Status -eq 'Held')
    Write-Config @{ 'test-tight' = @{ rows = 66; shrinkMinPercent = 50 } }
    $r = Run-Mgg 'test-tight'
    Check 'P4 the config wins over the header: collectors.test-tight.shrinkMinPercent = 50 lets the same load (66 of 95) through' ($r.code -eq 0 -and (LoadsOf 'test-tight')[5].Status -eq 'Complete' -and (CountOf 'Test_Tight') -eq 66)
    Write-Config @{ 'test-tight' = @{ rows = 40; shrinkMinPercent = 0 } }
    $r = Run-Mgg 'test-tight'
    Check 'P4 shrinkMinPercent = 0 in the config turns the guard off for the feed (40 of 66 is let through)' ($r.code -eq 0 -and (LoadsOf 'test-tight')[6].Status -eq 'Complete')
    Write-Config @{ 'test-tight' = @{ rows = 30 } }
    $r = Run-Mgg 'test-tight'
    Check 'P4 NC without the config key the header limit is back (30 of 40 is held)' ((LoadsOf 'test-tight')[7].Status -eq 'Held')
    $st = Open-MggStore -Path $dbPath -DriverPath $driver; try { Set-MggFeedSetting -Store $st -Feed 'test-tight' -Settings @{ shrinkMinPercent = 10 } } finally { Close-MggStore -Store $st }
    $r = Run-Mgg 'test-tight'
    Check 'P4 the console setting of the feed also wins over the header (shrinkMinPercent = 10: 30 of 40 passes)' ((LoadsOf 'test-tight')[8].Status -eq 'Complete')
    $st = Open-MggStore -Path $dbPath -DriverPath $driver; try { Set-MggFeedSetting -Store $st -Feed 'test-tight' -Settings @{} } finally { Close-MggStore -Store $st }
    Write-Config @{ 'test-tight' = @{ rows = 100; shrinkMinRows = 40 } }
    $r = Run-Mgg 'test-tight'
    Write-Config @{ 'test-tight' = @{ rows = 60; shrinkMinRows = 200 } }
    $r = Run-Mgg 'test-tight'
    Check 'P5 shrinkMinRows of the config wins too: a previous load of 100 rows is under a minimum of 200, too small to judge, so 60 rows pass' ((LoadsOf 'test-tight')[10].Status -eq 'Complete')
    Write-Config @{ 'test-tight' = @{ rows = 20 } }
    $r = Run-Mgg 'test-tight'
    Check 'P5 NC the header minimum (20 rows) is back without the key: 20 of 60 is held' ((LoadsOf 'test-tight')[11].Status -eq 'Held')

    # ------------------------------------------------------------ C: names that differ only in letter case
    Write-Config @{ 'test-case' = @{} }
    $r = Run-Mgg 'test-case'
    $rows = Q 'SELECT Id, name FROM Test_Case_Current ORDER BY name'
    Check 'C1 the first of two names that differ only in letter case is kept (a1, b1, c1), nothing is overwritten' ($r.code -eq 0 -and $rows.Count -eq 3 -and (($rows | ForEach-Object Id) -join ',') -eq 'a1,b1,c1') "$($r.out)"
    $w = @($r.out -split "`r?`n" | Where-Object { $_ -match ' WARN feed ' -and $_ -match 'action=case-clash' })
    Check 'C1 one WARN for the feed, with the key name and the count (id twice: id and ID)' ($w.Count -eq 1 -and $w[0] -match 'name=test-case' -and $w[0] -match 'keys="id x2"' -and $w[0] -match 'count=2') ($w -join ' | ')

    # ------------------------------------------------------------ N: notes a collector leaves for the run log
    Write-Config @{ 'test-note' = @{} }
    $r = Run-Mgg 'test-note'
    $nw = @($r.out -split "`r?`n" | Where-Object { $_ -match ' feed ' -and $_ -match 'action=note' })
    Check 'N1 the two notes of the collector are in the run log, one line each, with the feed name, the level and the text' ($r.code -eq 0 -and $nw.Count -eq 2 -and $nw[0] -match ' WARN feed ' -and $nw[0] -match 'name=test-note' -and $nw[0] -match 'history before the window is not available' -and $nw[1] -match ' INFO feed ' -and $nw[1] -match 'second note, info') ($nw -join ' | ')

    # ------------------------------------------------------------ E: the service's error code is stored and logged next to the status
    Write-Config @{ 'test-errc' = @{} }
    $r = Run-Mgg 'test-errc'
    $le = Q 'SELECT Status, ErrorCode, ErrorStatus, Error FROM "Load" WHERE Feed = ''test-errc'''
    Check 'E1 a failed load stores the service error code and the HTTP status in fields of their own (Load.ErrorCode, Load.ErrorStatus)' ($le.Count -eq 1 -and $le[0].Status -eq 'Failed' -and $le[0].ErrorCode -eq 'itemNotFound' -and $le[0].ErrorStatus -eq 404) ($le | ConvertTo-Json -Compress)
    Check 'E1 the run log carries them as fields (errorCode=itemNotFound httpStatus=404) and the query string of the URL is not in the log' ($r.out -match 'errorCode=itemNotFound' -and $r.out -match 'httpStatus=404' -and $r.out -notmatch 'secret') $r.out
    Write-Config @{ 'test-errv' = @{ fail = $true } }
    $null = Run-Mgg 'test-keys'                                            # the keys of the visit feed
    $r = Run-Mgg 'test-errv'
    $iv = Q 'SELECT Status, ErrorCode, ErrorStatus FROM VisitItem WHERE Feed = ''test-errv'''
    Check 'E2 a failed visit item stores them too (VisitItem.ErrorCode, VisitItem.ErrorStatus), and the item-error line logs them' ($iv.Count -eq 1 -and $iv[0].ErrorCode -eq 'accessDenied' -and $iv[0].ErrorStatus -eq 403 -and $r.out -match 'errorCode=accessDenied' -and $r.out -match 'httpStatus=403') (($iv | ConvertTo-Json -Compress) + $r.out)
    Write-Config @{ 'test-errv' = @{ fail = $false } }
    $r = Run-Mgg 'test-errv'
    $iv = Q 'SELECT Status, ErrorCode, ErrorStatus FROM VisitItem WHERE Feed = ''test-errv'''
    Check 'E2 a later success clears the code and the status of the item' ($iv[0].Status -eq 'Done' -and $null -eq $iv[0].ErrorCode -and $null -eq $iv[0].ErrorStatus) ($iv | ConvertTo-Json -Compress)

    # ------------------------------------------------------------ V: visit feed, old data
    Write-Config @{ 'test-vis' = @{ round = 1 } } @{ maxItemsPerPass = 500 }
    $r = Run-Mgg 'test-keys'
    $r = Run-Mgg 'test-vis'
    Check 'V1 setup: three items read, all Done' ($r.code -eq 0 -and (Q 'SELECT COUNT(*) AS N FROM VisitItem WHERE Feed = ''test-vis'' AND Status = ''Done''')[0].N -eq 3) $r.out
    $ve = Q 'SELECT K, _AsOfUtc, _LastOutcome FROM Test_Vis_Current ORDER BY K'
    Check 'V1 the _Current view of a visit table carries _AsOfUtc (when the item was last read well) and _LastOutcome' ($ve.Count -eq 3 -and $ve[0]._LastOutcome -eq 'Done' -and $ve[0]._AsOfUtc -match '^\d{4}-\d\d-\d\dT') ($ve | ConvertTo-Json -Compress)
    $old = [datetime]::UtcNow.AddDays(-20).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
    NQ 'UPDATE VisitItem SET LastSuccessUtc = @t WHERE Feed = ''test-vis'' AND ItemKey = ''a''' @{ t = $old }
    Write-Config @{ 'test-vis' = @{ round = 2; failKeys = @('a') } }
    $r = Run-Mgg 'test-vis'
    $ve = Q 'SELECT K, Round, _AsOfUtc, _LastOutcome FROM Test_Vis_Current ORDER BY K'
    Check 'V2 an item that keeps failing keeps its last good row (not dropped), and says how old it is and that its last attempt failed' ($ve.Count -eq 3 -and $ve[0].K -eq 'a' -and $ve[0].Round -eq 1 -and $ve[0]._AsOfUtc -eq $old -and $ve[0]._LastOutcome -eq 'Failed' -and $ve[1]._LastOutcome -eq 'Done' -and $ve[1].Round -eq 2) ($ve | ConvertTo-Json -Compress)
    $fr = Q 'SELECT StaleItems, OldestStaleAsOfUtc, StaleItemDays, Note FROM Feed_Freshness WHERE Feed = ''test-vis'''
    Check 'V3 the freshness view counts the items whose last good read is older than 14 days (the default), gives the oldest as-of time and a sentence' ($fr[0].StaleItems -eq 1 -and $fr[0].OldestStaleAsOfUtc -eq $old -and $fr[0].StaleItemDays -eq 14 -and $fr[0].Note -match '1 item' -and $fr[0].Note -match '14 days' -and $fr[0].Note -match [regex]::Escape($old)) ($fr | ConvertTo-Json -Compress)
    $pf = Q 'SELECT Pack FROM Mgg_PackFreshness'
    Check 'V3 NC a sweep feed has no stale items and no note' ((Q 'SELECT StaleItems, Note FROM Feed_Freshness WHERE Feed = ''test-sweep''')[0].StaleItems -eq 0 -and $null -eq (Q 'SELECT Note FROM Feed_Freshness WHERE Feed = ''test-keys''')[0].Note)
    Write-Config @{ 'test-vis' = @{ round = 2; failKeys = @('a') } } @{ maxItemsPerPass = 500; visitStaleDays = 30 }
    $r = Run-Mgg 'test-vis'
    $fr = Q 'SELECT StaleItems, StaleItemDays, Note FROM Feed_Freshness WHERE Feed = ''test-vis'''
    Check 'V4 the limit is a setting (runner.visitStaleDays): with 30 days an item of 20 days is not stale' ($fr[0].StaleItems -eq 0 -and $fr[0].StaleItemDays -eq 30 -and $null -eq $fr[0].Note) ($fr | ConvertTo-Json -Compress)
    # ------------------------------------------------------------ B: the Power BI feeds' limit (their own header values): an empty list after rows does not replace them
    Check 'B0 the four Power BI feeds carry one and the same limit: list, 50 percent, 1 row' (@($pbiHeads | Where-Object { $_.Completeness -ceq 'list' -and $_.ShrinkMinPercent -eq 50 -and $_.ShrinkMinRows -eq 1 }).Count -eq 4)
    Write-Config @{ 'test-pbi' = @{ rows = 3 } }
    $null = Run-Mgg 'test-pbi'
    Write-Config @{ 'test-pbi' = @{ rows = 0 } }
    $r = Run-Mgg 'test-pbi'
    $l = LoadsOf 'test-pbi'
    Check 'B1 an empty list after 3 rows is HELD, exit 1, and the 3 rows are still the current ones' ($r.code -eq 1 -and $l[1].Status -eq 'Held' -and (CountOf 'Test_Pbi') -eq 3 -and (CountOf 'Test_Pbi') -eq 3) "code=$($r.code) status=$($l[1].Status) $($r.out)"
    $r = Run-Mgg 'test-pbi'
    Check 'B1 NC asked again, still held (the previous Complete load is the 3 rows, not the empty one)' ((LoadsOf 'test-pbi')[2].Status -eq 'Held' -and (CountOf 'Test_Pbi') -eq 3)
    Write-Config @{ 'test-pbi' = @{ rows = 0; acceptShrink = $true } }
    $r = Run-Mgg 'test-pbi'
    Check 'B2 acceptShrink accepts the empty list once: Complete, the current view is empty' ((LoadsOf 'test-pbi')[3].Status -eq 'Complete' -and (CountOf 'Test_Pbi') -eq 0)
    Write-Config @{ 'test-pbi' = @{ rows = 0 } }
    $r = Run-Mgg 'test-pbi'
    Check 'B3 NC an empty list after an empty list is Complete (a tenant that really has nothing)' ($r.code -eq 0 -and (LoadsOf 'test-pbi')[4].Status -eq 'Complete')}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "Test-Shrink: $script:pass passed, $script:fail failed"
exit $script:fail
