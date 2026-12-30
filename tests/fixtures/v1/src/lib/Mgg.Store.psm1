# Mgg.Store.psm1 - the SQLite store: schema, feeds, loads, visit items, row sink, current views.
# Driver: Microsoft.Data.Sqlite from lib\sqlite (tools\Restore-Dependencies.ps1).
# Every SQL statement is plain text in $script:Sql or comes from a Get-Mgg*Sql function, so it can be read and checked on its own.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:NamePattern   = '^[A-Za-z][A-Za-z0-9_]{0,60}$'
$script:FeedPattern   = '^[a-z][a-z0-9-]*$'
$script:EngineTables  = @('Meta', 'Feed', 'FeedTable', 'Load', 'VisitItem', 'VisitKeyStage', 'PropertySetup', 'Feed_Freshness', 'Visit_Freshness')
$script:SystemColumns = @('_RowId', '_LoadId', '_ItemKey', '_CollectedUtc')
$script:DriverMissing = 'SQLite driver not found: run tools\Restore-Dependencies.ps1'

$script:Sql = @{
    PragmaWal        = 'PRAGMA journal_mode=WAL'
    PragmaBusy       = 'PRAGMA busy_timeout=10000'
    Begin            = 'BEGIN IMMEDIATE'
    Commit           = 'COMMIT'
    Rollback         = 'ROLLBACK'
    ObjectExists     = 'SELECT name FROM sqlite_master WHERE type = @type AND name = @name COLLATE NOCASE'
    TableColumns     = 'SELECT name FROM pragma_table_info(@name) ORDER BY cid'
    MetaSet          = 'UPDATE Meta SET "Value" = @value WHERE "Key" = @key'

    FeedUpdate       = 'UPDATE Feed SET Shape = @shape, Connector = @connector, CadenceMinutes = @cadence, MaxAttempts = @maxAttempts, Tables = @tables, KeysSql = @keysSql, Description = @description, UpdatedUtc = @now WHERE Name = @name'
    FeedInsert       = 'INSERT INTO Feed (Name, Shape, Connector, CadenceMinutes, CadenceOverride, MaxAttempts, Tables, KeysSql, Description, Enabled, RegisteredUtc, UpdatedUtc) VALUES (@name, @shape, @connector, @cadence, NULL, @maxAttempts, @tables, @keysSql, @description, 1, @now, @now)'
    FeedSelect       = 'SELECT Name, Shape, Connector, CadenceMinutes, CadenceOverride, COALESCE(CadenceOverride, CadenceMinutes) AS EffectiveCadenceMinutes, MaxAttempts, Tables, KeysSql, Description, Enabled, RegisteredUtc, UpdatedUtc FROM Feed WHERE (@name IS NULL OR Name = @name) ORDER BY Name'
    FeedSetEnabled   = 'UPDATE Feed SET Enabled = @enabled WHERE Name = @name'
    FeedSetCadence   = 'UPDATE Feed SET CadenceOverride = @cadence WHERE Name = @name'

    LoadAbandon      = 'UPDATE "Load" SET Status = ''Abandoned'', EndedUtc = @now, Error = COALESCE(Error, ''abandoned: a newer load of the feed started'') WHERE Feed = @feed AND Status = ''Running'''
    LoadInsert       = 'INSERT INTO "Load" (Feed, Status, StartedUtc, "Rows") VALUES (@feed, ''Running'', @now, 0)'
    LastRowId        = 'SELECT last_insert_rowid() AS Id'
    LoadComplete     = 'UPDATE "Load" SET Status = @status, EndedUtc = @now, "Rows" = COALESCE(@rows, "Rows"), ItemsTotal = COALESCE(@itemsTotal, ItemsTotal), ItemsDone = COALESCE(@itemsDone, ItemsDone), ItemsFailed = COALESCE(@itemsFailed, ItemsFailed), Error = @error WHERE LoadId = @loadId'
    LoadAddRows      = 'UPDATE "Load" SET "Rows" = COALESCE("Rows", 0) + @n WHERE LoadId = @loadId'
    LoadFeed         = 'SELECT l.LoadId, l.Feed, l.Status, f.Shape FROM "Load" AS l LEFT JOIN Feed AS f ON f.Name = l.Feed WHERE l.LoadId = @loadId'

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
    VisitGet         = 'SELECT Feed, ItemKey, Status, Attempts, DueUtc, Present, FirstSeenUtc, LastAttemptUtc, LastSuccessUtc, LastLoadId, Error FROM VisitItem WHERE Feed = @feed AND ItemKey = @key'
    VisitDone        = 'UPDATE VisitItem SET Status = ''Done'', Attempts = 0, DueUtc = @dueCadence, LastAttemptUtc = @now, LastSuccessUtc = @now, LastLoadId = @loadId, Error = NULL WHERE Feed = @feed AND ItemKey = @key'
    VisitFail        = 'UPDATE VisitItem SET Status = ''Failed'', Attempts = 0, DueUtc = @dueCadence, LastAttemptUtc = @now, Error = @error WHERE Feed = @feed AND ItemKey = @key'
    # every expression on the right reads the row as it was before the update
    VisitError       = 'UPDATE VisitItem SET Status = CASE WHEN Attempts + 1 < @max THEN ''Queued'' ELSE ''Parked'' END, DueUtc = CASE WHEN Attempts + 1 < @max THEN strftime(''%Y-%m-%dT%H:%M:%SZ'', @now, ''+'' || MIN(900, 60 * (Attempts + 1)) || '' seconds'') ELSE @dueCadence END, Attempts = Attempts + 1, LastAttemptUtc = @now, Error = @error WHERE Feed = @feed AND ItemKey = @key'
    VisitRetry       = 'UPDATE VisitItem SET Status = ''Queued'', DueUtc = @dueRetry, LastAttemptUtc = @now, Error = @error WHERE Feed = @feed AND ItemKey = @key'
    VisitRequeue     = 'UPDATE VisitItem SET Status = ''Queued'', Attempts = 0, DueUtc = @now WHERE Feed = @feed AND Present = 1 AND Status = @status'

    MetaGet          = 'SELECT "Value" FROM Meta WHERE "Key" = @key'
    MetaInsert       = 'INSERT INTO Meta ("Key", "Value") VALUES (@key, @value)'
    MetaDelete       = 'DELETE FROM Meta WHERE "Key" = @key'
    MetaPrefix       = 'SELECT "Key", "Value" FROM Meta WHERE substr("Key", 1, length(@prefix)) = @prefix ORDER BY "Key"'
}

