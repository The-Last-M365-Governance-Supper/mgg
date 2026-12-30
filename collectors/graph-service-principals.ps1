<#mgg
name: graph-service-principals
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_ServicePrincipal, Entra_ServicePrincipalPassword, Entra_ServicePrincipalKey, Entra_ServicePrincipalAppRole, Entra_ServicePrincipalScope
indexes: Entra_ServicePrincipal(Id), Entra_ServicePrincipal(AppId), Entra_ServicePrincipalPassword(ServicePrincipalId), Entra_ServicePrincipalKey(ServicePrincipalId), Entra_ServicePrincipalAppRole(ServicePrincipalId), Entra_ServicePrincipalAppRole(AppId), Entra_ServicePrincipalAppRole(RoleId), Entra_ServicePrincipalScope(ServicePrincipalId), Entra_ServicePrincipalScope(AppId), Entra_ServicePrincipalScope(ScopeId)
permissions: Microsoft Graph Application.Read.All (application)
purpose: Which enterprise applications and service principals exist, with their credentials and the roles and scopes they expose, so permission ids can be shown as names.
source: Microsoft Graph GET /servicePrincipals
description: Every service principal of the tenant (enterprise apps, managed identities, Microsoft and third-party apps): one row each, plus one row per credential, per application permission (app role) it exposes and per delegated permission (scope) it exposes. The exposed roles and scopes turn permission ids into names.
#>
param($Item, $Context)

# GET /servicePrincipals (v1.0). Microsoft documents a page size of 100 for this list (not 999), so N service principals are about N/100
# pages; the answer is large because the Microsoft service principals carry hundreds of roles and scopes each.
# No secret is read: passwordCredentials come back without secretText, and the public key of a certificate is not returned by a list.
# createdDateTime is not a documented v1.0 property of a service principal and is not requested.
# VERIFY ON TENANT: that publisher information is only verifiedPublisher (publisherName is used in one docs sample but is not in the
# property table, so it is not requested), and the page size (a $top above 100 may be refused).
$select = 'id,appId,displayName,appDisplayName,servicePrincipalType,accountEnabled,appOwnerOrganizationId,tags,appRoleAssignmentRequired,signInAudience,' +
          'verifiedPublisher,preferredSingleSignOnMode,loginUrl,homepage,servicePrincipalNames,notificationEmailAddresses,description,disabledByMicrosoftStatus,' +
          'deletedDateTime,notes,passwordCredentials,keyCredentials,appRoles,oauth2PermissionScopes'
$null = Get-MggAll -Connector graph -Uri ('/servicePrincipals?$select=' + $select + '&$top=100') -OnPage {
    param($values)
    foreach ($s in $values) {
        if (-not $s -or -not $s['id']) { continue }
        $id = $s['id']; $appId = $s['appId']
        $pwds   = @($s['passwordCredentials'] | Where-Object { $_ })
        $keys   = @($s['keyCredentials'] | Where-Object { $_ })
        $roles  = @($s['appRoles'] | Where-Object { $_ })
        $scopes = @($s['oauth2PermissionScopes'] | Where-Object { $_ })
        $vp = $s['verifiedPublisher']
        Write-MggRow -Table Entra_ServicePrincipal -Row ([ordered]@{
            Id = $id; AppId = $appId; DisplayName = $s['displayName']; AppDisplayName = $s['appDisplayName']
            ServicePrincipalType = $s['servicePrincipalType']; AccountEnabled = $s['accountEnabled']
            AppOwnerOrganizationId = $s['appOwnerOrganizationId']; Tags = $s['tags']
            AppRoleAssignmentRequired = $s['appRoleAssignmentRequired']; SignInAudience = $s['signInAudience']
            VerifiedPublisherName = if ($vp) { $vp['displayName'] } else { $null }
            VerifiedPublisherId   = if ($vp) { $vp['verifiedPublisherId'] } else { $null }
            PreferredSingleSignOnMode = $s['preferredSingleSignOnMode']; LoginUrl = $s['loginUrl']; Homepage = $s['homepage']
            ServicePrincipalNames = $s['servicePrincipalNames']; NotificationEmailAddresses = $s['notificationEmailAddresses']
            Description = $s['description']; DisabledByMicrosoftStatus = $s['disabledByMicrosoftStatus']; DeletedDateTime = $s['deletedDateTime']
            PasswordCount = $pwds.Count; KeyCount = $keys.Count; AppRoleCount = $roles.Count; ScopeCount = $scopes.Count
            ODataType = $s['@odata.type']; Notes = $(if ($null -eq $s['notes']) { '' } else { $s['notes'] })
        })
        foreach ($c in $pwds) {
            Write-MggRow -Table Entra_ServicePrincipalPassword -Row ([ordered]@{
                ServicePrincipalId = $id; AppId = $appId; KeyId = $c['keyId']; DisplayName = $c['displayName']; Hint = $c['hint']
                StartDateTime = $c['startDateTime']; EndDateTime = $c['endDateTime'] })
        }
        foreach ($c in $keys) {
            Write-MggRow -Table Entra_ServicePrincipalKey -Row ([ordered]@{
                ServicePrincipalId = $id; AppId = $appId; KeyId = $c['keyId']; DisplayName = $c['displayName']; Type = $c['type']; Usage = $c['usage']
                StartDateTime = $c['startDateTime']; EndDateTime = $c['endDateTime']; CustomKeyIdentifier = $c['customKeyIdentifier'] })
        }
        foreach ($r in $roles) {
            Write-MggRow -Table Entra_ServicePrincipalAppRole -Row ([ordered]@{
                ServicePrincipalId = $id; AppId = $appId; RoleId = $r['id']; Value = $r['value']; DisplayName = $r['displayName']
                AllowedMemberTypes = (@($r['allowedMemberTypes'] | Where-Object { $_ }) -join ';'); IsEnabled = $r['isEnabled']; Origin = $r['origin'] })
        }
        foreach ($c in $scopes) {
            Write-MggRow -Table Entra_ServicePrincipalScope -Row ([ordered]@{
                ServicePrincipalId = $id; AppId = $appId; ScopeId = $c['id']; Value = $c['value']; Type = $c['type']; IsEnabled = $c['isEnabled']
                AdminConsentDisplayName = $c['adminConsentDisplayName']; UserConsentDisplayName = $c['userConsentDisplayName'] })
        }
    }
}
