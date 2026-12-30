# What every feed collects, and why

This page is written by `tools\New-MggFeedCatalogue.ps1` from the header of each collector, the packs' `landing-tables.txt` and [status.md](status.md). Do not edit it by hand: change the header and run the tool again. `tests\Test-FeedCatalogue.ps1` fails when the page is out of date.

There are 75 feeds. Every feed only reads: Microsoft Graph and SharePoint calls are GET (one named read-only POST for room free/busy), Exchange calls are `Get-*` cmdlets. The collector page of a feed, where there is one, is linked from its name; the shared behaviour is in [collectors/README.md](collectors/README.md).

## What to grant: every permission in one table

The permission text is the one in the collector header, word for word. Several feeds can share one text. Grant only what the feeds you switch on need: the set-up of the console switches off a feed that no chosen report pack reads.

| Permission (as declared) | Feeds that need it |
|---|---|
| Exchange.ManageAsApp (application) and a view-only Exchange role for the app | `exo-calendar-processing`, `exo-mailbox-folder-permissions`, `exo-mailbox-permissions`, `exo-mailbox-statistics`, `exo-mailboxes`, `exo-recipient-permissions` |
| Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ApplicationAccessPolicy run: View-Only Configuration is the first to try) | `exo-application-access-policies` |
| Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ManagementRoleAssignment and Get-ManagementScope run: View-Only Configuration is the first to try) | `exo-app-role-assignments` |
| Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ServicePrincipal run: View-Only Configuration is the first to try) | `exo-service-principals` |
| Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients) | `exo-distribution-groups`, `exo-dynamic-distribution-group-members`, `exo-dynamic-distribution-groups`, `exo-mail-contacts` |
| Microsoft Graph Application.Read.All (application) | `graph-app-federated-credentials`, `graph-app-role-assigned-to`, `graph-app-role-assignments`, `graph-applications`, `graph-service-principals` |
| Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | `graph-application-owners`, `graph-service-principal-owners` |
| Microsoft Graph AuditLog.Read.All (application) | `graph-app-audit-entries` |
| Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | `graph-app-credential-signin-activity`, `graph-app-signin-activity`, `graph-app-token-issues` |
| Microsoft Graph AuditLog.Read.All and Group.Read.All (application) | `graph-directory-audit-licences` |
| Microsoft Graph Calendars.ReadBasic.All (application) | `graph-room-schedule` |
| Microsoft Graph Channel.ReadBasic.All (application) | `graph-team-channels` |
| Microsoft Graph ChannelMember.Read.All (application) | `graph-team-channel-members` |
| Microsoft Graph ConsentRequest.Read.All (application) | `graph-app-consent-requests` |
| Microsoft Graph CrossTenantInformation.ReadBasic.All (application) | `graph-publisher-tenants` |
| Microsoft Graph Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed) | `graph-oauth2-grants` |
| Microsoft Graph Group.Read.All (application) | `graph-assigned-group-sizes` |
| Microsoft Graph Group.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | `graph-group-owners` |
| Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application) | `graph-groups` |
| Microsoft Graph Group.Read.All and User.Read.All (application) | `graph-licensing-groups` |
| Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application) | `graph-licenses` |
| Microsoft Graph Organization.Read.All or Directory.Read.All (application) | `graph-subscriptions` |
| Microsoft Graph Place.Read.All (application) | `graph-places` |
| Microsoft Graph Policy.Read.All (application) | `graph-app-governance-settings` |
| Microsoft Graph Policy.Read.All and Application.Read.All (application) | `graph-app-management-policies` |
| Microsoft Graph Reports.Read.All (application) | `graph-report-active-users`, `graph-report-copilot-usage-user-detail`, `graph-report-copilot-user-count-summary`, `graph-report-copilot-user-count-trend`, `graph-report-m365-app-user-detail`, `graph-report-mailbox-usage`, `graph-report-onedrive-usage-account`, `graph-report-sharepoint-activity-user`, `graph-report-sharepoint-site-usage`, `graph-report-teams-team-activity`, `graph-report-teams-user-activity` |
| Microsoft Graph RoleManagement.Read.Directory (application) | `graph-directory-role-assignments` |
| Microsoft Graph ServiceHealth.Read.All (application) | `graph-service-health`, `graph-service-issues` |
| Microsoft Graph ServiceMessage.Read.All (application) | `graph-service-messages` |
| Microsoft Graph Sites.FullControl.All (application): a NEW grant on the Microsoft Graph resource (the spo-site-* collectors hold Sites.FullControl.All on the SharePoint resource, a different grant); the only permission Learn lists for reading site permissions; it is full control of ALL sites, even though this feed only reads | `graph-site-app-grants` |
| Microsoft Graph Sites.Read.All (application) | `spo-sites` |
| Microsoft Graph Team.ReadBasic.All (application) | `graph-teams` |
| Microsoft Graph TeamSettings.Read.All (application) | `graph-team-settings` |
| Microsoft Graph User.Read.All (application) | `graph-user-licenses`, `graph-users` |
| Microsoft Graph User.Read.All and AuditLog.Read.All (application); the tenant needs Microsoft Entra ID P1 or P2 | `graph-user-signin-activity` |
| Microsoft Graph User.Read.All and User-LifeCycleInfo.Read.All (application) | `graph-user-employment-dates` |
| Microsoft Graph UserAuthenticationMethod.Read.All (application) | `graph-user-auth-methods` |
| Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group) | `powerbi-capacities`, `powerbi-published-to-web`, `powerbi-shared-to-org` |
| Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | `powerbi-workspaces` |
| Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs and the detailed metadata (tenant settings, through a security group) | `powerbi-scan` |
| SharePoint Sites.FullControl.All (application) | `spo-site-access`, `spo-site-admin`, `spo-site-owners`, `spo-site-preservation-hold`, `spo-site-propertybag`, `spo-site-web` |

## How to read an entry

- **Why** says what question the data answers.
- **Shape**: a sweep reads a whole list and replaces the table at the next complete load; a visit makes one call per item of a list another feed landed; a delta reads everything once and then only what changed.
- **Completeness** is the kind the header declares: a list is what exists and is read whole or not at all, a loop is one more read per item, rolling is a delta that grows. **Shrink limit** is what the runner does with a list that comes back much shorter than the last complete load: it holds the load (see [completeness.md](completeness.md)).
- **Default**: every feed is on when it is registered, except a feed whose description starts "OPTIONAL, OFF BY DEFAULT": that one does nothing until `enabled` is set in the config. The set-up of the console leaves on only the feeds that a chosen pack reads.
- **Read by** lists the report packs whose `landing-tables.txt` names a table of the feed and whose queries (`*.sql` of the pack) read it. "No shipped report reads it yet" means the data is collected and can be exported, but no pack uses it.
- **Status** is the one of [status.md](status.md): "Ran on a tenant" means at least one read-only run on a Microsoft 365 tenant; "Tested offline only" means recorded or faked answers only.

## The feeds

### `exo-app-role-assignments`

