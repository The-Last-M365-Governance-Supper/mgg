# Test-RoomCollectors.ps1 - the two collectors of the rooms report (graph-places, graph-room-schedule), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-Collectors.ps1.
# No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced. Exit code = number of failures.
# Get-MggAll, ConvertFrom-MggSpoName, Stop-MggItem and Get-MggOutcome are global stand-ins over the same scripted
# answers. Exit code = number of failures.
param([switch]$StandIns, [string]$Culture)
Set-StrictMode -Off
if ($Culture) { [Globalization.CultureInfo]::CurrentCulture = [Globalization.CultureInfo]::GetCultureInfo($Culture); [Globalization.CultureInfo]::DefaultThreadCurrentCulture = [Globalization.CultureInfo]::CurrentCulture; Write-Host "INFO  culture $((Get-Culture).Name), calendar $((Get-Culture).Calendar.GetType().Name)" }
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
$names = 'graph-places', 'graph-room-schedule'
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
Check 'H1 both collectors are accepted by Read-MggCollectorFile' ($collectors.Count -eq 2)
$pl = $collectors['graph-places']; $sc = $collectors['graph-room-schedule']
Check 'H1 graph-places: a sweep on graph, three tables, Place.Read.All, indexes on the join keys' ($pl.Shape -eq 'sweep' -and $pl.Connector -eq 'graph' -and $pl.Tables.Count -eq 3 -and $pl.Permissions -match 'Place\.Read\.All' -and $pl.Indexes.Count -ge 3)
Check 'H1 graph-room-schedule: a visit on graph, policy patient, two tables, Calendars.ReadBasic.All, keys read the room mailboxes in batches of 20' ($sc.Shape -eq 'visit' -and $sc.Connector -eq 'graph' -and $sc.Policy -ceq 'patient' -and $sc.Tables.Count -eq 2 -and $sc.Permissions -match 'Calendars\.ReadBasic' -and $sc.Keys -match 'Exo_Mailbox_Current' -and $sc.Keys -match 'RoomMailbox' -and $sc.KeysSpec.Batch -eq 20 -and $sc.Keys -notmatch ';')

# ------------------------------------------------------------ P: graph-places
$room1 = @{ id = 'r1'; placeId = 'p1'; displayName = 'Alpine'; emailAddress = 'room-a1@contoso.com'; nickname = 'A'; label = '101'; phone = '1'; capacity = 12; building = 'HQ'; floorNumber = 1; floorLabel = '1'; bookingType = 'standard'
            isWheelChairAccessible = $true; teamsEnabledState = 'enabled'; audioDeviceName = $null; videoDeviceName = 'display'; displayDeviceName = 'hub'; tags = @('window', 'whiteboard'); lastUpdatedTime = '2026-12-01T00:00:00Z'
            address = @{ street = '1 Main'; city = 'London'; state = 'LDN'; countryOrRegion = 'GB'; postalCode = 'N1' }; geoCoordinates = @{ latitude = 51.5; longitude = -0.1 } }
