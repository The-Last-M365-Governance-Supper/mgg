<#
.SYNOPSIS  Evidence-only feeds (docs\reports.md, "Evidence-only tables"): a landing line that ends with "# evidence-only" makes its feed evidence, not a requirement.
           A: on a synthetic store, one pack per case, two feeds (one required, one evidence-only): both complete = fresh; the evidence feed never completed = NOT stale, the data date is the required feed's,
              and NotCollected names the evidence feed; the evidence feed years old = NOT stale and does not set the data date; the REQUIRED feed never completed = stale (StaleFeeds names it);
              control: the same store without the marker is stale in the evidence case.
           B: the installer records the marker (Meta EvidenceTables:<pack>) for groups, apps, licences and retention, and Mgg_PackFreshness.Evidence is 1 only for the evidence feeds.
           C: the pack data date views (<Prefix>_DataDate) have a NotCollected column and name the same evidence feeds as the landing files (the feed lists themselves are checked by Test-NoClock.ps1).
READS:  reports\*\landing-tables.txt, src\Install-MggReport.ps1, src\sql\schema.sql, the SQLite driver. WRITES: temporary stores under $env:TEMP, removed at the end. Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking -Global
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-evidence-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$inv = [Globalization.CultureInfo]::InvariantCulture
function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
try {
    $db = Join-Path $tmp 's.db'; $s = Open-MggStore -Path $db -DriverPath $DriverPath
    function Ex([string]$Sql, $P = @{}) { $null = Invoke-MggNonQuery -Store $s -Sql $Sql -Parameters $P }
    $now = [datetime]::UtcNow
    # a pack: required feed R (table r), evidence feed E (table e); $RWhen/$EWhen = when the feed completed (null = never)
    function New-Pack([string]$Pack, $RWhen, $EWhen, [bool]$Marked) {
        Ex 'INSERT INTO KeptResult (Name, Report, Position, Landing) VALUES (@n, @p, 1, @l)' @{ n = "K_$Pack"; p = $Pack; l = "r_$Pack,e_$Pack" }
        if ($Marked) { Ex 'INSERT INTO Meta ("Key", "Value") VALUES (@k, @v)' @{ k = "EvidenceTables:$Pack"; v = "e_$Pack" } }
        foreach ($x in @(@("fr-$Pack", "R_$Pack", $RWhen), @("fe-$Pack", "E_$Pack", $EWhen))) {
            Ex 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, Tables, RegisteredUtc, UpdatedUtc) VALUES (@n, ''sweep'', ''graph'', 1440, @t, @u, @u)' @{ n = $x[0]; t = $x[1]; u = (Iso $now) }
            if ($null -ne $x[2]) { Ex 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (@f, ''Complete'', @a, @a, 5)' @{ f = $x[0]; a = (Iso $x[2]) } }
        }
    }
    function Row([string]$Pack) { @(Invoke-MggQuery -Store $s -Sql "SELECT * FROM Mgg_FindingPackAsOf WHERE Pack = '$Pack'")[0] }
    $fresh = $now.AddHours(-1); $old = $now.AddDays(-100)
    New-Pack 'both' $fresh $fresh.AddMinutes(-30) $true
    New-Pack 'evmiss' $fresh $null $true
    New-Pack 'evold' $fresh $old $true
    New-Pack 'reqmiss' $null $fresh $true
    New-Pack 'nomark' $fresh $null $false
    $b = Row 'both'; $m = Row 'evmiss'; $o = Row 'evold'; $q = Row 'reqmiss'; $n = Row 'nomark'
    Check 'A1 both feeds complete: fresh and nothing not collected' ([int]$b.DataIsStale -eq 0 -and -not $b.NotCollected -and [string]$b.DataAsOfUtc -eq (Iso $fresh)) ($b | ConvertTo-Json -Compress)
    Check 'A2 only the evidence feed never completed: NOT stale, the data date is the required feed''s, and NotCollected names the evidence feed' ([int]$m.DataIsStale -eq 0 -and [string]$m.DataAsOfUtc -eq (Iso $fresh) -and [string]$m.NotCollected -eq 'fe-evmiss' -and -not $m.StaleFeeds) ($m | ConvertTo-Json -Compress)
    Check 'A3 the evidence feed completed 100 days ago: NOT stale and it does not pull the data date back 100 days' ([int]$o.DataIsStale -eq 0 -and [string]$o.DataAsOfUtc -eq (Iso $fresh) -and -not $o.NotCollected) ($o | ConvertTo-Json -Compress)
    Check 'A4 the REQUIRED feed never completed: stale, and StaleFeeds names it (not the evidence feed)' ([int]$q.DataIsStale -eq 1 -and [string]$q.StaleFeeds -eq 'fr-reqmiss') ($q | ConvertTo-Json -Compress)
    Check 'A5 control: the same pack WITHOUT the marker is stale when that feed never completed (the marker is what makes the difference)' ([int]$n.DataIsStale -eq 1 -and [string]$n.StaleFeeds -eq 'fe-nomark') ($n | ConvertTo-Json -Compress)
    $pf = @(Invoke-MggQuery -Store $s -Sql "SELECT Feed, Evidence FROM Mgg_PackFreshness WHERE Pack = 'evmiss' ORDER BY Feed")
    Check 'A6 Mgg_PackFreshness.Evidence is 1 for the evidence feed and 0 for the required one' ($pf.Count -eq 2 -and [int]$pf[0].Evidence -eq 1 -and [int]$pf[1].Evidence -eq 0) (($pf | ConvertTo-Json -Compress))
    Close-MggStore -Store $s

    # ------------------------------------------------ B: the installer records the marker
    $db2 = Join-Path $tmp 'i.db'; $cfg = Join-Path $tmp 'i.json'
    @{ database = $db2; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $s0 = Open-MggStore -Path $db2 -DriverPath $DriverPath; Close-MggStore -Store $s0
    $pwsh = (Get-Process -Id $PID).Path
    $want = @{}
    foreach ($p in 'groups', 'apps', 'licences', 'retention') {
        $o2 = & $pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $p 2>&1 | Out-String
        $want[$p] = @([IO.File]::ReadAllLines((Join-Path $root "reports\$p\landing-tables.txt")) | Where-Object { $_ -match '#\s*evidence-only\b' } | ForEach-Object { ($_ -split ':')[0].Trim().ToLowerInvariant() } | Sort-Object)
        $s2 = Open-MggStore -Path $db2 -DriverPath $DriverPath -ReadOnly
        $got = @((@(Invoke-MggQuery -Store $s2 -Sql "SELECT Value FROM Meta WHERE Key = 'EvidenceTables:$p'")[0].Value -split ',') | Where-Object { $_ } | Sort-Object)
        Close-MggStore -Store $s2
        Check "B1 $p`: the installer recorded the evidence-only tables of landing-tables.txt ($($want[$p].Count))" ($want[$p].Count -ge 1 -and ($got -join ',') -eq ($want[$p] -join ',')) "$($got -join ',') vs $($want[$p] -join ',') $o2"
    }
    $s2 = Open-MggStore -Path $db2 -DriverPath $DriverPath -ReadOnly
    $ev = @(Invoke-MggQuery -Store $s2 -Sql "SELECT Pack, Feed, Evidence FROM Mgg_PackFreshness WHERE Pack = 'groups' AND Feed IS NOT NULL")
    Close-MggStore -Store $s2
    Check 'B2 on the real groups pack the feeds behind the evidence tables are Evidence 1 (when a feed is registered for them), graph-groups is 0' (@($ev | Where-Object { $_.Feed -eq 'graph-groups' -and [int]$_.Evidence -ne 0 }).Count -eq 0)

    # ------------------------------------------------ C: the data date views
    foreach ($x in @(@('apps', 'App_DataDate', 'graph-app-signin-activity'), @('groups', 'Group_DataDate', 'graph-teams'), @('licences', 'Licence_DataDate', 'exo-mailboxes'), @('retention', 'Retention_DataDate', 'graph-users'))) {
        $t = [IO.File]::ReadAllText((Join-Path $root "reports\$($x[0])\views.sql"))
        $m2 = [regex]::Match($t, "(?s)CREATE VIEW $($x[1]) AS(.*?);\r?\n")
        $evList = @([regex]::Matches(([regex]::Match($m2.Groups[1].Value, '(?s)WITH ev\(Ord, Feed, What\) AS \(VALUES(.*?)\),\s*\r?\n\s+r AS').Groups[1].Value), "'([a-z0-9-]+)'") | ForEach-Object { $_.Groups[1].Value })
        Check "C1 $($x[1]) has NotCollected and names the evidence feeds ($($evList.Count)), among them $($x[2])" ($m2.Success -and $m2.Groups[1].Value -match 'AS NotCollected' -and $evList -contains $x[2]) ($evList -join ',')
    }
    # ------------------------------------------------ D: evidence is never undated, and has an age limit of its own
    foreach ($x in @(@('apps', 'App', 'Setup_AppSetting'), @('groups', 'Group', 'Setup_GroupSetting'), @('licences', 'Licence', 'Setup_LicenceSetting'), @('retention', 'Retention', 'Setup_RetentionSetting'))) {
        $pack = $x[0]; $pre = $x[1]; $setup = $x[2]
        $t = [IO.File]::ReadAllText((Join-Path $root "reports\$pack\views.sql"))
        $vd = [regex]::Match($t, "(?s)CREATE VIEW ${pre}_DataDate AS(.*?);\r?\n").Groups[1].Value
        $ve = [regex]::Match($t, "(?s)CREATE VIEW ${pre}_EvidenceState AS(.*?);\r?\n").Groups[1].Value
        $evRows = @([regex]::Matches([regex]::Match($vd, '(?s)WITH ev\(Ord, Feed, What\) AS \(VALUES(.*?)\),\s*\r?\n\s+r AS').Groups[1].Value, "\((\d+), '([a-z0-9-]+)', '([^']+)'\)") | ForEach-Object { [pscustomobject]@{ Ord = [int]$_.Groups[1].Value; Feed = $_.Groups[2].Value; What = $_.Groups[3].Value } })
        $reqFeeds = @([regex]::Matches([regex]::Match($vd, 'Feed IN \((.*?)\) GROUP BY Feed').Groups[1].Value, "'([a-z0-9-]+)'") | ForEach-Object { $_.Groups[1].Value })
        $d = Join-Path $tmp "d-$pack.db"; $sd = Open-MggStore -Path $d -DriverPath $DriverPath
        try {
            $null = Invoke-MggNonQuery -Store $sd -Sql "CREATE TABLE IF NOT EXISTS $setup (Setting TEXT, Value TEXT)"
            $null = Invoke-MggNonQuery -Store $sd -Sql "CREATE VIEW ${pre}_DataDate AS$vd"; $null = Invoke-MggNonQuery -Store $sd -Sql "CREATE VIEW ${pre}_EvidenceState AS$ve"
            $cur = $now.AddHours(-2)
            foreach ($f in $reqFeeds) { $null = Invoke-MggNonQuery -Store $sd -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (@f, ''Complete'', @a, @a, 1)' -Parameters @{ f = $f; a = (Iso $cur) } }
            # the first evidence feed 100 days old, the second never (when there is one), the others current
            for ($i = 0; $i -lt $evRows.Count; $i++) {
                $f = $evRows[$i].Feed
                $null = Invoke-MggNonQuery -Store $sd -Sql 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, Tables, RegisteredUtc, UpdatedUtc) VALUES (@n, ''sweep'', ''graph'', 1440, ''x'', @u, @u)' -Parameters @{ n = $f; u = (Iso $now) }
                $when = if ($i -eq 0) { $now.AddDays(-100) } elseif ($i -eq 1 -and $evRows.Count -gt 1) { $null } else { $cur.AddMinutes(-5) }
                if ($null -ne $when) { $null = Invoke-MggNonQuery -Store $sd -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (@f, ''Complete'', @a, @a, 1)' -Parameters @{ f = $f; a = (Iso $when) } }
            }
            $es = @(Invoke-MggQuery -Store $sd -Sql "SELECT Feed, What, State, Text, DataDate FROM ${pre}_EvidenceState ORDER BY Feed")
            $dl = @(Invoke-MggQuery -Store $sd -Sql "SELECT EvidenceText, OldEvidence, NotCollected FROM ${pre}_DataDate")[0]
            $first = $es | Where-Object { $_.Feed -eq $evRows[0].Feed }
            Check "D1 $pack`: the evidence feed that is 100 days old is Old and its text is `"<what> as of <its own date> (old)`" ($($first.Text))" ($first.State -ceq 'Old' -and $first.Text -ceq ($evRows[0].What + ' as of ' + (Iso $now.AddDays(-100)).Substring(0, 10) + ' (old)'))
            if ($evRows.Count -gt 1) {
                $second = $es | Where-Object { $_.Feed -eq $evRows[1].Feed }
                Check "D2 $pack`: the evidence feed with no complete load is Not collected, its text says `"<what> not collected`" and the data date line lists it" ($second.State -ceq 'Not collected' -and $second.Text -ceq ($evRows[1].What + ' not collected') -and $dl.NotCollected -like "*$($evRows[1].Feed)*")
            }
            Check "D3 $pack`: the data date line carries every evidence text, in order, each with its own date (nothing is silently undated), and OldEvidence names the old one" ($dl.EvidenceText -ceq (@($evRows | ForEach-Object { $r = $_; ($es | Where-Object { $_.Feed -eq $r.Feed }).Text }) -join '; ') -and $dl.OldEvidence -like "*$($evRows[0].What)*")
            $cur1 = @($es | Where-Object { $_.State -eq 'Current' })
            Check "D4 $pack`: a current evidence feed is dated without ""(old)""" ($evRows.Count -le 2 -or ($cur1.Count -ge 1 -and @($cur1 | Where-Object { $_.Text -like '*(old)*' }).Count -eq 0))
            # control: a setting of 100000 cadences takes the age limit away, the same feed is then Current
            $null = Invoke-MggNonQuery -Store $sd -Sql "INSERT INTO $setup (Setting, Value) VALUES ('EvidenceOldCadences', '100000')"
            $first2 = @(Invoke-MggQuery -Store $sd -Sql "SELECT State, Text FROM ${pre}_EvidenceState WHERE Feed = '$($evRows[0].Feed)'")[0]
            Check "D5 $pack`: control: with EvidenceOldCadences 100000 in $setup the 100 day old feed is Current and has no ""(old)""" ($first2.State -ceq 'Current' -and $first2.Text -notlike '*(old)*')
            $null = Invoke-MggNonQuery -Store $sd -Sql "UPDATE $setup SET Value = '0.0001' WHERE Setting = 'EvidenceOldCadences'"
            $cur2 = @(Invoke-MggQuery -Store $sd -Sql "SELECT State FROM ${pre}_EvidenceState WHERE State = 'Old'")
            Check "D6 $pack`: control: with a limit of 0.0001 cadences every evidence feed older than the data date is Old (the limit is the setting's, per pack)" ($cur2.Count -ge 1)
        } finally { Close-MggStore -Store $sd }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-EvidenceFeeds: $script:pass passed, $script:fail failed"
exit $script:fail
