# `graph-app-signin-activity`

Reads the last sign-in of each application, per kind of sign-in, one row per application (`appId`). Optional: the apps report works without it.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph`, **beta** address |
| File | [collectors\graph-app-signin-activity.ps1](../../collectors/graph-app-signin-activity.ps1) |
| Tables | `Entra_AppSignInActivity` |
| Declared indexes | `Entra_AppSignInActivity(AppId)` |

## Endpoints

`GET https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities`, an absolute URL on the connector's own host (`Resolve-MggUrl` allows it). The file's comment: "Microsoft documents this report only on /beta"; the description says it is "not supported by Microsoft for production".

## Permission

`Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2`. Without the licence Graph is expected to refuse the call and the feed to fail; that was not verified ([security-assessment.md](../security-assessment.md) section 9, item 10).

## Paging and batching

`Get-MggAll` with `-OnPage`, following `@odata.nextLink`. No `$top` is sent.

## What it writes

`Entra_AppSignInActivity`: `AppId`, `LastSignInDateTime`, `DelegatedClientLastSignIn`, `DelegatedResourceLastSignIn`, `AppAuthClientLastSignIn`, `AppAuthResourceLastSignIn`. The file notes the timestamp "can include partial sign-ins that are not in the sign-in log: it is a last-activity date, not proof of a successful sign-in".

## State and resume

Sweep: see [README.md](README.md).

## Throttling

Default connector policy. No special handling.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file:

- "whether applications that never signed in are listed is not documented (VERIFY ON TENANT), so the report treats a missing row as "no sign-in on record"."
- "VERIFY ON TENANT: paging ($top maximum is not documented), the retention window (not documented), and the property names."

A beta endpoint can change property names and behaviour without notice ([security-assessment.md](../security-assessment.md) section 9, item 9).

## Tests

`tests\Test-AppCollectors.ps1`, `tests\AppsFixture.ps1`, `tests\Test-AppReport.ps1`, `tests\Test-LandingTables.ps1` (empty-table placeholder and first load), `tests\Test-SecurityClaims.ps1` (`H1`: every host named in a collector is on the allow-list).
