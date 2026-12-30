# ViewMentions.ps1 - how often does a SQL text name each view of the catalogue. Dot-sourced by tools\Test-MggDashboardsOnSqlite.ps1 and its test.
#
# THE HOUSE RULE: no statement (a view definition or a dashboard panel or variable query) names the same view twice. SQLite 3.54.1 expands a view again at EVERY mention (also inside a
# common table expression, also when MATERIALIZED), and refuses a statement that grows too large with "VIEWs and/or subqueries nested too deep" although other SQLite versions run it.
# A kept table is a table, not a view, and may be named as often as needed: the catalogue is the list of VIEWS only (sqlite_master, type view).
#
# A mention is an identifier of the text, case-insensitive, that is a name of the catalogue: a bare word or a double-quoted word, after comments (/* */ and -- to the end of the line) and
# single-quoted strings are stripped. A word that follows a dot (alias.Column) is a column, not a view, and is not counted.

function Get-MggStrippedSql {
    # the SQL text with comments and single-quoted strings replaced by one space each; double-quoted names are kept (without their quotes)
    param([string]$Sql)
    $sb = [System.Text.StringBuilder]::new(); $i = 0; $n = $Sql.Length
    while ($i -lt $n) {
        $c = $Sql[$i]
        if ($c -eq '/' -and ($i + 1) -lt $n -and $Sql[$i + 1] -eq '*') { $e = $Sql.IndexOf('*/', $i + 2); if ($e -lt 0) { $i = $n } else { $i = $e + 2 }; [void]$sb.Append(' '); continue }
        if ($c -eq '-' -and ($i + 1) -lt $n -and $Sql[$i + 1] -eq '-') { $e = $Sql.IndexOf("`n", $i + 2); if ($e -lt 0) { $i = $n } else { $i = $e + 1 }; [void]$sb.Append(' '); continue }
        if ($c -eq "'") { $i++; while ($i -lt $n) { if ($Sql[$i] -eq "'") { if (($i + 1) -lt $n -and $Sql[$i + 1] -eq "'") { $i += 2; continue }; break }; $i++ }; $i++; [void]$sb.Append(' '); continue }
        if ($c -eq '"') {
            $i++; $name = [System.Text.StringBuilder]::new()
            while ($i -lt $n) { if ($Sql[$i] -eq '"') { if (($i + 1) -lt $n -and $Sql[$i + 1] -eq '"') { [void]$name.Append('"'); $i += 2; continue }; break }; [void]$name.Append($Sql[$i]); $i++ }
            $i++; [void]$sb.Append(' ').Append($name.ToString()).Append(' '); continue
        }
        [void]$sb.Append($c); $i++
    }
    $sb.ToString()
}

function Get-MggViewMentions {
    # -Sql the text; -Views the catalogue (names of views). Returns a hashtable: catalogue name (as the catalogue spells it) -> number of mentions (only names mentioned at least once).
    param([string]$Sql, [string[]]$Views)
    $canon = @{}; foreach ($v in $Views) { $canon[([string]$v).ToLowerInvariant()] = [string]$v }
    $text = Get-MggStrippedSql $Sql
    $text = [regex]::Replace($text, '\$\{[^}]*\}|\$\w+', ' ')      # Grafana variables (${name:format}, $name) are names of variables, not of views
    $out = @{}
    foreach ($m in [regex]::Matches($text, '(?<![\w.$])([A-Za-z_]\w*)')) {
        $k = $m.Groups[1].Value.ToLowerInvariant()
        if ($canon.ContainsKey($k)) { $out[$canon[$k]] = 1 + [int]$out[$canon[$k]] }
    }
    $out
}

function Get-MggRepeatedViews {
    # the views a text names more than once: "Name x N" strings (empty array = clean)
    param([string]$Sql, [string[]]$Views)
    $m = Get-MggViewMentions -Sql $Sql -Views $Views
    @($m.Keys | Where-Object { $m[$_] -gt 1 } | Sort-Object | ForEach-Object { "$_ x $($m[$_])" })
}

function Get-MggDashboardFiles {
    # every shipped dashboard JSON of the tree: reports\<pack>\grafana\*.json, reports\<pack>\grafana-generated\*.json and dashboards\*.json (a file is one when it has panels or templating)
    param([string]$Root)
    $f = [System.Collections.Generic.List[object]]::new()
    foreach ($p in @((Join-Path $Root 'reports\*\grafana*\*.json'), (Join-Path $Root 'dashboards\*.json'))) { foreach ($x in @(Get-ChildItem -Path $p -ErrorAction SilentlyContinue)) { $f.Add($x) } }
    @($f | Sort-Object FullName)
}

function Get-MggDashboardQueries {
    # every query text of one parsed dashboard: @{ Kind = 'panel' | 'variable'; Where; Sql }  (a panel target's rawQueryText; a query variable's query)
    param($Dashboard)
    foreach ($v in @($Dashboard.templating.list)) { if ($v -and $v.type -eq 'query' -and $v.query -is [string] -and $v.query) { [pscustomobject]@{ Kind = 'variable'; Where = "variable $($v.name)"; Sql = [string]$v.query } } }
    foreach ($p in @(Get-GfFlatPanels $Dashboard.panels)) { foreach ($t in @($p.targets)) { if ($t -and $t.rawQueryText) { [pscustomobject]@{ Kind = 'panel'; Where = "panel '$($p.title)'"; Sql = [string]$t.rawQueryText } } } }
}
