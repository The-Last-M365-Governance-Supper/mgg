# Grafana dashboards: Identity (sign-in protection, guests, use of the licensed services)

`reports\identity\grafana-generated\` holds the 17 Grafana dashboards of the identity pack, one per page, over the views of the identity report (`reports\identity\views.sql`). They are written by `tools\New-MggGrafanaDashboards.ps1` from the page definition `reports\identity\identity.pages.psd1` (`docs\page-definition.md`); the hand-made pages that were here before are gone. The engine only collects; the dashboards only read views. The pack covers how well sign-ins are protected (the strongest method of each enabled account), guests, accounts that hold a paid licence while their services show no recent use, who holds a directory role, and what changed between loads.

**What was checked.** The generated JSON is byte-identical to what the generator writes from the definition. Every panel query runs on a demo store in every state of its variables, no query names a view twice, the figures that must agree do agree (`tests\pages\identity.checks.psd1`), and what each page says when one feed is missing is checked against `tests\pages\identity.expected.psd1` (`tests\Test-IdentityDashboards.ps1`, `tests\Test-PlainFiguresHold.ps1`). **Not rendered by this test:** it does not open Grafana; the look of the pages was seen by the page author in a real Grafana on invented data only.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, time series, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The identity report in the store | `reports\identity\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report identity` |
| Feeds | `graph-users`, `graph-user-auth-methods`; optional: `graph-report-active-users`, `graph-report-mailbox-usage`, `graph-report-teams-user-activity` (the usage reports: use of the services), `graph-user-signin-activity` (shown only as a plain fact, never judged), `graph-directory-role-assignments`, `graph-user-licenses`, `graph-licenses`, `graph-groups` | Each with at least one complete load. Without an optional feed the views and pages still work and say what is missing (no usage report: every use state is Not known and nobody is called unused; no role feed: no privileged account). |

## Import

1. **Dashboards** > **New** > **Import**, upload each file of `reports\identity\grafana-generated\` (or all 17 through a provisioning folder: `tools\Export-MggDashboardsForProvisioning.ps1`, `grafana\README.md`). The folder is the pack's whole set: the pack is *switched*, there is no `reports\identity\grafana` any more, and `src\lib\Mgg.PackDashboards.ps1` reads the generated folder.
2. Pick the SQLite data source in **Data source** on any page; the side menu on the left (the rail of the pack) carries the choice and the filters to the other pages.
3. The uid of a page is `mggp_identity_<topic>`; the Overview is `mggp_identity_overview` and the Action list is `mggp_identity_actions`. The pages are rewritten by `tools\New-MggGrafanaDashboards.ps1` from `reports\identity\identity.pages.psd1`; do not edit the JSON by hand (`docs\page-definition.md`).

## Filters

`ds` (Data source) is on every page. A filter is a variable that a page lists in the table below; "All" is a marker value, not a list of every id. A file page (the page of one room, one issue, one workspace) shows nothing until one thing is chosen.

- `Department`: Title = Department; View = Identity_TierCount; Key = Department; Label = Department
- `Entity`: Title = Entity; View = Identity_ObjectEntity; Key = EntityLabel; Label = EntityLabel
- `SourceDomain`: Title = Source domain; View = Identity_Guest; Key = SourceDomain; Label = SourceDomain
- `EntityGroup`: Title = Entity group; View = Identity_ObjectEntity; Key = EntityGroupLabel; Label = EntityGroupLabel
- `Person`: Title = Person; View = Identity_User; Key = UserId; Label = UserPrincipalName; Search = True
- `UserType`: Title = Account type; View = Identity_User; Key = UserType; Label = UserType

## The pages

Each page has its question as its description, a **Data as of** panel in its head (the oldest last complete load of the feeds the page reads), and the side menu. **Pages with a time axis open on the last 90 days when they are opened directly**; the link in the side menu opens them on the dates the data covers. 17 pages:

| Page | Uid | Question | Filters |
|---|---|---|---|
| 1 Overview | `mggp_identity_overview` | How many accounts there are, and what the pack says about them | none |
| 2 Action list | `mggp_identity_actions` | What needs looking at first, by rule | none |
| 3 Sign-in strength | `mggp_identity_strength` | How strong is the strongest method of each enabled account | Department |
| 4 No protection | `mggp_identity_no-protection` | Which enabled accounts have no sign-in method that counts, and which of those are explained | none |
| 5 Weak methods | `mggp_identity_weak-methods` | Which accounts rely on a phone, and which have only one method | none |
| 6 Privileged accounts | `mggp_identity_privileged` | Who holds a privileged role, and how strong is their method | none |
| 7 Roles | `mggp_identity_roles` | Who holds which directory role, directly or through a group | none |
| 8 Methods | `mggp_identity_methods` | What is registered, by tier | none |
| 9 Guests | `mggp_identity_guests` | Where guests come from, and which are pending, disabled, from an unapproved domain or show no recent use | SourceDomain |
| 10 Guest domains | `mggp_identity_guest-domains` | Which domains the guests come from | none |
| 11 Use by workload | `mggp_identity_use` | Which accounts have use of the services recorded, in which workload, and which have none | UserType |
| 12 Changes | `mggp_identity_changes` | What changed between the two newest stored loads | none |
| 13 Entities | `mggp_identity_entities` | Which entity each account belongs to, and how that is known | EntityGroup, Entity |
| 14 Indicators | `mggp_identity_indicators` | Which rules are on, and which numbers they use | none |
| 15 About | `mggp_identity_data-age` | How old the data is, and what the report cannot see | none |
| 16 Export | `mggp_identity_export` | Every account, one row each, to take to Excel | UserType |
| 17 Person file (hidden: reached by a link) | `mggp_identity_person-file` | Everything about one account | Person |

What each page shows (the titles are those of the page; the long lists are cut):

- **1 Overview.** a verdict strip (the engine's sentence). 12 tiles: Accounts; Members; Guests; Enabled members; Disabled members; Enabled guests; Disabled guests; .... 3 charts: Accounts, by account type; Enabled accounts read, by strongest method; Accounts, by use of the services.
- **2 Action list.** a verdict strip (the engine's sentence). 15 tiles: Open findings; Open, priority one; Accounts with a finding; Rules not on; Privileged account below the strongest tier; No sign-in protection, not explained; No sign-in protection, exemption ended; .... 1 charts: Open findings, by rule. 2 tables: Open findings; Exemption ended.
- **3 Sign-in strength.** a verdict strip (the engine's sentence). 6 tiles: Accounts read; Phishing-resistant; Strong app; Phone; None; Not read yet. 3 charts: Accounts read, by strongest method; Strongest method, by department; Strongest method, by entity. 1 tables: Strongest method, by department.
- **4 No protection.** a verdict strip (the engine's sentence). 8 tiles: On the worklist; Not explained; Exemption ended; Explained; Routine accounts left off; Exemptions in the setup table; Exemptions that match nobody; .... 2 charts: The worklist, by status; Not explained, by department. 2 tables: The worklist; Exemptions.
- **5 Weak methods.** 4 tiles: Phone is the strongest; Phone beside a strong method; No method that counts; One method that counts. 2 charts: Phone is the strongest, by department; Phone beside a strong method, by department. 2 tables: Phone beside a strong method; Phone is the strongest method.
- **6 Privileged accounts.** a verdict strip (the engine's sentence). 5 tiles: Privileged accounts, enabled; Below the strongest tier; Methods not read yet; Disabled, still hold a role; Privileged accounts no rule judges, methods not read. 2 charts: Privileged accounts, by strongest method; Privileged accounts, by number of privileged roles. 2 tables: Enabled privileged accounts, weakest first; Disabled accounts that still hold a role.
- **7 Roles.** 8 tiles: Role assignments; Accounts that hold a role; Roles in use; Held through a group; Held directly; Scoped to part of the directory; Assignments of privileged roles; .... 2 charts: Role assignments, by role; Role assignments, by scope. 2 tables: Who holds which role; One row per account and role.
- **8 Methods.** a verdict strip (the engine's sentence). 8 tiles: Methods registered, all kinds; Registered methods that count; Accounts with a method that counts; Kinds of method in use; Entries that are no sign-in factor; Kinds the table rates; Kinds the customer rated; .... 4 charts: Registered methods, by tier; Accounts, by number of methods that count; Kinds rated, by tier; Accounts, by kind of method. 2 tables: Accounts with exactly one method that counts; How each kind is rated.
- **9 Guests.** a verdict strip (the engine's sentence). 12 tiles: Guests; Invitation not accepted; Invitation accepted; Disabled guests; Not from an approved domain; Source domains; Guests with a finding; .... 2 charts: Guests, by state of use; Guests, by source domain and state of use. 2 tables: Guests; Invitations not accepted.
- **10 Guest domains.** a verdict strip (the engine's sentence). 4 tiles: Source domains; Approved domains; Domains not approved; Guests from those domains. 3 charts: Guests, by source domain; Invitations not accepted, by source domain; Disabled guests, by source domain. 1 tables: Guests by source domain.
- **11 Use by workload.** a verdict strip (the engine's sentence). 19 tiles: Accounts; Used; No recent use; No use recorded; Not known; Not applicable; Usage reports as of; .... 1 charts: Accounts by state, and the workload of the newest use. 3 tables: Use, per workload; Recorded use per account and workload; Enabled members with no recent use.
- **12 Changes.** a verdict strip (the engine's sentence). 8 tiles: Moved up a tier; Moved down a tier; Left with no method; Accounts read both times; Accounts added; Accounts removed; Guests added; .... 3 charts: Moves between tiers; Accounts per stored load; Accounts read, by tier per stored load. 3 tables: What changed: strongest method; The moves, by tier before and after; What changed: accounts added and removed.
- **13 Entities.** 6 tiles: Accounts; Set explicitly; From the account; Not in the map; Unknown; Without an entity. 2 charts: Accounts, by how the entity is known; Accounts, by entity group. 1 tables: Accounts and their entity.
- **14 Indicators.** 8 tiles: Rules; Rules that are on; Rules only observed; Rules that are off; Data date; Window for no recent use, days; Window for an open invitation, days; .... 2 tables: The rules; What each rule rests on.
- **15 About.** a verdict strip (the engine's sentence). 4 tiles: Sources not fresh; Sources of this pack; Usage reports as of; Usage reports behind the load, days. 1 tables: Data as of, per source.
- **16 Export.** 4 tables: Accounts, one row each: what it is and its strongest method; Accounts, one row each: licences, roles and findings; Accounts, one row each: use of the services; Accounts, one row each: the sign-in times, as facts.
- **17 Person file.** 8 tiles: Strong methods; Methods that count; Roles held; Age of the account, days; Licences; Paid licences; Privileged roles; .... 7 tables: The account; Methods registered; Open findings; Roles held directly; Roles held through a group; ....

A figure rests on the feeds of the view it reads (`Mgg_ViewBasis`, `Mgg_ViewFeedState`). When a feed is missing the page says short words ("Not collected") for a figure that rests wholly on it, carries the mark "partial" on a figure that rests on it in part, and a table or chart says "not collected" or "partly collected" in its title (`docs\reports.md`, "What a figure rests on"). `tests\Test-PlainFiguresHold.ps1` checks that a figure shown plain never changes when a feed is made missing.

## What a reader of the hand-made pages loses

- **Fixed colours:** the hand-made pages gave each category its own colour on every page (tiers, kinds, access paths, states of use, service states). The generated pages use the neutral blue for bars and the state colour only for states (see Colours).
- Compared by SQL and by column with the eight hand-made pages (definitions compared, not values): 59 items are covered, 18 partly, 5 are missing.
- **Not drawn, although the views have the columns** (page work): the added and removed tiles for members only, moves by tier before, tier by user type, methods by kind and tier, guests by invitation state, no recent use by department, and some table columns (last recorded use, enabled, detail, user name, findings per account).
- **Needs an engine column or view:** nothing that a page cannot already draw.
- **Dropped on purpose:** the reasons of sign-in protection exemptions. They are free text of the customer, so the pack shows them only as filled or empty.
- **Row cap:** tables show 50 rows; the hand-made ones showed 100 to 200.


## Views and rules

Every view has its rule in the comment above it in `reports\identity\views.sql`. Short form (the tiers, strongest first: 1 Phishing-resistant,
2 Strong app, 3 Phone, 4 None; rank 5 is "Not read", which is not a tier):

| View | One row per | Rule |
|---|---|---|
| `Identity_Setting` | (one row) | `InactiveDays` (90, the window of the state No recent use: days without recorded use before the refresh date of the usage report), `RecentActivityDays` (30; replaces `RecentSignInDays`, which is no longer read), `PendingInviteDays` (30), `DataDate` (the day the newest complete load of `graph-users` ended: every age and every date limit of the pack counts to it, never to today). The first two come from the setup table `ActivitySetting` (`InactiveDays` is still read from `IdentitySetting` when `ActivitySetting` has no row); `PendingInviteDays` from `IdentitySetting`. An empty or missing row means the default. |
| `Identity_Activity` | directory account | The one definition of recorded use (see "Recorded use, not sign-ins" below): `LastActivityUtc` (shown: "Last recorded use"), `LastActivityService` (shown: "Service"), `ActivityAsOfUtc`, `ActivityState` (Used, No recent use, No use recorded, Not known, Not applicable), the date of each service, `ActivityNote`. |
| `Identity_ActivitySetting`, `Identity_ActivityStatus` | (one row) | The numbers in force; and whether the usage reports could be matched to accounts (`Note` is empty, or says in one sentence that the reports hide the user names and which setting to switch off). |
| `Identity_Rule` | rule | The eleven rules of `Identity_Action` with their switch and priority after the setup table `IdentityRule`. No row means the default. |
| `Identity_MethodTier` | method type | The tier of each method type: the defaults below, replaced by rows of `IdentityMethodTier`. |
| `Identity_Method` | registered method | Type, tier, date. Nothing else of a method is read (privacy rule). A type not in the tier table counts as None. |
| `Identity_Tier` | user read by the methods feed | The strongest tier, methods that count, strong methods, phone registered. Read means the visit state is Active. |
| `Identity_Role` | user and role | Active directory role assignments of users, directly or through a group that holds the role (direct user members only). |
| `Identity_User` | directory user (members and guests) | The central view: account, tier, licences, roles, guest facts, the state of use, and every finding as a 0/1 flag plus `FlagCount`. It carries no sign-in column. |
| `Identity_TierCount` | tier, user type, department | Enabled accounts whose methods were read; the numbers behind every strength chart. |
| `Identity_NoProtection` | account on the worklist | Enabled, methods read, no method that counts: the methods feed alone decides (no licence, use or sign-in sharpens or softens it); accounts that are Not applicable are left off. Status Unexplained, Exemption ended or Explained. |
| `Identity_Exemption` | row of `IdentityExemption` | Status (Active, Expired, Date not understood) and how many worklist accounts the row matches. |
| `Identity_Privileged` | user holding a role | Roles, tier, `Priority1` (an enabled privileged account below the top tier or not read). |
| `Identity_PhoneBesideStrong` | account | Enabled, a strong method, and a phone method still registered. A stand-in for "default is still a phone" (see Known limits). |
| `Identity_Guest` | guest | Source domain, invitation state, activity, approved domain, the guest flags. |
| `Identity_GuestDomain` | source domain | Guests by activity, pending, disabled, approved. |
| `Identity_NoUse` | enabled member | `ActivityState` No recent use (no recorded use for `InactiveDays` before the refresh date of the usage report); never No use recorded, Not known or Not applicable; `HoldsPaid` when a paid licence is held. The sign-in date plays no part. |
| `Identity_UseByService` | one row per service | Exchange, Teams, OneDrive, SharePoint: enabled members expected to use the services, by Used, No recent use, No use recorded and Not known, each measured against the refresh date of the report that supplies the service (`AsOfUtc`). |
| `Identity_Person` | directory user | **The look-up and export view** (its name ends in `Person`: the marker the guard reads). The one place where the last sign-in appears, as three plain columns `LastSignInInteractive`, `LastSignInNonInteractive`, `LastSignInSuccessful` (each as landed, not combined) and `SignInDataCollected`, beside the state of use. A fact, not a sign of activity. |
| `Identity_Action` | finding | One row per account and rule, the contract below. |
| `Identity_TierPair` | user read in both loads | The tier in the two newest complete loads of the methods feed; `Move` is Upgrade, Downgrade or Same. |
| `Identity_TierChange` | user whose tier changed | `Identity_TierPair` without Same. |
| `Identity_TierMatrix` | tier before and after | The from/to counts, the diagonal included. |
| `Identity_UserChange` | user added or removed | Between the two newest complete loads of `graph-users`; guests are the rows of type Guest. |
| `Identity_Counter` | (one row) | The headline numbers, each equal to the count of the list view of the same name (tested). |
| `Identity_CounterHistory` | load, subject, metric | Users, guests and enabled members per load of `graph-users`; users read per tier per load of the methods feed (the newest 12 loads of each). |

### Tiers: method type to tier

The defaults (`Identity_MethodTier`), re-rankable with the setup table `IdentityMethodTier`:

| Tier | Method types by default |
|---|---|
| Phishing-resistant | `fido2`, `windowsHelloForBusiness`, `platformCredential` |
| Strong app | `microsoftAuthenticator`, `softwareOath`, `hardwareOath`, `qrCodePin` |
| Phone | `phone` |
| None | `password`, `email` (a recovery address, not a sign-in factor), `temporaryAccessPass` (valid for hours), and any type the table does not know |

An account's tier is the strongest tier among its methods; an account that was read and has no method that counts is None. An account that was not
read (a guest, a disabled account, an account the feed has not reached) is Not read, never None.

### Rules of `Identity_Action`

One row per finding, columns exactly `Pack` ('identity'), `Rule`, `Priority` (1 high, 2 medium, 3 low), `ObjectType` (User or Guest), `ObjectKey`
(the user principal name), `ObjectName`, `Detail`, `WhatToDo` (one plain sentence for an administrator). A rule is switched on or off and given
another priority in the setup table `IdentityRule` (Rule, Enabled, Priority); no row means the default.

| Rule | Default | Finding |
|---|---|---|
| `PRIV-WEAK` | on, 1 | An enabled account holding a privileged role whose strongest method is below Phishing-resistant, or whose methods were not read. |
| `NOPROT` | on, 2 | On the no-protection worklist (an enabled account whose methods were read and that has no method that counts, from the methods feed alone) with no exemption that covers it. The detail names no sign-in and no date of use. |
| `NOPROT-EXPIRED` | on, 2 | On the worklist; an exemption covered the account and has ended. |
| `WEAK-PHONE` | off, 3 | An enabled account whose strongest method is a phone. Off by default: it would list most of the tenant. |
| `PHONE-BESIDE-STRONG` | off, 3 | A strong method and a phone still registered. Off by default: a stand-in, see Known limits. |
| `GUEST-UNAPPROVED` | on, 2 | A guest from a domain not in `IdentityApprovedDomain` (only when that table has rows). |
| `GUEST-PENDING` | on, 3 | An invitation not accepted for longer than `PendingInviteDays`. |
| `GUEST-NO-USE-RECORDED` | on, 3 | A guest who accepted (acceptance is one fact) and that a collected usage report lists with no use recorded, older than `PendingInviteDays` (a pending one is `GUEST-PENDING`, not both). Check first. A guest the report does not list is Not known and is not judged. |
| `GUEST-NO-RECENT-USE` | on, 3 | A guest whose newest recorded use is more than `InactiveDays` before the refresh date of the usage report. Check first. |
| `GUEST-DISABLED` | on, 3 | A guest account that is disabled but still present. Check first: who disabled it and why, and what the guest owns or has access to, before any removal. |
| `NOUSE-LICENSED` | on, 2 | An enabled member that holds a paid licence and whose `ActivityState` is No recent use. Title: Holds a paid licence and the usage reports show no recent use. Always Check first: signals, not proof. Not known and Not applicable accounts are never findings and are counted apart. (Before 1.0 this rule was INACTIVE-LICENSED and read the sign-in date.) |

**Reasons are flags.** `Identity_User` carries one 0/1 column per reason (`FlagPrivWeak`, `FlagUnexplained`, `FlagExemptExpired`,
`FlagWeakPhone`, `FlagPhoneBesideStrong`, `FlagNoUseLicensed`, `FlagGuestUnapproved`, `FlagGuestPending`, `FlagGuestNoUseRecorded`,
`FlagGuestNoRecentUse`, `FlagGuestDisabled`) and `FlagCount`, the number of switched-on reasons, so every reason is a filter and accounts with several
reasons rank first (the Needs attention table does the same with `COUNT(*) OVER (PARTITION BY ObjectKey)`).

**What is left off by default, and where it says so.** Nothing is hidden except routine rows: an enabled account with no method, no licence and no
is not on the no-protection worklist if it is Not applicable (the No protection page counts them in "Routine accounts left off"). Disabled accounts are never
called unprotected. A panel that can be empty says why in its description and shows one explanatory row.

## Recorded use, not sign-ins

MGG reports whether the licensed services are used. It does not track what people do: a person may be fully at work in ways Microsoft 365 never sees.

**The rule (the owner's, 24 December 2026).** A person's last sign-in date is collected and shown in exports as a plain fact. No count, state, colour, default sort, "inactive" figure, finding, reclaim logic or activity-date calculation reads it. The reasons: with device sign-in and long-lived tokens people work for weeks without the date moving; a restart and a password log-in do not count; work done through an application appears on the application, not on the person. The date measures how someone authenticates, not whether they work. In this pack the only view that carries it is `Identity_Person` (the look-up and export view, named `...Person`), and `tests\Test-SignInGuard.ps1` fails when any other view, rule or dashboard panel of any pack reads a person's sign-in column. The sign-in activity of an application (service principal) is another matter: an application is an object, not a person, and the Apps pack uses it.

**Use is what the usage reports record**: the Microsoft 365 usage report with one row per user (Exchange, OneDrive, SharePoint, Teams), the mailbox usage report and the Teams usage report. Only a date per service is read, never a count. The mailbox statistics (last user action, last interaction) are a date read from the mailbox itself: `ExchangeStatsLastActivity` shows it beside the state, it never decides the state or the day count, and the later of the two is never computed. Every age is counted to the refresh date of the report the date came from (`ActivityAsOfUtc`; the lag of the reports is `Identity_ActivityStatus.ReportsLagDays`), never to today, and no view of this pack uses the clock: ages count from `Identity_Setting.DataDate`, the day the newest complete load of `graph-users` ended (`tests\Test-NoClock.ps1`).

States of `Identity_Activity.ActivityState`: **Used**, **No recent use**, **No use recorded** (a report lists the account and shows no use), **Not known** (nobody looked: no usage report is collected, or no report lists the account; never treated as unused, no rule raises a finding on it), **Not applicable** (shared, room and equipment mailboxes, service accounts: never No recent use). The same view is copied, with the prefix changed, into the licences pack (`Licence_Activity`); `tests\Test-ActivityDefinition.ps1` checks that the copies are the same.

**What changed from the first release line** (no aliases are kept): the rule `INACTIVE-LICENSED` is `NOUSE-LICENSED`; `GUEST-NEVER` and `GUEST-INACTIVE` are `GUEST-NO-USE-RECORDED` and `GUEST-NO-RECENT-USE` (both from the usage state, not the sign-in); `Identity_Inactive` is `Identity_NoUse` and lists only the state No recent use (an account with no use recorded is not listed, however old it is); `IsInactive` is `NoRecentUse`; `ActivityBand` is gone (use `ActivityState`); `DaysSinceSignIn`, `LastSignIn`, `LastSignInUtc`, `LastSignInState` and `SignInFeed` are gone from `Identity_User`, its list views and `Identity_Counter` (the dates are in `Identity_Person`); the counters `Inactive`, `InactiveLicensed`, `GuestNever`, `GuestInactive` are `NoRecentUse`, `NoUseLicensed`, `GuestNoUseRecorded`, `GuestNoRecentUse`; the columns of `Identity_GuestDomain` are `Used`, `NoRecentUse`, `NoUseRecorded`, `NotKnown`, `NotApplicable`; the dashboard `identity-inactive.json` is `identity-use.json` (page 6, Use of the services).

**What the pack can no longer tell, and why that is right.** It can no longer say that a person "has not signed in for N days", that a guest "never signed in", or that an account is "inactive" in the sense of the sign-in. For a guest it can say: the invitation is pending and how old it is (the invitation state, not a sign-in fact), the guest accepted and a usage report lists the guest with no use of Exchange, Teams, SharePoint or OneDrive, or the newest recorded use is old; a guest no usage report lists is Not known. Many guests work only in a Teams team or a shared file and the per-user report lists some guests and not others, so a guest's silence in the reports is a signal to ask the inviter, never proof. The sign-in date answered a different question (how someone authenticates), and with long-lived tokens it answered even that badly, so a finding built on it would have asked administrators to take a licence away from someone who is at work.
## Kept results

`reports\identity\kept.txt` keeps `Identity_User` (the one pass over every user that most views are built on), `Identity_Action`, `Identity_Counter`, `Identity_Method`, `Identity_Role`, `Identity_Tier`, `Identity_CounterHistory` and the change and guest-domain views. The other views (`Identity_Privileged`, `Identity_NoProtection`, `Identity_NoUse`, `Identity_Guest`, and so on) read `Identity_User` and are fast once it is a table. The runner rebuilds them after the feeds have loaded; `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report identity -RefreshKept` does it by hand. The pack's SQL and the dashboards are unchanged. A kept view is as old as its last build (see `docs\reports.md`, "Kept results"). The no-recent-use and recent-use cut-offs, measured to the refresh date of the usage report, are taken at the build.

**One key per object.** The findings of Identity_Action are keyed by the object id of the account in lower case (ObjectKey), the same key as Identity_ObjectEntity and the engine's contract views; the user principal name is in Identity_User (join on UserId) and the dashboards show it as the account. Every finding that can lead to a removal or a deletion starts with Check first and says what to check (	ests\Test-IdentityReport.ps1, 	ests\Test-ActionKeys.ps1).

## Setup tables

All are optional; an empty or missing table means the defaults. Examples are in `reports\identity\setup-tables\*.example.csv`; how a file becomes a
table is in `docs\setup-tables.md`.

The entity dimension (`Identity_ObjectEntity`, which organisational unit each person belongs to) also reads the engine tables `Setup_Entity`, `Setup_EntityMap`, `Setup_EntityException` and `Setup_EntitySetting`: `docs\entity-dimension.md`.

| Table (columns) | Use |
|---|---|
| `IdentitySetting` (Setting, Value) | `PendingInviteDays` 30 (and, still read as a fallback, `InactiveDays`). |
| `ActivitySetting` (Setting, Value) | `InactiveDays` 90, `RecentActivityDays` 30, `BuiltInServiceAccountPatterns` 0 (off: the engine does not guess from a name what an account is). |
| `ActivityExempt` (Kind, Value, Note) | Accounts for which use of the services is not expected (state Not applicable): Kind `UserPrincipalName`, `NamePattern` (`*` wildcard) or `Department`. Shared, room, equipment and scheduling mailboxes (by recipient type) are Not applicable without a row. Service accounts are only Not applicable when you list them; suggested name rows are in `reports\identity\setup-tables\ActivityExempt.suggestions.txt` to copy (`BuiltInServiceAccountPatterns` 1 switches the same list on). |
| `IdentityRule` (Rule, Enabled, Priority) | Switch a rule on or off (1, yes, true, on / 0, no, false, off) and give it priority 1, 2 or 3. Anything else keeps the default. |
| `IdentityMethodTier` (MethodType, Tier) | Re-rank a method type. MethodType with or without the ending `AuthenticationMethod`, case ignored; Tier is Phishing-resistant, Strong app, Phone or None. |
| `IdentityExemption` (UserPrincipalName, Reason, ValidUntil) | Explain accounts that are meant to have no method. `UserPrincipalName` is a name or a pattern with `*` as wildcard (case ignored, `kiosk-*@contoso.com`). `ValidUntil` is `yyyy-mm-dd`; empty means no end. After that date the accounts show again as Exemption ended; a date that is not a date is treated as ended. Several matches: a valid one wins. |
| `IdentityApprovedDomain` (Domain, Note) | Domains guests may come from (exact, case ignored). With no rows nothing is called unapproved. |

Patterns are matched only against the accounts on the worklist, not against every user: the exemption table is small (a few dozen rows), the
worklist is the accounts with no method, so the work is a few comparisons per account even on a very large directory.

## Colours

The generated pages take every colour from `tools\lib\PageDefTheme.ps1`; the page definition names states, never colours. Good `#0aac23`, needs a look `#fbb315`, failing `#dc3c3d`, neutral `#2370cd`, no data `#a3a3a3`. A bar chart has one neutral colour; a chart whose series are states takes the colour of each state. A card is green at 0 and amber or red from 1 only where the definition calls the figure a status; a count that is not a status is neutral. The fixed colour of each category that the hand-made pages used (tiers, kinds, access paths, states of use) is not carried over: see "What a reader of the hand-made pages loses".

