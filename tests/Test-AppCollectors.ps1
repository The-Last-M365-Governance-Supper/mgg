# Test-AppCollectors.ps1 - the eight collectors of the apps report, run through Invoke-MggCollectorItem with captured rows, in the harness of Test-Collectors.ps1.
# No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced. Exit code = number of failures.
# Get-MggAll, ConvertFrom-MggSpoName, Stop-MggItem and Get-MggOutcome are global stand-ins over the same scripted
# answers. Exit code = number of failures.
param([switch]$StandIns)
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
$real = (Test-Path $httpModule) -and -not $StandIns
$cert = $null

# ------------------------------------------------------------ scripted answers (shared by both modes)
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0; Events = [System.Collections.Generic.List[string]]::new() }

function global:Get-MggTestAnswer([string]$Uri, [string]$Method) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method }); $c.Events.Add("call $Uri")
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Events.Clear(); $c.Unexpected = 0; if ($real) { Reset-MggHttpState } }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }

if ($real) {
    Write-Host 'NOTE  using the real src\lib\Mgg.Http.psm1; Invoke-WebRequest / Invoke-RestMethod / Start-Sleep are faked'
    Import-Module $httpModule -Force -DisableNameChecking
    function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
    function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
    function global:Invoke-WebRequest {
        param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
        $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method)
        [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
    }
}
else {
    Write-Host 'NOTE  stand-ins for Invoke-MggApi / Get-MggAll / ConvertFrom-MggSpoName / Stop-MggItem / Get-MggOutcome (Mgg.Http.psm1 not used)'
    Remove-Module Mgg.Http -ErrorAction SilentlyContinue
    function global:Stop-MggItem {
        param([string]$Fail, [switch]$Retry, [int]$AfterSec = 0, [Parameter(Position = 0)][string]$Message)
        $ex = [Exception]::new($(if ($Retry) { $Message } elseif ($Fail) { $Fail } else { $Message }))
        $ex.Data['MggStop'] = $(if ($Retry) { 'Retry' } else { 'Fail' }); $ex.Data['AfterSec'] = $AfterSec
        throw $ex
    }
    function global:Get-MggOutcome {
        param($ErrorRecord)
        $ex = $ErrorRecord.Exception
        while ($ex.InnerException -and -not $ex.Data['MggStop'] -and -not $ex.Data['MggHttp']) { $ex = $ex.InnerException }
        if ($ex.Data['MggStop'] -eq 'Fail')       { return @{ outcome = 'Fail'; error = $ex.Message; retryAfterSec = $null } }
        if ($ex.Data['MggStop'] -eq 'Retry')      { return @{ outcome = 'Retry'; error = $ex.Message; retryAfterSec = $ex.Data['AfterSec'] } }
        if ($ex.Data['MggHttp'] -eq 'Throttled')  { return @{ outcome = 'Retry'; error = $ex.Message; retryAfterSec = $ex.Data['AfterSec'] } }
        if ($ex.Data['MggHttp'] -eq 'Terminal')   { return @{ outcome = 'Fail'; error = $ex.Message; retryAfterSec = $null } }
        @{ outcome = 'Error'; error = $ex.Message; retryAfterSec = $null }
    }
    function global:ConvertFrom-MggSpoName {
        param([string]$Name)
        if ($Name.StartsWith('OData_')) { $Name = $Name.Substring(6) }
        [regex]::Replace($Name, '_x([0-9a-fA-F]{4})_', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    }
    function global:Invoke-MggApi {
        param([string]$Connector, [string]$Uri, [string]$SiteUrl, [string]$Method = 'GET', $Body, $Headers, [int[]]$AllowStatus, [switch]$ReadPost)
        $base = @{ graph = 'https://graph.microsoft.com/v1.0'; powerbi = 'https://api.powerbi.com/v1.0/myorg' }[$Connector]
        if (-not $base) { $base = $SiteUrl }
        $url = if ($Uri -match '^https://') { $Uri } else { $base.TrimEnd('/') + '/' + $Uri.TrimStart('/') }
        $a = Get-MggTestAnswer $url $Method
        if (($a.Status -ge 200 -and $a.Status -lt 300) -or $AllowStatus -contains $a.Status) {
            $parsed = $null
            if ($a.Content) { try { $parsed = $a.Content | ConvertFrom-MggJsonText -AsHashtable -Depth 50 } catch { $parsed = $null } }
            return @{ Status = $a.Status; Body = $parsed; Raw = $a.Content; Headers = $a.Headers; Url = $url }
        }
        $ex = [Exception]::new("$Connector $($a.Status) $Method $url")
        $ex.Data['MggHttp'] = $(if ($a.Status -eq 429) { 'Throttled' } elseif ($a.Status -in 401, 403) { 'Denied' } elseif ($a.Status -ge 500) { 'Transient' } else { 'Terminal' })
        $ex.Data['AfterSec'] = [int]$a.Headers['Retry-After']
        throw $ex
    }
    function global:Get-MggAll {
        param([string]$Connector, [string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage)
        $linkName = if ($Connector -eq 'spo') { 'odata.nextLink' } else { '@odata.nextLink' }
        $all = [System.Collections.Generic.List[object]]::new(); $count = 0; $next = $Uri
        while ($next) {
            $r = Invoke-MggApi -Connector $Connector -Uri $next -SiteUrl $SiteUrl
            $values = @(if ($r.Body) { $r.Body['value'] }) | Where-Object { $null -ne $_ }
            $values = @($values); $count += $values.Count
            if ($OnPage) { $null = & $OnPage $values } else { $all.AddRange($values) }
            $next = if ($r.Body) { [string]$r.Body[$linkName] }
        }
        if ($OnPage) { return $count }
        , $all.ToArray()
    }
    . (Join-Path $PSScriptRoot 'PagingFake.ps1')      # Invoke-MggPaged / Get-MggAll: the module's real paging code over this test's own Invoke-MggApi
}

# ------------------------------------------------------------ helpers
# ------------------------------------------------------------ helpers
$names = 'graph-applications', 'graph-application-owners', 'graph-service-principals', 'graph-service-principal-owners', 'graph-app-role-assignments', 'graph-oauth2-grants', 'graph-directory-role-assignments', 'graph-app-signin-activity'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$app1 = 'aaaaaaaa-0000-0000-0000-000000000001'; $app2 = 'aaaaaaaa-0000-0000-0000-000000000002'
$sp1  = 'bbbbbbbb-0000-0000-0000-000000000001'; $sp2  = 'bbbbbbbb-0000-0000-0000-000000000002'

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $spo, [scriptblock]$OnFlush, [int]$FlushAt = 500, [hashtable]$Settings = @{}) {
    Reset-Mock
    & $Rules
    $c = $collectors[$Name]
    $item = if ($c.Shape -eq 'visit') { @{ key = $Key; attempt = 1 } } else { $null }
    $ctx = @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings }
    $a = @{ Collector = $c; Item = $item; Context = $ctx; FlushAt = $FlushAt }
    if ($OnFlush) { $a['OnFlush'] = $OnFlush }
    Invoke-MggCollectorItem @a
}
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }

