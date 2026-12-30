# Report pack: mailbox access

The views are in `reports\mailboxes\views.sql`; the dashboards are described in [../grafana-mailboxes.md](../grafana-mailboxes.md). Install with
`pwsh -NoProfile -File src\Install-MggReport.ps1 -Report mailboxes`. Field sources: [data-mapping.md](data-mapping.md) (sections 2, 3, 7, 8); techniques: [patterns.md](patterns.md) (section 1, resolving a trustee string).

The report is built only on what the Exchange collectors land, plus the users feed for departments and for finding a person. It adds no collector and reads no group.

## Questions the report answers

1. Who can open a mailbox (Full Access and the rights beside it), send as it, send on its behalf, or see its folders?
2. Who can read the most mailboxes?
3. Which shared mailboxes does nobody have access to, and are they used?
4. Which mailboxes have not been used for a long time, and which are nearly full?
5. Which entries point at a deleted account, a disabled account, a name nobody has, or somebody outside the organisation?
6. Which folders are shared with everyone in the organisation, or with anyone?
7. What access was gained or lost since the previous load?

## Feeds and what each adds

Of the feeds of this pack, `exo-mailboxes`, `exo-recipient-permissions`, `exo-mailbox-folder-permissions`, `graph-users` and `graph-report-mailbox-usage` have completed a read-only run on a tenant; `exo-mailbox-permissions` and `exo-mailbox-statistics` are preview (offline tests only; see [../status.md](../status.md)). The report views have not been checked against a tenant by a person. The first two feeds give a first page; every other feed adds columns and rows, and a view that needs a feed that has not run says so (an empty table, a status such as `Not read yet`) instead of failing.

| Feed | Shape | Call | Gives the report |
|---|---|---|---|
| `exo-mailboxes` | sweep, daily | `Get-EXOMailbox` | The list of mailboxes, type, quota text, Send on Behalf list (`GrantSendOnBehalfTo`). Required. |
| `exo-recipient-permissions` | sweep, daily | `Get-EXORecipientPermission` | Send As, one call for the whole tenant. Required. |
| `exo-mailbox-permissions` | visit, weekly | `Get-EXOMailboxPermission` | Full Access and the rights beside it, **for shared, room, equipment and scheduling mailboxes only** (the keys query of the collector). |
| `exo-mailbox-folder-permissions` | visit, weekly | `Get-EXOMailboxFolderPermission` per folder | Folder sharing, every mailbox. Optional; very large. |
| `exo-mailbox-statistics` | visit, weekly | `Get-EXOMailboxStatistics` | Exact size, item count, last user action. Optional. |
| `graph-report-mailbox-usage` | sweep, daily | `reports/getMailboxUsageDetail` | Size, quota in bytes, last activity date. Optional. |
| `graph-users` | sweep, daily | `/users` | Department, user type, account state, account names for resolving a trustee. Optional. |

## Setup tables (data mapping)

Declared in `reports\mailboxes\setup-tables.txt`, created empty by the installer, loaded from `<config dir>\setup-tables\<Name>.csv` ([../setup-tables.md](../setup-tables.md)). Examples: `reports\mailboxes\setup-tables\*.example.csv`.

- **MailboxSetting** (Setting, Value): `UnusedDays` (90), `LargeDelegateCount` (25), `LargeTrusteeCount` (25), `QuotaWarnPercent` (90). Empty or not a number: the default applies.
- **MailboxTrusteeClass** (Trustee, Class): a class of your own for a trustee, for example `Service account` or `Helpdesk`. Trustee is the text Exchange returns or the user principal name (case ignored). The class travels with the trustee through the report (`TrusteeClass`); page 3 has a variable to leave a class out. A trustee with no row is `Unclassified`. Nothing is hidden by default: a service account that can read every mailbox should appear until you decide otherwise.

## Views