Empty panels say why, in words and not in a number: a tile says short words ("Not collected", "nothing matches", "nothing chosen"), a table or chart with no rows says "nothing to show" and its title or the line under it says whether the source was not collected. The house rules are in `tools\lib\DashboardRules.ps1`.
## The privacy rule

The authentication-methods feed no longer lands phone numbers, e-mail addresses used as a method, device or key names or the whole method object (a store filled by an older build may still hold them). **No view of this
report reads any of them.** The only columns read of the method table are `UserId`, `MethodType` and `CreatedDateTime` (shown as a date); of the visit table
`UserId` and `State`. `landing-tables.txt` declares only those. A view returns the method type, the tier and a date; no dashboard shows more.

Whether a method is the default is not landed: the collector calls `/users/{id}/authentication/methods`, which does not say which is the default (that is
`/users/{id}/authentication/signInPreferences`, one more call per user). So no view claims to know a default.

Tests (`tests\Test-IdentityReport.ps1`, section G, and `tests\Test-IdentityDashboards.ps1`, D4, which reads every panel and variable query of the generated pages): the SQL text names none of the forbidden columns and
declares only the three method columns; the fixture lands phone numbers, a recovery address, a device name, a key name and a method object, and no value of
any column of any `Identity_` view (on two stores) contains them, and no panel query of the generated pages names such a column or the method table; no view has a column named like a
phone, address, device, number or method id.

