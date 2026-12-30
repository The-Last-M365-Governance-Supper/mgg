# Report pack: licences

A specification you can implement as views on the landing tables. Field sources are in [data-mapping.md](data-mapping.md); the techniques are in [patterns.md](patterns.md). Splitting the report by department, company or any other organisational unit is a dimension: see [docs\dimension-rules.md](../dimension-rules.md).

## Questions the report answers

1. How many units of each licence does the tenant hold, how many are used, how many are left?
2. Who holds each licence?
3. How was each licence assigned: directly or through a group, and which group?
4. Which assignments have an error?
5. Which assigned licences are on accounts that are disabled?
6. Which users hold the same licence through several paths?
7. Which direct assignments exist where your policy wants group-based licensing?

## Inputs

| Table | Used for |
|---|---|
| `Entra_License_Current` | The licences the tenant owns, units bought and used. |
| `Entra_UserLicense_Current` | One row per user, licence and assignment path. |
| `Entra_User_Current` | The user's account state, UPN, department and so on. |
| `Entra_Group_Current`, `Entra_GroupMember_Current` | Names of licensing groups, group size. |
| Group assigned licences (not collected yet) | Which licences a group grants and which plans it disables. Add `assignedLicenses` to the `$select` of the groups feed. |

## Pages

| Page | Content |
|---|---|
| Pool | One row per licence: bought, used, available, status. |
| Holders | One row per user and licence, with the assignment path. |
| Errors | Assignments with a state or error to fix. |
| Governance | Direct assignments, duplicates, disabled accounts. |
| Groups | One row per licensing group: licences, member count. |
| Data dates | Source dates ([patterns.md](patterns.md), section 5). |

## Computed columns

### Pool

From `Entra_License_Current`:

| Column | Rule |
|---|---|
| `LicenceCode` | `SkuPartNumber` |
| `Enabled` | `json_extract(PrepaidUnits, '$.enabled')` |
| `Suspended`, `Warning`, `LockedOut` | the other keys of `PrepaidUnits` |
| `Consumed` | `ConsumedUnits` |
| `Available` | `Enabled - Consumed` |

`Available` is the only pool figure this guide defines. A "purchased total" that adds suspended and warning units, a utilisation percentage, or a warning threshold are choices; if you add them, name them and write the definition ([patterns.md](patterns.md), section 4). Check on your tenant whether `ConsumedUnits` includes units on suspended subscriptions before you put `Enabled + Suspended + Warning` in a denominator. A negative `Available` is a real state (more used than paid) and must show as negative.

Filter `AppliesTo = 'User'` for per-user licences; company-level SKUs are not assigned to users. Friendly names are not in the API: keep a setup table `Licence_Name(SkuPartNumber, Name)` and fall back to the part number, or to the `SkuId` text when the SKU is not in the pool list.

Pool history needs your own daily copy. The engine prunes old loads after `runner.keepDays`; the `_Current` view only shows the newest. Write one row per licence per day into a table of yours if you need a trend. For a weekly trend use the last date of each week. State the week start you use.

### Holder rows

Join `Entra_UserLicense_Current` to `Entra_License_Current` on `SkuId`, and to `Entra_User_Current` on `UserId`, all lower-cased. Use left joins from the assignment so a user or SKU that is missing from the directory stays visible; show the SKU as its GUID text when the code is unknown.

| Column | Rule |
|---|---|
| `AssignmentPath` | `Direct` when `AssignedByGroup` is NULL, empty or the all-zero GUID; otherwise `Group` |
| `AssigningGroup` | `Entra_Group.DisplayName` where `Id = AssignedByGroup`; the id text if the group is not found |
| `State`, `Error` | as collected; `Error` of `None` or empty is "no error" |
| `AccountEnabled` | `Entra_User.AccountEnabled` |

Rows built from `assignedLicenses` (when the user had no assignment states) have `State`, `Error` and `AssignedByGroup` NULL. Their path is unknown: the collector cannot tell direct from group there. Show them as `Unknown path`, not as `Direct`, or you create phantom direct assignments. Count `State IS NULL` rows on the data-dates page.

### Counting licensed users

"Licensed" needs a definition: any licence, a paid one, one from a counted list. The usual approach is a setup list `Licence_Counted(SkuPartNumber)` and:

