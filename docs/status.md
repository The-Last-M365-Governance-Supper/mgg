# Status of the feeds and report packs

What has run where, stated exactly. "Ran on a tenant" means the feed has completed at least one read-only run on a Microsoft 365 tenant. "Preview: offline tests only" means the feed has been tested offline against recorded or faked responses and has not completed a run on any tenant; its `VERIFY ON TENANT` marks in the collector header are still open. Nothing here says a feed is correct on every tenant: only one tenant has been tried, and a second has not.

## Feeds

| Feed | Area | Table(s) | Status |
|---|---|---|---|
| `exo-app-role-assignments` | Exchange Online | `Exo_AppRoleAssignment`, `Exo_ManagementScope` | Preview: offline tests only |
| `exo-application-access-policies` | Exchange Online | `Exo_ApplicationAccessPolicy` | Preview: offline tests only |
| `exo-calendar-processing` | Exchange Online | `Exo_CalendarProcessing`, `Exo_CalendarProcessingVisit` | Preview: offline tests only |
| `exo-distribution-groups` | Exchange Online | `Exo_DistributionGroup` | Preview: offline tests only |
| `exo-dynamic-distribution-group-members` | Exchange Online | `Exo_DynamicDistributionGroupMember`, `Exo_DynamicDistributionGroupMemberVisit` | Preview: offline tests only |
| `exo-dynamic-distribution-groups` | Exchange Online | `Exo_DynamicDistributionGroup` | Preview: offline tests only |
| `exo-mail-contacts` | Exchange Online | `Exo_MailContact` | Preview: offline tests only |
| `exo-mailbox-folder-permissions` | Exchange Online | `Exo_FolderPermission`, `Exo_FolderPermissionVisit` | Ran on a tenant |
| `exo-mailbox-permissions` | Exchange Online | `Exo_MailboxPermission`, `Exo_MailboxPermissionVisit` | Preview: offline tests only |
| `exo-mailbox-statistics` | Exchange Online | `Exo_MailboxStatistics`, `Exo_MailboxStatisticsVisit` | Preview: offline tests only |
| `exo-mailboxes` | Exchange Online | `Exo_Mailbox` | Ran on a tenant |
| `exo-recipient-permissions` | Exchange Online | `Exo_RecipientPermission` | Ran on a tenant |
| `exo-service-principals` | Exchange Online | `Exo_ServicePrincipal` | Preview: offline tests only |
| `graph-app-audit-entries` | Microsoft Graph | `Entra_AppAuditEntry`, `Entra_AppAuditProperty`, `Entra_AppAuditRead` | Preview: offline tests only (optional) |
| `graph-app-consent-requests` | Microsoft Graph | `Entra_AppConsentRequest`, `Entra_AppConsentUserRequest` | Preview: offline tests only |
| `graph-app-credential-signin-activity` | Microsoft Graph | `Entra_AppCredentialSignInActivity` | Preview: offline tests only |
| `graph-app-federated-credentials` | Microsoft Graph | `Entra_AppFederatedCredential` | Preview: offline tests only (optional) |
| `graph-app-governance-settings` | Microsoft Graph | `Entra_AppGovSetting`, `Entra_AppGovObject` | Preview: offline tests only (optional) |
| `graph-app-management-policies` | Microsoft Graph | `Entra_AppMgmtPolicySetting`, `Entra_AppMgmtPolicyObject`, `Entra_AppMgmtPolicyAssignment` | Preview: offline tests only (optional) |
| `graph-app-role-assigned-to` | Microsoft Graph | `Entra_AppRoleAssignedTo`, `Entra_AppRoleAssignedToVisit` | Preview: offline tests only |
| `graph-app-role-assignments` | Microsoft Graph | `Entra_AppRoleAssignment`, `Entra_AppRoleAssignmentVisit` | Ran on a tenant |
| `graph-app-signin-activity` | Microsoft Graph | `Entra_AppSignInActivity` | Ran on a tenant |
| `graph-app-token-issues` | Microsoft Graph | `Entra_AppTokenIssueDay`, `Entra_AppTokenIssueRead` | Preview: offline tests only (optional) |
| `graph-application-owners` | Microsoft Graph | `Entra_ApplicationOwner`, `Entra_ApplicationOwnerVisit` | Ran on a tenant |
| `graph-applications` | Microsoft Graph | `Entra_Application`, `Entra_ApplicationPassword`, `Entra_ApplicationKey`, `Entra_ApplicationPermission`, `Entra_ApplicationRedirectUri` | Ran on a tenant |
| `graph-assigned-group-sizes` | Microsoft Graph | `Entra_AssignedGroup`, `Entra_AssignedGroupVisit` | Preview: offline tests only |
| `graph-directory-audit-licences` | Microsoft Graph | `Entra_LicenceAudit`, `Entra_LicenceAuditTarget`, `Entra_LicenceAuditProperty`, `Entra_LicenceAuditRun`, `Entra_LicenceAuditDropped` | Preview: offline tests only |
| `graph-directory-role-assignments` | Microsoft Graph | `Entra_DirectoryRoleAssignment`, `Entra_DirectoryRoleDefinition` | Ran on a tenant |
| `graph-group-owners` | Microsoft Graph | `Entra_GroupOwner`, `Entra_GroupOwnerVisit` | Ran on a tenant |
| `graph-groups` | Microsoft Graph | `Entra_Group`, `Entra_GroupMember` | Ran on a tenant |
| `graph-licenses` | Microsoft Graph | `Entra_License` | Ran on a tenant |
| `graph-licensing-groups` | Microsoft Graph | `Entra_LicensingGroup`, `Entra_LicensingGroupLicense`, `Entra_LicensingGroupMember` | Preview: offline tests only |
| `graph-oauth2-grants` | Microsoft Graph | `Entra_OAuth2Grant` | Ran on a tenant |
| `graph-places` | Microsoft Graph | `Place_Room`, `Place_RoomList`, `Place_RoomListMember` | Preview: offline tests only |
| `graph-publisher-tenants` | Microsoft Graph | `Entra_PublisherTenant`, `Entra_PublisherTenantVisit` | Preview: offline tests only |
| `graph-report-active-users` | Microsoft Graph | `Report_ActiveUserDetail` | Ran on a tenant |
| `graph-report-m365-app-user-detail` | Microsoft Graph | `Report_M365AppUserDetail` | Preview: offline tests only |
| `graph-report-copilot-usage-user-detail` | Microsoft Graph | `Report_CopilotUsageUserDetail` | Preview: offline tests only (built, not yet run against a tenant) |
| `graph-report-copilot-user-count-summary` | Microsoft Graph | `Report_CopilotUserCountSummary` | Preview: offline tests only (built, not yet run against a tenant) |
| `graph-report-copilot-user-count-trend` | Microsoft Graph | `Report_CopilotUserCountTrend` | Preview: offline tests only (built, not yet run against a tenant) |
| `graph-report-mailbox-usage` | Microsoft Graph | `Report_MailboxUsageDetail` | Ran on a tenant |
| `graph-report-onedrive-usage-account` | Microsoft Graph | `Report_OneDriveUsageAccountDetail` | Preview: offline tests only |
| `graph-report-sharepoint-activity-user` | Microsoft Graph | `Report_SharePointActivityUserDetail` | Preview: offline tests only |
| `graph-report-sharepoint-site-usage` | Microsoft Graph | `Report_SharePointSiteUsageDetail` | Preview: offline tests only |
| `graph-report-teams-team-activity` | Microsoft Graph | `Report_TeamsTeamActivityDetail` | Preview: offline tests only |
| `graph-report-teams-user-activity` | Microsoft Graph | `Report_TeamsUserActivityDetail` | Preview: offline tests only |
| `graph-room-schedule` | Microsoft Graph | `Place_RoomSchedule`, `Place_RoomScheduleVisit` | Preview: offline tests only |
| `graph-service-health` | Microsoft Graph | `Svc_HealthOverview` | Ran on a tenant |
| `graph-service-issues` | Microsoft Graph | `Svc_Issue`, `Svc_IssuePost` | Ran on a tenant |
| `graph-service-messages` | Microsoft Graph | `Svc_Message` | Preview: offline tests only |
| `graph-service-principal-owners` | Microsoft Graph | `Entra_ServicePrincipalOwner`, `Entra_ServicePrincipalOwnerVisit` | Ran on a tenant |
| `graph-service-principals` | Microsoft Graph | `Entra_ServicePrincipal`, `Entra_ServicePrincipalPassword`, `Entra_ServicePrincipalKey`, `Entra_ServicePrincipalAppRole`, `Entra_ServicePrincipalScope` | Ran on a tenant |
| `graph-site-app-grants` | Microsoft Graph | `Spo_SiteAppGrant`, `Spo_SiteAppGrantVisit` | Preview: offline tests only (optional, off by default) |
| `graph-team-channel-members` | Microsoft Graph | `Teams_ChannelMember`, `Teams_ChannelMemberVisit` | Preview: offline tests only |
| `graph-team-channels` | Microsoft Graph | `Teams_Channel`, `Teams_ChannelVisit` | Preview: offline tests only |
| `graph-team-settings` | Microsoft Graph | `Teams_TeamSettings`, `Teams_TeamSettingsVisit` | Preview: offline tests only |
| `graph-subscriptions` | Microsoft Graph | `Entra_Subscription` | Preview: offline tests only |
| `graph-teams` | Microsoft Graph | `Teams_Team` | Preview: offline tests only |
| `graph-user-auth-methods` | Microsoft Graph | `Entra_UserAuthMethod`, `Entra_UserAuthMethodVisit` | Preview: offline tests only |
| `graph-user-employment-dates` | Microsoft Graph | `Entra_UserEmployment` | Preview: offline tests only (optional, off by default) |
| `graph-user-licenses` | Microsoft Graph | `Entra_UserLicense` | Preview: offline tests only |
| `graph-user-signin-activity` | Microsoft Graph | `Entra_UserSignInActivity` | Preview: offline tests only |
| `graph-users` | Microsoft Graph | `Entra_User` | Ran on a tenant |
| `powerbi-capacities` | Power BI | `PowerBi_Capacity` | Preview: offline tests only |
| `powerbi-published-to-web` | Power BI | `PowerBi_PublishedToWeb` | Preview: offline tests only |
| `powerbi-scan` | Power BI | `PowerBi_ScanWorkspace`, `PowerBi_ScanReport`, `PowerBi_ScanDataset`, `PowerBi_ScanWorkspaceUser` | Preview: offline tests only |
| `powerbi-shared-to-org` | Power BI | `PowerBi_SharedToOrg` | Preview: offline tests only |
| `powerbi-workspaces` | Power BI | `PowerBi_Workspace` | Preview: offline tests only |
| `spo-site-access` | SharePoint Online | `Spo_SiteRoleAssignment`, `Spo_SiteGroupMember`, `Spo_SiteAccessVisit` | Ran on a tenant |
| `spo-site-admin` | SharePoint Online | `Spo_SiteAdmin`, `Spo_SiteAdminVisit` | Ran on a tenant |
| `spo-site-owners` | SharePoint Online | `Spo_SiteOwner`, `Spo_SiteOwnerVisit` | Preview: offline tests only |
| `spo-site-preservation-hold` | SharePoint Online | `Spo_SitePreservationHold`, `Spo_SitePreservationHoldVisit` | Preview: offline tests only |
| `spo-site-propertybag` | SharePoint Online | `Spo_SitePropertyBag`, `Spo_SitePropertyBagVisit` | Ran on a tenant |
| `spo-site-web` | SharePoint Online | `Spo_SiteWeb` | Preview: offline tests only |
| `spo-sites` | SharePoint Online | `Spo_Site` | Ran on a tenant |

