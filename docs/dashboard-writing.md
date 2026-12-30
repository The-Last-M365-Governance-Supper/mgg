# Writing dashboards: variables and "All"

Rules for the dashboards under `reports\<pack>\grafana\`. `tests\Test-GrafanaStates.ps1` and `tools\Test-MggDashboardQueries.ps1` enforce them, and run every panel
the way Grafana sends the query (`tools\lib\GrafanaInterpolation.ps1`).

## How Grafana puts a variable into a query (documented behaviour)

| Selection | `${v:sqlstring}` becomes |
|---|---|
| one value `a` | `'a'` |
| several values | `'a','b'` (each single-quoted, a quote inside doubled, joined with commas) |
| All, variable **without** a custom all value | every option value, formatted the same way: `'a','b','c'` |
| All, variable **with** a custom all value | the custom all value **as it is**: no format, no quoting. `${v:raw}` and plain `$v` do nothing either |

Grafana substitutes only variables that exist: a variable query may use only variables defined above it, and a panel only variables of its own dashboard.

## The rule for "All" (one pattern)

* **Default: no custom all value.** `Col IN (${v:sqlstring})`. All expands to every option, quoted. Use this when the option list is complete and short enough to be sent as a list.
* **Where All must mean "no filter"** (the option list is cut with `LIMIT`, or can be long, or the column can hold values that are not options): set the variable's `allValue` to
  exactly `'*'` **with the quotes**, and write every use of the variable as

  ```sql
  ('*' IN (${v:sqlstring}) OR Col IN (${v:sqlstring}))
  ```

  With All selected Grafana sends `('*' IN ('*') OR Col IN ('*'))`: valid SQL, true for every row. With one or two values the first term is false and the second filters.
  A bare `*` as all value is wrong: Grafana inserts it raw, giving `('*' IN (*) OR Col IN (*))`, a syntax error (this broke 49 panels in rc2).
* A variable with a custom all value is used only inside `${v:sqlstring}` in the guard above; never in a title, a link, a text panel, `:queryparam`, or without the guard.
  The quotes of `'*'` would show there. Variables without a custom all value may be used anywhere a list or a value fits.
* Multi-value variables use `IN (...)`; single-value variables may use `= ${v:sqlstring}`. Text boxes (`type: textbox`) always hold one value: `${v:sqlstring}` gives one quoted string.

## Data source JSON (frser-sqlite-datasource)

Every target has `queryType` (`table` or `time series`, a string), `queryText` equal to `rawQueryText` (strings), and `timeColumns` an **array** of strings (`[]` or `["time"]`), never a bare string:
the plugin fails with `cannot unmarshal string into Go struct field queryModel.timeColumns of type []string`.

## Footer and rows

The last panel of every dashboard is the footer text panel, written by `tools\Update-MggFooter.ps1`. Grafana attaches every top-level panel that follows a row to that row, and a collapsed row hides what it owns:
a dashboard that has rows therefore ends with its own expanded, empty row "About" and the footer right after it. `tests\Test-Footer.ps1` simulates that rule on every dashboard.

## Names

Every dashboard title starts with its number inside the pack (`1 Overview`, `2 ...`); the pack's first dashboard is the overview. `tests\Test-GrafanaStates.ps1` and the pack tests check it.

## The cursor budget (a rule of the dashboard tests)

A panel query may open at most **320 cursors** in the final plan of the engine's driver (`tools\Get-MggPanelCursors.ps1` lists the heaviest panels and views; `tools\Test-MggDashboardQueries.ps1 -Local` fails a panel above the budget). The SQLite inside Grafana's plugin (frser-sqlite-datasource 4.1.3 bundles SQLite 3.54.1) raises "VIEWs and/or subqueries nested too deep" when one statement reaches **1000 cursors** while CTEs are expanded; SQLite 3.46.1 (the engine's driver), 3.49.1 and 3.55.0 run the same SQL, so only a real Grafana shows the error. **A heavy view that several panels read, or that one query names several times (the `r` and `tot` copies of a table panel, a union of selects), becomes a kept table** (`reports\<pack>\kept.txt`; a kept table is one cursor); the pack's rules and the contract views then read the table, and in `kept.txt` it is listed before every kept table that reads it.
## A count over nothing: three cases

A figure over nothing is one of three different facts, and the panel says which one. Zero is only the answer when the source was collected and the count is truly zero.

| Case | The panel shows | Never |
|---|---|---|
| The source is collected (or the view is meant to be empty) and the count is truly zero | `0` | words |
| The source is not collected or not set up (a feed that has not loaded, a price list that is not there, a setting that is not made) | words that name it: `not collected`, `not set up`, `no price list loaded` | `0` |
| A filter of the page (a variable) matches nothing | words: `nothing matches` | `0` |

* **Hand-built dashboards.** A count over a variable that matches nothing returns no row, so the card says `nothing matches` through its `noValue` (rule N4 runs every stat that reads a variable in a state whose values match nothing and fails a number). A count over a source that is not collected has no row or a words value in the query, never `COUNT(*)` alone; the words are the ones above.
* **Generated dashboards** (`docs\page-definition.md`; a pack has either its hand-built set in `grafana` or, once switched, its generated set in `grafana-generated`, never both: `src\lib\Mgg.PackDashboards.ps1`): the format says it. A visual lists the `Needs` of its source (a table `Needs` in the file: the view that must have rows, and the words); a tile whose filters can match nothing counts the rows of its filters first (`COUNT(*) = 0` and a filter chosen gives `nothing matches`), and a detail page with nothing chosen says `nothing chosen`. The generated tests run every tile in the state `nothing` (a key that is in no row) and in the state of each failing need.
* The rule for money is the same rule: an amount is shown only while a price list is loaded; otherwise the words `no price list loaded`.

## A tile over a feed that was not read (round 18)

An empty view is correct when its feed was never read, so a `COUNT(*)` over it is 0, and a threshold paints 0 green. The engine says what a view rests on in the kept table `Mgg_ViewBasis` (one row per view: `complete`, `partial`, `not collected`); a stat, gauge or bar gauge that reads such a view asks that table, and the table is a table, so reading it does not name a view twice (the cursor budget grows by one table).

| Basis of the worst view the panel reads | The tile shows |
|---|---|
| `complete` | the figure, as before |
| `partial` | the figure; a figure that is exactly 0 becomes the text `Partly collected` (a partly read 0 is not "none"), in the neutral colour (value mapping, colour `text`). A ranked gauge or bar gauge leaves out its placeholder row ("No ...", 0) and its rows of 0 |
| `not collected` | NULL in every column, which shows the panel's null mapping or no-value text `Not collected` in the neutral colour (a ranked gauge or bar gauge returns no row) |

* **Written by a tool, checked by a test.** `tools\Set-MggTileGuards.ps1` wraps the query (`SELECT CASE ... FROM (<the query>) AS q, (<worst basis>) AS b /* mgg-basis-guard */`), sets the mappings and, where the query always returns one row, `noValue` `Not collected`; it is idempotent and keeps the layout of the files. `tests\Test-TilesNotCollected.ps1` makes each feed of the packs never attempted on a copy of the demo store, rebuilds the kept tables and runs every tile of the hand-made dashboards of apps, licences, sites, retention, groups, copilot and home: no tile over a view that is not (fully) collected returns a 0. A tile that shows a true zero is listed with its reason in `tools\lib\TileGuard.ps1` (`$MggTileAllow`: counts of feeds in a state, the verdict of the store).
* **A look-up or a filtered tile keeps its own no-value text.** Where no row can also mean "the filter matches nothing", the panel keeps its `noValue` (`no data`, `choose an application above`); the guard still returns NULL, the null mapping of the panel shows its text, and the figure is never 0.
* **The tiles of the packs on the Home page** read `Home_PackAction` and, for the state of one pack, `Mgg_PackFreshnessKept` (main feed) and `Mgg_RuleStateKept` (rules that are Not collected). No `COALESCE(..., 0)`: NULL counts mean the main feed was not collected; a count of 0 beside a rule that is Not collected, or beside a main feed that is only partly collected, is NULL too (no-value text `Not collected in full`). A pack that is installed, complete and clean has no row in the view: that, and only that, is 0.
* **What is not guarded:** panels that read no view with a basis row (freshness, `Data as of`, the installed/skipped cards), row-count footers (no row when nothing is listed) and history lines (a time series, no figure).
## "First N of M" is a note under the table

A table that shows fewer rows than the view holds, or more than it shows without scrolling, says how many of how many in a **note panel under the table** (a stat panel, description `mgg-table-note`, fed by a count query, empty when there is nothing to say). It is never a last row inside the result: a row of the result can be sorted away, exported, counted and read as data (rules T1 and T2 in `tools\lib\DashboardRules.ps1`).

* Wording: `Showing the first N of M rows` when the query cut the list, `M rows in all, scroll for the rest` when the rows are more than the table's height shows.
* A totals row of a generated table is its own one-row table panel (description `mgg-table-total`) between the table and the note; the totals are over all the rows in view, not over the rows shown.

## Product lines every dashboard keeps

The same four lines hold for hand-built and generated dashboards; for generated ones the validator and `tests\Test-PageDefGrafana.ps1` enforce them (`docs\page-definition.md`, section 10).

* A page that lists findings or reclaim candidates says **"Signals, not proof."** in a line of its own.
* No column presents a person as the one who did an action: MGG reports the owners of objects, not the actors of events.
* A person's last sign-in or days inactive is never on a decision page (a page that lists findings or reclaim candidates); an application's sign-in activity is allowed.
* Money is shown only while a price list is loaded; otherwise the words `no price list loaded`.
