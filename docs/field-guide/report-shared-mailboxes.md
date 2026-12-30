# Report pack: shared mailboxes

A specification you can implement as views on the landing tables. It says what the report answers, which pages it has, how each computed column is defined, which setup data it needs and what goes wrong. Field sources are in [data-mapping.md](data-mapping.md); the techniques it uses are in [patterns.md](patterns.md).

Grouping the report by department, company or any other organisational unit is a dimension: see [docs\dimension-rules.md](../dimension-rules.md). This page does not define any.

## Questions the report answers

1. Which shared mailboxes exist, and how old are they?
2. How full is each one, and which are close to their limit?
3. Which are not used any more?
4. Does a mailbox have an archive, and how large is it?
5. Is a licence assigned to the mailbox account, and does that match your rule?
6. Who can open it (Full Access), send as it (Send As) and send on its behalf (Send on Behalf), directly or through a group, and through how many levels?
7. Which mailboxes have no access at all, or access that cannot be resolved?

## Inputs

| Table | Used for |
|---|---|
| `Exo_Mailbox_Current` | The list. Filter `RecipientTypeDetails = 'SharedMailbox'`. Archive, quotas, Send on Behalf. |
| `Exo_MailboxStatistics_Current` | Exact primary and archive size, last logon. |
| `Report_MailboxUsageDetail_Current` | Size, item count, last activity, quota in bytes. Optional second source. |
| `Exo_MailboxPermission_Current`, `Exo_MailboxPermissionVisit_Current` | Full Access, and proof that the read happened. |
| `Exo_RecipientPermission_Current` | Send As. |
| `Entra_User_Current`, `Entra_UserLicense_Current`, `Entra_License_Current` | Licence of the account, trustee resolution. |
| `Entra_Group_Current`, `Entra_GroupMember_Current` | Group expansion. |

## Pages

| Page | Content |
|---|---|
| Overview | Count of shared mailboxes; counts by storage band, activity band, archive yes/no, licensed yes/no; the data dates. |
| Mailbox list | One row per mailbox with the columns below. |
| Storage and quota | Mailboxes sorted by quota percentage; band chart; archive sizes. |
| Activity | Activity band and last activity date; the inactive list. |
| Access review | One row per mailbox, permission type and trustee or person, with access type, nesting level and chain. Filters for type and for unresolved. |
| Data dates | One row per source with its "as of" date ([patterns.md](patterns.md), section 5). |

## Computed columns

### Storage used

Choose one source per column and say which:

- `StorageUsedBytes` from `Exo_MailboxStatistics.TotalItemSizeBytes` where `Archive = 0` (exact, weekly), or
- from `Report_MailboxUsageDetail.Storage_Used__Byte_` cast to integer (daily, two days old).

`StorageUsedGB = StorageUsedBytes / 1073741824.0`, rounded to two decimals (1 GB = 1024^3 bytes). Add a `StorageSource` column. NULL bytes give band `No data`, never 0.

### Storage band (suggested default)

Lower bound inclusive, upper bound exclusive. Keep the bounds in setup data (a small table `Band_Storage` with `LowerGB`, `Label`), not in the view text.

| From (GB) | Label |
|---|---|
| 0 | Below 10 GB |
| 10 | 10-20 GB |
| 20 | 20-30 GB |
| 30 | 30-40 GB |
| 40 | 40-45 GB |
| 45 | 45-50 GB |
| 50 | Over 50 GB |

These bounds are tied to the 50 GB limit that Microsoft documents for an unlicensed shared mailbox (a licensed one can be larger). Check the current limit for your tenant and move the bounds if your limit is different.

### Activity band (suggested default)

Relative to the report date of the source, not today.

| Rule, first match wins | Label |
|---|---|
| No row for the mailbox in the activity source | Not in report |
| Last activity is empty | No activity recorded |
| Last activity within 30 days of the report date | Active (30 days) |
| Within 90 days | Active (90 days) |
| Older | Inactive (over 90 days) |

The activity source is `Report_MailboxUsageDetail.Last_Activity_Date` or `Exo_MailboxStatistics.LastLogonTime`. They measure different things; pick one and name it in the column. Check on your tenant what each one records for a mailbox that people reach only through delegation.

### Licensed

"Licensed" has no single meaning. Decide, write the definition on the report page and implement it once ([patterns.md](patterns.md), section 4). Common definitions:

- the mailbox account holds any licence;
- it holds a licence from a list of codes you maintain (for example the ones that give a larger mailbox or an archive);
- it holds a licence in a state without error.

Implementation: join the mailbox to `Entra_User` on the object id, then to `Entra_UserLicense` on `UserId`, then to `Entra_License` on `SkuId`. Test `SkuPartNumber` by equality against a setup list `Licence_Counted(SkuPartNumber)`. Do not use `LIKE` on a joined text ([patterns.md](patterns.md), section 6). Count a user once however many paths assign the licence. Decide whether `State` values other than `Active` count, and whether `Error` other than `None` disqualifies. A mailbox without any assignment row is `No`; a mailbox whose account cannot be found in `Entra_User` is `Unknown`. The column has three values: `Yes`, `No`, `Unknown`.