try {

if ($real) {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-collectors-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{
        tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = $tenant.id; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one }
    }
}
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
Check 'H1 all eight collectors are accepted by Read-MggCollectorFile' ($collectors.Count -eq 8)
Check 'H1 shapes: sweeps for the lists, visits for the per-object calls' ($collectors['graph-applications'].Shape -eq 'sweep' -and $collectors['graph-service-principals'].Shape -eq 'sweep' -and $collectors['graph-oauth2-grants'].Shape -eq 'sweep' -and
    $collectors['graph-directory-role-assignments'].Shape -eq 'sweep' -and $collectors['graph-app-signin-activity'].Shape -eq 'sweep' -and
    $collectors['graph-application-owners'].Shape -eq 'visit' -and $collectors['graph-service-principal-owners'].Shape -eq 'visit' -and $collectors['graph-app-role-assignments'].Shape -eq 'visit')
Check 'H1 the visits read the _Current views of the sweeps' ($collectors['graph-application-owners'].Keys -match 'Entra_Application_Current' -and $collectors['graph-service-principal-owners'].Keys -match 'Entra_ServicePrincipal_Current' -and $collectors['graph-app-role-assignments'].Keys -match 'Entra_ServicePrincipal_Current')
$bad = @($names | Where-Object { $collectors[$_].Permissions -notmatch 'Microsoft Graph [A-Za-z]+\.[A-Za-z.]+' })
Check 'H2 every permissions: header names a Microsoft Graph permission' ($bad.Count -eq 0) ($bad -join ',')
Check 'H2 permissions are read-only ones (a ReadWrite is only named as not needed)' (@($names | Where-Object { $collectors[$_].Permissions -match 'ReadWrite' -and $collectors[$_].Permissions -notmatch 'is a write permission' }).Count -eq 0)
$ixBad = @($names | Where-Object { $collectors[$_].Indexes.Count -lt 1 })
Check 'H3 every collector declares join-key indexes' ($ixBad.Count -eq 0) ($ixBad -join ',')

# ------------------------------------------------------------ A: graph-applications
$cert1 = @{ keyId = 'k-cert-1'; displayName = 'cert one'; type = 'AsymmetricX509Cert'; usage = 'Verify'; startDateTime = '2026-01-01T00:00:00Z'; endDateTime = '2027-01-01T00:00:00Z'; customKeyIdentifier = 'AABBCC'; key = 'MIICERT' }
$appPage1 = @{
    value = @(
        @{ id = $app1; appId = 'a1a1a1a1-0000-0000-0000-000000000001'; displayName = 'Contoso Portal'; createdDateTime = '2024-02-03T04:05:06Z'; signInAudience = 'AzureADMyOrg'; publisherDomain = 'contoso.com'
           verifiedPublisher = @{ displayName = 'Contoso Ltd'; verifiedPublisherId = '1234567'; addedDateTime = '2025-01-01T00:00:00Z' }
           identifierUris = @('api://contoso-portal'); tags = @('HideApp'); notes = 'n'; description = 'd'; disabledByMicrosoftStatus = $null; isFallbackPublicClient = $false
           passwordCredentials = @(
               @{ keyId = 'k-pw-1'; displayName = 'prod secret'; hint = 'abc'; startDateTime = '2025-01-01T00:00:00Z'; endDateTime = '2026-12-31T00:00:00Z'; secretText = 'SECRET' },
               @{ keyId = 'k-pw-2'; displayName = 'old'; hint = 'xyz'; startDateTime = '2023-01-01T00:00:00Z'; endDateTime = '2024-01-01T00:00:00Z'; secretText = 'SECRET' })
           keyCredentials = @($cert1)
           requiredResourceAccess = @(
               @{ resourceAppId = '00000003-0000-0000-c000-000000000000'; resourceAccess = @(@{ id = 'p-1'; type = 'Role' }, @{ id = 'p-2'; type = 'Scope' }) },
               @{ resourceAppId = '00000002-0000-0ff1-ce00-000000000000'; resourceAccess = @(@{ id = 'p-3'; type = 'Role' }) })
           web = @{ redirectUris = @('https://portal.contoso.com/signin', 'https://portal.contoso.com/alt'); implicitGrantSettings = @{ enableAccessTokenIssuance = $true; enableIdTokenIssuance = $false } }
           spa = @{ redirectUris = @('https://spa.contoso.com/') }
           publicClient = @{ redirectUris = @('http://localhost') }
           servicePrincipalLockConfiguration = @{ isEnabled = $true; allProperties = $false; credentialsWithUsageVerify = $true; credentialsWithUsageSign = $false; tokenEncryptionKeyId = $false } },
        @{ id = $app2; appId = 'a1a1a1a1-0000-0000-0000-000000000002'; displayName = 'Contoso Bare' })
    '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/applications?page=2' }
