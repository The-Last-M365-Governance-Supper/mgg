# `exo-mailboxes`

Lists every mailbox of the tenant (user, shared, room, equipment), one row per mailbox, with the properties a governance report starts from.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `exo` |
| File | [collectors\exo-mailboxes.ps1](../../collectors/exo-mailboxes.ps1) |
| Tables | `Exo_Mailbox` |
| Declared indexes | `Exo_Mailbox(UserPrincipalName)`, `Exo_Mailbox(PrimarySmtpAddress)`, `Exo_Mailbox(ExternalDirectoryObjectId)` |

## Endpoints

`Get-EXOMailbox -ResultSize Unlimited -Properties <list> | Select-Object <list>`, piped into `Write-MggRow -Table Exo_Mailbox`. The property list is in the file: identity and address fields (`ExternalDirectoryObjectId`, `UserPrincipalName`, `PrimarySmtpAddress`, `EmailAddresses`, `Alias`), state (`AccountDisabled`, `HiddenFromAddressListsEnabled`, `LitigationHoldEnabled`, `RetentionHoldEnabled`, `AuditEnabled`), forwarding, archive and quota fields, resource fields, `GrantSendOnBehalfTo`, and `CustomAttribute1` to `CustomAttribute15`.

The setting `collectors.exo-mailboxes.properties` (a list) replaces the property list. `UserPrincipalName`, `ExternalDirectoryObjectId` and `RecipientTypeDetails` are always added when missing, "other feeds key on them".

## Permission

`Exchange.ManageAsApp (application) and a view-only Exchange role for the app`.

## Paging and batching

None in the engine: `-ResultSize Unlimited` asks the cmdlet for everything. Rows reach the sink from the pipeline in batches of 500.

## What it writes

`Exo_Mailbox`: one column per property of the list. Values that are lists (for example `EmailAddresses`) are stored as JSON text; text forms of objects such as an SMTP address become one value (`Write-MggRow` normalisation).

## State and resume

Sweep: see [README.md](README.md). The `_Current` view of `Exo_Mailbox` is what the visit feeds of Exchange use as their item list, so a failed load leaves the previous mailbox list in force.

## Throttling

Exchange calls are not counted or paced. A single long call: there is no retry in the file.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: that every name is accepted by -Properties and returned by Get-EXOMailbox (an unknown name makes the cmdlet fail, which fails the load, so it is noticed at the first run). Least sure: ArchiveQuota, ArchiveWarningQuota, AutoExpandingArchiveEnabled, ResourceCapacity, ResourceCustom (set by a property set, not by default; the explicit list should be enough, but this was not seen to work)."

## Tests

`tests\Test-Exo.ps1` (`X1` header, `X4` only the listed and forced properties are columns), report suites over landed rows (`tests\Test-MailboxReport.ps1`, `tests\Test-RoomReport.ps1`, `tests\Test-HomeReport.ps1`, `tests\Test-LicenceReclaim.ps1`), `tests\Test-Setup.ps1`.
