# What you get

For a manager or service owner who will not run the software and wants to know, in about ten minutes, what it gives the organisation and what it asks in return. It holds no commands. The people who install and run it use the [README](../README.md).

## What it is

Moises Governance Grid (MGG) is a collector for Microsoft 365 governance data. It reads inventory, licence, application, mailbox, room and SharePoint settings from the tenant, stores them in one file on one Windows machine, and lets a person look at them through dashboards (Grafana), spreadsheets or Power BI. On top of the data sit report packs: ready-made lists of findings, each saying what is wrong and what to do about it.

**Findings have a memory.** A finding is not only a line on a list that appears and disappears. The engine remembers when it was first seen, how long it has been open, when it was fixed and whether it came back, so a report can say "open for 41 days", show how many were fixed this month and how long fixing takes, and a notification can tell what is new. A finding goes away only when fresh data no longer shows it, never by a click. Three things follow. A new rule can run quietly first (observe mode): its findings are counted and shown, but they are not on the list of things to do until you decide they should be. A finding that is accepted on purpose (an exception, with a reason, the person who approved it and an end date) leaves the list of things to do, stays visible, and comes back by itself when the end date has passed. And the engine does not trust a bad moment: when the data is old, or when the list of findings suddenly grows or empties by a large amount, it keeps the memory as it was and says so, until fresh data or an operator confirms it.

## What it does not do

- It changes no data in the tenant. Every collector only reads. By default nothing is sent; an optional sender, off until you configure it, can send notification mail from one mailbox you name, and cannot read mail (`docs\notifications.md`). The code refuses any other kind of request, with one read-only exception (Microsoft offers the room free/busy query only as a POST, and it changes nothing), and a test checks this ([security assessment](security-assessment.md), section 1).
- It does not read mail, files, chats, or the subject, body or attendees of a calendar entry. It reads who can reach a mailbox and how large it is, not what is in it ([low-level design](low-level-design.md), decision 14).
- It is not a compliance product. It does not enforce a policy, hold evidence, or certify anything.
- It does not fix anything by itself. A finding names an action; a person takes it in the Microsoft 365 admin tools.

## The report packs

Twelve packs ship. Each answers a set of questions and, for most, produces an action list. [status.md](status.md) says which feeds have run on a tenant and which are preview (tested only against recorded or faked answers). A pack is only as proven as its feeds, and no person has yet checked any pack's views against a tenant. The dashboards have not been looked at in Grafana, except one page of the licences pack. 75 feeds collect the data ([feeds.md](feeds.md)): 23 have run on a tenant and 52 are preview; some feeds, the ones listed as read by no pack in feeds.md, are collected and exported but no shipped report reads them yet.

### Home

**Questions it answers**

- What needs doing across every pack that is installed, most urgent first?
- Is the data fresh, and was everything collected that should have been?
- Which results are out of date or failed to build?
- Who owns what?
- Who has left the organisation and still owns something?

**What you can act on.** The home pack joins the action lists and ownership lists of the other packs into one list (`Mgg_Action`). It adds no findings of its own. The leaver list names people whose accounts are gone or disabled and who still own objects, those who are the only owner first.

**What it cannot tell you.** It knows only the packs that are installed. Where a pack cannot tell the state of an owner, the field is empty; the apps pack, for example, can say Disabled or Active but never Gone or Guest. It is preview as far as any pack it reads is.

### Licences

**Questions it answers**

- Which paid licences sit on accounts that can no longer use them?
- Of those, which are safe to take back, and which need a look first?
- What does a seat cost per unit, and what would taking back the safe ones save per year?
- How long will the unused pool last at the current rate of use?
- Which users hold licences that differ from the agreed baseline, or two licences of one family?

**What you can act on.** `Licence_Action` lists each finding with a rule, a priority and a sentence on what to do. The reclaim list separates "Certain" (disabled account with no mailbox at all: remove the licence) from "Check first" (a mailbox with data, or one that could not be checked) and from room and equipment accounts, which are never a reclaim. Accounts on the do-not-delete list are shown as "Kept" and are not counted as a saving; the list itself is checked by its own rules (past review date, account no longer found, entity changed, no review date for too long).

**What it cannot tell you**

