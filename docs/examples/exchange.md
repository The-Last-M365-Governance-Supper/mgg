# Example: Exchange mailboxes, permissions and statistics

This example collects every mailbox of the tenant once a day, and once a week the folder permissions of every folder of every mailbox. It is written for an administrator who knows Exchange PowerShell. You do not need to know anything else about this project to read it.

Exchange is the one place where the project does not call a REST endpoint itself. The Exchange collectors call the real cmdlets of the `ExchangeOnlineManagement` module, because that module is much faster than a hand-made call to the same service. Everything else in the project (store, schedule, retries, freshness views) works the same.

## Prerequisites

1. **The module, installed by you.** `ExchangeOnlineManagement` must be installed on the host (`Install-Module ExchangeOnlineManagement -Scope AllUsers`). This project never installs it and never imports it at start. If it is missing, the Exchange feeds are skipped and the runner logs `waiting feed=<name> reason=exchange-module-missing`; the other feeds run as usual.
2. **An app registration with the `Exchange.ManageAsApp` application permission** (admin consent given), using the same certificate as the other collectors (`auth.thumbprint`, or `auth.pfxPath` with `auth.pfxPasswordEnv`).
3. **A view-only Exchange role for the app.** Assign the app's service principal an Entra role such as Global Reader, or a custom Exchange role group that holds only the View-Only roles (View-Only Recipients, View-Only Configuration). This is the real protection: the app can read and nothing else. The project also checks the collector code (see below), but that check only catches mistakes.
4. **The config block** in `config\mgg.json`:

```json
"exo": { "organization": "contoso.onmicrosoft.com" }
```

The block is optional. Without it the organization is `<tenantName>.onmicrosoft.com`. To switch the Exchange feeds off, disable them with `Set-MggFeed -Enabled $false` or remove the two files.

## The two collectors

### `collectors\exo-mailboxes.ps1`

```powershell
<#mgg
name: exo-mailboxes
shape: sweep
connector: exo
cadenceMinutes: 1440
tables: Exo_Mailbox
...
#>
param($Item, $Context)

$properties = 'ExternalDirectoryObjectId', 'UserPrincipalName', ... 'DeliverToMailboxAndForward'

Get-EXOMailbox -ResultSize Unlimited -Properties $properties | Select-Object $properties | Write-MggRow -Table Exo_Mailbox
```

- The block between `<#mgg` and `#>` tells the runner what the file is. `shape: sweep` means "run once and read everything"; `connector: exo` means "this file calls Exchange cmdlets"; `cadenceMinutes: 1440` means once a day; `tables:` lists the only table the file may write to.
- `param($Item, $Context)` is required in every collector. A sweep gets `$null` as `$Item`.
- `$properties` is the list of mailbox properties we want. `Get-EXOMailbox` returns only a small default set, so the list is asked for explicitly.
- `Get-EXOMailbox -ResultSize Unlimited -Properties $properties` is the same call you would type in a console.
- `Select-Object $properties` keeps exactly those columns.
- `Write-MggRow -Table Exo_Mailbox` receives the objects from the pipeline and stores one row per mailbox. Guids, enums, dates and lists are converted to something the database can hold (a list becomes JSON text). Property names that are not valid column names are cleaned (`my-prop` becomes `my_prop`).

### `collectors\exo-mailbox-folder-permissions.ps1`

```powershell
<#mgg
name: exo-mailbox-folder-permissions
shape: visit
connector: exo
cadenceMinutes: 10080
tables: Exo_FolderPermission, Exo_FolderPermissionVisit
keys: SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current
#>
param($Item, $Context)
$upn = ([string]$Item.key).Trim()
...
try { $folders = @(Get-EXOMailboxFolderStatistics -Identity $upn) }
catch { ...a missing mailbox becomes a NotFound row... }
foreach ($f in $folders) {
    $perms = @(Get-EXOMailboxFolderPermission -Identity "${upn}:$($f.FolderId)")
    foreach ($p in $perms) { Write-MggRow -Table Exo_FolderPermission -Row ([ordered]@{ ... }) }
}
Write-MggRow -Table Exo_FolderPermissionVisit -Row ([ordered]@{ Mailbox = $upn; State = 'Active'; FolderCount = ...; PermissionCount = ... })
```

