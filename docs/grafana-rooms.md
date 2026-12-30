# Grafana dashboards: Rooms and equipment

`reports\rooms\grafana-generated\` holds the 16 Grafana dashboards of the rooms pack, one per page, over the views of the rooms report (`reports\rooms\views.sql`). They are written by `tools\New-MggGrafanaDashboards.ps1` from the page definition `reports\rooms\rooms.pages.psd1` (`docs\page-definition.md`); the hand-made pages that were here before are gone. The engine only collects; the dashboards only read views. The pack covers how complete the location of each room is, how rooms can be booked and who approves, how much they are booked, which licences room accounts hold and what each seat is worth keeping, room lists, duplicates, and what changed between loads.

**What was checked.** The generated JSON is byte-identical to what the generator writes from the definition. Every panel query runs on a demo store in every state of its variables, no query names a view twice, the figures that must agree do agree (`tests\pages\rooms.checks.psd1`), and what each page says when one feed is missing is checked against `tests\pages\rooms.expected.psd1` (`tests\Test-RoomDashboards.ps1`, `tests\Test-PlainFiguresHold.ps1`). **Not rendered by this test:** it does not open Grafana; the look of the pages was seen by the page author in a real Grafana on invented data only.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The rooms report in the store | `reports\rooms\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report rooms` |
| Feeds | `exo-mailboxes` (needed); `exo-calendar-processing`, `graph-places`, `graph-users`, `graph-licenses`, `graph-user-licenses`, `graph-room-schedule`, `exo-mailbox-permissions`, `exo-mailbox-folder-permissions`, `exo-recipient-permissions` (each optional) | Each with at least one complete load. Without an optional feed the views and pages still work and say what is missing: a room says Not read yet, a utilisation band says No data, a licence outcome says No licence, a rule whose data is missing says Not collected in `Room_Rule`. |

The two new collectors, `collectors\graph-places.ps1` and `collectors\graph-room-schedule.ps1`, are described under "Collectors" below. Both were
written from the Microsoft Learn pages and have **not been run against a tenant**.

## Import

1. **Dashboards** > **New** > **Import**, upload each file of `reports\rooms\grafana-generated\` (or all 16 through a provisioning folder: `tools\Export-MggDashboardsForProvisioning.ps1`, `grafana\README.md`). The folder is the pack's whole set: the pack is *switched*, there is no `reports\rooms\grafana` any more, and `src\lib\Mgg.PackDashboards.ps1` reads the generated folder.
2. Pick the SQLite data source in **Data source** on any page; the side menu on the left (the rail of the pack) carries the choice and the filters to the other pages.
3. The uid of a page is `mggp_rooms_<topic>`; the Overview is `mggp_rooms_overview` and the Action list is `mggp_rooms_actions`. The pages are rewritten by `tools\New-MggGrafanaDashboards.ps1` from `reports\rooms\rooms.pages.psd1`; do not edit the JSON by hand (`docs\page-definition.md`).

## Filters

`ds` (Data source) is on every page. A filter is a variable that a page lists in the table below; "All" is a marker value, not a list of every id. A file page (the page of one room, one issue, one workspace) shows nothing until one thing is chosen.

- `Country`: Title = Country; View = Room_Inventory; Key = Country; Label = Country
- `Site`: Title = Site; View = Room_Inventory; Key = Site; Label = Site
- `Room`: Title = Room; View = Room_Inventory; Key = RoomKey; Label = DisplayName; Search = True

## The pages

Each page has its question as its description, a **Data as of** panel in its head (the oldest last complete load of the feeds the page reads), and the side menu. **Pages with a time axis open on the last 90 days when they are opened directly**; the link in the side menu opens them on the dates the data covers. 16 pages:

| Page | Uid | Question | Filters |
|---|---|---|---|
| 1 Overview | `mggp_rooms_overview` | How many rooms there are, and what the pack says about them | none |
| 2 Action list | `mggp_rooms_actions` | What needs doing now, most urgent first | Site, Country |
| 3 Location | `mggp_rooms_location` | Where the rooms are and what the directory does not say about them | Site, Country |
| 4 Booking | `mggp_rooms_booking` | How the rooms can be booked, as their settings say | none |
| 5 Approvers | `mggp_rooms_approvers` | Which rooms have approvers who cannot act | none |
| 6 Access | `mggp_rooms_access` | Who holds access to the room mailboxes | none |
| 7 Licences | `mggp_rooms_licences` | What licences the rooms hold, and what they cost | Site, Country |
| 8 Use | `mggp_rooms_use` | How much the rooms are booked | none |
| 9 Demand | `mggp_rooms_demand` | When the rooms of a site are busy together | none |
| 10 Duplicates | `mggp_rooms_duplicates` | Which rooms may be the same room, and which show no sign of use | none |
| 11 Changes | `mggp_rooms_changes` | What changed between the two newest stored loads | none |
| 12 Room lists | `mggp_rooms_room-lists` | Which room lists exist and which rooms are in them | none |
| 13 Indicators | `mggp_rooms_indicators` | Which rules stand behind the action list, and which settings they use | none |
| 14 About | `mggp_rooms_data-age` | How old the data is, and what the report cannot see | none |
| 15 Export | `mggp_rooms_export` | The lists of the pack to take away | none |
| 16 Room file (hidden: reached by a link) | `mggp_rooms_room-file` | Everything about one room | Room |

What each page shows (the titles are those of the page; the long lists are cut):

- **1 Overview.** a verdict strip (the engine's sentence). 13 tiles: Rooms and equipment; Rooms; Equipment; Open findings; Rooms with a gap in the location; Rooms nobody can book; Rooms with no approver; .... 3 charts: Rooms by capacity band; Rooms by site; Rooms and equipment by booking mode. 1 tables: Rooms, most reasons to look first.
- **2 Action list.** a verdict strip (the engine's sentence). 8 tiles: Open findings; Priority 1; Priority 2; Priority 3; Rooms and equipment with a finding; Rules that are on; Rules that cannot say yet; .... 2 charts: Findings by area and priority; Findings by rule. 2 tables: Open findings, most urgent first; Rules that cannot say yet.
- **3 Location.** a verdict strip (the engine's sentence). 12 tiles: Rooms; Rooms with a gap in the location; Rooms with the five fields filled; Rooms with no Places entry; Missing capacity; Missing building; Missing floor; .... 3 charts: Where the capacity comes from; Rooms by site; Rooms by country. 2 tables: Rooms with a gap; Rooms as the directory holds them.
- **4 Booking.** a verdict strip (the engine's sentence). 16 tiles: Rooms and equipment read; Nobody can book; No automatic processing; Open to outsiders; Auto-accept, everyone; Auto-accept for listed people; Listed people book, others ask; .... 5 charts: Who may book; Outside messages; What the default calendar permission shows; What the booking settings do with the subject; Booking window, by band. 2 tables: Rooms with a booking setting to look at; Booking settings per room.
- **5 Approvers.** a verdict strip (the engine's sentence). 8 tiles: Rooms with no approver; Rooms with a disabled approver; Rooms with an approver that is gone; Rooms where no approver works; Approver entries; Approver entries with a problem; Rooms with at least one approver; .... 2 charts: Entries by problem and role; Rooms by number of working approvers. 3 tables: Rooms whose approvers cannot act; Entries with a problem; Approvers and who may book, by name.
- **6 Access.** a verdict strip (the engine's sentence). 12 tiles: Rooms and equipment; Full access held; Delegates only; Neither; Not read yet; Full access entries; Rooms with a Send As entry; .... 3 charts: Access to the mailbox; Who holds full access; What everyone sees of the calendar. 3 tables: Rooms and their access; Holders of full access; Who may send as a room.
- **7 Licences.** a verdict strip (the engine's sentence). 17 tiles: Seats on room accounts; Rooms holding a user licence; Accounts holding a licence; Room licences; Oversized seats; Dead seats; Merely entitled seats; .... 2 charts: Seats by licence and outcome; Seats by how they are assigned. 4 tables: Seats on room accounts; Cost per room; Unmet needs; Each licence on room accounts, with what it costs.
- **8 Use.** a verdict strip (the engine's sentence). 12 tiles: Rooms; Booked share of working hours, percent; Window, days; Rooms with data; Never booked; Low use; Medium use; .... 7 charts: Booked share per day; Booked share per stored load; Booked share per weekday; Booked share per site; Booked share by capacity band; .... 1 tables: Rooms, least booked first.
- **9 Demand.** 4 tiles: Sites; Sites with a peak figure; Highest share busy at once, percent; Hours a week with no room free. 2 charts: Highest share of rooms busy at once, by site; Highest share busy at once, by half hour. 1 tables: Sites.
- **10 Duplicates.** a verdict strip (the engine's sentence). 8 tiles: Possible duplicate pairs; Hidden from the address lists; Hidden and licensed; In no room list; Never booked in the window; Licensed and never booked; Unused for the whole setting; .... 2 tables: Possible duplicate pairs; Rooms with a sign of no use.
- **11 Changes.** a verdict strip (the engine's sentence). 11 tiles: Changes since the previous load; Rooms added; Rooms removed; Location fields changed; Room list joined or left; Booking settings changed; Licences gained; .... 2 charts: Changes by area and kind; Rooms and equipment per stored load. 3 tables: What changed; Rooms and equipment added or removed; What the stored history supports.
- **12 Room lists.** 4 tiles: Room lists; Empty lists; Rooms in a list; Rooms in no list. 1 charts: Members per list. 2 tables: Room lists; Rooms and their lists.
- **13 Indicators.** 20 tiles: Rules; Rules that are on; Rules only observed; Rules that are off; Rules evaluated; Rules whose source is not collected; Rules whose setting is not set; .... 1 tables: The rules behind the action list.
- **14 About.** a verdict strip (the engine's sentence). 4 tiles: Sources not fresh; Sources of this pack; Data date; Setup tables filled. 4 tables: Data as of, per source; Setup of this pack; The two data dates; What the report cannot see yet.
- **15 Export.** 5 tables: Rooms, one row each; Booking settings, one row each; Seats on room accounts, one row each; Use, one row each; Open findings, one row each.
- **16 Room file.** 4 tiles: Open findings; Seats on the account; Booked share of working hours, percent; Changes since the previous load. 12 tables: The room; Booking settings; Approvers and who may book; Holders of access; Who may send as the room; ....

A figure rests on the feeds of the view it reads (`Mgg_ViewBasis`, `Mgg_ViewFeedState`). When a feed is missing the page says short words ("Not collected") for a figure that rests wholly on it, carries the mark "partial" on a figure that rests on it in part, and a table or chart says "not collected" or "partly collected" in its title (`docs\reports.md`, "What a figure rests on"). `tests\Test-PlainFiguresHold.ps1` checks that a figure shown plain never changes when a feed is made missing.

## What a reader of the hand-made pages loses

- **Fixed colours:** the hand-made pages gave each category its own colour on every page (tiers, kinds, access paths, states of use, service states). The generated pages use the neutral blue for bars and the state colour only for states (see Colours).
- Compared with the eight hand-made pages: 81 items are covered, 19 partly, 9 are missing.
- **Needs an engine column or view:** the band bars (longest booking, rooms by number of lists, fields filled).
- **Not drawn, although the views have the columns** (page work): seats by how assigned limited to dead and oversized seats, rooms by licence outcome, group name on seats, list address, Office, average complete, default-zone days, busy outside working hours, and the Places series over time.
- **Dropped on purpose:** none.
- **Row cap:** tables show 50 rows; the hand-made ones showed 100 to 200.


## Colours

The generated pages take every colour from `tools\lib\PageDefTheme.ps1`; the page definition names states, never colours. Good `#0aac23`, needs a look `#fbb315`, failing `#dc3c3d`, neutral `#2370cd`, no data `#a3a3a3`. A bar chart has one neutral colour; a chart whose series are states takes the colour of each state. A card is green at 0 and amber or red from 1 only where the definition calls the figure a status; a count that is not a status is neutral. The fixed colour of each category that the hand-made pages used (tiers, kinds, access paths, states of use) is not carried over: see "What a reader of the hand-made pages loses".

