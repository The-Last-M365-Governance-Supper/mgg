# Security assessment guide

For a security assessor who reads the code before anyone runs it. Everything here was checked against the code in `src\`,
`collectors\` and `tools\`. Where a claim is checked by a test, the test is named; run it yourself (last section). Where something is
weaker than one would like, it is stated as it is, and again under "Known limits".

Scope: the engine (`src\`), its collectors (`collectors\`), the publisher example (`publishers\`), the two operator tools
(`tools\`) and the report definitions (`reports\`). Line numbers refer to the files as they are in the repository at the time of
writing; the tests do not depend on them.

## 1. What the product is and is not

The product collects Microsoft 365 directory, licence, application, mailbox, room and SharePoint metadata over read APIs and stores it in a
local SQLite file. Dashboards (Grafana) and exports read that file. It is one PowerShell 7 process (the runner, `src\Invoke-Mgg.ps1`),
an optional local web console (`src\Start-MggConsole.ps1`) and a set of collector scripts.

It is not a service: nothing is installed, no scheduled task or Windows service is created (the test bans the commands that would do it,
see section 6), and nothing listens except the console, on loopback, when you start it.

**Does any code path write to the tenant? No. Is there a path that sends mail? Only the optional notification sender, off by default (see the last rows).** Collectors only read; by default nothing is sent; the optional sender, when you configure it, can send notification mail from one mailbox you name and cannot read mail. What was searched and what was found:

| Search | Result |
|---|---|
| `POST`, `PATCH`, `PUT`, `DELETE` and `-Method`, `-Body`, `-ReadPost` in `collectors\*.ps1` | two hits, one line each: `collectors\graph-room-schedule.ps1` calls `POST /users/{room}/calendar/getSchedule` and `collectors\powerbi-scan.ps1` calls `POST /admin/workspaces/getInfo` (next row). Every other collector only calls `Get-MggAll` and `Invoke-MggApi` without a method (GET). |
| `-SendMail` and `sendMail` anywhere | the HTTP module (the pin `Test-MggSendMailCall`: POST `https://graph.microsoft.com/v1.0/users/<one mailbox>/sendMail` on the `mail` connector, nothing else; no retry) and the sender module `src\lib\Mgg.Deliver.psm1` (its one call). No collector, no tool, no definition names it (`tests\Test-SecurityClaims.ps1` D1 to D7). The `mail` connector signs in with its own app (`connectors.mail.auth`); it does not use the collector's app unless the config says so (`shareCollectorApp`). The permission is `Mail.Send` (application), granted to that separate app only; it does not read mail. It can send as any mailbox unless the tenant restricts the app to one (Exchange RBAC for Applications or an application access policy): the set-up guide in `docs\notifications.md` says how, and how to check. With `notify.delivery` unset nothing here is reachable (D7). |
| `-ReadPost` anywhere | the definition of `Invoke-MggApi` (`src\lib\Mgg.Http.psm1`, parameter `-ReadPost` and the method guard in the same function) and those two lines. The product therefore contains **2 read-only POST**s. First, Microsoft Graph `calendar: getSchedule`, which Graph offers only as a POST. The body names up to 20 room addresses, a start, an end and an interval; the answer is the free/busy string of each room. The call creates and changes nothing in the tenant. Second, the Power BI metadata scanner (`powerbi-scan`, Admin WorkspaceInfo PostWorkspaceInfo, `POST /admin/workspaces/getInfo`): the body is a list of up to 100 workspace ids; the service prepares the read-only metadata result that two GET calls (scan status, scan result) then read. It creates and changes nothing in the tenant. The HTTP module also refuses `-ReadPost` on any method but POST. There is no Graph `$batch` and no report POST. The test keeps an allow-list with these two files and fails when the file holds a second method line, another method, or a POST to another address, and when any other file passes `-ReadPost` (W1, W3, P3). |
| `Invoke-RestMethod`, `Invoke-WebRequest` in `src\` | `Get-MggToken` in `src\lib\Mgg.Http.psm1`, the token request to `login.microsoftonline.com` (client credentials with a certificate assertion), the only POST written in `src\`. `Invoke-MggApi` in the same file, the API call, whose method is GET unless the caller marks it `-ReadPost`; only the getSchedule line and the getInfo line do. |
| Method guard | `Invoke-MggApi` in `Mgg.Http.psm1` (the method guard near the top of the function): any method but GET is refused with a terminal error before a token is requested or a byte sent, unless the caller passes `-ReadPost`. The switch is a statement by the caller, not a check of what the POST does: that is why the test pins who may pass it. Proven at run time by `tests\Test-Http.ps1` (H9). |
| `Set-`, `New-`, `Remove-`, `Add-`, `Enable-`, `Disable-` etc. on Exchange, Graph, Entra or SharePoint in `src\` and `collectors\` | no hit. `Set-Mgg*`, `Add-Mgg*`, `Remove-Mgg*` in `src\` are the engine's own functions on its local SQLite file. The Exchange collectors call only `Get-EXOMailbox`, `Get-EXOMailboxStatistics`, `Get-EXOMailboxPermission`, `Get-EXOMailboxFolderStatistics`, `Get-EXOMailboxFolderPermission`, `Get-EXORecipientPermission`, `Get-CalendarProcessing`. |
| Exchange guard | `Assert-MggExoReadOnly` (`src\lib\Mgg.Exo.psm1`) parses an Exchange collector and refuses everything that is not `Get-*`, `*-Mgg*`, a function the file defines, or a short list of utilities. Its own comment says it guards against mistakes, not malice: .NET method calls are not inspected. The real limit is the view-only Exchange role of the app registration. |
| `DELETE`, `INSERT`, `UPDATE` strings in `src\lib\providers\Mgg.Store.Sqlite.psm1` | SQL on the local SQLite file only. `src\lib\Mgg.Store.psm1`, the module the engine imports, holds no SQL: it forwards to the store provider (section 6, `Import-Module` of a provider). |
| POSTs that are not to the tenant | the console's own API (`src\Start-MggConsole.ps1`, the script blocks of the `Routes` table, local); `tools\Import-MggDashboards.ps1` (the folder creation and the dashboard upload, POST to Grafana, operator tool, section 3). |

What a collector file can do is not limited by the language: a collector is PowerShell that the runner compiles and runs in its own
process (`Invoke-MggCollectorItem` in `src\lib\Mgg.Collector.psm1`). Collector files are code, and a modified collector can do anything the runner's account
can do. The tests prove that the collectors shipped in this repository do not, and `W1` fails if one is changed to do so; they cannot
prove it for a file someone adds later. Run only collector files you have read, and keep `paths.collectors` pointing at the
repository folder (or a folder only administrators can write).

Tests: `tests\Test-SecurityClaims.ps1` W1 to W4 (this section); `tests\Test-Http.ps1` H9; `tests\Test-Collectors.ps1` G2; `tests\Test-Exo.ps1`.

## 2. Permissions

One row per collector, taken from the `<#mgg` header of the file. The region between the two comments is compared with the headers by
`tests\Test-SecurityClaims.ps1` (D1): a collector that changes its permission or a new collector fails the test until this table is
regenerated (`pwsh -NoProfile -File tests\Test-SecurityClaims.ps1 -PrintTable`).

All permissions are application permissions. All are read permissions, with three cases that need explaining:

- `Exchange.ManageAsApp` is the Entra permission that lets an application sign in to Exchange Online without a user. It carries no
  mailbox rights of its own. What the app may do is decided by the Exchange role given to its service principal; the header of every
  Exchange collector states a view-only role, and the test requires those words. The role itself is assigned in the tenant, not in
  this repository, so the assessor should confirm it there. Whether `Get-CalendarProcessing` is available with a view-only role is
  marked `VERIFY ON TENANT` in `exo-calendar-processing.ps1`.
- `Calendars.ReadBasic.All` (`graph-room-schedule`) is a read permission whose name does not hold `.Read.`, so the test lists it as a
  named exception. It gives the times and the free/busy status of events in **every** mailbox of the tenant, without subject, body or
  attendees. The collector asks only about room mailboxes and keeps only the availability string and the working hours. A tenant
  that wants the application held to the rooms can do so with an Exchange application access policy (set in the tenant, not here).
