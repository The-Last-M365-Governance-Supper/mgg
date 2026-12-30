# Test-ServiceCollectors.ps1 - the three collectors of the service report (graph-service-health, graph-service-issues, graph-service-messages), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-RoomCollectors.ps1.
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

function global:Get-MggTestAnswer([string]$Uri, [string]$Method, $Body = $null, $Headers = $null) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method; Body = $Body; Headers = $Headers }); $c.Events.Add("call $Uri")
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
        $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method) $Body $Headers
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
        $a = Get-MggTestAnswer $url $Method $(if ($Body -is [string]) { $Body } elseif ($null -ne $Body) { $Body | ConvertTo-Json -Depth 20 -Compress }) $Headers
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
$names = 'graph-service-health', 'graph-service-issues', 'graph-service-messages'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }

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
Check 'H1 the three collectors are accepted by Read-MggCollectorFile' ($collectors.Count -eq 3)
$ch = $collectors['graph-service-health']; $ci = $collectors['graph-service-issues']; $cm = $collectors['graph-service-messages']
Check 'H1 health: a sweep on graph, table Svc_HealthOverview, ServiceHealth.Read.All' ($ch.Shape -eq 'sweep' -and $ch.Connector -eq 'graph' -and $ch.Tables.Count -eq 1 -and $ch.Tables[0] -eq 'Svc_HealthOverview' -and $ch.Permissions -match 'ServiceHealth\.Read\.All')
Check 'H1 issues: a sweep on graph, tables Svc_Issue and Svc_IssuePost, ServiceHealth.Read.All, indexes' ($ci.Shape -eq 'sweep' -and $ci.Tables.Count -eq 2 -and $ci.Permissions -match 'ServiceHealth\.Read\.All' -and $ci.Indexes.Count -ge 2)
Check 'H1 messages: a sweep on graph, table Svc_Message, ServiceMessage.Read.All' ($cm.Shape -eq 'sweep' -and $cm.Tables.Count -eq 1 -and $cm.Permissions -match 'ServiceMessage\.Read\.All')

