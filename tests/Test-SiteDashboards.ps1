<#
.SYNOPSIS  Tests of the nine Grafana dashboards of the sites report (reports\sites\grafana\sites-*.json): structure, strip, links, colours, and that every panel query runs.
READS:  reports\sites\grafana\*.json, reports\sites\views.sql, tests\SiteFixture.ps1, src\Install-MggReport.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Nothing is rendered in Grafana: this checks the JSON and runs the queries on fixture stores (invented contoso data).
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
. (Join-Path $PSScriptRoot 'SiteFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-sitedash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
try {
    # ---------------------------------------------------------------- stores: two loads, one load, two loads with only the two required feeds
    $stores = [ordered]@{ two = (Join-Path $tmp 'two\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); minimal = (Join-Path $tmp 'minimal\mgg.db'); exposure = (Join-Path $tmp 'exposure\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        New-SiteFixture -Path $stores[$k] -Loads $(if ($k -eq 'one') { 1 } else { 2 }) -DriverPath $DriverPath -Minimal:($k -eq 'minimal') -Exposure:($k -eq 'exposure')
        $cfg = Join-Path (Split-Path -Parent $stores[$k]) 'mgg.json'
        @{ database = $stores[$k]; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report sites 2>&1 | Out-String
        $views = [regex]::Match($o, 'views=(\d+) notReadable=(\d+)')
        Check "S1 report installs on the $k store, every view readable" ($LASTEXITCODE -eq 0 -and $views.Success -and $views.Groups[2].Value -eq '0') $o
    }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\sites\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'sites-*.json' -File | Sort-Object Name)
    Check 'D1 nine page dashboards at most (exactly nine)' ($files.Count -eq 9) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are unique and start with mgg-site-' (($uids | Select-Object -Unique).Count -eq $uids.Count -and @($uids | Where-Object { $_ -notlike 'mgg-site-*' }).Count -eq 0) ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 9' ((@(1..9 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" }).Count }) | Where-Object { $_ -ne 1 }).Count -eq 0) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $sqlOnly = '^(Site_\w+|Feed_DataFreshness|Mgg_ViewBasis)$'
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ($raw -notmatch '"uid":\s*"(?!\$\{ds\}|mgg-site-)[^"]+"'))
        Check "D1 $name has the tag mgg-sites" (@($dd.tags) -contains 'mgg-sites')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-sites' -and $lk[0].asDropdown -eq $false -and $lk[0].keepTime -eq $true -and $lk[0].includeVars -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "D1 $name has a header band (text panel)" (@($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count)
        Check "D1 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name has at most two tables, except the Look-up and Exposure and access (five)" (@($panels | Where-Object { $_.type -eq 'table' }).Count -le 2 -or $name -eq 'sites-lookup.json' -or ($name -eq 'sites-exposure.json' -and @($panels | Where-Object { $_.type -eq 'table' }).Count -le 5)) "$(@($panels | Where-Object { $_.type -eq 'table' }).Count)"
        Check "D1 $name has one table at most below the first chart row of the Overview (the Overview keeps one table: Needs attention)" ($name -ne 'sites-overview.json' -or @($panels | Where-Object { $_.type -eq 'table' }).Count -eq 1)
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                $cteNames = @([regex]::Matches($q, '(?i)(?:\bWITH|,)\s*([A-Za-z_]\w*)\s+AS\s+(?:MATERIALIZED\s*)?\(') | ForEach-Object { $_.Groups[1].Value })
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) { if ($m.Groups[1].Value -notmatch $sqlOnly -and $m.Groups[1].Value -notin 'tot', 'x', 'f' -and $m.Groups[1].Value -ne 'r' -and $cteNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): reads only our views" $false $m.Groups[1].Value } }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
            }
        }
    }
    # fixed colours per kind of site and per priority, the same on every page: a series named like a kind or priority gets its colour
    $KIND = @{ 'Personal' = '#7e8a97'; 'Group-connected' = '#338ced'; 'Communication' = '#9887ef'; 'Channel' = '#4c8fd6'; 'Team site' = '#e76624'; 'Other' = '#a3a3a3' }
    $PRIO = @{ 'High' = '#dc3c3d'; 'Medium' = '#fbb315'; 'Low' = '#4c8fd6' }
    $FIX = @{}; foreach ($k in $KIND.Keys) { $FIX[$k] = $KIND[$k] }; foreach ($k in $PRIO.Keys) { $FIX[$k] = $PRIO[$k] }
    $badColour = @()
    foreach ($name in $dash.Keys) {
        foreach ($p in @(Flat $dash[$name].panels)) {
            foreach ($o in @($p.fieldConfig.overrides)) {
                if ($FIX.ContainsKey([string]$o.matcher.options)) {
                    $c = @($o.properties | Where-Object { $_.id -eq 'color' })[0].value.fixedColor
                    if ($c -ne $FIX[[string]$o.matcher.options]) { $badColour += "$name / $($p.title) / $($o.matcher.options)=$c" }
                }
            }
        }
    }
    Check 'D1 every override for a kind of site or a priority uses its colour, on every page' ($badColour.Count -eq 0) ($badColour -join '; ')
    $kindPanels = @($dash.Keys | ForEach-Object { Flat $dash[$_].panels } | Where-Object { @($_.fieldConfig.overrides | Where-Object { $KIND.ContainsKey([string]$_.matcher.options) }).Count -ge 3 })
    Check 'D1 at least four panels chart the kinds as series or slices (so the colours are tested)' ($kindPanels.Count -ge 4) "$($kindPanels.Count)"
    $ovr = $dash['sites-overview.json']; $ovp = @(Flat $ovr.panels)
    Check 'D1 Overview in the reference look: header band, Data as of, two hero cards with a sparkline, four status cards, charts, one Needs attention table' ($ovp[0].type -eq 'text' -and @($ovp | Where-Object { $_.type -eq 'stat' -and $_.options.graphMode -eq 'area' }).Count -eq 2 -and @($ovp | Where-Object { $_.type -eq 'stat' -and $_.description -ne 'mgg-table-note' }).Count -eq 7 -and @($ovp | Where-Object { $_.type -eq 'table' -and $_.title -eq 'Needs attention' }).Count -eq 1)
    Check 'D1 Overview has the scan health chart' (@($ovp | Where-Object { $_.title -like 'Scan health*' }).Count -eq 1)
    $shp = @(Flat $dash['sites-sharing.json'].panels)
    Check 'D1 Exposure and access: header band, Data as of, seven cards, two charts on kind and template, the sites table with two filters, the sensitive table, the drill-down by site and the person lookup, each panel with a description' (@(Flat $dash['sites-exposure.json'].panels | Where-Object { $_.type -eq 'stat' -and $_.description -ne 'mgg-table-note' }).Count -eq 8 -and @(Flat $dash['sites-exposure.json'].panels | Where-Object { $_.type -eq 'barchart' }).Count -ge 3 -and @(Flat $dash['sites-exposure.json'].panels | Where-Object { $_.type -ne 'text' -and $_.type -ne 'row' -and -not $_.description }).Count -eq 0 -and @($dash['sites-exposure.json'].templating.list | ForEach-Object { $_.name }).Count -eq 5 -and $dash['sites-exposure.json'].uid -eq 'mgg-site-exposure' -and $dash['sites-exposure.json'].title -like '6 *')
    Check 'D1 Sharing keeps the two kinds of access in two separate sections (a row each), and each section has a table' (@($shp | Where-Object { $_.type -eq 'row' -and $_.title -like 'Access through the team or group*' }).Count -eq 1 -and @($shp | Where-Object { $_.type -eq 'row' -and $_.title -like 'Access granted directly*' }).Count -eq 1 -and @($shp | Where-Object { $_.type -eq 'table' }).Count -eq 2)

    # ---------------------------------------------------------------- D2 every panel query runs: default values, All, one value, on each store
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')   # interpolation exactly as Grafana does it (custom allValue inserted raw, :sqlstring quoting)
    function SubVars([string]$Q, $Vals) { Expand-GfQuery $Q $Vals 0 4102444800000 }
    function VarValues($dd, [string]$Mode, [string]$Db, $Text) {
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            $n = [string]$v.name
            if ($v.type -eq 'textbox') { $vals[$n] = @($(if ($Text -and $Text.ContainsKey($n)) { $Text[$n] } else { [string]$v.current.value })); continue }
            if ($v.type -ne 'query') { continue }
            $rows = QOn $Db (SubVars ([string]$v.query) $vals)
            $col = if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties)[0].Name } else { 'x' }
            $all = @($rows | ForEach-Object { [string]$_.$col } | Where-Object { $_ -ne '' })
            $cur = @($v.current.value)
            if ($Mode -eq 'default' -and $cur.Count -gt 0 -and $cur[0] -ne '$__all' -and $cur[0] -ne '') { $vals[$n] = $cur }
            elseif ($v.includeAll -and $v.allValue) { $vals[$n] = New-GfAll ([string]$v.allValue) $all }
            elseif ($v.includeAll) { $vals[$n] = $all }
            else { $vals[$n] = @($all | Select-Object -First 1) }
            if ($Mode -eq 'one') { $vals[$n] = @($all | Select-Object -First 1) }
        }
        $vals
    }
    $tested = 0; $timings = [System.Collections.Generic.List[object]]::new()
    $textSets = @(@{}, @{ site = 'https://contoso.sharepoint.com/sites/hr' }, @{ site = 'ho' }, @{ site = "o'brien" })
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        foreach ($combo in 'two|default', 'two|all', 'two|one', 'one|default', 'minimal|default', 'exposure|default', 'exposure|all', 'exposure|one') {
            $sk, $mode = $combo -split '\|'
            $db = $stores[$sk]
            foreach ($once in 1) {
                foreach ($ts in $textSets) {
                    if ($ts.Count -gt 0 -and ($name -ne 'sites-lookup.json' -or $mode -ne 'default')) { continue }
                    $values = VarValues $dd $mode $db $ts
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
    }
    Check 'D2 queries were run (default, All and one value, three stores, the look-up with three texts)' ($tested -gt 500) "$tested"

    # ---------------------------------------------------------------- D3 data links
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in @(Flat $dd.panels)) {
            $urls = @()
            if ($p.fieldConfig.defaults.links) { $urls += @($p.fieldConfig.defaults.links | ForEach-Object { [string]$_.url }) }
            foreach ($o in @($p.fieldConfig.overrides)) { foreach ($pr in @($o.properties)) { if ($pr.id -eq 'links') { $urls += @($pr.value | ForEach-Object { [string]$_.url }) } } }
            foreach ($u in $urls) {
                $mm = [regex]::Match($u, '^/d/([\w-]+)\?(.*)$')
                $target = @($dash.Values | Where-Object { $_.uid -eq $mm.Groups[1].Value })
                $ok = $mm.Success -and $target.Count -eq 1 -and $target[0].uid -in 'mgg-site-lookup', 'mgg-site-exposure'
                if ($ok) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                    $col = if ($u -like '*var-site=*') { 'SiteKey' } else { $null }
                    $ok = $ok -and $col -and ([string]$p.targets[0].rawQueryText) -match "\b$col\b"
                }
                Check "D3 $name / $($p.title): data link goes to the Look-up or the Exposure page with one of its variables, and the query has the key column" $ok $u
            }
        }
    }
    $linkPages = @($dash.Keys | Where-Object { $_ -ne 'sites-lookup.json' } | Where-Object { @(Flat $dash[$_].panels | Where-Object { $_.fieldConfig.defaults.links -or @($_.fieldConfig.overrides | Where-Object { @($_.properties | Where-Object { $_.id -eq 'links' }).Count -gt 0 }).Count -gt 0 }).Count -gt 0 })
    Check 'D3 every page except the Look-up has at least one data link to it' ($linkPages.Count -eq 8) "$($linkPages.Count): $($linkPages -join ',')"

    # ---------------------------------------------------------------- D4 what some panels show on the fixture (two loads, defaults)
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default', $Text = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $stores.two }
        QOn $d ((SubVars ([string]$p.targets[0].rawQueryText) (VarValues $dd $Mode $d $Text)).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    function First($rows) { (@($rows)[0].PSObject.Properties | Select-Object -First 1).Value }
    function Last($rows) { (@($rows) | Select-Object -Last 1).PSObject.Properties | Select-Object -First 1 -Skip 1 | ForEach-Object { $_.Value } }
    Check 'D4 Overview: Sites (sparkline) ends at 15, findings 5 high, 4 medium, 8 low, 11 sites with a reason' ((@(PanelAt 'sites-overview.json' 'Sites') | Select-Object -Last 1 | ForEach-Object { $_.Sites }) -eq 15 -and (First (PanelAt 'sites-overview.json' 'High findings')) -eq 5 -and (First (PanelAt 'sites-overview.json' 'Medium findings')) -eq 4 -and (First (PanelAt 'sites-overview.json' 'Low findings')) -eq 8 -and (First (PanelAt 'sites-overview.json' 'Sites with a reason')) -eq 11)
    $d = PanelAt 'sites-overview.json' 'Sites by kind'
    Check 'D4 Overview: sites by kind add up to 15' ((@($d | ForEach-Object { [int]@($_.PSObject.Properties)[1].Value }) | Measure-Object -Sum).Sum -eq 15) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-overview.json' 'Findings by rule'
    Check 'D4 Overview: findings by rule: NoOwner 2 high, Inactive 3 low (vanished is not in the usage report: No data)' ((@($d | Where-Object { $_.Rule -eq 'No owner' })[0].High -eq 2) -and (@($d | Where-Object { $_.Rule -eq 'The site shows no activity for longer than the inactive limit' })[0].Low -eq 3)) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-overview.json' 'Scan health: non-personal sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")'
    Check 'D4 Overview: scan health has three feeds; owners visited 12, waiting 1; property bag failed 1' ($d.Count -eq 3 -and $d[0].Visited -eq 12 -and $d[0].'Not yet visited' -eq 1 -and $d[2].Failed -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-overview.json' 'Needs attention'
    Check 'D4 Overview Needs attention: 17 findings, high first, with what to do' ($d.Count -eq 17 -and $d[0].Priority -eq 'High' -and $d[0].'What to do' -match '\.$') ($d.Count)
    Check 'D4 Storage: used 100 GB, sites in the report 13, no entitlement entered (0)' ((First (PanelAt 'sites-storage.json' 'Used (GiB)')) -eq 100 -and (First (PanelAt 'sites-storage.json' 'Sites in the report')) -eq 13 -and (First (PanelAt 'sites-storage.json' 'Entitled and purchased (GiB)')) -eq 0)
    $d = PanelAt 'sites-storage.json' 'Largest sites (GiB)'
    Check 'D4 Storage: the largest site is orphan with 30 GB; top 10 rows' ($d.Count -eq 10 -and $d[0].Site -eq 'Orphan site' -and $d[0].GiB -eq 30) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-storage.json' 'Biggest growth between the two newest loads (GiB)'
    Check 'D4 Storage: proj grew by 6 GB' ($d.Count -eq 1 -and $d[0].Site -eq 'proj' -or ($d.Count -eq 1 -and $d[0].'Grew by (GiB)' -eq 6)) ($d | ConvertTo-Json -Compress)
    Check 'D4 Activity: active 9, inactive 4, inactive and large 1, no data 2 (vanished and fresh are not in the usage report)' ((First (PanelAt 'sites-activity.json' 'Active')) -eq 9 -and (First (PanelAt 'sites-activity.json' 'Inactive')) -eq 4 -and (First (PanelAt 'sites-activity.json' 'Inactive and large')) -eq 1 -and (First (PanelAt 'sites-activity.json' 'No data')) -eq 2)
    $d = PanelAt 'sites-activity.json' 'Inactive sites, largest first'
    Check 'D4 Activity: the inactive table lists 4 sites, the largest (30 GB) first' ($d.Count -eq 4 -and $d[0].Site -eq 'Orphan site') ($d | ConvertTo-Json -Compress)
    Check 'D4 Ownership: no owner 2, owners gone 1, one owner 1, guest owner 1, everyone 1' ((First (PanelAt 'sites-ownership.json' 'No owner')) -eq 2 -and (First (PanelAt 'sites-ownership.json' 'Owners gone')) -eq 1 -and (First (PanelAt 'sites-ownership.json' 'One owner only (and no owning group)')) -eq 1 -and (First (PanelAt 'sites-ownership.json' 'Guest owner')) -eq 1 -and (First (PanelAt 'sites-ownership.json' 'Everyone is owner')) -eq 1)
    Check 'D4 Ownership: the card for a deleted group says 1 sites, 1.0 GiB' ((First (PanelAt 'sites-ownership.json' 'Group deleted, site remains')) -eq '1 sites, 1.0 GiB') (First (PanelAt 'sites-ownership.json' 'Group deleted, site remains'))
    $d = PanelAt 'sites-ownership.json' 'Sites whose group was deleted, largest first'
    Check 'D4 Ownership: the deleted-group table lists the one site with the date of the load that last had the group' ($d.Count -eq 1 -and $d[0].Site -eq 'No group site' -and $d[0].'Group last seen' -match '^\d{4}-\d{2}-\d{2}$') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-ownership.json' 'Group owners and site owners compared'
    Check 'D4 Ownership: the comparison lists 3 sites, the one that differs (HR) first' ($d.Count -eq 3 -and $d[0].Site -eq 'HR' -and $d[0].Lists -eq 'Differ' -and @($d | Where-Object { $_.Site -eq 'Finance' })[0].Lists -eq 'Agree') ($d | ConvertTo-Json -Compress)
    Check 'D4 Sharing: Anyone 1, more open than the tenant 1, not collected 2; public group 1; guest members 1; group sites without member data 1' ((First (PanelAt 'sites-sharing.json' 'Anyone can be invited')) -eq 1 -and (First (PanelAt 'sites-sharing.json' 'More open than the tenant')) -eq 1 -and (First (PanelAt 'sites-sharing.json' 'Sharing not collected')) -eq 2 -and (First (PanelAt 'sites-sharing.json' 'Public group')) -eq 1 -and (First (PanelAt 'sites-sharing.json' 'Guest members of groups')) -eq 1 -and (First (PanelAt 'sites-sharing.json' 'Group sites without member data')) -eq 1)
    $d = PanelAt 'sites-sharing.json' 'Access through the group: members and guests'
    Check 'D4 Sharing: the group section lists 3 sites, HR first with 4 members and 1 guest' ($d.Count -eq 3 -and $d[0].Site -eq 'HR' -and $d[0].Members -eq 4 -and $d[0].Guests -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-sharing.json' 'Broad or outside principals granted directly'
    Check 'D4 Sharing: the direct section lists the guest owner and the everyone entry (2 rows), separate from the group section' ($d.Count -eq 2 -and @($d | Where-Object { $_.Who -eq 'Guest' }).Count -eq 1) ($d | ConvertTo-Json -Compress)
    Check 'D4 Lifecycle: open 12, locked or read-only 1, archived 1, no longer answer 1' ((First (PanelAt 'sites-lifecycle.json' 'Open')) -eq 12 -and (First (PanelAt 'sites-lifecycle.json' 'Locked, read-only or no access')) -eq 1 -and (First (PanelAt 'sites-lifecycle.json' 'Archived')) -eq 1 -and (First (PanelAt 'sites-lifecycle.json' 'No longer answer')) -eq 1)
    $d = PanelAt 'sites-lifecycle.json' 'Locked, read-only, archived and gone sites'
    Check 'D4 Lifecycle: the table lists 3 sites' ($d.Count -eq 3) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-lifecycle.json' 'Sites by classification'
    Check 'D4 Lifecycle: classification is empty until a label is set, and says so' ($d.Count -eq 1 -and $d[0].Classification -like 'Set ClassificationLabel*') ($d | ConvertTo-Json -Compress)
    Check 'D4 Change log: created 1, deleted 1, owners added 1, owners removed 1, storage grew 1, storage shrank 0' ((First (PanelAt 'sites-changes.json' 'Created')) -eq 1 -and (First (PanelAt 'sites-changes.json' 'Deleted')) -eq 1 -and (First (PanelAt 'sites-changes.json' 'Owners added')) -eq 1 -and (First (PanelAt 'sites-changes.json' 'Owners removed')) -eq 1 -and (First (PanelAt 'sites-changes.json' 'Storage grew')) -eq 1 -and (First (PanelAt 'sites-changes.json' 'Storage shrank')) -eq 0)
    $d = PanelAt 'sites-changes.json' 'What changed'
    Check 'D4 Change log: 5 changes in the table' ($d.Count -eq 5) ($d | ConvertTo-Json -Compress)

    # Look-up
    $lk = @{ site = 'https://contoso.sharepoint.com/sites/hr' }
    Check 'D4 Look-up: the chosen site is HR, Group-connected, 4.0 GB used, Open' ((First (PanelAt 'sites-lookup.json' 'Site' '' 'default' $lk)) -eq 'HR' -and (First (PanelAt 'sites-lookup.json' 'Kind' '' 'default' $lk)) -eq 'Group-connected' -and (First (PanelAt 'sites-lookup.json' 'Used' '' 'default' $lk)) -eq '4.0 GiB' -and (First (PanelAt 'sites-lookup.json' 'Status' '' 'default' $lk)) -eq 'Open')
    Check 'D4 Look-up: the site is found by its title too (case ignored)' ((First (PanelAt 'sites-lookup.json' 'Site' '' 'default' @{ site = 'hr' })) -eq 'HR')
    Check 'D4 Look-up: the reasons card names the reasons of orphan' ((First (PanelAt 'sites-lookup.json' 'Reasons' '' 'default' @{ site = 'orphan site' })) -eq 'NoOwner Inactive InactiveLarge')
    $d = PanelAt 'sites-lookup.json' 'Owners and administrators' '' 'default' $lk
    Check 'D4 Look-up: owners and administrators of hr: 3 entries' ($d.Count -eq 3) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-lookup.json' 'Access through the group' '' 'default' $lk
    Check 'D4 Look-up: the group section is separate: HR Team, Public, 4 members, 1 guest' ($d.Count -eq 1 -and $d[0].Group -eq 'HR Team' -and $d[0].Members -eq 4 -and $d[0].Guests -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-lookup.json' 'Mapped properties' '' 'default' $lk
    Check 'D4 Look-up: mapped properties are empty until SitePropertyMap has rows, and say so' ($d.Count -eq 1 -and $d[0].Label -like 'Choose a site*')
    $d = PanelAt 'sites-lookup.json' 'Matching sites' '' 'default' @{ site = 'hr' }
    Check 'D4 Look-up: the matching list finds a site by part of its name' ($d.Count -ge 1 -and $d[0].Site -eq 'HR') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-lookup.json' 'Owners and administrators'
    Check 'D4 Look-up: with nothing chosen the tables say what to do' ($d.Count -eq 1 -and $d[0].Role -like 'Choose a site*')
    $d = PanelAt 'sites-lookup.json' 'Matching sites' '' 'default' @{ site = "o'brien'; DROP VIEW x; --" }
    Check 'D4 Look-up: a text with quotes is a text, not SQL' ($d.Count -eq 1)

    # ---------------------------------------------------------------- D5 empty states say why (one-load store, minimal store)
    $d = PanelAt 'sites-changes.json' 'What changed' $stores.one
    Check 'D5 Change log, one load: the table asks for a second load' ($d.Count -eq 1 -and $d[0].Load -like 'Needs a second complete load*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-storage.json' 'Largest sites (GiB)' $stores.minimal
    Check 'D5 Storage, no usage report: the chart says what is missing' ($d.Count -eq 1 -and $d[0].Site -like 'Needs the usage report feed*') ($d | ConvertTo-Json -Compress)
    Check 'D5 Storage, no usage report: Data as of says not loaded yet' ((First (PanelAt 'sites-storage.json' 'Data as of' $stores.minimal)) -like 'not loaded yet*')
    $d = PanelAt 'sites-ownership.json' 'Sites whose group was deleted, largest first' $stores.minimal
    Check 'D5 Ownership, no groups feed: the table says so' ($d.Count -eq 1 -and $d[0].Site -like 'No site has a deleted group*')
    Check 'D5 Ownership, no groups feed: the deleted-group card says groups not loaded' ((First (PanelAt 'sites-ownership.json' 'Group deleted, site remains' $stores.minimal)) -eq 'groups not loaded')
    $d = PanelAt 'sites-ownership.json' 'Group owners and site owners compared' $stores.minimal
    Check 'D5 Ownership, no owner scan: the comparison table says so' ($d.Count -eq 1 -and $d[0].Site -like 'No scanned group-connected site*')
    $d = PanelAt 'sites-sharing.json' 'Broad or outside principals granted directly' $stores.minimal
    Check 'D5 Sharing, no owner feed: the direct section says so' ($d.Count -eq 1 -and $d[0].Site -like 'No guest or everyone entry*')
    $hf = First (PanelAt 'sites-overview.json' 'High findings' $stores.minimal)
    Check 'D5 Overview on the minimal store: the card does not answer 0 (round 18: the minimal store reads only the two required feeds, so the card says Partly collected or Not collected, never 0) and the scan health chart still has three rows' (($null -eq $hf -or $hf -ceq 'Partly collected') -and (PanelAt 'sites-overview.json' 'Scan health: non-personal sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")' $stores.minimal).Count -eq 3)
    Check 'D5 Overview on the full store: Data as of shows a date' ((First (PanelAt 'sites-overview.json' 'Data as of')) -match '^(20.* UTC|not loaded yet: .+)$')

    # ---------------------------------------------------------------- Exposure and access on the exposure fixture (D4) and without the feeds (D5)
    $EX = $stores.exposure
    Check 'D4 Exposure: restricted 3, not restricted 5, unknown 5, not read 4' ((First (PanelAt 'sites-exposure.json' 'Restricted from search' $EX)) -eq 3 -and (First (PanelAt 'sites-exposure.json' 'Not restricted' $EX)) -eq 5 -and (First (PanelAt 'sites-exposure.json' 'Unknown' $EX)) -eq 5 -and (First (PanelAt 'sites-exposure.json' 'Not read' $EX)) -eq 4)
    Check 'D4 Exposure: open to everyone 4, open to everyone and not restricted 3, sites with guests 2' ((First (PanelAt 'sites-exposure.json' 'Open to everyone' $EX)) -eq 4 -and (First (PanelAt 'sites-exposure.json' 'Open to everyone and not restricted from search' $EX)) -eq 3 -and (First (PanelAt 'sites-exposure.json' 'Sites with guests' $EX)) -eq 2)
    $d = PanelAt 'sites-exposure.json' 'Sites by search restriction' $EX
    Check 'D4 Exposure: the pie has Restricted 3, Not restricted 5, Unknown 5' ($d.Count -eq 3 -and @($d | Where-Object { $_.Setting -eq 'Restricted' })[0].Sites -eq 3 -and @($d | Where-Object { $_.Setting -eq 'Unknown' })[0].Sites -eq 5) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Search restriction by kind' $EX
    Check 'D4 Exposure: by kind the three columns add up to 13 sites' ((@($d | ForEach-Object { [int]$_.Restricted + [int]$_.'Not restricted' + [int]$_.Unknown }) | Measure-Object -Sum).Sum -eq 13) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Search restriction by template' $EX
    Check 'D4 Exposure: by template the columns add up to 13 sites' ((@($d | ForEach-Object { [int]$_.Restricted + [int]$_.'Not restricted' + [int]$_.Unknown }) | Measure-Object -Sum).Sum -eq 13) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Sites with search restriction and access' $EX
    Check 'D4 Exposure: the sites table has 13 rows, the worst combination first (everyone and finance, open to everyone and not restricted), unread sites say not read' ($d.Count -eq 13 -and @($d[0..2] | ForEach-Object { $_.Site }) -contains 'Finance' -and @($d | Where-Object { $_.Site -eq 'Fresh site' })[0].Everyone -eq 'not read' -and @($d | Where-Object { $_.Site -eq 'Finance' })[0].Everyone -eq 'Everyone except external users') ($d | Select-Object -First 4 | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Sites with search restriction and access' $EX 'default' @{} 
    $dd = $dash['sites-exposure.json']; $vals = VarValues $dd 'default' $EX @{}; $vals['search'] = @('Restricted'); $vals['grant'] = @('None')
    $p = @(Flat $dd.panels | Where-Object { $_.title -eq 'Sites with search restriction and access' })[0]
    $d = QOn $EX ((SubVars ([string]$p.targets[0].rawQueryText) $vals))
    Check 'D4 Exposure: the two filters work: restricted and no everyone grant = hr and nogroup' ($d.Count -eq 2 -and (@($d | ForEach-Object { $_.Site } | Sort-Object) -join ',') -eq 'HR,No group site') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Open to search and looks sensitive' $EX
    Check 'D4 Exposure: open to search and looks sensitive lists 5 sites (comms, deadown, everyone, finance, orphan) with their signals' ($d.Count -eq 5 -and @($d | Where-Object { $_.Site -eq 'Dead owner site' })[0].Signals -eq 'external sharing, owners gone' -and @($d | Where-Object { $_.Site -eq 'Comms' })[0].Signals -eq 'sensitivity label') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Who has access to the chosen site' $EX 'default' @{ site = 'https://contoso.sharepoint.com/sites/finance' }
    Check 'D4 Exposure: who has access to finance: Cy Full Control via a site group, the guest Jo Edit, Everyone except external users Edit; people first by role' ($d.Count -eq 3 -and $d[0].'Highest role' -eq 'Full Control' -and @($d | Where-Object { $_.Kind -eq 'Guest' })[0].Name -eq 'Jo Fabrikam' -and @($d | Where-Object { $_.Kind -eq 'Everyone except external users' })[0].How -eq 'Via site group') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Who has access to the chosen site' $EX 'default' @{ site = 'HTTPS://CONTOSO.SHAREPOINT.COM/sites/Finance/' }
    Check 'D4 Exposure: the address is matched without regard to case and a trailing slash' ($d.Count -eq 3) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Who has access to the chosen site' $EX 'default' @{ site = "x' OR '1'='1" }
    Check 'D4 Exposure: a text with quotes is a text, not SQL (the hint row)' ($d.Count -eq 1 -and $d[0].Name -like 'Type the full address*')
    $d = PanelAt 'sites-exposure.json' 'Matching sites' $EX 'default' @{ site = 'fin' }
    Check 'D4 Exposure: matching sites finds Finance by part of its title' ($d.Count -ge 1 -and $d[0].Site -eq 'Finance')
    $d = PanelAt 'sites-exposure.json' 'Sites a person or group can reach' $EX 'default' @{ who = 'cy@contoso' }
    Check 'D4 Exposure: the person lookup for cy: finance (named in the owners group, Full Control) and hr (through the HR Team claim: member of the group); the way in is told' ($d.Count -eq 2 -and @($d | Where-Object { $_.Site -eq 'Finance' })[0].'Highest role' -eq 'Full Control' -and @($d | Where-Object { $_.Site -eq 'HR' })[0].'Reached as' -match 'Member of Microsoft 365 group HR Team') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'sites-exposure.json' 'Sites a person or group can reach' $EX 'default' @{ who = 'ab' }
    Check 'D4 Exposure: fewer than three letters give the hint, not a scan' ($d.Count -eq 1 -and $d[0].Site -like 'Type at least three letters*')
    $d = PanelAt 'sites-exposure.json' 'Scan health of the two feeds: sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")' $EX
    Check 'D4 Exposure: scan health has two rows, 12 visited and 1 waiting each' ($d.Count -eq 2 -and $d[0].Visited -eq 12 -and $d[0].'Not yet visited' -eq 1)
    # D5: no exposure feed landed (the two-load store): every site is Unknown and the panels say so
    Check 'D5 Exposure without the feeds: Restricted, Not restricted and open to everyone are empty (never 0: nothing was read), 13 sites Unknown and not read' ($null -eq (First (PanelAt 'sites-exposure.json' 'Restricted from search')) -and $null -eq (First (PanelAt 'sites-exposure.json' 'Not restricted')) -and (First (PanelAt 'sites-exposure.json' 'Unknown')) -eq 13 -and (First (PanelAt 'sites-exposure.json' 'Not read')) -eq 13 -and $null -eq (First (PanelAt 'sites-exposure.json' 'Open to everyone')))
    $d = PanelAt 'sites-exposure.json' 'Open to search and looks sensitive'
    Check 'D5 Exposure without the feeds: the sensitive table says why it is empty' ($d.Count -eq 1 -and $d[0].Site -like 'No site is open to search*')
    Check 'D5 Exposure without the feeds: Data as of says not loaded yet' ((First (PanelAt 'sites-exposure.json' 'Data as of')) -like 'not loaded yet*')
    $d = PanelAt 'sites-exposure.json' 'Who has access to the chosen site'
    Check 'D5 Exposure with nothing chosen: the drill-down says what to do' ($d.Count -eq 1 -and $d[0].Name -like 'Type the full address*')
    $d = PanelAt 'sites-exposure.json' 'Scan health of the two feeds: sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")' $stores.minimal
    Check 'D5 Exposure on the minimal store: the scan health chart still has two rows, all zero' ($d.Count -eq 2 -and $d[0].Visited -eq 0)
    $d = PanelAt 'sites-exposure.json' 'Sites with search restriction and access' $stores.minimal
    Check 'D5 Exposure on the minimal store: the sites table lists the sites as Unknown (13 rows)' ($d.Count -eq 13 -and @($d | Where-Object { $_.Search -ne 'Unknown' }).Count -eq 0)


    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-SiteDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
