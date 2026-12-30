# Example: the SharePoint site property bag

This page is for a SharePoint administrator who has not seen this project before.

## What the example shows

Every SharePoint site has a property bag: a list of name and value pairs that SharePoint itself, other products and
administrators store on the site. This example visits every site of the tenant, writes every key and every value of that
bag to a table without judging them, and then shows the keys you care about as one row per site and one column per key.
Which keys you care about is a list in a CSV file, not code: two tenants with different keys differ only in that file.

## The chain

```
spo-sites (sweep, daily)           Graph /sites/getAllSites
        |  writes one row per site collection
        v
Spo_Site  ->  Spo_Site_Current                 newest complete load of the sweep
        |  the "keys" query of the visit collector reads this view
        v
spo-site-propertybag (visit, weekly)           one call pair per site, SharePoint REST
        |  writes every key and value of the root web property bag
        v
Spo_SitePropertyBag  (landing table, everything)
Spo_SitePropertyBagVisit  (one row per site: Active, Deleted or Locked)
        |
        v
Spo_SitePropertyBag_Current                    per site, the rows of its last successful visit
        |  filtered and pivoted by the setup rows
        v
PropertySetup (rows loaded from CSV files)  ->  Spo_SitePropertyBag_Wide   one row per site, one column per setup row
        |
        v
the report (reads only Spo_SitePropertyBag_Wide)
```

The engine creates the `_Current` views and the wide view. You do not write any SQL for them.

## Prerequisites

- The app registration used by the project needs the application permission
  **SharePoint `Sites.FullControl.All`**, on the SharePoint resource (not Microsoft Graph). This is what the header of
  `collectors\spo-site-propertybag.ps1` states in its `permissions:` line. Reading `/_api/web/AllProperties` of every site
  with an app-only token needs this permission; the project's position is that SharePoint offers no narrower application
  permission for it. That statement cannot be checked offline, see "What is unverified".
- The site list comes from `spo-sites`, which needs **Microsoft Graph `Sites.Read.All`** (application).
- SharePoint accepts app-only tokens only when the app authenticates with a certificate, so `auth` in the config uses a
  `thumbprint` (or `pfxPath` and `pfxPasswordEnv`). No secret is stored in the repository or written to a log.
- Config values in `config\mgg.json` (copy `config\mgg.example.json`): `tenantName` (the part before `.sharepoint.com`,
  for example `contoso`), `auth` (`tenantId`, `clientId` and the certificate), `database` (the SQLite file), and the
  `pivots` entry shown in the template. The `connectors.spo` block (retries, backoff, throttle limits) is optional; the
  template carries sensible values.

## The collector

The file is `collectors\spo-site-propertybag.ps1`. Nothing has to be registered: the runner reads every `*.ps1` in
`collectors\` at the start of each run.

### The header

```
<#mgg
name: spo-site-propertybag
shape: visit
connector: spo
cadenceMinutes: 10080
tables: Spo_SitePropertyBag, Spo_SitePropertyBagVisit
keys: SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
description: Root web property bag of a site collection: every key and value, one row each. Item key = site URL.
#>
```

| Key | Meaning here |
|---|---|
| `name` | The feed name. Must equal the file name without `.ps1`. Used with `-Feed`. |
| `shape: visit` | The collector runs once per item (here: once per site), not once per load. |
| `connector: spo` | Calls go through the SharePoint connector: the token is requested for the host of the site being visited, and throttling and retry rules of `connectors.spo` apply. |
| `cadenceMinutes: 10080` | Every site is visited again after seven days. |
| `tables` | The only tables this collector may write. Writing any other table is an error. |
| `keys` | One SELECT that returns a column `ItemKey`. See below. |
| `maxAttempts: 3` | A site that fails with an `Error` is tried up to three times, then parked until its next cycle. |
| `permissions`, `description` | Documentation only. |

### Where the sites come from

Before each visit pass the runner runs the `keys` query and gives the result to the item list: a new URL becomes a queued
item that is due immediately, a URL that the query no longer returns is marked as gone and disappears from the `_Current`
views. The query reads `Spo_Site_Current`, the view over the newest complete load of the `spo-sites` sweep, and leaves out
personal sites (OneDrive). If `spo-sites` has never run, the table does not exist yet; the runner then logs `waiting` and
tries again on the next pass. Sweeps always run before visits within one pass.

### What one visit does

For one site URL the code does this, in order:

1. It checks that the key looks like `https://<name>.sharepoint.com/...`. If not, the item ends with `Fail` and no call is
   made.
2. It calls `GET <site>/_api/site?$select=Id,GroupId`. This returns the site collection id and, for a Microsoft 365 group
   site, the group id. Both are written in lower case; an empty or all-zero group id becomes NULL.
