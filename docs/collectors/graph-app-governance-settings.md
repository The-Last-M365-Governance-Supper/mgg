# `graph-app-governance-settings`

The tenant settings that govern applications, read with three single calls and landed as one row per setting, with the raw object as JSON text next to it. Optional; built and tested offline, **not yet run against a tenant**.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph`, v1.0 |
| File | [collectors\graph-app-governance-settings.ps1](../../collectors/graph-app-governance-settings.ps1) |
| Tables | `Entra_AppGovSetting`, `Entra_AppGovObject` |
| Declared indexes | `Entra_AppGovSetting(SourceObject, Setting)` |
| Permission | Microsoft Graph `Policy.Read.All` (application, read-only) |
| Status | Preview: offline tests only (optional) ([status.md](../status.md)) |

## Endpoints (checked against the documentation on 2026-12-24)

All three are v1.0 and, for the application permission, list **`Policy.Read.All` as the least privileged** (the higher ones are the `Policy.ReadWrite.*` permissions, which are not asked for; `Directory.Read.All` is also accepted for the consent policy and is broader).

| Call | Reads | Documentation |
|---|---|---|
| `GET /policies/authorizationPolicy` | may users register applications (`defaultUserRolePermissions.allowedToCreateApps`), which permission grant policies are assigned to the default user role (`defaultUserRolePermissions.permissionGrantPoliciesAssigned`: what users may consent to), `allowUserConsentForRiskyApps`, guest role, invitations | <https://learn.microsoft.com/en-us/graph/api/authorizationpolicy-get?view=graph-rest-1.0> |
| `GET /policies/adminConsentRequestPolicy` | `isEnabled` (the admin consent workflow), `notifyReviewers`, `remindersEnabled`, `requestDurationInDays`, `version`, `reviewers[]` (`query`, `queryType`) | <https://learn.microsoft.com/en-us/graph/api/adminconsentrequestpolicy-get?view=graph-rest-1.0> |
| `GET /policies/defaultAppManagementPolicy` | the tenant application management policy: `isEnabled`, `applicationRestrictions` and `servicePrincipalRestrictions` with `passwordCredentials[]` and `keyCredentials[]` (`restrictionType`, `maxLifetime`, `restrictForAppsCreatedAfterDateTime`, `state`) | <https://learn.microsoft.com/en-us/graph/api/tenantappmanagementpolicy-get?view=graph-rest-1.0> |

What the documentation changed against the brief: nothing in the endpoints or the permission (`Policy.Read.All` for all three). The per-application policies and their assignments are **not** in this feed: listing what a policy applies to needs `Application.Read.All` in addition ([graph-app-management-policies](graph-app-management-policies.md)), so they are a separate feed and a customer can grant `Policy.Read.All` without it.

## What it writes

`Entra_AppGovSetting`, one row per setting: `SourceObject` (`authorizationPolicy`, `adminConsentRequestPolicy`, `defaultAppManagementPolicy`), `Setting`, `Value`, `CollectedUtc`.

- **Every property** of the returned object is a row, named by its dotted path as Graph names it (`defaultUserRolePermissions.allowedToCreateApps`); a boolean is `true` or `false`, a list of plain values is joined with `;`, a null is a row with a null value. A property Microsoft adds later appears as a row without a change of the file.
- Application management restrictions are named by their type: `applicationRestrictions.passwordCredentials.passwordLifetime.maxLifetime`, `...passwordLifetime.restrictForAppsCreatedAfterDateTime`, `...passwordAddition.state`, `applicationRestrictions.keyCredentials.asymmetricKeyLifetime.maxLifetime`; a `...<type>` row with the value `present` marks the restriction.
- Reviewers of the admin consent workflow: `reviewers[0]` with the value `user:<id>` or `group:<id>` (`role:` for a role query, `other:` for any other query): **kind and id only**, no query text, no names.
- Two derived rows: `Present` (`true`, or `false` when the call answered 404, which is a row and not a failure) and, for the authorization policy, `Derived.UserConsentMode`: `None` (no permission grant policy: users may not consent), `LowImpact` (only `ManagePermissionGrantsForSelf.microsoft-user-default-low`), `AllAppsLegacy` (`...microsoft-user-default-legacy`), `Custom` (anything else).

`Entra_AppGovObject`: `SourceObject`, `ObjectId`, `Json` (the object as returned, compact JSON text), `CollectedUtc`: nothing Microsoft adds is lost.

## Failure and permission

A `403` ends the run with one line that names the permission: `graph-app-governance-settings: access denied (HTTP 403) on /policies/...: the tenant policies need the Microsoft Graph application permission Policy.Read.All (read-only, admin consent). Nothing was written; nothing is worked around.`

## Known limits and open `VERIFY ON TENANT` marks

That the three calls answer for an application with only `Policy.Read.All`; the answer of `adminConsentRequestPolicy` on a tenant where the workflow was never configured; the names of permission grant policies beyond the two built-in ones.

## Tests

`tests\Test-AppSettingsFeeds.ps1`.
