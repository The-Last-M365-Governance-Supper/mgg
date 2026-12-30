# Test-Collectors.ps1 - the six collectors of DESIGN.md section 9, run through Invoke-MggCollectorItem with captured rows.
# No tenant call is possible. With src\lib\Mgg.Http.psm1 present the real module runs and Invoke-WebRequest,
# Invoke-RestMethod and Start-Sleep are replaced by global functions; without it (or with -StandIns) Invoke-MggApi,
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
$collectors = @{}
foreach ($n in 'graph-users', 'spo-sites', 'powerbi-workspaces', 'spo-site-propertybag', 'spo-site-owners', 'spo-site-web', 'graph-user-auth-methods', 'graph-licensing-groups') {
    $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph', 'spo', 'powerbi'
}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$spo = 'https://contoso.sharepoint.com/sites/x'
$guidSite = 'dddddddd-1111-2222-3333-444444444444'; $guidO = 'aaaaaaaa-1111-2222-3333-444444444444'
$guidU = 'bbbbbbbb-1111-2222-3333-444444444444';    $guidS = 'cccccccc-1111-2222-3333-444444444444'
$zeroGuid = '00000000-0000-0000-0000-000000000000'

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

# ------------------------------------------------------------ U: graph-users
$usersOk = {
    Add-Rule 'graph\.microsoft\.com/v1\.0/users\?page=2' (Ans 200 @{ value = @(@{ id = 'u3'; userPrincipalName = 'c@contoso.com'; userType = 'Member'; accountEnabled = $true }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/users\?' (Ans 200 @{
        value = @(
            @{ id = 'u1'; userPrincipalName = 'jane.doe@contoso.com'; displayName = 'Doe, Jane'; mail = 'jane.doe@contoso.com'; userType = 'Member'; accountEnabled = $true; createdDateTime = '2021-03-04T05:06:07Z'; department = 'Finance' },
            @{ id = 'u2'; userPrincipalName = 'guest_fabrikam.com#EXT#@contoso.onmicrosoft.com'; userType = 'Guest'; accountEnabled = $false; externalUserState = 'Accepted' })
        '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/users?page=2' })
}
$r = Run-Collector 'graph-users' $usersOk
$rows = $r.rows['Entra_User']
Check 'U1 graph-users: Done, three rows over two pages' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $global:MggT.Unexpected -eq 0 -and (Calls '/users').Count -eq 2) (Info $r)
Check 'U1 values as returned (id, upn, type, enabled, created, department)' ($rows[0]['Id'] -eq 'u1' -and $rows[0]['UserPrincipalName'] -eq 'jane.doe@contoso.com' -and $rows[0]['UserType'] -eq 'Member' -and
    $rows[0]['AccountEnabled'] -eq $true -and "$($rows[0]['CreatedDateTime'])" -like '2021-03-04*' -and $rows[0]['Department'] -eq 'Finance' -and $rows[1]['UserType'] -eq 'Guest' -and $rows[1]['AccountEnabled'] -eq $false -and $rows[2]['Id'] -eq 'u3')
$first = (Calls '/users')[0].Uri
$selected = @(([regex]::Match($first, '\$select=([^&]+)')).Groups[1].Value -split ',')
Check 'U1 first call: /users with $select and $top=999' ($first -like 'https://graph.microsoft.com/v1.0/users?*' -and $first -match '\$top=999' -and $selected.Count -ge 10 -and $selected -contains 'userPrincipalName' -and $selected -contains 'accountEnabled') $first
$missing = @($selected | Where-Object { $_ -ne 'onPremisesExtensionAttributes' -and -not $rows[1].Contains($_.Substring(0, 1).ToUpperInvariant() + $_.Substring(1)) })
Check 'U1 every selected field is a column, also when Graph left it out (NULL)' ($missing.Count -eq 0 -and $rows[1].Count -eq $selected.Count - 1 + 15 + 4 -and $null -eq $rows[1]['Department'] -and $rows[1].Contains('ExtensionAttribute15') -and $rows[1].Contains('ManagerMail') -and $first -match '\$expand=manager')   # the extension attributes object becomes 15 columns, the manager 4 ($missing -join ',')

$script:seen = [System.Collections.Generic.List[object]]::new()
$r = Run-Collector 'graph-users' $usersOk -FlushAt 2 -OnFlush { param($table, $rows) $script:seen.Add(@{ table = $table; n = @($rows).Count; calls = $global:MggT.Calls.Count }) }
Check 'U2 rows stream: the first page is flushed before the second page is requested' ($r.outcome -eq 'Done' -and $script:seen.Count -eq 1 -and $script:seen[0].n -eq 2 -and $script:seen[0].calls -eq 1 -and
    $script:seen[0].table -eq 'Entra_User' -and $r.rows['Entra_User'].Count -eq 1 -and $r.counts['Entra_User'] -eq 3) "flushes=$($script:seen.Count) calls=$($script:seen[0].calls)"

