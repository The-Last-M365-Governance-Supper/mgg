# TileGuard.ps1 - the rule "a figure that rests on a feed that was never read does not read as 0 or as good", shared by tools\Set-MggTileGuards.ps1 (writes it into the hand-made dashboards)
# and tests\Test-TilesNotCollected.ps1 (checks it). Dot-source it. No state, no module.
#
# THE RULE (docs\dashboard-writing.md, "A tile over a feed that was not read"): a stat, gauge or bar gauge panel that reads a report view with a row in the kept table Mgg_ViewBasis asks that table
# which basis the WORST of its views has (worst = 'not collected' over 'partial' over 'complete'). The table is a table, so reading it does not name a view twice.
#   not collected   every column of the row is NULL (the panel shows the no-value text "Not collected", in the neutral colour; never 0, never green)
#   partial         the figure stays; a figure that is exactly 0 becomes the text "Partly collected" (a partly read 0 is not "none"), in the neutral colour (gauges: NULL)
#   complete        the figure as it was
# The mark below ends the text of a guarded query; a panel that has it is not guarded twice.

$script:MggGuardMark = '/* mgg-basis-guard */'
$script:MggTileTypes = @('stat', 'gauge', 'bargauge')
$script:MggNotCollectedText = 'Not collected'
$script:MggPartialText = 'Partly collected'

# Panels that read a view with a basis and still show a TRUE zero or a true text: "<file> / <panel title>" -> the reason. The tool does not guard them and the test accepts a 0 there.
# Every entry is a figure that is not about what a feed read: a count of feeds in a state, of kept results to check, of the packs' own setup.
$script:MggTileAllow = [ordered]@{
    'home-collection.json / Fresh feeds'                 = 'a count of feeds in a state (Home_Freshness): a feed that was never attempted is counted as Never, it is not Fresh, Late or Failing; 0 is the true count, and the Never card beside it says the rest'
    'home-collection.json / Late feeds'                  = 'a count of feeds in a state: a feed that was never attempted is Never, not Late; a true 0 (Test-ZeroFigures allows the same column of Home_Verdict)'
    'home-collection.json / Failing feeds'               = 'a count of feeds in a state: a feed that was never attempted is Never, not Failing; a true 0 (Test-ZeroFigures allows the same column of Home_Verdict)'
    'home-collection.json / Never loaded'                = 'a count of feeds in the state Never: 0 says every feed ran at least once, and that is true or false on the feeds list itself, not on a feed behind it'
    'home-collection.json / Feeds with items to look at' = 'a count of feeds whose ledger lists items to look at (Home_Collection): about the collection itself, not a figure that rests on a feed'
    'home-collection.json / Kept results to check'       = 'a count of kept results that are stale or failed (Home_KeptProblem): about the store itself, not a figure that rests on a feed'
    'home-collection.json / In one sentence'             = 'the verdict of the store (Home_Verdict) says itself which feeds were never loaded and which are failing'
    'home-overview.json / Store status'                  = 'the level of the verdict of the store (Home_Verdict: 0 in order, 1 look, 2 act, 3 no feeds): a status, not a count; it says "look" when a feed was never loaded'
    'home-overview.json / In one sentence'               = 'the verdict of the store (Home_Verdict) says itself which feeds were never loaded and which are failing'
}

function Get-MggTileAllowKey([string]$File, [string]$Title) { "$File / $Title" }

function Get-MggGuardColumns {
    # the names of the columns of a statement, in order: a temporary view in a writable copy of the store says them without running the statement
    param($Store, [string]$Sql)
    $t = $Sql.Trim().TrimEnd(';')
    $null = Invoke-MggNonQuery -Store $Store -Sql "DROP VIEW IF EXISTS temp.mgg_guard_cols"
    $null = Invoke-MggNonQuery -Store $Store -Sql ("CREATE TEMP VIEW mgg_guard_cols AS " + $t + "`n")
    try { @(Invoke-MggQuery -Store $Store -Sql "SELECT name FROM pragma_table_info('mgg_guard_cols') ORDER BY cid" | ForEach-Object { [string]$_.name }) }
    finally { $null = Invoke-MggNonQuery -Store $Store -Sql 'DROP VIEW IF EXISTS temp.mgg_guard_cols' }
}

