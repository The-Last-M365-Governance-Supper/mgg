# Test-SiteAdminCollector.ps1 - the collector spo-site-admin (tenant-administration properties of a site, read from the admin host), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-RetentionCollectors.ps1.
# No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced (with -StandIns: stand-ins for the connector functions).
# Everything is invented (contoso). The answers of SharePoint are written from the documentation and the PnP CLI source and are marked VERIFY ON TENANT in the collector. Exit code = number of failures.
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
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0; Events = [System.Collections.Generic.List[string]]::new(); Scopes = [System.Collections.Generic.List[string]]::new() }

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
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Events.Clear(); $c.Scopes.Clear(); $c.Unexpected = 0; if ($real) { Reset-MggHttpState } }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }

if ($real) {
    Write-Host 'NOTE  using the real src\lib\Mgg.Http.psm1; Invoke-WebRequest / Invoke-RestMethod / Start-Sleep are faked'
    Import-Module $httpModule -Force -DisableNameChecking
    function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; $global:MggT.Scopes.Add([string]$Body.scope); @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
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
$names = 'spo-site-admin'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$spo = 'https://contoso.sharepoint.com/sites/finance'
$siteGuid = 'f0000000-0000-0000-0000-000000000001'
$zeroGuid = '00000000-0000-0000-0000-000000000000'
$adminCall = "https://contoso-admin.sharepoint.com/_api/SPO.Tenant/sites\('$siteGuid'\)"

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $spo, [hashtable]$Settings = @{}, $Tenant = $tenant) {
    Reset-Mock
    & $Rules
    $c = $collectors[$Name]
    $item = @{ key = $Key; attempt = 1 }
    $ctx = @{ tenant = $Tenant; feed = $Name; loadId = 1; settings = $Settings }
    Invoke-MggCollectorItem -Collector $c -Item $item -Context $ctx -FlushAt 500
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
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph', 'spo' }
$c = $collectors['spo-site-admin']
$owners = Read-MggCollectorFile -Path (Join-Path $root 'collectors\spo-site-owners.ps1') -Connectors 'graph', 'spo'
Check 'H1 the collector is accepted by Read-MggCollectorFile' ($collectors.Count -eq 1)
Check 'H1 shape visit on the spo connector, keys read Spo_Site_Current without personal sites, two tables (data and visit state), weekly' ($c.Shape -eq 'visit' -and $c.Connector -eq 'spo' -and $c.Keys -match 'Spo_Site_Current' -and $c.Keys -match 'IsPersonalSite = 0' -and $c.Tables.Count -eq 2 -and $c.Tables -contains 'Spo_SiteAdmin' -and $c.Tables -contains 'Spo_SiteAdminVisit' -and $c.CadenceMinutes -eq 10080)
Check 'H2 permissions: the same read permission as the other site collectors' ($c.Permissions -eq $owners.Permissions -and $c.Permissions -match 'Sites\.FullControl\.All' -and $c.Permissions -notmatch 'ReadWrite')
Check 'H3 declares join-key indexes on SiteId and SiteUrl of both tables' (@($c.Indexes | Where-Object { $_.Table -eq 'Spo_SiteAdmin' -and $_.Columns -contains 'SiteId' }).Count -eq 1 -and @($c.Indexes | Where-Object { $_.Table -eq 'Spo_SiteAdminVisit' -and $_.Columns -contains 'SiteUrl' }).Count -eq 1)

# ------------------------------------------------------------ answers (invented; the shape follows the SiteProperties object of Get-SPOSite)
$siteOk = { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $siteGuid.ToUpperInvariant(); GroupId = $zeroGuid }) }
$full = @{ Url = $spo; Title = 'Finance'; Template = 'STS#3'; Status = 'Active'; RestrictContentOrgWideSearch = $true; SharingCapability = 2; LockState = 'Unlock'; SensitivityLabel = '11111111-aaaa-bbbb-cccc-000000000001'
           RestrictedAccessControl = $true; RestrictedAccessControlGroups = @('aaaaaaaa-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000002'); DenyAddAndCustomizePages = 2; ConditionalAccessPolicy = 0
           BlockDownloadPolicy = $false; ArchiveStatus = 'NotArchived'; IsTeamsConnected = $false; LastContentModifiedDate = '2026-11-01T10:00:00Z'; StorageUsage = 1234; OwnerEmail = 'ada@contoso.com'; SomethingNew = 'x' }

