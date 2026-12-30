# Publishing: handing the data on

The engine collects into one SQLite file. Some deployments also want the data somewhere else: a reporting database, a folder of
files another system picks up. A **publisher** is a small PowerShell module you name in the config. After a feed's load is
complete, the engine hands that load's rows to it.

## What it is, and what it is not

- It is a hook after a load. The SQLite file stays the working store in every install: collection, the ledger, resume, the
  single-instance lock and the `_Current` views work exactly as without a publisher.
- It is **not** a second working store. The file is still the resume state of the visit and delta feeds; a publisher's target can
  be wiped and refilled, the file cannot.
- A failed publish never fails a load. The load stays `Complete`, the exit code does not change, the run goes on with the next
  feed. The publish is recorded as `Failed` and tried again at the start of the next run.
- Without a `publish` block in the config nothing changes: same log lines, same exit codes, no new files.

## Config

```json
"publish": {
  "provider": "csv",
  "feeds": ["graph-users", "graph-licenses"],
  "maxAttempts": 5,
  "settings": { "path": "..\\published" }
}
```

| Key | What |
|---|---|
| `provider` | A built-in name (`csv`: the file `publishers\csv.psm1` of the repository) or the path of a `.psm1` module. A relative path is relative to the folder of the config file. Required. |
| `feeds` | The feeds to publish. Left out: every feed. |
| `maxAttempts` | Default 5. After this many failed attempts a load is left `Failed` and is not retried (raise the number and it is tried again). |
| `settings` | Opaque to the engine: it is handed to the provider as it is and never logged. Connection strings go here. |

The run stops before the first feed, with exit code 2 and a message that starts with `publish: `, when: a key is unknown, the
provider cannot be found, the module does not export `Publish-MggLoad`, or its `Test-MggPublisher` throws.

```
ERROR stop exit=2 reason="publish: provider module not found: C:\mgg\config\providers\mine.psm1"
```

## The contract

A publisher is a module (`.psm1`) with these functions.

**`Publish-MggLoad`**, required. One parameter, `$Context`. It writes the load and returns `@{ rows = <int> }`, or throws.

**`Test-MggPublisher`**, optional. One parameter, `$Settings` (a provider that also declares a parameter `$ConfigDir` is given the
folder of the config file). It runs once, before the first feed. It throws when the settings or the target are unusable, so the
run stops at the start and not after an hour of collecting.

`$Context` is a hashtable:

| Key | What |
|---|---|
| `settings` | `publish.settings` of the config, as a hashtable |
| `tenantName`, `configDir` | the tenant name of the config, the folder of the config file |
| `feed`, `shape` | the feed and its shape: `sweep`, `visit` or `delta` |
| `loadId`, `startedUtc`, `endedUtc` | the load in the ledger; the times are UTC text (`2026-01-02T03:04:05Z`) |
| `mode` | `replace`: a sweep, the load is the complete current content of its tables. `changes`: delta and visit, the load holds only the rows written in that load; in a delta a removed object is a row with `_Removed = 1`. |
| `tables` | an array, one entry per table the feed has landed (below) |

A table entry:

