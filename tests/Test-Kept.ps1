<#
.SYNOPSIS  Tests of kept results (docs\reports.md, "Kept results"): kept.txt of a report pack, the installer (src\Install-MggReport.ps1), Update-MggKeptResults
           (src\lib\Mgg.Materialize.psm1), the seam functions in src\lib\Mgg.Store.psm1, the view Mgg_KeptResult, and the runner's refresh after a pass.
READS:  src\Install-MggReport.ps1, src\Invoke-Mgg.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and report files under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Data is invented (contoso). Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-kept-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$reports = Join-Path $tmp 'reports'
$demoDir = Join-Path $reports 'demo'
$null = New-Item -ItemType Directory -Force -Path $demoDir
$db = Join-Path $tmp 'mgg.db'
$configFile = Join-Path $tmp 'mgg.json'
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Write-Text([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
function Run([string[]]$More, [string]$Cfg = $configFile) {
    $o = & pwsh -NoProfile -File $installer -ConfigPath $Cfg @More 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Text, [string]$Path = $db) { $s = Open-MggStore -Path $Path -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function Q1([string]$Text, [string]$Path = $db) { $r = Q $Text $Path; if ($r.Count -eq 0) { $null } else { @($r[0].PSObject.Properties)[0].Value } }
function W([string]$Text, [string]$Path = $db) { $s = Open-MggStore -Path $Path -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $s -Sql $Text } finally { Close-MggStore -Store $s } }
function Type-Of([string]$Name, [string]$Path = $db) { Q1 "SELECT type FROM sqlite_master WHERE name = '$Name'" $Path }
function Land([string[]]$Users, [string]$Path = $db) {
    # one more complete load of demo-users: the rows given as 'upn|department'
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        if (@(Get-MggFeed -Store $s -Name 'demo-users').Count -eq 0) { Register-MggFeed -Store $s -Name 'demo-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_User' }
        $id = Start-MggLoad -Store $s -Feed 'demo-users'
        $rows = @(foreach ($u in $Users) { $p = $u -split '\|'; [ordered]@{ Upn = $p[0]; Department = $p[1] } })
        $null = Write-MggRows -Store $s -Table 'Demo_User' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
        $null = Update-MggCurrentView -Store $s -Feed 'demo-users'
    } finally { Close-MggStore -Store $s }
}
function Kept([string]$Name = $null, [string]$Path = $db) { $s = Open-MggStore -Path $Path -DriverPath $DriverPath; try { @(Get-MggKeptResult -Store $s -Name $Name) } finally { Close-MggStore -Store $s } }
function Refresh([switch]$Force, [string]$Report, [string]$Path = $db, [int]$RetryMinutes = 15, [int]$MinAgeMinutes = 0) {
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try { , @(Update-MggKeptResults -Store $s -Report $Report -Force:$Force -RetryMinutes $RetryMinutes -MinAgeMinutes $MinAgeMinutes) } finally { Close-MggStore -Store $s }
}
function Indexes([string]$Name, [string]$Path = $db) { @((Q "SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = '$Name' ORDER BY name" $Path) | ForEach-Object { [string]$_.name }) -join ',' }
function Same([string]$A, [string]$B, [string]$Path = $db) {
    # two tables or views hold the same rows: nothing in A that is not in B, nothing in B that is not in A, the same count
    $x = [int](Q1 "SELECT COUNT(*) FROM (SELECT * FROM [$A] EXCEPT SELECT * FROM [$B])" $Path); $y = [int](Q1 "SELECT COUNT(*) FROM (SELECT * FROM [$B] EXCEPT SELECT * FROM [$A])" $Path)
    $n1 = [int](Q1 "SELECT COUNT(*) FROM [$A]" $Path); $n2 = [int](Q1 "SELECT COUNT(*) FROM [$B]" $Path)
    ($x -eq 0 -and $y -eq 0 -and $n1 -eq $n2)
}

$viewsSql = @"
DROP VIEW IF EXISTS DemoByDepartment;
CREATE VIEW DemoByDepartment AS
SELECT Department, COUNT(*) AS Users, MAX(Upn) AS LastUpn, COUNT(*) * 2 AS Double, 'x' AS Tag FROM Demo_User_Current GROUP BY Department;
DROP VIEW IF EXISTS DemoTop;
CREATE VIEW DemoTop AS SELECT Department, Users, Double FROM DemoByDepartment WHERE Users >= 1;
DROP VIEW IF EXISTS DemoPlain;
CREATE VIEW DemoPlain AS SELECT Upn, Department FROM Demo_User_Current;
DROP VIEW IF EXISTS DemoLimit;
CREATE VIEW DemoLimit AS SELECT Name, Value FROM Setup_Limit;
DROP VIEW IF EXISTS DemoBig;
CREATE VIEW DemoBig AS
WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 300000 + (SELECT COUNT(*) FROM Demo_User_Current))
SELECT i AS Id, i % 7 AS Grp, 'v' || i AS Name FROM n;
"@
Write-Text (Join-Path $demoDir 'views.sql') $viewsSql
Write-Text (Join-Path $demoDir 'landing-tables.txt') "# the landing table the views read`nDemo_User: Upn, Department`n"
Write-Text (Join-Path $demoDir 'setup-tables.txt') "Limit: Name, Value`n"
$keptTxt = "# kept views, in build order`nDemoByDepartment: (Department); (Users)   # two indexes`nDemoTop: (Department NOCASE)`nDemoLimit`n"
Write-Text (Join-Path $demoDir 'kept.txt') $keptTxt
@{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $configFile -Encoding utf8

try {
    # round 14: the three views that pages read live and were slow on a large store are kept tables, in dependency order (equality with the live views was proved on the demo store: EXCEPT both ways and the count)
    function KeptOrder([string]$Pack) { , @(Get-Content -LiteralPath (Join-Path $root "reports\$Pack\kept.txt") | Where-Object { $_ -and $_ -notmatch '^\s*#' } | ForEach-Object { ($_ -split ':')[0].Trim() }) }
    $ko = KeptOrder 'apps'; Check 'K2 apps: App_EffectiveOwner is kept, after App_OwnerClosure and before App_OwnerEffective, which reads it' ($ko -contains 'App_EffectiveOwner' -and [array]::IndexOf($ko, 'App_OwnerClosure') -lt [array]::IndexOf($ko, 'App_EffectiveOwner') -and [array]::IndexOf($ko, 'App_EffectiveOwner') -lt [array]::IndexOf($ko, 'App_OwnerEffective'))
    $ko = KeptOrder 'identity'; Check 'K2 identity: Identity_Guest and Identity_ActivityStatus are kept, after Identity_User' ($ko -contains 'Identity_Guest' -and $ko -contains 'Identity_ActivityStatus' -and [array]::IndexOf($ko, 'Identity_User') -lt [array]::IndexOf($ko, 'Identity_Guest') -and [array]::IndexOf($ko, 'Identity_User') -lt [array]::IndexOf($ko, 'Identity_ActivityStatus') -and [array]::IndexOf($ko, 'Identity_Guest') -lt [array]::IndexOf($ko, 'Identity_GuestDomain'))
    $ko = KeptOrder 'groups'; Check 'K2 groups: Group_NestDepth is kept' ($ko -contains 'Group_NestDepth')
    # ---------------------------------------------------------------- K1 install on a store with a load
    Land @('ada@contoso.com|Finance', 'bob@contoso.com|Finance', 'zoe@contoso.com|Legal')
    $r = Run @('-Report', 'demo')
    Check 'K1 install exits 0' ($r.Code -eq 0) $r.Output
    Check 'K1 the log says one line per kept table with its rows and seconds' ($r.Output -match 'INFO kept report=demo table=DemoByDepartment rows=2 seconds=\S+ result=built') $r.Output
    Check 'K1 a kept view is a table, its SELECT is the view <Name>__src' ((Type-Of 'DemoByDepartment') -eq 'table' -and (Type-Of 'DemoByDepartment__src') -eq 'view')
    Check 'K1 a view that is not in kept.txt is installed as before' ((Type-Of 'DemoPlain') -eq 'view' -and (Type-Of 'DemoPlain__src') -eq $null)
    Check 'K1 the kept table equals its source view (rows and count)' (Same 'DemoByDepartment' 'DemoByDepartment__src')
    Check 'K1 a kept view that reads another kept view equals its source' ((Same 'DemoTop' 'DemoTop__src') -and [int](Q1 'SELECT COUNT(*) FROM DemoTop') -eq 2)
    Check 'K1 the indexes of kept.txt exist on the table' ((Indexes 'DemoByDepartment') -eq 'IX_DemoByDepartment_1a,IX_DemoByDepartment_2a') (Indexes 'DemoByDepartment')
    $null = Run @('-Report', 'demo')                # (a reinstall is checked below; the names of the indexes now alternate to b)
    Check 'K1 an index can be NOCASE' ((Q1 "SELECT sql FROM sqlite_master WHERE type = 'index' AND tbl_name = 'DemoTop'") -match 'COLLATE NOCASE')
    Check 'K1 no work table is left behind' ($null -eq (Type-Of 'DemoByDepartment__new') -and $null -eq (Type-Of 'DemoByDepartment__old') -and -not (Test-Path -LiteralPath "$db.kept-DemoByDepartment"))
    $k = Kept 'DemoByDepartment'
    Check 'K1 the store records report, rows, built time, seconds, load, no error' ($k.Count -eq 1 -and $k[0].Report -eq 'demo' -and [int]$k[0].RowCount -eq 2 -and $k[0].BuiltUtc -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$' -and $null -ne $k[0].Seconds -and [long]$k[0].AfterLoadId -ge 1 -and $null -eq $k[0].Error) ($k | ConvertTo-Json -Compress)
    $v = Q 'SELECT Report, Name, BuiltUtc, Rows, Seconds, Stale, Error FROM Mgg_KeptResult ORDER BY Name'
    Check 'K1 Mgg_KeptResult: Report, Name, BuiltUtc, Rows, Seconds, Stale, Error; three tables, none stale' ($v.Count -eq 3 -and @($v | Where-Object { [int]$_.Stale -ne 0 }).Count -eq 0 -and $v[0].Name -eq 'DemoByDepartment') ($v | ConvertTo-Json -Compress)
    Check 'K1 the landing tables and setup tables the pack declares are recorded' (((Kept 'DemoByDepartment')[0].Landing) -eq 'demo_user' -and ((Kept 'DemoLimit')[0].SetupKeys) -eq 'setuptableutc:limit')
    Check 'K1 a second install is clean and keeps the same names' ((Run @('-Report', 'demo')).Code -eq 0 -and (Type-Of 'DemoByDepartment') -eq 'table' -and (Same 'DemoByDepartment' 'DemoByDepartment__src') -and (Indexes 'DemoByDepartment') -match '^IX_DemoByDepartment_1[ab],IX_DemoByDepartment_2[ab]$')

    # ---------------------------------------------------------------- K2 column types: what CREATE TABLE AS SELECT does
    $tv = Q "SELECT name, type FROM pragma_table_info('DemoByDepartment__src') ORDER BY cid"
    $tt = Q "SELECT name, type FROM pragma_table_info('DemoByDepartment') ORDER BY cid"
    Check 'K2 the kept table has the same columns and the same declared types as the view' ((($tv | ForEach-Object { "$($_.name):$($_.type)" }) -join ',') -ceq (($tt | ForEach-Object { "$($_.name):$($_.type)" }) -join ',')) (($tt | ForEach-Object { "$($_.name):$($_.type)" }) -join ',')
    Check 'K2 a number computed in the view is still a number (typeof) and compares as one' ((Q1 'SELECT typeof(Users) FROM DemoByDepartment LIMIT 1') -eq 'integer' -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment WHERE Users > 1') -eq 1 -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment WHERE Double >= 4') -eq 1)
    Check 'K2 a text compares as text, with its own case' ([int](Q1 "SELECT COUNT(*) FROM DemoByDepartment WHERE Department = 'Finance'") -eq 1 -and [int](Q1 "SELECT COUNT(*) FROM DemoByDepartment WHERE Department = 'finance'") -eq 0)

    # ---------------------------------------------------------------- K3 refresh: stale or not
    $before = (Kept 'DemoByDepartment')[0]
    $ixBefore = Indexes 'DemoByDepartment'
    $res = Refresh -Report 'demo'
    Check 'K3 nothing new landed: not stale, nothing is rebuilt' (@($res | Where-Object { $_.Result -ne 'current' }).Count -eq 0 -and (Kept 'DemoByDepartment')[0].BuiltUtc -eq $before.BuiltUtc)
    Land @('ada@contoso.com|Finance', 'bob@contoso.com|Finance', 'zoe@contoso.com|Legal', 'eve@contoso.com|HR')
    $st = Q 'SELECT Name, Stale FROM Mgg_KeptResult ORDER BY Name'
    Check 'K3 a complete load of a feed that writes a landing table of the pack makes every kept table of the pack stale' ((@($st | Where-Object { [int]$_.Stale -eq 1 } | ForEach-Object { $_.Name }) -join ',') -eq 'DemoByDepartment,DemoLimit,DemoTop') ($st | ConvertTo-Json -Compress)
    $res = Refresh -Report 'demo'
    Check 'K3 refresh rebuilds the stale ones, in the order of kept.txt' ((($res | ForEach-Object { "$($_.Name)=$($_.Result)" }) -join ',') -eq 'DemoByDepartment=built,DemoTop=built,DemoLimit=built') (($res | ForEach-Object { "$($_.Name)=$($_.Result)" }) -join ',')
    Check 'K3 the new rows are in the table and equal the source view' ([int](Q1 'SELECT COUNT(*) FROM DemoByDepartment') -eq 3 -and (Same 'DemoByDepartment' 'DemoByDepartment__src') -and [int](Q1 'SELECT COUNT(*) FROM DemoTop') -eq 3)
    Check 'K3 after the refresh nothing is stale and the built time moved' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1') -eq 0 -and (Kept 'DemoByDepartment')[0].BuiltUtc -gt $before.BuiltUtc)
    $ixAfter = Indexes 'DemoByDepartment'
    Check 'K3 each build uses the other pair of index names (a, b), the old ones go with the old table' ($ixAfter -match '^IX_DemoByDepartment_1[ab],IX_DemoByDepartment_2[ab]$' -and $ixAfter -ne $ixBefore) "$ixBefore -> $ixAfter"
    $null = Refresh -Report 'demo' -Force
    Check 'K3 -Force rebuilds although nothing is stale, and the names alternate back' ((Indexes 'DemoByDepartment') -eq $ixBefore) (Indexes 'DemoByDepartment')
    Check 'K3 the statistics of the new table are under its final name (the planner knows it)' ([int](Q1 "SELECT COUNT(*) FROM sqlite_stat1 WHERE tbl = 'DemoByDepartment'") -ge 1 -and [int](Q1 "SELECT COUNT(*) FROM sqlite_stat1 WHERE tbl LIKE '%\_\_new' ESCAPE '\'") -eq 0)
    # loads that change nothing do not make a table stale
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    Register-MggFeed -Store $s -Name 'other-feed' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Other_Thing'
    $id = Start-MggLoad -Store $s -Feed 'other-feed'; $null = Write-MggRows -Store $s -Table 'Other_Thing' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ A = 1 })) -LoadId $id; Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $id = Start-MggLoad -Store $s -Feed 'demo-users'; Complete-MggLoad -Store $s -LoadId $id -Status Failed -Error 'boom'
    $id = Start-MggLoad -Store $s -Feed 'demo-users'
    $four = [System.Collections.IDictionary[]]@(@('ada@contoso.com|Finance', 'bob@contoso.com|Finance', 'zoe@contoso.com|Legal', 'eve@contoso.com|HR') | ForEach-Object { $p = $_ -split '\|'; [ordered]@{ Upn = $p[0]; Department = $p[1] } })
    $null = Write-MggRows -Store $s -Table 'Demo_User' -Rows $four -LoadId $id
    Close-MggStore -Store $s
    Check 'K3 a load of another feed, a failed load and a running load do not make the tables stale' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1') -eq 0)
    $null = Refresh -Report 'demo' -Force
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; Complete-MggLoad -Store $s -LoadId $id -Status Complete; $null = Update-MggCurrentView -Store $s -Feed 'demo-users'; Close-MggStore -Store $s
    Check 'K3 a load that was still running when the build started, and completed after it, makes the tables stale' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1') -eq 3)
    $null = Refresh -Report 'demo'

    # ---------------------------------------------------------------- K4 a setup table imported after the build
    Check 'K4 DemoLimit is not stale before the customer file' ([int](Q1 "SELECT Stale FROM Mgg_KeptResult WHERE Name = 'DemoLimit'") -eq 0)
    $sd = Join-Path $tmp 'setup-tables'; $null = New-Item -ItemType Directory -Force -Path $sd
    Write-Text (Join-Path $sd 'Limit.csv') "Name,Value`nmax,10`n"
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; $imp = Import-MggSetupTable -Store $s -Path (Join-Path $sd 'Limit.csv'); Close-MggStore -Store $s
    Check 'K4 importing the file of a setup table the pack declares makes the kept tables of the pack stale' ($imp.Result -eq 'loaded' -and [int](Q1 "SELECT Stale FROM Mgg_KeptResult WHERE Name = 'DemoLimit'") -eq 1 -and [int](Q1 "SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1") -eq 3) "stale=$(Q1 'SELECT group_concat(Name) FROM Mgg_KeptResult WHERE Stale = 1') $($imp.Result) $(Q1 'SELECT group_concat(Key || ''='' || Value) FROM Meta WHERE Key LIKE ''SetupTable%''') built=$((Kept 'DemoLimit')[0].BuiltUtc) keys=$((Kept 'DemoLimit')[0].SetupKeys)"
    $null = Refresh -Report 'demo'
    Check 'K4 refresh picks the new setup rows up' ([int](Q1 'SELECT COUNT(*) FROM DemoLimit') -eq 1 -and [int](Q1 'SELECT Stale FROM Mgg_KeptResult WHERE Name = ''DemoLimit''') -eq 0)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; $imp = Import-MggSetupTable -Store $s -Path (Join-Path $sd 'Limit.csv'); Close-MggStore -Store $s
    Check 'K4 the same file again (unchanged) makes nothing stale' ($imp.Result -eq 'unchanged' -and [int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1') -eq 0)

    # ---------------------------------------------------------------- K5 a failed refresh keeps the old rows and records the error
    $good = [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment')
    $topBefore = [int](Q1 'SELECT COUNT(*) FROM DemoTop')
    W 'DROP VIEW DemoByDepartment__src; CREATE VIEW DemoByDepartment__src AS SELECT Department FROM No_Such_Table_Anywhere'
    Land @('ada@contoso.com|Finance', 'bob@contoso.com|Finance', 'zoe@contoso.com|Legal', 'eve@contoso.com|HR', 'max@contoso.com|IT')
    $res = Refresh -Report 'demo'
    Check 'K5 the refresh fails, the later table of the report is skipped, nothing throws' (($res | ForEach-Object { "$($_.Name)=$($_.Result)" }) -join ',' -eq 'DemoByDepartment=failed,DemoTop=skipped,DemoLimit=skipped') (($res | ForEach-Object { "$($_.Name)=$($_.Result)" }) -join ',')
    Check 'K5 the old rows are still there, same count, same table' ([int](Q1 'SELECT COUNT(*) FROM DemoByDepartment') -eq $good -and (Type-Of 'DemoByDepartment') -eq 'table')
    $k = (Kept 'DemoByDepartment')[0]
    Check 'K5 the error and its time are recorded, the table is still stale' ($k.Error -match 'No_Such_Table_Anywhere' -and $k.ErrorUtc -and [int]$k.Stale -eq 1) ($k | ConvertTo-Json -Compress)
    Check 'K5 Mgg_KeptResult shows the error and Stale = 1' ((Q1 "SELECT Error FROM Mgg_KeptResult WHERE Name = 'DemoByDepartment'") -match 'No_Such_Table_Anywhere' -and [int](Q1 "SELECT Stale FROM Mgg_KeptResult WHERE Name = 'DemoByDepartment'") -eq 1)
    Check 'K5 no work table and no scratch file is left behind' ($null -eq (Type-Of 'DemoByDepartment__new') -and -not (Test-Path -LiteralPath "$db.kept-DemoByDepartment") -and (Indexes 'DemoByDepartment') -match '^IX_DemoByDepartment_1[ab]')
    $res = Refresh -Report 'demo'
    Check 'K5 the next pass does not build again at once (retry wait), it says waiting' (($res | Where-Object { $_.Name -eq 'DemoByDepartment' }).Result -eq 'waiting')
    $res = Refresh -Report 'demo' -RetryMinutes 0
    Check 'K5 with no wait the build is tried again (and fails again)' (($res | Where-Object { $_.Name -eq 'DemoByDepartment' }).Result -eq 'failed')
    W "DROP VIEW DemoByDepartment__src; CREATE VIEW DemoByDepartment__src AS SELECT Department, COUNT(*) AS Users, MAX(Upn) AS LastUpn, COUNT(*) * 2 AS Double, 'x' AS Tag FROM Demo_User_Current GROUP BY Department"
    $res = Refresh -Report 'demo' -RetryMinutes 0
    $k = (Kept 'DemoByDepartment')[0]
    Check 'K5 once the view is right the build succeeds, the error is cleared' (($res | Where-Object { $_.Name -eq 'DemoByDepartment' }).Result -eq 'built' -and $null -eq $k.Error -and [int]$k.RowCount -eq 4 -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment') -eq 4)
    # a bad index column is a failed build too
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Set-MggKeptDefinition -Store $s -Report 'demo' -Name 'DemoTop' -Position 2 -Landing 'Demo_User' -IndexText '(NoSuchColumn)' } finally { Close-MggStore -Store $s }
    $res = Refresh -Report 'demo' -Force
    Check 'K5 an index on a column the view does not have fails the build with a clear message and keeps the old table' (($res | Where-Object { $_.Name -eq 'DemoTop' }).Result -eq 'failed' -and ($res | Where-Object { $_.Name -eq 'DemoTop' }).Error -match 'NoSuchColumn' -and [int](Q1 'SELECT COUNT(*) FROM DemoTop') -eq $topBefore) "count=$(Q1 'SELECT COUNT(*) FROM DemoTop') $(($res | ForEach-Object { "$($_.Name)=$($_.Result) $($_.Error)" }) -join ' / ')"
    $null = Run @('-Report', 'demo')

    # ---------------------------------------------------------------- K6 a reader never sees the table missing or half filled
    Write-Text (Join-Path $demoDir 'kept.txt') ($keptTxt + "DemoBig: (Grp); (Name)`n")
    $r = Run @('-Report', 'demo')
    Check 'K6 install with a bigger kept table' ($r.Code -eq 0 -and [int](Q1 'SELECT COUNT(*) FROM DemoBig') -eq 300005) $r.Output
    $flag = Join-Path $tmp 'reader.stop'; $ready = Join-Path $tmp 'reader.ready'
    $readerScript = {
        param($Root, $Db, $Driver, $Flag, $Ready)
        Import-Module (Join-Path $Root 'src\lib\Mgg.Store.psm1') -DisableNameChecking
        $st = Open-MggStore -Path $Db -DriverPath $Driver -ReadOnly
        $reads = 0; $errors = @(); $min = [long]::MaxValue; $max = 0L
        try {
            while (-not (Test-Path -LiteralPath $Flag)) {
                try { $n = [long](@(Invoke-MggQuery -Store $st -Sql 'SELECT COUNT(*) AS N FROM DemoBig')[0].N); $reads++; if ($reads -eq 1) { [IO.File]::WriteAllText($Ready, 'ready') }; if ($n -lt $min) { $min = $n }; if ($n -gt $max) { $max = $n } }
                catch { $errors += $_.Exception.Message }
            }
        } finally { Close-MggStore -Store $st }
        [pscustomobject]@{ Reads = $reads; Errors = $errors; Min = $min; Max = $max }
    }
    $job = if (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue) { Start-ThreadJob -ScriptBlock $readerScript -ArgumentList $root, $db, $DriverPath, $flag, $ready } else { Start-Job -ScriptBlock $readerScript -ArgumentList $root, $db, $DriverPath, $flag, $ready }
    # wait until the reader has really read once (no fixed sleep); bounded, with a clear message
    $readyEnd = [datetime]::UtcNow.AddSeconds(120)
    while (-not (Test-Path -LiteralPath $ready) -and $job.State -in 'NotStarted', 'Running' -and [datetime]::UtcNow -lt $readyEnd) { Start-Sleep -Milliseconds 50 }
    if (-not (Test-Path -LiteralPath $ready)) { $early = (@($job.ChildJobs | ForEach-Object { $_.Error; $_.JobStateInfo.Reason }) | Out-String); Write-Text $flag 'stop'; Remove-Job $job -Force -ErrorAction SilentlyContinue; throw "K6 the reader job did not complete a first read within 120 s (state $($job.State)): $early" }
    $builds = 0
    for ($i = 0; $i -lt 4; $i++) {
        Land @(0..(5 + $i) | ForEach-Object { "u$_@contoso.com|Finance" })      # each load is one user bigger, so the reader can tell old from new
        $res = Refresh -Report 'demo'
        if (($res | Where-Object { $_.Name -eq 'DemoBig' }).Result -eq 'built') { $builds++ }
    }
    Write-Text $flag 'stop'
    # Receive-Job -Wait -AutoRemoveJob failed once under load ("cannot remove the job"): wait, receive and remove as three steps
    if (-not (Wait-Job $job -Timeout 180)) { Remove-Job $job -Force -ErrorAction SilentlyContinue; throw 'K6 the reader job did not stop within 180 s after the stop flag' }
    $jobErr = $null
    $got = Receive-Job $job -ErrorVariable jobErr -ErrorAction SilentlyContinue
    Remove-Job $job -Force -ErrorAction SilentlyContinue
    if ($null -eq $got) { throw "K6 the reader job returned no result: $($jobErr -join ' | ')" }
    $expected = [int](Q1 'SELECT COUNT(*) FROM DemoBig')
    $plan = (@(Q "EXPLAIN QUERY PLAN SELECT * FROM DemoBig WHERE Name = 'v5'") | ForEach-Object { $_.detail }) -join ' '
    Check 'K6 the index of kept.txt is used for a lookup in the kept table' ($plan -match 'IX_DemoBig_2[ab]') $plan
    Check 'K6 four refreshes of the bigger table ran while a reader read it all the time' ($builds -eq 4 -and $got.Reads -gt 20) "builds $builds, reads $($got.Reads)"
    Check 'K6 the reader never got an error (no missing table, no locked store)' (@($got.Errors).Count -eq 0) (@($got.Errors | Select-Object -First 2) -join ' | ')
    Check 'K6 the reader never saw fewer rows than the table held before the first refresh (never empty, never half filled)' ([long]$got.Min -ge 300005 -and [long]$got.Max -eq $expected) "min $($got.Min) max $($got.Max) final $expected"

    # ---------------------------------------------------------------- K7 a name moves out of kept.txt and in again
    Write-Text (Join-Path $demoDir 'kept.txt') "DemoTop`nDemoPlain: (Department)`n"
    $r = Run @('-Report', 'demo')
    Check 'K7 install after the list changed: exit 0' ($r.Code -eq 0) $r.Output
    Check 'K7 a name that left kept.txt is a view again, its table, work tables, __src view and row are gone' ((Type-Of 'DemoByDepartment') -eq 'view' -and $null -eq (Type-Of 'DemoByDepartment__src') -and $null -eq (Type-Of 'DemoByDepartment__old') -and @(Kept 'DemoByDepartment').Count -eq 0 -and (Indexes 'DemoByDepartment') -eq '')
    Check 'K7 a view that reads it still works (DemoTop reads DemoByDepartment)' ([int](Q1 'SELECT COUNT(*) FROM DemoTop') -eq [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment') -and (Type-Of 'DemoTop') -eq 'table')
    Check 'K7 a name that came into kept.txt is a table with its index and equals its source' ((Type-Of 'DemoPlain') -eq 'table' -and (Type-Of 'DemoPlain__src') -eq 'view' -and (Same 'DemoPlain' 'DemoPlain__src') -and (Indexes 'DemoPlain') -eq 'IX_DemoPlain_1a')
    Check 'K7 the other names that left (DemoLimit, DemoBig) are views again' ((Type-Of 'DemoLimit') -eq 'view' -and (Type-Of 'DemoBig') -eq 'view' -and @(Kept).Count -eq 2)
    Write-Text (Join-Path $demoDir 'kept.txt') ""
    $r = Run @('-Report', 'demo')
    Check 'K7 an empty kept.txt: everything is a view again, nothing is recorded' ($r.Code -eq 0 -and (Type-Of 'DemoPlain') -eq 'view' -and (Type-Of 'DemoTop') -eq 'view' -and @(Kept).Count -eq 0) $r.Output
    Check 'K7 a refresh with nothing kept says so and exits 2' ((Run @('-Report', 'demo', '-RefreshKept')).Code -eq 2)
    Remove-Item -LiteralPath (Join-Path $demoDir 'kept.txt')
    Check 'K7 no kept.txt at all: the install is the old one (all views)' ((Run @('-Report', 'demo')).Code -eq 0 -and (Type-Of 'DemoByDepartment') -eq 'view')
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE DemoFree (a)'; Close-MggStore -Store $s
    Write-Text (Join-Path $demoDir 'views.sql') ($viewsSql + "DROP VIEW IF EXISTS DemoFree;`nCREATE VIEW DemoFree AS SELECT 1 AS a;`n")
    $r = Run @('-Report', 'demo')
    Check 'K7 a table that is not a kept result still cannot be taken over by a view' ($r.Code -eq 2 -and $r.Output -match 'DemoFree is a table in the store')
    W 'DROP TABLE DemoFree'
    Write-Text (Join-Path $demoDir 'views.sql') $viewsSql

    # ---------------------------------------------------------------- K8 -RefreshKept
    Write-Text (Join-Path $demoDir 'kept.txt') $keptTxt
    $null = Run @('-Report', 'demo')
    $b1 = (Kept 'DemoByDepartment')[0].BuiltUtc
    Start-Sleep -Milliseconds 50
    $r = Run @('-Report', 'demo', '-RefreshKept')
    Check 'K8 -RefreshKept rebuilds every kept table of the pack, exit 0, one log line per table' ($r.Code -eq 0 -and ([regex]::Matches($r.Output, 'INFO kept ')).Count -eq 3 -and (Kept 'DemoByDepartment')[0].BuiltUtc -gt $b1) $r.Output
    Check 'K8 -RefreshKept does not reinstall (the log has no report line)' ($r.Output -notmatch 'INFO report ')
    Check 'K8 -RefreshKept without -Report is refused' ((Run @('-RefreshKept')).Code -eq 2)

    # ---------------------------------------------------------------- K9 an empty store
    $db2 = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db2)
    $cfg2 = Join-Path $tmp 'empty\mgg.json'
    @{ database = $db2; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg2 -Encoding utf8
    $r = Run @('-Report', 'demo') $cfg2
    Check 'K9 install on a store with no feed run: exit 0, the kept tables are created empty' ($r.Code -eq 0 -and (Type-Of 'DemoByDepartment' $db2) -eq 'table' -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment' $db2) -eq 0 -and (Type-Of 'DemoTop' $db2) -eq 'table') $r.Output
    Check 'K9 the empty tables have the columns of the view and their indexes' (((Q "SELECT name FROM pragma_table_info('DemoByDepartment')" $db2).Count) -eq 5 -and (Indexes 'DemoByDepartment' $db2) -eq 'IX_DemoByDepartment_1a,IX_DemoByDepartment_2a') "$((Q "SELECT name FROM pragma_table_info('DemoByDepartment')" $db2).Count) $(Indexes 'DemoByDepartment' $db2)"
    Check 'K9 they are recorded as built, with 0 rows, not stale' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 0 AND Rows = 0' $db2) -eq 3)
    Land @('ada@contoso.com|Finance') $db2
    Check 'K9 the first real load makes them stale, refresh fills them' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1' $db2) -eq 3 -and @((Refresh -Report 'demo' -Path $db2) | Where-Object { $_.Result -eq 'built' }).Count -eq 3 -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment' $db2) -eq 1)
    $db3 = Join-Path $tmp 'old\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db3)
    $s = Open-MggStore -Path $db3 -DriverPath $DriverPath; $null = Invoke-MggNonQuery -Store $s -Sql "DROP VIEW Mgg_KeptResult; DROP TABLE KeptResult; UPDATE Meta SET Value = '1' WHERE Key = 'SchemaVersion'"; Close-MggStore -Store $s
    $s = Open-MggStore -Path $db3 -DriverPath $DriverPath; Close-MggStore -Store $s
    Check 'K9 a store made before kept results gets the table and the view on open' ((Type-Of 'KeptResult' $db3) -eq 'table' -and (Type-Of 'Mgg_KeptResult' $db3) -eq 'view')

    # ---------------------------------------------------------------- K10 bad kept.txt (exit 2, nothing changes)
    $viewsBefore = [string](Q1 "SELECT group_concat(name || ':' || type) FROM (SELECT name, type FROM sqlite_master ORDER BY name)")
    $bad = [ordered]@{
        'a view the report does not create'  = @("DemoNothing`n", 'DemoNothing is not created')
        'a line that is not a view name'     = @("Demo Top: (Department)`n", 'line 1 is not')
        'an index that does not close'       = @("DemoTop: (Department`n", 'line 1')
        'an index with no column'            = @("DemoTop: ()`n", 'is not a column name')
        'a column that is not a name'        = @("DemoTop: (Dep-artment)`n", 'is not a column name')
        'five columns in one index'          = @("DemoTop: (A, B, C, D, E)`n", '1 to 4 columns')
        'a column twice in one index'        = @("DemoTop: (Department, department)`n", 'twice')
        'five indexes'                       = @("DemoTop: (A); (B); (C); (D); (E)`n", 'At most 4 indexes')
        'the same view twice'                = @("DemoTop`nDemoTop`n", 'listed twice')
        'a name with a double underscore'    = @("Demo__Top`n", 'not a usable view name')
        'a different case of the view name'  = @("demotop`n", 'does not match the case')
        'text after the indexes'             = @("DemoTop: (Department) extra`n", 'line 1')
    }
    foreach ($label in $bad.Keys) {
        Write-Text (Join-Path $demoDir 'kept.txt') $bad[$label][0]
        $r = Run @('-Report', 'demo')
        $after = [string](Q1 "SELECT group_concat(name || ':' || type) FROM (SELECT name, type FROM sqlite_master ORDER BY name)")
        Check "K10 $label is refused with a message that names the line" ($r.Code -eq 2 -and $r.Output -match [regex]::Escape($bad[$label][1]) -and $r.Output -match 'kept\.txt') "exit $($r.Code): $($r.Output)"
        if ($label -eq 'a view the report does not create') { Check 'K10 a refused kept.txt changes nothing in the store' ($after -ceq $viewsBefore) }
    }
    Write-Text (Join-Path $demoDir 'kept.txt') $keptTxt
    $null = Run @('-Report', 'demo')

    # ---------------------------------------------------------------- K11 a kept name that another report keeps
    $other = Join-Path $reports 'second'; $null = New-Item -ItemType Directory -Force -Path $other
    Write-Text (Join-Path $other 'views.sql') "DROP VIEW IF EXISTS DemoTop;`nCREATE VIEW DemoTop AS SELECT 1 AS A;"
    Write-Text (Join-Path $other 'kept.txt') "DemoTop`n"
    $r = Run @('-Report', 'second')
    Check 'K11 a second report cannot take a name another report keeps' ($r.Code -eq 2 -and $r.Output -match 'kept by report ''demo''') $r.Output
    Remove-Item -LiteralPath $other -Recurse -Force

    # ---------------------------------------------------------------- K12 the runner refreshes after a pass, and a switch turns it off
    $dep = Join-Path $tmp 'deploy'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $dep 'collectors'), (Join-Path $dep 'config')
    $dbR = Join-Path $dep 'mgg.db'; Copy-Item -LiteralPath $db -Destination $dbR
    foreach ($s2 in '-wal', '-shm') { if (Test-Path -LiteralPath "$db$s2") { Copy-Item -LiteralPath "$db$s2" -Destination "$dbR$s2" } }
    function Run-Runner([hashtable]$Extra) {
        $cfg = @{ tenantName = 'contoso'; database = $dbR; auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = '0000000000000000000000000000000000000000' }
                  paths = @{ driver = $DriverPath; logs = (Join-Path $dep 'logs'); collectors = (Join-Path $dep 'collectors'); setups = (Join-Path $dep 'setups'); deploymentSetups = (Join-Path $dep 'setups2'); setupTables = (Join-Path $dep 'st') }
                  runner = @{} }
        foreach ($k2 in $Extra.Keys) { $cfg.runner[$k2] = $Extra[$k2] }
        $cp = Join-Path $dep 'config\mgg.json'
        $cfg | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $cp -Encoding utf8
        $o = & pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cp -Once 2>&1 | Out-String
        [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
    }
    Land @('ada@contoso.com|Finance', 'bob@contoso.com|Finance', 'late@contoso.com|Legal') $dbR
    Check 'K12 (setup) a store with stale kept tables' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1' $dbR) -ge 2)
    $r = Run-Runner @{ keptResults = $false }
    Check 'K12 the switch runner.keptResults = false: the runner leaves the kept tables alone' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1' $dbR) -ge 2 -and $r.Output -notmatch ' kept ') $r.Output
    $r = Run-Runner @{}
    Check 'K12 a pass of the runner refreshes the stale kept tables and logs one line per table (name, rows, seconds)' ([int](Q1 'SELECT COUNT(*) FROM Mgg_KeptResult WHERE Stale = 1' $dbR) -eq 0 -and $r.Output -match 'INFO kept report=demo table=DemoByDepartment rows=2 seconds=\S+' -and $r.Output -match 'INFO kept report=demo table=DemoTop rows=2 ') $r.Output
    W 'DROP VIEW DemoByDepartment__src; CREATE VIEW DemoByDepartment__src AS SELECT x FROM No_Such_Table_Anywhere' $dbR
    Land @('ada@contoso.com|Finance') $dbR
    $r = Run-Runner @{}
    Check 'K12 a failing refresh is logged and recorded, the old rows stay and the runner finishes' ($r.Output -match 'ERROR kept report=demo table=DemoByDepartment result=failed' -and [int](Q1 'SELECT COUNT(*) FROM DemoByDepartment' $dbR) -eq 2 -and (Q1 "SELECT Error FROM Mgg_KeptResult WHERE Name = 'DemoByDepartment'" $dbR) -match 'No_Such_Table_Anywhere') $r.Output
}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally {
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
exit $script:fail
