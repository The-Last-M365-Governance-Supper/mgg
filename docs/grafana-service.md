# Grafana dashboards: Service health and Message Center

`reports\service\grafana-generated\` holds the 12 Grafana dashboards of the service pack, one per page, over the views of the service report (`reports\service\views.sql`). They are written by `tools\New-MggGrafanaDashboards.ps1` from the page definition `reports\service\service.pages.psd1` (`docs\page-definition.md`); the hand-made pages that were here before are gone. The engine only collects; the dashboards only read views. The pack covers how each Microsoft 365 service is doing now, which incidents and advisories are open and for how long, how often each service had an issue, what happened in one issue, and what the Message Center announces and by when someone must act.

**What was checked.** The generated JSON is byte-identical to what the generator writes from the definition. Every panel query runs on a demo store in every state of its variables, no query names a view twice, the figures that must agree do agree (`tests\pages\service.checks.psd1`), and what each page says when one feed is missing is checked against `tests\pages\service.expected.psd1` (`tests\Test-ServiceDashboards.ps1`, `tests\Test-PlainFiguresHold.ps1`). **Not rendered by this test:** it does not open Grafana; the look of the pages was seen by the page author in a real Grafana on invented data only.

## Requirements

| What | Version | Note |
|---|---|---|
| Grafana | Tested: OSS 13.4 with frser-sqlite-datasource 4.1.3; older versions not tried | Dashboard schema version 39, core panels only (stat, bar chart, donut, table, text). |
| SQLite data source plugin `frser-sqlite-datasource` | 4.1 or later | The only plugin needed. Data source options as in `docs\grafana-licences.md` (read-only, `temp_store(2)`). |
| The service report in the store | `reports\service\views.sql` | `pwsh -NoProfile -File src\Install-MggReport.ps1 -Report service` |
| Feeds | `graph-service-health`, `graph-service-issues`, `graph-service-messages` | Each with at least one complete load. A page whose feed is missing says so. |
| Permissions | `ServiceHealth.Read.All` and `ServiceMessage.Read.All` (Microsoft Graph, application) | Both read-only. They are new permissions of the app registration: add them and grant admin consent. |

## The collectors

The founding rule applies: the collectors land what the service returns and nothing else. No filter, no join, no name lookup. Every
property of the answer is landed, also one the collector does not know by name.

| Feed | Shape, cadence | Call | Landing tables |
|---|---|---|---|
| `graph-service-health` | sweep, 30 minutes | `GET /admin/serviceAnnouncement/healthOverviews` | `Svc_HealthOverview`: one row per service (id, service, status) |
| `graph-service-issues` | sweep, 30 minutes | `GET /admin/serviceAnnouncement/issues` | `Svc_Issue`: one row per issue (title, service, feature, classification, origin, status, impact, resolved, start, end, last change, details as JSON); `Svc_IssuePost`: one row per post of the timeline (issue id, post number, time, type, content type, content) |
| `graph-service-messages` | sweep, 6 hours | `GET /admin/serviceAnnouncement/messages` | `Svc_Message`: one row per message (title, category, severity, major change, action-required date, start, end, last change, services, tags and details as JSON, body content type and body) |

The posts of an issue come inside the issue in the answer; they are a table of their own because a post is a row, not a column. A post
has no id of its own in the answer, so `PostNo` (1, 2, ... in the order given) tells posts of one issue apart.

`graph-service-messages` is also the base of a later Message Center watch pack. This pack only lists the messages; it does not map them
to anything and does not judge them.

## Import

1. **Dashboards** > **New** > **Import**, upload each file of `reports\service\grafana-generated\` (or all 12 through a provisioning folder: `tools\Export-MggDashboardsForProvisioning.ps1`, `grafana\README.md`). The folder is the pack's whole set: the pack is *switched*, there is no `reports\service\grafana` any more, and `src\lib\Mgg.PackDashboards.ps1` reads the generated folder.
2. Pick the SQLite data source in **Data source** on any page; the side menu on the left (the rail of the pack) carries the choice and the filters to the other pages.
3. The uid of a page is `mggp_service_<topic>`; the Overview is `mggp_service_services` and the Action list is `mggp_service_actions`. The pages are rewritten by `tools\New-MggGrafanaDashboards.ps1` from `reports\service\service.pages.psd1`; do not edit the JSON by hand (`docs\page-definition.md`).

## Filters

`ds` (Data source) is on every page. A filter is a variable that a page lists in the table below; "All" is a marker value, not a list of every id. A file page (the page of one room, one issue, one workspace) shows nothing until one thing is chosen.

- `Issue`: Title = Issue; View = Svc_Incident; Key = IssueId; Label = Title; Search = True
- `Message`: Title = Message; View = Svc_MessageList; Key = MessageId; Label = Title; Search = True

## The pages

Each page has its question as its description, a **Data as of** panel in its head (the oldest last complete load of the feeds the page reads), and the side menu. **Pages with a time axis open on the last 90 days when they are opened directly**; the link in the side menu opens them on the dates the data covers. 12 pages:

| Page | Uid | Question | Filters |
|---|---|---|---|
| 1 Overview | `mggp_service_services` | What Microsoft says is broken now, and what needs doing by a date | none |
| 2 Action list | `mggp_service_actions` | What needs doing now, most urgent first | none |
| 3 Incidents | `mggp_service_incidents` | Which incidents are open, for how long, and where | none |
| 4 Advisories | `mggp_service_advisories` | Which advisories are open, and for which services | none |
| 5 Messages due | `mggp_service_messages-due` | Which Message Center posts need doing by a date, and how soon | none |
| 6 Major changes | `mggp_service_major-changes` | Which major changes are announced, and which of them ask for something | none |
| 7 History | `mggp_service_history` | How often each service had an incident or an advisory | none |
| 8 Indicators | `mggp_service_indicators` | Which rules stand behind the action list, and which settings they use | none |
| 9 About | `mggp_service_data-age` | How old the data is, and what the report cannot see | none |
| 10 Export | `mggp_service_export` | The lists of the pack to take away | none |
| 11 Incident file (hidden: reached by a link) | `mggp_service_incident-file` | Everything about one issue | Issue |
| 12 Message file (hidden: reached by a link) | `mggp_service_message-file` | Everything about one Message Center post | Message |

What each page shows (the titles are those of the page; the long lists are cut):

- **1 Overview.** a verdict strip (the engine's sentence). 12 tiles: Services; Interrupted now; Degraded now; Operational; State not known; Services with a problem now; Open findings; .... 3 charts: Services by state; Open issues by service and kind; Posts that are current, by how soon. 2 tables: Services now, a problem first; What is due soon.
- **2 Action list.** a verdict strip (the engine's sentence). 12 tiles: Open findings; Priority 1; Priority 2; Priority 3; A service is interrupted now; A service is degraded now; An incident has been open for days; .... 2 charts: Findings by kind of object and priority; Findings by rule. 1 tables: Open findings, most urgent first.
- **3 Incidents.** a verdict strip (the engine's sentence). 7 tiles: Open incidents; Incidents in the feed; Resolved incidents; Longest open incident, days; Services with an open incident; Services with any incident in the feed; Open for days, a finding. 2 charts: Open incidents by service; Incidents in the feed by feature. 2 tables: Open incidents, longest first; Resolved incidents, newest first.
- **4 Advisories.** a verdict strip (the engine's sentence). 6 tiles: Open advisories; Advisories in the feed; Resolved advisories; Longest open advisory, days; Services with an open advisory; Services with any advisory in the feed. 2 charts: Open advisories by service; Advisories in the feed by feature. 2 tables: Open advisories, longest first; Resolved advisories, newest first.
- **5 Messages due.** a verdict strip (the engine's sentence). 8 tiles: Posts that are current; Need action soon; Action date has passed; Action date later; No action date; Posts in the Message Center; Posts that have ended; .... 5 charts: Current posts by how soon; Posts that need action soon, by category; Posts that need action soon, by service; All posts, by category; All posts, by service. 3 tables: Due soon, nearest date first; The action date has passed, most recent first; Later, nearest date first.
- **6 Major changes.** a verdict strip (the engine's sentence). 4 tiles: Major changes announced; With an action date; Major changes that need action soon; Critical or high severity. 3 charts: Major changes by category; Major changes by severity; Major changes by service. 1 tables: Major changes, newest first.
- **7 History.** a verdict strip (the engine's sentence). 8 tiles: Issues seen in all; Incidents seen; Advisories seen; Services with an issue; Issues of no kind given; Oldest start; Newest start; .... 2 charts: Issues by service and kind; Issues by kind. 1 tables: Issues seen, newest first.
- **8 Indicators.** 11 tiles: Rules; Rules that are on; Rules only observed; Rules that are off; Window for an action date, days; An incident is open long from, days; History looks back, days; .... 1 charts: Rules by what the engine could say. 1 tables: The rules behind the action list.
- **9 About.** a verdict strip (the engine's sentence). 4 tiles: Sources not fresh; Sources of this pack; Data date; Setup tables filled. 3 tables: Data as of, per source; Setup of this pack; The data date.
- **10 Export.** 4 tables: Services, one row each; Issues, one row each; Messages, one row each; Open findings, one row each.
- **11 Incident file.** 3 tiles: Open days; Posts in the timeline; Findings for this issue. 3 tables: The issue; Timeline; Findings for this issue.
- **12 Message file.** 3 tiles: Days to the action date; Services named; Findings for this post. 2 tables: The post; Findings for this post.

A figure rests on the feeds of the view it reads (`Mgg_ViewBasis`, `Mgg_ViewFeedState`). When a feed is missing the page says short words ("Not collected") for a figure that rests wholly on it, carries the mark "partial" on a figure that rests on it in part, and a table or chart says "not collected" or "partly collected" in its title (`docs\reports.md`, "What a figure rests on"). `tests\Test-PlainFiguresHold.ps1` checks that a figure shown plain never changes when a feed is made missing.

## What a reader of the hand-made pages loses

- **Fixed colours:** the hand-made pages gave each category its own colour on every page (tiers, kinds, access paths, states of use, service states). The generated pages use the neutral blue for bars and the state colour only for states (see Colours).
- Compared with the three hand-made pages: 19 items are covered, 3 partly, 2 are missing.
- **Needs a page or format feature:** the other issues of the same service (a file page with a service filter), and a page that lists every message with filters and a text search (a text-search filter).
- **Differs:** the hand-made bar of issues by service counted the last 90 days; the generated one counts the whole history.
- **Row cap:** tables show 50 rows; the hand-made ones showed 100 to 200.


## Views and rules

All views are in `reports\service\views.sql`; the comment above each is its rule.

| View | One row per | Rule |
|---|---|---|
| `Svc_Setting` | store (one row) | `ActionDays` (default 14), `LongOpenDays` (default 3), `HistoryDays` (default 90) from the setup table `ServiceSetting`. |
| `Svc_Rule` | rule | The five rules of `Svc_Action`, with default priority and the state after the setup table `ServiceRule` (Rule, Enabled, Priority). |
| `Svc_Service` | service | Status as the service gave it, and a State made from it: Operational, Degraded, Interrupted or Unknown (below); open issues, incidents, advisories and the longest open. |
| `Svc_Incident` | issue | The issue with Kind (Incident, Advisory), IsOpen, days open (or lasted), number of posts. |
| `Svc_Post` | post | The timeline: the issue's title and service, post number, time, type, content type and the text as it came (often HTML). |
| `Svc_IssueHistory` | issue ever seen | The newest row of every issue in any complete load, also an issue the service no longer lists; for counting incidents over time. |
| `Svc_MessageList` | message | Category and severity in words, major change, action-required date and days to it, a band (Due soon, Past, Later, No action date), whether it has ended, services and tags as text. No body. |
| `Svc_MessageService` | message and service | One row per service a message names (a message with no service has one row, "No service named"): the view to count and filter by service. |
| `Svc_Action` | finding | The contract view: Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo. |

**State of a service.** Operational: `serviceOperational`, `serviceRestored`, `postIncidentReviewPublished`, `falsePositive`, `resolved`,
`resolvedExternal`. Interrupted: `serviceInterruption`. Unknown: no status. Everything else is Degraded (`serviceDegradation`,
`investigating`, `restoringService`, `verifyingService`, `extendedRecovery`, `investigationSuspended`, `mitigated`, `mitigatedExternal`,
`confirmed`, `reported`), so a status the pack has not seen before is never read as good. The Status column always shows the text as
given.

**The findings (`Svc_Action`).**

| Rule | Default priority | Finding | What to do |
|---|---|---|---|
| `SVC-INTERRUPTED` | 1 high | A service is interrupted now | Open the service health page, tell the people it affects, follow the issue until it is resolved. |
| `SVC-DEGRADED` | 2 medium | A service is degraded now | Read the open issues of the service and tell the people it affects if it is more than a slow-down. |
| `ISSUE-LONG` | 2 | An incident has been open for `LongOpenDays` days or more (advisories do not count) | Read the issue, check for a workaround, say how long it may last. |
| `MSG-ACTION` | 2 | A message's action-required date is today or within `ActionDays` days (a date that has passed is not a finding) | Do what the message asks before its date, or plan who does. |
| `MSG-MAJOR` | 3 low | A message is marked as a major change and has not ended | Decide who is affected and plan the change. |

**No ownership view.** The pack gives `Svc_Action` and no `Svc_Ownership`: a service, an issue or a Message Center post has no owner in
the tenant, so there is nobody to name and nothing for the home page to join per person. The home page still joins the findings of this pack
through the contract (docs\reports.md, "Joining the home page"); it has no per-person part for it.

## Kept results

None. The data is small (one row per service, one per issue and message), so every view reads fast.
`reports\service\kept.txt` says so.

## Setup tables

| Table | Columns | Use |
|---|---|---|
| `ServiceSetting` | Setting, Value | `ActionDays`, `LongOpenDays`, `HistoryDays`. Example: `reports\service\setup-tables\ServiceSetting.example.csv`. |
| `ServiceRule` | Rule, Enabled, Priority | Switch a rule off (Enabled 0, false, no, off) or give it another priority (1, 2, 3). No row means the default; an unknown rule or value changes nothing. Example: `reports\service\setup-tables\ServiceRule.example.csv`. |

Load them as described in `docs\setup-tables.md`.

## Colours

The generated pages take every colour from `tools\lib\PageDefTheme.ps1`; the page definition names states, never colours. Good `#0aac23`, needs a look `#fbb315`, failing `#dc3c3d`, neutral `#2370cd`, no data `#a3a3a3`. A bar chart has one neutral colour; a chart whose series are states takes the colour of each state. A card is green at 0 and amber or red from 1 only where the definition calls the figure a status; a count that is not a status is neutral. The fixed colour of each category that the hand-made pages used (tiers, kinds, access paths, states of use) is not carried over: see "What a reader of the hand-made pages loses".

