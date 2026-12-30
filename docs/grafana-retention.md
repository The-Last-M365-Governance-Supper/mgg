# Grafana dashboards: retention (the Preservation Hold libraries)

`reports\retention\grafana\` holds seven Grafana dashboards over the views of the retention report (`reports\retention\views.sql`). The report answers a
question every tenant with retention policies on SharePoint ends up asking: content that retention keeps sits in the **Preservation Hold library** of each
site, hidden from the site owners, and it can become the largest storage consumer of the tenant. Administrators are asked what is in there, when it goes and
how much a different period would give back; site owners are asked to clean up content they cannot touch. The report answers with numbers: how much is held,
where, how old, when the retention in force releases it, and what would be released, and when, if a different retention period applied (the what-if).
The engine only collects; the dashboards only read views.

**Not rendered yet.** These dashboards have not been opened in Grafana. What was checked is the JSON (it parses, uids, tag strip, data links, the fixed colour of
each series), that every panel query runs on fixture stores (`tests\Test-RetentionDashboards.ps1`). The collector has not run against a tenant: see "Unverified points".

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The retention report in the store | `reports\retention\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report retention` |
| Feeds | `spo-sites` and `spo-site-preservation-hold`; optional: `spo-site-propertybag` (site classification), the site usage report feed `graph-report-sharepoint-site-usage` (`Report_SharePointSiteUsageDetail`) | The collector reads the sites of `spo-sites`. Without an optional feed the views and pages still work and say what is missing. |
| Setup tables | `RetentionPolicy` (the retention in force), `RetentionScenario` (the what-if), `RetentionSetting`, `RetentionRule` | Examples in `reports\retention\setup-tables\`. With none, every page works and says that the retention in force is not described yet. |

## Import

1. **Dashboards** > **New** > **Import**, upload each `retention-*.json` (or all seven through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page; the strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-retention`. The titles start with a number to keep the pages in order.

## Variables

| Variable | Pages | What it does |
|---|---|---|
| `ds` Data source | all | Which SQLite data source the panels read. |
| `scenario` Scenario | 4 | One scenario of the setup table `RetentionScenario` (never "In force": that is what the scenario is read against). One value; the first by name is chosen. |
| `site` Site | 7 | A text box: the site address or its exact name. The list on the page finds sites by part of the name; the other pages link here with the box filled in. |

Pages 3 and 4 show the future, so their time range runs from one month back to 13 months ahead; the month charts do not depend on it otherwise.

## The pages

Each page has the question as its description and as a header band, and a Data as of card (the end of the last complete load of `spo-site-preservation-hold`;
"not loaded yet" when there is none).

