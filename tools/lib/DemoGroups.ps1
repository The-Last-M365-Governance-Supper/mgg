# DemoGroups.ps1 - demo data of the groups pack and the service pack (tools\New-MggDemoStore.ps1). All invented, contoso.
#   graph-groups (delta: a baseline 35 days ago and six delta loads), graph-group-owners (visit), graph-service-health, graph-service-issues, graph-service-messages.
# Groups come from $ctx.Groups (ids, names, owners, members) with the faults planted here: empty and ownerless groups, disabled owners, hidden membership,
# dynamic and synced groups, nested chains (one deep, one circular), members the directory does not know, guests in public groups.

function Add-MggDemoGroups($ctx) {
    $total = 0
    $total += Add-MggDemoGroupsDirectory $ctx
    $total += Add-MggDemoServiceHealth $ctx
    $total
}

function Add-MggDemoGroupsDirectory($ctx) {
    $now = $ctx.Now
    $T = @{ user = '#microsoft.graph.user'; group = '#microsoft.graph.group' }
    # ---------------------------------------------------------------- local copies of the groups, so the planted faults do not change the shared world
    $Grp = [System.Collections.Generic.List[object]]::new()
    foreach ($g in $ctx.Groups) {
        $c = @{ Id = $g.Id; Name = $g.Name; Nick = $g.Nick; Mail = $g.Mail; Kind = $g.Kind; Created = [datetime]$g.Created; Vis = $g.Visibility; Dyn = $false; Sync = $false; MailSec = $false; Fixed = $false
                Owners = [System.Collections.Generic.List[string]]::new([string[]]@($g.Owners)); Members = [System.Collections.Generic.List[object]]::new(); Desc = $null; Deleted = $false }
        foreach ($m in $g.Members) { $c.Members.Add(@($m, 'user')) }
        $Grp.Add($c)
    }
    function Take($list, [int]$n) { $r = @($list | Where-Object { -not $_.Fixed } | Select-Object -First $n); foreach ($x in $r) { $x.Fixed = $true }; $r }   # a group takes one fault only
    $m365 = @($Grp | Where-Object { $_.Kind -eq 'm365' }); $sec = @($Grp | Where-Object { $_.Kind -eq 'security' }); $dl = @($Grp | Where-Object { $_.Kind -eq 'dl' })
    $enabled = @($ctx.Members | Where-Object { $_.Enabled -eq 1 }); $disabled = @($ctx.Members | Where-Object { $_.Enabled -eq 0 })
    # three groups created yesterday (they show as Created in the newest load)
    foreach ($g in (Take ($m365 | Where-Object { $_.Members.Count -gt 3 }) 3)) { $g.Created = $now.AddDays(-1).AddHours(-3) }
    # empty groups (old): the first 9 also have no owner (abandoned)
    $emp = @(Take ($m365 | Where-Object { $_.Created -lt $now.AddDays(-40) }) 8)
    $emp += @(Take ($sec | Where-Object { $_.Created -lt $now.AddDays(-40) }) 6)
    $i = 0; foreach ($g in $emp) { $g.Members.Clear(); if ($i -lt 9) { $g.Owners.Clear() }; $i++ }
    # owners that are all disabled accounts
    foreach ($g in (Take ($m365 + $sec) 7)) { $g.Owners.Clear(); $g.Owners.Add($disabled[$ctx.Rng.Next(0, $disabled.Count)].Id); if (Demo-Chance $ctx 0.4) { $g.Owners.Add($disabled[$ctx.Rng.Next(0, $disabled.Count)].Id) } }
    # synced from a local directory (security groups; owners are kept there)
    foreach ($g in (Take $sec 16)) { $g.Sync = $true; $g.Owners.Clear() }
    # dynamic membership
    $rules = @('(user.department -eq "Sales")', '(user.department -eq "Finance") and (user.accountEnabled -eq true)', '(user.country -eq "GB")', '(user.userType -eq "Guest")', '(user.city -eq "Berlin")')
    foreach ($g in (Take $sec 10)) { $g.Dyn = $rules[$ctx.Rng.Next(0, $rules.Count)] }
    foreach ($g in (Take $m365 4)) { $g.Dyn = '(user.department -eq "Engineering")' }
    # mail-enabled security
    foreach ($g in (Take $sec 6)) { $g.MailSec = $true; $g.Mail = ($g.Nick.ToLowerInvariant() + '@contoso.com') }
    # hidden membership
    foreach ($g in (Take $m365 5)) { $g.Vis = 'HiddenMembership' }
    # guests inside public Microsoft 365 groups
    foreach ($g in (Take ($m365 | Where-Object { $_.Vis -eq 'Public' }) 8)) { foreach ($k in 1..3) { $g.Members.Add(@($ctx.Guests[$ctx.Rng.Next(0, $ctx.Guests.Count)].Id, 'user')) } }
    # members the directory does not know (a user deleted from the directory)
    $ghost = 0; foreach ($g in (Take ($m365 + $sec) 8)) { foreach ($k in 1..(Demo-Int $ctx 1 3)) { $g.Members.Add(@((Demo-Guid 'ghost' $ghost), 'user')); $ghost++ } }
    # nested groups: a chain of six security groups (deep), two groups in each other (circular), and some ordinary nesting
    $chain = @(Take $sec 6); for ($k = 0; $k -lt 5; $k++) { $chain[$k + 1].Members.Add(@($chain[$k].Id, 'group')) }
    $circ = @(Take $sec 2); $circ[0].Members.Add(@($circ[1].Id, 'group')); $circ[1].Members.Add(@($circ[0].Id, 'group'))
    $pool = @($sec + $m365)
    foreach ($g in (Take $sec 12)) { $p = $pool[$ctx.Rng.Next(0, $pool.Count)]; if ($p.Id -ne $g.Id) { $g.Members.Add(@($p.Id, 'group')) } }
    # big groups
    $all = @{ Id = (Demo-Guid 'group-all' 1); Name = 'All Contoso Staff'; Nick = 'AllContosoStaff'; Mail = 'all-staff@contoso.com'; Kind = 'm365'; Created = $now.AddDays(-900); Vis = 'Public'; Dyn = '(user.userType -eq "Member")'; Sync = $false; MailSec = $false
              Owners = [System.Collections.Generic.List[string]]::new([string[]]@($ctx.Admins[0].Id, $ctx.Admins[1].Id)); Members = [System.Collections.Generic.List[object]]::new(); Desc = 'Every employee'; Deleted = $false; Fixed = $true }
    foreach ($u in $enabled) { $all.Members.Add(@($u.Id, 'user')) }
    $gst = @{ Id = (Demo-Guid 'group-all' 2); Name = 'Contoso External Guests'; Nick = 'ContosoExternalGuests'; Mail = $null; Kind = 'security'; Created = $now.AddDays(-700); Vis = $null; Dyn = '(user.userType -eq "Guest")'; Sync = $false; MailSec = $false
              Owners = [System.Collections.Generic.List[string]]::new([string[]]@($ctx.Admins[2].Id)); Members = [System.Collections.Generic.List[object]]::new(); Desc = 'All guest accounts'; Deleted = $false; Fixed = $true }
    foreach ($u in $ctx.Guests) { $gst.Members.Add(@($u.Id, 'user')) }
    $Grp.Add($all); $Grp.Add($gst)
    # the nine licensing groups of the identity area (same ids and names as there: Demo-Guid 'licgroup' 0 to 7 and 20), so that they are in the group list and Group_UsedFor has licence rows. Security groups, two owners, three members each.
    $licDef = @(@(0, 'LIC-M365-E5'), @(1, 'LIC-M365-E3'), @(2, 'LIC-M365-F3'), @(3, 'LIC-PowerBI-Pro'), @(4, 'LIC-Visio'), @(5, 'LIC-TeamsPhone'), @(6, 'LIC-Entra-P2'), @(7, 'LIC-Legacy-Trial'), @(20, 'LIC-Compliance'))
    $li = 0; foreach ($ld in $licDef) {
        $lg = @{ Id = (Demo-Guid 'licgroup' $ld[0]); Name = $ld[1]; Nick = ($ld[1] -replace '[^A-Za-z0-9]', ''); Mail = $null; Kind = 'security'; Created = $now.AddDays(-600); Vis = $null; Dyn = $(if ($ld[0] -le 2) { '(user.userType -eq "Member") and (user.department -ne null)' } else { $null }); Sync = $false; MailSec = $false
                 Owners = [System.Collections.Generic.List[string]]::new([string[]]@($ctx.Admins[0].Id, $ctx.Admins[1].Id)); Members = [System.Collections.Generic.List[object]]::new(); Desc = $null; Deleted = $false; Fixed = $true }
        foreach ($j in 0..2) { $lg.Members.Add(@($enabled[($li * 3 + $j) % $enabled.Count].Id, 'user')) }
        $Grp.Add($lg); $li++
    }
    # groups that will be deleted in the delta loads (they exist in the baseline only)
    $delLoad = @(1, 2, 3, 4, 6, 6); $deleted = @()
    for ($k = 0; $k -lt 6; $k++) {
        $d = @{ Id = (Demo-Guid 'group-del' $k); Name = "Retired Project $($k + 1)"; Nick = "RetiredProject$k"; Mail = "retiredproject$k@contoso.com"; Kind = 'm365'; Created = $now.AddDays(-(300 + $k * 40)); Vis = 'Private'; Dyn = $false; Sync = $false; MailSec = $false
                Owners = [System.Collections.Generic.List[string]]::new(); Members = [System.Collections.Generic.List[object]]::new(); Desc = $null; Deleted = $true; DelLoad = $delLoad[$k] }
        foreach ($j in 1..(Demo-Int $ctx 3 9)) { $d.Members.Add(@($enabled[$ctx.Rng.Next(0, $enabled.Count)].Id, 'user')) }
        $deleted += $d
    }
    # a member appears once per group
    foreach ($g in (@($Grp) + $deleted)) { $seen = @{}; $keep = [System.Collections.Generic.List[object]]::new(); foreach ($m in $g.Members) { if (-not $seen.ContainsKey($m[0])) { $seen[$m[0]] = 1; $keep.Add($m) } }; $g.Members = $keep }

    # ---------------------------------------------------------------- loads: baseline 35 days ago, six deltas, the newest 40 minutes ago
    $dates = @(@(-35, -28, -21, -14, -7, -2) | ForEach-Object { $now.AddDays($_) }); $dates += $now.AddMinutes(-40)
    $nLoads = $dates.Count
    foreach ($g in $Grp) { $g.Appears = $nLoads - 1; for ($k = 0; $k -lt $nLoads; $k++) { if ($g.Created -le $dates[$k]) { $g.Appears = $k; break } } }

    function GroupRow($g) {
        $types = if ($g.Kind -eq 'm365') { if ($g.Dyn) { '["Unified","DynamicMembership"]' } else { '["Unified"]' } } elseif ($g.Dyn) { '["DynamicMembership"]' } else { '[]' }
        $mailEn = if ($g.Kind -eq 'm365' -or $g.Kind -eq 'dl' -or $g.MailSec) { 1 } else { 0 }
        $secEn = if ($g.Kind -eq 'm365' -or $g.Kind -eq 'dl') { 0 } else { 1 }
        $r = [ordered]@{ id = $g.Id; displayName = $g.Name; mailNickname = $g.Nick; mailEnabled = $mailEn; securityEnabled = $secEn; groupTypes = $types; createdDateTime = (Demo-Iso $g.Created); ODataType = '#microsoft.graph.group' }
        if ($mailEn) { $r.mail = $(if ($g.Mail) { $g.Mail } else { $g.Nick.ToLowerInvariant() + '@contoso.com' }) }
        if ($g.Vis -and $g.Kind -eq 'm365') { $r.visibility = $g.Vis }
        if ($g.Sync) { $r.onPremisesSyncEnabled = 1 }
        if ($g.Dyn) { $r.membershipRule = $g.Dyn }
        if ($g.Desc) { $r.description = $g.Desc }
        $r
    }
    function MemberRow($gid, $m, [switch]$Removed) { $r = [ordered]@{ groupId = $gid; memberId = $m[0]; ODataType = $T[$m[1]] }; if ($Removed) { $r._Removed = 1 }; $r }

    # membership changes: gained pairs (not in the baseline), lost pairs (in the baseline, not now). Many in the newest load.
    $stable = @($Grp | Where-Object { $_.Appears -eq 0 -and $_.Members.Count -gt 6 })
    $gained = [System.Collections.Generic.List[object]]::new(); $lost = [System.Collections.Generic.List[object]]::new(); $gainedKey = @{}
    for ($k = 0; $k -lt 70; $k++) {
        $g = $stable[$ctx.Rng.Next(0, $stable.Count)]; $cand = @($g.Members | Where-Object { $_[1] -eq 'user' })
        if ($cand.Count -eq 0) { continue }
        $m = $cand[$ctx.Rng.Next(0, $cand.Count)]; $key = "$($g.Id)|$($m[0])"
        if (-not $gainedKey.ContainsKey($key)) { $ld = $(if ($k -lt 28) { $nLoads - 1 } else { 1 + ($k % ($nLoads - 2)) }); $gainedKey[$key] = $ld; $gained.Add(@{ G = $g; M = $m; Load = $ld }) }
    }
    for ($k = 0; $k -lt 30; $k++) {
        $g = $stable[$ctx.Rng.Next(0, $stable.Count)]; $u = $enabled[$ctx.Rng.Next(0, $enabled.Count)]
        if ($g.Members | Where-Object { $_[0] -eq $u.Id }) { continue }
        $lost.Add(@{ G = $g; M = @($u.Id, 'user'); Load = $(if ($k -lt 11) { $nLoads - 1 } else { 1 + ($k % ($nLoads - 2)) }) })
    }
    # baseline
    $bg = [System.Collections.Generic.List[object]]::new(); $bm = [System.Collections.Generic.List[object]]::new()
    foreach ($g in (@($Grp | Where-Object { $_.Appears -eq 0 }) + $deleted)) {
        $bg.Add((GroupRow $g))
        foreach ($m in $g.Members) { if (-not $gainedKey.ContainsKey("$($g.Id)|$($m[0])")) { $bm.Add((MemberRow $g.Id $m)) } }
    }
    foreach ($x in $lost) { $bm.Add((MemberRow $x.G.Id $x.M)) }
    # deltas
    $deltas = @()
    for ($k = 1; $k -lt $nLoads; $k++) {
        $gr = [System.Collections.Generic.List[object]]::new(); $mr = [System.Collections.Generic.List[object]]::new()
        foreach ($g in ($Grp | Where-Object { $_.Appears -eq $k })) { $gr.Add((GroupRow $g)); foreach ($m in $g.Members) { $mr.Add((MemberRow $g.Id $m)) } }
        foreach ($d in ($deleted | Where-Object { $_.DelLoad -eq $k })) { $gr.Add([ordered]@{ id = $d.Id; _Removed = 1 }); $mr.Add([ordered]@{ groupId = $d.Id; _Removed = 1 }) }
        foreach ($x in ($gained | Where-Object { $_.Load -eq $k })) { $mr.Add((MemberRow $x.G.Id $x.M)) }
        foreach ($x in ($lost | Where-Object { $_.Load -eq $k })) { $mr.Add((MemberRow $x.G.Id $x.M -Removed)) }
        # a changed description of a group that exists (only the changed property is written)
        foreach ($g in @($stable | Select-Object -Skip ($k * 3) -First 3)) { $gr.Add([ordered]@{ id = $g.Id; description = "Updated $($dates[$k].ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture))" }) }
        $deltas += , @{ When = $dates[$k]; Tables = @{ Entra_Group = $gr; Entra_GroupMember = $mr } }
    }
    $n = Demo-LandDelta $ctx -Feed 'graph-groups' -BaselineWhen $dates[0] -Baseline @{ Entra_Group = $bg; Entra_GroupMember = $bm } -Deltas $deltas

    # ---------------------------------------------------------------- owners: one visit load over the groups that exist now
    $items = [ordered]@{}
    foreach ($g in $Grp) {
        $rows = @(foreach ($oid in $g.Owners) {
            $u = $ctx.UserById[$oid]
            [ordered]@{ GroupId = $g.Id; OwnerId = $oid; OwnerType = 'user'; DisplayName = $u.Display; UserPrincipalName = $u.Upn; AccountEnabled = $u.Enabled } })
        $items[$g.Id] = @{ Table = 'Entra_GroupOwner'; Rows = $rows; VisitTable = 'Entra_GroupOwnerVisit'; Visit = [ordered]@{ GroupId = $g.Id; State = 'Active'; OwnerCount = $rows.Count } }
    }
    $n += Demo-LandVisit $ctx -Feed 'graph-group-owners' -When $now.AddHours(-3) -Items $items
    $n
}

