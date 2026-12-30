# Collector pages

One page per feed that has run on a tenant, written from the collector file and the engine code. The 52 feeds that have only been tested offline have no page of their own, except five optional app feeds (listed below the index) whose pages were written against the documentation and the three Copilot usage report feeds (below), which have one; the four new Power BI admin feeds share one page, [powerbi-feeds.md](powerbi-feeds.md). The other 44 are listed at the end: their `VERIFY ON TENANT` marks are all open and a page would only repeat the file.

All 75 feeds, with their purpose, source, permission and the packs that read them, are on one page: [feeds.md](../feeds.md).

Read [low-level-design.md](../low-level-design.md) first for the reasons behind the shared behaviour below. What has run where is stated in [status.md](../status.md); nothing on these pages says more than that file does.

## Index of the 23 feeds that ran on a tenant

| Feed | Area | Shape | Tables | Status |
|---|---|---|---|---|
| [`exo-mailbox-folder-permissions`](exo-mailbox-folder-permissions.md) | Exchange Online | visit, weekly | `Exo_FolderPermission`, `Exo_FolderPermissionVisit` | Ran on a tenant |
| [`exo-mailboxes`](exo-mailboxes.md) | Exchange Online | sweep, daily | `Exo_Mailbox` | Ran on a tenant |
| [`exo-recipient-permissions`](exo-recipient-permissions.md) | Exchange Online | sweep, daily | `Exo_RecipientPermission` | Ran on a tenant |
| [`graph-app-role-assignments`](graph-app-role-assignments.md) | Microsoft Graph | visit, weekly | `Entra_AppRoleAssignment`, `Entra_AppRoleAssignmentVisit` | Ran on a tenant |
| [`graph-app-signin-activity`](graph-app-signin-activity.md) | Microsoft Graph | sweep, daily | `Entra_AppSignInActivity` | Ran on a tenant |
| [`graph-application-owners`](graph-application-owners.md) | Microsoft Graph | visit, weekly | `Entra_ApplicationOwner`, `Entra_ApplicationOwnerVisit` | Ran on a tenant |
| [`graph-applications`](graph-applications.md) | Microsoft Graph | sweep, daily | `Entra_Application`, `Entra_ApplicationPassword`, `Entra_ApplicationKey`, `Entra_ApplicationPermission`, `Entra_ApplicationRedirectUri` | Ran on a tenant |
| [`graph-directory-role-assignments`](graph-directory-role-assignments.md) | Microsoft Graph | sweep, daily | `Entra_DirectoryRoleAssignment`, `Entra_DirectoryRoleDefinition` | Ran on a tenant |
| [`graph-group-owners`](graph-group-owners.md) | Microsoft Graph | visit, weekly | `Entra_GroupOwner`, `Entra_GroupOwnerVisit` | Ran on a tenant |
| [`graph-groups`](graph-groups.md) | Microsoft Graph | delta, daily | `Entra_Group`, `Entra_GroupMember` | Ran on a tenant |
| [`graph-licenses`](graph-licenses.md) | Microsoft Graph | sweep, daily, header-only | `Entra_License` | Ran on a tenant |
| [`graph-oauth2-grants`](graph-oauth2-grants.md) | Microsoft Graph | sweep, daily, header-only | `Entra_OAuth2Grant` | Ran on a tenant |
| [`graph-report-active-users`](graph-report-active-users.md) | Microsoft Graph | sweep, daily, header-only | `Report_ActiveUserDetail` | Ran on a tenant |
| [`graph-report-mailbox-usage`](graph-report-mailbox-usage.md) | Microsoft Graph | sweep, daily, header-only | `Report_MailboxUsageDetail` | Ran on a tenant |
| [`graph-service-health`](graph-service-health.md) | Microsoft Graph | sweep, 30 min | `Svc_HealthOverview` | Ran on a tenant |
| [`graph-service-issues`](graph-service-issues.md) | Microsoft Graph | sweep, 30 min | `Svc_Issue`, `Svc_IssuePost` | Ran on a tenant |
| [`graph-service-principal-owners`](graph-service-principal-owners.md) | Microsoft Graph | visit, weekly | `Entra_ServicePrincipalOwner`, `Entra_ServicePrincipalOwnerVisit` | Ran on a tenant |
| [`graph-service-principals`](graph-service-principals.md) | Microsoft Graph | sweep, daily | `Entra_ServicePrincipal`, `Entra_ServicePrincipalPassword`, `Entra_ServicePrincipalKey`, `Entra_ServicePrincipalAppRole`, `Entra_ServicePrincipalScope` | Ran on a tenant |
| [`graph-users`](graph-users.md) | Microsoft Graph | sweep, daily | `Entra_User` | Ran on a tenant |
| [`spo-site-access`](spo-site-access.md) | SharePoint Online | visit, weekly | `Spo_SiteRoleAssignment`, `Spo_SiteGroupMember`, `Spo_SiteAccessVisit` | Ran on a tenant |
| [`spo-site-admin`](spo-site-admin.md) | SharePoint Online | visit, weekly | `Spo_SiteAdmin`, `Spo_SiteAdminVisit` | Ran on a tenant |
| [`spo-site-propertybag`](spo-site-propertybag.md) | SharePoint Online | visit, weekly | `Spo_SitePropertyBag`, `Spo_SitePropertyBagVisit` | Ran on a tenant |
| [`spo-sites`](spo-sites.md) | SharePoint Online | sweep, daily | `Spo_Site` | Ran on a tenant |

