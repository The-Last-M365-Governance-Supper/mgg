<#mgg
name: graph-site-app-grants
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Spo_SiteAppGrant, Spo_SiteAppGrantVisit
indexes: Spo_SiteAppGrant(SiteId), Spo_SiteAppGrant(AppId), Spo_SiteAppGrantVisit(SiteId)
keys: from Spo_Site_Current select SiteId where IsPersonalSite = 0
permissions: Microsoft Graph Sites.FullControl.All (application): a NEW grant on the Microsoft Graph resource (the spo-site-* collectors hold Sites.FullControl.All on the SharePoint resource, a different grant); the only permission Learn lists for reading site permissions; it is full control of ALL sites, even though this feed only reads
purpose: Which applications were granted access to which site through the selected-sites model (off by default); no shipped report reads it yet.
source: Microsoft Graph GET /sites/{id}/permissions, one call per site
description: OPTIONAL, OFF BY DEFAULT (setting enabled: true). The applications that were granted access to a site through the selected-sites model: one row per grant (site id, grant id, roles, application id and display name as returned), one item per site of spo-sites. Needs full control of all sites to read. Grants made on a list, folder or item are NOT shown by this read.
#>
param($Item, $Context)

# Learn pages checked 2026-12-25:
#   "List permissions - Microsoft Graph v1.0" (site-list-permissions): GET /sites/{siteId}/permissions. Application: Sites.FullControl.All is the only permission listed, "least privileged"
#       and "higher privileged: not available". Listing the permissions of SUBSITES is not supported. Sample: id, roles, grantedToIdentities and grantedToIdentitiesV2 [{ application { id, displayName } }].
#   "Overview of Selected Permissions in OneDrive and SharePoint - Microsoft Graph": roles read | write | owner | fullcontrol; grants on a list, list item, folder or file are separate
#       (POST /sites/{id}/lists/{id}/permissions and so on) and are NOT part of the site's permission list read here. Sites.Selected itself cannot read them (it is the permission being granted).
#   There is no reverse lookup from an application to its sites: every site has to be visited.
# SETTINGS
#   enabled                           default false. Off: no call, no row, the item ends Done (an absent visit row means "not collected", never "no grants"); the run log says once per load that the feed is
#                                     switched off, and the load does not count as a completed collection.
#   maxFailedPercent                  default 5. minItemsForStop default 50. When, in one pass, at least minItemsForStop sites were visited and the share of FAILED ones (NotFound, Moved, Refused)
#                                     is above maxFailedPercent, the feed stops: this item and the rest of the pass end with a Retry far beyond the wait limit (the runner ends the feed for this pass).
#   onlyWhenSelectedSitesHeld         default false. On: one read per pass of who holds the application permission Sites.Selected on Microsoft Graph; when nobody does, nothing is read (State SkippedNoHolder).
#                                     That hides leftover grants of applications that lost the permission (the grant stays on the site, the app cannot use it). Costs one big appRoleAssignedTo read per pass.
# OUTCOMES in Spo_SiteAppGrantVisit.State, kept apart: Grants (one or more found), NoGrants (the list came back empty), Moved (the site that answered is not the site asked for: a redirect stub),
#   NotFound (404), Refused (401/403; see ErrorCode), SkippedNoHolder. A refused item is recorded for that site and does not fail the others.
# Application id and display name are landed as the grant returns them; the later view takes the name from the directory. grantedToIdentitiesV2 is read first, then the deprecated grantedToIdentities.
# VERIFY ON TENANT: that /sites/{siteCollectionId} (the bare GUID of Spo_Site.SiteId) is accepted as the site address; that the site answered (GET /sites/{id}?$select=id,webUrl) carries the
#   asked-for collection id in its composite id (host,collectionId,webId); that Sites.FullControl.All (or a narrower role of the app) lists permissions on every kind of site; throttling; page size.
function Get-SiteCollectionId([string]$Composite) { $p = @($Composite -split ','); if ($p.Count -ge 2) { $p[1].Trim().ToLowerInvariant() } else { $Composite.Trim().ToLowerInvariant() } }
if ($Context.settings.enabled -ne $true) {
    # said on every item, written to the run log once per load by the runner; a load of a feed that is switched off does not count as a completed collection (it cannot allow the retention purge)
    Write-MggNote 'graph-site-app-grants is switched off (collectors.graph-site-app-grants.enabled is not true): no call made, no row written' -SwitchedOff
    return
}
$siteId = ([string]$Item.key).Trim().ToLowerInvariant()
if ($siteId -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { Stop-MggItem -Fail "Item key is not a site collection id: $siteId" }

# the pass: counters shared by the items of one load (the context object is the same for all of them)
if (-not $Context.ContainsKey('siteGrantPass')) { $Context['siteGrantPass'] = @{ total = 0; failed = 0; stopped = $false; holder = $null } }
$pass = $Context['siteGrantPass']
if ($pass.stopped) { Stop-MggItem -Retry -AfterSec 86400 'site grants: the pass was stopped because too many sites failed (see maxFailedPercent)' }

function Write-State([string]$State, $Count, $Status, $Code, [bool]$Failed) {
    $pass.total++; if ($Failed) { $pass.failed++ }
    Write-MggRow -Table Spo_SiteAppGrantVisit -Row ([ordered]@{ SiteId = $siteId; State = $State; GrantCount = $Count; HttpStatus = $Status; ErrorCode = $Code })
    $minItems = 50; if ($Context.settings.minItemsForStop -as [int]) { $minItems = [int]$Context.settings.minItemsForStop }
    $maxPct = 5.0; if ($null -ne $Context.settings.maxFailedPercent -and "$($Context.settings.maxFailedPercent)" -match '^\d+(\.\d+)?$') { $maxPct = [double]$Context.settings.maxFailedPercent }
    if ($pass.total -ge $minItems -and (100.0 * $pass.failed / $pass.total) -gt $maxPct) { $pass.stopped = $true }
}
function Get-ErrorCode($Resp) { $c = $null; try { $c = $Resp.Body['error']['code'] } catch { }; $c }

if ($Context.settings.onlyWhenSelectedSitesHeld -eq $true) {
    if ($null -eq $pass.holder) {
        $graphApp = '00000003-0000-0000-c000-000000000000'
        $sp = Invoke-MggApi -Connector graph -Uri "/servicePrincipals(appId='$graphApp')?`$select=id,appRoles"
        $roleId = $null
        foreach ($r in @($sp.Body['appRoles'])) { if ($r -and $r['value'] -ceq 'Sites.Selected') { $roleId = [string]$r['id'] } }
        $held = $false
        if ($roleId) {
            $found = @{ n = 0 }
            $null = Invoke-MggPaged -Connector graph -Uri ("/servicePrincipals/$($sp.Body['id'])/appRoleAssignedTo?`$select=id,appRoleId,principalId") -OnPage {
                param($values) foreach ($a in $values) { if ($a -and "$($a['appRoleId'])" -eq $roleId) { $found.n++ } } }
            $held = ($found.n -gt 0)
        }
        $pass.holder = $held
    }
    if (-not $pass.holder) {
        Write-MggRow -Table Spo_SiteAppGrantVisit -Row ([ordered]@{ SiteId = $siteId; State = 'SkippedNoHolder'; GrantCount = $null; HttpStatus = $null; ErrorCode = $null })
        return
    }
}

# the site asked for must be the site that answers (a moved site can answer with a redirect stub of another site)
$s = Invoke-MggApi -Connector graph -Uri "/sites/$siteId`?`$select=id,webUrl" -AllowStatus 401, 403, 404
if ($s.Status -eq 404) { Write-State 'NotFound' $null 404 (Get-ErrorCode $s) $true; return }
if ($s.Status -in 401, 403) { Write-State 'Refused' $null $s.Status (Get-ErrorCode $s) $true; return }
$answered = Get-SiteCollectionId ([string]$s.Body['id'])
if ($answered -ne $siteId) { Write-State 'Moved' $null $s.Status ('answered by ' + $answered) $true; return }

$res = @{}
# no-select: the Learn page for site permissions says only that it "supports some of the OData query parameters"; it names none, so none is sent. The collector lands the fields of the sample.
$list = @(Invoke-MggPaged -Connector graph -Uri "/sites/$siteId/permissions" -AllowStatus 401, 403, 404 -Result $res)
if ($res.status -eq 404) { Write-State 'NotFound' $null 404 $res.code $true; return }
if ($res.status -in 401, 403) { Write-State 'Refused' $null $res.status $res.code $true; return }
$n = 0
foreach ($p in $list) {
    if (-not $p) { continue }
    $ids = @($p['grantedToIdentitiesV2']); if (@($ids | Where-Object { $_ }).Count -eq 0) { $ids = @($p['grantedToIdentities']) }
    $roles = (@($p['roles'] | Where-Object { $_ }) -join ',')
    $any = $false
    foreach ($i in $ids) {
        if (-not $i -or -not $i['application']) { continue }
        $any = $true; $n++
        Write-MggRow -Table Spo_SiteAppGrant -Require SiteId, GrantId -Row ([ordered]@{
            SiteId = $siteId; GrantId = $p['id']; Roles = $roles; AppId = $i['application']['id']; AppDisplayName = $i['application']['displayName'] })
    }
    if (-not $any) {      # a grant to something that is not an application (a user or group) is landed too, with empty application columns
        $n++
        Write-MggRow -Table Spo_SiteAppGrant -Require SiteId, GrantId -Row ([ordered]@{ SiteId = $siteId; GrantId = $p['id']; Roles = $roles; AppId = $null; AppDisplayName = $null })
    }
}
Write-State $(if ($n -gt 0) { 'Grants' } else { 'NoGrants' }) $n 200 $null $false
