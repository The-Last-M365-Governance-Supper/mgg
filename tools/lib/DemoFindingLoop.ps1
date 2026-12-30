# DemoFindingLoop.ps1 - the findings loop of the demo store (docs\reports.md, "The findings loop"): history that goes back weeks, some findings closed, a few reopened, two exceptions (one
# ends soon, one has ended), one rule in observe mode and one pack whose data is stale. ONE function, called once by tools\New-MggDemoStore.ps1 after the packs are installed and their kept
# tables built. Invented data only; no random numbers: every "random" value is made from the keys of the findings themselves, so two builds give the same history.
#
#   Add-MggDemoFindingLoop -Store <open store> [-NowUtc <datetime>]
#
# What it does, in order:
#   1. records the findings of every pack the loop follows (Update-MggFindings) as if its data had been fresh, so that each pack has a history to work on;
#   2. moves first-seen back in time (0 to 119 days, by a hash of the key), so some findings are weeks old; marks a few of them reopened;
#   3. adds closed findings (fixed 1 to 30 days ago after 1 to 25 days open) for the same objects under another rule of the pack, so that Mgg_FindingFixTime and the trend have something to say;
#   4. writes one run per day for 40 days (Mgg_FindingTrend) from the history itself;
#   5. Setup_Exception: one exception that ends in 6 days (with a cost) and one that ended 4 days ago, so its finding is Open again with "exception ended on ...";
#   6. one rule of the groups pack in observe mode (Setup_GroupRule, Enabled observe);
#   7. runs the update again with the real settings: a pack whose feeds are late (the demo plants a late feed) is held as stale, which Mgg_FindingGuard shows. When no pack is stale in this
#      store, the newest load of one small pack's feed is moved back five days so that one is.
# The function leaves nothing behind that a real store would not have: only rows in Finding, FindingPack, FindingRun, Setup_Exception and Setup_GroupRule (and the age of one load).

