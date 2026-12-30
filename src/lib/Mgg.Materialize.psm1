# Mgg.Materialize.psm1 - setup tables and generated pivot views.
# Get-MggPivotSql is pure text generation. Import-MggSetup and Update-MggPivotView use the store (Mgg.Store.psm1).
# Dimension rules (Read-MggDimensionRules, Get-MggDimensionViewSql, Update-MggDimensionViews) live here too: setup data turned into generated views.
Set-StrictMode -Off
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking
$ErrorActionPreference = 'Stop'

$script:NamePattern = '^[A-Za-z][A-Za-z0-9_]{0,60}$'

function Use-MggStoreModule {
    # the store functions (and every SQL statement) come from Mgg.Store.psm1; load it when the caller has not
    if (-not (Get-Command -Name Open-MggStore -ErrorAction SilentlyContinue)) {
        Import-Module (Join-Path $PSScriptRoot 'Mgg.Store.psm1')
    }
}

function Import-MggSetup {
    # CSV columns SetupName,Source,PropertyKey,OutputName; upsert on (Source, PropertyKey). Enabled of an existing row is kept. Rows of the file's (SetupName, Source) pairs that are no longer in the file are deleted. Returns the rows imported.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Path)
    Use-MggStoreModule
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Setup file not found: $Path" }
    $rows = @(Import-Csv -LiteralPath $Path -Encoding utf8)
    if ($rows.Count -eq 0) { return 0 }
    $have = @($rows[0].psobject.Properties | ForEach-Object { $_.Name })
    foreach ($need in @('SetupName', 'Source', 'PropertyKey', 'OutputName')) {
        if ($have -notcontains $need) { throw "Setup file $Path has no column '$need' (expected SetupName,Source,PropertyKey,OutputName)." }
    }
    $clean = [System.Collections.Generic.List[hashtable]]::new()
    $line = 1
    foreach ($r in $rows) {
        $line++
        $p = @{
            setupName   = ([string]$r.SetupName).Trim()
            source      = ([string]$r.Source).Trim()
            propertyKey = ([string]$r.PropertyKey).Trim()
            outputName  = ([string]$r.OutputName).Trim()
        }
        if (-not ($p.setupName -or $p.source -or $p.propertyKey -or $p.outputName)) { continue }      # empty line
        if (-not $p.setupName -or -not $p.source -or -not $p.propertyKey) { throw "Setup file $Path, line $line`: SetupName, Source and PropertyKey are required." }
        if ($p.outputName -cnotmatch $script:NamePattern) { throw "Setup file $Path, line $line`: OutputName '$($p.outputName)' must match $($script:NamePattern)" }
        $clean.Add($p)
    }
    # The file is the whole truth for every (SetupName, Source) it names: a line taken out of the file is a row taken
    # out of the table. A SetupName therefore belongs to one file.
    Sync-MggSetupRows -Store $Store -Rows $clean.ToArray()
    return $clean.Count
}

function Import-MggSetupTable {
    # A customer file as a table: <Name>.csv becomes Setup_<Name>, every column TEXT, column names taken from the header line.
    # The file is the whole truth: the table is dropped and filled again, in one transaction, when the file's content has changed
    # (hash kept in Meta); an unchanged file costs one read. Empty cells are NULL. Returns Table, Rows, Columns, Result (loaded | unchanged).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Path, [int]$MaxColumns = 200)
    Use-MggStoreModule
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Setup table file not found: $Path" }
    $name = [IO.Path]::GetFileNameWithoutExtension($Path)
    if ($name -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,50}$') { throw "Setup table file $Path`: the file name (without .csv) must match ^[A-Za-z][A-Za-z0-9_]{0,50}$, it becomes the table name Setup_<name>." }
    $table = "Setup_$name"
    $bytes = [IO.File]::ReadAllBytes($Path)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '') } finally { $sha.Dispose() }
    $metaKey = "SetupTable:$name"
    $exists = Test-MggObject -Store $Store -Name $table -Type 'any'
    if ($exists -and (Get-MggMeta -Store $Store -Key $metaKey) -eq $hash) {
        return [pscustomobject]@{ Table = $table; Rows = (Get-MggRowCount -Store $Store -Table $table); Columns = @(); Result = 'unchanged' }
    }
    $text = [Text.UTF8Encoding]::new($false).GetString($bytes).TrimStart([char]0xFEFF)
    $lines = $text -split "\r?\n"
    $first = @($lines | Where-Object { $_.Trim() } | Select-Object -First 1)
    if ($first.Count -eq 0) { throw "Setup table file $Path is empty: a header line is required." }
    $probe = @($first[0] | ConvertFrom-Csv -Header (1..($MaxColumns + 1) | ForEach-Object { "c$_" }))[0]
    $columns = @(foreach ($p in $probe.psobject.Properties) { if ($null -ne $p.Value) { ([string]$p.Value).Trim() } })
    if ($columns.Count -gt $MaxColumns) { throw "Setup table file $Path has more than $MaxColumns columns." }
    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($c in $columns) {
        if (-not $c) { throw "Setup table file $Path`: a column in the header line has no name." }
        if ($c -match '[\[\]"\x00-\x1F]' -or $c.Length -gt 100) { throw "Setup table file $Path`: column name '$c' is not usable (no [ ] or quotes, at most 100 characters)." }
        if (-not $seen.Add($c)) { throw "Setup table file $Path`: column '$c' is in the header line twice." }
    }
    $rows = @(Import-Csv -LiteralPath $Path -Encoding utf8)
    if ($name -ceq 'Exception') { Assert-MggExceptionRows -Path $Path -Rows $rows -Columns $columns -OpenEnded ([int](Get-MggFindingSetting -Store $Store).ExceptionMayBeOpenEnded -eq 1) }      # the exception list: complete rows only (docs\reports.md)
    $written = New-MggSetupTable -Store $Store -Table $table -Columns $columns -Rows $rows -MetaKey $metaKey -MetaValue $hash
    [pscustomobject]@{ Table = $table; Rows = $written; Columns = $columns; Result = 'loaded' }
}

