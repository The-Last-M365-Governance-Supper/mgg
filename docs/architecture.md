# Architecture

Moises Governance Grid (MGG), function prefix `Mgg`. PowerShell 7.4+, one process, read-only.
The detailed contract of each part is in `DESIGN.md`; this page is the map and the rules.

## 1. What it is

- `src\Invoke-Mgg.ps1` (the runner) reads `collectors\*.ps1`, calls Microsoft 365 APIs with GET, and lands the answers in a store.
- The store is SQLite (`lib\sqlite`, `Microsoft.Data.Sqlite`) unless `store.provider` in the config names another module.
- Report packs (`reports\<pack>\`) are views over the landed tables plus Grafana dashboards (`grafana\*.json`).
- `src\Start-MggConsole.ps1` is a loopback web page over the same store: health, run requests, first-start Set up.
- Cost: nothing but the SQLite driver download. Another store plugs in at the provider seam (section 4).

## 2. Rules

| Rule | Where it is enforced |
|---|---|
| **Dump data first.** A collector writes what the API returned. No filtering, joining or name resolution; what matters to a site is rows in a setup table. | `docs\writing-a-collector.md`; `tests\Test-Collectors.ps1` |
| **One codebase for every tenant size.** No small-tenant variant, no feature stripped for scale. Scale is handled by visit items, time budgets (`visitBudgetMinutes`), join-key indexes and kept results. | `DESIGN.md` 3, 4, 8 |
| **REST, not modules.** `Invoke-WebRequest` with an app-only token; no Graph, PnP or Az module. The one exception is Exchange (connector `exo`), its collectors call the cmdlets of the `ExchangeOnlineManagement` module, which the administrator installs and the engine never downloads. `Assert-MggExoReadOnly` (`Mgg.Exo.psm1`) refuses a collector that calls anything but `Get-*`, `*-Mgg*`, its own functions or a short utility list; the real guard is the app's view-only Exchange role. | `src\lib\Mgg.Http.psm1`, `src\lib\Mgg.Exo.psm1` |
| **Read-only.** `Invoke-MggApi` refuses any method but GET before a token is requested, unless the caller passes `-ReadPost`. Two collectors do: `graph-room-schedule` (`POST /users/{room}/calendar/getSchedule`) and `powerbi-scan` (`POST /admin/workspaces/getInfo`); `tests\Test-Collectors.ps1` G2 and `tests\Test-SecurityClaims.ps1` W1 and W3 pin that. | `Mgg.Http.psm1` (`read-only: ... is refused`); `docs\security-assessment.md` |
| **Data mapping, not entity logic.** Packs map fields to columns and name a person, group or site as the API does. Rules a customer chooses (which groups, which departments) are setup tables and `config\dimension-rules.json`, not code. | `docs\setup-tables.md`, `docs\dimension-rules.md` |
| **Secrets sealed.** A secret in the config is `mggseal:v1:...`. `Resolve-MggSecretSetting` refuses plain text unless `allowPlainSecrets` is true (default false, tests only); the console's Secrets section reports a plain one as FAIL. | `src\lib\Mgg.Seal.psm1` |
| **No tenant values in the repo.** Examples use `contoso`; `/config/*.json` (except the two `*.example.json`), `/store/`, `/logs/`, `*.db` are git-ignored. | `.gitignore` |
| **No SQL outside the provider.** | `tests\Test-StoreProvider.ps1` C5 |

## 3. Data path

The console's Pipeline page shows one line per feed in these four stages. Each stage is a real object:

| Stage | Object | Healthy when |
|---|---|---|
| Worker | a collector file `collectors\<feed>.ps1`, registered as a row of `Feed` | newest `Complete` row in `Load` is younger than 2 x cadence (`Feed_Freshness.IsStale`) |
| Host | the machine whose runner ran it: `Load.Host`, row in `Host` | runner alive, host `Enabled = 1` |
| Table | landing tables of the feed (`FeedTable`) and their `<Table>_Current` views | newest complete load has rows and a current view |
| Grafana | views in `reports\*\views.sql` that read the table, kept results, dashboards | pack installed, kept results not stale (`Mgg_KeptResult.Stale`) |

One pass of the runner (`Invoke-Mgg.ps1`, DESIGN 8):

1. Take the lock `<database>.lock` (held: exit 3). Open the store, register every collector (`Register-MggFeed`), build missing join-key indexes, import `setups\*.csv` and `setup-tables\*.csv`.
2. Per enabled feed: `Start-MggLoad`, run the collector, rows go through `Write-MggRows` (every 500 rows for sweep and delta; per item in one transaction for visit), `Complete-MggLoad`, `Update-MggCurrentView`.
3. After the feeds: pivots, dimension views, `Update-MggKeptResults`, daily `Remove-MggOldLoads` (`runner.keepDays`, 30) and HTTP-record purge (`runner.httpKeepDays`).
4. Optional publish hook (`publish` config, `publishers\csv.psm1` is the reference).

Runner exit codes: 0 clean, 1 a feed failed, 2 configuration or driver, 3 already running, 4 host not in `hosts.allowed`, 5 `-Feed` asked on an excluded host, 6 demo mode (`"demo": true` in the config, or the demo marker in the store; only `-List` runs), 7 PowerShell older than the minimum (every entry script and tool says so before anything else; the portable zip of PowerShell 7 needs no administrator rights), 8 the demo state of the store could not be determined (unreadable store, driver or marker; nothing is collected).

## 4. The store

Tables of `src\sql\schema.sql` (engine schema version in `src\sql\schema.version`, recorded in `Meta.SchemaVersion`; see `docs\upgrade-and-uninstall.md`):

| Table / view | Holds |
|---|---|
| `Meta` | key/value: `State:<feed>` (delta link), `RunRequest:<feed>`, `Setting:<feed>`, `StopRequest`, `Runner`, `Pace:<connector>`, `SetupTableUtc:<Name>`, `LandingPlaceholder:<table>` |
| `Feed` | one row per collector: `Shape`, `Connector`, `CadenceMinutes`, operator-owned `Enabled` and `CadenceOverride`, `Tables`, `KeysSql`, `Identity`, `Indexes` |
| `FeedTable` | which feed owns a landing table (written on first write) |
| `Load` | the ledger. `Status` = Running, Complete, Partial, Failed, Abandoned. Also `Rows`, `ItemsTotal/Done/Failed`, `IsBaseline` (delta), `Host` |
| `VisitItem` | one row per item of a visit feed: `Status` Queued, Running, Done, Failed, Parked; `Attempts`, `DueUtc`, `Present`, `LastLoadId` |
| `Host` | machines: `FirstSeenUtc`, `LastSeenUtc`, `Enabled`, `Note` (section 10) |
| `Publish`, `Publish_Freshness` | publish-hook bookkeeping |
| `Feed_Freshness`, `Visit_Freshness` | freshness per feed; per visit feed item counts |
| `HttpMinute`, `Http_*` views | `src\sql\http.sql`: calls per minute, connector, API host, feed, load (section 8) |
| `PropertySetup`, `Setup_<Name>`, `Dim*` | setup data for pivots, customer CSVs, dimension rules |

Landing tables (`Entra_User`, `Spo_Site`, ...) are made by the sink on first write and get the columns `_RowId`, `_LoadId`, `_ItemKey`, `_CollectedUtc` (delta tables also `_Removed`). A report never reads them; it reads `<Table>_Current`:

| Shape | `_Current` shows |
|---|---|
| sweep | rows of the newest `Complete` load |
| visit | per item, rows of its last successful load (`VisitItem.LastLoadId`), `Present = 1` only |
| delta | latest row per identity since the newest `Complete` baseline, removals left out |

**Contract views** `Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`, `Mgg_Contract`: empty at first; after every `Install-MggReport.ps1`, `Update-MggContractViews` (`Mgg.Materialize.psm1`) unions each installed pack's `<Prefix>_Action`, `<Prefix>_Ownership` and `<Prefix>_ObjectEntity` that has the required columns. `Mgg_Contract` lists which views were taken (`Included`) and why not (`Reason`). Columns: `docs\reports.md`.

**Kept results.** A pack lists slow views in `kept.txt`. The installer installs the SELECT as `<Name>__src` and makes `<Name>` a table built from it (a view over `__src` until the first build). Table `KeptResult` records `BuiltUtc`, `AfterLoadId`, `Landing`, `SetupKeys`; `Mgg_KeptResult.Stale` is 1 when a feed that writes one of those tables finished a load after the build, or a setup table was reloaded. The runner rebuilds stale ones after its feeds (`runner.keptResults`, `runner.keptMinMinutes`); `Install-MggReport.ps1 -Report <pack> -RefreshKept` does it by hand.

### Provider seam

| File | Role |
|---|---|
| `src\lib\Mgg.Store.psm1` | facade the engine imports; no SQL; forwards each call to the active provider; validates a provider against the contract |
| `src\lib\Mgg.StoreContract.psd1` | the contract as data: `Version = 1`, 99 `Required` names in 13 groups, 22 `Optional`, 10 `Neutral` |
| `src\lib\Mgg.Store.Forwarders.ps1` | generated by `tools\New-MggStoreForwarders.ps1` (`-Check` verifies); parameters copied from the SQLite provider. Rerun after any parameter change |
| `src\lib\Mgg.StoreCommon.psm1` | the `Neutral` names, shared with providers |
| `src\lib\providers\Mgg.Store.Sqlite.psm1` | built-in provider and the reference; all SQL of the engine |

Config: `"store": { "provider": "sqlite", "providerPath": "...\\x.psm1", "settings": {} }`. `providerPath` is required for any name but `sqlite`. A bad block stops the run before the first feed, exit 2. Two places still run operator-written SQL, each through one contract function: `Invoke-MggKeysQuery` (a collector's `keys:`) and `Install-MggViewText` (a pack's `views.sql`). `views.sql` is dialect-specific; a new store needs its own copy of each pack.

Optional names and what omitting them costs:

| Optional name | Without it |
|---|---|
| `Register-MggHost`, `Get-MggHost`, `Set-MggHost` | no host list: every host may collect; Hosts page says so and cannot exclude |
| `Get-MggLoadSummary` | console sums `Get-MggLoadList` (newest 5000 loads) instead; slower, capped (`opsSource`) |
| `Get-MggHttpSummary` | Pipeline > Throttling tab says "not available with this store provider" |
| `Get-MggViewRows` | a notification run says so and stops (the notification engine reads a named view with it) |
| `Save-MggNotifyState`, `Add-MggNotifySent` | no notification command: they are its only writes (notice ledger, run record, sent-log of the optional sender) |
| `Invoke-MggStoreCheckpoint` | nothing is lost: the runner asks for one between feeds, a provider without a write-ahead log has none |
| `Set-MggStoreAtRest` | nothing is lost: a provider whose store is always readable by a reader has nothing to do |
| `Invoke-MggQuery`, `Invoke-MggNonQuery`, `Get-Mgg*Sql` | tests and tools only; the engine never calls them |

`Write-MggHttpMinute` is **required**, not optional. A provider needs the table `HttpMinute` and the six `Http_*` views too (`docs\throttling.md` section 6).

## 5. Collectors

A collector is `collectors\<name>.ps1`: a header, then `param($Item, $Context)`. Header keys (`$script:HeaderKeys` in `Mgg.Collector.psm1`; unknown keys are an error):

    <#mgg
    name: spo-site-admin          # = file name
    shape: visit                  # sweep | visit | delta
    connector: spo                # graph | spo | powerbi | exo
    cadenceMinutes: 10080
    tables: Spo_SiteAdmin, Spo_SiteAdminVisit
    indexes: Spo_SiteAdmin(SiteId)
    keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
    permissions: SharePoint Sites.FullControl.All (application)
    description: ...
    #>

Also `maxAttempts` (default 3), `policy` (throttling policy name), `identity` (delta only), `uri` (header-only collector, no code).

| Shape | Runs | `$Item` | Use when |
|---|---|---|---|
| sweep | once per load | `$null` | one paged call lists everything |
| visit | once per item of the `keys:` list | `@{ key; attempt }` | one call per object; an item's rows and state commit together; `Done`/`Fail`/`Error`/`Retry` outcomes decide the next due time (DESIGN 4) |
| delta | once per load | `$null` | the service reports changes; state in `$Context.state` (`Meta State:<feed>`); `Write-MggRow -Removed`; `Reset-MggState` forces a new baseline |

`keys:` neutral form is `from <Table> select <Col> [trim] [lower] [where ...] [batch N]`, passed to the provider as data. The old single-SELECT form is SQLite-only. A visit collector waits (log `waiting`) until the table `keys:` reads exists.

Registration: none by hand. The runner reads the folder each pass. Run one now: `Invoke-Mgg.ps1 -Feed <name>`; list: `-List`. Recipe: `docs\writing-a-collector.md`.

## 6. Report packs

`reports\<pack>\`:

| File | Purpose |
|---|---|
| `views.sql` | only `DROP VIEW IF EXISTS` and `CREATE VIEW`; no name ending `_Current`, `_Dim`, `_Wide`, none starting `Mgg_` |
| `landing-tables.txt` | `<Table>: <cols>`; installer makes missing ones as empty placeholders so every view reads before any feed ran |
| `setup-tables.txt`, `setup-tables\*.example.csv` | empty `Setup_<Name>` tables a pack joins; the customer's real CSV goes in `config\setup-tables\` |
| `kept.txt` | views kept as tables, build order, optional indexes |
| `grafana\*.json` | dashboards; `tools\Import-MggDashboards.ps1` pushes them |

`src\Install-MggReport.ps1 -Report <pack>`: checks statements before opening the store (exit 2), applies them in one transaction (exit 1 if refused), builds kept tables after it, then refreshes the contract views. Packs: licences, apps, mailboxes, identity, copilot, powerbi, sites, rooms, retention, groups, service, home, and engine (throttling dashboards, no `views.sql`). `home` knows no pack; it reads `Mgg_Action` and `Mgg_Ownership`. Full rules: `docs\reports.md`.

## 7. Sign-in and secrets

- Certificate client assertion: `Mgg.Http.psm1` signs a JWT (RS256, `x5t`) with the certificate named by `auth.thumbprint` (or `auth.pfxPath` + `auth.pfxPasswordEnv`), posts `client_credentials` to `login.microsoftonline.com`. Token cached in memory per `clientId|scope`; never on disk. `connectors.<name>.auth` overrides per connector.
- Client secret as an alternative sign-in: an `auth` block may carry `clientSecret` (sealed `mggseal:v1` text) instead of `thumbprint`/`pfxPath`; exactly one method per block. `graph`, `powerbi` and the default accept it; `spo` and `exo` refuse it (SharePoint REST and the Exchange module both need a certificate). The sealed text names the certificate that opens it; `Get-MggToken` opens it only for the token request and clears it. See `docs\security-assessment.md`.
- `Mgg.Seal.psm1` seals a value with the sign-in certificate: RSA PKCS#1 SHA-256 signature over `mgg-seal-v1|<thumbprint>|<salt>` (checked deterministic by signing twice), HKDF-SHA256 to a key, AES-256-GCM with the setting name as AAD. Format `mggseal:v1:<thumbprint>:<salt>:<nonce>:<tag>:<ciphertext>`. Opened in memory by `Resolve-MggSecretSetting`. ECDSA certificates are refused (not deterministic). Sealed under one setting name it opens only under that name.
- Seal with `tools\Protect-MggSecret.ps1` or the console's Configuration page.
- Full account, permissions per collector, every host contacted: `docs\security-assessment.md`.

## 8. Throttling

- `Mgg.Http.psm1` counts every call per minute, connector, API host, feed, load and writes `HttpMinute` through `Write-MggHttpMinute`. No URL, item key or token is stored (`tests\Test-Throttle.ps1` checks).
- Profiles `gentle`, `balanced` (default), `aggressive` per connector: `connectors.<name>.profile`. Resolution order: feed `policy:`, connector keys, profile, module default. `pacing: adaptive` steers the call gap with `Step-MggPacing`, learned gap kept in `Meta Pace:<connector>`. A `Retry-After` is always waited in full.
- `Http_Headroom` gives `SafeCallsPerMinute` and `RefusedAtCallsPerMinute`. Exchange calls are not counted (module, not HTTP).
- Pack `reports\engine` (dashboards only). Details: `docs\throttling.md`.

## 9. Console

- `Start-MggConsole.ps1 [-ConfigPath] [-Port 8787] [-NoBrowser]`; exit 0 or 2.
- Binds `127.0.0.1`/`localhost`; refuses non-loopback peers, other `Host` and `Origin`; every POST needs `X-Mgg-Token`, random per start, embedded in the page. No users or roles: anyone logged on to the host can use it.
- Pages: Pipeline (tabs By worker, By report, Runs, Loads, Throttling), Feeds, Items, Setup (property keys), Hosts, Log, Configuration, Set up (nine steps; the only page without a config).
- It holds no SQL (`tests\Test-StoreProvider.ps1` C5); it reads and writes through contract functions. It never collects: "Run now" writes `Meta RunRequest:<feed>`; the runner acts on it. Config writes are limited to an allow-listed key set, with a timestamped backup.
- Details and security model: `docs\console.md`.

## 10. Hosts

Several machines can run runners against one store; with the SQLite provider they take turns, only one runs at a time. `Register-MggHost` is called at runner start and every pass; `Load.Host` records who ran each load. `Host.Enabled = 0` (console, Hosts): that runner logs `INFO host ... action=excluded` and collects nothing (re-checked each poll in `-Loop`). `hosts.allowed` in the config is a hard list: a runner on any other machine exits 4. The lock `<database>.lock` still allows one runner per SQLite file.

## 11. Release stance

- The repo contains the engine, the SQLite provider, the packs and these docs. Other store providers are separate modules loaded by config; none is in this repo. The repo itself states no commercial terms.
- No customer, tenant or entity logic in the repo. Examples and tests use `contoso`.

## 12. File map

| Path | What |
|---|---|
| `src\Invoke-Mgg.ps1` | runner |
| `src\Start-MggConsole.ps1`, `src\console\index.html` | console server and single page |
| `src\Install-MggReport.ps1` | install a pack's views, kept tables, contract views |
| `src\Import-MggRows.ps1`, `src\Export-MggView.ps1` | land pipeline objects as a table; export a view as CSV |
| `src\lib\Mgg.Http.psm1` | connectors, token, paging, throttling, HTTP record |
| `src\lib\Mgg.Exo.psm1` | Exchange module connector |
| `src\lib\Mgg.Collector.psm1` | header parser, row buffer, run one item |
| `src\lib\Mgg.Materialize.psm1` | pivots, dimension views, setup tables, contract-view update |
| `src\lib\Mgg.Publish.psm1`, `Mgg.Import.psm1`, `Mgg.Export.psm1` | publish hook, import, export |
| `src\Send-MggNotification.ps1`, `src\lib\Mgg.Notify.psm1`, `notify\` | notification engine: definitions, templates, themes, outbox sender (`docs\notifications.md`) |
| `src\lib\Mgg.Seal.psm1`, `Mgg.Setup.psm1` | sealing; Set up checks and the permission plan |
| `src\lib\Mgg.Store*.psm1`, `Mgg.StoreContract.psd1`, `providers\` | store seam (section 4) |
| `src\sql\schema.sql`, `http.sql` | engine tables and views (SQLite dialect) |
| `collectors\` | one file per collector (all of them, with status: `docs\status.md`) |
| `reports\` | packs (section 6) |
| `setups\`, `config\` | shipped property-bag setup; example configs (own `config\*.json` ignored) |
| `docs\` | documentation; index in `docs\README.md` |
| `tests\` | the `Test-*.ps1` suites plus fixtures; offline |
| `tools\` | `Restore-Dependencies.ps1`, `Protect-MggSecret.ps1`, `Import-MggDashboards.ps1`, `New-MggStoreForwarders.ps1` |
| `publishers\csv.psm1` | reference publisher |

## 13. Glossary

| Term | Meaning here |
|---|---|
| feed | one collector as the store knows it: a `Feed` row, its loads, its tables |
| load | one run of a feed: a `Load` row and the rows with that `_LoadId` |
| sweep, visit, delta | collector shapes (section 5) |
| baseline | a delta load that began with empty state; `Load.IsBaseline = 1` |
| kept result | a pack view stored as a table, rebuilt when stale |
| pack | a folder under `reports\` |
| contract view | `Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`, `Mgg_Contract`; also the store contract's `_Action`/`_Ownership`/`_ObjectEntity` pack views feed them |
| provider | a module implementing `Mgg.StoreContract.psd1` |
| profile | `gentle`, `balanced` or `aggressive` throttling settings |
| headroom | `Http_Headroom`: the pace that ran clean versus the pace that was refused |

## 14. Extending

| To | Read |
|---|---|
| add a collector | `docs\writing-a-collector.md`; copy a sibling of the same shape; offline test pattern in `tests\Test-Collectors.ps1` |
| add a pack | `docs\reports.md`, `docs\field-guide\`; model on `reports\groups` (landing tables, setup tables, kept results, `Group_Action`, `Group_Ownership`) |
| add a store provider | `src\lib\Mgg.StoreContract.psd1`; copy the behaviour of `providers\Mgg.Store.Sqlite.psm1`; run `tools\New-MggStoreForwarders.ps1 -Check` and `tests\Test-StoreProvider.ps1` |
| run tests | `Get-ChildItem tests\Test-*.ps1 \| % { pwsh -NoProfile -File $_.FullName }`; they need `lib\sqlite` or they print `SKIPPED` and exit 0 |