- Retention-policy holds, in-place holds and eDiscovery holds on a mailbox are not collected. Only litigation hold is. Every "Check first" row says so.
- Whether the licence an account holds really includes the Exchange plan a large shared mailbox needs is not checked.
- Prices come from a file the organisation keeps. A licence with no price shows an empty price, never zero.
- The run-out date is a straight line through the pool at each load, not a forecast of purchases or leavers. With less than 14 days of history (the default) it gives no figure.
- Preview feeds: `exo-mailbox-statistics`, `graph-licensing-groups`, `graph-user-licenses`, `graph-user-signin-activity`.

### Apps

**Questions it answers**

- Which application registrations and service principals hold powerful permissions or directory roles?
- Which have no owner, or only owners whose accounts are disabled?
- Which credentials have expired, expire within 30 days, never expire or live very long?
- Which apps has nobody signed in to for a long time?
- Does an application of another tenant hold high-privilege permissions here?

**What you can act on.** `App_Action` has one row per finding with a priority and a sentence. A finding that the organisation has looked at and accepts can be recorded in the expected list (who decided, when, why); it then leaves `App_Action` and appears in `App_Accepted`.

**What it cannot tell you.** Eligible (PIM) role assignments, federated credentials and consent operations are not collected. The "unused" rules say nothing without sign-in data, and the owner rules say nothing for an object whose owners have not yet been read. The sign-in feed uses a Microsoft Graph beta endpoint, which Microsoft does not support for production use. All feeds of this pack have run on a tenant.

### Mailboxes

**Questions it answers**

- Who can open, send as or send on behalf of which mailboxes?
- Which people can reach the most mailboxes?
- Which access entries point at deleted, disabled, unknown or outside accounts?
- Which shared mailboxes has nobody got access to, or nobody uses?
- Which mailboxes are unused or nearly full, and which folders are shared with everyone or with outsiders?

**What you can act on.** This pack has no action list that feeds the home page. Its dashboards carry clean-up tables (orphaned and outside trustees, shared mailboxes without delegates, near-quota mailboxes, anonymous folder sharing) and a change log of access gained and lost between the two newest loads.

**What it cannot tell you.** Full Access is read for shared, room, equipment and scheduling mailboxes only; for an ordinary user mailbox it is shown as not read, never as zero. Groups that hold access are not expanded. Preview feeds: `exo-mailbox-permissions`, `exo-mailbox-statistics`.

### Identity

**Questions it answers**

- Which privileged accounts sign in with something weaker than the strongest method?
- Which enabled accounts have no sign-in protection and no recorded reason?
- Which guests have no use recorded, never accepted the invitation, come from a domain nobody approved, or are disabled but still present?
- Which accounts show no recent use of the licensed services, as Microsoft's usage report records it, and still hold a paid licence?

**What you can act on.** `Identity_Action` rows, with a rule, a priority and a sentence. An exemption (an account allowed to have no protection) is recorded in a file with a reason and an end date; when it ends, the finding returns. Two rules, for phones as a strongest method and for a phone beside a strong method, are off until switched on.

**What it cannot tell you.** Whether a person works: it reports whether the licensed services are used, as the usage reports record it (days late, and only what Microsoft 365 sees). The last sign-in date is shown but never decides anything. The default sign-in method is not collected. Guests are not read for sign-in methods; a guest is "not read", never "unprotected". Eligible (PIM) role assignments are not collected. Sign-in activity needs Entra ID P1 or P2; without it nobody is called inactive. Whether a licence is paid is a guess from its part number. All three feeds this pack depends on for methods, licences and sign-in activity are preview.

### Sites

**Questions it answers**

- Which SharePoint sites have no owner, or only owners who are gone or disabled?
- Which sites give a role to Everyone, or are more open than the tenant default?
- Which sites are inactive and large, or near their storage limit?
- Which sites remain after their Microsoft 365 group was deleted?
- Which sites are locked, read-only or have no classification?

**What you can act on.** `Site_Action` rows with a rule, priority and sentence. Rules can be switched off or re-prioritised in a file the organisation owns.

**What it cannot tell you.** Site members and visitors, site groups and sharing links are not collected; only owners and administrators, and who holds a role on the root web. Personal (OneDrive) sites are listed but their owners are not scanned. Storage and activity need the SharePoint usage report feed, which is preview, as are `spo-site-owners` and `spo-site-web`. Six site feeds ask for the permission `Sites.FullControl.All`, which is broader than the reading they do (see the security assessment, section 9); a tenant that does not accept this leaves those six feeds out.

