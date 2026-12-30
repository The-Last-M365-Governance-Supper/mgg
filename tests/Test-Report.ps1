<#
.SYNOPSIS  Tests of src\Install-MggReport.ps1 (docs\reports.md): a report's views.sql put into the store, views only, all or nothing.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, reports\licences\grafana\*.json, src\Install-MggReport.ps1, reports\licences\views.sql, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and report files under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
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
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }

$script:pass = 0; $script:fail = 0
# The runner refreshes the stale kept tables after it has loaded a customer file (docs\reports.md, "Kept results"); this test does the same after every import.
function Import-MggSetupTable { param($Store, $Path) $r = Mgg.Materialize\Import-MggSetupTable -Store $Store -Path $Path; $null = @(Update-MggKeptResults -Store $Store); $r }
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-report-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$reports = Join-Path $tmp 'reports'
$null = New-Item -ItemType Directory -Force -Path (Join-Path $reports 'demo'), (Join-Path $reports 'empty-folder')
Copy-Item -Path (Join-Path $root 'reports\home') -Destination $reports -Recurse      # the home report: the basis tables every tile asks (see RunOn)
$db = Join-Path $tmp 'mgg.db'
$configFile = Join-Path $tmp 'mgg.json'
$script = Join-Path $root 'src\Install-MggReport.ps1'
$demo = Join-Path $reports 'demo\views.sql'

