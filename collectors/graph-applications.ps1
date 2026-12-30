<#mgg
name: graph-applications
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_Application, Entra_ApplicationPassword, Entra_ApplicationKey, Entra_ApplicationPermission, Entra_ApplicationRedirectUri
indexes: Entra_Application(Id), Entra_Application(AppId), Entra_ApplicationPassword(ApplicationId), Entra_ApplicationKey(ApplicationId), Entra_ApplicationPermission(ApplicationId), Entra_ApplicationPermission(ResourceAppId), Entra_ApplicationRedirectUri(ApplicationId)
permissions: Microsoft Graph Application.Read.All (application)
purpose: Which app registrations exist, when their secrets and certificates end, and which permissions they ask for, so expiring credentials and broad permissions can be found.
source: Microsoft Graph GET /applications
description: Every app registration of the tenant: one row per application, and one row per password credential, key credential (certificate), requested permission and redirect URI. No secret value is ever read or stored.
#>
param($Item, $Context)

# GET /applications (v1.0), page size at most 999. The credentials are asked for in $select. A secret cannot be read back
# (secretText is only returned when it is created) and the public key of a certificate is not returned by a list; this
# collector does not select or store any of it. $select=keyCredentials on a list is throttled by Microsoft to 150 requests a
# minute per tenant: N applications are about N/999 pages, far below that.
# notes: free text of the object. Landed as '' when the object has none, so that an older load (no value at all) reads as 'not collected' and an empty field as 'empty' (App_Notes). The text may hold anything; the report never shows it unless asked to.
# The list can also contain agent identity blueprints; the object's @odata.type is kept in ODataType, nothing is filtered.
# VERIFY ON TENANT: that passwordCredentials and keyCredentials come back on the list with this $select (the docs do not say
# which properties are in the default answer, so they are asked for by name), and the names under requiredResourceAccess,
# web, spa and publicClient (written from the resource pages, not seen in an answer).
$select = 'id,appId,displayName,createdDateTime,signInAudience,publisherDomain,verifiedPublisher,identifierUris,tags,notes,description,' +
          'disabledByMicrosoftStatus,isFallbackPublicClient,passwordCredentials,keyCredentials,requiredResourceAccess,web,spa,publicClient,servicePrincipalLockConfiguration'
$null = Get-MggAll -Connector graph -Uri ('/applications?$select=' + $select + '&$top=999') -OnPage {
    param($values)
    foreach ($a in $values) {
        if (-not $a -or -not $a['id']) { continue }
        $id = $a['id']; $appId = $a['appId']
        $pwds = @($a['passwordCredentials'] | Where-Object { $_ })
        $keys = @($a['keyCredentials'] | Where-Object { $_ })
        $web = $a['web']; $spa = $a['spa']; $pub = $a['publicClient']
        $grant = if ($web) { $web['implicitGrantSettings'] } else { $null }
        $req = @($a['requiredResourceAccess'] | Where-Object { $_ })
        $perms = [System.Collections.Generic.List[object]]::new()
        foreach ($r in $req) { foreach ($p in @($r['resourceAccess'] | Where-Object { $_ })) { $perms.Add(@{ resource = $r['resourceAppId']; perm = $p }) } }
        $vp = $a['verifiedPublisher']
        $lock = $a['servicePrincipalLockConfiguration']      # null when no lock was ever configured: landed as 0 (off), so that a missing value reads as not collected
        Write-MggRow -Table Entra_Application -Row ([ordered]@{
            Id = $id; AppId = $appId; DisplayName = $a['displayName']; CreatedDateTime = $a['createdDateTime']
            SignInAudience = $a['signInAudience']; PublisherDomain = $a['publisherDomain']
            VerifiedPublisherName = if ($vp) { $vp['displayName'] } else { $null }
            VerifiedPublisherId   = if ($vp) { $vp['verifiedPublisherId'] } else { $null }
            IdentifierUris = $a['identifierUris']; Tags = $a['tags']; Notes = $(if ($null -eq $a['notes']) { '' } else { $a['notes'] }); Description = $a['description']
            DisabledByMicrosoftStatus = $a['disabledByMicrosoftStatus']; IsFallbackPublicClient = $a['isFallbackPublicClient']
            ImplicitGrantAccessToken = if ($grant) { $grant['enableAccessTokenIssuance'] } else { $null }
            ImplicitGrantIdToken     = if ($grant) { $grant['enableIdTokenIssuance'] } else { $null }
            PasswordCount = $pwds.Count; KeyCount = $keys.Count; PermissionCount = $perms.Count
            ODataType = $a['@odata.type']
            SpLockEnabled = $(if ($lock -and $lock['isEnabled']) { 1 } else { 0 }); SpLockAllProperties = $(if ($lock -and $lock['allProperties']) { 1 } else { 0 })
            SpLockCredentialsVerify = $(if ($lock -and $lock['credentialsWithUsageVerify']) { 1 } else { 0 }); SpLockCredentialsSign = $(if ($lock -and $lock['credentialsWithUsageSign']) { 1 } else { 0 })
            SpLockTokenEncryptionKey = $(if ($lock -and $lock['tokenEncryptionKeyId']) { 1 } else { 0 })
        })
        foreach ($c in $pwds) {
            Write-MggRow -Table Entra_ApplicationPassword -Row ([ordered]@{
                ApplicationId = $id; AppId = $appId; KeyId = $c['keyId']; DisplayName = $c['displayName']; Hint = $c['hint']
                StartDateTime = $c['startDateTime']; EndDateTime = $c['endDateTime'] })     # secretText is never read
        }
        foreach ($c in $keys) {
            Write-MggRow -Table Entra_ApplicationKey -Row ([ordered]@{
                ApplicationId = $id; AppId = $appId; KeyId = $c['keyId']; DisplayName = $c['displayName']; Type = $c['type']; Usage = $c['usage']
                StartDateTime = $c['startDateTime']; EndDateTime = $c['endDateTime']; CustomKeyIdentifier = $c['customKeyIdentifier'] })   # key (the certificate) is never read
        }
        foreach ($p in $perms) {
            Write-MggRow -Table Entra_ApplicationPermission -Row ([ordered]@{
                ApplicationId = $id; AppId = $appId; ResourceAppId = $p.resource; PermissionId = $p.perm['id']; PermissionType = $p.perm['type'] })   # Scope = delegated, Role = application
        }
        foreach ($pl in @(@('web', $web), @('spa', $spa), @('publicClient', $pub))) {
            if (-not $pl[1]) { continue }
            foreach ($u in @($pl[1]['redirectUris'] | Where-Object { $_ })) {
                Write-MggRow -Table Entra_ApplicationRedirectUri -Row ([ordered]@{ ApplicationId = $id; AppId = $appId; Platform = $pl[0]; RedirectUri = $u })
            }
        }
    }
}