$r = Run-Collector 'graph-users' {
    Add-Rule 'users\?page=2' (Ans 500 'boom')
    Add-Rule 'graph\.microsoft\.com/v1\.0/users\?' (Ans 200 @{ value = @(@{ id = 'u1' }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/users?page=2' })
}
Check 'U3 second page fails: outcome Error, no rows returned (the load will not be Complete)' ($r.outcome -eq 'Error' -and $r.rows['Entra_User'].Count -eq 0) (Info $r)

# ------------------------------------------------------------ S: spo-sites
$r = Run-Collector 'spo-sites' {
    Add-Rule 'getAllSites\?page=2' (Ans 200 @{ value = @(@{ id = "contoso.sharepoint.com,11111111-AAAA-BBBB-CCCC-000000000003,99999999-0000-0000-0000-000000000003"; webUrl = 'https://contoso.sharepoint.com/sites/c' }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/sites/getAllSites\?' (Ans 200 @{
        value = @(
            @{ id = "contoso.sharepoint.com,$($guidSite.ToUpperInvariant()),99999999-0000-0000-0000-000000000001"; webUrl = 'https://contoso.sharepoint.com/sites/x/'; displayName = 'Site X'; createdDateTime = '2020-01-02T03:04:05Z'; lastModifiedDateTime = '2024-05-06T07:08:09Z'; isPersonalSite = $false },
            @{ id = "contoso-my.sharepoint.com,11111111-aaaa-bbbb-cccc-000000000002,99999999-0000-0000-0000-000000000002"; webUrl = 'https://contoso-my.sharepoint.com/personal/jane_doe_contoso_com'; displayName = 'Doe, Jane'; isPersonalSite = $true },
            @{ id = "contoso-my.sharepoint.com,11111111-aaaa-bbbb-cccc-000000000004,99999999-0000-0000-0000-000000000004"; webUrl = 'https://contoso-my.sharepoint.com/personal/john_doe_contoso_com' })
        '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/sites/getAllSites?page=2' })
}
$rows = $r.rows['Spo_Site']
Check 'S1 spo-sites: Done, four rows over two pages' ($r.outcome -eq 'Done' -and $rows.Count -eq 4 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'S1 SiteId = second part of the Graph id, lower case' ($rows[0]['SiteId'] -ceq $guidSite -and $rows[3]['SiteId'] -ceq '11111111-aaaa-bbbb-cccc-000000000003') "$($rows[0]['SiteId']) $($rows[3]['SiteId'])"
Check 'S1 WebUrl without a trailing slash, name and dates as returned' ($rows[0]['WebUrl'] -eq 'https://contoso.sharepoint.com/sites/x' -and $rows[0]['DisplayName'] -eq 'Site X' -and
    "$($rows[0]['CreatedDateTime'])" -like '2020-01-02*' -and "$($rows[0]['LastModifiedDateTime'])" -like '2024-05-06*') $rows[0]['WebUrl']
Check 'S1 IsPersonalSite as returned' ($rows[0]['IsPersonalSite'] -eq $false -and $rows[1]['IsPersonalSite'] -eq $true -and $rows[0]['IsPersonalSite'] -is [bool])
Check 'S1 IsPersonalSite is never NULL: field left out -> decided by the host' ($rows[2]['IsPersonalSite'] -eq $true -and $rows[3]['IsPersonalSite'] -eq $false -and $rows[3]['IsPersonalSite'] -is [bool])
Check 'S1 exactly the columns of DESIGN.md section 9' ((@($rows[0].Keys) -join ',') -eq 'SiteId,WebUrl,DisplayName,CreatedDateTime,LastModifiedDateTime,IsPersonalSite') (@($rows[0].Keys) -join ',')
$first = (Calls 'getAllSites')[0].Uri
Check 'S1 first call: /sites/getAllSites with $select and $top' ($first -like 'https://graph.microsoft.com/v1.0/sites/getAllSites?*' -and $first -match '\$select=id,webUrl,displayName,createdDateTime,lastModifiedDateTime,isPersonalSite' -and $first -match '\$top=\d+') $first

$r = Run-Collector 'spo-sites' { Add-Rule 'getAllSites' (Ans 403 'denied') }
Check 'S2 getAllSites denied: outcome Error, no rows' ($r.outcome -eq 'Error' -and $r.rows['Spo_Site'].Count -eq 0) (Info $r)

# ------------------------------------------------------------ LG: graph-licensing-groups
$lgA = 'aaaaaaaa-0000-0000-0000-000000000001'; $lgB = 'aaaaaaaa-0000-0000-0000-000000000002'; $lgC = 'aaaaaaaa-0000-0000-0000-000000000003'
$lgRules = {
    Add-Rule "groups/$lgA/members" (Ans 200 @{ value = @(
        @{ '@odata.type' = '#microsoft.graph.user'; id = 'u1'; userPrincipalName = 'jane.doe@contoso.com'; displayName = 'Doe, Jane'; accountEnabled = $true },
        @{ '@odata.type' = '#microsoft.graph.group'; id = 'g9'; displayName = 'Nested' }) })
    Add-Rule "groups/$lgB/members" (Ans 200 @{ value = @() })
    Add-Rule "groups/$lgC/members" (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.user'; id = 'u2'; userPrincipalName = 'john.doe@contoso.com'; accountEnabled = $false }) })
    Add-Rule "groups/$lgC\?" (Ans 200 @{ id = $lgC; displayName = 'Named by id'; assignedLicenses = @() })
    Add-Rule "groups/$lgA\?" (Ans 200 @{ id = $lgA; displayName = 'LIC-E3'; assignedLicenses = @(@{ skuId = 'sku-1'; disabledPlans = @('p1', 'p2') }, @{ skuId = 'sku-2'; disabledPlans = @() }) })
    Add-Rule 'v1\.0/groups\?\$filter=' (Ans 200 @{ value = @(
        @{ id = $lgA; displayName = 'LIC-E3'; groupTypes = @('DynamicMembership'); membershipRule = 'user.extensionAttribute4 -eq "E3"'; licenseProcessingState = @{ state = 'ProcessingComplete' }
           assignedLicenses = @(@{ skuId = 'sku-1'; disabledPlans = @('p1', 'p2') }, @{ skuId = 'sku-2'; disabledPlans = @() }) },
        @{ id = $lgB; displayName = 'LIC-Service'; groupTypes = @(); assignedLicenses = @() }) })
}
$r = Run-Collector 'graph-licensing-groups' $lgRules -Settings @{ groups = @{ filters = @("startswith(displayName,'LIC-')"); ids = @($lgC, $lgA.ToUpperInvariant()) } }
$g = $r.rows['Entra_LicensingGroup']; $gl = $r.rows['Entra_LicensingGroupLicense']; $gm = $r.rows['Entra_LicensingGroupMember']
Check 'LG1 criteria from settings: Done, three groups, each once (a group found by a filter and by id is one row)' ($r.outcome -eq 'Done' -and $g.Count -eq 3 -and $global:MggT.Unexpected -eq 0) (Info $r)
$ga = $g | Where-Object { $_['GroupId'] -eq $lgA }; $gb = $g | Where-Object { $_['GroupId'] -eq $lgB }; $gc = $g | Where-Object { $_['GroupId'] -eq $lgC }
Check 'LG1 Criteria says what found the group' ($ga['Criteria'] -eq "filter: startswith(displayName,'LIC-'); id" -and $gc['Criteria'] -eq 'id') "$($ga['Criteria']) | $($gc['Criteria'])"
Check 'LG1 a group without a licence is kept (it was named), with LicenceCount 0' ($gb['LicenceCount'] -eq 0 -and $gb['MemberCount'] -eq 0 -and $ga['LicenceCount'] -eq 2)
Check 'LG1 group fields: types, rule, processing state, member count' ($ga['GroupTypes'] -eq 'DynamicMembership' -and $ga['MembershipRule'] -like '*extensionAttribute4*' -and $ga['LicenseProcessingState'] -eq 'ProcessingComplete' -and $ga['MemberCount'] -eq 2)
Check 'LG1 one licence row per group and licence, disabled plans joined' ($gl.Count -eq 2 -and ($gl | Where-Object { $_['SkuId'] -eq 'sku-1' })['DisabledPlans'] -eq 'p1;p2' -and ($gl | Where-Object { $_['SkuId'] -eq 'sku-2' })['DisabledPlans'] -eq '')
Check 'LG1 members: direct members with their kind, a nested group is a row and is not followed' ($gm.Count -eq 3 -and ($gm | Where-Object { $_['MemberId'] -eq 'g9' })['ODataType'] -eq '#microsoft.graph.group' -and ($gm | Where-Object { $_['MemberId'] -eq 'u2' })['AccountEnabled'] -eq $false -and (Calls 'groups/g9').Count -eq 0)
$fc = (Calls 'groups\?\$filter=')[0].Uri
Check 'LG1 the filter is sent escaped, with $select' ($fc -match '\$filter=startswith%28displayName%2C%27LIC-%27%29' -and $fc -match '\$select=id,displayName' -and $fc -match 'assignedLicenses') $fc

$r = Run-Collector 'graph-licensing-groups' {
    Add-Rule "groups/$lgA/members" (Ans 200 @{ value = @() })
    Add-Rule 'v1\.0/groups\?\$select=' (Ans 200 @{ value = @(
        @{ id = $lgA; displayName = 'Gives a licence'; assignedLicenses = @(@{ skuId = 'sku-1'; disabledPlans = @() }) },
        @{ id = $lgB; displayName = 'Plain group'; assignedLicenses = @() }) })
}
Check 'LG2 no criteria: every group is read, those with a licence are kept' ($r.outcome -eq 'Done' -and $r.rows['Entra_LicensingGroup'].Count -eq 1 -and $r.rows['Entra_LicensingGroup'][0]['Criteria'] -eq 'has a licence' -and (Calls "groups/$lgB/members").Count -eq 0) (Info $r)

$r = Run-Collector 'graph-licensing-groups' { } -Settings @{ groups = @{ ids = @('not-an-id') } }
Check 'LG3 a value in groups.ids that is not an id: outcome Error, no call, no rows' ($r.outcome -eq 'Error' -and $global:MggT.Calls.Count -eq 0 -and $r.rows['Entra_LicensingGroup'].Count -eq 0) (Info $r)
# ------------------------------------------------------------ W: powerbi-workspaces
function New-WorkspacePage([int]$From, [int]$Count) {
    $sb = [Text.StringBuilder]::new('{"@odata.context":"ctx","value":[')
    for ($i = 0; $i -lt $Count; $i++) {
        if ($i) { $null = $sb.Append(',') }
        $null = $sb.Append('{"id":"ws-').Append($From + $i).Append('","name":"Workspace ').Append($From + $i).Append('","type":"Workspace","state":"Active","isReadOnly":false,"isOnDedicatedCapacity":true,"capacityId":"CAP-1","@odata.note":"x"}')
    }
    $sb.Append(']}').ToString()
}
# The end of the list is an EMPTY page (a short page can be a server-side page cap, not the end): a short first page is followed by one call at $skip=3, which comes back empty.
$r = Run-Collector 'powerbi-workspaces' { Add-Rule 'api\.powerbi\.com/v1\.0/myorg/admin/groups\?' (@((Ans 200 (New-WorkspacePage 0 3)), (Ans 200 '{"value":[]}'))) }
$rows = $r.rows['PowerBi_Workspace']
Check 'W1 powerbi-workspaces: a short first page is followed by one more call that comes back empty, then it ends' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and (Calls 'admin/groups').Count -eq 2 -and (Calls 'admin/groups')[1].Uri -match 'skip=3$' -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'W1 first call: /admin/groups?$top=5000&$skip=0' ((Calls 'admin/groups')[0].Uri -eq 'https://api.powerbi.com/v1.0/myorg/admin/groups?$top=5000&$skip=0') (Calls 'admin/groups')[0].Uri
Check 'W1 every returned field is a column, annotations are not' ($rows[0]['Id'] -eq 'ws-0' -and $rows[0]['Name'] -eq 'Workspace 0' -and $rows[0]['Type'] -eq 'Workspace' -and $rows[0]['State'] -eq 'Active' -and
    $rows[0]['IsReadOnly'] -eq $false -and $rows[0]['IsOnDedicatedCapacity'] -eq $true -and $rows[0]['CapacityId'] -eq 'CAP-1' -and $rows[0].Count -eq 7) (@($rows[0].Keys) -join ',')

$r = Run-Collector 'powerbi-workspaces' {
    Add-Rule 'admin/groups\?\$top=5000&\$skip=5003$' (Ans 200 '{"value":[]}')
    Add-Rule 'admin/groups\?\$top=5000&\$skip=5000$' (Ans 200 (New-WorkspacePage 5000 3))
    Add-Rule 'admin/groups\?\$top=5000&\$skip=0$' (Ans 200 (New-WorkspacePage 0 5000))
}
$rows = $r.rows['PowerBi_Workspace']
Check 'W2 a full page is followed by $skip=5000; the short page is followed by $skip=5003, which is empty and ends it' ($r.outcome -eq 'Done' -and $rows.Count -eq 5003 -and (Calls 'admin/groups').Count -eq 3 -and $global:MggT.Unexpected -eq 0 -and
    $rows[4999]['Id'] -eq 'ws-4999' -and $rows[5002]['Id'] -eq 'ws-5002') ((Info $r) + " rows=$($rows.Count) calls=$((Calls 'admin/groups').Count)")

# W5: a server-side page cap. The service answers 3000 rows for $top=5000 although more follow; the next $skip is what came (3000), not $top, and the empty page ends it.
$r = Run-Collector 'powerbi-workspaces' {
    Add-Rule 'admin/groups\?\$top=5000&\$skip=5000$' (Ans 200 '{"value":[]}')
    Add-Rule 'admin/groups\?\$top=5000&\$skip=3000$' (Ans 200 (New-WorkspacePage 3000 2000))
    Add-Rule 'admin/groups\?\$top=5000&\$skip=0$' (Ans 200 (New-WorkspacePage 0 3000))
}
Check 'W5 a service that caps its pages (3000 rows for $top=5000): all 5000 workspaces are read, the load is not cut after page 1' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_Workspace'].Count -eq 5000 -and (Calls 'admin/groups').Count -eq 3 -and $global:MggT.Unexpected -eq 0 -and
    $r.rows['PowerBi_Workspace'][4999]['Id'] -eq 'ws-4999') ((Info $r) + " rows=$($r.rows['PowerBi_Workspace'].Count) calls=$((Calls 'admin/groups').Count)")
# W6: a service that ignores $skip answers the same page again: an error, not an endless loop and not a double count
$r = Run-Collector 'powerbi-workspaces' { Add-Rule 'admin/groups\?' (@((Ans 200 (New-WorkspacePage 0 3)), (Ans 200 (New-WorkspacePage 0 3)), (Ans 500 'runaway: a paging guard is missing'))) }
Check 'W6 a service that ignores $skip (the same page twice) ends the collector with an error' ($r.outcome -eq 'Error' -and $r.error -match 'paging loop' -and (Calls 'admin/groups').Count -eq 2) (Info $r)

$r = Run-Collector 'powerbi-workspaces' {
    Add-Rule 'admin/groups\?\$top=5000&\$skip=5000$' (Ans 200 '{"value":[]}')
    Add-Rule 'admin/groups\?\$top=5000&\$skip=0$' (Ans 200 (New-WorkspacePage 0 5000))
}
Check 'W3 exactly one full page: the empty second page ends it' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_Workspace'].Count -eq 5000 -and (Calls 'admin/groups').Count -eq 2) (Info $r)

$r = Run-Collector 'powerbi-workspaces' { Add-Rule 'admin/groups' (Ans 429 'slow down' @{ 'Retry-After' = '900' }) }
Check 'W4 throttled beyond the wait limit: outcome Retry, retryAfterSec 900, no sleep' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 900 -and $global:MggT.Sleeps.Count -eq 0 -and (Calls 'admin/groups').Count -eq 1) ((Info $r) + " after=$($r.retryAfterSec)")

# ------------------------------------------------------------ P: spo-site-propertybag
$siteOk = { Add-Rule '/_api/site\?\$select=Id,GroupId$' (Ans 200 @{ Id = $guidSite.ToUpperInvariant(); GroupId = $guidO.ToUpperInvariant() }) }
$r = Run-Collector 'spo-site-propertybag' {
    & $siteOk
    Add-Rule '/_api/web/AllProperties$' (Ans 200 ('{"odata.metadata":"https://contoso.sharepoint.com/sites/x/_api/$metadata#x","vti_x005f_indexedpropertykeys":"abc","Custom_x005f_Setting_x005f_1":"VALUE-1",' +
        '"Other_x005f_Product":"VALUE-4","OData__x005f_hidden":"h","GroupId":"' + $guidO + '","Count_x0020_Of":7,"Flag":true,"Empty":null,"When":"2024-05-06T07:08:09Z"}'))
}
$bag = $r.rows['Spo_SitePropertyBag']; $visit = $r.rows['Spo_SitePropertyBagVisit']
$byKey = @{}; foreach ($b in $bag) { $byKey[$b['PropertyKey']] = $b }
Check 'P1 propertybag: Done, one row per key, annotation left out' ($r.outcome -eq 'Done' -and $bag.Count -eq 9 -and $global:MggT.Unexpected -eq 0 -and -not $byKey.ContainsKey('odata.metadata')) ((Info $r) + " rows=$($bag.Count)")
Check 'P1 keys are decoded, the raw name is kept' ($byKey['Custom_Setting_1']['PropertyKeyRaw'] -eq 'Custom_x005f_Setting_x005f_1' -and $byKey['_hidden']['PropertyKeyRaw'] -eq 'OData__x005f_hidden' -and
    $byKey['Count Of']['PropertyKeyRaw'] -eq 'Count_x0020_Of' -and $byKey.ContainsKey('vti_indexedpropertykeys')) (@($byKey.Keys) -join ',')
Check 'P1 EVERY value is written, whatever the key' ($byKey['Custom_Setting_1']['PropertyValue'] -eq 'VALUE-1' -and $byKey['Other_Product']['PropertyValue'] -eq 'VALUE-4' -and $byKey['_hidden']['PropertyValue'] -eq 'h' -and $byKey['GroupId']['PropertyValue'] -eq $guidO)
Check 'P1 values are text: number, boolean, null, date-like string' ($byKey['Count Of']['PropertyValue'] -ceq '7' -and $byKey['Flag']['PropertyValue'] -ceq 'true' -and $null -eq $byKey['Empty']['PropertyValue'] -and
    $byKey['When']['PropertyValue'] -is [string] -and $byKey['When']['PropertyValue'] -like '2024-05-06T07:08:09*Z') "$($byKey['Count Of']['PropertyValue']) $($byKey['Flag']['PropertyValue']) $($byKey['When']['PropertyValue'])"
Check 'P1 rows carry SiteId (lower case) and SiteUrl; sorted by key' (@($bag | Where-Object { $_['SiteId'] -cne $guidSite -or $_['SiteUrl'] -ne $spo }).Count -eq 0 -and
    ((@($bag | ForEach-Object { $_['PropertyKey'] }) -join '|') -eq (@($bag | ForEach-Object { $_['PropertyKey'] } | Sort-Object) -join '|')))
Check 'P1 columns of the row' ((@($bag[0].Keys) -join ',') -eq 'SiteId,SiteUrl,PropertyKey,PropertyKeyRaw,PropertyValue') (@($bag[0].Keys) -join ',')
Check 'P1 visit row: Active, KeyCount, site and group id' ($visit.Count -eq 1 -and $visit[0]['State'] -eq 'Active' -and $visit[0]['KeyCount'] -eq 9 -and $visit[0]['SiteId'] -ceq $guidSite -and $visit[0]['SiteUrl'] -eq $spo -and $visit[0]['GroupId'] -ceq $guidO)
Check 'P1 the site call is /_api/site?$select=Id,GroupId on the site' ((Calls '/_api/site\?')[0].Uri -eq "$spo/_api/site?`$select=Id,GroupId" -and $global:MggT.Calls.Count -eq 2) (Calls '/_api/site\?')[0].Uri

$r = Run-Collector 'spo-site-propertybag' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}'); Add-Rule 'AllProperties' (Ans 200 @{ a = 'b' }) }
$visit = $r.rows['Spo_SitePropertyBagVisit']
Check 'P2 site 404: Done, visit row Deleted, no bag rows, the bag is not asked for' ($r.outcome -eq 'Done' -and $visit.Count -eq 1 -and $visit[0]['State'] -eq 'Deleted' -and $null -eq $visit[0]['SiteId'] -and $visit[0]['SiteUrl'] -eq $spo -and
    $null -eq $visit[0]['KeyCount'] -and $r.rows['Spo_SitePropertyBag'].Count -eq 0 -and (Calls 'AllProperties').Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-propertybag' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'P2 site 423: Done, visit row Locked' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePropertyBagVisit'][0]['State'] -eq 'Locked' -and $r.rows['Spo_SitePropertyBag'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-propertybag' { Add-Rule '/_api/site\?' (Ans 410 '{"error":"x"}') }
Check 'P2 NC another 4xx on the site is not data: outcome Fail, no rows' ($r.outcome -eq 'Fail' -and $r.rows['Spo_SitePropertyBagVisit'].Count -eq 0) (Info $r)

$r = Run-Collector 'spo-site-propertybag' { & $siteOk; Add-Rule 'AllProperties' (Ans 403 'denied') }
Check 'P3 bag denied: outcome Error, nothing kept' ($r.outcome -eq 'Error' -and $r.rows['Spo_SitePropertyBag'].Count -eq 0 -and $r.rows['Spo_SitePropertyBagVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-propertybag' { & $siteOk; Add-Rule 'AllProperties' (Ans 429 'slow' @{ 'Retry-After' = '600' }) }
Check 'P3 bag throttled for 600 s: outcome Retry with retryAfterSec 600' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600) ((Info $r) + " after=$($r.retryAfterSec)")
$r = Run-Collector 'spo-site-propertybag' { & $siteOk; Add-Rule 'AllProperties' (Ans 200 '{"odata.metadata":"m"}') }
Check 'P3 empty bag: Active with KeyCount 0' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePropertyBag'].Count -eq 0 -and $r.rows['Spo_SitePropertyBagVisit'][0]['KeyCount'] -eq 0 -and $r.rows['Spo_SitePropertyBagVisit'][0]['State'] -eq 'Active') (Info $r)

$r = Run-Collector 'spo-site-propertybag' { & $siteOk; Add-Rule 'AllProperties' (Ans 200 '{"Keys":"k","Values":"v","Count":"3","SyncRoot":"s","Zeta":"z"}') }
$got = @($r.rows['Spo_SitePropertyBag'] | ForEach-Object { "$($_['PropertyKey'])=$($_['PropertyValue'])" }) -join ','
Check 'P5 properties named Keys, Values, Count are rows like any other' ($r.outcome -eq 'Done' -and $got -eq 'Count=3,Keys=k,SyncRoot=s,Values=v,Zeta=z' -and $r.rows['Spo_SitePropertyBagVisit'][0]['KeyCount'] -eq 5) ((Info $r) + " $got")
$r = Run-Collector 'powerbi-workspaces' { Add-Rule 'admin/groups' (@((Ans 200 '{"value":[{"id":"ws-1","keys":"k","count":2,"values":"v"}]}'), (Ans 200 '{"value":[]}'))) }
$got = @($r.rows['PowerBi_Workspace'][0].GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ','
Check 'P5 workspace fields named keys, count, values are columns like any other' ($r.outcome -eq 'Done' -and $got -eq 'Id=ws-1,Keys=k,Count=2,Values=v') ((Info $r) + " $got")

foreach ($n in 'spo-site-propertybag', 'spo-site-owners', 'spo-site-web') {
    $r = Run-Collector $n { Add-Rule '.' (Ans 200 @{ Id = $guidSite }) } -Key 'https://www.contoso.com/sites/x'
    Check "P4 ${n}: a key that is not a SharePoint Online site URL is Fail without any call" ($r.outcome -eq 'Fail' -and $r.error -match 'not a SharePoint Online site URL' -and $global:MggT.Calls.Count -eq 0) (Info $r)
}
$r = Run-Collector 'spo-site-web' { & $siteOk; Add-Rule '/_api/web\?' (Ans 200 @{ Title = 'T' }) } -Key "  $spo/ "
Check 'P4 NC a site URL with blanks and a trailing slash is accepted and normalised' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteWeb'][0]['SiteUrl'] -eq $spo -and (Calls '/_api/site\?')[0].Uri -like "$spo/_api/site*") (Info $r)

# ------------------------------------------------------------ O: spo-site-owners
$adminsRule = {
    Add-Rule 'siteusers\?' (Ans 200 @{ value = @(
        @{ Id = 5; Title = 'X Owners'; Email = 'x@contoso.com'; LoginName = "c:0o.c|federateddirectoryclaimprovider|${guidO}_o"; PrincipalType = 4; IsSiteAdmin = $true },
        @{ Id = 11; Title = 'Doe, Jane'; Email = 'jane.doe@contoso.com'; LoginName = 'i:0#.f|membership|jane.doe@contoso.com'; PrincipalType = 1; IsSiteAdmin = $true; UserPrincipalName = 'jane.doe@contoso.com'; AadObjectId = @{ NameId = $guidU.ToUpperInvariant(); NameIdIssuer = 'urn:federation:microsoftonline' } },
        @{ Id = 12; Title = 'Sec'; LoginName = "c:0t.c|tenant|$guidS"; PrincipalType = 4; IsSiteAdmin = $true },
        @{ Id = 13; Title = 'X Members'; LoginName = "c:0o.c|federateddirectoryclaimprovider|$guidO"; PrincipalType = 4; IsSiteAdmin = $true }) })
}
$r = Run-Collector 'spo-site-owners' {
    & $siteOk; & $adminsRule
    Add-Rule 'AssociatedOwnerGroup/users\?page=2' (Ans 200 @{ value = @(
        @{ Id = 21; Title = 'Guest'; LoginName = 'i:0#.f|membership|guest_fabrikam.com#ext#@contoso.onmicrosoft.com'; PrincipalType = 1 },
        @{ Id = 22; Title = 'App'; LoginName = 'i:0i.t|00000003-0000-0ff1-ce00-000000000000|app@sharepoint'; PrincipalType = 1 }) })
    Add-Rule 'AssociatedOwnerGroup/users\?' (Ans 200 @{ value = @(
        @{ Id = 11; Title = 'Doe, Jane'; LoginName = 'i:0#.f|membership|jane.doe@contoso.com'; PrincipalType = 1; AadObjectId = @{ NameId = $guidU } },
        @{ Id = 7; Title = 'Nested SharePoint group'; LoginName = 'Nested SharePoint group'; PrincipalType = 8 },
        @{ Id = 8; Title = 'Everyone'; LoginName = 'c:0(.s|true'; PrincipalType = 4 },
        @{ Id = 9; Title = 'Everyone except external users'; LoginName = "c:0-.f|rolemanager|spo-grid-all-users/$($tenant.id)"; PrincipalType = 4 })
        'odata.nextLink' = "$spo/_api/web/AssociatedOwnerGroup/users?page=2" })
}
$own = $r.rows['Spo_SiteOwner']; $visit = $r.rows['Spo_SiteOwnerVisit']
$adm = @($own | Where-Object { $_['Role'] -eq 'SiteAdmin' }); $grp = @($own | Where-Object { $_['Role'] -eq 'OwnersGroup' })
Check 'O1 owners: Done, four admins and six owners group members (two pages)' ($r.outcome -eq 'Done' -and $adm.Count -eq 4 -and $grp.Count -eq 6 -and $own.Count -eq 10 -and $global:MggT.Unexpected -eq 0) ((Info $r) + " admins=$($adm.Count) owners=$($grp.Count)")
Check 'O1 Microsoft 365 group claims: _o = owners, plain = members, GroupId and ObjectId from the claim' ($adm[0]['PrincipalType'] -eq 'm365group-owners' -and $adm[0]['GroupId'] -ceq $guidO -and $adm[0]['ObjectId'] -ceq $guidO -and
    $adm[3]['PrincipalType'] -eq 'm365group-members' -and $adm[3]['GroupId'] -ceq $guidO) (($adm | ForEach-Object { "$($_['PrincipalType'])/$($_['ObjectId'])" }) -join ' ')
Check 'O1 user: ObjectId from AadObjectId.NameId (lower case), login, id, name, mail, UPN' ($adm[1]['PrincipalType'] -eq 'user' -and $adm[1]['ObjectId'] -ceq $guidU -and $null -eq $adm[1]['GroupId'] -and $adm[1]['SpUserId'] -eq 11 -and
    $adm[1]['Login'] -eq 'i:0#.f|membership|jane.doe@contoso.com' -and $adm[1]['DisplayName'] -eq 'Doe, Jane' -and $adm[1]['Email'] -eq 'jane.doe@contoso.com' -and $adm[1]['Upn'] -eq 'jane.doe@contoso.com')
Check 'O1 security group claim: ObjectId from the claim' ($adm[2]['PrincipalType'] -eq 'securitygroup' -and $adm[2]['ObjectId'] -ceq $guidS -and $null -eq $adm[2]['GroupId'])
Check 'O1 owners group: user, SharePoint group, everyone, everyone except external, guest, app' ((($grp | ForEach-Object { $_['PrincipalType'] }) -join ',') -eq 'user,spgroup,everyone,everyone-except-external,guest,app' -and
    $null -eq $grp[1]['ObjectId'] -and $null -eq $grp[4]['ObjectId']) (($grp | ForEach-Object { $_['PrincipalType'] }) -join ',')
Check 'O1 rows carry SiteId and SiteUrl; columns as in DESIGN.md section 9' (@($own | Where-Object { $_['SiteId'] -cne $guidSite -or $_['SiteUrl'] -ne $spo }).Count -eq 0 -and
    (@($own[0].Keys) -join ',') -eq 'SiteId,SiteUrl,Role,Login,PrincipalType,ObjectId,GroupId,SpUserId,DisplayName,Email,Upn') (@($own[0].Keys) -join ',')
Check 'O1 visit row: Active, HasOwnersGroup, site group id' ($visit.Count -eq 1 -and $visit[0]['State'] -eq 'Active' -and $visit[0]['HasOwnersGroup'] -eq $true -and $visit[0]['SiteId'] -ceq $guidSite -and $visit[0]['GroupId'] -ceq $guidO)
Check 'O1 admins are asked for with the IsSiteAdmin filter; the owners group next link is followed' ((Calls 'siteusers\?')[0].Uri -match '\$filter=IsSiteAdmin eq true' -and (Calls 'AssociatedOwnerGroup').Count -eq 2) (Calls 'siteusers\?')[0].Uri

$r = Run-Collector 'spo-site-owners' {
    Add-Rule '/_api/site\?' (Ans 200 @{ Id = $guidSite; GroupId = $zeroGuid }); & $adminsRule
    Add-Rule 'AssociatedOwnerGroup/users' (Ans 404 '{"error":"no group"}')
}
$visit = $r.rows['Spo_SiteOwnerVisit']
Check 'O2 no owners group (404): Done, HasOwnersGroup false, admins still written, empty group id is NULL' ($r.outcome -eq 'Done' -and $visit[0]['HasOwnersGroup'] -eq $false -and $visit[0]['HasOwnersGroup'] -is [bool] -and $visit[0]['State'] -eq 'Active' -and
    $null -eq $visit[0]['GroupId'] -and @($r.rows['Spo_SiteOwner'] | Where-Object { $_['Role'] -eq 'OwnersGroup' }).Count -eq 0 -and @($r.rows['Spo_SiteOwner']).Count -eq 4) (Info $r)
$r = Run-Collector 'spo-site-owners' { & $siteOk; Add-Rule 'siteusers\?' (Ans 200 @{ value = @() }); Add-Rule 'AssociatedOwnerGroup/users' (Ans 200 '{"odata.null":true}') }
Check 'O2 no owners group (200 without a value list): HasOwnersGroup false, no rows' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteOwnerVisit'][0]['HasOwnersGroup'] -eq $false -and $r.rows['Spo_SiteOwner'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-owners' { & $siteOk; Add-Rule 'siteusers\?' (Ans 200 @{ value = @() }); Add-Rule 'AssociatedOwnerGroup/users' (Ans 200 @{ value = @() }) }
Check 'O2 NC an owners group without members: HasOwnersGroup true' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteOwnerVisit'][0]['HasOwnersGroup'] -eq $true -and $r.rows['Spo_SiteOwner'].Count -eq 0) (Info $r)

$r = Run-Collector 'spo-site-owners' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}') }
Check 'O3 site 404: Done, visit row Deleted, no principals, one call' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteOwnerVisit'][0]['State'] -eq 'Deleted' -and $r.rows['Spo_SiteOwner'].Count -eq 0 -and $global:MggT.Calls.Count -eq 1) (Info $r)
$r = Run-Collector 'spo-site-owners' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'O3 site 423: Done, visit row Locked' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteOwnerVisit'][0]['State'] -eq 'Locked' -and $null -eq $r.rows['Spo_SiteOwnerVisit'][0]['HasOwnersGroup']) (Info $r)
$r = Run-Collector 'spo-site-owners' { & $siteOk; & $adminsRule; Add-Rule 'AssociatedOwnerGroup/users' (Ans 500 'boom') }
Check 'O3 owners group call fails: outcome Error, the admins already read are not kept' ($r.outcome -eq 'Error' -and $r.rows['Spo_SiteOwner'].Count -eq 0 -and $r.rows['Spo_SiteOwnerVisit'].Count -eq 0) (Info $r)

# ------------------------------------------------------------ B: spo-site-web
$r = Run-Collector 'spo-site-web' {
    & $siteOk
    Add-Rule '/_api/web\?\$select=' (Ans 200 @{ Title = 'Site X'; Language = 1033; Created = '2020-01-02T03:04:05'; LastItemModifiedDate = '2024-05-06T07:08:09Z'
        RegionalSettings = @{ TimeZone = @{ Id = 4; Description = '(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna' } } })
}
$w = $r.rows['Spo_SiteWeb']
Check 'B1 web: Done, one row, Active' ($r.outcome -eq 'Done' -and $w.Count -eq 1 -and $w[0]['State'] -eq 'Active' -and $w[0]['SiteId'] -ceq $guidSite -and $w[0]['SiteUrl'] -eq $spo -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'B1 title, language, time zone, dates' ($w[0]['Title'] -eq 'Site X' -and $w[0]['Language'] -eq 1033 -and $w[0]['Language'] -is [int] -and $w[0]['TimeZoneId'] -eq 4 -and $w[0]['TimeZoneDescription'] -like '(UTC+01:00) Amsterdam*' -and
    "$($w[0]['Created'])" -like '2020-01-02*' -and "$($w[0]['LastItemModifiedDate'])" -like '2024-05-06*' -and $w[0]['GroupId'] -ceq $guidO)
Check 'B1 columns of the row' ((@($w[0].Keys) -join ',') -eq 'SiteId,SiteUrl,State,GroupId,Title,Language,TimeZoneId,TimeZoneDescription,Created,LastItemModifiedDate') (@($w[0].Keys) -join ',')
$u = (Calls '/_api/web\?')[0].Uri
Check 'B1 one web call with $select and $expand=RegionalSettings/TimeZone' ($global:MggT.Calls.Count -eq 2 -and $u -match '\$select=Title,Language,Created,LastItemModifiedDate' -and $u -match '\$expand=RegionalSettings/TimeZone') $u

$r = Run-Collector 'spo-site-web' { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $guidSite; GroupId = $zeroGuid }); Add-Rule '/_api/web\?' (Ans 200 @{ Title = 'No regional settings'; Language = 1043 }) }
$w = $r.rows['Spo_SiteWeb']
Check 'B2 parts that are missing stay NULL, the row is still Active' ($r.outcome -eq 'Done' -and $w[0]['State'] -eq 'Active' -and $w[0]['Language'] -eq 1043 -and $null -eq $w[0]['TimeZoneId'] -and $null -eq $w[0]['TimeZoneDescription'] -and
    $null -eq $w[0]['Created'] -and $null -eq $w[0]['GroupId']) (Info $r)
$r = Run-Collector 'spo-site-web' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}') }
$w = $r.rows['Spo_SiteWeb']
Check 'B3 site 404: Done, row Deleted with NULL details, one call' ($r.outcome -eq 'Done' -and $w.Count -eq 1 -and $w[0]['State'] -eq 'Deleted' -and $null -eq $w[0]['SiteId'] -and $null -eq $w[0]['Title'] -and $global:MggT.Calls.Count -eq 1) (Info $r)
$r = Run-Collector 'spo-site-web' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'B3 site 423: Done, row Locked' ($r.outcome -eq 'Done' -and $r.rows['Spo_SiteWeb'][0]['State'] -eq 'Locked') (Info $r)
$r = Run-Collector 'spo-site-web' { Add-Rule '/_api/site\?' (Ans 200 '{}') }
Check 'B3 NC a site answer without an id is an Error, not an Active row' ($r.outcome -eq 'Error' -and $r.rows['Spo_SiteWeb'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-web' { & $siteOk; Add-Rule '/_api/web\?' (Ans 404 '{"error":"x"}') }
Check 'B3 NC 404 on the web call is not allowed: outcome Fail, no row' ($r.outcome -eq 'Fail' -and $r.rows['Spo_SiteWeb'].Count -eq 0) (Info $r)

# ------------------------------------------------------------ A: graph-user-auth-methods
$am = 'graph-user-auth-methods'
$amUri = "graph\.microsoft\.com/v1\.0/users/$guidU/authentication/methods"
$r = Run-Collector $am {
    Add-Rule "$amUri\?page=2" (Ans 200 @{ value = @(
        @{ '@odata.type' = '#microsoft.graph.emailAuthenticationMethod'; id = 'm4'; emailAddress = 'jane.doe@contoso.com' },
        @{ '@odata.type' = '#microsoft.graph.fido2AuthenticationMethod'; id = 'm5'; displayName = 'Key 1'; createdDateTime = '2024-02-03T04:05:06Z'; aaGuid = 'abc' }) })
    Add-Rule $amUri (Ans 200 @{
        value = @(
            @{ '@odata.type' = '#microsoft.graph.passwordAuthenticationMethod'; id = '28c10230-6103-485e-b985-444c60001490'; createdDateTime = $null },
            @{ '@odata.type' = '#microsoft.graph.microsoftAuthenticatorAuthenticationMethod'; id = 'm2'; displayName = 'Pixel'; createdDateTime = '2023-01-02T03:04:05Z'; deviceTag = 'SoftwareTokenActivated' },
            @{ '@odata.type' = '#microsoft.graph.phoneAuthenticationMethod'; id = 'm3'; phoneNumber = '+1 5555550100'; phoneType = 'mobile'; smsSignInState = 'notSupported' })
        '@odata.nextLink' = "https://graph.microsoft.com/v1.0/users/$guidU/authentication/methods?page=2" })
} -Key $guidU
$mm = $r.rows['Entra_UserAuthMethod']; $mv = $r.rows['Entra_UserAuthMethodVisit']
Check 'A1 auth methods: Done, five rows over two pages, one visit row' ($r.outcome -eq 'Done' -and $mm.Count -eq 5 -and $mv.Count -eq 1 -and $global:MggT.Unexpected -eq 0 -and (Calls '/authentication/methods').Count -eq 2) ((Info $r) + " rows=$($mm.Count)")
Check 'A1 the call is /users/{id}/authentication/methods' ((Calls '/authentication/methods')[0].Uri -eq "https://graph.microsoft.com/v1.0/users/$guidU/authentication/methods") (Calls '/authentication/methods')[0].Uri
Check 'A1 MethodType = @odata.type without #microsoft.graph.' ((($mm | ForEach-Object { $_['MethodType'] }) -join ',') -eq 'passwordAuthenticationMethod,microsoftAuthenticatorAuthenticationMethod,phoneAuthenticationMethod,emailAuthenticationMethod,fido2AuthenticationMethod') (($mm | ForEach-Object { $_['MethodType'] }) -join ',')
Check 'A1 UserId and the created date when present; the answer of Graph carried more (ids, names, phone, mail, device fields) and none of it was kept' (@($mm | Where-Object { $_['UserId'] -cne $guidU }).Count -eq 0 -and "$($mm[1]['CreatedDateTime'])" -like '2023-01-02*' -and "$($mm[4]['CreatedDateTime'])" -like '2024-02-03*' -and $null -eq $mm[0]['CreatedDateTime'])
$removed = 'MethodId', 'DisplayName', 'PhoneNumber', 'PhoneType', 'EmailAddress', 'Detail'
Check 'A1 NEVER LANDED: no method row has a method id, display name, phone number, phone type, mail address or method object, not even an empty one' (@($mm | ForEach-Object { $row = $_; $removed | Where-Object { $row.Contains($_) } }).Count -eq 0 -and "$(($mm | ForEach-Object { $_ | ConvertTo-Json -Compress -Depth 4 }) -join ' ')" -notmatch '5555550100|jane\.doe|Pixel|Key 1|deviceTag|aaGuid')
$amSource = [IO.File]::ReadAllText((Join-Path $root 'collectors\graph-user-auth-methods.ps1'))
$amWrite = [regex]::Match($amSource, '(?s)Write-MggRow -Table Entra_UserAuthMethod (?:-Require MethodType )?-Row \(\[ordered\]@\{(.*?)\r?\n\s*\}\)').Groups[1].Value
Check 'A1 NEVER LANDED (the code): the one Write-MggRow of the method table names UserId, MethodType and CreatedDateTime and none of the removed columns' ($amWrite -match 'UserId' -and $amWrite -match 'MethodType' -and $amWrite -match 'CreatedDateTime' -and @($removed | Where-Object { $amWrite -match "\b$_\b" }).Count -eq 0) $amWrite
Check 'A1 NEVER LANDED (control): a row that has a phone number is recognised by the same check' (@([ordered]@{ UserId = 'u'; PhoneNumber = '+1' } | ForEach-Object { $row = $_; $removed | Where-Object { $row.Contains($_) } }).Count -eq 1 -and 'Write-MggRow -Table Entra_UserAuthMethod -Row ([ordered]@{ UserId = 1; EmailAddress = $m[''emailAddress''] })' -match '\bEmailAddress\b')
Check 'A1 visit row: Active with MethodCount 5' ($mv[0]['UserId'] -ceq $guidU -and $mv[0]['State'] -eq 'Active' -and $mv[0]['MethodCount'] -eq 5 -and (@($mv[0].Keys) -join ',') -eq 'UserId,State,MethodCount')
Check 'A1 columns of a method row' ((@($mm[0].Keys) -join ',') -eq 'UserId,MethodType,CreatedDateTime') (@($mm[0].Keys) -join ',')

$r = Run-Collector $am { Add-Rule $amUri (Ans 200 @{ value = @() }) } -Key $guidU
Check 'A2 a user without methods: Active, MethodCount 0, no method rows' ($r.outcome -eq 'Done' -and $r.rows['Entra_UserAuthMethod'].Count -eq 0 -and $r.rows['Entra_UserAuthMethodVisit'][0]['State'] -eq 'Active' -and $r.rows['Entra_UserAuthMethodVisit'][0]['MethodCount'] -eq 0) (Info $r)
$r = Run-Collector $am { Add-Rule $amUri (Ans 404 '{"error":{"code":"Request_ResourceNotFound"}}') } -Key $guidU
$mv = $r.rows['Entra_UserAuthMethodVisit']
Check 'A3 user deleted since the sweep (404): Done, one NotFound visit row, no method rows, one call' ($r.outcome -eq 'Done' -and $mv.Count -eq 1 -and $mv[0]['State'] -eq 'NotFound' -and $mv[0]['UserId'] -ceq $guidU -and $null -eq $mv[0]['MethodCount'] -and $r.rows['Entra_UserAuthMethod'].Count -eq 0 -and $global:MggT.Calls.Count -eq 1) (Info $r)
$r = Run-Collector $am { Add-Rule $amUri (Ans 429 'slow' @{ 'Retry-After' = '600' }) } -Key $guidU
Check 'A4 throttled for 600 s: outcome Retry with retryAfterSec 600, no rows, no sleep' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600 -and $r.rows['Entra_UserAuthMethod'].Count -eq 0 -and $r.rows['Entra_UserAuthMethodVisit'].Count -eq 0 -and $global:MggT.Sleeps.Count -eq 0) ((Info $r) + " after=$($r.retryAfterSec)")
$r = Run-Collector $am { Add-Rule $amUri (Ans 403 'denied') } -Key $guidU
Check 'A5 permission missing (403): outcome Error, nothing kept' ($r.outcome -eq 'Error' -and $r.rows['Entra_UserAuthMethodVisit'].Count -eq 0) (Info $r)
$r = Run-Collector $am { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key 'not-a-guid'
Check 'A6 a key that is not a user object id is Fail without any call' ($r.outcome -eq 'Fail' -and $r.error -match 'not a user object id' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector $am {
    Add-Rule "$amUri\?page=2" (Ans 404 'gone')
    Add-Rule $amUri (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.passwordAuthenticationMethod'; id = 'm1' }); '@odata.nextLink' = "https://graph.microsoft.com/v1.0/users/$guidU/authentication/methods?page=2" })
} -Key $guidU
Check 'A7 NC a 404 on a later page is not "NotFound": outcome Fail, no rows' ($r.outcome -eq 'Fail' -and $r.rows['Entra_UserAuthMethodVisit'].Count -eq 0 -and $r.rows['Entra_UserAuthMethod'].Count -eq 0) (Info $r)
Check 'A8 header: visit, graph, policy patient, keys read the current user table (enabled members)' ($collectors[$am].Shape -eq 'visit' -and $collectors[$am].Connector -eq 'graph' -and $collectors[$am].Policy -ceq 'patient' -and $collectors[$am].CadenceMinutes -eq 10080 -and
    $collectors[$am].KeysSpec.Table -eq 'Entra_User_Current' -and $collectors[$am].Keys -match 'AccountEnabled = 1' -and $collectors[$am].Tables.Count -eq 2)

# ------------------------------------------------------------ K: key fields (a row is never landed without its key) and the error code of an allowed 404
$r = Run-Collector $am { Add-Rule $amUri (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.passwordAuthenticationMethod'; displayName = 'no id' }) }) } -Key $guidU
Check 'K1 a method without an id is landed like any other: the id is not read and not landed any more (the row is the user, the type and the date), so it is no key field' ($r.outcome -eq 'Done' -and $r.rows['Entra_UserAuthMethod'].Count -eq 1 -and -not $r.rows['Entra_UserAuthMethod'][0].Contains('MethodId') -and $r.rows['Entra_UserAuthMethod'][0].MethodType -eq 'passwordAuthenticationMethod' -and $r.rows['Entra_UserAuthMethodVisit'][0].MethodCount -eq 1) (Info $r)
$r = Run-Collector $am { Add-Rule $amUri (Ans 200 @{ value = @(@{ id = 'm1' }) }) } -Key $guidU
Check 'K1 a method without its type (@odata.type): the load fails and names MethodType' ($r.outcome -eq 'Error' -and $r.error -match "key field 'MethodType'") (Info $r)
$r = Run-Collector $am { Add-Rule $amUri (Ans 200 @{ value = @(@{ '@odata.type' = '   '; id = 'm1' }) }) } -Key $guidU
Check 'K1 NC a type that is only white space counts as empty' ($r.outcome -eq 'Error' -and $r.error -match "key field 'MethodType'") (Info $r)
$r = Run-Collector 'powerbi-workspaces' { Add-Rule 'admin/groups' (@((Ans 200 '{"value":[{"name":"A workspace without an id"}]}'), (Ans 200 '{"value":[]}'))) }
Check 'K2 a workspace without an id: the load fails, the message names the field Id' ($r.outcome -eq 'Error' -and $r.error -match "key field 'Id'") (Info $r)
$r = Run-Collector $am { Add-Rule $amUri (Ans 404 '{"error":{"code":"Request_ResourceNotFound","message":"x"}}') } -Key $guidU
Check 'K3 an allowed 404 records the service''s error code in its NotFound visit row' ($r.outcome -eq 'Done' -and $r.rows['Entra_UserAuthMethodVisit'][0]['State'] -eq 'NotFound' -and $r.rows['Entra_UserAuthMethodVisit'][0]['ErrorCode'] -eq 'Request_ResourceNotFound') (Info $r)

# ------------------------------------------------------------ G: guards on the files themselves
$mine = @(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1) + @(
    'src\lib\Mgg.Collector.psm1', 'src\Invoke-Mgg.ps1', 'config\mgg.example.json', 'tests\Test-Collector.ps1', 'tests\Test-Collectors.ps1', 'tests\Test-Runner.ps1' |
        ForEach-Object { Join-Path $root $_ } | Where-Object { Test-Path $_ } | ForEach-Object { Get-Item $_ })
$customer = ('pred' + 'isys'), ('zi' + 'da')                                   # one deployment's names: never in the product
$old = ('cz' + 'grid'), ('Invoke-' + 'Cz'), ('Stop-' + 'Cz')
$hits = @(); $writes = @(); $modules = @()
foreach ($f in $mine) {
    $text = [IO.File]::ReadAllText($f.FullName)
    foreach ($w in ($customer + $old)) { if ($text -match [regex]::Escape($w)) { $hits += "$($f.Name):$w" } }
    if ($f.DirectoryName -like '*\collectors') {
        # graph-room-schedule.ps1 (calendar getSchedule) and powerbi-scan.ps1 (the scan request) hold the two read-only POSTs; tests\Test-SecurityClaims.ps1 W1 and W3 pin each to its one call.
        if ($f.Name -notin 'graph-room-schedule.ps1', 'powerbi-scan.ps1' -and $text -cmatch '-Method\b|-ReadPost|-Body') { $writes += $f.Name }
        if ($text -match 'Import-Module|Connect-|Invoke-WebRequest|Invoke-RestMethod|Get-Pnp|Get-Mg(?!g(?-i:[A-Z]))') { $modules += $f.Name }
    }
}
Check 'G1 no customer or old-workload name in any file of this part' ($mine.Count -ge 9 -and $hits.Count -eq 0) ($hits -join ' ')
Check 'G1 NC the scan finds such a name when it is there' ("x $('Pred' + 'isys')ServerSettings_web_1" -match [regex]::Escape($customer[0]))
Check 'G2 collectors only read: no -Method, -Body or -ReadPost (but the two allow-listed read-only POST calls)' ($writes.Count -eq 0) ($writes -join ' ')
Check 'G2 collectors go through the connector functions only (no module, no direct HTTP)' ($modules.Count -eq 0) ($modules -join ' ')
$bagText = [IO.File]::ReadAllText((Join-Path $root 'collectors\spo-site-propertybag.ps1'))
Check 'G3 the property bag collector names no property key (no vti_, no -in / -contains key list)' ($bagText -notmatch 'vti_' -and $bagText -notmatch '\$\w*[Kk]eys\s*=\s*''' -and $bagText -notmatch '-in \$\w*[Kk]eys')
$marked = @(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | Where-Object { [IO.File]::ReadAllText($_.FullName) -match 'VERIFY ON TENANT' } | ForEach-Object { $_.BaseName })
Check 'G4 unverified endpoint details are marked VERIFY ON TENANT' ($marked -contains 'spo-sites' -and $marked -contains 'powerbi-workspaces' -and $marked -contains 'spo-site-propertybag' -and $marked -contains 'spo-site-owners' -and $marked -contains 'spo-site-web' -and $marked -contains 'graph-user-auth-methods') ($marked -join ',')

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