3. It calls `GET <site>/_api/web/AllProperties`. The answer is one JSON object whose members are the property bag keys.
   Members whose name starts with `odata.` or `@odata.` are protocol annotations and are skipped.
4. It writes one row per key to `Spo_SitePropertyBag`, sorted by key, and one row to `Spo_SitePropertyBagVisit`.

Rows written to `Spo_SitePropertyBag`:

| Column | Content |
|---|---|
| `SiteId`, `SiteUrl` | The site collection id (lower case) and the URL without trailing slash. |
| `PropertyKey` | The key, decoded (see below). |
| `PropertyKeyRaw` | The key exactly as SharePoint returned it. |
| `PropertyValue` | The value as text. Numbers are written as invariant text, booleans as `true` / `false`, dates as ISO 8601 UTC, objects and arrays as compact JSON, and a null stays NULL. |

The engine adds the columns `_RowId`, `_LoadId`, `_ItemKey` and `_CollectedUtc` to every landing table.

Row written to `Spo_SitePropertyBagVisit`: `SiteId`, `SiteUrl`, `State`, `GroupId`, `KeyCount`. For a normal site `State` is
`Active` and `KeyCount` is the number of keys written (0 for an empty bag).

### A deleted or locked site

SharePoint answers `404` for a site that no longer exists and `423` for a locked site. The collector asks for the site
with `-AllowStatus 404, 423`, so these are not failures: it writes one visit row with `State = 'Deleted'` or
`State = 'Locked'`, `SiteId` and `KeyCount` NULL, and no property rows. The item counts as `Done`. Any other 4xx answer
(for example `410`) ends the item with `Fail`; a `403` or a server error is retried by the connector and then ends the
item with `Error`; a throttling answer with a long wait ends it with `Retry`. In all of these cases no row of that visit is
kept.

### Encoded key names

SharePoint returns the property bag keys in an encoded form: an underscore is written `_x005f_`, a space `_x0020_`, and a
name that could not start a JSON member name (the test data has `OData__x005f_hidden` for a key `_hidden`) gets the prefix
`OData_`. `PropertyKey` is the decoded name (the prefix
`OData_` is removed and every `_xHHHH_` is replaced by its character); `PropertyKeyRaw` keeps what SharePoint sent. Example
from the tests: the raw name `Custom_x005f_Setting_x005f_1` becomes the key `Custom_Setting_1`. Setup rows are matched
against the decoded `PropertyKey`, so write the keys in the CSV in their normal form. The match ignores case.

## The setup: which keys become columns

### The CSV format

A setup file has the header `SetupName,Source,PropertyKey,OutputName`, one row per column of the wide view.

| Column | Meaning |
|---|---|
| `SetupName` | A label for yourself (`standard`, `contoso`). It has no effect on the result. |
| `Source` | What the row applies to. For this example always `spo-propertybag`. It must match `setupSource` in the pivot entry of the config. |
| `PropertyKey` | The decoded property bag key to look for. Case-insensitive. |
| `OutputName` | The column name in the wide view. Letters, digits and underscore only, starting with a letter, at most 61 characters. Must be unique in the view and must not be `SiteId` or `SiteUrl`. |

Empty lines are ignored. The file is UTF-8 without a byte order mark.

### The shipped file

`setups\propertybag.standard.csv` ships with the product and holds 29 standard Microsoft keys (group, retention policy,
Project Web App and similar, for example `GroupId`, `dlc_sitehaspolicy`, `NoCrawl`, `SiteClosed`). It contains no
keys of any particular organisation. Do not edit it; a product update replaces it.

### Adding your own keys

Create a file with any name ending in `.csv` in `config\setups\`, next to your `config\mgg.json` (the folder is
`<folder of the config file>\setups`, or `paths.deploymentSetups` in the config). It is not committed. The runner imports
the product's files first and then yours, so a row of yours with the same `Source` and `PropertyKey` as a shipped row
replaces the shipped row (the new `OutputName` and `SetupName` win).

Worked example, `config\setups\contoso.csv`, with three invented keys:

```
SetupName,Source,PropertyKey,OutputName
contoso,spo-propertybag,Contoso_Classification,Classification
contoso,spo-propertybag,Contoso_CostCenter,CostCenter
contoso,spo-propertybag,Contoso_ReviewDate,ReviewDate
```

### The view that is generated

This is the text `Get-MggPivotSql` produces for exactly these three rows (it was generated by calling the function
offline; the runner prints nothing like it, it runs it against the database):

```sql
DROP VIEW IF EXISTS "Spo_SitePropertyBag_Wide";
CREATE VIEW "Spo_SitePropertyBag_Wide" AS
SELECT
    "SiteId", "SiteUrl",
    MAX(CASE WHEN "PropertyKey" = 'Contoso_Classification' COLLATE NOCASE THEN "PropertyValue" END) AS "Classification",
    MAX(CASE WHEN "PropertyKey" = 'Contoso_CostCenter' COLLATE NOCASE THEN "PropertyValue" END) AS "CostCenter",
    MAX(CASE WHEN "PropertyKey" = 'Contoso_ReviewDate' COLLATE NOCASE THEN "PropertyValue" END) AS "ReviewDate"
