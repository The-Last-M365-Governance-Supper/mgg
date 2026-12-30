# Writing a collector

A collector is the standard way to plug a task into the engine. This page is for someone who can write PowerShell and has
not seen the project. Read `DESIGN.md` for the contract; this page is the how-to.

## The idea in one paragraph

A collector is one `.ps1` file in `collectors\`. It starts with a header that says what it is, followed by a script block
that calls an API and hands rows to `Write-MggRow`. Nothing has to be registered: the runner (`src\Invoke-Mgg.ps1`) reads
every `collectors\*.ps1` at the start of each run, registers the feed in the database, decides when it is due, runs it,
writes the rows into a landing table and keeps the ledger. The collector does not open a database, does not log, does not
retry and does not schedule. Its rule is the founding rule of the project: write what the API returned, every field, and
leave the decision about what matters to setup rows (see `docs\examples\spo-propertybag.md`).

## The header

The file must begin with `<#mgg` on its own line, then one `key: value` per line (each on a single line), then `#>`.
Keys are case-sensitive, may not appear twice, and unknown keys are an error.

| Key | Required | Meaning |
|---|---|---|
| `name` | yes | Lower case letters, digits and hyphens, starting with a letter. Must equal the file name without `.ps1`. This is the feed name used with `-Feed` and in `Feed_Freshness`. |
| `shape` | yes | `sweep`, `visit` or `delta`. See below. |
| `connector` | yes | `graph`, `spo`, `powerbi` or `exo` (Exchange Online cmdlets, see "The `exo` connector" below). It must also be a key of the `connectors` block of the config when that block exists. Decides token, base address, paging and throttling. |
| `cadenceMinutes` | yes | A whole number, 1 or more. How often the feed is due: a sweep when its newest complete load is older than this, a visit item when this long has passed since its last visit. An operator can override it per feed. |
| `tables` | yes | Comma separated landing table names. The collector may write only these; writing another is an error. A table belongs to one collector only. |
| `keys` | visit only | Lists the items to visit. Not allowed on a sweep. Preferred, the neutral form, which every store provider understands and which involves no SQL text: `from <Table> select <Column> [trim] [lower] [where <condition> [and ...]] [batch <N>]`, for example `keys: from Exo_Mailbox_Current select UserPrincipalName where RecipientTypeDetails in ('SharedMailbox','RoomMailbox')`. A condition is `col = v`, `col <> v`, `col in (v, v)`, `col like 'pattern'`, `col is null` or `col is not null`; a value is `'text'` or a whole number. The engine trims, lowercases, drops empty values and duplicates and sorts. `batch N` joins every N values with a comma into one key. The older form, valid for the built-in SQLite provider only: one `SELECT` returning a column `ItemKey`, no semicolon. |
| `identity` | delta only | The identity columns of every table: `identity: Entra_Group(id), Entra_GroupMember(groupId, memberId)`. Every table in `tables` appears once. Not allowed on a sweep or a visit. See "A delta collector". |
| `indexes` | no | Join-key indexes on the landing tables, `indexes: Entra_User(UserPrincipalName), Entra_User(Id)`: one `Table(column)` per index, any shape, at most 3 columns in one index and 4 indexes per table. Declare the columns a report joins on (user principal name, object id, primary SMTP address, group id, member id, site id or url), nothing else: an index is storage (about 30 bytes per row, old loads included) and a little time on every load. See \ How many times an item may end in `Error` before it is parked until its next cycle. |
| `completeness` | no for a third-party collector, **yes for every collector shipped here** (a test requires it) | What the feed is: `list` (what exists; must be whole: all or nothing, the shrink guard looks at it, and a result is not built on it when its newest load failed or is held), `loop` (one more read per item of a list: arrives over time, every item carries its own date) or `rolling` (very large and slowly changing, never a full set at one moment: shown as it is, with dates). Absent: from the shape, sweep and delta = `list`, visit = `loop`. A visit collector can only be `loop`. See `docs\completeness.md`. |
| `shrinkMinPercent`, `shrinkMinRows` | no, sweep with completeness list only | The shrink limit of this source: the load is held when it has fewer than `shrinkMinPercent` percent (0 to 100, 0 = guard off) of the rows of the previous Complete load, and that had at least `shrinkMinRows`. Absent: the engine's 50 percent and 20 rows. The config (`collectors.<name>.shrinkMinPercent` / `shrinkMinRows`) and the console's setting of the feed win over the header. The shipped lists whose shortfall is an incident carry a tight limit (see `docs\completeness.md`). |
| `permissions` | no | Documentation: the application permission the collector needs. Write it, an administrator reads it. |
| `purpose` | shipped collectors | One plain sentence: what question the data answers, for someone who has never seen the feed. Optional for a collector of your own; every collector shipped in `collectors\` has one (tested by `tests\Test-FeedCatalogue.ps1`). It becomes the first line of the feed's entry in `docs\feeds.md`. |
| `source` | no | Where the data comes from, in words: the endpoint or the cmdlet, for example `Microsoft Graph GET /users`. A header-only collector needs none (its `uri` says it). Every shipped collector has one or a `uri`. |
| `description` | no | One line. |

Table names and column names must match `^[A-Za-z][A-Za-z0-9_]{0,60}$` (the sink applies the same rule to column names). They are matched ignoring case, so `appId` and `AppId` are the same column.
A table name must not end in `_Current` (the engine creates `<Table>_Current` views itself) and must not be the name of an
engine table (`Meta`, `Feed`, `FeedTable`, `Host`, `Load`, `VisitItem`, `VisitKeyStage`, `PropertySetup`, `Publish`, `KeptResult`, `HttpMinute`, the `Http_*`, `*_Freshness` and `Mgg_*` views; the full list is `EngineTables` in `src\lib\Mgg.StoreCommon.psm1`). By convention a table is named `<Area>_<Thing>`, for example
`Spo_Site`, `Entra_User`.

After the header comes `param($Item, $Context)`, exactly these two names, and then the code.

## The shapes, and how to choose

Ask one question: does the API give you everything in one paged call?

- **Yes: write a sweep.** Examples: all users from Graph, all workspaces from the Power BI admin API, all site
  collections from `getAllSites`. The code runs once per load, `$Item` is `$null`, and it follows the pages of one list.
  Rows are written to the database in batches of 500 while it runs. The load counts as `Complete` only if the code returns
  without an exception. The `_Current` view of a sweep table shows the rows of the newest `Complete` load, so a failed or
  half-finished run never replaces the last good data in a report.
- **No, you need one call (or a few) per object: write a visit.** Examples: the property bag of each site, the owners of
  each site. The code runs once per item, `$Item` is `@{ key = '<the ItemKey>'; attempt = <n> }`. The list of items is the
  `keys` query, normally a `SELECT` against the `_Current` view of a sweep (the property bag collector reads
  `Spo_Site_Current`). The engine remembers every item: when it was last visited, whether it failed, when it is due again.
  Rows of one item are buffered and written in one transaction together with the item's new state, so an item has either
  all its rows or none from a visit. The `_Current` view of a visit table shows, for each item that is still in the `keys`
  result, the rows of its last successful visit.

A third shape, `delta`, is a sweep for services that can tell you what changed since the last call: see "A delta collector" below.

A visit collector should be built on a sweep: the sweep is the single place that knows what exists, and the visit
collectors only ask "for each thing in that list, look more closely". If the `keys` query fails with `no such table`
because the sweep has never run, the runner logs `waiting` and tries again on the next pass.

## Writing rows

```powershell
Write-MggRow -Table Spo_Site -Row ([ordered]@{ SiteId = $id; WebUrl = $url; IsPersonalSite = $personal })
```

- `-Table` must be one of the declared tables, `-Row` must be a hashtable or ordered dictionary. The collector may reuse
  its hashtable; the row is copied.
- The table is created on the first write and a column is added whenever a row has a new field, so the collector does not
  define a schema. Keep the same field names from run to run.
- Values: strings and numbers as they are, booleans become 0/1, `[datetime]` becomes an ISO 8601 UTC text, a hashtable or an
  array becomes compact JSON text, `$null` becomes NULL.
- Every landing table also gets `_RowId`, `_LoadId`, `_ItemKey` and `_CollectedUtc`. Do not write these.
- Anything else a collector writes to the output stream is ignored. Use `Write-MggRow` for data and nothing else.
- When a column could be anything (a property bag value), convert it to text yourself, as the property bag collector does,
  so that one column does not hold mixed types.

## Outcomes

Every run of a collector (a sweep, or one visit item) ends in one of four outcomes. The collector does not return them; it
ends normally or it throws.

| Outcome | How it arises | What the engine does |
|---|---|---|
| `Done` | The code returned without an exception. | Rows are kept. Visit item: due again after the cadence. |
| `Fail` | `Stop-MggItem -Fail "<message>"`, or an HTTP answer of the kind `Terminal` (404, 410, 423 and other 4xx that were not allowed through with `-AllowStatus`). | Permanent for this cycle. No rows are kept. Visit item: marked `Failed`, tried again after the cadence. |
| `Retry` | `Stop-MggItem -Retry -AfterSec <n> "<message>"`, or the connector gave up on a throttling answer (429, or 503 with `Retry-After`) whose wait is longer than the connector's `maxThrottleWaitSeconds`. | Not the collector's fault: no attempt is used. Visit item: due again after `n` seconds (1 to 3600, default 60). When the wait is longer than `maxThrottleWaitSeconds`, the runner stops that feed for this pass. |
| `Error` | Any other exception: a `throw` in the code, an HTTP 401/403 or a transport or server error after the connector's retries. | No rows are kept. Visit item: due again after 60 seconds times the attempt number (at most 900), until `maxAttempts` is reached, then parked until the next cycle. |

For a sweep, any outcome other than `Done` makes the load `Failed`. Rows that were already flushed stay in the landing
table but no report sees them, because the `_Current` view shows the newest `Complete` load. A failed sweep is tried again
on the next pass of the runner.

**Expected bad answers are data, not failures.** A site that has been deleted, or locked, is a normal answer. Ask for it
with `-AllowStatus` and write a row that says so:

```powershell
$r = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/web?$select=Title' -AllowStatus 404, 423
if ($r.Status -in 404, 423) {
    Write-MggRow -Table Spo_SiteTitle -Row ([ordered]@{ SiteUrl = $siteUrl; State = $(if ($r.Status -eq 404) { 'Deleted' } else { 'Locked' }); Title = $null })
    return
}
```

The report can then say how many sites are deleted or locked, instead of the log filling up with errors. Use `Fail` for
input that is wrong and will not get better (a key that is not a URL), `Retry` when you know that waiting helps, and let
everything else throw.

## `$Item` and `$Context`

- `$Item` is `$null` in a sweep. In a visit it is `@{ key; attempt }`: `key` is the `ItemKey` from the `keys` query as a
  string, `attempt` is 1 on the first try. Validate the key before using it; the property bag collector refuses anything
  that is not a `https://<name>.sharepoint.com` address, which also stops the token from being sent to another host.
