# Test-AppFeeds.ps1 - the Graph feeds added to the apps pack: graph-app-credential-signin-activity, graph-app-role-assigned-to, graph-assigned-group-sizes, graph-app-consent-requests,
# graph-publisher-tenants, graph-site-app-grants. Run through Invoke-MggCollectorItem with the real src\lib\Mgg.Http.psm1; Invoke-WebRequest, Invoke-RestMethod and Start-Sleep are faked,
# the answers are shaped like the Microsoft Learn samples. No tenant call is possible. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }
function global:Get-MggTestAnswer([string]$Uri, [string]$Method, $Headers) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method; Consistency = $(if ($Headers) { $Headers['ConsistencyLevel'] }) })
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method) $Headers
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}

$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222' }
$names = 'graph-app-credential-signin-activity', 'graph-app-role-assigned-to', 'graph-assigned-group-sizes', 'graph-app-consent-requests', 'graph-publisher-tenants', 'graph-site-app-grants'
$collectors = @{}
function Run-Item([string]$Name, $Key = $null, [hashtable]$Settings = @{}, $Ctx = $null) {
    $c = $collectors[$Name]
    $item = if ($c.Shape -eq 'visit') { @{ key = $Key; attempt = 1 } } else { $null }
    if (-not $Ctx) { $Ctx = @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings } }
    else { $Ctx['settings'] = $Settings }
    Invoke-MggCollectorItem -Collector $c -Item $item -Context $Ctx
}
function Run-Collector([string]$Name, [scriptblock]$Rules, $Key = $null, [hashtable]$Settings = @{}) { Reset-Mock; & $Rules; Run-Item $Name $Key $Settings }
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }
function G([int]$n) { '{0:x8}-0000-0000-0000-{1:x12}' -f $n, $n }
$cert = $null
try {
$cert = New-SelfSignedCertificate -Subject 'CN=mgg-feeds-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
$one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
Initialize-MggHttp -Config @{
    tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
    auth = @{ tenantId = $tenant.id; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
    connectors = @{ graph = $one; spo = $one; powerbi = $one }
}
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
Check 'H1 all six collectors are accepted by Read-MggCollectorFile' ($collectors.Count -eq 6)
Check 'H2 shapes and keys' ($collectors['graph-app-credential-signin-activity'].Shape -eq 'sweep' -and $collectors['graph-app-consent-requests'].Shape -eq 'sweep' -and
    $collectors['graph-app-role-assigned-to'].Shape -eq 'visit' -and $collectors['graph-app-role-assigned-to'].Keys -match 'Entra_ServicePrincipal_Current' -and
    $collectors['graph-assigned-group-sizes'].Keys -match 'Entra_AppRoleAssignedTo_Current.*PrincipalType' -and
    $collectors['graph-publisher-tenants'].Keys -match 'AppOwnerOrganizationId' -and $collectors['graph-site-app-grants'].Keys -match 'Spo_Site_Current')
Check 'H3 at most 3 indexes per table' (@($names | Where-Object { $c = $collectors[$_]; @($c.Tables | Where-Object { $t = $_; @($c.Indexes | Where-Object { $_.Table -ceq $t }).Count -gt 3 }).Count -gt 0 }).Count -eq 0)
Check 'H4b the site grants header says it is a NEW grant on the Graph resource, distinct from the SharePoint one' ($collectors['graph-site-app-grants'].Permissions -match 'NEW grant' -and $collectors['graph-site-app-grants'].Permissions -match 'SharePoint resource')
Check 'H4 every header names a Graph permission (the one FullControl is the site grants feed, said in its header)' (@($names | Where-Object { $collectors[$_].Permissions -notmatch 'Microsoft Graph [A-Za-z]+\.[A-Za-z.]+' }).Count -eq 0 -and $collectors['graph-site-app-grants'].Permissions -match 'full control of ALL sites')
Check 'H5 every file says VERIFY ON TENANT' (@($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'VERIFY ON TENANT' }).Count -eq 0)
Check 'H6 the beta feed says so in its header' ($collectors['graph-app-credential-signin-activity'].Description -match 'BETA' -and $collectors['graph-app-credential-signin-activity'].Description -match 'not supported')

# ------------------------------------------------------------ 1: credential sign-in activity (beta)
$cred1 = @{ appId = 'f4d9654f-0305-4072-878c-8bf266dfe146'; appObjectId = '6920caa5-1cae-4bc8-bf59-9c0b8495d240'; credentialOrigin = 'application'; expirationDate = '2021-04-01T21:36:48-8:00'
    id = 'ODNmNDUyOTYtZmI4Zi00YWFhLWEzOTktYWM1MTA4NGUwMmI3fGFwcGxpY2F0aW9u'; keyId = '83f45296-fb8f-4aaa-a399-ac51084e02b7'; keyType = 'certificate'; keyUsage = 'sign'
    resourceId = 'a89dc091-a671-4da4-9fcf-3ef06bdf3ac3'; servicePrincipalObjectId = 'cf533854-9fb7-4c01-9c0e-f68922ada8b6'; signInActivity = @{ lastSignInDateTime = '2021-03-18T00:00:00-8:00'; lastSignInRequestId = 'guid1' } }
$cred2 = @{ appId = '09e9da93-c1e8-4000-8b96-1ea6a12acf72'; credentialOrigin = 'servicePrincipal'; expirationDateTime = '2026-05-11T08:36:48Z'; createdDateTime = '2025-05-11T08:36:48Z'; id = 'id-2'; keyId = 'key-2'; keyType = 'clientSecret'; keyUsage = 'verify' }
$cred3 = @{ appId = 'a3'; id = 'id-3'; keyId = 'key-3'; keyType = 'clientSecret'; keyUsage = 'sign'; signInActivity = @{ lastSignInDateTime = '2026-01-02T03:04:05Z' } }
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'skiptoken=2' (Ans 200 @{ value = @($cred3) }); Add-Rule 'appCredentialSignInActivities' (Ans 200 @{ value = @($cred1, $cred2); '@odata.nextLink' = 'https://graph.microsoft.com/beta/reports/appCredentialSignInActivities?$skiptoken=2' }) }
$rows = $r.rows['Entra_AppCredentialSignInActivity']
Check 'CR1 two pages: Done, three rows, two calls, both on the beta address' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and (Calls 'graph.microsoft.com/beta/reports/appCredentialSignInActivities').Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'CR2 values as delivered: key id, kind, usage, origin, ids, last sign-in' ($rows[0]['KeyId'] -eq '83f45296-fb8f-4aaa-a399-ac51084e02b7' -and $rows[0]['KeyType'] -eq 'certificate' -and $rows[0]['KeyUsage'] -eq 'sign' -and $rows[0]['CredentialOrigin'] -eq 'application' -and
    $rows[0]['AppObjectId'] -like '6920caa5*' -and $rows[0]['ServicePrincipalObjectId'] -like 'cf533854*' -and "$($rows[0]['LastSignInDateTime'])" -like '2021-03-18*' -and $rows[0]['LastSignInRequestId'] -eq 'guid1')