# ------------------------------------------------------------ H: graph-service-health
$h1 = @{ id = 'Exchange'; service = 'Exchange Online'; status = 'serviceOperational' }
$h2 = @{ id = 'SharePoint'; service = 'SharePoint Online'; status = 'serviceDegradation'; futureField = 'x' }
$h3 = @{ id = 'Teams'; service = 'Microsoft Teams'; status = 'investigating' }
$r = Run-Collector 'graph-service-health' {
    Add-Rule 'healthOverviews\?page=2' (Ans 200 @{ value = @($h3) })
    Add-Rule 'healthOverviews\?\$select=' (Ans 200 @{ value = @($h1, $h2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/admin/serviceAnnouncement/healthOverviews?page=2' })
}
$hr = $r.rows['Svc_HealthOverview']
Check 'H2 health: Done, three rows over two pages, no unexpected call' ($r.outcome -eq 'Done' -and $hr.Count -eq 3 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'H2 health values as the API gave them: id, service, status; no filtering' ($hr[0]['id'] -eq 'Exchange' -and $hr[0]['service'] -eq 'Exchange Online' -and $hr[0]['status'] -eq 'serviceOperational' -and $hr[1]['status'] -eq 'serviceDegradation' -and $hr[2]['status'] -eq 'investigating')
Check 'H2 health: a property the collector does not know is landed too' ($hr[1]['futureField'] -eq 'x' -and -not $hr[0].Contains('futureField'))
Check 'H2 health: only GET, and only the health overviews are asked' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0 -and (Calls 'admin/serviceAnnouncement/healthOverviews').Count -eq 2 -and $global:MggT.Calls.Count -eq 2)
$r = Run-Collector 'graph-service-health' { Add-Rule 'healthOverviews' (Ans 200 @{ value = @() }) }
Check 'H3 health: no service is Done with no rows' ($r.outcome -eq 'Done' -and @($r.rows['Svc_HealthOverview']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-service-health' { Add-Rule 'healthOverviews' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'H4 health: 403 (permission missing) is an Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Svc_HealthOverview']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ I: graph-service-issues
$i1 = @{ id = 'EX100001'; title = 'Users cannot send mail'; service = 'Exchange Online'; feature = 'E-Mail and calendar access'; featureGroup = 'Sending'; classification = 'incident'; origin = 'microsoft'
         status = 'serviceDegradation'; impactDescription = 'Some users cannot send.'; isResolved = $false; startDateTime = '2026-12-10T08:00:00Z'; endDateTime = $null; lastModifiedDateTime = '2026-12-10T09:00:00Z'
         details = @(@{ name = 'rootCause'; value = 'A change.' }); posts = @(
            @{ createdDateTime = '2026-12-10T08:05:00Z'; postType = 'regular'; description = @{ contentType = 'html'; content = '<p>We are investigating.</p>' } },
            @{ createdDateTime = '2026-12-10T09:00:00Z'; postType = 'quick'; description = @{ contentType = 'text'; content = 'Fix is rolling out.' } }) }
$i2 = @{ id = 'SP200002'; title = 'Slow search'; service = 'SharePoint Online'; classification = 'advisory'; origin = 'microsoft'; status = 'serviceRestored'; isResolved = $true
         startDateTime = '2026-12-01T00:00:00Z'; endDateTime = '2026-12-02T00:00:00Z'; lastModifiedDateTime = '2026-12-02T00:00:00Z'; posts = @() }
$i3 = @{ id = 'TM300003'; title = 'Meetings fail'; service = 'Microsoft Teams'; classification = 'incident'; status = 'investigating'; isResolved = $false; startDateTime = '2026-12-12T00:00:00Z'; extra = 'kept' }
$r = Run-Collector 'graph-service-issues' {
    Add-Rule 'issues\?page=2' (Ans 200 @{ value = @($i3) })
    Add-Rule 'issues\?\$select=' (Ans 200 @{ value = @($i1, $i2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/admin/serviceAnnouncement/issues?page=2' })
}
$ir = $r.rows['Svc_Issue']; $pr = $r.rows['Svc_IssuePost']
Check 'I1 issues: Done, three issues over two pages, two posts, no unexpected call' ($r.outcome -eq 'Done' -and $ir.Count -eq 3 -and $pr.Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'I2 issue values: ids, title, service, classification, status, dates, resolved flag' ($ir[0]['id'] -eq 'EX100001' -and $ir[0]['classification'] -eq 'incident' -and $ir[0]['status'] -eq 'serviceDegradation' -and $ir[0]['startDateTime'] -eq '2026-12-10T08:00:00Z' -and $ir[0]['isResolved'] -eq $false -and $ir[1]['isResolved'] -eq $true -and $ir[1]['endDateTime'] -eq '2026-12-02T00:00:00Z' -and $null -eq $ir[0]['endDateTime'])
Check 'I2 the details list stays a list on the issue row and the posts are not on it; an unknown property is landed' (@($ir[0]['details']).Count -eq 1 -and -not $ir[0].Contains('posts') -and $ir[2]['extra'] -eq 'kept')
Check 'I3 post values: issue id, number from 1 in the order given, time, type, content type and text' ($pr[0]['issueId'] -eq 'EX100001' -and $pr[0]['PostNo'] -eq 1 -and $pr[1]['PostNo'] -eq 2 -and $pr[0]['postType'] -eq 'regular' -and $pr[1]['postType'] -eq 'quick' -and $pr[0]['contentType'] -eq 'html' -and $pr[0]['content'] -eq '<p>We are investigating.</p>' -and $pr[1]['createdDateTime'] -eq '2026-12-10T09:00:00Z')
$r = Run-Collector 'graph-service-issues' { Add-Rule 'issues' (Ans 200 @{ value = @() }) }
Check 'I4 issues: none is Done with no rows' ($r.outcome -eq 'Done' -and @($r.rows['Svc_Issue']).Count -eq 0 -and @($r.rows['Svc_IssuePost']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-service-issues' { Add-Rule 'issues' (Ans 500 'boom') }
Check 'I5 issues: a server error is an Error, nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Svc_Issue']).Count -eq 0) (Info $r)
Check 'I5 issues: only GET' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0)

# ------------------------------------------------------------ M: graph-service-messages
$m1 = @{ id = 'MC500001'; title = 'Retirement of an old setting'; category = 'planForChange'; severity = 'high'; tags = @('Retirement', 'Admin impact'); services = @('Exchange Online', 'Microsoft Teams')
         isMajorChange = $true; actionRequiredByDateTime = '2027-01-15T00:00:00Z'; startDateTime = '2026-12-01T00:00:00Z'; endDateTime = '2027-02-01T00:00:00Z'; lastModifiedDateTime = '2026-12-05T00:00:00Z'
         details = @(@{ name = 'Roadmap'; value = '123456' }, @{ name = 'Platform'; value = 'Web' }); body = @{ contentType = 'html'; content = '<p>Please plan.</p>' }; viewPoint = $null }
$m2 = @{ id = 'MC500002'; title = 'New feature'; category = 'stayInformed'; severity = 'normal'; tags = @(); services = @('SharePoint Online'); isMajorChange = $false; actionRequiredByDateTime = $null
         startDateTime = '2026-12-03T00:00:00Z'; lastModifiedDateTime = '2026-12-03T00:00:00Z'; details = @(); body = @{ contentType = 'text'; content = 'Plain.' } }
$m3 = @{ id = 'MC500003'; title = 'Bare message'; futureField = 'y' }
$r = Run-Collector 'graph-service-messages' {
    Add-Rule 'messages\?page=2' (Ans 200 @{ value = @($m3) })
    Add-Rule 'messages\?\$select=' (Ans 200 @{ value = @($m1, $m2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/admin/serviceAnnouncement/messages?page=2' })
}
$mr = $r.rows['Svc_Message']
Check 'M1 messages: Done, three rows over two pages, no unexpected call' ($r.outcome -eq 'Done' -and $mr.Count -eq 3 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'M2 message values: title, category, severity, major change, action-required date, dates' ($mr[0]['id'] -eq 'MC500001' -and $mr[0]['category'] -eq 'planForChange' -and $mr[0]['severity'] -eq 'high' -and $mr[0]['isMajorChange'] -eq $true -and $mr[0]['actionRequiredByDateTime'] -eq '2027-01-15T00:00:00Z' -and $mr[0]['startDateTime'] -eq '2026-12-01T00:00:00Z' -and $mr[0]['lastModifiedDateTime'] -eq '2026-12-05T00:00:00Z')
Check 'M2 services, tags and details are lists; the body is spread over two columns, raw (html is not stripped)' (@($mr[0]['services']).Count -eq 2 -and @($mr[0]['tags']).Count -eq 2 -and @($mr[0]['details']).Count -eq 2 -and $mr[0]['details'][1]['name'] -eq 'Platform' -and $mr[0]['bodyContentType'] -eq 'html' -and $mr[0]['bodyContent'] -eq '<p>Please plan.</p>')
Check 'M3 a message without a date or a body has empty columns, an unknown property is landed, nothing is dropped' ($null -eq $mr[1]['actionRequiredByDateTime'] -and $mr[1]['isMajorChange'] -eq $false -and $null -eq $mr[2]['bodyContent'] -and $null -eq $mr[2]['category'] -and $mr[2]['futureField'] -eq 'y' -and $mr.Count -eq 3)
$r = Run-Collector 'graph-service-messages' { Add-Rule 'messages' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'M4 messages: 403 is an Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Svc_Message']).Count -eq 0) (Info $r)
Check 'M4 messages: only GET' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0)

# ------------------------------------------------------------ Z: the files
$writes = @(); $modules = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
}
Check 'Z1 the collectors only read with GET: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 the collectors use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
Check 'Z2 every collector marks what must be checked on a tenant, and says honestly whether it ran (graph-service-messages: not run against a tenant; the other two: completed a read-only run)' (@($names | Where-Object { $t = [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")); $says = if ($_ -eq 'graph-service-messages') { $t -match 'not run against a tenant' } else { $t -match 'Completed a read-only run on a tenant' }; -not $says -or $t -notmatch 'VERIFY ON TENANT' }).Count -eq 0)
Check 'Z3 no collector filters or joins: none reads the database or names another feed' (@($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -match '(?i)Where-Object\s*\{[^}]*(status|service|category)' }).Count -eq 0)

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
