# ViewDepth.ps1 - how deep is a view: the number of levels of VIEWS beneath it before a table is reached (a kept table or a landing table is level 0).
# The depth counts what the plugin's SQLite counts as nesting: a view inside a view, and a view or a subquery inside a parenthesised subquery (each subquery level around a reference adds one).
# Dot-sourced by tools\Get-MggViewDepth.ps1, tools\Test-MggDashboardQueries.ps1 and the per-pack dashboard tests.
#
# THE RULE (dashboard rules): a view that a dashboard panel reads directly is at most $MaxViewDepth levels above a table. A deeper one is made a kept table (reports\<pack>\kept.txt) or the
# panel reads a kept view. This depth number was the FIRST GUESS at the cause of "VIEWs and/or subqueries nested too deep"; the cause was measured later on a real Grafana and is the CURSOR BUDGET
# at the end of this file (the rule that matters). The depth number stays as a second, coarse guard; every wrapper view adds a level and cursors.
$script:MaxViewDepth = 11      # the deepest view that a panel reads and that the tester has seen load in the real plugin today (Home_PackAction, 13 panels); SQLite documents no such limit, so this is an observed ceiling that stops growth, not a computed one

function Get-MggSelectLevels {
    # For each character index of a SQL text: how many parenthesised SELECT/WITH subqueries it sits in (string literals and quoted names are skipped).
    param([string]$Sql)
    $lv = [int[]]::new($Sql.Length + 1); $stack = [System.Collections.Generic.Stack[bool]]::new(); $cur = 0; $i = 0; $n = $Sql.Length
    while ($i -lt $n) {
        $c = $Sql[$i]
        if ($c -eq "'" -or $c -eq '"') { $q = $c; $lv[$i] = $cur; $i++; while ($i -lt $n) { $lv[$i] = $cur; if ($Sql[$i] -eq $q) { if (($i + 1) -lt $n -and $Sql[$i + 1] -eq $q) { $i += 2; continue }; break }; $i++ }; $i++; continue }
        if ($c -eq '(') {
            $rest = $Sql.Substring($i + 1, [math]::Min(12, $n - $i - 1)).TrimStart()
            $isSel = ($rest -match '^(?i)(SELECT|WITH)\b')
            $stack.Push($isSel); if ($isSel) { $cur++ }
            $lv[$i] = $cur; $i++; continue
        }
        if ($c -eq ')') { $lv[$i] = $cur; if ($stack.Count -gt 0) { if ($stack.Pop()) { $cur-- } }; $i++; continue }
        $lv[$i] = $cur; $i++
    }
    $lv
}

function Get-MggViewChildren {
    # The objects a view's text names after FROM or JOIN that exist in the store and are not a WITH name of the view itself: a list of @{ Name; Levels } where Levels is the number of
    # subquery levels around the reference inside the view (a reference in the top SELECT has 0, one in a subquery 1, ...).
    param([string]$Sql, [System.Collections.Generic.HashSet[string]]$Known)
    $with = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($m in [regex]::Matches($Sql, '(?is)(?:\bWITH\b(?:\s+RECURSIVE)?|,)\s*"?([A-Za-z_]\w*)"?\s*(?:\([^)]*\))?\s*AS\s+(?:NOT\s+)?(?:MATERIALIZED\s*)?\(')) { [void]$with.Add($m.Groups[1].Value) }
    $lv = Get-MggSelectLevels $Sql
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($m in [regex]::Matches($Sql, '(?i)(?:\bFROM|\bJOIN|,)\s+"?([A-Za-z_]\w*)"?')) {
        $nm = $m.Groups[1].Value
        if ($Known.Contains($nm) -and -not $with.Contains($nm)) { $out.Add(@{ Name = $nm; Levels = $lv[$m.Index] }) }
    }
    ,$out
}
function Get-MggViewDepth {
    # -Objects: rows with name, type ('table' | 'view') and sql. Returns a hashtable: lower-case name -> depth (a table 0, a view 1 + the deepest child view; a view over tables only is 1).
    param([Parameter(Mandatory)][object[]]$Objects)
    $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase); foreach ($o in $Objects) { [void]$known.Add([string]$o.name) }
    $by = @{}; foreach ($o in $Objects) { $by[([string]$o.name).ToLowerInvariant()] = $o }
    $memo = @{}
    $visit = $null
    $visit = {
        param([string]$Name, [System.Collections.Generic.HashSet[string]]$Stack)
        $k = $Name.ToLowerInvariant()
        if ($memo.ContainsKey($k)) { return $memo[$k] }
        $o = $by[$k]
        if (-not $o -or [string]$o.type -ne 'view') { return 0 }
        if (-not $Stack.Add($k)) { return 0 }       # a cycle cannot happen in a store; do not loop if the text says so
        $d = 0
        foreach ($c in (Get-MggViewChildren -Sql ([string]$o.sql) -Known $known)) { if ($c.Name.ToLowerInvariant() -ne $k) { $d = [math]::Max($d, $c.Levels + (& $visit $c.Name $Stack)) } else { $d = [math]::Max($d, $c.Levels) } }
        [void]$Stack.Remove($k)
        $memo[$k] = 1 + $d
        $memo[$k]
    }
    $res = @{}
    foreach ($o in $Objects) { $res[([string]$o.name).ToLowerInvariant()] = & $visit ([string]$o.name) ([System.Collections.Generic.HashSet[string]]::new()) }
    $res
}