## Optional app feeds, offline tests only (5)

Optional feeds for the apps area; they need application permissions the base install may not have (`AuditLog.Read.All`, `Policy.Read.All`). Pages exist because they were written against the documentation and the offline tests, with every open point named on the page.

| Feed | Area | Shape | Tables | Status |
|---|---|---|---|---|
| [`graph-app-audit-entries`](graph-app-audit-entries.md) | Microsoft Graph | delta, daily | `Entra_AppAuditEntry`, `Entra_AppAuditProperty`, `Entra_AppAuditRead` | Preview: offline tests only (optional) |
| [`graph-app-federated-credentials`](graph-app-federated-credentials.md) | Microsoft Graph | sweep, daily | `Entra_AppFederatedCredential` | Preview: offline tests only (optional) |
| [`graph-app-governance-settings`](graph-app-governance-settings.md) | Microsoft Graph | sweep, daily | `Entra_AppGovSetting`, `Entra_AppGovObject` | Preview: offline tests only (optional) |
| [`graph-app-management-policies`](graph-app-management-policies.md) | Microsoft Graph | sweep, daily | `Entra_AppMgmtPolicySetting`, `Entra_AppMgmtPolicyObject`, `Entra_AppMgmtPolicyAssignment` | Preview: offline tests only (optional) |
| [`graph-app-token-issues`](graph-app-token-issues.md) | Microsoft Graph | delta, daily | `Entra_AppTokenIssueDay`, `Entra_AppTokenIssueRead` | Preview: offline tests only (optional) |

## What the pages have in common

**Layout.** Every page has the same parts: purpose in one sentence; a facts table (shape, connector, cadence, file, tables, declared indexes); endpoints; permission; paging and batching; what it writes; state and resume; throttling; known limits with the open `VERIFY ON TENANT` marks quoted from the file; tests. Endpoint paths are the ones the code builds; no tenant-specific value appears anywhere.

**Shape behaviour** (the pages refer to this instead of repeating it; decisions 5, 6 and 23 of the design page).

| Shape | State kept | Interrupted run | Throttled beyond the budget |
|---|---|---|---|
| sweep | none; the table is replaced by the next `Complete` load | the load stays `Running` until the next load of the feed marks it `Abandoned`; rows flushed so far are in the landing table but no `_Current` view shows them; the previous `Complete` load stays current | the load ends `Failed`; the next pass tries again from the start |
| visit | one `VisitItem` row per item: status, attempts, due time, last load | items finished before the stop have their rows and state committed; the next pass takes the items that are due | the item gets outcome `Retry` and is due again after the told wait; a wait above `maxThrottleWaitSeconds` ends the feed for the pass |
| delta | `Meta` key `State:<feed>` (delta link) | the old state is kept; the next run repeats from the old link | the load ends `Failed`; state unchanged |

