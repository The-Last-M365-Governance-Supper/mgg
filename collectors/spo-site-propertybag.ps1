<#mgg
name: spo-site-propertybag
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SitePropertyBag, Spo_SitePropertyBagVisit
indexes: Spo_SitePropertyBag(SiteId), Spo_SitePropertyBag(SiteUrl), Spo_SitePropertyBagVisit(SiteId)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: The settings kept in each site's property bag, such as the site classification.
source: SharePoint REST GET /_api/web/AllProperties, per site
description: Root web property bag of a site collection: every key and value, one row each. Item key = site URL.
#>
param($Item, $Context)

$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid = '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'

function ConvertTo-BagText($Value) {
    # One text column for every value, whatever JSON type it arrived as.
    if ($null -eq $Value)                              { return $null }
    if ($Value -is [string])                           { return $Value }
    if ($Value -is [bool])                             { return $(if ($Value) { 'true' } else { 'false' }) }
    if ($Value -is [datetime])                         { return $Value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'") }
    if ($Value -is [System.Collections.IDictionary] -or $Value -is [array]) { return ($Value | ConvertTo-Json -Depth 20 -Compress) }
    [string]::Format([cultureinfo]::InvariantCulture, '{0}', $Value)
}

# 1. the site: a deleted or locked site is an answer, not a failure
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    Write-MggRow -Table Spo_SitePropertyBagVisit -Row ([ordered]@{
        SiteId = $null; SiteUrl = $siteUrl; State = $(if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }); GroupId = $null; KeyCount = $null })
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$siteId  = "$($s.Body['Id'])".ToLowerInvariant()
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
if ($groupId -notmatch $guid -or $groupId -eq '00000000-0000-0000-0000-000000000000') { $groupId = $null }

# 2. the property bag of the root web. Every key, every value: which keys a report shows is decided by setup rows.
# VERIFY ON TENANT: /_api/web/AllProperties answers one flat JSON object (odata=nometadata) whose member names are
#   the OData-encoded keys ('_' as _x005f_, a leading OData_ before names that could not start a member name).
$p = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/web/AllProperties'
$bag = $p.Body
$rows = [System.Collections.Generic.List[object]]::new()
if ($bag -is [System.Collections.IDictionary]) {
    foreach ($e in $bag.GetEnumerator()) {                                     # not .Keys: a property named Keys would hide it
        $raw = [string]$e.Key
        if ($raw -like 'odata.*' -or $raw -like '@odata.*') { continue }       # protocol annotations, not properties
        $rows.Add([ordered]@{
            SiteId = $siteId; SiteUrl = $siteUrl
            PropertyKey = (ConvertFrom-MggSpoName -Name $raw); PropertyKeyRaw = $raw
            PropertyValue = (ConvertTo-BagText $e.Value)
        })
    }
}
foreach ($row in @($rows | Sort-Object { $_.PropertyKey }, { $_.PropertyKeyRaw })) {
    Write-MggRow -Table Spo_SitePropertyBag -Row $row
}
Write-MggRow -Table Spo_SitePropertyBagVisit -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; State = 'Active'; GroupId = $groupId; KeyCount = $rows.Count })