| View | What it gives |
|---|---|
| `Mailbox_Setting` | The thresholds in use. |
| `Mailbox_Inventory` | One row per mailbox: type, kind, size and its source, quota (bytes parsed from the Exchange text), percent of quota, last activity and its sources, activity status, department. |
| `Mailbox_FolderShare` | Helper: the folder permissions that grant something, with the level in plain words and a rank. |
| `Mailbox_Name` | Helper: one row per distinct trustee text (and per Send As identity), resolved once; says how, and what it turned out to be. |
| `Mailbox_Access` | One row per mailbox, trustee and right, from the four paths (`Mailbox`, `SendAs`, `SendOnBehalf`, `Folder`), with `IsSelf`, `IsSystem`, `IsInherited`, `IsRoutine`, `IsDeny`, `IsAccess` flags. Nothing is removed here. |
| `Mailbox_AccessSummary` | Per mailbox: people per path, delegates in all, whether the feeds have read it (`FullAccessRead`, `FolderRead`), `AccessStatus` (`Partly read` while fewer of the paths that can be read were read: `PathsRead` of `PathsPossible`, `PathsNotRead` names them), `ManyDelegates`. |
| `Mailbox_PathState` | The four paths (Full Access, Send As, Send on Behalf, folder permissions): the feed behind each and whether it has a complete load. `Mailbox_Trustee` and `Mailbox_AccessChange` carry `PathsRead` and `PathsNotRead`. |
| `Mailbox_Trustee` | Per trustee: mailboxes reached per path, mailboxes read (`CanReadMailboxes`), mailboxes in all, shared and user mailboxes. |
| `Mailbox_SharedNoDelegate` | Shared mailboxes whose Full Access was read and that nobody can use on any path. |
| `Mailbox_Unused`, `Mailbox_NearQuota` | Mailboxes with no activity for `UnusedDays` (reads the inventory only); mailboxes at `QuotaWarnPercent` of their quota. |
| `Mailbox_OrphanTrustee` | Entries for a deleted account (an SID), a disabled account, a name nobody has, an ambiguous name. |
| `Mailbox_ExternalTrustee` | Entries for a guest account, an external folder user, or an address from a domain no mailbox uses. |
| `Mailbox_FolderAnonymous` | Folders shared with everyone (Default) at Limited details or above, or with anyone (Anonymous) at Free/busy or above, with what they expose. |
| `Mailbox_AccessChange` | Access gained and lost between the two newest complete loads of each feed. No rows with one load. |
| `Mailbox_Counter`, `Mailbox_CounterHistory` | Headline numbers now, and per load for charts. The counter repeats the rules of the list views (a test checks it equals their counts). |

## Rules worth knowing

- **Routine entries.** `NT AUTHORITY\SELF` (or a trustee that resolves to the mailbox itself), other `NT AUTHORITY`, `NT SERVICE` and `BUILTIN` accounts, well-known SIDs, and entries Exchange marks inherited are flagged, never dropped. The dashboards filter them out; a reviewer can show them with `IsRoutine = 1`.
- **Rights.** A mailbox permission is a list of rights; each right is a row. FullAccess, ChangePermission and ChangeOwner count as access (the last two let the holder give himself Full Access). ReadPermission, DeleteItem and ExternalAccess are listed with `IsAccess = 0`.
- **Folders.** A permission `None` grants nothing and is the default entry of nearly every folder, so it is the one thing `Mailbox_FolderShare` leaves out (it would multiply the rows by the number of folders). Level, highest first: Owner, Edit (Editor, Author, edit or delete rights), Read (Reviewer, read rights), Create only (Contributor), Limited details, Free/busy. A folder entry counts as access from Limited details up; "can read" means Read or above.
- **People, not strings.** A trustee is written in many ways. `Mailbox_Name` resolves each distinct text once, in a fixed order: an object id; an address (user principal name, mail, primary address); an account name (`DOMAIN\name` through the on-premises account name, mailbox alias); a display name (mailboxes only). The first step that finds exactly one object wins; two objects give `Ambiguous`, never the first. A name nobody has is `Not matched` (a group, a contact, a person without a mailbox written as a display name, or a removed account; groups are not expanded here). An SID is `Deleted account`. Without the users feed only mailboxes are found.
- **Send As identity.** The identity of a Send As entry is resolved like a trustee; when it matches no mailbox (or two), the entry stays with `MailboxFound = 0`.
- **Not read is not zero.** For a user mailbox Full Access is not collected, so `Mailbox_AccessSummary.FullAccess` is 0 and `AccessStatus` says `Not read by the feed`. For a shared mailbox without a visit row it says `Not read yet`. `Mailbox_SharedNoDelegate` lists a shared mailbox only when its Full Access was read.
- **Without the folder feed** a shared mailbox that is shared only through folders is listed as having no delegates; `FolderRead` says whether the folder feed has read the mailbox.
- **Activity.** The latest of the usage report's last activity date and the statistics' last user action and last interaction. The statistics' last logon time is not used: delegates and background processes set it. A mailbox with no activity on record is Unused when it is older than `UnusedDays` or of unknown age, New when younger; one that no source knows is No data.
- **Size and quota.** Size from the statistics when the feed has the mailbox, else from the usage report. Quota is the prohibit-send quota: the bytes in brackets of the Exchange text, else the usage report's quota; Unlimited is empty. The text is never cast.
- **Changes** compare the two newest complete loads of each feed. A visit feed (Full Access, folders) is compared only for mailboxes read in both loads, so a load that ran out of time does not show every unread mailbox as lost.