## Known limits

- **The default sign-in method is not landed.** "Strongest method is good but the default is still a phone" cannot be told. `Identity_PhoneBesideStrong` lists
  who has a strong method and still has a phone registered; the rule `PHONE-BESIDE-STRONG` is off by default.
- **Guests are not read.** `graph-user-auth-methods` reads enabled members only (the keys query). A guest is Not read, never unprotected, and the Strength page
  counts members only. A guest signs in with the methods of their home tenant.
- **Eligible (PIM) role assignments are not collected**, only active ones; a role held through a group counts only for users that are direct members of the group
  that holds it (groups inside the group are not expanded). A role held by a service principal is not an account of this report.
- **A visit feed reads a part of the users per load.** Tier moves compare only users whose methods were read in both of the two newest complete loads; the
  tier history (`Identity_CounterHistory`, Strength) counts the users each load read, not the tenant, so its line moves with how many users a load reached.
- **Added and removed users are the difference of two loads.** A gap in a load (a failed sweep that is marked complete) would show as removals.
- **Paid or free licence is a guess from the part number** (free, viral, trial, exploratory, developer, preview in the name; an unknown part number counts as paid).
  The licences report has its own class table; this report does not read it.
- **Recorded use is only as good as the usage reports**: they arrive 2 to 8 days after the day they describe (every age is counted to the refresh date of the report, never to today, and `ActivityAsOfUtc` shows it); the mailbox usage report is requested with period D7, and observed: with period D7 the last-activity dates still reach back beyond the period, so the period does not limit them; and a tenant that hides user names in the reports gives dates that cannot be matched to accounts (every column of recorded use is then empty and `Identity_ActivityStatus.Note` names the admin setting to switch off). The sign-in feed (Entra ID P1 or P2) is only a displayed fact now: the Look-up page shows it, nothing else does.
- **Department is the directory attribute as it is**; there is no mapping to organisational units in the report.
- **Cost.** See "Cost" below.