- **Why:** Which applications hold which Exchange role and over which management scope, so an application's reach into mailboxes can be explained; no shipped report reads it yet.
- **Collects:** Exchange role assignments whose assignee is a service principal (application RBAC): role, assignee, the custom resource scope name or the fact that there is none; and the management scopes with their filters. Two lists as delivered, nothing computed.
- **From:** Exchange Online Get-ManagementRoleAssignment (assignee a service principal) and Get-ManagementScope
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ManagementRoleAssignment and Get-ManagementScope run: View-Only Configuration is the first to try)
- **Saves:** `Exo_AppRoleAssignment`, `Exo_ManagementScope`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `exo-application-access-policies`

- **Why:** Which applications are limited to which mailbox group by an Exchange application access policy, the older way of scoping an application; no shipped report reads it yet.
- **Collects:** Exchange application access policies as delivered: application id, the scope group, access right (RestrictAccess or DenyAccess), description. One row per policy. Raw: nothing is computed. Learn says RBAC for Applications replaces these policies.
- **From:** Exchange Online Get-ApplicationAccessPolicy
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ApplicationAccessPolicy run: View-Only Configuration is the first to try)
- **Saves:** `Exo_ApplicationAccessPolicy`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `exo-calendar-processing`

- **Why:** How each room and equipment mailbox handles booking requests (automatic or by delegate), so a room report can say who decides on bookings.
- **Collects:** Booking settings of a room or equipment mailbox, one row per mailbox. Item key = user principal name.
- **From:** Exchange Online cmdlet Get-CalendarProcessing, one call per room or equipment mailbox
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_CalendarProcessing`, `Exo_CalendarProcessingVisit`
- **Shape and cadence:** visit, weekly; the items are the UserPrincipalName values of `Exo_Mailbox_Current` (feed `exo-mailboxes`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `rooms`
- **Status:** tested offline only

### `exo-distribution-groups`

- **Why:** Which distribution and mail-enabled security groups exist, who manages them and who may send to them.
- **Collects:** Distribution groups and mail-enabled security groups, one row per group, raw: owners (ManagedBy), who may send to the group, moderation, join and depart rules. One call for the whole tenant.
- **From:** Exchange Online cmdlet Get-DistributionGroup, one call for the whole tenant
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
- **Saves:** `Exo_DistributionGroup`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `exo-dynamic-distribution-group-members`

- **Why:** Who falls inside the filter of each dynamic distribution group today.
- **Collects:** Current members of each dynamic distribution group (the calculated list Exchange stores on the group), one row per member, and one visit row per group with the member count. Item key = group Guid.
- **From:** Exchange Online cmdlet Get-DynamicDistributionGroupMember, one call per group
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
- **Saves:** `Exo_DynamicDistributionGroupMember`, `Exo_DynamicDistributionGroupMemberVisit`
- **Shape and cadence:** visit, weekly; the items are the Guid values of `Exo_DynamicDistributionGroup_Current` (feed `exo-dynamic-distribution-groups`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `exo-dynamic-distribution-groups`

- **Why:** Which dynamic distribution groups exist and the filter that decides who is in each.
- **Collects:** Dynamic distribution groups, one row per group, raw: the recipient filter and container that define the membership, owners, who may send to the group. One call for the whole tenant.
- **From:** Exchange Online cmdlet Get-DynamicDistributionGroup, one call for the whole tenant
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
- **Saves:** `Exo_DynamicDistributionGroup`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `exo-mail-contacts`

- **Why:** Which contacts and mail users with an external address exist in the directory.
- **Collects:** Mail contacts and mail users of the tenant (objects with an external e-mail address), one row per object, raw. RecipientTypeDetails tells MailContact from MailUser.
- **From:** Exchange Online cmdlets Get-MailContact and Get-MailUser, one call each for the whole tenant
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
- **Saves:** `Exo_MailContact`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`exo-mailbox-folder-permissions`](collectors/exo-mailbox-folder-permissions.md)

- **Why:** Who has access to which folder of a mailbox, so shared access to mail folders can be reviewed.
- **Collects:** Folder permissions of every folder of a mailbox, one row per folder and user. Item key = user principal name. Setting folderTypes (list, for example Calendar, Inbox) limits the folders.
- **From:** Exchange Online cmdlets Get-EXOMailboxFolderStatistics and Get-EXOMailboxFolderPermission, per mailbox and folder
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_FolderPermission`, `Exo_FolderPermissionVisit`
- **Shape and cadence:** visit, weekly; the items are the UserPrincipalName values of `Exo_Mailbox_Current` (feed `exo-mailboxes`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `mailboxes`, `rooms`
- **Status:** ran on a tenant

### `exo-mailbox-permissions`

- **Why:** Who has Full Access and other rights on shared, room and equipment mailboxes, so each one can be checked for a responsible person.
- **Collects:** Full Access and other mailbox permissions of shared, room, equipment and scheduling mailboxes, one row per entry, inherited and SELF entries included. Item key = user principal name.
- **From:** Exchange Online cmdlet Get-EXOMailboxPermission, one call per mailbox
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_MailboxPermission`, `Exo_MailboxPermissionVisit`
- **Shape and cadence:** visit, weekly; the items are the UserPrincipalName values of `Exo_Mailbox_Current` (feed `exo-mailboxes`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `mailboxes`, `rooms`
- **Status:** tested offline only

### `exo-mailbox-statistics`

- **Why:** How large each mailbox and its archive is and when it was last used, so storage and unused mailboxes can be judged.
- **Collects:** Size, item counts and last logon of a mailbox and of its archive, one row per statistics object. Item key = user principal name. Setting archive = false skips the archive call.
- **From:** Exchange Online cmdlet Get-EXOMailboxStatistics, one call per mailbox and one for its archive
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_MailboxStatistics`, `Exo_MailboxStatisticsVisit`
- **Shape and cadence:** visit, weekly; the items are the UserPrincipalName values of `Exo_Mailbox_Current` (feed `exo-mailboxes`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`, `mailboxes`
- **Status:** tested offline only

### [`exo-mailboxes`](collectors/exo-mailboxes.md)

- **Why:** Which mailboxes exist, of which type and with which basic settings; it is also the list the other Exchange feeds visit.
- **Collects:** Every mailbox of the tenant (user, shared, room, equipment), one row per mailbox, with the properties a governance report starts from. Setting properties (list) replaces the property list. GrantSendOnBehalfTo is Send on Behalf.
- **From:** Exchange Online cmdlet Get-EXOMailbox, one call for the whole tenant
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_Mailbox`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 90 percent of the previous rows, if that had at least 30 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`, `mailboxes`, `rooms`
- **Status:** ran on a tenant

### [`exo-recipient-permissions`](collectors/exo-recipient-permissions.md)

- **Why:** Who may send as another recipient (Send As), so delegated sending can be reviewed.
- **Collects:** Send As permission on every recipient of the tenant, one row per entry. One call for the whole tenant.
- **From:** Exchange Online cmdlet Get-EXORecipientPermission, one call for the whole tenant
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app
- **Saves:** `Exo_RecipientPermission`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `mailboxes`, `rooms`
- **Status:** ran on a tenant

### `exo-service-principals`

- **Why:** Which service principals Exchange itself knows, so an Exchange role assignment can be matched to its Entra application; no shipped report reads it yet.
- **Collects:** The service principal references of Exchange Online (the pointers that role assignments use), as delivered: identity, display name, application id and the object id they point to. One row per reference. Raw.
- **From:** Exchange Online Get-ServicePrincipal
- **Permission:** Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ServicePrincipal run: View-Only Configuration is the first to try)
- **Saves:** `Exo_ServicePrincipal`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-app-audit-entries`](collectors/graph-app-audit-entries.md)

- **Why:** What was changed on which application (credentials, owners, consent, role members) and by what kind of actor, never which person; read by the apps report (App_AuditChange, the kind of actor only).
- **Collects:** OPTIONAL. What was done to which application, and by what kind of actor (person, application or none; for an application, which one; never which person): the directory audit entries of the categories ApplicationManagement and RoleManagement (the latter only when a target is an application or service principal), one row per entry and target, with the modified properties (old and new value, truncated, secret-looking properties not stored) in a child table. Complete UTC days only, kept in the feed state; a day read again is replaced. It never lands the identity of a person who acted (no id, name, sign-in name, IP address, browser or location); a person is only the kind person.
- **From:** Microsoft Graph GET /auditLogs/directoryAudits, categories ApplicationManagement and RoleManagement, one complete UTC day at a time
- **Permission:** Microsoft Graph AuditLog.Read.All (application)
- **Saves:** `Entra_AppAuditEntry`, `Entra_AppAuditProperty`, `Entra_AppAuditRead`
- **Shape and cadence:** delta, daily
- **Completeness:** rolling (a delta that grows)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** tested offline only

### `graph-app-consent-requests`

- **Why:** Which applications people have asked an administrator to approve and how long the request has been waiting, without who asked or who reviewed; no shipped report reads it yet.
- **Collects:** Admin consent requests of the tenant (identity governance, admin consent workflow): which applications people are waiting for and for how long. One row per app consent request (application, pending scopes, count of user requests) and one row per user request under it (id, status, created and completed times, approval stage count, stage status, review result and time). WHO asked and WHO reviewed is not collected, nor is any free text people wrote.
- **From:** Microsoft Graph GET /identityGovernance/appConsent/appConsentRequests and, per request, its userConsentRequests
- **Permission:** Microsoft Graph ConsentRequest.Read.All (application)
- **Saves:** `Entra_AppConsentRequest`, `Entra_AppConsentUserRequest`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-app-credential-signin-activity`

- **Why:** When each secret or certificate of an application was last used to sign in, to tell a credential in use from one left behind; no shipped report reads it yet.
- **Collects:** BETA ENDPOINT (graph.microsoft.com/beta/reports/appCredentialSignInActivities; Microsoft says beta APIs are subject to change and not supported in production). The last sign-in of each application credential (secret or certificate): one row per credential as the report delivers it, with key id, key type and usage, origin (application or service principal), expiry and the application and service principal ids. Optional.
- **From:** Microsoft Graph beta GET /reports/appCredentialSignInActivities
- **Permission:** Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
- **Saves:** `Entra_AppCredentialSignInActivity`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-app-federated-credentials`](collectors/graph-app-federated-credentials.md)

