# Report pack: room and equipment mailboxes

A specification you can implement as views on the landing tables. Field sources are in [data-mapping.md](data-mapping.md); the techniques are in [patterns.md](patterns.md). Grouping rooms by building, department or other unit is a dimension: see [docs\dimension-rules.md](../dimension-rules.md).

## Questions the report answers

1. Which rooms and equipment mailboxes exist, with capacity and location data?
2. How can each one be booked: automatically, by approval, by a restricted group, not at all?
3. Which rooms need approval but have no approver?
4. Which rooms are used, and how much?
5. Which rooms were never booked, or not for 90 days?
6. Which rooms have a meeting-room device, and does the device sign in with the matching account?
7. Is the location data of each room complete?

## Inputs

| Table | Used for |
|---|---|
| `Exo_Mailbox_Current` | The list. `RecipientTypeDetails` is `RoomMailbox` or `EquipmentMailbox`. `ResourceCapacity`, `ResourceCustom`, `Office`. |
| `Exo_CalendarProcessing_Current`, `Exo_CalendarProcessingVisit_Current` | Booking settings. |
| `Entra_User_Current` | Resolving approvers and booking groups; fallback city and country. |
| Room usage per day (not collected yet) | Booked minutes per day. See below. |
| Room device list (not collected yet) | Device, health and the account the device uses. See below. |
| Room place data (not collected yet) | Building, floor, city, country, label, tags. |
| `Report_MailboxUsageDetail_Current` | Only if your tenant includes resource mailboxes in it. Check on your tenant. |

### Optional data you add

Names below are suggestions. Write a collector for each ([docs\writing-a-collector.md](../writing-a-collector.md)).

`Exo_RoomUsageDaily` (one row per room and day): `Room` (primary address, lower-case), `UsageDate`, `IsWorkday`, `WorkMinutes`, `BusyMinutes`, `BusyMinutesWorkHours`, `TentativeMinutes`, `ScheduleError`, `TimeZone`, `TimeZoneIsFallback`. Free/busy data tells you when a room is busy, not who booked it. If a day could not be read, store the error and leave the numbers out; do not store zeros.

`Teams_RoomDevice` (one row per device): `DeviceId`, `DeviceType`, `HealthStatus`, `AccountObjectId`, `AccountUpn`, `Manufacturer`, `Model`. The account is the one the device signs in with.

## Pages

| Page | Content |
|---|---|
| Rooms | One row per room: capacity, location, booking mode, approver count, room lists. |
| Booking setup | Counts by booking mode; the action list. |
| Utilisation | Band chart and the never-booked and unused lists. |
| Devices | Match state per room and per device. |
| Location quality | Completeness score per room. |
| Data dates | One row per source ([patterns.md](patterns.md), section 5). |

## Computed columns

### Booking mode

Decide in this order; the first match wins. Values are `Exo_CalendarProcessing` columns. Write the order on the page and implement it once.

| # | Condition | Mode |
|---|---|---|
| 1 | `AutomateProcessing` is empty (row missing or not read) | Unknown |
| 2 | `AutomateProcessing = 'None'` | Not processed |
| 3 | `AutomateProcessing = 'AutoUpdate'` | Manual (tentative) |
| 4 | `AllBookInPolicy = 1` | Auto-accept |
| 5 | `BookInPolicy` list is not empty | Restricted |
| 6 | `AllRequestInPolicy = 1` or `RequestInPolicy` list is not empty | Approval required |
| 7 | none of the above | Blocked |

Notes: `AutomateProcessing = 'AutoAccept'` is not tested on its own; the policy fields decide what auto-accept means. An empty list is `[]`: test `json_array_length(...) > 0`. For equipment mailboxes the same properties may not all be meaningful; check on your tenant before you report `Blocked` for equipment.

### Capacity and counts

- `Capacity` = `ResourceCapacity` cast to integer; invalid or empty gives NULL. If you also collect place data, choose one capacity source and name it.
- `ApproverCount` = number of entries in `ResourceDelegates` after trimming blanks (`json_array_length` of the list). If you resolve the entries ([patterns.md](patterns.md), section 1), also show how many are `Unresolved`.
- Prices (`Room_LicencePrice`): a price row with no currency is not used, the licence counts as not priced; `Room_Counter.PriceRowsNoCurrency` and `PriceRowsNote` (last columns) say how many rows were left out.
- `EveryoneCanBook` = `AllBookInPolicy`, `EveryoneCanRequest` = `AllRequestInPolicy`.

### Location

City and country come from the place data when you collect it, otherwise from the resource's directory account (`Entra_User.City`, `Country`). Keep a `LocationSource` column. Empty strings count as missing.

Location quality score (suggested default, one point each): has city, has country, has capacity above 0, has building, has floor, belongs to a room list. A suggestion column that parses building or floor out of the `Office` text is only worth building if your naming is regular; label it a suggestion.

### Activity and utilisation (from free/busy)

