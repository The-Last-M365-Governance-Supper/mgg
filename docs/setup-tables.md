# Setup tables: your own files as tables

Some things a report needs are not in the tenant. A list of product names and categories, prices, an agreed baseline, thresholds,
a list of exceptions: somebody keeps these in a file. Put the file in a folder and the engine keeps a table in step with it, so
a view can join it to the landed data.

## Engine setup tables

Besides the tables a pack declares (`reports\<pack>\setup-tables.txt`), the engine makes ten empty at every install of any report (and in a new store): `Setup_AttributeMeaning` (what the organisation says an attribute column of people or mailboxes means: written by the console, `docs\console.md`, "Setup: proposals"), `Setup_Entity`, `Setup_EntityMap`, `Setup_EntityException`, `Setup_EntitySetting`, `Setup_EntityContact` (the focal point of an entity or of an entity group for notifications: `Entity`, `EntityGroup`, `Role`, `Address`, `DecidedBy`, `DecidedOn`; it wins over `notify\recipients.json`, `docs\notifications.md`), `Setup_DoNotDelete`, `Setup_Exception`, `Setup_FindingSetting` and `Setup_Glossary` (the list of accounts exempt from a clean-up: `Kind`, `Value`, `Scope`, `RequestedByEntity`, `Reason`, `Reference`, `DecidedBy`, `DecidedOn`, `ReviewOn`; read first by the licences pack, columns in `docs\grafana-licences.md`) (declared in `reports\engine\setup-tables.txt`, examples in `reports\engine\setup-tables\`). `Setup_Glossary` (`Term`, `Means`, `Example`, `Scope`, `DecidedBy`, `DecidedOn`) holds the organisation's own words for things; the ask server (`docs\ask.md`) answers `mgg_explain` from it, and a term it does not hold, it says it does not know. The entity tables hold the entity dimension: which organisational unit each user and group belongs to (`docs\entity-dimension.md`). The packs that read them list them again in their own `setup-tables.txt`, so their kept tables go stale when you load a new file.

**`Exception.csv` and `FindingSetting.csv`** belong to the findings loop (`docs\reports.md`, "The findings loop"). `Setup_Exception` is the one list of accepted findings for every pack: `Pack`, `Rule` (or `*`), `Kind` (`ObjectKey` or `NamePattern`, the way `Setup_DoNotDelete` has kinds), `ObjectKey`, `Reason` and `ApprovedBy` (both required), `DecidedOn`, `EndsOn` (required unless the setting `ExceptionMayBeOpenEnded` is 1), `Cost` and `Currency` (optional), `Note`. The file needs all eleven columns in its header; a row with a missing reason, approver or end date, or with an end date that is not `yyyy-mm-dd`, refuses the whole file at load (exit code 2, the rows named, nothing loaded, the last good list stays). `Setup_FindingSetting` (`Setting`, `Value`) holds `StaleAfterCadences` (2), `GuardRisePercent` (50), `GuardMinChange` (100), `ExceptionMayBeOpenEnded` (0), `FixTimeWindowDays` (180) and `ClosedKeepDays` (730); it is loaded before the other files, so a setting is in force for the exception list of the same run. Examples: `reports\engine\setup-tables\Exception.example.csv` and `FindingSetting.example.csv`.

**The pivot and the keys not yet in it.** The `PropertySetup` rows (`SetupName`, `Source`, `PropertyKey`, `OutputName`, `Enabled`) say which keys of a pivot source become columns of its wide view; only enabled rows do. The console's Setup page profiles every other key of the source and proposes at most ten of them, setting the rest aside with a reason (`docs\console.md`, "Setup: proposals"). An answer "not now" or "never" is kept as a row of the set `console-later` or `console-never` with `Enabled = 0`: it is no column, it is not in `Setup_*` files, and a CSV import never deletes it (an import only deletes rows of the sets it names).

**`observe` in a rule table.** The `Enabled` column of every pack's rule table (`Setup_AppRule`, `Setup_GroupRule`, `Setup_IdentityRule`, `Setup_LicenceRule`, `Setup_RetentionRule`, `Setup_RoomRule`, `Setup_ServiceRule`, `Setup_SiteRule`) takes `observe` beside the words for on and off: the rule is evaluated and its findings are recorded and counted, but are not in the open list. The rule view shows it as `Mode`.

## How it works

1. Save the file as CSV in `<config dir>\setup-tables\` (next to your `mgg.json`). Another folder: `paths.setupTables` in the config.
2. The next run loads it before the first feed. `ProductCatalogue.csv` becomes the table `Setup_ProductCatalogue`.
3. Write a view over it and put the view into the store (`docs\reports.md`).

```
<config dir>\
  mgg.json
  setup-tables\
    ProductCatalogue.csv      ->  Setup_ProductCatalogue
    GroupBaseline.csv         ->  Setup_GroupBaseline
```

The folder is git-ignored by default: these files are the deployment's own.

## The file

- CSV, UTF-8, comma separated, with a header line. A byte order mark is fine. Quotes as in any CSV: `"Contoso, Extra"`.
- The file name without `.csv` becomes the table name after `Setup_`. It must be a plain name: letters, digits, underscore,
  starting with a letter.
- Column names come from the header line as they are. A name with a space works and is written in square brackets in SQL:
  `[Product name]`.
- Every column is text. A number stays the text that was in the file; cast it in the view when you need arithmetic
  (`CAST(Price AS REAL)`).
- An empty cell is NULL. An empty line is skipped. A file with only the header line gives an empty table.

## Example: product names for licences

`reports\licences\setup-tables\LicenceProduct.example.csv` is a starter mapping of `SkuPartNumber` to the product display name for the common Microsoft 365 licences (`Setup_LicenceProduct`; copy it to `<config dir>\setup-tables\LicenceProduct.csv`). The names are those of Microsoft's published reference "Product names and service plan identifiers for licensing" (Microsoft Learn), and only pairs that are certain are in it. Microsoft renames products from time to time (Azure AD Premium became Microsoft Entra ID, Teams Phone was Phone System), so the file is yours to keep up to date: add the part numbers of your tenant, correct a name that has changed. A part number with no row is shown as the part number, and `Licence_Product.ProductNameSource` says `Part number` instead of `Mapping`. The file has no comment line (a setup file is plain CSV, the first line is the header), so this note is the place for it.

**Control.csv (apps pack).** The controls of the apps report as data, not as claims: ControlKey, Title, Requirement (one sentence), Reference (free text: your own reference to the standard or policy you answer to; the column is not called References because that is a reserved word in SQL), DecidedByRule (a rule of the pack, for example `NOOWNER`) or DecidedByMeasure (a flag column of App_Usage, for example CredentialExpired), and Pack (`apps`, or empty). The example `reports\apps\setup-tables\Control.example.csv` has three invented generic controls and **no clause number of any real framework**: write your own references. App_Control reads the table: per control, how many of this tenant's objects comply, how many were judged, the share (cut to one decimal, 100 only when everything complies), the date of the data and the fixed note indicative, not an audit attestation. Copy the example to `<config dir>\setup-tables\Control.csv` and edit it.

## A pack that adds a column to its table

A pack declares the columns of its setup table (`setup-tables.txt`). The file replaces the table with the columns of its own header, so a file written before the pack gained an optional column lacks it, and the views that read it are not readable until the header has the column (the installer names it). Since the installer adds a declared column to a setup table that exists (empty), the views stay readable after an install; the next import of the file still replaces the table with the columns of its header, so add the new header columns, cells empty, to your file as well. The apps pack did this with `PermissionClass` (Tier, WhatItAllows, Kind).

## The file is the whole truth

The table is replaced by the file, in one transaction, every time the file's content changes. A row taken out of the file is a row
gone from the table; a column added to the file is a column added to the table. A file that has not changed is not loaded again.

Deleting the file does not delete the table. Drop it yourself if it should go.

There is no history: the table holds what the file says now. If you need to know what the baseline was last month, keep dated
files (`GroupBaseline_2026_01.csv`) or put a date column in the file.

## When a file is wrong

The run stops before any feed starts, with exit code 2 and a line that names the file:

```
ERROR stop exit=2 reason="setup table: Setup table file ...\Prices.csv: column 'Part' is in the header line twice."
```

The table from the last good file stays as it was. Refused: a file name that is not a plain name, an empty file, a column without
a name, the same column name twice (case is ignored), a column name with `[`, `]` or a quote, more than 200 columns.

## Using it in a view

```sql
DROP VIEW IF EXISTS Licence_PoolByCategory;
CREATE VIEW Licence_PoolByCategory AS
SELECT
    p.SkuPartNumber,
    COALESCE(c.[Product name], p.SkuPartNumber) AS Product,
    COALESCE(c.Category, 'Unknown')             AS Category,   -- a product that is not in the file stays visible
    p.EnabledUnits, p.ConsumedUnits
FROM Licence_Pool p
LEFT JOIN Setup_ProductCatalogue c ON c.[String ID] = p.SkuPartNumber COLLATE NOCASE;
```

Join with `LEFT JOIN` and give the missing case a name. A row that has no match in your file is usually the finding, not noise.

## What this is not

- Not a place for rules as code. The table holds your values; the comparison is written in a view.
- Not the dimension rules. Grouping objects by department, company or country has its own file (`docs\dimension-rules.md`).
- Not for tenant data. What can be read from the tenant belongs in a collector.
