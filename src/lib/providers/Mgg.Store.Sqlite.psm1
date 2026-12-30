# Mgg.Store.Sqlite.psm1 - the built-in store provider: SQLite. Schema, feeds, loads, visit items, row sink, current views, kept results.
# Driver: Microsoft.Data.Sqlite from lib\sqlite (tools\Restore-Dependencies.ps1).
# Every SQL statement is plain text in $script:Sql or comes from a Get-Mgg*Sql function, so it can be read and checked on its own.
# The engine does not import this module: Mgg.Store.psm1 loads it (or the provider named in the config) and forwards every call (DESIGN.md section 4a).
# The rules without SQL (value conversion, names, index text, contract columns) are in Mgg.StoreCommon.psm1.
param([hashtable]$Seam)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$commonPath = if ($Seam -and $Seam.CommonPath) { [string]$Seam.CommonPath } else { Join-Path (Split-Path -Parent $PSScriptRoot) 'Mgg.StoreCommon.psm1' }
Import-Module $commonPath -DisableNameChecking -Scope Local
$script:K             = Get-MggStoreConstant
$script:NamePattern   = $script:K.NamePattern
$script:FeedPattern   = $script:K.FeedPattern
$script:EngineTables  = $script:K.EngineTables
$script:SystemColumns = $script:K.SystemColumns
$script:DriverMissing = 'SQLite driver not found: run tools\Restore-Dependencies.ps1'

$script:Sql = @{
    PragmaWal        = 'PRAGMA journal_mode=WAL'
    PragmaBusy       = 'PRAGMA busy_timeout=10000'
    PragmaJournalMax = 'PRAGMA journal_size_limit=67108864'      # after a checkpoint a write-ahead log larger than 64 MB is cut back to that size instead of keeping its largest size for ever
    Begin            = 'BEGIN IMMEDIATE'
    Commit           = 'COMMIT'
    Rollback         = 'ROLLBACK'
    ObjectExists     = 'SELECT name FROM sqlite_master WHERE type = @type AND name = @name COLLATE NOCASE'
    TableColumns     = 'SELECT name FROM pragma_table_info(@name) ORDER BY cid'
    MetaSet          = 'UPDATE Meta SET "Value" = @value WHERE "Key" = @key'
    HostSeen         = 'UPDATE "Host" SET LastSeenUtc = @now WHERE Name = @name'
    HostInsert       = 'INSERT INTO "Host" (Name, FirstSeenUtc, LastSeenUtc, Enabled) VALUES (@name, @now, @now, 1)'
    HostGet          = 'SELECT Name, FirstSeenUtc, LastSeenUtc, Enabled, Note, ChangedUtc, ChangedBy FROM "Host" WHERE Name = @name'
    HostList         = 'SELECT Name, FirstSeenUtc, LastSeenUtc, Enabled, Note, ChangedUtc, ChangedBy FROM "Host" ORDER BY Name'
    HostSetEnabled   = 'UPDATE "Host" SET Enabled = @enabled, ChangedUtc = @now, ChangedBy = @by WHERE Name = @name'
    HostSetNote      = 'UPDATE "Host" SET Note = @note, ChangedUtc = @now, ChangedBy = @by WHERE Name = @name'

    FeedUpdate       = 'UPDATE Feed SET Shape = @shape, Connector = @connector, CadenceMinutes = @cadence, MaxAttempts = @maxAttempts, Tables = @tables, KeysSql = @keysSql, Description = @description, Identity = @identity, Indexes = @indexes, Completeness = @completeness, UpdatedUtc = @now WHERE Name = @name'
    FeedInsert       = 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, CadenceOverride, MaxAttempts, Tables, KeysSql, Description, Identity, Indexes, Completeness, Enabled, RegisteredUtc, UpdatedUtc) VALUES (@name, @shape, @connector, @cadence, NULL, @maxAttempts, @tables, @keysSql, @description, @identity, @indexes, @completeness, 1, @now, @now)'
    FeedSelect       = 'SELECT Name, Shape, Connector, CadenceMinutes, CadenceOverride, COALESCE(CadenceOverride, CadenceMinutes) AS EffectiveCadenceMinutes, MaxAttempts, Tables, KeysSql, Description, Identity, Indexes, COALESCE(Completeness, CASE WHEN Shape = ''visit'' THEN ''loop'' ELSE ''list'' END) AS Completeness, Enabled, RegisteredUtc, UpdatedUtc FROM Feed WHERE (@name IS NULL OR Name = @name) ORDER BY Name'
    FeedSetEnabled   = 'UPDATE Feed SET Enabled = @enabled WHERE Name = @name'
    FeedSetCadence   = 'UPDATE Feed SET CadenceOverride = @cadence WHERE Name = @name'

    LoadAbandon      = 'UPDATE "Load" SET Status = ''Abandoned'', EndedUtc = @now, Error = COALESCE(Error, ''abandoned: a newer load of the feed started'') WHERE Feed = @feed AND Status = ''Running'''
    LoadInsert       = 'INSERT INTO "Load" (Feed, Status, StartedUtc, "Rows", IsBaseline, Host) VALUES (@feed, ''Running'', @now, 0, @baseline, @host)'
    LastRowId        = 'SELECT last_insert_rowid() AS Id'
    LoadComplete     = 'UPDATE "Load" SET Status = @status, EndedUtc = @now, "Rows" = COALESCE(@rows, "Rows"), ItemsTotal = COALESCE(@itemsTotal, ItemsTotal), ItemsDone = COALESCE(@itemsDone, ItemsDone), ItemsFailed = COALESCE(@itemsFailed, ItemsFailed), Error = @error, ErrorCode = @errorCode, ErrorStatus = @errorStatus WHERE LoadId = @loadId'
    LoadAddRows      = 'UPDATE "Load" SET "Rows" = COALESCE("Rows", 0) + @n WHERE LoadId = @loadId'
    LoadFeed         = 'SELECT l.LoadId, l.Feed, l.Status, l.IsBaseline, f.Shape, f.Identity FROM "Load" AS l LEFT JOIN Feed AS f ON f.Name = l.Feed WHERE l.LoadId = @loadId'

    TableOwner       = 'SELECT Feed, TableName FROM FeedTable WHERE TableName = @table'
    TableOwnerInsert = 'INSERT INTO FeedTable (Feed, TableName, CreatedUtc) VALUES (@feed, @table, @now)'
    FeedTables       = 'SELECT TableName FROM FeedTable WHERE Feed = @feed ORDER BY TableName'
    AllFeedTables    = 'SELECT t.Feed, t.TableName, f.Shape FROM FeedTable AS t INNER JOIN Feed AS f ON f.Name = t.Feed ORDER BY t.TableName'

    StageClear       = 'DELETE FROM VisitKeyStage WHERE Feed = @feed'
    StageInsert      = 'INSERT INTO VisitKeyStage (Feed, ItemKey) VALUES (@feed, @key)'
    VisitAdd         = 'INSERT INTO VisitItem (Feed, ItemKey, Status, Attempts, DueUtc, Present, FirstSeenUtc) SELECT s.Feed, s.ItemKey, ''Queued'', 0, @now, 1, @now FROM VisitKeyStage AS s WHERE s.Feed = @feed AND NOT EXISTS (SELECT 1 FROM VisitItem AS v WHERE v.Feed = s.Feed AND v.ItemKey = s.ItemKey)'
    VisitGone        = 'UPDATE VisitItem SET Present = 0 WHERE Feed = @feed AND Present <> 0 AND NOT EXISTS (SELECT 1 FROM VisitKeyStage AS s WHERE s.Feed = VisitItem.Feed AND s.ItemKey = VisitItem.ItemKey)'
    VisitBack        = 'UPDATE VisitItem SET Present = 1 WHERE Feed = @feed AND Present <> 1 AND EXISTS (SELECT 1 FROM VisitKeyStage AS s WHERE s.Feed = VisitItem.Feed AND s.ItemKey = VisitItem.ItemKey)'
    VisitDue         = 'SELECT ItemKey, Status, Attempts, Attempts + 1 AS Attempt, DueUtc, LastAttemptUtc, LastSuccessUtc, LastLoadId, Error FROM VisitItem WHERE Feed = @feed AND Present = 1 AND DueUtc <= @now AND Status <> ''Running'' ORDER BY DueUtc, ItemKey LIMIT @max'
    VisitGet         = 'SELECT Feed, ItemKey, Status, Attempts, DueUtc, Present, FirstSeenUtc, LastAttemptUtc, LastSuccessUtc, LastLoadId, Error, ErrorCode, ErrorStatus FROM VisitItem WHERE Feed = @feed AND ItemKey = @key'
    VisitDone        = 'UPDATE VisitItem SET Status = ''Done'', Attempts = 0, DueUtc = @dueCadence, LastAttemptUtc = @now, LastSuccessUtc = @now, LastLoadId = @loadId, Error = NULL, ErrorCode = NULL, ErrorStatus = NULL WHERE Feed = @feed AND ItemKey = @key'
    VisitFail        = 'UPDATE VisitItem SET Status = ''Failed'', Attempts = 0, DueUtc = @dueCadence, LastAttemptUtc = @now, Error = @error, ErrorCode = @errorCode, ErrorStatus = @errorStatus WHERE Feed = @feed AND ItemKey = @key'
    # every expression on the right reads the row as it was before the update
    VisitError       = 'UPDATE VisitItem SET Status = CASE WHEN Attempts + 1 < @max THEN ''Queued'' ELSE ''Parked'' END, DueUtc = CASE WHEN Attempts + 1 < @max THEN strftime(''%Y-%m-%dT%H:%M:%SZ'', @now, ''+'' || MIN(900, 60 * (Attempts + 1)) || '' seconds'') ELSE @dueCadence END, Attempts = Attempts + 1, LastAttemptUtc = @now, Error = @error, ErrorCode = @errorCode, ErrorStatus = @errorStatus WHERE Feed = @feed AND ItemKey = @key'
    VisitRetry       = 'UPDATE VisitItem SET Status = ''Queued'', DueUtc = @dueRetry, LastAttemptUtc = @now, Error = @error, ErrorCode = @errorCode, ErrorStatus = @errorStatus WHERE Feed = @feed AND ItemKey = @key'
    VisitRequeue     = 'UPDATE VisitItem SET Status = ''Queued'', Attempts = 0, DueUtc = @now WHERE Feed = @feed AND Present = 1 AND Status = @status'

    MetaGet          = 'SELECT "Value" FROM Meta WHERE "Key" = @key'
    MetaInsert       = 'INSERT INTO Meta ("Key", "Value") VALUES (@key, @value)'
    MetaDelete       = 'DELETE FROM Meta WHERE "Key" = @key'
    # delta feeds: the newest Complete baseline load of a feed (NULL when there is none), and the previous row of an identity (Get-MggPreviousRowSql)
    LastBaseline     = 'SELECT MAX(LoadId) AS Id FROM "Load" WHERE Feed = @feed AND Status = ''Complete'' AND IsBaseline = 1'
    MetaPrefix       = 'SELECT "Key", "Value" FROM Meta WHERE substr("Key", 1, length(@prefix)) = @prefix ORDER BY "Key"'
    # publish hook: owed loads (Pending or Failed) that started before the purge cutoff and had rows, and the status they get when those rows are gone
    PublishOwedOld   = 'SELECT p.LoadId, p.Feed FROM Publish AS p INNER JOIN "Load" AS l ON l.LoadId = p.LoadId WHERE p.Status IN (''Pending'', ''Failed'') AND l.StartedUtc < @cutoff AND COALESCE(l."Rows", 0) > 0'
    PublishSuperseded = 'UPDATE Publish SET Status = ''Superseded'', EndedUtc = @now, Error = @error WHERE LoadId = @load'

    # catalogue: tables and views of the store, spelled as the store has them
    ObjectList       = 'SELECT name, type, sql FROM sqlite_master WHERE type IN (''table'', ''view'') AND (@name IS NULL OR name = @name COLLATE NOCASE) ORDER BY name'

    # publish bookkeeping (DESIGN.md section 14)
    PublishGet       = 'SELECT LoadId, Feed, Provider, Status, Attempts, "Rows", StartedUtc, EndedUtc, Error FROM Publish WHERE LoadId = @load'
    PublishPending   = 'UPDATE Publish SET Provider = @provider, Status = ''Pending'', Attempts = @attempts, StartedUtc = @now, EndedUtc = NULL WHERE LoadId = @load'
    PublishInsert    = 'INSERT INTO Publish (LoadId, Feed, Provider, Status, Attempts, StartedUtc) VALUES (@load, @feed, @provider, ''Pending'', @attempts, @now)'
    PublishComplete  = 'UPDATE Publish SET Status = ''Complete'', "Rows" = @rows, EndedUtc = @now, Error = NULL WHERE LoadId = @load'
    PublishFailed    = 'UPDATE Publish SET Status = ''Failed'', Attempts = Attempts + 1, EndedUtc = @now, Error = @error WHERE LoadId = @load'
    PublishOlder     = 'UPDATE Publish SET Status = ''Superseded'', EndedUtc = @now, Error = ''a newer complete load of the feed exists'' WHERE Feed = @feed AND LoadId < @load AND Status IN (''Pending'', ''Failed'')'
    PublishOwedLoads = 'SELECT l.LoadId, l.StartedUtc, l.EndedUtc, p.LoadId AS PLoad, p.Status AS PStatus, p.Attempts AS PAttempts, p.EndedUtc AS PEnded FROM "Load" AS l LEFT JOIN Publish AS p ON p.LoadId = l.LoadId WHERE l.Feed = @feed AND (l.Status = ''Complete'' OR (l.Status = @alt AND COALESCE(l."Rows", 0) > 0)) AND l.LoadId > @from AND (p.LoadId IS NULL OR p.Status IN (''Pending'', ''Failed'')) ORDER BY l.LoadId'

    # loads, feed tables, freshness views, visit items, setup rows
    LoadList         = 'SELECT LoadId, Feed, Status, StartedUtc, EndedUtc, "Rows" AS RowCount, ItemsTotal, ItemsDone, ItemsFailed, Error, Host FROM "Load" WHERE (@feed IS NULL OR Feed = @feed) AND (@status IS NULL OR Status = @status) ORDER BY LoadId DESC LIMIT @limit'
    LoadNewestStart  = 'SELECT MAX(StartedUtc) FROM "Load"'
    LoadStartByFeed  = 'SELECT g.Feed, g.LastStarted, x.Host AS LastHost FROM (SELECT Feed, MAX(StartedUtc) AS LastStarted, MAX(LoadId) AS LastId FROM "Load" GROUP BY Feed) AS g INNER JOIN "Load" AS x ON x.LoadId = g.LastId'
    FeedTableList    = 'SELECT Feed, TableName FROM FeedTable WHERE (@feed IS NULL OR Feed = @feed) AND (@table IS NULL OR TableName = @table) ORDER BY TableName'
    FreshnessFeed    = 'SELECT * FROM Feed_Freshness WHERE (@feed IS NULL OR Feed = @feed)'
    FreshnessFeedSum = 'SELECT Feed, Shape, Enabled, CadenceMinutes, LastCompleteStartedUtc, AgeMinutes, IsStale, "Rows", LastLoadStatus, LastLoadError FROM Feed_Freshness ORDER BY Shape, Feed'
    FreshnessVisit   = 'SELECT * FROM Visit_Freshness'
    FreshnessVisitSum = 'SELECT * FROM Visit_Freshness ORDER BY Feed'
    FreshnessPublish = 'SELECT Feed, LastCompleteLoadId, PublishStatus, IsPublished, Attempts, "Rows", LastPublishedLoadId, Owed, LastError FROM Publish_Freshness ORDER BY Feed'
    VisitNextDue     = 'SELECT Feed, MIN(DueUtc) AS NextDueUtc FROM VisitItem WHERE Present = 1 AND Status <> ''Running'' GROUP BY Feed'
    VisitCount       = 'SELECT COUNT(*) FROM VisitItem WHERE Present = 1 AND Status = @status'
    VisitDueNow      = 'UPDATE VisitItem SET DueUtc = @now WHERE Feed = @feed AND Present = 1 AND Status <> ''Running'' AND DueUtc > @now'
    SetupUpdate      = 'UPDATE PropertySetup SET SetupName = @setupName, OutputName = @outputName WHERE Source = @source AND PropertyKey = @propertyKey'
    SetupInsert      = 'INSERT INTO PropertySetup (SetupName, Source, PropertyKey, OutputName, Enabled) VALUES (@setupName, @source, @propertyKey, @outputName, 1)'
    SetupKeys        = 'SELECT PropertyKey FROM PropertySetup WHERE SetupName = @setupName AND Source = @source'
    SetupDelete      = 'DELETE FROM PropertySetup WHERE SetupName = @setupName AND Source = @source AND PropertyKey = @propertyKey'
    SetupList        = 'SELECT SetupName, Source, PropertyKey, OutputName, Enabled FROM PropertySetup WHERE (@source IS NULL OR Source = @source) AND (@enabledOnly = 0 OR Enabled = 1) ORDER BY Source, OutputName, PropertyKey'
    SetupSources     = 'SELECT DISTINCT Source FROM PropertySetup ORDER BY Source'
    SetupHasKey      = 'SELECT 1 FROM PropertySetup WHERE Source = @s AND PropertyKey = @k'
    SetupHasOutput   = 'SELECT 1 FROM PropertySetup WHERE Source = @s AND OutputName = @o COLLATE NOCASE'
    SetupSetEnabled  = 'UPDATE PropertySetup SET Enabled = @e WHERE Source = @s AND PropertyKey = @k'
}

# The tables of the dimension rules (DESIGN.md section 7a). Created when the first rules file is loaded, not by schema.sql: a deployment without the file gets nothing.
$script:DimSql = @{
    Create = @(
        'CREATE TABLE IF NOT EXISTS DimObject (ObjectName TEXT NOT NULL COLLATE NOCASE PRIMARY KEY, TableName TEXT NOT NULL, ViewName TEXT NOT NULL)'
        'CREATE TABLE IF NOT EXISTS DimDimension (ObjectName TEXT NOT NULL COLLATE NOCASE, Position INTEGER NOT NULL, DimensionName TEXT NOT NULL, DefaultValue TEXT, PRIMARY KEY (ObjectName, Position))'
        'CREATE TABLE IF NOT EXISTS DimRule (ObjectName TEXT NOT NULL COLLATE NOCASE, DimensionName TEXT NOT NULL COLLATE NOCASE, Position INTEGER NOT NULL, ColumnName TEXT NOT NULL, Kind TEXT NOT NULL, Argument TEXT, "Value" TEXT, PRIMARY KEY (ObjectName, DimensionName, Position))'
        'CREATE TABLE IF NOT EXISTS DimLookup (LookupName TEXT NOT NULL COLLATE NOCASE, "Key" TEXT NOT NULL COLLATE NOCASE, "Value" TEXT NOT NULL, PRIMARY KEY (LookupName, "Key"))'
    )
    OldObjects   = 'SELECT ObjectName, ViewName FROM DimObject'
    Clear        = @('DELETE FROM DimObject', 'DELETE FROM DimDimension', 'DELETE FROM DimRule', 'DELETE FROM DimLookup')
    InsObject    = 'INSERT INTO DimObject (ObjectName, TableName, ViewName) VALUES (@name, @table, @view)'
    InsDimension = 'INSERT INTO DimDimension (ObjectName, Position, DimensionName, DefaultValue) VALUES (@name, @pos, @dim, @default)'
    InsRule      = 'INSERT INTO DimRule (ObjectName, DimensionName, Position, ColumnName, Kind, Argument, "Value") VALUES (@name, @dim, @pos, @col, @kind, @arg, @value)'
    InsLookup    = 'INSERT INTO DimLookup (LookupName, "Key", "Value") VALUES (@lookup, @key, @value)'
}

# The columns of HttpMinute (src\sql\http.sql), in the order of the table. The sum columns are added to when a row for the same minute is written again.
$script:HttpTextColumns = @('MinuteUtc', 'Connector', 'ApiHost', 'Feed')
$script:HttpSumColumns  = @('Requests', 'Ok2xx', 'Denied', 'NotFound', 'Status429', 'Status503504', 'Other5xx', 'OtherStatus', 'NetErrors', 'Throttled',
                            'ToldWaitSec', 'WaitCooldownSec', 'WaitBackoffSec', 'WaitPacingSec', 'BytesIn', 'LatencySumMs',
                            'LatB1', 'LatB2', 'LatB3', 'LatB4', 'LatB5', 'LatB6', 'LatB7', 'LatB8', 'Warnings')
$script:HttpColumns     = @('MinuteUtc', 'Connector', 'ApiHost', 'Feed', 'LoadId') + $script:HttpSumColumns + @('LatencyMaxMs', 'MaxLimitPct', 'MinRemaining', 'RemainingLimit', 'ThrottleScope')

function Get-MggRowValue($Row, [string]$Name) {
    if ($Row -is [System.Collections.IDictionary]) { if ($Row.Contains($Name)) { return $Row[$Name] } else { return $null } }
    $p = $Row.PSObject.Properties[$Name]
    if ($p) { $p.Value } else { $null }
}

# ---------------------------------------------------------------- helpers (not exported)









function Set-MggParameterValue {
    # Typed assignment: the driver must never be handed a PSObject wrapper.
    param($Parameter, $Value)
    $v = ConvertTo-MggDbValue $Value
    if ($null -eq $v)         { $Parameter.Value = [DBNull]::Value }
    elseif ($v -is [long])    { $Parameter.Value = [long]$v }
    elseif ($v -is [double])  { $Parameter.Value = [double]$v }
    else                      { $Parameter.Value = [string]$v }
}

function New-MggCommand {
    param($Store, [string]$Sql, [System.Collections.IDictionary]$Parameters)
    if ($null -eq $Store -or $null -eq $Store.Connection) { throw 'The store is not open.' }
    $cmd = $Store.Connection.CreateCommand()
    $cmd.CommandText = $Sql
    if ($Parameters) {
        foreach ($k in @($Parameters.Keys)) {
            $name = [string]$k
            if (-not $name.StartsWith('@')) { $name = '@' + $name }
            $p = $cmd.CreateParameter()
            $p.ParameterName = $name
            Set-MggParameterValue $p $Parameters[$k]
            $null = $cmd.Parameters.Add($p)
        }
    }
    return $cmd
}

function Invoke-MggScalar {
    param($Store, [string]$Sql, [System.Collections.IDictionary]$Parameters)
    $rows = @(Invoke-MggQuery -Store $Store -Sql $Sql -Parameters $Parameters)
    if ($rows.Count -eq 0) { return $null }
    $first = @($rows[0].psobject.Properties)[0]
    return $first.Value
}

function Test-MggObject {
    param($Store, [string]$Name, [string]$Type = 'table')
    if ($Type -eq 'any') { return (@(Get-MggTableList -Store $Store -Name $Name).Count -gt 0) }      # a table or a view
    $r = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = $Type; name = $Name })
    return ($r.Count -gt 0)
}

function Get-MggTableColumns {
    param($Store, [string]$Name)
    return @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableColumns -Parameters @{ name = $Name } | ForEach-Object { [string]$_.name })
}



function Get-MggFeedRow {
    param($Store, [string]$Name)
    $f = @(Get-MggFeed -Store $Store -Name $Name)
    if ($f.Count -eq 0) { throw "Unknown feed '$Name'." }
    return $f[0]
}

function Initialize-MggDriver {
    param([string]$DriverPath)
    if ('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) { return }   # already loaded in this process
    if (-not $DriverPath) {
        $root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
        $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite'
    }
    # dependency order: the last one references the first three
    $managed = @('SQLitePCLRaw.core.dll', 'SQLitePCLRaw.provider.e_sqlite3.dll', 'SQLitePCLRaw.batteries_v2.dll', 'Microsoft.Data.Sqlite.dll')
    foreach ($m in $managed) {
        if (-not (Test-Path -LiteralPath (Join-Path $DriverPath $m) -PathType Leaf)) { throw $script:DriverMissing }
    }
    $DriverPath = (Resolve-Path -LiteralPath $DriverPath).ProviderPath

    # the native e_sqlite3 library sits next to the managed files: put the directory on the search path and load it by full path
    $sep = [IO.Path]::PathSeparator
    if (-not (($env:PATH -split [regex]::Escape($sep)) -contains $DriverPath)) { $env:PATH = $DriverPath + $sep + $env:PATH }
    foreach ($n in @('e_sqlite3.dll', 'libe_sqlite3.so', 'libe_sqlite3.dylib')) {
        $native = Join-Path $DriverPath $n
        if (Test-Path -LiteralPath $native -PathType Leaf) {
            try { $null = [System.Runtime.InteropServices.NativeLibrary]::Load($native) } catch { }
            break
        }
    }
    foreach ($m in $managed) { Add-Type -Path (Join-Path $DriverPath $m) }
    [SQLitePCL.Batteries_V2]::Init()
}

# ---------------------------------------------------------------- open / close / query

function Open-MggStore {
    [CmdletBinding()]
    param([string]$Path, [string]$DriverPath, [switch]$ReadOnly, [System.Collections.IDictionary]$Settings, [string]$ConfigDir)   # Settings and ConfigDir: for providers that need them; SQLite does not. Path is optional in the signature, not in fact: a provider without files gets none.
    if (-not $Path) { throw "The SQLite provider needs the path of the database file (config: 'database')." }
    Initialize-MggDriver -DriverPath $DriverPath
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $dir = Split-Path -Parent $full
    # -ReadOnly (the export): the file must exist and is never created, changed or upgraded. A runner that holds the store lock and
    # writes meanwhile does not matter: SQLite (WAL) lets a reader read the last committed state while a writer works.
    if ($ReadOnly) { if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw "Store not found: $full" } }
    elseif ($dir -and -not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Force -Path $dir }

    $builder = New-Object Microsoft.Data.Sqlite.SqliteConnectionStringBuilder
    $builder.DataSource = $full
    $builder.Pooling = $false          # Close-MggStore must release the file
    if ($ReadOnly) { $builder.Mode = [Microsoft.Data.Sqlite.SqliteOpenMode]::ReadOnly }
    $connection = New-Object Microsoft.Data.Sqlite.SqliteConnection ($builder.ToString())
    $connection.Open()
    $store = @{ Path = $full; Connection = $connection; TxDepth = 0; TxFailed = $false; ReadOnly = [bool]$ReadOnly }
    try {
        if ($ReadOnly) {
            $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaBusy)
            if (-not (Test-MggObject -Store $store -Name 'Meta')) { throw "Not an Mgg store (no Meta table): $full" }
            return $store
        }
        $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaWal)
        $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaBusy)
        $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaJournalMax)
        if (-not (Test-MggObject -Store $store -Name 'Meta')) { Initialize-MggSchema -Store $store } else { Update-MggSchema -Store $store; Set-MggProductView -Store $store }
    } catch {
        try { $connection.Dispose() } catch { }
        throw
    }
    return $store
}

