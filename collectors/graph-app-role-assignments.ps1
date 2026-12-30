<#mgg
name: graph-app-role-assignments
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_AppRoleAssignment, Entra_AppRoleAssignmentVisit
indexes: Entra_AppRoleAssignment(PrincipalId), Entra_AppRoleAssignment(ResourceId), Entra_AppRoleAssignment(AppRoleId), Entra_AppRoleAssignmentVisit(ServicePrincipalId)
keys: from Entra_ServicePrincipal_Current select Id
permissions: Microsoft Graph Application.Read.All (application)
purpose: Which application permissions each service principal has been granted on other services, so broad application access can be found.
source: Microsoft Graph GET /servicePrincipals/{id}/appRoleAssignments, one call per service principal
description: Application permissions granted to each service principal (app roles it holds on resource APIs such as Microsoft Graph): one row per grant, one call per service principal. Item key = service principal object id.
#>
param($Item, $Context)

# GET /servicePrincipals/{id}/appRoleAssignments = the app roles granted TO this service principal (its application permissions).
# (appRoleAssignedTo is the other direction: who is assigned to this service principal as a resource; it is not read here.)
# AppRoleId 00000000-0000-0000-0000-000000000000 means "assigned without a specific role" (default access); it is landed as it is.
# Volume: one call per service principal (as many as the tenant has), 2 resource units each: use the visit budget.
$spId = ([string]$Item.key).Trim()
if ($spId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a service principal object id: $spId"
}
# The $select names exactly the fields that are landed below (a field that is not listed is not asked for, and one that is asked for is landed).
# VERIFY ON TENANT: that $select is accepted on this collection (the Graph PowerShell cmdlet has a -Property parameter for it).
# Invoke-MggPaged: the paging helper of the HTTP module (repeated next link, empty pages with a next link, run deadline); only the first page may answer 404.
$res = @{}
$list = @(Invoke-MggPaged -Connector graph -Uri "/servicePrincipals/$spId/appRoleAssignments?`$select=id,appRoleId,principalId,principalType,principalDisplayName,resourceId,resourceDisplayName,createdDateTime" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_AppRoleAssignmentVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'NotFound'; AssignmentCount = $null; ErrorCode = $res.code })
    return
}
foreach ($a in $list) {
    Write-MggRow -Table Entra_AppRoleAssignment -Require AssignmentId -Row ([ordered]@{
        ServicePrincipalId = $spId; AssignmentId = $a['id']; AppRoleId = $a['appRoleId']; PrincipalId = $a['principalId']
        PrincipalType = $a['principalType']; PrincipalDisplayName = $a['principalDisplayName']; ResourceId = $a['resourceId']
        ResourceDisplayName = $a['resourceDisplayName']; CreatedDateTime = $a['createdDateTime'] })
}
Write-MggRow -Table Entra_AppRoleAssignmentVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'Active'; AssignmentCount = $list.Count })
