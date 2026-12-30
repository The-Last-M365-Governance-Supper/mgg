# Grafana dashboards: SharePoint sites

`reports\sites\grafana\` holds nine Grafana dashboards, one per question, over the views of the sites report (`reports\sites\views.sql`).
The engine only collects; the dashboards only read views. Install the views with
`pwsh -NoProfile -File src\Install-MggReport.ps1 -Report sites`.

**Not rendered yet.** These dashboards have not been opened in Grafana. What was checked is the JSON (it parses, uids, tag strip, data links,
the fixed colours) and that every panel query runs on fixture stores (`tests\Test-SiteDashboards.ps1`). Layout, colours and the hidden key columns follow the licence pages; these pages have not been looked at in Grafana.

## What is collected, and what is not

The report builds on what the site collectors land today: the site list (`spo-sites`), the owners and administrators of each site (`spo-site-owners`),
the root web (`spo-site-web`), the property bag (`spo-site-propertybag`), the tenant-administration properties of each site (`spo-site-admin`: search restriction, sharing, lock, label), the root-web permissions (`spo-site-access`: who holds a role, Everyone and Everyone except external users included), the groups with their members (`graph-groups`) and the users (`graph-users`).
**Two facts the pages need are not collected by any feed yet** (a third, the group owners, has a collector, `graph-group-owners`, written for another report: this report reads its table). The views read them from landing tables that the installer makes empty, so every view and
every page works without them and says what is missing (see "Missing facts, proposed feeds"):

| Missing | Landing table | Pages it fills |
|---|---|---|
| Storage used, quota, template, last activity, file counts per site | `Report_SharePointSiteUsageDetail` | Storage, Activity (size, inactive and large), Overview (storage card), Change log (storage jumps) |
| Sharing setting, lock and archive state, sensitivity label, Teams connection, group id | `Spo_SiteAdmin` (feed `spo-site-admin`, one visit per site) or `Spo_TenantSite` (a sweep, not built) | Sharing (setting, more open than tenant), Lifecycle (locked, read-only, archived), Exposure and access |
| Owners of each group (collector `graph-group-owners` exists; this report only reads its table) | `Entra_GroupOwner` | Ownership (group owners against site owners) |

The site list (`spo-sites`) does not land a group id. The group id of a site comes from the owner visit, the root web visit or the tenant properties;
a site that none of them has read has no group id, so "group deleted" is only judged for sites a visit has read.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text, row). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | Options as in `docs\grafana-licences.md`. |
| The sites report in the store | `reports\sites\views.sql` | See above. |
| Feeds | `spo-sites` (needed for a first page); `spo-site-owners`, `spo-site-web`, `spo-site-propertybag`, `spo-site-admin`, `spo-site-access`, `graph-groups`, `graph-users` (optional, each adds columns and rows) | Each with at least one complete load. |

## Import

1. **Dashboards** > **New** > **Import**, upload each `sites-*.json` (or all nine through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page; the strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-sites`. The titles start with a number to keep the pages in order.

## Variables

| Variable | Pages | What it does |
|---|---|---|
| `ds` Data source | all | Which SQLite data source the panels read. |
| `kind` Kind | 2, 3, 4 | Personal, Group-connected, Communication, Channel, Team site, Other. Default All. Use it to leave personal sites (OneDrive) out. |
| `label` Property label | 6 | The labels you gave property-bag keys in `SitePropertyMap`. Default All. |
| `site` | 9 | Text box: a site address or its exact title. The list on the page finds sites by part of the name; the other pages link here with the box filled in. |
| `search`, `grant` (query variables), `site`, `who` (text boxes) | 6 | The two filters of the sites table (search restriction; Everyone grant), the site address of the drill-down and the person or group of the reverse lookup. |

## The pages

Each page has its question as description and header band, and a Data as of card (the oldest last complete load of the feeds the page needs; "not loaded yet" when one has none).