# ---------------------------------------------------------------- helpers (not exported)

function ConvertTo-MggUtcText {
    # [datetime] -> yyyy-MM-ddTHH:mm:ssZ (milliseconds only when -KeepFraction and there are any). Unspecified kind is taken as UTC.
    param($Value, [switch]$KeepFraction)
    if ($Value -is [DateTimeOffset]) { $d = $Value.UtcDateTime }
    else {
        $d = [datetime]$Value
        if ($d.Kind -eq [DateTimeKind]::Local) { $d = $d.ToUniversalTime() }
    }
    $fmt = 'yyyy-MM-ddTHH:mm:ssZ'
    if ($KeepFraction -and ($d.Ticks % 10000000) -ne 0) { $fmt = 'yyyy-MM-ddTHH:mm:ss.fffZ' }
    return $d.ToString($fmt, [Globalization.CultureInfo]::InvariantCulture)
}

function Get-MggNow {
    # the caller's -NowUtc when given (tests), else the clock
    param($NowUtc)
    if ($null -ne $NowUtc) {
        $d = [datetime]$NowUtc
        if ($d.Kind -eq [DateTimeKind]::Local) { $d = $d.ToUniversalTime() }
        return [datetime]::SpecifyKind($d, [DateTimeKind]::Utc)
    }
    return [datetime]::UtcNow
}