- **Why:** Whom the tenant trusts to sign in as an application without a secret (issuer and subject of each federated credential); no shipped report reads it yet.
- **Collects:** OPTIONAL. The federated identity credentials of the applications: whom the tenant trusts to sign in as the application without a secret (issuer, subject, audiences, name, description). One row per credential, issuer and subject as given. Read with one paged list of the applications that have any, with the credentials expanded: about one request per 999 applications that have a credential, not one per application.
- **From:** Microsoft Graph GET /applications filtered to those with federated identity credentials, credentials expanded
- **Permission:** Microsoft Graph Application.Read.All (application)
- **Saves:** `Entra_AppFederatedCredential`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-app-governance-settings`](collectors/graph-app-governance-settings.md)

- **Why:** What the tenant allows around applications: who may register or consent, the consent workflow and the default credential lifetime limits; no shipped report reads it yet.
- **Collects:** OPTIONAL. The tenant settings that govern applications, from three single calls: the authorization policy (may users register applications, may users consent and under which permission grant policies), the admin consent request policy (is the workflow on, who reviews: kinds and ids only) and the default (tenant) application management policy (limits on secret and certificate lifetime, blocking of password credentials, enforcement dates). One row per setting in Entra_AppGovSetting and the raw object as JSON text in Entra_AppGovObject, so nothing Microsoft adds is lost.
- **From:** Microsoft Graph GET /policies/authorizationPolicy, /policies/adminConsentRequestPolicy and /policies/defaultAppManagementPolicy
- **Permission:** Microsoft Graph Policy.Read.All (application)
- **Saves:** `Entra_AppGovSetting`, `Entra_AppGovObject`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-app-management-policies`](collectors/graph-app-management-policies.md)

- **Why:** Which custom application management policies (credential lifetime limits) exist and which applications and service principals they are assigned to; no shipped report reads it yet.
- **Collects:** OPTIONAL. The custom application management policies (limits on secret and certificate lifetime, blocking of password credentials, enforcement dates) and the applications and service principals each one is assigned to, which are the objects the tenant default policy does not govern the same way. One row per setting, the raw policy as JSON text, one row per assignment. Separate from graph-app-governance-settings because listing the assignments needs Application.Read.All in addition to Policy.Read.All.
- **From:** Microsoft Graph GET /policies/appManagementPolicies and, per policy, its appliesTo list
- **Permission:** Microsoft Graph Policy.Read.All and Application.Read.All (application)
- **Saves:** `Entra_AppMgmtPolicySetting`, `Entra_AppMgmtPolicyObject`, `Entra_AppMgmtPolicyAssignment`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-app-role-assigned-to`

- **Why:** Which users, groups and applications are assigned to each enterprise application, the other direction of the app role assignments feed; no shipped report reads it yet.
- **Collects:** Who is assigned to each enterprise application (service principal as the RESOURCE): users, groups and, when asked for, client service principals, one row per assignment, one call per service principal. The other direction of graph-app-role-assignments. Item key = service principal object id.
- **From:** Microsoft Graph GET /servicePrincipals/{id}/appRoleAssignedTo, one call per service principal
- **Permission:** Microsoft Graph Application.Read.All (application)
- **Saves:** `Entra_AppRoleAssignedTo`, `Entra_AppRoleAssignedToVisit`
- **Shape and cadence:** visit, weekly; the items are the Id values of `Entra_ServicePrincipal_Current` (feed `graph-service-principals`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-app-role-assignments`](collectors/graph-app-role-assignments.md)

