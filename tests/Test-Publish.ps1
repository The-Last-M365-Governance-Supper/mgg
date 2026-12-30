<#
.SYNOPSIS  Tests of the publish hook (DESIGN.md section 14, docs\publishing.md): the config block, the provider contract, the csv publisher,
           the owed-load rules (sweep, changes), retry, purge, the bookkeeping table and the runner.
READS:  src\Invoke-Mgg.ps1, src\lib\*.psm1, publishers\csv.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary deployments (config, database, logs, output files, test collectors and test providers) under $env:TEMP, removed at the end.
        Never config\, store\ or logs\. The runner runs in this process with test collectors that make no HTTP call. No network.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector', 'Mgg.Publish') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$runner = Join-Path $root 'src\Invoke-Mgg.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-publish-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$colDir = Join-Path $tmp 'collectors'
$null = New-Item -ItemType Directory -Force -Path $colDir
$utf8 = [Text.UTF8Encoding]::new($false)
$marker = 'SECRET-MARK-4711'                                   # put into settings: must never reach a log

# ---------------------------------------------------------------- test collectors (no HTTP): what they write comes from the config
[IO.File]::WriteAllText((Join-Path $colDir 'pub-sweep.ps1'), @'
<#mgg
name: pub-sweep
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Pub_A, Pub_B
description: Test collector of Test-Publish.ps1.
#>
param($Item, $Context)
for ($i = 1; $i -le [int]$Context.settings.n; $i++) { Write-MggRow -Table Pub_A -Row ([ordered]@{ Id = $i; Name = "user $i, `"quoted`""; Note = $(if ($i -eq 2) { $null } else { 'x' }) }) }
Write-MggRow -Table Pub_B -Row ([ordered]@{ Tag = 'b'; LoadSeen = $Context.loadId })
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'pub-delta.ps1'), @'
<#mgg
name: pub-delta
shape: delta
connector: graph
cadenceMinutes: 1440
tables: Pub_D
identity: Pub_D(id)
description: Test collector of Test-Publish.ps1.
#>
param($Item, $Context)
$Context.state.seen = 1
foreach ($id in @($Context.settings.ids)) { if ($id) { Write-MggRow -Table Pub_D -Row ([ordered]@{ id = [string]$id; v = [string]$Context.settings.v }) } }
foreach ($id in @($Context.settings.remove)) { if ($id) { Write-MggRow -Table Pub_D -Row @{ id = [string]$id } -Removed } }
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $colDir 'pub-visit.ps1'), @'
<#mgg
name: pub-visit
shape: visit
connector: graph
cadenceMinutes: 1440
tables: Pub_V
keys: SELECT 'k1' AS ItemKey UNION ALL SELECT 'k2' AS ItemKey
description: Test collector of Test-Publish.ps1.
#>
param($Item, $Context)
Write-MggRow -Table Pub_V -Row ([ordered]@{ K = $Item.key; Stamp = [string]$Context.settings.stamp })
'@, $utf8)

[IO.File]::WriteAllText((Join-Path $colDir 'pub-visitx.ps1'), @'
<#mgg
name: pub-visitx
shape: visit
connector: graph
cadenceMinutes: 1440
tables: Pub_X
keys: SELECT 'k1' AS ItemKey UNION ALL SELECT 'k2' AS ItemKey
description: Test collector of Test-Publish.ps1: item k2 fails while settings.fail is set.
#>
param($Item, $Context)
if ($Item.key -eq 'k2' -and $Context.settings.fail) { throw 'item failed (test)' }
Write-MggRow -Table Pub_X -Row ([ordered]@{ K = $Item.key; Stamp = [string]$Context.settings.stamp })
'@, $utf8)

# ---------------------------------------------------------------- test providers
$provDir = Join-Path $tmp 'providers'
$null = New-Item -ItemType Directory -Force -Path $provDir
# records every call; fails while the flag file exists; enumerates every table twice to show that GetRows can be called again
[IO.File]::WriteAllText((Join-Path $provDir 'rec.psm1'), @'
function Publish-MggLoad {
    param($Context)
    $s = $Context.settings
    Add-Content -LiteralPath $s.calls -Value ("{0}|{1}" -f $Context.feed, $Context.loadId)
    if (Test-Path -LiteralPath $s.failFlag) { throw "target unavailable (test)" }
    $rows = 0; $again = 0; $info = @()
    foreach ($t in $Context.tables) {
        foreach ($r in (& $t.GetRows)) { $rows++ }
        foreach ($r in (& $t.GetRows)) { $again++ }
        $info += ("{0}:{1}:keys={2}:cols={3}" -f $t.name, $t.rowCount, ($t.keys -join '+'), ($t.columns -join '+'))
    }
    Add-Content -LiteralPath $s.record -Value ("{0}|{1}|{2}|{3}|{4}|{5}|{6}|{7}|{8}|{9}" -f $Context.feed, $Context.loadId, $Context.mode, $Context.shape, $rows, $again, $Context.tenantName, ($info -join ';'), $Context.startedUtc, $Context.endedUtc)
    @{ rows = $rows }
}
Export-ModuleMember -Function Publish-MggLoad
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $provDir 'nofn.psm1'), "function Something { 1 }`r`nExport-ModuleMember -Function Something`r`n", $utf8)
[IO.File]::WriteAllText((Join-Path $provDir 'badtest.psm1'), @'
function Publish-MggLoad { param($Context) @{ rows = 0 } }
function Test-MggPublisher { param($Settings) throw "cannot reach the target (test)" }
Export-ModuleMember -Function Publish-MggLoad, Test-MggPublisher
'@, $utf8)
# a provider that exports a function named like an engine function, and one that returns nothing useful
[IO.File]::WriteAllText((Join-Path $provDir 'shadow.psm1'), @'
function Invoke-MggQuery { throw 'the engine must not call this' }
function Write-MggLog { throw 'the engine must not call this' }
function Publish-MggLoad { param($Context) @{ rows = 7 } }
Export-ModuleMember -Function Invoke-MggQuery, Write-MggLog, Publish-MggLoad
'@, $utf8)
[IO.File]::WriteAllText((Join-Path $provDir 'norows.psm1'), "function Publish-MggLoad { param(`$Context) 'done' }`r`nExport-ModuleMember -Function Publish-MggLoad`r`n", $utf8)

# ---------------------------------------------------------------- deployments
function New-Dep([string]$Name, [string[]]$Feeds = @('pub-sweep', 'pub-delta', 'pub-visit')) {
    $d = Join-Path $tmp $Name
    $cfgDir = Join-Path $d 'config'
    $null = New-Item -ItemType Directory -Force -Path $cfgDir
    $own = Join-Path $d 'collectors'; $null = New-Item -ItemType Directory -Force -Path $own
    foreach ($f in $Feeds) { Copy-Item -LiteralPath (Join-Path $colDir "$f.ps1") -Destination $own }
    @{ Name = $Name; Dir = $d; Collectors = $own; CfgDir = $cfgDir; Cfg = (Join-Path $cfgDir 'mgg.json'); Db = (Join-Path $d 'data\mgg.db'); Log = (Join-Path $d 'logs'); Coll = @{}; Publish = $null
       Calls = (Join-Path $d 'calls.txt'); Record = (Join-Path $d 'record.txt'); Flag = (Join-Path $d 'fail.flag') }
}
function Save-Dep($d) {
    $cfg = [ordered]@{
        tenantName = 'contoso'
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('0' * 40) }
        database = '..\data\mgg.db'
        paths = @{ collectors = $d.Collectors; logs = $d.Log; driver = $DriverPath; setups = (Join-Path $d.Dir 'none') }
        collectors = $d.Coll
    }
    if ($null -ne $d.Publish) { $cfg['publish'] = $d.Publish }
    [IO.File]::WriteAllText($d.Cfg, ($cfg | ConvertTo-Json -Depth 10), $utf8)
}
function Rec-Publish($d, [hashtable]$More = @{}) {
    # the recording test provider, relative path from the config folder
    $s = @{ calls = $d.Calls; record = $d.Record; failFlag = $d.Flag; marker = $marker }
    $p = @{ provider = '..\..\providers\rec.psm1'; settings = $s }
    foreach ($k in $More.Keys) { $p[$k] = $More[$k] }
    $p
}
function Run($d, [string[]]$Feed, [switch]$List) {
    Save-Dep $d
    $a = @{ ConfigPath = $d.Cfg }
    if ($Feed) { $a['Feed'] = $Feed }
    if ($List) { $a['List'] = $true }
    $out = & $runner @a *>&1 | Out-String
    @{ code = $LASTEXITCODE; out = $out }
}
function Q($d, [string]$Sql, $Parameters = @{}) {
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath -ReadOnly
    try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $Parameters) } finally { Close-MggStore -Store $s }
}
function Pub($d) { , (Q $d 'SELECT LoadId, Feed, Provider, Status, Attempts, "Rows", Error FROM Publish ORDER BY LoadId') }
function Lines([string]$File) { if (Test-Path -LiteralPath $File) { , @(Get-Content -LiteralPath $File) } else { , @() } }
function LogText($d) { if (Test-Path -LiteralPath $d.Log) { (Get-ChildItem -LiteralPath $d.Log -File | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }) -join "`n" } else { '' } }
function Load-Ids($d, [string]$Feed) { , @((Q $d 'SELECT LoadId FROM "Load" WHERE Feed = @f AND Status = ''Complete'' ORDER BY LoadId' @{ f = $Feed }) | ForEach-Object { [long]$_.LoadId }) }

