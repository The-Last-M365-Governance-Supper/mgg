# Validation of a page definition (docs\page-definition.md) against the format and, when facts about a store are given, against that store.
# Shared by the Grafana generator and by the evaluator; it writes no SQL and draws nothing. Dot-sourced.
#   Get-PdFacts -Store <open store> -Definition <hashtable>   -> @{ Schema = view -> column names; Topics = ...; Verdicts = ... }  (read-only queries)
#   Test-PdDefinition -Definition <hashtable> [-Facts <facts>] -> list of error strings, each naming the page and the visual Id (empty = valid)
#   Read-PdDefinitionFile -Path <pages file>                    -> the hashtable of the file, of any size; the file is data and is never run
$script:PdTop = 'Format', 'Pack', 'Title', 'StatusView', 'VerdictView', 'PackStatusView', 'Dimensions', 'Views', 'Pages', 'Needs', 'WaitsForViews', 'AsOfFeeds'
$script:PdNeed = 'View', 'Where', 'Words', 'Money', 'WordsFrom', 'Holds', 'Mark'
$script:PdShortMax = 16      # the most characters of the short words a tile says (Mgg_ViewBasis.Short, and the Words of a need with WordsFrom)
$script:PdBasisTable = 'Mgg_ViewBasis'; $script:PdFeedStateTable = 'Mgg_ViewFeedState'      # the kept tables of what a figure rests on (reports\home): the default need of every visual reads them
$script:PdDim = 'View', 'Label', 'Key', 'Title', 'Within', 'Search'
$script:PdPage = 'Topic', 'Name', 'Question', 'Filters', 'Hidden', 'DrillKey', 'Rows', 'RailHint', 'Simulation', 'Selection', 'NothingChosen', 'ListsFindings', 'Decision', 'WaitsForViews', 'AsOfFeeds'
$script:PdKinds = @{
    Verdict = 'Id', 'Kind', 'Span', 'Height', 'Verdict', 'Topic', 'Size', 'Source', 'Note', 'NoteFrom', 'NoteColumn'
    Tile    = 'Id', 'Kind', 'Span', 'Height', 'Title', 'Source', 'Note', 'NoteFrom', 'NoteColumn', 'Value', 'StateFrom', 'Needs', 'Subject', 'Basis'
    Table   = 'Id', 'Kind', 'Span', 'Height', 'Title', 'Source', 'Note', 'NoteFrom', 'NoteColumn', 'View', 'Columns', 'Sort', 'Drill', 'GroupBy', 'AlsoFlat', 'Where', 'Totals', 'Subject', 'Needs', 'Basis', 'ShowSentence'
    Chart   = 'Id', 'Kind', 'Span', 'Height', 'Title', 'Source', 'Note', 'NoteFrom', 'NoteColumn', 'Form', 'View', 'Category', 'Series', 'Values', 'Sort', 'Where', 'Subject', 'Needs', 'Basis', 'ShowSentence'
    Strip   = 'Id', 'Kind', 'Span', 'Height', 'Title', 'Source', 'Note', 'NoteFrom', 'NoteColumn', 'Parts', 'Needs', 'Basis', 'ShowSentence'
    Note    = 'Id', 'Kind', 'Span', 'Height', 'Text'
    Banner  = 'Id', 'Kind', 'Span', 'Height', 'Text', 'State'
}
$script:PdValueKeys = 'Agg', 'View', 'Column', 'Where', 'Format', 'UnitFrom', 'Empty'
$script:PdAggs = 'count', 'distinct', 'sum', 'min', 'max', 'value'
$script:PdOps = 'eq', 'ne', 'gt', 'ge', 'lt', 'le', 'in', 'empty', 'filled'
$script:PdFormats = 'whole', 'one', 'percent', 'date', 'datetime', 'text'
$script:PdStateKeys = 'good', 'warn', 'crit', 'neutral'
# product lines the format enforces (docs\page-definition.md, section 10): names that present a person as the one who did an action, a person's own sign-in activity, money
# No actor. Refused: the word actor or initiator, "who did", and an action followed by "by" (changed by, assigned by ...), because such a name presents a person as the one who did an action.
# Not refused: the same action when the name itself says that a group, an entity, a policy or a rule did it, directly or after one word (AssignedByGroupId, 'Assigned by group',
# AssignedByListedGroup, CreatedByPolicy): that names a mechanism or an object, not a person. A person of that object is refused again (AssignedByGroupOwner, ...Member, ...Manager, ...Admin).
# "actor" counts as a word only (Actor, ChangeActor, 'actor name'), not as letters inside another word (Factor, Contractor).
$script:PdActorPattern = '(?i)((?-i:(?<![A-Za-z])[Aa]ctor|(?<=[a-z])Actor|(?<![A-Za-z])ACTOR)|(done|performed|changed|modified|created|deleted|initiated|updated|executed|assigned|removed|added|granted|revoked|approved|requested)[ _]?by(?![ _]?((?-i:[A-Z]?[a-z]+)[ _]?)?(group|entity|policy|rule)(?![ _]?(owner|member|manager|admin)))|initiator|who[ _]?did)'
$script:PdSignInPattern = '(?i)(last[ _]?sign[ _-]?in|last[ _]?log[ _]?on|last[ _]?activity|days[ _]?inactive|inactive[ _]?days|days[ _]?since[ _]?(sign|log)|sign[ _-]?in[ _]?(days|age)|never[ _]?signed)'
# Money. A column name that says an amount: cost, price, money, saving, spend, amount, budget, per year, per month, yearly, monthly, annual, EUR, USD. Not an amount: a count of what has or lacks
# a price (Priced, Unpriced, NotPriced, SeatsNoPrice) and words about money (a name that ends in Note, Sentence or Reason). A name that ends in Text is an amount the engine wrote as text with its
# currency in it. The currency itself is a column whose name says currency.
$script:PdMoneyPattern = '(?i)(cost|(?<!no[ _]?|not[ _]?|without[ _]?|un)price(?!d)|money|saving|spend|amount|budget|per[ _]?(year|month)|yearly|monthly|annual|\beur\b|\busd\b)'
$script:PdMoneyWordsPattern = '(Note|Sentence|Reason)$'
$script:PdMoneyTextPattern = 'Text$'
$script:PdCurrencyPattern = '(?i)currenc'
$script:PdMoneyNoteColumn = 'MoneyNote'      # the documented money note of the pack status view ('Money in EUR at price table prices')
$script:PdFindingViewPattern = '(?i)(finding|action|reclaim|candidate)'

