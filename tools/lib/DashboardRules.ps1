# Rules every pack dashboard must keep, as functions that return the breaches (empty = all fine). Dot-sourced by tests\Test-GrafanaStates.ps1 (every
# dashboard on a demo store, data rules too) and by every per-pack tests\Test-*Dashboards.ps1 (its own files, static rules only), after
# tools\lib\GrafanaInterpolation.ps1. Nothing is rendered: these are checks on the dashboard JSON and on the rows the panel queries return.
#   N1-N3  a failed or empty stat must not read as "all clear"      P1-P5  rounding that lies     U1-U4  units and axes     T1  tables as high as their rows
$script:MggGood = @('#0aac23', 'green')          # the colour that means "healthy" in the whole product
$script:MggWarn = @('#fbb315', '#dc3c3d', 'red', 'orange', 'yellow')
# A stat whose base threshold colour is green although it has no amber/red step above is allowed only where green is the truth: the panel counts healthy things.
$script:MggGreenAllow = @{ 'mailboxes-unused|Active' = 'counts healthy (active) mailboxes'; 'retention-scan|With library' = 'counts sites that are in good order' }

# Money columns whose price has no currency anywhere in the store: allowed, listed for a human. None any more: the retention what-if price carries its currency (Retention_Setting.StoragePriceCurrency).
$script:MggMoneyNoCurrency = @{}

$script:MggRulesRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$script:MggReadable = [IO.File]::ReadAllText((Join-Path $script:MggRulesRoot 'tools\lib\readable-names.json')) | ConvertFrom-Json -AsHashtable
# C1: the colours of the product. Green is good or healthy, amber needs a look, red is failing or short, blue or another neutral colour is a plain count or money, grey is no data.
$script:MggGreens = @('#0aac23', 'green', '#1f9e89', '#4f9d69', '#37872d', '#56a64b', '#73bf69')
$script:MggGoodNames = @('Later', 'Has owner', 'Active', 'Collected', 'OK', 'Operational', 'Has delegates', 'With library', 'Visited', 'Scanned', 'Restricted', 'Room licence', 'Justified', 'Private', 'Stay informed')
$script:MggColourLegend = 'Colours: green is good or healthy, amber needs a look, red is failing or short'