function Set-MggStoreAtRest {
    # Optional. LEAVE THE STORE IN A STATE A READER CAN OPEN: folds the write-ahead log into the file and puts the file back to the rollback journal. The store is then one self-contained
    # file with no side files, which any reader opens, also a strictly read-only one (that cannot run the WAL recovery and fails with "database is locked (261)" on a WAL that was left behind).
    # Called at the end of a runner pass, an install, a demo build and the console's exit, before Close-MggStore. If another connection still has the store open the statements are refused after
    # at most two seconds and nothing changes (the next writer finds WAL again: Open-MggStore sets it). Not done in Close-MggStore itself: the driver gives every statement a busy wait of its
    # own (30 s by default), so a close that tried it while another process held the store would hang. Returns $true when the store is at rest, never throws.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    if ($Store.ReadOnly -or $null -eq $Store.Connection -or $Store.Connection.State -ne 'Open' -or $Store.TxDepth -ne 0) { return $false }
    try {
        foreach ($sql in 'PRAGMA wal_checkpoint(TRUNCATE)', 'PRAGMA journal_mode=DELETE') { $cmd = $Store.Connection.CreateCommand(); try { $cmd.CommandTimeout = 2; $cmd.CommandText = $sql; $null = $cmd.ExecuteScalar() } finally { $cmd.Dispose() } }
        $true
    } catch { $false }
}

function Close-MggStore {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    if ($null -ne $Store.Connection) {
        try { $Store.Connection.Close() } catch { }
        try { $Store.Connection.Dispose() } catch { }
        $Store.Connection = $null
    }
}

function Initialize-MggSchema {
    # Applies src\sql\schema.sql. Safe to run on an existing database.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$SchemaPath)
    if (-not $SchemaPath) { $SchemaPath = Join-Path (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'sql') 'schema.sql' }
    if (-not (Test-Path -LiteralPath $SchemaPath -PathType Leaf)) { throw "Schema file not found: $SchemaPath" }
    $sql = [IO.File]::ReadAllText($SchemaPath)
    $httpPath = Join-Path (Split-Path -Parent $SchemaPath) 'http.sql'              # the HTTP record: table HttpMinute and the Http_* views
    if (Test-Path -LiteralPath $httpPath -PathType Leaf) { $sql = $sql + "`n" + [IO.File]::ReadAllText($httpPath) }
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $sql
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaSet -Parameters @{ key = 'SchemaVersion'; value = [string](Get-MggEngineSchemaInfo).Version }
    }
    Set-MggProductView -Store $Store
}

function Set-MggProductView {
    # The view Mgg_Product (Product, Version, Vendor, FooterText): one row with the product line from src\lib\Mgg.Version.psd1, so a report in another front end
    # (Power BI, a spreadsheet) can show the same footer as the console and the dashboards. Written as literal text at install time (schema and every open of a
    # writable store); recreated only when the text differs, so a version bump shows up at the next run without a write on every open.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    $mod = Join-Path (Split-Path -Parent $PSScriptRoot) 'Mgg.Product.psm1'
    if (-not (Test-Path -LiteralPath $mod -PathType Leaf)) { return }
    $p = & { Import-Module $mod -DisableNameChecking; Get-MggProduct }      # no -Force: reloading would unload the caller's own import of the module
    $q = { param($t) "'" + ([string]$t).Replace("'", "''") + "'" }
    $sql = 'CREATE VIEW Mgg_Product AS SELECT ' + (& $q $p.Product) + ' AS Product, ' + (& $q $p.Version) + ' AS Version, ' + (& $q $p.Vendor) + ' AS Vendor, ' + (& $q $p.FooterText) + ' AS FooterText'
    $old = Invoke-MggScalar -Store $Store -Sql "SELECT sql FROM sqlite_master WHERE type = 'view' AND name = 'Mgg_Product'"
    if ($old -ceq $sql) { return }
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DROP VIEW IF EXISTS Mgg_Product'
        $null = Invoke-MggNonQuery -Store $Store -Sql $sql
    }
}

function Get-MggEngineSchemaInfo {
    # THE ENGINE SCHEMA VERSION the code carries: src\sql\schema.version (Version=N, Hash=<sha-256 of schema.sql + http.sql, line ends as LF>). The store keeps the version it was brought to in
    # Meta 'SchemaVersion'. Whenever schema.sql or http.sql change the version is bumped in that file (tests\Test-SchemaVersion.ps1 fails when the hash no longer matches, so a change cannot ship without
    # a bump), and a store at a lower version is brought up by Update-MggSchema: the schema files are applied again (engine views are replaced, missing tables made), the tables get their missing columns.
    [CmdletBinding()]
    param([string]$SchemaDir)
    if (-not $SchemaDir) { $SchemaDir = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'sql' }
    $v = [ordered]@{}
    foreach ($line in [IO.File]::ReadAllLines((Join-Path $SchemaDir 'schema.version'))) { if ($line -match '^\s*(Version|Hash)\s*=\s*(\S+)\s*$') { $v[$Matches[1]] = $Matches[2] } }
    $text = ''
    foreach ($f in 'schema.sql', 'http.sql') { $fp = Join-Path $SchemaDir $f; if (Test-Path -LiteralPath $fp -PathType Leaf) { $text += [IO.File]::ReadAllText($fp).Replace("`r`n", "`n") + "`n--file-end`n" } }
    $sha = [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text))
    [pscustomobject]@{ Version = [int]$v['Version']; RecordedHash = [string]$v['Hash']; ActualHash = (($sha | ForEach-Object { $_.ToString('x2') }) -join ''); SchemaText = $text }
}

function Get-MggStoreSchemaVersion {
    # The schema version recorded in the store (0 when none: a store made before the version was kept, or no Meta table).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    if (-not (Test-MggObject -Store $Store -Name 'Meta')) { return 0 }
    $v = Invoke-MggScalar -Store $Store -Sql "SELECT Value FROM Meta WHERE Key = 'SchemaVersion'"
    $n = 0; if ($null -ne $v -and [int]::TryParse([string]$v, [ref]$n)) { return $n }
    0
}
function Update-MggSchema {
    # An existing database gets the columns added since it was made (additive, idempotent). Runs on every open of a database that has
    # a Meta table; a database made by this version already has them. Nothing is dropped or rewritten, so a process of an older
    # version that still writes to the file keeps working: it never names these columns, and they have defaults.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    $wanted = @(
        @{ Table = 'Load'; Column = 'IsBaseline'; Definition = 'INTEGER NOT NULL DEFAULT 0' }     # delta feeds: 1 = the load started with empty state
        @{ Table = 'Feed'; Column = 'Identity';   Definition = 'TEXT' }                            # delta feeds: identity columns of each table
        @{ Table = 'Load'; Column = 'Host';       Definition = 'TEXT' }                            # the machine that started the load; NULL for loads made before this column existed
        @{ Table = 'Feed'; Column = 'Indexes';   Definition = 'TEXT' }                            # join-key indexes the collector (and the config) declare, 'Table(col), Table(col)'
        @{ Table = 'Load'; Column = 'ErrorCode';  Definition = 'TEXT' }                            # the service's own error code of a failure, next to Error
        @{ Table = 'Load'; Column = 'ErrorStatus'; Definition = 'INTEGER' }                        # the HTTP status of that failure
        @{ Table = 'VisitItem'; Column = 'ErrorCode';  Definition = 'TEXT' }
        @{ Table = 'VisitItem'; Column = 'ErrorStatus'; Definition = 'INTEGER' }
        @{ Table = 'Feed'; Column = 'Completeness'; Definition = 'TEXT' }                          # list | loop | rolling, from the collector header; NULL = derived from the shape until the feed is registered again
        @{ Table = 'Mgg_RuleFeed'; Column = 'Soft'; Definition = 'INTEGER NOT NULL DEFAULT 0' }               # 1 = a "~feed" of rule-feeds.txt: without a load the rule is Partial, not Not collected
    )
    # A table the store does not have yet (Mgg_RuleFeed arrived with schema 11) is skipped here: the schema files below make it, with every column.
    $missing = @($wanted | Where-Object { $cols = @(Get-MggTableColumns -Store $Store -Name $_.Table); $cols.Count -gt 0 -and $cols -notcontains $_.Column })
    if ($missing.Count -gt 0) {
        Use-MggTransaction -Store $Store -Script {
            foreach ($w in $missing) {
                # again inside the write lock: another process may have added it between the check and here
                $cols2 = @(Get-MggTableColumns -Store $Store -Name $w.Table)
                if ($cols2.Count -gt 0 -and $cols2 -notcontains $w.Column) {
                    $null = Invoke-MggNonQuery -Store $Store -Sql ('ALTER TABLE "' + $w.Table + '" ADD COLUMN "' + $w.Column + '" ' + $w.Definition)
                }
            }
        }
    }
    # The schema FILES are applied again when the store is at a lower version than the code (by version, not by probing for a few named objects). schema.sql and http.sql write every engine
    # view as DROP VIEW IF EXISTS x; CREATE VIEW x, so applying them again REPLACES a changed definition; tables are CREATE TABLE IF NOT EXISTS (new columns of an existing table go
    # into the list above), and the contract views that the report installs make from the packs (Mgg_Action ... Mgg_RuleTitle, CREATE VIEW IF NOT EXISTS) stay as they are.
    # A store at a HIGHER version is refused here: it was made by a newer MGG and a downgrade is not supported.
    $info = Get-MggEngineSchemaInfo
    $have = Get-MggStoreSchemaVersion -Store $Store
    if ($have -gt $info.Version) { throw "This store is at schema version $have; this MGG knows schema version $($info.Version). The store was made or upgraded by a newer MGG, and going back to an older one is not supported: use the newer MGG on this store, or start a new store." }
    if ($have -lt $info.Version) {
        Use-MggTransaction -Store $Store -Script {
            $null = Invoke-MggNonQuery -Store $Store -Sql $info.SchemaText
            $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaSet -Parameters @{ key = 'SchemaVersion'; value = [string]$info.Version }
        }
        return
    }
    # SELF-HEALING: the version matches, but a store damaged by a failed upgrade or by a manual DROP can lack an object the engine needs. The names the schema files create are listed (from the text
    # itself, so the list can never go stale) and checked against sqlite_master: one query on every open for writing. If one is missing the idempotent schema is applied again (what is there is kept:
    # tables and indexes are IF NOT EXISTS, engine views are replaced by their own definition) and the names are written to Meta 'SchemaRepaired', which the runner reads and logs as one line.
    $need = [regex]::Matches($info.SchemaText, '(?im)^\s*CREATE\s+(?:TABLE|VIEW|INDEX)\s+(?:IF\s+NOT\s+EXISTS\s+)?"?(\w+)"?') | ForEach-Object { $_.Groups[1].Value }
    $have2 = @{}; foreach ($r in @(Invoke-MggQuery -Store $Store -Sql "SELECT name FROM sqlite_master WHERE type IN ('table','view','index')")) { $have2[[string]$r.name] = $true }
    $gone = @($need | Where-Object { -not $have2.ContainsKey($_) } | Sort-Object -Unique)
    if ($gone.Count -gt 0) {
        Use-MggTransaction -Store $Store -Script {
            $null = Invoke-MggNonQuery -Store $Store -Sql $info.SchemaText
            $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO Meta ("Key", "Value") VALUES (@key, @value)' -Parameters @{ key = 'SchemaRepaired'; value = ([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") + ' missing ' + ($gone -join ',')) }
        }
    }
}
function Invoke-MggQuery {
    # Rows as [pscustomobject], written to the pipeline one by one: wrap the call in @( ) to always get an array.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Sql, [System.Collections.IDictionary]$Parameters)
    $cmd = New-MggCommand -Store $Store -Sql $Sql -Parameters $Parameters
    $rows = [System.Collections.Generic.List[object]]::new()
    try {
        $reader = $cmd.ExecuteReader()
        try {
            $count = $reader.FieldCount
            $names = [string[]]::new($count)
            for ($i = 0; $i -lt $count; $i++) { $names[$i] = $reader.GetName($i) }
            while ($reader.Read()) {
                $o = [ordered]@{}
                for ($i = 0; $i -lt $count; $i++) {
                    $v = $reader.GetValue($i)
                    if ($v -is [DBNull]) { $v = $null }
                    $o[$names[$i]] = $v
                }
                $rows.Add([pscustomobject]$o)
            }
        } finally { $reader.Dispose() }
    } finally { $cmd.Dispose() }
    return $rows.ToArray()
}

function Invoke-MggNonQuery {
    # Affected rows. The number is meaningful for a single INSERT / UPDATE / DELETE.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Sql, [System.Collections.IDictionary]$Parameters)
    $cmd = New-MggCommand -Store $Store -Sql $Sql -Parameters $Parameters
    try { return [int]$cmd.ExecuteNonQuery() } finally { $cmd.Dispose() }
}

function Use-MggTransaction {
    # Commit, or roll back and rethrow. A call inside another joins the outer transaction; when the inner one fails the outer cannot commit.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][scriptblock]$Script)
    if ($Store.TxDepth -gt 0) {
        $Store.TxDepth++
        try { return (& $Script) }
        catch { $Store.TxFailed = $true; throw }
        finally { $Store.TxDepth-- }
    }
    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.Begin
    $Store.TxDepth = 1
    $Store.TxFailed = $false
    try {
        $result = & $Script
        if ($Store.TxFailed) { throw 'A nested transaction failed: nothing was committed.' }
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.Commit
        return $result
    } catch {
        try { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.Rollback } catch { }
        throw
    } finally {
        $Store.TxDepth = 0
        $Store.TxFailed = $false
    }
}

# ---------------------------------------------------------------- feeds





function Register-MggFeed {
    # Upsert from the collector header. Enabled and CadenceOverride are the operator's and are never touched.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Shape,
        [Parameter(Mandatory)][string]$Connector,
        [Parameter(Mandatory)][int]$CadenceMinutes,
        [Parameter(Mandatory)][string[]]$Tables,
        [string]$KeysSql,
        [int]$MaxAttempts = 3,
        [string]$Description,
        [System.Collections.IDictionary]$Identity,         # delta feeds: table -> identity column names
        [object[]]$Indexes,                                # join-key indexes: @{ Table; Columns } each (ConvertFrom-MggIndexText makes them from text)
        [ValidateSet('list', 'loop', 'rolling')][string]$Completeness,   # what the feed is (docs\completeness.md); absent = from the shape: visit = loop, else list
        [datetime]$NowUtc
    )
    if ($Name -cnotmatch $script:FeedPattern) { throw "Invalid feed name '$Name': must match $($script:FeedPattern)" }
    $Shape = $Shape.ToLowerInvariant()
    if ($Shape -ne 'sweep' -and $Shape -ne 'visit' -and $Shape -ne 'delta') { throw "Invalid shape '$Shape' for feed '$Name': sweep, visit or delta." }
    if ($CadenceMinutes -lt 1) { throw "Invalid cadence $CadenceMinutes for feed '$Name': at least 1 minute." }
    if ($MaxAttempts -lt 1) { $MaxAttempts = 3 }
    if (-not $Completeness) { $Completeness = $(if ($Shape -eq 'visit') { 'loop' } else { 'list' }) }
    $clean = @($Tables | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
    if ($clean.Count -eq 0) { throw "Feed '$Name' declares no table." }
    foreach ($t in $clean) { Assert-MggLandingName $t }
    $identityText = $null
    if ($Shape -eq 'delta') {
        if (-not $Identity -or $Identity.Count -eq 0) { throw "Feed '$Name' is a delta feed: it needs -Identity (the identity columns of each table)." }
        $identityText = ConvertTo-MggIdentityText -Tables $clean -Identity $Identity
    }
    elseif ($Identity -and $Identity.Count -gt 0) { throw "Feed '$Name' is not a delta feed: -Identity is for delta feeds only." }
    $indexText = $null
    if ($Indexes -and $Indexes.Count -gt 0) { $indexText = ConvertTo-MggIndexText -Tables $clean -Indexes $Indexes }
    $p = @{
        name = $Name; shape = $Shape; connector = $Connector; cadence = $CadenceMinutes; maxAttempts = $MaxAttempts
        tables = ($clean -join ','); keysSql = $(if ($KeysSql) { $KeysSql } else { $null })
        description = $(if ($Description) { $Description } else { $null }); identity = $identityText; indexes = $indexText; completeness = $Completeness; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc))
    }
    Use-MggTransaction -Store $Store -Script {
        $n = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.FeedUpdate -Parameters $p
        if ($n -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.FeedInsert -Parameters $p }
    }
}

function Get-MggFeed {
    # Feed rows. Tables is a string[]; EffectiveCadenceMinutes = CadenceOverride when set, else CadenceMinutes.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Name)
    $rows = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.FeedSelect -Parameters @{ name = $(if ($Name) { $Name } else { $null }) })
    foreach ($r in $rows) {
        $r.Tables = [string[]]@(([string]$r.Tables) -split ',' | Where-Object { $_ })
        $r
    }
}

function Set-MggFeed {
    # Operator settings. -ClearCadence (or -CadenceMinutes 0) removes the override.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [bool]$Enabled, [int]$CadenceMinutes, [switch]$ClearCadence)
    $null = Get-MggFeedRow -Store $Store -Name $Name
    if ($ClearCadence) { $CadenceMinutes = 0; $PSBoundParameters['CadenceMinutes'] = 0 }
    if ($PSBoundParameters.ContainsKey('Enabled')) {
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.FeedSetEnabled -Parameters @{ name = $Name; enabled = $Enabled }
    }
    if ($PSBoundParameters.ContainsKey('CadenceMinutes')) {
        if ($CadenceMinutes -lt 0) { throw "Invalid cadence $CadenceMinutes." }
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.FeedSetCadence -Parameters @{ name = $Name; cadence = $(if ($CadenceMinutes -gt 0) { $CadenceMinutes } else { $null }) }
    }
}

# ---------------------------------------------------------------- loads

function Start-MggLoad {
    # Marks older Running loads of the feed Abandoned and returns the new LoadId.
    # -Baseline (delta feeds): the load started with empty state, so it is a full load; recorded in Load.IsBaseline.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [switch]$Baseline, [datetime]$NowUtc)
    $null = Get-MggFeedRow -Store $Store -Name $Feed
    $p = @{ feed = $Feed; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)) }
    $pi = @{ feed = $Feed; now = $p.now; baseline = $(if ($Baseline) { 1 } else { 0 }); host = (Get-MggHostName) }      # Load.Host: the machine that starts the load; the provider fills it
    $id = Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadAbandon -Parameters $p
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadInsert -Parameters $pi
        Invoke-MggScalar -Store $Store -Sql $script:Sql.LastRowId
    }
    return [long]$id
}

function Complete-MggLoad {
    # -Rows and the item counts replace what the ledger holds only when given (the sink already counts rows).
    # Delta feeds: -State (the collector's state, a hashtable) is saved in the same transaction, and only when Status is Complete;
    # with another status it is ignored, so the next run starts from the old state. -ClearState removes the state instead.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][long]$LoadId,
        [Parameter(Mandatory)][ValidateSet('Complete', 'Partial', 'Failed', 'Held')][string]$Status,
        [long]$Rows, [int]$ItemsTotal, [int]$ItemsDone, [int]$ItemsFailed, [string]$Error, [datetime]$NowUtc,
        [System.Collections.IDictionary]$State, [switch]$ClearState, [string]$ErrorCode, [int]$ErrorStatus
    )
    $p = @{
        loadId = $LoadId
        status = (@('Complete', 'Partial', 'Failed', 'Held') | Where-Object { $_ -eq $Status })     # canonical spelling
        now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc))
        rows        = $(if ($PSBoundParameters.ContainsKey('Rows'))        { $Rows }        else { $null })
        itemsTotal  = $(if ($PSBoundParameters.ContainsKey('ItemsTotal'))  { $ItemsTotal }  else { $null })
        itemsDone   = $(if ($PSBoundParameters.ContainsKey('ItemsDone'))   { $ItemsDone }   else { $null })
        itemsFailed = $(if ($PSBoundParameters.ContainsKey('ItemsFailed')) { $ItemsFailed } else { $null })
        error       = $(if ($Error) { Limit-MggText $Error } else { $null })
        errorCode   = $(if ($ErrorCode) { Limit-MggText $ErrorCode } else { $null })
        errorStatus = $(if ($PSBoundParameters.ContainsKey('ErrorStatus') -and $ErrorStatus -gt 0) { $ErrorStatus } else { $null })
    }
    $withState = ($Status -eq 'Complete' -and $PSBoundParameters.ContainsKey('State') -and $null -ne $State)
    $load = $null
    if ($withState -or $ClearState) {
        $load = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.LoadFeed -Parameters @{ loadId = $LoadId })
        if ($load.Count -eq 0) { throw "Unknown load $LoadId." }
    }
    Use-MggTransaction -Store $Store -Script {
        $n = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadComplete -Parameters $p
        if ($n -eq 0) { throw "Unknown load $LoadId." }
        if ($withState) { Set-MggFeedState -Store $Store -Feed ([string]$load[0].Feed) -State $State }
        if ($ClearState) { $null = Clear-MggFeedState -Store $Store -Feed ([string]$load[0].Feed) }
    }
}

# ---------------------------------------------------------------- state of a delta feed (Meta 'State:<feed>', JSON)

function Get-MggFeedState {
    # The state of a delta feed: a hashtable, empty when there is none (the next load is then a baseline). Throws when the stored text is not a JSON object.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed)
    $text = Get-MggMeta -Store $Store -Key "State:$Feed"
    if (-not $text) { return @{} }
    $a = @{ AsHashtable = $true; Depth = 50 }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $a['DateKind'] = 'String' }      # pwsh 7.5+: a date-like text stays text
    $o = $text | ConvertFrom-Json @a
    if ($o -isnot [System.Collections.IDictionary]) { throw "The stored state of feed '$Feed' is not a JSON object." }
    return $o
}

function Set-MggFeedState {
    # Replaces the state; an empty one removes it. At most 1 MB of JSON. Call it through Complete-MggLoad -State to keep it in the load's transaction.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][System.Collections.IDictionary]$State)
    if ($State.Count -eq 0) { $null = Remove-MggMeta -Store $Store -Key "State:$Feed"; return }
    $json = ConvertTo-Json -InputObject $State -Compress -Depth 20
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 1048576) { throw 'The state is larger than 1 MB.' }
    Set-MggMeta -Store $Store -Key "State:$Feed" -Value $json
}

function Clear-MggFeedState {
    # Operator path: forget the state of a feed, so its next load is a baseline (full) load. Old rows stay visible until that load is Complete.
    # Returns 1 when there was a state, else 0.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed)
    $f = Get-MggFeedRow -Store $Store -Name $Feed
    if ([string]$f.Shape -ne 'delta') { throw "Feed '$Feed' is not a delta feed." }
    return [int](Remove-MggMeta -Store $Store -Key "State:$Feed")
}



# ---------------------------------------------------------------- sink



function Get-MggCurrentViewSql {
    # Pure. The statements that (re)create <Table>_Current.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Table,
        [Parameter(Mandatory)][string]$Feed,
        [Parameter(Mandatory)][string]$Shape,
        [Parameter(Mandatory)][string[]]$Columns,
        [string[]]$Identity                                     # delta tables: the identity columns
    )
    Assert-MggName $Table 'table'
    if ($Feed -cnotmatch $script:FeedPattern) { throw "Invalid feed name '$Feed'." }
    foreach ($c in $Columns) { if ($c -cnotmatch '^[A-Za-z_][A-Za-z0-9_]{0,61}$') { throw "Invalid column name '$c' in table '$Table'." } }
    $view = $Table + '_Current'
    $list = ($Columns | ForEach-Object { 't."' + $_ + '"' }) -join ', '
    $feedLiteral = "'" + $Feed.Replace("'", "''") + "'"
    if ($Shape -eq 'sweep') {
        $body = "SELECT $list FROM `"$Table`" AS t WHERE t.`"_LoadId`" = (SELECT MAX(l.LoadId) FROM `"Load`" AS l WHERE l.Feed = $feedLiteral AND l.Status = 'Complete')"
    } elseif ($Shape -eq 'visit') {
        # Two engine columns say how old the item's data is: _AsOfUtc = when the item was last read well (the rows shown are from that read), _LastOutcome = how its newest attempt ended
        # (Done, Failed, NeverTried). An item that keeps failing keeps showing its last good rows (they are not dropped); these columns are what tells the reader they are old.
        $body = "SELECT $list, v.LastSuccessUtc AS `"_AsOfUtc`", CASE WHEN v.LastAttemptUtc IS NULL THEN 'NeverTried' WHEN v.Error IS NULL THEN 'Done' ELSE 'Failed' END AS `"_LastOutcome`" FROM `"$Table`" AS t INNER JOIN VisitItem AS v ON v.Feed = $feedLiteral AND v.ItemKey = t.`"_ItemKey`" AND v.LastLoadId = t.`"_LoadId`" WHERE v.Present = 1"
    } elseif ($Shape -eq 'delta') {
        # For each identity the latest row (highest _RowId) among the rows of Complete loads from the newest Complete baseline load on;
        # left out when that row is a removal. A newer baseline replaces everything before it. No Complete baseline: the view is empty.
        if (-not $Identity -or $Identity.Count -eq 0) { throw "Table '$Table': a delta view needs its identity columns." }
        foreach ($c in $Identity) { if ($c -cnotmatch '^[A-Za-z_][A-Za-z0-9_]{0,61}$') { throw "Invalid identity column name '$c' in table '$Table'." } }
        $list = (@($Columns | Where-Object { $_ -cne '_Removed' }) | ForEach-Object { 't."' + $_ + '"' }) -join ', '
        $window = "SELECT w.LoadId FROM `"Load`" AS w WHERE w.Feed = $feedLiteral AND w.Status = 'Complete' AND w.LoadId >= COALESCE((SELECT MAX(b.LoadId) FROM `"Load`" AS b WHERE b.Feed = $feedLiteral AND b.Status = 'Complete' AND b.IsBaseline = 1), 9223372036854775807)"
        $same = (@($Identity | ForEach-Object { 'u."' + $_ + '" = t."' + $_ + '"' })) -join ' AND '
        # A removal row with the first k identity columns only (the rest NULL) removes every earlier row that starts with the same values.
        $gone = ''
        for ($k = 1; $k -lt $Identity.Count; $k++) {
            $eq = @(for ($i = 0; $i -lt $k; $i++) { 'r."' + $Identity[$i] + '" = t."' + $Identity[$i] + '"' }) + @('r."' + $Identity[$k] + '" IS NULL')
            $gone += " AND NOT EXISTS (SELECT 1 FROM `"$Table`" AS r WHERE r.`"_Removed`" = 1 AND r.`"_RowId`" > t.`"_RowId`" AND " + ($eq -join ' AND ') + " AND r.`"_LoadId`" IN ($window))"
        }
        $body = "SELECT $list FROM `"$Table`" AS t WHERE t.`"_Removed`" = 0 AND t.`"_LoadId`" IN ($window) AND t.`"_RowId`" = (SELECT MAX(u.`"_RowId`") FROM `"$Table`" AS u WHERE $same AND u.`"_LoadId`" IN ($window))$gone"
    } else { throw "Invalid shape '$Shape'." }
    return "DROP VIEW IF EXISTS `"$view`";`nCREATE VIEW `"$view`" AS $body;"
}