## Cost

Panel queries read the report views, so a panel costs what its view costs. `Identity_User` joins the directory with the methods, sign-in, licence and role
tables once per query; every list view and counter over it pays that cost again, and `Identity_Action` reads it once for all rules. Cost by view, in the engine's own SQLite driver (no timing of a real store is published):

| View | Cost |
|---|---|
| `Identity_Setting`, `Identity_Rule`, `Identity_MethodTier`, `Identity_Role`, `Identity_Exemption` | instant |
| `Identity_Method`, `Identity_Tier`, `Identity_CounterHistory` | fast |
| `Identity_TierPair`, `Identity_TierMatrix`, `Identity_UserChange`, `Identity_TierChange` | a little slower |
| `Identity_User` | slow at large size |
| `Identity_Guest`, `Identity_NoUse`, `Identity_Privileged`, `Identity_PhoneBesideStrong`, `Identity_NoProtection`, `Identity_TierCount` | slow at large size (they read `Identity_User`) |
| `Identity_Counter`, `Identity_GuestDomain`, `Identity_Action` | slowest (a second pass over the result of `Identity_User`) |

**Slow at large size, and why.** Everything built on `Identity_User` is slow on a large directory: the view is one pass over every user joined to
the methods, licences, sign-ins and roles, and SQLite cannot skip the joins a thin view does not use, so each list view, counter and panel pays
that cost again. `Identity_Counter`, `Identity_GuestDomain` and `Identity_Action` add a second pass over that result (a temporary copy and a sort of every user row);
`Identity_Action` also returns a row for every guest with a finding (pending or inactive). The tier-move views
read the method table of two loads. These were rewritten as far as they go; what remains is
the size of the directory. The remedy is a summary table written by the engine after each load (a materialised `Identity_User`), not a different query.
The Overview, Sign-in strength and Guests pages open several of these views at once, so expect them to be slow on a large directory; the dashboards
on a small tenant are instant.

