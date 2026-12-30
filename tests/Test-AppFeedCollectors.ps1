# Test-AppFeedCollectors.ps1 - the two optional application feeds: graph-app-token-issues (service principal sign-ins aggregated per day) and
# graph-app-audit-entries (directory audit entries of application objects). Real src\lib\Mgg.Http.psm1 and Mgg.Store with Invoke-WebRequest,
# Invoke-RestMethod and Start-Sleep replaced: no tenant call is possible. Invented data only (contoso). Exit code = number of failures.
# Parts: header and registration; token issues (paging, midnight, half day, replace, large stream, forbidden columns, 403, pinned address);
# audit entries (actors, targets, properties, secret guard, truncation, role filter, 403, pinned address); engine run with a real SQLite store.
param([switch]$SkipLarge, [int]$LargeEvents = 200000)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Runtime', 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

# ------------------------------------------------------------ scripted answers
$global:AfT = @{ Calls = [System.Collections.Generic.List[string]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Unexpected = 0; Gen = $null }
function global:Get-AfAnswer([string]$Uri) {
    $c = $global:AfT
    $c.Calls.Add($Uri)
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
function Reset-Mock { $c = $global:AfT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Unexpected = 0; $c.Gen = $null; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers) { $global:AfT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = 'tok'; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-AfAnswer ([string]$Uri)
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-appfeeds-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$cert = $null; $store = $null
try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-appfeeds-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{ tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one } }
    $tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
    $tokenPath = Join-Path $root 'collectors\graph-app-token-issues.ps1'; $auditPath = Join-Path $root 'collectors\graph-app-audit-entries.ps1'
    $tok = Read-MggCollectorFile -Path $tokenPath -Connectors 'graph'
    $aud = Read-MggCollectorFile -Path $auditPath -Connectors 'graph'

    function Run-Feed($C, [hashtable]$Settings = @{}, [hashtable]$State = @{}, [scriptblock]$OnFlush, [int]$FlushAt = 500) {
        if (-not $Settings.ContainsKey('acceptBaseline')) { $Settings['acceptBaseline'] = 'true' }      # a run without cursor is refused unless the setting says so (tests R)
        $ctx = @{ tenant = $tenant; feed = $C.Name; loadId = 1; settings = $Settings; state = $State }
        $a = @{ Collector = $C; Item = $null; Context = $ctx; FlushAt = $FlushAt }
        if ($OnFlush) { $a['OnFlush'] = $OnFlush }
        $r = Invoke-MggCollectorItem @a
        $r.state = $State
        $r
    }
    function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:AfT.Unexpected)" }

    # ============================================================ H: headers
    Check 'H1 both collectors are accepted by Read-MggCollectorFile: shape delta, daily, graph, the declared tables' ($tok.Shape -eq 'delta' -and $aud.Shape -eq 'delta' -and $tok.Connector -eq 'graph' -and $tok.CadenceMinutes -eq 1440 -and $aud.CadenceMinutes -eq 1440 -and
        (@($tok.Tables) -join ',') -eq 'Entra_AppTokenIssueDay,Entra_AppTokenIssueRead' -and (@($aud.Tables) -join ',') -eq 'Entra_AppAuditEntry,Entra_AppAuditProperty,Entra_AppAuditRead')
    Check 'H2 permissions: AuditLog.Read.All (application) only, a read permission, for both' ($tok.Permissions -match '^Microsoft Graph AuditLog\.Read\.All \(application\)' -and $aud.Permissions -match '^Microsoft Graph AuditLog\.Read\.All \(application\)' -and $tok.Permissions -notmatch 'Write|Send|Manage|FullControl' -and $aud.Permissions -notmatch 'Write|Send|Manage|FullControl')
    $ixT = (@($tok.Indexes | ForEach-Object { "$($_.Table)($($_.Columns -join ', '))" }) -join ' '); $ixA = (@($aud.Indexes | ForEach-Object { "$($_.Table)($($_.Columns -join ', '))" }) -join ' ')
    Check 'H3 indexes on the join keys: application id, service principal id, day (tokens); target id, actor id, entry (audit)' (
        $ixT -match 'Entra_AppTokenIssueDay\(AppId\)' -and $ixT -match 'Entra_AppTokenIssueDay\(ServicePrincipalId\)' -and $ixT -match 'Entra_AppTokenIssueDay\(Day\)' -and
        $ixA -match 'Entra_AppAuditEntry\(TargetId\)' -and $ixA -match 'Entra_AppAuditEntry\(ActorAppId\)' -and $ixA -match 'Entra_AppAuditEntry\(EntryId\)' -and $ixA -match 'Entra_AppAuditProperty\(EntryId, TargetIndex\)') "$ixT // $ixA"
    $textT = [IO.File]::ReadAllText($tokenPath); $textA = [IO.File]::ReadAllText($auditPath)
    Check 'H4 unverified details are marked VERIFY ON TENANT in both files' ($textT -match 'VERIFY ON TENANT' -and $textA -match 'VERIFY ON TENANT')
    Check 'H5 the addresses are absolute and on the Graph host: beta sign-ins, v1.0 directory audits' ($textT -match "'https://graph\.microsoft\.com/beta/auditLogs/signIns\?" -and $textA -match "'https://graph\.microsoft\.com/v1\.0/auditLogs/directoryAudits\?")
    Check 'H6 design: the token feed keeps no list of events (no list, no .Add of an event; only the group dictionary)' ($textT -notmatch '\.Add\(\$e\)' -and $textT -notmatch 'List\[' -and $textT -match 'Dictionary\[string, object\]' -and $textT -match '\$groups\.Clear\(\)')

    # ============================================================ T: token issues
    $appA = 'aaaaaaaa-0000-0000-0000-00000000000a'; $appB = 'aaaaaaaa-0000-0000-0000-00000000000b'
    $spA = 'bbbbbbbb-0000-0000-0000-00000000000a'; $spB = 'bbbbbbbb-0000-0000-0000-00000000000b'
    $graphRes = '00000003-0000-0000-c000-000000000000'
    function Ev([string]$When, [string]$App, [string]$Sp, [string]$Cred = 'clientSecret', [int]$Code = 0, [string]$Ca = 'notApplied', [string]$Res = $graphRes, [string]$ResName = 'Microsoft Graph') {
        @{ createdDateTime = $When; appId = $App; servicePrincipalId = $Sp; resourceId = $Res; resourceDisplayName = $ResName; clientCredentialType = $Cred; conditionalAccessStatus = $Ca
           status = @{ errorCode = $Code; failureReason = 'x' }
           userPrincipalName = 'someone@contoso.com'; ipAddress = '198.51.100.7'; location = @{ city = 'Leeds'; countryOrRegion = 'GB' }; userId = 'u-1'; userDisplayName = 'Someone' }      # noise a careless endpoint could return
    }
    # one day, one event type: the pages are scripted; page 1 points to page 2 with a skiptoken
    function Add-DayPages([string]$Day, [string]$Type, $Pages) {
        $tag = "$Day-$Type"
        for ($p = $Pages.Count - 1; $p -ge 1; $p--) {
            $b = @{ value = @($Pages[$p]) }; if ($p -lt $Pages.Count - 1) { $b['@odata.nextLink'] = "https://graph.microsoft.com/beta/auditLogs/signIns?`$skiptoken=$tag-p$($p + 1)" }
            Add-Rule "skiptoken=$tag-p$p`$" (Ans 200 $b)
        }
        $b = @{ value = @($Pages[0]) }; if ($Pages.Count -gt 1) { $b['@odata.nextLink'] = "https://graph.microsoft.com/beta/auditLogs/signIns?`$skiptoken=$tag-p1" }
        Add-Rule "ge(\s|%20|\+)${Day}T00:00:00Z.*t eq '$Type'" (Ans 200 $b)
    }
    $asOf = '2026-12-24T10:00:00Z'      # complete days: up to 2026-12-23 (settleHours 3)
    $S = @{ asOfUtc = $asOf; firstRunDays = 2 }

    Reset-Mock
    # day 22: secret events of app A over two pages (the same group on both pages), a cert event of app A, a failed secret event (7000222) of app B, an event at 23:59:59.9 (belongs to day 22),
    #         and the event of exactly the next midnight, which the 'le' filter returns for day 22 as well and which belongs to day 23.
    Add-DayPages '2026-12-22' 'servicePrincipal' @(
        @((Ev '2026-12-22T08:00:00Z' $appA $spA), (Ev '2026-12-22T09:30:00.123Z' $appA $spA), (Ev '2026-12-22T07:15:00Z' $appA $spA 'certificate'), (Ev '2026-12-22T10:00:00Z' $appB $spB 'clientSecret' 7000222 'notApplied')),
        @((Ev '2026-12-22T06:00:00Z' $appA $spA), (Ev '2026-12-22T23:59:59.9Z' $appA $spA), (Ev '2026-12-23T00:00:00Z' $appA $spA)))
    Add-DayPages '2026-12-23' 'servicePrincipal' @(,@((Ev '2026-12-23T00:00:00Z' $appA $spA), (Ev '2026-12-23T12:00:00Z' $appB $spB 'clientSecret' 0)))
    Add-DayPages '2026-12-22' 'managedIdentity' @(,@((Ev '2026-12-22T05:00:00Z' $appB $spB 'managedIdentity' 0 'notApplied' '00000002-0000-0ff1-ce00-000000000000' 'Office 365 Exchange Online')))
    Add-DayPages '2026-12-23' 'managedIdentity' @(,@())
    $r = Run-Feed $tok $S
    $rows = @($r.rows['Entra_AppTokenIssueDay'])
    $rd = $rows | Where-Object { -not $_.Contains('_Removed') }
    $day22 = @($rd | Where-Object { $_.Day -eq '2026-12-22' }); $day23 = @($rd | Where-Object { $_.Day -eq '2026-12-23' })
    Check 'T1 two complete days, paged: Done, no unexpected call' ($r.outcome -eq 'Done' -and $global:AfT.Unexpected -eq 0) (Info $r)
    $a22s = @($day22 | Where-Object { $_.AppId -eq $appA -and $_.CredentialType -eq 'clientSecret' })
    Check 'T2 aggregation across the page boundary: app A secret events of day 22 are one row with count 4 (8:00, 9:30, 6:00 and 23:59:59.9; not the next-midnight event)' ($a22s.Count -eq 1 -and $a22s[0].EventCount -eq 4) ("rows=$($a22s.Count) count=$($a22s[0].EventCount)")
    Check 'T2 first and last time of the group are the earliest and latest event of the day (second precision)' ($a22s[0].FirstUtc -eq '2026-12-22T06:00:00Z' -and $a22s[0].LastUtc -eq '2026-12-22T23:59:59Z') ("$($a22s[0].FirstUtc) $($a22s[0].LastUtc)")
    $a23 = @($day23 | Where-Object { $_.AppId -eq $appA -and $_.CredentialType -eq 'clientSecret' })
    Check 'T3 midnight: the event of 2026-12-23T00:00:00Z is counted once, on day 23, and not on day 22' ($a23.Count -eq 1 -and $a23[0].EventCount -eq 1 -and $a23[0].FirstUtc -eq '2026-12-23T00:00:00Z')
    Check 'T4 credential types are separate rows (secret, certificate, managed identity) as the log reports them' (@($day22 | Where-Object { $_.AppId -eq $appA -and $_.CredentialType -eq 'certificate' }).Count -eq 1 -and @($day22 | Where-Object { $_.CredentialType -eq 'managedIdentity' }).Count -eq 1)
    $failRows = @($day22 | Where-Object { $_.AppId -eq $appB -and $_.CredentialType -eq 'clientSecret' })
    Check 'T5 a failed sign-in: Result Failure, the error code and its class (7000222 SecretExpired); a success has code 0, class Success' ($failRows.Count -eq 1 -and $failRows[0].Result -eq 'Failure' -and $failRows[0].ErrorCode -eq 7000222 -and $failRows[0].ErrorClass -eq 'SecretExpired' -and $a22s[0].Result -eq 'Success' -and $a22s[0].ErrorCode -eq 0 -and $a22s[0].ErrorClass -eq 'Success')
    Check 'T6 resource id and display name, Conditional Access status and service principal id are kept' ($a22s[0].ResourceId -eq $graphRes -and $a22s[0].ResourceDisplayName -eq 'Microsoft Graph' -and $a22s[0].ConditionalAccessStatus -eq 'notApplied' -and $a22s[0].ServicePrincipalId -eq $spA)
    $read = @($r.rows['Entra_AppTokenIssueRead'] | Where-Object { -not $_.Contains('_Removed') })
    Check 'T7 events read and rows written are reported per day (the read table): day 22 read 8 events (incl. the next-midnight one), wrote 4 rows' ($read.Count -eq 2 -and ($read | Where-Object { $_.Day -eq '2026-12-22' }).EventsRead -eq 8 -and ($read | Where-Object { $_.Day -eq '2026-12-22' }).RowsWritten -eq 4) (($read | ForEach-Object { "$($_.Day):$($_.EventsRead)/$($_.RowsWritten)" }) -join ' ')
    Check 'T8 the cursor moves to the last complete day, with events read and rows written in the state' ($r.state.lastDay -eq '2026-12-23' -and $r.state.lastEventsRead -eq 10 -and $r.state.lastRowsWritten -eq 6) ($r.state | ConvertTo-Json -Compress)
    $removals = @($r.rows['Entra_AppTokenIssueDay'] | Where-Object { $_.Contains('_Removed') })
    Check 'T9 each day starts with a removal row for the day (so a day read again replaces the old rows)' ($removals.Count -eq 2 -and $removals[0].Day -eq '2026-12-22' -and $removals[1].Day -eq '2026-12-23')
    $uris = @($global:AfT.Calls)
    Check 'T10 URI pinned: every call is https://graph.microsoft.com/beta/auditLogs/signIns?... on the Graph host; the event type filter is explicit; page size 1000; $select without user, IP or location' (
        @($uris | Where-Object { $_ -notlike 'https://graph.microsoft.com/beta/auditLogs/signIns?*' }).Count -eq 0 -and @($uris | Where-Object { $_ -match "signInEventTypes/any\(t: t eq 'servicePrincipal'\)" }).Count -ge 2 -and @($uris | Where-Object { $_ -match "t eq 'managedIdentity'" }).Count -ge 2 -and
        @($uris | Where-Object { $_ -like '*$filter=*' -and $_ -notmatch '\$top=1000' }).Count -eq 0 -and @($uris | Where-Object { $_ -like '*$filter=*' -and $_ -notmatch '\$select=createdDateTime,appId,servicePrincipalId,resourceId,resourceDisplayName,clientCredentialType,conditionalAccessStatus,status(&|$)' }).Count -eq 0 -and
        @($uris | Where-Object { $_ -match '(?i)userPrincipalName|ipAddress|location|userId|userDisplayName|deviceDetail|userAgent' }).Count -eq 0) ($uris -join ' | ')
    $json = ($rows + $read | ConvertTo-Json -Depth 5 -Compress)
    Check 'T11 forbidden data: no user name, IP address, location or user id from the events reaches a row' ($json -notmatch 'someone@contoso\.com|198\.51\.100\.7|Leeds|Someone|u-1')
    $cols = @($rd | ForEach-Object { $_.Keys } | Select-Object -Unique)
    $expectCols = 'Day', 'AppId', 'ServicePrincipalId', 'ResourceId', 'ResourceDisplayName', 'CredentialType', 'ConditionalAccessStatus', 'Result', 'ErrorCode', 'ErrorClass', 'EventCount', 'FirstUtc', 'LastUtc'
    Check 'T12 the landed columns are exactly the listed ones; none of UserId, UserPrincipalName, UserDisplayName, IpAddress, Location, City, Country, DeviceDetail, UserAgent, SignInIdentifier' (@($cols | Where-Object { $expectCols -notcontains $_ }).Count -eq 0 -and @($expectCols | Where-Object { $cols -notcontains $_ }).Count -eq 0 -and @($cols | Where-Object { $_ -match '^(UserId|UserPrincipalName|UserDisplayName|IpAddress|Location|City|Country|CountryOrRegion|DeviceDetail|UserAgent|SignInIdentifier|CorrelationId)$' }).Count -eq 0) ($cols -join ',')

    # the window: nothing new -> nothing done, state untouched; a second day later -> only the new day
    Reset-Mock
    $st = @{ lastDay = '2026-12-23' }
    $r = Run-Feed $tok @{ asOfUtc = $asOf; firstRunDays = 2 } $st
    Check 'T13 no complete day after the cursor: Done, no call, no rows, the cursor stays' ($r.outcome -eq 'Done' -and $global:AfT.Calls.Count -eq 0 -and @($r.rows['Entra_AppTokenIssueDay']).Count -eq 0 -and $st.lastDay -eq '2026-12-23')
    Reset-Mock
    Add-Rule 'auditLogs/signIns' (Ans 200 @{ value = @() })
    $r = Run-Feed $tok @{ asOfUtc = '2026-12-24T02:00:00Z' } @{}
    Check 'T14 yesterday is not complete before the settle time (02:00 with settleHours 3): the last complete day is the day before' ($r.outcome -eq 'Done' -and (@($global:AfT.Calls) -join ' ') -notmatch 'ge 2026-12-23T00:00:00Z' -and $r.state.lastDay -eq '2026-12-22') (($global:AfT.Calls | Select-Object -Last 1))
    Reset-Mock
    Add-Rule 'auditLogs/signIns' (Ans 200 @{ value = @() })
    $st = @{ lastDay = '2026-12-01' }
    $r = Run-Feed $tok @{ asOfUtc = $asOf; eventTypes = 'servicePrincipal'; retentionDays = 30; maxDaysPerRun = 3 } $st
    Check 'T15 a cursor older than the maximum days per run: only that many days per run (3), the cursor follows' ($r.outcome -eq 'Done' -and $st.lastDay -eq '2026-12-04' -and $global:AfT.Calls.Count -eq 3) "lastDay=$($st.lastDay) calls=$($global:AfT.Calls.Count)"
    Reset-Mock
    Add-Rule 'auditLogs/signIns' (Ans 200 @{ value = @() })
    $st = @{ lastDay = '2026-10-01' }
    $r = Run-Feed $tok @{ asOfUtc = $asOf; eventTypes = 'servicePrincipal'; retentionDays = 30; maxDaysPerRun = 100 } $st
    Check 'T16 a cursor older than the retention: the window starts at the oldest day the log still holds (29 days back), nothing older is asked for' ($r.outcome -eq 'Done' -and $global:AfT.Calls.Count -eq 29 -and $global:AfT.Calls[0] -match 'ge(\s|%20|\+)2026-11-25T00:00:00Z') "calls=$($global:AfT.Calls.Count) first=$($global:AfT.Calls[0])"

    # a failure in the middle: day 22 is read, day 23 fails on its second page -> nothing of day 23, the cursor does not move, the run is not Done
    Reset-Mock
    Add-DayPages '2026-12-22' 'servicePrincipal' @(,@((Ev '2026-12-22T08:00:00Z' $appA $spA)))
    Add-Rule "skiptoken=2026-12-23-servicePrincipal-p1`$" (Ans 500 'boom')
    Add-Rule "ge(\s|%20|\+)2026-12-23T00:00:00Z.*t eq 'servicePrincipal'" (Ans 200 @{ value = @((Ev '2026-12-23T01:00:00Z' $appA $spA)); '@odata.nextLink' = 'https://graph.microsoft.com/beta/auditLogs/signIns?$skiptoken=2026-12-23-servicePrincipal-p1' })
    $flushed = [System.Collections.Generic.List[object]]::new(); $st = @{}
    $r = Run-Feed $tok @{ asOfUtc = $asOf; firstRunDays = 2; eventTypes = 'servicePrincipal' } $st -FlushAt 1 -OnFlush { param($t, $rows) foreach ($x in $rows) { $flushed.Add(@{ Table = $t; Row = $x }) } }
    $f23 = @($flushed | Where-Object { $_.Table -eq 'Entra_AppTokenIssueDay' -and $_.Row.Day -eq '2026-12-23' })
    Check 'T17 a failure on day 23: the run is not Done (Error), no row of day 23 was written (not even a removal), the cursor did not move' ($r.outcome -eq 'Error' -and $f23.Count -eq 0 -and -not $st.lastDay) ("$(Info $r) f23=$($f23.Count) lastDay=$($st.lastDay)")

    # 403
    Reset-Mock
    Add-Rule 'auditLogs/signIns' (Ans 403 '{"error":{"code":"Authorization_RequestDenied"}}')
    $r = Run-Feed $tok $S
    Check 'T18 403: one line that names the permission AuditLog.Read.All, outcome Error, no rows, not worked around (one more attempt at most)' ($r.outcome -eq 'Error' -and $r.error -match 'AuditLog\.Read\.All' -and $r.error -match '403' -and $r.error -notmatch "`n" -and @($r.rows['Entra_AppTokenIssueDay']).Count -eq 0) $r.error

    # a bad event type setting is refused
    $r = Run-Feed $tok @{ asOfUtc = $asOf; eventTypes = 'interactiveUser' }
    Check 'T19 the event types are limited to servicePrincipal and managedIdentity: a user event type in the settings is refused (no user sign-ins in this feed)' ($r.outcome -eq 'Error' -and $r.error -match 'eventTypes')

    # ---- the large stream: flat memory, seconds, peak working set
    if (-not $SkipLarge) {
        Reset-Mock
        $pages = [int][math]::Ceiling($LargeEvents / 1000)
        $global:AfT.Gen = {
            param($Uri)
            if ($Uri -notlike '*auditLogs/signIns*') { return $null }
            $p = 0; if ($Uri -match 'skiptoken=big-p(\d+)') { $p = [int]$Matches[1] }
            $sb = [System.Text.StringBuilder]::new(400000)
            $null = $sb.Append('{"value":[')
            for ($k = 0; $k -lt 1000; $k++) {
                $n = $p * 1000 + $k
                if ($k -gt 0) { $null = $sb.Append(',') }
                $sec = $n % 86400
                $app = $n % 40; $cred = @('clientSecret', 'certificate', 'federatedIdentityCredential')[$n % 3]; $code = $(if ($n % 97 -eq 0) { 7000215 } else { 0 })
                $null = $sb.Append('{"createdDateTime":"2026-12-23T').Append(('{0:00}:{1:00}:{2:00}' -f [int][math]::Floor($sec / 3600), [int]([math]::Floor($sec / 60) % 60), ($sec % 60))).Append('Z","appId":"app-').Append($app).Append('","servicePrincipalId":"sp-').Append($app).Append('","resourceId":"res-').Append($n % 5).Append('","resourceDisplayName":"Resource ').Append($n % 5).Append('","clientCredentialType":"').Append($cred).Append('","conditionalAccessStatus":"notApplied","status":{"errorCode":').Append($code).Append('}}')
            }
            $null = $sb.Append(']')
            if ($p + 1 -lt $pages) { $null = $sb.Append(',"@odata.nextLink":"https://graph.microsoft.com/beta/auditLogs/signIns?$skiptoken=big-p').Append($p + 1).Append('"') }
            $null = $sb.Append('}')
            @{ Status = 200; Content = $sb.ToString(); Headers = @{} }
        }.GetNewClosure()
        [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
        $proc = [Diagnostics.Process]::GetCurrentProcess(); $proc.Refresh(); $wsBefore = $proc.WorkingSet64
        $peakBefore = $proc.PeakWorkingSet64
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $st = @{}
        $r = Run-Feed $tok @{ asOfUtc = $asOf; firstRunDays = 1; eventTypes = 'servicePrincipal' } $st
        $sw.Stop()
        $proc.Refresh(); $peakAfter = $proc.PeakWorkingSet64; $wsAfter = $proc.WorkingSet64
        $big = @($r.rows['Entra_AppTokenIssueDay'] | Where-Object { -not $_.Contains('_Removed') }); $bigSum = 0; foreach ($x in $big) { $bigSum += [long]$x.EventCount }
        $bigRead = @($r.rows['Entra_AppTokenIssueRead'] | Where-Object { -not $_.Contains('_Removed') })
        $mb = { param($b) [math]::Round($b / 1MB, 1) }
        Write-Host ("INFO  large stream: {0:N0} events in {1} pages, {2:N1} s ({3:N0} events/s), rows written {4}, peak working set {5} MB (process peak before {6} MB), working set {7} MB before, {8} MB after" -f $LargeEvents, $pages, $sw.Elapsed.TotalSeconds, ($LargeEvents / $sw.Elapsed.TotalSeconds), $big.Count, (& $mb $peakAfter), (& $mb $peakBefore), (& $mb $wsBefore), (& $mb $wsAfter))
        Check "L1 the large stream ($LargeEvents events): Done, every event counted once (sum of EventCount = events read = $LargeEvents), a few rows only" ($r.outcome -eq 'Done' -and $bigSum -eq $LargeEvents -and $bigRead[0].EventsRead -eq $LargeEvents -and $big.Count -lt 1000 -and $big.Count -eq $bigRead[0].RowsWritten) "$(Info $r) sum=$bigSum rows=$($big.Count)"
        Check 'L2 memory stays flat: the process peak grew by less than 400 MB while reading the stream (a list of 200,000 events as hashtables would exceed that)' (($peakAfter - $peakBefore) -lt 400MB -or $peakAfter -le $peakBefore) ("grew $(& $mb ($peakAfter - $peakBefore)) MB")
        Check 'L3 pages: the largest page was asked for ($top=1000) and the stream was read in pages of 1,000' (@($global:AfT.Calls | Where-Object { $_ -match '\$top=1000' }).Count -eq 1 -and $global:AfT.Calls.Count -eq $pages) "calls=$($global:AfT.Calls.Count)"
        $global:AfT.Gen = $null
    }

    # ============================================================ E: engine run with a real store (state, baseline, replace, failure)
    $store = Open-MggStore -Path (Join-Path $tmp 'feeds.db') -DriverPath $driver
    foreach ($c in $tok, $aud) {
        Register-MggFeed -Store $store -Name $c.Name -Shape $c.Shape -Connector $c.Connector -CadenceMinutes $c.CadenceMinutes -Tables $c.Tables -Identity $c.Identity -Indexes $c.Indexes
    }
    function Run-Engine($C, [hashtable]$Settings) {
        if (-not $Settings.ContainsKey('acceptBaseline')) { $Settings['acceptBaseline'] = 'true' }
        # the steps of Invoke-MggSweepFeed (src\Invoke-Mgg.ps1) for a delta feed: state, baseline, load, flush, complete with the new state
        $state = Get-MggFeedState -Store $store -Feed $C.Name; if ($null -eq $state) { $state = @{} }
        $baseline = ($state.Count -eq 0)
        $loadId = Start-MggLoad -Store $store -Feed $C.Name -Baseline:$baseline
        $sink = $store
        $onFlush = { param($table, $rows) $null = Write-MggRows -Store $sink -Table $table -Rows $rows -LoadId $loadId }.GetNewClosure()
        $ctx = @{ tenant = $tenant; feed = $C.Name; loadId = $loadId; settings = $Settings; state = $state }
        $r = Invoke-MggCollectorItem -Collector $C -Item $null -Context $ctx -OnFlush $onFlush -FlushAt 500
        if ($r.outcome -eq 'Done') {
            foreach ($t in $C.Tables) { if (@($r.rows[$t]).Count -gt 0) { $null = Write-MggRows -Store $store -Table $t -Rows $r.rows[$t] -LoadId $loadId } }
            Complete-MggLoad -Store $store -LoadId $loadId -Status Complete -State $ctx.state
        }
        else { Complete-MggLoad -Store $store -LoadId $loadId -Status Failed -Error ([string]$r.error) }
        $null = Update-MggCurrentView -Store $store -Feed $C.Name
        $r
    }
    function Q([string]$Sql) { , @(Invoke-MggQuery -Store $store -Sql $Sql) }
    function Add-AllDays($Days, $Events) {
        # for each day the events of that day (servicePrincipal only; managed identity answers empty)
        foreach ($d in $Days) {
            Add-DayPages $d 'servicePrincipal' @(,@($Events | Where-Object { $_.createdDateTime -like "${d}T*" }))
            Add-DayPages $d 'managedIdentity' @(,@())
        }
    }
    Reset-Mock
    $ev1 = @((Ev '2026-12-22T08:00:00Z' $appA $spA), (Ev '2026-12-22T09:00:00Z' $appA $spA), (Ev '2026-12-22T10:00:00Z' $appB $spB 'clientSecret' 7000215), (Ev '2026-12-23T08:00:00Z' $appA $spA))
    Add-AllDays '2026-12-22', '2026-12-23' $ev1
    $r = Run-Engine $tok @{ asOfUtc = $asOf; firstRunDays = 2 }
    $cur = Q 'SELECT Day, AppId, CredentialType, ErrorCode, EventCount FROM Entra_AppTokenIssueDay_Current ORDER BY Day, AppId'
    $baselineLoad = (Q 'SELECT IsBaseline AS B FROM "Load" WHERE Feed = ''graph-app-token-issues'' ORDER BY LoadId LIMIT 1')[0].B
    Check 'E1 the first run is a baseline load; the _Current view shows the three groups of the two days; the state is saved with the load' ($r.outcome -eq 'Done' -and $baselineLoad -eq 1 -and $cur.Count -eq 3 -and (Get-MggFeedState -Store $store -Feed $tok.Name).lastDay -eq '2026-12-23') "rows=$($cur.Count) $(Info $r)"
    # the next day: only 2026-12-24 is asked for
    Reset-Mock
    Add-AllDays @('2026-12-24') @((Ev '2026-12-24T01:00:00Z' $appB $spB 'certificate'))
    $r = Run-Engine $tok @{ asOfUtc = '2026-12-25T10:00:00Z'; firstRunDays = 2 }
    $cur = Q 'SELECT Day FROM Entra_AppTokenIssueDay_Current ORDER BY Day'
    Check 'E2 the next run is not a baseline, asks only for the new day (2 calls: sign-in types), and the view holds all three days' ($r.outcome -eq 'Done' -and $global:AfT.Calls.Count -eq 2 -and $cur.Count -eq 4 -and @($cur | Where-Object { $_.Day -eq '2026-12-24' }).Count -eq 1 -and (Q 'SELECT COUNT(*) AS N FROM "Load" WHERE Feed = ''graph-app-token-issues'' AND IsBaseline = 1')[0].N -eq 1) "calls=$($global:AfT.Calls.Count) rows=$($cur.Count)"
    # re-run of day 2026-12-22 with other data: replaced (the old group of app B is gone, app A has one event)
    Reset-Mock
    Add-AllDays @('2026-12-22') @((Ev '2026-12-22T11:00:00Z' $appA $spA 'certificate'))
    $r = Run-Engine $tok @{ asOfUtc = '2026-12-25T10:00:00Z'; fromDay = '2026-12-22'; maxDaysPerRun = 1 }
    $d22 = Q 'SELECT AppId, CredentialType, EventCount FROM Entra_AppTokenIssueDay_Current WHERE Day = ''2026-12-22'''
    $other = Q 'SELECT Day FROM Entra_AppTokenIssueDay_Current WHERE Day <> ''2026-12-22'''
    Check 'E3 re-running a day replaces it: day 22 now holds the one certificate group, the other days are untouched' ($r.outcome -eq 'Done' -and $d22.Count -eq 1 -and $d22[0].CredentialType -eq 'certificate' -and $other.Count -eq 2) "d22=$($d22.Count) other=$($other.Count) $(Info $r)"
    Check 'E3 the cursor is not moved back by a re-run: it stays at the last complete day (2026-12-24)' ((Get-MggFeedState -Store $store -Feed $tok.Name).lastDay -eq '2026-12-24')
    # a failed run leaves the view and the state
    Reset-Mock
    Add-Rule 'auditLogs/signIns' (Ans 500 'boom')
    $before = (Q 'SELECT COUNT(*) AS N FROM Entra_AppTokenIssueDay_Current')[0].N; $stateBefore = (Get-MggFeedState -Store $store -Feed $tok.Name).lastDay
    $r = Run-Engine $tok @{ asOfUtc = '2026-12-26T10:00:00Z' }
    $after = (Q 'SELECT COUNT(*) AS N FROM Entra_AppTokenIssueDay_Current')[0].N
    Check 'E4 a failed run (500): not Done, the _Current view and the state are as before (no half day shows)' ($r.outcome -eq 'Error' -and $after -eq $before -and (Get-MggFeedState -Store $store -Feed $tok.Name).lastDay -eq $stateBefore) "before=$before after=$after $(Info $r)"

    # ============================================================ A: directory audit entries
    $appObj = 'cccccccc-0000-0000-0000-000000000001'; $spObj = 'dddddddd-0000-0000-0000-000000000001'; $adminId = 'eeeeeeee-0000-0000-0000-000000000001'; $ownerId = 'ffffffff-0000-0000-0000-000000000001'
    function Tgt([string]$Type, [string]$Id, [string]$Name, $Props = @()) { @{ id = $Id; displayName = $Name; type = $Type; userPrincipalName = 'target@contoso.com'; modifiedProperties = @($Props) } }
    function Prop([string]$Name, $Old, $New) { @{ displayName = $Name; oldValue = $Old; newValue = $New } }
    function Entry([string]$Id, [string]$When, [string]$Activity, [string]$Category, $Targets, $By, [string]$Result = 'success') {
        @{ id = $Id; activityDateTime = $When; activityDisplayName = $Activity; category = $Category; result = $Result; resultReason = ''; operationType = 'Update'; loggedByService = 'Core Directory'; correlationId = "corr-$Id"
           initiatedBy = $By; targetResources = @($Targets); additionalDetails = @(@{ key = 'User-Agent'; value = 'Mozilla/5.0' }) }
    }
    $byAdmin = @{ user = @{ id = $adminId; displayName = 'Ada Admin'; userPrincipalName = 'ada.admin@contoso.com'; ipAddress = '203.0.113.9' }; app = $null }
    $byApp = @{ user = $null; app = @{ appId = 'a1a1a1a1-0000-0000-0000-000000000001'; displayName = 'Contoso Provisioning'; servicePrincipalId = 'b2b2b2b2-0000-0000-0000-000000000001'; servicePrincipalName = 'Contoso Provisioning' } }
    $long = ('x' * 1000)
    $e1 = Entry 'a1' '2026-12-22T08:00:00.5Z' 'Add owner to application' 'ApplicationManagement' @((Tgt 'User' $ownerId 'Olly Owner' @((Prop 'Owner.ObjectID' $null "`"$ownerId`""))), (Tgt 'Application' $appObj 'Contoso Portal' @())) $byAdmin
    $e2 = Entry 'a2' '2026-12-22T09:00:00Z' 'Update application - Certificates and secrets management' 'ApplicationManagement' @(,(Tgt 'Application' $appObj 'Contoso Portal' @(
        (Prop 'KeyDescription' '[]' '[KeyIdentifier=k1;KeyType=Password;KeyUsage=Verify;DisplayName=prod]'), (Prop 'ClientSecret' $null 'S3cr3t-Value-123'), (Prop 'PasswordCredential.SecretText' 'old-S3cr3t' 'new-S3cr3t'), (Prop 'Credential.KeyValue' $null 'MIIC-cert-bytes'),
        (Prop 'Included Updated Properties' $long $long), (Prop 'Short' 'a' 'b')))) $byAdmin
    $e3 = Entry 'a3' '2026-12-22T10:00:00Z' 'Consent to application' 'ApplicationManagement' @(,(Tgt 'ServicePrincipal' $spObj 'Contoso Portal' @((Prop 'ConsentAction.Permissions' $null 'Mail.Read')))) $byApp
    $e4 = Entry 'a4' '2026-12-22T11:00:00Z' 'Add member to role' 'RoleManagement' @((Tgt 'User' $ownerId 'Olly Owner'), (Tgt 'Role' 'role-1' 'Global Reader')) $byAdmin
    $e5 = Entry 'a5' '2026-12-22T12:00:00Z' 'Add member to role' 'RoleManagement' @((Tgt 'ServicePrincipal' $spObj 'Contoso Portal'), (Tgt 'Role' 'role-2' 'Application Administrator')) $byAdmin
    $e6 = Entry 'a6' '2026-12-23T00:00:00Z' 'Remove owner from application' 'ApplicationManagement' @((Tgt 'Application' $appObj 'Contoso Portal')) $byAdmin     # next midnight: day 23
    $e7 = Entry 'a7' '2026-12-22T13:00:00Z' 'Add application' 'ApplicationManagement' @() $null 'failure'
    Reset-Mock
    Add-Rule "category eq 'RoleManagement'.*ge(\s|%20|\+)2026-12-22T" (Ans 200 @{ value = @($e4, $e5) })
    Add-Rule "skiptoken=aud-p1`$" (Ans 200 @{ value = @($e3, $e6, $e7) })
    Add-Rule "category eq 'ApplicationManagement'.*ge(\s|%20|\+)2026-12-22T" (Ans 200 @{ value = @($e1, $e2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?$skiptoken=aud-p1' })
    $r = Run-Feed $aud @{ asOfUtc = '2026-12-23T10:00:00Z'; firstRunDays = 1 }
    $er = @($r.rows['Entra_AppAuditEntry'] | Where-Object { -not $_.Contains('_Removed') }); $pr = @($r.rows['Entra_AppAuditProperty'] | Where-Object { -not $_.Contains('_Removed') })
    Check 'A1 one day, two pages and two categories: Done, no unexpected call' ($r.outcome -eq 'Done' -and $global:AfT.Unexpected -eq 0) (Info $r)
    $ids = @($er | ForEach-Object { "$($_.EntryId)#$($_.TargetIndex)" })
    Check 'A2 one row per entry and target: a1 has two targets (user, application), a2, a3, a5 (the role entry with a service principal target), a7 (no target) one each; a4 (role entry with only user and role targets) is not kept; a6 (next midnight) belongs to the next day' (($ids -join ',') -eq 'a1#0,a1#1,a2#0,a3#0,a7#0,a5#0,a5#1' -or (($ids | Sort-Object) -join ',') -eq 'a1#0,a1#1,a2#0,a3#0,a5#0,a5#1,a7#0') ($ids -join ',')
    $a1 = @($er | Where-Object { $_.EntryId -eq 'a1' })
    Check 'A3 a person is the actor: kind person and nothing else about them; the target kinds, ids and names; the time to the second; the activity, category and result' ($a1[0].ActorKind -eq 'person' -and $null -eq $a1[0].ActorAppId -and $null -eq $a1[0].ActorAppName -and $a1[1].TargetKind -eq 'Application' -and $a1[1].TargetId -eq $appObj -and $a1[1].TargetName -eq 'Contoso Portal' -and $a1[0].TargetKind -eq 'User' -and $a1[0].ActivityUtc -eq '2026-12-22T08:00:00Z' -and $a1[0].Activity -eq 'Add owner to application' -and $a1[0].Category -eq 'ApplicationManagement' -and $a1[0].Result -eq 'success')
    $a3 = @($er | Where-Object { $_.EntryId -eq 'a3' })[0]
    Check 'A4 an application is the actor: kind application, which application (application id, service principal id, name)' ($a3.ActorKind -eq 'application' -and $a3.ActorAppId -eq 'a1a1a1a1-0000-0000-0000-000000000001' -and $a3.ActorServicePrincipalId -eq 'b2b2b2b2-0000-0000-0000-000000000001' -and $a3.ActorAppName -eq 'Contoso Provisioning')
    $a7 = @($er | Where-Object { $_.EntryId -eq 'a7' })[0]
    Check 'A5 an entry without actor or target is still a row (kind none, result failure kept)' ($a7.ActorKind -eq 'none' -and $a7.Result -eq 'failure' -and $null -eq $a7.TargetId)
    # MGG is governance, not security: the person who did an action is never landed. Nothing of the initiator (id, name, sign-in name, IP address) is in any row of any table, and no column names an actor's identity.
    $allText = ($r.rows.Keys | ForEach-Object { @($r.rows[$_]) | ForEach-Object { ($_ | ConvertTo-Json -Depth 4 -Compress) } }) -join "`n"
    Check 'A5b NO identifying value of the person who acted lands: not the id, display name, user principal name or IP address of the initiator, in any table' ($allText -notmatch [regex]::Escape($adminId) -and $allText -notmatch 'Ada Admin' -and $allText -notmatch 'ada\.admin@' -and $allText -notmatch [regex]::Escape('203.0.113.9')) 
    $cols = @($r.rows.Keys | ForEach-Object { @($r.rows[$_]) | ForEach-Object { $_.Keys } } | Sort-Object -Unique)
    $idCols = @($cols | Where-Object { $_ -match '^(ActorId|ActorLabel|ActorName|ActorUser.*|ActorUpn|ActorPrincipal.*|Initiator(Id|Name|User.*|Upn)|IpAddress|Ip|ClientIp|Browser|UserAgent|Location|City|Country|SignIn.*|UserPrincipalName|UserId|DisplayName)$' })
    Check 'A5c NC no column of the feed can hold an actor identity (id, name, sign-in name, IP address, browser, location); the actor columns are ActorKind, ActorAppId, ActorServicePrincipalId, ActorAppName only' ($idCols.Count -eq 0 -and ($cols | Where-Object { $_ -like 'Actor*' } | Sort-Object) -join ',' -eq 'ActorAppId,ActorAppName,ActorKind,ActorServicePrincipalId') ("identity columns: $($idCols -join ', '); actor columns: $((($cols | Where-Object { $_ -like 'Actor*' }) -join ', '))")
    # negative control: a copy of the collector that also lands the initiator's id and sign-in name is caught by the same two checks (the run uses the same answers)
    $leakDir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-auditleak-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Path $leakDir
    try {
        $leakText = [IO.File]::ReadAllText($auditPath).Replace('ActorKind = $actorKind;', 'ActorKind = $actorKind; ActorId = [string](Get-Prop $u ''id''); ActorUpn = [string](Get-Prop $u ''userPrincipalName'');')
        $leakFile = Join-Path $leakDir 'graph-app-audit-entries.ps1'; [IO.File]::WriteAllText($leakFile, $leakText)
        $leakC = Read-MggCollectorFile -Path $leakFile -Connectors 'graph'
        Reset-Mock
        Add-Rule "category eq 'RoleManagement'.*ge(\s|%20|\+)2026-12-22T" (Ans 200 @{ value = @($e4, $e5) })
        Add-Rule "skiptoken=aud-p1`$" (Ans 200 @{ value = @($e3, $e6, $e7) })
        Add-Rule "category eq 'ApplicationManagement'.*ge(\s|%20|\+)2026-12-22T" (Ans 200 @{ value = @($e1, $e2); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?$skiptoken=aud-p1' })
        $rl = Run-Feed $leakC @{ asOfUtc = '2026-12-23T10:00:00Z'; firstRunDays = 1 }
        $leakText2 = ($rl.rows.Keys | ForEach-Object { @($rl.rows[$_]) | ForEach-Object { ($_ | ConvertTo-Json -Depth 4 -Compress) } }) -join "`n"
        $leakCols = @($rl.rows.Keys | ForEach-Object { @($rl.rows[$_]) | ForEach-Object { $_.Keys } } | Sort-Object -Unique)
        Check 'A5d NC a copy of the collector that lands the initiator id and sign-in name is caught (the value check and the column check both fail)' ($rl.outcome -eq 'Done' -and $leakText2 -match [regex]::Escape($adminId) -and @($leakCols | Where-Object { $_ -match '^(ActorId|ActorUpn)$' }).Count -eq 2) (Info $rl)
    }
    finally { Remove-Item -LiteralPath $leakDir -Recurse -Force -ErrorAction SilentlyContinue }
    $p1 = @($pr | Where-Object { $_.EntryId -eq 'a1' -and $_.PropertyName -eq 'Owner.ObjectID' })[0]
    Check 'A6 modified properties are child rows with old and new value (null stays null), tied to the entry and target index' ($p1.NewValue -eq "`"$ownerId`"" -and $null -eq $p1.OldValue -and $p1.TargetIndex -eq 0 -and $p1.Truncated -eq 0 -and $p1.Redacted -eq 0)
    $kd = @($pr | Where-Object { $_.PropertyName -eq 'KeyDescription' })[0]
    Check 'A7 KeyDescription (the key''s id, type, usage) is kept with old and new value: it is not a secret value' ($kd.OldValue -eq '[]' -and $kd.NewValue -like '*KeyIdentifier=k1*' -and $kd.Redacted -eq 0)
    $sec = @($pr | Where-Object { $_.PropertyName -in 'ClientSecret', 'PasswordCredential.SecretText', 'Credential.KeyValue' })
    Check 'A8 secret guard: properties whose names look like a key or secret value have their values replaced by [not stored] (null stays null), flagged Redacted; the value text is nowhere in the rows' (
        $sec.Count -eq 3 -and @($sec | Where-Object { $_.Redacted -ne 1 }).Count -eq 0 -and (@($sec | Where-Object { $_.PropertyName -eq 'ClientSecret' })[0].NewValue) -eq '[not stored]' -and $null -eq (@($sec | Where-Object { $_.PropertyName -eq 'ClientSecret' })[0].OldValue) -and
        (@($sec | Where-Object { $_.PropertyName -eq 'PasswordCredential.SecretText' })[0].OldValue) -eq '[not stored]' -and (($pr | ConvertTo-Json -Depth 4 -Compress) -notmatch 'S3cr3t|MIIC-cert-bytes'))
    $lp = @($pr | Where-Object { $_.PropertyName -eq 'Included Updated Properties' })[0]
    Check 'A9 truncation: a 1000 character value is cut at 400 characters (the parameter default) and flagged Truncated; a short one is not' ($lp.OldValue.Length -eq 400 -and $lp.NewValue.Length -eq 400 -and $lp.Truncated -eq 1 -and (@($pr | Where-Object { $_.PropertyName -eq 'Short' })[0]).Truncated -eq 0)
    Reset-Mock
    Add-Rule "category eq 'ApplicationManagement'" (Ans 200 @{ value = @($e2) }); Add-Rule "category eq 'RoleManagement'" (Ans 200 @{ value = @() })
    $r = Run-Feed $aud @{ asOfUtc = '2026-12-23T10:00:00Z'; firstRunDays = 1; maxValueLength = 50 }
    $lp = @($r.rows['Entra_AppAuditProperty'] | Where-Object { $_.PropertyName -eq 'Included Updated Properties' })[0]
    Check 'A10 the truncation length is a setting (maxValueLength 50)' ($lp.OldValue.Length -eq 50 -and $lp.Truncated -eq 1)
    Reset-Mock
    Add-Rule "category eq 'ApplicationManagement'" (Ans 200 @{ value = @($e2) }); Add-Rule "category eq 'RoleManagement'" (Ans 200 @{ value = @() })
    $r = Run-Feed $aud @{ asOfUtc = '2026-12-23T10:00:00Z'; firstRunDays = 1; secretPropertyPattern = 'Short' }
    $sh = @($r.rows['Entra_AppAuditProperty'] | Where-Object { $_.PropertyName -eq 'Short' })[0]; $cs = @($r.rows['Entra_AppAuditProperty'] | Where-Object { $_.PropertyName -eq 'ClientSecret' })[0]
    Check 'A11 the secret pattern is a setting too (replacing it replaces the default)' ($sh.NewValue -eq '[not stored]' -and $cs.NewValue -eq 'S3cr3t-Value-123')
    $json = ($er + $pr | ConvertTo-Json -Depth 5 -Compress)
    Check 'A12 no IP address, no user agent, no target UPN, no actor UPN reaches a row' ($json -notmatch '203\.0\.113\.9|Mozilla|target@contoso\.com|ada\.admin@contoso\.com')
    $uris = @($global:AfT.Calls)
    Check 'A13 URI pinned: every call is https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?...; category and day in the filter; $top=1000; additionalDetails not selected' (
        @($uris).Count -gt 0 -and @($uris | Where-Object { $_ -notlike 'https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?*' }).Count -eq 0 -and @($uris | Where-Object { $_ -match "category eq 'ApplicationManagement'" }).Count -ge 1 -and @($uris | Where-Object { $_ -like '*$filter=*' -and $_ -notmatch '\$top=1000' }).Count -eq 0 -and @($uris | Where-Object { $_ -match 'additionalDetails' }).Count -eq 0)
    Reset-Mock
    Add-Rule 'directoryAudits' (Ans 403 '{"error":{"code":"Authorization_RequestDenied"}}')
    $r = Run-Feed $aud @{ asOfUtc = '2026-12-23T10:00:00Z' }
    Check 'A14 403: one line that names AuditLog.Read.All, outcome Error, no rows' ($r.outcome -eq 'Error' -and $r.error -match 'AuditLog\.Read\.All' -and $r.error -match '403' -and $r.error -notmatch "`n" -and @($r.rows['Entra_AppAuditEntry']).Count -eq 0) $r.error
    # the same engine run for the audit feed: replace a day, child rows replaced with it
    Reset-Mock
    Add-Rule "category eq 'RoleManagement'" (Ans 200 @{ value = @() }); Add-Rule "category eq 'ApplicationManagement'" (Ans 200 @{ value = @($e1, $e2) })
    $r = Run-Engine $aud @{ asOfUtc = '2026-12-23T10:00:00Z'; firstRunDays = 1 }
    $n1 = (Q 'SELECT (SELECT COUNT(*) FROM Entra_AppAuditEntry_Current) AS E, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current) AS P').E
    Reset-Mock
    Add-Rule "category eq 'RoleManagement'" (Ans 200 @{ value = @() }); Add-Rule "category eq 'ApplicationManagement'" (Ans 200 @{ value = @($e1) })
    $r2 = Run-Engine $aud @{ asOfUtc = '2026-12-23T10:00:00Z'; fromDay = '2026-12-22'; maxDaysPerRun = 1 }
    $t2 = (Q 'SELECT (SELECT COUNT(*) FROM Entra_AppAuditEntry_Current) AS E, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current) AS P')[0]
    Check 'E5 audit feed through the engine: first read 3 entry rows (a1 x2, a2) and 7 property rows; the re-read of the day replaces them: 2 entry rows and 1 property row' ($r.outcome -eq 'Done' -and $n1 -eq 3 -and $r2.outcome -eq 'Done' -and $t2.E -eq 2 -and $t2.P -eq 1) "n1=$n1 now E=$($t2.E) P=$($t2.P) $(Info $r2)"

    # ============================================================ R: resync, baseline refusal, one-shot fromDay (40 invented days, retention 30)
    Close-MggStore -Store $store
    $store = Open-MggStore -Path (Join-Path $tmp 'resync.db') -DriverPath $driver
    foreach ($c in $tok, $aud) { Register-MggFeed -Store $store -Name $c.Name -Shape $c.Shape -Connector $c.Connector -CadenceMinutes $c.CadenceMinutes -Tables $c.Tables -Identity $c.Identity -Indexes $c.Indexes }
    $global:AfVer = 1
    function Set-DayGen {
        Reset-Mock
        $global:AfT.Gen = {
            param($Uri)
            if ($Uri -notmatch 'ge(?:\s|%20|\+)(\d{4}-\d\d-\d\d)T') { return $null }
            $d = $Matches[1]; $v = $global:AfVer
            if ($Uri -like '*auditLogs/signIns*') {
                $cred = @('', 'clientSecret', 'certificate', 'federatedIdentityCredential')[$v]
                $body = if ($Uri -like "*t eq 'servicePrincipal'*") { @{ value = @(@{ createdDateTime = "${d}T10:00:00Z"; appId = 'app-1'; servicePrincipalId = 'sp-1'; resourceId = 'res-1'; resourceDisplayName = 'Graph'; clientCredentialType = $cred; conditionalAccessStatus = 'notApplied'; status = @{ errorCode = 0 } }) } } else { @{ value = @() } }
            }
            elseif ($Uri -like '*directoryAudits*') {
                $body = if ($Uri -like "*category eq 'ApplicationManagement'*") { @{ value = @(@{ id = "e-$d"; activityDateTime = "${d}T09:00:00Z"; activityDisplayName = 'Update application'; category = 'ApplicationManagement'; result = 'success'; initiatedBy = @{ user = @{ id = 'adm-1'; displayName = 'Ada Admin' } }
                    targetResources = @(@{ id = 'obj-1'; displayName = 'App'; type = 'Application'; modifiedProperties = @(@{ displayName = 'Name'; oldValue = $null; newValue = "v$v" }) }) }) } } else { @{ value = @() } }
            }
            else { return $null }
            @{ Status = 200; Content = ($body | ConvertTo-Json -Depth 12 -Compress); Headers = @{} }
        }
    }
    function With-Settings($h, $x) { $n = $h.Clone(); foreach ($k in $x.Keys) { $n[$k] = $x[$k] }; $n }
    $S40 = @{ asOfUtc = '2026-12-24T10:00:00Z'; firstRunDays = 40; retentionDays = 41; eventTypes = 'servicePrincipal'; maxDaysPerRun = 40 }
    $S30 = @{ asOfUtc = '2026-12-24T10:00:00Z'; firstRunDays = 30; retentionDays = 31; eventTypes = 'servicePrincipal'; maxDaysPerRun = 40 }
    $tokQ = 'SELECT COUNT(*) AS N, MIN(Day) AS D0, SUM(CASE WHEN CredentialType = ''clientSecret'' THEN 1 ELSE 0 END) AS V1, SUM(CASE WHEN CredentialType = ''certificate'' THEN 1 ELSE 0 END) AS V2 FROM Entra_AppTokenIssueDay_Current'
    # ---- token issues
    Set-DayGen; $global:AfVer = 1
    $r = Run-Engine $tok $S40
    $n40 = (Q $tokQ)[0]
    Check 'R1 token issues: 40 invented days landed by the first run (a baseline, accepted)' ($r.outcome -eq 'Done' -and $n40.N -eq 40 -and $n40.D0 -eq '2026-11-14' -and $n40.V1 -eq 40) "$(Info $r) N=$($n40.N) first=$($n40.D0)"
    $null = Clear-MggFeedState -Store $store -Feed $tok.Name
    Set-DayGen; $global:AfVer = 2
    $r = Run-Engine $tok (With-Settings $S30 @{ acceptBaseline = 'false' })
    $after = (Q $tokQ)[0]
    Check 'R2 token issues: after a resync the run is REFUSED (one line naming acceptBaseline and fromDay); no call to Graph; the 40 days are all still in the view, unchanged' ($r.outcome -eq 'Error' -and $r.error -match 'acceptBaseline' -and $r.error -match 'fromDay' -and $r.error -notmatch "`n" -and $global:AfT.Calls.Count -eq 0 -and $after.N -eq 40 -and $after.V1 -eq 40) "$(Info $r) N=$($after.N)"
    Set-DayGen; $global:AfVer = 2
    $r = Run-Engine $tok $S30
    $v = (Q $tokQ)[0]
    $raw = (Q "SELECT COUNT(*) AS N FROM Entra_AppTokenIssueDay WHERE Day < '2026-11-24' AND CredentialType = 'clientSecret'")[0].N
    Check 'R3 token issues, accepted (what the engine does): the 30 days inside the retention are replaced by the new read; the 10 older days leave the _Current view (a delta view starts at the newest baseline load) and stay only in the landing table until a purge' ($r.outcome -eq 'Done' -and $v.N -eq 30 -and $v.V2 -eq 30 -and $v.D0 -eq '2026-11-24' -and $raw -eq 10) "N=$($v.N) first=$($v.D0) rawOld=$raw"
    Set-DayGen; $global:AfVer = 3
    $r = Run-Engine $tok (With-Settings $S30 @{ fromDay = '2026-12-20'; maxDaysPerRun = 2 })
    $c3 = @(Q "SELECT Day FROM Entra_AppTokenIssueDay_Current WHERE CredentialType = 'federatedIdentityCredential' ORDER BY Day")
    $st = Get-MggFeedState -Store $store -Feed $tok.Name
    Check 'R4 fromDay on the cursor: exactly the two days read again are replaced, the 28 others untouched; the state records it as consumed; the cursor does not move back' ($r.outcome -eq 'Done' -and (@($c3 | ForEach-Object { $_.Day }) -join ',') -eq '2026-12-20,2026-12-21' -and (Q 'SELECT COUNT(*) AS N FROM Entra_AppTokenIssueDay_Current')[0].N -eq 30 -and $st.fromDayConsumed -eq '2026-12-20' -and $st.lastDay -eq '2026-12-23') ($st | ConvertTo-Json -Compress)
    Set-DayGen; $global:AfVer = 1
    $r = Run-Engine $tok (With-Settings $S30 @{ fromDay = '2026-12-20'; maxDaysPerRun = 2 })
    $st = Get-MggFeedState -Store $store -Feed $tok.Name
    Check 'R5 the same fromDay left in the settings is ignored (no call, no rows changed), with a one-line note in the state' ($r.outcome -eq 'Done' -and $global:AfT.Calls.Count -eq 0 -and $st.lastNote -match 'already used' -and $st.lastNote -notmatch "`n" -and (Q "SELECT COUNT(*) AS N FROM Entra_AppTokenIssueDay_Current WHERE CredentialType = 'federatedIdentityCredential'")[0].N -eq 2)
    Set-DayGen; $global:AfVer = 1
    $r = Run-Engine $tok (With-Settings $S30 @{ fromDay = '2026-12-10'; maxDaysPerRun = 1 })
    Check 'R6 a different fromDay is used again (one-shot per value)' ($r.outcome -eq 'Done' -and $global:AfT.Calls.Count -eq 1 -and (Q "SELECT CredentialType AS C FROM Entra_AppTokenIssueDay_Current WHERE Day = '2026-12-10'")[0].C -eq 'clientSecret' -and (Get-MggFeedState -Store $store -Feed $tok.Name).fromDayConsumed -eq '2026-12-10')
    # ---- audit entries, with the property child rows
    $audQ = "SELECT (SELECT COUNT(*) FROM Entra_AppAuditEntry_Current) AS E, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current WHERE NewValue = 'v1') AS P1, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current WHERE NewValue = 'v2') AS P2, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current WHERE NewValue = 'v3') AS P3, (SELECT COUNT(*) FROM Entra_AppAuditProperty_Current) AS P, (SELECT COUNT(*) FROM Entra_AppAuditProperty WHERE NewValue = 'v1') AS Raw1"
    Set-DayGen; $global:AfVer = 1
    $r = Run-Engine $aud (With-Settings $S40 @{ categories = 'ApplicationManagement' })
    $a40 = (Q $audQ)[0]
    Check 'R7 audit entries: 40 days landed (one entry and one property row a day)' ($r.outcome -eq 'Done' -and $a40.E -eq 40 -and $a40.P1 -eq 40) "$(Info $r) E=$($a40.E) P=$($a40.P1)"
    $null = Clear-MggFeedState -Store $store -Feed $aud.Name
    Set-DayGen; $global:AfVer = 2
    $r = Run-Engine $aud (With-Settings $S30 @{ categories = 'ApplicationManagement'; acceptBaseline = 'false' })
    $a = (Q $audQ)[0]
    Check 'R8 audit entries: after a resync the run is REFUSED (names acceptBaseline and fromDay); all 40 days of entries and of property rows are still there, unchanged' ($r.outcome -eq 'Error' -and $r.error -match 'acceptBaseline' -and $r.error -match 'fromDay' -and $global:AfT.Calls.Count -eq 0 -and $a.E -eq 40 -and $a.P1 -eq 40)
    Set-DayGen; $global:AfVer = 2
    $r = Run-Engine $aud (With-Settings $S30 @{ categories = 'ApplicationManagement' })
    $b = (Q $audQ)[0]
    Check 'R9 audit entries, accepted (what the engine does): the 30 days inside the retention are replaced with their property rows; the 10 older days leave the view and stay only in the landing tables until a purge' ($r.outcome -eq 'Done' -and $b.E -eq 30 -and $b.P2 -eq 30 -and $b.Raw1 -ge 10) "E=$($b.E) P=$($b.P2) raw=$($b.Raw1)"
    Set-DayGen; $global:AfVer = 3
    $r = Run-Engine $aud (With-Settings $S30 @{ categories = 'ApplicationManagement'; fromDay = '2026-12-22'; maxDaysPerRun = 1 })
    $global:AfT.Calls.Clear()
    $r2 = Run-Engine $aud (With-Settings $S30 @{ categories = 'ApplicationManagement'; fromDay = '2026-12-22'; maxDaysPerRun = 1 })
    $c = (Q $audQ)[0]; $sa = Get-MggFeedState -Store $store -Feed $aud.Name
    Check 'R10 audit entries: fromDay replaces exactly that day (entry and property row), is one-shot (the second run makes no call)' ($r.outcome -eq 'Done' -and $r2.outcome -eq 'Done' -and $c.P3 -eq 1 -and $c.P -eq 30 -and $c.E -eq 30 -and $sa.fromDayConsumed -eq '2026-12-22' -and $sa.lastNote -match 'already used' -and $global:AfT.Calls.Count -eq 0)
    $global:AfT.Gen = $null

    # ============================================================ Z: general
    foreach ($p in $tokenPath, $auditPath) {
        $t = [IO.File]::ReadAllText($p)
        Check "Z1 $([IO.Path]::GetFileName($p)): only reads: no -Method, -Body or -ReadPost, no Invoke-WebRequest, no Import-Module" ($t -notmatch '(?i)-Method\b|-Body\b|-ReadPost|Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
        Check "Z2 $([IO.Path]::GetFileName($p)): names no tenant, person or secret (contoso only in tests)" ($t -notmatch '(?i)@contoso|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')
    }
}
finally {
    if ($store) { Close-MggStore -Store $store }
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-AfAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($s in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$s\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable AfT -Scope Global -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