```sql
SELECT count(DISTINCT lower(ul.UserId))
FROM Entra_UserLicense_Current ul
JOIN Entra_License_Current l ON lower(l.SkuId) = lower(ul.SkuId)
JOIN Licence_Counted c ON c.SkuPartNumber = l.SkuPartNumber
WHERE ul.State IN ('Active', 'ActiveWithError') OR ul.State IS NULL;   -- your choice, write it down
```

Decide which states count: an assignment in error may or may not hold a seat. If the counted list is empty, report "definition missing", not 0 and not everyone. Count users, not rows: one user with the same licence through two paths is one licensed user.

### Free, trial and self-service licences

Many tenants hold licences that should not appear in cost or governance counts (free, trial, self-service sign-up, deprecated). Put them in a setup table with the match kind: exact code, prefix, or suffix. Compare exact codes by equality; for prefix and suffix use `LIKE` with the underscore escaped ([patterns.md](patterns.md), section 6). The list is data you review, not a condition in a view.

### Assignment errors

Rows where `Error` is not NULL, not empty and not `None`, or `State` is `Error` or `ActiveWithError`. Columns: user, licence, state, error, assigning group, direct or group, last updated. Error values include count, dependency, mutual-exclusion, usage-location and uniqueness violations. The usual first fix for a usage-location error is setting `Entra_User.UsageLocation`.

### Direct assignments

Direct rows are holder rows with `AssignmentPath = 'Direct'`, restricted to the licences your policy covers (setup list). They are the "licence outside a group" finding. Group membership is not the same as a licence: the licence arrives through the group assignment, so check `AssignedByGroup`, not membership.

### Duplicates and disabled accounts

- Same licence through several paths: `count(*) > 1` per user and `SkuId`. Show the paths (`Direct`, group names). Direct plus group is the normal state during a migration to group-based licensing.
- Seat held by a disabled account: `AccountEnabled = 0` and a counted licence. Decide whether to exclude shared and resource mailboxes, which are often disabled by design and may hold a licence on purpose.

### Licensing groups

Needs the group's `assignedLicenses` (not collected yet). With it:

| Column | Rule |
|---|---|
| `GroupName` | `DisplayName` |
| `MembershipType` | `Dynamic` when `GroupTypes` contains `DynamicMembership`, otherwise `Assigned` |
| `Licences` | codes of the licences the group assigns, from the group's list, joined to `Entra_License` on `SkuId` |
| `DisabledPlans` | plan ids the group turns off |
| `MemberCount` | direct members from `Entra_GroupMember_Current`; state that nested groups are not counted, or expand them ([patterns.md](patterns.md), section 2) |

Check Microsoft's current documentation on whether members of a nested group receive a group-assigned licence before you count nested members as licensed.

### Monitoring group-based licensing

Per licence, with the rule "given only through groups, members equal consumed; any gap is the finding": count distinct people, not rows. A person holds a unit when one of their assignments of the licence uses one (state `Error` uses none; `ActiveWithError` does). Split the holders by route in an order that does not overlap: direct and group, direct only, through a listed licensing group, through a group that is not on the list. Their sum is *explained*; consumed minus explained is *unexplained*, signed and shown. Beside it: members of the licensing groups that hold no unit by any route (split into failed assignments and no assignment yet) and holders who are not members now. When the pool is empty Entra ID removes no licence from anyone: holders keep theirs, new members get none and their assignment is in error.

`Members` of a group means direct members that are users (enabled and disabled, members and guests). Nested groups are not licensed through the outer group and the collector does not land their members; count devices, service principals and nested groups in their own columns. Utilisation is `consumed / purchased` rounded down, never up to 100. Growth is the least-squares slope of consumed units over the loads in a window; say how many loads and how many days it rests on, and give no projection below a minimum of each. Run-out after reclaim uses only the seats that are certain to be freed. Names of products are a mapping you keep: the licence call has none. Views: `Licence_Reconcile`, `Licence_Projection`, `Licence_GroupHistory`, `Licence_Product`, `Licence_ActionEntity` (`docs\grafana-licences.md`).

### Status and verdict

Four views say in words what to look at first, so that every front end shows the same sentence. A front end shows `Sentence` as it is, maps `State` to its own colour and never recomputes a sentence or a state. The shape is described in `docs\reports.md`, "Status and verdict views".

State keywords (a closed set): `good`, `warn`, `crit`, `neutral`.

