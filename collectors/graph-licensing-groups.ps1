<#mgg
name: graph-licensing-groups
shape: sweep
completeness: list
shrinkMinPercent: 90
shrinkMinRows: 30
connector: graph
cadenceMinutes: 1440
tables: Entra_LicensingGroup, Entra_LicensingGroupLicense, Entra_LicensingGroupMember
indexes: Entra_LicensingGroup(GroupId), Entra_LicensingGroupLicense(GroupId), Entra_LicensingGroupLicense(SkuId), Entra_LicensingGroupMember(GroupId), Entra_LicensingGroupMember(MemberId)
permissions: Microsoft Graph Group.Read.All and User.Read.All (application)
purpose: Which groups assign licences, which licences each assigns and who is in them, so group-based licensing can be checked.
source: Microsoft Graph GET /groups (filtered, or the groups named in the setting) and GET /groups/{id}/members
description: The groups you name as licensing groups, with the licences each assigns and its direct members. Which groups: the criteria in the setting `groups` (Graph filters and/or ids). Without criteria: every group that has a licence assigned.
#>
param($Item, $Context)

# Which groups are licensing groups is not something the engine knows: it is given from outside, in the config:
#   "collectors": { "graph-licensing-groups": { "groups": {
#       "filters": [ "startswith(displayName,'LIC-')" ],          any Graph $filter on /groups, one call per filter
#       "ids":     [ "00000000-0000-0000-0000-000000000000" ] } } }
# A group that several criteria find is written once; the column Criteria says which criteria found it.
# Without criteria the collector reads every group and keeps those that have a licence assigned (Criteria = 'has a licence').
# Nothing else is decided here: what a group stands for (a package, a persona, a service) is for the report to say.
$select = 'id,displayName,description,groupTypes,membershipRule,membershipRuleProcessingState,assignedLicenses,licenseProcessingState,securityEnabled,mailEnabled,onPremisesSyncEnabled,createdDateTime'
$cfg = $Context.settings.groups
$filters = @($cfg.filters | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
$ids     = @($cfg.ids     | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })

$found = [ordered]@{}                                   # group id -> @{ group; criteria }
function Add-Found($g, [string]$why) {
    if (-not $g -or -not $g['id']) { return }
    $key = ([string]$g['id']).ToLowerInvariant()
    if ($found.Contains($key)) { $found[$key].criteria += $why } else { $found[$key] = @{ group = $g; criteria = @($why) } }
}

foreach ($f in $filters) {
    $uri = '/groups?$filter=' + [uri]::EscapeDataString($f) + '&$select=' + $select + '&$top=999'
    $null = Get-MggAll -Connector graph -Uri $uri -OnPage { param($values) foreach ($g in $values) { Add-Found $g "filter: $f" } }
}
foreach ($id in $ids) {
    if ($id -notmatch '^[0-9a-fA-F-]{36}$') { throw "graph-licensing-groups: the setting groups.ids holds '$id', which is not a group id" }
    $r = Invoke-MggApi -Connector graph -Uri ('/groups/' + $id + '?$select=' + $select)
    Add-Found $r.Body "id"
}
if ($filters.Count -eq 0 -and $ids.Count -eq 0) {
    $uri = '/groups?$select=' + $select + '&$top=999'
    $null = Get-MggAll -Connector graph -Uri $uri -OnPage {
        param($values)
        foreach ($g in $values) { if ($g -and @($g['assignedLicenses'] | Where-Object { $_ }).Count -gt 0) { Add-Found $g 'has a licence' } }
    }
}

foreach ($e in $found.Values) {
    $g = $e.group
    $licences = @($g['assignedLicenses'] | Where-Object { $_ })
    $state = $g['licenseProcessingState']
    $count = @{ n = 0 }                                  # a hashtable, so the page block can add to it
    $null = Get-MggAll -Connector graph -Uri ('/groups/' + $g['id'] + '/members?$select=id,userPrincipalName,displayName,accountEnabled&$top=999') -OnPage {
        param($values)
        foreach ($m in $values) {
            if (-not $m) { continue }
            $count.n++
            Write-MggRow -Table Entra_LicensingGroupMember -Row ([ordered]@{
                GroupId           = $g['id']
                MemberId          = $m['id']
                ODataType         = $m['@odata.type']          # a user, or a nested group (which group-based licensing does not follow)
                UserPrincipalName = $m['userPrincipalName']
                DisplayName       = $m['displayName']
                AccountEnabled    = $m['accountEnabled']
            })
        }
    }
    Write-MggRow -Table Entra_LicensingGroup -Row ([ordered]@{
        GroupId                       = $g['id']
        DisplayName                   = $g['displayName']
        Description                   = $g['description']
        Criteria                      = ($e.criteria -join '; ')
        GroupTypes                    = (@($g['groupTypes'] | Where-Object { $_ }) -join ';')
        MembershipRule                = $g['membershipRule']
        MembershipRuleProcessingState = $g['membershipRuleProcessingState']
        LicenseProcessingState        = if ($state) { $state['state'] } else { $null }
        LicenceCount                  = $licences.Count
        MemberCount                   = $count.n
        SecurityEnabled               = $g['securityEnabled']
        MailEnabled                   = $g['mailEnabled']
        OnPremisesSyncEnabled         = $g['onPremisesSyncEnabled']
        CreatedDateTime               = $g['createdDateTime']
    })
    foreach ($l in $licences) {
        Write-MggRow -Table Entra_LicensingGroupLicense -Row ([ordered]@{
            GroupId       = $g['id']
            SkuId         = $l['skuId']
            DisabledPlans = (@($l['disabledPlans'] | Where-Object { $_ }) -join ';')
        })
    }
}