function Get-MggDashboardViews {
    # Every view or table a dashboard panel reads directly (named after FROM or JOIN in a panel query or a variable query): lower-case name -> list of 'dashboard-file / panel title'.
    param([Parameter(Mandatory)][string]$ReportsPath, [string[]]$KnownObjects, [string]$Report)
    $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase); foreach ($n in $KnownObjects) { [void]$known.Add($n) }
    $res = @{}
    . (Join-Path $PSScriptRoot '..\..\src\lib\Mgg.PackDashboards.ps1')      # the rule: one set per pack (grafana-generated when switched, else grafana)
    $files = @(Get-MggPackDashboardFiles -ReportsPath $ReportsPath -Report $Report -Quiet)
    foreach ($f in $files) {
        $j = $null; try { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -AsHashtable -Depth 100 } catch { continue }
        $walk = $null
        $walk = {
            param($Node, [string]$Title)
            if ($Node -is [System.Collections.IDictionary]) {
                $t = if ($Node['title']) { [string]$Node['title'] } else { $Title }
                foreach ($key in 'queryText', 'rawQueryText') {
                    if ($Node[$key] -is [string] -and $Node[$key]) {
                        $sql = [string]$Node[$key]
                        foreach ($m in [regex]::Matches($sql, '(?i)\b(?:FROM|JOIN)\s+"?([A-Za-z_]\w*)"?')) { $n = $m.Groups[1].Value; if ($known.Contains($n)) { $k = $n.ToLowerInvariant(); if (-not $res.ContainsKey($k)) { $res[$k] = [System.Collections.Generic.List[string]]::new() }; $lab = "$($f.Name) / $t"; if (-not $res[$k].Contains($lab)) { $res[$k].Add($lab) } } }
                    }
                }
                foreach ($v in @($Node.Values)) { & $walk $v $t }
            } elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) { foreach ($v in $Node) { & $walk $v $Title } }
        }
        & $walk $j ''
    }
    $res
}

# ---------------------------------------------------------------- THE CURSOR BUDGET (what the plugin's SQLite really limits)
# Measured on a Grafana (plugin frser-sqlite-datasource 4.1.3, which bundles SQLite 3.54.1): "VIEWs and/or subqueries nested too deep" is raised when a statement's CURSOR count reaches 1000
# while CTEs are expanded. It is a cursor budget per statement, not the depth of views, of expressions or of JSON. SQLite 3.46.1 (the driver of the engine), 3.49.1 and 3.55.0 run the same SQL.
# Every table or view reference, every CTE reference (each one is expanded again), sort and temporary table costs cursors: a heavy view that a query names several times costs its cursors several times.
# $MaxPanelCursors is the budget a panel query may use in the FINAL PLAN of the engine's driver (EXPLAIN, opcodes that open a cursor). Parse-time expansion can be higher than the final plan, so the
# budget leaves at least three times headroom to 1000. A view that many panels, or one query several times, read and that is heavy becomes a kept table (reports\<pack>\kept.txt): a kept table is one cursor.
$script:MaxPanelCursors = 320      # measured after the fixes: the highest panel (home-actions, Actions) uses 306 in the final plan; 320 leaves 3.1 times headroom to the 1000 of the plugin's SQLite

function Get-MggCursorCount {
    # The number of cursors the statement opens in the final plan of the driver the Store belongs to: the opcodes OpenRead, OpenWrite, OpenEphemeral, OpenAutoindex, OpenPseudo and SorterOpen of EXPLAIN.
    # -1 when the statement cannot be explained (it is then reported by the run, not here).
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Sql)
    try {
        $ops = @(Invoke-MggQuery -Store $Store -Sql ('EXPLAIN ' + $Sql))
        @($ops | Where-Object { [string]$_.opcode -in 'OpenRead', 'OpenWrite', 'OpenEphemeral', 'OpenAutoindex', 'OpenPseudo', 'SorterOpen' }).Count
    } catch { -1 }
}