- `$Context` is `@{ tenant = @{ name; id; spoHost; adminHost }; feed; loadId; settings }`, and `state` in a delta collector. `tenant.spoHost` is
  `<tenantName>.sharepoint.com` and `tenant.adminHost` is `<tenantName>-admin.sharepoint.com` unless the config overrides
  `spoHost` or `adminHost`.
- The calls available to a collector come from the HTTP module: `Invoke-MggApi` (one call; returns `@{ Status; Body; Raw;
  Headers; Url }`, `Body` is a hashtable or `$null`), `Get-MggAll` (follows the paging; with `-OnPage { param($values) }`
  it calls the block per page), `ConvertFrom-MggSpoName` and `Stop-MggItem`. Calls other than GET are refused unless the
  call is marked `-ReadPost` (a read API that happens to use POST). A collector never writes to the tenant.

## Settings from the config

Values that differ between deployments belong in the config, not in the file. Put them under `collectors.<name>` in
`config\mgg.json`:

```json
"collectors": {
  "spo-site-title": { "excludePrefix": "https://contoso.sharepoint.com/sites/test" }
}
```

and read them from `$Context.settings`, which is an empty hashtable when nothing is configured, so always supply a default:

```powershell
$prefix = if ($Context.settings['excludePrefix']) { [string]$Context.settings['excludePrefix'] } else { $null }
```

