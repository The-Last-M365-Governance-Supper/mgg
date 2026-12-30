# Grafana dashboards: Mailbox access

`reports\mailboxes\grafana-generated\` holds the 21 Grafana dashboards of the mailboxes pack, one per page, over the views of the mailboxes report (`reports\mailboxes\views.sql`). They are written by `tools\New-MggGrafanaDashboards.ps1` from the page definition `reports\mailboxes\mailboxes.pages.psd1` (`docs\page-definition.md`); the hand-made pages that were here before are gone. The engine only collects; the dashboards only read views. The pack covers who can open which mailbox and by which path (Full Access, Send As, Send on behalf, folders), shared mailboxes nobody looks after, access that points at accounts that are gone, outside or everyone, and mailboxes that are no longer used or near their quota.

**What was checked.** The generated JSON is byte-identical to what the generator writes from the definition. Every panel query runs on a demo store in every state of its variables, no query names a view twice, the figures that must agree do agree (`tests\pages\mailboxes.checks.psd1`), and what each page says when one feed is missing is checked against `tests\pages\mailboxes.expected.psd1` (`tests\Test-MailboxDashboards.ps1`, `tests\Test-PlainFiguresHold.ps1`). **Not rendered by this test:** it does not open Grafana; the look of the pages was seen by the page author in a real Grafana on invented data only.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The mailboxes report in the store | `reports\mailboxes\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report mailboxes` |
| Feeds | `exo-mailboxes`, `exo-recipient-permissions`, `exo-mailbox-permissions`; optional: `exo-mailbox-folder-permissions`, `exo-mailbox-statistics`, `graph-report-mailbox-usage`, `graph-users` | Each with at least one complete load. Without an optional feed the views and pages still work and say what is missing. |

## Import

1. **Dashboards** > **New** > **Import**, upload each file of `reports\mailboxes\grafana-generated\` (or all 21 through a provisioning folder: `tools\Export-MggDashboardsForProvisioning.ps1`, `grafana\README.md`). The folder is the pack's whole set: the pack is *switched*, there is no `reports\mailboxes\grafana` any more, and `src\lib\Mgg.PackDashboards.ps1` reads the generated folder.
2. Pick the SQLite data source in **Data source** on any page; the side menu on the left (the rail of the pack) carries the choice and the filters to the other pages.
3. The uid of a page is `mggp_mailboxes_<topic>`; the Overview is `mggp_mailboxes_overview` and the Action list is `mggp_mailboxes_actions`. The pages are rewritten by `tools\New-MggGrafanaDashboards.ps1` from `reports\mailboxes\mailboxes.pages.psd1`; do not edit the JSON by hand (`docs\page-definition.md`).

## Filters

`ds` (Data source) is on every page. A filter is a variable that a page lists in the table below; "All" is a marker value, not a list of every id. A file page (the page of one room, one issue, one workspace) shows nothing until one thing is chosen.

- `Rule`: Title = Finding; View = Mailbox_Rule; Key = Rule; Label = Title
- `Priority`: Title = Priority; View = Mailbox_Rule; Key = Priority; Label = Priority
- `ObjectEntity`: Title = Entity; View = Mailbox_ObjectEntity; Key = EntityLabel; Label = EntityLabel
- `Entity`: Title = Entity; View = Mailbox_Entity; Key = EntityLabel; Label = EntityLabel
- `MailboxType`: Title = Type of mailbox; View = Mailbox_Inventory; Key = MailboxType; Label = MailboxType
- `ObjectEntityGroup`: Title = Entity group; View = Mailbox_ObjectEntity; Key = EntityGroupLabel; Label = EntityGroupLabel
- `Mailbox`: Title = Mailbox; View = Mailbox_Inventory; Key = MailboxKey; Label = UserPrincipalName; Search = True
- `EntityGroup`: Title = Entity group; View = Mailbox_Entity; Key = EntityGroupLabel; Label = EntityGroupLabel

## The pages

Each page has its question as its description, a **Data as of** panel in its head (the oldest last complete load of the feeds the page reads), and the side menu. **Pages with a time axis open on the last 90 days when they are opened directly**; the link in the side menu opens them on the dates the data covers. 21 pages:

| Page | Uid | Question | Filters |
|---|---|---|---|
| 1 Briefing | `mggp_mailboxes_briefing` | What to read first | none |
| 2 Overview | `mggp_mailboxes_overview` | How many mailboxes of each kind there are, and what the pack says about them | none |
| 3 Action list | `mggp_mailboxes_actions` | What to do first | EntityGroup, Entity, Rule, Priority |
| 4 Who can open | `mggp_mailboxes_access` | Who can open each mailbox, and by which right | MailboxType, Mailbox |
| 5 Shared without delegate | `mggp_mailboxes_shared-no-delegate` | Which shared mailboxes can nobody open | none |
| 6 Through groups | `mggp_mailboxes_through-groups` | Who can open a mailbox because of a group | none |
| 7 Access to clean up | `mggp_mailboxes_orphan-access` | Which access entries point at an account that no longer works | EntityGroup, Entity, MailboxType, Mailbox |
| 8 Outside and everyone | `mggp_mailboxes_outside` | Which mailboxes are open to accounts outside, or to everyone | MailboxType, Mailbox |
| 9 Wide reach | `mggp_mailboxes_reach` | Who can open the most mailboxes | none |
| 10 Still used | `mggp_mailboxes_unused` | Which mailboxes show no use, and who can still open them | MailboxType, Mailbox |
| 11 Size and archive | `mggp_mailboxes_quota` | Which mailboxes are near their limit, and which have an archive | MailboxType, Mailbox |
| 12 Licence need | `mggp_mailboxes_licence-need` | What each shared mailbox needs, and what it holds | none |
| 13 Sign-in account | `mggp_mailboxes_sign-in-account` | Which shared mailboxes have a sign-in account that is still enabled | none |
| 14 Responsible | `mggp_mailboxes_responsible` | Who answers for each shared mailbox, and what happens when that person leaves | none |
| 15 Forwarding and hold | `mggp_mailboxes_forwarding-and-hold` | Which shared mailboxes send their mail elsewhere, and which cannot be removed | none |
| 16 Entities | `mggp_mailboxes_entities` | Which entity each mailbox belongs to, and where the delegates come from another one | ObjectEntityGroup, ObjectEntity |
| 17 Changes | `mggp_mailboxes_changes` | What access was gained or lost since the load before | none |
| 18 Indicators | `mggp_mailboxes_indicators` | What each figure means, and the limits behind it | none |
| 19 About | `mggp_mailboxes_data-age` | How old the data is, and what the report cannot see | none |
| 20 Export | `mggp_mailboxes_export` | Every mailbox, one row each, to take to Excel | MailboxType, Mailbox |
| 21 Mailbox file (hidden: reached by a link) | `mggp_mailboxes_mailbox-file` | Everything about one mailbox | Mailbox |

What each page shows (the titles are those of the page; the long lists are cut):

- **1 Briefing.** a verdict strip (the engine's sentence). 4 tiles: Shared mailboxes; Nobody can open them; Access entries to clean up; No use, people can still open. 2 charts: Shared mailboxes, by use; Who can open, by right. 1 tables: Mailboxes with the most holders.
- **2 Overview.** a verdict strip (the engine's sentence). 9 tiles: Mailboxes; User mailboxes; Shared mailboxes; Room mailboxes; Equipment mailboxes; Other kinds; Open findings; .... 3 charts: Mailboxes, by kind; Mailboxes, by use; Who can open, by right.
- **3 Action list.** a verdict strip (the engine's sentence). 3 tiles: Open findings; Open, priority one; Mailboxes with a finding. 1 charts: Open findings, by rule. 2 tables: The rules, and whether they are on; Open findings, most urgent first.
- **4 Who can open.** a verdict strip (the engine's sentence). 14 tiles: Mailboxes with a holder; Holders; Many holders; Only disabled holders; Partly read; Full access entries; Send as entries; .... 3 charts: Who can open, by right; Mailboxes, by who can open them; Holders, by kind of account. 2 tables: Who can open which mailbox, and by which right; Mailboxes and the people who can open them.
- **5 Shared without delegate.** a verdict strip (the engine's sentence). 5 tiles: Shared, nobody can open; And show no use; Not read yet; Shared, partly read; Shared, only disabled holders. 1 tables: Shared mailboxes nobody can open.
- **6 Through groups.** .
- **7 Access to clean up.** a verdict strip (the engine's sentence). 6 tiles: Entries to clean up; Mailboxes with such an entry; Deleted account; Disabled account; Name not found; Ambiguous name. 1 charts: Entries, by reason and right. 1 tables: Entries that point at an account that no longer works.
- **8 Outside and everyone.** a verdict strip (the engine's sentence). 4 tiles: Entries of outside accounts; Mailboxes open to outside; Folders shared with everyone; Mailboxes with such a folder. 2 charts: Outside entries, by reason; Open folders, by what can be seen. 2 tables: Access held by accounts outside the organisation; Folders shared with everyone.
- **9 Wide reach.** a verdict strip (the engine's sentence). 4 tiles: Holders; Widest reach; Can read many; Holders with a disabled account. 1 charts: Holders, by kind of account. 1 tables: Holders, widest reach first.
- **10 Still used.** a verdict strip (the engine's sentence). 6 tiles: Show no use; Unused, people can open it; Unused, nobody can open it; Unused, Full Access not read; Unused, other states of access; No data. 1 charts: Use, and whether people can open. 1 tables: Mailboxes that show no use, or have no data.
- **11 Size and archive.** a verdict strip (the engine's sentence). 5 tiles: Mailboxes in view; Near or over the limit; Within the limit; No size or limit data; With an archive. 2 charts: Against the limit; Against the limit, with and without an archive. 1 tables: Mailboxes, fullest first.
- **12 Licence need.** .
- **13 Sign-in account.** 4 tiles: Shared mailboxes; Account enabled; Account disabled; State not known. 1 charts: Shared mailboxes, by state of the account. 1 tables: Shared mailboxes whose account is enabled, or whose state is not known.
- **14 Responsible.** .
- **15 Forwarding and hold.** .
- **16 Entities.** 6 tiles: Mailboxes; Entity set explicitly; Entity from the account; Department not in the map; Entity unknown; Without an entity. 1 charts: Mailboxes, by how the entity was found. 1 tables: Each mailbox and its entity.
- **17 Changes.** a verdict strip (the engine's sentence). 4 tiles: Changes since the previous load; Access gained; Access lost; Mailboxes with a change. 3 charts: Gained and lost, by right; Mailboxes per stored load; Entries per stored load. 1 tables: What changed.
- **18 Indicators.** 3 tables: Limits in force; The rules, and whether they are on; What each rule rests on.
- **19 About.** a verdict strip (the engine's sentence). 2 tiles: Sources not fresh; Sources of this pack. 1 tables: Data as of, per source.
- **20 Export.** 2 tables: Mailboxes, one row each: what it is; Mailboxes, one row each: who can open it.
- **21 Mailbox file.** 4 tiles: People who can open it; Size, GB; Percent of its limit; Entries to clean up. 6 tables: What it is; Who can open it, and by which right; Entries to clean up; Access held by accounts outside; Folders shared with everyone; ....

A figure rests on the feeds of the view it reads (`Mgg_ViewBasis`, `Mgg_ViewFeedState`). When a feed is missing the page says short words ("Not collected") for a figure that rests wholly on it, carries the mark "partial" on a figure that rests on it in part, and a table or chart says "not collected" or "partly collected" in its title (`docs\reports.md`, "What a figure rests on"). `tests\Test-PlainFiguresHold.ps1` checks that a figure shown plain never changes when a feed is made missing.

## What a reader of the hand-made pages loses

- **Fixed colours:** the hand-made pages gave each category its own colour on every page (tiers, kinds, access paths, states of use, service states). The generated pages use the neutral blue for bars and the state colour only for states (see Colours).
- Compared with the eight hand-made pages: 58 items are covered, 18 partly, 11 are missing.
- **Needs an engine column or view:** the band bars (mailboxes by number of delegates, by days since last activity, by percent of quota used) need a band column in the view (for example DelegateBand); the access changes page counts routine entries (the own account, the Default folder entry) because `Mailbox_AccessChange` has no routine flag.
- **Needs a page or format change:** "mailboxes this person can reach" (a holder filter on the all-entries table, a new dimension over `Mailbox_Access`), and Deny entries on the mailbox file (the generated table filters `IsDeny = 0`).
- **Dropped on purpose:** none.
- **Row cap:** tables show 50 rows; the hand-made ones showed 100 to 200.


## What is counted, and what is left out

- **Routine entries are never counted.** The mailbox's own account (`NT AUTHORITY\SELF`, or a trustee that turns out to be the mailbox
  itself), system accounts and entries Exchange marks inherited stay in `Mailbox_Access` (columns `IsSelf`, `IsSystem`, `IsInherited`,
  `IsRoutine`), but the generated pages filter them out. The Changes page does count them, because `Mailbox_AccessChange` has no routine flag.
- **Deny entries are not access.** `IsDeny = 1` rows stay in the view and are not counted. The generated mailbox file filters `IsDeny = 0`, so no page shows a Deny entry.
- **Only entries that give access count** (`IsAccess = 1`): mailbox permission FullAccess, ChangePermission, ChangeOwner; every Send As and Send
  on Behalf entry; a folder entry at Limited details or above. Free/busy alone, ReadPermission and DeleteItem are listed, not counted.
- **People, not strings.** Trustees are resolved once per distinct text (user principal name, `DOMAIN\name`, display name, SID, distinguished
  name); a person written two ways is counted once. A name nobody has is a trustee of kind Not matched (a group, a contact or a removed
  account: groups are not expanded), an SID is a Deleted account.
- **Full Access is read for shared, room, equipment and scheduling mailboxes only** (the collector's keys query), so for a user mailbox
  the report knows Send As, Send on Behalf and folder sharing, and shows Full Access as not read, never as zero.

## Kept results

`reports\mailboxes\kept.txt` keeps `Mailbox_Inventory`, `Mailbox_Name`, `Mailbox_Access`, `Mailbox_AccessSummary`, `Mailbox_Trustee`, the shared, orphan and external trustee views, `Mailbox_FolderAnonymous`, `Mailbox_Counter`, `Mailbox_CounterHistory` and `Mailbox_AccessChange` as tables, with indexes on the mailbox and trustee keys. They are slow at large size, which is why they are kept. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report mailboxes -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results").

## Colours

The generated pages take every colour from `tools\lib\PageDefTheme.ps1`; the page definition names states, never colours. Good `#0aac23`, needs a look `#fbb315`, failing `#dc3c3d`, neutral `#2370cd`, no data `#a3a3a3`. A bar chart has one neutral colour; a chart whose series are states takes the colour of each state. A card is green at 0 and amber or red from 1 only where the definition calls the figure a status; a count that is not a status is neutral. The fixed colour of each category that the hand-made pages used (tiers, kinds, access paths, states of use) is not carried over: see "What a reader of the hand-made pages loses".

