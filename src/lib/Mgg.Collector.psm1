# Mgg.Collector.psm1 - collector file header, row buffer, running one item (DESIGN.md section 6).
# Knows nothing about HTTP or the store. The only outside name it uses is Get-MggOutcome (Mgg.Http.psm1), looked up
# when a collector throws.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Buffer      = $null                                   # the active row buffer, $null outside Invoke-MggCollectorItem
$script:NamePattern = '^[a-z][a-z0-9-]*$'
$script:IdPattern   = '^[A-Za-z][A-Za-z0-9_]{0,60}$'          # table names, same rule as the store sink
$script:HeaderKeys  = 'name', 'shape', 'connector', 'cadenceMinutes', 'tables', 'keys', 'uri', 'maxAttempts', 'permissions', 'description', 'policy', 'identity', 'indexes', 'require', 'sourceTime', 'completeness', 'shrinkMinPercent', 'shrinkMinRows', 'purpose', 'source'

function ConvertFrom-MggKeysSpec {
    # The neutral form of a visit collector's `keys:`:
    #   from <Table> select <Column> [trim] [lower] [where <cond> [and <cond> ...]] [batch <N>]
    #   <cond>: <col> = <v> | <col> <> <v> | <col> in (<v>, <v>) | <col> like '<pattern>' | <col> is null | <col> is not null     <v>: 'text' (quote doubled) or a whole number
    # Returns @{ Table; Column; Transform = @('trim','lower'); Where = @(@{ Column; Op; Values }); Batch }. Pure: no store, no SQL. The provider reads the rows of
    # Table (a landing table or its _Current view) with the filters; the engine trims, lowercases, drops empty values and duplicates, sorts them (ordinal) and, with
    # batch N, joins every N values with a comma into one key.
    param([string]$Text)
    $id = '[A-Za-z][A-Za-z0-9_]{0,60}'
    $val = "(?:'(?:[^']|'')*'|-?\d+)"
    $m = [regex]::Match($Text, "^\s*from\s+($id)\s+select\s+($id)((?:\s+(?:trim|lower))*)(?:\s+where\s+(.+?))?(?:\s+batch\s+(\d+))?\s*$", 'IgnoreCase, Singleline')
    if (-not $m.Success) { throw "not of the form: from <Table> select <Column> [trim] [lower] [where <condition> [and ...]] [batch <N>]" }
    $conds = @()
    if ($m.Groups[4].Success) {
        $rest = $m.Groups[4].Value.Trim()
        $one = "($id)\s*(?:(is\s+not\s+null)|(is\s+null)|(<>|=)\s*($val)|(like)\s*('(?:[^']|'')*')|(in)\s*\(\s*($val(?:\s*,\s*(?:$val))*)\s*\))"
        $pos = 0
        while ($pos -lt $rest.Length) {
            $c = [regex]::Match($rest.Substring($pos), "^$one", 'IgnoreCase')
            if (-not $c.Success) { throw "cannot read the condition at: $($rest.Substring($pos))" }
            $g = $c.Groups
            $conv = { param($t) if ($t.StartsWith("'")) { $t.Substring(1, $t.Length - 2).Replace("''", "'") } else { [long]$t } }
            $cond = @{ Column = $g[1].Value; Op = $null; Values = @() }
            if ($g[2].Success) { $cond.Op = 'notnull' }
            elseif ($g[3].Success) { $cond.Op = 'null' }
            elseif ($g[4].Success) { $cond.Op = $(if ($g[4].Value -eq '=') { 'eq' } else { 'ne' }); $cond.Values = @(& $conv $g[5].Value) }
            elseif ($g[6].Success) { $cond.Op = 'like'; $cond.Values = @(& $conv $g[7].Value) }
            else { $cond.Op = 'in'; $cond.Values = @([regex]::Matches($g[9].Value, $val) | ForEach-Object { & $conv $_.Value }) }
            $conds += $cond
            $pos += $c.Length
            $tail = [regex]::Match($rest.Substring($pos), '^\s+and\s+', 'IgnoreCase')
            if ($tail.Success) { $pos += $tail.Length } elseif ($rest.Substring($pos).Trim()) { throw "expected 'and' at: $($rest.Substring($pos))" } else { $pos = $rest.Length }
        }
    }
    $tr = @([regex]::Matches($m.Groups[3].Value, '(?i)trim|lower') | ForEach-Object { $_.Value.ToLowerInvariant() })
    @{ Table = $m.Groups[1].Value; Column = $m.Groups[2].Value; Transform = $tr; Where = $conds; Batch = $(if ($m.Groups[5].Success) { [int]$m.Groups[5].Value } else { 0 }) }
}