$appPage2 = @{ value = @(@{ id = 'aaaaaaaa-0000-0000-0000-000000000003'; appId = 'a1a1a1a1-0000-0000-0000-000000000003'; displayName = 'Contoso Third'; '@odata.type' = '#microsoft.graph.application' }) }
$appRules = { Add-Rule 'v1\.0/applications\?page=2' (Ans 200 $appPage2); Add-Rule 'v1\.0/applications\?' (Ans 200 $appPage1) }
$r = Run-Collector 'graph-applications' $appRules
$ap = $r.rows['Entra_Application']
Check 'A1 applications: Done, three applications over two pages, no unexpected call' ($r.outcome -eq 'Done' -and $ap.Count -eq 3 -and $global:MggT.Unexpected -eq 0 -and (Calls '/applications').Count -eq 2) (Info $r)
$first = (Calls '/applications')[0].Uri
Check 'A1 first call: /applications with $select (credentials, requiredResourceAccess, web, spa, publicClient) and $top=999' ($first -match '\$top=999' -and $first -match 'passwordCredentials' -and $first -match 'keyCredentials' -and $first -match 'requiredResourceAccess' -and $first -match 'publicClient' -and $first -notmatch 'owners') $first
Check 'A1 application values' ($ap[0]['Id'] -eq $app1 -and $ap[0]['AppId'] -like 'a1a1a1a1*001' -and $ap[0]['DisplayName'] -eq 'Contoso Portal' -and $ap[0]['SignInAudience'] -eq 'AzureADMyOrg' -and $ap[0]['PublisherDomain'] -eq 'contoso.com' -and
    $ap[0]['VerifiedPublisherName'] -eq 'Contoso Ltd' -and $ap[0]['PasswordCount'] -eq 2 -and $ap[0]['KeyCount'] -eq 1 -and $ap[0]['PermissionCount'] -eq 3 -and $ap[0]['ImplicitGrantAccessToken'] -eq $true -and $ap[0]['ImplicitGrantIdToken'] -eq $false -and "$($ap[0]['CreatedDateTime'])" -like '2024-02-03*') ($ap[0] | ConvertTo-Json -Compress)
