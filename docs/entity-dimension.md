# The entity dimension

Which organisational unit (an **entity**: a department, a company, a business unit, whatever your organisation calls it) does each object belong to, and **how do we know**?

The engine answers this in one place, `Mgg_ObjectEntity`, one row per object, with a `Confidence` that says whether the answer was decided by a person, read from the object's own attribute, worked out from its members, guessed from its name, or could not be told. Every choice in it is a **setting with a default**; nothing is built in for one organisation. The tables are yours, empty at first, and the engine works with them empty (every object is then "Unmapped" or "Unknown").

This is data mapping: the packs map the values you give them. They hold no rule of your organisation.

## The tables

Four engine setup tables, made empty at **every** `Install-MggReport.ps1` (so they exist on any store), loaded like any setup table (`docs\setup-tables.md`: a CSV in `<config dir>\setup-tables\`, the file is the whole truth). Examples are in `reports\engine\setup-tables\*.example.csv`; the declarations are in `reports\engine\setup-tables.txt`.

| Table | Columns | What it holds |
|---|---|---|
| `Setup_Entity` | `Entity`, `EntityGroup` | The entities you have, and the group each belongs to (a division, a region). Optional: an entity that is not listed is still used, with no group. When it is listed, its spelling here is the one shown. |
| `Setup_EntityMap` | `Kind`, `Value`, `Entity` | Maps a source value to an entity. See the kinds below. Value and Kind are matched without regard to case and surrounding spaces. |
| `Setup_EntityException` | `ObjectType`, `ObjectKey`, `Entity`, `DecidedBy`, `DecidedOn`, `Note` | An explicit decision about one object. It **always wins** until the row is removed. `ObjectType` is `User`, `Group`, `Application`, `ServicePrincipal` or `App` (both objects of an app). `ObjectKey`: for a group its object id; for a user its object id or its user principal name. `DecidedOn` as `yyyy-mm-dd`: with two rows for one object the later one counts. |
| `Setup_EntitySetting` | `Name`, `Value` | The settings below. A missing, empty or not understood value means the default. |

Kinds of `Setup_EntityMap`:

| Kind | `Value` is | Used for |
|---|---|---|
| `UserAttribute` | a value of the user attribute chosen by `UserEntityAttribute` (default `Department`) | people |
| `Domain` | a mail domain (`fabrikam.com`), exact match | guests always; members when `UserEntityByDomain` = 1 |
| `GroupAttribute` | a value of the group attribute chosen by `GroupEntityAttribute` | groups, only when that setting is not empty |
| `NamePrefix` | the start of a group's display name or mail alias (`FIN-`) | groups. The longest matching prefix wins |
| `AppNamePrefix` | the start of an application's or service principal's display name (`Contoso Payroll`) | applications. The longest matching value wins |
| `AppNameContains` | a text inside the display name (`HR `), case ignored | applications. Competes with `AppNamePrefix` by length; a prefix wins a tie |

## The result: `Mgg_ObjectEntity`

A third contract view, joined by the engine exactly like `Mgg_Action` and `Mgg_Ownership` (`docs\reports.md`, "Joining the home page"): every pack may offer a view `<Prefix>_ObjectEntity` with these columns, and after every install the engine unions the ones that have them. A store with no pack has `Mgg_ObjectEntity`, empty.

| Column | Meaning |
|---|---|
| `Pack` | The pack (`identity`, `groups`, `apps`). |
| `ObjectType` | `User`, `Group`, `Application` or `Service principal`. |
| `ObjectKey` | Lower-case object id (the same key the pack uses elsewhere). |
| `ObjectName` | The name a person knows it by. |
| `Entity` | The entity; NULL when `Confidence` is 6 or 7. |
| `EntityGroup` | From `Setup_Entity`; NULL when the entity is not listed there or there is none. |
| `Confidence` | A numbered label, so the order is stable (below). |
| `Source` | What decided it: `Setup_EntityException`, `User attribute Department`, `Mail domain`, `Group attribute <name>`, `Members`, `Name prefix`. |
| `Detail` | The evidence in one sentence. |

| `Confidence` | Meaning |
|---|---|
| `1 Set explicitly` | An exception row. |
| `2 Own attribute` | The object's own attribute (a user's department, a guest's mail domain, a group's own attribute) was found in the map. |
| `3 Inherited` | Reserved (an object that takes the entity of its container, for example a site of its team). No pack gives it yet. |
| `4 By majority` | The members of a group, by majority or plurality. |
| `5 By name` | A `NamePrefix` matched. |
| `6 Unmapped` | A source value exists and `Setup_EntityMap` does not know it. `Detail` **is** the value: `GROUP BY Detail` lists what to add to the map. |
| `7 Unknown` | No source value at all (an empty department, a guest with no mail address, a group nobody can be counted for). `Detail` says why. |

Unmapped and Unknown are different on purpose: different people fix them. Unmapped is fixed by whoever keeps the map (add a row); Unknown by whoever keeps the directory (fill in the attribute), or by an exception.

## Words for no entity

Where `Entity` is NULL a report still needs something to show, so every view that is meant for a report gives a label that is never NULL. The words are the dimension's own, defined once here and used everywhere:

| Case | Words |
|---|---|
| An entity, listed in `Setup_Entity` with a group | the entity (for `EntityLabel`), the group (for `EntityGroupLabel`) |
| An entity with no group (not listed, or listed with an empty group) | the entity; `(no group)` |
| `6 Unmapped` | `6 Unmapped` in the people, group, licence views (the `Confidence` text); `Unmapped` in `App_Entity` |
| `7 Unknown` | `7 Unknown`; in `App_Entity` `Unknown (<source>)` (`Unknown (no owner)`, `Unknown (owners not collected)`, `Unknown (no owner with an entity)`), or `entity dimension not installed` |
| An app outside the scope (other tenant, Microsoft) | `Not in scope (other tenant or Microsoft app)` |
| A finding about a tenant-wide object (a licence, a group, a list entry) | `Tenant-wide` |
| A finding of an app that is not in the inventory | `Not in the inventory` |

`EntityGroupLabel` is the group version of `EntityLabel`, added **at the end** of each view (existing columns keep their names and positions): the entity group when there is one, else `(no group)` when the entity has none, else exactly the words `EntityLabel` uses for that case. Unmapped and Unknown stay distinct in it. A filter or a chart on `EntityGroupLabel` therefore never shows a blank. `EntityGroup` itself stays NULL where there is no group.

`EntityGroupLabel` is on: `Licence_Seat`, `Licence_Person`, `Licence_ActionEntity` (account rows as above, `Tenant-wide` for the others), `Licence_DoNotDelete` (of the matched accounts' entity when they agree), `App_Entity`, `App_ActionDetail`, and the contract views of the packs `Identity_ObjectEntity`, `Group_ObjectEntity` and `App_ObjectEntity` (an extra column beyond the nine; `Mgg_ObjectEntity` itself keeps the nine). `tests\Test-Entity.ps1` and `tests\Test-LicenceMonitoring.ps1` prove that it is never NULL and that an unmapped row's label differs from an unknown row's.

### Which column a report filters or shows

A column that is empty where it has nothing to say is the data; a report that filters or charts on it shows a blank. Where a sibling label column has words, use that one:

| Empty column | Use | Words |
|---|---|---|
| `Entity`, `EntityGroup` (every view above) | `EntityLabel`, `EntityGroupLabel` | the words of the table above. `Mgg_ObjectEntity` keeps its nine contract columns: where `Entity` is empty use `Confidence` (`6 Unmapped`, `7 Unknown`); the pack views `Identity_ObjectEntity`, `Group_ObjectEntity`, `App_ObjectEntity` have `EntityLabel` and `EntityGroupLabel` |
| `Licence_DoNotDelete.CurrentEntity` | `EntityLabel`, `EntityGroupLabel` | `6 Unmapped`, `7 Unknown`, or the entity |
| `App_ActionDetail.Tier`, `App_Tier.Tier` (`None`) | `TierLabel` | `Not rated: ...` with the reason |
| `App_Owner.OwnerName`, `OwnerState` on the row with no owner | `OwnerLabel` (and `OwnerStatus`) | `No owner`, `Owners not collected`, `Object not found (owners not read)` |
| `Licence_Seat.ReclaimState`, `ReclaimDecision` | `ReclaimStateLabel`, `ReclaimDecisionLabel` | `Not a reclaim row` |
| `Licence_Seat.AccountState` (user not in the users feed) | `AccountStateLabel` | `User record not found` (as `Licence_Person.AccountState`) |
| `Licence_Product.Family` | `FamilyLabel` | `No family` |
| `Licence_Product.ProductName` | never empty; `ProductNameSource` says `Mapping` or `Part number` | |
| money columns (`YearlyValue`, `Currency`) empty for an unpriced licence | `Licence_Product.Priced` (Yes / No) | not relabelled: money is never shown as text |

Not changed: `Site_Inventory.OwnerName` is empty for a site whose report gives no owner (2 of 1287 in the demo); `DirectOwners` and `OwnerGroups` of the same view say who owns it. `Reason` columns that are optional notes (`App_Finding`, `Licence_Drift`) stay empty on purpose.

## Who is resolved how

### People (identity pack: `Identity_ObjectEntity`)

1. An exception (`ObjectType` `User`).
2. A **member**: the user attribute named by `UserEntityAttribute`, through `Setup_EntityMap` kind `UserAttribute`. If that gives nothing and `UserEntityByDomain` = 1, the domain of the mail address (the user principal name when there is no mail) through kind `Domain`.
3. A **guest** (`userType` Guest): the domain of the mail address only (kind `Domain`); the attribute is never read for a guest, and a guest with no mail address is Unknown.
4. Otherwise `6 Unmapped` when a value was found (the attribute value, else the domain), else `7 Unknown`.

The allowed values of `UserEntityAttribute` are the columns the users feed (`graph-users`) lands: `Department`, `CompanyName`, `JobTitle`, `OfficeLocation`, `City`, `Country`, `UsageLocation`, `EmployeeType`, `ExtensionAttribute1` to `ExtensionAttribute15`. Any other text is ignored and `Department` is used; `Identity_EntitySetting.UserEntityAttributeValid` is 0 then.

The console's Setup page can set `UserEntityAttribute` for you: it profiles the attribute columns, proposes at most ten, and when a person answers "the organisational unit" for one it writes this setting (and records who decided and when in `Setup_AttributeMeaning`). A customer `EntitySetting.csv` is the whole truth of the table and replaces what the console wrote when the file changes (`docs\console.md`, "Setup: proposals").

### Groups (groups pack: `Group_ObjectEntity`)

The first step that answers wins:

1. An exception (`ObjectType` `Group`, `ObjectKey` the group id).
2. The group's **own attribute**: only when `GroupEntityAttribute` is set to a column the groups feed lands (`Description`, `Visibility`, `Mail`, `MailNickname`); looked up in kind `GroupAttribute`. Default: the step is skipped.
3. The **members** (below).
4. The **name**: the longest `NamePrefix` that the display name or the mail alias starts with.
5. `6 Unmapped` when the own attribute had a value the map does not know, else `7 Unknown`.

With `NameWins` = 1 the name comes before the members.

#### How the members decide

Every member who votes counts for their own entity (the one `Identity_ObjectEntity` gives them, an exception included). The questions, with the setting that answers each and its default:

| Question | Setting | Default |
|---|---|---|
| Majority or plurality? | `MajorityMode` = `Majority` (the winner needs **more than** `MajorityMinShare` percent of what is counted) or `Plurality` (the highest count wins if it **reaches** `MajorityMinShare` percent) | `Majority` |
| How big a share? | `MajorityMinShare`, 0 to 100 | 50 for Majority, 0 for Plurality |
| Two entities with the same top count? | Never decided by the members: the next step is tried and `Detail` says `tie between X and Y` (and `and N more` for three or more) | not a setting |
| How many people before the rule applies? | `MajorityMinMembers`, people counted (not weight) | 3 |
| What does an owner count for? | `OwnerWeight`, a whole number; 0 = owners ignored. An owner who is also a member counts once, with this weight; an owner who is not a member counts too | 1 |
| Do guests vote? | `CountGuests` (a guest has the entity of their mail domain) | 0 |
| Do disabled accounts vote? | `CountDisabled` | 1 |
| Members of nested groups? | `CountNestedGroupMembers`: 1 = the users in every nested group below count too, with weight 1 | 0 (only direct user members) |
| Members with no usable entity? | They do not vote; how many there are is in `Detail`: `2 not counted`. A member the directory does not hold counts here too | not a setting |
| Name against members? | `NameWins` = 1: a `NamePrefix` match beats the members | 0 (the name only when the members give no answer) |

Boolean settings accept 1/0, true/false, yes/no, on/off.

`Detail` of a majority reads `Finance 7 of 10 counted (70%), 2 not counted`. When `OwnerWeight` is not 1 the numbers are weights, not heads. When the members did not decide but the name did, `Detail` says both: `name starts with fin-; members: only 2 counted, minimum 3`. People left out by a setting (guests, disabled accounts) are not in the "not counted" number: that number is a data problem, they are a choice.

### Applications (apps pack: `App_ObjectEntity`)

One row per application and per service principal **of this tenant** (`Origin` This tenant); other-tenant and Microsoft apps get none unless `AppEntityForOtherTenant` = 1. An application and its service principal share one set of owners. The first step that answers wins:

1. An exception (`ObjectType` `Application`, `ServicePrincipal` or `App`; `ObjectKey` the object id, or the application id). `1 Set explicitly`.
2. The **name**: the longest `AppNamePrefix` / `AppNameContains` value (and, with `AppEntityGroupPrefixes` = 1, `NamePrefix` values) that matches the display name. `5 By name`, Source `Name prefix` or `Name pattern`.
3. The **owners** (people only; service principal owners do not vote and are in the "not counted" number): their entity is the one `Identity_ObjectEntity` gives them (the apps pack carries its own copy of those rules, because a pack cannot read another pack's views, and reads the users feed). Exactly one counted owner: that entity, `3 Inherited` (the label the engine reserved for "takes the entity of something it belongs to": here the owner. It is the only unused label that fits; note that its number is lower than 4, although one owner is weaker evidence than a majority of several: read the Source, `Owners (sole owner)`), `AppEntitySoleOwner` = 0 judges it like any majority. Several: `4 By majority`, with the shared settings `MajorityMode`, `MajorityMinShare`, `CountGuests`, `CountDisabled` (default 1: a disabled owner still counts) and `AppEntityMinOwners` (default 2) instead of `MajorityMinMembers`.
4. `6 Unmapped` when owners with an entity were counted and no majority came out (Detail: `tie between X and Y`, `no majority: X 2 of 5 counted (40%)`, `only 1 owner(s) counted, minimum 2`). `7 Unknown` when it cannot be said, the Source telling why: `Owners not collected` (the owner visit has not read the object), `No owner` (read, none), `No owner with an entity` (owners, none with an entity that counts), `Entity dimension not installed` (no directory user has landed at all, so no owner can be resolved).

| Setting | Default | Allowed |
|---|---|---|
| `AppEntityForOtherTenant` | 0 | boolean |
| `AppEntityMinOwners` | 2 | a whole number |
| `AppEntitySoleOwner` | 1 | boolean |
| `AppEntityGroupPrefixes` | 0 | boolean |

`App_Entity` (one row per app, `EntityLabel`, `EntityGroupLabel`) and `App_ActionDetail` (Entity, EntityGroup, EntityLabel, EntityConfidence, and at the end EntityGroupLabel, on every finding) are the views for reports. `App_ObjectEntity` is a kept table.

## Every setting

All in `Setup_EntitySetting (Name, Value)`. Example: `reports\engine\setup-tables\EntitySetting.example.csv`. Names are not case sensitive.

| Name | Default | Allowed |
|---|---|---|
| `UserEntityAttribute` | `Department` | a column listed above |
| `UserEntityByDomain` | 0 | boolean |
| `GroupEntityAttribute` | empty (skip) | `Description`, `Visibility`, `Mail`, `MailNickname` |
| `MajorityMode` | `Majority` | `Majority`, `Plurality` |
| `MajorityMinShare` | 50 (Majority), 0 (Plurality) | a number 0 to 100 |
| `MajorityMinMembers` | 3 | a whole number |
| `OwnerWeight` | 1 | a whole number, 0 = ignore owners |
| `CountGuests` | 0 | boolean |
| `CountDisabled` | 1 | boolean |
| `CountNestedGroupMembers` | 0 | boolean |
| `NameWins` | 0 | boolean |

The settings as the packs read them are the views `Identity_EntitySetting` and `Group_EntitySetting` (one row each, with `...Valid` flags that say when a value was not understood).

## Worked examples

Setup: `Finance`, `Sales` and `Research` are entities; the map says `UserAttribute, Finance, Finance`, `UserAttribute, Sales, Sales`, `Domain, fabrikam.com, Fabrikam Partners`, `NamePrefix, FIN-, Finance`.

- **Ann**, Department `Finance`: `Finance`, `2 Own attribute`, Detail `Department = Finance`.
- **Bo**, Department `Basket Weaving`: no entity, `6 Unmapped`, Detail `Basket Weaving`. Add `UserAttribute, Basket Weaving, Operations` to the map and Bo is resolved at the next read.
- **Cy**, no department: no entity, `7 Unknown`. The directory is to be fixed, or an exception written.
- **Jo**, a guest `jo@fabrikam.com`: `Fabrikam Partners`, `2 Own attribute`, Source `Mail domain`, whatever Jo's Department says.
- **Group "Sales Team"**, 12 members: 7 Finance, 3 Sales, 2 with no department. Majority: `Finance 7 of 10 counted (70%), 2 not counted`, `4 By majority`.
- **Group "Project X"**, 3 Finance and 3 Sales: a tie. `7 Unknown`, Detail `tie between Finance and Sales`. Write an exception, or set `OwnerWeight` so that the owner (a Finance person) breaks it: with weight 1 and the owner outside the members, Finance is 4 of 7.
- **Group "FIN-Budget"**, 2 members: below `MajorityMinMembers`. The name decides: `Finance`, `5 By name`, Detail `name starts with fin-; members: only 2 counted, minimum 3`.
- **Group "SALES-Team"**, 4 Finance members: Finance by majority; with `NameWins` = 1 it is Sales by name.

## Speed

`Group_ObjectEntity` reads every user, every membership and every owner once. It is a plain view (not kept). Measured with `tests\Bench-Entity.ps1` on an invented store of 20,000 groups, 300,000 memberships and 60,000 users:

| What | Seconds |
|---|---|
| `Group_ObjectEntity` as a plain view, default settings (read of all 20,000 groups; a lookup of one group costs the same) | 4.3 to 5.0 |
| the same with `CountNestedGroupMembers` = 1 (3 % of the memberships are nested groups) | 10.9 to 11.6 |
| `Identity_ObjectEntity` as a plain view, 60,000 users | 0.2 |
| rebuild of the kept table of groups (default / nested) | 9.8 / 16.8 (in the run of the runner, after the feeds) |
| rebuild of the kept table of identity | 5.0 |
| read of `Group_ObjectEntity`, `Identity_ObjectEntity` or `Mgg_ObjectEntity` (kept tables), by count, group-by or one key | 0.0 to 0.1 |

Because a plain read took 5 to 12 seconds and a dashboard asks for it many times, **both views are kept tables** (`reports\groups\kept.txt`, `reports\identity\kept.txt`, indexed on `ObjectKey` and `Entity`): rebuilt by the runner after the feeds, and by `Install-MggReport.ps1 -Report <pack> -RefreshKept`. They go stale when a feed of the pack or one of the four `Setup_Entity*` tables is loaded from its file; a change made inside the store (rows written by hand) needs `-RefreshKept`. Times are from a loaded shared machine; treat them as an order of magnitude.

## Not built yet

These are decided to be needed and are **not** part of the engine yet:

- **Stability over time.** The entity of an object does not yet wait: it follows the data of the last load. Wanted: no flip on a one-day wobble, a change only after N consecutive loads, and every change recorded.
- **Locking an auto-assigned entity.** Today an exception is the only way to pin an answer; there is no "keep what the rules said on this date".
- **Other packs.** (Applications are done: see above.) Sites, rooms, mailboxes and Teams do not offer `<Prefix>_ObjectEntity` yet (the contract is ready: a pack adds a view with the nine columns). `3 Inherited` is reserved for them.
- **Access alignment.** Comparing the entity of an object with the entities of the people who can reach it.
- **Row-level security.** Entity as a filter on who may see which row of a report.
