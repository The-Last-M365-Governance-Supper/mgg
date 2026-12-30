<#mgg
name: spo-site-access
shape: visit
completeness: loop
connector: spo
cadenceMinutes: 10080
tables: Spo_SiteRoleAssignment, Spo_SiteGroupMember, Spo_SiteAccessVisit
indexes: Spo_SiteRoleAssignment(SiteId), Spo_SiteRoleAssignment(SiteUrl), Spo_SiteRoleAssignment(LoginName), Spo_SiteGroupMember(SiteId), Spo_SiteGroupMember(SiteUrl), Spo_SiteGroupMember(LoginName), Spo_SiteAccessVisit(SiteId), Spo_SiteAccessVisit(SiteUrl)
keys: from Spo_Site_Current select WebUrl where IsPersonalSite = 0
maxAttempts: 3
permissions: SharePoint Sites.FullControl.All (application)
purpose: Who holds a role on the root of each site, directly or through a SharePoint group, so site access can be reviewed.
source: SharePoint REST GET /_api/web/roleassignments and the members of each SharePoint group, per site
description: Who holds a role on the root web of a site collection: the role assignments (one row per principal and role) and the members of each SharePoint site group that holds a role. Item key = site URL.
#>
param($Item, $Context)

# What this reads (GET only). The permissions of the ROOT WEB of each site collection, which is where "Everyone" and "Everyone except external users" are normally granted:
#   GET /_api/web/roleassignments?$expand=Member,RoleDefinitionBindings        every principal that holds a role on the web, with the roles
#   GET /_api/web/sitegroups/getbyid(<id>)/users                                the members of each SharePoint group among them
# Not read here, on purpose: unique permissions below the root web (subsites, lists, folders, files) and sharing links. Those need a deep scan of every item;
# a site that looks closed here can still hold an open folder. Entra group membership is not expanded either (a group claim is landed as the one principal it is).
# Documentation: SharePoint REST service https://learn.microsoft.com/en-us/sharepoint/dev/sp-add-ins/get-to-know-the-sharepoint-rest-service ,
#   permissions by REST https://learn.microsoft.com/en-us/sharepoint/dev/sp-add-ins/set-custom-permissions-on-a-list-by-using-the-rest-interface (roleassignments, RoleDefinitionBindings),
#   role types https://learn.microsoft.com/en-us/previous-versions/office/sharepoint-csom/ee536725(v=office.15) (RoleTypeKind 1 = Guest = Limited Access, 2 Reader, 3 Contributor, 4 WebDesigner, 5 Administrator = Full Control).
# VERIFY ON TENANT: that $expand=Member,RoleDefinitionBindings with a $select of Member/... and RoleDefinitionBindings/... answers one entry per principal with Member (Id, LoginName,
#   Title, Email, PrincipalType) and RoleDefinitionBindings (Id, Name, RoleTypeKind, Hidden, BasePermissions {Low, High} as text) in odata=nometadata JSON; that $top=500 and a
#   next link (odata.nextLink) are honoured for this collection; that /sitegroups/getbyid(<id>)/users pages the same way.
# VERIFY ON TENANT: the login names of the two "everyone" principals: Everyone = c:0(.s|true , Everyone except external users = c:0-.f|rolemanager|spo-grid-all-users/<tenant id>.
#   The collector lands the login name as it comes; the report (reports\sites\views.sql, Site_Access) recognises them.
# VERIFY ON TENANT: that SharePoint answers PrincipalType 8 for a SharePoint group, 1 for a user, 4 for a security group (the collector only uses 8 to know which principals to expand).
# Settings (config\mgg.json, collectors.spo-site-access): maxRowsPerSite (default 20000: role rows plus group member rows) and maxMinutesPerSite (default 10). A site that reaches
#   either is landed as far as it was read and marked Truncated = 1 in the visit row: what is missing is the tail of the member lists, not the assignments (they are read first).
$siteUrl = ([string]$Item.key).Trim().TrimEnd('/')
if ($siteUrl -notmatch '^https://[a-z0-9-]+\.sharepoint\.com(/|$)') {
    Stop-MggItem -Fail "Item key is not a SharePoint Online site URL: $siteUrl"
}
$guid = '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
$maxRows = 20000; $maxMinutes = 10
if ($Context -and $Context.settings) {
    $v = 0; if ([int]::TryParse([string]$Context.settings['maxRowsPerSite'], [ref]$v) -and $v -gt 0) { $maxRows = $v }
    $v = 0; if ([int]::TryParse([string]$Context.settings['maxMinutesPerSite'], [ref]$v) -and $v -gt 0) { $maxMinutes = $v }
}
$pageSize = 500