# ------------------------------------------------------------ A: the normal answer
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) }
$d = $r.rows['Spo_SiteAdmin']; $v = $r.rows['Spo_SiteAdminVisit']
Check 'A1 normal answer: Done, one data row, one visit row, no unexpected call, two GET calls' ($r.outcome -eq 'Done' -and $d.Count -eq 1 -and $v.Count -eq 1 -and $global:MggT.Unexpected -eq 0 -and $global:MggT.Calls.Count -eq 2 -and @($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0) (Info $r)
Check 'A2 the admin call is GET https://contoso-admin.sharepoint.com/_api/SPO.Tenant/sites(<site id lower case>), without $select, and the site call goes to the site host' ((Calls $adminCall).Count -eq 1 -and (Calls $adminCall)[0].Uri -notmatch '\$select' -and (Calls '^https://contoso\.sharepoint\.com/sites/finance/_api/site\?').Count -eq 1) (($global:MggT.Calls | ForEach-Object { $_.Uri }) -join ' ')
if ($real) { Check 'A3 the token for the admin call is requested for the admin host scope' (($global:MggT.Scopes -contains 'https://contoso-admin.sharepoint.com/.default') -and ($global:MggT.Scopes -contains 'https://contoso.sharepoint.com/.default')) ($global:MggT.Scopes -join ' ') }
Check 'A4 the properties are columns as returned: RestrictContentOrgWideSearch true, SharingCapability 2, LockState Unlock, label id, RestrictedAccessControl true, DenyAddAndCustomizePages 2, ConditionalAccessPolicy 0, BlockDownloadPolicy false' ($d[0]['RestrictContentOrgWideSearch'] -eq $true -and $d[0]['SharingCapability'] -eq 2 -and $d[0]['LockState'] -eq 'Unlock' -and $d[0]['SensitivityLabel'] -eq '11111111-aaaa-bbbb-cccc-000000000001' -and $d[0]['RestrictedAccessControl'] -eq $true -and $d[0]['DenyAddAndCustomizePages'] -eq 2 -and $d[0]['ConditionalAccessPolicy'] -eq 0 -and $d[0]['BlockDownloadPolicy'] -eq $false)
Check 'A4 keys: site id lower case, site URL, group id empty (the zero GUID is no group)' ($d[0]['SiteId'] -ceq $siteGuid -and $d[0]['SiteUrl'] -eq $spo -and $null -eq $d[0]['GroupId'])
Check 'A5 a list property (the restricted access control groups) is compact JSON text' ($d[0]['RestrictedAccessControlGroups'] -is [string] -and (($d[0]['RestrictedAccessControlGroups'] | ConvertFrom-Json).Count -eq 2))
Check 'A6 the complete answer is landed as JSON, including properties the collector has no column for' ($d[0]['AnswerJson'] -is [string] -and $d[0]['AnswerJson'] -match 'SomethingNew' -and $d[0]['AnswerJson'] -match 'StorageUsage' -and (($d[0]['AnswerJson'] | ConvertFrom-Json).RestrictContentOrgWideSearch -eq $true))
Check 'A7 visit row: Active, HTTP status 200, the number of properties in the answer' ($v[0]['State'] -eq 'Active' -and $v[0]['HttpStatus'] -eq 200 -and $v[0]['PropertyCount'] -eq $full.Count -and $v[0]['SiteId'] -ceq $siteGuid)

# ------------------------------------------------------------ B: licence and property differences
$noProp = @{} + $full; $noProp.Remove('RestrictContentOrgWideSearch')
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $noProp) }
$d = $r.rows['Spo_SiteAdmin']
Check 'B1 property absent (a tenant without the licence may not return it): Done, the column is present and empty, the other columns are filled, the JSON has no such key' ($r.outcome -eq 'Done' -and $d[0].Contains('RestrictContentOrgWideSearch') -and $null -eq $d[0]['RestrictContentOrgWideSearch'] -and $d[0]['SharingCapability'] -eq 2 -and $d[0]['AnswerJson'] -notmatch 'RestrictContentOrgWideSearch') (Info $r)
$fl = @{} + $full; $fl['RestrictContentOrgWideSearch'] = $false
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $fl) }
Check 'B2 property false is landed as false, not as empty (false and absent stay different)' ($r.rows['Spo_SiteAdmin'][0]['RestrictContentOrgWideSearch'] -eq $false -and $null -ne $r.rows['Spo_SiteAdmin'][0]['RestrictContentOrgWideSearch']) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) } -Settings @{ keepAnswerJson = $false }
Check 'B3 setting keepAnswerJson false: the columns are landed, the JSON column is empty' ($r.outcome -eq 'Done' -and $null -eq $r.rows['Spo_SiteAdmin'][0]['AnswerJson'] -and $r.rows['Spo_SiteAdmin'][0]['RestrictContentOrgWideSearch'] -eq $true)
$r = Run-Collector 'spo-site-admin' { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $siteGuid; GroupId = 'AAAAAAAA-0000-0000-0000-0000000000A1' }); Add-Rule $adminCall (Ans 200 $full) }
Check 'B4 a group-connected site: the group id is landed in lower case' ($r.rows['Spo_SiteAdmin'][0]['GroupId'] -ceq 'aaaaaaaa-0000-0000-0000-0000000000a1' -and $r.rows['Spo_SiteAdminVisit'][0]['GroupId'] -ceq 'aaaaaaaa-0000-0000-0000-0000000000a1')
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 @{}) }
Check 'B5 an answer with no properties at all is landed as it is: Active, count 0 (not an error)' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdminVisit'][0]['PropertyCount'] -eq 0 -and $r.rows['Spo_SiteAdmin'].Count -eq 1) (Info $r)