function Get-MggCreateTableSql {
    # Pure. $Columns: ordered name -> type. -Delta: the table also gets the reserved column _Removed (0/1).
    param([string]$Table, [System.Collections.IDictionary]$Columns, [switch]$Delta)
    $defs = [System.Collections.Generic.List[string]]::new()
    $defs.Add('"_RowId" INTEGER PRIMARY KEY')
    $defs.Add('"_LoadId" INTEGER NOT NULL')
    $defs.Add('"_ItemKey" TEXT')
    $defs.Add('"_CollectedUtc" TEXT NOT NULL')
    if ($Delta) { $defs.Add('"_Removed" INTEGER NOT NULL DEFAULT 0') }
    foreach ($c in $Columns.Keys) { $defs.Add('"' + $c + '" ' + $Columns[$c]) }
    return "CREATE TABLE `"$Table`" (" + ($defs -join ', ') + ");`nCREATE INDEX `"IX_${Table}_Load`" ON `"$Table`" (`"_LoadId`", `"_ItemKey`");"
}

function Get-MggAddColumnSql {
    param([string]$Table, [string]$Column, [string]$Type)
    return "ALTER TABLE `"$Table`" ADD COLUMN `"$Column`" $Type"
}

function Get-MggIdentityIndexSql {
    # Pure. The index that makes the carry-forward lookup and the _Current view fast: the identity columns of a delta table.
    param([string]$Table, [string[]]$Columns)
    return "CREATE INDEX IF NOT EXISTS `"IX_${Table}_Identity`" ON `"$Table`" (" + (($Columns | ForEach-Object { '"' + $_ + '"' }) -join ', ') + ')'
}

function Get-MggPreviousRowSql {
    # Pure. The newest row of one identity among the rows of Complete loads from the baseline on, and of the load being written.
    # Parameters: @i0..@iN (identity values in the order of $Identity), @load, @feed, @base (newest Complete baseline load, or the largest integer when there is none).
    param([string]$Table, [string[]]$Columns, [string[]]$Identity)
    $where = for ($i = 0; $i -lt $Identity.Count; $i++) { '"' + $Identity[$i] + '" = @i' + $i }
    return 'SELECT "_Removed", ' + (($Columns | ForEach-Object { '"' + $_ + '"' }) -join ', ') + " FROM `"$Table`" WHERE " + ($where -join ' AND ') +
           " AND (`"_LoadId`" = @load OR `"_LoadId`" IN (SELECT w.LoadId FROM `"Load`" AS w WHERE w.Feed = @feed AND w.Status = 'Complete' AND w.LoadId >= @base)) ORDER BY `"_RowId`" DESC LIMIT 1"
}

function Get-MggInsertSql {
    # Pure. Parameters: @_load, @_item, @_utc, then @c0..@cN in the order of $Columns. -Delta: also @_rem for "_Removed".
    param([string]$Table, [string[]]$Columns, [switch]$Delta)
    $names = @('"_LoadId"', '"_ItemKey"', '"_CollectedUtc"')
    $values = @('@_load', '@_item', '@_utc')
    if ($Delta) { $names += '"_Removed"'; $values += '@_rem' }
    for ($i = 0; $i -lt $Columns.Count; $i++) { $names += '"' + $Columns[$i] + '"'; $values += '@c' + $i }
    return "INSERT INTO `"$Table`" (" + ($names -join ', ') + ') VALUES (' + ($values -join ', ') + ')'
}

function Get-MggPurgeSql {
    # Pure. Deletes the rows of loads started before @cutoff that <Table>_Current does not show. Parameters: @cutoff, @feed.
    param([string]$Table, [string]$Shape)
    Assert-MggName $Table 'table'
    $old = "`"_LoadId`" IN (SELECT o.LoadId FROM `"Load`" AS o WHERE o.StartedUtc < @cutoff)"
    if ($Shape -eq 'sweep') {
        return "DELETE FROM `"$Table`" WHERE $old AND `"_LoadId`" <> COALESCE((SELECT MAX(l.LoadId) FROM `"Load`" AS l WHERE l.Feed = @feed AND l.Status = 'Complete'), -1)"
    }
    if ($Shape -eq 'visit') {
        return "DELETE FROM `"$Table`" WHERE $old AND NOT EXISTS (SELECT 1 FROM VisitItem AS v WHERE v.Feed = @feed AND v.Present = 1 AND v.ItemKey = `"$Table`".`"_ItemKey`" AND v.LastLoadId = `"$Table`".`"_LoadId`")"
    }
    if ($Shape -eq 'delta') {
        # Rows that no view needs: those of loads that never completed, and those from before the newest Complete baseline load.
        # Rows of Complete loads from the baseline on stay (an older row may still be the latest of its identity).
        return "DELETE FROM `"$Table`" WHERE $old AND (`"_LoadId`" < COALESCE((SELECT MAX(b.LoadId) FROM `"Load`" AS b WHERE b.Feed = @feed AND b.Status = 'Complete' AND b.IsBaseline = 1), -1) OR `"_LoadId`" NOT IN (SELECT c.LoadId FROM `"Load`" AS c WHERE c.Feed = @feed AND c.Status = 'Complete'))"
    }
    throw "Invalid shape '$Shape'."
}

function Set-MggCurrentView {
    # (re)creates <Table>_Current from the table's columns as they are now. -Identity: the identity columns of a delta table.
    param($Store, [string]$Table, [string]$Feed, [string]$Shape, [string[]]$Identity)
    $columns = Get-MggTableColumns -Store $Store -Name $Table
    if ($columns.Count -eq 0) { return $false }
    $sql = Get-MggCurrentViewSql -Table $Table -Feed $Feed -Shape $Shape -Columns $columns -Identity $Identity
    $null = Invoke-MggNonQuery -Store $Store -Sql $sql
    return $true
}



function Test-MggLandingPlaceholder {
    # $true when -Table is a placeholder: marked in Meta, not owned by a feed and without a row. A table that has got a row or an owner is not.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table)
    if ($null -eq (Get-MggMeta -Store $Store -Key (Get-MggPlaceholderKey $Table))) { return $false }
    if (-not (Test-MggObject -Store $Store -Name $Table -Type 'table')) { return $false }
    if (@(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableOwner -Parameters @{ table = $Table }).Count -gt 0) { return $false }
    return ((Get-MggRowCount -Store $Store -Table $Table) -eq 0)
}

function Get-MggPlaceholderViewSql {
    # Pure. <Table>_Current of a placeholder: every column of the table, no row. The first real load replaces it with the view of its shape.
    param([string]$Table, [string[]]$Columns)
    Assert-MggName $Table 'table'
    foreach ($c in $Columns) { if ($c -cnotmatch '^[A-Za-z_][A-Za-z0-9_]{0,61}$') { throw "Invalid column name '$c' in table '$Table'." } }
    $view = $Table + '_Current'
    $list = ($Columns | ForEach-Object { 't."' + $_ + '"' }) -join ', '
    return "DROP VIEW IF EXISTS `"$view`";`nCREATE VIEW `"$view`" AS SELECT $list FROM `"$Table`" AS t WHERE 0;"
}

function Initialize-MggLandingTable {
    # Makes the landing table -Table empty, with the engine's own columns and -Columns (no type: values are stored as they come), a
    # <Table>_Current view over it, and marks it a placeholder (Meta), so that a report's views can be read before the feed has written a
    # row. Not registered for any feed: the first Write-MggRows into it finds the mark, sees no row and no owner, drops the placeholder
    # and makes the table as it would have without it (typed columns, index, FeedTable row, the view of the feed's shape); the declared
    # columns that load does not name stay as columns. A table that exists (real, or a view of that name) is never touched; a placeholder
    # of another report gets the columns it does not have yet. Returns 'created', 'extended' or 'exists'.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Columns)
    Assert-MggLandingName $Table
    foreach ($c in $Columns) { if ($c -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$') { throw "Invalid column name '$c' in table '$Table'." } }
    if ((@($Columns | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique)).Count -ne $Columns.Count) { throw "Table '$Table': a column is named twice." }
    if (Test-MggObject -Store $Store -Name $Table -Type 'any') {
        if (-not (Test-MggLandingPlaceholder -Store $Store -Table $Table)) {
            # A real landing table (an older collector made it): the declared columns it lacks are ADDED (additive only: NULL, no type, no row touched, nothing dropped or retyped), and the
            # <Table>_Current view of the feed that owns it is made again by the engine's own Update-MggCurrentView, because that view lists the columns as they were when it was made.
            if (-not (Test-MggObject -Store $Store -Name $Table -Type 'table')) { return 'exists' }
            $realName = [string](@(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = 'table'; name = $Table })[0].name)
            $haveR = @(Get-MggTableColumns -Store $Store -Name $realName)
            $addR = @($Columns | Where-Object { $c = $_; -not ($haveR | Where-Object { $_ -ieq $c }) })
            if ($addR.Count -eq 0) { return 'exists' }
            Use-MggTransaction -Store $Store -Script { foreach ($c in $addR) { $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggAddColumnSql -Table $realName -Column $c -Type '') } }
            $ownerR = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableOwner -Parameters @{ table = $realName })
            if ($ownerR.Count -gt 0) { $null = Update-MggCurrentView -Store $Store -Feed ([string]$ownerR[0].Feed) }
            return 'extended'
        }
        $have = @(Get-MggTableColumns -Store $Store -Name $Table)
        $add = @($Columns | Where-Object { $c = $_; -not ($have | Where-Object { $_ -ieq $c }) })
        if ($add.Count -eq 0) { return 'exists' }
        $real = [string](@(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = 'table'; name = $Table })[0].name)
        Use-MggTransaction -Store $Store -Script {
            foreach ($c in $add) { $null = Invoke-MggNonQuery -Store $Store -Sql ('ALTER TABLE "' + $real + '" ADD COLUMN "' + $c + '"') }
            $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggPlaceholderViewSql -Table $real -Columns @(Get-MggTableColumns -Store $Store -Name $real))
        }
        return 'extended'
    }
    $cols = [ordered]@{}; foreach ($c in $Columns) { $cols[$c] = '' }
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggCreateTableSql -Table $Table -Columns $cols)
        $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggPlaceholderViewSql -Table $Table -Columns @(Get-MggTableColumns -Store $Store -Name $Table))
        Set-MggMeta -Store $Store -Key (Get-MggPlaceholderKey $Table) -Value 'placeholder'
    }
    return 'created'
}

function Write-MggRows {
    # The sink. Creates the landing table on the first write, adds columns that are new, inserts the rows. Returns the number of rows written.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$Table,
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowNull()][System.Collections.IDictionary[]]$Rows,
        [Parameter(Mandatory)][long]$LoadId,
        [string]$ItemKey,
        [datetime]$NowUtc
    )
    Assert-MggLandingName $Table
    $hasItem = $PSBoundParameters.ContainsKey('ItemKey') -and $ItemKey -ne ''
    $load = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.LoadFeed -Parameters @{ loadId = $LoadId })
    if ($load.Count -eq 0) { throw "Unknown load $LoadId." }
    $feed = [string]$load[0].Feed
    $shape = [string]$load[0].Shape
    if ($shape -ne 'sweep' -and $shape -ne 'visit' -and $shape -ne 'delta') { throw "Load $LoadId belongs to feed '$feed', which is not registered." }
    if ($shape -eq 'visit' -and -not $hasItem) { throw "Feed '$feed' is a visit feed: Write-MggRows needs -ItemKey." }
    $delta = ($shape -eq 'delta')
    $baseline = ($delta -and [int]$load[0].IsBaseline -eq 1)         # a baseline load writes full objects: no carry-forward lookup
    $identityMap = if ($delta) { ConvertFrom-MggIdentityText ([string]$load[0].Identity) } else { @{} }
    if ($null -eq $Rows) { $Rows = @() }
    $now = ConvertTo-MggUtcText (Get-MggNow $NowUtc)

    $written = Use-MggTransaction -Store $Store -Script {
        # ---- whose table is it
        $owner = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableOwner -Parameters @{ table = $Table })
        $exists = Test-MggObject -Store $Store -Name $Table -Type 'table'
        $adopt = $false                 # the table is an empty placeholder of a report (Initialize-MggLandingTable): replaced by the real table below
        $carry = @()
        if ($owner.Count -gt 0) {
            if ([string]$owner[0].Feed -cne $feed) { throw "Table '$($owner[0].TableName)' belongs to feed '$($owner[0].Feed)': feed '$feed' cannot write to it." }
            $name = [string]$owner[0].TableName
        } else {
            if ($exists -and (Test-MggLandingPlaceholder -Store $Store -Table $Table)) {
                $adopt = $true
                $carry = @(Get-MggTableColumns -Store $Store -Name $Table | Where-Object { $script:SystemColumns -notcontains $_ })
                $name = [string](@(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = 'table'; name = $Table })[0].name)
            } else {
                if ($exists) { throw "Table '$Table' exists but is not a landing table of any feed." }
                if (Test-MggObject -Store $Store -Name $Table -Type 'view') { throw "Invalid table name '$Table': a view has that name." }
                $name = $Table
            }
        }

        # ---- columns: the ones the table has, then the new ones in the order they are met
        $index = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)   # column -> position in $columns
        $columns = [System.Collections.Generic.List[string]]::new()                                             # insert order, canonical spelling
        $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        if ($exists -and -not $adopt) {
            foreach ($c in (Get-MggTableColumns -Store $Store -Name $name)) {
                $null = $known.Add($c)
                if ($script:SystemColumns -notcontains $c) { $index[$c] = $columns.Count; $columns.Add($c) }
            }
        }
        $identity = $null
        if ($delta) {
            $identity = $identityMap[$name]
            if (-not $identity -or $identity.Count -eq 0) { throw "Feed '$feed' is a delta feed, but its identity for table '$name' is not registered." }
        }
        $newTypes = [ordered]@{}        # new column -> declared type ($null until a value is seen)
        $converted = [System.Collections.Generic.List[object]]::new()
        $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $rowNumber = 0
        foreach ($row in $Rows) {
            $rowNumber++
            if ($null -eq $row) { continue }
            $seen.Clear()
            $values = @{}               # position -> value
            $removed = 0
            foreach ($entry in @($row.GetEnumerator())) {      # not .Keys: a column named Keys would hide it
                $key = $entry.Key
                $column = [string]$key
                if ($delta -and $column -ceq '_Removed') { $removed = $(if ($entry.Value -and "$($entry.Value)" -ne '0') { 1 } else { 0 }); continue }      # the reserved column: Write-MggRow -Removed
                if ($column -cnotmatch $script:NamePattern) { throw "Invalid column name '$column' in a row for table '$name': must match $($script:NamePattern)" }
                if (-not $seen.Add($column)) { throw "Row $rowNumber for table '$name' has column '$column' twice (names are matched case-insensitively)." }
                $value = ConvertTo-MggDbValue $entry.Value
                $position = 0
                if (-not $index.TryGetValue($column, [ref]$position)) {
                    $position = $columns.Count
                    $index[$column] = $position
                    $columns.Add($column)
                    $newTypes[$column] = $null
                }
                $canonical = $columns[$position]
                if ($newTypes.Contains($canonical) -and $null -eq $newTypes[$canonical] -and $null -ne $value) { $newTypes[$canonical] = Get-MggColumnType $value }
                $values[$position] = $value
            }
            if ($delta) { $values['_removed'] = $removed; $values['_n'] = $rowNumber }
            $converted.Add($values)
        }
        if ($delta) {
            # The identity columns are columns of the table even when no row has named them yet (a removal row may name the first one only).
            foreach ($idc in $identity) {
                if (-not $index.ContainsKey($idc)) { $index[$idc] = $columns.Count; $columns.Add($idc); $newTypes[$idc] = $null }
            }
            foreach ($values in $converted) {
                # Every identity column needs a value. Exception: a removal row may leave out identity columns from the end: it then removes
                # every row whose identity starts with the given values (the groups feed removes all members of a deleted group that way).
                $positions = [System.Collections.Generic.List[int]]::new()
                $gap = $null
                foreach ($idc in $identity) {
                    $pos = $index[$idc]
                    if ($values.ContainsKey($pos) -and $null -ne $values[$pos]) {
                        if ($null -ne $gap) { throw "Row $($values['_n']) for table '$name': identity column '$gap' has no value but the later column '$idc' has one (a removal may leave out identity columns from the end only)." }
                        $positions.Add($pos)
                    }
                    elseif ($values['_removed'] -eq 1 -and $positions.Count -gt 0) { $gap = $idc }
                    else { throw "Row $($values['_n']) for table '$name' has no value for identity column '$idc' (identity: $($identity -join ', '))." }
                }
                $values['_identity'] = @($positions)
            }
        }
        foreach ($c in @($newTypes.Keys)) { if ($null -eq $newTypes[$c]) { $newTypes[$c] = 'TEXT' } }
        if ($delta -and $converted.Count -eq 0 -and (-not $exists -or $adopt)) { return 0 }       # nothing to write and no columns to make the table from (a placeholder stays)
        if ($adopt) {
            # The columns a report declared that this load does not name stay, without a type, so the report's views keep reading
            # (a later load that fills one is stored as it comes: no type means no conversion).
            foreach ($c in $carry) {
                if (-not $index.ContainsKey($c)) { $index[$c] = $columns.Count; $columns.Add($c); $newTypes[$c] = '' }
            }
        }

        # ---- shape of the table
        $changed = $false
        if ($adopt) {
            # empty and not owned: nothing is lost. The real table is made as if the placeholder had never been there.
            $null = Invoke-MggNonQuery -Store $Store -Sql ('DROP VIEW IF EXISTS "' + $name + '_Current"')
            $null = Invoke-MggNonQuery -Store $Store -Sql ('DROP TABLE "' + $name + '"')
            $null = Remove-MggMeta -Store $Store -Key (Get-MggPlaceholderKey $name)
            $exists = $false
        }
        if (-not $exists) {
            $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggCreateTableSql -Table $name -Columns $newTypes -Delta:$delta)
            $changed = $true
        } else {
            if ($delta -and (Get-MggTableColumns -Store $Store -Name $name) -notcontains '_Removed') {
                # a table that an older shape of the feed made (the groups feed was a sweep once): its old rows are not removals
                $null = Invoke-MggNonQuery -Store $Store -Sql ('ALTER TABLE "' + $name + '" ADD COLUMN "_Removed" INTEGER NOT NULL DEFAULT 0')
                $changed = $true
            }
            foreach ($c in $newTypes.Keys) {
                $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggAddColumnSql -Table $name -Column $c -Type $newTypes[$c])
                $changed = $true
            }
        }
        if ($owner.Count -eq 0) {
            $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.TableOwnerInsert -Parameters @{ feed = $feed; table = $name; now = $now }
        }
        if ($delta) {
            $idNames = @($identity | ForEach-Object { $columns[$index[$_]] })        # canonical spelling
            $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggIdentityIndexSql -Table $name -Columns $idNames)
        }
        if ($changed) { $null = Set-MggCurrentView -Store $Store -Table $name -Feed $feed -Shape $shape -Identity $(if ($delta) { $idNames }) }

        # ---- rows
        if ($converted.Count -gt 0) {
            $cmd = $Store.Connection.CreateCommand()
            $look = $null
            try {
                $cmd.CommandText = Get-MggInsertSql -Table $name -Columns $columns.ToArray() -Delta:$delta
                $fixed = @{ '@_load' = $LoadId; '@_item' = $(if ($hasItem) { $ItemKey } else { $null }); '@_utc' = $now }
                foreach ($k in $fixed.Keys) {
                    $p = $cmd.CreateParameter(); $p.ParameterName = $k
                    Set-MggParameterValue $p $fixed[$k]
                    $null = $cmd.Parameters.Add($p)
                }
                $remParam = $null
                if ($delta) { $remParam = $cmd.CreateParameter(); $remParam.ParameterName = '@_rem'; $remParam.Value = [long]0; $null = $cmd.Parameters.Add($remParam) }
                # Carry forward (delta, not a baseline): a column the new row does not name is filled from the previous row of the identity.
                # The previous row is the newest one among Complete loads from the newest baseline on and the load being written.
                $lookParams = $null
                if ($delta -and -not $baseline -and $exists) {
                    $look = $Store.Connection.CreateCommand()
                    $look.CommandText = Get-MggPreviousRowSql -Table $name -Columns $columns.ToArray() -Identity $idNames
                    $lookParams = [object[]]::new($idNames.Count)
                    for ($i = 0; $i -lt $idNames.Count; $i++) { $lp = $look.CreateParameter(); $lp.ParameterName = '@i' + $i; $lp.Value = [DBNull]::Value; $null = $look.Parameters.Add($lp); $lookParams[$i] = $lp }
                    $baseId = Invoke-MggScalar -Store $Store -Sql $script:Sql.LastBaseline -Parameters @{ feed = $feed }
                    $fixedLook = @{ '@load' = $LoadId; '@feed' = $feed; '@base' = $(if ($null -eq $baseId) { [long]::MaxValue } else { [long]$baseId }) }
                    foreach ($k in $fixedLook.Keys) { $lp = $look.CreateParameter(); $lp.ParameterName = $k; Set-MggParameterValue $lp $fixedLook[$k]; $null = $look.Parameters.Add($lp) }
                }
                $latest = @{}           # identity -> the values written for it in this call ($null = a removal)
                $slots = [object[]]::new($columns.Count)
                for ($i = 0; $i -lt $columns.Count; $i++) {
                    $p = $cmd.CreateParameter(); $p.ParameterName = '@c' + $i; $p.Value = [DBNull]::Value
                    $null = $cmd.Parameters.Add($p)
                    $slots[$i] = $p
                }
                foreach ($values in $converted) {
                    if ($delta) {
                        $remParam.Value = [long]$values['_removed']
                        if (-not $baseline) {
                            $idValues = @($values['_identity'] | ForEach-Object { $values[$_] })
                            $idKey = ($idValues | ForEach-Object { [string](ConvertTo-MggDbValue $_) }) -join [string][char]0x1F
                            if ($values['_removed'] -eq 0) {
                                $prev = $null
                                if ($latest.ContainsKey($idKey)) { $prev = $latest[$idKey] }
                                elseif ($look) {
                                    for ($i = 0; $i -lt $idValues.Count; $i++) { Set-MggParameterValue $lookParams[$i] $idValues[$i] }
                                    $reader = $look.ExecuteReader()
                                    try {
                                        if ($reader.Read() -and [long]$reader.GetValue(0) -eq 0) {
                                            $prev = @{}
                                            for ($i = 0; $i -lt $columns.Count; $i++) { $v = $reader.GetValue($i + 1); if ($v -isnot [DBNull]) { $prev[$i] = $v } }
                                        }
                                    } finally { $reader.Dispose() }
                                }
                                if ($prev) { foreach ($i in $prev.Keys) { if (-not $values.ContainsKey($i)) { $values[$i] = $prev[$i] } } }
                                $latest[$idKey] = $values
                            }
                            else { $latest[$idKey] = $null }
                        }
                    }
                    for ($i = 0; $i -lt $slots.Length; $i++) {
                        if ($values.ContainsKey($i)) { Set-MggParameterValue $slots[$i] $values[$i] } else { $slots[$i].Value = [DBNull]::Value }
                    }
                    $null = $cmd.ExecuteNonQuery()
                }
            } finally { $cmd.Dispose(); if ($look) { $look.Dispose() } }
            $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadAddRows -Parameters @{ loadId = $LoadId; n = $converted.Count }
        }
        $converted.Count
    }
    return [int]$written
}

# ---------------------------------------------------------------- visit items

function Sync-MggVisitItems {
    # New keys become Queued and due now; keys no longer returned get Present = 0, the rest 1. Returns @{ Added; Gone }.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$Feed,
        [Parameter(Mandatory)][AllowEmptyCollection()][AllowNull()][AllowEmptyString()][string[]]$Keys,
        [datetime]$NowUtc
    )
    $null = Get-MggFeedRow -Store $Store -Name $Feed
    $unique = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($k in $Keys) { if (-not [string]::IsNullOrEmpty($k)) { $null = $unique.Add($k) } }
    $p = @{ feed = $Feed; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)) }
    $result = Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.StageClear -Parameters @{ feed = $Feed }
        if ($unique.Count -gt 0) {
            $cmd = $Store.Connection.CreateCommand()
            try {
                $cmd.CommandText = $script:Sql.StageInsert
                $pf = $cmd.CreateParameter(); $pf.ParameterName = '@feed'; $pf.Value = [string]$Feed; $null = $cmd.Parameters.Add($pf)
                $pk = $cmd.CreateParameter(); $pk.ParameterName = '@key'; $pk.Value = [DBNull]::Value; $null = $cmd.Parameters.Add($pk)
                foreach ($k in $unique) { $pk.Value = [string]$k; $null = $cmd.ExecuteNonQuery() }
            } finally { $cmd.Dispose() }
        }
        $added = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.VisitAdd -Parameters $p
        $gone = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.VisitGone -Parameters @{ feed = $Feed }
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.VisitBack -Parameters @{ feed = $Feed }
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.StageClear -Parameters @{ feed = $Feed }
        @{ Added = [int]$added; Gone = [int]$gone }
    }
    return $result
}

function Get-MggDueVisitItems {
    # Present = 1, DueUtc <= now, not Running; oldest due first. Each row: ItemKey, Status, Attempts, Attempt (= Attempts + 1), DueUtc, ...
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [int]$Max, [datetime]$NowUtc)
    $limit = $(if ($Max -gt 0) { $Max } else { -1 })      # LIMIT -1 = no limit
    Invoke-MggQuery -Store $Store -Sql $script:Sql.VisitDue -Parameters @{ feed = $Feed; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)); max = $limit }
}

function Set-MggVisitItem {
    # The visit decision table of DESIGN.md. Returns the item row as it is after the update.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$Feed,
        [Parameter(Mandatory)][string]$ItemKey,
        [Parameter(Mandatory)][ValidateSet('Done', 'Fail', 'Error', 'Retry')][string]$Outcome,
        [Parameter(Mandatory)][long]$LoadId,
        [string]$Error,
        [int]$RetryAfterSec,
        [datetime]$NowUtc,
        [string]$ErrorCode,
        [int]$ErrorStatus
    )
    $f = Get-MggFeedRow -Store $Store -Name $Feed
    $now = Get-MggNow $NowUtc
    $cadence = [long]$f.EffectiveCadenceMinutes
    $max = [long]$f.MaxAttempts
    if ($max -lt 1) { $max = 3 }
    $retry = $RetryAfterSec
    if (-not $PSBoundParameters.ContainsKey('RetryAfterSec') -or $retry -le 0) { $retry = 60 }
    if ($retry -gt 3600) { $retry = 3600 }
    $all = @{
        feed = $Feed; key = $ItemKey; loadId = $LoadId; max = $max
        now = (ConvertTo-MggUtcText $now)
        dueCadence = (ConvertTo-MggUtcText $now.AddMinutes($cadence))
        dueRetry = (ConvertTo-MggUtcText $now.AddSeconds($retry))
        error = $(if (-not [string]::IsNullOrWhiteSpace($Error)) { Limit-MggText $Error } else { $null })
        errorCode = $(if ($ErrorCode) { Limit-MggText $ErrorCode } else { $null })
        errorStatus = $(if ($PSBoundParameters.ContainsKey('ErrorStatus') -and $ErrorStatus -gt 0) { $ErrorStatus } else { $null })
    }
    # A Failed, Parked or retried item always carries a reason: a collector or an exception with an empty message must not leave the Error column empty.
    if ($Outcome -ne 'Done' -and -not $all.error) { $all.error = "no reason was given (outcome $Outcome)" }
    # outcome -> statement and exactly the parameters it uses
    $plan = @{
        Done  = @{ sql = $script:Sql.VisitDone;  use = @('feed', 'key', 'now', 'dueCadence', 'loadId') }
        Fail  = @{ sql = $script:Sql.VisitFail;  use = @('feed', 'key', 'now', 'dueCadence', 'error', 'errorCode', 'errorStatus') }
        Error = @{ sql = $script:Sql.VisitError; use = @('feed', 'key', 'now', 'dueCadence', 'error', 'max', 'errorCode', 'errorStatus') }
        Retry = @{ sql = $script:Sql.VisitRetry; use = @('feed', 'key', 'now', 'dueRetry', 'error', 'errorCode', 'errorStatus') }
    }[$Outcome]
    $p = @{}
    foreach ($k in $plan.use) { $p[$k] = $all[$k] }
    $n = Invoke-MggNonQuery -Store $Store -Sql $plan.sql -Parameters $p
    if ($n -eq 0) { throw "Unknown visit item '$ItemKey' of feed '$Feed'." }
    Invoke-MggQuery -Store $Store -Sql $script:Sql.VisitGet -Parameters @{ feed = $Feed; key = $ItemKey }
}

# ---------------------------------------------------------------- operator state in Meta, requeue

function Get-MggMeta {
    # The value of one Meta key, or $null.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Key)
    Invoke-MggScalar -Store $Store -Sql $script:Sql.MetaGet -Parameters @{ key = $Key }
}

function Set-MggMeta {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Key, [AllowNull()][string]$Value)
    $p = @{ key = $Key; value = $Value }
    Use-MggTransaction -Store $Store -Script {
        if ((Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaSet -Parameters $p) -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaInsert -Parameters $p }
    }
}

function Remove-MggMeta {
    # Returns the rows deleted (0 or 1).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Key)
    Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaDelete -Parameters @{ key = $Key }
}

function Get-MggRunRequest {
    # Pending run requests: one row per feed, Feed and RequestedUtc. A request is Meta 'RunRequest:<feed>' = UTC time.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql $script:Sql.MetaPrefix -Parameters @{ prefix = 'RunRequest:' })) {
        [pscustomobject]@{ Feed = ([string]$r.Key).Substring(11); RequestedUtc = [string]$r.Value }
    }
}

function Set-MggRunRequest {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [datetime]$NowUtc)
    $null = Get-MggFeedRow -Store $Store -Name $Feed
    $t = ConvertTo-MggUtcText (Get-MggNow $NowUtc)
    Set-MggMeta -Store $Store -Key "RunRequest:$Feed" -Value $t
    return $t
}

function Remove-MggRunRequest {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed)
    Remove-MggMeta -Store $Store -Key "RunRequest:$Feed"
}

function Get-MggFeedSetting {
    # The console's settings object of a feed (Meta 'Setting:<feed>', JSON), an empty hashtable when there is none. Throws when the stored text is not a JSON object.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed)
    $text = Get-MggMeta -Store $Store -Key "Setting:$Feed"
    if (-not $text) { return @{} }
    $a = @{ AsHashtable = $true; Depth = 50 }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $a['DateKind'] = 'String' }      # pwsh 7.5+: a date-like text stays text
    $o = $text | ConvertFrom-Json @a
    if ($o -isnot [System.Collections.IDictionary]) { throw "The stored settings of feed '$Feed' are not a JSON object." }
    return $o
}

function Set-MggFeedSetting {
    # Replaces the console's settings object of the feed; an empty object clears it. At most 16 KB of JSON.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][System.Collections.IDictionary]$Settings)
    $null = Get-MggFeedRow -Store $Store -Name $Feed
    if ($Settings.Count -eq 0) { $null = Remove-MggMeta -Store $Store -Key "Setting:$Feed"; return }
    $json = ConvertTo-Json -InputObject $Settings -Compress -Depth 20
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 16384) { throw 'The settings are larger than 16 KB.' }
    Set-MggMeta -Store $Store -Key "Setting:$Feed" -Value $json
}



function Reset-MggVisitItems {
    # Failed or Parked items of the feed (still present) become Queued, Attempts 0, due now. Returns the number of items.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][ValidateSet('Failed', 'Parked')][string]$Status, [datetime]$NowUtc)
    $f = Get-MggFeedRow -Store $Store -Name $Feed
    if ([string]$f.Shape -ne 'visit') { throw "Feed '$Feed' is not a visit feed." }
    $n = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.VisitRequeue -Parameters @{ feed = $Feed; status = $Status; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)) }
    return [int]$n
}

# ---------------------------------------------------------------- join-key indexes





function Get-MggIndexSql {
    # Pure. The index for one declared join key. The column(s) of the key come first, compared as text without regard to case (a report
    # joins with COLLATE NOCASE: a user principal name is written in any case), then _LoadId, which the views test on every row (sweep:
    # the newest load; delta: loads from the baseline on): the lookup by key finds a row and checks its load from the index alone.
    # A visit table also gets _ItemKey: its view keeps a row when VisitItem says "this item, this load", so the index then answers the
    # whole test and only the one row that is kept is read from the table (measured: three times faster than without).
    # Why not _LoadId first: a visit view takes the load per row from VisitItem, so the planner can never use it as a leading column
    # (measured: minutes), and for a sweep the key first is as good. Name: IX_<Table>_Key_<col>[_<col>...]; Sync-MggIndexes recognises its own by it.
    param([string]$Table, [string[]]$Columns, [string]$Shape = 'sweep')
    Assert-MggName $Table 'table'
    foreach ($c in $Columns) { Assert-MggName $c 'index column' }
    $name = "IX_${Table}_Key_" + ($Columns -join '_')
    $tail = @('"_LoadId"'); if ($Shape -eq 'visit') { $tail += '"_ItemKey"' }
    $cols = (@($Columns | ForEach-Object { '"' + $_ + '" COLLATE NOCASE' }) + $tail) -join ', '
    return @{ Name = $name; Sql = "CREATE INDEX IF NOT EXISTS `"$name`" ON `"$Table`" ($cols)" }
}

function Sync-MggIndexes {
    # Brings the join-key indexes of the feed(s) in line with what the feed declares (Feed.Indexes, from the collector header and the config):
    # builds the ones that are missing, drops engine-named ones (IX_<Table>_Key_*) that are no longer declared. A table that does not
    # exist yet, or a column it does not have yet, is skipped: the next call looks again. Idempotent and cheap when nothing is missing
    # (one catalogue query per table). A table that got an index is analysed (ANALYZE, complete, not sampled: a sample says 1,000 rows per
    # load where there are 66,000) so the planner knows how the rows are spread over loads and keys; -Analyze does that for every table with
    # a declared index, which the runner asks for after each load (the spread changes with every load; the cost is linear in the rows).
    # The tables the views read besides the landing table are analysed with it (Load, and VisitItem for a visit feed): without their
    # numbers the planner guessed 10 rows for "all items of the feed" and, for a LEFT JOIN of two visit views, chose a plan that never finished.
    # Returns what changed: @{ Feed; Table; Index; Result = 'created' | 'dropped'; Seconds }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Feed, [switch]$Analyze)
    $feeds = @(Get-MggFeed -Store $Store -Name $(if ($Feed) { $Feed } else { $null }))
    if ($Feed -and $feeds.Count -eq 0) { throw "Unknown feed '$Feed'." }
    foreach ($f in $feeds) {
        $declared = @(ConvertFrom-MggIndexText ([string]$f.Indexes))
        $owned = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.FeedTables -Parameters @{ feed = $f.Name } | ForEach-Object { [string]$_.TableName })
        $tables = @(@($owned) + @($declared | ForEach-Object { [string]$_.Table }) | Where-Object { $_ } | Sort-Object -Unique)
        $analysed = $false
        foreach ($table in $tables) {
            if ($owned.Count -gt 0 -and -not ($owned | Where-Object { $_ -ieq $table })) { continue }       # declared, but another feed's table
            $exists = Test-MggObject -Store $Store -Name $table -Type 'table'
            if (-not $exists) { continue }
            if (Test-MggLandingPlaceholder -Store $Store -Table $table) { continue }      # a report's empty placeholder: the first load replaces it
            $real = [string](@(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = 'table'; name = $table })[0].name)
            $have = @(Get-MggTableColumns -Store $Store -Name $real)
            $wanted = [System.Collections.Generic.List[object]]::new()
            foreach ($d in @($declared | Where-Object { $_.Table -ieq $table })) {
                $cols = @($d.Columns | ForEach-Object { $c = $_; @($have | Where-Object { $_ -ieq $c })[0] })
                if (@($cols | Where-Object { -not $_ }).Count -gt 0) { continue }                  # a column that has not appeared yet
                $wanted.Add((Get-MggIndexSql -Table $real -Columns $cols -Shape ([string]$f.Shape)))
            }
            $present = @(Invoke-MggQuery -Store $Store -Sql 'SELECT name FROM sqlite_master WHERE type = ''index'' AND tbl_name = @t COLLATE NOCASE' -Parameters @{ t = $real } | ForEach-Object { [string]$_.name })
            $built = $false
            foreach ($w in $wanted) {
                if ($present -contains $w.Name) { continue }
                $sw = [Diagnostics.Stopwatch]::StartNew()
                $null = Invoke-MggNonQuery -Store $Store -Sql $w.Sql
                $built = $true
                [pscustomobject]@{ Feed = [string]$f.Name; Table = $real; Index = $w.Name; Result = 'created'; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1) }
            }
            foreach ($name in $present) {
                if (-not $name.StartsWith("IX_${real}_Key_", [StringComparison]::OrdinalIgnoreCase)) { continue }            # not an index of the engine: left alone
                if (@($wanted | Where-Object { $_.Name -ceq $name }).Count -gt 0) { continue }
                # a declared index whose column has not appeared must not be dropped because of that: only names no declaration can produce
                if (@($declared | Where-Object { $_.Table -ieq $table -and ("IX_${real}_Key_" + ($_.Columns -join '_')) -ieq $name }).Count -gt 0) { continue }
                $null = Invoke-MggNonQuery -Store $Store -Sql ('DROP INDEX IF EXISTS "' + $name + '"')
                [pscustomobject]@{ Feed = [string]$f.Name; Table = $real; Index = $name; Result = 'dropped'; Seconds = 0 }
            }
            if ($built -or ($Analyze -and $wanted.Count -gt 0)) { $null = Invoke-MggNonQuery -Store $Store -Sql ('ANALYZE "' + $real + '"'); $analysed = $true }
        }
        if ($analysed) {
            $null = Invoke-MggNonQuery -Store $Store -Sql 'ANALYZE "Load"'
            if ([string]$f.Shape -eq 'visit') { $null = Invoke-MggNonQuery -Store $Store -Sql 'ANALYZE "VisitItem"' }
        }
    }
}

