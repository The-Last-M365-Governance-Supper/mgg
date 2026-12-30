# Reports

The engine lands data. A report is a set of views over that data, kept in a file, plus whatever tool shows them (Grafana, Power BI,
Excel on a flat export). This page covers the file and the command that puts its views into the store.

## What a report is

A folder under `reports\` with a `views.sql` file:

```
reports\
  licences\
    views.sql
```

The file holds `DROP VIEW IF EXISTS` and `CREATE VIEW` statements, written over the `_Current` views of the landing tables:

```sql
-- One row per department: how many people it has.
DROP VIEW IF EXISTS People_ByDepartment;
CREATE VIEW People_ByDepartment AS
SELECT Department, COUNT(*) AS Users
FROM Entra_User_Current
GROUP BY Department;
```

Say at the top of the file which tables it reads and which feeds fill them, so the reader knows what to run first.

## Putting it into the store

```
pwsh -NoProfile -File src\Install-MggReport.ps1 -List
pwsh -NoProfile -File src\Install-MggReport.ps1 -Report licences
pwsh -NoProfile -File src\Install-MggReport.ps1 -File C:\Reports\my-views.sql
```

- `-List` names the reports found under `reports\`. The engine ships `licences`, `apps`, `mailboxes`, `identity`, `sites`, `rooms`, `retention`, `groups`, `service`, `copilot`, `powerbi` and `home`. The first eleven read your data (`copilot` stands alone and does not need `licences`: [field-guide\report-copilot.md](field-guide/report-copilot.md)); `home` reads only the engine's own views and joins the others (see "Joining the home page").
- `-Report <name>` applies `reports\<name>\views.sql`. Every pack install also leaves the basis tables in the store, for the packs that are installed: `Mgg_ViewBasis`, `Mgg_ViewFeedState`, `Mgg_PackFreshnessKept` and `Mgg_RuleStateKept` ("What a figure rests on") are built by the `home` report, so the installer installs `home` after a pack when the store has none (one printed line says so; with `home` in place every install refreshes the rows of the packs). A tile therefore never meets a missing table, whether or not the home pages are wanted; a reports folder without `home` gets a WARN instead.
- `-File <path>` applies a file kept anywhere, for views of your own that do not belong in the repository.
- `-ConfigPath` picks the config file, as for the runner. `paths.reports` moves the reports folder.

The whole file is applied in one transaction: all of its views, or none. Apply it again after every change to the file; it does no
harm to apply it twice. It works while a runner is collecting, and waits for a moment when the runner is writing.

After that the views are there for any tool that reads the store, and for the flat export:

```
pwsh -NoProfile -File src\Export-MggView.ps1 -View Licence_Demand
```

## What the file may contain

Only views. The command reads the file before it touches the store and refuses it when it finds anything else.

| Rule | Why |
|---|---|
| Every statement is `DROP VIEW IF EXISTS <name>` or `CREATE VIEW <name> AS ...` | A report file cannot change or remove landed data. |
| A dropped view is created again in the same file | A report cannot remove another report's view. |
| No name ending in `_Current`, `_Dim` or `_Wide`, no name starting with `Mgg_` or `sqlite_`, and no name of a table | Those belong to the engine. |
| A view that exists already needs its `DROP VIEW IF EXISTS` before the `CREATE` | So that applying twice is always the same as applying once. |

Comments (`--` and `/* */`) are fine. A `;` inside a quoted text does not end the statement.

## A view over data that is not there yet

A report can declare the landing tables its views read in `landing-tables.txt` next to `views.sql`, one line `<Table>: <Column>, <Column>` per table (the columns of its `_Current` view that the views read; `#` starts a comment). The installer then makes each table that does not exist yet as an empty table with its `_Current` view, so every view of the report is readable on a store where no feed has run, and returns no rows (or its own "no data" marker). Nothing is registered for a feed: the first real load of the feed finds the empty table, drops it and makes the table as it would have without it (typed columns, indexes, owner, view of its shape); the declared columns that load does not name stay as columns without a type, so the views keep reading. A table that exists is never emptied and none of its rows is touched; a declared column it lacks (an older version's collector did not land it) is added empty (NULL, no type, never dropped or retyped), the `_Current` view of that table is made again by the engine, and the install logs one INFO line naming the columns added, so the views are readable before the feed runs again. A column that a view reads but `landing-tables.txt` does not declare is not added (the view is then "not readable yet"). Keep the file in step with `views.sql`: a test that installs the report on an empty store and reads every view fails when a view reads an undeclared column.

**Evidence-only tables.** A line of `landing-tables.txt` may end with the comment `# evidence-only`:

```
Teams_Team: id, displayName    # evidence-only
```

The table is evidence the pack uses where it can ("a team is built on this group"), not something its main figures stand on. The installer records the list in `Meta` as `EvidenceTables:<pack>`. A feed whose tables for this pack are all evidence-only (`Mgg_PackFreshness.Evidence = 1`) **never makes the pack stale and never sets its data date**: `Mgg_FindingPackAsOf` leaves it out of `DataAsOfUtc`, `DataIsStale` and `StaleFeeds`, and names it in `NotCollected` while it has no complete load. The pack's own views say "not checked: ..." where they would have used it (for the groups pack `Group_UsedForNote`; for retention the state of `Retention_OwnerState`), and the pack's `<Prefix>_DataDate` view lists it in `NotCollected` ("not collected"). A "Data as of" card of a dashboard names the required feeds only. A table that a main figure reads stays required.

**Evidence is never undated, and it has an age limit of its own.** Every pack with evidence-only tables has a view `<Prefix>_EvidenceState` (`App_`, `Group_`, `Licence_`, `Retention_`): one row per evidence feed with the date of ITS OWN newest complete load, a `State` (`Current`, `Old` or `Not collected`) and a `Text` (`mailbox data as of 2026-12-10`, `... (old)`, or `site data not collected`). The pack's `<Prefix>_DataDate` view carries the same texts in `EvidenceText` and the old ones in `OldEvidence`, so a page or a status line that shows the data date shows each evidence date beside it. Evidence is `Old` when its newest load is more than `EvidenceOldCadences` cadences of the feed before the data date of the pack; the setting is a row of the pack's own setup table (`Setup_AppSetting`, `Setup_GroupSetting`, `Setup_LicenceSetting`, `Setup_RetentionSetting`), default 2, the same rule the required feeds use. Old evidence does not make the pack stale and does not hold the finding history.

**Evidence may support a finding; its age or absence never makes one certain.** What each pack does with it:
- licences: `Licence_Reclaim` is `1 Certain` only on current mailbox data. With the mailbox feeds old, or the mailbox list not collected, a row that would be Certain because "no mailbox is on record" becomes `2 Check first` (`6 Not checked against mailboxes`) and says "Mailbox data is old (as of <date>)" or "Mailbox data not collected"; frees no seat and carries no saving. Rows that rest on a mailbox fact say "mailbox data is old (as of <date>)" in their detail. Tidy-up and do-not-delete rows rest on no mailbox fact and do not change. The do-not-delete signal "Inactive for longer than ..." is not judged on old activity data.
- groups: ABANDONED and EMPTY name old evidence with its date ("the evidence is old, so it may have changed since: team data as of ... (old)") and always say "Check first" or "Do not delete it".
- apps: with the sign-in data old or not collected, `App_Unused.Status` is `No data`: nobody is called unused (`SignInEvidence` says why).
- retention: never-released says the site may match a Classification row when the property bag is old or not collected, and held-exceeds-live says the live size comes from an old usage report; both start "Check first:". The owner state carries the date of the user list (`UsersEvidence`). Marked today: groups (licence assignments, sites, teams, directory roles), apps (sign-in activity of applications, groups and their members), licences (mailboxes, mailbox statistics and usage report, the usage reports of the services, sign-in activity, subscriptions), retention (the property bag, the site usage report, the users). `tests\Test-EvidenceFeeds.ps1` checks the rule: a pack with a required feed missing is stale, with only an evidence-only feed missing it is not and the text names what was not collected.

A view over a table that is neither declared nor landed is created all the same. The command says so:

```
WARN report report=licences view=Licence_Group result="not readable yet" reason="... no such table: Entra_LicensingGroup_Current"
```

Run the feed, and the view works; there is no need to apply the report again. (The reports shipped with the engine declare their landing tables, so this only happens to a report of your own that does not.)

## Status and verdict views

Every pack carries three views, with the prefix of the pack (Mailbox_, Identity_, Group_, Site_, Room_, Retention_, Svc_, PowerBi_, Copilot_, Licence_, App_), so that a page can draw a status strip without knowing the pack. The shape is the one of the licences pack; a front end shows `Sentence` as it is, maps `State` to its own colour and never composes or recomputes a sentence.

| View | Rows | Columns |
|---|---|---|
| `<Prefix>_Status` | one per topic of the pack | `Pack`, `Topic`, `Title`, `Sentence`, `State`, `Figure`, `Unit`, `Ord`, `Note` (a pack may add more at the end) |
| `<Prefix>_Verdict` | one: the first-look sentence of the pack | `Pack`, `Verdict` (`first-look`), `Sentence`, `State`, `Ord`, then `Topic`, `Figure`, `Unit` of the topic it comes from. The licences pack has one row per verdict instead |
| `<Prefix>_PackStatus` | one | `OldestCompleteUtc`, `OldestFeed`, `NewestCompleteUtc`, `FeedCount`, `FeedsNotFresh`, `FeedsNeverCompleted`, `DataAsOfSentence`; then, where the pack has money, `Currencies`, `MoneyNote`, `PriceRowsNoCurrency`, `PriceRowsNote`; then `SetupCount`, `SetupFilled`, `HasSetup`, `SetupNote`; then `FeedsPartial` (see What a figure rests on) |

