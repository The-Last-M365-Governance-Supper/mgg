<#mgg
name: graph-app-credential-signin-activity
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppCredentialSignInActivity
indexes: Entra_AppCredentialSignInActivity(KeyId), Entra_AppCredentialSignInActivity(AppId), Entra_AppCredentialSignInActivity(ServicePrincipalObjectId)
permissions: Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
purpose: When each secret or certificate of an application was last used to sign in, to tell a credential in use from one left behind; no shipped report reads it yet.
source: Microsoft Graph beta GET /reports/appCredentialSignInActivities
description: BETA ENDPOINT (graph.microsoft.com/beta/reports/appCredentialSignInActivities; Microsoft says beta APIs are subject to change and not supported in production). The last sign-in of each application credential (secret or certificate): one row per credential as the report delivers it, with key id, key type and usage, origin (application or service principal), expiry and the application and service principal ids. Optional.
#>
param($Item, $Context)

# Learn page: "List appCredentialSignInActivities - Microsoft Graph beta" (reportroot-list-appcredentialsigninactivities), checked 2026-12-25.
#   GET /reports/appCredentialSignInActivities, BETA ONLY (the v1.0 address of that page serves the beta text). Least privileged application permission: AuditLog.Read.All
#   (higher: Directory.Read.All). Delegated roles named there: Reports Reader, Security Reader, Security Administrator. Query options named: $top, $filter, $orderby (no $select).
# Licence: Learn "Usage and insights report - Microsoft Entra ID" (concept-usage-insights-report), checked 2026-12-25: "A Microsoft Entra ID P1 or P2 license to view the sign-in data".
# Resource page "appCredentialSignInActivity resource type - Microsoft Graph beta" (checked 2026-12-25): appId, appObjectId, createdDateTime, credentialOrigin (application | servicePrincipal),
#   expirationDateTime, id, keyId, keyType (clientSecret | certificate), keyUsage (sign | verify), resourceId, servicePrincipalObjectId, signInActivity { lastSignInDateTime, lastSignInRequestId }.
#
# HOW A VIEW MUST READ THIS (comments for the later view):
#   - Learn states NO retention or look-back period for this report. Do not assume one.
#   - A credential that is ABSENT from this table means "no use recorded in the report". It never means "never used".
#   - A row with an empty LastSignInDateTime means the report knows the credential and records no sign-in for it.
#   - "The feed was not collected" is not "the table is empty": a refused call (no permission, or no P1/P2 licence) ends this feed with an error, no load completes, and the store keeps the
#     last complete load (or none). A view tells "not collected" from the feed's load state, never from zero rows.
#   - KeyType and KeyUsage are kept on every row on purpose: single-sign-on applications carry signing keys that look like ordinary certificates (usage sign).
#   - The date is last activity; it can include partial sign-ins (see graph-app-signin-activity).
# The Learn samples show the expiry as "expirationDate" while the property table says "expirationDateTime": both are read, the first that exists lands in ExpirationDateTime.
# VERIFY ON TENANT: the property names above; paging and page size (not documented); whether $select is accepted (not requested: the page names none); the licence error code of a tenant
#   without P1/P2 (not documented: any 403 ends the feed with a message that names both the permission and the licence); that the id is stable between runs.
function Test-MggRefused($Ex) {
    while ($Ex) {
        if ($Ex.Data -and $Ex.Data['MggHttp'] -eq 'Denied') { return $true }
        if ($Ex.PSObject.Properties['Status'] -and [int]$Ex.Status -in 401, 403) { return $true }
        $Ex = $Ex.InnerException
    }
    $false
}
# no-select: a beta reports endpoint; the Learn page names $top, $filter and $orderby only. The collector lands every field of the report.
try {
    $null = Invoke-MggPaged -Connector graph -Uri 'https://graph.microsoft.com/beta/reports/appCredentialSignInActivities' -OnPage {
        param($values)
        foreach ($a in $values) {
            if (-not $a) { continue }
            $si = $a['signInActivity']; if (-not $si) { $si = @{} }
            $exp = $a['expirationDateTime']; if (-not $exp) { $exp = $a['expirationDate'] }
            Write-MggRow -Table Entra_AppCredentialSignInActivity -Require Id, KeyId -Row ([ordered]@{
                Id = $a['id']; KeyId = $a['keyId']; AppId = $a['appId']; AppObjectId = $a['appObjectId']; ServicePrincipalObjectId = $a['servicePrincipalObjectId']
                ResourceId = $a['resourceId']; CredentialOrigin = $a['credentialOrigin']; KeyType = $a['keyType']; KeyUsage = $a['keyUsage']
                CreatedDateTime = $a['createdDateTime']; ExpirationDateTime = $exp
                LastSignInDateTime = $si['lastSignInDateTime']; LastSignInRequestId = $si['lastSignInRequestId'] })
        }
    }
}
catch {
    if (Test-MggRefused $_.Exception) {
        Stop-MggItem -Fail 'refused (401/403): the credential sign-in report needs the application permission AuditLog.Read.All and a Microsoft Entra ID P1 or P2 licence (Learn: Usage and insights prerequisites). This feed is NOT COLLECTED; an empty table would be wrong.'
    }
    throw
}