function Get-MggRuleFlatPanels($Panels) { foreach ($p in @($Panels)) { $p; if ($p.panels) { Get-MggRuleFlatPanels $p.panels } } }
function Get-MggFieldProp($Panel, [string]$Col, [string]$Id) {
    $fc = $Panel.fieldConfig
    if ($fc -and $Col) { foreach ($o in @($fc.overrides)) { if ($o.matcher.id -eq 'byName' -and $o.matcher.options -ceq $Col) { foreach ($pr in @($o.properties)) { if ($pr.id -eq $Id) { return $pr.value } } } } }
    if ($fc -and $fc.defaults -and $fc.defaults.PSObject.Properties[$Id]) { return $fc.defaults.$Id }
    $null
}
function Test-MggStaticRules($Dashboard, [string]$Name) {
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels)) {
        $w = "$Name / $($p.title)"
        $d = if ($p.fieldConfig) { $p.fieldConfig.defaults } else { $null }
        if ($p.type -eq 'stat' -and $d -and $p.description -notmatch '^mgg-(table-note|nothing-chosen)$') {
            $nv = [string]$d.noValue
            if ($nv -notmatch '[A-Za-z]') { $b.Add("N1 $w : noValue must be words ('no data', 'not collected', ...), not '$nv': a failed query would read as a number") }
            $sp = @($d.mappings | ForEach-Object { $_.options } | Where-Object { $_ -and $_.match -eq 'null+nan' })
            if ($sp.Count -eq 0 -or [string]$sp[0].result.color -notin '#a3a3a3', 'gray', 'grey') { $b.Add("N2 $w : no grey 'null+nan' mapping: an empty value would take the colour of a number") }
            $steps = @($d.thresholds.steps)
            if ($steps.Count -gt 0 -and [string]$steps[0].color -in $script:MggGood) {
                $key = ($Name -replace '\.json$', '') + '|' + $p.title
                $status = $steps.Count -ge 2     # a step above the base: the panel counts something that should be 0, and green is its 0
                if (-not $status -and -not $script:MggGreenAllow.ContainsKey($key)) { $b.Add("N3 $w : green base colour on a stat that is not a '0 is good' status (amber/red step above) and not in the allow-list") }
            }
        }
        foreach ($sc in @($d, @($p.fieldConfig.overrides | ForEach-Object { $o = $_; $u = @($o.properties | Where-Object { $_.id -eq 'unit' }); $dec = @($o.properties | Where-Object { $_.id -eq 'decimals' }); if ($u.Count) { [pscustomobject]@{ unit = $u[0].value; decimals = $(if ($dec.Count) { $dec[0].value } else { $null }); col = $o.matcher.options } } }))) {
            if (-not $sc) { continue }
            if ($sc.unit -in 'percent', 'percentunit' -and ([double]$sc.decimals -lt 1 -or $null -eq $sc.decimals)) { $b.Add("P1 $w : a share ($($sc.unit)) shows at least one decimal (two for small shares), not '$($sc.decimals)'$(if ($sc.col) { " (column $($sc.col))" })") }
            if ([string]$sc.unit -like 'currency*') { $b.Add("U2 $w : unit $($sc.unit) hard-codes a currency; the currency comes from the price data") }
        }
        if ($p.type -in 'barchart', 'timeseries', 'bargauge', 'gauge' -and $d -and $d.unit -in 'percent', 'percentunit') {
            $top = if ($d.unit -eq 'percent') { 100 } else { 1 }
            if ($d.max -ne $top -or $d.min -ne 0) { $b.Add("U1 $w : a percent axis runs 0 to $top (min $($d.min), max $($d.max))") }
        }
        foreach ($t in @($p.targets)) {
            $q = [string]$t.rawQueryText; if (-not $q) { continue }
            if ($q -match 'Licence_Product pr WHERE pr\.SkuPartNumber\s*=') { $b.Add("R7 $w : the product-name lookup compares pr.SkuPartNumber with an unqualified SkuPartNumber, which is the inner column: every row would read the first product (use the K alias form)") }
            if ($q -match '1073741824' -and $q -match '\bGB\b') { $b.Add("U3 $w : divides by 1073741824 (GiB) but calls it GB") }
            if ($q -match '(?<![\d.])1000000000(?![\d])' -and $q -match 'GiB') { $b.Add("U3 $w : divides by 1000000000 (GB) but calls it GiB") }
            if ($p.type -in 'stat', 'table', 'bargauge', 'barchart' -and $q -match '(?i)AS\s+"[^"]*(per year|spend)[^"]*"' -and $q -notmatch 'Currency' -and -not $script:MggMoneyNoCurrency.ContainsKey(($Name -replace '\.json$', '') + '|' + $p.title)) { $b.Add("U2 $w : a money column without Currency from the price data in the query") }
        }
        if ($p.type -in 'barchart', 'timeseries' -and $p.options.stacking -eq 'percent') { $b.Add("U1 $w : stacking percent draws a 0-to-2 axis in Grafana; compute the shares in SQL (unit percent, 0 to 100) and stack normally") }
        if ($p.type -eq 'piechart' -and (@($p.options.legend.values) -contains 'percent' -or @($p.options.displayLabels) -contains 'percent')) { $b.Add("P1 $w : a donut shows its share as a whole number in the legend and on the slices; show the counts") }
        # C1 colours
        foreach ($o in @($p.fieldConfig.overrides)) { if ($o.matcher.id -eq 'byName') { foreach ($pr in @($o.properties)) { if ($pr.id -eq 'color' -and $pr.value.fixedColor -and [string]$pr.value.fixedColor -in $script:MggGreens -and [string]$o.matcher.options -notin $script:MggGoodNames) { $b.Add("C1 $w : '$($o.matcher.options)' is green but green means good or healthy") } } } }
        if ($d -and $d.color.mode -eq 'fixed' -and [string]$d.color.fixedColor -in $script:MggGreens -and $p.title -match '(?i)unused|spend|reclaim|waste|fail|error|group-assigned') { $b.Add("C1 $w : green for waste, money or a failure") }
        # R7 legends and raw names
        if ($p.type -eq 'timeseries' -and ($p.targets | Where-Object { $_.rawQueryText -match 'AS metric' }) -and [string]$d.displayName -ne '${__field.labels.metric}') { $b.Add("R7 $w : a time series with a metric column needs displayName `${__field.labels.metric}`, else the legend reads 'value ...'") }
        foreach ($t in @($p.targets)) { if ($t.rawQueryText -match '(?i)FROM\s+(Site|Group|Identity|Licence|Room|Svc|App)_Action' -and $t.rawQueryText -match '(?<![\w."])Rule\s+AS\s+"(Rule|Finding)"') { $b.Add("R7 $w : a rule code is shown as it is; show the rule Title (<Pack>_Rule)") } }
        # L1 intro, L2 stat cards per row, L3 table width
        if ($p.type -eq 'text' -and $p.description -ne 'mgg-footer' -and $p.gridPos) {
            $len = ([string]$p.options.content).Length; $capc = [math]::Floor((($p.gridPos.h * 38 - 8 - 32) / 22 - 1) * $p.gridPos.w * 5.5)
            if ($len -gt $capc) { $b.Add("L1 $w : the text has $len characters, the panel (w=$($p.gridPos.w), h=$($p.gridPos.h)) shows about ${capc}: it would be cut mid-sentence") }
        }
        if ($p.type -eq 'table' -and $d -and $d.custom.minWidth -gt 80) { $b.Add("L3 $w : table columns have a minimum width of $($d.custom.minWidth); the last columns scroll out of sight (set custom.minWidth 80 or less)") }
        if ($p.type -eq 'table' -and -not $d.custom.PSObject.Properties['minWidth']) { $b.Add("L3 $w : table without custom.minWidth: columns default to 150 px and the last ones scroll out of sight") }
        if ($p.title -match '\bGB\b' -and ($p.targets | Where-Object { $_.rawQueryText -match '1073741824' })) { $b.Add("U3 $w : the title says GB, the query counts GiB") }
    }
    # L2 no more than four stat cards in a row unless every title is short
    $stats = @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.gridPos } | Group-Object { $_.gridPos.y })
    foreach ($g in $stats) { if ($g.Count -gt 4 -and @($g.Group | Where-Object { ([string]$_.title).Length -gt 14 }).Count -gt 0) { $b.Add("L2 $Name : $($g.Count) stat cards in one row (at most 4 unless the titles are short)") } }
    # C1 the first page of a pack carries the colour legend; look-up pages say what to do before a choice
    if ([string]$Dashboard.title -like '1 *' -and [string]$Dashboard.description -notlike "*$($script:MggColourLegend)*") { $b.Add("C1 $Name : the first page of the pack lacks the colour legend in its description") }
    if ($Name -match '-(lookup|person)\.json$' -or $Name -eq 'home-people.json') {
        foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.title -ne 'Data as of' })) { if ([string]$p.fieldConfig.defaults.noValue -match 'not found') { $b.Add("K1 $Name / $($p.title) : a look-up card says 'not found' before anything is chosen; say 'choose a ... above'") } }
    }
    # S1 planned tidy: no hard-coded 'which feed' strings other than the Data as of panels
    @($b)
}
# Data rules: -RunQuery { param($sql) } returns row objects for the default variable state. Returns breaches.
function Test-MggDataRules($Dashboard, [string]$Name, [scriptblock]$RunQuery, $Values) {
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels)) {
        if ($p.type -notin 'stat', 'table', 'barchart', 'piechart', 'timeseries', 'gauge', 'bargauge') { continue }
        foreach ($t in @($p.targets)) {
            $q = [string]$t.rawQueryText; if (-not $q) { continue }
            $sql = Expand-GfQuery $q $Values 0 4102444800000
            if ($sql -match '\$\{|\$\w') { continue }
            try { $rows = @(& $RunQuery $sql) } catch { continue }
            if ($rows.Count -eq 0) { continue }
            $w = "$Name / $($p.title)"; $numCols = 0; $anyFrac = $false
            foreach ($col in @($rows[0].PSObject.Properties.Name)) {
                $vals = @($rows | ForEach-Object { $_.$col } | Where-Object { $null -ne $_ -and ($_ -is [double] -or $_ -is [decimal] -or $_ -is [single] -or $_ -is [long] -or $_ -is [int]) })
                if ($vals.Count -eq 0) { continue }
                $frac = @($vals | Where-Object { [math]::Abs([double]$_ - [math]::Round([double]$_)) -gt 1e-9 }).Count -gt 0
                $dec = Get-MggFieldProp $p $col 'decimals'; $unit = [string](Get-MggFieldProp $p $col 'unit')
                if ($frac -and $null -ne $dec -and [int]$dec -eq 0) { $b.Add("P4 $w / $col : has fractions on the demo but decimals is 0") }
                $share = $col -match '(?i)%|\bshare\b|percent' -or $unit -in 'percent', 'percentunit'
                if ($share -and $unit -notin 'percent', 'percentunit') { $b.Add("P2 $w / $col : a share must have the unit percent (has '$unit')") }
                if ($share) {
                    $k = if ($unit -eq 'percentunit') { 100.0 } else { 1.0 }
                    if (@($vals | Where-Object { $v = [double]$_ * $k; $v -ge 99.95 -and $v -lt 100 }).Count) { $b.Add("P5 $w / $col : a share below 100 that would show as 100.0: round down in SQL") }
                }
                if ($col -notmatch '(?i)^time$|^__' ) { $numCols++; if ($frac) { $anyFrac = $true } }
            }
            if ($p.type -in 'barchart', 'timeseries', 'piechart' -and $numCols -gt 0 -and -not $anyFrac -and [string]$p.fieldConfig.defaults.unit -eq 'locale' -and $null -eq $p.fieldConfig.defaults.decimals) { $b.Add("U1 $w : a chart of whole numbers needs decimals 0 so the axis has no steps like 2.5") }
            if ($p.type -in 'table', 'barchart', 'piechart', 'bargauge') {
                foreach ($col in @($rows[0].PSObject.Properties.Name)) {
                    $joined = @($rows | ForEach-Object { $_.$col } | Where-Object { $_ -is [string] -and $_ -match ' ' -and -not $script:MggReadable.ContainsKey($_) -and @($_ -split ' ' | Where-Object { $_ -cmatch '^[A-Za-z]+[a-z][A-Z]' -and $script:MggReadable.ContainsKey($_) }).Count -gt 0 -and @($_ -split ' ' | Where-Object { -not $script:MggReadable.ContainsKey($_) }).Count -eq 0 } | Select-Object -First 1)
                    if ($joined.Count) { $b.Add("R7 $w / $col : a list of raw tokens reaches a cell ('$($joined[0])'); join readable words with commas in the query") }
                    $hit = @($rows | ForEach-Object { $_.$col } | Where-Object { $_ -is [string] -and $script:MggReadable.ContainsKey($_) } | Select-Object -Unique)
                    if ($hit.Count -gt 0) {
                        $mapped = @(@($p.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq $col } | ForEach-Object { $_.properties } | Where-Object { $_.id -eq 'mappings' } | ForEach-Object { $_.value } | ForEach-Object { $_.options.PSObject.Properties.Name }) + @($p.fieldConfig.defaults.mappings | ForEach-Object { $_.options.PSObject.Properties.Name }))
                        $miss = @($hit | Where-Object { $_ -cnotin $mapped })
                        if ($miss.Count -gt 0) { $b.Add("R7 $w / $col : shows the raw name(s) $($miss -join ', ') (tools\lib\readable-names.json has the words; add a value mapping)") }
                    }
                }
            }
            if ($p.type -eq 'table') {
                $h = [int]$p.gridPos.h; $cap = [math]::Floor(($h * 30 + ($h - 1) * 8 - 80) / 36)
                # T1 the table is as high as its rows, or a one-line note panel directly under it (fed by a count query, empty when nothing is cut) says how many of how many; a totals row (description mgg-table-total) may sit between the table and the note.
                # T2 the note is never a row of the result set.
                $flatAll = @(Get-MggRuleFlatPanels $Dashboard.panels)
                $totalBelow = @($flatAll | Where-Object { $_.description -eq 'mgg-table-total' -and $_.gridPos.x -eq $p.gridPos.x -and $_.gridPos.y -eq ($p.gridPos.y + $p.gridPos.h) })
                $noteY = $(if ($totalBelow.Count) { $totalBelow[0].gridPos.y + $totalBelow[0].gridPos.h } else { $p.gridPos.y + $p.gridPos.h })      # a totals row sits between the table and its note
                $noteBelow = @($flatAll | Where-Object { $_.description -eq 'mgg-table-note' -and $_.gridPos.x -eq $p.gridPos.x -and $_.gridPos.y -eq $noteY })
                # a header-less table of one row (a verdict strip) is as high as its row from two grid rows up: the 80 px of the formula hold a header and the frame; this table has no header
                if ($p.options.showHeader -eq $false -and $rows.Count -le 1 -and $h -ge 2) { $cap = 1 }
                if ($rows.Count -gt $cap -and $noteBelow.Count -eq 0) { $b.Add("T1 $w : $($rows.Count) rows on the demo, the table (h=$h) shows about $cap and there is no note panel under it (Showing the first N of M rows)") }
                if (@($rows | Where-Object { [string]@($_.PSObject.Properties)[0].Value -match '^(Showing the first \d+ of \d+ rows|All \d+ rows)' }).Count -gt 0) { $b.Add("T2 $w : a 'showing N of M' line is a row of the table; it belongs in the note panel under it") }
            }
        }
    }
    @($b)
}

