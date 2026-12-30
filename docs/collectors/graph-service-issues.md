# `graph-service-issues`

Reads every service incident and advisory the Microsoft 365 service health holds for the tenant, with status and dates, and every post of its timeline (one row per post). Open and recently resolved issues.

| | |
|---|---|
| Shape | sweep, every 30 minutes (`cadenceMinutes: 30`) |
| Connector | `graph` |
| File | [collectors\graph-service-issues.ps1](../../collectors/graph-service-issues.ps1) |
| Tables | `Svc_Issue`, `Svc_IssuePost` |
| Declared indexes | `Svc_Issue(id)`, `Svc_Issue(service)`, `Svc_IssuePost(issueId)` |

## Endpoints

`GET /admin/serviceAnnouncement/issues` (v1.0). Posts come inline in each issue. No `$top` is sent; a next link is followed.

## Permission

`Microsoft Graph ServiceHealth.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage`.

## What it writes

`Svc_Issue`: `id`, `title`, `service`, `feature`, `featureGroup`, `classification`, `origin`, `status`, `impactDescription`, `isResolved`, `startDateTime`, `endDateTime`, `lastModifiedDateTime`, `details` (the name/value list, kept as JSON text), then any other property of the answer. `posts` is a table of its own.

`Svc_IssuePost`: `issueId`, `PostNo`, `createdDateTime`, `postType`, `contentType`, `content`. "A post has no id of its own: its place in the list of the issue (PostNo, from 1) is what tells two posts of one issue apart."

## State and resume

Sweep: see [README.md](README.md).

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

The file says it "Completed a read-only run on a tenant; the VERIFY ON TENANT marks below stay until each point is confirmed." The mark, quoted: "VERIFY ON TENANT: that the application permission ServiceHealth.Read.All is enough, that the posts come inline in each issue (the page shows them so; if they do not, a call per issue is needed), that the property names are as documented (id, title, service, feature, featureGroup, classification, origin, status, impactDescription, isResolved, startDateTime, endDateTime, lastModifiedDateTime, details, posts with createdDateTime, postType and description holding contentType and content), how far back the list goes (the page does not say; resolved issues are expected to disappear after a while), and the page size (no $top is sent; a next link is followed)."

## Tests

`tests\Test-ServiceCollectors.ps1`, `tests\ServiceFixture.ps1`, `tests\Test-ServiceReport.ps1`.