- `shape: visit` means "run once per item"; the items come from `keys:`, a SELECT on the result of the first collector. Here the item is a mailbox's user principal name, and `$Item.key` holds it.
- `Get-EXOMailboxFolderStatistics` lists the folders of that one mailbox.
- For each folder, `Get-EXOMailboxFolderPermission` is called with the identity `<upn>:<folder id>`. A folder id is used instead of a path because a path breaks on folder names that contain a slash.
- One row in `Exo_FolderPermission` per folder and user: mailbox, folder id, folder path, folder type, user, user type, SMTP address, the access rights (a list, stored as JSON) and the sharing flags.
- One row in `Exo_FolderPermissionVisit` per mailbox: `State` is `Active` or `NotFound`, plus `FolderCount`, `PermissionCount` and `FoldersSkipped` (folders that vanished while reading).
- A mailbox that no longer exists is not an error. It becomes a `NotFound` row, and the mailbox leaves the item list when the next daily `exo-mailboxes` run no longer lists it.
- Optional setting. To read only some folder types, put this in `config\mgg.json`:

```json
"collectors": { "exo-mailbox-folder-permissions": { "folderTypes": ["Calendar", "Inbox"] } }
```

  Without the setting, all folders are read. The names are the `FolderType` values that `Get-EXOMailboxFolderStatistics` returns, compared without regard to case.

## More feeds: statistics, permissions, calendar settings

Five more feeds read the same kind of data. They follow the same rules: one row per object as Exchange returns it, no joins, no name resolution, no filtering. Inherited entries and `SELF` entries are rows like any other. What to ignore is decided later, in a view that you write.

| Feed | Shape | Cadence | Calls | Tables |
|---|---|---|---|---|
| `exo-mailboxes` (extended) | sweep | daily | one call for the whole tenant | `Exo_Mailbox` |
| `exo-recipient-permissions` | sweep | daily | one call for the whole tenant | `Exo_RecipientPermission` |
| `exo-mailbox-statistics` | visit | weekly | one or two calls per mailbox | `Exo_MailboxStatistics`, `Exo_MailboxStatisticsVisit` |
| `exo-mailbox-permissions` | visit | weekly | one call per shared, room, equipment or scheduling mailbox | `Exo_MailboxPermission`, `Exo_MailboxPermissionVisit` |
| `exo-calendar-processing` | visit | weekly | one call per room or equipment mailbox | `Exo_CalendarProcessing`, `Exo_CalendarProcessingVisit` |
| `exo-mail-contacts` | sweep | daily | two calls for the whole tenant (`Get-MailContact`, `Get-MailUser`) | `Exo_MailContact` |
| `exo-distribution-groups` | sweep | daily | one call for the whole tenant | `Exo_DistributionGroup` |
| `exo-dynamic-distribution-groups` | sweep | daily | one call for the whole tenant | `Exo_DynamicDistributionGroup` |
| `exo-dynamic-distribution-group-members` | visit | weekly | one call per dynamic group, returning the whole member list | `Exo_DynamicDistributionGroupMember`, `Exo_DynamicDistributionGroupMemberVisit` |

What a feed costs:

- **A sweep is one call.** Its time grows with the size of the tenant, not with a number of round trips. `exo-recipient-permissions` calls `Get-EXORecipientPermission -ResultSize Unlimited` without `-Identity`. That is Send As for every recipient in the tenant.
- **A visit is one or two calls per mailbox.** `exo-mailbox-statistics` makes two for every mailbox: the second one, with `-Archive`, is made even when the mailbox has no archive (that is an answer, not a failure). Setting `archive` to `false` leaves it out. `exo-mailbox-permissions` and `exo-calendar-processing` make one. Both read only a part of the mailboxes: their `keys` query selects by `RecipientTypeDetails` from `Exo_Mailbox_Current`. User mailboxes are not read.
- `exo-mailbox-statistics` is the expensive one, because every mailbox is a key. Start it with `-MaxItems 20`.

**Send on Behalf needs no feed.** It is the column `GrantSendOnBehalfTo` of `Exo_Mailbox` (a list, stored as JSON). Send As is `Exo_RecipientPermission`. Full Access is `Exo_MailboxPermission`.

### The columns

