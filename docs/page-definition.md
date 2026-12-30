# MGG page definition: format, version 1 (draft)

This describes one data file per pack that says what the pack's report pages contain. Two generators read it: one writes the Power BI report, one writes the Grafana dashboards. Neither generator adds content of its own, so a page defined once appears in both front ends with the same filters, the same numbers and the same sentences.

Status: draft, in use by the Grafana generator and its tests. This file is the master text of the format; generators and tests follow it. Section 9 is what the first Grafana generator (`tools\New-MggGrafanaDashboards.ps1`) found. View and column names in the examples follow the licences pack as of 24 December 2026; key column names marked "illustrative" have to be confirmed during extraction.

## 1. Principles

1. **The engine decides, the definition places.** Every sentence, state and state colour comes from the pack's Status or Verdict view, looked up by Topic or Verdict key. The definition never contains a sentence template, a threshold or a colour rule.
2. **Values are plain.** A number on a page is one of: count of rows, count of distinct values, sum, minimum, maximum, or the value of a column on a single row; taken from one view; restricted by the page's filters and by fixed conditions written in the definition. Anything that needs more than that is a column or a view in the engine.
3. **Every visual is its own test.** Because a value is "aggregation over a view with conditions", the same declaration tells a checker how to reproduce the number. Each visual has an Id so tests and findings can name it.
4. **Layout is relative.** Pages are rows of visuals on a 12-column width with a height class. A generator maps that to its own surface (pixels in Power BI, the 24-column grid in Grafana).
5. **What a front end cannot draw, it degrades in a stated way.** The definition says what is wanted; section 6 lists the agreed fallbacks. A generator never silently drops a visual.
6. **No front-end words.** The file contains no DAX, no SQL, no panel or visual type names of either product.

## 2. File

One file per pack, a PowerShell data file (`.psd1`); it allows comments. It is data and is never run: the reader (`Read-PdDefinitionFile` in `tools\lib\PageDefValidate.ps1`) accepts a file that holds exactly one hashtable made of texts, numbers, lists, hashtables, `$null`, `$true` and `$false`, and refuses anything else (a command, a method call, a sub-expression, any other variable, a statement beside the hashtable) with a message that names the line; nothing in a refused file is executed. The file may have any number of pages: the reader uses `Import-PowerShellDataFile -SkipLimitCheck`, which lifts only the size limit of the data-file reader (it stopped at about 18 pages) and still builds the value without evaluating code. Suggested name and place: `<pack>.pages.psd1` beside the pack.

Top level:

| Key | Meaning |
|---|---|
| `Format` | `1` |
| `Pack` | pack name, for example `licences` |
| `Title` | report title shown in the head band |
| `StatusView` | view with one row per Topic: Topic, Title, Sentence, State, Figure, Unit, Ord, Note |
| `VerdictView` | view with one row per Verdict key: Verdict, Sentence, State, Ord |
| `PackStatusView` | one-row view with the data-age sentence (`DataAsOfSentence`) and, for a pack that has money, the money note (`MoneyNote`) for the head band. A pack whose view has no `MoneyNote` column has no money and gets no Money panel |
| `Dimensions` | named filters, section 3 |
| `Views` | for each view used: which dimensions reach it and through which column, section 3 |
| `Pages` | ordered list of pages, section 4 |
| `Needs` | named sources a figure may need before it says a number, with the words it says instead, section 5.1 |
| `AsOfFeeds` | optional list of feeds ADDED to the ones the generator derives for the `Data as of` panel (section 9.3, item 14); on the file or on a page; never needed, and never able to remove a derived feed |
| `WaitsForViews` | views the whole file waits for; while one is not in the store the generator makes nothing from the file and says so (exit 4) |

States are the engine's keywords: `good`, `warn`, `crit`, `neutral`. The mapping of a state to a colour is the front end's theme, shared by both generators, and is not in this file.

## 3. Dimensions and reach

A dimension is something a reader can filter by.

```powershell
Dimensions = @{
    Licence      = @{ View = 'Licence_Product'; Label = 'ProductName'; Key = 'SkuId'; Title = 'Licence' }          # Key illustrative
    LicenceClass = @{ View = 'Licence_Product'; Label = 'Class';       Key = 'Class'; Title = 'Licence class' }
    EntityGroup  = @{ View = 'Licence_Person';  Label = 'EntityGroupLabel'; Key = 'EntityGroupLabel'; Title = 'Entity group' }
    Entity       = @{ View = 'Licence_Person';  Label = 'EntityLabel'; Key = 'EntityLabel'; Title = 'Entity'; Within = 'EntityGroup' }
    Person       = @{ View = 'Licence_Person';  Label = 'PersonLabel'; Key = 'UserId'; Title = 'Person'; Search = $true }
}
```

- `Label` is what the reader sees; `Key` is what is compared.
- `Within` chains one filter under another (choosing an entity group narrows the entity list).
- `Search = $true` asks for a type-to-search control.

Reach says which views a dimension filters, and through which column of that view. A view not listed for a dimension is not filtered by it; this is how "whole tenant" is expressed, and it replaces any "ignore filters" logic in a front end.

```powershell
Views = @{
    Licence_Projection = @{ Licence = 'SkuId'; LicenceClass = 'Class' }      # column names illustrative
    Licence_Reconcile  = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
    Licence_Seat       = @{ Licence = 'SkuId'; Person = 'UserId'; Entity = 'EntityLabel'; EntityGroup = 'EntityGroupLabel' }
    Licence_Cost       = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
}
```

