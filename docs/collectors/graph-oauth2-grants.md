# `graph-oauth2-grants`

Lists every delegated permission grant of the tenant (admin consent for all users, or consent by one user): client, resource, consent type, user and the space-separated scopes.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`), header-only |
| Connector | `graph` |
| File | [collectors\graph-oauth2-grants.ps1](../../collectors/graph-oauth2-grants.ps1) |
| Tables | `Entra_OAuth2Grant` |
| Declared indexes | `Entra_OAuth2Grant(clientId)`, `(resourceId)`, `(principalId)` |

## Endpoints

`GET /oauth2PermissionGrants` (v1.0), the `uri:` line of the header.

## Permission

`Microsoft Graph Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed)`.

## Paging and batching

`Get-MggAll` over `@odata.nextLink`; one row per object of `.value`.

## What it writes

`Entra_OAuth2Grant`: the properties the API returns as columns (`clientId`, `resourceId`, `principalId`, `consentType`, `scope`, ...), annotations dropped except `ODataType`. The file does not fix the column list.

## State and resume

Sweep: see [README.md](README.md). `collectors.graph-oauth2-grants.uri` replaces the address.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

`tests\Test-AppCollectors.ps1` (header and shape, run with faked Graph), `tests\AppsFixture.ps1`.
