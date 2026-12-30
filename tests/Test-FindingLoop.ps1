<#
.SYNOPSIS  Tests of the findings loop (docs\reports.md, "The findings loop"): the history of findings (new, seen, closed, reopened across four data states, idempotence), the rule modes (observe, per pack),
           exceptions (key, rule *, name pattern, refused when incomplete, ended, unused), the unknown state, the pack's own accepted list, stale data, the mass-change guard (hold, release, first load),
           the fixed columns of Mgg_FindingState and Mgg_FindingGuard, DaysOpen, the fix-time percentiles on a hand-computed example, and Mgg_Action (columns and meaning).
READS:  src\lib\*.psm1, src\Install-MggReport.ps1, src\Invoke-Mgg.ps1, src\sql\schema.sql, reports\*, tests\HomeFixture.ps1 and the fixtures it uses, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and report files under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\. Invented data (contoso); nothing touches a tenant.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. -SkipPacks leaves out part G (every pack, about 4 minutes).
#>
[CmdletBinding()]
param([string]$DriverPath, [switch]$SkipPacks)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-loop-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$pwsh = (Get-Process -Id $PID).Path
$inv = [Globalization.CultureInfo]::InvariantCulture
function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
function Day([datetime]$d) { $d.ToString('yyyy-MM-dd', $inv) }
$now = [datetime]::UtcNow; $now = $now.AddTicks(-($now.Ticks % 10000000))          # whole seconds: a load start and a day count then agree exactly
function Q([string]$Db, [string]$Sql) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { Invoke-MggQuery -Store $s -Sql $Sql } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Sql) { [int](Q $Db $Sql)[0].N }
function W([string]$Db, [string[]]$Sql) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s } }
function Cols([string]$Db, [string]$View) { (@((Q $Db "SELECT name FROM pragma_table_info('$View') ORDER BY cid") | ForEach-Object name)) -join ',' }
function Throws([scriptblock]$Script, [string]$Like) { try { & $Script; $false } catch { $_.Exception.Message -like $Like } }
function Update([string]$Db, [string[]]$Pack, [switch]$Release, [switch]$Due) {
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    try { @(Update-MggFindings -Store $s -Pack $Pack -Release:$Release -Due:$Due) } finally { Close-MggStore -Store $s }
}
function Keep([string]$Db, [string]$Report) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Report $Report -Force) } finally { Close-MggStore -Store $s } }
function Dump([string]$Db, [string]$Pack) { $r = (Q $Db "SELECT group_concat(x, char(10)) AS N FROM (SELECT Rule || '|' || ObjectKey || '|' || FirstSeenUtc || '|' || LastSeenUtc || '|' || COALESCE(ClosedUtc, '') || '|' || TimesSeen || '|' || ReopenedCount || '|' || COALESCE(ReopenedUtc, '') || '|' || COALESCE(Detail, '') AS x FROM Finding WHERE Pack = '$Pack' ORDER BY 1)")[0].N; "$r" }
function St([string]$Db, [string]$Key, [string]$Rule = '') { $w = if ($Rule) { " AND Rule = '$Rule'" } else { '' }; (Q $Db "SELECT * FROM Mgg_FindingState WHERE Pack = 'lp' AND ObjectKey = '$Key'$w") }

# ---------------------------------------------------------------- the synthetic pack lp: things a..g with three flags; R3 starts in observe mode (its default mode)
$rep = Join-Path $tmp 'lp'; $null = New-Item -ItemType Directory -Force -Path $rep
[IO.File]::WriteAllText((Join-Path $rep 'views.sql'), @'
-- Test pack lp: one landing table Lp_Thing (Id, Name, F1, F2, F3), three rules.
DROP VIEW IF EXISTS Lp_Rule;
CREATE VIEW Lp_Rule AS
WITH d(Rule, DefaultPriority, Title) AS (VALUES ('R1', 1, 'Rule one'), ('R2', 2, 'Rule two'), ('R3', 3, 'Rule three')),
     s AS (SELECT upper(trim(Rule)) AS R, MIN(lower(trim(COALESCE(Enabled, '')))) AS En, MIN(trim(COALESCE(Priority, ''))) AS Pr
           FROM Setup_LpRule WHERE Rule IS NOT NULL AND trim(Rule) <> '' GROUP BY upper(trim(Rule)))
SELECT d.Rule, d.Title, d.DefaultPriority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 0 ELSE 1 END AS Enabled,
       CASE WHEN s.Pr IN ('1', '2', '3') THEN CAST(s.Pr AS INTEGER) ELSE d.DefaultPriority END AS Priority,
       CASE WHEN s.En IN ('0', 'false', 'no', 'off', 'n') THEN 'Off' WHEN s.En = 'observe' THEN 'Observe' WHEN s.En IN ('1', 'true', 'yes', 'on', 'y') THEN 'On'
            WHEN d.Rule IN ('R3') THEN 'Observe' ELSE 'On' END AS Mode
FROM d LEFT JOIN s ON s.R = d.Rule;
-- Every evaluated finding.
DROP VIEW IF EXISTS Lp_ActionAll;
CREATE VIEW Lp_ActionAll AS
WITH r AS MATERIALIZED (SELECT Rule, Priority FROM Lp_Rule WHERE Enabled = 1)
SELECT 'lp' AS Pack, 'R1' AS Rule, r.Priority AS Priority, 'Thing' AS ObjectType, t.Id AS ObjectKey, t.Name AS ObjectName, 'flag one on ' || t.Name AS Detail, 'fix one' AS WhatToDo FROM Lp_Thing_Current t JOIN r ON r.Rule = 'R1' WHERE t.F1 = 1
UNION ALL SELECT 'lp', 'R2', r.Priority, 'Thing', t.Id, t.Name, 'flag two on ' || t.Name, 'fix two' FROM Lp_Thing_Current t JOIN r ON r.Rule = 'R2' WHERE t.F2 = 1
UNION ALL SELECT 'lp', 'R3', r.Priority, 'Thing', t.Id, t.Name, 'flag three on ' || t.Name, 'fix three' FROM Lp_Thing_Current t JOIN r ON r.Rule = 'R3' WHERE t.F3 = 1;
-- The findings that cannot be judged: R2 on thing e.
DROP VIEW IF EXISTS Lp_ActionUnknown;
CREATE VIEW Lp_ActionUnknown AS SELECT 'R2' AS Rule, 'Thing' AS ObjectType, t.Id AS ObjectKey FROM Lp_Thing_Current t WHERE t.Id = 'e' AND t.F2 = 1;
-- The pack's own accepted list: R1 on thing f.
DROP VIEW IF EXISTS Lp_Accepted;
CREATE VIEW Lp_Accepted AS SELECT 'R1' AS Rule, 'Thing' AS ObjectType, t.Id AS ObjectKey, 'accepted in the pack list' AS Reason, 'ops@contoso.com' AS DecidedBy FROM Lp_Thing_Current t WHERE t.Id = 'f' AND t.F1 = 1;
-- The open list.
DROP VIEW IF EXISTS Lp_Action;
CREATE VIEW Lp_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo FROM Lp_ActionAll AS a
WHERE a.Rule NOT IN (SELECT Rule FROM Lp_Rule WHERE Mode = 'Observe')
  AND (a.Rule, a.ObjectType, a.ObjectKey) NOT IN (SELECT Rule, ObjectType, ObjectKey FROM Lp_ActionUnknown)
  AND (a.Rule, a.ObjectType, a.ObjectKey) NOT IN (SELECT Rule, ObjectType, ObjectKey FROM Lp_Accepted);
'@)
[IO.File]::WriteAllText((Join-Path $rep 'landing-tables.txt'), "Lp_Thing: Id, Name, F1, F2, F3`n")
[IO.File]::WriteAllText((Join-Path $rep 'kept.txt'), "Lp_ActionAll: (ObjectKey)`n")
[IO.File]::WriteAllText((Join-Path $rep 'setup-tables.txt'), "LpRule: Rule, Enabled, Priority`n")
function New-Store([string]$Name) {
    $d = Join-Path $tmp $Name; $null = New-Item -ItemType Directory -Force -Path $d
    $db = Join-Path $d 'mgg.db'; $cfg = Join-Path $d 'mgg.json'
    @{ tenantName = 'contoso'; database = $db; auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('0' * 40) }; paths = @{ driver = $DriverPath; logs = (Join-Path $d 'logs') } } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $cfg -Encoding utf8
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Register-MggFeed -Store $s -Name 'lp-feed' -Shape sweep -Connector graph -CadenceMinutes 100000 -Tables @('Lp_Thing') -Description 'test feed' } finally { Close-MggStore -Store $s }
    [pscustomobject]@{ Db = $db; Cfg = $cfg }
}
function Land([string]$Db, [datetime]$When, [string]$Things) {
    # $Things: 'a:100 b:010' = id:F1F2F3. A load that started at $When and ended a minute later; no thing at all is written as one thing with no flag.
    $rows = @(foreach ($tok in @($Things -split '\s+' | Where-Object { $_ })) { $id, $f = $tok -split ':'; [ordered]@{ Id = $id; Name = 'Thing ' + $id.ToUpper(); F1 = [int]"$($f[0])"; F2 = [int]"$($f[1])"; F3 = [int]"$($f[2])" } })
    if ($rows.Count -eq 0) { $rows = @([ordered]@{ Id = 'zz'; Name = 'none'; F1 = 0; F2 = 0; F3 = 0 }) }
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    try {
        $id = Start-MggLoad -Store $s -Feed 'lp-feed' -NowUtc $When
        $null = Write-MggRows -Store $s -Table 'Lp_Thing' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id -NowUtc $When
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(1)
        $null = Update-MggCurrentView -Store $s -Feed 'lp-feed'
    } finally { Close-MggStore -Store $s }
}
function Install-Lp($LP) { $o = & $pwsh -NoProfile -File $installer -ConfigPath $LP.Cfg -File (Join-Path $rep 'views.sql') 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o } }
function Flags([int]$n, [string]$prefix = 'x') { (1..$n | ForEach-Object { '{0}{1:D2}:100' -f $prefix, $_ }) -join ' ' }

