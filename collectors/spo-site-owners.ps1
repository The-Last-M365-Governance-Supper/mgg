<#mgg
name: spo-site-owners
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SiteOwner, Spo_SiteOwnerVisit
indexes: Spo_SiteOwner(SiteId), Spo_SiteOwner(SiteUrl), Spo_SiteOwner(ObjectId), Spo_SiteOwnerVisit(SiteId)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: Who administers and who owns each site, so a finding about a site can be sent to someone.
source: SharePoint REST GET /_api/web/siteusers (administrators) and /_api/web/AssociatedOwnerGroup/users, per site
description: Site collection administrators and members of the associated owners group of a site collection, one row per principal. Item key = site URL.
#>
param($Item, $Context)

$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid   = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
$select = '$select=Id,Title,Email,LoginName,PrincipalType,IsSiteAdmin,UserPrincipalName,AadObjectId'

function ConvertTo-OwnerRow([string]$Role, $u) {
    # SharePoint user row -> principal. ObjectId = Entra object id (users: AadObjectId; groups: the GUID in the claim).
    $login = [string]$u['LoginName']
    $aad   = $u['AadObjectId']
    $oid   = if ($aad -is [System.Collections.IDictionary]) { [string]$aad['NameId'] } elseif ($aad) { [string]$aad } else { '' }
    $type  = 'unknown'; $principalGroup = $null
    if     ([int]$u['PrincipalType'] -eq 8)                                            { $type = 'spgroup'; $oid = '' }
    elseif ($login -match "^c:0o\.c\|federateddirectoryclaimprovider\|($guid)(_o)?$")  { $principalGroup = $Matches[1].ToLowerInvariant(); $oid = $principalGroup
                                                                                         $type = if ($Matches[2]) { 'm365group-owners' } else { 'm365group-members' } }
    elseif ($login -match "^c:0t\.c\|tenant\|($guid)$")                                { $type = 'securitygroup'; $oid = $Matches[1] }
    elseif ($login -match '^i:0#\.f\|membership\|(.+)$')                               { $type = if ($Matches[1] -like '*#ext#*') { 'guest' } else { 'user' } }
    elseif ($login -match '^i:0i\.t\|')                                                { $type = 'app' }
    elseif ($login -like 'c:0(.s|true*')                                               { $type = 'everyone' }
    elseif ($login -like '*spo-grid-all-users*')                                       { $type = 'everyone-except-external' }
    [ordered]@{
        SiteId = $siteId; SiteUrl = $siteUrl; Role = $Role
        Login = $login; PrincipalType = $type
        ObjectId = $(if ($oid -match "^$guid$") { $oid.ToLowerInvariant() } else { $null })
        GroupId = $principalGroup; SpUserId = $u['Id']; DisplayName = $u['Title']; Email = $u['Email']; Upn = $u['UserPrincipalName']
    }
}

# 1. the site: a deleted or locked site is an answer, not a failure
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    Write-MggRow -Table Spo_SiteOwnerVisit -Row ([ordered]@{
        SiteId = $null; SiteUrl = $siteUrl; State = $(if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }); GroupId = $null; HasOwnersGroup = $null })
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$siteId  = "$($s.Body['Id'])".ToLowerInvariant()
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
if ($groupId -notmatch "^$guid$" -or $groupId -eq '00000000-0000-0000-0000-000000000000') { $groupId = $null }

# 2. site collection administrators
$admins = [System.Collections.Generic.List[object]]::new()
$null = Get-MggAll -Connector spo -SiteUrl $siteUrl -Uri ('/_api/web/siteusers?$filter=IsSiteAdmin eq true&' + $select) -OnPage {
    param($values)
    foreach ($u in $values) { $admins.Add($u) }
}

# 3. members of the associated owners group. A site can have none: 404, or 200 without a value list.
# VERIFY ON TENANT: which of the two a site without an owners group answers.
$res = @{}
$owners = @(Invoke-MggPaged -Connector spo -SiteUrl $siteUrl -Uri ('/_api/web/AssociatedOwnerGroup/users?' + $select) -AllowStatus 404 -Result $res)
$hasOwnersGroup = [bool]($res.status -ne 404 -and $res.hasValue)         # hasValue: the first page held a value list (a 200 without one is a site with no owners group)
if (-not $hasOwnersGroup) { $owners = @() }

foreach ($u in $admins) { if ($u) { Write-MggRow -Table Spo_SiteOwner -Require Login -Row (ConvertTo-OwnerRow 'SiteAdmin' $u) } }
foreach ($u in $owners) { if ($u) { Write-MggRow -Table Spo_SiteOwner -Require Login -Row (ConvertTo-OwnerRow 'OwnersGroup' $u) } }
Write-MggRow -Table Spo_SiteOwnerVisit -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; State = 'Active'; GroupId = $groupId; HasOwnersGroup = $hasOwnersGroup })