Check 'A1 an application with nothing else still has counts of 0 and empty columns' ($ap[1]['PasswordCount'] -eq 0 -and $ap[1]['KeyCount'] -eq 0 -and $ap[1]['PermissionCount'] -eq 0 -and $null -eq $ap[1]['PublisherDomain'] -and $ap[2]['ODataType'] -eq '#microsoft.graph.application')
$pw = $r.rows['Entra_ApplicationPassword']
Check 'A2 two password credentials: key id, name, hint, start, end, and the application ids' ($pw.Count -eq 2 -and $pw[0]['KeyId'] -eq 'k-pw-1' -and $pw[0]['DisplayName'] -eq 'prod secret' -and $pw[0]['Hint'] -eq 'abc' -and $pw[0]['ApplicationId'] -eq $app1 -and $pw[0]['AppId'] -like 'a1a1a1a1*001' -and "$($pw[1]['EndDateTime'])" -like '2024-01-01*' -and "$($pw[0]['StartDateTime'])" -like '2025-01-01*')
$ky = $r.rows['Entra_ApplicationKey']
Check 'A3 key credential: id, name, type, usage, dates, thumbprint (customKeyIdentifier)' ($ky.Count -eq 1 -and $ky[0]['KeyId'] -eq 'k-cert-1' -and $ky[0]['Type'] -eq 'AsymmetricX509Cert' -and $ky[0]['Usage'] -eq 'Verify' -and $ky[0]['CustomKeyIdentifier'] -eq 'AABBCC' -and "$($ky[0]['EndDateTime'])" -like '2027-01-01*')
Check 'A7 notes: landed as returned; an application with none lands an empty text (so that a missing value means not collected)' ($ap[0]['Notes'] -eq 'n' -and $ap[1]['Notes'] -eq '' -and $ap[1].Contains('Notes'))
Check 'A8 the lock on the credentials of the service principals: asked for in the $select (a property of the application, no new permission) and landed as 0 / 1 per flag; an application with none lands 0 (off), so a missing value reads as not collected' ($first -match 'servicePrincipalLockConfiguration' -and $ap[0]['SpLockEnabled'] -eq 1 -and $ap[0]['SpLockAllProperties'] -eq 0 -and $ap[0]['SpLockCredentialsVerify'] -eq 1 -and $ap[0]['SpLockCredentialsSign'] -eq 0 -and $ap[0]['SpLockTokenEncryptionKey'] -eq 0 -and $ap[1]['SpLockEnabled'] -eq 0)
$pm = $r.rows['Entra_ApplicationPermission']
Check 'A4 requested permissions: one row per entry of each resource, with type' ($pm.Count -eq 3 -and $pm[0]['ResourceAppId'] -eq '00000003-0000-0000-c000-000000000000' -and $pm[0]['PermissionId'] -eq 'p-1' -and $pm[0]['PermissionType'] -eq 'Role' -and $pm[1]['PermissionType'] -eq 'Scope' -and $pm[2]['ResourceAppId'] -like '00000002*' -and $pm[2]['ApplicationId'] -eq $app1)
$ru = $r.rows['Entra_ApplicationRedirectUri']
$plat = (@($ru | ForEach-Object { "$($_['Platform']):$($_['RedirectUri'])" })) -join '|'
Check 'A5 redirect URIs with their platform: web, spa, publicClient' ($ru.Count -eq 4 -and $plat -eq 'web:https://portal.contoso.com/signin|web:https://portal.contoso.com/alt|spa:https://spa.contoso.com/|publicClient:http://localhost') $plat
$all = (@('Entra_Application', 'Entra_ApplicationPassword', 'Entra_ApplicationKey', 'Entra_ApplicationPermission', 'Entra_ApplicationRedirectUri') | ForEach-Object { $r.rows[$_] | ConvertTo-Json -Depth 10 -Compress }) -join ' '
Check 'A6 no secret value lands: neither secretText (SECRET) nor the certificate (MIICERT) is in any row' ($all -cnotmatch 'SECRET' -and $all -cnotmatch 'MIICERT' -and $all -notmatch '(?i)secretText')
Check 'A6 no column named Key or SecretText in the key and password tables' (-not $r.rows['Entra_ApplicationKey'][0].Contains('Key') -and -not $r.rows['Entra_ApplicationPassword'][0].Contains('SecretText'))
$r = Run-Collector 'graph-applications' { Add-Rule 'applications' (Ans 200 @{ value = @() }) }
Check 'A7 empty list: Done, no rows in any table' ($r.outcome -eq 'Done' -and (@($r.rows.Values | ForEach-Object { @($_).Count } | Measure-Object -Sum).Sum -eq 0)) (Info $r)
$r = Run-Collector 'graph-applications' { Add-Rule 'applications' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) }
Check 'A8 403: outcome Error (not worked around), no rows' ($r.outcome -eq 'Error' -and @($r.rows['Entra_Application']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-applications' { Add-Rule 'page=2' (Ans 500 'boom'); Add-Rule 'applications\?' (Ans 200 $appPage1) }
Check 'A9 the second page fails: outcome Error and nothing is kept' ($r.outcome -eq 'Error' -and @($r.rows['Entra_Application']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ O: owners of applications and of service principals
foreach ($spec in @(@{ n = 'graph-application-owners'; path = 'applications'; tbl = 'Entra_ApplicationOwner'; vis = 'Entra_ApplicationOwnerVisit'; idc = 'ApplicationId' },
                    @{ n = 'graph-service-principal-owners'; path = 'servicePrincipals'; tbl = 'Entra_ServicePrincipalOwner'; vis = 'Entra_ServicePrincipalOwnerVisit'; idc = 'ServicePrincipalId' })) {
    $n = $spec.n; $key = if ($spec.path -eq 'applications') { $app1 } else { $sp1 }; $p = $spec.path; $t = $spec.tbl; $v = $spec.vis; $idc = $spec.idc
    $r = Run-Collector $n {
        Add-Rule "$p/$key/owners\?page=2" (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.user'; id = 'o3' }) })
        Add-Rule "$p/$key/owners" (Ans 200 @{ value = @(
            @{ '@odata.type' = '#microsoft.graph.user'; id = 'o1'; displayName = 'Ada Lovelace'; userPrincipalName = 'ada@contoso.com'; accountEnabled = $true },
            @{ '@odata.type' = '#microsoft.graph.servicePrincipal'; id = 'o2'; displayName = 'Contoso Automation'; accountEnabled = $true })
            '@odata.nextLink' = "https://graph.microsoft.com/v1.0/$p/$key/owners?page=2" }) } -Key $key
    $rows = $r.rows[$t]; $vr = $r.rows[$v]
    Check "O1 $n`: Done, three owners over two pages, one visit row" ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $vr.Count -eq 1 -and $global:MggT.Unexpected -eq 0) (Info $r)
    Check "O1 $n`: owner values and type without the #microsoft.graph. prefix" ($rows[0][$idc] -eq $key -and $rows[0]['OwnerId'] -eq 'o1' -and $rows[0]['OwnerType'] -eq 'user' -and $rows[0]['UserPrincipalName'] -eq 'ada@contoso.com' -and $rows[0]['AccountEnabled'] -eq $true -and $rows[1]['OwnerType'] -eq 'servicePrincipal' -and $rows[2]['OwnerId'] -eq 'o3' -and $null -eq $rows[2]['DisplayName'])
    Check "O1 $n`: visit row Active with the owner count" ($vr[0]['State'] -eq 'Active' -and $vr[0]['OwnerCount'] -eq 3 -and $vr[0][$idc] -eq $key)
    $r = Run-Collector $n { Add-Rule 'owners' (Ans 200 @{ value = @() }) } -Key $key
    Check "O2 $n`: an object without owners gives a visit row with count 0 and no owner rows" ($r.outcome -eq 'Done' -and @($r.rows[$t]).Count -eq 0 -and $r.rows[$v][0]['State'] -eq 'Active' -and $r.rows[$v][0]['OwnerCount'] -eq 0)
    $r = Run-Collector $n { Add-Rule 'owners' (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound' } }) } -Key $key
    Check "O3 $n`: deleted between list and visit (404): Done, NotFound visit row, no owner rows" ($r.outcome -eq 'Done' -and @($r.rows[$t]).Count -eq 0 -and $r.rows[$v][0]['State'] -eq 'NotFound' -and $null -eq $r.rows[$v][0]['OwnerCount']) (Info $r)
    $r = Run-Collector $n { Add-Rule 'owners' (Ans 403 'denied') } -Key $key
    Check "O4 $n`: 403 is an Error, not worked around, no rows" ($r.outcome -eq 'Error' -and @($r.rows[$t]).Count -eq 0 -and @($r.rows[$v]).Count -eq 0) (Info $r)
    $r = Run-Collector $n { } -Key 'https://evil.example/x'
    Check "O5 $n`: a key that is not an object id gives Fail and no HTTP call" ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
    $r = Run-Collector $n { } -Key "$key/../x"
    Check "O5 $n`: a key with a path in it gives Fail and no HTTP call" ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
    $r = Run-Collector $n { Add-Rule 'owners' (Ans 200 @{ value = @(@{ id = 'o1'; '@odata.type' = '#microsoft.graph.user'; secretText = 'SECRET'; key = 'MIICERT' }) }) } -Key $key
    Check "O6 $n`: nothing but the declared columns is landed" ((($r.rows[$t] | ConvertTo-Json -Depth 5 -Compress) -cnotmatch 'SECRET|MIICERT'))
}

# ------------------------------------------------------------ P: graph-service-principals
$spPage1 = @{
    value = @(
        @{ id = $sp1; appId = 'a1a1a1a1-0000-0000-0000-000000000001'; displayName = 'Contoso Portal'; appDisplayName = 'Contoso Portal'; servicePrincipalType = 'Application'; accountEnabled = $true
           appOwnerOrganizationId = $tenant.id; tags = @('WindowsAzureActiveDirectoryIntegratedApp'); appRoleAssignmentRequired = $true; signInAudience = 'AzureADMyOrg'
           verifiedPublisher = @{ displayName = 'Contoso Ltd'; verifiedPublisherId = '1234567' }; preferredSingleSignOnMode = 'saml'; loginUrl = 'https://login.contoso.com'; homepage = 'https://contoso.com'
           servicePrincipalNames = @('a1a1a1a1-0000-0000-0000-000000000001'); notificationEmailAddresses = @('it@contoso.com'); notes = 'Business contact: ada@contoso.com'
           passwordCredentials = @(@{ keyId = 'sp-pw-1'; displayName = 'saml'; hint = 'q'; startDateTime = '2025-05-01T00:00:00Z'; endDateTime = '2026-05-01T00:00:00Z'; secretText = 'SECRET' })
           keyCredentials = @($cert1, @{ keyId = 'sp-k-2'; type = 'AsymmetricX509Cert'; usage = 'Sign'; startDateTime = '2025-01-01T00:00:00Z'; endDateTime = '2028-01-01T00:00:00Z'; key = 'MIICERT' })
           appRoles = @(@{ id = 'r-1'; value = 'Portal.Read'; displayName = 'Read'; allowedMemberTypes = @('User', 'Application'); isEnabled = $true; origin = 'Application' }, @{ id = 'r-2'; value = 'Portal.Write'; displayName = 'Write'; allowedMemberTypes = @('Application'); isEnabled = $false; origin = 'Application' })
           oauth2PermissionScopes = @(@{ id = 's-1'; value = 'user_impersonation'; type = 'User'; isEnabled = $true; adminConsentDisplayName = 'Access Portal'; userConsentDisplayName = 'Access Portal as you' }) },
        @{ id = $sp2; appId = '00000003-0000-0000-c000-000000000000'; displayName = 'Microsoft Graph'; servicePrincipalType = 'Application'; appOwnerOrganizationId = 'f8cdef31-a31e-4b4a-93e4-5f571e91255a' })
    '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/servicePrincipals?page=2' }
$spPage2 = @{ value = @(@{ id = 'bbbbbbbb-0000-0000-0000-000000000003'; displayName = 'Managed identity'; servicePrincipalType = 'ManagedIdentity'; accountEnabled = $true }) }
$r = Run-Collector 'graph-service-principals' { Add-Rule 'servicePrincipals\?page=2' (Ans 200 $spPage2); Add-Rule 'servicePrincipals\?' (Ans 200 $spPage1) }
$sr = $r.rows['Entra_ServicePrincipal']
Check 'P1 service principals: Done, three over two pages' ($r.outcome -eq 'Done' -and $sr.Count -eq 3 -and (Calls '/servicePrincipals').Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
$first = (Calls '/servicePrincipals')[0].Uri
Check 'P1 first call: $select with roles, scopes and credentials, $top=100 (Microsoft documents 100 as the page size)' ($first -match 'appRoles' -and $first -match 'oauth2PermissionScopes' -and $first -match 'appOwnerOrganizationId' -and $first -match '\$top=100' -and $first -notmatch 'createdDateTime') $first
Check 'P1 values: type, enabled, app owner tenant, assignment required, audience, publisher, counts' ($sr[0]['ServicePrincipalType'] -eq 'Application' -and $sr[0]['AccountEnabled'] -eq $true -and $sr[0]['AppOwnerOrganizationId'] -eq $tenant.id -and $sr[0]['AppRoleAssignmentRequired'] -eq $true -and $sr[0]['SignInAudience'] -eq 'AzureADMyOrg' -and
    $sr[0]['VerifiedPublisherName'] -eq 'Contoso Ltd' -and $sr[0]['PasswordCount'] -eq 1 -and $sr[0]['KeyCount'] -eq 2 -and $sr[0]['AppRoleCount'] -eq 2 -and $sr[0]['ScopeCount'] -eq 1 -and $sr[1]['AppOwnerOrganizationId'] -eq 'f8cdef31-a31e-4b4a-93e4-5f571e91255a' -and $sr[2]['ServicePrincipalType'] -eq 'ManagedIdentity' -and $null -eq $sr[2]['AppOwnerOrganizationId'])
Check 'P2 credentials: one password row, two key rows, ids and dates' ($r.rows['Entra_ServicePrincipalPassword'].Count -eq 1 -and $r.rows['Entra_ServicePrincipalPassword'][0]['ServicePrincipalId'] -eq $sp1 -and $r.rows['Entra_ServicePrincipalKey'].Count -eq 2 -and $r.rows['Entra_ServicePrincipalKey'][1]['Usage'] -eq 'Sign' -and "$($r.rows['Entra_ServicePrincipalKey'][1]['EndDateTime'])" -like '2028-01-01*')
Check 'P5 notes: asked for in the $select, landed as returned, an empty text when the service principal has none' ($first -match 'notes' -and $sr[0]['Notes'] -eq 'Business contact: ada@contoso.com' -and $sr[1]['Notes'] -eq '')
$ro = $r.rows['Entra_ServicePrincipalAppRole']; $sc = $r.rows['Entra_ServicePrincipalScope']
Check 'P3 exposed roles: one row each with value, name, member types, enabled' ($ro.Count -eq 2 -and $ro[0]['RoleId'] -eq 'r-1' -and $ro[0]['Value'] -eq 'Portal.Read' -and $ro[0]['AllowedMemberTypes'] -eq 'User;Application' -and $ro[1]['IsEnabled'] -eq $false -and $ro[0]['AppId'] -like 'a1a1a1a1*001' -and $ro[0]['ServicePrincipalId'] -eq $sp1)
Check 'P3 exposed scopes: one row with value, type and consent names' ($sc.Count -eq 1 -and $sc[0]['ScopeId'] -eq 's-1' -and $sc[0]['Value'] -eq 'user_impersonation' -and $sc[0]['Type'] -eq 'User' -and $sc[0]['AdminConsentDisplayName'] -eq 'Access Portal')
$all = (@('Entra_ServicePrincipal', 'Entra_ServicePrincipalPassword', 'Entra_ServicePrincipalKey', 'Entra_ServicePrincipalAppRole', 'Entra_ServicePrincipalScope') | ForEach-Object { $r.rows[$_] | ConvertTo-Json -Depth 10 -Compress }) -join ' '
Check 'P4 no secret value lands (SECRET, MIICERT)' ($all -cnotmatch 'SECRET' -and $all -cnotmatch 'MIICERT')
$r = Run-Collector 'graph-service-principals' { Add-Rule 'servicePrincipals' (Ans 200 @{ value = @() }) }
Check 'P5 empty list: Done, no rows' ($r.outcome -eq 'Done' -and (@($r.rows.Values | ForEach-Object { @($_).Count } | Measure-Object -Sum).Sum -eq 0))
$r = Run-Collector 'graph-service-principals' { Add-Rule 'servicePrincipals' (Ans 403 'denied') }
Check 'P6 403: Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Entra_ServicePrincipal']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ R: graph-app-role-assignments
$r = Run-Collector 'graph-app-role-assignments' {
    Add-Rule "servicePrincipals/$sp1/appRoleAssignments\?page=2" (Ans 200 @{ value = @(@{ id = 'as3'; appRoleId = '00000000-0000-0000-0000-000000000000'; principalId = $sp1; principalType = 'ServicePrincipal'; resourceId = 'res2'; resourceDisplayName = 'Contoso API'; createdDateTime = '2026-02-01T00:00:00Z' }) })
    Add-Rule "servicePrincipals/$sp1/appRoleAssignments" (Ans 200 @{ value = @(
        @{ id = 'as1'; appRoleId = '7ab1d382-f21e-4acd-a863-ba3e13f7da61'; principalId = $sp1; principalDisplayName = 'Contoso Portal'; principalType = 'ServicePrincipal'; resourceId = 'res1'; resourceDisplayName = 'Microsoft Graph'; createdDateTime = '2026-01-01T00:00:00Z' },
        @{ id = 'as2'; appRoleId = '19dbc75e-c2e2-444c-a770-ec69d8559fc7'; principalId = $sp1; principalType = 'ServicePrincipal'; resourceId = 'res1'; resourceDisplayName = 'Microsoft Graph'; createdDateTime = '2026-01-02T00:00:00Z' })
        '@odata.nextLink' = "https://graph.microsoft.com/v1.0/servicePrincipals/$sp1/appRoleAssignments?page=2" }) } -Key $sp1
$rows = $r.rows['Entra_AppRoleAssignment']
Check 'R1 role assignments: Done, three over two pages, one visit row' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $r.rows['Entra_AppRoleAssignmentVisit'][0]['AssignmentCount'] -eq 3 -and $r.rows['Entra_AppRoleAssignmentVisit'][0]['State'] -eq 'Active') (Info $r)
Check 'R1 values: role id, principal, resource id and name, created' ($rows[0]['AppRoleId'] -eq '7ab1d382-f21e-4acd-a863-ba3e13f7da61' -and $rows[0]['ServicePrincipalId'] -eq $sp1 -and $rows[0]['ResourceId'] -eq 'res1' -and $rows[0]['ResourceDisplayName'] -eq 'Microsoft Graph' -and $rows[0]['PrincipalType'] -eq 'ServicePrincipal' -and "$($rows[0]['CreatedDateTime'])" -like '2026-01-01*' -and $rows[2]['AppRoleId'] -eq '00000000-0000-0000-0000-000000000000')
$r = Run-Collector 'graph-app-role-assignments' { Add-Rule 'appRoleAssignments' (Ans 200 @{ value = @() }) } -Key $sp1
Check 'R2 none granted: visit row Active with count 0' ($r.outcome -eq 'Done' -and @($r.rows['Entra_AppRoleAssignment']).Count -eq 0 -and $r.rows['Entra_AppRoleAssignmentVisit'][0]['AssignmentCount'] -eq 0)
$r = Run-Collector 'graph-app-role-assignments' { Add-Rule 'appRoleAssignments' (Ans 404 'gone') } -Key $sp1
Check 'R3 service principal deleted after the sweep (404): NotFound visit row, Done' ($r.outcome -eq 'Done' -and $r.rows['Entra_AppRoleAssignmentVisit'][0]['State'] -eq 'NotFound' -and @($r.rows['Entra_AppRoleAssignment']).Count -eq 0)
$r = Run-Collector 'graph-app-role-assignments' { Add-Rule 'appRoleAssignments' (Ans 403 'denied') } -Key $sp1
Check 'R4 403: Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Entra_AppRoleAssignment']).Count -eq 0 -and @($r.rows['Entra_AppRoleAssignmentVisit']).Count -eq 0)
$r = Run-Collector 'graph-app-role-assignments' { } -Key 'not-a-guid'
Check 'R5 bad key: Fail, no HTTP call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0)

# ------------------------------------------------------------ G: graph-oauth2-grants (header only, uri sweep)
$r = Run-Collector 'graph-oauth2-grants' {
    Add-Rule 'oauth2PermissionGrants\?page=2' (Ans 200 @{ value = @(@{ id = 'g3'; clientId = $sp2; consentType = 'Principal'; principalId = 'u9'; resourceId = 'res1'; scope = 'Mail.Read' }) })
    Add-Rule 'oauth2PermissionGrants' (Ans 200 @{ value = @(
        @{ id = 'g1'; clientId = $sp1; consentType = 'AllPrincipals'; principalId = $null; resourceId = 'res1'; scope = ' User.Read Files.Read.All'; '@odata.id' = 'x' },
        @{ id = 'g2'; clientId = $sp1; consentType = 'AllPrincipals'; principalId = $null; resourceId = 'res2'; scope = 'user_impersonation' })
        '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/oauth2PermissionGrants?page=2' }) }
$rows = $r.rows['Entra_OAuth2Grant']
Check 'G1 grants (uri sweep): Done, three rows over two pages' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $global:MggT.Unexpected -eq 0 -and (Calls 'oauth2PermissionGrants').Count -eq 2) (Info $r)
Check 'G1 columns as returned: clientId, consentType, principalId, resourceId, scope; annotations left out' ($rows[0]['clientId'] -eq $sp1 -and $rows[0]['consentType'] -eq 'AllPrincipals' -and $rows[0]['resourceId'] -eq 'res1' -and $rows[0]['scope'] -eq ' User.Read Files.Read.All' -and $rows[2]['consentType'] -eq 'Principal' -and $rows[2]['principalId'] -eq 'u9' -and -not ($rows[0].Keys -match '@'))
$r = Run-Collector 'graph-oauth2-grants' { Add-Rule 'oauth2PermissionGrants' (Ans 200 @{ value = @() }) }
Check 'G2 empty list: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Entra_OAuth2Grant']).Count -eq 0)
$r = Run-Collector 'graph-oauth2-grants' { Add-Rule 'oauth2PermissionGrants' (Ans 403 'denied') }
Check 'G3 403: Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Entra_OAuth2Grant']).Count -eq 0)
Check 'G3 the header holds no code and a uri on /oauth2PermissionGrants' ($collectors['graph-oauth2-grants'].Uri -eq '/oauth2PermissionGrants?$select=id,clientId,consentType,principalId,resourceId,scope')

