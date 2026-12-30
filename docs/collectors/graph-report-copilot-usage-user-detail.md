# `graph-report-copilot-usage-user-detail`

Reads the Microsoft 365 Copilot usage report, one row per user who holds a Copilot licence: prompts, active days and the last activity date of each app.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), CSV, a few lines of code |
| Connector | `graph` |
| File | [collectors\graph-report-copilot-usage-user-detail.ps1](../../collectors/graph-report-copilot-usage-user-detail.ps1) |
| Tables | `Report_CopilotUsageUserDetail` |
| Declared indexes | `Report_CopilotUsageUserDetail(User_Principal_Name)`: the join key to the licence data (compared without regard to case) |
| Status | Preview: built, not yet run against a tenant |

## Endpoints

`GET /copilot/reports/getMicrosoft365CopilotUsageUserDetail(period='D180')` (v1.0). The period is the only parameter: `D7`, `D28`, `D90`, `D180` (default) or `ALL`, set in the config as
`"collectors": { "graph-report-copilot-usage-user-detail": { "period": "D28" } }`. Any other value fails the item with a plain message and no call is made. The address is written once in the file.

## Permission

`Microsoft Graph Reports.Read.All (application)`, the permission the other usage reports use. No new permission.

## What it writes

`Report_CopilotUsageUserDetail`: one column per CSV column as Microsoft names it, with spaces and brackets turned into underscores (`Prompts submitted for Copilot Chat (work)` becomes `Prompts_submitted_for_Copilot_Chat__work_`). Columns that Microsoft adds later are landed too. Every column is landed, the prompt counts and active days included; the views of the `copilot` pack read none of those two kinds (see [report-copilot.md](../field-guide/report-copilot.md), "Why no counts per person"). Only users holding a Copilot licence are in the report. When the tenant conceals user names in the Microsoft 365 reports, `User_Principal_Name` is a hash and the pack says so instead of guessing.

## Paging and batching

None: `Invoke-MggUriSweep` makes one `Invoke-MggApi` call, drops a byte order mark if present, reads the text with `ConvertFrom-Csv` and writes one row per line.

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

`tests\Test-CopilotCollectors.ps1` runs the file through the real HTTP module with a faked transport: the pinned address and the period values, the bearer token, the CSV (byte order mark, quoted commas, extra and reordered columns, a missing column, an empty and a header-only answer), a 200 and a 302, 403 and 429.