- **Why:** Which application permissions each service principal has been granted on other services, so broad application access can be found.
- **Collects:** Application permissions granted to each service principal (app roles it holds on resource APIs such as Microsoft Graph): one row per grant, one call per service principal. Item key = service principal object id.
- **From:** Microsoft Graph GET /servicePrincipals/{id}/appRoleAssignments, one call per service principal
- **Permission:** Microsoft Graph Application.Read.All (application)
- **Saves:** `Entra_AppRoleAssignment`, `Entra_AppRoleAssignmentVisit`
- **Shape and cadence:** visit, weekly; the items are the Id values of `Entra_ServicePrincipal_Current` (feed `graph-service-principals`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### [`graph-app-signin-activity`](collectors/graph-app-signin-activity.md)

- **Why:** When each application last signed in, shown beside the application as a fact.
- **Collects:** BETA ENDPOINT (graph.microsoft.com/beta/reports/servicePrincipalSignInActivities, not supported by Microsoft for production). The last sign-in of each application, per kind of sign-in. One row per application (appId). Optional: the apps report works without it.
- **From:** Microsoft Graph beta GET /reports/servicePrincipalSignInActivities
- **Permission:** Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
- **Saves:** `Entra_AppSignInActivity`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### [`graph-app-token-issues`](collectors/graph-app-token-issues.md)

- **Why:** How many tokens each application got per day, from which credential type and with what Conditional Access result, without any user, address or place; no shipped report reads it yet.
- **Collects:** OPTIONAL, BETA ENDPOINT (graph.microsoft.com/beta/auditLogs/signIns, service principal and managed identity sign-ins). Token issues of applications per complete UTC day, aggregated while reading (one row per day, application, service principal, resource, credential type, Conditional Access status and result, with a count and the first and last time); single events are not kept. No user, no IP address, no location. Window kept in the feed state; days are replaced when read again.
- **From:** Microsoft Graph beta GET /auditLogs/signIns, service principal and managed identity sign-ins, aggregated per complete UTC day
- **Permission:** Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
- **Saves:** `Entra_AppTokenIssueDay`, `Entra_AppTokenIssueRead`
- **Shape and cadence:** delta, daily
- **Completeness:** rolling (a delta that grows)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-application-owners`](collectors/graph-application-owners.md)

- **Why:** Who owns each app registration, so a finding about an app can be sent to someone.
- **Collects:** Owners of every application, one row per owner, one call per application. Item key = application object id. A user owner comes back as an id only unless the app may read users.
- **From:** Microsoft Graph GET /applications/{id}/owners, one call per application
- **Permission:** Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
- **Saves:** `Entra_ApplicationOwner`, `Entra_ApplicationOwnerVisit`
- **Shape and cadence:** visit, weekly; the items are the Id values of `Entra_Application_Current` (feed `graph-applications`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### [`graph-applications`](collectors/graph-applications.md)

- **Why:** Which app registrations exist, when their secrets and certificates end, and which permissions they ask for, so expiring credentials and broad permissions can be found.
- **Collects:** Every app registration of the tenant: one row per application, and one row per password credential, key credential (certificate), requested permission and redirect URI. No secret value is ever read or stored.
- **From:** Microsoft Graph GET /applications
- **Permission:** Microsoft Graph Application.Read.All (application)
- **Saves:** `Entra_Application`, `Entra_ApplicationPassword`, `Entra_ApplicationKey`, `Entra_ApplicationPermission`, `Entra_ApplicationRedirectUri`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### `graph-assigned-group-sizes`

- **Why:** How many members each group has, and whether it is dynamic, for the groups an enterprise application is assigned to; no shipped report reads it yet.
- **Collects:** Size and kind of every group that an enterprise application is assigned to (from graph-app-role-assigned-to): transitive member count and whether the group is dynamic. One row per distinct group, two calls per group. Item key = group object id.
- **From:** Microsoft Graph GET /groups/{id} and /groups/{id}/transitiveMembers/$count, one group at a time
- **Permission:** Microsoft Graph Group.Read.All (application)
- **Saves:** `Entra_AssignedGroup`, `Entra_AssignedGroupVisit`
- **Shape and cadence:** visit, weekly; the items are the PrincipalId values of `Entra_AppRoleAssignedTo_Current` (feed `graph-app-role-assigned-to`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-directory-audit-licences`

- **Why:** How many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps; no shipped report reads it yet.
- **Collects:** Directory audit entries that move licences: a licence changed on a user (Change user license), a licence changed on a group (Set group license), and a member added to or removed from a group that assigns licences. Kept by a list, everything else is dropped and counted. Movement and trend figures only: it never lands which person made a change. The service keeps 30 days; the first run, or a gap longer than that, is said in the run log and in the landing.
- **From:** Microsoft Graph GET /auditLogs/directoryAudits, filtered to licence changes and licensing-group membership changes (first run reads the groups that assign licences)
- **Permission:** Microsoft Graph AuditLog.Read.All and Group.Read.All (application)
- **Saves:** `Entra_LicenceAudit`, `Entra_LicenceAuditTarget`, `Entra_LicenceAuditProperty`, `Entra_LicenceAuditRun`, `Entra_LicenceAuditDropped`
- **Shape and cadence:** delta, daily
- **Completeness:** rolling (a delta that grows)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-directory-role-assignments`](collectors/graph-directory-role-assignments.md)

- **Why:** Who holds which Entra administrator role, so privileged access can be reviewed.
- **Collects:** Active Entra directory role assignments of every principal (users, groups, service principals; the column PrincipalType says which) and the role definitions. Eligible (PIM) assignments are not read.
- **From:** Microsoft Graph GET /roleManagement/directory/roleDefinitions and /roleManagement/directory/roleAssignments
- **Permission:** Microsoft Graph RoleManagement.Read.Directory (application)
- **Saves:** `Entra_DirectoryRoleAssignment`, `Entra_DirectoryRoleDefinition`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`, `groups`, `identity`
- **Status:** ran on a tenant

### [`graph-group-owners`](collectors/graph-group-owners.md)

- **Why:** Who owns each group, so a finding about a group can be sent to someone.
- **Collects:** Owners of every group, one row per owner, one call per group. Item key = group object id. The members (and nested groups) of a group are already landed by graph-groups; the owners are not part of its delta query.
- **From:** Microsoft Graph GET /groups/{id}/owners, one call per group
- **Permission:** Microsoft Graph Group.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
- **Saves:** `Entra_GroupOwner`, `Entra_GroupOwnerVisit`
- **Shape and cadence:** visit, weekly; the items are the id values of `Entra_Group_Current` (feed `graph-groups`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `groups`, `sites`
- **Status:** ran on a tenant

### [`graph-groups`](collectors/graph-groups.md)

- **Why:** Which groups exist and who is in them; the base of the group, site and identity reports.
- **Collects:** Every group of the tenant and its direct members, kept up to date with a delta query. Entra_Group has one row per group; Entra_GroupMember one row per group and member (ODataType tells a user from a nested group). The first run reads everything; later runs read only what changed.
- **From:** Microsoft Graph GET /groups/delta (first run all, later runs only changes)
- **Permission:** Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application)
- **Saves:** `Entra_Group`, `Entra_GroupMember`
- **Shape and cadence:** delta, daily
- **Completeness:** rolling (a delta that grows)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`, `groups`, `identity`, `sites`
- **Status:** ran on a tenant

### [`graph-licenses`](collectors/graph-licenses.md)

- **Why:** Which licences the tenant has bought and how many units are used.
- **Collects:** Every licence the tenant has bought, with units bought and used. A header-only collector: the uri line is the whole collection.
- **From:** Microsoft Graph, GET /subscribedSkus?$select=id,skuId,skuPartNumber,appliesTo,capabilityStatus,consumedUnits,prepaidUnits,servicePlans
- **Permission:** Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application)
- **Saves:** `Entra_License`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 80 percent of the previous rows, if that had at least 10 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `copilot`, `identity`, `licences`, `rooms`
- **Status:** ran on a tenant

### `graph-licensing-groups`

- **Why:** Which groups assign licences, which licences each assigns and who is in them, so group-based licensing can be checked.
- **Collects:** The groups you name as licensing groups, with the licences each assigns and its direct members. Which groups: the criteria in the setting `groups` (Graph filters and/or ids). Without criteria: every group that has a licence assigned.
- **From:** Microsoft Graph GET /groups (filtered, or the groups named in the setting) and GET /groups/{id}/members
- **Permission:** Microsoft Graph Group.Read.All and User.Read.All (application)
- **Saves:** `Entra_LicensingGroup`, `Entra_LicensingGroupLicense`, `Entra_LicensingGroupMember`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 90 percent of the previous rows, if that had at least 30 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `groups`, `licences`
- **Status:** tested offline only

### [`graph-oauth2-grants`](collectors/graph-oauth2-grants.md)

- **Why:** Which delegated permissions have been consented to for each application, by an administrator or by a user.
- **Collects:** Every delegated permission grant of the tenant (admin consent for all users, or consent by one user): client, resource, consent type, user and the space-separated scopes. A header-only collector.
- **From:** Microsoft Graph, GET /oauth2PermissionGrants?$select=id,clientId,consentType,principalId,resourceId,scope
- **Permission:** Microsoft Graph Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed)
- **Saves:** `Entra_OAuth2Grant`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### `graph-places`

- **Why:** Which rooms and room lists exist and which room is in which list, with capacity and booking type.
- **Collects:** Every room of the Places directory (capacity, building, floor, address, booking type, device names), every room list, and which room is in which list (one row per list and room, one call per list). Rooms only: equipment mailboxes are not places.
- **From:** Microsoft Graph GET /places/microsoft.graph.room, GET /places/microsoft.graph.roomlist and GET /places/{list}/microsoft.graph.roomlist/rooms
- **Permission:** Microsoft Graph Place.Read.All (application)
- **Saves:** `Place_Room`, `Place_RoomList`, `Place_RoomListMember`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `rooms`
- **Status:** tested offline only

### `graph-publisher-tenants`

- **Why:** Which organisation (name and default domain) publishes each application that comes from another tenant; no shipped report reads it yet.
- **Collects:** Name and default domain of the tenant that publishes (owns) each application that lives in another tenant: one call per distinct home tenant id of the service principals. Item key = tenant id. A tenant's name changes rarely: re-read monthly. Graph only, no internet lookup.
- **From:** Microsoft Graph GET /tenantRelationships/findTenantInformationByTenantId, one call per publisher tenant
- **Permission:** Microsoft Graph CrossTenantInformation.ReadBasic.All (application)
- **Saves:** `Entra_PublisherTenant`, `Entra_PublisherTenantVisit`
- **Shape and cadence:** visit, every 30 days; the items are the AppOwnerOrganizationId values of `Entra_ServicePrincipal_Current` (feed `graph-service-principals`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-report-active-users`](collectors/graph-report-active-users.md)