$room2 = @{ id = 'r2'; displayName = 'Birch'; emailAddress = 'room-a2@contoso.com' }
$room3 = @{ id = 'r3'; displayName = 'Cedar'; emailAddress = 'room-b1@contoso.com'; capacity = 0 }
$list1 = @{ id = 'l1'; displayName = 'HQ Rooms'; emailAddress = 'hq-rooms@contoso.com'; address = @{ city = 'London'; countryOrRegion = 'GB' } }
$list2 = @{ id = 'l2'; displayName = 'Annex'; emailAddress = 'annex@contoso.com' }
$list3 = @{ id = 'l3'; displayName = 'No address' }
$placeRules = {
    Add-Rule 'roomlist/rooms\?page=2' (Ans 200 @{ value = @($room3) })
    Add-Rule 'hq-rooms@contoso\.com/microsoft\.graph\.roomlist/rooms' (Ans 200 @{ value = @($room1, $room2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/places/hq-rooms@contoso.com/microsoft.graph.roomlist/rooms?page=2' })
    Add-Rule 'annex@contoso\.com/microsoft\.graph\.roomlist/rooms' (Ans 404 @{ error = @{ code = 'ErrorItemNotFound' } })
    Add-Rule 'places/microsoft\.graph\.roomlist\?\$select=' (Ans 200 @{ value = @($list1, $list2, $list3) })
    Add-Rule 'places/microsoft\.graph\.room\?page=2' (Ans 200 @{ value = @($room3) })
    Add-Rule 'places/microsoft\.graph\.room\?\$select=' (Ans 200 @{ value = @($room1, $room2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/places/microsoft.graph.room?page=2' })
}
$r = Run-Collector 'graph-places' $placeRules
$pr = $r.rows['Place_Room']; $plr = $r.rows['Place_RoomList']; $pm = $r.rows['Place_RoomListMember']
Check 'P1 places: Done, three rooms over two pages, three lists, no unexpected call' ($r.outcome -eq 'Done' -and $pr.Count -eq 3 -and $plr.Count -eq 3 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'P1 room values: capacity, building, floor number and label, booking type, device names, address and coordinates spread over columns, tags as a list' ($pr[0]['EmailAddress'] -eq 'room-a1@contoso.com' -and $pr[0]['Capacity'] -eq 12 -and $pr[0]['Building'] -eq 'HQ' -and $pr[0]['FloorNumber'] -eq 1 -and $pr[0]['FloorLabel'] -eq '1' -and $pr[0]['BookingType'] -eq 'standard' -and
    $pr[0]['VideoDeviceName'] -eq 'display' -and $pr[0]['DisplayDeviceName'] -eq 'hub' -and $null -eq $pr[0]['AudioDeviceName'] -and $pr[0]['City'] -eq 'London' -and $pr[0]['CountryOrRegion'] -eq 'GB' -and $pr[0]['Street'] -eq '1 Main' -and $pr[0]['Latitude'] -eq 51.5 -and @($pr[0]['Tags']).Count -eq 2 -and $pr[0]['TeamsEnabledState'] -eq 'enabled') ($pr[0] | ConvertTo-Json -Compress -Depth 4)
Check 'P1 a room with nothing else has empty columns, a capacity of 0 is kept as it is' ($null -eq $pr[1]['Capacity'] -and $null -eq $pr[1]['Building'] -and $null -eq $pr[1]['City'] -and $pr[2]['Capacity'] -eq 0)
Check 'P2 the first call asks for the rooms and for the room lists, and then one call per list with an address' ((Calls 'places/microsoft\.graph\.room\?\$select=').Count -eq 1 -and (Calls 'places/microsoft\.graph\.roomlist\?\$select=').Count -eq 1 -and (Calls 'roomlist/rooms').Count -eq 3 -and (Calls 'places/[^/]+@[^/]+/microsoft\.graph\.roomlist/rooms').Count -ge 3)
Check 'P2 members: three rows of the list HQ Rooms over two pages; the list that answers 404 has none; a list without an address is not asked' ($pm.Count -eq 3 -and @($pm | Where-Object { $_['RoomListEmail'] -eq 'hq-rooms@contoso.com' }).Count -eq 3 -and @($pm | Where-Object { $_['RoomListEmail'] -eq 'annex@contoso.com' }).Count -eq 0 -and (Calls 'annex@contoso').Count -eq 1)
Check 'P2 member values: list name, room address, room name' ($pm[0]['RoomListName'] -eq 'HQ Rooms' -and $pm[0]['RoomEmail'] -eq 'room-a1@contoso.com' -and $pm[0]['RoomDisplayName'] -eq 'Alpine')
Check 'P2 a list is kept as a row even when its members cannot be read, and a list without an address too' (@($plr | Where-Object { $_['EmailAddress'] -eq 'annex@contoso.com' }).Count -eq 1 -and @($plr | Where-Object { $_['DisplayName'] -eq 'No address' }).Count -eq 1 -and $plr[0]['City'] -eq 'London')
$r = Run-Collector 'graph-places' { Add-Rule 'places/microsoft\.graph\.roomlist' (Ans 200 @{ value = @() }); Add-Rule 'places/microsoft\.graph\.room' (Ans 200 @{ value = @() }) }
Check 'P3 a tenant without rooms or lists: Done, no rows in any table, two calls' ($r.outcome -eq 'Done' -and (@($r.rows.Values | ForEach-Object { @($_).Count } | Measure-Object -Sum).Sum -eq 0) -and $global:MggT.Calls.Count -eq 2) (Info $r)
$r = Run-Collector 'graph-places' { Add-Rule 'places' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'P4 403 (permission missing, or the Places directory is not set up): outcome Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Place_Room']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-places' { Add-Rule 'microsoft\.graph\.roomlist/rooms' (Ans 500 'boom'); Add-Rule 'roomlist\?\$select=' (Ans 200 @{ value = @($list1) }); Add-Rule 'room\?\$select=' (Ans 200 @{ value = @($room1) }) }
Check 'P5 the members of a list fail with a server error: Error, nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Place_Room']).Count -eq 0) (Info $r)
Check 'P6 an address that would change the path (a slash, a question mark) is never put into it' ((Run-Collector 'graph-places' {
    Add-Rule 'roomlist\?\$select=' (Ans 200 @{ value = @(@{ id = 'x'; displayName = 'Bad'; emailAddress = 'a/../../users@contoso.com' }, @{ id = 'y'; displayName = 'Bad2'; emailAddress = 'b?x=1@contoso.com' }) }); Add-Rule 'room\?\$select=' (Ans 200 @{ value = @() }) }).outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 2 -and $global:MggT.Unexpected -eq 0)

# ------------------------------------------------------------ S: graph-room-schedule
$today = [datetime]::UtcNow.Date
$k2 = 'room-a1@contoso.com,room-a2@contoso.com'
function Sched($email, [string]$view, $wh = $true) { $s = @{ scheduleId = $email; availabilityView = $view; scheduleItems = @() }; if ($wh) { $s['workingHours'] = @{ daysOfWeek = @('monday', 'tuesday', 'wednesday', 'thursday', 'friday'); startTime = '08:00:00.0000000'; endTime = '17:00:00.0000000'; timeZone = @{ name = 'W. Europe Standard Time' } } }; $s }
function DayView([int]$i) { $c = [char[]]('0' * 48); $c[$i] = '2'; $c[47] = '1'; -join $c }         # one busy slot at index i and a tentative last slot
$sched3 = @{ value = @((Sched 'room-a1@contoso.com' ((DayView 10) + (DayView 11) + (DayView 12))), (Sched 'room-a2@contoso.com' ('0' * 144))) }
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 $sched3) } -Key $k2 -Settings @{ daysBack = 2 }
$dr = $r.rows['Place_RoomSchedule']; $vr = $r.rows['Place_RoomScheduleVisit']
Check 'S1 two rooms, window of 2 days back and today (3 days): Done, one POST call, one row per room (2), 2 visit rows Active with 3 days' ($r.outcome -eq 'Done' -and (Calls 'getSchedule').Count -eq 1 -and $dr.Count -eq 2 -and $vr.Count -eq 2 -and @($vr | Where-Object { $_['State'] -eq 'Active' -and $_['Days'] -eq 3 }).Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
$call = (Calls 'getSchedule')[0]; $body = $call.Body | ConvertFrom-Json
Check 'S1 the call is a POST to /users/<first room>/calendar/getSchedule with the 2 rooms, an interval of 30 minutes, UTC times from midnight and the Prefer header' ($call.Method -eq 'POST' -and $call.Uri -match '/users/room-a1@contoso\.com/calendar/getSchedule$' -and @($body.schedules).Count -eq 2 -and $body.availabilityViewInterval -eq 30 -and
    $body.startTime.dateTime -eq $today.AddDays(-2).ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture) -and $body.endTime.dateTime -eq $today.AddDays(1).ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture) -and $body.startTime.timeZone -eq 'UTC' -and "$($call.Headers['Prefer'])" -match 'outlook\.timezone') ($call.Body)
Check 'S1 the row of a room holds its string as Graph returned it (3 days of 48 characters), the first day, the number of days, the interval, the working days, working hours and zone as the calendar says' ($dr[0]['RoomEmail'] -eq 'room-a1@contoso.com' -and $dr[0]['FirstDay'] -eq $today.AddDays(-2).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) -and $dr[0]['DayCount'] -eq 3 -and
    $dr[0]['AvailabilityView'] -ceq ((DayView 10) + (DayView 11) + (DayView 12)) -and $dr[0]['IntervalMinutes'] -eq 30 -and $dr[0]['WorkDays'] -eq 'monday,tuesday,wednesday,thursday,friday' -and $dr[0]['WorkStart'] -eq '08:00:00.0000000' -and $dr[0]['WorkTimeZone'] -eq 'W. Europe Standard Time' -and $dr[1]['RoomEmail'] -eq 'room-a2@contoso.com')
