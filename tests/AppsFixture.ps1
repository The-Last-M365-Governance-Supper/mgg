# AppsFixture.ps1 - dot-sourced by Test-AppReport.ps1 and Test-AppDashboards.ps1: builds a small store of invented contoso data in the
# landing tables of the apps collectors, so the views of reports\apps can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'AppsFixture.ps1')
#   New-AppsFixture -Path <db> -Loads 2 -DriverPath <dir> [-NoSignIn]
#
# Loads: 1 = "yesterday", 2 = "today" (the newest). Dates of credentials are relative to the moment the fixture is built.
# Expected by hand (load 2 unless said otherwise); names are contoso, ids are readable GUIDs:
#   applications            Portal (oa1), Payroll (oa2), Legacy (oa3, no service principal), Reports (oa4), Mobile (oa5, new in load 2); Old (oa6) only in load 1
#   service principals      Portal, Payroll, Reports, Mobile (own tenant); Microsoft Graph (owner tenant f8cdef31..., on the Microsoft list when the
#                           setup table has it); Fabrikam CRM (other tenant); a managed identity; Adatum Tool (other tenant, new in load 2); Old (only load 1)
#   credentials of Portal   secret ending in 5 days (lifetime 180), secret ending in 20 days (lifetime 400, long-lived), secret ended 10 days ago, certificate ending in 200 days
#   credential of Payroll   secret ending in 12 days;  of Fabrikam CRM: secret ending in 3 days (third-party: not in the this-tenant counters)
#   owners                  Portal: one enabled user; Payroll: one enabled user and one service principal; Reports: one disabled user; Legacy: none (visited);
#                           Mobile: not visited; service principals: Portal has one enabled user owner, the others are not visited.
#                           Owner ids are the same as in GroupFixture.ps1 (ada 1, bob 2, cy 3, dan 4), so the two fixtures can share one store.
#   application permissions Payroll holds Mail.ReadWrite on Microsoft Graph (Standard by the default rule, whatever a mapping row says), Portal holds User.Read.All (Standard);
#                           Fabrikam CRM holds User.Read.All (new in load 2); Reports held User.Read.All in load 1 only (removed in load 2)
#   delegated grants        Fabrikam CRM: admin consent User.Read (load 1), User.Read and Mail.Read (load 2); Payroll: one user consents User.Read (new in load 2)
#   requested permissions   Payroll asks Mail.ReadWrite (Role, granted), Directory.ReadWrite.All (Role, not granted), User.Read (Scope, granted)
#   directory roles         Payroll: Global Administrator (privileged); Portal: Reports Reader (not privileged)
#   -Asks (tests\Test-AppAsks.ps1): Portal is a public client with implicit id tokens and a wildcard, an http and a localhost redirect address; an agent identity service principal is added (ServiceIdentity); Mobile has an app-only token 45 days ago;
#                           in load 1 Portal has another display name, Payroll another sign-in audience and only one owner (the field changes between the loads). The users, groups and the like are landed by the test itself.
#   sign-in activity        Portal 3 days ago, Payroll 200 days ago, Reports none, Mobile none (new), Fabrikam CRM 10 days ago
$script:AppsFx = @{ Own = '22222222-2222-2222-2222-222222222222'; Ms = 'f8cdef31-a31e-4b4a-93e4-5f571e91255a'; Other = 'cccccccc-0000-0000-0000-000000000001'
                    Graph = '00000003-0000-0000-c000-000000000000' }
