# `graph-service-principals`

Lists every service principal of the tenant (enterprise apps, managed identities, Microsoft and third-party apps): one row each, plus one row per credential, per application permission (app role) it exposes and per delegated permission (scope) it exposes. The exposed roles and scopes turn permission ids into names.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` |
| File | [collectors\graph-service-principals.ps1](../../collectors/graph-service-principals.ps1) |
| Tables | `Entra_ServicePrincipal`, `Entra_ServicePrincipalPassword`, `Entra_ServicePrincipalKey`, `Entra_ServicePrincipalAppRole`, `Entra_ServicePrincipalScope` |
| Declared indexes | `Entra_ServicePrincipal(Id)`, `(AppId)`; `ServicePrincipalId` on each child table; `Entra_ServicePrincipalAppRole(AppId)`, `(RoleId)`; `Entra_ServicePrincipalScope(AppId)`, `(ScopeId)` |

## Endpoints

`GET /servicePrincipals?$select=<list>&$top=100` (v1.0). The select list includes `passwordCredentials`, `keyCredentials`, `appRoles` and `oauth2PermissionScopes`. `createdDateTime` is not requested ("not a documented v1.0 property of a service principal").

## Permission

`Microsoft Graph Application.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage`. Microsoft documents a page size of 100 for this list, not 999, so a large tenant means many pages; "the answer is large because the Microsoft service principals carry hundreds of roles and scopes each" (file comment).

## What it writes

- `Entra_ServicePrincipal`: `Id`, `AppId`, `DisplayName`, `AppDisplayName`, `ServicePrincipalType`, `AccountEnabled`, `AppOwnerOrganizationId`, `Tags`, `AppRoleAssignmentRequired`, `SignInAudience`, `VerifiedPublisherName`, `VerifiedPublisherId`, `PreferredSingleSignOnMode`, `LoginUrl`, `Homepage`, `ServicePrincipalNames`, `NotificationEmailAddresses`, `Description`, `DisabledByMicrosoftStatus`, `DeletedDateTime`, `PasswordCount`, `KeyCount`, `AppRoleCount`, `ScopeCount`, `ODataType`.
- `Entra_ServicePrincipalPassword`: `ServicePrincipalId`, `AppId`, `KeyId`, `DisplayName`, `Hint`, `StartDateTime`, `EndDateTime`. No secret value: "passwordCredentials come back without secretText".
- `Entra_ServicePrincipalKey`: `ServicePrincipalId`, `AppId`, `KeyId`, `DisplayName`, `Type`, `Usage`, `StartDateTime`, `EndDateTime`, `CustomKeyIdentifier`.
- `Entra_ServicePrincipalAppRole`: `ServicePrincipalId`, `AppId`, `RoleId`, `Value`, `DisplayName`, `AllowedMemberTypes` (joined with `;`), `IsEnabled`, `Origin`.
- `Entra_ServicePrincipalScope`: `ServicePrincipalId`, `AppId`, `ScopeId`, `Value`, `Type`, `IsEnabled`, `AdminConsentDisplayName`, `UserConsentDisplayName`.

## State and resume

Sweep: see [README.md](README.md). Two visit feeds take their item list from `Entra_ServicePrincipal_Current`: `graph-service-principal-owners` and `graph-app-role-assignments`.

## Throttling

Default connector policy. A large sweep that is throttled late repeats from the start.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that publisher information is only verifiedPublisher (publisherName is used in one docs sample but is not in the property table, so it is not requested), and the page size (a $top above 100 may be refused)."

## Tests

`tests\Test-AppCollectors.ps1` (`P1`: the first call carries the select with roles, scopes and credentials and `$top=100`), `tests\AppsFixture.ps1`.

**Notes.** The free-text field `notes` of the object is landed as `Notes` (an empty text when the object has none, so that a landed row with no value at all reads as not collected). The apps report does not interpret or show it unless the customer's setup says how (`Setup_NotesRule`, `docs\field-guide\report-apps.md`, "Business owner"). The text may hold anything and is untrusted.
