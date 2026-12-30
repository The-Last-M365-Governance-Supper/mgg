# Grafana dashboards: groups

`reports\groups\grafana\` holds eight Grafana dashboards, one per question, over the views of the groups report
(`reports\groups\views.sql`). The engine only collects; the dashboards only read views. They answer: how many groups are there and of
which kinds, which groups are empty, ownerless, shared with guests or nested too deep, who is in a group and why, which groups is a
person in and why, what changed since the previous load.

**Not rendered yet.** These dashboards have not been opened in Grafana: there was no Grafana to open them in. What was checked is the
JSON (it parses, uids, tag strip, data links, the fixed colour of each category) and that every panel query runs and shows the right
numbers on fixture stores (`tests\Test-GroupDashboards.ps1`). Colours,
bar and donut layout, the hidden key columns and the data links from bar charts follow the licence, apps and mailboxes pages;
these pages have not been looked at in Grafana.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The groups report in the store | `reports\groups\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report groups` |
| Feeds | `graph-groups` (required); optional: `graph-group-owners`, `graph-users` | Each with at least one complete load. Without an optional feed the views and pages still work and say what is missing. |

`graph-group-owners` is the one collector this report added (a visit over the groups of `graph-groups`, one call per group, weekly). The
members and nested groups come from `graph-groups`, which already lands them (direct members, a nested group is a member of type group).

## Import

1. **Dashboards** > **New** > **Import**, upload each `groups-*.json` (or all eight through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page; the strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-groups`. The titles start with a number to keep the pages in order.

## Variables

| Variable | Pages | What it does |
|---|---|---|
| `ds` Data source | all | Which SQLite data source the panels read. |
| `kind` Group kind | 2 | The kinds in the store: Microsoft 365, Security, Mail-enabled security, Distribution, Other. Default All. |
| `reason` Reason | 2 | Empty, No owner, One owner, Owners disabled, Guests inside, Unknown members, Hidden, Deep nesting, Circular. Default All (a group shows when it has any of the chosen reasons). |
| `group` Group | 3, 8 | Text box: a group's address, its name as written, or its id (exact, case ignored). The Look-up also lists groups by part of a name. |
| `who` Person | 4 | Text box: a user principal name, a mail address, a name as written, or an id. The page also lists people by part of the text. |

Choosing "All" is a marker value, not a list of every id. When a text matches several groups (two groups can share a name) the page adds
them together and the first card says how many match; use the id to pick one.

## The pages

Each page has the question as its description and as a header band, and a Data as of card (the oldest last complete load of the feeds the
page needs; "not loaded yet" when one has none or one has never run).