- `Team.ReadBasic.All` (`graph-teams`) and `Channel.ReadBasic.All` (`graph-team-channels`) are read-only permissions that Microsoft names "ReadBasic": the team list (id, name, description, visibility) and the channel list of every team. The test accepts the `ReadBasic` form for them (not as a named exception, as they are narrower than the `.Read.All` permissions). `TeamSettings.Read.All` and `ChannelMember.Read.All` are `.Read.` permissions. The `.Read.Group` variants Microsoft lists as least privileged for some of these calls are resource-specific consent (per team) and cannot serve a tenant sweep; see `docs\field-guide\data-mapping.md` sections 13 to 16.
- `Sites.FullControl.All` (six SharePoint collectors: `spo-site-owners`, `spo-site-propertybag`, `spo-site-web`, `spo-site-preservation-hold`, `spo-site-admin`, `spo-site-access`) is **broader than the use**. The code only sends GET to `/_api/` (the HTTP
  module refuses anything else), but the permission would allow writes to every site collection if the app's certificate were
  misused. Microsoft requires it, or `Sites.Selected` with a per-site grant, for app-only SharePoint REST with a certificate; whether
  `Sites.Selected` with read access serves these endpoints has not been verified on a tenant. See "Known limits". The test lists
  this as a named exception (`P1`, `P2`) so that no other `FullControl` can appear unnoticed.
- Sites.FullControl.All on **Microsoft Graph** (graph-site-app-grants, optional, off by default) is a SEPARATE grant on a different resource from the SharePoint one above: no collector header declared a Microsoft Graph Sites.FullControl.All before, so it is a NEW grant. Learn lists it as the only permission that reads a site's permission list (which applications hold a selected-sites grant). Grant it only if you turn that feed on.

`graph-user-auth-methods` reads authentication method metadata for every enabled member and keeps only the type and the creation date of each method
(the phone number, the e-mail address, the display name, the method id and the whole method object are in the answer and are dropped: they are not landed). It does not read secrets, and the permission is read-only, but it is a sensitive read; see section 5.

<!-- permissions-table:begin -->
| Collector | API | Permission(s) as declared in the header | Shape | Licence prerequisite |
|---|---|---|---|---|
| exo-app-role-assignments | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ManagementRoleAssignment and Get-ManagementScope run: View-Only Configuration is the first to try) | sweep | - |
| exo-application-access-policies | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ApplicationAccessPolicy run: View-Only Configuration is the first to try) | sweep | - |
| exo-calendar-processing | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | visit | - |
| exo-distribution-groups | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients) | sweep | - |
| exo-dynamic-distribution-group-members | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients) | visit | - |
| exo-dynamic-distribution-groups | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients) | sweep | - |
| exo-mail-contacts | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients) | sweep | - |
| exo-mailbox-folder-permissions | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | visit | - |
| exo-mailbox-permissions | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | visit | - |
| exo-mailbox-statistics | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | visit | - |
| exo-mailboxes | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | sweep | - |
| exo-recipient-permissions | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app | sweep | - |
| exo-service-principals | Exchange Online (ExchangeOnlineManagement cmdlets) | Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ServicePrincipal run: View-Only Configuration is the first to try) | sweep | - |
| graph-app-audit-entries | Microsoft Graph v1.0 | Microsoft Graph AuditLog.Read.All (application) | delta | - |
| graph-app-consent-requests | Microsoft Graph v1.0 | Microsoft Graph ConsentRequest.Read.All (application) | sweep | - |
| graph-app-credential-signin-activity | Microsoft Graph beta | Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | sweep | Microsoft Entra ID P1 or P2 |
| graph-app-federated-credentials | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) | sweep | - |
| graph-app-governance-settings | Microsoft Graph v1.0 | Microsoft Graph Policy.Read.All (application) | sweep | - |
| graph-app-management-policies | Microsoft Graph v1.0 | Microsoft Graph Policy.Read.All and Application.Read.All (application) | sweep | - |
| graph-app-role-assigned-to | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) | visit | - |
| graph-app-role-assignments | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) | visit | - |
| graph-app-signin-activity | Microsoft Graph beta | Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | sweep | Microsoft Entra ID P1 or P2 |
| graph-app-token-issues | Microsoft Graph beta | Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2 | delta | Microsoft Entra ID P1 or P2 |
| graph-application-owners | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | visit | - |
| graph-applications | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) | sweep | - |
| graph-assigned-group-sizes | Microsoft Graph v1.0 | Microsoft Graph Group.Read.All (application) | visit | - |
| graph-directory-audit-licences | Microsoft Graph v1.0 | Microsoft Graph AuditLog.Read.All and Group.Read.All (application) | delta | - |
| graph-directory-role-assignments | Microsoft Graph v1.0 | Microsoft Graph RoleManagement.Read.Directory (application) | sweep | - |
| graph-group-owners | Microsoft Graph v1.0 | Microsoft Graph Group.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | visit | - |
| graph-groups | Microsoft Graph v1.0 | Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application) | delta | - |
| graph-licenses | Microsoft Graph v1.0 | Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application) | sweep | - |
| graph-licensing-groups | Microsoft Graph v1.0 | Microsoft Graph Group.Read.All and User.Read.All (application) | sweep | - |
| graph-oauth2-grants | Microsoft Graph v1.0 | Microsoft Graph Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed) | sweep | - |
| graph-places | Microsoft Graph v1.0 | Microsoft Graph Place.Read.All (application) | sweep | - |
| graph-publisher-tenants | Microsoft Graph v1.0 | Microsoft Graph CrossTenantInformation.ReadBasic.All (application) | visit | - |
| graph-report-active-users | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-copilot-usage-user-detail | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-copilot-user-count-summary | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-copilot-user-count-trend | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-m365-app-user-detail | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-mailbox-usage | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-onedrive-usage-account | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-sharepoint-activity-user | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-sharepoint-site-usage | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-teams-team-activity | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-report-teams-user-activity | Microsoft Graph v1.0 | Microsoft Graph Reports.Read.All (application) | sweep | - |
| graph-room-schedule | Microsoft Graph v1.0 | Microsoft Graph Calendars.ReadBasic.All (application) | visit | - |
| graph-service-health | Microsoft Graph v1.0 | Microsoft Graph ServiceHealth.Read.All (application) | sweep | - |
| graph-service-issues | Microsoft Graph v1.0 | Microsoft Graph ServiceHealth.Read.All (application) | sweep | - |
| graph-service-messages | Microsoft Graph v1.0 | Microsoft Graph ServiceMessage.Read.All (application) | sweep | - |
| graph-service-principal-owners | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners | visit | - |
| graph-service-principals | Microsoft Graph v1.0 | Microsoft Graph Application.Read.All (application) | sweep | - |
| graph-site-app-grants | Microsoft Graph v1.0 | Microsoft Graph Sites.FullControl.All (application): a NEW grant on the Microsoft Graph resource (the spo-site-* collectors hold Sites.FullControl.All on the SharePoint resource, a different grant); the only permission Learn lists for reading site permissions; it is full control of ALL sites, even though this feed only reads | visit | - |
| graph-subscriptions | Microsoft Graph v1.0 | Microsoft Graph Organization.Read.All or Directory.Read.All (application) | sweep | - |
| graph-team-channel-members | Microsoft Graph v1.0 | Microsoft Graph ChannelMember.Read.All (application) | visit | - |
| graph-team-channels | Microsoft Graph v1.0 | Microsoft Graph Channel.ReadBasic.All (application) | visit | - |
| graph-team-settings | Microsoft Graph v1.0 | Microsoft Graph TeamSettings.Read.All (application) | visit | - |
| graph-teams | Microsoft Graph v1.0 | Microsoft Graph Team.ReadBasic.All (application) | sweep | - |
| graph-user-auth-methods | Microsoft Graph v1.0 | Microsoft Graph UserAuthenticationMethod.Read.All (application) | visit | - |
| graph-user-employment-dates | Microsoft Graph v1.0 | Microsoft Graph User.Read.All and User-LifeCycleInfo.Read.All (application) | sweep | - |
| graph-user-licenses | Microsoft Graph v1.0 | Microsoft Graph User.Read.All (application) | sweep | - |
| graph-user-signin-activity | Microsoft Graph v1.0 | Microsoft Graph User.Read.All and AuditLog.Read.All (application); the tenant needs Microsoft Entra ID P1 or P2 | sweep | Microsoft Entra ID P1 or P2 |
| graph-users | Microsoft Graph v1.0 | Microsoft Graph User.Read.All (application) | sweep | - |
| powerbi-capacities | Power BI REST (admin) | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group) | sweep | - |
| powerbi-published-to-web | Power BI REST (admin) | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group) | sweep | - |
| powerbi-scan | Power BI REST (admin) | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs and the detailed metadata (tenant settings, through a security group) | sweep | - |
| powerbi-shared-to-org | Power BI REST (admin) | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group) | sweep | - |
| powerbi-workspaces | Power BI REST (admin) | Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting) | sweep | - |
| spo-site-access | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-site-admin | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-site-owners | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-site-preservation-hold | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-site-propertybag | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-site-web | SharePoint REST (/_api) | SharePoint Sites.FullControl.All (application) | visit | - |
| spo-sites | Microsoft Graph v1.0 | Microsoft Graph Sites.Read.All (application) | sweep | - |
<!-- permissions-table:end -->

