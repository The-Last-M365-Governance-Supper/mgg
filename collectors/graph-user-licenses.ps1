<#mgg
name: graph-user-licenses
shape: sweep
completeness: list
shrinkMinPercent: 80
shrinkMinRows: 30
connector: graph
cadenceMinutes: 1440
tables: Entra_UserLicense
indexes: Entra_UserLicense(UserPrincipalName), Entra_UserLicense(UserId)
permissions: Microsoft Graph User.Read.All (application)
purpose: Which licences each user holds and whether they were assigned directly or through a group.
source: Microsoft Graph GET /users (property assignedLicenses and licenseAssignmentStates)
description: Every licence assigned to every user: one row per user, licence and way it was assigned (directly or through a group). Users without a licence give no rows. Join SkuId to Entra_License for the licence name.
#>
param($Item, $Context)

# One row per entry of licenseAssignmentStates, which says for each licence whether it came directly or from a group
# (AssignedByGroup holds the group id, empty for a direct assignment), its state and any error. A user who has
# assignedLicenses but no assignment states (not expected, but possible) gets one row per licence with those columns empty.
$uri = '/users?$select=id,userPrincipalName,assignedLicenses,licenseAssignmentStates&$top=999'
$null = Get-MggAll -Connector graph -Uri $uri -OnPage {
    param($values)
    foreach ($u in $values) {
        if (-not $u) { continue }
        $states = @($u['licenseAssignmentStates'] | Where-Object { $_ })
        if ($states.Count -gt 0) {
            foreach ($s in $states) {
                Write-MggRow -Table Entra_UserLicense -Row ([ordered]@{
                    UserId              = $u['id']
                    UserPrincipalName   = $u['userPrincipalName']
                    SkuId               = $s['skuId']
                    AssignedByGroup     = $s['assignedByGroup']
                    State               = $s['state']
                    Error               = $s['error']
                    LastUpdatedDateTime = $s['lastUpdatedDateTime']
                    DisabledPlans       = (@($s['disabledPlans'] | Where-Object { $_ }) -join ';')
                })
            }
            continue
        }
        foreach ($l in @($u['assignedLicenses'] | Where-Object { $_ })) {
            Write-MggRow -Table Entra_UserLicense -Row ([ordered]@{
                UserId              = $u['id']
                UserPrincipalName   = $u['userPrincipalName']
                SkuId               = $l['skuId']
                AssignedByGroup     = $null
                State               = $null
                Error               = $null
                LastUpdatedDateTime = $null
                DisabledPlans       = (@($l['disabledPlans'] | Where-Object { $_ }) -join ';')
            })
        }
    }
}
