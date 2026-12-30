# Report pack: is the Copilot licence used?

MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft's usage report, and what an unused seat costs. It does not measure people.

A specification of the views in `reports\copilot\views.sql` and of how to read them. Status: built, not yet run against a tenant (the three feeds are preview, [status.md](../status.md)). The pack stands alone: it reads no view of another pack. It needs the licence feeds `graph-licenses`, `graph-user-licenses` and `graph-users` (the same feeds the licences pack reads), the entity dimension (`Mgg_ObjectEntity`, [../entity-dimension.md](../entity-dimension.md)) and three setup files it shares with the licences pack: `LicenceProduct.csv` (names), `LicencePrice.csv` (prices) and `DoNotDelete.csv`. A seat, a price in force and the do-not-delete list are defined as the licences pack defines them: the pack carries a copy of each definition (`Copilot_Seat`, `Copilot_Price`, `Copilot_Protect`) and `tests\Test-CopilotPack.ps1` checks on a store that has both packs that the copies agree with `Licence_Seat`, `Licence_Price` and `Licence_Protect`. The licences pack's own text setting `ProtectNamePatterns` is not read.

## Questions the report answers

1. How many Copilot seats are there, and for how many does Microsoft's usage report show a use recently?
2. How many seats have never been used, and what do the seats without recent use cost per year?
3. Which seats should somebody ask about before they are taken back? (Always "check first", never "certain".)
4. Which entities hold the seats, and how do they compare? (Never a breakdown that would name one person.)
5. Does Microsoft's own per-app count agree with what the seats show?
6. How old is the report the answers rest on?

## Inputs

| Table or view | Used for |
|---|---|
| `Report_CopilotUsageUserDetail_Current` | One row per Copilot licence holder: the last activity date overall and per app. The prompt counts and active-day counts are in it and no view reads them. |
| `Report_CopilotUserCountSummary_Current`, `Report_CopilotUserCountTrend_Current` | Microsoft's own counts per app and per day. |
| `Entra_UserLicense_Current`, `Entra_License_Current`, `Entra_User_Current`, `Mgg_ObjectEntity` | The holders of each licence, the licences, the people, the entity of each person. |
| `Setup_LicenceProduct`, `Setup_LicencePrice`, `Setup_DoNotDelete` | Product names, prices, the do-not-delete list. |
| `Setup_CopilotSetting`, `Setup_CopilotRule` | The settings and the rules of the findings (below). |

## States: the words describe the seat, not the person

Every state is measured against the report's own **refresh date** (`AsOfDate`), never against today.

| State | Means |
|---|---|
| `Used` | The last recorded use is at most `UnusedDays` (30) days before the refresh date. |
| `No recent use` | The last recorded use is older than that. |
| `Never used` | The report has the seat's holder and gives no date: no use in the report's period (`ReportPeriod`, 180 days by default). A use before the period is not in the report. |
| `Not known` | The holder has a seat but no row in the report, or no report was collected, or the tenant conceals names in its reports so no row can be matched. `StateReason` says which. |

A report row with no seat in the licence data ("in the report, no seat found": the licence data is older or newer than the report, or the licence is not matched by the pattern) is never dropped: `Copilot_NoSeat` lists it and `Copilot_Totals.InReportNoSeat` counts it. It is not counted as a seat. Nobody is called inactive, idle or dormant anywhere: those words are not used for a person, and a test scans the pack for them.

## Why the refresh date

Microsoft's usage reports are days behind: the report says on which day its figures are as of (`Report Refresh Date`). A last activity two days before the refresh date is two days before it, whatever day it is when somebody looks. Comparing with today would turn "used 3 days before the report" into "used 17 days ago" on a report collected two weeks late, and mark seats unused because of the delay. `DaysSinceUse` is the refresh date minus the last activity date; `Copilot_Status` has a topic `data-age` that says how many days passed between the report's date and its collection, and no view uses the current date.

## Why no counts per person