| Page (file, uid) | Question | Panels | Views |
|---|---|---|---|
| 1 Overview (`retention-overview.json`, `mgg-ret-overview`) | How much is held, and when does it go? | Hero cards: held storage (with the history line of the loads), released within 12 months; status cards: share of tenant storage, due now, never released, implausible dates; held storage split into current content and versions; when is it released (due now, within 12 months, later, never, no policy matches, implausible); largest sites; released month by month for 12 months; one Needs attention table | `Retention_Counter`, `Retention_CounterHistory`, `Retention_WhatIfTotal`, `Retention_Site`, `Retention_Release`, `Retention_Action` |
| 2 Where it sits (`retention-where.json`, `mgg-ret-where`) | Which sites, file types, ages and labels hold the storage? | By site, by file extension, by age in the library, by retention label; a table of the 100 largest sites | `Retention_Site`, `Retention_Extension`, `Retention_AgeBucket`, `Retention_LabelSummary` |
| 3 Release calendar (`retention-calendar.json`, `mgg-ret-calendar`) | When is the held content released under the retention in force? | Cards: due now, within 12 months, later, never released, not projected; released by month with the running total; held storage found by each load against the projection; the months table | `Retention_WhatIfTotal`, `Retention_Release`, `Retention_Projection`, `Retention_CounterHistory` |
| 4 What if (`retention-whatif.json`, `mgg-ret-whatif`) | What would be released, and when, under a different retention period? | Cards: freed now, freed within 12 months, difference now, difference within 12 months, cost avoided per year (when `StoragePricePerGbYear` is set); released so far, scenario against the retention in force; difference by month; top sites by gain; the table of all scenarios | `Retention_WhatIf`, `Retention_WhatIfTotal`, `Retention_WhatIfSite` |
| 5 Versions (`retention-versions.json`, `mgg-ret-versions`) | How much of the held storage is old versions, and where? | Cards: version bytes, versions of held storage, items at 20x, sites where versions dominate; items and bytes by ratio of versions to the current version; version bytes by extension; sites with most version bytes | `Retention_Counter`, `Retention_VersionBucket`, `Retention_Extension`, `Retention_Site` |
| 6 Scan health (`retention-scan.json`, `mgg-ret-scan`) | Did every site get looked at, and what failed? | Cards: with library, without library, deleted or locked, failed, parked, not yet visited, truncated sites; every site by outcome; sites read by each load; the failed and parked table | `Retention_ScanHealth`, `Retention_ScanFailure`, `Retention_CounterHistory`, `Retention_Counter` |
| 7 Look-up (`retention-lookup.json`, `mgg-ret-lookup`) | Everything about one site | Cards: site, held, items, versions, oldest, due now, within 12 months; matching sites; released by month; what every scenario does to the site; by file extension; items by release status | `Retention_Site`, `Retention_SiteDay`, `Retention_WhatIfSite`, `Retention_Item` (one site only) |

Every site name in a table or bar chart on pages 1, 2, 4 and 5 is a data link to the Look-up (`/d/mgg-ret-lookup?var-site=<address>`). Every panel that can be
empty says why: a table or bar chart shows one message row ("No retention rows yet: fill RetentionPolicy ..."), a card or a chart has a "no value" text.

## Setup tables (data mapping, filled by you)