- **Why:** In which Microsoft 365 services each user was active over the last 180 days, from Microsoft's own usage report.
- **Collects:** The Microsoft 365 active user detail report of the last 180 days, one row per user. A header-only collector on a CSV report.
- **From:** Microsoft Graph, GET /reports/getOffice365ActiveUserDetail(period='D180')?$format=text/csv
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_ActiveUserDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`
- **Status:** ran on a tenant

### [`graph-report-copilot-usage-user-detail`](collectors/graph-report-copilot-usage-user-detail.md)

- **Why:** Which users hold a Microsoft 365 Copilot licence and when each last used each Copilot app, from Microsoft's own usage report.
- **Collects:** The Microsoft 365 Copilot usage report, one row per user who holds a Copilot licence: prompts, active days and the last activity date of each app. One call for the whole tenant; the figures are days behind (the report's own refresh date says how many). Every column Microsoft gives is landed.
- **From:** Microsoft Graph Copilot usage report getMicrosoft365CopilotUsageUserDetail(period='D180') (CSV; the period is set in the config)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_CopilotUsageUserDetail`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `copilot`
- **Status:** tested offline only

### [`graph-report-copilot-user-count-summary`](collectors/graph-report-copilot-user-count-summary.md)

- **Why:** How many users Microsoft counts as enabled and active for Copilot per app over the report period, Microsoft's own summary.
- **Collects:** Microsoft's own summary of the Copilot usage report: enabled and active users per app, total and average prompts, for the report period. One row. Every column Microsoft gives is landed.
- **From:** Microsoft Graph Copilot usage report getMicrosoft365CopilotUserCountSummary(period='D180') (CSV; the period is set in the config)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_CopilotUserCountSummary`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `copilot`
- **Status:** tested offline only

### [`graph-report-copilot-user-count-trend`](collectors/graph-report-copilot-user-count-trend.md)

- **Why:** How many users Microsoft counts as enabled and active for Copilot per app on each day of the report period, Microsoft's own trend.
- **Collects:** Microsoft's own trend of the Copilot usage report: enabled and active users per app for each day of the report period, and prompts submitted. One row per day. Every column Microsoft gives is landed.
- **From:** Microsoft Graph Copilot usage report getMicrosoft365CopilotUserCountTrend(period='D180') (CSV; the period is set in the config)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_CopilotUserCountTrend`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `copilot`
- **Status:** tested offline only

### `graph-report-m365-app-user-detail`

- **Why:** Which Microsoft 365 apps (Outlook, Word, Excel, PowerPoint, OneNote, Teams) each user used on which platform over the last 180 days, from Microsoft's own usage report; no shipped report reads it yet.
- **Collects:** The Microsoft 365 Apps usage report per user (last 180 days): last activation and last activity date, and for each of Outlook, Word, Excel, PowerPoint, OneNote and Teams whether it was used, on Windows, Mac, mobile and web. One call for the whole tenant. Landed as delivered with the report refresh date and report period; nothing is computed. A header-only collector on a CSV report.
- **From:** Microsoft Graph GET /reports/getM365AppUserDetail(period='D180') (CSV)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_M365AppUserDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`graph-report-mailbox-usage`](collectors/graph-report-mailbox-usage.md)

- **Why:** How much of its quota each mailbox uses and when it was last active, from Microsoft's own usage report.
- **Collects:** The mailbox usage detail report, one row per mailbox: storage used, item count, quotas, archive flag, last activity. One call for the whole tenant; the figures are about two days old.
- **From:** Microsoft Graph, GET /reports/getMailboxUsageDetail(period='D7')?$format=text/csv
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_MailboxUsageDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`, `mailboxes`
- **Status:** ran on a tenant

### `graph-report-onedrive-usage-account`

- **Why:** How much OneDrive storage and how many files each account holds and when it was last active, from Microsoft's own usage report; no shipped report reads it yet.
- **Collects:** The OneDrive usage report per account (last 180 days): owner, deleted flag, last activity date, file counts, storage used and allocated. One call for the whole tenant. Landed as delivered. A header-only collector on a CSV report; the site URL and owner are hidden when the tenant conceals names in reports.
- **From:** Microsoft Graph GET /reports/getOneDriveUsageAccountDetail(period='D180') (CSV)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_OneDriveUsageAccountDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-report-sharepoint-activity-user`

