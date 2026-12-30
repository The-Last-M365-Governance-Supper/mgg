# Mgg.StoreCommon.psm1 - the part of the store that has no SQL and no driver in it: value conversion, name rules, the text forms of identity
# and index lists, the contract column lists, the kept-result index text. Every store provider (the built-in SQLite one and any provider named in
# the config, `store.providerPath`) may import it, so that these rules exist once. The engine reaches these functions through Mgg.Store.psm1.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Constants = [ordered]@{
    NamePattern   = '^[A-Za-z][A-Za-z0-9_]{0,60}$'
    FeedPattern   = '^[a-z][a-z0-9-]*$'
    EngineTables  = [string[]]@('Meta', 'Feed', 'FeedTable', 'Host', 'Load', 'VisitItem', 'VisitKeyStage', 'PropertySetup', 'Publish', 'KeptResult', 'HttpMinute', 'Http_ConnectorMinute', 'Http_ConnectorHour', 'Http_FeedLoad', 'Http_HourOfWeek', 'Http_ThrottleEvent', 'Http_Headroom', 'Feed_Freshness', 'Visit_Freshness', 'Publish_Freshness', 'Mgg_KeptResult', 'Mgg_PackFreshness', 'Mgg_PackFreshnessKept', 'Mgg_PackFeed', 'Mgg_ViewFeed', 'Mgg_FeedWord', 'Mgg_RuleFeed', 'Mgg_RuleState', 'Mgg_RuleStateKept', 'Mgg_ViewBasis', 'Mgg_ViewFeedState', 'Mgg_Action', 'Mgg_Ownership', 'Mgg_ObjectEntity', 'Mgg_Contract', 'Mgg_RuleTitle', 'Finding', 'FindingStage', 'FindingOff', 'FindingPack', 'FindingRun', 'Mgg_FindingSetting', 'Mgg_FindingSource', 'Mgg_FindingSourcePack', 'Mgg_RuleMode', 'Mgg_FindingPackAsOf', 'Mgg_ExceptionRow', 'Mgg_ExceptionActive', 'Mgg_ExceptionMatch', 'Mgg_ExceptionState', 'Mgg_FindingState', 'Mgg_FindingGuard', 'Mgg_FindingTrend', 'Mgg_FindingFixTime')
    SystemColumns = [string[]]@('_RowId', '_LoadId', '_ItemKey', '_CollectedUtc', '_Removed')      # _Removed exists on delta tables only
}
$script:NamePattern  = $script:Constants.NamePattern
$script:EngineTables = $script:Constants.EngineTables

function Get-MggStoreConstant {
    # The constants every provider shares: NamePattern, FeedPattern, EngineTables, SystemColumns (a copy).
    [CmdletBinding()]
    param()
    $o = [ordered]@{}
    foreach ($k in $script:Constants.Keys) { $o[$k] = $script:Constants[$k] }
    $o
}