### Groups

**Questions it answers**

- Which groups have no owner, or only disabled owners?
- Which public Microsoft 365 groups hold guests?
- Which groups are empty, or empty and ownerless?
- Which groups contain each other, or are nested very deep?
- Which members does the directory not know?

**What you can act on.** `Group_Action` rows with a rule, priority and sentence.

**What it cannot tell you.** Group expiry and last activity are not collected, so "never used" and "expires soon" are not findings. Membership counts are direct members; nesting is followed only on the membership and person pages. A group not yet read for owners is "not read yet", never ownerless. The change log covers one load only. All feeds of this pack have run on a tenant.

### Rooms

**Questions it answers**

- Which rooms lack a capacity, building, floor, city or country?
- Which rooms nobody can book, or whose booking requests have no approver?
- Which rooms accept double bookings, or have a very wide booking window?
- Which rooms were never booked, or are booked very little?
- Which room accounts hold a licence a room does not need?

**What you can act on.** `Room_Action` rows with a rule, priority and sentence.

**What it cannot tell you.** Utilisation comes from free/busy only: no subjects, organisers or attendees. Approvers are matched by name; a group used as approver shows as not found. Time zones are fixed offsets and daylight saving is not followed. No Teams device data and no call activity. Location checks need the Places directory to be set up. Every feed this pack reads about rooms is preview: `graph-places`, `graph-room-schedule`, `exo-calendar-processing`, `exo-mailbox-permissions` and `graph-user-licenses`. Treat the whole pack as preview.

### Retention

**Questions it answers**

- How much storage do the Preservation Hold libraries of SharePoint sites hold, and on which sites?
- How much of it is old versions?
- When will it be released under the retention the organisation believes is in force?
- What would be released, and when, under a different retention period?
- Did every site get looked at, and which failed?

**What you can act on.** `Retention_Action` rows: a site that holds more preserved than live content, held content that no retention row ever releases, a site where versions are most of the held bytes, and a what-if scenario that would free much more than the policy in force. The what-if scenarios are material to take to the people who decide retention.

**What it cannot tell you.** The retention in force is not read from the tenant. The organisation describes it in a setup table, and the report computes from that description. Disposition review, eDiscovery holds and other retention that also applies are unknown to it. Retention-policy holds on mailboxes are not collected (see Licences). The collector has not run on any tenant: `spo-site-preservation-hold` and the usage report feed are preview, and several details of the library's fields are still marked as unverified.

### Power BI

**Questions it answers**

- Which reports, dashboards and datasets are published to the web, open to the internet without signing in?
- Which are shared by a link with the whole organisation (an internal link)? The two lists are never mixed: each has its own view, and the exposure view says `Internet` or `Organisation` on every row.
- Who owns the link (the person who made it), and is that person still an active member, disabled, a guest, or no longer in the directory? The identifier comes first; the mail can be absent for a guest, a deleted account or a service principal.
- In which workspace and on which capacity does the item sit, and since when has it been seen exposed? An item the scan cannot place says "Workspace not scanned", never a guess.
- Which workspaces have no active owner (no Admin, or every Admin disabled or gone), personal workspaces included as their own kind?

**What you can act on.** `PowerBi_Action` rows for five rules: content published to the web (priority 1), content shared with the whole organisation (3), published content whose link owner is disabled, gone or a guest (1), the same for an organisation link (2), and a workspace with no active owner (2). `PowerBi_Ownership` gives the link owner as the person of the link and the Admin people of each workspace to the home page.

**What it cannot tell you.** The link owner is the owner of an object (the link); the pack says nothing about who opened what, and the scan is not a usage source. The scan keeps no lineage, schema or expressions. Dashboards, dataflows and anything in a workspace the scan did not reach are listed as exposed but not placed. A classic workspace returns no users and is not judged for owners. A run that is not complete (a scan group that kept failing, a list that came back empty) is not shown: the previous complete data stays, and the feed says why in its load. All four feeds (`powerbi-published-to-web`, `powerbi-shared-to-org`, `powerbi-scan`, `powerbi-capacities`) are preview, written from Microsoft Learn and tested only against faked answers. One page for the four: [collectors\powerbi-feeds.md](collectors/powerbi-feeds.md).
### Service

**Questions it answers**

- Is any Microsoft 365 service interrupted or degraded now?
- Which incidents and advisories are open, and for how many days?
- Which Message Center posts need action soon, and which announce a major change?