23 feeds ran on a tenant; 52 are preview (five of them, `graph-app-audit-entries`, `graph-app-federated-credentials`, `graph-app-governance-settings`, `graph-app-management-policies` and `graph-app-token-issues`, optional application feeds: offline tests only, endpoints read against the Microsoft documentation on 2026-12-24, their `VERIFY ON TENANT` marks are open).

## Notifications

| Part | Status |
|---|---|
| Notifications: built to the outbox (`.eml`, `.html`, `.json` envelope) | Built, tested offline on fixtures and on the demo store |
| Notice ledger, reminder, stepping up, digest | Built, tested offline; reads the engine's `Mgg_FindingState` when it exists (age not known otherwise) |
| Delivery (the optional Graph sender, test and live modes) | Built, tested offline with faked endpoints; not run against a tenant |
| Confirmation by reply mail | Not built (needs reading a mailbox) |

## Report packs

A pack is views over the landing tables of its feeds, plus Grafana dashboards. Dashboards: a first rendering pass was done by an independent tester in Grafana OSS 13.4 on the demo store for rc2; the defects found are fixed in this release and listed in `CHANGELOG.md`. A later pass by the same independent tester in a real Grafana OSS 13.4 (plugin 4.1.3) confirmed three things, and these are the only things claimed as confirmed in a real Grafana: the "All" selection works on the seven dashboards that were affected, in 22 page states; the footer is visible on all 74 dashboards; value mappings do apply on the category axis of a bar chart. The same pass found three blockers that are fixed in the code and have not yet been confirmed by the tester: the data source option (`database is locked (261)`, see `grafana\README.md`), two panels that failed with "VIEWs and/or subqueries nested too deep" (their views are kept tables now, `tools\Get-MggViewDepth.ps1`), and the JSON reader on other PowerShell builds (needs nothing but PowerShell's own cmdlets now; real PowerShell 7.4 and 7.6 are the tester's to confirm). Nothing more is claimed here about the dashboards being verified good. The views and dashboards were tested offline (fixture stores with invented data; panel queries run). No person has checked the report views against a tenant, and the dashboards have had only the first rendering pass described above (before that, only the Look-up page of the licences pack had been looked at in Grafana).