function Add-MggDemoFindingLoop {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [datetime]$NowUtc = [datetime]::UtcNow)
    $s = $Store
    $inv = [Globalization.CultureInfo]::InvariantCulture
    function Q($sql, $p = @{}) { @(Invoke-MggQuery -Store $s -Sql $sql -Parameters $p) }
    function Ex($sql, $p = @{}) { $null = Invoke-MggNonQuery -Store $s -Sql $sql -Parameters $p }
    $today = $NowUtc.ToString('yyyy-MM-dd', $inv)
    $out = [ordered]@{ Packs = 0; Findings = 0; Closed = 0; Reopened = 0; Exceptions = 0; Observed = ''; Stale = ''; Note = '' }

    # ---- 1. a history to work on: every pack, as if its data had been fresh
    Ex "DELETE FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'staleaftercadences'"
    Ex "INSERT INTO Setup_FindingSetting (Setting, Value) VALUES ('StaleAfterCadences', '0')"
    # a list whose newest load failed (the demo plants one for the console) holds a pack (HeldFeed): for this first pass those feeds are switched off, so every pack gets its history; they are switched on again right after
    $failedLists = @(Q "SELECT f.Name AS Name FROM Feed f WHERE f.Enabled = 1 AND f.Completeness = 'list' AND (SELECT l.Status FROM ""Load"" l WHERE l.Feed = f.Name ORDER BY l.LoadId DESC LIMIT 1) IN ('Failed', 'Held')" | ForEach-Object { [string]$_.Name })
    foreach ($fn in $failedLists) { Ex "UPDATE Feed SET Enabled = 0 WHERE Name = @n" @{ n = $fn } }
    $res = @(Update-MggFindings -Store $s)
    foreach ($fn in $failedLists) { Ex "UPDATE Feed SET Enabled = 1 WHERE Name = @n" @{ n = $fn } }
    Ex "DELETE FROM Setup_FindingSetting WHERE lower(trim(Setting)) = 'staleaftercadences'"
    $out.Packs = @($res | Where-Object { $_.Result -eq 'applied' }).Count
    if ($out.Packs -eq 0) { return [pscustomobject]$out }

    # a stable number from the key of a finding: 0..9999 (the same on every build)
    $h = "(abs(unicode(substr(f.ObjectKey, 1, 1)) * 31 + unicode(substr(f.ObjectKey, -1, 1)) * 17 + length(f.ObjectKey) * 13 + unicode(substr(f.Rule, 1, 1)) * 7 + unicode(substr(f.Rule, -1, 1)) * 3) % 10000)"

    # ---- 2. first seen: 0 to 119 days before the data time of the pack; TimesSeen follows (one load a day)
    Ex ("UPDATE Finding AS f SET FirstSeenUtc = strftime('%Y-%m-%dT%H:%M:%SZ', f.LastSeenUtc, '-' || ($h % 120) || ' days'), TimesSeen = 1 + ($h % 120) " +
        "WHERE f.ClosedUtc IS NULL")
    # a few reopened (at most three per pack): open for 40 days, closed at some time and back since 6 days
    Ex ("UPDATE Finding SET FirstSeenUtc = strftime('%Y-%m-%dT%H:%M:%SZ', LastSeenUtc, '-40 days'), ReopenedCount = 1, ReopenedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', LastSeenUtc, '-6 days'), TimesSeen = 36 " +
        "WHERE rowid IN (SELECT rowid FROM (SELECT rowid, ROW_NUMBER() OVER (PARTITION BY Pack ORDER BY ObjectKey, Rule) AS rn FROM Finding WHERE ClosedUtc IS NULL) WHERE rn % 7 = 3 AND rn <= 21)")
    $out.Reopened = [int](Q 'SELECT COUNT(*) AS N FROM Finding WHERE ReopenedCount > 0')[0].N

    # ---- 3. closed findings: the same object under another rule of its pack (same object type), fixed 1 to 30 days before the data time, open for 1 to 25 days
    Ex ("INSERT OR IGNORE INTO Finding (Pack, Rule, ObjectType, ObjectKey, ObjectName, Priority, Detail, WhatToDo, FirstSeenUtc, LastSeenUtc, ClosedUtc, TimesSeen) " +
        "SELECT f.Pack, b.Rule, f.ObjectType, f.ObjectKey, f.ObjectName, b.Priority, b.Detail, b.WhatToDo, " +
        "strftime('%Y-%m-%dT%H:%M:%SZ', f.LastSeenUtc, '-' || (1 + $h % 30 + 1 + $h % 25) || ' days'), strftime('%Y-%m-%dT%H:%M:%SZ', f.LastSeenUtc, '-' || (1 + $h % 30 + 1) || ' days'), " +
        "strftime('%Y-%m-%dT%H:%M:%SZ', f.LastSeenUtc, '-' || (1 + $h % 30) || ' days'), 1 + $h % 25 " +
        "FROM (SELECT f.*, ROW_NUMBER() OVER (PARTITION BY f.Pack ORDER BY f.ObjectKey, f.Rule) AS rn FROM Finding f WHERE f.ClosedUtc IS NULL) AS f " +
        "JOIN (SELECT Pack, Rule, ObjectType, MIN(Priority) AS Priority, MIN(Detail) AS Detail, MIN(WhatToDo) AS WhatToDo FROM Finding WHERE ClosedUtc IS NULL GROUP BY Pack, Rule, ObjectType) AS b " +
        "ON b.Pack = f.Pack AND b.ObjectType = f.ObjectType AND b.Rule <> f.Rule " +
        "WHERE f.rn % 4 = 1 AND f.rn <= 60")
    $out.Closed = [int](Q 'SELECT COUNT(*) AS N FROM Finding WHERE ClosedUtc IS NOT NULL')[0].N
    $out.Findings = [int](Q 'SELECT COUNT(*) AS N FROM Finding')[0].N

    # ---- 4. the trend: one run per pack, rule and day for 40 days, counted from the history itself
    Ex 'DELETE FROM FindingRun'
    Ex ("WITH RECURSIVE dd(k) AS (SELECT 0 UNION ALL SELECT k + 1 FROM dd WHERE k < 39), " +
        "p AS (SELECT Pack, date(AsOfUtc) AS D FROM FindingPack WHERE AsOfUtc IS NOT NULL), " +
        "g AS (SELECT p.Pack AS Pack, date(p.D, '-' || dd.k || ' days') AS Day FROM p, dd) " +
        "INSERT OR REPLACE INTO FindingRun (Pack, Rule, AsOfUtc, Opened, Closed, Reopened, OpenAtEnd) " +
        "SELECT g.Pack, f.Rule, g.Day || 'T12:00:00Z', " +
        "SUM(CASE WHEN date(f.FirstSeenUtc) = g.Day THEN 1 ELSE 0 END), SUM(CASE WHEN date(f.ClosedUtc) = g.Day THEN 1 ELSE 0 END), SUM(CASE WHEN date(f.ReopenedUtc) = g.Day THEN 1 ELSE 0 END), " +
        "SUM(CASE WHEN date(f.FirstSeenUtc) <= g.Day AND (f.ClosedUtc IS NULL OR date(f.ClosedUtc) > g.Day) THEN 1 ELSE 0 END) " +
        "FROM g JOIN Finding f ON f.Pack = g.Pack AND date(f.FirstSeenUtc) <= g.Day GROUP BY g.Pack, f.Rule, g.Day")

    # ---- 5. two exceptions: one ends in 6 days (with a cost), one ended 4 days ago (its finding is Open again, and says so)
    $pick = {
        param([string[]]$Prefer, [string[]]$Not)
        foreach ($p in $Prefer) {
            if ($p -in $Not) { continue }
            $r = Q "SELECT Rule, ObjectKey, ObjectName FROM Finding WHERE Pack = @p AND ClosedUtc IS NULL AND IsUnknown = 0 AND AcceptedReason IS NULL ORDER BY FirstSeenUtc, ObjectKey LIMIT 1" @{ p = $p }
            if ($r.Count -gt 0) { return @{ Pack = $p; Rule = [string]$r[0].Rule; Key = [string]$r[0].ObjectKey; Name = [string]$r[0].ObjectName } }
        }
    }
    Ex 'DELETE FROM Setup_Exception'
    $e1 = & $pick @('groups', 'sites', 'rooms', 'identity') @()
    if ($e1) {
        Ex "INSERT INTO Setup_Exception (Pack, Rule, Kind, ObjectKey, Reason, ApprovedBy, DecidedOn, EndsOn, Cost, Currency, Note) VALUES (@p, @r, 'ObjectKey', @k, @why, 'ada@contoso.com', @d, @e, '1200', 'EUR', @n)" @{
            p = $e1.Pack; r = $e1.Rule; k = $e1.Key; why = 'Run by the service desk on purpose; nobody owns it and nobody should. Reviewed at the next audit.'
            d = $NowUtc.AddDays(-55).ToString('yyyy-MM-dd', $inv); e = $NowUtc.AddDays(6).ToString('yyyy-MM-dd', $inv); n = 'Yearly cost of keeping it: the licences it holds' }
        $out.Exceptions++
    }
    $e2 = & $pick @('apps', 'identity', 'sites', 'groups', 'rooms') @($(if ($e1) { $e1.Pack }))
    if ($e2) {
        Ex "INSERT INTO Setup_Exception (Pack, Rule, Kind, ObjectKey, Reason, ApprovedBy, DecidedOn, EndsOn, Cost, Currency, Note) VALUES (@p, @r, 'ObjectKey', @k, @why, 'bob@contoso.com', @d, @e, NULL, NULL, @n)" @{
            p = $e2.Pack; r = $e2.Rule; k = $e2.Key; why = 'Vendor migration in progress; the finding is expected until the contract ends.'
            d = $NowUtc.AddDays(-94).ToString('yyyy-MM-dd', $inv); e = $NowUtc.AddDays(-4).ToString('yyyy-MM-dd', $inv); n = 'Nobody renewed it: the finding is open again' }
        $out.Exceptions++
    }

    # ---- 6. one rule in observe mode: evaluated and recorded, not in the open list
    # (only when the groups pack is installed: Group_Action exists only then; a build of another subset of packs skips this part and says so)
    $haveGroups = (Q "SELECT 1 AS x FROM sqlite_master WHERE name = 'Group_Action' AND type IN ('view', 'table')").Count -gt 0
    $obs = if ($haveGroups) { Q "SELECT Rule, COUNT(*) AS N FROM Group_Action GROUP BY Rule HAVING COUNT(*) BETWEEN 2 AND 12 ORDER BY N DESC, Rule LIMIT 1" } else { @() }
    if (-not $haveGroups) { $out.Note = 'the groups pack is not installed in this store: no rule put in observe mode' }
    if ($obs.Count -gt 0 -and (Invoke-MggQuery -Store $s -Sql "SELECT 1 AS x FROM sqlite_master WHERE name = 'Setup_GroupRule'").Count -gt 0) {
        Ex 'DELETE FROM Setup_GroupRule WHERE upper(trim(Rule)) = @r' @{ r = ([string]$obs[0].Rule).ToUpperInvariant() }
        Ex "INSERT INTO Setup_GroupRule (Rule, Enabled, Priority) VALUES (@r, 'observe', NULL)" @{ r = [string]$obs[0].Rule }
        $out.Observed = "groups $($obs[0].Rule)"
        # the rule table was written here and not by a file import: say so (the stamp a file import makes) and build the kept results of the pack that read it again, as the runner would after an import.
        # Without it Group_Counter (kept) still counted the observed findings as open, 75 medium against the 63 of Group_Action.
        Set-MggSetupTableStamp -Store $s -Name 'GroupRule'
        $null = @(Update-MggKeptResults -Store $s -Report groups -Force)
    }

    # ---- 7. one pack with stale data: a late feed does it; when none is late, the newest load of the smallest pack's feed is moved back
    $stale = @(Q "SELECT Pack FROM Mgg_FindingPackAsOf WHERE DataIsStale = 1")
    if ($stale.Count -eq 0) {
        $f = Q "SELECT Feed FROM Mgg_PackFreshness WHERE Pack = 'service' AND Feed IS NOT NULL LIMIT 1"
        if ($f.Count -gt 0) {
            $when = $NowUtc.AddDays(-5).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv)
            Ex 'UPDATE "Load" SET StartedUtc = @w, EndedUtc = @w WHERE LoadId = (SELECT MAX(LoadId) FROM "Load" WHERE Feed = @f AND Status = ''Complete'')' @{ w = $when; f = [string]$f[0].Feed }
            $stale = @(Q "SELECT Pack FROM Mgg_FindingPackAsOf WHERE DataIsStale = 1")
        }
    }
    $null = @(Update-MggFindings -Store $s)                                  # with the real settings: the stale packs are held, which the guard view shows
    # the home page reads kept copies of the engine's open list and owner rows (Home_OpenActions, Home_OwnerRows); they were built before the exceptions and the observed rule above changed
    # the open list, so they are built again here, as the runner does after a load or a setup import. Without it Home_PackAction counted the observed findings of the groups pack as open.
    if ((Q "SELECT 1 AS x FROM KeptResult WHERE Report = 'home' LIMIT 1").Count -gt 0) { $null = @(Update-MggKeptResults -Store $s -Report home -Force) }
    $out.Stale = (($stale | ForEach-Object { $_.Pack }) -join ', ')
    [pscustomobject]$out
}
