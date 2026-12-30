# Data mapping: report field to landing table to Microsoft property

This page lists, per core object, where a report field comes from: the landing table and column in this project, the Microsoft property behind it, and what you must know before you use the value. Table and column names are the ones the collectors in `collectors\` write. "Not collected yet" means no collector in the project writes it; you can add one (see `docs\writing-a-collector.md`).

Conventions that apply to every table below:

- Read the `_Current` view of a table, not the table. A sweep's `_Current` view shows the newest complete load; a visit's shows the last good visit per item.
- Every landing table has `_RowId`, `_LoadId`, `_ItemKey` and `_CollectedUtc`. `_CollectedUtc` is the "as of" time of the row.
- The sink stores a boolean as `0`/`1`, a date-time as an ISO text ending in `Z`, and a list or nested object as compact JSON text. Read lists with `json_each(...)` and nested values with `json_extract(...)`.
- Names that are not valid column names are cleaned: every character outside letters, digits and `_` becomes `_`. `Storage Used (Byte)` becomes `Storage_Used__Byte_`.
- CSV reports (Microsoft usage reports) arrive as text only: `True`/`False` are the words, numbers are text, dates are `YYYY-MM-DD`. Cast them in your view.
- Text comparison in SQLite is case-sensitive by default. Compare object ids, UPNs and SMTP addresses with `lower()` on both sides.

## Join keys and their traps

| From | To | Join | Trap |
|---|---|---|---|
| `Exo_Mailbox.ExternalDirectoryObjectId` | `Entra_User.Id` | equal, both lower-cased | The mailbox's object id is the user's object id. Prefer this over UPN. Shared and resource mailboxes have an Entra user object too, but a mailbox without one (for example a mailbox of a deleted account) finds no row. |
| `Exo_Mailbox.UserPrincipalName` | `Exo_MailboxPermission.Mailbox`, `Exo_MailboxStatistics.Mailbox`, `Exo_CalendarProcessing.Mailbox`, `Exo_FolderPermission.Mailbox` | equal, lower-cased | These visit tables use the UPN as item key. A UPN can differ from the primary SMTP address, and it changes when a mailbox is renamed. A row in a visit table whose UPN is no longer in `Exo_Mailbox_Current` is not shown in the visit's `_Current` view. |
| `Exo_Mailbox.UserPrincipalName` | `Report_MailboxUsageDetail.User_Principal_Name` | equal, lower-cased | If the tenant hides user names in reports (the Microsoft 365 admin center setting for concealed names), the report holds hashes and nothing joins. Check one row before building on it. |
| `Entra_User.Id` | `Entra_UserLicense.UserId` | equal, lower-cased | `Entra_UserLicense.UserPrincipalName` is the UPN at collection time; use the id to join. |
| `Entra_UserLicense.SkuId` | `Entra_License.SkuId` | equal, lower-cased | Join on `SkuId`, the licence GUID. The column `Entra_License.Id` is a different value (account id and SKU id combined) and matches nothing. |
| `Entra_UserLicense.AssignedByGroup` | `Entra_Group.Id` | equal, lower-cased | NULL means a direct assignment. Some sources write the all-zero GUID instead; treat NULL, empty and the all-zero GUID as "direct". |
| `Entra_GroupMember.GroupId`, `MemberId` | `Entra_Group.Id`, `Entra_User.Id` | equal | `ODataType` says what `MemberId` is: `#microsoft.graph.user`, `#microsoft.graph.group`, and others (devices, service principals, contacts). |
| trustee text in a permission | directory object | see [patterns.md](patterns.md), "Resolving a trustee" | The text has no fixed form. |
| `Entra_Group.Mail` | `Exo_Mailbox.PrimarySmtpAddress`, trustee e-mail | equal, lower-cased | Two objects can hold the same address in an alias list; the primary address is unique. |

## 1. Users

Collector `graph-users`, table `Entra_User`. Source: Microsoft Graph `/users` with `$select` and `$expand=manager`.

| Report field | Landing | Microsoft property | Worth knowing |
|---|---|---|---|
| Object id | `Entra_User.Id` | `id` | GUID text. Lower-case it before joins. |
| User principal name | `UserPrincipalName` | `userPrincipalName` | Guests carry `#EXT#` in the UPN (`name_domain.com#EXT#@contoso.onmicrosoft.com`). |
| Display name, given name, surname | `DisplayName`, `GivenName`, `Surname` | same | Free text; not unique. |
| Mail | `Mail` | `mail` | Can be empty or different from the UPN. It is not the Exchange primary address in every case. |
| Mail nickname | `MailNickname` | `mailNickname` | The alias part; for synced users often the on-premises account name. |
| Member or guest | `UserType` | `userType` | `Member` or `Guest`; can be empty for old objects. A guest is also visible through `CreationType` and `ExternalUserState`. |
| Enabled | `AccountEnabled` | `accountEnabled` | Stored `0`/`1`. NULL when the property was not returned. |
| Created | `CreatedDateTime` | `createdDateTime` | ISO text with `Z`. |
| Synced from on-premises | `OnPremisesSyncEnabled`, `OnPremisesLastSyncDateTime`, `OnPremisesSamAccountName`, `OnPremisesImmutableId` | same | `OnPremisesSyncEnabled` is NULL (not 0) for cloud-only users. The on-premises account name is the usual key for `DOMAIN\name` trustees. |
| Department, job title, company, office, city, country | `Department`, `JobTitle`, `CompanyName`, `OfficeLocation`, `City`, `Country` | same | Not trimmed, not normalised. Trim before grouping. For grouping by organisational unit see [docs\dimension-rules.md](../dimension-rules.md). |
| Usage location | `UsageLocation` | `usageLocation` | Two-letter code; required before a licence can be assigned. |
| Extension attributes 1 to 15 | `ExtensionAttribute1` ... `ExtensionAttribute15` | `onPremisesExtensionAttributes.extensionAttribute1` ... | The Exchange `CustomAttribute1` to `15` on the mailbox are the same data seen from the Exchange side but are stored separately; they can differ. |
| Manager | `ManagerId`, `ManagerUserPrincipalName`, `ManagerDisplayName`, `ManagerMail` | `manager` (expanded) | NULL when no manager is set. |
| Proxy addresses | not collected yet | `proxyAddresses` | A list; the primary address has an upper-case `SMTP:` prefix, the others lower-case `smtp:`. For mailboxes, `Exo_Mailbox.EmailAddresses` carries the same idea. |
| On-premises distinguished name | not collected yet | `onPremisesDistinguishedName` | |
| Last sign-in | `Entra_UserSignInActivity` (collector `graph-user-signin-activity`) | `signInActivity` | Needs a separate permission and licence level; the values lag. Landed and shown as a fact; deliberately not used for activity (whether a licence or a service is used comes from the usage reports: "Last recorded use"). |

