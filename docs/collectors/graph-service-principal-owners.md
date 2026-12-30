# `graph-service-principal-owners`

Lists the owners of every service principal, one row per owner, one call per service principal.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`) |
| Connector | `graph` |
| File | [collectors\graph-service-principal-owners.ps1](../../collectors/graph-service-principal-owners.ps1) |
| Item key | service principal object id, from `keys: from Entra_ServicePrincipal_Current select Id` (so `graph-service-principals` must have landed first) |
| Tables | `Entra_ServicePrincipalOwner`, `Entra_ServicePrincipalOwnerVisit` |
| Declared indexes | `Entra_ServicePrincipalOwner(ServicePrincipalId)`, `(OwnerId)`, `Entra_ServicePrincipalOwnerVisit(ServicePrincipalId)` |

## Endpoints

`GET /servicePrincipals/{id}/owners?$select=id,displayName,userPrincipalName,accountEnabled`. The key must be a GUID, otherwise `Stop-MggItem -Fail`. A 404 on the first page is allowed.

## Permission

`Microsoft Graph Application.Read.All (application)` for the owners' ids and types; add `User.Read.All` or `Directory.Read.All` to also get the name and state of user owners.

## Paging and batching

The file follows `@odata.nextLink` itself. Same shape as `graph-application-owners` ([graph-application-owners.md](graph-application-owners.md)).

## What it writes

`Entra_ServicePrincipalOwner`: `ServicePrincipalId`, `OwnerId`, `OwnerType`, `DisplayName`, `UserPrincipalName`, `AccountEnabled`.

`Entra_ServicePrincipalOwnerVisit`: `ServicePrincipalId`, `State` (`Active` or `NotFound`), `OwnerCount`.

## State and resume

Visit feed: see [README.md](README.md). The file's comment: "Use a time budget (visitBudgetMinutes) on a large tenant; each item's state is saved with its rows, so the next pass resumes where this one stopped." The header description also says to use the visit budget on a large tenant.

## Throttling

Default connector policy; one call per service principal, so the time budget is the lever.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: the $select on a collection of mixed object types (see graph-application-owners)."

## Tests

`tests\Test-AppCollectors.ps1`, `tests\AppsFixture.ps1`, `tests\Test-StoreProvider.ps1` (`K5`).