- **Why:** What each user did in SharePoint over the last 180 days (files viewed, edited, synced, shared inside and outside), from Microsoft's own usage report; no shipped report reads it yet.
- **Collects:** The SharePoint activity report per user (last 180 days): last activity date, files viewed or edited, synced, shared inside and outside the organisation, pages visited, assigned products. One call for the whole tenant. Landed as delivered. A header-only collector on a CSV report; user names are hidden when the tenant conceals names in reports.
- **From:** Microsoft Graph GET /reports/getSharePointActivityUserDetail(period='D180') (CSV)
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_SharePointActivityUserDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-report-sharepoint-site-usage`

- **Why:** How much storage each SharePoint site uses and when it was last active, from Microsoft's own usage report.
- **Collects:** The SharePoint site usage detail report of the last 180 days, one row per site: storage used and allocated, file counts, page views, last activity, owner. One call for the whole tenant. A header-only collector on a CSV report; the site id and URL are hidden when the tenant conceals names in reports.
- **From:** Microsoft Graph, GET /reports/getSharePointSiteUsageDetail(period='D180')?$format=text/csv
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_SharePointSiteUsageDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `retention`, `sites`
- **Status:** tested offline only

### `graph-report-teams-team-activity`

- **Why:** How active each Teams team was over the last 180 days, from Microsoft's own usage report.
- **Collects:** The Microsoft Teams team activity detail report of the last 180 days, one row per team: active users, channels, guests, reactions, meetings, messages. One call for the whole tenant. A header-only collector on a CSV report; the team name is hidden when the tenant conceals names in reports.
- **From:** Microsoft Graph, GET /reports/getTeamsTeamActivityDetail(period='D180')?$format=text/csv
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_TeamsTeamActivityDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-report-teams-user-activity`

- **Why:** How active each user was in Teams over the last 180 days, from Microsoft's own usage report.
- **Collects:** The Microsoft Teams user activity detail report of the last 180 days, one row per user: team chat, private chat, calls, meetings, last activity date. One call for the whole tenant. A header-only collector on a CSV report; user ids and names are hidden when the tenant conceals names in reports.
- **From:** Microsoft Graph, GET /reports/getTeamsUserActivityUserDetail(period='D180')?$format=text/csv
- **Permission:** Microsoft Graph Reports.Read.All (application)
- **Saves:** `Report_TeamsUserActivityDetail`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`
- **Status:** tested offline only

### `graph-room-schedule`

- **Why:** When each room is free or booked, without subjects or organisers, so room use can be measured.
- **Collects:** Free/busy of every room mailbox, one row per room and window of up to 28 days (the availability string as Graph returns it: one character per half hour, in UTC, from midnight of FirstDay) and the working hours the room's calendar states. One call per 20 rooms and 28 days; no subjects, no organisers. Item key = up to 20 room addresses, comma separated.
- **From:** Microsoft Graph POST /users/{viewer}/calendar/getSchedule (a read-only call), one call per 20 rooms and 28 days
- **Permission:** Microsoft Graph Calendars.ReadBasic.All (application)
- **Saves:** `Place_RoomSchedule`, `Place_RoomScheduleVisit`
- **Shape and cadence:** visit, daily; the items are the PrimarySmtpAddress values of `Exo_Mailbox_Current` (feed `exo-mailboxes`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `rooms`
- **Status:** tested offline only

### [`graph-service-health`](collectors/graph-service-health.md)

- **Why:** The current health of each Microsoft 365 service, so an outage can be told from a local fault.
- **Collects:** The current health of every Microsoft 365 service of the tenant, one row per service (service name, status now). The service health dashboard as data.
- **From:** Microsoft Graph GET /admin/serviceAnnouncement/healthOverviews
- **Permission:** Microsoft Graph ServiceHealth.Read.All (application)
- **Saves:** `Svc_HealthOverview`
- **Shape and cadence:** sweep, every 30 minutes
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `service`
- **Status:** ran on a tenant

### [`graph-service-issues`](collectors/graph-service-issues.md)

- **Why:** Which service incidents and advisories Microsoft has posted for the tenant and how they developed.
- **Collects:** Every service incident and advisory the Microsoft 365 service health holds for the tenant, with its status and dates, and every post of its timeline (one row per post). Open and recently resolved issues.
- **From:** Microsoft Graph GET /admin/serviceAnnouncement/issues
- **Permission:** Microsoft Graph ServiceHealth.Read.All (application)
- **Saves:** `Svc_Issue`, `Svc_IssuePost`
- **Shape and cadence:** sweep, every 30 minutes
- **Completeness:** list (whole or nothing)
- **Shrink limit:** off (0 percent)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `service`
- **Status:** ran on a tenant

### `graph-service-messages`

- **Why:** Which Message Center announcements Microsoft has posted, with the dates by which action is required.
- **Collects:** Every Message Center post of the tenant, raw: title, category, severity, services, tags, major change, action-required date, start and end, last change, the name/value details and the body. The base of a later Message Center watch.
- **From:** Microsoft Graph GET /admin/serviceAnnouncement/messages
- **Permission:** Microsoft Graph ServiceMessage.Read.All (application)
- **Saves:** `Svc_Message`
- **Shape and cadence:** sweep, every 6 hours
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `service`
- **Status:** tested offline only

### [`graph-service-principal-owners`](collectors/graph-service-principal-owners.md)

- **Why:** Who owns each service principal (enterprise application), so a finding about it can be sent to someone.
- **Collects:** Owners of every service principal, one row per owner, one call per service principal (as many calls as the tenant has service principals: use the visit budget). Item key = service principal object id.
- **From:** Microsoft Graph GET /servicePrincipals/{id}/owners, one call per service principal
- **Permission:** Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
- **Saves:** `Entra_ServicePrincipalOwner`, `Entra_ServicePrincipalOwnerVisit`
- **Shape and cadence:** visit, weekly; the items are the Id values of `Entra_ServicePrincipal_Current` (feed `graph-service-principals`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### [`graph-service-principals`](collectors/graph-service-principals.md)

- **Why:** Which enterprise applications and service principals exist, with their credentials and the roles and scopes they expose, so permission ids can be shown as names.
- **Collects:** Every service principal of the tenant (enterprise apps, managed identities, Microsoft and third-party apps): one row each, plus one row per credential, per application permission (app role) it exposes and per delegated permission (scope) it exposes. The exposed roles and scopes turn permission ids into names.
- **From:** Microsoft Graph GET /servicePrincipals
- **Permission:** Microsoft Graph Application.Read.All (application)
- **Saves:** `Entra_ServicePrincipal`, `Entra_ServicePrincipalPassword`, `Entra_ServicePrincipalKey`, `Entra_ServicePrincipalAppRole`, `Entra_ServicePrincipalScope`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`
- **Status:** ran on a tenant

### `graph-site-app-grants`

