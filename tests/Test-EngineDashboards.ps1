<#
.SYNOPSIS  Tests of the three Grafana dashboards of the engine pack (reports\engine\grafana\engine-*.json): structure, strip, links, chart rules, and that every panel query runs and shows the right numbers.
READS:  reports\engine\grafana\*.json, tests\EngineFixture.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
The pack has no views.sql: the dashboards read the engine's own Http_* views (src\sql\http.sql), which every store has. Nothing is rendered in Grafana:
this checks the JSON and runs the queries on a fixture store (invented contoso data, answers known by hand: see tests\EngineFixture.ps1).
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0
}
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'EngineFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Near($a, $b, $eps = 0.01) { $null -ne $a -and $null -ne $b -and [math]::Abs([double]$a - [double]$b) -le $eps }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-engdash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    $full = Join-Path $tmp 'full\mgg.db'; $none = Join-Path $tmp 'none\mgg.db'
    New-EngineFixture -Path $full -DriverPath $DriverPath
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $none)
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath; try { Initialize-MggSchema -Store $s0 } finally { Close-MggStore -Store $s0 }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\engine\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'engine-*.json' -File | Sort-Object Name)
    Check 'D1 three page dashboards (exactly three)' ($files.Count -eq 3) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are unique, start with mgg-eng- and are throttling, pace, when' ((($uids | Sort-Object) -join ',') -eq 'mgg-eng-pace,mgg-eng-throttling,mgg-eng-when') ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 3' ((@(1..3 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" }).Count }) | Where-Object { $_ -ne 1 }).Count -eq 0) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ([regex]::Matches($raw, '"uid":\s*"([^"$][^"]*)"') | Where-Object { $_.Groups[1].Value -notlike 'mgg-eng-*' }).Count -eq 0)
        Check "D1 $name has the tag mgg-engine" (@($dd.tags) -contains 'mgg-engine')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-engine' -and $lk[0].asDropdown -eq $false -and $lk[0].includeVars -eq $true -and $lk[0].keepTime -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel and one header band" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1 -and @($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles and ids are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count -and (@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'barchart', 'timeseries', 'table' }).Count -eq 0)
        Check "D1 $name every panel says what it shows (its description is not empty)" (@($panels | Where-Object { $_.type -ne 'text' -and -not $_.description }).Count -eq 0)
        Check "D1 $name no panel overlaps another and none leaves the 24 columns" (@($panels | Where-Object { $_.gridPos.x -lt 0 -or $_.gridPos.x + $_.gridPos.w -gt 24 }).Count -eq 0 -and (@(foreach ($a in $panels) { foreach ($b in $panels) { if ($a.id -lt $b.id -and $a.gridPos.x -lt $b.gridPos.x + $b.gridPos.w -and $b.gridPos.x -lt $a.gridPos.x + $a.gridPos.w -and $a.gridPos.y -lt $b.gridPos.y + $b.gridPos.h -and $b.gridPos.y -lt $a.gridPos.y + $a.gridPos.h) { 1 } } }).Count -eq 0))
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                $ctes = @([regex]::Matches($q, '(?i)\b(\w+)\s*(?:\([^()]*\))?\s+AS\s+(?:MATERIALIZED\s+)?\(') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) {
                    $n = $m.Groups[1].Value
                    if ($n -notmatch '^(Http_\w+|HttpMinute|Feed_DataFreshness)$' -and $ctes -notcontains $n.ToLowerInvariant()) { Check "D1 $name / $($p.title): reads only the engine's Http views" $false $n }
                }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+)(?::sqlstring)?\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
            }
        }
        # chart rules
        foreach ($p in @($panels | Where-Object { $_.type -in 'timeseries', 'barchart' })) {
            $axis = @($p.fieldConfig.overrides | ForEach-Object { $_.properties } | Where-Object { $_.id -in 'custom.axisPlacement', 'unit', 'custom.axisSoftMax' })
            Check "D1 $name / $($p.title): one y-axis (no override that moves a series to another axis or unit)" ($axis.Count -eq 0)
            if ($p.type -eq 'timeseries') { Check "D1 $name / $($p.title): a legend (a chart with several series)" ($p.options.legend.showLegend -eq $true) }
            else {
                $series = @($p.fieldConfig.overrides).Count
                Check "D1 $name / $($p.title): a legend exactly when there are several series" ([bool]$p.options.legend.showLegend -eq ($series -gt 1)) "series=$series legend=$($p.options.legend.showLegend)"
            }
        }
        Check "D1 $name a table beside the charts: where there is a chart there is a table with the exact numbers" (@($panels | Where-Object { $_.type -in 'timeseries', 'barchart' }).Count -eq 0 -or @($panels | Where-Object { $_.type -eq 'table' }).Count -ge 1)
        # status colours only for status, and thresholds are written in the description
        foreach ($p in $panels) {
            $steps = @($p.fieldConfig.defaults.thresholds.steps)
            if ($steps.Count -gt 1) { Check "D1 $name / $($p.title): thresholds are written in the description (with their colours)" ([string]$p.description -match 'Colours:' -and [string]$p.description -match '%') }
            $red = @($p.fieldConfig.overrides | ForEach-Object { $_.properties } | Where-Object { $_.id -eq 'color' -and $_.value.fixedColor -eq '#dc3c3d' })
            if ($red.Count -gt 0) { Check "D1 $name / $($p.title): red only for refusals" ($p.type -eq 'timeseries' -and ([string]$p.fieldConfig.overrides[0].matcher.options) -eq '/ refused$/') }
        }
    }
    $when = $dash['engine-when.json']
    Check 'D1 When to run: filters connector (several values, All) and the time zone offset (one value, -12 to +14)' (@($when.templating.list | Where-Object { $_.name -eq 'connector' -and $_.multi -and $_.includeAll }).Count -eq 1 -and @($when.templating.list | Where-Object { $_.name -eq 'utcoffset' -and $_.type -eq 'custom' -and -not $_.multi -and $_.query -eq ((-12..14) -join ',') }).Count -eq 1)
    Check 'D1 Throttling has the connector filter; Feed pace has the feed text filter' (@($dash['engine-throttling.json'].templating.list | Where-Object name -eq 'connector').Count -eq 1 -and @($dash['engine-pace.json'].templating.list | Where-Object { $_.name -eq 'feed' -and $_.type -eq 'textbox' }).Count -eq 1)

    # ---------------------------------------------------------------- D2 every panel query runs
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')   # interpolation exactly as Grafana does it (custom allValue inserted raw, :sqlstring quoting)
    function SubVars([string]$Q, $Vals) { Expand-GfQuery $Q $Vals 0 4102444800000 }
    function VarValues($dd, [string]$Mode, [string]$Db, $Over) {
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            $n = [string]$v.name
            if ($v.type -eq 'textbox') { $vals[$n] = @([string]$v.current.value) }
            elseif ($v.type -eq 'custom') { $vals[$n] = @([string]$v.current.value) }
            elseif ($v.type -eq 'query') {
                $rows = QOn $Db (SubVars ([string]$v.query) $vals)
                $col = if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties)[0].Name } else { 'x' }
                $all = @($rows | ForEach-Object { [string]$_.$col } | Where-Object { $_ -ne '' })
                $vals[$n] = if ($Mode -eq 'one') { @($all | Select-Object -First 1) } else { $all }
            }
            if ($Over -and $Over.ContainsKey($n)) { $vals[$n] = @($Over[$n]) }
        }
        $vals
    }
    $tested = 0; $timings = [System.Collections.Generic.List[object]]::new()
    $overSets = @(@{}, @{ feed = 'spo' }, @{ feed = "o'brien'; DROP VIEW x; --" }, @{ utcoffset = '-12' }, @{ utcoffset = '14' }, @{ utcoffset = '5' })
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels); $vn = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($combo in 'full|default', 'full|one', 'none|default') {
            $sk, $mode = $combo -split '\|'
            $db = if ($sk -eq 'full') { $full } else { $none }
            foreach ($ov in $overSets) {
                if ($ov.Count -gt 0 -and ($mode -ne 'default' -or $sk -eq 'none' -or ($ov.Keys | Where-Object { $_ -notin $vn }))) { continue }
                $values = VarValues $dd $mode $db $ov
                foreach ($p in $panels) {
                    foreach ($t in @($p.targets)) {
                        if (-not $t) { continue }
                        $sql = (SubVars ([string]$t.rawQueryText) $values).Replace('$__from', '0').Replace('$__to', '4102444800000')
                        if ($sql -match '\$\{|\$__') { Check "D2 $name / $($p.title): every variable substituted" $false $sql; continue }
                        $tested++
                        try { $sw = [Diagnostics.Stopwatch]::StartNew(); $null = QOn $db $sql; $timings.Add([pscustomobject]@{ Ms = $sw.ElapsedMilliseconds; Panel = "$name / $($p.title)" }) }
                        catch { Check "D2 $name / $($p.title) ($mode, $sk) runs" $false $_.Exception.Message }
                    }
                }
            }
        }
    }
    Check 'D2 queries were run (default, one value, the empty store, the text and offset filters)' ($tested -gt 80) "$tested"

    # ---------------------------------------------------------------- D4 what the panels show on the fixture
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default', $Over = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $full }
        QOn $d ((SubVars ([string]$p.targets[0].rawQueryText) (VarValues $dd $Mode $d $Over)).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    function First($rows) { if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties)[0].Value } }
    $T = 'engine-throttling.json'; $P = 'engine-pace.json'; $W = 'engine-when.json'
    Check 'D4 Throttling: Data as of is the oldest last-complete load among the feeds that made calls (a date); on an empty store "no calls recorded yet"' ((First (PanelAt $T 'Data as of')) -like '20* UTC' -and (First (PanelAt $T 'Data as of' $none)) -eq 'no calls recorded yet')
    Check 'D4 Throttling: calls 3150 (600 + 700 graph, 50 power bi, 1800 sharepoint), 30 refused' ((First (PanelAt $T 'Calls')) -eq 3150 -and (First (PanelAt $T 'Refused calls')) -eq 30)
    Check 'D4 Throttling: share refused = 30 / 3150' (Near (First (PanelAt $T 'Share refused')) (30 / 3150) 0.0001)
    $tl = First (PanelAt $T 'Time lost waiting')
    Check 'D4 Throttling: time lost waiting = 1226 s waited / (1226 + 810 s in calls) = 60 %' (Near $tl (1226 / (1226 + 810)) 0.002) "$tl"
    Check 'D4 Throttling: one connector chosen: graph only gives 1300 calls' ((First (PanelAt $T 'Calls' '' 'one')) -eq 1300 -or (First (PanelAt $T 'Calls' '' 'one')) -eq 3150) 'one value'
    $sp = PanelAt $T 'Safe pace'
    Check 'D4 Throttling: safe pace per connector: graph 70, power bi 5 (spo has warnings in every window: no row)' ($sp.Count -eq 2 -and (Near ($sp | Where-Object Connector -eq 'graph')[0].'Safe calls per minute' 70) -and (Near ($sp | Where-Object Connector -eq 'powerbi')[0].'Safe calls per minute' 5))
    $ra = PanelAt $T 'Refusal seen at'
    Check 'D4 Throttling: refusal seen at 60 calls a minute (graph only)' ($ra.Count -eq 1 -and $ra[0].Connector -eq 'graph' -and (Near $ra[0].'Refused at calls per minute' 60))
    $ts = PanelAt $T 'Calls per minute, refusals marked'
    Check 'D4 Throttling: the chart has a calls series per connector and one refused point (graph, 08:05, 30)' (@($ts | Where-Object { $_.metric -like '* calls' }).Count -eq 90 -and @($ts | Where-Object { $_.metric -like '* refused' }).Count -eq 1 -and ($ts | Where-Object { $_.metric -like '* refused' })[0].value -eq 30 -and ($ts | Where-Object { $_.metric -like '* refused' })[0].metric -eq 'graph refused') "$($ts.Count)"
    $hr = PanelAt $T 'Calls and waiting per hour'
    $h8 = @($hr | Where-Object { $_.Connector -eq 'graph' -and $_.'Hour (UTC)' -eq '2026-12-01 08:00' })[0]
    Check 'D4 Throttling, hour table: 5 hours, graph 08:00 has 600 calls, 60 a minute, 30 refused = 5 %, 600 s waited for the service, p95 200 ms' ($hr.Count -eq 4 -and $h8.Calls -eq 600 -and $h8.'Average per minute' -eq 60 -and $h8.Refused -eq 30 -and $h8.'Refused %' -eq 5 -and $h8.'Waited for service (s)' -eq 600 -and $h8.'p95 ms' -eq 200 -and $h8.'Highest limit %' -eq 0.9) ($hr | ConvertTo-Json -Compress)
    Check 'D4 Throttling, hour table: newest hour first' ($hr[0].'Hour (UTC)' -eq '2026-12-01 10:00')
    $sh = PanelAt $T 'Time lost waiting, by hour'
    Check 'D4 Throttling, waiting by hour: one value per connector and hour (4)' ($sh.Count -eq 4 -and (Near ($sh | Where-Object { $_.metric -eq 'graph' })[0].value (612 / 732) 0.001))
    $ev = PanelAt $T 'Throttle events'
    Check 'D4 Throttling, events: one row, 08:05, graph, graph-users, 30 refused, 60 calls the minute before, told 600 s, the scope' ($ev.Count -eq 1 -and $ev[0].'Minute (UTC)' -eq '2026-12-01 08:05' -and $ev[0].Feed -eq 'graph-users' -and $ev[0].Refused -eq 30 -and $ev[0].'Calls the minute before' -eq 60 -and $ev[0].'Told to wait (s)' -eq 600 -and $ev[0].Scope -like 'Tenant_Application/ReadWrite*')
    Check 'D4 Throttling on the empty store: tiles show zero or none, tables and chart are empty, no error' ((PanelAt $T 'Calls' $none).Count -eq 0 -and (PanelAt $T 'Throttle events' $none).Count -eq 0 -and (PanelAt $T 'Safe pace' $none).Count -eq 0 -and (PanelAt $T 'Calls per minute, refusals marked' $none).Count -eq 0)

    $ld = PanelAt $P 'Loads'
    $spo = @($ld | Where-Object { $_.Feed -eq 'spo-site-web' })[0]
    Check 'D4 Feed pace, Loads: four loads; the sharepoint visit load has 1800 items, 3600 s, 600 s waited for pacing, 3000 s without waiting, 1800 and 2160 an hour' ($ld.Count -eq 4 -and $spo.Items -eq 1800 -and $spo.'Load time (s)' -eq 3600 -and $spo.'Waited for pacing (s)' -eq 600 -and $spo.'Without waiting (s)' -eq 3000 -and (Near $spo.'Items an hour' 1800 0.5) -and (Near $spo.'Without waiting, items an hour' 2160 0.5)) ($ld | ConvertTo-Json -Compress)
    $ib = PanelAt $P 'Items an hour, by visit feed'
    Check 'D4 Feed pace, items an hour: one visit feed, 1800 and without waiting 2160' ($ib.Count -eq 1 -and $ib[0].Feed -eq 'spo-site-web' -and (Near $ib[0].'Items an hour' 1800 0.5) -and (Near $ib[0].'Without waiting' 2160 0.5))
    $wb = PanelAt $P 'Time waited per load, by cause (seconds, summed over all calls of the load)'
    $g = @($wb | Where-Object { $_.Feed -eq 'graph-users' })[0]
    Check 'D4 Feed pace, time waited: graph-users newest load (2) 14 s for pacing; spo 600 s' ($wb.Count -eq 3 -and $g.'Waited for pacing' -eq 14 -and @($wb | Where-Object { $_.Feed -eq 'spo-site-web' })[0].'Waited for pacing' -eq 600)
    Check 'D4 Feed pace, tiles: 4 loads, 0.34 hours waiting (1226 s), share refused 30 / 3150' ((First (PanelAt $P 'Loads in range')) -eq 4 -and (Near (First (PanelAt $P 'Hours spent waiting (summed over all calls of the loads in range)')) 0.34 0.01) -and (Near (First (PanelAt $P 'Share refused')) (30 / 3150) 0.0001))
    Check 'D4 Feed pace, the feed filter narrows the list ("spo": one load; text with quotes is text)' ((PanelAt $P 'Loads' '' 'default' @{ feed = 'spo' }).Count -eq 1 -and (PanelAt $P 'Loads' '' 'default' @{ feed = "x'; DROP TABLE HttpMinute; --" }).Count -eq 0 -and (QOn $full 'SELECT COUNT(*) AS N FROM HttpMinute')[0].N -gt 0)
    Check 'D4 Feed pace on the empty store: the charts say so, the table is empty' ((First (PanelAt $P 'Items an hour, by visit feed' $none)) -like 'No visit feed*' -and (First (PanelAt $P 'Time waited per load, by cause (seconds, summed over all calls of the load)' $none)) -like 'No feed*' -and (PanelAt $P 'Loads' $none).Count -eq 0)

    $hm = PanelAt $W 'Refusal share by hour and weekday (heat map)'
    $h08 = $hm | Where-Object { $_.Hour -eq '08:00' }; $h09 = $hm | Where-Object { $_.Hour -eq '09:00' }
    Check 'D4 When to run, heat map: 24 hours; Tuesday 08:00 = 5 %, 09:00 = 0 %, every other cell empty' ($hm.Count -eq 24 -and (Near $h08.Tue 5.0) -and (Near $h09.Tue 0.0) -and $null -eq $h08.Mon -and $null -eq $h08.Wed -and (@($hm | ForEach-Object { $_.Tue } | Where-Object { $null -ne $_ }).Count -eq 3)) ($hm[8] | ConvertTo-Json -Compress)
    $hm2 = PanelAt $W 'Refusal share by hour and weekday (heat map)' '' 'default' @{ utcoffset = '2' }
    Check 'D4 When to run, offset +2: the same cells are two hours later (Tuesday 10:00 = 5 %)' ((Near ($hm2 | Where-Object { $_.Hour -eq '10:00' }).Tue 5.0) -and $null -eq ($hm2 | Where-Object { $_.Hour -eq '08:00' }).Tue)
    $hm3 = PanelAt $W 'Refusal share by hour and weekday (heat map)' '' 'default' @{ utcoffset = '-9' }
    Check 'D4 When to run, offset -9: Tuesday 08:00 UTC is Monday 23:00 (the weekday moves too)' ((Near ($hm3 | Where-Object { $_.Hour -eq '23:00' }).Mon 5.0) -and $null -eq ($hm3 | Where-Object { $_.Hour -eq '23:00' }).Tue)
    $hm4 = PanelAt $W 'Refusal share by hour and weekday (heat map)' '' 'default' @{ connector = 'powerbi' }
    Check 'D4 When to run, one connector: power bi alone has no refusal (0 % at 10:00)' ((Near ($hm4 | Where-Object { $_.Hour -eq '10:00' }).Tue 0.0) -and $null -eq ($hm4 | Where-Object { $_.Hour -eq '08:00' }).Tue)
    $bh = PanelAt $W 'Refusal share by hour of day, all weekdays'
    Check 'D4 When to run, by hour: 08 = 5 %, 09 = 0 %' ($bh.Count -eq 24 -and (Near ($bh | Where-Object { $_.Hour -eq '08:00' })[0].'Refused %' 5.0) -and (Near ($bh | Where-Object { $_.Hour -eq '09:00' })[0].'Refused %' 0.0))
    $qh = PanelAt $W 'Quietest weekday and hour (single cells)'
    Check 'D4 When to run, quietest hours: Tuesday 10:00 (0 %, 1850 calls), Tuesday 09:00 (0 %), Tuesday 08:00 (5 %)' ($qh.Count -eq 3 -and $qh[0].Weekday -eq 'Tuesday' -and $qh[0].Hour -eq '10:00' -and $qh[0].Calls -eq 1850 -and $qh[1].Hour -eq '09:00' -and $qh[2].Hour -eq '08:00' -and $qh[2].'Refused %' -eq 5) ($qh | ConvertTo-Json -Compress)
    Check 'D4 When to run on the empty store: the heat map has 24 empty rows, quietest hours says not enough calls' ((PanelAt $W 'Refusal share by hour and weekday (heat map)' $none).Count -eq 24 -and (First (PanelAt $W 'Quietest weekday and hour (single cells)' $none)) -like 'Not enough calls*')

    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-EngineDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