On the demo store no enabled member is in tier None, so the no-protection views are empty there;
the fixture (`tests\IdentityFixture.ps1`) covers them.

## Unverified points (VERIFY ON TENANT)

- That `GET /users/{id}/authentication/methods` answers the type names the tier table expects (`fido2AuthenticationMethod`, `windowsHelloForBusinessAuthenticationMethod`,
  `platformCredentialAuthenticationMethod`, `microsoftAuthenticatorAuthenticationMethod`, `softwareOathAuthenticationMethod`, `hardwareOathAuthenticationMethod`,
  `phoneAuthenticationMethod`, `emailAuthenticationMethod`, `temporaryAccessPassAuthenticationMethod`, `passwordAuthenticationMethod`, and `qrCodePinAuthenticationMethod`)
  and that a passkey in the Authenticator app arrives as `fido2AuthenticationMethod`. A type the table does not know counts as None until it is added to `IdentityMethodTier`.
- That a user's first page of methods always lists the password method, so that a read user with no sign-in factor has `MethodCount` of at least one and tier None.
- That `signInActivity` is empty (not an error) for an account that never signed in, and that the latest of the three times (interactive, non-interactive, successful) is the
  right "last sign-in" to SHOW (it is not used for use or activity).
- That `externalUserState` is `PendingAcceptance` or `Accepted` for guests and empty for members, and that `externalUserStateChangeDateTime` is the date of the last change.
- That a guest's `mail` is the address in the home organisation (the source domain). Without it the domain is read from the user principal name (`name_domain#EXT#@tenant`).
- That `isPrivileged` of a role definition is returned by the roles feed; when it is empty every role counts as privileged.
- That the role feed lists the members of a role-assignable group only through `graph-groups` (direct user members), as `Identity_Role` assumes.
- Grafana rendering of every page (colours, the percent-stacked bars, the hidden key columns, the links from table names).