function ConvertTo-Text([object]$Value) {
    if ($null -eq $Value) { return $null }
    $t = ([string]$Value).Trim()
    if ($t -eq '') { $null } else { $t }
}
function Read-Pages([string]$FirstUri, [int]$MaxValues) {
    # The paging helper of the HTTP module (Invoke-MggPaged: repeated next link, empty pages with a next link, run deadline); -MaxValues is the cap, it stops after the page that
    # brings the count to it. Returns the values read, the number of pages, Missing = 1 when the first page answered 404 and Capped = the service had more.
    $res = @{}
    $values = @(Invoke-MggPaged -Connector spo -SiteUrl $siteUrl -Uri $FirstUri -AllowStatus 404 -MaxValues $MaxValues -Result $res)
    @{ Values = $values; Pages = $res.pages; Missing = [int]($res.status -eq 404); Capped = [bool]$res.capped }
}

# 1. the site: a deleted or locked site is an answer, not a failure
$s = Invoke-MggApi -Connector spo -SiteUrl $siteUrl -Uri '/_api/site?$select=Id,GroupId' -AllowStatus 404, 423
if ($s.Status -in 404, 423) {
    Write-MggRow -Table Spo_SiteAccessVisit -Row ([ordered]@{
        SiteId = $null; SiteUrl = $siteUrl; State = $(if ($s.Status -eq 404) { 'Deleted' } else { 'Locked' }); GroupId = $null
        Assignments = 0; RoleRows = 0; SiteGroups = 0; GroupsNotRead = 0; MemberRows = 0; Pages = 0; Truncated = 0; TruncatedReason = $null })
    return
}
if (-not $s.Body -or -not $s.Body['Id']) { throw "No site id in the answer of /_api/site for $siteUrl" }
$siteId  = "$($s.Body['Id'])".ToLowerInvariant()
$groupId = "$($s.Body['GroupId'])".ToLowerInvariant()
if ($groupId -notmatch $guid -or $groupId -eq '00000000-0000-0000-0000-000000000000') { $groupId = $null }

$started = [datetime]::UtcNow
$truncated = 0; $reason = $null
$roleRows = [System.Collections.Generic.List[object]]::new()
$memberRows = [System.Collections.Generic.List[object]]::new()
$principals = [System.Collections.Generic.HashSet[string]]::new()
$spGroups = [System.Collections.Generic.List[object]]::new()

# 2. the role assignments of the root web: every principal that holds a role, one row per principal and role.
$uri = '/_api/web/roleassignments?$expand=Member,RoleDefinitionBindings&$select=PrincipalId,Member/Id,Member/LoginName,Member/Title,Member/Email,Member/PrincipalType,Member/IsHiddenInUI,' +
       'RoleDefinitionBindings/Id,RoleDefinitionBindings/Name,RoleDefinitionBindings/RoleTypeKind,RoleDefinitionBindings/Hidden,RoleDefinitionBindings/BasePermissions&$top=' + $pageSize
