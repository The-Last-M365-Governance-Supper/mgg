<#mgg
name: graph-users
shape: sweep
completeness: list
shrinkMinPercent: 90
shrinkMinRows: 30
connector: graph
cadenceMinutes: 1440
tables: Entra_User
indexes: Entra_User(UserPrincipalName), Entra_User(Id)
permissions: Microsoft Graph User.Read.All (application)
purpose: Which users and guests exist, with their directory fields and manager; the base of most reports.
source: Microsoft Graph GET /users
description: Every directory user (members and guests) with the common directory fields, the fifteen on-premises extension attributes and the manager.
#>
param($Item, $Context)

# The row has one column per selected field, named as the field with a capital first letter. Nothing is filtered.
$fields = 'id', 'userPrincipalName', 'displayName', 'givenName', 'surname', 'mail', 'mailNickname', 'userType',
          'accountEnabled', 'createdDateTime', 'creationType', 'externalUserState', 'externalUserStateChangeDateTime',
          'department', 'jobTitle', 'companyName', 'officeLocation', 'city', 'country', 'usageLocation',
          'preferredLanguage', 'employeeId', 'employeeType', 'onPremisesSyncEnabled', 'onPremisesLastSyncDateTime',
          'onPremisesSamAccountName', 'onPremisesImmutableId'
$columns = [ordered]@{}
foreach ($f in $fields) { $columns[$f] = $f.Substring(0, 1).ToUpperInvariant() + $f.Substring(1) }

# Two fields are objects, so they are spread over columns: onPremisesExtensionAttributes becomes ExtensionAttribute1-15
# (where many organisations keep entity, cost centre or persona codes) and the manager becomes ManagerId,
# ManagerUserPrincipalName, ManagerDisplayName and ManagerMail (empty when the user has no manager).
$uri = '/users?$select=' + ($fields -join ',') + ',onPremisesExtensionAttributes&$expand=manager($select=id,userPrincipalName,displayName,mail)&$top=999'
$null = Get-MggAll -Connector graph -Uri $uri -OnPage {
    param($values)
    foreach ($u in $values) {
        if (-not $u) { continue }
        $row = [ordered]@{}
        foreach ($f in $fields) { $row[$columns[$f]] = $u[$f] }
        $ext = $u['onPremisesExtensionAttributes']
        foreach ($i in 1..15) { $row["ExtensionAttribute$i"] = if ($ext) { $ext["extensionAttribute$i"] } else { $null } }
        $mgr = $u['manager']
        $row['ManagerId']                = if ($mgr) { $mgr['id'] } else { $null }
        $row['ManagerUserPrincipalName'] = if ($mgr) { $mgr['userPrincipalName'] } else { $null }
        $row['ManagerDisplayName']       = if ($mgr) { $mgr['displayName'] } else { $null }
        $row['ManagerMail']              = if ($mgr) { $mgr['mail'] } else { $null }
        Write-MggRow -Table Entra_User -Row $row
    }
}