try {
    # ================================================================ T1 no publisher: nothing changes
    $d = New-Dep 't1' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 3 } }
    $r = Run $d @('pub-sweep')
    Check 'T1 no publisher: the run is clean (exit 0), the load is Complete' ($r.code -eq 0 -and (Load-Ids $d 'pub-sweep').Count -eq 1) "code=$($r.code) $($r.out)"
    Check 'T1 no publisher: no publish line in the log' ($r.out -notmatch '(INFO|WARN|ERROR) publish' -and (LogText $d) -notmatch '(INFO|WARN|ERROR) publish')
    Check 'T1 no publisher: the Publish table exists and is empty' ((Q $d 'SELECT COUNT(*) AS N FROM Publish')[0].N -eq 0)
    Check 'T1 no publisher: Publish_Freshness answers, one row per feed, nothing published' ((Q $d 'SELECT * FROM Publish_Freshness').Count -ge 1 -and (Q $d 'SELECT * FROM Publish_Freshness WHERE IsPublished = 1').Count -eq 0)
    Check 'T1 no publisher: no output folder or file appeared' (-not (Test-Path (Join-Path $d.Dir 'out')) -and -not (Test-Path $d.Calls))
    $r = Run $d @() -List
    Check 'T1 -List without a publisher does not mention one' ($r.code -eq 0 -and $r.out -notmatch 'Publisher')

    # ================================================================ T2 csv publisher on a sweep
    $d = New-Dep 't2' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 3 } }
    $d.Publish = @{ provider = 'csv'; settings = @{ path = '..\out'; marker = $marker } }
    $out = Join-Path $d.Dir 'out'
    $r = Run $d @('pub-sweep')
    $id1 = (Load-Ids $d 'pub-sweep')[-1]
    Check 'T2 csv: exit 0, load Complete' ($r.code -eq 0 -and $id1 -gt 0) "code=$($r.code) $($r.out)"
    $fa = Join-Path $out "Pub_A\Pub_A_$id1.csv"; $fb = Join-Path $out "Pub_B\Pub_B_$id1.csv"
    Check 'T2 csv: a file per table and load, and _latest.csv (a sweep is the complete content)' ((Test-Path $fa) -and (Test-Path $fb) -and (Test-Path (Join-Path $out 'Pub_A\Pub_A_latest.csv')) -and (Test-Path (Join-Path $out 'Pub_B\Pub_B_latest.csv')))
    $text = if (Test-Path $fa) { [IO.File]::ReadAllText($fa) } else { '' }
    $lines = $text -split "`r`n" | Where-Object { $_ -ne '' }
    Check 'T2 csv: header line with the engine columns, three rows' ($lines.Count -eq 4 -and $lines[0] -eq '_LoadId,_ItemKey,_CollectedUtc,Id,Name,Note') $text
    Check 'T2 csv: comma and quote inside a field are quoted, NULL is an empty field' ($lines[1] -like "$id1,,*,1,`"user 1, `"`"quoted`"`"`",x" -and $lines[2] -like "$id1,,*,2,`"user 2, `"`"quoted`"`"`",") $text
    Check 'T2 csv: no byte order mark, no temporary file left behind' (([IO.File]::ReadAllBytes($fa)[0] -ne 0xEF) -and @(Get-ChildItem $out -Recurse -Force -File | Where-Object { $_.Name -like '*.tmp' }).Count -eq 0)
    Check 'T2 csv: _latest.csv has the same rows' ([IO.File]::ReadAllText((Join-Path $out 'Pub_A\Pub_A_latest.csv')) -eq $text)
    $p = Pub $d
    Check 'T2 Publish row: Complete, rows = 4 (3 + 1), provider csv, attempts 0' ($p.Count -eq 1 -and $p[0].LoadId -eq $id1 -and $p[0].Status -eq 'Complete' -and $p[0].Rows -eq 4 -and $p[0].Provider -eq 'csv' -and $p[0].Attempts -eq 0 -and -not $p[0].Error) (($p | ConvertTo-Json -Compress))
    Check 'T2 log line: event publish with feed, load, provider, tables, rows, seconds, result' ($r.out -match "INFO publish feed=pub-sweep load=$id1 provider=csv tables=Pub_A,Pub_B rows=4 seconds=[\d.]+ result=Complete") $r.out
    $f = (Q $d "SELECT * FROM Publish_Freshness WHERE Feed = 'pub-sweep'")[0]
    Check 'T2 Publish_Freshness: last complete load is published, nothing owed' ($f.LastCompleteLoadId -eq $id1 -and $f.IsPublished -eq 1 -and $f.PublishStatus -eq 'Complete' -and $f.LastPublishedLoadId -eq $id1 -and $f.Owed -eq 0 -and -not $f.LastError) ($f | ConvertTo-Json -Compress)
    Check 'T2 the secret setting is not in the output or the log' ($r.out -notmatch $marker -and (LogText $d) -notmatch $marker)
    $r = Run $d @()
    Check 'T2 a run with nothing due and nothing owed publishes nothing again' ($r.code -eq 0 -and $r.out -notmatch '(INFO|WARN) publish' -and (Pub $d).Count -eq 1) $r.out
    $r = Run $d @() -List
    Check '-List names the publisher and where each feed stands' ($r.code -eq 0 -and $r.out -match 'Publisher: csv, feeds: all, maxAttempts: 5' -and $r.out -match 'pub-sweep') $r.out

    # second load: its own file, _latest replaced, the first file stays
    $d.Coll = @{ 'pub-sweep' = @{ n = 2 } }
    $r = Run $d @('pub-sweep')
    $id2 = (Load-Ids $d 'pub-sweep')[-1]
    $latest = @([IO.File]::ReadAllText((Join-Path $out 'Pub_A\Pub_A_latest.csv')) -split "`r`n" | Where-Object { $_ -ne '' })
    Check 'T2 second load: published, _latest.csv now holds the two rows of the new load, the first load file is still there' ($id2 -gt $id1 -and (Test-Path (Join-Path $out "Pub_A\Pub_A_$id2.csv")) -and (Test-Path $fa) -and $latest.Count -eq 3) "$id1 $id2 latest=$($latest.Count)"
    $p = Pub $d
    Check 'T2 second load: two Publish rows, both Complete' ($p.Count -eq 2 -and @($p | Where-Object Status -eq 'Complete').Count -eq 2)

    # ================================================================ T3 sweep: only the latest is ever published
    $d = New-Dep 't3' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $null = Run $d @('pub-sweep'); $null = Run $d @('pub-sweep')          # two loads before a publisher is configured
    $ids = Load-Ids $d 'pub-sweep'
    $d.Publish = Rec-Publish $d
    $r = Run $d @()                                                       # nothing is due: the first run after turning it on publishes the current state
    $calls = Lines $d.Calls
    Check 'T3 first configuration: the latest complete load is published without collecting again' ($r.code -eq 0 -and $ids.Count -eq 2 -and $calls.Count -eq 1 -and $calls[0] -eq "pub-sweep|$($ids[1])" -and (Load-Ids $d 'pub-sweep').Count -eq 2) "$($calls -join ',') ids=$($ids -join ',') $($r.out)"
    $p = Pub $d
    Check 'T3 first configuration: no row for the older load' ($p.Count -eq 1 -and $p[0].LoadId -eq $ids[1] -and $p[0].Status -eq 'Complete')
    $rec = Lines $d.Record
    $parts = @($rec[0] -split '\|')
    Check 'T3 context: feed, load, mode replace, shape sweep, rows, GetRows callable twice, tenant name' ($parts[0] -eq 'pub-sweep' -and $parts[1] -eq "$($ids[1])" -and $parts[2] -eq 'replace' -and $parts[3] -eq 'sweep' -and $parts[4] -eq '2' -and $parts[5] -eq '2' -and $parts[6] -eq 'contoso') $rec[0]
    Check 'T3 context: tables with rowCount, empty keys and the columns including the engine columns' ($parts[7] -eq 'Pub_A:1:keys=:cols=_LoadId+_ItemKey+_CollectedUtc+Id+Name+Note;Pub_B:1:keys=:cols=_LoadId+_ItemKey+_CollectedUtc+Tag+LoadSeen') $parts[7]
    Check 'T3 context: start and end of the load as UTC text' ($parts[8] -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' -and $parts[9] -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$') "$($parts[8]) $($parts[9])"

    # a failing provider while loads pile up: the older failed load is Superseded by the newer one, only the newest is published later
    $d = New-Dep 't3b' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $d.Publish = Rec-Publish $d
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-sweep')                                          # load A: publish fails
    $r = Run $d @('pub-sweep')                                             # load B: A is retried (fails), then B arrives, A superseded, B fails
    $ids = Load-Ids $d 'pub-sweep'
    $p = Pub $d
    Check 'T3b sweep: the older failed load is Superseded when a newer complete load exists' ($ids.Count -eq 2 -and $p.Count -eq 2 -and $p[0].Status -eq 'Superseded' -and $p[0].Error -like '*newer complete load*' -and $p[1].Status -eq 'Failed') (($p | ConvertTo-Json -Compress))
    Remove-Item $d.Flag
    Remove-Item $d.Calls
    $r = Run $d @()
    $calls = Lines $d.Calls
    $p = Pub $d
    Check 'T3b sweep: the next run publishes the newest load only; the superseded one is never published' ($r.code -eq 0 -and $calls.Count -eq 1 -and $calls[0] -eq "pub-sweep|$($ids[1])" -and $p[0].Status -eq 'Superseded' -and $p[1].Status -eq 'Complete') "$($calls -join ',') $($r.out)"

    # ================================================================ T4 delta: every load in order, changes mode, nothing before the configuration
    $d = New-Dep 't4' @('pub-delta')
    $d.Coll = @{ 'pub-delta' = @{ ids = @(1, 2); v = 'a'; remove = @() } }
    $r0 = Run $d @('pub-delta')                                            # a baseline before the publisher exists
    $d.Publish = Rec-Publish $d
    $d.Coll = @{ 'pub-delta' = @{ ids = @(2, 3); v = 'b'; remove = @(1) } }
    $r1 = Run $d @('pub-delta')
    $d.Coll = @{ 'pub-delta' = @{ ids = @(4); v = 'c'; remove = @() } }
    $r2 = Run $d @('pub-delta')
    $ids = Load-Ids $d 'pub-delta'
    $rec = Lines $d.Record
    Check 'T4 delta: three complete loads; the one from before the configuration is not published, the next two are, in order' ($r0.code -eq 0 -and $r1.code -eq 0 -and $r2.code -eq 0 -and $ids.Count -eq 3 -and $rec.Count -eq 2 -and $rec[0].StartsWith("pub-delta|$($ids[1])|changes|delta|") -and $rec[1].StartsWith("pub-delta|$($ids[2])|changes|delta|")) "$($rec -join ' / ') $($r1.out)"
    $x = @($rec[0] -split '\|')
    Check 'T4 delta: mode changes, three rows (two changes and a removal), GetRows twice, identity as keys, _Removed among the columns' ($x[4] -eq '3' -and $x[5] -eq '3' -and $x[7] -eq 'Pub_D:3:keys=id:cols=_LoadId+_ItemKey+_CollectedUtc+_Removed+id+v') $rec[0]
    $p = Pub $d
    Check 'T4 delta: the baseline load has no Publish row' ($p.Count -eq 2 -and $p[0].LoadId -eq $ids[1] -and $p[1].LoadId -eq $ids[2] -and @($p | Where-Object Status -ne 'Complete').Count -eq 0) (($p | ConvertTo-Json -Compress))
    Check 'T4 delta: log lines name mode-free fields and the table' ($r1.out -match "INFO publish feed=pub-delta load=$($ids[1]) provider=rec.psm1 tables=Pub_D rows=3 ") $r1.out
    Check 'T4 the provider is named by its file name only in the log, never by its folder' ($r1.out -notmatch [regex]::Escape($provDir) -and $r1.out -notmatch $marker)

    # ================================================================ T5 visit: changes mode
    $d = New-Dep 't5' @('pub-visit')
    $d.Coll = @{ 'pub-visit' = @{ stamp = 's1' } }
    $d.Publish = Rec-Publish $d
    $r = Run $d @('pub-visit')
    $ids = Load-Ids $d 'pub-visit'
    $rec = Lines $d.Record
    $x = @($rec[0] -split '\|')
    Check 'T5 visit: the load is published in changes mode with the rows written in that load' ($r.code -eq 0 -and $ids.Count -eq 1 -and $rec.Count -eq 1 -and $x[2] -eq 'changes' -and $x[3] -eq 'visit' -and $x[4] -eq '2' -and $x[7] -eq 'Pub_V:2:keys=:cols=_LoadId+_ItemKey+_CollectedUtc+K+Stamp') "$($rec -join ' / ') $($r.out)"
    $d.Coll = @{ 'pub-visit' = @{ stamp = 's2' } }
    $null = Run $d @('pub-visit')
    $ids = Load-Ids $d 'pub-visit'; $rec = Lines $d.Record
    Check 'T5 visit: the second load follows, loads in LoadId order' ($ids.Count -eq 2 -and $rec.Count -eq 2 -and $rec[1].StartsWith("pub-visit|$($ids[1])|changes|")) ($rec -join ' / ')

    # ================================================================ T5b a visit load with an item in error ends Partial and is published; a Partial sweep is not
    $d = New-Dep 't5b' @('pub-visitx')
    $d.Coll = @{ 'pub-visitx' = @{ fail = $true; stamp = 'p1' } }
    $d.Publish = Rec-Publish $d
    $r = Run $d @('pub-visitx')
    $ld = Q $d 'SELECT LoadId, Status, "Rows" FROM "Load" WHERE Feed = ''pub-visitx'' ORDER BY LoadId'
    $rec = Lines $d.Record
    $x = @($rec[0] -split '\|')
    Check 'T5b visit: one item in error makes the load Partial; it is published in changes mode with only the finished item''s rows' ($r.code -eq 0 -and $ld.Count -eq 1 -and $ld[0].Status -eq 'Partial' -and $rec.Count -eq 1 -and $x[2] -eq 'changes' -and $x[4] -eq '1' -and $x[7] -like 'Pub_X:1:*') "$($ld | ConvertTo-Json -Compress) $($rec -join '/') $($r.out)"
    $d.Coll = @{ 'pub-visitx' = @{ fail = $false; stamp = 'p2' } }
    $r = Run $d @('pub-visitx')
    $ld = Q $d 'SELECT LoadId, Status FROM "Load" WHERE Feed = ''pub-visitx'' ORDER BY LoadId'
    $rec = Lines $d.Record
    $p = Pub $d
    Check 'T5b visit: a Partial load then a Complete load are published in LoadId order' ($ld.Count -eq 2 -and $ld[1].Status -eq 'Complete' -and $rec.Count -eq 2 -and $rec[0].StartsWith("pub-visitx|$($ld[0].LoadId)|") -and $rec[1].StartsWith("pub-visitx|$($ld[1].LoadId)|") -and $p.Count -eq 2 -and @($p | Where-Object Status -eq 'Complete').Count -eq 2) "$($rec -join '/')"
    # ordering across a Partial: it fails, the Complete load behind it waits
    $d = New-Dep 't5c' @('pub-visitx')
    $d.Coll = @{ 'pub-visitx' = @{ fail = $true; stamp = 'q1' } }
    $d.Publish = Rec-Publish $d @{ maxAttempts = 9 }
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-visitx')
    $d.Coll = @{ 'pub-visitx' = @{ fail = $false; stamp = 'q2' } }
    $null = Run $d @('pub-visitx')
    $p = Pub $d
    Check 'T5c visit: a Partial load that failed to publish holds back the Complete load after it' ($p.Count -eq 2 -and $p[0].Status -eq 'Failed' -and $p[1].Status -eq 'Pending') (($p | ConvertTo-Json -Compress))
    Remove-Item $d.Flag
    $r = Run $d @()
    Check 'T5c visit: then both go, the Partial one first' ((Lines $d.Record).Count -eq 2 -and @((Pub $d) | Where-Object Status -eq 'Complete').Count -eq 2) $r.out
    $f = (Q $d "SELECT * FROM Publish_Freshness WHERE Feed = 'pub-visitx'")[0]
    Check 'T5c Publish_Freshness of a visit feed looks at the newest Complete or Partial load' ($f.IsPublished -eq 1 -and $f.Owed -eq 0) ($f | ConvertTo-Json -Compress)

    $d = New-Dep 't5d' @('pub-sweep')
    $d.Publish = Rec-Publish $d
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'pg-sweep' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Pg_S'
        $l = Start-MggLoad -Store $s -Feed 'pg-sweep'
        $null = Write-MggRows -Store $s -Table 'Pg_S' -LoadId $l -Rows ([System.Collections.IDictionary[]]@([ordered]@{ A = 1 }))
        Complete-MggLoad -Store $s -LoadId $l -Status Partial
        $pub = Open-MggPublisher -Config (Rec-Publish $d) -ConfigDir $d.CfgDir -RepoDir $root -TenantName 'contoso' -Log { param($lv, $x) }
        Invoke-MggPublishFeed -Store $s -Publisher $pub -Collector @{ Name = 'pg-sweep'; Shape = 'sweep'; Tables = @('Pg_S'); Identity = $null }
        Check 'T5d a Partial sweep is not published' ((Lines $d.Calls).Count -eq 0 -and @(Invoke-MggQuery -Store $s -Sql 'SELECT 1 FROM Publish').Count -eq 0)
    } finally { Close-MggStore -Store $s }

    # ================================================================ T6 a provider that throws
    $d = New-Dep 't6' @('pub-sweep', 'pub-delta')
    $d.Coll = @{ 'pub-sweep' = @{ n = 2 }; 'pub-delta' = @{ ids = @(1); v = 'a'; remove = @() } }
    $d.Publish = Rec-Publish $d
    [IO.File]::WriteAllText($d.Flag, 'x')
    $r = Run $d @('pub-sweep', 'pub-delta')
    $ls = Load-Ids $d 'pub-sweep'; $ld = Load-Ids $d 'pub-delta'
    $p = Pub $d
    Check 'T6 failing provider: both loads are Complete, the exit code is 0, the run went on to the next feed' ($r.code -eq 0 -and $ls.Count -eq 1 -and $ld.Count -eq 1 -and $r.out -match 'INFO load feed=pub-delta ') "code=$($r.code) $($r.out)"
    Check 'T6 failing provider: Publish rows are Failed with attempts 1 and the error text' ($p.Count -eq 2 -and @($p | Where-Object { $_.Status -eq 'Failed' -and $_.Attempts -eq 1 -and $_.Error -like '*target unavailable*' }).Count -eq 2) (($p | ConvertTo-Json -Compress))
    Check 'T6 failing provider: one WARN publish line per load, and the settings are not in the log' (([regex]::Matches($r.out, 'WARN publish feed=')).Count -eq 2 -and $r.out -match 'result=Failed' -and $r.out -match 'target unavailable' -and $r.out -notmatch $marker -and (LogText $d) -notmatch $marker) $r.out
    Check 'T6 failing provider: the ledger is untouched (loads Complete, Feed_Freshness not stale)' ((Q $d "SELECT Status FROM ""Load"" WHERE Feed IN ('pub-sweep', 'pub-delta')").Count -eq 2 -and @((Q $d "SELECT Status FROM ""Load"" WHERE Feed IN ('pub-sweep', 'pub-delta')") | Where-Object Status -ne 'Complete').Count -eq 0)
    $f = (Q $d "SELECT * FROM Publish_Freshness WHERE Feed = 'pub-sweep'")[0]
    Check 'T6 Publish_Freshness shows the failure: not published, attempts, last error, one owed' ($f.IsPublished -eq 0 -and $f.PublishStatus -eq 'Failed' -and $f.Attempts -eq 1 -and $f.LastError -like '*target unavailable*' -and $f.Owed -eq 1) ($f | ConvertTo-Json -Compress)
    Remove-Item $d.Flag
    $r = Run $d @()
    $p = Pub $d
    Check 'T6 the next run retries first and succeeds: Complete, the attempt that failed is still counted' ($r.code -eq 0 -and @($p | Where-Object { $_.Status -eq 'Complete' -and $_.Attempts -eq 1 -and -not $_.Error }).Count -eq 2 -and (Lines $d.Record).Count -eq 2) "$($r.out) $(($p | ConvertTo-Json -Compress))"
    Check 'T6 the retry is logged as a published load' (([regex]::Matches($r.out, 'INFO publish feed=.* result=Complete')).Count -eq 2) $r.out

    # ================================================================ T7 maxAttempts
    $d = New-Dep 't7' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $d.Publish = Rec-Publish $d @{ maxAttempts = 2 }
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-sweep')                                          # attempt 1
    $null = Run $d @()                                                     # attempt 2 (the retry at the start)
    $r = Run $d @()                                                        # no third attempt
    $p = Pub $d
    Check 'T7 maxAttempts 2: left Failed after two attempts, not retried again' ((Lines $d.Calls).Count -eq 2 -and $p.Count -eq 1 -and $p[0].Status -eq 'Failed' -and $p[0].Attempts -eq 2 -and $r.code -eq 0 -and $r.out -notmatch '(INFO|WARN) publish') "calls=$((Lines $d.Calls).Count) $($r.out)"
    $d.Publish = Rec-Publish $d @{ maxAttempts = 3 }
    $null = Run $d @()
    Check 'T7 raising maxAttempts allows one more attempt' ((Lines $d.Calls).Count -eq 3 -and (Pub $d)[0].Attempts -eq 3)

    # ================================================================ T8 the changes rule: load N+1 waits for load N
    $d = New-Dep 't8' @('pub-delta')
    $d.Coll = @{ 'pub-delta' = @{ ids = @(1); v = 'a'; remove = @() } }
    $d.Publish = Rec-Publish $d @{ maxAttempts = 9 }
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-delta')                                          # load 1: fails
    $d.Coll = @{ 'pub-delta' = @{ ids = @(2); v = 'b'; remove = @() } }
    $null = Run $d @('pub-delta')                                          # load 2: load 1 is retried first and fails, load 2 waits
    $ids = Load-Ids $d 'pub-delta'
    $calls = Lines $d.Calls
    $p = Pub $d
    Check 'T8 load 2 is not handed over while load 1 is Failed and retryable' ($ids.Count -eq 2 -and @($calls | Where-Object { $_ -eq "pub-delta|$($ids[1])" }).Count -eq 0 -and $p.Count -eq 2 -and $p[0].Status -eq 'Failed' -and $p[0].Attempts -eq 2 -and $p[1].Status -eq 'Pending' -and $p[1].Attempts -eq 0) "calls=$($calls -join ',') $(($p | ConvertTo-Json -Compress))"
    Remove-Item $d.Flag; Remove-Item $d.Record -ErrorAction SilentlyContinue
    $d.Coll = @{ 'pub-delta' = @{ ids = @(3); v = 'c'; remove = @() } }
    $r = Run $d @('pub-delta')                                             # load 3: load 1, load 2, then load 3
    $ids = Load-Ids $d 'pub-delta'
    $rec = Lines $d.Record
    $p = Pub $d
    Check 'T8 once the provider works: load 1, then load 2, then load 3, none skipped' ($r.code -eq 0 -and $ids.Count -eq 3 -and $rec.Count -eq 3 -and $rec[0].StartsWith("pub-delta|$($ids[0])|") -and $rec[1].StartsWith("pub-delta|$($ids[1])|") -and $rec[2].StartsWith("pub-delta|$($ids[2])|") -and @($p | Where-Object Status -eq 'Complete').Count -eq 3) "$($rec -join ' / ') $($r.out)"

    # a load that used up its attempts does not hold the later ones back for ever
    $d = New-Dep 't8b' @('pub-delta')
    $d.Coll = @{ 'pub-delta' = @{ ids = @(1); v = 'a'; remove = @() } }
    $d.Publish = Rec-Publish $d @{ maxAttempts = 1 }
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-delta')                                          # load 1: attempt 1 of 1, fails
    Remove-Item $d.Flag
    $d.Coll = @{ 'pub-delta' = @{ ids = @(2); v = 'b'; remove = @() } }
    $null = Run $d @('pub-delta')
    $ids = Load-Ids $d 'pub-delta'
    $p = Pub $d
    Check 'T8b a Failed load that is out of attempts is left Failed; the next load is published' ($p.Count -eq 2 -and $p[0].Status -eq 'Failed' -and $p[1].Status -eq 'Complete' -and (Lines $d.Record).Count -eq 1) (($p | ConvertTo-Json -Compress))

    # ================================================================ T9 configuration errors stop the run before the first feed
    $d = New-Dep 't9' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $cases = @(
        @{ n = 'provider file not found'; p = @{ provider = '..\..\providers\nosuch.psm1' }; like = 'provider module not found' }
        @{ n = 'built-in name that does not exist'; p = @{ provider = 'nosuch' }; like = "no built-in publisher 'nosuch'" }
        @{ n = 'module without Publish-MggLoad'; p = @{ provider = '..\..\providers\nofn.psm1' }; like = 'Publish-MggLoad' }
        @{ n = 'Test-MggPublisher throws'; p = @{ provider = '..\..\providers\badtest.psm1'; settings = @{ x = 1 } }; like = 'cannot reach the target (test)' }
        @{ n = 'no provider'; p = @{ feeds = @('pub-sweep') }; like = "'provider' is missing" }
        @{ n = 'unknown key'; p = @{ provider = 'csv'; settings = @{ path = '..\o' }; maxAttemps = 3 }; like = "unknown key 'maxAttemps'" }
        @{ n = 'maxAttempts 0'; p = @{ provider = 'csv'; settings = @{ path = '..\o' }; maxAttempts = 0 }; like = "'maxAttempts'" }
        @{ n = 'csv without its path setting'; p = @{ provider = 'csv'; settings = @{ } }; like = "setting 'path' is required" }
    )
    foreach ($c in $cases) {
        $d.Publish = $c.p
        $r = Run $d @('pub-sweep')
        Check "T9 $($c.n): exit 2, message starts with publish:, no feed ran" ($r.code -eq 2 -and $r.out -match 'ERROR stop exit=2 reason="?publish: ' -and $r.out -like "*$($c.like)*" -and (Q $d 'SELECT LoadId FROM "Load"').Count -eq 0) "code=$($r.code) $($r.out)"
    }
    $d.Publish = @{ provider = 'csv'; settings = 'not an object' }
    $r = Run $d @('pub-sweep')
    Check 'T9 settings that is not an object: exit 2' ($r.code -eq 2 -and $r.out -match 'publish: ') $r.out
    $d.Publish = @{ provider = '..\..\providers\norows.psm1' }
    $r = Run $d @('pub-sweep')
    $p = Pub $d
    Check 'T9 a provider that returns no row count is a failed publish, not a failed run' ($r.code -eq 0 -and $p.Count -eq 1 -and $p[0].Status -eq 'Failed' -and $p[0].Error -like '*rows*') "$($r.out) $(($p | ConvertTo-Json -Compress))"

    # ================================================================ T10 the provider cannot shadow the engine
    $d = New-Dep 't10' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $d.Publish = @{ provider = '..\..\providers\shadow.psm1' }
    $r = Run $d @('pub-sweep')
    $p = Pub $d
    Check 'T10 a provider that exports Invoke-MggQuery and Write-MggLog changes nothing in the engine' ($r.code -eq 0 -and $p.Count -eq 1 -and $p[0].Status -eq 'Complete' -and $p[0].Rows -eq 7 -and $r.out -match 'INFO publish ') "$($r.out) $(($p | ConvertTo-Json -Compress))"
    $r = Run $d @('pub-sweep')
    Check 'T10 ...and the next run is clean too (the module is loaded again)' ($r.code -eq 0 -and (Pub $d).Count -eq 2) $r.out

    # ================================================================ T11 existing store without the Publish table
    $d = New-Dep 't11' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $null = Run $d @('pub-sweep')
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW Publish_Freshness'
    $null = Invoke-MggNonQuery -Store $s -Sql 'DROP TABLE Publish'
    $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Meta SET Value = '1' WHERE Key = 'SchemaVersion'"      # as a real old store has it
    $gone = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE name IN ('Publish', 'Publish_Freshness')").Count
    Close-MggStore -Store $s
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    $back = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE name IN ('Publish', 'Publish_Freshness')").Count
    $feeds = @(Invoke-MggQuery -Store $s -Sql 'SELECT Name FROM Feed').Count
    Close-MggStore -Store $s
    Check 'T11 a store made before the publish hook gains Publish and Publish_Freshness on open, nothing else changes' ($gone -eq 0 -and $back -eq 2 -and $feeds -ge 1)
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW Publish_Freshness'; $null = Invoke-MggNonQuery -Store $s -Sql 'DROP TABLE Publish'; $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Meta SET Value = '1' WHERE Key = 'SchemaVersion'"
    Close-MggStore -Store $s
    $d.Publish = Rec-Publish $d
    $r = Run $d @()
    Check 'T11 the runner on such a store, with a publisher: the table is back and the current state is published' ($r.code -eq 0 -and (Pub $d).Count -eq 1 -and (Pub $d)[0].Status -eq 'Complete') $r.out
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath -ReadOnly
    $ro = @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS N FROM Publish')[0].N
    Close-MggStore -Store $s
    Check 'T11 a read-only open of a store reads Publish without changing anything' ($ro -eq 1)

    # ================================================================ T12 the feeds filter
    $d = New-Dep 't12' @('pub-sweep', 'pub-delta')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 }; 'pub-delta' = @{ ids = @(1); v = 'a'; remove = @() } }
    $d.Publish = Rec-Publish $d @{ feeds = @('pub-sweep', 'nosuch-feed') }
    $r = Run $d @('pub-sweep', 'pub-delta')
    $p = Pub $d
    Check 'T12 feeds: only the named feed is published' ($r.code -eq 0 -and $p.Count -eq 1 -and $p[0].Feed -eq 'pub-sweep' -and (Lines $d.Calls).Count -eq 1) "$($r.out) $(($p | ConvertTo-Json -Compress))"
    Check 'T12 feeds: a name without a collector is a WARN, not an error' ($r.out -match 'WARN publish feed=nosuch-feed ') $r.out
    $r = Run $d @() -List
    Check 'T12 -List shows the feeds of the publisher' ($r.out -match 'Publisher: rec\.psm1, feeds: pub-sweep, nosuch-feed') $r.out

    # ================================================================ T13 purge: an owed load whose rows are removed becomes Superseded
    $d = New-Dep 't13'
    $s = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'pg-visit' -Shape visit -Connector graph -CadenceMinutes 60 -Tables 'Pg_V' -KeysSql "SELECT 'k1' AS ItemKey"
        $null = Sync-MggVisitItems -Store $s -Feed 'pg-visit' -Keys @('k1')
        $old = [datetime]::UtcNow.AddDays(-60)
        $l1 = Start-MggLoad -Store $s -Feed 'pg-visit' -NowUtc $old
        $null = Write-MggRows -Store $s -Table 'Pg_V' -LoadId $l1 -ItemKey 'k1' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ A = 1 }))
        $null = Set-MggVisitItem -Store $s -Feed 'pg-visit' -ItemKey 'k1' -Outcome Done -LoadId $l1
        Complete-MggLoad -Store $s -LoadId $l1 -Status Complete -Rows 1
        $l2 = Start-MggLoad -Store $s -Feed 'pg-visit' -NowUtc $old.AddMinutes(5)
        $null = Write-MggRows -Store $s -Table 'Pg_V' -LoadId $l2 -ItemKey 'k1' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ A = 2 }))
        $null = Set-MggVisitItem -Store $s -Feed 'pg-visit' -ItemKey 'k1' -Outcome Done -LoadId $l2
        Complete-MggLoad -Store $s -LoadId $l2 -Status Complete -Rows 1
        $l3 = Start-MggLoad -Store $s -Feed 'pg-visit'                      # a recent load that still has its rows and is owed
        $null = Write-MggRows -Store $s -Table 'Pg_V' -LoadId $l3 -ItemKey 'k1' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ A = 3 }))
        $null = Set-MggVisitItem -Store $s -Feed 'pg-visit' -ItemKey 'k1' -Outcome Done -LoadId $l3
        Complete-MggLoad -Store $s -LoadId $l3 -Status Complete -Rows 1
        foreach ($l in $l1, $l2, $l3) { $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO Publish (LoadId, Feed, Provider, Status, Attempts) VALUES ($l, 'pg-visit', 'csv', 'Pending', 0)" }
        $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Publish SET Status = 'Failed', Attempts = 2 WHERE LoadId = $l2"
        $deleted = Remove-MggOldLoads -Store $s -KeepDays 30
        $rows = @(Invoke-MggQuery -Store $s -Sql 'SELECT LoadId, Status, Error FROM Publish ORDER BY LoadId')
        Check 'T13 purge: the rows of the two old loads are gone (behaviour of the purge unchanged)' ($deleted -eq 2) "deleted=$deleted"
        Check 'T13 purge: owed publishes (Pending, Failed) whose rows were purged become Superseded with a reason' ($rows[0].Status -eq 'Superseded' -and $rows[0].Error -like '*removed*' -and $rows[1].Status -eq 'Superseded') (($rows | ConvertTo-Json -Compress))
        Check 'T13 purge: an owed load that still has its rows stays owed' ($rows[2].Status -eq 'Pending')
        $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Publish SET Status = 'Complete' WHERE LoadId = $l1"
    } finally { Close-MggStore -Store $s }

    # ================================================================ T14 loop: a failed publish is not tried on every pass
    $d = New-Dep 't14' @('pub-sweep')
    $d.Coll = @{ 'pub-sweep' = @{ n = 1 } }
    $d.Publish = Rec-Publish $d
    [IO.File]::WriteAllText($d.Flag, 'x')
    $null = Run $d @('pub-sweep')                                          # the load completes, its publish fails
    # a looping runner passes RetryAfterMinutes 10 on its later passes: tested on the function, a loop test would need a clock
    $store = Open-MggStore -Path $d.Db -DriverPath $DriverPath
    try {
        $pub = Open-MggPublisher -Config (Rec-Publish $d) -ConfigDir $d.CfgDir -RepoDir $root -TenantName 'contoso' -Log { param($l, $x) }
        $col = Read-MggCollectorFile -Path (Join-Path $colDir 'pub-sweep.ps1')
        $before = (Lines $d.Calls).Count
        Invoke-MggPublishFeed -Store $store -Publisher $pub -Collector $col -RetryAfterMinutes 10
        Check 'T14 back-off: a publish that failed just now is not tried again when 10 minutes must pass' ((Lines $d.Calls).Count -eq $before)
        Invoke-MggPublishFeed -Store $store -Publisher $pub -Collector $col -RetryAfterMinutes 0
        Check 'T14 back-off 0: it is tried at once' ((Lines $d.Calls).Count -eq $before + 1)
    } finally { Close-MggStore -Store $store }
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
exit $script:fail