- `Exo_Mailbox` keeps the 16 columns it had and adds `ExchangeGuid, Name, Alias, EmailAddresses, Office, GrantSendOnBehalfTo, ArchiveGuid, ArchiveName, ArchiveQuota, ArchiveWarningQuota, AutoExpandingArchiveEnabled, IssueWarningQuota, ProhibitSendQuota, ProhibitSendReceiveQuota, RetentionPolicy, ResourceCapacity, ResourceCustom, IsShared, IsResource`. Quotas are stored as text, as Exchange prints them.
- `Exo_MailboxStatistics`: `Mailbox, Archive` (0 primary, 1 archive), `DisplayName, MailboxGuid, ItemCount, TotalItemSize, TotalItemSizeBytes, DeletedItemCount, TotalDeletedItemSize, TotalDeletedItemSizeBytes, LastLogonTime, LastUserActionTime, LastInteractionTime, IsArchiveMailbox`. The size text is stored as returned (`1.5 GB (1,610,612,736 bytes)`). The `...Bytes` column is the number in brackets, or empty when there is none. `Exo_MailboxStatisticsVisit`: `Mailbox, State` (`Active` or `NotFound`), `HasArchive`.
- `Exo_MailboxPermission`: `Mailbox, User, AccessRights` (list), `IsInherited, Deny, InheritanceType`. `Exo_MailboxPermissionVisit`: `Mailbox, State, PermissionCount`.
- `Exo_RecipientPermission`: `Identity, Trustee, AccessControlType, AccessRights` (list), `IsInherited, InheritanceType`.
- `Exo_CalendarProcessing`: `Mailbox` and the booking settings (`AutomateProcessing, AllowConflicts, BookingWindowInDays, ...`). `BookInPolicy, RequestInPolicy, RequestOutOfPolicy` and `ResourceDelegates` are lists. `Exo_CalendarProcessingVisit`: `Mailbox, State`.

### Settings

All are optional. They go under `collectors.<name>` in `config\mgg.json`.

```json
"collectors": {
  "exo-mailboxes": { "properties": ["DisplayName", "CustomAttribute1", "CustomAttribute2"] },
  "exo-mailbox-statistics": { "archive": false }
}
```

- `exo-mailboxes.properties` (list): replaces the property list. `UserPrincipalName`, `ExternalDirectoryObjectId` and `RecipientTypeDetails` are always added when they are missing, because the visit feeds key on them. Use it to read a property that is not in the default list. A name Exchange does not know makes the load fail with a clear message.
- `exo-mailbox-statistics.archive`: `false` skips the second call. Absent or any other value: the archive is read too.

### Resolving a trustee

The feeds do not resolve names. `Trustee` and `User` hold what Exchange returned: a display name, a `DOMAIN\name` or a user principal name, depending on the mailbox. Resolve in SQL, in a view that you create in your own database. The product does not ship it.

```sql
CREATE VIEW Contoso_SendAs AS
SELECT p.Identity,
       p.Trustee,
       m.UserPrincipalName AS TrusteeUpn,
       m.RecipientTypeDetails AS TrusteeType
FROM Exo_RecipientPermission_Current p
LEFT JOIN Exo_Mailbox_Current m
       ON lower(m.UserPrincipalName) = lower(p.Trustee)
       OR lower(m.PrimarySmtpAddress) = lower(p.Trustee)
       OR lower(m.Name) = lower(p.Trustee)
WHERE p.IsInherited = 0
  AND p.Trustee <> 'NT AUTHORITY\SELF';
```

The `WHERE` line is the view's decision, not the feed's. Change it as you need. A trustee that matches no mailbox (a security group, for example) comes back with empty `TrusteeUpn`.

Full Access works the same way against `Exo_MailboxPermission_Current` and its `User` column. To list the shared mailboxes nobody has access to besides `SELF`:

```sql
SELECT m.UserPrincipalName
FROM Exo_Mailbox_Current m
WHERE m.RecipientTypeDetails = 'SharedMailbox'
  AND NOT EXISTS (SELECT 1 FROM Exo_MailboxPermission_Current p
                  WHERE p.Mailbox = m.UserPrincipalName
                    AND p.IsInherited = 0 AND p.Deny = 0 AND p.User <> 'NT AUTHORITY\SELF');
```

Mailbox size in bytes, largest first:

```sql
SELECT Mailbox, Archive, TotalItemSizeBytes FROM Exo_MailboxStatistics_Current ORDER BY TotalItemSizeBytes DESC;
```

## Why two files and not one pipeline

You could write `Get-EXOMailbox | Get-EXOMailboxFolderStatistics | Get-EXOMailboxFolderPermission`. It works for a small tenant and breaks for a large one:

- **Resume.** A tenant has many mailboxes and every mailbox has many folders. If the run stops after hour two, the one-pipeline version starts again from the beginning. With two files the runner remembers which mailboxes are done and carries on with the rest.
- **Retry.** A mailbox that fails (throttling, a timeout) is retried by itself, a few times, without repeating the other mailboxes. After that it is parked and shows up in the freshness view; the others are not held back.
- **Freshness per mailbox.** Each mailbox has its own "last successful read" time. A report can show exactly which mailboxes are older than a week.
- **Separate cadence.** The mailbox list is cheap and changes daily; folder permissions are expensive and are read weekly.

## Running only these feeds

From the project folder:

```powershell
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed exo-mailboxes
pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed exo-mailbox-folder-permissions -MaxItems 20
```

