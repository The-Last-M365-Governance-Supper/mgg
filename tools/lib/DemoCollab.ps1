# DemoCollab.ps1 - demo data of the collaboration feeds that no report pack reads (tools\New-MggDemoStore.ps1). All invented, contoso.
#   graph-teams, graph-team-settings, graph-team-channels, graph-team-channel-members (the three visit feeds work over the teams and their channels),
#   exo-distribution-groups, exo-dynamic-distribution-groups, exo-dynamic-distribution-group-members (visit), exo-mail-contacts,
#   powerbi-workspaces, graph-report-active-users, graph-report-teams-team-activity, graph-report-teams-user-activity.
# Every feed gets real rows in its tables, so the ledger, the landed tables and the visit items of the console agree with each other. The teams are the Microsoft 365
# groups of the world (a team is a group), the people are the world's members.

# Recorded use versus sign-in (docs\field-guide\report-identity.md): the two accounts chosen in DemoIdentity.ps1 ($ctx.DemoUse) make the difference visible. No random draws.
#   [0] signed in yesterday, but the usage reports record no use of the services for 150 days (no mailbox of its own): 'No recent use'
#   [1] has no sign-in on record, but its mailbox was used 3 days before the report: 'Used'
# Who the usage reports list and what they record, from the index (no random draws): about 2% of the members are NOT in the reports (the "not listed" group: 1 in 50, indexes ending 3 and 53 etc.),
# about 4% show use only 100 to 170 days ago, a handful (1 in 211) and every account created in the last 25 days show no use at all, the rest are used within weeks.
function Demo-UseShape($ctx, $u) {
    # guests: in this demo (invented proportions) one guest in ten has a row (the others are not listed, so Not known): of those, some used a service recently, some long ago, some have no date at all
    if ($u.Type -eq 'Guest') { if ($u.Index % 10 -ne 4) { return 'absent' }; switch ([int][math]::Floor($u.Index / 10) % 5) { 1 { return 'old' } 2 { return 'blank' } 4 { return 'blank' } default { return 'normal' } } }
    if ($ctx.DemoUse -and (@($ctx.DemoUse | ForEach-Object { $_.Id }) -contains $u.Id)) { return 'normal' }
    if ($u.Index % 50 -eq 3) { return 'absent' }
    if ($u.Index % 211 -eq 11 -or $u.Created -gt $ctx.Now.AddDays(-25)) { return 'blank' }
    if ($u.Index % 25 -eq 7) { return 'old' }
    'normal'
}
function Demo-ReportGuests($ctx) { @($ctx.Users | Where-Object { $_.Type -eq 'Guest' -and (Demo-UseShape $ctx $_) -ne 'absent' }) }
function Demo-ReportMembers($ctx) { @($ctx.Members | Where-Object { (Demo-UseShape $ctx $_) -ne 'absent' }) }

function Demo-ApplyRecordedUse($ctx, [string]$Kind, $Rows) {
    if (-not $ctx.UseShape) { $ctx.UseShape = @{}; foreach ($m in @($ctx.Users)) { $ctx.UseShape[$m.Upn] = @{ Shape = (Demo-UseShape $ctx $m); Index = $m.Index } } }
    foreach ($r in $Rows) {
        $sh = $ctx.UseShape[$r.User_Principal_Name]
        if ($sh -and $sh.Shape -in 'old', 'blank') {
            $d = $(if ($sh.Shape -eq 'old') { $ctx.Now.AddDays(-(102 + $sh.Index % 70)).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { '' })
            if ($Kind -eq 'active') { $r.Exchange_Last_Activity_Date = $d; $r.OneDrive_Last_Activity_Date = $d; $r.SharePoint_Last_Activity_Date = $d; $r.Teams_Last_Activity_Date = $d } else { $r.Last_Activity_Date = $d }
        }
    }
    if (-not $ctx.DemoUse) { return $Rows }
    foreach ($r in $Rows) {
        $old = $ctx.Now.AddDays(-150).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture); $new = $ctx.Now.AddDays(-5).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        if ($r.User_Principal_Name -eq $ctx.DemoUse[0].Upn) { if ($Kind -eq 'active') { $r.Exchange_Last_Activity_Date = $old; $r.OneDrive_Last_Activity_Date = $old; $r.SharePoint_Last_Activity_Date = $old; $r.Teams_Last_Activity_Date = $old } else { $r.Last_Activity_Date = $old } }
        elseif ($ctx.DemoUse.Count -ge 2 -and $r.User_Principal_Name -eq $ctx.DemoUse[1].Upn) { if ($Kind -eq 'active') { $r.Exchange_Last_Activity_Date = $new; $r.OneDrive_Last_Activity_Date = $old; $r.SharePoint_Last_Activity_Date = $old; $r.Teams_Last_Activity_Date = $old } else { $r.Last_Activity_Date = $old } }
    }
    $Rows
}

