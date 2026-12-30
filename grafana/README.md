# Grafana for MGG, turnkey

MGG shows its data in Grafana through report packs: `reports\<pack>\grafana\*.json` or, for a switched pack, `reports\<pack>\grafana-generated\*.json` (one of the two per pack, see "Generated dashboards" below; every pack with its dashboards; all packs but `engine` install views, `engine` is dashboards only). This folder makes a clean
install automatic: a data source and the dashboards load by themselves when Grafana starts. No tenant is needed to try it: build the invented
demo store first (`tools\New-MggDemoStore.ps1`, see `docs\demo-store.md`; it can also write a config that points at the store, `-WriteConfig`).

## Steps

1. **Install Grafana.** Tested: Grafana OSS 13.4 with `frser-sqlite-datasource` 4.1.3 on Windows 11. Older Grafana versions have not been tried. Any install works (Windows service, Linux package, container).
   *Hardened Windows hosts:* endpoint protection (for example Microsoft Defender attack-surface-reduction rules that block executables which are new or not widely used) may refuse to run the Grafana executable from a freshly released zip build with "Access is denied". Use the signed installer, or a release that has been out for a while, or ask the host's administrator; do not switch the protection off.
2. **Install the SQLite plugin** `frser-sqlite-datasource` (tested: 4.1.3):
   `grafana cli plugins install frser-sqlite-datasource` (container: `GF_INSTALL_PLUGINS=frser-sqlite-datasource`). Restart Grafana.
3. **Get a store.** Either the demo store, `pwsh -NoProfile -File tools\New-MggDemoStore.ps1` (writes `demo\mgg-demo.db`, about 5 minutes; needs the SQLite driver:
   `tools\Restore-Dependencies.ps1` first), or your own
   store with the report packs installed (`src\Install-MggReport.ps1 -Report <pack>`).