- **Why:** Which applications were granted access to which site through the selected-sites model (off by default); no shipped report reads it yet.
- **Collects:** OPTIONAL, OFF BY DEFAULT (setting enabled: true). The applications that were granted access to a site through the selected-sites model: one row per grant (site id, grant id, roles, application id and display name as returned), one item per site of spo-sites. Needs full control of all sites to read. Grants made on a list, folder or item are NOT shown by this read.
- **From:** Microsoft Graph GET /sites/{id}/permissions, one call per site
- **Permission:** Microsoft Graph Sites.FullControl.All (application): a NEW grant on the Microsoft Graph resource (the spo-site-* collectors hold Sites.FullControl.All on the SharePoint resource, a different grant); the only permission Learn lists for reading site permissions; it is full control of ALL sites, even though this feed only reads
- **Saves:** `Spo_SiteAppGrant`, `Spo_SiteAppGrantVisit`
- **Shape and cadence:** visit, weekly; the items are the SiteId values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** off: nothing is collected until `enabled` is true under collectors.graph-site-app-grants in the config
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-subscriptions`

- **Why:** Which commercial subscriptions the tenant holds, their status, trial flag and next lifecycle date.
- **Collects:** The commercial subscriptions of the tenant with created date, next lifecycle date, status, trial flag and licences. A header-only collector: the uri line is the whole collection. Built, not yet run against a tenant.
- **From:** Microsoft Graph, GET /directory/subscriptions
- **Permission:** Microsoft Graph Organization.Read.All or Directory.Read.All (application)
- **Saves:** `Entra_Subscription`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `licences`
- **Status:** tested offline only

### `graph-team-channel-members`

- **Why:** Who is a member of each private and shared Teams channel.
- **Collects:** The direct members of every private and shared channel, one row per member with its roles and user id, one call per channel (GET /teams/{id}/channels/{id}/members). Standard channels inherit the members of the team, which the groups feeds land. Item key = team id/channel id, from graph-team-channels.
- **From:** Microsoft Graph GET /teams/{id}/channels/{id}/members, one call per channel
- **Permission:** Microsoft Graph ChannelMember.Read.All (application)
- **Saves:** `Teams_ChannelMember`, `Teams_ChannelMemberVisit`
- **Shape and cadence:** visit, weekly; the items are the MembersKey values of `Teams_Channel_Current` (feed `graph-team-channels`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-team-channels`

