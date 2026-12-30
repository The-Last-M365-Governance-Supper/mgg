<#mgg
name: graph-assigned-group-sizes
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_AssignedGroup, Entra_AssignedGroupVisit
indexes: Entra_AssignedGroup(GroupId), Entra_AssignedGroupVisit(GroupId)
keys: from Entra_AppRoleAssignedTo_Current select PrincipalId where PrincipalType = 'Group'
permissions: Microsoft Graph Group.Read.All (application)
purpose: How many members each group has, and whether it is dynamic, for the groups an enterprise application is assigned to; no shipped report reads it yet.
source: Microsoft Graph GET /groups/{id} and /groups/{id}/transitiveMembers/$count, one group at a time
description: Size and kind of every group that an enterprise application is assigned to (from graph-app-role-assigned-to): transitive member count and whether the group is dynamic. One row per distinct group, two calls per group. Item key = group object id.
#>
param($Item, $Context)

# Learn pages checked 2026-12-25:
#   "List group transitive members - Microsoft Graph v1.0": GET /groups/{id}/transitiveMembers/$count with header ConsistencyLevel: eventual answers text/plain, e.g. 893.
#       Least privileged application permission there: GroupMember.ReadBasic.All (higher: Group.Read.All, GroupMember.Read.All, Directory.Read.All, ...). No licence prerequisite is stated.
#       The members counted are "a flat list of all nested members" of every type a group can hold (users, devices, contacts, nested groups): the count is NOT a count of people.
#   "Get group - Microsoft Graph v1.0": GET /groups/{id}?$select=... ; its permission table is odd (it names Group-NestingSupport.ReadWrite.All as least privileged), so this feed asks for
#       Group.Read.All, which the groups feed already holds and which covers both calls.
#   "group resource type - Microsoft Graph v1.0": groupTypes containing DynamicMembership = dynamic membership, otherwise static; membershipRule; membershipRuleProcessingState On | Paused.
# Item states: Active (group read, count read), NotFound (the group is gone: 404 on the group), CountRefused (the group is read, the count was refused; MemberCount stays empty and ErrorCode says why).
#   A refusal of one group is recorded for that group only. If the permission is missing the runner ends the feed after three refused items in a row ("not collected").
# VERIFY ON TENANT: that ConsistencyLevel: eventual with /$count answers for a group of the tenant and returns a plain number; whether a dynamic group with processing Paused returns a count;
#   whether the count includes nested groups and devices (the page says "all nested members").
$gid = ([string]$Item.key).Trim().ToLowerInvariant()
if ($gid -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') { Stop-MggItem -Fail "Item key is not a group object id: $gid" }
$g = Invoke-MggApi -Connector graph -Uri ("/groups/$gid" + '?$select=id,displayName,groupTypes,membershipRule,membershipRuleProcessingState') -AllowStatus 404
if ($g.Status -eq 404) {
    $code = $null; try { $code = $g.Body['error']['code'] } catch { }
    Write-MggRow -Table Entra_AssignedGroupVisit -Row ([ordered]@{ GroupId = $gid; State = 'NotFound'; HttpStatus = 404; ErrorCode = $code })
    return
}
$b = $g.Body
$types = @($b['groupTypes'] | Where-Object { $_ })
$dynamic = [bool](@($types | Where-Object { $_ -ceq 'DynamicMembership' }).Count -gt 0)
$count = $null; $state = 'Active'; $code = $null; $status = 200
$c = Invoke-MggApi -Connector graph -Uri "/groups/$gid/transitiveMembers/`$count" -Headers @{ ConsistencyLevel = 'eventual' } -NotJson -AllowStatus 400, 403, 404
if ($c.Status -eq 200 -and ([string]$c.Raw).Trim() -match '^\d+$') { $count = [int]([string]$c.Raw).Trim() }
else {
    $state = 'CountRefused'; $status = $c.Status
    try { $code = $c.Body['error']['code'] } catch { }
    if (-not $code -and $c.Raw) { try { $code = ($c.Raw | ConvertFrom-Json).error.code } catch { } }
}
Write-MggRow -Table Entra_AssignedGroup -Require GroupId -Row ([ordered]@{
    GroupId = $b['id']; DisplayName = $b['displayName']; GroupTypes = ($types -join ','); IsDynamic = $dynamic
    MembershipRule = $b['membershipRule']; MembershipRuleProcessingState = $b['membershipRuleProcessingState']; TransitiveMemberCount = $count })
Write-MggRow -Table Entra_AssignedGroupVisit -Row ([ordered]@{ GroupId = $gid; State = $state; HttpStatus = $status; ErrorCode = $code })