# The three contracts (docs\reports.md, "Joining the home page"): the column lists, here, so that the union text, the empty text in schema.sql
# and the check of a pack's view all come from one place.
$script:Contracts = [ordered]@{
    Action    = @{ View = 'Mgg_Action';    Suffix = '_Action';    Columns = @('Pack', 'Rule', 'Priority', 'ObjectType', 'ObjectKey', 'ObjectName', 'Detail', 'WhatToDo')
                   Types = @('TEXT', 'TEXT', 'INTEGER', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT') }
    Ownership = @{ View = 'Mgg_Ownership'; Suffix = '_Ownership'; Columns = @('Pack', 'ObjectType', 'ObjectKey', 'ObjectName', 'PersonKey', 'PersonName', 'PersonState', 'OwnerCount', 'IsSoleOwner')
                   Types = @('TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'INTEGER', 'INTEGER') }
    ObjectEntity = @{ View = 'Mgg_ObjectEntity'; Suffix = '_ObjectEntity'; Columns = @('Pack', 'ObjectType', 'ObjectKey', 'ObjectName', 'Entity', 'EntityGroup', 'Confidence', 'Source', 'Detail')
                   Types = @('TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT', 'TEXT') }
}
function Get-MggHostName {
    # The name this machine is registered and stamped under: the environment variable MGG_HOST_NAME when set (the demo builder sets it before its first write, so a demo store never
    # holds the real machine name, not even in a page that was later rewritten), else [Environment]::MachineName.
    $o = [Environment]::GetEnvironmentVariable('MGG_HOST_NAME')
    if ($o -and $o.Trim() -and $o.Length -le 63) { return $o.Trim() }
    [Environment]::MachineName
}

function ConvertTo-MggUtcText {
    # [datetime] -> yyyy-MM-ddTHH:mm:ssZ (milliseconds only when -KeepFraction and there are any). The Kind of the date decides, explicitly:
    #   Utc          stays as it is
    #   Local        is converted to UTC with the time zone of this machine (the instant is kept)
    #   Unspecified  is read as UTC (-UnspecifiedAs Utc, the default: what the engine's own timestamps and every JSON date of a service are) or, with -UnspecifiedAs Local, as local time.
    #                A source that returns dates of unknown kind must say which it is: the exo collectors declare it in their header (`sourceTime: utc`) and Write-MggRow refuses the rest.
    # A DateTimeOffset is its instant.
    param($Value, [switch]$KeepFraction, [ValidateSet('Utc', 'Local')][string]$UnspecifiedAs = 'Utc')
    if ($Value -is [DateTimeOffset]) { $d = $Value.UtcDateTime }
    else {
        $d = [datetime]$Value
        switch ($d.Kind) {
            'Utc'   { }
            'Local' { $d = $d.ToUniversalTime() }
            default { $d = $(if ($UnspecifiedAs -eq 'Local') { [datetime]::SpecifyKind($d, [DateTimeKind]::Local).ToUniversalTime() } else { [datetime]::SpecifyKind($d, [DateTimeKind]::Utc) }) }
        }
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

function Assert-MggName {
    param([string]$Name, [string]$What)
    if ($Name -cnotmatch $script:NamePattern) { throw "Invalid $What name '$Name': must match $($script:NamePattern)" }
}

function ConvertTo-MggIdentityText {
    # table -> columns  =>  'Table(col, col), Table2(col)'. Every table must appear once, no other table may appear.
    param([string[]]$Tables, [System.Collections.IDictionary]$Identity)
    $parts = [System.Collections.Generic.List[string]]::new()
    $named = @($Identity.Keys | ForEach-Object { [string]$_ })
    foreach ($n in $named) { if (@($Tables | Where-Object { $_ -ieq $n }).Count -eq 0) { throw "Identity names table '$n', which the feed does not declare." } }
    foreach ($t in $Tables) {
        $key = @($named | Where-Object { $_ -ieq $t })
        if ($key.Count -ne 1) { throw "Identity must name table '$t' exactly once." }
        $cols = @($Identity[$key[0]] | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($cols.Count -eq 0) { throw "Identity of table '$t' names no column." }
        foreach ($c in $cols) { Assert-MggName $c 'identity column' }
        if (@($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { throw "Identity of table '$t' lists a column twice." }
        $parts.Add("$t($($cols -join ', '))")
    }
    return ($parts -join ', ')
}

function ConvertFrom-MggIdentityText {
    # 'Table(col, col), Table2(col)'  =>  @{ Table = string[]; ... } (names matched case-insensitively). $null or empty text: an empty map.
    param([string]$Text)
    $map = @{}
    if ([string]::IsNullOrWhiteSpace($Text)) { return $map }
    foreach ($m in [regex]::Matches($Text, '([A-Za-z][A-Za-z0-9_]*)\s*\(([^)]*)\)')) {
        $map[$m.Groups[1].Value] = [string[]]@($m.Groups[2].Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }
    return $map
}

function Limit-MggText {
    param([string]$Text, [int]$Max = 2000)
    if ($Text.Length -gt $Max) { return $Text.Substring(0, $Max) }
    return $Text
}

function Assert-MggLandingName {
    param([string]$Table)
    Assert-MggName $Table 'table'
    if ($script:EngineTables -contains $Table) { throw "Invalid table name '$Table': it is an engine table." }
    if ($Table -match '_Current$') { throw "Invalid table name '$Table': the ending _Current is kept for views." }
}

function Get-MggPlaceholderKey {
    # Pure. The Meta key that marks a landing table as an empty placeholder made by Initialize-MggLandingTable.
    param([string]$Table)
    return 'LandingPlaceholder:' + $Table.ToLowerInvariant()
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

function ConvertFrom-MggIndexText {
    # 'Table(col), Table(col, col), Table2(col)'  =>  @{ Table; Columns = string[] } on the pipeline, in the order written (wrap in @( )). $null or
    # empty text: nothing. Throws on text that does not have this form (the text comes from a collector header or the config, both checked here).
    param([string]$Text)
    $list = [System.Collections.Generic.List[object]]::new()
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $item = '\s*([A-Za-z][A-Za-z0-9_]*)\s*\(([^()]*)\)\s*'
    if ($Text -notmatch "^$item(,$item)*$") { throw "Indexes must look like 'Table(col), Table(col, col), Table2(col)': $Text" }
    foreach ($m in [regex]::Matches($Text, $item)) {
        $list.Add(@{ Table = $m.Groups[1].Value; Columns = [string[]]@($m.Groups[2].Value -split ',' | ForEach-Object { $_.Trim() }) })
    }
    return $list.ToArray()
}

function ConvertTo-MggIndexText {
    # The Indexes of a feed as stored in Feed.Indexes. Every index must name a table of the feed; 1 to 3 columns, no column twice, no index twice,
    # at most 4 per table (each one is storage and a little time on every load).
    param([string[]]$Tables, [object[]]$Indexes)
    $parts = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $perTable = @{}
    foreach ($ix in $Indexes) {
        $t = [string]$ix.Table
        $named = @($Tables | Where-Object { $_ -ieq $t })
        if ($named.Count -eq 0) { throw "Index names table '$t', which the feed does not declare." }
        $t = $named[0]
        $cols = @($ix.Columns | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
        if ($cols.Count -eq 0) { throw "An index of table '$t' names no column." }
        if ($cols.Count -gt 3) { throw "An index of table '$t' has more than 3 columns." }
        foreach ($c in $cols) { Assert-MggName $c 'index column' }
        if (@($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { throw "An index of table '$t' lists a column twice." }
        $text = "$t($($cols -join ', '))"
        if (-not $seen.Add($text)) { continue }                                 # the same index from the header and from the config: once
        $perTable[$t] = 1 + [int]$perTable[$t]
        if ($perTable[$t] -gt 4) { throw "More than 4 indexes on table '$t'." }
        $parts.Add($text)
    }
    return ($parts -join ', ')
}

function Assert-MggSafeName {
    # a name that goes into a statement between quotes or brackets (from the store's own catalogue or an already checked config value)
    param([string]$Name, [string]$What)
    if ([string]::IsNullOrEmpty($Name) -or $Name -match '[\[\]"\x00]') { throw "Invalid $What '$Name'." }
}

function Assert-MggIdentifier {
    param([string]$Name, [string]$What)
    if ($Name -cnotmatch $script:NamePattern) { throw "Invalid $What '$Name': must match $($script:NamePattern)" }
}

function Get-MggKeptStamp {
    # yyyy-MM-ddTHH:mm:ss.fffZ, always with milliseconds: two stamps compare as text
    param($NowUtc)
    (Get-MggNow $NowUtc).ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", [Globalization.CultureInfo]::InvariantCulture)
}

function ConvertFrom-MggKeptIndexText {
    # '(ColA, ColB); (ColC NOCASE)'  =>  @{ Columns = string[]; NoCase = bool[] } per index, in the order written (wrap in @( )). Empty text: nothing.
    # 1 to 4 columns per index, a column once per index, at most 4 indexes, a column may be followed by NOCASE (compared without regard to case).
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $item = '\(\s*([^()]*?)\s*\)'
    if ($Text -notmatch "^\s*$item(\s*;\s*$item)*\s*;?\s*$") { throw "Indexes must look like '(ColA, ColB); (ColC)': $Text" }
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($m in [regex]::Matches($Text, $item)) {
        $cols = [System.Collections.Generic.List[string]]::new(); $nc = [System.Collections.Generic.List[bool]]::new()
        foreach ($part in @($m.Groups[1].Value -split ',')) {
            if ($part.Trim() -cnotmatch '^([A-Za-z_][A-Za-z0-9_]{0,60})(\s+(?i:NOCASE))?$') { throw "Index column '$($part.Trim())' is not a column name (a name, optionally followed by NOCASE): $Text" }
            $cols.Add($Matches[1]); $nc.Add([bool]$Matches[2])
        }
        if ($cols.Count -lt 1 -or $cols.Count -gt 4) { throw "An index must have 1 to 4 columns: $Text" }
        if (@($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { throw "An index lists a column twice: $Text" }
        $list.Add([pscustomobject]@{ Columns = $cols.ToArray(); NoCase = $nc.ToArray() })
    }
    if ($list.Count -gt 4) { throw "At most 4 indexes on a kept table: $Text" }
    $list.ToArray()
}

function ConvertTo-MggKeptIndexText {
    param([object[]]$Indexes)
    (@($Indexes | ForEach-Object {
        $ix = $_; $parts = for ($i = 0; $i -lt $ix.Columns.Count; $i++) { $ix.Columns[$i] + $(if ($ix.NoCase[$i]) { ' NOCASE' } else { '' }) }
        '(' + ($parts -join ', ') + ')'
    }) -join '; ')
}

function Assert-MggKeptName {
    param([string]$Name)
    if ($Name -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,50}$' -or $Name -match '__') { throw "Invalid kept view name '$Name': letters, digits and single underscores, at most 51 characters." }
}

function Get-MggContract {
    # The contracts: @{ Action = @{ View; Suffix; Columns; Types }; Ownership = ...; ObjectEntity = ... } (a copy).
    [CmdletBinding()]
    param()
    $o = [ordered]@{}
    foreach ($k in $script:Contracts.Keys) { $c = $script:Contracts[$k]; $o[$k] = @{ View = $c.View; Suffix = $c.Suffix; Columns = [string[]]@($c.Columns); Types = [string[]]@($c.Types) } }
    $o
}

Export-ModuleMember -Function @('Get-MggHostName', 'Get-MggStoreConstant', 'ConvertTo-MggUtcText', 'Get-MggNow', 'ConvertTo-MggDbValue', 'Get-MggColumnType', 'Assert-MggName', 'Limit-MggText', 'ConvertTo-MggIdentityText', 'ConvertFrom-MggIdentityText', 'Assert-MggLandingName', 'ConvertFrom-MggIndexText', 'ConvertTo-MggIndexText', 'Merge-MggSetting', 'Get-MggPlaceholderKey', 'Assert-MggSafeName', 'Assert-MggIdentifier', 'Get-MggKeptStamp', 'ConvertFrom-MggKeptIndexText', 'ConvertTo-MggKeptIndexText', 'Assert-MggKeptName', 'Get-MggContract')