`Licence_Verdict`: `Pack`, `Verdict`, `Sentence`, `State`, `Ord`, and the figures the sentence is made from (`Product`, `RunOutDate`, `WeeksToRunOut`, `UnitsToBuy3M`, `Cost3M`, `Currency`, `CertainSeats`, `DaysGainedByReclaim` for `runway`; `MembersWithoutLicence`, `LicensedNotMember`, `Unexplained`, `LicencesWithRemainder` for `group-licensing`).

- `runway`: a pool that is full now (utilisation at or above `RunwayFullPercent`, default 100) is the most urgent case whatever its dates, so full pools lead: "Contoso Compliance add-on is full now: 50 of 50 units consumed, and groups ask for 63." (the demand clause only when groups ask for more than is purchased); several: "2 licences are full now: A and B." (the three most over-demanded, then "and 2 more"). Then, when a pool that is not full has a run-out date, a second sentence: "Next: Microsoft Teams Phone Standard runs out Wednesday 6 January 2027, 1.9 weeks away at the current growth. To last three more months: buy 54 units (4,752 EUR). No certain seat to take back on this licence." Without a full pool the verdict is that sentence with "runs out first:". The earliest `RunOutDate` decides (the product first in alphabetical order when several share it). State `crit` when a pool is full, else that licence's `RunwayStateKey`. "Three more months" is the 3M horizon of `UnitsToBuy3M` and `Cost3M` (13 weeks). With nothing full and no run-out date: "No licence has a run-out date. The per-licence list says why." (`neutral`). Figures: the licence named after "runs out" and `FullLicences` (how many are full now).
- `group-licensing`: "No mismatch found between group membership and licences." (`good`) when nothing is missing, nothing is held without membership and no licence has an unexplained remainder (direct-only holders are not part of this check, so it does not say "equals"); otherwise `warn`: "Group membership and licences do not match: 3 group memberships without the licence the group gives, 2 licences held through a group the holder is not in, 5 units unexplained." The first two numbers are pairs of a person and a licence, summed per licence, so a person who lacks two licences counts twice; distinct people would need the member rows of every licence (the heavy part of `Licence_Reconcile`), so they are not offered. A plus and a minus remainder do not cancel into "all fine": when the sum is 0 but some licence has a remainder, the last clause reads "2 licences have an unexplained remainder that cancels out in total".

`Licence_Status`: one row per topic, once each, nineteen topics: `briefing` (1), `overview` (2), `actions` (3), `unused` (4), `runway` (5), `subscriptions` (6), `unexplained` (7), `assignment-errors` (8), `reclaim` (9), `overlap` (10), `seats-without-entity` (11), `guests-free-trial` (12), `direct-or-group` (13), `baseline` (14), `changes` (15), `do-not-delete` (16), `rules-and-settings` (17), `data-age` (18), `people` (19). The topics added last: `subscriptions` ("2 subscriptions suspended or ended" `crit`, else "1 subscription is in a grace period" `warn`, else "1 trial ends within 90 days" `warn`, else "3 subscriptions have their next lifecycle date within 90 days" or "No subscription has a lifecycle date within 90 days" `neutral`; "Subscription dates not collected" `neutral` until the feed has loaded), `assignment-errors` ("1 assignment error on 1 person", the rows and distinct people of `Licence_AssignmentError`), `overlap` ("1 person holds two licences of one family, 5 EUR per year", from `Licence_FamilyOverlap`), `guests-free-trial` ("1 guest seat, 3 trial seats": seats of guests; seats of licences with a trial subscription or the class Trial; the column `TrialSeats`), `direct-or-group` ("9 of 12 seats assigned directly (75.0%)", seats with `HasDirectPath`), `baseline` ("7 people are missing a licence their baseline expects", "Nobody is missing a baseline licence", "No baseline is set"; distinct people with a Missing row of `Licence_Drift`; `Figure` is that count, the column `ExtraPaidPeople` the people who hold a paid licence the baseline does not expect, Free and Trial classes left out via `IsNoise`), `changes` ("2 seat changes since the previous load", the rows of `Licence_UserChange`; "Seat changes need two loads" without a figure before the second load). `briefing` counts the states of all the other topics (never itself): "1 topic needs action today, 2 to watch" (`crit` counts as action, `warn` as watch; neutral and good rows do not count); its state is the worst of them, `Figure` the number needing action; "Nothing needs action" when there is none. `overview` is "3,655 of 6,183 units consumed (59.1%)" over the licences of the pool (`Licence_Pool`) with fewer purchased units than the setting `UnlimitedUnits` (default 1,000,000); free offers with a nominal million units are left out of both numbers and the sentence says so ("...; 1 free offer with unlimited units not counted"; the column `UnlimitedLicences` holds the count). The percent is rounded down, `neutral`. `rules-and-settings` is "22 of 24 rules on, 1 setting changed from default" (`Licence_Setting` and `Licence_TextSetting` both carry `Source`, so a changed value can be told from a default), neutral, `Figure` the rules on. `data-age` repeats `Licence_PackStatus`: "1 of 5 sources not fresh" or "All 5 sources fresh". There is no `indicators` topic: the licences pack has no notion of inputs collected or not (nothing like `App_Coverage` of the apps pack) and none is invented. Columns `Pack`, `Topic`, `Title`, `Sentence`, `State`, `Figure`, `Unit`, `Ord`, and `Note` (runway: "red inside 4 weeks or full, amber inside 13", numbers from the settings), `UnmappedSeats`, `UnknownSeats` (seats without an entity, split), `NeedDecision` (do-not-delete entries whose `Signal` is not `OK`), `RemainderLicences` (unexplained), `UnlimitedLicences` (overview), `SettingsChanged` (rules-and-settings). `unused` and `reclaim` are money: with more than one currency the sentence lists one amount per currency and `Figure` is NULL; `reclaim` counts the certain saving only, never the check-first value. Money that leaves seats out says so: "500 EUR certain per year; 1 seat without a price not counted" and "73,144 EUR unused per year; 12 units without a price not counted" (the column `NotPriced` holds the count; free and trial licences need no price and are not counted, nor are licences with `UnlimitedUnits` or more purchased). The runway topic says "2 pools full now" first (`Figure` = pools full, `RunwayWeeks` = the weeks of the earliest run-out of the others).

