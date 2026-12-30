<#mgg
name: spo-sites
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Spo_Site
indexes: Spo_Site(SiteId), Spo_Site(WebUrl)
permissions: Microsoft Graph Sites.Read.All (application)
purpose: Which SharePoint sites exist; the list the site feeds visit.
source: Microsoft Graph GET /sites/getAllSites
description: Every SharePoint site collection of the tenant, personal sites included. Feeds the keys of the site visit collectors.
#>
param($Item, $Context)

# VERIFY ON TENANT: /sites/getAllSites accepts $select and $top (page size 999 assumed; a smaller server page only
#   means more pages) and returns isPersonalSite when it is selected.
# VERIFY ON TENANT: in a multi-geo tenant getAllSites answers for one geography per call; other geographies need
#   their own data location endpoint and are not collected here.
$uri = '/sites/getAllSites?$select=id,webUrl,displayName,createdDateTime,lastModifiedDateTime,isPersonalSite&$top=999'

$null = Get-MggAll -Connector graph -Uri $uri -OnPage {
    param($values)
    foreach ($s in $values) {
        if (-not $s) { continue }
        $parts  = @("$($s['id'])" -split ',')                                  # host,siteCollectionId,webId
        $webUrl = "$($s['webUrl'])".TrimEnd('/')
        # The visit collectors select on IsPersonalSite = 0, so it must never be NULL: when Graph leaves the field
        # out, the host name decides (<tenant>-my.sharepoint.com holds the personal sites).
        $personal = if ($null -ne $s['isPersonalSite']) { [bool]$s['isPersonalSite'] } else { $webUrl -match '^https://[^/.]+-my\.sharepoint\.' }
        Write-MggRow -Table Spo_Site -Row ([ordered]@{
            SiteId               = $(if ($parts.Count -ge 2 -and $parts[1]) { $parts[1].ToLowerInvariant() } else { $null })
            WebUrl               = $webUrl
            DisplayName          = $s['displayName']
            CreatedDateTime      = $s['createdDateTime']
            LastModifiedDateTime = $s['lastModifiedDateTime']
            IsPersonalSite       = $personal
        })
    }
}