function Get-MggPivotSql {
    # Pure: no store. Returns "DROP VIEW IF EXISTS ...; CREATE VIEW ..." - one row per key columns, one column per setup row.
    # The text is built by the store module (Get-MggPivotViewSql): all SQL lives there.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ViewName,
        [Parameter(Mandatory)][string]$SourceTable,
        [Parameter(Mandatory)][string[]]$KeyColumns,
        [Parameter(Mandatory)][string]$NameColumn,
        [Parameter(Mandatory)][string]$ValueColumn,
        [AllowNull()][AllowEmptyCollection()][object[]]$Setup
    )
    Use-MggStoreModule
    Get-MggPivotViewSql @PSBoundParameters
}

function Update-MggPivotView {
    # Reads the enabled setup rows of -SetupSource and (re)creates the view. Returns $true, or $false when the source (or one of its columns) is not there yet.
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Store,
        [Parameter(Mandatory)][string]$ViewName,
        [Parameter(Mandatory)][string]$SourceTable,
        [Parameter(Mandatory)][string[]]$KeyColumns,
        [Parameter(Mandatory)][string]$NameColumn,
        [Parameter(Mandatory)][string]$ValueColumn,
        [Parameter(Mandatory)][string]$SetupSource
    )
    Use-MggStoreModule
    $setup = @(Get-MggSetupRow -Store $Store -Source $SetupSource -EnabledOnly)
    $null = Get-MggPivotViewSql -ViewName $ViewName -SourceTable $SourceTable -KeyColumns $KeyColumns -NameColumn $NameColumn -ValueColumn $ValueColumn -Setup $setup      # checks every name before anything is read
    if (-not (Test-MggObject -Store $Store -Name $SourceTable -Type 'any')) { return $false }
    $columns = @(Get-MggTableColumns -Store $Store -Name $SourceTable)
    foreach ($c in @($KeyColumns) + @($NameColumn, $ValueColumn)) {
        if (-not ($columns | Where-Object { $_ -ieq $c })) { return $false }
    }
    Set-MggPivotView -Store $Store -ViewName $ViewName -SourceTable $SourceTable -KeyColumns $KeyColumns -NameColumn $NameColumn -ValueColumn $ValueColumn -Setup $setup
    return $true
}

# ---------------------------------------------------------------- dimension rules (DESIGN.md section 7a)
# What "entity", "division" or "country" means, and which column says it, is different for every customer, so the engine has no notion of
# any of them. The customer names its own dimensions in a rules file; the file is checked, stored in setup tables and turned into one view
# per object with one column (plus one "which rule matched" column) per dimension.

$script:DimViewSuffix   = '_Dim'
$script:DimTopKeys      = @('objects', 'lookups')
$script:DimObjectKeys   = @('name', 'table', 'dimensions')
$script:DimDimKeys      = @('name', 'default', 'rules')
$script:DimRuleKeys     = @('column', 'like', 'equals', 'lookup', 'asIs', 'value')
$script:DimEntryKeys    = @('key', 'value')
$script:DimDefaultText  = 'Unassigned'