# ------------------------------------------------------------ D: graph-directory-role-assignments
$roleRules = {
    Add-Rule 'roleDefinitions' (Ans 200 @{ value = @(
        @{ id = 'def-ga'; displayName = 'Global Administrator'; description = 'all'; isBuiltIn = $true; isEnabled = $true; isPrivileged = $true; templateId = 'tpl-ga'; rolePermissions = @(@{ allowedResourceActions = @('x') }) },
        @{ id = 'def-rd'; displayName = 'Directory Readers'; isBuiltIn = $true; isEnabled = $true; templateId = 'tpl-rd' }) })
    Add-Rule 'roleAssignments.*page=2' (Ans 200 @{ value = @(@{ id = 'ra3'; principalId = 'u1'; roleDefinitionId = 'def-rd'; directoryScopeId = '/'; principal = @{ '@odata.type' = '#microsoft.graph.group'; id = 'u1'; displayName = 'Admins' } }) })
    Add-Rule 'roleAssignments' (Ans 200 @{ value = @(
        @{ id = 'ra1'; principalId = $sp1; roleDefinitionId = 'def-ga'; directoryScopeId = '/'; principal = @{ '@odata.type' = '#microsoft.graph.servicePrincipal'; id = $sp1; displayName = 'Contoso Portal'; appId = 'a1a1a1a1-0000-0000-0000-000000000001' } },
        @{ id = 'ra2'; principalId = 'u2'; roleDefinitionId = 'def-rd'; directoryScopeId = '/'; principal = @{ '@odata.type' = '#microsoft.graph.user'; id = 'u2'; displayName = 'Ada Lovelace'; userPrincipalName = 'ada@contoso.com' } }
        )
        '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/roleManagement/directory/roleAssignments?$expand=principal&page=2' }) }