## 2. Mailboxes and other recipients

Collector `exo-mailboxes`, table `Exo_Mailbox`, one row per mailbox (user, shared, room, equipment, scheduling). Source: `Get-EXOMailbox` with an explicit property list. Other recipient kinds (mail contacts, mail users, dynamic distribution groups, room lists) are not collected yet; `Entra_Group` covers the groups that exist as directory objects.

| Report field | Landing | Microsoft property | Worth knowing |
|---|---|---|---|
| Object id | `ExternalDirectoryObjectId` | `ExternalDirectoryObjectId` | Same value as the Entra user id. |
| UPN, primary address, display name | `UserPrincipalName`, `PrimarySmtpAddress`, `DisplayName` | same | UPN and primary address can differ. |
| Type | `RecipientTypeDetails` | `RecipientTypeDetails` | Text such as `UserMailbox`, `SharedMailbox`, `RoomMailbox`, `EquipmentMailbox`, `SchedulingMailbox`. Filter with equality, not LIKE. |
| Is shared, is resource | `IsShared`, `IsResource` | same | `0`/`1`. |
| Created, changed | `WhenCreated`, `WhenChanged` | same | ISO text. `WhenChanged` jitters between servers; do not use it as a precise change marker. |
| Account disabled | `AccountDisabled` | `AccountDisabled` | `0`/`1`. |
| Hidden from address lists | `HiddenFromAddressListsEnabled` | same | `0`/`1`. |
| All addresses | `EmailAddresses` | `EmailAddresses` | JSON list, entries with prefix `SMTP:` (primary) or `smtp:`. Split with `json_each`. |
| Alias, name | `Alias`, `Name` | same | `Name` is not unique across the organisation in every case. |
| Office | `Office` | `Office` | Free text. |
| Custom attributes | `CustomAttribute1` ... `CustomAttribute15` | same | Free text; where an organisation puts its own codes. |
| Archive status | `ArchiveStatus` | `ArchiveStatus` | `None` or `Active`. |
| Archive id | `ArchiveGuid` | `ArchiveGuid` | The all-zero GUID `00000000-0000-0000-0000-000000000000` means "no archive". Treat it as NULL. |
| Auto-expanding archive | `AutoExpandingArchiveEnabled` | same | `0`/`1`. |
| Archive name | `ArchiveName` | same | |
| Quotas | `ProhibitSendQuota`, `ProhibitSendReceiveQuota`, `IssueWarningQuota`, `ArchiveQuota`, `ArchiveWarningQuota` | same | Text such as `99 GB (106,300,440,576 bytes)`, or `Unlimited`. See "Size strings" below. |
| Litigation hold, retention hold, audit | `LitigationHoldEnabled`, `RetentionHoldEnabled`, `AuditEnabled` | same | `0`/`1`. |
| Retention policy | `RetentionPolicy` | same | Policy name text. |
| Forwarding | `ForwardingAddress`, `ForwardingSmtpAddress`, `DeliverToMailboxAndForward` | same | `ForwardingAddress` is a directory identity string, `ForwardingSmtpAddress` an address. |
| Send on Behalf | `GrantSendOnBehalfTo` | `GrantSendOnBehalfTo` | JSON list of trustee strings in mixed forms (name, distinguished name, GUID). See below. |
| Capacity, custom resource properties | `ResourceCapacity`, `ResourceCustom` | same | For rooms and equipment. `ResourceCapacity` can be empty or `0`; cast to integer in your view. |

### Size strings

Exchange returns sizes as `1.5 GB (1,610,612,736 bytes)`. Only the number in brackets is exact. The collector `exo-mailbox-statistics` writes both the text (`TotalItemSize`) and the bytes parsed from the brackets (`TotalItemSizeBytes`). `Exo_Mailbox` quotas are stored as the text only, so parse the bracketed bytes yourself: take the digits between `(` and ` bytes)` and drop the commas. `Unlimited` has no number; map it to NULL. SQLite's `CAST('1.5 GB (...)' AS REAL)` silently returns `1.5`, which is wrong; never cast the text.

## 3. Mailbox permissions

