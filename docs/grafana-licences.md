# Grafana dashboards: licences

`reports\licences\grafana\` holds the eight Grafana dashboards over the views of the licences report. It shows the licence pool,
what the licensing groups ask for, how licences were assigned, and assignment errors. The engine only collects; the dashboard
only reads views.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Written to dashboard schema version 39. The dashboard as a whole has not been rendered in Grafana yet (only its Look-up page was seen). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin the dashboard needs. |
| Licences report views in the store | `reports\licences\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report licences` |
| Feeds | `graph-licenses`, `graph-user-licenses`, `graph-licensing-groups`, `graph-users` | Each with at least one complete load. |

## The data source

Point an SQLite data source at the store file. The console's Set up (step 9, `docs\console.md`) shows these settings with copy buttons. Path options:

```
_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)
```

- `query_only(1)`: no query can write to the store (the connection refuses every statement that changes data). Use this and **not** `mode=ro`: a strictly read-only connection cannot recover a WAL and fails with "database is locked (261)". The account Grafana runs as needs read access to the store file and write access to the store's folder (SQLite creates the `-shm` and `-wal` side files there); `grafana\README.md` has the reasoning and what the engine does on its side.
- `busy_timeout(10000)`: a panel waits up to ten seconds for a lock instead of failing at once.
- `temp_store(2)`: SQLite keeps temporary data in memory. **Without it the plugin fails on larger queries with "unable to open database file (14)"**: it cannot create temporary files, and several report views use `MATERIALIZED` subqueries, which SQLite otherwise writes to a temporary file; the panels show "No data".
- Not `immutable=1` for a store a runner writes to (it switches locking off); only for a read-only copy.
Turnkey install (a provisioned data source and dashboards, and a demo store with invented data): `grafana\README.md`. Provisioned, the data source looks like this (`provisioning\datasources\mgg.yaml`):

```yaml
apiVersion: 1
datasources:
  - name: mgg
    uid: mgg-sqlite
    type: frser-sqlite-datasource
    access: proxy
    editable: false
    jsonData:
      path: C:/mgg/store/mgg.db
      pathPrefix: "file:"
      pathOptions: "_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)"
```

## Import

1. In Grafana: **Dashboards** > **New** > **Import**, upload each of the eight `licences-*.json` files, and import.
2. At the top of the dashboard, pick the SQLite data source in **Data source**. The dashboard holds no data source uid of its own,
   so the same file works with any SQLite data source; with only one, it is picked on its own.

To provision it instead, copy the file into the folder a dashboard provider reads. The data source variable works there too.

## Variables

| Variable | What it does |
|---|---|
| `ds` (Data source) | Which SQLite data source the panels read. |
| `licence` (Licence) | Licences to show, by `SkuPartNumber`. Multi-select, default All. Filters the charts and tables, except the groups chart and the department panels; the tiles always show the whole tenant. |

## The page dashboards (one per question)

`reports\licences\grafana\` has eight dashboards, one per page (the former single-screen `licences.json` was removed: every panel of it is on one of the eight). Each is
tagged `mgg-licences` and carries a dashboard link by that tag, shown as a strip across the top, that keeps the time range and the
variables. Each carries only the variables its page needs, and all of them start with `Licence class` and `Licence` (see below). The strip lists the pages alphabetically, so the titles start with a
number to keep them in order.

| Dashboard (file, uid) | Question | Variables | Panels | Views |
|---|---|---|---|---|
| 1 Overview (`licences-overview.json`, `mgg-lic-overview`) | Where do we stand today? | Licence class, Licence | Header band and Data as of; two large tiles (consumed units with its history line, licensed users); licensing groups, direct users, shortfall and assignment errors (the last two coloured as status); two money tiles (unused spend per year, reclaimable per year, one tile per currency); six seat-usage gauges; assignment path per licence (stacked bars); path and class donuts; largest departments (bars, click opens Look-up); consumed units over time; one "Needs attention" table (the action list) | `Licence_Demand`, `Licence_Pool`, `Licence_Class`, `Licence_Assignment`, `Licence_Group`, `Licence_AssignmentError`, `Licence_PoolHistory`, `Licence_PathSummary`, `Licence_Department`, `Licence_Reclaim`, `Licence_Cost`, `Licence_ReclaimCost`, `Licence_Action` |
| 2 Pool (`licences-pool.json`, `mgg-lic-pool`) | Which licences are full, and which have units left? | Licence | Cards: licences, full, nearly full, shortfall; licence pool table (fill gauge, unused money per year); unused units; purchased and consumed over time; unused spend by licence (bars); first seen (table); runway (table) | `Licence_Pool`, `Licence_Demand`, `Licence_PoolHistory`, `Licence_Cost`, `Licence_FirstSeen`, `Licence_Runway` |
| 3 Reclaim (`licences-reclaim.json`, `mgg-lic-reclaim`) | Which licences could be taken back? | Licence, Department, Reclaim state | Cards (certain candidates, kept, tidy-ups, not checked, saving per year (certain only), then check first, possible per year after checking, attention, name hints); by licence and state (stacked bars); by department (links to Look-up); rows by department, licence and reason (with money per year, and the possible value of Check-first rows apart); two licences of one family (table); per-user table (with price and whether the seat is freed); a card with the reclaimable money per year | `Licence_Reclaim`, `Licence_FamilyOverlap`, `Licence_FamilyRule` |
| 4 Look-up (`licences-lookup.json`, `mgg-lic-lookup`) | Which department or person holds which licence? | Licence class, Licence, Department, Assignment path, User search | Cards; departments and their licences (nested table: expand a department; links set the filters below); users and their licences (first 1,000, with the total shown above it); wide department-by-licence matrix in a collapsed row | `Licence_Assignment` |
| 5 Routes (`licences-routes.json`, `mgg-lic-routes`) | Through a group or directly? | Licence | Cards; path donut; path per licence; departments with direct share (drill to Look-up); bars per licensing group; licence table (drill to Look-up) | `Licence_PathSummary`, `Licence_Department`, `Licence_Group` |
| 6 Failures (`licences-failures.json`, `mgg-lic-failures`) | Which assignments did not work, and why? | Licence, Error type | Cards; errors by type; errors by group and licence; what each error means and what to do (table); what fixes it (text); failing assignments (with problem and fix) | `Licence_AssignmentError`, `Licence_Group`, `Licence_ErrorHelp` |
| 7 Groups (`licences-groups.json`, `mgg-lic-groups`) | What does each group hand out, and who differs from the baseline? | Licence, Drift kind | Cards (with drift); groups table; service plans switched off; drift per licence (click to list the users); drift users | `Licence_Group`, `Licence_GroupPlan`, `Licence_Drift` |
| 8 Change log (`licences-changes.json`, `mgg-lic-changes`) | What moved between loads? | Licence | Cards; pool size over time; pool changes between loads; who gained or lost a licence (per licence and per user) | `Licence_PoolHistory`, `Licence_PoolChange`, `Licence_UserChange` |

Every page has a one-line question as the dashboard description and as a slim text panel, and a Data as of card. The cards of a page
follow its variables (the Overview cards always show the whole tenant). Grafana has no decomposition tree: the drill is a table or
bar whose department or licence links to the Look-up dashboard with that value already chosen.

### Import

1. **Dashboards** > **New** > **Import**, upload each `licences-*.json` (or all eight at once through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page. The strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-licences`, so it appears as soon as the eight are imported.

