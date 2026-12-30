<#
.SYNOPSIS  A pack installs on a store an OLDER version filled: landing and setup tables that exist get the declared columns they lack (additive: NULL, nothing dropped, retyped or touched), the _Current view is made again, every view is readable and the install exits 0 before any feed has run again.
READS:  src\Install-MggReport.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and report files under $env:TEMP, removed at the end. Data is invented (contoso). Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-upg-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$reports = Join-Path $tmp 'reports'; $dir = Join-Path $reports 'upg'; $null = New-Item -ItemType Directory -Force -Path $dir
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$db = Join-Path $tmp 'old.db'; $cfg = Join-Path $tmp 'mgg.json'
function Write-Text([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
@{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
function Run() { $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report upg 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o } }
function Q([string]$Text) { $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function Cols([string]$T) { (Q "SELECT name FROM pragma_table_info('$T') ORDER BY cid" | ForEach-Object { $_.name }) -join ',' }

Write-Text (Join-Path $dir 'landing-tables.txt') "Old_User: Upn, ExtensionAttribute1, ExtensionAttribute2`n"
Write-Text (Join-Path $dir 'setup-tables.txt') "Limit: Name, Value, Extra`n"
Write-Text (Join-Path $dir 'kept.txt') "UpgKept`n"
Write-Text (Join-Path $dir 'views.sql') @"
DROP VIEW IF EXISTS UpgUsers;
CREATE VIEW UpgUsers AS SELECT Upn, ExtensionAttribute1, ExtensionAttribute2 FROM Old_User_Current;
DROP VIEW IF EXISTS UpgKept;
CREATE VIEW UpgKept AS SELECT u.Upn, u.ExtensionAttribute1, l.Extra FROM UpgUsers u LEFT JOIN Setup_Limit l ON l.Name = 'a';
DROP VIEW IF EXISTS UpgLimit;
CREATE VIEW UpgLimit AS SELECT Name, Value, Extra FROM Setup_Limit;
"@
try {
    # the store an older version left: the users feed landed Upn only; Setup_Limit has two columns and a row
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'old-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Old_User'
        $id = Start-MggLoad -Store $s -Feed 'old-users'
        $null = Write-MggRows -Store $s -Table 'Old_User' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ Upn = 'ada@contoso.com' }, [ordered]@{ Upn = 'bob@contoso.com' })) -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
        $null = Update-MggCurrentView -Store $s -Feed 'old-users'
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Setup_Limit (Name TEXT, Value TEXT)'
        $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO Setup_Limit (Name, Value) VALUES ('a', '1')"
    } finally { Close-MggStore -Store $s }
    $beforeUsers = Cols 'Old_User'; $beforeSetup = Cols 'Setup_Limit'
    $rowsBefore = (Q 'SELECT _RowId, _LoadId, Upn FROM Old_User ORDER BY _RowId' | ForEach-Object { "$($_._RowId)|$($_._LoadId)|$($_.Upn)" }) -join ';'
    $failsBefore = $false; try { $null = Q 'SELECT ExtensionAttribute1 FROM Old_User_Current'; $null = Q 'SELECT Extra FROM Setup_Limit' } catch { $failsBefore = $true }
    Check 'U0 the test store is what an older version left: the declared columns are missing and a view that reads them cannot be read' ($failsBefore -and $beforeUsers -notmatch 'ExtensionAttribute' -and $beforeSetup -eq 'Name,Value')

    $r = Run
    Check 'U1 the install exits 0 on the upgraded store (it used to end with exit 1 and "not readable yet")' ($r.Code -eq 0 -and $r.Output -notmatch 'not readable yet|ERROR') $r.Output
    Check 'U1 notReadable=0: every view of the pack is readable before any feed has run again' ($r.Output -match 'notReadable=0')
    Check 'U2 the landing table has the declared columns added, after the old ones, nothing dropped' ((Cols 'Old_User') -eq "$beforeUsers,ExtensionAttribute1,ExtensionAttribute2") (Cols 'Old_User')
    Check 'U2 the setup table has the declared column added' ((Cols 'Setup_Limit') -eq 'Name,Value,Extra') (Cols 'Setup_Limit')
    Check 'U3 the new columns are empty (NULL) and the existing rows are untouched' ((Q 'SELECT COUNT(*) AS n FROM Old_User WHERE ExtensionAttribute1 IS NULL AND ExtensionAttribute2 IS NULL')[0].n -eq 2 -and (((Q 'SELECT _RowId, _LoadId, Upn FROM Old_User ORDER BY _RowId' | ForEach-Object { "$($_._RowId)|$($_._LoadId)|$($_.Upn)" }) -join ';') -ceq $rowsBefore) -and (Q "SELECT COUNT(*) AS n FROM Setup_Limit WHERE Name = 'a' AND Value = '1' AND Extra IS NULL")[0].n -eq 1)
    Check 'U4 the _Current view shows the new columns (made again by the engine) and still two rows' ((Q 'SELECT COUNT(*) AS n FROM Old_User_Current WHERE ExtensionAttribute1 IS NULL')[0].n -eq 2 -and (Cols 'Old_User_Current') -match 'ExtensionAttribute2')
    Check 'U5 one INFO line per table that changed, naming the columns added' (@($r.Output -split "`n" | Where-Object { $_ -match 'landingTable=Old_User result="columns added" added="?ExtensionAttribute1,ExtensionAttribute2' }).Count -eq 1 -and @($r.Output -split "`n" | Where-Object { $_ -match 'setupTable=Setup_Limit result="columns added" added=Extra' }).Count -eq 1) $r.Output
    Check 'U6 the kept table of the pack was built from the new shape (a kept table is rebuilt at every install) and reads the new column' ((Q "SELECT type FROM sqlite_master WHERE name = 'UpgKept'")[0].type -eq 'table' -and (Cols 'UpgKept') -match 'ExtensionAttribute1' -and (Q 'SELECT COUNT(*) AS n FROM UpgKept')[0].n -eq 2)
    $r2 = Run
    Check 'U7 a second install is quiet: exit 0, no "columns added" line (nothing left to add)' ($r2.Code -eq 0 -and $r2.Output -notmatch 'columns added')
    Check 'U7 NC the first install did say it (the quiet second run is not just a silent logger)' ($r.Output -match 'columns added')
    # a feed that runs afterwards fills the new columns and the view still reads them
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { $id = Start-MggLoad -Store $s -Feed 'old-users'; $null = Write-MggRows -Store $s -Table 'Old_User' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ Upn = 'ada@contoso.com'; ExtensionAttribute1 = 'X1' })) -LoadId $id; Complete-MggLoad -Store $s -LoadId $id -Status Complete; $null = Update-MggCurrentView -Store $s -Feed 'old-users' } finally { Close-MggStore -Store $s }
    Check 'U8 the next load of the feed fills the added column and the view shows it' ((Q "SELECT COUNT(*) AS n FROM Old_User_Current WHERE ExtensionAttribute1 = 'X1'")[0].n -eq 1)
    # the four engine setup tables (reports\engine\setup-tables.txt) are missing on a store an older version made; opening the store for the install makes them (the engine schema), and the install
    # logs every table it creates, the same line for each: four lines. (The pack's own tables above exist by now, so only these four are new.)
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $reports 'engine')
    Copy-Item -LiteralPath (Join-Path $root 'reports\engine\setup-tables.txt') -Destination (Join-Path $reports 'engine\setup-tables.txt')
    $four = 'Setup_Exception', 'Setup_FindingSetting', 'Setup_EntityContact', 'Setup_Glossary'
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { foreach ($t in $four) { $null = Invoke-MggNonQuery -Store $s -Sql "DROP TABLE IF EXISTS $t" } } finally { Close-MggStore -Store $s }
    Check 'S0 the test store lacks the four engine setup tables' (@(Q "SELECT name FROM sqlite_master WHERE name IN ('Setup_Exception','Setup_FindingSetting','Setup_EntityContact','Setup_Glossary')").Count -eq 0)
    $r3 = Run
    $made = @($r3.Output -split "`n" | Where-Object { $_ -match 'setupTable=(Setup_\w+) result="created empty"' } | ForEach-Object { [regex]::Match($_, 'setupTable=(Setup_\w+)').Groups[1].Value })
    Check 'S1 the install creates the four tables and logs "created empty" for each of them: four lines' ($r3.Code -eq 0 -and @($four | Where-Object { $made -contains $_ }).Count -eq 4 -and (@(Q "SELECT name FROM sqlite_master WHERE name IN ('Setup_Exception','Setup_FindingSetting','Setup_EntityContact','Setup_Glossary')").Count -eq 4)) "$($made -join ',') $($r3.Output)"
    Check 'S1 each of the four exactly once' (@($four | Where-Object { $t = $_; @($made | Where-Object { $_ -eq $t }).Count -ne 1 }).Count -eq 0) ($made -join ',')
    $r4 = Run
    Check 'S2 NC a second install creates nothing and logs none of them (the lines are about tables made, not about tables there)' ($r4.Code -eq 0 -and $r4.Output -notmatch 'result="created empty"') $r4.Output
    # ============================================================ K: a kept table of an older version that lacks a column a sibling built earlier reads
    $savedDb = $db; $savedCfg = $cfg
    function Use-Store([string]$Name, [string]$CollectorsDir) {
        $script:db = Join-Path $tmp "$Name.db"; $script:cfg = Join-Path $tmp "$Name.json"
        $c = @{ database = $script:db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } }
        if ($CollectorsDir) { $c.paths.collectors = $CollectorsDir }
        $c | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:cfg -Encoding utf8
    }
    function Run2([string]$Report) { $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Report 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o } }
    $dk = Join-Path $reports 'upgk'; $null = New-Item -ItemType Directory -Force -Path $dk
    Write-Text (Join-Path $dk 'kept.txt') "UpgkFirst: (Id)`nUpgkSecond: (Id)`n"
    Use-Store 'k'
    $v1 = "DROP VIEW IF EXISTS UpgkSecond;`nCREATE VIEW UpgkSecond AS SELECT 1 AS Id, 'a' AS Label;`nDROP VIEW IF EXISTS UpgkFirst;`nCREATE VIEW UpgkFirst AS SELECT Id FROM UpgkSecond;`n"
    $v2 = "DROP VIEW IF EXISTS UpgkSecond;`nCREATE VIEW UpgkSecond AS SELECT 1 AS Id, 'a' AS Label, 'yes' AS GivesFlag;`nDROP VIEW IF EXISTS UpgkFirst;`nCREATE VIEW UpgkFirst AS SELECT Id, GivesFlag FROM UpgkSecond;`n"
    $v2bad = $v2.Replace('SELECT Id, GivesFlag FROM UpgkSecond', 'SELECT Id, NoSuchColumn FROM UpgkSecond')
    Write-Text (Join-Path $dk 'views.sql') $v1
    $r = Run2 'upgk'
    Check 'K0 the old version installs: both kept tables built, the second without the new column' ($r.Code -eq 0 -and (Cols 'UpgkSecond') -eq 'Id,Label' -and (Cols 'UpgkFirst') -eq 'Id' -and (Q "SELECT type FROM sqlite_master WHERE name = 'UpgkSecond'")[0].type -eq 'table') $r.Output
    Write-Text (Join-Path $dk 'views.sql') $v2
    $r = Run2 'upgk'
    Check 'K1 the new version installs over the stale tables: exit 0 (it used to end "no such column: GivesFlag" for the table built first)' ($r.Code -eq 0 -and $r.Output -notmatch 'no such column|ERROR') $r.Output
    Check 'K2 both tables have the new shape, are tables, and carry the rows' ((Cols 'UpgkFirst') -eq 'Id,GivesFlag' -and (Cols 'UpgkSecond') -eq 'Id,Label,GivesFlag' -and (Q "SELECT COUNT(*) AS n FROM sqlite_master WHERE type = 'table' AND name IN ('UpgkFirst','UpgkSecond')")[0].n -eq 2 -and (Q "SELECT GivesFlag FROM UpgkFirst")[0].GivesFlag -ceq 'yes')
    Check 'K3 the install said it replaced the stale table by its definition' ($r.Output -match 'other columns than its definition') $r.Output
    $r = Run2 'upgk'
    Check 'K4 NC a repeat of the same install is quiet about it (nothing stale left)' ($r.Code -eq 0 -and $r.Output -notmatch 'other columns than its definition') $r.Output
    # a failed build must leave a state a repeat repairs: start from the old tables again, install a version whose first table cannot be built, then the right one
    Use-Store 'k2'
    Write-Text (Join-Path $dk 'views.sql') $v1; $null = Run2 'upgk'
    Write-Text (Join-Path $dk 'views.sql') $v2bad
    $r = Run2 'upgk'
    Check 'K5 a version whose kept table cannot be built ends with exit 1 and says which' ($r.Code -eq 1 -and $r.Output -match 'kept tables not built' -and $r.Output -match 'NoSuchColumn|no such column') $r.Output
    Write-Text (Join-Path $dk 'views.sql') $v2
    $r = Run2 'upgk'
    Check 'K6 the repeat with the right text repairs it: exit 0, both tables new' ($r.Code -eq 0 -and (Cols 'UpgkFirst') -eq 'Id,GivesFlag' -and (Q "SELECT COUNT(*) AS n FROM sqlite_master WHERE type = 'table' AND name IN ('UpgkFirst','UpgkSecond')")[0].n -eq 2) $r.Output
    # the same repeat twice with the SAME broken text: the old behaviour could never leave this state; now the name stays readable (a view over its definition) and exit stays 1 until the text is fixed
    Use-Store 'k3'
    Write-Text (Join-Path $dk 'views.sql') $v1; $null = Run2 'upgk'
    Write-Text (Join-Path $dk 'views.sql') $v2bad; $null = Run2 'upgk'; $r = Run2 'upgk'
    Check 'K7 a repeat of the failing install gives the same clear exit 1 (not a different error), and the names stay readable' ($r.Code -eq 1 -and (Q 'SELECT COUNT(*) AS n FROM UpgkSecond')[0].n -eq 1) $r.Output

    # ============================================================ X: the landing tables of an upgraded store have no join-key indexes until a runner starts
    $cdir = Join-Path $tmp 'collectors'; $null = New-Item -ItemType Directory -Force -Path $cdir
    Write-Text (Join-Path $cdir 'old-items.ps1') "<#mgg`nname: old-items`nshape: sweep`nconnector: graph`ncadenceMinutes: 60`ntables: Ix_Item`nindexes: Ix_Item(Upn)`n#>`nparam(`$Item, `$Context)`n"
    Write-Text (Join-Path $cdir 'never-items.ps1') "<#mgg`nname: never-items`nshape: sweep`nconnector: graph`ncadenceMinutes: 60`ntables: Ix_Never`nindexes: Ix_Never(Upn)`n#>`nparam(`$Item, `$Context)`n"
    $dx = Join-Path $reports 'upgx'; $null = New-Item -ItemType Directory -Force -Path $dx
    Write-Text (Join-Path $dx 'landing-tables.txt') "Ix_Item: Upn, Name`nIx_Never: Upn`n"
    Write-Text (Join-Path $dx 'kept.txt') "UpgxKept`n"
    Write-Text (Join-Path $dx 'views.sql') "DROP VIEW IF EXISTS UpgxKept;`nCREATE VIEW UpgxKept AS SELECT Upn, Name FROM Ix_Item_Current;`n"
    Use-Store 'x' $cdir
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'old-items' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ix_Item' -Indexes @(@{ Table = 'Ix_Item'; Columns = [string[]]@('Upn') })
        $id = Start-MggLoad -Store $s -Feed 'old-items'
        $null = Write-MggRows -Store $s -Table 'Ix_Item' -Rows ([System.Collections.IDictionary[]]@([ordered]@{ Upn = 'ada@contoso.com'; Name = 'Ada' }, [ordered]@{ Upn = 'bob@contoso.com'; Name = 'Bob' })) -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
        $null = Update-MggCurrentView -Store $s -Feed 'old-items'
        $made = @(Sync-MggIndexes -Store $s -Feed 'old-items')
        $haveIx = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'IX_Ix_Item_Key_%'").Count
        # what an old store is: the index is not there, and the feed row never had the declaration
        $null = Invoke-MggNonQuery -Store $s -Sql 'DROP INDEX IF EXISTS "IX_Ix_Item_Key_Upn"'
        $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE Feed SET Indexes = NULL WHERE Name = 'old-items'"
    } finally { Close-MggStore -Store $s }
    Check 'X0 the fixture: the index existed, was dropped, and the feed row carries no declaration (an old store)' ($haveIx -eq 1 -and @(Q "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'IX_Ix_Item_Key_%'").Count -eq 0 -and [string](Q "SELECT Indexes FROM Feed WHERE Name = 'old-items'")[0].Indexes -eq '')
    $r = Run2 'upgx'
    Check 'X1 the install exits 0 and builds the missing index before the kept table is built' ($r.Code -eq 0 -and @(Q "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'IX_Ix_Item_Key_Upn'").Count -eq 1 -and $r.Output -match 'index feed=old-items table=Ix_Item index=IX_Ix_Item_Key_Upn result=created') $r.Output
    $posIx = $r.Output.IndexOf('result=created'); $posKept = $r.Output.IndexOf('table=UpgxKept')
    Check 'X2 the index line comes before the kept build line' ($posIx -ge 0 -and $posKept -gt $posIx) $r.Output
    Check 'X3 a feed that never ran is not registered by the install (it must stay never attempted); no index on its empty table' (@(Q "SELECT 1 FROM Feed WHERE Name = 'never-items'").Count -eq 0 -and @(Q "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'IX_Ix_Never_Key_%'").Count -eq 0)
    Check 'X4 the data is untouched' ((Q 'SELECT COUNT(*) AS n FROM Ix_Item')[0].n -eq 2 -and (Q 'SELECT COUNT(*) AS n FROM UpgxKept')[0].n -eq 2)
    $r = Run2 'upgx'
    Check 'X5 NC a second install builds nothing (idempotent, the line is about an index made, not one there)' ($r.Code -eq 0 -and $r.Output -notmatch 'result=created') $r.Output

    # ============================================================ V: a view of an old version that left no record
    $dv = Join-Path $reports 'upgv'; $null = New-Item -ItemType Directory -Force -Path $dv
    $dv2 = Join-Path $reports 'upgv2'; $null = New-Item -ItemType Directory -Force -Path $dv2
    Write-Text (Join-Path $dv 'views.sql') "DROP VIEW IF EXISTS UpgV_Now;`nCREATE VIEW UpgV_Now AS SELECT 1 AS A;`n"
    Write-Text (Join-Path $dv2 'views.sql') "DROP VIEW IF EXISTS UpgV_Sister;`nCREATE VIEW UpgV_Sister AS SELECT 2 AS A;`n"
    Use-Store 'v'
    $r = Run2 'upgv2'
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Base_T (A TEXT)'
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW UpgV_Inactive AS SELECT A FROM Base_T_Gone'      # the leftover: reads a table that is gone, errors when read
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Mine_Report AS SELECT 3 AS A'                      # an operator's own view with another prefix
    } finally { Close-MggStore -Store $s }
    $r = Run2 'upgv'
    $line = @($r.Output -split "`n" | Where-Object { $_ -match 'do not define|does not define' })
    Check 'V1 the install exits 0 and prints one line naming the view of the pack prefix that nothing defines' ($r.Code -eq 0 -and $line.Count -eq 1 -and $line[0] -match 'UpgV_Inactive') $r.Output
    Check 'V2 the line names no view of the other pack with the same prefix (it has a record), no own view of another prefix and no defined view' ($line.Count -eq 1 -and $line[0] -notmatch 'UpgV_Sister|Mine_Report|UpgV_Now') ($line -join "`n")
    Check 'V3 nothing was removed: the leftover, the own view and the sister view are all still there' (@(Q "SELECT name FROM sqlite_master WHERE type = 'view' AND name IN ('UpgV_Inactive','Mine_Report','UpgV_Sister','UpgV_Now')").Count -eq 4)
    $dv3 = Join-Path $reports 'upgv3'; $null = New-Item -ItemType Directory -Force -Path $dv3; Write-Text (Join-Path $dv3 'views.sql') "DROP VIEW IF EXISTS Zed_One;`nCREATE VIEW Zed_One AS SELECT 1 AS A;`n"
    $r4 = Run2 'upgv3'
    Check 'V4 NC a pack whose prefix has no leftover prints no such line' ($r4.Code -eq 0 -and $r4.Output -notmatch 'do not define|does not define') $r4.Output
    $dropped = $false; $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW UpgV_Inactive'; $dropped = $true } finally { Close-MggStore -Store $s }
    $r = Run2 'upgv'
    Check 'V5 once the operator has dropped it, the line is gone' ($dropped -and $r.Code -eq 0 -and $r.Output -notmatch 'do not define|does not define') $r.Output
    $db = $savedDb; $cfg = $savedCfg}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "`nTest-UpgradeInstall: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
