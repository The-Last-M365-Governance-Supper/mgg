<#mgg
name: spo-site-admin
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SiteAdmin, Spo_SiteAdminVisit
indexes: Spo_SiteAdmin(SiteId), Spo_SiteAdmin(SiteUrl), Spo_SiteAdminVisit(SiteId), Spo_SiteAdminVisit(SiteUrl)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: The tenant-level properties of each site (sharing, lock, label, search restriction), so settings that matter for governance can be checked.
source: SharePoint admin REST GET /_api/SPO.Tenant/sites('{site id}'), per site
description: Tenant-administration properties of a site collection (the SiteProperties object, as Get-SPOSite shows them): search restriction, sharing, lock, label, restricted access control and more; one row per site with the whole answer as JSON. Item key = site URL.
#>
param($Item, $Context)

# VERIFIED ON A TENANT (2026-12-18, five sites of five templates, app-only with Sites.FullControl.All): the GET below answers 200 with the whole SiteProperties
#   object (142 properties), RestrictContentOrgWideSearch among them as a boolean; SharingCapability and DenyAddAndCustomizePages come as numbers, LockState as a name.
#   Also in the answer and not yet used by the pack: RestrictedContentDiscoveryforCopilotAndAgents, RestrictAccessControlForAgenticUser.
#   Still open: what a site with the restriction ON answers (all five had it off), and what a tenant without the licence answers.
# Before that run the state of knowledge was: Microsoft documents RestrictContentOrgWideSearch only through the SharePoint Online PowerShell cmdlet (Get-SPOSite ... | Select RestrictContentOrgWideSearch) and no
#   Microsoft page documents a REST GET for the SiteProperties object. The GET below is what the PnP CLI source uses on the admin host; it is the same object the cmdlet reads, but it has not been
#   confirmed here. If the tenant refuses it, every site lands as State Denied or NotFound and the pack says the value is not returned; nothing is guessed.
# Licence: needs SharePoint Advanced Management; without it the value is absent (VERIFY ON TENANT: the exact packaging, see below).
# What this reads. The properties a SharePoint administrator sees with Get-SPOSite, above all RestrictContentOrgWideSearch (Restricted Content Discovery:
# the site is kept out of organisation-wide search and Microsoft Copilot). One GET per site against the ADMIN host, never against the site:
#   GET https://<tenant>-admin.sharepoint.com/_api/SPO.Tenant/sites('<site id>')
# The same GET (with $select=OwnerLoginName or $select=Url) is what the PnP CLI uses for a site id:
#   https://github.com/pnp/cli-microsoft365/blob/main/src/m365/spo/commands/tenant/tenant-site-get.ts (and src/utils/spo.ts, getPrimaryAdminLoginNameAsAdmin).
# The other forms, Tenant.GetSitePropertiesByUrl and GetSitePropertiesFromSharePointByFilters (the call behind Get-SPOSite -Limit All, 300 sites per page), are
# POST calls (https://learn.microsoft.com/en-us/previous-versions/office/sharepoint-csom/dn140166(v=office.15) lists the CSOM class; the REST verb is not documented there).
# This file therefore needs no read-only POST call and the HTTP module's refusal of every non-GET call stays untouched.
# Property names: https://learn.microsoft.com/en-us/powershell/module/microsoft.online.sharepoint.powershell/get-sposite (output of Get-SPOSite),
#   Restricted Content Discovery: https://learn.microsoft.com/en-us/sharepoint/restricted-content-discovery (Get-SPOSite ... | Select RestrictContentOrgWideSearch).
# Licence: Restricted Content Discovery needs SharePoint Advanced Management, which a tenant has with at least one Microsoft 365 Copilot licence or the
#   SharePoint Advanced Management Plan 1 add-on (https://learn.microsoft.com/en-us/sharepoint/sharepoint-advanced-management-prerequisites). What a tenant without it
#   answers is not documented: the property may be absent, or false. The collector lands what comes (an absent property is an empty column, a false one is 0).
# Permission: the PnP CLI lists Sites.FullControl.All (application) for tenant-site-get (https://pnp.github.io/cli-microsoft365/beta/cmd/spo/tenant/tenant-site-get).
#   App-only access to SharePoint needs a certificate (https://learn.microsoft.com/en-us/sharepoint/dev/solution-guidance/security-apponly-azuread).
# VERIFY ON TENANT: that GET /_api/SPO.Tenant/sites('<id>') with no $select answers the whole SiteProperties object (the PnP CLI only asks for $select=Url and
#   $select=OwnerLoginName), including RestrictContentOrgWideSearch, RestrictedAccessControl(Groups), DenyAddAndCustomizePages, ConditionalAccessPolicy,
#   BlockDownloadPolicy and SensitivityLabel; that an app-only token for the -admin host with Sites.FullControl.All is accepted for it (else 401/403 lands as State Denied);
#   how enums come (SharingCapability as a number or a name, LockState and ArchiveStatus as names); what a tenant without the licence answers.
# VERIFY ON TENANT: whether a tenant-wide list of the same objects exists as a GET (GET /_api/SPO.Tenant/sites with $top / a next link). The Python client of
#   Office365-REST uses a "sites" collection under the tenant object, which suggests it; nothing in Microsoft documentation says so. If it exists, one sweep of
#   a paged read would replace one visit per site. It is not used here because it is unconfirmed.
# Settings (config\mgg.json, collectors.spo-site-admin): keepAnswerJson (default true; false lands the columns only: the answer is 5 to 10 KB per site).
$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid = '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
$keepJson = $true
if ($Context -and $Context.settings -and $null -ne $Context.settings['keepAnswerJson']) { $keepJson = -not ([string]$Context.settings['keepAnswerJson'] -match '^(0|false|no|off)$') }

