# The Power BI admin feeds: `powerbi-published-to-web`, `powerbi-shared-to-org`, `powerbi-scan`, `powerbi-capacities`

Four feeds on the `powerbi` connector that answer one question: what is shared beyond its workspace, who stands behind the link, and who owns the workspace it sits in. They have been tested offline only (`tests\Test-PowerBiCollectors.ps1`, with faked answers) and have not run on a tenant; every open `VERIFY ON TENANT` mark is listed at the end. The report that reads them is the `powerbi` pack ([reports.md](../reports.md)); what it shows is in [what-you-get.md](../what-you-get.md).

| | published-to-web | shared-to-org | scan | capacities |
|---|---|---|---|---|
| Shape | sweep, daily | sweep, daily | sweep, daily | sweep, daily |
| File | [collectors\powerbi-published-to-web.ps1](../../collectors/powerbi-published-to-web.ps1) | [collectors\powerbi-shared-to-org.ps1](../../collectors/powerbi-shared-to-org.ps1) | [collectors\powerbi-scan.ps1](../../collectors/powerbi-scan.ps1) | [collectors\powerbi-capacities.ps1](../../collectors/powerbi-capacities.ps1) |
| Tables | `PowerBi_PublishedToWeb` | `PowerBi_SharedToOrg` | `PowerBi_ScanWorkspace`, `PowerBi_ScanReport`, `PowerBi_ScanDataset`, `PowerBi_ScanWorkspaceUser` | `PowerBi_Capacity` |

## Why two feeds for the two lists, and not one feed with two tables

One feed is one load: it ends Complete or it does not. The two lists differ in meaning (one is open to the internet without sign-in, the other is an internal link) and each has its own request limit (200 an hour each). With two feeds a failed read of one list never hides a good read of the other, each has its own `_Current` view and its own freshness line, and nothing can mix them: the tables are `PowerBi_PublishedToWeb` and `PowerBi_SharedToOrg`, the views are `PowerBi_WebLink` and `PowerBi_OrgLink`, and the one view that shows both (`PowerBi_Exposure`) carries a column `Exposure` (`Internet` or `Organisation`) and a rule per kind. The price is two files with the same paging code.

## Endpoints and where each fact comes from

All on `https://api.powerbi.com/v1.0/myorg`, read in December 2026 from Microsoft Learn (page titles as shown there):

| Call | Learn page | What it says that the feeds rely on |
|---|---|---|
| `GET /admin/widelySharedArtifacts/publishedToWeb` | "Admin - WidelySharedArtifacts PublishedToWeb - REST API (Power BI Power BI REST APIs)" | Scope `Tenant.Read.All` or `Tenant.ReadWrite.All`; "Maximum 200 requests per hour"; answer `artifactAccessEntities` (`artifactId`, `displayName`, `artifactType`, `accessRight`, `shareType`, `sharer`), `continuationUri`, `continuationToken`; optional query `continuationToken`. |
| `GET /admin/widelySharedArtifacts/linksSharedToWholeOrganization` | "Admin - WidelySharedArtifacts LinksSharedToWholeOrganization - REST API (Power BI Power BI REST APIs)" | The same, for "reports that are shared with the whole organization through links". |
| `GET /admin/workspaces/modified` | "Admin - WorkspaceInfo GetModifiedWorkspaces - REST API (Power BI Power BI REST APIs)" | A bare array `[ { id } ]`; without `modifiedSince` all workspace ids of the organisation; parameters `excludePersonalWorkspaces` and `excludeInActiveWorkspaces`; "Maximum 30 requests per hour". |
| `POST /admin/workspaces/getInfo` | "Admin - WorkspaceInfo PostWorkspaceInfo - REST API (Power BI Power BI REST APIs)" | Body `{ "workspaces": [ ids ] }`, "supports 1 to 100 workspace IDs"; query `lineage`, `datasourceDetails`, `datasetSchema`, `datasetExpressions`, `getArtifactUsers`; answer 202 with `id`, `createdDateTime`, `status`; "Maximum 500 requests per hour" and "Maximum 16 simultaneous requests". |
| `GET /admin/workspaces/scanStatus/{scanId}` | "Admin - WorkspaceInfo GetScanStatus - REST API (Power BI Power BI REST APIs)" | `status`; "Maximum 10,000 requests per hour". |
| `GET /admin/workspaces/scanResult/{scanId}` | "Admin - WorkspaceInfo GetScanResult - REST API (Power BI Power BI REST APIs)" | "Only make this API call after a successful GetScanStatus"; the result "will remain available for 24 hours"; "Maximum 500 requests per hour"; `workspaces[]` with `reports`, `datasets`, `users` and the fields listed under "What the scan returns". |
| `GET /admin/capacities` | "Admin - Get Capacities As Admin - REST API (Power BI Power BI REST APIs)" | `value[]` with `id`, `displayName`, `admins`, `sku`, `state`, `region`; "Maximum 200 requests per hour". |