- `State` is one of `good`, `warn`, `crit`, `neutral`. `Figure` is the number the sentence is about; `Unit` a word or the currency.
- Empty must never read as no. A topic whose data was not collected (no complete load of a feed it stands on) or whose customer setup is empty says so in its sentence (`... not collected`, `... not set up`), is `neutral` and has no `Figure`: never 0, never `good`. The verdict counts such topics in a closing sentence, and says `Nothing can be judged yet` when nothing could be judged.
- `<Prefix>_PackStatus.SetupNote` says `Not set up: <tables>` for the customer setup tables the pack reads and the customer is expected to fill (rules and settings are not counted: they have defaults), `Set up: ...` when filled, `No customer setup is needed for this pack.` when the pack reads none.
- The three views are kept tables (`kept.txt`: `<Prefix>_PackStatus`, `<Prefix>_Status` which reads it, `<Prefix>_Verdict` which reads Status, in that order), read by the side rail of every page. Each reads a view once and derives several values from that read. The data age they carry is the age at the build, which the runner refreshes after every pass. The apps pack keeps the core of its status and builds the rest live (older shape: `Note` before `Ord`); the licences shape is the reference. `Copilot_Status` and `Copilot_Verdict` keep the older column order too (`Note` before `Ord`).
- Each topic tests the feed or feeds its own figure comes from, never the pack as a whole, and tests in this order: collected? then set up? then judge. `actions` needs the main list feed of its pack (mailboxes and rooms: the mailbox list, identity: the user list, groups: the group list, sites: the site list, retention: the preservation hold library, services: the service health, powerbi: the two sharing lists and the workspace scan): with another feed loaded and the main list never completed it says `not collected`, never `0 open findings`. A setup that is filled but whose feed is missing says `not collected`; `not set up` is said only when the feed is there and the setup is empty.
- `Figure` and `Unit` go together: when `Figure` is NULL, `Unit` is NULL. A topic that is only partly collected (a part of the accounts not read yet, one of several access lists missing, a use check that cannot see every source) may keep its `Figure` only when its `Sentence` says what the figure covers and what is missing; its `Note` is then `partial` and its `State` is never `good`.
- `changes` is not known yet, never 0: it says `cannot be compared yet`, neutral, with no `Figure`, when a feed it compares has fewer than two complete loads or its newest complete load is a full reload (`Load.IsBaseline = 1`, a delta feed that started with empty state), because a full load says nothing about what changed. Where a pack compares several feeds (mailboxes, sites, rooms, identity) the figure counts the feeds that can be compared, and the sentence names the ones that cannot (`Note` `partial`). The identity topic counts accounts added, accounts removed, accounts whose sign-in tier went up and accounts whose tier went down, and gives the four parts.
- An overview sentence that breaks a total into kinds adds up to the total (an `other` part is named when the kinds do not cover it). The `groups` topic `indicators` counts the rules that judge (`Figure`); a rule that is only observed is not in the `Figure` and the sentence says `N switched on, M observed only`.
- Verdict order: crit first, then warn; among topics of equal state the open findings (`actions`) come first, then the topics in the order the pack names. Topics added in this round: identity `methods` (the sign-in methods registered, by tier, from `Identity_Method`), groups `entities` (groups placed and not placed in an entity, from `Group_ObjectEntity`), `overview` as the first topic of retention and powerbi (the services pack keeps `services` as its first topic).
- Topic keys are lower-case words, the same across packs where the topic exists: `overview` (the size of what the pack looks at), `actions` (open findings; `crit` while a priority 1 finding is open), `ownership`, `changes` (not known yet, never 0, with fewer than two loads), `indicators` (the groups pack: rules switched on), `data-age`, `setup`.
- Governance, not security: no topic names the person who did something, and no last sign-in is a topic. `tests\Test-PackStatusTrio.ps1` checks the shape on the demo store and the "nothing collected" rule on an empty one.
## What a figure rests on

A figure is only as whole as the feeds it was read from. "Empty must never read as no": a feed that was never attempted has no `Feed` row, no `Load` row and no landing row, and looks the same as a feed that ran and found nothing, unless the engine knows which feeds a pack and a view rest on without any load. This section says where that is known and what a page tests.

**Which feeds a pack reads, without a load.** The installer writes `Mgg_PackFeed` (`Pack`, `Feed`, `TableName`, `Role`) from the collector headers (`collectors\*.ps1`, `tables:`) crossed with the pack's `landing-tables.txt`; `docs\feeds.md` is made from the same two sources. `Role` is `main` (the main feed of the pack, `reports\<pack>\basis.txt`, line `* = <feed>`), `evidence` (every table of the feed in this pack is marked `# evidence-only`) or `other`. A pack installed before this table existed gets its rows when it is installed again. `Mgg_PackFreshness` reads `Mgg_PackFeed`: a declared feed that never ran is a row with `State` `Never`, `Attempted` 0, `Collected` `none`. `<Prefix>_PackStatus.FeedCount` counts the feeds the pack declares, never attempted ones included.

**Three words, one meaning everywhere.** A feed is `complete` (a Complete load exists), `partial` (no Complete load, a Partial load that carried rows: collected in part) or `none` (never attempted, failed, abandoned, or only running). `Mgg_PackFreshness.Collected` says it per pack and feed. `FeedsNeverCompleted` counts the `none` feeds; a `partial` feed is not in it but in `FeedsPartial` (appended to `<Prefix>_PackStatus`), and `DataAsOfSentence` names both. A topic that rests on a partial feed keeps its figure when the sentence says what is missing, carries the Note `partial` and is never `good`. A topic whose main feed is `none` is neutral with no `Figure` and no `Unit`, and says `not collected`.

**Topics.** Each pack's `<Prefix>_Status` names the feeds each topic rests on (the `tf` list in the view: `!feed` = the topic is about that feed and has no figure without it, any other feed makes the topic partial). The list is checked by `tests\Test-NeverAttempted.ps1`, which makes each feed of a pack never attempted in turn and looks at every topic.

