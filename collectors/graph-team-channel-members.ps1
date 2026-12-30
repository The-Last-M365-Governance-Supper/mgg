<#mgg
name: graph-team-channel-members
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Teams_ChannelMember, Teams_ChannelMemberVisit
indexes: Teams_ChannelMember(TeamId, ChannelId), Teams_ChannelMember(UserId), Teams_ChannelMemberVisit(MembersKey)
keys: from Teams_Channel_Current select MembersKey where MembersKey is not null
permissions: Microsoft Graph ChannelMember.Read.All (application)
purpose: Who is a member of each private and shared Teams channel.
source: Microsoft Graph GET /teams/{id}/channels/{id}/members, one call per channel
description: The direct members of every private and shared channel, one row per member with its roles and user id, one call per channel (GET /teams/{id}/channels/{id}/members). Standard channels inherit the members of the team, which the groups feeds land. Item key = team id/channel id, from graph-team-channels.
#>
param($Item, $Context)

# A visit over the private and shared channels (that the team hosts) of graph-team-channels. roles is [] for a member, ["owner"] for an owner,
# ["guest"] for a guest; it is landed as JSON text in Roles and as one word in Role (owner, guest, member).
# VERIFY ON TENANT (documentation of GET /teams/{team-id}/channels/{channel-id}/members, none of it seen on a tenant):
#  1. that the application permission ChannelMember.Read.All answers for a private and a shared channel without the app being a member
#     (the page says of shared channels only: "Only a user who is a member of the shared channel can retrieve the channel member list",
#     and lists application permissions). An answer 403 is an Error here, not hidden.
#  2. that a shared channel with members from other tenants lists them (tenantId on the member). The "allMembers" call, which also lists
#     indirect members, is not used.
#  3. that $top=999 (the documented maximum) is accepted, and the answer is paged with @odata.nextLink.
$key = ([string]$Item.key).Trim()
if ($key -notmatch '^([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})/(19:[A-Za-z0-9_.-]+@thread\.[A-Za-z0-9]+)$') {
    Stop-MggItem -Fail "Item key is not <team id>/<channel id>: $key"
}
$teamId = $Matches[1]; $channelId = $Matches[2]
# $select names what is landed: the membership id, the roles, the person (displayName, userId, email, tenantId) and the date the membership started.
# VERIFY ON TENANT: that $select is accepted on the members of a channel (the Graph PowerShell SDK cmdlet for channel members has a -Property parameter for it), and that no other property
# of the conversationMember type is wanted (the code below lands whatever comes back, as before, so a property that is not selected is simply not there).
$res = @{}
$members = @(Invoke-MggPaged -Connector graph -Uri "/teams/$teamId/channels/$([uri]::EscapeDataString($channelId))/members?`$select=id,roles,displayName,userId,email,tenantId,visibleHistoryStartDateTime&`$top=999" -AllowStatus 404 -Result $res | Where-Object { $_ -is [System.Collections.IDictionary] })
if ($res.status -eq 404) {
    Write-MggRow -Table Teams_ChannelMemberVisit -Row ([ordered]@{ MembersKey = $key; TeamId = $teamId; ChannelId = $channelId; State = 'NotFound'; MemberCount = $null; ErrorCode = $res.code })
    return
}
foreach ($m in $members) {
    $row = [ordered]@{ TeamId = $teamId; ChannelId = $channelId }
    foreach ($e in $m.GetEnumerator()) {
        $k = [string]$e.Key
        if ($k -ceq '@odata.type') {
            $t = [string]$e.Value
            if ($t.StartsWith('#microsoft.graph.')) { $t = $t.Substring('#microsoft.graph.'.Length) }
            $row['MemberType'] = $t; continue
        }
        if ($k -ceq 'id') { $row['MembershipId'] = $e.Value; continue }          # opaque, not the user id
        if ($k.Contains('@')) { continue }
        if ($k -ceq 'roles') { $row['Roles'] = $e.Value; continue }
        $name = $k -replace '[^A-Za-z0-9_]', '_'
        if ($name -notmatch '^[A-Za-z]') { $name = "P_$name" }
        $col = ($name.Substring(0, 1).ToUpperInvariant()) + $name.Substring(1)
        if ($row.Contains($col)) { Set-MggRowField $row $col $e.Value } else { $row[$col] = $e.Value }
    }
    $roles = @($m['roles'] | ForEach-Object { ([string]$_).ToLowerInvariant() })
    $row['Role'] = $(if ($roles -contains 'owner') { 'owner' } elseif ($roles -contains 'guest') { 'guest' } else { 'member' })
    Write-MggRow -Table Teams_ChannelMember -Require MembershipId -Row $row
}
Write-MggRow -Table Teams_ChannelMemberVisit -Row ([ordered]@{ MembersKey = $key; TeamId = $teamId; ChannelId = $channelId; State = 'Active'; MemberCount = $members.Count })