$ra = Read-Pages $uri $maxRows       # one value = one principal; a principal can hold several roles, so the row count can pass the cap by a few
$pages = $ra.Pages
if ($ra.Capped) { $truncated = 1; $reason = "maxRowsPerSite $maxRows" }
foreach ($a in $ra.Values) {
    $m = $a['Member']
    if ($m -isnot [System.Collections.IDictionary]) { continue }
    $principalId = $a['PrincipalId']; if ($null -eq $principalId) { $principalId = $m['Id'] }
    $ptype = $m['PrincipalType']
    $null = $principals.Add([string]$principalId)
    if ([int]$ptype -eq 8 -and ([string]$principalId) -match '^\d{1,9}$') { $spGroups.Add(@{ Id = [string]$principalId; Title = (ConvertTo-Text $m['Title']) }) }
    foreach ($rd in @($a['RoleDefinitionBindings'])) {
        if ($rd -isnot [System.Collections.IDictionary]) { continue }
        $bp = $rd['BasePermissions']
        $roleRows.Add([ordered]@{
            SiteId = $siteId; SiteUrl = $siteUrl; PrincipalId = $principalId; PrincipalType = $ptype
            LoginName = (ConvertTo-Text $m['LoginName']); Title = (ConvertTo-Text $m['Title']); Email = (ConvertTo-Text $m['Email']); IsHiddenInUI = $m['IsHiddenInUI']
            RoleId = $rd['Id']; RoleName = (ConvertTo-Text $rd['Name']); RoleTypeKind = $rd['RoleTypeKind']; RoleHidden = $rd['Hidden']
            BasePermissionsLow = $(if ($bp -is [System.Collections.IDictionary]) { ConvertTo-Text $bp['Low'] } else { $null })
            BasePermissionsHigh = $(if ($bp -is [System.Collections.IDictionary]) { ConvertTo-Text $bp['High'] } else { $null })
        })
    }
}

# 3. the members of each SharePoint group that holds a role (a group is read once, however many roles it holds)
$groupsRead = 0; $groupsNotRead = 0
$done = [System.Collections.Generic.HashSet[string]]::new()
foreach ($g in $spGroups) {
    if ($truncated -eq 1) { break }
    if (-not $done.Add($g.Id)) { continue }
    if (([datetime]::UtcNow - $started).TotalMinutes -ge $maxMinutes) { $truncated = 1; $reason = "maxMinutesPerSite $maxMinutes"; break }
    $room = $maxRows - ($roleRows.Count + $memberRows.Count)
    if ($room -le 0) { $truncated = 1; $reason = "maxRowsPerSite $maxRows"; break }
    $gm = Read-Pages ('/_api/web/sitegroups/getbyid(' + $g.Id + ')/users?$select=Id,LoginName,Title,Email,PrincipalType,UserPrincipalName,IsHiddenInUI&$top=' + $pageSize) $room
    if ($gm.Missing -eq 1) { $groupsNotRead++; $pages += $gm.Pages; continue }
    $groupsRead++; $pages += $gm.Pages
    foreach ($u in $gm.Values) {
        $memberRows.Add([ordered]@{
            SiteId = $siteId; SiteUrl = $siteUrl; GroupId = [int]$g.Id; GroupTitle = $g.Title; MemberId = $u['Id']
            LoginName = (ConvertTo-Text $u['LoginName']); PrincipalType = $u['PrincipalType']; Title = (ConvertTo-Text $u['Title']); Email = (ConvertTo-Text $u['Email'])
            UserPrincipalName = (ConvertTo-Text $u['UserPrincipalName']); IsHiddenInUI = $u['IsHiddenInUI']
        })
    }
    if ($gm.Capped) { $truncated = 1; $reason = "maxRowsPerSite $maxRows" }
}

foreach ($row in $roleRows) { Write-MggRow -Table Spo_SiteRoleAssignment -Row $row }
foreach ($row in $memberRows) { Write-MggRow -Table Spo_SiteGroupMember -Row $row }
Write-MggRow -Table Spo_SiteAccessVisit -Row ([ordered]@{
    SiteId = $siteId; SiteUrl = $siteUrl; State = 'Active'; GroupId = $groupId
    Assignments = $principals.Count; RoleRows = $roleRows.Count; SiteGroups = $groupsRead; GroupsNotRead = $groupsNotRead; MemberRows = $memberRows.Count
    Pages = $pages; Truncated = $truncated; TruncatedReason = $reason })