| Page (file, uid) | Question | Variables | Panels | Views |
|---|---|---|---|---|
| 1 Overview (`groups-overview.json`, `mgg-grp-overview`) | Where do we stand? | none | Two large cards with a history line (groups, Microsoft 365 groups); the priority cards (high, medium, low, groups with a finding); groups by kind; groups by number of members; groups by reason; Needs attention table | `Group_Growth`, `Group_Action`, `Group_Directory`, `Group_Inventory`, `Group_Flag` |
| 2 Hygiene (`groups-hygiene.json`, `mgg-grp-hygiene`) | Which groups are empty, ownerless, shared with guests, nested too deep? | Group kind, Reason | One card per reason (and abandoned groups); reasons by kind; groups by number of reasons; people who own the most groups; Groups to clean up table | `Group_Flag`, `Group_OwnerSummary`, `Group_Directory` |
| 3 Membership (`groups-membership.json`, `mgg-grp-membership`) | Who is in a group, in which role, directly or nested, along which path? | Group | Cards: group, direct members, people, nested groups, levels, owners; direct or nested; people by department; members by type; Members and owners table | `Group_Directory`, `Group_Link`, `Group_Person`, `Group_Owner`, `Group_OwnerLink` |
| 4 Person (`groups-person.json`, `mgg-grp-person`) | Why is this person in this group? | Person | Cards: person, department, groups, direct, only through nesting, owner of; groups by kind; groups by how the person is in them; groups by visibility; Why is this person in these groups table; Matching people | `Group_Person`, `Group_Link`, `Group_Directory`, `Group_OwnerLink` |
| 5 Guests and external (`groups-guests.json`, `mgg-grp-guests`) | Which guests are inside groups, where from? | none | Cards: guests, memberships, groups with guests, public groups with guests, invitations pending, domains; guests by domain; groups with the most guests; groups with guests by kind and visibility; Guests inside groups table | `Group_Guest`, `Group_GuestSummary` |
| 6 Growth and lifecycle (`groups-growth.json`, `mgg-grp-growth`) | How fast do groups appear, and how old are they? | none | A card with a history line; created in the last 30 days, in the last year, older than two years, without a creation date; groups over time by kind; created per month; groups by age; oldest groups with a reason | `Group_Growth`, `Group_Directory`, `Group_Flag` |
| 7 Change log (`groups-changes.json`, `mgg-grp-changes`) | What changed between the two newest loads? | none | Cards: members gained, lost, groups created, deleted, newest load, compared with; changes by kind; groups with the most member changes; rows written per load; table of changes | `Group_Change`, `Group_LoadHistory` |
| 8 Look-up (`groups-lookup.json`, `mgg-grp-lookup`) | Everything about one group | Group | Cards: group, kind, visibility, members, owners, guests, created; matching groups; owners; direct members; groups this group is a member of | `Group_Directory`, `Group_Link`, `Group_OwnerLink`, `Group_Owner`, `Group_Person` |

Every group name in a table or bar chart on pages 1 to 7 is a data link to the Look-up with the group filled in
(`/d/mgg-grp-lookup?var-group=<key>`), every person likewise to the Person page (`var-who=<key>`). A nested group in the Look-up's member
list is linked as a person and finds nothing: type its name in Group instead. Pages 3 and 4 follow nesting with a recursive query over
`Group_Link` (at most 10 levels; a group met twice on one path ends the path); the numbers on those pages are for the group or person
chosen, not for the tenant.

## Views and rules

All views are in `reports\groups\views.sql`; the comment above each is its rule. The short version:

| View | One row per | Rule |
|---|---|---|
| `Group_Setting` | store (one row) | `NewGroupDays` (default 14) and `DeepNestingDepth` (default 4) from the setup table `GroupSetting`. |
| `Group_Rule` | rule | The eleven rules of `Group_Action`, with default priority and the state after the setup table `GroupRule` (Rule, Enabled, Priority). |
| `Group_Directory` | group | Attributes only (light): key, name, address, kind, dynamic, visibility, source (cloud or on-premises), created, age. Kind: Microsoft 365 when the group types hold Unified; else mail and security = Mail-enabled security, mail = Distribution, security = Security. |
| `Group_Person` | directory user | Attributes only: name, address, user type, enabled, department (as the directory holds it). |
| `Group_Link` / `Group_LinkScan` | direct membership | Group id and member id with the member type (User, Group, Device, Service principal, Contact, Other). `Group_Link` is the view to look one group's members or one person's groups up with (it uses the key indexes); `Group_LinkScan` has the same rows and is built for counting over every group in one pass (the Inventory and Guest views read it). `tests\Test-GroupReport.ps1` checks that both equal the engine's current view. |
| `Group_Edge` | nesting link | The members that are groups: a child group and the parent group that contains it. |
| `Group_NestDepth` | group that has nested groups | How many levels of nested groups lie below it (at most 12 are followed) and whether following them leads back to the group itself. |
| `Group_Inventory` | group | Direct counts: members (users, nested groups, others, guests, disabled, unknown), parent groups, owners (enabled, disabled, read or not), size band, nesting depth. |
| `Group_Flag` | group | The clean-up reasons as 0/1 flags plus `FlagCount` and `Reasons` (below). Nothing is left out. |
| `Group_Action` | finding | The contract view: Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo. |
| `Group_Member` | group and member | Direct members with name, address, user type, state and department. |
| `Group_Ownership` | group and person who owns it | The ownership contract view for the home page (`docs\reports.md`): the owner as a person with a state (Active, Disabled, Gone, Guest), the number of owners of the group, 1 when the person owns it alone. Service principal owners are counted but get no row. |
| `Group_Owner` / `Group_OwnerLink` / `Group_OwnerSummary` | group and owner / group and owner (ids only) / owner | Owners with directory data; the same owners as ids only (for lookups); per owner, the groups owned and the groups they own alone. |
| `Group_Guest` / `Group_GuestSummary` | group and guest / guest | Guest users who are direct members, with the domain of their mail address, and per guest the groups they are in. |
| `Group_Growth` | month and kind | Groups created per month and kind with the running total. |
| `Group_Change` | change | Members gained or lost, groups created or deleted by the newest complete load of `graph-groups`. |
| `Group_LoadHistory` | complete load | Rows each load of `graph-groups` wrote. |
| `Group_Counter` | store (one row) | The headline numbers; each equals the count of its view (checked by `tests\Test-GroupReport.ps1`). |

