# `graph-licenses`

Lists every licence (subscribed SKU) the tenant has bought, with units bought and used.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), header-only |
| Connector | `graph` |
| File | [collectors\graph-licenses.ps1](../../collectors/graph-licenses.ps1) |
| Tables | `Entra_License` |
| Declared indexes | none |

## Endpoints

`GET /subscribedSkus` (v1.0), the `uri:` line of the header. The file has no code; `Invoke-MggUriSweep` generates the call.

## Permission

`Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application)`.

## Paging and batching

`Get-MggAll` over the connector's next link; every object of `.value` becomes one row.

## What it writes

`Entra_License`: one column per property the API returns. Annotation keys (containing `@`) are dropped except `@odata.type`, which becomes `ODataType`; other key names are made valid column names; lists and objects become JSON text. The columns are therefore the API's, not fixed by the file.

## State and resume

Sweep: see [README.md](README.md). `collectors.graph-licenses.uri` in the config replaces the address.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

`tests\Test-LandingTables.ps1` (the feed runs through the real runner with faked HTTP), `tests\Test-UriSweep.ps1` (the header-only mechanism, with other collector files), report suites over landed rows (`tests\Test-Report.ps1`, `tests\Test-LicenceReclaim.ps1`, `tests\Test-HomeReport.ps1`).
