# `graph-applications`

Lists every app registration of the tenant: one row per application, and one row per password credential, key credential (certificate), requested permission and redirect URI. No secret value is read or stored.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` |
| File | [collectors\graph-applications.ps1](../../collectors/graph-applications.ps1) |
| Tables | `Entra_Application`, `Entra_ApplicationPassword`, `Entra_ApplicationKey`, `Entra_ApplicationPermission`, `Entra_ApplicationRedirectUri` |
| Declared indexes | on `Entra_Application(Id)`, `(AppId)`, and `ApplicationId` of the four child tables, plus `Entra_ApplicationPermission(ResourceAppId)` |

## Endpoints

`GET /applications?$select=<list>&$top=999` (v1.0). The select list names the credentials explicitly (`passwordCredentials`, `keyCredentials`), `requiredResourceAccess`, `web`, `spa` and `publicClient`, because the documentation does not say which properties the default answer holds.

## Permission

`Microsoft Graph Application.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage` and a page size of at most 999. The file comments that `$select=keyCredentials` on a list is throttled by Microsoft to 150 requests a minute per tenant, and that this is far from reached by this call.

## What it writes

- `Entra_Application`: `Id`, `AppId`, `DisplayName`, `CreatedDateTime`, `SignInAudience`, `PublisherDomain`, `VerifiedPublisherName`, `VerifiedPublisherId`, `IdentifierUris`, `Tags`, `Notes`, `Description`, `DisabledByMicrosoftStatus`, `IsFallbackPublicClient`, `ImplicitGrantAccessToken`, `ImplicitGrantIdToken`, `PasswordCount`, `KeyCount`, `PermissionCount`, `ODataType`.
- `Entra_ApplicationPassword`: `ApplicationId`, `AppId`, `KeyId`, `DisplayName`, `Hint`, `StartDateTime`, `EndDateTime`. `secretText` is never read: "A secret cannot be read back (secretText is only returned when it is created)".
- `Entra_ApplicationKey`: `ApplicationId`, `AppId`, `KeyId`, `DisplayName`, `Type`, `Usage`, `StartDateTime`, `EndDateTime`, `CustomKeyIdentifier`. The certificate body is never read.
- `Entra_ApplicationPermission`: `ApplicationId`, `AppId`, `ResourceAppId`, `PermissionId`, `PermissionType` (`Scope` = delegated, `Role` = application).
- `Entra_ApplicationRedirectUri`: `ApplicationId`, `AppId`, `Platform` (`web`, `spa`, `publicClient`), `RedirectUri`.

The object's `@odata.type` is kept in `ODataType`; "nothing is filtered".

## State and resume

Sweep: see [README.md](README.md). `graph-application-owners` takes its item list from the `_Current` view of `Entra_Application`.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that passwordCredentials and keyCredentials come back on the list with this $select (the docs do not say which properties are in the default answer, so they are asked for by name), and the names under requiredResourceAccess, web, spa and publicClient (written from the resource pages, not seen in an answer)."

## Tests

`tests\Test-AppCollectors.ps1`, `tests\AppsFixture.ps1`, `tests\Test-LandingTables.ps1`.

**Notes.** The free-text field `notes` of the object is landed as `Notes` (an empty text when the object has none, so that a landed row with no value at all reads as not collected). The apps report does not interpret or show it unless the customer's setup says how (`Setup_NotesRule`, `docs\field-guide\report-apps.md`, "Business owner"). The text may hold anything and is untrusted.

**Lock on credential changes.** `servicePrincipalLockConfiguration` (a property of the application, no new permission; [Microsoft Learn](https://learn.microsoft.com/en-us/graph/api/resources/serviceprincipallockconfiguration?view=graph-rest-1.0)) is selected and landed as `SpLockEnabled`, `SpLockAllProperties`, `SpLockCredentialsVerify`, `SpLockCredentialsSign`, `SpLockTokenEncryptionKey` (0 or 1; 0 when the application has no lock configuration, so that a row with no value reads as not collected in `App_Inventory.LockState`).