$r = Run-Collector 'graph-directory-role-assignments' $roleRules
$ra = $r.rows['Entra_DirectoryRoleAssignment']; $rd = $r.rows['Entra_DirectoryRoleDefinition']
Check 'D1 role assignments: Done, three over two pages, two definitions' ($r.outcome -eq 'Done' -and $ra.Count -eq 3 -and $rd.Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'D1 principal type without the prefix, name, appId; user principal name is not landed' ($ra[0]['PrincipalType'] -eq 'servicePrincipal' -and $ra[0]['PrincipalAppId'] -like 'a1a1a1a1*001' -and $ra[0]['PrincipalDisplayName'] -eq 'Contoso Portal' -and $ra[1]['PrincipalType'] -eq 'user' -and $ra[2]['PrincipalType'] -eq 'group' -and -not $ra[1].Contains('UserPrincipalName'))
Check 'D1 assignment ids and scope' ($ra[0]['RoleDefinitionId'] -eq 'def-ga' -and $ra[0]['PrincipalId'] -eq $sp1 -and $ra[0]['DirectoryScopeId'] -eq '/')
Check 'D1 role definition: name, built-in, privileged flag (null when Graph says nothing), template id' ($rd[0]['DisplayName'] -eq 'Global Administrator' -and $rd[0]['IsBuiltIn'] -eq $true -and $rd[0]['IsPrivileged'] -eq $true -and $rd[0]['TemplateId'] -eq 'tpl-ga' -and $null -eq $rd[1]['IsPrivileged'] -and -not $rd[0].Contains('RolePermissions'))
Check 'D1 the assignment call expands the principal' ((Calls 'roleAssignments')[0].Uri -match '\$expand=principal')
$r = Run-Collector 'graph-directory-role-assignments' { Add-Rule 'roleDefinitions' (Ans 200 @{ value = @() }); Add-Rule 'roleAssignments' (Ans 200 @{ value = @() }) }
Check 'D2 empty lists: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Entra_DirectoryRoleAssignment']).Count -eq 0 -and @($r.rows['Entra_DirectoryRoleDefinition']).Count -eq 0)
$r = Run-Collector 'graph-directory-role-assignments' { Add-Rule 'roleDefinitions' (Ans 200 @{ value = @() }); Add-Rule 'roleAssignments' (Ans 200 @{ value = @(@{ id = 'ra1'; principalId = 'x'; roleDefinitionId = 'd' }) }) }
Check 'D3 an assignment with no expanded principal (deleted object): row kept, type empty' ($r.outcome -eq 'Done' -and $r.rows['Entra_DirectoryRoleAssignment'].Count -eq 1 -and $null -eq $r.rows['Entra_DirectoryRoleAssignment'][0]['PrincipalType'] -and $null -eq $r.rows['Entra_DirectoryRoleAssignment'][0]['PrincipalDisplayName'])
$r = Run-Collector 'graph-directory-role-assignments' { Add-Rule 'roleDefinitions' (Ans 200 @{ value = @() }); Add-Rule 'roleAssignments' (Ans 403 'denied') }
Check 'D4 403 on the assignments: Error, no rows (nothing worked around)' ($r.outcome -eq 'Error' -and @($r.rows['Entra_DirectoryRoleAssignment']).Count -eq 0)