function Add-MggDemoCollab($ctx) {
    $now = $ctx.Now; $total = 0
    function J($a) { ConvertTo-Json -InputObject @($a) -Compress }
    function Day([datetime]$d) { $d.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    $dates = @(3, 2, 1) | ForEach-Object { $now.AddDays(-7 * $_).AddHours(-3) }; $dates += $now.AddHours(-3)         # three older weekly loads and a newest one
    $visitAt = $now.AddHours(-2)

    # ---------------------------------------------------------------- teams (a team is a Microsoft 365 group)
    $teams = @($ctx.Groups | Where-Object { $_.Kind -eq 'm365' } | Select-Object -First ([int](90 * $ctx.Scale + 5)))
    $total += Demo-LandSweep $ctx -Feed 'graph-teams' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Teams_Team = @($teams | Where-Object { $_.Created -le $when } | ForEach-Object { [ordered]@{ id = $_.Id; displayName = $_.Name; description = "$($_.Name): working space"; visibility = $(if ($_.Visibility -eq 'Public') { 'public' } else { 'private' }) } }) }
    }
    $keys = [ordered]@{}
    foreach ($t in $teams) { $keys[$t.Id] = $t }

    # settings: one row per team
    $items = [ordered]@{}
    foreach ($t in $teams) {
        $priv = ($t.Visibility -ne 'Public')
        $items[$t.Id] = @{ Table = 'Teams_TeamSettings'; VisitTable = 'Teams_TeamSettingsVisit'
            Rows = @([ordered]@{ TeamId = $t.Id; displayName = $t.Name; createdDateTime = (Demo-Iso ([datetime]$t.Created)); description = "$($t.Name): working space"; visibility = $(if ($priv) { 'private' } else { 'public' }); isArchived = [int](Demo-Chance $ctx 0.04)
                fun_allowGiphy = 1; fun_giphyContentRating = 'moderate'; guest_allowCreateUpdateChannels = [int](Demo-Chance $ctx 0.2); guest_allowDeleteChannels = 0
                member_allowCreateUpdateChannels = 1; member_allowDeleteChannels = [int](Demo-Chance $ctx 0.5); messaging_allowUserEditMessages = 1; messaging_allowOwnerDeleteMessages = 1
                summary_ownersCount = @($t.Owners).Count; summary_membersCount = @($t.Members).Count; summary_guestsCount = [int](Demo-Chance $ctx 0.15) })
            Visit = [ordered]@{ TeamId = $t.Id; State = 'Active' } }
    }
    $total += Demo-LandVisit $ctx -Feed 'graph-team-settings' -When $visitAt -Items $items

    # channels: General for every team, a few standard, private and shared channels
    $items = [ordered]@{}; $memberKeys = [System.Collections.Generic.List[object]]::new()
    foreach ($t in $teams) {
        $rows = [System.Collections.Generic.List[object]]::new()
        $n = Demo-Weighted $ctx @(@(1, 40), @(2, 30), @(3, 20), @(4, 10))
        for ($c = 0; $c -lt $n; $c++) {
            $type = if ($c -eq 0) { 'standard' } else { Demo-Weighted $ctx @(@('standard', 60), @('private', 30), @('shared', 10)) }
            $cid = '19:' + ((Demo-Guid 'channel' ($t.Index * 10 + $c)) -replace '-', '') + '@thread.tacv2'
            $mk = if ($type -in 'private', 'shared') { "$($t.Id)/$cid" } else { $null }
            $name = if ($c -eq 0) { 'General' } else { Demo-Pick $ctx @('Announcements', 'Planning', 'Reviews', 'Leadership', 'Vendors', 'Social', 'Roadmap', 'Support') }
            $rows.Add([ordered]@{ TeamId = $t.Id; ChannelId = $cid; displayName = $name; description = $null; membershipType = $type; createdDateTime = (Demo-Iso ([datetime]$t.Created).AddMinutes(2 + $c)); isFavoriteByDefault = [int]($c -eq 0); isArchived = 0
                tenantId = $ctx.TenantId; HostTeamId = $t.Id; IsIncoming = 0; MembersKey = $mk })
            if ($mk) { $memberKeys.Add(@($mk, $t, $type)) }
        }
        $items[$t.Id] = @{ Table = 'Teams_Channel'; VisitTable = 'Teams_ChannelVisit'; Rows = @($rows); Visit = [ordered]@{ TeamId = $t.Id; State = 'Active'; ChannelCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'graph-team-channels' -When $visitAt -Items $items

    # channel members: the private and shared channels
    $items = [ordered]@{}; $mi = 0
    foreach ($mk in $memberKeys) {
        $t = $mk[1]; $teamId = $t.Id; $channelId = ($mk[0] -split '/')[1]
        $ids = @($t.Members | Select-Object -First (Demo-Int $ctx 2 6))
        $rows = @(foreach ($uid in $ids) {
            $u = $ctx.UserById[$uid]; if (-not $u) { continue }
            $owner = ($t.Owners -contains $uid)
            [ordered]@{ TeamId = $teamId; ChannelId = $channelId; MemberType = 'aadUserConversationMember'; MembershipId = (Demo-Guid 'membership' (100000 * $mi + $u.Index)); Roles = $(if ($owner) { '["owner"]' } elseif ($u.Type -eq 'Guest') { '["guest"]' } else { '[]' })
                Role = $(if ($owner) { 'owner' } elseif ($u.Type -eq 'Guest') { 'guest' } else { 'member' }); DisplayName = $u.Display; UserId = $u.Id; Email = $u.Mail; TenantId = $ctx.TenantId }
        })
        $mi++
        $items[$mk[0]] = @{ Table = 'Teams_ChannelMember'; VisitTable = 'Teams_ChannelMemberVisit'; Rows = $rows; Visit = [ordered]@{ MembersKey = $mk[0]; TeamId = $teamId; ChannelId = $channelId; State = 'Active'; MemberCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'graph-team-channel-members' -When $visitAt -Items $items

    # ---------------------------------------------------------------- Exchange recipients: distribution lists, dynamic lists (and their members), mail contacts
    $dls = @($ctx.Groups | Where-Object { $_.Kind -eq 'dl' })
    function DlRow($g, [string]$type) {
        $owner = if ($g.Owners.Count) { $ctx.UserById[$g.Owners[0]] } else { $null }
        [ordered]@{ Identity = $g.Nick; Guid = $g.Id; ExchangeObjectId = $g.Id; ExternalDirectoryObjectId = $g.Id; Name = $g.Nick; DisplayName = $g.Name; Alias = $g.Nick; PrimarySmtpAddress = "$($g.Nick.ToLowerInvariant())@contoso.com"
            EmailAddresses = (J @("SMTP:$($g.Nick.ToLowerInvariant())@contoso.com")); RecipientTypeDetails = $type; GroupType = 'Universal'
            ManagedBy = (J @(if ($owner) { $owner.Alias })); ManagedByWithDisplayNames = (J @(if ($owner) { $owner.Display })); HiddenFromAddressListsEnabled = [int](Demo-Chance $ctx 0.05)
            RequireSenderAuthenticationEnabled = [int](-not (Demo-Chance $ctx 0.1)); ModerationEnabled = 0; MemberJoinRestriction = 'Closed'; MemberDepartRestriction = 'Closed'
            WhenCreated = (Demo-Iso ([datetime]$g.Created)); WhenChanged = (Demo-Iso ([datetime]$g.Created).AddDays(30)); IsDirSynced = 0 }
    }
    $total += Demo-LandSweep $ctx -Feed 'exo-distribution-groups' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Exo_DistributionGroup = @($dls | Where-Object { $_.Created -le $when } | ForEach-Object { DlRow $_ 'MailUniversalDistributionGroup' }) }
    }
    $depts = @($ctx.Departments | Select-Object -First 8)
    $dyn = @(for ($i = 0; $i -lt $depts.Count; $i++) { @{ Index = $i; Id = (Demo-Guid 'ddg' $i); Name = "All $($depts[$i])"; Nick = "All" + ($depts[$i] -replace '[^A-Za-z]', ''); Dept = $depts[$i]; Created = $now.AddDays(-(200 + 17 * $i)) } })
    $total += Demo-LandSweep $ctx -Feed 'exo-dynamic-distribution-groups' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Exo_DynamicDistributionGroup = @($dyn | Where-Object { $_.Created -le $when } | ForEach-Object {
            [ordered]@{ Identity = $_.Nick; Guid = $_.Id; ExchangeObjectId = $_.Id; ExternalDirectoryObjectId = $_.Id; Name = $_.Nick; DisplayName = $_.Name; Alias = $_.Nick; PrimarySmtpAddress = "$($_.Nick.ToLowerInvariant())@contoso.com"
                EmailAddresses = (J @("SMTP:$($_.Nick.ToLowerInvariant())@contoso.com")); RecipientTypeDetails = 'DynamicDistributionGroup'
                RecipientFilter = "((Department -eq '$($_.Dept)') -and (RecipientType -eq 'UserMailbox'))"; RecipientContainer = 'contoso.onmicrosoft.com'; IncludedRecipients = 'MailboxUsers'
                ManagedBy = '[]'; ModerationEnabled = 0; WhenCreated = (Demo-Iso $_.Created); WhenChanged = (Demo-Iso $_.Created.AddDays(10)) } }) }
    }
    $items = [ordered]@{}
    foreach ($d in $dyn) {
        $people = @($ctx.Members | Where-Object { $_.Dept -eq $d.Dept -and $_.Enabled } | Select-Object -First 40)
        $rows = @($people | ForEach-Object { [ordered]@{ DynamicGroup = $d.Id; MemberIdentity = $_.Alias; MemberExternalDirectoryObjectId = $_.Id; PrimarySmtpAddress = $_.Mail; DisplayName = $_.Display; RecipientType = 'UserMailbox'; RecipientTypeDetails = 'UserMailbox' } })
        $items[$d.Id] = @{ Table = 'Exo_DynamicDistributionGroupMember'; VisitTable = 'Exo_DynamicDistributionGroupMemberVisit'; Rows = $rows; Visit = [ordered]@{ DynamicGroup = $d.Id; State = 'Active'; MemberCount = $rows.Count } }
    }
    $total += Demo-LandVisit $ctx -Feed 'exo-dynamic-distribution-group-members' -When $visitAt -Items $items
    $contacts = @(for ($i = 0; $i -lt [int](60 * $ctx.Scale + 6); $i++) {
        $u = $ctx.Guests[$i % $ctx.Guests.Count]; @{ Index = $i; Id = (Demo-Guid 'contact' $i); Display = $u.Display; Alias = "contact$i"; Mail = $u.Mail; Type = $(if ($i % 4 -eq 0) { 'MailUser' } else { 'MailContact' }); Created = $now.AddDays(-(30 + 11 * $i % 600)) } })
    $total += Demo-LandSweep $ctx -Feed 'exo-mail-contacts' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Exo_MailContact = @($contacts | Where-Object { $_.Created -le $when } | ForEach-Object {
            [ordered]@{ Identity = $_.Alias; ExchangeObjectId = $_.Id; ExternalDirectoryObjectId = $_.Id; Name = $_.Display; DisplayName = $_.Display; Alias = $_.Alias; ExternalEmailAddress = "SMTP:$($_.Mail)"
                PrimarySmtpAddress = "$($_.Alias)@contoso.com"; EmailAddresses = (J @("SMTP:$($_.Alias)@contoso.com")); RecipientType = $_.Type; RecipientTypeDetails = $_.Type; HiddenFromAddressListsEnabled = 0
                WhenCreated = (Demo-Iso $_.Created); WhenChanged = (Demo-Iso $_.Created.AddDays(5)) } }) }
    }

    # ---------------------------------------------------------------- Power BI workspaces and the Graph usage reports
    $ws = @(for ($i = 0; $i -lt [int](30 * $ctx.Scale + 4); $i++) { @{ Id = (Demo-Guid 'workspace' $i); Name = "$(Demo-Pick $ctx $ctx.Departments) $(Demo-Pick $ctx @('Reporting', 'Analytics', 'Dashboards', 'Metrics')) $i"; State = $(if ($i % 11 -eq 7) { 'Deleted' } else { 'Active' }); Type = $(if ($i % 9 -eq 0) { 'PersonalGroup' } else { 'Workspace' }); Cap = ($i % 5 -eq 0) } })
    $total += Demo-LandSweep $ctx -Feed 'powerbi-workspaces' -Dates $dates -Build {
        param($when, $isNewest)
        @{ PowerBi_Workspace = @($ws | ForEach-Object { [ordered]@{ Id = $_.Id; Name = $_.Name; Type = $_.Type; State = $_.State; IsOnDedicatedCapacity = [int]$_.Cap; IsReadOnly = 0; IsOrphaned = [int]($_.State -eq 'Deleted') } }) }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-report-active-users' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Report_ActiveUserDetail = (Demo-ApplyRecordedUse $ctx 'active' ((@(Demo-ReportMembers $ctx) + @(Demo-ReportGuests $ctx)) | ForEach-Object {
            $a = $_.Index % 40
            [ordered]@{ Report_Refresh_Date = (Day $when.AddDays(-2)); User_Principal_Name = $_.Upn; Display_Name = $_.Display; Is_Deleted = 'False'; Deleted_Date = ''
                Has_Exchange_License = 'True'; Has_OneDrive_License = 'True'; Has_SharePoint_License = 'True'; Has_Teams_License = 'True'
                Exchange_Last_Activity_Date = (Day $when.AddDays(-2 - $a)); OneDrive_Last_Activity_Date = (Day $when.AddDays(-2 - $a * 2)); SharePoint_Last_Activity_Date = (Day $when.AddDays(-2 - $a * 3)); Teams_Last_Activity_Date = (Day $when.AddDays(-2 - $a)) } })) }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-report-teams-team-activity' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Report_TeamsTeamActivityDetail = @($teams | ForEach-Object {
            $k = [int]($_.Index % 17)
            [ordered]@{ Report_Refresh_Date = (Day $when.AddDays(-2)); Team_Id = $_.Id; Team_Name = $_.Name; Team_Type = $(if ($_.Visibility -eq 'Public') { 'Public' } else { 'Private' }); Is_Deleted = 'False'; Last_Activity_Date = (Day $when.AddDays(-2 - $k))
                Active_Users = [string](3 + $k); Active_Channels = [string](1 + $k % 4); Guests = [string]($k % 3); Reply_Messages = [string](10 * $k); Post_Messages = [string](5 * $k); Channel_Messages = [string](15 * $k); Meetings_Organized = [string]($k % 6) } }) }
    }
    $total += Demo-LandSweep $ctx -Feed 'graph-report-teams-user-activity' -Dates $dates -Build {
        param($when, $isNewest)
        @{ Report_TeamsUserActivityDetail = (Demo-ApplyRecordedUse $ctx 'teams' @(Demo-ReportMembers $ctx | ForEach-Object {
            $k = [int]($_.Index % 23)
            [ordered]@{ Report_Refresh_Date = (Day $when.AddDays(-2)); User_Principal_Name = $_.Upn; Last_Activity_Date = (Day $when.AddDays(-2 - $k)); Is_Deleted = 'False'; Team_Chat_Messages = [string](12 * $k); Private_Chat_Messages = [string](20 * $k)
                Calls = [string]($k % 7); Meetings = [string]($k % 9); Has_Other_Action = 'Yes'; Report_Period = '180' } })) }
    }
    $total
}
