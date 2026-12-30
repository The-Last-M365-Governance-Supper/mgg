# The console

A small web page on the collection host that answers two questions: is collection healthy, and, when it is not, what can I
do about it. It reads the same store the runner writes (SQLite unless the config names another provider), changes the operator settings in that store, and, on the Configuration page, a short list of keys of the config file. On the first start, with no config, it is also the guided **Set up** (below).

## Start it

```
pwsh -NoProfile -File src\Start-MggConsole.ps1
```

Options, all optional: `-ConfigPath <mgg.json>`, `-Port 8787`, `-NoBrowser`. `-ConfigPath` defaults to `config\mgg.json`, as for the runner. **If that file does not exist, or has no tenant and no sign-in in it, the console starts in Set up mode** (it needs no config and no store then; see "Set up"). The console prints its address, `http://127.0.0.1:8787/`, and
opens it in the default browser unless `-NoBrowser` is given. Stop it with Ctrl+C; it closes the database cleanly. The page
needs no internet: it has no external script, style, font or image.

It can run beside a running runner: the database is in WAL mode, so reading is free and the console's writes are single short
statements.

## Demo mode

Demo mode is on when the config has `"demo": true` (written by `tools\New-MggDemoStore.ps1 -WriteConfig`, see `demo-store.md`) **or** the store itself carries the demo marker (`Meta` key `DemoMarker`, written only by the demo builder; the console reads it through the store provider when it opens the store, and it wins over `"demo": false`). `GET /api/status` and `GET /api/config` say where it comes from in `demoSource` (`config`, `store` or `both`); the bar's tooltip says the same. The console then:

- shows the bar "Demo store: invented data. Collecting is switched off." above every page;
- disables Start pass, Start loop, Run now and "Run all feeds of this pack" with a tooltip, and drops the texts that say "use Start pass";
- **refuses on the server** every request that starts collection (`POST /api/runner/start`, `POST /api/feeds/<name>/run`, the sign-in test and the dependency download of Set up) with 409 and a message that says it is a demo store; the buttons are only a hint;
- shows the sign-in as one neutral line ("Demo config: no sign-in is configured or needed"), not a certificate check;
- shows the demo's own invented host (`CONTOSO-GRID-1`) as "this console", never the operator's machine name, and shows file names instead of the folders of the config and the store.

`src\Invoke-Mgg.ps1` refuses a demo store too (exit 6; the config flag or the marker); `-List` works and names the source. Requeue and the other store-only actions still work: they change the demo file, they collect nothing.

## What each section answers

The bar on the left is always visible. On a narrow window it becomes a strip at the top.

**Scheduler (top of the bar).** Whether a runner is active: not running, running a pass, running in loop mode (with start time
and pid), stopping, or stopped unexpectedly. Buttons: Start pass, Start loop, Stop (Start pass and Start loop are disabled on a demo store).
**Bottom of the bar.** Tenant name, database size, the auto-refresh switch (every 15 seconds, can be paused) and Refresh now.

