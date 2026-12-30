# Grafana dashboards: home

`reports\home\grafana\` holds four Grafana dashboards over the views of the home pack (`reports\home\views.sql`). This is the first
page an operator opens. It answers: what needs doing across every report pack that is installed, is the data fresh, did we collect
everything, which kept results are stale or failed, who owns what, and who left and still owns something.

The home pack knows no other pack. It reads only the engine's own views (`Mgg_Action`, `Mgg_Ownership`, `Mgg_Contract`,
`Mgg_KeptResult`) and the ledger (`Feed_DataFreshness`, `VisitItem`). A pack joins it by offering an action list and an ownership list
with fixed columns (`docs\reports.md`, "Joining the home page"). It works with no pack installed, with one, or with all of them.

**Not rendered yet.** These dashboards have not been opened in Grafana: there was no Grafana token and no Grafana to open them in.
What was checked is the JSON (it parses, uids, tag strip, data links to the pack Overviews, the colours of the priorities, a
description on every panel) and that every panel query runs and shows the right numbers on fixture stores
(`tests\Test-HomeDashboards.ps1`): a store with every pack, a store with one pack, a store with a small pack of your own that follows
and breaks the contracts, and an empty store. Nobody has looked at these pages.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The home report in the store | `reports\home\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report home` |
| At least one other report | any | Install the packs you want first or later; install the home report in any order. The unions are rebuilt after every install. |

## Import

1. **Dashboards** > **New** > **Import**, upload each `home-*.json` (or all four through a provisioning folder).
2. Pick the SQLite data source in **Data source** on any page; the strip carries the choice to the other pages.
3. The strip lists the dashboards tagged `mgg-home`. The titles start with a number to keep the pages in order.

## Variables

| Variable | Pages | What it does |
|---|---|---|
| `ds` Data source | all | Which SQLite data source the panels read. |
| `pack` Pack | 2 | The packs that have open actions. Default All. |
| `priority` Priority | 2 | High, Medium, Low. Default All. |
| `rule` Rule | 2 | The rules of the chosen packs. Default All. |
| `text` Contains | 2 | Text box: part of a name, an id, a sentence of the detail or a rule. Case is ignored. |
| `feed` Feed contains | 3 | Text box: part of a feed name. |
| `who` Person | 4 | Text box: part of a name or of the person key. When one person matches, the cards and the list of what they own are filled in. |

Choosing "All" is a marker value, not a list of every value.

## The pages

Each page has the question as its description and as a header band, and a Data as of card: the start of the oldest of the newest complete
loads over all feeds that are switched on. The page is only as current as its oldest feed.

| Page (file, uid) | Question | Variables | Panels | Views |
|---|---|---|---|---|
| 1 Home (`home-overview.json`, `mgg-home-overview`) | What needs doing, and is the store in order? | none | Store status (In order, Look, Act, No feeds) and the verdict in one sentence; one row per pack (Apps, Groups, Identity, Licences, Retention, Rooms, Sites): its name (installed or not), open actions high, medium and low, its top rule; the Worst feeds table; the Other packs table | `Home_Verdict`, `Home_PackAction`, `Home_Freshness`, `Mgg_Contract` |
| 2 Actions (`home-actions.json`, `mgg-home-actions`) | What does every pack say needs doing? | Pack, Priority, Rule, Contains | Cards: high, medium, low, objects with an action; open actions by pack; open actions by rule; the Actions table | `Mgg_Action` |
| 3 Collection (`home-collection.json`, `mgg-home-collection`) | Did we collect everything, and is it fresh? | Feed contains | Cards: fresh, late, failing, never loaded, feeds with items to look at, kept results to check; the verdict; items collected, explained and missing per visit feed; the Feeds table; Kept results to look at; Action lists the engine did not join | `Home_Freshness`, `Home_Collection`, `Home_Verdict`, `Home_KeptProblem`, `Mgg_Contract` |
| 4 People (`home-people.json`, `mgg-home-people`) | Who owns what, and who left and still owns something? | Person | Cards: leavers who still own something, leavers owning something alone, people who own something, packs with owner data; the Leavers table; for the chosen person: name, state, objects owned, owned alone; owned by pack; matching people; what this person owns | `Home_Leaver`, `Home_Person`, `Home_PersonPack`, `Home_Owned`, `Mgg_Ownership` |

The name of a pack on the Home page, and every card in its row, is a link to that pack's Overview page (`/d/<uid>`: `mgg-app-overview`,
`mgg-grp-overview`, `mggp_identity_overview`, `mgg-lic-overview`, `mgg-ret-overview`, `mggp_rooms_overview`, `mgg-site-overview`). A feed in the
Worst feeds table is a link to the Collection page, and a person in the Leavers and Matching people tables is a link to the People page
with that person chosen. A pack of your own that offers an action list shows in the Other packs table and on the Actions page, not as a
row of cards. The mailboxes pack offers no action list and no ownership list (a delegate is not an owner), so it has no row.

Every table and bar chart says why it is empty, in its first row ("No feed is registered in this store yet", "No pack that offers
owner data is installed, or no owner has been read yet", "Choose a person above"). The description of every panel says the same.

## What the cards mean

**A card of a pack is 0** when the pack has nothing open (its main feed was collected and no rule is Not collected) or is not installed. A card is empty and says `Not collected in full` (no `COALESCE` to 0) when the main feed of the pack was never collected, or when the count is 0 but a rule of the pack is Not collected or its main feed is only partly collected: such a 0 is not "nothing open". The tiles of the other pages over views with a basis follow `docs\dashboard-writing.md`, "A tile over a feed that was not read". The name card says which: `installed`, `not installed`,
or `skipped` (its action list lacks a contract column, so the engine left it out; the Collection page names the view and the reason).

**Store status.** One word for the whole store, from `Home_Verdict.Level`:

| Word | When |
|---|---|
| In order | Every feed is fresh, no feed has items that need a look, no kept result failed to build. |
| Look | A feed is late or was never loaded, or some feed has items that need a look. |
| Act | A feed is failing, or a kept result failed to build. |
| No feeds | No feed is registered in the store. |

**Freshness.** A feed that is switched off is `Off` and is left out of every count. Otherwise, first rule that fits: `Failing` (the
newest load failed), `Never` (no complete load yet), `Late` (the newest complete load started more than twice the feed's cadence ago:
the same rule as `Feed_Freshness.IsStale`, counted from the newest load of the store and not from the clock: `Feed_DataFreshness`), `Fresh`. A feed a pack declares that nobody registered is a row with State `Never`.

**Did we collect everything.** A feed that visits one object at a time (a visit feed) has items. An item is *collected* when its last
successful visit is newer than twice the cadence. An item that is not collected is *missing with a known reason* when the ledger says
why (parked after repeated errors, refused by the collector with a text, or not visited yet in a feed that is moving) and *missing, needs
a look* when the ledger says nothing (parked or refused without a text, never visited in a feed that is not fresh, or visited once and
now overdue). An object that no longer exists is answered by the collector (a "not found" row) and counts as collected. Items the
keys query no longer returns are not counted; the table says how many there are. A feed that does not visit has no items: its card says
how many rows its newest load wrote, and a late, failing or never loaded feed is shown by its state.

**The sentence.** For example: "All 14 feeds are fresh. 3 feeds have items that need a look." or "11 of 14 feeds are fresh (1 failing, 1
never loaded, 1 late). No feed has items that need a look. 1 kept result failed to build."

**People.** A person is one person across packs, on the person key (the lower case object id of the directory user). Their state is
the worst any pack reports, in the order Gone, Disabled, Guest, Active. A leaver is a person who is Disabled or Gone and still owns
something; those who own something alone come first, because that object loses its only owner. A pack that cannot tell gives an empty state (the apps pack gives Disabled or Active when the owner call says,\nempty when it did not, and never Gone or Guest).

## Colours

Core panels only. The look follows the groups and licences pages.

- **Priority, the same on every page of every pack.** High red `#dc3c3d`, medium amber `#fbb315`, low blue (`#338ced` on a card, `#8fb8e8` in a table or bar). A card is green at 0 and red (high) or amber (medium) from 1.
- **State colours.** Fresh green `#0aac23`, Late amber, Failing red, Never orange `#c2761b`, Off grey. A person's state: Gone red, Disabled amber, Guest `#b2478c`, Active green. Owned alone is red, shared light blue.
- **Collected, explained, missing.** Collected `#1f9e89`, missing with a known reason light blue, missing that needs a look `#c2761b`.

