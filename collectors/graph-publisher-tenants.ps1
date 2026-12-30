<#mgg
name: graph-publisher-tenants
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 43200
tables: Entra_PublisherTenant, Entra_PublisherTenantVisit
indexes: Entra_PublisherTenant(TenantId), Entra_PublisherTenantVisit(TenantId)
keys: from Entra_ServicePrincipal_Current select AppOwnerOrganizationId lower where AppOwnerOrganizationId is not null
permissions: Microsoft Graph CrossTenantInformation.ReadBasic.All (application)
purpose: Which organisation (name and default domain) publishes each application that comes from another tenant; no shipped report reads it yet.
source: Microsoft Graph GET /tenantRelationships/findTenantInformationByTenantId, one call per publisher tenant
description: Name and default domain of the tenant that publishes (owns) each application that lives in another tenant: one call per distinct home tenant id of the service principals. Item key = tenant id. A tenant's name changes rarely: re-read monthly. Graph only, no internet lookup.
#>
param($Item, $Context)

# Learn page: "tenantRelationship: findTenantInformationByTenantId - Microsoft Graph v1.0", checked 2026-12-25.
#   GET /tenantRelationships/findTenantInformationByTenantId(tenantId='{id}'). Least privileged application permission: CrossTenantInformation.ReadBasic.All (no higher one listed).
#   The caller needs no Entra role. No licence prerequisite is stated. Answer (tenantInformation): tenantId, federationBrandName, displayName, defaultDomainName.
# The tenant's own id is not looked up (State OwnTenant, no call). A refusal or "not found" for one id is recorded for that id (State Refused / NotFound with the status and the service's
#   error code) and does not fail the other ids. If the permission is missing for all of them the runner ends the feed after three refused items in a row.
# The cadence of 43200 minutes (30 days) is the cache: an id read is not read again for 30 days.
# VERIFY ON TENANT: the status and error code the service answers for a tenant id that does not exist (400 or 404 are treated as an answer, 403 too; anything else is an error/retry);
#   that CrossTenantInformation.ReadBasic.All is enough as an application permission; throttling when many distinct ids are visited (use the visit budget).
$tid = ([string]$Item.key).Trim().ToLowerInvariant()
if ($tid -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { Stop-MggItem -Fail "Item key is not a tenant id: $tid" }
$own = ''; try { $own = ([string]$Context.tenant.id).Trim().ToLowerInvariant() } catch { }
if ($own -and $tid -eq $own) {
    Write-MggRow -Table Entra_PublisherTenantVisit -Row ([ordered]@{ TenantId = $tid; State = 'OwnTenant'; HttpStatus = $null; ErrorCode = $null })
    return
}
$r = Invoke-MggApi -Connector graph -Uri "/tenantRelationships/findTenantInformationByTenantId(tenantId='$tid')" -AllowStatus 400, 403, 404
if ($r.Status -ge 200 -and $r.Status -lt 300 -and $r.Body) {
    $b = $r.Body
    Write-MggRow -Table Entra_PublisherTenant -Require TenantId -Row ([ordered]@{
        TenantId = $(if ($b['tenantId']) { $b['tenantId'] } else { $tid }); DisplayName = $b['displayName']; DefaultDomainName = $b['defaultDomainName']; FederationBrandName = $b['federationBrandName'] })
    Write-MggRow -Table Entra_PublisherTenantVisit -Row ([ordered]@{ TenantId = $tid; State = 'Active'; HttpStatus = $r.Status; ErrorCode = $null })
    return
}
$code = $null; try { $code = $r.Body['error']['code'] } catch { }
$state = if ($r.Status -eq 403) { 'Refused' } else { 'NotFound' }
Write-MggRow -Table Entra_PublisherTenantVisit -Row ([ordered]@{ TenantId = $tid; State = $state; HttpStatus = $r.Status; ErrorCode = $code })