Empty panels say why, in words and not in a number: a tile says short words ("Not collected", "nothing matches", "nothing chosen"), a table or chart with no rows says "nothing to show" and its title or the line under it says whether the source was not collected. The house rules are in `tools\lib\DashboardRules.ps1`.
## Setup tables

Five customer tables of the pack (CSV files in the setup-tables folder, `docs\setup-tables.md`); examples are in `reports\rooms\setup-tables\`. Each is made empty as
`Setup_<Name>` by the installer; an empty or missing row means the default. The pack also reads `Setup_LicencePrice` (the price list of the licences report, loaded once for the tenant) and the four
entity tables of the engine (`Setup_Entity`, `Setup_EntityMap`, `Setup_EntityException`, `Setup_EntitySetting`).

| Table | Columns | What it does |
|---|---|---|
| `RoomSetting` | Setting, Value | The settings below. |
| `RoomRule` | Rule, Enabled, Priority | Switches a rule off (Enabled 0, false, no, off), puts it in observe mode (`observe`) or gives it another priority (1, 2 or 3). A rule with no row keeps its default and is on. |
| `RoomTimeZone` | TimeZone, UtcOffsetMinutes | The offset (local time minus UTC, in minutes) of each time zone name that the room calendars state (for example `W. Europe Standard Time`, 60). A zone that is not here uses `DefaultUtcOffsetMinutes`. |
| `RoomLicenceClass` | SkuPartNumber, Class | Class of a licence on a room account: `Room`, `Basic` or `Pro` (a room licence, the last two with their tier), `Other` (a user licence), `Person` (a user licence that only works for a person who signs in; the customer says which). Without a row a part number holding ROOM, MTR_ or SHARED_DEVICE is a room licence (Basic or Pro when the name says basic, _pro or prem) and nothing is Person. |
| `RoomCountryWeek` | Country, WorkDays, WorkStart, WorkEnd, TimeZone, DecidedBy, DecidedOn | The customer's working week for a country (text compared without regard to case with the country of the room). It overrides the week the room's calendar states. A row needs days, a start and an end after it, else it is ignored; TimeZone (a name of `RoomTimeZone`) is optional. `DecidedBy` and `DecidedOn` are for the record. Empty by default. |

### Settings of `RoomSetting`

Every setting has a default; an empty cell is the default. A setting with no default says "not set" wherever it is shown.

| Setting | Default | What it does |
|---|---|---|
| `WorkStart`, `WorkEnd`, `WorkDays` | 08:00, 18:00, Mon,Tue,Wed,Thu,Fri | The default week, for a room whose calendar states none and whose country has no row in `RoomCountryWeek`. |
| `DefaultUtcOffsetMinutes` | 0 | The offset of a room whose time zone is not in `RoomTimeZone`. |
| `LowBelowPercent`, `HighFromPercent` | 10, 50 | The utilisation bands. |
| `WideWindowDays`, `LongDurationMinutes` | 365, 1440 | BOOK-WINDOW and BOOK-DURATION. |
| `UtilMinDays` | 7 | A room is judged (never booked, low use, unused, licensed and never booked) only after at least this many days of data, and only when its mailbox is at least this old: nothing fires on a new room in its first week. A room with data but too few days says "Too little data". |
| `NewRoomGraceDays` | not set | A further grace for a new room, in days since the mailbox was created. When set, the larger of it and `UtilMinDays` applies (`Room_Setting.JudgeMinDays`). |
| `UnusedDays` | 90 | USE-UNUSED: no booking in this many days, judged only once that many days of free/busy data exist. The window is the collector setting `daysBack` (default 28); with a shorter window the room is "Never booked" (USE-NEVER) instead. |
| `CapacitySmallMax`, `CapacityMediumMax` | 6, 12 | Capacity bands: Small up to 6 seats, Medium up to 12, Large above, No capacity when none is known. |
| `DemandFullPercent` | 100 | A half hour is full at a site when at least this share of its rooms with data are busy at once (100: no room free). |
| `SiteMinRooms` | 3 | A peak figure for a site needs at least this many rooms with data; below that the figure is empty and the state says so. |
| `DuplicateNameSimilarity` | 85 | Percent. Two rooms of the same site and floor whose names are at least this similar (and carry the same digits) are a possible duplicate: always "Check first", never certain, never merged. |
| `NamePattern` | not set | LOC-NAME: a pattern with `*` and `?` that the display name must match (case ignored). Without it the rule is not evaluated. |
| `BasicAllowance` | not set | LIC-BASIC: how many rooms the free room licence covers. **No value is asserted here: verify against Microsoft's current terms.** Without it the rule is not evaluated. |
| `RoomLicenceReplacement` | not set | The part number of the room licence that would replace a user licence on a room account; its price (from the price list) gives the saving of an Oversized seat. |

## Views and rules

All views are `Room_*` and are in `reports\rooms\views.sql`, each with its rule in the comment above it (38 views). A room key (`RoomKey`) is the user
principal name of the mailbox in lower case. Rooms are `RoomMailbox`, equipment is `EquipmentMailbox`; location quality is judged for rooms only
(the Places directory holds rooms, not equipment). Nothing is derived from names or places: department, city and country of the room account are
shown as they are.

**One "today".** No view of the pack uses the clock. Every count of days (`Room_Inventory.AgeDays`, `Room_Utilisation.DaysSinceBooked`) counts from the data date, `Room_DataDate`: the day of the last
complete load of the feed the figure comes from (exo-mailboxes for the age, graph-room-schedule for the days since a booking), the way the other packs count from the load that brought the data. A static check in
`tests\Test-RoomReport.ps1` finds any `'now'` in the views.

**The window.** The free/busy window is the collector setting `daysBack` (default 28, 1 to 365; `daysAhead` default 0). It is not raised by the report. Every figure that depends on it says the window in days in its
row (`WindowDays` on `Room_Utilisation`, `Room_UsageByBuilding`, `Room_UsageByBand`, `Room_DemandSite`, `Room_LicenceCost`, `Room_Counter`) or in its sentence (`Statement`, the details of the use findings, "Over 14 days").

| View | Rule |
|---|---|
| `Room_DataDate` | The data date of the pack (see above). |
| `Room_Setting` | One row of settings from `Setup_RoomSetting`, with the defaults above and the words "not set". |
| `Room_Rule` | The 40 rules with their default priority, one line of meaning, and the effective switch and priority from `Setup_RoomRule` (light on purpose: the engine reads it for every rule title and mode). |
| `Room_RuleState` | The same 40 rules with the State (Evaluated, Not collected, Setting not set) and what is missing, in words. |
| `Room_Name` | The distinct texts of the booking lists (approvers and the three policy lists), resolved once: object id, address, account name, then display name (display name finds mailboxes only); more than one object is Ambiguous, never the first. An SID is a Deleted account. |
| `Room_Inventory` | One row per room or equipment mailbox: capacity (Places, else the mailbox) and its band, building and floor (Places), site (building, else city), city and country (Places, else the room account), office text, department, hidden from the address list, the directory account's enabled flag, room list count, devices named in the Places entry, the missing flags, fields filled and percent complete, age in days from the data date, and the entity columns (`Entity`, `EntityGroup`, `EntityConfidence`, `EntityLabel`, `EntityGroupLabel`: the entity of the room account from the entity dimension; "No entity map loaded" when no map or exception is loaded, "7 Unknown" when the dimension does not know the account; never a guess). |
| `Room_Approver` | One row per entry of the approver list (ResourceDelegates) and the three policy lists, resolved: OK, Disabled account, Deleted account, Not found, Ambiguous name. |
| `Room_FullAccess` | Full Access entries of rooms (not inherited, not denied, not the mailbox's own account) with the kind of holder (User, Guest user, Mailbox, Deleted account, Not matched). |
| `Room_CalendarAccess` | The Calendar folder permissions of room and equipment mailboxes: the level of the Default and Anonymous entries, whether Default shows the subject, and the number of calendar delegates. Empty ("Not read yet") until the folder permission feed has read the mailbox. |
| `Room_SendAs` | Send As entries of rooms (not inherited, not denied, not the mailbox itself). |
| `Room_Booking` | One row per room or equipment mailbox: booking mode, who may book, limits, approver counts, every policy field Exchange returns (external meeting messages, subject deleted or kept, organiser added to the subject, private flag, comments, non-calendar items, forward to delegates, scheduling horizon, conflict limits, additional response filled or not), the access state (Full access held, Delegates only, Neither, Not read yet), outsiders and subject in words, and the booking flags (see below). |
| `Room_Licence` | One row per licence held by a room account: class Room licence or Other licence, tier, person-only, direct or through a group. |
| `Room_LicencePrice` | The price in force of each licence from the loaded price list (`Setup_LicencePrice`), as `Licence_Price`; no price is never 0. |
| `Room_LicenceSeat` | One row per licence held with its outcome: **Dead** (shown "Dead: cannot be used"), **Oversized**, **Merely entitled**, **Justified**, **Cannot judge**, with the reason, Check first, and the price, saving and currency from the price list. Cannot judge never carries money. |
| `Room_LicenceNeed` | Unmet needs, one row per room account and kind of missing licence, apart from the seats. |
| `Room_LicenceCost` | The cost of the licences a room account holds, per room and currency, from the price list only: yearly cost, unpriced seats, cost per booked hour, cost of a licensed room never booked. Group it by `EntityLabel` for the cost per entity. |
| `Room_ListMembership`, `Room_ListSummary` | Room list members (with whether the room is a mailbox of the store) and one row per list with its member count, buildings and whether it is empty. |
| `Room_DayUsage` | One row per room and day: working slots and busy, tentative and all-day busy slots, the week used (`WeekSource`). The availability string is cut into days; working hours are shifted to UTC by the room's offset. |
| `Room_Utilisation` | One row per room: booked percent of working hours over the window, busy hours per workday, last booked day and days since it (from the data date), band (Never booked, Low, Medium, High, No data, Too little data), days that used the default time zone, the week used and its days and hours, the window in days, and the state of the free/busy feed for the room. |
| `Room_UsageByDay`, `Room_UsageByWeekday`, `Room_UsageByBuilding`, `Room_UsageByBand` | The same by day, weekday, building and capacity band. |
| `Room_DemandSlot`, `Room_DemandSite` | Demand per site, weekday and half hour (the share of rooms busy at once: average, peak, days full), and per site the peak, when it was, and the hours a week no room was free; a peak needs `SiteMinRooms` rooms with data. |
| `Room_Duplicate` | Possible duplicates: pairs of rooms of the same site and floor with near-identical names. |
| `Room_Cleanup` | One row per room: every reason as a 0/1 flag (location, booking, access, licence, use) and `FlagCount`, so every reason is a filter and rooms with several reasons rank first. A rule switched off in `RoomRule` gives flag 0. |
| `Room_ActionAll`, `Room_Action` | The findings, one row per finding: `Pack` ('rooms'), `Rule`, `Priority`, `ObjectType`, `ObjectKey`, `ObjectName`, `Detail`, `WhatToDo`. `Room_ActionAll` is every evaluated finding (observed ones included, the engine reads it), `Room_Action` leaves out the observed rules and the findings that could not be judged. The Overview's Needs attention table reads `Room_ActionEntity`. |
| `Room_ActionUnknown` | The findings that could not be judged (the calendar permission of the room has not been read): State Unknown in the findings loop. |
| `Room_ActionEntity` | `Room_Action` with the area, the issue (rule title), the entity and the country of the room, for the list that shows them. |
| `Room_Counter`, `Room_CounterHistory` | The headline numbers (each equals the count of its list view; the tests check it) and the numbers per complete load for the history lines. |
| `Room_UtilHistory`, `Room_TrendState` | Free/busy per complete load (the newest 12) for the trend across loads, and what the stored history supports: "Not enough history" below two loads (or two days of findings). |
| `Room_Kept` | The rooms with an accepted finding in the engine's exception list (reason, approver, last day), for What if. |
| `Room_Change` | What changed between the two newest complete loads: rooms added or removed, Places fields, room list moves, booking settings (each room's newest read against its previous read, including external messages, subject and horizon), licences gained or lost. |

### Licence outcomes (one vocabulary)

The outcomes of a seat are the ones of the licences report: **Dead** (a licence the class table marks Person, on an account that cannot sign in; displayed "Dead: cannot be used"), **Oversized** (a user licence on a room
account: a room needs none for booking), **Merely entitled** (a room licence on a room that has a device and shows no booking in a window long enough to judge, always Check first), **Justified** (a room licence on a room with a
device that is booked), **Cannot judge**. Precedence: Dead, Oversized, Merely entitled, Justified. Teams Rooms devices are not collected, so a room licence is Cannot judge with the reason "devices not collected" and no
money, and Merely entitled and Justified do not appear until a device feed exists. An unmet need (a device without a room licence) is a separate row in `Room_LicenceNeed`, never a seat outcome; it is Cannot judge for the
same reason. Money comes only from the loaded price list; the saving of an Oversized seat needs `RoomLicenceReplacement` set and priced. The rule LIC-OVERSIZED replaces LIC-RECLAIM and the column `ReclaimRooms` became
`OversizedRooms`, `ReclaimLicence` became `OversizedLicence` and the words Room licence, Other licence, Both of `LicenceStatus` became `LicenceOutcome` (no alias is kept: only the tests of this pack read the old names, and they are changed).

### The rules (Room_Action)

Evaluated means the data it needs is collected. A rule that is not evaluated is listed in `Room_RuleState` with its state and has no findings, never silently absent. The 18 rules of the earlier report keep their codes (LIC-RECLAIM became
LIC-OVERSIZED).

| Rule | Area | Default priority | What it says | State |
|---|---|---|---|---|
| `LOC-CAPACITY` | Location | 3 | A room has no capacity in Places and none on the mailbox (0 or less is no value). | Evaluated |
| `LOC-BUILDING`, `LOC-FLOOR` | Location | 3 | A room that has a Places entry has no building, or no floor number and no floor label. | Evaluated |
| `LOC-CITY`, `LOC-COUNTRY` | Location | 3 | No city, or no country, in the Places address or on the room account. | Evaluated |
| `LOC-NOPLACE` | Location | 2 | The Places feed has landed rooms and this room is not among them. | Evaluated |
| `LOC-NOLIST` | Location | 3 | The Places feed has landed room lists and this room is in none. | Evaluated |
| `LIST-EMPTY` | Location | 3 | A room list has no member. | Evaluated |
| `LOC-NAME` | Location | 3 | The display name does not match `NamePattern`. | Setting not set until `NamePattern` is set |
| `BOOK-MANUAL` | Booking | 2 | AutomateProcessing is not AutoAccept: the mailbox does not answer booking requests. | Evaluated |
| `BOOK-NOBODY` | Booking | 1 | Nobody can book: no AllBookInPolicy, no book-in list and no request path, or the only way is through approvers and none of them is working (disabled, deleted or not found). | Evaluated |
| `BOOK-NOAPPROVER` | Booking | 1 | A request path exists and the room has no approver. | Evaluated |
| `BOOK-APPR-DISABLED`, `BOOK-APPR-GONE` | Booking | 2 | An approver's account is disabled; an approver was deleted (an SID) or no user or mailbox has that name. A group is not expanded, so a group named as approver is "gone" here. | Evaluated |
| `BOOK-APPR-ONLYDISABLED` | Booking | 1 | The room has approvers and every one is disabled or missing. | Evaluated |
| `BOOK-CONFLICTS` | Booking | 2 | AllowConflicts is on: the room accepts double bookings. | Evaluated |
| `BOOK-WINDOW`, `BOOK-DURATION` | Booking | 3 | BookingWindowInDays over `WideWindowDays` (365); MaximumDurationInMinutes over `LongDurationMinutes` (1440). | Evaluated |
| `BOOK-OUTSIDERS` | Booking | 2 | The room processes meeting messages from outside the organisation and everyone books without approval. | Evaluated |
| `BOOK-SUBJECT` | Booking | 2 | The room keeps the subject of bookings and the Default calendar permission shows it (Limited details or more). Unknown for a room whose calendar permission is not read yet, once the feed has landed. | Not collected until the folder permission feed has read a mailbox |
| `BOOK-RECURRING` | Booking | 3 | Recurring meetings are allowed and the scheduling horizon is not enforced: a series may run without an end (Exchange has no flag for it; this is the reading). | Evaluated |
| `ACC-FULL` | Access | 2 | Somebody holds Full Access to the room mailbox (a misconfiguration; calendar delegates are the designed way). | Not collected until the mailbox permission feed has read a mailbox |
| `ACC-SENDAS` | Access | 3 | A Send As entry on the room mailbox that is not the mailbox itself. | Not collected until the Send As feed has landed |
| `ACC-SELF`, `ACC-SELF-OPEN` | Access | 2, 1 | The room organises entries in its own calendar, recurring ones with no end. | Not collected: needs the organiser count of calendar entries (a read of calendar events, later) |
| `LIC-OVERSIZED` | Licence | 2 | The room account holds a user licence (an Oversized seat). Check first. | Evaluated |
| `LIC-DEAD` | Licence | 2 | A Dead seat: a licence the class table marks Person on an account that cannot sign in. Check first. | Evaluated |
| `LIC-BASIC` | Licence | 3 | The Basic allowance is not used up while Pro licences are held (one finding for the estate). | Setting not set until `BasicAllowance` is set |
| `LIC-NODEVICE`, `LIC-UNDER`, `DEV-UNLINKED`, `DEV-HEALTH` | Licence, Device | 2 | A room licence on a room with no device; a device without a room licence; a device linked to no room; a device that is not healthy. | Not collected: Teams Rooms devices |
| `USE-NEVER` | Use | 2 | No busy slot in the whole window, once the room is judged. | Evaluated |
| `USE-UNUSED` | Use | 2 | No booking in `UnusedDays` days, once that many days of data exist; it replaces USE-NEVER for such a room. | Evaluated |
| `USE-LOW` | Use | 3 | Booked less than `LowBelowPercent` (10) of working hours, but booked at least once. | Evaluated |
| `USE-LICENSED-NEVER` | Use | 2 | A licensed room shows no booking in the window. | Evaluated |
| `USE-NOTEAMS` | Use | 3 | Booked, but the device account shows no Teams activity (a signal, not proof). | Not collected: Teams usage per room account and day |
| `WEEK-UNKNOWN` | Use | 3 | The room has data and its week is the default week or its time zone is not in the time zone table. | Evaluated |
| `DUP-CANDIDATE` | Cleanup | 3 | Two mailboxes of the same site and floor look like one room. Check first. | Evaluated |
| `HIDDEN-LICENSED` | Cleanup | 2 | The room is hidden from the address list and its account holds a licence. | Evaluated |

Findings never name a person; they count (holders, approvers) and name rooms, part numbers and settings. They are signals, not proof.

A room's booking mode (`Room_Booking.BookingMode`): Not read yet; No automatic processing (not AutoAccept); Auto-accept, everyone (AllBookInPolicy);
Auto-accept for listed people (a BookInPolicy list and no request path); Listed people book, others ask (a list and a request path); Approval
required (no list, a request path); Nobody can book (none of these).

### Free/busy, working hours and the week

The free/busy feed gives, for each room and each day, a string of 48 characters (one per half hour, in UTC): 0 free, 1 tentative, 2 busy,
3 out of office, 4 working elsewhere. The booked share of a room is the busy slots inside its working hours over the slots of its working hours on
working days. Each room has its own week, in this order, and `WeekSource` says which: **"customer's week for the country"** (`RoomCountryWeek`), **"room's own setting"** (the working
hours its calendar states: days, start, end, time zone; an Exchange default cannot be told from a deliberate setting, so the words say where the week came from, not that somebody chose it), **"default week"** (`WorkStart`,
`WorkEnd`, `WorkDays` of `RoomSetting`). The time zone is the offset of `RoomTimeZone` for the zone the week names (the customer's zone, else the room's); daylight saving is not followed. Rooms on the default week
or an unlisted zone are flagged WEEK-UNKNOWN and counted on the Utilisation page (Rooms on the default week, Default-zone days): their share is a guess. Only free and busy are collected: no subject, no organiser, no attendee.

A room is judged only after `UtilMinDays` (7) days of data and when its mailbox is old enough; before that it says "Too little data". Peak demand per site needs `SiteMinRooms` (3) rooms with data.
The trend across loads is `Room_UtilHistory` (the share of all half hours booked per free/busy load, the newest 12) and `Room_CounterHistory`; with fewer than two loads `Room_TrendState` says "Not enough history".
A trend of utilisation over months, "never booked since creation" and "unused for 90 days" with the default 28 day window need more history: the proposal below.

### Access to the mailbox and calendar permissions

`Room_CalendarAccess` reads the permission feed of calendar folders (`exo-mailbox-folder-permissions`) for room and equipment mailboxes and the Calendar folder only. That collector visits every mailbox of the tenant and
reads every folder by default; the mailboxes report reads the same table for all mailboxes. The setting `collectors.exo-mailbox-folder-permissions.folderTypes = ["Calendar"]` limits the folders (cheap, but the mailboxes
report then sees only Calendar folders). Limiting the visit to room and equipment mailboxes would need a change of the `keys` line of the collector, which the mailboxes report shares: that is not done here. Until the feed has read a
mailbox every column says Not read yet and BOOK-SUBJECT is Unknown for it, never "fine".

## Kept results

`reports\rooms\kept.txt` keeps `Room_Name`, `Room_Approver`, `Room_Inventory`, `Room_Booking`, `Room_Change`, `Room_Utilisation`, the `Room_UsageBy*` views, `Room_LicenceSeat`, `Room_LicenceNeed`, `Room_LicenceCost`, `Room_DemandSlot`, `Room_Duplicate`, `Room_UtilHistory`, `Room_Cleanup`, `Room_ActionAll` and `Room_Counter` as tables. This brings the free/busy views and the cards that count findings down to the read of a table at a large room count. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report rooms -RefreshKept` does it by hand. The pack's SQL and the dashboards read the same names. A kept view is as old as its last build (see `docs\reports.md`, "Kept results"). The counts of days are from the data date, not the minute. `Room_DemandSlot` (rooms x days x 48 half hours), `Room_Duplicate` and `Room_UtilHistory` were measured on the fixtures and the demo store only, not at a large room count: expect minutes at refresh there, which is why they are kept.