"Shape": a sweep reads one list and replaces the table; a visit reads one object per item key; a delta reads changes since the last
run. Where a header names alternatives ("or Directory.Read.All"), the administrator grants one; the narrower one is listed first.
A tenant does not need to grant a permission for a collector it does not run (a collector can be disabled, or removed from
`collectors\`).

Test: `tests\Test-SecurityClaims.ps1` P0 to P3, D1.

## 3. Network

**The engine** (`src\`, `collectors\`) contacts these hosts and no others:

| Host | Purpose | Where |
|---|---|---|
| `login.microsoftonline.com` | token endpoint, `POST /<tenant>/oauth2/v2.0/token` | `Get-MggToken` in `src\lib\Mgg.Http.psm1` |
| `graph.microsoft.com` | Microsoft Graph, `/v1.0` base; four collectors use an absolute URL on the same host: two on `/beta` (`graph-app-signin-activity`, `graph-app-token-issues`), two on `/v1.0` (`graph-app-audit-entries`, `graph-app-federated-credentials`) | the `graph` entry of the `$script:Connectors` table in `Mgg.Http.psm1`; the `Get-MggAll` calls in `collectors\graph-app-signin-activity.ps1`, `collectors\graph-app-token-issues.ps1`, `collectors\graph-app-audit-entries.ps1` and `collectors\graph-app-federated-credentials.ps1` |
| `api.powerbi.com` | Power BI REST, `/v1.0/myorg` | the `powerbi` entry of the `$script:Connectors` table in `Mgg.Http.psm1` |
| `<site host>.sharepoint.com` | SharePoint REST (`/_api/...`) of each site collection. The host is the host of the site URL being read; the six collectors accept only `https://<name>.sharepoint.com` URLs (the regex near the top of each) | the `spo` entry of the `$script:Connectors` table in `Mgg.Http.psm1` (scope template `https://{host}/.default`) |
| `<tenant>-admin.sharepoint.com` | the SharePoint admin site, one GET per site (`/_api/SPO.Tenant/sites('<id>')`) in `collectors\spo-site-admin.ps1` only. The host is built from the site host (`contoso.sharepoint.com` and `contoso-my.sharepoint.com` give `contoso-admin.sharepoint.com`); a site host that does not fit, or that does not match the configured `adminHost`, is refused before any call. The token is requested for that host's own scope | `collectors\spo-site-admin.ps1` (the `$hm` match and the `adminHost` check) |
| Exchange Online | the `ExchangeOnlineManagement` PowerShell module (installed by the administrator, never by the product) connects itself. Its hosts are those of Microsoft's module, not named in this code and not verifiable here; Microsoft documents them | `Connect-MggExo` in `src\lib\Mgg.Exo.psm1` |

`analysis.windows.net` appears in the code only as the Power BI token audience (`https://analysis.windows.net/powerbi/api/.default`,
the `powerbi` entry of the `$script:Connectors` table in `Mgg.Http.psm1`); it is a scope string, not an address the engine connects to.

The `login.microsoftonline.com` address is fixed in the code; national clouds (other login hosts) are not supported.

A token is sent only to the host it was issued for: for the graph and powerbi connectors `Resolve-MggUrl` (`Mgg.Http.psm1`)
refuses an absolute URL on any other host, so a next-link that points elsewhere is refused. **The spo connector has no fixed base address**
(`BaseUrl = $null`), so it is pinned differently (fixed): `Resolve-MggUrl` refuses, before any token is requested, a URL whose host is not one of the tenant's SharePoint hosts
(`Get-MggSharePointHost`: `<tenantName>.sharepoint.com`, `<tenantName>-my.sharepoint.com`, `<tenantName>-admin.sharepoint.com`, and the config's `spoHost` and `adminHost` when set).
A config that names none of them (only a test setup) falls back to any `*.sharepoint.com` host. A next-link returned by SharePoint and followed by
`collectors\spo-site-owners.ps1` (its paging loop) is therefore checked as well; the regex inside each SharePoint collector for the site URL remains a second check. It must still be `https`.
Tested by `tests\Test-Http.ps1` (H3).

**The console** listens on `127.0.0.1:<port>` and `localhost:<port>` (default port 8787) and contacts nothing on its own. It does write: the store, its own log, the Set-up state file and, only when the operator confirms (Configuration, or the end of Set up), the config file with a backup; it never edits a collector. It does not call the tenant, with two exceptions that the operator starts with a button of the Set up page: the one sign-in test (step 5: for each API the chosen feeds use, a token request to `login.microsoftonline.com` and one small GET to the service, through `Mgg.Http.psm1` and so under all its rules) and, when the SQLite driver is missing, the restore tool `tools\Restore-Dependencies.ps1` (`api.nuget.org`, after a confirmation). The Set up page has one link, to `entra.microsoft.com` (the app registrations), which the operator's browser opens in a new tab with `rel=noopener noreferrer`; the console never connects to it. It never calls the tenant
and its page loads nothing from another host (the test scans `src\console\index.html` for any other host and the page is served with a
`default-src 'none'` content security policy, `Invoke-Request` in `Start-MggConsole.ps1`, the branch that serves the page).

**Nothing else is contacted.** There is no update check, no telemetry, no error reporting, no license server. `tests\Test-SecurityClaims.ps1`
H1 fails when a file under `src\` or `collectors\` names a host that is not in the test's allow-list (host written with a scheme,
or a domain name written without one), and C2 fails when an HTTP client is used outside `Mgg.Http.psm1`.

**Operator tools** (`tools\`, run by hand, not by the engine):

| Tool | Host | What it does |
|---|---|---|
| `tools\Restore-Dependencies.ps1` (the download in its fetch step) | `api.nuget.org` | downloads five pinned NuGet packages (section 7) over HTTPS into `lib\sqlite`. **Needs internet access once.** Each package is compared with the SHA-512 in `tools\dependency-hashes.json` before anything is extracted; a mismatch or a missing value stops the restore (fixed, section 7). |
| `tools\Import-MggDashboards.ps1` (the Grafana folder and dashboard calls) | `localhost` (default `-BaseUrl http://localhost:3000`) | reads and writes **Grafana** (folders, dashboards) with a service account token read from a file and sent as a Bearer header. It does not touch the tenant. `-BaseUrl` must be `https://`, or `http://` on loopback (`localhost`, `127.0.0.1`, `[::1]`); any other address is refused before a request is made (fixed; `tests\Test-ImportDashboards.ps1`). |

Test: `tests\Test-SecurityClaims.ps1` H1 to H4.

## 4. Authentication and secrets

**How the app signs in.** Client credentials with a certificate: the engine builds a JWT client assertion signed with the certificate's
private key (RS256) and posts it to the token endpoint (`Get-MggToken` in `Mgg.Http.psm1`). There is no user sign-in and no delegated permission. A client secret is an optional alternative (below). For Exchange, the same app id and certificate are handed to `Connect-ExchangeOnline` (`Connect-MggExo` in `Mgg.Exo.psm1`). One
app registration for everything, or one per connector (`connectors.<name>.auth` overrides the top-level `auth`), is supported.

**The certificate** is given in the config as `auth.thumbprint` (searched in `LocalMachine\My` and `CurrentUser\My`, the private key must be
there) or as `auth.pfxPath`. A PFX password is never in the config: the config names an environment variable (`auth.pfxPasswordEnv`)
and the engine reads the variable when it loads the file (`Get-MggCertificate` in `Mgg.Http.psm1`). A PFX is loaded with `EphemeralKeySet` on Windows
and Linux, so no key file is left on the host. For Exchange the password is converted to a `SecureString` in memory for the module call
(`Connect-MggExo` in `Mgg.Exo.psm1`) and not stored.

**Tokens** are held in memory of the runner process only (`$script:Tokens`), for the life of the process. The module writes nothing to disk
and nothing to the console. The `Authorization` header is set in one place (`Invoke-MggApi` in `Mgg.Http.psm1`), a caller-supplied `Authorization`
header is ignored (`Invoke-MggApi`, where the caller's headers are copied), and the variables that held the token and the header are cleared after each call (`Invoke-MggApi`, after the response is read).

**Where configuration lives.** `config\mgg.json` (path given with `-ConfigPath`), copied from `config\mgg.example.json`. It holds the tenant
name, tenant id, application id, certificate thumbprint or path, the name of the password variable, throttling values, and the
database path. The console reads it too; it keeps in memory only what it needs, never the `auth` block (the start-up code of `Start-MggConsole.ps1`: `Initialize-Engine`, then the line that clears `$config`).

**What git ignores** (`.gitignore`): `config\*.json` except the two `.example.json` files, `config\setups\`, `config\setup-tables\`,
`config\exports\`, `exports\`, `store\`, `logs\`, `lib\` (the SQLite driver), `*.db`, `*.db-wal`, `*.db-shm`, `*.lock`, `*.bak`.
`*.pfx` files are git-ignored (fixed), and so are `*.p12`, `*.pem`, `*.key` and `*.cer`, anywhere in the tree: a certificate placed inside the working tree
is not committed by mistake. Keeping it outside the repository is still the better place. The test checks that this sentence agrees with `.gitignore` (S1).

**What reaches a log.** The runner writes one line per event to the console and to `logs\mgg-<yyyymmdd>.log` (UTC date;
`Write-MggLog` in `Invoke-Mgg.ps1`). A line is `<utc> <LEVEL> <event> key=value ...`; each value is cut at 600 characters. By reading the code:

- **Tokens, client assertions, certificate bytes and the PFX password do not reach a log.** The HTTP module writes nothing itself
  (S2), the token request error text is built from the exception message plus at most 300 characters of the error answer of the token
  endpoint (`Get-MggToken` in `Mgg.Http.psm1`, its error branch). Such an answer from Entra names error codes, correlation ids and sometimes the application id or
  certificate thumbprint, never a secret.
- **The query string of a URL no longer reaches the log or the database (fixed).** The error text of a failed HTTP call is `<connector> <status>
  <method> <url>: <message>` (`Get-MggOutcome` in `Mgg.Http.psm1`), where the URL keeps scheme, host and path and loses its **query string** and fragment
  (`$select`, `$filter`, `$skiptoken` of a next-link; `Remove-MggUrlQuery`), and the message holds up to **200 characters** of the server's answer. The same text
  is stored in `Load.Error` and `VisitItem.Error` and shown by the console. A server answer that quoted request content would be logged
  too; a bearer token is not in the request URL or the answer by construction of the calls, but this was not tested against a tenant.
- Visit feeds log the **item key** with each item error (`Invoke-MggVisitFeed` in `Invoke-Mgg.ps1`, the `item-error` and `throttle` log lines): that is a user object id, a service principal id, a site URL
  or a user principal name (mailbox collectors key on `UserPrincipalName`). Logs therefore hold personal data; treat them like the database.
- The start line records the config path, database path and tenant name (the `start` log line in the main body of `Invoke-Mgg.ps1`). An unreadable PFX is reported with its path.

The console masks every value of the `auth` blocks (and the password read from the environment) in everything it sends
(`Add-Secrets`, `Add-SecretNamedValues` and `Hide-Secrets` in `Start-MggConsole.ps1`), and shows settings whose name looks like a secret as `[hidden]` (`Hide-SettingValues` and `Hide-ConfigValues`). It masks values of six
characters or more; it does not mask URLs or user names.

Test: `tests\Test-SecurityClaims.ps1` S1 to S3.

### Sealed secrets

Some connectors may need a secret that is not a certificate (a service account password, a client secret). The rule: such a value is never in
a config file in plain text. It is sealed with the certificate the engine signs in with (`src\lib\Mgg.Seal.psm1`, tool
`tools\Protect-MggSecret.ps1`) and only the holder of that certificate's private key on this machine can open it. Today the one secret the engine opens is the optional client secret of a sign-in block (see "Sign-in with a client secret" below): `Get-MggToken` in `src\lib\Mgg.Http.psm1` is the only caller of `Get-MggClientSecretForm`, and it does so for the connectors `graph` and `powerbi` and for the default block. For `spo` it throws before any secret is opened, and `Connect-MggExo` (`src\lib\Mgg.Exo.psm1`) throws for Exchange: both need a certificate. No other connector reads a sealed secret.

**How it works.** The sign-in key is usually signing-only and not exportable, so the value cannot be encrypted to the certificate. Instead the
key is derived from a signature: an RSA PKCS#1 v1.5 SHA-256 signature is deterministic. A random 16-byte salt is signed (`mgg-seal-v1|<thumbprint>|<salt>`),
HKDF-SHA256 turns the signature and the salt into a 256-bit key, and AES-256-GCM encrypts the value with the setting name as associated data. The
result is one text: `mggseal:v1:<thumbprint>:<salt>:<nonce>:<tag>:<ciphertext>`. A sealed value does not open under another setting name,
another certificate, or after any change of the text.

**What it protects against.** A copied config file, a backup of the config folder, a repository leak: the text is useless without the private
key, which stays on the host.

**What it does not protect against.** An administrator on the host, or any code running as the account that can use the certificate's private
key: such code can ask the key to sign and so open every sealed value. The engine's own sign-in has the same exposure. The secret is also in memory while a connector uses it, and this is exactly how: `Get-MggClientSecretForm` (`Mgg.Http.psm1`) opens the sealed value into a `SecureString`, copies its characters once into a `char[]`, encodes them as UTF-8 bytes and writes them percent-encoded into the form body of the token request, which is a `byte[]` (so MGG never makes a .NET string of the secret on a successful sign-in). The `char[]`, the UTF-8 bytes and the work buffer are overwritten with zeros before that function returns, and `Get-MggToken` overwrites the form bytes as soon as the request has returned (in a `finally`). What is **not** true and is not claimed: the plain text exists in memory for the length of one token request (seconds, repeated at each token renewal, about hourly), the unmanaged copy made by the `SecureString` conversion is freed but its release is not a guaranteed wipe by .NET, and the HTTP stack copies the request body while it sends it, copies that MGG cannot clear. On a failed token request only, to scrub a service that echoed the secret back bare, one string of the secret is made for the length of the error-text scrub (`Get-MggClientSecretScrubText`) and dropped. Code running as the same account can read the process memory anyway (see above). The secret is never written to a log, an error text, the store or the console.

**The determinism assumption, and the check.** The scheme needs the key to give the same signature for the same input. RSA PKCS#1 v1.5 does; RSA-PSS and ECDSA do not.
Sealing and opening therefore sign twice and compare; if the two signatures differ (a provider with randomised padding) the operation is refused with
a clear error. A certificate with an ECDSA key is refused too. A hardware key that signs differently under load would fail the check, not seal wrongly.

**Rotation.** A new sign-in certificate means sealing again: every sealed value is tied to one thumbprint. Seal with the new certificate, replace
the texts, then retire the old certificate.

**Config.** A setting may be sealed text; `Resolve-MggSecretSetting` opens it. A plain-text value is refused unless the config says
`"allowPlainSecrets": true` (default false; for tests only).

Tests: `tests\Test-Seal.ps1` (round trip, wrong name, wrong certificate, damaged text, unknown version, missing certificate, no private key, ECDSA,
no value in any error text, the tool's three input ways); `tests\Test-SecurityClaims.ps1` Z1 and Z2 (no plain secret in a tracked example config).

### Sign-in with a client secret (alternative to the certificate)

The engine can sign in with the OAuth2 client-credentials flow and a client secret instead of a certificate, for the default `auth` block
and for a connector that has its own `auth` block (graph, spo, powerbi; Exchange Online app-only needs a certificate and refuses a secret).
An `auth` block names exactly one method: `thumbprint` or `pfxPath` (a certificate), or `clientSecret`. Zero or two is a config error.

- **At rest** the secret is sealed text (`mggseal:v1:...`, see Sealed secrets) under the setting name `auth.clientSecret` or
  `connectors.<name>.auth.clientSecret`. A plain value is refused unless `allowPlainSecrets` is true (tests only).
- **Which certificate opens it** is the one the sealed text names; the optional `sealCert` must match it. That certificate stays on the
  host, opens the secret in memory, and is not sent to Microsoft.
- **In memory** the opened secret exists for one token request and is then dropped; the token cache and the kept config never hold it. Error
  texts of a failed token request pass through a mask (`Hide-MggSecretText`: sealed text, `client_secret` values, the secret itself), so a
  token endpoint that echoes the request cannot put it into a log, an outcome or the console.

**A certificate is still preferred, and the risk is real.** A secret is a string: whoever can run code as the engine's account can open it
(the same exposure as every sealed value), and a secret that was ever typed, pasted or shown on a screen can be copied and used from any
machine, with no private key to protect. A certificate's private key (non-exportable) cannot be taken off the host. Use a secret only
where a certificate cannot be used (for example an app registration that holds one low-risk read permission), give it a short lifetime
in Entra ID, and rotate it by sealing the new value and replacing the text.

Tests: `tests\Test-ClientSecret.ps1` (`X1`: Exchange refuses a secret; `X2`: SharePoint refuses an inherited secret. A secret placed in `connectors.spo.auth` itself reaches the same check in `Get-MggToken` and has no test of its own); `tests\Test-SecurityClaims.ps1` Z3 and Z4.

## 5. Data at rest

| What | Where | Holds | Removal |
|---|---|---|---|
| The store | the SQLite file named by `database` in the config (example: `..\data\mgg.db`), with `<file>-wal` and `<file>-shm` while open | everything collected, the load ledger, visit item state, console settings, runner record | stop the runner and the console, delete the three files |
| HTTP record | table `HttpMinute` inside the store (and the views `Http_*` over it) | per minute, connector, API host name, feed and load: how many calls, how many were answered with which class of status, seconds waited by cause, time to answer, and the throttle signals the service sent (highest limit percentage, lowest remaining quota, the scope of the last throttle trimmed to two known words). **No URL, no query string, no item key, no user, site or group name or id, no token, no header value other than those numbers and the trimmed words** (`tests\Test-Throttle.ps1` feeds adversarial URLs and headers and searches every stored column for them). Kept for `runner.httpKeepDays` (default `runner.keepDays`) | removed with the store; older rows are deleted once a day |
| Kept results | tables inside the store, and while one is being built a scratch file `<database>.kept-<Name>` next to it | the result of a report view, so the same data as the store | the scratch file is deleted when the build ends, also after a failure; a file left by a killed process is deleted at the next build, or delete it by hand |
| The lock | `<database>.lock` | nothing (an empty file held open by the runner for single-instance control) | delete with the store |
| Logs | `paths.logs` (default `logs\`), `mgg-<yyyymmdd>.log` | events, counts, error texts with URLs, item keys (section 4) | delete the files. **The product never deletes old logs.** |
| Exports | `config\exports\` or `paths.exports`, or the `-OutFile` given | CSV of any view or table, UTF-8, plain text (`src\Export-MggView.ps1`) | delete the files |
| Publisher output | the folder in the `publish` settings (reference publisher `publishers\csv.psm1`) | CSV of every complete load | delete the folder |
| Customer setup files | `config\setups\`, `config\setup-tables\`, `config\dimension-rules.json` | your own CSV and rules; read by the engine, loaded into the store | yours |

**Personal data held.** User principal names, display names, mail addresses, job titles, departments, manager, employee ids and the
fifteen on-premises extension attributes (`Entra_User`); group membership; licence assignments; last sign-in times of users and
applications; for every enabled member user the **authentication methods**: the type and creation date of each method (`Entra_UserAuthMethod`; no phone number, e-mail address or method object); mailbox properties, mailbox, folder and recipient permissions, mailbox sizes and
last activity; site owners and administrators; **the people and groups that hold a role on each site (root web): login name, display name and e-mail address of every user, guest, group and claim, one row per principal and role, and the members of each SharePoint site group (`Spo_SiteRoleAssignment`, `Spo_SiteGroupMember`)**; the **tenant-administration properties of each site (`Spo_SiteAdmin`), including the whole answer as JSON, which also carries the primary owner's login name and e-mail address**; group owners; Power BI workspace metadata; **for each item published to the web or shared by a link with the whole organisation, the owner of the link (identifier, directory id, display name, mail, principal type: `PowerBi_PublishedToWeb`, `PowerBi_SharedToOrg`), and for each scanned Power BI workspace the people and groups with a role on it (identifier, directory id, display name, mail, principal type, access right: `PowerBi_ScanWorkspaceUser`), the owner of each dataset and the sensitivity label id of reports; no list of what a person opened**. For room mailboxes only: when a room was
busy (one character per half hour) and its working hours, without subject, organiser or attendees. For the Preservation Hold library
of each site: per held item the file extension, sizes, version, dates and retention label, **never a file name, a path or a person**.
**No collector reads the content of mail, files or chats, or the subject, body or attendees of a calendar event:** the endpoints are
those in the table of section 2.

**Encryption at rest: none by the product.** The SQLite file, the logs and the exports are plain files. Protection is the file system:
put them on an encrypted volume and restrict the folder to the account that runs the product. The SQLite driver in use is the plain
build (no SQLCipher).

**Retention.** `runner.keepDays` (default 30) deletes the rows of superseded loads that no current view shows (`Remove-MggOldLoads`,
src\lib\providers\Mgg.Store.Sqlite.psm1); the current content of every table stays until you delete it. Ledger rows stay. The SQLite file is not
vacuumed or overwritten on delete, so the file can still hold deleted rows until it is reused; to remove data with certainty, delete the file.

**To delete everything:** stop the runner (`Ctrl+C` or the console's stop) and the console, delete the store files, logs, exports and any
publisher output.

## 6. No telemetry, no code download at run time

Searched in `src\` and `collectors\` (comments excluded, parsed with the PowerShell language parser, not by text only):
`Invoke-WebRequest`, `Invoke-RestMethod`, `HttpClient`, `WebClient`, `Install-Module`, `Save-Module`, `Install-Package`, `Install-Script`,
`Invoke-Expression`, `iex`, `Start-BitsTransfer`, `Invoke-Command`, `DownloadString`/`DownloadFile`, sockets, mail clients.

| Hit | Classification |
|---|---|
| `Invoke-RestMethod` in `Get-MggToken` (`src\lib\Mgg.Http.psm1`) | token request, section 3 |
| `Invoke-WebRequest` in `Invoke-MggApi` (`src\lib\Mgg.Http.psm1`) | the one API call, GET only |
| `Invoke-Expression`, `iex` in `Assert-MggExoReadOnly` (`src\lib\Mgg.Exo.psm1`) | **not a call**: the names appear in a comment and in the list of commands the Exchange guard refuses |
| `Install-Module`, `Save-Module` | no hit. The Exchange module is required to be installed by the administrator (`Connect-MggExo` in `Mgg.Exo.psm1` throws if it is missing) |
| `[scriptblock]::Create` in `Invoke-MggCollectorItem` (`src\lib\Mgg.Collector.psm1`) | compiles the text of a local collector file; not remote text. This is why collector files are code (section 1) |
| `Import-Module` `Import-MggStoreProviderModule` in `src\lib\Mgg.Store.psm1` | loads the **store provider** module: the built-in SQLite provider (`src\lib\providers\Mgg.Store.Sqlite.psm1`), or, when the config has `store.providerPath`, the module file named there. Like a publisher it is a local file the operator chose; it runs with the runner's rights and holds the store connection, so it may do anything, including network access (a provider for a networked database does network access by design). It is loaded with `-Scope Local` and called through its module object, so its functions are never visible to the engine and cannot shadow it; a module named like one of the engine's modules is refused; one that does not export every name of the store contract (`src\lib\Mgg.StoreContract.psd1`) stops the run with exit 2. `store.settings` is opaque to the engine and is never logged (the start line names the provider only). Nothing is configured by default: without a `store` block the engine loads its own SQLite provider. The two other `Import-Module` calls in the store (at the top of `Mgg.Store.psm1` and of `Mgg.Store.Sqlite.psm1`) load `src\lib\Mgg.StoreCommon.psm1` of the repository itself. |
| `Import-Module` `Import-MggProviderModule` in `src\lib\Mgg.Publish.psm1` | loads the publisher module file named in the config (`publish.provider`), a local file the operator chose; it runs with the runner's rights and may do anything, including network access. No publisher is configured by default |
| `Add-Type` `Initialize-MggRowStream` in `src\lib\Mgg.Publish.psm1`, `Initialize-MggRowWriter` in `src\lib\Mgg.RowWriter.psm1`, `Initialize-MggDriver` in `src\lib\providers\Mgg.Store.Sqlite.psm1` | compiles a fixed C# row-stream class and a fixed C# CSV row writer from text in the source (no binary is stored in the repository, no text from outside is ever compiled; `MGG_ROW_WRITER=powershell` turns the compiled writer off); loads the SQLite driver DLLs from `lib\sqlite` |
| `Start-Process` `src\Start-MggConsole.ps1` (`Start-Runner`, `Start-KeptRefresh`, and the browser at start) | starts `pwsh` with the runner script and the console's own config path (fixed arguments plus `-Loop` or not); starts `pwsh` with `src\Install-MggReport.ps1`, the console's config path, a report name that is one of the pack folders found in `reports\`, and `-RefreshKept` (one at a time; its output goes to a temporary file that is read and deleted); opens the default browser on the loopback address |
| `Invoke-RestMethod` `tools\Import-MggDashboards.ps1`, `Invoke-WebRequest` in the fetch step of `tools\Restore-Dependencies.ps1` | operator tools, section 3 |

There is no telemetry, analytics, crash reporting or update check; none of the hosts in section 3 is an address of the authors.
The product does not install anything: the SQLite driver is downloaded by the operator with `tools\Restore-Dependencies.ps1`
before first use and nothing is downloaded after that.

Tests: `tests\Test-SecurityClaims.ps1` C1 to C4 (banned commands, HTTP client confined to `Mgg.Http.psm1`, script blocks made from text only in
`Mgg.Collector.psm1`).

## 7. Dependencies

The engine uses no PowerShell module from the gallery. Third-party code:

| Package | Version | Source | Used for |
|---|---|---|---|
| microsoft.data.sqlite.core | 8.0.11 | nuget.org | SQLite access (`Microsoft.Data.Sqlite.dll`) |
| sqlitepclraw.core | 2.1.10 | nuget.org | SQLite provider core |
| sqlitepclraw.provider.e_sqlite3 | 2.1.10 | nuget.org | provider |
| sqlitepclraw.bundle_e_sqlite3 | 2.1.10 | nuget.org | `SQLitePCLRaw.batteries_v2.dll` |
| sqlitepclraw.lib.e_sqlite3 | 2.1.10 | nuget.org | the native `e_sqlite3` library of the platform (`runtimes/<rid>/native`) |

The versions are pinned in the `$files` table of `tools\Restore-Dependencies.ps1`; the files land in `lib\sqlite` (not committed; `lib\` is git-ignored).
**Each downloaded package is checked (fixed):** `tools\Restore-Dependencies.ps1` computes the SHA-512 of every nupkg and compares it with the value stored in
`tools\dependency-hashes.json` (key `<id>/<version>`) before it extracts anything; a different hash, or a package with no stored hash, stops the restore and writes nothing to `lib\sqlite`
(fail closed). `-RecordHashes` downloads the pinned packages and writes the file, to be used when a version changes and the values then checked against a source you trust.
No signature of the packages is checked. The protection is also HTTPS to `api.nuget.org` and the exact version in the URL. An assessor who needs more should compare the five files in `lib\sqlite` with the same packages
from a source they trust (the file versions on disk are 8.0.1124 for `Microsoft.Data.Sqlite.dll` and 2.1.10 for the SQLitePCLRaw
assemblies).

Other software the product runs with and does not ship: PowerShell 7, and for the Exchange collectors the Microsoft
`ExchangeOnlineManagement` module installed by the administrator. Grafana (dashboards in `reports\*\grafana\`) is operated by you.

Test: `tests\Test-SecurityClaims.ps1` C4.

## 8. The local console

`src\Start-MggConsole.ps1`, described for users in `docs\console.md`. It is started by hand.

- **Pipeline routes.** `GET /api/pipeline`, `/api/pipeline/runs` and `/api/pipeline/table` only read the store, the files of the report packs (`reports\<pack>\views.sql`, `landing-tables.txt`, `grafana\*.json`) and the load ledger. They follow the same rules as every route (loopback peer, Host header, GET and POST only, secrets hidden in the answer). The Run buttons on the page use the existing token-protected `POST /api/feeds/<name>/run`. `grafana.baseUrl` (http or https, no credentials, query or fragment, checked at start) is only used to write links for the browser, which open with `rel=noopener noreferrer`; the console never connects to it.
- **Bind address.** `http://127.0.0.1:<port>/` and `http://localhost:<port>/` only (the main block of `Start-MggConsole.ps1`, where the listener prefixes are added), default port **8787**
  (parameter `-Port`). There is no parameter to bind another address. Test `L1` fails if a prefix other than these two is added or a
  wildcard appears.
- **Who may talk to it.** A request is refused (403) unless the peer address is loopback (`Invoke-Request` in `Start-MggConsole.ps1`), the `Host` header is exactly
  `127.0.0.1:<port>` or `localhost:<port>` (the Host check in `Invoke-Request`; this defeats DNS rebinding), and, if an `Origin` header is sent, it is one of
  the same two origins (the Origin check in `Invoke-Request`). Only GET and POST are used (the method check in `Invoke-Request`).
- **Authentication: none for users.** There are no accounts and no roles. State-changing requests are POSTs and must carry
  `X-Mgg-Token`, a random 256-bit value made at start and written into the page (the `$script:Token` assignment in the main part of `Start-MggConsole.ps1`, and the page branch and the POST check in `Invoke-Request`; compared in constant time).
- **GET needs no token.** Every GET answers any local process that sends the right `Host` header: status, feed state, load errors
  (with the URLs of section 4), visit item keys (user and site identifiers), setup rows, and the tail of today's log (`/api/log`, up to
  2000 lines). The page itself, **which contains the POST token**, is also a GET. So **any process or any user logged on to the same host
  can read all of this and can then use every POST action**. Loopback keeps other computers out; it does not separate users on one
  computer. `docs\console.md` says this too. Run the console only on a host where everyone who can log on may do that, or stop it when done.
- **What it can do.** Read: status, feeds, loads, items, setup, log tail. Change (all in the SQLite file, none in the tenant): enable or
  disable a feed, set its cadence, store feed settings, add or enable a setup row (property bag key to column name), ask for a run, cancel a
  run request, requeue failed or parked visit items, clear a delta feed's state, **exclude or include a host** and write its note (the `Host`
  table of the store: the runner on an excluded host collects nothing), **refresh the kept results of a report pack** (a child process of
  `Install-MggReport.ps1 -RefreshKept` for a pack that exists, one at a time), and **start the runner** (`pwsh -NoProfile -File
  src\Invoke-Mgg.ps1 -ConfigPath <the console's config>`, once or loop, `Start-Runner`) and ask it to stop. Starting the runner makes API calls to
  the tenant, read-only like any run. The only arguments a request can influence are the mode (`once` or `loop`); the feed `uri` setting may be changed for
  header-only collectors and is restricted to a relative path or an https address on the connector's own host (`Assert-UriSetting`).
- **Set up (the first-start pages, `docs\console.md`, "Set up").** With no config (or none with a tenant and a sign-in) the console starts in Set up mode: no store is opened and every route except `/api/wizard/*` answers 409, the state-changing ones too (test `N1`). The Set up routes are POSTs with the same token, loopback, Host and Origin checks as every other route, and every value is validated on the server (GUIDs, tenant name, paths, numbers, the pack names against the packs that exist); an error text never repeats the value. **What Set up can do:** (1) **create one self-signed certificate** in `CurrentUser\My` (`LocalMachine\My` when the console runs elevated), RSA 3072, key **not exportable**, for signing, two years, and write its **public part** as a `.cer` file next to the config (`Export-Certificate -Type CERT`, then checked to hold no private key); choosing an existing certificate may also write its public part. Nothing exports a private key; the tests make a certificate of their own and remove it. (2) **Write the config** with `Save-ConfigTree` (the same validated, backed-up, atomic write as the Configuration page), after the engine's own checks (`Initialize-MggHttp`, `Resolve-MggStoreConfig`); it sets `auth.tenantId`, `auth.clientId`, `auth.thumbprint` and the profile and pacing of the three HTTP connectors, and sets `tenantName`, the store and the numbers only when they are absent; a config that already works needs an explicit confirmation to be written again. Like the Configuration page this lets anyone with the token repoint the engine to another application or certificate, and Set up adds the tenant id and, on a config that has none, the tenant name and the store path to what the console can write (the remaining risk is the one named above, no different in kind). (3) **One sign-in test**, only when the button is pressed: no write, GET only, `Invoke-MggApi` of `Mgg.Http.psm1` (test `N2`); Exchange is never called (the page says whether the module is installed). (4) **Run the restore tool** `tools\Restore-Dependencies.ps1` as a child process, only after a confirmation (section 3 and 7 describe what it downloads and that it checks no signature). (5) **Install the chosen report packs** (`Install-MggReport.ps1 -Report <pack>`, views only) and **start the runner once** with `-Feed <chosen feeds> -MaxItems <n>` on request; the arguments the request can influence are only the item limit (1 to 1000). (6) **Write a small state file** `<config>.setup-state.json` (names, ids, choices: no password, secret, token or private key). The tenant id, application id and every thumbprint reach the page masked, are added to the values `Hide-Secrets` hides as soon as they are given, and are never logged unmasked (tests `N4` and `C1` of `tests\Test-Setup.ps1`).
- **What Set up cannot do.** It cannot write to the tenant, create or change the Entra application, upload the certificate, grant consent or assign an Exchange role (the page tells the operator to do each in Entra); cannot export or show a private key or a full thumbprint, application id or tenant id; cannot make a certificate that can be exported; cannot send anything but the sign-in test and the restore download; cannot change the tenant name, the store or the numbers of a config that already works (it sets them only when absent); cannot create a scheduled task or a service; cannot run before the token is presented, and while no config exists no other state-changing route answers.
- **What it can do to the config (Configuration page).** Change a short list of keys of the config file (`Resolve-ConfigEdit` in `Start-MggConsole.ps1`
  is the list: runner numbers, `console.hungAfterHours`, `hosts.allowed`, `grafana.baseUrl`, the application id and thumbprint of the default sign-in and
  of a connector, `store.provider`, `store.providerPath`, `store.settings.<name>`) and **seal a secret** (`POST /api/config/seal`). **This is a change from what the
  console could do before, and it matters:** the application id, the certificate and the store provider are the engine's identity and its data. Anyone who
  reaches the loopback port and has the token (the page contains it) can repoint the engine to another application registration, to another certificate that is
  installed on the machine, or to another store provider module (a local `.psm1` file, which the runner then loads and runs with its rights), and can seal a
  value of their choosing under a secret-named setting. The next runner start uses the new settings. **Protections:** every such request is a POST with the token,
  loopback peer, Host and Origin checks as for all routes; the keys are an explicit list and everything else is refused; values are validated (GUID, 40 hex digits,
  number ranges, a host name pattern, the `grafana.baseUrl` rule); a thumbprint is accepted only if the certificate is in `LocalMachine\My` or
  `CurrentUser\My` and has a private key, a provider path only if the file exists and ends in `.psm1` (it is not loaded by the console), a store setting that
  is named like a secret or that looks like a connection string with a password is refused (it has to be sealed); sign-in and store changes need an explicit
  confirmation and a list `hosts.allowed` that leaves out the console's own host does too; the store part is also checked as a whole with the engine's own
  rule (`Resolve-MggStoreConfig`); every change keeps a timestamped backup of the config next to it (the newest 10) and is written atomically (temporary file,
  rename); keys it does not know are kept; every change is one line in the console log and today's log file (identifiers masked, never a secret or the
  token). **The remaining risk is the one above:** the token is not a user. There is no confirmation that a human sat there, and the backups only help
  afterwards. Run the console where everyone who can log on may change the engine's settings, or stop it when done.