Every query was run against a fixture store (`tests\Test-Report.ps1`). The Look-up page has been seen in Grafana 13.4; the nested table, the collapsed row and the matrix colours of this version have not been rendered yet.

### Licence class: free and paid

Every page has a `Licence class` variable before `Licence`. `Licence` is chained to it: its list holds the licences of the selected
classes, so `Licence = All` means all licences of those classes. Panels with a licence dimension follow the class through that list;
the strip and every data link carry it. Not affected by the class, because they have no licence dimension: the largest-departments
bars (Overview) and the department drill table (Routes), both from `Licence_Department`, and Loads kept (Change log). 

The class comes from `Licence_Class` (one row per licence: `SkuId`, `SkuPartNumber`, `Class`, `Source`):

- **Your file wins.** `setup-tables\LicenceClass.csv` becomes `Setup_LicenceClass` (columns `SkuPartNumber`, `Class`; part number case
  ignored). The class is free text: add your own (`Add-on`, `Trial`) and it appears in the dropdown. The installer creates the table
  empty when it is missing (`reports\licences\setup-tables.txt`). An example: `reports\licences\setup-tables\LicenceClass.example.csv`
  (public part numbers, not a statement of what you own).
- **Default rule, when there is no row:** `Free` when the upper-case part number contains FREE, VIRAL, TRIAL, EXPLORATORY, DEVELOPER,
  PREVIEW or PRIVPREV, ends in `_IW`, or is one of POWER_BI_STANDARD, STREAM, MICROSOFT_BUSINESS_CENTER, WINDOWS_STORE,
  RIGHTSMANAGEMENT_ADHOC, AAD_BASIC, POWERAPPS_DEV; otherwise `Paid`. It is a guess from Microsoft's public product names: check it and
  correct it in the file. Licences with very large unit counts that are still `Paid` by default (for example form or capacity offers)
  are the usual ones to map.

### Look-up: the expandable matrix

"Departments and their licences" is a table with nested rows (transformation "Group to nested tables", id `groupToNestedTable`):
one row per department with licensed users, assignments, direct, through a group and number of licences; expand a row for its
licences, largest first. It carries no user rows. Clicking a department sets `Department` on this page, clicking a licence in an
expanded row sets `Licence`, and the table "Users and their licences" below lists the people of that selection (first 1,000; the line
above it says how many match). An empty User search is no filter; typed text matches the user principal name or display name,
contains, case ignored. The wide matrix (Grouping to matrix) is in the collapsed row at the bottom.

### How the pages look (the Overview is the reference)

Core Grafana panels only, so the dashboards import anywhere. The other seven pages follow this later. The two money tiles sit in a row of their own (height 4, width 12) under the large tiles.