| Report field | Landing | Microsoft source | Worth knowing |
|---|---|---|---|
| Full Access: mailbox | `Exo_MailboxPermission.Mailbox` | item key of the visit (UPN) | Collector covers shared, room, equipment and scheduling mailboxes only. |
| Full Access: trustee | `Exo_MailboxPermission.User` | `Get-EXOMailboxPermission` property `User` | A string with no fixed form: `DOMAIN\name`, a UPN, a display name, an SID (`S-1-5-21-...`) for a deleted account, or the built-in `NT AUTHORITY\SELF`. |
| Full Access: rights | `AccessRights` | `AccessRights` | JSON list, for example `["FullAccess"]` or `["ReadPermission"]`. The visit returns more than Full Access; filter on the list. |
| Inherited, deny | `IsInherited`, `Deny` | same | `0`/`1`. Inherited entries come from the organisation or database level (administrators, the mailbox's own account). Usually exclude them from a review and say so on the report. |
| Inheritance type | `InheritanceType` | same | Text. |
| Visit outcome | `Exo_MailboxPermissionVisit.State`, `PermissionCount` | | `Active` or `NotFound`. A mailbox with no rows in `Exo_MailboxPermission_Current` and `State = 'Active'` really has none. With another state or no visit row it has not been read. |
| Send As: mailbox | `Exo_RecipientPermission.Identity` | `Get-EXORecipientPermission` property `Identity` | The identity form of the recipient, not guaranteed to be the UPN. Check on your tenant how it maps to `Exo_Mailbox` (name, alias, display name, address) and test for duplicates. |
| Send As: trustee | `Trustee` | `Trustee` | Same trustee-string problem as above. `NT AUTHORITY\SELF` is the mailbox's own account. |
| Send As: kind, rights | `AccessControlType`, `AccessRights` | same | `Allow` or `Deny`; rights is a list or text containing `SendAs`. |
| Send on Behalf | `Exo_Mailbox.GrantSendOnBehalfTo` | `GrantSendOnBehalfTo` | A property of the mailbox, not a permission object. Expand with `json_each`. Entries can be names, distinguished names or GUIDs. An empty list means none. |

## 4. Groups and members

Collector `graph-groups` (delta, daily). Tables `Entra_Group` and `Entra_GroupMember`. Source: Graph `/groups/delta` with members.

| Report field | Landing | Microsoft property | Worth knowing |
|---|---|---|---|
| Group id | `Entra_Group.Id` | `id` | Lower-case it. For a Microsoft 365 group this is also the Exchange object id. |
| Name, mail, alias | `DisplayName`, `Mail`, `MailNickname` | same | |
| Kind | `MailEnabled`, `SecurityEnabled`, `GroupTypes` | same | `GroupTypes` is a JSON list; it contains `Unified` for a Microsoft 365 group and `DynamicMembership` for a dynamic one. Mail-enabled and not security-enabled with no `Unified` is a distribution list. Mail-enabled and security-enabled is a mail-enabled security group. |
| Dynamic rule | `MembershipRule` | `membershipRule` | Empty for assigned groups. |
| Visibility | `Visibility` | `visibility` | `Public`, `Private`, empty for non-Microsoft-365 groups. |
| Synced | `OnPremisesSyncEnabled`, `OnPremisesSamAccountName` | same | NULL for cloud-only groups. |
| Member | `Entra_GroupMember.GroupId`, `MemberId` | `members` | **Direct** members only. One row per group and member. |
| Member kind | `ODataType` | `@odata.type` | `#microsoft.graph.user`, `#microsoft.graph.group` (a nested group), and others. |
| Owners | not collected yet | `owners` | |
| Assigned licences of the group | not collected yet | `assignedLicenses` | Add it to the `$select` of the groups feed (collector setting `uri`) to report group-based licensing. |

The delta feed removes every member row of a deleted group, so `Entra_GroupMember_Current` never holds members of a deleted group.

Dynamic distribution groups are evaluated by Exchange from a filter and are not directory groups; they have no member rows here. A report that expands trustees must show them as "not expandable", not as empty.

## 5. Distribution list nesting

There is no nesting table. Nesting is the rows of `Entra_GroupMember_Current` where `ODataType` is `#microsoft.graph.group`: the member is itself a group, and its own members are found with `GroupId = MemberId`. You expand it in SQL; the method, the depth convention and the cycle guard are in [patterns.md](patterns.md), "Expanding nested groups". Check on your tenant that your distribution lists appear in `Entra_Group` (cloud distribution lists and synced lists normally do) before you rely on this.

## 6. Licences and per-user assignments

| Report field | Landing | Microsoft property | Worth knowing |
|---|---|---|---|
| Licence id | `Entra_License.SkuId` | `subscribedSkus.skuId` | GUID. |
| Licence code | `SkuPartNumber` | `skuPartNumber` | The part number, for example `SPE_E3`. The friendly name is not in the API; keep your own name list (setup data). |
| Status, applies to | `CapabilityStatus`, `AppliesTo` | same | `Enabled`, `Warning`, `Suspended`, `Deleted`, `LockedOut`; `User` or `Company`. |
| Units bought | `PrepaidUnits` | `prepaidUnits` | JSON text, for example `{"enabled":100,"suspended":0,"warning":0,"lockedOut":0}`. Read with `json_extract(PrepaidUnits, '$.enabled')`. |
| Units used | `ConsumedUnits` | `consumedUnits` | Integer. |
| Service plans | `ServicePlans` | `servicePlans` | JSON text list of the plans inside the licence. |
| Assignment: user | `Entra_UserLicense.UserId`, `UserPrincipalName` | `id`, `userPrincipalName` | One row per user, licence and assignment path. Users without a licence have no row. |
| Assignment: licence | `SkuId` | `licenseAssignmentStates.skuId` | |
| Assignment: path | `AssignedByGroup` | `licenseAssignmentStates.assignedByGroup` | NULL for a direct assignment, otherwise the group id. The same licence can appear several times for one user (direct and through groups, or through two groups). |
| Assignment: state | `State` | `licenseAssignmentStates.state` | `Active`, `ActiveWithError`, `Disabled`, `Error`. NULL when the row was built from `assignedLicenses` because the user had no assignment states. |
| Assignment: error | `Error` | `licenseAssignmentStates.error` | `None` means no error; also treat empty as none. Other values name the failure, for example a count, dependency, conflict or usage-location violation. |
| Last change | `LastUpdatedDateTime` | `lastUpdatedDateTime` | ISO text. |
| Disabled plans | `DisabledPlans` | `disabledPlans` | The plan GUIDs joined with `;` (a text, not JSON). |

## 7. Mailbox usage report

Collector `graph-report-mailbox-usage`, table `Report_MailboxUsageDetail`. Source: Graph `reports/getMailboxUsageDetail(period='D7')` as CSV. One row per mailbox. The figures are about two days old and the report date is a column.

The columns are the report's headers with the cleaning rule above. Check the real names in your table.

| Report field | Landing column | Worth knowing |
|---|---|---|
| Report date | `Report_Refresh_Date` | Text `YYYY-MM-DD`. The "as of" date of the usage figures. |
| UPN, display name | `User_Principal_Name`, `Display_Name` | May be concealed (see join traps). |
| Deleted | `Is_Deleted`, `Deleted_Date` | The words `True`/`False`. |
| Created | `Created_Date` | Text date. |
| Last activity | `Last_Activity_Date` | Text date; empty when the mailbox had no activity in the report's window. |
| Items | `Item_Count` | Text; cast to integer. |
| Storage used | `Storage_Used__Byte_` | Bytes as text; cast to integer. |
| Quotas | `Issue_Warning_Quota__Byte_`, `Prohibit_Send_Quota__Byte_`, `Prohibit_Send_Receive_Quota__Byte_` | Bytes as text. |
| Deleted items | `Deleted_Item_Count`, `Deleted_Item_Size__Byte_`, `Deleted_Item_Quota__Byte_` | Bytes as text. |
| Archive | `Has_Archive` | The words `True`/`False`. |
| Period | `Report_Period` | Number of days. |

Whether shared, room and equipment mailboxes appear in this report at all, and what `Last_Activity_Date` means for them, is something to check on your tenant before you build a status on it. Count them against `Exo_Mailbox_Current` first.

## 8. Mailbox statistics (size, items, last logon)

Collector `exo-mailbox-statistics`, table `Exo_MailboxStatistics`. One row for the primary mailbox (`Archive = 0`) and one for the archive (`Archive = 1`) when it exists. Source: `Get-EXOMailboxStatistics`.

| Report field | Landing | Worth knowing |
|---|---|---|
| Size | `TotalItemSizeBytes` (and the text `TotalItemSize`) | Bytes parsed from the brackets; NULL when the text had no bracket. |
| Deleted items size | `TotalDeletedItemSizeBytes` | Same. |
| Item counts | `ItemCount`, `DeletedItemCount` | Integer. |
| Last logon | `LastLogonTime`, `LastUserActionTime`, `LastInteractionTime` | ISO text; NULL when never. Logons by delegates and by background processes can set them; check on your tenant what they mean for shared mailboxes. |
| Has archive | `Exo_MailboxStatisticsVisit.HasArchive` | `0`/`1`. |

The visit runs weekly, so these figures are older than `Exo_Mailbox`. Show `_CollectedUtc` next to them.

## 9. Room and equipment settings

Collector `exo-calendar-processing`, table `Exo_CalendarProcessing`, one row per room or equipment mailbox. Source: `Get-CalendarProcessing`. Capacity comes from `Exo_Mailbox.ResourceCapacity`. Location data of a room (building, floor, city, label, tags, devices present) comes from the Exchange place object and is not collected yet.

| Report field | Landing | Worth knowing |
|---|---|---|
| Processing mode | `AutomateProcessing` | `None`, `AutoUpdate`, `AutoAccept`. Empty means not read. |
| Everyone can book | `AllBookInPolicy` | `0`/`1`. |
| Everyone can request | `AllRequestInPolicy`, `AllRequestOutOfPolicy` | `0`/`1`. |
| Who can book, request | `BookInPolicy`, `RequestInPolicy`, `RequestOutOfPolicy` | JSON lists of identity strings. An empty list is `[]`, not NULL. |
| Approvers | `ResourceDelegates` | JSON list of identity strings. Resolve each entry like a trustee ([patterns.md](patterns.md)). Count the list; do not count text. |
| Forward requests | `ForwardRequestsToDelegates` | `0`/`1`. |
| Limits | `BookingWindowInDays`, `MaximumDurationInMinutes`, `ConflictPercentageAllowed`, `MaximumConflictInstances`, `AllowConflicts`, `AllowRecurringMeetings`, `EnforceSchedulingHorizon`, `ScheduleOnlyDuringWorkHours` | Numbers and `0`/`1`. |
| Subject handling | `DeleteSubject`, `AddOrganizerToSubject`, `RemovePrivateProperty`, `DeleteComments`, `DeleteNonCalendarItems`, `AddAdditionalResponse`, `AdditionalResponse`, `ProcessExternalMeetingMessages` | |
| Visit outcome | `Exo_CalendarProcessingVisit.State` | `Active` or `NotFound`. |

Equipment mailboxes return the same properties, but not every property is meaningful for them. Check on your tenant before you report on a property for equipment.

## 10. SharePoint site usage report

Collector `graph-report-sharepoint-site-usage`, table `Report_SharePointSiteUsageDetail`. One row per site. Header-only collector (no code), like section 7.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /reports/getSharePointSiteUsageDetail(period='{period_value}')` or `(date={YYYY-MM-DD})`, Graph v1.0 and beta. Page: https://learn.microsoft.com/en-us/graph/api/reportroot-getsharepointsiteusagedetail?view=graph-rest-1.0
- Period: `D7`, `D30`, `D90` or `D180`; either `period` or `date` is required (`date` only for the past 30 days). The collector asks for `D180`.
- Output: the call answers `302 Found` to a short-lived pre-authenticated download URL, which gives a CSV (`Content-Type: application/octet-stream`). The collector adds `$format=text/csv` and the HTTP module reads the CSV; the header line gives the columns, cleaned as in section 7 (spaces and brackets become `_`).
- Permission: `Reports.Read.All`, application and delegated, least privileged, no higher one. For delegated use the user also needs a limited administrator role (https://learn.microsoft.com/en-us/graph/reportroot-authorization). Not available in US Government and China clouds.
- Columns, in the order of the documentation: Report Refresh Date, Site Id, Site URL, Owner Display Name, Is Deleted, Last Activity Date, File Count, Active File Count, Page View Count, Visited Page Count, Storage Used (Byte), Storage Allocated (Byte), Root Web Template, Owner Principal Name, Report Period. All are landed raw as text.
- Concealed names: the tenant setting "Conceal user, group, and site names in all reports" (Graph `adminReportSettings.displayConcealedNames`, https://learn.microsoft.com/en-us/graph/api/resources/adminreportsettings?view=graph-rest-1.0) is on by default. The admin center page https://learn.microsoft.com/en-us/microsoft-365/admin/activity-reports/activity-reports lists, for the OneDrive and SharePoint site usage reports, the attributes **Site IDs and Site URLs** (and user names and user principal names for the owner columns). So the site id does NOT remain readable on such a tenant: Microsoft says it is concealed too. Then `Site_Id` and `Site_URL` cannot be joined to `Spo_Site`, and the site report cannot show storage per site. Whether the concealed value is a stable hash (Microsoft's text does not say) is not verified. To use the report for per-site figures a Global Administrator must show the names (a privacy decision, and an audit-logged event).

Landing columns: `Report_Refresh_Date, Site_Id, Site_URL, Owner_Display_Name, Is_Deleted, Last_Activity_Date, File_Count, Active_File_Count, Page_View_Count, Visited_Page_Count, Storage_Used__Byte_, Storage_Allocated__Byte_, Root_Web_Template, Owner_Principal_Name, Report_Period`. The 14 columns the sites views read (`reports\sites\landing-tables.txt`) are all among them.

## 11. Teams team activity report

Collector `graph-report-teams-team-activity`, table `Report_TeamsTeamActivityDetail`. One row per team. Landed raw; no view reads it yet.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /reports/getTeamsTeamActivityDetail(period='{period_value}')`, available in Graph v1.0 (and beta). Page: https://learn.microsoft.com/en-us/graph/api/reportroot-getteamsteamactivitydetail?view=graph-rest-1.0
- Period: `D7`, `D30`, `D90` or `D180` (required in the URL, or `date` for a day in the past 30 days). The collector asks for `D180`.
- Output: `302 Found` to a pre-authenticated download URL, then a CSV. Same handling as above.
- Permission: `Reports.Read.All`, application and delegated, least privileged, no higher one. Not available in US Government L4/L5 and China clouds. Per the admin center page the report is not available for Microsoft 365 operated by 21Vianet.
- Columns, in the order of the documentation: Report Refresh Date, Team Name, Team Id, Team Type, Last Activity Date, Report Period, Active Users, Active Channels, Guests, Reactions, Meetings Organized, Post Messages, Reply Messages, Channel Messages, Urgent Messages, Mentions, Active Shared Channels, Active External Users. (The bullet list on the page writes "Team type", the sample header "Team Type"; the landing column is the header text, and SQLite column names are case-insensitive.)
- Concealed names: the admin center page lists, for the Teams team usage report, the attribute **Team names** only. So with the setting on, `Team_Name` is concealed and `Team_Id` is not listed as concealed. Not verified on a tenant.

Landing columns: `Report_Refresh_Date, Team_Name, Team_Id, Team_Type, Last_Activity_Date, Report_Period, Active_Users, Active_Channels, Guests, Reactions, Meetings_Organized, Post_Messages, Reply_Messages, Channel_Messages, Urgent_Messages, Mentions, Active_Shared_Channels, Active_External_Users`.

## 12. Teams user activity report

Collector `graph-report-teams-user-activity`, table `Report_TeamsUserActivityDetail`. One row per user. Header-only collector (no code), like section 7.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /reports/getTeamsUserActivityUserDetail(period='{period_value}')` or `(date={YYYY-MM-DD})`, Graph v1.0 (and beta). Page: https://learn.microsoft.com/en-us/graph/api/reportroot-getteamsuseractivityuserdetail?view=graph-rest-1.0
- Period: `D7`, `D30`, `D90` or `D180`; either `period` or `date` is required (`date` only for the past 30 days). The collector asks for `D180`.
- Output: `302 Found` to a short-lived pre-authenticated download URL, then a CSV; same handling as section 10.
- Permission: `Reports.Read.All`, application and delegated, least privileged, no higher one. Available in the global service only: the page marks US Government L4, L5 and China operated by 21Vianet as not available.
- Limit: reports allow 14 requests per 10 minutes per app and tenant for each report API (https://learn.microsoft.com/en-us/graph/throttling-limits, "Microsoft 365 reports service limits"). One call per day is far below it.
- Columns, in the order of the documentation (33): Report Refresh Date, Tenant Display Name, Shared Channel Tenant Display Names, User Id, User Principal Name, Last Activity Date, Is Deleted, Deleted Date, Assigned Products, Team Chat Message Count, Private Chat Message Count, Call Count, Meeting Count, Post Messages, Reply Messages, Urgent Messages, Meetings Organized Count, Meetings Attended Count, Ad Hoc Meetings Organized Count, Ad Hoc Meetings Attended Count, Scheduled One-time Meetings Organized Count, Scheduled One-time Meetings Attended Count, Scheduled Recurring Meetings Organized Count, Scheduled Recurring Meetings Attended Count, Audio Duration, Video Duration, Screen Share Duration, Audio Duration In Seconds, Video Duration In Seconds, Screen Share Duration In Seconds, Has Other Action, Is Licensed, Report Period. All are landed raw as text. Microsoft notes that "Meetings Organized Count" need not equal the sum of the three organized-by-kind counts, because unclassified meetings are not in the CSV.
- Concealed names: the tenant setting "Conceal user, group, and site names in all reports" (on by default) applies to "User IDs, Usernames, and User principal names" of the user-level reports (https://learn.microsoft.com/en-us/microsoft-365/admin/activity-reports/activity-reports). With it on, `User_Id` and `User_Principal_Name` are concealed values, so a row cannot be joined to `Entra_User` and the report cannot name the user. Whether the concealed value is a stable hash is not stated by Microsoft and not verified. A Global Administrator can show the names (a privacy decision; an audit-logged event).

Landing columns: the header texts with every character that is not a letter, digit or underscore replaced by `_` (`Team_Chat_Message_Count, Private_Chat_Message_Count, Call_Count, Meeting_Count, Last_Activity_Date, User_Principal_Name, ...`).

## 13. Teams: the list of teams

Collector `graph-teams`, table `Teams_Team`. One row per team. Header-only collector (`uri: /teams?$select=id,displayName,description,visibility`).

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /teams`, Graph v1.0 ("List teams": "List all teams in an organization"). Page: https://learn.microsoft.com/en-us/graph/api/teams-list?view=graph-rest-1.0
- Permission: `Team.ReadBasic.All`, application and delegated, least privileged; higher: `TeamSettings.Read.All`, `TeamSettings.ReadWrite.All`. Available in the global service and all national clouds.
- Query parameters: `$filter`, `$select`, `$top`, `$skiptoken`, `$count`.
- Properties: the call returns every property of a team but fills in only `id`, `displayName`, `description` and `visibility`; "all other properties are returned as null" (the page says to use Get team for them). So the collector asks for those four.
- Paging: the page names `$top` and `$skiptoken` but does not say in words that the answer carries `@odata.nextLink`, and no page size is given. Not verified; the engine follows a next link when there is one.
- Why `GET /teams` and not groups filtered by `resourceProvisioningOptions`: `GET /teams` is the call Microsoft documents for "all teams in an organization", needs one small application permission (`Team.ReadBasic.All`), needs no advanced-query headers and is the same object the next calls (`/teams/{id}`) take. The groups route (https://learn.microsoft.com/en-us/graph/teams-list-all-teams: `GET /groups?$filter=resourceProvisioningOptions/Any(x:x eq 'Team')`) is the older documented way, needs `Group.Read.All` (which reads every group, not only teams), and Microsoft notes that "certain unused old teams will not have resourceProvisioningOptions set" (known issue), so it can miss teams. A deployment that prefers it sets `collectors.graph-teams.uri` in the config; the team id is the group id in both.
- Team id = id of the Microsoft 365 group (https://learn.microsoft.com/en-us/graph/api/resources/team?view=graph-rest-1.0).

## 14. Teams: settings of a team

Collector `graph-team-settings`, tables `Teams_TeamSettings` (one row per team) and `Teams_TeamSettingsVisit` (`TeamId, State` = Active or NotFound). Visit per team over `Teams_Team_Current`.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /teams/{team-id}`, Graph v1.0, supports `$select` and `$expand`. Page: https://learn.microsoft.com/en-us/graph/api/team-get?view=graph-rest-1.0
- Permission, application: `TeamSettings.Read.Group` is listed as least privileged, but it is a resource-specific consent permission (granted team by team), so it cannot be used for a tenant sweep. Tenant-wide ones: `TeamSettings.Read.All` (used here), `Team.ReadBasic.All` (listed as higher privileged; whether it returns the settings is not stated), and the older `Group.Read.All` and `Directory.Read.All`, kept "for backward compatibility".
- Properties of the team resource (https://learn.microsoft.com/en-us/graph/api/resources/team?view=graph-rest-1.0): id, classification, classSettings, createdDateTime, description, displayName, funSettings, guestSettings, internalId, isArchived, memberSettings, messagingSettings, specialization, summary, tenantId, visibility, webUrl. The sample answer of Get team also shows `discoverySettings` and `summary` (ownersCount, membersCount, guestsCount); the sample of List teams adds `isMembershipLimitedToOwners` and `tagSettings`, which the resource page does not list (not requested).
- The settings objects as shown in the sample: memberSettings (allowCreateUpdateChannels, allowDeleteChannels, allowAddRemoveApps, allowCreateUpdateRemoveTabs, allowCreateUpdateRemoveConnectors), guestSettings (allowCreateUpdateChannels, allowDeleteChannels), messagingSettings (allowUserEditMessages, allowUserDeleteMessages, allowOwnerDeleteMessages, allowTeamMentions, allowChannelMentions), funSettings (allowGiphy, giphyContentRating, allowStickersAndMemes, allowCustomMemes), discoverySettings (showInTeamsSearchAndSuggestions).
- Limits: https://learn.microsoft.com/en-us/graph/throttling-limits ("Microsoft Teams service limits"): `GET /teams/{team-id}` 30 requests per second per app per tenant, 4 per second per team (1500 per second per app over all tenants). The engine's own pacing is far slower, so this is not reached.

Landing: one row per team, `TeamId` plus every top-level property as a column and every nested object flattened with the object name minus `Settings` as prefix: `member_allowDeleteChannels`, `guest_allowDeleteChannels`, `messaging_allowUserEditMessages`, `fun_allowGiphy`, `fun_giphyContentRating`, `discovery_showInTeamsSearchAndSuggestions`, `summary_ownersCount`. `$select` lists all documented properties; if Graph refuses it, the config key `collectors.graph-team-settings.select` replaces it.

Cost: one request per team, per cadence (weekly); for example, N teams are N requests. JSON batching (`POST /$batch`, up to 20 requests per call, https://learn.microsoft.com/en-us/graph/json-batching; each request in a batch counts against its own throttling limit and may answer 429) is NOT supported by the engine today: `Invoke-MggApi` refuses POST unless marked `-ReadPost`, and no collector or module builds a batch body or splits a batch answer. It was not added. It would cut the number of HTTP round trips by up to 20 times, but not the number of Teams requests that the throttling limits count, so the gain is in time per call, not in quota.

## 15. Teams: channels

Collector `graph-team-channels`, tables `Teams_Channel` (one row per team and channel) and `Teams_ChannelVisit` (`TeamId, State, ChannelCount`). Visit per team over `Teams_Team_Current`.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint chosen: `GET /teams/{team-id}/allChannels`, Graph v1.0, `$filter` and `$select`, paged with `@odata.nextLink`. Page: https://learn.microsoft.com/en-us/graph/api/team-list-allchannels?view=graph-rest-1.0 . Permission, application: `Channel.ReadBasic.All` (least privileged, tenant wide); higher: `ChannelSettings.Read.All`, `ChannelSettings.ReadWrite.All`. Not available in China operated by 21Vianet.
- Alternative: `GET /teams/{team-id}/channels` (https://learn.microsoft.com/en-us/graph/api/channel-list?view=graph-rest-1.0): application least privileged is `ChannelSettings.Read.Group` (resource-specific consent), `Channel.ReadBasic.All` is listed as higher; `$filter` and `$select`; limit 60 per second per app per tenant, 4 per second per team.
- Why `allChannels`: it returns the channels hosted in the team and also the incoming channels (shared into the team from another team or tenant). Each has `@odata.id` with the host's team (`/tenants/{tenant}/teams/{host team}/channels/{id}`) and `tenantId`. `channels` shows only what the team hosts and so hides where a shared channel lives. Same permission for both. The collector lands `OdataId`, `HostTeamId` (from the path) and `IsIncoming` (1 when the host team is not the visited team). A channel shared with several teams appears once for each team, so the identity is `TeamId` + `ChannelId`. Note from the page: calling the `@odata.id` URL fails for cross-tenant shared channels unless the `/tenants/{id}` part is removed (known issue).
- Properties (https://learn.microsoft.com/en-us/graph/api/resources/channel?view=graph-rest-1.0): id, createdDateTime, description, displayName, email, isArchived, isFavoriteByDefault, layoutType, membershipType (`standard`, `private`, `shared`, `unknownFutureValue`), migrationMode, originalCreatedDateTime, tenantId, webUrl, summary (only when selected on Get channel, so not requested). `email` and `moderationSettings` are documented as expensive and slow on the list calls, and are left out of `$select`. `layoutType` is null in list answers (documented known issue); `createdDateTime` was null for the shared channel in the sample.
- `shared` is an evolvable enum member: Microsoft says to send `Prefer: include-unknown-enum-members` to get it; the collector sends it on every page.
- `MembersKey` = `<team id>/<channel id>` for the private and shared channels the team itself hosts, empty otherwise; `graph-team-channel-members` reads it.
- Limits: https://learn.microsoft.com/en-us/graph/throttling-limits: list channels 60 per second per app per tenant, 4 per second per team. The page for allChannels gives no figure of its own. Not verified: a page size, how many channels a team can hold (not stated on the pages read).

## 16. Teams: members of private and shared channels

Collector `graph-team-channel-members`, tables `Teams_ChannelMember` (one row per member) and `Teams_ChannelMemberVisit` (`MembersKey, TeamId, ChannelId, State, MemberCount`). Visit per `MembersKey` of `Teams_Channel_Current`, so only private and shared channels hosted by the team. Standard channels have the members of the team, which `graph-groups` lands.

Confirmed in Microsoft's documentation (read 2026-12):

- Endpoint: `GET /teams/{team-id}/channels/{channel-id}/members`, Graph v1.0. Page: https://learn.microsoft.com/en-us/graph/api/channel-list-members?view=graph-rest-1.0 . It lists "direct members of standard, private, and shared channels". The channel id contains `:` and `@` and is escaped in the address (`19%3A...%40thread.tacv2`, as in the page's example). The call `.../allMembers` (direct and indirect members of a shared channel) exists and is not used.
- Permission, application: `ChannelMember.Read.Group` (resource-specific consent) least privileged; `ChannelMember.Read.All` (tenant wide, used here), `ChannelMember.ReadWrite.All`, `ChannelMember.ReadWrite.Group`. So it is application-capable. No beta or delegated-only dependency.
- Paging: `$filter`, `$select`, `$top`; default page 100, maximum 999 (the collector asks for 999) and `@odata.nextLink` is followed.
- Properties (conversationMember, sample): `@odata.type` (`aadUserConversationMember`), id (the membership id, an opaque string that must not be parsed), roles (`[]` for a member, `owner`, `guest`), displayName, userId, email; the resource also has tenantId and visibleHistoryStartDateTime. The page warns that members may come from other tenants. Landed: `MemberType`, `MembershipId`, `Roles` (the raw list as JSON), `Role` (owner, guest or member, derived), `DisplayName`, `UserId`, `Email`, `TenantId`, and any other property as returned.
- Limit: 60 per second per app per tenant and 1 per second per channel (https://learn.microsoft.com/en-us/graph/throttling-limits).
- Not verified: the page says "Only a user who is a member of the shared channel can retrieve the channel member list" for shared channels while it also lists an application permission; whether an app-only call works for a shared channel on a tenant is only known by running it. A 403 is an Error and is not hidden.
## 17. Mail contacts, distribution groups and dynamic groups

Collectors `exo-mail-contacts`, `exo-distribution-groups`, `exo-dynamic-distribution-groups`, `exo-dynamic-distribution-group-members`. Landed raw, one row per object; no report or view reads them yet. All four need `Exchange.ManageAsApp` and the **View-Only Recipients** Exchange role (Microsoft's role list: https://learn.microsoft.com/en-us/exchange/permissions-exo/permissions-exo, which assigns it to View-Only Organization Management, Help Desk, Compliance Management, Hygiene Management and Organization Management). Nothing here has run against a tenant.

Confirmed in Microsoft's documentation (read 2026-12):

- `Get-MailContact` (https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-mailcontact) and `Get-MailUser` (https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-mailuser): no mandatory parameter, `-ResultSize` (default 1000, so the feed passes `Unlimited`). `Get-MailUser` also returns the guest users of Microsoft 365 Groups. `RecipientTypeDetails` filter values of Get-MailContact: `MailContact`, `MailForestContact`. The pages do not list output properties; the property names in the collector (`ExternalEmailAddress, PrimarySmtpAddress, Alias, HiddenFromAddressListsEnabled, WhenCreated, WhenChanged, ExternalDirectoryObjectId`) come from the Exchange recipient object and are marked VERIFY ON TENANT. A missing property lands as NULL.
- `Get-DistributionGroup` (https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-distributiongroup): returns distribution groups and mail-enabled security groups; `-RecipientTypeDetails` values `MailNonUniversalGroup`, `MailUniversalDistributionGroup`, `MailUniversalSecurityGroup`, `RoomList`; `-ResultSize` default 1000. Exchange Online only: the switches `-IncludeManagedByWithDisplayNames`, `-IncludeAcceptMessagesOnlyFromWithDisplayNames`, `-IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames`, `-IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames`, `-IncludeBypassModerationFromSendersOrMembersWithDisplayNames`, `-IncludeGrantSendOnBehalfToWithDisplayNames`, `-IncludeModeratedByWithDisplayNames`. The page says that without them the AcceptMessagesOnlyFrom... recipients "are shown as GUIDs" and the matching `...WithDisplayNames` property is empty (and that `ManagedByWithDisplayNames` is empty). There is no such switch for the `RejectMessagesFrom...` lists. The feed uses all seven switches and lands both the raw and the resolved list.
- `Get-DynamicDistributionGroup` (https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-dynamicdistributiongroup): same switches and `-ResultSize`; the page's own example reads `RecipientFilter` and `RecipientContainer` and passes them to `Get-Recipient -RecipientPreviewFilter`. "The group membership is recalculated whenever an email message is sent to the group."
- `Get-DynamicDistributionGroupMember` (https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-dynamicdistributiongroupmember): Exchange Online only. It returns "the calculated membership list that's stored on dynamic distribution group objects. The results from this cmdlet are updated every 24 hours." Parameters: `-Identity` (mandatory; name, alias, DN, canonical DN, e-mail address or GUID), `-ResultSize` (default 1000), `-IncludeSoftDeletedObjects`. There is **no count option**.

### Mail contacts and mail users (`Exo_MailContact`)

| Report field | Landing | Worth knowing |
|---|---|---|
| Kind | `RecipientTypeDetails` | `MailContact` or `MailUser` (a guest of a Microsoft 365 Group is a `GuestMailUser`). |
| External address | `ExternalEmailAddress` | Text as Exchange returns it, normally with the type prefix (`SMTP:name@example.com`). Strip the prefix in the view. |
| Address in this tenant | `PrimarySmtpAddress`, `EmailAddresses` (JSON list) | The contact's own address inside the tenant (often a tenant domain), not the external one. |
| Name | `DisplayName`, `Name`, `Alias` | |
| Hidden | `HiddenFromAddressListsEnabled` | `0`/`1`. |
| Dates | `WhenCreated`, `WhenChanged` | ISO text, UTC. |
| Directory id | `ExternalDirectoryObjectId` | The Entra object id where the object has one (a mail user normally does; a mail contact has one when it is synced to Entra as a contact). Join to `Entra_User.Id` lower-cased; NULL or empty means no Entra object. |

### Distribution groups (`Exo_DistributionGroup`) and dynamic groups (`Exo_DynamicDistributionGroup`)

| Report field | Landing | Worth knowing |
|---|---|---|
| Identity | `Identity`, `Guid`, `ExternalDirectoryObjectId`, `PrimarySmtpAddress`, `Alias`, `DisplayName` | Join to `Entra_Group.Id` on `ExternalDirectoryObjectId` where present (cloud and synced groups); for a dynamic group the Entra object may not exist, join on `PrimarySmtpAddress`. |
| Kind | `RecipientTypeDetails`, `GroupType` | `MailUniversalDistributionGroup`, `MailUniversalSecurityGroup`, `MailNonUniversalGroup`, `RoomList`, `DynamicDistributionGroup`. `GroupType` is Exchange's flags text, for example `Universal, SecurityEnabled`. |
| Owners | `ManagedBy` (JSON list, raw), `ManagedByWithDisplayNames` (JSON list) | See "The form of ManagedBy" below. An empty list means Exchange returned no owner. |
| Hidden | `HiddenFromAddressListsEnabled` | `0`/`1`. |
| Accepts external senders | `RequireSenderAuthenticationEnabled` | `1` = only authenticated (internal) senders may send to the group; `0` = the group also accepts mail from external senders. |
| Sender allow lists | `AcceptMessagesOnlyFrom`, `AcceptMessagesOnlyFromDLMembers`, `AcceptMessagesOnlyFromSendersOrMembers` and their `...WithDisplayNames` twins | JSON lists. All empty = anyone allowed by the rule above. `...SendersOrMembers` is the union form the admin center writes. Without the display-name switch the entries are GUIDs; the twins hold the resolved form. |
| Sender block lists | `RejectMessagesFrom`, `RejectMessagesFromDLMembers`, `RejectMessagesFromSendersOrMembers` | JSON lists, raw: no display-name twin exists. |
| Moderation | `ModerationEnabled`, `ModeratedBy`, `BypassModerationFromSendersOrMembers`, `SendModerationNotifications` (+ twins) | `SendModerationNotifications` is `Never`, `Internal` or `Always`. |
| Join, depart | `MemberJoinRestriction`, `MemberDepartRestriction` | `Open`, `Closed` or `ApprovalRequired` (join only). Not on dynamic groups. |
| Created | `WhenCreated`, `WhenChanged` | ISO text, UTC. |
| Synced | `IsDirSynced` | `1` = mastered on premises. Not on dynamic groups. |
| Filter | `Exo_DynamicDistributionGroup.RecipientFilter`, `LdapRecipientFilter`, `RecipientContainer`, `IncludedRecipients` | OPATH filter text as stored. `RecipientContainer` is the scope the filter is evaluated in. |

### The form of ManagedBy

Microsoft's pages do not state the form of the `ManagedBy` output (they state the accepted input forms: name, alias, DN, canonical DN, e-mail address, GUID). From the object type (a list of Exchange directory object ids, `ADObjectId`) Exchange Online is expected to return each owner as the owner's **name** (the object's `Name`/common name, not the display name and not the SMTP address), and a GUID only where the name cannot be formed. That has not been seen on a tenant. For that reason the feed keeps `ManagedBy` exactly as returned **and** `ManagedByWithDisplayNames`, which the documentation says holds "the SMTP addresses and display names of group owners". The intended reading for reports, to be confirmed on a tenant before it is relied on: an owner entry present in `ManagedBy` and with a matching entry in `ManagedByWithDisplayNames` is a resolved owner; an owner in `ManagedBy` without one is "not resolved", which is not the same as deleted. Telling a deleted owner from an unresolved one needs a second source: match `ManagedBy` entries against `Exo_Mailbox` (`Name`, `Alias`) and `Entra_User`, and treat only an owner who is absent from every one of them **and** from `ManagedByWithDisplayNames` as probably deleted. Entra-side group owners are in `Entra_GroupOwner` (feed `graph-group-owners`) and are the better source for an Entra-backed group.

### Dynamic group members (`Exo_DynamicDistributionGroupMember`, `...Visit`)

Choice: the feed lands the **member list**, plus a visit row per group with the count, because the documentation shows no way to ask for a count. `Get-DynamicDistributionGroupMember` always returns the stored list; `-ResultSize` limits it, but a count needs all of it. The visit row (`DynamicGroup, State, MemberCount`) gives the count without a query over the member table; `State` is `Active` or `NotFound`.

What it costs: one call per dynamic group, and each call transfers and holds every member of that group. The list is Exchange's stored, daily refreshed result, so it is not a live evaluation of the filter (the alternative, `Get-Recipient -RecipientPreviewFilter`, is live but is not cheaper). `-ResultSize Unlimited` is mandatory: the default 1000 would cut a larger group without an error and the count would be wrong. For a group with a very large member list the call is a long paged read, the collector holds all members in memory, and the visit writes that many rows in one transaction (about 100 bytes of text per row plus the index): expect a long run per such group and memory and store growth per run, repeated weekly. Because the feed is weekly and per group, run it first with `-MaxItems 5`, check `MemberCount` against the admin center, and raise the cadence in the config if the load is too heavy. Not measured on a tenant.

## Dates and times

| Source | Form | In SQLite |
|---|---|---|
| Graph and Exchange date-times | ISO text ending in `Z`, in UTC | `date(x)`, `datetime(x)`, `julianday(x)` work. Compare as text or with `julianday`. |
| CSV usage reports | `YYYY-MM-DD`, no time | Text. Compare with the report date, not with today. |
| `_CollectedUtc` | ISO text, UTC | The time the engine stored the row. |

"Days since" is always measured against the data date of the source (the report date), not against the moment you open the report. Otherwise the same row changes class every day without any change in the data.
