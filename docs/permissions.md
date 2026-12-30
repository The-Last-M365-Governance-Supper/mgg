# What the engine reads, and what it needs to read it

This page is for an administrator or a security reviewer who has to decide whether the engine may run on a tenant. It lists every feed, the call it makes, the permission it needs and the report pack that uses it. Then it says what the engine never does, and what the smallest set of permissions is for each pack.

It is taken from the collector headers in `collectors\`, the HTTP module in `src\lib\Mgg.Http.psm1` and the tests. It does not replace them. The per-feed detail is in [feeds.md](feeds.md) and the longer review is in [security-assessment.md](security-assessment.md). Both are checked against the code by tests; this page is not checked line by line, so when two pages differ, the collector header is right.

## In short

- There are 75 feeds. Every collector only reads.
- Every permission asked for is an application permission that reads. Two are broader than the reading they are used for; they are named under "Broad grants" below.
- Nothing is granted for you. You choose which feeds run, and you grant only what those feeds need.
- One optional part, off by default, can send e-mail. It is not a collector and uses its own app. See "What it never does".

## How the engine signs in

- Collectors sign in as an application with a certificate. No user signs in.
- Each connector (`graph`, `exo`, `spo`, `powerbi`, and the optional `mail`) can use its own app registration. You can keep the permissions spread over several apps. The `mail` connector never uses the collector app unless you set `shareCollectorApp`.
- The sign-in is a POST to the Microsoft sign-in service. That is how a token is asked for.
- Hosts contacted: `login.microsoftonline.com`, `graph.microsoft.com`, `api.powerbi.com`, the SharePoint host of your tenant, and Exchange Online through the `ExchangeOnlineManagement` module you install yourself. There is no call to the Office 365 Management Activity API.

## Every feed, the call and the permission

The permission is the text of the collector header. The words "Microsoft Graph" are left out of the Graph rows: all of them are application permissions on the Microsoft Graph resource. Rows marked "verify" take their permission or role from the header, and the header itself says it was not confirmed on a tenant.

| Feed | API | Call | Permission | Pack that reads it |
|---|---|---|---|---|
| exo-app-role-assignments | Exchange Online | Get-ManagementRoleAssignment (assignee a service principal) and Get-ManagementScope | Exchange.ManageAsApp (application) and a view-only Exchange role; first to try: View-Only Configuration (role from the header; verify) | none yet |
| exo-application-access-policies | Exchange Online | Get-ApplicationAccessPolicy | Exchange.ManageAsApp (application) and a view-only Exchange role; first to try: View-Only Configuration (role from the header; verify) | none yet |
| exo-calendar-processing | Exchange Online | cmdlet Get-CalendarProcessing, one call per room or equipment mailbox | Exchange.ManageAsApp (application) and a view-only Exchange role (role from the header; verify) | `rooms` |
| exo-distribution-groups | Exchange Online | cmdlet Get-DistributionGroup, one call for the whole tenant | Exchange.ManageAsApp (application) and the Exchange role View-Only Recipients | none yet |
| exo-dynamic-distribution-group-members | Exchange Online | cmdlet Get-DynamicDistributionGroupMember, one call per group | Exchange.ManageAsApp (application) and the Exchange role View-Only Recipients | none yet |
| exo-dynamic-distribution-groups | Exchange Online | cmdlet Get-DynamicDistributionGroup, one call for the whole tenant | Exchange.ManageAsApp (application) and the Exchange role View-Only Recipients | none yet |
| exo-mail-contacts | Exchange Online | cmdlets Get-MailContact and Get-MailUser, one call each for the whole tenant | Exchange.ManageAsApp (application) and the Exchange role View-Only Recipients | none yet |
| exo-mailbox-folder-permissions | Exchange Online | cmdlets Get-EXOMailboxFolderStatistics and Get-EXOMailboxFolderPermission, per mailbox and folder | Exchange.ManageAsApp (application) and a view-only Exchange role | `mailboxes`, `rooms` |
| exo-mailbox-permissions | Exchange Online | cmdlet Get-EXOMailboxPermission, one call per mailbox | Exchange.ManageAsApp (application) and a view-only Exchange role | `mailboxes`, `rooms` |
| exo-mailbox-statistics | Exchange Online | cmdlet Get-EXOMailboxStatistics, one call per mailbox and one for its archive | Exchange.ManageAsApp (application) and a view-only Exchange role | `identity`, `licences`, `mailboxes` |
| exo-mailboxes | Exchange Online | cmdlet Get-EXOMailbox, one call for the whole tenant | Exchange.ManageAsApp (application) and a view-only Exchange role | `identity`, `licences`, `mailboxes`, `rooms` |
| exo-recipient-permissions | Exchange Online | cmdlet Get-EXORecipientPermission, one call for the whole tenant | Exchange.ManageAsApp (application) and a view-only Exchange role | `mailboxes`, `rooms` |
| exo-service-principals | Exchange Online | Get-ServicePrincipal | Exchange.ManageAsApp (application) and a view-only Exchange role; first to try: View-Only Configuration (role from the header; verify) | none yet |
| graph-app-audit-entries | Graph | GET /auditLogs/directoryAudits, categories ApplicationManagement and RoleManagement, one complete UTC day at a time | AuditLog.Read.All (application) | `apps` |
| graph-app-consent-requests | Graph | GET /identityGovernance/appConsent/appConsentRequests and, per request, its userConsentRequests | ConsentRequest.Read.All (application) | none yet |
| graph-app-credential-signin-activity | Graph beta | GET /reports/appCredentialSignInActivities | AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | none yet |
| graph-app-federated-credentials | Graph | GET /applications filtered to those with federated identity credentials, credentials expanded | Application.Read.All (application) | none yet |
| graph-app-governance-settings | Graph | GET /policies/authorizationPolicy, /policies/adminConsentRequestPolicy and /policies/defaultAppManagementPolicy | Policy.Read.All (application) | none yet |
| graph-app-management-policies | Graph | GET /policies/appManagementPolicies and, per policy, its appliesTo list | Policy.Read.All and Application.Read.All (application) | none yet |
| graph-app-role-assigned-to | Graph | GET /servicePrincipals/{id}/appRoleAssignedTo, one call per service principal | Application.Read.All (application) | none yet |
| graph-app-role-assignments | Graph | GET /servicePrincipals/{id}/appRoleAssignments, one call per service principal | Application.Read.All (application) | `apps` |
| graph-app-signin-activity | Graph beta | GET /reports/servicePrincipalSignInActivities | AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | `apps` |
| graph-app-token-issues | Graph beta | GET /auditLogs/signIns, service principal and managed identity sign-ins, aggregated per complete UTC day | AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | none yet |
| graph-application-owners | Graph | GET /applications/{id}/owners, one call per application | Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | `apps` |
| graph-applications | Graph | GET /applications | Application.Read.All (application) | `apps` |
| graph-assigned-group-sizes | Graph | GET /groups/{id} and /groups/{id}/transitiveMembers/$count, one group at a time | Group.Read.All (application) | none yet |
| graph-directory-audit-licences | Graph | GET /auditLogs/directoryAudits, filtered to licence changes and licensing-group membership changes (first run reads the groups that assign licences) | AuditLog.Read.All and Group.Read.All (application) | none yet |
| graph-directory-role-assignments | Graph | GET /roleManagement/directory/roleDefinitions and /roleManagement/directory/roleAssignments | RoleManagement.Read.Directory (application) | `apps`, `groups`, `identity` |
| graph-group-owners | Graph | GET /groups/{id}/owners, one call per group | Group.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | `groups`, `sites` |
| graph-groups | Graph | GET /groups/delta (first run all, later runs only changes) | Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application) | `apps`, `groups`, `identity`, `sites` |
| graph-licenses | Graph | GET /subscribedSkus?$select=id,skuId,skuPartNumber,appliesTo,capabilityStatus,consumedUnits,prepaidUnits,servicePlans | LicenseAssignment.Read.All or Directory.Read.All (application) | `copilot`, `identity`, `licences`, `rooms` |
| graph-licensing-groups | Graph | GET /groups (filtered, or the groups named in the setting) and GET /groups/{id}/members | Group.Read.All and User.Read.All (application) | `groups`, `licences` |
| graph-oauth2-grants | Graph | GET /oauth2PermissionGrants?$select=id,clientId,consentType,principalId,resourceId,scope | Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed) | `apps` |
| graph-places | Graph | GET /places/microsoft.graph.room, GET /places/microsoft.graph.roomlist and GET /places/{list}/microsoft.graph.roomlist/rooms | Place.Read.All (application) | `rooms` |
| graph-publisher-tenants | Graph | GET /tenantRelationships/findTenantInformationByTenantId, one call per publisher tenant | CrossTenantInformation.ReadBasic.All (application) | none yet |
| graph-report-active-users | Graph | GET /reports/getOffice365ActiveUserDetail(period='D180')?$format=text/csv | Reports.Read.All (application) | `identity`, `licences` |
| graph-report-copilot-usage-user-detail | Graph | Copilot usage report getMicrosoft365CopilotUsageUserDetail(period='D180') (CSV; the period is set in the config) | Reports.Read.All (application) | `copilot` |
| graph-report-copilot-user-count-summary | Graph | Copilot usage report getMicrosoft365CopilotUserCountSummary(period='D180') (CSV; the period is set in the config) | Reports.Read.All (application) | `copilot` |
| graph-report-copilot-user-count-trend | Graph | Copilot usage report getMicrosoft365CopilotUserCountTrend(period='D180') (CSV; the period is set in the config) | Reports.Read.All (application) | `copilot` |
| graph-report-m365-app-user-detail | Graph | GET /reports/getM365AppUserDetail(period='D180') (CSV) | Reports.Read.All (application) | none yet |
| graph-report-mailbox-usage | Graph | GET /reports/getMailboxUsageDetail(period='D7')?$format=text/csv | Reports.Read.All (application) | `identity`, `licences`, `mailboxes` |
| graph-report-onedrive-usage-account | Graph | GET /reports/getOneDriveUsageAccountDetail(period='D180') (CSV) | Reports.Read.All (application) | none yet |
| graph-report-sharepoint-activity-user | Graph | GET /reports/getSharePointActivityUserDetail(period='D180') (CSV) | Reports.Read.All (application) | none yet |
| graph-report-sharepoint-site-usage | Graph | GET /reports/getSharePointSiteUsageDetail(period='D180')?$format=text/csv | Reports.Read.All (application) | `retention`, `sites` |
| graph-report-teams-team-activity | Graph | GET /reports/getTeamsTeamActivityDetail(period='D180')?$format=text/csv | Reports.Read.All (application) | none yet |
| graph-report-teams-user-activity | Graph | GET /reports/getTeamsUserActivityUserDetail(period='D180')?$format=text/csv | Reports.Read.All (application) | `identity`, `licences` |
| graph-room-schedule | Graph | POST /users/{viewer}/calendar/getSchedule (a read-only call), one call per 20 rooms and 28 days | Calendars.ReadBasic.All (application) (verify: header marks whether this permission reaches other rooms) | `rooms` |
| graph-service-health | Graph | GET /admin/serviceAnnouncement/healthOverviews | ServiceHealth.Read.All (application) | `service` |
| graph-service-issues | Graph | GET /admin/serviceAnnouncement/issues | ServiceHealth.Read.All (application) | `service` |
| graph-service-messages | Graph | GET /admin/serviceAnnouncement/messages | ServiceMessage.Read.All (application) | `service` |
| graph-service-principal-owners | Graph | GET /servicePrincipals/{id}/owners, one call per service principal | Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | `apps` |
| graph-service-principals | Graph | GET /servicePrincipals | Application.Read.All (application) | `apps` |
| graph-site-app-grants | Graph | GET /sites/{id}/permissions, one call per site | Sites.FullControl.All (application): a NEW grant on the Microsoft Graph resource (the spo-site-* collectors hold Sites.FullControl.All on the SharePoint resource, a different grant); the only permission Learn lists for reading site permissions; it is full control of ALL sites, even though this feed only reads | none yet |
| graph-subscriptions | Graph | GET /directory/subscriptions | Organization.Read.All or Directory.Read.All (application) | `licences` |
| graph-team-channel-members | Graph | GET /teams/{id}/channels/{id}/members, one call per channel | ChannelMember.Read.All (application) | none yet |
| graph-team-channels | Graph | GET /teams/{id}/allChannels, one call per team | Channel.ReadBasic.All (application) | none yet |
| graph-team-settings | Graph | GET /teams/{id}, one call per team | TeamSettings.Read.All (application) | none yet |
| graph-teams | Graph | GET /teams?$select=id,displayName,description,visibility | Team.ReadBasic.All (application) | `groups` |
| graph-user-auth-methods | Graph | GET /users/{id}/authentication/methods, one call per user | UserAuthenticationMethod.Read.All (application) | `identity` |
| graph-user-employment-dates | Graph | GET /users with employeeHireDate and employeeLeaveDateTime | User.Read.All and User-LifeCycleInfo.Read.All (application) | none yet |
| graph-user-licenses | Graph | GET /users (property assignedLicenses and licenseAssignmentStates) | User.Read.All (application) | `copilot`, `identity`, `licences`, `rooms` |
| graph-user-signin-activity | Graph | GET /users (property signInActivity) | User.Read.All and AuditLog.Read.All (application); the tenant needs Microsoft Entra ID P1 or P2 | `identity`, `licences` |
| graph-users | Graph | GET /users | User.Read.All (application) | `apps`, `copilot`, `groups`, `identity`, `licences`, `mailboxes`, `powerbi`, `retention`, `rooms`, `sites` |
| powerbi-capacities | Power BI admin | GET /admin/capacities | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | `powerbi` |
| powerbi-published-to-web | Power BI admin | GET /admin/widelySharedArtifacts/publishedToWeb | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | `powerbi` |
| powerbi-scan | Power BI admin | GET /admin/workspaces/modified, then POST /admin/workspaces/getInfo (a read-only request), scanStatus and scanResult | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs and the detailed metadata (tenant settings) | `powerbi` |
| powerbi-shared-to-org | Power BI admin | GET /admin/widelySharedArtifacts/linksSharedToWholeOrganization | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | `powerbi` |
| powerbi-workspaces | Power BI admin | GET /admin/groups | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | none yet |
| spo-site-access | SharePoint | GET /_api/web/roleassignments and the members of each SharePoint group, per site | SharePoint resource: Sites.FullControl.All (application) | `sites` |
| spo-site-admin | SharePoint | GET /_api/SPO.Tenant/sites('{site id}'), per site | SharePoint resource: Sites.FullControl.All (application) | `sites` |
| spo-site-owners | SharePoint | GET /_api/web/siteusers (administrators) and /_api/web/AssociatedOwnerGroup/users, per site | SharePoint resource: Sites.FullControl.All (application) | `sites` |
| spo-site-preservation-hold | SharePoint | GET /_api/web/lists/getbytitle('Preservation Hold Library') and its items, per site | SharePoint resource: Sites.FullControl.All (application) | `retention` |
| spo-site-propertybag | SharePoint | GET /_api/web/AllProperties, per site | SharePoint resource: Sites.FullControl.All (application) | `retention`, `sites` |
| spo-site-web | SharePoint | GET /_api/web, per site | SharePoint resource: Sites.FullControl.All (application) | `groups`, `sites` |
| spo-sites | Graph | GET /sites/getAllSites | Sites.Read.All (application) | `retention`, `sites` |

"Pack that reads it" is the pack whose reports use a table of the feed. "none yet" means the data is collected and can be exported, but no shipped report reads it. A feed that visits one item per row of another feed needs that other feed too; the next section counts that in.

Licence prerequisites, from the headers: `graph-app-credential-signin-activity`, `graph-app-signin-activity`, `graph-app-token-issues` and `graph-user-signin-activity` need Microsoft Entra ID P1 or P2 in the tenant. `spo-site-admin` needs SharePoint Advanced Management for one value; without it the value is empty.

## Broad grants

Two grants are wider than what the code does with them. Both are named so that nobody finds them by surprise.

- `Sites.FullControl.All` on the SharePoint resource, for the six `spo-site-*` feeds. The code only sends GET to `/_api/`, and the HTTP module refuses any other method. The permission itself would allow writes if the certificate were misused. Microsoft asks for this permission, or `Sites.Selected` with a grant per site, for app-only SharePoint REST with a certificate. Whether `Sites.Selected` with read access is enough has not been checked on a tenant.
- `Sites.FullControl.All` on the Microsoft Graph resource, for `graph-site-app-grants` only. It is a separate grant from the one above. It is the only permission Microsoft lists for reading the permissions of a site. The feed is optional and off by default. Do not grant it unless you switch that feed on.

Three more are worth a look:

- `Exchange.ManageAsApp` carries no mailbox rights by itself. What the app can do in Exchange is set by the Exchange role you give it. The headers ask for a view-only role. That role is assigned in your tenant, not in this repository, so check it there.
- `Calendars.ReadBasic.All` (`graph-room-schedule`) gives free and busy times of events in every mailbox, without subject, body or attendees. The collector asks only about room mailboxes. You can hold the app to the rooms with an Exchange application access policy.
- `UserAuthenticationMethod.Read.All` (`graph-user-auth-methods`) reads authentication method data. Only the method type and the creation date are kept. Phone numbers, e-mail addresses and method ids are in the answer and are dropped before anything is stored.

## What it never does

Everything below was checked in the code and is held by `tests\Test-SecurityClaims.ps1` and `tests\Test-Http.ps1`.

- **Every call to Microsoft 365 is a read.** The HTTP module (`Invoke-MggApi`) refuses any method other than GET before it asks for a token, unless the caller marks the call as a read that has to be a POST. Even then it refuses PATCH, PUT and DELETE. No write permission is asked for by any collector.
- **Exchange: only `Get-*` cmdlets.** There is no `Set-`, `New-`, `Remove-` or `Add-` call on Exchange, Graph, Entra or SharePoint in `src\` or `collectors\`. The `Set-Mgg*`, `Add-Mgg*` and `Remove-Mgg*` functions work on the local SQLite file only.
- **No mail items and no message bodies.** No collector calls a mailbox messages, mail folder items or attachments endpoint. The Exchange feeds read mailbox settings, sizes, last-use times and permissions. For folders they read the folder list and who has access, not the items in them. `graph-service-messages` reads Microsoft Message Center announcements; those are not mail.
- **No OneDrive file events.** The OneDrive feed (`graph-report-onedrive-usage-account`) reads Microsoft's usage report, one row per account. No collector reads files, file names or file activity.
- **It does not report the person who performed an action.** The audit feeds (`graph-app-audit-entries`, `graph-directory-audit-licences`) read the audit entries from Graph. The part of the entry that names the person is dropped before anything is stored. Only the kind of actor is kept (person, application, none) and, for an application, which one. `graph-app-token-issues` reads sign-ins of applications, not of people. Owners of objects (owners of an app, a group or a site) are read and kept; actors of events are not.
- **Last sign-in.** `graph-user-signin-activity` keeps the last sign-in times that Graph shows on the user object. That is a date on the user, not a log of events.

### Calls that are not GET

These are all of them. Each is a POST that asks for data. None changes anything in the tenant.

| Where | Call | What it does |
|---|---|---|
| `collectors\graph-room-schedule.ps1` | POST `/users/{viewer}/calendar/getSchedule` | Asks for the free and busy string of a list of rooms for a time range. Graph offers this read only as a POST. Marked `-ReadPost`. |
| `collectors\powerbi-scan.ps1` | POST `/admin/workspaces/getInfo` | Asks the Power BI service to prepare read-only metadata for a list of workspaces. Two GET calls then read the status and the result. Marked `-ReadPost`. |
| `src\lib\Mgg.Http.psm1` | POST to `login.microsoftonline.com/<tenant>/oauth2/v2.0/token` | Asks for a sign-in token with a certificate assertion. It is the only POST written in `src\` that is not an API call. |

POST used to ask, not to change. There is no Graph `$batch` and no report POST.

### The one thing that can send

- The optional notification sender (`src\lib\Mgg.Deliver.psm1`) can send e-mail. It makes one call: POST `/users/{mailbox}/sendMail` on the `mail` connector. The HTTP module accepts that single address pattern for the call and nothing else. This is a real write, in the sense that a mail is sent. It is off until you set `notify.delivery`. No collector, tool or definition reaches it.
- It needs `Mail.Send` as an application permission, on its own app registration. That permission lets an app send as any mailbox unless the tenant limits it. If you turn the sender on, limit the app to one mailbox. [notifications.md](notifications.md) shows how. The sender cannot read mail.
- If you do not want any sending, leave `notify.delivery` unset and do not grant `Mail.Send`. The engine then has no write path to your tenant.

### Calls that do not go to Microsoft 365

- The local console (`src\Start-MggConsole.ps1`) answers GET and POST on the loopback address of the host. Its POST routes change the engine's own configuration and local files, and each needs the console's token.
- `tools\Import-MggDashboards.ps1` creates a folder and uploads dashboards by POST to your Grafana server. It is an operator tool, not part of a collection run.
- `tools\Restore-Dependencies.ps1` downloads the pinned SQLite packages from `api.nuget.org` with GET.

## Smallest set per pack

A pack needs the permissions of the feeds that its reports read, plus the feeds those feeds visit. The set below counts both. Where the header allows `Directory.Read.All` as an alternative, the narrower permission is named here.

Two things hold for every pack. `User.Read.All` is on every list that includes `graph-users`, which most packs do. The `home` and `engine` packs read what the other packs and the engine itself have stored; they need no tenant permission of their own.

| Pack | Permissions (Graph, application, unless stated) | Other things it needs |
|---|---|---|
| licences | `User.Read.All`, `LicenseAssignment.Read.All`, `Organization.Read.All`, `Group.Read.All`, `Reports.Read.All`, `AuditLog.Read.All` (last sign-in) | Exchange: `Exchange.ManageAsApp` and a view-only role (mailbox size and use). Microsoft Entra ID P1 or P2 for the sign-in date. |
| apps | `Application.Read.All`, `AuditLog.Read.All`, `Directory.Read.All` (the consent grants list), `Group.Read.All` and `GroupMember.Read.All`, `RoleManagement.Read.Directory`, `User.Read.All` | Entra ID P1 or P2 for the app sign-in report. |
| mailboxes | `User.Read.All`, `Reports.Read.All` | Exchange: `Exchange.ManageAsApp` and a view-only role. |
| identity | `User.Read.All`, `LicenseAssignment.Read.All`, `Group.Read.All` and `GroupMember.Read.All`, `RoleManagement.Read.Directory`, `Reports.Read.All`, `AuditLog.Read.All`, `UserAuthenticationMethod.Read.All` | Exchange: `Exchange.ManageAsApp` and a view-only role. Entra ID P1 or P2 for the sign-in date. |
| groups | `Group.Read.All` and `GroupMember.Read.All`, `User.Read.All`, `Team.ReadBasic.All`, `RoleManagement.Read.Directory`, `Sites.Read.All` | SharePoint resource: `Sites.FullControl.All` (for `spo-site-web`). |
| sites | `Sites.Read.All`, `Group.Read.All` and `GroupMember.Read.All`, `User.Read.All`, `Reports.Read.All` | SharePoint resource: `Sites.FullControl.All` (six `spo-site-*` feeds, of which the pack reads five). |
| retention | `Sites.Read.All`, `User.Read.All`, `Reports.Read.All` | SharePoint resource: `Sites.FullControl.All` (`spo-site-propertybag` and `spo-site-preservation-hold`). |
| rooms | `Place.Read.All`, `Calendars.ReadBasic.All`, `User.Read.All`, `LicenseAssignment.Read.All` | Exchange: `Exchange.ManageAsApp` and a view-only role. The room schedule feed lists its rooms from the Exchange mailbox feed. |
| copilot | `User.Read.All`, `LicenseAssignment.Read.All`, `Reports.Read.All` | None. |
| service | `ServiceHealth.Read.All`, `ServiceMessage.Read.All` | None. |
| powerbi | `User.Read.All` | Power BI: `Tenant.Read.All`, or a service principal allowed to use the read-only admin APIs (a tenant setting, given through a security group). |

Notes on the table:

- A permission in the list may be replaced by a wider one the header names, for example `Directory.Read.All` for `LicenseAssignment.Read.All`. The wider one is not needed.
- A pack that does not read a feed does not need its permission. The set-up in the console switches off every feed that no chosen pack reads. See [console.md](console.md).
- The sets were worked out from the headers and the `keys:` line of each feed that visits another feed's rows. If you add feeds by hand, work it out again from the headers.

## Not confirmed

- Rows marked "verify" above: the Exchange role that lets four cmdlets run, and whether `Calendars.ReadBasic.All` reaches other rooms through one room. The headers say these were not seen on a tenant.
- Many feeds are marked as tested only offline in [status.md](status.md). For those, the permission is the one the Microsoft documentation lists for the endpoint when the header was written. It has not been tried against a tenant.
- Whether the Exchange `Get-*` cmdlets stay read-only is decided by the role you give the app. The engine checks its own Exchange collectors for non-`Get` commands, but its own comment calls that a guard against mistakes, not against someone who edits a collector. Run only collector files you have read.

