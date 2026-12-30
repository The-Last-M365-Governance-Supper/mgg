<#mgg
name: graph-groups
shape: delta
completeness: rolling
connector: graph
cadenceMinutes: 1440
tables: Entra_Group, Entra_GroupMember
indexes: Entra_Group(id), Entra_GroupMember(groupId), Entra_GroupMember(memberId)
identity: Entra_Group(id), Entra_GroupMember(groupId, memberId)
permissions: Microsoft Graph Group.Read.All and GroupMember.Read.All, or Directory.Read.All (application)
purpose: Which groups exist and who is in them; the base of the group, site and identity reports.
source: Microsoft Graph GET /groups/delta (first run all, later runs only changes)
description: Every group of the tenant and its direct members, kept up to date with a delta query. Entra_Group has one row per group; Entra_GroupMember one row per group and member (ODataType tells a user from a nested group). The first run reads everything; later runs read only what changed.
#>
param($Item, $Context)

# A delta collector (docs\writing-a-collector.md, "A delta collector").
# First run: the whole tenant, ending with an @odata.deltaLink, which is kept in $Context.state. Later runs call that link and get only
# what changed: a changed group with only its changed properties (the engine fills the rest in from the previous row), a deleted group
# as an object with @removed, and membership changes in members@delta (a removed member has @removed).
#
# VERIFY ON TENANT (all of it is from the documentation of /groups/delta, none of it was seen on a tenant):
#  1. members@delta is returned for $select=...,members, as an array of { @odata.type, id, @removed? }.
#  2. On a first sync one group can come on several pages, with more members each time. Whether the later appearances carry the
#     group's other properties again is not known: this collector does not depend on it (it merges the appearances itself).
#  3. A deleted group comes as { id, @removed = { reason } }. Graph does not list its members then.
#  4. An expired or unusable delta token answers HTTP 410 (syncStateNotFound / resyncRequired): Test-MggDeltaExpired.
$select = 'id,displayName,mail,mailNickname,mailEnabled,securityEnabled,groupTypes,visibility,createdDateTime,onPremisesSyncEnabled,onPremisesSamAccountName,membershipRule,description,members'

$baseline = -not $Context.state.deltaLink
if ($Context.state.deltaLink) { $uri = [string]$Context.state.deltaLink }
elseif ($Context.settings.uri) { $uri = [string]$Context.settings.uri }            # a deployment may replace the first address (the selected properties)
else { $uri = '/groups/delta?$select=' + $select }

# Baseline only: the engine does not look at earlier rows in a baseline load, so a group that comes on several pages is merged here,
# property by property, and written once at the end. In later loads every appearance is written as it comes and the engine merges.
$groups = [ordered]@{}
$paging = @{}
try {
    $null = Get-MggAll -Connector graph -Uri $uri -Result $paging -OnPage {
        param($values)
        foreach ($g in $values) {
            if ($g -isnot [System.Collections.IDictionary] -or -not $g['id']) { continue }
            $id = [string]$g['id']

            if ($g.Contains('@removed')) {
                # The group is gone. A row for the group, and one that removes every member row of the group (the identity is a prefix of
                # the member identity: groupId only).
                $groups.Remove($id)
                Write-MggRow -Table Entra_Group -Row @{ id = $id } -Removed
                Write-MggRow -Table Entra_GroupMember -Row @{ groupId = $id } -Removed
                continue
            }

            $row = [ordered]@{}
            foreach ($e in $g.GetEnumerator()) {
                $k = [string]$e.Key
                if ($k -ceq '@odata.type') { $row['ODataType'] = $e.Value; continue }
                if ($k.Contains('@') -or $k -ceq 'members') { continue }        # members@delta is handled below
                $k = $k -replace '[^A-Za-z0-9_]', '_'
                if ($k -notmatch '^[A-Za-z]') { $k = "P_$k" }
                if ($row.Contains($k)) { Set-MggRowField $row $k $e.Value } else { $row[$k] = $e.Value }      # 'Id' after 'id' in one object: the first is kept and counted (one WARN per feed), not overwritten
            }
            if ($baseline) {
                if (-not $groups.Contains($id)) { $groups[$id] = [ordered]@{} }
                foreach ($k in $row.Keys) { $groups[$id][$k] = $row[$k] }
            }
            elseif (@($row.Keys | Where-Object { $_ -ne 'id' -and $_ -ne 'ODataType' }).Count -gt 0) {
                Write-MggRow -Table Entra_Group -Row $row                          # something about the group itself changed
            }

            foreach ($m in @($g['members@delta'])) {
                if ($m -isnot [System.Collections.IDictionary] -or -not $m['id']) { continue }
                $member = [ordered]@{ groupId = $id; memberId = [string]$m['id'] }
                if ($m.Contains('@odata.type')) { $member['ODataType'] = $m['@odata.type'] }
                if ($m.Contains('@removed')) { Write-MggRow -Table Entra_GroupMember -Row $member -Removed }
                else { Write-MggRow -Table Entra_GroupMember -Row $member }
            }
        }
    }
}
catch {
    # Graph says the delta link is no longer valid: forget it. This load fails, the next one is a full load.
    if (Test-MggDeltaExpired $_) { Reset-MggState -Because $_.Exception.Message }
    throw
}

if (-not $paging.deltaLink) { throw 'The delta query ended without an @odata.deltaLink: nothing was saved.' }
foreach ($row in $groups.Values) { Write-MggRow -Table Entra_Group -Row $row }
$Context.state.deltaLink = $paging.deltaLink                                      # saved by the engine when this load ends Complete
