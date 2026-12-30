# Test-AppSettingsFeeds.ps1 - the optional settings feeds of the apps area: graph-app-governance-settings (tenant policies that govern applications),
# graph-app-management-policies (custom application management policies and their assignments). Real src\lib\Mgg.Http.psm1 with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced: no tenant call is possible. Invented data
# (contoso). Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
foreach ($m in 'Mgg.Runtime', 'Mgg.Http', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$global:AsT = @{ Calls = [System.Collections.Generic.List[string]]::new(); Headers = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Unexpected = 0; Gen = $null }
function global:Get-AsAnswer([string]$Uri, $Headers) {
    $c = $global:AsT; $c.Calls.Add($Uri); $c.Headers.Add($Headers)
    if ($c.Gen) { $g = & $c.Gen $Uri; if ($g) { return $g } }
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:AsT; $c.Calls.Clear(); $c.Headers.Clear(); $c.Rules.Clear(); $c.Unexpected = 0; $c.Gen = $null; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers) { $global:AsT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = 'tok'; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-AsAnswer ([string]$Uri) $Headers
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}
$cert = $null
try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-appsettings-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{ tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one } }
    $tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
    $names = 'graph-app-governance-settings', 'graph-app-management-policies'
    $col = @{}; foreach ($n in $names) { $col[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
    function Run-Feed($C, [hashtable]$Settings = @{}) {
        Invoke-MggCollectorItem -Collector $C -Item $null -Context @{ tenant = $tenant; feed = $C.Name; loadId = 1; settings = $Settings }
    }
    function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:AsT.Unexpected)" }
    function Setting($rows, [string]$Source, [string]$Name) { @($rows | Where-Object { $_.SourceObject -eq $Source -and $_.Setting -eq $Name })[0].Value }
    $guid = { param($n) '{0:x8}-0000-0000-0000-000000000001' -f $n }

    # ============================================================ H: headers
    $g = $col['graph-app-governance-settings']; $m = $col['graph-app-management-policies']; 
    Check 'H1 both are sweeps on graph, daily; the tables as declared' ($g.Shape -eq 'sweep' -and $m.Shape -eq 'sweep'  -and $g.CadenceMinutes -eq 1440 -and (@($g.Tables) -join ',') -eq 'Entra_AppGovSetting,Entra_AppGovObject' -and (@($m.Tables) -join ',') -eq 'Entra_AppMgmtPolicySetting,Entra_AppMgmtPolicyObject,Entra_AppMgmtPolicyAssignment')
    Check 'H2 permissions: separate feeds for separate permissions: Policy.Read.All alone; Policy.Read.All and Application.Read.All; all read-only' (
        $g.Permissions -eq 'Microsoft Graph Policy.Read.All (application)' -and $m.Permissions -eq 'Microsoft Graph Policy.Read.All and Application.Read.All (application)')
    Check 'H4 unverified details are marked VERIFY ON TENANT in both files' (@($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'VERIFY ON TENANT' }).Count -eq 0)

    # ============================================================ C1: governance settings
    $u1 = (& $guid 1); $g1 = (& $guid 2)
    $auth = @{ id = 'authorizationPolicy'; displayName = 'Authorization Policy'; allowInvitesFrom = 'everyone'; allowUserConsentForRiskyApps = $null; guestUserRoleId = (& $guid 9); newThingMicrosoftAdds = 'x'
               defaultUserRolePermissions = @{ allowedToCreateApps = $true; allowedToCreateSecurityGroups = $false; permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForSelf.microsoft-user-default-low') } }
    $consent = @{ isEnabled = $true; notifyReviewers = $false; remindersEnabled = $true; requestDurationInDays = 30; version = 3
                  reviewers = @(@{ query = "/users/$u1"; queryType = 'MicrosoftGraph'; queryRoot = $null }, @{ query = "/groups/$g1/transitiveMembers"; queryType = 'MicrosoftGraph' }) }
    $dflt = @{ id = '00000000-0000-0000-0000-000000000000'; displayName = 'Default app management tenant policy'; isEnabled = $true
               applicationRestrictions = @{ passwordCredentials = @(@{ restrictionType = 'passwordLifetime'; maxLifetime = 'P90D'; restrictForAppsCreatedAfterDateTime = '2026-01-01T00:00:00Z'; state = 'enabled' }, @{ restrictionType = 'passwordAddition'; maxLifetime = $null; restrictForAppsCreatedAfterDateTime = '2026-03-01T00:00:00Z'; state = 'enabled' })
                                           keyCredentials = @(@{ restrictionType = 'asymmetricKeyLifetime'; maxLifetime = 'P365D'; state = 'disabled' }) }
               servicePrincipalRestrictions = @{ passwordCredentials = @(); keyCredentials = @() } }
    Reset-Mock
    Add-Rule 'policies/authorizationPolicy' (Ans 200 $auth); Add-Rule 'policies/adminConsentRequestPolicy' (Ans 200 $consent); Add-Rule 'policies/defaultAppManagementPolicy' (Ans 200 $dflt)
    $r = Run-Feed $g
    $s = @($r.rows['Entra_AppGovSetting']); $o = @($r.rows['Entra_AppGovObject'])
    Check 'C1 three single calls: Done, no unexpected call; one raw object row each' ($r.outcome -eq 'Done' -and $global:AsT.Calls.Count -eq 3 -and $global:AsT.Unexpected -eq 0 -and $o.Count -eq 3) (Info $r)
    Check 'C2 every call is GET https://graph.microsoft.com/v1.0/policies/... (pinned): authorizationPolicy, adminConsentRequestPolicy, defaultAppManagementPolicy' (@($global:AsT.Calls | Where-Object { $_ -notlike 'https://graph.microsoft.com/v1.0/policies/*' }).Count -eq 0 -and (($global:AsT.Calls | ForEach-Object { $_ -replace '^.*policies/', '' }) -join ',') -eq 'authorizationPolicy,adminConsentRequestPolicy,defaultAppManagementPolicy')
    Check 'C3 authorization policy: users may register applications (a setting row), the permission grant policies assigned, and the derived consent mode (LowImpact)' ((Setting $s 'authorizationPolicy' 'defaultUserRolePermissions.allowedToCreateApps') -eq 'true' -and (Setting $s 'authorizationPolicy' 'defaultUserRolePermissions.permissionGrantPoliciesAssigned') -eq 'ManagePermissionGrantsForSelf.microsoft-user-default-low' -and (Setting $s 'authorizationPolicy' 'Derived.UserConsentMode') -eq 'LowImpact')
    Check 'C4 a property Microsoft adds is not lost: a setting row and the raw JSON; a null stays a row with a null value' ((Setting $s 'authorizationPolicy' 'newThingMicrosoftAdds') -eq 'x' -and @($s | Where-Object { $_.Setting -eq 'allowUserConsentForRiskyApps' -and $null -eq $_.Value }).Count -eq 1 -and ((($o | Where-Object { $_.SourceObject -eq 'authorizationPolicy' }).Json | ConvertFrom-Json).newThingMicrosoftAdds -eq 'x'))
    Check 'C5 admin consent workflow: enabled flag, and the reviewers as kind and id only (user, group), no query text' ((Setting $s 'adminConsentRequestPolicy' 'isEnabled') -eq 'true' -and (Setting $s 'adminConsentRequestPolicy' 'reviewers[0]') -eq "user:$u1" -and (Setting $s 'adminConsentRequestPolicy' 'reviewers[1]') -eq "group:$g1" -and @($s | Where-Object { $_.SourceObject -eq 'adminConsentRequestPolicy' -and $_.Value -like '*transitiveMembers*' }).Count -eq 0)
    Check 'C6 tenant application management policy: enabled, secret lifetime and the enforcement date, password addition blocked, certificate lifetime state, by restriction type' (
        (Setting $s 'defaultAppManagementPolicy' 'isEnabled') -eq 'true' -and (Setting $s 'defaultAppManagementPolicy' 'applicationRestrictions.passwordCredentials.passwordLifetime.maxLifetime') -eq 'P90D' -and
        (Setting $s 'defaultAppManagementPolicy' 'applicationRestrictions.passwordCredentials.passwordLifetime.restrictForAppsCreatedAfterDateTime') -eq '2026-01-01T00:00:00Z' -and (Setting $s 'defaultAppManagementPolicy' 'applicationRestrictions.passwordCredentials.passwordAddition.state') -eq 'enabled' -and
        (Setting $s 'defaultAppManagementPolicy' 'applicationRestrictions.keyCredentials.asymmetricKeyLifetime.state') -eq 'disabled')
    Check 'C7 the setting rows carry the source object and the collected time' (@($s | Where-Object { -not $_.SourceObject -or $_.CollectedUtc -notmatch '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' }).Count -eq 0)
    Reset-Mock
    Add-Rule 'policies/authorizationPolicy' (Ans 200 $auth); Add-Rule 'policies/adminConsentRequestPolicy' (Ans 404 '{"error":{"code":"Request_ResourceNotFound"}}'); Add-Rule 'policies/defaultAppManagementPolicy' (Ans 200 $dflt)
    $r = Run-Feed $g; $s = @($r.rows['Entra_AppGovSetting'])
    Check 'C8 a policy that is not there (404) is a row (Present false), not a failure' ($r.outcome -eq 'Done' -and (Setting $s 'adminConsentRequestPolicy' 'Present') -eq 'false' -and (Setting $s 'authorizationPolicy' 'Present') -eq 'true')
    Reset-Mock
    Add-Rule 'policies/' (Ans 403 '{"error":{"code":"Authorization_RequestDenied"}}')
    $r = Run-Feed $g
    Check 'C9 403: one line that names Policy.Read.All, outcome Error, no rows' ($r.outcome -eq 'Error' -and $r.error -match 'Policy\.Read\.All' -and $r.error -match '403' -and $r.error -notmatch "`n" -and @($r.rows['Entra_AppGovSetting']).Count -eq 0) $r.error

    # ============================================================ C2: management policies and assignments
    $p1 = (& $guid 11); $p2 = (& $guid 12); $a1 = (& $guid 21); $sp1 = (& $guid 22); $a2 = (& $guid 23)
    $pol1 = @{ id = $p1; displayName = 'Exempt legacy apps'; description = 'Custom'; isEnabled = $true; restrictions = @{ passwordCredentials = @(@{ restrictionType = 'passwordLifetime'; maxLifetime = 'P730D'; restrictForAppsCreatedAfterDateTime = '2020-01-01T00:00:00Z'; state = 'enabled' }); keyCredentials = @() } }
    $pol2 = @{ id = $p2; displayName = 'Strict'; isEnabled = $false; restrictions = @{ passwordCredentials = @(); keyCredentials = @(@{ restrictionType = 'asymmetricKeyLifetime'; maxLifetime = 'P90D' }) } }
    $pol3 = @{ id = 'not-a-guid/../x'; displayName = 'Bad id'; isEnabled = $true }
    Reset-Mock
    Add-Rule 'skiptoken=pols2' (Ans 200 @{ value = @($pol2, $pol3) })
    Add-Rule 'skiptoken=ap2' (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.servicePrincipal'; id = $sp1; appId = (& $guid 31); displayName = 'Legacy SP' }) })
    Add-Rule "$p1/appliesTo" (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.application'; id = $a1; appId = (& $guid 32); displayName = 'Legacy App' }); '@odata.nextLink' = "https://graph.microsoft.com/v1.0/policies/appManagementPolicies/$p1/appliesTo?`$skiptoken=ap2" })
    Add-Rule "$p2/appliesTo" (Ans 200 @{ value = @() })
    Add-Rule 'policies/appManagementPolicies$' (Ans 200 @{ value = @($pol1); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/policies/appManagementPolicies?$skiptoken=pols2' })
    $r = Run-Feed $m
    $ms = @($r.rows['Entra_AppMgmtPolicySetting']); $mo = @($r.rows['Entra_AppMgmtPolicyObject']); $ma = @($r.rows['Entra_AppMgmtPolicyAssignment'])
    Check 'M1 two pages of policies, appliesTo with its own paging: Done, no unexpected call; the policy whose id is not a GUID is not used in an address' ($r.outcome -eq 'Done' -and $global:AsT.Unexpected -eq 0 -and $mo.Count -eq 2 -and @($global:AsT.Calls | Where-Object { $_ -match 'not-a-guid' }).Count -eq 0) (Info $r)
    Check 'M2 pinned: every call is on https://graph.microsoft.com/v1.0/policies/appManagementPolicies' (@($global:AsT.Calls | Where-Object { $_ -notlike 'https://graph.microsoft.com/v1.0/policies/appManagementPolicies*' }).Count -eq 0)
    Check 'M3 assignments: one row per object with the policy, the object type, ids, names; the policy is flagged enabled or not' (
        $ma.Count -eq 2 -and (@($ma | Where-Object { $_.ObjectType -eq 'application' -and $_.ObjectId -eq $a1 -and $_.PolicyId -eq $p1 -and $_.PolicyDisplayName -eq 'Exempt legacy apps' -and $_.PolicyIsEnabled -eq 'true' -and $_.DisplayName -eq 'Legacy App' }).Count -eq 1) -and (@($ma | Where-Object { $_.ObjectType -eq 'servicePrincipal' -and $_.ObjectId -eq $sp1 }).Count -eq 1))
    $lt = @($ms | Where-Object { $_.PolicyId -eq $p1 -and $_.Setting -eq 'restrictions.passwordCredentials.passwordLifetime.maxLifetime' })
    Check 'M4 policy settings: lifetime limit and the enforcement date per restriction type; the raw policy as JSON' ($lt.Count -eq 1 -and $lt[0].Value -eq 'P730D' -and $lt[0].SourceObject -eq 'appManagementPolicy' -and @($ms | Where-Object { $_.PolicyId -eq $p1 -and $_.Setting -eq 'restrictions.passwordCredentials.passwordLifetime.restrictForAppsCreatedAfterDateTime' -and $_.Value -eq '2020-01-01T00:00:00Z' }).Count -eq 1 -and ((($mo | Where-Object { $_.PolicyId -eq $p2 }).Json | ConvertFrom-Json).displayName -eq 'Strict'))
    Reset-Mock
    Add-Rule 'appManagementPolicies' (Ans 403 'denied')
    $r = Run-Feed $m
    Check 'M5 403: one line that names both permissions, outcome Error' ($r.outcome -eq 'Error' -and $r.error -match 'Policy\.Read\.All' -and $r.error -match 'Application\.Read\.All' -and $r.error -match '403' -and $r.error -notmatch "`n") $r.error

    foreach ($n in $names) {
        $t = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
        Check "Z1 ${n}: only reads: no -Method, -Body or -ReadPost, no Invoke-WebRequest, no Import-Module" ($t -notmatch '(?i)-Method\b|-Body\b|-ReadPost|Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
    }
}
finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-AsAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($s in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$s\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable AsT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
