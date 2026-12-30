# GroupFixture.ps1 - dot-sourced by Test-GroupReport.ps1 and Test-GroupDashboards.ps1: builds a small store of invented contoso data in the landing
# tables of the group collectors, so the views of reports\groups can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'GroupFixture.ps1')
#   New-GroupFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = one full (baseline) load of graph-groups holding the data as it is today; 2 = a baseline of "yesterday" plus a delta load "today" (the newest).
# Dates are relative to the moment the fixture is built. -Minimal lands only graph-groups (the one feed a first page needs); every other landing table is
# then an empty placeholder. graph-users and graph-group-owners land one load each (today).
# Expected by hand (after the newest load):
#   people     ada (Finance), bob (Sales), cy (Sales), dan (Sales, disabled), jo (guest, jo@fabrikam.com), pat (guest, pat@litware.com, pending)
#   groups     19 (a 20th, "Retired Group", exists in yesterday's load only):
#     g01 Sales Team       M365 Private, owners ada+bob, members ada bob dan jo pat (jo and pat guests)       -> GuestsInside
#     g02 All Staff        M365 Public, owner ada, members ada bob jo                                          -> SingleOwner, GuestsInside, PublicWithGuests
#     g03 Finance Admins   Security, owner dan (disabled), member ada                                          -> SingleOwner, OwnersDisabled
#     g04 Old Project      M365 Private, 200 days old, no owner, no member                                     -> Empty, Ownerless (Abandoned)
#     g05 Empty But Owned  Security, owner ada, no member                                                      -> Empty, SingleOwner
#     g06 New Empty        Security, 3 days old, no owner, no member                                           -> Empty, Ownerless, IsNew
#     g07 Ownerless Big    Security, no owner, members ada bob cy                                              -> Ownerless
#     g08 Hidden Club      M365 HiddenMembership, owners ada+bob, member bob                                   -> Hidden
#     g09 > g10 > g11 > g12 > g13 (Security, owners ada+bob, g13 holds cy): g09 nests four levels deep         -> DeepNesting on g09
#     g14 <> g15           Security, owners ada+bob, contain each other (g15 also holds cy)                    -> Circular on both
#     g16 Synced Distro    Distribution, synced from a local directory, owners read and none, member ada       -> nothing (a synced group is not ownerless)
#     g17 Dynamic Eng      M365 Public dynamic, members ada and a user the directory does not hold, owners NOT read -> Unresolved, OwnerState Not read yet
#     g18 Mail Security    Mail-enabled security, owners ada+bob, members ada, a device, a service principal    -> nothing
#     g19 Fresh Group      M365 Private, 1 day old (new in today's load), owner bob, member bob                -> SingleOwner, IsNew
#   flags      Empty 3, Ownerless 3, SingleOwner 4, OwnersDisabled 1, GuestsInside 2, Unresolved 1, Hidden 1, DeepNesting 1, Circular 2, Abandoned 1, PublicWithGuests 1, New 2
#   direct memberships 28; nesting links 6; guest memberships 3 (jo twice, pat once), guests 2; owners: ada 12 groups, bob 11, dan 1
#   actions    15: high 1 (GUESTPUBLIC g02); medium 7 (OWNERSDISABLED g03, NOOWNER g06 g07, ABANDONED g04, UNRESOLVED g17, CIRCULAR g14 g15);
#              low 7 (EMPTY g05, ONEOWNER g02 g05 g19, GUESTS g01, HIDDEN g08, DEEPNEST g09)
#   changes    today's delta load vs the baseline: members Gained: dan in g01, bob in g19; Lost: cy in g01; groups Created: g19; Deleted: g20 (and a change of g02's
#              description that is not a change of membership): 5 rows
function Fx-Gid([int]$N) { 'a0000000-0000-0000-0000-{0:D12}' -f $N }
function Fx-Uid([int]$N) { 'e0000000-0000-0000-0000-{0:D12}' -f $N }