function New-MggGuardedQuery {
    # -Sql the original; -Columns its column names; -Views the basis views it reads; -Type stat | gauge | bargauge
    param([string]$Sql, [string[]]$Columns, [string[]]$Views, [string]$Type = 'stat')
    $q = $Sql.Trim().TrimEnd(';').TrimEnd()
    $nl = if ($q -match '--') { "`n" } else { '' }
    $names = (@($Views | Sort-Object) | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ', '
    $cols = for ($i = 0; $i -lt $Columns.Count; $i++) {
        $c = '"' + $Columns[$i].Replace('"', '""') + '"'
        if ($Type -eq 'stat') { "CASE WHEN b.w = 2 THEN NULL WHEN b.w = 1 AND q.$c = 0 THEN '$script:MggPartialText' ELSE q.$c END AS $c" }
        else { "CASE WHEN b.w = 2 OR (b.w = 1 AND q.$c = 0) THEN NULL ELSE q.$c END AS $c" }
    }
    "SELECT " + ($cols -join ', ') + " FROM ($q$nl) AS q, (SELECT COALESCE(MAX(CASE `"Basis`" WHEN 'not collected' THEN 2 WHEN 'partial' THEN 1 ELSE 0 END), 0) AS w FROM Mgg_ViewBasis WHERE `"View`" IN ($names)) AS b $script:MggGuardMark"
}

function Get-MggBasisViews {
    # the views a statement names that have a row in Mgg_ViewBasis (canonical spelling), given the catalogue of views and the names with a basis row
    param([string]$Sql, [string[]]$Catalogue, [string[]]$WithBasis)
    # a name with a basis row can be a view or a kept table (a kept copy of a view): both count as "read"
    $m = Get-MggViewMentions -Sql $Sql -Views @(@($Catalogue) + @($WithBasis) | Select-Object -Unique)
    $set = @{}; foreach ($b in $WithBasis) { $set[$b.ToLowerInvariant()] = $b }
    @($m.Keys | Where-Object { $set.ContainsKey(([string]$_).ToLowerInvariant()) } | ForEach-Object { $set[([string]$_).ToLowerInvariant()] } | Sort-Object)
}

function Get-MggTileSkipReason {
    # why a tile query is not guarded although it reads a view with a basis; $null = it is guarded
    param([string]$Sql, [string[]]$Views = @())
    if (@($Views).Count -and -not @($Views | Where-Object { $_ -notmatch '_(Verdict|Status|PackStatus)$' }).Count) { return 'status view (<Pack>_Verdict, _Status, _PackStatus): it says its own state in words and NULL, never 0 (tests\Test-ZeroFigures.ps1); the sentence must stay readable' }
    if ($Sql -match '(?s)FROM tot WHERE M > \d+\s*$') { return 'row-count footer: no row at all when nothing is listed' }
    if ($Sql -match '(?i)\bAS time\b') { return 'history line (sparkline): a time series, no figure' }
    $null
}

function Get-MggGuardWorstSql {
    # the worst basis of the views as a scalar sub-select: 0 complete, 1 partial, 2 not collected (a view with no row counts as complete)
    param([string[]]$Views)
    $names = (@($Views | Sort-Object) | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ', '
    "(SELECT COALESCE(MAX(CASE `"Basis`" WHEN 'not collected' THEN 2 WHEN 'partial' THEN 1 ELSE 0 END), 0) FROM Mgg_ViewBasis WHERE `"View`" IN ($names))"
}

function New-MggGuardedRankedList {
    # gauges and bar gauges that list the top rows of a ranking and end with a placeholder row ("No X", 0) when the list is empty. The rows are kept in their own order:
    # not collected = no row at all; partial = the ranked rows whose value is not 0 (never the placeholder or a 0 bar: a partly read "no X" or "0 used" is not known); complete = as it was. $null when the text has none of the two known shapes.
    param([string]$Sql, [string[]]$Views, [string[]]$Columns)
    $w = Get-MggGuardWorstSql $Views
    $vc = '"' + $Columns[-1].Replace('"', '""') + '"'
    $q = $Sql.Trim().TrimEnd(';').TrimEnd()
    $m = [regex]::Match($q, '(?s)^(?<head>WITH r AS MATERIALIZED \(.*\))\s*SELECT\s+\*\s+FROM\s+r\s+UNION\s+ALL\s+(?<ph>SELECT\s.+?)\s+WHERE\s+NOT\s+EXISTS\s+\(SELECT\s+1\s+FROM\s+r\)$')
    if ($m.Success) { return ($m.Groups['head'].Value + "`nSELECT * FROM r WHERE $w = 0 OR ($w = 1 AND r.$vc <> 0)`nUNION ALL`n" + $m.Groups['ph'].Value + "`nWHERE NOT EXISTS (SELECT 1 FROM r) AND $w = 0 " + $script:MggGuardMark) }
    $m = [regex]::Match($q, '(?s)^(?<body>SELECT CASE WHEN c\.Sku IS NULL .*?)\s+ORDER BY c\.Rn$')
    if ($m.Success) { return ($m.Groups['body'].Value + " WHERE $w = 0 OR ($w = 1 AND c.Sku IS NOT NULL) ORDER BY c.Rn " + $script:MggGuardMark) }
    $null
}