### Archive

| Column | Rule |
|---|---|
| `HasArchive` | `ArchiveStatus = 'Active'` and `ArchiveGuid` is not NULL and not the all-zero GUID. |
| `ArchiveUsedGB` | `TotalItemSizeBytes` of the row with `Archive = 1`, divided by `1073741824.0`. NULL when there is no archive or the statistics were not read. |
| `AutoExpanding` | `AutoExpandingArchiveEnabled`. |

Do not derive the archive size from the `TotalItemSize` text; that column is not numeric.

### Quota percentage

`QuotaPercent = StorageUsedBytes * 100.0 / QuotaBytes`, rounded to one decimal. Name the denominator in the column title. The usual choices:

| Denominator | Use when you want to know |
|---|---|
| Prohibit send quota | how close the mailbox is to being blocked from sending |
| Issue warning quota | when the owner starts receiving warnings |

Pick one for the headline column; if you show both, they are two columns. Quota bytes come from `Report_MailboxUsageDetail` (`Prohibit_Send_Quota__Byte_`, `Issue_Warning_Quota__Byte_`) or from the bracketed bytes in `Exo_Mailbox.ProhibitSendQuota` and `IssueWarningQuota`. `Unlimited` or a zero quota gives NULL, not a percentage. Flags `NearLimit` (suggested default: 80 percent) and `VeryNearLimit` (90 percent) are thresholds in setup data.

### Access type, nesting level, chain

Build one access list with one row per mailbox, permission type and grantee:

| Permission type | Source rows | Filter |
|---|---|---|
| Full Access | `Exo_MailboxPermission_Current` | `AccessRights` contains `FullAccess`, `Deny = 0`, `IsInherited = 0`, trustee not `NT AUTHORITY\SELF` |
| Send As | `Exo_RecipientPermission_Current` | `AccessRights` contains `SendAs`, `AccessControlType = 'Allow'`, trustee not `NT AUTHORITY\SELF` |
| Send on Behalf | `json_each(Exo_Mailbox.GrantSendOnBehalfTo)` | none |

For each trustee string run the resolution of [patterns.md](patterns.md), section 1, and keep the outcome. If the resolved object is a group, expand it (section 2). Output columns:

| Column | Meaning |
|---|---|
| `PermissionType` | `FullAccess`, `SendAs`, `SendOnBehalf` |
| `TrusteeRaw` | the text as collected |
| `Resolution` | `ObjectId`, `Upn`, `Smtp`, `SamAccountName`, `RecipientName`, `Ambiguous`, `Unresolved`, `Orphaned` |
| `GrantedTo` | the person, or the group when the group is not expanded |
| `AccessType` | `Direct` when the trustee is a person, `Group` when the person comes through a group |
| `NestingLevel` | 0 for a direct grant, 1 for a direct member of the granted group, 2 and more below that |
| `ViaGroup` | the group that holds the grant |
| `AccessChain` | `Group A > Group B > person` for group routes, the person for direct ones |
| `StoppedAtLimit` | 1 when the expansion hit the depth limit |

A person with a direct grant and a group route to the same mailbox appears in both rows; the report can collapse to the most direct one, but say so. A direct grant to a person that your policy wants to go through a group is a finding, and the policy is yours to define.

### Mailboxes without access

A mailbox is "no access recorded" only when its permission visit is `Active` and there are no rows left after the filters above. Without a visit row it is "not read". Either state is listed separately.

## Setup data

| Data | Purpose |
|---|---|
| Storage band table | Band bounds and labels. |
| Activity band thresholds | 30 and 90 days, or yours. |
| Counted licence codes | The definition of licensed. |
| Quota flag thresholds | 80 and 90 percent, or yours. |
| Depth limit for group expansion | Default 10. |
| Names to exclude | Mailbox names that are not part of the review, if any. |

## Known traps

- `Exo_MailboxPermission` and its visit cover shared, room, equipment and scheduling mailboxes. Filter to shared mailboxes in the report, or the review contains rooms.
- `Exo_RecipientPermission.Identity` is not necessarily the UPN. Map it to the mailbox with a tested key; two mailboxes with the same display name break a join on that text.
- The trustee text for Full Access, for Send As and for Send on Behalf have different forms. Resolve each with the same procedure and compare the `Resolution` counts to see how much is unresolved.
- Inherited Full Access entries and the mailbox's own account are noise in a review; excluding them must be visible on the page.
- A group trustee that is mail-enabled but not in `Entra_Group_Current`, or a dynamic distribution group, is not expandable. Show it as such.
- Usage-report names can be concealed by a tenant setting; then no row joins.
- The usage report is two days old and the statistics are up to a week old. Do not subtract one from the other.
- Integer division makes every percentage 0 or 100. Use a decimal literal.
