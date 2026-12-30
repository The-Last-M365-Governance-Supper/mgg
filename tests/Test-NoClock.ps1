<#
.SYNOPSIS  One "today" (docs\reports.md, "The data date"): no view of a report pack, no dashboard query of a pack and no engine view may use the clock, except the ones on the allow-list below.
           Ages and day counts of a pack count from the pack's data date, or, for use of a service, from the usage report's own refresh date, so that a store read a week after its load says the
           same as on the day of the load. The engine's freshness views keep the clock on purpose (they say that collection stopped); a pack view may not.
           A: a static scan of every reports\*\views.sql, reports\*\grafana\*.json, src\sql\*.sql and notify\views.sql for 'now' and CURRENT_DATE / CURRENT_TIME / CURRENT_TIMESTAMP (comments left out),
              against an allow-list of exact counts; a use that is not on the list fails. No pack is on the list. A second scan with the SQL tokenizer (tools\lib\SignInGuard.ps1) also finds a date
              function called with no argument and unixepoch(), in every view and every dashboard query of every pack.
           B: every pack that has a data date view (<Prefix>_DataDate) reads the same feeds as the engine's own rule (the feeds that write the pack's landing tables, from the collector headers
              and landing-tables.txt), and its date equals Mgg_FindingPackAsOf.DataAsOfUtc on a small synthetic store (two complete loads per feed, a newer failed and a newer partial one that must not count).
           C: negative controls: a planted use of the clock is found, a count above the allow-list fails, a data date view that lacks a feed is found, and a pack with a late feed does not give the date of the freshest.
           D: the tokenizer proved on planted text, and on the identity views of the release line before the change (which counted to now).
           E: the identity, mailboxes and sites packs carry their data date in the settings view (Identity_Setting.DataDate, Mailbox_Setting.DataDate, Site_Setting.DataDate: the day the newest
              complete load of the pack's feeds ended), on a real install, and ages count to it.
READS:  reports\*, src\sql\*, notify\views.sql, collectors\*.ps1 headers, src\lib\*.psm1, tools\lib\SignInGuard.ps1, src\Install-MggReport.ps1 and the pack fixtures (part E), the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\. Invented data (contoso); nothing touches a tenant.
Without the driver parts B, C (data date) and E are skipped with a line, the static parts still run. Exit code = number of failed checks. Plain pwsh, no Pester.#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
$script:pass = 0; $script:fail = 0
. (Join-Path $root 'tools\lib\SignInGuard.ps1')      # the SQL tokenizer: Get-MggViewBodies, Get-MggDashboardQueries, Find-MggClockUses
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

# ---------------------------------------------------------------- A: the scan
# The pattern of a use of the clock: the word 'now' in quotes (date('now'), julianday('now'), strftime(..., 'now'), a CASE that returns 'now') or a CURRENT_ keyword.
$clock = [regex]::new("'now'|\bCURRENT_(DATE|TIME|TIMESTAMP)\b", 'IgnoreCase')
# A line comment of SQL (-- to the end of the line) is left out when the -- is not inside a quoted text. A dashboard file (JSON) has no line comments.
function Get-SqlWithoutComments([string]$Text) {
    $out = [System.Text.StringBuilder]::new()
    foreach ($line in ($Text -split "\r?\n")) {
        $q = 0; $cut = -1
        for ($i = 0; $i -lt $line.Length - 1; $i++) { if ($line[$i] -eq "'") { $q++ } elseif ($line[$i] -eq '-' -and $line[$i + 1] -eq '-' -and ($q % 2) -eq 0) { $cut = $i; break } }
        $null = $out.AppendLine($(if ($cut -ge 0) { $line.Substring(0, $cut) } else { $line }))
    }
    $out.ToString()
}
function Get-ClockUse([string]$Text, [bool]$IsSql) {
    $t = if ($IsSql) { Get-SqlWithoutComments $Text } else { $Text }
    @($clock.Matches($t)).Count
}
# The allow-list: file (relative to the root, forward slashes) -> number of uses allowed, and why.
$allow = [ordered]@{
    'src/sql/schema.sql'                        = @{ N = 3; Why = 'Feed_Freshness: AgeMinutes, IsStale and StaleItems (visit items whose last good read is older than the limit) measure the age of the data against the clock on purpose (the page that says collection stopped); Mgg_PackFreshness, Home_Freshness and Mgg_FindingPackAsOf (staleness) read them' }
    'notify/views.sql'                          = @{ N = 2; Why = 'Notify_AsOf: today only when no feed ever loaded (an empty store); Notify_FindingAge.DaysSinceFirstNotice: the age of a mail that was sent on the wall clock' }
}
function Get-Files {
    $f = [System.Collections.Generic.List[object]]::new()
    foreach ($p in Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory) {
        $v = Join-Path $p.FullName 'views.sql'; if (Test-Path -LiteralPath $v) { $f.Add([pscustomobject]@{ Path = $v; Sql = $true }) }
        foreach ($j in @((Get-MggPackDashboardSet -PackPath $p.FullName).Files)) { $f.Add([pscustomobject]@{ Path = $j.FullName; Sql = $false }) }
    }
    foreach ($s in Get-ChildItem -LiteralPath (Join-Path $root 'src\sql') -Filter *.sql) { $f.Add([pscustomobject]@{ Path = $s.FullName; Sql = $true }) }
    $f.Add([pscustomobject]@{ Path = (Join-Path $root 'notify\views.sql'); Sql = $true })
    $f
}
function Rel([string]$Path) { $Path.Substring($root.Length + 1).Replace('\', '/') }
function Find-Breaks($Files, $Allow) {
    $bad = [System.Collections.Generic.List[string]]::new()
    foreach ($f in $Files) {
        $n = Get-ClockUse ([IO.File]::ReadAllText($f.Path)) $f.Sql
        $r = Rel $f.Path; $ok = if ($Allow.Contains($r)) { [int]$Allow[$r].N } else { 0 }
        if ($n -gt $ok) { $bad.Add("$r uses the clock $n time(s), $ok allowed") }
    }
    , $bad
}
$files = Get-Files
$bad = Find-Breaks $files $allow
Check 'A1 no view, dashboard query or engine view uses the clock beyond the allow-list' ($bad.Count -eq 0) ($bad -join '; ')
$allPacks = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Sort-Object Name | ForEach-Object { $_.Name })
foreach ($pack in $allPacks) {
    $f = $files | Where-Object { (Rel $_.Path) -like "reports/$pack/*" }
    Check "A2 pack $pack (views and dashboards): not one use of the clock, and not on the allow-list" (@($f).Count -gt 0 -and -not @($f | Where-Object { $allow.Contains((Rel $_.Path)) }).Count -and (@($f | Where-Object { (Get-ClockUse ([IO.File]::ReadAllText($_.Path)) $_.Sql) -gt 0 }).Count -eq 0))
}
Check "A3 the scan covers every pack folder ($($allPacks.Count): $($allPacks -join ', '))" ($allPacks.Count -ge 13 -and $allPacks -contains 'copilot' -and $allPacks -contains 'powerbi' -and $allPacks -contains 'rooms')
# the tokenizer's scan: every view and every dashboard query of every pack (it also finds date() with no argument and unixepoch(), which the text pattern above does not)
foreach ($pack in $allPacks) {
    $vf = Join-Path $root "reports\$pack\views.sql"; $tb = [System.Collections.Generic.List[string]]::new(); $nv = 0; $nq = 0
    if ($pack -ne 'engine' -and (Test-Path -LiteralPath $vf)) { foreach ($v in (Get-MggViewBodies ([IO.File]::ReadAllText($vf)))) { $nv++; foreach ($x in (Find-MggClockUses $v.Sql "$pack/$($v.Name)")) { $tb.Add($x) } } }
    foreach ($f in @((Get-MggPackDashboardSet -PackPath (Join-Path $root "reports\$pack")).Files)) {
        $j = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json -Depth 60
        foreach ($q in @(Get-MggDashboardQueries $j)) { $nq++; foreach ($x in (Find-MggClockUses $q $f.Name)) { $tb.Add($x) } }
    }
    Check "A5 pack ${pack}: the tokenizer finds no clock in its $nv views and $nq dashboard queries" ($tb.Count -eq 0 -and ($nv + $nq) -gt 0) ($tb -join ' | ')
}
# the allow-list may not be longer than the truth: an entry with no use left is reported (not a failure: the other branch removes the entry when it converts)
foreach ($k in $allow.Keys) { $p = Join-Path $root $k.Replace('/', '\'); if (Test-Path -LiteralPath $p) { $n = Get-ClockUse ([IO.File]::ReadAllText($p)) ($p -like '*.sql'); if ($n -lt $allow[$k].N) { Write-Host "NOTE  $k has $n use(s) of the clock, the allow-list says $($allow[$k].N): lower the entry" } } else { Check "A4 allow-list entry $k names a file that exists" $false } }

# ---------------------------------------------------------------- C (static): negative controls of the scan
$planted = "CREATE VIEW X AS SELECT CAST(julianday('now') - julianday(Created) AS INTEGER) AS AgeDays FROM T;"
Check 'C1 control: a planted julianday(''now'') is counted' ((Get-ClockUse $planted $true) -eq 1)
Check 'C2 control: date(''NOW'') and CURRENT_DATE are counted' ((Get-ClockUse "SELECT date('NOW'), CURRENT_DATE" $true) -eq 2)
Check 'C3 control: a comment that talks about the clock is not counted, a quoted text with two dashes does not hide a use' ((Get-ClockUse "-- 'now' is not used`nSELECT 1; -- date('now')" $true) -eq 0 -and (Get-ClockUse "SELECT '--', date('now')" $true) -eq 1)
$tmpPlant = Join-Path ([IO.Path]::GetTempPath()) ('mgg-noclock-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmpPlant
try {
    $pf = Join-Path $tmpPlant 'views.sql'; [IO.File]::WriteAllText($pf, $planted)
    $rootSave = $root; $root = $tmpPlant
    $b1 = Find-Breaks @([pscustomobject]@{ Path = $pf; Sql = $true }) @{}
    $b2 = Find-Breaks @([pscustomobject]@{ Path = $pf; Sql = $true }) @{ 'views.sql' = @{ N = 1; Why = 'x' } }
    $b3 = Find-Breaks @([pscustomobject]@{ Path = $pf; Sql = $true }) @{ 'views.sql' = @{ N = 0; Why = 'x' } }
    $root = $rootSave
    Check 'C4 control: a planted use in a file that is not on the list fails' ($b1.Count -eq 1)
    Check 'C5 control: the same use passes when the allow-list names it with its count, and fails when the entry says 0' ($b2.Count -eq 0 -and $b3.Count -eq 1)
}
finally { $root = $rootSave; Remove-Item -LiteralPath $tmpPlant -Recurse -Force -ErrorAction SilentlyContinue }

# ---------------------------------------------------------------- D: the tokenizer
Check "D1 julianday('now'), date('now'), datetime('now') and strftime(..., 'now') are found" ((@(Find-MggClockUses "SELECT julianday('now') - julianday(x), date('now', '-1 day'), datetime('NOW'), strftime('%Y', 'now') FROM t")).Count -eq 1 -and ((Find-MggClockUses "SELECT julianday('now') FROM t") -join '') -match "'now'")
Check 'D1 CURRENT_TIMESTAMP, CURRENT_DATE and a call with no argument are found' ((@(Find-MggClockUses 'SELECT CURRENT_TIMESTAMP, CURRENT_DATE FROM t')).Count -eq 2 -and (@(Find-MggClockUses 'SELECT unixepoch() FROM t')).Count -eq 1 -and (@(Find-MggClockUses 'SELECT date() FROM t')).Count -eq 1)
Check 'D2 a date of the data, a comment and a string that merely says now are not the clock' ((@(Find-MggClockUses "-- date('now') in a comment`nSELECT julianday(DataDate) - julianday(x), 'right now' AS Note, date(DataDate, '-30 days') FROM t")).Count -eq 0)
$old = $(if (Get-Command git -ErrorAction SilentlyContinue) { (git -C $root show 8fde983:reports/identity/views.sql 2>$null) -join "`n" })
if ($old -match 'CREATE VIEW') {
    $n = 0; foreach ($v in (Get-MggViewBodies $old)) { $n += @(Find-MggClockUses $v.Sql $v.Name).Count }
    Check 'D3 NEGATIVE CONTROL: the identity views of the release line before this change (which count to now) are caught' ($n -ge 2) "$n"
} else { Write-Host 'NOTE  D3 skipped: git history of the release line is not available here' }

# ---------------------------------------------------------------- F: the clock behind a view (what a view READS, not only what it says)
# Part A looks at the text of a view. A view that reads an engine view that reads the clock (Feed_Freshness: AgeMinutes, IsStale, StaleItems) is not found by it, and the same store then says
# another thing a day later (Home_Verdict, the pack status views: Fresh and Late). So: the engine views that use the clock, with every engine view that reads them, are listed from src\sql\*.sql;
# no view of a report pack and no dashboard query (the engine pack's pages too, and the Data as of panels: the name is the rule, whatever columns the panel reads) may name one (the engine's own Mgg_FindingPackAsOf, which holds the findings loop when collection stopped, is on that list on purpose, and no pack reads it).
function Get-ClockViewSet([string[]]$SqlTexts) {
    $bodies = [System.Collections.Generic.List[object]]::new()
    foreach ($tx in $SqlTexts) { foreach ($b in (Get-MggViewBodies $tx)) { $bodies.Add($b) } }
    $set = [System.Collections.Generic.HashSet[string]]::new()
    $tok = @{}; foreach ($b in $bodies) { $tok[$b.Name.ToLowerInvariant()] = [regex]::Matches($b.Sql, '[A-Za-z_][A-Za-z0-9_]*') | ForEach-Object { $_.Value.ToLowerInvariant() } }
    foreach ($b in $bodies) { if (@(Find-MggClockUses $b.Sql $b.Name).Count -gt 0) { $null = $set.Add($b.Name.ToLowerInvariant()) } }
    do { $grew = $false
        foreach ($b in $bodies) { $n = $b.Name.ToLowerInvariant(); if ($set.Contains($n)) { continue }; foreach ($t in $tok[$n]) { if ($t -ne $n -and $set.Contains($t)) { $null = $set.Add($n); $grew = $true; break } } }
    } while ($grew)
    , $set
}
$engineSql = @(Get-ChildItem -LiteralPath (Join-Path $root 'src\sql') -Filter schema.sql | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })
$clockViews = Get-ClockViewSet $engineSql
Check "F1 the engine views that use the clock are found ($((@($clockViews) | Sort-Object) -join ', '))" ($clockViews.Contains('feed_freshness') -and $clockViews.Contains('mgg_findingpackasof') -and -not $clockViews.Contains('feed_datafreshness') -and -not $clockViews.Contains('mgg_packfreshness') -and -not $clockViews.Contains('mgg_rulestate'))
function Find-ClockRead([string]$Sql, $ClockViews) {
    $hit = [System.Collections.Generic.List[string]]::new()
    foreach ($t in ([regex]::Matches($Sql, '[A-Za-z_][A-Za-z0-9_]*') | ForEach-Object { $_.Value.ToLowerInvariant() } | Sort-Object -Unique)) { if ($ClockViews.Contains($t)) { $hit.Add($t) } }
    , $hit
}
# allowed on purpose: a view that reads an engine view for columns that do not use the clock. Room_Kept reads State of Mgg_FindingState (the finding's life); its DataIsStale column is the clock's and is not read.
$clockReadOk = @{ 'Room_Kept' = 'mgg_findingstate' }
foreach ($pack in $allPacks) {
    $hits = [System.Collections.Generic.List[string]]::new(); $nv = 0; $nq = 0
    $vf = Join-Path $root "reports\$pack\views.sql"
    if ($pack -ne 'engine' -and (Test-Path -LiteralPath $vf)) { foreach ($v in (Get-MggViewBodies ([IO.File]::ReadAllText($vf)))) { $nv++; foreach ($h in (Find-ClockRead $v.Sql $clockViews)) { if ($clockReadOk[$v.Name] -ne $h) { $hits.Add("$($v.Name) reads $h") } } } }
    foreach ($f in @((Get-MggPackDashboardSet -PackPath (Join-Path $root "reports\$pack")).Files)) {
        $j = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json -Depth 60
        foreach ($q in @(Get-MggDashboardQueries $j)) { $nq++
            foreach ($h in (Find-ClockRead $q $clockViews)) { $hits.Add("$($f.Name) reads $h") }
        }
    }
    Check "F2 pack ${pack}: none of its $nv views and $nq dashboard queries reads a view that uses the clock" ($hits.Count -eq 0 -and ($nv + $nq) -gt 0) ($hits -join ' | ')
}
$homeBefore = $(if (Get-Command git -ErrorAction SilentlyContinue) { (git -C $root show 8baac5f:reports/home/views.sql 2>$null) -join "`n" })
if ($homeBefore -match 'CREATE VIEW') {
    $nh = 0; foreach ($v in (Get-MggViewBodies $homeBefore)) { $nh += @(Find-ClockRead $v.Sql $clockViews).Count }
    Check 'F3 NEGATIVE CONTROL: the home views of the line before this change (Home_Freshness read Feed_Freshness) are found' ($nh -ge 1) "$nh"
} else { Write-Host 'NOTE  F3 skipped: git history of the release line is not available here' }
$oldDash = $(if (Get-Command git -ErrorAction SilentlyContinue) { (git -C $root show 7bf185a:reports/apps/grafana/apps-overview.json 2>$null) -join "`n" })
if ($oldDash -match 'Feed_Freshness') {
    $nd = 0; foreach ($q in @(Get-MggDashboardQueries ($oldDash | ConvertFrom-Json -Depth 60))) { $nd += @(Find-ClockRead $q $clockViews).Count }
    Check 'F5 NEGATIVE CONTROL: a dashboard of the line before this change (its Data as of panel read Feed_Freshness) is found' ($nd -ge 1) "$nd"
} else { Write-Host 'NOTE  F5 skipped: git history of the release line is not available here' }
Check 'F4 control: a planted view that reads Feed_Freshness is found, one that reads Feed_DataFreshness is not' ((Find-ClockRead 'SELECT Feed FROM Feed_Freshness WHERE IsStale = 1' $clockViews).Count -eq 1 -and (Find-ClockRead 'SELECT Feed FROM Feed_DataFreshness WHERE IsStale = 1' $clockViews).Count -eq 0)

# ---------------------------------------------------------------- B: the data date views
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf) -and -not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type])) {
    Write-Host 'SKIPPED: SQLite driver not found (parts B and C of the data date); run tools\Restore-Dependencies.ps1'
    Write-Host "Test-NoClock: $script:pass passed, $script:fail failed"; exit $script:fail
}
foreach ($m in 'Mgg.Store', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-noclock-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$inv = [Globalization.CultureInfo]::InvariantCulture
function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
try {
    # the feeds and their tables, from the collector headers
    $feedTables = @{}
    foreach ($c in Get-ChildItem -LiteralPath (Join-Path $root 'collectors') -Filter *.ps1) {
        $head = ([IO.File]::ReadAllText($c.FullName) -split "#>")[0]
        $name = [regex]::Match($head, '(?m)^name:\s*(\S+)').Groups[1].Value; $tables = [regex]::Match($head, '(?m)^tables:\s*(.+)$').Groups[1].Value
        if ($name) { $feedTables[$name] = @($tables -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ }) }
    }
    $packs = [ordered]@{ apps = 'App'; copilot = 'Copilot'; groups = 'Group'; licences = 'Licence'; retention = 'Retention'; service = 'Svc' }
    $db = Join-Path $tmp 'store.db'; $s = Open-MggStore -Path $db -DriverPath $DriverPath
    foreach ($su in 'Setup_AppSetting', 'Setup_GroupSetting', 'Setup_LicenceSetting', 'Setup_RetentionSetting') { $null = Invoke-MggNonQuery -Store $s -Sql "CREATE TABLE IF NOT EXISTS $su (Setting TEXT, Value TEXT)" }
    $base = [datetime]::UtcNow.AddDays(-3)
    $expectFeeds = @{}; $expectEvid = @{}; $allFeeds = @{}; $viewSql = @{}
    $i = 0
    foreach ($pack in $packs.Keys) {
        $lines = @([IO.File]::ReadAllLines((Join-Path $root "reports\$pack\landing-tables.txt")) | Where-Object { $_ -match '^[A-Za-z0-9_]+:' })
        $land = @($lines | ForEach-Object { ($_ -split ':')[0].Trim().ToLowerInvariant() })
        $evid = @($lines | Where-Object { $_ -match '#\s*evidence-only\b' } | ForEach-Object { ($_ -split ':')[0].Trim().ToLowerInvariant() })
        # a REQUIRED feed writes at least one table of the pack that is not evidence-only (the engine's rule: Mgg_PackFreshness.Evidence)
        $feeds = @($feedTables.Keys | Where-Object { $t = $feedTables[$_]; @($t | Where-Object { $land -contains $_ -and $evid -notcontains $_ }).Count -gt 0 } | Sort-Object)
        $expectFeeds[$pack] = $feeds
        $evidFeeds = @($feedTables.Keys | Where-Object { $t = $feedTables[$_]; @($t | Where-Object { $land -contains $_ }).Count -gt 0 -and @($t | Where-Object { $land -contains $_ -and $evid -notcontains $_ }).Count -eq 0 } | Sort-Object)
        $expectEvid[$pack] = $evidFeeds
        if ($evid.Count) { $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Meta ("Key", "Value") VALUES (@k, @v)' -Parameters @{ k = "EvidenceTables:$pack"; v = ($evid -join ',') } }
        $allFeeds[$pack] = @($feeds) + @($evidFeeds)
        $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO KeptResult (Name, Report, Position, Landing) VALUES (@n, @r, 1, @l)' -Parameters @{ n = "T_$pack"; r = $pack; l = ($land -join ',') }
        $text = [IO.File]::ReadAllText((Join-Path $root "reports\$pack\views.sql"))
        $m = [regex]::Match($text, "(?s)CREATE VIEW $($packs[$pack])_DataDate AS(.*?);\r?\n")
        Check "B1 pack $pack has the view $($packs[$pack])_DataDate" $m.Success
        $viewSql[$pack] = if ($m.Success) { "CREATE VIEW $($packs[$pack])_DataDate AS$($m.Groups[1].Value)" } else { '' }
    }
    foreach ($f in @($allFeeds.Values | ForEach-Object { $_ } | Sort-Object -Unique)) {
        $tabs = ($feedTables[$f] -join ', ')
        $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT OR REPLACE INTO Feed (Name, Shape, Connector, CadenceMinutes, Tables, RegisteredUtc, UpdatedUtc) VALUES (@n, ''sweep'', ''graph'', 1440, @t, @u, @u)' -Parameters @{ n = $f; t = $tabs; u = (Iso $base) }
        $i++
        $t1 = Iso ($base.AddHours(2 * $i)); $t2 = Iso ($base.AddHours(2 * $i + 1)); $t3 = Iso ($base.AddHours(2 * $i + 40))
        foreach ($row in @(@('Complete', $t1), @('Complete', $t2), @('Failed', $t3), @('Partial', $t3))) {
            $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (@f, @st, @a, @a, 5)' -Parameters @{ f = $f; st = $row[0]; a = $row[1] }
        }
    }
    $asof = @{}; foreach ($r in @(Invoke-MggQuery -Store $s -Sql 'SELECT Pack, DataAsOfUtc FROM Mgg_FindingPackAsOf')) { $asof[[string]$r.Pack] = [string]$r.DataAsOfUtc }
    foreach ($pack in $packs.Keys) {
        if (-not $viewSql[$pack]) { continue }
        $null = Invoke-MggNonQuery -Store $s -Sql $viewSql[$pack]
        $v = @(Invoke-MggQuery -Store $s -Sql "SELECT DataDateUtc, DataDate FROM $($packs[$pack])_DataDate")[0]
        Check "B2 pack $pack`: $($packs[$pack])_DataDate equals Mgg_FindingPackAsOf.DataAsOfUtc ($($asof[$pack]))" ($asof[$pack] -and [string]$v.DataDateUtc -eq $asof[$pack] -and [string]$v.DataDate -eq $asof[$pack].Substring(0, 10)) "view says $($v.DataDateUtc)"
        $body = $viewSql[$pack]; $evPart = [regex]::Match($body, '(?s)WITH ev\(Ord, Feed, What\) AS \(VALUES(.*?)\),\s*\r?\n\s+r AS').Groups[1].Value
        $listedEv = @([regex]::Matches($evPart, "'([a-z0-9-]+)'") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $listed = @([regex]::Matches(($body -replace [regex]::Escape($evPart), ''), "'([a-z0-9-]+)'") | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'Complete' -and $_ -ne 'evidenceoldcadences' } | Sort-Object -Unique)
        $want = @($expectFeeds[$pack])
        Check "B3b pack $pack`: the evidence-only feeds named in the view are those the landing file marks ($(@($expectEvid[$pack]).Count))" (($listedEv -join ',') -eq (@($expectEvid[$pack]) -join ',')) "view: $($listedEv -join ',') / landing: $(@($expectEvid[$pack]) -join ',')"
        Check "B3 pack $pack`: the view names exactly the feeds that write the pack's landing tables ($($want.Count))" (($listed -join ',') -eq ($want -join ',')) "view: $($listed -join ',') / tables say: $($want -join ',')"
        # C: control - take one feed out of the view: the feed list no longer matches; and the freshest feed alone gives another date than the engine's (the oldest of the newest)
        $lacking = $viewSql[$pack].Replace("'$($want[0])'", "'no-such-feed'")
        $listed2 = @([regex]::Matches($lacking, "'([a-z0-9-]+)'") | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'Complete' -and $_ -ne 'evidenceoldcadences' } | Sort-Object -Unique)
        Check "C6 control $pack`: a data date view that lacks a feed is found by the comparison of B3" (($listed2 -join ',') -ne ($want -join ','))
    }
    $other = @(Invoke-MggQuery -Store $s -Sql "SELECT MAX(StartedUtc) AS M, MIN(M2) AS N FROM (SELECT MAX(StartedUtc) AS M2 FROM ""Load"" WHERE Status = 'Complete' AND Feed IN ('graph-service-health', 'graph-service-issues', 'graph-service-messages') GROUP BY Feed), ""Load"" WHERE Status = 'Complete' AND Feed IN ('graph-service-health', 'graph-service-issues', 'graph-service-messages')")[0]
    Check 'C7 control: with feeds of different age the data date is the OLDEST of the newest loads, not the newest of all (service)' ([string]$other.N -eq $asof['service'] -and [string]$other.M -ne $asof['service'])
    # a failed or partial newer load does not move the data date
    $worse = @(Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS N FROM ""Load"" WHERE Status IN ('Failed','Partial') AND StartedUtc = (SELECT MAX(StartedUtc) FROM ""Load"")")[0].N
    Check 'C8 control: the newest load of the store is a failed or partial one, and no data date is that late' ([int]$worse -gt 0 -and -not @($packs.Keys | Where-Object { $asof[$_] -and $asof[$_] -ge (@(Invoke-MggQuery -Store $s -Sql 'SELECT MAX(StartedUtc) AS M FROM "Load"')[0].M) }).Count)
    Close-MggStore -Store $s
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
# ---------------------------------------------------------------- G: Home_Freshness and Home_Verdict count from the data's date, and count the feeds a pack declares that never ran
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-noclock-g-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    $s = Open-MggStore -Path (Join-Path $tmp 'g.db') -DriverPath $DriverPath
    $homeSql = [IO.File]::ReadAllText((Join-Path $root 'reports\home\views.sql'))
    foreach ($v in (Get-MggViewBodies $homeSql)) { if ($v.Name -in 'Home_DataDate', 'Home_Freshness', 'Home_Collection', 'Home_Verdict') { $null = Invoke-MggNonQuery -Store $s -Sql ("CREATE VIEW $($v.Name) AS" + $v.Sql.Replace([string][char]1, ';')) } }
    # three feeds loaded 400 days ago (cadence one day), one of them 5 days before the other two: against the clock all are late, against the data's date two are fresh and one is late.
    $t0 = [datetime]::UtcNow.AddDays(-400)
    foreach ($f in 'ga', 'gb', 'gc') { $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, Tables, RegisteredUtc, UpdatedUtc) VALUES (@n, ''sweep'', ''graph'', 1440, @t, @u, @u)' -Parameters @{ n = $f; t = "T_$f"; u = (Iso $t0) } }
    foreach ($row in @(@('ga', 0), @('gb', 0.5), @('gc', -5))) { $a = Iso $t0.AddDays([double]$row[1]); $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (@f, ''Complete'', @a, @a, 5)' -Parameters @{ f = $row[0]; a = $a } }
    # a pack declares two more feeds: one registered with no load, one that nobody registered
    $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, Tables, RegisteredUtc, UpdatedUtc) VALUES (''gd'', ''sweep'', ''graph'', 1440, ''T_gd'', @u, @u)' -Parameters @{ u = (Iso $t0) }
    foreach ($f in 'ga', 'gd', 'ge') { $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO Mgg_PackFeed (Pack, Feed, TableName, Role) VALUES (''p'', @f, @t, ''other'')' -Parameters @{ f = $f; t = "t_$f" } }
    $v = @(Invoke-MggQuery -Store $s -Sql 'SELECT Feeds, Fresh, Late, Never, Verdict FROM Home_Verdict')[0]
    Check 'G1 Home_Verdict counts from the newest load of the store, not the clock: two feeds fresh, one late (all loads are 400 days old)' ([int]$v.Fresh -eq 2 -and [int]$v.Late -eq 1) "$($v | ConvertTo-Json -Compress)"
    Check 'G2 Home_Verdict counts a feed a pack declares that nobody registered as never loaded, with the registered one that has no load (3 + 1 + 1 feeds, 2 never)' ([int]$v.Feeds -eq 5 -and [int]$v.Never -eq 2 -and [string]$v.Verdict -match '2 never loaded') "$($v | ConvertTo-Json -Compress)"
    $fr = @(Invoke-MggQuery -Store $s -Sql "SELECT State, AgeText FROM Home_Freshness WHERE Feed = 'ge'")[0]
    Check 'G3 Home_Freshness has a row for the declared feed that never ran: Never, no age' ($fr.State -eq 'Never' -and $fr.AgeText -eq 'never') "$($fr | ConvertTo-Json -Compress)"
    Close-MggStore -Store $s
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
# ---------------------------------------------------------------- E: the data date of the identity, mailboxes and sites packs, on a real install
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'IdentityFixture.ps1'); . (Join-Path $PSScriptRoot 'MailboxFixture.ps1'); . (Join-Path $PSScriptRoot 'SiteFixture.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-noclock-e-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
try {
    $cases = @(@{ P = 'identity'; Make = { param($db) New-IdentityFixture -Path $db -Loads 2 -DriverPath $DriverPath }; Q = 'SELECT DataDate AS D FROM Identity_Setting'; Age = 'SELECT MAX(AgeDays) AS A FROM Identity_User' },
               @{ P = 'mailboxes'; Make = { param($db) New-MailboxFixture -Path $db -Loads 2 -DriverPath $DriverPath }; Q = 'SELECT DataDate AS D FROM Mailbox_Setting'; Age = 'SELECT MAX(AgeDays) AS A FROM Mailbox_Inventory' },
               @{ P = 'sites'; Make = { param($db) New-SiteFixture -Path $db -Loads 2 -DriverPath $DriverPath }; Q = 'SELECT DataDate AS D FROM Site_Setting'; Age = 'SELECT MAX(AgeDays) AS A FROM Site_Inventory' })
    foreach ($c in $cases) {
        $dir = Join-Path $tmp $c.P; $null = New-Item -ItemType Directory -Force -Path $dir; $db = Join-Path $dir 'mgg.db'
        & $c.Make $db
        $cfg = Join-Path $dir 'mgg.json'
        @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $c.P 2>&1 | Out-String
        Check "E1 $($c.P) installs on its fixture, every view readable" ($LASTEXITCODE -eq 0 -and $o -match 'notReadable=0') $o
        $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
        try {
            $d = [string]@(Invoke-MggQuery -Store $s -Sql $c.Q)[0].D
            $newest = [string]@(Invoke-MggQuery -Store $s -Sql "SELECT substr(MAX(EndedUtc), 1, 10) AS D FROM Load WHERE Status = 'Complete'")[0].D
            Check "E2 $($c.P): DataDate is the day the newest complete load ended ($d)" ($d -match '^\d{4}-\d\d-\d\d$' -and $d -eq $newest) "DataDate $d, newest load $newest"
            $a = @(Invoke-MggQuery -Store $s -Sql $c.Age)[0].A
            Check "E3 $($c.P): ages are numbers counted to it (the oldest account or object is older than 100 days)" ($null -ne $a -and [int]$a -gt 100) "$a"
        } finally { Close-MggStore -Store $s }
    }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "Test-NoClock: $script:pass passed, $script:fail failed"
exit $script:fail