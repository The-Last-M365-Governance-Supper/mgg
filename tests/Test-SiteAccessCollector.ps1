# Test-SiteAccessCollector.ps1 - the collector spo-site-access (who holds a role on the root web of a site: role assignments and site group members), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-RetentionCollectors.ps1.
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
$names = 'spo-site-access'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$spo = 'https://contoso.sharepoint.com/sites/finance'
$siteGuid = 'f0000000-0000-0000-0000-000000000001'
$zeroGuid = '00000000-0000-0000-0000-000000000000'
$tid = $tenant.id
$everyone = 'c:0(.s|true'
$eeeu = "c:0-.f|rolemanager|spo-grid-all-users/$tid"

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $spo, [hashtable]$Settings = @{}) {
    Reset-Mock
    & $Rules
    $c = $collectors[$Name]
    Invoke-MggCollectorItem -Collector $c -Item @{ key = $Key; attempt = 1 } -Context @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings } -FlushAt 500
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
$c = $collectors['spo-site-access']
$owners = Read-MggCollectorFile -Path (Join-Path $root 'collectors\spo-site-owners.ps1') -Connectors 'graph', 'spo'
Check 'H1 the collector is accepted by Read-MggCollectorFile' ($collectors.Count -eq 1)
Check 'H1 shape visit on the spo connector, keys read Spo_Site_Current without personal sites, three tables, weekly' ($c.Shape -eq 'visit' -and $c.Connector -eq 'spo' -and $c.Keys -match 'Spo_Site_Current' -and $c.Keys -match 'IsPersonalSite = 0' -and $c.Tables.Count -eq 3 -and $c.CadenceMinutes -eq 10080)
Check 'H2 permissions: the same read permission as the other site collectors' ($c.Permissions -eq $owners.Permissions -and $c.Permissions -match 'Sites\.FullControl\.All' -and $c.Permissions -notmatch 'ReadWrite')
Check 'H3 declares indexes on SiteId, SiteUrl and LoginName of the two data tables, and on the visit table' (@($c.Indexes | Where-Object { $_.Table -eq 'Spo_SiteRoleAssignment' -and $_.Columns -contains 'SiteUrl' }).Count -eq 1 -and @($c.Indexes | Where-Object { $_.Table -eq 'Spo_SiteGroupMember' -and $_.Columns -contains 'LoginName' }).Count -eq 1 -and @($c.Indexes | Where-Object { $_.Table -eq 'Spo_SiteAccessVisit' }).Count -ge 1)

# ------------------------------------------------------------ answers (invented; shaped after the documentation, VERIFY ON TENANT in the collector)
$siteOk = { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $siteGuid.ToUpperInvariant(); GroupId = $zeroGuid }) }
function Role($id, $name, $kind, $low = '1') { @{ Id = $id; Name = $name; RoleTypeKind = $kind; Hidden = $false; BasePermissions = @{ Low = $low; High = '0' } } }
function Ra($prid, $type, $login, $title, $roles, $email = $null) { @{ PrincipalId = $prid; Member = @{ Id = $prid; LoginName = $login; Title = $title; Email = $email; PrincipalType = $type; IsHiddenInUI = $false }; RoleDefinitionBindings = @($roles) } }
function Mem($id, $login, $title, $email = $null, $type = 1) { @{ Id = $id; LoginName = $login; Title = $title; Email = $email; PrincipalType = $type; UserPrincipalName = $email; IsHiddenInUI = $false } }
$full = Role 1073741829 'Full Control' 5 '4294967295'; $edit = Role 1073741830 'Edit' 6 '2147483647'; $read = Role 1073741826 'Read' 2 '138612833'; $limited = Role 1073741825 'Limited Access' 1
$assignments = { @(
    (Ra 3 8 'Finance Owners' 'Finance Owners' @($full)),
    (Ra 4 8 'Finance Members' 'Finance Members' @($edit)),
    (Ra 5 8 'Finance Visitors' 'Finance Visitors' @($read)),
    (Ra 20 1 'i:0#.f|membership|ada@contoso.com' 'Ada Contoso' @($edit, $read) 'ada@contoso.com'),
    (Ra 21 4 $everyone 'Everyone' @($read)),
    (Ra 22 4 'c:0o.c|federateddirectoryclaimprovider|aaaaaaaa-0000-0000-0000-0000000000a1' 'Finance Team' @($edit)),
    (Ra 23 1 'i:0#.f|membership|jo_fabrikam.com#ext#@contoso.onmicrosoft.com' 'Jo Fabrikam' @($limited))) }
