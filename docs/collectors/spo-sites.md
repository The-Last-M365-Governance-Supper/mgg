# `spo-sites`

Lists every SharePoint site collection of the tenant, personal sites included. It feeds the item lists (`keys:`) of the SharePoint visit collectors.

| | |
|---|---|
| Shape | sweep, daily (`cadenceMinutes: 1440`) |
| Connector | `graph` (the SharePoint site list is read through Graph, not through SharePoint REST) |
| File | [collectors\spo-sites.ps1](../../collectors/spo-sites.ps1) |
| Tables | `Spo_Site` |
| Declared indexes | `Spo_Site(SiteId)`, `Spo_Site(WebUrl)` |

## Endpoints

`GET /sites/getAllSites?$select=id,webUrl,displayName,createdDateTime,lastModifiedDateTime,isPersonalSite&$top=999` (v1.0).

## Permission

`Microsoft Graph Sites.Read.All (application)`.

## Paging and batching

`Get-MggAll` with `-OnPage`, page size 999 requested ("a smaller server page only means more pages").

## What it writes

`Spo_Site`: `SiteId` (the second part of the Graph id `host,siteCollectionId,webId`, lower case), `WebUrl` (trailing slash removed), `DisplayName`, `CreatedDateTime`, `LastModifiedDateTime`, `IsPersonalSite`. "The visit collectors select on IsPersonalSite = 0, so it must never be NULL: when Graph leaves the field out, the host name decides (<tenant>-my.sharepoint.com holds the personal sites)."

## State and resume

Sweep: see [README.md](README.md). Visit feeds that read `Spo_Site_Current`: `spo-site-propertybag`, `spo-site-access`, `spo-site-admin` (and the preview SharePoint visit feeds). Until `spo-sites` has completed once they log `waiting`.

## Throttling

Default connector policy.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file:

- "VERIFY ON TENANT: /sites/getAllSites accepts $select and $top (page size 999 assumed; a smaller server page only means more pages) and returns isPersonalSite when it is selected."
- "VERIFY ON TENANT: in a multi-geo tenant getAllSites answers for one geography per call; other geographies need their own data location endpoint and are not collected here."

## Tests

`tests\Test-Collectors.ps1` (the sweep with faked Graph, including a 403 answer), `tests\Test-Collector.ps1`, `tests\Test-Runner.ps1` (the runner end to end, this sweep and the property bag visit after it), `tests\Test-Setup.ps1`, `tests\SiteFixture.ps1`, `tests\Test-SiteReport.ps1`.