# ------------------------------------------------------------ B: graph-app-signin-activity (beta)
$bd = $collectors['graph-app-signin-activity']
Check 'B1 the header description says BETA, and the permission needs AuditLog.Read.All' ($bd.Description -cmatch 'BETA' -and $bd.Permissions -match 'AuditLog\.Read\.All')
$r = Run-Collector 'graph-app-signin-activity' {
    Add-Rule 'beta/reports/servicePrincipalSignInActivities\?page=2' (Ans 200 @{ value = @(@{ id = 'x3'; appId = 'a1a1a1a1-0000-0000-0000-000000000003' }) })
    Add-Rule 'beta/reports/servicePrincipalSignInActivities' (Ans 200 @{ value = @(
        @{ id = 'x1'; appId = 'a1a1a1a1-0000-0000-0000-000000000001'; lastSignInActivity = @{ lastSignInDateTime = '2026-12-01T10:00:00Z'; lastSignInRequestId = 'r1' }
           delegatedClientSignInActivity = @{ lastSignInDateTime = '2026-11-01T10:00:00Z' }; delegatedResourceSignInActivity = @{ lastSignInDateTime = '2026-10-01T10:00:00Z' }
           applicationAuthenticationClientSignInActivity = @{ lastSignInDateTime = '2026-12-01T10:00:00Z' }; applicationAuthenticationResourceSignInActivity = @{ lastSignInDateTime = '2026-09-01T10:00:00Z' } },
        @{ id = 'x2'; appId = 'a1a1a1a1-0000-0000-0000-000000000002'; lastSignInActivity = $null })
        '@odata.nextLink' = 'https://graph.microsoft.com/beta/reports/servicePrincipalSignInActivities?page=2' }) }
