# `graph-app-token-issues`

Application token issues per day: how often, per application, per credential type, a token was issued to an application (or managed identity), aggregated while reading, without keeping the single events. Optional; built and tested offline, **not yet run against a tenant**. Endpoint not yet seen on a tenant: the points marked `VERIFY ON TENANT` in the file are open.

| | |
|---|---|
| Shape | delta, daily (`cadenceMinutes: 1440`); the cursor is the feed state (see "Window and state") |
| Connector | `graph`, **beta** address (absolute URL on the connector's host) |
| File | [collectors\graph-app-token-issues.ps1](../../collectors/graph-app-token-issues.ps1) |
| Tables | `Entra_AppTokenIssueDay`, `Entra_AppTokenIssueRead` |
| Declared indexes | `Entra_AppTokenIssueDay(AppId)`, `Entra_AppTokenIssueDay(ServicePrincipalId)`, `Entra_AppTokenIssueDay(Day)`, `Entra_AppTokenIssueRead(Day)` |
| Permission | Microsoft Graph `AuditLog.Read.All` (application, read-only); Microsoft Entra ID P1 or P2 |
| Status | Preview: offline tests only (optional) ([status.md](../status.md)) |

## Why aggregated, and what is not stored

The question a report asks is "is this credential used, how, and does it work", not "what happened at 14:03:07". On a large tenant the service principal sign-in log holds a very large number of events a day, almost all of them the same application with the same credential type getting a token again. Landing every event would make the store large and slow and would add nothing to the answer. So the collector counts while it reads: one dictionary entry per day, application, service principal, resource, credential type, Conditional Access status and error code, with the count and the first and last time of the day. **Single events are not kept**, anywhere (the file holds no list of events; a test asserts the design).

Not requested from Graph (`$select` names only the fields below), therefore never in memory and never landed: user names, user ids, IP addresses, locations, devices, user agents, correlation ids, applied policies, sign-in identifiers. Only application events are read (`servicePrincipal`, and `managedIdentity` unless `eventTypes` says otherwise); a user event type in the setting is refused.

## Endpoint (checked against the documentation on 2026-12-24)

`GET https://graph.microsoft.com/beta/auditLogs/signIns?$filter=createdDateTime ge <midnight> and createdDateTime le <next midnight> and signInEventTypes/any(t: t eq 'servicePrincipal')&$top=1000&$select=createdDateTime,appId,servicePrincipalId,resourceId,resourceDisplayName,clientCredentialType,conditionalAccessStatus,status`, and the same with `'managedIdentity'`.

What the documentation confirmed, and what it changed against the brief:

- **Version.** The service principal and managed identity event types are shown only with the **beta** address in the documentation (the "List signIns" page, beta view: "To request service principal sign-ins: GET https://graph.microsoft.com/beta/auditLogs/signIns?$filter=... signInEventTypes/any(t: t eq 'servicePrincipal')"). The v1.0 view of the page exists; this collector does not use it because the documentation does not show these event types there. Beta is not supported by Microsoft for production (security-assessment.md section 9, item 9).
- **Event types.** `signInEventTypes` accepts `interactiveUser`, `nonInteractiveUser`, `servicePrincipal`, `managedIdentity`; **without an explicit filter only interactive user sign-ins are returned**. The resource page says that the filter for getting **user and service principal event types together is not supported**, so each type is read as its own series of calls (the example that lists all four types with `or` exists on the page but contradicts that sentence; not relied on).
- **Permission.** `AuditLog.Read.All`, application, the only (least and highest) privileged application permission listed. Applied Conditional Access policy details need `Policy.Read.All` or similar; they are not requested, only the status.
- **Page size.** Maximum and default 1,000 objects; the collector asks for the maximum (`$top=1000`, setting `pageSize`). Newest first by default.
- **Filter.** `createdDateTime` supports `eq`, `le`, `ge` (no `lt`): the day is asked as `ge` midnight and `le` the next midnight, and an event at the next midnight is dropped by the collector (it belongs to the next day; a test covers it). The documentation advises always filtering by a time range to avoid timeouts.
- **Retention.** Sign-in logs: 7 days with Entra ID Free, 30 days with P1 and P2 (Microsoft Entra data retention page). Downloading sign-in logs with the Graph API needs P1 or P2 (signIn resource page). The collector never asks for a day older than `retentionDays` (default 30, window start = today minus 29 days).
- **Credential type.** `clientCredentialType`: `none`, `clientSecret`, `clientAssertion`, `federatedIdentityCredential`, `managedIdentity`, `certificate`, `unknownFutureValue`. Landed as the log reports it. The resource also has `servicePrincipalCredentialKeyId` and `servicePrincipalCredentialThumbprint` (which key was used): **not requested** (only the fields the brief lists); it would be the natural extension for "which of the secrets is in use".

Addresses: <https://learn.microsoft.com/en-us/graph/api/signin-list?view=graph-rest-beta>, <https://learn.microsoft.com/en-us/graph/api/resources/signin?view=graph-rest-beta>, <https://learn.microsoft.com/en-us/entra/identity/monitoring-health/reference-reports-data-retention>.

## Window and state

Complete past days only (UTC). The cursor is `state.lastDay` (text `yyyy-MM-dd`), kept in the feed state by the engine and saved **only when the whole load ends `Complete`**, in the same transaction as the load. Nothing is kept outside the store.

- First run (empty state, a baseline load): the last `firstRunDays` complete days (default 7).
- Later runs: from the day after `lastDay` to the last complete day. A day is complete when its end plus `settleHours` (default 3; the sign-in log is not instant, the real delay is **not verified**) has passed.
- Never older than `retentionDays` (default 30): if the cursor is older than the log's memory, the days in between are gone and are not asked for.
- At most `maxDaysPerRun` days (default 31) per run; the cursor follows, the next run continues.
- **A day is written only when it was read to the end.** Rows of a day are written after its last page; a failure on any page of any day ends the load as not `Complete`: the `_Current` view shows nothing of that run and the cursor does not move. A failed run leaves no half day.
- **Re-running a day replaces it.** Every written day starts with a removal row for the day (a delta removal on the first identity column), then its rows; the `_Current` view shows the new rows only. A day is read again with the setting `fromDay` (`yyyy-MM-dd`; with `maxDaysPerRun` it limits how many days from there): the days read are replaced, and **the cursor never moves back**. **`fromDay` is one-shot:** after a `Complete` load that used it the feed state records the value (`fromDayConsumed`) and the next runs ignore the same value, with a one-line note in the state (`lastNote`), so a forgotten setting costs nothing; a different value is used again. **A baseline is refused unless accepted.** The engine's `_Current` view of a delta feed starts at the newest `Complete` baseline load (the view's window in `Mgg.Store.Sqlite.psm1`), so a baseline, which is every run without a cursor (the first run, or after `Clear-MggFeedState` / the console resync), hides every day landed before it, and the purge later deletes them; days older than the log keeps could never be read again. The engine cannot express "keep rows outside the window" for a delta feed, and the collector context does not say whether a run is a baseline or whether older days exist. So the collector refuses a run without a cursor with one line (`... no cursor in the feed state ... First install: set acceptBaseline=true for this one run. To re-read days safely keep the state and set fromDay=yyyy-MM-dd instead of clearing it.`), unless the setting `acceptBaseline` is `true`: set it for the first install only. After a resync with `acceptBaseline` the days inside the retention are re-read and the older days leave the view. **To re-read days, do not clear the state: set `fromDay`.** The smallest engine change that would make a resync safe: pass `baseline` to the collector context (one line in `New-MggContext`), or let a delta header key say that a baseline keeps the rows of days outside the window (a change of the view's window in the provider).

## What it writes

`Entra_AppTokenIssueDay`, one row per (`Day`, `AppId`, `ServicePrincipalId`, `ResourceId`, `CredentialType`, `ConditionalAccessStatus`, `ErrorCode`), which is the delta identity:

| Column | Meaning |
|---|---|
| `Day` | UTC day, `yyyy-MM-dd` |
| `AppId`, `ServicePrincipalId` | the application id and the service principal object id, as the log reports them |
| `ResourceId`, `ResourceDisplayName` | the resource the token was for (`resourceId` is the resource application's id) |
| `CredentialType` | `clientCredentialType` as the log reports it; `unknown` when the log gave none |
| `ConditionalAccessStatus` | `success`, `failure`, `notApplied`; `unknown` when none |
| `Result` | `Success` when the error code is 0, else `Failure` |
| `ErrorCode`, `ErrorClass` | the error code of the sign-in (0 = success) and a class: `Success`, `SecretExpired` (7000222), `SecretInvalid` (7000215), `ApplicationDisabled` (7000112), `ApplicationNotFound` (700016), `AssertionExpired` (700024), `AssertionInvalid` (700027), `ClientNotAllowed` (700025), `BlockedByConditionalAccess` (53003), `ResourceNotFound` (500011), else `Other`. The classes are from knowledge of the error list and are `VERIFY ON TENANT`; the code is always kept. |
| `EventCount` | events of this group in the day |
| `FirstUtc`, `LastUtc` | time of the first and the last event of the group in the day (second precision) |

`Entra_AppTokenIssueRead`, one row per day: `Day`, `EventTypes`, `EventsRead` (events read, including the next-midnight events the filter returns), `RowsWritten`. It says which days were collected, also when a day had no events (an empty day has a row here and none in the day table).

## Volume, memory and cost

- Memory is flat: one dictionary entry per group of a day, cleared after the day is written; events are counted and dropped as each page arrives.
- Calls: one per 1,000 events and event type, plus one per day and type at least: **about 100 calls per 100,000 events**. They go through the connector's budget, pacing and throttling (a `429` ends the run `Retry` when the wait is longer than the connector allows; the cursor does not move).
- **Cost per 100,000 events: not measured against a tenant.** Offline, against a faked endpoint with the real HTTP module, 200,000 events in 200 pages were read and aggregated in about 9 seconds of client time (no network time) with a rise of the process peak working set of well under 100 MB; see the test report below. A tenant's own response time per page is what decides the real figure.

## Settings (`collectors.graph-app-token-issues` in the config)

| Setting | Default | Meaning |
|---|---|---|
| `firstRunDays` | 7 | complete days read by a first run |
| `retentionDays` | 30 | how far back the log reaches; older days are not asked for |
| `maxDaysPerRun` | 31 | days read per run |
| `settleHours` | 3 | hours after midnight before a day counts as complete |
| `eventTypes` | `servicePrincipal,managedIdentity` | which event types; only these two are accepted |
| `pageSize` | 1000 | `$top` (1000 is the documented maximum) |
| `fromDay` | none | read this day (and on) again, once per value; replaces the rows of the days read |
| `acceptBaseline` | `false` | allow a run without cursor (first install). See "A baseline is refused unless accepted" |
| `asOfUtc` | none | the clock of the run (tests, replays) |

## Failure and permission

A `403` ends the run with one line that names the permission: `graph-app-token-issues: access denied (HTTP 403): the sign-in log needs the Microsoft Graph application permission AuditLog.Read.All (read-only, admin consent) and Microsoft Entra ID P1 or P2. Nothing was written; nothing is worked around.` Any other failure is reported as the engine reports it.

## Known limits and open `VERIFY ON TENANT` marks

- That the beta endpoint accepts this `$select` together with the event type filter.
- The values of `clientCredentialType` for service principal events as they really come.
- How long after midnight a day is complete (`settleHours`).
- The error code classes.
- The cost per 100,000 events.
- A secret and a certificate of one application cannot be told apart by key from these rows (the key id is not requested); a report can say "an expired secret exists and secret tokens were issued after it expired", not "the expired secret was used".

## Tests

`tests\Test-AppFeedCollectors.ps1` (header, paging across page boundaries, midnight, half day, replace, state, 200,000-event stream with seconds and peak working set, forbidden columns, `403`, pinned address).
