# Troubleshooting

For the person installing or running MGG. Each entry gives the symptom, the cause and what to do. Message texts are quoted as the code writes them, so a search for the message lands here. Where an entry says "tried on the demo", it was run on a demo store built with `tools\New-MggDemoStore.ps1`; the output shown is what happened.

Where to look first:

- The runner prints one line per event and writes the same lines to `logs\mgg-<yyyyMMdd>.log` (UTC date). A line is `<utc> <LEVEL> <event> key=value ...`.
- The console's **Pipeline** page shows, per feed, where the data stops on its way to Grafana (`console.md`, "Pipeline").
- `pwsh -NoProfile -File .\src\Invoke-Mgg.ps1 -List` shows every feed, its age and its last load error. It reads the store and collects nothing.

Exit codes of `src\Invoke-Mgg.ps1`: 0 clean; 1 a feed failed; 2 configuration or driver; 3 already running; 4 this host is not in `hosts.allowed`; 5 `-Feed` asked on an excluded host; 6 demo store.

## Install

### A script will not run after a browser download

Symptom: PowerShell refuses to run a `.ps1` file from an unpacked zip and says the file is not digitally signed. The wording comes from PowerShell, not from MGG.

Cause: files from a browser download carry a "from the Internet" mark. With the default policy on Windows (RemoteSigned), PowerShell does not run an unsigned script that carries it.

What to do: unblock the whole folder once, as the README describes (`Get-ChildItem -Recurse -File | Unblock-File` (run inside the unpacked folder)), or tick Unblock in the zip's Properties before unpacking. Do not change the execution policy; it is not needed. Files from `git clone` normally carry no mark.

### PowerShell 7 is missing, or only a portable copy is installed

Symptom: `pwsh` is not recognised as a command, or a command was started with `powershell.exe` (Windows PowerShell 5.1) by mistake. MGG needs PowerShell 7.4 or later, and the runner, the console and the report installer have no version check of their own.

Tried on the demo with `powershell.exe`: `Invoke-Mgg.ps1 -List` exited 2 with a message that points at the wrong thing:

```
ERROR stop exit=2 reason="config file is not valid JSON: A parameter cannot be found that matches parameter name 'AsHashtable'."
```

`Start-MggConsole.ps1` printed `config file is not valid JSON: A parameter cannot be found that matches parameter name 'AsHashtable'.` (exit 2) and `Install-MggReport.ps1` logged the same text. The config is fine; the parameter `-AsHashtable` of `ConvertFrom-Json` is not in Windows PowerShell 5.1. If this text appears, check which shell was started.

In Set up, step 1 shows: `The engine needs PowerShell 7.4 or later. Install it, then start the console with pwsh.`

What to do: install PowerShell 7.4 or later and start every command with `pwsh`. A portable copy works if it is started by its full path: the console starts the runner and the report installer with the same executable it runs in (`Start-MggConsole.ps1` uses `(Get-Process -Id $PID).Path`), so no installed `pwsh` on the path is needed for those. Commands you type yourself still need the path or `pwsh` on the path.

### The SQLite driver is missing

Symptom, from any command that opens a store (`Invoke-Mgg.ps1`, `Start-MggConsole.ps1`, `Install-MggReport.ps1`):

```
SQLite driver not found: run tools\Restore-Dependencies.ps1
```

Tried on the demo, with `lib\sqlite` renamed in the worktree: `Invoke-Mgg.ps1 -List` printed the product line, then `ERROR stop exit=2 reason="SQLite driver not found: run tools\Restore-Dependencies.ps1"`. The console printed the same text and exited with 2. `Install-MggReport.ps1` logged `ERROR report report=home exit=2 error="SQLite driver not found: ..."`. `tools\Invoke-MggTests.ps1` printed `The SQLite driver is missing (<path>\lib\sqlite): run tools\Restore-Dependencies.ps1 first.` and `No suite was run.`, exit 2. `tools\New-MggDemoStore.ps1` writes `SQLite driver not found in <path> (run tools\Restore-Dependencies.ps1)`.

