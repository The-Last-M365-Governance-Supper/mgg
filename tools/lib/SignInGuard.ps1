# The static guard for the owner's rule of 24 December 2026 (docs\field-guide\report-identity.md, "The sign-in date"): a person's last sign-in date is collected and shown as a plain fact and
# NOTHING reads it: no count, state, band, colour, sort, join, aggregate, finding or rule. Used by tests\Test-SignInGuard.ps1 and tests\Test-NoClock.ps1.
#
# What counts as a person's sign-in: any identifier (a column, an alias, a quoted label) that is a camel-case SignIn name (LastSignIn, LastSignInDateTime, DaysSinceSignIn, LastSignInUtc ...) or that
# starts like one when case and punctuation are ignored (signin..., lastsignin..., lastnoninteractive..., lastsuccessful..., dayssincesignin...), and the table Entra_UserSignInActivity.
# What does not: the sign-in activity of an APPLICATION (a service principal is an object, not a person): the table Entra_AppSignInActivity, and the whole Apps pack, which must never read the person's table.
# THE MARKER of a look-up or export view: its name ends in _Person, _Lookup or _Export. Only such a view (and a dashboard query that reads one) may carry a sign-in column, and only as a PLAIN SELECTED COLUMN:
#   in the select list, not in a CASE, a WHERE, a GROUP BY, an ORDER BY, a HAVING, a join condition, an aggregate or any expression; only the display functions substr, replace, coalesce, nullif and ifnull may wrap it,
#   and then the select item must end in AS <an alias that is itself a sign-in name>, so that the derived column stays recognisable to this guard everywhere it is used.

$script:MggSignInDisplayFns = @('substr', 'replace', 'coalesce', 'nullif', 'ifnull')
$script:MggSignInKeywords = @('select', 'from', 'where', 'group', 'order', 'having', 'on', 'using', 'union', 'except', 'intersect', 'limit', 'offset', 'values', 'in', 'as', 'and', 'or', 'not', 'is', 'case', 'when', 'then', 'else', 'end',
    'between', 'like', 'glob', 'exists', 'join', 'left', 'inner', 'cross', 'by', 'all', 'distinct', 'over', 'partition', 'collate', 'asc', 'desc', 'with', 'materialized', 'null')