## Proposals: facts not landed yet, and the public API for each

| Missing fact | Public API | Would give |
|---|---|---|
| Default sign-in method of each user | `GET /users/{id}/authentication/signInPreferences` (`userPreferredMethodForSecondaryAuthentication`), or the registration report `GET /reports/authenticationMethods/userRegistrationDetails` (`userPreferredMethodForSecondaryAuthentication`, `systemPreferredAuthenticationMethods`, `isMfaCapable`, `isPasswordlessCapable`; one call for the whole tenant, paged) | "Strong method, default still a phone"; the registration report also covers guests and disabled accounts in one sweep. |
| Conditional access policies and their exclusions | `GET /identity/conditionalAccess/policies` (`Policy.Read.All`): `conditions.users.excludeUsers`, `excludeGroups`, `excludeRoles`, `grantControls.builtInControls` / `authenticationStrength` | Accounts covered by no policy that requires MFA; an exemption list read from the policies instead of a hand-kept table; accounts excluded from every policy. |
| Method registration and reset events | `GET /auditLogs/directoryAudits?$filter=category eq 'UserManagement' and activityDisplayName eq 'User registered security info'` (and `Admin deleted security info`, `Reset password`) | Time to first strong method, reset hot spots, accounts mid-reset. |
| Invitation details of a guest (who invited, when) | `GET /users/{id}?$select=externalUserState,externalUserStateChangeDateTime` is landed; the inviter is in `directoryAudits` (`Invite external user`, `initiatedBy`) | Guests per inviting user (guests nobody owns), pending-invitation ageing by inviter. |
| Guest access to teams and sites | Teams and groups: `GET /groups/{id}/members` (landed by `graph-groups`, join on `memberId`); sites: `GET /sites/{id}/permissions` or the user information list per site (heavy, partial) | Guest reach score: teams, groups and sites per guest, with last activity. |
| Eligible (PIM) role assignments | `GET /roleManagement/directory/roleEligibilitySchedules` (`RoleEligibilitySchedule.Read.Directory`) | Privileged accounts that can activate a role, not only those that hold one. |
| Daily history of tiers | none: it is the product's own load history (`Identity_CounterHistory`); a daily cadence for the methods feed gives the line its resolution | Tier shares over time, time-to-compliance. |
| Sign-in risk | `GET /identityProtection/riskyUsers` (`IdentityRiskyUser.Read.All`, Entra ID P2) | Findings on accounts at risk with weak protection. |