# ---- D1 "Data as of": one definition on every page. The stat has three fields (Oldest data, Newest data, Oldest source): the OLDEST last-complete END time
# among the feeds the page reads, the newest, and the feed that sets the oldest. Home: every enabled feed. Engine: the feeds that made calls. Every other page:
# the feeds named in the query must be the feeds of the landing tables the page's queries read, through the views of the packs (reports\*\views.sql, src\sql\*.sql)
# and the store's FeedTable (derived here, so a typed list that drifts from the page's queries fails the test).
function Get-MggViewDefinitions([string]$Root) {
    $defs = @{}
    foreach ($f in @(Get-ChildItem -Path (Join-Path $Root 'reports\*\views.sql'), (Join-Path $Root 'src\sql\*.sql') -ErrorAction SilentlyContinue)) {
        $s = [IO.File]::ReadAllText($f.FullName)
        foreach ($m in [regex]::Matches($s, '(?is)CREATE VIEW (?:IF NOT EXISTS )?(\w+) AS(.*?);[ \t]*(?:\r?\n|$)')) { $defs[$m.Groups[1].Value.ToLowerInvariant()] = [regex]::Replace($m.Groups[2].Value, '--[^\r\n]*', '') }
    }
    $defs
}
# The tables a pack marks "# evidence-only" in its landing-tables.txt (docs\reports.md): the feeds behind them are not part of the "Data as of" of its pages.
function Get-MggEvidenceTables([string]$Pack) {
    $f = Join-Path $script:MggRulesRoot "reports\$Pack\landing-tables.txt"
    if (-not (Test-Path -LiteralPath $f)) { return @() }
    @([IO.File]::ReadAllLines($f) | Where-Object { $_ -match '#\s*evidence-only\b' } | ForEach-Object { ($_ -split ':')[0].Trim().ToLowerInvariant() })
}
function Get-MggPageFeeds($Dashboard, $ViewDefs, $TableToFeeds, $Evidence = @()) {
    $texts = [System.Collections.Generic.List[string]]::new()
    foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels)) { if ($p.title -eq 'Data as of') { continue }; foreach ($t in @($p.targets)) { if ($t.rawQueryText) { $texts.Add([regex]::Replace([string]$t.rawQueryText, '--[^\r\n]*', '')) } } }
    foreach ($v in @($Dashboard.templating.list)) { if ($v.type -eq 'query' -and $v.query) { $texts.Add([string]$v.query) } }
    $seen = @{}; $tabs = @{}
    $walk = $null
    $walk = {
        param($text)
        foreach ($m in [regex]::Matches($text, '[A-Za-z_][A-Za-z0-9_]*')) {
            $k = $m.Value.ToLowerInvariant()
            if ($ViewDefs.ContainsKey($k) -and -not $seen.ContainsKey($k)) { $seen[$k] = 1; & $walk $ViewDefs[$k]; continue }
            $b = $k -replace '_(current|wide)$', ''
            if ($Evidence -contains $b) { continue }
            if ($TableToFeeds.ContainsKey($b)) { $tabs[$b] = 1 }
            elseif ($b -match 'visit$' -and $TableToFeeds.ContainsKey(($b -replace 'visit$', ''))) { $tabs[($b -replace 'visit$', '')] = 1 }
        }
    }
    foreach ($t in $texts) { & $walk $t }
    $feeds = @{}; foreach ($t in $tabs.Keys) { foreach ($f in $TableToFeeds[$t]) { $feeds[$f] = 1 } }
    @($feeds.Keys | Sort-Object)
}
function Test-MggDataAsOfRule($Dashboard, [string]$Name, $ViewDefs, $TableToFeeds) {
    $b = [System.Collections.Generic.List[string]]::new()
    $ps = @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.title -eq 'Data as of' })
    if ($ps.Count -ne 1) { $b.Add("D1 $Name : exactly one 'Data as of' panel"); return @($b) }
    $q = [string]$ps[0].targets[0].rawQueryText
    foreach ($a in 'Oldest data', 'Newest data', 'Oldest source') { if ($q -notmatch [regex]::Escape('AS "' + $a + '"')) { $b.Add("D1 $Name : the Data as of query lacks the field $a") } }
    if ($q -match 'HttpMinute' -and $q -notmatch 'Feed_DataFreshness') { $b.Add("D1 $Name : an engine page reads the last completed load of a feed (Feed_DataFreshness), not the last HTTP minute") }
    if ($q -match '\bFeed_Freshness\b') { $b.Add("D1 $Name : the Data as of panel reads Feed_Freshness (the clock); it reads Feed_DataFreshness") }
    if ($Name -notmatch '^(home|engine)-') {
        $typed = @([regex]::Matches($q, "\('([a-z0-9-]+)'\)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $derived = @(Get-MggPageFeeds $Dashboard $ViewDefs $TableToFeeds @(Get-MggEvidenceTables ($Name -replace '-.*$', '')))
        if (($typed -join ',') -ne ($derived -join ',')) { $b.Add("D1 $Name : the feeds typed in Data as of ($($typed -join ', ')) are not the feeds the page's queries read ($($derived -join ', '))") }
    }
    @($b)
}

# L2 (rendered tiles): at most four cards in a row unless every title is short. A stat panel renders one tile per numeric field (per string field when its reduce is "all fields"),
# times its rows when it shows all values: count the tiles, not the panels. Panels that carry a single wide group of more than four tiles are allowed only in the allow-list.
$script:MggWideTiles = @{ 'groups-hygiene|Groups with each reason' = 'one query, one value per reason; splitting it needs a query per reason' }
function Test-MggTileRule($Dashboard, [string]$Name, [scriptblock]$RunQuery, $Values) {
    $b = [System.Collections.Generic.List[string]]::new()
    $bands = @($Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.gridPos -and $_.title -ne 'Data as of' -and $_.description -notmatch '^mgg-(table-note|nothing-chosen)$' } | Group-Object { $_.gridPos.y })
    foreach ($g in $bands) {
        $sum = 0
        foreach ($p in $g.Group) {
            $n = 1
            try {
                $rows = @(& $RunQuery (Expand-GfQuery ([string]$p.targets[0].rawQueryText) $Values 0 4102444800000))
                if ($rows.Count) {
                    $allf = $p.options.reduceOptions.fields -eq '/.*/'
                    $n = 0; foreach ($col in @($rows[0].PSObject.Properties.Name)) { if ($col -eq 'time') { continue }; $v = @($rows | ForEach-Object { $_.$col } | Where-Object { $null -ne $_ }); if ($allf -or @($v | Where-Object { $_ -isnot [string] }).Count -eq $v.Count) { $n++ } }
                    if ($p.options.reduceOptions.values) { $n *= $rows.Count }
                    $n = [math]::Max(1, $n)
                }
            } catch { }
            $sum += $n
        }
        if ($sum -gt 4 -and @($g.Group | Where-Object { ([string]$_.title).Length -gt 14 }).Count -gt 0 -and -not ($g.Group | Where-Object { $script:MggWideTiles.ContainsKey((($Name -replace '\.json$', '') + '|' + $_.title)) })) { $b.Add("L2 $Name : $sum rendered cards in one row (a stat panel with several values is several cards)") }
    }
    @($b)
}