function Read-MggDimensionRules {
    # Reads and checks the rules file. Pure (no store). Throws one clear message at the first problem; builds nothing from a name that is not
    # a plain identifier. Returns
    #   @{ Objects = @(@{ Name; Table; ViewName; Dimensions = @(@{ Name; Position; HasDefault; Default; Rules = @(@{ Position; Column; Kind; Argument; Value }) }) })
    #      Lookups = @(@{ Name; Entries = @(@{ Key; Value }) }) }
    # Kind is like | equals | lookup | asIs (Argument = the pattern, the value or the lookup name). Position is the 1-based place in the
    # file's list, and stays the number in <Name>Rule even when an earlier rule is skipped.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $file = Split-Path -Leaf $Path
    function Fail([string]$Where, [string]$Message) { throw "Dimension rules file $file, ${Where}: $Message" }
    function Test-Keys($Table, [string[]]$Allowed, [string]$Where) {
        foreach ($k in @($Table.Keys)) { if ($Allowed -inotcontains [string]$k) { Fail $Where "unknown key '$k' (allowed: $($Allowed -join ', '))" } }
    }
    function Get-Text($Table, [string]$Key, [string]$Where, [bool]$Required) {
        if (-not $Table.Contains($Key) -or $null -eq $Table[$Key]) {
            if ($Required) { Fail $Where "'$Key' is required" }
            return $null
        }
        $v = $Table[$Key]
        if ($v -isnot [string]) { Fail $Where "'$Key' must be text (put it in quotes)" }
        if ($v.Trim() -eq '') { Fail $Where "'$Key' must not be empty" }
        if ($v.IndexOf([char]0) -ge 0) { Fail $Where "'$Key' holds a NUL character" }
        $v
    }
    function Test-Ident([string]$Value, [string]$What, [string]$Where) {
        if ($Value -cnotmatch $script:NamePattern) { Fail $Where "$What '$Value' is not a plain name (letters, digits and _, starting with a letter, at most 61 characters)" }
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Dimension rules file not found: $Path" }
    try { $doc = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path).ProviderPath) | ConvertFrom-Json -AsHashtable -Depth 20 }
    catch { throw "Dimension rules file $file is not valid JSON: $($_.Exception.Message)" }
    if ($doc -isnot [System.Collections.IDictionary]) { Fail 'top level' 'must be a JSON object with "objects" (and optionally "lookups")' }
    Test-Keys $doc $script:DimTopKeys 'top level'
    if (-not $doc.Contains('objects') -or $doc['objects'] -isnot [System.Collections.IList]) { Fail 'top level' '"objects" must be a list' }

    # lookups first: a rule may only name a list that exists
    $lookups = [System.Collections.Generic.List[hashtable]]::new()
    $lookupNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    if ($doc.Contains('lookups') -and $null -ne $doc['lookups']) {
        if ($doc['lookups'] -isnot [System.Collections.IDictionary]) { Fail 'top level' '"lookups" must be an object: one named list per key' }
        foreach ($ln in @($doc['lookups'].Keys)) {
            $lw = "lookups.$ln"
            Test-Ident ([string]$ln) 'lookup name' $lw
            if (-not $lookupNames.Add([string]$ln)) { Fail $lw 'the name is used twice (case does not matter)' }
            if ($doc['lookups'][$ln] -isnot [System.Collections.IList]) { Fail $lw 'must be a list of { "key", "value" }' }
            $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            $entries = [System.Collections.Generic.List[hashtable]]::new()
            $ei = 0
            foreach ($e in @($doc['lookups'][$ln])) {
                $ei++
                $ew = "$lw[$ei]"
                if ($e -isnot [System.Collections.IDictionary]) { Fail $ew 'must be an object with key and value' }
                Test-Keys $e $script:DimEntryKeys $ew
                $k = Get-Text $e 'key' $ew $true
                $v = Get-Text $e 'value' $ew $true
                if (-not $seen.Add($k)) { Fail $ew "the key '$k' is listed twice (case does not matter)" }
                $entries.Add(@{ Key = $k; Value = $v })
            }
            $lookups.Add(@{ Name = [string]$ln; Entries = $entries.ToArray() })
        }
    }

    $objects = [System.Collections.Generic.List[hashtable]]::new()
    $names = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $views = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $oi = 0
    foreach ($o in @($doc['objects'])) {
        $oi++
        $ow = "objects[$oi]"
        if ($o -isnot [System.Collections.IDictionary]) { Fail $ow 'must be an object with name, table and dimensions' }
        Test-Keys $o $script:DimObjectKeys $ow
        $oname = Get-Text $o 'name' $ow $true
        Test-Ident $oname 'name' $ow
        $ow = "objects[$oi] ($oname)"
        if (-not $names.Add($oname)) { Fail $ow 'the name is used twice' }
        $table = Get-Text $o 'table' $ow $true
        Test-Ident $table 'table' $ow
        if ($table -imatch '_Current$') { Fail $ow "table '$table' is the landing table, not its _Current view" }
        $view = $table + $script:DimViewSuffix
        Test-Ident $view 'view name' $ow
        if (-not $views.Add($view)) { Fail $ow "table '$table' is used by another object (both would make the view '$view')" }
        if (-not $o.Contains('dimensions') -or $o['dimensions'] -isnot [System.Collections.IList] -or @($o['dimensions']).Count -eq 0) { Fail $ow '"dimensions" must be a list with at least one dimension' }

        $dims = [System.Collections.Generic.List[hashtable]]::new()
        $columns = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)   # every column the view adds
        $di = 0
        foreach ($d in @($o['dimensions'])) {
            $di++
            $dw = "$ow, dimensions[$di]"
            if ($d -isnot [System.Collections.IDictionary]) { Fail $dw 'must be an object with name and rules' }
            Test-Keys $d $script:DimDimKeys $dw
            $dname = Get-Text $d 'name' $dw $true
            Test-Ident $dname 'name' $dw
            Test-Ident ($dname + 'Rule') "name (the column '${dname}Rule' it adds)" $dw
            $dw = "$ow, dimension $dname"
            foreach ($c in $dname, ($dname + 'Rule')) { if (-not $columns.Add($c)) { Fail $dw "the column '$c' is already made by another dimension of this object" } }
            $hasDefault = $true; $default = $script:DimDefaultText
            if ($d.Contains('default')) {
                if ($null -eq $d['default']) { $hasDefault = $false; $default = $null }          # an explicit null: the value stays NULL
                else { $default = Get-Text $d 'default' $dw $true }
            }
            if (-not $d.Contains('rules') -or $d['rules'] -isnot [System.Collections.IList] -or @($d['rules']).Count -eq 0) { Fail $dw '"rules" must be a list with at least one rule' }
            $rules = [System.Collections.Generic.List[hashtable]]::new()
            $ri = 0
            foreach ($r in @($d['rules'])) {
                $ri++
                $rw = "$dw, rules[$ri]"
                if ($r -isnot [System.Collections.IDictionary]) { Fail $rw 'must be an object' }
                Test-Keys $r $script:DimRuleKeys $rw
                $col = Get-Text $r 'column' $rw $true
                Test-Ident $col 'column' $rw
                $kinds = @(foreach ($k in 'like', 'equals', 'lookup', 'asIs') { if ($r.Contains($k)) { $k } })
                if ($kinds.Count -ne 1) { Fail $rw "exactly one of like, equals, lookup, asIs is needed (found $(if ($kinds.Count) { $kinds -join ', ' } else { 'none' }))" }
                $kind = $kinds[0]
                $arg = $null; $value = $null
                switch ($kind) {
                    { $_ -in 'like', 'equals' } {
                        $arg = Get-Text $r $kind $rw $true
                        $value = Get-Text $r 'value' $rw $true
                    }
                    'lookup' {
                        $arg = Get-Text $r 'lookup' $rw $true
                        if (-not $lookupNames.Contains($arg)) { Fail $rw "the lookup '$arg' is not defined under \"lookups\"" }
                        if ($r.Contains('value')) { Fail $rw "'value' does not go with lookup (it comes from the list)" }
                    }
                    'asIs' {
                        if ($r['asIs'] -isnot [bool] -or -not $r['asIs']) { Fail $rw "'asIs' must be true (leave the key out otherwise)" }
                        if ($r.Contains('value')) { Fail $rw "'value' does not go with asIs (the column value is the result)" }
                    }
                }
                $rules.Add(@{ Position = $ri; Column = $col; Kind = $kind; Argument = $arg; Value = $value })
            }
            $dims.Add(@{ Name = $dname; Position = $di; HasDefault = $hasDefault; Default = $default; Rules = $rules.ToArray() })
        }
        $objects.Add(@{ Name = $oname; Table = $table; ViewName = $view; Dimensions = $dims.ToArray() })
    }
    @{ Objects = $objects.ToArray(); Lookups = $lookups.ToArray() }
}

function Get-MggDimensionViewSql {
    # Pure: no store. -Columns = the columns the object's <Table>_Current view has now. Returns @{ Sql; Built; Skipped } where Skipped lists what
    # was left out because the table does not have it (@{ Dimension; Rule = <position or $null for the whole dimension>; Column; Reason }).
    # The text is built by the store module (Get-MggDimViewSql): all SQL lives there.
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Object, [AllowEmptyCollection()][string[]]$Columns = @())
    Use-MggStoreModule
    Get-MggDimViewSql @PSBoundParameters
}