- **Why:** Which channels each team has, including private and shared ones.
- **Collects:** Every channel of every team, one row per team and channel, one call per team (GET /teams/{id}/allChannels): standard, private and shared channels, including channels shared into the team from another team or tenant. MembersKey is set for the private and shared channels hosted by the team itself, the list graph-team-channel-members visits. Item key = team id.
- **From:** Microsoft Graph GET /teams/{id}/allChannels, one call per team
- **Permission:** Microsoft Graph Channel.ReadBasic.All (application)
- **Saves:** `Teams_Channel`, `Teams_ChannelVisit`
- **Shape and cadence:** visit, weekly; the items are the id values of `Teams_Team_Current` (feed `graph-teams`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-team-settings`

- **Why:** How each team is set up: archived or not, visibility and the member, guest and messaging settings.
- **Collects:** The settings of every team, one row per team, one call per team (GET /teams/{id}). isArchived, visibility, createdDateTime and the settings groups flattened to columns (member_*, guest_*, messaging_*, fun_*, discovery_*, summary_*). Item key = team id.
- **From:** Microsoft Graph GET /teams/{id}, one call per team
- **Permission:** Microsoft Graph TeamSettings.Read.All (application)
- **Saves:** `Teams_TeamSettings`, `Teams_TeamSettingsVisit`
- **Shape and cadence:** visit, weekly; the items are the id values of `Teams_Team_Current` (feed `graph-teams`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-teams`

- **Why:** Which Teams teams exist; the list the other Teams feeds visit.
- **Collects:** Every Microsoft Teams team of the tenant, one row per team (id, displayName, description, visibility: the four properties the list call fills in). The team id is the id of its Microsoft 365 group. The settings of a team come from graph-team-settings, one call per team. A header-only collector.
- **From:** Microsoft Graph, GET /teams?$select=id,displayName,description,visibility
- **Permission:** Microsoft Graph Team.ReadBasic.All (application)
- **Saves:** `Teams_Team`
- **Shape and cadence:** sweep, daily, header-only
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `groups`, `sites`
- **Status:** tested offline only

### `graph-user-auth-methods`

- **Why:** Which sign-in and multi-factor methods each enabled member user has registered, so users without strong methods can be found.
- **Collects:** Authentication (MFA) methods of every enabled member user, one row per method (user id, method type, created date only: no phone number, mail address, display name, method id or method object), one call per user. Item key = user object id. Runs under the throttling policy 'patient'.
- **From:** Microsoft Graph GET /users/{id}/authentication/methods, one call per user
- **Permission:** Microsoft Graph UserAuthenticationMethod.Read.All (application)
- **Saves:** `Entra_UserAuthMethod`, `Entra_UserAuthMethodVisit`
- **Shape and cadence:** visit, weekly; the items are the Id values of `Entra_User_Current` (feed `graph-users`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`
- **Status:** tested offline only

### `graph-user-employment-dates`

- **Why:** When each user was hired and when the leave date is set, two dates for capacity planning (off by default); no shipped report reads it yet.
- **Collects:** OPTIONAL, OFF BY DEFAULT (set "enabled": true under collectors.graph-user-employment-dates in the config). The employee hire date and the employee leave date of every user, two facts for capacity planning (runway), never a judgement of a person. A feed of its own, so the users feed needs no new permission and a missing User-LifeCycleInfo.Read.All stops only this feed.
- **From:** Microsoft Graph GET /users with employeeHireDate and employeeLeaveDateTime
- **Permission:** Microsoft Graph User.Read.All and User-LifeCycleInfo.Read.All (application)
- **Saves:** `Entra_UserEmployment`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** off: nothing is collected until `enabled` is true under collectors.graph-user-employment-dates in the config
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### `graph-user-licenses`

- **Why:** Which licences each user holds and whether they were assigned directly or through a group.
- **Collects:** Every licence assigned to every user: one row per user, licence and way it was assigned (directly or through a group). Users without a licence give no rows. Join SkuId to Entra_License for the licence name.
- **From:** Microsoft Graph GET /users (property assignedLicenses and licenseAssignmentStates)
- **Permission:** Microsoft Graph User.Read.All (application)
- **Saves:** `Entra_UserLicense`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 80 percent of the previous rows, if that had at least 30 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `copilot`, `identity`, `licences`, `rooms`
- **Status:** tested offline only

### `graph-user-signin-activity`

- **Why:** When each user last signed in, shown beside the user as a fact.
- **Collects:** The last sign-in times of every user: interactive, non-interactive and successful. A feed of its own, so a missing AuditLog permission stops this feed and not the users feed.
- **From:** Microsoft Graph GET /users (property signInActivity)
- **Permission:** Microsoft Graph User.Read.All and AuditLog.Read.All (application); the tenant needs Microsoft Entra ID P1 or P2
- **Saves:** `Entra_UserSignInActivity`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `identity`, `licences`
- **Status:** tested offline only

### [`graph-users`](collectors/graph-users.md)

- **Why:** Which users and guests exist, with their directory fields and manager; the base of most reports.
- **Collects:** Every directory user (members and guests) with the common directory fields, the fifteen on-premises extension attributes and the manager.
- **From:** Microsoft Graph GET /users
- **Permission:** Microsoft Graph User.Read.All (application)
- **Saves:** `Entra_User`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 90 percent of the previous rows, if that had at least 30 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `apps`, `copilot`, `groups`, `identity`, `licences`, `mailboxes`, `powerbi`, `retention`, `rooms`, `sites`
- **Status:** ran on a tenant

### `powerbi-capacities`

- **Why:** Which Power BI capacities (their size, region and state) the tenant has.
- **Collects:** Every Power BI capacity of the tenant from the admin API: id, name, SKU (size), region and state. No capacity administrators are kept.
- **From:** Power BI admin REST API GET /admin/capacities
- **Permission:** Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group)
- **Saves:** `PowerBi_Capacity`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 1 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `powerbi`
- **Status:** tested offline only

### `powerbi-published-to-web`

- **Why:** Which Power BI items are published to the web (open to the internet, no sign-in), and who made the link.
- **Collects:** Every Power BI item that is published to the web (open to the internet, no sign-in), one row per item and sharer. The sharer is the owner of the link: identifier first, then display name, mail and principal type.
- **From:** Power BI admin REST API GET /admin/widelySharedArtifacts/publishedToWeb
- **Permission:** Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group)
- **Saves:** `PowerBi_PublishedToWeb`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 1 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `powerbi`
- **Status:** tested offline only

### `powerbi-scan`

- **Why:** Which Power BI workspaces, reports, datasets and workspace roles exist, from the light metadata scan.
- **Collects:** The Power BI metadata scan (light): every workspace, personal ones as their own kind, with its reports, datasets and the people with a role on the workspace (owner, member, viewer). Groups of at most 100 workspaces, one at a time. No lineage, schema or expressions; nothing about what a person opened.
- **From:** Power BI admin REST API GET /admin/workspaces/modified, then POST /admin/workspaces/getInfo (a read-only request), scanStatus and scanResult
- **Permission:** Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs and the detailed metadata (tenant settings, through a security group)
- **Saves:** `PowerBi_ScanWorkspace`, `PowerBi_ScanReport`, `PowerBi_ScanDataset`, `PowerBi_ScanWorkspaceUser`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 1 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `powerbi`
- **Status:** tested offline only

### `powerbi-shared-to-org`

- **Why:** Which Power BI items are shared by a link with the whole organisation, and who made the link.
- **Collects:** Every Power BI item shared by a link with the whole organisation (an internal link: sign-in with an account of the tenant), one row per item and sharer. The sharer is the owner of the link: identifier first, then display name, mail and principal type.
- **From:** Power BI admin REST API GET /admin/widelySharedArtifacts/linksSharedToWholeOrganization
- **Permission:** Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group)
- **Saves:** `PowerBi_SharedToOrg`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 1 (set in the header)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `powerbi`
- **Status:** tested offline only

### `powerbi-workspaces`

- **Why:** Which Power BI workspaces exist in the tenant.
- **Collects:** Every Power BI workspace of the tenant from the admin API, all fields the API returns.
- **From:** Power BI admin REST API GET /admin/groups
- **Permission:** Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting)
- **Saves:** `PowerBi_Workspace`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up switches it off, because no pack reads it
- **Read by:** no shipped report reads it yet
- **Status:** tested offline only

### [`spo-site-access`](collectors/spo-site-access.md)

- **Why:** Who holds a role on the root of each site, directly or through a SharePoint group, so site access can be reviewed.
- **Collects:** Who holds a role on the root web of a site collection: the role assignments (one row per principal and role) and the members of each SharePoint site group that holds a role. Item key = site URL.
- **From:** SharePoint REST GET /_api/web/roleassignments and the members of each SharePoint group, per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SiteRoleAssignment`, `Spo_SiteGroupMember`, `Spo_SiteAccessVisit`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `sites`
- **Status:** ran on a tenant

### [`spo-site-admin`](collectors/spo-site-admin.md)

- **Why:** The tenant-level properties of each site (sharing, lock, label, search restriction), so settings that matter for governance can be checked.
- **Collects:** Tenant-administration properties of a site collection (the SiteProperties object, as Get-SPOSite shows them): search restriction, sharing, lock, label, restricted access control and more; one row per site with the whole answer as JSON. Item key = site URL.
- **From:** SharePoint admin REST GET /_api/SPO.Tenant/sites('{site id}'), per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SiteAdmin`, `Spo_SiteAdminVisit`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `sites`
- **Status:** ran on a tenant

### `spo-site-owners`

- **Why:** Who administers and who owns each site, so a finding about a site can be sent to someone.
- **Collects:** Site collection administrators and members of the associated owners group of a site collection, one row per principal. Item key = site URL.
- **From:** SharePoint REST GET /_api/web/siteusers (administrators) and /_api/web/AssociatedOwnerGroup/users, per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SiteOwner`, `Spo_SiteOwnerVisit`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `sites`
- **Status:** tested offline only

### `spo-site-preservation-hold`

- **Why:** How much content a retention hold keeps in each site's Preservation Hold library (file type and size only, no names).
- **Collects:** The items of the Preservation Hold library of each site collection, one row per item: id, file extension only (never a file name, a path or a person), sizes, version string, dates, retention label. Item key = site URL.
- **From:** SharePoint REST GET /_api/web/lists/getbytitle('Preservation Hold Library') and its items, per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SitePreservationHold`, `Spo_SitePreservationHoldVisit`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `retention`
- **Status:** tested offline only

### [`spo-site-propertybag`](collectors/spo-site-propertybag.md)

- **Why:** The settings kept in each site's property bag, such as the site classification.
- **Collects:** Root web property bag of a site collection: every key and value, one row each. Item key = site URL.
- **From:** SharePoint REST GET /_api/web/AllProperties, per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SitePropertyBag`, `Spo_SitePropertyBagVisit`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `retention`, `sites`
- **Status:** ran on a tenant

### `spo-site-web`

- **Why:** Title, language, time zone and last change of each site's root web.
- **Collects:** Root web of a site collection: title, language (LCID), time zone, created and last item change. Item key = site URL.
- **From:** SharePoint REST GET /_api/web, per site
- **Permission:** SharePoint Sites.FullControl.All (application)
- **Saves:** `Spo_SiteWeb`
- **Shape and cadence:** visit, weekly; the items are the WebUrl values of `Spo_Site_Current` (feed `spo-sites`)
- **Completeness:** loop (one read per item)
- **Shrink limit:** not looked at
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `groups`, `sites`
- **Status:** tested offline only

### [`spo-sites`](collectors/spo-sites.md)

- **Why:** Which SharePoint sites exist; the list the site feeds visit.
- **Collects:** Every SharePoint site collection of the tenant, personal sites included. Feeds the keys of the site visit collectors.
- **From:** Microsoft Graph GET /sites/getAllSites
- **Permission:** Microsoft Graph Sites.Read.All (application)
- **Saves:** `Spo_Site`
- **Shape and cadence:** sweep, daily
- **Completeness:** list (whole or nothing)
- **Shrink limit:** held when under 50 percent of the previous rows, if that had at least 20 (engine default)
- **Default:** on; set-up leaves it on when a chosen pack reads it
- **Read by:** `retention`, `sites`
- **Status:** ran on a tenant