# N4 (a filter that matches nothing): in a state where every variable has a value that matches nothing, no stat that reads a variable renders a number (a count over an empty
# selection is 0, and a coloured 0 reads as an answer). The query returns no row, so the card says "nothing matches the filter" in words. Allow-list: page|panel with the reason.
$script:MggNoMatchAllow = @{}
function Get-MggNoMatchValues($Dashboard) {
    $v = @{}
    foreach ($t in @($Dashboard.templating.list)) { if ($t.type -in 'query', 'custom', 'textbox') { $v[[string]$t.name] = @('zz no such value') } }
    $v
}
function Test-MggNoMatchRule($Dashboard, [string]$Name, [scriptblock]$RunQuery) {
    $b = [System.Collections.Generic.List[string]]::new()
    $vals = Get-MggNoMatchValues $Dashboard
    foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.title -ne 'Data as of' -and $_.description -notmatch '^mgg-(table-note|nothing-chosen)$' })) {
        $q = [string]$p.targets[0].rawQueryText
        if ($q -notmatch '\$\{\w+') { continue }
        if ($script:MggNoMatchAllow.ContainsKey(($Name -replace '\.json$', '') + '|' + $p.title)) { continue }
        try { $rows = @(& $RunQuery (Expand-GfQuery $q $vals 0 4102444800000)) } catch { continue }
        foreach ($r in $rows) { foreach ($col in $r.PSObject.Properties) { if ($col.Name -ne 'time' -and $null -ne $col.Value -and $col.Value -isnot [string]) { $b.Add("N4 $Name / $($p.title) : renders the number $($col.Value) when the filter matches nothing; return no row so the card says so in words"); break } } }
    }
    @($b)
}