`Licence_PackStatus`: one row: `OldestCompleteUtc`, `OldestFeed`, `NewestCompleteUtc` (the END of the newest complete load of each feed: `Mgg_PackFreshness` only has the start, so the end comes from `Feed_Freshness`), `FeedCount`, `FeedsNotFresh`, `FeedsNeverCompleted` (feeds with no complete load at all, named in the sentence: "1 source never loaded: exo-mailboxes. Oldest loaded source: graph-licenses, 2026-12-01 10:05 UTC. 2 of 5 sources are not fresh."), `DataAsOfSentence` ("Oldest source: graph-licenses, 2026-12-01 10:05 UTC. 1 of 5 sources is not fresh."), `Currencies` (the currencies of the usable price rows), `MoneyNote` ("Money in EUR at price table prices"; without a usable price it says that no prices are loaded), `PriceRowsNoCurrency` and `PriceRowsNote` (a price row with no currency is not used: the licence counts as not priced, and the note says how many rows were left out, "2 price rows without a currency left out, not used"; empty text at 0). `Licence_PriceRow` has one row per licence with a usable price and is empty while there is none (pages point their price-list need at it). `CountedInPool` (1 or 0, before `Class`) in `Licence_PoolHistory`, `Licence_PoolChange` (last column) and `Licence_Cost` is 0 for a licence with `UnlimitedUnits` purchased units or more (`Licence_PoolRule`), the rule of the overview sentence. `Licence_Projection` and the not-priced figure of `Licence_Status` read `UnlimitedUnits` from `Licence_PoolRule` too (one place for the rule). `Licence_PoolChangeCounted` and `Licence_PoolHistoryCounted` are the rows of `Licence_PoolChange` and `Licence_PoolHistory` with `CountedInPool = 1`, the same columns in the same order, so that a page chart of the counted pools needs no condition of its own.

`Licence_Projection` has four more columns, at the end: `RunwayStateKey` (the keyword) and `RunwayState` (the word `Critical`, `Watch`, `No date`, `Healthy`; NULL when the licence has no purchased units), `RunwaySentence` (the per-licence sentence: the same template as the verdict, "{product} runs out: ..."; "No run-out date for this licence. {ProjectionState}: {StateDetail}." without a date) and `Cost3MText` ("1,234 EUR", "no price", or NULL). Two more columns follow them: `DemandUnits` (`Licence_Demand.Demand`) and `IsFull` (1 at or above `RunwayFullPercent`). A full pool's `RunwaySentence` is "{p} is full now: {consumed} of {purchased} units consumed[, and groups ask for {demand}].", followed by the buy and reclaim part when the 3M figures exist; it never repeats the projection's own state text, which can say that the pool lasts for years.

