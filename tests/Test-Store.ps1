<#
.SYNOPSIS  Tests of src\lib\Mgg.Store.psm1 against a real SQLite file. Plain pwsh, no Pester.
READS:  src\lib\Mgg.Store.psm1, src\sql\schema.sql, the SQLite driver in lib\sqlite.
WRITES: one temporary database under $env:TEMP, removed at the end.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
$driverLoaded = [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type])
if (-not $driverLoaded -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}

Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force

$script:pass = 0
$script:fail = 0
function Check {
    param([string]$Name, $Ok, [string]$Detail)
    if ($Ok) { $script:pass++; Write-Host "PASS $Name" } else { $script:fail++; Write-Host "FAIL $Name $Detail" }
}
function CheckEq {
    param([string]$Name, $Actual, $Expected)
    $ok = ($null -ne $Actual) -and ("$Actual" -ceq "$Expected")
    Check $Name $ok "expected [$Expected] got [$Actual]"
}
function CheckNull {
    param([string]$Name, $Actual)
    Check $Name ($null -eq $Actual) "expected NULL got [$Actual]"
}
function CheckThrows {
    param([string]$Name, [scriptblock]$Script, [string]$Like = '*')
    try { $null = & $Script; Check $Name $false 'no error was raised' }
    catch { Check $Name ("$($_.Exception.Message)" -like $Like) "error was: $($_.Exception.Message)" }
}
function Section {
    param([string]$Name, [scriptblock]$Script)
    try { & $Script } catch { Check "$Name (section aborted)" $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
}
function Q { param([string]$Sql, $P) Invoke-MggQuery -Store $script:S -Sql $Sql -Parameters $P }
function Q1 { param([string]$Sql, $P) $r = @(Q $Sql $P); if ($r.Count) { @($r[0].psobject.Properties)[0].Value } }
function Z { param([datetime]$D) $D.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture) }
function Item { param([string]$Feed, [string]$Key) @(Q 'SELECT * FROM VisitItem WHERE Feed = @f AND ItemKey = @k' @{ f = $Feed; k = $Key })[0] }
function Snapshot { param([string]$View) (@(Q "SELECT * FROM $View ORDER BY _RowId") | ConvertTo-Json -Depth 4 -Compress) }