# ---------------------------------------------------------------- current views, purge

function Update-MggCurrentView {
    # (Re)creates <Table>_Current for every table of the feed that exists. Returns the view names.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed)
    $f = Get-MggFeedRow -Store $Store -Name $Feed
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($t in @($f.Tables) + @(Invoke-MggQuery -Store $Store -Sql $script:Sql.FeedTables -Parameters @{ feed = $Feed } | ForEach-Object { [string]$_.TableName })) {
        if ($t -and -not ($names | Where-Object { $_ -ieq $t })) { $names.Add($t) }
    }
    $done = Use-MggTransaction -Store $Store -Script {
        foreach ($t in $names) {
            $owner = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableOwner -Parameters @{ table = $t })
            if ($owner.Count -eq 0 -or [string]$owner[0].Feed -cne $Feed) { continue }      # not written yet, or another feed's
            $name = [string]$owner[0].TableName
            $idCols = $null
            if ([string]$f.Shape -eq 'delta') { $idCols = (ConvertFrom-MggIdentityText ([string]$f.Identity))[$name]; if (-not $idCols) { continue } }
            if (Set-MggCurrentView -Store $Store -Table $name -Feed $Feed -Shape ([string]$f.Shape) -Identity $idCols) { $name + '_Current' }
        }
    }
    return @($done)
}

function Move-MggTable {
    # A landing table passes to another feed (its old feed has no collector any more). The rows stay as they are, the _Current view of the
    # new feed replaces the old one the next time it is built. Refused when the new feed does not declare the table.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string]$ToFeed)
    $f = Get-MggFeedRow -Store $Store -Name $ToFeed
    if (@($f.Tables | Where-Object { $_ -ieq $Table }).Count -eq 0) { throw "Feed '$ToFeed' does not declare table '$Table'." }
    $n = Invoke-MggNonQuery -Store $Store -Sql 'UPDATE FeedTable SET Feed = @feed WHERE TableName = @table' -Parameters @{ feed = $ToFeed; table = $Table }
    return [int]$n
}

function Write-MggHttpMinute {
    # Writes a batch of counted minutes (Get-MggHttpRecord of the HTTP module) in one transaction, and deletes the minutes older than -KeepDays.
    # A row whose key (MinuteUtc, Connector, ApiHost, Feed, LoadId) is there already is added to: counts and seconds are summed, the maxima
    # are the larger, the minimum is the smaller, the scope text is the newer one. An empty batch only purges. Returns the rows written.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [AllowNull()][AllowEmptyCollection()]$Rows, [int]$KeepDays = 0, [datetime]$NowUtc)
    $batch = @($Rows | Where-Object { $null -ne $_ })
    $cols = ($script:HttpColumns | ForEach-Object { '"' + $_ + '"' }) -join ', '
    $vals = ($script:HttpColumns | ForEach-Object { '@' + $_ }) -join ', '
    $sum = ($script:HttpSumColumns | ForEach-Object { '"' + $_ + '" = "' + $_ + '" + excluded."' + $_ + '"' }) -join ', '
    $sql = "INSERT INTO HttpMinute ($cols) VALUES ($vals) ON CONFLICT (MinuteUtc, Connector, ApiHost, Feed, LoadId) DO UPDATE SET $sum, " +
           '"LatencyMaxMs" = MAX("LatencyMaxMs", excluded."LatencyMaxMs"), ' +
           '"MaxLimitPct" = CASE WHEN excluded."MaxLimitPct" IS NULL THEN "MaxLimitPct" WHEN "MaxLimitPct" IS NULL OR excluded."MaxLimitPct" > "MaxLimitPct" THEN excluded."MaxLimitPct" ELSE "MaxLimitPct" END, ' +
           '"RemainingLimit" = CASE WHEN excluded."MinRemaining" IS NOT NULL AND ("MinRemaining" IS NULL OR excluded."MinRemaining" < "MinRemaining") THEN excluded."RemainingLimit" ELSE "RemainingLimit" END, ' +
           '"MinRemaining" = CASE WHEN excluded."MinRemaining" IS NOT NULL AND ("MinRemaining" IS NULL OR excluded."MinRemaining" < "MinRemaining") THEN excluded."MinRemaining" ELSE "MinRemaining" END, ' +
           '"ThrottleScope" = COALESCE(excluded."ThrottleScope", "ThrottleScope")'
    $cutoff = $null
    if ($KeepDays -gt 0) { $cutoff = ConvertTo-MggUtcText ((Get-MggNow $NowUtc).AddDays(-$KeepDays)) }
    $n = Use-MggTransaction -Store $Store -Script {
        $w = 0
        foreach ($r in $batch) {
            $p = @{}
            foreach ($c in $script:HttpColumns) {
                $v = Get-MggRowValue $r $c
                if ($null -eq $v -and $c -in $script:HttpTextColumns) { $v = '' }
                $p[$c] = $v
            }
            $null = Invoke-MggNonQuery -Store $Store -Sql $sql -Parameters $p
            $w++
        }
        if ($cutoff) { $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM HttpMinute WHERE MinuteUtc < @cutoff' -Parameters @{ cutoff = $cutoff } }
        $w
    }
    return [int]$n
}

function Remove-MggOldLoads {
    # Deletes landing rows of loads started more than -KeepDays ago which no _Current view shows. The ledger rows stay. Returns the rows deleted.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][int]$KeepDays, [datetime]$NowUtc)
    if ($KeepDays -lt 1) { throw "Invalid -KeepDays $KeepDays`: at least 1." }
    $cutoff = ConvertTo-MggUtcText ((Get-MggNow $NowUtc).AddDays(-$KeepDays))
    $tables = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.AllFeedTables)
    $total = Use-MggTransaction -Store $Store -Script {
        $sum = 0
        foreach ($t in $tables) {
            if (-not (Test-MggObject -Store $Store -Name ([string]$t.TableName) -Type 'table')) { continue }
            $sql = Get-MggPurgeSql -Table ([string]$t.TableName) -Shape ([string]$t.Shape)
            $sum += Invoke-MggNonQuery -Store $Store -Sql $sql -Parameters @{ cutoff = $cutoff; feed = [string]$t.Feed }
        }
        # A load whose publish is still owed (Pending or Failed) and whose rows are gone now can never be published: Superseded, with the reason.
        # The purge itself does not wait for publishing (DESIGN.md section 14).
        $owed = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.PublishOwedOld -Parameters @{ cutoff = $cutoff })
        foreach ($o in $owed) {
            $has = $false
            foreach ($t in @($tables | Where-Object { [string]$_.Feed -ceq [string]$o.Feed })) {
                if (-not (Test-MggObject -Store $Store -Name ([string]$t.TableName) -Type 'table')) { continue }
                if (@(Invoke-MggQuery -Store $Store -Sql ('SELECT 1 FROM "' + [string]$t.TableName + '" WHERE "_LoadId" = @load LIMIT 1') -Parameters @{ load = $o.LoadId }).Count -gt 0) { $has = $true; break }
            }
            if (-not $has) {
                $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishSuperseded -Parameters @{ load = $o.LoadId; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)); error = "the rows of load $($o.LoadId) were removed (older than $KeepDays days) before they were published" }
            }
        }
        $sum
    }
    return [int]$total
}

# ---------------------------------------------------------------- the seam: everything the engine needs from the store, as data in and data out
# Callers outside this module never write SQL. Two things are SQL the operator wrote and are only routed through here:
# Invoke-MggKeysQuery (the `Keys` statement in a visit collector's header) and Install-MggViewText (the statements of a report's views.sql).



function ConvertTo-MggSqlLiteral {
    # A value as a SQL string literal: quotes doubled. The value is data, never SQL text.
    param([string]$Value)
    if ($Value.IndexOf([char]0) -ge 0) { throw 'A value holds a NUL character.' }
    "'" + $Value.Replace("'", "''") + "'"
}



# ---- catalogue

function Get-MggTableList {
    # Tables and views of the store: @{ Name; Type = table | view; Definition = the text the store keeps for it }. -Name: that one only (any case), as the store spells it.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Name)
    $n = if ($PSBoundParameters.ContainsKey('Name')) { $Name } else { $null }
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectList -Parameters @{ name = $n })) {
        [pscustomobject]@{ Name = [string]$r.name; Type = [string]$r.type; Definition = [string]$r.sql }
    }
}

function Get-MggRowCount {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table)
    Assert-MggSafeName $Table 'table'
    [int]@(Invoke-MggQuery -Store $Store -Sql "SELECT COUNT(*) AS N FROM [$Table]")[0].N
}

function Assert-MggReadable {
    # Throws the store's own error when the table or view cannot be read (a missing table or column behind a view shows here).
    # EXPLAIN only prepares the statement, which is where a missing table or column is found; "LIMIT 0" ran the materialised parts of a view
    # first (two retention views were slow at large size).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name)
    Assert-MggSafeName $Name 'view'
    $null = @(Invoke-MggQuery -Store $Store -Sql "EXPLAIN SELECT * FROM [$Name]")
}

# ---- rows of a table

function Get-MggLoadRange {
    # Of one load in one landing table: @{ N = rows; Lo = first _RowId; Hi = last _RowId } (Lo and Hi are $null when there are no rows).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][long]$LoadId)
    Assert-MggSafeName $Table 'table'
    @(Invoke-MggQuery -Store $Store -Sql ('SELECT COUNT(*) AS N, MIN("_RowId") AS Lo, MAX("_RowId") AS Hi FROM "' + $Table + '" WHERE "_LoadId" = @load') -Parameters @{ load = $LoadId })[0]
}

function Get-MggViewRows {
    # Optional. The rows of a named table or view as [pscustomobject], filtered by column-equals, ordered, capped. The caller writes no SQL:
    # the view and every column name are checked against the store's own catalogue (any case in, the store's spelling used), values travel as parameters.
    #   -Where   column -> value; all must be equal; a $null value means "is NULL"
    #   -OrderBy 'Col' or 'Col DESC' (or ASC), in order
    #   -Limit   at most n rows (0 or absent: all)
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$View, [System.Collections.IDictionary]$Where, [string[]]$OrderBy, [long]$Limit)
    $obj = @(Get-MggTableList -Store $Store -Name $View)
    if ($obj.Count -eq 0) { throw "Unknown table or view '$View'." }
    $name = $obj[0].Name
    $cols = @(Get-MggTableColumns -Store $Store -Name $name)
    $find = { param([string]$c) $hit = @($cols | Where-Object { $_ -ieq $c }); if ($hit.Count -eq 0) { throw "Unknown column '$c' in '$name'." }; $hit[0] }
    $sql = 'SELECT * FROM "' + $name + '"'
    $p = [ordered]@{}
    $conds = [System.Collections.Generic.List[string]]::new()
    if ($Where) {
        $i = 0
        foreach ($k in @($Where.Keys)) {
            $c = & $find ([string]$k)
            if ($null -eq $Where[$k]) { $conds.Add('"' + $c + '" IS NULL') }
            else { $i++; $conds.Add('"' + $c + '" = @w' + $i); $p["w$i"] = $Where[$k] }
        }
    }
    if ($conds.Count -gt 0) { $sql += ' WHERE ' + ($conds -join ' AND ') }
    $ord = [System.Collections.Generic.List[string]]::new()
    foreach ($o in @($OrderBy)) {
        if ([string]::IsNullOrWhiteSpace($o)) { continue }
        $m = [regex]::Match($o.Trim(), '^(?<c>\S+)(\s+(?<d>ASC|DESC))?$', 'IgnoreCase')
        if (-not $m.Success) { throw "Invalid order '$o'." }
        $ord.Add('"' + (& $find $m.Groups['c'].Value) + '"' + $(if ($m.Groups['d'].Success) { ' ' + $m.Groups['d'].Value.ToUpperInvariant() } else { '' }))
    }
    if ($ord.Count -gt 0) { $sql += ' ORDER BY ' + ($ord -join ', ') }
    if ($Limit -gt 0) { $sql += ' LIMIT ' + $Limit.ToString([Globalization.CultureInfo]::InvariantCulture) }
    Invoke-MggQuery -Store $Store -Sql $sql -Parameters $p
}

function Save-MggNotifyState {
    # Optional. The notification engine's own tables, in ONE transaction: the notice ledger and the run record (docs\notifications.md). The caller writes no SQL.
    #   -Notices  objects with Audience, Recipient, Pack, Rule, ObjectKey: one more notice to that recipient for that finding (the row is made on the first)
    #   -SteppedUp  the same shape: the finding stepped up to the next audience     -Forget  the same shape: the notices of a finding the engine has closed are forgotten
    #   -Run      Mode, Sender, Mails: one row in NotifyRun
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Definition, [Parameter(Mandatory)][string]$NowUtc, [object[]]$Notices, [object[]]$SteppedUp, [object[]]$Forget, $Run)
    $key = { param($x) @{ d = $Definition; a = [string]$x.Audience; r = [string]$x.Recipient; p = [string]$x.Pack; u = [string]$x.Rule; k = [string]$x.ObjectKey } }
    $where = 'Definition = @d AND Audience = @a AND Recipient = @r AND Pack = @p AND Rule = @u AND ObjectKey = @k'
    Use-MggTransaction -Store $Store -Script {
        foreach ($n in @($Notices | Where-Object { $_ })) {
            $p = & $key $n; $p['n'] = $NowUtc
            $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT INTO NotifyLedger (Definition, Audience, Recipient, Pack, Rule, ObjectKey, FirstNotifiedUtc, LastNotifiedUtc, TimesNotified) VALUES (@d, @a, @r, @p, @u, @k, @n, @n, 1) ON CONFLICT (Definition, Audience, Recipient, Pack, Rule, ObjectKey) DO UPDATE SET TimesNotified = TimesNotified + 1, LastNotifiedUtc = @n' -Parameters $p
        }
        foreach ($s in @($SteppedUp | Where-Object { $_ })) { $p = & $key $s; $p['n'] = $NowUtc; $null = Invoke-MggNonQuery -Store $Store -Sql "UPDATE NotifyLedger SET SteppedUpUtc = @n WHERE $where" -Parameters $p }
        foreach ($f in @($Forget | Where-Object { $_ })) { $null = Invoke-MggNonQuery -Store $Store -Sql "DELETE FROM NotifyLedger WHERE $where" -Parameters (& $key $f) }
        if ($Run) { $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO NotifyRun (Definition, RunUtc, Mode, Sender, Mails) VALUES (@d, @n, @m, @s, @c)' -Parameters @{ d = $Definition; n = $NowUtc; m = [string]$Run.Mode; s = [string]$Run.Sender; c = [int]$Run.Mails } }
    }
}