# Reads a pages file of any size. Import-PowerShellDataFile stops at a fixed number of parsed elements (a file of about 18 real pages) with a message about "dynamic expressions";
# -SkipLimitCheck lifts that limit only: the value is still built by the parser's safe evaluation (constants, arrays, hashtables, $null, $true, $false), which runs no command, no method,
# no sub-expression and reads no other variable. On top of that the file must be exactly one hashtable literal and nothing else, so a statement beside the data is refused, not ignored.
function Read-PdDefinitionFile([string]$Path) {
    $full = (Resolve-Path -LiteralPath $Path).ProviderPath
    $tokens = $null; $perr = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$perr)
    if (@($perr).Count) { throw "pages file '$Path' is not readable: line $($perr[0].Extent.StartLineNumber): $($perr[0].Message)" }
    $only = $null
    if (-not $ast.ParamBlock -and -not $ast.BeginBlock -and -not $ast.ProcessBlock -and -not $ast.DynamicParamBlock -and @($ast.UsingStatements).Count -eq 0 -and $ast.EndBlock -and $ast.EndBlock.Statements.Count -eq 1) {
        $st = $ast.EndBlock.Statements[0]
        if ($st -is [System.Management.Automation.Language.PipelineAst] -and $st.PipelineElements.Count -eq 1 -and $st.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst] -and @($st.PipelineElements[0].Redirections).Count -eq 0) { $only = $st.PipelineElements[0].Expression }
    }
    if ($only -isnot [System.Management.Automation.Language.HashtableAst]) { throw "pages file '$Path' is not a data file: it must hold one hashtable (@{ ... }) and nothing else; a pages file is data and is never run" }
    # every element of the file is one of the kinds data is made of; a variable is $null, $true or $false (not even an environment variable: the file means the same on every host)
    $plain = 'ScriptBlockAst', 'NamedBlockAst', 'StatementBlockAst', 'PipelineAst', 'CommandExpressionAst', 'HashtableAst', 'ArrayExpressionAst', 'ArrayLiteralAst', 'ParenExpressionAst', 'ConstantExpressionAst', 'StringConstantExpressionAst', 'ExpandableStringExpressionAst', 'VariableExpressionAst', 'UnaryExpressionAst'
    foreach ($node in $ast.FindAll({ $true }, $true)) {
        $kind = $node.GetType().Name; $ok = ($kind -in $plain)
        if ($ok -and $kind -eq 'VariableExpressionAst') { $ok = ($node.VariablePath.UserPath -in 'null', 'true', 'false') }
        if ($ok -and $kind -eq 'ExpandableStringExpressionAst') { $ok = (@($node.NestedExpressions).Count -eq 0) }
        if ($ok -and $kind -eq 'UnaryExpressionAst') { $ok = ([string]$node.TokenKind -in 'Minus', 'Plus', 'Comma') }
        if (-not $ok) { throw "pages file '$Path' is not a data file: line $($node.Extent.StartLineNumber) holds something that is not plain data ($($node.Extent.Text.Split("`n")[0].Trim())); only texts, numbers, lists, hashtables, `$null, `$true and `$false are data, and a pages file is never run" }
    }
    try { Import-PowerShellDataFile -LiteralPath $full -SkipLimitCheck -ErrorAction Stop }
    catch { throw "pages file '$Path' is not a data file: it holds something that is not plain data (a command, a method call, a variable other than `$null, `$true and `$false, or text with a sub-expression); a pages file is data and is never run" }
}
function Get-PdFacts($Store, $Definition) {
    $schema = @{}
    $views = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($v in @($Definition.StatusView, $Definition.VerdictView, $Definition.PackStatusView) + @($Definition.Views.Keys) + @($Definition.Dimensions.Values | ForEach-Object { $_.View }) + @($Definition.WaitsForViews) + @($Definition.Needs.Values | ForEach-Object { $_.View }) + @($Definition.Pages | ForEach-Object { $_.WaitsForViews })) { if ($v) { [void]$views.Add([string]$v) } }
    foreach ($p in @($Definition.Pages)) { foreach ($row in @($p.Rows)) { foreach ($x in @($row)) { if ($x -is [System.Collections.IDictionary]) {
        foreach ($c in @($x.View, $x.Value.View, $x.NoteColumn.View) + @(@($x.Parts) | ForEach-Object { $_.View })) { if ($c) { [void]$views.Add([string]$c) } } } } } }
    foreach ($b in 'Mgg_ViewBasis', 'Mgg_ViewFeedState', 'Feed_DataFreshness') { [void]$views.Add($b) }
    foreach ($v in $views) {
        if ($v -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { continue }
        $cols = @(Invoke-MggQuery -Store $Store -Sql "SELECT name FROM pragma_table_info('$v')" | ForEach-Object { [string]$_.name })
        if ($cols.Count) { $schema[$v] = $cols }
    }
    $topics = @(); $verd = @()
    if ($Definition.StatusView -and $schema.ContainsKey([string]$Definition.StatusView)) { $topics = @(Invoke-MggQuery -Store $Store -Sql "SELECT Topic FROM $($Definition.StatusView)" | ForEach-Object { [string]$_.Topic }) }
    if ($Definition.VerdictView -and $schema.ContainsKey([string]$Definition.VerdictView)) { $verd = @(Invoke-MggQuery -Store $Store -Sql "SELECT Verdict FROM $($Definition.VerdictView)" | ForEach-Object { [string]$_.Verdict }) }
    # the feeds each view rests on (kept table Mgg_ViewFeedState: View, Feed, Role main/other/evidence), for the "Data as of" panel of a generated page; empty when the store has no such table
    $viewFeeds = @{}
    if ($schema.ContainsKey($script:PdFeedStateTable) -and @(@('View', 'Feed', 'Role') | Where-Object { $_ -cnotin $schema[$script:PdFeedStateTable] }).Count -eq 0) {
        foreach ($r in @(Invoke-MggQuery -Store $Store -Sql "SELECT DISTINCT ""View"", Feed, Role FROM $($script:PdFeedStateTable)")) {
            $k = ([string]$r.View).ToLowerInvariant(); if (-not $viewFeeds.ContainsKey($k)) { $viewFeeds[$k] = [System.Collections.Generic.List[object]]::new() }
            $viewFeeds[$k].Add(@{ Feed = [string]$r.Feed; Role = [string]$r.Role })
        }
    }
    @{ Schema = $schema; Topics = $topics; Verdicts = $verd; ViewFeeds = $viewFeeds }
}


# validation state of one Test-PdDefinition run (script scope: the helpers below report into it)
function PdvErr([string]$m) {
    $p = $script:PdvPage; $i = $script:PdvId
    if ($i) { $script:PdvErrors.Add("page '$p' visual '$i': $m") } elseif ($p -ne '(file)') { $script:PdvErrors.Add("page '$p': $m") } else { $script:PdvErrors.Add("file: $m") }
}
function PdvView($v, [string]$what) {
    if (-not $v) { PdvErr "${what}: no view given"; return $false }
    if ($script:PdvFacts -and -not $script:PdvFacts.Schema.ContainsKey([string]$v)) { PdvErr "${what}: view '$v' does not exist in the store"; return $false }
    $true
}
function PdvCol($v, $c, [string]$what) {
    if (-not $c) { PdvErr "${what}: no column given"; return }
    if ($script:PdvFacts -and $script:PdvFacts.Schema.ContainsKey([string]$v) -and [string]$c -cnotin $script:PdvFacts.Schema[[string]$v]) { PdvErr "${what}: column '$c' is not in view '$v'" }
}
function PdvUnknown($h, $allowed, [string]$what) { foreach ($k in @($h.Keys)) { if ([string]$k -cnotin $allowed) { PdvErr "${what}: unknown key '$k'" } } }
function PdvCondition($v, $c, [string]$w, [int]$Depth = 0) {
    if ($c -isnot [System.Collections.IDictionary]) { PdvErr "${w}: a condition is not a hashtable"; return }
    if ($c.Contains('Any')) {
        PdvUnknown $c ('Any') "$w condition"
        if ($Depth -gt 0) { PdvErr "${w}: an OR group inside an OR group is not drawn" }
        if (@($c.Any).Count -lt 2) { PdvErr "${w}: an OR group (Any) needs at least two conditions" }
        foreach ($x in @($c.Any)) { PdvCondition $v $x $w ($Depth + 1) }
        return
    }
    PdvUnknown $c ('Column', 'Op', 'Value') "$w condition"
    if ([string]$c.Op -cnotin $script:PdOps) { PdvErr "${w}: unknown Op '$($c.Op)'" }
    PdvCol $v $c.Column "$w Where"
}
function PdvNeedNames($names, [string]$w) {
    foreach ($n in @($names | Where-Object { $_ })) { if (-not $script:PdvNeeds.Contains([string]$n)) { PdvErr "${w}: Needs '$n' is not in the file's Needs table" } }
}
# the default need and the opt-out: Basis = 'off' (the visual rests on no feed: a setup or status count), or a list of views whose basis the visual rests on instead of its own view; a Table's Needs are needs with
# WordsFrom over the two kept tables (its words row names the need's view once more, which a kept table allows)
function PdvBasisKeys($x, [string]$kind) {
    if ($x.Contains('Basis')) {
        $b = $x.Basis
        if ($b -is [string]) { if ($b -cne 'off') { PdvErr "Basis is 'off' or a list of views (is '$b')" } }
        elseif (@($b).Count -eq 0 -or @($b | Where-Object { $_ -isnot [string] -or $_ -notmatch '^[A-Za-z_][A-Za-z0-9_]*$' }).Count) { PdvErr "Basis is 'off' or a list of view names" }
        else { foreach ($v in @($b)) { [void](PdvView $v 'Basis') } }
    }
    if ($x.Contains('ShowSentence') -and $x.ShowSentence -isnot [bool]) { PdvErr 'ShowSentence is $true or $false' }
    if ($kind -eq 'Table') {
        foreach ($n in @($x.Needs | Where-Object { $_ })) {
            if (-not $script:PdvNeeds.Contains([string]$n)) { continue }
            $nd = $script:PdvNeeds[[string]$n]
            if ($nd.Mark) { continue }
            if (-not $nd.WordsFrom -or ([string]$nd.View -cnotin $script:PdBasisTable, $script:PdFeedStateTable)) { PdvErr "Needs '$n': a Table takes only needs with WordsFrom over $($script:PdBasisTable) or $($script:PdFeedStateTable) (its words stand in place of the rows, and the need's view is named once more in the statement: only a kept table allows that)" }
        }
    }
}
function PdvNoWordsFrom($names, [string]$w) { foreach ($n in @($names | Where-Object { $_ })) { if ($script:PdvNeeds.Contains([string]$n) -and ($script:PdvNeeds[[string]$n].WordsFrom -or $script:PdvNeeds[[string]$n].Mark)) { PdvErr "${w}: Needs '$n' has WordsFrom, which a tile, a table, a chart or a strip takes, not a column or a total" } } }
function PdvHasMoneyNeed($names) { foreach ($n in @($names | Where-Object { $_ })) { if ($script:PdvNeeds.Contains([string]$n) -and $script:PdvNeeds[[string]$n].Money) { return $true } }; $false }
function PdvValue($v, [string]$w, [string[]]$Extra = @()) {
    PdvUnknown $v (@($script:PdValueKeys) + $Extra) $w
    if ([string]$v.Agg -cnotin $script:PdAggs) { PdvErr "${w}: unknown Agg '$($v.Agg)'"; return }
    if (PdvView $v.View $w) {
        if ($v.Agg -ne 'count') { PdvCol $v.View $v.Column "$w Column" }
        foreach ($c in @($v.Where | Where-Object { $_ })) { PdvCondition $v.View $c $w }
        if ($v.UnitFrom) { PdvCol $v.View $v.UnitFrom "$w UnitFrom" }
    }
    if ($v.Format -and [string]$v.Format -cnotin $script:PdFormats) { PdvErr "${w}: unknown Format '$($v.Format)'" }
    if ($v.Contains('Empty') -and $null -ne $v.Empty -and $v.Empty -isnot [int] -and $v.Empty -isnot [double]) { PdvErr "${w}: Empty is a number or `$null (a dash), not '$($v.Empty)'" }
}

function PdvDataViews($x, [string]$kind, $d) {
    switch ($kind) {
        'Verdict' { if ($x.Verdict) { @([string]$d.VerdictView) } else { @([string]$d.StatusView) } }
        'Tile' { @([string]$x.Value.View) }
        'Table' { @([string]$x.View) }
        'Chart' { @([string]$x.View) }
        'Strip' { @($x.Parts | ForEach-Object { [string]$_.View } | Select-Object -Unique) }
        default { @() }
    }
}
# Source (the views the visual reads; required) and the three forms of Note (typed text, NoteFrom a topic, NoteColumn a single-row view column)
function PdvSourceNote($x, [string]$kind, $d) {
    $data = @(PdvDataViews $x $kind $d | Where-Object { $_ })
    if ($kind -in 'Verdict', 'Tile', 'Table', 'Chart', 'Strip') {
        $src = @($x.Source | Where-Object { $_ } | ForEach-Object { [string]$_ })
        if ($src.Count -eq 0) { PdvErr 'Source is missing (the views the visual reads)' }
        else {
            $extra = @(); if ($x.NoteFrom -or $x.StateFrom) { $extra += [string]$d.StatusView }; if ($x.NoteColumn) { $extra += [string]$x.NoteColumn.View }
            foreach ($nn in @(@($x.Needs) + @(@($x.Columns) | ForEach-Object { $_.Needs }) + @(@($x.Totals) | ForEach-Object { $_.Needs }) | Where-Object { $_ })) { if ($script:PdvNeeds.Contains([string]$nn)) { $extra += [string]$script:PdvNeeds[[string]$nn].View } }
            foreach ($v in $data) { if ($v -cnotin $src) { PdvErr "Source does not list the view '$v' the visual reads" } }
            foreach ($v in $src) { if ($v -cnotin ($data + $extra)) { PdvErr "Source lists '$v', which the visual does not read" } }
        }
    }
    $forms = @('Note', 'NoteFrom', 'NoteColumn' | Where-Object { $x.Contains($_) })
    if ($forms.Count -gt 1) { PdvErr "a note is one of Note, NoteFrom, NoteColumn (found $($forms -join ', '))" }
    if ($x.Contains('Note')) {
        if ($x.Note -isnot [string] -or -not $x.Note.Trim()) { PdvErr 'Note must be one line of text' }
        elseif ($x.Note -match '\d') { PdvErr 'a typed Note must not contain a digit (a number in a note comes from a view: use NoteColumn or NoteFrom)' }
        elseif ($x.Note -match '[\r\n]') { PdvErr 'a Note is one line' }
    }
    if ($x.NoteFrom -and $script:PdvFacts -and [string]$x.NoteFrom -cnotin $script:PdvFacts.Topics) { PdvErr "NoteFrom '$($x.NoteFrom)' is not a row of the status view" }
    if ($x.NoteColumn) {
        PdvUnknown $x.NoteColumn ('View', 'Column') 'NoteColumn'
        if (PdvView $x.NoteColumn.View 'NoteColumn') { PdvCol $x.NoteColumn.View $x.NoteColumn.Column 'NoteColumn' }
    }
}

# A need is tested in the statement of the visual; a need that reads the view the visual itself reads would name that view twice in one statement (SQLite 3.54.1 expands a view again at every mention),
# so it is refused: point the need at another view, or give the visual a Where for the same condition.
function PdvOwnViewNeed($x, [string]$kind, $d) {
    $data = @(PdvDataViews $x $kind $d | Where-Object { $_ })
    $names = @(@($x.Needs) + @(@($x.Columns) | ForEach-Object { $_.Needs }) + @(@($x.Totals) | ForEach-Object { $_.Needs }) | Where-Object { $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
    foreach ($nn in $names) {
        if (-not $script:PdvNeeds.Contains($nn)) { continue }
        $nv = [string]$script:PdvNeeds[$nn].View
        if ($nv -and $nv -cin $data) { PdvErr "Needs '$nn' reads the view '$nv', which the visual itself reads: a need that points at the visual's own view is refused (one statement names a view once); point the need at another view, or put its condition in the visual's Where" }
    }
}
# names of the columns a visual shows (for the product lines)
function PdvShownNames($x, [string]$kind) {
    $n = @()
    switch ($kind) {
        'Tile' { $n += [string]$x.Value.Column }
        'Table' { foreach ($c in @($x.Columns)) { $n += [string]$c.Header; $n += [string]$c.Column; if ($c.Bar) { $n += [string]$c.Bar.Column; foreach ($pt in @($c.Bar.Parts)) { $n += [string]$pt.Column } } } }
        'Chart' { $n += [string]$x.Category; $n += [string]$x.Series; foreach ($v in @($x.Values)) { $n += [string]$v.Column; $n += [string]$v.Label } }
        'Strip' { foreach ($pt in @($x.Parts)) { $n += [string]$pt.Column; $n += [string]$pt.Label } }
    }
    @($n | Where-Object { $_ })
}
# product lines: "Signals, not proof." on a page that lists findings; no column that presents a person as the one who did an action; no person's last sign-in or days inactive on a decision
# page (an application's sign-in activity is allowed: Subject = 'Application'); money only with a price list loaded, otherwise the words (Needs entry marked Money)
function PdvProduct($x, [string]$kind, $p, $d) {
    $names = @(PdvShownNames $x $kind)
    foreach ($nm in $names) { if ($nm -match $script:PdActorPattern) { PdvErr "'$nm' presents a person as the one who did an action; MGG reports owners of objects, never the actors of events" } }
    if ($script:PdvDecision -and [string]$x.Subject -cne 'Application') {
        foreach ($nm in $names) { if ($nm -match $script:PdSignInPattern) { PdvErr "'$nm' is a person's own sign-in activity on a decision page (a decision page is one that lists findings or is marked Decision); an application's activity is allowed with Subject = 'Application'" } }
    }
    if ($x.Contains('Subject') -and [string]$x.Subject -cnotin 'Application', 'Person') { PdvErr "Subject is 'Application' or 'Person' (is '$($x.Subject)')" }
    if ($kind -eq 'Table' -and ([string]$x.View -match $script:PdFindingViewPattern) -and -not $p.ListsFindings) { PdvErr "lists findings or reclaim candidates (view '$($x.View)') but the page is not marked ListsFindings, so the line 'Signals, not proof.' would be missing" }
    # Money, two conditions, on every kind: (1) the price list is loaded, else the words: a Needs entry marked Money; (2) the amount carries its currency.
    # A figure that is an aggregate (tile, strip part, chart value, total) carries it with UnitFrom, which also keeps two currencies from being added up. A table cell or bar carries it when the
    # table also shows the currency column, or when the visual's note is the money note of the pack status view; an amount the engine wrote as text (a ...Text column) has it in the text.
    switch ($kind) {
        'Tile' { PdvMoneyValue $x.Value $x.Needs "'$($x.Value.Column)'" '' }
        'Strip' { foreach ($pt in @($x.Parts)) { PdvMoneyValue $pt $x.Needs "part '$($pt.Label)'" ' on the Strip' } }
        'Chart' { foreach ($v in @($x.Values)) { PdvMoneyValue $v $x.Needs "value '$($v.Label)'" ' on the Chart' } }
        'Table' {
            $cur = Get-PdCurrencyColumn $x; $mnote = Test-PdMoneyNote $x $d
            foreach ($c in @($x.Columns)) {
                $cols = @(if ($c.Bar) { if ($c.Bar.Parts) { @($c.Bar.Parts) | ForEach-Object { [string]$_.Column } } else { [string]$c.Bar.Column } } else { [string]$c.Column })
                $amount = [bool]$c.Money -or @($cols | Where-Object { Test-PdAmountName $_ }).Count -gt 0
                if (-not $amount) { continue }
                $text = (-not $c.Bar -and (Test-PdAmountText ([string]$c.Column)))
                if (-not (PdvHasMoneyNeed $c.Needs)) { PdvErr "money (column '$($c.Header)') without a Needs entry marked Money: money is shown only while a price list is loaded, otherwise the words" }
                if (-not $text -and -not $cur -and -not $mnote) { PdvErr "money (column '$($c.Header)') without its currency: the table must also show the currency column, or carry the money note (NoteColumn = @{ View = '$($d.PackStatusView)'; Column = '$($script:PdMoneyNoteColumn)' })" }
                if ($c.Contains('Subtotal') -and -not $text -and -not $cur) { PdvErr "money (column '$($c.Header)') with a Subtotal needs the currency column in the table: a subtotal never adds up two currencies" }
            }
            foreach ($tt in @($x.Totals | Where-Object { $_ })) {
                $tc = @($x.Columns | Where-Object { [string]$_.Header -ceq [string]$tt.Header -and -not $_.Bar })
                if ($tc.Count -eq 1 -and -not $tt.UnitFrom -and [string]$tt.Agg -cnotin 'count', 'distinct' -and ($tc[0].Money -or (Test-PdAmountName ([string]$tc[0].Column))) -and -not (Test-PdAmountText ([string]$tc[0].Column))) { PdvErr "Totals '$($tt.Header)': money without its currency: a total of an amount names the currency column with UnitFrom (and a Needs entry marked Money)" }
            }
        }
    }
}
# an amount by the name of its column; an amount the engine wrote as text; a value that is an amount (never a count of rows)
function Test-PdAmountName([string]$Name) { [bool]($Name -and $Name -match $script:PdMoneyPattern -and $Name -cnotmatch $script:PdMoneyWordsPattern) }
function Test-PdAmountText([string]$Name) { [bool]((Test-PdAmountName $Name) -and $Name -cmatch $script:PdMoneyTextPattern) }
function Test-PdAmountValue($V) { [bool]($V.UnitFrom -or ([string]$V.Agg -cnotin 'count', 'distinct' -and (Test-PdAmountName ([string]$V.Column)))) }
# the plain column of a table that shows the currency (the first one), or nothing; and whether the note of a visual is the money note of the pack status view
function Get-PdCurrencyColumn($X) { foreach ($c in @($X.Columns)) { if (-not $c.Bar -and [string]$c.Column -match $script:PdCurrencyPattern) { return [string]$c.Column } }; $null }
function Test-PdMoneyNote($X, $Def) { [bool]($X.NoteColumn -and [string]$X.NoteColumn.View -ceq [string]$Def.PackStatusView -and [string]$X.NoteColumn.Column -ceq $script:PdMoneyNoteColumn) }
function PdvMoneyValue($V, $Needs, [string]$What, [string]$Where) {
    if (-not (Test-PdAmountValue $V)) { return }
    if (-not (PdvHasMoneyNeed $Needs)) { PdvErr "money ($What) without a Needs entry marked Money${Where}: money is shown only while a price list is loaded, otherwise the words" }
    if (-not $V.UnitFrom -and -not (Test-PdAmountText ([string]$V.Column))) { PdvErr "money ($What) without its currency${Where}: name the currency column with UnitFrom, so the figure is shown with its currency and two currencies are never added up" }
}
function Test-PdDefinition($Definition, $Facts = $null, [string]$BasePath = '') {
    $script:PdvErrors = [System.Collections.Generic.List[string]]::new(); $script:PdvPage = '(file)'; $script:PdvId = ''; $script:PdvFacts = $Facts; $script:PdvBase = $BasePath
    $script:PdvNeeds = @{}; if ($Definition -is [System.Collections.IDictionary] -and $Definition.Needs -is [System.Collections.IDictionary]) { $script:PdvNeeds = $Definition.Needs }
    $hasStore = $null -ne $Facts
    $d = $Definition
    if ($d -isnot [System.Collections.IDictionary]) { return @('file: the definition is not a hashtable') }
    PdvUnknown $d $script:PdTop 'top level'
    if ($d.Format -ne 1) { PdvErr "Format must be 1 (is '$($d.Format)')" }
    foreach ($k in 'Pack', 'Title', 'StatusView', 'VerdictView', 'PackStatusView', 'Pages') { if (-not $d[$k]) { PdvErr "missing key '$k'" } }
    foreach ($k in 'StatusView', 'VerdictView', 'PackStatusView') { if ($d[$k]) { [void](PdvView $d[$k] $k) } }
    foreach ($nn in @($d.Needs.Keys | Sort-Object)) {
        $nd = $d.Needs[$nn]; $w = "need '$nn'"
        if ($nd -isnot [System.Collections.IDictionary]) { PdvErr "$w is not a hashtable"; continue }
        PdvUnknown $nd $script:PdNeed $w
        if (PdvView $nd.View $w) { foreach ($c in @($nd.Where | Where-Object { $_ })) { PdvCondition $nd.View $c $w } }
        if ($nd.Contains('WordsFrom')) {
            if ($nd.WordsFrom -isnot [string] -or -not $nd.WordsFrom) { PdvErr "$w WordsFrom is the name of a column of the view (its words come from the row the need tested)" }
            elseif ($nd.View) { PdvCol $nd.View $nd.WordsFrom "$w WordsFrom" }
            if (@($nd.Where | Where-Object { $_ }).Count -eq 0) { PdvErr "$w WordsFrom needs Where: the conditions that pick the row it tests" }
            if (@($nd.Holds | Where-Object { $_ }).Count -eq 0) { PdvErr "$w WordsFrom needs Holds: the conditions the tested row must meet for the need to hold (the need fails, and says the column, while a row of Where does not meet them)" }
            if ($nd.Money) { PdvErr "$w WordsFrom and Money do not go together" }
            if ($nd.Words -is [string] -and $nd.Words.Length -gt $script:PdShortMax) { PdvErr "$w Words are the SHORT words a tile says: at most $($script:PdShortMax) characters (is $($nd.Words.Length), '$($nd.Words)'); say 'Not evaluated', not 'Rule not evaluated'" }
        }
        elseif ($nd.Contains('Holds') -and -not $nd.Mark) { PdvErr "$w Holds belongs to a need with WordsFrom (or Mark)" }
        if ($nd.Contains('Mark')) {
            if ($nd.Mark -isnot [bool] -or -not $nd.Mark) { PdvErr "$w Mark is `$true (the figure stays and the visual carries the partial mark while a row of Where does not meet Holds)" }
            if ([string]$nd.View -notlike 'Mgg_*') { PdvErr "$w Mark is read by a hidden variable, so the need's view must be a kept table (Mgg_...)" }
            if (@($nd.Where | Where-Object { $_ }).Count -eq 0 -or @($nd.Holds | Where-Object { $_ }).Count -eq 0) { PdvErr "$w Mark needs Where (the rows it tests) and Holds (what a row must meet for the figure to be complete)" }
            if ($nd.Contains('WordsFrom') -or $nd.Money) { PdvErr "$w Mark does not go with WordsFrom or Money: a need says words or carries the mark, not both" }
        }
        if ($nd.View -and (-not $script:PdvFacts -or $script:PdvFacts.Schema.ContainsKey([string]$nd.View))) { foreach ($c in @($nd.Holds | Where-Object { $_ })) { PdvCondition $nd.View $c $w } }
        if (-not $nd.Words -or $nd.Words -isnot [string] -or $nd.Words -match '\d') { PdvErr "$w needs Words: the words the visual says while the source has no rows (typed, without a digit)" }
    }
    foreach ($wv in @($d.WaitsForViews | Where-Object { $_ })) { if ([string]$wv -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { PdvErr "WaitsForViews: '$wv' is not a view name" } }
    foreach ($af in @($d.AsOfFeeds | Where-Object { $_ })) { if ([string]$af -notmatch '^[a-z0-9-]+$') { PdvErr "AsOfFeeds: '$af' is not a feed name (lower case letters, digits and hyphens)" } }
    $dims = @{}; if ($d.Dimensions) { $dims = $d.Dimensions }
    # A file without Dimensions and Views is right for pages with no filters (nothing to choose). It is refused, in one sentence, when something needs them: a page that lists filters needs the Dimensions
    # that name them and the Views that say which column of each view they reach; Views without Dimensions name dimensions that are not there.
    $filterPages = @(@($d.Pages) | Where-Object { $_ -is [System.Collections.IDictionary] -and @($_.Filters | Where-Object { $_ }).Count } | ForEach-Object { "'$($_.Name)'" })
    $noDims = ($dims.Count -eq 0); $noViews = (-not $d.Views -or @($d.Views.Keys).Count -eq 0)
    if ($noDims -and $filterPages.Count) { PdvErr "the file has no Dimensions, but the page$(if ($filterPages.Count -gt 1) { 's' }) $($filterPages -join ', ') list$(if ($filterPages.Count -eq 1) { 's' }) filters: add a Dimensions table that names them, or take the filters off the page$(if ($filterPages.Count -gt 1) { 's' })" }
    elseif ($noDims -and -not $noViews) { PdvErr 'the file has Views (which column of each view a filter reaches) but no Dimensions: add the Dimensions table that names the filters, or remove Views' }
    elseif ($noViews -and $filterPages.Count) { PdvErr "the file has no Views (which column of each view a filter reaches), so the filters of the page$(if ($filterPages.Count -gt 1) { 's' }) $($filterPages -join ', ') would reach nothing: add a Views table, or take the filters off the page$(if ($filterPages.Count -gt 1) { 's' })" }
    $script:PdvDimsMissing = ($noDims -and ($filterPages.Count -or -not $noViews))
    foreach ($dn in @($dims.Keys | Sort-Object)) {
        $x = $dims[$dn]; $w = "dimension '$dn'"
        if ($x -isnot [System.Collections.IDictionary]) { PdvErr "$w is not a hashtable"; continue }
        PdvUnknown $x $script:PdDim $w
        if (PdvView $x.View $w) { PdvCol $x.View $x.Label "$w Label"; PdvCol $x.View $x.Key "$w Key" }
        if ($x.Within) {
            if (-not $dims.ContainsKey([string]$x.Within)) { PdvErr "$w Within names the unknown dimension '$($x.Within)'" }
            elseif ($dims[[string]$x.Within].View -ne $x.View) { PdvErr "$w Within '$($x.Within)' lives in another view; a chained filter needs the same view" }
        }
    }
    $reach = @{}; if ($d.Views) { $reach = $d.Views }
    foreach ($vn in @($reach.Keys | Sort-Object)) {
        if (-not (PdvView $vn "reach of '$vn'")) { continue }
        foreach ($dn in @($reach[$vn].Keys | Sort-Object)) {
            if ($script:PdvDimsMissing) { }
            elseif (-not $dims.ContainsKey([string]$dn)) { PdvErr "reach of '$vn' names the unknown dimension '$dn'" }
            else { PdvCol $vn $reach[$vn][$dn] "reach of '$vn' for '$dn'" }
        }
    }
    $names = @(@($d.Pages) | ForEach-Object { [string]$_.Name }); $ids = @{}
    foreach ($p in @($d.Pages)) {
        $script:PdvPage = [string]$p.Name; $script:PdvId = ''
        if ($p -isnot [System.Collections.IDictionary]) { PdvErr 'a page is not a hashtable'; continue }
        if (-not $script:PdvPage) { $script:PdvPage = '(unnamed)'; PdvErr 'a page has no Name' }
        PdvUnknown $p $script:PdPage 'page'
        if (@($names | Where-Object { $_ -eq $script:PdvPage }).Count -gt 1) { PdvErr 'the page name is used twice' }
        if ($p.Topic -and $hasStore -and [string]$p.Topic -cnotin $Facts.Topics) { PdvErr "Topic '$($p.Topic)' is not a row of the status view (rows: $($Facts.Topics -join ', '))" }
        foreach ($f in @($p.Filters)) {
            if ($script:PdvDimsMissing) { }
            elseif (-not $dims.ContainsKey([string]$f)) { PdvErr "filter '$f' is not a dimension" }
            elseif ($dims[[string]$f].Within -and [string]$dims[[string]$f].Within -notin @($p.Filters)) { PdvErr "filter '$f' is chained under '$($dims[[string]$f].Within)', which the page does not list" }
        }
        foreach ($wv in @($p.WaitsForViews | Where-Object { $_ })) { if ([string]$wv -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { PdvErr "WaitsForViews: '$wv' is not a view name" } }
        foreach ($k in 'DrillKey', 'Selection') {
            if ($p[$k]) {
                if ($script:PdvDimsMissing) { }
                elseif (-not $dims.ContainsKey([string]$p[$k])) { PdvErr "$k '$($p[$k])' is not a dimension" }
                elseif ([string]$p[$k] -notin @($p.Filters)) { PdvErr "$k '$($p[$k])' must be one of the page's Filters" }
                if (-not $p.NothingChosen -or $p.NothingChosen -isnot [string] -or $p.NothingChosen -match '\d') { PdvErr "a page with $k needs NothingChosen: the words it says while nothing is chosen (typed, without a digit); nothing chosen is never everything" }
            }
        }
        foreach ($af in @($p.AsOfFeeds | Where-Object { $_ })) { if ([string]$af -notmatch '^[a-z0-9-]+$') { PdvErr "AsOfFeeds: '$af' is not a feed name (lower case letters, digits and hyphens)" } }
        if ($p.Selection -and -not $p.Simulation) { PdvErr 'Selection belongs to a Simulation page' }
        if ($p.Simulation -and -not $p.Selection) { continue }
        $script:PdvDecision = [bool]($p.ListsFindings -or $p.Decision)
        $rowNo = 0
        foreach ($row in @($p.Rows)) {
            $rowNo++; $sum = 0
            foreach ($x in @($row)) {
                $script:PdvId = [string]$x.Id
                if ($x -isnot [System.Collections.IDictionary]) { $script:PdvId = "row $rowNo"; PdvErr 'a visual is not a hashtable'; continue }
                if (-not $script:PdvId) { $script:PdvId = "row $rowNo"; PdvErr 'a visual has no Id'; continue }
                if ($ids.ContainsKey($script:PdvId)) { PdvErr 'the Id is used twice' }; $ids[$script:PdvId] = 1
                $kind = [string]$x.Kind
                if (-not $script:PdKinds.ContainsKey($kind)) { PdvErr "unknown Kind '$kind'"; continue }
                PdvUnknown $x $script:PdKinds[$kind] "kind $kind"
                PdvSourceNote $x $kind $d
                PdvOwnViewNeed $x $kind $d
                PdvBasisKeys $x $kind
                if ($x.Span -isnot [int] -or $x.Span -lt 1 -or $x.Span -gt 12) { PdvErr "Span must be a whole number from 1 to 12 (is '$($x.Span)')" } else { $sum += $x.Span }
                if ($x.Height -and [string]$x.Height -cnotin 'S', 'M', 'L', 'XL') { PdvErr "Height '$($x.Height)' is not S, M, L or XL" }
                switch ($kind) {
                    'Verdict' {
                        if ($x.Verdict) { if ($hasStore -and [string]$x.Verdict -cnotin $Facts.Verdicts) { PdvErr "Verdict key '$($x.Verdict)' is not a row of the verdict view (rows: $($Facts.Verdicts -join ', '))" } }
                        elseif ($x.Topic) { if ($hasStore -and [string]$x.Topic -cnotin $Facts.Topics) { PdvErr "Topic '$($x.Topic)' is not a row of the status view" } }
                        else { PdvErr 'a Verdict needs Verdict or Topic' }
                        if ([string]$x.Size -cnotin 'Lead', 'Normal') { PdvErr "Size must be Lead or Normal (is '$($x.Size)')" }
                    }
                    'Tile' {
                        if (-not $x.Title) { PdvErr 'a Tile needs a Title' }
                        if (-not $x.Value) { PdvErr 'a Tile needs a Value' } else { PdvValue $x.Value 'Value' }
                        PdvNeedNames $x.Needs 'Needs'
                        if ($x.StateFrom -and $hasStore -and [string]$x.StateFrom -cnotin $Facts.Topics) { PdvErr "StateFrom '$($x.StateFrom)' is not a row of the status view (rows: $($Facts.Topics -join ', '))" }
                    }
                    'Table' {
                        if (PdvView $x.View 'View') {
                            $hs = @{}
                            foreach ($c in @($x.Columns)) {
                                if (-not $c.Header) { PdvErr 'a column has no Header'; continue }
                                if ($hs.ContainsKey([string]$c.Header)) { PdvErr "the Header '$($c.Header)' is used twice" }; $hs[[string]$c.Header] = 1
                                PdvUnknown $c ('Header', 'Column', 'Format', 'StateColumn', 'Bar', 'Needs', 'Money', 'Subtotal') "column '$($c.Header)'"
                                if ($c.Bar) {
                                    PdvUnknown $c.Bar ('Column', 'Of', 'StateColumn', 'Parts', 'SplitAs') "bar of '$($c.Header)'"
                                    if ($c.Bar.Contains('SplitAs') -and (-not $c.Bar.Parts -or [string]$c.Bar.SplitAs -cnotin 'chart', 'columns')) { PdvErr "bar of '$($c.Header)': SplitAs is 'chart' or 'columns' and belongs to a bar with Parts" }
                                    if ($c.Bar.Parts) {
                                        foreach ($pt in @($c.Bar.Parts)) { PdvCol $x.View $pt.Column "bar part of '$($c.Header)'"; if ([string]$pt.Role -cnotin $script:PdStateKeys) { PdvErr "bar part role '$($pt.Role)' is not a state" } }
                                        if ($c.Bar.Of -isnot [string] -or $c.Bar.Of -ne 'largest') { PdvErr "split bar of '$($c.Header)': only Of = 'largest' is drawn" }
                                    }
                                    else {
                                        PdvCol $x.View $c.Bar.Column "bar of '$($c.Header)'"
                                        if ($c.Bar.Of -isnot [int] -and $c.Bar.Of -isnot [double] -and $c.Bar.Of -ne 'largest') { PdvErr "bar of '$($c.Header)': Of must be a number or 'largest' (a column is not drawn)" }
                                    }
                                    if ($c.Bar.StateColumn) { PdvCol $x.View $c.Bar.StateColumn "bar state of '$($c.Header)'" }
                                }
                                else { PdvCol $x.View $c.Column "column '$($c.Header)'" }
                                if ($c.StateColumn) { PdvCol $x.View $c.StateColumn "state of '$($c.Header)'" }
                                if ($c.Format -and [string]$c.Format -cnotin $script:PdFormats) { PdvErr "column '$($c.Header)': unknown Format '$($c.Format)'" }
                                PdvNeedNames $c.Needs "column '$($c.Header)' Needs"; PdvNoWordsFrom $c.Needs "column '$($c.Header)'"
                                if ($c.Contains('Subtotal') -and [string]$c.Subtotal -cnotin 'sum', 'min', 'max', 'count') { PdvErr "column '$($c.Header)': Subtotal is sum, min, max or count" }
                            }
                            foreach ($w in @($x.Where | Where-Object { $_ })) { PdvCondition $x.View $w 'Where' }
                            foreach ($g in @($x.GroupBy | Where-Object { $_ })) { if (-not @($x.Columns | Where-Object { [string]$_.Header -ceq [string]$g }).Count) { PdvErr "GroupBy '$g' is not the Header of a column" } elseif (@($x.Columns | Where-Object { [string]$_.Header -ceq [string]$g -and $_.Bar }).Count) { PdvErr "GroupBy '$g' is a bar; rows are grouped by a plain column" } }
                            foreach ($c in @($x.Columns | Where-Object { $_.Contains('Subtotal') -and $_.Bar })) { PdvErr "column '$($c.Header)': a Subtotal belongs to a plain column, not to a bar" }
                            if ($x.Contains('GroupBy') -and @($x.GroupBy).Count -eq 0) { PdvErr 'GroupBy is empty' }
                            if (@($x.Columns | Where-Object { $_.Contains('Subtotal') }).Count -and -not $x.GroupBy) { PdvErr 'Subtotal needs GroupBy' }
                            foreach ($tt in @($x.Totals | Where-Object { $_ })) {
                                PdvUnknown $tt ('Header', 'Agg', 'Format', 'UnitFrom', 'Needs') 'Totals'
                                $tc = @($x.Columns | Where-Object { [string]$_.Header -ceq [string]$tt.Header -and -not $_.Bar })
                                if ($tc.Count -ne 1) { PdvErr "Totals Header '$($tt.Header)' is not the Header of a plain column" }
                                if ([string]$tt.Agg -cnotin 'sum', 'min', 'max', 'count', 'distinct') { PdvErr "Totals Agg '$($tt.Agg)' is sum, min, max, count or distinct" }
                                if ($tt.UnitFrom) { PdvCol $x.View $tt.UnitFrom 'Totals UnitFrom' }
                                PdvNeedNames $tt.Needs 'Totals Needs'; PdvNoWordsFrom $tt.Needs 'Totals'
                                if ($tt.UnitFrom -and -not (PdvHasMoneyNeed $tt.Needs)) { PdvErr "Totals '$($tt.Header)': an amount (UnitFrom) needs a Needs entry marked Money (a total is only shown while a price list is loaded)" }
                            }
                            if (@($x.Columns).Count -eq 0) { PdvErr 'a Table needs Columns' }
                            foreach ($s in @($x.Sort)) { PdvCol $x.View $s.Column 'Sort'; if ([string]$s.Order -cnotin 'asc', 'desc') { PdvErr "Sort Order '$($s.Order)' is not asc or desc" } }
                            if ($x.Drill) {
                                PdvUnknown $x.Drill ('Page', 'Key', 'File') 'Drill'
                                if ($x.Drill.File) {
                                    $od = $null
                                    if ($script:PdvBase) { $op = Join-Path $script:PdvBase ([string]$x.Drill.File); if (Test-Path -LiteralPath $op) { $od = try { Read-PdDefinitionFile $op } catch { $null } } }
                                    if (-not $od) { PdvErr "Drill File '$($x.Drill.File)' is not a readable pages file beside this one" }
                                    else {
                                        $tp = @($od.Pages | Where-Object { $_.Name -eq $x.Drill.Page -or $_.Topic -eq $x.Drill.Page })
                                        if ($tp.Count -ne 1) { PdvErr "Drill goes to page '$($x.Drill.Page)', which the file '$($x.Drill.File)' does not have" }
                                        elseif (-not $tp[0].DrillKey) { PdvErr "Drill goes to page '$($x.Drill.Page)' of '$($x.Drill.File)', which has no DrillKey" }
                                    }
                                }
                                elseif (-not @($d.Pages | Where-Object { $_.Name -eq $x.Drill.Page -or $_.Topic -eq $x.Drill.Page }).Count) { PdvErr "Drill goes to page '$($x.Drill.Page)', which the file does not have" }
                                PdvCol $x.View $x.Drill.Key 'Drill Key'
                            }
                        }
                    }
                    'Chart' {
                        if ([string]$x.Form -cnotin 'bars', 'columns', 'stacked', 'share', 'line') { PdvErr "unknown Form '$($x.Form)'" }
                        if (PdvView $x.View 'View') {
                            PdvCol $x.View $x.Category 'Category'
                            if ($x.Series) { PdvCol $x.View $x.Series 'Series' }
                            foreach ($v in @($x.Values)) {
                                PdvUnknown $v ('Label', 'Agg', 'Column', 'Format', 'UnitFrom') 'chart value'
                                if ([string]$v.Agg -cnotin $script:PdAggs) { PdvErr "chart value '$($v.Label)': unknown Agg '$($v.Agg)'" } elseif ($v.Agg -ne 'count') { PdvCol $x.View $v.Column "chart value '$($v.Label)'" }
                                if ($v.UnitFrom) { PdvCol $x.View $v.UnitFrom "chart value '$($v.Label)' UnitFrom" }
                            }
                        }
                        PdvNeedNames $x.Needs 'Needs'
                        if ([string]$x.Form -ceq 'share' -and (@($x.Values).Count -ne 1 -or [string]@($x.Values)[0].Agg -cnotin 'count', 'sum')) { PdvErr "Form 'share' is the share of a total: one Value, with Agg count or sum" }
                        foreach ($s in @($x.Sort | Where-Object { $_ })) {
                            if ([string]$s.Value -cnotin @(@($x.Values) | ForEach-Object { [string]$_.Label })) { PdvErr "Sort Value '$($s.Value)' is not the Label of a value of the chart" }
                            if ([string]$s.Order -cnotin 'asc', 'desc') { PdvErr "Sort Order '$($s.Order)' is not asc or desc" }
                        }
                        if (@($x.Values).Count -eq 0) { PdvErr 'a Chart needs Values' }
                        if (PdvView $x.View 'View') { foreach ($w in @($x.Where | Where-Object { $_ })) { PdvCondition $x.View $w 'Where' } }
                        if (@($x.Values).Count -gt 1 -and [string]$x.Form -cne 'line') { PdvErr 'several Values on one chart are drawn on a line chart only' }
                        if (@($x.Values).Count -gt 1 -and $x.Series) { PdvErr 'several Values and a Series on one chart: one of the two' }
                        $ls = @(@($x.Values) | ForEach-Object { [string]$_.Label }); if (@($ls | Select-Object -Unique).Count -ne $ls.Count) { PdvErr 'two Values have the same Label' }
                    }
                    'Strip' {
                        if (@($x.Parts).Count -eq 0) { PdvErr 'a Strip needs Parts' }
                        PdvNeedNames $x.Needs 'Needs'
                        foreach ($pt in @($x.Parts)) { PdvValue $pt "part '$($pt.Label)'" @('Label', 'Role', 'Within'); if ([string]$pt.Role -cnotin $script:PdStateKeys) { PdvErr "part '$($pt.Label)': role '$($pt.Role)' is not a state" } }
                        $labels = @($x.Parts | ForEach-Object { [string]$_.Label })
                        if (@($labels | Select-Object -Unique).Count -ne $labels.Count) { PdvErr 'two parts have the same Label' }
                        foreach ($pt in @($x.Parts | Where-Object { $_.Contains('Within') })) {
                            $par = @($x.Parts | Where-Object { [string]$_.Label -ceq [string]$pt.Within })
                            if ($par.Count -ne 1) { PdvErr "part '$($pt.Label)': Within '$($pt.Within)' names no part of the strip" }
                            elseif ($par[0].Contains('Within')) { PdvErr "part '$($pt.Label)': Within '$($pt.Within)' is itself a part inside another; one level only" }
                            elseif ($pt.Within -ceq $pt.Label) { PdvErr "part '$($pt.Label)': Within names itself" }
                        }
                        if (@($x.Parts | Where-Object { -not $_.Contains('Within') }).Count -eq 0) { PdvErr 'a Strip needs at least one part that is not Within another' }
                    }
                    'Note' { if (-not $x.Text) { PdvErr 'a Note needs Text' } }
                    'Banner' {
                        if (-not $x.Text -or $x.Text -isnot [string]) { PdvErr 'a Banner needs Text' } elseif ($x.Text -match '\d') { PdvErr 'a Banner text must not contain a digit (a number comes from a view)' } elseif ($x.Text -match '[\r\n]') { PdvErr 'a Banner is one line' }
                        if ([string]$x.State -cnotin $script:PdStateKeys) { PdvErr "a Banner needs a State (good, warn, crit or neutral), not '$($x.State)'" }
                    }
                }
                PdvProduct $x $kind $p $d
            }
            $script:PdvId = ''
            if ($sum -ne 12) { PdvErr "the spans of row $rowNo add up to $sum, not 12" }
        }
    }
    @($script:PdvErrors)
}

# A definition may wait for views that are not in the store yet (WaitsForViews, on the file or on a page). Returns
#   Waiting = $true and Message when the file waits and a listed view is absent: nothing is generated from it;
#   Definition = the definition without the pages that wait, and Skipped = one message per page left out.
# Facts.Schema holds the views that exist (Get-PdFacts probes the ones listed in WaitsForViews, too).
function Resolve-PdWaiting($Definition, $Facts) {
    $missingFile = @(@($Definition.WaitsForViews) | Where-Object { $_ -and -not $Facts.Schema.ContainsKey([string]$_) } | ForEach-Object { [string]$_ })
    # the default need reads the two kept tables of what a figure rests on (the home report makes them): without them there is nothing to say words from, and nothing is generated
    if (@(Get-PdUsesBasis $Definition).Count) { $missingFile += @($script:PdBasisTable, $script:PdFeedStateTable | Where-Object { -not $Facts.Schema.ContainsKey($_) }) }
    if ($missingFile.Count) {
        return @{ Waiting = $true; Definition = $Definition; Skipped = @(); Message = "pack '$($Definition.Pack)' is waiting for the views $($missingFile -join ', '), which are not in this store; nothing is generated from $($Definition.Pack) until they are there" }
    }
    $skipped = @(); $keep = @()
    foreach ($p in @($Definition.Pages)) {
        $m = @(@($p.WaitsForViews) | Where-Object { $_ -and -not $Facts.Schema.ContainsKey([string]$_) } | ForEach-Object { [string]$_ })
        if ($m.Count) { $skipped += "page '$($p.Name)' is left out: waiting for the views $($m -join ', '), which are not in this store" } else { $keep += , $p }
    }
    $copy = @{}; foreach ($k in $Definition.Keys) { $copy[$k] = $Definition[$k] }; $copy.Pages = @($keep)
    @{ Waiting = $false; Definition = $copy; Skipped = $skipped; Message = '' }
}

# the visuals of a definition that rest on the default need (every tile, table, chart and strip that does not say Basis = 'off')
function Get-PdUsesBasis($Definition) {
    foreach ($p in @($Definition.Pages)) { foreach ($row in @($p.Rows)) { foreach ($x in @($row)) {
        if ($x -is [System.Collections.IDictionary] -and [string]$x.Kind -in 'Tile', 'Table', 'Chart', 'Strip' -and -not ($x.Basis -is [string] -and [string]$x.Basis -ceq 'off')) { [string]$x.Id }
    } } }
}
# a value as text with the keys of every table in order, so two tables with the same content compare equal whatever order their keys were written in
function ConvertTo-PdCanonical($V) {
    if ($V -is [System.Collections.IDictionary]) { return '{' + ((@($V.Keys | Sort-Object { [string]$_ }) | ForEach-Object { "$_=" + (ConvertTo-PdCanonical $V[$_]) }) -join ';') + '}' }
    if ($V -is [System.Collections.IEnumerable] -and $V -isnot [string]) { return '[' + ((@($V) | ForEach-Object { ConvertTo-PdCanonical $_ }) -join ';') + ']' }
    if ($null -eq $V) { return '$null' }
    "$($V.GetType().Name):$V"
}
# Several definition files of one pack read as one definition. A need, a dimension or a view table of one file that another file also defines must be the same in both: a name with different content is an
# error (no file silently wins). Returns @{ Definition; Errors }; the first file gives Format, Pack, Title and the status views, the pages follow in the order of the files.
function PdJoinName($Names, [int]$I) { if (@($Names).Count -gt $I -and $Names[$I]) { "file $($I + 1) ($($Names[$I]))" } else { "file $($I + 1)" } }
function Join-PdDefinitions($Definitions, $Names = @()) {
    $defs = @($Definitions); $errors = [System.Collections.Generic.List[string]]::new()
    $out = @{}; foreach ($k in $defs[0].Keys) { $out[$k] = $defs[0][$k] }
    foreach ($tbl in 'Needs', 'Dimensions', 'Views') {
        $m = @{}; $from = @{}
        for ($i = 0; $i -lt $defs.Count; $i++) {
            if (-not $defs[$i][$tbl]) { continue }
            foreach ($k in $defs[$i][$tbl].Keys) {
                $new = ConvertTo-PdCanonical $defs[$i][$tbl][$k]
                if ($m.ContainsKey($k)) { if ((ConvertTo-PdCanonical $m[$k]) -cne $new) { $errors.Add("$($tbl.TrimEnd('s')) '$k' is defined in $(PdJoinName $Names $from[$k]) and in $(PdJoinName $Names $i) with different content: a name that two files share must mean the same in both") } }
                else { $m[$k] = $defs[$i][$tbl][$k]; $from[$k] = $i }
            }
        }
        $out[$tbl] = $m
    }
    $out.Pages = @(foreach ($d in $defs) { @($d.Pages) })
    @{ Definition = $out; Errors = @($errors) }
}