function ConvertTo-MggDbValue {
    # Any PowerShell value -> $null, [long], [double] or [string]: what the store keeps.
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [System.Management.Automation.PSObject] -and $Value.psobject.BaseObject -isnot [System.Management.Automation.PSCustomObject]) {
        $Value = $Value.psobject.BaseObject
    }
    if ($Value -is [DBNull]) { return $null }
    if ($Value -is [string]) { return $Value }
    if ($Value -is [bool]) { if ($Value) { return [long]1 } else { return [long]0 } }
    if ($Value -is [long] -or $Value -is [int] -or $Value -is [int16] -or $Value -is [byte] -or $Value -is [sbyte] -or $Value -is [uint16] -or $Value -is [uint32]) { return [long]$Value }
    if ($Value -is [uint64]) { if ($Value -le [uint64][long]::MaxValue) { return [long]$Value } else { return $Value.ToString([Globalization.CultureInfo]::InvariantCulture) } }
    if ($Value -is [double] -or $Value -is [single] -or $Value -is [decimal]) {
        $n = [double]$Value
        if ([double]::IsNaN($n) -or [double]::IsInfinity($n)) { return $null }
        return $n
    }
    if ($Value -is [datetime] -or $Value -is [DateTimeOffset]) { return (ConvertTo-MggUtcText $Value -KeepFraction) }
    if ($Value -is [char] -or $Value -is [guid] -or $Value -is [enum] -or $Value -is [timespan] -or $Value -is [uri] -or $Value -is [version]) { return [string]$Value }
    if ($Value -is [System.Collections.IDictionary] -or $Value -is [System.Collections.IEnumerable] -or $Value -is [System.Management.Automation.PSCustomObject]) {
        return [string](ConvertTo-Json -InputObject $Value -Compress -Depth 20)
    }
    if ($Value -is [IFormattable]) { return $Value.ToString($null, [Globalization.CultureInfo]::InvariantCulture) }
    return [string]$Value
}

function Get-MggColumnType {
    # the declared type of a new landing column, from a value already converted by ConvertTo-MggDbValue
    param($DbValue)
    if ($DbValue -is [long]) { return 'INTEGER' }
    if ($DbValue -is [double]) { return 'REAL' }
    return 'TEXT'
}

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
    $r = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.ObjectExists -Parameters @{ type = $Type; name = $Name })
    return ($r.Count -gt 0)
}

function Get-MggTableColumns {
    param($Store, [string]$Name)
    return @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableColumns -Parameters @{ name = $Name } | ForEach-Object { [string]$_.name })
}

function Assert-MggName {
    param([string]$Name, [string]$What)
    if ($Name -cnotmatch $script:NamePattern) { throw "Invalid $What name '$Name': must match $($script:NamePattern)" }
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
        $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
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
    param([Parameter(Mandatory)][string]$Path, [string]$DriverPath)
    Initialize-MggDriver -DriverPath $DriverPath
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $dir = Split-Path -Parent $full
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Force -Path $dir }

    $builder = New-Object Microsoft.Data.Sqlite.SqliteConnectionStringBuilder
    $builder.DataSource = $full
    $builder.Pooling = $false          # Close-MggStore must release the file
    $connection = New-Object Microsoft.Data.Sqlite.SqliteConnection ($builder.ToString())
    $connection.Open()
    $store = @{ Path = $full; Connection = $connection; TxDepth = 0; TxFailed = $false }
    try {
        $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaWal)
        $null = @(Invoke-MggQuery -Store $store -Sql $script:Sql.PragmaBusy)
        if (-not (Test-MggObject -Store $store -Name 'Meta')) { Initialize-MggSchema -Store $store }
    } catch {
        try { $connection.Dispose() } catch { }
        throw
    }
    return $store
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
    if (-not $SchemaPath) { $SchemaPath = Join-Path (Join-Path (Split-Path -Parent $PSScriptRoot) 'sql') 'schema.sql' }
    if (-not (Test-Path -LiteralPath $SchemaPath -PathType Leaf)) { throw "Schema file not found: $SchemaPath" }
    $sql = [IO.File]::ReadAllText($SchemaPath)
    Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $sql
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.MetaSet -Parameters @{ key = 'SchemaVersion'; value = '1' }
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
        [datetime]$NowUtc
    )
    if ($Name -cnotmatch $script:FeedPattern) { throw "Invalid feed name '$Name': must match $($script:FeedPattern)" }
    $Shape = $Shape.ToLowerInvariant()
    if ($Shape -ne 'sweep' -and $Shape -ne 'visit') { throw "Invalid shape '$Shape' for feed '$Name': sweep or visit." }
    if ($CadenceMinutes -lt 1) { throw "Invalid cadence $CadenceMinutes for feed '$Name': at least 1 minute." }
    if ($MaxAttempts -lt 1) { $MaxAttempts = 3 }
    $clean = @($Tables | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
    if ($clean.Count -eq 0) { throw "Feed '$Name' declares no table." }
    foreach ($t in $clean) { Assert-MggLandingName $t }
    $p = @{
        name = $Name; shape = $Shape; connector = $Connector; cadence = $CadenceMinutes; maxAttempts = $MaxAttempts
        tables = ($clean -join ','); keysSql = $(if ($KeysSql) { $KeysSql } else { $null })
        description = $(if ($Description) { $Description } else { $null }); now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc))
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
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Feed, [datetime]$NowUtc)
    $null = Get-MggFeedRow -Store $Store -Name $Feed
    $p = @{ feed = $Feed; now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc)) }
    $id = Use-MggTransaction -Store $Store -Script {
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadAbandon -Parameters $p
        $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadInsert -Parameters $p
        Invoke-MggScalar -Store $Store -Sql $script:Sql.LastRowId
    }
    return [long]$id
}