function Add-MggNotifySent {
    # Optional. One row in the sent-log of the optional mail sender: what was handed to the mail system, to whom, in which mode and with which result. The body is never kept, only its hash.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Definition, [Parameter(Mandatory)][string]$Recipient, [Parameter(Mandatory)][string]$ContentHash, [Parameter(Mandatory)][string]$SentUtc,
          [Parameter(Mandatory)][string]$Mode, [Parameter(Mandatory)][string]$Sender, [Parameter(Mandatory)][string]$Result)
    $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO NotifySent (Definition, Recipient, ContentHash, SentUtc, Mode, Sender, Result) VALUES (@d, @r, @h, @t, @m, @s, @x)' -Parameters @{ d = $Definition; r = $Recipient; h = $ContentHash; t = $SentUtc; m = $Mode; s = $Sender; x = $Result }
}

function Invoke-MggStoreCheckpoint {
    # Optional. Folds the write-ahead log into the store file as far as readers allow (PASSIVE: never waits, never blocks a reader or a writer) or completely (TRUNCATE: the log is emptied; waits only
    # as long as the store's busy timeout). Returns @{ Busy; LogFrames; Checkpointed }, or $null when the store is not in WAL mode or the statement was refused. Never throws.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [ValidateSet('Passive', 'Truncate')][string]$Mode = 'Passive')
    try {
        $r = @(Invoke-MggQuery -Store $Store -Sql ('PRAGMA wal_checkpoint(' + $Mode.ToUpperInvariant() + ')'))
        if ($r.Count -eq 0) { return $null }
        $v = @($r[0].PSObject.Properties | ForEach-Object { $_.Value })
        [pscustomobject]@{ Busy = [int]$v[0]; LogFrames = [int]$v[1]; Checkpointed = [int]$v[2] }
    } catch { $null }
}

function Get-MggRowReader {
    # An open forward-only reader over a table or view. Returns @{ Reader; Command } and a Dispose() that closes both; the reader is a
    # System.Data.Common.DbDataReader (Read, GetValue, FieldCount, GetName), the same for every back end.
    #   -Limit n        at most n rows (0 or absent: all)
    #   -LoadId, -RowIdFrom, -RowIdTo   the rows of one load, read as a range scan of the landing table in _RowId order (the rows of a load sit
    #                   next to each other); no sort, nothing held in memory. NOT INDEXED keeps the planner from choosing the _LoadId index and sorting.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Columns,
        [long]$Limit, [long]$LoadId, [long]$RowIdFrom, [long]$RowIdTo
    )
    Assert-MggSafeName $Table 'table'
    foreach ($c in $Columns) { Assert-MggSafeName $c 'column' }
    $list = ($Columns | ForEach-Object { '"' + $_ + '"' }) -join ', '
    $p = @{}
    if ($PSBoundParameters.ContainsKey('LoadId')) {
        $sql = 'SELECT ' + $list + ' FROM "' + $Table + '" NOT INDEXED WHERE "_RowId" >= @lo AND "_RowId" <= @hi AND "_LoadId" = @load ORDER BY "_RowId"'
        $p = @{ lo = $RowIdFrom; hi = $RowIdTo; load = $LoadId }
    }
    else { $sql = 'SELECT ' + $list + ' FROM "' + $Table + '"' }
    if ($Limit -gt 0) { $sql += ' LIMIT ' + $Limit.ToString([Globalization.CultureInfo]::InvariantCulture) }
    $cmd = New-MggCommand -Store $Store -Sql $sql -Parameters $p
    try { $reader = $cmd.ExecuteReader() } catch { $cmd.Dispose(); throw }
    $o = [pscustomobject]@{ Reader = $reader; Command = $cmd }
    $o | Add-Member -MemberType ScriptMethod -Name Dispose -Value { try { $this.Reader.Dispose() } catch { }; try { $this.Command.Dispose() } catch { } }
    $o
}

# ---- feeds, loads, freshness

function Get-MggFeedTable {
    # Which feed owns which landing table: @{ Feed; TableName }, by table name. -Feed and -Table narrow it down.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, $Feed, $Table)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.FeedTableList -Parameters @{ feed = $Feed; table = $Table }
}

function Get-MggLoadList {
    # Loads, newest first: LoadId, Feed, Status, StartedUtc, EndedUtc, RowCount, ItemsTotal, ItemsDone, ItemsFailed, Error, Host (NULL: a load made before the column existed).
    # -Feed and -Status narrow it down ($null = any); -Limit caps it (absent: all).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, $Feed, $Status, [long]$Limit = -1)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.LoadList -Parameters @{ feed = $Feed; status = $Status; limit = $Limit }
}

function Get-MggNewestLoadStart {
    # StartedUtc of the newest load of any feed, or $null.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Invoke-MggScalar -Store $Store -Sql $script:Sql.LoadNewestStart
}

function Get-MggLoadStartByFeed {
    # @{ Feed; LastStarted; LastHost } per feed that has a load (LastHost: Load.Host of its newest load; NULL when unknown).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.LoadStartByFeed
}

function Get-MggLoadSummary {
    # The load ledger summed up for the console; one grouped query per -Kind. Optional in the contract (the console falls back to Get-MggLoadList).
    #   -Kind Feed  one row per feed: Feed, Loads, Loads24, Complete, WithItemFailures, Failed, AvgSeconds (of the loads started since -SinceUtc), then
    #               Running (loads of the feed still marked Running), Done24 (Complete) and Failed24 (Failed or Partial) among the loads started since -Since24Utc,
    #               LastFailUtc and LastFailError (EndedUtc, or StartedUtc, and Error of the newest Failed or Partial load, whatever its age), then the newest
    #               load of the feed whatever its age: LastLoadId, LastStatus, LastStartedUtc, LastEndedUtc, LastError, LastItemsTotal, LastItemsDone, LastItemsFailed.
    #   -Kind Day   one row per feed and UTC day since -SinceUtc: Feed, Day (yyyy-MM-dd), Loads, AvgSeconds, Rows.
    #   -Kind Host  one row per host that started a load since -SinceUtc: Host (NULL: loads made before the host was recorded), Loads, Failed.
    # -SinceUtc, -Since24Utc: UTC text as the ledger holds it (yyyy-MM-ddTHH:mm:ssZ).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('Feed', 'Day', 'Host')][string]$Kind, [Parameter(Mandatory)][string]$SinceUtc, [string]$Since24Utc)
    if (-not $Since24Utc) { $Since24Utc = $SinceUtc }
    $dur = '(julianday(l.EndedUtc) - julianday(l.StartedUtc)) * 86400'
    if ($Kind -eq 'Day') {
        return Invoke-MggQuery -Store $Store -Parameters @{ since = $SinceUtc } -Sql ('SELECT l.Feed, substr(l.StartedUtc, 1, 10) AS Day, COUNT(*) AS Loads, AVG(CASE WHEN l.EndedUtc IS NOT NULL THEN ' + $dur + ' END) AS AvgSeconds, SUM(COALESCE(l."Rows", 0)) AS "Rows" FROM "Load" AS l WHERE l.StartedUtc >= @since GROUP BY l.Feed, substr(l.StartedUtc, 1, 10)')
    }
    if ($Kind -eq 'Host') {
        return Invoke-MggQuery -Store $Store -Parameters @{ since = $SinceUtc } -Sql 'SELECT l.Host AS Host, COUNT(*) AS Loads, SUM(CASE WHEN l.Status IN (''Failed'', ''Partial'') THEN 1 ELSE 0 END) AS Failed FROM "Load" AS l WHERE l.StartedUtc >= @since GROUP BY l.Host'
    }
    Invoke-MggQuery -Store $Store -Parameters @{ since = $SinceUtc; since24 = $Since24Utc } -Sql ('SELECT g.Feed, g.Loads, g.Loads24, g.Complete, g.WithItemFailures, g.Failed, g.AvgSeconds, g.Running, g.Done24, g.Failed24, COALESCE(f.EndedUtc, f.StartedUtc) AS LastFailUtc, f.Error AS LastFailError, g.LastLoadId, x.Status AS LastStatus, x.StartedUtc AS LastStartedUtc, x.EndedUtc AS LastEndedUtc, x.Error AS LastError, x.ItemsTotal AS LastItemsTotal, x.ItemsDone AS LastItemsDone, x.ItemsFailed AS LastItemsFailed FROM (' +
        'SELECT l.Feed, SUM(CASE WHEN l.StartedUtc >= @since THEN 1 ELSE 0 END) AS Loads, SUM(CASE WHEN l.StartedUtc >= @since24 THEN 1 ELSE 0 END) AS Loads24, ' +
        'SUM(CASE WHEN l.StartedUtc >= @since AND l.Status = ''Complete'' AND COALESCE(l.ItemsFailed, 0) = 0 THEN 1 ELSE 0 END) AS Complete, ' +
        'SUM(CASE WHEN l.StartedUtc >= @since AND (l.Status = ''Partial'' OR (l.Status = ''Complete'' AND COALESCE(l.ItemsFailed, 0) > 0)) THEN 1 ELSE 0 END) AS WithItemFailures, ' +
        'SUM(CASE WHEN l.StartedUtc >= @since AND l.Status = ''Failed'' THEN 1 ELSE 0 END) AS Failed, ' +
        'AVG(CASE WHEN l.StartedUtc >= @since AND l.EndedUtc IS NOT NULL THEN ' + $dur + ' END) AS AvgSeconds, ' +
        'SUM(CASE WHEN l.Status = ''Running'' THEN 1 ELSE 0 END) AS Running, ' +
        'SUM(CASE WHEN l.StartedUtc >= @since24 AND l.Status = ''Complete'' THEN 1 ELSE 0 END) AS Done24, ' +
        'SUM(CASE WHEN l.StartedUtc >= @since24 AND l.Status IN (''Failed'', ''Partial'') THEN 1 ELSE 0 END) AS Failed24, ' +
        'MAX(CASE WHEN l.Status IN (''Failed'', ''Partial'') THEN l.LoadId END) AS LastFailId, MAX(l.LoadId) AS LastLoadId FROM "Load" AS l GROUP BY l.Feed) AS g ' +
        'INNER JOIN "Load" AS x ON x.LoadId = g.LastLoadId LEFT JOIN "Load" AS f ON f.LoadId = g.LastFailId')
}

function Get-MggHttpSummary {
    # The engine's record of its own HTTP calls (the Http_* views) summed up for the console's Throttling tab; one grouped read per -Kind. Optional in the contract:
    # a provider without it makes the tab say "not available with this store provider". Plain rows, UTC text as everywhere (yyyy-MM-ddTHH:mm:ssZ).
    # -Hours: how far back, counted from now (default 24, 1 to 8760).
    #   -Kind Connector  one row per connector that made a call in that time or has a headroom: Connector, Calls, ActiveMinutes (minutes with a call), PeakPerMinute, Throttled (refused calls),
    #                    WaitedSec (cooldown + backoff + pacing), LatencyMs (sum), MaxLimitPct (highest share of a service limit seen, or NULL), Warnings; and the headroom the
    #                    engine learned over the whole record: SafeCallsPerMinute, RefusedAtCallsPerMinute (NULL when not known).
    #   -Kind Hour       one row per connector and UTC hour: Connector, HourUtc (yyyy-MM-ddTHH:00:00Z), Calls, Throttled; hours with no call have no row.
    #   -Kind Minute     one row per connector and UTC minute: Connector, MinuteUtc (yyyy-MM-ddTHH:mm:00Z), Calls, Throttled. For short periods (a few hours).
    #   -Kind Event      the minutes in which the service refused calls, newest first: MinuteUtc, Connector, Feed, Refusals, CallsMinuteBefore, ToldWaitSec, ThrottleScope.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('Connector', 'Hour', 'Minute', 'Event')][string]$Kind, [ValidateRange(1, 8760)][int]$Hours = 24)
    $fmt = "yyyy-MM-dd'T'HH:mm:ss'Z'"
    $now = [datetime]::UtcNow
    $since = $now.AddHours(-$Hours)
    if ($Kind -eq 'Hour') { $since = [datetime]::new($since.Year, $since.Month, $since.Day, $since.Hour, 0, 0, [DateTimeKind]::Utc) }
    $p = @{ s = $since.ToString($fmt, [Globalization.CultureInfo]::InvariantCulture) }
    switch ($Kind) {
        'Minute' { Invoke-MggQuery -Store $Store -Parameters $p -Sql 'SELECT Connector, MinuteUtc, Calls, Throttled FROM Http_ConnectorMinute WHERE MinuteUtc >= @s ORDER BY MinuteUtc' }
        'Hour' { Invoke-MggQuery -Store $Store -Parameters $p -Sql 'SELECT Connector, HourUtc, Calls, Throttled FROM Http_ConnectorHour WHERE HourUtc >= @s ORDER BY HourUtc' }
        'Event' { Invoke-MggQuery -Store $Store -Parameters $p -Sql 'SELECT MinuteUtc, Connector, Feed, Refusals, CallsMinuteBefore, ToldWaitSec, ThrottleScope FROM Http_ThrottleEvent WHERE MinuteUtc >= @s ORDER BY MinuteUtc DESC' }
        default {
            Invoke-MggQuery -Store $Store -Parameters $p -Sql ('SELECT c.Connector, d.Calls, d.ActiveMinutes, d.PeakPerMinute, d.Throttled, d.WaitedSec, d.LatencyMs, d.MaxLimitPct, d.Warnings, h.SafeCallsPerMinute, h.RefusedAtCallsPerMinute FROM ' +
                '(SELECT Connector FROM Http_Headroom UNION SELECT Connector FROM Http_ConnectorMinute WHERE MinuteUtc >= @s) AS c LEFT JOIN (' +
                'SELECT Connector, SUM(Calls) AS Calls, COUNT(*) AS ActiveMinutes, MAX(Calls) AS PeakPerMinute, SUM(Throttled) AS Throttled, SUM(WaitCooldownSec + WaitBackoffSec + WaitPacingSec) AS WaitedSec, SUM(LatencySumMs) AS LatencyMs, MAX(MaxLimitPct) AS MaxLimitPct, SUM(Warnings) AS Warnings ' +
                'FROM Http_ConnectorMinute WHERE MinuteUtc >= @s GROUP BY Connector) AS d ON d.Connector = c.Connector LEFT JOIN Http_Headroom AS h ON h.Connector = c.Connector ORDER BY c.Connector')
        }
    }
}

# ---- hosts (optional in the contract): the machines runners run on, and whether each may collect

function Register-MggHost {
    # A runner records its machine: a new host is inserted (Enabled = 1), a known one gets LastSeenUtc = now. Returns the row (Get-MggHost's columns).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [datetime]$NowUtc)
    $p = @{ name = $Name; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)) }
    Use-MggTransaction -Store $Store -Script {
        if ((Invoke-MggNonQuery -Store $Store -Sql $script:Sql.HostSeen -Parameters $p) -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.HostInsert -Parameters $p }
    }
    @(Invoke-MggQuery -Store $Store -Sql $script:Sql.HostGet -Parameters @{ name = $Name })[0]
}

function Get-MggHost {
    # Hosts, by name: Name, FirstSeenUtc, LastSeenUtc, Enabled (1 or 0), Note, ChangedUtc, ChangedBy. -Name: that host only (names compare without regard to case).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Name)
    if ($Name) { return Invoke-MggQuery -Store $Store -Sql $script:Sql.HostGet -Parameters @{ name = $Name } }
    Invoke-MggQuery -Store $Store -Sql $script:Sql.HostList
}

function Set-MggHost {
    # The operator's settings of a host: -Enabled and/or -Note (given = changed; an empty or null note clears it), with ChangedUtc and -ChangedBy. A host not known yet is created
    # (FirstSeenUtc = LastSeenUtc = now), so a host can be excluded before its runner has ever run. Returns the row.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [bool]$Enabled, [AllowNull()][string]$Note, [string]$ChangedBy, [datetime]$NowUtc)
    $now = ConvertTo-MggUtcText (Get-MggNow $NowUtc)
    $p = @{ name = $Name; now = $now }
    $setEnabled = $PSBoundParameters.ContainsKey('Enabled'); $setNote = $PSBoundParameters.ContainsKey('Note')      # not inside the script block: it has its own $PSBoundParameters
    Use-MggTransaction -Store $Store -Script {
        if (@(Invoke-MggQuery -Store $Store -Sql $script:Sql.HostGet -Parameters @{ name = $Name }).Count -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.HostInsert -Parameters $p }
        if ($setEnabled) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.HostSetEnabled -Parameters @{ name = $Name; enabled = $(if ($Enabled) { 1 } else { 0 }); now = $now; by = $ChangedBy } }
        if ($setNote) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.HostSetNote -Parameters @{ name = $Name; note = $(if ($Note) { $Note } else { $null }); now = $now; by = $ChangedBy } }      # an empty note is no note
    }
    @(Invoke-MggQuery -Store $Store -Sql $script:Sql.HostGet -Parameters @{ name = $Name })[0]
}

function Get-MggFreshness {
    # The freshness view of -Kind Feed | Visit | Publish, one row per feed (all columns). -Feed: that feed only (Feed kind).
    # -Summary: the columns and order the -List display shows.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('Feed', 'Visit', 'Publish')][string]$Kind, $Feed, [switch]$Summary)
    switch ($Kind) {
        'Feed'    { if ($Summary) { Invoke-MggQuery -Store $Store -Sql $script:Sql.FreshnessFeedSum } else { Invoke-MggQuery -Store $Store -Sql $script:Sql.FreshnessFeed -Parameters @{ feed = $Feed } } }
        'Visit'   { if ($Summary) { Invoke-MggQuery -Store $Store -Sql $script:Sql.FreshnessVisitSum } else { Invoke-MggQuery -Store $Store -Sql $script:Sql.FreshnessVisit } }
        'Publish' { Invoke-MggQuery -Store $Store -Sql $script:Sql.FreshnessPublish }
    }
}

# ---- visit items

function Get-MggVisitNextDue {
    # @{ Feed; NextDueUtc }: the earliest due time of the items of each feed that are present and not running.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.VisitNextDue
}

function Get-MggVisitItemCount {
    # Present items of every feed in -Status.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Status)
    [int](Invoke-MggScalar -Store $Store -Sql $script:Sql.VisitCount -Parameters @{ status = $Status })
}

function Get-MggVisitItemList {
    # Present items, those attempted last first: Feed, ItemKey, Status, Attempts, DueUtc, LastAttemptUtc, LastSuccessUtc, Error.
    # -Feed ($null = every feed), -Status (any of them), -Limit.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, $Feed, [string[]]$Status, [Parameter(Mandatory)][int]$Limit)
    $p = @{ feed = $Feed; limit = $Limit }
    $in = ''
    $s = @($Status | Where-Object { $_ })
    if ($s.Count -gt 0) {
        $names = @(); for ($i = 0; $i -lt $s.Count; $i++) { $names += "@s$i"; $p["s$i"] = $s[$i] }
        $in = ' AND Status IN (' + ($names -join ', ') + ')'
    }
    Invoke-MggQuery -Store $Store -Sql ('SELECT Feed, ItemKey, Status, Attempts, DueUtc, LastAttemptUtc, LastSuccessUtc, Error FROM VisitItem WHERE Present = 1 AND (@feed IS NULL OR Feed = @feed)' + $in + ' ORDER BY COALESCE(LastAttemptUtc, DueUtc) DESC, Feed, ItemKey LIMIT @limit') -Parameters $p
}

function Set-MggVisitDueNow {
    # Every item of the feed that is present and not running is due at -NowUtc (text). Returns the items changed.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][string]$NowUtc)
    Invoke-MggNonQuery -Store $Store -Sql $script:Sql.VisitDueNow -Parameters @{ feed = $Feed; now = $NowUtc }
}

# ---- operator state in Meta

function Get-MggMetaList {
    # The Meta rows whose key starts with -Prefix: @{ Key; Value }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Prefix)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.MetaPrefix -Parameters @{ prefix = $Prefix }
}

# ---- publish bookkeeping (table Publish, DESIGN.md section 14)

function Get-MggPublish {
    # The bookkeeping row of one load (@( ) when there is none): LoadId, Feed, Provider, Status, Attempts, Rows, StartedUtc, EndedUtc, Error.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][long]$LoadId)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.PublishGet -Parameters @{ load = $LoadId }
}

function Set-MggPublishPending {
    # The load is owed to -Provider: Pending, with -Attempts so far. Updates the row of the load, or adds it.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][long]$LoadId, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][string]$Provider, [Parameter(Mandatory)][int]$Attempts, [Parameter(Mandatory)][string]$NowUtc)
    $p = @{ load = $LoadId; feed = $Feed; provider = $Provider; attempts = $Attempts; now = $NowUtc }
    if ((Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishPending -Parameters $p) -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishInsert -Parameters $p }
}

function Add-MggPublishPending {
    # A new Pending row for a load that has none.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][long]$LoadId, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][string]$Provider, [Parameter(Mandatory)][string]$NowUtc)
    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishInsert -Parameters @{ load = $LoadId; feed = $Feed; provider = $Provider; attempts = 0; now = $NowUtc }
}

function Set-MggPublishComplete {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][long]$LoadId, [Parameter(Mandatory)][long]$Rows, [Parameter(Mandatory)][string]$NowUtc)
    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishComplete -Parameters @{ load = $LoadId; rows = $Rows; now = $NowUtc }
}

function Set-MggPublishFailed {
    # Failed, one attempt more, with the (already shortened) error text.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][long]$LoadId, [string]$ErrorText, [Parameter(Mandatory)][string]$NowUtc)
    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishFailed -Parameters @{ load = $LoadId; error = $ErrorText; now = $NowUtc }
}

function Set-MggPublishSuperseded {
    # The feed's Pending and Failed loads older than -BeforeLoadId are Superseded. Returns how many.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][long]$BeforeLoadId, [Parameter(Mandatory)][string]$NowUtc)
    Invoke-MggNonQuery -Store $Store -Sql $script:Sql.PublishOlder -Parameters @{ feed = $Feed; load = $BeforeLoadId; now = $NowUtc }
}

function Get-MggPublishOwedLoad {
    # Loads of the feed after -AfterLoadId that are Complete, or in -AltStatus with rows, and not yet published (no row, Pending or Failed), oldest first:
    # LoadId, StartedUtc, EndedUtc, PLoad, PStatus, PAttempts, PEnded (the P columns are the bookkeeping row, $null when there is none).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [Parameter(Mandatory)][long]$AfterLoadId, [Parameter(Mandatory)][string]$AltStatus)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.PublishOwedLoads -Parameters @{ feed = $Feed; from = $AfterLoadId; alt = $AltStatus }
}

# ---- setup rows (table PropertySetup) and setup tables

function Get-MggSetupRow {
    # SetupName, Source, PropertyKey, OutputName, Enabled; by Source, OutputName, PropertyKey. -Source narrows it down, -EnabledOnly drops the switched-off rows.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, $Source, [switch]$EnabledOnly)
    Invoke-MggQuery -Store $Store -Sql $script:Sql.SetupList -Parameters @{ source = $Source; enabledOnly = [int][bool]$EnabledOnly }
}

function Get-MggSetupSource {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    @(Invoke-MggQuery -Store $Store -Sql $script:Sql.SetupSources | ForEach-Object { [string]$_.Source })
}

function Test-MggSetupRow {
    # $true when the source has a row with that PropertyKey (-PropertyKey) or that OutputName (-OutputName, any case).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Source, [string]$PropertyKey, [string]$OutputName)
    if ($PSBoundParameters.ContainsKey('PropertyKey')) { return (@(Invoke-MggQuery -Store $Store -Sql $script:Sql.SetupHasKey -Parameters @{ s = $Source; k = $PropertyKey }).Count -gt 0) }
    return (@(Invoke-MggQuery -Store $Store -Sql $script:Sql.SetupHasOutput -Parameters @{ s = $Source; o = $OutputName }).Count -gt 0)
}

function Add-MggSetupRow {
    # One new, enabled setup row.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$SetupName, [Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$PropertyKey, [Parameter(Mandatory)][string]$OutputName)
    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.SetupInsert -Parameters @{ setupName = $SetupName; source = $Source; propertyKey = $PropertyKey; outputName = $OutputName }
}

function Set-MggSetupEnabled {
    # Switches a row on or off. Returns the rows changed (0 = no such row).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$PropertyKey, [Parameter(Mandatory)][bool]$Enabled)
    Invoke-MggNonQuery -Store $Store -Sql $script:Sql.SetupSetEnabled -Parameters @{ e = $Enabled; s = $Source; k = $PropertyKey }
}

function Sync-MggSetupRows {
    # -Rows: hashtables setupName, source, propertyKey, outputName (already checked). Upserts on (Source, PropertyKey); Enabled of an existing row is
    # kept. Rows of the (SetupName, Source) pairs named in -Rows that are not in -Rows are deleted: the list is the whole truth for its pairs.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rows)
    Use-MggTransaction -Store $Store -Script {
        foreach ($p in $Rows) {
            $n = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.SetupUpdate -Parameters $p
            if ($n -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.SetupInsert -Parameters $p }
        }
        $pairs = @{}
        foreach ($p in $Rows) {
            $id = "$($p.setupName)`n$($p.source)"
            if (-not $pairs.ContainsKey($id)) { $pairs[$id] = @{ setupName = $p.setupName; source = $p.source; keys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase) } }
            $null = $pairs[$id].keys.Add($p.propertyKey)
        }
        foreach ($pair in $pairs.Values) {
            $q = @{ setupName = $pair.setupName; source = $pair.source }
            foreach ($row in @(Invoke-MggQuery -Store $Store -Sql $script:Sql.SetupKeys -Parameters $q)) {
                if (-not $pair.keys.Contains([string]$row.PropertyKey)) {
                    $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.SetupDelete -Parameters ($q + @{ propertyKey = [string]$row.PropertyKey })
                }
            }
        }
    }
}

function New-MggSetupTable {
    # Drops -Table and makes it again with -Columns (all TEXT), fills it from -Rows (objects with a property per column; empty cells are NULL,
    # a row with no cell filled is skipped) and keeps -MetaValue under Meta key -MetaKey, in one transaction. Returns the rows written.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Columns, [AllowEmptyCollection()][object[]]$Rows, [Parameter(Mandatory)][string]$MetaKey, [Parameter(Mandatory)][string]$MetaValue)
    Assert-MggSafeName $Table 'table'
    foreach ($c in $Columns) { Assert-MggSafeName $c 'column' }
    $colSql = ($Columns | ForEach-Object { "[$_] TEXT" }) -join ', '
    $insert = "INSERT INTO [$Table] (" + (($Columns | ForEach-Object { "[$_]" }) -join ', ') + ') VALUES (' + ((0..($Columns.Count - 1) | ForEach-Object { "@p$_" }) -join ', ') + ')'
    $count = @{ n = 0 }                                   # a hashtable: the script block below runs in a child scope
    $null = Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE IF EXISTS [$Table]"
        $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE TABLE [$Table] ($colSql)"
        foreach ($r in $Rows) {
            $p = @{}; $any = $false
            for ($i = 0; $i -lt $Columns.Count; $i++) {
                $v = $r.($Columns[$i])
                if ($null -eq $v -or $v -eq '') { $p["p$i"] = $null } else { $p["p$i"] = [string]$v; $any = $true }
            }
            if (-not $any) { continue }                      # an empty line
            $null = Invoke-MggNonQuery -Store $Store -Sql $insert -Parameters $p
            $count.n++
        }
        Set-MggMeta -Store $Store -Key $MetaKey -Value $MetaValue
        if ($MetaKey -like 'SetupTable:*') { Set-MggSetupTableStamp -Store $Store -Name $MetaKey.Substring(11) }      # kept results that read the table are stale after this
    }
    return $count.n
}