$rows = $r.rows['Entra_AppSignInActivity']
Check 'B2 sign-in activity: Done, three rows over two pages' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'B2 every call goes to https://graph.microsoft.com/beta/' (@($global:MggT.Calls | Where-Object { $_.Uri -notlike 'https://graph.microsoft.com/beta/*' }).Count -eq 0 -and $global:MggT.Calls.Count -eq 2)
Check 'B2 values: appId, last sign-in and the four kinds; an application with no activity has empty dates' ($rows[0]['AppId'] -like 'a1a1a1a1*001' -and "$($rows[0]['LastSignInDateTime'])" -like '2026-12-01*' -and "$($rows[0]['DelegatedClientLastSignIn'])" -like '2026-11-01*' -and "$($rows[0]['DelegatedResourceLastSignIn'])" -like '2026-10-01*' -and "$($rows[0]['AppAuthClientLastSignIn'])" -like '2026-12-01*' -and "$($rows[0]['AppAuthResourceLastSignIn'])" -like '2026-09-01*' -and $null -eq $rows[1]['LastSignInDateTime'] -and $null -eq $rows[2]['AppAuthClientLastSignIn'])
Check 'B2 the request id (a per-event id) is not landed' (-not $rows[0].Contains('LastSignInRequestId'))
$r = Run-Collector 'graph-app-signin-activity' { Add-Rule 'servicePrincipalSignInActivities' (Ans 200 @{ value = @() }) }
Check 'B3 empty answer: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Entra_AppSignInActivity']).Count -eq 0)
$r = Run-Collector 'graph-app-signin-activity' { Add-Rule 'servicePrincipalSignInActivities' (Ans 403 'AuditLog permission or Entra P1 missing') }
Check 'B4 403 (permission or licence): Error, no rows, not worked around' ($r.outcome -eq 'Error' -and @($r.rows['Entra_AppSignInActivity']).Count -eq 0 -and $r.error -match '403') (Info $r)

# ------------------------------------------------------------ Z: general
$writes = @(); $modules = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
}
Check 'Z1 collectors only read: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 collectors use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
$secretReads = @($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -match "\['(secretText|key)'\]" })
Check 'Z2 no collector reads secretText or key' ($secretReads.Count -eq 0) ($secretReads -join ',')
$marked = @($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -match 'VERIFY ON TENANT' })
Check 'Z3 unverified details are marked VERIFY ON TENANT' (@('graph-applications', 'graph-application-owners', 'graph-service-principals', 'graph-service-principal-owners', 'graph-directory-role-assignments', 'graph-app-signin-activity' | Where-Object { $marked -notcontains $_ }).Count -eq 0) ($marked -join ',')

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) {
        # New-SelfSignedCertificate can leave a copy in the intermediate store as well.
        foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
    }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