**Visit feeds.** The item list comes from the `keys:` header (`from <Table> select <Column> ...`), read from another feed's `_Current` view. While that table does not exist, the runner logs `waiting` and goes on. A key that stops being returned is marked `Present = 0` and disappears from `_Current`. Every visit page says which `State` values its visit table holds.

**Header-only feeds.** The file is only the header; `Invoke-MggUriSweep` writes every returned object (or every CSV line) as a row of the one table. The columns are whatever the API returns, so this page cannot list them; `collectors.<name>.uri` in the config replaces the address.

**Tests every feed has.** `tests\Test-Collector.ps1` (`H8`: every file in `collectors\` has a valid header), `tests\Test-SecurityClaims.ps1` (`P0` and `P1`: the header names a read permission; `D1`: the permission table of [security-assessment.md](../security-assessment.md) matches the headers; `W1`: only `Get-*`, `*-Mgg*` and own functions are called, and no write verb), `tests\Test-Indexes.ps1` (`H14` and `H15`: the declared `indexes:` parse and name columns that appear in the collector). A page lists only the tests beyond these.

**Throttling.** Calls of connectors `graph`, `spo` and `powerbi` follow decision 2 of the design page and are counted in `HttpMinute`; none of the pages below has its own `policy:`. Exchange calls (connector `exo`) are not counted or paced by the HTTP module.

## The 44 preview feeds (no page of their own)

These feeds have been tested offline only ([status.md](../status.md), "Preview: offline tests only"):

`exo-app-role-assignments`, `exo-application-access-policies`, `exo-calendar-processing`, `exo-distribution-groups`, `exo-dynamic-distribution-group-members`, `exo-dynamic-distribution-groups`, `exo-mail-contacts`, `exo-mailbox-permissions`, `exo-mailbox-statistics`, `exo-service-principals`, `graph-app-consent-requests`, `graph-app-credential-signin-activity`, `graph-app-role-assigned-to`, `graph-assigned-group-sizes`, `graph-directory-audit-licences`, `graph-licensing-groups`, `graph-places`, `graph-publisher-tenants`, `graph-report-m365-app-user-detail`, `graph-report-onedrive-usage-account`, `graph-report-sharepoint-activity-user`, `graph-report-sharepoint-site-usage`, `graph-report-teams-team-activity`, `graph-report-teams-user-activity`, `graph-room-schedule`, `graph-service-messages`, `graph-site-app-grants`, `graph-subscriptions`, `graph-team-channel-members`, `graph-team-channels`, `graph-team-settings`, `graph-teams`, `graph-user-auth-methods`, `graph-user-employment-dates`, `graph-user-licenses`, `graph-user-signin-activity`, `powerbi-capacities`, `powerbi-published-to-web`, `powerbi-scan`, `powerbi-shared-to-org`, `powerbi-workspaces`, `spo-site-owners`, `spo-site-preservation-hold`, `spo-site-web`


## Preview feeds with a page: the Copilot usage reports

These three feeds have not run on a tenant ([status.md](../status.md): built, not yet run against a tenant). They have a page because they were built with the pack that reads them ([field-guide/report-copilot.md](../field-guide/report-copilot.md)) and because they differ from the header-only report feeds above: they are a few lines of code, not only a `uri:` line, so that the period is a parameter and a missing column is refused with a plain message.

| Feed | Area | Shape | Tables | Status |
|---|---|---|---|---|
| [`graph-report-copilot-usage-user-detail`](graph-report-copilot-usage-user-detail.md) | Microsoft Graph | sweep, daily | `Report_CopilotUsageUserDetail` | Preview: offline tests only |
| [`graph-report-copilot-user-count-summary`](graph-report-copilot-user-count-summary.md) | Microsoft Graph | sweep, daily | `Report_CopilotUserCountSummary` | Preview: offline tests only |
| [`graph-report-copilot-user-count-trend`](graph-report-copilot-user-count-trend.md) | Microsoft Graph | sweep, daily | `Report_CopilotUserCountTrend` | Preview: offline tests only |