Never put a tenant name, a customer name, a secret or a certificate in a collector file; collectors are committed.

## A collector without code

When the whole collection is one paged call, the file needs no code. Put the address in a `uri:` line and stop after the header:

```powershell
<#mgg
name: graph-licenses
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Entra_License
uri: /subscribedSkus
permissions: Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application)
description: Every licence the tenant has bought.
#>
```

The runner pages through the address and writes every returned object as a row, one column per property. Which
properties are collected is therefore part of the address (`$select=...`). A deployment that wants other properties
does not edit the file: it sets `"collectors": { "graph-licenses": { "uri": "..." } }` in its config, and new columns
appear in the table on the next load. An address that asks for `$format=text/csv`, as the Graph usage reports do, is
read as CSV: `collectors\graph-report-active-users.ps1` is the example. Write code only when there is a decision to
make per row or per object.

## Join keys: the `indexes` header key

A report joins two `_Current` views on a text key: `FROM Entra_User_Current u JOIN Exo_Mailbox_Current m ON m.UserPrincipalName = u.UserPrincipalName COLLATE NOCASE`.
A `_Current` view is only a filter over the landing table, which also holds the older loads, so without an index on the key
SQLite either scans the whole current load of the inner table for every outer row (minutes at large size) or picks a bad plan.
Declare the key in the header and the engine does the rest:

