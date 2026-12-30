# Grafana generator: a validated page definition -> one dashboard per page (hashtables, ready for ConvertTo-Json).
# SQL comes only from the dialect functions (tools\lib\PageDefSqlite.ps1); colours, heights and fixed words only from tools\lib\PageDefTheme.ps1.
# A visual the generator cannot draw stops the run with an error naming page and visual Id (PdgFail). Dot-source after the theme and the dialect.
function PdgFail([string]$Page, [string]$Id, [string]$Msg) { throw "page '$Page' visual '$Id': $Msg" }
function PdgVar([string]$Dim) { $Dim.ToLowerInvariant() }
function PdgDs { [ordered]@{ type = 'frser-sqlite-datasource'; uid = '${ds}' } }
function PdgTarget([string]$Sql, [string]$Type = 'table', [string[]]$TimeColumns = @()) {
    [ordered]@{ refId = 'A'; datasource = (PdgDs); queryType = $Type; rawQueryText = $Sql; queryText = $Sql; timeColumns = @($TimeColumns) }
}
function PdgGrey { [ordered]@{ type = 'special'; options = [ordered]@{ match = 'null+nan'; result = [ordered]@{ text = '-'; color = $script:PdNoDataColor; index = 0 } } } }
function PdgStateMapping {
    $o = [ordered]@{}; $i = 0
    foreach ($k in $script:PdStates.Keys) { $o[$k] = [ordered]@{ text = $script:PdStates[$k].Glyph; color = $script:PdStates[$k].Color; index = $i++ } }
    [ordered]@{ type = 'value'; options = $o }
}
function PdgThresholds { [ordered]@{ mode = 'absolute'; steps = @([ordered]@{ color = 'text'; value = $null }) } }
function PdgGrid([int]$X, [int]$Y, [int]$W, [int]$H) { [ordered]@{ h = $H; w = $W; x = $X; y = $Y } }
function PdgDesc([string]$Id, [string]$Text) { if ($Text) { "[$Id] $Text" } else { "[$Id]" } }
# hover text: the views the visual reads
function PdgSrc($X) { if ($X.Source) { 'Source: ' + ((@($X.Source) | ForEach-Object { [string]$_ }) -join ', ') } else { '' } }
function PdgHeight($X, [int]$Default) { if ($X.Height) { $script:PdHeights[[string]$X.Height] } else { $Default } }
# format columns 0..12 of the content to Grafana columns (the rail takes the left PdRailWidth; 1.5 columns per format column, rounded half up, so neighbours never overlap)
function PdgX([int]$Col12) { $script:PdRailWidth + [int][Math]::Floor($Col12 * $script:PdContentWidth / 12.0 + 0.5) }

function New-PdgStatPanel([string]$Title, [string]$Desc, [string]$Sql, $Grid, [string]$Unit, $Decimals, [string]$NoValue, [string]$EmptyText, [bool]$Text = $false, [bool]$AllFields = $false) {
    $d = [ordered]@{ unit = $Unit }
    if ($null -ne $Decimals) { $d.decimals = $Decimals }
    $d.noValue = $NoValue; $d.color = [ordered]@{ mode = 'thresholds' }; $d.thresholds = (PdgThresholds)
    $g = PdgGrey; $g.options.result.text = $EmptyText; $d.mappings = @($g)
    $opt = [ordered]@{ reduceOptions = [ordered]@{ values = $false; fields = $(if ($Text -or $AllFields) { '/.*/' } else { '' }); calcs = @('lastNotNull') }; orientation = 'auto'; textMode = 'value'; colorMode = 'value'; graphMode = 'none'; justifyMode = 'center'; wideLayout = $true }
    # every stat has a size: without one Grafana scales the value to fill the panel
    $opt.text = [ordered]@{ valueSize = $(if ($Text) { $script:PdSentenceSize } else { $script:PdTileValueSize }) }
    [ordered]@{ type = 'stat'; title = $Title; description = $Desc; datasource = (PdgDs); gridPos = $Grid; targets = @(PdgTarget $Sql); fieldConfig = [ordered]@{ defaults = $d; overrides = @() }; options = $opt }
}
function New-PdgTablePanel([string]$Title, [string]$Desc, [string]$Sql, $Grid, $Overrides, [bool]$Header = $true, [string]$CellHeight = 'sm', [string]$NoValue = '-') {
    $d = [ordered]@{ unit = 'locale'; decimals = 0; noValue = $NoValue
        custom = [ordered]@{ align = 'auto'; filterable = $false; cellOptions = [ordered]@{ type = 'auto'; wrapText = $true }; minWidth = 60 }
        color = [ordered]@{ mode = 'thresholds' }; thresholds = (PdgThresholds) }
    # an empty cell of a row that exists is a dash, never the no-value text of the panel: that text ("no rows", "nothing matches", "nothing to show") belongs to a table with no row. The override comes first, so a later override of a field (the rail) still wins.
    $cell = [ordered]@{ matcher = [ordered]@{ id = 'byRegexp'; options = '.*' }; properties = @((PdgProp 'noValue' $script:PdTexts.CellNoValue)) }
    [ordered]@{ type = 'table'; title = $Title; description = $Desc; datasource = (PdgDs); gridPos = $Grid; targets = @(PdgTarget $Sql)
        fieldConfig = [ordered]@{ defaults = $d; overrides = @(@($cell) + @($Overrides)) }
        options = [ordered]@{ showHeader = $Header; cellHeight = $CellHeight; footer = [ordered]@{ show = $false; reducer = @('sum'); fields = '' }; sortBy = @() } }
}
function PdgOv([string]$Name, [object[]]$Props) { [ordered]@{ matcher = [ordered]@{ id = 'byName'; options = $Name }; properties = @($Props) } }
function PdgProp([string]$Id, $Value) { [ordered]@{ id = $Id; value = $Value } }
function PdgStateBlockOverride([string]$Alias) {
    PdgOv $Alias @((PdgProp 'displayName' ' '), (PdgProp 'custom.cellOptions' ([ordered]@{ type = 'color-text' })), (PdgProp 'mappings' @((PdgStateMapping), (PdgGrey))), (PdgProp 'custom.width' 50), (PdgProp 'unit' 'string'))
}
function PdgUnitOverrides([string]$Alias, $Format, [bool]$Bar = $false) {
    $p = @()
    if ($Bar -or $Format -eq 'percent') { $p += (PdgProp 'unit' 'percent'), (PdgProp 'decimals' 1) }
    elseif ($Format -eq 'one') { $p += (PdgProp 'decimals' 1) }
    elseif ($Format -in 'date', 'datetime', 'text') { $p += (PdgProp 'unit' 'string') }
    if ($p.Count) { PdgOv $Alias $p }
}

# ---- conditions of one visual: its fixed ones (a list, ANDed; an element can be an OR group), then the page's chosen filters through the reach table
function PdgFixed($Where) { @(foreach ($w in @($Where | Where-Object { $_ })) { PdSqlConditionTree $w }) }
# the page's filters that reach a view: Conds (SQL), Vars (the variables of normal filters: All is no filter), Strict (the variables of a detail page's key or a simulation's selection: All is NOTHING)
function PdgStrictDims($Page) { @(@($Page.DrillKey, $Page.Selection) | Where-Object { $_ } | ForEach-Object { [string]$_ }) }
function PdgFilters($Def, $Page, [string]$View) {
    $c = @(); $vars = @(); $strict = @()
    $reach = $Def.Views[$View]; $sd = PdgStrictDims $Page
    if ($reach) {
        foreach ($dn in @($Page.Filters)) {
            $col = $reach[[string]$dn]; if (-not $col) { continue }
            if ([string]$dn -in $sd) { $c += PdSqlFilterStrict ([string]$col) (PdgVar ([string]$dn)); $strict += (PdgVar ([string]$dn)) }
            else { $c += PdSqlFilterByVariable ([string]$col) (PdgVar ([string]$dn)); $vars += (PdgVar ([string]$dn)) }
        }
    }
    @{ Conds = $c; Vars = $vars; Strict = $strict }
}
function PdgConditions($Def, $Page, [string]$View, $Where) {
    $c = @(PdgFixed $Where); $c += @((PdgFilters $Def $Page $View).Conds)
    $c
}
# the names of the Needs of a visual, resolved against the file's Needs table
function PdgNeeds($Def, $Names) { @(foreach ($n in @($Names | Where-Object { $_ })) { $d = $Def.Needs[[string]$n]; @{ Name = [string]$n; View = [string]$d.View; Where = @(PdgFixed $d.Where); Words = [string]$d.Words; WordsFrom = [string]$d.WordsFrom; Holds = @(PdgFixed $d.Holds); Mark = [bool]$d.Mark } }) }
# One statement tests one need ONCE. A need a statement uses once is tested where it is used (NOT EXISTS over its view); a need it uses more than once (one money column, one total, one strip part after another) is
# tested in a one-row table the statement joins (CROSS JOIN, alias nf) and every use reads its flag (nf.f0 is 1 while the need does NOT hold). $Uses is the list of need names, one entry per use.
function New-PdgNeedCtx($Def, $Uses) {
    $flags = [ordered]@{}; $conds = @()
    foreach ($g in @(@($Uses | Where-Object { $_ } | ForEach-Object { [string]$_ }) | Group-Object -CaseSensitive)) {
        if ($g.Count -gt 1) { $n = @(PdgNeeds $Def @($g.Name))[0]; $flags[[string]$g.Name] = "nf.f$($conds.Count)"; $conds += (PdSqlNotExists $n.View (PdSqlWhere $n.Where)) }
    }
    @{ Flags = $flags; Conds = @($conds) }
}
function Get-PdgNeedJoin($Ctx) { if ($Ctx -and $Ctx.Flags.Count) { ' ' + (PdSqlFlagTable $Ctx.Conds) } else { '' } }
function PdgNeedFailTest($Def, [string]$Name, $Ctx = $null) {
    if ($Ctx -and $Ctx.Flags.Contains($Name)) { return [string]$Ctx.Flags[$Name] }
    $n = @(PdgNeeds $Def @($Name))[0]; PdSqlNotExists $n.View (PdSqlWhere $n.Where)
}
function PdgNeedWhens($Def, $Names, $Ctx = $null) { @(foreach ($n in @(PdgNeeds $Def $Names)) { PdSqlWords (PdgNeedFailTest $Def $n.Name $Ctx) $n.Words }) }
# the conditions "this need does not hold" (a bar and a subtotal cannot say words: they show nothing then), and "this need holds" (a chart draws only then)
function PdgNeedFails($Def, $Names, $Ctx = $null) { @(foreach ($n in @($Names | Where-Object { $_ })) { PdgNeedFailTest $Def ([string]$n) $Ctx }) }
function PdgNeedHolds($Def, $Names) { @(foreach ($n in @(PdgNeeds $Def $Names)) { PdSqlExists $n.View (PdSqlWhere $n.Where) }) }
function PdgNullWhenNeedFails($Def, $Names, [string]$Expr, $Ctx = $null) { $f = @(PdgNeedFails $Def $Names $Ctx); if ($f.Count) { PdSqlNullWhen $f $Expr } else { $Expr } }
# ---- the default need: what a figure rests on (kept tables Mgg_ViewBasis and Mgg_ViewFeedState; docs\page-definition.md, "The default need")
# A need over one of the two kept tables is a basis need: a visual that names one has its own, and the default is not added. A need with WordsFrom says a column of the row it tested as its words.
function Test-PdgBasisNeed($Def, [string]$Name) { $v = [string]$Def.Needs[$Name].View; ($v -ceq $script:PdBasisTable) -or ($v -ceq $script:PdFeedStateTable) }
function Get-PdgOrdinaryNeeds($Def, $Names) { @(@($Names | Where-Object { $_ } | ForEach-Object { [string]$_ }) | Where-Object { -not $Def.Needs[$_].WordsFrom -and -not $Def.Needs[$_].Mark }) }
# A need with Mark = $true is a MARK need: while its Where finds a row that does not meet Holds, the figure (or the rows) stay and the visual carries the partial mark (a tile: 'partial · ' before the title; a table, chart or strip: ' · partly collected' after it),
# never words. It is read by a hidden variable, so its view is a kept table. It is no basis need (it does not replace the default) and no ordinary need (it never says words).
function Get-PdgMarkConditions($Def, $Names) { @(foreach ($n in @($Names | Where-Object { $_ } | ForEach-Object { [string]$_ })) { if ($Def.Needs[$n].Mark) { $nd = @(PdgNeeds $Def @($n))[0]; PdSqlExists $nd.View (PdSqlWhere (@($nd.Where) + @('NOT (' + (@($nd.Holds) -join ' AND ') + ')'))) } }) }
# the views a visual rests on: the view of a tile's value, of a table or chart, the views of the parts of a strip
function Get-PdgBasisViews($X) {
    switch ([string]$X.Kind) {
        'Tile' { @([string]$X.Value.View) }
        'Strip' { @(@($X.Parts | ForEach-Object { [string]$_.View }) | Select-Object -Unique) }
        default { if ($X.View) { @([string]$X.View) } else { @() } }
    }
}
# The hidden variables of the basis, one per distinct set of views on a page (one query per load, not per panel): a variable holds the separator and the short words after a title while a view is not collected or
# partly collected, and an EMPTY text while it is complete, so the title is unchanged then and no separator dangles. Grafana interpolates a panel title, not its no-value text. The variables are
# never carried in a link (the rail carries the filters of the page only). Reset by every dashboard.
$script:PdgBasisVars = [ordered]@{}
function PdgBasisVarRef([string]$Expr, [string]$Prefix) {
    $q = PdSqlVarQuery $Expr
    if (-not $script:PdgBasisVars.Contains($q)) { $script:PdgBasisVars[$q] = $Prefix + ($script:PdgBasisVars.Count + 1) }
    '${' + $script:PdgBasisVars[$q] + '}'
}
# the title tail (separator and short words) and the description tail (separator and full sentence), two hidden variables per distinct set of views
function PdgBasisTail([string[]]$Views, [string]$MarkWhen = '') { PdgBasisVarRef (PdSqlBasisTitleTail $Views $script:PdTitleSeparator $MarkWhen) 'mggbasis' }
function PdgBasisHead([string[]]$Views, [string]$Skip = '', [string]$MarkWhen = '') { PdgBasisVarRef (PdSqlBasisTitleHead $Views 'partial' $script:PdTitleSeparator $Skip $MarkWhen) 'mggbasish' }
function PdgBasisDescTail([string[]]$Views) { PdgBasisVarRef (PdSqlBasisSentenceTail $Views '; ') 'mggbasisd' }
function New-PdgBasisVariable([string]$Name, [string]$Query) {
    [ordered]@{ type = 'query'; name = $Name; label = ''; datasource = [ordered]@{ type = 'frser-sqlite-datasource'; uid = '${ds}' }
        query = $Query; definition = $Query; multi = $false; includeAll = $false; refresh = 1; sort = 0; regex = ''; hide = 2
        current = [ordered]@{ text = ''; value = '' }; options = @() }
}
# Combined: the SHORT words (a scalar that is NULL while the visual may show its figure): the needs with WordsFrom (their typed Words), then the basis of the views, worst view first. A tile says them, a table and a
# chart return no rows while they exist. Describe: the full sentence (the line under a table or a chart). Tail: the reference of the hidden variable to put after the title ('' when the visual has none).
# Default is false when the visual says Basis = 'off' or has a basis need of its own.
# A view a hidden variable may read: a kept table (Mgg_*) or the status, verdict and pack status view of the pack (kept tables too). The title of a tile whose value is WORDS carries no 'partial' mark; the condition for that
# is built from these only (a variable that read a plain view would cost a cursor on every page load).
function Test-PdgKeptView($Def, [string]$View) { ($View -like 'Mgg_*') -or ($View -ceq [string]$Def.StatusView) -or ($View -ceq [string]$Def.VerdictView) -or ($View -ceq [string]$Def.PackStatusView) }
function Get-PdgGate($Def, $X, [string]$Form = '') {
    $short = @(); $long = @(); $override = $false; $words = @()
    foreach ($n in @($X.Needs | Where-Object { $_ } | ForEach-Object { [string]$_ })) {
        if ((Test-PdgBasisNeed $Def $n) -and -not $Def.Needs[$n].Mark) { $override = $true }
        if ($Def.Needs[$n].WordsFrom) { $nd = @(PdgNeeds $Def @($n))[0]; $sw = (PdSqlNeedWords $nd.View $nd.WordsFrom $nd.Where $nd.Holds $nd.Words $true); $short += $sw; if (Test-PdgKeptView $Def $nd.View) { $words += "$sw IS NOT NULL" }; $long += (PdSqlNeedWords $nd.View $nd.WordsFrom $nd.Where $nd.Holds $nd.Words) }
    }
    $off = ($X.Basis -is [string] -and [string]$X.Basis -ceq 'off')
    $views = @($(if ($X.Basis -and -not $off) { @($X.Basis | ForEach-Object { [string]$_ }) } else { Get-PdgBasisViews $X }) | Where-Object { $_ })
    $default = ((-not $off) -and (-not $override) -and $views.Count -gt 0); $tail = ''; $head = ''; $dtail = ''
    $marks = @(Get-PdgMarkConditions $Def $X.Needs); $markWhen = $marks -join ' OR '
    if ($default) { $bw = PdSqlBasisWords $views; $words += "$bw IS NOT NULL"; $short += $bw; foreach ($on in @(Get-PdgOrdinaryNeeds $Def $X.Needs)) { $nd = @(PdgNeeds $Def @($on))[0]; if (Test-PdgKeptView $Def $nd.View) { $words += (PdgNeedFailTest $Def $on) } }; $long += (PdSqlBasisDescribe $views); $tail = PdgBasisTail $views $markWhen; $head = PdgBasisHead $views ($words -join ' OR ') $markWhen; $dtail = PdgBasisDescTail $views }
    elseif ($marks.Count) { if ([string]$X.Kind -ceq 'Tile') { $head = PdgBasisVarRef (PdSqlMarkTitleHead $markWhen 'partial' $script:PdTitleSeparator ($words -join ' OR ')) 'mggbasish' } else { $tail = PdgBasisVarRef (PdSqlMarkTitleTail $markWhen $script:PdTitleSeparator) 'mggbasis' } }      # a tile reads only the head, the others only the tail: no unused hidden variable
    @{ Combined = $(PdSqlFirstOf $short); Describe = $(PdSqlFirstOf $long); Tail = $tail; Head = $head; DescTail = $dtail; Default = $default }
}# the SQL expression of one value (aggregate, Empty rule, Format); $When makes the aggregate conditional
function PdgValueExpr($Spec, [string]$When = '') {
    $agg = PdSqlAggregate ([string]$Spec.Agg) ([string]$Spec.Column) $When
    # Empty: count and distinct default to 0, the others to a dash; an explicit Empty (a number, or $null for a dash) wins
    $counted = ($Spec.Agg -in 'count', 'distinct')
    $e = $(if ($counted) { 0 } else { $null })
    if ($Spec.Contains('Empty')) { $e = $Spec.Empty }
    if ($counted) { if ($null -eq $e) { $agg = PdSqlZeroIsEmpty $agg } elseif ($e -ne 0) { $agg = PdSqlEmptyAs (PdSqlZeroIsEmpty $agg) $e } }
    elseif ($null -ne $e) { $agg = PdSqlEmptyAs $agg $e }
    $agg
}
function PdgFormatExpr([string]$Expr, $Format) {
    switch ([string]$Format) { 'date' { PdSqlDate $Expr } 'datetime' { PdSqlDateTime $Expr } 'percent' { PdSqlRoundDownOne $Expr } default { $Expr } }
}
# ---- Verdict: a one-row table, state block then sentence
function New-PdgVerdict($Def, $Page, $X, $Grid) {
    $view = $null; $col = $null; $key = $null
    if ($X.Verdict) { $view = [string]$Def.VerdictView; $col = 'Verdict'; $key = [string]$X.Verdict } else { $view = [string]$Def.StatusView; $col = 'Topic'; $key = [string]$X.Topic }
    $sql = "SELECT $(PdSqlIdent 'State'), $(PdSqlIdent 'Sentence') FROM $(PdSqlIdent $view)" + (PdSqlWhere @(PdSqlCondition $col 'eq' $key))
    # the row is as high as the panel allows: a one-row table with no header leaves the rest of the panel empty, so the row height follows the rows the panel has (2 rows are 68 px: the row is 42 px; 3 or more: the large row)
    $h = $(if ([int]$Grid.h -ge 3) { 'lg' } else { 'md' })
    $ov = @((PdgStateBlockOverride 'State'), (PdgOv 'Sentence' @((PdgProp 'unit' 'string'))))
    New-PdgTablePanel '' (PdgDesc $X.Id (PdgSrc $X)) $sql $Grid $ov $false $h $script:PdTexts.NoData
}