$utcPattern = '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$'
$t0 = [datetime]::new(2025, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
$dbFile = Join-Path $env:TEMP ('mgg-test-store-' + [guid]::NewGuid().ToString('N') + '.db')
$script:S = $null

try {
    # ------------------------------------------------------------ open, schema
    Section 'schema' {
        $script:S = Open-MggStore -Path $dbFile -DriverPath $DriverPath
        Check 'open: returns Path and Connection' ($script:S.Path -eq $dbFile -and $null -ne $script:S.Connection) "path $($script:S.Path)"
        CheckEq 'schema: Meta.SchemaVersion is the code''s version (src\sql\schema.version)' (Q1 'SELECT "Value" FROM Meta WHERE "Key" = ''SchemaVersion''') ((Get-Content (Join-Path $root 'src\sql\schema.version') | Where-Object { $_ -match '^Version=' }) -replace 'Version=', '')
        CheckEq 'open: journal mode is WAL' (Q1 'PRAGMA journal_mode') 'wal'
        CheckEq 'open: busy timeout is 10000' (Q1 'PRAGMA busy_timeout') '10000'
        $objects = @(Q 'SELECT name FROM sqlite_master WHERE type IN (''table'', ''view'')' | ForEach-Object { $_.name })
        foreach ($o in 'Meta', 'Feed', 'FeedTable', 'Load', 'VisitItem', 'PropertySetup', 'Feed_Freshness', 'Visit_Freshness') {
            Check "schema: $o exists" ($objects -contains $o) "objects: $($objects -join ',')"
        }
        Register-MggFeed -Store $script:S -Name 'schema-keep' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Schema_Keep'
        Initialize-MggSchema -Store $script:S
        Initialize-MggSchema -Store $script:S
        CheckEq 'schema: applies again, one SchemaVersion row' (Q1 'SELECT COUNT(*) FROM Meta') '1'
        CheckEq 'schema: applies again, data is kept' (Q1 'SELECT COUNT(*) FROM Feed WHERE Name = ''schema-keep''') '1'
        Close-MggStore -Store $script:S
        Check 'close: connection released' ($null -eq $script:S.Connection) ''
        $script:S = Open-MggStore -Path $dbFile -DriverPath $DriverPath
        CheckEq 'open: an existing database keeps its data' (Q1 'SELECT COUNT(*) FROM Feed WHERE Name = ''schema-keep''') '1'
    }

    # ------------------------------------------------------------ query, transaction
    Section 'query' {
        Check 'query: no rows gives an empty result' (@(Q 'SELECT Name FROM Feed WHERE Name = @n' @{ n = 'nobody' }).Count -eq 0) ''
        $r = @(Q 'SELECT @a AS A, @b AS B, @c AS C, @d AS D' @{ a = 'x'; '@b' = 5; c = $null; d = $true })
        Check 'query: parameters with and without @, null, bool' ($r.Count -eq 1 -and $r[0].A -ceq 'x' -and $r[0].B -eq 5 -and $null -eq $r[0].C -and $r[0].D -eq 1) ($r | ConvertTo-Json -Compress)
        Check 'query: rows are pscustomobject' ($r[0] -is [System.Management.Automation.PSCustomObject]) $r[0].GetType().FullName
        $n = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE Meta SET "Value" = "Value" WHERE "Key" = @k' -Parameters @{ k = 'SchemaVersion' }
        CheckEq 'nonquery: affected rows' $n 1

        $out = Use-MggTransaction -Store $script:S -Script {
            $null = Invoke-MggNonQuery -Store $script:S -Sql 'INSERT INTO Meta ("Key", "Value") VALUES (''tx-a'', ''1'')'
            'done'
        }
        CheckEq 'transaction: returns the script output' $out 'done'
        CheckEq 'transaction: commit' (Q1 'SELECT COUNT(*) FROM Meta WHERE "Key" = ''tx-a''') '1'
        CheckThrows 'transaction: error is rethrown' {
            Use-MggTransaction -Store $script:S -Script {
                $null = Invoke-MggNonQuery -Store $script:S -Sql 'INSERT INTO Meta ("Key", "Value") VALUES (''tx-b'', ''1'')'
                throw 'stop here'
            }
        } '*stop here*'
        CheckEq 'transaction: rollback' (Q1 'SELECT COUNT(*) FROM Meta WHERE "Key" = ''tx-b''') '0'
        CheckThrows 'transaction: a failed inner transaction blocks the outer commit' {
            Use-MggTransaction -Store $script:S -Script {
                $null = Invoke-MggNonQuery -Store $script:S -Sql 'INSERT INTO Meta ("Key", "Value") VALUES (''tx-c'', ''1'')'
                try { Use-MggTransaction -Store $script:S -Script { throw 'inner' } } catch { }
            }
        } '*nested*'
        CheckEq 'transaction: nothing of the outer one is kept' (Q1 'SELECT COUNT(*) FROM Meta WHERE "Key" = ''tx-c''') '0'
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'DELETE FROM Meta WHERE "Key" = ''tx-a'''
    }

    # ------------------------------------------------------------ feeds
    Section 'feed' {
        Register-MggFeed -Store $script:S -Name 'feed-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Feed_A1', 'Feed_A2' -Description 'first'
        $f = @(Get-MggFeed -Store $script:S -Name 'feed-a')
        Check 'feed: registered' ($f.Count -eq 1 -and $f[0].Shape -ceq 'sweep' -and $f[0].Connector -ceq 'graph') ($f | ConvertTo-Json -Compress)
        CheckEq 'feed: Enabled by default' $f[0].Enabled 1
        CheckEq 'feed: MaxAttempts default 3' $f[0].MaxAttempts 3
        CheckEq 'feed: EffectiveCadenceMinutes without override' $f[0].EffectiveCadenceMinutes 60
        CheckEq 'feed: Tables' ($f[0].Tables -join '|') 'Feed_A1|Feed_A2'

        Set-MggFeed -Store $script:S -Name 'feed-a' -Enabled $false -CadenceMinutes 15
        Register-MggFeed -Store $script:S -Name 'feed-a' -Shape sweep -Connector powerbi -CadenceMinutes 120 -Tables 'Feed_A1' -MaxAttempts 5 -Description 'second'
        $f = @(Get-MggFeed -Store $script:S -Name 'feed-a')
        CheckEq 'feed: register again keeps Enabled = 0' $f[0].Enabled 0
        CheckEq 'feed: register again keeps CadenceOverride' $f[0].CadenceOverride 15
        CheckEq 'feed: register again updates CadenceMinutes' $f[0].CadenceMinutes 120
        CheckEq 'feed: EffectiveCadenceMinutes is the override' $f[0].EffectiveCadenceMinutes 15
        CheckEq 'feed: register again updates the header fields' "$($f[0].Connector)|$($f[0].MaxAttempts)|$($f[0].Description)|$($f[0].Tables -join ',')" 'powerbi|5|second|Feed_A1'
        CheckEq 'feed: one row per name' (Q1 'SELECT COUNT(*) FROM Feed WHERE Name = ''feed-a''') '1'

        Set-MggFeed -Store $script:S -Name 'feed-a' -Enabled $true
        $f = @(Get-MggFeed -Store $script:S -Name 'feed-a')
        Check 'feed: Set -Enabled alone leaves the override' ($f[0].Enabled -eq 1 -and $f[0].CadenceOverride -eq 15) ($f | ConvertTo-Json -Compress)
        Set-MggFeed -Store $script:S -Name 'feed-a' -CadenceMinutes 0
        $f = @(Get-MggFeed -Store $script:S -Name 'feed-a')
        Check 'feed: Set -CadenceMinutes 0 removes the override' ($null -eq $f[0].CadenceOverride -and $f[0].EffectiveCadenceMinutes -eq 120) ($f | ConvertTo-Json -Compress)

        Check 'feed: Get without -Name lists all' (@(Get-MggFeed -Store $script:S).Count -ge 2) ''
        Check 'feed: Get of an unknown name is empty' (@(Get-MggFeed -Store $script:S -Name 'no-such').Count -eq 0) ''
        CheckThrows 'feed: bad name refused' { Register-MggFeed -Store $script:S -Name 'Bad_Name' -Shape sweep -Connector graph -CadenceMinutes 1 -Tables 'X1' } '*Invalid feed name*'
        CheckThrows 'feed: bad shape refused' { Register-MggFeed -Store $script:S -Name 'feed-x' -Shape stream -Connector graph -CadenceMinutes 1 -Tables 'X1' } '*Invalid shape*'
        CheckThrows 'feed: bad table name refused' { Register-MggFeed -Store $script:S -Name 'feed-x' -Shape sweep -Connector graph -CadenceMinutes 1 -Tables 'X 1' } '*Invalid table name*'
        CheckThrows 'feed: Set on an unknown feed' { Set-MggFeed -Store $script:S -Name 'no-such' -Enabled $true } '*Unknown feed*'
    }

    # ------------------------------------------------------------ load lifecycle
    Section 'load' {
        Register-MggFeed -Store $script:S -Name 'load-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Load_A'
        Register-MggFeed -Store $script:S -Name 'load-b' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Load_B'
        $other = Start-MggLoad -Store $script:S -Feed 'load-b'
        $l1 = Start-MggLoad -Store $script:S -Feed 'load-a'
        $r = @(Q 'SELECT * FROM "Load" WHERE LoadId = @id' @{ id = $l1 })[0]
        Check 'load: Start returns the LoadId of a Running row' ($l1 -gt 0 -and $r.Status -ceq 'Running' -and $r.Feed -ceq 'load-a') ($r | ConvertTo-Json -Compress)
        Check 'load: StartedUtc is ISO 8601 UTC with Z' ($r.StartedUtc -match $utcPattern) $r.StartedUtc
        CheckNull 'load: EndedUtc empty while Running' $r.EndedUtc

        $l2 = Start-MggLoad -Store $script:S -Feed 'load-a'
        $r1 = @(Q 'SELECT * FROM "Load" WHERE LoadId = @id' @{ id = $l1 })[0]
        Check 'load: a new Start marks the older Running load Abandoned' ($r1.Status -ceq 'Abandoned' -and $r1.EndedUtc -match $utcPattern) ($r1 | ConvertTo-Json -Compress)
        Check 'load: LoadId grows' ($l2 -gt $l1) "$l1 $l2"
        CheckEq 'load: the Running load of another feed is not touched' (Q1 'SELECT Status FROM "Load" WHERE LoadId = @id' @{ id = $other }) 'Running'

        Complete-MggLoad -Store $script:S -LoadId $l2 -Status Complete -Rows 5 -ItemsTotal 4 -ItemsDone 3 -ItemsFailed 1
        $r2 = @(Q 'SELECT * FROM "Load" WHERE LoadId = @id' @{ id = $l2 })[0]
        CheckEq 'load: Complete stores status and counts' "$($r2.Status)|$($r2.Rows)|$($r2.ItemsTotal)|$($r2.ItemsDone)|$($r2.ItemsFailed)" 'Complete|5|4|3|1'
        Check 'load: Complete stores EndedUtc, no error' ($r2.EndedUtc -match $utcPattern -and $null -eq $r2.Error) ($r2 | ConvertTo-Json -Compress)

        $l3 = Start-MggLoad -Store $script:S -Feed 'load-a'
        CheckEq 'load: a Complete load is not Abandoned by the next Start' (Q1 'SELECT Status FROM "Load" WHERE LoadId = @id' @{ id = $l2 }) 'Complete'
        Complete-MggLoad -Store $script:S -LoadId $l3 -Status Failed -Error 'boom'
        $r3 = @(Q 'SELECT * FROM "Load" WHERE LoadId = @id' @{ id = $l3 })[0]
        CheckEq 'load: Failed stores the error' "$($r3.Status)|$($r3.Error)" 'Failed|boom'
        $l4 = Start-MggLoad -Store $script:S -Feed 'load-a'
        Complete-MggLoad -Store $script:S -LoadId $l4 -Status Partial -ItemsTotal 2
        CheckEq 'load: Partial' (Q1 'SELECT Status FROM "Load" WHERE LoadId = @id' @{ id = $l4 }) 'Partial'

        CheckThrows 'load: Complete of an unknown load' { Complete-MggLoad -Store $script:S -LoadId 999999 -Status Complete } '*Unknown load*'
        CheckThrows 'load: status outside Complete|Partial|Failed refused' { Complete-MggLoad -Store $script:S -LoadId $l4 -Status Running }
        CheckThrows 'load: Start for an unknown feed' { Start-MggLoad -Store $script:S -Feed 'no-such' } '*Unknown feed*'
        Complete-MggLoad -Store $script:S -LoadId $other -Status Complete
    }

    # ------------------------------------------------------------ sink
    Section 'sink' {
        Register-MggFeed -Store $script:S -Name 'sink-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Sink_T', 'Sink_Empty'
        Register-MggFeed -Store $script:S -Name 'sink-b' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Sink_T'
        $la = Start-MggLoad -Store $script:S -Feed 'sink-a'
        $lb = Start-MggLoad -Store $script:S -Feed 'sink-b'
        Check 'sink: no table before the first write' (@(Q 'SELECT name FROM sqlite_master WHERE name = ''Sink_T''').Count -eq 0) ''

        $seen = [datetime]::new(2025, 1, 2, 3, 4, 5, [DateTimeKind]::Utc)
        $rows = @(
            [ordered]@{ AppId = 'a1'; Count = 3; Ratio = 1.5; Active = $true; Seen = $seen; Tags = @('x', 'y'); Info = @{ k = 'v' }; Nothing = $null },
            [ordered]@{ AppId = 'a2'; Count = 4; Ratio = 2; Active = $false; Seen = $null; Tags = @(); Info = $null; Nothing = $null }
        )
        $n = Write-MggRows -Store $script:S -Table 'Sink_T' -Rows $rows -LoadId $la
        CheckEq 'sink: returns the rows written' $n 2
        $cols = @(Q 'SELECT name FROM pragma_table_info(''Sink_T'') ORDER BY cid' | ForEach-Object { $_.name })
        CheckEq 'sink: creates the table with system columns first' ($cols -join ',') '_RowId,_LoadId,_ItemKey,_CollectedUtc,AppId,Count,Ratio,Active,Seen,Tags,Info,Nothing'
        $r = @(Q 'SELECT * FROM Sink_T ORDER BY _RowId')
        Check 'sink: string and numbers as they are' ($r[0].AppId -ceq 'a1' -and $r[0].Count -eq 3 -and $r[0].Count -is [long] -and $r[0].Ratio -eq 1.5 -and $r[0].Ratio -is [double]) ($r[0] | ConvertTo-Json -Compress)
        Check 'sink: bool becomes 1 / 0' ($r[0].Active -eq 1 -and $r[0].Active -is [long] -and $r[1].Active -eq 0 -and $r[1].Active -is [long]) "$($r[0].Active) $($r[1].Active)"
        CheckEq 'sink: datetime becomes an ISO Z string' $r[0].Seen '2025-01-02T03:04:05Z'
        CheckEq 'sink: array becomes compact JSON' $r[0].Tags '["x","y"]'
        CheckEq 'sink: hashtable becomes compact JSON' $r[0].Info '{"k":"v"}'
        CheckEq 'sink: empty array becomes []' $r[1].Tags '[]'
        Check 'sink: $null becomes NULL' ($null -eq $r[0].Nothing -and $null -eq $r[1].Seen -and $null -eq $r[1].Info) ($r[1] | ConvertTo-Json -Compress)
        Check 'sink: system columns are filled' ($r[0]._LoadId -eq $la -and $null -eq $r[0]._ItemKey -and $r[0]._CollectedUtc -match $utcPattern -and $r[0]._RowId -eq 1 -and $r[1]._RowId -eq 2) ($r[0] | ConvertTo-Json -Compress)
        CheckEq 'sink: FeedTable records the owner' (Q1 'SELECT Feed FROM FeedTable WHERE TableName = ''Sink_T''') 'sink-a'
        CheckEq 'sink: the ledger counts the rows' (Q1 'SELECT "Rows" FROM "Load" WHERE LoadId = @id' @{ id = $la }) '2'
        Check 'sink: the first write creates the _Current view' (@(Q 'SELECT name FROM sqlite_master WHERE type = ''view'' AND name = ''Sink_T_Current''').Count -eq 1) ''

        # a later write: other spelling of a known column, one new column, other spelling of the table
        $n = Write-MggRows -Store $script:S -Table 'sink_t' -Rows @(@{ appId = 'a3'; NewCol = 'n1' }) -LoadId $la
        $cols = @(Q 'SELECT name FROM pragma_table_info(''Sink_T'') ORDER BY cid' | ForEach-Object { $_.name })
        CheckEq 'sink: appId and AppId are one column, NewCol is added' ($cols -join ',') '_RowId,_LoadId,_ItemKey,_CollectedUtc,AppId,Count,Ratio,Active,Seen,Tags,Info,Nothing,NewCol'
        $r = @(Q 'SELECT * FROM Sink_T ORDER BY _RowId')
        Check 'sink: the value written as appId is in AppId' ($r.Count -eq 3 -and $r[2].AppId -ceq 'a3' -and $r[2].NewCol -ceq 'n1') ($r[2] | ConvertTo-Json -Compress)
        Check 'sink: older rows have NULL in the new column; a column the row lacks is NULL' ($null -eq $r[0].NewCol -and $null -eq $r[2].Count) ''
        CheckEq 'sink: sink_t and Sink_T are one table' (Q1 'SELECT COUNT(*) FROM sqlite_master WHERE type = ''table'' AND name = ''Sink_T'' COLLATE NOCASE') '1'
        CheckEq 'sink: one FeedTable row' (Q1 'SELECT COUNT(*) FROM FeedTable WHERE TableName = ''sink_t''') '1'
        $viewCols = @(Q 'SELECT name FROM pragma_table_info(''Sink_T_Current'') ORDER BY cid' | ForEach-Object { $_.name })
        Check 'sink: the _Current view gets the new column' ($viewCols -contains 'NewCol') ($viewCols -join ',')
        $n = Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @(@{ NEWCOL = 'n2'; APPID = 'a4' }) -LoadId $la
        CheckEq 'sink: a known column in upper case adds nothing' (Q1 'SELECT COUNT(*) FROM pragma_table_info(''Sink_T'')') '13'

        # refusals
        $before = Q1 'SELECT COUNT(*) FROM Sink_T'
        foreach ($bad in 'Bad-Name', '1abc', 'has space', 'a;b', ('x' * 62), '_T', 'T"x') {
            CheckThrows "sink: table name [$bad] refused" { Write-MggRows -Store $script:S -Table $bad -Rows @(@{ A = 1 }) -LoadId $la } '*Invalid table name*'
        }
        foreach ($eng in 'Host', 'HttpMinute') { CheckThrows "sink: engine table [$eng] is refused" { Write-MggRows -Store $script:S -Table $eng -Rows @(@{ Name = 'x' }) -LoadId $la } '*engine table*' }
        CheckThrows 'sink: an engine table is refused' { Write-MggRows -Store $script:S -Table 'Feed' -Rows @(@{ Name = 'x' }) -LoadId $la } '*engine table*'
        CheckThrows 'sink: a name ending in _Current is refused' { Write-MggRows -Store $script:S -Table 'Sink_T_Current' -Rows @(@{ A = 1 }) -LoadId $la } '*_Current*'
        foreach ($bad in 'bad col', '_RowId', 'a-b', '9x', 'x"y', ('c' * 62)) {
            CheckThrows "sink: column name [$bad] refused" { Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @(@{ AppId = 'ok' }, @{ $bad = 1 }) -LoadId $la } '*Invalid column name*'
        }
        CheckEq 'sink: a refused batch writes none of its rows' (Q1 'SELECT COUNT(*) FROM Sink_T') $before
        CheckThrows 'sink: a bad column refuses a new table as a whole' { Write-MggRows -Store $script:S -Table 'Sink_Empty' -Rows @(@{ Good = 1; 'not good' = 2 }) -LoadId $la } '*Invalid column name*'
        Check 'sink: the refused new table was not created' (@(Q 'SELECT name FROM sqlite_master WHERE name = ''Sink_Empty''').Count -eq 0 -and @(Q 'SELECT 1 FROM FeedTable WHERE TableName = ''Sink_Empty''').Count -eq 0) ''
        $twice = [System.Collections.Hashtable]::new([StringComparer]::Ordinal)
        $twice['AppId'] = 'p'; $twice['appid'] = 'q'
        CheckThrows 'sink: AppId and appid in one row refused' { Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @($twice) -LoadId $la } '*twice*'
        CheckThrows 'sink: a table owned by another feed is refused' { Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @(@{ AppId = 'intruder' }) -LoadId $lb } '*belongs to feed*'
        CheckThrows 'sink: the same in another spelling' { Write-MggRows -Store $script:S -Table 'SINK_T' -Rows @(@{ AppId = 'intruder' }) -LoadId $lb } '*belongs to feed*'
        CheckEq 'sink: the other feed wrote nothing' (Q1 'SELECT COUNT(*) FROM Sink_T WHERE AppId = ''intruder''') '0'
        CheckThrows 'sink: unknown load refused' { Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @(@{ AppId = 'x' }) -LoadId 999999 } '*Unknown load*'
        CheckEq 'sink: an injection attempt in a value is only data' (Write-MggRows -Store $script:S -Table 'Sink_T' -Rows @(@{ AppId = "x'); DROP TABLE Feed; --" }) -LoadId $la) 1
        CheckEq 'sink: that value is stored as written' (Q1 'SELECT COUNT(*) FROM Sink_T WHERE AppId = @v' @{ v = "x'); DROP TABLE Feed; --" }) '1'
        Complete-MggLoad -Store $script:S -LoadId $la -Status Complete
        Complete-MggLoad -Store $script:S -LoadId $lb -Status Complete
    }

    # ------------------------------------------------------------ sweep current view
    Section 'sweep view' {
        Register-MggFeed -Store $script:S -Name 'sweep-c' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Sw_T'
        $l0 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'z0' }) -LoadId $l0
        Complete-MggLoad -Store $script:S -LoadId $l0 -Status Failed -Error 'first run failed'
        $views = @(Update-MggCurrentView -Store $script:S -Feed 'sweep-c')
        CheckEq 'sweep view: Update-MggCurrentView names the view' ($views -join ',') 'Sw_T_Current'
        CheckEq 'sweep view: empty while no load is Complete' (Q1 'SELECT COUNT(*) FROM Sw_T_Current') '0'

        $l1 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'a' }, @{ K = 'b' }) -LoadId $l1
        CheckEq 'sweep view: a Running load is not shown' (Q1 'SELECT COUNT(*) FROM Sw_T_Current') '0'
        Complete-MggLoad -Store $script:S -LoadId $l1 -Status Complete
        CheckEq 'sweep view: shows the Complete load' ((@(Q 'SELECT K FROM Sw_T_Current ORDER BY K') | ForEach-Object { $_.K }) -join ',') 'a,b'

        $l2 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'c' }, @{ K = 'd' }, @{ K = 'e' }) -LoadId $l2
        Complete-MggLoad -Store $script:S -LoadId $l2 -Status Complete
        CheckEq 'sweep view: only the newest Complete load' ((@(Q 'SELECT K FROM Sw_T_Current ORDER BY K') | ForEach-Object { $_.K }) -join ',') 'c,d,e'
        CheckEq 'sweep view: every row is of that load' (Q1 'SELECT COUNT(*) FROM Sw_T_Current WHERE _LoadId <> @id' @{ id = $l2 }) '0'

        $l3 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'f' }) -LoadId $l3
        Complete-MggLoad -Store $script:S -LoadId $l3 -Status Failed -Error 'boom'
        $null = Update-MggCurrentView -Store $script:S -Feed 'sweep-c'
        CheckEq 'sweep view: a newer Failed load is not shown' ((@(Q 'SELECT K FROM Sw_T_Current ORDER BY K') | ForEach-Object { $_.K }) -join ',') 'c,d,e'
        CheckEq 'sweep view: the Failed rows are in the landing table (control)' (Q1 'SELECT COUNT(*) FROM Sw_T WHERE K = ''f''') '1'
        $l4 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'g' }) -LoadId $l4
        Complete-MggLoad -Store $script:S -LoadId $l4 -Status Partial
        CheckEq 'sweep view: a newer Partial load is not shown' ((@(Q 'SELECT K FROM Sw_T_Current ORDER BY K') | ForEach-Object { $_.K }) -join ',') 'c,d,e'

        $l5 = Start-MggLoad -Store $script:S -Feed 'sweep-c'
        $null = Write-MggRows -Store $script:S -Table 'Sw_T' -Rows @(@{ K = 'h'; Extra = 7 }) -LoadId $l5
        Complete-MggLoad -Store $script:S -LoadId $l5 -Status Complete
        $null = Update-MggCurrentView -Store $script:S -Feed 'sweep-c'
        $r = @(Q 'SELECT * FROM Sw_T_Current')
        Check 'sweep view: a column added later is in the view' ($r.Count -eq 1 -and $r[0].K -ceq 'h' -and $r[0].Extra -eq 7) ($r | ConvertTo-Json -Compress)
        Check 'sweep view: Update for a feed that never wrote is quiet' (@(Update-MggCurrentView -Store $script:S -Feed 'load-a').Count -eq 0) ''
    }

    # ------------------------------------------------------------ visit decision table
    Section 'visit decision table' {
        Register-MggFeed -Store $script:S -Name 'visit-d' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Vd_T' -KeysSql 'SELECT 1 AS ItemKey' -MaxAttempts 3
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-d' -Keys 'k1', 'k2', 'k3', 'k4', 'k5', 'k1' -NowUtc $t0
        Check 'sync: new keys are Added (a repeated key counts once)' ($sync.Added -eq 5 -and $sync.Gone -eq 0) "Added $($sync.Added) Gone $($sync.Gone)"
        $i = Item 'visit-d' 'k1'
        CheckEq 'sync: a new item is Queued, 0 attempts, due now, present' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Present)" "Queued|0|$(Z $t0)|1"
        $due = @(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -NowUtc $t0)
        CheckEq 'due: all new items are due' (($due | ForEach-Object { $_.ItemKey }) -join ',') 'k1,k2,k3,k4,k5'
        CheckEq 'due: Attempt of a new item is 1' $due[0].Attempt 1
        CheckEq 'due: -Max limits' (@(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -Max 2 -NowUtc $t0).Count) 2
        Check 'due: nothing is due before its time' (@(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -NowUtc $t0.AddSeconds(-1)).Count -eq 0) ''

        $load = Start-MggLoad -Store $script:S -Feed 'visit-d' -NowUtc $t0
        $t1 = $t0.AddMinutes(10)
        $cad = Z $t1.AddMinutes(100)

        # Done
        $ret = @(Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k1' -Outcome Done -LoadId $load -NowUtc $t1)
        $i = Item 'visit-d' 'k1'
        CheckEq 'decision Done: Done, attempts 0, due now + cadence' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)" "Done|0|$cad"
        CheckEq 'decision Done: LastSuccessUtc = now, LastLoadId = load' "$($i.LastSuccessUtc)|$($i.LastLoadId)" "$(Z $t1)|$load"
        CheckNull 'decision Done: no error' $i.Error
        CheckEq 'decision: returns the row after the update' "$($ret.Count)|$($ret[0].Status)|$($ret[0].DueUtc)" "1|Done|$cad"

        # Fail
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k2' -Outcome Fail -LoadId $load -Error 'site is gone' -NowUtc $t1
        $i = Item 'visit-d' 'k2'
        CheckEq 'decision Fail: Failed, attempts 0, due now + cadence, error stored' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Error)" "Failed|0|$cad|site is gone"
        Check 'decision Fail: no success, no LastLoadId' ($null -eq $i.LastSuccessUtc -and $null -eq $i.LastLoadId) ($i | ConvertTo-Json -Compress)

        # Error below the maximum (Max = 3): first and second
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k3' -Outcome Error -LoadId $load -Error 'timeout 1' -NowUtc $t1
        $i = Item 'visit-d' 'k3'
        CheckEq 'decision Error 1 of 3: Queued, attempts 1, due now + 60 s, error stored' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Error)" "Queued|1|$(Z $t1.AddSeconds(60))|timeout 1"
        CheckEq 'due: Attempt of a retried item is Attempts + 1' (@(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -NowUtc $t1.AddHours(1)) | Where-Object { $_.ItemKey -eq 'k3' }).Attempt 2
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k3' -Outcome Error -LoadId $load -Error 'timeout 2' -NowUtc $t1
        $i = Item 'visit-d' 'k3'
        CheckEq 'decision Error 2 of 3: Queued, attempts 2, due now + 120 s' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Error)" "Queued|2|$(Z $t1.AddSeconds(120))|timeout 2"
        # Error reaching the maximum
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k3' -Outcome Error -LoadId $load -Error 'timeout 3' -NowUtc $t1
        $i = Item 'visit-d' 'k3'
        CheckEq 'decision Error 3 of 3: Parked, attempts 3, due now + cadence' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Error)" "Parked|3|$cad|timeout 3"
        Check 'decision Error: no success recorded' ($null -eq $i.LastSuccessUtc -and $null -eq $i.LastLoadId) ''
        # a parked item that then succeeds
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k3' -Outcome Done -LoadId $load -NowUtc $t1
        $i = Item 'visit-d' 'k3'
        Check 'decision Done after errors: attempts back to 0, error cleared' ($i.Status -ceq 'Done' -and $i.Attempts -eq 0 -and $null -eq $i.Error) ($i | ConvertTo-Json -Compress)

        # Retry: attempts stay
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k4' -Outcome Error -LoadId $load -Error 'e' -NowUtc $t1
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k4' -Outcome Retry -LoadId $load -Error 'throttled' -RetryAfterSec 300 -NowUtc $t1
        $i = Item 'visit-d' 'k4'
        CheckEq 'decision Retry: Queued, attempts unchanged, due now + RetryAfterSec, error stored' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)|$($i.Error)" "Queued|1|$(Z $t1.AddSeconds(300))|throttled"
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k4' -Outcome Retry -LoadId $load -NowUtc $t1
        CheckEq 'decision Retry: default 60 s' (Item 'visit-d' 'k4').DueUtc (Z $t1.AddSeconds(60))
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k4' -Outcome Retry -LoadId $load -RetryAfterSec 99999 -NowUtc $t1
        CheckEq 'decision Retry: at most 3600 s' (Item 'visit-d' 'k4').DueUtc (Z $t1.AddSeconds(3600))
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k4' -Outcome Retry -LoadId $load -RetryAfterSec 1 -NowUtc $t1
        CheckEq 'decision Retry: at least 1 s' (Item 'visit-d' 'k4').DueUtc (Z $t1.AddSeconds(1))
        CheckEq 'decision Retry: attempts still unchanged' (Item 'visit-d' 'k4').Attempts 1

        # the 900 s cap of the error backoff
        Register-MggFeed -Store $script:S -Name 'visit-d' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Vd_T' -KeysSql 'SELECT 1 AS ItemKey' -MaxAttempts 50
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE VisitItem SET Attempts = 13 WHERE Feed = ''visit-d'' AND ItemKey = ''k5'''
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k5' -Outcome Error -LoadId $load -Error 'e' -NowUtc $t1
        $i = Item 'visit-d' 'k5'
        CheckEq 'decision Error: backoff 60 x 14 = 840 s' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)" "Queued|14|$(Z $t1.AddSeconds(840))"
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k5' -Outcome Error -LoadId $load -Error 'e' -NowUtc $t1
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k5' -Outcome Error -LoadId $load -Error 'e' -NowUtc $t1
        $i = Item 'visit-d' 'k5'
        CheckEq 'decision Error: backoff is capped at 900 s' "$($i.Status)|$($i.Attempts)|$($i.DueUtc)" "Queued|16|$(Z $t1.AddSeconds(900))"

        # the operator's cadence is the one used
        Set-MggFeed -Store $script:S -Name 'visit-d' -CadenceMinutes 7
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k1' -Outcome Done -LoadId $load -NowUtc $t1
        CheckEq 'decision: the cadence override is used' (Item 'visit-d' 'k1').DueUtc (Z $t1.AddMinutes(7))
        Set-MggFeed -Store $script:S -Name 'visit-d' -CadenceMinutes 0

        CheckThrows 'decision: unknown item' { Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'nope' -Outcome Done -LoadId $load } '*Unknown visit item*'
        CheckThrows 'decision: outcome outside the table refused' { Set-MggVisitItem -Store $script:S -Feed 'visit-d' -ItemKey 'k1' -Outcome Maybe -LoadId $load }

        # due list: order, Running and absent items left out
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE VisitItem SET Status = ''Queued'', DueUtc = @d WHERE Feed = ''visit-d'' AND ItemKey = ''k2''' -Parameters @{ d = (Z $t0.AddMinutes(-5)) }
        $null = Invoke-MggNonQuery -Store $script:S -Sql 'UPDATE VisitItem SET Status = ''Running'', DueUtc = @d WHERE Feed = ''visit-d'' AND ItemKey = ''k3''' -Parameters @{ d = (Z $t0) }
        $late = $t1.AddDays(30)
        $due = @(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -NowUtc $late)
        CheckEq 'due: oldest due first' $due[0].ItemKey 'k2'
        Check 'due: a Running item is left out' (-not ($due | Where-Object { $_.ItemKey -eq 'k3' })) (($due | ForEach-Object { $_.ItemKey }) -join ',')
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-d' -Keys 'k1', 'k3', 'k4', 'k5' -NowUtc $late
        $due = @(Get-MggDueVisitItems -Store $script:S -Feed 'visit-d' -NowUtc $late)
        Check 'due: an item that is no longer present is left out' ($sync.Gone -eq 1 -and -not ($due | Where-Object { $_.ItemKey -eq 'k2' })) (($due | ForEach-Object { $_.ItemKey }) -join ',')
        Complete-MggLoad -Store $script:S -LoadId $load -Status Partial -NowUtc $t1
    }

    # ------------------------------------------------------------ visit current view, sync
    Section 'visit view' {
        Register-MggFeed -Store $script:S -Name 'visit-v' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Vv_T', 'Vv_State' -KeysSql 'SELECT 1 AS ItemKey'
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys 'a', 'b', 'c' -NowUtc $t0
        function Visit {
            param([long]$Load, [string]$Key, [string[]]$Values, [string]$Outcome = 'Done')
            Use-MggTransaction -Store $script:S -Script {
                $null = Write-MggRows -Store $script:S -Table 'Vv_T' -Rows @($Values | ForEach-Object { @{ V = $_ } }) -LoadId $Load -ItemKey $Key -NowUtc $t0
                $null = Set-MggVisitItem -Store $script:S -Feed 'visit-v' -ItemKey $Key -Outcome $Outcome -LoadId $Load -Error $(if ($Outcome -ne 'Done') { 'x' }) -NowUtc $t0
            }
        }
        function Shown { (@(Q 'SELECT V FROM Vv_T_Current ORDER BY V') | ForEach-Object { $_.V }) -join ',' }

        $l1 = Start-MggLoad -Store $script:S -Feed 'visit-v' -NowUtc $t0
        CheckThrows 'visit view: a visit feed write without -ItemKey is refused' { Write-MggRows -Store $script:S -Table 'Vv_T' -Rows @(@{ V = 'x' }) -LoadId $l1 } '*ItemKey*'
        Visit $l1 'a' 'a1', 'a2'
        Visit $l1 'b' 'b1'
        $null = Set-MggVisitItem -Store $script:S -Feed 'visit-v' -ItemKey 'c' -Outcome Error -LoadId $l1 -Error 'x' -NowUtc $t0
        Complete-MggLoad -Store $script:S -LoadId $l1 -Status Partial -NowUtc $t0
        CheckEq 'visit view: rows of each item''s last successful load' (Shown) 'a1,a2,b1'
        CheckEq 'visit view: _ItemKey is stored' (Q1 'SELECT COUNT(*) FROM Vv_T WHERE _ItemKey = ''a''') '2'
        CheckEq 'visit view: a Partial load still shows its successful items (the item decides, not the load)' (Q1 'SELECT COUNT(*) FROM Vv_T_Current WHERE _LoadId = @id' @{ id = $l1 }) '3'

        $l2 = Start-MggLoad -Store $script:S -Feed 'visit-v' -NowUtc $t0
        Visit $l2 'a' 'a3'
        Visit $l2 'b' 'b2-not-done' -Outcome Error
        Complete-MggLoad -Store $script:S -LoadId $l2 -Status Partial -NowUtc $t0
        CheckEq 'visit view: a revisited item shows only its new rows; a failed visit keeps the old ones' (Shown) 'a3,b1'
        CheckEq 'visit view: the rows of the failed visit are in the landing table (control)' (Q1 'SELECT COUNT(*) FROM Vv_T WHERE V = ''b2-not-done''') '1'

        CheckThrows 'visit view: rows and state are one transaction' {
            Use-MggTransaction -Store $script:S -Script {
                $null = Write-MggRows -Store $script:S -Table 'Vv_T' -Rows @(@{ V = 'lost' }) -LoadId $l2 -ItemKey 'c'
                $null = Set-MggVisitItem -Store $script:S -Feed 'visit-v' -ItemKey 'c' -Outcome Done -LoadId $l2
                throw 'power cut'
            }
        } '*power cut*'
        Check 'visit view: after the rollback neither rows nor state changed' ((Q1 'SELECT COUNT(*) FROM Vv_T WHERE V = ''lost''') -eq 0 -and (Item 'visit-v' 'c').Status -ceq 'Queued') (Item 'visit-v' 'c' | ConvertTo-Json -Compress)

        # Sync: Gone hides, coming back shows again, new keys are added
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys 'a', 'c' -NowUtc $t0
        Check 'sync: a key no longer returned is Gone' ($sync.Added -eq 0 -and $sync.Gone -eq 1) "Added $($sync.Added) Gone $($sync.Gone)"
        CheckEq 'sync: Present = 0 on that item only' ((@(Q 'SELECT ItemKey, Present FROM VisitItem WHERE Feed = ''visit-v'' ORDER BY ItemKey') | ForEach-Object { "$($_.ItemKey)=$($_.Present)" }) -join ',') 'a=1,b=0,c=1'
        CheckEq 'visit view: an item with Present = 0 is hidden' (Shown) 'a3'
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys 'a', 'c' -NowUtc $t0
        Check 'sync: the same keys again: nothing Added, nothing Gone' ($sync.Added -eq 0 -and $sync.Gone -eq 0) "Added $($sync.Added) Gone $($sync.Gone)"
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys 'a', 'b', 'c', 'd' -NowUtc $t0.AddHours(1)
        Check 'sync: a returning key is not Added, a new one is' ($sync.Added -eq 1 -and $sync.Gone -eq 0) "Added $($sync.Added) Gone $($sync.Gone)"
        $b = Item 'visit-v' 'b'
        Check 'sync: the returning item is present again and keeps its state' ($b.Present -eq 1 -and $b.LastLoadId -eq $l1 -and $b.FirstSeenUtc -ceq (Z $t0)) ($b | ConvertTo-Json -Compress)
        $d = Item 'visit-v' 'd'
        CheckEq 'sync: the new item is Queued and due at the time of the sync' "$($d.Status)|$($d.DueUtc)|$($d.Present)" "Queued|$(Z $t0.AddHours(1))|1"
        CheckEq 'visit view: the returning item is shown again' (Shown) 'a3,b1'
        CheckEq 'sync: the work table is empty afterwards' (Q1 'SELECT COUNT(*) FROM VisitKeyStage') '0'
        CheckEq 'sync: items of other feeds are not touched' (Q1 'SELECT COUNT(*) FROM VisitItem WHERE Feed = ''visit-d'' AND Present = 1') '4'
        $sync = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys @() -NowUtc $t0
        Check 'sync: no keys at all: every present item is Gone' ($sync.Added -eq 0 -and $sync.Gone -eq 4 -and (Shown) -eq '') "Added $($sync.Added) Gone $($sync.Gone)"
        $null = Sync-MggVisitItems -Store $script:S -Feed 'visit-v' -Keys 'a', 'b', 'c', 'd' -NowUtc $t0
        CheckThrows 'sync: unknown feed' { Sync-MggVisitItems -Store $script:S -Feed 'no-such' -Keys 'a' } '*Unknown feed*'

        # a second table of the same feed has its own view
        $l3 = Start-MggLoad -Store $script:S -Feed 'visit-v' -NowUtc $t0
        Use-MggTransaction -Store $script:S -Script {
            $null = Write-MggRows -Store $script:S -Table 'Vv_T' -Rows @(@{ V = 'c1' }) -LoadId $l3 -ItemKey 'c'
            $null = Write-MggRows -Store $script:S -Table 'Vv_State' -Rows @(@{ State = 'Ok' }) -LoadId $l3 -ItemKey 'c'
            $null = Set-MggVisitItem -Store $script:S -Feed 'visit-v' -ItemKey 'c' -Outcome Done -LoadId $l3 -NowUtc $t0
        }
        Complete-MggLoad -Store $script:S -LoadId $l3 -Status Complete -NowUtc $t0
        CheckEq 'visit view: every table of the feed has a view' ((@(Update-MggCurrentView -Store $script:S -Feed 'visit-v') | Sort-Object) -join ',') 'Vv_State_Current,Vv_T_Current'
        CheckEq 'visit view: second table' (Q1 'SELECT State FROM Vv_State_Current WHERE _ItemKey = ''c''') 'Ok'
        CheckEq 'visit view: after all visits' (Shown) 'a3,b1,c1'
    }

    # ------------------------------------------------------------ freshness views
    Section 'freshness' {
        $now = [datetime]::UtcNow
        Register-MggFeed -Store $script:S -Name 'fresh-new' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Fr_New'
        Register-MggFeed -Store $script:S -Name 'fresh-ok' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Fr_Ok'
        Register-MggFeed -Store $script:S -Name 'fresh-edge' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Fr_Edge'
        Register-MggFeed -Store $script:S -Name 'fresh-old' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Fr_Old'
        function Fresh { param([string]$Feed) @(Q 'SELECT * FROM Feed_Freshness WHERE Feed = @f' @{ f = $Feed })[0] }

        $f = Fresh 'fresh-new'
        Check 'Feed_Freshness: a feed that never ran is stale, nothing else known' ($f.IsStale -eq 1 -and $null -eq $f.LastCompleteLoadId -and $null -eq $f.AgeMinutes -and $null -eq $f.LastLoadStatus -and $null -eq $f.Rows) ($f | ConvertTo-Json -Compress)
        CheckEq 'Feed_Freshness: shape and cadence' "$($f.Shape)|$($f.CadenceMinutes)|$($f.Enabled)" 'sweep|60|1'

        $ok = Start-MggLoad -Store $script:S -Feed 'fresh-ok' -NowUtc $now.AddMinutes(-30)
        $null = Write-MggRows -Store $script:S -Table 'Fr_Ok' -Rows @(1..7 | ForEach-Object { @{ N = $_ } }) -LoadId $ok
        Complete-MggLoad -Store $script:S -LoadId $ok -Status Complete -NowUtc $now.AddMinutes(-28)
        $f = Fresh 'fresh-ok'
        CheckEq 'Feed_Freshness: last complete load, its start and end' "$($f.LastCompleteLoadId)|$($f.LastCompleteStartedUtc)|$($f.LastCompleteEndedUtc)" "$ok|$(Z $now.AddMinutes(-30))|$(Z $now.AddMinutes(-28))"
        Check 'Feed_Freshness: age in minutes since that start' ($f.AgeMinutes -ge 29 -and $f.AgeMinutes -le 31) "age $($f.AgeMinutes)"
        CheckEq 'Feed_Freshness: fresh within 2 x cadence' $f.IsStale 0
        CheckEq 'Feed_Freshness: rows of that load' $f.Rows 7
        CheckEq 'Feed_Freshness: last load status' "$($f.LastLoadId)|$($f.LastLoadStatus)" "$ok|Complete"
        CheckNull 'Feed_Freshness: no error' $f.LastLoadError

        $bad = Start-MggLoad -Store $script:S -Feed 'fresh-ok' -NowUtc $now.AddMinutes(-5)
        Complete-MggLoad -Store $script:S -LoadId $bad -Status Failed -Error 'boom' -NowUtc $now.AddMinutes(-4)
        $f = Fresh 'fresh-ok'
        CheckEq 'Feed_Freshness: a newer Failed load is the last load, with its error' "$($f.LastLoadId)|$($f.LastLoadStatus)|$($f.LastLoadError)|$($f.LastLoadStartedUtc)" "$bad|Failed|boom|$(Z $now.AddMinutes(-5))"
        Check 'Feed_Freshness: but not the last complete one' ($f.LastCompleteLoadId -eq $ok -and $f.Rows -eq 7 -and $f.AgeMinutes -ge 29) ($f | ConvertTo-Json -Compress)

        $edge = Start-MggLoad -Store $script:S -Feed 'fresh-edge' -NowUtc $now.AddMinutes(-110)
        Complete-MggLoad -Store $script:S -LoadId $edge -Status Complete -NowUtc $now.AddMinutes(-109)
        CheckEq 'Feed_Freshness: 110 minutes with cadence 60 is not stale' (Fresh 'fresh-edge').IsStale 0
        $old = Start-MggLoad -Store $script:S -Feed 'fresh-old' -NowUtc $now.AddMinutes(-130)
        Complete-MggLoad -Store $script:S -LoadId $old -Status Complete -NowUtc $now.AddMinutes(-129)
        $f = Fresh 'fresh-old'
        Check 'Feed_Freshness: 130 minutes with cadence 60 is stale' ($f.IsStale -eq 1 -and $f.AgeMinutes -ge 129 -and $f.AgeMinutes -le 131) ($f | ConvertTo-Json -Compress)
        Set-MggFeed -Store $script:S -Name 'fresh-old' -CadenceMinutes 200
        $f = Fresh 'fresh-old'
        CheckEq 'Feed_Freshness: the cadence override decides' "$($f.CadenceMinutes)|$($f.IsStale)" '200|0'
        CheckEq 'Feed_Freshness: one row per feed' (Q1 'SELECT COUNT(*) FROM Feed_Freshness') (Q1 'SELECT COUNT(*) FROM Feed')

        # Visit_Freshness
        Register-MggFeed -Store $script:S -Name 'fresh-v' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Fr_V' -KeysSql 'SELECT 1 AS ItemKey' -MaxAttempts 1
        Register-MggFeed -Store $script:S -Name 'fresh-v-empty' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Fr_V2' -KeysSql 'SELECT 1 AS ItemKey'
        $null = Sync-MggVisitItems -Store $script:S -Feed 'fresh-v' -Keys 'done1', 'done2', 'failed', 'parked', 'queued', 'gone' -NowUtc $t0
        $lv = Start-MggLoad -Store $script:S -Feed 'fresh-v' -NowUtc $t0
        $null = Set-MggVisitItem -Store $script:S -Feed 'fresh-v' -ItemKey 'gone' -Outcome Done -LoadId $lv -NowUtc $t0.AddMinutes(1)
        $null = Set-MggVisitItem -Store $script:S -Feed 'fresh-v' -ItemKey 'done1' -Outcome Done -LoadId $lv -NowUtc $t0.AddMinutes(20)
        $null = Set-MggVisitItem -Store $script:S -Feed 'fresh-v' -ItemKey 'done2' -Outcome Done -LoadId $lv -NowUtc $t0.AddMinutes(10)
        $null = Set-MggVisitItem -Store $script:S -Feed 'fresh-v' -ItemKey 'failed' -Outcome Fail -LoadId $lv -Error 'x' -NowUtc $t0
        $null = Set-MggVisitItem -Store $script:S -Feed 'fresh-v' -ItemKey 'parked' -Outcome Error -LoadId $lv -Error 'x' -NowUtc $t0
        Complete-MggLoad -Store $script:S -LoadId $lv -Status Partial -NowUtc $t0
        $null = Sync-MggVisitItems -Store $script:S -Feed 'fresh-v' -Keys 'done1', 'done2', 'failed', 'parked', 'queued' -NowUtc $t0
        $v = @(Q 'SELECT * FROM Visit_Freshness WHERE Feed = ''fresh-v''')[0]
        CheckEq 'Visit_Freshness: present, done, queued, failed, parked' "$($v.ItemsPresent)|$($v.ItemsDone)|$($v.ItemsQueued)|$($v.ItemsFailed)|$($v.ItemsParked)" '5|2|1|1|1'
        CheckEq 'Visit_Freshness: never succeeded' $v.ItemsNeverSucceeded 3
        CheckEq 'Visit_Freshness: oldest success among present items (the gone item is older and not counted)' $v.OldestSuccessUtc (Z $t0.AddMinutes(10))
        $v = @(Q 'SELECT * FROM Visit_Freshness WHERE Feed = ''fresh-v-empty''')
        Check 'Visit_Freshness: a visit feed without items is a row of zeros' ($v.Count -eq 1 -and $v[0].ItemsPresent -eq 0 -and $v[0].ItemsNeverSucceeded -eq 0 -and $null -eq $v[0].OldestSuccessUtc) ($v | ConvertTo-Json -Compress)
        CheckEq 'Visit_Freshness: sweep feeds are not listed' (Q1 'SELECT COUNT(*) FROM Visit_Freshness WHERE Feed = ''fresh-ok''') '0'
    }

    # ------------------------------------------------------------ purge
    Section 'purge' {
        $now = [datetime]::UtcNow
        # sweep: A old Complete, B old Complete (current), C old Failed, D recent Failed
        Register-MggFeed -Store $script:S -Name 'purge-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Pg_S'
        $ids = @{}
        foreach ($spec in @(@('A', -100, 'Complete', 3), @('B', -90, 'Complete', 2), @('C', -80, 'Failed', 4), @('D', -1, 'Failed', 1))) {
            $id = Start-MggLoad -Store $script:S -Feed 'purge-s' -NowUtc $now.AddDays($spec[1])
            $null = Write-MggRows -Store $script:S -Table 'Pg_S' -Rows @(1..$spec[3] | ForEach-Object { @{ L = $spec[0]; N = $_ } }) -LoadId $id
            Complete-MggLoad -Store $script:S -LoadId $id -Status $spec[2] -NowUtc $now.AddDays($spec[1])
            $ids[$spec[0]] = $id
        }
        # visit: x visited in an old load and again in a later old load; y only in the first; z visited, then gone
        Register-MggFeed -Store $script:S -Name 'purge-v' -Shape visit -Connector spo -CadenceMinutes 100 -Tables 'Pg_V' -KeysSql 'SELECT 1 AS ItemKey'
        $null = Sync-MggVisitItems -Store $script:S -Feed 'purge-v' -Keys 'x', 'y', 'z' -NowUtc $now.AddDays(-100)
        $v1 = Start-MggLoad -Store $script:S -Feed 'purge-v' -NowUtc $now.AddDays(-100)
        foreach ($k in 'x', 'y', 'z') {
            $null = Write-MggRows -Store $script:S -Table 'Pg_V' -Rows @(@{ V = "$k-old-1" }, @{ V = "$k-old-2" }) -LoadId $v1 -ItemKey $k
            $null = Set-MggVisitItem -Store $script:S -Feed 'purge-v' -ItemKey $k -Outcome Done -LoadId $v1 -NowUtc $now.AddDays(-100)
        }
        Complete-MggLoad -Store $script:S -LoadId $v1 -Status Complete -NowUtc $now.AddDays(-100)
        $v2 = Start-MggLoad -Store $script:S -Feed 'purge-v' -NowUtc $now.AddDays(-90)
        $null = Write-MggRows -Store $script:S -Table 'Pg_V' -Rows @(@{ V = 'x-new' }) -LoadId $v2 -ItemKey 'x'
        $null = Set-MggVisitItem -Store $script:S -Feed 'purge-v' -ItemKey 'x' -Outcome Done -LoadId $v2 -NowUtc $now.AddDays(-90)
        Complete-MggLoad -Store $script:S -LoadId $v2 -Status Complete -NowUtc $now.AddDays(-90)
        $null = Sync-MggVisitItems -Store $script:S -Feed 'purge-v' -Keys 'x', 'y'

        $views = @(Q 'SELECT name FROM sqlite_master WHERE type = ''view'' AND name LIKE ''%\_Current'' ESCAPE ''\'' ORDER BY name' | ForEach-Object { $_.name })
        $before = @{}
        foreach ($v in $views) { $before[$v] = Snapshot $v }
        $ledger = Q1 'SELECT COUNT(*) FROM "Load"'
        CheckEq 'purge: sweep rows before' (Q1 'SELECT COUNT(*) FROM Pg_S') '10'
        CheckEq 'purge: visit rows before' (Q1 'SELECT COUNT(*) FROM Pg_V') '7'
        CheckEq 'purge: the sweep view shows the old load B (control)' (Q1 'SELECT COUNT(*) FROM Pg_S_Current WHERE L = ''B''') '2'

        $kept = Remove-MggOldLoads -Store $script:S -KeepDays 3650
        CheckEq 'purge: nothing is older than 3650 days' $kept 0
        $removed = Remove-MggOldLoads -Store $script:S -KeepDays 30
        Check 'purge: returns the rows deleted' ($removed -ge 11) "removed $removed"
        CheckEq 'purge: sweep keeps the current load B and the recent load D' ((@(Q 'SELECT L, COUNT(*) AS N FROM Pg_S GROUP BY L ORDER BY L') | ForEach-Object { "$($_.L)=$($_.N)" }) -join ',') 'B=2,D=1'
        CheckEq 'purge: visit keeps each present item''s last successful load' ((@(Q 'SELECT V FROM Pg_V ORDER BY V') | ForEach-Object { $_.V }) -join ',') 'x-new,y-old-1,y-old-2'
        $same = $true; $diff = ''
        foreach ($v in $views) { if ((Snapshot $v) -cne $before[$v]) { $same = $false; $diff += " $v" } }
        Check "purge: no row any _Current view shows was removed ($($views.Count) views compared)" ($same -and $views.Count -ge 6) "changed:$diff"
        CheckEq 'purge: the ledger is kept' (Q1 'SELECT COUNT(*) FROM "Load"') $ledger
        CheckEq 'purge: a second run removes nothing' (Remove-MggOldLoads -Store $script:S -KeepDays 30) 0
    }

    # ------------------------------------------------------------ operator functions of the console (docs\console.md)
    Section 'requeue' {
        Register-MggFeed -Store $script:S -Name 'rq-v' -Shape visit -Connector spo -CadenceMinutes 60 -Tables 'Rq_V' -KeysSql 'SELECT 1 AS ItemKey'
        Register-MggFeed -Store $script:S -Name 'rq-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Rq_S'
        $null = Sync-MggVisitItems -Store $script:S -Feed 'rq-v' -Keys 'a', 'b', 'c', 'd', 'gone' -NowUtc $t0
        $lid = Start-MggLoad -Store $script:S -Feed 'rq-v' -NowUtc $t0
        foreach ($k in 'a', 'b', 'gone') { $null = Set-MggVisitItem -Store $script:S -Feed 'rq-v' -ItemKey $k -Outcome Fail -LoadId $lid -Error 'locked' -NowUtc $t0 }
        1..3 | ForEach-Object { $null = Set-MggVisitItem -Store $script:S -Feed 'rq-v' -ItemKey 'c' -Outcome Error -LoadId $lid -Error 'http 500' -NowUtc $t0 }
        $null = Set-MggVisitItem -Store $script:S -Feed 'rq-v' -ItemKey 'd' -Outcome Done -LoadId $lid -NowUtc $t0
        $null = Sync-MggVisitItems -Store $script:S -Feed 'rq-v' -Keys 'a', 'b', 'c', 'd' -NowUtc $t0
        CheckEq 'requeue: before, c is Parked with 3 attempts' "$((Item 'rq-v' 'c').Status)/$((Item 'rq-v' 'c').Attempts)" 'Parked/3'
        $n = Reset-MggVisitItems -Store $script:S -Feed 'rq-v' -Status Failed -NowUtc $t0.AddHours(1)
        CheckEq 'requeue: Failed -> 2 items (the one no longer present is left alone)' $n 2
        CheckEq 'requeue: a is Queued, attempts 0, due at the given time' "$((Item 'rq-v' 'a').Status)/$((Item 'rq-v' 'a').Attempts)/$((Item 'rq-v' 'a').DueUtc)" "Queued/0/$(Z $t0.AddHours(1))"
        CheckEq 'requeue: the gone item stays Failed' (Item 'rq-v' 'gone').Status 'Failed'
        CheckEq 'requeue: Parked and Done items were not touched by the Failed requeue' "$((Item 'rq-v' 'c').Status)/$((Item 'rq-v' 'd').Status)" 'Parked/Done'
        CheckEq 'requeue: Parked -> 1 item, Queued, attempts 0' ((Reset-MggVisitItems -Store $script:S -Feed 'rq-v' -Status Parked) -as [int]) 1
        CheckEq 'requeue: c is Queued with attempts 0 and the error kept' "$((Item 'rq-v' 'c').Status)/$((Item 'rq-v' 'c').Attempts)/$((Item 'rq-v' 'c').Error)" 'Queued/0/http 500'
        CheckEq 'requeue: again -> 0 items' (Reset-MggVisitItems -Store $script:S -Feed 'rq-v' -Status Failed) 0
        CheckEq 'requeue: the requeued items are due (Get-MggDueVisitItems)' (@(Get-MggDueVisitItems -Store $script:S -Feed 'rq-v' -NowUtc $t0.AddHours(2)).Count) 3
        CheckThrows 'requeue: Done is not a status to requeue' { Reset-MggVisitItems -Store $script:S -Feed 'rq-v' -Status Done } '*'
        CheckThrows 'requeue: unknown feed' { Reset-MggVisitItems -Store $script:S -Feed 'nope' -Status Failed } '*Unknown feed*'
        CheckThrows 'requeue: a sweep feed has no items' { Reset-MggVisitItems -Store $script:S -Feed 'rq-s' -Status Failed } '*not a visit feed*'
    }

    Section 'set-feed cadence' {
        Set-MggFeed -Store $script:S -Name 'rq-s' -CadenceMinutes 120 -Enabled $false
        $f = Get-MggFeed -Store $script:S -Name 'rq-s'
        CheckEq 'set-feed: override 120, effective 120, disabled' "$($f.CadenceOverride)/$($f.EffectiveCadenceMinutes)/$($f.Enabled)" '120/120/0'
        Set-MggFeed -Store $script:S -Name 'rq-s' -ClearCadence
        $f = Get-MggFeed -Store $script:S -Name 'rq-s'
        Check 'set-feed: -ClearCadence removes the override (NULL), effective is the header value, Enabled unchanged' ($null -eq $f.CadenceOverride -and $f.EffectiveCadenceMinutes -eq 60 -and $f.Enabled -eq 0) "override=[$($f.CadenceOverride)] eff=$($f.EffectiveCadenceMinutes) en=$($f.Enabled)"
        Set-MggFeed -Store $script:S -Name 'rq-s' -CadenceMinutes 30
        Set-MggFeed -Store $script:S -Name 'rq-s' -CadenceMinutes 0
        CheckNull 'set-feed: -CadenceMinutes 0 clears it too' (Get-MggFeed -Store $script:S -Name 'rq-s').CadenceOverride
        Set-MggFeed -Store $script:S -Name 'rq-s' -Enabled $true
        CheckEq 'set-feed: -Enabled alone leaves the cadence alone' (Get-MggFeed -Store $script:S -Name 'rq-s').EffectiveCadenceMinutes 60
        CheckThrows 'set-feed: negative cadence' { Set-MggFeed -Store $script:S -Name 'rq-s' -CadenceMinutes -4 } '*Invalid cadence*'
        Register-MggFeed -Store $script:S -Name 'rq-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Rq_S'
        Set-MggFeed -Store $script:S -Name 'rq-s' -CadenceMinutes 15
        Register-MggFeed -Store $script:S -Name 'rq-s' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Rq_S'
        CheckEq 'set-feed: registering again keeps the override' (Get-MggFeed -Store $script:S -Name 'rq-s').CadenceOverride 15
    }

    Section 'meta, run requests, settings' {
        CheckNull 'meta: an unknown key is $null' (Get-MggMeta -Store $script:S -Key 'Nothing:here')
        Set-MggMeta -Store $script:S -Key 'Test:one' -Value 'a'; Set-MggMeta -Store $script:S -Key 'Test:one' -Value 'b'
        CheckEq 'meta: set twice keeps one row with the last value' "$(Get-MggMeta -Store $script:S -Key 'Test:one')/$(Q1 'SELECT COUNT(*) FROM Meta WHERE "Key" = ''Test:one''')" 'b/1'
        CheckEq 'meta: remove returns 1, then 0' "$(Remove-MggMeta -Store $script:S -Key 'Test:one')/$(Remove-MggMeta -Store $script:S -Key 'Test:one')" '1/0'
        $t = Set-MggRunRequest -Store $script:S -Feed 'rq-s' -NowUtc $t0
        $null = Set-MggRunRequest -Store $script:S -Feed 'rq-v' -NowUtc $t0.AddMinutes(1)
        $null = Set-MggRunRequest -Store $script:S -Feed 'rq-s' -NowUtc $t0.AddMinutes(2)
        $req = @(Get-MggRunRequest -Store $script:S)
        CheckEq 'run request: the time is returned and stored in Meta RunRequest:<feed>' "$t/$(Get-MggMeta -Store $script:S -Key 'RunRequest:rq-v')" "$(Z $t0)/$(Z $t0.AddMinutes(1))"
        CheckEq 'run request: one row per feed, the newest time wins' ((($req | Sort-Object Feed | ForEach-Object { "$($_.Feed)=$($_.RequestedUtc)" }) -join ',')) "rq-s=$(Z $t0.AddMinutes(2)),rq-v=$(Z $t0.AddMinutes(1))"
        CheckThrows 'run request: unknown feed' { Set-MggRunRequest -Store $script:S -Feed 'nope' } '*Unknown feed*'
        CheckEq 'run request: remove' "$(Remove-MggRunRequest -Store $script:S -Feed 'rq-s')/$(Remove-MggRunRequest -Store $script:S -Feed 'rq-s')/$(@(Get-MggRunRequest -Store $script:S).Count)" '1/0/1'
        $null = Remove-MggRunRequest -Store $script:S -Feed 'rq-v'

        CheckEq 'settings: none stored -> an empty object' (Get-MggFeedSetting -Store $script:S -Feed 'rq-s').Count 0
        Set-MggFeedSetting -Store $script:S -Feed 'rq-s' -Settings @{ keep = 'console'; extra = @('a', 'b'); when = '2025-01-02T03:04:05Z' }
        $o = Get-MggFeedSetting -Store $script:S -Feed 'rq-s'
        CheckEq 'settings: stored as JSON in Meta Setting:<feed>, read back; a date-like text stays text' "$($o.keep)/$(@($o.extra).Count)/$($o.when)" 'console/2/2025-01-02T03:04:05Z'
        $m = Merge-MggSetting -Config @{ keep = 'config'; only = 'c' } -Console $o
        CheckEq 'settings: merge, the console wins key by key, config keys remain' "$($m.keep)/$($m.only)/$(@($m.extra).Count)" 'console/c/2'
        CheckEq 'settings: merge does not change its inputs' (@{ keep = 'config' }).keep 'config'
        CheckEq 'settings: merge of nothing' (Merge-MggSetting).Count 0
        Set-MggFeedSetting -Store $script:S -Feed 'rq-s' -Settings @{ other = 1 }
        CheckEq 'settings: a second set replaces the first' ((Get-MggFeedSetting -Store $script:S -Feed 'rq-s').Keys -join ',') 'other'
        CheckThrows 'settings: larger than 16 KB' { Set-MggFeedSetting -Store $script:S -Feed 'rq-s' -Settings @{ big = ('x' * 17000) } } '*16 KB*'
        CheckEq 'settings: the refused write left the old object' ((Get-MggFeedSetting -Store $script:S -Feed 'rq-s').Keys -join ',') 'other'
        CheckThrows 'settings: unknown feed' { Set-MggFeedSetting -Store $script:S -Feed 'nope' -Settings @{ a = 1 } } '*Unknown feed*'
        Set-MggFeedSetting -Store $script:S -Feed 'rq-s' -Settings @{}
        CheckEq 'settings: an empty object clears: no Meta row, empty result' "$(Q1 'SELECT COUNT(*) FROM Meta WHERE "Key" = ''Setting:rq-s''')/$((Get-MggFeedSetting -Store $script:S -Feed 'rq-s').Count)" '0/0'
        Set-MggMeta -Store $script:S -Key 'Setting:rq-s' -Value '[1,2]'
        CheckThrows 'settings: stored text that is not an object' { Get-MggFeedSetting -Store $script:S -Feed 'rq-s' } '*not a JSON object*'
        $null = Remove-MggMeta -Store $script:S -Key 'Setting:rq-s'

        # ---- the seam: engine reads and writes through store functions (no SQL outside this module)
        $tl = @(Get-MggTableList -Store $script:S -Name 'meta')
        CheckEq 'seam: Get-MggTableList finds a table in any case, spelled as the store has it' "$($tl.Count)/$($tl[0].Name)/$($tl[0].Type)" '1/Meta/table'
        CheckEq 'seam: Get-MggTableList finds a view' (@(Get-MggTableList -Store $script:S -Name 'feed_freshness')[0].Type) 'view'
        CheckEq 'seam: Get-MggTableList of an unknown name is empty' @(Get-MggTableList -Store $script:S -Name 'NoSuchThing').Count 0
        Check 'seam: Get-MggTableList without a name lists tables and views' (@(Get-MggTableList -Store $script:S).Count -gt 10)
        CheckEq 'seam: Test-MggObject -Type any: table, view, neither' "$(Test-MggObject -Store $script:S -Name 'meta' -Type any)/$(Test-MggObject -Store $script:S -Name 'Feed_Freshness' -Type any)/$(Test-MggObject -Store $script:S -Name 'nope' -Type any)" 'True/True/False'
        CheckEq 'seam: Test-MggObject keeps its type: a view is not a table' "$(Test-MggObject -Store $script:S -Name 'Feed_Freshness' -Type table)/$(Test-MggObject -Store $script:S -Name 'Feed_Freshness' -Type view)" 'False/True'
        CheckEq 'seam: Get-MggTableColumns lists the columns in order' ((Get-MggTableColumns -Store $script:S -Name 'Meta') -join ',') 'Key,Value'
        CheckEq 'seam: Get-MggRowCount' (Get-MggRowCount -Store $script:S -Table 'Meta') ([int](Q1 'SELECT COUNT(*) FROM Meta'))
        CheckThrows 'seam: a table name with a quote is refused' { Get-MggRowCount -Store $script:S -Table 'a]b' } '*Invalid table*'
        CheckThrows 'seam: Assert-MggReadable throws for a missing object' { Assert-MggReadable -Store $script:S -Name 'NoSuchThing' } '*no such table*'
        Assert-MggReadable -Store $script:S -Name 'Feed_Freshness'
        Check 'seam: Assert-MggReadable passes for a view' $true

        Set-MggMeta -Store $script:S -Key 'Seam:a' -Value '1'
        Set-MggMeta -Store $script:S -Key 'Seam:b' -Value '2'
        CheckEq 'seam: Get-MggMetaList by prefix' ((Get-MggMetaList -Store $script:S -Prefix 'Seam:' | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ',') 'Seam:a=1,Seam:b=2'
        $null = Remove-MggMeta -Store $script:S -Key 'Seam:a'; $null = Remove-MggMeta -Store $script:S -Key 'Seam:b'

        $rd = Get-MggRowReader -Store $script:S -Table 'Meta' -Columns 'Key', 'Value' -Limit 1
        try { $n = 0; while ($rd.Reader.Read()) { $n++ }; CheckEq 'seam: Get-MggRowReader honours -Limit' $n 1 } finally { $rd.Dispose() }
        CheckThrows 'seam: Get-MggRowReader refuses a column name with a quote' { Get-MggRowReader -Store $script:S -Table 'Meta' -Columns 'a"b' } '*Invalid column*'

        # setup rows
        $null = Sync-MggSetupRows -Store $script:S -Rows @(@{ setupName = 'seam'; source = 'seam-src'; propertyKey = 'K1'; outputName = 'Out1' }, @{ setupName = 'seam'; source = 'seam-src'; propertyKey = 'K2'; outputName = 'Out2' })
        CheckEq 'seam: Sync-MggSetupRows inserts' ((Get-MggSetupRow -Store $script:S -Source 'seam-src' | ForEach-Object { $_.PropertyKey }) -join ',') 'K1,K2'
        CheckEq 'seam: Test-MggSetupRow by key and by output name (any case)' "$(Test-MggSetupRow -Store $script:S -Source 'seam-src' -PropertyKey 'K1')/$(Test-MggSetupRow -Store $script:S -Source 'seam-src' -OutputName 'out2')/$(Test-MggSetupRow -Store $script:S -Source 'seam-src' -PropertyKey 'K9')" 'True/True/False'
        CheckEq 'seam: Set-MggSetupEnabled returns the rows changed' "$(Set-MggSetupEnabled -Store $script:S -Source 'seam-src' -PropertyKey 'K2' -Enabled $false)/$(Set-MggSetupEnabled -Store $script:S -Source 'seam-src' -PropertyKey 'nope' -Enabled $true)" '1/0'
        CheckEq 'seam: Get-MggSetupRow -EnabledOnly drops the switched-off row' ((Get-MggSetupRow -Store $script:S -Source 'seam-src' -EnabledOnly | ForEach-Object { $_.PropertyKey }) -join ',') 'K1'
        $null = Sync-MggSetupRows -Store $script:S -Rows @(@{ setupName = 'seam'; source = 'seam-src'; propertyKey = 'K1'; outputName = 'Out1' })
        CheckEq 'seam: Sync-MggSetupRows deletes what left the list, keeps Enabled' ((Get-MggSetupRow -Store $script:S -Source 'seam-src' | ForEach-Object { "$($_.PropertyKey)/$($_.Enabled)" }) -join ',') 'K1/1'
        Add-MggSetupRow -Store $script:S -SetupName 'console' -Source 'seam-src' -PropertyKey 'K3' -OutputName 'Out3'
        CheckEq 'seam: Add-MggSetupRow, Get-MggSetupSource' "$((Get-MggSetupRow -Store $script:S -Source 'seam-src').Count)/$((Get-MggSetupSource -Store $script:S) -contains 'seam-src')" '2/True'

        # pivot view and setup table, built and run by the store
        $null = Use-MggTransaction -Store $script:S -Script {
            $null = Invoke-MggNonQuery -Store $script:S -Sql 'CREATE TABLE Seam_Bag_Current (SiteId TEXT, PropertyKey TEXT, PropertyValue TEXT)'
            $null = Invoke-MggNonQuery -Store $script:S -Sql "INSERT INTO Seam_Bag_Current VALUES ('s1', 'K1', 'v1'), ('s1', 'K3', 'v3'), ('s1', 'Other', 'x')"
        }
        Set-MggPivotView -Store $script:S -ViewName 'Seam_Bag_Wide' -SourceTable 'Seam_Bag_Current' -KeyColumns 'SiteId' -NameColumn 'PropertyKey' -ValueColumn 'PropertyValue' -Setup @(Get-MggSetupRow -Store $script:S -Source 'seam-src' -EnabledOnly)
        $w = @(Invoke-MggQuery -Store $script:S -Sql 'SELECT * FROM Seam_Bag_Wide')
        CheckEq 'seam: Set-MggPivotView makes the view' "$($w.Count)/$($w[0].Out1)/$($w[0].Out3)" '1/v1/v3'
        $u = @(Get-MggUnlistedSetupKey -Store $script:S -Table 'Seam_Bag_Current' -NameColumn 'PropertyKey' -CountColumn 'SiteId' -Source 'seam-src')
        CheckEq 'seam: Get-MggUnlistedSetupKey lists keys with no setup row' "$($u.Count)/$($u[0].PropertyKey)/$($u[0].Sites)" '1/Other/1'
        CheckThrows 'seam: Get-MggPivotViewSql refuses a bad view name' { Get-MggPivotViewSql -ViewName 'a b' -SourceTable 'T' -KeyColumns 'K' -NameColumn 'N' -ValueColumn 'V' } '*Invalid view name*'
        Remove-MggView -Store $script:S -Name 'Seam_Bag_Wide'
        CheckEq 'seam: Remove-MggView' (Test-MggObject -Store $script:S -Name 'Seam_Bag_Wide' -Type view) $false
        CheckThrows 'seam: Remove-MggView refuses a name with a quote' { Remove-MggView -Store $script:S -Name 'a"b' } '*Invalid view*'

        $rows = @([pscustomobject]@{ A = '1'; B = 'x' }, [pscustomobject]@{ A = ''; B = '' }, [pscustomobject]@{ A = '2'; B = '' })
        CheckEq 'seam: New-MggSetupTable returns the rows written (an empty line is skipped)' (New-MggSetupTable -Store $script:S -Table 'Setup_Seam' -Columns 'A', 'B' -Rows $rows -MetaKey 'SetupTable:Seam' -MetaValue 'h1') 2
        CheckEq 'seam: New-MggSetupTable keeps the hash and NULL for an empty cell' "$(Get-MggMeta -Store $script:S -Key 'SetupTable:Seam')/$(Q1 'SELECT COUNT(*) FROM Setup_Seam WHERE B IS NULL')" 'h1/1'

        # publish bookkeeping and loads
        Check 'seam: Get-MggLoadList newest first, -Limit' (@(Get-MggLoadList -Store $script:S -Limit 1).Count -le 1)
        CheckEq 'seam: Get-MggNewestLoadStart is the newest StartedUtc' (Get-MggNewestLoadStart -Store $script:S) (Q1 'SELECT MAX(StartedUtc) FROM "Load"')
        CheckEq 'seam: Get-MggFeedTable by table' (@(Get-MggFeedTable -Store $script:S -Table 'Sink_T')[0].Feed) 'sink-a'
        CheckEq 'seam: Get-MggFreshness one feed' "$(@(Get-MggFreshness -Store $script:S -Kind Feed -Feed 'sink-a').Count)/$(@(Get-MggFreshness -Store $script:S -Kind Feed -Feed 'nope').Count)" '1/0'
        Check 'seam: Get-MggFreshness summary and visit and publish read' ($null -ne (Get-MggFreshness -Store $script:S -Kind Feed -Summary) -and @(Get-MggFreshness -Store $script:S -Kind Publish -Summary).Count -ge 0 -and @(Get-MggFreshness -Store $script:S -Kind Visit -Summary).Count -ge 0)
        Register-MggFeed -Store $script:S -Name 'seam-pub' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Seam_Pub'
        $l1 = Start-MggLoad -Store $script:S -Feed 'seam-pub'; Complete-MggLoad -Store $script:S -LoadId $l1 -Status Complete -Rows 0
        $l2 = Start-MggLoad -Store $script:S -Feed 'seam-pub'; Complete-MggLoad -Store $script:S -LoadId $l2 -Status Complete -Rows 0
        CheckEq 'seam: Get-MggLoadList by feed and status, newest first' ((Get-MggLoadList -Store $script:S -Feed 'seam-pub' -Status 'Complete' | ForEach-Object { $_.LoadId }) -join ',') "$l2,$l1"
        CheckEq 'seam: Get-MggLoadList -Limit 1 is the newest load' (@(Get-MggLoadList -Store $script:S -Feed 'seam-pub' -Limit 1)[0].LoadId) $l2
        CheckEq 'seam: Get-MggPublish has no row yet' @(Get-MggPublish -Store $script:S -LoadId $l1).Count 0
        Set-MggPublishPending -Store $script:S -LoadId $l1 -Feed 'seam-pub' -Provider 'csv' -Attempts 0 -NowUtc '2025-01-01T00:00:00Z'
        Set-MggPublishPending -Store $script:S -LoadId $l1 -Feed 'seam-pub' -Provider 'csv' -Attempts 2 -NowUtc '2025-01-01T00:01:00Z'
        $g = @(Get-MggPublish -Store $script:S -LoadId $l1)
        CheckEq 'seam: Set-MggPublishPending inserts, then updates the same row' "$($g.Count)/$($g[0].Status)/$($g[0].Attempts)/$($g[0].Provider)" '1/Pending/2/csv'
        $owed = @(Get-MggPublishOwedLoad -Store $script:S -Feed 'seam-pub' -AfterLoadId 0 -AltStatus 'Complete')
        CheckEq 'seam: Get-MggPublishOwedLoad: both loads, the first has its Pending row' "$($owed.Count)/$($owed[0].PStatus)/$($null -eq $owed[1].PLoad)" '2/Pending/True'
        Add-MggPublishPending -Store $script:S -LoadId $l2 -Feed 'seam-pub' -Provider 'csv' -NowUtc '2025-01-01T00:02:00Z'
        CheckEq 'seam: Set-MggPublishSuperseded: older owed loads, count returned' "$(Set-MggPublishSuperseded -Store $script:S -Feed 'seam-pub' -BeforeLoadId $l2 -NowUtc '2025-01-01T00:03:00Z')/$((Get-MggPublish -Store $script:S -LoadId $l1).Status)" '1/Superseded'
        Set-MggPublishFailed -Store $script:S -LoadId $l2 -ErrorText 'boom' -NowUtc '2025-01-01T00:04:00Z'
        $g = @(Get-MggPublish -Store $script:S -LoadId $l2)
        CheckEq 'seam: Set-MggPublishFailed counts an attempt and keeps the error' "$($g[0].Status)/$($g[0].Attempts)/$($g[0].Error)" 'Failed/1/boom'
        Set-MggPublishComplete -Store $script:S -LoadId $l2 -Rows 7 -NowUtc '2025-01-01T00:05:00Z'
        $g = @(Get-MggPublish -Store $script:S -LoadId $l2)
        CheckEq 'seam: Set-MggPublishComplete' "$($g[0].Status)/$($g[0].Rows)" 'Complete/7'

        CheckEq 'seam: Initialize-MggSetupTable creates an empty table, all TEXT' "$(Initialize-MggSetupTable -Store $script:S -Table 'Setup_Init' -Columns 'A', 'B')/$(Q1 'SELECT COUNT(*) FROM Setup_Init')/$(Q1 "SELECT GROUP_CONCAT(type) FROM pragma_table_info('Setup_Init')")" 'created/0/TEXT,TEXT'
        $null = Invoke-MggNonQuery -Store $script:S -Sql "INSERT INTO Setup_Init (A, B) VALUES ('x', 'y')"
        CheckEq 'seam: Initialize-MggSetupTable adds a declared column a table that exists lacks (TEXT, NULL), keeps its row' "$(Initialize-MggSetupTable -Store $script:S -Table 'Setup_Init' -Columns 'A', 'B', 'C')/$(Q1 'SELECT COUNT(*) FROM Setup_Init')/$(Q1 "SELECT COUNT(*) FROM pragma_table_info('Setup_Init')")/$(Q1 'SELECT COUNT(*) FROM Setup_Init WHERE C IS NULL AND A = ''x''')" 'extended/1/3/1'
        CheckEq 'seam: Initialize-MggSetupTable on a table that has every declared column leaves it alone' "$(Initialize-MggSetupTable -Store $script:S -Table 'Setup_Init' -Columns 'A', 'C')/$(Q1 "SELECT COUNT(*) FROM pragma_table_info('Setup_Init')")" 'exists/3'
        CheckThrows 'seam: Initialize-MggSetupTable refuses an unsafe name' { Initialize-MggSetupTable -Store $script:S -Table 'Setup_[x' -Columns 'A' } '*Invalid*'

        # ---- empty landing tables (Initialize-MggLandingTable): a report can read a table before its feed has written a row
        $ph = 'seam-ph'
        CheckEq 'landing: Initialize-MggLandingTable creates the table' (Initialize-MggLandingTable -Store $script:S -Table 'Ph_One' -Columns 'Id', 'Name', 'Count', 'Extra') 'created'
        CheckEq 'landing: the table has the engine columns and the declared ones' ((Get-MggTableColumns -Store $script:S -Name 'Ph_One') -join ',') '_RowId,_LoadId,_ItemKey,_CollectedUtc,Id,Name,Count,Extra'
        CheckEq 'landing: Ph_One_Current is readable, no row, has the declared columns' ((Get-MggTableColumns -Store $script:S -Name 'Ph_One_Current') -join ',') '_RowId,_LoadId,_ItemKey,_CollectedUtc,Id,Name,Count,Extra'
        CheckEq 'landing: no row, no owner' "$(Q1 'SELECT COUNT(*) FROM Ph_One_Current')/$(Q1 "SELECT COUNT(*) FROM FeedTable WHERE TableName = 'Ph_One'")" '0/0'
        Check 'landing: it is a placeholder' (Test-MggLandingPlaceholder -Store $script:S -Table 'Ph_One')
        CheckEq 'landing: again with the same columns: exists' (Initialize-MggLandingTable -Store $script:S -Table 'ph_one' -Columns 'id', 'Name') 'exists'
        CheckEq 'landing: a column the placeholder lacks is added to it (another report)' "$(Initialize-MggLandingTable -Store $script:S -Table 'Ph_One' -Columns 'Name', 'Later')/$((Get-MggTableColumns -Store $script:S -Name 'Ph_One_Current') -join ',')" 'extended/_RowId,_LoadId,_ItemKey,_CollectedUtc,Id,Name,Count,Extra,Later'
        CheckThrows 'landing: an engine table name is refused' { Initialize-MggLandingTable -Store $script:S -Table 'Feed' -Columns 'A' } '*engine table*'
        CheckThrows 'landing: a name ending _Current is refused' { Initialize-MggLandingTable -Store $script:S -Table 'Ph_X_Current' -Columns 'A' } '*_Current*'
        CheckThrows 'landing: a column name twice is refused' { Initialize-MggLandingTable -Store $script:S -Table 'Ph_Dup' -Columns 'A', 'a' } '*twice*'
        # a table that exists is left alone: a real landing table, and a table with a row
        Register-MggFeed -Store $script:S -Name 'ph-real' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ph_Real'
        $lr = Start-MggLoad -Store $script:S -Feed 'ph-real'; $null = Write-MggRows -Store $script:S -Table 'Ph_Real' -Rows @(@{ Id = 'a' }) -LoadId $lr; Complete-MggLoad -Store $script:S -LoadId $lr -Status Complete
        CheckEq 'landing: a real landing table keeps its rows; a declared column it lacks is added (NULL), its _Current view shows it' "$(Initialize-MggLandingTable -Store $script:S -Table 'Ph_Real' -Columns 'Id', 'Other')/$((Get-MggTableColumns -Store $script:S -Name 'Ph_Real') -join ',')/$(Q1 'SELECT COUNT(*) FROM Ph_Real')/$(Q1 'SELECT COUNT(*) FROM Ph_Real_Current WHERE Other IS NULL')" 'extended/_RowId,_LoadId,_ItemKey,_CollectedUtc,Id,Other/1/1'
        CheckEq 'landing: a real landing table that has every declared column is not touched' "$(Initialize-MggLandingTable -Store $script:S -Table 'Ph_Real' -Columns 'Id', 'Other')" 'exists'
        $null = Initialize-MggLandingTable -Store $script:S -Table 'Ph_Stray' -Columns 'Id'
        $null = Invoke-MggNonQuery -Store $script:S -Sql "INSERT INTO Ph_Stray (_LoadId, _CollectedUtc, Id) VALUES (1, 'x', 'a')"
        Check 'landing: a marked table that holds a row is no placeholder any more' (-not (Test-MggLandingPlaceholder -Store $script:S -Table 'Ph_Stray'))
        Register-MggFeed -Store $script:S -Name 'ph-stray' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ph_Stray'
        $ls = Start-MggLoad -Store $script:S -Feed 'ph-stray'
        CheckThrows 'landing: ... and the sink refuses it as before' { Write-MggRows -Store $script:S -Table 'Ph_Stray' -Rows @(@{ Id = 'b' }) -LoadId $ls } '*not a landing table of any feed*'
        Complete-MggLoad -Store $script:S -LoadId $ls -Status Failed -Error 'test'

        # sweep: the first load into the placeholder gives what a load into no table gives; the declared column it does not name stays
        Register-MggFeed -Store $script:S -Name 'ph-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ph_A' -Indexes @(@{ Table = 'Ph_A'; Columns = @('Id') })
        Register-MggFeed -Store $script:S -Name 'ph-b' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ph_B' -Indexes @(@{ Table = 'Ph_B'; Columns = @('Id') })
        $null = Initialize-MggLandingTable -Store $script:S -Table 'Ph_A' -Columns 'Id', 'Name', 'Count', 'Extra'
        $null = Sync-MggIndexes -Store $script:S -Feed 'ph-a'
        CheckEq 'landing: Sync-MggIndexes builds no declared index on a placeholder' (Q1 "SELECT COUNT(*) FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Ph_A' AND name LIKE 'IX_Ph_A_Key%'") 0
        foreach ($t in 'Ph_A', 'Ph_B') {
            $f = if ($t -eq 'Ph_A') { 'ph-a' } else { 'ph-b' }
            $l = Start-MggLoad -Store $script:S -Feed $f
            $null = Write-MggRows -Store $script:S -Table $t -Rows @(@{ Id = 'k1'; Name = 'one'; Count = 5 }, @{ Id = 'k2'; Name = 'two'; Count = 7 }) -LoadId $l
            Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
            $null = Sync-MggIndexes -Store $script:S -Feed $f
        }
        $typesA = Q1 "SELECT GROUP_CONCAT(name || ':' || type, ',') FROM pragma_table_info('Ph_A') WHERE name <> 'Extra'"
        $typesB = Q1 "SELECT GROUP_CONCAT(name || ':' || type, ',') FROM pragma_table_info('Ph_B')"
        CheckEq 'landing: columns and types are those of a table made by the load' $typesA $typesB
        CheckEq 'landing: the declared column the load did not name is there, empty, without a type' "$(Q1 "SELECT type FROM pragma_table_info('Ph_A') WHERE name = 'Extra'")/$(Q1 'SELECT COUNT(Extra) FROM Ph_A')" '/0'
        $ixA = (Q1 "SELECT GROUP_CONCAT(REPLACE(name, 'Ph_A', 'T'), ',') FROM (SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Ph_A' AND name LIKE 'IX_%' ORDER BY name)")
        $ixB = (Q1 "SELECT GROUP_CONCAT(REPLACE(name, 'Ph_B', 'T'), ',') FROM (SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Ph_B' AND name LIKE 'IX_%' ORDER BY name)")
        CheckEq 'landing: the indexes are those of a table made by the load (load index and declared key index)' $ixA $ixB
        CheckEq 'landing: the table is registered for the feed, the placeholder mark is gone' "$(Q1 "SELECT Feed FROM FeedTable WHERE TableName = 'Ph_A'")/$(Test-MggLandingPlaceholder -Store $script:S -Table 'Ph_A')/$(Get-MggMeta -Store $script:S -Key (Get-MggPlaceholderKey 'Ph_A'))" 'ph-a/False/'
        CheckEq 'landing: _Current shows the rows of the complete load' (Q1 "SELECT GROUP_CONCAT(Id || '=' || Count, ',') FROM (SELECT Id, Count FROM Ph_A_Current ORDER BY Id)") 'k1=5,k2=7'
        CheckEq 'landing: _Current is the view of the shape (newest complete load), not the placeholder view' ((Q1 "SELECT sql FROM sqlite_master WHERE name = 'Ph_A_Current'") -match 'MAX\(l\.LoadId\)') $true
        $l = Start-MggLoad -Store $script:S -Feed 'ph-a'
        $null = Write-MggRows -Store $script:S -Table 'Ph_A' -Rows @(@{ Id = 'k3'; Name = 'three'; Count = 9; Extra = 12 }) -LoadId $l
        Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
        CheckEq 'landing: a later load fills the kept column and the view shows the newest load only' (Q1 "SELECT GROUP_CONCAT(Id || '=' || Extra, ',') FROM Ph_A_Current") 'k3=12'

        # a sweep whose answer was empty: the table has the declared columns, so the views over it still read
        Register-MggFeed -Store $script:S -Name 'ph-empty' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ph_Empty'
        $null = Initialize-MggLandingTable -Store $script:S -Table 'Ph_Empty' -Columns 'Id', 'Name'
        $l = Start-MggLoad -Store $script:S -Feed 'ph-empty'
        CheckEq 'landing: an empty load writes no row' (Write-MggRows -Store $script:S -Table 'Ph_Empty' -Rows @() -LoadId $l) 0
        Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
        CheckEq 'landing: ... and the table keeps the declared columns, owned by the feed, view readable' "$((Get-MggTableColumns -Store $script:S -Name 'Ph_Empty_Current') -join ',')/$(Q1 'SELECT COUNT(*) FROM Ph_Empty_Current')/$(Q1 "SELECT Feed FROM FeedTable WHERE TableName = 'Ph_Empty'")" '_RowId,_LoadId,_ItemKey,_CollectedUtc,Id,Name/0/ph-empty'

        # delta: an empty baseline leaves the placeholder; the first load with rows makes the table of the shape (with _Removed and the identity index)
        Register-MggFeed -Store $script:S -Name 'ph-delta' -Shape delta -Connector graph -CadenceMinutes 60 -Tables 'Ph_D' -Identity @{ Ph_D = @('Id') }
        Register-MggFeed -Store $script:S -Name 'ph-delta2' -Shape delta -Connector graph -CadenceMinutes 60 -Tables 'Ph_D2' -Identity @{ Ph_D2 = @('Id') }
        $null = Initialize-MggLandingTable -Store $script:S -Table 'Ph_D' -Columns 'Id', 'Name'
        $l = Start-MggLoad -Store $script:S -Feed 'ph-delta' -Baseline
        CheckEq 'landing: a delta load with no row leaves the placeholder as it is' "$(Write-MggRows -Store $script:S -Table 'Ph_D' -Rows @() -LoadId $l)/$(Test-MggLandingPlaceholder -Store $script:S -Table 'Ph_D')" '0/True'
        Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
        foreach ($t in 'Ph_D', 'Ph_D2') {
            $f = if ($t -eq 'Ph_D') { 'ph-delta' } else { 'ph-delta2' }
            $l = Start-MggLoad -Store $script:S -Feed $f -Baseline
            $null = Write-MggRows -Store $script:S -Table $t -Rows @(@{ Id = 'g1'; Name = 'one' }, @{ Id = 'g2'; Name = 'two' }) -LoadId $l
            Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
            $l = Start-MggLoad -Store $script:S -Feed $f
            $null = Write-MggRows -Store $script:S -Table $t -Rows @(@{ Id = 'g2'; _Removed = 1 }, @{ Id = 'g3'; Name = 'three' }) -LoadId $l
            Complete-MggLoad -Store $script:S -LoadId $l -Status Complete
        }
        CheckEq 'landing: delta table: columns and types as a table made by the load' (Q1 "SELECT GROUP_CONCAT(name || ':' || type, ',') FROM pragma_table_info('Ph_D')") (Q1 "SELECT GROUP_CONCAT(name || ':' || type, ',') FROM pragma_table_info('Ph_D2')")
        CheckEq 'landing: delta table: indexes as a table made by the load' (Q1 "SELECT GROUP_CONCAT(REPLACE(name, 'Ph_D', 'T'), ',') FROM (SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Ph_D' AND name LIKE 'IX_%' ORDER BY name)") (Q1 "SELECT GROUP_CONCAT(REPLACE(name, 'Ph_D2', 'T'), ',') FROM (SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Ph_D2' AND name LIKE 'IX_%' ORDER BY name)")
        CheckEq 'landing: delta _Current: g1 and g3, g2 removed' (Q1 "SELECT GROUP_CONCAT(Id, ',') FROM (SELECT Id FROM Ph_D_Current ORDER BY Id)") 'g1,g3'

        # user SQL, routed through its two named functions
        CheckEq 'seam: Invoke-MggKeysQuery runs the collector SQL as written' (@(Invoke-MggKeysQuery -Store $script:S -Sql "SELECT 'a' AS ItemKey UNION SELECT 'b'").Count) 2
        CheckThrows 'seam: Invoke-MggKeysQuery passes the store error through' { Invoke-MggKeysQuery -Store $script:S -Sql 'SELECT ItemKey FROM NoSuchTable' } '*no such table*'
        Install-MggViewText -Store $script:S -Statements @('DROP VIEW IF EXISTS Seam_V;', 'CREATE VIEW Seam_V AS SELECT 1 AS One;')
        CheckEq 'seam: Install-MggViewText runs the statements as written' (Q1 'SELECT One FROM Seam_V') 1
        Remove-MggView -Store $script:S -Name 'Seam_V'
    }

    # ------------------------------------------------------------ the host of a load, the load summary, the host list
    Section 'hosts and load summary' {
        $machine = [Environment]::MachineName
        Register-MggFeed -Store $script:S -Name 'hs-a' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Hs_A'
        Register-MggFeed -Store $script:S -Name 'hs-b' -Shape visit -Connector graph -CadenceMinutes 60 -Tables 'Hs_B' -KeysSql 'SELECT 1 AS ItemKey'
        $now = [datetime]::UtcNow
        $a1 = Start-MggLoad -Store $script:S -Feed 'hs-a' -NowUtc $now.AddHours(-30); Complete-MggLoad -Store $script:S -LoadId $a1 -Status Complete -Rows 5 -NowUtc $now.AddHours(-30).AddSeconds(10)
        $a2 = Start-MggLoad -Store $script:S -Feed 'hs-a' -NowUtc $now.AddHours(-3); Complete-MggLoad -Store $script:S -LoadId $a2 -Status Failed -Error 'first failure' -NowUtc $now.AddHours(-3).AddSeconds(20)
        $a3 = Start-MggLoad -Store $script:S -Feed 'hs-a' -NowUtc $now.AddHours(-2); Complete-MggLoad -Store $script:S -LoadId $a3 -Status Partial -ItemsTotal 4 -ItemsDone 3 -ItemsFailed 1 -Error 'second failure' -NowUtc $now.AddHours(-2).AddSeconds(30)
        $a4 = Start-MggLoad -Store $script:S -Feed 'hs-a' -NowUtc $now.AddHours(-1); Complete-MggLoad -Store $script:S -LoadId $a4 -Status Complete -Rows 8 -NowUtc $now.AddHours(-1).AddSeconds(40)
        # a load made before the host was recorded: no host
        $null = Q 'INSERT INTO "Load" (Feed, Status, StartedUtc, EndedUtc, "Rows") VALUES (''hs-b'', ''Complete'', @s, @e, 1)' @{ s = (Z $now.AddDays(-3)); e = (Z $now.AddDays(-3).AddSeconds(5)) }
        $b1 = Start-MggLoad -Store $script:S -Feed 'hs-b' -NowUtc $now.AddMinutes(-5)
        $null = Q 'UPDATE "Load" SET Host = ''HOST-C'' WHERE LoadId = @i' @{ i = $a1 }

        # Load.Host
        CheckEq 'host: a load records the machine that started it' (Q1 'SELECT Host FROM "Load" WHERE LoadId = @i' @{ i = $a4 }) $machine
        CheckEq 'host: Get-MggLoadList carries Host (the loads of this machine)' (@(Get-MggLoadList -Store $script:S -Feed 'hs-a' | Where-Object { $_.Host -ceq $machine }).Count) 3
        CheckEq 'host: Get-MggLoadList says HOST-C for the load another machine made' (@(Get-MggLoadList -Store $script:S -Feed 'hs-a' | Where-Object { $_.Host -ceq 'HOST-C' }).Count) 1
        CheckNull 'host: a load made before the host was recorded has no host in the list' (@(Get-MggLoadList -Store $script:S -Feed 'hs-b' | Where-Object { $_.LoadId -ne $b1 })[0].Host)
        CheckEq 'host: Get-MggLoadStartByFeed has LastHost, the host of the newest load of the feed' (@(Get-MggLoadStartByFeed -Store $script:S | Where-Object { $_.Feed -eq 'hs-a' })[0].LastHost) $machine

        # Get-MggLoadSummary
        $since = Z $now.AddDays(-7); $since24 = Z $now.AddHours(-24)
        $fa = @(Get-MggLoadSummary -Store $script:S -Kind Feed -SinceUtc $since -Since24Utc $since24 | Where-Object { $_.Feed -eq 'hs-a' })[0]
        CheckEq 'summary: Feed kind: loads in the period and in the last 24 h' "$($fa.Loads)/$($fa.Loads24)" '4/3'
        CheckEq 'summary: Feed kind: complete, with item failures, failed' "$($fa.Complete)/$($fa.WithItemFailures)/$($fa.Failed)" '2/1/1'
        CheckEq 'summary: Feed kind: done and failed in the last 24 h (failed counts Partial too), none running' "$($fa.Done24)/$($fa.Failed24)/$($fa.Running)" '1/2/0'
        CheckEq 'summary: Feed kind: the newest failure (Partial counts), whatever its age, with its error' "$($fa.LastFailError)|$($fa.LastFailUtc)" ('second failure|' + (Z $now.AddHours(-2).AddSeconds(30)))
        CheckEq 'summary: Feed kind: the newest load of the feed, its status and its load id' "$($fa.LastStatus)/$($fa.LastLoadId)" "Complete/$a4"
        $fb = @(Get-MggLoadSummary -Store $script:S -Kind Feed -SinceUtc $since | Where-Object { $_.Feed -eq 'hs-b' })[0]
        CheckEq 'summary: Feed kind: a load still Running is counted as running; -Since24Utc defaults to -SinceUtc' "$($fb.Running)/$($fb.Loads)/$($fb.Loads24)/$($fb.LastStatus)" '1/2/2/Running'
        CheckNull 'summary: Feed kind: a feed that never failed has no LastFailUtc' $fb.LastFailUtc
        $shortWindow = @(Get-MggLoadSummary -Store $script:S -Kind Feed -SinceUtc (Z $now.AddHours(-26)) -Since24Utc $since24 | Where-Object { $_.Feed -eq 'hs-a' })[0]
        CheckEq 'summary: -SinceUtc limits the period counts but not the newest failure' "$($shortWindow.Loads)/$($shortWindow.LastFailError)" '3/second failure'
        $days = @(Get-MggLoadSummary -Store $script:S -Kind Day -SinceUtc $since | Where-Object { $_.Feed -eq 'hs-a' })
        CheckEq 'summary: Day kind: one row per feed and UTC day, loads and rows' (($days | Measure-Object Loads -Sum).Sum) 4
        CheckEq 'summary: Day kind: Day is yyyy-MM-dd' (@($days | Where-Object { $_.Day -notmatch '^\d{4}-\d\d-\d\d$' }).Count) 0
        $hosts = @(Get-MggLoadSummary -Store $script:S -Kind Host -SinceUtc $since)
        $mine = @(Get-MggLoadList -Store $script:S | Where-Object { $_.Host -ceq $machine -and $_.StartedUtc -ge $since })
        CheckEq 'summary: Host kind: loads per host (a load without host is a row with no host)' ((@($hosts | Where-Object { $_.Host -ceq $machine })[0]).Loads) $mine.Count
        CheckEq 'summary: Host kind: failed counts Failed and Partial' ((@($hosts | Where-Object { $_.Host -ceq $machine })[0]).Failed) @($mine | Where-Object { $_.Status -in 'Failed', 'Partial' }).Count
        CheckEq 'summary: Host kind: the other machine and the unknown one are rows of their own' "$((@($hosts | Where-Object { $_.Host -ceq 'HOST-C' })[0]).Loads)/$(@($hosts | Where-Object { $null -eq $_.Host }).Count)" '1/1'
        CheckThrows 'summary: a Kind it does not know is refused' { Get-MggLoadSummary -Store $script:S -Kind Nope -SinceUtc $since } '*Kind*'
        CheckEq 'summary: the contract lists it as optional' ((Get-MggStoreContract).Optional -contains 'Get-MggLoadSummary') $true

        # the host list
        CheckEq 'host list: empty until a runner registers' (@(Get-MggHost -Store $script:S).Count) 0
        $h1 = Register-MggHost -Store $script:S -Name 'HOST-A' -NowUtc $now.AddHours(-5)
        CheckEq 'host list: Register-MggHost inserts a host, included (Enabled 1), first and last seen now, no note' "$($h1.Name)/$($h1.Enabled)/$($h1.FirstSeenUtc -eq $h1.LastSeenUtc)/$($null -eq $h1.Note)/$($null -eq $h1.ChangedBy)" 'HOST-A/1/True/True/True'
        $h1b = Register-MggHost -Store $script:S -Name 'host-a' -NowUtc $now
        CheckEq 'host list: registering again (any case) only moves LastSeenUtc; one row' "$(@(Get-MggHost -Store $script:S).Count)/$($h1b.FirstSeenUtc)/$($h1b.LastSeenUtc)" "1/$(Z $now.AddHours(-5))/$(Z $now)"
        $h1c = Set-MggHost -Store $script:S -Name 'HOST-A' -Enabled $false -ChangedBy 'console' -NowUtc $now
        CheckEq 'host list: Set-MggHost -Enabled $false excludes; who and when are kept; the note stays empty' "$($h1c.Enabled)/$($h1c.ChangedBy)/$($h1c.ChangedUtc)/$($null -eq $h1c.Note)" "0/console/$(Z $now)/True"
        $h1d = Register-MggHost -Store $script:S -Name 'HOST-A' -NowUtc $now.AddMinutes(5)
        CheckEq 'host list: a runner registering does not change an operator exclusion' "$($h1d.Enabled)/$($h1d.LastSeenUtc)" "0/$(Z $now.AddMinutes(5))"
        $h1e = Set-MggHost -Store $script:S -Name 'HOST-A' -Note 'maintenance window' -ChangedBy 'console'
        CheckEq 'host list: -Note alone changes the note and not Enabled' "$($h1e.Enabled)/$($h1e.Note)" '0/maintenance window'
        $h1f = Set-MggHost -Store $script:S -Name 'HOST-A' -Note $null
        CheckNull 'host list: a null note clears it' $h1f.Note
        $h2 = Set-MggHost -Store $script:S -Name 'HOST-B' -Enabled $false -ChangedBy 'console'
        CheckEq 'host list: a host not seen yet can be excluded in advance (created, never seen = first seen)' "$($h2.Enabled)/$($h2.FirstSeenUtc -eq $h2.LastSeenUtc)" '0/True'
        $h2b = Set-MggHost -Store $script:S -Name 'HOST-B' -Enabled $true -ChangedBy 'console'
        CheckEq 'host list: Set-MggHost -Enabled $true includes again' $h2b.Enabled 1
        CheckEq 'host list: Get-MggHost lists by name, -Name finds one (any case)' "$((@(Get-MggHost -Store $script:S) | ForEach-Object { $_.Name }) -join ',')/$(@(Get-MggHost -Store $script:S -Name 'host-b').Count)/$(@(Get-MggHost -Store $script:S -Name 'nope').Count)" 'HOST-A,HOST-B/1/0'
        CheckEq 'host list: the three functions are optional in the contract' (@('Register-MggHost', 'Get-MggHost', 'Set-MggHost' | Where-Object { (Get-MggStoreContract).Optional -contains $_ }).Count) 3
        CheckEq 'host list: the table is in the schema with the six columns asked for' ((@(Q "SELECT name FROM pragma_table_info('Host') ORDER BY cid") | ForEach-Object { $_.name }) -join ',') 'Name,FirstSeenUtc,LastSeenUtc,Enabled,Note,ChangedUtc,ChangedBy'
    }

    # ------------------------------------------------------------ a store from before the host list and Load.Host is upgraded in place
    Section 'upgrade of an old store' {
        $oldModule = Join-Path $root 'tests\fixtures\v1\src\lib\Mgg.Store.psm1'
        $oldDb = Join-Path $env:TEMP ('mgg-test-store-old-' + [guid]::NewGuid().ToString('N') + '.db')
        $oldScript = Join-Path $env:TEMP ('mgg-test-store-old-' + [guid]::NewGuid().ToString('N') + '.ps1')
        try {
            [IO.File]::WriteAllText($oldScript, @'
param([string]$Module, [string]$Db, [string]$Driver)
$ErrorActionPreference = 'Stop'
Import-Module $Module -Force -DisableNameChecking
$s = Open-MggStore -Path $Db -DriverPath $Driver
try {
    Register-MggFeed -Store $s -Name 'old-feed' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Old_T'
    $id = Start-MggLoad -Store $s -Feed 'old-feed'
    $null = Write-MggRows -Store $s -Table 'Old_T' -Rows @(@{ id = '1' }) -LoadId $id
    Complete-MggLoad -Store $s -LoadId $id -Status Complete
} finally { Close-MggStore -Store $s }
'@)
            $out = & (Get-Process -Id $PID).Path -NoProfile -File $oldScript -Module $oldModule -Db $oldDb -Driver $DriverPath 2>&1 | Out-String
            Check 'upgrade: the old module made a store' (Test-Path -LiteralPath $oldDb) $out
            $s2 = Open-MggStore -Path $oldDb -DriverPath $DriverPath
            try {
                CheckEq 'upgrade: opening it with this version adds the Host table' (Test-MggObject -Store $s2 -Name 'Host' -Type 'table') $true
                CheckEq 'upgrade: and the Host column of the ledger; the old load has none' "$(@(Get-MggLoadList -Store $s2).Count)/$($null -eq @(Get-MggLoadList -Store $s2)[0].Host)" '1/True'
                CheckEq 'upgrade: nothing was lost (the old rows are there)' (@(Invoke-MggQuery -Store $s2 -Sql 'SELECT id FROM Old_T').Count) 1
                CheckEq 'upgrade: the host list works on it' (Register-MggHost -Store $s2 -Name 'HOST-A').Enabled 1
                CheckEq 'upgrade: the summary works on it' (@(Get-MggLoadSummary -Store $s2 -Kind Feed -SinceUtc '2000-01-01T00:00:00Z')[0].Loads) 1
            } finally { Close-MggStore -Store $s2 }
        } finally {
            foreach ($suffix in '', '-wal', '-shm', '-journal') { Remove-Item -LiteralPath ($oldDb + $suffix) -Force -ErrorAction SilentlyContinue }
            Remove-Item -LiteralPath $oldScript -Force -ErrorAction SilentlyContinue
        }
    }

    # ---- the writer's log is kept small, a checkpoint can be asked for between feeds, and the last writer leaves the store as one file
    $cp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-ckpt-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.db')
    try {
        $w = Open-MggStore -Path $cp -DriverPath $DriverPath
        $lim = @(Invoke-MggQuery -Store $w -Sql 'PRAGMA journal_size_limit')[0]
        Check 'W1 a writable connection sets journal_size_limit (64 MB): a large write-ahead log is cut back after a checkpoint' ([int64]@($lim.PSObject.Properties)[0].Value -eq 67108864)
        Set-MggMeta -Store $w -Key 'k' -Value 'v'
        $pc = Invoke-MggStoreCheckpoint -Store $w -Mode Passive
        Check 'W2 a passive checkpoint can be asked for (never waits, never throws) and reports busy, frames in the log and frames folded' ($null -ne $pc -and $pc.Busy -eq 0 -and $pc.LogFrames -ge 0 -and $pc.Checkpointed -ge 0) ($pc | ConvertTo-Json -Compress)
        $tc = Invoke-MggStoreCheckpoint -Store $w -Mode Truncate
        Check 'W2 a truncate checkpoint empties the log' ($null -ne $tc -and $tc.LogFrames -eq 0) ($tc | ConvertTo-Json -Compress)
        Check 'W3 Set-MggStoreAtRest says it is done' (Set-MggStoreAtRest -Store $w)
        Close-MggStore -Store $w
        $f = [IO.File]::Open($cp, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite); try { $hb = [byte[]]::new(20); [void]$f.Read($hb, 0, 20) } finally { $f.Dispose() }
        Check 'W3 the last writer that has called Set-MggStoreAtRest and closes leaves the store as one self-contained file (rollback journal, no -wal, no -shm)' ($hb[18] -eq 1 -and $hb[19] -eq 1 -and -not (Test-Path "$cp-wal") -and -not (Test-Path "$cp-shm"))
        $runner = [IO.File]::ReadAllText((Join-Path $root 'src\Invoke-Mgg.ps1'))
        Check 'W4 the runner asks for a passive checkpoint after each feed' ($runner -match 'Invoke-MggStoreCheckpoint -Store \$store -Mode Passive')
    } finally { foreach ($suffix in '', '-wal', '-shm', '-journal') { Remove-Item -LiteralPath ($cp + $suffix) -Force -ErrorAction SilentlyContinue } }
}
finally {
    if ($script:S) { try { Close-MggStore -Store $script:S } catch { } }
    foreach ($suffix in '', '-wal', '-shm', '-journal') { Remove-Item -LiteralPath ($dbFile + $suffix) -Force -ErrorAction SilentlyContinue }
}

Write-Host "Test-Store: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
