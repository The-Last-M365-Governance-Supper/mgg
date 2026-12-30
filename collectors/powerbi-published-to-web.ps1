<#mgg
name: powerbi-published-to-web
shape: sweep
completeness: list
shrinkMinPercent: 50
shrinkMinRows: 1
connector: powerbi
cadenceMinutes: 1440
tables: PowerBi_PublishedToWeb
indexes: PowerBi_PublishedToWeb(ArtifactId)
permissions: Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group)
purpose: Which Power BI items are published to the web (open to the internet, no sign-in), and who made the link.
source: Power BI admin REST API GET /admin/widelySharedArtifacts/publishedToWeb
description: Every Power BI item that is published to the web (open to the internet, no sign-in), one row per item and sharer. The sharer is the owner of the link: identifier first, then display name, mail and principal type.
#>
param($Item, $Context)

# Admin "WidelySharedArtifacts PublishedToWeb": GET /v1.0/myorg/admin/widelySharedArtifacts/publishedToWeb[?continuationToken=...]
# Written from the Microsoft Learn page "Admin - WidelySharedArtifacts PublishedToWeb - REST API (Power BI Power BI REST APIs)" (read in December 2026; not run against a tenant).
# What the page says: scope Tenant.Read.All or Tenant.ReadWrite.All (delegated), or a service principal; limit "Maximum 200 requests per hour"; answer
#   { artifactAccessEntities: [ { artifactId, displayName, artifactType, accessRight, shareType, sharer: { displayName, emailAddress, identifier, graphId, principalType, userType } } ],
#     continuationUri, continuationToken }. The sharer is the user who created the link; "shareType" and "sharer" exist only on the widely shared artifacts APIs.
#   principalType: None | User | Group | App. artifactType: Report, PaginatedReport, Dashboard, Dataset, Dataflow, PersonalGroup, Group, Workspace, Capacity, App.
# This is the list of items that anybody on the internet can open without signing in. The other list (an internal link for the whole organisation) is the feed
# powerbi-shared-to-org and its own table: the two lists are never mixed in one table.
#
# Identity of the sharer: the identifier comes first and is kept as it is. The mail can be absent (a guest, a deleted account, a service principal), so no key is made of it.
#
# THE ONE RESULT RULE. A run ends complete, partial, empty or failed. Only a complete run replaces what a reader sees:
#   - the whole list is read first, every page; the rows are written only when the last page has been read, so a failure on page 5 leaves no rows of pages 1 to 4;
#   - a failure (HTTP, a wrong shape, a paging loop) fails the load, and the _Current view keeps showing the newest Complete load (DESIGN.md section 5);
#   - an empty list: an empty list is not an error of the collector: the engine's shrink guard (header completeness list, shrinkMinPercent and shrinkMinRows, docs\completeness.md) holds a load that has fewer than half the rows of the previous Complete load, so an empty list after a list with rows is HELD and the previous load stays current (acceptShrink accepts it once, console: Feeds, Accept a smaller load); an empty list after an empty list, or a first run that finds nothing, is a complete load with no rows.
# Pacing and limits: 200 requests per hour; one page is one request and the HTTP layer retries and respects Retry-After. maxPages (default 100, at most 190) stops a run that pages without end.
# VERIFY ON TENANT: (1) that the answer pages at all and how many items a page holds (the sample shows a token that looks like an offset of 100000); (2) that the last page has no
#   continuationUri and no continuationToken (a repeated link ends the run with an error); (3) that continuationToken is already URL-encoded as the sample shows (it is used as returned);
#   (4) that continuationUri of this endpoint points to publishedToWeb (the page's sample shows the address of the other list, which looks like a copy error: a link that does not name this
#   endpoint is not followed, the token is used with the own address); (5) that an empty tenant answers an empty artifactAccessEntities and not an error; (6) the values of shareType
#   (the sample says PublishToWeb); (7) that the tenant setting for read-only admin APIs through a service principal covers this endpoint.
# Settings (collectors.powerbi-published-to-web): maxPages (default 100), shrinkMinPercent, shrinkMinRows, acceptShrink (the engine's).

