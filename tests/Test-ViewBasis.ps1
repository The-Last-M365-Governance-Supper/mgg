# mgg-test-timeout-minutes: 30
<#
.SYNOPSIS  What a figure rests on: Mgg_PackFeed (the feeds a pack declares, known without a load), Mgg_ViewFeed (the feeds a view rests on, derived), Mgg_ViewBasis (one row per report view: complete, partial
           or not collected) and Mgg_PackFreshnessKept (the kept copy of the freshness view). docs\reports.md, "What a figure rests on".
           A  the demo store: every report view of src\ask\catalogue.json (packs only) has a row; every row is complete (the demo has a failing and a switched-off feed, but each of them has a complete load);
              every view that rests on feeds has a main feed or is declared to have none (basis.txt, '<View> = *'); the columns are the documented ones; the feeds a view rests on exist in Mgg_PackFeed;
              Mgg_PackFreshnessKept has the columns and the rows of Mgg_PackFreshness; every pack feed list has its declared feeds, evidence feeds are marked.
           B  five feeds, one at a time, made "never attempted" on a copy (no Feed row, no Load row, no landing row): the rows of the views that rest on the feed say partial or not collected and name the feed in
              words; the rows of unrelated views stay complete; the pack status counts the feed (FeedCount, FeedsNeverCompleted); the kept table is stale after the change and is rebuilt by the runner's pass.
           C  a feed attempted and failed (a Feed row, Failed loads only): the same as B; a feed with only a partial load: partial, not in FeedsNeverCompleted, counted in FeedsPartial.
           D  what rebuilds: after a load that failed, the pack status, status and verdict tables and Mgg_ViewBasis are stale (Mgg_KeptResult.Stale), and the home copy is rebuilt by Update-MggKeptResults.
           Invented rows only (contoso), temporary databases. Exit code = number of failed checks. -DemoDb <path> uses a demo store that was built already (the test copies it); without it one is built.
