# `graph-report-copilot-user-count-summary`

Reads Microsoft's own summary of the Copilot usage report: enabled and active users per app, and total and average prompts, for the report period. One row.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), CSV, a few lines of code |
| Connector | `graph` |
| File | [collectors\graph-report-copilot-user-count-summary.ps1](../../collectors/graph-report-copilot-user-count-summary.ps1) |
| Tables | `Report_CopilotUserCountSummary` |
| Declared indexes | none (one row) |
| Status | Preview: built, not yet run against a tenant |

## Endpoints

`GET /copilot/reports/getMicrosoft365CopilotUserCountSummary(period='D180')` (v1.0). The period is a parameter of the collector (`D7`, `D28`, `D90`, `D180` default, `ALL`):
`"collectors": { "graph-report-copilot-user-count-summary": { "period": "D28" } }`. The period should be the same as the user report's, or the pack's per-app comparison compares two different periods.

## Permission

`Microsoft Graph Reports.Read.All (application)`. No new permission.

## What it writes

`Report_CopilotUserCountSummary`: one column per CSV column (`<app> Enabled Users`, `<app> Active Users`, report date and period, total and average prompts), named as the user report's columns are. The `copilot` pack reads the active-user count of ten apps and compares it with the seats' own recorded uses (`Copilot_ByApp`).

## Paging and batching

None: one call, as for the user report.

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

The headers are `<app> Enabled Users` and `<app> Active Users` for Microsoft Teams, Word, PowerPoint, Outlook, Excel, OneNote, Loop, Any App, Copilot Chat, Edge, Microsoft 365 Copilot, Copilot Chat (work) and Copilot Chat (web), then `Total prompts submitted` and `Average prompts submitted`: exactly the list on Microsoft's page. If a run returns other headers, the load fails with a message that lists the columns the report has, and the by-app page shows "not compared" until the list in the file is corrected. With period `ALL` Microsoft reports every supported period, so this report may have several rows (one per `Report Period`) and the by-app comparison reads one of them: keep the three feeds on one period, not `ALL`.

## Tests

`tests\Test-CopilotCollectors.ps1` (address, period, columns, a missing column named in the message).
