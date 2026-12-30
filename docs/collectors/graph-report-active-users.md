# `graph-report-active-users`

Reads the Microsoft 365 active user detail report of the last 180 days, one row per user.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), header-only, CSV |
| Connector | `graph` |
| File | [collectors\graph-report-active-users.ps1](../../collectors/graph-report-active-users.ps1) |
| Tables | `Report_ActiveUserDetail` |
| Declared indexes | none |

## Endpoints

`GET /reports/getOffice365ActiveUserDetail(period='D180')?$format=text/csv` (v1.0), the `uri:` line of the header.

## Permission

`Microsoft Graph Reports.Read.All (application)`.

## Paging and batching

None: because the address asks for `$format=text/csv`, `Invoke-MggUriSweep` makes one `Invoke-MggApi` call, drops a byte order mark if present, reads the text with `ConvertFrom-Csv` and writes one row per line. The columns are the header line of the CSV.

## What it writes

`Report_ActiveUserDetail`: one column per CSV column, as Graph names them.

## State and resume

Sweep: see [README.md](README.md). `collectors.graph-report-active-users.uri` replaces the address (for example another period).

## Throttling

Default connector policy; one call per load.

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

No test runs this file against a faked answer. The CSV mechanism is tested with two other usage-report collector files in `tests\Test-UriSweep.ps1`; `tests\Test-Console.ps1` mentions the feed name.
