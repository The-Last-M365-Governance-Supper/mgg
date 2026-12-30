# Grafana dashboards: Power BI (exposure, workspaces, capacities)

`reports\powerbi\grafana-generated\` holds the 11 Grafana dashboards of the powerbi pack, one per page, over the views of the powerbi report (`reports\powerbi\views.sql`). They are written by `tools\New-MggGrafanaDashboards.ps1` from the page definition `reports\powerbi\powerbi.pages.psd1` (`docs\page-definition.md`); the hand-made pages that were here before are gone. The engine only collects; the dashboards only read views. The pack covers what is published to the web or shared with the whole organisation, who stands behind each link, which workspaces exist and have nobody to answer for them, and which capacities they run on.

**What was checked.** The generated JSON is byte-identical to what the generator writes from the definition. Every panel query runs on a demo store in every state of its variables, no query names a view twice, the figures that must agree do agree (`tests\pages\powerbi.checks.psd1`), and what each page says when one feed is missing is checked against `tests\pages\powerbi.expected.psd1` (`tests\Test-PowerBiDashboards.ps1`, `tests\Test-PlainFiguresHold.ps1`). **Not rendered by this test:** it does not open Grafana; the look of the pages was seen by the page author in a real Grafana on invented data only.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only. |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The Power BI report in the store | `reports\powerbi\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report powerbi` |
| Feeds | `powerbi-scan`, `powerbi-published-to-web`, `powerbi-shared-to-org`, `powerbi-capacities`, `graph-users` | Each with at least one complete load. A page whose feed is missing says so (it never shows a bare figure). |

## Import

1. **Dashboards** > **New** > **Import**, upload each file of `reports\powerbi\grafana-generated\` (or all 11 through a provisioning folder: `tools\Export-MggDashboardsForProvisioning.ps1`, `grafana\README.md`). The folder is the pack's whole set: the pack is *switched*, there is no `reports\powerbi\grafana` any more, and `src\lib\Mgg.PackDashboards.ps1` reads the generated folder.
2. Pick the SQLite data source in **Data source** on any page; the side menu on the left (the rail of the pack) carries the choice and the filters to the other pages.
3. The uid of a page is `mggp_powerbi_<topic>`; the Overview is `mggp_powerbi_overview` and the Action list is `mggp_powerbi_actions`. The pages are rewritten by `tools\New-MggGrafanaDashboards.ps1` from `reports\powerbi\powerbi.pages.psd1`; do not edit the JSON by hand (`docs\page-definition.md`).

## Filters

`ds` (Data source) is on every page. A filter is a variable that a page lists in the table below; "All" is a marker value, not a list of every id. A file page (the page of one room, one issue, one workspace) shows nothing until one thing is chosen.

- `Workspace`: Title = Workspace; View = PowerBi_WorkspaceDetail; Key = WorkspaceKey; Label = WorkspaceName; Search = True

## The pages

Each page has its question as its description, a **Data as of** panel in its head (the oldest last complete load of the feeds the page reads), and the side menu. **Pages with a time axis open on the last 90 days when they are opened directly**; the link in the side menu opens them on the dates the data covers. 11 pages:

| Page | Uid | Question | Filters |
|---|---|---|---|
| 1 Overview | `mggp_powerbi_overview` | What is exposed beyond its workspace, and what has nobody behind it | none |
| 2 Action list | `mggp_powerbi_actions` | What needs doing now, most urgent first | none |
| 3 Published to the web | `mggp_powerbi_published-to-web` | Which items can anyone on the internet open, and who stands behind each link | none |
| 4 Shared to the whole organisation | `mggp_powerbi_shared-to-org` | Which items are shared by a link with the whole organisation, and who stands behind each link | none |
| 5 Workspaces | `mggp_powerbi_workspaces` | Which workspaces exist, whose they are, and which have nobody to answer for them | none |
| 6 Not placed | `mggp_powerbi_not-placed` | Which shared items has the scan not placed in a workspace | none |
| 7 Capacities | `mggp_powerbi_capacities` | Which capacities exist and which workspaces run on them | none |
| 8 Indicators | `mggp_powerbi_indicators` | Which rules stand behind the action list | none |
| 9 About | `mggp_powerbi_data-age` | How old the data is, and what the report cannot see | none |
| 10 Export | `mggp_powerbi_export` | The lists of the pack to take away | none |
| 11 Workspace file (hidden: reached by a link) | `mggp_powerbi_workspace-file` | Everything about one workspace | Workspace |

What each page shows (the titles are those of the page; the long lists are cut):

- **1 Overview.** a verdict strip (the engine's sentence). 12 tiles: Workspaces scanned; Personal workspaces; Other workspaces; Reports scanned; Published to the web; Shared with the whole organisation; Open findings; .... 3 charts: Workspaces by kind; Open findings by kind of object and priority; Shared items by state of the link owner. 1 tables: Published to the web.
- **2 Action list.** a verdict strip (the engine's sentence). 12 tiles: Open findings; Priority 1; Priority 2; Priority 3; Items published to the web; Public links with an owner who is not active; Items shared with the whole organisation; .... 2 charts: Findings by kind of object and priority; Findings by rule. 1 tables: Open findings, most urgent first.
- **3 Published to the web.** a verdict strip (the engine's sentence). 12 tiles: Items published to the web; Public: link owners listed; Public: link owner is an active member; Public: link owner is disabled; Public: link owner is gone from the directory; Public: link owner is a guest; Public: link owner is an application or a group; .... 3 charts: Items by state of the link owner; Items by kind; Items by workspace. 2 tables: Items published to the web, one row each; Findings on these items.
- **4 Shared to the whole organisation.** a verdict strip (the engine's sentence). 12 tiles: Items shared with the whole organisation; Organisation: link owners listed; Organisation: link owner is an active member; Organisation: link owner is disabled; Organisation: link owner is gone from the directory; Organisation: link owner is a guest; Organisation: link owner is an application or a group; .... 3 charts: Items by state of the link owner; Items by kind; Items by workspace. 2 tables: Items shared with the whole organisation, one row each; Findings on these items.
- **5 Workspaces.** a verdict strip (the engine's sentence). 8 tiles: Workspaces scanned; Shared workspaces; Personal workspaces; Other kinds; With no active owner; Without an Admin; Reports in them; .... 3 charts: Workspaces by kind; Workspaces by state; Workspaces by capacity. 2 tables: Workspaces with no active owner; Workspaces, one row each.
- **6 Not placed.** a verdict strip (the engine's sentence). 4 tiles: Shared items with no known workspace; Public items with no known workspace; Organisation items with no known workspace; Shared items placed. 2 charts: Items with no known workspace, by kind; Items with no known workspace, by exposure. 1 tables: Shared items with no known workspace.
- **7 Capacities.** a verdict strip (the engine's sentence). 8 tiles: Capacities; Workspaces on a dedicated capacity; Workspaces not on a dedicated capacity; Workspaces on a capacity that is not active; Workspaces scanned; Shared items on a dedicated capacity; Public items on a dedicated capacity; .... 3 charts: Workspaces by capacity; Workspaces by capacity size; Workspaces by state of the capacity. 2 tables: Workspaces on a dedicated capacity; Workspaces not on a dedicated capacity.
- **8 Indicators.** 9 tiles: Rules; Rules that are on; Rules only observed; Rules that are off; Rules with a setup row; Rules at their default; Rules evaluated; .... 1 charts: Rules by what the engine could say. 1 tables: The rules behind the action list.
- **9 About.** a verdict strip (the engine's sentence). 4 tiles: Sources not fresh; Sources of this pack; Oldest complete load (UTC); Setup tables filled. 2 tables: Data as of, per source; Setup of this pack.
- **10 Export.** 4 tables: Shared items, one row each; Workspaces, one row each; Reports, one row each; Open findings, one row each.
- **11 Workspace file.** 4 tiles: Findings for this workspace; Reports in it; Shared items placed in it; People with a right. 5 tables: The workspace; People with a right on it; Reports in it; Shared items placed in it; Findings for this workspace.

A figure rests on the feeds of the view it reads (`Mgg_ViewBasis`, `Mgg_ViewFeedState`). When a feed is missing the page says short words ("Not collected") for a figure that rests wholly on it, carries the mark "partial" on a figure that rests on it in part, and a table or chart says "not collected" or "partly collected" in its title (`docs\reports.md`, "What a figure rests on"). `tests\Test-PlainFiguresHold.ps1` checks that a figure shown plain never changes when a feed is made missing.

## Colours

The generated pages take every colour from `tools\lib\PageDefTheme.ps1`; the page definition names states, never colours. Good `#0aac23`, needs a look `#fbb315`, failing `#dc3c3d`, neutral `#2370cd`, no data `#a3a3a3`. A bar chart has one neutral colour; a chart whose series are states takes the colour of each state. Empty panels say why, in words and not in a number: a tile says short words ("Not collected", "nothing matches"), a table or chart with no rows says "nothing to show" and its title or the line under it says whether the source was not collected. The house rules are in `tools\lib\DashboardRules.ps1`.

## What a reader of the hand-made pages loses

- Power BI had no hand-made pages, so a reader loses nothing by the switch: the generated pages are the first dashboards of this pack, and there is no older set to compare with.