Check 'CR3 expiry: the sample name expirationDate and the table name expirationDateTime both land in ExpirationDateTime' ("$($rows[0]['ExpirationDateTime'])" -like '2021-04-01*' -and "$($rows[1]['ExpirationDateTime'])" -like '2026-05-11*' -and "$($rows[1]['CreatedDateTime'])" -like '2025-05-11*')
Check 'CR4 a credential with no sign-in on record keeps an EMPTY last sign-in (not a date, not dropped)' ($rows[1]['KeyId'] -eq 'key-2' -and $null -eq $rows[1]['LastSignInDateTime'] -and $rows[1]['KeyUsage'] -eq 'verify')
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'appCredentialSignInActivities' (Ans 200 @{ value = @($cred3) }) }
Check 'CR5 one row' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppCredentialSignInActivity'].Count -eq 1) (Info $r)
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'appCredentialSignInActivities' (Ans 200 @{ value = @() }) }
Check 'CR6 no rows: Done, nothing landed' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppCredentialSignInActivity'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'appCredentialSignInActivities' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied'; message = 'no' } }) }
Check 'CR7 refused (403): the feed FAILS clearly, names the permission and the licence, lands nothing (not collected is not zero rows)' ($r.outcome -eq 'Fail' -and $r.error -match 'AuditLog\.Read\.All' -and $r.error -match 'P1 or P2' -and $r.error -match 'NOT COLLECTED' -and $r.rows['Entra_AppCredentialSignInActivity'].Count -eq 0) (Info $r)
$bad = @{ appId = 'a'; id = 'x'; keyType = 'certificate' }
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'appCredentialSignInActivities' (Ans 200 @{ value = @($bad) }) }
Check 'CR8 a row without key id: the load fails, the row is not landed' ($r.outcome -eq 'Error' -and $r.error -match "key field 'KeyId'" -and $r.rows['Entra_AppCredentialSignInActivity'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-app-credential-signin-activity' { Add-Rule 'page=2' (Ans 500 'boom'); Add-Rule 'appCredentialSignInActivities' (Ans 200 @{ value = @($cred3); '@odata.nextLink' = 'https://graph.microsoft.com/beta/reports/appCredentialSignInActivities?page=2' }) }
Check 'CR9 second page fails: outcome Error (the load will not be Complete)' ($r.outcome -eq 'Error') (Info $r)

# ------------------------------------------------------------ 2a: who is assigned to an enterprise application
$sp = (G 11)
$asg = @(
    @{ id = 'a1'; deletedDateTime = $null; appRoleId = '00000000-0000-0000-0000-000000000000'; createdDateTime = '2021-02-02T04:22:45.9480566Z'; principalDisplayName = 'MOD Administrator'; principalId = 'cdb555e3-b33e-4fd5-a427-17fadacbdfa7'; principalType = 'User'; resourceDisplayName = 'dxprovisioning-graphapi-client'; resourceId = $sp },
    @{ id = 'a2'; appRoleId = 'r-1'; createdDateTime = '2022-02-02T00:00:00Z'; principalDisplayName = 'Sales'; principalId = 'g-1'; principalType = 'Group'; resourceDisplayName = 'dx'; resourceId = $sp },
    @{ id = 'a3'; appRoleId = 'r-2'; principalDisplayName = 'Other app'; principalId = 'sp-9'; principalType = 'ServicePrincipal'; resourceId = $sp })
$atRules = { Add-Rule 'page=2' (Ans 200 @{ value = @($asg[2]) }); Add-Rule 'appRoleAssignedTo' (Ans 200 @{ value = @($asg[0], $asg[1]); '@odata.nextLink' = "https://graph.microsoft.com/v1.0/servicePrincipals/$sp/appRoleAssignedTo?page=2" }) }
$r = Run-Collector 'graph-app-role-assigned-to' $atRules $sp
$rows = $r.rows['Entra_AppRoleAssignedTo']; $v = $r.rows['Entra_AppRoleAssignedToVisit']
Check 'AT1 two pages, three came back, users and groups landed (a service principal assignee is not, by default)' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and $v[0]['State'] -eq 'Active' -and $v[0]['VisitedCount'] -eq 3 -and $v[0]['AssignmentCount'] -eq 2 -and (Calls 'appRoleAssignedTo').Count -eq 2) (Info $r)
Check 'AT2 values as delivered' ($rows[0]['PrincipalType'] -eq 'User' -and $rows[0]['PrincipalDisplayName'] -eq 'MOD Administrator' -and $rows[0]['AppRoleId'] -eq '00000000-0000-0000-0000-000000000000' -and $rows[0]['ServicePrincipalId'] -eq $sp -and $rows[0]['AssignmentId'] -eq 'a1' -and $rows[1]['PrincipalType'] -eq 'Group' -and $rows[1]['PrincipalId'] -eq 'g-1' -and "$($rows[0]['CreatedDateTime'])" -like '2021-02-02*')
Check 'AT3 the first call asks for a $select' ((Calls 'appRoleAssignedTo')[0].Uri -match '\$select=id,appRoleId,principalId,principalType')
$r = Run-Collector 'graph-app-role-assigned-to' $atRules $sp @{ includeServicePrincipalAssignees = $true }
Check 'AT4 setting includeServicePrincipalAssignees = true: all three landed' ($r.rows['Entra_AppRoleAssignedTo'].Count -eq 3 -and $r.rows['Entra_AppRoleAssignedToVisit'][0]['AssignmentCount'] -eq 3) (Info $r)
$r = Run-Collector 'graph-app-role-assigned-to' { Add-Rule 'appRoleAssignedTo' (Ans 200 @{ value = @() }) } $sp
Check 'AT5 nobody assigned: Active with 0, no assignment rows' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppRoleAssignedTo'].Count -eq 0 -and $r.rows['Entra_AppRoleAssignedToVisit'][0]['State'] -eq 'Active' -and $r.rows['Entra_AppRoleAssignedToVisit'][0]['AssignmentCount'] -eq 0) (Info $r)
$r = Run-Collector 'graph-app-role-assigned-to' { Add-Rule 'appRoleAssignedTo' (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound' } }) } $sp
Check 'AT6 the service principal was deleted meanwhile: NotFound visit row with the error code' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppRoleAssignedToVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Entra_AppRoleAssignedToVisit'][0]['ErrorCode'] -eq 'Request_ResourceNotFound') (Info $r)
$r = Run-Collector 'graph-app-role-assigned-to' { Add-Rule 'appRoleAssignedTo' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) } $sp
Check 'AT7 refused: the item errors (the runner counts three in a row), no rows' ($r.outcome -eq 'Error' -and $r.rows['Entra_AppRoleAssignedTo'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-app-role-assigned-to' { } 'not-a-guid'
Check 'AT8 an item key that is not a guid fails without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$bad = @{ id = ''; principalId = 'p'; principalType = 'User' }
$r = Run-Collector 'graph-app-role-assigned-to' { Add-Rule 'appRoleAssignedTo' (Ans 200 @{ value = @($bad) }) } $sp
Check 'AT9 an assignment without an id: the item fails, nothing landed' ($r.outcome -eq 'Error' -and $r.error -match 'AssignmentId') (Info $r)

# ------------------------------------------------------------ 2b: groups an application is assigned to: size and dynamic
$gA = (G 21); $gB = (G 22); $gC = (G 23)
function Group-Rules {
    Add-Rule "groups/$gA/transitiveMembers" (Ans 200 '893')
    Add-Rule "groups/$gA\?" (Ans 200 @{ id = $gA; displayName = 'Executives'; groupTypes = @('Unified', 'DynamicMembership'); membershipRule = '(user.department -eq "x")'; membershipRuleProcessingState = 'On' })
    Add-Rule "groups/$gB" (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound' } })
    Add-Rule "groups/$gC/transitiveMembers" (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } })
    Add-Rule "groups/$gC\?" (Ans 200 @{ id = $gC; displayName = 'Static'; groupTypes = @(); membershipRule = $null })
}
$r = Run-Collector 'graph-assigned-group-sizes' { Group-Rules } $gA
$g = $r.rows['Entra_AssignedGroup'][0]
Check 'GS1 a dynamic group: count 893 read as a number, IsDynamic true, rule and processing state landed' ($r.outcome -eq 'Done' -and $g['TransitiveMemberCount'] -eq 893 -and $g['IsDynamic'] -eq $true -and $g['MembershipRuleProcessingState'] -eq 'On' -and $g['GroupTypes'] -eq 'Unified,DynamicMembership' -and $r.rows['Entra_AssignedGroupVisit'][0]['State'] -eq 'Active') (Info $r)
$cc = @(Calls 'transitiveMembers/\$count')
Check 'GS2 the count call carries ConsistencyLevel: eventual and uses /$count; the group call has a $select' ($cc.Count -eq 1 -and $cc[0].Consistency -eq 'eventual' -and (Calls "groups/$gA\?")[0].Uri -match '\$select=id,displayName,groupTypes,membershipRule') ($cc | ConvertTo-Json -Compress)
$r = Run-Collector 'graph-assigned-group-sizes' { Group-Rules } $gB
Check 'GS3 a deleted group: NotFound visit row, no group row' ($r.outcome -eq 'Done' -and $r.rows['Entra_AssignedGroup'].Count -eq 0 -and $r.rows['Entra_AssignedGroupVisit'][0]['State'] -eq 'NotFound') (Info $r)
$r = Run-Collector 'graph-assigned-group-sizes' { Group-Rules } $gC
Check 'GS4 the count is refused for one group: the group row lands without a count, the visit says CountRefused with the code' ($r.outcome -eq 'Done' -and $r.rows['Entra_AssignedGroup'][0]['IsDynamic'] -eq $false -and $null -eq $r.rows['Entra_AssignedGroup'][0]['TransitiveMemberCount'] -and $r.rows['Entra_AssignedGroupVisit'][0]['State'] -eq 'CountRefused' -and $r.rows['Entra_AssignedGroupVisit'][0]['ErrorCode'] -eq 'Authorization_RequestDenied' -and $r.rows['Entra_AssignedGroupVisit'][0]['HttpStatus'] -eq 403) (Info $r)
Reset-Mock; Group-Rules
$o = @(Run-Item 'graph-assigned-group-sizes' $gB; Run-Item 'graph-assigned-group-sizes' $gA; Run-Item 'graph-assigned-group-sizes' $gC)
Check 'GS5 several items in a row: one item failing (deleted) and one refused do not stop the others' (@($o | Where-Object { $_.outcome -eq 'Done' }).Count -eq 3 -and $o[1].rows['Entra_AssignedGroup'][0]['TransitiveMemberCount'] -eq 893)
$r = Run-Collector 'graph-assigned-group-sizes' { Add-Rule "groups/$gA/transitiveMembers" (Ans 200 '0'); Add-Rule "groups/$gA\?" (Ans 200 @{ id = $gA; displayName = 'Empty'; groupTypes = @() }) } $gA
Check 'GS6 an empty group: count 0 (a zero is a value, not an empty cell)' ($r.rows['Entra_AssignedGroup'][0]['TransitiveMemberCount'] -eq 0 -and $r.rows['Entra_AssignedGroup'][0]['IsDynamic'] -eq $false)

# ------------------------------------------------------------ 3: admin consent requests
$req1 = '7322e5f3-0f15-4eb8-9e82-2029e8622f5d'; $req2 = 'req-2'; $req3 = 'req-3'
$uq1 = @{ id = 'acef2660-d194-4943-b927-4fe4fb5cb7e3'; reason = 'I need access'; status = 'Completed'; createdDateTime = '2019-10-18T19:07:19.7374554Z'
    createdBy = @{ user = @{ id = 'db60ab61'; displayName = 'Alex Wilber'; userPrincipalName = 'AlexW@contoso.com'; mail = 'AlexW@contoso.com' } }
    approval = @{ id = 'acef2660'; stages = @(@{ id = 's0'; status = 'Completed'; reviewResult = 'Denied'; reviewedDateTime = '2019-10-18T20:00:00Z' }, @{ id = 'f5a4'; displayName = $null; reviewedDateTime = '2019-10-19T04:12:09.633Z'; reviewResult = 'Approve'; status = 'Completed'; assignedToMe = $true; justification = 'Admin consent granted.'; reviewedBy = @{ id = '00000001-0000-0000-c000-000000000000'; displayName = ''; userPrincipalName = ''; mail = '' } }) }
    approvalId = 'acef2660'; completedDateTime = $null; customData = $null }
$uq2 = @{ id = 'uq-2'; reason = 'please'; status = 'InProgress'; createdDateTime = '2026-12-01T00:00:00Z'; createdBy = @{ user = @{ id = 'u2'; userPrincipalName = 'b@contoso.com' } }; approval = @{ id = 'uq-2'; stages = @() }; approvalId = 'uq-2' }
$scopes = @(@{ displayName = 'AccessReview.Read.All' }, @{ displayName = 'openid' }, @{ displayName = 'profile' })
function Consent-Rules {
    Add-Rule "$req3/userConsentRequests" (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound' } })
    Add-Rule "$req1/userConsentRequests" (Ans 200 @{ value = @($uq1, $uq2) })
    Add-Rule "$req2/userConsentRequests" (Ans 200 @{ value = @() })
    Add-Rule 'appConsentRequests\?page=2' (Ans 200 @{ value = @(@{ id = $req2; appId = 'app-2'; appDisplayName = 'Second'; pendingScopes = @() }, @{ id = $req3; appId = 'app-3'; appDisplayName = 'Gone'; pendingScopes = @() }) })
    Add-Rule 'appConsentRequests\?\$select' (Ans 200 @{ '@odata.count' = 1; value = @(@{ id = $req1; appId = 'de8bc8b5-d9f9-48b1-a8ad-b748da725064'; appDisplayName = 'Graph Explorer'; pendingScopes = $scopes; 'userConsentRequests@odata.context' = 'x'; userConsentRequests = @() }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/identityGovernance/appConsent/appConsentRequests?page=2' })
}
$r = Run-Collector 'graph-app-consent-requests' { Consent-Rules }
$q = $r.rows['Entra_AppConsentRequest']; $u = $r.rows['Entra_AppConsentUserRequest']
Check 'CC1 two pages of requests, a request that vanished (404) is skipped: two request rows, two user rows' ($r.outcome -eq 'Done' -and $q.Count -eq 2 -and $u.Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'CC2 request: app, scope names joined, counts' ($q[0]['AppDisplayName'] -eq 'Graph Explorer' -and $q[0]['PendingScopes'] -eq 'AccessReview.Read.All openid profile' -and $q[0]['PendingScopeCount'] -eq 3 -and $q[0]['UserRequestCount'] -eq 2 -and $q[1]['PendingScopeCount'] -eq 0 -and $q[1]['UserRequestCount'] -eq 0)
Check 'CC3 user request: id, status, created time, last approval stage count, stage status, review result and time (no person, no free text)' ($u[0]['AppConsentRequestId'] -eq $req1 -and $u[0]['Id'] -like 'acef2660*' -and $u[0]['Status'] -eq 'Completed' -and "$($u[0]['CreatedDateTime'])" -like '2019-10-18*' -and $u[0]['ApprovalStageCount'] -eq 2 -and $u[0]['StageStatus'] -eq 'Completed' -and $u[0]['StageReviewResult'] -eq 'Approve' -and "$($u[0]['StageReviewedDateTime'])" -like '2019-10-19*') ($u[0] | ConvertTo-Json -Compress)
$allText = (@($q) + @($u) | ForEach-Object { $_ | ConvertTo-Json -Depth 5 -Compress }) -join ' '
$allCols = @(@($q) + @($u) | ForEach-Object { @($_.Keys) } | Select-Object -Unique)
Check 'CC3b PRIVACY: a fake with requester and reviewer identities, reasons and justifications lands none of those values in any column, and no such column exists' (
    @('Alex Wilber', 'AlexW@contoso.com', 'db60ab61', 'I need access', 'Admin consent granted.', '00000001-0000-0000-c000-000000000000', 'please', 'b@contoso.com', 'u2') | Where-Object { $allText.Contains($_) } | ForEach-Object { $_ } | Measure-Object | ForEach-Object { $_.Count -eq 0 }) ($allText)
Check 'CC3c PRIVACY: no column of the two tables names a person or free text (CreatedBy*, Reviewed*, Reason, Justification)' (@($allCols | Where-Object { $_ -match '^(CreatedBy|StageReviewedBy|Reason|StageJustification|Justification)' }).Count -eq 0 -and $allCols.Count -gt 0) ($allCols -join ',')
Check 'CC3d PRIVACY: the landing declaration of the two tables has none either' (([IO.File]::ReadAllLines((Join-Path $root 'reports\apps\landing-tables.txt')) | Where-Object { $_ -match '^Entra_AppConsent' } | Where-Object { $_ -match 'CreatedBy|ReviewedBy|Reason|Justification' }).Count -eq 0)
Check 'CC4 a user request with no stages: stage columns empty, count 0' ($u[1]['ApprovalStageCount'] -eq 0 -and $null -eq $u[1]['StageStatus'] -and $u[1]['Status'] -eq 'InProgress')
Check 'CC5 the request list asks for a $select, the user list is read per request' ((Calls 'appConsentRequests\?\$select=id,appId,appDisplayName,pendingScopes').Count -eq 1 -and (Calls 'userConsentRequests').Count -eq 3)
$r = Run-Collector 'graph-app-consent-requests' { Add-Rule 'appConsentRequests' (Ans 200 @{ value = @() }) }
Check 'CC6 no requests: Done, nothing landed' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppConsentRequest'].Count -eq 0 -and $r.rows['Entra_AppConsentUserRequest'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-app-consent-requests' { Add-Rule 'appConsentRequests' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) }
Check 'CC7 refused: the feed fails clearly (ConsentRequest.Read.All, not collected), nothing landed' ($r.outcome -eq 'Fail' -and $r.error -match 'ConsentRequest\.Read\.All' -and $r.error -match 'NOT COLLECTED' -and $r.rows['Entra_AppConsentRequest'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-app-consent-requests' { Add-Rule 'userConsentRequests' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }); Add-Rule 'appConsentRequests\?' (Ans 200 @{ value = @(@{ id = $req1; appId = 'a'; pendingScopes = @() }) }) }
Check 'CC8 the user request list refused: also a clear failure' ($r.outcome -eq 'Fail' -and $r.error -match 'NOT COLLECTED') (Info $r)

# ------------------------------------------------------------ 4: publisher tenant names
$tA = (G 31); $tB = (G 32); $tC = (G 33); $tD = (G 34)
function Tenant-Rules {
    Add-Rule "tenantId='$tA'" (Ans 200 @{ '@odata.context' = 'x'; tenantId = $tA; federationBrandName = $null; displayName = 'Contoso, Ltd'; defaultDomainName = 'contoso.com' })
    Add-Rule "tenantId='$tB'" (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound'; message = 'x' } })
    Add-Rule "tenantId='$tC'" (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } })
    Add-Rule "tenantId='$tD'" (Ans 200 @{ tenantId = $tD; displayName = 'Fabrikam'; defaultDomainName = 'fabrikam.com'; federationBrandName = 'Fab' })
}
Reset-Mock; Tenant-Rules
$o = @(Run-Item 'graph-publisher-tenants' $tA; Run-Item 'graph-publisher-tenants' $tB; Run-Item 'graph-publisher-tenants' $tC; Run-Item 'graph-publisher-tenants' $tD)
Check 'PT1 four tenant ids: all four items Done, one call each' (@($o | Where-Object { $_.outcome -eq 'Done' }).Count -eq 4 -and $global:MggT.Calls.Count -eq 4 -and $global:MggT.Unexpected -eq 0) (($o | ForEach-Object { $_.outcome + ':' + $_.error }) -join ' | ')
Check 'PT2 name and default domain of the tenants that answered' ($o[0].rows['Entra_PublisherTenant'][0]['DisplayName'] -eq 'Contoso, Ltd' -and $o[0].rows['Entra_PublisherTenant'][0]['DefaultDomainName'] -eq 'contoso.com' -and $o[3].rows['Entra_PublisherTenant'][0]['FederationBrandName'] -eq 'Fab' -and $o[0].rows['Entra_PublisherTenantVisit'][0]['State'] -eq 'Active')
Check 'PT3 an unknown tenant is NotFound and a refused one is Refused, each with status and code, no name row; the others are not affected' ($o[1].rows['Entra_PublisherTenantVisit'][0]['State'] -eq 'NotFound' -and $o[1].rows['Entra_PublisherTenantVisit'][0]['ErrorCode'] -eq 'Request_ResourceNotFound' -and $o[1].rows['Entra_PublisherTenant'].Count -eq 0 -and $o[2].rows['Entra_PublisherTenantVisit'][0]['State'] -eq 'Refused' -and $o[2].rows['Entra_PublisherTenantVisit'][0]['HttpStatus'] -eq 403)
Check 'PT4 the call is the documented function on v1.0' ((Calls 'v1\.0/tenantRelationships/findTenantInformationByTenantId\(tenantId=').Count -eq 4)
$r = Run-Collector 'graph-publisher-tenants' { } $tenant.id
Check 'PT5 the tenant itself: State OwnTenant, no call' ($r.outcome -eq 'Done' -and $r.rows['Entra_PublisherTenantVisit'][0]['State'] -eq 'OwnTenant' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-publisher-tenants' { Add-Rule 'findTenantInformationByTenantId' (Ans 500 'boom') } $tA
Check 'PT6 a server error is an error of the item (retried), not a recorded answer' ($r.outcome -in 'Error', 'Retry') (Info $r)
$r = Run-Collector 'graph-publisher-tenants' { } 'nope'
Check 'PT7 a key that is not a tenant id fails without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
Check 'PT8 the cadence is a long one (30 days)' ($collectors['graph-publisher-tenants'].CadenceMinutes -ge 43200)

# ------------------------------------------------------------ 7: per-site application grants (optional)
$sA = (G 41); $sB = (G 42); $sC = (G 43); $sD = (G 44); $sE = (G 45)
function Site-Answer($id) { @{ id = "contoso.sharepoint.com,$id,$(G 99)"; webUrl = "https://contoso.sharepoint.com/sites/$id" } }
function Site-Rules {
    Add-Rule "sites/$sA/permissions" (Ans 200 @{ value = @(
        @{ id = '1'; roles = @('read'); grantedToIdentities = @(@{ application = @{ id = 'app-1'; displayName = 'Contoso Time Manager App' } }); grantedToIdentitiesV2 = @(@{ application = @{ id = 'app-1'; displayName = 'Contoso Time Manager App' } }) },
        @{ id = '2'; roles = @('write', 'owner'); grantedToIdentities = @(@{ application = @{ id = 'app-2'; displayName = 'Fabrikam Dashboard App' } }) }) })
    Add-Rule "sites/$sA\?" (Ans 200 (Site-Answer $sA))
    Add-Rule "sites/$sB/permissions" (Ans 200 @{ value = @() })
    Add-Rule "sites/$sB\?" (Ans 200 (Site-Answer $sB))
    Add-Rule "sites/$sC\?" (Ans 200 (Site-Answer (G 77)))
    Add-Rule "sites/$sD\?" (Ans 404 @{ error = @{ code = 'itemNotFound' } })
    Add-Rule "sites/$sE/permissions" (Ans 403 @{ error = @{ code = 'accessDenied' } })
    Add-Rule "sites/$sE\?" (Ans 200 (Site-Answer $sE))
}
$on = @{ enabled = $true }
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sA
Check 'SG1 OFF BY DEFAULT: without the setting no call is made and nothing is written' ($r.outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 0 -and $r.rows['Spo_SiteAppGrant'].Count -eq 0 -and $r.rows['Spo_SiteAppGrantVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sA $on
$gr = $r.rows['Spo_SiteAppGrant']
Check 'SG2 grants found: two grants, roles, application id and display name as returned (V2 first, the old property as fallback), state Grants with the count' ($r.outcome -eq 'Done' -and $gr.Count -eq 2 -and $gr[0]['AppId'] -eq 'app-1' -and $gr[0]['AppDisplayName'] -eq 'Contoso Time Manager App' -and $gr[0]['Roles'] -eq 'read' -and $gr[1]['Roles'] -eq 'write,owner' -and $gr[1]['AppId'] -eq 'app-2' -and $gr[0]['SiteId'] -eq $sA -and $gr[0]['GrantId'] -eq '1' -and $r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'Grants' -and $r.rows['Spo_SiteAppGrantVisit'][0]['GrantCount'] -eq 2) (Info $r)
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sB $on
Check 'SG3 no grants: state NoGrants, count 0, no grant rows' ($r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'NoGrants' -and $r.rows['Spo_SiteAppGrantVisit'][0]['GrantCount'] -eq 0 -and $r.rows['Spo_SiteAppGrant'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sC $on
Check 'SG4 the site that answers is another site (a redirect stub): state Moved, its own outcome, permissions NOT read' ($r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'Moved' -and (Calls 'permissions').Count -eq 0 -and $r.rows['Spo_SiteAppGrant'].Count -eq 0) (Info $r)
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sD $on
Check 'SG5 site not found: state NotFound' ($r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Spo_SiteAppGrantVisit'][0]['HttpStatus'] -eq 404)
$r = Run-Collector 'graph-site-app-grants' { Site-Rules } $sE $on
Check 'SG6 refused on the permissions read: state Refused with status and code, for this site only' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'Refused' -and $r.rows['Spo_SiteAppGrantVisit'][0]['HttpStatus'] -eq 403 -and $r.rows['Spo_SiteAppGrantVisit'][0]['ErrorCode'] -eq 'accessDenied') (Info $r)
Reset-Mock; Site-Rules
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = $on }
$o = @($sE, $sA, $sD, $sB | ForEach-Object { Run-Item 'graph-site-app-grants' $_ $on $ctx })
Check 'SG7 one refused and one missing site in a row of items do not stop the others' (@($o | Where-Object { $_.outcome -eq 'Done' }).Count -eq 4 -and $o[1].rows['Spo_SiteAppGrant'].Count -eq 2)
$r = Run-Collector 'graph-site-app-grants' { Add-Rule "sites/$sA\?" (Ans 200 (Site-Answer $sA)); Add-Rule "sites/$sA/permissions" (Ans 200 @{ value = @(@{ id = '9'; roles = @('read'); grantedToIdentitiesV2 = @(@{ user = @{ id = 'u1'; displayName = 'U' } }) }) }) } $sA $on
Check 'SG8 a grant to something that is not an application is landed with empty application columns' ($r.rows['Spo_SiteAppGrant'].Count -eq 1 -and $null -eq $r.rows['Spo_SiteAppGrant'][0]['AppId'] -and $r.rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'Grants')
# the stop rule: after at least minItemsForStop items the share of failed ones above maxFailedPercent ends the pass
Reset-Mock; Add-Rule 'sites/' (Ans 404 @{ error = @{ code = 'itemNotFound' } })
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = @{ enabled = $true } }
$out = @(1..51 | ForEach-Object { Run-Item 'graph-site-app-grants' (G (1000 + $_)) @{ enabled = $true } $ctx })
Check 'SG9 default 5 percent after 50 items: the 50th failed item trips the stop, the 51st is a Retry far beyond the wait limit and makes no call' (@($out[0..49] | Where-Object { $_.outcome -eq 'Done' }).Count -eq 50 -and $out[50].outcome -eq 'Retry' -and $out[50].retryAfterSec -ge 3600 -and (Calls 'sites/').Count -eq 50) "last=$($out[50].outcome) calls=$((Calls 'sites/').Count)"
Reset-Mock; Add-Rule 'sites/' (Ans 404 @{ error = @{ code = 'itemNotFound' } })
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = @{} }
$st = @{ enabled = $true; minItemsForStop = 4; maxFailedPercent = 50 }
$out = @(1..6 | ForEach-Object { Run-Item 'graph-site-app-grants' (G (2000 + $_)) $st $ctx })
Check 'SG10 the two limits are settings: minItemsForStop 4 and maxFailedPercent 50 stop the pass after the 4th failed item' ($out[3].outcome -eq 'Done' -and $out[4].outcome -eq 'Retry')
Reset-Mock; Site-Rules
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = @{} }
$out = @($sA, $sB, $sA, $sB, $sD, $sB | ForEach-Object { Run-Item 'graph-site-app-grants' $_ $st $ctx })
Check 'SG11 a pass with few failures (1 of 6) is not stopped' (@($out | Where-Object { $_.outcome -eq 'Done' }).Count -eq 6)
# the gate: only when an application holds Sites.Selected
$graphSp = (G 500); $roleSel = (G 501)
function Gate-Rules([bool]$Held) {
    Add-Rule 'appRoleAssignedTo' (Ans 200 @{ value = @(@{ id = 'x'; appRoleId = $(if ($Held) { $roleSel } else { (G 502) }); principalId = 'p' }) })
    Add-Rule "servicePrincipals\(appId='00000003-0000-0000-c000-000000000000'\)" (Ans 200 @{ id = $graphSp; appRoles = @(@{ id = (G 502); value = 'Mail.Read' }, @{ id = $roleSel; value = 'Sites.Selected' }) })
    Site-Rules
}
Reset-Mock; Gate-Rules $false
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = @{} }
$gate = @{ enabled = $true; onlyWhenSelectedSitesHeld = $true }
$out = @($sA, $sB | ForEach-Object { Run-Item 'graph-site-app-grants' $_ $gate $ctx })
Check 'SG12 gate on and nobody holds Sites.Selected: state SkippedNoHolder, no site call, the holder is read ONCE for the pass' ($out[0].rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'SkippedNoHolder' -and $out[1].rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'SkippedNoHolder' -and (Calls 'sites/\w{8}-0000').Count -eq 0 -and (Calls "appId='0000").Count -eq 1)
Reset-Mock; Gate-Rules $true
$ctx = @{ tenant = $tenant; feed = 'graph-site-app-grants'; loadId = 1; settings = @{} }
$out = @($sA | ForEach-Object { Run-Item 'graph-site-app-grants' $_ $gate $ctx })
Check 'SG13 gate on and an application holds Sites.Selected: the site is read' ($out[0].rows['Spo_SiteAppGrantVisit'][0]['State'] -eq 'Grants')
$r = Run-Collector 'graph-site-app-grants' { } 'x' $on
Check 'SG14 a key that is not a site collection id fails without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
Check 'SG15 the header says what the read needs and what it does not show' ($collectors['graph-site-app-grants'].Description -match 'full control' -and $collectors['graph-site-app-grants'].Description -match 'list, folder or item are NOT shown' -and $collectors['graph-site-app-grants'].Permissions -match 'Sites\.FullControl\.All')

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