| Table | Columns | Meaning |
|---|---|---|
| `RetentionSetting` | `Setting`, `Value` | `AsOfDate` (YYYY-MM-DD, default the data date of the pack, `Retention_DataDate`: "now" of every projection), `ImplausibleBeforeYear` (1990), `StoragePricePerGbYear` (empty: no money), `StoragePriceCurrency` (its currency; a price with none is not used: no money is shown and `Retention_Setting.StoragePriceNote` says so), `MinDaysInLibrary` (30), `ClassificationPropertyKey` (Classification), `ActionMinHeldGb` (1), `WhatIfFreeNowGb` (100), `VersionSharePercent` (50). An unusable value gives the default; the last row of a setting wins. |
| `RetentionPolicy` | `Scope`, `Key`, `RetainDays`, `StartFrom` | The retention **in force**. Scope: `All`, `SiteUrl` (an address, a trailing `*` makes it a prefix), `Classification` (the value of the site's classification), `Label` (a retention label name). RetainDays: whole days, or `forever`. StartFrom: `Created`, `Modified` or `Held` (the date the item entered the library); empty means Created. |
| `RetentionScenario` | `Scenario`, `Scope`, `Key`, `RetainDays`, `StartFrom` | One or more named what-if alternatives, rows as in `RetentionPolicy` with the scenario name in front. |
| `RetentionRule` | `Rule`, `Enabled`, `Priority` | Switch a finding of `Retention_Action` off (`0`, `no`, `false`, `off`) or change its priority (1, 2, 3). |

A row that cannot be used (a scope that does not exist, days that are not a number, an empty key) is ignored, and `Retention_PolicyRule.Problem` says why.
Days are days: a year is 365. The setup tables carry no names of your organisation in this repository; the examples use contoso.

## Views and rules

| View | What it is |
|---|---|
| `Retention_Setting` | The settings, one row. |
| `Retention_PolicyRule`, `Retention_Scenario`, `Retention_RuleSet` | The setup rows cleaned (scope, key, days, start, valid or why not), the scenario list ("In force" and the named ones), the rows that apply to each scenario. |
| `Retention_SitePolicy`, `Retention_LabelPolicy` | The winning rule per scenario and visited site, and per scenario and label. |
| `Retention_ItemBase`, `Retention_ItemRelease` | Per item: cleaned dates and sizes; per item and scenario: the policy that applies and the release date. Internal: **never read by a panel**. |
| `Retention_SiteDay` | **The aggregate every page reads:** per scenario, site, kind and release date: items, held bytes, version bytes. |
| `Retention_Item` | The policy in force per item, with a status in plain words. Only for the look-up of one site (`WHERE SiteId = ...`). |
| `Retention_Site` | Per site, policy in force: held bytes, items, version share, oldest, bytes due now and released in the next 30, 90 and 365 days, never released, implausible, site storage and live content (with the usage report), truncated. |
| `Retention_Release` | Per month of the release date: items, sites, bytes, running total, phase (past due, current month, future). |
| `Retention_WhatIf` | Per scenario and month: bytes released, running total, the same for the policy in force, and the difference. |
| `Retention_WhatIfTotal` | Per scenario ("In force" included): freed now, freed within 12 months, later, never (permanent, no policy), implausible, kept, the difference to the policy in force, and the money. |
| `Retention_WhatIfSite` | Per scenario and site: freed now and within 12 months, and the gain over the policy in force. |
| `Retention_Projection` | Held storage left at the end of each future month under the policy in force. |
| `Retention_Extension`, `Retention_AgeBucket`, `Retention_LabelSummary`, `Retention_VersionBucket` | Held items and bytes by extension, age in the library, retention label, and ratio of version bytes to current bytes. |
| `Retention_Counter`, `Retention_CounterHistory` | The headline numbers of the scan (cheap: the visit table only), and held bytes, items and sites per load. |
| `Retention_ScanHealth`, `Retention_ScanFailure` | Every site in exactly one outcome (from the engine visit ledger and the newest visit), and the failed and parked sites with the ledger's text. |
| `Retention_ActionRule`, `Retention_Action` | The findings and their switches; `Retention_Action` has exactly the columns Pack (`retention`), Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo. Rules: `held-exceeds-live` (a site that holds more than it lives with; needs the usage report), `never-released` (held content that no retention row matches), `scenario-frees` (a scenario that frees `WhatIfFreeNowGb` more than the policy in force, now), `version-heavy` (versions are `VersionSharePercent` or more of the held bytes). |

**The release date of an item** is the later of (start date + RetainDays) and (the date it entered the library + `MinDaysInLibrary`): the timer job of
SharePoint only looks at content that has been in the library for more than 30 days and runs every seven days (Microsoft Learn, "Learn about retention for
SharePoint and OneDrive"). What is released goes to the second-stage recycle bin and is deleted for good after 93 days: the storage comes back up to 93 days
later than the release date, which the views do not add. An item is **Dated** (a release date), **Permanent** (a rule with `forever`), **NoPolicy** (no rule
matches: never released) or **Implausible**.

**Implausible dates.** An item whose created, modified or entered date is before `ImplausibleBeforeYear`, is later than tomorrow (of the as-of date), or that has
no usable date at all, is counted separately (`Retention_Site.ImplausibleItems`, the card on the Overview) and left out of every projection and every
"freed" number. The same goes for a date that is not a real calendar day.

**Precedence of the policy scopes.** Per item the first of these wins:

1. a `Label` row for the item's retention label (case ignored);
2. a `SiteUrl` row for the site: an exact address beats a prefix (a key ending in `*`), a longer prefix beats a shorter one;
3. a `Classification` row for the site's classification;
4. an `All` row.

Inside one scope and for equal keys the row lower in the setup table wins. A scenario does not replace the retention in force, it **adds rows to it**: a
scenario row beats a policy row of the same scope and key; a more specific policy row still beats a more general scenario row (a scenario "All, 180 days"
does not touch the sites that a `Classification` or `SiteUrl` row of the policy already covers; write a row of that scope in the scenario). This is a stated
choice, not Purview's rule: Purview keeps content for the longest retention of all policies that apply (the first principle of retention). `RetentionPolicy` is
a description of what you know to be in force, one answer per item, so that a what-if can be computed.

## Kept results

`reports\retention\kept.txt` keeps `Retention_SiteDay` (the aggregate per scenario, site and release day, with indexes on scenario, site and month) and the views built on it: `Retention_Site`, `Retention_Release`, `Retention_WhatIf`, `Retention_WhatIfTotal`, `Retention_WhatIfSite`, `Retention_Projection`, the four scans (`Retention_Extension`, `Retention_AgeBucket`, `Retention_LabelSummary`, `Retention_VersionBucket`), the counters and `Retention_Action`. Only `Retention_SiteDay` reads the held items; every view after it reads that table, so the what-if pages cost the same at any number of items once it is built. The views over it that compare with the as-of date are kept too, so after a change of `AsOfDate` in the setup table (or when the day changes and no load has come), run `-RefreshKept`. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report retention -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results").

## What is collected, and privacy

The collector `collectors\spo-site-preservation-hold.ps1` is a visit feed over the sites of `spo-sites` (not personal sites), with the same permission as the
other site collectors (SharePoint `Sites.FullControl.All`, application), GET only. Per held item it lands: the item id, the **file extension** (lower case,
letters and digits only), the size of the current version, the total size with versions, a second total size field, the version string and count, created,
modified, the date the file entered the library, the retention label name and when it was written. It never requests or lands a **file name, a path, an address
of an item, or the name or address of a person**. Per site it lands one visit row: state (`Active`, `NoLibrary`, `Deleted`, `Locked`), items read, pages,
folders skipped, whether it was truncated, the library's own item count, and the held and current bytes. A site without the library is the normal answer
`NoLibrary`, not an error. The collector keeps nothing between visits; the engine's visit ledger gives the budget (`-BudgetMinutes`), the resume and the failure
parking.

Large libraries are read in `Id` order, 5000 at a time, each page filtered on `Id` greater than the last one seen (`Id` is indexed, so the list view threshold
of 5000 items is not hit by a filter on an unindexed column, however large the library). A site stops at `maxItemsPerSite` (default 100000) or
`maxMinutesPerSite` (default 30), set under `collectors.spo-site-preservation-hold` in the config; it is then marked `Truncated = 1` and every number about it
is a lower bound (page 6 counts such sites).

## Known limits

- **Scale.** The numbers in this item are for the views read directly. `kept.txt` now keeps `Retention_SiteDay` and the views on it as tables (see "Kept results" above), so a panel reads a table and the build after each load pays this cost, once. `Retention_SiteDay` is a view over every held item and every scenario. Nothing a panel reads is per item, but the aggregate has to be computed
  from the items each time a panel runs, and in SQLite that costs a fixed time per item and scenario, so it grows linearly with the items and the scenarios. The views of the policy in force and the scan views are the faster ones; the views that compare scenarios (`Retention_WhatIf`, `Retention_WhatIfTotal`, `Retention_WhatIfSite`, `Retention_Action`) are slower; `Retention_Site`, `Retention_Extension`, `Retention_VersionBucket` and `Retention_AgeBucket` are the slow ones at a very large item count. **Views alone are not enough at a very large number of sites and items** (the refresh of one panel for one scenario takes very long). No timing of a real store is published.
  Grouping the items first by site, label and the three dates would shorten the views but
  not change the order of magnitude. After each load of the feed these would have to be **kept as tables** and the views pointed at them:
  `Retention_SiteDay` (columns Scenario, SiteId, Kind, ReleaseDate, ReleaseMonth, Items, HeldBytes, VersionBytes, CurrentBytes, VersionedItems, OldestHeld; it does
  not depend on the as-of date, so it is rebuilt when a load, the policy or a scenario changes), and one small table each for `Retention_Extension`,
  `Retention_AgeBucket`, `Retention_LabelSummary` and `Retention_VersionBucket` (one row per bucket; the age buckets depend on the as-of date). `Retention_Site`,
  `Retention_Release`, `Retention_WhatIf*`, `Retention_Projection` and `Retention_Action` then read at most sites x months rows. Only the item rows of the sites
  that were visited in a load change, so the kept table can be updated per site. Indexes the store should have: on the landing table `Spo_SitePreservationHold`
  the collector's header already declares `SiteId` and `SiteUrl` (the engine adds the load and item key index); on the kept `SiteDay` table
  `(Scenario, SiteId, ReleaseMonth)` and `(Scenario, ReleaseMonth)`, so that the per-site and per-month views are index range reads. A view cannot carry an
  index, and the report installer only creates views.
  The views are written so that SQLite joins each item to its site policy through an index (SiteId is compared as landed, the collector lands it in lower
  case, and the item side is the outer loop): a join written the other way round takes very much longer.
- **A load is not the whole tenant.** A visit load reads the sites that were due; the history line is what each load found. A projection from an earlier load
  cannot be compared with today's real curve unless the projection is kept per load (a small table: load, month, projected bytes).
- **Money** is the gain within 12 months in GB (1024 x 1024 x 1024 bytes) times the yearly price: the yearly storage cost that stops once the extra content is
  released. It does not reduce a purchased quota by itself; recycle bin time (up to 93 days) is not added.
- **Share of tenant storage and live content** need a site usage report feed with `Storage_Used__Byte_` per site (`Report_SharePointSiteUsageDetail`), which the feed `graph-report-sharepoint-site-usage` lands; without that feed they stay empty and say so. Whether the used storage of a site includes the Preservation Hold library is not verified (VERIFY ON TENANT).
- **Item-level retention** (a label on one file with its own period) is only as good as the label name the library exposes; the report resolves a label by name
  against `Label` rows. Disposition review, holds from eDiscovery and "other retention applies as well" are not known to the report: it computes what one
  description of the retention would release, which is what a what-if is.
- Sub-sites: the library of a site collection is read at the root web only.
- Everything is days: no calendar-year arithmetic, no time of day.

## Unverified points (VERIFY ON TENANT)

None of this has run against a tenant. The collector marks each one next to the line:

- The library's internal URL name `PreservationHoldLibrary` (documented in guides, not in a Microsoft reference), that `GetList('<site path>/PreservationHoldLibrary')`
  answers for a hidden list, and the English title `Preservation Hold Library` as the second way in.
- That a site without the library answers 404 and not 500 (a 500 would be an Error with attempts, then parked).
- The field names and meaning: `File_x0020_Type`, `SMTotalSize` (size with versions and metadata) against `SMTotalFileStreamSize` (stream sizes), `OData__UIVersionString`
  (the version count is taken as the major number of this string), `OData__ComplianceTag` and `OData__ComplianceTagWrittenTime`. Each is asked for only when the
  field list of the library has it (a `$select` naming a missing field fails the call).
- `$expand=File` with `File/Length`, `File/TimeCreated` and `File/TimeLastModified`, and **which pair of dates is the date the item entered the library**:
  the file dates of the library (used as `EnteredUtc`) or the item's own `Created` and `Modified`, which may carry the dates of the original file. The views take
  the entered date, else modified, else created, as "held" date.
- That the timer job rules quoted above (30 days, seven-day cycle, 93 days in the second-stage recycle bin) hold for the tenant, and that a version of a file is
  held with the file (one file in the library) so that `TotalSizeBytes` covers its versions.
- That the classification of a site is in the property bag under `ClassificationPropertyKey`; if it is not, `Classification` rows match nothing.
- Whether `getAllSites` lists every site collection that has a library, and the permission: `Sites.FullControl.All` is declared as for the other site collectors;
  a narrower application permission that can read a hidden library was not found.