$ownersGroup = @{ value = @((Mem 11 'i:0#.f|membership|cy@contoso.com' 'Cy Contoso' 'cy@contoso.com')) }
$membersGroup = @{ value = @((Mem 12 $eeeu 'Everyone except external users' $null 4), (Mem 13 'i:0#.f|membership|jo_fabrikam.com#ext#@contoso.onmicrosoft.com' 'Jo Fabrikam' 'jo@fabrikam.com'), (Mem 14 'c:0t.c|tenant|bbbbbbbb-0000-0000-0000-0000000000b1' 'Sales' $null 4), (Mem 15 'c:0-.f|rolemanager|something-else' 'Odd claim' $null 4)) }
$visitorsGroup = @{ value = @() }
$normal = {
    & $siteOk
    Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = (& $assignments) })
    Add-Rule 'sitegroups/getbyid\(3\)/users' (Ans 200 $ownersGroup)
    Add-Rule 'sitegroups/getbyid\(4\)/users' (Ans 200 $membersGroup)
    Add-Rule 'sitegroups/getbyid\(5\)/users' (Ans 200 $visitorsGroup)
}

# ------------------------------------------------------------ A: the normal answer
$r = Run-Collector 'spo-site-access' $normal
$ra = $r.rows['Spo_SiteRoleAssignment']; $gm = $r.rows['Spo_SiteGroupMember']; $v = $r.rows['Spo_SiteAccessVisit']
Check 'A1 normal answer: Done; 8 role rows (the user with two roles gives two rows), 5 member rows, one visit row, no unexpected call, GET only' ($r.outcome -eq 'Done' -and $ra.Count -eq 8 -and $gm.Count -eq 5 -and $v.Count -eq 1 -and $global:MggT.Unexpected -eq 0 -and @($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0) ((Info $r) + " ra=$($ra.Count) gm=$($gm.Count)")
Check 'A2 visit row: Active, 7 principals, 8 role rows, 3 site groups read, none missing, 5 members, not truncated, site id lower case' ($v[0]['State'] -eq 'Active' -and $v[0]['Assignments'] -eq 7 -and $v[0]['RoleRows'] -eq 8 -and $v[0]['SiteGroups'] -eq 3 -and $v[0]['GroupsNotRead'] -eq 0 -and $v[0]['MemberRows'] -eq 5 -and $v[0]['Truncated'] -eq 0 -and $v[0]['SiteId'] -ceq $siteGuid) ($v[0] | ConvertTo-Json -Compress)
$ada = @($ra | Where-Object { $_['PrincipalId'] -eq 20 })
Check 'A3 a role row carries the principal as returned (id, type, login name, title, e-mail) and the role (id, name, kind, base permissions)' ($ada.Count -eq 2 -and $ada[0]['LoginName'] -eq 'i:0#.f|membership|ada@contoso.com' -and $ada[0]['PrincipalType'] -eq 1 -and $ada[0]['Title'] -eq 'Ada Contoso' -and $ada[0]['Email'] -eq 'ada@contoso.com' -and $ada[0]['RoleName'] -eq 'Edit' -and $ada[0]['RoleTypeKind'] -eq 6 -and $ada[0]['RoleId'] -eq 1073741830 -and $ada[0]['BasePermissionsLow'] -eq '2147483647' -and $ada[1]['RoleName'] -eq 'Read')
$ev = @($ra | Where-Object { $_['LoginName'] -eq $everyone })
Check 'A4 an Everyone grant on the web is landed as a role row with its login name as returned (no interpretation in the collector)' ($ev.Count -eq 1 -and $ev[0]['RoleName'] -eq 'Read' -and $ev[0]['PrincipalType'] -eq 4)
$mm = @($gm | Where-Object { $_['LoginName'] -eq $eeeu })
Check 'A5 an Everyone-except-external-users grant through a site group: the member row names the group (id 4, title) and the login as returned' ($mm.Count -eq 1 -and $mm[0]['GroupId'] -eq 4 -and $mm[0]['GroupTitle'] -eq 'Finance Members' -and $mm[0]['PrincipalType'] -eq 4)
Check 'A6 a guest in a site group and an unknown claim are landed as they are' (@($gm | Where-Object { $_['LoginName'] -like '*#ext#*' -and $_['Email'] -eq 'jo@fabrikam.com' -and $_['GroupId'] -eq 4 }).Count -eq 1 -and @($gm | Where-Object { $_['LoginName'] -eq 'c:0-.f|rolemanager|something-else' }).Count -eq 1)
Check 'A7 the Limited Access role is landed too (the report decides to leave it out)' (@($ra | Where-Object { $_['RoleTypeKind'] -eq 1 }).Count -eq 1)
$ucall = (Calls '/_api/web/roleassignments\?')[0].Uri
Check 'A8 the request: roleassignments with $expand=Member,RoleDefinitionBindings and a $select, 500 per page; site groups by getbyid' ($ucall -match 'expand=Member,RoleDefinitionBindings' -and $ucall -match 'select=PrincipalId,Member/Id,Member/LoginName' -and $ucall -match 'top=500' -and (Calls 'sitegroups/getbyid\(4\)/users').Count -eq 1)
Check 'A9 the columns of a member row are the allowed ones only (people data held: login name, title, e-mail)' ((@($gm | ForEach-Object { $_.Keys } | Select-Object -Unique) | Where-Object { $_ -notin 'SiteId', 'SiteUrl', 'GroupId', 'GroupTitle', 'MemberId', 'LoginName', 'PrincipalType', 'Title', 'Email', 'UserPrincipalName', 'IsHiddenInUI' }).Count -eq 0)

# ------------------------------------------------------------ P: paging, caps, empty
$page1 = @{ value = @(1..3 | ForEach-Object { Ra (100 + $_) 1 "i:0#.f|membership|u$_@contoso.com" "User $_" @($read) }); 'odata.nextLink' = "$spo/_api/web/roleassignments?`$skiptoken=Paged%3dTRUE%26p_ID%3d103&`$top=500" }
$page2 = @{ value = @(4..5 | ForEach-Object { Ra (100 + $_) 1 "i:0#.f|membership|u$_@contoso.com" "User $_" @($read) }) }
$r = Run-Collector 'spo-site-access' { & $siteOk; Add-Rule '/_api/web/roleassignments\?' @((Ans 200 $page1), (Ans 200 $page2)) }
Check 'P1 two pages of assignments: both are read (the next link is followed), 5 role rows, 2 pages recorded as 3 calls in all' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 5 -and (Calls '/_api/web/roleassignments').Count -eq 2 -and $r.rows['Spo_SiteAccessVisit'][0]['Pages'] -eq 2) ((Info $r) + " pages=$($r.rows['Spo_SiteAccessVisit'][0]['Pages'])")
$bigGroup = @{ value = @(1..6 | ForEach-Object { Mem (200 + $_) "i:0#.f|membership|m$_@contoso.com" "Member $_" "m$_@contoso.com" }) }
$r = Run-Collector 'spo-site-access' {
    & $siteOk
    Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @((Ra 3 8 'G1' 'Group 1' @($edit)), (Ra 4 8 'G2' 'Group 2' @($edit)), (Ra 20 1 'i:0#.f|membership|ada@contoso.com' 'Ada' @($read))) })
    Add-Rule 'getbyid\(3\)/users' (Ans 200 $bigGroup); Add-Rule 'getbyid\(4\)/users' (Ans 200 $bigGroup) } -Settings @{ maxRowsPerSite = 8 }