4. **Make the dashboard files** (the dashboards stay single-sourced in `reports\`; this copies each pack's one set, hand-made or generated, and defaults the data source variable; it prints which set each pack used):
   `pwsh -NoProfile -File tools\Export-MggDashboardsForProvisioning.ps1`
5. **Drop in the provisioning**: copy `grafana\provisioning\datasources\mgg.yaml` and `grafana\provisioning\dashboards\mgg.yaml` into Grafana's
   `provisioning\datasources\` and `provisioning\dashboards\` folders, and make the `path:` in the dashboards file point at the folder from step 4
   (`grafana\provisioning\dashboards\files`, one sub-folder per pack; it becomes one Grafana folder per pack). The file ships with the Linux path
   `/etc/grafana/provisioning/dashboards/files`. On Windows write the real path, with forward slashes, for example `path: E:/mgg/grafana/provisioning/dashboards/files`.
6. **Set the store path.** Primary way, and the one to use for Grafana as a Windows service: in `provisioning\datasources\mgg.yaml` replace `${MGG_STORE_PATH}` with the literal
   path, with forward slashes, for example `path: E:/mgg/demo/mgg-demo.db`. The account Grafana runs as must be able to read the file.
   The other way is the environment variable `MGG_STORE_PATH=<full path of the store file>` set in the environment of the Grafana process. Grafana's provisioning page
   says environment variable lookups (`$NAME` or `${NAME}`) work in all provisioning configuration. For a Windows service, Grafana's documentation does not say how
   the service gets its environment variables (its Windows page only points to NSSM for running Grafana as a service and does not mention them), so this is **not confirmed**:
   if you use it, set `MGG_STORE_PATH` as a system environment variable, restart the service, and check on the data source page that the path was filled in. If in doubt, use the literal path.
   Sources: <https://grafana.com/docs/grafana/latest/administration/provisioning/>, <https://grafana.com/docs/grafana/latest/setup-grafana/installation/windows/>.
7. **Restart Grafana.** Open Dashboards: the folders `apps`, `groups`, `home`, ... are there, and every dashboard opens on the data source `MGG` with no choice to make.

Done.

**Point an engine config at the demo store** (to run `Invoke-Mgg.ps1 -List` or the console on it; Grafana does not need this): copy `config\mgg.example.json` to `config\mgg.json`, set
`database` to the demo store path, then `pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List` and `pwsh -NoProfile -File src\Start-MggConsole.ps1`. Or let the generator do it:
`tools\New-MggDemoStore.ps1 -WriteConfig config\mgg.demo.json` (refuses to overwrite without `-Force`; prints both commands with `-ConfigPath`). Details: `docs\demo-store.md`.

## The settings that matter: `temp_store(2)`, `query_only(1)`, `busy_timeout`

The SQLite plugin cannot create temporary files. Any heavier query (a sort, a GROUP BY, a join over the kept results, a `MATERIALIZED` subquery) then fails with
**`unable to open database file (14)`** and the panel shows an error or "No data". The data source must carry the path option

```
_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)
```

- `temp_store(2)` keeps SQLite's temporary data in memory.
- `query_only(1)` makes the connection unable to change anything: any write is refused by SQLite itself, so Grafana can read the store and nothing else.
- `busy_timeout(10000)` makes a panel wait up to ten seconds for a lock instead of failing at once.

**Why not `mode=ro`.** The store is a SQLite file in WAL mode while the runner or the console writes it. A connection opened strictly read-only (`mode=ro`) cannot create the `-shm` file and cannot run the WAL recovery, so a store whose WAL was left behind (a runner that was stopped) or that has no side files fails with **`database is locked (261)`** (SQLITE_BUSY_RECOVERY), and with many panels opening at once they all fail. `query_only` is an ordinary connection that is told not to write: it can create the side files and recover.
**What the account needs.** The account Grafana runs as needs **read access to the store file and write (modify) access to the store's FOLDER**, so that SQLite can create and update `<store>.db-shm` and `<store>.db-wal` there. That is not a write path for MGG data: `query_only` refuses every statement that would change the database. Do not give Grafana write access to anything else.
**What the engine does on its side.** At the end of a runner pass, of an install, of the demo build and when the console exits, the engine folds the WAL into the file and puts the store back to rollback-journal mode (`Set-MggStoreAtRest`): one self-contained file, no side files, which any reader opens. It does so only when no other process holds the store (it gives up after two seconds, nothing changes). `tests\Test-StoreReaders.ps1` proves it with the engine's own driver: six processes at once of each kind (`mode=ro`, `query_only`), no other process holding the store, right after a demo build and after a runner pass, while a writer holds the store open, and after a writer was killed: no "locked", no write possible. **What it cannot show:** the Go SQLite driver inside the Grafana plugin may differ from the driver of the engine; the tester has to confirm it in a real Grafana.
**Do not use `immutable=1`** for a store that a runner writes to: it switches the file locking off and can return wrong results while the file changes. It is fine for a **read-only copy** of the store that nothing writes (an archive, a demo copy).

`provisioning\datasources\mgg.yaml` has the option. If you create the data source by hand, put the same text into **Path options** and `file:` into **Path prefix**. More in `docs\grafana-licences.md`.
**Measured result behind these settings.** On a Grafana 13.4.0 (plugin 4.1.3, SQLite 3.54.1), 74 dashboards and 915 panel queries per pass, the old setting (`mode=ro`, no busy timeout) gave 45 to 62 "database is locked (261)" errors per pass on an idle store, during a live reinstall loop and after a killed writer; the settings above gave zero lock errors in every case, first paint was not slower, and the plugin honours `busy_timeout` (a reader waited 5.1 s for an exclusive holder and succeeded).
**The store folder must be writable by the Grafana service account even for read-only use:** the first query creates an empty `<store>.db-wal` and a `<store>.db-shm` there (measured: this happens with `mode=ro` too). `query_only(1)` is what keeps Grafana from changing any data, not the folder permission.
**Auto-refresh.** With every dashboard open at a refresh of 10 s while a runner pass was running, queries took up to 21 s and each refresh cancelled its own unfinished queries. Do not set auto-refresh below 1 minute while a pass runs (the shipped dashboards ship with auto-refresh off: none refreshes by itself, so none is raised).
## What a real Grafana has confirmed (and what not)

**The data source brings its own SQLite.** The plugin carries its own SQLite library (3.54.1 in plugin 4.1.3), not the one the engine's driver carries (3.46.1), and a version expands a common table expression or view again at every mention, so a view that mentions a heavy one many times can be refused with "VIEWs and/or subqueries nested too deep" there while it runs on the engine's. The views are therefore tested on 3.54.1: `tools\Test-MggViewsOnSqlite.ps1 -Store <store> -SqliteCli <sqlite3.exe>` runs every view of a store through a given command line, and `tests\Test-ViewsOnSqlite.ps1` does it for the command line named by the environment variable `MGG_SQLITE_CLI` (skipped when it is not set). On the demo store every view runs on 3.54.1 except seven `__src` views, which are the sources of kept tables that the engine builds on its own SQLite and no panel reads.

Confirmed by an independent tester in Grafana OSS 13.4 with the plugin 4.1.3: the **All** selection works on the seven affected dashboards in 22 page states; the **footer** is visible on all 74 dashboards; **value mappings** apply on the category axis of a bar chart. Not confirmed there yet: the data source options above against `database is locked (261)` (proved with the engine's own driver in `tests\Test-StoreReaders.ps1`; the Go driver of the plugin may differ), and the two panels that failed with `VIEWs and/or subqueries nested too deep` (apps Overview, Needs attention; licences Reclaim, Two licences of one family): the views they read (`App_HighPrivilege`, `Licence_Product`, `Licence_FamilyOverlap`) are kept tables now. The cause was measured on a Grafana: SQLite 3.54.1 inside the plugin raises that message when one statement reaches 1000 cursors while CTEs are expanded (a cursor budget, not view depth; 3.46.1, 3.49.1 and 3.55.0 run the same SQL). The dashboard tests therefore enforce a cursor budget per panel query (`tools\lib\ViewDepth.ps1`, `MaxPanelCursors` = 320 in the final plan of the engine's driver; `tools\Get-MggPanelCursors.ps1` lists panels and views by cursors), and a heavy view becomes a kept table. The view-depth number (`MaxViewDepth`) stays as a second, coarse guard.

## The manual way (API import)

If you prefer not to provision, create the data source yourself (path options as above), then push the dashboards through the Grafana HTTP API with a
service account token (role Editor or Admin) kept in a file:

```
pwsh -NoProfile -File tools\Import-MggDashboards.ps1 -TokenFile C:\secure\grafana-token.txt [-Report apps,groups] [-Folder 'Governance']
```

Each dashboard's **Data source** variable is then picked at the top of the page (the choice travels to the other pages through the link strip).

## Check that every panel runs

`tools\Test-MggDashboardQueries.ps1 -TokenFile <file> -Database demo\mgg-demo.db -CreateTempDataSource` runs every panel query of every pack through Grafana against a
temporary data source (created and deleted by the script) and prints, per pack, the panel x variable-state pairs run, failing and returning no rows. Every panel runs once for each state of its
variables: the saved default, All, one value, two values (multi-value variables), and for each variable that has All: All with the others on one value, and one value with the others on All.
Without Grafana: `-Local -Database demo\mgg-demo.db` runs the same queries straight on the file. The tool interpolates exactly as Grafana does (see below), so what it reports is what Grafana would send.

## Variables and "All" (the one pattern)

Grafana puts a custom all value into the query **as it is**, without the format and without quotes; without a custom all value, All becomes every option, formatted (`${v:sqlstring}` quotes each value).
So in these dashboards:

* a variable normally has **no** custom all value and is used as `Col IN (${v:sqlstring})`;
* where All must mean "no filter" (long or cut-off option lists) the all value is exactly `'*'` **with the quotes**, and every use is `('*' IN (${v:sqlstring}) OR Col IN (${v:sqlstring}))`,
  which Grafana sends as `('*' IN ('*') OR Col IN ('*'))`.

A bare `*` as all value is a syntax error in Grafana. Details and the reasons: `docs\dashboard-writing.md`; checked by `tests\Test-GrafanaStates.ps1`.

## What every dashboard shows the same way (rules kept by `tools\lib\DashboardRules.ps1`)

* **Colours.** Green is good or healthy, amber needs a look, red is failing or short, blue (or another neutral colour) is a plain count or money, grey is no data. Nothing is green for waste, for a negative value or for a failure. The first page of every pack says so in its description.
* **No data is never "all clear".** A stat that has no row, or a null, reads in words ("no data", "not loaded yet", "choose a room above") on grey, never as a green 0. A green base colour is only for a count that should be 0 (a step above it turns amber or red) or for a count of healthy things (listed in the rule with the reason).
* **Rounding does not lie.** Shares and gauges show one decimal with the unit percent, a share that is not full never shows 100 (the SQL rounds down), percent axes run 0 to 100, charts of whole numbers have no decimals, durations carry their unit.
* **Storage** is counted in GiB (1073741824 bytes) and labelled GiB wherever a dashboard divides; Grafana's own bytes unit also reads GiB. **Money** carries the currency from the price data.
* **Tables** are as high as their rows. A table longer than 20 rows ends with a line "Showing the first N of M rows" (or "All M rows, scroll for the rest").
* **Data as of** has three fields: the oldest last-complete END time among the feeds the page reads, the newest, and the feed that sets the oldest. The feed list is typed in the query and checked by the tests against the landing tables the page's views read (`FeedTable`). Home counts every enabled feed; the engine pages the feeds that made calls.
* **Readable names.** Enum names, template ids and rule codes are shown as words (value mappings from `tools\lib\readable-names.json`, rule Titles from `<Pack>_Rule`, product names from `Licence_Product`).

## Generated dashboards

**How a pack's dashboards are chosen.** Which dashboards a pack has is decided in one place (`src\lib\Mgg.PackDashboards.ps1`): the JSON in `reports\<pack>\grafana-generated\` when that pack is switched, otherwise the JSON in `reports\<pack>\grafana\`; never both, because two sets would answer the same question with different numbers. A pack is switched when its hand-made `grafana` folder is gone (or holds no JSON); while both folders exist the hand-made set is used, the other is ignored, and every tool prints a NOTE saying so. The export, the import, the footer updater, the console and the tests all follow that rule.

`tools\New-MggGrafanaDashboards.ps1 -PagesPath reports\<pack>\<pack>.pages.psd1 -StorePath <store>` writes one dashboard per page of a pack's page definition (`docs\page-definition.md`) into `reports\<pack>\grafana-generated\` (files `<pack>-<topic>.json`, uids `mggp_<pack>_<topic>`, never the `mgg-...` uid of a hand-built dashboard; two pages of one run that would get the same uid stop the generator; tag `mgg-generated`). They are not hand-built and follow the same writing rules (`docs\dashboard-writing.md`). A pack whose views are not in the store yet (the licences pack waits for its status and verdict views) is not generated; the generator says which views it waits for.