What to do: run `pwsh -NoProfile -File .\tools\Restore-Dependencies.ps1`, or copy `lib\sqlite` from another installation. `lib\` is not in git, so a fresh clone or a new worktree never has it.

### The driver restore fails, or a hash does not match

The restore downloads five pinned packages and compares the SHA-512 of each with `tools\dependency-hashes.json` before it extracts anything. It stops, and writes nothing to `lib\sqlite`, with one of:

- `SHA-512 of <package> <version> does not match <hash file> (expected ..., got ...). Nothing was extracted.` The download is not the pinned package: a proxy that rewrites content, a damaged download, or an altered hash file. Run it again from another network. Do not edit the hash file to make it pass.
- `no SHA-512 recorded for <package> <version> in <hash file>: refusing to use it (record with -RecordHashes and check the value). Nothing was extracted.` The hash file has no value for that package. The README explains `-RecordHashes`; compare the recorded values with the package pages on nuget.org before using them.
- `hash file missing: <path> (nothing was downloaded). Record it with -RecordHashes.`
- `-Source must be an https address or an existing folder: <value>`

Success ends with `restored to <path>`; if the driver is already there, `lib\sqlite already restored (use -Force to repeat).`

### There is no route to nuget.org

Symptom: the restore fails inside the download step, with PowerShell's own network error (the text depends on the proxy or firewall).

What to do: either copy `lib\sqlite` from a machine that has it, or build an offline mirror: put the five files `microsoft.data.sqlite.core.8.0.11.nupkg`, `sqlitepclraw.core.2.1.10.nupkg`, `sqlitepclraw.provider.e_sqlite3.2.1.10.nupkg`, `sqlitepclraw.bundle_e_sqlite3.2.1.10.nupkg` and `sqlitepclraw.lib.e_sqlite3.2.1.10.nupkg` in one folder and run the restore with `-Source <folder>`. The hash check applies to a folder in the same way.

## Demo

### The console says "Demo store" and refuses to collect

Symptom: a bar on every page, "Demo store: invented data. Collecting is switched off.", with Start pass, Start loop and Run now disabled. This is intended.

Tried on the demo: the runner refuses with exit 6:

```
ERROR stop exit=6 reason="this is a demo store (demo mode from: both): it holds invented data and nothing is collected into it. Only -List works with a demo store."
```

A request that starts collection, sent to the console's API with a valid token, answers 409:

```
This is a demo store (invented data): starting a runner is switched off. Collecting is not possible with a demo config; point a config at a real tenant to collect.
```

Demo mode comes from `"demo": true` in the config, from a marker inside the store, or both (`config`, `store`, `both`). A hand-made config that points at a demo store, with `"demo": false`, is still refused; tried: `demo mode from: store`. The marker cannot be removed by any tool, and a copy of a demo store is a demo store.

What to do to move to a real store: do not reuse the demo config or the demo file. Start the console with no config (or copy `config\mgg.example.json` to `config\mgg.json`) and point `database` at a new file; the runner creates it. Set up (nine steps in the console) does this for you. See `demo-store.md`.

### One feed shows Failed with a 403

Symptom: on the demo store, `graph-licenses` is Failed, with the error `The connector answered 403: the application lacks the permission this feed needs`. It is planted, so that the failing-feed pages have something to show. It is not a real failure. The demo also parks a few visit items on purpose (`gave up after 3 attempts`).

### The demo builder refuses

- `<path> exists; use -Force to overwrite it, or another -WriteConfig path` (exit 2). Tried on the demo. The check runs before anything is built.
- `-Scale below 0.5 is too small for the faults the Groups area plants ...` (exit 2).

## Console

### The port is in use

Symptom, tried on the demo with a console already running on port 8798:

```
cannot listen on 127.0.0.1:8798: Exception calling "Start" with "0" argument(s): "Failed to listen on prefix 'http://localhost:8798/' because it conflicts with an existing registration on the machine."
```

Exit code 2. Cause: another process, often an earlier console, holds the port. What to do: pick another port with `-Port <n>`, or stop the other console. A value outside 1 to 65535 is refused by the parameter check before anything starts (`The 70000 argument is greater than the maximum allowed range of 65535.`).

### The page opens but actions are refused

Cause and message, by status:

- 403 `The request has no valid X-Mgg-Token header. Reload the page.` The token is made when the console starts and is written into the page. A page left open across a console restart holds an old token. Reload it.
- 403 `The Host header must be 127.0.0.1:<port> or localhost:<port>.` The address in the browser is something else, for example the machine's name. The console answers only on loopback. Tried on the demo.
- 403 `Requests from another origin are refused.` Tried on the demo.
- 403 `This console answers only to the machine it runs on.`
- 409 `Nothing is set up yet. Open Set up and follow the steps first.` There is no usable config. Every route except Set up answers 409 until step 8 has written the config.
- 409 `A runner is already running (pid <n>, <mode> mode). Wait for it, or stop it first.`
- 409 `This host (<name>) is excluded from data collection, so a run is refused here. Include it on the Hosts page first.`
- 409 `This host (<name>) is not in hosts.allowed, so a runner cannot be started here.`
- 409 about the demo store, above.
- 503 `The database is busy. Try again in a moment.` A writer holds the store; try again.

### The runner stopped and left its lock file

Symptom: after a hard stop (the window closed, the machine restarted, the process killed) there is a `<database>.lock` file next to the store, and the console's bar says "Stopped unexpectedly".

What the code does: the lock is not the file. `Lock-MggStore` opens `<database>.lock` with `FileShare.None` and holds the open handle for the whole run. When the process dies the system closes the handle; the empty file stays and means nothing. A runner refuses to start only while another process holds the handle, and then it prints, exit 3:

```
WARN stop exit=3 reason="already running (lock <database>.lock is held)"
```

Tried: with the file held open by another process, a second runner printed exactly that and exited 3. After the holder ended, with the empty file still there, a runner started normally. There is no need to delete the file. The console itself creates no lock file; it only looks whether the runner's lock is held (`Test-MggStoreLocked`), without creating anything.

"Stopped unexpectedly" comes from the record `Runner` in the store: the record is there, the lock is free, and no process with that pid exists. Starting a new runner clears it (`console.md`, "Starting and stopping the scheduler").

If the exit 3 line appears and no runner is running: another console or scheduled task may have started one. Check the Scheduler block of the console, and the task list for `pwsh`.

## Collection

### 401 or 403 from Microsoft Graph or SharePoint

A call that is refused for permission shows in the load error as `<connector> 403 GET <address without query>: access denied <start of the answer>`. The engine repeats an access-denied call once; it does not walk the full retry ladder. On a visit feed, three items in a row that are denied stop the feed for the pass:

```
ERROR feed name=<feed> action=stopped reason="access denied on 3 items in a row: check the permissions of the app" error=...
```

The feed ends `Partial` and the exit code is 1.

Cause: the application permission is missing, or an administrator has not granted consent, or consent is still spreading (a few minutes). For SharePoint, `Sites.FullControl.All` is what site-level feeds need; see `security-assessment.md`, section 9.

What to do: find the feed's permission in the table of collectors in the README, or in `security-assessment.md`, section 2 (it is generated from the collector headers). The console's Set up step 4 lists the exact permissions for the packs chosen. Add the permission, click "Grant admin consent" under API permissions, and run the feed again with `-Feed <name>`.

The Set up sign-in test (step 5) and the same words describe the cases:

- `The service gave a token but refused the read (access denied).` Permission not on the application, or consent not granted.
- `The service does not know this certificate for the application.` The `.cer` is not uploaded, or a different one is.
- `The service does not know this application id in this tenant.`
- `The service does not know this tenant.`
- `The service says the signed request is outside its valid time.` The machine's clock is wrong, or the certificate expired.
- `The certificate cannot be used on this machine.`
- `The service answered that the address does not exist.` For SharePoint, the tenant name (the part before `.sharepoint.com`) is probably wrong.

A failed token request in a run reads `token request for connector <name> failed: <message> <start of the answer>`; the Microsoft error code (`AADSTS...`) is in it.

The sign-in activity feeds need Entra ID P1 or P2. Without it the service is expected to refuse the call and the feed to fail; this has not been verified on a tenant.

### Throttling, 429 and waiting

Symptom: `WARN throttle feed=<name> connector=<c> waitSeconds=<n>` in the log, loads taking long, or the Throttling tab showing a share of time waiting.

What it is: the service asked the engine to wait (429, or 503 with `Retry-After`). The engine always waits the full time asked. If the wait is longer than `maxThrottleWaitSeconds` for the pace in use, or the repeats are used up, the call ends with `throttled, retry after <n> s`, or, when the connector is still cooling, `connector <name> is cooling (<n> s left)`. What follows depends on the feed:

- Sweep and delta feeds: the load ends Failed and the next pass tries again from the start (a delta feed from the old link).
- Visit feeds: the item is tried again later without using an attempt; when the wait is longer than the limit the feed ends for this pass (`ended=throttled`).
- A feed whose connector is cooling for longer than the limit is skipped for this pass: `WARN throttle feed=<name> connector=<c> ... action=skipped`.

What to do: nothing, in most cases; the feed resumes. If refusals are frequent, use the `gentle` profile or adaptive pacing for that connector (`throttling.md`, section 4) and read the Throttling tab (`Share refused`, `Headroom`).

### A feed does not finish within its budget

Symptom: a visit feed ends a pass with `ended=budget` in its `INFO load` line, and the next pass continues. This is by design. `visitBudgetMinutes`, `collectors.<name>.budgetMinutes` or `-BudgetMinutes` limit how long one visit feed works in a pass; each item's state is saved with its rows, so the next pass takes the items that are left. The load is Complete or Partial depending on its items. A first run on a large tenant may need many passes.

A sweep or delta feed has no time budget; if one never completes, look for the failed load's error in `-List` or the Pipeline page.

### A second runner exits

Symptom: `WARN stop exit=3 reason="already running (lock <database>.lock is held)"`. Only one runner can work on a SQLite file. Wait for the first, or stop it from the console (Stop). A task scheduled to run more often than a pass takes will hit this; the second one exits harmlessly.

Other refusals to start:

- `this host (<name>) is not in hosts.allowed: the runner does not start here` (exit 4)
- `this host (<name>) is excluded from data collection: -Feed is refused (include it in the console, Hosts)` (exit 5)
- `config file not found: <path> (copy config\mgg.example.json)` (exit 2). Tried on the demo with a wrong `-ConfigPath`.
- `config file is not valid JSON: <message>` (exit 2)

### The Exchange module is missing

Symptom: an Exchange feed (`exo-*`) fails with `Connect-MggExo: the ExchangeOnlineManagement module is not installed`. The engine never downloads the module. Install `ExchangeOnlineManagement` on the host, for the account that runs the engine. Related messages: `Connect-MggExo: config auth.clientId is missing`, `Connect-MggExo: config needs exo.organization or tenantName`, `Connect-MggExo: auth needs thumbprint or pfxPath`, and `Connect-MggExo: Exchange Online app-only sign-in needs a certificate; a client secret cannot be used for it`.

### The certificate is not found, or its private key cannot be read

Symptom, tried with a thumbprint that is not on the machine:

```
ERROR load feed=graph-users load=1 status=Failed rows=0 seconds=0 outcome=Error error="Certificate 0000000000000000000000000000000000000000 with private key not found in LocalMachine\My or CurrentUser\My (at Get-MggCertificate, ...)"
```

The engine looks in `LocalMachine\My` and `CurrentUser\My` of the account that runs it, and only accepts a certificate that has a private key. A scheduled task that runs under a service account does not see the `CurrentUser` store of the person who created the certificate. Other texts:

- `the certificate has no RSA private key`
- `PFX file not found: <path>`, `PFX file <path> could not be opened: ...`, `PFX file <path> holds no private key`, `environment variable <name> (auth.pfxPasswordEnv) is not set`
- For a sealed value: `Certificate <thumbprint> was not found in LocalMachine\My or CurrentUser\My`, `Certificate <thumbprint> is installed but has no private key on this machine`.

What to do: put the certificate, with its private key, in the store of the account that runs the engine (a certificate in `LocalMachine\My` needs an elevated prompt to create), and give that account, and no one else apart from administrators, read access to the key. The console's Configuration page, Sign-in section, checks the certificate locally (store, private key, validity, days left; WARN under 30 days) as the account that runs the console, so run the console as the same account. A key that exists but that the run account may not read fails when the engine signs, with Windows' own message; that text is not in the MGG code and has not been tried here.

## Reports

### A view says "not collected" or a page says "No data"

Cause: the feed that fills it has not completed a load, or is not enabled, or the pack was installed before the feeds ran. Reports do not hide this; they say what is missing:

- `Needs a second complete load of the feeds` (change pages need two loads).
- `No retention rows yet: fill RetentionPolicy to describe the retention in force`.
- `No owners read yet (graph-group-owners)`.
- `Mailboxes are not collected (the Exchange mailbox feed, exo-mailboxes, has landed no mailboxes): every disabled account is "check first" ...`.
- The Look-up pages start empty on purpose: type a name in the box.
- "No data" in a panel that should have rows can also be the Grafana data source error described under Grafana, `unable to open database file (14)`.

Which feed feeds which view: the table in `status.md` ("Feeds it reads" per pack), the `Mgg_PackFreshness` view (one row per pack and feed, with State `Fresh`, `Late`, `Failing`, `Never`, `Off` or `No feed`), and the console's Pipeline page, tab By report. A warning for a view that cannot be read yet reads `WARN report report=<pack> view=<view> result="not readable yet" reason="... no such table: <table>"`; run the feed and the view works, with no need to install the pack again.

### Kept tables are stale

Symptom: a pack's numbers lag behind the feeds; the Pipeline page shows `Kept results stale`; `Mgg_KeptResult.Stale = 1`.

Cause: a kept result is a table rebuilt after the feeds of a pass. It goes stale when a feed that writes one of its landing tables finished a load, or a setup table was imported, after the last build. Changes made without a load (an edited row inside the store, the dimension rules) do not make it stale. A failed build keeps the old rows, logs the error, and is not tried again for 15 minutes. `runner.keptResults` set to false turns the refresh off.

What to do: refresh by hand, which rebuilds the kept tables without installing again:

```
pwsh -NoProfile -File .\src\Install-MggReport.ps1 -Report groups -RefreshKept
```

Tried on the demo: one `INFO kept report=groups table=<name> rows=<n> seconds=<s> result=built` line per table, about five seconds for the groups pack. Without `-Report`, it stops with `give -Report <name> or -File <path> (one of them), or -List`; `-RefreshKept` on a pack that keeps nothing, such as `home`, stops with `no kept results are recorded for report 'home' (install it first; it needs a kept.txt)`, exit 2; a pack name that does not exist gives `report file not found: <path>`, exit 2.

### Two pages show different numbers

Check, in this order:

1. Each page's "Data as of" card. It shows the end of the oldest last complete load among the feeds the page needs, or `not loaded yet` when one of them has none.
2. The feed list of each page (the Requirements table in `grafana-<pack>.md`). Two pages may read different feeds.
3. Whether the page reads a kept result that is stale (above).
4. Whether one page counts members only and the other everyone (for example guests), or direct members and the other nested ones. The pack's page in `docs\grafana-<pack>.md` says what is counted.

## Grafana

### The Grafana executable is blocked

On a hardened Windows host, endpoint protection (for example attack-surface-reduction rules against executables that are new or not widely used) may refuse to run the executable from a freshly released zip with "Access is denied". Use the signed installer, or a release that has been out for a while, or ask the host's administrator. Do not switch the protection off (`grafana\README.md`, step 1).

### Panels show "No data" or `unable to open database file (14)`

Cause: the plugin cannot create temporary files, so any heavier query fails on a read-only store. The data source needs the path option `_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)` and the path prefix `file:`. Provisioned from `grafana\provisioning\datasources\mgg.yaml`, it is already there. If the data source was created by hand, add them (`grafana\README.md`, "The one setting that matters").

### The data source path does not work on Windows

Use forward slashes: `path: C:/mgg/store/mgg.db`, in the provisioning file or the data source. In `provisioning\datasources\mgg.yaml`, replace `${MGG_STORE_PATH}` with the literal path. For Grafana running as a Windows service, an environment variable is not confirmed to work (Grafana's documentation does not say how the service gets its variables); use the literal path. The account Grafana runs as must be able to read the store file.

### The panels are empty because the plugin is not there

Symptom: the data source cannot be used, or dashboards open with no data on any page. The data source type is `frser-sqlite-datasource` (version 4.1 or later), and it must be installed and Grafana restarted: `grafana cli plugins install frser-sqlite-datasource` (`grafana\README.md`, step 2). The repository does not document Grafana's setting for loading plugins that are not signed; if the plugin is refused for that reason, read Grafana's documentation for it.

### The dashboards do not appear after provisioning

The dashboards file `grafana\provisioning\dashboards\mgg.yaml` ships with the Linux path `/etc/grafana/provisioning/dashboards/files`. On Windows, write the real path with forward slashes, for example `path: C:/mgg/grafana/provisioning/dashboards/files`, after running `tools\Export-MggDashboardsForProvisioning.ps1` (the files are generated into that folder), then restart Grafana (`grafana\README.md`, steps 4 to 7). `tools\Test-MggDashboardQueries.ps1` runs every panel query against a temporary data source and says which fail.

## Tests

How long: the whole suite takes about 30 minutes (64 suites in `tests\`), all offline.

```
pwsh -NoProfile -File .\tools\Invoke-MggTests.ps1
```

A clean result: one line per suite (`passed   Test-Footer.ps1   5.5 s`), then the summary with `Failed 0`, `SKIPPED 0` and `Result: OK`, exit 0. Inside a suite, each check prints `PASS <name>` or `FAIL <name>`, and the last line reads `<Suite>: <n> passed, <n> failed`. A suite that prints `SKIPPED` exits 0 but is not clean: the runner then ends with `Result: NOT CLEAN, suites were skipped (use -AllowSkip to accept that).` and exit 1. The usual reason is the missing driver. `NOTE ... skipped` inside a suite (one check, with a stated platform reason) is fine.

A failing suite shows `FAILED` and up to eight of its `FAIL` lines. Run that suite alone, for example `pwsh -NoProfile -File .\tests\Test-Store.ps1`, to see all its output.

A suite that fails only when others run at the same time: the runner runs suites one after another, so this happens when suites are started in parallel by hand. The suites that were read use their own temporary folders and file names. The console suite picks a free port by opening a listener on port 0, reading the port and closing it again; another process can take that port in between. That is a possible cause, not a confirmed one. Run the failing suite alone and, if it passes, run suites one at a time.

### Grafana panels say "database is locked (261)"

Cause: the data source opens the store strictly read-only (`mode=ro`). The store is in WAL mode while a runner or the console writes it, and a strictly read-only connection cannot create the `-shm` file or run the WAL recovery (SQLite: SQLITE_BUSY_RECOVERY); with many panels at once they all fail. Fix: use the path options `_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)` (no `mode=ro`), and give the account Grafana runs as write access to the store's folder. The engine leaves the store as one self-contained file at the end of a pass, an install, a demo build and the console's exit. Details: `grafana\README.md`; proof with the engine's own driver: `tests\Test-StoreReaders.ps1`; whether the Go driver of the plugin behaves the same is for a real Grafana to confirm.

Measured on a Grafana 13.4.0 (plugin 4.1.3, SQLite 3.54.1; 74 dashboards, 915 panel queries per pass): `mode=ro` without a busy timeout gave 45 to 62 of these errors per pass on an idle store, under a live reinstall loop and after a killed writer; `query_only(1)` with `busy_timeout(10000)` and no `mode=ro` gave none. The Grafana service account needs write access to the store's folder even for reading (the first query creates an empty `-wal` and a `-shm` file there; this also happens with `mode=ro`). If panels are slow or cancelled while a pass runs, do not auto-refresh dashboards faster than once a minute (at 10 s, queries took up to 21 s and each refresh cancelled its own unfinished ones).
### A Grafana panel says "VIEWs and/or subqueries nested too deep"

Cause: the panel's statement reaches 1000 cursors while SQLite expands its views and CTEs (every reference to a view or CTE is expanded again; the SQLite 3.54.x bundled in the plugin frser-sqlite-datasource 4.1.3 checks this, 3.46.1, 3.49.1 and 3.55.0 do not). It is not the depth of the views. Fix: a heavy view that the panel names, or names several times, is made a kept table (`reports\<pack>\kept.txt`) and the install refreshes it (`Install-MggReport.ps1 -Report <pack> -RefreshKept`). `tools\Get-MggPanelCursors.ps1 -Database <store>` prints the cursors of every panel and view; `tools\Test-MggDashboardQueries.ps1 -Local` fails a panel over the budget of 320. Details: `docs\dashboard-writing.md`.