function Add-MggDemoServiceHealth($ctx) {
    $now = $ctx.Now; $n = 0
    $services = @(@('Exchange Online', 'EX'), @('SharePoint Online', 'SP'), @('Microsoft Teams', 'TM'), @('Microsoft 365 apps', 'MO'), @('OneDrive for Business', 'OD'), @('Microsoft Intune', 'IT'), @('Microsoft Entra', 'AD'),
                  @('Power BI', 'PB'), @('Planner', 'PL'), @('Viva Engage', 'YA'), @('Microsoft Defender XDR', 'DF'), @('Dynamics 365 Apps', 'DY'), @('Microsoft Forms', 'FO'), @('Microsoft Bookings', 'BK'), @('Microsoft Stream', 'ST'), @('Universal Print', 'UP'))
    $state = @{ 'Microsoft Teams' = 'serviceInterruption'; 'Exchange Online' = 'serviceDegradation'; 'SharePoint Online' = 'investigating'; 'Power BI' = 'restoringService'; 'Planner' = 'serviceRestored'; 'Microsoft Forms' = 'falsePositive' }
    # ---- health: two loads (yesterday, newest)
    $n += Demo-LandSweep $ctx -Feed 'graph-service-health' -Dates @($now.AddDays(-1), $now.AddMinutes(-12)) -Build {
        param($when, $isNewest)
        @{ Svc_HealthOverview = @(foreach ($s in $services) { [ordered]@{ id = ($s[0] -replace ' ', ''); service = $s[0]; status = $(if ($isNewest -and $state.ContainsKey($s[0])) { $state[$s[0]] } else { 'serviceOperational' }) } }) }
    }
    # ---- issues: about 130 over the last 120 days; a few open now
    $features = @{ 'EX' = @('E-Mail and calendar access', 'Mail flow', 'Search'); 'SP' = @('SharePoint Features', 'Site access', 'Search'); 'TM' = @('Meetings', 'Chat, Channels and Teams', 'Calling'); 'MO' = @('Office Client Applications', 'Licensing')
                   'OD' = @('Sync', 'Sharing'); 'IT' = @('Enrollment', 'Policy delivery'); 'AD' = @('Sign-in', 'Multi-factor authentication'); 'PB' = @('Report rendering', 'Dataset refresh'); 'PL' = @('Task sync'); 'YA' = @('Feed'); 'DF' = @('Alerts', 'Advanced hunting')
                   'DY' = @('Sales', 'Customer service'); 'FO' = @('Form submissions'); 'BK' = @('Booking pages'); 'ST' = @('Playback'); 'UP' = @('Print jobs') }
    $syms = @('Users may be unable to {0}.', 'Some users are seeing delays when they {0}.', 'Admins may be unable to {0}.', 'Users might experience intermittent errors when they {0}.')
    $verbs = @('open shared items', 'send or receive messages', 'join scheduled meetings', 'refresh reports', 'sign in', 'view recent activity', 'load the admin pages', 'sync files')
    $issues = [System.Collections.Generic.List[object]]::new()
    for ($k = 0; $k -lt 130; $k++) {
        $s = $services[$ctx.Rng.Next(0, $services.Count)]; $incident = Demo-Chance $ctx 0.62
        $start = $now.AddDays(-(Demo-Int $ctx 1 118)).AddHours(-(Demo-Int $ctx 0 23)).AddMinutes(-(Demo-Int $ctx 0 59))
        $durH = if ($incident) { [math]::Round(1 + $ctx.Rng.NextDouble() * 40, 1) } else { [math]::Round(6 + $ctx.Rng.NextDouble() * 150, 1) }
        $feat = @($features[$s[1]]); $feat = $feat[$ctx.Rng.Next(0, $feat.Count)]
        $issues.Add(@{ Id = ('{0}{1}' -f $s[1], (700000 + $k * 37)); Service = $s[0]; Incident = $incident; Start = $start; DurH = $durH; Verb = $verbs[$ctx.Rng.Next(0, $verbs.Count)]; Feature = $feat; Open = $false })
    }
    # planted: open incidents (three long ones), open advisories
    $plant = @(@(0, 2, $true, 5.5, 'Microsoft Teams'), @(1, 3, $true, 4.2, 'Exchange Online'), @(2, 1, $true, 9.0, 'SharePoint Online'), @(3, 0, $true, 0.3, 'Power BI'), @(4, 14, $false, 20, 'Microsoft Intune'), @(5, 6, $false, 3, 'OneDrive for Business'))
    foreach ($p in $plant) { $i = $issues[$p[0]]; $i.Open = $true; $i.Incident = $p[2]; $i.Service = $p[4]; $i.Start = $now.AddDays(-$p[3]); $i.Id = ('{0}{1}' -f (@($services | Where-Object { $_[0] -eq $p[4] })[0][1]), (800000 + $p[0])) }
    $n += Demo-LandSweep $ctx -Feed 'graph-service-issues' -Dates @($now.AddDays(-75), $now.AddDays(-38), $now.AddMinutes(-12)) -Build {
        param($when, $isNewest)
        $ir = [System.Collections.Generic.List[object]]::new(); $pr = [System.Collections.Generic.List[object]]::new()
        $texts = @('We are investigating the reports of this issue and will provide an update shortly.', 'We have identified the cause and are working on a fix.', 'We are applying the fix and monitoring the service as it recovers.', 'The fix has been deployed and service is recovering for most users.', 'This issue is resolved. Affected users should see normal service.')
        foreach ($i in $issues) {
            $end = if ($i.Open) { $null } else { $i.Start.AddHours($i.DurH) }
            if ($i.Start -gt $when) { continue }
            if ($end -and $end -lt $when.AddDays(-30)) { continue }
            $closed = [bool]($end -and $end -le $when)
            $status = if ($closed) { Demo-Pick $ctx @('serviceRestored', 'postIncidentReviewPublished', 'resolved') } elseif ($i.Incident) { Demo-Pick $ctx @('investigating', 'serviceDegradation', 'restoringService', 'extendedRecovery') } else { 'serviceDegradation' }
            $title = if ($i.Incident) { "$($i.Feature): users may be unable to $($i.Verb)" } else { "$($i.Feature): reduced performance for some users" }
            $ir.Add([ordered]@{ id = $i.Id; title = $title; service = $i.Service; feature = $i.Feature; featureGroup = $i.Feature; classification = $(if ($i.Incident) { 'incident' } else { 'advisory' }); origin = 'microsoft'; status = $status
                impactDescription = ($syms[$i.Start.Day % 4] -f $i.Verb); isResolved = [int]$closed; startDateTime = (Demo-Iso $i.Start); endDateTime = $(if ($closed) { Demo-Iso $end } else { $null }); lastModifiedDateTime = (Demo-Iso $(if ($closed) { $end } else { $when.AddMinutes(-20) })) })
            $np = if ($closed) { if ($i.DurH -gt 12) { 5 } else { 4 } } else { 2 }
            for ($q = 0; $q -lt $np; $q++) {
                $at = if ($closed) { $i.Start.AddHours($i.DurH * $q / [math]::Max(1, $np - 1)) } else { $i.Start.AddHours(2 * $q + 0.2) }
                $txt = if ($closed -and $q -eq $np - 1) { $texts[4] } else { $texts[[math]::Min($q, 3)] }
                $pr.Add([ordered]@{ issueId = $i.Id; PostNo = ($q + 1); createdDateTime = (Demo-Iso $at); postType = $(if ($q -eq 0) { 'regular' } else { 'quick' }); contentType = 'text'; content = $txt })
            }
        }
        @{ Svc_Issue = $ir; Svc_IssuePost = $pr }
    }
    # ---- Message Center: 95 posts, nine with an action date in the next two weeks, twelve major changes still running
    $titles = @('Retirement of the legacy {0} setting', 'New {0} experience rolling out', 'Action required: update your {0} configuration', '{0} will change how external sharing is handled', 'Updated: {0} admin controls move to a new page', 'Reminder: {0} feature ends soon', 'Introducing a new {0} report for admins', '{0}: new default for recipient limits')
    $tags = @('New feature', 'Updated message', 'Admin impact', 'User impact', 'Retirement', 'Major update')
    $msgs = [System.Collections.Generic.List[object]]::new()
    for ($k = 0; $k -lt 95; $k++) {
        $svc = $services[[int][math]::Floor([math]::Pow((Demo-Int $ctx 0 999) / 1000.0, 2.2) * $services.Count)][0]
        $major = Demo-Chance $ctx 0.16; $cat = Demo-Weighted $ctx @(@('preventOrFixIssue', 18), @('planForChange', 52), @('stayInformed', 30))
        $start = $now.AddDays(-(Demo-Int $ctx 1 100))
        $act = if (Demo-Chance $ctx 0.55) { $now.AddDays((Demo-Int $ctx -40 60)) } else { $null }
        if ($k -lt 9) { $act = $now.AddDays($k + 1) }
        $end = if (Demo-Chance $ctx 0.2) { $now.AddDays(-(Demo-Int $ctx 1 30)) } else { $null }
        if ($k -lt 12) { $major = $true; $end = $null }
        $sev = if ($k -lt 3) { 'critical' } else { Demo-Weighted $ctx @(@('normal', 70), @('high', 27), @('critical', 3)) }
        $msgs.Add([ordered]@{ id = ('MC{0}' -f (600000 + $k * 113)); title = ($titles[$k % $titles.Count] -f $svc); category = $cat; severity = $sev; isMajorChange = [int]$major
            actionRequiredByDateTime = $(if ($act) { Demo-Iso $act } else { $null }); startDateTime = (Demo-Iso $start); endDateTime = $(if ($end) { Demo-Iso $end } else { $null }); lastModifiedDateTime = (Demo-Iso $start.AddDays(1))
            services = (ConvertTo-Json -Compress -InputObject @($svc)); tags = (ConvertTo-Json -Compress -InputObject @($tags[$k % $tags.Count], $tags[($k + 2) % $tags.Count])); bodyContentType = 'html'; bodyContent = "<p>Invented message $k for demonstration.</p>" })
    }
    $n += Demo-LandSweep $ctx -Feed 'graph-service-messages' -Dates @($now.AddDays(-20), $now.AddHours(-2)) -Build { param($when, $isNewest) @{ Svc_Message = @($msgs | Where-Object { $isNewest -or $_.startDateTime -le (Demo-Iso $when) }) } }
    $n
}