function Get-MggSqlTokens([string]$Sql) {
    # comments dropped; strings and ${variables} are one token each; "quoted" names keep their text; everything else is a word, a number or one punctuation mark
    $toks = [System.Collections.Generic.List[object]]::new()
    $rx = [regex]::new("'(?:[^']|'')*'|`"(?:[^`"]|`"`")*`"|--[^\r\n]*|/\*.*?\*/|\$\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*|\d+(?:\.\d+)?|\|\||<=|>=|<>|!=|==|[^\s]", [Text.RegularExpressions.RegexOptions]::Singleline)
    foreach ($m in $rx.Matches($Sql)) {
        $v = $m.Value
        if ($v.StartsWith('--') -or $v.StartsWith('/*')) { continue }
        if ($v.StartsWith("'") -or $v.StartsWith('${')) { $toks.Add(@{ T = 's'; V = $v }) }
        elseif ($v.StartsWith('"')) { $toks.Add(@{ T = 'q'; V = $v.Substring(1, $v.Length - 2).Replace('""', '"') }) }
        elseif ($v -match '^[A-Za-z_]') { $toks.Add(@{ T = 'w'; V = $v }) }
        elseif ($v -match '^\d') { $toks.Add(@{ T = 'n'; V = $v }) }
        else { $toks.Add(@{ T = 'p'; V = $v }) }
    }
    , $toks
}

function Test-MggSignInName([string]$Name, [bool]$Quoted = $false) {
    # a quoted label ("Last sign-in") is a sign-in name only when it is a label of the date itself; a label like "Sign-in protection" is about the method, not the date
    if (-not $Quoted -and $Name -cmatch 'Sign_?In') { return $true }
    $n = ($Name.ToLowerInvariant() -replace '[^a-z0-9]', '')
    $starts = if ($Quoted) { @('lastsignin', 'lastinteractive', 'lastnoninteractive', 'lastsuccessful', 'dayssincesignin') } else { @('signin', 'lastsignin', 'lastnoninteractive', 'lastsuccessful', 'dayssincesignin', 'noninteractivesignin', 'successfulsignin') }
    foreach ($p in $starts) { if ($n.StartsWith($p)) { return $true } }
    $n.Contains('signindatetime')
}
function Test-MggPersonSignInTable([string]$Name) { $Name -match '(?i)^Entra_UserSignInActivity(_Current|_Wide)?$' }
function Test-MggAppSignInTable([string]$Name) { $Name -match '(?i)^Entra_AppSignInActivity(_Current|_Wide)?$' }
function Test-MggMarkedViewName([string]$Name) { $Name -match '(?i)_(Person|Lookup|Export)$' }

# Breaches of one SQL text (a view body or a dashboard query). -Marked: the text is a look-up or export view (or reads one): a sign-in column may be selected plainly. Returns strings; empty = clean.
function Find-MggSignInBreaches([string]$Sql, [bool]$Marked, [string]$Where = '') {
    $b = [System.Collections.Generic.List[string]]::new()
    $t = Get-MggSqlTokens $Sql
    $usesApp = $false; foreach ($x in $t) { if ($x.T -eq 'w' -and (Test-MggAppSignInTable $x.V)) { $usesApp = $true } }
    $stack = [System.Collections.Generic.List[hashtable]]::new()
    $stack.Add(@{ Kind = 'sub'; Clause = 'none'; Case = 0; Name = ''; ItemStart = 0 })
    $upper = { param($i) if ($i -ge 0 -and $i -lt $t.Count -and $t[$i].T -eq 'w') { $t[$i].V.ToLowerInvariant() } else { '' } }
    for ($i = 0; $i -lt $t.Count; $i++) {
        $x = $t[$i]; $top = $stack[$stack.Count - 1]
        if ($x.T -eq 'p') {
            if ($x.V -eq '(') {
                $nx = & $upper ($i + 1); $pv = & $upper ($i - 1)
                if ($nx -in 'select', 'with') {
                    # a CTE (AS, MATERIALIZED), a derived table (FROM, JOIN, a comma in the FROM clause) or the whole statement is a source of rows; any other sub-select is a scalar subquery inside an expression
                    $scalar = -not ($i -eq 0 -or $pv -in 'as', 'materialized', 'from', 'join' -or ($pv -eq ',' -and $top.Clause -in 'from', 'none') -or ($pv -eq '(' -and $top.Kind -eq 'sub'))
                    $stack.Add(@{ Kind = 'sub'; Clause = 'none'; Case = 0; Name = ''; ItemStart = $i + 1; Scalar = $scalar })
                }
                elseif ($i -gt 0 -and $t[$i - 1].T -eq 'w' -and $pv -notin $script:MggSignInKeywords) { $stack.Add(@{ Kind = 'fn'; Clause = 'none'; Case = 0; Name = $pv; ItemStart = 0 }) }
                elseif ($pv -eq 'over') { $stack.Add(@{ Kind = 'fn'; Clause = 'none'; Case = 0; Name = 'over'; ItemStart = 0 }) }
                else { $stack.Add(@{ Kind = 'grp'; Clause = 'none'; Case = 0; Name = ''; ItemStart = 0 }) }
            }
            elseif ($x.V -eq ')') { if ($stack.Count -gt 1) { $stack.RemoveAt($stack.Count - 1) } }
            elseif ($x.V -eq ',' -and $top.Kind -eq 'sub' -and $top.Clause -eq 'select' -and $top.Case -eq 0) { $top.ItemStart = $i + 1 }
            continue
        }
        if ($x.T -ne 'w' -and $x.T -ne 'q') { continue }
        $lw = $x.V.ToLowerInvariant()
        if ($x.T -eq 'w') {
            switch ($lw) {
                'select' { $top.Clause = 'select'; $top.ItemStart = $i + 1; $top.Case = 0; continue }
                'from' { $top.Clause = 'from'; continue }
                'where' { $top.Clause = 'where'; continue }
                'group' { $top.Clause = 'group'; continue }
                'order' { $top.Clause = 'order'; continue }
                'partition' { $top.Clause = 'order'; continue }
                'having' { $top.Clause = 'having'; continue }
                'on' { $top.Clause = 'on'; continue }
                'using' { $top.Clause = 'on'; continue }
                { $_ -in 'union', 'except', 'intersect' } { $top.Clause = 'none'; continue }
                { $_ -in 'limit', 'offset', 'values' } { $top.Clause = 'other'; continue }
                'case' { $top.Case++; continue }
                'end' { if ($top.Case -gt 0) { $top.Case-- }; continue }
            }
            if (Test-MggPersonSignInTable $x.V) { if (-not $Marked) { $b.Add("$Where reads the person's sign-in table $($x.V) outside a look-up or export view") }; continue }
            if (Test-MggAppSignInTable $x.V) { continue }
        }
        elseif (Test-MggPersonSignInTable $x.V) { if (-not $Marked) { $b.Add("$Where reads the person's sign-in table $($x.V) outside a look-up or export view") }; continue }      # a generated page quotes every name: "Entra_UserSignInActivity" is the same table
        if (-not (Test-MggSignInName $x.V ($x.T -eq 'q'))) { continue }
        if ($usesApp) { continue }                                                  # the sign-in activity of an application: an object, not a person
        if ($i -gt 0 -and $t[$i - 1].T -eq 'w' -and $t[$i - 1].V.ToLowerInvariant() -eq 'as') { continue }      # the name an item is given: its uses are checked where it is used
        # where is it? the frames from the top down to the nearest sub-select
        $chain = [System.Collections.Generic.List[hashtable]]::new()
        for ($k = $stack.Count - 1; $k -ge 0; $k--) { $chain.Add($stack[$k]); if ($stack[$k].Kind -eq 'sub') { break } }
        $sub = $chain[$chain.Count - 1]
        $why = $null
        if (-not $Marked) { $why = 'outside a look-up or export view (a view whose name ends in Person, Lookup or Export)' }
        else {
            foreach ($f in $stack) { if ($f.Scalar) { $why = 'inside a scalar subquery (an expression)' } }
            foreach ($f in $chain) {
                if ($f.Kind -eq 'grp') { $why = 'inside an expression' }
                elseif ($f.Kind -eq 'fn' -and $f.Name -notin $script:MggSignInDisplayFns) { $why = "inside the function $($f.Name) (an aggregate or a calculation)" }
                if ($f.Case -gt 0) { $why = 'inside a CASE' }
            }
            if (-not $why -and $sub.Clause -ne 'select') { $why = "in the $($sub.Clause) clause (not the select list)" }
            if (-not $why) {
                # the select item must be the column, optionally wrapped in display functions, ending in AS <a sign-in name>
                $j = $sub.ItemStart; $depth = 0; $hasFn = $false; $alias = $null; $aliasQuoted = $false; $bad = $null
                for (; $j -lt $t.Count; $j++) {
                    $y = $t[$j]
                    if ($y.T -eq 'p') {
                        if ($y.V -eq '(') { $depth++; continue }
                        if ($y.V -eq ')') { if ($depth -eq 0) { break }; $depth--; continue }
                        if ($y.V -eq ',' -and $depth -eq 0) { break }
                        if ($y.V -in '.', ',') { continue }
                        $bad = "the operator $($y.V)"; break
                    }
                    if ($y.T -eq 'w') {
                        $yl = $y.V.ToLowerInvariant()
                        if ($yl -in 'from', 'union', 'except', 'intersect', 'order', 'where', 'group', 'limit') { if ($depth -eq 0) { break } }
                        if ($yl -eq 'as') { if ($j + 1 -lt $t.Count) { $alias = $t[$j + 1].V; $aliasQuoted = ($t[$j + 1].T -eq 'q') }; $j++; continue }
                        if ($yl -eq 'distinct' -or $yl -eq 'null') { continue }
                        if ($yl -in $script:MggSignInKeywords) { $bad = "the keyword $yl"; break }
                        if ($j + 1 -lt $t.Count -and $t[$j + 1].T -eq 'p' -and $t[$j + 1].V -eq '(') { if ($yl -notin $script:MggSignInDisplayFns) { $bad = "the function $yl"; break }; $hasFn = $true }
                    }
                }
                if ($bad) { $why = "in a select item that uses $bad" }
                elseif ($alias -and -not (Test-MggSignInName $alias $aliasQuoted)) { $why = "in a select item renamed to $alias (the sign-in column must keep a sign-in name)" }
                elseif ($hasFn -and -not $alias) { $why = 'wrapped in a function without an AS alias that is a sign-in name' }
            }
        }
        if ($why) { $b.Add("$Where uses the sign-in name $($x.V) $why") }
    }
    @($b | Select-Object -Unique)
}

# The views of a views.sql text: name and body, comments and strings left in (the tokenizer drops them).
function Get-MggViewBodies([string]$Text) {
    $out = [System.Collections.Generic.List[object]]::new()
    $clean = [regex]::Replace($Text, "'(?:[^']|'')*'|--[^\r\n]*", { param($m) if ($m.Value.StartsWith('--')) { '' } else { $m.Value.Replace(';', [string][char]1) } })       # a semicolon in a string or a comment must not end a statement (the string itself stays, for the clock check)
    foreach ($m in [regex]::Matches($clean, '(?is)CREATE VIEW (?:IF NOT EXISTS )?(\w+) AS(.*?);[ \t]*(?:\r?\n|$)')) { $out.Add(@{ Name = $m.Groups[1].Value; Sql = $m.Groups[2].Value }) }
    , $out
}

# Every SQL text of a dashboard file (panel queries and variable queries), each once.
function Get-MggDashboardQueries($Json) {
    $found = [System.Collections.Generic.List[string]]::new()
    $walk = $null
    $walk = {
        param($o)
        if ($null -eq $o) { return }
        if ($o -is [string]) { return }
        if ($o -is [System.Collections.IEnumerable] -and $o -isnot [System.Collections.IDictionary] -and $o -isnot [pscustomobject]) { foreach ($e in $o) { & $walk $e }; return }
        if ($o -is [pscustomobject]) {
            foreach ($p in $o.PSObject.Properties) {
                if ($p.Name -in 'queryText', 'rawQueryText', 'rawSql') { if ($p.Value -is [string] -and $p.Value.Trim()) { $found.Add([string]$p.Value) } }
                elseif ($p.Name -eq 'query' -and $p.Value -is [string] -and $p.Value -match '(?is)^\s*(select|with)\b') { $found.Add([string]$p.Value) }
                else { & $walk $p.Value }
            }
        }
    }
    & $walk $Json
    @($found | Select-Object -Unique)
}

# The clock: SQLite's 'now' (julianday('now'), date('now'), datetime('now'), strftime(..., 'now')), CURRENT_TIMESTAMP, CURRENT_DATE, CURRENT_TIME, unixepoch() without an argument.
function Find-MggClockUses([string]$Sql, [string]$Where = '') {
    $b = [System.Collections.Generic.List[string]]::new()
    $t = Get-MggSqlTokens $Sql
    for ($i = 0; $i -lt $t.Count; $i++) {
        $x = $t[$i]
        if ($x.T -eq 's' -and $x.V -match "(?i)^'now'$") { $b.Add("$Where uses the clock: 'now'") }
        elseif ($x.T -eq 'w' -and $x.V -match '(?i)^CURRENT_(TIMESTAMP|DATE|TIME)$') { $b.Add("$Where uses the clock: $($x.V)") }
        elseif ($x.T -eq 'w' -and $x.V -match '(?i)^(unixepoch|julianday|date|datetime|time|strftime)$' -and $i + 2 -lt $t.Count -and $t[$i + 1].V -eq '(' -and $t[$i + 2].V -eq ')') { $b.Add("$Where uses the clock: $($x.V)()") }
    }
    @($b | Select-Object -Unique)
}