| Page (file, uid) | Question | Panels | Views |
|---|---|---|---|
| 1 Overview (`sites-overview.json`, `mgg-site-overview`) | What do we have and what needs a decision? | Two large cards with history (sites, storage used); four status cards (high, medium, low findings, sites with a reason); sites by kind; findings by rule and priority; **scan health** (per visit feed: visited, not yet visited, failed, running); sites over time; the one **Needs attention** table (Site_Action) | `Site_Counter`, `Site_CounterHistory`, `Site_Inventory`, `Site_Action`, `Site_ScanHealth` |
| 2 Storage (`sites-storage.json`, `mgg-site-storage`) | How much storage, against the entitlement, held by whom, growing where? | Cards: used, entitled and purchased, percent of entitlement, sites in the report; used against entitlement; by kind; by template; largest sites; biggest growth between the two newest loads; over time; table of the 100 largest | `Site_StorageEntitlement`, `Site_Inventory`, `Site_Change`, `Site_CounterHistory` |
| 3 Activity (`sites-activity.json`, `mgg-site-activity`) | Which sites are used, which inactive, which inactive sites are large? | Cards: active, inactive, inactive and large, no data; active/inactive share by kind; days since activity; storage held by inactive sites; table of inactive sites, largest first | `Site_Inventory`, `Site_Flag` |
| 4 Ownership (`sites-ownership.json`, `mgg-site-ownership`) | Who owns the sites; which have nobody; whose group was deleted; where do the two owner lists disagree? | Cards: no owner, owners gone, one owner, guest owner, everyone is owner, **group deleted, site remains** (count and storage); sites by number of owners; owner scan status; problems by kind; table of sites whose group was deleted (by storage); table comparing group owners with site owners | `Site_Counter`, `Site_Inventory`, `Site_Flag`, `Site_OwnerMismatch` |
| 5 Sharing and exposure (`sites-sharing.json`, `mgg-site-sharing`) | How open are the sites; who can reach them through the group, and who directly? | Sharing setting cards and charts; **section "Access through the team or group membership"** (public groups, guest members, visibility, table of groups with members and guests); **section "Access granted directly on the SharePoint site"** (everyone as owner, guest owners, principals by kind, table of broad or outside principals). The two sections are separate rows and never merged | `Site_Inventory`, `Site_Counter`, `Site_GroupAccess`, `Site_Owner`, `Site_Flag` |
| 6 Exposure and access (`sites-exposure.json`, `mgg-site-exposure`) | Which sites are kept out of organisation-wide search and Copilot, and who can reach each one (Everyone, guests, people)? | Cards: restricted, not restricted, unknown, not read; open to everyone; **open to everyone and not restricted from search (the worst combination)**; sites with guests; search restriction by kind and by template; a table of sites with two filters; the table "open to search and looks sensitive"; the drill-down "who has access to the chosen site"; "sites a person or group can reach"; scan health of the two feeds | `Site_SearchExposure`, `Site_Counter`, `Site_AccessBase`, `Site_PersonGroup`, `Site_ExposureScanHealth`, `Site_Inventory` |
| 7 Lifecycle (`sites-lifecycle.json`, `mgg-site-lifecycle`) | When created, which locked, read-only or archived, how classified? | Cards: open, locked or read-only, archived, no longer answer, no created date; sites created per month (running total by kind); lifecycle status; classification; values of a chosen property label; table of sites not Open | `Site_CreatedMonth`, `Site_Inventory`, `Site_Property` |
| 8 Change log (`sites-changes.json`, `mgg-site-changes`) | What changed between the two newest loads? | Cards: created, deleted, owners added and removed, storage grew and shrank; changes by kind; sites over time; table of changes | `Site_Change`, `Site_CounterHistory` |
| 9 Look-up (`sites-lookup.json`, `mgg-site-lookup`) | Everything about one site | Cards: site, kind, used, last activity, status, sharing, reasons; matching sites; owners and administrators; access through the group; changes; mapped properties | `Site_Inventory`, `Site_Flag`, `Site_Owner`, `Site_GroupAccess`, `Site_Change`, `Site_Property` |

Every site name in a table or bar chart on pages 1 to 8 is a data link to the Look-up with the site filled in (`/d/mgg-site-lookup?var-site=<key>`); on page 6 it is also a link to the drill-down of that page.
The Look-up and Exposure and access are the pages with more than two tables.

## Exposure and access (page 6)

Two feeds, both one visit per site that is not personal, weekly, both with `Sites.FullControl.All` (the same permission and the same accepted risk as the other SharePoint feeds, `docs\security-assessment.md`).

**`spo-site-admin`: the tenant-administration properties, above all `RestrictContentOrgWideSearch`.** Restricted Content Discovery keeps a site out of organisation-wide search and Copilot. One GET per site against the **admin** host: `GET https://<tenant>-admin.sharepoint.com/_api/SPO.Tenant/sites('<site id>')`. The host is built from the site host
(`contoso.sharepoint.com` and `contoso-my.sharepoint.com` both give `contoso-admin.sharepoint.com`); anything that does not fit is refused before a call. It lands `Spo_SiteAdmin` (key `SiteId`, `SiteUrl`; the columns `RestrictContentOrgWideSearch`, `SharingCapability`, `LockState`, `SensitivityLabel`,
`RestrictedAccessControl`, `RestrictedAccessControlGroups`, `DenyAddAndCustomizePages`, `ConditionalAccessPolicy`, `BlockDownloadPolicy`, `ArchiveStatus`, `IsTeamsConnected` and more, as returned, and the whole answer in `AnswerJson`) and `Spo_SiteAdminVisit` (state Active, Deleted, Locked, NotFound or Denied).
Setting `collectors.spo-site-admin.keepAnswerJson` to false drops the JSON column (the answer is 5 to 10 KB per site).

