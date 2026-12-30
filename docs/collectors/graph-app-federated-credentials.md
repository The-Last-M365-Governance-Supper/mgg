# `graph-app-federated-credentials`

The federated identity credentials of the applications: whom the tenant trusts to sign in as an application without a secret (an issuer and a subject). Optional; built and tested offline, **not yet run against a tenant**.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph`, v1.0 (absolute URL on the connector's host, because the call carries a header) |
| File | [collectors\graph-app-federated-credentials.ps1](../../collectors/graph-app-federated-credentials.ps1) |
| Tables | `Entra_AppFederatedCredential` |
| Declared indexes | `Entra_AppFederatedCredential(ApplicationId)`, `(AppId)`, `(Issuer)` |
| Permission | Microsoft Graph `Application.Read.All` (application, read-only; the same permission the applications feed already needs) |
| Status | Preview: offline tests only (optional) ([status.md](../status.md)) |

## How it reads at scale (checked against the documentation on 2026-12-24)

- The documented call is **per application**: `GET /applications/{id}/federatedIdentityCredentials` (or `/applications(appId='{appId}')/...`), `Application.Read.All`, with `$filter` (`eq`) and `$select` only (<https://learn.microsoft.com/en-us/graph/api/application-list-federatedidentitycredentials?view=graph-rest-1.0>). For 5,000 applications that is **5,000 requests** (plus the 6 for the application list).
- No batch is used (the engine makes no `$batch` request anywhere).
- The application list supports `$expand`, `$filter`, `$select`, `$top` (default page 100, maximum **999**) (<https://learn.microsoft.com/en-us/graph/api/application-list?view=graph-rest-1.0>), and the Microsoft Graph PowerShell reference states that the `federatedIdentityCredentials` property of an application supports `$expand` and `$filter` with `/$count ne 0` (<https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.applications/new-mgapplication>). Used here: `GET https://graph.microsoft.com/v1.0/applications?$filter=federatedIdentityCredentials/$count ne 0&$count=true&$select=id,appId,displayName&$expand=federatedIdentityCredentials&$top=999` with the header `ConsistencyLevel: eventual` (the documented requirement of `$count` and this kind of `$filter`).
- **Requests for 5,000 applications:** the number of applications that **have** a federated credential divided by 999, rounded up: **at most 6** (all 5,000 have one), usually 1 or 2; against 5,000 for the per-application call. If the service cuts the page size when `$expand` is used (not documented; `VERIFY ON TENANT`), the count grows by the same factor but stays far below one per application. Entra allows at most 20 federated credentials per application, so an expanded list cannot be truncated by that limit.
- Settings (`collectors.graph-app-federated-credentials`): `pageSize` (999), `useFilter` (`false` expands every application and drops the filter and the header need), `perApplication` (`true`: the documented per-application call, one request per application, for a tenant where the expand is refused). The offline test counts 6 requests for 5,000 applications and 1 + n for the fallback.
- The calls go through the HTTP module: budget, pacing and throttling apply; a `429` ends the run `Retry`.

## What it writes

`Entra_AppFederatedCredential`, one row per credential: `ApplicationId` (object id), `AppId`, `AppDisplayName`, `CredentialId`, `Name`, `Issuer`, `Subject`, `Audiences` (JSON text of the list), `Description`, `ClaimsMatchingExpression` (JSON text when the credential uses a claims matching expression, else null). **Issuer and subject are landed exactly as given** (case, trailing slash, wildcards); compare with `COLLATE NOCASE` only when the report means to. An application without credentials has no row; a sweep replaces the table at each load.

## Failure and permission

A `403` ends the run with one line that names the permission: `graph-app-federated-credentials: access denied (HTTP 403): ... Application.Read.All ...`; nothing is worked around.

## Known limits and open `VERIFY ON TENANT` marks

That `$expand=federatedIdentityCredentials` works on the application list with this filter and keeps the page size; the property names of the expanded items.

## Tests

`tests\Test-AppFederatedCredentials.ps1` (paging, header, the request count for 5,000 applications, the fallbacks, `403`, issuer and subject as given).