**The reasons (`Group_Flag`).** Each is a 0/1 column; `FlagCount` adds the nine; `Reasons` says them in words.

| Flag | Meaning |
|---|---|
| `Empty` | No direct members. |
| `Ownerless` | The owner feed read the group and found no owner, and the group is not synced from a local directory (there the owners are kept locally; the report does not claim to know them). |
| `SingleOwner` | Exactly one owner (read). |
| `OwnersDisabled` | It has owners and every one is a disabled account. |
| `GuestsInside` | A guest user is a direct member. |
| `Unresolved` | A user member is not among the directory users. Zero while the user feed has not run. |
| `Hidden` | The membership is hidden (visibility HiddenMembership). |
| `DeepNesting` | Nested groups reach `DeepNestingDepth` levels or more. |
| `Circular` | A group contains itself through nested groups. |
| `Abandoned`, `PublicWithGuests`, `IsNew` | Derived, not counted in `FlagCount`: empty and ownerless and not new; a public Microsoft 365 group with guests; created within `NewGroupDays`. |

**The findings (`Group_Action`).** One situation is reported once: an empty group without an owner is ABANDONED (not also EMPTY and
NOOWNER), a public group with guests is GUESTPUBLIC (not also GUESTS), a group whose owners are all disabled is OWNERSDISABLED (not also
ONEOWNER), a circular group is CIRCULAR (not also DEEPNEST).

| Rule | Default priority | Finding | What to do |
|---|---|---|---|
| `GUESTPUBLIC` | 1 high | Guests in a public Microsoft 365 group | Check with the owner or the members which guests still need to see the group, then make it private or remove the others. |
| `OWNERSDISABLED` | 2 medium | Every owner is a disabled account | Name an active owner; if nobody can say what the group is for, look at what uses it first (`Group_UsedFor`). |
| `NOOWNER` | 2 | No owner (not empty) | Name an owner; if nobody can say what the group is for, look at what uses it first (`Group_UsedFor`). |
| `ABANDONED` | 2 | No members and no owner. The detail says what uses the group, or "no use found in what is collected" and names what was NOT checked | Check first (the detail names what to look at), then decide; delete only when nothing uses it, else give it an owner and members. A used group says "do not delete it". |
| `UNRESOLVED` | 2 | Members the directory does not know | Check what the unknown members are (deleted users, or the users feed is incomplete); remove them only when the directory confirms they are gone. |
| `CIRCULAR` | 2 | Groups that contain each other | Check which nesting is meant, then remove the link that is not. |
| `EMPTY` | 3 low | No members (an owner exists). Same detail as ABANDONED: what uses it, or what was not checked | Add the members the group is for; if nobody can say what it is for, check what uses it before anyone deletes it. |
| `ONEOWNER` | 3 | A single owner | Add a second owner. |
| `GUESTS` | 3 | Guests inside (not a public Microsoft 365 group) | Check that the guests still need access. |
| `HIDDEN` | 3 | Hidden membership | Check that hiding it is intended. |
| `DEEPNEST` | 3 | Nested `DeepNestingDepth` levels or more | Flatten the nesting. |

