<#mgg
name: graph-team-channels
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Teams_Channel, Teams_ChannelVisit
indexes: Teams_Channel(TeamId), Teams_Channel(ChannelId), Teams_ChannelVisit(TeamId)
keys: from Teams_Team_Current select id
permissions: Microsoft Graph Channel.ReadBasic.All (application)
purpose: Which channels each team has, including private and shared ones.
source: Microsoft Graph GET /teams/{id}/allChannels, one call per team
description: Every channel of every team, one row per team and channel, one call per team (GET /teams/{id}/allChannels): standard, private and shared channels, including channels shared into the team from another team or tenant. MembersKey is set for the private and shared channels hosted by the team itself, the list graph-team-channel-members visits. Item key = team id.
#>
param($Item, $Context)

# allChannels, not channels: channels lists only the channels the team hosts; allChannels also lists the incoming channels (shared into this
# team from another team or tenant) and gives each its host in @odata.id and tenantId. Same application permission for both
# (Channel.ReadBasic.All, tenant wide). A channel shared with several teams appears once per team, so (TeamId, ChannelId) is the identity.
# email and moderationSettings are left out of $select: Microsoft documents them as expensive and slow to fill in.
# membershipType "shared" is an evolvable enum member: without the Prefer header Graph may answer it as "unknownFutureValue".
# VERIFY ON TENANT (documentation of GET /teams/{id}/allChannels, none of it seen on a tenant):
#  1. that $select with the properties below is accepted on allChannels, and that @odata.id is present on every channel (HostTeamId comes from it).
#  2. that the Prefer: include-unknown-enum-members header makes Graph answer "shared" for shared channels.
#  3. that allChannels is paged with @odata.nextLink (documented); the pages are followed here.
#  4. layoutType is null in list answers (documented known issue); it is landed as it comes.
$teamId = ([string]$Item.key).Trim()
if ($teamId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a team id: $teamId"
}
$hdr = @{ Prefer = 'include-unknown-enum-members' }
$uri = "/teams/$teamId/allChannels?`$select=id,createdDateTime,displayName,description,isFavoriteByDefault,isArchived,membershipType,layoutType,migrationMode,originalCreatedDateTime,tenantId,webUrl"
$res = @{}
$channels = @(Invoke-MggPaged -Connector graph -Uri $uri -Headers $hdr -AllowStatus 404 -Result $res | Where-Object { $_ -is [System.Collections.IDictionary] })
if ($res.status -eq 404) {
    Write-MggRow -Table Teams_ChannelVisit -Row ([ordered]@{ TeamId = $teamId; State = 'NotFound'; ChannelCount = $null; ErrorCode = $res.code })
    return
}
foreach ($c in $channels) {
    $row = [ordered]@{ TeamId = $teamId; ChannelId = $c['id'] }
    foreach ($e in $c.GetEnumerator()) {
        $k = [string]$e.Key
        if ($k -ceq 'id') { continue }
        if ($k -ceq '@odata.id') { $row['OdataId'] = $e.Value; continue }
        if ($k.Contains('@')) { continue }
        $name = $k -replace '[^A-Za-z0-9_]', '_'
        if ($name -notmatch '^[A-Za-z]') { $name = "P_$name" }
        if ($row.Contains($name)) { Set-MggRowField $row $name $e.Value } else { $row[$name] = $e.Value }      # case-only twins: first kept, counted
    }
    # The team that hosts the channel is in the path of @odata.id: /teams/{host team id}/channels/{id}.
    $host_ = $null
    if ($c['@odata.id'] -and ([string]$c['@odata.id']) -match '/teams/([0-9a-fA-F-]{36})/channels/') { $host_ = $Matches[1] }
    $row['HostTeamId'] = $host_
    $row['IsIncoming'] = $(if ($host_) { [int]($host_ -ine $teamId) } else { $null })
    $type = [string]$c['membershipType']
    $row['MembersKey'] = $(if (($type -in 'private', 'shared') -and $c['id'] -and (-not $host_ -or $host_ -ieq $teamId)) { "$teamId/$($c['id'])" } else { $null })
    Write-MggRow -Table Teams_Channel -Require ChannelId -Row $row
}
Write-MggRow -Table Teams_ChannelVisit -Row ([ordered]@{ TeamId = $teamId; State = 'Active'; ChannelCount = $channels.Count })