FROM "Spo_SitePropertyBag_Current"
GROUP BY "SiteId", "SiteUrl";
```

In a real run the view also contains the columns of the 29 standard keys, and the columns are ordered by `OutputName`.
A site that does not have a key gets NULL in that column. Keys that are not in the setup do not appear in this view at all;
they stay in the landing table.

To see the exact text for your own setup without a database, load the module and call the function with the rows of your
CSV (this changes nothing):

```powershell
Import-Module src\lib\Mgg.Materialize.psm1
$rows = Import-Csv config\setups\contoso.csv
Get-MggPivotSql -ViewName Spo_SitePropertyBag_Wide -SourceTable Spo_SitePropertyBag_Current `
    -KeyColumns SiteId, SiteUrl -NameColumn PropertyKey -ValueColumn PropertyValue -Setup $rows
```

### What happens when you add or remove a row

No code changes. Each run of `src\Invoke-Mgg.ps1` does this, in this order: it reads the collectors, imports the CSV files
into the `PropertySetup` table (an upsert on `Source` and `PropertyKey`), runs the feeds that are due, and then, at the end
of every pass, regenerates every view listed under `pivots` in the config from the enabled `PropertySetup` rows. The
regeneration happens even when no feed was due. The log line is `pivot view=Spo_SitePropertyBag_Wide ... result=created`
(or `result=waiting` while `Spo_SitePropertyBag_Current` does not exist yet).

- **Add a row**: save the CSV, start the runner. The new column appears at the end of that run, and it is filled
  immediately from data already collected, because the landing table holds every key. No site is visited again for this.
- **Change an `OutputName`**: same, the column is renamed.
- **Remove a row**: delete the line from the CSV and start the runner. A CSV file is the whole truth for every
  `SetupName` and `Source` pair it names: a row of that pair that is no longer in the file is deleted from
  `PropertySetup`, and the column is gone at the end of that run. Two consequences: a `SetupName` belongs to one file
  (two files sharing a name would delete each other's rows), and a file that no longer names a pair at all (an emptied
  or deleted file) removes nothing. To switch a column off without touching the file, set `Enabled = 0` on its row;
  the import keeps that value.
- **In `-Loop` mode** the CSV files are read only when the runner starts. A changed CSV needs a restart of the loop; the
  view regeneration itself happens after every pass.
- **A mistake in a setup file**: a CSV with a missing column, a missing `PropertyKey` or an invalid `OutputName` stops the
  run at the start with exit code 2 and imports nothing from that file. Two setup rows with the same `OutputName` fail the
  view generation: the pivot logs an `ERROR`, the previous view stays in place and the exit code is 1.

## How to run

All commands run from any folder; `-ConfigPath` defaults to `config\mgg.json` of the repository.

Only these two feeds, now, due or not:

```powershell
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed spo-sites,spo-site-propertybag
```

`-Feed` runs the named feeds even if they are not due and skips all others. Without `-Feed`, every enabled feed that is due
runs. The `pivots` are regenerated in either case. The first run needs `spo-sites` before the property bag feed can find
any site; listing both in one command is enough, because sweeps run first.

A slice, for a first test on a few sites:

```powershell
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed spo-sites,spo-site-propertybag -MaxItems 20
```

`-MaxItems` limits the visit items per feed per pass (default `runner.maxItemsPerPass`, 500). Items that were never visited
are due first, so repeating the same command takes the next never-visited sites, until every site has been visited once.
After that, `-Feed` makes every site due again and the same first sites come up again; a run without `-Feed` only takes
the items whose week is over. `-MaxRuntimeMinutes <n>` stops starting new items after n minutes.

Progress and freshness without running anything:

```powershell
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List
```

This prints `Feed_Freshness` and `Visit_Freshness`. The same views can be queried directly:

```sql
SELECT Feed, LastCompleteStartedUtc, AgeMinutes, IsStale, "Rows", LastLoadStatus, LastLoadError FROM Feed_Freshness;
SELECT * FROM Visit_Freshness;
```