For the service principal every page says it "must not have any admin-consent required permissions for Power BI set on it in the Azure portal", and that the delegated scope `Tenant.Read.All` is only for a delegated sign-in and "must not be present" for a service principal.

## Setup (for the set-up guide)

Read from the Learn pages "Enable service principal authentication for admin APIs - Microsoft Fabric" and "Set up metadata scanning in an organization - Microsoft Fabric" (December 2026). The first lists all seven read calls of these feeds among the read-only admin APIs that support a service principal.

1. Create a Microsoft Entra **security group** (group type Security) and add the engine's app (its service principal) as a member. The app must have **no admin-consent required permission for Power BI** set on it (Enterprise applications, Permissions: no admin-consent required permission of type Application); the sign-in is the engine's existing certificate sign-in of the `powerbi` connector.
2. As a Fabric administrator: OneLake catalog, Govern, Configurations, Tenant settings, **Admin API settings**, switch **Service principals can access read-only admin APIs** to Enabled, choose **Specific security groups** and add the group, Apply. This is what lets the four feeds, and `powerbi-workspaces`, call the `/admin` endpoints. (The classic Power BI admin portal has the same setting under Tenant settings, Developer settings in older tenants: VERIFY ON TENANT where it sits.)
3. For `powerbi-scan` to return more than the bare workspace list, the same page group has **Enhance admin APIs responses with detailed metadata** (it "turns on Model caching and enhances API responses with low-level semantic model metadata (for example, name and description) for tables, columns, and measures"). The feed asks for no schema and no expressions, so **Enhance admin APIs responses with DAX and mashup expressions** is not needed and can stay off. Whether the workspace users and the dataset owner come back without the first setting is open (VERIFY ON TENANT, mark 3 of the scan); switch it on only if they do not, and say so in the set-up guide of the deployment.
4. A tenant with nothing published to the web, or with no capacity, answers an empty list. A list that had rows before and now comes back empty is HELD by the engine's shrink guard (the previous load stays current; run it again with `acceptShrink` once you have checked that it is really empty, console: Feeds, Accept a smaller load). An empty list after an empty list, or on the first run, is a complete load with no rows.
## Limits and pacing

| Limit (Learn) | How the feed keeps within it |
|---|---|
| 200 requests an hour for each of the two lists and the capacities | One request per page; `maxPages` (default 100, at most 190) stops a run that pages without end. The HTTP layer retries and obeys `Retry-After`; an answer that asks for a wait longer than `maxThrottleWaitSeconds` ends the run as Retry. |
| 30 requests an hour for the workspace list | One request per run. |
| 500 scan requests an hour, 500 result reads an hour, 16 at once | One group at a time; a pause of `paceSeconds` (default 8) before every scan request, so at most about 450 an hour. |
| 10,000 status reads an hour | The status is polled every `pollSeconds` (default 5), growing by that step to 30 seconds. |
| 100 workspaces a scan | `groupSize` (default 100, at most 100). A tenant of N workspaces is N/100 scans, at the pace above and more when the service is slow. |

## The one result rule

A run ends **complete**, **partial**, **empty** or **failed**. Only a complete run may replace what a reader sees, or let a reader conclude that something is gone.

- **How the engine keeps a load from becoming current.** A sweep's `_Current` view shows the newest load with status `Complete` ([DESIGN.md](../../DESIGN.md) section 5). The feeds use exactly that: a run that is partial, empty-and-refused or failed makes the collector stop with `Stop-MggItem -Fail` or an error, the runner ends the load `Failed` with the message, and the previous Complete load stays the one every view reads. Nothing new was invented; the engine has a `Partial` state only for visit feeds, and it is not used here. The test `R1` of `tests\Test-PowerBiCollectors.ps1` shows it on a real store, `F6` of `tests\Test-PowerBiReport.ps1` shows a Failed scan load that no view reads.
- **A group is collected whole before its rows are written** (`powerbi-scan`): request, status polled up to `pollTimeoutSeconds` (default 900), result read and checked. Only then are its rows handed to the engine, so a retry cannot duplicate them. The lists are read whole (every page) before the first row is written.
- **A group that failed or timed out is tried again after all the others** (`retryPasses`, default 1). A group that still fails makes the run partial; if no group succeeded the run is "failed". The message names the numbers and says "the previous complete scan stays current".
- **An empty list after rows does not replace them.** Each of the four feeds is a list (header `completeness: list`) with `shrinkMinPercent: 50` and `shrinkMinRows: 1`: the engine's shrink guard holds a load that has fewer than half the rows of the previous Complete load, from a previous load of one row on, so an empty list after any rows is held (`docs\completeness.md`). An empty list after an empty list is fine.
- **The shape of every answer is checked before it is used.** An object where a list is expected, a list without its key, an entry that is not an object, an entry without its id, a paging loop (the same continuation twice): an error, not a row. For the scan a group whose result holds no workspace for a request of one or more is a failed group.
- **What cannot get better stops the run at once**: an access denied (the tenant setting or the admin consent of the app) and a throttling answer that is too long to wait for are not tried again for the next group.