## Cost

Panel queries read the home views, which read the unions of the packs. The unions are plain `UNION ALL` views over the packs' own action
and ownership lists, so a panel costs what those lists cost; the lists of a large store are kept tables
(`docs\reports.md`, "Kept results"). See "Cost ranking" below.

**Cost ranking.** No timing of a real store is published. On large stores the cost was in the action and owner lists of the apps, sites and groups packs, so these three lists are kept tables:
`App_Action` was read by 28 cards of the Home page, `Site_Ownership` by every panel of the People page, and `Group_Ownership`, joined to the directory view, took very long to build. Now `reports\apps\kept.txt` keeps `App_Action` and `App_Ownership`,
`reports\sites\kept.txt` keeps `Site_Ownership`, and `reports\groups\kept.txt` keeps `Group_Ownership` (it joins the kept `Group_Inventory` for the name). The home pack itself keeps nothing: its views only count and group what the packs give,
and `Home_Freshness` and `Home_Collection` must show the minute. They read the ledger (`VisitItem`), which is small.

## Views

All views are in `reports\home\views.sql`; the comment above each is its rule.

| View | One row per | Rule |
|---|---|---|
| `Home_PackAction` | pack with an open action, and a pack whose main feed was not collected (NULL counts) | Open actions by priority (and Other), the rule with most actions and its count; `MainCollected` (state of the main feed) and `RulesNotCollected` (rules that give no finding because a feed is missing): a count beside `RulesNotCollected` above 0 counts the rules that could be judged, and NULL counts say not collected, never none. |
| `Home_Freshness` | feed | State (Fresh, Late, Failing, Never, Off), age and cadence in minutes and in words, age against cadence, rows, last load and its error. |
| `Home_Collection` | feed that is switched on | Unit (items or rows), total, collected, missing with a known reason, missing that needs a look, parked, refused, waiting, overdue, gone, percent collected, a note. |
| `Home_Verdict` | store (one row) | The sentence, the level, and the counts behind it. |
| `Home_KeptProblem` | kept result that is not in order | Failed, Never built or Stale, with age, rows and error. |
| `Home_Owned` | object and owner | `Mgg_Ownership` with the person key in lower case. |
| `Home_Person` | person | Owned, owned alone, packs, the worst state. |
| `Home_PersonPack` | person, pack and kind of object | Owned and owned alone. |
| `Home_Leaver` | leaver | A person who is Disabled or Gone and owns something, with the order (sole owners first). |

The union views themselves (`Mgg_Action`, `Mgg_Ownership`, `Mgg_Contract`) are made by the engine, not by the pack
(`docs\reports.md`).

## Setup tables

None. The rules and the priorities of the findings are set in the setup table of each pack (`GroupRule`, `SiteRule`, `AppRule`...).
