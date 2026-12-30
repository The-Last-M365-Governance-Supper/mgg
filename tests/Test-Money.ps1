<#
.SYNOPSIS  Money has a currency (docs\reports.md, "Money"): every column of a view of a pack (all twelve) and of the engine that holds money has a currency column
           in the same view, a sum is never formed across currencies, and a cost typed by the customer in a setup table (Setup_Exception) is the customer's figure: shown with its currency and its source,
           never added to money the engine computes.
           A: on a store with the packs installed, every view with a column named like money (price, cost, spend, saving, per year ...) has a Currency column beside it (a short allow-list of columns that only say
              HOW MANY units: the licences pack counts seats).
           B: static: no view or dashboard query puts the customer's cost (Mgg_ExceptionState.Cost, Setup_Exception) next to or into a sum of engine money; no dashboard query of a pack sums a money column without
              grouping by Currency.
           C: controls: a planted money column with no currency is found; a planted sum across currencies is found; the cost of an exception without a currency is refused at load (Test-FindingLoop.ps1 D4b reads it too).
READS:  reports\*, src\sql\schema.sql, notify\views.sql, src\Install-MggReport.ps1, the SQLite driver in lib\sqlite.
WRITES: one temporary store with the packs installed under $env:TEMP, removed at the end. Invented data; nothing touches a tenant. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

# ---------------------------------------------------------------- the rules, as functions (so the controls can run them on planted text)
$moneyName = [regex]::new('(?i)(price|cost|spend(?!ed)|saving|PerYear|PerMonth)')
# columns whose name says money but that hold a COUNT or a text: kept short on purpose. Units to buy are seats, not money; the pack names Cost3M ... only when it can price them.
$notMoney = @('UnitsToBuy3M', 'UnitsToBuy6M', 'UnitsToBuy12M', 'Priced', 'PriceSource', 'HasPrice', 'NotPricedReason', 'Source', 'CostSource', 'OnDoNotDeleteList', 'OnDoNotDeleteRows', 'ReclaimCost', 'HasCost', 'SeatsNoPrice', 'UnusedNoPrice')      # the last two: Copilot_Totals counts the seats that have no price
function Get-MoneyBreaks($Columns) {
    # $Columns: the column names of ONE view
    $c = @($Columns)
    $money = @($c | Where-Object { $moneyName.IsMatch($_) -and $_ -notin $notMoney })
    if ($money.Count -gt 0 -and -not @($c | Where-Object { $_ -match '(?i)currency' }).Count) { return "money column(s) $($money -join ', ') with no Currency column" }
    $null
}
function Get-SumBreaks([string]$Query) {
    # a SUM of a money column in a dashboard query without GROUP BY ... Currency (or a WHERE on one currency)
    $b = [System.Collections.Generic.List[string]]::new()
    foreach ($m in [regex]::Matches($Query, '(?is)SUM\(\s*(?:[\w]+\.)?(\w*(?:PerYear|Price|Cost|Spend|Saving)\w*)\s*\)')) {
        $col = $m.Groups[1].Value
        if ($Query -notmatch '(?is)GROUP\s+BY[^)]*\bCurrency\b|\bCurrency\s*=\s*''|PARTITION\s+BY[^)]*Currency') { $b.Add("SUM($col) without GROUP BY Currency") }
    }
    , $b
}
function Get-CustomerCostBreaks([string]$Text) {
    # the customer's cost (Setup_Exception, Mgg_ExceptionState/Row .Cost) in the same text as engine money
    $mixed = $Text -match '(?i)Mgg_Exception(State|Row)|Setup_Exception' -and $Text -match '(?i)\b(UnusedPerYear|ReclaimPerYear|PricePerYear|YearlyPrice|Licence_Cost|Licence_ReclaimCost|StoragePricePerGbYear)\b' -and $Text -match '(?i)\bCost\b'
    $mixed
}

# ---------------------------------------------------------------- C: the controls first (they need no store)
Check 'C1 control: a view with a price and no currency is found' ((Get-MoneyBreaks @('Scenario', 'PricePerYear')) -like '*no Currency column')
Check 'C2 control: the same view with a Currency column passes, and a view with no money column passes' ($null -eq (Get-MoneyBreaks @('Scenario', 'PricePerYear', 'Currency')) -and $null -eq (Get-MoneyBreaks @('Scenario', 'HeldBytes')))
Check 'C3 control: a sum of a money column across currencies is found, grouped by currency it passes' ((Get-SumBreaks 'SELECT SUM(UnusedPerYear) AS x FROM Licence_Cost').Count -eq 1 -and (Get-SumBreaks 'SELECT Currency, SUM(UnusedPerYear) AS x FROM Licence_Cost GROUP BY Currency').Count -eq 0)
Check 'C4 control: the customer''s cost in the same query as engine money is found, and the cost alone passes' ((Get-CustomerCostBreaks 'SELECT c.UnusedPerYear + e.Cost FROM Licence_Cost c, Mgg_ExceptionState e') -and -not (Get-CustomerCostBreaks 'SELECT e.Cost, e.Currency FROM Mgg_ExceptionState e'))