function Initialize-MggSetupTable {
    # Makes -Table (all TEXT, the shape New-MggSetupTable gives) with -Columns, empty, when nothing of that name exists. A table that is there (a loaded customer
    # file, or one an older version made) keeps its rows and columns; the declared columns it lacks are ADDED (TEXT, NULL; never dropped, never retyped). No Meta hash is
    # kept, so the first import of the file loads it. Returns 'created', 'extended' or 'exists'.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Columns)
    Assert-MggSafeName $Table 'table'
    foreach ($c in $Columns) { Assert-MggSafeName $c 'column' }
    if (Test-MggObject -Store $Store -Name $Table -Type 'any') {
        if (-not (Test-MggObject -Store $Store -Name $Table -Type 'table')) { return 'exists' }
        $haveS = @(Get-MggTableColumns -Store $Store -Name $Table)
        $addS = @($Columns | Where-Object { $c = $_; -not ($haveS | Where-Object { $_ -ieq $c }) })
        if ($addS.Count -eq 0) { return 'exists' }
        Use-MggTransaction -Store $Store -Script { foreach ($c in $addS) { $null = Invoke-MggNonQuery -Store $Store -Sql "ALTER TABLE [$Table] ADD COLUMN [$c] TEXT" } }
        return 'extended'
    }
    $colSql = ($Columns | ForEach-Object { "[$_] TEXT" }) -join ', '
    $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE TABLE [$Table] ($colSql)"
    return 'created'
}

function Get-MggUnlistedSetupKey {
    # The most frequent values of -NameColumn in -Table (a pivot's source) that have no setup row for -Source, at most -Limit:
    # @{ PropertyKey; Sites }. Sites counts the distinct values of -CountColumn, or the rows when there is none. Names are checked by the caller.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string]$NameColumn, [string]$CountColumn, [Parameter(Mandatory)][string]$Source, [int]$Limit = 1000)
    Assert-MggSafeName $Table 'table'
    Assert-MggSafeName $NameColumn 'column'
    $col = '"' + $NameColumn + '"'
    if ($CountColumn) { Assert-MggSafeName $CountColumn 'column' }
    $count = if ($CountColumn) { 'COUNT(DISTINCT t."' + $CountColumn + '")' } else { 'COUNT(*)' }
    $sql = "SELECT MIN(t.$col) AS PropertyKey, $count AS Sites FROM ""$Table"" AS t WHERE t.$col IS NOT NULL AND t.$col <> '' AND NOT EXISTS (SELECT 1 FROM PropertySetup AS s WHERE s.Source = @source AND s.PropertyKey = t.$col) GROUP BY t.$col COLLATE NOCASE ORDER BY Sites DESC, PropertyKey LIMIT $([int]$Limit)"
    Invoke-MggQuery -Store $Store -Sql $sql -Parameters @{ source = $Source }
}

function Get-MggKeyProfile {
    # The profile of every value of -NameColumn in -Table (a pivot's source) that has no setup row for -Source, except rows whose SetupName is in -KeepSetName
    # (what a person answered "not now" or "never": still profiled so the page can show them). Two grouped reads, no per-key query:
    #   1. one row per key (case ignored): Rows, Objects (distinct -CountColumn, or rows), FilledObjects, EmptyRows, Distinct (non-empty values), AvgLength, MaxLength;
    #   2. the -ExampleCount most frequent non-empty values of every key with their counts (a value is cut to 120 characters for display).
    # Returns @{ TotalObjects; Keys = @(@{ PropertyKey; Rows; Objects; FilledObjects; EmptyRows; Distinct; AvgLength; MaxLength; Examples = @(@{ Value; Count }) }) }.
    # Names are checked here.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string]$NameColumn, [Parameter(Mandatory)][string]$ValueColumn, [string]$CountColumn, [Parameter(Mandatory)][string]$Source, [string[]]$KeepSetName = @(), [int]$ExampleCount = 5)
    Assert-MggSafeName $Table 'table'
    Assert-MggSafeName $NameColumn 'column'
    Assert-MggSafeName $ValueColumn 'column'
    if ($CountColumn) { Assert-MggSafeName $CountColumn 'column' }
    $k = '"' + $NameColumn + '"'; $v = '"' + $ValueColumn + '"'
    $obj = if ($CountColumn) { '"' + $CountColumn + '"' } else { 'rowid' }
    $keep = @($KeepSetName | Where-Object { $_ })
    $p = @{ source = $Source }
    $inList = ''
    if ($keep.Count) {
        for ($i = 0; $i -lt $keep.Count; $i++) { $p["k$i"] = $keep[$i] }
        $inList = ' AND s.SetupName NOT IN (' + ((0..($keep.Count - 1) | ForEach-Object { "@k$_" }) -join ', ') + ')'
    }
    $where = "WHERE t.$k IS NOT NULL AND t.$k <> '' AND NOT EXISTS (SELECT 1 FROM PropertySetup AS s WHERE s.Source = @source AND s.PropertyKey = t.$k$inList)"
    $total = @(Invoke-MggQuery -Store $Store -Sql "SELECT COUNT(DISTINCT $obj) AS N FROM ""$Table""")[0].N
    $sqlA = "SELECT MIN(t.$k) AS PropertyKey, COUNT(*) AS Rows, COUNT(DISTINCT t.$obj) AS Objects, COUNT(DISTINCT CASE WHEN t.$v IS NOT NULL AND t.$v <> '' THEN t.$obj END) AS FilledObjects, SUM(CASE WHEN t.$v IS NULL OR t.$v = '' THEN 1 ELSE 0 END) AS EmptyRows, COUNT(DISTINCT CASE WHEN t.$v <> '' THEN t.$v END) AS ""Distinct"", AVG(CASE WHEN t.$v <> '' THEN LENGTH(t.$v) END) AS AvgLength, MAX(LENGTH(t.$v)) AS MaxLength FROM ""$Table"" AS t $where GROUP BY t.$k COLLATE NOCASE"
    $sqlB = "WITH g AS (SELECT MIN(t.$k) AS k, t.$v AS v, COUNT(*) AS n FROM ""$Table"" AS t $where AND t.$v IS NOT NULL AND t.$v <> '' GROUP BY t.$k COLLATE NOCASE, t.$v), r AS (SELECT k, v, n, ROW_NUMBER() OVER (PARTITION BY k COLLATE NOCASE ORDER BY n DESC, v) AS rn FROM g) SELECT k AS PropertyKey, SUBSTR(v, 1, 120) AS Value, n AS Count FROM r WHERE rn <= $([int]$ExampleCount) ORDER BY k COLLATE NOCASE, rn"
    $rows = @(Invoke-MggQuery -Store $Store -Sql $sqlA -Parameters $p)
    $ex = @{}
    foreach ($e in @(Invoke-MggQuery -Store $Store -Sql $sqlB -Parameters $p)) {
        $id = ([string]$e.PropertyKey).ToLowerInvariant()
        if (-not $ex.ContainsKey($id)) { $ex[$id] = [System.Collections.Generic.List[object]]::new() }
        $ex[$id].Add(@{ Value = [string]$e.Value; Count = [int]$e.Count })
    }
    $keys = @(foreach ($r in $rows) {
        $id = ([string]$r.PropertyKey).ToLowerInvariant()
        @{ PropertyKey = [string]$r.PropertyKey; Rows = [long]$r.Rows; Objects = [long]$r.Objects; FilledObjects = [long]$r.FilledObjects; EmptyRows = [long]$r.EmptyRows; Distinct = [long]$r.Distinct
           AvgLength = $(if ($null -eq $r.AvgLength -or $r.AvgLength -is [System.DBNull]) { 0.0 } else { [double]$r.AvgLength }); MaxLength = $(if ($null -eq $r.MaxLength -or $r.MaxLength -is [System.DBNull]) { 0 } else { [long]$r.MaxLength })
           Examples = $(if ($ex.ContainsKey($id)) { @($ex[$id]) } else { @() }) }
    })
    return @{ TotalObjects = [long]$total; Keys = $keys }
}

function Get-MggColumnProfile {
    # The profile of columns of one table, per column: Filled (non-empty rows), Distinct (non-empty values), AvgLength, MaxLength and the -ExampleCount most frequent
    # non-empty values with counts (cut to 120 characters). A column the table does not have is left out of the result. Two reads per column, each one grouped read of the table.
    # Names are checked here. Returns @{ TotalObjects; Columns = @(@{ Column; Filled; Distinct; AvgLength; MaxLength; Examples }) }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Column, [string]$IdColumn, [int]$ExampleCount = 5)
    Assert-MggSafeName $Table 'table'
    if ($IdColumn) { Assert-MggSafeName $IdColumn 'column' }
    $have = @(Get-MggTableColumns -Store $Store -Name $Table)
    $obj = if ($IdColumn) { 'COUNT(DISTINCT "' + $IdColumn + '")' } else { 'COUNT(*)' }
    $total = @(Invoke-MggQuery -Store $Store -Sql "SELECT $obj AS N FROM ""$Table""")[0].N
    $out = @(foreach ($c in $Column) {
        Assert-MggSafeName $c 'column'
        if (-not ($have | Where-Object { $_ -ieq $c })) { continue }
        $col = '"' + $c + '"'
        $a = @(Invoke-MggQuery -Store $Store -Sql "SELECT COUNT(*) AS Filled, COUNT(DISTINCT $col) AS ""Distinct"", AVG(LENGTH($col)) AS AvgLength, MAX(LENGTH($col)) AS MaxLength FROM ""$Table"" WHERE $col IS NOT NULL AND $col <> ''")[0]
        $e = @(Invoke-MggQuery -Store $Store -Sql "SELECT SUBSTR($col, 1, 120) AS Value, COUNT(*) AS Count FROM ""$Table"" WHERE $col IS NOT NULL AND $col <> '' GROUP BY $col ORDER BY Count DESC, $col LIMIT $([int]$ExampleCount)")
        @{ Column = $c; Filled = [long]$a.Filled; Distinct = [long]$a.Distinct
           AvgLength = $(if ($null -eq $a.AvgLength -or $a.AvgLength -is [System.DBNull]) { 0.0 } else { [double]$a.AvgLength }); MaxLength = $(if ($null -eq $a.MaxLength -or $a.MaxLength -is [System.DBNull]) { 0 } else { [long]$a.MaxLength })
           Examples = @(foreach ($x in $e) { @{ Value = [string]$x.Value; Count = [int]$x.Count } }) }
    })
    return @{ TotalObjects = [long]$total; Columns = $out }
}

function Remove-MggSetupRow {
    # Deletes the row of -Source and -PropertyKey; returns the rows deleted (0 = none).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Source, [Parameter(Mandatory)][string]$PropertyKey)
    Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM PropertySetup WHERE Source = @s AND PropertyKey = @k' -Parameters @{ s = $Source; k = $PropertyKey }
}

function Get-MggSetupTableRow {
    # All rows of a setup table (-Table starts with Setup_), as objects with the table's columns; nothing when the table is not there.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table)
    Assert-MggSafeName $Table 'table'
    if ($Table -cnotlike 'Setup_*') { throw "Only setup tables (Setup_...) are read here, not '$Table'." }
    if (-not (Test-MggObject -Store $Store -Name $Table -Type 'table')) { return @() }
    Invoke-MggQuery -Store $Store -Sql "SELECT * FROM ""$Table"" ORDER BY rowid"
}

function Set-MggSetupTableRow {
    # One row of a setup table (-Table starts with Setup_, made with -Columns when it is not there): rows whose -KeyColumn cells equal those of -Values (case and
    # surrounding spaces ignored) are replaced by the one row -Values; other rows are left as they are. Stamps the table, so the kept results that read it are
    # stale after this. Returns 'added' or 'replaced'.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Table, [Parameter(Mandatory)][string[]]$Columns, [Parameter(Mandatory)][string[]]$KeyColumn, [Parameter(Mandatory)][hashtable]$Values)
    Assert-MggSafeName $Table 'table'
    if ($Table -cnotlike 'Setup_*') { throw "Only setup tables (Setup_...) are written here, not '$Table'." }
    foreach ($c in $Columns) { Assert-MggSafeName $c 'column' }
    foreach ($c in $KeyColumn) { if ($Columns -cnotcontains $c) { throw "Key column '$c' is not one of the columns." } }
    $null = Initialize-MggSetupTable -Store $Store -Table $Table -Columns $Columns
    $res = @{ r = 'added' }
    $null = Use-MggTransaction -Store $Store -Script {
        $w = (@($KeyColumn | ForEach-Object { "lower(trim(COALESCE([$_], ''))) = lower(trim(@k_$_))" }) -join ' AND ')
        $p = @{}; foreach ($c in $KeyColumn) { $p["k_$c"] = [string]$Values[$c] }
        $n = Invoke-MggNonQuery -Store $Store -Sql "DELETE FROM [$Table] WHERE $w" -Parameters $p
        if ($n -gt 0) { $res.r = 'replaced' }
        $ins = "INSERT INTO [$Table] (" + (($Columns | ForEach-Object { "[$_]" }) -join ', ') + ') VALUES (' + ((0..($Columns.Count - 1) | ForEach-Object { "@p$_" }) -join ', ') + ')'
        $q = @{}
        for ($i = 0; $i -lt $Columns.Count; $i++) { $x = $Values[$Columns[$i]]; $q["p$i"] = $(if ($null -eq $x -or [string]$x -eq '') { $null } else { [string]$x }) }
        $null = Invoke-MggNonQuery -Store $Store -Sql $ins -Parameters $q
        Set-MggSetupTableStamp -Store $Store -Name $Table.Substring(6)
    }
    return $res.r
}

# ---- generated views: pivot (setup rows as columns) and dimensions (DESIGN.md section 7a)

function Get-MggPivotViewSql {
    # Pure: no store. Returns "DROP VIEW IF EXISTS ...; CREATE VIEW ..." - one row per key columns, one column per setup row.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ViewName,
        [Parameter(Mandatory)][string]$SourceTable,
        [Parameter(Mandatory)][string[]]$KeyColumns,
        [Parameter(Mandatory)][string]$NameColumn,
        [Parameter(Mandatory)][string]$ValueColumn,
        [AllowNull()][AllowEmptyCollection()][object[]]$Setup
    )
    Assert-MggIdentifier $ViewName 'view name'
    Assert-MggIdentifier $SourceTable 'source table'
    Assert-MggIdentifier $NameColumn 'name column'
    Assert-MggIdentifier $ValueColumn 'value column'
    if ($ViewName -ieq $SourceTable) { throw "The view '$ViewName' cannot have the name of its source." }
    $used = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in $KeyColumns) {
        Assert-MggIdentifier $k 'key column'
        if (-not $used.Add($k)) { throw "Key column '$k' is listed twice." }
    }
    $keyList = ($KeyColumns | ForEach-Object { '"' + $_ + '"' }) -join ', '
    $select = [System.Collections.Generic.List[string]]::new()
    $select.Add('    ' + $keyList)
    foreach ($row in @($Setup)) {
        if ($null -eq $row) { continue }
        $key = [string]$row.PropertyKey
        $out = [string]$row.OutputName
        if ($key -eq '') { throw "A setup row (OutputName '$out') has no PropertyKey." }
        if ($key.IndexOf([char]0) -ge 0) { throw "PropertyKey of setup row '$out' holds a NUL character." }
        Assert-MggIdentifier $out "OutputName (PropertyKey '$key')"
        if (-not $used.Add($out)) { throw "Duplicate OutputName '$out' (PropertyKey '$key'): every column of '$ViewName' needs its own name." }
        $literal = "'" + $key.Replace("'", "''") + "'"       # the key is data: a SQL string literal, quotes doubled
        $select.Add("    MAX(CASE WHEN `"$NameColumn`" = $literal COLLATE NOCASE THEN `"$ValueColumn`" END) AS `"$out`"")
    }
    return "DROP VIEW IF EXISTS `"$ViewName`";`nCREATE VIEW `"$ViewName`" AS`nSELECT`n" + ($select -join ",`n") + "`nFROM `"$SourceTable`"`nGROUP BY $keyList;"
}

function Set-MggPivotView {
    # (Re)creates the pivot view from the setup rows -Setup (@{ PropertyKey; OutputName }), in one transaction.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$ViewName,
        [Parameter(Mandatory)][string]$SourceTable,
        [Parameter(Mandatory)][string[]]$KeyColumns,
        [Parameter(Mandatory)][string]$NameColumn,
        [Parameter(Mandatory)][string]$ValueColumn,
        [AllowNull()][AllowEmptyCollection()][object[]]$Setup
    )
    $sql = Get-MggPivotViewSql -ViewName $ViewName -SourceTable $SourceTable -KeyColumns $KeyColumns -NameColumn $NameColumn -ValueColumn $ValueColumn -Setup $Setup
    Use-MggTransaction -Store $Store -Script { $null = Invoke-MggNonQuery -Store $Store -Sql $sql }
}