**What a group is used for.** `Group_UsedFor` has one row per group and use, from the landing tables that exist: a licence assigned to it (`Entra_LicensingGroupLicense`), a site built on it (`Spo_SiteWeb`), a team (`Teams_Team`), a directory role it holds, a mail address people send to (distribution and mail-enabled security groups) and a parent group it is nested in. `Group_UsedForCheck` says, source by source, whether the data was collected (a source that landed nothing is not "no use"), and four sources are never checked because no feed collects them: the applications a group is assigned to, conditional access, Intune assignments and the rights of a group on content. `Group_UsedForNote` is the two sentences the rules use. A group with no row is "no use found in what is collected", never "unused".

**What is left out, and what is not.** Every group is in `Group_Flag` and in every count. The only things left out of the findings:
an empty group created within `NewGroupDays` (EMPTY and ABANDONED skip it; it is marked `IsNew`; set `NewGroupDays` to 0 to see it) and
a finding whose rule you switched off in `GroupRule`. The Overview and Hygiene pages say so.

## Kept results

`reports\groups\kept.txt` keeps `Group_Inventory`, `Group_Flag`, `Group_Action`, `Group_Guest`, `Group_GuestSummary`, `Group_Owner`, `Group_OwnerSummary`, `Group_Ownership` and `Group_Counter` as tables, with indexes on the group and guest keys. These are the views that took 77 to 150 seconds each on the large test store. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report groups -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results").

## Setup tables

| Table | Columns | Use |
|---|---|---|
| `GroupSetting` | Setting, Value | `NewGroupDays`, `DeepNestingDepth`. Example: `reports\groups\setup-tables\GroupSetting.example.csv`. |
| `GroupRule` | Rule, Enabled, Priority | Switch a rule off (Enabled 0, false, no, off) or give it another priority (1, 2, 3). No row means the default; an unknown rule or value changes nothing. Example: `reports\groups\setup-tables\GroupRule.example.csv`. |

The entity dimension (`Group_ObjectEntity`) also reads the engine tables `Setup_Entity`, `Setup_EntityMap`, `Setup_EntityException` and `Setup_EntitySetting`: `docs\entity-dimension.md`.

Load them as described in `docs\setup-tables.md`.

## Colours

Core panels only. The look follows the licence Overview (`docs\grafana-licences.md`): header band and Data as of; two large cards with a
history line and the priority cards; charts of comparison as horizontal bars; one table at the bottom of the Overview.

- **Identity colours, the same on every page.** Group kind: Microsoft 365 `#338ced`, Security `#5b7083`, Mail-enabled security `#9887ef`, Distribution `#00a888`, Other `#a3a3a3`. Visibility: Public `#e76624`, Private `#1f9e89`, HiddenMembership `#7e57c2`, Not set `#a3a3a3`. Member type: User `#4f6d9a`, Guest `#b2478c`, Group `#c2761b`, Device `#8a8f3c`, Service principal `#7e8a97`, Contact `#b5527a`. Change: Gained `#338ced`, Lost `#e76624`, Created `#00a888`, Deleted `#b2478c`. Reason: Empty `#7e8a97`, No owner `#c2761b`, One owner `#8a8f3c`, Owners disabled `#b5527a`, Guests inside `#b2478c`, Unknown members `#4f6d9a`, Hidden `#7e57c2`, Deep nesting `#00a888`, Circular `#338ced`. The test checks that every series named like one of these has its colour.
- **Status colours only for status.** Good `#0aac23`, warning `#fbb315`, critical `#dc3c3d`: a reason card is green at 0 and amber from 1 (circular nesting and a public group with guests: red); the priority cards are red (high), amber (medium) and blue (low). A count that is not a status is blue or its identity colour.
- **Empty panels say why**, in one explanatory row ("Needs a second complete load of graph-groups that is not a full load", "No owners read yet (graph-group-owners)", "Choose a group: ..."), and every panel has a description.

## What the pages do not show (known limits)