function Complete-MggLoad {
    # -Rows and the item counts replace what the ledger holds only when given (the sink already counts rows).
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][long]$LoadId,
        [Parameter(Mandatory)][ValidateSet('Complete', 'Partial', 'Failed')][string]$Status,
        [long]$Rows, [int]$ItemsTotal, [int]$ItemsDone, [int]$ItemsFailed, [string]$Error, [datetime]$NowUtc
    )
    $p = @{
        loadId = $LoadId
        status = (@('Complete', 'Partial', 'Failed') | Where-Object { $_ -eq $Status })     # canonical spelling
        now = (ConvertTo-MggUtcText (Get-MggNow $NowUtc))
        rows        = $(if ($PSBoundParameters.ContainsKey('Rows'))        { $Rows }        else { $null })
        itemsTotal  = $(if ($PSBoundParameters.ContainsKey('ItemsTotal'))  { $ItemsTotal }  else { $null })
        itemsDone   = $(if ($PSBoundParameters.ContainsKey('ItemsDone'))   { $ItemsDone }   else { $null })
        itemsFailed = $(if ($PSBoundParameters.ContainsKey('ItemsFailed')) { $ItemsFailed } else { $null })
        error       = $(if ($Error) { Limit-MggText $Error } else { $null })
    }
    $n = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.LoadComplete -Parameters $p
    if ($n -eq 0) { throw "Unknown load $LoadId." }
}

function Limit-MggText {
    param([string]$Text, [int]$Max = 2000)
    if ($Text.Length -gt $Max) { return $Text.Substring(0, $Max) }
    return $Text
}

# ---------------------------------------------------------------- sink

function Assert-MggLandingName {
    param([string]$Table)
    Assert-MggName $Table 'table'
    if ($script:EngineTables -contains $Table) { throw "Invalid table name '$Table': it is an engine table." }
    if ($Table -match '_Current$') { throw "Invalid table name '$Table': the ending _Current is kept for views." }
}

function Get-MggCurrentViewSql {
    # Pure. The statements that (re)create <Table>_Current.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Table,
        [Parameter(Mandatory)][string]$Feed,
        [Parameter(Mandatory)][string]$Shape,
        [Parameter(Mandatory)][string[]]$Columns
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
        $body = "SELECT $list FROM `"$Table`" AS t INNER JOIN VisitItem AS v ON v.Feed = $feedLiteral AND v.ItemKey = t.`"_ItemKey`" AND v.LastLoadId = t.`"_LoadId`" WHERE v.Present = 1"
    } else { throw "Invalid shape '$Shape'." }
    return "DROP VIEW IF EXISTS `"$view`";`nCREATE VIEW `"$view`" AS $body;"
}

function Get-MggCreateTableSql {
    # Pure. $Columns: ordered name -> type.
    param([string]$Table, [System.Collections.IDictionary]$Columns)
    $defs = [System.Collections.Generic.List[string]]::new()
    $defs.Add('"_RowId" INTEGER PRIMARY KEY')
    $defs.Add('"_LoadId" INTEGER NOT NULL')
    $defs.Add('"_ItemKey" TEXT')
    $defs.Add('"_CollectedUtc" TEXT NOT NULL')
    foreach ($c in $Columns.Keys) { $defs.Add('"' + $c + '" ' + $Columns[$c]) }
    return "CREATE TABLE `"$Table`" (" + ($defs -join ', ') + ");`nCREATE INDEX `"IX_${Table}_Load`" ON `"$Table`" (`"_LoadId`", `"_ItemKey`");"
}