- **Where it is documented.** Microsoft documents the property only through the PowerShell cmdlet (`Set-SPOSite -RestrictContentOrgWideSearch`, `Get-SPOSite ... | Select RestrictContentOrgWideSearch`, https://learn.microsoft.com/en-us/sharepoint/restricted-content-discovery). No Microsoft page documents a REST form. The GET above is the one the PnP CLI uses (`src/utils/spo.ts`, `SPO.Tenant/sites('<id>')?$select=OwnerLoginName`); the POST forms (`GetSitePropertiesByUrl`, `GetSitePropertiesFromSharePointByFilters`) are what the cmdlets use. **The whole call is `VERIFY ON TENANT`.** A tenant that refuses it shows as Denied or NotFound per site, and the pages say "not read", not "not restricted".
- **Licence.** The feature needs SharePoint Advanced Management; without it the value is absent. Microsoft says the capabilities are available when at least one user holds a Microsoft 365 Copilot licence or when the SharePoint Advanced Management Plan 1 add-on is bought (https://learn.microsoft.com/en-us/sharepoint/sharepoint-advanced-management-prerequisites); the exact packaging is `VERIFY ON TENANT`. A tenant without it may return no such property, or false: the feed lands what comes, an absent property is an empty column and a false one is 0.
- **Why a visit and not one list.** `Get-SPOSite -Limit All` pages the tenant through a POST, which this product does not use. A GET list under the tenant object may exist (`VERIFY ON TENANT`); if it does, one sweep of a few hundred pages would replace one visit per site and the same table could be filled from it. One visit per site costs two calls (the site id from the site, then the admin call); the calls per week grow with the number of sites.

**`spo-site-access`: who holds a role on the root web.** `GET /_api/web/roleassignments?$expand=Member,RoleDefinitionBindings` (every principal with its roles) and, for each SharePoint site group that holds a role, `GET /_api/web/sitegroups/getbyid(<id>)/users`. It lands `Spo_SiteRoleAssignment` (one row per principal and role: login name, title, e-mail, principal type, role id, name and kind, base permissions), `Spo_SiteGroupMember` (the members of each group) and `Spo_SiteAccessVisit`.
Paging: 500 per page, the next link is followed. A site is capped at `maxRowsPerSite` (default 20,000 role and member rows) and `maxMinutesPerSite` (default 10); a site that reaches either is landed as far as read and marked `Truncated` (the assignments are read first, so what is missing is the tail of the member lists).
**Not read, on purpose:** unique permissions below the root web (subsites, lists, folders, files) and sharing links. Those need a deep scan of every item. A site that looks closed here can still have an open folder. Entra group members are not expanded in the views; a Microsoft 365 group claim is one principal. `Spo_SiteAccessVisit.GroupsNotRead` counts site groups that did not answer.

**Views.** `Site_AdminSetting` (one row per site, kept): the properties as words, `ReadStatus` (Read, Not read yet, Site gone, Locked, Not found, Not allowed, Not collected) and `SearchRestriction` (Restricted, Not restricted, Unknown, Not applicable for personal sites) with `UnknownReason`.
`Site_AccessBase` and `Site_Access` (one row per site and principal: kind User, Guest, Security group, Microsoft 365 group, Everyone, Everyone except external users, App, System, SharePoint group, Other claim; highest role; direct, via site group or via Microsoft 365 group claim; Limited Access (RoleType kind 1) and Web-Only Limited Access (kind 9, `RestrictedGuest`) do not count: they only open a single shared item); `Site_AccessSummary` (kept: people, guests, groups, full-control holders, Everyone and EEEU, best role given to them, `LimitedOnly` = principals whose only roles are the two limited ones, so a page can say "N permissions, M limited access only", and `EveryoneDirect`);
`Site_EveryoneGrant` (kept: the sites where an everyone claim holds a role, with the site's group status and `ExpectedByDesign`, `PrivateGroupMismatch`); `Site_SearchExposure` (kept, one row per site that is not personal: search restriction, sharing, label, storage, owners, group, access, and the data-driven signals Label, ExternalSharing, OwnersGone, GroupGone); `Site_ExpectRestricted`; `Site_PersonGroup`; `Site_ExposureScanHealth`.
Role kinds are the values of the SharePoint `RoleType` enumeration (0 None, 1 Guest = Limited Access, 2 Reader, 3 Contributor, 4 WebDesigner, 5 Administrator, 6 Editor, 7 Reviewer, 8 RestrictedReader, 9 RestrictedGuest = Web-Only Limited Access, 255 System). Microsoft's reference (https://learn.microsoft.com/en-us/dotnet/api/microsoft.sharepoint.client.roletype?view=sharepoint-csom) lists 0 to 8 and 255 and gives no descriptions; 9 `RestrictedGuest` is in the member list of the client library (https://github.com/sharepoint/sp-dev-docs/issues/10428) and in PnP (https://pnp.github.io/pnpcore/api/PnP.Core.Model.SharePoint.RoleType.html). The kind 9 rows can be a large share of all role rows; counted as read access they inflate every count of who can reach a site.
The everyone claims are recognised by login name: Everyone `c:0(.s|true`, Everyone except external users `c:0-.f|rolemanager|spo-grid-all-users/<tenant id>` (`VERIFY ON TENANT`). `Site_Inventory` also reads `Spo_SiteAdmin`, so sharing, lock, archive state, label and Teams connection fill from this feed; a numeric `SharingCapability` is turned into its name (0 Disabled, 1 ExternalUserSharingOnly, 2 ExternalUserAndGuestSharing, 3 ExistingExternalUserSharingOnly: `VERIFY ON TENANT`).

**Rules** (in `Site_Action`, switchable and re-prioritised through `SiteRule`, like the others):

| Rule | Fires when | Default |
|---|---|---|
| `EVERYONEPRIVATEGROUP` | Everyone or Everyone except external users holds a role on the root web of a site whose linked Microsoft 365 group is **Private**: the group says members only, the site says everyone (a mismatch between the group's privacy and the site's grant) | enabled; priority 1 |
| `EVERYONE` | Everyone or Everyone except external users holds a role on the root web, and it is neither expected by design nor the private-group mismatch: a site with no group, a group that is gone or not loaded, any direct grant, Everyone (with external users) on any site | enabled; priority 1 when the role allows editing (Contribute or above), else 2 |
| `EVERYONEOPENSEARCH` | the same grant as `EVERYONE` or `EVERYONEPRIVATEGROUP` (never one that is expected by design), and the site is not restricted from search (anyone in the organisation can surface the content, also through Copilot) | enabled; priority 1 |
| `SEARCHOPEN` | the site matches a row of the setup table `SiteExpectRestricted` and is not restricted from search | **switched off**; add `SEARCHOPEN,1,2` to `SiteRule` to switch it on |

**Expected by design, and the reverse.** Microsoft 365 puts Everyone except external users into the members group of a public group's site, so on a Public group's site that claim, held only through a site group, is **expected by design**: it is not an action and is in no rule. It is counted (`ExpectedByDesign` in `Site_EveryoneGrant` and `Site_SearchExposure`, `ExpectedByDesignSites` in `Site_Counter`). Everyone (including external users) and any direct grant stay findings on a public group's site. The reverse, a Public group whose site has no everyone grant, is **not an action** (an organisation may have removed the grant on purpose); `PublicGroupNoGrant` in `Site_SearchExposure` and `PublicNoGrantSites` in `Site_Counter` expose it. The group's state is `GroupStatus` (No group, Not loaded, Gone, Public, Private, Other). The facts (`HasEveryoneGrant`, `EveryoneOpenSearch`, the dashboard counts) are unchanged and include the by-design grants; the columns `EveryoneFinding`, `EveryonePrivateGroup` and `EveryoneOpenSearchFinding` are what the rules read. A public-group site carries the claim by design; a private-group site that carries it is the finding. The site group is not checked by name (it is localised): any site group that holds the claim counts.

`SiteExpectRestricted` (`Kind, Name, Value`, example `reports\sites\setup-tables\SiteExpectRestricted.example.csv`) maps sites to "should be restricted" without any built-in organisation logic: `Kind` SensitivityLabel with `Value` the label id as SharePoint returns it for the site; `Kind` Property with `Name` a label from `SitePropertyMap` and `Value` the value, or `*` for any value. Matching ignores case.

**Reading the page.** "Unknown" is never counted as "not restricted". A card is 0 and a table says why when the feed has not run, when the tenant does not return the property or when the app was not allowed. "Looks sensitive" is a plain count of data signals, no judgment, and external sharing is on for most sites of most tenants, so read the signal list and not only the count.
The drill-down reads one site in milliseconds; the person lookup reads all permission rows (it grows with the number of permission rows) and follows a Microsoft 365 group claim to its members only when the groups and users feeds are loaded (direct members; nested groups, Entra security groups and a group's owners claim are not expanded, and the page says so).

**Cost.** The slow views are `Site_AccessSummary` and `Site_EveryoneGrant` (they read every permission row); `Site_AdminSetting`, `Site_SearchExposure`, `Site_Action` and `Site_Counter` are fast; on the page every card, the sites table and the drill-down are fast and "sites a person can reach" is the slowest. The per-principal view `Site_Access` is not kept and not meant for one site: filtering it by site reads every permission row; the page groups `Site_AccessBase` with the address in the WHERE instead.

## Colours

Core panels only. The look follows the licence Overview: header band and Data as of; two large cards with a history line and four status cards; charts of comparison as horizontal bars; one table at the bottom of the Overview.

- **Identity colours, the same on every page.** Kind: Personal `#7e8a97`, Group-connected `#338ced`, Communication `#9887ef`, Channel `#00a888`, Team site `#e76624`, Other `#a3a3a3`. Priority: High `#dc3c3d`, Medium `#fbb315`, Low `#4c8fd6`. Activity: Active `#0aac23`, Inactive `#fbb315`, No data `#a3a3a3`. Lifecycle: Open `#4f6d9a`, Read-only `#c2761b`, Locked `#b5527a`, Archived `#7e8a97`, No access `#dc3c3d`, Gone `#6a1b9a`. Sharing setting: Organisation only `#1757ac`, Existing guests `#4c8fd6`, New and existing guests `#fbb315`, Anyone `#dc3c3d`. The test checks that every series named like a kind or a priority has its colour.
- **Status colours only for status.** Good `#0aac23`, warning `#fbb315`, critical `#dc3c3d`: a card is green at 0 and amber or red from 1. A count that is not a status is blue or its identity colour.
- **Empty panels say why**, in one explanatory row ("Needs the usage report feed...", "Set ClassificationLabel in SiteSetting...", "Needs a second complete load of the feeds").

## Setup tables

Four optional files (`reports\sites\setup-tables\*.example.csv`; format and loading as in `docs\setup-tables.md`). An absent or empty table means the defaults.

| Table | Columns | Meaning |
|---|---|---|
| `SiteSetting` | Setting, Value | `InactiveDays` 180, `LargeSiteGB` 10, `QuotaWarnPercent` 90, `StorageJumpPercent` 50, `StorageJumpMinGB` 1, `GroupGoneMinGB` 1, `TenantSharing` (empty: the most common setting stands in), `ClassificationLabel` (empty: no classification is read). |
| `SiteRule` | Rule, Enabled, Priority | Switch a rule off (`0`, `false`, `no`, `off`) or give it priority 1, 2 or 3. No row means enabled with the default priority. |
| `SitePropertyMap` | PropertyKey, Label | Which property-bag keys become labels: any key, no code. Keys are matched without regard to case. `Site_Property` shows the mapped values; the Lifecycle page charts them. |
| `SiteStorageEntitlement` | Kind, Label, Gigabytes | `Kind` is `Entitled` or `Purchased`; one row per source; 1 TB = 1024 GB. The Storage page shows used against the sum. |

## Views and rules

Every view has its rule written above it in `views.sql`; this is the summary. Keys: `SiteKey` is the site URL in lower case without a trailing slash.

| View | What it is |
|---|---|
| `Site_Setting` | One row of thresholds and two choices, from `SiteSetting`. |
| `Site_Rule` | The fourteen rules with default priority, `Enabled`, `Priority` and `PrioritySet` from `SiteRule`. |
| `Site_Property` | Property-bag values of the keys named in `SitePropertyMap`, with their label. |
| `Site_Inventory` | One row per site collection (personal sites included): kind, template, created, group and its visibility, owner counts, size and quota, last activity and status, lifecycle status, sharing setting, classification. |
| `Site_Flag` | The clean-up reasons as 0/1 columns and `FlagCount`, `FlagList`; one row per site, nothing hidden. |
| `Site_Action` | One row per finding: Pack (`sites`), Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo. |
| `Site_Owner` | Owners and administrators of each site, one row per principal, with what each is and whether the account is enabled. |
| `Site_Ownership` | The ownership contract view for the home page (`docs\reports.md`): one row per site and person who owns or administers it (a person once, even as administrator and as member of the owners group), with the state Active, Disabled, Gone (not in the directory) or Guest, the number of owner principals of the site and 1 when the person is the only one. Groups, apps and "everyone" are counted but get no row. |
| `Site_OwnerMismatch` | Per group-connected site: people on the site side, owners on the group side, who is only on one side. |
| `Site_GroupAccess` | Per group-connected site: the group, its visibility, direct member count and guest members. |
| `Site_CreatedMonth` | Sites created per month and kind, with running totals. |
| `Site_StorageEntitlement` | One row: entitled, purchased, used, percent used and a status. |
| `Site_ScanHealth` | Three rows (owners, root web, property bag): sites in scope, visited, waiting, failed, from the engine's visit ledger. |
| `Site_Change` | Created, deleted, owner added and removed, storage grew and shrank between the two newest complete loads. |
| `Site_Counter` | One row of headline numbers; each equals the count of a list view. |
| `Site_CounterHistory` | Headline numbers per complete load. |

**Clean-up reasons (flags).** All are facts about the site; the setup rules decide only which become findings and at which priority.

| Flag / Rule | Priority | A site has it when |
|---|---|---|
| `NoOwner` | 1 | The owner visit read the site (not personal) and found no person and no owning group among its owners and administrators. |
| `OwnerGone` | 1 | Owned by people only, and every one is disabled or no longer in the directory (needs users loaded). |
| `OpenToEveryone` | 1 | "Everyone" or "everyone except external users" is an owner or administrator. Only the owner level is read: see the missing facts. |
| `GroupGone` | 1 if the site holds at least `GroupGoneMinGB` (1), else 2 | The site carries a group id and that group is not in the newest groups load. Reads NULL on `Site_Inventory` when no groups load exists. `GroupLastSeen` is the end of the last load that still had the group. The site survives its group, usually because a retention policy or hold covers it; the right reader is the retention administrator, not the former owners. A `SiteRule` priority overrides the size rule. |
| `ExternalOwner` | 2 | A guest is an owner or administrator. |
| `InactiveLarge` | 2 | Inactive (see `Inactive`: needs a usage report row) and at least `LargeSiteGB` used. |
| `NearQuota` | 2 | At least `QuotaWarnPercent` of the storage limit used. |
| `OpenerThanTenant` | 2 | The site's sharing setting is more open than the tenant default. |
| `SingleOwner` | 3 | Exactly one person and no owning group. |
| `PublicGroup` | 3 | The connected group is public. |
| `Inactive` | 3 | The newest use in the usage report is older than `InactiveDays` before the report's refresh date (`ReportAsOfUtc`, never today), and the report has a row and a date for the site. A site the usage report does not list (or any site when the report table is empty) is `No data` in `ActivityStatus`, never inactive: a silent source is a warning, not a zero (`NoActivityDataSites` in `Site_Counter` counts them). A site that is also large gets `InactiveLarge` only. |
| `Locked` | 3 | Locked, no access, read-only or archived. |
| `SiteGone` | 3 | A visit got 404 for a site still in the site list. |
| `NoClassification` | 3 | `ClassificationLabel` is set, the site is not personal, and the mapped property is missing or empty. |

Not hidden by default: personal sites (OneDrive) are in every list and count, named by Kind; a rule you switch off is the only thing that leaves `Site_Action`.
Owner rules only judge sites the owner visit has read: a site not yet visited is "Not scanned", a personal site is "Not collected" (the visit collectors skip personal sites).

**Two kinds of owner.** `Site_OwnerMismatch` keeps the owners of a Microsoft 365 group (group side) apart from the administrators and owners-group members of the
SharePoint site (site side): they are managed in different places and often disagree. The group side needs the group owners (`Entra_GroupOwner`, collector `graph-group-owners`); until it has run
then the group-side columns and `Differ` are NULL and the page says so. A site that lists the group's owners as a single claim counts as agreeing.

**Two kinds of access.** The Sharing page separates access through the team or group membership (`Site_GroupAccess`: members and guest members of the group) from access granted
directly on the site (`Site_Owner`: owners and administrators only). Site members and visitors, site groups and sharing links are not collected, so the direct section is the
owner level only and says so.

## Kept results

`reports\sites\kept.txt` keeps `Site_Inventory`, `Site_Flag`, `Site_Action`, `Site_Counter`, `Site_Owner`, `Site_Ownership`, `Site_OwnerMismatch`, `Site_GroupAccess`, `Site_CreatedMonth` and `Site_Change` as tables, with indexes on `SiteKey`. They are slow at large size, which is why they are kept. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report sites -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results").

## Known limits

- **Owners through a group are not expanded.** `graph-groups` lands members, not owners. A site owned through its group's owners claim counts as owned and is never a one-owner site; who those owners are is the missing group-owner feed.
- **Two kinds of date, two columns, never combined**: `ReportLastActivity` is the usage report's last activity date (with `ReportAsOfUtc`, the report's refresh date, and `ReportLagDays`, how many days it was behind the load); `ObjectLastModified` is the latest of the dates read from the site itself (the tenant property's last content change, the root web's last item change, the site list's last modified time). The later of the two is never taken as the activity: the status, the day count and the history counters use the usage report alone, counted to its refresh date and not to the clock or the end of the load. `ActivityData` says which source spoke (Usage report, Site data only, None).
- **The tenant sharing default is a stand-in** (the most common setting among the sites) unless you set `TenantSharing`.
- **Direct members of groups only**: nested groups count as one member each; a guest in a nested group is not counted.
- **Visit feeds compare only sites read in both loads** (owner changes), and are weekly: the change log is as fresh as the visit.
- **Multi-geo tenants**: `getAllSites` answers one geography per call (a note in the collector).
- **Concealed names**: if the tenant conceals user, group and site names in Microsoft 365 reports (the default), the usage report owner columns are hashed; the report does not depend on them (owners come from the owner visit). Microsoft also lists `Site Id` and `Site URL` of the site usage report among the concealed properties, so on such a tenant the usage figures cannot be matched to `Spo_Site`; see `docs\field-guide\data-mapping.md`, section 10.

## Missing facts, proposed feeds

Public APIs, to be checked on a tenant. The two Graph usage report feeds below now exist (their endpoints, columns and the concealed-names rule are in `docs\field-guide\data-mapping.md`, sections 10 and 11); the other rows are still proposals:

| Fact | Proposed feed | API | Permission |
|---|---|---|---|
| Storage used, quota, template, last activity, file counts per site | `graph-report-sharepoint-site-usage` **exists** (header-only collector like `graph-report-mailbox-usage`; `Report_SharePointSiteUsageDetail`) | `GET /reports/getSharePointSiteUsageDetail(period='D180')?$format=text/csv` | Graph `Reports.Read.All` (application) |
| Sharing setting, lock state, archive state, sensitivity label, Teams connection, group id, template | per site: `spo-site-admin` (`Spo_SiteAdmin`) **exists**. All sites in one list: `spo-tenant-sites` (`Spo_TenantSite`), still a proposal | per site: `GET /_api/SPO.Tenant/sites('<id>')` on the admin host (see "Exposure and access"). One list: `POST /_api/SPO.Tenant/GetSitePropertiesFromSharePointByFilters` (the call behind `Get-SPOSite -Limit All`) would need a read-only POST and its allow-list entry; or a GET list form, if the tenant has one | SharePoint `Sites.FullControl.All` (application) over the admin site; unverified |
| Group owners | `graph-group-owners` (`Entra_GroupOwner`): **exists** (collector written for another report), not a proposal | `GET /groups/{id}/owners` | Graph `Group.Read.All` (application) |
| Per-site sharing links (anyone, organisation, specific people) | no feed | Graph `GET /sites/{id}/drive/root/permissions` and `/drives/{id}/items/{id}/permissions` per item is too heavy to sweep; use the audit sharing events or per-site sampling | Graph `Sites.FullControl.All` or `Files.Read.All`; unverified |
| **Broad access claims at member and visitor level** ("Everyone", "Everyone except external users" granted on a site, directly or inside a site group) | `spo-site-access` (visit): **exists** (Spo_SiteRoleAssignment, Spo_SiteGroupMember). Proposed name was `spo-site-role-assignments` | Per site: `GET /_api/web/RoleAssignments?$expand=Member,RoleDefinitionBindings` and, for each SharePoint group found, `GET /_api/web/SiteGroups/GetById({id})/Users`; match login names for the everyone claims | SharePoint `Sites.FullControl.All` (application); unverified |
| Teams usage per team (messages in channels and chats, meetings, calls, active users) | `graph-report-teams-team-activity` **exists** (`Report_TeamsTeamActivityDetail`, landed raw, no view yet); a per-user Teams report (`getTeamsUserActivityUserDetail`) is not built | `GET /reports/getTeamsTeamActivityDetail(period='D180')?$format=text/csv` (v1.0, confirmed in Microsoft's documentation) | Graph `Reports.Read.All` (application) |

What each feeds or would feed: the usage report fills Storage, Activity and the storage change log; the tenant properties fill Sharing and Lifecycle; the group owners fill the Ownership comparison; the role assignments
would make the direct-access section of Sharing complete (and extend the `OpenToEveryone` rule from owner level to member and visitor level, priority 1 on sites that are not meant to be public); the Teams reports
would add a Teams usage section to Activity (a team with no messages, meetings or calls in the period and guests present) and a column to the Look-up. The Overview and every rule keep working without them.

## Unverified

- That the usage report's `Site Id` is the site collection id of `Spo_Site.SiteId` (matched first) and that `Site URL`, when the id is missing, matches `Spo_Site.WebUrl` (trailing slash removed, case ignored); and that deleted sites carry `Is Deleted = True`. In the preview data the URL column was empty and the id matched.
- The tenant property values: `SharingCapability` (`Disabled`, `ExistingExternalUserSharingOnly`, `ExternalUserSharingOnly`, `ExternalUserAndGuestSharing`), `LockState` (`Unlock`, `NoAccess`, `ReadOnly`), `ArchiveStatus` (`NotArchived`, `RecentlyArchived`, `FullyArchived`, `Reactivating`).
- That `getAllSites` lists every site collection a visit later answers 404 for, and that a site that is deleted but held by retention still appears in it (the `GroupGone` finding does not depend on that).
- The Entra group ids are lower case in `Entra_Group` and `Entra_User` (joins are plain equality for speed); the collectors lower-case the site side.
- Whether a group deleted into the recycle bin (soft-deleted) is absent from the groups delta, as assumed for `GroupGone`.
- The Exposure page, like the others, has not been opened in Grafana; its two query variables (`search`, `everyone`) are written as plain SQL queries for the SQLite plugin.
- The admin and access calls and the everyone login names: see the `VERIFY ON TENANT` notes in `collectors\spo-site-admin.ps1` and `collectors\spo-site-access.ps1`.
- The dashboards in Grafana (see the top of this page).

## Cost

Panel queries read the report views, so a panel costs what its view costs. The cards of the Overview each evaluate `Site_Counter`, which reads `Site_Flag` and so `Site_Inventory` once;
a page with many cards on a large tenant is slower than one with few. The ranking is in the next section.

Cost ranking (views counted with `SELECT COUNT(*)`, one at a time; no timings of a real store are published):

| View | Cost |
|---|---|
| `Site_Setting`, `Site_Rule`, `Site_StorageEntitlement`, `Site_ScanHealth`, `Site_Property`, `Site_CounterHistory` | fast |
| `Site_OwnerMismatch`, `Site_Owner` | a little over the fast ones |
| `Site_Inventory`, `Site_Flag`, `Site_CreatedMonth` | slow at large size |
| `Site_Counter`, `Site_GroupAccess`, `Site_Action`, `Site_Change` | slowest at large size |

**Slow at large size: `Site_Inventory` and everything built on it (`Site_Flag`, `Site_Action`, `Site_Counter`, `Site_CreatedMonth`), `Site_GroupAccess` and `Site_Change`.** They were rewritten
once (the owner aggregate reads the user table once per distinct person, a self-join in the change view became a semi-join, the monthly view materialises the inventory so that
no filter is pushed into it) and cannot go much lower: the inventory joins nine feeds per site, and a SQLite view cannot keep a copy between two queries.
The cost is spread over the four visit-shaped `_Current` views, the owner aggregate, the usage report and tenant properties and the final select; it grows linearly with the number of sites, and a page with many cards reads it once per card.
`Site_GroupAccess` is bound by the engine's delta view of the group members (`Entra_GroupMember_Current`) plus a guest lookup per member; `Site_Change` reads
two loads of the owners and of the usage report. What would bring it down is a materialised copy (a table the engine refreshes after each load), which is an engine decision,
not a view rewrite; until then the Overview and Ownership pages are slow on a large tenant and the Look-up (one site) is as slow as the inventory.

## Owner state and keys

Site_Inventory.OwnerState says what the owners are, in the words of the other packs: Owned by people, Owned through a group (an owning group, Microsoft 365 or security, and nobody listed as a person: not No owner), Owned by people and through a group, No owner, Not known (personal site, or the owner scan has not read the site). DirectOwners counts people and OwnerGroups groups, apart; Site_Ownership.OwnerCount counts people only, as in the other packs, and a site owned only through a group has no row there. Every key of the contract views is the site key (the address in lower case, no trailing slash); the pack has no entity view. Findings that propose to archive, delete or retire a site start with Check first.