Check 'P2 the cap: assignments are read first, then members until maxRowsPerSite; the site is marked Truncated with the reason, the second group is not read' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['Truncated'] -eq 1 -and $r.rows['Spo_SiteAccessVisit'][0]['TruncatedReason'] -match 'maxRowsPerSite 8' -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 3 -and $r.rows['Spo_SiteGroupMember'].Count -eq 6 -and (Calls 'getbyid\(4\)/users').Count -eq 0 -and $r.rows['Spo_SiteAccessVisit'][0]['SiteGroups'] -eq 1) ((Info $r) + ' ' + ($r.rows['Spo_SiteAccessVisit'][0] | ConvertTo-Json -Compress))
$r = Run-Collector 'spo-site-access' { & $siteOk; Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @() }) }
Check 'P3 a web without assignments: Active with 0 rows, not truncated' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['State'] -eq 'Active' -and $r.rows['Spo_SiteAccessVisit'][0]['RoleRows'] -eq 0 -and $r.rows['Spo_SiteAccessVisit'][0]['Truncated'] -eq 0) (Info $r)
$r = Run-Collector 'spo-site-access' {
    & $siteOk
    Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @((Ra 3 8 'G1' 'Group 1' @($edit)), (Ra 3 8 'G1' 'Group 1' @($read))) })
    Add-Rule 'getbyid\(3\)/users' (Ans 200 $ownersGroup) }
Check 'P4 a site group that holds two roles is read once' ($r.outcome -eq 'Done' -and (Calls 'getbyid\(3\)/users').Count -eq 1 -and $r.rows['Spo_SiteGroupMember'].Count -eq 1 -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 2) (Info $r)
$r = Run-Collector 'spo-site-access' {
    & $siteOk
    Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @((Ra 3 8 'G1' 'Group 1' @($edit)), (Ra 4 8 'G2' 'Group 2' @($edit))) })
    Add-Rule 'getbyid\(3\)/users' (Ans 404 '{"error":"no group"}'); Add-Rule 'getbyid\(4\)/users' (Ans 200 $ownersGroup) }