The rule for the licence state: `Critical` when `UtilisationPercent` is at or above `RunwayFullPercent` or `WeeksToRunOut` is under `RunwayCriticalWeeks`; else `Watch` when under `RunwayWatchWeeks`; else `No date` when there is no run-out date; else `Healthy`.

Settings (`Licence_Setting`, `setup-tables\LicenceSetting.csv`): `RunwayCriticalWeeks` 4, `RunwayWatchWeeks` 13, `RunwayFullPercent` 100, `ActionsUrgentPriority` 1 (open actions with this priority or a smaller number are the urgent ones).

`Licence_WhatIf`: for a front end that cannot recalculate per ticked account. One row per `EntityLabel`, `ProductName`, `DecisionClass` and `Currency`, with `Accounts` (distinct people), `Seats` and `YearlyCost`. `DecisionClass` is the person's most certain decision over all their reclaim rows (`1 Certain`, `2 Check first`, `3 Attention`, `Kept`, `Tidy-up`) or `No reclaim signal`. "Before" is the sum over all classes, "removed" the sum over the class chosen. Never add the classes of different decision kinds as one saving: only `1 Certain` is a saving, and the class is the person's, repeated on each of their seats.

### Subscriptions: what is bought and when it moves on

The feed `graph-subscriptions` (Microsoft Graph v1.0, `GET /directory/subscriptions`, resource companySubscription; built and tested offline, not yet run against a tenant) lands every property: id, commerceSubscriptionId, createdDateTime, isTrial, nextLifecycleDateTime, ownerId, ownerTenantId, ownerType, serviceStatus, skuId, skuPartNumber, status (Enabled, Deleted, Suspended, Warning, LockedOut) and totalLicenses. Microsoft's pages: https://learn.microsoft.com/en-us/graph/api/directory-list-subscriptions?view=graph-rest-1.0 and https://learn.microsoft.com/en-us/graph/api/resources/companysubscription?view=graph-rest-1.0 (checked 24 December 2026). The least privileged read permission is `Organization.Read.All` (application and delegated); `Directory.Read.All` also works. The licence collectors ask for `LicenseAssignment.Read.All` or `Directory.Read.All`: an app that holds `Directory.Read.All` is enough, one that holds only `LicenseAssignment.Read.All` needs `Organization.Read.All` added. v1.0 has the endpoint; no beta is needed.

`nextLifecycleDateTime` is the date the subscription moves to the next state given by `status` if it is not renewed: a renewal or an end, the data does not say which. So the views say "next lifecycle date", and "Ended" only for status Deleted or a date that has passed.

