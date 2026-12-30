# `graph-users`

Lists every directory user (members and guests) with the common directory fields, the fifteen on-premises extension attributes and the manager.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` |
| File | [collectors\graph-users.ps1](../../collectors/graph-users.ps1) |
| Tables | `Entra_User` |
| Declared indexes | `Entra_User(UserPrincipalName)`, `Entra_User(Id)` |

## Endpoints

`GET /users?$select=<27 fields>,onPremisesExtensionAttributes&$expand=manager($select=id,userPrincipalName,displayName,mail)&$top=999` (v1.0).

## Permission

`Microsoft Graph User.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage`, page size 999 requested.

## What it writes

`Entra_User`: one column per selected field, "named as the field with a capital first letter. Nothing is filtered": `Id`, `UserPrincipalName`, `DisplayName`, `GivenName`, `Surname`, `Mail`, `MailNickname`, `UserType`, `AccountEnabled`, `CreatedDateTime`, `CreationType`, `ExternalUserState`, `ExternalUserStateChangeDateTime`, `Department`, `JobTitle`, `CompanyName`, `OfficeLocation`, `City`, `Country`, `UsageLocation`, `PreferredLanguage`, `EmployeeId`, `EmployeeType`, `OnPremisesSyncEnabled`, `OnPremisesLastSyncDateTime`, `OnPremisesSamAccountName`, `OnPremisesImmutableId`. Two objects are spread over columns: `ExtensionAttribute1` to `ExtensionAttribute15`, and the manager as `ManagerId`, `ManagerUserPrincipalName`, `ManagerDisplayName`, `ManagerMail` (empty when the user has no manager).

## State and resume

Sweep: see [README.md](README.md). Report packs read the `_Current` view; the load runs in the tests as the standard example of a sweep.

## Throttling

Default connector policy. The feed name also appears in `tests\Test-Throttle.ps1` and `tests\Test-Policy.ps1`.

## Known limits and open `VERIFY ON TENANT` marks

The file has no `VERIFY ON TENANT` mark.

## Tests

`tests\Test-Collectors.ps1` (the sweep through `Invoke-MggCollectorItem` with faked Graph, flush every 2 rows, error answers), `tests\Test-Collector.ps1`, `tests\Test-Runner.ps1` (end to end), `tests\Test-Indexes.ps1`, `tests\Test-Policy.ps1`, `tests\Test-Throttle.ps1`, `tests\Test-LandingTables.ps1`, report suites over the same fixture (`tests\Test-IdentityReport.ps1`, `tests\Test-HomeReport.ps1`).
