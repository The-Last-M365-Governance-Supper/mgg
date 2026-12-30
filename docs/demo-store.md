# The demo store (invented data)

`tools\New-MggDemoStore.ps1` builds `demo\mgg-demo.db`: a SQLite store of **invented** data (tenant contoso) with every report pack and the home pack installed,
so the Grafana dashboards are populated with no tenant (setup: `grafana\README.md`). The file is git-ignored (`*.db`); the generator is committed. `demo\` and `config\mgg.demo.json` are created inside the clone and are git-ignored too.

```
pwsh -NoProfile -File tools\New-MggDemoStore.ps1                       about 5 minutes, writes demo\mgg-demo.db
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -Seed 7 -Scale 0.5    another world, half the size
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -Data Sites -Report sites,retention -Output $env:TEMP\sites.db     one area while working on it
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -ShowTables                                           also print the progress and the rows of every table
```

The build prints a short summary (tables with rows, rows in all, time, the planted faults in one line) and, with `-WriteConfig`, the "Next:" commands. `-ShowTables` (or `-Verbose`) adds the per-area progress and the row count of every table. `-Scale` below 0.5 is refused when the Groups area is built: it plants more faults than a smaller world has groups for.

## Point a config at the demo store

The dashboards and the engine read the store named by `database` in a config. Two ways to make that config:

**One command.** Add `-WriteConfig`:

```
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -WriteConfig config\mgg.demo.json
```

It builds the store, then writes `config\mgg.demo.json` from `config\mgg.example.json` (contoso values, no real tenant) with `database` set to the store and **`"demo": true`**, and prints the two commands to run next:

```
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -ConfigPath config\mgg.demo.json -List
pwsh -NoProfile -File src\Start-MggConsole.ps1 -ConfigPath config\mgg.demo.json
```

The "Next:" commands come last. The build already installs every report pack and builds their kept results, so the separate `Install-MggReport.ps1` step is only needed for a real store.

It refuses to overwrite an existing file (it checks before it builds anything); add `-Force` to overwrite.

**By hand.**

1. Copy `config\mgg.example.json` to `config\mgg.json`.
2. In `config\mgg.json`, set `database` to the full path of the demo store, for example `"database": "C:\\mgg\\demo\\mgg-demo.db"` (a backslash is doubled in JSON; forward slashes also work).
3. List the feeds: `pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List`.
4. Start the console: `pwsh -NoProfile -File src\Start-MggConsole.ps1`.

**Demo mode is on when the config says `"demo": true` OR the store carries the demo marker.** The builder writes both: `"demo": true` into the config it writes (with `-WriteConfig`), and a marker **inside the store** (the `Meta` key `DemoMarker`, a JSON text with `demo`, `builtUtc` and `generator`). So a config made by hand that points at a demo store, with no `"demo"` key or even `"demo": false`, is still a demo: the console and the runner read the marker when they open the store, and the marker wins over the config. Where demo mode comes from is shown as `config`, `store` or `both`: in `src\Invoke-Mgg.ps1 -List` (a line "Demo store (invented data), demo mode from: ..."), in `GET /api/status` (`demoSource`) and as the tooltip of the console's demo bar. In demo mode:

- the console shows "Demo store: invented data. Collecting is switched off." on every page, disables Start pass, Start loop and Run now, and the server refuses those requests as well; its sign-in line is neutral and it shows the invented host `CONTOSO-GRID-1` and file names, never the operator's machine name or folders (`console.md`, "Demo mode");
- `src\Invoke-Mgg.ps1` refuses to run a feed against the config (exit 6, a message); `-List` works.

**The marker is one way.** Only `tools\New-MggDemoStore.ps1` writes it (`Set-MggDemoMarker`); a real store never gets it, and nothing in the engine sets it. There is deliberately **no tool and no function that removes it**: a demo store cannot be turned into a real one. To collect from a tenant, build a new store (point `database` at a new file; the runner makes it). A copy of a demo store is a demo store too.

The demo config has a fake tenant id and thumbprint; nothing is collected with it. The demo store itself names only invented hosts (`CONTOSO-GRID-1`, `-2`, `-3`) and no real machine name or user name: `tests\Test-Demo.ps1` checks every table of a built store for them.

## What is in it

One world, invented from a fixed seed (`-Seed`, default 20260101; the same seed gives the same people, groups and sites; only the dates move with the clock):
about 2,560 users (160 guests), 320 groups, 360 team, communication and classic sites plus personal sites, 2,300 mailboxes, 56 rooms, 6 licence products,
140 applications with 300 service principals. `tools\lib\DemoCore.ps1` makes the world; one file per area lands it into the landing tables through the engine itself
(`Register-MggFeed` from the collector headers, `Start-MggLoad`, `Write-MggRows`, visit items), so the store is shaped like one a runner filled:

| File | Lands | Packs fed |
|---|---|---|
| `tools\lib\DemoIdentity.ps1` | users, sign-in activity, authentication methods, licences, licensing groups, the setup tables of both packs | identity, licences |
| `tools\lib\DemoSubscriptions.ps1` | the commercial subscriptions of the licences (every lifecycle state, one licence whose subscriptions do not add up to the pool, a trial, a deleted subscription) | licences |
| `tools\lib\DemoGroups.ps1` | groups (a baseline and delta loads), members, owners, service health, issues, message centre | groups, service |
| `tools\lib\DemoSites.ps1` | sites, owners, admin properties, permissions, property bags, preservation holds, usage report, retention setup | sites, retention |
| `tools\lib\DemoMailboxes.ps1` | mailboxes, statistics, permissions, folder permissions, calendar processing, rooms, room lists, schedules | mailboxes, rooms |

The rooms of the demo carry the 2.0 findings from their index, not from the seeded random stream (so no other pack's numbers move): a room in twenty-three is hidden from the address list, one in three has a calendar delegate, one in six has a Send As holder, one in nine processes outside meeting messages, one in four keeps the subject, one in eleven does not enforce the scheduling horizon; a fifth of the rooms state no working week and a few work Monday to Saturday 09:00 to 13:00.
| `tools\lib\DemoApps.ps1` | applications, service principals, credentials, permissions, consents, owners, directory roles, setup tables | apps (and the privileged panels of identity) |
| `tools\lib\DemoCollab.ps1` | teams, channels, channel members and team settings, distribution lists, dynamic lists and their members, mail contacts, Power BI workspaces, the Graph usage reports (no pack reads them: they keep the feeds and the console consistent) | (none) |
| `tools\lib\DemoCopilot.ps1` | the Copilot usage report (user detail, Microsoft's summary and trend, refresh date four days before "now"), two Copilot licence products added to the pool and the user licences, their price, class and name in the licence files; seats in seven entities and one under the floor of five, all four states, two seats with no row in the report, two report rows with no seat, Copilot Studio holders who are not seats; it uses its own seed (Seed + 4242), so no other area's data moves | copilot |
| `tools\lib\DemoEngine.ps1` | HTTP telemetry (with a few throttle refusals), hosts, feed problems for the home page (one late, one failing, one switched off, parked visit items) | engine, home |

Most sweep feeds have several weekly loads, so the history and change panels have a line. Faults are planted on purpose (ownerless groups, expiring secrets,
guests with no use recorded, accounts without strong authentication, near-quota mailboxes, open sharing...), so the "needs attention" panels have findings, and one feed (`graph-licenses`) is shown as Failed with a 403 message so that the failing-feed views have something to show: that is planted, not a real failure; some counts are
larger than a handful because the tenant is large. **Feeds the demo leaves never run.** On a full build, 10 of the 75 registered feeds have no run at all: `exo-app-role-assignments`, `exo-application-access-policies`, `exo-service-principals`, `graph-app-consent-requests`, `graph-app-credential-signin-activity`, `graph-directory-audit-licences`, `graph-report-m365-app-user-detail`, `graph-report-onedrive-usage-account`, `graph-report-sharepoint-activity-user` and `graph-user-employment-dates`. The demo builder plants no data for them, and no report pack reads their tables, so nothing on the report pages is missing. The console shows them as **Not collected**: a neutral state of its own (own count on the Pipeline page, not in the FAIL number, not in the number on the menu), because a feed that was never attempted is not a failure. This is separate from the three planted feed problems above (one failing, one late, one switched off); a build prints the number of never-run feeds on its own line. A partial build (`-Data`, `-Report`) leaves more feeds never run.

Then every pack and the home pack are installed (`src\Install-MggReport.ps1`) and their kept results are built (`-RefreshKept`).

**Cases planted for the pages (invented):** one control is set up for the apps pack (`Setup_Control`, one row decided by the rule NOOWNER, so the Controls page has a row and `App_PackStatus.ControlCount` is 1); one registered application has an empty implicit-grant flag (it reads `Not known` in `App_Inventory.ImplicitAccessTokenLabel`, not `Not allowed`); one application changed its sign-in audience between the two newest loads (`App_Change` has a row with the audience words); and the nine licensing groups of the identity area are in the group list (`Group_UsedFor` has licence rows).

**Change cases.** `-ChangeCase FullLatest` builds a store whose newest load of every feed is a full load, `-ChangeCase SingleLoad` one where every feed has one complete load only; the changes pages then say "cannot be compared yet" and the change tables are empty (the same two edits as `tests\Test-PackStatusTrio.ps1`, R1, made before the packs are installed).

**The findings loop** (docs\reports.md, "The findings loop") is shown at the end of the build by one function, `Add-MggDemoFindingLoop` in `tools\lib\DemoFindingLoop.ps1`: the history of every pack goes back weeks (first seen 0 to 119 days ago), 800 or so findings are closed (fixed after 1 to 25 days) and two dozen are reopened, so `Mgg_FindingTrend` and `Mgg_FindingFixTime` have a line; two exceptions are on the list (`Setup_Exception`: one in the groups pack that ends in 6 days, with a cost, and one in the apps pack that ended 4 days ago, so its finding is Open again and says "exception ended on ..."); one rule of the groups pack is in observe mode (`Setup_GroupRule`); and the licences pack is held as stale (the demo's late usage feed), which `Mgg_FindingGuard` shows. The dates are relative to the day the demo is built.

Nothing is read from a real store and no tenant is called. The dashboards' **Look-up** pages start with an empty text box on purpose (you type a name); they are empty until you do.

## Adding to it

A new area is a file `tools\lib\Demo<Name>.ps1` defining `Add-MggDemo<Name>($ctx)` (returns the rows landed) and listing it in `-Data`. Use only the seeded helpers (`Demo-Pick`,
`Demo-Chance`, `Demo-Int`, `Demo-Guid`), never `Get-Random`, or the store stops being reproducible. Check it with `tools\Test-MggDashboardQueries.ps1`.