## Collectors

| Collector | Shape | What it reads | Permission |
|---|---|---|---|
| `graph-places` | sweep, daily | `GET /places/microsoft.graph.room`, `/places/microsoft.graph.roomlist` and `/places/{room-list-address}/microsoft.graph.roomlist/rooms` (v1.0): rooms (capacity, building, floor, address, booking type, device names), room lists and their members. Tables `Place_Room`, `Place_RoomList`, `Place_RoomListMember`. | Microsoft Graph `Place.Read.All` (application) |
| `graph-room-schedule` | visit, daily | `POST /users/{room}/calendar/getSchedule` (v1.0), one call per 20 rooms and 28 days, availability view at 30 minutes in UTC. Tables `Place_RoomSchedule` (one row per room and window), `Place_RoomScheduleVisit` (one row per room and visit: Active, Error plus code, NotReturned, UnexpectedLength). Settings `daysBack` (28, 1 to 365) and `daysAhead` (0, 0 to 90) under `collectors.graph-room-schedule`. | Microsoft Graph `Calendars.ReadBasic.All` (application) |

The pack also reads `exo-calendar-processing` (every field it collects is carried into `Room_Booking`), `exo-mailbox-permissions` (Full Access), `exo-mailbox-folder-permissions` (calendar permissions, see "Access to the mailbox and calendar permissions"), `exo-recipient-permissions` (Send As), `exo-mailboxes` (hidden from the address list) and the schedule's working week fields (`WorkDays`, `WorkStart`, `WorkEnd`, `WorkTimeZone`, which `graph-room-schedule` already returned and now lands). No collector was changed for the 2.0 report.