Check 'S1 nothing but availability is landed: no subject, no organiser, no schedule items' ((($dr | ForEach-Object { @($_.Keys) }) | Select-Object -Unique | Sort-Object) -join ',' -eq 'AvailabilityView,DayCount,FirstDay,IntervalMinutes,RoomEmail,WorkDays,WorkEnd,WorkStart,WorkTimeZone')
# a schedule answer with subjects must not leak them
$leak = @{ value = @(@{ scheduleId = 'room-a1@contoso.com'; availabilityView = ('0' * 144); scheduleItems = @(@{ status = 'busy'; subject = 'Secret merger'; location = 'Boardroom'; isPrivate = $false; start = @{ dateTime = '2026-12-01T10:00:00'; timeZone = 'UTC' } }) }, (Sched 'room-a2@contoso.com' ('0' * 144))) }
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 $leak) } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S2 subjects and locations in an answer are never written' ((($r.rows.Values | ForEach-Object { $_ | ConvertTo-Json -Depth 6 -Compress }) -join ' ') -notmatch 'Secret merger|Boardroom' -and @($r.rows['Place_RoomSchedule'] | Where-Object { $_['RoomEmail'] -eq 'room-a1@contoso.com' -and $null -eq $_['WorkTimeZone'] }).Count -eq 1)
$long = @{ value = @((Sched 'room-a1@contoso.com' ('0' * (48 * 28))), (Sched 'room-a2@contoso.com' ('0' * (48 * 28)))) }
$long2 = @{ value = @((Sched 'room-a1@contoso.com' ('0' * (48 * 13))), (Sched 'room-a2@contoso.com' ('0' * (48 * 13)))) }
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 $long), (Ans 200 $long2) } -Key $k2 -Settings @{ daysBack = 40 }
$calls = Calls 'getSchedule'; $b1 = $calls[0].Body | ConvertFrom-Json; $b2 = $calls[1].Body | ConvertFrom-Json
Check 'S3 a window of 41 days is asked in two calls of at most 28 days that follow each other, 4 rows (a window of 28 days and one of 13 days for each room, 82 days in all)' ($r.outcome -eq 'Done' -and $calls.Count -eq 2 -and $r.rows['Place_RoomSchedule'].Count -eq 4 -and (@($r.rows['Place_RoomSchedule'] | ForEach-Object { $_['DayCount'] } | Measure-Object -Sum).Sum) -eq 82 -and $b1.endTime.dateTime -eq $b2.startTime.dateTime -and $b1.startTime.dateTime -eq $today.AddDays(-40).ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture) -and ([datetime]$b1.endTime.dateTime - [datetime]$b1.startTime.dateTime).Days -eq 28) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 @{ value = @() }) } -Key 'room-a1@contoso.com' -Settings @{ daysBack = 9999; daysAhead = 5 }
$b = (Calls 'getSchedule')[0].Body | ConvertFrom-Json
Check 'S3 the settings are clamped: daysBack 9999 gives 365 days back, daysAhead 5 includes five days from today (and splits the 371 days into calls of 28 days)' ((Calls 'getSchedule').Count -eq 14 -and $b.startTime.dateTime -eq $today.AddDays(-365).ToString('yyyy-MM-ddT00:00:00', [Globalization.CultureInfo]::InvariantCulture)) "$((Calls 'getSchedule').Count)"
$err = @{ value = @((Sched 'room-a1@contoso.com' ('0' * 144)), @{ scheduleId = 'room-a2@contoso.com'; error = @{ message = 'The recipient does not exist'; responseCode = 'ErrorMailRecipientNotFound' } }) }
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 $err) } -Key $k2 -Settings @{ daysBack = 2 }
$vv = @{}; foreach ($x in $r.rows['Place_RoomScheduleVisit']) { $vv[$x['RoomEmail']] = $x }
Check 'S4 a room with a schedule error: its visit row says Error with the code and has no row in the schedule table; the other room is fine' ($r.outcome -eq 'Done' -and $vv['room-a2@contoso.com']['State'] -eq 'Error' -and $vv['room-a2@contoso.com']['ErrorCode'] -eq 'ErrorMailRecipientNotFound' -and $vv['room-a1@contoso.com']['State'] -eq 'Active' -and @($r.rows['Place_RoomSchedule'] | Where-Object { $_['RoomEmail'] -eq 'room-a2@contoso.com' }).Count -eq 0)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 @{ value = @((Sched 'ROOM-A1@contoso.com' ('0' * 144))) }) } -Key $k2 -Settings @{ daysBack = 2 }
$vv = @{}; foreach ($x in $r.rows['Place_RoomScheduleVisit']) { $vv[$x['RoomEmail']] = $x }
Check 'S5 a room the answer does not return is NotReturned; an answer in other letter case is matched' ($vv['room-a2@contoso.com']['State'] -eq 'NotReturned' -and $vv['room-a1@contoso.com']['State'] -eq 'Active' -and @($r.rows['Place_RoomSchedule']).Count -eq 1)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'users/room-a1@contoso\.com/calendar/getSchedule' (Ans 404 'gone'); Add-Rule 'users/room-a2@contoso\.com/calendar/getSchedule' (Ans 200 @{ value = @((Sched 'room-a2@contoso.com' ('0' * 144))) }) } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S6 the first room was deleted (404): the call is made on the calendar of the next room, the batch is Done' ($r.outcome -eq 'Done' -and (Calls 'getSchedule').Count -eq 2 -and @($r.rows['Place_RoomSchedule']).Count -eq 1 -and @($r.rows['Place_RoomScheduleVisit'] | Where-Object { $_['RoomEmail'] -eq 'room-a1@contoso.com' -and $_['State'] -eq 'NotReturned' }).Count -eq 1) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 404 'gone') } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S6 every room of the batch is gone (404 on each): Done, both rooms NotReturned, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Place_RoomScheduleVisit'] | Where-Object { $_['State'] -eq 'NotReturned' }).Count -eq 2 -and @($r.rows['Place_RoomSchedule']).Count -eq 0)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 @{ value = @((Sched 'room-a1@contoso.com' ('0' * 100)), (Sched 'room-a2@contoso.com' ('0' * 144))) }) } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S7 an availability string of the wrong length is UnexpectedLength with a message and no row for that room' (@($r.rows['Place_RoomScheduleVisit'] | Where-Object { $_['RoomEmail'] -eq 'room-a1@contoso.com' -and $_['State'] -eq 'UnexpectedLength' -and $_['ErrorMessage'] -match '100 characters' }).Count -eq 1 -and @($r.rows['Place_RoomSchedule'] | Where-Object { $_['RoomEmail'] -eq 'room-a1@contoso.com' }).Count -eq 0)
$r = Run-Collector 'graph-room-schedule' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key 'not-an-address'
Check 'S8 a key that is not an address list is Fail without any call' ($r.outcome -eq 'Fail' -and $r.error -match 'not an address' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key ((1..21 | ForEach-Object { "room-$_@contoso.com" }) -join ',')
Check 'S8 more than 20 rooms in a key is Fail without any call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key 'room-a1@contoso.com,a/b@contoso.com'
Check 'S8 an address with a slash is Fail (it would change the path of the call)' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 403 @{ error = @{ code = 'ErrorAccessDenied' } }) } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S9 403 (permission missing, or an application access policy keeps the application out): outcome Error, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Place_RoomSchedule']).Count -eq 0 -and @($r.rows['Place_RoomScheduleVisit']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 429 'slow' @{ 'Retry-After' = '600' }) } -Key $k2 -Settings @{ daysBack = 2 }
Check 'S9 throttled for 600 s: outcome Retry with retryAfterSec 600, no rows' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600 -and @($r.rows['Place_RoomSchedule']).Count -eq 0) ((Info $r) + " af=$($r.retryAfterSec)")
$r = Run-Collector 'graph-room-schedule' { Add-Rule 'getSchedule' (Ans 200 $sched3), (Ans 500 'boom') } -Key $k2 -Settings @{ daysBack = 40 }
Check 'S9 the second window fails: Error and nothing is kept' ($r.outcome -eq 'Error' -and @($r.rows['Place_RoomSchedule']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ Z: general
$writes = @(); $modules = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($n -ne 'graph-room-schedule' -and $text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
}
Check 'Z1 graph-places only reads with GET: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
$st = [IO.File]::ReadAllText((Join-Path $root 'collectors\graph-room-schedule.ps1'))
Check 'Z1 graph-room-schedule has exactly one non-GET call, a POST marked -ReadPost, to getSchedule' ([regex]::Matches($st, '-Method\s+POST').Count -eq 1 -and [regex]::Matches($st, '-ReadPost').Count -eq 1 -and $st -match 'calendar/getSchedule' -and $st -notmatch '(?i)-Method\s+(PUT|PATCH|DELETE)')
Check 'Z1 collectors use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
$marked = @($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -match 'VERIFY ON TENANT' })
Check 'Z2 unverified details are marked VERIFY ON TENANT, and both say that they were written from Microsoft Learn and not run' ($marked.Count -eq 2 -and @($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'not run against a tenant' }).Count -eq 0)

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
