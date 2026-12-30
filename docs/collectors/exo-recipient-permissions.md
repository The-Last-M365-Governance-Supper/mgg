# `exo-recipient-permissions`

Lists the Send As permission on every recipient of the tenant, one row per entry.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `exo` |
| File | [collectors\exo-recipient-permissions.ps1](../../collectors/exo-recipient-permissions.ps1) |
| Tables | `Exo_RecipientPermission` |
| Declared indexes | none |

## Endpoints

`Get-EXORecipientPermission -ResultSize Unlimited | Select-Object Identity, Trustee, AccessControlType, AccessRights, IsInherited, InheritanceType`, one call for the whole tenant, piped into `Write-MggRow`.

## Permission

`Exchange.ManageAsApp (application) and a view-only Exchange role for the app`.

## Paging and batching

None: one call. Rows are flushed to the store every 500.

## What it writes

`Exo_RecipientPermission`: `Identity`, `Trustee`, `AccessControlType`, `AccessRights`, `IsInherited`, `InheritanceType`. `AccessRights` is a list and is stored as JSON text.

## State and resume

Sweep: see [README.md](README.md).

## Throttling

Exchange calls are not counted or paced. Because the whole tenant is one call, a failure anywhere fails the load; there is no partial result.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that the call without -Identity returns the whole tenant with -ResultSize Unlimited, and how long it takes."

## Tests

`tests\Test-Exo.ps1`, `tests\MailboxFixture.ps1`, `tests\Test-MailboxReport.ps1` (landed rows).