Prompt counts and active days per person measure people, and the first sentence of this page says the pack does not. They are landed (the founding rule is to land what Microsoft gives) and no view reads them. A person has a state, a date and the apps with a recorded use, each with its own date. The breakdown by entity shows nothing below `SmallGroupFloor` seats (5): the states of a group of two would name them, so the figures read "group too small to show". `tests\Test-CopilotPack.ps1` checks that no view column is named like a count of use and that no person-level view has a number other than the days since the last use, the price, a sort key, a flag or a priority. The last sign-in date is not used anywhere in the pack.

## Views

| View | One row per | Notes |
|---|---|---|
| `Copilot_Seat` | seat (person and Copilot product) | Person, department, entity (from the entity dimension), product, price per year and currency, `AsOfDate`, `ReportPeriod`, `LastUse`, `DaysSinceUse`, `State`, `StateReason`, the last date of each app (`TeamsLastUse`, `WordLastUse`, ...), `AppsUsed` (which apps, as text), `Protected` (on the licences pack's do-not-delete list, scope Licence or both). |
| `Copilot_NoSeat` | report row with no seat | "In the report, no seat found". |
| `Copilot_Totals` | the tenant | Seats in each state, `InReportNoSeat`, `SeatsNoPrice`, the report date, the settings. |
| `Copilot_TotalsByCurrency` | currency | The yearly value of the seats in each state, one figure per state; `UnusedValue` = no recent use + never used. Never added across currencies. |
| `Copilot_ByEntity`, `Copilot_ByEntityValue` | entity (and currency) | States and money per entity; empty and "group too small to show" under the floor. |
| `Copilot_ByApp` | app | Seats with a recorded use beside Microsoft's own active-user count, whether they differ and by how much. Microsoft counts every user it knows; a difference is information about two counting methods, not a finding (the topic `by-app` is neutral). The two can differ because the seats' recorded uses are counted over the licence data's holders and Microsoft counts its own licensed population, because the report periods may differ, and because Microsoft counts an active user of an app over the period while a seat shows the last date only. |
| `Copilot_Trend` | day | Microsoft's enabled and active users, as Microsoft counts them. |
| `Copilot_Status`, `Copilot_Verdict` | topic; the store | The sentences and states, in the same words on every front end. See below. |
| `Copilot_Rule`, `Copilot_ActionAll`, `Copilot_Action` | rule; finding | The findings loop of [reports.md](../reports.md). `Copilot_ActionAll` has every finding with its rule's `Mode` (an eight-column contract plus extras); `Copilot_Action` is the thin view over it that leaves out the rules in observe mode. The pack offers no `Copilot_ActionUnknown`: a seat the report has no row for is state "Not known", shown, not a finding. |
| `Copilot_Setting`, `Copilot_Product`, `Copilot_Price`, `Copilot_Protect`, `Copilot_Report`, `Copilot_AsOf`, `Copilot_UseAsOf`, `Copilot_Figures` | | Settings, the licences that count as seats, the price in force (a price row with no currency is not used, the licence counts as not priced; the sentence of the `unused-cost` topic of `Copilot_Status` says how many rows were left out) and the do-not-delete list (copies of the licences pack's definitions), the report as dates only, what the reports say about themselves, the figures the sentences are made from. |

`Copilot_Status`: `Pack`, `Topic`, `Title`, `Sentence`, `State` (`good`, `warn`, `crit`, `neutral`), `Figure`, `Unit`, `Note`, `Ord`; topics `seats`, `used`, `no-recent-use`, `never-used`, `unused-cost`, `not-known`, `by-app`, `data-age`. A figure that cannot be told (no report, concealed names, no seat) is empty, never 0. `Copilot_Verdict`: `Pack`, `Verdict` (`use`), `Sentence`, `State`, `Ord` and the figures. Example (the demo store): "48 of 94 Copilot seats show a recorded use in the last 30 days, according to Microsoft's usage report as of 2026-12-20. 17 have never been used; together the seats without recent use cost 15,840 EUR per year. 2 seats are not in the report, so their use is not known." The sentence has its own words for no seat, no price (it says the cost is not known, never 0), no report, concealed names and singular and plural; `tests\Test-CopilotPack.ps1` pins them.

## What "Not known" means

The seat exists in the licence data and the report cannot say anything about it: Microsoft's report has no row for the holder (a licence assigned after the report's refresh date, or a holder the report leaves out), no report has been collected, or the tenant has turned on "conceal user, group and site names" in the Microsoft 365 admin centre reports setting, which replaces every user name in the report by a hash so nothing can be matched. `Not known` is not a finding and not a saving: no action is raised for it and its money is shown apart (`NotKnownValue`).

## The findings

Two rules, both decision class "2 Check first" (the same label as the licences pack's reclaim rows): `seat-never-used` ("Copilot seat never used", priority 2) and `seat-no-recent-use` ("Copilot seat without recent use", priority 3). The person may be on leave or new, so the text says "Check first ... Ask before taking the seat back" and never "Certain". The pack never changes a licence. A seat of a person on the do-not-delete list (scope `Licence` or `*`, [report-licences.md](report-licences.md)) raises nothing, and the engine's exceptions (`Setup_Exception`, [reports.md](../reports.md)) apply in `Mgg_Action` as for every pack. `Setup_CopilotRule` (`Rule`, `Enabled`, `Priority`) switches a rule off, puts it in observe mode or changes its priority.

## Settings

`Setup_CopilotSetting` (file `CopilotSetting.csv`: `Setting`, `Value`; an example is in `reports\copilot\setup-tables\`). `Copilot_Setting` shows the value in force and where it came from.

| Setting | Default | Meaning |
|---|---|---|
| `UnusedDays` | 30 | Days before the refresh date after which a last use is no longer recent. |
| `SmallGroupFloor` | 5 | Seats an entity needs before a breakdown of it is shown. |
| `CopilotProductPattern` | `Copilot` | Words, separated by semicolons: a licence whose product name or part number contains one is a Copilot seat. Empty: none. |
| `CopilotProductExclude` | `Studio` | Words that take a licence out again (Microsoft Copilot Studio is not a Copilot seat). Empty: nothing excluded. |

A fourth setting that was asked for is **not** offered: a grace period for a seat assigned a few days ago. The store holds no assignment date: `Entra_UserLicense.LastUpdatedDateTime` is the last change of the assignment state, which an error or a group change moves too, so it would call old seats new. If a later feed lands the assignment date, `NeverUsedGraceDays` is the place for it.

The price of a seat is the licences pack's: `LicencePrice.csv` has a row per licence part number (`Microsoft_365_Copilot,360,EUR,`), and the name of the product in `LicenceProduct.csv` is what `CopilotProductPattern` also reads.

## Pages

See [../grafana-copilot.md](../grafana-copilot.md): "Copilot overview" (the verdict as text, four tiles, by app, by entity, trend) and "Copilot seats" (the seats with filters, the findings).

## Traps

- The report's period is `D180` unless `collectors.graph-report-copilot-usage-user-detail.period` says otherwise: `Never used` means "no use in this period". Use the same period for the three feeds.
- Only holders of a Copilot licence are in Microsoft's report; a person who has Copilot through a licence the pattern does not match is "in the report, no seat found".
- The report row of a seat is found through the index the user report feed declares on `User_Principal_Name`: the join is `u.User_Principal_Name = s.UserPrincipalName COLLATE NOCASE`. On the demo store the plan line is `SEARCH t USING COVERING INDEX IX_Report_CopilotUsageUserDetail_Key_User_Principal_Name (User_Principal_Name=? AND _LoadId=?)`.
- A holder with two Copilot products is two seats (two prices) with the same state.

## Kept tables

Two views are kept as tables (`reports\copilot\kept.txt`, [reports.md](../reports.md) "Kept results"): `Copilot_Seat`, the base of the totals, figures, status and findings (without it `Copilot_Figures`, `Copilot_Verdict` and `Copilot_Status` are more than 11 levels of views above a table, which a dashboard panel may not read), and `Copilot_ActionAll`, so that the Home page's one query over the findings of every pack stays within the budget of 320 cursors. They are rebuilt by `Install-MggReport.ps1 -Report copilot -RefreshKept` and by the runner after a load of one of the feeds or a change of one of the setup files the pack reads.