`graph-room-schedule` is one of the two read-only POSTs of the product (getSchedule reads and writes nothing; the other is the Power BI scan request); it is marked `-ReadPost` and is
the one entry of the allow-list in `tests\Test-SecurityClaims.ps1`, which pins the file to that one call. `Calendars.ReadBasic.All` shows times
and status only, not subjects; an Exchange application access policy can limit which mailboxes an application may read
(`docs\security-assessment.md`, sections 1 and 2).

## Known limits

- **Cost of the free/busy views.** `Room_DayUsage` and what is built on it read one row per room and day; the cost is per room-day. See "Cost" below. A year of daily rows for many rooms (rooms x 365 room-days) is not something a view can
  read in 2 seconds; the default window is 28 days, and the collector writes one row per room and window, not per day.
- **Time zones are fixed offsets.** Daylight saving is not followed; a working window that would fall outside the UTC day (offsets beyond about
  plus or minus 6 hours for 08:00-18:00) is cut at midnight.
- **Approvers are resolved by name**, as Exchange returns them; names of groups are not expanded and appear as Not found. The policy lists
  (BookInPolicy and the others) hold a form that cannot be looked up without the legacy distinguished name, which is not collected; the report only
  uses them for counting and for the disabled or deleted account check.
- **Places data needs the Places directory to be set up** in the tenant. Without the Places feed building, floor and the Places entry itself are
  unknown, the completeness percentages are empty and the missing flags that need Places stay 0.
