# `graph-app-audit-entries`

What was done to which application, and by what kind of actor (never which person): the directory audit entries that concern applications and service principals, one row per entry and target, with the modified properties (old and new value) as child rows. Optional; built and tested offline, **not yet run against a tenant**.

| | |
|---|---|
| Shape | delta, daily (`cadenceMinutes: 1440`); the cursor is the feed state |
| Connector | `graph`, **v1.0** (absolute URL on the connector's host) |
| File | [collectors\graph-app-audit-entries.ps1](../../collectors/graph-app-audit-entries.ps1) |
| Tables | `Entra_AppAuditEntry`, `Entra_AppAuditProperty`, `Entra_AppAuditRead` |
| Declared indexes | `Entra_AppAuditEntry(TargetId)`, `(ActorAppId)`, `(EntryId)`; `Entra_AppAuditProperty(EntryId, TargetIndex)`; `Entra_AppAuditRead(Day)` |
| Permission | Microsoft Graph `AuditLog.Read.All` (application, read-only) |
| Status | Preview: offline tests only (optional) ([status.md](../status.md)) |

## The person who acted is not landed

MGG reports what was changed and the kind of actor, never the person who did it. The tables hold no id, display name, sign-in name, IP address, browser or location of an initiator: `ActorKind = person` is all that is kept of a person, and the initiator's user part is looked at only to tell a person from an application. `additionalDetails` (user agents and the like) is not requested. The test `A5b` fails when a value of the initiator appears in any row, and `A5c` fails when any column could hold an actor identity (it also fails when the actor columns are anything other than the four above). Names that remain are the names of the **targets** (the application, the service principal, an owner who was added), which are objects of the tenant and not actors.

## Endpoint (checked against the documentation on 2026-12-24)

`GET https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?$filter=category eq 'ApplicationManagement' and activityDateTime ge <midnight> and activityDateTime le <next midnight>&$top=1000&$select=id,activityDateTime,activityDisplayName,category,result,resultReason,operationType,loggedByService,correlationId,initiatedBy,targetResources`, once per category.

- **Version.** v1.0 (the "List directoryAudits" page, v1.0 view). Confirmed as the brief says.
- **Permission.** `AuditLog.Read.All` (application) is the least privileged; `Directory.Read.All` also works and is broader; not asked for. Reports Reader, Security Administrator or Security Reader are the delegated roles.
- **Filter.** `eq`, `ge`, `le` and `startswith` are documented (no `lt`, no stated `or` between categories): one call series per category, and an entry at exactly the next midnight is dropped (it belongs to the next day). `$top`, `$orderby` and `$skiptoken` are supported.
- **Page size.** The page does not state a maximum for this endpoint; the collector asks for 1,000 (setting `pageSize`) and follows `@odata.nextLink`. `VERIFY ON TENANT`.
- **Retention.** Audit logs: 7 days with Entra ID Free, 30 days with P1 and P2 (Microsoft Entra data retention page). The window never reaches back further than `retentionDays` (30).
- **Categories and activities** (Microsoft Entra audit log activity reference): category `ApplicationManagement` holds "Add owner to application", "Remove owner from application", "Add owner to service principal", "Remove owner from service principal", "Update application - Certificates and secrets management", "Add service principal credentials", "Remove service principal credentials", "Consent to application", "Restore consent", "Add delegated permission grant", "Remove delegated permission grant", "Add app role assignment to service principal", "Remove app role assignment from service principal", "Add application", "Update application", "Delete application", "Add service principal", "Update service principal", and more. Directory role assignments are in category `RoleManagement` ("Add member to role", "Remove member from role", the PIM variants): that category also holds user and PIM entries, so **an entry of `RoleManagement` is kept only when one of its targets is an application or a service principal** (setting `roleTargetKinds`, default `ServicePrincipal,Application`). Consent and app role grants are `ApplicationManagement` activities as the reference lists them.

Addresses: <https://learn.microsoft.com/en-us/graph/api/directoryaudit-list?view=graph-rest-1.0>, <https://learn.microsoft.com/en-us/entra/identity/monitoring-health/reference-audit-activities>, <https://learn.microsoft.com/en-us/entra/identity/monitoring-health/reference-reports-data-retention>.

## Window and state

The same rules as [graph-app-token-issues](graph-app-token-issues.md): complete past UTC days; first run `firstRunDays` (7); cursor `state.lastDay` saved with the `Complete` load only; `retentionDays` 30, `maxDaysPerRun` 31, `settleHours` 3, `fromDay`, `asOfUtc`; a day is written only when read to the end; the cursor never moves back; a day read again (`fromDay`, one-shot per value: the feed state records it as consumed and the same value is ignored afterwards) is replaced; a run without cursor (first install, or after a resync) is **refused** unless `acceptBaseline` is `true`, for the reason given in [graph-app-token-issues](graph-app-token-issues.md) ("A baseline is refused unless accepted"): a baseline hides every day landed before it. To re-read days keep the state and use `fromDay` (removal rows for the day in the entry and the property table, then the new rows).

## What it writes

`Entra_AppAuditEntry`, one row per entry and target (identity `Day`, `EntryId`, `TargetIndex`):

| Column | Meaning |
|---|---|
| `Day`, `ActivityUtc` | UTC day and the time of the entry (second precision) |
| `EntryId`, `TargetIndex` | the id of the audit entry; the position of the target within the entry (0, 1, ...) |
| `Activity`, `Category`, `OperationType`, `LoggedByService` | as Graph reports them |
| `Result`, `ResultReason` | `success` or `failure` and the reason (cut at `maxValueLength`) |
| `CorrelationId` | the correlation id of the audit entry |
| `ActorKind`, `ActorAppId`, `ActorServicePrincipalId`, `ActorAppName` | the kind of the actor: `person`, `application` or `none` (no initiator). For an application only: its application id, service principal id and display name. For a person nothing else: MGG is governance, not security, and never lands who did an action |
| `TargetKind`, `TargetId`, `TargetName` | the target's `type` (`Application`, `ServicePrincipal`, `User`, `Role`, ...), object id and display name. `TargetKind = 'Application'`: `TargetId` is the object id of the application (join to `Entra_Application.Id`); `ServicePrincipal`: join to `Entra_ServicePrincipal.Id` |

`Entra_AppAuditProperty`, one row per modified property of a target (identity `Day`, `EntryId`, `TargetIndex`, `PropertyIndex`): `PropertyName`, `OldValue`, `NewValue` (text as Graph gives it, usually JSON; `null` stays `null`), `Truncated` (1 when either value was cut at `maxValueLength`, default 400 characters), `Redacted` (1 when the values were replaced). Join to the entry on `EntryId` and `TargetIndex`.

`Entra_AppAuditRead`, one row per day: `Day`, `Categories`, `EntriesRead`, `EntryRows`, `PropertyRows`. A day without entries has a row here.

**Secret guard.** A credential value does not appear in this log, but a property whose name matches the pattern `secret|passw|pwd|token|private|key.?value|keytext|credential.?value|certificate.?value|bearer|client.?assertion` (setting `secretPropertyPattern`; replacing it replaces the default) has its old and new value replaced by `[not stored]` (a null stays null) and is flagged `Redacted = 1`. `KeyDescription` (the key's id, type, usage and display name, which an entry for added credentials carries) is not matched on purpose: it is metadata, and it is what tells which credential was added.

## Settings (`collectors.graph-app-audit-entries`)

`acceptBaseline` (default `false`), `firstRunDays` 7, `retentionDays` 30, `maxDaysPerRun` 31, `settleHours` 3, `pageSize` 1000, `fromDay`, `asOfUtc` (as in the token feed); `categories` (default `ApplicationManagement,RoleManagement`), `roleTargetKinds` (default `ServicePrincipal,Application`), `maxValueLength` (default 400), `secretPropertyPattern` (see above).

## Failure and permission

A `403` ends the run with one line that names the permission: `graph-app-audit-entries: access denied (HTTP 403): the directory audit log needs the Microsoft Graph application permission AuditLog.Read.All (read-only, admin consent). Nothing was written; nothing is worked around.`

## Volume

One day of `ApplicationManagement` entries is small on any tenant (the entries are changes made by people and deployments); the rows of a day are held until the day is read to the end and then written. Calls: at least one per category and day, one more per 1,000 entries.

## Known limits and open `VERIFY ON TENANT` marks

- The largest page the endpoint takes.
- That `$select` with `initiatedBy` and `targetResources` is accepted.
- The type names of targets as they really come (`Application`, `ServicePrincipal`, `User`, `Role`).
- Whether consent grants to an application by a user (not an administrator) appear in `ApplicationManagement` with the same activity names.

## Tests

`tests\Test-AppFeedCollectors.ps1` (actors, targets, child rows, secret guard, truncation, role filter, `403`, pinned address, replace of a day through the engine).
