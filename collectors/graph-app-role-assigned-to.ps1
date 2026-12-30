<#mgg
name: graph-app-role-assigned-to
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_AppRoleAssignedTo, Entra_AppRoleAssignedToVisit
indexes: Entra_AppRoleAssignedTo(ServicePrincipalId), Entra_AppRoleAssignedTo(PrincipalId), Entra_AppRoleAssignedToVisit(ServicePrincipalId)
keys: from Entra_ServicePrincipal_Current select Id where ServicePrincipalType = 'Application'
permissions: Microsoft Graph Application.Read.All (application)
purpose: Which users, groups and applications are assigned to each enterprise application, the other direction of the app role assignments feed; no shipped report reads it yet.
source: Microsoft Graph GET /servicePrincipals/{id}/appRoleAssignedTo, one call per service principal
description: Who is assigned to each enterprise application (service principal as the RESOURCE): users, groups and, when asked for, client service principals, one row per assignment, one call per service principal. The other direction of graph-app-role-assignments. Item key = service principal object id.
#>
param($Item, $Context)

# Learn page: "List appRoleAssignments granted for a service principal - Microsoft Graph v1.0" (serviceprincipal-list-approleassignedto), checked 2026-12-25.
#   GET /servicePrincipals/{id}/appRoleAssignedTo, v1.0. Least privileged application permission: Application.Read.All. No licence prerequisite is stated.
#   Query options named: $select and $filter (eq, startswith). The page says recent changes can lag (eventual consistency).
#   Properties (appRoleAssignment): id, appRoleId, createdDateTime, deletedDateTime, principalDisplayName, principalId, principalType (User | Group | ServicePrincipal), resourceDisplayName, resourceId.
#   appRoleId 00000000-0000-0000-0000-000000000000 = assigned without a specific role (default access); landed as it is.
# SETTING includeServicePrincipalAssignees (default false): assignments whose principal is a service principal are the application permissions of OTHER apps on this one (for Microsoft
#   Graph that is very many rows) and are already landed from the client side by graph-app-role-assignments. Off by default: users and groups only. VisitedCount says how many came back,
#   AssignmentCount how many were landed. Set it to true to land them too.
# The keys are the service principals of type Application (enterprise applications, Microsoft's too). Managed identities and legacy principals are not visited.
# VERIFY ON TENANT: that $select is accepted on this collection (the page names it); the page size; that a group's members are NOT listed here (only the group itself is the assignee).
$spId = ([string]$Item.key).Trim()
if ($spId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a service principal object id: $spId"
}
$withSp = ($Context.settings.includeServicePrincipalAssignees -eq $true)
$res = @{}
$list = @(Invoke-MggPaged -Connector graph -Uri "/servicePrincipals/$spId/appRoleAssignedTo?`$select=id,appRoleId,principalId,principalType,principalDisplayName,resourceId,resourceDisplayName,createdDateTime,deletedDateTime" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_AppRoleAssignedToVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'NotFound'; VisitedCount = $null; AssignmentCount = $null; ErrorCode = $res.code })
    return
}
$landed = 0
foreach ($a in $list) {
    if (-not $withSp -and "$($a['principalType'])" -eq 'ServicePrincipal') { continue }
    $landed++
    Write-MggRow -Table Entra_AppRoleAssignedTo -Require AssignmentId, PrincipalId -Row ([ordered]@{
        ServicePrincipalId = $spId; AssignmentId = $a['id']; AppRoleId = $a['appRoleId']; PrincipalId = $a['principalId']
        PrincipalType = $a['principalType']; PrincipalDisplayName = $a['principalDisplayName']; ResourceId = $a['resourceId']
        ResourceDisplayName = $a['resourceDisplayName']; CreatedDateTime = $a['createdDateTime'] })
}
Write-MggRow -Table Entra_AppRoleAssignedToVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'Active'; VisitedCount = $list.Count; AssignmentCount = $landed })