# R1 (a breakdown next to its total adds up on screen): each pair declares a breakdown (one panel, summed over its numeric columns, per row when PerRow; or Panels = several
# stat cards that are the parts of one total) and the total as SQL (variables are expanded the way Grafana does). The parts must equal the total, so a "not in the scan" /
# "other" / "not collected" remainder is part of the breakdown. A pair that cannot add up by design is listed with a Reason and the panel title says why.
# The pairs of the hand-made pages only. The five packs identity, powerbi, service, mailboxes and rooms have generated pages now; what must add up there is in tests\pages\<pack>.checks.psd1 (Sums entries), run by tests\Test-<Pack>Dashboards.ps1.
$script:MggSumPairs = @(
    @{ Dash = 'sites-overview.json'; Panel = 'Scan health: non-personal sites'; PerRow = $true; Total = "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Kind <> 'Personal'" }
    @{ Dash = 'sites-exposure.json'; Panel = 'Scan health of the two feeds'; PerRow = $true; Total = "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Kind <> 'Personal'" }
    @{ Dash = 'sites-overview.json'; Panel = 'Sites by kind'; Total = "SELECT COUNT(*) AS N FROM Site_Inventory" }
    @{ Dash = 'sites-ownership.json'; Panel = 'Owner scan status'; Total = "SELECT COUNT(*) AS N FROM Site_Inventory" }
    @{ Dash = 'sites-lifecycle.json'; Panel = 'Sites by lifecycle status'; Total = "SELECT COUNT(*) AS N FROM Site_Inventory" }
    @{ Dash = 'sites-sharing.json'; Panel = 'Sites by external sharing setting'; Total = "SELECT COUNT(*) AS N FROM Site_Inventory" }
    @{ Dash = 'sites-sharing.json'; Panel = 'Group-connected sites by group visibility'; Total = "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Kind = 'Group-connected'" }
    @{ Dash = 'groups-overview.json'; Panel = 'Groups by kind'; Total = "SELECT COUNT(*) AS N FROM Group_Directory" }
    @{ Dash = 'groups-overview.json'; Panel = 'Groups by number of members'; Total = "SELECT COUNT(*) AS N FROM Group_Inventory" }
    @{ Dash = 'apps-unused.json'; Panel = 'Status (applications + service principals without an application)'; Total = "SELECT COUNT(*) AS N FROM App_Unused WHERE Origin IN (${origin:sqlstring})" }
    @{ Dash = 'apps-overview.json'; Panel = 'Service principals by origin'; Total = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL" }
    @{ Dash = 'licences-overview.json'; Panel = 'Largest departments'; Total = "SELECT COUNT(DISTINCT UserId) AS N FROM Licence_Assignment WHERE SkuPartNumber IN (${licence:sqlstring})" }
    @{ Dash = 'retention-calendar.json'; Panels = @('Due now', 'Due in the next 12 months', 'Later than 12 months', 'Never released'); Total = "SELECT c.HeldBytes - w.ImplausibleBytes AS N FROM Retention_Counter c, Retention_WhatIfTotal w WHERE w.Scenario = 'In force'"; Reason = 'the held bytes without those whose dates are implausible (the Not projected card counts items, not bytes)' }
)
function Test-MggSumPairs($Dashboard, [string]$Name, [scriptblock]$RunQuery, $Values) {
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($pr in @($script:MggSumPairs | Where-Object { $_.Dash -eq $Name })) {
        $total = [double]@(& $RunQuery (Expand-GfQuery $pr.Total $Values 0 4102444800000))[0].N
        $sums = @()
        if ($pr.Panels) {
            $s = 0.0
            foreach ($t in $pr.Panels) {
                $p = @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.title -like "$t*" })[0]
                if (-not $p) { $b.Add("R1 $Name : the declared card '$t' does not exist"); continue }
                $r = @(& $RunQuery (Expand-GfQuery ([string]$p.targets[0].rawQueryText) $Values 0 4102444800000))
                if ($r.Count) { foreach ($c in $r[0].PSObject.Properties) { if ($c.Value -is [ValueType]) { $s += [double]$c.Value } } }
            }
            $sums = @($s); $label = ($pr.Panels -join ' + ')
        } else {
            $p = @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.title -like "$($pr.Panel)*" })[0]
            if (-not $p) { $b.Add("R1 $Name : the declared panel '$($pr.Panel)' does not exist"); continue }
            $rows = @(& $RunQuery (Expand-GfQuery ([string]$p.targets[0].rawQueryText) $Values 0 4102444800000))
            $label = $p.title
            if ($pr.PerRow) { $sums = @($rows | ForEach-Object { $s = 0.0; foreach ($c in $_.PSObject.Properties) { if ($c.Name -ne 'Feed' -and $c.Name -ne 'Running' -and $c.Value -is [ValueType]) { $s += [double]$c.Value } }; $s }) }
            else { $s = 0.0; foreach ($r in $rows) { foreach ($c in $r.PSObject.Properties) { if ($c.Value -is [ValueType]) { $s += [double]$c.Value } } }; $sums = @($s) }
        }
        foreach ($sm in $sums) { if ([math]::Abs($sm - $total) -gt 0.5) { $b.Add("R1 $Name / $label : the parts add up to $sm, the total is $total; add a remainder segment") } }
    }
    @($b)
}