# ------------------------------------------------------------ T: expected bad answers are data
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 404 '{"error":{"message":"Site not found"}}') }
Check 'T1 admin 404: Done, visit row NotFound with the status, no data row' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdminVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Spo_SiteAdminVisit'][0]['HttpStatus'] -eq 404 -and $r.rows['Spo_SiteAdmin'].Count -eq 0 -and $r.rows['Spo_SiteAdminVisit'][0]['SiteId'] -ceq $siteGuid) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 403 '{"error":{"message":"Access denied"}}') }
Check 'T2 admin 403 (the app may not read tenant administration data): Done, visit row Denied with the message, no data row, no retry storm' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdminVisit'][0]['State'] -eq 'Denied' -and $r.rows['Spo_SiteAdminVisit'][0]['Detail'] -match 'Access denied' -and $r.rows['Spo_SiteAdmin'].Count -eq 0 -and (Calls $adminCall).Count -eq 1) (Info $r)
$r = Run-Collector 'spo-site-admin' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}') }
Check 'T3 site 404: Done, visit row Deleted, the admin host is not called' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdminVisit'][0]['State'] -eq 'Deleted' -and $r.rows['Spo_SiteAdmin'].Count -eq 0 -and (Calls 'admin\.sharepoint').Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-admin' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'T3 site 423: Done, visit row Locked, the admin host is not called' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdminVisit'][0]['State'] -eq 'Locked' -and (Calls 'admin\.sharepoint').Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-admin' { Add-Rule '/_api/site\?' (Ans 410 '{"error":"x"}') }
Check 'T4 another 4xx on the site is not data: outcome Fail, no rows' ($r.outcome -eq 'Fail' -and $r.rows['Spo_SiteAdminVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 500 'boom') }
Check 'T5 a server error on the admin call: outcome Error, nothing kept' ($r.outcome -eq 'Error' -and $r.rows['Spo_SiteAdmin'].Count -eq 0 -and $r.rows['Spo_SiteAdminVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 429 'slow' @{ 'Retry-After' = '600' }) }
Check 'T6 throttled for 600 s: outcome Retry with retryAfterSec 600' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600) ((Info $r) + " after=$($r.retryAfterSec)")
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 '<html>sign in</html>') }
Check 'T7 an answer that is not a JSON object is an Error, not an empty site' ($r.outcome -in 'Fail', 'Error' -and $r.error -match 'should be JSON' -and $r.rows['Spo_SiteAdmin'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-admin' { Add-Rule '/_api/site\?' (Ans 200 @{ Id = 'not-a-guid' }) }
Check 'T8 a site id that is not a GUID is an Error and the admin host is not called' ($r.outcome -eq 'Error' -and (Calls 'admin\.sharepoint').Count -eq 0) (Info $r)

# ------------------------------------------------------------ W: the host rules (refused before any call)
foreach ($bad in 'https://www.contoso.com/sites/x', 'https://contoso.sharepoint.com.evil.com/sites/x', 'http://contoso.sharepoint.com/sites/x', 'https://contoso-admin.sharepoint.com/sites/x', 'https://contoso.sharepoint.com:8443/sites/x', 'https://user@contoso.sharepoint.com/sites/x', 'contoso.sharepoint.com/sites/x') {
    $r = Run-Collector 'spo-site-admin' { Add-Rule '.' (Ans 200 @{ Id = $siteGuid }) } -Key $bad
    Check "W1 refused without any call: $bad" ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0 -and $r.rows['Spo_SiteAdmin'].Count -eq 0) (Info $r)
}
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule '.' (Ans 200 $full) } -Tenant @{ name = 'fabrikam'; id = $tenant.id; spoHost = 'fabrikam.sharepoint.com'; adminHost = 'fabrikam-admin.sharepoint.com' }
Check 'W2 a site of another tenant than the configured admin host: Fail before any call' ($r.outcome -eq 'Fail' -and $r.error -match 'not the configured admin host' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$myKey = 'https://contoso-my.sharepoint.com/personal/ada_contoso_com'
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) } -Key $myKey
Check 'W3 a site on the -my host reaches the same admin host (contoso-admin), the site call stays on the -my host' ($r.outcome -eq 'Done' -and (Calls $adminCall).Count -eq 1 -and (Calls '^https://contoso-my\.sharepoint\.com/personal/ada_contoso_com/_api/site\?').Count -eq 1) ((Info $r) + ' ' + (($global:MggT.Calls | ForEach-Object { $_.Uri }) -join ' '))
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) } -Tenant @{ name = 'contoso' }
Check 'W4 without a configured admin host the derived one is used' ($r.outcome -eq 'Done' -and (Calls $adminCall).Count -eq 1) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) } -Key "  $spo/ "
Check 'W5 a site URL with blanks and a trailing slash is accepted and normalised' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAdmin'][0]['SiteUrl'] -eq $spo) (Info $r)
$r = Run-Collector 'spo-site-admin' { & $siteOk; Add-Rule $adminCall (Ans 200 $full) }
Check 'W6 no paging: the feed makes exactly one admin call per site (no list form is used)' ((Calls 'admin\.sharepoint').Count -eq 1)

# ------------------------------------------------------------ Z: general
$text = [IO.File]::ReadAllText((Join-Path $root 'collectors\spo-site-admin.ps1'))
Check 'Z1 the collector only reads: no -Method, -Body or -ReadPost (so the HTTP module refuses anything but GET and no POST allow-list entry is needed)' ($text -notmatch '(?i)-Method\b|-Body\b|-ReadPost')
Check 'Z1 the collector uses the connector functions only' ($text -notmatch '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
Check 'Z2 unverified details are marked VERIFY ON TENANT (the whole-object answer, enums, the unlicensed answer, a list form)' ((([regex]::Matches($text, 'VERIFY ON TENANT')).Count) -ge 2)
Check 'Z3 the admin host is never taken from the item as given: it is built from the matched tenant name only' ($text -match '\$adminHost = "\$\(\$hm\.Groups\[1\]\.Value\)-admin\.sharepoint\.com"')
Check 'Z4 the tables are written by this collector only' (@(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | Where-Object { $_.BaseName -ne 'spo-site-admin' -and [IO.File]::ReadAllText($_.FullName) -match 'Spo_SiteAdmin' }).Count -eq 0)

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) {
        foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
    }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