Empty panels say why, in words and not in a number: a tile says short words ("Not collected", "nothing matches", "nothing chosen"), a table or chart with no rows says "nothing to show" and its title or the line under it says whether the source was not collected. The house rules are in `tools\lib\DashboardRules.ps1`.
## Cost

Panel queries read the report views, so a panel costs what its view costs. The views that do not read access data are fast, and the views that resolve trustees (`Mailbox_Access` and everything built on it) are the slow ones; the page queries that read them cost the same. What would bring them down (indexes on the directory and mailbox tables, or a materialised copy of the resolved trustees) is in `docs\field-guide\report-mailboxes.md`, "Cost". Cards that need only a
count read the cheapest view that has it (the unused card reads `Mailbox_Unused`, the open-folders cards read `Mailbox_FolderAnonymous`);
`Mailbox_Counter` is for exports and the console, not for the cards. Expect the pages to load more slowly than the licence and apps pages on a large tenant.

## Dates of activity (two kinds, never combined)

`Mailbox_Inventory` carries `ReportLastActivity` (the mailbox usage report's last activity date), `ReportAsOfUtc` (the report's refresh date) and `ReportLagDays` (days between that date and the end of the newest complete load of the report feed), and, as a separate column, `StatsLastActivity` (the latest of the mailbox statistics' last user action and last interaction, dates read from the mailbox itself). The later of the two is never taken as the activity. `DaysSinceActivity` and `ActivityStatus` come from the usage report alone and count to its refresh date, never to today; a mailbox the report does not list is `No data`. `Mailbox_CounterHistory` counts the unused mailboxes of each load to the report's refresh date. Ages (`AgeDays`) count to `Mailbox_Setting.DataDate`, the day the newest complete load of a mailbox feed ended. No view of the pack uses the clock (`tests\Test-NoClock.ps1`).

## Findings, entities and what is not collected

The pack offers the contract views Mailbox_Rule, Mailbox_ActionAll, Mailbox_Action (rules SHARED-NO-DELEGATE, ORPHAN-TRUSTEE, EXTERNAL-TRUSTEE, FOLDER-ANONYMOUS, UNUSED, NEAR-QUOTA; setup table MailboxRule; each that can lead to a removal says Check first) and Mailbox_ObjectEntity (the Department of the account behind the mailbox, mapped by EntityMap; a shared, room or equipment mailbox has no account of its own and is Unknown unless an exception sets it). The key of both is the object id of the mailbox in lower case (the address when Exchange gave none). **There is no Mailbox_Ownership: who owns a mailbox is not collected.** Delegates are not owners, and a shared mailbox may have nobody who answers for it, which is itself a state that the data cannot show. Mailbox_Inventory.AccountDisabled is NULL (state Not known) when Exchange did not say, never 0. Mailbox_AccessSummary counts delegates with a disabled account apart (DisabledDelegates, status Only disabled delegates), and the status of a user mailbox is Full Access not collected: it does not say that nobody has Full Access.