function Get-MggKeyValue {
    # Pure. The rows a provider returned for a keys spec (objects with ItemKey) -> the item keys: transformed, without empty values and duplicates, sorted
    # ordinally, and joined in groups of Batch when the spec says so.
    param($Spec, $Rows)
    $set = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    foreach ($r in @($Rows)) {
        if ($null -eq $r.ItemKey) { continue }
        $v = [string]$r.ItemKey
        if ($Spec.Transform -contains 'trim') { $v = $v.Trim() }
        if ($Spec.Transform -contains 'lower') { $v = $v.ToLowerInvariant() }
        if ($v -ne '') { $null = $set.Add($v) }
    }
    $all = [string[]]@($set)
    if ($Spec.Batch -le 0) { return $all }
    for ($i = 0; $i -lt $all.Count; $i += $Spec.Batch) { ($all[$i..([Math]::Min($i + $Spec.Batch, $all.Count) - 1)] -join ',') }
}
function Read-MggCollectorFile {
    # Parses the mgg header comment of a collector file. Throws on anything that is not a valid collector.
    # -Connectors: when given, the header's connector must be one of these names.
    param([Parameter(Mandatory)][string]$Path, [string[]]$Connectors)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Collector file not found: $Path" }
    $full = (Resolve-Path -LiteralPath $Path).ProviderPath
    $file = [IO.Path]::GetFileName($full)
    $text = [IO.File]::ReadAllText($full)

    $m = [regex]::Match($text, '(?s)\A﻿?\s*<#mgg[ \t]*\r?\n(.*?)\r?\n[ \t]*#>')
    if (-not $m.Success) { throw "${file}: no <#mgg ... #> header at the top of the file" }

    $h = @{}
    foreach ($line in ($m.Groups[1].Value -split '\r?\n')) {
        if (-not $line.Trim()) { continue }
        $kv = [regex]::Match($line, '^\s*([A-Za-z]+)\s*:\s*(.*?)\s*$')
        if (-not $kv.Success) { throw "${file}: header line is not 'key: value': $($line.Trim())" }
        $key = @($script:HeaderKeys | Where-Object { $_ -ceq $kv.Groups[1].Value })
        if ($key.Count -eq 0) { throw "${file}: unknown header key '$($kv.Groups[1].Value)' (known: $($script:HeaderKeys -join ', '))" }
        if ($h.ContainsKey($key[0])) { throw "${file}: header key '$($key[0])' appears twice" }
        $h[$key[0]] = $kv.Groups[2].Value
    }

    foreach ($required in 'name', 'shape', 'connector', 'cadenceMinutes', 'tables') {
        if (-not $h[$required]) { throw "${file}: header key '$required' is missing or empty" }
    }
    if ($h.name -cnotmatch $script:NamePattern) { throw "${file}: name '$($h.name)' does not match $($script:NamePattern)" }
    if ($h.name -cne [IO.Path]::GetFileNameWithoutExtension($full)) { throw "${file}: name '$($h.name)' is not the file name" }
    if ($h.shape -cnotin 'sweep', 'visit', 'delta') { throw "${file}: shape '$($h.shape)' is not sweep, visit or delta" }
    if ($h.connector -cnotmatch '^[a-z][a-z0-9]*$') { throw "${file}: connector '$($h.connector)' is not a connector name" }
    if ($Connectors -and $h.connector -cnotin $Connectors) { throw "${file}: connector '$($h.connector)' is not one of: $($Connectors -join ', ')" }

    $cadence = 0
    if (-not [int]::TryParse($h.cadenceMinutes, [ref]$cadence) -or $cadence -lt 1) { throw "${file}: cadenceMinutes '$($h.cadenceMinutes)' is not a positive whole number" }
    $policy = $null
    if ($h.ContainsKey('policy')) {
        if ($h.policy -cnotmatch $script:NamePattern) { throw "${file}: policy '$($h.policy)' does not match $($script:NamePattern)" }
        $policy = $h.policy
    }
    $maxAttempts = 3
    if ($h.ContainsKey('maxAttempts')) {
        if (-not [int]::TryParse($h.maxAttempts, [ref]$maxAttempts) -or $maxAttempts -lt 1) { throw "${file}: maxAttempts '$($h.maxAttempts)' is not a positive whole number" }
    }

    $tables = @($h.tables -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($tables.Count -eq 0) { throw "${file}: tables is empty" }
    foreach ($t in $tables) { if ($t -notmatch $script:IdPattern) { throw "${file}: table name '$t' does not match $($script:IdPattern)" } }
    if (@($tables | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $tables.Count) { throw "${file}: tables lists a table twice" }

    $keys = $null; $keysSpec = $null
    if ($h.shape -ceq 'visit') {
        if (-not $h['keys']) { throw "${file}: a visit collector needs 'keys' (the neutral form `from <Table> select <Column> ...`, or for SQLite only one SELECT returning ItemKey)" }
        if ($h.keys -match '^\s*from\s') {
            # the neutral form: the provider turns it into its own query, no SQL text is involved
            try { $keysSpec = ConvertFrom-MggKeysSpec $h.keys } catch { throw "${file}: keys: $($_.Exception.Message)" }
        }
        elseif ($h.keys -notmatch '^\s*(SELECT|WITH)\s' -or $h.keys -notmatch '\bItemKey\b' -or $h.keys.Contains(';')) { throw "${file}: keys must be the neutral form (from <Table> select <Column> ...) or, SQLite only, one SELECT returning ItemKey" }
        $keys = $h.keys
    }
    elseif ($h['keys']) { throw "${file}: keys is for visit collectors only" }

    # delta: identity names the identity columns of every table, 'Table(col, col), Table2(col)'. Required for delta, forbidden for the others.
    $identity = $null
    if ($h.shape -ceq 'delta') {
        if (-not $h['identity']) { throw "${file}: a delta collector needs 'identity' (for example: identity: Contoso_Thing(id), Contoso_ThingPart(thingId, partId))" }
        if ($h['uri']) { throw "${file}: a delta collector has code: uri is for sweep and visit collectors" }
        $identity = [ordered]@{}
        $rest = $h.identity
        $item = '\s*([A-Za-z][A-Za-z0-9_]*)\s*\(([^()]*)\)\s*'
        if ($rest -notmatch "^$item(,$item)*$") { throw "${file}: identity must look like 'Table(col, col), Table2(col)': $($h.identity)" }
        foreach ($m in [regex]::Matches($rest, $item)) {
            $tn = $m.Groups[1].Value
            $cols = @($m.Groups[2].Value -split ',' | ForEach-Object { $_.Trim() })
            if (@($cols | Where-Object { $_ -notmatch $script:IdPattern }).Count -gt 0) { throw "${file}: identity of '$tn' has a column name that does not match $($script:IdPattern): $($m.Groups[2].Value.Trim())" }
            if (@($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { throw "${file}: identity of '$tn' lists a column twice" }
            if (@($tables | Where-Object { $_ -ceq $tn }).Count -eq 0) { throw "${file}: identity names table '$tn', which is not in tables" }
            if ($identity.Contains($tn)) { throw "${file}: identity names table '$tn' twice" }
            $identity[$tn] = [string[]]$cols
        }
        foreach ($tn in $tables) { if (-not $identity.Contains($tn)) { throw "${file}: identity does not name table '$tn' (every table needs one)" } }
    }
    elseif ($h['identity']) { throw "${file}: identity is for delta collectors only" }

    # indexes (optional, any shape): join-key indexes the engine builds on the landing tables, 'Table(col), Table(col), Table2(col, col)'.
    # One item = one index; several columns in the parentheses = one index over those columns (a join on two columns). A table may appear more than once.
    # The columns need not exist yet: the engine builds the index when the column does. See DESIGN.md section 4, "Join-key indexes".
    $indexes = @()
    if ($h['indexes']) {
        $rest = $h.indexes
        $item = '\s*([A-Za-z][A-Za-z0-9_]*)\s*\(([^()]*)\)\s*'
        if ($rest -notmatch "^$item(,$item)*$") { throw "${file}: indexes must look like 'Table(col), Table(col, col), Table2(col)': $($h.indexes)" }
        foreach ($m in [regex]::Matches($rest, $item)) {
            $tn = $m.Groups[1].Value
            $cols = @($m.Groups[2].Value -split ',' | ForEach-Object { $_.Trim() })
            if (@($cols | Where-Object { $_ -notmatch $script:IdPattern }).Count -gt 0) { throw "${file}: indexes of '$tn' has a column name that does not match $($script:IdPattern): $($m.Groups[2].Value.Trim())" }
            if (@($cols | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count -ne $cols.Count) { throw "${file}: an index of '$tn' lists a column twice" }
            if ($cols.Count -gt 3) { throw "${file}: an index of '$tn' has more than 3 columns" }
            if (@($tables | Where-Object { $_ -ceq $tn }).Count -eq 0) { throw "${file}: indexes names table '$tn', which is not in tables" }
            if (@($indexes | Where-Object { $_.Table -ceq $tn -and ($_.Columns -join ',').ToLowerInvariant() -eq ($cols -join ',').ToLowerInvariant() }).Count -gt 0) { throw "${file}: indexes lists '$tn($($cols -join ', '))' twice" }
            $indexes += @{ Table = $tn; Columns = [string[]]$cols }
        }
        foreach ($tn in $tables) { if (@($indexes | Where-Object { $_.Table -ceq $tn }).Count -gt 4) { throw "${file}: more than 4 indexes on table '$tn' (every index costs storage and slows every load)" } }
    }

    # require (optional, any shape): the fields every row must carry with a value, 'id, skuId'. A header-only collector (uri) applies it to every row it writes; a collector with code
    # passes -Require to Write-MggRow. A row without one of them fails the load: a row is never landed with an empty key.
    $require = @()
    if ($h['require']) {
        $require = @($h.require -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        foreach ($rq in $require) { if ($rq -notmatch '^[A-Za-z][A-Za-z0-9_]{0,60}$') { throw "${file}: require names a field that is not a field name: $rq" } }
    }
    # sourceTime (optional, exo collectors): 'utc' = the dates the cmdlets return without a kind (DateTimeKind.Unspecified) are UTC. Without it such a date is refused (Write-MggRow).
    $sourceTime = $null
    if ($h['sourceTime']) {
        if ($h.sourceTime -cne 'utc') { throw "${file}: sourceTime is 'utc' or absent: $($h.sourceTime)" }
        if ($h.connector -cne 'exo') { throw "${file}: sourceTime is for exo collectors only" }
        $sourceTime = 'utc'
    }

    # completeness (optional for a third-party collector): what the feed is. list = what exists, must be whole (all or nothing: the shrink guard looks at it); loop = one more read per item of
    # a list, arrives over time and each item carries its own date; rolling = very large, never a full set at one moment, shown as it is with dates. Without the key it is derived from the
    # shape: sweep and delta = list, visit = loop. Every collector SHIPPED here states it (tests\Test-Collectors.ps1). See docs\completeness.md.
    $completenessDeclared = $h.ContainsKey('completeness')
    $completeness = $(if ($h.shape -ceq 'visit') { 'loop' } else { 'list' })
    if ($completenessDeclared) {
        if ($h.completeness -cnotin 'list', 'loop', 'rolling') { throw "${file}: completeness '$($h.completeness)' is not list, loop or rolling" }
        if ($h.shape -ceq 'visit' -and $h.completeness -cne 'loop') { throw "${file}: a visit collector reads one item at a time: completeness is loop" }
        $completeness = $h.completeness
    }
    # shrinkMinPercent / shrinkMinRows (optional): the shrink limit of THIS source, instead of the engine's 50 percent / 20 rows. The config (collectors.<name>.shrinkMinPercent / shrinkMinRows) and the
    # console setting of the feed still win over the header. A load with fewer than shrinkMinPercent percent of the rows of the previous Complete load is held, when that had at least shrinkMinRows.
    # A list whose shortfall is an incident (users, licences, mailboxes) gets a tight limit; 0 percent = guard off. Only for a sweep that is a list: the guard looks at no other feed.
    $shrinkMinPercent = $null; $shrinkMinRows = $null
    if ($h.ContainsKey('shrinkMinPercent') -or $h.ContainsKey('shrinkMinRows')) {
        if ($h.shape -cne 'sweep' -or $completeness -cne 'list') { throw "${file}: shrinkMinPercent and shrinkMinRows are for a sweep whose completeness is list (the shrink guard looks at no other feed)" }
        if ($h.ContainsKey('shrinkMinPercent')) {
            $pv = 0.0
            if (-not [double]::TryParse($h.shrinkMinPercent, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$pv) -or $pv -lt 0 -or $pv -gt 100) { throw "${file}: shrinkMinPercent '$($h.shrinkMinPercent)' is not a number from 0 to 100" }
            $shrinkMinPercent = $pv
        }
        if ($h.ContainsKey('shrinkMinRows')) {
            $rv = 0
            if (-not [int]::TryParse($h.shrinkMinRows, [ref]$rv) -or $rv -lt 0) { throw "${file}: shrinkMinRows '$($h.shrinkMinRows)' is not a whole number, 0 or more" }
            $shrinkMinRows = $rv
        }
    }

    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, $full, [ref]$tokens, [ref]$errors)
    if ($errors -and $errors.Count -gt 0) { throw "${file}: syntax error at line $($errors[0].Extent.StartLineNumber): $($errors[0].Message)" }
    $params = @(if ($ast.ParamBlock) { $ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath } })
    $uri = $null
    if ($h['uri']) {
        # A header-only collector: the whole collection is one paged call, so the file needs no code. The address (and with
        # it the list of selected properties) is data: collectors.<name>.uri of the config replaces it for a deployment.
        # On a visit collector the address carries {key}: one call per item (one report per date, for example), so one bad
        # item is parked on its own and does not stop the rest.
        if ($h.shape -ceq 'visit' -and -not $h.uri.Contains('{key}')) { throw "${file}: the uri of a visit collector must contain {key}" }
        if ($h.shape -ceq 'sweep' -and $h.uri.Contains('{key}')) { throw "${file}: {key} in a uri is for visit collectors" }
        if ($tables.Count -ne 1) { throw "${file}: a uri collector writes one table" }
        if ($ast.ParamBlock -or ($ast.EndBlock -and $ast.EndBlock.Statements.Count -gt 0)) { throw "${file}: a collector with uri has no code (the header is the whole file)" }
        $uri = $h.uri
        $text = "param(`$Item, `$Context)`n`$u = `$(if (`$Context.settings.uri) { [string]`$Context.settings.uri } else { '$($uri.Replace("'", "''"))' })`n" +
                "if (`$Item) { `$u = `$u.Replace('{key}', [uri]::EscapeDataString([string]`$Item.key)) }`n" +
                "Invoke-MggUriSweep -Connector '$($h.connector)' -Table '$($tables[0])' -Uri `$u$(if ($require.Count -gt 0) { " -Require '" + ($require -join "','") + "'" })`n"
    }
    elseif ($params.Count -ne 2 -or $params[0] -ne 'Item' -or $params[1] -ne 'Context') { throw "${file}: the code must start with param(`$Item, `$Context)" }

    @{
        Name = $h.name; Shape = $h.shape; Connector = $h.connector; CadenceMinutes = $cadence
        Tables = [string[]]$tables; Require = [string[]]$require; SourceTime = $sourceTime; Keys = $keys; KeysSpec = $keysSpec; Identity = $identity; Indexes = $indexes; Uri = $uri; MaxAttempts = $maxAttempts
        Completeness = $completeness; CompletenessDeclared = $completenessDeclared; ShrinkMinPercent = $shrinkMinPercent; ShrinkMinRows = $shrinkMinRows
        Permissions = $h['permissions']; Description = $h['description']; Purpose = $h['purpose']; Source = $h['source']; Policy = $policy
        Code = $text; Path = $full
    }
}

function Test-MggScalarValue($v) {
    # a value the store sink takes as it is, or that is one value in text form
    $v -is [string] -or $v -is [char] -or $v -is [bool] -or $v -is [datetime] -or $v -is [datetimeoffset] -or $v -is [timespan] -or
    $v -is [guid] -or $v -is [enum] -or $v -is [uri] -or $v.GetType().IsPrimitive -or $v -is [decimal]
}

function ConvertTo-MggRowValue {
    # Value normalisation for object rows (Write-MggRow fed from a pipeline). $Level = how deep inside an object we are:
    # a property of the row is level 0, a property of a nested object level 1; a nested object at level 1 becomes its text.
    param($Value, [int]$Level = 0)
    if ($null -eq $Value) { return $null }
    if ($Value -is [string] -or $Value -is [bool] -or $Value -is [datetime]) { return $Value }
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value.GetType().IsPrimitive -and $Value -isnot [char]) { return $Value }
    if ($Value -is [decimal]) { return $Value }
    if (Test-MggScalarValue $Value) { return [string]$Value }                      # Guid, enum, TimeSpan, Uri, char
    $isDictOrCustom = $Value -is [System.Collections.IDictionary] -or $Value -is [System.Management.Automation.PSCustomObject]
    if (-not $isDictOrCustom -and $Value -is [System.Collections.IEnumerable]) {
        $list = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $Value) { $list.Add((ConvertTo-MggRowValue $item $Level)) }
        return , $list.ToArray()
    }
    if (-not $isDictOrCustom) {
        # any other object: one with its own text form (SmtpAddress, ExchangeObjectId, ...) is one value; the rest is a nested object
        $text = try { [string]$Value.ToString() } catch { '' }
        if ($text -and $text -ne $Value.GetType().FullName) { return $text }
    }
    if ($Level -ge 1) {                                                            # deeper than one level: text
        if ($isDictOrCustom) { return ($Value | ConvertTo-Json -Depth 1 -Compress -WarningAction SilentlyContinue) }
        return [string]$Value
    }
    $h = [ordered]@{}
    foreach ($p in (Get-MggObjectProperty $Value)) { $h[$p.Name] = ConvertTo-MggRowValue $p.Value ($Level + 1) }
    $h
}

function Get-MggObjectProperty {
    # name / value pairs of an object or dictionary; a property whose getter throws is skipped
    param($Object)
    if ($Object -is [System.Collections.IDictionary]) {
        foreach ($e in $Object.GetEnumerator()) { [pscustomobject]@{ Name = [string]$e.Key; Value = $e.Value } }
        return
    }
    foreach ($p in $Object.PSObject.Properties) {
        $v = $null
        try { $v = $p.Value } catch { continue }
        [pscustomobject]@{ Name = $p.Name; Value = $v }
    }
}

function ConvertTo-MggColumnName([string]$Name) {
    # Property names of an object row that are not valid column names are SANITISED, not skipped (a row keeps all its data):
    # every character outside [A-Za-z0-9_] becomes '_', a name not starting with a letter gets 'P_' in front, the rest is cut
    # at 61 characters. A name that is empty after that is skipped by the caller. Collisions are numbered by the caller.
    $n = [regex]::Replace($Name, '[^A-Za-z0-9_]', '_')
    if ($n -eq '' -or $n -notmatch '^[A-Za-z]') { if ($n.Trim('_') -eq '') { return $null }; $n = 'P_' + $n }
    if ($n.Length -gt 61) { $n = $n.Substring(0, 61) }
    $n
}

function ConvertTo-MggRowFromObject($Object) {
    $row = [ordered]@{}
    $seen = @{}
    foreach ($p in (Get-MggObjectProperty $Object)) {
        $col = ConvertTo-MggColumnName $p.Name
        if (-not $col) { continue }
        $base = $col; $i = 2
        while ($seen.ContainsKey($col.ToLowerInvariant())) { $suffix = "_$i"; $col = $base.Substring(0, [math]::Min($base.Length, 61 - $suffix.Length)) + $suffix; $i++ }
        $seen[$col.ToLowerInvariant()] = $true
        $row[$col] = ConvertTo-MggRowValue $p.Value 0
    }
    $row
}

function Add-MggCaseClash([string]$Name) {
    # Counts one name that arrived a second time differing only in letter case from one already in the row (the first is kept). One WARN per feed is written by the runner
    # from the count (Invoke-MggCollectorItem returns it as caseClash); outside a collector run the call does nothing.
    $b = $script:Buffer
    if ($null -eq $b) { return }
    $k = $Name.ToLowerInvariant()                       # one entry per name whatever the case of the later twins; it shows the first spelling that clashed
    if ($b.CaseClash.Contains($k)) { $b.CaseClash[$k].count++ } else { $b.CaseClash[$k] = @{ name = $Name; count = 1 } }
}

function Set-MggRowField {
    <# Row[Name] = Value for a row that is a case-insensitive ordered dictionary ([ordered]@{}), without the silent overwrite: when a name arrives that differs from one already in the
       row ONLY in letter case ('Id' after 'id', which JSON allows and which the dictionary takes for the same key), the first one stays, the clash is counted (Add-MggCaseClash) and the
       value is NOT written. The same name again is written over as before. Call it only when the row already Contains the name (the plain assignment is faster for a new name):
           if ($row.Contains($k)) { Set-MggRowField $row $k $v } else { $row[$k] = $v } #>
    param($Row, [string]$Name, $Value)
    if ($Row.Contains($Name)) {
        foreach ($e in $Row.GetEnumerator()) {                 # not .Keys: a column named Keys would hide it
            $k = [string]$e.Key
            if ([string]::Equals($k, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                if (-not [string]::Equals($k, $Name, [StringComparison]::Ordinal)) { Add-MggCaseClash $Name; return }
                break
            }
        }
    }
    $Row[$Name] = $Value
}

function ConvertTo-MggExoDate($Value, [string]$Column, [string]$SourceTime) {
    # A date from an Exchange cmdlet, made explicit: Kind Utc stays; Local is converted to UTC; Unspecified is UTC only where the collector declared `sourceTime: utc` in its header,
    # else it is refused (a guess about a time zone is not stored). The sink then writes the instant (ConvertTo-MggUtcText).
    if ($Value -isnot [datetime]) { return $Value }
    switch ($Value.Kind) {
        'Utc'   { return $Value }
        'Local' { return $Value.ToUniversalTime() }
        default {
            if ($SourceTime -ceq 'utc') { return [datetime]::SpecifyKind($Value, [DateTimeKind]::Utc) }
            throw "Write-MggRow: column '$Column' holds a date whose kind is not known (DateTimeKind.Unspecified): the collector's header must say `sourceTime: utc` when the source is UTC, or convert the date itself"
        }
    }
}

function Write-MggRow {
    <# Called by collector code: adds one row to the active buffer. -Row is a hashtable (taken as it is) or, also from the
       pipeline, any object: its properties become the columns (names sanitised, values normalised, see ConvertTo-MggRowValue).
       -Require <names>: fields (columns) that must be there with a value; a row that lacks one fails the load with a message that names the field and the table
       (it is never landed with an empty key). A value is empty when it is $null or only white space. #>
    param([Parameter(Mandatory)][string]$Table, [Parameter(Mandatory, ValueFromPipeline)]$Row, [switch]$Removed, [string[]]$Require)

    process {
        $b = $script:Buffer
        if ($null -eq $b) { throw 'Write-MggRow: no collector is running (no active row buffer)' }
        if (-not $b.Declared.ContainsKey($Table)) { throw "Write-MggRow: table '$Table' is not declared in the collector header (tables: $($b.Tables -join ', '))" }
        if ($Removed -and $b.Shape -cne 'delta') { throw "Write-MggRow: -Removed is for delta collectors (this one is a $($b.Shape) collector)" }
        if ($Row -is [System.Collections.IDictionary]) {
            $copy = [ordered]@{}                                       # the collector may reuse its hashtable
            foreach ($e in $Row.GetEnumerator()) {                     # not .Keys: a column named Keys would hide it
                $ck = [string]$e.Key
                if ($copy.Contains($ck)) { Set-MggRowField $copy $ck $e.Value } else { $copy[$ck] = $e.Value }      # a case-only twin of a key is counted, not written over it
            }
        }
        elseif ($null -eq $Row -or (Test-MggScalarValue $Row) -or ($Row -is [System.Collections.IEnumerable])) {
            throw "Write-MggRow: -Row must be a hashtable or one object with properties, not a single value or a list (table '$Table')"
        }
        else { $copy = ConvertTo-MggRowFromObject $Row }

        foreach ($rq in $Require) {
            $rv = $null; $found = $false
            foreach ($ce in $copy.GetEnumerator()) { if ([string]::Equals([string]$ce.Key, $rq, [StringComparison]::OrdinalIgnoreCase)) { $rv = $ce.Value; $found = $true; break } }       # not .Keys: a column named Keys would hide it
            if (-not $found -or $null -eq $rv -or ($rv -is [string] -and $rv.Trim() -eq '')) {
                throw "Write-MggRow: a row for table '$Table' has no value in its key field '$rq' ($(if ($found) { 'empty' } else { 'missing' })): the load fails, a row is never landed with an empty key"
            }
        }
        if ($b.Connector -ceq 'exo') {                                 # dates from Exchange cmdlets: the kind is made explicit (see ConvertTo-MggExoDate)
            foreach ($ce in @($copy.GetEnumerator())) { if ($ce.Value -is [datetime]) { $copy[[string]$ce.Key] = ConvertTo-MggExoDate $ce.Value ([string]$ce.Key) $b.SourceTime } }
        }
        if ($Removed) { $copy['_Removed'] = 1 }                        # the reserved column; the sink stores it and leaves the row out of the _Current view
        $name = $b.Declared[$Table]
        $b.Rows[$name].Add($copy)
        $b.Counts[$name]++
        if ($b.OnFlush -and $b.Rows[$name].Count -ge $b.FlushAt) { Send-MggBufferedRows -Buffer $b -Table $name }
    }
}

function Write-MggNote {
    <# Called by collector code: a sentence for the run log of this feed (the runner writes it as one line, action=note). -Level INFO (default) or WARN.
       For facts about this run that are not rows and not errors, for example "history before this day is not available". Names and counts only, never a token or a secret. #>
    param([Parameter(Mandatory, Position = 0)][string]$Message, [ValidateSet('INFO', 'WARN')][string]$Level = 'INFO', [switch]$SwitchedOff)
    $b = $script:Buffer
    if ($null -eq $b) { throw 'Write-MggNote: no collector is running (no active row buffer)' }
    $b.Notes.Add(@{ level = $Level; message = $Message; switchedOff = [bool]$SwitchedOff })
}

function Invoke-MggUriSweep {
    <# The body of a header-only collector: pages through one address and writes every returned object as a row.
       JSON: every object of .value, following the connector's next link. Annotation keys (anything with @) are left out, except @odata.type, which becomes the column ODataType.
       CSV (the address asks for $format=text/csv, as the Graph usage reports do): one row per line, the header line
       gives the column names. Get-MggAll and Invoke-MggApi come from Mgg.Http.psm1. #>
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][string]$Uri, [Parameter(Mandatory)][string]$Table,
          [switch]$Csv, [string[]]$RequireColumns, [string[]]$Require)

    # -Csv: the address returns CSV without asking for it (the Copilot usage reports of v1.0 do). -RequireColumns: columns (Graph names, spaces allowed) the
    # report must have; a CSV without one is refused before any row is written, with a message that names them (the exception's Data['MggMissingColumn'] is set).
    if ($Csv -or $Uri -match '[?&]\$format=text/csv') {
        $r = Invoke-MggApi -Connector $Connector -Uri $Uri -NotJson
        $raw = $r.Raw
        if ($raw -is [byte[]]) { $raw = [Text.Encoding]::UTF8.GetString($raw) }
        $raw = ([string]$raw).TrimStart([char]0xFEFF)
        if ($raw.StartsWith('ï»¿')) { $raw = $raw.Substring(3) }      # a UTF-8 byte order mark read as Latin-1
        if (-not $raw.Trim()) { return }
        $lines = @($raw | ConvertFrom-Csv)
        if ($RequireColumns -and $lines.Count -gt 0) {
            $have = @($lines[0].PSObject.Properties.Name | ForEach-Object { $_.Trim() })
            $lack = @($RequireColumns | Where-Object { $have -inotcontains $_ })
            if ($lack.Count -gt 0) {
                $ex = [System.InvalidOperationException]::new("The report has no column $($lack -join ', ') (it has: $($have -join ', ')). Microsoft may have renamed it; nothing was written, the last good data stays. Adjust the pack's views or the collector's list of required columns.")
                $ex.Data['MggMissingColumn'] = ($lack -join ', ')
                throw $ex
            }
        }
        foreach ($line in $lines) { Write-MggRow -Table $Table -Row $line -Require $Require }
        return
    }
    $null = Get-MggAll -Connector $Connector -Uri $Uri -OnPage {
        param($values)
        foreach ($v in $values) {
            if ($v -isnot [System.Collections.IDictionary]) { continue }
            $row = [ordered]@{}
            foreach ($e in $v.GetEnumerator()) {
                $k = [string]$e.Key
                if ($k -ceq '@odata.type') { $row['ODataType'] = $e.Value; continue }       # the kind of object, for example #microsoft.graph.group
                if ($k.Contains('@')) { continue }
                $k = $k -replace '[^A-Za-z0-9_]', '_'
                if ($k -notmatch '^[A-Za-z]') { $k = "P_$k" }
                if ($row.Contains($k)) { Set-MggRowField $row $k $e.Value } else { $row[$k] = $e.Value }      # 'Id' after 'id' in one object: the first is kept and counted, not overwritten
            }
            Write-MggRow -Table $Table -Row $row -Require $Require
        }
    }
}

function Find-MggResetRequest($Exception) {
    # the exception thrown by Reset-MggState, also when the collector's own code wrapped it
    $e = $Exception
    for ($depth = 0; $e -and $depth -lt 8; $depth++) {
        if ($e.Data -and $e.Data['MggResetState']) { return $e }
        $e = $e.InnerException
    }
    $null
}

function Reset-MggState {
    <# For delta collector code. The service said that the delta link is no longer valid: stop, forget the state, and let the next run
       start over with a full (baseline) load. The engine clears the state of the feed, ends this load as Failed with the reason
       'delta link expired: next run is a full sync', and keeps what this load wrote out of every view.
       -Because: what the service said, for the log. #>
    param([string]$Because)
    $ex = [System.InvalidOperationException]::new($(if ($Because) { $Because } else { 'the delta state is no longer valid' }))
    $ex.Data['MggResetState'] = $true
    throw $ex
}

function Test-MggDeltaExpired {
    <# For delta collector code: is this error the service saying that the delta link is no longer valid? Graph answers HTTP 410, with the
       error code syncStateNotFound or resyncRequired. Use it in a catch block: if (Test-MggDeltaExpired $_) { Reset-MggState }
       VERIFY ON TENANT: the exact status and code Graph returns for an expired or malformed delta token. #>
    param([Parameter(Mandatory)]$ErrorRecord)
    $e = if ($ErrorRecord -is [System.Management.Automation.ErrorRecord]) { $ErrorRecord.Exception } else { $ErrorRecord }
    for ($depth = 0; $e -and $depth -lt 8; $depth++) {
        if ($e.GetType().Name -eq 'MggHttpError') {
            # an error of the HTTP module carries the service's parsed error code (Graph error.code) as its own field: that is what is read, not the text of the answer
            if ([int]$e.Status -eq 410) { return $true }
            if ([string]$e.Code -in 'syncStateNotFound', 'resyncRequired') { return $true }
        }
        elseif ("$($e.Message)" -match 'syncStateNotFound|resyncRequired') { return $true }       # not an HTTP error (no parsed code to read): the text is all there is
        $e = $e.InnerException
    }
    $false
}

function Test-MggShrink {
    <# Pure. The shrink guard of a sweep: is this load far smaller than the previous Complete load of the feed? A sweep that ends early without an error (a service that cuts a list short)
       would otherwise be stored as Complete, replace the current view and make every change view report a mass removal.
       -Rows = rows of this load; -Previous = rows of the previous Complete load ($null = there was none); -MinPercent = this load is held when it has fewer than this percent of the previous
       one (engine default 50; 0 turns the guard off); -MinPrevious = the guard only looks when the previous load had at least this many rows (engine default 20: a small list moves a lot).
       Counts of rows only: no date or time of any row is compared. A first load (no previous) is never held.
       Returns @{ Held; Rows; Previous; Percent (this load as a percent of the previous, 1 decimal; $null without one); MinPercent; Message }. Message is the plain sentence for the run log and the freshness contract. #>
    param([Parameter(Mandatory)][long]$Rows, $Previous, [double]$MinPercent = 50, [long]$MinPrevious = 20)
    $held = $false
    if ($null -ne $Previous -and $MinPercent -gt 0 -and [long]$Previous -ge $MinPrevious -and ([double]$Rows * 100.0) -lt ([double]$Previous * $MinPercent)) { $held = $true }
    $msg = ''; $pct = $null
    if ($null -ne $Previous -and [long]$Previous -gt 0) { $pct = [math]::Round(([double]$Rows * 100.0) / [double]$Previous, 1) }
    if ($held) {
        $msg = "This load has $Rows rows, the previous had $Previous ($pct percent of it; the limit of this feed is $($MinPercent.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture)) percent), so it is held: it is not used by the current view and the data shown is still the previous load's. If the smaller list is right, run again with acceptShrink=true for this feed to accept it once."
    }
    @{ Held = $held; Rows = [long]$Rows; Previous = $Previous; Percent = $pct; MinPercent = $MinPercent; Message = $msg }
}

function Send-MggBufferedRows {
    param($Buffer, [string]$Table)
    $rows = $Buffer.Rows[$Table].ToArray()
    if ($rows.Count -eq 0) { return }
    $null = & $Buffer.OnFlush $Table $rows
    $Buffer.Rows[$Table].Clear()                               # only after the sink took them
    $Buffer.Flushed[$Table] += $rows.Count
}

function Invoke-MggCollectorItem {
    <# Runs the collector code once, in this process. Returns
       @{ outcome; error; retryAfterSec; rows = @{ table = object[] }; counts = @{ table = n } }.
       rows = what was written and not handed to -OnFlush (the caller stores it). Not Done: buffered rows are dropped,
       counts = what -OnFlush already took. #>
    param(
        [Parameter(Mandatory)]$Collector,
        $Item,
        $Context,
        [scriptblock]$OnFlush,
        [int]$FlushAt = 500
    )
    if ($FlushAt -lt 1) { throw 'Invoke-MggCollectorItem: -FlushAt must be 1 or more' }
    if (-not $Collector['_Block']) { $Collector['_Block'] = [scriptblock]::Create($Collector.Code) }

    $buffer = @{
        Declared = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::OrdinalIgnoreCase)
        Rows = [ordered]@{}; Counts = [ordered]@{}; Flushed = [ordered]@{}
        OnFlush = $OnFlush; FlushAt = $FlushAt; Tables = $Collector.Tables; Shape = $Collector.Shape
        Connector = $Collector.Connector; SourceTime = $Collector['SourceTime']; CaseClash = [ordered]@{}; Notes = [System.Collections.Generic.List[object]]::new()
    }
    foreach ($t in $Collector.Tables) {
        $buffer.Declared[$t] = $t
        $buffer.Rows[$t] = [System.Collections.Generic.List[object]]::new(); $buffer.Counts[$t] = 0; $buffer.Flushed[$t] = 0
    }

    $result = @{ outcome = 'Done'; error = $null; errorCode = $null; status = $null; caseClash = @(); notes = @(); retryAfterSec = $null; disposition = $null; resetState = $false; rows = @{}; counts = @{} }
    $previous = $script:Buffer
    $script:Buffer = $buffer
    try {
        $null = & $Collector['_Block'] -Item $Item -Context $Context          # the output stream is ignored
    }
    catch {
        $o = $null
        $reset = Find-MggResetRequest $_.Exception
        if ($reset) {
            # Reset-MggState: the engine clears the state of the feed and ends the load as Failed (delta collectors only)
            if ($Collector.Shape -ceq 'delta') { $result.resetState = $true; $result.outcome = 'Fail'; $result.error = [string]$reset.Message }
            else { $result.outcome = 'Error'; $result.error = 'Reset-MggState is for delta collectors' }
            $o = @{ outcome = $result.outcome; error = $result.error; retryAfterSec = $null }
        }
        elseif (Get-Command Get-MggOutcome -ErrorAction SilentlyContinue) { $o = Get-MggOutcome -ErrorRecord $_ }
        if ($o -and $o.outcome -in 'Fail', 'Retry', 'Error') {
            $result.outcome = [string]$o.outcome; $result.error = $o.error; $result.retryAfterSec = $o.retryAfterSec; $result.disposition = $o['disposition']; $result.errorCode = $o['errorCode']; $result.status = $o['status']
        }
        else { $result.outcome = 'Error'; $result.error = $_.Exception.Message }
        if (-not $result.error) { $result.error = $_.Exception.Message }
    }
    finally { $script:Buffer = $previous }
    $result.notes = @($buffer.Notes.ToArray())
    $result.caseClash = @($buffer.CaseClash.GetEnumerator() | ForEach-Object { @{ name = [string]$_.Value.name; count = [int]$_.Value.count } })

    foreach ($t in $Collector.Tables) {
        if ($result.outcome -eq 'Done') { $result.rows[$t] = $buffer.Rows[$t].ToArray(); $result.counts[$t] = $buffer.Counts[$t] }
        else                            { $result.rows[$t] = @();                        $result.counts[$t] = $buffer.Flushed[$t] }
    }
    $result
}

Export-ModuleMember -Function ConvertTo-MggRowFromObject, Test-MggScalarValue, ConvertFrom-MggKeysSpec, Get-MggKeyValue, Read-MggCollectorFile, Write-MggRow, Write-MggNote, Set-MggRowField, Test-MggShrink, Invoke-MggUriSweep, Invoke-MggCollectorItem, Reset-MggState, Test-MggDeltaExpired
