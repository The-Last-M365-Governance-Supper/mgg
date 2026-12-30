# Grafana dashboards: throttling (engine pack)

`reports\engine\grafana\` holds three Grafana dashboards over the **engine's own** HTTP record (the table `HttpMinute` and the `Http_*` views, see
[throttling.md](throttling.md)). The pack has no `views.sql` and no landing tables: the views are installed with every store, so there is nothing to
install with `Install-MggReport.ps1`. Import the dashboards as for the other packs (`tools\Import-MggDashboards.ps1 -Report engine`). They answer:
how hard does the engine push, how often does the service refuse, how much time goes into waiting, how fast does each feed go, and when does this
tenant refuse least.

**Not rendered yet.** These dashboards have not been opened in Grafana. What was checked is the JSON (uids, tag strip, chart rules) and that every
panel query runs and shows the right numbers on a fixture store whose answers are known by hand (`tests\Test-EngineDashboards.ps1`,
`tests\EngineFixture.ps1`).

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Schema version 39, core panels only (stat, bar chart, time series, table, text). Time zone UTC. |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The data source variable is `${ds}`; options as in `docs\grafana-licences.md`: at least `_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)` (without `temp_store(2)` larger queries fail with "unable to open database file"). |
| Data | one or more runs of the engine | The record starts when this version of the engine first runs. Before that every page says "no calls recorded yet" or shows empty tables. |

## The pages

| Page (uid) | Question | Panels |
|---|---|---|
| 1 Throttling (`mgg-eng-throttling`) | How hard does the engine push, and how often does the service say no? | Data as of; tiles: calls, refused calls, share refused, time lost waiting; tiles per connector: safe pace and the pace at which a refusal was seen (the **headroom**); time series of calls per minute with the refusals marked; table per hour; time series of the share of time lost waiting; table of every throttle event. Filter: connector |
| 2 Feed pace (`mgg-eng-pace`) | How fast does each feed go, and what does waiting cost it? | Data as of; tiles: loads, hours spent waiting, share refused; bar chart of items an hour per visit feed, and the same without waiting (the "what if"); stacked bar chart of seconds waited per feed by cause; table of loads. Filter: feed contains |
| 3 When to run (`mgg-eng-when`) | When does this tenant refuse least? | Data as of; heat map (a table whose cells are shaded) of the share refused by hour of day (rows) and weekday (columns); bar chart by hour of day; table of the 12 quietest hours. Filters: connector, **Hours from UTC** (-12 to +14: the hours and weekdays move to your time zone) |

## Chart rules these pages follow

* One y-axis per chart. The calls per minute and the refused calls per minute are the same unit, so they share the axis (refusals are red points). Seconds waited and
  the share waiting are different measures, so they are different panels.
* A legend when a chart has several series. A bar chart with one series has none.
* Status colours only for status: green, amber and red appear only on the tiles "Share refused" and "Time lost waiting", and red on the refusal points. Everything else is a neutral colour, or a
  scale from white to dark blue (the heat map), which is a measurement and not a verdict.
* Next to every chart there is a table with the exact numbers (the hour table, the Loads table, the heat map itself, Quietest hours).
* The thresholds of a coloured tile are written in its description ("green below 1 %, amber from 1 % to below 5 %, red from 5 %").

## Reading the headroom tiles

"Safe pace" is the highest pace (calls a minute, averaged over 10 minutes) at which no refusal and no warning signal was seen; "Refusal seen at" is the lowest pace at
which a refusal followed. Tune against the first: put `minIntervalMs` at `60000 / safe pace` milliseconds, or let `pacing: "adaptive"` find it.
"none yet" means it has not been seen. Both depend on what else the tenant was doing at the time, so look at "When to run" before you trust a number.

## Unverified points

* The heat map shading uses `continuous-blues` and `color-background` cells, which the plugin and Grafana versions above should support; they have not been rendered.
* The time series of calls per minute has one point per minute and connector. Over a time range of many weeks the query returns many rows; use a shorter range (the default is 7 days).