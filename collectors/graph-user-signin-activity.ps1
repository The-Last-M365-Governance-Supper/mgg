<#mgg
name: graph-user-signin-activity
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_UserSignInActivity
indexes: Entra_UserSignInActivity(UserPrincipalName), Entra_UserSignInActivity(UserId)
permissions: Microsoft Graph User.Read.All and AuditLog.Read.All (application); the tenant needs Microsoft Entra ID P1 or P2
purpose: When each user last signed in, shown beside the user as a fact.
source: Microsoft Graph GET /users (property signInActivity)
description: The last sign-in times of every user: interactive, non-interactive and successful. A feed of its own, so a missing AuditLog permission stops this feed and not the users feed.
#>
# THE DATE IS A FACT, NOT A MEASURE OF USE. It is landed and shown (Entra_UserSignInActivity; LastSignIn / LastSignInUtc in the reports) but it is not used for activity: no view,
# rule, count or sort decides from it whether an account, a licence or a service is used. An account can be used for a long time without a fresh interactive sign-in; shared, room and
# equipment mailboxes and service accounts are never signed in to; and a sign-in says nothing about a paid service. Use is what the usage reports record (reports\identity, "Recorded use").
param($Item, $Context)

# Graph allows at most 120 users per page when signInActivity is selected, so this sweep makes many more calls than graph-users.
$uri = '/users?$select=id,userPrincipalName,signInActivity&$top=120'
$null = Get-MggAll -Connector graph -Uri $uri -OnPage {
    param($values)
    foreach ($u in $values) {
        if (-not $u) { continue }
        $s = $u['signInActivity']
        Write-MggRow -Table Entra_UserSignInActivity -Row ([ordered]@{
            UserId                            = $u['id']
            UserPrincipalName                 = $u['userPrincipalName']
            LastSignInDateTime                = if ($s) { $s['lastSignInDateTime'] } else { $null }
            LastNonInteractiveSignInDateTime  = if ($s) { $s['lastNonInteractiveSignInDateTime'] } else { $null }
            LastSuccessfulSignInDateTime      = if ($s) { $s['lastSuccessfulSignInDateTime'] } else { $null }
        })
    }
}
