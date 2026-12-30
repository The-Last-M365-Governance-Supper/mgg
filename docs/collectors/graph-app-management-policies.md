# `graph-app-management-policies`

The custom application management policies (limits on secret and certificate lifetime, blocking of password credentials, enforcement dates) and the applications and service principals each one is assigned to. Optional; built and tested offline, **not yet run against a tenant**.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph`, v1.0 |
| File | [collectors\graph-app-management-policies.ps1](../../collectors/graph-app-management-policies.ps1) |
| Tables | `Entra_AppMgmtPolicySetting`, `Entra_AppMgmtPolicyObject`, `Entra_AppMgmtPolicyAssignment` |
| Declared indexes | `Entra_AppMgmtPolicySetting(PolicyId)`, `Entra_AppMgmtPolicyAssignment(AppId)`, `(ObjectId)`, `(PolicyId)` |
| Permission | Microsoft Graph `Policy.Read.All` **and** `Application.Read.All` (application, read-only) |
| Status | Preview: offline tests only (optional) ([status.md](../status.md)) |

## Why a separate feed

`GET /policies/appManagementPolicies` needs `Policy.Read.All`; `GET /policies/appManagementPolicies/{id}/appliesTo` needs **`Application.Read.All` and `Policy.Read.All`** (documentation, 2026-12-24). The tenant settings feed ([graph-app-governance-settings](graph-app-governance-settings.md)) needs `Policy.Read.All` alone, so the two are separate and a customer can grant one without the other.

## Endpoints (v1.0, checked 2026-12-24)

- `GET /policies/appManagementPolicies` (`$select`, `$filter`, `$top`): <https://learn.microsoft.com/en-us/graph/api/appmanagementpolicy-list?view=graph-rest-1.0>. Each policy: `id`, `displayName`, `description`, `isEnabled`, `restrictions.passwordCredentials[]` and `restrictions.keyCredentials[]` (`restrictionType`, `maxLifetime`, `restrictForAppsCreatedAfterDateTime`, `state`).
- `GET /policies/appManagementPolicies/{id}/appliesTo?$select=id,appId,displayName`: <https://learn.microsoft.com/en-us/graph/api/appmanagementpolicy-list-appliesto?view=graph-rest-1.0>. The applications and service principals (`@odata.type`) the policy is assigned to.
- Restriction types in the documentation's example: `passwordAddition`, `passwordLifetime`, `symmetricKeyAddition`, `symmetricKeyLifetime`, `asymmetricKeyLifetime`.

Requests: 1 (the list) + 1 per policy (+ pages). A tenant has a handful of custom policies. No `$top` is sent to `appliesTo` (the documentation does not state a maximum): `VERIFY ON TENANT`.

## What it writes

- `Entra_AppMgmtPolicySetting`: one row per setting of each policy (`PolicyId`, `SourceObject` = `appManagementPolicy`, `Setting`, `Value`, `CollectedUtc`), flattened like the tenant settings (`isEnabled`, `restrictions.passwordCredentials.passwordLifetime.maxLifetime`, `...restrictForAppsCreatedAfterDateTime`, `...state`).
- `Entra_AppMgmtPolicyObject`: `PolicyId`, `Json` (the policy as returned), `CollectedUtc`.
- `Entra_AppMgmtPolicyAssignment`: one row per object a policy is assigned to: `PolicyId`, `PolicyDisplayName`, `PolicyIsEnabled` (`true`/`false`), `ObjectType` (`application` or `servicePrincipal`), `ObjectId`, `AppId`, `DisplayName`, `CollectedUtc`. **An object here is governed by that custom policy instead of the tenant default policy**: these are the applications a report calls exempt when the custom policy is weaker than the default one.

A policy whose id is not a GUID is not used (the id goes into an address).

## Failure and permission

A `403` ends the run with one line that names `Policy.Read.All` and `Application.Read.All`; nothing is worked around.

## Tests

`tests\Test-AppSettingsFeeds.ps1`.
