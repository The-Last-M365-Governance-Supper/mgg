# SQL dialect of the Grafana generator: SQLite. One small function per construct, so a second dialect (SQL Server) is a second file with the same function names.
# Nothing else in the generator writes SQL text of its own. Dot-sourced.
$script:PdDialect = 'sqlite'
function PdSqlIdent([string]$Name) { if ($Name -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "not a plain identifier: '$Name'" }; '"' + $Name + '"' }
function PdSqlAlias([string]$Text) { '"' + $Text.Replace('"', '""') + '"' }
function PdSqlLiteral($Value) {
    if ($null -eq $Value) { return 'NULL' }
    if ($Value -is [bool]) { return $(if ($Value) { '1' } else { '0' }) }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) { return ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $Value)) }
    "'" + ([string]$Value).Replace("'", "''") + "'"
}
# $When: a condition inside the aggregate (conditional aggregation), so that the rows of the view can be counted before the fixed conditions apply (a filter that matches nothing)
function PdSqlAggregate([string]$Agg, [string]$Column, [string]$When = '') {
    $c = $(if ($Column) { PdSqlIdent $Column } else { '' })
    $x = $(if ($When -and $c) { "CASE WHEN $When THEN $c END" } else { $c })
    switch ($Agg) {
        'count'    { if ($When) { "COUNT(CASE WHEN $When THEN 1 END)" } else { 'COUNT(*)' } }
        'distinct' { "COUNT(DISTINCT $x)" }
        'sum'      { "SUM($x)" }
        'min'      { "MIN($x)" }
        'max'      { "MAX($x)" }
        'value'    { "MAX($x)" }
        default    { throw "unknown aggregate '$Agg'" }
    }
}
function PdSqlAny([string[]]$Conditions) { '(' + (@($Conditions) -join ' OR ') + ')' }
function PdSqlConditionTree($W) {
    if ($W.Contains('Any')) { PdSqlAny @(@($W.Any) | ForEach-Object { PdSqlConditionTree $_ }) } else { PdSqlCondition ([string]$W.Column) ([string]$W.Op) $W.Value }
}
function PdSqlCondition([string]$Column, [string]$Op, $Value) {
    $c = PdSqlIdent $Column
    switch ($Op) {
        'eq' { "$c = $(PdSqlLiteral $Value)" }
        'ne' { "$c <> $(PdSqlLiteral $Value)" }
        'gt' { "$c > $(PdSqlLiteral $Value)" }
        'ge' { "$c >= $(PdSqlLiteral $Value)" }
        'lt' { "$c < $(PdSqlLiteral $Value)" }
        'le' { "$c <= $(PdSqlLiteral $Value)" }
        'in' { "$c IN (" + ((@($Value) | ForEach-Object { PdSqlLiteral $_ }) -join ', ') + ')' }
        'empty'  { "($c IS NULL OR $c = '')" }
        'filled' { "($c IS NOT NULL AND $c <> '')" }
        default { throw "unknown operator '$Op'" }
    }
}
# a dashboard variable chosen in the page: All means no condition ('*' is the all value of the variable, with its quotes, as the house pattern wants)
function PdSqlFilterByVariable([string]$Column, [string]$Variable) { "('*' IN (`${$Variable`:sqlstring}) OR $(PdSqlIdent $Column) IN (`${$Variable`:sqlstring}))" }
function PdSqlWhere([string[]]$Conditions) { $c = @($Conditions | Where-Object { $_ }); if ($c.Count) { ' WHERE ' + ($c -join ' AND ') } else { '' } }
function PdSqlDate([string]$Expr) { "substr($Expr, 1, 10)" }
function PdSqlDateTime([string]$Expr) { "substr(replace($Expr, 'T', ' '), 1, 16)" }
function PdSqlRoundDownOne([string]$Expr) { "(CAST(($Expr) * 10 AS INTEGER) / 10.0)" }
function PdSqlEmptyAs([string]$Expr, $Value) { "COALESCE($Expr, $(PdSqlLiteral $Value))" }
function PdSqlZeroIsEmpty([string]$Expr) { "NULLIF($Expr, 0)" }
function PdSqlConcat([string[]]$Parts) { $Parts -join ' || ' }
function PdSqlThousands([string]$Expr) { "printf('%,d', CAST(ROUND($Expr) AS INTEGER))" }
function PdSqlOrderTerm([string]$Column, [string]$Order, [bool]$EmptyLast) {
    $dir = if ($Order -eq 'desc') { 'DESC' } else { 'ASC' }
    $c = PdSqlIdent $Column
    if ($EmptyLast) { "($c IS NULL), $c $dir" } else { "$c $dir" }
}
function PdSqlOrderAlias([string]$Alias, [string]$Order) { (PdSqlAlias $Alias) + ' ' + $(if ($Order -eq 'desc') { 'DESC' } else { 'ASC' }) }
function PdSqlLimit([int]$N) { " LIMIT $N" }
function PdSqlValuesList([object[]]$Rows) { 'VALUES ' + ((@($Rows) | ForEach-Object { '(' + ((@($_) | ForEach-Object { PdSqlLiteral $_ }) -join ', ') + ')' }) -join ', ') }
# the distinct non-empty units of the valued rows of several (view, column, unit column, conditions) sources
function PdSqlDistinctUnits([object[]]$Sources) {
    # Sources of one view and one unit column are ONE read of that view (a statement never names a view twice): the rows that count are those of any of them.
    $groups = [ordered]@{}
    foreach ($s in @($Sources)) { $k = "$($s.View)|$($s.Unit)"; if (-not $groups.Contains($k)) { $groups[$k] = @() }; $groups[$k] += , $s }
    # UNION makes the units of several reads distinct; one read alone has to say DISTINCT itself (else every row counts as a unit of its own)
    $one = $(if ($groups.Count -eq 1) { 'DISTINCT ' } else { '' })
    (@($groups.Keys) | ForEach-Object { PdSqlUnitRead $one @($groups[$_]) }) -join ' UNION '
}
# one read of a view for the units of its valued rows; several sources of the view: their conditions (each with its column not empty) are ORed, or, when the conditions are the same, only the columns are
function PdSqlUnitRead([string]$Distinct, [object[]]$Sources) {
    $s0 = $Sources[0]; $unitNotNull = "$(PdSqlIdent $s0.Unit) IS NOT NULL"
    $terms = [System.Collections.Generic.List[string]]::new(); $seen = @{}
    foreach ($s in $Sources) { $t = (@($s.Conditions) + @("$(PdSqlIdent $s.Column) IS NOT NULL")) -join ' AND '; if (-not $seen.ContainsKey($t)) { $seen[$t] = 1; $terms.Add($t) } }
    $head = "SELECT $Distinct$(PdSqlIdent $s0.Unit) AS U FROM $(PdSqlIdent $s0.View)"
    if ($terms.Count -eq 1) { return $head + (PdSqlWhere (@($s0.Conditions) + @("$(PdSqlIdent $s0.Column) IS NOT NULL", $unitNotNull))) }
    $condText = @($Sources | ForEach-Object { (@($_.Conditions) -join ' AND ') } | Select-Object -Unique)
    if ($condText.Count -eq 1) {
        $cols = @($Sources | ForEach-Object { "$(PdSqlIdent $_.Column) IS NOT NULL" } | Select-Object -Unique)
        return $head + (PdSqlWhere (@($s0.Conditions) + @($(if ($cols.Count -gt 1) { '(' + ($cols -join ' OR ') + ')' } else { $cols[0] })) + @($unitNotNull)))
    }
    $head + (PdSqlWhere @($unitNotNull, ('(' + (@($terms | ForEach-Object { "($_)" }) -join ' OR ') + ')')))
}
# a row-wise MIN or MAX that ignores NULL (SQLite's MIN(a, b) is NULL when one of them is): every argument leads one COALESCE over all the arguments, so a NULL is never the one that is compared
function PdSqlRowExtreme([string]$Fn, [string[]]$Items) {
    $a = @($Items); if ($a.Count -eq 1) { return $a[0] }
    $parts = for ($i = 0; $i -lt $a.Count; $i++) { 'COALESCE(' + ((0..($a.Count - 1) | ForEach-Object { $a[($i + $_) % $a.Count] }) -join ', ') + ')' }
    "$Fn(" + ($parts -join ', ') + ')'
}
# the one-row table a statement joins to test a need ONCE: f0, f1 ... are 1 while the condition holds
function PdSqlFlagTable([string[]]$Conditions) { 'CROSS JOIN (SELECT ' + ((0..(@($Conditions).Count - 1) | ForEach-Object { "$(@($Conditions)[$_]) AS f$_" }) -join ', ') + ') AS nf' }
# --- constructs added for units, strips and notes
function PdSqlValuedUnit([string]$Column, [string]$Unit, [string]$When = '') { $w = $(if ($When) { " AND $When" } else { '' }); if ($Column) { "CASE WHEN $(PdSqlIdent $Column) IS NOT NULL$w THEN $(PdSqlIdent $Unit) END" } elseif ($When) { "CASE WHEN $When THEN $(PdSqlIdent $Unit) END" } else { PdSqlIdent $Unit } }
function PdSqlNumberText([string]$Expr, [string]$Format) { if ($Format -eq 'one') { "printf('%,.1f', $Expr)" } elseif ($Format -eq 'whole') { PdSqlThousands $Expr } else { "CAST($Expr AS TEXT)" } }
# the text of a figure with its unit; the message instead of a figure when the rows hold more than one unit; NULL when there is no figure
function PdSqlFigureWithUnit([string]$Agg, [string]$Format, [string]$ValuedUnit, [string]$Message) {
    "CASE WHEN COUNT(DISTINCT $ValuedUnit) > 1 THEN $(PdSqlLiteral $Message) WHEN $Agg IS NULL THEN NULL ELSE $(PdSqlNumberText $Agg $Format) || COALESCE(' ' || MAX($ValuedUnit), '') END"
}
function PdSqlIf([string]$Cond, [string]$Then, [string]$Else) { "CASE WHEN $Cond THEN $Then ELSE $Else END" }
function PdSqlHasMany([string]$SubQuery) { "(SELECT COUNT(*) > 1 FROM ($SubQuery))" }
function PdSqlScalar([string]$Select) { "($Select)" }
function PdSqlUnitNote([string]$UnitsSql, [string]$Message, [string[]]$NeedWhens = @(), [string]$Gate = '', [string]$Note = '') {
    # the line under a chart: the words of a need that does not hold, else the words of the basis (Gate: NULL while the basis is good), else "more than one currency", else the unit with the partial note beside it
    $w = $(if (@($NeedWhens).Count) { (@($NeedWhens) -join ' ') + ' ' } else { '' })
    $unit = $(if ($Note) { "NULLIF(TRIM(COALESCE(MAX(U), '') || ' ' || COALESCE($Note, '')), '')" } else { 'MAX(U)' })
    $core = "CASE WHEN COUNT(*) > 1 THEN $(PdSqlLiteral $Message) ELSE $unit END"
    if ($w) { $core = "CASE $($w)ELSE $core END" }
    if ($Gate) { $core = "COALESCE($Gate, $core)" }
    "SELECT $core AS $(PdSqlAlias 'Unit') FROM ($UnitsSql)"
}
# the line under a table (a note panel, never a row of the result): "Showing the first N of M rows" when the query cut the list, "M rows in all, scroll for the rest" when the rows
# are more than the table shows without scrolling ($Cap), no row (an empty panel) otherwise
function PdSqlTableNote([string]$FromWhere, [int]$Limit, [int]$Cap, [string]$CutWords, [string]$Note = '', [string]$Separator = ' | ') {
    if (-not $Note) { return "SELECT CASE WHEN M > $Limit THEN 'Showing the first $Limit of ' || M || ' rows' ELSE M || ' ' || $(PdSqlLiteral $CutWords) END AS $(PdSqlAlias 'Rows') FROM (SELECT COUNT(*) AS M FROM $FromWhere) WHERE M > $Cap" }
    # with the sentence of a basis that is not complete: the sentence, a separator, then the cut line when the list is longer than the table shows
    $cut = "CASE WHEN M > $Limit THEN 'Showing the first $Limit of ' || M || ' rows' WHEN M > $Cap THEN M || ' ' || $(PdSqlLiteral $CutWords) END"
    "SELECT COALESCE($Note || CASE WHEN $cut IS NULL THEN '' ELSE $(PdSqlLiteral $Separator) END, '') || COALESCE($cut, '') AS $(PdSqlAlias 'Rows') FROM (SELECT COUNT(*) AS M FROM $FromWhere) WHERE M > $Cap OR $Note IS NOT NULL"
}
# a variable that stands at All ("no filter"), and a filter that is really chosen
function PdSqlIsAll([string]$Variable) { "'*' IN (`${$Variable`:sqlstring})" }
function PdSqlFilterActive([string[]]$Variables) { 'NOT (' + ((@($Variables) | ForEach-Object { PdSqlIsAll $_ }) -join ' AND ') + ')' }
# a detail page: nothing chosen is NOT "everything"; the rows are those of the chosen keys only
function PdSqlFilterStrict([string]$Column, [string]$Variable) { "(NOT $(PdSqlIsAll $Variable) AND $(PdSqlIdent $Column) IN (`${$Variable`:sqlstring}))" }
function PdSqlNotExists([string]$View, [string]$Where) { "NOT EXISTS (SELECT 1 FROM $(PdSqlIdent $View)$Where)" }
function PdSqlWords([string]$Cond, [string]$Words) { "WHEN $Cond THEN $(PdSqlLiteral $Words)" }
function PdSqlCase([string[]]$Whens, [string]$Else) { 'CASE ' + (@($Whens) -join ' ') + " ELSE $Else END" }
function PdSqlSelectLimited([string]$List, [string]$From, [string]$Where, [string]$OrderBy, [int]$Limit) { "SELECT $List FROM $From$Where ORDER BY $OrderBy LIMIT $Limit" }
function PdSqlCte([string]$Name, [string]$Body) { "$Name AS ($Body)" }
function PdSqlVariableOptions([string]$Key, [string]$Label, [string]$View, [string[]]$Conditions) {
    "SELECT DISTINCT $(PdSqlIdent $Key) AS __value, COALESCE($(PdSqlIdent $Label), $(PdSqlIdent $Key)) AS __text FROM $(PdSqlIdent $View)" + (PdSqlWhere (@("$(PdSqlIdent $Key) IS NOT NULL") + @($Conditions))) + " ORDER BY __text, __value"
}
# --- constructs added for split bars as columns
# the largest single value of the columns over the rows of the statement (its WHERE applies; the row limit does not): a window over the same read, so the view is named once
function PdSqlLargestOf([string[]]$Columns) {
    'MAX(' + (PdSqlRowExtreme 'MAX' @(@($Columns) | ForEach-Object { PdSqlIdent $_ })) + ') OVER ()'
}
function PdSqlShareOf([string]$Part, [string]$Largest) { PdSqlRoundDownOne "100.0 * $Part / NULLIF($Largest, 0)" }
# --- constructs added for a rail with no page, charts with a series, a share or money, and subtotals over all the rows of a group
# a list of rows that has no row (a file whose pages are all hidden has no page for the rail): VALUES with nothing is not SQL
function PdSqlNoRows([int]$Columns) { 'SELECT ' + ((1..$Columns | ForEach-Object { 'NULL' }) -join ', ') + ' WHERE 0' }
function PdSqlExists([string]$View, [string]$Where) { "EXISTS (SELECT 1 FROM $(PdSqlIdent $View)$Where)" }
function PdSqlNot([string]$Cond) { "NOT $Cond" }
function PdSqlPartition([string[]]$Exprs) { $e = @($Exprs | Where-Object { $_ }); if ($e.Count) { 'PARTITION BY ' + ($e -join ', ') } else { '' } }
# the sum of an aggregate over the groups of a grouped query that share $PartitionBy (all the groups when it is empty): the total a share is taken of, and the size a category is sorted by
function PdSqlTotalOver([string]$Agg, [string[]]$PartitionBy) { "SUM($Agg) OVER ($(PdSqlPartition $PartitionBy))" }
function PdSqlShareOfTotal([string]$Agg, [string[]]$PartitionBy) { PdSqlShareOf $Agg (PdSqlTotalOver $Agg $PartitionBy) }
function PdSqlOrderExpr([string]$Expr, [string]$Order) { $Expr + ' ' + $(if ($Order -eq 'desc') { 'DESC' } else { 'ASC' }) }
# on every row of a list, an aggregate over ALL the rows that share the group columns (computed before the list is cut by LIMIT)
function PdSqlGroupAggregate([string]$Agg, [string]$Column, [string[]]$GroupColumns) {
    $over = "OVER ($(PdSqlPartition @($GroupColumns | ForEach-Object { PdSqlIdent $_ })))"
    switch ($Agg) {
        'count' { "COUNT(*) $over" }
        'sum'   { "SUM($(PdSqlIdent $Column)) $over" }
        'min'   { "MIN($(PdSqlIdent $Column)) $over" }
        'max'   { "MAX($(PdSqlIdent $Column)) $over" }
        default { throw "unknown subtotal '$Agg'" }
    }
}
# the rows of a group hold more than one value of a column (two currencies)
function PdSqlGroupMixed([string]$Column, [string[]]$GroupColumns) {
    $over = "OVER ($(PdSqlPartition @($GroupColumns | ForEach-Object { PdSqlIdent $_ })))"
    "MIN($(PdSqlIdent $Column)) $over <> MAX($(PdSqlIdent $Column)) $over"
}
function PdSqlNullWhen([string[]]$Conds, [string]$Else) { PdSqlCase @(@($Conds) | ForEach-Object { "WHEN $_ THEN NULL" }) $Else }
function PdSqlWordsOnly([string[]]$Whens, [string]$Alias, [string]$Else = '') { if (@($Whens).Count) { "SELECT CASE $(@($Whens) -join ' ')$(if ($Else) { ' ELSE ' + $Else }) END AS $(PdSqlAlias $Alias)" } else { "SELECT $Else AS $(PdSqlAlias $Alias)" } }
# --- what a figure rests on: the default need (kept tables Mgg_ViewBasis and Mgg_ViewFeedState are TABLES, so a statement may read them more than once)
# the main feed of a view of Mgg_ViewBasis (alias b) is not complete: a missing main feed leaves no figure to show
function PdSqlBasisMainMissing { "EXISTS (SELECT 1 FROM $(PdSqlIdent $script:PdFeedStateTable) AS f WHERE f.$(PdSqlIdent 'View') = b.$(PdSqlIdent 'View') AND f.$(PdSqlIdent 'Pack') = b.$(PdSqlIdent 'Pack') AND f.$(PdSqlIdent 'Role') = 'main' AND f.$(PdSqlIdent 'Collected') <> 'complete')" }
function PdSqlBasisViews([string[]]$Views) { "b.$(PdSqlIdent 'View') IN (" + ((@($Views) | ForEach-Object { PdSqlLiteral $_ }) -join ', ') + ')' }
# the words of the worst basis of the views: NULL while every view is complete or partial with its main feed read. Form 'sentence': the Sentence of the basis row (a tile); Form 'feeds': "not collected: " and the feeds
# in words (a table or a chart); a view whose main feed is only read in part says "partial: " and the feeds
# the SHORT words of the worst basis of the views (two or three words, the Short column of Mgg_ViewBasis): NULL while every view is complete, or partial with its main feed read (the figure stays).
# This is what a tile says, and what gates the rows of a table and a chart.
function PdSqlBasisWords([string[]]$Views) {
    $b = "b.$(PdSqlIdent 'Basis')"; $s = "b.$(PdSqlIdent 'Short')"
    "(SELECT COALESCE(MAX(CASE WHEN $b = 'not collected' THEN $s END), MAX(CASE WHEN $b = 'partial' AND $(PdSqlBasisMainMissing) THEN $s END)) FROM $(PdSqlIdent $script:PdBasisTable) AS b WHERE $(PdSqlBasisViews $Views))"
}
# the full sentence of the worst basis that is not complete (the line under a table or a chart); NULL while complete
function PdSqlBasisDescribe([string[]]$Views) {
    "(SELECT COALESCE(MAX(CASE WHEN b.$(PdSqlIdent 'Basis') = 'not collected' THEN b.$(PdSqlIdent 'Sentence') END), MAX(CASE WHEN b.$(PdSqlIdent 'Basis') = 'partial' THEN b.$(PdSqlIdent 'Sentence') END)) FROM $(PdSqlIdent $script:PdBasisTable) AS b WHERE $(PdSqlBasisViews $Views))"
}
# the text a hidden variable puts after a title: the separator and the short words in lower case while a view is not collected or partly collected, an EMPTY text while all are complete (no dangling separator)
function PdSqlBasisTitleTail([string[]]$Views, [string]$Separator, [string]$MarkWhen = '') {
    $b = "b.$(PdSqlIdent 'Basis')"; $s = "lower(b.$(PdSqlIdent 'Short'))"
    "COALESCE((SELECT COALESCE(MAX(CASE WHEN $b = 'not collected' THEN $(PdSqlLiteral $Separator) || $s END), MAX(CASE WHEN $b = 'partial' THEN $(PdSqlLiteral $Separator) || $s END)) FROM $(PdSqlIdent $script:PdBasisTable) AS b WHERE $(PdSqlBasisViews $Views))$(if ($MarkWhen) { ", CASE WHEN $MarkWhen THEN $(PdSqlLiteral ($Separator + 'partly collected')) END" }), '')"
}
# the text a hidden variable puts BEFORE the title of a tile: the short mark and the separator while a basis is partial (the figure stays and the mark is its warning: a narrow tile cuts a tail), empty otherwise;
# a tile over a basis that is not collected says it in its value and needs no mark
# $Skip (a SQL condition, optional): while it holds the tile's value is WORDS, and words carry no mark: the head is then empty
function PdSqlBasisTitleHead([string[]]$Views, [string]$Mark, [string]$Separator, [string]$Skip = '', [string]$MarkWhen = '') {
    $head = "(SELECT MAX(CASE WHEN b.$(PdSqlIdent 'Basis') = 'partial' THEN $(PdSqlLiteral ($Mark + $Separator)) END) FROM $(PdSqlIdent $script:PdBasisTable) AS b WHERE $(PdSqlBasisViews $Views))"
    if ($MarkWhen) { $head = "CASE WHEN $MarkWhen THEN $(PdSqlLiteral ($Mark + $Separator)) ELSE $head END" }
    if ($Skip) { $head = "CASE WHEN $Skip THEN NULL ELSE $head END" }
    "COALESCE($head, '')"
}
# the title head and tail of a visual that has no basis of its own but a Mark need: the partial mark (a tile) or ' · partly collected' (a table, chart, strip) while a kept row meets the condition; empty otherwise
function PdSqlMarkTitleHead([string]$MarkWhen, [string]$Mark, [string]$Separator, [string]$Skip = '') { $c = $(if ($Skip) { "CASE WHEN $Skip THEN NULL WHEN $MarkWhen THEN $(PdSqlLiteral ($Mark + $Separator)) END" } else { "CASE WHEN $MarkWhen THEN $(PdSqlLiteral ($Mark + $Separator)) END" }); "COALESCE($c, '')" }
function PdSqlMarkTitleTail([string]$MarkWhen, [string]$Separator) { "COALESCE(CASE WHEN $MarkWhen THEN $(PdSqlLiteral ($Separator + 'partly collected')) END, '')" }
# the text a hidden variable puts after a description: the separator and the full sentence of the worst basis that is not complete, EMPTY while all are complete
function PdSqlBasisSentenceTail([string[]]$Views, [string]$Separator) {
    $b = "b.$(PdSqlIdent 'Basis')"; $s = "b.$(PdSqlIdent 'Sentence')"
    "COALESCE((SELECT COALESCE(MAX(CASE WHEN $b = 'not collected' THEN $(PdSqlLiteral $Separator) || $s END), MAX(CASE WHEN $b = 'partial' THEN $(PdSqlLiteral $Separator) || $s END)) FROM $(PdSqlIdent $script:PdBasisTable) AS b WHERE $(PdSqlBasisViews $Views)), '')"
}
# the text a hidden variable puts at the start of a title: the coloured circle of the state of a status topic and a space, empty while the topic has no state
function PdSqlStateDot([string]$StatusView, [string]$Topic, $Dots) {
    $w = @(foreach ($k in $Dots.Keys) { "WHEN $(PdSqlLiteral $k) THEN $(PdSqlLiteral ($Dots[$k] + ' '))" }) -join ' '
    "COALESCE((SELECT CASE $(PdSqlIdent 'State') $w END FROM $(PdSqlIdent $StatusView)" + (PdSqlWhere @(PdSqlCondition 'Topic' 'eq' $Topic)) + "), '')"
}
# the coloured circle of a state, as text (the rail shows the dot only, never the state word)
function PdSqlStateDotCase([string]$Expr, $Dots) {
    $w = @(foreach ($k in $Dots.Keys) { "WHEN $(PdSqlLiteral $k) THEN $(PdSqlLiteral $Dots[$k])" }) -join ' '
    "COALESCE(CASE $Expr $w END, ' ')"
}
# the query of a hidden dashboard variable: one row, the text (empty when there is nothing to say)
function PdSqlVarQuery([string]$Expr) { "SELECT t AS __value, t AS __text FROM (SELECT $Expr AS t)" }# a need that says a column of the row it tested as its words (WordsFrom): the words while a row of $Where does not meet $Holds, NULL while the need holds; $Fallback when the row has no words
function PdSqlNeedWords([string]$View, [string]$Column, [string[]]$Where, [string[]]$Holds, [string]$Fallback, [bool]$Short = $false) {
    # $Short: the typed short words ($Fallback) instead of the column, for a tile that has no room for the sentence
    $said = $(if ($Short) { PdSqlLiteral $Fallback } else { "COALESCE(MAX($(PdSqlIdent $Column)), $(PdSqlLiteral $Fallback))" })
    "(SELECT CASE WHEN COUNT(*) > 0 THEN $said END FROM $(PdSqlIdent $View)" + (PdSqlWhere (@($Where) + @('NOT (' + (@($Holds) -join ' AND ') + ')'))) + ')'
}
# the first of several word sources that has words (each is a scalar that is NULL while its need holds); one source is itself
function PdSqlFirstOf([string[]]$Exprs) { $e = @($Exprs | Where-Object { $_ }); if ($e.Count -eq 0) { '' } elseif ($e.Count -eq 1) { $e[0] } else { 'COALESCE(' + ($e -join ', ') + ')' } }
# the short form of a basis sentence (a text of sentences that end in '. '): the first sentence and, when there are more, how many; the full text is in the description of the visual
function PdSqlSentenceShort([string]$Expr) {
    "(SELECT CASE WHEN t IS NULL OR instr(t, '. ') = 0 THEN t ELSE substr(t, 1, instr(t, '. ')) || ' (and ' || ((length(t) - length(replace(t, '. ', ''))) / 2) || ' more: all in the info mark)' END FROM (SELECT $Expr AS t))"
}
