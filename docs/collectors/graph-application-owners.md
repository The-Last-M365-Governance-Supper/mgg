# `graph-application-owners`

Lists the owners of every application (app registration), one row per owner.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`) |
| Connector | `graph` |
| File | [collectors\graph-application-owners.ps1](../../collectors/graph-application-owners.ps1) |
| Item key | application object id, from `keys: from Entra_Application_Current select Id` (so `graph-applications` must have landed first) |
| Tables | `Entra_ApplicationOwner`, `Entra_ApplicationOwnerVisit` |
| Declared indexes | `Entra_ApplicationOwner(ApplicationId)`, `(OwnerId)`, `Entra_ApplicationOwnerVisit(ApplicationId)` |

## Endpoints

`GET /applications/{id}/owners?$select=id,displayName,userPrincipalName,accountEnabled`. The key must be a GUID, otherwise `Stop-MggItem -Fail`. A 404 on the first page is allowed: the application was deleted after the application sweep.

## Permission

`Microsoft Graph Application.Read.All (application)` for the owners' ids and types; add `User.Read.All` or `Directory.Read.All` to also get the name and state of user owners. With the first alone Graph returns a user owner as `@odata.type` and `id` only; that is landed as it is and the name columns stay empty.

## Paging and batching

The file follows `@odata.nextLink` itself. One call per application. It is a visit and not `$expand=owners` on the application list because an expand "is limited ... and silently cuts a longer list. One call per application is exact." (file comment)

## What it writes

`Entra_ApplicationOwner`: `ApplicationId`, `OwnerId`, `OwnerType` (the `@odata.type` without `#microsoft.graph.`), `DisplayName`, `UserPrincipalName`, `AccountEnabled`.

`Entra_ApplicationOwnerVisit`: `ApplicationId`, `State` (`Active` or `NotFound`), `OwnerCount`.

## State and resume

Visit feed: see [README.md](README.md).

## Throttling

Default connector policy; one call per application, so use a time budget on a tenant with many applications.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that $select=id,displayName,userPrincipalName,accountEnabled is accepted on a collection that can hold both users and service principals (if it answers 400, remove the $select: the default properties of a user already hold the name and UPN)."

## Tests

`tests\Test-AppCollectors.ps1`, `tests\Test-AppRules.ps1`, `tests\AppsFixture.ps1`, `tests\Test-StoreProvider.ps1` (`K5`).
