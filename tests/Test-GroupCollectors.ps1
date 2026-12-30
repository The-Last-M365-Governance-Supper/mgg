# Test-GroupCollectors.ps1 - the collector of the groups report (graph-group-owners, a visit over the groups of graph-groups), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-AppCollectors.ps1.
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
$names = 'graph-groups', 'graph-group-owners'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$grp1 = 'aaaaaaaa-0000-0000-0000-000000000001'; $grp2 = 'aaaaaaaa-0000-0000-0000-000000000002'

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $grp1, [scriptblock]$OnFlush, [int]$FlushAt = 500, [hashtable]$Settings = @{}) {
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
$o = $collectors['graph-group-owners']
Check 'H1 both collectors are accepted by Read-MggCollectorFile' ($collectors.Count -eq 2)
Check 'H1 graph-group-owners is a visit over the groups of graph-groups: keys read Entra_Group_Current, tables Entra_GroupOwner and Entra_GroupOwnerVisit' ($o.Shape -eq 'visit' -and $o.Keys -match 'Entra_Group_Current' -and ($o.Tables -join ',') -eq 'Entra_GroupOwner,Entra_GroupOwnerVisit')
Check 'H2 the permission is a read-only Microsoft Graph one' ($o.Permissions -match 'Microsoft Graph Group\.Read\.All' -and $o.Permissions -notmatch 'ReadWrite')
Check 'H3 join-key indexes are declared (group id, owner id)' ($o.Indexes.Count -ge 2)

$ownersPage1 = @{ value = @(
        @{ '@odata.type' = '#microsoft.graph.user'; id = 'o1'; displayName = 'Ada Lovelace'; userPrincipalName = 'ada@contoso.com'; accountEnabled = $true },
        @{ '@odata.type' = '#microsoft.graph.servicePrincipal'; id = 'o2'; displayName = 'Contoso Automation'; accountEnabled = $true })
    '@odata.nextLink' = "https://graph.microsoft.com/v1.0/groups/$grp1/owners?page=2" }
$r = Run-Collector 'graph-group-owners' {
    Add-Rule "groups/$grp1/owners\?page=2" (Ans 200 @{ value = @(@{ '@odata.type' = '#microsoft.graph.user'; id = 'o3' }) })
    Add-Rule "groups/$grp1/owners" (Ans 200 $ownersPage1) } -Key $grp1
$rows = $r.rows['Entra_GroupOwner']; $vr = $r.rows['Entra_GroupOwnerVisit']
Check 'O1 Done: three owners over two pages, one visit row, no unexpected call' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $vr.Count -eq 1 -and $global:MggT.Unexpected -eq 0 -and (Calls '/owners').Count -eq 2) (Info $r)
Check 'O1 owner values: the group id, the owner id, the type without the #microsoft.graph. prefix, name, address, state' ($rows[0]['GroupId'] -eq $grp1 -and $rows[0]['OwnerId'] -eq 'o1' -and $rows[0]['OwnerType'] -eq 'user' -and $rows[0]['UserPrincipalName'] -eq 'ada@contoso.com' -and $rows[0]['DisplayName'] -eq 'Ada Lovelace' -and $rows[0]['AccountEnabled'] -eq $true -and $rows[1]['OwnerType'] -eq 'servicePrincipal' -and $null -eq $rows[2]['DisplayName'])
Check 'O1 visit row Active with the owner count' ($vr[0]['State'] -eq 'Active' -and $vr[0]['OwnerCount'] -eq 3 -and $vr[0]['GroupId'] -eq $grp1)
$first = (Calls '/owners')[0].Uri
Check 'O1 the call is a GET of /groups/<id>/owners with $select and $top' ($first -match "/groups/$grp1/owners\?" -and $first -match '\$select=id,displayName,userPrincipalName,accountEnabled' -and $first -match '\$top=')
$r = Run-Collector 'graph-group-owners' { Add-Rule 'owners' (Ans 200 @{ value = @() }) } -Key $grp1
Check 'O2 a group without owners gives a visit row with count 0 and no owner rows' ($r.outcome -eq 'Done' -and @($r.rows['Entra_GroupOwner']).Count -eq 0 -and $r.rows['Entra_GroupOwnerVisit'][0]['State'] -eq 'Active' -and $r.rows['Entra_GroupOwnerVisit'][0]['OwnerCount'] -eq 0)
$r = Run-Collector 'graph-group-owners' { Add-Rule 'owners' (Ans 404 @{ error = @{ code = 'Request_ResourceNotFound' } }) } -Key $grp1
Check 'O3 404 (the group was deleted after the sweep) is an answer: State NotFound, no owner rows, no error' ($r.outcome -eq 'Done' -and @($r.rows['Entra_GroupOwner']).Count -eq 0 -and $r.rows['Entra_GroupOwnerVisit'][0]['State'] -eq 'NotFound' -and $null -eq $r.rows['Entra_GroupOwnerVisit'][0]['OwnerCount']) (Info $r)
$r = Run-Collector 'graph-group-owners' { Add-Rule 'owners' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) } -Key $grp1
Check 'O4 403 is an Error (not worked around), nothing is kept' ($r.outcome -eq 'Error' -and @($r.rows['Entra_GroupOwner']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-group-owners' { Add-Rule 'page=2' (Ans 500 'boom'); Add-Rule 'owners' (Ans 200 $ownersPage1) } -Key $grp1
Check 'O5 the second page fails: Error and no row is kept' ($r.outcome -eq 'Error' -and @($r.rows['Entra_GroupOwner']).Count -eq 0 -and @($r.rows['Entra_GroupOwnerVisit']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-group-owners' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key 'not-a-guid; DROP'
Check 'O6 a key that is not a group id fails the item without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-group-owners' { Add-Rule 'owners' (Ans 429 'slow' @{ 'Retry-After' = '5' }); Add-Rule 'owners' (Ans 429 'slow' @{ 'Retry-After' = '5' }) } -Key $grp1
Check 'O7 throttling is not an Error of the collector (Retry or Error by the connector, never rows)' ($r.outcome -in 'Retry', 'Error' -and @($r.rows['Entra_GroupOwner']).Count -eq 0) (Info $r)

# graph-groups is the delta collector that lands the members: its header is the contract the report relies on
$gc = $collectors['graph-groups']
Check 'G1 graph-groups is a delta feed with Entra_Group and Entra_GroupMember, identity group id and group id + member id' ($gc.Shape -eq 'delta' -and ($gc.Tables -join ',') -eq 'Entra_Group,Entra_GroupMember' -and ($gc.Identity['Entra_GroupMember'] -join ',') -eq 'groupId,memberId')

$writes = @(); $modules = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
}
Check 'Z1 collectors only read: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 collectors use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
Check 'Z2 the new collector marks what is not verified (VERIFY ON TENANT)' ([IO.File]::ReadAllText((Join-Path $root 'collectors\graph-group-owners.ps1')) -match 'VERIFY ON TENANT')
Check 'Z3 no tenant, customer or secret in the collector file' ([IO.File]::ReadAllText((Join-Path $root 'collectors\graph-group-owners.ps1')) -notmatch '(?i)secret|password|\.onmicrosoft\.com|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