- **Colour has three jobs and they do not mix.** Identity: one fixed colour per thing, the same on every chart and page (dataviz categorical palette, dark values). Magnitude: one blue ramp. Status: green, amber, red only for status.
- **Identity colours.** Assignment path: listed group blue `#338ced`, direct orange `#e76624`, other group violet `#9887ef`, direct and group magenta `#e24d8b`. Licence class: Paid aqua `#00a888`, Free yellow `#d28e05` (a customer's own class takes the next palette colour).
- **Magnitude.** The blue ramp `#cce3fd` to `#1757ac` (large tiles use the dark end, bar charts of one measure use `#338ced`).
- **Status.** Good `#0aac23`, warning `#fbb315`, critical `#dc3c3d`. A status colour needs a status: the shortfall and error tiles are green at 0 and red from 1; seat gauges and fill cells are blue while there is room, amber from 95 %, red when full or short. A normal value is never red.
- **The page, top to bottom (24 columns).** Header band (title and question, Data as of); two large tiles (height 5, width 6, number size 56) and four small ones (width 3, size 40); a row of six gauges (height 8); charts of comparison, 9 high (stacked bars width 10, donuts width 7, bar chart and time line width 12); at most one table, at the bottom, for what needs a decision.
- **Which panel for which question.** A comparison between things: horizontal bars (stacked when the parts matter). Share: a donut with at most four slices. Over time: a line with one colour per licence. How full: a gauge (one per licence, from one query with a row each). A list of cases to act on: a table, with the issue as a coloured cell.
- **Empty panels say why** (see below) and never show "No data" or a grey gauge.

### Empty panels

A panel that can legitimately be empty (no errors, no baseline, one load) returns one explanatory row instead of nothing, for example "No assignment errors reported", "No baseline loaded: see the setup table LicenceBaseline" or "Needs a second load of graph-licenses". The query is wrapped in a `WITH r AS (...) SELECT * FROM r UNION ALL SELECT <message> WHERE NOT EXISTS (SELECT 1 FROM r)`; no Grafana setting is involved, so it renders the same everywhere. Bar and gauge panels show the message as the name of a zero bar. Lines show a single point with one load and say so in their description.

### Licence class default

`Licence class` opens on Paid: free licences are off until Free (or All) is ticked. A customer whose mapping has no class called Paid gets Grafana's fallback for a saved value that is not an option, which is the first option (All, because "All" is enabled), so the dashboard still opens with data. Cards and charts therefore describe the selected licences, not the tenant; their descriptions say so.

### Groups, failures and states

- `Licence_Group` now counts `Licensed` as members whose assignment is Active, so it never exceeds `Members`. `LicensedNotMember` is the users who still hold the assignment without being a member (the two feeds are loaded at different times; a few are normal) and `MembersWithoutLicence` is members minus licensed, never below zero. The Groups table shows them in separate columns; the percentage is capped at 100 and is green only at 100, amber below, orange below 90, blank for a group with no members.
- `Licence_AssignmentState` counts assignments per state and licence. Microsoft documents the states Active, ActiveWithError, Disabled and Error; other values (for example Suspended) are shown as reported. The Failures page has a card and a table for assignments in a state other than Active that carry no error.
- `Licence_BaselineRule` exposes the loaded baseline rows so a panel can tell "no baseline" from "no drift".

### What moved: the two history views

- `Licence_PoolChange`: per licence and pair of consecutive complete loads of `graph-licenses`, the purchased and consumed units
  before and after and the difference. A licence in only one load gives no row; with one load the view is empty.
- `Licence_UserChange`: the users and licences gained or lost between the two newest complete loads of `graph-user-licenses`.
  A user holds a licence when the load has any assignment of it, so a switch from direct to group is no change. With fewer than two
  complete loads the view is empty.

### The baseline (drift)

The Groups page compares what users hold with a baseline you keep. The baseline is a file, not logic: one row per rule, "users
whose <attribute> is <value> are expected to hold <licence>".

```
Attribute,Value,SkuPartNumber
Department,Finance,SPE_E3
Department,Finance,POWER_BI_PRO
Department,Engineering,SPE_E5
UserType,Member,AAD_PREMIUM_P2
```

1. Copy `reports\licences\setup-tables\LicenceBaseline.example.csv` to `<config dir>\setup-tables\LicenceBaseline.csv` and edit it.
   The example uses invented contoso departments; do not use it as it is. The file name with `.example` in it is refused as a
   table name on purpose, so the example is never loaded by mistake. How the folder works: `docs\setup-tables.md`.
2. The next run loads it as the table `Setup_LicenceBaseline`. A file with only the header line is a valid empty baseline.
3. Install the report (`Install-MggReport.ps1 -Report licences`). The report declares the table in `reports\licences\setup-tables.txt`, so the installer creates `Setup_LicenceBaseline` empty when it does not exist: with no baseline, `Licence_Drift` and the drift panels are empty, not an error. A baseline already loaded is never touched, and the first import of your file replaces the empty table.

`Attribute` is `Department` or `UserType` (case ignored; `(none)` is the value for users without a department). A rule on any
other attribute matches nobody. `Licence_Drift` has one row per user and licence with `Kind`: `Missing` (expected by a rule, not
held) or `Extra` (held, not expected, only for users at least one rule matches). Users no rule matches are not drift, and disabled
accounts are left out (they are in Reclaim). More attributes: one more `WHEN` in the view, no change to the file layout.

### Money, runway, first seen, families, error help, action list

Everything here is a mapping you fill in or a plain reading of the data. Nothing is specific to one organisation. Every view is
readable on an empty store, and the installer creates the four new setup tables empty (`reports\licences\setup-tables.txt`), so an
install with no files shows empty panels that say what to fill in. Examples with invented numbers are in
`reports\licences\setup-tables\*.example.csv`; copy one to `<config dir>\setup-tables\<Name>.csv` without `.example`. The header line of
each file must have every column the table lists (a cell may be empty).

| Table (file) | Columns | What it does |
|---|---|---|
| `LicencePrice.csv` | `SkuPartNumber`, `YearlyPrice`, `Currency`, `ValidFrom` | Price of one seat for one year. `YearlyPrice`: digits with a decimal point, no thousands sign; a row with anything else is ignored. `Currency` is free text, kept in upper case. `ValidFrom` is a date `YYYY-MM-DD`, or empty for "from the beginning"; the price in force is the row with the newest `ValidFrom` that is not in the future. No usable row, or only future rows, means no price: empty, never 0. |
| `LicenceFamily.csv` | `SkuPartNumber`, `Family` | Which licences belong to one family, for example `Suite` on every suite licence. Nothing is guessed: with no rows there is no overlap. |
| `LicenceRule.csv` | `Rule`, `Enabled`, `Priority` | Switch an action rule off (`Enabled` 0, no, false or off) or change its priority (1 high, 2 medium, 3 low). No row means the default. |
| `LicenceSetting.csv` | `Setting`, `Value` | Numbers the views use. A value that is not a number is ignored; no row means the default. |
| `LicenceProduct.csv` (`Setup_LicenceProduct`) | `SkuPartNumber`, `ProductName` | Display names of licences (part number case and spaces ignored; a row with an empty cell is ignored). Without a row the part number is the name. Example (a starter mapping of the common Microsoft 365 licences, to be kept up to date by you): `reports\licences\setup-tables\LicenceProduct.example.csv`. |
| `DoNotDelete.csv` (engine table `Setup_DoNotDelete`, read by this pack) | `Kind`, `Value`, `Scope`, `RequestedByEntity`, `Reason`, `Reference`, `DecidedBy`, `DecidedOn`, `ReviewOn` | The do-not-delete list: accounts exempt from a clean-up, **an exemption, not a general protection**. `Kind`: `UserPrincipalName`, `ObjectId` or `NamePattern` (`*` wildcard, case ignored; any other kind is ignored). `Scope`: `Inactive` (exempt from the inactive-account clean-up; the default when empty), `Licence` (exempt from licence reclaim) or `*` (both); any other text counts as `*`, so a typo never weakens an exemption. Only `Licence` and `*` change a reclaim row (state `9`); an `Inactive` row only shows as `OnDoNotDeleteList` on the row. `RequestedByEntity` is the unit that asked (it may differ from the account's entity today), `Reference` a ticket or request number, `ReviewOn` an optional date `YYYY-MM-DD`: a date in the past does **not** stop the exemption, it raises an action. Example: `reports\engine\setup-tables\DoNotDelete.example.csv`. |
| `LicenceKeep.csv` | `SkuPartNumber`, `AppliesTo`, `Reason` | Licences an organisation keeps on shared mailboxes or disabled accounts on purpose (a security or compliance licence). `AppliesTo`: `SharedMailbox` (only when Exchange says the account is a shared mailbox), `Disabled` or `Any` (any disabled account; an empty cell means `Any`; anything else makes the row ignored). A matching assignment is reclaim state `5 Kept by policy` and `Reason` is shown as its explanation. Part number: case and spaces ignored. Ships empty; example in `reports\licences\setup-tables\LicenceKeep.example.csv`. |

Settings (`Licence_Setting` shows the value in force and where it came from): `RunwayMinDays` 14, `RunwayWarnWeeks` 8, `NewDays` 30,
`ReclaimAlertCount` 10, `SharedMailboxGB` 50 (the size above which a shared mailbox needs a licence, from the Microsoft page quoted below), `ListStaleDays` 365 (the age after which a do-not-delete row without a review date, or an exempt account that has been inactive, is a finding).

Three settings are lists of words, written in the same file (`Licence_TextSetting` shows the value in force; separate the words with semicolons, a row with an empty value means none): `ProtectNamePatterns` (default **empty**: nothing is protected by name unless you say so; patterns with `*` that keep a matching account out of licence reclaim), `NameHintWords` (default `archive;legal;audit;finance;donor;records`: a candidate whose name contains one gets a `NameHint`; it changes nothing) and `DeviceLicenceWords` (default `room;mtr`: a licence whose part number contains one is taken as a meeting-room device licence).

**Money.** `Licence_Price` has one row per licence in the pool with the price in force (empty when there is none; a price row with no currency is not used and counts as no price). `Licence_Cost` has per
licence the purchased, consumed and unused seats (unused = purchased minus consumed, never below 0) and each times the price, per year.
`Licence_Reclaim` has the money columns `YearlyPrice`, `Currency`, `FreesSeat` and `YearlyValue` (see the next section). `Licence_ReclaimCost` counts per
licence the users in the candidate states and prices them as `SUM(YearlyValue)`. A view never adds across currencies: one row has one currency, and the panels show one tile or one row per currency.
When no price is entered the money tiles say "no prices entered", and the bar chart says where to enter them. A price of the same
licence in a different currency elsewhere is a different row; the unused-spend bars then carry the currency in their name and are not
comparable across currencies.

## Reclaim: a disabled account is not always a saving

A disabled account that holds a licence is often a mailbox with data, and taking its licence can destroy that data: an unlicensed user mailbox is removed after the retention period, an unlicensed shared mailbox over the size limit or with an archive stops working properly, and a shared mailbox that was an archive of important records has been lost in a clean-up before. A room or equipment account is **always** a disabled account and a Teams Rooms account may be disabled once set up and still need its licence, so "disabled" says nothing for resource accounts.
`Licence_Reclaim` therefore asks Exchange (the feeds `exo-mailboxes`, `exo-mailbox-statistics` and the mailbox usage report) and puts every row in one of three groups, in the column `Decision`:

| `Decision` | Meaning | In the headline saving |
|---|---|---|
| `1 Certain` | The account is disabled and Exchange has **no mailbox at all** for it, and no size, item or usage row says that data exists. | **yes, only these** |
| `2 Check first` | A mailbox with data, or data cannot be ruled out: an ordinary user mailbox, a shared mailbox under the limit, or not checked against mailboxes. Each row says in `WhatBreaks` what happens to the mailbox if the licence goes (with its size, item count and last activity when landed), in `CheckBefore` what to verify, and in `RetentionCaveat` that retention policy holds are not collected. The value is shown apart as "possible, after checking" (`CheckValue`, `CheckPerYear`) and never added to the headline. | no, separate figure |
| `3 Attention` | A room or equipment account that holds a licence, **enabled or disabled**. Not a candidate, no money. The detail says which licence and that resource accounts are normally disabled; the action asks to confirm that the device or room needs it (a meeting-room device licence is expected, a full user suite on a plain room is worth a look). | no |
| `Kept` | States 4, 5 and 9 below. | no |
| `Tidy-up` | State 7 below. | no |

`Reason` is a numbered label, so the order is stable (the numbers 1 to 7 are as before, 8 and 9 are new; the texts of 2 and 3 now say "Check first" where they said "Candidate"):

| `Reason` | `Decision` | Meaning |
|---|---|---|
| `1 Candidate: disabled, no mailbox` | Certain | The mailbox feed has run and has no mailbox for the account, and the statistics and usage report have no row for its user name either. Frees a seat. |
| `2 Check first: disabled, ordinary mailbox` | Check first | A user mailbox. Removing the licence removes the mailbox and its data after the retention period. |
| `3 Check first: shared mailbox under the limit` | Check first | Shared mailbox, size at or under the limit, no archive, no litigation hold. It still holds data. `MailboxSizeGB` and `SizeSource` show the size. |
| `4 Kept: shared mailbox needs the licence` | Kept | Over the limit, or has an archive, or is on litigation hold. `StateDetail` says which. |
| `5 Kept by policy` | Kept | A row of `LicenceKeep.csv` matches the licence. Checked first among the disabled states: it wins over 1 to 4, 6 and 8. |
| `6 Not checked against mailboxes` | Check first | The Exchange side cannot answer: the mailbox feed has landed no mailbox at all (a silent source is a warning, not a zero: everything that would be Certain lands here, the headline is 0 and `Licence_Totals.ReclaimWarning` says "Mailboxes are not collected"), or no mailbox row but a size, item or usage row exists for the user name, or a shared mailbox with no size from either feed, or whose archive and hold columns are not landed. |
| `7 Tidy-up: direct and group` | Tidy-up | The user holds the licence directly and also through a group. Removing the direct assignment frees no seat. |
| `8 Attention: room or equipment account holds a licence` | Attention | `RecipientTypeDetails` is `RoomMailbox` or `EquipmentMailbox` (landed by `exo-mailboxes`). If the mailbox feed has landed nothing the type is unknown and a disabled account is state 6. |
| `9 Kept: on the do-not-delete list` | Kept | The account matches a row of `DoNotDelete.csv` whose `Scope` is `Licence` or `*` (or a pattern of the setting `ProtectNamePatterns`). Wins over every other state. `StateDetail` gives the reason, reference, requesting entity, who decided and when, and says when the review date has passed (the protection still holds). |

Columns after `StateDetail`: `Decision`, `WhatBreaks`, `CheckBefore`, `RetentionCaveat`, `NameHint` (the words of `NameHintWords` found in the display name, user name or alias of a Certain or Check-first row: a hint, nothing more), `MailboxItems`, `MailboxLastActivity`, `CheckValue`, `AccountState`, `OnDoNotDeleteList`, `DoNotDeleteReason` (the row's list entry of any scope).

**What Microsoft says** (learn.microsoft.com, "About shared mailboxes in Microsoft 365", https://learn.microsoft.com/en-us/microsoft-365/admin/email/about-shared-mailboxes, page dated 2026-12-15, read 2026-12-23):

- "A shared mailbox can store up to 50 GB of data without assigning a license to it."
- "Shared mailbox with more than 50 GB: Shared mailboxes are limited to 50 GB. To increase the size limit to 100 GB, the shared mailbox must be assigned an Exchange Online Plan 2 license."
- "Shared mailbox with in-place archiving: To increase the size of the archive mailbox, an Exchange Online Plan 2 license or an Exchange Online Plan 1 license with an Exchange Online Archiving add-on license is required."
- "Shared mailbox placed on litigation hold: To place a shared mailbox on litigation hold, the shared mailbox must have an Exchange Online Plan 2 license or an Exchange Online Plan 1 license with an Exchange Online Archiving add-on license."
- "Advanced features: To apply advanced features such as Microsoft Defender for Office 365, Microsoft Purview eDiscovery (Premium), or retention policies, licenses might be required."
- "All unlicensed shared mailboxes created before July 2018 have a size of 100 GB." (Not modelled: the limit is one setting for all mailboxes, `SharedMailboxGB`. Raise it if you have such mailboxes.)
- Also: the shared mailbox's own account should have sign-in blocked and kept blocked, which is why shared mailboxes show up as disabled accounts.

**What the feeds land, and what is not used.** Read: `Exo_Mailbox.RecipientTypeDetails` (SharedMailbox, UserMailbox, RoomMailbox, EquipmentMailbox), `ArchiveStatus` (an archive: `Active`), `LitigationHoldEnabled` (hold); the primary mailbox's `TotalItemSizeBytes` from `Exo_MailboxStatistics`
(its `Archive = 1` rows also prove an archive); `Storage_Used__Byte_` from `Report_MailboxUsageDetail` as the second source of size when there is no statistics row. All of these are landed by `collectors\exo-mailboxes.ps1`,
`collectors\exo-mailbox-statistics.ps1` and `collectors\graph-report-mailbox-usage.ps1` as they are; no collector was changed. **Not landed and not seen:** `InPlaceHolds`, `ComplianceTagHoldApplied` and Purview retention policies (a retention-policy or in-place hold on the mailbox); only `LitigationHoldEnabled` is landed, so every Check-first row says "retention policy holds are not collected" and a mailbox held that way, with no litigation hold, shows as state 3. Last activity and item counts are landed only as `LastLogonTime`, `LastUserActionTime` and `ItemCount` (statistics) and `Last_Activity_Date`, `Item_Count` (usage report); where none is landed the sentence says so. `RetentionHoldEnabled` is landed but not used: it only suspends retention-policy processing and Microsoft names no licence for it. **Not checked:** whether the licence the account holds actually contains
Exchange Online Plan 2 (or Plan 1 with Archiving). A kept shared mailbox is kept whatever licence it holds; whether it is the right one is a question for the person who keeps the list. A mailbox over the limit whose size is only known from the usage report (a feed that is a few days old) is judged on that size.

**Money.** `FreesSeat` is 1 on state 1 (Certain) only; it was 1 on states 1 to 3. `YearlyValue` is the price of the licence (from `LicencePrice.csv`) on state 1, on one row per user and licence (a user holding a licence directly and through a group has two rows and one seat; the Direct row carries the value), NULL otherwise and NULL when the licence has no price (never 0). `CheckValue` is the same for Check-first rows and is never added to `YearlyValue`.
`Licence_ReclaimCost.ReclaimPerYear` is `SUM(YearlyValue)`, the headline; a report sums that column and does no arithmetic of its own. `NotPriced` counts the Certain seats with no price. `KeptSeats` (states 4, 5 and 9), `NotChecked` (6) and `TidyUps` (7) count users per licence. New columns at the end: `CheckSeats` and `CheckPerYear` (what is possible after checking), `CheckNotPriced`, `AttentionSeats` and `NameHints`.
`Candidates` and `SeatsFreed` are the same number (users in state 1). `Licence_Totals` has one counter per state (`ReclaimNoMailbox`, `ReclaimOrdinary`, `ReclaimSharedFree`, `KeptSharedNeeds`, `KeptByPolicy`, `NotChecked`, `TidyUps`, in assignment rows; the names are kept, 2 and 3 are Check first now), the rows of the two Exchange feeds, `ReclaimWarning`, and at the end `CertainRows`, `CheckFirstRows`, `AttentionRows`, `ProtectedRows`, `OnDoNotDeleteRows` and `NameHintRows`.
`Licence_Action`: rule `disabled-paid` (priority 2) counts Certain rows of a paid licence and says "remove the licence"; rule `disabled-check` (priority 3, new) counts Check-first rows, names the possible money as "not counted as saved" and its `WhatToDo` starts with "Check first"; rule `resource-licence` (priority 3, new) counts Attention rows per licence; `reclaim` counts state 7. Kept rows are not actions.

**The do-not-delete list.** `Licence_Protect` is the normalised list (the table's rows and the patterns of the setting). `Licence_DoNotDelete` has one row per row of the table with `Status` (`Exists`, or `Not found`: the account is no longer in the directory, the row is stale), `Matches`, the matched account's name, `CurrentEntity` (from `Mgg_ObjectEntity` when the entity dimension is installed and the entity is known; empty otherwise), `EntityChanged` (1 when it differs from `RequestedByEntity`, trimmed and case ignored; 0 when the same; NULL when either is empty or unknown), `Expired` (1 when `ReviewOn` has passed), `DaysOnList` (from `DecidedOn`), `DaysInactive` (from the newest usage-report date of the matched accounts, Licence_Activity.LastActivityUtc, counted to the report's refresh date; the sign-in is not read; empty when none is landed), `HasReference`, `HasReviewDate` and `Signal`: the first of `Account not found`, `Past review date`, `Entity changed since request`, `No review date`, `No reference`, `Inactive for longer than <ListStaleDays> days`, else `OK`. The list tends to become a parking place; the signal is how to see it. `Licence_DoNotDeleteSummary` counts rows per `RequestedByEntity`, per `CurrentEntity` and per `Signal`. Actions (all rules can be switched off or re-prioritised in `LicenceRule.csv`): `protection-review` (past review date, priority 3: decide again; the row keeps protecting meanwhile), `protection-not-found` (priority 3: tidy up the list), `protection-entity` (priority 2: "requested by A, the account now belongs to B: B should confirm or the row should be removed", filed under the account as `ObjectType` User so it can be filtered by its current entity) and `protection-parked` (priority 3: no review date for longer than `ListStaleDays`).

**Seats.** `Licence_Seat` has one row per user and licence product however many paths (direct, one or more groups) lead to it, with `Paths`, `HasDirectPath`, `GroupPaths`, `PathsInError`, `AccountState`, `ReclaimState` (the numbered Reason, NULL when the seat is not a reclaim row),
`Currency`, `YearlyValue` and (at the end) `ReclaimDecision`. `Licence_Assignment` has one row per path, so summing it counts a seat twice. `SUM(YearlyValue)` over the seats of a licence equals `Licence_Cost.ConsumedPerYear` when the pool's consumed units equal the seats held
(Microsoft's consumed count is its own figure and can differ, for instance for assignments in error: `PathsInError`). It does **not** contain seats bought and not given to anyone (`Licence_Cost.UnusedUnits` and `UnusedPerYear`), nor units in warning or suspended state (`Licence_Pool`).
The feed lands no display name for a product: `ProductName` is the name of your `LicenceProduct.csv` when it has a row for the part number (`ProductNameSource` `Mapping`), else the part number (`Part number`). In `Licence_Action` and `Licence_ActionEntity` the `ObjectName` of a licence is the product name with the part number in brackets when they differ (`Microsoft Teams Phone Standard (MCOEV)`), the part number alone when no name is known.

**Freshness of the feeds a pack reads.** `Mgg_PackFreshness` (an engine view, in `src\sql\schema.sql`; not specific to licences) has one row per pack and feed: `Pack`, `Feed`, `Tables`, `State` (Fresh, Late, Failing, Never, Off as in `Home_Freshness`, or `No feed` when a landing table of the pack has no registered feed),
`LastCompleteUtc`, `AgeMinutes`, `CadenceMinutes`, `LastLoadStatus`. The tables of a pack are the landing tables of its kept results (`landing-tables.txt`, stored in `KeptResult.Landing`); the feed behind a table is the one that owns it (`FeedTable`) or declares it (`Feed.Tables`),
so no list of feed names is kept by hand. Only packs with a `kept.txt` appear. For licences: `SELECT * FROM Mgg_PackFreshness WHERE Pack = 'licences'`.

**Runway.** `Licence_Runway`, per licence from the pool at every kept complete load of `graph-licenses`: free seats now, the net change of
consumed seats per week (consumed at the last load minus at the first, divided by the days between, times 7), weeks of runway (free
divided by that change), and the projected run-out date (last load date plus those weeks). `Loads` and `HistoryDays` say what it rests
on, and `Note` says it in words. Two points on a line, not a forecast: purchases and leavers are not known. With less history than
`RunwayMinDays`, with nothing purchased, with flat or falling consumption, or with a run-out over ten years away, the figures are empty
and `Note` gives the reason. A licence with no free seat has 0 weeks. The Overview's "Needs attention" lists licences that run out within
`RunwayWarnWeeks` (default 8).

**First seen.** `Licence_FirstSeen`: per licence type, the first kept complete load it appeared in. `IsNew` is 1 when that was within
`NewDays` days and it was not in the oldest kept load; a licence in the oldest load may have been there for years, so with one load
kept nothing is new.

**Families.** `Licence_FamilyOverlap`: users who hold two or more licences of one family, one row per duplicate seat to take back.
`KeepSkuPartNumber` is the licence with the highest yearly price (ties and unpriced ones by part number); `Basis` says "By price" when
every licence of the user in the family has a price in one currency, else "Not all priced in one currency: check which to keep". The
duplicate's yearly price is shown when it has one.

**Error meaning.** `Licence_ErrorHelp` has the six values Microsoft documents for the `error` property of `licenseAssignmentState`
(`CountViolation`, `MutuallyExclusiveViolation`, `DependencyViolation`, `ProhibitedInUsageLocationViolation`, `UniquenessViolation`,
`Other`; Microsoft Graph, licenseAssignmentState resource type) with a plain title, meaning and fix. The titles follow the table
"Problems and solutions" on Microsoft Learn, "Identify and resolve license assignment problems for a group" (checked December 2026). The
Graph page does not say which Learn row belongs to which code; the pairing is: CountViolation = not enough licenses, MutuallyExclusiveViolation
= conflicting service plans, DependencyViolation = other products depend on this license, ProhibitedInUsageLocationViolation = usage location
is not allowed, UniquenessViolation = duplicate proxy addresses (neither page states the pairing; it is written from memory of Microsoft's
older wording, which tied the code to proxy-address and mail attribute conflicts, and is the one to check first). An error value outside the list is shown as reported, with a generic advice.

**The action list.** `Licence_Action` is one row per finding, with exactly these columns: `Pack` (always `licences`), `Rule`, `Priority`
(1 high, 2 medium, 3 low), `ObjectType` (`Licence`, `Group` or `Family`), `ObjectKey`, `ObjectName`, `Detail`, `WhatToDo` (one plain
sentence). Other report packs give the same columns, so a list can read all of them. The rules (`Licence_Rule` shows each with its
state and priority):

| Rule | Default priority | A finding when |
|---|---|---|
| `shortfall` | 1 | demand is above the purchased units (`Licence_Demand`) |
| `runway` | 2 | the pool runs out within `RunwayWarnWeeks` weeks (includes a pool that is used up and rising) |
| `nearly-full` | 3 | 95 % or more of the purchased units are consumed (and fewer than 100 %) |
| `assignment-errors` | 2 | a licence has assignments with an error; the advice is the fix for its most common error |
| `disabled-paid` | 2 | disabled accounts with no mailbox at all (Certain) still hold a licence of class Paid: remove it |
| `disabled-check` | 3 | disabled accounts with a mailbox with data, or not checked, hold a paid licence: check first; the possible money is not counted as saved |
| `resource-licence` | 3 | room or equipment accounts hold a licence (enabled or disabled): confirm the device or room needs it |
| `protection-review`, `protection-not-found`, `protection-parked` | 3 | rows of the do-not-delete list past their review date, whose account is gone, or without a review date for longer than `ListStaleDays` |
| `protection-entity` | 2 | an exempt account now belongs to another entity than the one that asked |
| `reclaim` | 3 | more than `ReclaimAlertCount` users hold a licence directly although a group gives it (disabled accounts are their own rule) |
| `drift` | 3 | users differ from the baseline (needs the baseline file) |
| `family-overlap` | 3 | users hold two licences of one family; the detail names the cost of the duplicates per currency |
| `group-errors` | 2 | a licensing group has members whose assignment failed |

The view is not filtered by licence class; the Overview's "Needs attention" table filters the licence findings by the Licence
variable and always shows group and family findings.

## Panels and the views behind them

| Panel | Reads | Shows |
|---|---|---|
| Data as of | `Feed_Freshness` | End of the oldest last complete load of the four feeds. "not loaded yet" when one has none. |
| Licences | `Licence_Pool` | Number of licences (SKUs). |
| Consumed units | `Licence_PoolHistory` | Sum of consumed units at the last load, with the same sum at earlier loads as a sparkline. |
| Licensed users | `Licence_Totals` | Distinct users who hold at least one licence. |
| Groups | `Licence_Group` | Groups on the list the `graph-licensing-groups` feed was given. |
| Direct users | `Licence_Totals` | Distinct users who hold at least one licence that no group assigned. |
| Errors | `Licence_AssignmentError` | Assignments whose `Error` is set and is not `None`. Red when above 0. |
| Shortfall | `Licence_Demand.Shortfall` | Sum over licences of demand above enabled units. Red when above 0. |
| Consumed units over time (lines) | `Licence_PoolHistory` | Consumed units of the 10 largest licences at each kept load. |
| Largest licences (bars) | `Licence_Pool` | The 15 licences with the most consumed units. |
| How full they are (bars) | `Licence_Pool` | The same 15 licences in the same order: consumed as a share of purchased. Orange from 95 %. |
| How licences are assigned (donut) | `Licence_PathSummary` | Assignments through a listed group, through an unlisted group, and direct. |
| Largest licensing groups (bars) | `Licence_Group` | The 15 listed groups with the most members. |
| Licences on disabled accounts (bars) | `Licence_Reclaim` | The 15 licences with the most assignments on disabled accounts, whatever their reclaim state (a fact about the account, not a saving). |
| Certain reclaim candidates | `Licence_Reclaim` | Licences held by a disabled account with no mailbox at all (Decision Certain, state 1). Check-first, attention, kept, not-checked and tidy-up rows are on the Reclaim page. At most 1000 rows. |
| Largest departments (bars) | `Licence_Department` | The 15 departments with the most licensed users. Not filtered by the licence selection. |
| By department | `Licence_Department` | Per department: licensed users, assignments, direct, on disabled accounts, errors. Department is the directory attribute as it is. Not filtered by the licence selection. |
| Service plans switched off by groups | `Licence_GroupPlan` | Per licensing group and licence: the service plans the group switches off. || Licensing groups: members and licensed | `Licence_Group` | Per group and licence: members, licensed, difference (members - licensed), in error. Groups that assign no licence appear only when all licences are selected. |
| Licence pool | `Licence_Demand` | Per licence: purchased, consumed, free, demand and its three parts, shortfall, users in error. |
| Assignment paths | `Licence_PathSummary` | Per licence: assignments made directly, through a listed group, through an unlisted group; total and direct share. |
| Assignment errors (collapsed row) | `Licence_AssignmentError` | The failing assignments, newest first, at most 1000. |
| Data freshness (collapsed row) | `Feed_Freshness` | Each of the four feeds: last complete load, age, cadence, fresh or stale, last load status and error. |
| Unused spend per year (Overview) | `Licence_Cost` | Unused seats times the yearly price, over the selected licences; one tile per currency; "no prices entered" when there is no price. |
| Saving per year (certain only) (Overview, Reclaim) | `Licence_ReclaimCost`, `Licence_Reclaim` | Price of the Certain seats only (state 1, `YearlyValue`), one seat per user and licence; one tile per currency. Beside it on the Overview: "Not savings: kept, check first, attention" from `Licence_ReclaimCost`. On the Reclaim page the top row counts certain candidates, kept, tidy-ups and not checked, the second row check first, the possible value after checking (`CheckValue`, never part of the saving), attention and name hints, and a last table lists the do-not-delete list with its signals. |
| Needs attention (Overview) | `Licence_Action` | One row per finding, priority first (colour: 1 red, 2 amber, 3 blue), with detail and what to do. |
| Licence pool, Unused per year (Pool) | `Licence_Demand`, `Licence_Cost` | Currency and yearly cost of the unused seats beside the existing columns; empty when the licence has no price. |
| Unused spend by licence (Pool) | `Licence_Cost` | The 15 licences with the most unused spend; the currency is in the name when there is more than one. |
| First seen (Pool) | `Licence_FirstSeen` | Licences by the date of the first load they appeared in, new ones first, flagged New. |
| Runway (Pool) | `Licence_Runway` | Free seats, change per week, weeks left, run-out date and what the figure rests on or why there is none. |
| Rows by department... , Reclaim rows per user (Reclaim) | `Licence_Reclaim` | Per year / price per year, currency, whether the seat is freed, the decision, what breaks and what to check before. |
| Do-not-delete list (Reclaim) | `Licence_DoNotDelete` | One row per row of the list with its signal, entities, review date and days on the list. |
| Two licences of one family (Reclaim) | `Licence_FamilyOverlap`, `Licence_FamilyRule` | The duplicate seats to take back, the licence to keep, the price; one row says so when no family file is loaded. |
| What each error means (Failures) | `Licence_AssignmentError`, `Licence_ErrorHelp` | The errors that occur, with problem, meaning and what to do. The failing-assignments table carries problem and fix per row. |

There is no tile for the sum of purchased units: free and trial licences carry very large unit counts (up to a million each), so
the sum says nothing about what was bought. Purchased units per licence are in the Licence pool table.

The rules behind each figure (what counts as demand, as an error, as a member) are stated at the views in
`reports\licences\views.sql`.

## Monitoring group-based licensing

The owner's rule: when a licence is given only through licensing groups, the people who hold it equal the units consumed, and every gap is the finding. The logic lives in the views, not in a report; a front end shows their columns. One fact is kept right in every text: **when a pool is empty, Entra ID does not remove a licence from anyone. The people who hold it keep it; new group members get none and their assignment sits in an error state** (usually `CountViolation`).

| View | One row per | What it answers |
|---|---|---|
| `Licence_Product` | licence (SKU) | The dimension: `ProductName` and `ProductNameSource` (`Mapping` or `Part number`), class, `Priced` Yes/No, price, family, number of licensing groups, first seen. Names come from `setup-tables\LicenceProduct.csv` (`SkuPartNumber`, `ProductName`); Microsoft's subscribedSkus call lands only the part number, so a name is a mapping of your own. Every per-licence view has `ProductName` as a column at the end; without a mapping it is the part number. |
| `Licence_Reconcile` | licence in the pool | Does the licence add up? `ConsumedUnits`; people split into non-overlapping routes (`UsersViaGroup`, `DirectOnly`, `DirectAndGroup`, `ViaUnlistedGroup`); `Explained` (their sum) and `Unexplained` = consumed - explained (signed, never hidden); beside them `MembersWithoutLicence` (split `MembersInError`, `MembersNoAssignment`, `MemberErrorTop`), `LicensedNotMember`; `AssignmentModel` (`Group only`, `Mixed`, `Direct only`, `Not assigned`), `Finding` in words, `FindingCount`, `PoolEmpty`, `AppearedInLatestLoad`. |
| `Licence_Projection` | licence in the pool | Utilisation (one decimal, rounded down, 99.96 is shown as 99.9), growth per week (least-squares slope over the loads of the last `ProjectionWindowDays`), `ProjectionState`, run-out date, run-out date after reclaiming the Certain seats and the days gained, units to buy and their cost at 13, 26 and 52 weeks. Built on `Licence_PoolHistory` and `Licence_ReclaimCost`; `Licence_Runway`'s two-point answer is carried beside it (`RunwayRunOutDate`, `RunwayNote`) and still feeds the `runway` rule. |
| `Licence_GroupHistory` | licensing group, licence, complete load | Members, licensed, in error and without a licence at every kept load of `graph-licensing-groups` (paired with the nearest load of `graph-user-licenses`, the gap is a column). Reaches back as far as `runner.keepDays` keeps loads. |
| `Licence_Person` | person | Every user that holds a licence, is a user member of a listed group or is matched by a do-not-delete row: `UserId` (lower-cased id, the key of the other views and of `Mgg_ObjectEntity`), `PersonLabel` (display name and user name in brackets, unique where display names are not), `AccountState` (`Enabled`, `Disabled`, `User record not found`), `UserType`, and the entity columns with a never-empty `EntityLabel`. List people from here, not by display name. |
| `Licence_ActionEntity` | finding | `Licence_Action` plus `Entity`, `EntityGroup`, `EntityConfidence`, `EntityScope`, `RuleTitle`, and at the end `EntityGroupLabel` (the group, `(no group)`, the dimension's `6 Unmapped` / `7 Unknown`, or `Tenant-wide`; never NULL). An account finding takes its entity from `Mgg_ObjectEntity`; a licence, group or list entry is `Tenant-wide`. Never NULL. |

**What `Licence_Group.Members` counts.** Direct members whose landed type is a user, once each: enabled and disabled accounts, members and guests. Not nested groups, devices, service principals or contacts. The collector reads `/groups/{id}/members` (direct members only), so the members of a nested group are not landed, and Entra group-based licensing does not license them through the outer group either. New columns at the end: `MemberUsers` (= `Members`), `MemberUsersEnabled` (users the users feed does not list as disabled), `MemberOther`, `NestedGroups`. A listed group that gives no licence has one row with `GivesLicence = 0`, an empty `SkuId` and `ProductName` 'No licence assigned by this group'; per-licence views never contain it.

**Entity labels.** `Licence_Seat` gains `Entity`, `EntityGroup`, `EntityConfidence` and `EntityLabel`; `Licence_DoNotDelete` gains `EntityLabel`. `Licence_Seat`, `Licence_Person`, `Licence_ActionEntity` and `Licence_DoNotDelete` also gain `EntityGroupLabel` at the end: the entity group, `(no group)` for an entity without one, else the same words as `EntityLabel`; never NULL (`docs\entity-dimension.md`). `EntityLabel` is the entity, else the dimension's own label (`6 Unmapped`: a source value exists that the map does not know; `7 Unknown`: no source value), else `7 Unknown` when the dimension does not know the account. Chart on it, never on a blank.

**Settings** (`LicenceSetting.csv`, numbers; defaults in `Licence_Setting`): `ProjectionMinLoads` 4, `ProjectionMinDays` 14, `ProjectionWindowDays` 90, `UnlimitedUnits` 1000000, `GroupOnlyDirectPercent` 5 (up to this share of holders with a direct assignment a group-given licence is still `Group only`), `ReconcileTolerance` 0 (units of difference that are not a finding), `ActiveWithErrorHoldsSeat` 1 (a unit is used by state `ActiveWithError`, not by state `Error`).

**Projection states.** `OK` (growth measured and positive; the projected columns are filled), `History too short` (fewer than `ProjectionMinLoads` loads or `ProjectionMinDays` days in the window), `Not growing` (flat, or a pool that lasts more than ten years), `Shrinking`, `Unlimited or not counted` (no purchased units, or `UnlimitedUnits` and more). Every projected column is NULL unless the state is `OK`; a missing price gives NULL cost and a `NotPricedReason`, never 0. Reclaim columns count only Decision `1 Certain` seats and say what reclaim would change, not that it has been done.

**Rules added** (all in `LicenceRule.csv`, all have a `Title` in `Licence_Rule`; the old rules have one too): `new-licence` (2), `new-licence-no-group` (2), `group-direct` (3), `group-members-unlicensed` (2), `group-not-member` (3), `unexplained` (2), `group-plans-differ` (3), `group-plans-disabled` (3), `group-gives-nothing` (3). The service-plan rules read `Entra_LicensingGroupLicense.DisabledPlans`, which the collector lands per group assignment.

**What the landed data cannot answer.** Members inside nested groups; which service plans a user's own assignment switches off beyond the `DisabledPlans` text; the date a user joined a group or was given a licence (only `LastUpdatedDateTime` of the assignment); whether a group has been processed since a unit became free (only `LicenseProcessingState`); loads of the two feeds are not simultaneous, so small `LicensedNotMember` and `Unexplained` figures can be timing.

**Suggested panels (not built; dashboards are not changed by this work).** Utilisation gauge per licence (`Licence_Projection.UtilisationPercent`); run-out table (`RunOutDate`, `RunOutDateAfterReclaim`, `DaysGainedByReclaim`, `Cost3M/6M/12M`, `ProjectionState`); a reconciliation table (`Licence_Reconcile`, one column per bucket, `Finding`); stacked bar of the buckets per licence; members and licensed per group over time (`Licence_GroupHistory`); findings by `RuleTitle` and `EntityScope`; seats by `EntityLabel`.

## Kept results

`reports\licences\kept.txt` keeps `Licence_Assignment` (with an index on licence and user), `Licence_AssignmentError`, `Licence_Group`, `Licence_GroupPlan`, `Licence_Demand`, `Licence_Department`, `Licence_Reclaim`, `Licence_ReclaimCost`, `Licence_UserChange`, `Licence_Reconcile`, `Licence_GroupHistory`, `Licence_Person` and `Licence_Action` as tables. `Licence_Action` and the licensing-group views are slow at large size, which is why they are kept. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report licences -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results").

## What the dashboard does not do

- **History of the pool only.** `Licence_PoolHistory` has the licence pool at every complete load of `graph-licenses` the store
  still keeps (`runner.keepDays`), so the consumed-units number carries a sparkline and the chart draws a line per licence. With
  one load there is one point and no line. Every other panel shows the last complete load. The time picker (default 30 days)
  applies to the history chart only.
- **No per-user browsing beyond errors.** The only panel with user rows is the error list. Per-user questions are for
  `Export-MggView.ps1 -View Licence_Assignment`.

## Cost

Every panel query reads a view, so it costs what the view costs. Most panels answer quickly. The slow ones are the panels that read `Licence_Demand`, `Licence_Group`,
`Licence_UserChange` or `Licence_Assignment` and the department panels. The newer
views are fast except `Licence_Action`, which is slower because it contains the demand count
(`Licence_Demand`) and the reclaim candidates; the Overview's "Needs attention" table reads it.
The panels load as they are reached. No timing of a real store is published.