`Licence_Subscription`: one row per subscription: `SubscriptionId`, `CommerceSubscriptionId`, `SkuId`, `SkuPartNumber`, `ProductName`, `Status`, `IsTrial`, `Units`, `StartDate`, `NextLifecycleDate`, `DataAsOf` (the day the feed's newest complete load ended: the days are counted to it, and shown with it), `DaysToNextLifecycle`, `LifecycleStateKey` and `LifecycleState`: the state comes from what Microsoft says about the subscription, the date is information. `Deleted` is `crit` "Ended" while its end (the resource has only `nextLifecycleDateTime` for it) lies within `SubscriptionEndedDays` (default 30) before the data, older or with no date `neutral` "Ended earlier", `Suspended` `crit` "Suspended", `LockedOut` `crit` "Locked out", `Warning` (Microsoft's grace state) `warn` "In grace period"; an Enabled subscription with a passed date is `crit` "Ended"; an Enabled TRIAL with a next lifecycle date inside the watch days is `warn` "Trial ends within 90 days"; any other Enabled subscription is `neutral` whatever the date (it renews by itself): "Next step within 30 days", "Next step within 90 days", "Later", "No date" (the days are the settings `SubscriptionCriticalDays` 30 and `SubscriptionWatchDays` 90). A status value that is not one of the five is `neutral` with the raw value as the word, `LifecycleSentence`, `PoolEnabledUnits`, `UnitsOfSku` (units of all Enabled subscriptions of the licence) and `UnitsDifference` (units of the subscriptions minus the pool's purchased units: a licence that does not add up shows the difference on every row, nothing is hidden), `YearlyPrice`, `Currency` and `YearlyValue` (units times the price; NULL without a price).

`Licence_SubscriptionMonth`: per product and month, for the 12 months from the month of the data, zeros included: `ProductName`, `SkuPartNumber`, `Month` (`2026-12`), `MonthStart`, `UnitsEnding`, `Subscriptions`, `YearlyValueEnding`, `Currency`. Deleted subscriptions, subscriptions with no date and passed dates are in no month.

### Available, suspended and grace-period units

`Licence_Pool.EnabledUnits` is `prepaidUnits.enabled` of the subscribed licence and `ConsumedUnits` is `consumedUnits`; `AvailableUnits` = enabled - consumed. Microsoft reports units in state suspended, warning (grace period) and locked out as separate counts, not inside `enabled`, so suspended units are already outside `EnabledUnits` and `AvailableUnits`, and utilisation, runway and units-to-buy are computed on enabled units only. They are shown beside it (`SuspendedUnits`, `WarningUnits`, `LockedOutUnits`). `UsableUnits` (enabled - consumed, never below 0) and `UnitsNote` ("3 units are suspended and cannot be assigned; 2 are in a grace period", NULL when there are none) are the last two columns.

### Licence class on the per-licence views

`Class` (the same value as `Licence_Product.Class`: `Free`, `Paid`, a class of your `LicenceClass.csv`, or `Unknown`) is the last column of `Licence_Projection`, `Licence_Demand`, `Licence_UserChange`, `Licence_PoolHistory`, `Licence_Cost`, `Licence_ReclaimCost` and `Licence_Reconcile`, each of which also has `SkuId` and `ProductName`, so a licence class filter reaches every page.

### Drift and free licences

`Licence_Drift` has two more columns at the end: `ProductClass` (the licence's class) and `IsNoise` (1 for class Free or Trial). No row is removed from the view; the drift rule of `Licence_ActionAll` leaves the noise out unless the setting `DriftIncludeFree` is 1 (default 0).

### Entity labels

A report slices by entity on `EntityLabel` and by group on `EntityGroupLabel` (last column of `Licence_Seat`, `Licence_Person`, `Licence_ActionEntity`, `Licence_DoNotDelete`): the entity group, else `(no group)`, else the same words as `EntityLabel` (`6 Unmapped`, `7 Unknown`, `Tenant-wide`). Never empty, and unmapped stays apart from unknown (`docs\entity-dimension.md`, "Words for no entity"). `Licence_DoNotDelete.CurrentEntity` is empty for an unknown account: show `EntityLabel`. `Licence_Seat` also has `ReclaimStateLabel`, `ReclaimDecisionLabel` and `AccountStateLabel`, `Licence_Product` `FamilyLabel`, never empty (the table "Which column a report filters or shows" in the same document lists every case).

## Setup data

| Data | Purpose |
|---|---|
| Counted licence codes | The definition of licensed. |
| Excluded licence codes (exact, prefix, suffix) | Free, trial and self-service. |
| Licence friendly names | Display names (`Setup_LicenceProduct`). The feed lands none, so without a row the part number is shown (`ProductNameSource` `Part number`). A starter file for the common Microsoft 365 licences is `reports\licences\setup-tables\LicenceProduct.example.csv`; Microsoft renames products, so the file is the operator's to maintain (`docs\setup-tables.md`). In the action list a licence is named `Product name (PART_NUMBER)` when the two differ. |
| Policy licence list | Licences that should be group-assigned. |
| States that count | `Active` only, or also `ActiveWithError`. |

## Known traps

- `Entra_License.Id` is not the SKU id. Join on `SkuId`.
- `LIKE '%CODE%'` on codes with an underscore matches unintended codes, and a substring of a joined list matches longer names. Use equality ([patterns.md](patterns.md), section 6).
- A user with no licence has no row in `Entra_UserLicense`. "Users without a licence" is a left join from `Entra_User`, and it needs `Entra_User` to be as fresh as the assignments.
- `DisabledPlans` is a text of plan ids joined with `;`; split it before you compare.
- Guests can hold licences; decide whether they are in the counts.
- Two reports that count licences from different tables (assignment rows versus a per-user text) disagree on the states that count. Use one definition.
- `ConsumedUnits` comes from the pool call and the assignments from the user call; they are loaded at different moments and can differ by the changes in between. Show both dates.
