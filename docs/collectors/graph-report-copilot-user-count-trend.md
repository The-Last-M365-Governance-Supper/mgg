# `graph-report-copilot-user-count-trend`

Reads Microsoft's own trend of the Copilot usage report: enabled and active users per app for each day of the report period, and the prompts submitted. One row per day.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), CSV, a few lines of code |
| Connector | `graph` |
| File | [collectors\graph-report-copilot-user-count-trend.ps1](../../collectors/graph-report-copilot-user-count-trend.ps1) |
| Tables | `Report_CopilotUserCountTrend` |
| Declared indexes | none |
| Status | Preview: built, not yet run against a tenant |

## Endpoints

`GET /copilot/reports/getMicrosoft365CopilotUserCountTrend(period='D180')` (v1.0). Period as for the other two (`"collectors": { "graph-report-copilot-user-count-trend": { "period": "D90" } }`).

## Permission

`Microsoft Graph Reports.Read.All (application)`. No new permission.

## What it writes

`Report_CopilotUserCountTrend`: one column per CSV column, one row per day. The pack's `Copilot_Trend` reads `Report Date`, `Any App Enabled Users` and `Any App Active Users` (days with fewer enabled users than `SmallGroupFloor` are left empty).

## Paging and batching

None: one call.

## State and resume

Sweep: see [README.md](README.md).

## Throttling

Default connector policy; one call per load.

## Known limits and open `VERIFY ON TENANT` marks

Open, because the collector has not run on a tenant (status: preview, built, not yet run against a tenant):

- Whether the application permission `Reports.Read.All` alone is enough for this report path (Microsoft documents the Copilot usage reports under the same permission as the other usage reports).
- Whether v1.0 answers with a 200 and the CSV stream or with a 302 to a pre-authenticated download address. Both are handled by the HTTP call: `Invoke-WebRequest` follows a redirect by itself (up to five), and the file asks for no `$format`. What was not checked is whether the download address wants the bearer token or refuses it; PowerShell 7 does not send an `Authorization` header to another host on a redirect, and `tests\Test-CopilotCollectors.ps1` assumes that.
- The column names listed in the file's `$need`, which were written from Microsoft's documentation and not from a run.

A report that lacks a column the pack's views read is refused before any row is written, and the message names the column. That check is the one thing this file does beyond what `collectors\graph-report-active-users.ps1` does: the file has code (a few lines) and not only a `uri:` line, because the period is a parameter and the columns are checked. It calls `Invoke-MggUriSweep` with the new switches `-Csv` (the address returns CSV without being asked) and `-RequireColumns`.

## Tests

`tests\Test-CopilotCollectors.ps1` (address, period, the trend as one row per day, a report without the user counts is refused and the message names them).
