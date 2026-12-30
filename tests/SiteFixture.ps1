# SiteFixture.ps1 - dot-sourced by Test-SiteReport.ps1 and Test-SiteDashboards.ps1: builds a small store of invented contoso data in the landing
# tables of the SharePoint collectors (and of the two feeds the report proposes), so the views of reports\sites can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'SiteFixture.ps1')
#   New-SiteFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal] [-Exposure]
#
# Loads: 1 = "yesterday", 2 = "today" (the newest). Dates are relative to the moment the fixture is built. -NoGroups leaves out the groups feed (then a group id cannot be checked). -Minimal lands only spo-sites (the one feed a first page needs);
# every other landing table is then an empty placeholder once the report is installed.
# Expected by hand (load 2 unless said otherwise), site by name (https://contoso.sharepoint.com/sites/<name>):
#   hr        Group-connected, public group, owners ada and bob (enabled), 4 GB of 25 GB, active 5 days ago, classification Internal. Nothing wrong.
#   finance   Group-connected, private group, one owner (cy): SingleOwner. 20 GB, active 2 days ago, classification Internal.
#   orphan    Team site, owners read and none found: NoOwner; 30 GB, last activity 400 days ago: Inactive and InactiveLarge; no classification.
#   deadown   Team site, owners dan (disabled) and eve (not in the directory): OwnerGone; 1 GB, 250 days: Inactive (not large).
#   guestown  Team site, owners ada and the guest jo: ExternalOwner; sharing Anyone (more open than the tenant default).
#   everyone  Team site, "everyone except external users" is an administrator: OpenToEveryone.
#   nogroup   Group-connected to a group that was in the groups load of yesterday and is gone today: GroupGone (GroupLastSeen = yesterday's load), 1 GB.
#   lockedro  Team site, read-only; 24 of 25 GB used (96 percent): Locked and NearQuota.
#   archived  Team site, archived (FullyArchived): Locked.
#   vanished  in the site list, every visit got 404: SiteGone (Lifecycle Gone).
#   comms     Communication site owned through a Microsoft 365 group (OwnerGroups 1), sharing Organisation only.
#   proj      Team site, owners ada and bob in load 2 (ada and zed in load 1): OwnerAdded bob, OwnerRemoved zed. Storage 2 GB (load 1) to 8 GB (load 2): StorageGrew.
#   fresh     (load 2 only, created yesterday, no visit yet): Created; Not scanned.      oldsite (load 1 only): Deleted.
#   od-ada, od-bob   personal sites (OneDrive), not visited.
# Group owners (proposed feed): hr group ada and cy, finance group cy. Group members: hr ada, bob, cy and the guest jo; finance cy and dan.
#   Site_OwnerMismatch: hr differs (group-only cy, site-only bob), finance agrees (cy). -NoGroupOwners leaves the owners feed out: the group side is NULL.
# Users: ada, bob, cy (enabled), dan (disabled), jo (guest), 25 more. Groups: one public (hr), one private (finance), one for comms; none for nogroup.
# -Exposure also lands the two exposure feeds (spo-site-admin and spo-site-access, every load), on top of everything above (the rest of the fixture is unchanged, so the numbers above hold):
#   spo-site-admin  (search restriction RestrictContentOrgWideSearch: 1 = restricted)
#     restricted: hr (sharing as the number 1), nogroup, proj.   not restricted: finance, orphan, deadown, everyone, comms (comms carries the label label-confidential and sharing 0 as a number).
#     unknown: guestown (read, property missing in the answer: a tenant without the licence), lockedro (403, Denied), archived (404, NotFound), vanished (Deleted), fresh (not visited yet).
#     The admin feed also fills the tenant properties of Site_Inventory; the values equal the Spo_TenantSite ones, except that comms now has the label.
#   spo-site-access (roles on the root web; Limited Access never counts)
#     hr        owners ada, bob (Full Control through the site group HR Owners); the Microsoft 365 group claim of HR Team holds Edit through HR Members. 2 people, 1 group.
#     finance   cy owner; the site group Finance Members (Edit) holds Everyone except external users and the guest jo. 1 person, 1 guest, EEEU with Edit.
#     orphan    Everyone directly, Read. Nobody else. deadown: dan and eve (Edit directly). guestown: ada and the guest jo (Edit), Everyone with Limited Access only (no grant).
#     everyone  Everyone directly (Read) and EEEU through the site group Everyone Members (Contribute), plus an unknown claim (Other claim). Both = EEEU wins with Contribute.
#     nogroup   ada owner, the Microsoft 365 claim of the old group (Edit). lockedro: ada. archived: ada and bob but the visit is Truncated (Partly read). comms: the owners claim of its group.
#     proj      ada (Full Control), EEEU Read through the site group Proj Visitors. vanished: Deleted. fresh: not visited yet. Personal sites are not visited.
#   Everyone grants (HasEveryoneGrant): finance (Edit), orphan (Read), everyone (Contribute), proj (Read) = 4. With the search restriction: EveryoneOpenSearch = finance, orphan, everyone (3).
#   Findings added (all default rules): EVERYONE finance 1, everyone 1, orphan 2, proj 2; EVERYONEOPENSEARCH finance, orphan, everyone (priority 1). SEARCHOPEN is off by default.
# Scan ledger: spo-site-owners visited 14 of 16 sites (fresh queued, vanished is a 404 answer, one failed), spo-site-web and spo-site-propertybag as well.
$script:SiteFx = @{ Gb = 1073741824 }
function Fx-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-SiteFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal, [switch]$NoGroups, [switch]$NoGroupOwners, [switch]$Exposure)
    $gb = $script:SiteFx.Gb
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddMinutes(-30).AddDays($days)) }    # counted from the newest load (day2), so ages and dates are whole days before the data date at any time of the UTC day
    function Day([double]$days) { $now.AddMinutes(-30).AddDays($days).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now.AddMinutes(-30); $day1 = $day2.Date.AddDays(-1).AddHours(12)    # noon of the day before the newest load's day (now minus 24 hours is on the same day just after midnight)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{
            'spo-sites'                          = @('graph', 'sweep', 'Spo_Site')
            'graph-users'                        = @('graph', 'sweep', 'Entra_User')
            'graph-groups'                       = @('graph', 'delta', 'Entra_Group', 'Entra_GroupMember')
            'graph-group-owners'                 = @('graph', 'sweep', 'Entra_GroupOwner')
            'graph-report-sharepoint-site-usage' = @('graph', 'sweep', 'Report_SharePointSiteUsageDetail')
            'spo-tenant-sites'                   = @('spo', 'sweep', 'Spo_TenantSite')
            'spo-site-owners'                    = @('spo', 'visit', 'Spo_SiteOwner', 'Spo_SiteOwnerVisit')
            'spo-site-web'                       = @('spo', 'visit', 'Spo_SiteWeb')
            'spo-site-propertybag'               = @('spo', 'visit', 'Spo_SitePropertyBag', 'Spo_SitePropertyBagVisit')
        }
        if ($Exposure) {
            $feeds['spo-site-admin']  = @('spo', 'visit', 'Spo_SiteAdmin', 'Spo_SiteAdminVisit')
            $feeds['spo-site-access'] = @('spo', 'visit', 'Spo_SiteRoleAssignment', 'Spo_SiteGroupMember', 'Spo_SiteAccessVisit')
        }
        $keysSql = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        foreach ($f in $feeds.Keys) {
            if ($Minimal -and $f -ne 'spo-sites') { continue }
            if ($NoGroups -and $f -in 'graph-groups', 'graph-group-owners') { continue }
            if ($NoGroupOwners -and $f -eq 'graph-group-owners') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][1]; Connector = $feeds[$f][0]; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][2..($feeds[$f].Count - 1)]) }
            if ($feeds[$f][1] -eq 'visit') { $reg.KeysSql = $keysSql }
            if ($feeds[$f][1] -eq 'delta') { $reg.Identity = @{ Entra_Group = @('id'); Entra_GroupMember = @('groupId', 'memberId') } }
            Register-MggFeed @reg
        }
        $base = 'https://contoso.sharepoint.com/sites/'

        # ---- the people
        $uid = @{ ada = (Fx-Id 'e0' 1); bob = (Fx-Id 'e0' 2); cy = (Fx-Id 'e0' 3); dan = (Fx-Id 'e0' 4); jo = (Fx-Id 'e0' 5); eve = (Fx-Id 'e0' 6); zed = (Fx-Id 'e0' 7) }
        function User($id, $upn, $name, $dept, $enabled = 1, $type = 'Member') { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = $name; Mail = $upn; UserType = $type; AccountEnabled = $enabled; Department = $dept } }
        $users = @((User $uid.ada 'ada@contoso.com' 'Ada Contoso' 'Finance'), (User $uid.bob 'bob@contoso.com' 'Bob Contoso' 'Sales'), (User $uid.cy 'cy@contoso.com' 'Cy Contoso' 'Sales'),
                   (User $uid.dan 'dan@contoso.com' 'Dan Contoso' 'Sales' 0), (User $uid.jo 'jo_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'Jo Fabrikam' $null 1 'Guest'), (User $uid.zed 'zed@contoso.com' 'Zed Contoso' 'Legal'))
        for ($n = 1; $n -le 25; $n++) { $users += (User (Fx-Id 'e1' $n) ('u{0:D2}@contoso.com' -f $n) ("User {0:D2}" -f $n) 'Sales') }
        # eve is deliberately missing: an owner that no longer exists in the directory

        # ---- the groups
        $gid = @{ hr = (Fx-Id 'b0' 1); finance = (Fx-Id 'b0' 2); comms = (Fx-Id 'b0' 3); nogroup = (Fx-Id 'b0' 9) }
        $groups = @([ordered]@{ id = $gid.hr; displayName = 'HR Team'; visibility = 'Public'; groupTypes = '["Unified"]' }, [ordered]@{ id = $gid.finance; displayName = 'Finance Team'; visibility = 'Private'; groupTypes = '["Unified"]' },
                    [ordered]@{ id = $gid.comms; displayName = 'Comms Team'; visibility = 'Private'; groupTypes = '["Unified"]' })

        # ---- the sites: Spec(name, kind, group, template, createdDays, personal)
        $n = @{ v = 0 }
        function Site($name, $created, $title, $group = $null, $personal = 0, $url = $null) {
            $n.v++
            [ordered]@{ Name = $name; SiteId = (Fx-Id 'a0' $n.v); WebUrl = $(if ($url) { $url } else { $base + $name }); DisplayName = $title; CreatedDateTime = (Rel $created); LastModifiedDateTime = $null; IsPersonalSite = $personal; Group = $group }
        }
        $Sx = [ordered]@{}
        foreach ($x in @((Site 'hr' -700 'HR' $gid.hr), (Site 'finance' -600 'Finance' $gid.finance), (Site 'orphan' -900 'Orphan site'), (Site 'deadown' -800 'Dead owner site'), (Site 'guestown' -500 'Guest owned'),
                         (Site 'everyone' -450 'Everyone site'), (Site 'nogroup' -400 'No group site' $gid.nogroup), (Site 'lockedro' -380 'Read-only site'), (Site 'archived' -1000 'Archived site'),
                         (Site 'vanished' -300 'Vanished site'), (Site 'comms' -350 'Comms'), (Site 'proj' -250 'Project'), (Site 'fresh' -1 'Fresh site'), (Site 'oldsite' -200 'Old site'),
                         (Site 'od-ada' -600 'Ada Contoso' $null 1 'https://contoso-my.sharepoint.com/personal/ada_contoso_com'), (Site 'od-bob' -600 'Bob Contoso' $null 1 'https://contoso-my.sharepoint.com/personal/bob_contoso_com'))) { $Sx[$x.Name] = $x }
        $act = @{ hr = -5; finance = -2; orphan = -400; deadown = -250; guestown = -10; everyone = -20; nogroup = -30; lockedro = -60; archived = -500; vanished = -300; comms = -15; proj = -3; fresh = -1; oldsite = -100; 'od-ada' = -2; 'od-bob' = -300 }
        function SiteList($two) { foreach ($k in $Sx.Keys) { if ($k -eq 'fresh' -and -not $two) { continue }; if ($k -eq 'oldsite' -and $two) { continue }
            $r = $Sx[$k]; $h = [ordered]@{}; foreach ($c in 'SiteId', 'WebUrl', 'DisplayName', 'CreatedDateTime', 'LastModifiedDateTime', 'IsPersonalSite') { $h[$c] = $r[$c] }
            $h.LastModifiedDateTime = Rel $act[$k]; $h } }

        function Land($feed, [hashtable]$tables, $when, [switch]$Baseline) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when -Baseline:$Baseline
            foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }
        # a visit load: every key is queued, the ones in $items are visited (rows + visit row), the ones in $failed fail
        function LandVisit($feed, $keys, $items, $failed, $when) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            $null = Sync-MggVisitItems -Store $s -Feed $feed -Keys ([string[]]@($keys)) -NowUtc $when
            $null = Use-MggTransaction -Store $s -Script {
                foreach ($k in $items.Keys) {
                    $it = $items[$k]
                    foreach ($t in $it.Tables.Keys) { if (@($it.Tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $it.Tables[$t]) -LoadId $id -ItemKey $k -NowUtc $when } }
                    $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $when
                }
                foreach ($k in $failed) { $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Fail -LoadId $id -Error 'The remote server returned an error: (500)' -NowUtc $when }
            }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -ItemsTotal @($keys).Count -ItemsDone @($items.Keys).Count -ItemsFailed @($failed).Count -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }

        # ---- owner rows: Owner(site, role, type, user key or text)
        function P($site, $role, $type, $oid = $null, $name = $null, $upn = $null, $gidv = $null) {
            [ordered]@{ SiteId = $Sx[$site].SiteId; SiteUrl = $Sx[$site].WebUrl; Role = $role; Login = "login|$type|$oid"; PrincipalType = $type; ObjectId = $oid; GroupId = $gidv; SpUserId = 7
                        DisplayName = $name; Email = $upn; Upn = $upn }
        }
        function U($site, $role, $key, $name, $upn, $type = 'user') { P $site $role $type $uid[$key] $name $upn }
        function OwnerSet($two) {
            $o = @{}
            $o['hr'] = @((U 'hr' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'hr' 'OwnersGroup' 'bob' 'Bob Contoso' 'bob@contoso.com'), (U 'hr' 'SiteAdmin' 'ada' 'Ada Contoso' 'ada@contoso.com'))
            $o['finance'] = @((U 'finance' 'OwnersGroup' 'cy' 'Cy Contoso' 'cy@contoso.com'), (U 'finance' 'SiteAdmin' 'cy' 'Cy Contoso' 'cy@contoso.com'))
            $o['orphan'] = @()
            $o['deadown'] = @((U 'deadown' 'OwnersGroup' 'dan' 'Dan Contoso' 'dan@contoso.com'), (U 'deadown' 'OwnersGroup' 'eve' 'Eve Contoso' 'eve@contoso.com'))
            $o['guestown'] = @((U 'guestown' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'guestown' 'OwnersGroup' 'jo' 'Jo Fabrikam' 'jo@fabrikam.com' 'guest'))
            $o['everyone'] = @((P 'everyone' 'SiteAdmin' 'everyone-except-external' $null 'Everyone except external users'))
            $o['nogroup'] = @((U 'nogroup' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'nogroup' 'OwnersGroup' 'bob' 'Bob Contoso' 'bob@contoso.com'))
            $o['lockedro'] = @((U 'lockedro' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'lockedro' 'OwnersGroup' 'cy' 'Cy Contoso' 'cy@contoso.com'))
            $o['archived'] = @((U 'archived' 'OwnersGroup' 'bob' 'Bob Contoso' 'bob@contoso.com'), (U 'archived' 'OwnersGroup' 'cy' 'Cy Contoso' 'cy@contoso.com'))
            $o['comms'] = @((P 'comms' 'SiteAdmin' 'm365group-owners' $gid.comms 'Comms Team owners' $null $gid.comms))
            $o['proj'] = if ($two) { @((U 'proj' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'proj' 'OwnersGroup' 'bob' 'Bob Contoso' 'bob@contoso.com')) }
                         else { @((U 'proj' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'proj' 'OwnersGroup' 'zed' 'Zed Contoso' 'zed@contoso.com')) }
            $o['oldsite'] = @((U 'oldsite' 'OwnersGroup' 'ada' 'Ada Contoso' 'ada@contoso.com'), (U 'oldsite' 'OwnersGroup' 'bob' 'Bob Contoso' 'bob@contoso.com'))
            $o
        }

        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($k -ge 2) -or ($Loads -eq 1)
            Land 'spo-sites' @{ Spo_Site = @(SiteList $two) } $when
            if ($Minimal) { continue }
            Land 'graph-users' @{ Entra_User = $users } $when
            if (-not $NoGroups) {
                $gl = @($groups); if ($k -eq 1 -and $Loads -ge 2) { $gl += [ordered]@{ id = $gid.nogroup; displayName = 'Old Group'; visibility = 'Private'; groupTypes = '["Unified"]' } }
                $gm = @(foreach ($m in 'ada', 'bob', 'cy', 'jo') { [ordered]@{ groupId = $gid.hr; memberId = $uid[$m]; ODataType = '#microsoft.graph.user' } }) + @(foreach ($m in 'cy', 'dan') { [ordered]@{ groupId = $gid.finance; memberId = $uid[$m]; ODataType = '#microsoft.graph.user' } })
                Land 'graph-groups' @{ Entra_Group = $gl; Entra_GroupMember = $gm } $when -Baseline
                if (-not $NoGroupOwners) {
                    $go = @([ordered]@{ GroupId = $gid.hr; OwnerId = $uid.ada }, [ordered]@{ GroupId = $gid.hr; OwnerId = $uid.cy }, [ordered]@{ GroupId = $gid.finance; OwnerId = $uid.cy })
                    Land 'graph-group-owners' @{ Entra_GroupOwner = $go } $when
                }
            }

            # usage report: Ur(site, lastActivityDays, usedGB, quotaGB, template)
            function Ur($site, $usedGb, $quotaGb, $tpl) { $last = $act[$site]; [ordered]@{ Report_Refresh_Date = (Day -2); Site_Id = $Sx[$site].SiteId; Site_URL = ($Sx[$site].WebUrl + '/'); Owner_Display_Name = $null; Owner_Principal_Name = $null; Is_Deleted = 'False'
                Last_Activity_Date = $(if ($null -ne $last) { Day $last } else { '' }); File_Count = '100'; Active_File_Count = '10'; Page_View_Count = '5'; Visited_Page_Count = '2'
                Storage_Used__Byte_ = [string][int64]($usedGb * $gb); Storage_Allocated__Byte_ = [string][int64]($quotaGb * $gb); Root_Web_Template = $tpl } }
            $ur = @((Ur 'hr' 4 25 'Group'), (Ur 'finance' 20 25 'Group'), (Ur 'orphan' 30 100 'Team Site'), (Ur 'deadown' 1 25 'Team Site'), (Ur 'guestown' 2 25 'Team Site'), (Ur 'everyone' 1 25 'Team Site'),
                   (Ur 'nogroup' 1 25 'Group'), (Ur 'lockedro' 24 25 'Team Site'), (Ur 'archived' 3 25 'Team Site'), (Ur 'comms' 1 25 'Communication Site'),
                   (Ur 'proj' $(if ($two) { 8 } else { 2 }) 25 'Team Site'), (Ur 'od-ada' 3 1024 'OneDrive'), (Ur 'od-bob' 2 1024 'OneDrive'))
            if (-not $two) { $ur += (Ur 'oldsite' 1 25 'Team Site') }
            Land 'graph-report-sharepoint-site-usage' @{ Report_SharePointSiteUsageDetail = $ur } $when

            # tenant properties: Tp(site, template, sharing, lock, archive, label)
            function Tp($site, $tpl, $sharing = 'ExternalUserSharingOnly', $lock = 'Unlock', $archive = 'NotArchived', $label = $null) { [ordered]@{ SiteId = $Sx[$site].SiteId; Url = $Sx[$site].WebUrl; GroupId = $Sx[$site].Group; Template = $tpl; LockState = $lock
                SharingCapability = $sharing; SensitivityLabel = $label; ArchiveStatus = $archive; IsTeamsConnected = $(if ($Sx[$site].Group) { 'True' } else { 'False' }); LastContentModifiedDate = (Day $act[$site]) } }
            $tp = @((Tp 'hr' 'GROUP#0' 'ExternalUserSharingOnly' 'Unlock' 'NotArchived' 'General'), (Tp 'finance' 'GROUP#0'), (Tp 'orphan' 'STS#3'), (Tp 'deadown' 'STS#3'), (Tp 'guestown' 'STS#3' 'ExternalUserAndGuestSharing'),
                   (Tp 'everyone' 'STS#3'), (Tp 'nogroup' 'GROUP#0'), (Tp 'lockedro' 'STS#3' 'ExternalUserSharingOnly' 'ReadOnly'), (Tp 'archived' 'STS#3' 'ExternalUserSharingOnly' 'Unlock' 'FullyArchived'),
                   (Tp 'comms' 'SITEPAGEPUBLISHING#0' 'Disabled'), (Tp 'proj' 'STS#3'), (Tp 'od-ada' 'SPSPERS#10'), (Tp 'od-bob' 'SPSPERS#10'))
            Land 'spo-tenant-sites' @{ Spo_TenantSite = $tp } $when

            # the visits: the non-personal sites of this load are the keys; fresh is queued, one site fails the property-bag visit
            $keys = @($Sx.Keys | Where-Object { $Sx[$_].IsPersonalSite -eq 0 -and ($_ -ne 'fresh' -or $two) -and ($_ -ne 'oldsite' -or -not $two) } | ForEach-Object { $Sx[$_].WebUrl })
            $visited = @($Sx.Keys | Where-Object { $Sx[$_].IsPersonalSite -eq 0 -and $_ -ne 'fresh' -and ($_ -ne 'oldsite' -or -not $two) })
            $own = OwnerSet $two
            $oi = [ordered]@{}; $wi = [ordered]@{}; $bi = [ordered]@{}
            foreach ($name in $visited) {
                $r = $Sx[$name]; $url = $r.WebUrl
                if ($name -eq 'vanished') {
                    $oi[$url] = @{ Tables = @{ Spo_SiteOwnerVisit = @([ordered]@{ SiteId = $null; SiteUrl = $url; State = 'Deleted'; GroupId = $null; HasOwnersGroup = $null }) } }
                    $wi[$url] = @{ Tables = @{ Spo_SiteWeb = @([ordered]@{ SiteId = $null; SiteUrl = $url; State = 'Deleted'; GroupId = $null; Title = $null; Language = $null; Created = $null; LastItemModifiedDate = $null }) } }
                    $bi[$url] = @{ Tables = @{ Spo_SitePropertyBagVisit = @([ordered]@{ SiteId = $null; SiteUrl = $url; State = 'Deleted'; GroupId = $null; KeyCount = $null }) } }
                    continue
                }
                $oi[$url] = @{ Tables = @{ Spo_SiteOwner = @($own[$name]); Spo_SiteOwnerVisit = @([ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; State = 'Active'; GroupId = $r.Group; HasOwnersGroup = $true }) } }
                $wi[$url] = @{ Tables = @{ Spo_SiteWeb = @([ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; State = 'Active'; GroupId = $r.Group; Title = $r.DisplayName; Language = 1033; Created = $r.CreatedDateTime
                                                                          LastItemModifiedDate = (Rel $act[$name]) }) } }
                $bag = @()
                if ($name -in 'hr', 'finance') { $bag += [ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; PropertyKey = 'contoso_classification'; PropertyKeyRaw = 'contoso_classification'; PropertyValue = 'Internal' } }
                if ($name -eq 'hr') { $bag += [ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; PropertyKey = 'contoso_retention'; PropertyKeyRaw = 'contoso_retention'; PropertyValue = '7 years' } }
                $bag += [ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; PropertyKey = 'vti_associatevisitorgroup'; PropertyKeyRaw = 'vti_associatevisitorgroup'; PropertyValue = '4' }
                $bi[$url] = @{ Tables = @{ Spo_SitePropertyBag = $bag; Spo_SitePropertyBagVisit = @([ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; State = 'Active'; GroupId = $r.Group; KeyCount = $bag.Count }) } }
            }
            $failedUrl = $Sx['archived'].WebUrl
            if ($bi.Contains($failedUrl)) { $bi.Remove($failedUrl) }
            LandVisit 'spo-site-owners' $keys $oi @() $when
            LandVisit 'spo-site-web' $keys $wi @() $when
            LandVisit 'spo-site-propertybag' $keys $bi @($failedUrl) $when
            if ($Exposure) {
                # ---- spo-site-admin: Ad(site, restrict (1, 0 or $null = property missing), sharing as returned, label)
                $ai = [ordered]@{}
                function Ad($name, $restrict, $sharing, $tpl, $label = $null, $lock = 'Unlock') {
                    $r = $Sx[$name]; $url = $r.WebUrl
                    $row = [ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; GroupId = $r.Group; Url = $url; Title = $r.DisplayName; Template = $tpl; Status = 'Active'; RestrictContentOrgWideSearch = $restrict
                        SharingCapability = $sharing; LockState = $lock; SensitivityLabel = $label; RestrictedAccessControl = 0; RestrictedAccessControlGroups = '[]'; DenyAddAndCustomizePages = 2; ConditionalAccessPolicy = 0
                        BlockDownloadPolicy = 0; ArchiveStatus = 'NotArchived'; IsTeamsConnected = $(if ($r.Group) { 1 } else { 0 }); LastContentModifiedDate = (Day $act[$name]); AnswerJson = '{}' }
                    $ai[$url] = @{ Tables = @{ Spo_SiteAdmin = @($row); Spo_SiteAdminVisit = @([ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; State = 'Active'; HttpStatus = 200; GroupId = $r.Group; PropertyCount = 20; Detail = $null }) } }
                }
                function AdState($name, $state, $status) {
                    $r = $Sx[$name]; $url = $r.WebUrl
                    $ai[$url] = @{ Tables = @{ Spo_SiteAdminVisit = @([ordered]@{ SiteId = $(if ($state -eq 'Deleted') { $null } else { $r.SiteId }); SiteUrl = $url; State = $state; HttpStatus = $status; GroupId = $null; PropertyCount = $null; Detail = $(if ($state -eq 'Denied') { 'Access denied' } else { $null }) }) } }
                }
                Ad 'hr' 1 1 'GROUP#0' 'General'; Ad 'finance' 0 'ExternalUserSharingOnly' 'GROUP#0'; Ad 'orphan' 0 'ExternalUserSharingOnly' 'STS#3'; Ad 'deadown' 0 'ExternalUserSharingOnly' 'STS#3'
                Ad 'guestown' $null 'ExternalUserAndGuestSharing' 'STS#3'; Ad 'everyone' 0 'ExternalUserSharingOnly' 'STS#3'; Ad 'nogroup' 1 'ExternalUserSharingOnly' 'GROUP#0'
                Ad 'comms' 0 0 'SITEPAGEPUBLISHING#0' 'label-confidential'; Ad 'proj' 1 'ExternalUserSharingOnly' 'STS#3'
                AdState 'lockedro' 'Denied' 403; AdState 'archived' 'NotFound' 404; AdState 'vanished' 'Deleted' 404
                LandVisit 'spo-site-admin' $keys $ai @() $when

                # ---- spo-site-access
                $everyoneLogin = 'c:0(.s|true'; $eeeuLogin = 'c:0-.f|rolemanager|spo-grid-all-users/' + (Fx-Id 'd0' 1)
                function Lg($key) { 'i:0#.f|membership|' + $key }
                $guestLogin = 'i:0#.f|membership|jo_fabrikam.com#ext#@contoso.onmicrosoft.com'
                function RoleD($id, $name, $kind, $low) { @{ Id = $id; Name = $name; RoleTypeKind = $kind; BasePermissionsLow = $low } }
                $fcR = RoleD 1073741829 'Full Control' 5 '4294967295'; $edR = RoleD 1073741830 'Edit' 6 '2147483647'; $coR = RoleD 1073741827 'Contribute' 3 '1011028719'; $rdR = RoleD 1073741826 'Read' 2 '138612833'; $liR = RoleD 1073741825 'Limited Access' 1 '134287360'
                $acc = [ordered]@{}
                function Rar($site, $prid, $ptype, $login, $title, $role, $email = $null) {
                    [ordered]@{ SiteId = $Sx[$site].SiteId; SiteUrl = $Sx[$site].WebUrl; PrincipalId = $prid; PrincipalType = $ptype; LoginName = $login; Title = $title; Email = $email
                                RoleId = $role.Id; RoleName = $role.Name; RoleTypeKind = $role.RoleTypeKind; BasePermissionsLow = $role.BasePermissionsLow }
                }
                function Gmr($site, $grp, $gtitle, $mid, $login, $title, $ptype = 1, $email = $null) {
                    [ordered]@{ SiteId = $Sx[$site].SiteId; SiteUrl = $Sx[$site].WebUrl; GroupId = $grp; GroupTitle = $gtitle; MemberId = $mid; LoginName = $login; PrincipalType = $ptype; Title = $title; Email = $email }
                }
                function Acc($site, $ra, $gm, $truncated = 0) {
                    $r = $Sx[$site]; $url = $r.WebUrl
                    $acc[$url] = @{ Tables = @{ Spo_SiteRoleAssignment = @($ra); Spo_SiteGroupMember = @($gm)
                        Spo_SiteAccessVisit = @([ordered]@{ SiteId = $r.SiteId; SiteUrl = $url; State = 'Active'; GroupId = $r.Group; Assignments = @($ra).Count; RoleRows = @($ra).Count; SiteGroups = 3; GroupsNotRead = 0; MemberRows = @($gm).Count
                                                           Truncated = $truncated; TruncatedReason = $(if ($truncated) { 'maxRowsPerSite 20000' } else { $null }) }) } }
                }
                function Std($site, $title) { @((Rar $site 3 8 "$title Owners" "$title Owners" $fcR), (Rar $site 4 8 "$title Members" "$title Members" $edR), (Rar $site 5 8 "$title Visitors" "$title Visitors" $rdR)) }
                $m365 = { param($g) "c:0o.c|federateddirectoryclaimprovider|$g" }
                Acc 'hr' (Std 'hr' 'HR') @((Gmr 'hr' 3 'HR Owners' 11 (Lg 'ada@contoso.com') 'Ada Contoso' 1 'ada@contoso.com'), (Gmr 'hr' 3 'HR Owners' 12 (Lg 'bob@contoso.com') 'Bob Contoso' 1 'bob@contoso.com'),
                                           (Gmr 'hr' 4 'HR Members' 13 (& $m365 $gid.hr) 'HR Team' 4))
                Acc 'finance' (Std 'finance' 'Finance') @((Gmr 'finance' 3 'Finance Owners' 11 (Lg 'cy@contoso.com') 'Cy Contoso' 1 'cy@contoso.com'), (Gmr 'finance' 4 'Finance Members' 12 $eeeuLogin 'Everyone except external users' 4),
                                                          (Gmr 'finance' 4 'Finance Members' 13 $guestLogin 'Jo Fabrikam' 1 'jo@fabrikam.com'))
                Acc 'orphan' @((Rar 'orphan' 3 8 'Orphan Owners' 'Orphan Owners' $fcR), (Rar 'orphan' 21 4 $everyoneLogin 'Everyone' $rdR)) @()
                Acc 'deadown' (@((Rar 'deadown' 3 8 'DeadOwn Owners' 'DeadOwn Owners' $fcR))) @((Gmr 'deadown' 3 'DeadOwn Owners' 11 (Lg 'dan@contoso.com') 'Dan Contoso' 1 'dan@contoso.com'), (Gmr 'deadown' 3 'DeadOwn Owners' 12 (Lg 'eve@contoso.com') 'Eve Contoso' 1 'eve@contoso.com'))
                Acc 'guestown' @((Rar 'guestown' 20 1 (Lg 'ada@contoso.com') 'Ada Contoso' $edR 'ada@contoso.com'), (Rar 'guestown' 22 1 $guestLogin 'Jo Fabrikam' $edR 'jo@fabrikam.com'), (Rar 'guestown' 21 4 $everyoneLogin 'Everyone' $liR)) @()
                Acc 'everyone' @((Rar 'everyone' 21 4 $everyoneLogin 'Everyone' $rdR), (Rar 'everyone' 4 8 'Everyone Members' 'Everyone Members' $coR)) @((Gmr 'everyone' 4 'Everyone Members' 12 $eeeuLogin 'Everyone except external users' 4), (Gmr 'everyone' 4 'Everyone Members' 13 'c:0-.f|rolemanager|odd-claim' 'Odd claim' 4))
                Acc 'nogroup' @((Rar 'nogroup' 20 1 (Lg 'ada@contoso.com') 'Ada Contoso' $fcR 'ada@contoso.com'), (Rar 'nogroup' 23 4 (& $m365 $gid.nogroup) 'Old Group' $edR)) @()
                Acc 'lockedro' @((Rar 'lockedro' 20 1 (Lg 'ada@contoso.com') 'Ada Contoso' $fcR 'ada@contoso.com')) @()
                Acc 'archived' @((Rar 'archived' 20 1 (Lg 'ada@contoso.com') 'Ada Contoso' $fcR 'ada@contoso.com'), (Rar 'archived' 24 1 (Lg 'bob@contoso.com') 'Bob Contoso' $edR 'bob@contoso.com')) @() 1
                Acc 'comms' @((Rar 'comms' 23 4 ((& $m365 $gid.comms) + '_o') 'Comms Team owners' $fcR), (Rar 'comms' 25 4 (& $m365 $gid.comms) 'Comms Team' $edR)) @()
                Acc 'proj' @((Rar 'proj' 20 1 (Lg 'ada@contoso.com') 'Ada Contoso' $fcR 'ada@contoso.com'), (Rar 'proj' 5 8 'Proj Visitors' 'Proj Visitors' $rdR)) @((Gmr 'proj' 5 'Proj Visitors' 12 $eeeuLogin 'Everyone except external users' 4))
                $acc[$Sx['vanished'].WebUrl] = @{ Tables = @{ Spo_SiteAccessVisit = @([ordered]@{ SiteId = $null; SiteUrl = $Sx['vanished'].WebUrl; State = 'Deleted'; GroupId = $null; Assignments = 0; RoleRows = 0; SiteGroups = 0; GroupsNotRead = 0; MemberRows = 0; Truncated = 0; TruncatedReason = $null }) } }
                LandVisit 'spo-site-access' $keys $acc @() $when
            }
        }
        foreach ($f in $feeds.Keys) { if (-not (($Minimal -and $f -ne 'spo-sites') -or ($NoGroups -and $f -in 'graph-groups', 'graph-group-owners') -or ($NoGroupOwners -and $f -eq 'graph-group-owners'))) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
