<#mgg
name: graph-group-owners
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_GroupOwner, Entra_GroupOwnerVisit
indexes: Entra_GroupOwner(GroupId), Entra_GroupOwner(OwnerId), Entra_GroupOwnerVisit(GroupId)
keys: from Entra_Group_Current select id
permissions: Microsoft Graph Group.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
purpose: Who owns each group, so a finding about a group can be sent to someone.
source: Microsoft Graph GET /groups/{id}/owners, one call per group
description: Owners of every group, one row per owner, one call per group. Item key = group object id. The members (and nested groups) of a group are already landed by graph-groups; the owners are not part of its delta query.
#>
param($Item, $Context)

# A visit over the groups of graph-groups: the owners of a group are a short list that /groups/delta does not carry, and $expand=owners on the
# group list is limited (and silently cuts a longer list), so it is one call per group.
# An owner is a user or a service principal. With Group.Read.All alone Graph returns a user owner as @odata.type and id only (other properties
# null): that is a normal answer, it is landed as it is, and the report takes the name and the state from the directory users instead.
# VERIFY ON TENANT:
#  1. that $select=id,displayName,userPrincipalName,accountEnabled is accepted on /groups/{id}/owners, a collection of directory objects
#     (if it answers 400, remove the $select: the default properties of a user already hold the name and user principal name).
#  2. that /groups/{id}/owners answers for every kind of group of the tenant (Microsoft 365, security, mail-enabled security and distribution
#     groups). The documentation lists the call for groups; a group that answers 404 is landed as State = NotFound, any other answer is an error.
#  3. that the owners of a group synced from an on-premises directory are returned (or are empty): the report treats such a group's owner list as
#     "managed on premises" and does not call a synced group without owners ownerless.
$groupId = ([string]$Item.key).Trim()
if ($groupId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a group object id: $groupId"
}
# 404 is an answer: the group was deleted after the group sweep. Only the first page may answer it.
$res = @{}
$owners = @(Invoke-MggPaged -Connector graph -Uri "/groups/$groupId/owners?`$select=id,displayName,userPrincipalName,accountEnabled&`$top=100" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_GroupOwnerVisit -Row ([ordered]@{ GroupId = $groupId; State = 'NotFound'; OwnerCount = $null; ErrorCode = $res.code })
    return
}
foreach ($o in $owners) {
    $type = [string]$o['@odata.type']
    if ($type.StartsWith('#microsoft.graph.')) { $type = $type.Substring('#microsoft.graph.'.Length) }
    Write-MggRow -Table Entra_GroupOwner -Require OwnerId -Row ([ordered]@{
        GroupId = $groupId; OwnerId = $o['id']; OwnerType = $(if ($type) { $type } else { $null })
        DisplayName = $o['displayName']; UserPrincipalName = $o['userPrincipalName']; AccountEnabled = $o['accountEnabled'] })
}
Write-MggRow -Table Entra_GroupOwnerVisit -Row ([ordered]@{ GroupId = $groupId; State = 'Active'; OwnerCount = $owners.Count })
