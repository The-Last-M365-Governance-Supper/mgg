<#mgg
name: spo-site-web
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SiteWeb
indexes: Spo_SiteWeb(SiteId), Spo_SiteWeb(SiteUrl)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: Title, language, time zone and last change of each site's root web.
source: SharePoint REST GET /_api/web, per site
description: Root web of a site collection: title, language (LCID), time zone, created and last item change. Item key = site URL.
#>
param($Item, $Context)

$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid = '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'

$row = [ordered]@{
    SiteId = $null; SiteUrl = $siteUrl; State = $null; GroupId = $null
    Title = $null; Language = $null; TimeZoneId = $null; TimeZoneDescription = $null; Created = $null; LastItemModifiedDate = $null
}

# 1. the site: a deleted or locked site is an answer, not a failure
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    $row.State = if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }
    Write-MggRow -Table Spo_SiteWeb -Row $row
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$row.State  = 'Active'
$row.SiteId = "$($s.Body['Id'])".ToLowerInvariant()
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
if ($groupId -match $guid -and $groupId -ne '00000000-0000-0000-0000-000000000000') { $row.GroupId = $groupId }

# 2. the root web with its regional settings.
# VERIFY ON TENANT: one call with $expand through RegionalSettings; the answer under odata=nometadata is
#   { Title, Language, Created, LastItemModifiedDate, RegionalSettings: { TimeZone: { Id, Description } } }.
#   Parts that are missing stay NULL.
$w = (Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/web?$select=Title,Language,Created,LastItemModifiedDate,RegionalSettings/TimeZone/Id,RegionalSettings/TimeZone/Description&$expand=RegionalSettings/TimeZone').Body
if ($w -is [System.Collections.IDictionary]) {
    $row.Title = $w['Title']
    if ($null -ne $w['Language']) { $row.Language = [int]$w['Language'] }
    $row.Created = $w['Created']
    $row.LastItemModifiedDate = $w['LastItemModifiedDate']
    $tz = if ($w['RegionalSettings'] -is [System.Collections.IDictionary]) { $w['RegionalSettings']['TimeZone'] }
    if ($tz -is [System.Collections.IDictionary]) {
        if ($null -ne $tz['Id']) { $row.TimeZoneId = [int]$tz['Id'] }
        $row.TimeZoneDescription = $tz['Description']
    }
}
Write-MggRow -Table Spo_SiteWeb -Row $row