```
indexes: Exo_Mailbox(UserPrincipalName), Exo_Mailbox(PrimarySmtpAddress), Exo_Mailbox(ExternalDirectoryObjectId)
```

- One item is one index on that column, compared without regard to case (so the report must say `COLLATE NOCASE` on the join,
  as above; a join without it compares exactly and does not use the index). Several columns in the parentheses, `Entra_GroupMember(groupId, memberId)`, are one index over those columns (a join on both).
  The index also holds the load (`_LoadId`, for a visit table also `_ItemKey`), which is what the view tests on every row.
- The engine builds a missing index after the load that created the table or the column, and at the start of every run for
  stores that were made before the key was declared (a store of an earlier version is upgraded this way, nothing is rewritten:
  the index is built from the rows that are there, time linear in the rows and the indexes). The log has one line per
  build: `INFO index feed=... table=... index=IX_<Table>_Key_<columns> result=created seconds=...`.
- After every load the engine also runs `ANALYZE` on the tables that have such an index (and on `Load`, and `VisitItem` for a
  visit feed): the planner needs the numbers to see that a load holds many rows.
- Indexes named `IX_<Table>_Key_*` belong to the engine: one that the header and the config no longer declare is dropped. An
  index of your own must have another name.
- A collector that is only a header (``uri:``) cannot be edited by a deployment. The config can add indexes for it:
  `"collectors": { "graph-report-active-users": { "indexes": "Report_ActiveUserDetail(UserPrincipalName)" } }` (a string, or a
  list of strings, in the same form; they are added to the header's). A wrong entry is logged (`WARN index ... action=config-ignored`) and ignored as a whole.
- The measurements behind this: `tests\Bench-CurrentJoin.ps1`.

## Policies, pipeline input and Exchange

- **Named throttling policies.** An optional header key `policy: <name>` selects a named throttling policy from the
  `policies` block of the config for every call of that feed. A feed on a policy also cools down on its own, apart from
  other feeds on the same connector. See `docs\examples\graph-throttling.md`.
- **Pipeline input and plain objects.** `Write-MggRow` also takes its row from the pipeline, and the row may be any
  object: its properties become the columns. So `Get-Something | Select-Object A, B | Write-MggRow -Table X` works.
- **The `exo` connector.** A collector with `connector: exo` calls the real Exchange Online cmdlets of the installed
  `ExchangeOnlineManagement` module. Such a file may contain only `Get-*` commands, `*-Mgg*` commands and a short list
  of utilities; anything else is refused when the runner loads it. See `docs\examples\exchange.md`.

## Testing a collector offline

`tests\Test-Collectors.ps1` is the model. It needs no tenant and no network:

1. It imports `src\lib\Mgg.Collector.psm1` and `src\lib\Mgg.Http.psm1`.
2. It replaces `Invoke-WebRequest`, `Invoke-RestMethod` and `Start-Sleep` by global functions. The HTTP module calls these
   by name for exactly this reason. The fake `Invoke-WebRequest` looks up the requested address in a list of rules
   (`Add-Rule '<regex of the address>' (Ans <status> <body> <headers>)`) and returns the scripted answer; an address no
   rule matches returns 599 and is counted as unexpected.
3. It reads the collector with `Read-MggCollectorFile` (which also validates the header) and runs it with
   `Invoke-MggCollectorItem -Collector $c -Item @{ key = '...'; attempt = 1 } -Context @{ tenant = ...; settings = @{} }`.
4. It checks the returned `outcome`, `error`, `rows` (the rows per table that were written) and `counts`.

Look at the checks `P1` to `P5` (property bag) and `W3`, `W4` (workspaces, paging and throttling) for how to cover the
normal answer, a deleted site (404), a locked site (423), another 4xx (`Fail`), a 403 (`Error`), a long throttling answer
(`Retry`), an empty answer, and a key that is not a URL. The test that checks the unverified details are marked (`G4`)
expects the text `VERIFY ON TENANT` in a collector for every endpoint detail that could not be confirmed without a tenant;
add it where you are guessing.

To run the existing tests (offline, they touch no tenant and no database):

```powershell
pwsh -NoProfile -File tests\Test-Collectors.ps1
pwsh -NoProfile -File tests\Test-Materialize.ps1
```

Each prints `PASS` or `FAIL` per check and a summary line; the exit code is the number of failures. When you add a
collector, add a section to `Test-Collectors.ps1`, and add the new file name to the two lists at the top of that file (the
list that reads the collectors, and the `P4` list if it takes a site URL as key).

## A delta collector

Some services keep track of changes. Microsoft Graph does this for groups and users: the first call to `/groups/delta`
returns every group and ends with an `@odata.deltaLink`. Calling that link later returns only what changed since then. A
collector of shape `delta` uses this. The load is much smaller, and the load of a large tenant stops being a daily
full read.

What the engine adds to a sweep:

- **State.** `$Context.state` is a hashtable that the engine keeps for the feed between runs. The code may change it, for
  example `$Context.state.deltaLink = $link`. The engine saves it only when the load ends `Complete`, in the same
  transaction that completes the load. A failed or partial load leaves the old state, so the next run starts again from
  the old link. Keep the state small: text and numbers.
- **Baseline.** A run that starts with empty state is a baseline load: the collector reads everything. The ledger records
  it (`Load.IsBaseline`). After the first `Complete` load the state is not empty any more, and the next runs are changes.
- **Identity.** The header says which columns identify a row (`identity:`). The engine needs it to find the previous row of
  the same thing. A row without its identity values is an error.
- **Changes are partial.** For an update, Graph returns only the properties that changed, plus `id`. In your row, leave
  out what the service left out. A key that is not in the row means "unchanged": the engine fills the column from the
  previous row of the same identity before it stores the new one. A key that is in the row with `$null` means "set to
  null", and stays null. (This does not apply in a baseline load: there every row is a whole object.)
- **Removals.** `Write-MggRow -Table T -Row $row -Removed` says that this identity is gone. The row is kept (it is
  history) and the `_Current` view leaves the identity out. A removal row may name only the first identity columns: it
  then removes every row that starts with those values.
- **Views.** `<Table>_Current` of a delta table shows, for each identity, the latest row of the `Complete` loads from the
  newest `Complete` baseline load on, unless that row is a removal. A new baseline replaces everything before it: a group
  that is not in the new baseline is gone. Failed and partial loads never show.
- **Start over.** If the service says that the delta link is no longer valid (Graph: HTTP 410, with the error code
  `syncStateNotFound` or `resyncRequired`), call `Reset-MggState`. The engine clears the state and ends this load as
  `Failed` with the log line `reason="delta link expired: next run is a full sync"`. The next run is a baseline.
  `Test-MggDeltaExpired $_` tells you in a `catch` block whether an error is that answer. An operator can do the same by
  hand: the console action `POST /api/feeds/<name>/resync`, or `Clear-MggFeedState` in PowerShell.
- **Paging.** `Get-MggAll -Result $paging` fills `$paging.deltaLink` with the final `@odata.deltaLink` after the last page.
- **Schedule.** A delta feed is due like a sweep: when its newest `Complete` load is older than `cadenceMinutes`. It runs
  in the "sweeps first" group of a pass.

### The example: `collectors\graph-groups.ps1`

The header:

```powershell
<#mgg
name: graph-groups
shape: delta
connector: graph
cadenceMinutes: 1440
tables: Entra_Group, Entra_GroupMember
identity: Entra_Group(id), Entra_GroupMember(groupId, memberId)
permissions: Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application)
#>
param($Item, $Context)
```

The code, in the order it works:

1. It decides where to start: the stored `deltaLink`, or on the first run `/groups/delta?$select=...,members`. With
   `members` in `$select`, the answer carries the membership changes of each group as `members@delta`.
2. `Get-MggAll -Uri $uri -Result $paging -OnPage { ... }` reads every page. For each group object:
   - with `@removed`: write a removal row for the group (`Entra_Group`, `id`) and a removal row for all its members
     (`Entra_GroupMember`, `groupId` only);
   - otherwise copy the properties into a row (names as Graph names them; `@odata.type` becomes `ODataType`; other
     annotations are left out). In a later load, write that row only if the group itself changed. Membership changes alone
     do not need a group row;
   - for each entry of `members@delta` write a row in `Entra_GroupMember` (`groupId`, `memberId`, `ODataType`), with
     `-Removed` when the entry has `@removed`.
3. In a baseline load a group can come on several pages, with more members each time. The engine does not look at earlier
   rows in a baseline load, so the collector merges the appearances of a group itself (a hashtable by `id`) and writes each
   group once at the end. Member rows are complete, so they are written as they come.
4. At the end it stores `$Context.state.deltaLink = $paging.deltaLink`. If the answer had no delta link it throws, so
   nothing is saved.
5. If a call fails with an expired link: `if (Test-MggDeltaExpired $_) { Reset-MggState -Because $_.Exception.Message }`.

**Members of a deleted group.** Graph does not list them when a group is removed. The collector writes one removal row
with the identity `groupId` only, and the view `Entra_GroupMember_Current` leaves out every member row of that group that
is older than the removal. The collector looks up nothing, and a report does not need to join to `Entra_Group_Current`
to hide them. (A join to `Entra_Group_Current` is still the right way to get the group name.) The same trick works for
any table whose identity has more than one column and where a parent can disappear.

### A second example, an outline: `/users/delta`

Not built. The same file would look like this:

```powershell
<#mgg
name: graph-users-delta
shape: delta
connector: graph
cadenceMinutes: 1440
tables: Entra_UserDelta
identity: Entra_UserDelta(id)
#>
param($Item, $Context)
$uri = if ($Context.state.deltaLink) { [string]$Context.state.deltaLink }
       else { '/users/delta?$select=id,userPrincipalName,displayName,accountEnabled,department' }
$paging = @{}
try {
    $null = Get-MggAll -Connector graph -Uri $uri -Result $paging -OnPage {
        param($values)
        foreach ($u in $values) {
            $row = [ordered]@{}
            foreach ($e in $u.GetEnumerator()) { if (-not $e.Key.Contains('@')) { $row[$e.Key] = $e.Value } }
            if ($u.Contains('@removed')) { Write-MggRow -Table Entra_UserDelta -Row ([ordered]@{ id = $u['id'] }) -Removed }
            else { Write-MggRow -Table Entra_UserDelta -Row $row }
        }
    }
}
catch { if (Test-MggDeltaExpired $_) { Reset-MggState -Because $_.Exception.Message } else { throw } }
if (-not $paging.deltaLink) { throw 'no deltaLink in the answer' }
$Context.state.deltaLink = $paging.deltaLink
```

Differences from the groups file: one table and no membership. If the service repeats an object inside a baseline, merge the
appearances as the groups file does.

### Rules for a delta collector

- Never write `$null` for a property the service did not send. Leave the key out. `$null` means "set to null".
- Write what the service returned, as in the other shapes: do not filter.
- Do not keep data in `$Context.state` that you can read again: the state is small and is cleared by a resync.
- A delta collector cannot be tested by running it twice against the same fake answer: give the fake a first answer with a
  delta link and a second answer for that link. `tests\Test-Delta.ps1` does this with a faked Graph.
## Checklist before adding a collector

- The file is `collectors\<name>.ps1` and `name:` in the header is the same.
- The header has all required keys, `permissions:` says what an administrator must grant, `tables:` lists every table.
- Sweep or visit chosen by the question above; a visit has a `keys` query that reads a `_Current` view of a sweep.
- It writes every field the API returned that could matter, not only what one report needs. Filtering is for setup rows and
  views.
- Expected bad answers (deleted, locked, not found, empty) are rows, not exceptions.
- It validates `$Item.key` before any call, and never builds an address from data that did not come from the engine.
- It is read-only. There is no write path in the engine.
- Nothing in the file names a tenant, an organisation, a person or a secret. Tests and examples use `contoso`.
- Anything about the real API that could not be checked is marked `VERIFY ON TENANT` next to the line, and the test file
  checks the marker.
- A section in `tests\Test-Collectors.ps1` covers the normal answer, the expected bad answers and one real failure.
- `Read-MggCollectorFile` accepts the file (the test file does this for you).
- Run it with a small slice first: `pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed <name> -MaxItems 5`
  (a visit feed also needs its sweep to have run once), then look at `-List` and the new `_Current` view.

## A minimal sweep, complete

`collectors\graph-subscribed-skus.ps1`: every licence SKU of the tenant. The header and code were parsed with
`Read-MggCollectorFile` and run once against stand-ins; they were not run against a tenant, and the field names of the
Graph answer (`skuId`, `skuPartNumber`, `consumedUnits`, `prepaidUnits.enabled`) were written from knowledge of the API,
not checked here.

```powershell
<#mgg
name: graph-subscribed-skus
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Graph_SubscribedSku
permissions: Microsoft Graph Organization.Read.All (application)
description: Every licence SKU of the tenant with its unit counts.
#>
param($Item, $Context)

$null = Get-MggAll -Connector graph -Uri '/subscribedSkus' -OnPage {
    param($values)
    foreach ($sku in $values) {
        Write-MggRow -Table Graph_SubscribedSku -Row ([ordered]@{
            SkuId         = $sku['skuId']
            SkuPartNumber = $sku['skuPartNumber']
            ConsumedUnits = $sku['consumedUnits']
            EnabledUnits  = $sku['prepaidUnits']['enabled']
        })
    }
}
```

`$null = Get-MggAll ...` discards the count that `Get-MggAll` returns when `-OnPage` is used. After a run,
`Graph_SubscribedSku_Current` holds the newest complete load.

## A minimal visit, complete

`collectors\spo-site-title.ps1`: the title of the root web of each site collection. It reads its items from the
`Spo_Site_Current` view of the `spo-sites` sweep. Parsed and run against stand-ins as above; not run against a tenant.

```powershell
<#mgg
name: spo-site-title
shape: visit
connector: spo
cadenceMinutes: 10080
tables: Spo_SiteTitle
keys: SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0
permissions: SharePoint Sites.FullControl.All (application)
description: Title of the root web of each site collection. Item key = site URL.
#>
param($Item, $Context)

$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}

$r = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/web?$select=Title' -AllowStatus 404, 423
if ($r.Status -in 404, 423) {
    Write-MggRow -Table Spo_SiteTitle -Row ([ordered]@{
        SiteUrl = $siteUrl; State = $(if ($r.Status -eq 404) { 'Deleted' } else { 'Locked' }); Title = $null })
    return
}
Write-MggRow -Table Spo_SiteTitle -Row ([ordered]@{ SiteUrl = $siteUrl; State = 'Active'; Title = $r.Body['Title'] })
```

This collector shows all the pieces of a visit: validation of the key, one call, the expected bad answers as rows, and a
normal row. The real property bag collector (`collectors\spo-site-propertybag.ps1`) is the same pattern with one more call
and one row per key.

## Guards of the read path

These are the rules a collector meets (tests: `tests\Test-Paging.ps1`, `Test-Shrink.ps1`, `Test-ReadRules.ps1`, `Test-ExoPaging.ps1`, `Test-TimeZone.ps1`).

- **Paging.** A list is read with `Get-MggAll` or `Invoke-MggPaged` (one helper, `src\lib\Mgg.Http.psm1`); a collector never follows a next link by hand (`Test-ReadRules.ps1` fails on one). The helper stops with an
  error on a repeated next link, after `maxEmptyPages` (connector setting, default 25) pages in a row that carry no value but still a next link (the message says a filter may need its property in the `$select` list), and
  looks at the end of the run (`-MaxRuntimeMinutes`) between pages. `-AllowStatus 404 -Result $res` lets the FIRST page answer 404 (`$res.status`, `$res.code`); `$res.hasValue` says the first page held a value list;
  `-MaxValues` caps a list; `-OffsetPaging N` pages by `$top`/`$skip` until an EMPTY page (a short page is no sign of the end). `Invoke-MggApi` refuses an answer that is a bare JSON array unless `-AllowArray`.
- **Select lists.** A Graph list call names exactly the fields the collector lands in `$select`. Where the API has none, a comment `no-select: <reason>` stands above the call (or in the file, for a header-only collector).
- **Key fields.** `Write-MggRow -Require Id, Name` (for a header-only collector the header line `require: id, skuId`): a row without a value in one of them fails the load with a message that names the field and the table.
- **Names that differ only in letter case** inside one JSON object: when a row is rebuilt in an `[ordered]` dictionary use `if ($row.Contains($k)) { Set-MggRowField $row $k $v } else { $row[$k] = $v }`. The first is kept,
  the clash is counted, and the runner writes one WARN per feed (`action=case-clash`, the key and the count).
- **Error codes.** An HTTP error carries the service's own code (Graph `error.code`, SharePoint `odata.error.code`) as `.Code` next to `.Status`; it is stored with the load and the visit item (`ErrorCode`, `ErrorStatus`)
  and logged as `errorCode=`. An allowed 404 gives `$res.code` / `$r.Code`; the NotFound visit rows carry it as `ErrorCode`.
- **Sweeps are checked against their own past** (shrink guard). A sweep load with fewer than `shrinkMinPercent` (the limit of the source: config or console, else the header, else 50; 0 = off) percent of the rows of the previous Complete load, when that had at least
  `shrinkMinRows` (default 20), ends as `Held`: it is not used by the current view, the log and `Feed_Freshness` (`IsHeld`, `Note`, `LastLoadError`) say "this load has N rows, the previous had M, it is held; run again with
  acceptShrink=true for this feed to accept it once". `acceptShrink = true` in the feed's console setting accepts one load and is cleared after it. A first load, a delta baseline and a delta feed are never held. Row counts only.
- **Visit items that keep failing** keep their last good rows. The `<Table>_Current` view of a visit table carries `_AsOfUtc` (when the item was last read well) and `_LastOutcome` (`Done`, `Failed`, `NeverTried`).
  `Feed_Freshness` and `Mgg_PackFreshness` carry `StaleItems`, `OldestStaleAsOfUtc`, `StaleItemDays` and `Note` for the items whose last good read is older than `runner.visitStaleDays` (default 14).
- **Exchange.** Every list is read with `Get-MggExoList` (no error is suppressed: an error that is only written fails the read; the two known paging errors are the named failure "Exchange paging failure; this module release may
  not page bulk lists"). The older session-style bulk cmdlets are compared with the count of the REST recipient cmdlet for the same types (exactly one page, or far fewer than that count, fails; under one page is logged as
  `not proven (fewer than one page)`, never as ok). Settings of a feed: `exoCountCheck` (default true), `exoAcceptExactPage` (default false). Config `exo.moduleVersion` pins a version (imported before the connect call and
  read back; a different loaded version is an error), `exo.testedVersions` lists the versions the collectors were checked against (default `3.9.0`; any other is a WARN naming both), `exo.strictVersion` makes that a refusal.
  The dates of Exchange cmdlets: Utc stays, Local is converted, Unspecified is UTC only where the header says `sourceTime: utc` (VERIFY ON TENANT), else refused.