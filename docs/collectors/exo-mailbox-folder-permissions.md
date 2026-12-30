# `exo-mailbox-folder-permissions`

Lists who holds which permission on every folder of every mailbox, one row per folder and user.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`), `maxAttempts: 3` |
| Connector | `exo` (Exchange Online cmdlets, not HTTP) |
| File | [collectors\exo-mailbox-folder-permissions.ps1](../../collectors/exo-mailbox-folder-permissions.ps1) |
| Item key | user principal name, from `keys: from Exo_Mailbox_Current select UserPrincipalName` (so `exo-mailboxes` must have landed first) |
| Tables | `Exo_FolderPermission`, `Exo_FolderPermissionVisit` |
| Declared indexes | `Exo_FolderPermission(Mailbox)`, `Exo_FolderPermissionVisit(Mailbox)` |

## Endpoints

Cmdlets of `ExchangeOnlineManagement`, no HTTP path:

1. `Get-EXOMailboxFolderStatistics -Identity <upn>`: the folders of the mailbox.
2. `Get-EXOMailboxFolderPermission -Identity "<upn>:<FolderId>"`: once per folder.

The optional setting `collectors.exo-mailbox-folder-permissions.folderTypes` (a list such as `["Calendar", "Inbox"]`) keeps only folders whose `FolderType` is in the list; empty or absent means all folders.

## Permission

`Exchange.ManageAsApp (application) and a view-only Exchange role for the app`. The guard `Assert-MggExoReadOnly` accepts the file: it calls `Get-*` cmdlets, `*-Mgg*` commands, its own function `Test-NotFound` and listed utilities only.

## Paging and batching

No paging in the HTTP sense: each cmdlet returns its list. One call for the folders, then one call per folder, so the cost of one item grows with the number of folders. There is no batching.

## What it writes

`Exo_FolderPermission`: `Mailbox`, `FolderId`, `FolderPath`, `FolderType`, `User` (display name, else the user's text), `UserType`, `UserSmtpAddress`, `AccessRights` (a list, stored as JSON text), `SharingPermissionFlags`.

`Exo_FolderPermissionVisit`: `Mailbox`, `State` (`Active` or `NotFound`), `FolderCount`, `PermissionCount`, `FoldersSkipped`.

## State and resume

Visit feed: see [README.md](README.md). A mailbox for which the statistics call fails with a not-found error is an answer, not a failure: it lands as `State = NotFound` with zero counts. A folder whose permission call reports not found is counted in `FoldersSkipped`. Any other error is thrown and the item gets outcome `Error` (retry ladder, then parked until its next cycle).

## Throttling

Exchange calls are not counted in `HttpMinute` and not paced ([throttling.md](../throttling.md) section 2). The file makes no retry of its own. For a large mailbox the number of calls per item is the number of folders; `folderTypes` is the lever.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file:

- "VERIFY ON TENANT: the exact exception type and text of a mailbox (or folder) that does not exist." The pattern in `Test-NotFound` is described there as "a guess that covers that text and its relatives".
- "VERIFY ON TENANT: that this call is the one that fails first for a missing mailbox."
- "VERIFY ON TENANT: the identity "<upn>:<folder id>" (the FolderId of the statistics). The alternative is "<upn>:<folder path>", which fails for folder names that contain a slash."
- "VERIFY ON TENANT: property of the user object (Default, Anonymous, Internal, External)" (`UserType`).
- "VERIFY ON TENANT: empty for Default and Anonymous" (`UserSmtpAddress`).
- "VERIFY ON TENANT: empty unless the folder is a shared calendar" (`SharingPermissionFlags`).

## Tests

`tests\Test-Exo.ps1` (the cmdlets are global fake functions; module never imported), `tests\MailboxFixture.ps1` (landed rows for the mailboxes report), `tests\Test-StoreProvider.ps1` (`K5`: the `keys:` neutral form gives the keys the SQL gave), `tests\Test-SecurityClaims.ps1` (`W4`: the file passes the Exchange read-only guard).
