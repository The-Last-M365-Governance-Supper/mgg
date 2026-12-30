<#
.SYNOPSIS  Tests of the two Grafana dashboards of the Copilot pack (reports\copilot\grafana\copilot-*.json): structure, strip, links, colours, the rules every dashboard keeps, that every panel query runs
           (default, All and one value of every filter, on a full store, a store with seats and no report, and an empty one) and that the panels show the sentences and figures of the views.
READS:  reports\copilot\grafana\*.json, tests\CopilotFixture.ps1, tools\lib\DashboardRules.ps1, tools\lib\GrafanaInterpolation.ps1, src\Install-MggReport.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Nothing is rendered in Grafana: this checks the JSON and runs the queries on fixture stores (invented contoso.example data).
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
. (Join-Path $PSScriptRoot 'CopilotFixture.ps1')
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $root 'tools\lib\DashboardRules.ps1')

try {
    # ---------------------------------------------------------------- stores: full, seats without a report, nothing
    $stores = [ordered]@{ full = (Join-Path $tmp 'full\mgg.db'); noreport = (Join-Path $tmp 'noreport\mgg.db'); none = (Join-Path $tmp 'none\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        if ($k -eq 'none') { $s0 = Open-MggStore -Path $stores[$k] -DriverPath $DriverPath; Close-MggStore -Store $s0 }
        else { New-Store $stores[$k] -Seats -Report:($k -eq 'full'); Csv $stores[$k] 'LicencePrice' $price; Csv $stores[$k] 'LicenceProduct' $names; Csv $stores[$k] 'DoNotDelete' $dnd }
        $r = Install $stores[$k] @('fx', 'copilot')
        Check "S1 the pack installs on the $k store, every view readable" ($r.Code -eq 0 -and $r.Output -match 'report=copilot .*notReadable=0') $r.Output
    }

    # ---------------------------------------------------------------- D1 the files
    $gdir = Join-Path $root 'reports\copilot\grafana'
    $files = @(Get-ChildItem -LiteralPath $gdir -Filter 'copilot-*.json' -File | Sort-Object Name)
    Check 'D1 two page dashboards (exactly two)' ($files.Count -eq 2) "$($files.Count)"
    $dash = [ordered]@{}
    foreach ($f in $files) { try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "D1 $($f.Name) parses" $false $_.Exception.Message } }
    Check 'D1 every dashboard file parses' ($dash.Count -eq $files.Count)
    Check 'D1 uids mgg-copilot-overview and mgg-copilot-seats; titles "1 Copilot overview" and "2 Copilot seats"' ((@($dash.Values | ForEach-Object { [string]$_.uid } | Sort-Object) -join ',') -eq 'mgg-copilot-overview,mgg-copilot-seats' -and $dash['copilot-overview.json'].title -eq '1 Copilot overview' -and $dash['copilot-seats.json'].title -eq '2 Copilot seats')
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $vdefs = Get-MggViewDefinitions $root; $t2f = @{}
    foreach ($row in (QOn $stores.full 'SELECT Feed, TableName FROM FeedTable')) { $k = ([string]$row.TableName).ToLowerInvariant(); if (-not $t2f.ContainsKey($k)) { $t2f[$k] = @() }; $t2f[$k] += [string]$row.Feed }
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $raw = Get-Content (Join-Path $gdir $name) -Raw
        Check "D1 $name schemaVersion 39, ds variable of type datasource, no hard-coded data source uid" ($dd.schemaVersion -eq 39 -and @($dd.templating.list)[0].type -eq 'datasource' -and @($dd.templating.list)[0].name -eq 'ds' -and ([regex]::Matches($raw, '"uid":\s*"([^"$][^"]*)"') | Where-Object { $_.Groups[1].Value -notlike 'mgg-copilot-*' }).Count -eq 0)
        Check "D1 $name has the tag mgg-copilot and a dashboards link by tag as a strip, keeping time and variables" (@($dd.tags) -contains 'mgg-copilot' -and @($dd.links).Count -eq 1 -and $dd.links[0].type -eq 'dashboards' -and @($dd.links[0].tags) -contains 'mgg-copilot' -and $dd.links[0].asDropdown -eq $false -and $dd.links[0].includeVars -eq $true -and $dd.links[0].keepTime -eq $true)
        Check "D1 $name has a description (its question) and the colour legend" ([bool]$dd.description -and ($dd.title -notlike '1 *' -or $dd.description -like "*$($script:MggColourLegend)*"))
        $panels = @(Flat $dd.panels)
        Check "D1 $name has exactly one Data as of panel, one header band (text) and the footer last" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1 -and @($panels | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' }).Count -eq 1 -and @($dd.panels)[-1].description -eq 'mgg-footer')
        Check "D1 $name panel titles and ids are unique" ((@($panels | Where-Object { $_.title } | ForEach-Object { $_.title }) | Select-Object -Unique).Count -eq @($panels | Where-Object { $_.title }).Count -and (@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        Check "D1 $name uses core panels only" (@($panels | Where-Object { $_.type -notin 'text', 'stat', 'gauge', 'barchart', 'piechart', 'timeseries', 'table', 'row' }).Count -eq 0)
        Check "D1 $name every panel says what it shows (its description is not empty)" (@($panels | Where-Object { $_.type -ne 'text' -and -not $_.description }).Count -eq 0)
        Check "D1 $name no panel overlaps another and none leaves the 24 columns" (@($panels | Where-Object { $_.gridPos.x -lt 0 -or $_.gridPos.x + $_.gridPos.w -gt 24 }).Count -eq 0 -and (@(foreach ($a in $panels) { foreach ($b in $panels) { if ($a.id -lt $b.id -and $a.gridPos.x -lt $b.gridPos.x + $b.gridPos.w -and $b.gridPos.x -lt $a.gridPos.x + $a.gridPos.w -and $a.gridPos.y -lt $b.gridPos.y + $b.gridPos.h -and $b.gridPos.y -lt $a.gridPos.y + $a.gridPos.h) { 1 } } }).Count -eq 0))
        Check "D1 $name at most four tiles in a row" (@(@($panels | Where-Object { $_.type -eq 'stat' -and $_.title -ne 'Data as of' -and $_.gridPos.w -lt 24 } | Group-Object { $_.gridPos.y }) | Where-Object { $_.Count -gt 4 }).Count -eq 0)
        Check "D1 $name no bar chart or series stacks to percent" (@($panels | Where-Object { $_.type -in 'barchart', 'timeseries' -and ($_.options.stacking -eq 'percent' -or $_.fieldConfig.defaults.custom.stacking.mode -eq 'percent') }).Count -eq 0)
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        foreach ($p in $panels) {
            foreach ($t in @($p.targets)) {
                if (-not $t) { continue }
                $q = [string]$t.rawQueryText
                Check "D1 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                $ctes = @([regex]::Matches($q, '(?i)\b(\w+)\s*(?:\([^()]*\))?\s+AS\s+(?:MATERIALIZED\s+)?\(') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
                foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) {
                    $n = $m.Groups[1].Value
                    if ($n -notmatch '^(Copilot_\w+|Feed_DataFreshness|Mgg_ViewBasis)$' -and $n -notin 'r', 'n', 'x', 'f' -and $ctes -notcontains $n.ToLowerInvariant()) { Check "D1 $name / $($p.title): reads only our views" $false $n }
                }
                foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "D1 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
                if ($q -match '(?i)\bLEFT\s+JOIN\b[^;]*\bIS\s+NULL\b' -and $q -notmatch '(?i)\bNOT\s+IN\b') { Check "D1 $name / $($p.title): no anti-join written as LEFT JOIN ... IS NULL" $false }
            }
        }
        # no threshold and no wording of a state in a panel's SQL: the sentences and states come from Copilot_Verdict and Copilot_Status
        $sqlAll = (@($panels | ForEach-Object { @($_.targets) | ForEach-Object { [string]$_.rawQueryText } }) -join "`n")
        Check "D1 $name panel SQL holds no threshold or state wording: no UnusedDays arithmetic, no 'according to Microsoft''s usage report' sentence, no julianday, no date('now')" ($sqlAll -notmatch '(?i)julianday|date\(.now.|UnusedDays|according to Microsoft|DaysSinceUse\s*(<|>)')
        Check "D1 $name the D1 rule: Data as of names the feeds the page reads (derived from the views)" (@(Test-MggDataAsOfRule $dd $name $vdefs $t2f).Count -eq 0) ((Test-MggDataAsOfRule $dd $name $vdefs $t2f) -join '; ')
    }
    $ov = $dash['copilot-overview.json']; $ovp = @(Flat $ov.panels); $se = $dash['copilot-seats.json']; $sep = @(Flat $se.panels)
    Check 'D1 Overview: header band, Data as of, the verdict, four tiles, by app, by entity, trend and the entity table' ($ovp[0].type -eq 'text' -and @($ovp | Where-Object { $_.type -eq 'stat' }).Count -eq 6 -and @($ovp | Where-Object { $_.type -eq 'barchart' }).Count -eq 2 -and @($ovp | Where-Object { $_.type -eq 'timeseries' }).Count -eq 1 -and @($ovp | Where-Object { $_.type -eq 'table' }).Count -eq 1)
    Check 'D1 Seats: header band, Data as of, the seat table with the filters state and entity (several values, All) and the findings table' (@($sep | Where-Object { $_.type -eq 'table' }).Count -eq 2 -and @($se.templating.list | Where-Object { $_.name -in 'state', 'entity' -and $_.type -eq 'query' -and $_.multi -and $_.includeAll }).Count -eq 2)
    Check 'D1 the first line of the header band of both pages is the purpose of the pack: it counts licences, it is not an HR tool, it does not measure people' (@($ovp | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' })[0].options.content -like '*MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft''s usage report, and what an unused seat costs. It does not measure people.*' -and @($sep | Where-Object { $_.type -eq 'text' -and $_.description -ne 'mgg-footer' })[0].options.content -like '*It does not measure people.*')
    # fixed colours per state, the same on every page, none of them green
    $FIX = @{ 'Used' = '#338ced'; 'Recorded use' = '#338ced'; 'No recent use' = '#fbb315'; 'Never used' = '#e76624'; 'Not known' = '#a3a3a3' }
    $badColour = @(); $coloured = 0
    foreach ($name in $dash.Keys) {
        foreach ($p in @(Flat $dash[$name].panels)) {
            foreach ($o in @($p.fieldConfig.overrides)) {
                $c = @($o.properties | Where-Object { $_.id -eq 'color' })[0]
                if ($c -and $c.value.mode -eq 'fixed') { $coloured++; $key = [string]$o.matcher.options; if ($FIX.ContainsKey($key) -and $c.value.fixedColor -ne $FIX[$key]) { $badColour += "$name / $($p.title) / $key=$($c.value.fixedColor)" } }
                $m = @($o.properties | Where-Object { $_.id -eq 'mappings' })[0]
                if ($m) { foreach ($e in $m.value[0].options.PSObject.Properties) { $coloured++; if ($FIX.ContainsKey($e.Name) -and $e.Value.color -ne $FIX[$e.Name]) { $badColour += "$name / $($p.title) / $($e.Name)=$($e.Value.color)" } } }
            }
        }
    }
    Check 'D1 every state has its fixed colour on every page (and none is green: green is for good, and "no recent use" is a question, not a fault)' ($badColour.Count -eq 0 -and $coloured -ge 8) "$coloured; $($badColour -join '; ')"

    # ---------------------------------------------------------------- D2 every panel query runs: default values, All, one value, on each store
    function SubVars([string]$Q, $Vals) { Expand-GfQuery $Q $Vals 0 4102444800000 }
    function VarValues($dd, [string]$Mode, [string]$Db) {
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            if ($v.type -ne 'query') { continue }
            $rows = QOn $Db (SubVars ([string]$v.query) $vals)
            $col = if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties)[0].Name } else { 'x' }
            $all = @($rows | ForEach-Object { [string]$_.$col } | Where-Object { $_ -ne '' })
            $vals[[string]$v.name] = if ($Mode -eq 'one') { @($all | Select-Object -First 1) } else { $all }
        }
        $vals
    }
    function Run-Panel($Panel, $Vals, [string]$Db) { $q = [string]$Panel.targets[0].rawQueryText; $sql = (SubVars $q $Vals).Replace('$__from', '0').Replace('$__to', '4102444800000'); $rows = QOn $Db $sql; , @($rows | Where-Object { [string]@($_.PSObject.Properties)[0].Value -notmatch '^(Showing the first \d+ of \d+ )' }) }
    $tested = 0
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]; $panels = @(Flat $dd.panels)
        foreach ($combo in 'full|default', 'full|all', 'full|one', 'noreport|default', 'none|default') {
            $sk, $mode = $combo -split '\|'; $db = $stores[$sk]; $values = VarValues $dd $mode $db
            foreach ($p in $panels) {
                foreach ($t in @($p.targets)) {
                    if (-not $t) { continue }
                    $sql = (SubVars ([string]$t.rawQueryText) $values).Replace('$__from', '0').Replace('$__to', '4102444800000')
                    if ($sql -match '\$\{|\$__') { Check "D2 $name / $($p.title): every variable substituted" $false $sql; continue }
                    $tested++
                    try { $null = QOn $db $sql } catch { Check "D2 $name / $($p.title) ($mode, $sk) runs" $false $_.Exception.Message }
                }
            }
        }
    }
    Check 'D2 queries were run (default, All and one value, three stores)' ($tested -gt 60) "$tested"

    # ---------------------------------------------------------------- D3 what the panels show on the full store
    function PanelAt([string]$File, [string]$Title, [string]$Db = '', [string]$Mode = 'default', $Over = @{}) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel $Title in $File" }
        $d = if ($Db) { $Db } else { $stores.full }
        $vals = VarValues $dd $Mode $d; foreach ($k in $Over.Keys) { $vals[$k] = @($Over[$k]) }
        Run-Panel $p $vals $d
    }
    function First($rows) { if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties)[0].Value } }
    $want = '4 of 11 Copilot seats show a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. 4 have never been used; together the seats without recent use cost 1,490 EUR and 100 USD per year. 1 seat is not in the report, so its use is not known.'
    Check 'D3 Overview, Verdict: the sentence of Copilot_Verdict, word for word' ((First (PanelAt 'copilot-overview.json' 'Verdict')) -ceq $want) (First (PanelAt 'copilot-overview.json' 'Verdict'))
    Check 'D3 Overview, Copilot seats: 11' ((First (PanelAt 'copilot-overview.json' 'Copilot seats')) -eq 11)
    Check 'D3 Overview, Seats with a recorded use: 4' ((First (PanelAt 'copilot-overview.json' 'Seats with a recorded use')) -eq 4)
    Check 'D3 Overview, Seats without recent use: 6 (2 no recent use and 4 never used)' ((First (PanelAt 'copilot-overview.json' 'Seats without recent use')) -eq 6)
    Check 'D3 Overview, the cost: both currencies, never added across' ((First (PanelAt 'copilot-overview.json' 'Cost of seats without recent use')) -ceq '1,490 EUR and 100 USD per year')
    $d = PanelAt 'copilot-overview.json' 'Seats with a recorded use, by app'
    $word = @($d | Where-Object App -eq 'Word')[0]
    Check 'D3 Overview, by app: ten apps, Word 3 seats against Microsoft''s 4' ($d.Count -eq 10 -and $word.'Seats with a recorded use' -eq 3 -and $word.'Microsoft''s own count' -eq 4)
    $d = PanelAt 'copilot-overview.json' 'Seats by entity and state'
    Check 'D3 Overview, by entity: only the entity over the floor (Finance: 3, 1, 2, 1)' ($d.Count -eq 1 -and $d[0].Entity -eq 'Finance' -and $d[0].'Recorded use' -eq 3 -and $d[0].'No recent use' -eq 1 -and $d[0].'Never used' -eq 2 -and $d[0].'Not known' -eq 1)
    $d = PanelAt 'copilot-overview.json' 'Seats by entity'
    $lg = @($d | Where-Object Entity -eq 'Legal')[0]
    Check 'D3 Overview, the entity table: three entities, the two under the floor have no states and say group too small to show' ($d.Count -eq 3 -and $lg.Seats -eq 2 -and $null -eq $lg.'Never used' -and $lg.Note -eq 'group too small to show' -and @($d | Where-Object Entity -eq 'Finance')[0].Seats -eq 7)
    $tbl = @(Flat $ov.panels | Where-Object { $_.title -eq 'Seats by entity' })[0]
    Check 'D3 Overview, the entity table writes "group too small to show" where a state is empty (the field says so, so an empty cell never reads as 0)' (@('Recorded use', 'No recent use', 'Never used', 'Not known' | Where-Object { $c = $_; @($tbl.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq $c -and (@($_.properties | Where-Object { $_.id -eq 'noValue' -and $_.value -eq 'group too small to show' }).Count -eq 1) }).Count -ne 1 }).Count -eq 0)
    $d = PanelAt 'copilot-overview.json' 'Users enabled and active, as Microsoft counts them'
    Check 'D3 Overview, trend: three days, two metrics, with the date as time' ($d.Count -eq 6 -and @($d | Where-Object metric -eq 'Enabled users').Count -eq 3 -and @($d | Where-Object { $_.time -like '2026-12-1*' }).Count -ge 1)
    $d = PanelAt 'copilot-seats.json' 'Copilot seats'
    Check 'D3 Seats, the table: 11 seats, the worst state first (never used), never a Used before a seat that is not' ($d.Count -eq 11 -and $d[0].State -eq 'Never used' -and $d[10].State -eq 'Used' -and @($d | Where-Object State -eq 'Not known').Count -eq 1) ((@($d | ForEach-Object State)) -join ',')
    Check 'D3 Seats, the table has no per-person count: its columns are the person, product, entity, state, last use, days before the report date, apps with a recorded use, report date and note' ((@($d[0].PSObject.Properties.Name) -join ',') -eq 'Person,Product,Entity,State,Last use,Days before the report date,Apps with a recorded use,Report as of,Note')
    $d = PanelAt 'copilot-seats.json' 'Copilot seats' '' 'default' @{ state = 'Never used' }
    Check 'D3 Seats, filter on the state Never used: 4 seats' ($d.Count -eq 4 -and @($d | Where-Object State -ne 'Never used').Count -eq 0)
    $d = PanelAt 'copilot-seats.json' 'Copilot seats' '' 'default' @{ entity = 'Legal' }
    Check 'D3 Seats, filter on the entity Legal: 2 seats' ($d.Count -eq 2)
    $d = PanelAt 'copilot-seats.json' 'Copilot seats' '' 'default' @{ entity = 'Legal'; state = 'Not known' }
    Check 'D3 Seats, a filter that matches nothing: one row that says so' ($d.Count -eq 1 -and $d[0].Person -eq 'No seat matches the filters')
    $d = PanelAt 'copilot-seats.json' 'Copilot seats' '' 'default' @{ entity = "x'; DROP VIEW Copilot_Seat; --" }
    Check 'D3 Seats, a filter text with quotes is a text, not SQL' ($d.Count -eq 1 -and (QOn $stores.full 'SELECT COUNT(*) AS N FROM Copilot_Seat')[0].N -eq 11)
    $d = PanelAt 'copilot-seats.json' 'Seats to check first'
    Check 'D3 Seats, findings: five, the medium ones first, each with the Check first text' ($d.Count -eq 5 -and $d[0].Priority -eq 'Medium' -and $d[4].Priority -eq 'Low' -and @($d | Where-Object { $_.'What to do' -notlike 'Check first:*' }).Count -eq 0 -and @($d | Where-Object Finding -eq 'Copilot seat never used').Count -eq 3)

    # ---------------------------------------------------------------- D4 no data never reads as zero, empty states
    foreach ($tile in 'Seats with a recorded use', 'Seats without recent use') {
        $rn = PanelAt 'copilot-overview.json' $tile $stores.noreport
        Check "D4 Overview on seats without a report, $tile`: no value (the panel says not known), not 0" ($rn.Count -eq 0 -or $null -eq (First $rn)) ((First $rn))
    }
    Check 'D4 Overview on seats without a report: the cost has no value' ((PanelAt 'copilot-overview.json' 'Cost of seats without recent use' $stores.noreport).Count -eq 0)
    Check 'D4 Overview on seats without a report: the verdict says the report has not been collected' ((First (PanelAt 'copilot-overview.json' 'Verdict' $stores.noreport)) -ceq '11 Copilot seats were found in the licence data; Microsoft''s usage report has not been collected yet, so their use is not known.')
    Check 'D4 Overview on an empty store: the verdict is readable and says not collected, the seat card has no value (never 0), nothing else has a value' ((First (PanelAt 'copilot-overview.json' 'Verdict' $stores.none)) -ceq 'Copilot seats not collected: the licences the tenant bought or the licences held by users were not read, so no seat can be counted.' -and $null -eq (First (PanelAt 'copilot-overview.json' 'Copilot seats' $stores.none)) -and $null -eq (First (PanelAt 'copilot-overview.json' 'Seats with a recorded use' $stores.none)))
    $d = PanelAt 'copilot-seats.json' 'Seats to check first' $stores.none
    Check 'D4 Seats on an empty store: the findings table says nothing needs checking, the seat table says no seat matches' ($d.Count -eq 1 -and $d[0].Finding -eq 'Nothing needs checking')
    Check 'D4 Data as of: a date on the full store, "not loaded yet" on the empty one' ((First (PanelAt 'copilot-overview.json' 'Data as of')) -like '20* UTC' -and (First (PanelAt 'copilot-overview.json' 'Data as of' $stores.none)) -like 'not loaded yet*')

    # ---------------------------------------------------------------- Q1 the product rules every dashboard keeps (tools\lib\DashboardRules.ps1), static and on the data of the full store
    foreach ($qname in $dash.Keys) {
        $qbr = @(Test-MggStaticRules $dash[$qname] $qname); Check "Q1 $qname keeps the product rules (no-data stats, one decimal for shares, axes, units)" ($qbr.Count -eq 0) (($qbr | Select-Object -First 3) -join ' | ')
        $stq = Open-MggStore -Path $stores.full -DriverPath $DriverPath -ReadOnly
        try {
            $runQ = { param($sql) @(Invoke-MggQuery -Store $stq -Sql $sql) }
            $vals = VarValues $dash[$qname] 'default' $stores.full
            $dbr = @(Test-MggDataRules $dash[$qname] $qname $runQ $vals); Check "Q1 $qname keeps the data rules (whole numbers, readable names, tables as high as their rows)" ($dbr.Count -eq 0) (($dbr | Select-Object -First 3) -join ' | ')
        } finally { Close-MggStore -Store $stq }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-CopilotDashboards: $script:pass passed, $script:fail failed"
exit $script:fail
