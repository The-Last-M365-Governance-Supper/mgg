<#mgg
name: graph-app-signin-activity
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppSignInActivity
indexes: Entra_AppSignInActivity(AppId)
permissions: Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
purpose: When each application last signed in, shown beside the application as a fact.
source: Microsoft Graph beta GET /reports/servicePrincipalSignInActivities
description: BETA ENDPOINT (graph.microsoft.com/beta/reports/servicePrincipalSignInActivities, not supported by Microsoft for production). The last sign-in of each application, per kind of sign-in. One row per application (appId). Optional: the apps report works without it.
#>
param($Item, $Context)

# BETA: Microsoft documents this report only on /beta (December 2026). The call goes to the beta address of the same Graph host
# (an absolute URL on graph.microsoft.com is allowed by the connector). Property names and the response can change without notice.
# Keyed by appId (not by service principal id). One row per application the report knows; whether applications that never signed in
# are listed is not documented (VERIFY ON TENANT), so the report treats a missing row as "no sign-in on record".
# The timestamp can include partial sign-ins that are not in the sign-in log: it is a last-activity date, not proof of a successful sign-in.
# VERIFY ON TENANT: paging ($top maximum is not documented), the retention window (not documented), and the property names.
function Get-Activity($o, [string]$name) { $x = $o[$name]; if ($x) { return $x } else { return @{} } }
# no-select: a beta reports endpoint; its documentation lists no OData query options for it, and the collector lands the fields the report returns. VERIFY ON TENANT: whether $select is accepted there.
$null = Get-MggAll -Connector graph -Uri 'https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities' -OnPage {
    param($values)
    foreach ($a in $values) {
        if (-not $a -or -not $a['appId']) { continue }
        $last = Get-Activity $a 'lastSignInActivity'
        $dc   = Get-Activity $a 'delegatedClientSignInActivity'
        $dr   = Get-Activity $a 'delegatedResourceSignInActivity'
        $ac   = Get-Activity $a 'applicationAuthenticationClientSignInActivity'
        $ar   = Get-Activity $a 'applicationAuthenticationResourceSignInActivity'
        Write-MggRow -Table Entra_AppSignInActivity -Row ([ordered]@{
            AppId = $a['appId']
            LastSignInDateTime = $last['lastSignInDateTime']
            DelegatedClientLastSignIn = $dc['lastSignInDateTime']; DelegatedResourceLastSignIn = $dr['lastSignInDateTime']
            AppAuthClientLastSignIn = $ac['lastSignInDateTime'];   AppAuthResourceLastSignIn = $ar['lastSignInDateTime'] })
    }
}