**What you can act on.** `Svc_Action` rows for five rules: a service interrupted now, a service degraded now, an incident open for days, a message that needs action soon, a major change announced.

**What it cannot tell you.** It lists Message Center posts; it does not judge which matter to this tenant. The Message Center feed (`graph-service-messages`) is preview; health and issues have run on a tenant.

### Copilot

MGG counts licences; it is not an HR tool. This pack says whether a Microsoft 365 Copilot seat is used, according to Microsoft's usage report, and what an unused seat costs. It does not measure people.

**Questions it answers**

- How many Copilot seats are there, and how many show a recorded use in Microsoft's usage report?
- How many were never used, and what do the seats without recent use cost per year?
- Does Microsoft's own per-app count agree with the seats?

**What you can act on.** `Copilot_Action` rows for two rules, a seat never used and a seat without recent use. Both are "check first": the person may be on leave or new, so the text says to ask before taking the seat back.

**What it cannot tell you.** Anything about a person's work: the pack shows no count of prompts or active days per person, and an entity with fewer than five seats shows no breakdown. Microsoft's reports are days behind, so every state is measured against the report's own date, not today's. If the tenant conceals user names in its reports, the seats cannot be matched and read "Not known". Needs the licence feeds (`graph-licenses`, `graph-user-licenses`, `graph-users`), not the licences pack; the three report feeds are preview (built, not yet run against a tenant).

## What an owner receives

A notification is one mail per person or unit: what is open on what they own, highest priority first, with what to do, how long it has been open and which notice this is; the data's date; and the line \"Signals, not proof.\" Nothing is sent to a person with nothing to do; a unit nobody can be written to is listed for the governance team. A unit's focal point gets the unit's items; the governance team gets the overview, what stepped up, what is held and what closed. **Delivery is the organisation's:** MGG builds the mails as files (an `.eml`, an `.html` and a `.json` envelope per mail); the organisation's own mail tool sends them, or the optional Graph sender does, from one mailbox, if the organisation sets it up (separate app registration, restricted to that mailbox, test mode first).

## Asking the store

- An AI assistant that speaks MCP can ask the store questions (`docs\ask.md`): which licences can be taken back, what a person owns, which applications have no owner, how old the data is, who to go to first. It reads named views only, read-only, and every answer says where it comes from. It is off until the operator switches it on. **What it returns leaves this machine if the assistant is hosted elsewhere.**
- An organisation can examine the assistant it uses with a set of questions whose right answers are known (`docs\ask.md`, "Examining an assistant"); no assistant has been examined yet.
- It does not write SQL, read files, call the tenant or add figures that are not additive. It ranks units and people only by a stated rule, and keeps what nobody is responsible for apart from named units.

## What the organisation needs to provide

- One Windows machine with PowerShell 7.4 or later and outbound HTTPS to Microsoft 365. It stays on while collecting; a dedicated account that no person signs in with is recommended.
- One Entra app registration with a certificate and read-only application permissions, only for the feeds that will be run. An administrator must grant consent. The product never creates the app registration and never writes to the tenant.
- A person who owns the rules. The packs work with defaults, but meaningful results need decisions kept in setup tables (plain CSV files): which licences are paid, what a seat costs, which accounts are exempt, which rules are on, how departments map to organisational units. See [setup-tables.md](setup-tables.md).
- For Exchange feeds, the `ExchangeOnlineManagement` module installed on that machine.
- Grafana 11 or later with the SQLite data source plugin, if dashboards are wanted. Spreadsheet and Power BI users read exports instead.

## What it costs to run

The software is free (Apache License 2.0). It needs no database server and no licence. The cost is people's time: setting up the app registration and consent once, and deciding the rules and lists, which is the larger part. A first full collection from a large tenant can take a long time, because the runner waits as Microsoft's services ask it to and works one call at a time ([throttling.md](throttling.md); [low-level design](low-level-design.md), decision 2).

## Reading "signals, not proof"

A finding is a signal built from data collected at one moment, by rules that are written down and can be changed. It is a reason to look, not a verdict.

- Data is as old as its last load. Every dashboard page shows a "Data as of" card; read it before acting.
- Silence is not clean. A rule that has no data says so; a source that has not been read is shown as "not read" or "not collected", not as zero. A feed marked preview has not been checked against a tenant.
- "Check first" means exactly that. The licence reclaim list separates what is certain from what needs a person.
- Rules are defaults. Priorities and on/off are the organisation's choice, kept in a file.

