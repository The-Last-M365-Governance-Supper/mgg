# `graph-report-mailbox-usage`

Reads the mailbox usage detail report, one row per mailbox: storage used, item count, quotas, archive flag, last activity. One call for the whole tenant; the figures are about two days old (file description).

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), header-only, CSV |
| Connector | `graph` |
| File | [collectors\graph-report-mailbox-usage.ps1](../../collectors/graph-report-mailbox-usage.ps1) |
| Tables | `Report_MailboxUsageDetail` |
| Declared indexes | none |

## Endpoints

`GET /reports/getMailboxUsageDetail(period='D7')?$format=text/csv` (v1.0), the `uri:` line of the header.

## Permission

`Microsoft Graph Reports.Read.All (application)`.

## Paging and batching

None: one `Invoke-MggApi` call, the CSV text is read with `ConvertFrom-Csv`, one row per line, columns from the header line (see [graph-report-active-users.md](graph-report-active-users.md)).

## What it writes

`Report_MailboxUsageDetail`: one column per CSV column, as Graph names them.

## State and resume

Sweep: see [README.md](README.md). `collectors.graph-report-mailbox-usage.uri` replaces the address.

## Throttling

Default connector policy; one call per load.

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

No test runs this file against a faked answer. The CSV mechanism is tested in `tests\Test-UriSweep.ps1` with other collector files; landed rows are used by `tests\MailboxFixture.ps1` and `tests\Test-LicenceReclaim.ps1`.
