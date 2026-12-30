# `graph-service-health`

Reads the current health of every Microsoft 365 service of the tenant, one row per service (service name, status now): the service health dashboard as data.

| | |
|---|---|
| Shape | sweep, every 30 minutes (`cadenceMinutes: 30`) |
| Connector | `graph` |
| File | [collectors\graph-service-health.ps1](../../collectors/graph-service-health.ps1) |
| Tables | `Svc_HealthOverview` |
| Declared indexes | `Svc_HealthOverview(service)` |

## Endpoints

`GET /admin/serviceAnnouncement/healthOverviews` (v1.0). The issues of a service are not expanded here; `graph-service-issues` reads them.

## Permission

`Microsoft Graph ServiceHealth.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage`; a next link is followed if the list does not come in one page.

## What it writes

`Svc_HealthOverview`: `id`, `service`, `status` first (a stable column order), then every other property of the answer as it comes (annotations and `issues` left out). Status values are landed as they come.

## State and resume

Sweep: see [README.md](README.md). At 30 minutes this is the most frequent feed; each load is a complete replacement of the `_Current` view.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

The file says it "Completed a read-only run on a tenant; the VERIFY ON TENANT marks below stay until each point is confirmed." The mark, quoted: "VERIFY ON TENANT: that the application permission ServiceHealth.Read.All is enough (and not only the delegated one), that the property names are id, service and status as documented, that the list comes in one page (a next link is followed if it does not), and which status values appear (the documented values are serviceOperational, investigating, restoringService, verifyingService, serviceRestored, postIncidentReviewPublished, serviceDegradation, serviceInterruption, extendedRecovery, falsePositive, investigationSuspended, resolved, mitigatedExternal, mitigated, resolvedExternal, confirmed, reported; the values are landed as they come)."

## Tests

`tests\Test-ServiceCollectors.ps1`, `tests\ServiceFixture.ps1`, `tests\Test-ServiceReport.ps1`, `tests\Test-ServiceDashboards.ps1`.