| Key | What |
|---|---|
| `name` | the table |
| `columns` | the column names in table order, with the engine's columns: `_LoadId`, `_ItemKey`, `_CollectedUtc`, and `_Removed` on delta tables. `_RowId` is not included. |
| `keys` | the identity columns from the collector header (a delta feed); empty for sweep and visit feeds |
| `rowCount` | rows of this load in this table |
| `GetRows` | a script block: `foreach ($row in (& $table.GetRows)) { ... }` |
| `WriteCsv` | optional, an addition of the engine: `& $table.WriteCsv $textWriter` writes this load as CSV lines (no header, CRLF) to the writer and returns the number of rows. It is the fast route of the reference `csv` publisher (compiled C#, or PowerShell when it cannot compile; `MGG_ROW_WRITER`, `docs\export.md`) and writes the bytes of the plain `GetRows` loop of `publishers\csv.psm1`. A provider may ignore it; one that finds it missing (an older engine) uses `GetRows`. |

`GetRows` returns a forward-only enumeration of the rows of this load, oldest first, one ordered dictionary per row (`$row.Name`,
`$row['Name']`, `$row.Values`; NULL is `$null`; numbers arrive as numbers, everything else as text). It **streams**: it holds one
row at a time, so a table of 600,000 rows is fine. Use it in a `foreach`; do not pipe it into something that collects. It can be
called more than once (a second pass is a new enumeration); an enumeration that has been read cannot be read again.

A minimal provider:

```powershell
function Test-MggPublisher {
    param($Settings)
    if (-not $Settings.target) { throw "setting 'target' is missing" }
}

function Publish-MggLoad {
    param($Context)
    $written = 0
    foreach ($table in $Context.tables) {
        foreach ($row in (& $table.GetRows)) {
            # write $row to your target; $table.columns says which columns there are
            $written++
        }
    }
    @{ rows = $written }
}

Export-ModuleMember -Function Publish-MggLoad, Test-MggPublisher
```

The module is loaded into a scope of its own and called through its module object. A function in it that is named like an engine
function does not replace the engine's. The module's own `$script:` variables live as long as the run.

## The reference publisher: `csv`

`publishers\csv.psm1`, about 80 lines: read it, copy it, change it.

```json
"publish": { "provider": "csv", "settings": { "path": "..\\published" } }
```

`path` is required; a relative path is relative to the config file's folder. For every table of a load it writes
`<path>\<Table>\<Table>_<loadId>.csv`; for a sweep (mode `replace`) it also writes `<path>\<Table>\<Table>_latest.csv`, the same
rows again. UTF-8 without byte order mark, a header line, RFC 4180 quoting, an empty field for NULL. Every file is written under
a temporary name and renamed when it is complete, so a reader never sees half a file. The files of old loads stay: delete them
on your schedule.

## The rules

**Sweep feeds.** Only the newest complete load is ever published. If older loads of the feed are still owed (an earlier publish
failed), they are marked `Superseded` and skipped: the target gets the current state, not every state on the way. When you turn a
publisher on, the newest complete load of every sweep feed in scope is owed: the first run publishes the current state without
collecting again.

**Delta and visit feeds.** Every publishable load after the publisher was configured is published, in `LoadId` order, none skipped,
in mode `changes`. If load N failed and may still be retried, load N+1 of that feed waits until N has been published. A load that
has used up its `maxAttempts` stays `Failed` and does not hold the next loads back: look at `Publish_Freshness` for these. A load
that ended `Partial`: a visit load ends `Partial` as soon as one item is in error, so for **visit** feeds a `Partial` load is published too
(the rows of the items that finished are final); a `Partial` load with no rows at all is skipped, not published with `rows = 0`. For sweep and
delta feeds only `Complete` loads are published: a partial sweep is not the full content, a partial delta is fetched again. `Publish_Freshness`
follows the same rule: for a visit feed its "last load" is the newest `Complete` or `Partial` load that has rows.

**Turning it on later.** For delta and visit feeds the loads that existed before the publisher was configured are not owed (that
would replay 30 days). The publisher starts from the next load. The target needs a baseline some other way: run the feed's full
baseline again (a delta feed: `resync` in the console, or clear its state; the baseline load is then published like any load), or
export the `_Current` view once with `src\Export-MggView.ps1` and load that. Changing `provider` starts over in the same way.

**Retry.** At the start of every run, after the setup tables and before the first feed, whatever is owed is published, oldest
first: loads that are complete and whose publish is `Pending` or `Failed` with fewer than `maxAttempts` failed attempts. A load
that was published by one provider is owed again to another one (sweep) when you change `provider`. A run that is
looping (`-Loop`) does the same at the start of each pass, and waits 10 minutes after a failed attempt before it tries again.

**Purge.** The daily clean-up of old loads (`runner.keepDays`) does not wait for publishing. A load whose rows are removed while
its publish is still owed becomes `Superseded`, with the reason in `Error`.

**The store is never held.** The provider runs with no write transaction open on the store. `GetRows` reads through a read-only
connection of its own, so a slow target does not block the collectors or the console.

## Looking at it

```sql
SELECT * FROM Publish_Freshness;          -- per feed
SELECT * FROM Publish WHERE Status <> 'Complete';
```

`Publish_Freshness` has, per feed: the last complete load, whether it is published (`IsPublished`), `PublishStatus`, `Attempts`
(failed attempts so far), `LastError`, `LastPublishedLoadId` and `Owed` (loads waiting or failed). `Publish` has one row per load:
`LoadId, Feed, Provider, Status, Attempts, Rows, StartedUtc, EndedUtc, Error`; `Status` is `Pending`, `Complete`, `Failed` or
`Superseded`. `src\Invoke-Mgg.ps1 -List` names the publisher and shows the view.

The log has one line per published load, in the engine's format:

```
2026-01-02T03:04:05Z INFO publish feed=graph-users load=41 provider=csv tables=Entra_User rows=120000 seconds=96.3 result=Complete
2026-01-02T03:06:10Z WARN publish feed=graph-licenses load=42 provider=mine.psm1 attempt=2 maxAttempts=5 seconds=3.1 result=Failed error="target unavailable"
```

`provider` is the built-in name or the file name of the module, never its folder. `settings` is never logged. The error text of
a failed publish is logged and stored, so see the advice below.

## Writing a database publisher

Advice only; the engine has no code for any database.

- **A sweep is a replacement.** In mode `replace` the load is the whole table. Do the replacement for each table inside one
  transaction on the target (delete what is there, insert the load, commit), so a reader sees the old state or the new one and
  never a half. For a large table, load into a staging table and swap, or use the bulk interface of your target.
- **Changes are a merge.** In mode `changes` merge by the keys: a delta table has them in `keys`; for each row `_Removed = 1`
  means delete, otherwise insert or update. Rows of one load are in write order, so a later row of an identity wins. A visit feed
  replaces what it knows about an item: delete the rows of the items in the load (`_ItemKey`) and insert the load's rows.
- **Be idempotent.** The same load can arrive twice (a crash after your commit, before the engine recorded it). Merge and
  replace are safe to repeat; plain inserts are not.
- **Keep long history on the target side.** The SQLite file keeps loads for `runner.keepDays` and is meant to be small. If you
  need a year of history, keep it in the target, from the loads you receive.
- **Check early.** Use `Test-MggPublisher` to connect and to check the settings, so a wrong password stops the run before the
  first feed.
- **No secrets in exception messages.** The engine logs and stores the text of the error. Catch the driver's exception and throw
  a message without the connection string.
- **Return the real row count.** `rows` is what the engine records and shows.
- **Do not hold the enumeration.** Do not copy a whole table into an array; stream, and write in batches.
