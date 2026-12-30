# Test-Demo.ps1 - the demo store (tools\New-MggDemoStore.ps1), and what the engine does on a store marked "demo": true (docs\demo-store.md).
# Builds a SMALL demo store (-Scale 0.5) in a temporary folder, then checks: the build output, the config it writes, that the store carries no real machine name or user name,
# that the ledger, the landed tables and the visit items agree, that every Failed or Parked item has a reason, that the runner refuses a demo config and the console shows a banner,
# refuses the POSTs that start collection and shows no real machine name on any page or API answer. Also the store rule behind "a parked item carries a reason".
# No tenant call, no network other than the loopback port of the console it starts. Needs the SQLite driver in lib\sqlite. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
. (Join-Path $PSScriptRoot 'NameToken.ps1')      # Test-NameToken: the machine and user name count only as a whole token (not inside a word such as lastEventsRead)
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
Add-Type -AssemblyName System.Net.Http
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demotest-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$machine = [Environment]::MachineName; $user = [Environment]::UserName
$console = $null
try {
    # ------------------------------------------------------------ the build: output, config
    $db = Join-Path $tmp 'demo.db'; $cfgPath = Join-Path $tmp 'demo.json'
    $out = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $db -Scale 0.5 -WriteConfig $cfgPath 2>&1 | Out-String
    $code = $LASTEXITCODE
    $lines = @($out -split "\r?\n" | Where-Object { $_.Trim() })
    Check 'B1 the build succeeds' ($code -eq 0 -and (Test-Path -LiteralPath $db)) "exit=$code $out"
    Check 'B2 default output is short: under 15 lines, a summary, the planted faults in one line, then the Next commands' ($lines.Count -lt 15 -and ($out -match '\d+ tables with rows, [\d,]+ rows, built in \d+ s') -and ($out -match 'planted faults') -and ($out -match 'Next:') -and ($out.IndexOf('planted faults') -lt $out.IndexOf('Next:'))) "lines=$($lines.Count)`n$out"
    Check 'B3 default output has no per-table list and no per-area progress lines' ($out -notmatch '(?m)^landed ' -and $out -notmatch '(?m)^install ' -and $out -notmatch '(?m)^Mgg_|^Graph_|^Exo_|^Spo_') $out
    $cfgText = [IO.File]::ReadAllText($cfgPath); $cfg = $cfgText | ConvertFrom-Json -AsHashtable
    Check 'B4 the written config says "demo": true and keeps the example values (tenant contoso)' ($cfg['demo'] -eq $true -and $cfg['tenantName'] -eq 'contoso') $cfgText
    $cfgNoDb = ($cfgText -replace '(?m)^\s*"database":.*$', '').ToLowerInvariant()      # the store path must be real (it may sit under the operator's profile); nothing else may name the machine or the user
    Check 'B5 the written config carries no machine name and no user name (the store path apart)' (-not (Test-NameToken $cfgNoDb $machine) -and ($user.Length -lt 5 -or -not (Test-NameToken $cfgNoDb $user))) "machine=$machine"
    Check 'B5 the store path is the only line of the config that may be real' ($cfgText -match '(?m)^\s*"database":')
    $out2 = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output (Join-Path $tmp 'tables.db') -Data Sites -Report sites -ShowTables 2>&1 | Out-String
    Check 'B7 no line of either build starts with FAILED (a pack that did not install or keep, the findings loop), at scale 0.5 and at the default scale, and the config was written' (($out -notmatch '(?m)^FAILED') -and ($out2 -notmatch '(?m)^FAILED') -and (Test-Path -LiteralPath $cfgPath)) ((($out + $out2) -split "\r?\n" | Where-Object { $_ -match 'FAILED' }) -join ' | ')
    Check 'B6 -ShowTables lists the rows per table and the progress' ($out2 -match '(?m)^landed Sites' -and $out2 -match '(?m)^Spo_Site\w*\s+\d+') $out2
    # B7 the Groups area plants faults on about 70 security groups; at the smallest supported scale an unlucky seed used to leave too few and the build stopped (seed 202, DemoGroups.ps1). Three seeds, smallest scale.
    foreach ($sd in 202, 1, 7) {
        $o7 = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output (Join-Path $tmp "g$sd.db") -Seed $sd -Scale 0.5 -Data Groups -Report groups 2>&1 | Out-String
        Check "B7 seed $sd at scale 0.5: the Groups area builds (exit 0)" ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath (Join-Path $tmp "g$sd.db"))) $o7
    }
    $o8 = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output (Join-Path $tmp 'tiny.db') -Scale 0.3 -Data Groups -Report groups 2>&1 | Out-String
    Check 'B7 a scale below the supported minimum is refused with a clear message (exit 2)' ($LASTEXITCODE -eq 2 -and $o8 -match 'too small') $o8

    # ------------------------------------------------------------ the store: no real host or user, ledger and tables agree
    $s = Open-MggStore -Path $db -DriverPath $driver -ReadOnly
    function Q([string]$Sql, $P = @{}) { @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $P) }
    $leak = [System.Collections.Generic.List[string]]::new()
    $needles = @($machine, $user | Where-Object { $_ -and $_.Length -ge 5 } | Select-Object -Unique)
    foreach ($t in (Q "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")) {
        $cols = @(Q ('SELECT name, type FROM pragma_table_info(''' + $t.name + ''')') | Where-Object { $_.type -match 'TEXT|CHAR|CLOB|^$' } | ForEach-Object name)
        foreach ($c in $cols) { foreach ($n in $needles) {
            # candidates by substring in SQL, then only the values that hold the name as a whole token count (a name inside a word is no leak)
            $hit = @(Q ('SELECT DISTINCT "' + $c + '" AS v FROM "' + $t.name + '" WHERE instr(lower("' + $c + '"), lower(@n)) > 0 LIMIT 5000') @{ n = $n } | Where-Object { Test-NameToken ([string]$_.v) $n }).Count
            if ($hit -gt 0) { $leak.Add("$($t.name).$c has $hit row(s) with the real machine or user name") }
        } }
    }
    Check 'H1 no table of the demo store holds the real machine name or user name' ($leak.Count -eq 0) ($leak -join '; ')
    # H3 the RAW BYTES of the store file, its WAL and side files: names that were written and replaced stay in free pages, where a table scan cannot see them
    function Find-NameBytes([string]$File, [string[]]$Names) {
        if (-not (Test-Path -LiteralPath $File)) { return @() }
        $bytes = [IO.File]::ReadAllBytes($File); $found = [System.Collections.Generic.List[string]]::new()
        foreach ($n in $Names) {
            foreach ($variant in $n, $n.ToUpperInvariant(), $n.ToLowerInvariant()) {
                foreach ($enc in @(@('UTF-8', [Text.Encoding]::UTF8), @('UTF-16LE', [Text.Encoding]::Unicode))) {
                    $pat = $enc[1].GetBytes($variant); $i = [array]::IndexOf($bytes, $pat[0], 0)
                    while ($i -ge 0 -and $i -le $bytes.Length - $pat.Length) {
                        $ok = $true; for ($k = 1; $k -lt $pat.Length; $k++) { if ($bytes[$i + $k] -ne $pat[$k]) { $ok = $false; break } }
                        if ($ok -and (Test-NameTokenAtByte $bytes $i $pat.Length $(if ($enc[0] -eq 'UTF-16LE') { 2 } else { 1 }))) { $found.Add("$([IO.Path]::GetFileName($File)): '$variant' as $($enc[0]) at byte $i"); break }
                        $i = [array]::IndexOf($bytes, $pat[0], $i + 1)
                    }
                }
            }
        }
        $found | Select-Object -Unique
    }
    # ------------------------------------------------------------ the cases planted for the report pages, and the bugs they stand beside
    function One1([string]$Sql) { $r = Q $Sql; if ($r.Count) { $r[0].PSObject.Properties | Select-Object -First 1 -ExpandProperty Value } }
    Check 'P1 one control is set up for the apps pack: ControlCount 1 and one row in App_Control' ((One1 'SELECT ControlCount FROM App_PackStatus') -eq 1 -and (One1 'SELECT COUNT(*) FROM App_Control') -eq 1)
    Check 'P2 one registered application has an empty implicit-grant flag: it reads Not known, never Not allowed' ((One1 "SELECT COUNT(*) FROM App_Inventory WHERE ApplicationId IS NOT NULL AND ImplicitAccessToken IS NULL AND ImplicitAccessTokenLabel = 'Not known'") -ge 1)
    Check 'P3 an audience change on an application: App_Change has a row of the field Sign-in audience with the audience words, ChangeWord changed' ((One1 "SELECT COUNT(*) FROM App_Change WHERE Field = 'Sign-in audience' AND ChangeWord = 'changed' AND OldValue IN ('This organisation only', 'Any organisation') AND NewValue IN ('This organisation only', 'Any organisation')") -ge 1)
    Check 'P4 the nine licensing groups are in the group list, and Group_UsedFor has licence rows for them' ((One1 "SELECT COUNT(*) FROM Group_Directory WHERE DisplayName LIKE 'LIC-%'") -eq 9 -and (One1 "SELECT COUNT(*) FROM Group_UsedFor WHERE Use = 'Licence'") -ge 7)
    Check 'P5 the demo carries no real name in the new rows: the licensing groups and the control are contoso only' ((One1 "SELECT COUNT(*) FROM Setup_Control WHERE Reference NOT LIKE 'Contoso%'") -eq 0)
    Check 'BG1 App_Control and Licence_PriceRow are kept tables, and a statement may read each of them twice' ((One1 "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name IN ('App_Control', 'Licence_PriceRow')") -eq 2 -and (One1 'SELECT (SELECT COUNT(*) FROM App_Control) + (SELECT COUNT(*) FROM App_Control) + (SELECT COUNT(*) FROM Licence_PriceRow) + (SELECT COUNT(*) FROM Licence_PriceRow)') -ge 2)
    Check 'BG2 Site_Setting.DataDate is the date of the newest complete load of the feeds the sites pack reads, and the sites pack has no feedless row in Mgg_PackFreshness' ((One1 'SELECT DataDate FROM Site_Setting') -ceq (One1 "SELECT substr(MAX(l.EndedUtc), 1, 10) FROM ""Load"" l WHERE l.Status = 'Complete' AND l.Feed IN (SELECT Feed FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NOT NULL AND Evidence = 0)") -and (One1 "SELECT COUNT(*) FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NULL") -eq 0)
    Close-MggStore -Store $s; $s = $null

    # ------------------------------------------------------------ the change cases: -ChangeCase FullLatest and SingleLoad (the four packs with a changes topic say "cannot be compared")
    foreach ($case in 'FullLatest', 'SingleLoad') {
        $cdb = Join-Path $tmp "case-$case.db"
        $oc = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $cdb -Scale 0.5 -ChangeCase $case -Data 'Identity,Groups,Sites,Mailboxes,Apps' -Report 'mailboxes,identity,groups,sites,apps' 2>&1 | Out-String
        Check "C1 -ChangeCase $case builds" ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $cdb)) $oc
        if (Test-Path -LiteralPath $cdb) {
            $cs = Open-MggStore -Path $cdb -DriverPath $driver -ReadOnly
            try {
                foreach ($lv in 'Mailbox_AccessChange', 'Identity_TierChange', 'Identity_UserChange', 'Group_Change', 'Site_Change', 'App_Change') {
                    Check "C3 [$case] $lv has no row (a list of changes is empty when the newest load is a full load or there is one load only)" ([long]@(Invoke-MggQuery -Store $cs -Sql "SELECT COUNT(*) AS N FROM $lv")[0].N -eq 0) "$lv"
                }
                $ap = @(Invoke-MggQuery -Store $cs -Sql "SELECT State, Figure, Unit, Sentence FROM App_Status WHERE Topic = 'changes'")
                Check "C2 [$case] App_Status changes: neutral, no Figure, no Unit, says it cannot be compared" ($ap.Count -eq 1 -and $ap[0].State -eq 'neutral' -and $null -eq $ap[0].Figure -and $null -eq $ap[0].Unit -and $ap[0].Sentence -match 'cannot be compared') ($ap | ConvertTo-Json -Compress)
                foreach ($v in 'Mailbox', 'Identity', 'Group', 'Site') {
                    $row = @(Invoke-MggQuery -Store $cs -Sql "SELECT State, Figure, Sentence FROM ${v}_Status WHERE Topic = 'changes'")
                    Check "C2 [$case] ${v}_Status changes: neutral, no Figure, says it cannot be compared (never zero changes)" ($row.Count -eq 1 -and $row[0].State -eq 'neutral' -and $null -eq $row[0].Figure -and $row[0].Sentence -match 'cannot be compared') ($row | ConvertTo-Json -Compress)
                }
            } finally { Close-MggStore -Store $cs }
        }
    }
    $raw = @(foreach ($x in '', '-wal', '-shm', '-journal') { Find-NameBytes "$db$x" $needles })
    $dbHdr = [IO.File]::ReadAllBytes($db)[0..99]
    $freelist = [BitConverter]::ToUInt32(@($dbHdr[35], $dbHdr[34], $dbHdr[33], $dbHdr[32]), 0)       # header bytes 32..35: first freelist trunk page; 36..39: number of free pages
    $freePages = [BitConverter]::ToUInt32(@($dbHdr[39], $dbHdr[38], $dbHdr[37], $dbHdr[36]), 0)
    Check 'H3 the raw bytes of the store file, its WAL and side files hold neither the machine name nor the user name (UTF-8 and UTF-16LE, any case)' ($raw.Count -eq 0 -and $needles.Count -ge 1) ($raw -join '; ')
    Check 'H3 the finished store has no free pages (it was rebuilt with VACUUM as the last step)' ($freePages -eq 0) "free pages=$freePages"
    Check 'H3 no -wal, -shm or -journal file is left beside the store' (-not (Test-Path -LiteralPath "$db-journal") -and (-not (Test-Path -LiteralPath "$db-wal") -or (Get-Item -LiteralPath "$db-wal").Length -eq 0)) ''
    # the scanner has teeth: plant a name, replace it, and the old page still shows it until VACUUM
    $plant = Join-Path $tmp 'plant.db'
    $ps0 = Open-MggStore -Path $plant -DriverPath $driver
    try {
        $null = Invoke-MggNonQuery -Store $ps0 -Sql 'CREATE TABLE Probe (Id INTEGER PRIMARY KEY, Host TEXT)'
        foreach ($i in 1..40) { $null = Invoke-MggNonQuery -Store $ps0 -Sql 'INSERT INTO Probe (Host) VALUES (@h)' -Parameters @{ h = $machine } }
        $null = Invoke-MggNonQuery -Store $ps0 -Sql 'PRAGMA wal_checkpoint(TRUNCATE)'
        $null = Invoke-MggNonQuery -Store $ps0 -Sql 'DELETE FROM Probe'
        $null = Invoke-MggNonQuery -Store $ps0 -Sql 'INSERT INTO Probe (Host) VALUES (''CONTOSO-GRID-1'')'
        $null = Invoke-MggNonQuery -Store $ps0 -Sql 'PRAGMA wal_checkpoint(TRUNCATE)'
    } finally { Close-MggStore -Store $ps0 }
    $before = @(foreach ($x in '', '-wal') { Find-NameBytes "$plant$x" @($machine) })
    $ps0 = Open-MggStore -Path $plant -DriverPath $driver
    try { $null = Invoke-MggNonQuery -Store $ps0 -Sql 'VACUUM'; $null = Invoke-MggNonQuery -Store $ps0 -Sql 'PRAGMA wal_checkpoint(TRUNCATE)' } finally { Close-MggStore -Store $ps0 }
    $after = @(foreach ($x in '', '-wal') { Find-NameBytes "$plant$x" @($machine) })
    Check 'H3 the byte scanner finds a machine name that was written and then deleted (free page), and finds nothing after VACUUM' ($before.Count -ge 1 -and $after.Count -eq 0) "before=$($before -join ',') after=$($after -join ',')"
    $s = Open-MggStore -Path $db -DriverPath $driver -ReadOnly
    # H3b the config the builder wrote and the Meta rows: the real names appear only in the store path of the config
    $cfgRaw = [IO.File]::ReadAllText($cfgPath)
    Check 'H3 the written config holds no real machine name (the store path may name the operator''s folder)' (-not (Test-NameToken ($cfgRaw -replace '(?m)^\s*"database":.*$', '') $machine))
    $hosts = @(Q 'SELECT DISTINCT Host FROM "Load" WHERE Host IS NOT NULL' | ForEach-Object Host)
    # W1 the engine record agrees with the ledger: no load has more minutes in calls or in waits than it lasted (the load record has no worker count: times 1), and a refused load ran visibly longer than a calm one
    $lm = @(Q 'SELECT h.LoadId, (julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 1440.0 AS DurMin, SUM(h.LatencySumMs) / 60000.0 AS CallMin, SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec) / 60.0 AS WaitMin, SUM(h.Throttled) AS Thr FROM HttpMinute h INNER JOIN "Load" l ON l.LoadId = h.LoadId WHERE h.LoadId > 0 AND l.EndedUtc IS NOT NULL GROUP BY h.LoadId')
    $lmBad = @($lm | Where-Object { [double]$_.CallMin -gt [double]$_.DurMin + 0.001 -or [double]$_.WaitMin -gt [double]$_.DurMin + 0.001 } | ForEach-Object { "load $($_.LoadId): $([math]::Round([double]$_.DurMin, 1)) min, calls $([math]::Round([double]$_.CallMin, 1)), waits $([math]::Round([double]$_.WaitMin, 1))" })
    Check 'W1 no demo load has call minutes or wait minutes above its duration' ($lm.Count -gt 0 -and $lmBad.Count -eq 0) ($lmBad -join '; ')
    $thrL = @($lm | Where-Object { [long]$_.Thr -gt 0 }); $calmL = @($lm | Where-Object { [long]$_.Thr -eq 0 })
    $avg = { param($a) if ($a.Count) { ($a | ForEach-Object { [double]$_.DurMin } | Measure-Object -Average).Average } else { 0 } }
    Check 'W2 a refused demo load lasts visibly longer than a calm one (on average)' ($thrL.Count -gt 0 -and $calmL.Count -gt 0 -and (& $avg $thrL) -gt 1.5 * (& $avg $calmL)) "refused $($thrL.Count) avg $(& $avg $thrL), calm $($calmL.Count) avg $(& $avg $calmL)"
    $registered = @(Q 'SELECT Name FROM "Host"' | ForEach-Object Name)
    Check 'H2 every host named by a load is an invented host, and it is in the host list' ($hosts.Count -gt 0 -and @($hosts | Where-Object { $_ -notin $registered }).Count -eq 0 -and @($hosts | Where-Object { $_ -notlike 'CONTOSO-*' }).Count -eq 0) "loads: $($hosts -join ',') list: $($registered -join ',')"
    $noTable = @(Q 'SELECT f.Name FROM Feed f WHERE EXISTS (SELECT 1 FROM "Load" l WHERE l.Feed = f.Name AND l.Status = ''Complete'' AND COALESCE(l."Rows", 0) > 0) AND NOT EXISTS (SELECT 1 FROM FeedTable t WHERE t.Feed = f.Name)' | ForEach-Object Name)
    Check 'R1 no feed reports rows in the ledger while none of its tables is landed (the console would say "Rows not landed")' ($noTable.Count -eq 0) ($noTable -join ', ')
    $emptyVisit = @(Q 'SELECT f.Name FROM Feed f WHERE f.Shape = ''visit'' AND EXISTS (SELECT 1 FROM FeedTable t WHERE t.Feed = f.Name) AND ((SELECT COUNT(*) FROM VisitItem v WHERE v.Feed = f.Name AND v.Present = 1) = 0)' | ForEach-Object Name)
    Check 'V1 every visit feed with rows in its tables has items present' ($emptyVisit.Count -eq 0) ($emptyVisit -join ', ')
    # I1 the demo store has the join-key indexes the engine builds for a real load: for every collector header's `indexes:` whose table and columns exist, the index
    #    Get-MggIndexSql makes (IX_<Table>_Key_<cols>) is on the table, and the store holds no engine-named (_Key_) index beyond those (a store built without them ran views 40x slower at scale 5)
    $want = [System.Collections.Generic.List[string]]::new(); $feedShape = @{}
    foreach ($f in (Q 'SELECT Name, Shape FROM Feed')) { $feedShape[$f.Name] = $f.Shape }
    foreach ($cf in Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter *.ps1) {
        $c = Read-MggCollectorFile -Path $cf.FullName
        foreach ($d in @($c.Indexes)) {
            if (-not $d) { continue }
            $have = @(Q ('SELECT name FROM pragma_table_info(''' + $d.Table + ''')') | ForEach-Object name)
            if ($have.Count -eq 0 -or @($d.Columns | Where-Object { $_ -notin $have }).Count -gt 0) { continue }
            $want.Add((Get-MggIndexSql -Table $d.Table -Columns $d.Columns -Shape $feedShape[$c.Name]).Name)
        }
    }
    $got = @(Q "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'IX\_%\_Key\_%' ESCAPE '\'" | ForEach-Object name)
    Check 'I1 the demo store has exactly the join-key indexes the engine builds from the collector headers' ($want.Count -gt 20 -and @($want | Where-Object { $_ -notin $got }).Count -eq 0 -and @($got | Where-Object { $_ -notin $want }).Count -eq 0) ("missing: " + (@($want | Where-Object { $_ -notin $got }) -join ', ') + " extra: " + (@($got | Where-Object { $_ -notin $want }) -join ', '))
    $noDone = @(Q 'SELECT f.Name FROM Feed f WHERE f.Shape = ''visit'' AND EXISTS (SELECT 1 FROM "Load" l WHERE l.Feed = f.Name AND l.Status = ''Complete'') AND NOT EXISTS (SELECT 1 FROM VisitItem v WHERE v.Feed = f.Name AND v.Status = ''Done'')' | ForEach-Object Name)
    Check 'V2 every visit feed with a complete load has done items' ($noDone.Count -eq 0) ($noDone -join ', ')
    foreach ($f in 'graph-team-channels', 'graph-team-channel-members', 'graph-team-settings', 'exo-dynamic-distribution-group-members') {
        $n = (Q 'SELECT COUNT(*) AS n FROM VisitItem WHERE Feed = @f AND Present = 1' @{ f = $f })[0].n
        Check "V3 $f has items present" ($n -gt 0) "present=$n"
    }
    $bad = @(Q 'SELECT Feed, ItemKey, Status FROM VisitItem WHERE Status IN (''Parked'', ''Failed'') AND (Error IS NULL OR TRIM(Error) = '''')')
    $parked = (Q 'SELECT COUNT(*) AS n FROM VisitItem WHERE Status = ''Parked''')[0].n
    Check 'I1 every Parked or Failed item of the demo store carries a reason (and there are some parked ones)' ($bad.Count -eq 0 -and $parked -gt 0) "withoutReason=$($bad.Count) parked=$parked"
    $mk = Get-MggDemoMarker -Store $s
    Check 'M1 the built store carries the demo marker, readable through the provider seam (Get-MggMeta key DemoMarker): demo, built-at time, generator version' ($mk -and $mk.Demo -eq $true -and $mk.BuiltUtc -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' -and $mk.Generator -match [regex]::Escape((Get-MggProduct).Version) -and (Get-MggMeta -Store $s -Key 'DemoMarker') -match '"demo":true') ($mk | Out-String)
    Close-MggStore -Store $s
    $realDb = Join-Path $tmp 'real.db'
    $sr = Open-MggStore -Path $realDb -DriverPath $driver
    try { Register-MggFeed -Store $sr -Name 'real-feed' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Real_Table'); $realMarker = Get-MggDemoMarker -Store $sr } finally { Close-MggStore -Store $sr }
    Check 'M2 a real store (engine-made, fixture feed) has no marker: nothing in the engine sets it' ($null -eq $realMarker)
    $setCallers = @(Get-ChildItem -LiteralPath $root -Recurse -File -Include *.ps1, *.psm1 | Where-Object { $_.FullName -notmatch '\\(tests|lib\\sqlite)\\' -and [IO.File]::ReadAllText($_.FullName) -match 'Set-MggDemoMarker' } | ForEach-Object { $_.FullName.Substring($root.Length + 1) })
    Check 'M3 only the demo builder calls Set-MggDemoMarker (and Mgg.Store.psm1 defines it); no function removes the marker' (($setCallers | Sort-Object) -join ',' -eq 'src\lib\Mgg.Store.psm1,tools\New-MggDemoStore.ps1' -and (Select-String -Path (Join-Path $root 'src\*.ps1'), (Join-Path $root 'src\lib\*.psm1'), (Join-Path $root 'src\lib\providers\*.psm1'), (Join-Path $root 'tools\*.ps1') -Pattern 'Remove-MggMeta[^\r\n]*DemoMarker|Remove-MggDemoMarker|DELETE FROM Meta[^\r\n]*DemoMarker' -ErrorAction SilentlyContinue).Count -eq 0) ($setCallers -join ',')

    # ------------------------------------------------------------ the store rule: a parked item always carries a reason
    $db2 = Join-Path $tmp 'rule.db'
    $s2 = Open-MggStore -Path $db2 -DriverPath $driver
    try {
        Register-MggFeed -Store $s2 -Name 'rule-visit' -Shape visit -Connector graph -CadenceMinutes 60 -Tables @('Rule_Visit') -MaxAttempts 2
        $null = Sync-MggVisitItems -Store $s2 -Feed 'rule-visit' -Keys @('a', 'b', 'c')
        $lid = Start-MggLoad -Store $s2 -Feed 'rule-visit'
        $r1 = Set-MggVisitItem -Store $s2 -Feed 'rule-visit' -ItemKey 'a' -Outcome Error -LoadId $lid -Error ''
        $r2 = Set-MggVisitItem -Store $s2 -Feed 'rule-visit' -ItemKey 'a' -Outcome Error -LoadId $lid
        Check 'I2 an Error outcome with no text parks the item after its attempts, with a reason' ($r2.Status -eq 'Parked' -and -not [string]::IsNullOrWhiteSpace($r2.Error) -and $r1.Status -eq 'Queued' -and -not [string]::IsNullOrWhiteSpace($r1.Error)) "r1=$($r1.Status)/$($r1.Error) r2=$($r2.Status)/$($r2.Error)"
        $r3 = Set-MggVisitItem -Store $s2 -Feed 'rule-visit' -ItemKey 'b' -Outcome Fail -LoadId $lid
        $r4 = Set-MggVisitItem -Store $s2 -Feed 'rule-visit' -ItemKey 'c' -Outcome Retry -LoadId $lid
        Check 'I3 Fail and Retry with no text carry a reason too' ($r3.Status -eq 'Failed' -and $r3.Error -and $r4.Error) "fail=$($r3.Error) retry=$($r4.Error)"
        $r5 = Set-MggVisitItem -Store $s2 -Feed 'rule-visit' -ItemKey 'b' -Outcome Error -LoadId $lid -Error 'the service answered 500'
        Check 'I4 a given reason is kept as it is' ($r5.Error -eq 'the service answered 500') $r5.Error
    } finally { Close-MggStore -Store $s2 }

    # ------------------------------------------------------------ the runner on a demo config
    $r = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgPath -Once 2>&1 | Out-String; $c1 = $LASTEXITCODE
    Check 'D1 the runner refuses a demo config (it says demo store): exit 6, a clear message' ($c1 -eq 6 -and $r -match 'demo store' -and $r -match 'nothing is collected') "exit=$c1 $r"
    $r = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgPath -Feed 'graph-teams' 2>&1 | Out-String; $c2 = $LASTEXITCODE
    Check 'D2 -Feed <name> and -Loop are refused too' ($c2 -eq 6) "exit=$c2 $r"
    $r = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgPath -Loop 2>&1 | Out-String; $c2b = $LASTEXITCODE
    Check 'D2 -Loop is refused' ($c2b -eq 6) "exit=$c2b $r"
    $r = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgPath -List 2>&1 | Out-String; $c3 = $LASTEXITCODE
    Check 'D3 -List still works on a demo config' ($c3 -eq 0 -and @($r -split "\r?\n" | Where-Object { $_.Trim() })[0] -ceq (Get-MggProduct).FooterText -and $r -match 'graph-team-channels' -and $r -match 'Visit feeds') "exit=$c3"
    $db3 = Join-Path $tmp 'copy.db'; Copy-Item -LiteralPath $db -Destination $db3      # a demo store (it carries the marker), reached by a hand-made config
    function New-PlainConfig([string]$Name, [string]$Database, $DemoValue) {
        $c = $cfg.Clone(); $c.Remove('demo'); if ($null -ne $DemoValue) { $c['demo'] = $DemoValue }
        $c['database'] = $Database; $c['paths'] = @{ logs = (Join-Path $tmp "$Name-logs") }; $pth = Join-Path $tmp "$Name.json"
        [IO.File]::WriteAllText($pth, ($c | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false)); $pth
    }
    $noFlagPath = New-PlainConfig 'noflag' $db3 $null
    $falsePath = New-PlainConfig 'false' $db3 $false
    $realPath = New-PlainConfig 'real' $realDb $null
    $runner = Join-Path $root 'src\Invoke-Mgg.ps1'
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $noFlagPath -Once 2>&1 | Out-String; $c4 = $LASTEXITCODE
    Check 'D4 a config WITHOUT the demo flag that points at a demo store: the runner exits 6 (the marker in the store), and says demo mode comes from the store' ($c4 -eq 6 -and $r -match 'demo store' -and $r -match 'from: store' -and $r -match 'nothing is collected') "exit=$c4 $r"
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $noFlagPath -Feed 'graph-teams' 2>&1 | Out-String; $c4b = $LASTEXITCODE
    Check 'D4 ... also for -Feed <name>' ($c4b -eq 6) "exit=$c4b $r"
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $falsePath -Once 2>&1 | Out-String; $c5 = $LASTEXITCODE
    Check 'D5 "demo": false + a demo store: still a demo (exit 6, from the store): the marker wins' ($c5 -eq 6 -and $r -match 'from: store') "exit=$c5 $r"
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $cfgPath -Once 2>&1 | Out-String
    Check 'D5 "demo": true + the marker: the source is "both"' ($LASTEXITCODE -eq 6 -and $r -match 'from: both') $r
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $noFlagPath -List 2>&1 | Out-String
    Check 'D6 -List on the demo store behind the plain config works and names the source (store); on the demo config it says config... both' ($LASTEXITCODE -eq 0 -and $r -match 'demo mode from: store' -and $r -match 'graph-team-channels') $r
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $cfgPath -List 2>&1 | Out-String
    Check 'D6 ... and "both" with the flag in the config as well' ($LASTEXITCODE -eq 0 -and $r -match 'demo mode from: both') $r
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $realPath -Feed 'no-such-feed' 2>&1 | Out-String; $c6 = $LASTEXITCODE
    Check 'D7 a real store without the flag is not a demo: the runner is not refused as one (it fails later, on the unknown feed)' ($c6 -ne 6 -and $r -notmatch 'demo store|demo mode') "exit=$c6 $r"
    $r = & $pwsh -NoProfile -File $runner -ConfigPath $realPath -List 2>&1 | Out-String
    Check 'D7 -List on the real store is unchanged: no demo line' ($LASTEXITCODE -eq 0 -and $r -match 'Feeds' -and $r -notmatch 'Demo store' -and $r -notmatch 'demo mode') $r

    # D8 the driver is missing (a copy of the code without lib\sqlite): -List on a demo config says the store cannot be read, not just where demo mode comes from
    $noDrv = Join-Path $tmp 'nodriver'; New-Item -ItemType Directory -Force -Path $noDrv | Out-Null
    foreach ($d in 'src', 'collectors', 'publishers') { if (Test-Path -LiteralPath (Join-Path $root $d)) { Copy-Item -LiteralPath (Join-Path $root $d) -Destination (Join-Path $noDrv $d) -Recurse } }
    $stubDb = Join-Path $tmp 'stub.db'; [IO.File]::WriteAllBytes($stubDb, [byte[]](1..64))
    $c8 = $cfg.Clone(); $c8['demo'] = $true; $c8['database'] = $stubDb; $c8['paths'] = @{ logs = (Join-Path $tmp 'nodrv-logs'); reports = (Join-Path $root 'reports') }
    $p8 = Join-Path $tmp 'nodrv.json'; [IO.File]::WriteAllText($p8, ($c8 | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false))
    $r = & $pwsh -NoProfile -File (Join-Path $noDrv 'src\Invoke-Mgg.ps1') -ConfigPath $p8 -List 2>&1 | Out-String
    Check 'D8 without the SQLite driver -List on a demo config says the demo state could not be determined (driver) and still names demo mode from: config' ($r -match 'could not be determined \(SQLite driver not found' -and $r -match 'demo mode from: config') $r

    # ------------------------------------------------------------ the console on a demo config
    $stubMarker = Join-Path $tmp 'runner-was-started.txt'
    $stub = Join-Path $tmp 'stub-runner.ps1'
    [IO.File]::WriteAllText($stub, "param([string]`$ConfigPath, [switch]`$Loop, [string[]]`$Feed, [int]`$MaxItems)`nSet-Content -LiteralPath '$stubMarker' -Value started`n", [Text.UTF8Encoding]::new($false))
    $handler = [Net.Http.HttpClientHandler]::new(); $handler.UseProxy = $false
    $http = [Net.Http.HttpClient]::new($handler); $http.Timeout = [TimeSpan]::FromSeconds(120)
    $all = [System.Collections.Generic.List[string]]::new(); $script:Token = $null; $script:Port = 0
    function Call([string]$Method, [string]$Path, $Body = $null) {
        $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($Method), "http://127.0.0.1:$($script:Port)$Path")
        if ($Method -eq 'POST') { $req.Headers.Add('X-Mgg-Token', $script:Token); $req.Content = [Net.Http.StringContent]::new((ConvertTo-Json -InputObject $(if ($Body) { $Body } else { @{} }) -Depth 10 -Compress), [Text.Encoding]::UTF8, 'application/json') }
        try {
            $resp = $http.SendAsync($req).GetAwaiter().GetResult(); $txt = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult(); $all.Add($txt)
            $j = $null; try { $j = $txt | ConvertFrom-MggJsonText -AsHashtable -Depth 30 } catch { }
            @{ Status = [int]$resp.StatusCode; Text = $txt; Json = $j }
        } catch { @{ Status = 0; Text = $_.Exception.Message; Json = $null } }
    }
    $outFile = Join-Path $tmp 'console.out'; $errFile = Join-Path $tmp 'console.err'
    $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $script:Port = $tcp.LocalEndpoint.Port; $tcp.Stop()
    $console = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $outFile -RedirectStandardError $errFile -ArgumentList @('-NoProfile', '-File', "`"$(Join-Path $root 'src\Start-MggConsole.ps1')`"", '-ConfigPath', "`"$cfgPath`"", '-Port', $script:Port, '-NoBrowser', '-TestHooks', '-RunnerScript', "`"$stub`"")
    $end = [datetime]::UtcNow.AddSeconds(90); $up = $false
    while ([datetime]::UtcNow -lt $end -and -not $console.HasExited) { if ((Get-Content $outFile -Raw -ErrorAction SilentlyContinue) -match 'Press Ctrl\+C') { $up = $true; break }; Start-Sleep -Milliseconds 300 }
    Check 'K0 the console starts on the demo config' $up ((Get-Content $outFile -Raw -ErrorAction SilentlyContinue) + (Get-Content $errFile -Raw -ErrorAction SilentlyContinue))
    if (-not $up) { throw 'the console did not start' }
    $page = Call GET '/'
    $script:Token = [regex]::Match($page.Text, 'content="([0-9a-f]{64})"').Groups[1].Value
    $st = Call GET '/api/status'
    Check 'K1 the page carries the demo banner text on every page (one bar above all of them) and /api/status says demo' ($page.Text.Contains('id="demobar"') -and $page.Text.Contains('Demo store: invented data. Collecting is switched off.') -and $st.Json.demo -eq $true) $st.Text
    $footerLine = (Get-MggProduct).FooterText
    Check 'K1b the console footer is the full product line, in demo mode too (page and /api/status)' ($page.Text.Contains('name="mgg-footer" content="' + $footerLine + '"') -and $st.Json.footer -ceq $footerLine) $st.Text
    $src = [IO.File]::ReadAllText((Join-Path $root 'src\console\index.html'))
    $useLines = @($src -split "`n" | Where-Object { $_ -match 'Use Start pass|use Start pass' })
    Check 'K2 every text that says "use Start pass" is switched off in demo mode' ($useLines.Count -gt 0 -and @($useLines | Where-Object { $_ -notmatch 'isDemo\(\)' }).Count -eq 0) (($useLines | Where-Object { $_ -notmatch 'isDemo\(\)' }) -join "`n")
    Check 'K3 the Start pass, Start loop, Run now and Run all buttons are disabled in demo mode, with a tooltip' ($src -match "text: 'Start pass', disabled: demo" -and $src -match "text: 'Start loop', disabled: demo" -and $src -match "text: 'Run now', disabled: isDemo\(\)" -and $src -match "function runBlock[^\n]*\n[^\n]*\n\s*if \(isDemo\(\)\) return DEMO_TIP" -and $src -match "disabled: isDemo\(\), title: isDemo\(\) \? DEMO_TIP")
    $feedName = 'graph-teams'
    $r = Call POST '/api/runner/start' @{ mode = 'once' }
    $wr = Call POST '/api/runner/start' @{ mode = 'once' }
    Check 'K4b the 409 for a demo CONFIG on a demo store says both: the config says demo true and the store file is marked' ($wr.Json.error -match 'both|demo: true' -or ($wr.Json.error -match 'demo' -and $wr.Json.error -match 'store file is marked')) $wr.Text
    Check 'K4 POST /api/runner/start is refused with a message that says demo (the buttons are not the protection)' ($r.Status -eq 409 -and $r.Json.error -match 'demo store' -and $r.Json.error -match 'starting a runner') $r.Text
    $r = Call POST '/api/runner/start' @{ mode = 'loop' }
    Check 'K4 ... also for loop' ($r.Status -eq 409 -and $r.Json.error -match 'demo store') $r.Text
    $r = Call POST "/api/feeds/$feedName/run" @{}
    $reqs = Call GET '/api/status'
    Check 'K5 POST /api/feeds/<name>/run is refused and leaves no run request' ($r.Status -eq 409 -and $r.Json.error -match 'demo store' -and $reqs.Json.pendingRunRequests -eq 0) $r.Text
    $r = Call POST '/api/wizard/signin' @{}
    Check 'K5 the sign-in test of Set up is refused' ($r.Status -eq 409 -and $r.Json.error -match 'demo store') $r.Text
    Start-Sleep -Milliseconds 800
    Check 'K6 no runner process was started by any of those requests' (-not (Test-Path -LiteralPath $stubMarker))
    $hosts = Call GET '/api/hosts'
    $own = @($hosts.Json.hosts | Where-Object { $_.own })[0]
    Check 'K7 the console''s own host is the invented demo host, registered, seen, with its loads (no contradiction)' ($hosts.Json.ownHost -eq 'CONTOSO-GRID-1' -and $own.registered -and $own.lastSeenUtc -and $own.loads24 -gt 0) $hosts.Text
    Check 'K8 no host row has loads and no sighting (the row cannot contradict itself)' (@($hosts.Json.hosts | Where-Object { $_.loads24 -gt 0 -and -not $_.registered }).Count -eq 0) $hosts.Text
    $cf = Call GET '/api/config'
    Check 'K9 the sign-in of a demo config is neutral: no auth rows, no red state, the line the page shows' ($cf.Json.signIn.demo -eq $true -and $cf.Json.signIn.status -ne 'FAIL' -and @($cf.Json.signIn.auth).Count -eq 0 -and $src.Contains('Demo config: no sign-in is configured or needed')) $cf.Text
    Check 'K9b the demo config''s example sign-in block (_example_signin_sealed, written from config\mgg.example.json) is not checked as a real sealed secret: no WARN, nothing listed' ($cf.Json.secrets.status -eq 'OK' -and @($cf.Json.secrets.sealed | Where-Object { $_.name -like '_example*' -or $_.name -like '_note*' }).Count -eq 0 -and $cfgText -match '_example_signin_sealed') ($cf.Json.secrets | ConvertTo-Json -Compress -Depth 5)
    Check 'K10 the config page shows file names, not the operator''s folders' ($cf.Json.configFile -eq 'demo.json' -and $cf.Json.store.database -eq 'demo.db' -and $st.Json.database.path -eq 'demo.db') "$($cf.Json.configFile) $($cf.Json.store.database) $($st.Json.database.path)"
    $pl = Call GET '/api/pipeline'
    $lanes = @($pl.Json.lanes)
    $notLanded = @($lanes | Where-Object { @($_.stages | Where-Object { $_.label -eq 'Rows not landed' }).Count })
    Check 'K11 no feed of the demo pipeline says "Rows not landed"' ($lanes.Count -gt 40 -and $notLanded.Count -eq 0) (($notLanded | ForEach-Object { $_.feed }) -join ', ')
    $visitNoItems = @($lanes | Where-Object { $_.shape -eq 'visit' } | Where-Object { $w = (@($_.stages | Where-Object { $_.key -eq 'worker' })[0]).work; $tb = @($_.stages | Where-Object { $_.key -eq 'table' })[0]; $w -and $tb.landedCount -gt 0 -and $w.present -eq 0 })
    Check 'K12 no visit feed of the demo pipeline has rows landed and zero items present' ($visitNoItems.Count -eq 0) (($visitNoItems | ForEach-Object { $_.feed }) -join ', ')
    $dr = Call GET '/api/feeds'
    $lastNoStart = @($pl.Json.lanes | Where-Object { @($_.stages | Where-Object { $_.reason -match 'Use Start pass' }).Count })
    Check 'K13 no stage reason of the demo pipeline tells the operator to use Start pass' ($lastNoStart.Count -eq 0) (($lastNoStart | ForEach-Object { $_.feed }) -join ', ')
    $it = Call GET '/api/items?status=Parked&limit=1000'
    Check 'K14 the Items page API: every parked item has a reason' (@($it.Json.items).Count -gt 0 -and @($it.Json.items | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.error) }).Count -eq 0) "n=$(@($it.Json.items).Count)"
    foreach ($p in '/api/pipeline/runs', '/api/pipeline/throttling', '/api/loads?limit=500', '/api/items?limit=1000', '/api/setup', '/api/log?tail=200', '/api/reports/refresh-kept') { $null = Call GET $p }
    $alltext = ($all -join "`n").ToLowerInvariant()
    $leaks = @($needles | Where-Object { $alltext.Contains($_.ToLowerInvariant()) })
    Check 'L1 no console page or API answer contains the real machine name or user name' ($leaks.Count -eq 0) ($leaks -join ', ')
    $consoleOut = ((Get-Content $outFile -Raw -ErrorAction SilentlyContinue) + '').ToLowerInvariant()
    Check 'L2 the console''s own output has no real machine name' (-not (Test-NameToken $consoleOut $machine))
    Check 'K15 /api/status says where demo mode comes from: "both" for the config with the flag on the demo store' ($st.Json.demoSource -eq 'both') $st.Text
    Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue; $console = $null

    # ------------------------------------------------------------ the console on a plain config that points at a demo store, and on a real store
    foreach ($case in @(@{ Name = 'noflag'; Path = $noFlagPath; Demo = $true }, @{ Name = 'false'; Path = $falsePath; Demo = $true }, @{ Name = 'real'; Path = $realPath; Demo = $false })) {
        Remove-Item -LiteralPath $stubMarker -Force -ErrorAction SilentlyContinue
        $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $script:Port = $tcp.LocalEndpoint.Port; $tcp.Stop()
        $o2 = Join-Path $tmp "console-$($case.Name).out"; $e2 = Join-Path $tmp "console-$($case.Name).err"
        $console = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $o2 -RedirectStandardError $e2 -ArgumentList @('-NoProfile', '-File', "`"$(Join-Path $root 'src\Start-MggConsole.ps1')`"", '-ConfigPath', "`"$($case.Path)`"", '-Port', $script:Port, '-NoBrowser', '-TestHooks', '-RunnerScript', "`"$stub`"")
        $end = [datetime]::UtcNow.AddSeconds(90); $up = $false
        while ([datetime]::UtcNow -lt $end -and -not $console.HasExited) { if ((Get-Content $o2 -Raw -ErrorAction SilentlyContinue) -match 'Press Ctrl\+C') { $up = $true; break }; Start-Sleep -Milliseconds 300 }
        Check "N0 [$($case.Name)] the console starts" $up ((Get-Content $o2 -Raw -ErrorAction SilentlyContinue) + (Get-Content $e2 -Raw -ErrorAction SilentlyContinue))
        if (-not $up) { throw 'the console did not start' }
        $page = Call GET '/'; $script:Token = [regex]::Match($page.Text, 'content="([0-9a-f]{64})"').Groups[1].Value
        $st = Call GET '/api/status'; $cf = Call GET '/api/config'
        if ($case.Demo) {
            Check "N1 [$($case.Name)] the store marker makes it a demo: status.demo, source 'store', the banner is on the page, the config page agrees" ($st.Json.demo -eq $true -and $st.Json.demoSource -eq 'store' -and $cf.Json.demo -eq $true -and $cf.Json.demoSource -eq 'store' -and $page.Text.Contains('id="demobar"') -and $st.Json.database.path -like '*.db' -and $st.Json.database.path -notmatch '[\\/]') $st.Text
            $r = Call POST '/api/runner/start' @{ mode = 'once' }
            Check "N2 [$($case.Name)] POST /api/runner/start is refused with 409" ($r.Status -eq 409 -and $r.Json.error -match 'demo store') $r.Text
            $r = Call POST "/api/feeds/graph-teams/run" @{}
            Check "N2 [$($case.Name)] POST /api/feeds/<name>/run is refused with 409" ($r.Status -eq 409) $r.Text
            Start-Sleep -Milliseconds 600
            $wr = Call POST '/api/runner/start' @{ mode = 'once' }
            Check "N2b [$($case.Name)] the 409 names where demo mode comes from: a store-only demo does not say 'demo config'" (($case.Name -eq 'noflag' -and $wr.Json.error -match 'store file itself' -and $wr.Json.error -notmatch 'demo config') -or ($case.Name -eq 'false' -and $wr.Json.error -match 'store file itself')) $wr.Text
            Check "N3 [$($case.Name)] no runner was started" (-not (Test-Path -LiteralPath $stubMarker))
            Check "N4 [$($case.Name)] the invented host is shown, not this machine" ((Call GET '/api/hosts').Json.ownHost -eq 'CONTOSO-GRID-1')
        } else {
            Check 'N1 [real] a real store without the flag is not a demo: status.demo false, no source, this machine is the own host, full config path shown' ($st.Json.demo -eq $false -and $null -eq $st.Json.demoSource -and (Call GET '/api/hosts').Json.ownHost -eq [Environment]::MachineName -and $cf.Json.configFile -eq $case.Path) $st.Text
            $r = Call POST '/api/feeds/real-feed/run' @{}
            Check 'N2 [real] asking a feed to run is not refused as a demo' ($r.Status -ne 409 -or $r.Json.error -notmatch 'demo') $r.Text
        }
        Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue; $console = $null; Start-Sleep -Milliseconds 300
    }
}
finally {
    if ($console -and -not $console.HasExited) { Stop-Process -Id $console.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 300
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "Test-Demo: $script:pass passed, $script:fail failed"
exit $script:fail