Measure over the window covered by `Exo_RoomUsageDaily`: first date to last date of the data, `WindowDays = last - first + 1`.

| Column | Rule |
|---|---|
| `DaysCovered` | number of day rows with no schedule error |
| `BookedDays` | days with `BusyMinutes > 0` |
| `LastBookedDate` | latest `UsageDate` with `BusyMinutes > 0` |
| `PctWorkHoursBusy` | sum of `BusyMinutesWorkHours` divided by sum of `WorkMinutes`, as a decimal; NULL when `WorkMinutes` is 0 |
| `BusyHoursPerWorkday` | sum of `BusyMinutesWorkHours` / 60.0 / number of workdays |
| `DaysSinceLastBooking` | window end minus `LastBookedDate` |
| `ScheduleError` | any day with an error |

**Never booked:** `LastBookedDate IS NULL` and no day with a schedule error. A room whose days could not be read is not "never booked"; it is "no data".

**Unused for 90 days:** NULL (not evaluated) when the window is shorter than 90 days or any day had an error. Otherwise 1 when `LastBookedDate IS NULL` or `LastBookedDate` is 90 or more days before the window end, else 0. State the boundary (here: exactly 90 days counts as unused) on the page.

**Utilisation band (suggested default):**

| Rule, first match wins | Band |
|---|---|
| Any schedule error | No data |
| `LastBookedDate IS NULL` | Never booked in window |
| `PctWorkHoursBusy` is NULL | No working time defined |
| below 5 percent | Low |
| below 25 percent | Moderate |
| otherwise | High |

Test for NULL before the comparisons; a NULL percentage otherwise falls through to the last branch. The 5 and 25 percent bounds are setup data.

If the time zone of a room could not be found and a default was used, store that fact (`TimeZoneIsFallback`) and leave metrics that depend on local working hours out for that room.

### Activity from the usage report

If the usage report contains your resource mailboxes (check on your tenant by counting them), `Last_Activity_Date` can feed an activity band like the one in [report-shared-mailboxes.md](report-shared-mailboxes.md). If it does not, use free/busy. Do not show an "inactive" band for rooms that are simply missing from the report: use a separate value `Not in report`.

### Device to room match

Only when you collect a device list. Build thin key lists first (address, UPN, object id per room and equipment mailbox); matching on the wide report view is slow.

Match order for each device, first hit wins:

| Priority | Device account | Resource |
|---|---|---|
| 1 | object id | `Exo_Mailbox.ExternalDirectoryObjectId` |
| 2 | UPN | `Exo_Mailbox.UserPrincipalName` |
| 3 | UPN | `Exo_Mailbox.PrimarySmtpAddress` |

All comparisons lower-cased. Assign each device to one resource only: if several resources match, take the room before the equipment mailbox, then the lowest address, so the result is stable. Record `MatchType` (`ObjectId` or `UPN`). A device with no resource becomes its own row so it is not lost.

Match state per resource (first match wins; adjust to your licence rule):

| State | Condition |
|---|---|
| Resource, device unknown | the device list has no account for any device (the feed is not usable) |
| Equipment mailbox with a device | resource is equipment and has at least one device |
| Paired (several devices) | more than one device |
| Paired | exactly one device |
| Room, no device | none |

For a device row without a resource: `Device, no room mailbox` when it has an account that matches nothing, `Device, account unknown` when it has no account at all.

If you define a room-licence rule (for example "the room account holds a Teams Rooms licence", looked up through `Entra_UserLicense` and `Entra_License` by equality on the part number), the states `Licensed, no device` and `Device, no licence` follow; each needs that definition first ([patterns.md](patterns.md), section 4).

### Action list (optional)

A short list of rooms that need attention, each with an issue, an instruction and a priority. Typical rows: approval required with no approver; no one can book; processing off; device without a room account; licensed room without a device. Keep the texts in setup data.

## Setup data

| Data | Purpose |
|---|---|
| Booking mode order | If you change the order or add modes. |
| Utilisation band bounds | 5 and 25 percent, or yours. |
| Activity windows | 30 and 90 days, or yours. |
| Window rules | Minimum days for the unused test (default 90). |
| Counted licence codes | For the room-licence rule. |
| Action texts and priorities | For the action list. |

## Known traps

- Exchange may leave properties empty on equipment mailboxes that it fills on rooms; a mode derived from them can read `Blocked` for the wrong reason.
- Resource mailboxes may be missing from the Microsoft mailbox usage report; then every room would read "not in report". Check before you build on it.
- `ResourceDelegates` and the booking lists contain identity strings, not UPNs. Resolve them; some will be unresolved.
- A room list is a distribution-type recipient. Its members are mailbox addresses; match on the primary address, lower-cased. Room lists are not collected yet.
- Free/busy shows busy time, not who booked it and not whether anyone came.
- Two rooms with the same primary address (after a rename) double rows in any join on that address.
- Day-of-week names depend on the database language in some systems; in SQLite use `strftime('%w', ...)` and your own list of names.