function New-GroupFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal)
    $root = Split-Path -Parent $PSScriptRoot
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddDays($days)) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now; $day1 = $now.AddDays(-1)
    Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{}
        foreach ($n in 'graph-groups', 'graph-group-owners', 'graph-users') {
            if ($Minimal -and $n -ne 'graph-groups') { continue }
            $c = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph'
            $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; Description = $c.Description; Indexes = @($c.Indexes) }
            if ($c.Keys) { $reg.KeysSql = $c.Keys }
            if ($c.Identity) { $reg.Identity = $c.Identity }
            Register-MggFeed @reg
            $feeds[$n] = $c
        }

        # ---- the people
        $uid = @{ ada = (Fx-Uid 1); bob = (Fx-Uid 2); cy = (Fx-Uid 3); dan = (Fx-Uid 4); jo = (Fx-Uid 5); pat = (Fx-Uid 6) }
        $ghost = Fx-Uid 99                                                                     # a user id that is in a group and not in the directory
        function User($id, $upn, $name, $dept, $enabled = 1, $type = 'Member', $mail = $null, $state = $null) {
            $row = [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = $name; Mail = $(if ($mail) { $mail } else { $upn }); UserType = $type; AccountEnabled = $enabled
                        Department = $dept; CompanyName = 'Contoso'; JobTitle = $null; ExternalUserState = $state }
            foreach ($c in @('JobTitle', 'OfficeLocation', 'City', 'Country', 'UsageLocation', 'EmployeeType', 'ManagerId', 'ManagerUserPrincipalName', 'ManagerDisplayName', 'ManagerMail', 'EmployeeId', 'MailNickname', 'OnPremisesSamAccountName') + @(1..15 | ForEach-Object { "ExtensionAttribute$_" })) { if (-not $row.Contains($c)) { $row[$c] = $null } }   # the columns graph-users lands that the entity dimension may read
            $row
        }
        $users = @((User $uid.ada 'ada@contoso.com' 'Ada Contoso' 'Finance'), (User $uid.bob 'bob@contoso.com' 'Bob Contoso' 'Sales'), (User $uid.cy 'cy@contoso.com' 'Cy Contoso' 'Sales'),
                   (User $uid.dan 'dan@contoso.com' 'Dan Contoso' 'Sales' 0),
                   (User $uid.jo 'jo_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'Jo Fabrikam' $null 1 'Guest' 'jo@fabrikam.com' 'Accepted'),
                   (User $uid.pat 'pat_litware.com#EXT#@contoso.onmicrosoft.com' 'Pat Litware' $null 1 'Guest' 'pat@litware.com' 'PendingAcceptance'))

        # ---- the groups
        $T = @{ user = '#microsoft.graph.user'; group = '#microsoft.graph.group'; device = '#microsoft.graph.device'; sp = '#microsoft.graph.servicePrincipal' }
        function Grp($n, $name, $kind, $created, $vis = $null, $synced = $false, $rule = $null) {
            $uni = ($kind -eq 'm365'); $mail = ($kind -in 'm365', 'dist', 'mailsec'); $sec = ($kind -in 'sec', 'mailsec')
            $types = @(); if ($uni) { $types += 'Unified' }; if ($rule) { $types += 'DynamicMembership' }
            [ordered]@{ id = (Fx-Gid $n); displayName = $name; mail = $(if ($mail) { ($name -replace '\s', '').ToLowerInvariant() + '@contoso.com' } else { $null }); mailNickname = ($name -replace '\s', '')
                        mailEnabled = $mail; securityEnabled = $sec; groupTypes = (ConvertTo-Json -InputObject @($types) -Compress); visibility = $vis; createdDateTime = $created
                        onPremisesSyncEnabled = $(if ($synced) { $true } else { $null }); membershipRule = $rule; description = $null; ODataType = $T.group }
        }
        function Mem($g, $type, $id) { [ordered]@{ groupId = (Fx-Gid $g); memberId = $id; ODataType = $T[$type] } }
        function GroupList([bool]$today) {
            $l = @((Grp 1 'Sales Team' 'm365' (Rel -400) 'Private'), (Grp 2 'All Staff' 'm365' (Rel -300) 'Public'), (Grp 3 'Finance Admins' 'sec' (Rel -200)), (Grp 4 'Old Project' 'm365' (Rel -200) 'Private'),
                   (Grp 5 'Empty But Owned' 'sec' (Rel -100)), (Grp 6 'New Empty' 'sec' (Rel -3)), (Grp 7 'Ownerless Big' 'sec' (Rel -150)), (Grp 8 'Hidden Club' 'm365' (Rel -120) 'HiddenMembership'),
                   (Grp 9 'Nest Top' 'sec' (Rel -90)), (Grp 10 'Nest L2' 'sec' (Rel -90)), (Grp 11 'Nest L3' 'sec' (Rel -90)), (Grp 12 'Nest L4' 'sec' (Rel -90)), (Grp 13 'Nest L5' 'sec' (Rel -90)),
                   (Grp 14 'Loop A' 'sec' (Rel -80)), (Grp 15 'Loop B' 'sec' (Rel -80)), (Grp 16 'Synced Distro' 'dist' (Rel -500) $null $true), (Grp 17 'Dynamic Eng' 'm365' (Rel -60) 'Public' $false 'user.department -eq "Engineering"'),
                   (Grp 18 'Mail Security' 'mailsec' (Rel -70)))
            if ($today) { $l += (Grp 19 'Fresh Group' 'm365' (Rel -1) 'Private') } else { $l += (Grp 20 'Retired Group' 'sec' (Rel -250)) }
            $l
        }
        function MemberList([bool]$today) {
            $l = @((Mem 1 'user' $uid.ada), (Mem 1 'user' $uid.bob), (Mem 1 'user' $uid.jo), (Mem 1 'user' $uid.pat),
                   (Mem 2 'user' $uid.ada), (Mem 2 'user' $uid.bob), (Mem 2 'user' $uid.jo), (Mem 3 'user' $uid.ada),
                   (Mem 7 'user' $uid.ada), (Mem 7 'user' $uid.bob), (Mem 7 'user' $uid.cy), (Mem 8 'user' $uid.bob),
                   (Mem 9 'group' (Fx-Gid 10)), (Mem 10 'group' (Fx-Gid 11)), (Mem 11 'group' (Fx-Gid 12)), (Mem 12 'group' (Fx-Gid 13)), (Mem 13 'user' $uid.cy),
                   (Mem 14 'group' (Fx-Gid 15)), (Mem 15 'group' (Fx-Gid 14)), (Mem 15 'user' $uid.cy), (Mem 16 'user' $uid.ada),
                   (Mem 17 'user' $uid.ada), (Mem 17 'user' $ghost), (Mem 18 'user' $uid.ada), (Mem 18 'device' (Fx-Uid 70)), (Mem 18 'sp' (Fx-Uid 71)))
            if ($today) { $l += (Mem 1 'user' $uid.dan); $l += (Mem 19 'user' $uid.bob) } else { $l += (Mem 1 'user' $uid.cy); $l += (Mem 20 'user' $uid.ada) }
            $l
        }

        function Land($feed, [hashtable]$tables, $when, [switch]$Baseline) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when -Baseline:$Baseline
            foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }

        if ($Loads -ge 2) {
            Land 'graph-groups' @{ Entra_Group = (GroupList $false); Entra_GroupMember = (MemberList $false) } $day1 -Baseline
            $delta = @{
                Entra_Group       = @((Grp 19 'Fresh Group' 'm365' (Rel -1) 'Private'), ([ordered]@{ id = (Fx-Gid 2); description = 'Everybody' }), ([ordered]@{ id = (Fx-Gid 20); _Removed = 1 }))
                Entra_GroupMember = @((Mem 1 'user' $uid.dan), ([ordered]@{ groupId = (Fx-Gid 1); memberId = $uid.cy; ODataType = $T.user; _Removed = 1 }), (Mem 19 'user' $uid.bob), ([ordered]@{ groupId = (Fx-Gid 20); _Removed = 1 })) }
            Land 'graph-groups' $delta $day2
        }
        else { Land 'graph-groups' @{ Entra_Group = (GroupList $true); Entra_GroupMember = (MemberList $true) } $day2 -Baseline }
        if (-not $Minimal) {
            Land 'graph-users' @{ Entra_User = $users } $day2
            # owners: a visit over the groups of today; graph-group-owners has not read g17
            function Own($g, $id, $upn, $name, $enabled = $true) { [ordered]@{ GroupId = (Fx-Gid $g); OwnerId = $id; OwnerType = 'user'; DisplayName = $name; UserPrincipalName = $upn; AccountEnabled = $enabled } }
            $ob = @{}
            foreach ($g in 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 19) { $ob[$g] = @() }
            foreach ($g in 1, 8, 9, 10, 11, 12, 13, 14, 15, 18) { $ob[$g] = @((Own $g $uid.ada 'ada@contoso.com' 'Ada Contoso'), (Own $g $uid.bob 'bob@contoso.com' 'Bob Contoso')) }
            $ob[2] = @((Own 2 $uid.ada 'ada@contoso.com' 'Ada Contoso')); $ob[5] = @((Own 5 $uid.ada 'ada@contoso.com' 'Ada Contoso'))
            $ob[3] = @((Own 3 $uid.dan 'dan@contoso.com' 'Dan Contoso' $false)); $ob[19] = @((Own 19 $uid.bob 'bob@contoso.com' 'Bob Contoso'))
            $id = Start-MggLoad -Store $s -Feed 'graph-group-owners' -NowUtc $day2
            $keys = @($ob.Keys | ForEach-Object { Fx-Gid $_ })
            $null = Sync-MggVisitItems -Store $s -Feed 'graph-group-owners' -Keys ([string[]]$keys) -NowUtc $day2
            $null = Use-MggTransaction -Store $s -Script {
                foreach ($g in $ob.Keys) {
                    $k = Fx-Gid $g
                    if (@($ob[$g]).Count -gt 0) { $null = Write-MggRows -Store $s -Table 'Entra_GroupOwner' -Rows (Rows $ob[$g]) -LoadId $id -ItemKey $k -NowUtc $day2 }
                    $null = Write-MggRows -Store $s -Table 'Entra_GroupOwnerVisit' -Rows (Rows @([ordered]@{ GroupId = $k; State = 'Active'; OwnerCount = @($ob[$g]).Count })) -LoadId $id -ItemKey $k -NowUtc $day2
                    $null = Set-MggVisitItem -Store $s -Feed 'graph-group-owners' -ItemKey $k -Outcome Done -LoadId $id -NowUtc $day2
                }
            }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $day2.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed 'graph-group-owners'
            # the evidence feeds of Group_UsedFor (a licence, a site, a team, a role on a group) have each run once and found nothing: a feed that has not run would make the page say "not loaded yet"
            foreach ($ef in @(@('graph-licensing-groups', @('Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember')), @('spo-site-web', @('Spo_SiteWeb')), @('graph-teams', @('Teams_Team')),
                              @('graph-directory-role-assignments', @('Entra_DirectoryRoleAssignment', 'Entra_DirectoryRoleDefinition')))) {
                Register-MggFeed -Store $s -Name $ef[0] -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables ([string[]]$ef[1]) -Description 'evidence of use: the fixture finds nothing'
                $lid = Start-MggLoad -Store $s -Feed $ef[0] -NowUtc $day2
                Complete-MggLoad -Store $s -LoadId $lid -Status Complete -NowUtc $day2.AddMinutes(1)
            }
        }
        foreach ($f in $feeds.Keys) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze }
    }
    finally { Close-MggStore -Store $s }
}