- **What the page and the API never show.** Application ids, tenant ids and thumbprints only masked to their last 4 characters; secret values, sealed
  text and pfx paths never. `Hide-Secrets` hides every value of the `auth` blocks, every value under a key named like a secret anywhere in the config, a
  password from the environment, every value the console wrote into the config after it started, sealed text, and any run of 40 hexadecimal characters,
  in every answer, log line and error text. The secret form is posted once, sealed with `Protect-MggSecret` (the sign-in certificate), the config gets
  the sealed text; the value is held in a `SecureString` that is disposed, is not logged and is not returned. Whether a sealed value opens is tested with
  `Unprotect-MggSecret` and the result is discarded at once (only yes or no is returned).
- **What it cannot do.** Edit a collector, delete data, drop tables, create tasks or services, change `database`, `paths`, the tenant name or any key not in the list (Set up writes them once, when the config has none).
- **Cross-site request forgery.** A web page in the user's browser cannot POST without the token (it cannot read the token: the
  `Origin` and `Host` checks, no CORS headers, and `connect-src 'self'` and `frame-ancestors 'none'` in the content security policy,
  `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, `Cache-Control: no-store`).
- **Weaknesses.** The token travels over plain HTTP on the loopback interface; if another local process already holds the port, the
  console fails to start (exit code 2), and a user who opens the address anyway would reach that process;
  the error path writes the exception message of unexpected failures to the console's standard error (`Invoke-Request`, the `catch` branch). The console writes one line
  per POST or error on its standard output, and one line **per change** (`INFO console <what> key=value`, names and facts, never a secret or a
  token; the line passes through `Hide-Secrets`) to its standard output and to today's log file, so that the Log page shows what was changed from the console.
- **Hosts.** The exclusion of a host is an operator setting held in the store, like a feed's `Enabled`: it stops collection on that host but protects
  nothing (a process on the host can still read the store, and anyone with the config can remove the exclusion with SQL). `hosts.allowed` in the config
  is a plain list of names that the runner checks against its own machine name at start (exit 4); the machine name is not a credential, and the list
  is a guard against starting the runner on the wrong machine, not an access control.

- **Test-only start parameters.** `-RunnerScript` (a script started instead of the runner), `-RestoreScript` (a script started instead of the restore tool) and `-HttpFake` (a script that is dot-sourced into the console at start, so it runs with all of the console's rights) exist for tests and screenshots. The console **refuses to start (exit 2) when any of them is given unless `-TestHooks` is given too or the environment variable `MGG_CONSOLE_TEST_HOOKS` is `1`**; the check is the first thing the script does after its parameters, before any of them is used. They are parameters of the process, read once at start: no route, header or request body reads or changes them (`$TestHooks`, `$RunnerScript`, `$RestoreScript` and `$HttpFake` are used in no request handler except the two that start the runner and the restore tool). Whoever can start the process with those parameters can already run any script as the same user. Test `T1` to `T4` of `tests\Test-SecurityClaims.ps1` check the refusal (it starts the console with `-HttpFake` and no switch: exit 2, the script is not run), its position before the first use, and that nothing assigns them.

Tests: `tests\Test-SecurityClaims.ps1` L1, L2 (static); `tests\Test-Console.ps1` runs the console on a free loopback port and checks
the peer, Host, Origin and token behaviour.

## 9. Known limits and open items

1. **`Sites.FullControl.All`** is declared by `spo-site-owners`, `spo-site-propertybag`, `spo-site-web`, `spo-site-preservation-hold`, `spo-site-admin` and `spo-site-access` (the last two are the exposure feeds). It is broader than the use (GET
   only). **By design, an accepted risk:** reading owners, roles and permissions of a site through SharePoint REST as an app requires full
   control according to Microsoft's documentation, and the author's own test with `Sites.Manage.All` confirmed that the narrower
   permission is not enough. A tenant that does not accept the risk leaves these six feeds out; nothing else in the product depends on
   them, and no other collector asks for more than read access.
2. **Console GET without a token** (section 8). **By design in this version:** the console is a convenience for a single operator on
   a host only that operator uses. On a shared host, do not start it; the runner, the report installer and the exports work without it.
   A possible later change: require the token for GET `/api/*` and serve the page without embedding the POST token.
3. **Log lines and `Error` columns hold item keys** (section 4). The query string of request URLs is **fixed**: it is removed from the error text (host and path stay). Still open, proposed:
   log item keys only as a count unless a flag asks for them.
4. **The spo connector did not pin a host: fixed.** `Resolve-MggUrl` now requires the host to be one of the tenant's SharePoint hosts (section 3, `Get-MggSharePointHost`).
5. **`Restore-Dependencies.ps1` did not verify what it downloads: fixed.** It compares a SHA-512 of each nupkg with `tools\dependency-hashes.json` before extracting and refuses on a mismatch or a missing value (section 7). `-RecordHashes` writes the file.
6. **`*.pfx`, `*.p12`, `*.pem`, `*.key` were not git-ignored: fixed.** `.gitignore` now has `*.pfx`, `*.p12`, `*.pem`, `*.key` and `*.cer`.
7. **`Import-MggDashboards.ps1 -BaseUrl` accepted `http://` to a remote host: fixed.** It refuses anything but `https://` or `http://` on loopback, before a request is made.
8. **No encryption at rest** (section 5).
9. **Beta endpoints are used**: `graph-app-signin-activity` calls `https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities` and `graph-app-token-issues` calls `https://graph.microsoft.com/beta/auditLogs/signIns` (service principal and managed identity events only, aggregated per day; no user, IP address or location is requested). Microsoft does not support beta
   for production; property names and behaviour can change without notice. It is a read call. The collector can be disabled or removed.
10. **Entra ID P1 or P2** is needed for the sign-in collectors (`graph-app-signin-activity`, `graph-app-token-issues`, `graph-user-signin-activity`) (table in section 2); without it Graph is expected to refuse the call and the feed to fail (not verified on a tenant).
11. **Sovereign clouds are not supported** (the token endpoint host is fixed).
12. **Collector files, publisher modules and store provider modules are code** run with the runner's rights (sections 1 and 6). Protect `collectors\`, the publisher file, the store provider file (`store.providerPath`) and the config with file
    permissions; there is no signature check. A store provider also sees every row the engine writes and every setting in `store.settings`: keep a secret out of the config file (a provider reads a password from an environment variable) and out of `store.settings`.
13. **`VERIFY ON TENANT` markers.** The collectors were written from Microsoft documentation and checked offline against faked answers, not against a tenant. The markers
    are about the shape of answers (property names, status codes for missing objects, paging), not about permissions. The ones with a security flavour: `exo-calendar-processing.ps1` (the `VERIFY ON TENANT` comment above the `Get-CalendarProcessing` call)
    (is `Get-CalendarProcessing` available to an app with only the view-only role), `graph-user-auth-methods.ps1` (its two `VERIFY ON TENANT` comments) (what a guest or a deleted user answers),
    `graph-application-owners.ps1` (its `VERIFY ON TENANT` comment) and `graph-service-principal-owners.ps1` (its `VERIFY ON TENANT` comment) (`$select` on a mixed owner collection), `Get-MggAll` in `Mgg.Http.psm1` (its `VERIFY ON TENANT` comment; delta link placement). Run each
    collector once on a test tenant before relying on it in production.
15. **Two optional feeds read audit logs** (`graph-app-token-issues`, `graph-app-audit-entries`; both need `AuditLog.Read.All`, read-only). `graph-app-token-issues` keeps no single sign-in event, no user name, no IP address and no location: it aggregates service principal and managed identity sign-ins per day while reading (docs\collectors\graph-app-token-issues.md). `graph-app-audit-entries` lands what was done to which application and the kind of actor (person, application or none; for an application, which one), never the person who acted: no id, name, sign-in name, IP address, browser or location of an initiator (test `A5b` to `A5d` of `tests\Test-AppFeedCollectors.ps1`). Its tables `Entra_AppAuditEntry` and `Entra_AppAuditProperty` still hold old and new values of application properties and the names of the targets (an owner who was added is a target): they belong under the same access rules as the store itself (docs\collectors\graph-app-audit-entries.md). Property values whose name looks like a key or secret are replaced by `[not stored]`; the audit log is not expected to hold a credential value, the guard is a second line.
14. The working tree of a development machine may hold a real deployment (`config\*.json`, `store\`, `logs\`); all are git-ignored. Review `git status` before publishing.

## 10. Verify these claims yourself

```
pwsh -NoProfile -File tests\Test-SecurityClaims.ps1          # every claim above that can be checked statically; exit code = failures
pwsh -NoProfile -File tests\Test-SecurityClaims.ps1 -PrintTable   # the permissions table as the headers produce it
pwsh -NoProfile -File tests\Test-Http.ps1                     # a non-GET call is refused with zero HTTP calls (H9); host pin (H3), token handling
pwsh -NoProfile -File tests\Test-Collectors.ps1               # G2: collectors use no -Method, -Body, -ReadPost (but the getSchedule and the getInfo call)
pwsh -NoProfile -File tests\Test-Exo.ps1                      # the Exchange read-only guard
pwsh -NoProfile -File tests\Test-Console.ps1                  # the console against a temporary deployment on loopback
```

None of these tests contacts a tenant or the internet. `Test-SecurityClaims.ps1` fails when: a collector header names a permission that is not a
read permission (other than the three named exceptions), or names a permission that reads the content of mail, calendar events, chats, channel messages, notes, contacts, meetings or files (`P4`; `Calendars.ReadBasic.All` is the named exception); a file under `src\` or `collectors\` names a host outside the allow-list kept in the test;
`Invoke-Expression`, `iex`, `Install-Module`, `Save-Module` or another download or install command appears; a collector calls anything but
`Get-*`, `*-Mgg*`, its own functions and a few utilities, or uses a method, a body or a write verb (other than the two allow-listed read-only POSTs); the console is made to bind to anything but loopback;
or this document's permissions table differs from the collector headers.

Greps for your own check (run in the repository root; PowerShell shown):

```
Select-String -Path src\*,src\lib\*,collectors\* -Pattern 'Invoke-WebRequest|Invoke-RestMethod|HttpClient|WebClient|Start-BitsTransfer'
Select-String -Path src\*,src\lib\*,collectors\* -Pattern 'Invoke-Expression|\biex\b|Install-Module|Save-Module|Install-Package'
Select-String -Path collectors\* -Pattern '-Method|-Body|-ReadPost|\b(POST|PATCH|PUT|DELETE)\b|\b(Set|New|Remove|Add)-(EXO|Mg[^g]|Mailbox)'
Select-String -Path src\*,src\lib\*,collectors\* -Pattern 'https?://'
Select-String -Path src\Start-MggConsole.ps1 -Pattern 'Prefixes\.Add|IsLoopback|X-Mgg-Token'
Select-String -Path collectors\* -Pattern '^permissions:'
```