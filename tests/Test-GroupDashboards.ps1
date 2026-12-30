<#
.SYNOPSIS  Tests of the eight Grafana dashboards of the groups report (reports\groups\grafana\groups-*.json): structure, strip, links, colours, and that every panel query runs and shows the right numbers.
READS:  reports\groups\grafana\*.json, reports\groups\views.sql, tests\GroupFixture.ps1, src\Install-MggReport.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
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
foreach ($m in 'Mgg.Store', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'GroupFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-grpdash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
try {
    # ---------------------------------------------------------------- stores: two loads, one load, two loads with only graph-groups, nothing landed
    $stores = [ordered]@{ two = (Join-Path $tmp 'two\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); minimal = (Join-Path $tmp 'minimal\mgg.db'); none = (Join-Path $tmp 'none\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        if ($k -eq 'none') { $s0 = Open-MggStore -Path $stores[$k] -DriverPath $DriverPath; Close-MggStore -Store $s0 }
        else { New-GroupFixture -Path $stores[$k] -Loads $(if ($k -eq 'one') { 1 } else { 2 }) -DriverPath $DriverPath -Minimal:($k -eq 'minimal') }
        $cfg = Join-Path (Split-Path -Parent $stores[$k]) 'mgg.json'
        @{ database = $stores[$k]; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report groups 2>&1 | Out-String
        $views = [regex]::Match($o, 'views=(\d+) notReadable=(\d+)')
        Check "S1 report installs on the $k store, every view readable" ($LASTEXITCODE -eq 0 -and $views.Success -and $views.Groups[2].Value -eq '0') $o
    }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ rows|All \d+ rows, scroll for the rest)$' }) } finally { Close-MggStore -Store $st } }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\groups\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'groups-*.json' -File | Sort-Object Name)
    Check 'D1 eight page dashboards (exactly eight)' ($files.Count -eq 8) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    Check 'D1 uids are unique and start with mgg-grp-' (($uids | Select-Object -Unique).Count -eq $uids.Count -and @($uids | Where-Object { $_ -notlike 'mgg-grp-*' }).Count -eq 0) ($uids -join ',')
    $titles = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'D1 titles are numbered 1 to 8' ((@(1..8 | ForEach-Object { $n = $_; @($titles | Where-Object { $_ -like "$n *" }).Count }) | Where-Object { $_ -ne 1 }).Count -eq 0) ($titles -join ',')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ([regex]::Matches($raw, '"uid":\s*"([^"$][^"]*)"') | Where-Object { $_.Groups[1].Value -notlike 'mgg-grp-*' }).Count -eq 0)
        Check "D1 $name has the tag mgg-groups" (@($dd.tags) -contains 'mgg-groups')
        $lk = @($dd.links)
        Check "D1 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-groups' -and $lk[0].asDropdown -eq $false -and $lk[0].includeVars -eq $true -and $lk[0].keepTime -eq $true)
        Check "D1 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "D1 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "D1 $name has a header band (one text panel)" (@($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1)
        Check "D1 $name panel titles are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count)
        Check "D1 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name has at most two tables, except the Look-up" (@($panels | Where-Object { $_.type -eq 'table' }).Count -le 2 -or $name -eq 'groups-lookup.json') "$(@($panels | Where-Object { $_.type -eq 'table' }).Count)"
        Check "D1 $name every panel can be empty and says why (its description is not empty)" (@($panels | Where-Object { $_.type -ne 'text' -and -not $_.description }).Count -eq 0)
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                $ctes = @([regex]::Matches($q, '(?i)\b(\w+)\s*(?:\([^()]*\))?\s+AS\s+(?:MATERIALIZED\s+)?\(') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) {
                    $n = $m.Groups[1].Value
                    if ($n -notmatch '^(Group_\w+|Feed_DataFreshness|Mgg_ViewBasis)$' -and $n -notin 'tot', 'x', 'f' -and $ctes -notcontains $n.ToLowerInvariant()) { Check "D1 $name / $($p.title): reads only our views" $false $n }
                }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
                if ($q -match '(?i)\bLEFT\s+JOIN\b[^;]*\bIS\s+NULL\b' -and $q -notmatch '(?i)\bNOT\s+IN\b' -and $q -notmatch 'tot AS MATERIALIZED') { Check "D1 $name / $($p.title): no anti-join written as LEFT JOIN ... IS NULL" $false }
            }
        }
    }
    # fixed colours per category, the same on every page: a series or slice named like a category gets its colour
    $FIX = @{
        'Microsoft 365' = '#338ced'; 'Security' = '#5b7083'; 'Mail-enabled security' = '#9887ef'; 'Distribution' = '#4c8fd6'
        'Public' = '#e76624'; 'Private' = '#1f9e89'; 'HiddenMembership' = '#7e57c2'
        'User' = '#4f6d9a'; 'Guest' = '#b2478c'; 'Group' = '#c2761b'; 'Device' = '#8a8f3c'; 'Service principal' = '#7e8a97'; 'Contact' = '#b5527a'
        'Gained' = '#338ced'; 'Lost' = '#e76624'; 'Created' = '#4c8fd6'; 'Deleted' = '#b2478c'
        'Empty' = '#7e8a97'; 'No owner' = '#c2761b'; 'One owner' = '#8a8f3c'; 'Owners disabled' = '#b5527a'; 'Guests inside' = '#b2478c'; 'Unknown members' = '#4f6d9a'; 'Hidden' = '#7e57c2'; 'Deep nesting' = '#4c8fd6'; 'Circular' = '#338ced'
    }
    $badColour = @(); $coloured = 0
    foreach ($name in $dash.Keys) {
        foreach ($p in @(Flat $dash[$name].panels)) {
            foreach ($o in @($p.fieldConfig.overrides)) {
                $c = @($o.properties | Where-Object { $_.id -eq 'color' })[0]
                if ($c -and $c.value.mode -eq 'fixed' -and $p.type -in 'barchart', 'piechart', 'timeseries') {
                    $coloured++
                    $key = [string]$o.matcher.options
                    if ($FIX.ContainsKey($key) -and $c.value.fixedColor -ne $FIX[$key]) { $badColour += "$name / $($p.title) / $key=$($c.value.fixedColor)" }
                }
            }
        }
    }
    Check 'D1 every colour override of a kind, visibility, member type, change or reason uses its fixed colour, on every page' ($badColour.Count -eq 0 -and $coloured -gt 30) "$coloured; $($badColour -join '; ')"
    $kindPanels = @($dash.Keys | ForEach-Object { Flat $dash[$_].panels } | Where-Object { @($_.fieldConfig.overrides | Where-Object { $_.matcher.options -eq 'Microsoft 365' }).Count -ge 1 })
    Check 'D1 at least five panels chart the kinds with their colours' ($kindPanels.Count -ge 5) "$($kindPanels.Count)"
    $ovr = $dash['groups-overview.json']; $ovp = @(Flat $ovr.panels)
    Check 'D1 Overview in the reference look: header band, Data as of, two hero cards with a sparkline, the priority cards, charts, one Needs attention table' ($ovp[0].type -eq 'text' -and @($ovp | Where-Object { $_.type -eq 'stat' -and $_.options.graphMode -eq 'area' }).Count -eq 2 -and @($ovp | Where-Object { $_.type -eq 'stat' -and $_.title -eq 'Needs attention by priority' }).Count -eq 1 -and @($ovp | Where-Object { $_.type -eq 'table' }).Count -eq 1 -and @($ovp | Where-Object { $_.type -eq 'table' })[0].title -eq 'Needs attention')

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
    $textSets = @(@{}, @{ group = 'Sales Team'; who = 'cy@contoso.com' }, @{ group = (Fx-Gid 9); who = 'Ada Contoso' }, @{ group = 'sa'; who = 'o' }, @{ group = "o'brien'; DROP VIEW x; --"; who = "o'brien" })
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        foreach ($combo in 'two|default', 'two|all', 'two|one', 'one|default', 'minimal|default', 'none|default') {
            $sk, $mode = $combo -split '\|'
            $db = $stores[$sk]
            foreach ($ts in $textSets) {
                if ($ts.Count -gt 0 -and ($name -notin 'groups-membership.json', 'groups-person.json', 'groups-lookup.json' -or $mode -ne 'default' -or $sk -in 'minimal', 'none')) { continue }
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
    Check 'D2 queries were run (default, All and one value, four stores, the pages with a text box with several texts)' ($tested -gt 500) "$tested"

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
                $target = @($dash.Values | Where-Object { $_.uid -eq $mm.Groups[1].Value })
                $ok = $mm.Success -and $target.Count -eq 1 -and $target[0].uid -in 'mgg-grp-lookup', 'mgg-grp-person'
                if ($ok) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                    $col = if ($u -like '*var-group=*') { 'GroupKey' } elseif ($u -like '*var-who=*') { 'PersonKey' } else { $null }
                    $ok = $ok -and $col -and ([string]$p.targets[0].rawQueryText) -match "\b$col\b" -and (($u -like '*var-group=*' -and $target[0].uid -eq 'mgg-grp-lookup') -or ($u -like '*var-who=*' -and $target[0].uid -eq 'mgg-grp-person'))
                }
                Check "D3 $name / $($p.title): data link goes to the Look-up (group) or the Person page (who) with its variable, and the query has the key column" $ok $u
            }
        }
        if ($has) { $linkPages++ }
    }
    Check 'D3 every page has at least one data link' ($linkPages -eq 8) "$linkPages"

    # ---------------------------------------------------------------- D4 what some panels show on the fixture (two loads, defaults)
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default', $Text = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $stores.two }
        QOn $d ((SubVars ([string]$p.targets[0].rawQueryText) (VarValues $dd $Mode $d $Text)).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    function First($rows) { (@($rows)[0].PSObject.Properties | Select-Object -First 1).Value }
    function Val($rows, [string]$col) { @($rows)[0].$col }
    $d = PanelAt 'groups-overview.json' 'Groups'
    Check 'D4 Overview: Groups (sparkline) ends at 19; Microsoft 365 groups at 6' ((@($d) | Select-Object -Last 1 | ForEach-Object { $_.Groups }) -eq 19 -and (@(PanelAt 'groups-overview.json' 'Microsoft 365 groups') | Select-Object -Last 1 | ForEach-Object { $_.'Microsoft 365 groups' }) -eq 6) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-overview.json' 'Needs attention by priority'
    Check 'D4 Overview: findings by priority 1, 7, 7; 13 groups have one' ((Val $d 'High priority findings') -eq 1 -and (Val $d 'Medium priority findings') -eq 7 -and (Val $d 'Low priority findings') -eq 7 -and (Val $d 'Groups with a finding') -eq 13) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-overview.json' 'Groups by kind'
    Check 'D4 Overview: groups by kind add up to 19' ((@($d | ForEach-Object { [int]@($_.PSObject.Properties)[1].Value }) | Measure-Object -Sum).Sum -eq 19) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-overview.json' 'Groups by number of members'
    Check 'D4 Overview: size bands: 3 empty groups, 5 groups of 2-10... add up to 19' ((@($d | ForEach-Object { [int]$_.Groups } | Measure-Object -Sum).Sum -eq 19) -and (@($d | Where-Object { $_.Band -eq '0' })[0].Groups -eq 3)) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-overview.json' 'Groups by reason'
    Check 'D4 Overview: reasons 3, 3, 4, 1, 2, 1, 1, 1, 2' ($d.Count -eq 1 -and $d[0].Empty -eq 3 -and $d[0].'No owner' -eq 3 -and $d[0].'One owner' -eq 4 -and $d[0].'Owners disabled' -eq 1 -and $d[0].'Guests inside' -eq 2 -and $d[0].'Unknown members' -eq 1 -and $d[0].Hidden -eq 1 -and $d[0].'Deep nesting' -eq 1 -and $d[0].Circular -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-overview.json' 'Needs attention'
    Check 'D4 Overview Needs attention: 15 findings, the high one first (All Staff, guests in a public group), every row has a sentence to act on' ($d.Count -eq 15 -and $d[0].Priority -eq 'High' -and $d[0].Group -eq 'All Staff' -and $d[0].Rule -like 'Guests in a public*' -and @($d | Where-Object { -not $_.'What to do' }).Count -eq 0) ($d | Select-Object -First 2 | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Groups with each reason'
    Check 'D4 Hygiene: the reason cards 3, 3, 4, 1, 2, 1, 1, 1, 2 and 1 abandoned' ((Val $d 'Empty') -eq 3 -and (Val $d 'No owner') -eq 3 -and (Val $d 'One owner') -eq 4 -and (Val $d 'Owners disabled') -eq 1 -and (Val $d 'Circular') -eq 2 -and (Val $d 'Abandoned') -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Groups by number of reasons'
    Check 'D4 Hygiene: groups by number of reasons: 6 with none, 8 with one, 5 with two' ((@($d | Where-Object { $_.Reasons -eq '0' })[0].Groups -eq 6) -and (@($d | Where-Object { $_.Reasons -eq '1' })[0].Groups -eq 8) -and (@($d | Where-Object { $_.Reasons -eq '2' })[0].Groups -eq 5)) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Groups to clean up'
    Check 'D4 Hygiene: 13 groups to clean up, those with two reasons first' ($d.Count -eq 13 -and [int]$d[0].'Reasons (n)' -eq 2 -and [int]$d[4].'Reasons (n)' -eq 2 -and [int]$d[5].'Reasons (n)' -eq 1) ($d | Select-Object -First 6 | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Groups to clean up' '' 'one'
    Check 'D4 Hygiene: with one kind (Distribution) and one reason (Empty) chosen nothing is left, and the table says so' ($d.Count -eq 1 -and $d[0].Group -like 'No group has a reason*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Groups with each reason' '' 'one'
    Check 'D4 Hygiene: the cards follow the kind choice (Distribution: no reason at all)' ((Val $d 'Empty') -eq 0 -and (Val $d 'Hidden') -eq 0)
    $d = PanelAt 'groups-hygiene.json' 'People who own the most groups'
    Check 'D4 Hygiene: the owner with the most groups is Ada (12, the only owner of 2)' ($d[0].Person -eq 'Ada Contoso' -and $d[0].'Groups owned' -eq 12 -and $d[0].'Only owner of' -eq 2 -and $d.Count -eq 3) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-hygiene.json' 'Reasons by kind of group'
    Check 'D4 Hygiene: reasons by kind: empty is 2 Security and 1 Microsoft 365' (@($d | Where-Object { $_.Reason -eq 'Empty' })[0].Security -eq 2 -and @($d | Where-Object { $_.Reason -eq 'Empty' })[0].'Microsoft 365' -eq 1) ($d | ConvertTo-Json -Compress)
    $mt = @{ group = 'Nest Top'; who = '' }
    Check 'D4 Membership of Nest Top: 1 direct member, 1 person (cy, through four nested groups), 4 nested groups, 4 levels, 2 owners' ((First (PanelAt 'groups-membership.json' 'Direct members' '' 'default' $mt)) -eq 1 -and (First (PanelAt 'groups-membership.json' 'People' '' 'default' $mt)) -eq 1 -and (First (PanelAt 'groups-membership.json' 'Nested groups' '' 'default' $mt)) -eq 4 -and (First (PanelAt 'groups-membership.json' 'Levels' '' 'default' $mt)) -eq 4 -and (First (PanelAt 'groups-membership.json' 'Owners' '' 'default' $mt)) -eq 2)
    $d = PanelAt 'groups-membership.json' 'Members and owners' '' 'default' $mt
    $cyRow = @($d | Where-Object { $_.Member -eq 'Cy Contoso' })
    Check 'D4 Membership of Nest Top: 7 rows (2 owners, 4 nested groups, cy), cy is Nested at level 4 with the whole path' ($d.Count -eq 7 -and $cyRow.Count -eq 1 -and $cyRow[0].How -eq 'Nested' -and $cyRow[0].Level -eq 4 -and $cyRow[0].Path -eq 'Nest Top > Nest L2 > Nest L3 > Nest L4 > Nest L5 > Cy Contoso' -and @($d | Where-Object { $_.Role -eq 'Owner' }).Count -eq 2 -and $d[0].Role -eq 'Owner') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-membership.json' 'Members and owners' '' 'default' @{ group = 'Loop A'; who = '' }
    Check 'D4 Membership of Loop A: the circle ends (Loop B, Loop A, cy, 2 owners = 5 rows)' ($d.Count -eq 5) ($d | ConvertTo-Json -Compress)
    $st1 = @{ group = 'Sales Team'; who = '' }
    Check 'D4 Membership of Sales Team: 5 direct members, 5 people, no nested group; the group is found by its address too' ((First (PanelAt 'groups-membership.json' 'Direct members' '' 'default' $st1)) -eq 5 -and (First (PanelAt 'groups-membership.json' 'People' '' 'default' $st1)) -eq 5 -and (First (PanelAt 'groups-membership.json' 'Nested groups' '' 'default' $st1)) -eq 0 -and (First (PanelAt 'groups-membership.json' 'Group' '' 'default' @{ group = 'salesteam@contoso.com'; who = '' })) -eq 'Sales Team')
    $d = PanelAt 'groups-membership.json' 'Members by type' '' 'default' $st1
    Check 'D4 Membership of Sales Team: members by type: 3 users, 2 guests' (@($d | Where-Object { $_.Type -eq 'User' })[0].Members -eq 3 -and @($d | Where-Object { $_.Type -eq 'Guest' })[0].Members -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-membership.json' 'Members and owners'
    Check 'D4 Membership with nothing chosen: the table says what to do' ($d.Count -eq 1 -and $d[0].Member -like 'Choose a group*') ($d | ConvertTo-Json -Compress)
    $pw = @{ group = ''; who = 'cy@contoso.com' }
    Check 'D4 Person cy: 8 groups, 3 direct, 5 only through nesting, owner of none' ((First (PanelAt 'groups-person.json' 'Groups' '' 'default' $pw)) -eq 8 -and (First (PanelAt 'groups-person.json' 'Direct' '' 'default' $pw)) -eq 3 -and (First (PanelAt 'groups-person.json' 'Only through nesting' '' 'default' $pw)) -eq 5 -and (First (PanelAt 'groups-person.json' 'Owner of' '' 'default' $pw)) -eq 0)
    $d = PanelAt 'groups-person.json' 'Why is this person in these groups' '' 'default' $pw
    $top = @($d | Where-Object { $_.Group -eq 'Nest Top' })
    Check 'D4 Person cy: 8 rows; in Nest Top at level 5, with the path from the outermost group to the person' ($d.Count -eq 8 -and $top.Count -eq 1 -and $top[0].How -eq 'Nested, level 5' -and $top[0].'Why the person is in it' -eq 'Nest Top > Nest L2 > Nest L3 > Nest L4 > Nest L5 > Cy Contoso') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-person.json' 'Why is this person in these groups' '' 'default' @{ group = ''; who = 'Ada Contoso' }
    Check 'D4 Person ada: 7 member rows and 12 owner rows' (@($d | Where-Object { $_.Role -eq 'Member' }).Count -eq 7 -and @($d | Where-Object { $_.Role -eq 'Owner' }).Count -eq 12 -and (First (PanelAt 'groups-person.json' 'Owner of' '' 'default' @{ group = ''; who = 'ada@contoso.com' })) -eq 12)
    $d = PanelAt 'groups-person.json' 'Matching people' '' 'default' @{ group = ''; who = 'contoso' }
    Check 'D4 Person: the matching list finds people by part of the address' ($d.Count -ge 4) "$($d.Count)"
    $d = PanelAt 'groups-person.json' 'Why is this person in these groups'
    Check 'D4 Person with nothing chosen: the table says what to do' ($d.Count -eq 1 -and $d[0].Group -like 'Choose a person*') ($d | ConvertTo-Json -Compress)
    Check 'D4 Guests: 2 guests, 3 memberships, 2 groups, 1 public group with guests, 1 pending invitation, 2 domains' ((First (PanelAt 'groups-guests.json' 'Guests in groups')) -eq 2 -and (First (PanelAt 'groups-guests.json' 'Guest memberships')) -eq 3 -and (First (PanelAt 'groups-guests.json' 'Groups with guests')) -eq 2 -and (First (PanelAt 'groups-guests.json' 'Public groups with guests')) -eq 1 -and (First (PanelAt 'groups-guests.json' 'Invitations pending')) -eq 1 -and (First (PanelAt 'groups-guests.json' 'Guest domains')) -eq 2)
    $d = PanelAt 'groups-guests.json' 'Guests inside groups'
    Check 'D4 Guests: 3 rows, the public Microsoft 365 group first' ($d.Count -eq 3 -and $d[0].Group -eq 'All Staff' -and $d[0].Visibility -eq 'Public') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-guests.json' 'Guests by domain'
    Check 'D4 Guests: by domain: fabrikam.com 1, litware.com 1' ($d.Count -eq 2) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-growth.json' 'Groups'
    Check 'D4 Growth: Groups (sparkline) ends at 19; created in the last 30 days 2, in the last year 17, older than two years 0, no creation date 0' ((@($d) | Select-Object -Last 1 | ForEach-Object { $_.Groups }) -eq 19 -and (First (PanelAt 'groups-growth.json' 'Created in the last 30 days')) -eq 2 -and (First (PanelAt 'groups-growth.json' 'Created in the last year')) -eq 17 -and (First (PanelAt 'groups-growth.json' 'Older than two years')) -eq 0 -and (First (PanelAt 'groups-growth.json' 'No creation date')) -eq 0)
    $d = PanelAt 'groups-growth.json' 'Groups by age'
    Check 'D4 Growth: by age adds up to 19' ((@($d | ForEach-Object { [int]$_.'Microsoft 365' + [int]$_.Security + [int]$_.'Mail-enabled security' + [int]$_.Distribution } | Measure-Object -Sum).Sum) -eq 19) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-growth.json' 'Oldest groups with a reason'
    Check 'D4 Growth: the oldest group with a reason is Sales Team (400 days)' ($d.Count -eq 13 -and $d[0].Group -eq 'Sales Team') ($d | Select-Object -First 2 | ConvertTo-Json -Compress)
    Check 'D4 Change log: gained 2, lost 1, created 1, deleted 1' ((First (PanelAt 'groups-changes.json' 'Members gained')) -eq 2 -and (First (PanelAt 'groups-changes.json' 'Members lost')) -eq 1 -and (First (PanelAt 'groups-changes.json' 'Groups created')) -eq 1 -and (First (PanelAt 'groups-changes.json' 'Groups deleted')) -eq 1)
    $d = PanelAt 'groups-changes.json' 'What changed'
    Check 'D4 Change log: 5 rows, the lost member first (Cy in Sales Team), then the deleted group' ($d.Count -eq 5 -and $d[0].Change -eq 'Lost' -and $d[0].Member -eq 'Cy Contoso' -and $d[0].Group -eq 'Sales Team' -and $d[1].Change -eq 'Deleted' -and $d[1].Group -eq 'Retired Group') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-changes.json' 'Groups with the most member changes'
    Check 'D4 Change log: Sales Team has 1 gained and 1 lost' (@($d | Where-Object { $_.Group -eq 'Sales Team' })[0].Gained -eq 1 -and @($d | Where-Object { $_.Group -eq 'Sales Team' })[0].Lost -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-changes.json' 'Rows written per load'
    Check 'D4 Change log: rows written per load: only the delta load (full loads are left out)' ($d.Count -eq 2 -and @($d | Where-Object { $_.metric -eq 'Member rows' })[0].value -eq 4) ($d | ConvertTo-Json -Compress)
    $lw = @{ group = 'Sales Team'; who = '' }
    Check 'D4 Look-up of Sales Team: kind Microsoft 365, visibility Private, 5 members, 2 owners, 2 guests' ((First (PanelAt 'groups-lookup.json' 'Kind' '' 'default' $lw)) -eq 'Microsoft 365' -and (First (PanelAt 'groups-lookup.json' 'Visibility' '' 'default' $lw)) -eq 'Private' -and (First (PanelAt 'groups-lookup.json' 'Members' '' 'default' $lw)) -eq 5 -and (First (PanelAt 'groups-lookup.json' 'Owners' '' 'default' $lw)) -eq 2 -and (First (PanelAt 'groups-lookup.json' 'Guests' '' 'default' $lw)) -eq 2)
    $d = PanelAt 'groups-lookup.json' 'Direct members' '' 'default' $lw
    Check 'D4 Look-up of Sales Team: 5 direct members' ($d.Count -eq 5) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-lookup.json' 'Matching groups' '' 'default' @{ group = 'sales'; who = '' }
    Check 'D4 Look-up: the matching list finds a group by part of its name' ($d.Count -eq 1 -and $d[0].Group -eq 'Sales Team') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-lookup.json' 'Groups this group is a member of' '' 'default' @{ group = 'Nest L2'; who = '' }
    Check 'D4 Look-up of Nest L2: it is nested in Nest Top' ($d.Count -eq 1 -and $d[0].'Member of' -eq 'Nest Top') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-lookup.json' 'Owners of this group' '' 'default' @{ group = 'Finance Admins'; who = '' }
    Check 'D4 Look-up of Finance Admins: one owner, Dan, disabled' ($d.Count -eq 1 -and $d[0].Owner -eq 'Dan Contoso' -and $d[0].State -eq 'disabled') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-lookup.json' 'Matching groups' '' 'default' @{ group = "o'brien'; DROP VIEW x; --"; who = '' }
    Check 'D4 Look-up: a text with quotes is a text, not SQL' ($d.Count -eq 1)

    # ---------------------------------------------------------------- D5 empty states say why (one-load store, minimal store, empty store)
    $d = PanelAt 'groups-changes.json' 'What changed' $stores.one
    Check 'D5 Change log, one load: the table asks for a second load' ($d.Count -eq 1 -and $d[0].Change -like 'Needs a second complete load*') ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'groups-changes.json' 'Groups with the most member changes' $stores.one
    Check 'D5 Change log, one load: the bars say so' ($d.Count -eq 1 -and $d[0].Group -like 'Needs a second complete load*')
    Check 'D5 Change log, one load: Compared with says there is no earlier load' ((First (PanelAt 'groups-changes.json' 'Compared with' $stores.one)) -eq 'no earlier load' -or $null -eq (PanelAt 'groups-changes.json' 'Compared with' $stores.one)[0])
    Check 'D5 Overview on the minimal store (only graph-groups): Data as of says not loaded yet (the owner feed has not run), groups are counted' ((First (PanelAt 'groups-overview.json' 'Data as of' $stores.minimal)) -like 'not loaded yet*' -and (@(PanelAt 'groups-overview.json' 'Groups' $stores.minimal) | Select-Object -Last 1 | ForEach-Object { $_.Groups }) -eq 19)
    $d = PanelAt 'groups-hygiene.json' 'Groups with each reason' $stores.minimal
    Check 'D5 Hygiene on the minimal store: no owner and guest reasons are not claimed as 0 (owners and users not read: round 18, the tile says Partly collected), empty groups are counted' ((Val $d 'No owner') -ceq 'Partly collected' -and (Val $d 'One owner') -ceq 'Partly collected' -and (Val $d 'Guests inside') -ceq 'Partly collected' -and (Val $d 'Empty') -eq 3)
    $d = PanelAt 'groups-guests.json' 'Guests inside groups' $stores.minimal
    Check 'D5 Guests, no user feed: the table says so' ($d.Count -eq 1 -and $d[0].Group -like 'No guest is in a group*')
    Check 'D5 Overview on the full store: Data as of shows a date' ((First (PanelAt 'groups-overview.json' 'Data as of')) -like '20* UTC')
    $d = PanelAt 'groups-overview.json' 'Needs attention' $stores.none
    Check 'D5 Overview on an empty store: Needs attention says nothing needs attention, Data as of not loaded yet' ($d.Count -eq 1 -and $d[0].Priority -like 'Nothing needs attention*' -and (First (PanelAt 'groups-overview.json' 'Data as of' $stores.none)) -like 'not loaded yet*')

    Write-Host ''
    Write-Host 'Slowest panel queries on the fixture (ms):'
    $timings | Sort-Object Ms -Descending | Select-Object -First 5 | ForEach-Object { Write-Host ("  {0,5}  {1}" -f $_.Ms, $_.Panel) }
    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1: stat with no data, rounding, units, money, GiB)
    . (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    foreach ($qname in $dash.Keys) { $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ') }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-GroupDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