function Get-MggDimViewSql {
    # Pure: no store. -Columns = the columns the object's <Table>_Current view has now. Returns @{ Sql; Built; Skipped } where Skipped lists what
    # was left out because the table does not have it (@{ Dimension; Rule = <position or $null for the whole dimension>; Column; Reason }).
    # One read of <Table>_Current. Each dimension is a CASE over its rules in file order (the first that matches wins); a lookup rule is a LEFT JOIN
    # to DimLookup on its primary key, so there is no subquery per row. A dimension is independent of the others: two of them may read the
    # same column through different lookups.
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Object, [AllowEmptyCollection()][string[]]$Columns = @())
    Assert-MggIdentifier $Object.Table 'table'
    Assert-MggIdentifier $Object.ViewName 'view name'
    $joins = [System.Collections.Generic.List[string]]::new()
    $select = [System.Collections.Generic.List[string]]::new()
    $skipped = [System.Collections.Generic.List[hashtable]]::new()
    $built = 0
    foreach ($d in $Object.Dimensions) {
        Assert-MggIdentifier $d.Name 'dimension name'
        $clash = $Columns | Where-Object { $_ -ieq $d.Name -or $_ -ieq ($d.Name + 'Rule') } | Select-Object -First 1
        if ($clash) {
            $skipped.Add(@{ Dimension = $d.Name; Rule = $null; Column = $clash; Reason = "column $clash already exists in $($Object.Table): dimension $($d.Name) skipped" })
            continue
        }
        $value = [System.Collections.Generic.List[string]]::new()
        $text = [System.Collections.Generic.List[string]]::new()
        foreach ($r in $d.Rules) {
            Assert-MggIdentifier $r.Column 'column'
            $actual = $Columns | Where-Object { $_ -ieq $r.Column } | Select-Object -First 1
            if (-not $actual) {
                $skipped.Add(@{ Dimension = $d.Name; Rule = $r.Position; Column = $r.Column; Reason = "column $($r.Column) is not in $($Object.Table) yet: rule $($r.Position) of $($d.Name) skipped" })
                continue
            }
            $col = 't."' + $actual + '"'
            $pos = [string]$r.Position
            switch ($r.Kind) {
                'like'   { $when = "$col LIKE " + (ConvertTo-MggSqlLiteral $r.Argument); $v = ConvertTo-MggSqlLiteral $r.Value; $label = "$pos`: $($r.Column) like $($r.Argument)" }
                'equals' { $when = "$col = " + (ConvertTo-MggSqlLiteral $r.Argument) + ' COLLATE NOCASE'; $v = ConvertTo-MggSqlLiteral $r.Value; $label = "$pos`: $($r.Column) = $($r.Argument)" }
                'asIs'   { $when = "TRIM($col) <> ''"; $v = "TRIM($col)"; $label = "$pos`: $($r.Column) as-is" }
                'lookup' {
                    # the lookup name is a plain identifier (checked on read) and goes into the join as a literal anyway
                    $alias = '"L' + $d.Position + '_' + $pos + '"'
                    $joins.Add("LEFT JOIN `"DimLookup`" $alias ON $alias.`"LookupName`" = " + (ConvertTo-MggSqlLiteral $r.Argument) + " AND $alias.`"Key`" = $col COLLATE NOCASE")
                    $when = "$alias.`"Key`" IS NOT NULL"; $v = "$alias.`"Value`""; $label = "$pos`: $($r.Column) lookup $($r.Argument)"
                }
            }
            $value.Add("WHEN $when THEN $v")
            $text.Add("WHEN $when THEN " + (ConvertTo-MggSqlLiteral $label))
        }
        $defaultSql = if ($d.HasDefault -and $null -ne $d.Default) { ConvertTo-MggSqlLiteral $d.Default } else { 'NULL' }
        if ($value.Count) {
            $select.Add("    CASE $($value -join ' ') ELSE $defaultSql END AS `"$($d.Name)`"")
            $select.Add("    CASE $($text -join ' ') END AS `"$($d.Name)Rule`"")
        }
        else {
            $select.Add("    $defaultSql AS `"$($d.Name)`"")
            $select.Add("    NULL AS `"$($d.Name)Rule`"")
        }
        $built++
    }
    $from = "FROM `"$($Object.Table)_Current`" t"
    if ($joins.Count) { $from += "`n" + ($joins -join "`n") }
    $items = @('    t.*') + $select
    $sql = "DROP VIEW IF EXISTS `"$($Object.ViewName)`";`nCREATE VIEW `"$($Object.ViewName)`" AS`nSELECT`n" + ($items -join ",`n") + "`n$from;"
    @{ Sql = $sql; Built = $built; Skipped = $skipped.ToArray() }
}

function Set-MggDimensionView {
    # (Re)creates <Table>_Dim of one rules object from the columns -Columns of its _Current view. Returns @{ Built; Skipped } as Get-MggDimViewSql.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][hashtable]$Object, [AllowEmptyCollection()][string[]]$Columns = @())
    $made = Get-MggDimViewSql -Object $Object -Columns $Columns
    $null = Invoke-MggNonQuery -Store $Store -Sql $made.Sql
    @{ Built = $made.Built; Skipped = $made.Skipped }
}

function Set-MggDimensionRules {
    # Replaces the stored rules (DimObject / DimDimension / DimRule / DimLookup, made when missing) with -Rules as Read-MggDimensionRules returns them.
    # Returns the objects that were stored before (@{ ObjectName; ViewName }). Call inside a transaction.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)]$Rules)
    foreach ($s in $script:DimSql.Create) { $null = Invoke-MggNonQuery -Store $Store -Sql $s }
    $old = @(Invoke-MggQuery -Store $Store -Sql $script:DimSql.OldObjects)
    foreach ($s in $script:DimSql.Clear) { $null = Invoke-MggNonQuery -Store $Store -Sql $s }
    foreach ($l in $Rules.Lookups) {
        foreach ($e in $l.Entries) { $null = Invoke-MggNonQuery -Store $Store -Sql $script:DimSql.InsLookup -Parameters @{ lookup = $l.Name; key = $e.Key; value = $e.Value } }
    }
    foreach ($o in $Rules.Objects) {
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:DimSql.InsObject -Parameters @{ name = $o.Name; table = $o.Table; view = $o.ViewName }
        foreach ($d in $o.Dimensions) {
            $null = Invoke-MggNonQuery -Store $Store -Sql $script:DimSql.InsDimension -Parameters @{ name = $o.Name; pos = $d.Position; dim = $d.Name; default = $d.Default }
            foreach ($r in $d.Rules) {
                $null = Invoke-MggNonQuery -Store $Store -Sql $script:DimSql.InsRule -Parameters @{ name = $o.Name; dim = $d.Name; pos = $r.Position; col = $r.Column; kind = $r.Kind; arg = $r.Argument; value = $r.Value }
            }
        }
    }
    $old
}

function Remove-MggView {
    # DROP VIEW IF EXISTS. The name is quoted; a name with a quote in it is refused.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name)
    Assert-MggSafeName $Name 'view'
    $null = Invoke-MggNonQuery -Store $Store -Sql "DROP VIEW IF EXISTS `"$Name`""
}

# ---- kept results (docs\reports.md, "Kept results")
# A view of a report pack that is kept as a table. <Name>__src is the pack's own view; <Name> is the table (or, until the first build, a view over
# <Name>__src, so a reader never finds the name missing). A build is made in three steps so that nothing long holds the write lock of the store:
#   1. the long SELECT runs into a scratch database file next to the store (ATTACH): it only reads the store, so collectors and the console keep writing;
#   2. the rows are copied into <Name>__new in the store (a plain table copy), with the indexes of kept.txt;
#   3. one short transaction renames: <Name> to <Name>__old, <Name>__new to <Name>. A reader sees the old table or the new one, never neither.
# The rename runs with legacy_alter_table=ON: without it SQLite refuses to rename while another view reads the name (measured: "error in view ...:
# no such table"). With it the views that read <Name> are left as they are, which is what is wanted.









function Set-MggKeptDefinition {
    # Records (or replaces) what a kept view depends on. The row starts as never built (stale). -Landing: landing table names; -SetupTable: names of setup
    # tables (the part after Setup_); -IndexText: as in kept.txt.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Report, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$Position,
          [string[]]$Landing, [string[]]$SetupTable, [string]$IndexText, [switch]$DependsOnAll)
    Assert-MggKeptName $Name
    $null = @(ConvertFrom-MggKeptIndexText $IndexText)
    $p = @{
        name = $Name; report = $Report; position = $Position
        landing = (@($Landing | Where-Object { $_ } | ForEach-Object { $_.ToLowerInvariant() }) -join ',')
        setup = (@($SetupTable | Where-Object { $_ } | ForEach-Object { 'setuptableutc:' + $_.ToLowerInvariant() }) -join ',')
        indexes = [string]$IndexText
    }
    if ($DependsOnAll) { $p.landing = '*'; $p.setup = '*' }
    $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO KeptResult (Name, Report, Position, Landing, SetupKeys, Indexes) VALUES (@name, @report, @position, @landing, @setup, @indexes)' -Parameters $p
}

function Get-MggKeptResult {
    # The kept views of the store with their state: Name, Report, Position, Landing, SetupKeys, Indexes, BuiltUtc, Rows, Seconds, AfterLoadId, Error, ErrorUtc, Stale (0/1).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Report, [string]$Name)
    $p = @{ report = $(if ($Report) { $Report } else { $null }); name = $(if ($Name) { $Name } else { $null }) }
    @(Invoke-MggQuery -Store $Store -Parameters $p -Sql 'SELECT k.Name, k.Report, k.Position, k.Landing, k.SetupKeys, k.Indexes, k.BuiltUtc, k."Rows" AS RowCount, k.Seconds, k.AfterLoadId, k.Error, k.ErrorUtc, v.Stale FROM KeptResult AS k INNER JOIN Mgg_KeptResult AS v ON v.Name = k.Name WHERE (@report IS NULL OR k.Report = @report) AND (@name IS NULL OR k.Name = @name) ORDER BY CASE WHEN k.Landing = ''*'' THEN 1 ELSE 0 END, k.Report, k.Position')
}

function Get-MggKeptAfterLoad {
    # The load id a build starting now is "after": every load with a higher id is newer than the result. A load that is still running and
    # belongs to a feed that declares or owns one of the landing tables counts as newer (its rows may or may not be in what the build reads).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Landing, $NowUtc)
    $wanted = @($Landing -split ',' | Where-Object { $_ })
    $since = ConvertTo-MggUtcText ((Get-MggNow $NowUtc).AddDays(-2))
    $pin = $null
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql 'SELECT l.LoadId, f.Tables FROM "Load" AS l INNER JOIN Feed AS f ON f.Name = l.Feed WHERE l.Status = ''Running'' AND l.StartedUtc >= @since ORDER BY l.LoadId' -Parameters @{ since = $since })) {
        $mine = @([string]$r.Tables -split ',' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
        if ($wanted -contains '*' -or ($mine | Where-Object { $wanted -contains $_ })) { $pin = [long]$r.LoadId - 1; break }
    }
    if ($null -ne $pin) { return $pin }
    [long](Invoke-MggScalar -Store $Store -Sql 'SELECT COALESCE(MAX(LoadId), 0) FROM "Load"')
}

function Initialize-MggKeptView {
    # Until the first build the name is a view over <Name>__src, so the views and dashboards that read it work (slowly). Nothing existing is touched.
    # -ReplaceStale: a kept TABLE whose columns are not those of its definition (<Name>__src, the text of the version being installed: an older version made the table)
    # is dropped and the name becomes the view over the definition again, until the next build puts a table in place. A sibling kept table built earlier in the same pass then
    # reads the definition, never the stale table (a column the new definition has and the old table lacks made "no such column"). Returns $true when a view was made.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [switch]$ReplaceStale)
    Assert-MggKeptName $Name
    if (Test-MggObject -Store $Store -Name $Name -Type 'any') {
        if (-not $ReplaceStale -or -not (Test-MggObject -Store $Store -Name $Name -Type 'table')) { return $false }
        try { $want = @(Get-MggTableColumns -Store $Store -Name "${Name}__src"); $have = @(Get-MggTableColumns -Store $Store -Name $Name) } catch { return $false }
        if ($want.Count -eq 0 -or (($want -join "`n") -ceq ($have -join "`n"))) { return $false }
        Use-MggTransaction -Store $Store -Script {
            foreach ($t in $Name, "${Name}__new", "${Name}__old") {
                if (Test-MggObject -Store $Store -Name $t -Type 'table') { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE `"$t`"" }
            }
            $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE VIEW `"$Name`" AS SELECT * FROM `"${Name}__src`""
        }
        return $true
    }
    $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE VIEW `"$Name`" AS SELECT * FROM `"${Name}__src`""
    return $true
}

function Remove-MggKept {
    # Takes a name out of the kept results: its table, work tables and <Name>__src view are dropped, its row deleted. A view of that name is left to the caller.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name)
    Assert-MggKeptName $Name
    foreach ($t in $Name, "${Name}__new", "${Name}__old") {
        if (Test-MggObject -Store $Store -Name $t -Type 'table') { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE `"$t`"" }
    }
    $null = Invoke-MggNonQuery -Store $Store -Sql "DROP VIEW IF EXISTS `"${Name}__src`""
    $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM KeptResult WHERE Name = @name' -Parameters @{ name = $Name }
}

function Invoke-MggKeptBuild {
    # Steps 1 and 2: <Name>__new is made from <Name>__src, with the indexes. Returns @{ Rows; ScratchSeconds }. Throws on any failure; the work table
    # and the scratch file are removed either way, the live table is not touched.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [string]$IndexText)
    Assert-MggKeptName $Name
    $indexes = @(ConvertFrom-MggKeptIndexText $IndexText)
    if (-not (Test-MggObject -Store $Store -Name "${Name}__src" -Type 'view')) { throw "View ${Name}__src is not in the store: install the report again." }
    $cols = @(Get-MggTableColumns -Store $Store -Name "${Name}__src")
    foreach ($ix in $indexes) { foreach ($c in $ix.Columns) { if (-not ($cols | Where-Object { $_ -ceq $c })) { throw "Index column '$c' is not a column of view ${Name}__src." } } }
    $scratch = [string]$Store.Path + '.kept-' + $Name
    foreach ($f in $scratch, "$scratch-journal", "$scratch-wal", "$scratch-shm") { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } }
    $lit = ConvertTo-MggSqlLiteral $scratch
    $attached = $false
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $null = Invoke-MggNonQuery -Store $Store -Sql "ATTACH DATABASE $lit AS kept"; $attached = $true
        $null = Invoke-MggNonQuery -Store $Store -Sql 'PRAGMA kept.journal_mode = OFF'
        $null = Invoke-MggNonQuery -Store $Store -Sql 'PRAGMA kept.synchronous = OFF'
        $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE TABLE kept.MggKept AS SELECT * FROM `"${Name}__src`""            # the long one: reads the store, writes the scratch file
        $scratchSeconds = [math]::Round($sw.Elapsed.TotalSeconds, 2)
        if (Test-MggObject -Store $Store -Name "${Name}__new" -Type 'table') { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE `"${Name}__new`"" }
        $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE TABLE main.`"${Name}__new`" AS SELECT * FROM kept.MggKept"
    }
    catch { $err = $_ }
    finally {
        if ($attached) { try { $null = Invoke-MggNonQuery -Store $Store -Sql 'DETACH DATABASE kept' } catch { } }
        foreach ($f in $scratch, "$scratch-journal", "$scratch-wal", "$scratch-shm") { try { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force } } catch { } }
    }
    if ($err) {
        try { if (Test-MggObject -Store $Store -Name "${Name}__new" -Type 'table') { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE `"${Name}__new`"" } } catch { }
        throw $err
    }
    try {
        # index names alternate (a, b) so that the new table's names never meet those of the live table, which keep theirs until it is dropped
        $gen = 'a'
        if (@(Invoke-MggQuery -Store $Store -Sql 'SELECT name FROM sqlite_master WHERE type = ''index'' AND tbl_name = @t AND name LIKE @p' -Parameters @{ t = $Name; p = "IX_${Name}_%a" } | Where-Object { $_.name -cmatch "^IX_${Name}_\d+a$" }).Count -gt 0) { $gen = 'b' }
        $n = 0
        foreach ($ix in $indexes) {
            $n++
            $parts = for ($i = 0; $i -lt $ix.Columns.Count; $i++) { '"' + $ix.Columns[$i] + '"' + $(if ($ix.NoCase[$i]) { ' COLLATE NOCASE' } else { '' }) }
            $null = Invoke-MggNonQuery -Store $Store -Sql "CREATE INDEX main.`"IX_${Name}_${n}${gen}`" ON `"${Name}__new`" ($($parts -join ', '))"
        }
        $null = Invoke-MggNonQuery -Store $Store -Sql "ANALYZE main.`"${Name}__new`""
        $rows = [long](Invoke-MggScalar -Store $Store -Sql "SELECT COUNT(*) FROM `"${Name}__new`"")
    }
    catch {
        $err = $_
        try { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE IF EXISTS `"${Name}__new`"" } catch { }
        throw $err
    }
    return @{ Rows = $rows; ScratchSeconds = $scratchSeconds }
}

function Invoke-MggKeptSwap {
    # Step 3. <Name>__new becomes <Name> in one transaction; the table (or the interim view) it replaces goes with it. The statistics of the new table
    # move to its new name (a rename in legacy mode leaves them under the old one). The old table is dropped after the commit.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name)
    Assert-MggKeptName $Name
    if (-not (Test-MggObject -Store $Store -Name "${Name}__new" -Type 'table')) { throw "There is no ${Name}__new to put in place." }
    $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE IF EXISTS `"${Name}__old`""
    $null = Invoke-MggNonQuery -Store $Store -Sql 'PRAGMA legacy_alter_table = ON'
    try {
        Use-MggTransaction -Store $Store -Script {
            if (Test-MggObject -Store $Store -Name $Name -Type 'table') { $null = Invoke-MggNonQuery -Store $Store -Sql "ALTER TABLE `"$Name`" RENAME TO `"${Name}__old`"" }
            elseif (Test-MggObject -Store $Store -Name $Name -Type 'view') { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP VIEW `"$Name`"" }
            $null = Invoke-MggNonQuery -Store $Store -Sql "ALTER TABLE `"${Name}__new`" RENAME TO `"$Name`""
            if (Test-MggObject -Store $Store -Name 'sqlite_stat1' -Type 'table') {
                $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM sqlite_stat1 WHERE tbl = @n COLLATE NOCASE' -Parameters @{ n = $Name }
                $null = Invoke-MggNonQuery -Store $Store -Sql 'UPDATE sqlite_stat1 SET tbl = @n WHERE tbl = @o COLLATE NOCASE' -Parameters @{ n = $Name; o = "${Name}__new" }
            }
        }
    }
    finally { try { $null = Invoke-MggNonQuery -Store $Store -Sql 'PRAGMA legacy_alter_table = OFF' } catch { } }
    try { $null = Invoke-MggNonQuery -Store $Store -Sql "DROP TABLE IF EXISTS `"${Name}__old`"" } catch { }      # the next build drops it if this fails
}

function Set-MggKeptBuilt {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$BuiltUtc, [Parameter(Mandatory)][long]$Rows, [Parameter(Mandatory)][double]$Seconds, [Parameter(Mandatory)][long]$AfterLoadId)
    $null = Invoke-MggNonQuery -Store $Store -Sql 'UPDATE KeptResult SET BuiltUtc = @built, "Rows" = @rows, Seconds = @seconds, AfterLoadId = @after, Error = NULL, ErrorUtc = NULL WHERE Name = @name' -Parameters @{ name = $Name; built = $BuiltUtc; rows = $Rows; seconds = $Seconds; after = $AfterLoadId }
}

function Set-MggKeptError {
    # The old rows stay; the error is kept with the row until the next good build.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Error, $NowUtc)
    $null = Invoke-MggNonQuery -Store $Store -Sql 'UPDATE KeptResult SET Error = @error, ErrorUtc = @now WHERE Name = @name' -Parameters @{ name = $Name; error = (Limit-MggText $Error); now = (Get-MggKeptStamp $NowUtc) }
}

function Set-MggSetupTableStamp {
    # When a customer file was loaded as a table (Meta SetupTableUtc:<Name>): the kept results that read the table are stale after it.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Name, $NowUtc)
    Set-MggMeta -Store $Store -Key "SetupTableUtc:$Name" -Value (Get-MggKeptStamp $NowUtc)
}

# ---- contract views (docs\reports.md, "Joining the home page")
# A report pack may offer two views by name: <Prefix>_Action (one row per finding) and <Prefix>_Ownership (one row per object and owner). The engine
# joins every one that has the contract columns into Mgg_Action and Mgg_Ownership, and says which it took in Mgg_Contract. The column lists are here,
# so that the union text, the empty text in schema.sql and the check of a pack's view all come from one place.




function Get-MggContractViewSql {
    # Pure. The statements that make the view of one contract from the pack views in -Views (already checked: same columns, safe names).
    # No pack view: a view with the contract's columns and no rows. Returns @{ Drop; Create }.
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Action', 'Ownership', 'ObjectEntity')][string]$Contract, [string[]]$Views = @())
    $c = (Get-MggContract)[$Contract]
    foreach ($v in $Views) { Assert-MggSafeName $v 'contract view' }
    $cols = ($c.Columns | ForEach-Object { '"' + $_ + '"' }) -join ', '
    $body = if (@($Views).Count -eq 0) {
        'SELECT ' + ((0..($c.Columns.Count - 1) | ForEach-Object { 'CAST(NULL AS ' + $c.Types[$_] + ') AS "' + $c.Columns[$_] + '"' }) -join ', ') + ' WHERE 0'
    } else {
        $u = (@($Views | ForEach-Object { 'SELECT ' + $cols + ' FROM "' + $_ + '"' }) -join ' UNION ALL ')
        if ($Contract -eq 'Action') {      # the findings that an active exception accepts (Setup_Exception, docs\reports.md) are not in the open list; nothing else is taken out here
            'SELECT ' + $cols + ' FROM (' + $u + ') AS a WHERE NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE e.Pack = a."Pack" COLLATE NOCASE AND (e.Rule = ''*'' OR e.Rule = a."Rule" COLLATE NOCASE) AND ((e.Kind = ''ObjectKey'' AND e.Value = a."ObjectKey" COLLATE NOCASE) OR (e.Kind = ''NamePattern'' AND a."ObjectName" LIKE e.LikePattern ESCAPE ''\'')))'
        } else { $u }
    }
    @{ Drop = "DROP VIEW IF EXISTS `"$($c.View)`""; Create = "CREATE VIEW `"$($c.View)`" AS $body" }
}

function Get-MggContractCandidate {
    # The tables and views of the store named <Prefix>_Action (or _Ownership): @{ Name; Type }. The engine's own view and the work names of kept results are left out.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('Action', 'Ownership', 'ObjectEntity')][string]$Contract)
    $c = (Get-MggContract)[$Contract]
    $pat = '%\' + $c.Suffix
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql 'SELECT name, type FROM sqlite_master WHERE type IN (''table'', ''view'') AND name LIKE @pat ESCAPE ''\'' ORDER BY name COLLATE NOCASE' -Parameters @{ pat = $pat })) {
        $n = [string]$r.name
        if ($n -ieq $c.View -or $n -match '__' -or $n -cnotmatch ('^[A-Za-z][A-Za-z0-9_]*' + [regex]::Escape($c.Suffix) + '$')) { continue }
        [pscustomobject]@{ Name = $n; Type = [string]$r.type }
    }
}

function Set-MggContractView {
    # Makes Mgg_Action or Mgg_Ownership from the given pack views. One transaction: a reader sees the old text or the new.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('Action', 'Ownership', 'ObjectEntity')][string]$Contract, [string[]]$Views = @())
    $q = Get-MggContractViewSql -Contract $Contract -Views $Views
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $q.Drop
        $null = Invoke-MggNonQuery -Store $Store -Sql $q.Create
    }
}

function Get-MggContractListSql {
    # Pure. The text of Mgg_Contract: one row per candidate view looked at: Contract, ViewName, Included (1/0), Reason (empty when included).
    [CmdletBinding()]
    param([object[]]$Looked = @())
    $drop = 'DROP VIEW IF EXISTS "Mgg_Contract"'
    if (@($Looked).Count -eq 0) { return @{ Drop = $drop; Create = 'CREATE VIEW "Mgg_Contract" AS SELECT CAST(NULL AS TEXT) AS "Contract", CAST(NULL AS TEXT) AS "ViewName", CAST(NULL AS INTEGER) AS "Included", CAST(NULL AS TEXT) AS "Reason" WHERE 0' } }
    $rows = @($Looked | ForEach-Object { '(' + (ConvertTo-MggSqlLiteral ([string]$_.Contract)) + ', ' + (ConvertTo-MggSqlLiteral ([string]$_.ViewName)) + ', ' + [int]$_.Included + ', ' + (ConvertTo-MggSqlLiteral ([string]$_.Reason)) + ')' })
    @{ Drop = $drop; Create = 'CREATE VIEW "Mgg_Contract" AS WITH v("Contract", "ViewName", "Included", "Reason") AS (VALUES ' + ($rows -join ', ') + ') SELECT "Contract", "ViewName", "Included", "Reason" FROM v' }
}

function Set-MggContractList {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [object[]]$Looked = @())
    $q = Get-MggContractListSql -Looked $Looked
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $q.Drop
        $null = Invoke-MggNonQuery -Store $Store -Sql $q.Create
    }
}