| Pack | Feeds it reads | Preview feeds among them |
|---|---|---|
| `apps` | `graph-app-role-assignments`, `graph-app-signin-activity`, `graph-application-owners`, `graph-applications`, `graph-directory-role-assignments`, `graph-service-principal-owners`, `graph-service-principals` | none |
| `copilot` | `graph-licenses`, `graph-report-copilot-usage-user-detail`, `graph-report-copilot-user-count-summary`, `graph-report-copilot-user-count-trend`, `graph-user-licenses`, `graph-users` (the pack stands alone: the licences pack need not be installed) | `graph-user-licenses`, and all three Copilot report feeds (built, not yet run against a tenant; column names checked against Microsoft's reference pages, not against a run) |
| `engine` | none: reads the engine's own `Http_*` views | none |
| `groups` | `graph-directory-role-assignments`, `graph-group-owners`, `graph-groups`, `graph-licensing-groups`, `graph-teams`, `graph-users`, `spo-site-web` | `graph-licensing-groups`, `graph-teams`, `spo-site-web` |
| `home` | none directly: counts and groups what the other packs give | none |
| `identity` | `graph-directory-role-assignments`, `graph-groups`, `graph-licenses`, `graph-user-auth-methods`, `graph-user-licenses`, `graph-user-signin-activity`, `graph-users` | `graph-user-auth-methods`, `graph-user-licenses`, `graph-user-signin-activity` |
| `licences` | `exo-mailbox-statistics`, `exo-mailboxes`, `graph-licenses`, `graph-licensing-groups`, `graph-report-mailbox-usage`, `graph-subscriptions`, `graph-user-licenses`, `graph-user-signin-activity`, `graph-users` | `exo-mailbox-statistics`, `graph-licensing-groups`, `graph-subscriptions`, `graph-user-licenses`, `graph-user-signin-activity` |
| `mailboxes` | `exo-mailbox-folder-permissions`, `exo-mailbox-permissions`, `exo-mailbox-statistics`, `exo-mailboxes`, `exo-recipient-permissions`, `graph-report-mailbox-usage`, `graph-users` | `exo-mailbox-permissions`, `exo-mailbox-statistics` |
| `retention` | `graph-report-sharepoint-site-usage`, `spo-site-preservation-hold`, `spo-site-propertybag`, `spo-sites` | `graph-report-sharepoint-site-usage`, `spo-site-preservation-hold` |
| `rooms` | `exo-calendar-processing`, `exo-mailbox-permissions`, `exo-mailboxes`, `graph-licenses`, `graph-places`, `graph-room-schedule`, `graph-user-licenses`, `graph-users` | `exo-calendar-processing`, `exo-mailbox-permissions`, `graph-places`, `graph-room-schedule`, `graph-user-licenses` |
| `service` | `graph-service-health`, `graph-service-issues`, `graph-service-messages` | `graph-service-messages` |
| `sites` | `graph-group-owners`, `graph-groups`, `graph-report-sharepoint-site-usage`, `graph-users`, `spo-site-access`, `spo-site-admin`, `spo-site-owners`, `spo-site-propertybag`, `spo-site-web`, `spo-sites` | `graph-report-sharepoint-site-usage`, `spo-site-owners`, `spo-site-web` |

The `home` pack reads the action and ownership lists of the other packs, so it is preview as far as any pack it reads is. The `engine` pack reads the engine's own tables and needs no feed.

## What "not collected" means on a page

A feed is in one of three states for a pack, whatever its row in the table above says: `complete` (a Complete load exists), `partial` (only Partial loads that carried rows: collected in part) or `none` (never attempted, failed, abandoned or only running). A feed that was never attempted has no `Feed` row, no `Load` row and no landing row, and is counted all the same: the pack's feeds are the ones its `landing-tables.txt` and the collector headers declare (`Mgg_PackFeed`), not the ones that happen to have run. A figure that rests on a `none` feed is shown as not collected, never as 0 or as all clear; a figure that rests on a `partial` feed is shown with what is missing. The views `Mgg_ViewBasis` and `Mgg_RuleState` say it per view and per rule (docs\reports.md, "What a figure rests on").

## Collected and read by no view

These landing tables are filled by a collector and read by **no view**: not by a report pack (`reports\*\views.sql`), not by the engine (`src\sql`), not by the notifications. The data is collected and kept, and nothing shows it. They are not hidden bugs and no pack is planned for them here: the list says plainly what is in the store and unused, so that nobody believes a page covers it. Data nobody reads should not be collected; if one of these feeds is not wanted it can be switched off (`Enabled` of the feed) until a pack reads it.

The list is made from the code: the `tables:` line of every collector header against every `views.sql` (a table, or its `_Current` view, as a whole word, comments left out). `tests\Test-CollectedUnread.ps1` fails when this table and that query differ, so a pack that starts to read one of them takes it off the list in the same change.

| Table | Feed | What it holds |
|---|---|---|
| `Entra_AppAuditRead` | `graph-app-audit-entries` | One of the tables of the feed: what was changed on which application (credentials, owners, consent, role members) and by what kind of actor, never which person |
| `Entra_AppConsentRequest` | `graph-app-consent-requests` | One of the tables of the feed: which applications people have asked an administrator to approve and how long the request has been waiting, without who asked or who reviewed |
| `Entra_AppConsentUserRequest` | `graph-app-consent-requests` | One of the tables of the feed: which applications people have asked an administrator to approve and how long the request has been waiting, without who asked or who reviewed |
| `Entra_AppCredentialSignInActivity` | `graph-app-credential-signin-activity` | When each secret or certificate of an application was last used to sign in, to tell a credential in use from one left behind |
| `Entra_AppFederatedCredential` | `graph-app-federated-credentials` | Whom the tenant trusts to sign in as an application without a secret (issuer and subject of each federated credential) |
| `Entra_AppGovObject` | `graph-app-governance-settings` | One of the tables of the feed: what the tenant allows around applications: who may register or consent, the consent workflow and the default credential lifetime limits |
| `Entra_AppGovSetting` | `graph-app-governance-settings` | One of the tables of the feed: what the tenant allows around applications: who may register or consent, the consent workflow and the default credential lifetime limits |
| `Entra_AppMgmtPolicyAssignment` | `graph-app-management-policies` | One of the tables of the feed: which custom application management policies (credential lifetime limits) exist and which applications and service principals they are assigned to |
| `Entra_AppMgmtPolicyObject` | `graph-app-management-policies` | One of the tables of the feed: which custom application management policies (credential lifetime limits) exist and which applications and service principals they are assigned to |
| `Entra_AppMgmtPolicySetting` | `graph-app-management-policies` | One of the tables of the feed: which custom application management policies (credential lifetime limits) exist and which applications and service principals they are assigned to |
| `Entra_AppRoleAssignedTo` | `graph-app-role-assigned-to` | Which users, groups and applications are assigned to each enterprise application, the other direction of the app role assignments feed |
| `Entra_AppRoleAssignedToVisit` | `graph-app-role-assigned-to` | Visit ledger of the `graph-app-role-assigned-to` feed |
| `Entra_AppTokenIssueDay` | `graph-app-token-issues` | One of the tables of the feed: how many tokens each application got per day, from which credential type and with what Conditional Access result, without any user, address or place |
| `Entra_AppTokenIssueRead` | `graph-app-token-issues` | One of the tables of the feed: how many tokens each application got per day, from which credential type and with what Conditional Access result, without any user, address or place |
| `Entra_AssignedGroup` | `graph-assigned-group-sizes` | How many members each group has, and whether it is dynamic, for the groups an enterprise application is assigned to |
| `Entra_AssignedGroupVisit` | `graph-assigned-group-sizes` | Visit ledger of the `graph-assigned-group-sizes` feed |
| `Entra_LicenceAudit` | `graph-directory-audit-licences` | One of the tables of the feed: how many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps |
| `Entra_LicenceAuditDropped` | `graph-directory-audit-licences` | One of the tables of the feed: how many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps |
| `Entra_LicenceAuditProperty` | `graph-directory-audit-licences` | One of the tables of the feed: how many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps |
| `Entra_LicenceAuditRun` | `graph-directory-audit-licences` | One of the tables of the feed: how many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps |
| `Entra_LicenceAuditTarget` | `graph-directory-audit-licences` | One of the tables of the feed: how many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps |
| `Entra_PublisherTenant` | `graph-publisher-tenants` | Which organisation (name and default domain) publishes each application that comes from another tenant |
| `Entra_PublisherTenantVisit` | `graph-publisher-tenants` | Visit ledger of the `graph-publisher-tenants` feed |
| `Entra_UserEmployment` | `graph-user-employment-dates` | When each user was hired and when the leave date is set, two dates for capacity planning (off by default) |
| `Exo_ApplicationAccessPolicy` | `exo-application-access-policies` | Which applications are limited to which mailbox group by an Exchange application access policy, the older way of scoping an application |
| `Exo_AppRoleAssignment` | `exo-app-role-assignments` | One of the tables of the feed: which applications hold which Exchange role and over which management scope, so an application's reach into mailboxes can be explained |
| `Exo_DistributionGroup` | `exo-distribution-groups` | Distribution groups (Exchange) |
| `Exo_DynamicDistributionGroup` | `exo-dynamic-distribution-groups` | Dynamic distribution groups |
| `Exo_DynamicDistributionGroupMember` | `exo-dynamic-distribution-group-members` | Members of a dynamic distribution group |
| `Exo_DynamicDistributionGroupMemberVisit` | `exo-dynamic-distribution-group-members` | Visit ledger of the member feed |
| `Exo_MailboxStatisticsVisit` | `exo-mailbox-statistics` | Visit ledger of the mailbox statistics feed (the statistics themselves are read) |
| `Exo_MailContact` | `exo-mail-contacts` | Mail contacts |
| `Exo_ManagementScope` | `exo-app-role-assignments` | One of the tables of the feed: which applications hold which Exchange role and over which management scope, so an application's reach into mailboxes can be explained |
| `Exo_ServicePrincipal` | `exo-service-principals` | Which service principals Exchange itself knows, so an Exchange role assignment can be matched to its Entra application |
| `PowerBi_Workspace` | `powerbi-workspaces` | Power BI workspaces |
| `Report_M365AppUserDetail` | `graph-report-m365-app-user-detail` | Which Microsoft 365 apps (Outlook, Word, Excel, PowerPoint, OneNote, Teams) each user used on which platform over the last 180 days, from Microsoft's own usage report |
| `Report_OneDriveUsageAccountDetail` | `graph-report-onedrive-usage-account` | How much OneDrive storage and how many files each account holds and when it was last active, from Microsoft's own usage report |
| `Report_SharePointActivityUserDetail` | `graph-report-sharepoint-activity-user` | What each user did in SharePoint over the last 180 days (files viewed, edited, synced, shared inside and outside), from Microsoft's own usage report |
| `Report_TeamsTeamActivityDetail` | `graph-report-teams-team-activity` | Usage report: Teams team activity |
| `Spo_SiteAppGrant` | `graph-site-app-grants` | Which applications were granted access to which site through the selected-sites model (off by default) |
| `Spo_SiteAppGrantVisit` | `graph-site-app-grants` | Visit ledger of the `graph-site-app-grants` feed |
| `Teams_Channel` | `graph-team-channels` | Channels of a team |
| `Teams_ChannelMember` | `graph-team-channel-members` | Members of a channel |
| `Teams_ChannelMemberVisit` | `graph-team-channel-members` | Visit ledger of the channel member feed |
| `Teams_ChannelVisit` | `graph-team-channels` | Visit ledger of the channel feed |
| `Teams_TeamSettings` | `graph-team-settings` | Settings of a team |
| `Teams_TeamSettingsVisit` | `graph-team-settings` | Visit ledger of the team settings feed |

`Teams_Team` is not on the list since the groups pack reads it, in one view only: `Group_UsedFor` (a team built on a group is a use of the group, so the rules ABANDONED and EMPTY do not call that group deletable). Nothing else reads a table of the Teams feeds.

The sign-in methods feed (`graph-user-auth-methods`) used to land more than the identity pack reads (the method id, display name, phone number and type, mail address and the whole method object); it now lands only `UserId`, `MethodType` and `CreatedDateTime` (and the visit table's `State` and `MethodCount`). A store filled by an older build keeps the old columns until the operator removes them: `docs\upgrade-and-uninstall.md`.

## Ask server

| Part | Status |
|---|---|
| `src\Start-MggAskServer.ps1` (MCP over standard input/output) | Preview: offline tests only, on the demo store of invented data; no assistant has been connected to a real store |
| `mgg_priorities` | Preview: offline tests only; ages need the finding history (`Mgg_FindingState`), which the ask tests build as a small fixture; the tool says "age not known" without it |
| The assistant exam (`tools\Test-MggAssistant.ps1`, `tests\assistant\`) | Exam: built; no assistant has been examined yet. The checker is proved on planted transcripts only (`tests\Test-AssistantExam.ps1`); the bars have never met a real model |
| `Setup_Glossary` (the organisation's own words) | Preview: offline tests only; example rows are invented |