function Update-MggDimensionViews {
    # Loads the rules file into DimObject / DimDimension / DimRule / DimLookup (full replace) and (re)creates <Table>_Dim for each object, all in
    # one transaction: a failure leaves the previous rules and views as they were. A missing file = the feature is off: returns $null and
    # creates nothing. An invalid file throws before anything is touched.
    # Returns @{ Views = @(@{ Object; Table; View; Dimensions; Built }); Warnings = @(@{ Object; Dimension; Rule; Column; Reason }); Dropped = @(<view names>) }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Path)
    Use-MggStoreModule
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $rules = Read-MggDimensionRules -Path $Path
    $views = [System.Collections.Generic.List[hashtable]]::new()
    $warnings = [System.Collections.Generic.List[hashtable]]::new()
    $dropped = [System.Collections.Generic.List[string]]::new()
    Use-MggTransaction -Store $Store -Script {
        $old = @(Set-MggDimensionRules -Store $Store -Rules $rules)
        $keep = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($o in $rules.Objects) {
            $null = $keep.Add($o.ViewName)
            $current = $o.Table + '_Current'
            if (-not (Test-MggObject -Store $Store -Name $current -Type 'any')) {
                # no landing table yet: no view, and one that an earlier pass made would now fail when read
                Remove-MggView -Store $Store -Name $o.ViewName
                $warnings.Add(@{ Object = $o.Name; Dimension = $null; Rule = $null; Column = $null; Reason = "table $($o.Table) does not exist yet: no view" })
                continue
            }
            $columns = @(Get-MggTableColumns -Store $Store -Name $current)
            $made = Set-MggDimensionView -Store $Store -Object $o -Columns $columns
            foreach ($s in $made.Skipped) {
                $warnings.Add(@{ Object = $o.Name; Dimension = $s.Dimension; Rule = $s.Rule; Column = $s.Column; Reason = $s.Reason })
            }
            $views.Add(@{ Object = $o.Name; Table = $o.Table; View = $o.ViewName; Dimensions = $o.Dimensions.Count; Built = $made.Built })
        }
        # views of objects that are no longer in the file (the names come from our own table, still checked before they go into SQL)
        foreach ($p in $old) {
            $vn = [string]$p.ViewName
            if ($keep.Contains($vn) -or $vn -cnotmatch $script:NamePattern) { continue }
            Remove-MggView -Store $Store -Name $vn
            $dropped.Add($vn)
        }
    }
    @{ Views = $views.ToArray(); Warnings = $warnings.ToArray(); Dropped = $dropped.ToArray() }
}

# ---------------------------------------------------------------- kept results (docs\reports.md, "Kept results")
# A report pack names the views it wants kept as tables in kept.txt. The installer makes them; this refreshes them. The SQL lives in Mgg.Store.psm1.

function Read-MggKeptFile {
    # Pure (no store). kept.txt: one line per kept view, in build order: '<ViewName>: (ColA, ColB); (ColC)'. The colon and the indexes are optional;
    # '#' starts a comment. Returns @{ Name; IndexText } per line. Throws one clear message at the first bad line.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $out = [System.Collections.Generic.List[object]]::new()
    $ln = 0
    foreach ($line in ([IO.File]::ReadAllText($Path) -split "\r?\n")) {
        $ln++; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
        if ($t -cnotmatch '^([A-Za-z][A-Za-z0-9_]*)\s*(?::\s*(.*))?$') { throw "${Path}: line $ln is not '<ViewName>: (ColA, ColB); (ColC)'" }
        $name = $Matches[1]; $rest = [string]$Matches[2]
        if ($name.Length -gt 51 -or $name -match '__') { throw "${Path}: line $ln - '$name' is not a usable view name (at most 51 characters, no double underscore)" }
        if (@($out | Where-Object { $_.Name -ieq $name }).Count -gt 0) { throw "${Path}: line $ln - view $name is listed twice" }
        try { $null = @(ConvertFrom-MggKeptIndexText $rest) } catch { throw "${Path}: line $ln - $($_.Exception.Message)" }
        $out.Add([pscustomobject]@{ Name = $name; IndexText = $rest.Trim().TrimEnd(';').Trim() })
    }
    $out.ToArray()
}

