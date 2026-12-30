<#mgg
name: graph-user-employment-dates
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_UserEmployment
indexes: Entra_UserEmployment(UserId)
permissions: Microsoft Graph User.Read.All and User-LifeCycleInfo.Read.All (application)
purpose: When each user was hired and when the leave date is set, two dates for capacity planning (off by default); no shipped report reads it yet.
source: Microsoft Graph GET /users with employeeHireDate and employeeLeaveDateTime
description: OPTIONAL, OFF BY DEFAULT (set "enabled": true under collectors.graph-user-employment-dates in the config). The employee hire date and the employee leave date of every user, two facts for capacity planning (runway), never a judgement of a person. A feed of its own, so the users feed needs no new permission and a missing User-LifeCycleInfo.Read.All stops only this feed.
#>
param($Item, $Context)

# Learn pages: "user resource type - Microsoft Graph v1.0" (checked 2026-12-25; page updated 2026-12-17) and "Get user - Microsoft Graph v1.0" (checked 2026-12-25; page updated 2025-07-23).
#   employeeHireDate (DateTimeOffset): "Requires $select to retrieve", $filter eq/ne/not/ge/le/in. Read with the ordinary User.Read.All (application, least privileged on the Get user page).
#   employeeLeaveDateTime (DateTimeOffset): "To read this property, the calling app must be assigned the User-LifeCycleInfo.Read.All permission" (application); in delegated use a Lifecycle Workflows
#   Administrator or Global Reader role as well. Learn states no licence prerequisite on these two pages.
#   GET /users?$select=...&$top=999 (the list is paged by the paging helper). Both dates are DateTimeOffset text in UTC ("2020-01-01T00:00:00Z") and are landed exactly as delivered, no conversion.
#
# These are facts for capacity planning (runway: how many people will need a licence, how many will leave). They are never a judgement of a person and nothing is computed from them here.
# Only the user id and the two dates are landed; the name and the rest come from Entra_User (join on UserId = Id).
#
# Off by default: without "enabled": true the feed makes no call, writes no row and says so in the run log. With it on, a refusal (HTTP 401 or 403, for example a missing
# User-LifeCycleInfo.Read.All) fails this feed alone with a message that names the permissions.
# VERIFY ON TENANT: (1) what Graph answers for $select=employeeLeaveDateTime when the app lacks User-LifeCycleInfo.Read.All (a refusal for the whole call, or the property left out): if it is
#   left out and the call succeeds, EmploymentLeaveDate would be empty for every user and the feed could not tell "no leave date" from "not allowed"; (2) that $top=999 is accepted together with these two
#   properties (the sign-in feed has to use 120 for signInActivity); (3) the date format of both properties on real users.
if ($Context.settings['enabled'] -ne $true) {
    Write-MggNote 'graph-user-employment-dates is switched off (collectors.graph-user-employment-dates.enabled is not true): no call made, no row written' -SwitchedOff
    return
}
$uri = '/users?$select=id,employeeHireDate,employeeLeaveDateTime&$top=999'
try {
    $null = Get-MggAll -Connector graph -Uri $uri -OnPage {
        param($values)
        foreach ($u in $values) {
            if (-not $u) { continue }
            Write-MggRow -Table Entra_UserEmployment -Require UserId -Row ([ordered]@{
                UserId                = $u['id']
                EmployeeHireDate      = $u['employeeHireDate']
                EmployeeLeaveDateTime = $u['employeeLeaveDateTime']
            })
        }
    }
}
catch {
    $e = $_.Exception
    $status = if ($e.PSObject.Properties['Status']) { [int]$e.Status } else { 0 }
    if ($status -in 401, 403 -or $e.Data['MggHttp'] -eq 'Denied') {
        Stop-MggItem -Fail 'graph-user-employment-dates: Microsoft Graph refused the read (401/403). This feed needs User.Read.All and User-LifeCycleInfo.Read.All (application) for employeeHireDate and employeeLeaveDateTime; the other feeds are not affected. Grant the permission or switch the feed off.'
    }
    throw
}