Empty panels say why, in words and not in a number: a tile says short words ("Not collected", "nothing matches", "nothing chosen"), a table or chart with no rows says "nothing to show" and its title or the line under it says whether the source was not collected. The house rules are in `tools\lib\DashboardRules.ps1`.
## What the pages do not show (known limits)

- **History is what the loads saw.** Microsoft keeps a limited history of issues (how long is not confirmed, see below). The History page counts every issue any complete load has seen (the hand-made chart counted the last 90 days), so it can reach further back than the service's own list only once the pack
  has been running that long.
- **Posts are shown as written.** A service often writes HTML; the timeline shows the text with its tags. The body of a Message Center post
  is landed (`Svc_Message.bodyContent`) and not shown in the list.
- **No assessment of the messages.** The list does not say which message matters to your tenant. That is left to a later pack.
- **The per-user state of a message** (read, dismissed, archived: `viewPoint`) is a property of a signed-in person and is not expected for
  an application; if it comes back it is landed as it is.
- **A service name is the join key** between issues and the service list (the same text in both feeds, compared without case). A service
  that has an issue but no health row still appears in the issue views and the history chart, but not in the All services table.

## Unverified points (VERIFY ON TENANT)

- That the application permissions `ServiceHealth.Read.All` and `ServiceMessage.Read.All` are enough for the three calls.
- That the property names and value sets are as documented (all three collectors list them in their headers).
- That the posts come inline in each issue; if not, a call per issue is needed.
- How far back the issues list goes, the page size of issues and messages (no `$top` is sent; the next link is followed), and which
  status values the health overview shows.
- That `viewPoint` of a message is absent or empty for an application.