# ---- Banner: a full-width warning line, the state dot then the words of the definition (a one-row table, like a Verdict)
function New-PdgBanner($Def, $Page, $X, $Grid) {
    $sql = "SELECT $(PdSqlLiteral ([string]$X.State)) AS $(PdSqlAlias 'State'), $(PdSqlLiteral ([string]$X.Text)) AS $(PdSqlAlias 'Sentence')"
    $ov = @((PdgStateBlockOverride 'State'), (PdgOv 'Sentence' @((PdgProp 'unit' 'string'))))
    New-PdgTablePanel '' (PdgDesc $X.Id 'banner') $sql $Grid $ov $false 'sm' $script:PdTexts.NoData
}
# ---- Tile (with the state of a topic as a dot beside the figure: a second field of the same stat, coloured by a value mapping)
# Three cases of a figure over nothing (docs\dashboard-writing.md): a source that is not collected or not set up says its Needs words, never 0; a filter that matches nothing says "nothing matches",
# never 0; a collected source with a true zero shows 0. On a detail page (a key or a simulation's selection) nothing chosen says "nothing chosen".
function PdgNoStateMapping { [ordered]@{ type = 'special'; options = [ordered]@{ match = 'null+nan'; result = [ordered]@{ text = ' '; color = 'transparent'; index = 1 } } } }
function New-PdgTile($Def, $Page, $X, $Grid) {
    $v = $X.Value
    $fl = PdgFilters $Def $Page ([string]$v.View)
    $fixed = @(PdgFixed $v.Where)
    $guarded = ($fl.Vars.Count + $fl.Strict.Count) -gt 0
    # a guarded tile counts the rows of the filters first and applies the fixed conditions inside the aggregate; an unguarded one keeps them in WHERE
    $when = $(if ($guarded -and $fixed.Count) { $fixed -join ' AND ' } else { '' })
    $where = PdSqlWhere $(if ($guarded) { $fl.Conds } else { @($fixed) + @($fl.Conds) })
    $agg = PdgValueExpr $v $when
    $unit = 'locale'; $dec = 0; $text = $false
    if ($v.UnitFrom) {
        $vu = PdSqlValuedUnit $(if ($v.Agg -in 'count', 'distinct') { '' } else { [string]$v.Column }) ([string]$v.UnitFrom) $when
        $expr = PdSqlFigureWithUnit $agg ([string]$v.Format) $vu $script:PdTexts.MoreThanOneUnit
        $unit = 'string'; $dec = $null; $text = $true
    }
    else {
        $expr = PdgFormatExpr $agg $v.Format
        switch ([string]$v.Format) { 'percent' { $unit = 'percent'; $dec = 1 } 'one' { $dec = 1 } 'date' { $unit = 'string'; $dec = $null; $text = $true } 'datetime' { $unit = 'string'; $dec = $null; $text = $true } 'text' { $unit = 'string'; $dec = $null; $text = $true } }
    }
    # the order of what a tile says: nothing chosen, the words of the needs with WordsFrom and of the basis of its view (never a figure over a view that was not
    # collected), a need that does not hold (fixed words), nothing matches, the figure; a figure that is NULL over a collected view says the sentence of the topic of its StateFrom, never a dash
    $gate = Get-PdgGate $Def $X
    $outer = @()
    foreach ($sv in $fl.Strict) { $outer += (PdSqlWords (PdSqlIsAll $sv) $script:PdTexts.NothingChosen) }
    $needWhens = @(PdgNeedWhens $Def (Get-PdgOrdinaryNeeds $Def $X.Needs))
    $inner = @()
    if ($fl.Strict.Count) { $inner += (PdSqlWords 'COUNT(*) = 0' $script:PdTexts.NothingMatches) }
    elseif ($fl.Vars.Count) { $inner += (PdSqlWords ('COUNT(*) = 0 AND ' + (PdSqlFilterActive $fl.Vars)) $script:PdTexts.NothingMatches) }
    # the topic of the StateFrom is read once (a CTE of one row at most): its State is the dot, its Sentence the words of a figure that is NULL over a collected view
    $with = ''
    if ($X.StateFrom) { $with = 'WITH st AS (SELECT Sentence FROM ' + (PdSqlIdent ([string]$Def.StatusView)) + (PdSqlWhere @(PdSqlCondition 'Topic' 'eq' ([string]$X.StateFrom))) + ') '; $expr = "COALESCE($expr, (SELECT Sentence FROM st))" }
    if ($inner.Count) { $expr = PdSqlCase $inner $expr }
    if ($needWhens.Count) { $expr = PdSqlCase $needWhens $expr }
    if ($gate.Combined) { $expr = PdSqlFirstOf @($gate.Combined, $expr) }
    $whens = @($outer)
    if ($whens.Count) { $expr = PdSqlCase $whens $expr }
    $sel = "$expr AS $(PdSqlAlias 'Value')"
    $sql = "$($with)SELECT $sel FROM $(PdSqlIdent ([string]$v.View))$where"
    $dot = $(if ($X.StateFrom) { PdgBasisVarRef (PdSqlStateDot ([string]$Def.StatusView) ([string]$X.StateFrom) $script:PdStateDots) 'mggbasisstate' } else { '' })
    $panel = New-PdgStatPanel ($gate.Head + $dot + $X.Title) (PdgDesc $X.Id ((PdgSrc $X) + $gate.DescTail)) $sql $Grid $unit $dec $script:PdTexts.NoData '-' $text (($whens.Count + $needWhens.Count -gt 0) -or [bool]$gate.Combined)
    if ($text) { $panel.options.text.valueSize = $script:PdTileTextSize }
    # a tile that can say words has NO fixed size: Grafana sizes the value to the tile, and the short words (at most 16 characters) fit a quarter-width tile on one line (a fixed 18 made figures look like captions)
    if ($gate.Combined) { $panel.options.text.Remove('valueSize') }
    # the state of the topic is the coloured circle at the start of the title (a hidden variable, one per topic): the tile has ONE field, the value, and takes the whole tile
    if ($X.StateFrom) { $panel.description = PdgDesc $X.Id ((PdgSrc $X) + "; the circle before the title is the state of topic '$($X.StateFrom)' in the status view" + $gate.DescTail) }
    $panel
}# ---- Table (and the split bar chart beside it)
# the select list and the overrides of a table, in the order of its columns; a state column gets its coloured block just before it. A column with Needs says the words of a need that fails instead of its value.
# the needs a table statement uses, one entry per use: the column cells, the bars (one per part when they are columns) and the subtotals
function Get-PdgTableNeedUses($X) {
    $u = @()
    foreach ($c in $X.Columns) {
        if ($c.Bar -and $c.Bar.Parts) { if ($c.Bar.SplitAs -ceq 'columns') { foreach ($pt in $c.Bar.Parts) { $u += @($c.Needs | Where-Object { $_ }) } }; continue }
        $u += @($c.Needs | Where-Object { $_ })
        if ($X.GroupBy -and $c.Subtotal) { $u += @($c.Needs | Where-Object { $_ }) }
    }
    @($u)
}
function Get-PdgTableParts($Def, $X, [string]$Where = '', $Ctx = $null) {
    $list = @(); $ov = @(); $splits = @(); $firstSrc = $null; $visible = @(); $wordsAt = -1; $wordsHeader = $null
    $names = @{}; foreach ($c in $X.Columns) { if (-not $c.Bar) { $names[[string]$c.Column] = [string]$c.Header } }
    foreach ($c in $X.Columns) {
        $h = [string]$c.Header
        if ($c.Bar -and $c.Bar.Parts) {
            if (-not $firstSrc) { $firstSrc = [string]$c.Bar.Parts[0].Column }
            if ($c.Bar.SplitAs -ceq 'columns') {
                # one narrow bar column per part, each as a share of the largest single part value, so all bars have the same maximum and line up with the rows
                $largest = PdSqlLargestOf @($c.Bar.Parts | ForEach-Object { [string]$_.Column })
                foreach ($pt in $c.Bar.Parts) {
                    $nm = if ($names.ContainsKey([string]$pt.Column)) { $names[[string]$pt.Column] } else { [string]$pt.Column }
                    $a = "$nm (bar)"
                    $list += "$(PdgNullWhenNeedFails $Def $c.Needs (PdSqlShareOf (PdSqlIdent ([string]$pt.Column)) $largest) $Ctx) AS $(PdSqlAlias $a)"; $visible += $a
                    $ov += (PdgOv $a @((PdgProp 'custom.cellOptions' ([ordered]@{ type = 'gauge'; mode = 'basic'; valueDisplayMode = 'hidden' })), (PdgProp 'color' ([ordered]@{ mode = 'fixed'; fixedColor = $script:PdStates[[string]$pt.Role].Color })), (PdgProp 'min' 0), (PdgProp 'max' 100), (PdgProp 'unit' 'percent'), (PdgProp 'decimals' 1), (PdgProp 'custom.width' 90)))
                }
            }
            else { $splits += , @{ Header = $h; Parts = @($c.Bar.Parts); Needs = $c.Needs } }
            continue       # the split bar is not a cell of its own: it is a chart beside the table, or one bar column per part
        }
        $state = if ($c.Bar) { $c.Bar.StateColumn } else { $c.StateColumn }
        if ($state) { $a = "$h (state)"; $list += "$(PdSqlIdent ([string]$state)) AS $(PdSqlAlias $a)"; $visible += $a; $ov += (PdgStateBlockOverride $a) }
        if ($c.Bar) {
            $src = [string]$c.Bar.Column; if (-not $firstSrc) { $firstSrc = $src }
            # a bar cannot say words: while a need of its column does not hold (no price list) it shows nothing; the words are in the currency column beside it
            $list += "$(PdgNullWhenNeedFails $Def $c.Needs (PdgFormatExpr (PdSqlIdent $src) 'percent') $Ctx) AS $(PdSqlAlias $h)"; $visible += $h
            $p = @((PdgProp 'custom.cellOptions' ([ordered]@{ type = 'gauge'; mode = 'basic'; valueDisplayMode = 'text' })), (PdgProp 'color' ([ordered]@{ mode = 'fixed'; fixedColor = $script:PdBarColor })), (PdgProp 'min' 0), (PdgProp 'custom.width' 160))
            if ($c.Bar.Of -is [int] -or $c.Bar.Of -is [double]) { $p += (PdgProp 'max' $c.Bar.Of) }
            if ($c.Bar.Of -is [int] -and $c.Bar.Of -eq 100) { $p += (PdgProp 'unit' 'percent'), (PdgProp 'decimals' 1) } else { $p += (PdgProp 'unit' 'locale'), (PdgProp 'decimals' 1) }      # a bar value is rounded down to one decimal, so one decimal is shown
            $ov += (PdgOv $h $p)
        }
        else {
            $src = [string]$c.Column; if (-not $firstSrc) { $firstSrc = $src }
            $e = PdgFormatExpr (PdSqlIdent $src) $c.Format
            $nw = @(PdgNeedWhens $Def $c.Needs $Ctx)
            if ($nw.Count) { $e = PdSqlCase $nw $e }
            if ($wordsAt -lt 0) { $wordsAt = $list.Count; $wordsHeader = $h }
            $list += "$e AS $(PdSqlAlias $h)"; $visible += $h
            $u = PdgUnitOverrides $h $c.Format; if ($u) { $ov += $u }
            if ($nw.Count) { $ov += (PdgOv $h @((PdgProp 'unit' 'string'))) }
        }
    }
    @{ List = $list; Overrides = $ov; Splits = $splits; FirstSrc = $firstSrc; Visible = $visible; WordsAt = [Math]::Max(0, $wordsAt); WordsHeader = $wordsHeader }
}
function Get-PdgTableOrder($X, [string]$FirstSrc) {
    $order = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { PdSqlOrderTerm ([string]$s.Column) ([string]$s.Order) ([bool]$s.EmptyLast) })
    $order += (PdSqlOrderTerm $FirstSrc 'asc' $false)     # the first listed column breaks ties, so the table and the chart beside it keep one order
    $order -join ', '
}
# the page that a Drill goes to, in this file or in another one (Drill.File, relative to the folder of the pages file): its definition, the page and its uid
function Get-PdgDrillTarget($Def, $Page, $X, $Uids) {
    $od = $Def; $uid = $null
    if ($X.Drill.File) {
        $od = Get-PdgOtherDef ([string]$X.Drill.File)
        if (-not $od) { PdgFail $Page.Name $X.Id "Drill File '$($X.Drill.File)' could not be read" }
    }
    $t = @($od.Pages | Where-Object { $_.Name -eq $X.Drill.Page -or $_.Topic -eq $X.Drill.Page })[0]
    if (-not $t) { PdgFail $Page.Name $X.Id "Drill goes to page '$($X.Drill.Page)', which the file does not have" }
    if (-not $t.DrillKey) { PdgFail $Page.Name $X.Id "Drill goes to page '$($t.Name)', which has no DrillKey" }
    $uid = Get-PdgUid $od $t
    if (-not $X.Drill.File) { $uid = $Uids[[string]$t.Name] }
    @{ Page = $t; Uid = $uid }
}
$script:PdgBase = $null
function Get-PdgOtherDef([string]$Rel) {
    if (-not $script:PdgBase) { return $null }
    $p = Join-Path $script:PdgBase $Rel
    if (-not (Test-Path -LiteralPath $p)) { return $null }
    try { Read-PdDefinitionFile $p } catch { $null }
}
function New-PdgTable($Def, $Page, $X, $Grid, [int]$Limit, $Uids) {
    $view = [string]$X.View
    $gate = Get-PdgGate $Def $X
    $where = PdSqlWhere (@(PdgConditions $Def $Page $view $X.Where) + @($(if ($gate.Combined) { "$($gate.Combined) IS NULL" })))
    $ctx = New-PdgNeedCtx $Def (Get-PdgTableNeedUses $X)
    $parts = Get-PdgTableParts $Def $X $where $ctx
    $list = @($parts.List); $ov = @($parts.Overrides)
    if ($X.Drill) {
        $tg = Get-PdgDrillTarget $Def $Page $X $Uids; $t = $tg.Page
        $keyAlias = 'Drill key'
        $list += "$(PdSqlIdent ([string]$X.Drill.Key)) AS $(PdSqlAlias $keyAlias)"
        $url = "/d/$($tg.Uid)?orgId=1&`${__url_time_range}&var-ds=`${ds}&var-$(PdgVar ([string]$t.DrillKey))=`${__data.fields[`"$keyAlias`"]}"
        $first = [string]$X.Columns[0].Header
        $ov += (PdgOv $first @((PdgProp 'links' @([ordered]@{ title = [string]$t.Name; url = $url; targetBlank = $false }))))
        $ov += (PdgOv $keyAlias @((PdgProp 'custom.hidden' $true)))
    }
    $fields = [ordered]@{}
    if ($X.GroupBy) {
        # A matrix: Grafana's own "group to nested table" folds the rows of the query into one row per group. It can only add up the rows the query returned (the first N of M), so the subtotal
        # is not left to it: the query computes it over ALL the rows of the group (a window over the group columns, before the list is cut) and carries it on every row as "<Header> (subtotal)";
        # the transformation takes that one value per group (max of equal values), shown under the name "<Header> (sum)", and the carried column is hidden in the rows.
        $byHeader = @{}; foreach ($c in $X.Columns) { $byHeader[[string]$c.Header] = $c }
        $gcols = @(@($X.GroupBy) | ForEach-Object { [string]$byHeader[[string]$_].Column })
        $cur = Get-PdCurrencyColumn $X
        foreach ($g in @($X.GroupBy)) { $fields[[string]$g] = [ordered]@{ operation = 'groupby'; aggregations = @() } }
        foreach ($c in @($X.Columns | Where-Object { $_.Subtotal })) {
            $h = [string]$c.Header; $a = "$h (subtotal)"
            $e = PdSqlGroupAggregate ([string]$c.Subtotal) ([string]$c.Column) $gcols
            # no subtotal while a need of the column does not hold (no price list), and none over two currencies
            $nulls = @(PdgNeedFails $Def $c.Needs $ctx)
            if ($cur -and ($c.Money -or (Test-PdAmountName ([string]$c.Column)))) { $nulls += (PdSqlGroupMixed $cur $gcols) }
            if ($nulls.Count) { $e = PdSqlNullWhen $nulls $e }
            $list += "$e AS $(PdSqlAlias $a)"
            $ov += (PdgOv $a @((PdgProp 'custom.hidden' $true)))
            $props = @((PdgProp 'displayName' "$h ($($c.Subtotal))")); if ($c.Format -eq 'one') { $props += (PdgProp 'decimals' 1) }
            $ov += (PdgOv "$a (max)" $props)
            $fields[$a] = [ordered]@{ operation = 'aggregate'; aggregations = @('max') }
        }
    }
    $sql = PdSqlSelectLimited ($list -join ', ') ((PdSqlIdent $view) + (Get-PdgNeedJoin $ctx)) $where (Get-PdgTableOrder $X $parts.FirstSrc) $Limit
    $fl = PdgFilters $Def $Page $view
    $nv = $(if ($fl.Vars.Count + $fl.Strict.Count) { $script:PdTexts.NothingMatches } else { $script:PdTexts.NoRows })
    # a table over a view that was not collected returns no row (no fake row); the title says why (the hidden variable), the line under the table says it in full, and the static no-value text is true in every state
    if ($gate.Default) { $nv = $script:PdTexts.NothingToShow }      # 'nothing to show' is said once, for a table with no row; an empty cell in such a table is a dash (the title and the line under the table say what was not collected)
    $panel = New-PdgTablePanel ($X.Title + $gate.Tail) (PdgDesc $X.Id ((PdgSrc $X) + $gate.DescTail)) $sql $Grid $ov $true 'sm' $nv
    if ($X.GroupBy) { $panel.transformations = @([ordered]@{ id = 'groupToNestedTable'; options = [ordered]@{ showSubframeHeaders = $true; fields = $fields } }) }
    $panel
}
# the line under a table: a note panel, fed by a count query, never a row of the result (rules T1 and T2)
function New-PdgTableNote($Def, $Page, $X, $Grid, [int]$Limit, [int]$TableH) {
    $view = [string]$X.View
    $gate = Get-PdgGate $Def $X
    $sql = PdSqlTableNote ((PdSqlIdent $view) + (PdSqlWhere (PdgConditions $Def $Page $view $X.Where))) $Limit (Get-PdTableCap $TableH) $script:PdTexts.CutLine $(if ($X.ShowSentence) { $gate.Describe })
    $p = New-PdgStatPanel '' 'mgg-table-note' $sql $Grid 'string' $null ' ' ' ' $true
    $p.fieldConfig.defaults.color = [ordered]@{ mode = 'fixed'; fixedColor = '#5b7083' }; $p.options.colorMode = 'none'; $p.options.justifyMode = 'left'; $p.transparent = $true
    $p
}
# a totals row: one more table panel under the table, same columns in the same order, over ALL the rows in view (not the rows the table shows), the label "Total" in the first column
function New-PdgTotals($Def, $Page, $X, $Grid) {
    $view = [string]$X.View
    $where = PdSqlWhere (PdgConditions $Def $Page $view $X.Where)
    $parts = Get-PdgTableParts $Def $X $where
    $byHeader = @{}; foreach ($tt in @($X.Totals)) { $byHeader[[string]$tt.Header] = $tt }
    # a need that more than one total uses is tested ONCE: the totals are computed in an inner select, with the flags of the needs beside them, and the outer select says the words or the figure
    $ctx = New-PdgNeedCtx $Def @(foreach ($c in $X.Columns) { if (-not $c.Bar -and $byHeader[[string]$c.Header]) { @($byHeader[[string]$c.Header].Needs | Where-Object { $_ }) } })
    $tgate = Get-PdgGate $Def $X
    $wrap = ($ctx.Flags.Count -gt 0); $inner = @(); $k = 0
    $sel = @(); $first = $true
    foreach ($c in $X.Columns) {
        $h = [string]$c.Header
        if ($c.Bar -and $c.Bar.Parts) { if ($c.Bar.SplitAs -ceq 'columns') { foreach ($pt in $c.Bar.Parts) { $sel += "NULL AS $(PdSqlAlias ("$h (bar)"))" } }; continue }
        $state = if ($c.Bar) { $c.Bar.StateColumn } else { $c.StateColumn }
        if ($state) { $sel += "NULL AS $(PdSqlAlias "$h (state)")" }
        $tt = $byHeader[$h]
        if ($tt) {
            $spec = @{ Agg = [string]$tt.Agg; Column = [string]$c.Column; Format = [string]$tt.Format; UnitFrom = [string]$tt.UnitFrom }
            $agg = PdSqlAggregate $spec.Agg $spec.Column
            if ($spec.UnitFrom) { $e = PdSqlFigureWithUnit $agg $spec.Format (PdSqlValuedUnit $spec.Column $spec.UnitFrom) $script:PdTexts.MoreThanOneUnit }
            else { $e = PdgFormatExpr $agg $tt.Format }
            if ($wrap) {
                $inner += "$e AS t$k"; $e = "q.t$k"; $k++
                $ctxQ = @{ Flags = [ordered]@{}; Conds = @() }; foreach ($fk in $ctx.Flags.Keys) { $ctxQ.Flags[$fk] = 'q.' + ([string]$ctx.Flags[$fk]).Substring(3) }
                $nw = @(PdgNeedWhens $Def $tt.Needs $ctxQ)
            }
            else { $nw = @(PdgNeedWhens $Def $tt.Needs) }
            if ($nw.Count) { $e = PdSqlCase $nw $e }
            if ($tgate.Combined) { $e = "CASE WHEN $($tgate.Combined) IS NOT NULL THEN NULL ELSE $e END" }
            $sel += "$e AS $(PdSqlAlias $h)"
        }
        elseif ($first) { $sel += "$(PdSqlLiteral $script:PdTexts.Total) AS $(PdSqlAlias $h)" }
        else { $sel += "NULL AS $(PdSqlAlias $h)" }
        $first = $false
    }
    if ($wrap) {
        $fl = @(); $i = 0; foreach ($cnd in $ctx.Conds) { $fl += "$cnd AS f$i"; $i++ }
        $sql = "SELECT $($sel -join ', ') FROM (SELECT $((@($inner) + $fl) -join ', ') FROM $(PdSqlIdent $view)$where) AS q"
    }
    else { $sql = "SELECT $($sel -join ', ') FROM $(PdSqlIdent $view)$where" }
    New-PdgTablePanel '' 'mgg-table-total' $sql $Grid @($parts.Overrides) $false 'sm' $(if ($tgate.Default) { $script:PdTexts.NothingToShow } else { $script:PdTexts.NoRows })
}
function New-PdgSplitChart($Def, $Page, $X, $Grid, [int]$Limit, $Split) {
    $view = [string]$X.View
    # beside the table that says the words of the basis: no rows here while it does
    $sg = Get-PdgGate $Def $X
    $where = PdSqlWhere (@(PdgConditions $Def $Page $view $X.Where) + @($(if ($sg.Combined) { "$($sg.Combined) IS NULL" })))
    $parts = Get-PdgTableParts $Def $X
    $ctx = New-PdgNeedCtx $Def @(foreach ($pt in $Split.Parts) { @($Split.Needs | Where-Object { $_ }) })
    $cat = [string]$parts.FirstSrc
    # series names: the Header of the table column that shows the same column, else the column name
    $names = @{}; foreach ($c in $X.Columns) { if (-not $c.Bar) { $names[[string]$c.Column] = [string]$c.Header } }
    $sel = @("$(PdSqlIdent $cat) AS $(PdSqlAlias $cat)"); $ovs = @()
    foreach ($pt in $Split.Parts) {
        $lab = if ($names.ContainsKey([string]$pt.Column)) { $names[[string]$pt.Column] } else { [string]$pt.Column }
        $sel += "$(PdgNullWhenNeedFails $Def $Split.Needs (PdSqlIdent ([string]$pt.Column)) $ctx) AS $(PdSqlAlias $lab)"
        $ovs += [ordered]@{ matcher = [ordered]@{ id = 'byRegexp'; options = '^' + [regex]::Escape($lab) + '$' }; properties = @((PdgProp 'color' ([ordered]@{ mode = 'fixed'; fixedColor = $script:PdStates[[string]$pt.Role].Color }))) }
    }
    $sql = PdSqlSelectLimited ($sel -join ', ') ((PdSqlIdent $view) + (Get-PdgNeedJoin $ctx)) $where (Get-PdgTableOrder $X $parts.FirstSrc) $Limit
    $sp = New-PdgBarPanel $Split.Header (PdgDesc "$($X.Id)" "$($Split.Header), beside the table: same rows, same order") $sql $Grid 'horizontal' 'normal' $cat $ovs 'locale' 0 $null $true
    # beside a table that says it was not collected the chart has no bar: one wording for a chart with no bar, as on every other kind of chart
    if ($sg.Default -or $sg.Combined -or @($Split.Needs | Where-Object { $_ }).Count) { $sp.fieldConfig.defaults.noValue = $script:PdTexts.NothingToShow }
    $sp
}
# ---- bar charts (bars, columns, stacked, strip, split bar)
function New-PdgBarPanel([string]$Title, [string]$Desc, [string]$Sql, $Grid, [string]$Orient, [string]$Stack, [string]$XField, $Overrides, [string]$Unit, $Decimals, $Max, [bool]$Legend) {
    $d = [ordered]@{ unit = $Unit }
    if ($null -ne $Decimals) { $d.decimals = $Decimals }
    $d.min = 0; if ($null -ne $Max) { $d.max = $Max }
    $d.noValue = $script:PdTexts.NoData
    $d.color = [ordered]@{ mode = $(if ($Overrides.Count) { 'palette-classic' } else { 'fixed' }); fixedColor = $script:PdBarColor }
    # an empty category label of a bar that exists is a dash, never the no-value text of the panel (that text, "nothing to show" or "no data", belongs to a chart with no bar)
    if ($XField) { $Overrides = @([ordered]@{ matcher = [ordered]@{ id = 'byName'; options = $XField }; properties = @((PdgProp 'noValue' $script:PdTexts.CellNoValue)) }) + @($Overrides) }
    $d.custom = [ordered]@{ fillOpacity = 85; lineWidth = 1; axisPlacement = 'auto'; axisLabel = ''; hideFrom = [ordered]@{ legend = $false; tooltip = $false; viz = $false }; stacking = [ordered]@{ mode = $Stack; group = 'A' } }
    # a third-width chart cut its value axis (1,500 shown as 1,50): a narrow chart gets a fixed room for the axis; a wide one keeps the automatic width
    if ($Grid.w -lt $script:PdNarrowChartWidth) { $d.custom.axisWidth = $script:PdNarrowAxisPx }
    [ordered]@{ type = 'barchart'; title = $Title; description = $Desc; datasource = (PdgDs); gridPos = $Grid; targets = @(PdgTarget $Sql)
        fieldConfig = [ordered]@{ defaults = $d; overrides = @($Overrides) }
        options = [ordered]@{ orientation = $Orient; xField = $XField; showValue = 'auto'; stacking = $Stack; barWidth = 0.8; groupWidth = 0.7; xTickLabelRotation = 0; fullHighlight = $false
            legend = [ordered]@{ showLegend = $Legend; displayMode = 'list'; placement = 'bottom'; calcs = @() }; tooltip = [ordered]@{ mode = 'multi'; sort = 'none' } } }
}
# A chart is one panel, and one thin line under it when it shows money or has Needs: the currency of the amounts, "more than one currency", or the words of a need that does not hold.
# A chart cannot say words itself, so while a need does not hold, or the amounts in view have two currencies, its query returns no row (never a bar that adds up currencies).
# Form 'share': the share of a total, computed in the query (percent, 0 to 100, rounded down to one decimal) and stacked normally: house rule U1 forbids Grafana's own percent stacking.
#   Without a Series every category is its share of all the categories; with a Series every series is its share of its category.
# A Series on bars, columns, stacked and share: the query returns one row per category and series, and Grafana's "grouping to matrix" transformation turns the series into fields.
function New-PdgChart($Def, $Page, $X, $Grid) {
    $form = [string]$X.Form; $share = ($form -eq 'share')
    $view = [string]$X.View; $conds = @(PdgConditions $Def $Page $view $X.Where)
    if ($share -and (@($X.Values).Count -ne 1 -or [string]$X.Values[0].Agg -notin 'count', 'sum')) { PdgFail $Page.Name $X.Id "Form 'share' is the share of a total: one Value, with Agg count or sum" }
    $sources = @(foreach ($v in $X.Values) { if ($v.UnitFrom) { if (-not $v.Column) { PdgFail $Page.Name $X.Id "value '$($v.Label)': UnitFrom needs a Column" }; @{ View = $view; Column = [string]$v.Column; Unit = [string]$v.UnitFrom; Conditions = $conds } } })
    $units = if ($sources.Count) { PdSqlDistinctUnits $sources } else { $null }
    $ordNeeds = @(Get-PdgOrdinaryNeeds $Def $X.Needs)
    $needWords = @(PdgNeedWhens $Def $ordNeeds)
    $bg = Get-PdgGate $Def $X
    $gate = @(PdgNeedHolds $Def $ordNeeds) + @($(if ($bg.Combined) { "$($bg.Combined) IS NULL" }))
    # more than one currency in view: the chart draws nothing. The test is made in the same read as the bars (a window over the groups), never by reading the view a second time
    $many = ''
    if ($units) {
        $mn = @(); $mx = @()
        foreach ($v in $X.Values) { if ($v.UnitFrom) { $val = "CASE WHEN $(PdSqlIdent ([string]$v.Column)) IS NOT NULL AND $(PdSqlIdent ([string]$v.UnitFrom)) IS NOT NULL THEN $(PdSqlIdent ([string]$v.UnitFrom)) END"; $mn += "MIN(MIN($val)) OVER ()"; $mx += "MAX(MAX($val)) OVER ()" } }
        $many = "COALESCE($(PdSqlRowExtreme 'MAX' $mx) <> $(PdSqlRowExtreme 'MIN' $mn), 0)"
    }
    $where = PdSqlWhere (@($conds) + @($gate))
    $panel = New-PdgChartPanel $Def $Page $X $Grid $where $many
    # a chart over a view that was not collected draws nothing: its title says why (the hidden variable), the line under it says it in full; its static no-value text is true in every state
    if ($bg.Default) { $panel.title = ([string]$X.Title) + $bg.Tail; $panel.description = PdgDesc $X.Id ((PdgSrc $X) + $bg.DescTail); $panel.fieldConfig.defaults.noValue = $script:PdTexts.NothingToShow }
    elseif ($bg.Tail) { $panel.title = ([string]$X.Title) + $bg.Tail }      # a Mark need on a chart with no basis of its own: the title says partly collected, the bars stay
    elseif ($ordNeeds.Count -or $bg.Combined) { $panel.fieldConfig.defaults.noValue = $script:PdTexts.NothingToShow }      # a chart a need hides says the same words as one the basis hides; the line under it says why
    $panels = @($panel)
    $showS = [bool]$X.ShowSentence
    if ($units -or $needWords.Count -or ($bg.Describe -and $showS)) {
        # the line under the chart: transparent, no border. With a unit or a fixed-word need it is the line of the amounts (two rows); otherwise one row that has text only while the basis is not complete
        $hh = $(if ($units -or $needWords.Count) { $script:PdNoteHeight } else { Get-PdSentenceLineRows $Grid.w })
        $g = PdgGrid $Grid.x ($Grid.y + $Grid.h) $Grid.w $hh
        if ($units) { $line = New-PdgStatPanel '' (PdgDesc "$($X.Id)" 'unit of the amounts above') (PdSqlUnitNote $units $script:PdTexts.MoreThanOneUnit $needWords $bg.Combined) $g 'string' $null $script:PdTexts.NoUnit '-' $true }
        else { $line = New-PdgStatPanel '' (PdgDesc "$($X.Id)" 'words of the basis of the chart above') (PdSqlWordsOnly $needWords 'Unit' $(if ($showS) { PdSqlSentenceShort $bg.Describe })) $g 'string' $null $script:PdTexts.NoData ' ' $true }
        $line.transparent = $true; $line.options.justifyMode = 'auto'; $line.options.colorMode = 'none'
        $panels += $line
    }    $panels
}
# $Many (a SQL expression, 1 while the amounts in view have more than one currency): the rows are those of an inner select that carries it as a column, and the outer select drops them while it is 1
function PdgManyGate([string]$Inner, [string[]]$Out, [string]$Order) { "SELECT $($Out -join ', ') FROM ($Inner) WHERE $(PdSqlAlias '__many') = 0" + $(if ($Order) { " ORDER BY $Order" } else { '' }) }
function New-PdgChartPanel($Def, $Page, $X, $Grid, [string]$where, [string]$Many = '') {
    $form = [string]$X.Form; $share = ($form -eq 'share'); $view = [string]$X.View
    $v0 = $X.Values[0]; $pct = ($share -or $v0.Format -eq 'percent')
    if ($form -eq 'line') {
        if ($X.Values.Count -gt 1 -and $X.Series) { PdgFail $Page.Name $X.Id 'a line chart with several Values and a Series is not drawn: one of the two' }
        $cat = PdSqlIdent ([string]$X.Category)
        $dd = [ordered]@{ custom = [ordered]@{ showPoints = 'always'; spanNulls = $true; fillOpacity = 8; lineWidth = 2; lineInterpolation = 'linear'; pointSize = 7; drawStyle = 'line'; axisPlacement = 'auto' }
            unit = $(if ($pct) { 'percent' } else { 'locale' }); color = [ordered]@{ mode = 'palette-classic' }; min = 0; decimals = $(if ($pct -or $v0.Format -eq 'one') { 1 } else { 0 }); noValue = $script:PdTexts.NoData }
        if ($pct) { $dd.max = 100 }
        if ($X.Values.Count -gt 1) {
            # two or more measures on one line chart: one field per measure, named by its Label (a wide frame; the legend shows the labels)
            $sel = @("$cat AS time"); foreach ($v in $X.Values) { $sel += "$(PdgFormatExpr (PdSqlAggregate ([string]$v.Agg) ([string]$v.Column)) $v.Format) AS $(PdSqlAlias ([string]$v.Label))" }
            if ($Many) { $sql = PdgManyGate "SELECT $($sel -join ', '), $Many AS $(PdSqlAlias '__many') FROM $(PdSqlIdent $view)$where GROUP BY $cat" (@('time') + @($X.Values | ForEach-Object { PdSqlAlias ([string]$_.Label) })) 'time' }
            else { $sql = "SELECT $($sel -join ', ') FROM $(PdSqlIdent $view)$where GROUP BY $cat ORDER BY $cat" }
        }
        else {
            $v = $v0
            $valExpr = PdgFormatExpr (PdSqlAggregate ([string]$v.Agg) ([string]$v.Column)) $v.Format
            $sel = @("$cat AS time")
            if ($X.Series) { $sel += "$(PdSqlIdent ([string]$X.Series)) AS metric" } else { $sel += "$(PdSqlLiteral ([string]$v.Label)) AS metric" }
            $sel += "$valExpr AS value"
            $grp = @($cat); if ($X.Series) { $grp += (PdSqlIdent ([string]$X.Series)) }
            if ($Many) { $sql = PdgManyGate "SELECT $($sel -join ', '), $Many AS $(PdSqlAlias '__many') FROM $(PdSqlIdent $view)$where GROUP BY $($grp -join ', ')" @('time', 'metric', 'value') $(if ($X.Series) { 'time, metric' } else { 'time' }) }
            else { $sql = "SELECT $($sel -join ', ') FROM $(PdSqlIdent $view)$where GROUP BY $($grp -join ', ') ORDER BY $($grp -join ', ')" }
            $dd.displayName = '${__field.labels.metric}'
        }
        return [ordered]@{ type = 'timeseries'; title = $X.Title; description = (PdgDesc $X.Id (PdgSrc $X)); datasource = (PdgDs); gridPos = $Grid; targets = @(PdgTarget $sql 'time series' @('time'))
            fieldConfig = [ordered]@{ defaults = $dd; overrides = @() }
            options = [ordered]@{ legend = [ordered]@{ showLegend = $true; placement = 'right'; calcs = @('lastNotNull'); displayMode = 'table' }; tooltip = [ordered]@{ mode = 'multi'; sort = 'desc' } } }
    }
    $cat = PdSqlIdent ([string]$X.Category)
    $orient = $(if ($form -in 'bars', 'share') { 'horizontal' } else { 'vertical' })
    $unit = $(if ($pct) { 'percent' } else { 'locale' }); $dec = $(if ($pct) { 1 } else { 0 }); $max = $(if ($pct) { 100 } else { $null })
    if ($X.Series) {
        # one row per category and series; the categories in the order of the Sort (by the sum of their series), then by name; the series by name
        if (@($X.Values).Count -ne 1) { PdgFail $Page.Name $X.Id 'a chart with a Series has one Value' }
        $ca = [string]$X.Category; $sa = [string]$X.Series; $la = [string]$v0.Label
        if ($ca -eq $sa -or $la -in $ca, $sa) { PdgFail $Page.Name $X.Id "Category '$ca', Series '$sa' and the Label '$la' must be three different names" }
        $ser = PdSqlIdent $sa; $agg = PdSqlAggregate ([string]$v0.Agg) ([string]$v0.Column)
        $val = $(if ($share) { PdSqlShareOfTotal $agg @($cat) } else { PdgFormatExpr $agg $v0.Format })
        $order = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { PdSqlOrderExpr (PdSqlTotalOver $agg @($cat)) ([string]$s.Order) }); $order += "$cat ASC", "$ser ASC"
        if ($Many) {
            # the sort by the total of a category is a column of the inner select, so the outer select can order by it
            $helpers = @(); $oo = @(); $n = 0
            foreach ($s in @($X.Sort | Where-Object { $_ })) { $helpers += "$(PdSqlTotalOver $agg @($cat)) AS $(PdSqlAlias "__o$n")"; $oo += (PdSqlOrderExpr (PdSqlAlias "__o$n") ([string]$s.Order)); $n++ }
            $oo += "$(PdSqlAlias $ca) ASC", "$(PdSqlAlias $sa) ASC"
            $sql = PdgManyGate "SELECT $cat AS $(PdSqlAlias $ca), $ser AS $(PdSqlAlias $sa), $val AS $(PdSqlAlias $la), $(@($helpers) + @("$Many AS $(PdSqlAlias '__many')") -join ', ') FROM $(PdSqlIdent $view)$where GROUP BY $cat, $ser" @((PdSqlAlias $ca), (PdSqlAlias $sa), (PdSqlAlias $la)) ($oo -join ', ')
        }
        else { $sql = "SELECT $cat AS $(PdSqlAlias $ca), $ser AS $(PdSqlAlias $sa), $val AS $(PdSqlAlias $la) FROM $(PdSqlIdent $view)$where GROUP BY $cat, $ser ORDER BY $($order -join ', ')" }
        $panel = New-PdgBarPanel $X.Title (PdgDesc $X.Id (PdgSrc $X)) $sql $Grid $orient $(if ($form -in 'stacked', 'share') { 'normal' } else { 'none' }) "$ca\$sa" @() $unit $dec $max $true
        $panel.fieldConfig.defaults.color = [ordered]@{ mode = 'palette-classic' }
        $panel.transformations = @([ordered]@{ id = 'groupingToMatrix'; options = [ordered]@{ columnField = $sa; rowField = $ca; valueField = $la; emptyValue = 'null' } })
        return $panel
    }
    $sel = @("$cat AS $(PdSqlAlias ([string]$X.Category))")
    foreach ($v in $X.Values) {
        $agg = PdSqlAggregate ([string]$v.Agg) ([string]$v.Column)
        $sel += "$(if ($share) { PdSqlShareOfTotal $agg @() } else { PdgFormatExpr $agg $v.Format }) AS $(PdSqlAlias ([string]$v.Label))"
    }
    $order = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { PdSqlOrderAlias ([string]$s.Value) ([string]$s.Order) }); $order += "$cat ASC"
    if ($Many) { $sql = PdgManyGate "SELECT $($sel -join ', '), $Many AS $(PdSqlAlias '__many') FROM $(PdSqlIdent $view)$where GROUP BY $cat" (@((PdSqlAlias ([string]$X.Category))) + @($X.Values | ForEach-Object { PdSqlAlias ([string]$_.Label) })) ($order -join ', ') }
    else { $sql = "SELECT $($sel -join ', ') FROM $(PdSqlIdent $view)$where GROUP BY $cat ORDER BY $($order -join ', ')" }
    $multi = $X.Values.Count -gt 1
    New-PdgBarPanel $X.Title (PdgDesc $X.Id (PdgSrc $X)) $sql $Grid $orient $(if ($form -eq 'stacked') { 'normal' } else { 'none' }) ([string]$X.Category) @() $unit $dec $max $multi
}

# ---- Strip: one horizontal stacked bar of the parts that are not "Within"; a thin line under it with the unit and one value per "of which" part (never stacked)
# A statement of a strip reads each view ONCE: the parts that share a view are the columns of one aggregate (the part's own fixed conditions inside the aggregate), the units of the valued rows
# (their MIN and MAX) come out of the same read, and the reads are one-row tables joined side by side. "More than one currency" is a comparison of those MINs and MAXs: no view is read again for it.
function Get-PdgStripReads($Def, $Page, $X, $Values, [string]$UnitCol) {
    # $Values: @( @{ Part; Name; Expr } ): an aggregate (Expr) over the rows of Part.View, delivered as column Name of that view's read
    $views = [System.Collections.Generic.List[string]]::new()
    foreach ($v in @($Values)) { if (-not $views.Contains([string]$v.Part.View)) { $views.Add([string]$v.Part.View) } }
    foreach ($p in $X.Parts) { if ($p.UnitFrom -and -not $views.Contains([string]$p.View)) { $views.Add([string]$p.View) } }
    $from = @(); $um = @(); $ux = @(); $i = 0
    foreach ($vw in $views) {
        $items = @(foreach ($v in @($Values | Where-Object { [string]$_.Part.View -ceq $vw })) { "$($v.Expr) AS $(PdSqlAlias ([string]$v.Name))" })
        $byUnit = [ordered]@{}
        foreach ($p in @($X.Parts | Where-Object { $_.UnitFrom -and [string]$_.View -ceq $vw })) { $u = [string]$p.UnitFrom; if (-not $byUnit.Contains($u)) { $byUnit[$u] = @() }; $byUnit[$u] += , $p }
        $j = 0
        foreach ($u in $byUnit.Keys) {
            $terms = @(@(foreach ($p in $byUnit[$u]) { (@(PdgFixed $p.Where) + @("$(PdSqlIdent ([string]$p.Column)) IS NOT NULL", "$(PdSqlIdent $u) IS NOT NULL")) -join ' AND ' }) | Select-Object -Unique)
            $cond = $(if ($terms.Count -eq 1) { $terms[0] } else { (@($terms | ForEach-Object { "($_)" }) -join ' OR ') })
            $valued = "CASE WHEN $cond THEN $(PdSqlIdent $u) END"
            $items += "MIN($valued) AS $(PdSqlAlias "um$j")", "MAX($valued) AS $(PdSqlAlias "ux$j")"
            $um += "s$i.um$j"; $ux += "s$i.ux$j"; $j++
        }
        $from += "(SELECT $($items -join ', ') FROM $(PdSqlIdent $vw)$(PdSqlWhere @((PdgFilters $Def $Page $vw).Conds))) AS s$i"
        $i++
    }
    $many = $(if ($um.Count) { "$(PdSqlRowExtreme 'MAX' $ux) <> $(PdSqlRowExtreme 'MIN' $um)" } else { '' })
    @{ From = ($from -join ' CROSS JOIN '); Many = $many; Views = @($views) }
}
function New-PdgStrip($Def, $Page, $X, $Grid) {
    $sel = @("$(PdSqlLiteral ([string]$X.Title)) AS $(PdSqlAlias 'Strip')"); $ovs = @(); $sources = @()
    $main = @($X.Parts | Where-Object { -not $_.Contains('Within') }); $within = @($X.Parts | Where-Object { $_.Contains('Within') })
    foreach ($p in $X.Parts) { if ($p.UnitFrom) { $sources += @{ View = [string]$p.View; Column = [string]$p.Column; Unit = [string]$p.UnitFrom; Conditions = @(PdgConditions $Def $Page ([string]$p.View) $p.Where) } } }
    $units = if ($sources.Count) { PdSqlDistinctUnits $sources } else { $null }
    $needWords = @(PdgNeedWhens $Def (Get-PdgOrdinaryNeeds $Def $X.Needs))
    $bg = Get-PdgGate $Def $X
    # the parts of the bar: one read per view; a need that every part uses is tested once for the statement
    $ctx = New-PdgNeedCtx $Def @(foreach ($p in $main) { @(Get-PdgOrdinaryNeeds $Def $X.Needs) })
    $vals = @(); $k = 0; $names = @{}
    foreach ($p in $main) { $nm = "p$k"; $k++; $names[[string]$p.Label] = $nm; $vals += @{ Part = $p; Name = $nm; Expr = (PdgValueExpr $p ((PdgFixed $p.Where) -join ' AND ')) } }
    $reads = Get-PdgStripReads $Def $Page $X $vals ''
    $alias = @{}; foreach ($v in $vals) { $alias[$v.Name] = 's' + $reads.Views.IndexOf([string]$v.Part.View) }
    foreach ($p in $main) {
        $e = "$($alias[$names[[string]$p.Label]]).$($names[[string]$p.Label])"
        if ($units) { $e = PdSqlIf $reads.Many 'NULL' $e }
        $nulls = @(PdgNeedFails $Def (Get-PdgOrdinaryNeeds $Def $X.Needs) $ctx) + @($(if ($bg.Combined) { 'ng.g IS NOT NULL' }))
        if ($nulls.Count) { $e = PdSqlNullWhen $nulls $e }
        $sel += "$e AS $(PdSqlAlias ([string]$p.Label))"
        $ovs += [ordered]@{ matcher = [ordered]@{ id = 'byRegexp'; options = '^' + [regex]::Escape([string]$p.Label) + '$' }; properties = @((PdgProp 'color' ([ordered]@{ mode = 'fixed'; fixedColor = $script:PdStates[[string]$p.Role].Color }))) }
    }
    $sql = 'SELECT ' + ($sel -join ', ') + ' FROM ' + $reads.From + (Get-PdgNeedJoin $ctx) + $(if ($bg.Combined) { " CROSS JOIN (SELECT $($bg.Combined) AS g) AS ng" })
    $panels = @(New-PdgBarPanel (([string]$X.Title) + $bg.Tail) (PdgDesc $X.Id (PdgSrc $X)) $sql $Grid 'horizontal' 'normal' 'Strip' $ovs 'locale' 0 $null $true)
    if ($bg.Default) { $panels[0].fieldConfig.defaults.noValue = $script:PdTexts.NothingToShow; $panels[0].description = PdgDesc $X.Id ((PdgSrc $X) + $bg.DescTail) }
    elseif (@(Get-PdgOrdinaryNeeds $Def $X.Needs).Count -or $bg.Combined) { $panels[0].fieldConfig.defaults.noValue = $script:PdTexts.NothingToShow }
    $wordsLine = ((-not $units) -and [bool]$bg.Describe -and [bool]$X.ShowSentence)
    $n = $(if ($units -or $wordsLine) { 1 } else { 0 }) + $within.Count
    if ($n -gt 0) {
        $w0 = [int][Math]::Floor($Grid.w / $n); $at = $Grid.x; $k = 0
        $under = { param($i, $hh = $script:PdNoteHeight) $k++; $w = $(if ($i -eq $n - 1) { $Grid.x + $Grid.w - $at } else { $w0 }); $g = PdgGrid $at ($Grid.y + $Grid.h) $w $hh; $script:PdgAt = $at + $w; $g }
        $i = 0
        if ($units) {
            $g = & $under $i; $at = $script:PdgAt; $i++
            $panels += (New-PdgStatPanel '' (PdgDesc "$($X.Id)" 'unit of the amounts above') (PdSqlUnitNote $units $script:PdTexts.MoreThanOneUnit $needWords $bg.Combined) $g 'string' $null $script:PdTexts.NoUnit '-' $true)
            $panels[-1].transparent = $true; $panels[-1].options.colorMode = 'none'
        }
        elseif ($wordsLine) {
            $g = & $under $i $(if ($needWords.Count) { $script:PdNoteHeight } else { Get-PdSentenceLineRows $w0 }); $at = $script:PdgAt; $i++
            $panels += (New-PdgStatPanel '' (PdgDesc "$($X.Id)" 'words of the basis of the strip above') (PdSqlWordsOnly $needWords 'Unit' (PdSqlSentenceShort $bg.Describe)) $g 'string' $null $script:PdTexts.NoData ' ' $true)
            $panels[-1].transparent = $true; $panels[-1].options.colorMode = 'none'
        }
        foreach ($p in $within) {
            $g = & $under $i; $at = $script:PdgAt; $i++
            $fmt = $(if ($p.Format) { [string]$p.Format } else { 'whole' })
            $when = (PdgFixed $p.Where) -join ' AND '
            $agg = PdgValueExpr $p $when
            $fig = if ($p.UnitFrom) { PdSqlFigureWithUnit $agg $fmt (PdSqlValuedUnit ([string]$p.Column) ([string]$p.UnitFrom) $when) $script:PdTexts.MoreThanOneUnit } else { PdSqlNumberText $agg $fmt }
            $lab = [string]$p.Label; $pre = 'of which ' + $lab.Substring(0, 1).ToLowerInvariant() + $lab.Substring(1) + ': '
            $wr = Get-PdgStripReads $Def $Page $X @(@{ Part = $p; Name = 'fig'; Expr = $fig }) ''
            $own = 's' + $wr.Views.IndexOf([string]$p.View)
            $body = "$own.fig"
            if ($units) { $body = PdSqlIf $wr.Many (PdSqlLiteral $script:PdTexts.MoreThanOneUnit) $body }
            if ($needWords.Count) { $body = PdSqlCase $needWords $body }
            if ($bg.Combined) { $body = PdSqlFirstOf @($bg.Combined, $body) }
            $txt = PdSqlConcat @((PdSqlLiteral $pre), "($body)")
            $q = "SELECT $txt AS $(PdSqlAlias 'Of which') FROM $($wr.From)"
            $panels += (New-PdgStatPanel '' (PdgDesc "$($X.Id)" "of which: '$($p.Label)', a value inside '$($p.Within)', not stacked") $q $g 'string' $null $script:PdTexts.NoData '-' $true)
        }
    }
    $panels
}
# ---- rail, head band, footer
# The series a page draws: (view, date column) of every line chart of the page (the time series of the page). A page with none has no time axis.
function Get-PdgSeriesSources($Page) {
    $o = @(); foreach ($row in @($Page.Rows)) { foreach ($x in @($row)) { if ($x -is [System.Collections.IDictionary] -and [string]$x.Kind -eq 'Chart' -and [string]$x.Form -eq 'line') { $o += @{ View = [string]$x.View; Column = [string]$x.Category } } } }
    $o
}
# The rail. One column of coloured dots (the raw state word is not in the query at all), the page, the sentence capped to PdRailSentenceChars characters (the full sentence is a hidden column that is the
# hover text and the cell inspection: the row height cannot follow a wrapped text in a fixed-height cell, so nothing is left to be cut). A pack with a time series: every row also reads FromMs and ToMs
# (epoch milliseconds, computed in the SQL from the first and last date of the page's series; a page with no series gets the range of all the series), and the link to a page carries them as
# from= and to= instead of the range of the dashboard it is on: the page opens on the dates the data covers, never on the clock.
function New-PdgRail($Def, [string]$CurrentUid, $Uids, $PageList, [string]$HintMarker, $CarryVars) {
    $rows = @(); $i = 0
    foreach ($p in $PageList) { $i++; $rows += , @($i, [string]$p.Name, $(if ($p.Topic) { [string]$p.Topic } else { $null }), [string]$Uids[[string]$p.Name], $(if ($p.Topic) { $null } else { $p.RailHint })) }
    $ps = @(); foreach ($r in $rows) { $ps += , $r }
    # a file whose pages are all hidden (detail pages reached by a drill only) has no page for the rail: the list is empty, and the rail says so
    $values = $(if ($ps.Count) { PdSqlValuesList $ps } else { PdSqlNoRows 5 })
    $st = PdSqlIdent ([string]$Def.StatusView)
    # the range of every series: ONE read of each view (a statement never names a view twice), one row per (view, column) in r; a page's range is the first and last over its own series
    $pageKeys = [ordered]@{}; $byView = [ordered]@{}
    foreach ($p in $PageList) {
        $src = @(Get-PdgSeriesSources $p); if (-not $src.Count) { continue }
        $pageKeys[[string]$Uids[[string]$p.Name]] = @($src | ForEach-Object { "$($_.View).$($_.Column)" } | Select-Object -Unique)
        foreach ($s in $src) { if (-not $byView.Contains($s.View)) { $byView[$s.View] = [System.Collections.Generic.List[string]]::new() }; if ($s.Column -notin $byView[$s.View]) { $byView[$s.View].Add($s.Column) } }
    }
    $withTs = ($pageKeys.Count -gt 0); $rParts = @()
    foreach ($vn in $byView.Keys) {
        $cs = @($byView[$vn])
        if ($cs.Count -eq 1) { $rParts += "SELECT $(PdSqlLiteral "$vn.$($cs[0])") AS k, MIN($(PdSqlIdent $cs[0])) AS a, MAX($(PdSqlIdent $cs[0])) AS b FROM $(PdSqlIdent $vn)" }
        else {
            $keys = (@($cs | ForEach-Object { "SELECT $(PdSqlLiteral "$vn.$_") AS k" }) -join ' UNION ALL ')
            $case = (@($cs | ForEach-Object { "WHEN $(PdSqlLiteral "$vn.$_") THEN $(PdSqlIdent $_)" }) -join ' ')
            $rParts += "SELECT k, MIN(d) AS a, MAX(d) AS b FROM (SELECT x.k AS k, CASE x.k $case END AS d FROM $(PdSqlIdent $vn) CROSS JOIN ($keys) x) GROUP BY k"
        }
    }
    # r is named ONCE (a CTE named n times expands its view n times, and SQLite refuses a statement that expands a deep view about seven times): the pages and their series are a list of pairs m, joined to r
    $mRows = @(); foreach ($u in $pageKeys.Keys) { foreach ($k in $pageKeys[$u]) { $mRows += , @([string]$u, [string]$k) } }
    $cap = [int]$script:PdRailSentenceChars
    $full = 'COALESCE(s.Sentence, p.Hint)'
    $cut = "CASE WHEN length($full) > $cap THEN substr($full, 1, $($cap - 1)) || $(PdSqlLiteral ([string][char]0x2026)) ELSE $full END"
    $cols = "$(PdSqlStateDotCase 's.State' $script:PdStateDots) AS $(PdSqlAlias 'Dot'), p.Name AS $(PdSqlAlias 'Page'), $cut AS $(PdSqlAlias 'Sentence'), $full AS $(PdSqlAlias 'Full'), p.Uid AS $(PdSqlAlias 'Uid')"
    $with = "p(Ord, Name, Topic, Uid, Hint) AS ($values)"; $from = "p LEFT JOIN $st s ON s.Topic = p.Topic"
    if ($withTs) {
        $ms = { param($e) "CAST(strftime('%s', $e) AS INTEGER) * 1000" }
        # d: the first and last date of each page, once per row; a page with no series of its own gets the first and last over all pages (a window over the rows of d: t is read once, r once)
        $with += ", m(Uid, k) AS ($(PdSqlValuesList $mRows)), r(k, a, b) AS ($($rParts -join ' UNION ALL ')), t(Uid, a, b) AS (SELECT m.Uid, MIN(r.a), MAX(r.b) FROM m JOIN r ON r.k = m.k GROUP BY m.Uid), d(Uid, a, b) AS (SELECT p.Uid, COALESCE(t.a, MIN(t.a) OVER ()), COALESCE(t.b, MAX(t.b) OVER ()) FROM p LEFT JOIN t ON t.Uid = p.Uid)"
        $from += ' LEFT JOIN d ON d.Uid = p.Uid'
        $cols += ", $(& $ms 'd.a') AS $(PdSqlAlias 'FromMs'), $(& $ms 'd.b') AS $(PdSqlAlias 'ToMs')"
        # the link takes ONE text column, the whole '&from=..&to=..' part, or an empty text when the series is empty: a number column would print a thousands separator, or the word null, into the URL
        $fa = 'd.a'; $fb = 'd.b'
        $cols += ", CAST(CASE WHEN $fa IS NULL OR $fb IS NULL THEN '' ELSE '&from=' || ($(& $ms $fa)) || '&to=' || ($(& $ms $fb)) END AS TEXT) AS $(PdSqlAlias 'Range')"
    }
    $sql = "WITH $with SELECT $cols FROM $from ORDER BY p.Ord"
    $carry = ($CarryVars | ForEach-Object { '&${' + $_ + ':queryparam}' }) -join ''
    $range = $(if ($withTs) { '${__data.fields.Range:raw}' } else { '&${__url_time_range}' })
    $url = '/d/${__data.fields.Uid}?orgId=1' + $range + '&var-ds=${ds}' + $carry
    $ov = @((PdgOv 'Dot' @((PdgProp 'displayName' ' '), (PdgProp 'custom.width' 50), (PdgProp 'unit' 'string'), (PdgProp 'noValue' ' '))),
        (PdgOv 'Page' @((PdgProp 'unit' 'string'), (PdgProp 'custom.width' 110), (PdgProp 'links' @([ordered]@{ title = 'Open the page'; url = $url; targetBlank = $false })))),
        (PdgOv 'Sentence' @((PdgProp 'unit' 'string'), (PdgProp 'noValue' ' '), (PdgProp 'custom.inspect' $true), (PdgProp 'custom.cellOptions' ([ordered]@{ type = 'auto'; wrapText = $true; tooltip = [ordered]@{ field = 'Full' } })))),
        (PdgOv 'Full' @((PdgProp 'custom.hidden' $true))),
        (PdgOv 'Uid' @((PdgProp 'custom.hidden' $true))))
    if ($withTs) { $ov += (PdgOv 'FromMs' @((PdgProp 'custom.hidden' $true))); $ov += (PdgOv 'ToMs' @((PdgProp 'custom.hidden' $true))); $ov += (PdgOv 'Range' @((PdgProp 'custom.hidden' $true), (PdgProp 'noValue' ''))) }
    $h = [Math]::Max(8, 2 * $PageList.Count + 2)      # a row is one to three lines of the wrapped sentence (22 px a line): two grid rows (68 px) a page hold the worst case on average, the rail does not run on below the page
    $p = New-PdgTablePanel '' '[rail] the pages of the pack; the colour and the sentence come from the status view' $sql (PdgGrid 0 0 $script:PdRailWidth $h) $ov $true 'lg' $(if ($ps.Count) { $script:PdTexts.NoData } else { $script:PdTexts.NoRailPages })
    $p
}
# ---- variables: the dimensions any page lists, parents before children
function Get-PdgDimOrder($Def) {
    $order = [System.Collections.Generic.List[string]]::new()
    $add = $null
    $add = { param($n) if ($order.Contains($n)) { return }; $w = $Def.Dimensions[$n].Within; if ($w) { & $add ([string]$w) }; $order.Add($n) }
    foreach ($p in @($Def.Pages)) { if ($p.Simulation -and -not $p.Selection) { continue }; foreach ($f in @($p.Filters)) { & $add ([string]$f) } }
    , @($order)
}
function New-PdgVariable($Def, [string]$Dim, [bool]$Visible) {
    $d = $Def.Dimensions[$Dim]
    $conds = @(); if ($d.Within) { $conds += PdSqlFilterByVariable ([string]$Def.Dimensions[[string]$d.Within].Key) (PdgVar ([string]$d.Within)) }
    $q = PdSqlVariableOptions ([string]$d.Key) ([string]$d.Label) ([string]$d.View) $conds
    # the variable's own empty state: a list with no key says why in its hover text (Grafana only says "No options found")
    [ordered]@{ type = 'query'; name = (PdgVar $Dim); label = [string]$d.Title; description = $script:PdTexts.VariableEmpty; datasource = [ordered]@{ type = 'frser-sqlite-datasource'; uid = '${ds}' }
        query = $q; definition = $q; multi = $true; includeAll = $true; allValue = "'*'"; refresh = 1; sort = 0; regex = ''; hide = $(if ($Visible) { 0 } else { 2 })
        current = [ordered]@{ text = @('All'); value = @('$__all') }; options = @() }
}

# ---- layout of one row of visuals; returns the panels and the height the row takes
function PdgGridFor([int]$Start, [int]$Span, [int]$Y, [int]$H) { $x = PdgX $Start; PdgGrid $x $Y ((PdgX ($Start + $Span)) - $x) $H }
# the note of a visual: one visible line above it (typed text, the topic's Note, or a column of a single-row view)
function New-PdgNote($Def, $Page, $X, $Grid) {
    if ($X.Contains('Note')) { $sql = "SELECT $(PdSqlLiteral ([string]$X.Note)) AS $(PdSqlAlias 'Note')" }
    elseif ($X.NoteFrom) { $sql = "SELECT $(PdSqlIdent 'Note') FROM $(PdSqlIdent ([string]$Def.StatusView))" + (PdSqlWhere @(PdSqlCondition 'Topic' 'eq' ([string]$X.NoteFrom))) }
    elseif ($X.NoteColumn) { $sql = "SELECT $(PdSqlIdent ([string]$X.NoteColumn.Column)) AS $(PdSqlAlias 'Note') FROM $(PdSqlIdent ([string]$X.NoteColumn.View))" + (PdSqlLimit 1) }
    else { return $null }
    $p = New-PdgStatPanel '' (PdgDesc $X.Id 'note shown above the visual') $sql $Grid 'string' $null $script:PdTexts.NoNote ' ' $true
    $p.options.justifyMode = 'auto'; $p.options.text.valueSize = $script:PdCaptionSize; $p.transparent = $true
    $p
}
# rows the caption of a visual needs at its width: a caption written in the definition by its text, one read from a view the fixed note height (its text is not known here); 0 without a caption
function Get-PdgCaptionRows($X, [int]$Start, [int]$Span) {
    if ($X.Kind -in 'Note', 'Banner') { return 0 }
    if ($X.Contains('Note')) { return (Get-PdCaptionHeight ([string]$X.Note) (PdgGridFor $Start $Span 0 1).w) }
    if ($X.NoteFrom -or $X.NoteColumn) { return $script:PdNoteHeight }
    0
}
# NoteH is the caption band of the whole row (the highest caption in it). A caption sits at the bottom of the band, next to its visual. A tile without a caption starts under the band,
# so the tiles of a row stay on one line; any other visual without a caption starts at the top of the row and is that much higher, so the band leaves no hole.
function Add-PdgVisual($Def, $Page, $X, [int]$Start, [int]$Span, [int]$Y, [int]$Limit, $Uids, [int]$NoteH = -1) {
    $panels = @(); $h = 0
    if ($NoteH -lt 0) { $NoteH = Get-PdgCaptionRows $X $Start $Span }
    $note = $null
    $own = Get-PdgCaptionRows $X $Start $Span; $grow = 0
    if ($X.Kind -in 'Note', 'Banner') { $NoteH = 0 }
    elseif ($own -gt 0) { $own = $NoteH; $note = New-PdgNote $Def $Page $X (PdgGridFor $Start $Span ($Y + $NoteH - $own) $own); $Y += $NoteH }
    elseif ($X.Kind -eq 'Tile') { $Y += $NoteH }
    else { $grow = $NoteH; $NoteH = 0 }
    switch ([string]$X.Kind) {
        'Verdict' { $h = $grow + (PdgHeight $X (Get-PdVerdictRows (PdgGridFor $Start $Span 0 1).w)); $panels += (New-PdgVerdict $Def $Page $X (PdgGridFor $Start $Span $Y $h)) }
        'Tile' { $h = PdgHeight $X $script:PdKindHeights.Tile; $panels += (New-PdgTile $Def $Page $X (PdgGridFor $Start $Span $Y $h)) }
        'Chart' {
            $h = $grow + (PdgHeight $X $script:PdKindHeights.Chart)
            $ps = @(New-PdgChart $Def $Page $X (PdgGridFor $Start $Span $Y $h)); $panels += $ps
            if ($ps.Count -gt 1) { $h += [int](@($ps | Select-Object -Skip 1 | ForEach-Object { $_.gridPos.h }) | Measure-Object -Maximum).Maximum }
        }
        'Strip' {
            $h = $grow + (PdgHeight $X $script:PdKindHeights.Strip)
            $ps = @(New-PdgStrip $Def $Page $X (PdgGridFor $Start $Span $Y $h)); $panels += $ps
            if ($ps.Count -gt 1) { $h += [int](@($ps | Select-Object -Skip 1 | ForEach-Object { $_.gridPos.h }) | Measure-Object -Maximum).Maximum }
        }
        'Banner' {
            $h = PdgHeight $X $script:PdKindHeights.Banner
            $panels += (New-PdgBanner $Def $Page $X (PdgGridFor $Start $Span $Y $h))
        }
        'Table' {
            $h = $grow + (PdgHeight $X $script:PdKindHeights.Table)
            if ($X.GroupBy -and $X.AlsoFlat) { PdgFail $Page.Name $X.Id 'GroupBy with AlsoFlat (a switch between the flat table and the matrix) is not drawn: no fallback in section 6' }
            $parts = Get-PdgTableParts $Def $X
            $tSpan = $Span
            if ($parts.Splits.Count) {
                if ($parts.Splits.Count -gt 1) { PdgFail $Page.Name $X.Id 'more than one split bar drawn as a chart beside a table is not drawn' }
                $cs = [Math]::Max(2, [int][Math]::Floor($Span / $script:PdSplitShare)); $tSpan = $Span - $cs
                if ($tSpan -lt 2) { PdgFail $Page.Name $X.Id "a split bar needs a table at least 4 format columns wide (is $Span)" }
                $panels += (New-PdgSplitChart $Def $Page $X (PdgGridFor ($Start + $tSpan) $cs $Y $h) $Limit $parts.Splits[0])
            }
            $panels = @(New-PdgTable $Def $Page $X (PdgGridFor $Start $tSpan $Y $h) $Limit $Uids) + $panels
            $under = $Y + $h; $tail = 0
            if ($X.Totals) { $panels += (New-PdgTotals $Def $Page $X (PdgGridFor $Start $tSpan $under $script:PdNoteHeight)); $under += $script:PdNoteHeight; $tail += $script:PdNoteHeight }
            $panels += (New-PdgTableNote $Def $Page $X (PdgGridFor $Start $tSpan $under $script:PdNoteHeight) $Limit $h); $tail += $script:PdNoteHeight
            $h += $tail
        }
        'Note' {
            # as high as its text needs at this width (never cut mid-sentence); a Height in the definition can make it higher, never lower
            $g0 = PdgGridFor $Start $Span $Y 1
            $h = [Math]::Max((PdgHeight $X $script:PdKindHeights.Note), (Get-PdTextHeight ([string]$X.Text) $g0.w $script:PdKindHeights.Note -Lines))
            $panels += [ordered]@{ type = 'text'; title = ''; description = (PdgDesc $X.Id ''); transparent = $true; gridPos = (PdgGridFor $Start $Span $Y $h); options = [ordered]@{ mode = 'markdown'; content = [string]$X.Text } }
        }
        default { PdgFail $Page.Name $X.Id "kind '$($X.Kind)' cannot be drawn by the Grafana prototype and section 6 gives no fallback" }
    }
    if ($note) { $panels = @($note) + $panels }
    @{ Panels = $panels; H = $h + $NoteH }
}# more than four tiles in a row: rows of at most four, as equal as possible (6 -> 3 + 3, 5 -> 3 + 2); the spans of a part are scaled to fill the 12 columns
function Split-PdgRow($Page, $Row) {
    $items = @($Row)
    $tiles = @($items | Where-Object { $_.Kind -eq 'Tile' })
    if ($tiles.Count -le $script:PdMaxTilesPerRow) { return @(, $items) }
    if ($tiles.Count -ne $items.Count) { PdgFail $Page.Name $items[0].Id "a row mixes more than $($script:PdMaxTilesPerRow) tiles with other visuals; no wrapping rule for it" }
    $n = $items.Count; $k = [int][Math]::Ceiling($n / [double]$script:PdMaxTilesPerRow); $base = [int][Math]::Floor($n / $k); $extra = $n % $k
    $out = @(); $at = 0
    for ($i = 0; $i -lt $k; $i++) { $take = $base + $(if ($i -lt $extra) { 1 } else { 0 }); $out += , @($items[$at..($at + $take - 1)]); $at += $take }
    $out
}

# ---- the "Data as of" panel of the head band (house rule D1, tools\lib\DashboardRules.ps1): three fields, Oldest data / Newest data / Oldest source, over the feeds the page's queries rest on.
# The feeds are DERIVED, never typed by the page author: every name in the page's queries (panels and variables) that is a view of the kept table Mgg_ViewFeedState gives its feeds, except the feeds of
# role 'evidence' (a feed the view only adds evidence from is not part of the page's data age); a page's or the file's AsOfFeeds are added, never removed from. The times come from Feed_DataFreshness
# (the no-clock view of Feed_Freshness), one mention, joined to the typed list. With no store (no $Facts) the list is not known at generation time: the panel then reads it from the kept table when it runs.
function Get-PdgAsOfFeeds([string[]]$Texts, $Facts) {
    $feeds = @{}
    $vf = $(if ($Facts -and $Facts.ContainsKey('ViewFeeds')) { $Facts.ViewFeeds } else { @{} })
    $seen = @{}
    foreach ($t in $Texts) {
        foreach ($m in [regex]::Matches([regex]::Replace($t, '--[^\r\n]*', ''), '[A-Za-z_][A-Za-z0-9_]*')) {
            $k = $m.Value.ToLowerInvariant()
            if ($seen.ContainsKey($k)) { continue }; $seen[$k] = 1
            if ($vf.ContainsKey($k)) { foreach ($r in $vf[$k]) { if ($r.Role -ne 'evidence') { $feeds[$r.Feed] = 1 } } }
        }
    }
    @($feeds.Keys | Sort-Object -CaseSensitive)
}
function New-PdgAsOfPanel([string[]]$Texts, [string[]]$Extra, $Facts, $Grid) {
    $known = [bool]($Facts -and $Facts.ContainsKey('ViewFeeds') -and $Facts.ViewFeeds.Count -gt 0)
    $derived = @(Get-PdgAsOfFeeds $Texts $Facts)
    $feeds = @(@($derived) + @($Extra) | Where-Object { $_ } | Sort-Object -Unique -CaseSensitive)
    $sql = $null
    # Four lines, each its own field: the oldest and the newest of the feeds that DID load, the feed that sets the oldest, and (on its own line) the feeds that never loaded. A feed that never loaded (no complete load: L is null)
    # is no part of the oldest and newest, so one missing feed does not blank the others. The list of the missing feeds is cut to what one line of the panel holds ("and 3 more"): a line that wraps overprints the next field.
    $cap = [Math]::Max(20, [int][Math]::Floor([double]$Grid.w * 5.5) - 12)
    $shown = "(nl = 1 AND (cum - 2 <= $cap OR rn = 1))"
    $oldest = "CASE WHEN SUM(1 - nl) = 0 THEN '-' ELSE replace(substr(MIN(CASE WHEN nl = 0 THEN E END), 1, 16), 'T', ' ') || ' UTC' END AS $(PdSqlAlias 'Oldest data')"
    $newest = "CASE WHEN SUM(1 - nl) = 0 THEN '-' ELSE replace(substr(MAX(CASE WHEN nl = 0 THEN E END), 1, 16), 'T', ' ') || ' UTC' END AS $(PdSqlAlias 'Newest data')"
    $source = "CASE WHEN SUM(1 - nl) = 0 THEN '-' ELSE substr(MIN(CASE WHEN nl = 0 THEN E || '|' || Feed END), instr(MIN(CASE WHEN nl = 0 THEN E || '|' || Feed END), '|') + 1) END AS $(PdSqlAlias 'Oldest source')"
    $never = "CASE WHEN SUM(nl) = 0 THEN 'none' ELSE group_concat(CASE WHEN $shown THEN Feed END, ', ') || CASE WHEN SUM(nl) > SUM(CASE WHEN $shown THEN 1 ELSE 0 END) THEN ' and ' || (SUM(nl) - SUM(CASE WHEN $shown THEN 1 ELSE 0 END)) || ' more' ELSE '' END END AS $(PdSqlAlias 'Not loaded yet')"
    $fresh = PdSqlIdent 'Feed_DataFreshness'
    if ($known -or $Extra.Count) {
        if ($feeds.Count -eq 0) { $sql = "SELECT 'no source read' AS $(PdSqlAlias 'Oldest data'), '-' AS $(PdSqlAlias 'Newest data'), '-' AS $(PdSqlAlias 'Oldest source'), '-' AS $(PdSqlAlias 'Not loaded yet')" }
        else { $x = 'VALUES ' + ((@($feeds) | ForEach-Object { '(' + (PdSqlLiteral $_) + ')' }) -join ',') }
    }
    else {
        # no store at generation time: the same derivation, made when the panel runs, from the views the queries read
        $views = @(@(foreach ($t in $Texts) { foreach ($m in [regex]::Matches($t, '(?i)\b(?:FROM|JOIN)\s+"([A-Za-z_][A-Za-z0-9_]*)"')) { $m.Groups[1].Value } }) | Sort-Object -Unique -CaseSensitive | Where-Object { $_ -notin 'Feed_DataFreshness', $script:PdFeedStateTable, $script:PdBasisTable })
        $x = "SELECT DISTINCT Feed FROM $(PdSqlIdent $script:PdFeedStateTable) WHERE $(PdSqlIdent 'View') IN (" + (($views | ForEach-Object { PdSqlLiteral $_ }) -join ',') + ") AND Role <> 'evidence'"
    }
    if (-not $sql) { $sql = "WITH x(Feed) AS ($x), f AS (SELECT x.Feed AS Feed, ff.LastCompleteEndedUtc AS E, ff.LastCompleteLoadId AS L FROM x LEFT JOIN $fresh ff ON ff.Feed = x.Feed), g AS (SELECT Feed, E, CASE WHEN typeof(L) = 'null' THEN 1 ELSE 0 END AS nl, SUM(CASE WHEN typeof(L) = 'null' THEN length(Feed) + 2 ELSE 0 END) OVER (ORDER BY Feed) AS cum, SUM(CASE WHEN typeof(L) = 'null' THEN 1 ELSE 0 END) OVER (ORDER BY Feed) AS rn FROM f) SELECT $oldest, $newest, $source, $never FROM g" }
    $p = New-PdgStatPanel 'Data as of' "[head] The oldest last-complete END time among the feeds this page reads that have loaded (the list is derived from the views its queries read, never typed in the definition), the newest, the feed that sets the oldest, and on a line of its own the feeds that never loaded. A row can be stamped later than the oldest time, never earlier." $sql $Grid 'string' 0 'not loaded yet' 'not loaded yet' $true $true
    $p.options.orientation = 'horizontal'; $p.options.textMode = 'value_and_name'
    $p.options.text = [ordered]@{ valueSize = $script:PdSentenceSize; titleSize = $script:PdCaptionSize }
    $p
}

function New-PdgDashboard($Def, $Page, $Uids, $VarOrder, $RailPages, [int]$Limit, [string]$Footer, [string]$DsUid, [string]$DsName, [bool]$MoneyPanel = $true, $Facts = $null) {
    $panels = [System.Collections.Generic.List[object]]::new()
    $script:PdgBasisVars = [ordered]@{}
    $x0 = $script:PdRailWidth; $cw = $script:PdContentWidth
    $head = "**$($Def.Title)** &nbsp; $($Page.Name)`n`n$($Page.Question)"
    $hh = Get-PdTextHeight $head $cw $script:PdHeadHeight      # a long question makes the head band higher, it is never cut
    $panels.Add([ordered]@{ type = 'text'; title = ''; description = '[head]'; transparent = $true; gridPos = (PdgGrid $x0 0 $cw $hh); options = [ordered]@{ mode = 'markdown'; content = $head } })
    $ps = [string]$Def.PackStatusView
    $asOfAt = $panels.Count; $panels.Add($null)      # the "Data as of" panel: written after the visuals, because its feeds are the feeds of the views they read
    # the money note only for a pack that has one (New-PdgPack decides it from the columns of the pack status view): a pack with no money gets no money panel
    if ($MoneyPanel) { $panels.Add((New-PdgStatPanel 'Money' '[head] the money note of the pack status view' "SELECT $(PdSqlIdent $script:PdMoneyNoteColumn) AS $(PdSqlAlias 'Money') FROM $(PdSqlIdent $ps)" (PdgGrid ($x0 + 12) $hh 6 $script:PdStatusHeight) 'string' $null $script:PdTexts.NoData 'no data' $true)) }
    $y = $hh + $script:PdStatusHeight
    if ($Page.ListsFindings) {
        $panels.Add([ordered]@{ type = 'text'; title = ''; description = '[signals] fixed line of every page that lists findings or reclaim candidates'; transparent = $true; gridPos = (PdgGrid $x0 $y $cw $script:PdNoteHeight); options = [ordered]@{ mode = 'markdown'; content = $script:PdTexts.Signals } })
        $y += $script:PdNoteHeight
    }
    # a page with a time series opened directly takes the default range of the dashboard; the rail opens it on the dates the data covers: said in one line, because the picker is the user's to change
    if (@(Get-PdgSeriesSources $Page).Count) {
        $th = Get-PdTextHeight $script:PdTexts.TimeRange $cw $script:PdNoteHeight
        $panels.Add([ordered]@{ type = 'text'; title = ''; description = '[timeline] one line on every page with a time series: opened directly it shows the last 90 days'; transparent = $true; gridPos = (PdgGrid $x0 $y $cw $th); options = [ordered]@{ mode = 'markdown'; content = $script:PdTexts.TimeRange } })
        $y += $th
    }
    $sd = @(PdgStrictDims $Page)
    if ($sd.Count -and $Page.NothingChosen) {
        $cond = (@($sd | ForEach-Object { PdSqlIsAll (PdgVar $_) }) -join ' AND ')
        $sql = "SELECT CASE WHEN $cond THEN $(PdSqlLiteral ([string]$Page.NothingChosen)) END AS $(PdSqlAlias 'Note')"
        $np = New-PdgStatPanel '' 'mgg-nothing-chosen' $sql (PdgGrid $x0 $y $cw $script:PdNoteHeight) 'string' $null ' ' ' ' $true
        $np.options.justifyMode = 'auto'
        $panels.Add($np); $y += $script:PdNoteHeight
    }
    foreach ($row in @($Page.Rows)) {
        foreach ($sub in @(Split-PdgRow $Page $row)) {
            $sub = @($sub); $sum = 0; foreach ($i in $sub) { $sum += $i.Span }
            $start = 0; $rowH = 0; $cum = 0; $capH = 0; $at = @()
            foreach ($i in $sub) {
                $s0 = [int][Math]::Floor($cum * 12.0 / $sum + 0.5); $cum += $i.Span; $s1 = [int][Math]::Floor($cum * 12.0 / $sum + 0.5)
                $at += , @($s0, ($s1 - $s0)); $capH = [Math]::Max($capH, (Get-PdgCaptionRows $i $s0 ($s1 - $s0)))
            }
            $n = 0
            foreach ($i in $sub) {
                $s0 = $at[$n][0]; $sp = $at[$n][1]; $n++
                $r = Add-PdgVisual $Def $Page $i $s0 $sp $y $Limit $Uids $capH
                foreach ($p in $r.Panels) { $panels.Add($p) }
                $rowH = [Math]::Max($rowH, $r.H)
            }
            $y += $rowH
        }
    }
    $rail = New-PdgRail $Def $Uids[[string]$Page.Name] $Uids $RailPages ([string][char]0x25B6) @($VarOrder | ForEach-Object { PdgVar $_ })
    $panels.Insert(0, $rail)
    $bottom = [Math]::Max($y, $rail.gridPos.h)
    $panels.Add([ordered]@{ type = 'text'; title = ''; description = 'mgg-footer'; transparent = $true; gridPos = (PdgGrid 0 $bottom $script:PdGridWidth 2); options = [ordered]@{ mode = 'markdown'; content = $Footer } })
    $asOfAt++      # the rail went in front
    # a dashboard with no time series has no time axis: its time picker is hidden and its range is a constant, never the clock (the SQL never reads it)
    $hasTs = (@($panels | Where-Object { $_.type -eq 'timeseries' }).Count -gt 0)
    $vars = @([ordered]@{ type = 'datasource'; name = 'ds'; label = 'Data source'; query = 'frser-sqlite-datasource'; refresh = 1; regex = ''; hide = 0; current = [ordered]@{ selected = $true; text = $DsName; value = $DsUid } })
    foreach ($dn in $VarOrder) { $vars += (New-PdgVariable $Def $dn ($dn -in @($Page.Filters))) }
    foreach ($q in $script:PdgBasisVars.Keys) { $vars += (New-PdgBasisVariable $script:PdgBasisVars[$q] $q) }
    $texts = @(foreach ($p in $panels) { if ($p) { foreach ($t in @($p.targets)) { if ($t) { [string]$t.rawQueryText } } } }) + @(foreach ($v in $vars) { if ($v.query -and $v.type -eq 'query') { [string]$v.query } })
    $extra = @(@($Def.AsOfFeeds) + @($Page.AsOfFeeds) | Where-Object { $_ } | ForEach-Object { [string]$_ })
    $panels[$asOfAt] = New-PdgAsOfPanel $texts $extra $Facts (PdgGrid $x0 $hh $(if ($MoneyPanel) { 12 } else { $cw }) $script:PdStatusHeight)
    $n = 0; foreach ($p in $panels) { $n++; $p['id'] = $n }
    [ordered]@{ id = $null; uid = [string]$Uids[[string]$Page.Name + '|uid']; title = "$($Def.Title): $($Page.Name)"; description = [string]$Page.Question; tags = @('mgg', 'mgg-generated')
        editable = $true; graphTooltip = 0; schemaVersion = 39; version = 1; refresh = ''; time = $(if ($hasTs) { [ordered]@{ from = 'now-90d'; to = 'now' } } else { [ordered]@{ from = '2000-01-01T00:00:00.000Z'; to = '2100-01-01T00:00:00.000Z' } }); timepicker = [ordered]@{ hidden = (-not $hasTs) }; timezone = 'utc'
        links = @(); annotations = [ordered]@{ list = @() }; templating = [ordered]@{ list = $vars }; panels = @($panels) }
}

# The slug of a page (its Topic, else its Name), the file a page is written to and its dashboard uid.
# The uid of a generated page is 'mggp_<pack>_<slug>': pack and slug hold lower-case letters, digits and hyphens only, so the underscore separates them and two different (pack, slug) pairs never
# give one uid ('licences-briefing' + '' and 'licences' + 'briefing' did), and no hand-built dashboard has it (those are 'mgg-...': tests\Test-PageDefGrafana.ps1, U1 to U3). Grafana takes at most
# 40 characters: a longer one is cut and ends in eight hex digits of the SHA-256 of the whole. Two pages of one run with one uid or one file stop the run (New-PdgPack).
$script:PdgUidPrefix = 'mggp_'
function Get-PdgSlugText([string]$Text) { ($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-') }
function Get-PdgPageSlug($Page) { Get-PdgSlugText $(if ($Page.Topic) { [string]$Page.Topic } else { [string]$Page.Name }) }
function Get-PdgFileName($Def, $Page) { "$(Get-PdgSlugText ([string]$Def.Pack))-$(Get-PdgPageSlug $Page)".Trim('-') + '.json' }
function Get-PdgUid($Def, $Page) {
    $uid = "$($script:PdgUidPrefix)$(Get-PdgSlugText ([string]$Def.Pack))_$(Get-PdgPageSlug $Page)"
    if ($uid.Length -le 40) { return $uid }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hex = -join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($uid))[0..3] | ForEach-Object { $_.ToString('x2') }) } finally { $sha.Dispose() }
    $uid.Substring(0, 31) + '_' + $hex
}
# the whole pack: file name -> dashboard (ordered hashtable). A page marked Simulation = $true is drawn only when it has a Selection (a dimension whose chosen keys the page recalculates over); without one it is left out.
# $Facts (Get-PdFacts, the columns of the views in a store), when given, decides what depends on the store: a pack whose pack status view has no MoneyNote column has no money, and gets no
# Money panel in the head band (said in $script:PdgNotes, which the command prints). Without $Facts the panel is written, as the format describes the view.
$script:PdgNotes = @()
function New-PdgPack($Def, [int]$Limit, [string]$Footer, [string]$DsUid = 'mgg', [string]$DsName = 'MGG', [string]$BasePath = '', $Facts = $null) {
    # a file may have no Dimensions, no Views or no Needs (a page with no filters needs none): the generator reads them as empty tables, never as nothing to index
    if ($null -eq $Def.Dimensions -or $null -eq $Def.Views -or $null -eq $Def.Needs) { $c = [ordered]@{}; foreach ($k in $Def.Keys) { $c[$k] = $Def[$k] }; foreach ($k in 'Dimensions', 'Views', 'Needs') { if ($null -eq $c[$k]) { $c[$k] = @{} } }; $Def = $c }
    $script:PdgBase = $(if ($BasePath) { $BasePath } else { $null })
    $script:PdgNotes = @()
    $pages = @($Def.Pages | Where-Object { -not ($_.Simulation -and -not $_.Selection) })
    # two pages of one run never share a uid or a file: the second would replace the first in Grafana (or on disk) without a word
    $seenUid = @{}; $seenFile = @{}
    foreach ($p in $pages) {
        $u = Get-PdgUid $Def $p; $f = Get-PdgFileName $Def $p
        if ($seenUid.ContainsKey($u)) { throw "pages '$($seenUid[$u])' and '$($p.Name)' would get the same dashboard uid '$u' (the uid comes from the pack and the page's Topic, else its Name, in lower case with every other character as a hyphen): give one of them another Topic or Name" }
        if ($seenFile.ContainsKey($f)) { throw "pages '$($seenFile[$f])' and '$($p.Name)' would be written to the same file '$f': give one of them another Topic or Name" }
        $seenUid[$u] = [string]$p.Name; $seenFile[$f] = [string]$p.Name
    }
    $uids = @{}; foreach ($p in $pages) { $uids[[string]$p.Name] = Get-PdgUid $Def $p; $uids[[string]$p.Name + '|uid'] = $uids[[string]$p.Name] }
    $rail = @($pages | Where-Object { -not $_.Hidden })
    $order = Get-PdgDimOrder $Def
    $psv = [string]$Def.PackStatusView; $money = $true
    if ($Facts -and $Facts.Schema.ContainsKey($psv) -and $script:PdMoneyNoteColumn -notin $Facts.Schema[$psv]) {
        $money = $false
        $script:PdgNotes += "pack '$($Def.Pack)' has no money: its pack status view '$psv' has no column $($script:PdMoneyNoteColumn), so the Money panel of the head band is left out"
    }
    $out = [ordered]@{}
    foreach ($p in $pages) { $out[(Get-PdgFileName $Def $p)] = New-PdgDashboard $Def $p $uids $order $rail $Limit $Footer $DsUid $DsName $money $Facts }
    $out
}

# ---- the check of the generated queries: every double-quoted name must be a column of the view it is read from.
# SQLite does not fail on a double-quoted name that is no column: it returns the name itself as a text (a panel then shows the word "MoneyNote" as its data). The generator writes every
# view and column name in double quotes, so the check reads its own text: a quoted name after AS is a name the query gives (an alias), after FROM or JOIN a view, anything else a column
# that must exist in the view of the same SELECT (the one in the same parentheses, else the enclosing one); a name the query itself gave counts in ORDER BY only.
function Get-PdgQueryProblems([string]$Sql, $Schema) {
    $problems = [System.Collections.Generic.List[string]]::new()
    $newFrame = { @{ Refs = [System.Collections.Generic.List[object]]::new(); Aliases = [System.Collections.Generic.List[string]]::new(); Views = [System.Collections.Generic.List[string]]::new(); InOrder = $false; Derived = $false } }
    $resolve = {
        param($f, $parent)
        if ($f.Views.Count) {
            $cols = @(); $known = $true
            foreach ($v in $f.Views) { if ($Schema.ContainsKey($v)) { $cols += @($Schema[$v]) } else { $known = $false; $problems.Add("the view '$v' is not in the store") } }
            if ($known) { foreach ($r in $f.Refs) { if ($r.Name -notin $cols -and -not ($r.Order -and $r.Name -in $f.Aliases)) { $problems.Add("`"$($r.Name)`" is not a column of the view '$($f.Views -join "', '")' it is read from (SQLite would show the name itself as text)") } } }
        }
        elseif ($f.Derived) { }       # reads a derived table (FROM or JOIN followed by a sub-select): the names it reads are the columns the sub-select gave, not the columns of a view
        elseif ($parent) { foreach ($r in $f.Refs) { $parent.Refs.Add(@{ Name = $r.Name; Order = [bool]$parent.InOrder }) } }
        else { foreach ($r in $f.Refs) { $problems.Add("`"$($r.Name)`" is read from no view (SQLite would show the name itself as text)") } }
        $f.Refs.Clear(); $f.Aliases.Clear(); $f.Views.Clear(); $f.InOrder = $false; $f.Derived = $false
    }
    $stack = [System.Collections.Generic.Stack[object]]::new(); $cur = & $newFrame; $prev = ''
    foreach ($m in [regex]::Matches($Sql, "(?<sq>'(?:[^']|'')*')|(?<dq>`"(?:[^`"]|`"`")*`")|(?<var>\`$\{[^}]*\})|(?<word>[A-Za-z_][A-Za-z0-9_]*)|(?<open>\()|(?<close>\))|(?<other>\S)")) {
        if ($m.Groups['sq'].Success -or $m.Groups['var'].Success) { $prev = 'LITERAL' }
        elseif ($m.Groups['open'].Success) { if ($prev -in 'FROM', 'JOIN') { $cur.Derived = $true }; $stack.Push($cur); $cur = & $newFrame; $prev = '(' }
        elseif ($m.Groups['close'].Success) { $parent = $(if ($stack.Count) { $stack.Pop() } else { $null }); & $resolve $cur $parent; if ($parent) { $cur = $parent }; $prev = ')' }
        elseif ($m.Groups['word'].Success) {
            $w = $m.Value.ToUpperInvariant()
            if ($w -eq 'UNION') { & $resolve $cur $(if ($stack.Count) { $stack.Peek() } else { $null }) } elseif ($w -eq 'ORDER') { $cur.InOrder = $true }
            $prev = $w
        }
        elseif ($m.Groups['dq'].Success) {
            $name = $m.Value.Substring(1, $m.Value.Length - 2).Replace('""', '"')
            if ($prev -eq 'AS') { $cur.Aliases.Add($name) } elseif ($prev -in 'FROM', 'JOIN') { $cur.Views.Add($name) } else { $cur.Refs.Add(@{ Name = $name; Order = [bool]$cur.InOrder }) }
            $prev = 'NAME'
        }
        else { $prev = $m.Value }
    }
    while ($stack.Count) { $parent = $stack.Pop(); & $resolve $cur $parent; $cur = $parent }
    & $resolve $cur $null
    @($problems | Select-Object -Unique)
}
# every panel query and every variable query of a generated pack against the columns of the store; one message per fault, naming the dashboard, the panel and the name
function Test-PdgPackIdentifiers($Pack, $Facts) {
    $out = @()
    foreach ($k in $Pack.Keys) {
        $d = $Pack[$k]
        foreach ($p in @($d.panels)) {
            $what = $(if ($p.description) { [string]$p.description } else { [string]$p.title }); if ($p.title -and $p.description) { $what += " ($($p.title))" }
            foreach ($t in @($p.targets)) { foreach ($e in @(Get-PdgQueryProblems ([string]$t.rawQueryText) $Facts.Schema)) { $out += "dashboard '$k' panel '$what': $e" } }
        }
        foreach ($v in @($d.templating.list)) { if ($v.type -eq 'query') { foreach ($e in @(Get-PdgQueryProblems ([string]$v.query) $Facts.Schema)) { $out += "dashboard '$k' variable '$($v.name)': $e" } } }
    }
    @($out)
}