function Update-MggKeptResults {
    # Rebuilds the kept tables that are stale (Mgg_KeptResult.Stale = 1), in report and build order. -Force: those named by -Report / -Name (or all), stale or not.
    # A table is built aside and swapped in (Invoke-MggKeptBuild, Invoke-MggKeptSwap): readers never see it missing or half filled. A failure is recorded
    # on the table's row and logged, the old rows stay, the later tables of the same report are not built from a table that failed, and the error is
    # not retried for -RetryMinutes (a build that fails after 80 seconds must not run again at the next pass). -MinAgeMinutes: a table built less than
    # that long ago waits (0 = no wait). -Log { param($Level, $Data) }. Returns one object per table looked at: Name, Report, Result (built | current |
    # waiting | failed | skipped), Rows, Seconds, Error. Never throws for a build.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string]$Report, [string]$Name, [switch]$Force, [int]$MinAgeMinutes = 0, [int]$RetryMinutes = 15, [scriptblock]$Log, $NowUtc)
    Use-MggStoreModule
    $now = if ($null -ne $NowUtc) { [datetime]$NowUtc } else { [datetime]::UtcNow }
    $failed = @{}
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $rows = @(Get-MggKeptResult -Store $Store -Report $Report -Name $Name)
    # A kept table an older version made can lack a column the new definition has. A table built earlier in this pass that reads it would fail ("no such column") and, because the
    # old table stays, so would every repeat. So before anything is built, each table that is to be built and whose columns are not those of its definition becomes the view over
    # its definition again (Initialize-MggKeptView -ReplaceStale); the build in order then puts the tables back, and the definitions, not stale tables, are what is read.
    foreach ($k in $rows) {
        if (-not ($Force -or [int]$k.Stale -eq 1)) { continue }
        try { if (Initialize-MggKeptView -Store $Store -Name ([string]$k.Name) -ReplaceStale) { if ($Log) { & $Log 'INFO' ([ordered]@{ report = [string]$k.Report; table = [string]$k.Name; result = 'the table of an earlier version has other columns than its definition: replaced by the definition until it is built' }) } } } catch { }
    }
    foreach ($k in $rows) {
        $o = [pscustomobject]@{ Name = [string]$k.Name; Report = [string]$k.Report; Result = 'current'; Rows = $k.RowCount; Seconds = $k.Seconds; Error = $null }
        if ($failed.ContainsKey($o.Report)) { $o.Result = 'skipped'; $o.Error = "$($failed[$o.Report]) failed first"; $o; continue }
        if (-not $Force) {
            if ([int]$k.Stale -ne 1) { $o; continue }
            $built = if ($k.BuiltUtc) { [datetime]::Parse([string]$k.BuiltUtc, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal) } else { $null }
            $errAt = if ($k.ErrorUtc) { [datetime]::Parse([string]$k.ErrorUtc, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal) } else { $null }
            if ($built -and $MinAgeMinutes -gt 0 -and ($now - $built).TotalMinutes -lt $MinAgeMinutes) { $o.Result = 'waiting'; $o; continue }
            if ($errAt -and $RetryMinutes -gt 0 -and ($now - $errAt).TotalMinutes -lt $RetryMinutes) { $o.Result = 'waiting'; $o.Error = [string]$k.Error; $o; continue }
        }
        $stamp = Get-MggKeptStamp $NowUtc
        $sw = [Diagnostics.Stopwatch]::StartNew()
        try {
            $after = Get-MggKeptAfterLoad -Store $Store -Landing ([string]$k.Landing) -NowUtc $NowUtc
            $b = Invoke-MggKeptBuild -Store $Store -Name $o.Name -IndexText ([string]$k.Indexes)
            Invoke-MggKeptSwap -Store $Store -Name $o.Name
            $secs = [math]::Round($sw.Elapsed.TotalSeconds, 1)
            Set-MggKeptBuilt -Store $Store -Name $o.Name -BuiltUtc $stamp -Rows $b.Rows -Seconds $secs -AfterLoadId $after
            $o.Result = 'built'; $o.Rows = $b.Rows; $o.Seconds = $secs
            if ($Log) { & $Log 'INFO' ([ordered]@{ report = $o.Report; table = $o.Name; rows = $o.Rows; seconds = $o.Seconds; result = 'built' }) }
        }
        catch {
            $o.Result = 'failed'; $o.Error = $_.Exception.Message; $o.Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1)
            $failed[$o.Report] = $o.Name
            try { Set-MggKeptError -Store $Store -Name $o.Name -Error $o.Error -NowUtc $NowUtc } catch { }
            if ($Log) { & $Log 'ERROR' ([ordered]@{ report = $o.Report; table = $o.Name; result = 'failed'; seconds = $o.Seconds; error = $o.Error }) }
        }
        $o
    }
}

# ---------------------------------------------------------------- contract views (docs\reports.md, "Joining the home page")
# Every report pack may offer <Prefix>_Action and <Prefix>_Ownership. The engine joins the ones that have the contract columns into Mgg_Action and
# Mgg_Ownership, so one page can read every pack that is installed. The SQL (the union text, the names, the check of the catalogue) lives in Mgg.Store.psm1.

