# `spo-site-admin`

Reads the tenant-administration properties of each site collection (the `SiteProperties` object, as `Get-SPOSite` shows them): restricted content discovery, sharing capability, lock state, label, restricted access control and more. One row per site, with the whole answer as JSON.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`), `maxAttempts: 3` |
| Connector | `spo` (SharePoint REST), on the site host and on the admin host |
| File | [collectors\spo-site-admin.ps1](../../collectors/spo-site-admin.ps1) |
| Item key | site URL, from `keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0` |
| Tables | `Spo_SiteAdmin`, `Spo_SiteAdminVisit` |
| Declared indexes | `Spo_SiteAdmin(SiteId)`, `(SiteUrl)`, `Spo_SiteAdminVisit(SiteId)`, `(SiteUrl)` |

## Endpoints

1. On the site's host: `GET /_api/site?$select=Id,GroupId`, `-AllowStatus 404, 423`. Its id is the key of the next call.
2. On the **admin host**: `GET https://<tenant>-admin.sharepoint.com/_api/SPO.Tenant/sites('<site id>')`, `-AllowStatus 404, 403`. The admin host is derived from the site host (`contoso.sharepoint.com` and `contoso-my.sharepoint.com` give `contoso-admin.sharepoint.com`); a host that does not fit, or that differs from the configured `adminHost`, is refused before any call, so the token is never requested for another host. The token scope is that host's own.

The file says it uses the same GET as the PnP CLI and notes that "This file therefore needs no read-only POST call and the HTTP module's refusal of every non-GET call stays untouched": the forms behind `Get-SPOSite -Limit All` (`GetSitePropertiesFromSharePointByFilters`) are POST calls.

## Permission

`SharePoint Sites.FullControl.All (application)`, with a certificate ("App-only access to SharePoint needs a certificate"). Restricted Content Discovery needs SharePoint Advanced Management; without it the property may be absent or false, and the collector lands what comes.

## Paging and batching

None: one call per site on each host.

## What it writes

`Spo_SiteAdmin`: `SiteId`, `SiteUrl`, `GroupId`, `Url`, `Title`, `Template`, `Status`, `RestrictContentOrgWideSearch`, `SharingCapability`, `LockState`, `SensitivityLabel`, `RestrictedAccessControl`, `RestrictedAccessControlGroups`, `DenyAddAndCustomizePages`, `ConditionalAccessPolicy`, `BlockDownloadPolicy`, `ArchiveStatus`, `IsTeamsConnected`, `LastContentModifiedDate`, `AnswerJson` (the whole answer; the setting `keepAnswerJson` = false lands the columns only, because "the answer is 5 to 10 KB per site"). Lists and objects become JSON text.

`Spo_SiteAdminVisit`: `SiteId`, `SiteUrl`, `State` (`Active`, `Deleted`, `Locked`, `NotFound`, `Denied`), `HttpStatus`, `GroupId`, `PropertyCount`, `Detail` (the first 200 characters of an error answer).

## State and resume

Visit feed: see [README.md](README.md). A 403 from the admin host is landed as `State = Denied` rather than thrown, "so a missing permission is one line per site and not three failed attempts each".

## Throttling

Default connector policy for `spo`; two calls per site, to two hosts.

## Known limits and open `VERIFY ON TENANT` marks

The file records a verified run ("VERIFIED ON A TENANT (2026-12-18 ...)": the GET answers 200 with the whole `SiteProperties` object, `RestrictContentOrgWideSearch` among them as a boolean) and keeps these open:

- "Still open: what a site with the restriction ON answers (...), and what a tenant without the licence answers."
- "VERIFY ON TENANT: that GET /_api/SPO.Tenant/sites('<id>') with no $select answers the whole SiteProperties object (the PnP CLI only asks for $select=Url and $select=OwnerLoginName), including RestrictContentOrgWideSearch, RestrictedAccessControl(Groups), DenyAddAndCustomizePages, ConditionalAccessPolicy, BlockDownloadPolicy and SensitivityLabel; that an app-only token for the -admin host with Sites.FullControl.All is accepted for it (else 401/403 lands as State Denied); how enums come (SharingCapability as a number or a name, LockState and ArchiveStatus as names); what a tenant without the licence answers."
- "VERIFY ON TENANT: whether a tenant-wide list of the same objects exists as a GET (GET /_api/SPO.Tenant/sites with $top / a next link). ... If it exists, one paged sweep would replace one visit per site. It is not used here because it is unconfirmed."

Microsoft documents the property only through the PowerShell cmdlet; no Microsoft page documents a REST GET for the object (file comment).

## Tests

`tests\Test-SiteAdminCollector.ps1` (offline, faked SharePoint; check `Z4`: the tables are written by this collector only), `tests\SiteFixture.ps1`, `tests\Test-SiteReport.ps1`, `tests\Test-StoreProvider.ps1` (`K5`). Document: [grafana-sites.md](../grafana-sites.md).
