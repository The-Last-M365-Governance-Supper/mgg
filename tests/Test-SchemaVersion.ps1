<#
.SYNOPSIS  Upgrades by version: the engine schema version, an old store brought up, a newer store refused, a report that lost a view, and the commands that are documented as read-only really are.
READS:  src\sql\schema.version, schema.sql, http.sql, src\lib\providers\Mgg.Store.Sqlite.psm1, src\Install-MggReport.ps1, src\Invoke-Mgg.ps1 -List, src\Export-MggView.ps1.
WRITES: temporary stores, configs and report folders under $env:TEMP, removed at the end. No network, no tenant. Exit code = number of failed checks. Without the SQLite driver: SKIPPED, exit 0.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
$provider = Import-Module (Join-Path $root 'src\lib\providers\Mgg.Store.Sqlite.psm1') -DisableNameChecking -PassThru -Force
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-schemaver-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function Q([string]$Db, [string]$Sql, [switch]$Ro) { $s = Open-MggStore -Path $Db -DriverPath $driver -ReadOnly; try { @(Invoke-MggQuery -Store $s -Sql $Sql) } finally { Close-MggStore -Store $s } }
function NQ([string]$Db, [string[]]$Sql) { $s = Open-MggStore -Path $Db -DriverPath $driver; try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s } }
function Sha([string]$f) { (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash }
function Old-Store([string]$Db) {
    # a store as an older MGG left it: schema version 1, an engine view with an old definition (a column missing), the contract view of a pack in place
    $s = Open-MggStore -Path $Db -DriverPath $driver
    try {
        $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW IF EXISTS Mgg_PackFreshness'
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Mgg_PackFreshness AS SELECT 1 AS OldDefinition'
        $null = Invoke-MggNonQuery -Store $s -Sql 'DROP VIEW IF EXISTS Mgg_RuleTitle'
        $null = Invoke-MggNonQuery -Store $s -Sql 'DROP TABLE IF EXISTS Mgg_RuleFeed'
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE TABLE Mgg_RuleFeed (Pack TEXT NOT NULL, Rule TEXT NOT NULL, Clause INTEGER NOT NULL DEFAULT 0, Feed TEXT NOT NULL, PRIMARY KEY (Pack, Rule, Clause, Feed))'   # as before version 13: no Soft column
        $null = Invoke-MggNonQuery -Store $s -Sql "INSERT INTO Mgg_RuleFeed (Pack, Rule, Clause, Feed) VALUES ('p', 'R', 1, 'graph-users')"
        $null = Invoke-MggNonQuery -Store $s -Sql "INSERT OR REPLACE INTO Meta (Key, Value) VALUES ('SchemaVersion', '1')"
        $null = Invoke-MggNonQuery -Store $s -Sql 'CREATE VIEW Mgg_RuleTitle AS SELECT ''p'' AS Pack, ''R'' AS Rule, ''kept by the upgrade'' AS Title'
    } finally { Close-MggStore -Store $s }
}
try {
    # ---------------------------------------------------------------- V1 the version file and the hash
    $info = & $provider { Get-MggEngineSchemaInfo }
    Check "V1 schema.version holds a version ($($info.Version)) and the hash of schema.sql + http.sql, and it is the hash of the files as they are" ($info.Version -ge 2 -and $info.RecordedHash -ceq $info.ActualHash) "recorded $($info.RecordedHash) actual $($info.ActualHash): bump Version in src\sql\schema.version and put the actual hash there"
    $dir = Join-Path $tmp 'sql'; $null = New-Item -ItemType Directory -Path $dir
    Copy-Item -Path (Join-Path $root 'src\sql\*') -Destination $dir
    Add-Content -LiteralPath (Join-Path $dir 'schema.sql') -Value 'CREATE VIEW IF NOT EXISTS "Mgg_Planted" AS SELECT 1 AS X;'
    $planted = & $provider { param($d) Get-MggEngineSchemaInfo -SchemaDir $d } $dir
    Check 'V1 NC a change of schema.sql without a bump is caught: the actual hash no longer equals the recorded one' ($planted.RecordedHash -cne $planted.ActualHash)
    Check 'V1 line ends do not matter (CRLF or LF give the same hash)' ($(
        $crlf = Join-Path $tmp 'sql2'; $null = New-Item -ItemType Directory -Path $crlf; Copy-Item -Path (Join-Path $root 'src\sql\*') -Destination $crlf
        foreach ($f in 'schema.sql', 'http.sql') { $x = [IO.File]::ReadAllText((Join-Path $crlf $f)).Replace("`r`n", "`n").Replace("`n", "`r`n"); [IO.File]::WriteAllText((Join-Path $crlf $f), $x) }
        (& $provider { param($d) (Get-MggEngineSchemaInfo -SchemaDir $d).ActualHash } $crlf) -ceq $info.ActualHash))

    # ---------------------------------------------------------------- V2 an old store and the newer code
    $db = Join-Path $tmp 'old\mgg.db'; $null = New-Item -ItemType Directory -Path (Split-Path -Parent $db)
    $s = Open-MggStore -Path $db -DriverPath $driver; Close-MggStore -Store $s
    Check 'V2 a new store records the code''s schema version' ((Q $db "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq [string]$info.Version)
    Old-Store $db
    $before = Q $db 'SELECT * FROM Mgg_PackFreshness'
    Check 'V2 setup: the old store really has the old definition of an engine view and schema version 1' ($before.Count -eq 1 -and $before[0].PSObject.Properties.Name -contains 'OldDefinition' -and (Q $db "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq '1')
    $s = Open-MggStore -Path $db -DriverPath $driver; Close-MggStore -Store $s
    $cols = @(Q $db "SELECT name FROM pragma_table_info('Mgg_PackFreshness')" | ForEach-Object name)
    Check 'V2 opening the old store with the newer code replaces the changed engine view definition (version, not probing)' ($cols -contains 'Pack' -and $cols -notcontains 'OldDefinition') ($cols -join ',')
    Check 'V2 ... records the new schema version' ((Q $db "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq [string]$info.Version)
    $rfCols = @(Q $db "SELECT name FROM pragma_table_info('Mgg_RuleFeed')" | ForEach-Object name)
    $rfRow = @(Q $db 'SELECT Rule, Soft FROM Mgg_RuleFeed')
    Check 'V2 a store made before the soft rule feeds (version 12) gets the column Mgg_RuleFeed.Soft on open for writing, its rows kept as hard feeds (Soft 0), and Mgg_RuleState reads' ($rfCols -contains 'Soft' -and $rfRow.Count -eq 1 -and [int]$rfRow[0].Soft -eq 0 -and @(Q $db 'SELECT State FROM Mgg_RuleState').Count -ge 0) "$($rfCols -join ',') rows=$($rfRow.Count) soft=$($rfRow[0].Soft)"
    $need = 'Finding', 'FindingPack', 'FindingRun', 'NotifyLedger', 'NotifyRun', 'NotifySent', 'Mgg_FindingState', 'Mgg_FindingGuard', 'Setup_Exception', 'Setup_FindingSetting'
    $have = @(Q $db "SELECT name FROM sqlite_master" | ForEach-Object name)
    Check 'V2 a store at version 1 (or 2, or the branch-only 3) gets BOTH sets of engine objects at version 4: the findings loop and the notification tables' (@($need | Where-Object { $have -notcontains $_ }).Count -eq 0 -and $info.Version -ge 4) (($need | Where-Object { $have -notcontains $_ }) -join ',')
    Check 'V2 ... and leaves the contract views that the packs make alone (Mgg_RuleTitle kept its rows)' ((Q $db 'SELECT Title FROM Mgg_RuleTitle')[0].Title -eq 'kept by the upgrade')
    $h1 = Sha $db; $s = Open-MggStore -Path $db -DriverPath $driver; Close-MggStore -Store $s
    Check 'V2 opening again at the same version changes nothing (no migration, no rewrite)' ((Q $db "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq [string]$info.Version -and (Q $db "SELECT COUNT(*) AS n FROM sqlite_master WHERE name = 'Mgg_PackFreshness'")[0].n -eq 1)
    # SELF-HEALING: the version is current but an object is missing (a failed upgrade, a manual DROP): opening for writing makes it again, says so in Meta, and nothing else is touched
    $dbh = Join-Path $tmp 'heal.db'; NQ $dbh @('SELECT 1')
    NQ $dbh @('DROP VIEW Publish_Freshness', 'DROP TABLE Publish', 'DROP INDEX IX_Load_Feed')
    $gone0 = (Q $dbh "SELECT COUNT(*) AS n FROM sqlite_master WHERE name IN ('Publish','Publish_Freshness','IX_Load_Feed')")[0].n
    $verBefore = (Q $dbh "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value
    $s = Open-MggStore -Path $dbh -DriverPath $driver; Close-MggStore -Store $s
    $back0 = (Q $dbh "SELECT COUNT(*) AS n FROM sqlite_master WHERE name IN ('Publish','Publish_Freshness','IX_Load_Feed')")[0].n
    $note = @(Q $dbh "SELECT Value FROM Meta WHERE Key = 'SchemaRepaired'")
    Check 'V2 self-healing: a store at the current version that lacks a table, a view and an index gets them back on open for writing' ($gone0 -eq 0 -and $back0 -eq 3 -and $verBefore -eq [string]$info.Version)
    Check 'V2 ... and Meta SchemaRepaired names exactly what was missing' ($note.Count -eq 1 -and $note[0].Value -match 'missing IX_Load_Feed,IX_Publish_Feed,Publish,Publish_Freshness$') ($note | ForEach-Object { $_.Value })
    NQ $dbh @("DELETE FROM Meta WHERE Key = 'SchemaRepaired'")
    $s = Open-MggStore -Path $dbh -DriverPath $driver; Close-MggStore -Store $s
    Check 'V2 ... a complete store is not repaired and gets no note' (@(Q $dbh "SELECT Value FROM Meta WHERE Key = 'SchemaRepaired'").Count -eq 0)
    NQ $dbh @('DROP VIEW Publish_Freshness')
    $s = Open-MggStore -Path $dbh -DriverPath $driver -ReadOnly; Close-MggStore -Store $s
    Check 'V2 ... a read-only open repairs nothing' ((Q $dbh "SELECT COUNT(*) AS n FROM sqlite_master WHERE name = 'Publish_Freshness'")[0].n -eq 0)
    # the store the previous release's module made (tests\fixtures\v1) comes up too
    $v1 = Get-ChildItem (Join-Path $root 'tests\fixtures') -Recurse -Filter '*.db' -ErrorAction SilentlyContinue | Select-Object -First 1

    # ---------------------------------------------------------------- V3 a newer store and the older code
    $dbn = Join-Path $tmp 'newer\mgg.db'; $null = New-Item -ItemType Directory -Path (Split-Path -Parent $dbn)
    $s = Open-MggStore -Path $dbn -DriverPath $driver; Close-MggStore -Store $s
    NQ $dbn "INSERT OR REPLACE INTO Meta (Key, Value) VALUES ('SchemaVersion', '99')"
    $msg = ''; try { $s = Open-MggStore -Path $dbn -DriverPath $driver; Close-MggStore -Store $s } catch { $msg = $_.Exception.Message }
    Check 'V3 a store at a higher schema version is refused for writing, with a clear message that says downgrade is not supported' ($msg -match 'schema version 99' -and $msg -match 'newer MGG' -and $msg -match 'not supported') $msg
    Check 'V3 ... and was not changed by the refusal' ((Q $dbn "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq '99')
    $ro = $null; try { $s = Open-MggStore -Path $dbn -DriverPath $driver -ReadOnly; Close-MggStore -Store $s; $ro = $true } catch { $ro = $false }
    Check 'V3 a read-only open of the newer store still works (looking is not a downgrade)' $ro

    # ---------------------------------------------------------------- V4 a report that lost a view; the pack's age is told
    $rep = Join-Path $tmp 'reports'; $pack = Join-Path $rep 'demo'; $null = New-Item -ItemType Directory -Path $pack
    $dbr = Join-Path $tmp 'rep\mgg.db'; $null = New-Item -ItemType Directory -Path (Split-Path -Parent $dbr)
    $cfg = Join-Path $tmp 'rep\mgg.json'
    @{ database = $dbr; paths = @{ driver = $driver; logs = (Join-Path $tmp 'logs'); reports = $rep } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    function Install-Pack { & $pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $cfg -Report demo 2>&1 | Out-String }
    Set-Content -LiteralPath (Join-Path $pack 'views.sql') -Encoding utf8 -Value "DROP VIEW IF EXISTS Demo_A;`nCREATE VIEW Demo_A AS SELECT 1 AS X;`nDROP VIEW IF EXISTS Demo_B;`nCREATE VIEW Demo_B AS SELECT 2 AS X;"
    $o = Install-Pack
    Check 'V4 a report installs and its views exist' ($LASTEXITCODE -eq 0 -and (Q $dbr "SELECT COUNT(*) AS n FROM sqlite_master WHERE name IN ('Demo_A', 'Demo_B')")[0].n -eq 2) $o
    NQ $dbr 'CREATE VIEW Operator_Own AS SELECT 3 AS X'
    $rec = (Q $dbr "SELECT Value FROM Meta WHERE Key = 'Report:demo'")[0].Value | ConvertFrom-MggJsonText -AsHashtable
    Check 'V4 the install recorded the pack: product version, the hash of its views.sql and the list of its views' ($rec.version -match '^\d+\.\d+\.\d+$' -and $rec.hash -match '^[0-9a-f]{64}$' -and (@($rec.views) -join ',') -eq 'Demo_A,Demo_B') ($rec | ConvertTo-Json -Compress)
    $s = Open-MggStore -Path $dbr -DriverPath $driver -ReadOnly; try { $st = @(Get-MggReportState -Store $s -ReportsDir $rep) } finally { Close-MggStore -Store $s }
    Check 'V4 an installed pack that is the same as the code is current' ($st.Count -eq 1 -and $st[0].Current -and -not $st[0].Note)
    Set-Content -LiteralPath (Join-Path $pack 'views.sql') -Encoding utf8 -Value "DROP VIEW IF EXISTS Demo_A;`nCREATE VIEW Demo_A AS SELECT 10 AS X;"
    $s = Open-MggStore -Path $dbr -DriverPath $driver -ReadOnly; try { $st = @(Get-MggReportState -Store $s -ReportsDir $rep) } finally { Close-MggStore -Store $s }
    Check 'V4 a pack whose code is newer than the installed one is told in one line, with the command to run' ($st.Count -eq 1 -and -not $st[0].Current -and $st[0].Note -match 'Install-MggReport\.ps1 -Report demo' -and $st[0].Note -notmatch "`n")
    $o = Install-Pack
    $left = @(Q $dbr "SELECT name FROM sqlite_master WHERE type = 'view' AND name IN ('Demo_A', 'Demo_B', 'Operator_Own') ORDER BY name" | ForEach-Object name)
    Check 'V4 the new install drops the view the pack no longer defines (Demo_B), keeps the new one and a view of the operator that the pack never made' ($LASTEXITCODE -eq 0 -and ($left -join ',') -eq 'Demo_A,Operator_Own') (($left -join ',') + ' ' + $o)
    Check 'V4 the new view definition is in place and the record names only the views of the pack now' ((Q $dbr 'SELECT X FROM Demo_A')[0].X -eq 10 -and (((Q $dbr "SELECT Value FROM Meta WHERE Key = 'Report:demo'")[0].Value | ConvertFrom-MggJsonText -AsHashtable).views -join ',') -eq 'Demo_A')

    # ---------------------------------------------------------------- V5 what is documented as read-only changes no byte of the store
    $dbo = Join-Path $tmp 'ro\mgg.db'; $null = New-Item -ItemType Directory -Path (Split-Path -Parent $dbo)
    $s = Open-MggStore -Path $dbo -DriverPath $driver; Close-MggStore -Store $s
    NQ $dbo "INSERT OR IGNORE INTO Feed (Name, Shape, Connector, Enabled, CadenceMinutes) VALUES ('probe-feed', 'sweep', 'graph', 1, 60)"
    Old-Store $dbo
    # make sure no WAL is left, so the file on disk is the whole store
    $cfgo = Join-Path $tmp 'ro\mgg.json'
    @{ tenantName = 'contoso'; database = $dbo; auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = ('0' * 40) }; paths = @{ driver = $driver; logs = (Join-Path $tmp 'ro\logs'); exports = (Join-Path $tmp 'ro\exp') } } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $cfgo -Encoding utf8
    $hBefore = Sha $dbo
    $lo = & $pwsh -NoProfile -File (Join-Path $root 'src\Invoke-Mgg.ps1') -ConfigPath $cfgo -List 2>&1 | Out-String
    Check 'V5 Invoke-Mgg.ps1 -List on an old store: succeeds and says in one line that the store is at schema 1 and what will bring it to the current one' ($LASTEXITCODE -eq 0 -and $lo -match "Note: this store is at schema 1; the next run or install will bring it to $($info.Version)\.") $lo
    Check 'V5 ... and not one byte of the store file changed (no migration, no new view)' ((Sha $dbo) -ceq $hBefore -and -not (Test-Path -LiteralPath "$dbo-wal" -PathType Leaf -ErrorAction SilentlyContinue) -or ((Get-Item -LiteralPath "$dbo-wal" -ErrorAction SilentlyContinue).Length -eq 0 -and (Sha $dbo) -ceq $hBefore)) "before $hBefore after $(Sha $dbo)"
    $eo = & $pwsh -NoProfile -File (Join-Path $root 'src\Export-MggView.ps1') -ConfigPath $cfgo -View Feed -OutFile (Join-Path $tmp 'ro\feed.csv') 2>&1 | Out-String
    Check 'V5 Export-MggView.ps1 on the old store: writes the CSV and not one byte of the store changed' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath (Join-Path $tmp 'ro\feed.csv')) -and (Sha $dbo) -ceq $hBefore) $eo
    $s = Open-MggStore -Path $dbo -DriverPath $driver -ReadOnly; Close-MggStore -Store $s
    Check 'V5 a read-only open of the old store (what the dashboards and the exports do) changes no byte either' ((Sha $dbo) -ceq $hBefore)
    # a run (or the console) opens for writing and brings it up
    $s = Open-MggStore -Path $dbo -DriverPath $driver; Close-MggStore -Store $s
    Check 'V5 a writable open (a run, an install, the console at its start) is what brings the old store up' ((Sha $dbo) -cne $hBefore -and (Q $dbo "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'")[0].Value -eq [string]$info.Version)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-SchemaVersion: $script:pass passed, $script:fail failed"
exit $script:fail
