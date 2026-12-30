<#
.SYNOPSIS  Tests of the seven Grafana dashboards of the retention report (reports\retention\grafana\retention-*.json): structure, strip, links, colours, and that every panel query runs.
READS:  reports\retention\grafana\*.json, reports\retention\views.sql, tests\RetentionFixture.ps1, src\Install-MggReport.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'RetentionFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-retdash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }      # the runner refreshes the stale kept tables after an import, so does the test
}
try {
    # ---------------------------------------------------------------- stores: two loads, one load, two loads with only the two required feeds, two loads without any setup row
    $stores = [ordered]@{ two = (Join-Path $tmp 'two\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); minimal = (Join-Path $tmp 'minimal\mgg.db'); bare = (Join-Path $tmp 'bare\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        New-RetentionFixture -Path $stores[$k] -Loads $(if ($k -eq 'one') { 1 } else { 2 }) -DriverPath $DriverPath -Minimal:($k -eq 'minimal')
        $cfg = Join-Path (Split-Path -Parent $stores[$k]) 'mgg.json'
        @{ database = $stores[$k]; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report retention 2>&1 | Out-String
        $views = [regex]::Match($o, 'views=(\d+) notReadable=(\d+)')
        Check "S1 report installs on the $k store, every view readable" ($LASTEXITCODE -eq 0 -and $views.Success -and $views.Groups[2].Value -eq '0') $o
        if ($k -ne 'bare') {
            Csv $stores[$k] 'RetentionSetting' "Setting,Value`nAsOfDate,2026-06-15`nStoragePricePerGbYear,1000`nStoragePriceCurrency,EUR`nActionMinHeldGb,0.000001`nWhatIfFreeNowGb,0.001`n"
            Csv $stores[$k] 'RetentionPolicy' "Scope,Key,RetainDays,StartFrom`nAll,,365,Created`nClassification,Confidential,730,Modified`nSiteUrl,https://contoso.sharepoint.com/sites/hr*,90,Held`nLabel,Contract,1095,Created`nLabel,LegalHold,forever,Created`n"
            Csv $stores[$k] 'RetentionScenario' "Scenario,Scope,Key,RetainDays,StartFrom`nHalve,All,,180,Created`nFinance1y,Classification,Confidential,365,Modified`nFinance1y,Label,Contract,365,Created`nLong,All,,2000,Created`nOverlap,SiteUrl,https://contoso.sharepoint.com/sites/finance,200,Created`n"
        }
    }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\retention\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'retention-*.json' -File | Sort-Object Name)
    Check 'D1 seven page dashboards' ($files.Count -eq 7) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are unique and start with mgg-ret-' (($uids | Select-Object -Unique).Count -eq $uids.Count -and @($uids | Where-Object { $_ -notlike 'mgg-ret-*' }).Count -eq 0) ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 7' ((@(1..7 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" }).Count }) | Where-Object { $_ -ne 1 }).Count -eq 0) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $sqlOnly = '^(Retention_\w+|Feed_DataFreshness|Mgg_ViewBasis)$'
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ($raw -notmatch '"uid":\s*"(?!\$\{ds\}|mgg-ret-)[^"]+"'))
        Check "D1 $name has the tag mgg-retention" (@($dd.tags) -contains 'mgg-retention')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-retention' -and $lk[0].asDropdown -eq $false -and $lk[0].keepTime -eq $true -and $lk[0].includeVars -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "D1 $name has a header band (text panel)" (@($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count)
        Check "D1 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name has at most two tables, except the Look-up" (@($panels | Where-Object { $_.type -eq 'table' }).Count -le 2 -or $name -eq 'retention-lookup.json') "$(@($panels | Where-Object { $_.type -eq 'table' }).Count)"
        $exempt = 'Held storage: current content and versions', 'When is it released?', 'Every site, by outcome'
        $silent = @($panels | Where-Object { $_.type -notin 'text', 'row' -and $_.title -ne 'Data as of' -and $_.title -notin $exempt } | Where-Object {
            $q = [string]$_.targets[0].rawQueryText
            -not ($q -match 'WHERE NOT EXISTS \(SELECT 1 FROM r\)' -or ($_.fieldConfig.defaults.noValue -and $_.fieldConfig.defaults.noValue -ne '-')) } | ForEach-Object { $_.title })
        Check "D1 $name every panel that can be empty says why: a table or bar wraps its query in a message row, a stat or chart has a noValue text" ($silent.Count -eq 0) ($silent -join '; ')
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) { if ($m.Groups[1].Value -notmatch $sqlOnly -and $m.Groups[1].Value -notin 'tot', 'x', 'f' -and $m.Groups[1].Value -ne 'r') { Check "D1 $name / $($p.title): reads only our views" $false $m.Groups[1].Value } }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
                # scale: a panel never reads the per-item view without a filter on one site, nor the item base views
                if ($q -match '\bRetention_Item(Base|Release)?\b' -and ($name -ne 'retention-lookup.json' -or $q -notmatch 'Retention_Item WHERE SiteId =' -or $q -match 'Retention_Item(Base|Release)')) { Check "D1 $name / $($p.title): never reads a per-item view of the whole tenant" $false $q }
            }
        }
    }
    $SERIES = @{ 'Current content' = '#4f6d9a'; 'Versions' = '#c2761b'; 'In force' = '#7e8a97'; 'Scenario' = '#e76624'; 'Difference' = '#4c8fd6'; 'Due now' = '#dc3c3d'; 'Never released' = '#b2478c'
                 'With library' = '#4f9d69'; 'Failed' = '#dc3c3d'; 'Parked' = '#c2761b' }
    $badColour = @()
    foreach ($name in $dash.Keys) {
        foreach ($p in @(Flat $dash[$name].panels)) {
            foreach ($o in @($p.fieldConfig.overrides)) {
                if ($SERIES.ContainsKey([string]$o.matcher.options)) {
                    $c = @($o.properties | Where-Object { $_.id -eq 'color' })[0].value.fixedColor
                    if ($c -and $c -ne $SERIES[[string]$o.matcher.options]) { $badColour += "$name / $($p.title) / $($o.matcher.options)=$c" }
                }
            }
        }
    }
    Check 'D1 every override for a named series uses that series colour, on every page' ($badColour.Count -eq 0) ($badColour -join '; ')
    $sizePanels = @($dash.Keys | ForEach-Object { Flat $dash[$_].panels } | Where-Object { @($_.fieldConfig.overrides | Where-Object { $_.matcher.options -in 'Current content', 'Versions' }).Count -eq 2 })
    Check 'D1 at least five panels chart current content and versions with their fixed colours' ($sizePanels.Count -ge 5) "$($sizePanels.Count)"
    $ovr = $dash['retention-overview.json']; $ovp = @(Flat $ovr.panels)
    Check 'D1 Overview in the reference look: header band, Data as of, a hero card with a sparkline, six more cards, charts, one Needs attention table' ($ovp[0].type -eq 'text' -and @($ovp | Where-Object { $_.type -eq 'stat' -and $_.options.graphMode -eq 'area' }).Count -eq 1 -and @($ovp | Where-Object { $_.type -eq 'stat' }).Count -eq 7 -and @($ovp | Where-Object { $_.type -eq 'table' -and $_.title -eq 'Needs attention' }).Count -eq 1 -and @($ovp | Where-Object { $_.type -eq 'table' }).Count -eq 1)
    $wi = $dash['retention-whatif.json']
    Check 'D1 What if has a scenario variable (single value, a query over Retention_Scenario without In force)' ($wi.templating.list[1].name -eq 'scenario' -and $wi.templating.list[1].includeAll -eq $false -and $wi.templating.list[1].multi -eq $false -and [string]$wi.templating.list[1].query -match 'Retention_Scenario' -and [string]$wi.templating.list[1].query -match "<> 'In force'")
    Check 'D1 What if and Release calendar show the future: their time range runs 13 months ahead' ($wi.time.to -eq 'now+13M' -and $dash['retention-calendar.json'].time.to -eq 'now+13M')

    # ---------------------------------------------------------------- D2 every panel query runs: default values, All, one value, on each store
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')   # interpolation exactly as Grafana does it (custom allValue inserted raw, :sqlstring quoting)
    function SubVars([string]$Q, $Vals) { Expand-GfQuery $Q $Vals 0 4102444800000 }
    function VarValues($dd, [string]$Mode, [string]$Db, $Text) {
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            $n = [string]$v.name
            if ($Text -and $Text.ContainsKey($n)) { $vals[$n] = @($Text[$n]); continue }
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
            if ($Mode -eq 'one') { $vals[$n] = @($all | Select-Object -Last 1) }
        }
        $vals
    }
    $tested = 0; $timings = [System.Collections.Generic.List[object]]::new()
    $textSets = @(@{}, @{ site = 'https://contoso.sharepoint.com/sites/finance' }, @{ site = 'fin' }, @{ site = "o'brien'; DROP VIEW x; --" })
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        foreach ($combo in 'two|default', 'two|one', 'one|default', 'minimal|default', 'bare|default') {
            $sk, $mode = $combo -split '\|'
            $db = $stores[$sk]
            foreach ($ts in $textSets) {
                if ($ts.Count -gt 0 -and ($name -ne 'retention-lookup.json' -or $mode -ne 'default')) { continue }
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
    Check 'D2 queries were run (default and one value, four stores, the look-up with four texts)' ($tested -gt 400) "$tested"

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
                $ok = $mm.Success -and $target.Count -eq 1 -and $target[0].uid -eq 'mgg-ret-lookup'
                if ($ok) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                    $ok = $ok -and $u -like '*var-site=*' -and ([string]$p.targets[0].rawQueryText) -match '\bSiteUrl\b'
                }
                Check "D3 $name / $($p.title): data link goes to the Look-up with its variable, and the query has the key column SiteUrl" $ok $u
            }
        }
    }
    $linkPages = @($dash.Keys | Where-Object { $_ -notin 'retention-lookup.json', 'retention-calendar.json', 'retention-scan.json' } | Where-Object { @(Flat $dash[$_].panels | Where-Object { $_.fieldConfig.defaults.links -or @($_.fieldConfig.overrides | Where-Object { @($_.properties | Where-Object { $_.id -eq 'links' }).Count -gt 0 }).Count -gt 0 }).Count -gt 0 })
    Check 'D3 the pages that list sites (Overview, Where it sits, What if, Versions) have a data link to the Look-up' ($linkPages.Count -eq 4) "$($linkPages.Count): $($linkPages -join ',')"

    # ---------------------------------------------------------------- D4 what some panels show on the fixture (two loads, as-of 2026-06-15)
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default', $Text = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $stores.two }
        QOn $d ((SubVars ([string]$p.targets[0].rawQueryText) (VarValues $dd $Mode $d $Text)).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    function First($rows) { (@($rows)[0].PSObject.Properties | Select-Object -First 1).Value }
    function Last($rows) { (@($rows)[-1].PSObject.Properties | Select-Object -Last 1).Value }
    Check 'D4 Overview: held storage (sparkline) ends at 12,390,000; released within 12 months 10,180,000; tenant share 51.6; due now 3,650,000; never released 700,000; implausible dates 3' ((Last (PanelAt 'retention-overview.json' 'Held storage')) -eq 12390000 -and (First (PanelAt 'retention-overview.json' 'Released by 12 months from now (what is due now included)')) -eq 10180000 -and (First (PanelAt 'retention-overview.json' 'Share of tenant storage')) -eq 51.6 -and (First (PanelAt 'retention-overview.json' 'Due now')) -eq 3650000 -and (First (PanelAt 'retention-overview.json' 'Never released')) -eq 700000 -and (First (PanelAt 'retention-overview.json' 'Implausible dates')) -eq 3)
    $d = PanelAt 'retention-overview.json' 'When is it released?'
    Check 'D4 Overview: the release bar: due now 3,650,000, later within 12 months 6,530,000, later 0, never 700,000, no policy 0, implausible 1,510,000' ($d.Count -eq 1 -and $d[0].'Due now' -eq 3650000 -and $d[0].'Later within 12 months' -eq 6530000 -and $d[0].Later -eq 0 -and $d[0].'Never released' -eq 700000 -and $d[0].'No policy matches' -eq 0 -and $d[0].'Implausible dates' -eq 1510000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-overview.json' 'Held storage: current content and versions'
    Check 'D4 Overview: current 6,790,000 and versions 5,600,000' ($d[0].'Current content' -eq 6790000 -and $d[0].Versions -eq 5600000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-overview.json' 'Largest sites by held storage'
    Check 'D4 Overview: the largest site is Finance with 8,800,000 held (3,800,000 current, 5,000,000 versions)' ($d.Count -eq 4 -and $d[0].Site -eq 'Finance' -and $d[0].'Current content' -eq 3800000 -and $d[0].Versions -eq 5000000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-overview.json' 'Needs attention'
    Check 'D4 Overview Needs attention: legal (held exceeds live), finance (version heavy), the scenarios that free more (Finance1y, Overlap)' (@($d | Where-Object { $_.Rule -eq 'held-exceeds-live' }).Count -eq 1 -and @($d | Where-Object { $_.Rule -eq 'version-heavy' }).Count -eq 1 -and @($d | Where-Object { $_.Rule -eq 'scenario-frees' }).Count -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-overview.json' 'Released month by month, next 12 months'
    Check 'D4 Overview: the monthly release chart starts in the as-of month (the due content is folded into it) and has months up to 2027-06' (@($d | Where-Object { $_.time -lt '2026-06-01' }).Count -eq 0 -and @($d | Where-Object { $_.time -eq '2026-06-01T00:00:00Z' })[0].value -eq 3650000 -and @($d | Where-Object { $_.time -eq '2026-07-01T00:00:00Z' })[0].value -eq 6200000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-where.json' 'Sites'
    Check 'D4 Where it sits: the table lists four sites, finance first; the age bars end with the implausible bucket (3 items)' ($d.Count -eq 4 -and $d[0].Site -eq 'Finance' -and $d[0].Held -eq 8800000 -and @(PanelAt 'retention-where.json' 'By age in the library')[-1].'Age in the library' -eq 'Implausible date')
    $d = PanelAt 'retention-where.json' 'By file extension'
    Check 'D4 Where it sits: docx first, no name or path column' ($d[0].Extension -eq 'docx' -and -not ($d[0].PSObject.Properties.Name -match 'Name|Path|Url'))
    Check 'D4 Release calendar: due now 3,650,000, due in the next 12 months 6,530,000 (10,180,000 less the 3,650,000 due now), later 0, never released 700,000, not projected 3' ((First (PanelAt 'retention-calendar.json' 'Due now (already past its release date)')) -eq 3650000 -and (First (PanelAt 'retention-calendar.json' 'Due in the next 12 months (not yet due)')) -eq 6530000 -and (First (PanelAt 'retention-calendar.json' 'Later than 12 months')) -eq 0 -and (First (PanelAt 'retention-calendar.json' 'Never released')) -eq 700000 -and (First (PanelAt 'retention-calendar.json' 'Not projected')) -eq 3)
    $d = PanelAt 'retention-calendar.json' 'Months'
    Check 'D4 Release calendar: the past-due months are one row (Before ...), then the months to come; the running total ends at 10,180,000' ($d.Count -le 7 -and $d[-1].'Running total' -eq 10180000 -and $d[0].Phase -eq 'Past due' -and $d[0].Month -like 'Before *') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-calendar.json' 'Held storage: found now, and projected after the releases'
    Check 'D4 Release calendar: the projected line runs from 8,740,000 (end of the as-of month) to 2,210,000; the second query of the panel is the real curve (two loads)' (@($d)[0].value -eq 8740000 -and @($d)[-1].value -eq 2210000 -and @(Flat $dash['retention-calendar.json'].panels | Where-Object { $_.title -eq 'Held storage: found now, and projected after the releases' })[0].targets.Count -eq 2) ($d | ConvertTo-Json -Compress)
    Check 'D4 What if (the first scenario, Finance1y): freed now 8,950,000, 12 months 10,180,000, difference now 5,300,000, within 12 months 0' ((First (PanelAt 'retention-whatif.json' 'Freed now')) -eq 8950000 -and (First (PanelAt 'retention-whatif.json' 'Freed within 12 months')) -eq 10180000 -and (First (PanelAt 'retention-whatif.json' 'Difference now')) -eq 5300000 -and (First (PanelAt 'retention-whatif.json' 'Difference within 12 months')) -eq 0)
    $d = PanelAt 'retention-whatif.json' 'Released so far: scenario against the retention in force (next 13 months)'
    Check 'D4 What if: both lines end at 10,180,000; in the as-of month the scenario is ahead (8,950,000 against 3,650,000)' (@($d | Where-Object { $_.metric -eq 'Scenario' })[-1].value -eq 10180000 -and @($d | Where-Object { $_.metric -eq 'In force' })[-1].value -eq 10180000 -and @($d | Where-Object { $_.metric -eq 'Scenario' -and $_.time -eq '2026-06-01T00:00:00Z' })[0].value -eq 8950000 -and @($d | Where-Object { $_.metric -eq 'In force' -and $_.time -eq '2026-06-01T00:00:00Z' })[0].value -eq 3650000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-whatif.json' 'Top sites by gain'
    Check 'D4 What if: top sites by gain: finance only (gain now 5,300,000)' ($d.Count -eq 1 -and $d[0].Site -eq 'Finance' -and $d[0].'Gain now' -eq 5300000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-whatif.json' 'All scenarios'
    Check 'D4 What if: the scenario table lists In force and the four scenarios' ($d.Count -eq 5 -and $d[0].Scenario -eq 'In force') ($d | ConvertTo-Json -Compress)
    Check 'D4 What if, scenario Long: the money card is -0.81 (870,000 bytes x 1000 per GB and year) and the difference within 12 months -870,000' ((@(PanelAt 'retention-whatif.json' 'Cost avoided per year' '' 'default' @{ scenario = 'Long' })[0].'Cost avoided per year') -eq -0.81 -and (@(PanelAt 'retention-whatif.json' 'Cost avoided per year' '' 'default' @{ scenario = 'Long' })[0].Currency) -ceq 'EUR' -and (First (PanelAt 'retention-whatif.json' 'Difference within 12 months' '' 'default' @{ scenario = 'Long' })) -eq -870000)
    Check 'D4 Versions: version bytes 5,600,000, 45.2 percent, no item at 20x, one site where versions dominate (finance)' ((First (PanelAt 'retention-versions.json' 'Version bytes')) -eq 5600000 -and [math]::Abs([double](First (PanelAt 'retention-versions.json' 'Versions of held storage')) - 45.2) -le 0.11 -and (First (PanelAt 'retention-versions.json' 'Items with 20x versions')) -eq 0 -and (First (PanelAt 'retention-versions.json' 'Sites where versions dominate')) -eq 1) "$((First (PanelAt 'retention-versions.json' 'Version bytes'))) $((First (PanelAt 'retention-versions.json' 'Versions of held storage'))) $((First (PanelAt 'retention-versions.json' 'Items with 20x versions'))) $((First (PanelAt 'retention-versions.json' 'Sites where versions dominate')))"
    $d = PanelAt 'retention-versions.json' 'Sites with most version bytes'
    Check 'D4 Versions: finance first with 5,000,000 of versions' ($d[0].Site -eq 'Finance' -and $d[0].Versions -eq 5000000) ($d | ConvertTo-Json -Compress)
    Check 'D4 Scan health: with library 4, without 1, deleted or locked 2, failed 1, parked 1, not yet visited 1' ((First (PanelAt 'retention-scan.json' 'With library')) -eq 4 -and (First (PanelAt 'retention-scan.json' 'Without library')) -eq 1 -and (First (PanelAt 'retention-scan.json' 'Deleted or locked')) -eq 2 -and (First (PanelAt 'retention-scan.json' 'Failed')) -eq 1 -and (First (PanelAt 'retention-scan.json' 'Parked')) -eq 1 -and (First (PanelAt 'retention-scan.json' 'Not yet visited')) -eq 1)
    $d = PanelAt 'retention-scan.json' 'Failed and parked sites'
    Check 'D4 Scan health: the table lists the failed and the parked site' ($d.Count -eq 2) ($d | ConvertTo-Json -Compress)
    Check 'D4 Scan health: no truncated site' ((First (PanelAt 'retention-scan.json' 'Truncated sites')) -eq 0)

    $lk = @{ site = 'https://contoso.sharepoint.com/sites/finance' }
    Check 'D4 Look-up: the chosen site is Finance, 4 items, versions 56.8 %, oldest 2020-02-01' ((First (PanelAt 'retention-lookup.json' 'Site' '' 'default' $lk)) -eq 'Finance' -and (First (PanelAt 'retention-lookup.json' 'Items' '' 'default' $lk)) -eq 4 -and (First (PanelAt 'retention-lookup.json' 'Versions' '' 'default' $lk)) -eq '56.8 %' -and (First (PanelAt 'retention-lookup.json' 'Oldest' '' 'default' $lk)) -eq '2020-02-01')
    Check 'D4 Look-up: the site is found by its exact name too (case ignored)' ((First (PanelAt 'retention-lookup.json' 'Site' '' 'default' @{ site = 'FINANCE' })) -eq 'Finance')
    $d = PanelAt 'retention-lookup.json' 'Released by month' '' 'default' $lk
    Check 'D4 Look-up: finance releases 3,500,000 in the as-of month (due now), 5,000,000 in 2026-07 and 300,000 in 2027-03' ($d.Count -eq 3 -and $d[0].value -eq 3500000 -and $d[1].value -eq 5000000 -and $d[2].value -eq 300000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'What the scenarios do to this site' '' 'default' $lk
    Check 'D4 Look-up: four scenarios for the site; Finance1y frees 8,800,000 now' ($d.Count -eq 4 -and @($d | Where-Object { $_.Scenario -eq 'Finance1y' })[0].'Freed now' -eq 8800000) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'Items by release status' '' 'default' $lk
    Check 'D4 Look-up: finance items: 2 due now, 2 held until release' (@($d | Where-Object { $_.Status -eq 'Due now' })[0].Items -eq 2 -and @($d | Where-Object { $_.Status -eq 'Held until release' })[0].Items -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'By file extension' '' 'default' $lk
    Check 'D4 Look-up: finance extensions: docx 2 items, xlsx, pdf' ($d.Count -eq 3 -and $d[0].Extension -eq 'docx' -and $d[0].Items -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'Matching sites' '' 'default' @{ site = 'fin' }
    Check 'D4 Look-up: the matching list finds a site by part of its name' ($d.Count -eq 1 -and $d[0].Site -eq 'Finance') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'By file extension'
    Check 'D4 Look-up: with nothing chosen the tables say what to do' ($d.Count -eq 1 -and $d[0].Extension -like 'Choose a site*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-lookup.json' 'Matching sites' '' 'default' @{ site = "o'brien'; DROP VIEW x; --" }
    Check 'D4 Look-up: a text with quotes is a text, not SQL' ($d.Count -eq 1)

    # ---------------------------------------------------------------- D5 empty states say why
    $d = PanelAt 'retention-overview.json' 'Needs attention' $stores.bare
    Check 'D5 Overview, no setup row at all: Needs attention says nothing needs attention (nothing is held big enough)' ($d.Count -eq 1 -and $d[0].Object -like 'Nothing needs attention*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'retention-overview.json' 'Released month by month, next 12 months' $stores.bare
    Check 'D5 Overview, no policy row: the monthly chart has no month (its noValue text says to fill RetentionPolicy)' ($d.Count -eq 0 -and [string](@(Flat $dash['retention-overview.json'].panels | Where-Object { $_.title -eq 'Released month by month, next 12 months' })[0].fieldConfig.defaults.noValue) -like 'No retention rows*')
    $p = @(Flat $dash['retention-overview.json'].panels | Where-Object { $_.title -eq 'Released by 12 months from now (what is due now included)' })[0]
    Check 'D5 Overview, no policy row: the card "Released within 12 months" has no value and says why' ((QOn $stores.bare ([string]$p.targets[0].rawQueryText)).Count -eq 0 -and $p.fieldConfig.defaults.noValue -eq 'no retention rows')
    $d = PanelAt 'retention-whatif.json' 'Top sites by gain' $stores.bare
    Check 'D5 What if, no scenario: the bars say that no site frees more' ($d.Count -eq 1 -and $d[0].Site -like 'No site frees more*') ($d | ConvertTo-Json -Compress)
    Check 'D5 What if, no scenario: the cards have no value and say "choose a scenario"' ((PanelAt 'retention-whatif.json' 'Freed now' $stores.bare).Count -eq 0 -and (@(Flat $dash['retention-whatif.json'].panels | Where-Object { $_.title -eq 'Freed now' })[0].fieldConfig.defaults.noValue) -eq 'choose a scenario')
    $d = PanelAt 'retention-where.json' 'Sites' $stores.minimal
    Check 'D5 Where it sits on the minimal store: four sites, no usage report needed' ($d.Count -eq 4)
    Check 'D5 Overview on the minimal store: the tenant share has no value and says it needs the usage report' ((@(PanelAt 'retention-overview.json' 'Share of tenant storage' $stores.minimal) | ForEach-Object { $_.'Share of tenant storage' }) -eq $null -and (@(Flat $dash['retention-overview.json'].panels | Where-Object { $_.title -eq 'Share of tenant storage' })[0].fieldConfig.defaults.noValue) -eq 'needs the usage report')
    Check 'D5 Overview on the full store: Data as of shows a date' ((First (PanelAt 'retention-overview.json' 'Data as of')) -like '20* UTC')
    $d = PanelAt 'retention-scan.json' 'Failed and parked sites' $stores.minimal
    Check 'D5 Scan health on the minimal store (nothing failed in the ledger there either): the table says no site failed or lists them' ($d.Count -ge 1)
    $d = PanelAt 'retention-lookup.json' 'Released by month' $stores.bare
    Check 'D5 Look-up, no site chosen: the release chart has no row (its noValue text asks to choose a site)' ($d.Count -eq 0)

    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-RetentionDashboards: $script:pass passed, $script:fail failed"
exit $script:fail