- **No Teams device data, no Teams usage, no read of calendar events.** Devices, device health, Teams usage per room account and the organiser count of calendar entries are later, separate feeds: the columns and rules they would feed (LIC-NODEVICE, LIC-UNDER, DEV-UNLINKED, DEV-HEALTH, USE-NOTEAMS, ACC-SELF, ACC-SELF-OPEN, Merely entitled, Justified) are present with the state Not collected or Cannot judge, never silently absent.
- **The window is a setting.** The free/busy window is 28 days by default (`daysBack`); it is not raised by the report. Figures that need longer (unused for 90 days, never booked since creation) say so ("Never booked" in the window, "Not enough history").
- **Entity of a room** is the entity of its directory account in the entity dimension (the identity pack); without the identity pack or a map the label says so.
- **Duplicate detection** compares names of rooms of the same site and floor with a two-letter-piece measure and equal digits: a candidate list for a person to check, with false positives and misses.
- **Equipment** is inventoried and gets booking and licence checks, but not location checks, and is not in the free/busy feed.
- **Changes** in booking rules are shown against the previous time the same room was read; a room read for the first time has none.

## Unverified points (VERIFY ON TENANT)

Everything below was written from documentation, nothing was run against a tenant.

- `graph-places`: that the Places directory is set up, that `Place.Read.All` is enough, that the properties come back as documented, that a room
  list is addressed by its email address in the path, that an unset floor number comes back empty and not as 0.