`-Feed` runs the named feed now, due or not. `-MaxItems 20` limits a visit feed to 20 mailboxes in this pass, which is a good first test. The second feed waits (logs `waiting`) until the first one has produced `Exo_Mailbox` at least once.

## Looking at the result

The tables are in the SQLite file named by `database` in the config. Each table has a `_Current` view that shows only the data of the last good run; use the view, not the table.

```sql
SELECT UserPrincipalName, RecipientTypeDetails, WhenCreated FROM Exo_Mailbox_Current;
SELECT Mailbox, FolderPath, User, AccessRights FROM Exo_FolderPermission_Current WHERE User <> 'Default' AND User <> 'Anonymous';
SELECT State, COUNT(*) FROM Exo_FolderPermissionVisit_Current GROUP BY State;
SELECT * FROM Feed_Freshness WHERE Feed LIKE 'exo-%';
SELECT * FROM Visit_Freshness WHERE Feed = 'exo-mailbox-folder-permissions';
```

`pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List` prints the two freshness views without running anything.

## Adapting it to another per-mailbox cmdlet

For example, mobile devices (`Get-EXOMobileDeviceStatistics`) instead of folder permissions. The shipped `exo-mailbox-permissions.ps1` is a finished example of this recipe:

1. Copy `exo-mailbox-folder-permissions.ps1` to `exo-mobile-devices.ps1`. Change `name:` to the same name as the file, and the two table names in `tables:`.
2. Keep `keys:` as it is: it lists the mailboxes.
3. Replace the folder part with your cmdlet: `Get-EXOMobileDeviceStatistics -Mailbox $upn | Select-Object DeviceId, DeviceType, LastSuccessSync | Write-MggRow -Table <your table>`.
4. Keep the visit row at the end (`Active` or `NotFound`) so the freshness views stay meaningful.
5. Run it with `-Feed exo-mobile-devices -MaxItems 5`.

Allowed in an Exchange collector: any `Get-*` command, any `*-Mgg*` command, functions you define in the same file, and a short list of utility commands (`Select-Object`, `Where-Object`, `ForEach-Object`, `Sort-Object`, `Group-Object`, `Measure-Object`, `ConvertTo-Json`, `ConvertFrom-Json`, `Write-Verbose`, `Write-Output`, `Out-Null` and a few more, with their usual aliases). A file with `Set-Mailbox`, `Remove-*`, `Invoke-Expression`, or `&` followed by a variable is refused when the runner starts; it is logged as invalid and not run, and the other feeds continue. This check only protects against mistakes. It does not look inside .NET method calls. The view-only role of the app is what really prevents changes.

## What is not verified

This was written without access to a tenant. The cmdlet names and parameters used for the connection, `Get-EXOMailbox` and `Get-EXOMailboxFolderStatistics` / `Get-EXOMailboxFolderPermission` were checked against the installed module offline. These were not, and are marked `VERIFY ON TENANT` in the files:

- Whether every property in the `exo-mailboxes` list is accepted by `-Properties` (an unknown name makes the first run fail with a clear message; remove or correct the name).
- The identity form `<upn>:<folder id>` for `Get-EXOMailboxFolderPermission`. The alternative is `<upn>:<folder path>`.
- The exact error a missing mailbox or folder raises. The collector recognises it by text (`couldn't be found`, `NotFound`, and similar). If your tenant words it differently, a missing mailbox will show as a failed item instead of a `NotFound` row.
- The shape of the `User` object of a permission entry (`DisplayName`, `UserType`, `ADRecipient.PrimarySmtpAddress`) and whether `SharingPermissionFlags` is filled outside shared calendars.
- Whether the app, with the view-only role, may read the permissions of all folder types, and how long a full run takes for a large tenant.
- The app-only connection itself (`Connect-ExchangeOnline -AppId -Organization -CertificateThumbprint`, or the pfx form) has not been run against Exchange.
- The five feeds of the section "More feeds": the properties of the extended `exo-mailboxes` list (the names exist in the module's mailbox type; that `-Properties` returns each one was not seen), the properties of `Get-EXOMailboxStatistics` (they are always asked for with `-Properties`; whether that is needed was not seen), what `-Archive` does for a mailbox without an archive (nothing, or an error; both are handled), that `Get-EXOMailboxPermission` returns `User, AccessRights, IsInherited, Deny, InheritanceType` as plain properties, that `Get-EXORecipientPermission` without `-Identity` returns the whole tenant and how long that takes, and that `Get-CalendarProcessing` (a classic cmdlet, not in the module's own list) is available to the app and returns every column of `Exo_CalendarProcessing`.
