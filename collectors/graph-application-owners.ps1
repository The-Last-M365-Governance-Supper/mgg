<#mgg
name: graph-application-owners
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Entra_ApplicationOwner, Entra_ApplicationOwnerVisit
indexes: Entra_ApplicationOwner(ApplicationId), Entra_ApplicationOwner(OwnerId), Entra_ApplicationOwnerVisit(ApplicationId)
keys: from Entra_Application_Current select Id
permissions: Microsoft Graph Application.Read.All (application) for the owners' ids and types; add User.Read.All or Directory.Read.All to also get the name and state of user owners
purpose: Who owns each app registration, so a finding about an app can be sent to someone.
source: Microsoft Graph GET /applications/{id}/owners, one call per application
description: Owners of every application, one row per owner, one call per application. Item key = application object id. A user owner comes back as an id only unless the app may read users.
#>
param($Item, $Context)

# A visit, not $expand=owners on the application list: the owners of an application are a short list, but an expand on a list
# is limited (the docs give no number; 20 is the usual limit) and silently cuts a longer list. One call per application is exact.
# An owner is a user or a service principal. With Application.Read.All alone Graph returns a user owner as @odata.type and id only
# (other properties null): that is a normal answer, it is landed as it is, and the name columns stay empty.
# VERIFY ON TENANT: that $select=id,displayName,userPrincipalName,accountEnabled is accepted on a collection that can hold both
# users and service principals (if it answers 400, remove the $select: the default properties of a user already hold the name and UPN).
$appId = ([string]$Item.key).Trim()
if ($appId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not an application object id: $appId"
}
# 404 is an answer: the application was deleted after the application sweep. Only the first page may answer it.
$res = @{}
$owners = @(Invoke-MggPaged -Connector graph -Uri "/applications/$appId/owners?`$select=id,displayName,userPrincipalName,accountEnabled" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_ApplicationOwnerVisit -Row ([ordered]@{ ApplicationId = $appId; State = 'NotFound'; OwnerCount = $null; ErrorCode = $res.code })
    return
}
foreach ($o in $owners) {
    $type = [string]$o['@odata.type']
    if ($type.StartsWith('#microsoft.graph.')) { $type = $type.Substring('#microsoft.graph.'.Length) }
    Write-MggRow -Table Entra_ApplicationOwner -Require OwnerId -Row ([ordered]@{
        ApplicationId = $appId; OwnerId = $o['id']; OwnerType = $(if ($type) { $type } else { $null })
        DisplayName = $o['displayName']; UserPrincipalName = $o['userPrincipalName']; AccountEnabled = $o['accountEnabled'] })
}
Write-MggRow -Table Entra_ApplicationOwnerVisit -Row ([ordered]@{ ApplicationId = $appId; State = 'Active'; OwnerCount = $owners.Count })
