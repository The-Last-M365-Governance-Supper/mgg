# `graph-directory-role-assignments`

Lists the active Entra directory role assignments of every principal (users, groups, service principals; `PrincipalType` says which) and the role definitions. Eligible (PIM) assignments are not read.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` |
| File | [collectors\graph-directory-role-assignments.ps1](../../collectors/graph-directory-role-assignments.ps1) |
| Tables | `Entra_DirectoryRoleAssignment`, `Entra_DirectoryRoleDefinition` |
| Declared indexes | `Entra_DirectoryRoleAssignment(PrincipalId)`, `(RoleDefinitionId)`, `Entra_DirectoryRoleDefinition(Id)` |

## Endpoints

1. `GET /roleManagement/directory/roleDefinitions` (v1.0)
2. `GET /roleManagement/directory/roleAssignments?$expand=principal` (v1.0)

## Permission

`Microsoft Graph RoleManagement.Read.Directory (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage` for both calls; no `$top` is sent ("paging is not documented for it", file comment).

## What it writes

`Entra_DirectoryRoleDefinition`: `Id`, `DisplayName`, `Description`, `IsBuiltIn`, `IsEnabled`, `IsPrivileged`, `TemplateId`.

`Entra_DirectoryRoleAssignment`: `Id`, `PrincipalId`, `RoleDefinitionId`, `DirectoryScopeId`, `AppScopeId`, `PrincipalType` (the expanded principal's `@odata.type` without the `#microsoft.graph.` prefix), `PrincipalDisplayName`, `PrincipalAppId`. "All principal types are landed (nothing is filtered here); the report keeps the service principals." Of the expanded principal only id, type, display name and, for a service principal, `appId` are kept.

## State and resume

Sweep: see [README.md](README.md). Both tables belong to one load: a failure in the second call fails the load.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that $expand=principal answers '#microsoft.graph.servicePrincipal' as @odata.type for a service principal (the docs show only a user sample), and that the list is complete without $top (paging is not documented for it)."

## Tests

`tests\Test-AppCollectors.ps1`, `tests\AppsFixture.ps1`, `tests\IdentityFixture.ps1`.
