<#mgg
name: graph-service-principal-owners
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_ServicePrincipalOwner, Entra_ServicePrincipalOwnerVisit
indexes: Entra_ServicePrincipalOwner(ServicePrincipalId), Entra_ServicePrincipalOwner(OwnerId), Entra_ServicePrincipalOwnerVisit(ServicePrincipalId)
keys: from Entra_ServicePrincipal_Current select Id
permissions: Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
purpose: Who owns each service principal (enterprise application), so a finding about it can be sent to someone.
source: Microsoft Graph GET /servicePrincipals/{id}/owners, one call per service principal
description: Owners of every service principal, one row per owner, one call per service principal (as many calls as the tenant has service principals: use the visit budget). Item key = service principal object id.
#>
param($Item, $Context)

# Same shape as graph-application-owners, for GET /servicePrincipals/{id}/owners. Use a time budget (visitBudgetMinutes) on a large tenant;
# each item's state is saved with its rows, so the next pass resumes where this one stopped.
# VERIFY ON TENANT: the $select on a collection of mixed object types (see graph-application-owners).
$spId = ([string]$Item.key).Trim()
if ($spId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a service principal object id: $spId"
}
$res = @{}
$owners = @(Invoke-MggPaged -Connector graph -Uri "/servicePrincipals/$spId/owners?`$select=id,displayName,userPrincipalName,accountEnabled" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_ServicePrincipalOwnerVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'NotFound'; OwnerCount = $null; ErrorCode = $res.code })
    return
}
foreach ($o in $owners) {
    $type = [string]$o['@odata.type']
    if ($type.StartsWith('#microsoft.graph.')) { $type = $type.Substring('#microsoft.graph.'.Length) }
    Write-MggRow -Table Entra_ServicePrincipalOwner -Require OwnerId -Row ([ordered]@{
        ServicePrincipalId = $spId; OwnerId = $o['id']; OwnerType = $(if ($type) { $type } else { $null })
        DisplayName = $o['displayName']; UserPrincipalName = $o['userPrincipalName']; AccountEnabled = $o['accountEnabled'] })
}
Write-MggRow -Table Entra_ServicePrincipalOwnerVisit -Row ([ordered]@{ ServicePrincipalId = $spId; State = 'Active'; OwnerCount = $owners.Count })