# L2 (rendered tiles): at most four cards in a row unless every title is short. A stat panel renders one tile per numeric field (per string field when its reduce is "all fields"),
# times its rows when it shows all values: count the tiles, not the panels. Panels that carry a single wide group of more than four tiles are allowed only in the allow-list.
$script:MggWideTiles = @{ 'groups-hygiene|Groups with each reason' = 'one query, one value per reason; splitting it needs a query per reason' }
function Test-MggTileRule($Dashboard, [string]$Name, [scriptblock]$RunQuery, $Values) {
    $b = [System.Collections.Generic.List[string]]::new()
    $bands = @($Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.gridPos -and $_.title -ne 'Data as of' -and $_.description -notmatch '^mgg-(table-note|nothing-chosen)$' } | Group-Object { $_.gridPos.y })
    foreach ($g in $bands) {
        $sum = 0
        foreach ($p in $g.Group) {
            $n = 1
            try {
                $rows = @(& $RunQuery (Expand-GfQuery ([string]$p.targets[0].rawQueryText) $Values 0 4102444800000))
                if ($rows.Count) {
                    $allf = $p.options.reduceOptions.fields -eq '/.*/'
                    $n = 0; foreach ($col in @($rows[0].PSObject.Properties.Name)) { if ($col -eq 'time') { continue }; $v = @($rows | ForEach-Object { $_.$col } | Where-Object { $null -ne $_ }); if ($allf -or @($v | Where-Object { $_ -isnot [string] }).Count -eq $v.Count) { $n++ } }
                    if ($p.options.reduceOptions.values) { $n *= $rows.Count }
                    $n = [math]::Max(1, $n)
                }
            } catch { }
            $sum += $n
        }
        if ($sum -gt 4 -and @($g.Group | Where-Object { ([string]$_.title).Length -gt 14 }).Count -gt 0 -and -not ($g.Group | Where-Object { $script:MggWideTiles.ContainsKey((($Name -replace '\.json$', '') + '|' + $_.title)) })) { $b.Add("L2 $Name : $sum rendered cards in one row (a stat panel with several values is several cards)") }
    }
    @($b)
}