function Run([string[]]$More) {
    $o = & pwsh -NoProfile -File $script -ConfigPath $configFile @More 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Sql([string]$Text) { [IO.File]::WriteAllText($demo, $Text, [Text.UTF8Encoding]::new($false)) }
function Q([string]$Text) { $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function Views { @((Q "SELECT name FROM sqlite_master WHERE type='view' AND name LIKE 'Demo%' AND name NOT LIKE 'Demo\_%' ESCAPE '\' ORDER BY name") | ForEach-Object { [string]$_.name }) -join ',' }

try {
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    Register-MggFeed -Store $s -Name 'demo-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Demo_User'
    $id = Start-MggLoad -Store $s -Feed 'demo-users'
    $rows = @(
        [ordered]@{ Upn = 'ada@contoso.com'; Department = 'Finance' }
        [ordered]@{ Upn = 'bob@contoso.com'; Department = 'Finance' }
        [ordered]@{ Upn = 'zoe@contoso.com'; Department = 'Legal; Compliance' }
    )
    $null = Write-MggRows -Store $s -Table 'Demo_User' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
    $null = Update-MggCurrentView -Store $s -Feed 'demo-users'
    Close-MggStore -Store $s
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $configFile -Encoding utf8

    # ---------------------------------------------------------------- R1 list
    Sql "CREATE VIEW DemoByDepartment AS SELECT Department, COUNT(*) AS Users FROM Demo_User_Current GROUP BY Department;"
    $r = Run @('-List')
    Check 'R1 -List names the folder that has a views.sql' ($r.Code -eq 0 -and $r.Output -match '(?m)^demo\s*$')
    Check 'R1 -List leaves out a folder without views.sql' ($r.Output -notmatch 'empty-folder')

    # ---------------------------------------------------------------- R2 apply, comments, a semicolon inside a text, apply again
    Sql @"
-- a comment; with a semicolon
/* a block comment; DROP TABLE Demo_User; */
DROP VIEW IF EXISTS DemoByDepartment;
CREATE VIEW DemoByDepartment AS
SELECT Department, COUNT(*) AS Users   -- trailing comment
FROM Demo_User_Current GROUP BY Department;
DROP VIEW IF EXISTS DemoSplit;
CREATE VIEW DemoSplit AS SELECT Upn, 'a;b--c' AS Marker FROM Demo_User_Current WHERE Department LIKE '%; %';
"@
    $r = Run @('-Report', 'demo')
    Check 'R2 exit 0' ($r.Code -eq 0) $r.Output
    Check 'R2 log line: two views, none unreadable' ($r.Output -match 'INFO report .*views=2 notReadable=0')
    Check 'R2 both views exist' ((Views) -eq 'DemoByDepartment,DemoSplit') (Views)
    $d = Q 'SELECT Department, Users FROM DemoByDepartment ORDER BY Department'
    Check 'R2 view returns the data' ($d.Count -eq 2 -and [int]$d[0].Users -eq 2)
    $d = Q 'SELECT Upn, Marker FROM DemoSplit'
    Check 'R2 text with ; and -- kept whole' ($d.Count -eq 1 -and $d[0].Marker -eq 'a;b--c')
    $r = Run @('-Report', 'demo')
    Check 'R2 applied a second time: exit 0, same views' ($r.Code -eq 0 -and (Views) -eq 'DemoByDepartment,DemoSplit') $r.Output
    Check 'R2 landed rows untouched' ([int](Q 'SELECT COUNT(*) AS N FROM Demo_User')[0].N -eq 3)

    # ---------------------------------------------------------------- R3 a view over a table no feed has filled
    Sql "DROP VIEW IF EXISTS DemoLater;`nCREATE VIEW DemoLater AS SELECT * FROM Not_Landed_Yet_Current;"
    $r = Run @('-Report', 'demo')
    Check 'R3 exit 0 with a warning' ($r.Code -eq 0 -and $r.Output -match 'WARN report .*view=DemoLater .*not readable yet') $r.Output
    Check 'R3 the view is there' ((Views) -match 'DemoLater')

    # ---------------------------------------------------------------- R4 what is refused (exit 2, nothing changes)
    $before = Views
    $refused = [ordered]@{
        'DELETE'                    = "DELETE FROM Demo_User;"
        'DROP TABLE'                = "DROP TABLE Demo_User;"
        'INSERT'                    = "INSERT INTO Meta (Name, Value) VALUES ('x', 'y');"
        'CREATE TABLE'              = "CREATE TABLE DemoT (a);"
        'CREATE TRIGGER'            = "CREATE TRIGGER DemoTr AFTER INSERT ON Demo_User BEGIN DELETE FROM Demo_User; END;"
        'ATTACH'                    = "ATTACH DATABASE 'x.db' AS x;"
        'PRAGMA'                    = "PRAGMA writable_schema = 1;"
        'DROP VIEW without IF'      = "DROP VIEW DemoByDepartment;`nCREATE VIEW DemoByDepartment AS SELECT 1 AS A;"
        'drop of an engine view'    = "DROP VIEW IF EXISTS Demo_User_Current;"
        'create of an engine name'  = "CREATE VIEW Demo_User_Current AS SELECT 1 AS A;"
        'create of a _Dim name'     = "CREATE VIEW Demo_User_Dim AS SELECT 1 AS A;"
        'drop without create'       = "DROP VIEW IF EXISTS DemoSplit;"
        'two statements in one'     = "CREATE VIEW DemoX AS SELECT 1 AS A; DELETE FROM Demo_User;"
        'the name of a table'       = "CREATE VIEW Demo_User AS SELECT 1 AS A;"
        'created twice'             = "CREATE VIEW DemoX AS SELECT 1 AS A;`nCREATE VIEW DemoX AS SELECT 2 AS A;"
        'unclosed text'             = "CREATE VIEW DemoX AS SELECT 'abc AS A;"
        'empty file'                = "-- nothing here"
    }
    foreach ($k in $refused.Keys) {
        Sql $refused[$k]
        $r = Run @('-Report', 'demo')
        Check "R4 refused: $k" ($r.Code -eq 2 -and $r.Output -match 'ERROR report') "code=$($r.Code) $($r.Output)"
    }
    Check 'R4 views unchanged after all refusals' ((Views) -eq $before) (Views)
    Check 'R4 landed rows untouched' ([int](Q 'SELECT COUNT(*) AS N FROM Demo_User')[0].N -eq 3)

    # ---------------------------------------------------------------- R5 all or nothing (exit 1)
    # (since the pack records its views, an install drops the views of an older file that the new file no longer defines: put the view back first, as an install of its own)
    Sql "DROP VIEW IF EXISTS DemoByDepartment;`nCREATE VIEW DemoByDepartment AS SELECT Department, COUNT(*) AS Users FROM Demo_User_Current GROUP BY Department;"
    Check 'R5 setup: the view is installed again (an older view that the file no longer defines was dropped by the install before)' ((Run @('-Report', 'demo')).Code -eq 0 -and (Views) -eq 'DemoByDepartment')
    Sql "DROP VIEW IF EXISTS DemoByDepartment;`nCREATE VIEW DemoByDepartment AS SELECT 99 AS Changed;`nCREATE VIEW DemoBad AS SELEC nonsense;"
    $r = Run @('-Report', 'demo')
    Check 'R5 a statement the store refuses: exit 1' ($r.Code -eq 1) "code=$($r.Code) $($r.Output)"
    Check 'R5 the earlier view is still the old one' ((Q 'SELECT * FROM DemoByDepartment').Count -eq 2)
    Sql "CREATE VIEW DemoByDepartment AS SELECT 1 AS A;"
    $r = Run @('-Report', 'demo')
    Check 'R5 an existing view without a DROP before it: exit 1, message says what to add' ($r.Code -eq 1 -and $r.Output -match 'DROP VIEW IF EXISTS DemoByDepartment') $r.Output

    # ---------------------------------------------------------------- R6 arguments
    Check 'R6 unknown report: exit 2' ((Run @('-Report', 'nope')).Code -eq 2)
    Check 'R6 report name with a path in it: exit 2' ((Run @('-Report', '..\demo')).Code -eq 2)
    Check 'R6 neither -Report nor -File: exit 2' ((Run @()).Code -eq 2)
    Check 'R6 both -Report and -File: exit 2' ((Run @('-Report', 'demo', '-File', $demo)).Code -eq 2)
    $other = Join-Path $tmp 'other.sql'
    [IO.File]::WriteAllText($other, "DROP VIEW IF EXISTS DemoFromFile;`nCREATE VIEW DemoFromFile AS SELECT COUNT(*) AS N FROM Demo_User_Current;")
    $r = Run @('-File', $other)
    Check 'R6 -File applies a file from anywhere' ($r.Code -eq 0 -and (Views) -match 'DemoFromFile') $r.Output

    # ---------------------------------------------------------------- R7 the shipped licence report passes the checks on an empty store
    $shipped = Join-Path $root 'reports\licences\views.sql'
    $viewCount = @([regex]::Matches([IO.File]::ReadAllText($shipped), '(?m)^CREATE VIEW (\w+) AS')).Count
    if (Test-Path -LiteralPath $shipped) {
        $r = Run @('-File', $shipped)
        Check 'R7 reports\licences\views.sql is accepted' ($r.Code -eq 0 -and $r.Output -match "INFO report .*views=$viewCount ") $r.Output
        # landing-tables.txt: on this completely empty store (no feed ever ran) every view is readable. A view that reads a landing column
        # that is not declared there is unreadable here, so the declaration cannot rot (R7b makes that visible on a copy).
        $licViews = @([regex]::Matches([IO.File]::ReadAllText($shipped), '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
        Check "R7 empty store: installs with $viewCount views, none not readable" ($r.Output -match "views=$viewCount notReadable=0") $r.Output
        $bad = @(); foreach ($v in $licViews) { try { $null = Q "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
        Check 'R7 empty store: every view reads (SELECT * FROM view)' ($bad.Count -eq 0) ($bad -join '; ')
        $declT = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\licences\landing-tables.txt')), '(?m)^(Entra_\w+)\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
        $readT = @([regex]::Matches((([IO.File]::ReadAllText($shipped) -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n"), '\b(Entra_[A-Za-z0-9]+?)(?:_Current)?\b(?=\s|\)|,|;|$)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        Check 'R7 every Entra_* table views.sql names is declared in landing-tables.txt, and every declared one is read' ((@($readT | Where-Object { $declT -notcontains $_ }).Count -eq 0) -and (@($declT | Where-Object { $readT -notcontains $_ }).Count -eq 0)) "read=$($readT -join ',') declared=$($declT -join ',')"
        Check 'R7 every declared table is a placeholder, registered for no feed' ((Q ('SELECT COUNT(*) AS N FROM FeedTable WHERE TableName IN (' + (($declT | ForEach-Object { "'$_'" }) -join ',') + ')'))[0].N -eq 0 -and (Q "SELECT COUNT(*) AS N FROM Meta WHERE ""Key"" LIKE 'LandingPlaceholder:entra%'")[0].N -eq $declT.Count)
        $rot = Join-Path $tmp 'rot'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $rot 'licences')
        Copy-Item $shipped (Join-Path $rot 'licences'); Copy-Item (Join-Path $root 'reports\licences\setup-tables.txt') (Join-Path $rot 'licences')
        [IO.File]::WriteAllText((Join-Path $rot 'licences\landing-tables.txt'), (([IO.File]::ReadAllText((Join-Path $root 'reports\licences\landing-tables.txt'))) -replace 'AssignedByGroup, ', ''))
        $rotCfg = Join-Path $rot 'mgg.json'
        @{ database = (Join-Path $rot 'rot.db'); paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $rot } } | ConvertTo-Json | Set-Content -LiteralPath $rotCfg -Encoding utf8
        $o = & pwsh -NoProfile -File $script -ConfigPath $rotCfg -Report licences 2>&1 | Out-String
        Check 'R7b the guard works: a declaration without a column a view reads (AssignedByGroup removed from a copy) leaves views not readable, named in the log' ($o -match 'notReadable=[1-9]' -and $o -match 'AssignedByGroup') $o
    }

    # ================================================================ fixture stores for the licence report (contoso values, temp folder)
    # Two loads of each feed (14 and 15 December), and a copy with the first load only. Expected, by hand:
    #   pool change:   SPE_E3 purchased +10 consumed +5; POWER_BI_PRO purchased 0 consumed +2; VISIOCLIENT is new in load 2: no row.
    #   user change:   Gained ada+POWER_BI_PRO, eve+POWER_BI_PRO; Lost bob+SPE_E3 (ada's group assignment staying is no change).
    #   baseline:      Finance -> SPE_E3, POWER_BI_PRO; Engineering -> SPE_E3; a rule on an attribute nobody knows matches nobody.
    #   drift:         Missing bob SPE_E3, bob POWER_BI_PRO, cy SPE_E3; Extra cy POWER_BI_PRO. Not drift: eve (no rule), dee (disabled), ada, fay.
    $skuE3 = 'aaaaaaaa-0000-0000-0000-000000000001'; $skuBi = 'aaaaaaaa-0000-0000-0000-000000000002'; $skuVi = 'aaaaaaaa-0000-0000-0000-000000000003'; $skuFr = 'aaaaaaaa-0000-0000-0000-000000000004'
    $grp = 'bbbbbbbb-0000-0000-0000-000000000001'
    $day1 = [datetime]::new(2026, 12, 14, 5, 0, 0, [DateTimeKind]::Utc); $day2 = $day1.AddDays(1)
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    function Sku($id, $part, $enabled, $consumed) {
        [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'
            prepaidUnits = "{`"enabled`":$enabled,`"warning`":0,`"suspended`":0,`"lockedOut`":0}"; consumedUnits = $consumed
            servicePlans = '[{"servicePlanId":"11111111-0000-0000-0000-000000000001","servicePlanName":"EXCHANGE_S_ENTERPRISE","appliesTo":"User","provisioningStatus":"Success"}]' }
    }
    function UL($user, $upn, $sku, $group, $err, $state = 'Active') { [ordered]@{ UserId = $user; UserPrincipalName = $upn; SkuId = $sku; AssignedByGroup = $group; State = $state; Error = $err; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' } }
    function User($id, $upn, $name, $dept, $enabled) { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = $name; Department = $dept; UserType = 'Member'; AccountEnabled = $enabled } }
    function Land($s, [string]$Feed, [hashtable]$Tables, [datetime]$When) {
        $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
        foreach ($t in $Tables.Keys) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $Tables[$t]) -LoadId $id -NowUtc $When }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
        $null = Update-MggCurrentView -Store $s -Feed $Feed
    }
    function New-Fixture([string]$Path, [int]$Loads, $BaselineCsv, $ExtraSkus = @()) {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        try {
            Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
            Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
            Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
            Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
            $users = @((User 'u1' 'ada@contoso.com' 'Ada Lovelace' 'Finance' 'true'), (User 'u2' 'bob@contoso.com' 'Bob Stone' 'Finance' 'true'),
                       (User 'u3' 'cy@contoso.com' 'Cy Young' 'Engineering' 'true'), (User 'u4' 'dee@contoso.com' 'Dee Moss' 'Legal' 'false'),
                       (User 'u5' 'eve@contoso.com' 'Eve Hart' 'Marketing' 'true'), (User 'u6' 'fay@contoso.com' 'Fay Lund' 'Engineering' 'true'))
            for ($n = 1; $n -le $Loads; $n++) {
                $when = if ($n -eq 1) { $day1 } else { $day2 }
                $skus = if ($n -eq 1) { @((Sku $skuE3 'SPE_E3' 100 90), (Sku $skuBi 'POWER_BI_PRO' 20 18)) } else { @((Sku $skuE3 'SPE_E3' 110 95), (Sku $skuBi 'POWER_BI_PRO' 20 20), (Sku $skuVi 'VISIOCLIENT' 10 0), (Sku $skuFr 'FLOW_FREE' 10000 3)) }
                $held = if ($n -eq 1) {
                    @((UL 'u1' 'ada@contoso.com' $skuE3 $grp $null), (UL 'u2' 'bob@contoso.com' $skuE3 $grp $null), (UL 'u3' 'cy@contoso.com' $skuBi '' $null), (UL 'u4' 'dee@contoso.com' $skuE3 '' $null), (UL 'u6' 'fay@contoso.com' $skuE3 $grp $null), (UL 'u5' 'eve@contoso.com' $skuE3 $grp $null), (UL 'u5' 'eve@contoso.com' $skuVi '' $null 'Suspended'))
                } else {
                    @((UL 'u1' 'ada@contoso.com' $skuE3 $grp $null), (UL 'u1' 'ada@contoso.com' $skuBi '' $null), (UL 'u3' 'cy@contoso.com' $skuBi '' $null), (UL 'u4' 'dee@contoso.com' $skuE3 '' $null),
                      (UL 'u5' 'eve@contoso.com' $skuBi '' $null), (UL 'u6' 'fay@contoso.com' $skuE3 $grp 'CountViolation'), (UL 'u5' 'eve@contoso.com' $skuE3 $grp $null), (UL 'u5' 'eve@contoso.com' $skuVi '' $null 'Suspended'))
                }
                Land $s 'graph-licenses' @{ Entra_License = @($skus) + @($ExtraSkus) } $when
                Land $s 'graph-user-licenses' @{ Entra_UserLicense = $held } $when
                Land $s 'graph-users' @{ Entra_User = $users } $when
                Land $s 'graph-licensing-groups' @{
                    Entra_LicensingGroup = @([ordered]@{ GroupId = $grp; DisplayName = 'LIC-SPE-E3'; Criteria = 'has a licence'; GroupTypes = 'DynamicMembership'; MembershipRule = 'user.department -eq "Finance"'; LicenseProcessingState = 'Active'; OnPremisesSyncEnabled = $null })
                    Entra_LicensingGroupLicense = @([ordered]@{ GroupId = $grp; SkuId = $skuE3; DisabledPlans = '11111111-0000-0000-0000-000000000001' })
                    Entra_LicensingGroupMember = @([ordered]@{ GroupId = $grp; MemberId = 'u1'; ODataType = '#microsoft.graph.user' }, [ordered]@{ GroupId = $grp; MemberId = 'u6'; ODataType = '#microsoft.graph.user' })
                } $when
            }
            if ($null -ne $BaselineCsv) {
                $csv = Join-Path (Split-Path -Parent $Path) 'LicenceBaseline.csv'
                [IO.File]::WriteAllText($csv, $BaselineCsv, [Text.UTF8Encoding]::new($false))
                $null = Import-MggSetupTable -Store $s -Path $csv
            }
        } finally { Close-MggStore -Store $s }
    }
    $baseline = "Attribute,Value,SkuPartNumber`r`nDepartment,Finance,SPE_E3`r`nDepartment,Finance,POWER_BI_PRO`r`nDepartment,Engineering,SPE_E3`r`nCountry,Sweden,SPE_E3`r`n"
    $headerOnly = "Attribute,Value,SkuPartNumber`r`n"
    $fix2 = Join-Path $tmp 'two\mgg.db'; $fix1 = Join-Path $tmp 'one\mgg.db'
    New-Fixture $fix2 2 $headerOnly
    New-Fixture $fix1 1 $baseline
    function RunOn([string]$Db) {
        $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
        @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $o = & pwsh -NoProfile -File $script -ConfigPath $cfg -File $shipped 2>&1 | Out-String
        $code = $LASTEXITCODE
        # -File installs views that belong to no pack, so no basis tables come with it; the dashboard checks (R11) read Mgg_ViewBasis, so the home report is installed here, as an operator does
        $null = & pwsh -NoProfile -File $script -ConfigPath $cfg -Report home 2>&1 | Out-String
        [pscustomobject]@{ Code = $code; Output = $o }
    }
    function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
    function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f }) -join ',' }

    # ---------------------------------------------------------------- R8 the new views on a fixture with two loads
    $r = RunOn $fix2
    Check 'R8 report installs on the two-load fixture, every view readable' ($r.Code -eq 0 -and $r.Output -match "views=$viewCount notReadable=0") $r.Output
    $d = QOn $fix2 'SELECT SkuPartNumber, PreviousEnabledUnits, EnabledUnits, EnabledChange, PreviousConsumedUnits, ConsumedUnits, ConsumedChange FROM Licence_PoolChange ORDER BY SkuPartNumber'
    Check 'R8 pool change: two licences (the one new in load 2 has no earlier load)' ($d.Count -eq 2 -and (Names $d 'SkuPartNumber') -eq 'POWER_BI_PRO,SPE_E3') (Names $d 'SkuPartNumber')
    Check 'R8 pool change: SPE_E3 100 to 110 purchased (+10), 90 to 95 consumed (+5)' ([int]$d[1].PreviousEnabledUnits -eq 100 -and [int]$d[1].EnabledUnits -eq 110 -and [int]$d[1].EnabledChange -eq 10 -and [int]$d[1].PreviousConsumedUnits -eq 90 -and [int]$d[1].ConsumedUnits -eq 95 -and [int]$d[1].ConsumedChange -eq 5)
    Check 'R8 pool change: POWER_BI_PRO purchased 0, consumed +2' ([int]$d[0].EnabledChange -eq 0 -and [int]$d[0].ConsumedChange -eq 2)
    $d = QOn $fix2 'SELECT Change, UserPrincipalName, SkuPartNumber, AssignmentPath, PreviousLoadedUtc, LoadedUtc FROM Licence_UserChange ORDER BY Change, UserPrincipalName, SkuPartNumber'
    Check 'R8 user change: gained ada and eve (POWER_BI_PRO), lost bob (SPE_E3), nothing else' ($d.Count -eq 3 -and ((@($d | ForEach-Object { "$($_.Change):$($_.UserPrincipalName):$($_.SkuPartNumber)" }) -join ',') -eq 'Gained:ada@contoso.com:POWER_BI_PRO,Gained:eve@contoso.com:POWER_BI_PRO,Lost:bob@contoso.com:SPE_E3')) ((@($d | ForEach-Object { "$($_.Change):$($_.UserPrincipalName):$($_.SkuPartNumber)" })) -join ',')
    Check 'R8 user change: path is the path in the load where it was held' ($d[0].AssignmentPath -eq 'Direct' -and $d[2].AssignmentPath -eq 'Group')
    Check 'R8 user change: names the two loads' ($d[0].PreviousLoadedUtc -lt $d[0].LoadedUtc -and $d[0].LoadedUtc -like '2026-12-15*') "$($d[0].PreviousLoadedUtc) $($d[0].LoadedUtc)"

    # ---------------------------------------------------------------- R9 one load: zero rows, no error
    $r = RunOn $fix1
    Check 'R9 report installs on the one-load fixture' ($r.Code -eq 0 -and $r.Output -match "views=$viewCount notReadable=0") $r.Output
    Check 'R9 pool change: zero rows with one load' ((QOn $fix1 'SELECT * FROM Licence_PoolChange').Count -eq 0)
    Check 'R9 user change: zero rows with one load' ((QOn $fix1 'SELECT * FROM Licence_UserChange').Count -eq 0)

    # ---------------------------------------------------------------- R10 drift against the baseline
    Check 'R10 empty baseline (header line only): zero rows, no error' ((QOn $fix2 'SELECT * FROM Licence_Drift').Count -eq 0)
    $s = Open-MggStore -Path $fix2 -DriverPath $DriverPath
    try { $null = Import-MggSetupTable -Store $s -Path (Join-Path (Split-Path -Parent $fix2) 'LicenceBaseline.csv') -ErrorAction Stop } finally { Close-MggStore -Store $s }
    [IO.File]::WriteAllText((Join-Path (Split-Path -Parent $fix2) 'LicenceBaseline.csv'), $baseline, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $fix2 -DriverPath $DriverPath
    try { $null = Import-MggSetupTable -Store $s -Path (Join-Path (Split-Path -Parent $fix2) 'LicenceBaseline.csv') } finally { Close-MggStore -Store $s }
    $d = QOn $fix2 'SELECT Kind, UserPrincipalName, SkuPartNumber FROM Licence_Drift ORDER BY Kind, UserPrincipalName, SkuPartNumber'
    $got = (@($d | ForEach-Object { "$($_.Kind):$($_.UserPrincipalName):$($_.SkuPartNumber)" })) -join ','
    Check 'R10 baseline: Missing bob x2 and cy, Extra cy' ($got -eq 'Extra:cy@contoso.com:POWER_BI_PRO,Missing:bob@contoso.com:POWER_BI_PRO,Missing:bob@contoso.com:SPE_E3,Missing:cy@contoso.com:SPE_E3') $got
    Check 'R10 user matched by no rule (eve) is not listed' (@($d | Where-Object { $_.UserPrincipalName -like 'eve@*' }).Count -eq 0)
    Check 'R10 disabled account (dee) is not listed' (@($d | Where-Object { $_.UserPrincipalName -like 'dee@*' }).Count -eq 0)
    Check 'R10 user who matches the baseline (ada, fay) is not listed' (@($d | Where-Object { $_.UserPrincipalName -like 'ada@*' -or $_.UserPrincipalName -like 'fay@*' }).Count -eq 0)
    Check 'R10 one load fixture with the baseline: drift is computed too' ((QOn $fix1 'SELECT * FROM Licence_Drift').Count -gt 0)

    # ---------------------------------------------------------------- R10b a fresh install, no baseline file anywhere
    $fixNo = Join-Path $tmp 'nobaseline\mgg.db'
    New-Fixture $fixNo 2 $null
    Check 'R10b fixture has no Setup_LicenceBaseline yet' ((QOn $fixNo "SELECT name FROM sqlite_master WHERE name = 'Setup_LicenceBaseline'").Count -eq 0)
    $r = RunOn $fixNo
    Check 'R10b install creates the declared setup table empty and every view is readable' ($r.Code -eq 0 -and $r.Output -match 'setupTable=Setup_LicenceBaseline result="created empty"' -and $r.Output -match "views=$viewCount notReadable=0") $r.Output
    Check 'R10b Licence_Drift: zero rows, no error' ((QOn $fixNo 'SELECT * FROM Licence_Drift').Count -eq 0)
    $cols = QOn $fixNo "SELECT name, type FROM pragma_table_info('Setup_LicenceBaseline') ORDER BY cid"
    $colText = (@($cols | ForEach-Object { "$($_.name):$($_.type)" }) -join ',')
    Check 'R10b the table has the three columns, all TEXT, like an imported file' ($colText -eq 'Attribute:TEXT,Value:TEXT,SkuPartNumber:TEXT') $colText
    $r = RunOn $fixNo
    Check 'R10b installing again: nothing created, exit 0' ($r.Code -eq 0 -and $r.Output -notmatch 'created empty') $r.Output
    $csvNo = Join-Path (Split-Path -Parent $fixNo) 'LicenceBaseline.csv'
    [IO.File]::WriteAllText($csvNo, $baseline, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $fixNo -DriverPath $DriverPath
    try { $imp = Import-MggSetupTable -Store $s -Path $csvNo } finally { Close-MggStore -Store $s }
    Check 'R10b a CSV imported after the install replaces the empty table' ($imp.Result -eq 'loaded' -and $imp.Rows -eq 4 -and (QOn $fixNo 'SELECT * FROM Licence_Drift').Count -eq 4)
    $r = RunOn $fixNo
    Check 'R10b installing with a loaded baseline keeps its rows' ($r.Code -eq 0 -and $r.Output -notmatch 'created empty' -and [int](QOn $fixNo 'SELECT COUNT(*) AS N FROM Setup_LicenceBaseline')[0].N -eq 4 -and (QOn $fixNo 'SELECT * FROM Licence_Drift').Count -eq 4) $r.Output
    $r = RunOn $fix2
    Check 'R10b the fixture that had its baseline loaded before the report keeps it too' ($r.Code -eq 0 -and [int](QOn $fix2 'SELECT COUNT(*) AS N FROM Setup_LicenceBaseline')[0].N -eq 4)
    $badDecl = Join-Path $tmp 'baddecl'; $null = New-Item -ItemType Directory -Force -Path $badDecl
    [IO.File]::WriteAllText((Join-Path $badDecl 'views.sql'), "DROP VIEW IF EXISTS DemoD;`nCREATE VIEW DemoD AS SELECT 1 AS A;")
    [IO.File]::WriteAllText((Join-Path $badDecl 'setup-tables.txt'), "# c`nNo colon here`n")
    $o = & pwsh -NoProfile -File $script -ConfigPath (Join-Path (Split-Path -Parent $fix2) 'mgg.json') -File (Join-Path $badDecl 'views.sql') 2>&1 | Out-String
    Check 'R10b a malformed setup-tables.txt is refused (exit 2)' ($LASTEXITCODE -eq 2 -and $o -match 'ERROR report') $o

    # ---------------------------------------------------------------- R11 the dashboards
    function SubVars([string]$Q, $Vals) {
        [regex]::Replace($Q, '\$\{(\w+):sqlstring\}', { param($m) (@($Vals[$m.Groups[1].Value]) | ForEach-Object { "'" + ([string]$_).Replace("'", "''") + "'" }) -join ',' })
    }
    function VarValues($dd, [bool]$FirstClass, [string]$Db = '') {
        if (-not $Db) { $Db = $fix2 }
        $vals = @{}
        foreach ($v in @($dd.templating.list)) {
            $n = [string]$v.name
            if ($v.type -eq 'query') {
                $rows = QOn $Db (SubVars ([string]$v.query) $vals)
                $vals[$n] = @($rows | ForEach-Object { [string]($_.PSObject.Properties | Select-Object -First 1).Value } | Where-Object { $_ -ne '' })
                if ($FirstClass -and $n -eq 'licence_class') { $vals[$n] = @($vals[$n] | Select-Object -First 1) }
            }
            elseif ($v.type -eq 'custom') { $vals[$n] = @(([string]$v.query) -split ',') }
        }
        $vals
    }
    # the dashboards of the licences pack = the set the rule gives (src\lib\Mgg.PackDashboards.ps1): the hand-made one until the pack is switched, then grafana-generated
    $licSet = Get-MggPackDashboardSet -PackPath (Join-Path $root 'reports\licences')
    $handMade = ($licSet.Source -eq 'grafana')
    Write-Host "INFO  licences dashboards: $($licSet.Source) ($(@($licSet.Files).Count) files)$(if ($licSet.Note) { '; ' + $licSet.Note })"
    $gdir = $licSet.Folder
    $files = @($licSet.Files)
    if ($handMade) { Check 'R11 eight page dashboards' ($files.Count -eq 8) "$($files.Count)" } else { Check 'R11 the switched licences pack has dashboards (the generic checks R11g run on them)' ($files.Count -ge 1) "$($files.Count)" }
    $dash = [ordered]@{}
    foreach ($f in $files) {
        try { $dash[$f.Name] = Get-Content -LiteralPath $f.FullName -Raw -Encoding utf8 | ConvertFrom-Json } catch { Check "R11 $($f.Name) parses" $false $_.Exception.Message }
    }
    Check 'R11 every dashboard file parses' ($dash.Count -eq $files.Count)
    $uids = @($dash.Values | ForEach-Object { [string]$_.uid })
    $uidPrefix = if ($handMade) { 'mgg-lic-*' } else { 'mggp_licences_*' }      # hand-made uids are mgg-lic-..., generated ones mggp_<pack>_...
    Check "R11 uids are unique and start with $($uidPrefix.TrimEnd('*'))" (($uids | Select-Object -Unique).Count -eq $uids.Count -and @($uids | Where-Object { $_ -notlike $uidPrefix }).Count -eq 0) ($uids -join ',')
    if (-not $handMade) {
        $viewsOnFixture = @((QOn $fix2 "SELECT name FROM sqlite_master WHERE type IN ('view','table')") | ForEach-Object { ([string]$_.name).ToLowerInvariant() })
        foreach ($name in $dash.Keys) {
            $dd = $dash[$name]; $np = 0; $ids = [System.Collections.Generic.List[int]]::new(); $missing = [System.Collections.Generic.List[string]]::new()
            $walk = $null; $walk = { param($ps) foreach ($p in @($ps)) { $ids.Add([int]$p.id); if ($p.panels) { & $walk $p.panels }; foreach ($t in @($p.targets)) { foreach ($m in [regex]::Matches([string]$t.rawQueryText, '(?i)\b(?:FROM|JOIN)\s+"?(Licence_\w+)')) { if ($m.Groups[1].Value.ToLowerInvariant() -notin $viewsOnFixture) { $missing.Add($m.Groups[1].Value) } } } } }
            & $walk $dd.panels
            Check "R11g $name has a description, unique panel ids, and every Licence_ view it reads exists" ([bool]$dd.description -and ($ids | Select-Object -Unique).Count -eq $ids.Count -and $missing.Count -eq 0) (($missing | Select-Object -Unique) -join ',')
        }
    }
    if ($handMade) {
    $allTitles = @(Get-ChildItem -LiteralPath $gdir -Filter '*.json' -File | ForEach-Object { [string](Get-Content -LiteralPath $_.FullName -Raw -Encoding utf8 | ConvertFrom-Json).title })
    Check 'R11 every dashboard of the pack has a number in its name and the numbers are 1 to N without gaps' ((@($allTitles | ForEach-Object { if ($_ -match '^(\d+) ') { [int]$Matches[1] } else { 0 } } | Sort-Object) -join ',') -eq ((1..$allTitles.Count) -join ',')) ($allTitles -join ' | ')
    }
    function Flat($panels) { foreach ($p in @($panels)) { $p; if ($p.panels) { Flat $p.panels } } }
    $sqlOnly = '^(Licence_\w+|Feed_DataFreshness|Mgg_ViewBasis)$'
    $tested = 0
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]
        Check "R11 $name has the tag mgg-licences" (@($dd.tags) -contains 'mgg-licences')
        $lk = @($dd.links)
        Check "R11 $name has a dashboards link by tag as a strip, keeping time and variables" ($lk.Count -eq 1 -and $lk[0].type -eq 'dashboards' -and @($lk[0].tags) -contains 'mgg-licences' -and $lk[0].asDropdown -eq $false -and $lk[0].keepTime -eq $true -and $lk[0].includeVars -eq $true)
        Check "R11 $name has a description (its question)" ([bool]$dd.description)
        $panels = @(Flat $dd.panels)
        Check "R11 $name has a Data as of panel" (@($panels | Where-Object { $_.title -eq 'Data as of' }).Count -eq 1)
        Check "R11 $name panel ids are unique" ((@($panels | ForEach-Object { $_.id }) | Select-Object -Unique).Count -eq $panels.Count)
        $varNames = @($dd.templating.list | ForEach-Object { [string]$_.name })
        $cc = @($dd.templating.list | Where-Object { $_.name -eq 'licence_class' })[0]
        Check "R11 $name opens on Licence class = Paid (free licences off by default), All stays selectable" (@($cc.current.value) -join ',' -eq 'Paid' -and $cc.includeAll -eq $true -and $cc.multi -eq $true)
        Check "R11 $name has Licence class before Licence, and Licence is chained to it" ($varNames.IndexOf('licence_class') -ge 1 -and $varNames.IndexOf('licence_class') -lt $varNames.IndexOf('licence') -and ([string](@($dd.templating.list | Where-Object { $_.name -eq 'licence' })[0].query)) -like '*${licence_class:sqlstring}*') ($varNames -join ',')
        # the values each variable takes on the two-load fixture: all of them, or (class) the first class only with the licences chained to it
        $valueSets = [ordered]@{ all = (VarValues $dd $false); cls = (VarValues $dd $true) }
        $valueSets.one = @{}; foreach ($k in $valueSets.all.Keys) { $valueSets.one[$k] = @($valueSets.all[$k] | Select-Object -First 1) }
        Check "R11 ${name}: the class has values and the first class has fewer licences than all of them" (@($valueSets.all['licence_class']).Count -ge 2 -and @($valueSets.cls['licence']).Count -lt @($valueSets.all['licence']).Count -and @($valueSets.cls['licence']).Count -ge 1) "$(@($valueSets.all['licence']).Count)/$(@($valueSets.cls['licence']).Count)"
        $valueSets.one['user'] = @('ada'); $valueSets.all['user'] = @(''); $valueSets.cls['user'] = @('')
        foreach ($mode in 'all', 'one', 'cls') {
            $values = $valueSets[$mode]
            foreach ($p in $panels) {
                if (-not $p.targets) { continue }
                foreach ($t in @($p.targets)) {
                    $q = [string]$t.rawQueryText
                    if ($mode -eq 'all') {
                        if ($q -notmatch 'FROM|SELECT') { continue }
                        Check "R11 $name / $($p.title): queryText equals rawQueryText" ([string]$t.queryText -ceq $q)
                        foreach ($m in [regex]::Matches($q, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)')) { if ($m.Groups[1].Value -notmatch $sqlOnly -and $m.Groups[1].Value -notin @('b', 'f', 'a', 'u', 'r', 'e', 'tot', 'x', 'g', 'n')) { Check "R11 $name / $($p.title): reads only views" $false $m.Groups[1].Value } }
                        foreach ($m in [regex]::Matches($q, '\$\{(\w+):sqlstring\}')) { if ($varNames -notcontains $m.Groups[1].Value) { Check "R11 $name / $($p.title): uses a variable the dashboard has" $false $m.Groups[1].Value } }
                    }
                    foreach ($db in $fix2, $fix1) {
                        $sql = (SubVars $q $values).Replace('$__from', '0').Replace('$__to', '4102444800000')
                        if ($sql -match '\$\{|\$__') { Check "R11 $name / $($p.title): every variable substituted" $false $sql; continue }
                        $tested++
                        try { $null = QOn $db $sql } catch { Check "R11 $name / $($p.title) ($mode, $(Split-Path -Leaf (Split-Path -Parent $db))) runs" $false $_.Exception.Message }
                    }
                }
            }
        }
        # data links lead to a dashboard of ours, with variables that dashboard has
        foreach ($p in $panels) {
            $urls = @()
            if ($p.fieldConfig.defaults.links) { $urls += @($p.fieldConfig.defaults.links | ForEach-Object { [string]$_.url }) }
            foreach ($o in @($p.fieldConfig.overrides)) { foreach ($pr in @($o.properties)) { if ($pr.id -eq 'links') { $urls += @($pr.value | ForEach-Object { [string]$_.url }) } } }
            foreach ($u in $urls) {
                $mm = [regex]::Match($u, '^/d/([\w-]+)\?(.*)$')
                $target = @($dash.Values | Where-Object { $_.uid -eq $mm.Groups[1].Value })
                $ok = $mm.Success -and $target.Count -eq 1
                if ($ok) {
                    $tv = @($target[0].templating.list | ForEach-Object { [string]$_.name })
                    foreach ($x in [regex]::Matches($mm.Groups[2].Value, 'var-(\w+)=')) { if ($tv -notcontains $x.Groups[1].Value) { $ok = $false } }
                    foreach ($x in [regex]::Matches($u, '\$\{(\w+):queryparam\}')) { if ($varNames -notcontains $x.Groups[1].Value) { $ok = $false } }
                }
                Check "R11 $name / $($p.title): data link goes to a dashboard here" $ok $u
            }
        }
    }
    Check 'R11 queries were run' ($tested -gt 100) "$tested"
    $pageNames = @($dash.Values | ForEach-Object { [string]$_.title })
    Check 'R11 every data link target exists (page strip has eight pages)' ($pageNames.Count -eq 8)
    }

    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    # ---------------------------------------------------------------- R12 what a few panels show on the two-load fixture
    function PanelRows([string]$File, [string]$Title) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        $q = [string]$p.targets[0].rawQueryText
        $q = [regex]::Replace($q, '\$\{(\w+):sqlstring\}', { param($m) $n = $m.Groups[1].Value; if ($n -eq 'user') { "''" } elseif ($n -eq 'licence') { "'SPE_E3','POWER_BI_PRO','VISIOCLIENT'" } elseif ($n -eq 'kind') { "'Missing','Extra'" } else { "''" } })
        QOn $fix2 $q.Replace('$__from', '0').Replace('$__to', '4102444800000')
    }
    $d = PanelRows 'licences-changes.json' 'Who gained or lost a licence (users, between the two newest loads of the user licence feed)'
    $got = (@($d | ForEach-Object { "$($_.Licence):$($_.Gained):$($_.Lost)" }) | Sort-Object) -join ','
    Check 'R12 Change log: gained and lost per licence' ($got -eq 'POWER_BI_PRO:2:0,SPE_E3:0:1') $got
    $d = PanelRows 'licences-groups.json' 'Drift against the expected licences'
    $got = (@($d | ForEach-Object { "$($_.Licence):$($_.Missing):$($_.Extra)" }) | Sort-Object) -join ','
    Check 'R12 Groups: drift per licence' ($got -eq 'POWER_BI_PRO:1:1,SPE_E3:2:0') $got
    $d = PanelRows 'licences-groups.json' 'Drift: users'
    Check 'R12 Groups: drift user rows' ($d.Count -eq 4) "$($d.Count)"
    $d = PanelRows 'licences-changes.json' 'Pool changes between loads (seats Microsoft counts; purchased or consumed moved)'
    Check 'R12 Change log: pool changes listed' ($d.Count -eq 2) "$($d.Count)"

    # panels that read the dashboard's own variables, all at their All value
    function PanelAt([string]$File, [string]$Title, [string]$User = '', [string]$Db = '') {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        $v = VarValues $dd $false; $v['user'] = @($User)
        QOn $(if ($Db) { $Db } else { $fix2 }) ((SubVars ([string]$p.targets[0].rawQueryText) $v).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    $d = PanelAt 'licences-lookup.json' 'Users and their licences' ''
    Check 'R12 Look-up: an empty search lists rows (no filter)' ($d.Count -ge 6) "$($d.Count)"
    $d = PanelAt 'licences-lookup.json' 'Users and their licences' 'ADA'
    Check 'R12 Look-up: the search is contains and case ignored, on user and display name' ($d.Count -eq 2 -and @($d | Where-Object { $_.User -like 'ada@*' }).Count -eq 2) "$($d.Count)"
    $d = PanelAt 'licences-lookup.json' 'Users and their licences' 'Lund'
    Check 'R12 Look-up: the search also matches the display name' (@($d | Where-Object { $_.User -like 'fay@*' }).Count -ge 1 -and @($d | Where-Object { $_.User -notlike 'fay@*' }).Count -eq 0)
    $d = PanelAt 'licences-lookup.json' 'Users and their licences' '%'
    Check 'R12 Look-up: a % in the search is a plain character (nothing matches, the table says so)' ($d.Count -eq 1 -and $d[0].User -like 'No assignment matches*')
    $d = PanelAt 'licences-lookup.json' 'Showing' ''
    Check 'R12 Look-up: the total is shown next to the table' ((@($d)[0].PSObject.Properties | Select-Object -First 1).Value -match '^Showing \d+ of \d+ assignments, \d+ users$') ((@($d)[0].PSObject.Properties | Select-Object -First 1).Value)
    $showPanel = @((Get-Content -Raw (Join-Path $root 'reports\licences\grafana\licences-lookup.json') | ConvertFrom-Json -Depth 100).panels | Where-Object { $_.title -eq 'Showing' })[0]
    Check 'R12 Look-up: the Showing line has a fixed, normal text size (not the tiny auto size of a 2-high panel)' ($showPanel.options.text.valueSize -ge 14 -and $showPanel.options.text.valueSize -le 24) ($showPanel.options.text | ConvertTo-Json -Compress)
    $d = PanelAt 'licences-lookup.json' 'Departments and their licences' ''
    Check 'R12 Look-up: the nested table query gives one row per department and licence with the parent figures' ($d.Count -ge 4 -and $null -ne $d[0].'Licensed users' -and $null -ne $d[0].Assignments -and $null -ne $d[0].Licence -and $null -ne $d[0].Department) "$($d.Count)"
    $np = @(Flat $dash['licences-lookup.json'].panels | Where-Object { $_.title -eq 'Departments and their licences' })[0]
    $tr = @($np.transformations | Where-Object { $_.id -eq 'groupToNestedTable' })
    Check 'R12 Look-up: the nested table has the groupToNestedTable transformation, grouping on Department' ($np.type -eq 'table' -and $tr.Count -eq 1 -and $tr[0].options.fields.Department.operation -eq 'groupby' -and $tr[0].options.fields.Assignments.operation -eq 'aggregate')
    $wide = @(Flat $dash['licences-lookup.json'].panels | Where-Object { $_.title -eq 'Assignments: department by licence' })
    Check 'R12 Look-up: the wide matrix is kept (in a collapsed row) with a minimum column width and a visible scale' ($wide.Count -eq 1 -and $wide[0].fieldConfig.defaults.custom.minWidth -ge 60 -and $wide[0].fieldConfig.defaults.thresholds.steps.Count -ge 4)
    # nothing in the eight dashboards waits for text: the only text box is the user search, and an empty one is no filter
    $waiting = @($dash.Values | ForEach-Object { Flat $_.panels } | Where-Object { $_.targets } | Where-Object { [string]$_.targets[0].rawQueryText -match "\$\{\w+:sqlstring\} <> ''" })
    Check 'R12 no panel is empty until something is typed' ($waiting.Count -eq 0) (($waiting | ForEach-Object { $_.title }) -join ',')
    }

    # ---------------------------------------------------------------- R13 licence classes
    $cls = QOn $fix2 'SELECT SkuPartNumber, Class, Source FROM Licence_Class ORDER BY SkuPartNumber'
    $got = (@($cls | ForEach-Object { "$($_.SkuPartNumber):$($_.Class):$($_.Source)" }) -join ',')
    Check 'R13 empty mapping: the default rule only (FLOW_FREE is Free, the others Paid), one row per licence' ($got -eq 'FLOW_FREE:Free:Default,POWER_BI_PRO:Paid:Default,SPE_E3:Paid:Default,VISIOCLIENT:Paid:Default') $got
    Check 'R13 the table behind it was created empty by the install' ([int](QOn $fix2 'SELECT COUNT(*) AS N FROM Setup_LicenceClass')[0].N -eq 0)
    $mapCsv = Join-Path (Split-Path -Parent $fix2) 'LicenceClass.csv'
    [IO.File]::WriteAllText($mapCsv, "SkuPartNumber,Class`r`nFLOW_FREE,Paid`r`nvisioclient, Add-on `r`nspe_e3,Core`r`nspe_e3,Zeta`r`n,Nothing`r`n", [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $fix2 -DriverPath $DriverPath
    try { $null = Import-MggSetupTable -Store $s -Path $mapCsv } finally { Close-MggStore -Store $s }
    $cls = QOn $fix2 'SELECT SkuPartNumber, Class, Source FROM Licence_Class ORDER BY SkuPartNumber'
    $got = (@($cls | ForEach-Object { "$($_.SkuPartNumber):$($_.Class):$($_.Source)" }) -join ',')
    Check 'R13 the mapping wins (any class text, part number case and spaces ignored, one row per licence even with two mapping rows)' ($got -eq 'FLOW_FREE:Paid:Mapping,POWER_BI_PRO:Paid:Default,SPE_E3:Core:Mapping,VISIOCLIENT:Add-on:Mapping') $got
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    $cv = @($dash['licences-pool.json'].templating.list | Where-Object { $_.name -eq 'licence_class' })[0]
    $vals = @((QOn $fix2 ([string]$cv.query)) | ForEach-Object { [string]$_.Class })
    Check 'R13 the Licence class dropdown lists the classes that exist, a customer class included' (($vals -join ',') -eq 'Add-on,Core,Paid') ($vals -join ',')
    $v = VarValues $dash['licences-pool.json'] $false
    Check 'R13 Licence is chained: with all classes it has every licence' (@($v['licence']).Count -eq 4) (@($v['licence']) -join ',')
    $d = PanelAt 'licences-pool.json' 'Licences'
    Check 'R13 a panel with a licence dimension follows the class (card counts all four)' ((@($d)[0].PSObject.Properties | Select-Object -First 1).Value -eq 4)
    }

    # ---------------------------------------------------------------- R14 groups: licensed never above members; states without an error; empty states say why
    $g = QOn $fix2 "SELECT Members, Licensed, LicensedNotMember, MembersWithoutLicence, InError FROM Licence_Group WHERE SkuPartNumber = 'SPE_E3'"
    Check 'R14 Licence_Group: 2 members, 1 licensed, 1 licensed without being a member, 1 member without the licence, 1 in error' ($g.Count -eq 1 -and [int]$g[0].Members -eq 2 -and [int]$g[0].Licensed -eq 1 -and [int]$g[0].LicensedNotMember -eq 1 -and [int]$g[0].MembersWithoutLicence -eq 1 -and [int]$g[0].InError -eq 1) ($g | ConvertTo-Json -Compress)
    Check 'R14 Licence_Group: Licensed is never above Members and nothing is negative' ([int](QOn $fix2 'SELECT COUNT(*) AS N FROM Licence_Group WHERE Licensed > Members OR MembersWithoutLicence < 0 OR LicensedNotMember < 0')[0].N -eq 0)
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    $d = PanelAt 'licences-groups.json' 'Licensing groups: members and licensed'
    Check 'R14 Groups table: percentage 50, without licence 1, licensed not a member 1' ($d.Count -eq 1 -and [double]$d[0].'Licensed %' -eq 50 -and [int]$d[0].'Members without licence' -eq 1 -and [int]$d[0].'Licensed, not a member' -eq 1) ($d | ConvertTo-Json -Compress)
    $cols = @($d[0].PSObject.Properties | ForEach-Object { $_.Name })
    Check 'R14 Groups table: processing state comes before the numbers' ($cols.IndexOf('Processing state') -lt $cols.IndexOf('Members')) ($cols -join ',')
    $gp = @(Flat $dash['licences-groups.json'].panels | Where-Object { $_.title -eq 'Licensing groups: members and licensed' })[0]
    $gov = @($gp.fieldConfig.overrides | Where-Object { $_.matcher.options -eq 'Licensed %' })[0]
    $th = @(($gov.properties | Where-Object { $_.id -eq 'thresholds' }).value.steps)
    Check 'R14 Groups table: the percentage turns green at 100 and is never red' ($th.Count -eq 3 -and $th[2].value -eq 100 -and $th[2].color -eq '#0aac23' -and @($th | Where-Object { $_.color -eq 'red' }).Count -eq 0)
    }
    $st = QOn $fix2 "SELECT State, SkuPartNumber, NoError FROM Licence_AssignmentState WHERE State <> 'Active' AND NoError > 0"
    Check 'R14 Licence_AssignmentState: one suspended assignment without an error' ($st.Count -eq 1 -and $st[0].State -eq 'Suspended' -and $st[0].SkuPartNumber -eq 'VISIOCLIENT' -and [int]$st[0].NoError -eq 1) ($st | ConvertTo-Json -Compress)
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    $d = PanelAt 'licences-failures.json' 'Not active, no error'
    Check 'R14 Failures card counts it' ((@($d)[0].PSObject.Properties | Select-Object -First 1).Value -eq 1)
    $d = PanelAt 'licences-failures.json' 'Not active, no error: by state and licence'
    Check 'R14 Failures table lists it by state and licence' ($d.Count -eq 1 -and $d[0].State -eq 'Suspended' -and [int]$d[0].'Assignments, no error' -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelAt 'licences-failures.json' 'Errors by type' '' $fix1
    Check 'R14 empty state: no errors, the bars say so' ($d.Count -eq 1 -and $d[0].Error -eq 'No assignment errors reported')
    $d = PanelAt 'licences-failures.json' 'Errors by group and licence' '' $fix1
    Check 'R14 empty state: no errors, the group table says so' ($d.Count -eq 1 -and $d[0].Group -eq 'No assignment errors reported')
    $d = PanelAt 'licences-changes.json' 'Pool changes between loads (seats Microsoft counts; purchased or consumed moved)' '' $fix1
    Check 'R14 empty state: one load, the change log asks for a second' ($d.Count -eq 1 -and $d[0].'Load (UTC)' -eq 'Needs a second load of graph-licenses')
    }
    $fixEmpty = Join-Path $tmp 'emptybaseline\mgg.db'
    New-Fixture $fixEmpty 2 $headerOnly
    $r = RunOn $fixEmpty
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    $d = PanelAt 'licences-groups.json' 'Drift against the expected licences' '' $fixEmpty
    Check 'R14 empty state: no baseline rows, the drift table says so' ($d.Count -eq 1 -and $d[0].Licence -like 'No baseline loaded*') (($d | ConvertTo-Json -Compress))
    $d = PanelAt 'licences-groups.json' 'Drift: users' '' $fixEmpty
    Check 'R14 empty state: no baseline rows, the drift users table says so' ($d.Count -eq 1 -and $d[0].Kind -like 'No baseline loaded*')
    $d = PanelAt 'licences-groups.json' 'Drift against the expected licences'
    Check 'R14 a panel with rows shows no placeholder row' ($d.Count -ge 1 -and @($d | Where-Object { $_.Licence -like 'No *' -or $_.Licence -like 'Every user*' }).Count -eq 0)
    }

    # ---------------------------------------------------------------- R15 the Overview gauge row and the Overview as a whole
    $extra = @((Sku 'bbbbbbbb-0000-0000-0000-00000000000a' 'EXTRA_A' 90 10), (Sku 'bbbbbbbb-0000-0000-0000-00000000000b' 'EXTRA_B' 80 80), (Sku 'bbbbbbbb-0000-0000-0000-00000000000c' 'EXTRA_C' 70 5),
               (Sku 'bbbbbbbb-0000-0000-0000-00000000000d' 'EXTRA_D' 60 59), (Sku 'bbbbbbbb-0000-0000-0000-00000000000e' 'EXTRA_E' 50 1), (Sku 'bbbbbbbb-0000-0000-0000-00000000000f' 'EXTRA_F' 40 1),
               (Sku 'bbbbbbbb-0000-0000-0000-000000000010' 'EXTRA_ZERO' 0 0), (Sku 'bbbbbbbb-0000-0000-0000-000000000011' 'POWER_BI_STANDARD' 1000000 500))
    $fixG = Join-Path $tmp 'gauge\mgg.db'
    New-Fixture $fixG 1 $headerOnly $extra
    $null = RunOn $fixG
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    $gq = [string](@(Flat $dash['licences-overview.json'].panels | Where-Object { $_.type -eq 'gauge' })[0].targets[0].rawQueryText)
    function GaugeRows([string[]]$Classes) {
        $lic = @((QOn $fixG ("SELECT SkuPartNumber FROM Licence_Class WHERE Class IN (" + (($Classes | ForEach-Object { "'$_'" }) -join ',') + ")")) | ForEach-Object { [string]$_.SkuPartNumber })
        QOn $fixG (SubVars $gq @{ licence = $lic })
    }
    $gr = GaugeRows @('Paid')
    $names = @($gr | ForEach-Object { ([string]$_.Licence -split '\s+')[0] }) -join ','
    Check 'R15 gauge row, Paid: the six largest by purchased units (a licence with zero purchased and a free licence are out)' ($gr.Count -eq 6 -and $names -eq 'SPE_E3,EXTRA_A,EXTRA_B,EXTRA_C,EXTRA_D,EXTRA_E') $names
    Check 'R15 gauge row: the name line has consumed and purchased, the value is the share' ($gr[0].Licence -eq 'SPE_E3  90 of 100' -and [double]$gr[0].Used -eq 90)
    Check 'R15 gauge row: a licence at its purchased units shows 100' ([double]((GaugeRows @('Paid', 'Free')) | Where-Object { $_.Licence -like 'EXTRA_B*' }).Used -eq 100)
    $gr = GaugeRows @('Paid', 'Free')
    Check 'R15 gauge row follows the class: with Free ticked the large free licence comes first' ($gr.Count -eq 6 -and $gr[0].Licence -like 'POWER_BI_STANDARD*') ($gr[0].Licence)
    Check 'R15 gauge row: never above 100 and never negative' (@($gr | Where-Object { [double]$_.Used -gt 100 -or [double]$_.Used -lt 0 }).Count -eq 0)
    $gr = GaugeRows @('Nope')
    Check 'R15 gauge row: nothing selected gives the one explanatory row' ($gr.Count -eq 1 -and $gr[0].Licence -like 'No licence with purchased units*')
    $gp = @(Flat $dash['licences-overview.json'].panels | Where-Object { $_.type -eq 'gauge' })[0]
    Check 'R15 gauge panel: one gauge per row (values true, limit 6), blue below 95, amber 95, red 100' ($gp.options.reduceOptions.values -eq $true -and $gp.options.reduceOptions.limit -eq 6 -and @($gp.fieldConfig.defaults.thresholds.steps).Count -eq 3 -and $gp.fieldConfig.defaults.thresholds.steps[1].value -eq 95 -and $gp.fieldConfig.defaults.thresholds.steps[2].value -eq 100)
    $ov = @(Flat $dash['licences-overview.json'].panels)
    Check 'R15 Overview: at most one table' (@($ov | Where-Object { $_.type -eq 'table' }).Count -le 1)
    Check 'R15 Overview: panels sit inside the 24-column grid' (@($ov | Where-Object { $_.gridPos.x + $_.gridPos.w -gt 24 }).Count -eq 0)
    Check 'R15 Overview: the identity colours are the same on the stacked bars and the path donut' ((@(Flat $dash['licences-overview.json'].panels | Where-Object { $_.title -in 'How each licence was assigned', 'Assignment path' } | ForEach-Object { ($_.fieldConfig.overrides | ForEach-Object { "$($_.matcher.options)=$($_.properties[0].value.fixedColor)" } | Sort-Object) -join ';' } | Select-Object -Unique)).Count -eq 1)
    }

    # ================================================================ R16 and on: money, runway, first seen, families, error help, actions
    # A third fixture, dates relative to now so "within the last 30 days" and "not in the future" mean the same on every day the test runs.
    # Five complete loads of graph-licenses: 45, 35, 28, 14 and 7 days ago. The pool at each (purchased/consumed):
    #   SPE_E3 in loads 35..7 days: 200 and 100, 108, 124, 136     POWER_BI_PRO in all five: 100/90     FLOW_FREE in all five: 10000/3000
    #   SPE_E5X in loads 28, 14, 7: 50 and 5, 15, 25               FULL_SKU in loads 35 and 7: 50 and 40, 50
    #   TINY_SKU in loads 14 and 7: 1/1                            VISIOCLIENT in the last load only: 10/1
    # One load of the user licences, the users and the licensing group (7 days ago). Held: ada E3 + E5X direct; bob E3 by the group, TINY direct;
    # cy E3 + E5X direct; dee (disabled) E3 + POWER_BI_PRO direct; eve E3 direct and by the group, POWER_BI_PRO and TINY direct;
    # fay E3 by the group with CountViolation, VISIOCLIENT and FLOW_FREE direct. The group's members: bob, eve, fay.
    $nowUtc = [datetime]::UtcNow
    $ago = @{}; foreach ($d in 45, 35, 28, 14, 7) { $ago[$d] = $nowUtc.AddDays(-$d) }
    $sE3 = 'aaaaaaaa-0000-0000-0000-0000000000a1'; $sBi = 'aaaaaaaa-0000-0000-0000-0000000000a2'; $sVi = 'aaaaaaaa-0000-0000-0000-0000000000a3'; $sE5 = 'aaaaaaaa-0000-0000-0000-0000000000a4'
    $sFr = 'aaaaaaaa-0000-0000-0000-0000000000a5'; $sFu = 'aaaaaaaa-0000-0000-0000-0000000000a6'; $sTi = 'aaaaaaaa-0000-0000-0000-0000000000a7'
    function New-HistFixture([string]$Path) {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        try {
            Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
            Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
            Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
            Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
            Register-MggFeed -Store $s -Name 'exo-mailboxes' -Shape sweep -Connector exo -CadenceMinutes 1440 -Tables 'Exo_Mailbox'
            $pools = @{
                45 = @((Sku $sBi 'POWER_BI_PRO' 100 90), (Sku $sFr 'FLOW_FREE' 10000 3000))
                35 = @((Sku $sE3 'SPE_E3' 200 100), (Sku $sBi 'POWER_BI_PRO' 100 90), (Sku $sFr 'FLOW_FREE' 10000 3000), (Sku $sFu 'FULL_SKU' 50 40))
                28 = @((Sku $sE3 'SPE_E3' 200 108), (Sku $sBi 'POWER_BI_PRO' 100 90), (Sku $sFr 'FLOW_FREE' 10000 3000), (Sku $sE5 'SPE_E5X' 50 5))
                14 = @((Sku $sE3 'SPE_E3' 200 124), (Sku $sBi 'POWER_BI_PRO' 100 90), (Sku $sFr 'FLOW_FREE' 10000 3000), (Sku $sE5 'SPE_E5X' 50 15), (Sku $sTi 'TINY_SKU' 1 1))
                7  = @((Sku $sE3 'SPE_E3' 200 136), (Sku $sBi 'POWER_BI_PRO' 100 90), (Sku $sFr 'FLOW_FREE' 10000 3000), (Sku $sE5 'SPE_E5X' 50 25), (Sku $sFu 'FULL_SKU' 50 50), (Sku $sTi 'TINY_SKU' 1 1), (Sku $sVi 'VISIOCLIENT' 10 1))
            }
            foreach ($d in 45, 35, 28, 14, 7) { Land $s 'graph-licenses' @{ Entra_License = @($pools[$d]) } $ago[$d] }
            $when = $ago[7]
            $held = @((UL 'u1' 'ada@contoso.com' $sE3 '' $null), (UL 'u1' 'ada@contoso.com' $sE5 '' $null),
                      (UL 'u2' 'bob@contoso.com' $sE3 $grp $null), (UL 'u2' 'bob@contoso.com' $sTi '' $null),
                      (UL 'u3' 'cy@contoso.com' $sE3 '' $null), (UL 'u3' 'cy@contoso.com' $sE5 '' $null),
                      (UL 'u4' 'dee@contoso.com' $sE3 '' $null), (UL 'u4' 'dee@contoso.com' $sBi '' $null),
                      (UL 'u5' 'eve@contoso.com' $sE3 '' $null), (UL 'u5' 'eve@contoso.com' $sE3 $grp $null), (UL 'u5' 'eve@contoso.com' $sBi '' $null), (UL 'u5' 'eve@contoso.com' $sTi '' $null),
                      (UL 'u6' 'fay@contoso.com' $sE3 $grp 'CountViolation'), (UL 'u6' 'fay@contoso.com' $sVi '' $null), (UL 'u6' 'fay@contoso.com' $sFr '' $null))
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = $held } $when
            Land $s 'graph-users' @{ Entra_User = @((User 'u1' 'ada@contoso.com' 'Ada Lovelace' 'Finance' 'true'), (User 'u2' 'bob@contoso.com' 'Bob Stone' 'Finance' 'true'), (User 'u3' 'cy@contoso.com' 'Cy Young' 'Engineering' 'true'),
                                                    (User 'u4' 'dee@contoso.com' 'Dee Moss' 'Legal' 'false'), (User 'u5' 'eve@contoso.com' 'Eve Hart' 'Marketing' 'true'), (User 'u6' 'fay@contoso.com' 'Fay Lund' 'Engineering' 'true')) } $when
            # the Exchange side has run and lists a mailbox for somebody else only: dee (disabled) has none, so her licences are reclaim state 1, Certain (the states are tested in Test-LicenceReclaim.ps1)
            Land $s 'exo-mailboxes' @{ Exo_Mailbox = @([ordered]@{ ExternalDirectoryObjectId = 'u9'; UserPrincipalName = 'zed@contoso.com'; PrimarySmtpAddress = 'zed@contoso.com'; DisplayName = 'Zed Pine'; Alias = 'zed'; RecipientTypeDetails = 'UserMailbox'; ArchiveStatus = 'None'; ArchiveGuid = '00000000-0000-0000-0000-000000000000'; LitigationHoldEnabled = 0 }) } $when
            Land $s 'graph-licensing-groups' @{
                Entra_LicensingGroup = @([ordered]@{ GroupId = $grp; DisplayName = 'LIC-SPE-E3'; Criteria = 'has a licence'; GroupTypes = 'DynamicMembership'; MembershipRule = 'user.department -eq "Finance"'; LicenseProcessingState = 'Active'; OnPremisesSyncEnabled = $null })
                Entra_LicensingGroupLicense = @([ordered]@{ GroupId = $grp; SkuId = $sE3; DisabledPlans = '' })
                Entra_LicensingGroupMember = @([ordered]@{ GroupId = $grp; MemberId = 'u2'; ODataType = '#microsoft.graph.user' }, [ordered]@{ GroupId = $grp; MemberId = 'u5'; ODataType = '#microsoft.graph.user' }, [ordered]@{ GroupId = $grp; MemberId = 'u6'; ODataType = '#microsoft.graph.user' })
            } $when
        } finally { Close-MggStore -Store $s }
    }
    function ImportCsv([string]$Db, [string]$Name, [string]$Text) {
        $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"
        [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
        $st = Open-MggStore -Path $Db -DriverPath $DriverPath
        try { $null = Import-MggSetupTable -Store $st -Path $f } finally { Close-MggStore -Store $st }
    }
    function Cells($rows, [string[]]$f) { (@($rows | ForEach-Object { $o = $_; ($f | ForEach-Object { [string]$o.$_ }) -join ':' }) -join ',') }
    function Near($a, [double]$b) { $null -ne $a -and "$a" -ne '' -and [math]::Abs([double]$a - $b) -lt 0.001 }
    $fixH = Join-Path $tmp 'hist\mgg.db'
    New-HistFixture $fixH

    # ---------------------------------------------------------------- R16 every new view is readable on a store with nothing in it, and the install made the new setup tables
    $newViews = 'Licence_Setting', 'Licence_Rule', 'Licence_Price', 'Licence_Cost', 'Licence_ReclaimCost', 'Licence_Seat', 'Licence_Runway', 'Licence_FirstSeen', 'Licence_FamilyRule', 'Licence_FamilyOverlap', 'Licence_ErrorHelp', 'Licence_Action'
    Check 'R16 views.sql defines every new view' (@($newViews | Where-Object { $licViews -notcontains $_ }).Count -eq 0) (($newViews | Where-Object { $licViews -notcontains $_ }) -join ',')
    $fixE = Join-Path $tmp 'emptystore\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $fixE)
    $s = Open-MggStore -Path $fixE -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = RunOn $fixE
    Check 'R16 completely empty store: installs, every view readable' ($r.Code -eq 0 -and $r.Output -match "views=$viewCount notReadable=0") $r.Output
    $bad = @(); foreach ($v in $newViews) { try { $null = QOn $fixE "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'R16 empty store: every new view reads' ($bad.Count -eq 0) ($bad -join '; ')
    $emptyCounts = (@('Licence_Price', 'Licence_Cost', 'Licence_ReclaimCost', 'Licence_Runway', 'Licence_FirstSeen', 'Licence_FamilyOverlap', 'Licence_FamilyRule', 'Licence_Action', 'Licence_Setting', 'Licence_Rule', 'Licence_ErrorHelp') | ForEach-Object { $c = (QOn $fixE "SELECT COUNT(*) AS N FROM $_")[0].N; "$_=$c" }) -join ','
    Check 'R16 empty store: no price, cost, runway, first seen, overlap or finding; settings (21), rules (24) and error help (6) are always there' ($emptyCounts -eq 'Licence_Price=0,Licence_Cost=0,Licence_ReclaimCost=0,Licence_Runway=0,Licence_FirstSeen=0,Licence_FamilyOverlap=0,Licence_FamilyRule=0,Licence_Action=0,Licence_Setting=21,Licence_Rule=24,Licence_ErrorHelp=6') $emptyCounts
    $r = RunOn $fixH

    Check 'R16 history fixture: installs, every view readable' ($r.Code -eq 0 -and $r.Output -match "views=$viewCount notReadable=0") $r.Output
    foreach ($t in 'LicencePrice', 'LicenceFamily', 'LicenceRule', 'LicenceSetting') {
        Check "R16 install created Setup_$t empty" ($r.Output -match "setupTable=Setup_$t result=`"created empty`"" -and [int](QOn $fixH "SELECT COUNT(*) AS N FROM Setup_$t")[0].N -eq 0)
    }
    $colRows = QOn $fixH "SELECT name FROM pragma_table_info('Setup_LicencePrice') ORDER BY cid"; $cols = (@($colRows | ForEach-Object { $_ } | ForEach-Object { [string]$_.name })) -join ','
    Check 'R16 the price table has the four documented columns' ($cols -eq 'SkuPartNumber,YearlyPrice,Currency,ValidFrom') $cols
    $cols = @((QOn $fixH 'SELECT * FROM Licence_Action LIMIT 1')[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ','
    Check 'R16 Licence_Action has the contract columns, then RuleTitle and the word columns' ($cols -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle,ObjectTypeName') $cols

    # ---------------------------------------------------------------- R17 prices: validity dates, no price is NULL, mixed currencies
    $d = QOn $fixH 'SELECT SkuPartNumber, YearlyPrice, Currency, ValidFrom, Source FROM Licence_Price ORDER BY SkuPartNumber'
    Check 'R17 no price file rows: one row per licence, every price empty (NULL, not 0), Source No price' ($d.Count -eq 7 -and @($d | Where-Object { $null -ne $_.YearlyPrice -or $null -ne $_.Currency -or $_.Source -ne 'No price' }).Count -eq 0) (Cells $d 'SkuPartNumber', 'YearlyPrice', 'Source')
    Check 'R17 no price at all: Licence_Cost money is empty, units are not' ((QOn $fixH 'SELECT COUNT(*) AS N FROM Licence_Cost WHERE UnusedPerYear IS NOT NULL OR PurchasedPerYear IS NOT NULL')[0].N -eq 0 -and [int](QOn $fixH "SELECT UnusedUnits AS N FROM Licence_Cost WHERE SkuPartNumber = 'SPE_E3'")[0].N -eq 64)
    ImportCsv $fixH 'LicencePrice' ("SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nSPE_E3,300,EUR,2020-01-01`r`nSPE_E3,360,EUR,2021-06-01`r`nSPE_E3,999,EUR,2999-01-01`r`n spe_e5x ,600,eur,`r`nPOWER_BI_PRO,100,USD,`r`nVISIOCLIENT,abc,USD,`r`nTINY_SKU,12.5,EUR,2999-01-01`r`nFULL_SKU,1.5,USD,`r`nFLOW_FREE,1.2.3,USD,`r`nSPE_E3,400,EUR,not-a-date`r`n")
    $d = QOn $fixH 'SELECT SkuPartNumber, YearlyPrice, Currency, ValidFrom, Source FROM Licence_Price ORDER BY SkuPartNumber'
    $got = Cells $d 'SkuPartNumber', 'YearlyPrice', 'Currency', 'ValidFrom', 'Source'
    Check 'R17 price in force: newest ValidFrom not in the future (360 from 2021-06-01, not 300, not the 2999 row, not the bad date); case and spaces ignored; empty ValidFrom ok' ($got -eq 'FLOW_FREE::::No price,FULL_SKU:1.5:USD::Price table,POWER_BI_PRO:100:USD::Price table,SPE_E3:360:EUR:2021-06-01:Price table,SPE_E5X:600:EUR::Price table,TINY_SKU::::No price,VISIOCLIENT::::No price') $got
    Check 'R17 a price that is not a number, has two points, or lies only in the future gives no price (NULL), never 0' (@($d | Where-Object { $_.SkuPartNumber -in 'VISIOCLIENT', 'FLOW_FREE', 'TINY_SKU' -and $null -ne $_.YearlyPrice }).Count -eq 0)
    $d = QOn $fixH 'SELECT SkuPartNumber, PurchasedUnits, ConsumedUnits, UnusedUnits, PurchasedPerYear, ConsumedPerYear, UnusedPerYear, Currency FROM Licence_Cost ORDER BY SkuPartNumber'
    $got = Cells $d 'SkuPartNumber', 'PurchasedUnits', 'ConsumedUnits', 'UnusedUnits', 'PurchasedPerYear', 'ConsumedPerYear', 'UnusedPerYear', 'Currency'
    Check 'R17 Licence_Cost: units and money per year (SPE_E3 200/136, 64 unused x 360 EUR; SPE_E5X 50/25 x 600; POWER_BI_PRO 100/90 x 100 USD; FULL_SKU used up = 0 not empty; unpriced = empty)' ($got -eq 'FLOW_FREE:10000:3000:7000::::,FULL_SKU:50:50:0:75:75:0:USD,POWER_BI_PRO:100:90:10:10000:9000:1000:USD,SPE_E3:200:136:64:72000:48960:23040:EUR,SPE_E5X:50:25:25:30000:15000:15000:EUR,TINY_SKU:1:1:0::::,VISIOCLIENT:10:1:9::::') $got
    $d = QOn $fixH "SELECT Currency, SUM(UnusedPerYear) AS S FROM Licence_Cost WHERE YearlyPrice IS NOT NULL GROUP BY Currency ORDER BY Currency"
    Check 'R17 mixed currencies stay apart: EUR 38040 and USD 1000, two rows' ((Cells $d 'Currency', 'S') -eq 'EUR:38040,USD:1000') (Cells $d 'Currency', 'S')

    # ---------------------------------------------------------------- R18 reclaim money
    $d = QOn $fixH 'SELECT UserPrincipalName, SkuPartNumber, Reason, YearlyPrice, Currency, FreesSeat FROM Licence_Reclaim ORDER BY Reason, UserPrincipalName, SkuPartNumber'
    $got = Cells $d 'UserPrincipalName', 'SkuPartNumber', 'Reason', 'YearlyPrice', 'Currency', 'FreesSeat'
    Check 'R18 Licence_Reclaim: three rows, the money columns on each; a direct duplicate of a group licence frees no seat' ($got -eq 'dee@contoso.com:POWER_BI_PRO:1 Candidate: disabled, no mailbox:100:USD:1,dee@contoso.com:SPE_E3:1 Candidate: disabled, no mailbox:360:EUR:1,eve@contoso.com:SPE_E3:7 Tidy-up: direct and group:360:EUR:0') $got
    $d = QOn $fixH 'SELECT SkuPartNumber, Candidates, SeatsFreed, YearlyPrice, ReclaimPerYear, Currency FROM Licence_ReclaimCost ORDER BY SkuPartNumber'
    Check 'R18 Licence_ReclaimCost: SPE_E3 1 candidate, 1 seat freed, 360 EUR (eve is a tidy-up, no seat); POWER_BI_PRO 1, 1, 100 USD' ((Cells $d 'SkuPartNumber', 'Candidates', 'SeatsFreed', 'YearlyPrice', 'ReclaimPerYear', 'Currency') -eq 'POWER_BI_PRO:1:1:100:100:USD,SPE_E3:1:1:360:360:EUR') (Cells $d 'SkuPartNumber', 'Candidates', 'SeatsFreed', 'ReclaimPerYear')
    Check 'R18 the old Licence_Reclaim columns are all still there, first and in order' ((@((QOn $fixH 'SELECT * FROM Licence_Reclaim LIMIT 1')[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ',') -like 'UserId,UserPrincipalName,DisplayName,Department,SkuId,SkuPartNumber,Reason,AssignmentPath,AssignedByGroupName,YearlyPrice,Currency,FreesSeat,YearlyValue,MailboxType,MailboxSizeGB,SizeSource,StateDetail,Decision,*')

    # ---------------------------------------------------------------- R19 runway
    $L4end = $ago[7].AddMinutes(5)
    $d = QOn $fixH 'SELECT SkuPartNumber, FreeUnits, Loads, HistoryDays, ConsumedPerWeek, WeeksOfRunway, RunOutDate, Note FROM Licence_Runway'
    function RW([string]$n) { @($d | Where-Object { $_.SkuPartNumber -eq $n })[0] }
    $e3 = RW 'SPE_E3'
    Check 'R19 SPE_E3: 4 loads over 28 days, +9 per week, 64 free, 7.111 weeks, out 50 days after the last load' ($e3.Loads -eq 4 -and (Near $e3.HistoryDays 28) -and (Near $e3.ConsumedPerWeek 9) -and (Near $e3.WeeksOfRunway (64 / 9)) -and $e3.RunOutDate -eq $L4end.AddDays(50).ToString('yyyy-MM-dd') -and $e3.Note -eq 'Rests on 4 loads over 28.0 days') ($e3 | ConvertTo-Json -Compress)
    $e5 = RW 'SPE_E5X'
    Check 'R19 SPE_E5X: 3 loads over 21 days, +6.667 per week, 25 free, 3.75 weeks, out 26 days after the last load' ($e5.Loads -eq 3 -and (Near $e5.ConsumedPerWeek (20 / 3)) -and (Near $e5.WeeksOfRunway 3.75) -and $e5.RunOutDate -eq $L4end.AddDays(26).ToString('yyyy-MM-dd')) ($e5 | ConvertTo-Json -Compress)
    $fu = RW 'FULL_SKU'
    Check 'R19 FULL_SKU: nothing free and rising: 0 weeks, run-out is the last load' ((Near $fu.WeeksOfRunway 0) -and $fu.RunOutDate -eq $L4end.ToString('yyyy-MM-dd') -and $fu.Note -like 'No seat is free now*') ($fu | ConvertTo-Json -Compress)
    $bi = RW 'POWER_BI_PRO'
    Check 'R19 POWER_BI_PRO: flat over 38 days: no weeks, no date, and the note says why' ($bi.Loads -eq 5 -and (Near $bi.ConsumedPerWeek 0) -and $null -eq $bi.WeeksOfRunway -and $null -eq $bi.RunOutDate -and $bi.Note -like 'Consumption is flat or falling*5 loads over 38.0 days') ($bi | ConvertTo-Json -Compress)
    $vi = RW 'VISIOCLIENT'; $ti = RW 'TINY_SKU'
    Check 'R19 too little history (one load, or 7 days): every figure NULL, reason text names the days and the minimum' ($null -eq $vi.ConsumedPerWeek -and $null -eq $vi.WeeksOfRunway -and $null -eq $vi.RunOutDate -and $vi.Note -like 'History covers 0.0 days in 1 load; at least 14 days are needed' -and $null -eq $ti.WeeksOfRunway -and $ti.Note -like 'History covers 7.0 days in 2 loads; at least 14 days*') "$($vi.Note) / $($ti.Note)"
    $d = QOn $fix1 'SELECT WeeksOfRunway, ConsumedPerWeek, RunOutDate, Note FROM Licence_Runway'
    Check 'R19 one load of the pool: no figure anywhere, a reason on every row' ($d.Count -ge 1 -and @($d | Where-Object { $null -ne $_.WeeksOfRunway -or $null -ne $_.RunOutDate -or -not $_.Note }).Count -eq 0)
    $d = QOn $fix2 'SELECT WeeksOfRunway, Note FROM Licence_Runway'
    Check 'R19 the two-load fixture (one day apart) is under the 14-day minimum' (@($d | Where-Object { $null -ne $_.WeeksOfRunway }).Count -eq 0 -and @($d | Where-Object { $_.Note -notlike 'History covers 1.0 days in 2 loads*' -and $_.Note -notlike 'History covers 0.0*' }).Count -eq 0) (Cells $d 'Note')

    # ---------------------------------------------------------------- R20 first seen
    # The data date of the pack is the start of the newest load of the OLDEST feed (here 7 days before the clock: the pool's last load), and every age of the pack counts from it, never from the clock.
    # The fixture's boundary (a licence first seen 35 days before the data date is not new, one first seen 28 days before it is) is kept with NewDays 25 (the default 30 would make the 28 day one new).
    ImportCsv $fixH 'LicenceSetting' "Setting,Value`r`nNewDays,25`r`n"
    $d = QOn $fixH 'SELECT SkuPartNumber, Loads, InOldestLoad, InPoolNow, IsNew, DaysSinceFirstSeen FROM Licence_FirstSeen ORDER BY SkuPartNumber'
    $got = Cells $d 'SkuPartNumber', 'Loads', 'InOldestLoad', 'IsNew'
    Check 'R20 first seen: new = first seen within 30 days and not in the oldest load (SPE_E5X 28 days, TINY_SKU 14, VISIOCLIENT 7); SPE_E3 and FULL_SKU first seen 35 days ago are not; the oldest load never is' ($got -eq 'FLOW_FREE:5:1:0,FULL_SKU:2:0:0,POWER_BI_PRO:5:1:0,SPE_E3:4:0:0,SPE_E5X:3:0:1,TINY_SKU:2:0:1,VISIOCLIENT:1:0:1') $got
    Check 'R20 first seen: days since are whole days from the load to the data date of the pack (21 days between the 28 day pool and the 7 day one; the clock would say 28)' ((@($d | Where-Object { $_.SkuPartNumber -eq 'SPE_E5X' })[0].DaysSinceFirstSeen) -in 20, 21)
    Check 'R20 one load of the pool: nothing is new' ((QOn $fix1 'SELECT * FROM Licence_FirstSeen WHERE IsNew = 1').Count -eq 0 -and (QOn $fix1 'SELECT COUNT(*) AS N FROM Licence_FirstSeen')[0].N -ge 2)
    $d = QOn $fix2 'SELECT SkuPartNumber, IsNew FROM Licence_FirstSeen ORDER BY SkuPartNumber'
    Check 'R20 the two-load fixture: the licences that appear in load 2 only are new (VISIOCLIENT, FLOW_FREE)' ((Cells $d 'SkuPartNumber', 'IsNew') -eq 'FLOW_FREE:1,POWER_BI_PRO:0,SPE_E3:0,VISIOCLIENT:1') (Cells $d 'SkuPartNumber', 'IsNew')

    # ---------------------------------------------------------------- R21 families: overlap, keep, reclaim candidate, price
    Check 'R21 no family file rows: no overlap, and the rule view says so' ((QOn $fixH 'SELECT COUNT(*) AS N FROM Licence_FamilyOverlap')[0].N -eq 0 -and (QOn $fixH 'SELECT COUNT(*) AS N FROM Licence_FamilyRule')[0].N -eq 0)
    ImportCsv $fixH 'LicenceFamily' "SkuPartNumber,Family`r`n spe_e3 ,Suite`r`nSPE_E5X,Suite`r`nVISIOCLIENT,Collab`r`nFLOW_FREE,Collab`r`nPOWER_BI_PRO,Alone`r`n,Nothing`r`n"
    $d = QOn $fixH 'SELECT UserPrincipalName, Family, LicencesInFamily, KeepSkuPartNumber, SkuPartNumber, YearlyPrice, Currency, Basis FROM Licence_FamilyOverlap ORDER BY Family, UserPrincipalName'
    $got = Cells $d 'UserPrincipalName', 'Family', 'LicencesInFamily', 'KeepSkuPartNumber', 'SkuPartNumber', 'YearlyPrice', 'Currency', 'Basis'
    Check 'R21 overlap: ada and cy hold SPE_E3 and SPE_E5X; keep the dearer (SPE_E5X), take back SPE_E3 at 360 EUR; fay holds two unpriced Collab licences: keep by name, price empty, basis says check; one-licence families and users with one licence are not listed' ($got -eq 'fay@contoso.com:Collab:2:FLOW_FREE:VISIOCLIENT:::Not all priced in one currency: check which to keep,ada@contoso.com:Suite:2:SPE_E5X:SPE_E3:360:EUR:By price,cy@contoso.com:Suite:2:SPE_E5X:SPE_E3:360:EUR:By price') $got
    Check 'R21 overlap: a seat held directly and through a group counts once (eve holds SPE_E3 twice, is not listed)' (@($d | Where-Object { $_.UserPrincipalName -like 'eve@*' }).Count -eq 0)

    # ---------------------------------------------------------------- R22 error help
    $d = QOn $fixH 'SELECT Error, Title, Meaning, Fix FROM Licence_ErrorHelp ORDER BY Error'
    Check 'R22 error help: the six documented values, each with a title, a meaning and a fix' ((@($d | ForEach-Object { $_.Error }) -join ',') -eq 'CountViolation,DependencyViolation,MutuallyExclusiveViolation,Other,ProhibitedInUsageLocationViolation,UniquenessViolation' -and @($d | Where-Object { -not $_.Title -or -not $_.Meaning -or -not $_.Fix }).Count -eq 0)
    $d = QOn $fixH "SELECT e.Error, h.Title FROM Licence_AssignmentError e LEFT JOIN Licence_ErrorHelp h ON h.Error = e.Error"
    Check 'R22 the error in the fixture finds its help' ($d.Count -eq 1 -and $d[0].Error -eq 'CountViolation' -and $d[0].Title -eq 'Not enough licences')

    # ---------------------------------------------------------------- R23 settings and rules
    ImportCsv $fixH 'LicenceSetting' "Setting,Value`r`n"
    # the group-based licensing rules (tests\Test-LicenceMonitoring.ps1) also fire on these fixtures; the checks below are about the older rules and leave them out
    $newRules = @('new-licence', 'new-licence-no-group', 'group-direct', 'group-members-unlicensed', 'group-not-member', 'unexplained', 'group-plans-differ', 'group-plans-disabled', 'group-gives-nothing')
    $newRuleSql = '(' + (($newRules | ForEach-Object { "'$_'" }) -join ', ') + ')'
    $d = QOn $fixH 'SELECT Setting, Value, Source FROM Licence_Setting ORDER BY Setting'
    Check 'R23 settings, no file rows: the twenty-one defaults' ((Cells $d 'Setting', 'Value', 'Source') -eq 'ActionsUrgentPriority:1:Default,ActiveWithErrorHoldsSeat:1:Default,DriftIncludeFree:0:Default,GroupOnlyDirectPercent:5:Default,ListStaleDays:365:Default,NewDays:30:Default,ProjectionMinDays:14:Default,ProjectionMinLoads:4:Default,ProjectionWindowDays:90:Default,ReclaimAlertCount:10:Default,ReconcileTolerance:0:Default,RunwayCriticalWeeks:4:Default,RunwayFullPercent:100:Default,RunwayMinDays:14:Default,RunwayWarnWeeks:8:Default,RunwayWatchWeeks:13:Default,SharedMailboxGB:50:Default,SubscriptionCriticalDays:30:Default,SubscriptionEndedDays:30:Default,SubscriptionWatchDays:90:Default,UnlimitedUnits:1000000:Default') (Cells $d 'Setting', 'Value', 'Source')
    $d = QOn $fixH 'SELECT Rule, Enabled, Priority, Source FROM Licence_Rule ORDER BY Rule'
    $d = @($d | Where-Object { $_.Rule -notin $newRules })
    Check 'R23 rules, no file rows: the fifteen older ones on, default priorities' ((Cells $d 'Rule', 'Enabled', 'Priority', 'Source') -eq 'assignment-errors:1:2:Default,disabled-check:1:3:Default,disabled-paid:1:2:Default,drift:1:3:Default,family-overlap:1:3:Default,group-errors:1:2:Default,nearly-full:1:3:Default,protection-entity:1:2:Default,protection-not-found:1:3:Default,protection-parked:1:3:Default,protection-review:1:3:Default,reclaim:1:3:Default,resource-licence:1:3:Default,runway:1:2:Default,shortfall:1:1:Default') (Cells $d 'Rule', 'Enabled', 'Priority', 'Source')

    # ---------------------------------------------------------------- R24 the action list
    $d = QOn $fixH ("SELECT Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM Licence_Action WHERE Rule NOT IN $newRuleSql ORDER BY Priority, Rule, ObjectName")
    $got = (@($d | ForEach-Object { "$($_.Rule):$($_.Priority):$($_.ObjectType):$($_.ObjectKey)" }) -join ',')
    Check 'R24 action list, default rules: ten findings (shortfall TINY_SKU; runway SPE_E3, SPE_E5X, FULL_SKU; assignment error SPE_E3; disabled-paid SPE_E3 and POWER_BI_PRO; family overlap Suite and Collab; group error)' ($d.Count -eq 10 -and $got -eq 'shortfall:1:Licence:TINY_SKU,assignment-errors:2:Licence:SPE_E3,disabled-paid:2:Licence:POWER_BI_PRO,disabled-paid:2:Licence:SPE_E3,group-errors:2:Group:bbbbbbbb-0000-0000-0000-000000000001,runway:2:Licence:FULL_SKU,runway:2:Licence:SPE_E3,runway:2:Licence:SPE_E5X,family-overlap:3:Family:Collab,family-overlap:3:Family:Suite') $got
    Check 'R24 every finding has Pack licences, a detail and one plain sentence' (@($d | Where-Object { $_.Pack -ne 'licences' -or -not $_.Detail -or -not $_.WhatToDo -or $_.WhatToDo -notmatch '\.$' }).Count -eq 0)
    $x = @($d | Where-Object { $_.Rule -eq 'assignment-errors' })[0]
    Check 'R24 the error finding takes its advice from the error help' ($x.Detail -like '1 assignment in error, mostly CountViolation' -and $x.WhatToDo -like 'Buy more units*') ($x | ConvertTo-Json -Compress)
    $x = @($d | Where-Object { $_.Rule -eq 'family-overlap' -and $_.ObjectKey -eq 'Suite' })[0]
    Check 'R24 the family finding names the yearly cost of the duplicates per currency' ($x.Detail -like '2 users hold*720 EUR per year') $x.Detail
    ImportCsv $fixH 'LicenceSetting' "Setting,Value`r`nRunwayMinDays,30`r`nreclaimalertcount,0`r`nRunwayWarnWeeks,abc`r`nNewDays,40`r`nNothingKnown,5`r`n"
    ImportCsv $fixH 'LicenceRule' "Rule,Enabled,Priority`r`nSHORTFALL,0,`r`nfamily-overlap,,1`r`nreclaim,yes,9`r`nrunway,1,1`r`nunknown-rule,0,1`r`n"
    $d = QOn $fixH 'SELECT Setting, Value, Source FROM Licence_Setting ORDER BY Setting'
    Check 'R24 settings from the file: a number replaces the default (name case ignored), a non-number and an unknown setting are ignored' ((Cells $d 'Setting', 'Value', 'Source') -eq 'ActionsUrgentPriority:1:Default,ActiveWithErrorHoldsSeat:1:Default,DriftIncludeFree:0:Default,GroupOnlyDirectPercent:5:Default,ListStaleDays:365:Default,NewDays:40:Setup table,ProjectionMinDays:14:Default,ProjectionMinLoads:4:Default,ProjectionWindowDays:90:Default,ReclaimAlertCount:0:Setup table,ReconcileTolerance:0:Default,RunwayCriticalWeeks:4:Default,RunwayFullPercent:100:Default,RunwayMinDays:30:Setup table,RunwayWarnWeeks:8:Default,RunwayWatchWeeks:13:Default,SharedMailboxGB:50:Default,SubscriptionCriticalDays:30:Default,SubscriptionEndedDays:30:Default,SubscriptionWatchDays:90:Default,UnlimitedUnits:1000000:Default') (Cells $d 'Setting', 'Value', 'Source')
    $d = QOn $fixH 'SELECT Rule, Enabled, Priority, Source FROM Licence_Rule ORDER BY Rule'; $d = @($d | Where-Object { $_.Rule -notin $newRules })
    Check 'R24 rules from the file: shortfall off, family-overlap priority 1 (empty Enabled stays on), reclaim priority 9 ignored, runway priority 1' ((Cells $d 'Rule', 'Enabled', 'Priority', 'Source') -eq 'assignment-errors:1:2:Default,disabled-check:1:3:Default,disabled-paid:1:2:Default,drift:1:3:Default,family-overlap:1:1:Setup table,group-errors:1:2:Default,nearly-full:1:3:Default,protection-entity:1:2:Default,protection-not-found:1:3:Default,protection-parked:1:3:Default,protection-review:1:3:Default,reclaim:1:3:Setup table,resource-licence:1:3:Default,runway:1:1:Setup table,shortfall:0:1:Setup table') (Cells $d 'Rule', 'Enabled', 'Priority', 'Source')
    $d = QOn $fixH ("SELECT Rule, Priority, ObjectKey FROM Licence_Action WHERE Rule NOT IN $newRuleSql ORDER BY Priority, Rule, ObjectKey")
    $got = (@($d | ForEach-Object { "$($_.Rule):$($_.Priority):$($_.ObjectKey)" }) -join ',')
    Check 'R24 with the file: no shortfall row; no runway row (the 30-day minimum is not met by SPE_E3, SPE_E5X, FULL_SKU); reclaim appears at count 0; family overlap is priority 1' ($got -eq 'family-overlap:1:Collab,family-overlap:1:Suite,assignment-errors:2:SPE_E3,disabled-paid:2:POWER_BI_PRO,disabled-paid:2:SPE_E3,group-errors:2:bbbbbbbb-0000-0000-0000-000000000001,reclaim:3:SPE_E3') $got
    $d = QOn $fixH "SELECT SkuPartNumber, WeeksOfRunway, Note FROM Licence_Runway WHERE SkuPartNumber IN ('SPE_E3', 'POWER_BI_PRO')"
    Check 'R24 the minimum from the file reaches Licence_Runway (SPE_E3 with 28 days: NULL and says 30 days are needed; POWER_BI_PRO with 38 days is computed)' ($null -eq (@($d | Where-Object { $_.SkuPartNumber -eq 'SPE_E3' })[0]).WeeksOfRunway -and (@($d | Where-Object { $_.SkuPartNumber -eq 'SPE_E3' })[0]).Note -like '*at least 30 days are needed' -and (@($d | Where-Object { $_.SkuPartNumber -eq 'POWER_BI_PRO' })[0]).Note -like 'Consumption is flat*') (Cells $d 'SkuPartNumber', 'Note')
    $d = QOn $fixH "SELECT SkuPartNumber, IsNew FROM Licence_FirstSeen WHERE SkuPartNumber IN ('SPE_E3', 'POWER_BI_PRO') ORDER BY 1"
    Check 'R24 NewDays from the file: with 40 days SPE_E3 (first seen 35 days ago) is new, POWER_BI_PRO (oldest load) still is not' ((Cells $d 'SkuPartNumber', 'IsNew') -eq 'POWER_BI_PRO:0,SPE_E3:1') (Cells $d 'SkuPartNumber', 'IsNew')
    # the defaults back for the panel checks below: files with a header line only (NewDays 25 stays: see R20)
    ImportCsv $fixH 'LicenceSetting' "Setting,Value`r`nNewDays,25`r`n"
    ImportCsv $fixH 'LicenceRule' "Rule,Enabled,Priority`r`n"

    # ---------------------------------------------------------------- R25 the new and changed panels
    if ($handMade) {      # page checks of the hand-made licences set; a switched pack (grafana-generated) is covered by R11g and the generic suites
    function PanelOn([string]$Db, [string]$File, [string]$Title) {
        $dd = $dash[$File]; $p = @(Flat $dd.panels | Where-Object { $_.title -eq $Title })[0]
        if (-not $p) { throw "no panel '$Title' in $File" }
        $v = VarValues $dd $false $Db; $v['user'] = @('')
        QOn $Db ((SubVars ([string]$p.targets[0].rawQueryText) $v).Replace('$__from', '0').Replace('$__to', '4102444800000'))
    }
    $d = PanelOn $fixH 'licences-overview.json' 'Unused spend per year'
    Check 'R25 Overview hero: unused spend per year is one row per currency, never added (EUR 38040, USD 1000)' ((Cells $d 'Currency', 'Unused spend per year') -eq 'EUR:38040,USD:1000') (Cells $d 'Currency', 'Unused spend per year')
    $d = PanelOn $fixH 'licences-overview.json' 'Saving per year (certain only)'
    Check 'R25 Overview hero: reclaimable per year, seats that free money only (EUR 360, USD 100)' ((Cells $d 'Currency', 'Reclaimable per year') -eq 'EUR:360,USD:100') (Cells $d 'Currency', 'Reclaimable per year')
    Check 'R25 Overview heroes with no prices entered: no row, so the tile shows its no-prices text' ((PanelOn $fix2 'licences-overview.json' 'Unused spend per year').Count -eq 0 -and (PanelOn $fix2 'licences-overview.json' 'Saving per year (certain only)').Count -eq 0)
    foreach ($t in 'Unused spend per year', 'Saving per year (certain only)') {
        $p = @(Flat $dash['licences-overview.json'].panels | Where-Object { $_.title -eq $t })[0]
        Check "R25 Overview '$t': noValue says no prices entered, one tile per row, currency named" ($p.fieldConfig.defaults.noValue -eq 'no prices entered' -and $p.options.reduceOptions.values -eq $true -and $p.options.textMode -eq 'value_and_name')
    }
    $ov = @(Flat $dash['licences-overview.json'].panels)
    $overlaps = @(foreach ($a in $ov) { foreach ($b in $ov) { if ($a.id -lt $b.id -and $a.gridPos.x -lt $b.gridPos.x + $b.gridPos.w -and $b.gridPos.x -lt $a.gridPos.x + $a.gridPos.w -and $a.gridPos.y -lt $b.gridPos.y + $b.gridPos.h -and $b.gridPos.y -lt $a.gridPos.y + $a.gridPos.h) { "$($a.title)/$($b.title)" } } })
    Check 'R25 Overview: no two panels overlap' ($overlaps.Count -eq 0) ($overlaps -join ',')
    $d = PanelOn $fixH 'licences-overview.json' 'Needs attention'; $newRuleTitles = @('A new licence appeared in the tenant', 'A new licence that no licensing group gives', 'Direct assignments on a licence that groups give', 'Group members who hold no licence', 'Licence holders who are no longer group members', 'Consumed units the assignments do not explain', 'Groups give one licence with different service plans', 'A group switches service plans off', 'A licensing group that gives no licence'); $d = @($d | Where-Object { $_.Finding -notin $newRules -and $_.Finding -notin $newRuleTitles })
    Check 'R25 Overview Needs attention: reads Licence_Action, ten findings, columns Priority, Finding, Object, Detail, What to do' ($d.Count -eq 10 -and (@($d[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ',') -eq 'Priority,Finding,Object,Detail,What to do' -and [int]$d[0].Priority -eq 1 -and $d[0].Finding -like 'More people need the licence*') "$($d.Count) | $(@($d[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ',') | $($d[0].Priority)"
    Check 'R25 Overview Needs attention: the runway findings (within 8 weeks) are in it' (@($d | Where-Object { $_.Finding -eq 'The pool runs out soon' }).Count -eq 3)
    $d = PanelOn $fix1 'licences-overview.json' 'Needs attention'
    Check 'R25 Overview Needs attention: a store with no finding still answers' ($d.Count -ge 1) (Cells $d 'Priority', 'Finding', 'Object')
    $d = PanelOn $fixH 'licences-pool.json' 'Licence pool'
    $e3 = @($d | Where-Object { $_.Licence -eq 'SPE_E3' })[0]; $fr = @($d | Where-Object { $_.Licence -eq 'FLOW_FREE' })[0]
    Check 'R25 Pool table: SPE_E3 shows EUR and 23040 unused per year, an unpriced licence shows empty money' ($e3.Currency -eq 'EUR' -and [int]$e3.'Unused per year' -eq 23040 -and $null -eq $fr.Currency -and $null -eq $fr.'Unused per year' -and $null -ne $e3.Fill) (($e3 | ConvertTo-Json -Compress))
    $d = PanelOn $fixH 'licences-pool.json' 'Unused spend by licence'
    Check 'R25 Pool bars: unused spend per licence, currencies named when there is more than one, largest first inside a currency' ((Cells $d 'Licence', 'Unused per year') -eq 'SPE_E3 (EUR):23040,SPE_E5X (EUR):15000,POWER_BI_PRO (USD):1000') (Cells $d 'Licence', 'Unused per year')
    $d = PanelOn $fix2 'licences-pool.json' 'Unused spend by licence'
    Check 'R25 Pool bars with no prices: one row that says where to enter them' ($d.Count -eq 1 -and $d[0].Licence -like 'No prices entered*')
    $d = PanelOn $fixH 'licences-pool.json' 'Runway'
    Check 'R25 Pool runway table: shortest runway first (FULL_SKU 0, SPE_E5X 3.8, SPE_E3 7.1), the rest have no figure and a reason' ($d.Count -eq 7 -and ((Cells ($d | Select-Object -First 3) 'Licence', 'Weeks left') -eq 'FULL_SKU:0,SPE_E5X:3.8,SPE_E3:7.1') -and @($d | Select-Object -Last 4 | Where-Object { $null -ne $_.'Weeks left' -or -not $_.'Based on' }).Count -eq 0) (Cells $d 'Licence', 'Weeks left')
    $d = PanelOn $fixH 'licences-pool.json' 'First seen'
    Check 'R25 Pool first seen: new licences come first and carry the flag (VISIOCLIENT, TINY_SKU, SPE_E5X)' ((Cells ($d | Select-Object -First 3) 'Licence', 'Flag') -eq 'VISIOCLIENT:New,TINY_SKU:New,SPE_E5X:New' -and @($d | Where-Object { $_.Flag -eq 'New' }).Count -eq 3) (Cells $d 'Licence', 'Flag')
    $d = PanelOn $fixH 'licences-reclaim.json' 'Saving per year (certain only)'
    Check 'R25 Reclaim card: EUR 360 and USD 100 (the direct duplicate frees nothing)' ((Cells $d 'Currency', 'Reclaimable per year') -eq 'EUR:360,USD:100') (Cells $d 'Currency', 'Reclaimable per year')
    $d = PanelOn $fixH 'licences-reclaim.json' 'Rows by department, licence and reason'
    Check 'R25 Reclaim by department table: a Per year column that counts only the rows that free a seat' ($null -eq (@($d | Where-Object { $_.Reason -like '7 *' })[0]).'Per year' -and (@($d | Where-Object { $_.Reason -like '1 *' -and $_.Licence -eq 'SPE_E3' })[0].'Per year') -eq 360) (Cells $d 'Licence', 'Reason', 'Per year')
    $d = PanelOn $fixH 'licences-reclaim.json' 'Reclaim rows, per user'
    Check 'R25 Reclaim per-user table: price, currency and Frees a seat' ($d.Count -eq 3 -and (@($d | Where-Object { $_.Reason -like '7 *' })[0].'Frees a seat') -eq 'No' -and (@($d | Where-Object { $_.User -like 'dee@*' -and $_.Licence -eq 'POWER_BI_PRO' })[0].'Price per year') -eq 100) (Cells $d 'User', 'Licence', 'Price per year', 'Frees a seat')
    $d = PanelOn $fixH 'licences-reclaim.json' 'Two licences of one family'
    Check 'R25 Reclaim family table: the three duplicate seats' ((Cells $d 'User', 'Take back', 'Per year') -eq 'fay@contoso.com:VISIOCLIENT:,ada@contoso.com:SPE_E3:360,cy@contoso.com:SPE_E3:360') (Cells $d 'User', 'Take back', 'Per year')
    $d = PanelOn $fix2 'licences-reclaim.json' 'Two licences of one family'
    Check 'R25 Reclaim family table with no mapping: one row that says so' ($d.Count -eq 1 -and $d[0].User -like 'No licence families loaded*')
    $d = PanelOn $fixH 'licences-failures.json' 'What each error means'
    Check 'R25 Failures: what each error means and what to do, next to the error' ($d.Count -eq 1 -and $d[0].Error -eq 'CountViolation' -and $d[0].Problem -eq 'Not enough licences' -and $d[0].'What to do' -like 'Buy more units*' -and [int]$d[0].Assignments -eq 1) ($d | ConvertTo-Json -Compress)
    $d = PanelOn $fixH 'licences-failures.json' 'Failing assignments'
    Check 'R25 Failures: each failing assignment carries the problem and the fix' ($d.Count -eq 1 -and $d[0].Problem -eq 'Not enough licences' -and $d[0].'What to do' -like 'Buy more units*' -and $d[0].Error -eq 'CountViolation') ($d | ConvertTo-Json -Compress)
    $d = PanelOn $fix1 'licences-failures.json' 'What each error means'
    Check 'R25 Failures: no errors, the meaning table says so' ($d.Count -eq 1 -and $d[0].Error -eq 'No assignment errors reported')
    # every panel of the eight dashboards runs on the history fixture too, with every variable at All, and at the first class only
    $ran = 0
    foreach ($name in $dash.Keys) {
        $dd = $dash[$name]
        foreach ($first in $false, $true) {
            $values = VarValues $dd $first $fixH; $values['user'] = @('ada')
            foreach ($p in @(Flat $dd.panels)) {
                foreach ($t in @($p.targets)) {
                    if (-not $t) { continue }
                    $q = [string]$t.rawQueryText; if ($q -notmatch 'FROM|SELECT') { continue }
                    $sql = (SubVars $q $values).Replace('$__from', '0').Replace('$__to', '4102444800000')
                    $ran++
                    try { $null = QOn $fixH $sql } catch { Check "R25 $name / $($p.title) (history fixture) runs" $false $_.Exception.Message }
                }
            }
        }
    }
    Check 'R25 every panel query ran on the history fixture' ($ran -gt 100) "$ran"
    }
    # ---------------------------------------------------------------- Z one "today": the age of a pool licence counts from the data date, not the clock
    $shiftDb = Join-Path (Split-Path -Parent $fixH) 'shift100.db'; Copy-Item -LiteralPath $fixH -Destination $shiftDb -Force
    $s0 = Open-MggStore -Path $shiftDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days')" } finally { Close-MggStore -Store $s0 }
    $o1 = Cells (QOn $fixH 'SELECT SkuPartNumber, DaysSinceFirstSeen, IsNew FROM Licence_FirstSeen ORDER BY SkuPartNumber') 'SkuPartNumber', 'DaysSinceFirstSeen', 'IsNew'
    $o2 = Cells (QOn $shiftDb 'SELECT SkuPartNumber, DaysSinceFirstSeen, IsNew FROM Licence_FirstSeen ORDER BY SkuPartNumber') 'SkuPartNumber', 'DaysSinceFirstSeen', 'IsNew'
    Check 'Z1 Licence_FirstSeen: with every load 100 days earlier, the days since first seen and the new flag are the same (they count from the data date; the clock would call every licence old)' ($o1 -eq $o2 -and $o1.Length -gt 20) "$o1 | $o2"
    Check 'Z2 Licence_DataDate: the moment is the start of the oldest of the newest loads, 100 days earlier in the copy' (([string](QOn $shiftDb 'SELECT DataDate AS D FROM Licence_DataDate')[0].D) -lt ([string](QOn $fixH 'SELECT DataDate AS D FROM Licence_DataDate')[0].D))
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
exit $script:fail