function Fx-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-AppsFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$NoSignIn, [switch]$Asks)
    $fx = $script:AppsFx
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddDays($days)) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $day2 = $now; $day1 = $now.AddDays(-1)
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{
            'graph-applications'             = @('sweep', 'Entra_Application', 'Entra_ApplicationPassword', 'Entra_ApplicationKey', 'Entra_ApplicationPermission', 'Entra_ApplicationRedirectUri')
            'graph-service-principals'       = @('sweep', 'Entra_ServicePrincipal', 'Entra_ServicePrincipalPassword', 'Entra_ServicePrincipalKey', 'Entra_ServicePrincipalAppRole', 'Entra_ServicePrincipalScope')
            'graph-oauth2-grants'            = @('sweep', 'Entra_OAuth2Grant')
            'graph-directory-role-assignments' = @('sweep', 'Entra_DirectoryRoleAssignment', 'Entra_DirectoryRoleDefinition')
            'graph-app-signin-activity'      = @('sweep', 'Entra_AppSignInActivity')
            'graph-application-owners'       = @('visit', 'Entra_ApplicationOwner', 'Entra_ApplicationOwnerVisit')
            'graph-service-principal-owners' = @('visit', 'Entra_ServicePrincipalOwner', 'Entra_ServicePrincipalOwnerVisit')
            'graph-app-role-assignments'     = @('visit', 'Entra_AppRoleAssignment', 'Entra_AppRoleAssignmentVisit')
        }
        $keysSql = @{ 'graph-application-owners' = 'SELECT Id AS ItemKey FROM Entra_Application_Current'; 'graph-service-principal-owners' = 'SELECT Id AS ItemKey FROM Entra_ServicePrincipal_Current'
                      'graph-app-role-assignments' = 'SELECT Id AS ItemKey FROM Entra_ServicePrincipal_Current' }
        foreach ($f in $feeds.Keys) {
            if ($NoSignIn -and $f -eq 'graph-app-signin-activity') { continue }
            $reg = @{ Store = $s; Name = $f; Shape = $feeds[$f][0]; Connector = 'graph'; CadenceMinutes = 1440; Tables = [string[]]@($feeds[$f][1..($feeds[$f].Count - 1)]) }
            if ($keysSql[$f]) { $reg.KeysSql = $keysSql[$f] }
            Register-MggFeed @reg
        }
        $oa = 1..6 | ForEach-Object { Fx-Id 'a0' $_ }        # application object ids
        $ap = 1..6 | ForEach-Object { Fx-Id 'a1' $_ }        # application (client) ids
        $sp = 1..9 | ForEach-Object { Fx-Id 's0' $_ }        # service principal object ids: 1 Portal 2 Payroll 3 Reports 4 Mobile 5 Graph 6 Fabrikam 7 managed identity 8 Adatum 9 Old
        $sa = @($ap[0], $ap[1], $ap[3], $ap[4], $fx.Graph, 'f0000000-0000-0000-0000-000000000006', 'f0000000-0000-0000-0000-000000000007', 'f0000000-0000-0000-0000-000000000008', $ap[5])
        $rMail = '11111111-0000-0000-0000-00000000000a'; $rDir = '11111111-0000-0000-0000-00000000000b'; $rUser = '11111111-0000-0000-0000-00000000000c'
        $sUser = '22222222-0000-0000-0000-00000000000a'; $sMail = '22222222-0000-0000-0000-00000000000b'
        $roleGa = '33333333-0000-0000-0000-00000000000a'; $roleRr = '33333333-0000-0000-0000-00000000000b'

        function App($i, $name, $aud, $created) { [ordered]@{ Id = $oa[$i]; AppId = $ap[$i]; DisplayName = $name; CreatedDateTime = $created; SignInAudience = $aud; PublisherDomain = 'contoso.com'
            VerifiedPublisherName = $null; VerifiedPublisherId = $null; IdentifierUris = $null; Tags = $null; Notes = $null; Description = $null; DisabledByMicrosoftStatus = $null
            IsFallbackPublicClient = 0; ImplicitGrantAccessToken = 0; ImplicitGrantIdToken = 0; PasswordCount = 0; KeyCount = 0; PermissionCount = 0; ODataType = $null; SpLockEnabled = $null; SpLockAllProperties = $null; SpLockCredentialsVerify = $null; SpLockCredentialsSign = $null; SpLockTokenEncryptionKey = $null } }
        function SpRow($i, $name, $type, $owner, $enabled = 1) { [ordered]@{ Id = $sp[$i]; AppId = $sa[$i]; DisplayName = $name; AppDisplayName = $name; ServicePrincipalType = $type; AccountEnabled = $enabled
            AppOwnerOrganizationId = $owner; Tags = $null; AppRoleAssignmentRequired = 0; SignInAudience = 'AzureADMyOrg'; VerifiedPublisherName = $null; VerifiedPublisherId = $null
            PreferredSingleSignOnMode = $null; LoginUrl = $null; Homepage = $null; ServicePrincipalNames = $null; NotificationEmailAddresses = $null; Description = $null
            DisabledByMicrosoftStatus = $null; DeletedDateTime = $null; PasswordCount = 0; KeyCount = 0; AppRoleCount = 0; ScopeCount = 0; ODataType = $null; Notes = $null } }
        function PwdCred($owner, $app, $key, $name, $start, $end) { [ordered]@{ ApplicationId = $owner; AppId = $app; KeyId = $key; DisplayName = $name; Hint = 'abc'; StartDateTime = $start; EndDateTime = $end } }
        function Cert($owner, $app, $key, $name, $start, $end) { [ordered]@{ ApplicationId = $owner; AppId = $app; KeyId = $key; DisplayName = $name; Type = 'AsymmetricX509Cert'; Usage = 'Verify'; StartDateTime = $start; EndDateTime = $end; CustomKeyIdentifier = 'AB12' } }
        function SpPwd($o, $app, $key, $name, $start, $end) { [ordered]@{ ServicePrincipalId = $o; AppId = $app; KeyId = $key; DisplayName = $name; Hint = 'xyz'; StartDateTime = $start; EndDateTime = $end } }
        function SpCert($o, $app, $key, $name, $start, $end) { [ordered]@{ ServicePrincipalId = $o; AppId = $app; KeyId = $key; DisplayName = $name; Type = 'AsymmetricX509Cert'; Usage = 'Verify'; StartDateTime = $start; EndDateTime = $end; CustomKeyIdentifier = 'CD34' } }
        function Req($i, $res, $id, $type) { [ordered]@{ ApplicationId = $oa[$i]; AppId = $ap[$i]; ResourceAppId = $res; PermissionId = $id; PermissionType = $type } }
        function Uri($i, $platform, $uri) { [ordered]@{ ApplicationId = $oa[$i]; AppId = $ap[$i]; Platform = $platform; RedirectUri = $uri } }
        function Role($i, $id, $value, $name) { [ordered]@{ ServicePrincipalId = $sp[$i]; AppId = $sa[$i]; RoleId = $id; Value = $value; DisplayName = $name; AllowedMemberTypes = 'Application'; IsEnabled = 1; Origin = 'Application' } }
        function Scope($i, $id, $value, $type) { [ordered]@{ ServicePrincipalId = $sp[$i]; AppId = $sa[$i]; ScopeId = $id; Value = $value; Type = $type; IsEnabled = 1; AdminConsentDisplayName = "Consent $value"; UserConsentDisplayName = $null } }
        function Ra($i, $role, $res = 4) { [ordered]@{ ServicePrincipalId = $sp[$i]; AssignmentId = [guid]::NewGuid().ToString(); AppRoleId = $role; PrincipalId = $sp[$i]; PrincipalType = 'ServicePrincipal'; PrincipalDisplayName = $null
            ResourceId = $sp[$res]; ResourceDisplayName = 'Microsoft Graph'; CreatedDateTime = (Rel -3) } }
        function Grant($client, $consent, $user, $scope) { [ordered]@{ id = [guid]::NewGuid().ToString(); clientId = $sp[$client]; consentType = $consent; principalId = $user; resourceId = $sp[4]; scope = $scope } }
        function Owner($key, $col, $type, $name, $enabled) { $r = [ordered]@{}; $r[$col] = $key; $r.OwnerId = 'e0000000-0000-0000-0000-{0:D12}' -f $(switch ($name) { 'ada' { 1 } 'bob' { 2 } 'cy' { 3 } 'dan' { 4 } default { 80 } }); $r.OwnerType = $type; $r.DisplayName = $name; $r.UserPrincipalName = $(if ($type -eq 'user') { "$name@contoso.com" } else { $null }); $r.AccountEnabled = $enabled; $r }

        function Land($feed, [hashtable]$tables, $when, $items) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            if ($items) {
                $null = Update-MggCurrentView -Store $s -Feed 'graph-applications'; $null = Update-MggCurrentView -Store $s -Feed 'graph-service-principals'
                $null = Sync-MggVisitItems -Store $s -Feed $feed -Keys ([string[]]@($items.Keys)) -NowUtc $when
                $null = Use-MggTransaction -Store $s -Script {
                    foreach ($k in $items.Keys) {
                        $it = $items[$k]
                        if (@($it.Rows).Count -gt 0) { $null = Write-MggRows -Store $s -Table $it.Table -Rows (Rows $it.Rows) -LoadId $id -ItemKey $k -NowUtc $when }
                        $null = Write-MggRows -Store $s -Table $it.VisitTable -Rows (Rows @($it.Visit)) -LoadId $id -ItemKey $k -NowUtc $when
                        $null = Set-MggVisitItem -Store $s -Feed $feed -ItemKey $k -Outcome Done -LoadId $id -NowUtc $when
                    }
                }
            }
            else { foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }

        for ($n = 1; $n -le $Loads; $n++) {
            $when = if ($n -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $two = ($n -ge 2) -or ($Loads -eq 1)           # a single load is shaped like the newest load
            $first = ($n -eq 1 -and $Loads -ge 2)
            # ---- applications
            $apps = @((App 0 'Contoso Portal' 'AzureADMyOrg' (Rel -400)), (App 1 'Contoso Payroll' 'AzureADMultipleOrgs' (Rel -300)), (App 2 'Contoso Legacy Tool' 'AzureADMyOrg' (Rel -900)), (App 3 'Contoso Reports' 'AzureADMyOrg' (Rel -500)))
            if ($two) { $apps += (App 4 'Contoso Mobile' 'AzureADMyOrg' (Rel -5)) } else { $apps += (App 5 'Contoso Old' 'AzureADMyOrg' (Rel -800)) }
            if ($Asks) { $apps[0].IsFallbackPublicClient = 1; $apps[0].ImplicitGrantIdToken = 1; if ($first) { $apps[0].DisplayName = 'Contoso Portal (old name)'; $apps[1].SignInAudience = 'AzureADMyOrg' } }
            $apps[0].PasswordCount = 3; $apps[0].KeyCount = 1; $apps[1].PasswordCount = 1; $apps[1].PermissionCount = 3
            $appPwd = @((PwdCred $oa[0] $ap[0] 'k0000000-0000-0000-0000-000000000001' 'portal-prod' (Rel -175) (Rel 5)), (PwdCred $oa[0] $ap[0] 'k0000000-0000-0000-0000-000000000002' 'portal-old' (Rel -380) (Rel 20)),
                        (PwdCred $oa[0] $ap[0] 'k0000000-0000-0000-0000-000000000003' 'portal-dead' (Rel -100) (Rel -10)), (PwdCred $oa[1] $ap[1] 'k0000000-0000-0000-0000-000000000004' 'payroll' (Rel -100) (Rel 12)))
            if ($two) { $appPwd += (PwdCred $oa[4] $ap[4] 'k0000000-0000-0000-0000-000000000005' 'mobile' (Rel -1) (Rel 90)); $apps[4].PasswordCount = 1 }
            $appKey = @((Cert $oa[0] $ap[0] 'c0000000-0000-0000-0000-000000000001' 'portal-cert' (Rel -165) (Rel 200)))
            $appPerm = @((Req 1 $fx.Graph $rMail 'Role'), (Req 1 $fx.Graph $rDir 'Role'), (Req 1 $fx.Graph $sUser 'Scope'), (Req 0 $fx.Graph $rUser 'Role'))
            $apps[0].PermissionCount = 1
            $appUri = @(@((Uri 0 'web' 'https://*.portal.contoso.com/cb'), (Uri 0 'web' 'http://portal.contoso.com/cb'), (Uri 0 'spa' 'http://localhost:5000/')) | Where-Object { $Asks }) + @((Uri 0 'web' 'https://portal.contoso.com/signin'), (Uri 0 'spa' 'https://portal.contoso.com/spa'), (Uri 1 'publicClient' 'myapp://auth'))
            if ($Asks) {
                foreach ($x in $apps) { $x.SpLockEnabled = 1; $x.SpLockAllProperties = 1; $x.SpLockCredentialsVerify = 1; $x.SpLockCredentialsSign = 1; $x.SpLockTokenEncryptionKey = 1
                    switch ($x.DisplayName) { 'Contoso Payroll' { $x.SpLockEnabled = 0; $x.SpLockAllProperties = 0 } 'Contoso Reports' { $x.SpLockAllProperties = 0 } 'Contoso Mobile' { $x.SpLockEnabled = $null; $x.SpLockAllProperties = $null } } }
                foreach ($x in $apps) { $x.Notes = ''; $nm = $x.DisplayName
                    $x.Notes = switch ($nm) { 'Contoso Portal' { 'Business contact: ada@contoso.com' } 'Contoso Payroll' { 'Business contact: bob@contoso.com; nobody@contoso.com' } 'Contoso Reports' { 'Business contact: dis@contoso.com' }
                                              'Contoso Legacy Tool' { 'Owner: bob' } 'Contoso Mobile' { "Ticket: CHG0001`npassword: Zk3Qp9VwXt7Lm2Hb8RaYy" } default { '' } } }
            }
            if ($Asks -and $first) { $apps[1].Notes = '' }          # the earlier load: Payroll had empty notes (App_Change: Notes filled)
            Land 'graph-applications' @{ Entra_Application = $apps; Entra_ApplicationPassword = $appPwd; Entra_ApplicationKey = $appKey; Entra_ApplicationPermission = $appPerm; Entra_ApplicationRedirectUri = $appUri } $when $null
            # ---- service principals
            $sps = @((SpRow 0 'Contoso Portal' 'Application' $fx.Own), (SpRow 1 'Contoso Payroll' 'Application' $fx.Own), (SpRow 2 'Contoso Reports' 'Application' $fx.Own), (SpRow 4 'Microsoft Graph' 'Application' $fx.Ms),
                     (SpRow 5 'Fabrikam CRM' 'Application' $fx.Other), (SpRow 6 'func-contoso-mi' 'ManagedIdentity' $null))
            $sps[0].PasswordCount = 0; $sps[4].PasswordCount = 1; $sps[3].AppRoleCount = 3; $sps[3].ScopeCount = 2
            if ($two) { $sps += (SpRow 3 'Contoso Mobile' 'Application' $fx.Own); $sps += (SpRow 7 'Adatum Tool' 'Application' 'dddddddd-0000-0000-0000-000000000009') } else { $sps += (SpRow 8 'Contoso Old' 'Application' $fx.Own) }
            $spPwd = @((SpPwd $sp[5] $sa[5] 'p0000000-0000-0000-0000-000000000001' 'fabrikam' (Rel -60) (Rel 3)))
            $spKey = @((SpCert $sp[0] $sa[0] 'c0000000-0000-0000-0000-000000000009' 'portal-sso' (Rel -30) (Rel 335)))
            if ($Asks) { $sc = SpCert $sp[1] $sa[1] 'c0000000-0000-0000-0000-00000000000a' 'payroll-saml' (Rel -30) (Rel 20); $sc.Usage = 'Sign'; $spKey += $sc
                # items 17 to 22: Payroll is a SAML application (signing certificate ending in 20 days with the password credential Microsoft keeps beside it; notification addresses: a disabled account in other case, and one the directory does not know);
                # Reports is a SAML application too (signing certificate ending in 10 days, one address that is read and the mail of a group); Fabrikam CRM (a secret on its service principal, delegated grant for everyone) is DISABLED.
                $spPwd += (SpPwd $sp[1] $sa[1] 'p0000000-0000-0000-0000-000000000002' 'payroll-saml-secret' (Rel -30) (Rel 20))
                $sc2 = SpCert $sp[2] $sa[2] 'c0000000-0000-0000-0000-00000000000b' 'reports-saml' (Rel -30) (Rel 10); $sc2.Usage = 'Sign'; $spKey += $sc2
                $sps[1].PreferredSingleSignOnMode = 'saml'; $sps[1].NotificationEmailAddresses = 'DIS@Contoso.com;ghost@elsewhere.example'
                $sps[2].PreferredSingleSignOnMode = 'saml'; $sps[2].NotificationEmailAddresses = 'ADA@contoso.com; Finance@contoso.com'
                $sps[4].AccountEnabled = 0 }
            $sps[0].KeyCount = 1
            $spRole = @((Role 4 $rMail 'Mail.ReadWrite' 'Read and write mail'), (Role 4 $rDir 'Directory.ReadWrite.All' 'Read and write directory data'), (Role 4 $rUser 'User.Read.All' 'Read all users'))
            $spScope = @((Scope 4 $sUser 'User.Read' 'User'), (Scope 4 $sMail 'Mail.Read' 'User'))
            if ($Asks) { $ag = SpRow 0 'Contoso Copilot Agent' 'ServiceIdentity' $fx.Own; $ag.Id = Fx-Id 's1' 1; $ag.AppId = 'f0000000-0000-0000-0000-000000000099'; $ag.ODataType = '#microsoft.graph.agentIdentity'; $sps += $ag }
            if ($Asks) {
                foreach ($x in $sps) { $x.Notes = ''
                    if ($x.DisplayName -eq 'Contoso Copilot Agent') { $x.Notes = 'Migrated from the old system, nothing else recorded here' }
                    if ($x.DisplayName -eq 'Adatum Tool') { $x.Notes = 'Staff no: 100234' } }
            }
            Land 'graph-service-principals' @{ Entra_ServicePrincipal = $sps; Entra_ServicePrincipalPassword = $spPwd; Entra_ServicePrincipalKey = $spKey; Entra_ServicePrincipalAppRole = $spRole; Entra_ServicePrincipalScope = $spScope } $when $null
            # ---- delegated grants
            $g = @(); if ($first) { $g += (Grant 5 'AllPrincipals' $null 'User.Read'); $g += (Grant 2 'AllPrincipals' $null 'User.Read') }
            else { $g += (Grant 5 'AllPrincipals' $null ' User.Read Mail.Read'); $g += (Grant 1 'Principal' (Fx-Id 'u0' 1) 'User.Read') }
            # a second Graph grant object with the same four values (client, resource, consent type, user) as the Fabrikam grant: one grant, two objects (App_Grant)
            if ($Asks) { $g += (Grant 5 'AllPrincipals' $null 'Calendars.Read') }
            Land 'graph-oauth2-grants' @{ Entra_OAuth2Grant = $g } $when $null
            # ---- directory roles
            $roleAdm = '33333333-0000-0000-0000-00000000000c'; $extraDefs = @(); $extraAssign = @()
            if ($Asks) {
                $extraDefs = @([ordered]@{ Id = $roleAdm; DisplayName = 'Application Administrator'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 1; TemplateId = $roleAdm })
                $extraAssign = @(
                    [ordered]@{ Id = 'ra4'; PrincipalId = (Fx-Id 'g1' 1); RoleDefinitionId = $roleAdm; DirectoryScopeId = '/' + $oa[0]; AppScopeId = $null; PrincipalType = 'group'; PrincipalDisplayName = 'Finance Team'; PrincipalAppId = $null },
                    [ordered]@{ Id = 'ra5'; PrincipalId = 'e0000000-0000-0000-0000-000000000004'; RoleDefinitionId = $roleAdm; DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = 'user'; PrincipalDisplayName = 'dan'; PrincipalAppId = $null },
                    [ordered]@{ Id = 'ra6'; PrincipalId = (Fx-Id 'g9' 9); RoleDefinitionId = $roleAdm; DirectoryScopeId = '/' + $sp[2]; AppScopeId = $null; PrincipalType = 'group'; PrincipalDisplayName = 'Contoso Ghost Admins'; PrincipalAppId = $null },
                    [ordered]@{ Id = 'ra7'; PrincipalId = (Fx-Id 'g2' 2); RoleDefinitionId = $roleAdm; DirectoryScopeId = '/' + $oa[1]; AppScopeId = $null; PrincipalType = 'group'; PrincipalDisplayName = 'Payroll Admins'; PrincipalAppId = $null },
                    [ordered]@{ Id = 'ra8'; PrincipalId = (Fx-Id 'g1' 1); RoleDefinitionId = $roleAdm; DirectoryScopeId = '/' + $oa[2]; AppScopeId = $null; PrincipalType = 'group'; PrincipalDisplayName = 'Finance Team'; PrincipalAppId = $null })
            }
            Land 'graph-directory-role-assignments' @{
                Entra_DirectoryRoleDefinition = @([ordered]@{ Id = $roleGa; DisplayName = 'Global Administrator'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 1; TemplateId = $roleGa },
                                                  [ordered]@{ Id = $roleRr; DisplayName = 'Reports Reader'; Description = $null; IsBuiltIn = 1; IsEnabled = 1; IsPrivileged = 0; TemplateId = $roleRr }) + $extraDefs
                Entra_DirectoryRoleAssignment = @([ordered]@{ Id = 'ra1'; PrincipalId = $sp[1]; RoleDefinitionId = $roleGa; DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = 'servicePrincipal'; PrincipalDisplayName = 'Contoso Payroll'; PrincipalAppId = $ap[1] },
                                                  [ordered]@{ Id = 'ra2'; PrincipalId = $sp[0]; RoleDefinitionId = $roleRr; DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = 'servicePrincipal'; PrincipalDisplayName = 'Contoso Portal'; PrincipalAppId = $ap[0] },
                                                  [ordered]@{ Id = 'ra3'; PrincipalId = (Fx-Id 'u0' 1); RoleDefinitionId = $roleGa; DirectoryScopeId = '/'; AppScopeId = $null; PrincipalType = 'user'; PrincipalDisplayName = 'Ada'; PrincipalAppId = $null }) + $extraAssign } $when $null
            # ---- sign-in activity
            if (-not $NoSignIn) {
                $siExtra = @(); if ($Asks) { $siExtra = @([ordered]@{ AppId = $ap[4]; LastSignInDateTime = (Iso $when.AddDays(-45)); DelegatedClientLastSignIn = $null; DelegatedResourceLastSignIn = $null; AppAuthClientLastSignIn = (Iso $when.AddDays(-45)); AppAuthResourceLastSignIn = $null }) }
                Land 'graph-app-signin-activity' @{ Entra_AppSignInActivity = (@(
                    [ordered]@{ AppId = $ap[0]; LastSignInDateTime = (Iso $when.AddDays(-3)); DelegatedClientLastSignIn = (Iso $when.AddDays(-3)); DelegatedResourceLastSignIn = $null; AppAuthClientLastSignIn = $null; AppAuthResourceLastSignIn = $null },
                    [ordered]@{ AppId = $ap[1]; LastSignInDateTime = (Iso $when.AddDays(-200)); DelegatedClientLastSignIn = $null; DelegatedResourceLastSignIn = $null; AppAuthClientLastSignIn = (Iso $when.AddDays(-200)); AppAuthResourceLastSignIn = $null },
                    [ordered]@{ AppId = $sa[5]; LastSignInDateTime = (Iso $when.AddDays(-10)); DelegatedClientLastSignIn = $null; DelegatedResourceLastSignIn = (Iso $when.AddDays(-10)); AppAuthClientLastSignIn = $null; AppAuthResourceLastSignIn = $null }) + $siExtra) } $when $null
            }
            # ---- visits: owners, application permissions
            $items = [ordered]@{}
            foreach ($a in $apps) {
                $k = $a.Id; $rows = @()
                if ($k -eq $oa[0]) { $rows = @(Owner $k 'ApplicationId' 'user' 'ada' 1) }
                if ($k -eq $oa[1]) { $rows = @((Owner $k 'ApplicationId' 'user' 'bob' 1), (Owner $k 'ApplicationId' 'servicePrincipal' 'Contoso Automation' 1)); if ($Asks -and -not $first) { $po = Owner $k 'ApplicationId' 'servicePrincipal' 'Contoso Portal' 1; $po.OwnerId = $sp[0]; $rows += $po } if ($Asks -and $first) { $rows = @($rows[0]) } }
                if ($k -eq $oa[3]) { $rows = @(Owner $k 'ApplicationId' 'user' 'cy' 0) }
                if ($k -eq $oa[4]) { continue }          # the newest application is not visited yet
                $items[$k] = @{ Table = 'Entra_ApplicationOwner'; VisitTable = 'Entra_ApplicationOwnerVisit'; Rows = $rows; Visit = [ordered]@{ ApplicationId = $k; State = 'Active'; OwnerCount = @($rows).Count } }
            }
            Land 'graph-application-owners' @{} $when $items
            $items = [ordered]@{}
            foreach ($p in $sps) {
                $k = $p.Id; $rows = @()
                if ($k -eq $sp[0]) { $rows = @(Owner $k 'ServicePrincipalId' 'user' 'ada' 1) } elseif ($k -notin @($sp[1], $sp[5]) -and -not ($Asks -and $k -eq $sp[2])) { continue }   # with -Asks the owners of the Reports enterprise application are read (it has none): its registration has only a disabled owner, so every existing object was read and the application is Only disabled owners
                $items[$k] = @{ Table = 'Entra_ServicePrincipalOwner'; VisitTable = 'Entra_ServicePrincipalOwnerVisit'; Rows = $rows; Visit = [ordered]@{ ServicePrincipalId = $k; State = 'Active'; OwnerCount = @($rows).Count } }
            }
            Land 'graph-service-principal-owners' @{} $when $items
            $items = [ordered]@{}
            foreach ($p in $sps) {
                $k = $p.Id; $rows = @()
                if ($k -eq $sp[1]) { $rows = @(Ra 1 $rMail) }
                if ($k -eq $sp[0]) { $rows = @(Ra 0 $rUser) }
                if ($k -eq $sp[2] -and $first) { $rows = @(Ra 2 $rUser) }
                if ($k -eq $sp[5] -and -not $first) { $rows = @(Ra 5 $rUser) }
                $items[$k] = @{ Table = 'Entra_AppRoleAssignment'; VisitTable = 'Entra_AppRoleAssignmentVisit'; Rows = $rows; Visit = [ordered]@{ ServicePrincipalId = $k; State = 'Active'; AssignmentCount = @($rows).Count } }
            }
            Land 'graph-app-role-assignments' @{} $when $items
        }
        foreach ($f in $feeds.Keys) { if (-not ($NoSignIn -and $f -eq 'graph-app-signin-activity')) { $null = Sync-MggIndexes -Store $s -Feed $f -Analyze } }
    }
    finally { Close-MggStore -Store $s }
}
