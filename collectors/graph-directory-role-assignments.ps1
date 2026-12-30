<#mgg
name: graph-directory-role-assignments
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_DirectoryRoleAssignment, Entra_DirectoryRoleDefinition
indexes: Entra_DirectoryRoleAssignment(PrincipalId), Entra_DirectoryRoleAssignment(RoleDefinitionId), Entra_DirectoryRoleDefinition(Id)
permissions: Microsoft Graph RoleManagement.Read.Directory (application)
purpose: Who holds which Entra administrator role, so privileged access can be reviewed.
source: Microsoft Graph GET /roleManagement/directory/roleDefinitions and /roleManagement/directory/roleAssignments
description: Active Entra directory role assignments of every principal (users, groups, service principals; the column PrincipalType says which) and the role definitions. Eligible (PIM) assignments are not read.
#>
param($Item, $Context)

# GET /roleManagement/directory/roleAssignments?$expand=principal and GET /roleManagement/directory/roleDefinitions (both v1.0).
# All principal types are landed (nothing is filtered here); the report keeps the service principals. The expanded principal
# holds the full object, but only its id, type, display name and (for a service principal) appId are kept.
# $select names exactly what is landed (the expanded principal is read for its id, type, display name and appId). A row without its id is skipped by the checks below
# and the three ids of an assignment (PrincipalId, RoleDefinitionId, DirectoryScopeId) are required by -Require: a row without them fails the load.
# VERIFY ON TENANT: that $select combined with $expand=principal is accepted (if it answers 400, drop the $select of the assignments only; the landing does not change), and
# that $expand=principal answers '#microsoft.graph.servicePrincipal' as @odata.type for a service principal
# (the docs show only a user sample), and that the list is complete without $top (paging is not documented for it).
$null = Get-MggAll -Connector graph -Uri '/roleManagement/directory/roleDefinitions?$select=id,displayName,description,isBuiltIn,isEnabled,isPrivileged,templateId' -OnPage {
    param($values)
    foreach ($d in $values) {
        if (-not $d -or -not $d['id']) { continue }
        Write-MggRow -Table Entra_DirectoryRoleDefinition -Require Id -Row ([ordered]@{
            Id = $d['id']; DisplayName = $d['displayName']; Description = $d['description']; IsBuiltIn = $d['isBuiltIn']
            IsEnabled = $d['isEnabled']; IsPrivileged = $d['isPrivileged']; TemplateId = $d['templateId'] })
    }
}
$null = Get-MggAll -Connector graph -Uri '/roleManagement/directory/roleAssignments?$select=id,principalId,roleDefinitionId,directoryScopeId,appScopeId&$expand=principal' -OnPage {
    param($values)
    foreach ($a in $values) {
        if (-not $a -or -not $a['id']) { continue }
        $p = $a['principal']
        $type = if ($p) { [string]$p['@odata.type'] } else { '' }
        if ($type.StartsWith('#microsoft.graph.')) { $type = $type.Substring('#microsoft.graph.'.Length) }
        Write-MggRow -Table Entra_DirectoryRoleAssignment -Require Id, PrincipalId, RoleDefinitionId -Row ([ordered]@{
            Id = $a['id']; PrincipalId = $a['principalId']; RoleDefinitionId = $a['roleDefinitionId']; DirectoryScopeId = $a['directoryScopeId']
            AppScopeId = $a['appScopeId']
            PrincipalType = $(if ($type) { $type } else { $null })
            PrincipalDisplayName = if ($p) { $p['displayName'] } else { $null }
            PrincipalAppId = if ($p) { $p['appId'] } else { $null } })
    }
}
