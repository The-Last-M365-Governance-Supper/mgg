# `spo-site-propertybag`

Reads the property bag of the root web of each site collection: every key and value, one row each.

| | |
|---|---|
| Shape | visit, weekly (`cadenceMinutes: 10080`), `maxAttempts: 3` |
| Connector | `spo` (SharePoint REST) |
| File | [collectors\spo-site-propertybag.ps1](../../collectors/spo-site-propertybag.ps1) |
| Item key | site URL, from `keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0` (so `spo-sites` must have landed first) |
| Tables | `Spo_SitePropertyBag`, `Spo_SitePropertyBagVisit` |
| Declared indexes | `Spo_SitePropertyBag(SiteId)`, `(SiteUrl)`, `Spo_SitePropertyBagVisit(SiteId)` |

## Endpoints

On the site's own host, token scope `https://<host>/.default`:

1. `GET /_api/site?$select=Id,GroupId` with `-AllowStatus 404, 423`: a deleted (404) or locked (423) site is an answer.
2. `GET /_api/web/AllProperties`.

The key must match `^https://[a-z0-9-]+\.sharepoint\.com(/|$)`, otherwise `Stop-MggItem -Fail`; that also stops a token from being sent to another host (the connector refuses it anyway, decision 20 of the design page).

## Permission

`SharePoint Sites.FullControl.All (application)`, with a certificate (SharePoint refuses a client-secret sign-in). Broader than the use; see [security-assessment.md](../security-assessment.md) section 9, item 1.

## Paging and batching

None: the answer is one flat JSON object.

## What it writes

`Spo_SitePropertyBag`: `SiteId` (lower case GUID), `SiteUrl`, `PropertyKey` (decoded by `ConvertFrom-MggSpoName`: leading `OData_` stripped, `_xHHHH_` replaced by the character), `PropertyKeyRaw` (as SharePoint named it), `PropertyValue` (every value converted to text: `true` and `false`, ISO 8601 for dates, JSON for objects and arrays). Protocol annotations (`odata.*`) are skipped. Rows are written sorted by key.

`Spo_SitePropertyBagVisit`: `SiteId`, `SiteUrl`, `State` (`Active`, `Deleted` or `Locked`), `GroupId` (null when the site has none), `KeyCount`.

"Which keys a report shows is decided by setup rows": the collector names no key. The table can hold values other products stored there; report from `Spo_SitePropertyBag_Wide` ([examples/spo-propertybag.md](../examples/spo-propertybag.md)).

## State and resume

Visit feed: see [README.md](README.md).

## Throttling

Default connector policy for `spo`. SharePoint requires `Retry-After` to be obeyed and sends no early signal; set `userAgent` in the config ([throttling.md](../throttling.md) section 2). Two calls per site.

## Known limits and open `VERIFY ON TENANT` marks

Quoted from the file: "VERIFY ON TENANT: /_api/web/AllProperties answers one flat JSON object (odata=nometadata) whose member names are the OData-encoded keys ('_' as _x005f_, a leading OData_ before names that could not start a member name)."

## Tests

`tests\Test-Collectors.ps1` (deleted and locked sites, the answer shape), `tests\Test-Collector.ps1`, `tests\Test-Runner.ps1`, `tests\Test-StoreProvider.ps1` (`K5`), `tests\SiteFixture.ps1`, `tests\RetentionFixture.ps1`. Check `G3` of `tests\Test-Collectors.ps1`: the collector names no property key.
