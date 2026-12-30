# Throttling: see it, tune it

Every tenant throttles differently. The engine always obeys what a service says (it waits as long as it is told). This page explains what the
engine now **records** about that, the **views and dashboards** that answer "how hard can I push this tenant?", the three **aggressiveness
profiles**, and the optional **adaptive pacing**.

Source: `src\lib\Mgg.Http.psm1` (counting, profiles, pacing), `src\sql\http.sql` (the table and the views), `Write-MggHttpMinute` of the store provider.
Tests: `tests\Test-Throttle.ps1`, `tests\Test-EngineDashboards.ps1`. Dashboards: [grafana-engine.md](grafana-engine.md). The console shows the same record on the Pipeline page, tab **Throttling** ([console.md](console.md)); its Set up asks the profile question (section 4) and the adaptive-pacing question (section 5) at step 7.

## 1. What is recorded

The HTTP module counts every call in memory, per **minute, connector, host name of the API, feed and load**. The counts are written to the table
`HttpMinute` of the store when a feed ends, and at least once a minute while the engine is making calls (a finished minute is written; the running
minute waits for the next write). If the process dies, you lose at most the last minute.

| Column(s) | Meaning |
|---|---|
| `MinuteUtc`, `Connector`, `ApiHost`, `Feed`, `LoadId` | the key. `ApiHost` is a host name such as `graph.microsoft.com`. `Feed` is `''` and `LoadId` is 0 for a call outside any feed |
| `Requests` | calls made, every try counted |
| `Ok2xx`, `Denied` (401, 403), `NotFound` (404), `Status429`, `Status503504`, `Other5xx`, `OtherStatus`, `NetErrors` | answers by class. They add up to `Requests` |
| `Throttled` | answers the engine treated as a refusal: 429, or 503 with a `Retry-After` |
| `ToldWaitSec` | seconds the service asked us to wait (sum of `Retry-After`), whether or not the engine waited that long |
| `WaitCooldownSec`, `WaitBackoffSec`, `WaitPacingSec` | seconds really waited: for what the service asked, between retries after errors, for the gap between two calls |
| `BytesIn` | characters of the answers |
| `LatencySumMs`, `LatencyMaxMs`, `LatB1` to `LatB8` | time to answer: sum, maximum, and counts in eight bands (up to 50, 100, 200, 400, 800, 1600, 3200 ms, slower). The views derive p50 and p95 from the bands |
| `MaxLimitPct`, `MinRemaining`, `RemainingLimit`, `Warnings`, `ThrottleScope` | the throttle signals (section 2) |

**Never recorded:** a URL, a query string, an item key, a user, site or group name or id, a token. The scope text of a throttle is cut down to two
known words (section 2). `tests\Test-Throttle.ps1` feeds adversarial URLs and headers and searches every stored column for them.

**Size.** A row is about 285 bytes with its index (measured). One feed works at a time, so a busy engine writes about 1,500 to 4,500 rows a day
(SharePoint uses up to three host names, and a minute that crosses two feeds has two rows): at most about 1.3 MB a day, about 40 MB for 30 days.
That is small next to the landing tables, so the retention is **`runner.httpKeepDays`, default `runner.keepDays` (30)**. Keep at least 28 days if you
want the weekday heat map to say something; 14 is enough for the other pages. The purge runs once a day with the landing-table purge.

**Cost.** Measured with the fake HTTP layer of the tests (3,000 calls, median of four rounds): about 1,650 calls a second without recording and about
1,450 with it, 80 microseconds more per call. A real call takes tens of milliseconds, so recording is not measurable in a run. Writing 4,500 rows took
5.6 seconds on the test machine (1.2 ms a row); a normal write is a handful of rows.

## 2. The throttle signals each service documents

What the engine reads from every answer, and what Microsoft documents. Anything not confirmed on a page that could be read is marked `VERIFY ON TENANT:`.

