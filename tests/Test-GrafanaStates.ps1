<#
.SYNOPSIS  Grafana interpolation, the rule for "All", the JSON types the data source plugin fixes, and every panel of every dashboard run under every variable state.
READS:  reports\*\grafana\*.json, tools\lib\GrafanaInterpolation.ps1, tools\Test-MggDashboardQueries.ps1, tools\New-MggDemoStore.ps1, src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: a temporary demo store and temporary dashboards/databases under $env:TEMP, removed at the end. No Grafana, no network, no tenant.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when the pack is switched, else grafana, never both
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0
}
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-gfstates-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    # ---------------------------------------------------------------- I1 the interpolation does what Grafana documents
    $q = "('*' IN (`${v:sqlstring}) OR Col IN (`${v:sqlstring}))"
    $all = New-GfAll "'*'" @('a', 'b')
    Check "I1 custom allValue '*' is inserted raw: ('*' IN ('*') OR Col IN ('*'))" ((Expand-GfQuery $q @{ v = $all }) -ceq "('*' IN ('*') OR Col IN ('*'))")
    Check 'I1 the OLD allValue * is inserted raw too, with no quotes: ... IN (*) (what Grafana really sends)' ((Expand-GfQuery $q @{ v = (New-GfAll '*' @('a')) }) -ceq "('*' IN (*) OR Col IN (*))")
    Check 'I1 without a custom allValue, All is every option, quoted and comma-joined' ((Expand-GfQuery 'x IN (${v:sqlstring})' @{ v = (New-GfAll '' @('a', "o'b")) }) -ceq "x IN ('a','o''b')")
    Check 'I1 one value: quoted; two values: quoted and comma-joined' ((Expand-GfQuery 'x IN (${v:sqlstring})' @{ v = @('a') }) -ceq "x IN ('a')" -and (Expand-GfQuery 'x IN (${v:sqlstring})' @{ v = @('a', 'b') }) -ceq "x IN ('a','b')")
    Check 'I1 :raw does nothing (no quotes); no format: one value as it is, several as {a,b}' ((Expand-GfQuery '${v:raw}' @{ v = @('a') }) -ceq 'a' -and (Expand-GfQuery '${v}' @{ v = @('a', 'b') }) -ceq '{a,b}' -and (Expand-GfQuery '$v' @{ v = @('a') }) -ceq 'a')
    Check 'I1 a custom allValue is raw for every format, even :sqlstring (no quoting is added)' ((Expand-GfQuery '${v:sqlstring}|${v:raw}|${v}' @{ v = (New-GfAll 'ALL' @('a')) }) -ceq 'ALL|ALL|ALL')
    Check 'I1 $__from and $__to are only replaced when given, other $__ names stay' ((Expand-GfQuery '$__from $__to $__x' @{} 5 6) -ceq '5 6 $__x')
    $threw = $false; try { $null = Expand-GfQuery '${v:queryparam}' @{ v = @('a') } } catch { $threw = $true }
    Check 'I1 a format that is not modelled is an error, not a guess' $threw

    # ---------------------------------------------------------------- R1 the rule for All, on every dashboard in the repository, plus the JSON types of the targets
    $files = @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet)      # one set per pack: a switched pack is read from grafana-generated
    $badRules = [System.Collections.Generic.List[string]]::new(); $nVars = 0; $nAllValue = 0; $nTargets = 0; $badType = 0
    $dash = @{}
    foreach ($f in $files) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100; $dash[$f.Name] = $d
        foreach ($b in @(Test-GfDashboardRules $d)) { if ($b) { $badRules.Add("$($f.Name): $b") } }
        $nVars += @($d.templating.list | Where-Object { $_.includeAll }).Count; $nAllValue += @($d.templating.list | Where-Object { $_.allValue }).Count
        foreach ($p in @(Get-GfFlatPanels $d.panels)) { foreach ($t in @($p.targets)) { if ($t -and $t.PSObject.Properties['rawQueryText']) { $nTargets++ } } }
    }
    Check "R1 all $($files.Count) dashboards: every custom allValue is exactly '*' (quoted), only used as ('*' IN (`${v:sqlstring}) OR ...), every variable defined, target JSON types right" ($badRules.Count -eq 0 -and $files.Count -ge 70) (($badRules | Select-Object -First 4) -join ' | ')
    Check "R1 the rule is exercised: includeAll variables and custom allValues exist ($nVars includeAll, $nAllValue with allValue, $nTargets targets checked)" ($nVars -gt 40 -and $nAllValue -ge 8 -and $nTargets -gt 800)
    Check 'R1 every allValue in the repository is the literal text '' *'' (3 characters)' (@($files | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | Select-String -Pattern '"allValue": "([^"]*)"' -AllMatches } | ForEach-Object { $_.Matches } | Where-Object { $_.Groups[1].Value -ne "'*'" }).Count -eq 0)

    # ---------------------------------------------------------------- R2 the old pattern is detected, by the rule and by the tool running the queries
    $oldDash = [ordered]@{
        title = 'old'; uid = 'old-pattern'; schemaVersion = 39; time = @{ from = 'now-30d'; to = 'now' }
        templating = @{ list = @(
            @{ type = 'datasource'; name = 'ds'; query = 'frser-sqlite-datasource' }
            @{ type = 'query'; name = 'app'; query = 'SELECT Id AS __value, Name AS __text FROM T ORDER BY Name'; multi = $true; includeAll = $true; allValue = '*'; current = @{ text = @('All'); value = @('$__all') } }) }
        panels = @(@{ id = 1; type = 'stat'; title = 'How many'; targets = @(@{ refId = 'A'; queryType = 'table'; timeColumns = @()
            rawQueryText = 'SELECT COUNT(*) AS n FROM T WHERE (''*'' IN (${app:sqlstring}) OR Id IN (${app:sqlstring}))'; queryText = 'SELECT COUNT(*) AS n FROM T WHERE (''*'' IN (${app:sqlstring}) OR Id IN (${app:sqlstring}))' }) })
    }
    $dbp = Join-Path $tmp 'tiny.db'
    $st = Open-MggStore -Path $dbp -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $st -Sql 'CREATE TABLE T (Id TEXT, Name TEXT)'; $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO T VALUES ('a1','Alpha'),('b2','Beta'),('c3','Gamma')" } finally { Close-MggStore -Store $st }
    function Write-Dash([string]$Pack, $Obj) { $dir = Join-Path $tmp "$Pack\x\grafana"; $null = New-Item -ItemType Directory -Force -Path $dir; [IO.File]::WriteAllText((Join-Path $dir 'x.json'), ($Obj | ConvertTo-Json -Depth 20), [Text.UTF8Encoding]::new($false)); Join-Path $tmp $Pack }
    $oldRoot = Write-Dash 'old' $oldDash
    $newDash = ($oldDash | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable -Depth 20); $newDash.templating.list[1].allValue = "'*'"
    $newRoot = Write-Dash 'new' $newDash
    $tool = Join-Path $root 'tools\Test-MggDashboardQueries.ps1'
    $o = & pwsh -NoProfile -File $tool -Local -Database $dbp -DriverPath $DriverPath -ReportsPath $oldRoot 2>&1 | Out-String
    $oldExit = $LASTEXITCODE
    Check 'R2 the tool FAILS on the old pattern (allValue * with :sqlstring): exit code not 0' ($oldExit -gt 0) "exit $oldExit : $o"
    Check 'R2 the tool shows the SQL error Grafana would show: near "*": syntax error, for the All state' ($o -match 'near "\*": syntax error' -and $o -match 'RULE') $o
    $o = & pwsh -NoProfile -File $tool -Local -Database $dbp -DriverPath $DriverPath -ReportsPath $newRoot 2>&1 | Out-String
    Check "R2 the same dashboard with allValue '*' passes, in all states (default, one, All, ...)" ($LASTEXITCODE -eq 0 -and $o -match 'panels x variable states executed: [4-9]') "exit $LASTEXITCODE : $o"
    $st = Get-GfStates ([pscustomobject]($newDash | ConvertTo-Json -Depth 20 | ConvertFrom-Json)) { param($sql) $s2 = Open-MggStore -Path $dbp -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s2 -Sql $sql) } finally { Close-MggStore -Store $s2 } }
    # R3 negative control for the cursor budget: a panel query that opens more cursors than the budget makes the tool fail with a "cursors:" rule
    $one = (1..60 | ForEach-Object { "T t$_" }) -join ' CROSS JOIN '; $sel = "SELECT 1 FROM $one WHERE t1.Id = 'none'"; $wide = (1..6 | ForEach-Object { $sel }) -join ' UNION ALL '   # nothing matches the first table, so the joins never run, but every table is opened
    $curDash = @{ title = 'cursors'; uid = 'cursors1'; templating = @{ list = @() }; panels = @(@{ id = 1; type = 'stat'; title = 'Too wide'; targets = @(@{ refId = 'A'; queryType = 'table'; timeColumns = @(); rawQueryText = "SELECT COUNT(*) AS n FROM ($wide)"; queryText = "SELECT COUNT(*) AS n FROM ($wide)" }) }) }
    $curRoot = Write-Dash 'cur' $curDash
    $o = & pwsh -NoProfile -File $tool -Local -Database $dbp -DriverPath $DriverPath -ReportsPath $curRoot 2>&1 | Out-String
    Check 'R3 a panel query that opens more cursors than the budget (320) fails the tool with a cursors rule' ($LASTEXITCODE -gt 0 -and $o -match 'RULE\s+cursors: .*Too wide') $o
    Check 'R2 the states cover default, one value, All, two values' ((@($st | ForEach-Object { $_.Name }) | Sort-Object) -join ',' -eq 'all,app=All,default,one,pair') ((@($st | ForEach-Object { $_.Name }) | Sort-Object) -join ',')

    # ---------------------------------------------------------------- S1 G2: the plugin's JSON types
    $t1 = [pscustomobject]@{ refId = 'A'; queryType = 'time series'; timeColumns = 'time'; rawQueryText = 'x'; queryText = 'x' }
    $t2 = [pscustomobject]@{ refId = 'A'; queryType = 'time series'; timeColumns = @('time'); rawQueryText = 'x'; queryText = 'x' }
    $t3 = [pscustomobject]@{ refId = 'A'; queryType = 'table'; timeColumns = @(); rawQueryText = 'x'; queryText = 'y' }
    Check 'S1 timeColumns "time" (a string) is detected as wrong; ["time"] and [] are right; queryText must equal rawQueryText' (@((Test-GfTargetSchema $t1)).Count -eq 1 -and @((Test-GfTargetSchema $t2)).Count -eq 0 -and @((Test-GfTargetSchema $t3)).Count -eq 1)
    $types = @{}; $tcAll = 0
    foreach ($f in $files) { foreach ($p in @(Get-GfFlatPanels $dash[$f.Name].panels)) { foreach ($t in @($p.targets)) { if ($t -and $t.PSObject.Properties['timeColumns']) { $tcAll++; if ($t.timeColumns -is [string]) { $types[$f.Name] = 1 } } } } }
    Check "S1 every target (in $tcAll) of the data source has timeColumns as an array of strings" ($types.Count -eq 0 -and $tcAll -gt 800) (($types.Keys) -join ',')
    $kinds = @($files | ForEach-Object { foreach ($p in @(Get-GfFlatPanels $dash[$_.Name].panels)) { foreach ($t in @($p.targets)) { if ($t) { [string]$t.queryType } } } } | Select-Object -Unique)
    Check 'S1 queryType is only "table" or "time series"' (@($kinds | Where-Object { $_ -notin 'table', 'time series' }).Count -eq 0) ($kinds -join ',')

    # ---------------------------------------------------------------- X1 every panel of every dashboard under every variable state, on a demo store
    if (-not $DemoDb) {
        $DemoDb = Join-Path $tmp 'demo.db'
        $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale 0.5 -DriverPath $DriverPath 2>&1 | Out-String
        Check 'X1 a small demo store is built' ((Test-Path -LiteralPath $DemoDb) -and $LASTEXITCODE -eq 0) $o
    }
    if (Test-Path -LiteralPath $DemoDb) {
        $o = & pwsh -NoProfile -File $tool -Local -Database $DemoDb -DriverPath $DriverPath 2>&1 | Out-String
        $m = [regex]::Match($o, 'panels x variable states executed: (\d+) \((\d+) panels\); rule breaches: (\d+)')
        Write-Host ($o -split "`r?`n" | Where-Object { $_ -match '^(TOTAL|panels x)' })
        Check 'X1 every dashboard, every panel, every variable state (default, one, All, two, mixed) runs without an error on the demo store' ($LASTEXITCODE -eq 0 -and $m.Success -and $m.Groups[3].Value -eq '0') ((($o -split "`r?`n") | Where-Object { $_ -match '^(FAIL|RULE)' } | Select-Object -First 5) -join ' | ')
        # the budget is measured on a store with EVERY pack installed (the demo store), for every dashboard of every pack, home included: a contract view such as Mgg_Action grows with each installed pack
        $packsRun = @([regex]::Matches($o, '(?m)^(\S+)\s+\d+\s+\d+\s+\d+\s+(\d+)\s*$') | Where-Object { $_.Groups[1].Value -ne 'TOTAL' } | ForEach-Object { $_.Groups[1].Value })
        $packsWith = @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet | ForEach-Object { $_.Directory.Parent.Name } | Select-Object -Unique)
        Write-Host ('INFO  highest panel cost per pack: ' + ((@([regex]::Matches($o, '(?m)^(\S+)\s+\d+\s+\d+\s+\d+\s+(\d+)\s*$') | ForEach-Object { $_.Groups[1].Value + ' ' + $_.Groups[2].Value })) -join ', '))
        Check 'X1b the run covers every pack that has dashboards, home included, and prints the highest cost of each' (@($packsWith | Where-Object { $_ -notin $packsRun }).Count -eq 0 -and $packsWith -contains 'home') (($packsWith -join ',') + ' / ' + ($packsRun -join ','))
        Check 'X1 a substantial number of panel x state pairs ran' ($m.Success -and [int]$m.Groups[1].Value -gt 3000 -and [int]$m.Groups[2].Value -gt 800) $m.Value
    }

    # ---------------------------------------------------------------- Q1 the product rules (tools\lib\DashboardRules.ps1): the rules catch what they are meant to, and all dashboards keep them on the demo store
    . (Join-Path $root 'tools\lib\DashboardRules.ps1')
    $badStat = [pscustomobject]@{ panels = @([pscustomobject]@{ type = 'stat'; title = 'Failed'; targets = @(); fieldConfig = [pscustomobject]@{ defaults = [pscustomobject]@{ noValue = '0'; mappings = @(); unit = 'percent'; decimals = 0; thresholds = [pscustomobject]@{ steps = @([pscustomobject]@{ color = '#0aac23'; value = $null }) } }; overrides = @() } }) }
    $br = @(Test-MggStaticRules $badStat 'x.json')
    Check 'Q1 a stat with noValue 0, no grey null mapping, a green base and a percent with decimals 0 is caught (N1, N2, N3, P1)' (@($br | Where-Object { $_ -like 'N1*' }).Count -eq 1 -and @($br | Where-Object { $_ -like 'N2*' }).Count -eq 1 -and @($br | Where-Object { $_ -like 'N3*' }).Count -eq 1 -and @($br | Where-Object { $_ -like 'P1*' }).Count -ge 1) ($br -join ' | ')
    $badTab = [pscustomobject]@{ panels = @([pscustomobject]@{ type = 'table'; title = 'T'; gridPos = [pscustomobject]@{ h = 6 }; fieldConfig = [pscustomobject]@{ defaults = [pscustomobject]@{ decimals = 0; unit = 'locale' }; overrides = @() }
        targets = @([pscustomobject]@{ rawQueryText = "SELECT 1.5 AS Fill, 99.97 AS ""Share %"" UNION ALL SELECT 2, 3 UNION ALL SELECT 3,3 UNION ALL SELECT 4,3 UNION ALL SELECT 5,3 UNION ALL SELECT 6,3 UNION ALL SELECT 7,3" }) }) }
    $runT = { param($sql) $s2 = Open-MggStore -Path $dbp -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s2 -Sql $sql) } finally { Close-MggStore -Store $s2 } }
    $br = @(Test-MggDataRules $badTab 'x.json' $runT @{})
    Check 'Q1 fractions with decimals 0 (P4), a share that would show as 100.0 (P5), a share without the percent unit (P2) and a table shorter than its rows without the "Showing the first N of M" line (T1) are caught' (@($br | Where-Object { $_ -like 'P4*' }).Count -ge 1 -and @($br | Where-Object { $_ -like 'P5*' }).Count -eq 1 -and @($br | Where-Object { $_ -like 'P2*' }).Count -ge 1 -and @($br | Where-Object { $_ -like 'T1*' }).Count -eq 1) ($br -join ' | ')
    if (Test-Path -LiteralPath $DemoDb) {
        $stq = Open-MggStore -Path $DemoDb -DriverPath $DriverPath -ReadOnly
        try {
            $runQ = { param($sql) @(Invoke-MggQuery -Store $stq -Sql $sql) }
            $allBr = [System.Collections.Generic.List[string]]::new()
            $vdefs = Get-MggViewDefinitions $root; $t2f = @{}
            foreach ($r in @(Invoke-MggQuery -Store $stq -Sql 'SELECT Feed, TableName FROM FeedTable')) { $k = ([string]$r.TableName).ToLowerInvariant(); if (-not $t2f.ContainsKey($k)) { $t2f[$k] = @() }; $t2f[$k] += [string]$r.Feed }
            foreach ($f in $files) {
                $dd = $dash[$f.Name]
                foreach ($x in @(Test-MggStaticRules $dd $f.Name)) { $allBr.Add($x) }
                foreach ($x in @(Test-MggDataAsOfRule $dd $f.Name $vdefs $t2f)) { $allBr.Add($x) }
                $stt = @(Get-GfStates $dd $runQ | Where-Object { $_.Name -eq 'default' })
                if ($stt.Count) { foreach ($x in @(Test-MggDataRules $dd $f.Name $runQ $stt[0].Values)) { $allBr.Add($x) }; foreach ($x in @(Test-MggTileRule $dd $f.Name $runQ $stt[0].Values)) { $allBr.Add($x) }; foreach ($x in @(Test-MggNoMatchRule $dd $f.Name $runQ)) { $allBr.Add($x) }; if ($stt.Count) { foreach ($x in @(Test-MggSumPairs $dd $f.Name $runQ $stt[0].Values)) { $allBr.Add($x) } } }
            }
            Check "Q1 all $($files.Count) dashboards on the demo store keep the product rules: no-data stats read as words and grey, shares have one decimal and the percent unit and never show 100 when not full, percent axes run 0 to 100, charts of whole numbers have no decimals, GB and GiB match their divisor, money carries its currency, Data as of is one definition (oldest, newest, oldest source; the feeds are those the page reads), tables are as high as their rows or say how many of how many" ($allBr.Count -eq 0) (($allBr | Select-Object -First 5) -join ' | ')

            # ---------------------------------------------------------------- Q2 the GENERATED pages, judged directly (a pack's dashboards are read from grafana-generated only once the pack is switched, so Q1 does not see them)
            # D1 must hold on every generated page: "Data as of" is one panel with the three fields, and the feeds it lists are the feeds the page's queries read (derived by the generator from the kept table
            # Mgg_ViewFeedState). Every other rule is run too and REPORTED, not failed: the list says what the generator still has to learn before a pack is switched.
            $genFiles = @(Get-ChildItem -Path (Join-Path $root 'reports\*\grafana-generated\*.json') -ErrorAction SilentlyContinue | Sort-Object FullName)
            $genBr = [System.Collections.Generic.List[string]]::new(); $genD1 = [System.Collections.Generic.List[string]]::new()
            foreach ($f in $genFiles) {
                $dd = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
                foreach ($x in @(Test-MggDataAsOfRule $dd $f.Name $vdefs $t2f)) { $genD1.Add($x) }
                foreach ($x in @(Test-MggStaticRules $dd $f.Name)) { $genBr.Add($x) }
                $stt = @(Get-GfStates $dd $runQ | Where-Object { $_.Name -eq 'default' })
                if ($stt.Count) { foreach ($x in @(Test-MggDataRules $dd $f.Name $runQ $stt[0].Values)) { $genBr.Add($x) }; foreach ($x in @(Test-MggTileRule $dd $f.Name $runQ $stt[0].Values)) { $genBr.Add($x) }; foreach ($x in @(Test-MggNoMatchRule $dd $f.Name $runQ)) { $genBr.Add($x) }; foreach ($x in @(Test-MggSumPairs $dd $f.Name $runQ $stt[0].Values)) { $genBr.Add($x) } }
            }
            Check "Q2 rule D1 (Data as of) holds on all $($genFiles.Count) generated pages: one panel, three fields, and the feeds it lists are the feeds the page's queries read" ($genFiles.Count -ge 3 -and $genD1.Count -eq 0) (($genD1 | Select-Object -First 3) -join ' | ')
            Write-Host "INFO  Q2 the other rules on the generated pages (reported, not failed): $($genBr.Count) breaches"
            foreach ($g in @($genBr | Group-Object { ([string]$_ -split ' ')[0] } | Sort-Object Name)) { Write-Host ("INFO  Q2 {0}: {1}  e.g. {2}" -f $g.Name, $g.Count, ([string]$g.Group[0]).Substring(0, [Math]::Min(230, ([string]$g.Group[0]).Length))) }
        } finally { Close-MggStore -Store $stq }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
# ---- the writing rules of docs\dashboard-writing.md, shown on fixtures: "first N of M" is a note under the table, never a row; a figure over a filter that matches nothing says words, never a number
function FxStat([string]$Title, [string]$Sql, [string]$Desc = '') { [pscustomobject]@{ type = 'stat'; title = $Title; description = $Desc; gridPos = [pscustomobject]@{ x = 0; y = 0; w = 6; h = 4 }; fieldConfig = [pscustomobject]@{ defaults = [pscustomobject]@{ noValue = 'nothing matches'; unit = 'locale'; decimals = 0 } }; options = [pscustomobject]@{ reduceOptions = [pscustomobject]@{ fields = '' } }; targets = @([pscustomobject]@{ rawQueryText = $Sql }) } }
function FxTable([string]$Sql, $Grid) { [pscustomobject]@{ type = 'table'; title = 'T'; description = ''; gridPos = $Grid; fieldConfig = [pscustomobject]@{ defaults = [pscustomobject]@{ unit = 'locale'; decimals = 0 }; overrides = @() }; options = [pscustomobject]@{}; targets = @([pscustomobject]@{ rawQueryText = $Sql }) } }
$rowsOver = { param($sql) 1..30 | ForEach-Object { [pscustomobject]@{ Name = "row $_" } } }
$noteRows = { param($sql) @(1..30 | ForEach-Object { [pscustomobject]@{ Name = "row $_" } }) + @([pscustomobject]@{ Name = 'Showing the first 30 of 99 rows' }) }
$tg = [pscustomobject]@{ x = 0; y = 0; w = 24; h = 8 }
$fxNo = [pscustomobject]@{ panels = @((FxTable 'SELECT 1' $tg)); templating = [pscustomobject]@{ list = @() } }
$fxYes = [pscustomobject]@{ panels = @((FxTable 'SELECT 1' $tg), (FxStat '' 'SELECT 1' 'mgg-table-note' | ForEach-Object { $_.gridPos = [pscustomobject]@{ x = 0; y = 8; w = 24; h = 2 }; $_ })); templating = [pscustomobject]@{ list = @() } }
Check 'T1 a table with more rows than it shows and no note panel under it is a breach' (@(Test-MggDataRules $fxNo 'fx.json' $rowsOver @{} | Where-Object { $_ -match '^T1 ' }).Count -eq 1)
Check 'T1 the note panel (description mgg-table-note) directly under the table clears it' (@(Test-MggDataRules $fxYes 'fx.json' $rowsOver @{} | Where-Object { $_ -match '^T1 ' }).Count -eq 0)
Check 'T2 a "Showing the first N of M rows" line that is a row of the result is a breach, whatever sits under the table' (@(Test-MggDataRules $fxYes 'fx.json' $noteRows @{} | Where-Object { $_ -match '^T2 ' }).Count -eq 1)
$fxTot = [pscustomobject]@{ panels = @((FxTable 'SELECT 1' $tg), ([pscustomobject]@{ type = 'table'; title = ''; description = 'mgg-table-total'; gridPos = [pscustomobject]@{ x = 0; y = 8; w = 24; h = 2 }; fieldConfig = [pscustomobject]@{ defaults = [pscustomobject]@{ unit = 'locale'; decimals = 0 }; overrides = @() }; options = [pscustomobject]@{}; targets = @([pscustomobject]@{ rawQueryText = 'SELECT 1 AS x' }) }), (FxStat '' 'SELECT 1' 'mgg-table-note' | ForEach-Object { $_.gridPos = [pscustomobject]@{ x = 0; y = 10; w = 24; h = 2 }; $_ })); templating = [pscustomobject]@{ list = @() } }
Check 'T1 a totals row (mgg-table-total) between the table and its note is allowed: the note sits under the totals' (@(Test-MggDataRules $fxTot 'fx.json' { param($sql) if ($sql -match 'AS x') { @([pscustomobject]@{ x = 1 }) } else { 1..30 | ForEach-Object { [pscustomobject]@{ Name = "row $_" } } } } @{} | Where-Object { $_ -match '^T1 ' }).Count -eq 0)
$fxN4 = [pscustomobject]@{ panels = @((FxStat 'People' 'SELECT COUNT(*) AS N FROM T WHERE x IN (${v:sqlstring})')); templating = [pscustomobject]@{ list = @([pscustomobject]@{ type = 'query'; name = 'v' }) } }
Check 'N4 a count that renders a number when the filter matches nothing is a breach (it must say words: nothing matches)' (@(Test-MggNoMatchRule $fxN4 'fx.json' { param($sql) @([pscustomobject]@{ N = 0 }) }).Count -eq 1)
Check 'N4 the same card that returns no row when the filter matches nothing is clean' (@(Test-MggNoMatchRule $fxN4 'fx.json' { param($sql) @() }).Count -eq 0)
Check 'N4 a words value (a string) is clean: a source that is not collected, or a filter that matches nothing, says words' (@(Test-MggNoMatchRule $fxN4 'fx.json' { param($sql) @([pscustomobject]@{ N = 'nothing matches' }) }).Count -eq 0)
Write-Host ''
Write-Host "Test-GrafanaStates: $script:pass passed, $script:fail failed"
exit $script:fail