# ---- what a figure rests on (docs\reports.md, "What a figure rests on"): the engine tables Mgg_PackFeed, Mgg_ViewFeed, Mgg_RuleFeed, Mgg_FeedWord. One function, one kind per table; the rows of a pack are replaced as a whole.
function Set-MggBasis {
    # -Kind PackFeed: rows @{ Feed; Table; Role } of -Pack.   ViewFeed: rows @{ View; Feed; IsMain } of -Pack.   RuleFeed: rows @{ Rule; Clause; Feed; Soft } of -Pack.   FeedWord: rows @{ Feed; Title; Sentence } (every row replaced, no -Pack).
    # HomeViewFeed: -Views are the views of the home pack; each rests on the main feed of every other pack (no rows needed). Returns the number of rows written.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][ValidateSet('PackFeed', 'ViewFeed', 'RuleFeed', 'FeedWord', 'HomeViewFeed')][string]$Kind, [string]$Pack, [object[]]$Rows = @(), [string[]]$Views = @())
    $n = 0
    Use-MggTransaction -Store $Store -Script {
        switch ($Kind) {
            'PackFeed' {
                $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Mgg_PackFeed WHERE Pack = @p' -Parameters @{ p = $Pack }
                foreach ($r in $Rows) { $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO Mgg_PackFeed (Pack, Feed, TableName, Role) VALUES (@p, @f, @t, @r)' -Parameters @{ p = $Pack; f = [string]$r.Feed; t = [string]$r.Table; r = [string]$r.Role }; $n++ }
            }
            'ViewFeed' {
                $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Mgg_ViewFeed WHERE Pack = @p' -Parameters @{ p = $Pack }
                foreach ($r in $Rows) { $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO Mgg_ViewFeed (Pack, ViewName, Feed, IsMain) VALUES (@p, @v, @f, @m)' -Parameters @{ p = $Pack; v = [string]$r.View; f = [string]$r.Feed; m = [int]$r.IsMain }; $n++ }
            }
            'RuleFeed' {
                $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Mgg_RuleFeed WHERE Pack = @p' -Parameters @{ p = $Pack }
                foreach ($r in $Rows) { $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO Mgg_RuleFeed (Pack, Rule, Clause, Feed, Soft) VALUES (@p, @r, @c, @f, @s)' -Parameters @{ p = $Pack; r = [string]$r.Rule; c = [int]$r.Clause; f = [string]$r.Feed; s = [int]$r.Soft }; $n++ }
            }
            'FeedWord' {
                $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Mgg_FeedWord'
                foreach ($r in $Rows) { $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR REPLACE INTO Mgg_FeedWord (Feed, Title, MissingSentence) VALUES (@f, @t, @s)' -Parameters @{ f = [string]$r.Feed; t = [string]$r.Title; s = $(if ([string]$r.Sentence) { [string]$r.Sentence } else { $null }) }; $n++ }
            }
            'HomeViewFeed' {
                $null = Invoke-MggNonQuery -Store $Store -Sql "DELETE FROM Mgg_ViewFeed WHERE Pack = 'home'"
                $feeds = @(Invoke-MggQuery -Store $Store -Sql "SELECT DISTINCT Feed FROM Mgg_PackFeed WHERE Role = 'main' AND Pack <> 'home' ORDER BY Feed" | ForEach-Object { [string]$_.Feed })
                foreach ($v in $Views) {
                    if ($v -match '^(?i)mgg_') { continue }
                    if ($feeds.Count -eq 0) { $null = Invoke-MggNonQuery -Store $Store -Sql "INSERT OR REPLACE INTO Mgg_ViewFeed (Pack, ViewName, Feed, IsMain) VALUES ('home', @v, '', 0)" -Parameters @{ v = $v }; $n++ }
                    else { foreach ($f in $feeds) { $null = Invoke-MggNonQuery -Store $Store -Sql "INSERT OR REPLACE INTO Mgg_ViewFeed (Pack, ViewName, Feed, IsMain) VALUES ('home', @v, @f, 0)" -Parameters @{ v = $v; f = $f }; $n++ } }
                }
            }
        }
    }
    $n
}
# ---- the findings loop (docs\reports.md, "The findings loop"): the history of findings, the views that read the packs, the update

function Set-MggFindingViews {
    # Makes Mgg_FindingSource, Mgg_FindingSourcePack and Mgg_RuleMode from what the engine found among the pack views (Update-MggFindingViews).
    #   -Sources  @{ Pack; All = the view the findings are read from (<Prefix>_ActionAll, else <Prefix>_Action); Unknown = view name or $null; Accepted = view name or $null }
    #   -Rules    @{ Pack; View = <Prefix>_Rule; Mode = the Mode column or $null; Enabled = the Enabled column or $null }
    # One transaction: a reader sees the old text or the new. No source, no rule view: the three views exist and are empty.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [object[]]$Sources = @(), [object[]]$Rules = @())
    foreach ($s in @($Sources)) { foreach ($n in $s.All, $s.Unknown, $s.Accepted) { if ($n) { Assert-MggSafeName ([string]$n) 'finding view' } } }
    foreach ($r in @($Rules)) { Assert-MggSafeName ([string]$r.View) 'rule view' }
    $empty = 'SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS INTEGER) AS "Priority", CAST(NULL AS TEXT) AS "ObjectType", CAST(NULL AS TEXT) AS "ObjectKey", CAST(NULL AS TEXT) AS "ObjectName", CAST(NULL AS TEXT) AS "Detail", CAST(NULL AS TEXT) AS "WhatToDo", CAST(NULL AS INTEGER) AS "IsUnknown", CAST(NULL AS TEXT) AS "AcceptedReason", CAST(NULL AS TEXT) AS "AcceptedBy" WHERE 0'
    $emptyPack = 'SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "ViewName" WHERE 0'
    $emptyMode = 'SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS TEXT) AS "Mode" WHERE 0'
    $on = ' ON {0}."Rule" = a."Rule" COLLATE NOCASE AND {0}."ObjectType" = a."ObjectType" COLLATE NOCASE AND {0}."ObjectKey" = a."ObjectKey" COLLATE NOCASE'
    $src = [System.Collections.Generic.List[string]]::new(); $packs = [System.Collections.Generic.List[string]]::new()
    foreach ($s in @($Sources)) {
        $sel = 'SELECT a."Pack" AS "Pack", a."Rule" AS "Rule", a."Priority" AS "Priority", a."ObjectType" AS "ObjectType", a."ObjectKey" AS "ObjectKey", a."ObjectName" AS "ObjectName", a."Detail" AS "Detail", a."WhatToDo" AS "WhatToDo", '
        $join = ''
        if ($s.Unknown) { $sel += 'CASE WHEN u."Rule" IS NULL THEN 0 ELSE 1 END AS "IsUnknown", '; $join += ' LEFT JOIN (SELECT DISTINCT "Rule", "ObjectType", "ObjectKey" FROM "' + $s.Unknown + '") AS u' + ($on -f 'u') }
        else { $sel += '0 AS "IsUnknown", ' }
        if ($s.Accepted) {
            $sel += 'CASE WHEN x."Rule" IS NULL THEN NULL ELSE COALESCE(NULLIF(x."Reason", ''''), ''accepted in the pack''''s own list'') END AS "AcceptedReason", x."DecidedBy" AS "AcceptedBy" '
            $join += ' LEFT JOIN (SELECT "Rule", "ObjectType", "ObjectKey", MIN("Reason") AS "Reason", MIN("DecidedBy") AS "DecidedBy" FROM "' + $s.Accepted + '" GROUP BY "Rule", "ObjectType", "ObjectKey") AS x' + ($on -f 'x')
        } else { $sel += 'NULL AS "AcceptedReason", NULL AS "AcceptedBy" ' }
        $src.Add($sel + 'FROM "' + $s.All + '" AS a' + $join)
        $packs.Add('SELECT ' + (ConvertTo-MggSqlLiteral ([string]$s.Pack)) + ' AS "Pack", ' + (ConvertTo-MggSqlLiteral ([string]$s.All)) + ' AS "ViewName"')
    }
    $modes = [System.Collections.Generic.List[string]]::new()
    foreach ($r in @($Rules)) {
        $m = if ($r.Mode) { 'CAST("' + $r.Mode + '" AS TEXT)' } elseif ($r.Enabled) { 'CASE WHEN CAST("' + $r.Enabled + '" AS INTEGER) = 0 THEN ''Off'' ELSE ''On'' END' } else { '''On''' }
        $modes.Add('SELECT ' + (ConvertTo-MggSqlLiteral ([string]$r.Pack)) + ' AS "Pack", CAST("Rule" AS TEXT) AS "Rule", ' + $m + ' AS "Mode" FROM "' + $r.View + '"')
    }
    $bodies = [ordered]@{
        Mgg_FindingSource     = $(if ($src.Count -gt 0) { $src -join ' UNION ALL ' } else { $empty })
        Mgg_FindingSourcePack = $(if ($packs.Count -gt 0) { $packs -join ' UNION ALL ' } else { $emptyPack })
        Mgg_RuleMode          = $(if ($modes.Count -gt 0) { $modes -join ' UNION ALL ' } else { $emptyMode })
    }
    Use-MggTransaction -Store $Store -Script {
        foreach ($k in $bodies.Keys) {
            $null = Invoke-MggNonQuery -Store $Store -Sql ('DROP VIEW IF EXISTS "' + $k + '"')
            $null = Invoke-MggNonQuery -Store $Store -Sql ('CREATE VIEW "' + $k + '" AS ' + $bodies[$k])
        }
    }
}

function Get-MggFindingSetting {
    # The settings of the loop (Mgg_FindingSetting: StaleAfterCadences, GuardRisePercent, GuardMinChange, ExceptionMayBeOpenEnded, FixTimeWindowDays, ClosedKeepDays), one object.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    @(Invoke-MggQuery -Store $Store -Sql 'SELECT * FROM Mgg_FindingSetting')[0]
}

function Get-MggFindingPack {
    # One object per pack the loop follows (the table FindingPack): Pack, AsOfUtc, AppliedUtc, Status, HoldReason, HoldSinceUtc, PreviousCount, CurrentCount, CheckedUtc; Source = the view the findings are read from, DataAsOfUtc and DataIsStale (Mgg_FindingPackAsOf).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Pack)
    $sql = 'SELECT s.Pack AS Pack, s.ViewName AS Source, p.AsOfUtc AS AsOfUtc, p.AppliedUtc AS AppliedUtc, COALESCE(p.Status, ''New'') AS Status, p.HoldReason AS HoldReason, p.HoldSinceUtc AS HoldSinceUtc, p.PreviousCount AS PreviousCount, p.CurrentCount AS CurrentCount, p.CheckedUtc AS CheckedUtc, a.DataAsOfUtc AS DataAsOfUtc, COALESCE(a.DataIsStale, 0) AS DataIsStale FROM Mgg_FindingSourcePack s LEFT JOIN FindingPack p ON p.Pack = s.Pack COLLATE NOCASE LEFT JOIN Mgg_FindingPackAsOf a ON a.Pack = s.Pack COLLATE NOCASE'
    if ($Pack) { Invoke-MggQuery -Store $Store -Sql ($sql + ' WHERE s.Pack = @pack COLLATE NOCASE') -Parameters @{ pack = $Pack } } else { Invoke-MggQuery -Store $Store -Sql ($sql + ' ORDER BY s.Pack') }
}

function Update-MggFindingHistory {
    # Brings the history of one pack (table Finding) in step with the findings the pack shows now (Mgg_FindingSource), set-based: one statement per class of change.
    # The time of a change is the DATA time of the pack (Mgg_FindingPackAsOf.DataAsOfUtc: the oldest last-complete load among its feeds), not the clock: running it twice on the same data changes nothing.
    #   new key -> inserted; present -> LastSeen, texts; absent -> ClosedUtc (a rule that is Off closes nothing); present after closing -> reopened (ReopenedCount + 1).
    #   The data is stale (a feed older than StaleAfterCadences of its cadences, or never complete) -> nothing is closed, reopened or advanced; the pack is marked HeldStale.
    #   A list the pack reads (Feed.Completeness list, enabled) has a NEWEST load that Failed or is Held (Mgg_FindingPackAsOf.BadFeeds) -> the same, the pack is marked HeldFeed, until a good load of that feed.
    #   The mass-change guard: open findings rise by more than GuardRisePercent AND more than GuardMinChange, or fall to zero from more than GuardMinChange -> not applied, HeldGuard, until
    #   -Release or an update within the limits. A pack with no earlier update is never held.
    # Returns @{ Pack; Result = applied | held-stale | held-feed | held-guard | no-source | older; AsOfUtc; Opened; Closed; Reopened; Open; Previous; Current; Reason }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Pack, [datetime]$NowUtc, [switch]$Release)
    $now = ConvertTo-MggUtcText (Get-MggNow $NowUtc)
    $res = [ordered]@{ Pack = $Pack; Result = 'no-source'; AsOfUtc = $null; Opened = 0; Closed = 0; Reopened = 0; Open = 0; Previous = 0; Current = 0; Reason = '' }
    $src = @(Invoke-MggQuery -Store $Store -Sql 'SELECT Pack FROM Mgg_FindingSourcePack WHERE Pack = @p COLLATE NOCASE' -Parameters @{ p = $Pack })
    if ($src.Count -eq 0) { return [pscustomobject]$res }
    $Pack = [string]$src[0].Pack; $res.Pack = $Pack
    $fa = @(Invoke-MggQuery -Store $Store -Sql 'SELECT DataAsOfUtc, DataIsStale, StaleFeeds, BadFeedCount, BadFeeds FROM Mgg_FindingPackAsOf WHERE Pack = @p COLLATE NOCASE' -Parameters @{ p = $Pack })
    $asof = if ($fa.Count -gt 0 -and $fa[0].DataAsOfUtc) { [string]$fa[0].DataAsOfUtc } else { $now }
    $stale = ($fa.Count -gt 0 -and [int]$fa[0].DataIsStale -eq 1)
    $badFeed = ($fa.Count -gt 0 -and [int]$fa[0].BadFeedCount -gt 0)
    $cfg = Get-MggFindingSetting -Store $Store
    $p = @{ p = $Pack; t = $asof }
    $st = @(Invoke-MggQuery -Store $Store -Sql 'SELECT AsOfUtc, Status, HoldSinceUtc FROM FindingPack WHERE Pack = @p COLLATE NOCASE' -Parameters @{ p = $Pack })
    $res.AsOfUtc = $asof
    $result = Use-MggTransaction -Store $Store -Script {
        $prev = [int]@(Invoke-MggQuery -Store $Store -Sql 'SELECT COUNT(*) AS N FROM Finding f WHERE f.Pack = @p AND f.ClosedUtc IS NULL AND NOT EXISTS (SELECT 1 FROM Mgg_RuleMode m WHERE m.Pack = f.Pack COLLATE NOCASE AND m.Rule = f.Rule COLLATE NOCASE AND m.Mode = ''Off'')' -Parameters @{ p = $Pack })[0].N
        $res.Previous = $prev
        $holdSince = if ($st.Count -gt 0 -and $st[0].HoldSinceUtc -and $st[0].Status -like 'Held*') { [string]$st[0].HoldSinceUtc } else { $now }
        $upsert = 'INSERT INTO FindingPack (Pack, AsOfUtc, AppliedUtc, Status, HoldReason, HoldSinceUtc, PreviousCount, CurrentCount, CheckedUtc) VALUES (@p, @asof, @applied, @status, @reason, @since, @prev, @cur, @now) ' +
                  'ON CONFLICT (Pack) DO UPDATE SET AsOfUtc = excluded.AsOfUtc, AppliedUtc = excluded.AppliedUtc, Status = excluded.Status, HoldReason = excluded.HoldReason, HoldSinceUtc = excluded.HoldSinceUtc, PreviousCount = excluded.PreviousCount, CurrentCount = excluded.CurrentCount, CheckedUtc = excluded.CheckedUtc'
        $hold = 'INSERT INTO FindingPack (Pack, Status, HoldReason, HoldSinceUtc, PreviousCount, CurrentCount, CheckedUtc) VALUES (@p, @status, @reason, @since, @prev, @cur, @now) ON CONFLICT (Pack) DO UPDATE SET Status = excluded.Status, HoldReason = excluded.HoldReason, HoldSinceUtc = excluded.HoldSinceUtc, PreviousCount = excluded.PreviousCount, CurrentCount = excluded.CurrentCount, CheckedUtc = excluded.CheckedUtc'
        if ($stale) {
            $why = 'Stale data: ' + $(if ($fa[0].StaleFeeds) { "feed(s) $($fa[0].StaleFeeds) older than $($cfg.StaleAfterCadences) cadence(s) or never complete" } else { 'a feed of the pack is stale' }) + '; no finding was closed, reopened or advanced.'
            $null = Invoke-MggNonQuery -Store $Store -Sql $hold -Parameters @{ p = $Pack; status = 'HeldStale'; reason = $why; since = $holdSince; prev = $prev; cur = $null; now = $now }
            $res.Result = 'held-stale'; $res.Reason = $why; return
        }
        if ($badFeed) {
            # a list this pack reads has a newest load that Failed or is Held (it is not stale yet: the load before it is still recent, and still shown): nothing is closed, reopened or advanced
            $why = "A list this pack reads did not load as it should: $($fa[0].BadFeeds). The previous load of it is still shown, but a finding is not closed, reopened or advanced on a list whose newest load failed or is held; the history waits for a good load of it."
            $null = Invoke-MggNonQuery -Store $Store -Sql $hold -Parameters @{ p = $Pack; status = 'HeldFeed'; reason = $why; since = $holdSince; prev = $prev; cur = $null; now = $now }
            $res.Result = 'held-feed'; $res.Reason = $why; return
        }
        if ($st.Count -gt 0 -and $st[0].AsOfUtc -and [string]$st[0].AsOfUtc -gt $asof) { $res.Result = 'older'; $res.Reason = 'the data time is older than the last applied update'; return }
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingStage WHERE Pack = @p' -Parameters @{ p = $Pack }
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingOff WHERE Pack = @p' -Parameters @{ p = $Pack }
        $null = Invoke-MggNonQuery -Store $Store -Sql 'INSERT OR IGNORE INTO FindingOff (Pack, Rule) SELECT @p, Rule FROM Mgg_RuleMode WHERE Pack = @p COLLATE NOCASE AND Mode = ''Off''' -Parameters @{ p = $Pack }
        $null = Invoke-MggNonQuery -Store $Store -Sql ('INSERT INTO FindingStage (Pack, Rule, ObjectType, ObjectKey, ObjectName, Priority, Detail, WhatToDo, IsUnknown, AcceptedReason, AcceptedBy) ' +
            'SELECT @p, MIN(s.Rule), MIN(s.ObjectType), COALESCE(s.ObjectKey, ''''), MIN(s.ObjectName), MIN(s.Priority), MIN(s.Detail), MIN(s.WhatToDo), MAX(COALESCE(s.IsUnknown, 0)), MIN(s.AcceptedReason), MIN(s.AcceptedBy) ' +
            'FROM Mgg_FindingSource s WHERE s.Pack = @p COLLATE NOCASE AND s.Rule IS NOT NULL AND s.ObjectType IS NOT NULL ' +
            'GROUP BY s.Rule COLLATE NOCASE, s.ObjectType COLLATE NOCASE, COALESCE(s.ObjectKey, '''') COLLATE NOCASE') -Parameters @{ p = $Pack }
        $cur = [int]@(Invoke-MggQuery -Store $Store -Sql 'SELECT COUNT(*) AS N FROM FindingStage WHERE Pack = @p' -Parameters @{ p = $Pack })[0].N
        $res.Current = $cur
        $guard = $null
        if ($st.Count -gt 0 -and -not $Release) {
            $minChange = [int]$cfg.GuardMinChange; $pct = [int]$cfg.GuardRisePercent
            if ($prev -gt 0 -and $cur -gt $prev * (1 + $pct / 100.0) -and ($cur - $prev) -gt $minChange) { $guard = "Mass change: open findings would rise from $prev to $cur (more than $pct percent and more than $minChange); not applied. Release it with Invoke-Mgg.ps1 -ReleaseFindings $Pack if it is right." }
            elseif ($cur -eq 0 -and $prev -gt $minChange) { $guard = "Mass change: open findings would fall from $prev to 0 (more than $minChange); not applied. Release it with Invoke-Mgg.ps1 -ReleaseFindings $Pack if it is right." }
        }
        if ($guard) {
            $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingStage WHERE Pack = @p' -Parameters @{ p = $Pack }
            $null = Invoke-MggNonQuery -Store $Store -Sql $hold -Parameters @{ p = $Pack; status = 'HeldGuard'; reason = $guard; since = $holdSince; prev = $prev; cur = $cur; now = $now }
            $res.Result = 'held-guard'; $res.Reason = $guard; return
        }
        $k = ' s.Pack = f.Pack AND s.Rule = f.Rule AND s.ObjectType = f.ObjectType AND s.ObjectKey = f.ObjectKey'
        # closed: fresh data no longer shows it (a rule that is Off closes nothing)
        $null = Invoke-MggNonQuery -Store $Store -Sql ('UPDATE Finding AS f SET ClosedUtc = @t WHERE f.Pack = @p AND f.ClosedUtc IS NULL AND NOT EXISTS (SELECT 1 FROM FindingStage s WHERE' + $k + ') AND NOT EXISTS (SELECT 1 FROM FindingOff o WHERE o.Pack = f.Pack AND o.Rule = f.Rule)') -Parameters $p
        # reopened: present again after closing (FirstSeen kept)
        $null = Invoke-MggNonQuery -Store $Store -Sql ('UPDATE Finding AS f SET ClosedUtc = NULL, ReopenedCount = f.ReopenedCount + 1, ReopenedUtc = @t, LastSeenUtc = @t, TimesSeen = f.TimesSeen + 1, ObjectName = s.ObjectName, Priority = s.Priority, Detail = s.Detail, WhatToDo = s.WhatToDo, IsUnknown = s.IsUnknown, AcceptedReason = s.AcceptedReason, AcceptedBy = s.AcceptedBy ' +
            'FROM FindingStage AS s WHERE f.Pack = @p AND f.ClosedUtc IS NOT NULL AND f.ClosedUtc < @t AND' + $k) -Parameters $p
        # seen again: LastSeen and the latest texts (only where something differs, so a second run writes nothing)
        $null = Invoke-MggNonQuery -Store $Store -Sql ('UPDATE Finding AS f SET TimesSeen = f.TimesSeen + CASE WHEN f.LastSeenUtc < @t THEN 1 ELSE 0 END, LastSeenUtc = MAX(f.LastSeenUtc, @t), ObjectName = s.ObjectName, Priority = s.Priority, Detail = s.Detail, WhatToDo = s.WhatToDo, IsUnknown = s.IsUnknown, AcceptedReason = s.AcceptedReason, AcceptedBy = s.AcceptedBy ' +
            'FROM FindingStage AS s WHERE f.Pack = @p AND f.ClosedUtc IS NULL AND' + $k + ' AND (f.LastSeenUtc < @t OR f.ObjectName IS NOT s.ObjectName OR f.Priority IS NOT s.Priority OR f.Detail IS NOT s.Detail OR f.WhatToDo IS NOT s.WhatToDo OR f.IsUnknown <> s.IsUnknown OR f.AcceptedReason IS NOT s.AcceptedReason OR f.AcceptedBy IS NOT s.AcceptedBy)') -Parameters $p
        # new keys
        $null = Invoke-MggNonQuery -Store $Store -Sql ('INSERT INTO Finding (Pack, Rule, ObjectType, ObjectKey, ObjectName, Priority, Detail, WhatToDo, FirstSeenUtc, LastSeenUtc, IsUnknown, AcceptedReason, AcceptedBy) ' +
            'SELECT s.Pack, s.Rule, s.ObjectType, s.ObjectKey, s.ObjectName, s.Priority, s.Detail, s.WhatToDo, @t, @t, s.IsUnknown, s.AcceptedReason, s.AcceptedBy FROM FindingStage s WHERE s.Pack = @p ' +
            'AND NOT EXISTS (SELECT 1 FROM Finding f WHERE f.Pack = s.Pack AND f.Rule = s.Rule AND f.ObjectType = s.ObjectType AND f.ObjectKey = s.ObjectKey) ORDER BY s.Rule, s.ObjectType, s.ObjectKey') -Parameters $p
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingStage WHERE Pack = @p' -Parameters @{ p = $Pack }
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingOff WHERE Pack = @p' -Parameters @{ p = $Pack }
        # the trend: what this data time opened, closed and reopened, per rule (rewritten, so a second run gives the same rows)
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingRun WHERE Pack = @p AND AsOfUtc = @t' -Parameters $p
        $null = Invoke-MggNonQuery -Store $Store -Sql ('INSERT INTO FindingRun (Pack, Rule, AsOfUtc, Opened, Closed, Reopened, OpenAtEnd) SELECT Pack, Rule, @t, SUM(CASE WHEN FirstSeenUtc = @t THEN 1 ELSE 0 END), SUM(CASE WHEN ClosedUtc = @t THEN 1 ELSE 0 END), SUM(CASE WHEN ReopenedUtc = @t THEN 1 ELSE 0 END), SUM(CASE WHEN ClosedUtc IS NULL THEN 1 ELSE 0 END) ' +
            'FROM Finding WHERE Pack = @p GROUP BY Pack, Rule HAVING SUM(CASE WHEN FirstSeenUtc = @t OR ClosedUtc = @t OR ReopenedUtc = @t OR ClosedUtc IS NULL THEN 1 ELSE 0 END) > 0') -Parameters $p
        # the closed findings are forgotten after ClosedKeepDays
        $cut = ([datetime]::Parse($asof, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)).AddDays(-[int]$cfg.ClosedKeepDays)
        $cutText = ConvertTo-MggUtcText $cut
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM Finding WHERE Pack = @p AND ClosedUtc IS NOT NULL AND ClosedUtc < @c' -Parameters @{ p = $Pack; c = $cutText }
        $null = Invoke-MggNonQuery -Store $Store -Sql 'DELETE FROM FindingRun WHERE Pack = @p AND AsOfUtc < @c' -Parameters @{ p = $Pack; c = $cutText }
        $c = @(Invoke-MggQuery -Store $Store -Sql 'SELECT SUM(CASE WHEN FirstSeenUtc = @t THEN 1 ELSE 0 END) AS O, SUM(CASE WHEN ClosedUtc = @t THEN 1 ELSE 0 END) AS C, SUM(CASE WHEN ReopenedUtc = @t THEN 1 ELSE 0 END) AS R, SUM(CASE WHEN ClosedUtc IS NULL THEN 1 ELSE 0 END) AS N FROM Finding WHERE Pack = @p' -Parameters $p)[0]
        $res.Opened = [int]$c.O; $res.Closed = [int]$c.C; $res.Reopened = [int]$c.R; $res.Open = [int]$c.N
        $null = Invoke-MggNonQuery -Store $Store -Sql $upsert -Parameters @{ p = $Pack; asof = $asof; applied = $now; status = 'Applied'; reason = $null; since = $null; prev = $prev; cur = $cur; now = $now }
        $res.Result = 'applied'
    }
    [pscustomobject]$res
}

# ---- SQL the operator wrote

function Invoke-MggKeysQuery {
    # The `keys:` of a visit collector. -Spec (the neutral form, ConvertFrom-MggKeysSpec of the Collector module): the provider reads the column of the table or view
    # with the filters, as ItemKey rows, and no SQL text of anybody's is run; a source that does not exist yet is "source not available: <name>". -Sql: the SQLite-only
    # form, USER SQL run as written (rows with an ItemKey column; a failure is the store's own error text, "no such table").
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Sql, [System.Collections.IDictionary]$Spec)
    if (-not $Spec) { return (Invoke-MggQuery -Store $Store -Sql $Sql) }
    Assert-MggIdentifier $Spec.Table 'table'; Assert-MggIdentifier $Spec.Column 'column'
    if (-not (Test-MggObject -Store $Store -Name $Spec.Table -Type 'any')) { throw "source not available: $($Spec.Table)" }
    $p = @{}; $w = [System.Collections.Generic.List[string]]::new(); $i = 0
    foreach ($c in $Spec.Where) {
        Assert-MggIdentifier $c.Column 'column'
        $col = '"' + $c.Column + '"'
        switch ($c.Op) {
            'null'    { $w.Add("$col IS NULL") }
            'notnull' { $w.Add("$col IS NOT NULL") }
            'in'      { $names = foreach ($v in $c.Values) { $p["k$i"] = $v; '@k' + $i++ }; $w.Add("$col IN (" + ($names -join ', ') + ')') }
            default   { $p["k$i"] = $c.Values[0]; $op = switch ($c.Op) { 'eq' { '=' } 'ne' { '<>' } 'like' { 'LIKE' } }; $w.Add("$col $op @k$i"); $i++ }
        }
    }
    Invoke-MggQuery -Store $Store -Sql ('SELECT "' + $Spec.Column + '" AS ItemKey FROM "' + $Spec.Table + '"' + $(if ($w.Count) { ' WHERE ' + ($w -join ' AND ') })) -Parameters $p
}

function Install-MggViewText {
    # USER SQL, run as written: the statements of a report's views.sql (already split and checked by the installer), in order. Call inside a transaction.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string[]]$Statements)
    foreach ($s in $Statements) { $null = Invoke-MggNonQuery -Store $Store -Sql $s }
}

function Get-MggStoreSql {
    # The fixed statements of this module, by name (for review and for checking the SQL outside PowerShell).
    return $script:Sql.Clone()
}

# ---- the process and the file around the store (what the runner, the console and the publisher need besides queries)

function Open-MggReadStore {
    # Another, read-only handle on the same store (the publisher reads the rows of a load through handles of its own).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Open-MggStore -Path ([string]$Store.Path) -ReadOnly
}

function New-MggLockError {
    param([int]$Exit, [string]$Message)
    $e = [Exception]::new($Message)
    $e.Data['MggExit'] = $Exit
    return $e
}

function Lock-MggStore {
    # The single-instance lock of the runner: <database>.lock held with FileShare.None until the returned object is disposed.
    # Throws an exception with Data['MggExit'] = 3 when another runner holds it, 2 when the directory or the file cannot be made.
    [CmdletBinding()]
    param([string]$Path, [System.Collections.IDictionary]$Settings, [string]$ConfigDir, [string]$DriverPath)
    if (-not $Path) { throw (New-MggLockError 2 "The SQLite provider needs the path of the database file (config: 'database').") }
    $dir = Split-Path -Parent $Path
    try { if ($dir -and -not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Force -Path $dir } }
    catch { throw (New-MggLockError 2 "database directory cannot be created: $dir") }
    # THE LOCK IS THE OPEN HANDLE, NOT THE FILE: a runner that is stopped hard (Stop-Process, power loss) leaves a 0-byte <database>.lock behind, and the operating system releases the handle with
    # the process, so a leftover file never blocks the next start. A live runner is told from a leftover file by trying to open it: refused = held. There is no process id in the file on purpose
    # (it could not be trusted after a reboot, and nothing needs it). A clean stop deletes the file (DeleteOnClose). A leftover file that is found is reported through StaleNote on the returned object.
    $existed = Test-Path -LiteralPath "$Path.lock" -PathType Leaf
    try {
        $fs = [IO.FileStream]::new("$Path.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
        if ($existed) { $fs | Add-Member -NotePropertyName StaleNote -NotePropertyValue "found the lock file $Path.lock left behind by a runner that was stopped without cleaning up; nothing holds it (the lock is the open file, not its existence), so it is reused" -Force }
        return $fs
    }
    catch [IO.IOException] { throw (New-MggLockError 3 "already running (lock $Path.lock is held)") }
    catch { throw (New-MggLockError 2 "lock file cannot be opened: $Path.lock: $($_.Exception.Message)") }
}

function Test-MggStoreLocked {
    # $true when a runner holds the lock. Does not create anything and lets go at once.
    [CmdletBinding()]
    param([string]$Path, [System.Collections.IDictionary]$Settings, [string]$ConfigDir, [string]$DriverPath)
    if (-not $Path) { return $false }
    $f = "$Path.lock"
    if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return $false }
    try { $h = [IO.File]::Open($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite); $h.Dispose(); return $false }
    catch [IO.IOException] { return $true }
    catch { return $false }
}

function Get-MggStoreInfo {
    # For the console's status: @{ path; sizeBytes; walBytes; driver = @{ name; version } }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    $db = Get-Item -LiteralPath ([string]$Store.Path) -ErrorAction SilentlyContinue
    $wal = Get-Item -LiteralPath ("$($Store.Path)-wal") -ErrorAction SilentlyContinue
    $drv = $null; try { $drv = ([type]'Microsoft.Data.Sqlite.SqliteConnection').Assembly.GetName().Version.ToString() } catch { }
    [ordered]@{ path = [string]$Store.Path; schemaVersion = (Get-MggStoreSchemaVersion -Store $Store); codeSchemaVersion = (Get-MggEngineSchemaInfo).Version; sizeBytes = $(if ($db) { $db.Length } else { 0 }); walBytes = $(if ($wal) { $wal.Length } else { 0 }); driver = [ordered]@{ name = 'Microsoft.Data.Sqlite'; version = $drv } }
}

function Test-MggStoreBusy {
    # $true when the error says the store is busy or locked by another writer (the console answers 503 then).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Message)
    return ($Message -match 'database is locked|busy')
}
Export-ModuleMember -Function @(
    'Open-MggStore', 'Close-MggStore', 'Open-MggReadStore', 'Lock-MggStore', 'Test-MggStoreLocked', 'Get-MggStoreInfo', 'Test-MggStoreBusy', 'Initialize-MggSchema',
    'Invoke-MggQuery', 'Invoke-MggNonQuery', 'Use-MggTransaction',
    'Register-MggFeed', 'Get-MggFeed', 'Set-MggFeed',
    'Start-MggLoad', 'Complete-MggLoad',
    'Write-MggRows',
    'Sync-MggVisitItems', 'Get-MggDueVisitItems', 'Set-MggVisitItem',
    'Update-MggCurrentView', 'Remove-MggOldLoads', 'Write-MggHttpMinute', 'Move-MggTable', 'Get-MggFeedState', 'Set-MggFeedState', 'Clear-MggFeedState',
    'Get-MggMeta', 'Set-MggMeta', 'Remove-MggMeta', 'Get-MggRunRequest', 'Set-MggRunRequest', 'Remove-MggRunRequest',
    'Get-MggFeedSetting', 'Set-MggFeedSetting', 'Reset-MggVisitItems',
    'Get-MggCurrentViewSql', 'Get-MggPurgeSql', 'Get-MggStoreSql', 'Get-MggPreviousRowSql',
    'Sync-MggIndexes', 'Get-MggIndexSql',
    'Test-MggObject', 'Get-MggTableColumns', 'Get-MggTableList', 'Get-MggRowCount', 'Assert-MggReadable', 'Get-MggLoadSummary', 'Get-MggHttpSummary', 'Register-MggHost', 'Get-MggHost', 'Set-MggHost', 'Get-MggLoadRange', 'Get-MggRowReader', 'Get-MggViewRows', 'Invoke-MggStoreCheckpoint', 'Set-MggStoreAtRest', 'Save-MggNotifyState', 'Add-MggNotifySent', 'Get-MggFeedTable', 'Get-MggLoadList', 'Get-MggNewestLoadStart', 'Get-MggLoadStartByFeed', 'Get-MggFreshness', 'Get-MggVisitNextDue', 'Get-MggVisitItemCount', 'Get-MggVisitItemList', 'Set-MggVisitDueNow', 'Get-MggMetaList', 'Get-MggPublish', 'Set-MggPublishPending', 'Add-MggPublishPending', 'Set-MggPublishComplete', 'Set-MggPublishFailed', 'Set-MggPublishSuperseded', 'Get-MggPublishOwedLoad', 'Get-MggSetupRow', 'Get-MggSetupSource', 'Test-MggSetupRow', 'Add-MggSetupRow', 'Set-MggSetupEnabled', 'Sync-MggSetupRows', 'New-MggSetupTable', 'Initialize-MggSetupTable', 'Initialize-MggLandingTable', 'Test-MggLandingPlaceholder', 'Get-MggPlaceholderViewSql', 'Get-MggUnlistedSetupKey', 'Get-MggKeyProfile', 'Get-MggColumnProfile', 'Remove-MggSetupRow', 'Get-MggSetupTableRow', 'Set-MggSetupTableRow', 'Get-MggPivotViewSql', 'Set-MggPivotView', 'Get-MggDimViewSql', 'Set-MggDimensionView', 'Set-MggDimensionRules', 'Remove-MggView', 'Invoke-MggKeysQuery', 'Install-MggViewText',
    'Set-MggFindingViews', 'Get-MggFindingSetting', 'Get-MggFindingPack', 'Update-MggFindingHistory',
    'Get-MggContractViewSql', 'Get-MggContractCandidate', 'Set-MggContractView', 'Get-MggContractListSql', 'Set-MggContractList',
    'Set-MggBasis', 'Set-MggKeptDefinition', 'Get-MggKeptResult', 'Get-MggKeptAfterLoad', 'Initialize-MggKeptView', 'Remove-MggKept', 'Invoke-MggKeptBuild', 'Invoke-MggKeptSwap', 'Set-MggKeptBuilt', 'Set-MggKeptError', 'Set-MggSetupTableStamp'
)
