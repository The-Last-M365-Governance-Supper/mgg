# Upgrade and uninstall

For the person who runs MGG. Where a statement rests on the code, the function or test is named.

## Upgrade

### 1. Stop everything that writes

Stop the console, the runner (the console's Stop, or Ctrl+C) and any scheduled task of your own that starts the runner. Collection and the console both hold the store open.

### 2. Back up

Three things, copied while nothing runs:

- **The store**: the file named by `database` in the config, and its `-wal` and `-shm` files if they are next to it. SQLite keeps recent writes in `-wal` until they are folded in; copy all three together.
- **The config folder**: `mgg.json`, `mgg.json.<date>-<time>.bak` backups, `setup-tables\`, `setups\`, `dimension-rules.json`, the `.cer` file Set up wrote, and `mgg.setup-state.json`. These are git-ignored, so a new clone does not have them.
- **The setup tables** are the CSV files in `setup-tables\`. They are the master: the table inside the store is replaced from the file whenever the file changes (`setup-tables.md`, "The file is the whole truth"). A table taken out of the store without the file is lost at the next load.

Also keep any Grafana provisioning files you edited (the data source path, the dashboards path).

Set up proposes the store in `<installation>\store\`, and the logs and config also default to folders inside the code folder. Replacing the code folder without care would remove them. Move them out first, or replace only the code files.

### 3. Replace the code

With git, check out the new tag; ignored files (`config\*.json`, `config\setup-tables\`, `store\`, `logs\`, `lib\`) are not touched. With a zip, unpack it into a new folder and copy back the config folder, the store and `lib\sqlite`. Read `CHANGELOG.md` first.

If the new version pins other driver versions, restore the driver again. A present `lib\sqlite` is left alone unless `-Force` is given (`lib\sqlite already restored (use -Force to repeat).`):

```
pwsh -NoProfile -File .\tools\Restore-Dependencies.ps1 -Force
```

### 4. What happens to the store on first start

The store carries an **engine schema version** (`Meta` `SchemaVersion`); the code carries one too (`src\sql\schema.version`, next to `schema.sql`). Opening a store for writing does this (`Open-MggStore`, `Update-MggSchema` in `src\lib\providers\Mgg.Store.Sqlite.psm1`):

- A file with no `Meta` table is new: `Initialize-MggSchema` applies `src\sql\schema.sql` and `src\sql\http.sql` and writes the code's schema version.
- A store at a **lower** version than the code is brought up: the missing columns are added (`Load.IsBaseline`, `Load.Host`, `Load.ErrorCode`, `Load.ErrorStatus`, `VisitItem.ErrorCode`, `VisitItem.ErrorStatus`, `Feed.Identity`, `Feed.Indexes`), the schema files are applied again (the engine views are written as `DROP VIEW IF EXISTS` then `CREATE VIEW`, so a changed definition replaces the old one; missing tables are made; the contract views that the packs make, `Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`, `Mgg_Contract`, `Mgg_RuleTitle`, are left alone) and the new version is recorded, all in one transaction. A store at the **same** version is not touched.
- A store at a **higher** version than the code is **refused** for writing, with the message "This store is at schema version N; this MGG knows schema version M ... going back to an older one is not supported". Looking is allowed: read-only opens (`-List`, exports, Grafana) still work.
- **Schema version 3 (the findings loop).** The tables `Finding`, `FindingPack`, `FindingRun` (and the scratch tables `FindingStage`, `FindingOff`), the engine setup tables `Setup_Exception` and `Setup_FindingSetting` (empty), and the views `Mgg_FindingState`, `Mgg_FindingGuard`, `Mgg_FindingTrend`, `Mgg_FindingFixTime`, `Mgg_ExceptionState` and their helpers are made by the upgrade, in the same transaction; nothing is rewritten. The history starts empty: install every report again (`Install-MggReport.ps1 -Report <name>`) after the first start of the new version. That replaces the packs' views (`<Prefix>_Action` becomes a thin view over the new `<Prefix>_ActionAll`, the rule views get a `Mode` column), joins the packs into the new `Mgg_FindingSource` and `Mgg_RuleMode`, makes `Mgg_Action` leave out accepted findings, and records the findings of each pack once. Until then the old views work as before, with no history. The first update of a pack is never held by the mass-change guard. To undo it, drop nothing: a store at version 3 is refused by an older MGG (no downgrade).
- **Schema version 5 (read-path hardening).** The findings loop and the notification tables are version 4; version 5 adds the load status `Held` (the shrink guard) and the columns `IsHeld`, `StaleItems`, `OldestStaleAsOfUtc`, `StaleItemDays` and `Note` to `Feed_Freshness` and `Mgg_PackFreshness`, and the error code and HTTP status on `Load` and `VisitItem`. A store at 2, 3 or 4 is brought to the current version in one step (the schema files are applied again, the columns added); there is no step that has to run in between. The `_Current` views of the visit tables get `_AsOfUtc` and `_LastOutcome` from the next load of each feed.
- **Schema version 6 (completeness).** Adds the column `Feed.Completeness` (added to an older store on open, NULL until the feed is registered again by the next run, which is read as list or loop from the shape), `Completeness` in `Feed_Freshness` and `Mgg_PackFreshness`, `BadFeedCount` and `BadFeeds` in `Mgg_FindingPackAsOf`, and the finding-pack status `HeldFeed` (`Mgg_FindingGuard` counts it as held). A store at 2 to 5 is brought to 6 in the same single step. The store contract grew one optional parameter, `Register-MggFeed -Completeness`: a store provider of your own must accept it (the forwarders were regenerated).
- **Schema version 7 (kept copies that read every pack).** A view only: `Mgg_KeptResult` knows a kept table that depends on everything (`Landing` and `SetupKeys` of `*`: the home page's copies of the contract views), stale after any complete load that carried rows and after any setup import. No table or column changes; a store at 2 to 6 is brought up in the same single step.
- **Tables a pack declares (`landing-tables.txt`, `setup-tables.txt`) are brought up at the install of the pack (step 5), not at the first start.** A landing table or setup table that an older version made and that lacks a declared column gets the column added: additive only, empty (NULL), never a column dropped or retyped, no row touched. The `<Table>_Current` view of a landing table whose columns changed is made again by the engine (`Update-MggCurrentView`), because it lists the columns as they were when it was made. The install logs one INFO line per table (`columns added`, `added=<names>`) and every view is readable before any feed has run again; the columns stay empty until the feed runs. A kept table is rebuilt at every install of its pack, so its shape follows the pack's view (when the build fails, the old table stays and the install says so: exit 1).
- `Set-MggProductView` recreates the view `Mgg_Product` when its text differs, so the product line shows the new version.
- The version is raised in `src\sql\schema.version` whenever `schema.sql` or `http.sql` change; `tests\Test-SchemaVersion.ps1` (V1) fails when the files' hash no longer matches the recorded one, so a change cannot ship without a bump. A change to a column of an existing table also needs an entry in the column list of `Update-MggSchema`.

Tests: `tests\Test-SchemaVersion.ps1` (an old store with an old view definition is brought up; a newer store is refused; the same version changes nothing), `tests\Test-Store.ps1` ("upgrade of an old store") and `tests\Test-Delta.ps1` (`U2`, `U3`).

**What is read-only.** `Invoke-Mgg.ps1 -List` opens the store **read-only**: it migrates nothing and writes nothing (not one byte of the file changes; `Test-SchemaVersion.ps1` V5 checks the hash). Reading a store in WAL mode may still create two small side files next to it (`<store>-shm` and an empty `<store>-wal`): SQLite makes the shared-memory file even for a read-only connection, and only a connection that may write can remove them. They hold no changes and are removed when the last writing connection closes (the next run, install or console start). They are left on purpose: the engine's connections are not pooled and are closed at the end of the command, and removing the files would need a writable open, which a read-only command must not do and which must never touch the side files of a live runner or console. When the store is older than the code it says so in one line: "this store is at schema N; the next run or install will bring it to M". It also says in one line per report when an installed report differs from the views of this installation. `Export-MggView.ps1`, publisher reads and the Grafana data source also open read-only. What migrates: a **run** of the runner, `Install-MggReport.ps1`, and the **console at its start** (it opens the store for writing, because it writes feed switches and run requests). Take the backup before the first start.
### 5. Install the report packs again

A pack's views live in the store as the text they had at install. A new version's views are not in the store until the pack is installed again. For each pack you had installed:

```
pwsh -NoProfile -File .\src\Install-MggReport.ps1 -Report licences
```

The packs that ship: `licences`, `apps`, `mailboxes`, `identity`, `sites`, `rooms`, `retention`, `groups`, `service`, `powerbi` and `home`. `-List` names those that ship, not those installed; the console's Pipeline page (By report) says "Pack not installed" for the ones missing. Applying a pack twice does no harm. The file is applied in one transaction, kept tables are built at the end, and the lists that feed the home pack (`Mgg_Action`, `Mgg_Ownership`, `Mgg_ObjectEntity`) are rebuilt after every install, in any order.

- The installer records what it made (`Meta` `Report:<name>`: the product version, the hash of `views.sql` and the list of views). On the next install it **drops the views that the earlier install of the same report made and the new file no longer defines**, and only those: a view of your own, or of another report, is never dropped. `-List` of the runner and the console tell, in one line, when an installed report differs from the views of this installation ("run Install-MggReport.ps1 -Report <name>"). Reports installed before this version have no record: install them once and the list starts.
- If a pack gained a column in a setup table, the install adds the column to the table that exists (empty) and the views stay readable; add the column to your CSV file as well, or the next import of the file replaces the table with the columns of its header (`setup-tables.md`).
- **A kept table an older version made.** Before the kept tables of a pack are built, every one that is to be built and whose columns are not those of the new definition is replaced by the view over its definition (the state of a fresh install, until it is built), so a table built earlier in the pack reads the new definitions of its siblings and never an old table that lacks a column (`Initialize-MggKeptView -ReplaceStale`, called by `Update-MggKeptResults`; the install logs one INFO line per table replaced). The rows of such a table are not read while it is replaced; they are built again in the same install. When a build fails the install exits 1 and says which; the names stay readable (as views) and the same install can simply be repeated once the cause is removed.
- **Join-key indexes.** The runner builds the indexes a collector declares when it starts. An install does not wait for that: for each feed that owns a landing table of the pack and is registered in the store (it has run once), it registers the feed from its collector header, as the runner does, and builds the missing indexes before the kept tables are built (one INFO `index` line each; none when they are there). A feed that never ran is not registered by an install. On a large store the first build of an index takes time in proportion to the rows.
- **Views of the pack's prefix that this version does not define.** The installer removes a view only when the store recorded it for the same report. A version that left no record leaves its removed views in the store, and a view nothing defines errors when read. The installer does not guess: nothing reserves the prefix of a pack for the pack, so a view with that prefix may be yours. It prints one WARN line, `views with the prefix of this pack that this version does not define`, with the names (a view another installed report records, a kept work view `<Name>__src`, and `_Current`, `_Dim`, `_Wide` views are left out). Drop what is not yours with `DROP VIEW <name>` on the store.
- `-RefreshKept` rebuilds kept tables from the views already installed. It does not install a new view text. Use it after a setup file change, not after an upgrade.

### 6. Dashboards

Run `tools\Export-MggDashboardsForProvisioning.ps1` again; it replaces the `*.json` files in the output folder. Grafana re-reads provisioned files (the shipped provider file sets `updateIntervalSeconds: 60`); restart it if the dashboards do not change. For dashboards pushed by the API, run `tools\Import-MggDashboards.ps1` again; it sends every dashboard with `overwrite` set. The last panel of each dashboard shows the product version (`tools\Update-MggFooter.ps1`).

### 7. Check and start

Run `Invoke-Mgg.ps1 -List`: the first line shows the version and the feeds show their last loads. Start the console, then re-enable your scheduled task.

### Going back

The code does not support a downgrade, and now says so: an older MGG refuses a store that a newer one has brought to a higher schema version (it does not open it for writing; the message names both versions). Looking at it read-only still works. The views installed by newer packs stay in the store. The supported way back is the backup from step 2: restore the code folder, the store and the config together.

## Uninstall

### What MGG put on the machine

Nothing system-wide. No service, no scheduled task (a test bans the commands that would create one: `tests\Test-SecurityClaims.ps1`, `C1`), nothing in the registry or the program folders is written by the product's code. What exists, and how to remove it:

| What | Where | Remove |
|---|---|---|
| The code | the folder you cloned or unpacked | delete the folder |
| The SQLite driver | `lib\sqlite` in that folder | goes with the folder |
| The store | the file named by `database`, with `-wal`, `-shm`, `<database>.lock`, and a scratch file `<database>.kept-<Name>` if a build was killed | stop everything, delete the files |
| The config | `mgg.json`, its `.bak` copies, `setup-tables\`, `setups\`, `dimension-rules.json`, `mgg.setup-state.json` | delete; they are yours |
| Logs and exports | `logs\`, `exports\` (or `paths.logs`, `paths.exports`); the product never deletes old logs | delete the files; they hold personal data |
| The certificate | if Set up made it: `CN=Mgg <tenant name>` in `CurrentUser\My` (`LocalMachine\My` when the console ran as administrator), key not exportable; and its public part `mgg-<tenant name>-<last four of the thumbprint>.cer` next to the config | remove from the certificate store (the certificate manager, or `Remove-Item Cert:\CurrentUser\My\<thumbprint>`) and delete the `.cer`; the product never removes it, except to undo a Set up that failed half way |
| Temporary files | `mgg-kept-*.txt`, `mgg-restore-*.txt` and `mgg-install-*.txt` in the user's temp folder, output of child processes the console started; the console deletes them when it has read them | any left after a crash can be deleted |
| Publisher output | the folder named in the `publish` settings | delete the folder |
| Your own scheduled task | made by you, under a name you chose | remove it in Task Scheduler |
| Environment variables | any you set: the one named by `auth.pfxPasswordEnv`, `MGG_STORE_PATH` for Grafana | remove them |

The store holds personal data, and deleting a file does not overwrite it; the security assessment says to delete the file for certainty and to rely on an encrypted volume (`security-assessment.md`, section 5, "To delete everything").

There is no function that uninstalls a report pack from a store. The installer only creates views and kept tables; removing a pack means deleting the store.

### In Grafana

MGG put nothing in Grafana by itself. What you added is removed in Grafana's own way: the data source (`MGG`, uid `mgg`, or the one you made by hand), the provisioning files you copied (`provisioning\datasources\mgg.yaml`, `provisioning\dashboards\mgg.yaml`) and the generated dashboard files they point to (restart Grafana after deleting them), dashboards pushed with the API (delete the folder in Grafana), and the plugin `frser-sqlite-datasource` if nothing else uses it.

### In the tenant

The product never created anything in the tenant (it only reads), so everything to remove there was made by the operator:

- The Entra app registration, with its certificate and its application permissions and consent. Delete the registration, or remove the permissions and the certificate if it is to stay for something else.
- For the Exchange feeds, the Exchange role that was given to the application (a view-only role) and the `Exchange.ManageAsApp` permission.
- A client secret, if one was used instead of a certificate; the sealed copy in the config goes with the config.

### Moving a store to another machine

The store is a file and moves with a copy, with the runner and console stopped. What must be redone:

1. **The certificate and every sealed secret.** A sealed value (`mggseal:v1:<thumbprint>:...`) opens only where the private key of that certificate is, and only under the setting name it was sealed for (`src\lib\Mgg.Seal.psm1`; `tests\Test-Seal.ps1`). A certificate made by Set up has a key that cannot be exported, so it cannot move. On the new machine make or import a certificate for the account that will run the engine, upload its `.cer` to the app registration, change `auth.thumbprint` (and `connectors.<name>.auth.thumbprint`) in the config or on the console's Configuration page, and seal each sealed value again with `tools\Protect-MggSecret.ps1 -Name <setting> -ConfigPath <config>`. The opening fails on the old text with `the sealed value for '<name>' could not be opened: it was sealed with another certificate, for another setting name, or it is damaged`. Today the engine opens one sealed secret, the optional client secret of a sign-in block; with certificate sign-in there may be none to redo, but the new certificate is needed all the same.
2. **The config.** Copy it, and set `database` to the new path of the store. Relative paths are relative to the config file.
3. **The host list.** The store lists the old machine in its Host table. The new machine registers itself at its first run. If `hosts.allowed` is set, name the new machine in it (a runner on any other machine exits 4). Exclude the old host on the Hosts page if its runner must not collect any more.
4. **Grafana.** Change the data source path (forward slashes) and make sure the account Grafana runs as can read the file.
5. **Your scheduled task**, under an account that holds the certificate's private key.
6. **The driver.** Restore `lib\sqlite` in the code folder on the new machine.

Do not run a runner on the old machine against a copy that is meant to replace it, and never against the same file from two machines: one runner per SQLite file is enforced by a lock file on one machine only (`src\lib\providers\Mgg.Store.Sqlite.psm1`, `Lock-MggStore`), and SQLite should not be kept on a network share (`console.md`, Set up step 6).

## Removing the sign-in method details an older build landed

Older builds landed, for every method of every enabled member, the phone number and type, the mail address, the display name, the method id and the whole method object (`Entra_UserAuthMethod`: `PhoneNumber`, `PhoneType`, `EmailAddress`, `DisplayName`, `MethodId`, `Detail`). The collector no longer lands them and the engine does not delete anything by itself: a store keeps the old columns and rows until its next purge. To remove them on purpose, with the runner and the console stopped and a copy of the store taken first (a copy that you then delete once the result is checked):

1. Empty the personal columns in place: `UPDATE Entra_UserAuthMethod SET PhoneNumber = NULL, PhoneType = NULL, EmailAddress = NULL, DisplayName = NULL, MethodId = NULL, Detail = NULL;` (any SQLite client on the store file). The columns stay, empty; nothing a view reads changes.
2. The values also sit in the free pages of the file: run `VACUUM;` on the store, which rewrites the file without them. Delete every earlier backup or copy of the store, which still holds the values.
3. The next loads of the feed land the narrow rows; the old loads go with the normal purge of old loads.

## Disk space during a full reinstall

A full reinstall of the report packs rebuilds the kept tables (`Install-MggReport.ps1 -Report <pack>`, `-RefreshKept`). Each kept table is built next to the old one and swapped in, and the store runs in WAL mode, so while dashboards are reading the store the write-ahead log (`<store>.db-wal`) holds the new pages until a checkpoint can fold them in. Plan for **free disk space of the order of the store's own size** on the drive of the store. The writer sets `journal_size_limit` to 64 MB, so a log that grew larger is cut back after the checkpoint instead of staying large, and the runner asks for a passive checkpoint after each feed (it never waits and never blocks a reader). At the end of a pass, an install, a demo build and the console's exit it folds the log into the file and puts the store back to one file with no side files (when no other process holds it).

A store that was only refreshed (-RefreshKept) keeps the old text of its views and kept tables: a kept table that gained a column (Mgg_ViewBasis.Short) does not get it, and the Grafana page generator stops with "Mgg_ViewBasis has no column Short ... reinstall the report packs". Reinstall the packs (Install-MggReport.ps1 -Report <pack> for every pack, then home), then generate again.