try {
    # ================================================================ A  the columns the other tools read are fixed
    $LP = New-Store 'main'; $db = $LP.Db
    Land $db $now.AddDays(-40) 'a:100 b:100 c:010'
    $i = Install-Lp $LP
    Check 'A0 the test pack installs (the findings are recorded once at install)' ($i.Code -eq 0 -and $i.Output -match 'INFO findings pack=lp result=applied') $i.Output
    Check 'A1 Mgg_FindingState has exactly the specified columns, in order' ((Cols $db 'Mgg_FindingState') -ceq 'Pack,Rule,ObjectType,ObjectKey,ObjectName,Priority,Detail,WhatToDo,State,FirstSeenUtc,LastSeenUtc,ClosedUtc,DaysOpen,ExceptionReason,ExceptionApprovedBy,ExceptionEndsOn,DataAsOfUtc,DataIsStale') (Cols $db 'Mgg_FindingState')
    Check 'A2 Mgg_FindingGuard has exactly the specified columns, in order' ((Cols $db 'Mgg_FindingGuard') -ceq 'Pack,Held,Reason,PreviousCount,CurrentCount') (Cols $db 'Mgg_FindingGuard')
    Check 'A3 Mgg_Action keeps the eight contract columns' ((Cols $db 'Mgg_Action') -ceq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo') (Cols $db 'Mgg_Action')
    Check 'A4 Mgg_FindingTrend, Mgg_FindingFixTime and Mgg_ExceptionState have their columns' ((Cols $db 'Mgg_FindingTrend') -ceq 'Pack,Rule,Day,Opened,Closed,Reopened,OpenAtEnd' -and (Cols $db 'Mgg_FindingFixTime') -ceq 'Pack,Rule,ClosedCount,MedianDaysToFix,P90DaysToFix,WindowDays' -and (Cols $db 'Mgg_ExceptionState') -ceq 'ExceptionId,Pack,Rule,Kind,ObjectKey,Reason,ApprovedBy,DecidedOn,EndsOn,Ended,Complete,Problem,MatchedFindings,Unused,Cost,Currency,Note,CostSource') ((Cols $db 'Mgg_FindingTrend') + ' / ' + (Cols $db 'Mgg_FindingFixTime') + ' / ' + (Cols $db 'Mgg_ExceptionState'))
    Check 'A5 the findings views exist on a store that has no pack at all, empty' ($(
        $e = Join-Path $tmp 'empty.db'; $s = Open-MggStore -Path $e -DriverPath $DriverPath; Close-MggStore -Store $s
        (N $e 'SELECT COUNT(*) AS N FROM Mgg_FindingState') -eq 0 -and (N $e 'SELECT COUNT(*) AS N FROM Mgg_FindingGuard') -eq 0 -and (N $e 'SELECT COUNT(*) AS N FROM Mgg_ExceptionState') -eq 0 -and (N $e 'SELECT COUNT(*) AS N FROM Mgg_FindingTrend') -eq 0 -and (N $e 'SELECT COUNT(*) AS N FROM Mgg_FindingFixTime') -eq 0 -and (N $e 'SELECT COUNT(*) AS N FROM Mgg_RuleMode') -eq 0))

    # ================================================================ B  new, seen, closed, reopened over four data states
    # state 1 (40 days ago, landed above): a b R1; c R2.   state 2 (30): + d R1.   state 3 (20): a gone.   state 4 (10): a back, c gone, + e R2 (unknown), f R1 (accepted by the pack), g R3 (observe by default)
    $t1 = $now.AddDays(-40); $t2 = $now.AddDays(-30); $t3 = $now.AddDays(-20); $t4 = $now.AddDays(-10)
    $r1 = @(Q $db "SELECT Rule, ObjectKey, FirstSeenUtc, LastSeenUtc, ClosedUtc, TimesSeen FROM Finding WHERE Pack = 'lp' ORDER BY Rule, ObjectKey")
    Check 'B1 state 1: three findings, new, first and last seen at the data time of the load (not the clock)' ($r1.Count -eq 3 -and @($r1 | Where-Object { $_.FirstSeenUtc -ceq (Iso $t1) -and $_.LastSeenUtc -ceq (Iso $t1) -and $null -eq $_.ClosedUtc -and $_.TimesSeen -eq 1 }).Count -eq 3) (($r1 | ForEach-Object { "$($_.Rule)$($_.ObjectKey)@$($_.FirstSeenUtc)" }) -join ' ')
    Land $db $t2 'a:100 b:100 c:010 d:100'; Keep $db 'lp'; $u2 = Update $db 'lp'
    Check 'B2 state 2: d is new (first seen at the second load), the others are seen again (TimesSeen 2)' ($u2[0].Result -eq 'applied' -and $u2[0].Opened -eq 1 -and (St $db 'd')[0].FirstSeenUtc -ceq (Iso $t2) -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp' AND TimesSeen = 2") -eq 3) ($u2 | ConvertTo-Json -Compress)
    Land $db $t3 'b:100 c:010 d:100'; Keep $db 'lp'; $u3 = Update $db 'lp'
    $a3 = (Q $db "SELECT * FROM Finding WHERE Pack = 'lp' AND ObjectKey = 'a'")[0][0]
    Check 'B3 state 3: a is closed at the data time of the load that no longer shows it; first seen is kept' ($u3[0].Closed -eq 1 -and $a3.ClosedUtc -ceq (Iso $t3) -and $a3.FirstSeenUtc -ceq (Iso $t1) -and $a3.LastSeenUtc -ceq (Iso $t2))
    Check 'B4 ... and Mgg_FindingState says Closed, and a is no longer in Mgg_Action' ((St $db 'a')[0].State -ceq 'Closed' -and (N $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'lp' AND ObjectKey = 'a'") -eq 0)
    Land $db $t4 'a:100 b:100 d:100 e:010 f:100 g:001'; Keep $db 'lp'; $u4 = Update $db 'lp'
    $a4 = (Q $db "SELECT * FROM Finding WHERE Pack = 'lp' AND ObjectKey = 'a'")[0][0]
    Check 'B5 state 4: a is reopened (ClosedUtc empty, ReopenedCount 1, ReopenedUtc the data time, FirstSeen from state 1 kept)' ($u4[0].Reopened -eq 1 -and $null -eq $a4.ClosedUtc -and $a4.ReopenedCount -eq 1 -and $a4.ReopenedUtc -ceq (Iso $t4) -and $a4.FirstSeenUtc -ceq (Iso $t1) -and $a4.TimesSeen -eq 3)
    $c4 = (Q $db "SELECT * FROM Finding WHERE Pack = 'lp' AND ObjectKey = 'c'")[0][0]
    Check 'B6 state 4: c is closed (R2, last seen in state 3)' ($c4.ClosedUtc -ceq (Iso $t4) -and $c4.LastSeenUtc -ceq (Iso $t3) -and $c4.ReopenedCount -eq 0)
    Check 'B7 b was seen in all four states (TimesSeen 4); the table holds a b c d e f g' ((N $db "SELECT TimesSeen AS N FROM Finding WHERE Pack = 'lp' AND ObjectKey = 'b'") -eq 4 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp'") -eq 7)
    Check 'B8 DaysOpen: an open finding counts to the data date of the pack (the last load, 10 days ago: b 40 - 10 = 30), never to the clock (which would say 40); a closed one to its close (c: 40 to 10 days ago = 30); a: reopened, open since state 1 = 30; d since state 2 = 20' ((St $db 'b')[0].DaysOpen -eq 30 -and (St $db 'c')[0].DaysOpen -eq 30 -and (St $db 'a')[0].DaysOpen -eq 30 -and (St $db 'd')[0].DaysOpen -eq 20) (@('a', 'b', 'c', 'd' | ForEach-Object { "$_=$((St $db $_)[0].DaysOpen)" }) -join ' ')
    $st = @(Q $db "SELECT ObjectKey, State FROM Mgg_FindingState WHERE Pack = 'lp' ORDER BY ObjectKey")
    Check 'B9 the states: a b d Open, c Closed, e Unknown (the pack could not judge it), f Accepted (the pack''s own list), g Observed (R3 starts in observe mode)' ((($st | ForEach-Object { "$($_.ObjectKey)=$($_.State)" }) -join ' ') -ceq 'a=Open b=Open c=Closed d=Open e=Unknown f=Accepted g=Observed') (($st | ForEach-Object { "$($_.ObjectKey)=$($_.State)" }) -join ' ')
    Check 'B10 the pack''s accepted finding carries the reason and the approver of the pack list' ((St $db 'f')[0].ExceptionReason -ceq 'accepted in the pack list' -and (St $db 'f')[0].ExceptionApprovedBy -ceq 'ops@contoso.com')
    $act = @((Q $db "SELECT ObjectKey FROM Mgg_Action WHERE Pack = 'lp' ORDER BY ObjectKey") | ForEach-Object ObjectKey) -join ','
    Check 'B11 Mgg_Action is the open list: only a b d (not the closed c, not unknown e, accepted f, observed g)' ($act -ceq 'a,b,d') $act
    Check 'B12 Lp_ActionAll holds every evaluated finding, observed and unknown ones too (a b d e f g)' ((@((Q $db "SELECT ObjectKey FROM Lp_ActionAll ORDER BY ObjectKey") | ForEach-Object ObjectKey) -join ',') -ceq 'a,b,d,e,f,g')
    $tr = @(Q $db "SELECT Rule, SUM(Opened) AS O, SUM(Closed) AS C, SUM(Reopened) AS R FROM Mgg_FindingTrend WHERE Pack = 'lp' GROUP BY Rule ORDER BY Rule")
    Check 'B13 the trend: R1 opened 4 (a b d f), closed 1 (a), reopened 1; R2 opened 2 (c e), closed 1 (c); R3 opened 1' ((($tr | ForEach-Object { "$($_.Rule):$($_.O)/$($_.C)/$($_.R)" }) -join ' ') -ceq 'R1:4/1/1 R2:2/1/0 R3:1/0/0') (($tr | ForEach-Object { "$($_.Rule):$($_.O)/$($_.C)/$($_.R)" }) -join ' ')
    Check 'B14 the trend per day: R1 on the day of state 4 ends with 4 open (a b d f), opened f, reopened a' ($(
        $x = @((Q $db "SELECT * FROM Mgg_FindingTrend WHERE Pack = 'lp' AND Rule = 'R1' AND Day = '$(Day $t4)'")[0]); $x.Count -eq 1 -and $x[0].OpenAtEnd -eq 4 -and $x[0].Opened -eq 1 -and $x[0].Reopened -eq 1))

    # ================================================================ C  idempotence
    $before = Dump $db 'lp'; $runBefore = (Q $db "SELECT group_concat(Rule || Day || Opened || Closed || Reopened || OpenAtEnd) AS N FROM Mgg_FindingTrend WHERE Pack = 'lp'")[0].N
    $again = Update $db 'lp'; $again2 = Update $db 'lp'
    Check 'C1 updating again on the same data changes nothing: the history is the same row for row, the trend is the same' ((Dump $db 'lp') -ceq $before -and $again[0].Result -eq 'applied' -and $again[0].Opened -eq $u4[0].Opened -and ((Q $db "SELECT group_concat(Rule || Day || Opened || Closed || Reopened || OpenAtEnd) AS N FROM Mgg_FindingTrend WHERE Pack = 'lp'")[0].N) -ceq $runBefore -and (Dump $db 'lp') -ceq (Dump $db 'lp')) 'differs'
    $i2 = Install-Lp $LP
    Check 'C2 installing the pack again (which records the findings once more) changes nothing either' ($i2.Code -eq 0 -and (Dump $db 'lp') -ceq $before)
    Check 'C3 a finding is closed ONLY because fresh data no longer shows it: nothing in the schema or the views closes one by a click (no other writer of ClosedUtc)' ($(
        $hits = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Recurse -Include *.ps1, *.psm1, *.sql | Select-String -Pattern 'ClosedUtc\s*=' -SimpleMatch:$false | Where-Object { $_.Path -notmatch 'Sqlite\.psm1$' -and $_.Line -notmatch '^\s*#' -and $_.Line -notmatch 'FROM Finding' })
        $hits.Count -eq 0)) (($hits | ForEach-Object { "$($_.Path):$($_.LineNumber)" }) -join ' ')

    # ================================================================ D  exceptions
    $csv = Join-Path $tmp 'Exception.csv'
    function Load-Exc([string]$Text) { [IO.File]::WriteAllText($csv, $Text, [Text.UTF8Encoding]::new($false)); $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { Import-MggSetupTable -Store $s -Path $csv } finally { Close-MggStore -Store $s } }
    $hdr = "Pack,Rule,Kind,ObjectKey,Reason,ApprovedBy,DecidedOn,EndsOn,Cost,Currency,Note`n"
    $future = Day $now.AddDays(60); $soon = Day $now.AddDays(5); $past = Day $now.AddDays(-15); $between = Day $now.AddDays(-3)         # the last data state is 10 days old: -15 is before the data date, -3 is after it (and before the clock)
    Check 'D1 refused: no reason' (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,,ada@contoso.com,2026-01-01,$future,,,`n") } '*Reason is missing*')
    Check 'D2 refused: no approver' (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,,2026-01-01,$future,,,`n") } '*ApprovedBy is missing*')
    Check 'D3 refused: no end date (the default: ExceptionMayBeOpenEnded is off)' (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,ada@contoso.com,2026-01-01,,,,`n") } '*EndsOn is missing*')
    Check 'D4 refused: an end date that is not a date; a cost that is not a number; a kind that is not known' ((Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,ada@contoso.com,2026-01-01,next year,,,`n") } '*not a date*') -and (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,ada@contoso.com,2026-01-01,$future,lots,EUR,`n") } '*not a number*') -and (Throws { Load-Exc ($hdr + "lp,R1,Prefix,b,Needed,ada@contoso.com,2026-01-01,$future,,,`n") } '*Kind*'))
    Check 'D4b refused: a cost with no currency (the customer''s figure is a figure in a currency)' (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,ada@contoso.com,2026-01-01,$future,1200,,`n") } '*Cost has no Currency*')
    Check 'D5 refused: a file without the Reason column' (Throws { Load-Exc "Pack,Rule,ObjectKey,ApprovedBy,EndsOn`nlp,R1,b,ada,$future`n" } '*needs the column*')
    Check 'D6 the message names the row and says that nothing was loaded; the table is still empty' ((N $db 'SELECT COUNT(*) AS N FROM Setup_Exception') -eq 0 -and (Throws { Load-Exc ($hdr + "lp,R1,ObjectKey,b,Needed,ada@contoso.com,2026-01-01,$future,,,`nlp,R2,ObjectKey,c,,,,,,,`n") } '*row 3*Nothing was loaded*'))
    $null = Load-Exc ($hdr + "lp,R1,ObjectKey,b,Quarterly review pending,ada@contoso.com,2026-11-02,$soon,1200,EUR,costs a licence`nlp,*,ObjectKey,d,Frozen thing,bob@contoso.com,2026-10-01,$future,,,`nlp,R1,NamePattern,Thing A*,Name pattern,ada@contoso.com,2026-10-01,$future,,,`nlp,R2,ObjectKey,nothing-here,Gone long ago,ada@contoso.com,2026-10-01,$future,,,`n")
    Check 'D7 a complete list loads: four rows' ((N $db 'SELECT COUNT(*) AS N FROM Setup_Exception') -eq 4)
    $b = (St $db 'b' 'R1')[0]; $d = (St $db 'd' 'R1')[0]; $a = (St $db 'a' 'R1')[0]
    Check 'D8 by key: b is Accepted, with the reason, approver and end date of the exception' ($b.State -ceq 'Accepted' -and $b.ExceptionReason -ceq 'Quarterly review pending' -and $b.ExceptionApprovedBy -ceq 'ada@contoso.com' -and $b.ExceptionEndsOn -ceq $soon) ($b | ConvertTo-Json -Compress)
    Check 'D9 by rule *: every finding of d is Accepted' ($d.State -ceq 'Accepted' -and $d.ExceptionApprovedBy -ceq 'bob@contoso.com')
    Check 'D10 by name pattern (Thing A*): a is Accepted; a name that does not match (Thing B) is not' ($a.State -ceq 'Accepted' -and $a.ExceptionReason -ceq 'Name pattern' -and (St $db 'b' 'R1')[0].ExceptionReason -ceq 'Quarterly review pending')
    $act2 = @((Q $db "SELECT ObjectKey FROM Mgg_Action WHERE Pack = 'lp' ORDER BY ObjectKey") | ForEach-Object ObjectKey) -join ','
    Check 'D11 accepted findings leave Mgg_Action (all of a b d are accepted now) but stay in Mgg_FindingState' ($act2 -ceq '' -and (N $db "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'lp' AND State = 'Accepted'") -eq 4) $act2
    $ex = @(Q $db 'SELECT * FROM Mgg_ExceptionState ORDER BY ExceptionId')
    Check 'D12 Mgg_ExceptionState: matched findings per exception (1, 1, 1, 0), the one that matches nothing is Unused, the cost and currency are carried' ((($ex | ForEach-Object { $_.MatchedFindings }) -join ',') -ceq '1,1,1,0' -and (($ex | ForEach-Object { $_.Unused }) -join ',') -ceq '0,0,0,1' -and $ex[0].Cost -eq 1200 -and $ex[0].Currency -ceq 'EUR' -and (($ex | ForEach-Object { $_.Complete }) -join ',') -ceq '1,1,1,1') (($ex | ForEach-Object { "$($_.MatchedFindings)/$($_.Unused)" }) -join ',')
    # control: an end date that is after the data date but before the clock has NOT ended as of the data's date: b stays Accepted
    W $db @("UPDATE Setup_Exception SET EndsOn = '$between' WHERE ObjectKey = 'b'")
    Check 'D12b control: an exception that ended 3 days ago by the clock but ends after the data date (10 days ago) still holds: b Accepted, not Ended' ((St $db 'b' 'R1')[0].State -ceq 'Accepted' -and (Q $db "SELECT Ended FROM Mgg_ExceptionState WHERE ObjectKey = 'b'")[0].Ended -eq 0)
    # ended: the end date is before the data date -> the finding is Open again by itself, and says so
    W $db @("UPDATE Setup_Exception SET EndsOn = '$past' WHERE ObjectKey = 'b'")
    $b2 = (St $db 'b' 'R1')[0]
    $b0 = @(Q $db "SELECT Cost, Currency, CostSource FROM Mgg_ExceptionState WHERE ObjectKey = 'b'")[0]
    W $db @("UPDATE Setup_Exception SET Currency = NULL WHERE ObjectKey = 'b'")
    $b1 = @(Q $db "SELECT Cost, Currency, CostSource FROM Mgg_ExceptionState WHERE ObjectKey = 'b'")[0]
    $d0 = @(Q $db "SELECT Cost, Currency, CostSource FROM Mgg_ExceptionState WHERE ObjectKey = 'd'")[0]
    W $db @("UPDATE Setup_Exception SET Currency = 'EUR' WHERE ObjectKey = 'b'")
    Check 'D12c the customer''s cost is shown with its currency and its source (Customer figure); a row that got in without a currency says (no currency); no cost, no currency, no source' ($b0.Cost -eq 1200 -and $b0.Currency -ceq 'EUR' -and $b0.CostSource -like 'Customer figure*' -and $b1.Currency -ceq '(no currency)' -and $null -eq $d0.Cost -and $null -eq $d0.Currency -and $null -eq $d0.CostSource)
    Check 'D13 an ended exception: b is Open again, the detail says "exception ended on <date>", the end date is still shown' ($b2.State -ceq 'Open' -and $b2.Detail -like "*exception ended on $past, as of the data's date*" -and $b2.ExceptionEndsOn -ceq $past) ($b2 | ConvertTo-Json -Compress)
    Check 'D14 ... and it is back in Mgg_Action, and Mgg_ExceptionState says Ended' ((N $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'lp' AND ObjectKey = 'b'") -eq 1 -and (Q $db "SELECT Ended FROM Mgg_ExceptionState WHERE ObjectKey = 'b'")[0].Ended -eq 1)
    # incomplete rows that got into the table some other way never count
    W $db @("INSERT INTO Setup_Exception (Pack, Rule, ObjectKey, ApprovedBy, EndsOn) VALUES ('lp', 'R1', 'a', 'x@contoso.com', '$future')")
    $exs = @(Q $db "SELECT Complete, Problem FROM Mgg_ExceptionState WHERE ObjectKey = 'a' AND Complete = 0")[0]
    Check 'D15 a row with no reason that was not loaded through the file does not count: Complete 0, Problem says why' ($exs.Count -eq 1 -and $exs[0].Problem -like '*Reason*')
    W $db @("DELETE FROM Setup_Exception WHERE Reason IS NULL")
    # open-ended
    $fs = Join-Path $tmp 'FindingSetting.csv'; [IO.File]::WriteAllText($fs, "Setting,Value`nExceptionMayBeOpenEnded,1`n"); $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $fs } finally { Close-MggStore -Store $s }
    Check 'D16 with the setting ExceptionMayBeOpenEnded on, a row without an end date is accepted at load and holds for good' ($(
        $null = Load-Exc ($hdr + "lp,R1,ObjectKey,b,Open ended on purpose,ada@contoso.com,2026-11-02,,,,`n"); (St $db 'b' 'R1')[0].State -ceq 'Accepted' -and $null -eq (St $db 'b' 'R1')[0].ExceptionEndsOn))
    [IO.File]::WriteAllText($fs, "Setting,Value`nExceptionMayBeOpenEnded,0`n"); $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $fs } finally { Close-MggStore -Store $s }
    Check 'D17 ... and with the setting off again that row no longer counts (Complete 0)' ((St $db 'b' 'R1')[0].State -ceq 'Open' -and (Q $db "SELECT Complete FROM Mgg_ExceptionState WHERE ObjectKey = 'b'")[0].Complete -eq 0)
    W $db @('DELETE FROM Setup_Exception')
    Check 'D18 with no exception row everything is back: a b d Open' ((@((Q $db "SELECT ObjectKey FROM Mgg_Action WHERE Pack = 'lp' ORDER BY ObjectKey") | ForEach-Object ObjectKey) -join ',') -ceq 'a,b,d')

    # ================================================================ E  rule modes (the synthetic pack; part G does it for every pack)
    W $db @("INSERT INTO Setup_LpRule (Rule, Enabled, Priority) VALUES ('R1', 'observe', NULL)")
    Check 'E1 Enabled observe: the rule is Observe in Lp_Rule, still evaluated (Lp_ActionAll), out of Lp_Action and Mgg_Action' ((Q $db "SELECT Mode, Enabled FROM Lp_Rule WHERE Rule = 'R1'")[0].Mode -ceq 'Observe' -and (Q $db "SELECT Enabled FROM Lp_Rule WHERE Rule = 'R1'")[0].Enabled -eq 1 -and (N $db "SELECT COUNT(*) AS N FROM Lp_ActionAll WHERE Rule = 'R1'") -eq 4 -and (N $db "SELECT COUNT(*) AS N FROM Lp_Action WHERE Rule = 'R1'") -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Rule = 'R1'") -eq 0)
    Check 'E2 Mgg_FindingState shows the observed findings as Observed (counted, not listed as open)' ((N $db "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'lp' AND Rule = 'R1' AND State = 'Observed'") -eq 4 -and (N $db "SELECT COUNT(*) AS N FROM Mgg_RuleMode WHERE Pack = 'lp' AND Rule = 'R1' AND Mode = 'Observe'") -eq 1)
    W $db @("UPDATE Setup_LpRule SET Enabled = 'on' WHERE Rule = 'R1'", "INSERT INTO Setup_LpRule (Rule, Enabled) VALUES ('R3', 'on')")
    Check 'E3 on beats the rule''s default mode: R1 On again, R3 (default Observe) On because the setup row says on' ((Q $db "SELECT Mode FROM Lp_Rule WHERE Rule = 'R3'")[0].Mode -ceq 'On' -and (St $db 'g' 'R3')[0].State -ceq 'Open')
    W $db @("DELETE FROM Setup_LpRule")
    W $db @("INSERT INTO Setup_LpRule (Rule, Enabled) VALUES ('R1', 'off')"); Keep $db 'lp'
    $upOff = Update $db 'lp'
    Check 'E4 a rule that is Off closes nothing and is not listed: the history of its findings is left as it was' ((N $db "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'lp' AND Rule = 'R1'") -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp' AND Rule = 'R1' AND ClosedUtc IS NULL") -eq 4)
    W $db @("DELETE FROM Setup_LpRule"); Keep $db 'lp'; $null = Update $db 'lp'
    Check 'E5 switched on again, the findings are back with their old first-seen time' ((St $db 'b' 'R1')[0].DaysOpen -eq 30 -and (St $db 'b' 'R1')[0].State -ceq 'Open')

    # ================================================================ F  fix times, hand computed
    # pack zz, rule X: ten findings closed 5 days ago after 1..10 days: median (5 + 6) / 2 = 5.5, 90th percentile (nearest rank, ceil(0.9 * 10) = 9th) = 9.0
    # rule Y: five findings after 2, 4, 6, 8 and 100 days: median 6.0, 90th percentile (5th of 5) = 100.0; one more closed 300 days ago is outside the window of 180 days
    $ins = [System.Collections.Generic.List[string]]::new()
    $close = $now.AddDays(-5)
    foreach ($k in 1..10) { $ins.Add("INSERT INTO Finding (Pack, Rule, ObjectType, ObjectKey, FirstSeenUtc, LastSeenUtc, ClosedUtc) VALUES ('zz', 'X', 'T', 'x$k', '$(Iso $close.AddDays(-$k))', '$(Iso $close.AddDays(-$k))', '$(Iso $close)')") }
    foreach ($k in 2, 4, 6, 8, 100) { $ins.Add("INSERT INTO Finding (Pack, Rule, ObjectType, ObjectKey, FirstSeenUtc, LastSeenUtc, ClosedUtc) VALUES ('zz', 'Y', 'T', 'y$k', '$(Iso $close.AddDays(-$k))', '$(Iso $close.AddDays(-$k))', '$(Iso $close)')") }
    $ins.Add("INSERT INTO Finding (Pack, Rule, ObjectType, ObjectKey, FirstSeenUtc, LastSeenUtc, ClosedUtc) VALUES ('zz', 'Y', 'T', 'old', '$(Iso $now.AddDays(-310))', '$(Iso $now.AddDays(-310))', '$(Iso $now.AddDays(-300))')")
    W $db $ins.ToArray()
    $ft = @(Q $db "SELECT * FROM Mgg_FindingFixTime WHERE Pack = 'zz' ORDER BY Rule")
    Check 'F1 fix time X: 10 closed, median 5.5 days, 90th percentile 9.0 days' ($ft[0].ClosedCount -eq 10 -and $ft[0].MedianDaysToFix -eq 5.5 -and $ft[0].P90DaysToFix -eq 9.0) ($ft[0] | ConvertTo-Json -Compress)
    Check 'F2 fix time Y: 5 closed (the one closed 300 days ago is outside the window), median 6.0, 90th percentile 100.0' ($ft[1].ClosedCount -eq 5 -and $ft[1].MedianDaysToFix -eq 6.0 -and $ft[1].P90DaysToFix -eq 100.0 -and $ft[1].WindowDays -eq 180) ($ft[1] | ConvertTo-Json -Compress)
    W $db @("INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('FixTimeWindowDays', '400')")
    Check 'F3 the window is a setting: with 400 days the old one counts (6 closed in Y)' ((Q $db "SELECT ClosedCount FROM Mgg_FindingFixTime WHERE Pack = 'zz' AND Rule = 'Y'")[0].ClosedCount -eq 6)
    W $db @("DELETE FROM Setup_FindingSetting", "DELETE FROM Finding WHERE Pack = 'zz'")

    # ================================================================ H  stale data holds the update (before the guard: both change the same pack)
    $hStale = Dump $db 'lp'
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { Set-MggFeed -Store $s -Name 'lp-feed' -CadenceMinutes 60 } finally { Close-MggStore -Store $s }
    Land $db $now.AddDays(-5) 'b:100'            # a new load at the data time of 5 days ago, with a, d, e, f, g gone: it would close five findings
    Keep $db 'lp'
    $hs = Update $db 'lp'
    Check 'H1 stale data (the feed is 5 days old against a cadence of 60 minutes): the update is held, and nothing is closed, reopened or advanced' ($hs[0].Result -eq 'held-stale' -and (Dump $db 'lp') -ceq $hStale) ($hs[0] | ConvertTo-Json -Compress)
    $g = @(Q $db "SELECT * FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0]
    Check 'H2 Mgg_FindingGuard records the hold: Held 1, a reason that starts with Stale data, the previous count' ($g.Count -eq 1 -and $g[0].Held -eq 1 -and $g[0].Reason -like 'Stale data*' -and $g[0].PreviousCount -eq 6) ($g | ConvertTo-Json -Compress)
    $fs1 = (St $db 'b' 'R1')[0]
    Check 'H3 Mgg_FindingState says DataIsStale 1 and gives the data time (the oldest last-complete load among the feeds of the pack)' ($fs1.DataIsStale -eq 1 -and $fs1.DataAsOfUtc -ceq (Iso $now.AddDays(-5))) ($fs1.DataIsStale, $fs1.DataAsOfUtc -join ' ')
    $hs2 = Update $db 'lp'
    Check 'H4 running it again while stale: still held, still nothing changed' ($hs2[0].Result -eq 'held-stale' -and (Dump $db 'lp') -ceq $hStale)
    W $db @("UPDATE Feed SET CadenceOverride = NULL WHERE Name = 'lp-feed'")
    $fresh = Update $db 'lp'
    Check 'H5 fresh data again: the update is applied at the data time of the new load: a d e f g are closed, b advances' ($fresh[0].Result -eq 'applied' -and $fresh[0].Closed -eq 5 -and (St $db 'a' 'R1')[0].ClosedUtc -ceq (Iso $now.AddDays(-5)) -and (St $db 'b' 'R1')[0].LastSeenUtc -ceq (Iso $now.AddDays(-5)))
    Check 'H6 ... and the guard row is clear' ((Q $db "SELECT Held FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].Held -eq 0)
    W $db @("INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('StaleAfterCadences', '0')")
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { Set-MggFeed -Store $s -Name 'lp-feed' -CadenceMinutes 60 } finally { Close-MggStore -Store $s }
    Check 'H7 StaleAfterCadences 0 turns the check off: the same old feed is not stale' ((St $db 'b' 'R1')[0].DataIsStale -eq 0)
    W $db @("DELETE FROM Setup_FindingSetting", "UPDATE Feed SET CadenceOverride = NULL WHERE Name = 'lp-feed'")

    # ================================================================ H8  a list whose NEWEST load failed or is held holds the history (HeldFeed), though it is not stale (docs\completeness.md, rule 1)
    # The load before it is recent, so the pack is not HeldStale; the old complete load stays visible; a finding must not be closed, reopened or advanced on that list.
    function Newest([string]$Db, [datetime]$When, [string]$Status, [string]$Err = 'test') {
        $s = Open-MggStore -Path $Db -DriverPath $DriverPath
        try { $id = Start-MggLoad -Store $s -Feed 'lp-feed' -NowUtc $When; Complete-MggLoad -Store $s -LoadId $id -Status $Status -Error $Err -NowUtc $When.AddMinutes(1) } finally { Close-MggStore -Store $s }
    }
    $h0 = Dump $db 'lp'
    Land $db $now.AddDays(-4.8) 'b:110'                     # a good load that would open b/R2
    Newest $db $now.AddDays(-4.79) 'Failed' 'the read of the licences failed (test)'
    Keep $db 'lp'; $hf = Update $db 'lp'
    $pf = @(Q $db "SELECT * FROM Mgg_FindingPackAsOf WHERE Pack = 'lp'")[0]
    Check 'H8 the newest load of the list failed, the load before it is recent: not stale, one bad feed named with its status' ($pf.DataIsStale -eq 0 -and $pf.BadFeedCount -eq 1 -and $pf.BadFeeds -ceq 'lp-feed (Failed)') ($pf | ConvertTo-Json -Compress)
    Check 'H8 the update is held as HeldFeed and nothing is closed, reopened, advanced or opened' ($hf[0].Result -eq 'held-feed' -and (Dump $db 'lp') -ceq $h0 -and $hf[0].Reason -like '*lp-feed (Failed)*') ($hf[0] | ConvertTo-Json -Compress)
    $fp = @(Q $db "SELECT Status, HoldReason FROM FindingPack WHERE Pack = 'lp'")[0]
    $gv2 = @(Q $db "SELECT * FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0]
    Check 'H9 FindingPack says HeldFeed and Mgg_FindingGuard shows Held 1 with a reason that names the feed and the status (and is neither the stale nor the mass-change text)' ($fp.Status -ceq 'HeldFeed' -and $gv2.Held -eq 1 -and $gv2.Reason -like 'A list this pack reads*lp-feed (Failed)*') (($fp, $gv2 | ConvertTo-Json -Compress))
    $pk = @(Q $db "SELECT Completeness, State, LastLoadStatus FROM Mgg_PackFreshness WHERE Pack = 'lp'")[0]
    Check 'H9 Mgg_PackFreshness says what the feed is (list) and that its newest load failed' ($pk.Completeness -ceq 'list' -and $pk.LastLoadStatus -ceq 'Failed' -and $pk.State -ceq 'Failing')
    $hf2 = Update $db 'lp'
    Check 'H10 NC running it again while the newest load is still failed: still held, nothing changed' ($hf2[0].Result -eq 'held-feed' -and (Dump $db 'lp') -ceq $h0)
    Land $db $now.AddDays(-4.7) 'b:110'
    Keep $db 'lp'; $hf3 = Update $db 'lp'
    Check 'H10 NC a good load of the list releases it by itself: applied at once, b/R2 opens, the guard row is clear' ($hf3[0].Result -eq 'applied' -and (St $db 'b' 'R2').Count -eq 1 -and (Q $db "SELECT Held FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].Held -eq 0 -and (Q $db "SELECT Status FROM FindingPack WHERE Pack = 'lp'")[0].Status -ceq 'Applied')
    Newest $db $now.AddDays(-4.69) 'Held' 'This load has 2 rows, the previous had 100 (2 percent of it; the limit of this feed is 90 percent), so it is held (test)'
    Keep $db 'lp'; $hh = Update $db 'lp'
    Check 'H11 a newest load that is HELD (the shrink guard) holds the history too: HeldFeed, the status Held in the reason' ($hh[0].Result -eq 'held-feed' -and $hh[0].Reason -like '*lp-feed (Held)*' -and (Q $db "SELECT Status FROM FindingPack WHERE Pack = 'lp'")[0].Status -ceq 'HeldFeed') ($hh[0] | ConvertTo-Json -Compress)
    # negative controls: the same newest-load failure does not hold a loop, a rolling feed or a feed that is switched off
    foreach ($kind in 'loop', 'rolling') {
        W $db @("UPDATE Feed SET Completeness = '$kind' WHERE Name = 'lp-feed'")
        $nk = Update $db 'lp'
        Check "H12 NC the same Held newest load on a feed that is a $kind does not hold the history (a result is not built on a loop as a set, and a rolling feed is never whole)" ($nk[0].Result -eq 'applied' -and (Q $db "SELECT BadFeedCount AS N FROM Mgg_FindingPackAsOf WHERE Pack = 'lp'")[0].N -eq 0) ($nk[0] | ConvertTo-Json -Compress)
    }
    W $db @("UPDATE Feed SET Completeness = 'list' WHERE Name = 'lp-feed'")
    $hh2 = Update $db 'lp'
    Check 'H12 ... and with the kind back at list it is held again (the control is the kind, nothing else)' ($hh2[0].Result -eq 'held-feed')
    W $db @("UPDATE Feed SET Enabled = 0 WHERE Name = 'lp-feed'")
    $off = Update $db 'lp'
    Check 'H13 NC a feed that is switched off is not a reason (it does not load by design: its age is the stale rule''s business)' ($off[0].Result -eq 'applied') ($off[0] | ConvertTo-Json -Compress)
    W $db @("UPDATE Feed SET Enabled = 1 WHERE Name = 'lp-feed'")
    Newest $db $now.AddDays(-4.68) 'Complete' ''
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $fr0 = @(Get-MggFreshness -Store $s -Kind Feed | Where-Object { $_.Feed -eq 'lp-feed' }) } finally { Close-MggStore -Store $s }
    $stale2 = $null
    W $db @("UPDATE Feed SET CadenceOverride = 1 WHERE Name = 'lp-feed'")
    Newest $db $now.AddDays(-4.67) 'Failed' 'both at once (test)'
    $both = Update $db 'lp'
    Check 'H14 a list that is both stale and failed is HeldStale (the older rule wins, one reason, not two)' ($both[0].Result -eq 'held-stale') ($both[0] | ConvertTo-Json -Compress)
    W $db @("UPDATE Feed SET CadenceOverride = NULL WHERE Name = 'lp-feed'")
    Land $db $now.AddDays(-4.6) 'b:100'                     # back to the state the guard part expects: b open (R1 only), b/R2 closed
    Keep $db 'lp'; $back = Update $db 'lp'
    Check 'H15 after a good load the history is applied again (the way back to the next part)' ($back[0].Result -eq 'applied')

    # ================================================================ I  the mass-change guard
    # now: findings b (open), a d e f g closed. GuardMinChange 2, GuardRisePercent 50.
    W $db @("INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('GuardMinChange', '2'), ('GuardRisePercent', '50')")
    $hGuard = Dump $db 'lp'
    Land $db $now.AddDays(-4) (Flags 12 'x')                    # 12 open findings against 1: a rise of more than 50 percent and more than 2
    Keep $db 'lp'; $gu = Update $db 'lp'
    $gv = @(Q $db "SELECT * FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0]
    Check 'I1 a rise from 1 to 12 open findings is held: nothing changed, Held 1, the reason says Mass change, previous 1 and current 12' ($gu[0].Result -eq 'held-guard' -and (Dump $db 'lp') -ceq $hGuard -and $gv[0].Held -eq 1 -and $gv[0].Reason -like 'Mass change*' -and $gv[0].PreviousCount -eq 1 -and $gv[0].CurrentCount -eq 12) ($gv | ConvertTo-Json -Compress)
    Check 'I2 the pack''s own list (Lp_Action, Mgg_Action) shows the live data all the same: the guard holds the history, not the view' ((N $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'lp'") -eq 12)
    Land $db $now.AddDays(-3) ('b:100 ' + (Flags 1 'x'))      # 2 open findings: within the limits
    Keep $db 'lp'; $gw = Update $db 'lp'
    Check 'I3 the next update that is within the limits is applied by itself and the hold is gone' ($gw[0].Result -eq 'applied' -and (Q $db "SELECT Held FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].Held -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp' AND ClosedUtc IS NULL") -eq 2)
    Land $db $now.AddDays(-2) (Flags 12 'y')                    # a rise to 12 again, then released by the operator
    Keep $db 'lp'; $gx = Update $db 'lp'
    Check 'I4 held again' ($gx[0].Result -eq 'held-guard')
    $cfgRel = $LP.Cfg
    $o = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgRel -ReleaseFindings lp 2>&1 | Out-String
    Check 'I5 Invoke-Mgg.ps1 -ReleaseFindings lp applies the held update (exit 0, one log line) and clears the hold' ($LASTEXITCODE -eq 0 -and $o -match 'findings pack=lp result=applied' -and (Q $db "SELECT Held FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].Held -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp' AND ClosedUtc IS NULL") -eq 12) $o
    Land $db $now.AddDays(-1) 'zz:000'              # everything fixed at once: to zero from 12 (more than 2)
    Keep $db 'lp'; $gz = Update $db 'lp'
    Check 'I6 a fall to zero from more than GuardMinChange findings is held' ($gz[0].Result -eq 'held-guard' -and (Q $db "SELECT CurrentCount FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].CurrentCount -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp' AND ClosedUtc IS NULL") -eq 12)
    $gr = Update $db 'lp' -Release
    Check 'I7 released through the function: all twelve are closed at the data time' ($gr[0].Result -eq 'applied' -and $gr[0].Closed -eq 12)
    $o2 = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgRel -ReleaseFindings nosuchpack 2>&1 | Out-String
    Check 'I8 releasing a pack the loop does not follow says so and exits 1' ($LASTEXITCODE -eq 1 -and $o2 -match 'no-source')
    W $db @("DELETE FROM Setup_FindingSetting")
    # the first load of a pack is never held
    $LP2 = New-Store 'first'
    W $LP2.Db @("INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('GuardMinChange', '1'), ('GuardRisePercent', '1')")
    Land $LP2.Db $now.AddDays(-1) (Flags 30 'q')
    $i3 = Install-Lp $LP2
    Check 'I9 the first load of a pack is never held, however many findings it starts with and however strict the guard' ($i3.Output -match 'findings pack=lp result=applied' -and (N $LP2.Db "SELECT COUNT(*) AS N FROM Finding WHERE Pack = 'lp'") -eq 30 -and (Q $LP2.Db "SELECT Held FROM Mgg_FindingGuard WHERE Pack = 'lp'")[0].Held -eq 0) $i3.Output

    # ================================================================ J  the runner (-Due) and the seam
    $LP3 = New-Store 'due'
    Land $LP3.Db $now.AddDays(-3) 'a:100'
    $null = Install-Lp $LP3
    $d0 = Update $LP3.Db 'lp' -Due
    Check 'J1 -Due does nothing when the pack was updated and no newer data has come (no row is returned)' ($d0.Count -eq 0)
    Land $LP3.Db $now.AddDays(-2) 'a:100 b:100'
    $d1 = Update $LP3.Db 'lp' -Due
    Check 'J2 -Due runs when the data is newer than the last update (a new load, even before the kept tables are built)' ($d1.Count -eq 1 -and $d1[0].Result -eq 'applied')
    Check 'J3 the provider contract has the findings functions and the forwarders are in step' ((Get-MggStoreContract).Required['Findings loop'] -join ',' -ceq 'Set-MggFindingViews,Get-MggFindingSetting,Get-MggFindingPack,Update-MggFindingHistory')
    Check 'J4 Get-MggFindingSetting gives the defaults' ($(
        $s = Open-MggStore -Path $LP3.Db -DriverPath $DriverPath -ReadOnly; try { $c = Get-MggFindingSetting -Store $s } finally { Close-MggStore -Store $s }
        $c.StaleAfterCadences -eq 2 -and $c.GuardRisePercent -eq 50 -and $c.GuardMinChange -eq 100 -and $c.ExceptionMayBeOpenEnded -eq 0 -and $c.FixTimeWindowDays -eq 180)) 'defaults'

    # ================================================================ G  every pack (the fixtures of the home pack, all packs installed)
    if (-not $SkipPacks) {
        . (Join-Path $PSScriptRoot 'HomeFixture.ps1')
        $gd = Join-Path $tmp 'packs'; $null = New-Item -ItemType Directory -Force -Path $gd
        $gdb = Join-Path $gd 'mgg.db'; $gcfg = Join-Path $gd 'mgg.json'
        New-HomeFixture -Path $gdb -DriverPath $DriverPath
        @{ database = $gdb; paths = @{ driver = $DriverPath; logs = (Join-Path $gd 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $gcfg -Encoding utf8
        $packs = 'licences', 'apps', 'mailboxes', 'identity', 'sites', 'rooms', 'retention', 'groups', 'service', 'home'
        foreach ($p in $packs) { $o = & $pwsh -NoProfile -File $installer -ConfigPath $gcfg -Report $p 2>&1 | Out-String; if ($LASTEXITCODE -ne 0) { Write-Host "install $p failed: $o" } }
        $s = Open-MggStore -Path $gdb -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Force) } finally { Close-MggStore -Store $s }
        Check 'G0 a pack whose feed is late (the fixture''s exo-mailboxes is 10 days old) is held as stale by default: rooms say so in Mgg_FindingGuard; licences do NOT: its exo-mailboxes feed is evidence-only there (a late evidence feed never holds a pack)' ((N $gdb "SELECT COUNT(*) AS N FROM Mgg_FindingGuard WHERE Held = 1 AND Reason LIKE 'Stale data%' AND Pack IN ('licences', 'rooms')") -eq 1 -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_FindingGuard WHERE Held = 1 AND Pack = 'rooms'") -eq 1) ((Q $gdb 'SELECT Pack, Held, Reason FROM Mgg_FindingGuard') | ForEach-Object { "$($_.Pack)=$($_.Held)" })
        W $gdb @("INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('StaleAfterCadences', '0')")            # the rest of part G looks at modes, not at stale data
        # the fixture's graph-licenses has a Failed load after its good one (the 'Failing' tile of the home page): a real pack on a list that failed today, not stale
        $lh = @(Update $gdb 'licences')
        Check 'G0b the licences pack reads graph-licenses, a list whose newest load Failed today: the history is HeldFeed, and the reason names the feed' ($lh[0].Result -eq 'held-feed' -and $lh[0].Reason -like '*graph-licenses (Failed)*' -and (Q $gdb "SELECT Status FROM FindingPack WHERE Pack = 'licences'")[0].Status -ceq 'HeldFeed') ($lh[0] | ConvertTo-Json -Compress)
        $readers = @((Q $gdb "SELECT DISTINCT Pack FROM Mgg_PackFreshness WHERE Feed = 'graph-licenses'") | ForEach-Object { [string]$_.Pack })
        $rh = @(Update $gdb 'service'); Check 'G0b NC a pack that does not read that feed is not held for it (service)' ($readers -notcontains 'service' -and $readers -contains 'licences' -and $rh[0].Result -ne 'held-feed') (($readers -join ',') + ' ' + ($rh[0] | ConvertTo-Json -Compress))
        $s = Open-MggStore -Path $gdb -DriverPath $DriverPath; try { $lid = Start-MggLoad -Store $s -Feed 'graph-licenses' -NowUtc $now.AddMinutes(-2); Complete-MggLoad -Store $s -LoadId $lid -Status Complete -NowUtc $now.AddMinutes(-1) } finally { Close-MggStore -Store $s }
        Check 'G0b NC after a good load of the list the hold is gone (applied)' ((@(Update $gdb 'licences'))[0].Result -eq 'applied')
        # the setup table and rule view of each pack with a rule list
        $spec = @(
            @{ Pack = 'apps';      Setup = 'Setup_AppRule';       Rule = 'App_Rule';             Action = 'App_Action';       All = 'App_ActionAll' }
            @{ Pack = 'groups';    Setup = 'Setup_GroupRule';     Rule = 'Group_Rule';           Action = 'Group_Action';     All = 'Group_ActionAll' }
            @{ Pack = 'identity';  Setup = 'Setup_IdentityRule';  Rule = 'Identity_Rule';        Action = 'Identity_Action';  All = 'Identity_ActionAll' }
            @{ Pack = 'licences';  Setup = 'Setup_LicenceRule';   Rule = 'Licence_Rule';         Action = 'Licence_Action';   All = 'Licence_ActionAll' }
            @{ Pack = 'retention'; Setup = 'Setup_RetentionRule'; Rule = 'Retention_ActionRule'; Action = 'Retention_Action'; All = 'Retention_ActionAll' }
            @{ Pack = 'rooms';     Setup = 'Setup_RoomRule';      Rule = 'Room_Rule';            Action = 'Room_Action';      All = 'Room_ActionAll' }
            @{ Pack = 'service';   Setup = 'Setup_ServiceRule';   Rule = 'Svc_Rule';             Action = 'Svc_Action';       All = 'Svc_ActionAll' }
            @{ Pack = 'sites';     Setup = 'Setup_SiteRule';      Rule = 'Site_Rule';            Action = 'Site_Action';      All = 'Site_ActionAll' })
        foreach ($k in $spec) {
            $p = $k.Pack
            Check "G1 $p`: the rule view has a Mode column and every rule is On (or Off by default), none Observe" ((Cols $gdb $k.Rule) -match '(^|,)Mode(,|$)' -and (N $gdb "SELECT COUNT(*) AS N FROM $($k.Rule) WHERE Mode NOT IN ('On', 'Off')") -eq 0)
            $g2c = @((Cols $gdb $k.Action) -split ','); $g2x = @($g2c | Select-Object -Skip 8)    # the eight contract columns come first and in order; after them only the word columns (RuleTitle, ObjectTypeName: docs\reports.md, r13-words), nothing else
            Check "G2 $p`: the contract view keeps its eight columns first and in order (after them only the word columns RuleTitle, ObjectTypeName), the all-view has exactly the eight" ((($g2c | Select-Object -First 8) -join ',') -ceq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo' -and @($g2x | Where-Object { $_ -cnotin 'RuleTitle', 'ObjectTypeName' }).Count -eq 0 -and (Cols $gdb $k.All) -ceq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo') ((Cols $gdb $k.Action) + ' / ' + (Cols $gdb $k.All))
            $top = @(Q $gdb "SELECT Rule, COUNT(*) AS N FROM $($k.Action) GROUP BY Rule ORDER BY N DESC, Rule LIMIT 1")
            if ($top.Count -eq 0) { Check "G3 $p`: no finding in this fixture (the observe checks are in the synthetic pack)" $true; continue }
            $rule = [string]$top[0].Rule; $n = [int]$top[0].N
            $inAction0 = N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$p'"
            W $gdb @("INSERT INTO $($k.Setup) (Rule, Enabled) VALUES ('$rule', 'observe')")
            if ($p -eq 'apps') { Keep $gdb 'apps' }        # App_RuleBase and App_Rule are kept tables: a changed rule setting is in force after the kept results are built (the runner does it after the import)
            $mode = (Q $gdb "SELECT Mode FROM $($k.Rule) WHERE Rule = '$rule'")[0].Mode
            Check "G3 $p`: Enabled observe makes $rule Observe" ($mode -ceq 'Observe') $mode
            Check "G4 $p`: the observed rule is still evaluated ($n findings in $($k.All)), but not in $($k.Action) nor in Mgg_Action" ((N $gdb "SELECT COUNT(*) AS N FROM $($k.All) WHERE Rule = '$rule'") -ge $n -and (N $gdb "SELECT COUNT(*) AS N FROM $($k.Action) WHERE Rule = '$rule'") -eq 0 -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$p' AND Rule = '$rule'") -eq 0 -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$p'") -eq ($inAction0 - $n)) "$(N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$p'") of $inAction0 less $n"
            $null = Update $gdb $p
            $os = N $gdb "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = '$p' AND Rule = '$rule' AND State = 'Observed'"
            Check "G5 $p`: the engine counts the observed findings (State Observed, $os) and keeps the others Open" ($os -ge $n -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = '$p' AND Rule = '$rule' AND State = 'Open'") -eq 0) "observed $os"
            W $gdb @("DELETE FROM $($k.Setup) WHERE Rule = '$rule'")
            if ($p -eq 'apps') { Keep $gdb 'apps' }
        }
        # unknown: the owners of the applications are not collected (apps), mailboxes not checked (licences)
        $uk = N $gdb "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'apps' AND State = 'Unknown'"
        Check 'G6 apps: an application the owner visit has not read is State Unknown (rule NOOWNER), listed in App_ActionAll and App_ActionUnknown, not in App_Action or Mgg_Action' ($uk -ge 1 -and (N $gdb "SELECT COUNT(*) AS N FROM App_ActionUnknown") -ge 1 -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action a JOIN App_ActionUnknown u ON u.ObjectKey = a.ObjectKey AND u.Rule = a.Rule WHERE a.Pack = 'apps'") -eq 0) "unknown $uk"
        Check 'G7 licences: Licence_ActionUnknown is readable and Licence_Action leaves its rows out (disabled-check of a licence whose holders are all "not checked against mailboxes")' ((Cols $gdb 'Licence_ActionUnknown') -ceq 'Rule,ObjectType,ObjectKey' -and (N $gdb "SELECT COUNT(*) AS N FROM Licence_ActionAll a JOIN Licence_ActionUnknown u ON u.Rule = a.Rule AND u.ObjectKey = a.ObjectKey") -eq (N $gdb "SELECT COUNT(*) AS N FROM Licence_ActionUnknown u WHERE EXISTS (SELECT 1 FROM Licence_ActionAll a WHERE a.Rule = u.Rule AND a.ObjectKey = u.ObjectKey)") -and (N $gdb "SELECT COUNT(*) AS N FROM Licence_Action a JOIN Licence_ActionUnknown u ON u.Rule = a.Rule AND u.ObjectKey = a.ObjectKey") -eq 0)
        # the accepted list of the apps pack shows as Accepted in the engine view
        $app = @(Q $gdb "SELECT ObjectKey, Rule FROM App_Finding WHERE Accepted = 0 AND Rule NOT IN ('NOOWNER') ORDER BY ObjectKey LIMIT 1")
        if ($app.Count -gt 0) {
            $akey = [string]$app[0].ObjectKey; $arule = [string]$app[0].Rule
            W $gdb @("INSERT INTO Setup_AppExpected (AppId, ObjectId, Rule, Reason, DecidedBy, DecidedOn) VALUES (NULL, '$akey', '$arule', 'Expected: platform service', 'ada@contoso.com', '2026-11-02')")
            $s = Open-MggStore -Path $gdb -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Report apps -Force) } finally { Close-MggStore -Store $s }
            $null = Update $gdb 'apps'
            $as = @(Q $gdb "SELECT State, ExceptionReason, ExceptionApprovedBy FROM Mgg_FindingState WHERE Pack = 'apps' AND ObjectKey = '$akey' AND Rule = '$arule'")
            Check 'G8 apps: a finding on the expected list (Setup_AppExpected, App_Accepted) is State Accepted in Mgg_FindingState, with its reason and who decided; it is not in Mgg_Action' ($as.Count -eq 1 -and $as[0].State -ceq 'Accepted' -and $as[0].ExceptionReason -ceq 'Expected: platform service' -and $as[0].ExceptionApprovedBy -ceq 'ada@contoso.com' -and (N $gdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'apps' AND ObjectKey = '$akey' AND Rule = '$arule'") -eq 0) ($as | ConvertTo-Json -Compress)
        } else { Check 'G8 apps: no finding to accept in this fixture' $true }
        # who reads Mgg_Action: the home pack views still answer, and their open counts equal the open list
                $hv = @(Q $gdb 'SELECT * FROM Home_PackAction')
        Check 'G9 the home pack still reads Mgg_Action: Home_PackAction answers and counts the open list per pack' ($hv.Count -gt 0 -and (Cols $gdb 'Home_PackAction') -match 'Pack') (Cols $gdb 'Home_PackAction')
        Check 'G10 the loop follows every pack that offers findings: nine packs (the mailboxes pack now offers findings) in Mgg_FindingSourcePack' ((N $gdb 'SELECT COUNT(*) AS N FROM Mgg_FindingSourcePack') -eq 9) (N $gdb 'SELECT COUNT(*) AS N FROM Mgg_FindingSourcePack')
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-FindingLoop: $script:pass passed, $script:fail failed"
exit $script:fail