## Where decisions are recorded

Decisions live in the setup tables, which are CSV files owned by the organisation:

- The do-not-delete list records, per account, the reason, a reference, who decided, when, and a review date. The licences pack flags entries past their review date, entries whose account no longer exists, entries with no review date or reference, and entries whose entity changed.
- The accepted list of the apps pack records the application, the rule, the reason, who decided and when.
- Entity exceptions record who decided and when; identity exemptions record a reason and an end date.

A setup table holds what the file says now; it keeps no history. The organisation keeps dated copies of the files if it wants one. The console also writes a line to its log for every setting changed from it.

## Limits of the SQLite store that ships

- One runner works on one SQLite file at a time, so collectors run one after another. For a very large tenant this, not the amount of data, is the limit. Running several collectors at once needs a server database behind the store seam, and only the SQLite provider is in this repository ([low-level design](low-level-design.md), decisions 8, 13 and 17).
- Size and speed. MGG runs on SQLite at any size. Up to about 5,000 mailboxes (the demo store at scale 2) it is quick: every view reads in seconds and the notifier builds all its mails in about a minute. Beyond that it keeps working and gets slower, most of all the views that join several large tables while a collection is writing. A large tenant that wants speed needs a server store, which is not part of this edition. The tables below say how slow; they promise no time at a large size.

  Measured by an independent tester on the demo store, release candidate 7, before the speed fixes of this release. These figures were not measured on a dedicated server but on a single laptop (Intel Core i7, 32 GB of memory) while it was processing its daily tasks, which included a local AI model and heavy network traffic, so read them as a conservative bound.

  | Demo scale | People (about) | All views read, once each | Views over the 120 s limit | Demo build |
  |---|---|---|---|---|
  | 1 | 2,500 | 6.7 s | 0 | 321 s |
  | 5 | 12,500 | 96 s | 0 | 1,036 s |
  | 10 | 25,000 | 420 s | 2 | 2,772 s |
  | 20 | 50,000 | 660 s | 3 | 6,308 s |

  Measured on the build host of this release (a server that was doing no other work, invented data, a full read of each of the 370 views and of the ten shipped notification definitions, before and after the fixes of this release: an index on the person lookup, no per-row search in the notifier views, and one grouping pass in the notifier):

  | Demo scale | People (about) | All views read, before | All views read, after | Slowest view, before | Slowest view, after | Ten notifications built, before | Ten notifications built, after |
  |---|---|---|---|---|---|---|---|
  | 1 | 2,500 | 7.5 s | 4.2 s | 1.5 s | 0.3 s | n/a | n/a |
  | 2 | 5,000 | 24 s | 7.9 s | 6.5 s | 0.7 s | 177 s | 64 s |
  | 5 | 12,500 | 108 s | 17 s | 41 s | 1.6 s | over 5 min for one of the ten | not measured |

- The engine's own SQLite driver (`lib\sqlite`, SQLite 3.46.1) must not move to a 3.54.x build until the view-expansion defect of that version is fixed upstream: 3.54.x expands every common table expression and view again at every mention and refuses a statement that reaches its budget ("VIEWs and/or subqueries nested too deep"). The Grafana SQLite data source brings its own 3.54.1, so every reader-facing view is written to pass it (read each input once; `tools\Test-MggViewsOnSqlite.ps1`, also with `-Twice`), but the engine's driver, which builds the kept tables and runs the installers, stays where it is. A driver update is a decision made after that check passes on the new version and the defect is reported fixed.
- The store is not encrypted by the product. Protect the file and the folder like the data they hold.
- The console listens on the local machine only and has no user accounts. Anyone who can log on to that machine can use it.
- Windows is the documented host. Only one tenant has been tried so far, so assumptions may show up elsewhere.

## Trying it without a tenant

The demo store is a complete world of invented data (tenant contoso), with every pack installed. It needs no app registration, no certificate and no tenant, and it can never collect: the console says so and refuses. Building it takes 5 to 8 minutes. The README section "See it in about 15 minutes" gives the steps, [demo-store.md](demo-store.md) says what is in it, and `grafana\README.md` shows how to put the dashboards on top of it. Ask whoever installs it to show the console's Pipeline page and a dashboard.