# ---------------------------------------------------------------- B: static scan of every dashboard query and view text
$texts = [System.Collections.Generic.List[object]]::new()
foreach ($p in Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory) {
    $v = Join-Path $p.FullName 'views.sql'; if (Test-Path -LiteralPath $v) { $texts.Add([pscustomobject]@{ Name = "reports/$($p.Name)/views.sql"; Text = [IO.File]::ReadAllText($v); Json = $false }) }
    $set = Get-MggPackDashboardSet -PackPath $p.FullName; foreach ($j in @($set.Files)) { $texts.Add([pscustomobject]@{ Name = "reports/$($p.Name)/$($set.Source)/$($j.Name)"; Text = [IO.File]::ReadAllText($j.FullName); Json = $true }) }
}
foreach ($f in 'src\sql\schema.sql', 'notify\views.sql') { $texts.Add([pscustomobject]@{ Name = $f.Replace('\', '/'); Text = [IO.File]::ReadAllText((Join-Path $root $f)); Json = $false }) }
$mix = [System.Collections.Generic.List[string]]::new()
foreach ($t in $texts) {
    $units = if ($t.Json) { @([regex]::Matches($t.Text, '"rawQueryText":\s*"((?:[^"\\]|\\.)*)"') | ForEach-Object { [regex]::Unescape($_.Groups[1].Value) }) } else { @($t.Text -split '(?m)^DROP VIEW') }
    foreach ($u in $units) { if (Get-CustomerCostBreaks $u) { $mix.Add($t.Name) } }
}
Check 'B1 no view of a pack, no notification view, no engine view and no dashboard query puts the customer''s exception cost next to engine money' ($mix.Count -eq 0 -and $texts.Count -gt 40) (($mix | Select-Object -Unique) -join ', ')
$sumBreaks = [System.Collections.Generic.List[string]]::new()
foreach ($t in @($texts | Where-Object { $_.Json })) {
    foreach ($q in [regex]::Matches($t.Text, '"rawQueryText":\s*"((?:[^"\\]|\\.)*)"')) {
        $query = [regex]::Unescape($q.Groups[1].Value)
        foreach ($b in (Get-SumBreaks $query)) { $sumBreaks.Add("$($t.Name): $b") }
    }
}
Check 'B2 no dashboard query sums a money column without grouping by Currency' ($sumBreaks.Count -eq 0) (($sumBreaks | Select-Object -Unique -First 5) -join ' | ')

# ---------------------------------------------------------------- A: the installed views
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf) -and -not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type])) {
    Write-Host 'SKIPPED: SQLite driver not found (part A); run tools\Restore-Dependencies.ps1'
    Write-Host "Test-Money: $script:pass passed, $script:fail failed"; exit $script:fail
}
foreach ($m in 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-money-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    $db = Join-Path $tmp 'mgg.db'; $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $s0 = Open-MggStore -Path $db -DriverPath $DriverPath; Close-MggStore -Store $s0
    $pwsh = (Get-Process -Id $PID).Path
    $installed = @()
    foreach ($pack in 'licences', 'retention', 'groups', 'apps', 'service', 'identity', 'mailboxes', 'sites', 'rooms', 'copilot', 'powerbi', 'home') {
        $o = & $pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report $pack 2>&1 | Out-String
        if ($LASTEXITCODE -eq 0) { $installed += $pack } else { Check "A0 installs $pack" $false $o }
    }
    Check 'A0 the twelve packs install on an empty store' ($installed.Count -eq 12)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    try {
        $views = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type IN ('view', 'table') AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '%\_\_src' ESCAPE '\' AND name NOT LIKE '%\_Current' ESCAPE '\' AND (name GLOB 'App_*' OR name GLOB 'Group_*' OR name GLOB 'Licence_*' OR name GLOB 'Retention_*' OR name GLOB 'Svc_*' OR name GLOB 'Identity_*' OR name GLOB 'Mailbox_*' OR name GLOB 'Site_*' OR name GLOB 'Room_*' OR name GLOB 'Copilot_*' OR name GLOB 'PowerBi_*' OR name GLOB 'Home_*' OR name GLOB 'Mgg_*') ORDER BY name" | ForEach-Object { [string]$_.name })
        $bad = [System.Collections.Generic.List[string]]::new()
        foreach ($v in $views) {
            $cols = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM pragma_table_info('$v')" | ForEach-Object { [string]$_.name })
            $r = Get-MoneyBreaks $cols
            if ($r) { $bad.Add("${v}: $r") }
        }
        Check "A1 every view that has a money column has a Currency column beside it ($($views.Count) views and kept tables of the twelve packs and the engine looked at)" ($views.Count -gt 250 -and $bad.Count -eq 0) (($bad | Select-Object -First 8) -join ' | ')
        $money = @($views | Where-Object { $v = $_; @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM pragma_table_info('$v')" | Where-Object { $moneyName.IsMatch([string]$_.name) -and [string]$_.name -notin $notMoney }).Count -gt 0 })
        Check "A2 the money views are really looked at (retention what-if, licence cost, price and runway, exception state: $($money.Count))" ((@('Retention_WhatIfTotal', 'Retention_Setting', 'Licence_Cost', 'Licence_Price', 'Mgg_ExceptionState') | Where-Object { $money -notcontains $_ }).Count -eq 0) ($money -join ',')
    }
    finally { Close-MggStore -Store $s }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-Money: $script:pass passed, $script:fail failed"
exit $script:fail