# N4 (a filter that matches nothing): in a state where every variable has a value that matches nothing, no stat that reads a variable renders a number (a count over an empty
# selection is 0, and a coloured 0 reads as an answer). The query returns no row, so the card says "nothing matches the filter" in words. Allow-list: page|panel with the reason.
$script:MggNoMatchAllow = @{}
function Get-MggNoMatchValues($Dashboard) {
    $v = @{}
    foreach ($t in @($Dashboard.templating.list)) { if ($t.type -in 'query', 'custom', 'textbox') { $v[[string]$t.name] = @('zz no such value') } }
    $v
}
function Test-MggNoMatchRule($Dashboard, [string]$Name, [scriptblock]$RunQuery) {
    $b = [System.Collections.Generic.List[string]]::new()
    $vals = Get-MggNoMatchValues $Dashboard
    foreach ($p in @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.type -eq 'stat' -and $_.title -ne 'Data as of' -and $_.description -notmatch '^mgg-(table-note|nothing-chosen)$' })) {
        $q = [string]$p.targets[0].rawQueryText
        if ($q -notmatch '\$\{\w+') { continue }
        if ($script:MggNoMatchAllow.ContainsKey(($Name -replace '\.json$', '') + '|' + $p.title)) { continue }
        try { $rows = @(& $RunQuery (Expand-GfQuery $q $vals 0 4102444800000)) } catch { continue }
        foreach ($r in $rows) { foreach ($col in $r.PSObject.Properties) { if ($col.Name -ne 'time' -and $null -ne $col.Value -and $col.Value -isnot [string]) { $b.Add("N4 $Name / $($p.title) : renders the number $($col.Value) when the filter matches nothing; return no row so the card says so in words"); break } } }
    }
    @($b)
}

