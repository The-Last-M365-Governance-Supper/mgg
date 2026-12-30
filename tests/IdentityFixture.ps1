# IdentityFixture.ps1 - dot-sourced by Test-IdentityReport.ps1 and Test-IdentityDashboards.ps1: builds a small store of invented contoso data in the landing
# tables of the directory collectors, so the views of reports\identity can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'IdentityFixture.ps1')
#   New-IdentityFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = "yesterday", 2 = "today" (the newest). Dates are relative to the moment the fixture is built. -Minimal lands only graph-users (the one feed a first page
# needs); every other landing table is then an empty placeholder.
# The authentication-method rows carry values that must never reach a view (phone numbers, a recovery address, a device name, the whole method object):
# $script:IdFx.Secrets lists text that must not appear in any value any Identity_ view returns.
#
# Expected by hand (load 2 unless said otherwise). Members (tier = strongest method that counts; password, e-mail and temporary access pass do not count):
#   ada   Finance  enabled  security key + authenticator            tier 1 Phishing-resistant, Global Administrator (directly), licensed, signed in 2 days ago
#   bob   Sales    enabled  authenticator + phone (load 1: phone)   tier 2 (Upgrade since load 1), a phone beside a strong method, signed in 5 days ago
#   cy    Sales    enabled  phone only                              tier 3, User Administrator (directly): privileged below the top tier (priority 1)
#   dan   Sales    enabled  password only (load 1: phone)           tier 4 None (Downgrade), licensed, signed in 10 days ago: unexplained, on the worklist
#   eve   HR       enabled  password only                           tier 4 None, licensed, covered by an exemption that is still valid (explained)
#   kiosk-1 HR     enabled  password and a recovery address only    tier 4 None, no licence, signed in 3 days ago, the exemption has ended (shows again)
#   gus   HR       enabled  password only                           tier 4 None, no licence, last sign-in 200 days ago: routine, off the worklist
#   hal   Finance  enabled  read answers NotFound                   Not read, licensed (a paid licence), last sign-in 120 days ago, created 500 days ago: inactive and licensed
#   ivy   Sales    enabled  password only, only a free licence      tier 4 None, licensed (free), never signed in, created 400 days ago: on the worklist, inactive, not INACTIVE-LICENSED
#   jon   IT       enabled  Windows Hello + authenticator           tier 1, member of the group Helpdesk Admins that holds Security Administrator (through the group)
#   kim   IT       DISABLED not read                                holds Global Reader (not privileged), disabled
#   lee   Finance  enabled  temporary access pass + password        tier 4 None, licensed, signed in yesterday: unexplained, on the worklist
#   mia   IT       enabled  hardware one-time-passcode token         tier 2 by default (tier 3 when the setup table says so)
#   new1  IT       enabled  (load 2 only; not read)                 Added since load 1; gone1 (load 1 only) Removed
#   Worklist: dan, eve (explained), kiosk-1 (exemption ended), ivy, lee = 5 (4 unexplained). Routine: gus. Inactive licensed (90 days): hal. Enabled members: 13 in load 2.
# Guests (all Guest): jo (fabrikam.com, accepted, signed in 5 days ago), pat (litware.com, pending since 100 days, never signed in), sam (gmail.com, accepted, never signed in,
#   created 300 days ago), ola (fabrikam.com, accepted, last sign-in 200 days ago), nia (domain northwind.net taken from the user principal name because there is no address, disabled);
#   newg (load 2 only: Added), goneg (load 1 only: Removed).
# Licences: ENTERPRISEPREMIUM (paid) and FLOW_FREE (free). Roles: Global Administrator and User Administrator and Security Administrator (privileged), Global Reader (flag false).
$script:IdFx = @{ Secrets = @('555-0142', '+1 425 555', 'recovery-ada', 'recovery-jo', 'Pixel-Phone', 'Ada-Laptop-Key', 'phoneNumber', 'emailAddress', '"detail"', 'deviceName') }
function Fx-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-IdentityFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal)
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddMinutes(-30).AddDays($days)) }    # counted from the newest load (day2), so ages and dates are whole days before the data date at any time of the UTC day
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now.AddMinutes(-30); $day1 = $day2.Date.AddDays(-1).AddHours(12)    # noon of the day before the newest load's day (now minus 24 hours is on the same day just after midnight)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{
            'graph-users'                     = @('graph', 'sweep', 'Entra_User')
            'graph-user-signin-activity'      = @('graph', 'sweep', 'Entra_UserSignInActivity')
            'graph-report-active-users'       = @('graph', 'sweep', 'Report_ActiveUserDetail')           # service activity: the ONLY input of activity (a sign-in date decides nothing)
            'graph-report-mailbox-usage'      = @('graph', 'sweep', 'Report_MailboxUsageDetail')         # the two other usage reports: NOUSE-LICENSED judges on all three (round 16); the fixture lists nobody of the fixture in them
            'graph-report-teams-user-activity' = @('graph', 'sweep', 'Report_TeamsUserActivityDetail')
            'graph-directory-role-assignments' = @('graph', 'sweep', 'Entra_DirectoryRoleAssignment', 'Entra_DirectoryRoleDefinition')
            'graph-user-licenses'             = @('graph', 'sweep', 'Entra_UserLicense')
            'graph-licenses'                  = @('graph', 'sweep', 'Entra_License')
            'graph-groups'                    = @('graph', 'sweep', 'Entra_Group', 'Entra_GroupMember')      # a delta feed in real life; the views read only its _Current rows
            'graph-user-auth-methods'         = @('graph', 'visit', 'Entra_UserAuthMethod', 'Entra_UserAuthMethodVisit')
        }
        foreach ($f in $feeds.Keys) {
            if ($Minimal -and $f -ne 'graph-users') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][1]; Connector = $feeds[$f][0]; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][2..($feeds[$f].Count - 1)]) }
            if ($f -eq 'graph-user-auth-methods') { $reg.KeysSql = "SELECT Id AS ItemKey FROM Entra_User_Current WHERE UserType = 'Member' AND AccountEnabled = 1" }
            Register-MggFeed @reg
        }

        # ---- the people
        $n = 0; $id = @{}
        foreach ($k in 'ada', 'bob', 'cy', 'dan', 'eve', 'kiosk1', 'gus', 'hal', 'ivy', 'jon', 'kim', 'lee', 'mia', 'new1', 'gone1', 'jo', 'pat', 'sam', 'ola', 'nia', 'newg', 'goneg') { $n++; $id[$k] = (Fx-Id 'a0' $n) }
        $upn = @{ ada = 'ada@contoso.com'; bob = 'bob@contoso.com'; cy = 'cy@contoso.com'; dan = 'dan@contoso.com'; eve = 'eve@contoso.com'; kiosk1 = 'kiosk-1@contoso.com'; gus = 'gus@contoso.com'; hal = 'hal@contoso.com'; ivy = 'ivy@contoso.com'; jon = 'jon@contoso.com'; kim = 'kim@contoso.com'; lee = 'lee@contoso.com'; mia = 'mia@contoso.com'; new1 = 'new1@contoso.com'; gone1 = 'gone1@contoso.com'
                jo = 'jo_fabrikam.com#EXT#@contoso.onmicrosoft.com'; pat = 'pat_litware.com#EXT#@contoso.onmicrosoft.com'; sam = 'sam_gmail.com#EXT#@contoso.onmicrosoft.com'; ola = 'ola_fabrikam.com#EXT#@contoso.onmicrosoft.com'; nia = 'nia_northwind.net#EXT#@contoso.onmicrosoft.com' }
        function User($key, $upn, $name, $dept, $enabled = 1, $type = 'Member', $mail = $null, $created = -500, $state = $null, $stateChanged = $null) {
            $row = [ordered]@{ Id = $id[$key]; UserPrincipalName = $upn; DisplayName = $name; Mail = $mail; UserType = $type; AccountEnabled = $enabled; Department = $dept; CompanyName = 'Contoso'
                CreatedDateTime = (Rel $created); ExternalUserState = $state; ExternalUserStateChangeDateTime = $(if ($stateChanged) { Rel $stateChanged } else { $null }) }
            foreach ($c in @('JobTitle', 'OfficeLocation', 'City', 'Country', 'UsageLocation', 'EmployeeType', 'ManagerId', 'ManagerUserPrincipalName', 'ManagerDisplayName', 'ManagerMail', 'EmployeeId', 'MailNickname', 'OnPremisesSamAccountName') + @(1..15 | ForEach-Object { "ExtensionAttribute$_" })) { if (-not $row.Contains($c)) { $row[$c] = $null } }   # the columns graph-users lands that the entity dimension may read
            $row
        }
        function GUser($key, $upn, $name, $mail, $created, $state, $stateChanged, $enabled = 1) { User $key $upn $name $null $enabled 'Guest' $mail $created $state $stateChanged }
        function UserList($two) {
            $l = @((User 'ada' 'ada@contoso.com' 'Ada Contoso' 'Finance' 1 'Member' 'ada@contoso.com'), (User 'bob' 'bob@contoso.com' 'Bob Contoso' 'Sales'), (User 'cy' 'cy@contoso.com' 'Cy Contoso' 'Sales'),
                   (User 'dan' 'dan@contoso.com' 'Dan Contoso' 'Sales'), (User 'eve' 'eve@contoso.com' 'Eve Contoso' 'HR'), (User 'kiosk1' 'kiosk-1@contoso.com' 'Kiosk One' 'HR'),
                   (User 'gus' 'gus@contoso.com' 'Gus Contoso' 'HR'), (User 'hal' 'hal@contoso.com' 'Hal Contoso' 'Finance'), (User 'ivy' 'ivy@contoso.com' 'Ivy Contoso' 'Sales' 1 'Member' $null -400),
                   (User 'jon' 'jon@contoso.com' 'Jon Contoso' 'IT'), (User 'kim' 'kim@contoso.com' 'Kim Contoso' 'IT' 0), (User 'lee' 'lee@contoso.com' 'Lee Contoso' 'Finance'), (User 'mia' 'mia@contoso.com' 'Mia Contoso' 'IT'),
                   (GUser 'jo' 'jo_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'Jo Fabrikam' 'jo@fabrikam.com' -200 'Accepted' -190),
                   (GUser 'pat' 'pat_litware.com#EXT#@contoso.onmicrosoft.com' 'Pat Litware' 'pat@litware.com' -100 'PendingAcceptance' -100),
                   (GUser 'sam' 'sam_gmail.com#EXT#@contoso.onmicrosoft.com' 'Sam Gmail' 'sam@gmail.com' -300 'Accepted' -290),
                   (GUser 'ola' 'ola_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'Ola Fabrikam' 'ola@fabrikam.com' -400 'Accepted' -390),
                   (GUser 'nia' 'nia_northwind.net#EXT#@contoso.onmicrosoft.com' 'Nia Northwind' $null -250 'Accepted' -240 0))
            if ($two) { $l += (User 'new1' 'new1@contoso.com' 'New One' 'IT' 1 'Member' $null -3); $l += (GUser 'newg' 'newg_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'New Guest' 'newg@fabrikam.com' -2 'PendingAcceptance' -2) }
            else { $l += (User 'gone1' 'gone1@contoso.com' 'Gone One' 'IT'); $l += (GUser 'goneg' 'goneg_fabrikam.com#EXT#@contoso.onmicrosoft.com' 'Gone Guest' 'goneg@fabrikam.com' -90 'Accepted' -80) }
            $l
        }

        function Land($feed, [hashtable]$tables, $when, $items) {
            $lid = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            if ($items) {
                $null = Update-MggCurrentView -Store $s -Feed 'graph-users'
                $null = Sync-MggVisitItems -Store $s -Feed $feed -Keys ([string[]]@($items.Keys)) -NowUtc $when
                $null = Use-MggTransaction -Store $s -Script {
                    foreach ($k in $items.Keys) {
                        $it = $items[$k]
                        if (@($it.Rows).Count -gt 0) { $null = Write-MggRows -Store $s -Table $it.Table -Rows (Rows $it.Rows) -LoadId $lid -ItemKey $k -NowUtc $when }
                        $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Rows @($it.Visit)) -LoadId $lid -ItemKey $k -NowUtc $when
                        $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Done -LoadId $lid -NowUtc $when
                    }
                }
            }
            else { foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $lid -NowUtc $when } } }
            Complete-MggLoad -Store $s -LoadId $lid -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }

        # one method row as the collector lands it, with the values no view may show
        function Method($user, $type, $created = -100) {
            $detail = @{ '@odata.type' = "#microsoft.graph.$type"; phoneNumber = '+1 425 555-0142'; emailAddress = 'recovery-ada@fabrikam.com'; deviceName = 'Pixel-Phone' } | ConvertTo-Json -Compress
            [ordered]@{ UserId = $id[$user]; MethodId = ('{0}-{1}' -f $type, $user); MethodType = $type; DisplayName = 'Ada-Laptop-Key'; CreatedDateTime = (Rel $created)
                PhoneNumber = '+1 425 555-0142'; PhoneType = 'mobile'; EmailAddress = 'recovery-jo@fabrikam.com'; Detail = $detail }
        }
        $pw = 'passwordAuthenticationMethod'; $fido = 'fido2AuthenticationMethod'; $ms = 'microsoftAuthenticatorAuthenticationMethod'; $ph = 'phoneAuthenticationMethod'
        $hello = 'windowsHelloForBusinessAuthenticationMethod'; $tap = 'temporaryAccessPassAuthenticationMethod'; $em = 'emailAuthenticationMethod'; $hw = 'hardwareOathAuthenticationMethod'

        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($k -ge 2) -or ($Loads -eq 1)
            Land 'graph-users' @{ Entra_User = (UserList $two) } $when $null
            if ($Minimal) { continue }

            # sign-in activity: the latest of the three is the last sign-in
            function SignRow($key, $last, $nonInter = $null, $ok = $null) { [ordered]@{ UserId = $id[$key]; UserPrincipalName = $null; LastSignInDateTime = $(if ($null -ne $last) { Rel $last }); LastNonInteractiveSignInDateTime = $(if ($null -ne $nonInter) { Rel $nonInter }); LastSuccessfulSignInDateTime = $(if ($null -ne $ok) { Rel $ok }) } }
            $sgn = @((SignRow 'ada' -2), (SignRow 'bob' -9 -5 -5), (SignRow 'cy' -30), (SignRow 'dan' -10), (SignRow 'eve' -400 -1), (SignRow 'kiosk1' -3), (SignRow 'gus' -200), (SignRow 'hal' -120), (SignRow 'ivy' $null), (SignRow 'jon' -1), (SignRow 'kim' -300), (SignRow 'lee' -1), (SignRow 'mia' -20),
                   (SignRow 'jo' -5), (SignRow 'pat' $null), (SignRow 'sam' $null), (SignRow 'ola' -200), (SignRow 'nia' -260))
            if ($two) { $sgn += (SignRow 'new1' -1) } else { $sgn += (SignRow 'gone1' -50) }
            Land 'graph-user-signin-activity' @{ Entra_UserSignInActivity = $sgn } $when $null

            # service activity (graph-report-active-users): one row per listed account, the date each service was last used. Deliberately NOT like the sign-ins above:
            # bob signed in 5 days ago but used a service 20 days ago; eve's last sign-in was 1 day ago but she used Exchange 2 days ago; ivy and sam are listed with no activity; pat is not listed.
            function Day([double]$d) { $now.AddMinutes(-30).AddDays($d).ToString('yyyy-MM-dd') }
            function Act($key, $mail = $null, $teams = $null, $od = $null, $sp = $null) { [ordered]@{ Report_Refresh_Date = (Day -2); User_Principal_Name = $upn[$key]; Is_Deleted = 'False'; Exchange_Last_Activity_Date = $(if ($null -ne $mail) { Day $mail }); OneDrive_Last_Activity_Date = $(if ($null -ne $od) { Day $od }); SharePoint_Last_Activity_Date = $(if ($null -ne $sp) { Day $sp }); Teams_Last_Activity_Date = $(if ($null -ne $teams) { Day $teams }); Yammer_Last_Activity_Date = $null } }
            $act = @((Act 'ada' -2), (Act 'bob' -40 -20), (Act 'cy' $null $null $null -30), (Act 'dan' -10), (Act 'eve' -2), (Act 'kiosk1' $null -3), (Act 'gus' -200), (Act 'hal' $null $null -120), (Act 'ivy'), (Act 'jon' -1), (Act 'kim' -300), (Act 'lee' $null -1), (Act 'mia' -20),
                   (Act 'jo' $null -5), (Act 'sam'), (Act 'ola' $null $null $null -200), (Act 'nia' -260))
            if ($two) { $act += (Act 'new1' -1) } else { $act += (Act 'gone1' -50) }
            Land 'graph-report-active-users' @{ Report_ActiveUserDetail = $act } $when $null
            # the mailbox usage and the Teams activity reports list one account that is not in the fixture (a report with no row would land no table)
            Land 'graph-report-mailbox-usage' @{ Report_MailboxUsageDetail = @([ordered]@{ Report_Refresh_Date = (Day -2); User_Principal_Name = 'nobody@contoso.com'; Last_Activity_Date = $null }) } $when $null
            Land 'graph-report-teams-user-activity' @{ Report_TeamsUserActivityDetail = @([ordered]@{ Report_Refresh_Date = (Day -2); User_Principal_Name = 'nobody@contoso.com'; Last_Activity_Date = $null; Is_Deleted = 'False' }) } $when $null

            # roles: definitions, direct assignments, one group-held assignment, one service principal (ignored)
            $rd = @([ordered]@{ Id = 'd0000000-0000-0000-0000-000000000001'; DisplayName = 'Global Administrator'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 1; TemplateId = 't0000000-0000-0000-0000-000000000001' },
                    [ordered]@{ Id = 'd0000000-0000-0000-0000-000000000002'; DisplayName = 'User Administrator'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 1; TemplateId = 't0000000-0000-0000-0000-000000000002' },
                    [ordered]@{ Id = 'd0000000-0000-0000-0000-000000000003'; DisplayName = 'Security Administrator'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 1; TemplateId = 't0000000-0000-0000-0000-000000000003' },
                    [ordered]@{ Id = 'd0000000-0000-0000-0000-000000000004'; DisplayName = 'Global Reader'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 0; TemplateId = 't0000000-0000-0000-0000-000000000004' })
            function Ra($n, $principal, $type, $role) { [ordered]@{ Id = "ra$n"; PrincipalId = $principal; RoleDefinitionId = "d0000000-0000-0000-0000-00000000000$role"; DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = $type; PrincipalDisplayName = $null; PrincipalAppId = $null } }
            $grp = Fx-Id 'g0' 1
            $ra = @((Ra 1 $id.ada 'user' 1), (Ra 2 $id.cy 'user' 2), (Ra 3 $grp 'group' 3), (Ra 4 $id.kim 'user' 4), (Ra 5 (Fx-Id 'b0' 1) 'servicePrincipal' 1))
            Land 'graph-directory-role-assignments' @{ Entra_DirectoryRoleDefinition = $rd; Entra_DirectoryRoleAssignment = $ra } $when $null
            Land 'graph-groups' @{ Entra_Group = @([ordered]@{ id = $grp; displayName = 'Helpdesk Admins' })
                                   Entra_GroupMember = @([ordered]@{ groupId = $grp; memberId = $id.jon; ODataType = '#microsoft.graph.user' }, [ordered]@{ groupId = $grp; memberId = (Fx-Id 'g0' 2); ODataType = '#microsoft.graph.group' }) } $when $null

            # licences
            $e5 = 'c0000000-0000-0000-0000-000000000001'; $free = 'c0000000-0000-0000-0000-000000000002'
            Land 'graph-licenses' @{ Entra_License = @([ordered]@{ skuId = $e5; skuPartNumber = 'ENTERPRISEPREMIUM'; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = '{"enabled":100}'; consumedUnits = 9; servicePlans = '[]' },
                                                       [ordered]@{ skuId = $free; skuPartNumber = 'FLOW_FREE'; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = '{"enabled":10000}'; consumedUnits = 1; servicePlans = '[]' }) } $when $null
            function Ul($key, $sku, $group = $null) { [ordered]@{ UserId = $id[$key]; UserPrincipalName = $null; SkuId = $sku; AssignedByGroup = $group; State = 'Active'; Error = $null; LastUpdatedDateTime = $null; DisabledPlans = '' } }
            $ul = @((Ul 'ada' $e5), (Ul 'bob' $e5), (Ul 'bob' $e5 (Fx-Id 'g0' 9)), (Ul 'cy' $e5), (Ul 'dan' $e5), (Ul 'eve' $e5), (Ul 'hal' $e5), (Ul 'ivy' $free), (Ul 'jon' $e5), (Ul 'lee' $e5), (Ul 'mia' $e5))
            Land 'graph-user-licenses' @{ Entra_UserLicense = $ul } $when $null

            # authentication methods (visit): every enabled member is visited; hal answers NotFound
            $items = [ordered]@{}
            function Item($key, [string[]]$types, $state = 'Active') {
                $rows = @($types | ForEach-Object { Method $key $_ })
                $items[$id[$key]] = @{ Table = 'Entra_UserAuthMethod'; VisitTable = 'Entra_UserAuthMethodVisit'; Rows = $(if ($state -eq 'Active') { $rows } else { @() }); Visit = [ordered]@{ UserId = $id[$key]; State = $state; MethodCount = $(if ($state -eq 'Active') { $rows.Count } else { $null }) } }
            }
            Item 'ada' @($pw, $fido, $ms)
            if ($two) { Item 'bob' @($pw, $ms, $ph) } else { Item 'bob' @($pw, $ph) }
            Item 'cy' @($pw, $ph)
            if ($two) { Item 'dan' @($pw) } else { Item 'dan' @($pw, $ph) }
            Item 'eve' @($pw); Item 'kiosk1' @($pw, $em); Item 'gus' @($pw); Item 'hal' @() 'NotFound'; Item 'ivy' @($pw)
            Item 'jon' @($pw, $hello, $ms); Item 'lee' @($pw, $tap); Item 'mia' @($pw, $hw)
            if ($two) { Item 'new1' @($pw, $ms) } else { }
            Land 'graph-user-auth-methods' @{} $when $items
        }
        foreach ($f in $feeds.Keys) { if (-not ($Minimal -and $f -ne 'graph-users')) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
