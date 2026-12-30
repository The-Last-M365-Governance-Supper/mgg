# DemoEngine.ps1 - the engine's own ledger and telemetry of the demo store: hosts, HttpMinute (calls per minute, refusals, waits), and a few planted feed problems for the home page (late, failing, off, parked visit items). Runs LAST: it tolerates missing feeds.
# Invented data only; every random choice comes from the seeded Demo-* helpers of DemoCore.ps1.

function Add-MggDemoEngine($ctx) {
    $s = $ctx.Store; $now = $ctx.Now; $rows = 0
    function Q($sql, $p = @{}) { @(Invoke-MggQuery -Store $s -Sql $sql -Parameters $p) }
    function Ex($sql, $p = @{}) { $null = Invoke-MggNonQuery -Store $s -Sql $sql -Parameters $p }
    function IsoMin([datetime]$d) { $d.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm':00Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Ago([double]$minutes) { $now.AddMinutes(-$minutes).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }

    # ---------------------------------------------------------------- hosts
    foreach ($h in 'CONTOSO-GRID-1', 'CONTOSO-GRID-2') { $null = Register-MggHost -Store $s -Name $h -NowUtc $now.AddMinutes(-(Demo-Int $ctx 2 20)) }
    $null = Set-MggHost -Store $s -Name 'CONTOSO-GRID-3' -Enabled $false -Note 'retired test runner, kept out of the schedule' -ChangedBy 'admin@contoso.com' -NowUtc $now.AddDays(-20)

    $feeds = Q 'SELECT Name, Shape, Connector, CadenceMinutes FROM Feed ORDER BY Name'

    # ---------------------------------------------------------------- HttpMinute: 14 days, per connector a night pass and an afternoon pass
    $connectors = @(
        @{ Name = 'graph'; Host = 'graph.microsoft.com'; Base = 55; Burst = 140; Limit = 2000 }
        @{ Name = 'spo'; Host = 'contoso-admin.sharepoint.com'; Base = 30; Burst = 70; Limit = 600 }
        @{ Name = 'exo'; Host = 'outlook.office365.com'; Base = 25; Burst = 60; Limit = 480 }
        @{ Name = 'powerbi'; Host = 'api.powerbi.com'; Base = 8; Burst = 20; Limit = 200 })
    $edges = @(30, 75, 150, 300, 600, 1200, 2400, 4200)
    $usedLoads = @{}      # a load is the target of one pass at most: its calls and waits then fit inside its own duration (see the fix-up at the end)
    foreach ($c in $connectors) {
        $cf = @($feeds | Where-Object { $_.Connector -eq $c.Name })
        $loads = @{}
        foreach ($f in $cf) { $loads[$f.Name] = @(Q 'SELECT LoadId FROM "Load" WHERE Feed = @f AND Status = ''Complete'' ORDER BY LoadId' @{ f = $f.Name } | ForEach-Object { [long]$_.LoadId }) }
        $batch = [System.Collections.Generic.List[object]]::new()
        for ($day = 14; $day -ge 0; $day--) {
            $dayStart = $now.Date.AddDays(-$day)
            foreach ($pass in @(@{ Hour = 1; Len = (Demo-Int $ctx 150 220) }, @{ Hour = 13; Len = (Demo-Int $ctx 35 70) })) {
                $t0 = $dayStart.AddHours($pass.Hour).AddMinutes((Demo-Int $ctx 0 25))
                $feedName = ''; $loadId = 0
                if ($cf.Count -gt 0) {
                    $pf = $cf[(Demo-Int $ctx 0 ($cf.Count - 1))]; $feedName = $pf.Name
                    $cand = @($loads[$feedName] | Where-Object { -not $usedLoads.ContainsKey($_) })
                    if ($cand.Count -gt 0) { $loadId = $cand[(Demo-Int $ctx 0 ($cand.Count - 1))]; $usedLoads[$loadId] = $true }
                }
                $chance = if ($c.Name -eq 'graph') { 0.28 } else { 0.08 }
                $throttleAt = if (Demo-Chance $ctx $chance) { Demo-Int $ctx 25 ($pass.Len - 8) } else { -1 }
                $pace = $c.Base + (Demo-Int $ctx -8 8)
                for ($m = 0; $m -lt $pass.Len; $m++) {
                    $t = $t0.AddMinutes($m); if ($t -gt $now) { break }
                    if ($m % 47 -eq 46) { continue }
                    $b0 = [int]($pass.Len / 3)
                    if ($m -ge $b0 -and $m -lt ($b0 + 25) -and $day % 2 -eq 0) { $pace = $c.Burst } elseif ($m -ge ($b0 + 25)) { $pace = $c.Base + (Demo-Int $ctx -8 8) }
                    $req = [math]::Max(3, $pace + (Demo-Int $ctx -10 10)); $thr = 0; $told = 0.0; $wCool = 0.0; $scope = $null; $s429 = 0; $warn = 0
                    $pct = [math]::Min(0.99, [math]::Round(($req / [double]$c.Limit) * 6 + 0.05 * (Demo-Int $ctx 0 4), 2)); $minRem = [int]($c.Limit - $req * 4)
                    if ($throttleAt -ge 0 -and $m -ge $throttleAt -and $m -lt $throttleAt + 3) {
                        $thr = Demo-Int $ctx 3 14; $s429 = $thr; $told = [double](Demo-Int $ctx 20 90) * $thr / 4; $wCool = [math]::Min(45.0, $told); $warn = Demo-Int $ctx 4 20; $pct = 1.0; $minRem = 0
                        $scope = Demo-Pick $ctx @('Tenant_Application/ReadWrite ResourceUnitLimitExceeded', 'Tenant_Application/Read ApplicationThrottled', 'Tenant_User/ReadWrite RequestRateLimit')
                        $req += $thr
                    }
                    $dn = Demo-Int $ctx 0 2; $nf = Demo-Int $ctx 0 3; $s5 = if (Demo-Chance $ctx 0.03) { 1 } else { 0 }
                    $ok = [math]::Max(0, $req - $thr - $dn - $nf - $s5)
                    $w = if ($thr -gt 0) { @(30, 20, 18, 14, 9, 5, 3, 1) } else { @(55, 22, 12, 6, 3, 1.2, 0.5, 0.3) }
                    $lat = @(0, 0, 0, 0, 0, 0, 0, 0); $left = $req; $latSum = 0
                    for ($k = 0; $k -lt 8; $k++) { $n = if ($k -eq 7) { $left } else { [int][math]::Round($req * $w[$k] / 100.0) }; $n = [math]::Min($n, $left); $lat[$k] = $n; $left -= $n; $latSum += $n * $edges[$k] }
                    $latMax = if ($lat[7] -gt 0) { Demo-Int $ctx 3300 6000 } elseif ($lat[6] -gt 0) { Demo-Int $ctx 1700 3200 } else { Demo-Int $ctx 400 1500 }
                    # a pass runs far longer than one load: only the minutes a load could have made (three calm ones, or the five around a refusal) are put to its load, the rest belong to the feed alone
                    $mine = if ($loadId -le 0) { $false } elseif ($throttleAt -ge 0) { $m -ge ($throttleAt - 1) -and $m -lt ($throttleAt + 4) } else { $m -lt 3 }
                    $batch.Add([ordered]@{ MinuteUtc = (IsoMin $t); Connector = $c.Name; ApiHost = $c.Host; Feed = $feedName; LoadId = $(if ($mine) { $loadId } else { 0 }); Requests = $req; Ok2xx = $ok; Denied = $dn; NotFound = $nf
                        Status429 = $s429; Status503504 = 0; Other5xx = $s5; OtherStatus = 0; NetErrors = 0; Throttled = $thr; ToldWaitSec = $told; WaitCooldownSec = $wCool; WaitBackoffSec = [double]($s5 * 2)
                        WaitPacingSec = [math]::Round($req * 0.05, 1); BytesIn = $ok * (Demo-Int $ctx 2000 9000); LatencySumMs = $latSum; LatencyMaxMs = $latMax
                        LatB1 = $lat[0]; LatB2 = $lat[1]; LatB3 = $lat[2]; LatB4 = $lat[3]; LatB5 = $lat[4]; LatB6 = $lat[5]; LatB7 = $lat[6]; LatB8 = $lat[7]
                        MaxLimitPct = $pct; MinRemaining = $minRem; RemainingLimit = $c.Limit; Warnings = $warn; ThrottleScope = $scope })
                }
            }
        }
        $rows += Write-MggHttpMinute -Store $s -Rows $batch -NowUtc $now
    }

    # ---------------------------------------------------------------- planted feed problems (only on feeds that exist and have loads)
    $sweeps = @($feeds | Where-Object { $_.Shape -eq 'sweep' -and (Q 'SELECT 1 FROM "Load" WHERE Feed = @f AND Status = ''Complete'' LIMIT 1' @{ f = $_.Name }).Count -gt 0 })
    $pick = { param($pref) $x = @($sweeps | Where-Object { $_.Name -eq $pref }); if ($x.Count) { $x[0] } elseif ($sweeps.Count) { $sweeps[$sweeps.Count - 1] } else { $null } }
    $late = & $pick 'exo-recipient-permissions'      # a feed of the mailboxes pack that licences does not use: the licences demo keeps current mailbox data, so its Certain rows stay
    if ($late) { Ex 'UPDATE "Load" SET StartedUtc = @a, EndedUtc = @b WHERE Feed = @f' @{ a = (Ago (10 * 1440)); b = (Ago (10 * 1440 - 2)); f = $late.Name } }
    $fail = & $pick 'graph-licenses'
    if ($fail -and (-not $late -or $fail.Name -ne $late.Name)) {
        $id = Start-MggLoad -Store $s -Feed $fail.Name -NowUtc $now.AddMinutes(-9)
        Complete-MggLoad -Store $s -LoadId $id -Status Failed -Error 'The connector answered 403: the application lacks the permission this feed needs' -NowUtc $now.AddMinutes(-8); $rows++
    }
    $skip = @($late.Name, $fail.Name)
    $off = @($feeds | Where-Object { $_.Name -in 'graph-places', 'powerbi-workspaces', 'graph-service-messages' -and $_.Name -notin $skip }) | Select-Object -First 1
    if ($off) { Set-MggFeed -Store $s -Name $off.Name -Enabled $false }
    foreach ($v in @($feeds | Where-Object { $_.Shape -eq 'visit' -and (Q 'SELECT COUNT(*) AS n FROM VisitItem WHERE Feed = @f' @{ f = $_.Name })[0].n -ge 12 }) | Select-Object -First 3) {
        $keys = @(Q 'SELECT ItemKey FROM VisitItem WHERE Feed = @f AND Present = 1 AND Status = ''Done'' ORDER BY ItemKey LIMIT 40' @{ f = $v.Name } | ForEach-Object { $_.ItemKey })
        for ($i = 0; $i -lt $keys.Count; $i++) {
            $p = @{ f = $v.Name; k = $keys[$i] }
            $sql = switch ($i % 13) {
                1 { "UPDATE VisitItem SET Status = 'Parked', Attempts = 3, Error = 'gave up after 3 attempts', LastAttemptUtc = '$(Ago 240)', LastSuccessUtc = '$(Ago (30 * 1440))' WHERE Feed = @f AND ItemKey = @k" }
                5 { "UPDATE VisitItem SET Status = 'Parked', Attempts = 3, Error = 'the service answered 503 (service unavailable) on every try', LastAttemptUtc = '$(Ago 240)', LastSuccessUtc = '$(Ago (30 * 1440))' WHERE Feed = @f AND ItemKey = @k" }
                8 { "UPDATE VisitItem SET Status = 'Failed', Attempts = 2, Error = 'refused: the object no longer exists', LastAttemptUtc = '$(Ago 240)', LastSuccessUtc = '$(Ago (30 * 1440))' WHERE Feed = @f AND ItemKey = @k" }
                11 { "UPDATE VisitItem SET LastSuccessUtc = '$(Ago (6 * 1440))', LastAttemptUtc = '$(Ago (6 * 1440))' WHERE Feed = @f AND ItemKey = @k" }
                12 { "UPDATE VisitItem SET Status = 'Queued', Attempts = 0, LastSuccessUtc = NULL WHERE Feed = @f AND ItemKey = @k" }
                default { $null }
            }
            if ($sql) { Ex $sql $p }
        }
    }
    # ---------------------------------------------------------------- loads agree with their calls: the time a load spent in calls and in waits cannot exceed its own duration (one worker; the load record has no worker count).
    # A load that was refused ran longer by what it waited (visibly longer than a calm one); a calm one is only lengthened when its calls would not fit.
    foreach ($l in (Q 'SELECT h.LoadId AS LoadId, l.StartedUtc AS S, l.EndedUtc AS E, SUM(h.LatencySumMs) / 1000.0 AS CallSec, SUM(h.WaitCooldownSec + h.WaitBackoffSec + h.WaitPacingSec) AS WaitSec, SUM(h.ToldWaitSec) AS Told, SUM(h.Throttled) AS Thr FROM HttpMinute AS h INNER JOIN "Load" AS l ON l.LoadId = h.LoadId WHERE h.LoadId > 0 AND l.EndedUtc IS NOT NULL GROUP BY h.LoadId')) {
        $st = [datetime]::Parse([string]$l.S, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
        $en = [datetime]::Parse([string]$l.E, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
        $dur = ($en - $st).TotalSeconds; $need = [math]::Max([double]$l.CallSec, [math]::Max([double]$l.WaitSec, [double]$l.Told))
        $new = if ([long]$l.Thr -gt 0) { $dur + $need + 30 } else { [math]::Max($dur, $need + 5) }
        if ($new -gt $dur) { Ex 'UPDATE "Load" SET EndedUtc = @e WHERE LoadId = @id' @{ e = $st.AddSeconds([math]::Ceiling($new)).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture); id = [long]$l.LoadId } }
    }
    $rows
}