Check 'P5 a site group that does not answer (404) is counted in GroupsNotRead, the others are read; not a failure' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['GroupsNotRead'] -eq 1 -and $r.rows['Spo_SiteAccessVisit'][0]['SiteGroups'] -eq 1 -and $r.rows['Spo_SiteGroupMember'].Count -eq 1) (Info $r)
$loop = @{ value = @((Ra 20 1 'i:0#.f|membership|ada@contoso.com' 'Ada' @($read))); 'odata.nextLink' = "$spo/_api/web/roleassignments?`$skiptoken=same" }
$r = Run-Collector 'spo-site-access' { & $siteOk; Add-Rule '/_api/web/roleassignments\?' (Ans 200 $loop) }
Check 'P6 a next link that repeats is an Error, not an endless loop' ($r.outcome -eq 'Error' -and $r.error -match 'paging loop') (Info $r)

# ------------------------------------------------------------ T: expected bad answers are data, real failures are not
$r = Run-Collector 'spo-site-access' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}') }
Check 'T1 site 404: Done, visit row Deleted, no data rows' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['State'] -eq 'Deleted' -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 0 -and (Calls 'roleassignments').Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-access' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'T2 site 423: Done, visit row Locked' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['State'] -eq 'Locked') (Info $r)
$r = Run-Collector 'spo-site-access' { Add-Rule '/_api/site\?' (Ans 410 '{"error":"x"}') }
Check 'T3 another 4xx on the site: outcome Fail, no rows' ($r.outcome -eq 'Fail' -and $r.rows['Spo_SiteAccessVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-access' { & $siteOk; Add-Rule '/_api/web/roleassignments\?' (Ans 403 'denied') }
Check 'T4 assignments denied: outcome Error, nothing kept' ($r.outcome -eq 'Error' -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 0 -and $r.rows['Spo_SiteAccessVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-access' {
    & $siteOk
    Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @((Ra 3 8 'G1' 'Group 1' @($edit))) })
    Add-Rule 'getbyid\(3\)/users' (Ans 500 'boom') }
Check 'T5 a server error while reading a group: outcome Error and no row of the site is kept (no partial site)' ($r.outcome -eq 'Error' -and $r.rows['Spo_SiteRoleAssignment'].Count -eq 0 -and $r.rows['Spo_SiteGroupMember'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-access' { & $siteOk; Add-Rule '/_api/web/roleassignments\?' (Ans 429 'slow' @{ 'Retry-After' = '600' }) }
Check 'T6 throttled for 600 s: outcome Retry with retryAfterSec 600' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600) ((Info $r) + " after=$($r.retryAfterSec)")
foreach ($bad in 'https://www.contoso.com/sites/x', 'https://contoso.sharepoint.com.evil.com/sites/x', 'http://contoso.sharepoint.com/sites/x') {
    $r = Run-Collector 'spo-site-access' { Add-Rule '.' (Ans 200 @{ Id = $siteGuid }) } -Key $bad
    Check "T7 refused without any call: $bad" ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
}
$r = Run-Collector 'spo-site-access' $normal -Key "  $spo/ "
Check 'T8 a site URL with blanks and a trailing slash is accepted and normalised' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteAccessVisit'][0]['SiteUrl'] -eq $spo) (Info $r)
$r = Run-Collector 'spo-site-access' { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $siteGuid; GroupId = 'AAAAAAAA-0000-0000-0000-0000000000A1' }); Add-Rule '/_api/web/roleassignments\?' (Ans 200 @{ value = @() }) }
Check 'T9 a group-connected site: the group id is in the visit row, lower case' ($r.rows['Spo_SiteAccessVisit'][0]['GroupId'] -ceq 'aaaaaaaa-0000-0000-0000-0000000000a1')

# ------------------------------------------------------------ Z: general
$text = [IO.File]::ReadAllText((Join-Path $root 'collectors\spo-site-access.ps1'))
Check 'Z1 the collector only reads: no -Method, -Body or -ReadPost' ($text -notmatch '(?i)-Method\b|-Body\b|-ReadPost')
Check 'Z1 the collector uses the connector functions only' ($text -notmatch '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
Check 'Z2 unverified details are marked VERIFY ON TENANT, and the scope limit (root web only, no unique permissions, no sharing links) is written in the header comments' ($text -match 'VERIFY ON TENANT' -and $text -match '(?i)unique permissions below the root web' -and $text -match '(?i)sharing links')
Check 'Z3 no interpretation in the collector: it never names an "everyone" pattern in code (comments excepted)' ((($text -split "`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n") -notmatch 'spo-grid-all-users|c:0\(')
Check 'Z4 the tables are written by this collector only' (@(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | Where-Object { $_.BaseName -ne 'spo-site-access' -and [IO.File]::ReadAllText($_.FullName) -match 'Spo_SiteRoleAssignment|Spo_SiteGroupMember|Spo_SiteAccessVisit' }).Count -eq 0)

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