Where a dimension reaches a view only through another view (a person's entity reaching a seat), the engine view should carry the column, so that reach stays a plain column match in both front ends.

## 4. Pages

```powershell
@{
    Topic    = 'runway'              # row of StatusView; $null for a page with no state of its own
    Name     = 'Pool and runway'     # page name on the rail; the engine's Title is a tooltip only
    Question = 'How full is each pool, when does it run out, and what does it cost'
    Filters  = @('Licence', 'LicenceClass')
    Hidden   = $false                # $true for a page that is not on the rail: a detail page reached only by a drill link, or a variant kept for comparison
    DrillKey = $null                 # a Dimension name when the page is a detail page, for example 'Person'
    NothingChosen = 'Choose ...'     # required with DrillKey or Selection: the words the page says while nothing is chosen (typed, no digit); nothing chosen is never everything
    Simulation = $true              # a what-if page; drawn only with a Selection
    Selection = 'Person'             # the dimension whose ticked keys the simulation recalculates over (a strict filter: All means nothing ticked)
    ListsFindings = $true           # the page lists findings or reclaim candidates: it carries the fixed line "Signals, not proof." (section 10)
    Decision = $true                # a page on which a person's own sign-in activity is never shown (every ListsFindings page is one; section 10)
    WaitsForViews = @('View_Name')   # views this page waits for: left out, with a message, while one is not in the store
    Rows     = @( ... )              # section 5
}
```

The rail is not defined per page. Both generators build it from `Pages` in order (Name, link) joined to `StatusView` on Topic (Sentence, State). A page with `Topic = $null` shows its name only, or the fixed `RailHint` text if the page gives one.

## 5. Rows and visuals

A row is a list of visuals. Each visual has `Id`, `Kind`, `Span` (1 to 12; the spans of a row add up to 12) and, where it matters, `Height` (`S`, `M`, `L`, `XL`).

### 5.1 Values and conditions

```powershell
@{ Agg = 'count';    View = 'Licence_Demand'; Where = @( @{ Column = 'Shortfall'; Op = 'gt'; Value = 0 } ) }
@{ Agg = 'sum';      View = 'Licence_Projection'; Column = 'Cost3M'; Format = 'whole'; UnitFrom = 'Currency' }
@{ Agg = 'min';      View = 'Licence_Projection'; Column = 'RunOutDate'; Format = 'date' }
@{ Agg = 'distinct'; View = 'Licence_Seat'; Column = 'UserId' }
@{ Agg = 'value';    View = 'Licence_PackStatus'; Column = 'DataAsOfSentence' }       # single-row view
```

- `Agg`: `count`, `distinct`, `sum`, `min`, `max`, `value`.
- `Where`: fixed conditions, all must hold. `Op`: `eq`, `ne`, `gt`, `ge`, `lt`, `le`, `in`, `empty`, `filled`. An element of the list may be an OR group, `@{ Any = @( condition, condition ) }` (at least two, one level only): the group holds when one of them holds. `Where` stands on a Tile (in `Value`), a Strip part, a **Table** and a **Chart** (rows of the view that are never listed or drawn).
- `Format`: `whole`, `one` (one decimal), `percent`, `date`, `datetime`, `text`. `UnitFrom` names a column holding the unit or currency; when the rows in view hold more than one unit, the value is not shown and the visual says "more than one currency".
- `Empty`: what to show when there is no value. The default follows the aggregation: `count` and `distinct` show `0` (nothing counted is zero, a true statement, when the source is collected); `sum`, `min`, `max` and `value` show a dash. An explicit `Empty` wins: a number, or `$null` for a dash on a count. `Empty` is only a number or a dash; the words of the other two cases are in `Needs` and in the rule below.
- **A figure over nothing has three cases** (docs\dashboard-writing.md): the source is collected and the count is truly zero: `0`; the source is not collected or not set up: the words of the source's `Needs` entry, never `0`; a filter that matches nothing: `nothing matches`, never `0`. A `Needs` table at the top of the file names the sources: `Needs = @{ SeatsCollected = @{ View = 'Feed'; Where = @( ... ); Words = 'not collected' }; PriceList = @{ View = 'Price'; Words = 'no price list loaded'; Money = $true } }`. A need holds when its view has at least one row (after its conditions). A visual lists the needs it depends on (`Needs = @('SeatsCollected')` on a Tile or Strip, on a table column, on a total). The first need that does not hold says its words in place of the figure; when all hold and the page's filters leave no row of the view, the tile says `nothing matches`; on a detail page with nothing chosen it says `nothing chosen`. The words are typed, one line, without a digit.
- **A need must point at a view that has rows only when the thing exists.** A need holds when its view has a row, so a view that lists something for every licence (a price view with one row per licence, priced or not) never fails. The licences pack points the price list at its pack status view with a condition on the need: `PriceList = @{ View = 'Licence_PackStatus'; Where = @( @{ Column = 'Currencies'; Op = 'filled' } ); Words = 'no price list loaded'; Money = $true }`. The pack status view always has its one row; `Currencies` (the distinct currencies of the usable prices) is filled only while a usable price exists (a number and a currency; a price row with no currency is not used), so the need does not hold, and the pages say `no price list loaded`, while no usable price exists. A need is the conditions of its `Where` over its view (`eq`, `ne`, `gt`, `ge`, `lt`, `le`, `in`, `empty`, `filled`, and OR groups), the same format as a visual's `Where`.
- **A need never reads the view of the visual that has it.** A need that points at the view the visual itself reads would name that view twice in one statement; the validator refuses it with a sentence naming the need and the view. Point the need at another view (the pack status view, a feed view), or put the condition in the visual's `Where`. This is the choice made (refuse, not fold into the same read): the need is a statement about the source being there at all, not about the rows in view.
- **One statement names a view once, and tests a need once.** SQLite 3.54.1 (the version of the Grafana SQLite data source) expands a view or a common table expression again at every mention in a statement, which can stop the statement ("VIEWs and/or subqueries nested too deep", "no such table") or multiply its cost. No statement the generator writes names one view twice: the parts of a strip that share a view are the columns of one aggregate (each part's own conditions inside it); the test for more than one currency is made in the same read as the figures (the MIN and MAX of the valued unit, or a window over the groups of a chart); the largest value of a split bar drawn as columns is a window over the table's own rows. A need that a statement uses more than once (one money column after another, a totals row, the parts of a strip) is tested once: the statement joins a one-row table of the need's flags (`CROSS JOIN (SELECT NOT EXISTS (...) AS f0) AS nf`), or, for a totals row, computes the figures in an inner select beside the flags. A need used once stays where it is used. `tests\Test-PageDefGrafana.ps1` counts, over the generated licences pages, the statements that name a view twice (D2) and asserts none.
- **Money** is shown only with a currency from a loaded price list. Two conditions, on every kind, and the validator fails a visual that misses one (the full rule is in section 10): the amount names a need marked `Money = $true` (`Needs` on a Tile, a Strip, a Chart, a table column, a bar column, a total), and the amount carries its currency (`UnitFrom` on a tile value, a strip part, a chart value, a total; in a table the currency column beside it, or the money note as the table's `NoteColumn`).
- A condition on an empty value is false for `eq`, `ne`, `gt`, `ge`, `lt`, `le` and `in`; only `empty` (no value, or an empty text) and `filled` look at emptiness.
- `Format = 'percent'` and every bar value are rounded down to one decimal, so a share that is not full never reads 100. `date` is `yyyy-MM-dd`, `datetime` is `yyyy-MM-dd HH:mm`. `whole` and `one` are not rounded in the data; the front end rounds for display.
- `UnitFrom`: the units are those of the rows that hold a value. With more than one the visual has no figure and says "more than one currency". A strip joins the units of all its parts.

### 5.2 Kinds

| Kind | Shows | Keys beyond Id, Span, Height |
|---|---|---|
| `Verdict` | one sentence with its state | `Verdict` (key in VerdictView) or `Topic` (row in StatusView); `Size` = `Lead` or `Normal`; `Source`, note |
| `Tile` | one figure with a title | `Title`, `Value`; `StateFrom` = a Topic, when the tile should carry that topic's state; `Source`, note |
| `Table` | rows of one view | `Title`, `View`, `Where`, `Columns`, `Sort`, `Drill`, `GroupBy`, `Totals`; `Source`, note |
| `Chart` | categories or time against values | `Title`, `Form` (`bars`, `columns`, `stacked`, `share`, `line`), `View`, `Where`, `Category`, `Series` (on every form: one bar, segment or line per value of the column), `Values` (each `Label`, `Agg`, `Column`, `Format`, and `UnitFrom` for an amount; several only on a `line` without `Series`: one line per measure, named by its `Label`), `Sort` (by a value; with a `Series` the categories are ordered by the sum of their series), `Needs`; `Source`, note |
| `Strip` | one bar across the width, split into parts | `Title`, `Parts` (each a Value with a `Label` and a `Role`, and optionally `Within`), `Needs`; `Source`, note |
| `Note` | fixed explanatory text, of one or several lines; the panel is as high as the text needs at its width (a `Height` can make it higher, never lower) | `Text` |
| `Banner` | a full-width warning line: the state dot, then the words | `Text` (typed, one line, no digit), `State` |

A Tile, Table, Chart and Strip may carry `Subject = 'Application'` (section 10).

**`Form = 'share'`** is the share of a total, in percent: one value, with `Agg` `count` or `sum`. Without a `Series` every category is its share of all the categories in view; with a `Series` every series is its share of its category, stacked to 100. Shares are rounded down to one decimal, so the parts of a total add up to 100 less the rounding. A total of zero has no shares.

**Money on a chart.** A value that is an amount carries `UnitFrom` and the chart names the price-list need (`Needs = @('PriceList')`). A chart cannot say words, so a thin line directly under it says the currency of the amounts; while the need does not hold the chart draws nothing and the line says the words of the need, and while the amounts in view have more than one currency the chart draws nothing and the line says "more than one currency" (two currencies are never added up). A chart with a need that is not money (a source that may not be collected) gets the same line for its words.

Titles are one line.

**`Source`** is the views the visual reads, one name or a list; it is hover text, never in the way of the reader. Every kind that reads a view has it (`Verdict`, `Tile`, `Table`, `Chart`, `Strip`); the validator requires it and checks that it lists every view the visual names and no other (the Status view of a `StateFrom` or `NoteFrom`, and the view of a `NoteColumn`, may be listed too).

**A note** is one line the reader must see without hovering. It is optional and one of three forms, never two:
- `Note = '...'`: typed text, for a fixed explanation only. A typed note contains no digit: a number in a note must come from a view, so it can change without anyone editing the file (the validator rejects a digit).
- `NoteFrom = '<topic>'`: the `Note` column of that topic's row in the Status view (for example the thresholds of the runway topic, which are settings).
- `NoteColumn = @{ View = '...'; Column = '...' }`: a column of a single-row view, for a note that is a fact which can change. A view with more than one row is an error.

**`StateFrom`** on a tile: the tile carries the state of that topic, from the Status view by Topic. A tile whose topic row is missing shows no state, never a default colour.

**Strip parts.** A part is a Value with `Label` and `Role`. A part may carry `Within = '<Label of another part>'`: an "of which" value. It never adds to the strip's total, and it is never larger than its parent; the validator fails a `Within` that names no part, and the evaluator fails a value larger than its parent. A part inside another is one level only.
### 5.3 Table columns

```powershell
Columns = @(
    @{ Header = 'Licence';  Column = 'ProductName' }
    @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
    @{ Header = 'Run-out';  Column = 'RunOutDate'; Format = 'date' }
    @{ Header = 'Weeks';    Column = 'WeeksToRunOut'; Format = 'one' }
    @{ Header = 'State';    Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
)
Sort  = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
Drill = @{ Page = 'person'; Key = 'UserId' }
```

- A column is a column of the table's `View`. A table has one view; if a row needs a label from elsewhere, the engine view carries it. This rule exists because a table fed by two views multiplied its rows in the Power BI report.
- `Bar`: a bar drawn in the cell. `Of` is a number or `'largest'` (the largest value in the table). `StateColumn` names a column holding a state keyword. **The form is the same in both front ends:** the state is a coloured dot in front of the bar or the word, and the bar and the word stay neutral. A column with a state is never coloured by itself.
- `Bar` with `Parts` (several columns in one bar, each with a `Role` that is a state keyword) is a split bar. `SplitAs` says how a front end draws it where it cannot draw several parts in one cell: `'chart'` (the default) a stacked bar chart beside the table, same rows in the same order; `'columns'` one narrow bar column per part, each a share of the same maximum (the largest single part value in the rows in view), which lines up row by row.
- `Sort` uses columns only, never a hidden sentinel. Rows with no value come first on an ascending sort, unless `EmptyLast` puts them at the end (on a descending sort they come last). Ties are broken by the first listed column, ascending, written out as an explicit second sort key, so a table and a chart beside it keep one order.
- `GroupBy` (the Header of a plain column, in a list) asks for an expandable grouping of the same rows, the "matrix" form, with subtotals: a column with `Subtotal = 'sum'` (or `min`, `max`, `count`) is aggregated per group, over **all** the rows of the group in view, not only the rows the table shows. A subtotal of an amount needs the currency column in the table: a group that holds two currencies has no subtotal, and none is shown while the price list is not loaded. `AlsoFlat = $true` (a switch between the flat table and the matrix) is not drawn.
- `Totals = @( @{ Header = 'Seats'; Agg = 'sum'; Format = 'whole' } )` adds a totals row under the table: the label `Total` in the first column, the aggregate of each named column over **all** the rows in view (not the rows the table shows). An amount total carries `UnitFrom` and a `Needs` entry marked `Money`.
- A column may carry `Needs = @('PriceList')`: it says the words of the need that does not hold instead of its value. A bar cannot say words: a `Bar` column with `Needs` shows nothing while the need does not hold (the currency column beside it says the words when it carries the same need).
- `Drill = @{ Page = 'Person'; Key = 'UserId' }` goes to a page of this file. `Drill = @{ File = 'apps.pages.psd1'; Page = 'App passport'; Key = 'AppId' }` goes to a page of another pages file beside this one: the link carries that file's own uid and that page's own key variable; the file and the page must exist and the page must have a `DrillKey`.

### 5.4 The default need: what a figure rests on

An empty or not-collected value never reads as zero or "no". So every Tile, Table, Chart and Strip has a need of its own **without the definition saying anything**: the basis of the view it reads, from the kept tables `Mgg_ViewBasis` (one row per view: `Basis` complete, partial or not collected, `Sentence`, `MissingFeeds`, and `Short`, two or three words: `Not collected`, `Partly collected`, NULL when complete) and `Mgg_ViewFeedState` (one row per view and feed: `Role` main, other or evidence, `Collected`). A Tile reads the view of its `Value`, a Table and a Chart their `View`, a Strip the views of its parts; a visual that reads several views takes the worst basis.

Grafana interpolates a panel **title** and a panel **description**, not a panel's no-value text (measured in Grafana 13.4.0). So the words reach the page through hidden query variables, two per distinct set of views on a page (`mggbasis1`, `mggbasisd2`, ...; one query each per load, kept tables only): the first holds the separator ` · ` and the short words in lower case (` · not collected`, ` · partly collected`) and is an EMPTY text while the view is complete, so the title is unchanged then and no separator dangles; the second holds `; ` and the full `Sentence` and is the tail of the description. The variables are hidden, single-valued, and carried by no link (the rail carries the filters of the page only; a variable passed in a link is not refreshed on load).

| Basis of the view | Tile | Table, Chart, Strip |
|---|---|---|
| not collected | the short words (`Not collected`) in the value, at AUTO size (no fixed size: Grafana fits the words on one line; a fixed size made figures look like captions); no title tail (the value says it); the description ends with the full Sentence | no row (a strip: every part empty); the title ends ` · not collected`; the description ends with the full Sentence; the static no-value text is `nothing to show` |
| partial, the main feed read only in part | the short words `Partly collected`; the title STARTS with `partial · ` (a narrow tile cuts a tail, and a partial figure must not lose its warning) | no row; ` · partly collected` |
| partial, another (other or evidence) feed missing | the figure stays; the title starts `partial · `; the description has the sentence | the rows stay; the same title and description |
| complete, or no row for the view | the figure | the rows |

No fake row: a table over a view that was not collected returns no row. A panel with no rows over a complete view keeps its meaning through the static text `nothing to show` (a panel that rests on the basis has that text in every state: it cannot hold a variable). A tile whose figure is NULL over a collected view and which has a `StateFrom` says the `Sentence` of that topic, not a dash. Order on a tile: nothing chosen, the basis words, a need that does not hold (fixed words), nothing matches, the figure.

- **Short words are at most 16 characters** (`Not collected`, `Partly collected`). The `Words` of a need with `WordsFrom` are the short words of a tile: the validator refuses more than 16 characters (say `Not evaluated`, not `Rule not evaluated`). A table, chart or time series that rests on the basis has the static no-value text `nothing to show`; whether a bar chart or a time series draws it for an empty frame is up to Grafana (a bar chart was seen to say "no data"; a time series with an empty frame draws empty axes): where it does not, the title tail is the signal.
- **A store refreshed only with `-RefreshKept`** keeps the old text of `Mgg_ViewBasis` and has no column `Short`: the generator stops (exit 3) and says to reinstall the report packs.
- **Layout (round 26)**: a tile has ONE field. The state of its `StateFrom` topic is a coloured circle at the START of its title (green, yellow, red, blue) through a hidden variable, one per status topic (`mggbasisstateN`; kept tables only, single value, never in a link); with a partial basis the order is `partial · `, circle, title (the partial mark always starts the title). The rule L2 counts fields, so a generated tile never breaks it and hand-made pages are judged as before. A verdict strip is 2 grid rows high for one line of its longest sentence (about 140 characters), 3 when it wraps (lines + 1: a table row is 36 px, a grid row 30 px). The subtitles of a row are all as high as the tallest, so the tiles do not stagger and the subtitle stays visible. A dashboard with no time series hides its time picker and has a constant time range (no `now`); a dashboard with a time series still has `now-90d`: classic dashboard JSON cannot take a time range from data. The rail shows the coloured circle only (the state word column is hidden) and its sentence wraps. A chart that is not collected keeps its height: a panel height is static in the JSON.
- **The sentence in plain sight**: `ShowSentence = $true` on a Table, Chart or Strip adds the full Sentence as one transparent row under the chart (one grid row, no border; it has text only while the basis is not complete) or in the note under the table (with a separator before "Showing the first 50 of N rows"). Off by default.
- **Opt out**: `Basis = 'off'` on the visual (pure setup and status counts, which rest on no feed). **Another basis**: `Basis = @('Other_View')` rests the visual on the basis of those views instead of the view it reads.
- **Override with a need of your own** (a tile that rests on a feed other than the main feed of its view): a `Needs` entry over `Mgg_ViewBasis` or `Mgg_ViewFeedState` replaces the default of the visual that names it:
  `PoolRead = @{ View = 'Mgg_ViewFeedState'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'Licence_Projection' }, @{ Column = 'Feed'; Op = 'eq'; Value = 'graph-licenses' } ); Holds = @( @{ Column = 'Collected'; Op = 'eq'; Value = 'complete' } ); WordsFrom = 'Sentence'; Words = 'Pool not read' }`.
  `Where` picks the row, `Holds` is what it must meet, `Words` (typed, no digit) is the SHORT words a tile says while it does not, and `WordsFrom` is the column that is the full sentence (the line under a chart with `ShowSentence`). WordsFrom works on the `Needs` of a Tile, Table, Chart or Strip, not on a column or a total; a Table takes only such needs over the two kept tables. Other needs (the price list) stay as they were and are added to the default.
- **A need that marks instead of saying words** (`Mark = $true`): the figure, or the rows, stay and the visual carries the partial mark while a row of `Where` does not meet `Holds`: a tile starts its title with `partial · `, a table, chart or strip ends it with ` · partly collected`. Use it where a feed that is missing makes the figure a lower bound that is still true (findings or holders counted from what was read), and keep a need with `WordsFrom` for a figure that is simply wrong without the feed. `Where` and `Holds` are written as for `WordsFrom` (`Holds` is what a row must meet for the figure to be complete); `Words` is required and is not shown. The need must read a kept table (`Mgg_...`: the mark reaches the title through the same hidden variables as the words, which never read a plain view), it is no basis need (the default of the visual stays, and the mark is added to it) and it never says words. Words win: while another need with `WordsFrom` of the visual fails, the tile says its words and has no mark. A rule that is Partial in `Mgg_RuleStateKept` (a soft feed, `~feed` in `rule-feeds.txt`) is marked by `Where` Pack and Rule, `Holds` State `ne` `Partial`; the same tile also has the words need over the same table (State `ne` `Not collected`), so the three states read: evaluated, the plain figure; Partial, the figure with `partial · `; not evaluated, `not evaluated`. A rule need reads `Mgg_RuleStateKept`, never the live view `Mgg_RuleState` (a hidden variable and a statement that names two views over it break the limit below). Not allowed on a column or a total (they cannot say it). Pinned in `tests\Test-PageDefGrafana.ps1` (E9b to E9f).
- **Limits kept**: no query names a view twice (`Mgg_ViewBasis` and `Mgg_ViewFeedState` are tables and may be read often); no query reads the wall clock; no threshold colours a figure, so a zero over a basis that is not complete is never green.
- **A definition waits for the two tables**: a store without them (no pack installed yet: every pack install brings them with the home report) gives the message `waiting for the views Mgg_ViewBasis, Mgg_ViewFeedState` and nothing is generated (exit 4), unless every visual says `Basis = 'off'`.
- **Several files of one pack**: `-PagesPath a.pages.psd1, b.pages.psd1` reads them as one definition. A need, dimension or view table that two files define with different content is an error (exit 3, naming both files); no file silently wins (`Join-PdDefinitions` in `tools\lib\PageDefValidate.ps1`).
- **The gate**: `tests\Test-GeneratedPagesNotCollected.ps1` makes each feed of a pack never attempted, then failed, rebuilds the kept results, runs every generated tile, table, chart and strip of the pack, and fails when a tile over a not collected view does not say short words, or a table or chart over it draws a row or is mute (its title, with the hidden variable resolved on that store, must say `not collected`). The list of packs it covers is data at the top of the suite (`$PacksCovered`).
- **The gate that a plain figure does not move** (`tests\Test-PlainFiguresHold.ps1`, fails the build): for every feed of a switched pack (and of the licences pages), never attempted and failed, a visual that shows a PLAIN figure (no mark, not words) must show the same value as on the full store; a marked figure may differ; words always pass. Visuals are matched by dashboard uid and the id in the panel description (`[<id>] Source:`), never by title or panel id. Left out as status by design: verdict strips, the About page, visuals with `Basis = 'off'`, tables over `Mgg_RuleState` and `Room_TrendState`. A planted visual whose figure moves unmarked is the control. The same suite reads `tests\pages\<pack>.expected.psd1` (what each visual says, per feed and state): a page that says less than expected fails, one that says more is counted as a warning. It also prints, for the hand-made pages that remain, how many plain figures move (report only, never a failure). The five packs' own suites (`tests\Test-<Pack>Dashboards.ps1`) run the Sums and Equal entries of `tests\pages\<pack>.checks.psd1` (`tests\pages\CHECKS.md`).

## 6. Agreed fallbacks

| Wanted | Power BI | Grafana |
|---|---|---|
| Split bar in a table cell | drawn in the cell (`SplitAs` is ignored) | `SplitAs = 'chart'` (default): a stacked bar chart placed beside the table, same rows, same order. `SplitAs = 'columns'`: one narrow bar column per part, same maximum, lines up row by row || Bar with a "today" marker | drawn in the cell | plain bar; the marker is dropped and the date columns stay |
| `GroupBy` with `AlsoFlat` | two forms with a switch | two tabs |
| `Strip` | one drawn bar | one horizontal stacked bar |
| Clicking a bar to filter the page | built in | not offered; filters only |
| `StateFrom` on a tile | a coloured edge on the tile | a state dot beside the figure: a second field of the same stat panel, drawn by a value mapping per state; a missing topic row draws nothing |
| A strip part `Within` another | a marked value inside the parent's segment, not added | not stacked: a separate marked line under the strip, "of which <label>: <figure and unit>" |
| `Note` of any form | a text line above the visual | one thin stat panel above the visual, left-aligned |
| `Source` | hover text | hover text (the panel description) |
| Rail | drawn at the left of every page | one shared panel at the left of every dashboard |
| Drill link | the page's drill-through | a link on the row, filters carried |
| Simulation pages ("what if") with a `Selection` | the reader ticks accounts or owners, the report recalculates | the selection is a multi-select dashboard variable of the page (the list of the dimension, searchable, All = nothing ticked); every visual that the dimension reaches counts only the ticked keys, and says `nothing chosen` while none is ticked. No plugin and no panel beyond stat, table and text. Not drawn: ticking in a table with check boxes, a "before and after of one figure" (section 11) |
| A simulation without a `Selection` | recalculated in the report | left out |
| Banner | a full-width line | a one-row table: the state dot, then the typed words |
| A detail page with nothing chosen | the page asks for a choice | one line under the head band says the page's `NothingChosen` words; the key variable counts All as nothing, so tiles say `nothing chosen` and tables are empty (never everybody) |
| Totals row | the total of the visual | one more table panel directly under the table, same columns, over all the rows in view; the note line goes under it |
| Matrix with subtotals (`GroupBy`, `Subtotal`) | a matrix | Grafana's own "group to nested table" transformation: one expandable row per group with the subtotal columns. The transformation could only add up the rows the query returns (the first N of M), so the subtotal is computed by the query over all the rows of the group (a window over the group columns) and carried on every row as `<Header> (subtotal)`, hidden in the rows; the transformation shows that value as `<Header> (sum)` |
| A `Series` on `bars`, `columns`, `stacked`, `share` | one bar or segment per series | the query returns one row per category and series; Grafana's "grouping to matrix" transformation turns the series into fields of one bar chart, with a legend |
| `Form = 'share'` | a 100 percent stacked bar | the share is computed in the query (percent, 0 to 100), drawn as horizontal bars and stacked normally; Grafana's own percent stacking is not used (house rule U1) |
| Money on a chart | the unit in the axis or the title | one thin line directly under the chart: the currency, "more than one currency", or the words of the need; in the last two cases the chart has no bar |
| A file whose pages are all hidden | no navigation | the rail panel stays, with no row, and says `no pages` |
| A `Note` longer than one line of its width | the text box grows | the panel is as high as the text needs (the estimate of house rule L1); the head band grows the same way for a long question |
| A drill into a page of another file | a drill-through to another report | a link by that file's uid, setting that page's key variable |
| More than four tiles in a row | wrap above five | wrap into rows of at most four (prefer equal rows) |

A generator that meets something it cannot draw and that has no fallback here stops with an error naming the page and the visual Id.

## 7. Worked example

The licences pack, as the file `reports\licences\licences.pages.psd1` holds it (this block is a copy; the file is the master). Briefing shows the engine-driven kinds; Pool and runway is an ordinary page with filters, tiles, a table with a bar cell and charts; Briefing variant is a hidden page that repeats the table row of the briefing with the split bar drawn as columns, so a reader can compare the two forms. **The file waits for the status and verdict views** (`WaitsForViews`): the generator says so and makes nothing until they are in the store. The constructs added later (`Where` on a table or chart, OR groups, `Totals`, `GroupBy`, banners, nothing chosen, a drill into another file, a simulation) are shown by the test pack `tests\fixtures\pagedef-test.pages.psd1`, which runs on invented views.

```powershell
# Page definition of the licences pack, format 1 (docs\page-definition.md, section 7 made real).
# Visual keys: Source (the views it reads, hover text), Note (one visible line: typed text without digits, NoteFrom a topic, NoteColumn a column of a single-row view).
# Data only: no SQL, no sentence, no threshold, no colour. Key and column names were checked against reports\licences\views.sql.
#
# The status and verdict views and the Class column of the per-licence views are made by reports\licences\views.sql (this tree). A per-licence detail page ('licence') does not exist, so the Drill of 4.10 is left out.
@{
    Format         = 1
    Pack           = 'licences'
    Title          = 'Licences'
    StatusView     = 'Licence_Status'
    VerdictView    = 'Licence_Verdict'
    PackStatusView = 'Licence_PackStatus'

    # A figure that needs a source says words, never 0, while the source is not there; money needs the price list (docs\page-definition.md, section 10).
    Needs = @{
        PriceList = @{ View = 'Licence_PackStatus'; Where = @( @{ Column = 'Currencies'; Op = 'filled' } ); Words = 'no price list loaded'; Money = $true }
    }

    Dimensions = @{
        Licence      = @{ View = 'Licence_Product'; Label = 'ProductName';      Key = 'SkuId';            Title = 'Licence' }
        LicenceClass = @{ View = 'Licence_Product'; Label = 'Class';            Key = 'Class';            Title = 'Licence class' }
        EntityGroup  = @{ View = 'Licence_Person';  Label = 'EntityGroupLabel'; Key = 'EntityGroupLabel'; Title = 'Entity group' }
        Entity       = @{ View = 'Licence_Person';  Label = 'EntityLabel';      Key = 'EntityLabel';      Title = 'Entity'; Within = 'EntityGroup' }
        Person       = @{ View = 'Licence_Person';  Label = 'PersonLabel';      Key = 'UserId';           Title = 'Person'; Search = $true }
    }

    Views = @{
        Licence_Product     = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Projection  = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Reconcile   = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Demand      = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_UserChange  = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_PoolHistory = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Cost        = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_ReclaimCost = @{ Licence = 'SkuId'; LicenceClass = 'Class' }
        Licence_Seat        = @{ Licence = 'SkuId'; Person = 'UserId'; Entity = 'EntityLabel'; EntityGroup = 'EntityGroupLabel' }
    }

    Pages = @(
        @{
            Topic = 'briefing'; Name = 'Briefing'; Question = 'What to look at first'
            Filters = @()
            Rows = @(
                , @( @{ Id = 'B.1'; Kind = 'Verdict'; Span = 12; Verdict = 'runway'; Size = 'Lead'; Source = 'Licence_Verdict' } )
                , @( @{ Id = 'B.2'; Kind = 'Verdict'; Span = 12; Verdict = 'group-licensing'; Size = 'Normal'; Source = 'Licence_Verdict' } )
                , @( @{
                        Id = 'B.3'; Kind = 'Strip'; Span = 12; Height = 'S'
                        Title = 'Where the money goes, per year'
                        Source = @('Licence_Cost', 'Licence_ReclaimCost', 'Licence_PackStatus'); Needs = @('PriceList')
                        Note = 'Full width is what is bought.'
                        Parts = @(
                            @{ Label = 'Consumed';            Role = 'neutral'; Agg = 'sum'; View = 'Licence_Cost';        Column = 'ConsumedPerYear'; UnitFrom = 'Currency' }
                            @{ Label = 'Unused';              Role = 'warn';    Agg = 'sum'; View = 'Licence_Cost';        Column = 'UnusedPerYear';   UnitFrom = 'Currency' }
                            # "of which": a value inside 'Unused', shown as its own line under the strip, never added to the total
                            @{ Label = 'Certain to take back'; Role = 'good'; Within = 'Unused'; Agg = 'sum'; View = 'Licence_ReclaimCost'; Column = 'ReclaimPerYear'; UnitFrom = 'Currency' }
                        )
                    } )
                , @(
                    @{
                        Id = 'B.4'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Which pool runs out first'
                        Source = 'Licence_Projection'
                        NoteFrom = 'runway'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';   Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'Run-out';   Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';     Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';    Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';   Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'State';     Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                        )
                        Sort = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                    }
                    @{
                        Id = 'B.5'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Membership against licences'
                        Source = 'Licence_Reconcile'
                        Note = 'Group members against people licensed through the group.'
                        View = 'Licence_Reconcile'
                        Columns = @(
                            @{ Header = 'Licence';     Column = 'ProductName' }
                            @{ Header = 'Members / licensed'; Bar = @{ Parts = @(
                                    @{ Column = 'UsersViaGroup';         Role = 'neutral' }
                                    @{ Column = 'MembersWithoutLicence'; Role = 'warn' } ); Of = 'largest' } }
                            @{ Header = 'Members';     Column = 'GroupMembers'; Format = 'whole' }
                            @{ Header = 'Licensed';    Column = 'UsersViaGroup'; Format = 'whole' }
                            @{ Header = 'No licence';  Column = 'MembersWithoutLicence'; Format = 'whole' }
                            @{ Header = 'Not member';  Column = 'LicensedNotMember'; Format = 'whole' }
                            @{ Header = 'Unexplained'; Column = 'Unexplained'; Format = 'whole' }
                        )
                        Sort = @( @{ Column = 'Unexplained'; Order = 'desc' } )
                    }
                )
            )
        }

        @{
            Topic = 'runway'; Name = 'Pool and runway'
            Question = 'How full is each pool, when does it run out, and what does it cost'
            Filters = @('Licence', 'LicenceClass')
            Rows = @(
                , @( @{ Id = '4.0'; Kind = 'Verdict'; Span = 12; Verdict = 'runway'; Size = 'Normal'; Source = 'Licence_Verdict' } )
                , @(
                    @{ Id = '4.1'; Kind = 'Tile'; Span = 2; Title = 'Fullest pool'; Source = 'Licence_Projection'; Note = 'Consumed over purchased units'
                       Value = @{ Agg = 'max'; View = 'Licence_Projection'; Column = 'UtilisationPercent'; Format = 'percent' } }
                    @{ Id = '4.2'; Kind = 'Tile'; Span = 2; Title = 'Earliest run-out'; Source = 'Licence_Projection'; Note = 'At the current weekly growth'; StateFrom = 'runway'
                       Value = @{ Agg = 'min'; View = 'Licence_Projection'; Column = 'RunOutDate'; Format = 'date' } }
                    @{ Id = '4.3'; Kind = 'Tile'; Span = 2; Title = 'Cost to last three months'; Source = @('Licence_Projection', 'Licence_PackStatus'); Needs = @('PriceList'); Note = 'Units to buy at the price table price'
                       Value = @{ Agg = 'sum'; View = 'Licence_Projection'; Column = 'Cost3M'; Format = 'whole'; UnitFrom = 'Currency' } }
                    @{ Id = '4.4'; Kind = 'Tile'; Span = 2; Title = 'Licences short of demand'; Source = 'Licence_Demand'; Note = 'Groups ask for more than is bought'
                       Value = @{ Agg = 'count'; View = 'Licence_Demand'; Where = @( @{ Column = 'Shortfall'; Op = 'gt'; Value = 0 } ) } }
                    @{ Id = '4.5'; Kind = 'Tile'; Span = 2; Title = 'Seats gained'; Source = 'Licence_UserChange'; Note = 'Since the previous load'
                       Value = @{ Agg = 'count'; View = 'Licence_UserChange'; Where = @( @{ Column = 'Change'; Op = 'eq'; Value = 'Gained' } ) } }
                    @{ Id = '4.6'; Kind = 'Tile'; Span = 2; Title = 'Seats lost'; Source = 'Licence_UserChange'; Note = 'Since the previous load'
                       Value = @{ Agg = 'count'; View = 'Licence_UserChange'; Where = @( @{ Column = 'Change'; Op = 'eq'; Value = 'Lost' } ) } }
                )
                , @(
                    @{ Id = '4.7'; Kind = 'Chart'; Span = 4; Height = 'M'; Form = 'bars'
                       Title = 'Pool used, per licence'; Source = 'Licence_Projection'; Note = 'Percent of purchased units.'
                       View = 'Licence_Projection'; Category = 'ProductName'
                       Values = @( @{ Label = 'Pool used'; Agg = 'max'; Column = 'UtilisationPercent'; Format = 'percent' } )
                       Sort = @( @{ Value = 'Pool used'; Order = 'desc' } ) }
                    @{ Id = '4.8'; Kind = 'Chart'; Span = 8; Height = 'M'; Form = 'line'
                       Title = 'Consumed units over the stored loads'; Source = 'Licence_PoolHistory'; Note = 'One point per load.'
                       View = 'Licence_PoolHistory'; Category = 'LoadedUtc'; Series = 'ProductName'
                       Values = @( @{ Label = 'Consumed'; Agg = 'sum'; Column = 'ConsumedUnits'; Format = 'whole' } ) }
                )
                , @(
                    @{
                        Id = '4.10'; Kind = 'Table'; Span = 12; Height = 'L'
                        Title = 'Buy or reclaim'
                        Source = 'Licence_Projection'; Note = 'A straight line through the stored loads: a signal, not a forecast.'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';  Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'State';    Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                            @{ Header = 'Run-out';  Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';    Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';   Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';  Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'Certain seats'; Column = 'CertainSeats'; Format = 'whole' }
                            @{ Header = 'Days gained';   Column = 'DaysGainedByReclaim'; Format = 'whole' }
                            @{ Header = 'In words'; Column = 'RunwaySentence' }
                        )
                        Sort  = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                        # Drill = @{ Page = 'licence'; Key = 'SkuId' }   a per-licence detail page does not exist yet
                    }
                )
            )
        }

        # The same row of two tables with the split bar of the second drawn as one bar column per part (SplitAs = 'columns'), so a reader can say which form reads better.
        # A variant: Hidden (not on the rail), no topic of its own; the dashboard file is licences-briefing-variant.json.
        @{
            Topic = $null; Name = 'Briefing variant'; Hidden = $true; Question = 'The table row of the briefing, with the split bar of the second table as one bar column per part'
            Filters = @()
            Rows = @(
                , @(
                    @{
                        Id = 'V.4'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Which pool runs out first'
                        Source = 'Licence_Projection'
                        NoteFrom = 'runway'
                        View = 'Licence_Projection'
                        Columns = @(
                            @{ Header = 'Licence';   Column = 'ProductName' }
                            @{ Header = 'Pool used'; Bar = @{ Column = 'UtilisationPercent'; Of = 100; StateColumn = 'RunwayStateKey' } }
                            @{ Header = 'Run-out';   Column = 'RunOutDate'; Format = 'date' }
                            @{ Header = 'Weeks';     Column = 'WeeksToRunOut'; Format = 'one' }
                            @{ Header = 'Buy 3M';    Column = 'UnitsToBuy3M'; Format = 'whole' }
                            @{ Header = 'Cost 3M';   Column = 'Cost3MText'; Needs = @('PriceList') }
                            @{ Header = 'State';     Column = 'RunwayState'; StateColumn = 'RunwayStateKey' }
                        )
                        Sort = @( @{ Column = 'WeeksToRunOut'; Order = 'asc'; EmptyLast = $true } )
                    }
                    @{
                        Id = 'V.5'; Kind = 'Table'; Span = 6; Height = 'XL'
                        Title = 'Membership against licences'
                        Source = 'Licence_Reconcile'
                        Note = 'Group members against people licensed through the group.'
                        View = 'Licence_Reconcile'
                        Columns = @(
                            @{ Header = 'Licence';     Column = 'ProductName' }
                            @{ Header = 'Members / licensed'; Bar = @{ SplitAs = 'columns'; Parts = @(
                                    @{ Column = 'UsersViaGroup';         Role = 'neutral' }
                                    @{ Column = 'MembersWithoutLicence'; Role = 'warn' } ); Of = 'largest' } }
                            @{ Header = 'Members';     Column = 'GroupMembers'; Format = 'whole' }
                            @{ Header = 'Licensed';    Column = 'UsersViaGroup'; Format = 'whole' }
                            @{ Header = 'No licence';  Column = 'MembersWithoutLicence'; Format = 'whole' }
                            @{ Header = 'Not member';  Column = 'LicensedNotMember'; Format = 'whole' }
                            @{ Header = 'Unexplained'; Column = 'Unexplained'; Format = 'whole' }
                        )
                        Sort = @( @{ Column = 'Unexplained'; Order = 'desc' } )
                    }
                )
            )
        }    )
}
```

## 8. Open points

1. **Key columns.** The example assumes each view carries the dimension keys it is filtered by. Where a view carries only a label, either the label becomes the key or the engine adds the key.
2. **Money in two currencies.** `UnitFrom` says where the unit is; the Strip and summed tiles need a rule when rows mix currencies. Proposed: no figure, and the text "more than one currency", matching what the Status view does.
3. **Heights.** `S`, `M`, `L`, `XL` need agreed sizes in each front end once the first two pages are rendered in both.
4. **Simulation pages.** Done as far as a variable can carry it: a page with `Simulation = $true` and a `Selection` (section 5, pages) recalculates over the ticked keys. What stays open is the front end: Grafana ticks in a dropdown, not in a table with check boxes.
5. **Detail pages.** Done: `DrillKey` with `NothingChosen`. Nothing chosen says words and shows no row, in both front ends.
6. **Texts.** Titles and typed notes are in the file in English. If the product is ever translated, they move to a text table keyed by visual Id.

## 9. Grafana generator: what maps, what does not

Which set of a pack Grafana gets: Which dashboards a pack has is decided in one place (`src\lib\Mgg.PackDashboards.ps1`): the JSON in `reports\<pack>\grafana-generated\` when that pack is switched, otherwise the JSON in `reports\<pack>\grafana\`; never both, because two sets would answer the same question with different numbers. A pack is switched when its hand-made `grafana` folder is gone (or holds no JSON); while both folders exist the hand-made set is used, the other is ignored, and every tool prints a NOTE saying so. The export, the import, the footer updater, the console and the tests all follow that rule.

Written from the generator: `tools\New-MggGrafanaDashboards.ps1` (with `tools\lib\PageDef*.ps1`) writing `reports\<pack>\grafana-generated\`, the independent evaluator `tools\Get-MggPageValues.ps1` (`tools\lib\PageDefEvaluate.ps1`), the named filter states `tests\pagedef-states.psd1`, and the proof `tests\Test-PageDefGrafana.ps1`, which runs on a scratch store of invented views and the test pack `tests\fixtures\pagedef-test.pages.psd1` (and `-b`, the target of a drill into another file). The licences definition `reports\licences\licences.pages.psd1` waits for its views (`WaitsForViews`); a test covers that the generator refuses it with a clear message while they are absent. The hand-built dashboards in `reports\<pack>\grafana` are untouched, and the generated ones follow the same writing rules (`docs\dashboard-writing.md`).

### 9.1 How the proof works

Two routes to every number. The generator turns a visual into SQL (one small function per construct, in one dialect file, `tools\lib\PageDefSqlite.ps1`). The evaluator reads whole views and does the filtering, aggregation, grouping and sorting itself, in PowerShell, with no SQL of a generator. The test runs the SQL of every generated panel in every named state that applies to its page (`none`, `one`, `nothing`, `chained`; the keys on the demo are printed by the test) and compares. `tools\Get-MggPageValues.ps1 -PagesPath -StorePath -FilterState <JSON or hashtable> [-Page] [-VisualId]` prints the expected values as one JSON document (tiles with value, unit, outcome and state; tables with rows, state keys and bar maxima; charts; strips with parts, `Within` and total; verdicts; notes; the rail); another generator's tests can call it, and read the same states file through `tools\lib\PageDefStates.ps1`.

### 9.2 What maps without a decision

Verdict (sentence and state from the Verdict or Status view), Tile (aggregate, conditions, filters through the reach table, `Empty`, `UnitFrom`, `StateFrom`), Table (listed columns, sort with empty rules, bar cells, state dots, cut note, both split-bar forms), Chart `bars`, `columns`, `stacked`, `share` and `line`, each with or without a `Series`, Strip with `Within`, filters as dashboard variables (label shown, key compared, All, chained with `Within`), notes, sources, the rail, the head band and the footer. A view not listed for a dimension is not filtered: no condition is generated.

### 9.3 How Grafana draws what it cannot draw directly

1. **A state is a dot (the form of the format, section 5.3).** A Grafana table cell takes its colour from its own value, never from another column. The format therefore says the state is a coloured dot in front of the bar or the word, and the bar and word stay neutral. In Grafana the dot is a narrow column of its own, drawn by a value mapping per state. A Verdict is a one-row table: state dot, then sentence. `Lead` and `Normal` differ by row height only (5 and 4 grid rows); a table cell has no font size.
2. **`StateFrom` on a tile.** Chosen: a second field in the same stat panel (`SELECT <figure> AS Value, (SELECT State FROM <status view> WHERE Topic = ...) AS State`), shown beside the figure and drawn by a value mapping per state with a transparent mapping for no state. It needs no extra panel and passes the house rules for stats. A topic row that is missing gives NULL, which draws nothing, never a default colour. The alternative, a one-row table, was heavier and gives up the stat's big figure.
3. **Note.** One thin stat panel above the visual (two grid rows), the same for every kind, left-aligned; the text is a SQL literal (typed note), the status row's `Note` (`NoteFrom`), or a column of a single-row view (`NoteColumn`). A note that is empty draws nothing. `Source` is the panel description (the info icon), prefixed by the visual Id (`[4.1] Source: Licence_Projection`).
4. **Split bar.** Default (`SplitAs = 'chart'`): a stacked bar chart beside the table, a third of the table's span (at least 2 format columns, so the table must be at least 4 wide). Rows are the same and in the same order, but a bar chart does not line up with table rows. `SplitAs = 'columns'`: one narrow bar column per part (the header is the table header of the same column, plus "(bar)"), each a share of the largest single part value in the rows in view, drawn by a gauge cell with its text hidden and the colour of the part's role; they line up row by row. The page "Briefing variant" (`licences-briefing-variant`, hidden, not on the rail) draws the briefing's table row with the second form for comparison.
5. **Strip `Within`.** The stacked bar holds only the parts that are not `Within`. Each `Within` part is a separate thin stat line under the bar, "of which <label>: <figure and unit>", never stacked; with more than one currency the line says so. A thin stat also shows the unit of the bar.
6. **Line chart.** The x axis follows the time picker (default 90 days), so a load older than the picker is not on the chart, although the SQL returns it.
7. **`Search`.** A Grafana dropdown variable is always searchable; `Search = $true` adds nothing, and a very long list (people) is loaded whole.
8. **Rail.** A table panel at the left of every dashboard, six of 24 columns, with the state dot (one column; the marker column of the first rounds drew the dot a second time and is gone), the page name (with the link), and the sentence. Library panels cannot be provisioned from files, so the panel is repeated, generated by one function: byte-identical on every dashboard except the one literal that marks the current page (tested). The engine's Title is not shown as a tooltip. A page with `Topic = $null` shows `RailHint` or nothing. Hidden pages are not in the rail.
9. **Variables carried by links.** A link can carry a variable only if the target dashboard has it, so every dashboard defines the variables of all pages, and hides (`hide: 2`) those its own page does not list. The rail link is `/d/<uid>?...&var-ds=${ds}&${<name>:queryparam}...`; a drill link sets the target page's `DrillKey` variable from a hidden key column of the row.
10. **More than four tiles in a row** (house rule): wrap into rows of at most four, as equal as possible (six becomes 3 + 3). Section 6.
11. **House rules that cost something.** A table whose rows are more than the panel shows without scrolling has a note panel directly under it (and under its totals row): "Showing the first N of M rows" when the query cut the list (`TableLimit` 50), "M rows in all, scroll for the rest" otherwise. It is a count query of its own and never a row of the table's result (rules T1 and T2). A strip part with Role `good` gets its green by a regular-expression override, because the colour rule allows green by series name only for a list of names. A stat's `noValue` must be words, so a failed or empty query reads "no data"; the dash of the format is the mapping for a NULL value.

12. **The generated queries are checked against the store.** SQLite does not fail on a double-quoted name that is no column: it returns the name itself as text, so a panel can show the word `MoneyNote` as its data. With `-StorePath` the generator therefore reads every query it wrote (panels and variables) and requires that every double-quoted name is a column of the view it is read from: a name after `AS` is one the query gives (accepted in `ORDER BY` only), a name after `FROM` or `JOIN` is a view, any other name must be a column of the view of its own `SELECT`. A fault stops the run (exit 3, nothing written) with the dashboard, the panel and the name. Without `-StorePath` the check cannot run; the generator warns that only the format is checked.
13. **The Money panel of the head band** is written only for a pack whose pack status view has the column `MoneyNote` (decided from the store given with `-StorePath`; the generator prints a `NOTE` line when it leaves the panel out). Without a store the panel is written, as the format describes the view.
14. **The `Data as of` panel of the head band** replaces the old `Data age` sentence (house rule D1, `tools\lib\DashboardRules.ps1`). It is a stat titled `Data as of` with four fields, `Oldest data` (the oldest last-complete END time among the feeds that DID load), `Newest data`, `Oldest source` (the feed that sets the oldest) and `Not loaded yet` (the feeds with no complete load, on a line of their own, `none` when there is none), read from `Feed_DataFreshness` once (the no-clock view; a page never reads `Feed_Freshness`, the clock). A feed with no complete load is no part of the first three fields (round 28: one missing feed no longer blanks them); the list in the fourth is cut to what one line of the panel holds, `exo-calendar-processing and 4 more`, because a wrapped line overprinted the next field. The feed list is derived, not typed by the author: with `-StorePath` the generator takes every name in the page's queries (panels and variables, comments left out) that is a view of the kept table `Mgg_ViewFeedState` and lists its feeds of role `main` and `other`; `evidence` feeds are left out, as D1 leaves out the pack's `# evidence-only` tables. `AsOfFeeds` (file or page) adds feeds and never removes one. Without a store the list is not known at generation time, so the panel reads the same kept table when it runs (`"View" IN (the views of its queries) AND Role <> 'evidence'`). D1 checks the typed list against the feeds of the landing tables the page's queries read, through the view texts and the store's `FeedTable`: a list that drifts fails the test. A page that reads no feed says `no source read`. The head band is 4 rows high (`PdStatusHeight`), as high as the four fields need. The pack status view's `DataAsOfSentence` stays the engine's sentence for the rail and the console; the generated head band no longer shows it.
15. **The rail, round 27.** One column of dots: the query has no state column at all (a raw state word cannot be shown, mapped or hidden by mistake), and a page with no state has a blank dot (a space), never `no data`. The sentence is capped at 70 characters in the query (`PdRailSentenceChars`, an ellipsis at the cut); the full sentence is a hidden column `Full`, the hover text of the cell (`cellOptions.tooltip`) and what the cell inspection shows (`custom.inspect`). Capped rather than "row height follows the text": a table row in a fixed-height cell cannot follow wrapped text, so the cap is what guarantees nothing is cut.
16. **Time range from the data, no clock.** A pack with a page that has a time series (a `Chart` of `Form = 'line'`) gives every rail row two hidden columns, `FromMs` and `ToMs`: epoch milliseconds computed in the rail query from the first and last date of the page's series (`strftime('%s', ...)` of a stored value, never `now`), one read of each series view for the whole rail, a page without a series gets the range of all series. The link of the rail is `/d/<uid>?orgId=1${__data.fields.Range:raw}&var-ds=...` where `Range` is a hidden TEXT column, `&from=<digits>&to=<digits>` or an empty text when the series is empty (round 28: `FromMs` and `ToMs` are numbers with the unit `locale`, and the link carried `from=1,795,494,720,000`, which Grafana read as 1970-01-01; and an empty series made the word `null`; a text column carries bare digits, and `noValue` of the column is empty so no `no data` is written into the URL). Measured in the first rounds with the two number columns: measured in Grafana 13.4 by the page author (the target opens with that range, Grafana rewrites it to dates, it survives a reload, it works with the two columns hidden by an override). A page opened directly still has the default `now-90d` range, and says so in one line under the head band: `Opened directly, this page shows the last 90 days; the menu on the left opens it on the dates the data covers.` Test `T1` checks that no rail link to a page with a time series lacks from and to. A pack with no time series keeps `${__url_time_range}`. A rail with a series reads that view once, so its cursor cost is the view's, within the panel budget.
17. **Variables say why they are empty.** Every filter variable has a description: `An empty list means the data behind it was not collected (see Data as of).` The gate (`tests\Test-GeneratedPagesNotCollected.ps1`) judges a page that needs something chosen (it has the nothing-chosen line) after choosing the first key each visible query variable offers on that store; a variable that offers no key passes only if its description says not collected and the view its list reads has the basis `not collected`; the tile then correctly says `nothing chosen`. The gate carries its own fixture page with a person variable.
18. **Height of a verdict strip and axis of a narrow bar chart.** A strip of 2 grid rows (68 px) has a 42 px table row (`md`), one of 3 rows or more the large row (`lg`), so the one row fills as much of the panel as the table allows; the smallest height that holds a table row is 2 grid rows, so a one-line strip cannot be lower. A bar chart narrower than 9 grid columns (a third of the content is 6) has a value axis of a fixed 64 px; wider charts keep the automatic width.
19. **Round 28, nine display fixes seen in a real Grafana 13.4.** (a) The rail link carries `Range`, see item 16. (b) One dot column (item 8). (c) The rail sentence wraps inside its column: the dot column is 50 px wide (Grafana never draws it narrower, so 36 px made the table 14 px wider than the panel and cut the sentence at the edge), the cap of 70 characters stays and ends in an ellipsis, the full sentence is the hidden column `Full`; the rail panel is `2 * pages + 2` grid rows high, not `3 * pages + 2`. (d) A verdict strip of the full width is 2 grid rows (`Get-PdVerdictRows`, no `+ 1`): a one-line sentence has no blank row under it, a two-line sentence still fits. The state block column of a verdict strip and a banner is 50 px wide, not 36 (Grafana never draws it narrower, so the table was 14 px wider than its panel and showed a scrollbar as soon as the page itself had one). (e) The last label of the value axis of a narrow bar chart ("2,500" shown as "2,50") is NOT fixed: Grafana 13.4 draws the label centred on the end of the axis with about 8 px of room on the right, and the classic JSON has no right padding, no tick count and no axis in text form that is narrower (tried: `axisWidth`, `axisPlacement`, a right legend, the unit `short`, which is no narrower); the generator leaves it. (f) `Data as of`, item 14. (g) The line under a partly collected chart or strip (`ShowSentence`) is the first sentence of the basis and how many more there are, the whole text is in the description of the visual; its height is `Get-PdSentenceLineRows` from the width of the visual (the sentence of a basis can be 400 characters, which no fixed height holds). (h) In a table that rests on the basis, an empty cell is a dash (`PdTexts.CellNoValue`); `nothing to show` stays the text of a table with no row. (i) A tile whose value is words (a need with `WordsFrom`, a need that does not hold, the words of the basis) has no `partial · ` in its title: the hidden title variable tests the same conditions, but only over kept tables (a variable never reads a plain view); a figure that is a lower bound keeps the mark.

### 9.4 Engine columns needed (views are not edited by the generator)

`Licence_Projection`, `Licence_Demand`, `Licence_UserChange`, `Licence_PoolHistory` (and `Licence_Cost`, `Licence_ReclaimCost`, `Licence_Reconcile`): the licence class (`Class`, as in `Licence_Product`), so that the example's `LicenceClass` filter reaches the page "Pool and runway". Until then the page leaves the filter out. A per-licence detail page for the `Drill` of visual 4.10 does not exist, so the drill is left out of the file (the generator draws drills: tested on a fixture page).

### 9.5 Layout constants

Content is 18 of 24 columns to the right of the rail (6 columns); one format column is 1.5 Grafana columns, rounded so neighbours never overlap. Height classes in grid rows: S 4, M 8, L 11, XL 14. Defaults: Tile 3, Verdict Normal 4 and Lead 5, Chart 8, Table 11, Strip 4, Note 2 or as many rows as its text needs, the lines under a strip or a chart 2. The caption above a visual (its `Note`) is a thin line of 1 to 3 rows by the length of its text (2 when the text comes from a view); the whole row shares the highest caption band: a caption sits at the bottom of the band, a tile without one starts under the band (the tiles of a row stay on one line), any other visual without one starts at the top of the row and is that much higher. Every figure has a fixed size (tile number 28 px, tile text 20, sentence 14, caption 12): a figure without one is scaled by Grafana to fill its panel. Under the page title the data-age line is 2 rows, as wide as the content when the pack has no money note. All are in `tools\lib\PageDefTheme.ps1` with the state colours (green `#0aac23`, amber `#fbb315`, red `#dc3c3d`, neutral blue `#2370cd`, grey `#a3a3a3`).

### 9.6 Open questions

1. Which split bar reads better, the chart beside the table or the bar columns? Both are generated; the tester answers.
2. A `Banner` and a `Simulation` page with a `Selection` are drawn (sections 6 and 11). A `Banner` is typed text with a state; it cannot show a number from a view yet.
3. Does the note line above every tile (six on the "Pool and runway" page) make the page too busy? If so, the tile notes move to `Source`-style hover text.

## 10. Product lines the format enforces

The validator (`tools\lib\PageDefValidate.ps1`) and the generator hold these, and `tests\Test-PageDefGrafana.ps1` checks each one with a definition that breaks it.

1. **"Signals, not proof."** every page that lists findings or reclaim candidates carries this line, written by the generator under the head band (a fixed text of the theme, not of the definition). A page is one of these when a Table reads a view whose name says finding, action, reclaim or candidate; it must then be marked `ListsFindings = $true`, otherwise the validator fails the table, so the line cannot be forgotten.
2. **No actor.** No column, header, category, series or value presents a person as the one who did an action. MGG reports the owners of objects, never the actors of events (the owner of a site, a group, an application is a column; who changed it is not). The rule reads names, and it is this:
   - Refused: the word `actor` or `initiator`, `who did`, and an action followed by `by`: done, performed, changed, modified, created, deleted, initiated, updated, executed, assigned, removed, added, granted, revoked, approved, requested (`ChangedBy`, `Assigned by`, `CreatedByUser`).
   - Not refused: the same action when the name itself says that a group, an entity, a policy or a rule did it, directly or after one word (`AssignedByGroupId`, `AssignedByGroupName`, `AssignedByListedGroup`, `Assigned by group`, `CreatedByPolicy`): that names an object or a mechanism something came through, not a person. A person of that object is refused again (`AssignedByGroupOwner`, and the same with member, manager, admin).
   - `actor` counts as a word (`Actor`, `ChangeActor`, `actor name`), not as letters inside another word (`Factor`, `Contractor`).
   - Known limit: a name that says an action by somebody and nothing more is refused even when the column holds a kind and not a person (a column `AssignedBy` holding `Direct` or `Group`). The rule cannot see the values; such a column needs a name that says what it holds (the rooms pack calls it `AssignmentKind`).
3. **No person''s sign-in activity on a decision page.** A person''s last sign-in, days inactive, last activity and the like never appear on a decision page: a page marked `ListsFindings` or `Decision = $true`. An application''s sign-in activity is allowed: the visual says `Subject = ''Application''`.
4. **Money only with a currency from a loaded price list.** The rule, as the validator holds it:
   - *What an amount is.* A value with `UnitFrom`; or a column whose name says cost, price, money, saving, spend, amount, budget, per year, per month, yearly, monthly, annual, EUR or USD (`UnusedPerYear`, `YearlyPrice`, `Cost3M`); or a table column marked `Money = $true`. Not an amount: a count (`Agg` `count` or `distinct`); a count of what has or lacks a price (`PricedSeats`, `Unpriced`, `NotPriced`, `SeatsNoPrice`); words about money (a name that ends in `Note`, `Sentence` or `Reason`, so `MoneyNote`); the currency column itself.
   - *Condition 1, the price list.* Every amount names a need marked `Money`: `Needs` on the Tile, the Strip, the Chart, the table column (a bar column too), the total. While the need does not hold the visual says its words (`no price list loaded`); a bar, a chart and a subtotal, which cannot say words, show nothing, and the words are beside them (the currency column, the line under the chart).
   - *Condition 2, the currency.* An amount that is an aggregate (a tile value, a strip part, a chart value, a total) carries `UnitFrom`: the figure is shown with its currency, and rows in two currencies are never added up (the visual says "more than one currency"). An amount in a table cell or a bar is allowed when the table also shows the currency column (a plain column whose name says currency), or when the table's note is the money note (`NoteColumn = @{ View = <PackStatusView>; Column = 'MoneyNote' }`). A `Subtotal` of an amount needs the currency column (the money note is not enough for a sum). An amount the engine wrote as text with its currency in it (a column whose name ends in `Text`, such as `Cost3MText`) needs condition 1 only.
   - Anything else is refused, with a message that names the page, the visual and which of the two conditions is missing. The generator writes the words and the currency test into the query, so the front end cannot show a bare number. The evaluator and the tests run every such visual on a store with no price list.

## 11. Constructs asked for and not done (requests of the page-definition drafts)

Written from `FORMAT-REQUESTS.md` of the drafting round. Done: 1 (where on table and chart), 2 (where with OR), 3 (aggregated rows, as a matrix with subtotals over all the rows of a group: a flat table of one aggregate per group, without the detail rows, is not drawn), 4 (totals row), 5 (empty words per outcome), 6 (drill target in another file), 9 (banner), 17 (`UnitFrom` on chart values: a chart of amounts says its currency or "more than one currency" in the line under it), 18 (a `Note` of several lines, as high as its text), 20 (nothing chosen), 25 (two measures on a line chart), 7 (simulation with a selection, as far as a variable carries it). Not done, and why:

- **8, before and after of one figure (change line under a tile).** A panel cannot ignore one filter of the page; the "before" figure would need a second query that skips the variable, which breaks the reach rule (a view not listed for a dimension is not filtered, a listed one always is). It needs a key like `IgnoreFilters` on a value; not added.
- **10, switch between flat and matrix; 11, priority mark; 12, split bar with named roles; 13, tile click-through; 14, reach per visual; 15, single-select; 16, text colour; 19, export of the filtered list; 21 to 24, 26, 27, 28.** Not part of this round.

## Changes since the first draft

`Format` stays 1.

1. `Subtitle` and `SubtitleNoteFrom` are gone. `Source` (the views a visual reads, hover text, required for the kinds that read a view) and `Note` (one visible line: typed text without digits, `NoteFrom` a topic, or `NoteColumn` a column of a single-row view) replace them.
2. A strip part may carry `Within = '<Label of its parent part>'`: an "of which" value that never adds to the total and is never larger than its parent.
3. `StateFrom` on a tile stays: the state dot beside the figure (Power BI: a coloured edge); a missing topic row shows no state.
4. `Empty` defaults by aggregation: `count` and `distinct` to 0, `sum`, `min`, `max` and `value` to a dash; an explicit `Empty` (a number, or `$null`) wins.
5. Sort: rows with no value come first on an ascending sort unless `EmptyLast`; ties are broken by the first listed column, as an explicit second key.
6. A state in a table is a dot in front of a neutral bar or word in both front ends (section 5.3), not a fallback.
7. `Bar` with `Parts` takes `SplitAs` (`'chart'` default, `'columns'`).
8. Section 6 gains: more than four tiles in a row, `StateFrom`, `Within`, notes, source.
9. `Hidden` also marks a variant page kept for comparison.
10. Meanings fixed in section 5.1: conditions on empty values, rounding of percent and bars, date formats, the units of a visual.
11. Added with the merge of the dashboard writing rules (`Format` stays 1): `Needs` and the three cases of a figure over nothing (words for a source that is not collected, not set up or has no price list, `nothing matches` for a filter, `nothing chosen` for a detail page); `Banner` drawn; `Where` on a Table and a Chart and OR groups; `Totals`; `GroupBy` with `Subtotal` (a matrix with subtotals); several `Values` on a line chart; `Drill.File`; `Selection` on a simulation page; `ListsFindings`, `Decision`, `Subject`; `WaitsForViews`. The "Showing the first N of M rows" line is a note panel under the table, not a last row.
12. After the first use on real page definitions (`Format` stays 1): a file of any size is read, strictly as data; a file whose pages are all hidden gives valid pages; the "no actor" rule no longer refuses a group, an entity, a policy or a rule; the money rule knows the per-year columns, asks for the currency as well as the price list, and covers bars, charts and subtotals; charts take a `Series` on every form, `Form = 'share'`, and amounts (`UnitFrom` on a value, `Needs` on the chart); matrix subtotals cover all the rows of a group; a `Note` is as high as its text; with a store the generator checks every double-quoted name of its queries against the columns of the views, and writes the Money panel only for a pack whose pack status view has `MoneyNote`.
13. Generation 11 (`Format` stays 1): a need's `Where` with `Op = 'filled'` is the form of the licences price-list need (the pack status view with `Currencies` filled); a need that points at the view of the visual that has it is refused; a file without `Dimensions` and/or without `Views` is generated when no page lists a filter, and refused in one sentence naming the missing table when a page does (or when `Views` has no `Dimensions` to name); no statement names a view twice, and a need is tested once per statement (section 5.1).
14. The default need (Format stays 1): every Tile, Table, Chart and Strip reads the basis of its view (section 5.4); new keys Basis (on those four kinds), Needs on a Table, and WordsFrom and Holds in a Needs entry; several files of one pack are joined, and two files that define one need differently are an error.
15. A Needs entry with `Mark = $true` (Format stays 1): the figure or the rows stay and the visual carries `partial · ` (a tile) or ` · partly collected` (a table, chart, strip) while a row of its `Where` does not meet `Holds`; section 5.4.