| Section | Question it answers |
|---|---|
| **Pipeline** | Where does the data stop on its way to Grafana? The first page, with five tabs: By worker, By report, Runs (the history per feed), Loads (the ledger, newest first) and Throttling (the engine's own record of its calls). See "Pipeline" below. |
| **Feeds** | Is every feed up to date, and what can I change about it? One row per feed: state, age of the last complete load, when it is next due, cadence, rows, progress of the items (visit feeds), last error, and the actions. Click a feed name for its details: description, connector, policy, address, tables, the last 20 loads, and its settings. The number beside the entry counts stale and failing feeds. It is the table of the feed's own settings; the Pipeline page reads the same feeds as lines of a chain, and By report reads them by report. |
| **Items** | Which visit items did not succeed, and why? Failed and parked items with the error text; Requeue per feed. The number beside the entry counts failed and parked items. |
| **Setup** | Which property keys become columns of the wide view; of the keys in the tenant that are not in the setup yet, at most ten proposals and the rest set aside with a reason; and what the attribute columns of people and mailboxes mean (see "Setup: proposals"). |
| **Hosts** | Which machines run the collection, and may each of them? See "Hosts" below. |
| **Log** | The end of today's runner log, with the lines the console writes when something is changed from it. |
| **Configuration** | What is the engine set up with, is the sign-in healthy, and can I change the few settings that are safe to change here? The last entry. See "Configuration" below. |
| **Set up** | First start: how do I get from nothing to data in Grafana? The only entry while there is no usable config (the others are greyed, with one line saying why); later it is opened from a button on the Configuration page. See "Set up" below. |

There is one menu entry for each name. The older **Runs** page (the list of loads) is the **Loads** tab of Pipeline now, and the older **Freshness** page is **Feeds**; the old addresses `#runs` and `#freshness` lead to them.

Feed states (the Feeds page and the first stage of a Pipeline line): **Fresh** (the newest complete load is not older than twice the cadence), **Stale** (older than that), **Failing** (the last load failed or ended Partial, or a run was interrupted), **Held** (the last load finished but returned far fewer rows than the one before, so it is kept out and the previous data is still shown; the feed's detail says how many rows, and its button **Accept a smaller load, then run the feed** sets `acceptShrink` for one load and asks the runner to run the feed), **Not collected** (the feed was never attempted: no run has finished. It is neutral: not a failure and not good. On the Pipeline page it has its own count and its own filter, it is left out of the FAIL count and of the number on the menu, and so is a report source it feeds; a report whose only open item is a feed that never ran is also **Not collected**, not FAIL), **Disabled**,
**Waiting** (a visit feed that has no items yet because the feed that lists them has not delivered), **Running**. Every state
is written out next to its colour and has its own shape.

Times are shown in local time; hold the pointer over one to see the UTC value.

## Notifications

Lists the notification definitions (name, description, enabled, audiences, views read, last run). **Preview** renders one recipient's mail in the page from current data and writes nothing. **Build to outbox** runs the build of `Send-MggNotification.ps1` (a local write: mail files in the outbox folder, and the notice ledger); it is allowed on a demo store, where the page shows the outbox by file name only. **Send in test mode** appears only when `notify.delivery` has a sender, mode `test` and a test recipient, and never on a demo store. The outbox list opens each built mail in the page. There is no live-sending control: live sending is the command line only. The page says: "MGG builds the mails; it does not send them. Delivery is yours: point your own mail tool at the outbox." See `docs\notifications.md`.

## Pipeline

The first page follows the data from left to right: **worker, host, table, Grafana**. It has five tabs: **By worker**, **By report**, **Runs**, **Loads** and **Throttling**.

### By worker

One line per feed, and a line is **one compact row** (about 48 px, so that 12 or more lines are in view at 1280 x 900): the feed name and shape; then the four stages, each a **status pill** (colour, shape and a word) and **one short line with the most telling number**; an arrow between the stages; and the Run button at the end.

| Stage | Pill | The short line |
|---|---|---|
| **Worker** | Fresh, Running, Stale, Failed, Held, Not collected, Waiting for items, Disabled | last success, as an age ("last success 7 hours ago") |
| **Host** | Runner alive, Idle, Queued, Running now, Runner not alive, Runner died, Excluded | the machine the runner runs on, or "not running" |
| **Table** | Has data, Empty, No data yet, Rows not landed, No current view, Old | rows of the newest complete load, and its age against the cadence ("3 rows, 7 h old of 24 h") |
| **Grafana** | Shown in reports, Kept results stale, Pack not installed, Not used by a report (neutral: a fact about use, not a fault) | the pack names, with "(not installed)" or "(kept stale)" |

A column header above the lines names the four stages once; it stays at the top while the lines scroll. Under each stage name it says how many lines are healthy there and how many break there; click a stage name to see only the lines that break there.

**Click a line, or press Enter or Space when it has the focus, and a detail row opens under it** with the four stage details side by side: every number that used to be in the cell (shape and cadence, done and failed in 24 hours, last error, next run, items, the machine and the runner, the tables with their `_Current` views and a Count button, the packs with their kept results and dashboards) and the buttons that jump to the feed page, the loads, the items, the hosts and the log. Click the line again to close it. Open lines stay open when the page refreshes. The address `#pipeline/worker/<feed>` opens a line.

The five counters at the top (FAIL, WARN, OK, Off, Total) count the lines by their worst stage; click one to filter. The other filters are the pack, the status, a search over feed, table and pack names, and "Only broken".

### How a line is judged (the rules)

A line is **broken at the first stage that is not healthy**; the stages after it say "Waiting", because they cannot be judged until the break is fixed. The pill where the line stops says so. The worst stage gives the line its status: FAIL for a fault, WARN for something that is late or incomplete (Stale, Old, Kept results stale), OK when nothing is wrong. Two neutral classes are neither: **Not collected** (a feed never attempted, including a visit feed still waiting for its item list: no run has happened, so nothing has been collected) and **Not used by a report** (the feed is healthy but no report pack reads its tables). Each has its own count and filter on the Pipeline page and is left out of FAIL, WARN, OK and of the number on the menu, which counts the lines that really break.

**"Empty" and the rows the ledger reports.** Two different facts are kept apart, and the words say which one is meant:

- the **ledger** reports the rows of a load (`Load.Rows`); the table stage shows the rows of the newest complete load as the ledger reports them;
- a table is **registered** (the console says "landed") when the sink has written a first row into it.

| Pill | Means | Status |
|---|---|---|
| **No data yet** | no load of the feed has completed, so there are no rows | FAIL |
| **Empty** | the newest complete load **reported 0 rows** (a visit feed: no table of it holds rows) | FAIL |
| **Rows not landed** | the ledger reports rows, but **no table of the feed is registered**: the two disagree, so the rows are not in the store. The reason names the number | FAIL |
| **No current view** | a registered table has no `_Current` view | FAIL |
| **Old** | the newest complete load is older than twice the cadence | WARN |
| **Has data** | none of the above | OK |

"Empty" is never shown together with rows from the ledger, and "Rows not landed" is never shown for a load that reported 0 rows.

**A disabled feed is not broken.** It has its own neutral state, **Disabled**: grey and dashed, never red or yellow. It is **left out of FAIL, WARN and OK** (the counter Off counts it; Total includes it), the stage counters count enabled feeds only, and its Run button is off. **Its last known data is still shown**: the other three stages are worked out from what is in the store, shown in the same neutral style, and they do not say "Waiting" (that word is only for the stages behind a real break). A report source fed by a disabled feed is shown as OFF in By report, and the verdict of the pack does not take it.

**An excluded host is neutral too.** When the machine that ran the feed last (or the machine of the runner that is alive) is excluded on the Hosts page, the host stage says **Excluded** (grey, dashed, no status). It does not stop the line: the table and Grafana stages are judged on the data that is there.

**Runner died** is the host stage when the runner record names a process that is gone and nobody holds the store lock; Start pass makes a new one. **Runner not alive** is a feed that is due while no runner is running. A runner that is not running while nothing is due is **Idle**, which is fine.

The numbers of the last 24 hours (done, failed, running, the newest failure) come from one grouped query of the ledger (the provider's `Get-MggLoadSummary`); a store provider without it is read through the newest 5000 loads, which is slower and capped (the answer says which, `opsSource`).

### By report

The same facts read backwards: one row per report pack with a verdict (FAIL, WARN or OK) and the number of open issues, when its kept results were last built, and the newest data among its sources and how old it is. Open a row to see its sources, one line each: status, the view or views that read the table, the table, the feed that fills it, the host that last ran it, newest data, age against the cadence, and the issue in words. The verdict is the worst of the sources and of the pack itself: a failed or missing source, or a pack that is not installed, is FAIL; a source older than its cadence, or kept results older than the data, is WARN; a source fed by a disabled feed is OFF and counts for neither. Views are matched to tables by name in the pack's `views.sql`; a view that reaches a table through another view is not listed. Under each pack are its dashboards. The dashboards listed for a pack are its one set, the same one the export and the import use: `grafana-generated` once the pack is switched, otherwise `grafana` (`src\lib\Mgg.PackDashboards.ps1`); the pack's `dashboardSource` says which.

Two buttons under an open pack:

- **Run all N feeds of this pack** asks the runner to run each feed the pack reads (run requests, as the Run buttons do). A visit feed run on request has every item due again, so **its whole work list starts over**; the console asks you to confirm before it does that, for this button and for every Run button.
- **Refresh this pack's kept results** (shown for an installed pack that keeps results) runs `Install-MggReport.ps1 -Report <pack> -RefreshKept` as a child process, the way the console starts the runner. It rebuilds the pack's kept tables now; it collects nothing and installs nothing. **One at a time**: while one runs the button is off for every pack. The outcome is shown under the pack when it ends: refreshed or failed, the exit code and the last lines of its output. A pack that keeps nothing fails with exit 2 and says so.

### Runs

The run history of every feed, from the load ledger only: the latest load (OK, WARN, FAIL or Running), when it ran and how long it took, the loads in the chosen period (24 hours, 7 days, 30 days) and in the last 24 hours, how many completed, completed with item failures, or failed, the average duration, a small bar chart with one bar per day (a day with no load is a gap, not a zero), and the last error. WARN means the latest load ended Partial or completed with failed items; FAIL means it failed. **Hung** means a load is still marked Running although no runner is alive (nothing holds the store lock), or, for a sweep or delta feed, it started more than `console.hungAfterHours` hours ago (default 6). A visit feed is hung only when no runner is alive.

### Loads

The ledger itself (it was the Runs page): every load, newest first, 100 at a time, filtered by feed and status. It shows the status, the start, the duration, the host, the rows, the items and the error.

### Throttling

The engine counts every HTTP call it makes, per minute and connector (`docs\throttling.md`). This tab reads that record in **one request**, grouped on the server by the store provider's `Get-MggHttpSummary` (over the engine's `Http_*` views in the SQLite provider), and shows per connector (Graph, SharePoint, Power BI; Exchange is not counted, it goes through a PowerShell module):

| Column | Means |
|---|---|
| **Calls a minute now** | calls in the last 15 minutes divided by 15 |
| **Last 24 h: calls a minute** | the average over the minutes in which the engine worked on the connector, the peak minute, and the calls in all |
| **Share refused** | answers the engine treated as a refusal (429, or 503 with `Retry-After`) over all calls, 24 h; the highest `x-ms-throttle-limit-percentage` is named when a service sent one |
| **Share of run time waiting** | seconds waited (a service's `Retry-After`, backoff after errors, the gap between calls) over those seconds plus the time the calls took, 24 h |
| **Headroom** | `SafeCallsPerMinute` and `RefusedAtCallsPerMinute` of `Http_Headroom` (`docs\throttling.md`, section 3); read the pair together |
| **Profile, pacing, learned gap** | what is in force: `connectors.<name>.profile` and `.pacing` of the config (defaults named as such), and for adaptive pacing the gap learned and kept in `Meta` (`Pace:<connector>`) with its age |
| **Calls per hour** | a small inline bar chart, 24 hours; an hour with a refusal has a red bar |

Under the table are the last 10 refusals of 7 days (when, connector, feed, refusals, calls the minute before, the wait told, the trimmed scope) and, when `grafana.baseUrl` is set, links to the three engine dashboards. No chart library; read-only.
### Grafana links

Set `grafana.baseUrl` in the config (an `http` or `https` address with no user name, password, query or fragment; example config: empty). A dashboard link is `<baseUrl>/d/<uid>` and opens in a new tab. The console never connects to that address; the link is for your browser. Without it the dashboard titles are shown without links.

## Hosts

A **host** is a machine a runner runs on. Every load records the machine that started it (`Load.Host`), the runner record names its machine, and the store keeps a **Host table**: name, first and last seen, **Enabled**, a note, and when and by whom it was last changed. A runner **registers its host when it starts and touches its last-seen time at every pass**. A store from an older version is upgraded in place when the console or the runner opens it.

The **Hosts** page lists each host with: the state (**Included** or **Excluded**), when it was last seen, whether a runner is alive on it now, its loads in the last 24 hours (and how many failed), the note, and a button to include or exclude it. The machine the console itself runs on is marked "this console". A host that appears in old loads but whose runner has not registered yet is listed too, and says so.

**An excluded host collects nothing.** Its runner logs **one line** saying the host is excluded (`INFO host name=<host> action=excluded`), does no collection, and records nothing as failed. In loop mode it **looks again at every poll**, so including the host resumes work at the next poll without a restart (`action=included` is logged then). A run asked for by name (`-Feed`) on an excluded host is refused: exit code 5 and the reason. A run started from the console on an excluded host is refused with the same reason (409). Run requests stay in the store until a runner that may collect picks them up. The exclusion is stored in the store, so **with a shared store one console can exclude another host**. Excluding the last included host asks for confirmation. On the Pipeline page the host stage of a feed whose host is excluded says **Excluded**.

**The allow-list.** The config key `hosts.allowed` is an optional list of machine names (compared without regard to case). When it is not empty, a runner on a machine that is not in it **refuses to start: exit code 4**, with a message that names the machine; and such a host cannot be included from the console, nor can a runner be started from it. Empty or absent means any machine may run, which is how it was before hosts existed: a single-host installation sets nothing.

A store provider that keeps no host list (see the provider contract: `Register-MggHost`, `Get-MggHost`, `Set-MggHost` are optional) has no exclusion: every host may collect, and the Hosts page says so.

## Configuration

The last page shows how the engine is set up and checks it, in six sections. It is read-mostly: a short list of settings can be changed (below), everything else is changed in the config file as before. It reads the config file again at each request, so it shows what a runner started now would read.

**What is never shown.** An application id, a tenant id and a certificate thumbprint are shown **masked to their last 4 characters** (`********A1B2`). A secret value is never shown or returned, nor is sealed text; a pfx path and a password are not shown. This also holds for error texts. `Hide-Secrets` hides every value of the `auth` blocks, every value under a key named like a secret (password, secret, token, credential, connection string, api key, ...) anywhere in the config, a password read from the environment, **every value the console itself wrote into the config after it started**, sealed text (`mggseal:v1:...`), and **any run of 40 hexadecimal characters** (the shape of a thumbprint) in whatever text the console sends, so a thumbprint the console has never seen is hidden too.

| Section | What it shows |
|---|---|
| **Sign-in** | The tenant name. For the default sign-in and for each connector that has an `auth` block of its own: the application id and the certificate thumbprint (masked; a connector says which of them it takes from the default), and **a live local check of the certificate**: in which store it was found (`LocalMachine\My` or `CurrentUser\My`), whether there is a private key, valid from and to, days left. **WARN** under 30 days; **FAIL** when it is expired, not yet valid, missing on this machine or without a private key here. A pfx file is reported as present or missing. No network call is made and the key is not used. |
| **Store** | The provider. SQLite: the database path, the file size, the driver and its version. Another provider: its name, the provider file and whether it exists, and its settings, with **every value under a key named like password, secret, token or connection string hidden**. **Test connection** opens the store and closes it again and says how long that took. |
| **Hosts** | The Hosts panel (see "Hosts" above) and the allow-list `hosts.allowed`. |
| **Runner** | `runner.pollSeconds`, `runner.maxItemsPerPass`, `runner.keepDays`, `runner.keptResults`, `runner.keptMinMinutes`, `visitBudgetMinutes` and `console.hungAfterHours`, with "(default)" where the config does not set them. The settings of one feed are on the Feeds page (open the feed, Settings). |
| **Grafana** | `grafana.baseUrl`. |
| **Secrets** | The settings that hold a **sealed** value (`mggseal:v1:...`, `src\lib\Mgg.Seal.psm1`, `tools\Protect-MggSecret.ps1`): their names, which certificate each is sealed with (masked), and whether it **opens with the current certificate** (yes or no: it is opened and the result is thrown away at once; the reason is shown when it does not). A secret that is in the config as **plain text** is a **FAIL line that names the setting and nothing else**. Below is the form to seal a new value. |

### What can be changed from the console

The keys are an explicit list in the code; anything else is refused with a message. Every change is checked on the server before it is saved.

| Key | Accepts | Takes effect |
|---|---|---|
| `runner.pollSeconds`, `runner.maxItemsPerPass`, `runner.keepDays`, `runner.keptMinMinutes`, `visitBudgetMinutes` | whole numbers in a range (stated in the refusal) | when a runner starts |
| `runner.keptResults` | true or false | when a runner starts |
| `console.hungAfterHours` | a number from 1 to 720 | **at once** |
| `hosts.allowed` | a list of machine names (empty is allowed); a list that leaves out this host needs a confirmation | when a runner starts (the console reads it at once) |
| `grafana.baseUrl` | an http or https address (the rule of the start-up check) | **at once** |
| `auth.clientId`, `auth.thumbprint`, `connectors.<name>.auth.clientId`, `connectors.<name>.auth.thumbprint` | a GUID; a 40 character thumbprint whose **certificate exists on this machine and has a private key** (checked before saving) | when a runner starts. **Asks for confirmation** |
| `store.provider`, `store.providerPath`, `store.settings.<name>` | a provider name; a `.psm1` file that **exists**; a setting that is not a secret (a name or a value that looks like one is refused: seal it). The store part is also checked as a whole with the engine's own rule | after the runner and the console are restarted. **Asks for confirmation** |
| a secret (the form under Secrets) | a setting under `connectors`, `store`, `publish`, `collectors` or `exo`, whose last part is a secret name | when a runner starts |

**How a change is written.** The new config is checked to be valid JSON; **a timestamped backup of the config is made next to it** (`mgg.json.<yyyyMMdd-HHmmss-fff>.bak`, the newest 10 are kept; it holds what the config held, so protect it like the config); the new text is written to a temporary file and **renamed over** the config (a reader sees the old file or the new one); **keys the console does not know are kept**, with their order and values. The file is saved with two-space indentation (comments are not valid JSON and are not kept). A change that would not alter anything makes no backup. The answer says whether a restart is needed and whether a runner is running now (it keeps the old value until it is restarted). The change is written to the console log: `INFO console config key=... from=... to=... backup=...` (application ids and thumbprints masked).

**Sealing a secret.** Name the setting (for example `connectors.contosoapi.auth.password`) and give the value. It is sent once over loopback, **sealed on the server** with the sign-in certificate (the connector's own certificate for a setting under that connector), written to the config as sealed text, and the form is cleared. It is not logged, not returned, not kept; the log line names the setting only. A sealed value opens only on a machine that has the certificate with its private key, and only under the setting name it was sealed for.

**What the console can now do that it could not.** It can change the application id, the certificate and the store of the engine, so anyone who reaches the console's port with the token can repoint the engine to another application, certificate or store. The protections are in "Security model" below; the risk that remains is stated there.

## Set up

The first start must lead to data, so it is a guided set-up and not a README exercise. **With no config file, or a config without a tenant and a sign-in, the console starts in Set up mode.** It needs no store then and opens no database. The page opens on **Set up**; the other entries are greyed with one line saying why; every route of the console except Set up's own (`/api/wizard/...`) answers 409, the state-changing ones too, until the config has been written. Set up can be opened again later with the button "Open Set up again" on the Configuration page.

One step per screen, with **Back** and **Next**. **Next stays disabled until the server has checked the step** (the page cannot decide that), and a later step cannot be opened before the earlier ones are done. The progress is kept on the server, in memory and in a small state file next to the config (`mgg.setup-state.json`: names, ids and choices, never a secret and never a private key), so a reload of the page, or a restart of the console, comes back to the same step with the same choices. Ids and thumbprints reach the page masked to their last four characters; a field left empty keeps the saved value. All Set up routes need the per-start token like every other route.

| Step | What it asks | What the server checks before Next |
|---|---|---|
| **1. This machine** | PowerShell, the SQLite driver, the folders, the host name | PowerShell 7.4 or later; `Microsoft.Data.Sqlite.dll` in the driver folder; a file can be made in the store folder and the log folder (a probe file, removed again). If the driver is missing the page shows the exact command (`pwsh -File .\tools\Restore-Dependencies.ps1`), says what it downloads (five pinned packages from `api.nuget.org`, into `lib\sqlite`, nothing system-wide, no signature check) and offers **Re-check** and **Run it for me** (after an explicit confirmation). The host name shown is the one this machine is registered under (Hosts page) when the first run starts. |
| **2. Tenant and application** | tenant id or domain, application (client) id, the SharePoint name of the tenant | the tenant is a GUID or a domain name; the application id is a GUID; the SharePoint name (the part before `.sharepoint.com`, filled in for a `.onmicrosoft.com` domain) is letters, digits and hyphens. Plain words say what to create in Entra: an app registration, **no redirect URI, no secret**, with a link to the Entra portal that opens in a new tab (`rel="noopener noreferrer"`). |
| **3. Certificate** | choose one, or make one | **Choose:** the certificates of `LocalMachine\My` and `CurrentUser\My` that have a private key (subject, valid to, store, thumbprint masked); an expired one cannot be chosen; its public part can be saved as a `.cer` file. **Make:** a self-signed certificate, RSA 3072 with SHA-256, **key not exportable**, for signing, valid two years, in `CurrentUser\My` (`LocalMachine\My` when the console runs as administrator), named `CN=Mgg <tenant name>`; **only its public part** is written, as a `.cer` file next to the config, at a path shown on screen, with the instruction to upload it under the application's Certificates & secrets. The file is checked to hold no private key. The server then does the same local check as the Configuration page (found, private key, valid, days left). |
| **4. What to collect** | the report packs | at least one pack. One line each says what the pack answers. The feeds a pack needs come from its `landing-tables.txt` and the headers of the collectors; the page then lists **the exact application permissions** of those feeds, grouped by API (Microsoft Graph, SharePoint, Power BI, Exchange), each with a copy button, with the note that **an administrator must grant consent**. Read-only permissions are marked; the three broader than read (`Sites.FullControl.All`, `Calendars.ReadBasic.All`, `Exchange.ManageAsApp`) are marked with the reason (`docs\security-assessment.md`, section 2). A permission that is one of several ("or Directory.Read.All") or only for extra names is marked as alternative or optional. The list comes from `Get-MggPermissionPlan` in `src\lib\Mgg.Setup.psm1`, the same code that makes the permissions table of the security document (`Get-MggPermissionTable`). |
| **5. Test sign-in** | one button | **The only step that goes to the network, and only when the button is pressed.** For each API the chosen feeds use, through the engine's own HTTP module (all its rules apply: https only, GET only, a token only to its own host): a token with the certificate, then one small read: Graph `GET /organization?$select=id`, SharePoint `GET /_api/web?$select=Id` on the root site of the tenant, Power BI `GET /admin/groups?$top=1`. **Exchange** is reached through a PowerShell module: the step says whether `ExchangeOnlineManagement` is installed and makes no call. The result per API is **token ok / read ok**, or the service's error in words with the usual cause: certificate not uploaded yet, application or tenant wrong, clock off, consent not granted, SharePoint name wrong, network. The step is done when every API passes; **Continue without a passing test** is a separate, explicit checkbox (consent often takes a day). |
| **6. Store** | the SQLite file | the provider is shown (`sqlite`, built in); a path with the default filled in (`<installation>\store\mgg.db`); not a folder, not a network share, in a folder where a file can be made. Another provider is offered only when a provider name and the path of its `.psm1` are typed (the file must exist; the whole config is checked again at step 8). |
| **7. Pace** | one question | `gentle`, `balanced` (preselected) or `aggressive`, one line each (`docs\throttling.md`, section 4), and a checkbox for **adaptive pacing** (off by default) with the warning that pushing to the limit can be felt by other applications of the same tenant. |
| **8. Write the config** | one button | The config is written with the Configuration page's own write: checked as valid JSON, a timestamped backup (none for the first config), a temporary file and an atomic rename; keys it does not know are kept. Before that the engine's own checks run on the result (`Initialize-MggHttp`, `Resolve-MggStoreConfig`). **It sets** `auth.tenantId`, `auth.clientId`, `auth.thumbprint` and `connectors.graph|spo|powerbi.profile` and `.pacing`; **only when absent** it sets `tenantName`, `database` (or the other provider), `store.provider`, `userAgent`, `httpTimeoutSeconds`, `runner` numbers, `exo.organization` (when an Exchange feed is chosen), `grafana`, `console`, `hosts`, `pivots` and `collectors`. A config that already works needs a confirmation to be written again. The console then leaves Set up mode **without a restart**, installs the chosen packs and the home pack in the store (one child process each, `Install-MggReport.ps1 -Report <pack>`, progress shown) and offers **Run the first collection now**: the runner is started once with `-Feed <the chosen feeds, sweeps first>` and `-MaxItems <n>` (default 50, 1 to 1000) so that the visit feeds end in minutes. The page then goes to the Pipeline page, where the run is visible. Then the feeds are set: every collector is registered in the store, the feeds the chosen packs and the already installed packs read are left on and the others are **switched off** (Feed.Enabled, as on the Feeds page), so the next normal pass does not call APIs whose permissions were not granted. Set-up records in the store (meta `SetupFeedsOff`) which feeds it switched off, and manages only those: running it again with more packs switches the newly needed ones on, and a feed the operator enabled by hand (on the Feeds page or otherwise) is never switched off again. The Feeds page shows "off: not needed by an installed pack" for them, with the pack(s) that would need them. |
| **9. Grafana** | information and one field | What to install (Grafana OSS 13.4 (tested; older versions not tried), the data source plugin `frser-sqlite-datasource`, version 4.1 or later, with its install command); the data source settings to type, each with a copy button: **Path** (the store file), **Path prefix** `file:`, **Path options** `_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)`; the command to import the dashboards (`tools\Import-MggDashboards.ps1`); and the field `grafana.baseUrl` (saved with the Configuration page's own validated write). |

**Why `temp_store(2)`.** (The plugin cannot create temporary files; this is the one setting every install needs.) The path option keeps SQLite's temporary data in memory. Several report views use `MATERIALIZED` subqueries, which SQLite otherwise writes to a temporary file; with a plugin that cannot create temporary files that fails on larger queries as `unable to open database file`, and the panels show "No data". The same option is described in `docs\grafana-licences.md`, where the data source is described for every report.

**Not done by Set up:** it does not touch feeds that were enabled by hand (feeds that no installed pack needs are switched off in step 8, see above; a feed you switched on yourself stays on); it does not create a scheduled task or a service (see "Starting and stopping the scheduler"); it does not grant consent, upload the certificate or create the Entra application (it cannot: it never writes to the tenant); it does not install Grafana or its plugin.

**Tests.** `tests\Test-Setup.ps1` starts a console with no config on a free loopback port and walks the nine steps (validation of each, the certificate made and removed again, the `.cer` without a private key, the sign-in test against the fake network layer `tests\fixtures\FakeSetupHttp.ps1`: token refused, consent missing, ok; the written config passes the engine's own validation and `Invoke-Mgg.ps1 -List` works on it). `-RestoreScript` and `-HttpFake` of `Start-MggConsole.ps1` replace the restore script and the network by stubs for those tests and for screenshots; they are command line parameters and no request can set them.
## Setup: proposals

The Setup page lists the keys the tenant has that the setup does not know yet. A tenant can carry far more keys than a person can decide about one by one, so the page does the counting and asks only about the few that can matter. The rule of the product holds throughout: **facts are detected, meanings are proposed, a person confirms; nothing is given a meaning by default.** The page says what it sees and asks. It never decides what a key means.

**The profile.** For every key the store computes, in two grouped reads and no per-key query (`Get-MggKeyProfile`, store contract, `src\lib\providers\Mgg.Store.Sqlite.psm1`): the objects that carry it, their share of all objects, the number of different values, the share of empty values, the typical (average) length of a value, and the five most frequent values with their counts. It is not specific to the property bag: the pivot of the config (`pivots`: `sourceTable`, `nameColumn`, `valueColumn`, the first key column as the object) names the table, so any pivot source gets the same page. Time: the plan is one pass over the table (a join to the visit items by index, the setup rows by their covering index, one temporary B-tree per grouping), so the time grows with the rows and not with the keys.

**The class of a key** is decided in engine code (`src\lib\Mgg.SetupProposal.psm1`) from that evidence and nothing else; the first check that fits wins:

| Class | Reason shown | Default |
|---|---|---|
| Written by the platform | the name matches a pattern of the list below | shipped list, dated 2026-12-25 |
| Empty everywhere | no object has a value | none |
| On very few objects | filled on less than `floorPercent` of all objects (exactly the floor is not few) | 5% |
| Long values: not a classification | the average value is `longLength` characters or more | 200 |
| Same value everywhere | one single value | none |
| Nearly unique per object: looks like an identifier or a date | at least `uniquePercent` of the filled rows hold a different value, over at least `uniqueMinRows` rows | 90%, 10 rows |
| Candidate | the rest | |

The candidates are ranked by `share of objects filled x (1 - different values / filled rows)`: how much of the tenant a key covers and how well it separates (few values over many objects come first); a tie is ordered by name. **At most `maxProposals` (default 10) are proposed.** A key that is a candidate but not in the first ten waits under "Candidate beyond the limit of proposals" and is a click away. The six settings are in the config, `console.setupProposals` (`maxProposals`, `floorPercent`, `uniquePercent`, `uniqueMinRows`, `longLength`, `exampleCount`), an unknown name or a value out of its range stops the console at start with a message that names it; the page shows the values in force above the proposals. Nothing is hidden for good.

**A proposal** is a sentence built from the evidence, for example: "Filled on 77% of sites with 4 different values (examples: Confidential (114), Internal (107), Open (98)). It looks like a classification: a few values shared by many. Use it as a column?", with three answers. **Use it as a column** asks for the column name (the same dialog as before). **Not now** and **Never for this key** are remembered, in the table that already holds the setup rows (`PropertySetup`): a row of the set `console-later` or `console-never`, `Enabled = 0`, which makes it no column (the pivot reads enabled rows only), and which the CSV import never touches (it only deletes rows of the sets it names). The key is not proposed again; it sits in the set-aside under "Answered: not now" or "Answered: never for this key", with **Ask again** (removes the row) and **Add** (picks it by hand and replaces the answer). The table of columns on the page does not list these rows; `GET /api/setup` gives them apart as `remembered`.

**N more keys set aside.** Everything else sits behind one line (a `<details>`), a table grouped by reason with counts, one line of what was seen for each key and its example values, and **Add** on every row: any key can still be picked by hand. The example values are data of the organisation and are shown as text, never as markup; on the demo store they are invented. The page is local only, as before.

**Written by the platform** is data, not code: `reports\engine\setup-proposals\platform-keys.json`, shipped filled in and dated. Each pattern (a name with `*` and `?`, case ignored, matched against the whole name) says where it comes from and how sure it is (`documented`, `likely`, `uncertain`). It is written from knowledge of Microsoft's documentation of the SharePoint property bag, **without a network check on the day it was written**: the uncertain ones are marked, and the list is a fact about the platform, which a customer extends and never has to trust blindly. The customer's own patterns go into `platform-keys.json` next to `mgg.json` (the key `patterns` only); they are added to the shipped list and cannot take one away. The page names the patterns in force and their date.

**What a column of a directory or mailbox list means.** The same profile, classes and ten-proposal cap apply to columns of one table (`Get-MggColumnProfile`): on people the fifteen extension attributes, department, company name, job title, office location, employee type, usage location and country; on mailboxes the fifteen custom attributes; on groups the extension columns the groups feed lands, which is none today (`graph-groups` lands no such column, so nothing is asked about groups until it does; `reports\engine\setup-proposals\attribute-sources.json` names the columns, the table, the free-text columns and the entity setting, and is the place to add them). A column the table does not have is left out. The cap of ten counts across all lists, most informative first; the rest is set aside with its reason (empty everywhere, same value everywhere, nearly unique, long, on very few). A column declared `freeText` there is never interpreted: the page says "filled on N%" and nothing more. A proposal reads: "Extension attribute 3 is filled for 92% of people and has 11 different values (examples: ...). It looks like a classification: a few values shared by many. What does it mean in your organisation?" The person picks one of: the organisational unit, a type (of user, of mailbox), a location, a cost code, something else with a name they type, nothing (do not ask again), not now.

- **The organisational unit takes effect today.** It sets the existing entity setting that names the attribute that gives a person their entity (`UserEntityAttribute` in `Setup_EntitySetting`, `docs\entity-dimension.md`), so `Identity_ObjectEntity` reads that column from the next refresh of the kept results. One unit per list: a second answer replaces the first, which becomes "not now" with a note. A column the entity setting already names (the default `Department` included) is shown as decided and never proposed; another meaning for it is refused until the setting is changed. If a customer file `EntitySetting.csv` exists, it is the whole truth of that table and a change of the file replaces what the console wrote: keep the setting in one place.
- **The other meanings are recorded and shown; wiring them into rules and reports is later work.** The page says so. They go into one small new setup table, `Setup_AttributeMeaning` (`Source`, `Attribute`, `Meaning`, `Label`, `DecidedBy`, `DecidedOn`, `Note`; declared in `reports\engine\setup-tables.txt`, example `AttributeMeaning.example.csv`): the answer, the name typed for "something else", who decided (`console on <machine>`, as the Hosts page does) and when (`yyyy-mm-dd`, UTC). No home existed for this, so it is new; it is made on the first answer when the store has no pack installed. Where a list has no entity setting (mailboxes, groups) "the organisational unit" is recorded only, and the note says so.

Routes (all behind the per-start token for POST): `GET /api/setup/proposals?source=`, `POST /api/setup/decision` (`source`, `propertyKey`, `decision` use, later, never or again, `outputName` for use), `GET /api/setup/attributes`, `POST /api/setup/attribute` (`source`, `column`, `meaning`, `label` only for "something else"). They carry no machine fact and no path. The older `GET /api/setup/unlisted` stays as it was. Tests: `tests\Test-SetupProposal.ps1` (a fixture with one key of each class, both sides of every threshold, the cap, the ranking, the words, the platform file, the store reads) and the `PR`, `PK`, `PD` and `AT` checks of `tests\Test-Console.ps1`.

## What a second store provider must add for the console

The console works on any provider that exports the store contract (`src\lib\Mgg.StoreContract.psd1`). These are the additions the console and the runner use on top of the first version of that contract, all of them cumulative. The first three are not optional in practice: without them the host columns of the Pipeline and Hosts pages are empty ("unknown (before this version)").

1. A **nullable `Load.Host`** column, filled by `Start-MggLoad` with the name of the machine that starts the load (`[Environment]::MachineName`); NULL for loads made before.
2. **`Host`** in the rows of `Get-MggLoadList`.
3. **`LastHost`** in the rows of `Get-MggLoadStartByFeed` (the `Host` of the newest load of each feed).
4. Optional: **`Get-MggLoadSummary`** with `-Kind Feed | Day | Host` (the SQLite provider's comment is the specification). `Feed` rows carry, besides the period counts, `Running`, `Done24`, `Failed24`, `LastFailUtc`, `LastFailError` and the newest load (`LastLoadId`, `LastStatus`, ...); `Host` rows are `Host`, `Loads`, `Failed`. Without it the console sums `Get-MggLoadList` (the newest 5000 or 20000 loads) and says so.
5. Optional: **`Register-MggHost -Store -Name [-NowUtc]`** (insert with Enabled = 1, or set `LastSeenUtc`; returns the row), **`Get-MggHost -Store [-Name]`** (rows: `Name`, `FirstSeenUtc`, `LastSeenUtc`, `Enabled` 1 or 0, `Note`, `ChangedUtc`, `ChangedBy`; names compare without regard to case) and **`Set-MggHost -Store -Name [-Enabled] [-Note] [-ChangedBy] [-NowUtc]`** (creates the host when it is not known; an empty note clears it; returns the row). A `Host` table with those columns, created when an older store is opened (the SQLite provider does it in `Update-MggSchema`). Without these three there is no host list: every host may collect, the Hosts page says so and refuses to exclude.

6. Optional: **`Get-MggHttpSummary -Store -Kind Connector | Hour | Minute | Event [-Hours N]`** (the Throttling tab; the SQLite provider's comment is the specification). It returns plain rows summed from the engine's own record of its HTTP calls (the `Http_*` views of `docs\throttling.md` in the SQLite provider; a second provider reads whatever it keeps that record in): `Connector` rows are `Connector`, `Calls`, `ActiveMinutes`, `PeakPerMinute`, `Throttled`, `WaitedSec`, `LatencyMs`, `MaxLimitPct`, `Warnings`, `SafeCallsPerMinute`, `RefusedAtCallsPerMinute`; `Hour` rows `Connector`, `HourUtc`, `Calls`, `Throttled`; `Minute` rows `Connector`, `MinuteUtc`, `Calls`, `Throttled`; `Event` rows `MinuteUtc`, `Connector`, `Feed`, `Refusals`, `CallsMinuteBefore`, `ToldWaitSec`, `ThrottleScope` (newest first). Times are UTC text, `yyyy-MM-ddTHH:mm:ssZ`. Without it the tab says "not available with this store provider". The console holds no SQL (`tests\Test-StoreProvider.ps1`, C5, checks that), so this is the only thing a second provider adds for the Throttling tab; a provider that records no HTTP calls at all adds nothing.

The tests are `tests\Test-Store.ps1` (the SQLite provider, including an upgrade from an old store), `tests\Test-StoreProvider.ps1` (the contract, and a provider without the optional names) and `tests\Test-Console.ps1` (a console on a copy of the SQLite provider with the optional names removed).

## Actions and what they change

Everything in this table is written to the same store. Nothing is written to a collector or to the tenant; the config file is written only by the Configuration page (above), for the keys listed there. **Every change made from the console is also written as one line to the console's output and to today's log** (`INFO console <what> key=value ...`; names and facts, never a secret value), so the Log page shows who changed what.

| Action | Where | What changes |
|---|---|---|
| Enable / Disable | Freshness | `Feed.Enabled`. A disabled feed is skipped by every pass (unless it is run on request). |
| Cadence | Freshness | `Feed.CadenceOverride`. Empty box = use the collector's own `cadenceMinutes`. |
| Run now / Cancel run request | Freshness | `Meta` row `RunRequest:<feed>` = UTC time, or its deletion. See below. |
| Requeue failed / parked | Freshness, Items | Present visit items of the feed with that status become `Queued`, attempts 0, due now. The error text stays until the next try. |
| Resync (API only, no button yet: `POST /api/feeds/<name>/resync`) | API | Delta feed: deletes `Meta` row `State:<feed>`, so the next run is a full (baseline) load. The data collected so far stays visible until that load is complete. Use it when the collected data is suspected to be wrong. |
| Settings (feed details) | Freshness | `Meta` row `Setting:<feed>` = a JSON object laid over the feed's settings from the config. |
| Enable switch, Add | Setup | `PropertySetup.Enabled`; a new row with `SetupName = 'console'` (the CSV import never deletes those rows). |
| Not now, Never, Ask again (a key) | Setup | A `PropertySetup` row with `SetupName` `console-later` or `console-never` and `Enabled = 0` (not a column); Ask again deletes it. |
| What an attribute means | Setup | A row of `Setup_AttributeMeaning` (who, when); "the organisational unit" also sets `UserEntityAttribute` in `Setup_EntitySetting`. |
| Exclude / include a host, host note | Hosts | The `Host` row: `Enabled`, `Note`, `ChangedUtc`, `ChangedBy` (`console on <machine>`). A host that has not run yet is created. |
| Refresh this pack's kept results | Pipeline, By report | Starts `Install-MggReport.ps1 -Report <pack> -RefreshKept` as a child process (one at a time). The kept tables of that pack are rebuilt. |
| Start pass, Start loop | Scheduler | Starts `Invoke-Mgg.ps1` with the console's config as a detached process. |
| Stop | Scheduler | `Meta` row `StopRequest` = UTC time. |

Setup changes show in `Spo_SitePropertyBag_Wide` at the end of the next pass.

### Run requests

"Run now" does not run anything by itself, because the console never collects. It writes `RunRequest:<feed>`. At the start of
every pass the runner reads these rows and treats those feeds as if they had been named with `-Feed` (run now, due or not, a
disabled feed too), but the other feeds that are due run as well. The row is deleted once the feed has been attempted. A pass
started with `-Feed` ignores the rows and leaves them.

- A runner in **loop mode** picks the request up at the start of its next pass, so within its poll interval (default 60 s) or
  after the pass it is busy with.
- With **no runner active** nothing happens until one starts: use Start pass (which then runs the requested feed and everything
  else that is due). The console says so when you request.

### Settings of a collector

A collector gets `$Context.settings`: the config's `collectors.<name>`, with the console's object laid over it key by key (a
key in the console object replaces the same key of the config; keys only in the config stay). The feed details show the three
views: Config file, Console, Effective. The editor changes the console object only; saving replaces it as a whole, and "Clear
console settings" removes it. For a header-only collector there is a field for `uri`, with the collector's own address as the
placeholder; the address must start with `/` or be an `https` address on the connector's own host (the connector's base host
in the HTTP module's table). Other keys go in the JSON box (for example `folderTypes` of the Exchange folder permission
collector). At most 16 KB.

Settings count from the next run of the feed. A property that was not collected before shows up as a new column of the landing
table on the next load.

Two settings are read by the runner itself, for every collector: `budgetMinutes` (a whole number of minutes, 0 = no limit) is
the time a visit feed may work in one pass; it wins over the top-level `visitBudgetMinutes` of the config and is overridden
by `-BudgetMinutes` on the command line. After the budget the feed ends for this pass, the load is `Complete` (log line
`ended=budget`), and the next pass takes the items that are left.

Setting values whose name suggests a secret (`password`, `secret`, `token`, ...) are shown as `[hidden]`. Do not keep secrets
in settings.

### Starting and stopping the scheduler

- **Start pass** runs one pass and ends, like `Invoke-Mgg.ps1`.
- **Start loop** runs `Invoke-Mgg.ps1 -Loop`: pass after pass, waiting `runner.pollSeconds` between them. It is a normal
  process started by the console; it is not a service. **It ends when the computer restarts or the user logs off, and it is
  not started again by itself.** To make collection permanent, an administrator creates a scheduled task that runs
  `pwsh -NoProfile -File <path>\src\Invoke-Mgg.ps1 -ConfigPath <path>\config\mgg.json` at start-up (or `-Loop` once at
  start-up), under the account that has the certificate. The console does not create scheduled tasks or services.
- **Stop** writes `StopRequest`. The runner looks for it between visit items and between feeds, never in the middle of an
  item. It then ends the pass normally: loads are closed with their right status, the lock is released, the log gets
  `stop reason=requested`, and the key is deleted. A `StopRequest` that was already there when a runner starts is older than
  that runner, so it is deleted and not obeyed.
- Only one runner can run: the console refuses to start another while `<database>.lock` is held (409).
- At start the runner records itself in `Meta` key `Runner` (pid, mode, start time) and clears it when it ends. If the record
  is there, the lock is free and no process with that pid exists, the runner died; the bar says "Stopped unexpectedly".
  Starting a new one clears the record.

## Security model

- The console listens on `127.0.0.1` (and `localhost`) only, on one port. It also answers only to peers that are loopback
  addresses and refuses any `Host` header other than `127.0.0.1:<port>` or `localhost:<port>`, and any request with another
  `Origin`.
- Every request that changes anything is a `POST` and must carry the header `X-Mgg-Token`. The token is random, made when the
  console starts and written into the page it serves. Without it, or with a wrong one: 403. A `GET` never changes anything.
  The page is served with a content security policy that allows only its own script and style and connections to itself.
- The console never returns the `auth` block of the config or a secret value. Application ids, the tenant id and thumbprints appear only masked to their last four characters (`Get-Masked` in `src\Start-MggConsole.ps1`), never in full; every response, log line and error text is also searched (`Hide-Secrets`) and the values of the `auth` blocks, sealed text and any run of 40 hexadecimal characters are replaced by `[hidden]`.
- It writes: the store (feed switches, cadences, set-up rows, run and stop requests), its own log, the Set-up state file, and the config file itself, but only when the operator confirms a change in Configuration or finishes Set up (validated and backed up first); it never edits a collector. It does not call the tenant or load anything from the internet on its own, with two exceptions that the operator starts with a button on the Set up page: the one sign-in test (step 5: a token and one small GET per API, through the engine's HTTP module) and the restore of the SQLite driver (step 1: five packages from api.nuget.org, after a confirmation).
- **It can change the engine's sign-in and store settings** (Configuration). Each such change is a `POST` with the token, is checked on the server (the certificate must exist here with a private key, the provider file must exist, ids must be GUIDs, numbers must be in range), needs an explicit confirmation, is backed up, and is logged with the identifiers masked. The list of keys is fixed in the code. **The risk that remains:** anyone who can reach the loopback port and read the page (it holds the token) can repoint the engine to another application registration, certificate or store provider module, and can seal a value of their choosing; the next runner start will then use it. That is the same reach as starting and stopping the runner, but with a longer effect. There are no accounts or roles; the backups let you see and undo what was changed.

**On a shared server this means:** anyone who is logged on to the same host can open `http://127.0.0.1:<port>/` in a browser
on that host, read the page (which contains the token) and use every action, including starting and stopping the runner.
Loopback keeps other computers out; it does not separate users on the same computer. There are no user names or roles. Run it
on a host where everyone who can log on may do this, or stop it when you are done.

## What it deliberately cannot do

- Call the tenant (except the one sign-in test of Set up), or collect anything itself. It only asks the runner to.
- Edit collectors, or edit the config file beyond the listed keys (Configuration) and what Set up writes (step 8, above). Feed settings go to the database; every other change to the config file or to a collector is made on
  disk as before.
- Create scheduled tasks or services, or restart a runner that died. It shows that, and you start one.
- Delete data, drop tables or edit landing tables. Requeue only resets visit item state; resync only forgets the state of a delta feed.