function Update-MggRuleTitleView {
    # (Re)makes Mgg_RuleTitle (Pack, Rule, Title): the display title of every rule, from the packs' own rule views, so that a page that lists rules from several packs can show
    # "Group without an owner" next to the contract key NOOWNER (the key itself never changes). Reads every <Prefix>_Rule and <Prefix>_ActionRule that has a Rule column and a
    # Title column (else Meaning, the pack's one-line explanation). The pack of a rule view is the report that installed it: the installer records the view list of every report
    # (Meta 'Report:<name>', and the pack name is the report name); no SQL text of another object is read for it. Only a rule view that no recorded report owns (made by hand, or by a
    # test) falls back to the 'x' AS Pack literal of <Prefix>_Action. Best effort: a rule view that cannot be read, or whose pack cannot be told, is left out and the page shows the key.
    # Called by Update-MggContractViews.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    $parts = [System.Collections.Generic.List[string]]::new()
    try {
        $cands = @(Get-MggTableList -Store $Store)
        $names = @($cands | ForEach-Object { [string]$_.Name } | Sort-Object { $_.ToLowerInvariant() })
        $owner = @{}      # view name (lower case) -> the report that installed it
        foreach ($rm in @(Get-MggMetaList -Store $Store -Prefix 'Report:')) {
            $rec = $null; try { $rec = ConvertFrom-MggJsonText ([string]$rm.Value) -AsHashtable } catch { }
            if ($rec -is [System.Collections.IDictionary]) { foreach ($vn in @($rec['views'])) { if ($vn) { $owner[([string]$vn).ToLowerInvariant()] = ([string]$rm.Key).Substring(7) } } }
        }
        foreach ($n in $names) {
            if ($n -notmatch '^([A-Za-z][A-Za-z0-9]*)_(Rule|ActionRule)$' -or $n -like 'Mgg_*') { continue }
            $prefix = $Matches[1]
            try {
                Assert-MggReadable -Store $Store -Name $n
                $have = @(Get-MggTableColumns -Store $Store -Name $n)
                $rc = @($have | Where-Object { $_ -ieq 'Rule' })[0]
                $tc = @($have | Where-Object { $_ -ieq 'Title' })[0]; if (-not $tc) { $tc = @($have | Where-Object { $_ -ieq 'Meaning' })[0] }
                if (-not $rc -or -not $tc -or $have -notcontains $rc) { continue }
                $pk = $owner[$n.ToLowerInvariant()]
                if (-not $pk) { $defs = @{}; foreach ($c in $cands) { $defs[([string]$c.Name).ToLowerInvariant()] = [string]$c.Definition }; $pk = Get-MggPackNameOfPrefix -Prefix $prefix -Defs $defs }
                if (-not $pk) { continue }
                $pk = $pk -replace "'", "''"
                $parts.Add('SELECT ''' + $pk + ''' AS "Pack", CAST("' + $rc + '" AS TEXT) AS "Rule", CAST("' + $tc + '" AS TEXT) AS "Title" FROM "' + $n + '"')
            } catch { continue }
        }
    } catch { $parts.Clear() }
    $body = if ($parts.Count -eq 0) { 'SELECT CAST(NULL AS TEXT) AS "Pack", CAST(NULL AS TEXT) AS "Rule", CAST(NULL AS TEXT) AS "Title" WHERE 0' } else { $parts -join ' UNION ALL ' }
    Use-MggTransaction -Store $Store -Script {
        Remove-MggView -Store $Store -Name 'Mgg_RuleTitle'
        Install-MggViewText -Store $Store -Statements @('CREATE VIEW "Mgg_RuleTitle" AS ' + $body)
    }
}
# ---------------------------------------------------------------- the findings loop (docs\reports.md, "The findings loop")
# The history of findings is kept by the store (Update-MggFindingHistory, in the provider). What lives here: which pack views feed the loop (Update-MggFindingViews, run with the
# contract views), the call after a pack's kept tables are built (Update-MggFindings), and the check of the file Exception.csv (Assert-MggExceptionRows).

function Get-MggPackNameOfPrefix {
    # The pack name of a <Prefix>: the literal 'x' AS Pack in the definition of its action view (ActionAll, then Action). -KeptSource also looks at the work names of kept results (<Name>__src), which a kept table
    # does not have a definition for. $null when none says it. -Defs: name (any case) -> definition text.
    param([Parameter(Mandatory)][string]$Prefix, [Parameter(Mandatory)][hashtable]$Defs, [switch]$KeptSource)
    $names = if ($KeptSource) { @("${Prefix}_ActionAll", "${Prefix}_ActionAll__src", "${Prefix}_Action", "${Prefix}_Action__src") } else { @("${Prefix}_ActionAll", "${Prefix}_Action") }
    foreach ($n in $names) {
        $d = $Defs[$n.ToLowerInvariant()]
        if ($d) { $m = [regex]::Match([string]$d, '''([A-Za-z0-9_-]+)''\s+AS\s+"?Pack"?\b'); if ($m.Success) { return $m.Groups[1].Value } }
    }
    $null
}

function Update-MggFindingViews {
    # (Re)makes Mgg_FindingSource, Mgg_FindingSourcePack and Mgg_RuleMode from the pack views that exist now. A pack offers, besides <Prefix>_Action:
    #   <Prefix>_ActionAll      every evaluated finding with the eight contract columns, rules in observe mode and accepted ones included (the loop reads this; else <Prefix>_Action)
    #   <Prefix>_ActionUnknown  Rule, ObjectType, ObjectKey: the findings that could not be judged (State Unknown)
    #   <Prefix>_Accepted       Rule, ObjectType, ObjectKey, Reason, DecidedBy: the findings the pack's own list accepts (State Accepted)
    #   <Prefix>_Rule / _ActionRule  with a Mode column (On | Observe | Off), else Enabled (0 = Off)
    # A view that cannot be read or lacks a column is left out, never joined. Best effort and quiet: the loop is not worth stopping an install for. Called by Update-MggContractViews.
    # Returns @{ Packs = pack names followed; Skipped = @(@{ View; Reason }) }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Use-MggStoreModule
    $sources = [System.Collections.Generic.List[object]]::new(); $rules = [System.Collections.Generic.List[object]]::new(); $skipped = [System.Collections.Generic.List[object]]::new()
    try {
        $cands = @(Get-MggTableList -Store $Store)
        $defs = @{}; $byLower = @{}
        foreach ($c in $cands) { $byLower[([string]$c.Name).ToLowerInvariant()] = [string]$c.Name; $defs[([string]$c.Name).ToLowerInvariant()] = [string]$c.Definition }
        $need = @((Get-MggContract)['Action'].Columns)
        $prefixes = @($cands | ForEach-Object { if ([string]$_.Name -cmatch '^([A-Za-z][A-Za-z0-9]*)_(?:ActionAll|Action|Rule|ActionRule)$' -and [string]$_.Name -notlike 'Mgg_*') { $Matches[1] } } | Sort-Object -Unique)
        $readable = {
            param([string]$Name, [string[]]$Cols)
            $n = $byLower[$Name.ToLowerInvariant()]; if (-not $n) { return $null }
            try {
                Assert-MggReadable -Store $Store -Name $n
                $have = @(Get-MggTableColumns -Store $Store -Name $n)
                $miss = @($Cols | Where-Object { $c = $_; -not ($have | Where-Object { $_ -ieq $c }) })
                if ($miss.Count -gt 0) { $skipped.Add(@{ View = $n; Reason = "missing column(s): $($miss -join ', ')" }); return $null }
                return @{ Name = $n; Columns = $have }
            } catch { $skipped.Add(@{ View = $n; Reason = 'cannot be read: ' + ($_.Exception.Message -replace '\s+', ' ') }); return $null }
        }
        foreach ($prefix in $prefixes) {
            $pack = Get-MggPackNameOfPrefix -Prefix $prefix -Defs $defs -KeptSource
            if (-not $pack) { continue }
            $all = & $readable "${prefix}_ActionAll" $need
            if (-not $all) { $all = & $readable "${prefix}_Action" $need }
            if ($all) {
                $unk = & $readable "${prefix}_ActionUnknown" @('Rule', 'ObjectType', 'ObjectKey')
                $acc = & $readable "${prefix}_Accepted" @('Rule', 'ObjectType', 'ObjectKey', 'Reason', 'DecidedBy')
                $sources.Add([pscustomobject]@{ Pack = $pack; All = $all.Name; Unknown = $(if ($unk) { $unk.Name }); Accepted = $(if ($acc) { $acc.Name }) })
            }
            foreach ($rn in "${prefix}_Rule", "${prefix}_ActionRule") {
                $r = & $readable $rn @('Rule')
                if (-not $r) { continue }
                $mc = @($r.Columns | Where-Object { $_ -ieq 'Mode' })[0]; $ec = @($r.Columns | Where-Object { $_ -ieq 'Enabled' })[0]
                $rules.Add([pscustomobject]@{ Pack = $pack; View = $r.Name; Mode = $mc; Enabled = $ec })
            }
        }
    } catch { $sources.Clear(); $rules.Clear() }
    Set-MggFindingViews -Store $Store -Sources $sources.ToArray() -Rules $rules.ToArray()
    @{ Packs = @($sources | ForEach-Object { $_.Pack }); Skipped = $skipped.ToArray() }
}

function Update-MggFindings {
    # Brings the history of findings in step with the packs (docs\reports.md, "The findings loop"). Call it after the kept tables of a pack were refreshed, and after an install.
    #   -Pack      these packs (names, any case); default every pack the loop follows.
    #   -Due       only the packs that need it: never updated, held, with a kept table built in this pass (-Built: report names), or with data newer than the last update.
    #   -Release   apply the update although the mass-change guard holds it (Invoke-Mgg.ps1 -ReleaseFindings <pack>).
    #   -Log { param($Level, $Data) }
    # Never throws for a pack: a failure is logged and returned as Result 'failed'. Returns one object per pack looked at (Update-MggFindingHistory's: Pack, Result, AsOfUtc, Opened, Closed, Reopened, Open, Previous, Current, Reason).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [string[]]$Pack, [string[]]$Built, [switch]$Due, [switch]$Release, [scriptblock]$Log, $NowUtc)
    Use-MggStoreModule
    $followed = @(Get-MggFindingPack -Store $Store)
    $want = if ($Pack) { @($Pack | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { @($followed | ForEach-Object { [string]$_.Pack }) }
    foreach ($name in $want) {
        $f = @($followed | Where-Object { [string]$_.Pack -ieq $name })
        if ($f.Count -eq 0) {
            $none = [pscustomobject]@{ Pack = $name; Result = 'no-source'; AsOfUtc = $null; Opened = 0; Closed = 0; Reopened = 0; Open = 0; Previous = 0; Current = 0; Reason = 'no installed pack offers findings under this name' }
            if ($Log -and -not $Due) { & $Log 'WARN' ([ordered]@{ pack = $name; result = $none.Result; reason = $none.Reason }) }
            $none; continue
        }
        $f = $f[0]
        if ($Due) {
            $due = (-not $f.AsOfUtc) -or ([string]$f.Status -like 'Held*') -or (@($Built | Where-Object { $_ -ieq $name }).Count -gt 0) -or ($f.DataAsOfUtc -and [string]$f.DataAsOfUtc -gt [string]$f.AsOfUtc)
            if (-not $due) { continue }
        }
        try {
            $r = if ($null -ne $NowUtc) { Update-MggFindingHistory -Store $Store -Pack $name -Release:$Release -NowUtc ([datetime]$NowUtc) } else { Update-MggFindingHistory -Store $Store -Pack $name -Release:$Release }
            if ($Log) { & $Log $(if ($r.Result -like 'held*') { 'WARN' } else { 'INFO' }) ([ordered]@{ pack = $r.Pack; result = $r.Result; asof = $r.AsOfUtc; opened = $r.Opened; closed = $r.Closed; reopened = $r.Reopened; open = $r.Open; reason = $r.Reason }) }
            $r
        } catch {
            if ($Log) { & $Log 'ERROR' ([ordered]@{ pack = $name; result = 'failed'; error = $_.Exception.Message }) }
            [pscustomobject]@{ Pack = $name; Result = 'failed'; AsOfUtc = $null; Opened = 0; Closed = 0; Reopened = 0; Open = 0; Previous = 0; Current = 0; Reason = $_.Exception.Message }
        }
    }
}

function Assert-MggExceptionRows {
    # The check of the file Exception.csv (Setup_Exception), made before it is loaded: every row needs a Pack, an ObjectKey, a Reason, an ApprovedBy and an end date (yyyy-mm-dd; none only when
    # the setting ExceptionMayBeOpenEnded is on); DecidedOn and EndsOn must be dates, Cost a number, Kind ObjectKey or NamePattern (empty = ObjectKey). The file must have the columns Pack, Rule,
    # Kind, ObjectKey, Reason, ApprovedBy, DecidedOn, EndsOn, Cost, Currency, Note (cells may be empty). Throws one message that names the rows; nothing is loaded then.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rows, [Parameter(Mandatory)][string[]]$Columns, [bool]$OpenEnded = $false)
    $want = 'Pack', 'Rule', 'Kind', 'ObjectKey', 'Reason', 'ApprovedBy', 'DecidedOn', 'EndsOn', 'Cost', 'Currency', 'Note'
    $lack = @($want | Where-Object { $w = $_; -not ($Columns | Where-Object { $_ -ieq $w }) })
    if ($lack.Count -gt 0) { throw "Setup table file $Path`: the exception list needs the column(s) $($lack -join ', ') in its header line (the cells may be empty; see reports\engine\setup-tables\Exception.example.csv)." }
    $faults = [System.Collections.Generic.List[string]]::new(); $line = 1
    $date = { param($v) $d = [datetime]::MinValue; [datetime]::TryParseExact(([string]$v).Trim(), 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d) }
    foreach ($r in $Rows) {
        $line++
        $cell = { param($n) $p = $r.psobject.Properties | Where-Object { $_.Name -ieq $n } | Select-Object -First 1; if ($p -and $null -ne $p.Value) { ([string]$p.Value).Trim() } else { '' } }
        $v = @{}; foreach ($n in $want) { $v[$n] = & $cell $n }
        if (-not (($want | Where-Object { $v[$_] }).Count)) { continue }                  # an empty row
        $why = [System.Collections.Generic.List[string]]::new()
        if (-not $v.Pack) { $why.Add('Pack is empty') }
        if (-not $v.ObjectKey) { $why.Add('ObjectKey is empty') }
        if (-not $v.Reason) { $why.Add('Reason is missing') }
        if (-not $v.ApprovedBy) { $why.Add('ApprovedBy is missing') }
        if (-not $v.EndsOn) { if (-not $OpenEnded) { $why.Add('EndsOn is missing (an exception needs an end date; the setting ExceptionMayBeOpenEnded allows none)') } }
        elseif (-not (& $date $v.EndsOn)) { $why.Add("EndsOn '$($v.EndsOn)' is not a date (yyyy-mm-dd)") }
        if ($v.DecidedOn -and -not (& $date $v.DecidedOn)) { $why.Add("DecidedOn '$($v.DecidedOn)' is not a date (yyyy-mm-dd)") }
        if ($v.Cost) { $x = 0.0; if (-not [double]::TryParse($v.Cost, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$x)) { $why.Add("Cost '$($v.Cost)' is not a number") } elseif (-not $v.Currency) { $why.Add('Cost has no Currency (a cost typed by the customer is a figure in a currency: EUR, USD, ...)') } }
        if ($v.Kind -and $v.Kind -notin 'ObjectKey', 'NamePattern', 'Pattern', 'Name') { $why.Add("Kind '$($v.Kind)' is not ObjectKey or NamePattern") }
        if ($why.Count -gt 0) { $faults.Add("row $line ($($v.Pack) $($v.Rule) $($v.ObjectKey)): $($why -join '; ')") }
    }
    if ($faults.Count -gt 0) {
        $shown = ($faults | Select-Object -First 8) -join ' | '
        throw "Setup table file $Path`: the exception list is refused, $($faults.Count) row(s) are incomplete: $shown$(if ($faults.Count -gt 8) { ' | ...' }). Nothing was loaded; the list from the last good file stays."
    }
}

function Get-MggReportHash {
    # The identity of a report's code: SHA-256 of its views.sql with line ends as LF. Recorded at install (Meta 'Report:<name>'), compared by Get-MggReportState.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $text = [IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
    (([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('x2') }) -join '')
}

function Get-MggReportState {
    # One object per report recorded in the store (Meta 'Report:<name>', written by Install-MggReport.ps1): Report, InstalledVersion (product version at install), ViewCount,
    # Current ($true when the views.sql in -ReportsDir is the one installed), Note (one line, empty when current). A report whose folder is gone says so. Reads only.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$ReportsDir)
    foreach ($r in @(Get-MggMetaList -Store $Store -Prefix 'Report:' | Sort-Object Key)) {
        $name = ([string]$r.Key).Substring(7)
        $rec = $null; try { $rec = ConvertFrom-MggJsonText ([string]$r.Value) -AsHashtable } catch { }
        if (-not $rec) { continue }
        $f = Join-Path (Join-Path $ReportsDir $name) 'views.sql'
        $cur = $false; $note = ''
        if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { $note = "report '$name' is installed in the store (version $($rec['version'])) but its folder is not in this installation" }
        elseif ((Get-MggReportHash -Path $f) -ceq [string]$rec['hash']) { $cur = $true }
        else { $note = "report '$name' in the store was installed from version $($rec['version']) and differs from the views of this installation: run Install-MggReport.ps1 -Report $name" }
        [pscustomobject]@{ Report = $name; InstalledVersion = [string]$rec['version']; ViewCount = @($rec['views']).Count; Current = $cur; Note = $note }
    }
}
function Update-MggContractViews {
    # (Re)makes Mgg_Action, Mgg_Ownership and Mgg_Contract from the pack views that exist now. A view that does not have every contract column, or that cannot be read
    # (a table behind it is missing), is skipped and reported, never joined: one broken pack must not break the page of the others. Extra columns are ignored.
    # Called by Install-MggReport.ps1 after every install; the runner does not need to call it. No pack view: the two views exist and are empty.
    # Returns @{ Action = @{ Included = names; Skipped = @(@{ View; Reason }) }; Ownership = ... }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    Use-MggStoreModule
    $contracts = Get-MggContract
    $looked = [System.Collections.Generic.List[object]]::new()
    $out = [ordered]@{}
    $chosen = @{}
    foreach ($k in $contracts.Keys) {
        $need = @($contracts[$k].Columns)
        $inc = [System.Collections.Generic.List[string]]::new(); $skip = [System.Collections.Generic.List[object]]::new()
        foreach ($c in @(Get-MggContractCandidate -Store $Store -Contract $k)) {
            $reason = $null
            try {
                Assert-MggReadable -Store $Store -Name $c.Name
                $have = @(Get-MggTableColumns -Store $Store -Name $c.Name)
                $missing = @($need | Where-Object { $n = $_; -not ($have | Where-Object { $_ -ieq $n }) })
                if ($missing.Count -gt 0) { $reason = "missing column(s): $($missing -join ', ')" }
            }
            catch { $reason = 'cannot be read: ' + ($_.Exception.Message -replace '\s+', ' ') }
            if ($reason) { $skip.Add(@{ View = $c.Name; Reason = $reason }) } else { $inc.Add($c.Name) }
            $looked.Add([pscustomobject]@{ Contract = $k; ViewName = $c.Name; Included = $(if ($reason) { 0 } else { 1 }); Reason = [string]$reason })
        }
        $chosen[$k] = $inc.ToArray()
        $out[$k] = @{ Included = $inc.ToArray(); Skipped = $skip.ToArray() }
    }
    Use-MggTransaction -Store $Store -Script {
        foreach ($k in $contracts.Keys) { Set-MggContractView -Store $Store -Contract $k -Views $chosen[$k] }
        Set-MggContractList -Store $Store -Looked $looked.ToArray()
    }
    Update-MggRuleTitleView -Store $Store
    $null = Update-MggFindingViews -Store $Store
    # the kept copies of these views (the home pack: they depend on everything) are out of date now: marked as never built, so that the next pass or install rebuilds them and the home page says "stale" until then
    # Through the store contract, no SQL here: the definition of each such table is recorded again (Set-MggKeptDefinition), and a definition starts as never built; the kept rows stay until the rebuild.
    try { foreach ($kc in @(Get-MggKeptResult -Store $Store | Where-Object { [string]$_.Landing -ceq '*' })) { Set-MggKeptDefinition -Store $Store -Report ([string]$kc.Report) -Name ([string]$kc.Name) -Position ([int]$kc.Position) -IndexText ([string]$kc.Indexes) -DependsOnAll } } catch { }
    $out
}

Export-ModuleMember -Function 'Import-MggSetup', 'Import-MggSetupTable', 'Get-MggPivotSql', 'Update-MggPivotView', 'Read-MggDimensionRules', 'Get-MggDimensionViewSql', 'Update-MggDimensionViews', 'Read-MggKeptFile', 'Update-MggKeptResults', 'Update-MggContractViews', 'Update-MggRuleTitleView', 'Update-MggFindingViews', 'Update-MggFindings', 'Assert-MggExceptionRows', 'Get-MggPackNameOfPrefix', 'Get-MggReportHash', 'Get-MggReportState'