- **Expiry and last activity are not collected.** The directory data landed has no expiry date and no last-activity date of a group
  (Microsoft 365 group activity is a separate usage report that no feed reads yet). "Never used" and "expires soon" are therefore not
  findings; the Growth page ages groups by creation date only. A feed of the group activity report and the group expiry date would add both.
- **Team-connected, sensitivity label, naming-policy and "who may send to it" are not landed**, so they are not shown (the old mail-group
  reports showed sender restrictions and the address-list flag; those are Exchange data, not directory data).
- **Membership is direct.** Group counts (members, guests, disabled) count what is written in the group; nested members are followed only on
  the Membership and Person pages, 10 levels deep (12 for the nesting depth of `Group_NestDepth`). A cycle longer than 12 groups is not
  detected; a chain deeper than 12 stops at 12.
- **Ownerless means "read and found none".** The owner feed reads a group once a week; a group not yet read is "Not read yet", never
  ownerless. A group synced from a local directory is never called ownerless. Owners of a group that were deleted from the directory are not
  returned by the directory, so a group whose only owner was deleted looks ownerless, which it is.
- **Unknown members** are user members absent from the user feed; if the user feed is filtered (for example only members, no guests), its
  guests would show as unknown. Zero until the user feed has run.
- **The change log covers one load.** The feed lands only what changed, so `Group_Change` explains the newest complete load against the one
  before it, and is empty after a full load (the first, or after the delta link expired). A member removed and added back inside one load
  shows as gained. Earlier loads are summarised only as rows written (`Group_LoadHistory`).
- **Deleted groups** disappear from the directory views; the growth page counts the groups that exist now.
- **Department** is the directory attribute as it is; there is no mapping to organisational units.

## Unverified points (VERIFY ON TENANT)

- `graph-group-owners`: that `$select=id,displayName,userPrincipalName,accountEnabled` is accepted on `/groups/{id}/owners`; that the call
  answers for every kind of group; what it returns for a group synced from a local directory (marked in the collector).
- `graph-groups` (the delta feed this report reads, marked in its own header): that a delta load writes a member row only for a change; that
  a removed group comes with a removal row, so the change view lists it as deleted.
- That Graph returns a user owner as id and type only when the app may not read users (the report then takes the name and the state from the
  user feed).
- That the first full load after a restart of the delta feed is flagged as a baseline load by the engine (the change log relies on it).

## Cost

Panel queries read the report views, so a panel costs what its view costs. Timings are not published for a real store; the ranking below says which views are slow and why.

| What | Cost | Why |
|---|---|---|
| `Group_Directory`, `Group_Growth`, `Group_LoadHistory`, `Group_Change`, `Group_Owner`, `Group_OwnerLink`, `Group_OwnerSummary`, `Group_Person` | fast | One read of the group, owner or user table, or of the rows the newest load wrote. |
| `Group_Edge` and `Group_NestDepth` (nesting links and depth) | a little over the fast ones | Only the members that are groups are looked up in the engine's current view. |
| `Group_Inventory`, and so `Group_Flag`, `Group_Action`, `Group_Counter` and the Overview, Hygiene and Growth panels that read them | slow at large size | The counts per group need every membership row, and each member is looked up among all users (the larger part: SQLite has no hash join, it probes an automatic index once per membership row). |
| `Group_Guest`, `Group_GuestSummary` | slow at large size | The same lookup, and the guest memberships come back. |
| The panels of Membership, Person, Look-up and Change log | fast | They read one group or one person through the key indexes, or the rows of the newest load. |
| A group with a very large member list on the Membership page | slower per panel | The page lists and counts every member of that group. |

Nothing but the lookups and the small views is fast at large size. The cause is one thing: the counts per group are an aggregate over
every membership row, and a view cannot keep an aggregate. The engine's own current view of the membership table was the first cost
(it looks up the newest row of every pair); `Group_LinkScan` replaces it for the aggregates. What brings the rest down is a stored summary, which `kept.txt` now makes (see "Kept results" above): one row per group, kept up to date by the load
(members, guests, disabled, owners), which the views then read. The engine does that now (kept results); without them the Overview and
Hygiene pages are slow on a large tenant and fast on a small one.