# The admin host from the site host: contoso.sharepoint.com and contoso-my.sharepoint.com give contoso-admin.sharepoint.com. A host that does not fit is refused
# before any call, so the token is never requested for, or sent to, a host that is not this tenant's admin host.
$siteHost = ([uri]$siteUrl).Host.ToLowerInvariant()
$hm = [regex]::Match($siteHost, '^([a-z0-9][a-z0-9-]*?)(-my)?\.sharepoint\.com$')
if (-not $hm.Success -or $hm.Groups[1].Value.EndsWith('-admin')) {
    Stop-MggItem -Fail "No admin host can be derived from the site host: $siteHost"
}
$adminHost = "$($hm.Groups[1].Value)-admin.sharepoint.com"
if ($Context -and $Context.tenant -and $Context.tenant.adminHost -and ([string]$Context.tenant.adminHost).ToLowerInvariant() -ne $adminHost) {
    Stop-MggItem -Fail "The admin host derived from the site ($adminHost) is not the configured admin host"
}
$adminBase = 'https://' + $adminHost

function ConvertTo-AdminValue($Value) {
    # One column per property, as returned: text, numbers and booleans stay what they are; a list or an object becomes compact JSON text.
    if ($null -eq $Value) { return $null }
    if ($Value -is [System.Collections.IDictionary] -or ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string])) { return ($Value | ConvertTo-Json -Depth 20 -Compress) }
    $Value
}

# 1. the site: a deleted or locked site is an answer, not a failure. Its id is the key of the admin call.
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    Write-MggRow -Table Spo_SiteAdminVisit -Row ([ordered]@{
        SiteId = $null; SiteUrl = $siteUrl; State = $(if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }); HttpStatus = $s.Status; GroupId = $null; PropertyCount = $null; Detail = $null })
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$siteId  = "$($s.Body['Id'])".ToLowerInvariant()
if ($siteId -notmatch $guid) { throw "The site id in the answer of /_api/site is not a GUID for $siteUrl" }
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
if ($groupId -notmatch $guid -or $groupId -eq '00000000-0000-0000-0000-000000000000') { $groupId = $null }

# 2. the admin properties. 404 = the admin site does not know the id (a site in the recycle bin, or one the site list still shows after a delete); 403 = the app
# is not allowed to read tenant administration data. Both are landed as a state, so a missing permission is one line per site and not three failed attempts each.
$a = Invoke-MggApi -Connector spo -SiteUrl $adminBase -Uri ($adminBase + "/_api/SPO.Tenant/sites('$siteId')") -AllowStatus 404, 403
if ($a.Status -in 404, 403) {
    $detail = ([string]$a.Raw -replace '\s+', ' ').Trim(); if ($detail.Length -gt 200) { $detail = $detail.Substring(0, 200) }
    Write-MggRow -Table Spo_SiteAdminVisit -Row ([ordered]@{
        SiteId = $siteId; SiteUrl = $siteUrl; State = $(if ($a.Status -eq 404) { 'NotFound' } else { 'Denied' }); HttpStatus = $a.Status; GroupId = $groupId; PropertyCount = $null
        Detail = $(if ($detail) { $detail } else { $null }) })
    return
}
$b = $a.Body
if ($b -isnot [System.Collections.IDictionary]) { throw "The answer of the admin call for $siteUrl is not a JSON object" }
$n = 0; foreach ($k in $b.Keys) { if ("$k" -notlike 'odata.*' -and "$k" -notlike '@odata.*') { $n++ } }

Write-MggRow -Table Spo_SiteAdmin -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; GroupId = $groupId
    Url = $b['Url']; Title = $b['Title']; Template = $b['Template']; Status = $b['Status']
    RestrictContentOrgWideSearch = (ConvertTo-AdminValue $b['RestrictContentOrgWideSearch'])
    SharingCapability = (ConvertTo-AdminValue $b['SharingCapability'])
    LockState = (ConvertTo-AdminValue $b['LockState'])
    SensitivityLabel = (ConvertTo-AdminValue $b['SensitivityLabel'])
    RestrictedAccessControl = (ConvertTo-AdminValue $b['RestrictedAccessControl'])
    RestrictedAccessControlGroups = (ConvertTo-AdminValue $b['RestrictedAccessControlGroups'])
    DenyAddAndCustomizePages = (ConvertTo-AdminValue $b['DenyAddAndCustomizePages'])
    ConditionalAccessPolicy = (ConvertTo-AdminValue $b['ConditionalAccessPolicy'])
    BlockDownloadPolicy = (ConvertTo-AdminValue $b['BlockDownloadPolicy'])
    ArchiveStatus = (ConvertTo-AdminValue $b['ArchiveStatus'])
    IsTeamsConnected = (ConvertTo-AdminValue $b['IsTeamsConnected'])
    LastContentModifiedDate = (ConvertTo-AdminValue $b['LastContentModifiedDate'])
    AnswerJson = $(if ($keepJson) { ([string]$a.Raw).Trim() } else { $null })
})
Write-MggRow -Table Spo_SiteAdminVisit -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; State = 'Active'; HttpStatus = $a.Status; GroupId = $groupId; PropertyCount = $n; Detail = $null })