$endpoint = '/admin/widelySharedArtifacts/publishedToWeb'
$exposure = 'Internet'

$maxPages = 100
if ($Context.settings['maxPages']) { $maxPages = [math]::Min(190, [math]::Max(1, [int]$Context.settings['maxPages'])) }

function Get-Text($Value) { if ($null -eq $Value) { $null } else { $t = ([string]$Value).Trim(); if ($t) { $t } else { $null } } }

$collected = [System.Collections.Generic.List[object]]::new()
$seen = [System.Collections.Generic.HashSet[string]]::new()
$next = $endpoint
$pages = 0
while ($next) {
    if (-not $seen.Add($next)) { throw "powerbi-published-to-web: the continuation address repeats ($next); paging stopped" }
    if ($pages -ge $maxPages) { throw "powerbi-published-to-web: more than $maxPages pages; paging stopped (200 requests per hour is the documented limit)" }
    $r = Invoke-MggApi -Connector powerbi -Uri $next
    $pages++
    $body = $r.Body
    # the shape is checked before anything is taken from the answer: an object where a list is expected is an error, never one row
    if ($body -isnot [System.Collections.IDictionary]) { throw "powerbi-published-to-web: page $pages is not a JSON object" }
    if (-not $body.Contains('artifactAccessEntities')) { throw "powerbi-published-to-web: page $pages has no artifactAccessEntities" }
    $list = $body['artifactAccessEntities']
    if ($null -ne $list -and ($list -is [System.Collections.IDictionary] -or $list -is [string] -or $list -isnot [System.Collections.IEnumerable])) { throw "powerbi-published-to-web: artifactAccessEntities on page $pages is not a list" }
    foreach ($e in @($list)) {
        if ($e -isnot [System.Collections.IDictionary]) { throw "powerbi-published-to-web: an entry on page $pages is not an object" }
        if (-not (Get-Text $e['artifactId'])) { throw "powerbi-published-to-web: an entry on page $pages has no artifactId" }
        $sh = $e['sharer']
        if ($null -ne $sh -and $sh -isnot [System.Collections.IDictionary]) { throw "powerbi-published-to-web: the sharer of an entry on page $pages is not an object" }
        $collected.Add([ordered]@{
            ArtifactId = (Get-Text $e['artifactId']); ArtifactName = (Get-Text $e['displayName']); ArtifactType = (Get-Text $e['artifactType'])
            AccessRight = (Get-Text $e['accessRight']); ShareType = (Get-Text $e['shareType']); Exposure = $exposure
            SharerIdentifier = $(if ($sh) { Get-Text $sh['identifier'] }); SharerGraphId = $(if ($sh) { Get-Text $sh['graphId'] })
            SharerDisplayName = $(if ($sh) { Get-Text $sh['displayName'] }); SharerMail = $(if ($sh) { Get-Text $sh['emailAddress'] })
            SharerPrincipalType = $(if ($sh) { Get-Text $sh['principalType'] }); SharerUserType = $(if ($sh) { Get-Text $sh['userType'] }) })
    }
    # the next page: the answer's own address when it names this endpoint, else the token on the own address
    $next = $null
    $uri = Get-Text $body['continuationUri']; $token = Get-Text $body['continuationToken']
    if ($uri -and $uri -match 'widelySharedArtifacts/publishedToWeb\?' -and $uri -match '^https://api\.powerbi\.com/') { $next = $uri }
    elseif ($token) { $next = $endpoint + '?continuationToken=' + $token }
    elseif ($uri) { throw "powerbi-published-to-web: the continuation address on page $pages does not name this endpoint and no token came with it" }
}

foreach ($row in $collected) { Write-MggRow -Table PowerBi_PublishedToWeb -Row $row }