## Cost

A report on a very large mailbox estate with a very large number of permission rows is a lot for views. What was done about it:

- Joins use a lower-cased copy made once inside a CTE, or an indexed column joined with `COLLATE NOCASE`; anti-joins are written `NOT IN (SELECT ...)`, because a left join to a computed key was found to take minutes at large size.
- Trustee texts are resolved once per distinct text, not once per permission row; the directory and mailbox lists are read once, filtered to the rows a text can match.
- The folder entries that grant nothing are filtered by an exact text test before anything else is looked at.
- `Mailbox_Counter` reads `Mailbox_Access` once; `Mailbox_Unused` reads the inventory only.

No timing of a real store is published. `Mailbox_Inventory`, `Mailbox_Unused`, `Mailbox_NearQuota` and `Mailbox_AccessChange` are the fast ones; `Mailbox_Name` is a little slower; the views that resolve trustees (`Mailbox_Access`, `Mailbox_Trustee`, `Mailbox_OrphanTrustee`, `Mailbox_SharedNoDelegate`, `Mailbox_AccessSummary`) and `Mailbox_Counter` are the slow ones at large size. The cost is resolving the distinct trustee texts against the directory and the mailbox list, and reading the Send on Behalf list of every mailbox row; folder permissions make `Mailbox_Access` slower still. Indexes that would help (proposals, not part of this pack): `Entra_User(Mail)`, `Entra_User(OnPremisesSamAccountName)`, `Exo_Mailbox(Alias)`, `Exo_Mailbox(Name)`, `Exo_Mailbox(DisplayName)`. A larger gain needs the resolved trustees kept as a table after each load, which views cannot do.

## Known limits

- Groups are not expanded: a trustee that is a distribution list or a security group is one `Not matched` trustee, not its members. Expanding needs `graph-groups` (see [patterns.md](patterns.md), section 2).
- A person without a mailbox is found by address or account name, not by display name (the display-name step reads mailboxes only; scanning all users for it is slow).
- Full Access is read for shared, room, equipment and scheduling mailboxes only. Reading it for user mailboxes is a collector change.
- Send As is one call for the whole tenant; its `Identity` is Exchange's identity form, which can be a name rather than an address. Names that more than one mailbox has stay unmatched.
- A landing table exists only after its feed has written a row, and SQLite cannot test for a missing table. The report therefore declares every landing table and column its views read in `reports\mailboxes\landing-tables.txt`, and the installer creates each one that does not exist yet as an empty table (with its `_Current` view). Keep the file in step with `views.sql`: `tests\Test-MailboxReport.ps1` installs on an empty store and reads every view.
- Not collected: calendar delegates and booking approvers (in `Exo_CalendarProcessing`, not read here), mail forwarding rules.

## Unverified

Written from Microsoft Learn and the collector headers, not from a tenant. Marked `VERIFY ON TENANT` in `views.sql` and the collectors:

- the forms in which Exchange returns a trustee, a Send As identity and the entries of `GrantSendOnBehalfTo`;
- the names of folder roles and single rights, and what `Default` and `Anonymous` entries look like;
- the `UserType` values of a folder entry (`External`);
- whether the usage report fills `Last_Activity_Date` with the collector's period `D7`, and whether shared, room and equipment mailboxes are in it;
- whether the statistics' last logon time moves on delegate access (the report does not use it for activity for that reason).