| Service | Signal | What the documentation says |
|---|---|---|
| Microsoft Graph | `Retry-After` on 429 | **Documented.** "All the resources and APIs described in Service-specific limits provide a Retry-After header except where indicated". Wait that long, then retry. Page: [Microsoft Graph throttling guidance](https://learn.microsoft.com/en-us/graph/throttling) |
| Microsoft Graph | `x-ms-throttle-limit-percentage` | **Documented, for the Microsoft Entra identity and directory resources only.** Sent on regular answers only when the app has used more than 0.8 of its limit; values from 0.8 to 1.8 (1.0 = throttling starts, 1.2 = 20 % of requests throttled). Page: [Microsoft Graph service-specific throttling limits](https://learn.microsoft.com/en-us/graph/throttling-limits) ("Identity and access service limits", "Other headers"). `VERIFY ON TENANT:` that other Graph resources (mail, Teams, reports) send it. The engine records the highest value of the minute |
| Microsoft Graph | `x-ms-throttle-scope` | **Documented**, on throttled answers: `<Scope>/<Limit>/<ApplicationId>/<TenantId or UserId or ResourceId>`, Scope = `Tenant_Application`, `Tenant` or `Application`, Limit = `Read`, `Write` or `ReadWrite`. **It can hold an application id and a tenant, user or resource id, so the engine keeps only the first two words** and drops the rest |
| Microsoft Graph | `x-ms-throttle-information` | **Documented**, on throttled answers: a reason word such as `CPULimitExceeded`, `WriteLimitExceeded`, `ResourceUnitLimitExceeded`. Kept when it is one plain word, else stored as `OtherReason` |
| Microsoft Graph | `x-ms-resource-unit` | Documented (resource units of a request). **Not recorded** |
| SharePoint Online | `Retry-After` on 429 and 503 | **Documented, required**: "we require using the Retry-After HTTP header". Throttled requests count against the limits, so retrying early makes it worse. Page: [Avoid getting throttled or blocked in SharePoint Online](https://learn.microsoft.com/en-us/sharepoint/dev/general-development/how-to-avoid-getting-throttled-or-blocked-in-sharepoint-online) |
| SharePoint Online | `RateLimit-Limit`, `RateLimit-Remaining`, `RateLimit-Reset` | **The same page says SharePoint Online does not return or support the IETF RateLimit headers** ("applications should not depend on them for SharePoint Online"), although another paragraph of it says they "send you early signals". The engine records `RateLimit-Limit` and `RateLimit-Remaining` when they are present (lowest remaining of the minute, and a warning when it is below a tenth of the limit). `VERIFY ON TENANT:` whether any are sent; expect none, in which case SharePoint is steered by refusals only |
| SharePoint Online | user agent | **Documented**: traffic that carries an app id and a user agent in the form `NONISV|CompanyName|AppName/Version` (or `ISV|...`) "will be prioritized over traffic that isn't properly decorated". The engine sends the config key `userAgent` on every call; set it |
| Power BI admin API | limits per API | **Documented per API on its page**, for example Admin - WorkspaceInfo GetScanResult: "Maximum 500 requests per hour" ([page](https://learn.microsoft.com/en-us/rest/api/power-bi/admin/workspace-info-get-scan-result)). I found no page that describes throttling headers. `VERIFY ON TENANT:` that a throttled answer is 429 with `Retry-After` (the engine handles that, and 429 without it, by waiting `defaultCooldownSeconds`; `connectors.powerbi` ships with 300) |
| Exchange Online | admin cmdlets | The Exchange connector calls the `ExchangeOnlineManagement` cmdlets, not HTTP, so **its calls are not counted by this record**. The throttling page I read ([EWS throttling in Exchange](https://learn.microsoft.com/en-us/exchange/client-developer/exchange-web-services/ews-throttling-in-exchange)) is for EWS, and says Exchange Online limits "cannot be discovered programmatically"; it names `ErrorServerBusy` with `BackOffMilliseconds` (EWS only). `VERIFY ON TENANT:` what the admin API sends; nothing is assumed |

A **warning signal** is: a limit percentage of 0.8 or more, or a remaining quota below a tenth of the limit. `Warnings` counts the answers that carried one.

**Who feels your calls.** Microsoft documents most Graph limits per app **and** tenant, a few per tenant for all apps, and some per app across all tenants
([throttling limits](https://learn.microsoft.com/en-us/graph/throttling-limits)): for example the identity and directory limit is per app per tenant, but
"18,000 writes per 5 minutes" is per tenant for all apps, and Intune and Microsoft 365 reports have a per-tenant limit as well. SharePoint says every app
has its own limits in a tenant, but "multiple applications running against the same tenant share the same resource bucket, and in rare occurrences can
cause rate limiting when too many applications send requests at the time", and its resource-unit limit has a tenant-wide part (18,750 to 93,750 units per 5
minutes). So **pushing to the limit can be felt by other applications of the same tenant**. Use `aggressive` in a quiet window (section 5).

## 3. The views

Installed with the store (`src\sql\http.sql`, applied by `Initialize-MggSchema`, and when an older store is opened), like `Feed_Freshness`. Plain SQL;
the only SQLite-specific parts are `strftime` and `julianday` (time arithmetic) and window functions with a `RANGE` frame (the headroom view).

| View | One row per | Answers |
|---|---|---|
| `Http_ConnectorMinute` | connector and minute | the building block of the others |
| `Http_ConnectorHour` | connector and hour (UTC) | calls, calls per minute (average and peak), share throttled, seconds waited by cause, share of the hour and of the busy time spent waiting, p50 and p95 latency, highest limit percentage |
| `Http_FeedLoad` | feed and load | the same, plus items an hour for visit feeds, and the load time and items an hour if the load had not waited |
| `Http_HourOfWeek` | connector, weekday (0 = Sunday), hour of day (UTC) | when does this tenant throttle least. The dashboard shifts it to your time zone |
| `Http_ThrottleEvent` | minute with a refusal, per feed | the pace of the connector in the minute before, the told wait, the trimmed scope |
| `Http_Headroom` | connector | `SafeCallsPerMinute`: the highest pace over a 10-minute window with no refusal and no warning. `RefusedAtCallsPerMinute`: the lowest pace over the 10 minutes before a minute with a refusal |

Pace in the headroom view is calls a minute averaged over the minutes of the window in which the engine worked on the connector (a window needs at least 5).
Read the two numbers together. If the safe pace is above the refused pace, the tenant refused at a pace it had sustained at another time: the limit
depends on the load of the tenant at that time, not on your pace alone. That is what the "When to run" page is for.

## 4. Profiles

Three named profiles are built in and shipped in `config\mgg.example.json` under `policies`. A connector picks one with `connectors.<name>.profile`, and
may override single values next to it. A feed's own `policy` (its header) wins over both. A profile of the same name in the config's `policies` replaces the
built-in one.

Order of resolution of one setting: the feed's policy, then the connector's own key, then the connector's profile, then the module default (= `balanced`).

| Setting | gentle | balanced (default) | aggressive |
|---|---|---|---|
| `minIntervalMs` (gap between calls) | 500 | 0 | 0 |
| `retries` after an error | 5 | 3 | 2 |
| `backoffSeconds` | 5, 15, 30, 60, 120 | 2, 5, 10 | 1, 3 |
| `defaultCooldownSeconds` (no `Retry-After`) | 120 | 60 | 30 |
| `maxThrottleWaitSeconds` (longest wait it will do) | 300 | 120 | 60 |
| `maxThrottleRetries` (repeats after a refusal) | 5 | 3 | 2 |
| `paceFloorMs`, `paceCeilingMs`, `paceStepMs` (adaptive only) | 250, 10000, 25 | 0, 5000, 25 | 0, 2000, 50 |

**What each costs and risks.** *gentle* is slowest (at most two calls a second, plus long waits) and almost never refused; a large tenant may need days for a
full load. Use it for a first run, a shared tenant, or Power BI. *balanced* is what the engine did before this page existed, so nothing changes if you name
no profile. *aggressive* has no gap between calls and gives up sooner: it finishes fastest when the tenant is quiet, but it is the one that gets
refused, it ends a feed for the pass when a refusal asks for more than 60 seconds (the feed is tried again at the next pass), and it uses a larger share of
a limit that other applications of the tenant share (section 2). Use it in a quiet window only, and look at "Share refused" afterwards.

The engine never takes a wait away: a `Retry-After` is always waited in full, in every profile.

```json
"connectors": {
  "graph": { "profile": "balanced" },
  "spo":   { "profile": "gentle", "retries": 4 },
  "powerbi": { "profile": "gentle" }
}
```

## 5. Adaptive pacing

Off by default: `"pacing": "fixed"` keeps `minIntervalMs` as the gap between calls. `"pacing": "adaptive"` on a connector lets the engine steer the gap
by what the service says. **Rule in three sentences:** after a refusal the gap is doubled (at least +100 ms), and after a warning signal it is multiplied by 1.25;
after every 20 calls with no signal it is shortened by `paceStepMs`. The gap always stays between `paceFloorMs` and `paceCeilingMs` of the profile. After a
refusal the `Retry-After` is waited in full first; pacing only changes the gap that follows it, never a wait the service asked for.

* The function is `Step-MggPacing` (state and observation in, new state out; no clock, no HTTP), tested on its own.
* The starting gap is `minIntervalMs`, or the gap learned in an earlier run: it is kept per connector in `Meta` (`Pace:<connector>` = `<ms>;<utc time it was learned>`)
  and **decays towards the profile's default** with a half-life of 24 hours, so an old lesson does not stay for ever.
* Each change is one log line: `pace connector=spo fromMs=200 toMs=400 reason="refusal: slower (x2)"`.
* The engine stays one process with one call at a time. Pacing does not add concurrency.
* Where the service sends no signal (SharePoint, section 2), adaptive pacing learns from refusals only: it slows after a refusal and creeps faster when quiet.

```json
"connectors": { "spo": { "profile": "gentle", "pacing": "adaptive" } }
```

## 6. What a second store provider must add

The built-in SQLite provider is the reference. A provider written by someone else must add exactly this, and nothing else changes:

1. **One function in its module:** `Write-MggHttpMinute -Store -Rows [-KeepDays] [-NowUtc]` (contract group "Rows: sink, current views, purge, indexes", the contract now has 99 required
   names). It writes a batch of rows (objects with the columns of section 1) in one transaction. A row whose key (`MinuteUtc`, `Connector`, `ApiHost`, `Feed`, `LoadId`) exists
   is **added to**: the counts and seconds summed, `LatencyMaxMs` and `MaxLimitPct` the larger, `MinRemaining` the smaller (with its `RemainingLimit`), `ThrottleScope`
   the newer. With `-KeepDays` it also deletes the minutes older than that. An empty batch only purges.
2. **The table `HttpMinute`** with the columns of `src\sql\http.sql` and the key above, created by its `Initialize-MggSchema`.
3. **The six views** `Http_ConnectorMinute`, `Http_ConnectorHour`, `Http_FeedLoad`, `Http_HourOfWeek`, `Http_ThrottleEvent`, `Http_Headroom`, in its dialect (the file shows
   what each does; the dashboards read them by these names and columns).
4. **Meta** (`Get-MggMeta` / `Set-MggMeta`, already required) holds `Pace:<connector>`.

The engine never reads the table: the dashboards and the views do. Run `tools\New-MggStoreForwarders.ps1` after changing a parameter, and `tests\Test-StoreProvider.ps1`.
