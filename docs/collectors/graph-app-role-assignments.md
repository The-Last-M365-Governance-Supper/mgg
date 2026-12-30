# `graph-app-role-assignments`

Lists the application permissions (app roles on resource APIs such as Microsoft Graph) granted to each service principal, one row per grant.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`) |
| Connector | `graph` |
| File | [collectors\graph-app-role-assignments.ps1](../../collectors/graph-app-role-assignments.ps1) |
| Item key | service principal object id, from `keys: from Entra_ServicePrincipal_Current select Id` (so `graph-service-principals` must have landed first) |
| Tables | `Entra_AppRoleAssignment`, `Entra_AppRoleAssignmentVisit` |
| Declared indexes | `Entra_AppRoleAssignment(PrincipalId)`, `(ResourceId)`, `(AppRoleId)`, `Entra_AppRoleAssignmentVisit(ServicePrincipalId)` |

## Endpoints

`GET /servicePrincipals/{id}/appRoleAssignments` (v1.0). The file's comment: this is "the app roles granted TO this service principal (its application permissions)"; `appRoleAssignedTo`, the other direction, is not read. The key must be a GUID, otherwise `Stop-MggItem -Fail`. A 404 on the first call is allowed (`-AllowStatus 404`).

## Permission

`Microsoft Graph Application.Read.All (application)`.

## Paging and batching

The file follows `@odata.nextLink` itself in a loop over `Invoke-MggApi` and writes after the last page. One call (or a few pages) per service principal; no batching.

## What it writes

`Entra_AppRoleAssignment`: `ServicePrincipalId`, `AssignmentId`, `AppRoleId`, `PrincipalId`, `PrincipalType`, `PrincipalDisplayName`, `ResourceId`, `ResourceDisplayName`, `CreatedDateTime`. An `AppRoleId` of all zeros "means assigned without a specific role (default access); it is landed as it is".

`Entra_AppRoleAssignmentVisit`: `ServicePrincipalId`, `State` (`Active` or `NotFound`), `AssignmentCount`.

## State and resume

Visit feed: see [README.md](README.md). Rows and item state commit together.

## Throttling

Default connector policy. The file's comment gives the volume: one call per service principal, "as many as the tenant has, 2 resource units each: use the visit budget" (`visitBudgetMinutes`, `collectors.graph-app-role-assignments.budgetMinutes` or `-BudgetMinutes`; decision 2 of the design page).

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

`tests\Test-AppCollectors.ps1` (offline, faked Graph), `tests\AppsFixture.ps1`, `tests\Test-StoreProvider.ps1` (`K5`, the `keys:` form).
