<#
.SYNOPSIS  Tests of the four Grafana dashboards of the home pack (reports\home\grafana\home-*.json): structure, links to the pack Overviews, colours, descriptions, and that every panel query runs and shows the right numbers on a store with every pack, a store with one pack, a store with the synthetic pack and a store with nothing.
READS:  reports\home\grafana\*.json, reports\*\grafana\*.json (the uids the cards link to), tests\HomeFixture.ps1, src\Install-MggReport.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Nothing is rendered in Grafana: this checks the JSON and runs the queries on fixture stores (invented contoso data).
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'HomeFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-homedash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
function Install([string]$Db, [string]$Pack, [string]$File) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = if ($File) { & pwsh -NoProfile -File $installer -ConfigPath $cfg -File $File 2>&1 | Out-String } else { & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Pack 2>&1 | Out-String }
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }
try {
    # ---------------------------------------------------------------- stores: every pack, one pack, the synthetic pack, nothing (home installed on each)
    $stores = [ordered]@{ full = (Join-Path $tmp 'full\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); syn = (Join-Path $tmp 'syn\mgg.db'); none = (Join-Path $tmp 'none\mgg.db') }
    foreach ($k in $stores.Keys) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k]) }
    New-HomeFixture -Path $stores.full -DriverPath $DriverPath
    foreach ($p in 'licences', 'apps', 'mailboxes', 'identity', 'sites', 'rooms', 'retention', 'groups', 'home') {
        $o = Install $stores.full $p
        if ($o.Code -ne 0 -or $o.Output -notmatch 'notReadable=0') { Check "S1 $p installs on the all-packs store" $false $o.Output }
    }
    Set-HomeKeptProblem -Path $stores.full -DriverPath $DriverPath
    Invoke-HomePackFixture -Name 'Group' -Path $stores.one -DriverPath $DriverPath
    $o = Install $stores.one 'groups'; $o2 = Install $stores.one 'home'
    Check 'S1 the one-pack store: groups and home install, every view readable' ($o.Code -eq 0 -and $o2.Code -eq 0 -and $o2.Output -match 'views=16 notReadable=0') $o2.Output
    $s0 = Open-MggStore -Path $stores.syn -DriverPath $DriverPath; Close-MggStore -Store $s0
    $syn = Join-Path $tmp 'synpack\views.sql'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $syn)
    [IO.File]::WriteAllText($syn, $script:HomeSyntheticPack, [Text.UTF8Encoding]::new($false))
    $o = Install $stores.syn '' $syn; $o2 = Install $stores.syn 'home'
    Check 'S1 the synthetic store: the pack file and home install' ($o.Code -eq 0 -and $o2.Code -eq 0 -and $o2.Output -match 'views=16 notReadable=0') $o2.Output
    $s0 = Open-MggStore -Path $stores.none -DriverPath $DriverPath; Close-MggStore -Store $s0
    $o2 = Install $stores.none 'home'
    Check 'S1 the empty store: home installs' ($o2.Code -eq 0 -and $o2.Output -match 'views=16 notReadable=0') $o2.Output

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\home\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'home-*.json' -File | Sort-Object Name)
    Check 'D1 four page dashboards (exactly four)' ($files.Count -eq 4) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are mgg-home-overview, -actions, -collection, -people' (($uids | Sort-Object) -join ',' -eq 'mgg-home-actions,mgg-home-collection,mgg-home-overview,mgg-home-people') ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 4' ((@(1..4 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" }).Count }) | Where-Object { $_ -ne 1 }).Count -eq 0) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $maxTables = @{ 'home-overview.json' = 2; 'home-actions.json' = 1; 'home-collection.json' = 3; 'home-people.json' = 3 }
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ([regex]::Matches($raw, '"uid":\s*"([^"$][^"]*)"') | Where-Object { $_.Groups[1].Value -notlike 'mgg-home-*' }).Count -eq 0)
        Check "D1 $name has the tag mgg-home" (@($dd.tags) -contains 'mgg-home')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-home' -and $lk[0].asDropdown -eq $false -and $lk[0].includeVars -eq $true -and $lk[0].keepTime -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "D1 $name has a header band (one text panel)" (@($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count)
        Check "D1 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name has at most $($maxTables[$name]) tables" (@($panels | Where-Object { $_.type -eq 'table' }).Count -le $maxTables[$name]) "$(@($panels | Where-Object { $_.type -eq 'table' }).Count)"
        Check "D1 $name every panel can be empty and says why (its description is not empty)" (@($panels | Where-Object { $_.type -ne 'text' -and -not $_.description }).Count -eq 0)
        Check "D1 $name no host path, no em dash, no GUID in the file" (-not ($raw -match '[A-Za-z]:\\\\(Users|st)\\\\') -and -not $raw.Contains([string][char]0x2014) -and -not ($raw -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'))
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                $ctes = @([regex]::Matches($q, '(?i)\b(\w+)\s*(?:\([^()]*\))?\s+AS\s+(?:MATERIALIZED\s+)?\(') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) {
                    $n = $m.Groups[1].Value
                    if ($n -notmatch '^(Home_\w+|Mgg_Action|Mgg_Ownership|Mgg_Contract|Mgg_RuleTitle|Mgg_KeptResult|Mgg_ViewBasis|Mgg_PackFreshnessKept|Mgg_RuleStateKept|Feed_DataFreshness)$' -and $ctes -notcontains $n.ToLowerInvariant()) { Check "D1 $name / $($p.title): reads only Home_ views and the engine's Mgg_ views" $false $n }
                }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
                if ($q -match '(?i)\bLEFT\s+JOIN\b[^;]*\bIS\s+NULL\b' -and $q -notmatch '(?i)\bNOT\s+IN\b') { Check "D1 $name / $($p.title): no anti-join written as LEFT JOIN ... IS NULL" $false }
            }
        }
    }
    # priority colours: red, amber, blue, the same as every other pack
    $bad = @(); $seen = 0
    foreach ($name in $dash.Keys) {
        foreach ($p in @(Flat $dash[$name].panels)) {
            foreach ($o in @($p.fieldConfig.overrides)) {
                $c = @($o.properties | Where-Object { $_.id -eq 'color' })[0]
                $key = [string]$o.matcher.options
                if ($c -and $c.value.mode -eq 'fixed' -and $p.type -eq 'barchart' -and $key -in 'High', 'Medium', 'Low') {
                    $seen++; $want = @{ High = '#dc3c3d'; Medium = '#fbb315'; Low = '#8fb8e8' }[$key]
                    if ($c.value.fixedColor -ne $want) { $bad += "$name / $($p.title) / $key" }
                }
                $tp = @($o.properties | Where-Object { $_.id -eq 'thresholds' })[0]
                if ($tp -and $key -like '* priority') { $seen++; $col = @($tp.value.steps)[-1].color; $want = @{ 'High priority' = '#dc3c3d'; 'Medium priority' = '#fbb315' }[$key]; if ($want -and $col -ne $want) { $bad += "$name / $($p.title) / $key" } }
            }
            if ($p.type -eq 'stat' -and $p.title -like '* high') { $col = @($p.fieldConfig.defaults.thresholds.steps)[-1].color; $seen++; if ($col -ne '#dc3c3d') { $bad += "$($p.title) $col" } }
            if ($p.type -eq 'stat' -and $p.title -like '* medium') { $col = @($p.fieldConfig.defaults.thresholds.steps)[-1].color; $seen++; if ($col -ne '#fbb315') { $bad += "$($p.title) $col" } }
            if ($p.type -eq 'stat' -and $p.title -eq 'High priority') { $col = @($p.fieldConfig.defaults.thresholds.steps)[-1].color; $seen++; if ($col -ne '#dc3c3d') { $bad += "$($p.title) $col" } }
            if ($p.type -eq 'stat' -and $p.title -eq 'Medium priority') { $col = @($p.fieldConfig.defaults.thresholds.steps)[-1].color; $seen++; if ($col -ne '#fbb315') { $bad += "$($p.title) $col" } }
            if ($p.type -eq 'stat' -and $p.title -eq 'Low priority') { $seen++; if ($p.fieldConfig.defaults.color.fixedColor -ne '#338ced') { $bad += "$($p.title) low" } }
            if ($p.type -eq 'stat' -and $p.title -like '* low') { $seen++; if ($p.fieldConfig.defaults.color.fixedColor -ne '#338ced') { $bad += "$($p.title) low" } }
            foreach ($o in @($p.fieldConfig.overrides)) {
                $m = @($o.properties | Where-Object { $_.id -eq 'mappings' })[0]
                if ($m -and $o.matcher.options -eq 'Priority') { $seen++; $mm = $m.value[0].options; if ($mm.High.color -ne '#dc3c3d' -or $mm.Medium.color -ne '#fbb315' -or $mm.Low.color -ne '#8fb8e8') { $bad += "$name / $($p.title) mapping" } }
            }
        }
    }
    Check 'D1 priority colours are the same as on every pack page: high red, medium amber, low blue' ($bad.Count -eq 0 -and $seen -ge 28) "$seen; $($bad -join '; ')"
    # the Home page: one row of cards per pack, linking to that pack's Overview by uid
    $hov = $dash['home-overview.json']; $hp = @(Flat $hov.panels)
    $known = @{}
    # the uids a pack offers = those of its one set (a switched pack offers its generated uids)
    foreach ($f in @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet)) { $j = Get-Content $f.FullName -Raw | ConvertFrom-Json; if ($j.uid) { $known[[string]$j.uid] = $j.title } }
    $nameCards = @($hp | Where-Object { $_.type -eq 'stat' -and $_.fieldConfig.defaults.links -and $_.title -in 'Apps', 'Groups', 'Identity', 'Licences', 'Retention', 'Rooms', 'Sites' })
    Check 'D1 Home has one named card for each of the seven packs that offer an action list' ($nameCards.Count -eq 7)
    $badLink = @($nameCards | Where-Object { $u = [string]$_.fieldConfig.defaults.links[0].url; $m = [regex]::Match($u, '^/d/([\w-]+)\?'); -not $m.Success -or -not $known.ContainsKey($m.Groups[1].Value) -or $known[$m.Groups[1].Value] -notlike '*Overview' -or $u -notlike '*${ds:queryparam}*' })
    Check 'D1 every pack card links to the Overview dashboard (an existing uid whose title ends with Overview) of that pack, keeping the data source' ($badLink.Count -eq 0) (($badLink | ForEach-Object { $_.title }) -join ',')
    $rows = @($hp | Where-Object { $_.type -eq 'stat' -and $_.title -match '^(Apps|Groups|Identity|Licences|Retention|Rooms|Sites) (high|medium|low|top rule)$' -or $_.title -in 'Apps', 'Groups', 'Identity', 'Licences', 'Retention', 'Rooms', 'Sites' })
    Check 'D1 Home: seven rows of five cards (name, high, medium, low, top rule), the rows follow each other' ($rows.Count -eq 35 -and (@($rows | ForEach-Object { $_.gridPos.y } | Select-Object -Unique).Count -ge 7))
    Check 'D1 Home: Store status, one sentence, Worst feeds and Other packs are there' ((@($hp | Where-Object { $_.title -in 'Store status', 'In one sentence', 'Worst feeds', 'Other packs' }).Count) -eq 4)
    Check 'D1 the Actions page has the four filters pack, priority, rule and text' ((@($dash['home-actions.json'].templating.list | ForEach-Object { $_.name }) -join ',') -eq 'ds,pack,priority,rule,text')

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
    $inj = "o'brien'; DROP VIEW x; --"
    $textSets = @{
        'home-actions.json'    = @(@{}, @{ text = 'thing' }, @{ text = 'contoso' }, @{ text = 'zzzz' }, @{ text = $inj })
        'home-collection.json' = @(@{}, @{ feed = 'exo' }, @{ feed = 'zzzz' }, @{ feed = $inj })
        'home-people.json'     = @(@{}, @{ who = 'Ana Contoso' }, @{ who = 'p-bo' }, @{ who = 'contoso' }, @{ who = 'zzzz' }, @{ who = $inj })
    }
    $tested = 0; $timings = [System.Collections.Generic.List[object]]::new()
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        $sets = if ($textSets.ContainsKey($name)) { $textSets[$name] } else { @(@{}) }
        foreach ($combo in 'full|default', 'full|all', 'full|one', 'one|default', 'syn|default', 'syn|one', 'none|default') {
            $sk, $mode = $combo -split '\|'
            $db = $stores[$sk]
            foreach ($ts in $sets) {
                if ($ts.Count -gt 0 -and ($mode -ne 'default' -or $sk -eq 'one')) { continue }
                $values = VarValues $dd $mode $db $ts
                foreach ($p in $panels) {
                    foreach ($t in @($p.targets)) {
                        if (-not $t) { continue }
                        $sql = (SubVars ([string]$t.rawQueryText) $values)
                        if ($sql -match '\$\{|\$__') { Check "D2 $name / $($p.title): every variable substituted" $false $sql; continue }
                        $tested++
                        try {
                            $sw = [Diagnostics.Stopwatch]::StartNew(); $rr = QOn $db $sql; $timings.Add([pscustomobject]@{ Ms = $sw.ElapsedMilliseconds; Panel = "$name / $($p.title)" })
                            if ($p.type -eq 'stat' -and @($rr[0]).Count -ne 1) { Check "D2 $name / $($p.title) ($mode, $sk) gives one row" $false "$(@($rr[0]).Count)" }
                            if ($p.type -in 'table', 'barchart' -and @($rr[0]).Count -lt 1) { Check "D2 $name / $($p.title) ($mode, $sk) gives a row (a table or bar chart says why it is empty)" $false $sql }
                        }
                        catch { Check "D2 $name / $($p.title) ($mode, $sk) runs" $false $_.Exception.Message }
                    }
                }
            }
        }
    }
    Check 'D2 queries were run (default, All and one value, four stores, the pages with a text box with several texts)' ($tested -gt 600) "$tested"

    # ---------------------------------------------------------------- D3 data links
    $linkPages = 0
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name }); $has = $false
        foreach ($p in @(Flat $dd.panels)) {
            $urls = @()
            if ($p.fieldConfig.defaults.links) { $urls += @($p.fieldConfig.defaults.links | ForEach-Object { [string]$_.url }) }
            foreach ($o in @($p.fieldConfig.overrides)) { foreach ($pr in @($o.properties)) { if ($pr.id -eq 'links') { $urls += @($pr.value | ForEach-Object { [string]$_.url }) } } }
            foreach ($u in $urls) {
                $has = $true
                $mm = [regex]::Match($u, '^/d/([\w-]+)\?(.*)$')
                $uid = $mm.Groups[1].Value
                $target = @($dash.Values | Where-Object { $_.uid -eq $uid })
                $ok = $mm.Success -and ($target.Count -eq 1 -or $known.ContainsKey($uid))
                if ($ok -and $target.Count -eq 1) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{__data\.fields\.(\w+)')) { if (([string]$p.targets[0].rawQueryText) -notmatch "\b$($x.Groups[1].Value)\b") { $ok = $false } }
                }
                foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                Check "D3 $name / $($p.title): data link goes to a dashboard that exists, with variables that dashboard has, and the query has the column the link reads" $ok $u
            }
        }
        if ($has) { $linkPages++ }
    }
    Check 'D3 the pages with data links: Home, People and Collection (the Actions page links nowhere)' ($linkPages -ge 2) "$linkPages"

    # ---------------------------------------------------------------- D4 what some panels show
    function PanelAt([string]$File, [string]$Title, [string]$Store = 'full', [string]$Mode = 'default', $Text = @{}, $Over = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = $stores[$Store]
        $vv = VarValues $dd $Mode $d $Text; foreach ($k in $Over.Keys) { $vv[$k] = @($Over[$k]) }
        $r = QOn $d (SubVars ([string]$p.targets[0].rawQueryText) $vv)
        , @(@($r) | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' })     # the 'Showing the first N of M rows' line is not a row of data
    }
    function First($rows) { (@($rows)[0].PSObject.Properties | Select-Object -First 1).Value }
    $F = 'home-overview.json'
    # round 16: a feed a pack declares that nobody registered is a feed that never ran: it is a row (Never) of Home_Freshness
    $dcl = [int](QOn $stores.full 'SELECT COUNT(DISTINCT Feed) AS N FROM Mgg_PackFeed WHERE Feed NOT IN (SELECT Name FROM Feed)')[0].N
    Check 'D4 Home: Store status is 2 (Act) on the all-packs store, 3 (no feeds) on the empty store' ((First (PanelAt $F 'Store status')) -eq 2 -and (First (PanelAt $F 'Store status' 'none')) -eq 3)
    $verdict = (QOn $stores.full 'SELECT Verdict AS V FROM Home_Verdict')[0].V
    Check 'D4 Home: the sentence is the verdict of the store' ((First (PanelAt $F 'In one sentence')) -eq $verdict -and $verdict -like '*feeds are fresh (1 failing, * never loaded, 1 late).*') $verdict
    $allOk = $true; $why = @()
    foreach ($k in @(@('Apps', 'apps'), @('Groups', 'groups'), @('Identity', 'identity'), @('Licences', 'licences'), @('Retention', 'retention'), @('Rooms', 'rooms'), @('Sites', 'sites'))) {
        $c = (QOn $stores.full "SELECT COUNT(*) AS N, COALESCE(SUM(Priority = 1), 0) AS H, COALESCE(SUM(Priority = 2), 0) AS M, COALESCE(SUM(Priority = 3), 0) AS L FROM Mgg_Action WHERE Pack = '$($k[1])'")[0]
        $h = First (PanelAt $F "$($k[0]) high"); $m = First (PanelAt $F "$($k[0]) medium"); $l = First (PanelAt $F "$($k[0]) low")
        if ($h -ne $c.H -or $m -ne $c.M -or $l -ne $c.L) { $allOk = $false; $why += "$($k[0]) $h/$m/$l vs $($c.H)/$($c.M)/$($c.L)" }
    }
    Check 'D4 Home: the cards of every pack show its open actions by priority, the same as Mgg_Action' $allOk ($why -join '; ')
    Check 'D4 Home: the name cards say installed on the all-packs store, not installed on the empty store, skipped for a pack whose list was left out' ((First (PanelAt $F 'Apps')) -eq 'installed' -and (First (PanelAt $F 'Apps' 'none')) -eq 'not installed' -and (First (PanelAt $F 'Groups' 'one')) -eq 'installed' -and (First (PanelAt $F 'Apps' 'one')) -eq 'not installed')
    Check 'D4 Home: top rule of the sites pack is the rule with most findings, with its count' ((First (PanelAt $F 'Sites top rule')) -match '^[A-Za-z][A-Za-z ,/-]+ \(\d+\)$' -and (First (PanelAt $F 'Groups top rule' 'none')) -eq 'nothing open')
    $d = PanelAt $F 'Worst feeds'
    Check 'D4 Home: Worst feeds: failing, never loaded (the demo feed and the feeds a pack declares that nobody registered), late, in that order' ($d.Count -eq (2 + 1 + $dcl) -and $d[0].State -eq 'Failing' -and $d[0].Feed -eq 'graph-licenses' -and $d[1].State -eq 'Never' -and $d[-1].State -eq 'Late' -and $d[-1].Feed -eq 'exo-mailboxes' -and @($d | Where-Object { $_.State -eq 'Never' }).Count -eq (1 + $dcl)) ($d | ConvertTo-Json -Compress)
    $d = PanelAt $F 'Worst feeds' 'syn'
    Check 'D4 Home: Worst feeds on a store with no feed says so' ($d.Count -eq 1 -and $d[0].State -like 'No feed is registered*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt $F 'Other packs' 'syn'
    Check 'D4 Home: Other packs lists the packs of your own that offer an action list (demo 3, extra 1)' ($d.Count -eq 2 -and $d[0].Pack -eq 'demo' -and $d[0].Open -eq 3 -and $d[1].Pack -eq 'extra' -and $d[1].Medium -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt $F 'Other packs'
    Check 'D4 Home: Other packs lists the one pack that offers an action list and has no card of its own (mailboxes, since its contract views: 1 open, high, on the all-packs store); none of the seven packs with a card is repeated' ($d.Count -eq 1 -and $d[0].Pack -eq 'mailboxes' -and $d[0].Open -eq 1 -and $d[0].High -eq 1) ($d | ConvertTo-Json -Compress)

    $A = 'home-actions.json'
    $tot = (QOn $stores.full 'SELECT COUNT(*) AS N FROM Mgg_Action')[0].N
    Check 'D4 Actions: the cards add up to Mgg_Action when nothing is filtered (high + medium + low = all)' ((First (PanelAt $A 'High priority')) + (First (PanelAt $A 'Medium priority')) + (First (PanelAt $A 'Low priority')) -eq $tot) "$tot"
    $d = PanelAt $A 'Actions'
    Check 'D4 Actions: the table has every action (at most 1000), the high ones first, every row has a sentence to act on' ($d.Count -eq [math]::Min(1000, $tot) -and $d[0].Priority -eq 'High' -and @($d | Where-Object { -not $_.'What to do' }).Count -eq 0) "$($d.Count) of $tot"
    $d = PanelAt $A 'Open actions by pack'
    $openPacks = @(QOn $stores.full 'SELECT DISTINCT Pack FROM Mgg_Action ORDER BY Pack' | ForEach-Object { $_.Pack }) -join ','
    Check 'D4 Actions: the bar chart has one bar per pack with something open (the packs of Mgg_Action, at least apps, groups, rooms, sites) and the sums are the cards' (@($d | ForEach-Object { $_.Pack }) -join ',' -eq $openPacks -and @('apps','groups','rooms','sites' | Where-Object { $openPacks -split ',' -notcontains $_ }).Count -eq 0 -and ((@($d | ForEach-Object { [int]$_.High + [int]$_.Medium + [int]$_.Low }) | Measure-Object -Sum).Sum -eq $tot))
    $d = PanelAt $A 'Actions' 'full' 'default' @{} @{ pack = 'groups' }
    Check 'D4 Actions: with the pack groups chosen only its actions are listed, all of them' ($d.Count -eq (QOn $stores.full "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'groups'")[0].N -and @($d | Select-Object -ExpandProperty Pack -Unique).Count -eq 1 -and $d[0].Pack -eq 'groups')
    $d = PanelAt $A 'Actions' 'full' 'default' @{} @{ priority = 'High' }
    Check 'D4 Actions: with priority High chosen only high ones are listed' ($d.Count -eq (QOn $stores.full 'SELECT COUNT(*) AS N FROM Mgg_Action WHERE Priority = 1')[0].N -and @($d | Where-Object { $_.Priority -ne 'High' }).Count -eq 0)
    $d = PanelAt $A 'Actions' 'full' 'default' @{} @{ pack = @('groups', 'sites'); priority = @('High', 'Medium') }
    Check 'D4 Actions: two packs and two priorities chosen: the rows are those of both packs with priority 1 or 2' ($d.Count -eq (QOn $stores.full "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack IN ('groups', 'sites') AND Priority IN (1, 2)")[0].N)
    $d = PanelAt $A 'Actions' 'full' 'default' @{ text = 'zzzz' }
    Check 'D4 Actions: a text that matches nothing: the table says no action matches the filters' ($d.Count -eq 1 -and $d[0].Priority -eq 'No action matches the filters')
    $d = PanelAt $A 'Actions' 'syn' 'default' @{ text = 'FIRST THING' }
    Check 'D4 Actions: the text matches the name without regard to case (demo: First thing)' ($d.Count -eq 1 -and $d[0].Object -eq 'First thing' -and $d[0].Priority -eq 'High' -and $d[0].Pack -eq 'demo' -and $d[0].Rule -eq 'A1')
    $d = PanelAt $A 'Actions' 'syn'
    Check 'D4 Actions on the synthetic store: 4 rows, the high one first, then medium, then the two low in rule order' ($d.Count -eq 4 -and $d[0].Rule -eq 'A1' -and $d[1].Rule -eq 'B1' -and $d[2].Rule -eq 'C1' -and $d[3].Rule -eq 'C2')
    $d = PanelAt $A 'Actions' 'none'
    Check 'D4 Actions on the empty store: the table says no pack with an action list is installed' ($d.Count -eq 1 -and $d[0].Priority -like 'No pack that offers an action list*')

    $C = 'home-collection.json'
    Check 'D4 Collection: late 1, failing 1, never loaded 1 + the declared feeds nobody registered, feeds with items to look at 1, kept results to look at 3' ((First (PanelAt $C 'Late feeds')) -eq 1 -and (First (PanelAt $C 'Failing feeds')) -eq 1 -and (First (PanelAt $C 'Never loaded')) -eq (1 + $dcl) -and (First (PanelAt $C 'Feeds with items to look at')) -eq 1 -and (First (PanelAt $C 'Kept results to check')) -eq 3)
    $enabled = (QOn $stores.full 'SELECT COUNT(*) AS N FROM Feed WHERE Enabled = 1')[0].N
    Check 'D4 Collection: fresh feeds = switched-on feeds minus the three that are not' ((First (PanelAt $C 'Fresh feeds')) -eq $enabled - 3)
    $d = PanelAt $C 'Feeds (sweep feeds: rows of the last complete load)'
    Check 'D4 Collection: the Feeds table lists every feed (including the switched-off one, last, and the declared feeds nobody registered), the failing one first, and the visit feed with its numbers' ($d.Count -eq ((QOn $stores.full 'SELECT COUNT(*) AS N FROM Feed')[0].N + $dcl) -and $d[0].State -eq 'Failing' -and $d[-1].State -eq 'Off' -and @($d | Where-Object { $_.Feed -eq 'demo-visit' -and $_.Total -eq 9 -and $_.Collected -eq 4 -and $_.'Known reason' -eq 3 -and $_.'Needs a look' -eq 2 }).Count -eq 1) ($d | Select-Object -First 2 | ConvertTo-Json -Compress)
    $d = PanelAt $C 'Feeds (sweep feeds: rows of the last complete load)' 'full' 'default' @{ feed = 'DEMO-' }
    Check 'D4 Collection: "Feed contains" narrows the list without regard to case (demo-never, demo-visit)' ($d.Count -eq 2)
    $d = PanelAt $C 'Items collected, explained and missing'
    Check 'D4 Collection: the bar chart starts with the feed that needs a look (demo-visit 4, 3, 2)' ($d[0].Feed -eq 'demo-visit' -and $d[0].Collected -eq 4 -and $d[0].'Missing, reason known' -eq 3 -and $d[0].'Missing, needs a look' -eq 2)
    $d = PanelAt $C 'Kept results to look at'
    Check 'D4 Collection: kept results to look at: failed, never built, stale, in that order' ($d.Count -eq 3 -and $d[0].State -eq 'Failed' -and $d[0].'Kept result' -eq 'Group_Counter' -and $d[1].State -eq 'Never built' -and $d[2].State -eq 'Stale')
    $d = PanelAt $C 'Action lists the engine did not join'
    Check 'D4 Collection: on the all-packs store every pack view was joined' ($d.Count -eq 1 -and $d[0].List -eq 'Every pack view was joined')
    $d = PanelAt $C 'Action lists the engine did not join' 'syn'
    Check 'D4 Collection: on the synthetic store the three skipped views are listed with the reason' ($d.Count -eq 3 -and ($d | ForEach-Object { $_.View }) -join ',' -eq 'Bad_Action,Broken_Action,Odd_Ownership' -and @($d | Where-Object { -not $_.Reason }).Count -eq 0)
    Check 'D4 Collection on the empty store: nothing is claimed (fresh 0, late 0), the sentence says no feed is registered' ((First (PanelAt $C 'Fresh feeds' 'none')) -eq 0 -and (First (PanelAt $C 'In one sentence' 'none')) -eq 'No feed is registered yet.')

    $P = 'home-people.json'
    Check 'D4 People on the synthetic store: 2 leavers, 1 of them owning something alone, 5 people, 1 pack with owner data' ((First (PanelAt $P 'Leavers who still own something' 'syn')) -eq 2 -and (First (PanelAt $P 'Leavers owning something alone' 'syn')) -eq 1 -and (First (PanelAt $P 'People who own something' 'syn')) -eq 5 -and (First (PanelAt $P 'Packs with owner data' 'syn')) -eq 1)
    $d = PanelAt $P 'Leavers' 'syn'
    Check 'D4 People: the leaver list: Bo (Disabled, 1 alone, 2 owned) first, then Cy (Gone)' ($d.Count -eq 2 -and $d[0].Person -eq 'Bo Contoso' -and $d[0].State -eq 'Disabled' -and $d[0].'Owned alone' -eq 1 -and $d[0].Owned -eq 2 -and $d[1].Person -eq 'Cy Contoso' -and $d[1].State -eq 'Gone')
    $ana = @{ who = 'Ana Contoso' }
    Check 'D4 People: Ana Contoso is found by name: Active, owns 3, 1 alone' ((First (PanelAt $P 'Person' 'syn' 'default' $ana)) -eq 'Ana Contoso' -and (First (PanelAt $P 'State' 'syn' 'default' $ana)) -eq 'Active' -and (First (PanelAt $P 'Objects owned' 'syn' 'default' $ana)) -eq 3 -and (First (PanelAt $P 'Owned alone' 'syn' 'default' $ana)) -eq 1)
    Check 'D4 People: she is found by key too, in any case' ((First (PanelAt $P 'Objects owned' 'syn' 'default' @{ who = 'P-ANA' })) -eq 3)
    $d = PanelAt $P 'What this person owns' 'syn' 'default' $ana
    Check 'D4 People: what Ana owns: 3 objects, the one she owns alone first (Alone), then two shared' ($d.Count -eq 3 -and $d[0].Owned -eq 'Alone' -and $d[0].Object -eq 'Object one' -and $d[1].Owned -eq 'Shared' -and $d[2].Owned -eq 'Shared' -and $d[0].Owners -eq 1)
    $d = PanelAt $P 'Owned by pack' 'syn' 'default' $ana
    Check 'D4 People: owned by pack: demo Thing, 1 alone and 2 shared' ($d.Count -eq 1 -and $d[0].Owned -eq 'demo: Thing' -and $d[0].Alone -eq 1 -and $d[0].Shared -eq 2)
    $d = PanelAt $P 'Matching people' 'syn' 'default' @{ who = 'contoso' }
    Check 'D4 People: the text "contoso" matches all five people, the ones who own most first (Ana 3)' ($d.Count -eq 5 -and $d[0].Person -eq 'Ana Contoso')
    Check 'D4 People: with several matches the Person card says so and the table points to the list' ((First (PanelAt $P 'Person' 'syn' 'default' @{ who = 'contoso' })) -eq 'Several match' -and (PanelAt $P 'What this person owns' 'syn' 'default' @{ who = 'contoso' })[0].Owned -like 'Several people match*')
    Check 'D4 People: a text that matches nobody: the Person card says No match, the table says nobody matches' ((First (PanelAt $P 'Person' 'syn' 'default' @{ who = 'zzzz' })) -eq "no match for 'zzzz'" -and (PanelAt $P 'What this person owns' 'syn' 'default' @{ who = 'zzzz' })[0].Owned -like 'Nobody who owns something matches*')
    Check 'D4 People: nothing chosen: Choose a person' ((First (PanelAt $P 'Person' 'syn')) -eq 'Choose a person' -and (PanelAt $P 'What this person owns' 'syn')[0].Owned -like 'Choose a person*' -and (PanelAt $P 'Matching people' 'syn')[0].Person -like 'Type a name*')
    Check 'D4 People: a text with quotes is a text, not SQL' ((PanelAt $P 'Matching people' 'syn' 'default' @{ who = $inj }).Count -eq 1)
    $d = PanelAt $P 'Leavers' 'none'
    Check 'D4 People on the empty store: the leaver table says no pack that offers owner data is installed; packs with owner data 0' ($d.Count -eq 1 -and $d[0].Person -like 'No pack that offers owner data*' -and (First (PanelAt $P 'Packs with owner data' 'none')) -eq 0)
    $d = PanelAt $P 'Leavers'
    Check 'D4 People on the all-packs store: at least the disabled owner of Finance Admins is a leaver, and the leavers who own something alone come first' ($d.Count -ge 1 -and @($d | Where-Object { $_.State -eq 'Disabled' }).Count -ge 1 -and [int]$d[0].'Owned alone' -ge [int]$d[-1].'Owned alone')

    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-HomeDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