READS:  src\lib\Mgg.Store.psm1, tools\New-MggDemoStore.ps1, tools\lib\DemoCore.ps1, src\ask\catalogue.json, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\DemoCore.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-basis-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Rows([string]$Db, [string]$Sql) { @((QOn $Db $Sql) | ForEach-Object { $_ }) }
function WithStore([string]$Db, [scriptblock]$Do) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { & $Do $st } finally { Close-MggStore -Store $st } }
function Rebuild([string]$Db, [string[]]$Reports) { WithStore $Db { param($st) foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $st -Report $r -Force } } }
function Basis([string]$Db) { $h = @{}; foreach ($r in (QOn $Db 'SELECT * FROM Mgg_ViewBasis')) { $h[[string]$r.View] = $r }; $h }
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
    # ---------------------------------------------------------------- A the demo store
    $demo = $DemoDb
    if (-not $demo) {
        $demo = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $demo)
        $out = & pwsh -NoProfile -Command "& '$(Join-Path $root 'tools\New-MggDemoStore.ps1')' -Output '$demo' -Scale 0.5" 2>&1 | Out-String
        Check 'A0 the demo store builds' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $demo)) $out
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $demo -Destination $base
    $b = Basis $base
    $cols = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_ViewBasis') ORDER BY cid") | ForEach-Object { [string]$_.name })
    Check 'A1 Mgg_ViewBasis has the documented columns, in order (EvidenceMissing appended in round 16, Short in round 25)' (($cols -join ',') -ceq 'View,Pack,MainFeed,FeedsNeeded,FeedsMissing,MissingFeeds,Basis,Sentence,FeedsPartial,EvidenceMissing,Short') ($cols -join ',')
    $kept = (Rows $base "SELECT Name, Report FROM KeptResult WHERE Name IN ('Mgg_ViewBasis', 'Mgg_PackFreshnessKept')")
    Check 'A2 Mgg_ViewBasis and Mgg_PackFreshnessKept are kept tables of the home report' ($kept.Count -eq 2 -and @($kept | Where-Object { $_.Report -ne 'home' }).Count -eq 0)
    $isTable = (Rows $base "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('Mgg_ViewBasis', 'Mgg_PackFreshnessKept')").Count
    Check 'A3 both are tables (kept), so a page reads them at one cursor' ($isTable -eq 2)
    $cat = Get-Content -LiteralPath (Join-Path $root 'src\ask\catalogue.json') -Raw | ConvertFrom-Json
    $packViews = @($cat.views | Where-Object { $_.kind -eq 'report' -and $_.pack -and $_.name -notmatch '^(?i)mgg_' } | ForEach-Object { [string]$_.name })
    $missing = @($packViews | Where-Object { -not $b.ContainsKey($_) })
    Check "A4 every view of the ask catalogue that belongs to a report pack has a row ($($packViews.Count) views)" ($packViews.Count -gt 300 -and $missing.Count -eq 0) ("no row: " + (($missing | Select-Object -First 12) -join ', '))
    $notComplete = @($b.Values | Where-Object { $_.Basis -ne 'complete' })
    Check "A5 on the full demo store every row is complete ($($b.Count) rows)" ($b.Count -gt 300 -and $notComplete.Count -eq 0) (($notComplete | Select-Object -First 8 | ForEach-Object { "$($_.View)=$($_.Basis) [$($_.MissingFeeds)]" }) -join '; ')
    $noMain = (Rows $base "SELECT v.Pack, v.ViewName FROM (SELECT Pack, ViewName, SUM(Feed <> '') AS N, SUM(IsMain = 1) AS M, SUM(IsMain = 2) AS E FROM Mgg_ViewFeed GROUP BY Pack, ViewName) v WHERE v.N - v.E > 0 AND v.M = 0 AND v.Pack <> 'home'")
    $declStar = @{}
    foreach ($d in Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory) { $bf = Join-Path $d.FullName 'basis.txt'; if (Test-Path -LiteralPath $bf) { foreach ($l in [IO.File]::ReadAllLines($bf)) { if ($l -match '^\s*([A-Za-z][A-Za-z0-9_]*)\s*=\s*\*\s*(#.*)?$') { $declStar[$Matches[1].ToLowerInvariant()] = $true } } } }
    $bad = @($noMain | Where-Object { -not $declStar.ContainsKey(([string]$_.ViewName).ToLowerInvariant()) })
    Check 'A6 every view that rests on a feed has a main feed, or is declared "= *" (several feeds, none is the main one)' ($bad.Count -eq 0) (($bad | ForEach-Object { "$($_.Pack)/$($_.ViewName)" }) -join ', ')
    $unknownFeed = (Rows $base "SELECT DISTINCT f.Pack, f.Feed FROM Mgg_ViewFeed f WHERE f.Feed <> '' AND f.Pack <> 'home' AND NOT EXISTS (SELECT 1 FROM Mgg_PackFeed p WHERE p.Feed = f.Feed)")
    Check 'A7 every feed a view rests on is a feed some pack declares (Mgg_PackFeed)' ($unknownFeed.Count -eq 0) (($unknownFeed | ForEach-Object { "$($_.Pack)/$($_.Feed)" }) -join ', ')
    $pk = (Rows $base 'SELECT * FROM Mgg_PackFreshness ORDER BY Pack, Feed'); $pkk = (Rows $base 'SELECT * FROM Mgg_PackFreshnessKept ORDER BY Pack, Feed')
    $c1 = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_PackFreshness') ORDER BY cid") | ForEach-Object { [string]$_.name }); $c2 = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_PackFreshnessKept') ORDER BY cid") | ForEach-Object { [string]$_.name })
    Check 'A8 Mgg_PackFreshnessKept has the same columns as Mgg_PackFreshness, in the same order' (($c1 -join ',') -ceq ($c2 -join ',') -and $c1.Count -ge 18) ("$($c1 -join ',') / $($c2 -join ',')")
    Check 'A9 ... and the same rows (Pack, Feed, State, Collected, Role)' ($pk.Count -eq $pkk.Count -and $pk.Count -gt 50 -and (@(for ($i = 0; $i -lt $pk.Count; $i++) { if ("$($pk[$i].Pack)|$($pk[$i].Feed)|$($pk[$i].State)|$($pk[$i].Collected)|$($pk[$i].Role)" -ne "$($pkk[$i].Pack)|$($pkk[$i].Feed)|$($pkk[$i].State)|$($pkk[$i].Collected)|$($pkk[$i].Role)") { $i } }).Count -eq 0)) "$($pk.Count) / $($pkk.Count)"
    $roles = (Rows $base "SELECT Role, COUNT(*) AS N FROM Mgg_PackFeed GROUP BY Role")
    Check 'A10 Mgg_PackFeed has main, other and evidence feeds, and one main feed per pack' (@($roles | Where-Object { $_.Role -in 'main', 'other', 'evidence' }).Count -eq 3 -and (QOn $base "SELECT COUNT(DISTINCT Pack) AS N FROM Mgg_PackFeed WHERE Role = 'main'")[0].N -ge 11)
    $feedsOfPack = (Rows $base "SELECT Pack, COUNT(DISTINCT Feed) AS N FROM Mgg_PackFeed GROUP BY Pack"); $fp = @{}; foreach ($r in $feedsOfPack) { $fp[$r.Pack] = [int]$r.N }
    $ok = $true; $det = @()
    foreach ($pack in $fp.Keys) { $cnt = [int](QOn $base "SELECT COUNT(*) AS N FROM Mgg_PackFreshness WHERE Pack = '$pack' AND Feed IS NOT NULL")[0].N; if ($cnt -ne $fp[$pack]) { $ok = $false; $det += "$pack declared $($fp[$pack]) freshness $cnt" } }
    Check 'A11 the freshness view lists exactly the feeds the pack declares' $ok ($det -join '; ')

    $mf = @{ Licence_Projection = 'graph-licenses'; Licence_Cost = 'graph-licenses'; Licence_Product = 'graph-licenses'; Licence_FirstSeen = 'graph-licenses'; Room_Utilisation = 'graph-room-schedule'; Room_Approver = 'exo-calendar-processing'; Site_AdminSetting = 'spo-site-admin'; App_Redirect = 'graph-applications'; Licence_Person = 'graph-user-licenses' }
    $wrong = @($mf.Keys | Where-Object { $b[$_].MainFeed -ne $mf[$_] })
    Check 'A12 the main feed of the pool views of the licences pack is graph-licenses (not the pack main graph-user-licenses), and the views of other packs whose figure rests on another feed than the pack main say so' ($wrong.Count -eq 0) (($wrong | ForEach-Object { "$_=$($b[$_].MainFeed)" }) -join ', ')

    # ---------------------------------------------------------------- B never attempted
    function Make-Copy([string]$Name, [string]$Feed, [string]$State) {
        $db = Join-Path $tmp "$Name.db"; Copy-Item -LiteralPath $base -Destination $db
        WithStore $db { param($st) $null = Set-MggDemoFeedState -Store $st -Feed $Feed -State $State }
        $db
    }
    $words = @{}; foreach ($r in (QOn $base 'SELECT Feed, Title FROM Mgg_FeedWord')) { $words[$r.Feed] = [string]$r.Title }
    $cases = @(
        @{ Feed = 'exo-mailbox-permissions'; Hit = 'Mailbox_Action'; Pack = 'mailboxes'; Words = 'full access' },
        @{ Feed = 'graph-user-licenses'; Hit = 'Licence_Person'; Pack = 'licences'; Words = 'licences held'; Expect = @{ Licence_Projection = 'partial'; Licence_Cost = 'partial'; Licence_Product = 'partial'; Licence_FirstSeen = 'partial' } },
        @{ Feed = 'graph-licenses'; Hit = 'Licence_Projection'; Pack = 'licences'; Words = 'licences bought'; Expect = @{ Licence_Projection = 'not collected'; Licence_Cost = 'not collected'; Licence_Product = 'not collected'; Licence_FirstSeen = 'not collected'; Licence_Person = 'partial' } },
        @{ Feed = 'graph-room-schedule'; Hit = 'Room_Utilisation'; Pack = 'rooms'; Words = 'room schedules'; Expect = @{ Room_Utilisation = 'not collected'; Room_UsageByDay = 'not collected'; Room_Approver = 'complete' } },
        @{ Feed = 'graph-places'; Hit = 'Room_Action'; Pack = 'rooms'; Words = 'rooms and room lists' },
        @{ Feed = 'powerbi-scan'; Hit = 'PowerBi_Action'; Pack = 'powerbi'; Words = 'power bi' },
        @{ Feed = 'graph-user-auth-methods'; Hit = 'Identity_User'; Pack = 'identity'; Words = 'sign-in methods' })
    foreach ($c in $cases) {
        $db = Make-Copy ('n_' + $c.Feed) $c.Feed NeverAttempted
        $feedRow = (Rows $db "SELECT 1 AS X FROM Feed WHERE Name = '$($c.Feed)' UNION ALL SELECT 1 FROM ""Load"" WHERE Feed = '$($c.Feed)' UNION ALL SELECT 1 FROM FeedTable WHERE Feed = '$($c.Feed)'").Count
        Check "B1 $($c.Feed): never attempted means no Feed row, no Load row, no FeedTable row" ($feedRow -eq 0)
        Rebuild $db @($c.Pack, 'home')
        $nb = Basis $db
        $shorts = @($nb.Values | ForEach-Object { $_.Short } | Where-Object { $_ -and $_ -isnot [DBNull] } | Select-Object -Unique)
        Check "B8 $($c.Feed): every Short the engine produces is one of the two short forms and at most 16 characters ($($shorts -join ', '))" (@($shorts | Where-Object { $_ -cnotin 'Not collected', 'Partly collected' -or $_.Length -gt 16 }).Count -eq 0 -and $shorts.Count -ge 1)
        $rest = @((Rows $db "SELECT DISTINCT ViewName FROM Mgg_ViewFeed WHERE Feed = '$($c.Feed)' AND Pack <> 'home'") | ForEach-Object { [string]$_.ViewName })
        $notSaid = @($rest | Where-Object { $nb[$_].Basis -notin 'partial', 'not collected' })
        Check "B2 $($c.Feed): the $($rest.Count) views that rest on it say partial or not collected" ($rest.Count -gt 0 -and $notSaid.Count -eq 0) (($notSaid | Select-Object -First 6) -join ', ')
        $unnamed = @($rest | Where-Object { $nb[$_].MissingFeeds -notmatch [regex]::Escape($(if ($words.ContainsKey($c.Feed)) { $words[$c.Feed] } else { $c.Feed })) -or [string]::IsNullOrWhiteSpace($nb[$_].Sentence) })
        Check "B3 $($c.Feed): each of them names the feed in words and has a sentence" ($unnamed.Count -eq 0) (($unnamed | Select-Object -First 4 | ForEach-Object { "$_=$($nb[$_].MissingFeeds)/$($nb[$_].Sentence)" }) -join '; ')
        $other = @($nb.Keys | Where-Object { $rest -notcontains $_ -and $nb[$_].Pack -ne 'home' -and $nb[$_].Basis -ne 'complete' })
        Check "B4 $($c.Feed): the views that do not rest on it stay complete" ($other.Count -eq 0) (($other | Select-Object -First 6) -join ', ')
        Check "B5 $($c.Feed): $($c.Hit) says $($nb[$c.Hit].Basis); its sentence ($($nb[$c.Hit].Sentence)) names the feed" ($nb[$c.Hit].Basis -in 'partial', 'not collected' -and $nb[$c.Hit].Sentence -match [regex]::Escape($c.Words.Substring(0, [Math]::Min(8, $c.Words.Length)))) $nb[$c.Hit].Sentence
        # round 16 (ask 56): the main feed of a view is the feed its figure is about, declared in basis.txt where the pack's main feed is not it
        if ($c.Expect) { foreach ($ek in @($c.Expect.Keys)) { Check "B7 $($c.Feed): $ek says $($c.Expect[$ek])" ($nb[$ek].Basis -eq $c.Expect[$ek]) "$($nb[$ek].Basis) / main $($nb[$ek].MainFeed)" } }
        $ps = (Rows $db "SELECT FeedCount, FeedsNeverCompleted FROM $(@{ mailboxes = 'Mailbox'; licences = 'Licence'; rooms = 'Room'; powerbi = 'PowerBi'; identity = 'Identity' }[$c.Pack])_PackStatus")[0]
        $ps0 = (Rows $base "SELECT FeedCount, FeedsNeverCompleted FROM $(@{ mailboxes = 'Mailbox'; licences = 'Licence'; rooms = 'Room'; powerbi = 'PowerBi'; identity = 'Identity' }[$c.Pack])_PackStatus")[0]
        Check "B6 $($c.Feed): the pack status still counts the feed (FeedCount $($ps.FeedCount) = $($ps0.FeedCount)) and counts it as never completed ($($ps0.FeedsNeverCompleted) -> $($ps.FeedsNeverCompleted))" ($ps.FeedCount -eq $ps0.FeedCount -and $ps.FeedsNeverCompleted -eq $ps0.FeedsNeverCompleted + 1)
        Remove-Item -LiteralPath $db -Force
    }

    # ---------------------------------------------------------------- C attempted and failed; partial only
    $dbf = Make-Copy 'failed' 'exo-mailbox-permissions' Failed
    $fr = (Rows $dbf "SELECT COUNT(*) AS N, SUM(Status = 'Failed') AS F FROM ""Load"" WHERE Feed = 'exo-mailbox-permissions'")[0]
    Check 'C1 a failed feed has a Feed row, Failed loads only and no landing row' ((QOn $dbf "SELECT COUNT(*) AS N FROM Feed WHERE Name = 'exo-mailbox-permissions'")[0].N -eq 1 -and $fr.N -ge 1 -and $fr.N -eq $fr.F -and (QOn $dbf 'SELECT COUNT(*) AS N FROM Exo_MailboxPermission')[0].N -eq 0)
    Rebuild $dbf @('mailboxes', 'home')
    $fb = Basis $dbf
    Check 'C2 a failed feed reads like a never attempted one: Mailbox_Action is partial and names it' ($fb['Mailbox_Action'].Basis -eq 'partial' -and $fb['Mailbox_Action'].MissingFeeds -match 'ull access')
    $fm = (Rows $dbf "SELECT State, Collected, Attempted FROM Mgg_PackFreshness WHERE Pack = 'mailboxes' AND Feed = 'exo-mailbox-permissions'")[0]
    Check 'C3 the freshness says Failing, Attempted 1, Collected none' ($fm.State -eq 'Failing' -and $fm.Attempted -eq 1 -and $fm.Collected -eq 'none') "$($fm.State) $($fm.Attempted) $($fm.Collected)"
    $dbp = Make-Copy 'partial' 'exo-mailbox-permissions' Failed
    WithStore $dbp { param($st) $null = Invoke-MggNonQuery -Store $st -Sql "UPDATE ""Load"" SET Status = 'Partial', ""Rows"" = 10 WHERE Feed = 'exo-mailbox-permissions'" }
    Rebuild $dbp @('mailboxes', 'home')
    $pb = Basis $dbp; $pst = (Rows $dbp 'SELECT FeedCount, FeedsNeverCompleted, FeedsPartial, DataAsOfSentence FROM Mailbox_PackStatus')[0]; $pst0 = (Rows $base 'SELECT FeedCount, FeedsNeverCompleted, FeedsPartial FROM Mailbox_PackStatus')[0]
    Check 'C4 a feed with only partial loads: counted in FeedsPartial, not in FeedsNeverCompleted' ($pst.FeedsPartial -eq 1 -and $pst.FeedsNeverCompleted -eq $pst0.FeedsNeverCompleted -and $pst.DataAsOfSentence -match 'in part') "$($pst.FeedsPartial) $($pst.FeedsNeverCompleted) $($pst.DataAsOfSentence)"
    Check 'C5 ... and the views that rest on it say partial (read in part), never complete' ($pb['Mailbox_Action'].Basis -eq 'partial' -and $pb['Mailbox_Action'].FeedsPartial -eq 1 -and $pb['Mailbox_Action'].Sentence -match 'only in part') "$($pb['Mailbox_Action'].Basis) $($pb['Mailbox_Action'].Sentence)"
    $mt = @{}; foreach ($r in (QOn $dbp 'SELECT * FROM Mailbox_Status')) { $mt[$r.Topic] = $r }
    Check 'C6 ... and the topic that rests on it (access) carries the Note partial and is not good' ($mt['access'].Note -eq 'partial' -and $mt['access'].State -ne 'good') "$($mt['access'].Note) $($mt['access'].State)"

    # ---------------------------------------------------------------- E one row per view AND feed (round 16, asks 57, 60, 63): Mgg_ViewFeedState, the evidence feeds, the copilot views
    function Agree([string]$Db, [string]$Label) {
        # Mgg_ViewBasis is built from Mgg_ViewFeedState: per view the same count of feeds, of feeds missing, of partial ones, and the same words
        $d = Rows $Db "SELECT b.""View"" AS V, b.Basis AS Basis, b.FeedsNeeded AS N, b.FeedsMissing AS M, s.N AS SN, s.M AS SM FROM Mgg_ViewBasis b LEFT JOIN (SELECT ""View"" AS V, Pack AS P, COUNT(*) AS N, SUM(Collected <> 'complete') AS M FROM Mgg_ViewFeedState GROUP BY ""View"", Pack) s ON s.V = b.""View"" AND s.P = b.Pack WHERE b.FeedsNeeded <> COALESCE(s.N, 0) OR b.FeedsMissing <> COALESCE(s.M, 0) OR (b.Basis = 'complete' AND COALESCE(s.M, 0) > 0 AND b.FeedsNeeded > (SELECT COUNT(*) FROM Mgg_ViewFeedState e WHERE e.""View"" = b.""View"" AND e.Pack = b.Pack AND e.Role = 'evidence'))"
        Check "E1 $Label`: Mgg_ViewBasis and Mgg_ViewFeedState agree on every view (feeds needed, feeds missing; a view with a required feed missing is never complete)" ($d.Count -eq 0) (($d | Select-Object -First 5 | ForEach-Object { "$($_.V) $($_.Basis) $($_.N)/$($_.M) vs $($_.SN)/$($_.SM)" }) -join '; ')
    }
    $colsS = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_ViewFeedState') ORDER BY cid") | ForEach-Object { [string]$_.name })
    Check 'E2 Mgg_ViewFeedState has the documented columns, in order, and is a kept table of the home report' (($colsS -join ',') -ceq 'View,Pack,Feed,Role,FeedTitle,Collected,HasCompleteLoad,State,Sentence' -and (Rows $base "SELECT 1 AS X FROM KeptResult WHERE Name = 'Mgg_ViewFeedState' AND Report = 'home'").Count -eq 1 -and (Rows $base "SELECT 1 AS X FROM sqlite_master WHERE type = 'table' AND name = 'Mgg_ViewFeedState'").Count -eq 1) ($colsS -join ',')
    $cols2 = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_ViewBasis') ORDER BY cid") | ForEach-Object { [string]$_.name })
    Check 'E3 Mgg_ViewBasis keeps its columns and has Short appended at the end (after EvidenceMissing)' (($cols2 -join ',') -ceq 'View,Pack,MainFeed,FeedsNeeded,FeedsMissing,MissingFeeds,Basis,Sentence,FeedsPartial,EvidenceMissing,Short') ($cols2 -join ',')
    Check 'E3b Mgg_ViewBasis.View is the key of the kept table: A1 above still reads the first nine columns' (($cols2[0..8] -join ',') -ceq 'View,Pack,MainFeed,FeedsNeeded,FeedsMissing,MissingFeeds,Basis,Sentence,FeedsPartial')
    # Short: the two or three words a tile says when it has no room for the Sentence (the Sentence goes to the panel description)
    $sh = (Rows $base "SELECT Basis, Short, COUNT(*) AS N FROM Mgg_ViewBasis GROUP BY Basis, Short")
    Check 'E3c Short is NULL while the basis is complete (every row of the full demo store)' (@($sh | Where-Object { $_.Basis -eq 'complete' -and $null -ne $_.Short -and $_.Short -isnot [DBNull] }).Count -eq 0)
    $gu = (Rows $base "SELECT Feed, Role FROM Mgg_ViewFeedState WHERE ""View"" = 'Group_UsedFor' ORDER BY Feed")
    Check 'E4 the evidence feeds that no view listed before are rows: Group_UsedFor rests on the teams, the licensing groups and the site list as evidence' (@($gu | Where-Object { $_.Role -eq 'evidence' } | ForEach-Object { $_.Feed }) -contains 'graph-teams' -and @($gu | Where-Object { $_.Role -eq 'evidence' } | ForEach-Object { $_.Feed }) -contains 'graph-licensing-groups' -and @($gu | Where-Object { $_.Role -eq 'evidence' } | ForEach-Object { $_.Feed }) -contains 'spo-site-web') (($gu | ForEach-Object { "$($_.Feed)=$($_.Role)" }) -join ',')
    $oneRole = (Rows $base "SELECT ""View"", Pack, COUNT(*) AS N FROM Mgg_ViewFeedState GROUP BY ""View"", Pack, Feed HAVING COUNT(*) > 1")
    Check 'E5 one row per view and feed' ($oneRole.Count -eq 0 -and (QOn $base 'SELECT COUNT(*) AS N FROM Mgg_ViewFeedState')[0].N -gt 1000)
    $oneMain = (Rows $base "SELECT ""View"", Pack, SUM(Role = 'main') AS M FROM Mgg_ViewFeedState GROUP BY ""View"", Pack HAVING SUM(Role = 'main') > 1")
    Check 'E6 no view has two main feeds' ($oneMain.Count -eq 0)
    $seat = (Rows $base "SELECT Feed, Role FROM Mgg_ViewFeedState WHERE ""View"" = 'Copilot_Seat' ORDER BY Feed")
    Check 'E7 the copilot seat view lists the feeds it reads: not the summary and the trend report (round 16, ask 63)' (@($seat | Where-Object { $_.Feed -match 'user-count' }).Count -eq 0 -and @($seat | Where-Object { $_.Feed -eq 'graph-report-copilot-usage-user-detail' -and $_.Role -eq 'main' }).Count -eq 1) (($seat | ForEach-Object { "$($_.Feed)=$($_.Role)" }) -join ',')
    Agree $base 'the demo store'
    foreach ($ec in @(
        @{ Feed = 'graph-teams'; Pack = 'groups'; Name = 'e_teams'; Partial = @('Group_UsedFor'); Complete = @('Group_Directory'); Words = 'team' },
        @{ Feed = 'graph-report-copilot-user-count-trend'; Pack = 'copilot'; Name = 'e_trend'; Partial = @(); Complete = @('Copilot_Seat', 'Copilot_Totals', 'Copilot_UseAsOf'); NotCollected = @('Copilot_Trend'); Words = 'trend' })) {
        $de = Make-Copy $ec.Name $ec.Feed NeverAttempted
        Rebuild $de @($ec.Pack, 'home')
        $eb = Basis $de
        foreach ($v in $ec.Partial) { Check "E8 $($ec.Feed) never attempted: $v is partial (an evidence feed unread is never complete) and names it" ($eb[$v].Basis -eq 'partial' -and $eb[$v].EvidenceMissing -ge 1 -and $eb[$v].MissingFeeds -match $ec.Words) "$($eb[$v].Basis) / $($eb[$v].MissingFeeds)" }
        foreach ($v in @($ec.NotCollected)) { if ($v) { Check "E9b $($ec.Feed) never attempted: $v is the view about it and says not collected" ($eb[$v].Basis -eq 'not collected') "$($eb[$v].Basis)" } }
        foreach ($v in $ec.Complete) { Check "E9 $($ec.Feed) never attempted: $v does not rest on it and stays complete" ($eb[$v].Basis -eq 'complete') "$($eb[$v].Basis) / $($eb[$v].MissingFeeds)" }
        $st = (Rows $de "SELECT ""View"", Role, State FROM Mgg_ViewFeedState WHERE Feed = '$($ec.Feed)' AND State <> 'never attempted'")
        Check "E10 $($ec.Feed): every row of that feed in Mgg_ViewFeedState says never attempted" ($st.Count -eq 0 -and (QOn $de "SELECT COUNT(*) AS N FROM Mgg_ViewFeedState WHERE Feed = '$($ec.Feed)'")[0].N -gt 0)
        Agree $de $ec.Feed
        if ($ec.Feed -eq 'graph-teams') {
            $uses = (Rows $de "SELECT Sentence, Basis FROM Mgg_ViewBasis WHERE ""View"" = 'Group_UsedFor'")[0]
            $topic = (Rows $de "SELECT Sentence FROM Group_Status WHERE Topic = 'use'")[0]
            Check 'E11 Group_UsedFor does not say complete while the use topic says uses were not read: both name the teams' ($uses.Basis -ne 'complete' -and $uses.Sentence -match 'eams' -and $topic.Sentence -match 'team') "$($uses.Basis) / $($uses.Sentence) / $($topic.Sentence)"
        }
        Remove-Item -LiteralPath $de -Force
    }

    # ---------------------------------------------------------------- F the demo switches of round 16 (ask 65): a feed read in part, a feed with two loads
    Check 'F1 the plain demo store has no change rows for retention (one load) and no feed read in part' ((QOn $base 'SELECT COUNT(*) AS N FROM Retention_Change')[0].N -eq 0 -and (QOn $base "SELECT COUNT(*) AS N FROM Mgg_PackFreshness WHERE Collected = 'partial'")[0].N -eq 0)
    $dpf = Make-Copy 'partial2' 'exo-mailbox-permissions' Partial
    Rebuild $dpf @('mailboxes', 'home')
    $pf = (Rows $dpf "SELECT Collected, State FROM Mgg_PackFreshness WHERE Pack = 'mailboxes' AND Feed = 'exo-mailbox-permissions'")[0]
    $pfs = (Rows $dpf 'SELECT FeedsPartial, FeedsNeverCompleted FROM Mailbox_PackStatus')[0]; $pbs = Basis $dpf
    $rs = (Rows $dpf "SELECT State FROM Mgg_RuleState WHERE Pack = 'mailboxes' AND Rule IN (SELECT Rule FROM Mgg_RuleFeed WHERE Feed = 'exo-mailbox-permissions')")
    Check 'F2 Set-MggDemoFeedState -State Partial: the feed is collected in part, FeedsPartial 1, its views are partial, and a rule that names it says Partial (no Partial case was seen outside a simulation before)' ($pf.Collected -eq 'partial' -and $pfs.FeedsPartial -eq 1 -and $pbs['Mailbox_Action'].Basis -eq 'partial' -and $rs.Count -gt 0 -and @($rs | Where-Object { $_.State -eq 'Partial' }).Count -gt 0) "$($pf.Collected) $($pfs.FeedsPartial) $($pbs['Mailbox_Action'].Basis) $(($rs | ForEach-Object { $_.State }) -join ',')"
    $dtl = Join-Path $tmp 'twoloads.db'; Copy-Item -LiteralPath $base -Destination $dtl
    $cp = WithStore $dtl { param($st) Add-MggDemoEarlierLoad -Store $st -Feed 'spo-site-preservation-hold' }
    Rebuild $dtl @('retention')
    $rc = (Rows $dtl 'SELECT Change, COUNT(*) AS N FROM Retention_Change GROUP BY Change')
    Check 'F3 Add-MggDemoEarlierLoad (-TwoLoads spo-site-preservation-hold): two loads that are not baselines, and Retention_Change has rows (the newest visit holds more than the earlier one: Grew)' ($cp -gt 0 -and @($rc | Where-Object { $_.Change -eq 'Grew' }).Count -eq 1 -and (QOn $dtl "SELECT COUNT(*) AS N FROM ""Load"" WHERE Feed = 'spo-site-preservation-hold' AND Status = 'Complete' AND IsBaseline = 0")[0].N -eq 2) "$cp / $(($rc | ForEach-Object { "$($_.Change)=$($_.N)" }) -join ',')"

    # ---------------------------------------------------------------- G rule state: Title, the two identity rules that read methods, the kept copy, copilot status as kept tables (asks 58, 59, 64)
    $rcols = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_RuleState') ORDER BY cid") | ForEach-Object { [string]$_.name }); $kcols = @((QOn $base "SELECT name FROM pragma_table_info('Mgg_RuleStateKept') ORDER BY cid") | ForEach-Object { [string]$_.name })
    Check 'G1 Mgg_RuleState keeps Pack, Rule, State, Missing (a Title there made five rule list sources too deep for SQLite 3.54.1); Mgg_RuleStateKept has the same four and, appended, Title' (($rcols -join ',') -ceq 'Pack,Rule,State,Missing' -and ($kcols -join ',') -ceq 'Pack,Rule,State,Missing,Title') "$($rcols -join ',') / $($kcols -join ',')"
    $rt = (Rows $base "SELECT Pack, Rule, Title FROM Mgg_RuleStateKept WHERE Pack = 'sites' AND Rule = 'GroupGone'")
    $noTitle = (Rows $base "SELECT COUNT(*) AS N FROM Mgg_RuleStateKept s WHERE s.Pack IN ('sites', 'groups', 'identity') AND s.Title IS NULL")[0].N
    Check 'G2 Title is the title of the rule as the pack says it (sites GroupGone: Group deleted, site remains) and no rule of sites, groups and identity lacks one' ($rt.Count -eq 1 -and $rt[0].Title -eq 'Group deleted, site remains' -and [int]$noTitle -eq 0) "$($rt[0].Title) / $noTitle"
    $idr = (Rows $base "SELECT Rule, State FROM Mgg_RuleState WHERE Pack = 'identity' AND Rule IN ('WEAK-PHONE', 'PHONE-BESIDE-STRONG')")
    Check 'G3 WEAK-PHONE and PHONE-BESIDE-STRONG (default off, they read the sign-in methods) have a row in Mgg_RuleState: Evaluated on the demo store' ($idr.Count -eq 2 -and @($idr | Where-Object { $_.State -ne 'Evaluated' }).Count -eq 0) (($idr | ForEach-Object { "$($_.Rule)=$($_.State)" }) -join ',')
    $kc = (Rows $base "SELECT (SELECT COUNT(*) FROM Mgg_RuleState) AS A, (SELECT COUNT(*) FROM Mgg_RuleStateKept) AS B, (SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name IN ('Mgg_RuleStateKept', 'Copilot_Status', 'Copilot_Verdict')) AS T")[0]
    Check 'G4 Mgg_RuleStateKept, Copilot_Status and Copilot_Verdict are kept tables; the kept rule state has the rows of the view' ($kc.T -eq 3 -and $kc.A -eq $kc.B -and $kc.A -gt 50) "$($kc.A) $($kc.B) $($kc.T)"
    $nm = Make-Copy 'n_methods' 'graph-user-auth-methods' NeverAttempted
    $nr = (Rows $nm "SELECT Rule, State FROM Mgg_RuleState WHERE Pack = 'identity' AND Rule IN ('WEAK-PHONE', 'PHONE-BESIDE-STRONG')")
    Check 'G5 with the sign-in methods never attempted both are Not collected' ($nr.Count -eq 2 -and @($nr | Where-Object { $_.State -ne 'Not collected' }).Count -eq 0)
    Remove-Item -LiteralPath $nm -Force

    # ---------------------------------------------------------------- D what rebuilds
    $dbk = Join-Path $tmp 'kept.db'; Copy-Item -LiteralPath $base -Destination $dbk
    $st0 = (Rows $dbk "SELECT Name, Stale FROM Mgg_KeptResult WHERE Name IN ('Mailbox_PackStatus', 'Mailbox_Status', 'Mailbox_Verdict', 'Mgg_ViewBasis', 'Mgg_PackFreshnessKept')")
    Check 'D1 before any new load the status tables and the home tables are not stale' (@($st0 | Where-Object { [int]$_.Stale -ne 0 }).Count -eq 0 -and $st0.Count -eq 5) (($st0 | ForEach-Object { "$($_.Name)=$($_.Stale)" }) -join ',')
    WithStore $dbk { param($st) $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO ""Load"" (Feed, Status, StartedUtc, EndedUtc, ""Rows"", Error, Host) VALUES ('exo-mailboxes', 'Failed', '2026-01-01T00:00:00Z', '2026-01-01T00:00:01Z', 0, 'refused', 'CONTOSO-GRID-1')" }
    $st1 = (Rows $dbk "SELECT Name, Stale FROM Mgg_KeptResult WHERE Name IN ('Mailbox_PackStatus', 'Mailbox_Status', 'Mailbox_Verdict', 'Mgg_ViewBasis', 'Mgg_PackFreshnessKept', 'Mailbox_ActionAll', 'Svc_PackStatus')")
    Check 'D2 after a load that FAILED the pack status, status, verdict and the home tables are stale (and a pack that does not read the feed is not)' (@($st1 | Where-Object { $_.Name -in 'Mailbox_PackStatus', 'Mailbox_Status', 'Mailbox_Verdict', 'Mgg_ViewBasis', 'Mgg_PackFreshnessKept' -and [int]$_.Stale -ne 1 }).Count -eq 0 -and (@($st1 | Where-Object { $_.Name -eq 'Svc_PackStatus' })[0].Stale -eq 0) -and (@($st1 | Where-Object { $_.Name -eq 'Mailbox_ActionAll' })[0].Stale -eq 0)) (($st1 | ForEach-Object { "$($_.Name)=$($_.Stale)" }) -join ',')
    $res = WithStore $dbk { param($st) @(Update-MggKeptResults -Store $st) }
    $built = @($res | Where-Object { $_.Result -eq 'built' } | ForEach-Object { $_.Name })
    Check 'D3 the runner pass (Update-MggKeptResults without -Force) rebuilds them, and not the status of a pack that does not read the feed' ((@('Mailbox_PackStatus', 'Mailbox_Status', 'Mailbox_Verdict', 'Mgg_ViewBasis', 'Mgg_PackFreshnessKept') | Where-Object { $built -notcontains $_ }).Count -eq 0 -and ($built -notcontains 'Svc_PackStatus') -and ($built -notcontains 'Mailbox_ActionAll')) ($built -join ',')
    $st2 = (Rows $dbk "SELECT Name FROM Mgg_KeptResult WHERE Stale = 1 AND Name IN ('Mailbox_PackStatus', 'Mailbox_Status', 'Mgg_ViewBasis')")
    Check 'D4 and they are current afterwards' ($st2.Count -eq 0) (($st2 | ForEach-Object { $_.Name }) -join ',')
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`nTest-ViewBasis: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