# R1 (a breakdown next to its total adds up on screen): each pair declares a breakdown query and the total query; the breakdown (summed over its numeric columns, per row when
# PerRow) must equal the total, so a "not visited" / "not in the scan" / "other" remainder is part of the breakdown. Pairs: dashboard | breakdown panel | total SQL.
$script:MggSumPairs = @(
    @{ Dash = 'sites-overview.json'; Panel = 'Scan health: non-personal sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")'; PerRow = $true; Total = "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Kind <> 'Personal'" }
    @{ Dash = 'sites-exposure.json'; Panel = 'Scan health of the two feeds: sites visited, waiting, failed (the rest of the non-personal sites is "Not in the scan")'; PerRow = $true; Total = "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Kind <> 'Personal'" }
    @{ Dash = 'sites-overview.json'; Panel = 'Sites by kind'; PerRow = $false; Total = "SELECT COUNT(*) AS N FROM Site_Inventory" }
    @{ Dash = 'groups-overview.json'; Panel = 'Groups by kind'; PerRow = $false; Total = "SELECT COUNT(*) AS N FROM Group_Directory" }
)
function Test-MggSumPairs($Dashboard, [string]$Name, [scriptblock]$RunQuery, $Values) {
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($pr in @($script:MggSumPairs | Where-Object { $_.Dash -eq $Name })) {
        $p = @(Get-MggRuleFlatPanels $Dashboard.panels | Where-Object { $_.title -eq $pr.Panel })[0]
        if (-not $p) { $b.Add("R1 $Name : the declared panel '$($pr.Panel)' does not exist"); continue }
        $rows = @(& $RunQuery (Expand-GfQuery ([string]$p.targets[0].rawQueryText) $Values 0 4102444800000))
        $total = [double]@(& $RunQuery $pr.Total)[0].N
        $sums = if ($pr.PerRow) { @($rows | ForEach-Object { $s = 0.0; foreach ($c in $_.PSObject.Properties) { if ($c.Name -ne 'Feed' -and $c.Name -ne 'Running' -and $c.Value -is [ValueType]) { $s += [double]$c.Value } }; $s }) } else { @([double](($rows | ForEach-Object { $s = 0.0; foreach ($c in $_.PSObject.Properties) { if ($c.Value -is [ValueType]) { $s += [double]$c.Value } }; $s } | Measure-Object -Sum).Sum)) }
        foreach ($sm in $sums) { if ([math]::Abs($sm - $total) -gt 0.5) { $b.Add("R1 $Name / $($p.title) : the parts add up to $sm, the total is $total; add a remainder segment") } }
    }
    @($b)
}