function Get-MggAddColumnSql {
    param([string]$Table, [string]$Column, [string]$Type)
    return "ALTER TABLE `"$Table`" ADD COLUMN `"$Column`" $Type"
}

function Get-MggInsertSql {
    # Pure. Parameters: @_load, @_item, @_utc, then @c0..@cN in the order of $Columns.
    param([string]$Table, [string[]]$Columns)
    $names = @('"_LoadId"', '"_ItemKey"', '"_CollectedUtc"')
    $values = @('@_load', '@_item', '@_utc')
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
    throw "Invalid shape '$Shape'."
}

function Set-MggCurrentView {
    # (re)creates <Table>_Current from the table's columns as they are now
    param($Store, [string]$Table, [string]$Feed, [string]$Shape)
    $columns = Get-MggTableColumns -Store $Store -Name $Table
    if ($columns.Count -eq 0) { return $false }
    $sql = Get-MggCurrentViewSql -Table $Table -Feed $Feed -Shape $Shape -Columns $columns
    $null = Invoke-MggNonQuery -Store $Store -Sql $sql
    return $true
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
    if ($shape -ne 'sweep' -and $shape -ne 'visit') { throw "Load $LoadId belongs to feed '$feed', which is not registered." }
    if ($shape -eq 'visit' -and -not $hasItem) { throw "Feed '$feed' is a visit feed: Write-MggRows needs -ItemKey." }
    if ($null -eq $Rows) { $Rows = @() }
    $now = ConvertTo-MggUtcText (Get-MggNow $NowUtc)

    $written = Use-MggTransaction -Store $Store -Script {
        # ---- whose table is it
        $owner = @(Invoke-MggQuery -Store $Store -Sql $script:Sql.TableOwner -Parameters @{ table = $Table })
        $exists = Test-MggObject -Store $Store -Name $Table -Type 'table'
        if ($owner.Count -gt 0) {
            if ([string]$owner[0].Feed -cne $feed) { throw "Table '$($owner[0].TableName)' belongs to feed '$($owner[0].Feed)': feed '$feed' cannot write to it." }
            $name = [string]$owner[0].TableName
        } else {
            if ($exists) { throw "Table '$Table' exists but is not a landing table of any feed." }
            if (Test-MggObject -Store $Store -Name $Table -Type 'view') { throw "Invalid table name '$Table': a view has that name." }
            $name = $Table
        }

        # ---- columns: the ones the table has, then the new ones in the order they are met
        $index = [System.Collections.Generic.Dictionary[string, int]]::new([StringComparer]::OrdinalIgnoreCase)   # column -> position in $columns
        $columns = [System.Collections.Generic.List[string]]::new()                                             # insert order, canonical spelling
        $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        if ($exists) {
            foreach ($c in (Get-MggTableColumns -Store $Store -Name $name)) {
                $null = $known.Add($c)
                if ($script:SystemColumns -notcontains $c) { $index[$c] = $columns.Count; $columns.Add($c) }
            }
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
            foreach ($entry in @($row.GetEnumerator())) {      # not .Keys: a column named Keys would hide it
                $key = $entry.Key
                $column = [string]$key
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
            $converted.Add($values)
        }
        foreach ($c in @($newTypes.Keys)) { if ($null -eq $newTypes[$c]) { $newTypes[$c] = 'TEXT' } }

        # ---- shape of the table
        $changed = $false
        if (-not $exists) {
            $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggCreateTableSql -Table $name -Columns $newTypes)
            $changed = $true
        } else {
            foreach ($c in $newTypes.Keys) {
                $null = Invoke-MggNonQuery -Store $Store -Sql (Get-MggAddColumnSql -Table $name -Column $c -Type $newTypes[$c])
                $changed = $true
            }
        }
        if ($owner.Count -eq 0) {
            $null = Invoke-MggNonQuery -Store $Store -Sql $script:Sql.TableOwnerInsert -Parameters @{ feed = $feed; table = $name; now = $now }
        }
        if ($changed) { $null = Set-MggCurrentView -Store $Store -Table $name -Feed $feed -Shape $shape }

        # ---- rows
        if ($converted.Count -gt 0) {
            $cmd = $Store.Connection.CreateCommand()
            try {
                $cmd.CommandText = Get-MggInsertSql -Table $name -Columns $columns.ToArray()
                $fixed = @{ '@_load' = $LoadId; '@_item' = $(if ($hasItem) { $ItemKey } else { $null }); '@_utc' = $now }
                foreach ($k in $fixed.Keys) {
                    $p = $cmd.CreateParameter(); $p.ParameterName = $k
                    Set-MggParameterValue $p $fixed[$k]
                    $null = $cmd.Parameters.Add($p)
                }
                $slots = [object[]]::new($columns.Count)
                for ($i = 0; $i -lt $columns.Count; $i++) {
                    $p = $cmd.CreateParameter(); $p.ParameterName = '@c' + $i; $p.Value = [DBNull]::Value
                    $null = $cmd.Parameters.Add($p)
                    $slots[$i] = $p
                }
                foreach ($values in $converted) {
                    for ($i = 0; $i -lt $slots.Length; $i++) {
                        if ($values.ContainsKey($i)) { Set-MggParameterValue $slots[$i] $values[$i] } else { $slots[$i].Value = [DBNull]::Value }
                    }
                    $null = $cmd.ExecuteNonQuery()
                }
            } finally { $cmd.Dispose() }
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
        [datetime]$NowUtc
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
        error = $(if ($Error) { Limit-MggText $Error } else { $null })
    }
    # outcome -> statement and exactly the parameters it uses
    $plan = @{
        Done  = @{ sql = $script:Sql.VisitDone;  use = @('feed', 'key', 'now', 'dueCadence', 'loadId') }
        Fail  = @{ sql = $script:Sql.VisitFail;  use = @('feed', 'key', 'now', 'dueCadence', 'error') }
        Error = @{ sql = $script:Sql.VisitError; use = @('feed', 'key', 'now', 'dueCadence', 'error', 'max') }
        Retry = @{ sql = $script:Sql.VisitRetry; use = @('feed', 'key', 'now', 'dueRetry', 'error') }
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

function Merge-MggSetting {
    # The settings a collector gets: the config's collectors.<name> with the console's object laid over it, key by key (top level).
    [CmdletBinding()]
    param([System.Collections.IDictionary]$Config, [System.Collections.IDictionary]$Console)
    $m = @{}
    if ($Config)  { foreach ($e in $Config.GetEnumerator())  { $m[$e.Key] = $e.Value } }
    if ($Console) { foreach ($e in $Console.GetEnumerator()) { $m[$e.Key] = $e.Value } }
    return $m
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
            if (Set-MggCurrentView -Store $Store -Table $name -Feed $Feed -Shape ([string]$f.Shape)) { $name + '_Current' }
        }
    }
    return @($done)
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
        $sum
    }
    return [int]$total
}

function Get-MggStoreSql {
    # The fixed statements of this module, by name (for review and for checking the SQL outside PowerShell).
    return $script:Sql.Clone()
}

Export-ModuleMember -Function @(
    'Open-MggStore', 'Close-MggStore', 'Initialize-MggSchema',
    'Invoke-MggQuery', 'Invoke-MggNonQuery', 'Use-MggTransaction',
    'Register-MggFeed', 'Get-MggFeed', 'Set-MggFeed',
    'Start-MggLoad', 'Complete-MggLoad',
    'Write-MggRows',
    'Sync-MggVisitItems', 'Get-MggDueVisitItems', 'Set-MggVisitItem',
    'Update-MggCurrentView', 'Remove-MggOldLoads',
    'Get-MggMeta', 'Set-MggMeta', 'Remove-MggMeta', 'Get-MggRunRequest', 'Set-MggRunRequest', 'Remove-MggRunRequest',
    'Get-MggFeedSetting', 'Set-MggFeedSetting', 'Merge-MggSetting', 'Reset-MggVisitItems',
    'Get-MggCurrentViewSql', 'Get-MggPurgeSql', 'Get-MggStoreSql'
)