## What the lists keep: the owner of the link

One row per item and sharer. `SharerIdentifier` first, then `SharerGraphId`, `SharerDisplayName`, `SharerMail`, `SharerPrincipalType` (`User`, `Group`, `App`, `None`) and `SharerUserType`. The mail is often absent (a guest, a deleted account, a service principal), so no key is made of it. The sharer is the owner of the link, an object the product may name; the feeds keep nothing about who opened what.

## What the scan returns for owners and readers

Asked as a light scan: `lineage=false`, `datasourceDetails=false`, `datasetSchema=false`, `datasetExpressions=false`, and `getArtifactUsers=true` because the page says the workspace `users` list "is returned only when explicitly requested". Kept:

- `PowerBi_ScanWorkspace`: id, name, type, `Kind` (`Shared`, `Personal`, `Other`), state, capacity id, `IsOnDedicatedCapacity`, `IsReadOnly` (empty when the answer has none), `DataRetrievalState`, and counts of reports, datasets and users.
- `PowerBi_ScanReport`: id, name, report type, format (PBIR, PBIRLegacy, RDL), dataset id, dataset workspace id, workspace id, sensitivity label id, original report id and app id (an app copy), created.
- `PowerBi_ScanDataset`: id, name, workspace id, storage mode, content provider type, `ConfiguredBy` (the dataset owner), label id. No tables, columns, measures, expressions, roles or data sources.
- `PowerBi_ScanWorkspaceUser`: one row per workspace and principal with identifier, graph id, display name, mail, principal type, user type and the access right on the workspace: **Admin** (the owners), **Member**, **Contributor**, **Viewer** (the readers). Classic workspaces (type `Group`) return no users, as the page says.
- Not kept: who created or modified an item, descriptions, tags, the per-report and per-dataset user lists the answer may carry, and anything about what a person opened. The scan is not a usage source.

**Personal workspaces.** The list call has the parameter `excludePersonalWorkspaces`, so personal workspaces are in the list unless excluded; the feed asks for them and lands them with `Kind = Personal` (a type starting with `Personal`, expected `PersonalGroup`). The page does not forbid scanning them; what the scan returns for them is a mark below.

## Known limits and open `VERIFY ON TENANT` marks

The files carry the full text of each mark. In short:

- Lists: that the answer pages and how big a page is; that the last page has neither continuation field; that the token is already URL-encoded (it is sent as returned); that `continuationUri` names the same endpoint (the Learn sample of the web list shows the address of the other list, so an address that does not name the own endpoint is not followed); that an empty tenant answers an empty list and not an error; the values of `shareType`; that the tenant setting covers the endpoint.
- Capacities: that there is no next link; that an empty tenant answers an empty list; that no capacity permission is needed.
- Scan: that the list without `modifiedSince` returns every workspace, personal and inactive ones included, and is not cut for a very large tenant; the status values (`NotStarted`, `Running`, `Succeeded` expected; `Failed` or `Error` end the group; any other value is polled until the timeout); that `getArtifactUsers=true` fills the workspace users, and what it holds for a personal workspace; that `isReadOnly` and `dataRetrievalState` exist on a workspace of the answer; the type string of a personal workspace; that the setting "Enhance admin APIs responses with detailed metadata" is or is not needed for the workspace users; real durations of a scan of 100 workspaces.

## The second read-only POST

`powerbi-scan` holds one POST, the scan request `POST /admin/workspaces/getInfo`: the API takes the list of workspaces only that way, and the service answers by preparing a read-only result that two GET calls then read. It changes nothing in the tenant. It is pinned like the first one (`graph-room-schedule`): the file is on the allow-list of `tests\Test-SecurityClaims.ps1` with its call; the test fails when the file holds a second method line, a POST to another address or a second POST, and when another file passes `-ReadPost`; `-ReadPost` opens POST only (the HTTP module refuses it on PATCH, PUT and DELETE). See [security-assessment.md](../security-assessment.md).

## Tests

`tests\Test-PowerBiCollectors.ps1`: paging by the continuation address and by the token, an address of the other list not followed, a sharer without a mail, empty lists (the collector ends Done with no row; the header limits that make the engine guard hold an empty list after rows; `tests\Test-Shrink.ps1` B checks run the guard itself), wrong shapes, a failing second page that leaves nothing written, a paging loop, 403 and long throttling; the scan with two groups, one group that fails and succeeds on retry (complete, no duplicate), a group that keeps failing (partial), a scan that never finishes (time limit), an empty list, wrong shapes, access denied stopping the run at once, pacing, the POST pin with negative controls, and a real store showing that a Failed load leaves the previous one current. `tests\Test-PowerBiReport.ps1` and `tests\Test-PackPlans.ps1` test the pack.