**Rules.** `reports\<pack>\rule-feeds.txt` (`RULE: feed, feed|feed`: a comma is AND, a bar is OR, for a fact that two sources can tell, such as the lock state of a site from the site settings or from the tenant's site list) names the feeds a rule judges from; `Mgg_RuleFeed` holds it and `Mgg_RuleState` says per rule `Evaluated`, `Partial` or `Not collected` with the missing feeds in words. A rule that is `Not collected` gives no finding: the rule list of the pack's `ActionAll` leaves it out (a not-read input never satisfies a rule). **A soft feed (`~feed`).** A feed written with a tilde, `NOPROT: ~exo-mailboxes, graph-users`, is one the rule reads only to leave some objects out (the mailbox list, to leave shared, room and equipment mailboxes out of the identity use findings). A rule whose only unmet clause is a soft feed with no completed load is `Partial` in `Mgg_RuleState` (column `Mgg_RuleFeed.Soft` = 1, engine schema version 13): it still gives its findings, `Missing` names the feed, and the pack's `actions` topic says the count is not complete. A feed without the tilde keeps its meaning: no completed load, `Not collected`, no finding. A tilde in a bar group (`a|~b`) marks that feed only; a clause is soft when all its feeds are.
`NOUSE-LICENSED` of the identity pack judges an account on every report that records use of a service: the active-users report, the mailbox usage report and the Teams activity report (all three are in its `rule-feeds.txt`, ANDed). Without one of them the rule is `Not collected` and gives no finding: with fewer reports fewer uses are seen, and an account that looks unused only because a report was missing would be a false finding (round 16; it was a known limit before, and `tests\Test-NeverAttempted.ps1` exempted it). An account, mailbox or site that was not read is counted by the topic sentence (`N not read, so not judged`), never judged.

**Seeing it on the demo store.** `tools\New-MggDemoStore.ps1 -NeverAttempted <feed,feed>` builds the store with those feeds never attempted (no `Feed` row, no `Load` row, no landing row) and `-FailedFeeds <feed,feed>` with those feeds attempted and failed (a `Feed` row, Failed loads only, no landing row). `Set-MggDemoFeedState` (`tools\lib\DemoCore.ps1`) does the same on a store that is built.

**Counters.** A column of `App_Counter`, `Group_Counter`, `Identity_Counter`, `Mailbox_Counter`, `PowerBi_Counter`, `Site_Counter` (and, from round 14, rooms and retention) that is nothing but what one feed read is NULL while that feed has no completed load, never 0; a column that several feeds add up (the trustees of three access lists) keeps its number and the status topic says what is missing. The columns that count findings (`Actions`, `OpenFindings`, the priority counts) follow the rules: a rule that is Not collected gives no finding in the list nor in the count. Columns that say how much was NOT read (`NotRead`, `SearchUnknown`, `NoActivityDataSites`) stay numbers: they are the way a page says it.
**A zero is a count, never the absence of a read (round 17).** The test 	ests\Test-ZeroFigures.ps1 makes each of the declared feeds never attempted and then failed, one at a time, rebuilds the kept tables and compares every column of every `<Prefix>_Status`, `<Prefix>_Verdict`, `<Prefix>_PackStatus`, `<Prefix>_Counter` and `Home_Verdict` with the full store: a figure that was not 0 must be NULL (not 0) or keep its number with the Note `partial`, a State must not become `good`, a sentence must not start with `No ` or `0 ` because of a missing feed, and no sentence becomes NULL. What the test allows is listed in the test with a reason each: counts of findings (the rule that is Not collected is left out, the topic `actions` says not collected), counts of what was NOT read (`NotRead`, `MembersNotKnown`, `SearchUnknown`: with no list there is nothing to be unread), loaded flags (`PlacesLoaded`, `GroupsLoaded`) and the counts of feeds in a state of `Home_Verdict` (a feed made never attempted is no longer failing, late or off, it is in `Never`).
The status topics follow the same rule when a topic rests on several feeds and only some are missing: the topic is partial (Note `partial`, never `good`); when its figure would then be 0, the figure is NULL (a 0 that counts only what was read is not "none") and the sentence says `<Title> not counted in full (<what was not read> not read)`; a topic whose sentence would be built from a NULL counter says so the same way. A column that belongs to one topic only (`NotPriced`, `UnitsWithoutSeat`, `KeptSeats`, `UnlimitedLicences` ...) is NULL while that topic is not collected. The licences `briefing` says how many topics are not collected in full and has no figure and no `good` when nothing else is known.

**Views.** `Mgg_ViewBasis` is a kept table (reports\home, rebuilt with the other kept tables) with one row per report view that a page can read, in every pack: `View`, `Pack`, `MainFeed`, `FeedsNeeded`, `FeedsMissing` (never attempted included), `MissingFeeds` (in words: `Mgg_FeedWord`, `reports\engine\feed-words.txt`), `Basis` (`complete`, `partial`, `not collected`), `Sentence` (empty when complete; else plain words: what was not read and what the figure then counts), `FeedsPartial`. The feeds of a view are derived at install: the landing tables its definition reads, through the views and kept tables it reads (`Mgg_ViewFeed`; evidence-only tables do not count). The main feed is the main feed of the pack when the view rests on it, else the only feed it rests on, else declared in `reports\<pack>\basis.txt` (`<View> = <feed>`; `<View> = *` says the view rests on several feeds and none is the main one, so it is judged by how many were read). A page tile tests ONE row of this table: `Basis = 'not collected'` shows no figure, `partial` shows the figure and the `Sentence`.

**One row per view and feed (round 16).** The truth is per figure; a view is one verdict. `Mgg_ViewFeedState` (kept, reports\home, built before `Mgg_ViewBasis`, which is built from it, so the two agree) has one row per view and feed: `View`, `Pack`, `Feed`, `Role` (`main`, `other`, `evidence`), `FeedTitle`, `Collected` (`complete`, `partial`, `none`), `HasCompleteLoad` (0 or 1), `State` in words (`read`, `read in part`, `never attempted`, `not read` for a feed that was attempted and failed, was abandoned or only runs) and `Sentence` (what a page says next to the figure when the feed is not complete). A tile whose figure stands on one feed of a view that rests on several tests the row of that feed (`WHERE Pack = ... AND "View" = ... AND Feed = ...`), not the whole view. Evidence feeds are rows too (they were in no feed list before): a feed the view uses only through an evidence-only landing table of the pack (the teams, the site list and the licensing groups behind `Group_UsedFor`; the mailbox statistics behind `Licence_Reclaim`; the usage reports behind the retention tenant views; the capacities of `PowerBi_Counter`) is `Role evidence` (`Mgg_ViewFeed.IsMain` 2). A view whose required feeds are complete but whose evidence feed was not read is `partial` (never `complete`) and `Mgg_ViewBasis.EvidenceMissing` counts them; a view that rests on evidence only is `complete` (it says itself what was read, like `Group_EvidenceState`). `Mgg_ViewBasis.FeedsNeeded`, `FeedsMissing`, `MissingFeeds` count and name evidence feeds too. The main feed of a view is the feed its figure is about: the pack main when the view reads it, else the only feed, else declared in `basis.txt`; round 16 declares the pool views of the licences pack (`Licence_Projection`, `Licence_Cost`, `Licence_Product`, `Licence_FirstSeen`: graph-licenses, the licences the tenant bought, not the licences held by users), the room usage views (the room schedule), `Room_Approver`, `Room_ListSummary`, `Site_AdminSetting`, `App_DirectoryRole`, `App_PermissionRequested` and `App_Redirect`, where an audit found that the pack main feed made a view without its own subject only `partial`. The copilot views read `Copilot_UseAsOf` (the usage report's own date) and not `Copilot_AsOf` (which also reads the summary and the trend), so a missing trend report no longer turns a seat count to words. `Mgg_ViewBasis` has one more column at the end, `Short` (round 25): two or three words for a tile that has no room for the `Sentence` (`Not collected` when the basis is not collected, `Partly collected` when it is partial, NULL when complete); the page generator puts it in the tile and, in lower case, after the title of a table or a chart (docs\page-definition.md, section 5.4).

**Rule states and kept status tables (round 16).** `Mgg_RuleStateKept` (kept, reports\home: the columns of `Mgg_RuleState` and, appended, `Title`, the title of the rule as the pack says it, never the key; one cursor where the view costs 73) is what a page reads when a tile holds a rule state beside a second view. The title is not a column of the view `Mgg_RuleState`: the rule lists of every pack read that view, and a join to the rule titles of all packs there made the sources of five kept tables too deep for SQLite 3.54.1. `Copilot_Status` and `Copilot_Verdict` are kept tables like the status of the other packs. The identity rules `WEAK-PHONE` and `PHONE-BESIDE-STRONG` (default off) have rows too: they read the sign-in methods. `Mgg_ViewBasis`, `Mgg_ViewFeedState`, `Mgg_PackFreshnessKept` and `Mgg_RuleStateKept` are rebuilt after a load that failed as well as after one that completed.

**Which name a page reads for freshness.** `Mgg_PackFreshnessKept` (kept, the same columns as `Mgg_PackFreshness`, one cursor). The view stays for the readers that exist. Pages read `Mgg_ViewBasis` and `Mgg_PackFreshnessKept`, never the views behind them.

**What rebuilds them.** The runner pass (`Invoke-Mgg.ps1`) rebuilds a kept table when `Mgg_KeptResult.Stale` is 1. The pack status, status and verdict tables of every pack, `Mgg_ViewBasis` and `Mgg_PackFreshnessKept` also go stale after a load that failed, was abandoned or is held (before this they went stale only after a load that completed or carried rows, so a feed that began to fail left the kept status saying fresh), and the home tables are rebuilt after every install. `Install-MggReport.ps1 -RefreshKept` does the same by hand. The runner also rebuilds the pack status, status and verdict tables once a day (the first pass of a new day) even when no load came, because `Late` is a matter of the clock; the home tables are rebuilt once a day too. Nothing rebuilds a kept table between passes otherwise: the age in `DataAsOfSentence` is the age at the build.

**Tiles of the hand-made dashboards (round 18).** A stat, gauge or bar gauge of the dashboards of apps, licences, sites, retention, groups, copilot and home that reads a view with a row in `Mgg_ViewBasis` asks this table in its own query: a basis `not collected` gives NULL (the tile says `Not collected`), `partial` keeps the figure and turns a figure of exactly 0 into the text `Partly collected`; never a 0 coloured as good. Rule, tool and test: `docs\dashboard-writing.md`, "A tile over a feed that was not read".
## Kept results

A view reads its tables again on every query. A view that adds up a whole directory (every group, every room, every held item) takes seconds to minutes on a large store, and a dashboard page asks for it ten times. A pack can say which of its views are **kept**: the engine then keeps the result in a table with the same name, and rebuilds it after the feeds have loaded. The SQL of the pack and the dashboards do not change. They read the same name.

A pack declares them in `kept.txt` next to `views.sql`. One line per kept view, in build order (a kept view may read a kept view above it). `#` starts a comment. After the colon, each parenthesis is an index to make on the table. The indexes are optional.

```
# reports\groups\kept.txt
Group_Inventory: (GroupId); (Kind, Priority)
Group_Flag: (GroupId)
Group_GuestSummary
```

An index column may be followed by `NOCASE` (`(Department NOCASE)`) when the dashboard compares it without regard to case. One index has 1 to 4 columns, a table at most 4 indexes. Name the columns the panels filter and join on.

**At install.** `Install-MggReport.ps1 -Report <pack>` installs the SELECT of a kept view as the view `<Name>__src`, and `<Name>` becomes a table filled from it, with the indexes. Until the table is built, `<Name>` is a view over `<Name>__src`, so a reader never finds the name missing. The pack file itself is unchanged: it still has only `DROP VIEW IF EXISTS` and `CREATE VIEW` statements. A name may move into `kept.txt` or out of it between two installs; the install drops what is no longer needed. A table is built after the install transaction, so a long SELECT never holds the write lock. On an empty store the tables are made empty.

**When they refresh.** Every kept table records what it depends on: the landing tables of the pack (`landing-tables.txt`) and its setup tables (`setup-tables.txt`). A kept table is **stale** when it was never built, when a feed that writes one of those landing tables finished a load after the table was built (a load that landed no rows does not count for a delta or partial load), or when a setup table of the pack was loaded from its customer file after it. All the kept tables of a pack share these dependencies, so they go stale together. After the feeds of a pass the runner rebuilds every stale table, in the order of `kept.txt`, and logs one line per table:

```
2026-12-17T08:01:12Z INFO kept report=groups table=Group_Inventory rows=121450 seconds=41.2 result=built
```

A table is built aside and put in place with one short rename, so a reader (Grafana) sees the old table or the new one, never a missing or half filled one. If a build fails, the error is logged and kept with the table, the old rows stay, the later tables of the same pack wait, and the runner goes on. The same failing build is not tried again for 15 minutes. The runner config can turn it off or space it out:

| Setting | Meaning |
|---|---|
| `runner.keptResults` | `true` (default): refresh after the feeds of a pass. `false`: never; refresh by hand. |
| `runner.keptMinMinutes` | A table built less than this many minutes ago waits (default 0). Use it when a visit feed finishes a load every few minutes. |

**By hand.** Rebuild now, without installing again (after a change of a setup file the runner has not seen, or with the runner off):

```
pwsh -NoProfile -File src\Install-MggReport.ps1 -Report groups -RefreshKept
```

**Seeing the state.** The view `Mgg_KeptResult` has one row per kept table: `Report`, `Name`, `BuiltUtc`, `Rows`, `Seconds`, `Stale` (1 = a feed or setup table is newer than the table) and `Error` (the last failed build, empty after a good one). A dashboard of freshness reads it.

**The product line.** The view `Mgg_Product` has one row: `Product`, `Version`, `Vendor` and `FooterText` (for example `Moises Governance Grid 1.0.0 - X Domino Consulting`), written from `src\lib\Mgg.Version.psd1` when the store is created or opened for writing (the next run after a version bump brings it up to date). A Power BI or other report shows the same line by reading `SELECT FooterText FROM Mgg_Product`. The Grafana dashboards carry it as their last panel (`tools\Update-MggFooter.ps1`, checked by `tests\Test-Footer.ps1`).

**Which feeds a pack reads.** The view `Mgg_PackFreshness` has one row per pack and feed: `Pack`, `Feed`, `Tables`, `State` (`Fresh`, `Late`, `Failing`, `Never`, `Off`, as in `Home_Freshness`, or `No feed` when a landing table of the pack has no registered feed), `LastCompleteUtc`, `AgeMinutes`, `CadenceMinutes`, `LastLoadStatus`. It is derived from the landing tables a pack declares (`landing-tables.txt`, kept with the kept results) and the engine's `FeedTable` and `Feed` tables, so only packs with a `kept.txt` appear and no list of feeds is written by hand. A pack panel that must warn when a feed behind it is silent reads it with `WHERE Pack = '<pack>'`.

What to know:

- A kept table is as old as its last build. A dashboard that must show the minute (a count of the running feeds) should not read a kept view. `Feed_Freshness` is not kept.
- The table has the columns of the view and the same declared types (SQLite gives a table made from a SELECT the type of each expression: a column of a table keeps its type, a computed column has none). Comparisons and sorting behave as they did on the view. A collation written inside the SELECT list of a view (`x COLLATE NOCASE AS Name`) is not kept by the table; put `NOCASE` on the index and write the collation in the query that needs it.
- Builds need disk space for the table twice (the new one is built next to the old one) and, while running, a scratch file `<store>.kept-<Name>` next to the store, which is deleted afterwards.
- Anything that changes what a view says without a load (a changed `Setup_*` row inside the store, dimension rules) does not make a table stale. Use `-RefreshKept`.

## Words for codes and flags, names beside keys

A code or a flag in a view is never the only thing a page can show. The word is **added beside** the raw column, as a new column at the end of the view (the old columns and their order do not change; a page that reads the raw column keeps working; where a contract names a last column, as Class in the licence views that carry it, the words come before it). The conventions:

- **A flag as words** is `Yes` / `No` / `Not known`; an enabled flag is `Enabled` / `Disabled` / `Not known`; an allowed setting is `Allowed` / `Not allowed` / `Not known` (the old `App_Inventory.ImplicitAccessTokenLabel` and its two neighbours, which every new flag column follows in name: `<Flag>Label`). An empty flag is `Not known`, never `No` (empty never reads as no). A column whose raw value cannot be empty (a flag worked out from the text of a landed row) has no `Not known` in its words.
- **A code in words** is `<Column>Name` (`TemplateName`, `GroupVisibilityName`, `SignInAudienceName`, `ErrorName`). A code the view does not know is shown as landed, and an empty code is `Not known`. Where the empty value has a meaning of its own the word says it (`No group` for a site that carries no group id, `No member error` for a licensing group whose members have no error, `Not applicable` for the enabled flag of a nested group). The words of the sign-in audience are the words of `App_Change`; the words of the site templates, the method types and the licensing errors are those of `tools\lib\readable-names.json`, the file the pages use.
- **Customer free text** (notes, descriptions, exemption reasons, deciders) is shown as filled or empty only (`HasDescription`, `HasReason`, `HasExemptReason`, 1 or 0), never as the text and never as a guess at its meaning. The dynamic membership rule of a group is a setting of the object: `Group_Directory.MembershipRule` shows it verbatim, `HasMembershipRule` says whether one is set, and nothing translates it into words.
- **Sizes in gigabytes** (`UsedGB`, `LimitGB`, `SizeGB`, `QuotaGB`, `ArchiveGB`) are the bytes divided by 1,073,741,824, two decimals, empty when the bytes are empty.
- **`RuleTitle`** is the last-but-optional column of every pack's `<Prefix>_Action` (and of `App_Accepted`): the title of the rule beside its key. The eight columns of the action contract and their order do not change.
- **Entity labels** (`EntityLabel`, `EntityGroupLabel`, `7 Unknown` when the dimension has no row) are on the views the entity filters of the pages reach.

The word columns, by pack:

| Pack | View | Word columns |
|---|---|---|
| sites | `Site_Inventory` | `TemplateName`, `GroupVisibilityName`, `TeamName`, `UsedGB`, `LimitGB` |
| sites | `Site_Owner`, `Site_GroupAccess`, `Site_Counter`, `Site_Action` | `RoleName`; `GroupVisibilityName`; `UsedGB`; `RuleTitle` |
| apps | `App_Inventory`, `App_Redirect`, `App_Credential`, `App_Permission`, `App_ThirdParty`, `App_Rule` | `SignInAudienceName`; `IsWildcardLabel`, `IsHttpLabel`, `IsLocalhostLabel`, `IsCustomSchemeLabel`; `StateShown`; `ConsentKind`; `EnabledLabel`, `VerifiedLabel`, `HighPermissionLabel`; `StateName` |
| apps | `App_Action`, `App_Accepted` | `RuleTitle` |
| licences | `Licence_Action` | `RuleTitle`, `ObjectTypeName` |
| licences | `Licence_AssignmentError` | `AssignmentPathName`, `StateName`, `ErrorName`, `ErrorTitle`, `ErrorFix` |
| licences | `Licence_UserChange`, `Licence_Reclaim`, `Licence_DoNotDelete`, `Licence_Reconcile` | `AssignmentPathName`; `AssignmentPathName`, `MailboxTypeName`; `KindName`; `MemberErrorTopName` |
| licences | `Licence_Group`, `Licence_GroupHistory`, `Licence_GroupPlan` | `CriteriaName` (how the group came to be listed as a licensing group) |
| licences | `Licence_BaselineRule`, `Licence_FamilyRule`, `Licence_FamilyOverlap`, `Licence_FirstSeen` | `ProductName`; `ProductName`, `SkuId`; `KeepProductName`, `EntityLabel`, `EntityGroupLabel`; `GroupNames` |
| licences | `Licence_Drift`, `Licence_WhatIf` | `EntityLabel`, `EntityGroupLabel`; `EntityGroupLabel` |
| mailboxes | `Mailbox_Access`, `Mailbox_Trustee`, `Mailbox_Inventory`, `Mailbox_AccessSummary`, `Mailbox_SharedNoDelegate`, `Mailbox_Rule` | `TrusteeEnabledLabel`; `AccountEnabledLabel`; `HasArchiveLabel`, `SizeGB`, `QuotaGB`, `ArchiveGB`; `FolderReadLabel`, `SizeGB`; `FolderReadLabel`, `SizeGB`; `EnabledLabel` |
| mailboxes | `Mailbox_Action`, `Mailbox_ActionAll`, `Mailbox_AccessSummary`, `Mailbox_Access`, `Mailbox_OrphanTrustee`, `Mailbox_ExternalTrustee`, `Mailbox_FolderAnonymous`, `Mailbox_NearQuota` | `RuleTitle`; `EntityLabel`, `EntityGroupLabel` (from the new kept view `Mailbox_Entity`); `SizeGB`, `QuotaGB` |
| identity | `Identity_Guest`, `Identity_Role`, `Identity_Action`, `Identity_MethodTier`, `Identity_Method`, `Identity_User` | `InvitationStateName`, `DomainApprovedLabel`; `ViaName`, `IsPrivilegedLabel`, `GroupName`, `UserPrincipalName`, `DisplayName`; `RuleTitle`, `ObjectTypeName`; `MethodName`; `MethodName`, `CountsAsMethodLabel`; `EnabledLabel`, `HasPhoneLabel`, `HasExemptReason` |
| identity | `Identity_Rule`, `Identity_Exemption`, `Identity_NoProtection`, `Identity_Privileged` | `Meaning`, `Topic`; `HasReason`; `HasExemptReason`; entity labels (also on `Identity_Guest` and `Identity_User`) |
| groups | `Group_Inventory`, `Group_Flag`, `Group_Directory` | `VisibilityName`, `IsDynamicLabel`, `HasMembershipRule`, entity labels; `VisibilityName`, `IsDynamicLabel`, entity labels; `HasDescription`, `HasMembershipRule` |
| groups | `Group_Guest`, `Group_GuestSummary`, `Group_Person`, `Group_Owner`, `Group_Member`, `Group_Change` | `VisibilityName`, `ExternalUserStateName`, `GuestEnabledLabel`; `ExternalUserStateName`, `GuestEnabledLabel`; `AccountEnabledLabel`, `ExternalUserStateName`; `EnabledLabel`; `MemberTypeName`, `EnabledLabel`, `GroupName`; `SubjectName`, `MemberTypeName` |
| groups | `Group_UsedFor`, `Group_Edge`, `Group_Link`, `Group_Rule`, `Group_Action` | `GroupName`, `GroupKind`; `ParentName`, `ChildName`; `GroupName`; `Meaning`, `Topic`; `RuleTitle` |
| rooms, retention, copilot, service, powerbi | `<Prefix>_Action` | `RuleTitle` (the rule's title, or its meaning in the packs whose rule view has no title) |

`tests\Test-WordColumns.ps1` holds all of it: every word column exists, is never empty where its raw column is not, says `Not known` (or the stated word) where the raw column is empty, and takes only the words above.

### Not collected is not zero (round 14)

A rule state or a counter whose feed has no completed load is never `Evaluated` and never 0. In the rooms pack `Room_RuleState` says `Not collected` for the booking rules (`BOOK-*`, until the calendar-processing feed has read a mailbox), the location rules that stand on Places or on room lists, the use rules (free/busy) and `DUP-CANDIDATE` (Places); `Room_Counter` is NULL for the booking, access, Places and room-list counters and for `DuplicatePairs`; the topic `duplicates` of `Room_Status` is neutral with no Figure and no Unit without Places. `Retention_Counter` is NULL for every count and size while the visit feed has no load. The other packs' counters were not changed in this round (listed in the changelog).

### Deleted accounts, rights and type codes in words (round 14)

`ApproverNameShown` (`Room_Approver`), `TrusteeNameShown` (`Room_FullAccess`, `Room_SendAs`, `Mailbox_Access`, `Mailbox_Trustee`, `Mailbox_OrphanTrustee`) read `Deleted account` where the name column holds a raw security identifier; the raw text stays in its own column (`Entry`, `Trustee`, `TrusteeText`). `RightsWords` holds a stored rights array as comma-separated right names. In `Room_Change` the area Room says `Room` or `Equipment`, no longer the mailbox type code.

### Columns round (retention, rooms)

Retention: every size in bytes has a gigabytes column (`...GB`, two decimals) in `Retention_Counter`, `Retention_Site`, `Retention_WhatIf`, `Retention_WhatIfTotal`, `Retention_WhatIfSite`, `Retention_Release`, `Retention_Projection`; `MonthStart` (first day of the month, a date) beside every month text; `HeldBytes` and `KeptBytes` per what-if site; `HeldPercentOfSite` and `Kind` on `Retention_Site` (and `Kind` on `Retention_WhatIfSite`); `HeldBytes` on `Retention_OwnerState`; `VersionSharePercent` and `SitesRead` on `Retention_Counter` (the `versions` topic figure is `VersionSharePercent`, one decimal); `SiteUrl`, `MonthStart`, `MatchScopeName` on `Retention_Item`; `ScopeName` / `MatchScopeName` words for the scope; `ClassificationRows` in `Retention_PackStatus` (before the setup columns, which stay last). New views: `Retention_PolicyReach` and `Retention_ScopeHeld` (kept: which policy covers which site, held space per scope; status topic `policy-reach`, partial: a label rule covers items, not sites), `Retention_NamedScenario` (named scenarios only, never the policy in force), `Retention_Change` (a site's newest visit against its previous one, held bytes and items; a visit that stopped at its limit is `Not comparable`). Rooms: `Room_Booking.WindowBand`, `Room_Duplicate` `BusyShareA/B` and `LicenceA/B`, `Room_Cleanup.AgeDays`, new kept view `Room_LicenceSummary` (one row per licence held by a room account, seats per outcome, price and currency).

### Access below the top level (sites)

`Site_BelowTopSignal` (kept, one row per site the access visit landed): `SharingLinkGroups` (hidden groups whose name starts with `SharingLinks.`, SharePoint makes one per sharing link on an item), their split by the kind word in the name (`AnyoneLinkGroups`, `OrganisationLinkGroups`; the other kinds are only in `OtherLinkGroups`: the name does not give them reliably), `LimitedAccessPrincipals` (principals holding Limited Access on the root web, SharePoint's mark of access to something below the top level; the sharing-link groups and the system group of limited access are not counted), `HasSignal` and `HasSignalLabel` (`Yes`, `No`, `Not known`). `No` only for a site read in full; a site that was not read, is gone, locked, or read in part with no signal is `Not known`. `Site_Status` topic `below-top`: `N sites show access given below the top level`, Note `partial`, never good, and the sentence says a site with no signal is not proven clean. Nothing below the site is read: no collector and no permission were added.

## Joining the home page

**What the home pages read.** Not the unions themselves: `Mgg_Action` and `Mgg_Ownership` are unions of every pack's own view, so a panel that reads them opens cursors in proportion to the number of packs (316 of the budget of 320 with eleven packs). The `home` pack keeps two copies as tables, `Home_OpenActions` (= `Mgg_Action`) and `Home_OwnerRows` (= `Mgg_Ownership`), and every home panel reads those: 62 cursors at most with the same packs, however many packs there are (`tests\Test-HomeCursorBudget.ps1` installs every pack and generated packs beside them). The copies are kept tables that depend on EVERYTHING (the file `depends-on-all.txt` beside `kept.txt`; `KeptResult.Landing` and `SetupKeys` are `*`): stale after any complete load that carried rows and after any setup import, built after every other kept table of every pack, rebuilt after every install and once a day (an exception that ended). A pack changes nothing to join: it keeps offering its own `<Prefix>_Action`.

The `home` pack is the first page an operator opens: what needs doing across every pack, whether the data is fresh and complete, who owns what. It works with no pack installed, with one, or with all of them, and it knows nothing about any pack. A pack joins it by offering two views with fixed names and fixed columns. Both are optional. (A third contract, `<Prefix>_ObjectEntity`, is described below.)

The engine finds them, checks them and joins them into `Mgg_Action`, `Mgg_Ownership` and `Mgg_ObjectEntity` (`Mgg_Action` also leaves out the findings an active exception accepts, see "The findings loop"). It does this after every `Install-MggReport.ps1` (a report of the engine or a file of your own), so there is nothing to register. A pack that is not installed is simply not in the union. A store with no pack has both views, empty.

### The action contract: `<Prefix>_Action`

One row per finding, "this needs doing". Any prefix: `Group_Action`, `Site_Action`, `Contoso_Action`. The view or kept table must have these eight columns (extra columns are ignored):

| Column | Meaning |
|---|---|
| `Pack` | The name of the pack, the same on every row (`groups`). |
| `Rule` | A short code for the rule that found it (`NOOWNER`). |
| `Priority` | 1 high, 2 medium, 3 low. The home pages colour them red, amber and blue. |
| `ObjectType` | What kind of object (`Group`, `Site`, `Application`). |
| `ObjectKey` | The object's key in your pack (lower case id, or URL). |
| `ObjectName` | The name a person knows it by. |
| `Detail` | One sentence: what is wrong with this object. |
| `WhatToDo` | One sentence: what to do about it. |

**What a rule may say.** A rule never fires as certain on absence of evidence, and its `WhatToDo` never orders a delete, a removal or a retirement as if the pack knew what the object is used for: it says what to check first (the owner, the sign-in activity, what uses the group) or states the check the data already made. A rule that proposes a deletion on "nothing found" says "no use found in what is collected" and names what was NOT collected (the groups pack: `Group_UsedFor`, `Group_UsedForCheck`, `Group_UsedForNote`). `tests\Test-CheckFirst.ps1` reads every text.

Say in a comment at the view which rules exist and that one situation is reported once, as the engine's packs do. Offer a setup table `<Prefix>Rule (Rule, Enabled, Priority)` so that an operator can switch a rule off, put it in observe mode or change its priority without touching SQL (see `Group_Rule`, and "The findings loop" below: the pack's rule view has a `Mode` column and its action view sits over `<Prefix>_ActionAll`).

### The ownership contract: `<Prefix>_Ownership`

One row per object and person who owns it, "who is responsible for this". Only people: a group, an app or a mailbox that owns something is not a person. Columns:

| Column | Meaning |
|---|---|
| `Pack`, `ObjectType`, `ObjectKey`, `ObjectName` | As in the action contract. |
| `PersonKey` | A key that is the same for the same person in every pack: the lower case object id of the directory user. The home pages put the same person from different packs together on this key. |
| `PersonName` | The name to show; empty when the pack does not know it. |
| `PersonState` | `Active`, `Disabled`, `Gone` (the directory no longer holds the person), `Guest`, or NULL when the pack cannot tell. Say in a comment how you decide. |
| `OwnerCount` | How many PEOPLE own the object: distinct directory users who are owners. Groups and applications that are owners are not people and are counted apart (see "What an owner count means" below). |
| `IsSoleOwner` | 1 when this person is the only owner of the object of ANY kind (so `OwnerCount` is 1 and no group or application owns it too), else 0. The leaver list uses it: the objects such a person owns alone are the ones that lose their only owner. |

Map data you have; do not add logic of your own to it. Mailbox delegates are not owners, so the mailboxes pack offers no ownership list. A pack gives one row per object and person.

**What an owner count means (one definition for every pack).**

- An *owner* of an object is a principal the product lists as its owner. A *person* is a directory user (`OwnerType` user). Groups, applications (service principals) and "everyone" can be owners too, but they are not people.
- `OwnerCount` in `<Prefix>_Ownership` counts people, and only people. A pack's own views count the other kinds apart, in columns of their own (the applications pack: `PeopleOwners` and `ServicePrincipalOwners` in `App_OwnerStatus`; the groups pack: `PeopleOwners` and `OtherOwners` in `Group_Inventory`), and never add them into one number that is then called "owners" without saying of which kinds.
- An object that is owned only through a group or an application is **owned**: that is a state (`OwnedThrough` = `Applications only` in the applications pack, `OwnerState` = `Owned by applications only` in the groups pack), not a zero. Zero people owners with an owner of another kind is not "no owner": a rule that says "no owner" fires only when there is no owner of any kind, and only when the owners were read (no owner is never claimed for an object nobody has looked at). Such an object has no row in `<Prefix>_Ownership`, because there is no person to give a row to.
- `IsSoleOwner` is about losing the last owner of any kind (see the table above).
- The packs that offer `<Prefix>_Ownership` and what each counts: apps, groups and retention follow this definition. The sites pack (`Site_Ownership`, not edited here) still counts every principal (people, groups, apps, everyone) in `OwnerCount`, and so does the powerbi pack (`PowerBi_Ownership`: every owner of a link or a workspace, people or not; only people get a row). identity, mailboxes, rooms, licences, service and copilot offer no ownership view.

### What the engine checks

A view named `<Prefix>_Action` or `<Prefix>_Ownership` that does not have every column of its contract is **left out and reported**, never joined: one broken pack must not break the page of the others. So is a view that cannot be read (a table behind it is missing). Both are reported in three places: the installer logs a `WARN contract ... skipped=<view> reason=...` line, `Mgg_Contract` has a row with `Included = 0` and the reason, and the Collection page of the home pack lists it.

```
2026-12-17T08:01:12Z WARN contract view=Mgg_Action skipped=Contoso_Action reason="missing column(s): WhatToDo"
```

`Mgg_Contract` has one row for every view that was looked at: `Contract` (Action, Ownership or ObjectEntity), `ViewName`, `Included` (1 or 0) and `Reason`. A kept table counts as a view; its work names (`<Name>__src`) are never looked at.

To make the unions by hand, for example after you dropped a pack's views by hand:

```
Import-Module .\src\lib\Mgg.Store.psm1, .\src\lib\Mgg.Materialize.psm1
$s = Open-MggStore -Path <store> -DriverPath <driver>
Update-MggContractViews -Store $s
```

The runner does not need to call it. The SQL of the unions is made by `Get-MggContractViewSql`, which the store seam (`src\lib\Mgg.Store.psm1`) forwards to the active provider (the built-in one is `src\lib\providers\Mgg.Store.Sqlite.psm1`). The column lists of both contracts (`Get-MggContract`) are in `src\lib\Mgg.StoreCommon.psm1`.

### The entity contract: `<Prefix>_ObjectEntity`

One row per object, "which organisational unit does this belong to, and how do we know". Offered by `identity` (`Identity_ObjectEntity`, users), `groups` (`Group_ObjectEntity`) and `apps` (`App_ObjectEntity`, applications and service principals); joined into `Mgg_ObjectEntity` exactly like the other two, with the same `Mgg_Contract` check. Columns: `Pack`, `ObjectType`, `ObjectKey`, `ObjectName`, `Entity`, `EntityGroup`, `Confidence` (a numbered label, '1 Set explicitly' to '7 Unknown'), `Source`, `Detail`. The tables it reads (`Setup_Entity`, `Setup_EntityMap`, `Setup_EntityException`, `Setup_EntitySetting`) are engine setup tables, made empty at every install. All of it is in `docs\entity-dimension.md`.

### Which pack feeds which contract

`tests\Test-ContractCoverage.ps1` compares this table with the views of every `reports\<pack>\views.sql`, so it cannot go stale. A contract view that a pack does not offer is not an oversight to fill with a guess: the reason is in the last column, and where the product has no definition of an owner the question is written down instead of answered.

| Pack | Action | Ownership | ObjectEntity | Why a contract is not offered |
|---|---|---|---|---|
| apps | yes | yes | yes | |
| groups | yes | yes | yes | |
| licences | yes | no | no | Ownership: a licence, a licence pool and an assignment have no owner in the product, and the people who hold licences do not own them; the owners of a licensing group are the groups pack's `Group_Ownership`; a do-not-delete row names who decided it as text, not as a directory person. ObjectEntity: the pack READS `Mgg_ObjectEntity` (`Licence_Person`, `Licence_DoNotDelete`), so offering its own would make those views read themselves; the entity a customer typed on a do-not-delete row (`RequestedByEntity`) is shown beside the entity the dimension gives. |
| retention | yes | yes | no | Ownership: the owner the site usage report names is mapped to the person through the users list (`Retention_OwnerState`); a name the directory does not hold has no row and the state "Owner named by the report, not found in the directory"; a scenario has no owner. ObjectEntity: a held library has no organisational unit in the data; the property bag classification is not an entity. |
| service | yes | no | no | A service, an incident and a Message Center post belong to Microsoft's service, not to anybody in the tenant; none has an organisational unit. |
| home | no | no | no | The home pack is the consumer of the three contracts and offers none. |
| identity | yes | no | yes | Ownership: an account has no owner in the product, and the pack has no view that names one; the inviter of a guest and the manager of a person appear only in the advice texts, as people to ask. |
| mailboxes | yes | no | yes | Ownership: delegates are not owners, and the product has no definition of the owner of a mailbox. |
| sites | yes | yes | no | ObjectEntity: a site has no organisational unit in what is collected, and the pack has no entity view and reads none; the department of an owner (`Site_Owner`) is the directory attribute of that person, not the unit of the site. |
| rooms | yes | no | no | Ownership: approvers, calendar delegates and Full Access holders answer for or manage a room and are not its owners (`Room_Approver`, `Room_CalendarAccess`, `Room_FullAccess`), and the product has no definition of the owner of a room. ObjectEntity: the pack READS `Mgg_ObjectEntity` (the entity of the room account, a user, in `Room_Inventory`), so it offers none of its own. |
| copilot | yes | no | no | Ownership: a Copilot seat is a licence held by a person, and the holder does not own it (as in the licences pack). ObjectEntity: the pack READS `Mgg_ObjectEntity` (the entity of the seat holder), so it offers none of its own. |
| powerbi | yes | yes | no | ObjectEntity: a workspace and a shared link have no organisational unit in what is collected. |

### The home pack

`pwsh -NoProfile -File src\Install-MggReport.ps1 -Report home` installs twelve views. `Home_DataDate` (the data date of the pack, per feed and for the whole store), `Home_OpenActions` and `Home_OwnerRows` (kept copies of the engine's `Mgg_Action` and `Mgg_Ownership`, which every panel of the home pages reads instead of the unions), `Home_PackAction` (open actions per pack and priority, the top rule), `Home_Freshness` (state of each feed), `Home_Collection` (items collected, missing with a known reason, missing that needs a look), `Home_Verdict` (one sentence for the store), `Home_KeptProblem` (kept results that are stale or failed), `Home_Owned`, `Home_Person`, `Home_PersonPack` and `Home_Leaver` (people). The dashboards are in `docs\grafana-home.md`.
## The data date: one "today"

A page is a statement about the data, not about the moment somebody opens it. A store whose collection stopped three days ago must say what was true three days ago, and must say the same on every page, whenever it is read. So **no view of a report pack uses the clock** (`date('now')`, `julianday('now')`, `datetime('now')`, `strftime(..., 'now')`, `CURRENT_DATE`): every age, days-since, days-to, window and "past a date" test counts from the pack's **data date**.

The data date of a pack is the one the findings loop already uses (`Mgg_FindingPackAsOf.DataAsOfUtc`): the oldest, over the REQUIRED feeds that write the pack's landing tables (not the evidence-only ones, see "Evidence-only tables"), of the start of each feed's newest complete load. Each pack has ONE small view for it, with the same two columns: `DataDateUtc` (the moment) and `DataDate` (the day, yyyy-mm-dd), both empty when no required feed ever completed, and a third column `NotCollected` naming the evidence-only feeds with no complete load:

| Pack | View | Pack | View |
|---|---|---|---|
| apps | `App_DataDate` | retention | `Retention_DataDate` |
| groups | `Group_DataDate` | service | `Svc_DataDate` |
| licences | `Licence_DataDate` | home | `Home_DataDate` (one row per feed and one for the store, see below) |
| copilot | `Copilot_DataDate` (the two date columns only; use is measured against the usage report's own refresh date, `Copilot_AsOf`) | | |

A pack view that needs an age reads `(SELECT DataDateUtc FROM <Prefix>_DataDate)` and nothing else. The review date of an exemption (`ReviewOn`), the end of an exception (`EndsOn`) and the validity of a price are compared with the data date too, and the text says so (`as of the data's date`). The retention projections default their as-of date to it (`AsOfDate` in `Setup_RetentionSetting` may still pin a date on purpose). The home pack has no landing tables of its own: `Home_DataDate` gives, per feed, the start of its newest complete load (or partial load that carried rows), and for the whole store the newest of those; an item of a visit feed is collected when its last visit is within two cadences of its own feed's newest load, and the age of a kept result runs to the newest load of the store.

**Where the clock stays, on purpose.** These engine views measure the age of the DATA against the wall clock, because their whole job is to say that collection stopped:

- `Feed_Freshness` (`AgeMinutes`, `IsStale`, `StaleItems`), read by the runner, the console and the notifier, and `Mgg_FindingPackAsOf.DataIsStale` (the findings loop holds its update when collection stopped). No report view reads them: `tests\Test-NoClock.ps1`, part F, lists the engine views that use the clock (and every engine view that reads one) and fails when a view or a dashboard query of a report pack names one. `Visit_Freshness` has no clock at all (it counts items).
- Every report view reads `Feed_DataFreshness` instead: the same columns as `Feed_Freshness`, counted from the start of the newest load of the store that completed (or was partial with rows), the same date as `Home_DataDate` with `Feed = ''`. A feed is `Late` there when its newest complete load is more than twice its cadence older than the newest load of any feed. `Mgg_PackFreshness` (State, AgeMinutes, StaleItems), `Home_Freshness`, `Home_Verdict` and the pack status views therefore say the same on the day of the load and a week later. `Home_Freshness` also has one row (State `Never`) for every feed a pack declares (`Mgg_PackFeed`) that nobody registered, so `Home_Verdict` counts it in its total and as never loaded.
- `Notify_AsOf` uses today only when no feed ever loaded (an empty store has no data date), and `Notify_FindingAge.DaysSinceFirstNotice` is the age of a mail that was sent on the wall clock.

Everything else of the engine counts from the data date: `Mgg_FindingState.DaysOpen` (to the data date of the pack, or to the last time the finding was seen when the pack has no feed information), `Mgg_FindingFixTime` (the window ends at the data date), and the `Ended` flag of an exception (`Mgg_ExceptionRow`: ended when its `EndsOn` is before the data date of its pack: the data time of the last applied update of the findings loop, `FindingPack.AsOfUtc`, a table, so that the open list stays light). `tests\Test-NoClock.ps1` scans every pack's views and dashboard queries and the engine views for the clock against an allow-list, and checks that each data date view reads the feeds of its pack and gives the same date as the engine.

## The findings loop

A finding exists in a pack's view only while the data shows it. Left like that it has no first-seen date, no "fixed since", no way to be accepted for a while, and no way to run a new rule quietly first. The engine keeps that memory once, for every pack, report and notification. It is built from the contract views the packs already give, so a pack that follows the action contract gets it without a change; a pack that wants more offers three optional views.

### The history

The table `Finding` has one row per pack, rule, object type and object key (keys compare without regard to case). Columns: `Pack`, `Rule`, `ObjectType`, `ObjectKey`, `ObjectName`, `Priority`, `Detail`, `WhatToDo` (the latest texts), `FirstSeenUtc`, `LastSeenUtc`, `ClosedUtc`, `TimesSeen`, `ReopenedCount`, `ReopenedUtc`, and two columns the pack's optional views fill (`IsUnknown`, `AcceptedReason`/`AcceptedBy`). One engine function, `Update-MggFindingHistory` (store seam, `Update-MggFindings` in `src\lib\Mgg.Materialize.psm1`), brings it in step with the pack's findings, set-based, in one transaction:

| The finding is... | The history |
|---|---|
| new (no row for the key) | inserted, `FirstSeenUtc` = `LastSeenUtc` = the data time |
| there, and not closed | `LastSeenUtc` = the data time, `TimesSeen` + 1, the texts are the latest |
| gone | `ClosedUtc` = the data time |
| there again after it was closed | `ClosedUtc` empty, `ReopenedCount` + 1, `ReopenedUtc` = the data time; `FirstSeenUtc` stays |

**A finding closes only because fresh data no longer shows it.** Nothing closes one by a click, and no setting does. A rule that is switched off closes nothing either: its findings are left as they were and are not listed (`Mgg_FindingState` leaves them out) until the rule is on again.

**The time is the data's.** `FirstSeenUtc`, `LastSeenUtc` and `ClosedUtc` are the data time of the pack, `DataAsOfUtc` in `Mgg_FindingPackAsOf`: the oldest last-complete load start among the feeds the pack reads (`Mgg_PackFreshness`), not the clock of the update. Running the update twice on the same data changes nothing, and a pack that no feed has information on (a report of your own with no `kept.txt`) uses the clock. An update whose data time is older than the last applied one is skipped.

**When it runs.** `Install-MggReport.ps1` records the findings of the pack once after the install. The runner does it after the kept tables of a pass (`Update-MggFindings -Due`), for every pack whose kept tables were built in the pass, whose data is newer than its last update, or that is held. One log line per pack:

```
2026-12-24T08:01:12Z INFO findings pack=groups result=applied asof=2026-12-24T07:55:02Z opened=3 closed=5 reopened=0 open=241 reason=""
```

**Stale data holds the update.** A pack's data is stale when a feed it reads never completed or its last complete load is older than `StaleAfterCadences` (default 2) of the feed's cadences. While it is stale nothing is closed, reopened or advanced, `Mgg_FindingGuard` says `Held` 1 with a reason that starts `Stale data`, and the update is applied by itself at the first refresh with fresh data. `StaleAfterCadences` 0 turns the check off. A feed that is switched off ages like any other; a landing table that no feed fills (State `No feed` in `Mgg_PackFreshness`) is not counted.

**A list whose newest load failed or is held holds the update (`HeldFeed`).** Stale data is about age; this is about today. When a feed the pack reads is a **list** (`Completeness` list in `Mgg_PackFreshness`: what exists, which must be whole), is switched on, and its newest load is `Failed` or `Held` (the shrink guard), the older complete load is still shown and still recent, so the data is not stale, yet a finding closed, reopened or advanced from it could be wrong (the users load today, the user-licences read fails, yesterday's licences stay: a person disabled and unlicensed today shows as a licence to reclaim for a seat already free). Nothing is closed, reopened or advanced, `FindingPack.Status` is `HeldFeed`, `Mgg_FindingGuard` says `Held` 1 with a reason that starts `A list this pack reads` and names each feed with its status (`Mgg_FindingPackAsOf.BadFeeds`), and the update is applied by itself at the first refresh after a good load of that feed. Not a reason: a loop (it arrives item by item), a rolling feed (never whole), a feed that is switched off, a load that is still running. When a list is both stale and failed the pack is `HeldStale`. Only the finding history waits: the kept tables and the packs' views are not gated, and nothing is promoted.

**The mass-change guard.** An update that would make the open findings of a pack rise by more than `GuardRisePercent` (default 50) **and** by more than `GuardMinChange` (default 100) findings, or drop to zero from more than `GuardMinChange`, is not applied. The pack is held with the reason (`Mass change: ...`), the numbers in `PreviousCount` and `CurrentCount`, and the live views keep showing the data as it is. The hold ends when an update is within the limits, or when an operator releases it:

```
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -ConfigPath config\mgg.json -ReleaseFindings groups,apps
```

That applies the update now, for the named packs, with the guard off, and ends (it takes no lock and collects nothing, so it works while a runner is running). The first update of a pack, and an update when the pack had no open findings, is never held.

**Settings** (the file `FindingSetting.csv`, `Setting,Value`, in the setup tables folder; the view `Mgg_FindingSetting` shows the effective values):

| Setting | Default | Meaning |
|---|---|---|
| `StaleAfterCadences` | 2 | A feed older than this many of its cadences, or never complete, makes the pack's data stale. 0 = never stale. |
| `GuardRisePercent` | 50 | The guard holds a rise of open findings by more than this percent ... |
| `GuardMinChange` | 100 | ... and by more than this many findings; also the size a fall to zero has to start from. |
| `ExceptionMayBeOpenEnded` | 0 | 1 = an exception may have no end date. |
| `FixTimeWindowDays` | 180 | `Mgg_FindingFixTime` counts findings closed within this many days. |
| `ClosedKeepDays` | 730 | A closed finding (and the trend rows older than that) is forgotten after this many days. |

### Rule modes

Every pack's rule setup table (`Setup_<Pack>Rule`: `Rule`, `Enabled`, `Priority`) now takes a third value in `Enabled` beside on and off: **`observe`**. The rule is evaluated and its findings are recorded and counted, but they are marked Observed and are not in the open list. The rule view of each pack (`<Prefix>_Rule`, for retention `Retention_ActionRule`) has a `Mode` column, `On`, `Observe` or `Off`; `Enabled` is unchanged (observe counts as 1, a rule that is evaluated).

How it is wired, and why this way: the body of each pack's action view stays as it is under a new name, **`<Prefix>_ActionAll`**: every finding of the evaluated rules, observed ones included. **`<Prefix>_Action`**, the contract view with its eight columns, is now a thin view over it that leaves out the rules whose `Mode` is `Observe` (and, where the pack has them, the findings it could not judge). The engine reads `<Prefix>_ActionAll` and takes the mode from `Mgg_RuleMode` (made from the rule views with the contract views). This changes one view per pack, not its SQL: the alternative (a second contract view, `<Prefix>_ActionObserved`, with the whole query again, or a mode column on every branch of a view with 25 UNION branches) would have written each pack's rules twice. A pack that offers only `<Prefix>_Action` still works: its findings are all Open.

A new rule can start silent: in the rule view, `WHEN d.Rule IN () THEN 'Observe'` (empty in every pack now) takes the rule's code, and a row in the setup table (`on`, `observe`, `off`) overrides it.

| Pack | Rule view | Setup table | Views |
|---|---|---|---|
| apps | `App_Rule` | `Setup_AppRule` | `App_ActionAll` (also the unknown findings), `App_Action` |
| groups | `Group_Rule` | `Setup_GroupRule` | `Group_ActionAll` (kept), `Group_Action` |
| identity | `Identity_Rule` | `Setup_IdentityRule` | `Identity_ActionAll` (kept), `Identity_Action` |
| licences | `Licence_Rule` | `Setup_LicenceRule` | `Licence_ActionAll` (kept), `Licence_ActionUnknown` (kept), `Licence_Action` |
| retention | `Retention_ActionRule` | `Setup_RetentionRule` | `Retention_ActionAll` (kept), `Retention_Action` |
| rooms | `Room_Rule` | `Setup_RoomRule` | `Room_ActionAll` (kept), `Room_ActionUnknown` (kept), `Room_Action` |
| copilot | `Copilot_Rule` | `Setup_CopilotRule` | `Copilot_ActionAll`, `Copilot_Action` |
| service | `Svc_Rule` | `Setup_ServiceRule` | `Svc_ActionAll`, `Svc_Action` |
| sites | `Site_Rule` | `Setup_SiteRule` | `Site_ActionAll` (kept), `Site_Action` |

A kept table is rebuilt only when a feed or setup file changed; the mode is read when `<Prefix>_Action` is read, so `observe` takes effect at once. Switching a rule **off** or **on** changes what `<Prefix>_ActionAll` has and needs `-RefreshKept`, as it always did. The counters and flag views of a pack (`FlagCount`, `Flagged...`) state what is evaluated, observed rules included; the counts of the open list (`Group_Counter.ActionsHigh`, `Site_Counter.ActionHigh`, `Mgg_Action`) leave them out.

### Exceptions

One list for every pack: the setup table `Setup_Exception`, loaded from the file `Exception.csv` (an example is in `reports\engine\setup-tables\Exception.example.csv`).

| Column | Meaning |
|---|---|
| `Pack` | The pack of the finding (`groups`). Required. |
| `Rule` | The rule code, or `*` (or empty) for any rule of the object. |
| `Kind` | `ObjectKey` (the finding's object key, case ignored; empty means this) or `NamePattern` (the object's name; `*` is any text, case ignored). Like `Setup_DoNotDelete.Kind`. |
| `ObjectKey` | The key, or the pattern. Required. |
| `Reason` | Why it is accepted. **Required.** |
| `ApprovedBy` | Who approved it. **Required.** |
| `DecidedOn` | The date (`yyyy-mm-dd`). |
| `EndsOn` | The last day it holds (`yyyy-mm-dd`). **Required**, unless the setting `ExceptionMayBeOpenEnded` is on. |
| `Cost`, `Currency` | What the accepted finding costs, as the customer typed it: a number AND its currency (a cost with no currency is refused at load). It is the customer's figure: `Mgg_ExceptionState` shows it with its currency and `CostSource` = `Customer figure (Setup_Exception)`, and it is never added to money the engine computes (licence cost, retention price) or across currencies. Optional. |
| `Note` | Free text. |

A finding that an exception matches has State `Accepted`: it leaves the open list (`Mgg_Action`) and stays visible in `Mgg_FindingState`, with the reason, the approver and the end date. **When `EndsOn` has passed the finding is Open again by itself**, its `Detail` ends with `(exception ended on <date>)`. When several exceptions match, an active one wins over an ended one, a named rule over `*`, a key over a pattern. An exception that matches no finding (the object no longer has it) is `Unused` in `Mgg_ExceptionState`.

A row with a missing reason, approver or end date is **refused at load**: the run stops before any feed starts, with exit code 2 and a message that names the rows, nothing is loaded and the list from the last good file stays (`Assert-MggExceptionRows`):

```
ERROR stop exit=2 reason="setup table: Setup table file ...\Exception.csv: the exception list is refused, 2 row(s) are incomplete: row 3 (groups NOOWNER 0000...): Reason is missing | row 5 (sites * https://...): EndsOn is missing (an exception needs an end date; ...). Nothing was loaded; the list from the last good file stays."
```

The file needs all eleven columns in its header (cells may be empty). A row that got into the table another way and is incomplete does not count (`Mgg_ExceptionState.Complete` 0, `Problem` says why).

**How it relates to the pack's own lists.** `Setup_AppExpected` (apps: an application expected to be as it is) and `Setup_DoNotDelete` (licences: accounts whose licence is kept) are pack-specific forms of the same idea, and they keep working unchanged. A finding on `Setup_AppExpected` is in `App_Accepted`, not in `App_Action`, and the engine shows it as State `Accepted` (the reason and `DecidedBy` of that row as `ExceptionReason` and `ExceptionApprovedBy`). `Setup_DoNotDelete` does not accept findings: it keeps a licence from being proposed for reclaim (`Licence_Reclaim`), and its own upkeep (past review date, parked, account gone) is reported by the `protection-*` rules. A pack can offer `<Prefix>_Accepted` (`Rule`, `ObjectType`, `ObjectKey`, `Reason`, `DecidedBy`) to have its own list shown as Accepted.

### Unknown

A finding the pack could not judge (the data it needs is not collected) is State `Unknown`, not Open and not silence. A pack offers the optional view `<Prefix>_ActionUnknown` (`Rule`, `ObjectType`, `ObjectKey`): the findings of `<Prefix>_ActionAll` it lists are Unknown, and `<Prefix>_Action` leaves them out. Wired now: rooms (`Room_ActionUnknown`: BOOK-SUBJECT of a room that keeps the subject while the folder permission feed has landed but not read its calendar), apps (`App_ActionUnknown`: an application whose owners the owner visit has not read, rule NOOWNER, which App_Finding says nothing about) and licences (`Licence_ActionUnknown`: the `disabled-check` finding of a licence whose every disabled holder is "6 Not checked against mailboxes"). Candidates found, not done: identity NOPROT when authentication methods are not collected, groups OWNERSDISABLED/NOOWNER while the owners feed has not visited, sites (SEARCHOPEN where the search restriction is unknown, `Site_SearchExposure.SearchRestriction = 'Unknown'`), rooms (BOOK-APPR-GONE/BOOK-APPR-DISABLED while approvers are not resolved; BOOK-SUBJECT is wired) and the apps rules that need permissions (`App_Coverage` says which).

### The views to read

`Mgg_FindingState` (the columns are fixed; others read them): `Pack`, `Rule`, `ObjectType`, `ObjectKey`, `ObjectName`, `Priority`, `Detail`, `WhatToDo`, `State` (`Open`, `Observed`, `Accepted`, `Closed`, `Unknown`), `FirstSeenUtc`, `LastSeenUtc`, `ClosedUtc`, `DaysOpen` (whole days from first seen to now, to `ClosedUtc` for a closed one), `ExceptionReason`, `ExceptionApprovedBy`, `ExceptionEndsOn`, `DataAsOfUtc`, `DataIsStale`. The order that decides the state: Closed, Unknown, Observed, Accepted, Open.

`Mgg_FindingGuard` (fixed): `Pack`, `Held` (1 for a stale hold, a held list (`HeldFeed`) and for the guard), `Reason`, `PreviousCount`, `CurrentCount`.

For reports: `Mgg_FindingTrend` (`Pack`, `Rule`, `Day`, `Opened`, `Closed`, `Reopened`, `OpenAtEnd`: per data day, the counts of the day's updates and the open findings at the end of its last one), `Mgg_FindingFixTime` (`Pack`, `Rule`, `ClosedCount`, `MedianDaysToFix`, `P90DaysToFix`, `WindowDays`: findings closed within `FixTimeWindowDays`; median is the middle value or the mean of the two middle ones, the 90th percentile is nearest rank, the ceil(0.9 n)-th smallest), `Mgg_ExceptionState` (`ExceptionId`, `Pack`, `Rule`, `Kind`, `ObjectKey`, `Reason`, `ApprovedBy`, `DecidedOn`, `EndsOn`, `Ended`, `Complete`, `Problem`, `MatchedFindings`, `Unused`, `Cost`, `Currency`, `Note`), and the helpers `Mgg_FindingPackAsOf`, `Mgg_FindingSetting`, `Mgg_RuleMode`, `Mgg_FindingSource`, `Mgg_FindingSourcePack`, `Mgg_ExceptionRow`, `Mgg_ExceptionActive`, `Mgg_ExceptionMatch`. All of them exist, empty, on a store with no pack.

### What changes in `Mgg_Action`

`Mgg_Action` keeps its eight columns and its meaning, the open list. It now leaves out, besides what the packs' `<Prefix>_Action` views leave out (rules switched off, **observed rules**, **unknown findings**, accepted findings of the pack's own list), the findings that an **active exception** matches. Its counts fall by exactly those. The readers: the home pack (`Home_PackAction`, `Home_Leaver`, the home dashboards) read `Mgg_Action` and show the smaller numbers; the pack views and dashboards that read `<Prefix>_Action` directly (Group, App, Site counters, Licence_ActionEntity) get the observe and unknown rule applied through the view, **not** the engine exceptions, which only `Mgg_Action` and `Mgg_FindingState` apply.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Applied. Also when a view is not readable yet. |
| 1 | The store refused a statement. Nothing changed. Or a kept table could not be built (the views are installed). |

Order inside an install: the views are made (one transaction), then the kept tables are built, then the contract views are joined and every view is checked for readability. The kept build comes first because a kept name is only a placeholder view over `<Name>__src` until its table exists, and every view that reads it makes SQLite plan the whole nested definition again (the readability check takes minutes without the tables in place and seconds with them). A kept view that cannot be read or built does not stop the install: the failure is recorded on that table's row, the old table (if any) stays, later tables of the pack are skipped, the contract views and the readability check still run (the view gets its `not readable yet` warning) and the exit code is 1 with the reason.
| 2 | Configuration, a report that was not found, or a statement that is not allowed. Nothing changed. |

## Writing views that stay fast

- Join on the columns the feed has an index for (the `indexes:` line in the collector header) and write the join with
  `COLLATE NOCASE`; without it the index is not used.
- Join the `_Current` view directly. Wrapping it in `WITH x AS MATERIALIZED (...)` copies the whole table first and gives up the index.
  It still helps for a small table that is read many times.
- State every rule that is a choice (what counts as inactive, what counts as an error) in a comment at the view that makes it.