- `Feed_Freshness.IsStale` is 1 when the newest `Complete` load is older than twice the cadence, or there is none. A visit
  load is `Partial` when at least one item ended with `Error`, and a `Partial` load does not count as `Complete`.
- `Visit_Freshness` shows, for the property bag feed, how many sites are present, done, queued, failed, parked and never
  visited, and the oldest successful visit. A `Complete` load in `Feed_Freshness` only means that one pass finished without
  errors, not that every site has been visited; `ItemsNeverSucceeded` and `OldestSuccessUtc` tell that.

Queries against the data (SQLite):

```sql
-- the keys of one site, everything that was collected
SELECT PropertyKey, PropertyKeyRaw, PropertyValue
FROM Spo_SitePropertyBag_Current
WHERE SiteUrl = 'https://contoso.sharepoint.com/sites/example'
ORDER BY PropertyKey;

-- how many sites carry each key, most common first
SELECT PropertyKey, COUNT(DISTINCT SiteId) AS Sites
FROM Spo_SitePropertyBag_Current
GROUP BY PropertyKey
ORDER BY Sites DESC, PropertyKey;

-- deleted and locked sites of the last visits
SELECT SiteUrl, State FROM Spo_SitePropertyBagVisit_Current WHERE State <> 'Active';

-- the report: sites with a classification, joined to the site list
SELECT w.SiteUrl, s.DisplayName, w.Classification, w.CostCenter
FROM Spo_SitePropertyBag_Wide AS w
LEFT JOIN Spo_Site_Current AS s ON s.SiteId = w.SiteId
WHERE w.Classification IS NOT NULL;
```

### Finding keys that exist in the tenant but are not in the setup yet

```sql
SELECT b.PropertyKey, COUNT(DISTINCT b.SiteId) AS Sites
FROM Spo_SitePropertyBag_Current AS b
WHERE NOT EXISTS (
    SELECT 1 FROM PropertySetup AS s
    WHERE s.Source = 'spo-propertybag' AND s.Enabled = 1
      AND s.PropertyKey = b.PropertyKey COLLATE NOCASE)
GROUP BY b.PropertyKey
ORDER BY Sites DESC, b.PropertyKey;
```

Run it after a full pass of visits. Each result is a candidate for a row in your CSV file. The query was run against a small
in-memory SQLite database with invented rows to check its logic; it was not run against a real store.

## Sensitivity

`Spo_SitePropertyBag` and its `_Current` view hold every value of every key, including values that other products and
other administrators stored in the property bag. Some of those values can be sensitive (identifiers, URLs, settings of
third-party tools). Treat the landing table and its `_Current` view like the database itself: restrict who may read the
SQLite file or its exports, and point the report only at `Spo_SitePropertyBag_Wide`, which shows nothing but the keys you
listed. Do not put a key in the setup unless you are willing to show its value in the report.

## Reusing the pattern for another name/value source

The pivot generator knows nothing about SharePoint. It needs a source table or view with rows of the form
(key columns, a name column, a value column) and setup rows for a `Source` label. The `pivots` array in the config
accepts any number of entries:

```json
"pivots": [
  {
    "view": "Spo_SitePropertyBag_Wide",
    "sourceTable": "Spo_SitePropertyBag_Current",
    "keyColumns": ["SiteId", "SiteUrl"],
    "nameColumn": "PropertyKey",
    "valueColumn": "PropertyValue",
    "setupSource": "spo-propertybag"
  },
  {
    "view": "Example_Settings_Wide",
    "sourceTable": "Example_Setting_Current",
    "keyColumns": ["ObjectId"],
    "nameColumn": "SettingName",
    "valueColumn": "SettingValue",
    "setupSource": "example-settings"
  }
]
```

For a second source you need three things: a collector that writes name and value rows (see
`docs\writing-a-collector.md`), a setup CSV whose `Source` column is `example-settings`, and the `pivots` entry above. All
identifiers (`view`, `sourceTable`, the column names, `OutputName`) must match `^[A-Za-z][A-Za-z0-9_]{0,60}$`; the view name
must differ from the source table; a key column cannot also be an `OutputName`. The source may be a view, so a name/value
list stored as columns can first be unpivoted in a view of your own. If the source does not exist yet the pivot logs
`result=waiting` and is skipped.

## What is unverified

- The collector contains the marker `VERIFY ON TENANT` at the call of `/_api/web/AllProperties`: that the answer is one flat
  JSON object, that member names are OData-encoded as described above, and which names get the `OData_` prefix. The tests use an invented answer of that shape. The same marker is in `spo-sites` (the
  `getAllSites` parameters, and that a multi-geo tenant is answered per geography).
- That `Sites.FullControl.All` is the narrowest application permission that works for `/_api/web/AllProperties` is the
  project's assumption, not checked here.