- `graph-room-schedule`: that an application with `Calendars.ReadBasic.All` may call getSchedule on a room's calendar and read other rooms through it;
  the number of schedules per call (20 is used) and the longest span (28 days is used); that midnight to midnight in UTC gives 48 characters a day;
  the shape of a per-schedule error; throttling at a large room count; that `workingHours.timeZone.name` is the room's time zone.
- `Get-CalendarProcessing`: the form in which ResourceDelegates and the policy lists come back, and that a request path with AllBookInPolicy off means
  the delegates are asked (`Room_Booking`).
- Licence classes: the part numbers of Teams Rooms and shared device licences in the tenant (`Room_Licence`).

## Cost

No timing of a real store is published. The views that do not read free/busy (`Room_Inventory`, `Room_Approver`, `Room_Booking`, `Room_Licence`, `Room_Change`) stay fast as the room count grows. The views built on
`Room_DayUsage` (`Room_UsageByDay`, `Room_Utilisation`, `Room_Cleanup`, `Room_Action`, `Room_Counter`) are slow at a large room count: the cost is per room-day, linear in rooms and in days, because the
availability strings must be cut and counted per day (reading a visit feed through `_Current` also costs time linear in the rows, which is
why the table holds one row per room and window and not one per day). Ways to bring it down, in order of effect: a shorter `daysBack` (cost is
linear in days), leaving the free/busy feed out on a very large tenant (every view still works without it and says No data), or the proposed
rolled-up table kept by the collector (see Proposals). A year of daily rows for many rooms is not possible to read live
with views.

## Proposals (not built)

- **Meeting-room devices.** Teams Rooms device inventory (type, health, last seen, pairing) and which room mailbox each device belongs to: a device without a licence, a licence without a device (the real reclaim candidates), a device that is offline for N days. Needs a collector over the Teams device APIs.
- **Call activity of room accounts.** Meetings and video hours per room and day, to cross-check bookings against activity (booked but no activity, activity but no booking). Needs a usage report collector; signals, not proof.
- **Capacity fit.** Typical meeting size against seats, from attendee counts (needs a collector that reads more than free/busy and privacy review).
- **A rolled-up utilisation table** (one row per room and week) kept by the collector, to keep a year of history without reading every room-day.
- **Trend of the work list.** `Mgg_FindingTrend` (the findings loop) and `Room_TrendState` give it as the days accumulate; it says "Not enough history" before two days are recorded.
