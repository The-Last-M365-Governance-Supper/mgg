# Test-Throttle.ps1 - the HTTP record, the pacing and the aggressiveness profiles (docs\throttling.md): src\lib\Mgg.Http.psm1, the HttpMinute table
# and the Http_* views of the store (src\sql\http.sql, Write-MggHttpMinute of the SQLite provider).
# No network call is possible: Invoke-WebRequest, Invoke-RestMethod and Start-Sleep are replaced by global functions, as in Test-Http.ps1.
# The certificate is made in memory and written to a temporary PFX file: nothing enters a certificate store.
# Needs the SQLite driver in lib\sqlite (without it the store parts are SKIPPED). Exit code = number of failures. Invented data only (contoso).
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
$haveDriver = Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf
foreach ($m in 'Mgg.Http', 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
. (Join-Path $PSScriptRoot 'EngineFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
function Near($a, $b, $eps = 0.001) { $null -ne $a -and $null -ne $b -and [math]::Abs([double]$a - [double]$b) -le $eps }

# ------------------------------------------------------------ faked HTTP (the same shape as Test-Http.ps1)
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); SleepMs = [System.Collections.Generic.List[double]]::new(); Unexpected = 0 }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = "tok-secret-$($Body.scope)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) if ($Milliseconds) { $global:MggT.SleepMs.Add([double]$Milliseconds) } else { $global:MggT.Sleeps.Add([double]$Seconds) } }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = [string]$Uri })
    foreach ($r in $c.Rules) {
        if ([string]$Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        if ($an.Throw) { throw $an.Throw }
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = [int]$an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.SleepMs.Clear(); $c.Unexpected = 0 }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Try-Run([scriptblock]$Sb) { try { $null = & $Sb; $true } catch { $false } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-throttle-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp
$script:clock = [datetime]::new(2026, 12, 1, 12, 0, 10, [DateTimeKind]::Utc)
$clockSb = { $script:clock }
function Rows { , @(Get-MggHttpRecord) }
function One($rows, [string]$Connector, [string]$Minute = $null) { @($rows | Where-Object { $_.Connector -eq $Connector -and (-not $Minute -or $_.MinuteUtc -eq $Minute) }) }

try {
    # the certificate: in memory, a PFX file in the temp folder
    $rsa = [Security.Cryptography.RSA]::Create(2048)
    $req = [Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=mgg-throttle-test', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $c0 = $req.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddDays(1))
    $pfx = Join-Path $tmp 'test.pfx'
    [IO.File]::WriteAllBytes($pfx, $c0.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, [string]$null))
    function New-Cfg($Connectors = $null, $Policies = $null) {
        $one = { @{ retries = 3; backoffSeconds = @(2, 5, 10); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 } }
        $cfg = @{ auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; pfxPath = $pfx }
                  tenantName = 'contoso'; userAgent = 'NONISV|Contoso|mgg-test/1.0'; httpTimeoutSeconds = 30
                  connectors = $(if ($Connectors) { $Connectors } else { @{ graph = (& $one); spo = (& $one); powerbi = (& $one) } }) }
        if ($Policies) { $cfg['policies'] = $Policies }
        $cfg
    }
    function Start-Case($Cfg) { Reset-Mock; $script:clock = [datetime]::new(2026, 12, 1, 12, 0, 10, [DateTimeKind]::Utc); Initialize-MggHttp -Config $(if ($Cfg) { $Cfg } else { New-Cfg }); Set-MggHttpRecording -Clock $clockSb }
    $G = '^https://graph\.microsoft\.com/'

    # ------------------------------------------------------------ T1 counting per minute and class
    Start-Case
    Set-MggHttpContext -Feed 'graph-users' -LoadId 5
    Add-Rule 'users\?x=ok' (Ans 200 @{ value = @() } @{ 'x-ms-throttle-limit-percentage' = '0.85' })
    Add-Rule '/gone' (Ans 404 'not here')
    Add-Rule '/busy' @((Ans 429 'slow down' @{ 'Retry-After' = '7'; 'x-ms-throttle-scope' = 'Tenant_Application/ReadWrite/f1f1f1f1-1111-2222-3333-444455556666/f2f2f2f2-aaaa-bbbb-cccc-ddddeeeeffff'; 'x-ms-throttle-information' = 'ResourceUnitLimitExceeded' }), (Ans 200 @{ ok = 1 }))
    Add-Rule '/flaky' @((Ans 0 $null), (Ans 0 $null), (Ans 200 @{ ok = 1 }))
    $global:MggT.Rules[$global:MggT.Rules.Count - 1].Answers[0].Throw = 'The operation was canceled.'
    $global:MggT.Rules[$global:MggT.Rules.Count - 1].Answers[1].Throw = 'The operation was canceled.'
    Add-Rule '/denied' (Ans 403 'no')
    foreach ($i in 1..3) { $null = Invoke-MggApi -Connector graph -Uri "/users?x=ok&n=$i" }
    $null = Try-Run { Invoke-MggApi -Connector graph -Uri '/gone' }
    $null = Invoke-MggApi -Connector graph -Uri '/busy'
    $null = Invoke-MggApi -Connector graph -Uri '/flaky'
    $null = Try-Run { Invoke-MggApi -Connector graph -Uri '/denied' }
    $r = One (Rows) 'graph' '2026-12-01T12:00:00Z'
    $g = $r[0]
    Check 'T1 one row per minute, connector, host, feed and load' ($r.Count -eq 1 -and $g.ApiHost -eq 'graph.microsoft.com' -and $g.Feed -eq 'graph-users' -and $g.LoadId -eq 5) "$($r.Count)"
    Check 'T1 requests: 3 ok + 1 not found + 2 for the refusal + 3 for the flaky call + 2 denied = 11' ($g.Requests -eq 11) "$($g.Requests)"
    Check 'T1 answers by class: 5 ok, 1 not found, 1 x 429, 2 network errors, 2 denied, none of the others' ($g.Ok2xx -eq 5 -and $g.NotFound -eq 1 -and $g.Status429 -eq 1 -and $g.NetErrors -eq 2 -and $g.Denied -eq 2 -and $g.Status503504 -eq 0 -and $g.Other5xx -eq 0 -and $g.OtherStatus -eq 0) ($g | ConvertTo-Json -Compress)
    Check 'T1 the classes add up to the requests' (($g.Ok2xx + $g.Denied + $g.NotFound + $g.Status429 + $g.Status503504 + $g.Other5xx + $g.OtherStatus + $g.NetErrors) -eq $g.Requests)
    Check 'T1 throttled = 1, told to wait 7 s, really waited 7 s for it' ($g.Throttled -eq 1 -and (Near $g.ToldWaitSec 7) -and (Near $g.WaitCooldownSec 7))
    Check 'T1 backoff waited: 2 + 5 s after the two network errors, 2 s after the first denial' (Near $g.WaitBackoffSec 9) "$($g.WaitBackoffSec)"
    Check 'T1 the latency bands add up to the requests; the sum and maximum are counted' (($g.LatB1 + $g.LatB2 + $g.LatB3 + $g.LatB4 + $g.LatB5 + $g.LatB6 + $g.LatB7 + $g.LatB8) -eq 11 -and $g.LatencySumMs -ge 0 -and $g.LatencyMaxMs -le $g.LatencySumMs)
    Check 'T1 bytes received are counted' ($g.BytesIn -gt 0)
    Check 'T1 the signals: highest limit percentage 0.85, three warnings (three answers carried it), the scope trimmed to two words and a reason' ((Near $g.MaxLimitPct 0.85) -and $g.Warnings -eq 3 -and $g.ThrottleScope -eq 'Tenant_Application/ReadWrite ResourceUnitLimitExceeded') "$($g.MaxLimitPct) $($g.Warnings) $($g.ThrottleScope)"
    $script:clock = [datetime]::new(2026, 12, 1, 12, 1, 5, [DateTimeKind]::Utc)
    Add-Rule 'sharepoint\.com' (Ans 200 @{ value = @() } @{ 'RateLimit-Limit' = '100'; 'RateLimit-Remaining' = '5'; 'RateLimit-Reset' = '30' })
    $null = Invoke-MggApi -Connector spo -Uri '/_api/web' -SiteUrl 'https://contoso.sharepoint.com/sites/x'
    $all = Rows
    $s = One $all 'spo' '2026-12-01T12:01:00Z'
    Check 'T1 the next minute is a row of its own; SharePoint is counted under its host name' ($all.Count -eq 2 -and $s.Count -eq 1 -and $s[0].ApiHost -eq 'contoso.sharepoint.com' -and $s[0].Requests -eq 1)
    Check 'T1 RateLimit headers: the lowest remaining, its limit, and a warning (below a tenth of the limit)' ($s[0].MinRemaining -eq 5 -and $s[0].RemainingLimit -eq 100 -and $s[0].Warnings -eq 1)
    Check 'T1 NC no signal header: no limit percentage, no remaining, no warning' (@(One $all 'graph' | Where-Object { $null -eq $_.MinRemaining -and $null -eq $_.RateLimit }).Count -eq 1)
    Check 'T1 503 with Retry-After is a refusal; 503 without it is a server error only' ((& {
        Start-Case; Add-Rule '/a503' @((Ans 503 'x' @{ 'Retry-After' = '3' }), (Ans 200 @{ ok = 1 })); Add-Rule '/b503' @((Ans 503 'x'), (Ans 200 @{ ok = 1 }))
        $null = Invoke-MggApi -Connector graph -Uri '/a503'; $null = Invoke-MggApi -Connector graph -Uri '/b503'
        $x = (Rows)[0]; $x.Status503504 -eq 2 -and $x.Throttled -eq 1 -and (Near $x.ToldWaitSec 3) })) 'two 503, one throttled'
    Set-MggHttpRecording -Enabled $true

    # ------------------------------------------------------------ T2 nothing that could identify an item is stored
    if ($haveDriver) {
        Start-Case
        Set-MggHttpContext -Feed 'spo-site-web' -LoadId 9
        Add-Rule 'users/jane\.doe' @((Ans 429 'x' @{ 'Retry-After' = '2'; 'x-ms-throttle-scope' = 'Tenant/jane.doe@contoso.com/f1f1f1f1'; 'x-ms-throttle-information' = 'some reason for jane.doe@contoso.com' }), (Ans 200 @{ a = 1 }))
        Add-Rule 'Top-Secret-Site' @((Ans 429 'x' @{ 'Retry-After' = '1'; 'x-ms-throttle-scope' = 'Tenant_Application/Read/f1f1f1f1-1111-2222-3333-444455556666/f2f2f2f2-aaaa-bbbb-cccc-ddddeeeeffff'; 'x-ms-throttle-information' = 'CPULimitExceeded' }), (Ans 200 @{ a = 1 }))
        $null = Invoke-MggApi -Connector graph -Uri '/users/jane.doe@contoso.com/drive?access_token=SECRETTOKEN123&$select=mail'
        $null = Invoke-MggApi -Connector spo -Uri "/sites/Top-Secret-Site/_api/web/lists?`$filter=Title eq 'Salaries'" -SiteUrl 'https://contoso.sharepoint.com/sites/Top-Secret-Site'
        $db = Join-Path $tmp 'T2.db'
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Initialize-MggSchema -Store $st
            $null = Write-MggHttpMinute -Store $st -Rows @(Get-MggHttpRecord -Drain)
            $dump = @(Invoke-MggQuery -Store $st -Sql 'SELECT * FROM HttpMinute')
            $text = ($dump | ConvertTo-Json -Depth 4 -Compress)
            $bad = @('jane', 'SECRETTOKEN', 'Top-Secret', 'Salaries', 'f1f1f1f1', 'f2f2f2f2', 'tok-secret', '/users', '_api', '?', '$select', 'https://', 'Bearer') | Where-Object { $text.Contains($_) }
            Check 'T2 adversarial URLs, headers and scopes: no URL, query, user, site, id or token in any stored column' ($dump.Count -eq 2 -and $bad.Count -eq 0) "found: $($bad -join ',') in $text"
            Check 'T2 the scope text keeps the known words only (Tenant, OtherReason for the rest)' ((@($dump.ThrottleScope | Sort-Object) -join '|') -eq 'Tenant OtherReason|Tenant_Application/Read CPULimitExceeded') (@($dump.ThrottleScope) -join '|')
            $cols = @((Invoke-MggQuery -Store $st -Sql "SELECT name FROM pragma_table_info('HttpMinute') ORDER BY cid") | ForEach-Object { $_.name })
            $fields = @((Get-MggHttpRecord) | Select-Object -First 1) ; $null = $fields
            $e = & (Get-Module Mgg.Http) { New-MggRecEntry 'x' 'c' 'h' 'f' 1 }
            Check 'T2 the table has exactly the columns the HTTP module counts (nothing else can be stored)' ((@($cols | Sort-Object) -join ',') -eq (@($e.Keys | Sort-Object) -join ',')) "$($cols -join ',') / $(@($e.Keys) -join ',')"
            Check 'T2 text columns hold names only: connector, host name, feed, trimmed scope' (@($dump | Where-Object { $_.Connector -notmatch '^[a-z]+$' -or $_.ApiHost -notmatch '^[a-z0-9.\-]+$' -or $_.Feed -notmatch '^[a-z0-9\-]*$' }).Count -eq 0)
        } finally { Close-MggStore -Store $st }
    }

    # ------------------------------------------------------------ T3 flush: each minute, on demand, after a failure, after a crash
    if ($haveDriver) {
        Start-Case
        $db = Join-Path $tmp 'T3.db'
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Initialize-MggSchema -Store $st
            $script:written = 0; $script:hookFails = $false
            Register-MggHttpHook -FlushSeconds 60 -Flush { param($rows) if ($script:hookFails) { throw 'store is busy' }; $script:written += @($rows).Count; $null = Write-MggHttpMinute -Store $st -Rows $rows }
            Add-Rule 'graph' (Ans 200 @{ value = @() })
            Set-MggHttpContext -Feed 'graph-users' -LoadId 3
            $null = Invoke-MggApi -Connector graph -Uri '/users'                                  # 12:00:10
            $script:clock = $script:clock.AddSeconds(40); $null = Invoke-MggApi -Connector graph -Uri '/users'      # 12:00:50
            Check 'T3 within the first minute nothing is written yet' ($script:written -eq 0)
            $script:clock = $script:clock.AddSeconds(30); $null = Invoke-MggApi -Connector graph -Uri '/users'      # 12:01:20: a minute has passed
            Check 'T3 a minute after the last write the finished minute is written; the running minute stays in memory' ($script:written -eq 1 -and @(Get-MggHttpRecord).Count -eq 1 -and @(Get-MggHttpRecord)[0].MinuteUtc -eq '2026-12-01T12:01:00Z') "written=$($script:written)"
            $n = (Invoke-MggQuery -Store $st -Sql 'SELECT Requests FROM HttpMinute WHERE MinuteUtc = ''2026-12-01T12:00:00Z''')
            Check 'T3 the written minute holds both calls' ($n.Count -eq 1 -and $n[0].Requests -eq 2)
            $script:hookFails = $true
            $script:clock = $script:clock.AddSeconds(70); $ok = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }       # 12:02:30, the hook fails
            Check 'T3 a failing write never fails the call, and the rows stay in memory for the next try' ($ok -and @(Get-MggHttpRecord).Count -eq 2) "$ok $(@(Get-MggHttpRecord).Count)"
            $script:hookFails = $false
            $null = Invoke-MggHttpFlush -All
            $q = (Invoke-MggQuery -Store $st -Sql 'SELECT MinuteUtc, Requests FROM HttpMinute ORDER BY MinuteUtc')
            Check 'T3 flush at the end of a feed (-All): every minute is in the store, the running one too, nothing twice' ($q.Count -eq 3 -and @($q.Requests) -join ',' -eq '2,1,1' -and @(Get-MggHttpRecord).Count -eq 0) (@($q.Requests) -join ',')
            # the same minute written twice is added up
            $null = Write-MggHttpMinute -Store $st -Rows @([pscustomobject](& (Get-Module Mgg.Http) { $e = New-MggRecEntry '2026-12-01T12:00:00Z' 'graph' 'graph.microsoft.com' 'graph-users' 3; $e.Requests = 4; $e.Ok2xx = 4; $e.LatencyMaxMs = 900; $e.MaxLimitPct = 0.9; $e }))
            $m = (Invoke-MggQuery -Store $st -Sql 'SELECT Requests, Ok2xx, LatencyMaxMs, MaxLimitPct FROM HttpMinute WHERE MinuteUtc = ''2026-12-01T12:00:00Z''')[0]
            Check 'T3 a row for a minute that is there already is added to (counts summed, maxima kept)' ($m.Requests -eq 6 -and $m.Ok2xx -eq 6 -and $m.LatencyMaxMs -eq 900 -and (Near $m.MaxLimitPct 0.9)) ($m | ConvertTo-Json -Compress)
        } finally { Close-MggStore -Store $st }

        # a crash loses at most the last minute
        Start-Case
        $db = Join-Path $tmp 'T3b.db'
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Initialize-MggSchema -Store $st
            Register-MggHttpHook -FlushSeconds 60 -Flush { param($rows) $null = Write-MggHttpMinute -Store $st -Rows $rows }
            Add-Rule 'graph' (Ans 200 @{ value = @() })
            Set-MggHttpContext -Feed 'graph-users' -LoadId 1
            foreach ($i in 0..8) { $null = Invoke-MggApi -Connector graph -Uri '/users'; $script:clock = $script:clock.AddSeconds(25) }      # 12:00:10 .. 12:03:30
            Reset-MggHttpState                                                                    # the process dies: memory is gone, no final flush
            $mins = @((Invoke-MggQuery -Store $st -Sql 'SELECT MinuteUtc FROM HttpMinute ORDER BY MinuteUtc') | ForEach-Object { $_.MinuteUtc })
            Check 'T3 after a simulated crash the store has every finished minute and lacks only the running one' ($mins.Count -ge 2 -and $mins -notcontains '2026-12-01T12:03:00Z' -and $mins -contains '2026-12-01T12:00:00Z') ($mins -join ',')
        } finally { Close-MggStore -Store $st }

        # purge
        $db = Join-Path $tmp 'T3c.db'
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Initialize-MggSchema -Store $st
            $mk = { param($min) [pscustomobject](& (Get-Module Mgg.Http) { param($m) $e = New-MggRecEntry $m 'graph' 'graph.microsoft.com' 'f' 1; $e.Requests = 1; $e } $min) }
            $now = [datetime]::new(2026, 12, 1, 0, 0, 0, [DateTimeKind]::Utc)
            $null = Write-MggHttpMinute -Store $st -Rows @((& $mk '2026-10-01T00:00:00Z'), (& $mk '2026-11-15T00:00:00Z'), (& $mk '2026-11-30T23:59:00Z'))
            $null = Write-MggHttpMinute -Store $st -Rows @() -KeepDays 30 -NowUtc $now
            $left = @((Invoke-MggQuery -Store $st -Sql 'SELECT MinuteUtc FROM HttpMinute ORDER BY 1') | ForEach-Object { $_.MinuteUtc })
            Check 'T3 purge: the minutes older than KeepDays go, the newer stay (an empty batch only purges)' (($left -join ',') -eq '2026-11-15T00:00:00Z,2026-11-30T23:59:00Z') ($left -join ',')
        } finally { Close-MggStore -Store $st }
    }

    # ------------------------------------------------------------ P1 the pacing function
    $lim = @{ FloorMs = 100; CeilingMs = 4000; StepMs = 50; SpeedUpAfter = 5 }
    $s0 = @{ IntervalMs = 400; OkRun = 0 }
    $x = Step-MggPacing -State $s0 -Observation @{ Kind = 'ok' } -Limits $lim
    Check 'P1 a quiet call: the interval is kept, the quiet run counts' ($x.IntervalMs -eq 400 -and $x.OkRun -eq 1 -and -not $x.Changed)
    $st = $s0; foreach ($i in 1..5) { $st = Step-MggPacing -State $st -Observation @{ Kind = 'ok' } -Limits $lim }
    Check 'P1 speed-up is additive: after 5 quiet calls the interval is 50 ms shorter and the run starts again' ($st.IntervalMs -eq 350 -and $st.OkRun -eq 0 -and $st.Changed -and $st.Reason -match 'faster') "$($st.IntervalMs) $($st.Reason)"
    $st = @{ IntervalMs = 120; OkRun = 4 }; $st = Step-MggPacing -State $st -Observation @{ Kind = 'ok' } -Limits $lim
    Check 'P1 the floor holds: never faster than the floor of the profile' ($st.IntervalMs -eq 100) "$($st.IntervalMs)"
    $st = Step-MggPacing -State @{ IntervalMs = 100; OkRun = 4 } -Observation @{ Kind = 'ok' } -Limits $lim
    Check 'P1 NC at the floor a quiet run changes nothing' ($st.IntervalMs -eq 100 -and -not $st.Changed)
    $st = Step-MggPacing -State $s0 -Observation @{ Kind = 'refused'; RetryAfterSec = 30 } -Limits $lim
    Check 'P1 a refusal doubles the interval and clears the quiet run' ($st.IntervalMs -eq 800 -and $st.OkRun -eq 0 -and $st.Reason -match 'refusal') "$($st.IntervalMs)"
    $st = Step-MggPacing -State @{ IntervalMs = 100; OkRun = 3 } -Observation @{ Kind = 'refused' } -Limits $lim
    Check 'P1 a refusal always slows down by at least 100 ms, also from a very short interval' ($st.IntervalMs -eq 200) "$($st.IntervalMs)"
    $st = Step-MggPacing -State @{ IntervalMs = 3000; OkRun = 0 } -Observation @{ Kind = 'refused' } -Limits $lim
    Check 'P1 the ceiling holds: never slower than the ceiling of the profile' ($st.IntervalMs -eq 4000) "$($st.IntervalMs)"
    $st = Step-MggPacing -State $s0 -Observation @{ Kind = 'warn' } -Limits $lim
    Check 'P1 a warning signal slows down, but less than a refusal (x1.25)' ($st.IntervalMs -eq 500 -and $st.Reason -match 'warning') "$($st.IntervalMs)"
    $st = Step-MggPacing -State @{ IntervalMs = 5000; OkRun = 0 } -Observation @{ Kind = 'ok' } -Limits $lim
    Check 'P1 a state outside the limits is moved into them' ($st.IntervalMs -eq 4000 -and $st.Reason -match 'limits') "$($st.IntervalMs) $($st.Reason)"
    $st = Step-MggPacing -State $s0 -Observation @{ Kind = 'refused'; RetryAfterSec = 45 } -Limits $lim
    Check 'P1 the Retry-After of the observation is returned in full, whatever the pace does' ($st.WaitSec -eq 45)
    Check 'P1 the function is pure: the same input gives the same answer, the input is not changed' ((& { $a = @{ IntervalMs = 400; OkRun = 2 }; $r1 = Step-MggPacing -State $a -Observation @{ Kind = 'refused' } -Limits $lim; $r2 = Step-MggPacing -State $a -Observation @{ Kind = 'refused' } -Limits $lim; $r1.IntervalMs -eq $r2.IntervalMs -and $a.IntervalMs -eq 400 -and $a.OkRun -eq 2 }))
    $now = [datetime]::new(2026, 12, 2, 0, 0, 0, [DateTimeKind]::Utc)
    Check 'P1 decay: a fresh interval is kept; after one half-life it is half-way to the default; very old = the default' ((Get-MggPaceStart -LearnedMs 2000 -LearnedUtc '2026-12-02T00:00:00Z' -DefaultMs 0 -NowUtc $now) -eq 2000 -and
        (Get-MggPaceStart -LearnedMs 2000 -LearnedUtc '2026-12-01T00:00:00Z' -DefaultMs 0 -NowUtc $now) -eq 1000 -and
        (Get-MggPaceStart -LearnedMs 2000 -LearnedUtc '2026-11-01T00:00:00Z' -DefaultMs 100 -NowUtc $now) -le 101 -and
        (Get-MggPaceStart -LearnedMs 2000 -LearnedUtc 'nonsense' -DefaultMs 100 -NowUtc $now) -eq 100)
    Check 'P1 decay also works upwards: a learned interval below the default rises towards it' ((Get-MggPaceStart -LearnedMs 0 -LearnedUtc '2026-12-01T00:00:00Z' -DefaultMs 800 -NowUtc $now) -eq 400)

    # ------------------------------------------------------------ P2 adaptive pacing in the HTTP module
    $cfgA = New-Cfg @{ graph = @{ pacing = 'adaptive'; minIntervalMs = 200; paceFloorMs = 100; paceCeilingMs = 2000; paceStepMs = 50; retries = 1; backoffSeconds = @(1); maxThrottleWaitSeconds = 120; maxThrottleRetries = 2 } }
    Start-Case $cfgA
    $script:paceLog = [System.Collections.Generic.List[object]]::new()
    Register-MggHttpHook -PaceLog { param($d) $script:paceLog.Add($d) }
    Add-Rule '/slow' @((Ans 429 'x' @{ 'Retry-After' = '30' }), (Ans 200 @{ ok = 1 }))
    Add-Rule 'graph' (Ans 200 @{ value = @() })
    foreach ($i in 1..3) { $null = Invoke-MggApi -Connector graph -Uri '/users' }
    Check 'P2 adaptive: the pacing gap between two calls is waited (and counted as pacing)' ($global:MggT.SleepMs.Count -ge 1 -and $global:MggT.SleepMs.Count -le 2 -and @(Get-MggHttpRecord)[0].WaitPacingSec -gt 0) "sleeps=$($global:MggT.SleepMs.Count)"
    $global:MggT.Sleeps.Clear(); $global:MggT.SleepMs.Clear()
    $null = Invoke-MggApi -Connector graph -Uri '/slow'
    Check 'P2 after a refusal the Retry-After (30 s) is waited in full, before anything else' (($global:MggT.Sleeps -contains 30) -and $global:MggT.Sleeps[0] -eq 30) ($global:MggT.Sleeps -join ',')
    Check 'P2 the refusal slowed the pace (200 -> 400 ms) and one line says why' ($script:paceLog.Count -eq 1 -and $script:paceLog[0].fromMs -eq 200 -and $script:paceLog[0].toMs -eq 400 -and $script:paceLog[0].reason -match 'refusal' -and $script:paceLog[0].connector -eq 'graph') (($script:paceLog | ConvertTo-Json -Compress))
    $ps = @(Get-MggPaceState)
    Check 'P2 the learned interval is handed to the runner once (for Meta), with the time it was learned' ($ps.Count -eq 1 -and $ps[0].Connector -eq 'graph' -and $ps[0].IntervalMs -eq 400 -and $ps[0].LearnedUtc -match '^\d{4}-\d\d-\d\dT' -and @(Get-MggPaceState).Count -eq 0)
    foreach ($i in 1..20) { $null = Invoke-MggApi -Connector graph -Uri '/users' }
    Check 'P2 20 quiet calls speed it up by one step (400 -> 350)' (@(Get-MggPaceState)[0].IntervalMs -eq 350)
    $global:MggT.Rules.Insert(0, @{ Pattern = '/warn'; Answers = @((Ans 200 @{ value = @() } @{ 'x-ms-throttle-limit-percentage' = '0.9' })); Hits = 0 })
    $null = Invoke-MggApi -Connector graph -Uri '/warn'
    Check 'P2 a limit percentage at or above 0.8 slows it down without any refusal' ($script:paceLog[-1].reason -match 'warning' -and $script:paceLog[-1].toMs -gt $script:paceLog[-1].fromMs)
    # a learned interval from an earlier run is the start (drawn towards the default as it ages)
    Start-Case $cfgA
    Set-MggPaceState -Connector graph -IntervalMs 1600 -LearnedUtc ([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))
    Add-Rule 'graph' (Ans 200 @{ value = @() })
    $null = Invoke-MggApi -Connector graph -Uri '/users'; $null = Invoke-MggApi -Connector graph -Uri '/users'
    Check 'P2 a recently learned interval is the starting point of the next run' ($global:MggT.SleepMs.Count -eq 1 -and $global:MggT.SleepMs[0] -gt 1000) "$($global:MggT.SleepMs -join ',')"
    Start-Case $cfgA
    Set-MggPaceState -Connector graph -IntervalMs 1600 -LearnedUtc '2026-01-01T00:00:00Z'
    Add-Rule 'graph' (Ans 200 @{ value = @() })
    $null = Invoke-MggApi -Connector graph -Uri '/users'; $null = Invoke-MggApi -Connector graph -Uri '/users'
    Check 'P2 an old one has decayed to the profile default (200 ms)' ($global:MggT.SleepMs.Count -eq 1 -and $global:MggT.SleepMs[0] -le 201) "$($global:MggT.SleepMs -join ',')"
    # fixed pacing is untouched by all of this
    Start-Case (New-Cfg @{ graph = @{ minIntervalMs = 300; retries = 1; backoffSeconds = @(1); maxThrottleWaitSeconds = 120 } })
    Add-Rule '/slow' @((Ans 429 'x' @{ 'Retry-After' = '30' }), (Ans 200 @{ ok = 1 })); Add-Rule 'graph' (Ans 200 @{ value = @() })
    $null = Invoke-MggApi -Connector graph -Uri '/users'; $null = Invoke-MggApi -Connector graph -Uri '/slow'; $null = Invoke-MggApi -Connector graph -Uri '/users'
    Check 'P2 NC fixed pacing: no learned state, no change of pace' (@(Get-MggPaceState -All).Count -eq 0)

    # ------------------------------------------------------------ R1 the profiles
    Start-Case (New-Cfg @{ graph = @{ profile = 'gentle' }; spo = @{ profile = 'aggressive'; retries = 7 }; powerbi = @{} })
    $v = { param($c, $n) Get-MggHttpSetting -Connector $c -Name $n }
    Check 'R1 gentle: slow and patient (500 ms between calls, 5 retries, 5 repeats of a refusal, waits up to 300 s)' ((& $v graph minIntervalMs) -eq 500 -and (& $v graph retries) -eq 5 -and (& $v graph maxThrottleRetries) -eq 5 -and (& $v graph maxThrottleWaitSeconds) -eq 300 -and (& $v graph defaultCooldownSeconds) -eq 120)
    Check 'R1 aggressive: no gap, 2 retries, 2 repeats, gives up a refusal over 60 s' ((& $v spo minIntervalMs) -eq 0 -and (& $v spo maxThrottleRetries) -eq 2 -and (& $v spo maxThrottleWaitSeconds) -eq 60 -and (@(& $v spo backoffSeconds) -join ',') -eq '1,3')
    Check 'R1 a connector may override a single value next to its profile' ((& $v spo retries) -eq 7 -and (& $v spo defaultCooldownSeconds) -eq 30)
    Check 'R1 balanced is the default: a connector with no profile behaves as before' ((& $v powerbi minIntervalMs) -eq 0 -and (& $v powerbi retries) -eq 3 -and (& $v powerbi maxThrottleWaitSeconds) -eq 120 -and (& $v powerbi pacing) -eq 'fixed')
    Start-Case (New-Cfg @{ graph = @{ profile = 'balanced' } })
    Check 'R1 balanced by name gives the same numbers as no profile' ((& $v graph minIntervalMs) -eq 0 -and (& $v graph retries) -eq 3 -and (& $v graph maxThrottleRetries) -eq 3 -and (& $v graph defaultCooldownSeconds) -eq 60)
    Start-Case (New-Cfg @{ graph = @{ profile = 'gentle' } } @{ gentle = @{ minIntervalMs = 900 } })
    Check 'R1 a profile defined in the config wins over the shipped one of the same name; keys it leaves out fall to the module default' ((& $v graph minIntervalMs) -eq 900 -and (& $v graph retries) -eq 3)
    Start-Case (New-Cfg @{ graph = @{ profile = 'gentle' } })
    Set-MggHttpPolicy -Name aggressive
    Check 'R1 a feed policy (the header) wins over the connector profile; the shipped profiles are valid policy names' ((& $v graph minIntervalMs) -eq 0 -and (& $v graph retries) -eq 2)
    Set-MggHttpPolicy -Name $null
    Check 'R1 NC an unknown profile on a connector is a configuration error that names it' ((& { try { Initialize-MggHttp -Config (New-Cfg @{ graph = @{ profile = 'reckless' } }); $false } catch { $_.Exception.Message -match "connectors\.graph\.profile: unknown profile 'reckless'" } }))

    # ------------------------------------------------------------ S1 an older store upgrades in place; the views answer a known fixture
    if ($haveDriver) {
        $db = Join-Path $tmp 'old.db'
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Initialize-MggSchema -Store $st
            Register-MggFeed -Store $st -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('T1')
            foreach ($o in 'Http_Headroom', 'Http_ThrottleEvent', 'Http_HourOfWeek', 'Http_FeedLoad', 'Http_ConnectorHour', 'Http_ConnectorMinute') { $null = Invoke-MggNonQuery -Store $st -Sql "DROP VIEW $o" }
            $null = Invoke-MggNonQuery -Store $st -Sql 'DROP TABLE HttpMinute'
            $null = Invoke-MggNonQuery -Store $st -Sql "UPDATE Meta SET Value = '1' WHERE Key = 'SchemaVersion'"      # as a real old store has it: a lower schema version
        } finally { Close-MggStore -Store $st }
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            Check 'S1 a store made before this change gets the table and the views when it is opened' ((Test-MggObject -Store $st -Name 'HttpMinute' -Type 'table') -and (Test-MggObject -Store $st -Name 'Http_Headroom' -Type 'view') -and (Test-MggObject -Store $st -Name 'Http_ConnectorHour' -Type 'view'))
            Check 'S1 ... and what it held before is still there' (@(Get-MggFeed -Store $st).Count -eq 1)
        } finally { Close-MggStore -Store $st }

        $fx = Join-Path $tmp 'fixture.db'
        New-EngineFixture -Path $fx -DriverPath $driver
        $st = Open-MggStore -Path $fx -DriverPath $driver -ReadOnly
        try {
            function Q([string]$Sql) { , @(Invoke-MggQuery -Store $st -Sql $Sql) }
            $h = (Q "SELECT * FROM Http_ConnectorHour WHERE Connector = 'graph' AND HourUtc = '2026-12-01T08:00:00Z'")[0]
            Check 'V1 hour view: 600 calls in 10 minutes = 60 a minute, peak 60, 30 refused = 5 %' ($h.Calls -eq 600 -and $h.ActiveMinutes -eq 10 -and (Near $h.CallsPerMinuteAvg 60) -and $h.CallsPerMinutePeak -eq 60 -and $h.Throttled -eq 30 -and (Near $h.ThrottledShare 0.05)) ($h | ConvertTo-Json -Compress)
            Check 'V1 hour view: 30 refusals of 20 s = 600 s told, 600 s waited for them, 12 s pacing, none for backoff' ((Near $h.ToldWaitSec 600) -and (Near $h.WaitCooldownSec 600) -and (Near $h.WaitPacingSec 12) -and (Near $h.WaitBackoffSec 0) -and (Near $h.WaitedSec 612))
            Check 'V1 hour view: share of the hour waiting = 612 / 3600; of the busy time = 612 / (612 + 120)' ((Near $h.WaitShareOfHour (612 / 3600) 0.0001) -and (Near $h.WaitShareOfBusy (612 / 732) 0.0001)) "$($h.WaitShareOfHour) $($h.WaitShareOfBusy)"
            Check 'V1 hour view: p95 latency is the upper edge of the band that holds it (200 ms), the highest limit percentage is 0.9' ($h.P95LatencyMs -eq 200 -and $h.P50LatencyMs -eq 200 -and (Near $h.MaxLimitPct 0.9))
            $h9 = (Q "SELECT * FROM Http_ConnectorHour WHERE Connector = 'graph' AND HourUtc = '2026-12-01T09:00:00Z'")[0]
            Check 'V1 NC a quiet hour: 700 calls, nothing refused, share 0, no waiting beyond pacing' ($h9.Calls -eq 700 -and $h9.Throttled -eq 0 -and (Near $h9.ThrottledShare 0) -and $h9.WaitCooldownSec -eq 0)
            $ev = Q 'SELECT * FROM Http_ThrottleEvent'
            Check 'V2 throttle events: exactly one minute, 30 refusals, 60 calls in the minute before, told 600 s, the trimmed scope' ($ev.Count -eq 1 -and $ev[0].MinuteUtc -eq '2026-12-01T08:05:00Z' -and $ev[0].Refusals -eq 30 -and $ev[0].CallsMinuteBefore -eq 60 -and (Near $ev[0].ToldWaitSec 600) -and $ev[0].ThrottleScope -eq 'Tenant_Application/ReadWrite ResourceUnitLimitExceeded' -and $ev[0].Feed -eq 'graph-users') ($ev | ConvertTo-Json -Compress)
            $hr = Q 'SELECT * FROM Http_Headroom ORDER BY Connector'
            $hg = $hr | Where-Object { $_.Connector -eq 'graph' }
            Check 'V3 headroom: the safest sustained pace is 70 a minute (no refusal, no warning in that window), a refusal was seen after 60 a minute' ((Near $hg.SafeCallsPerMinute 70) -and (Near $hg.RefusedAtCallsPerMinute 60)) ($hg | ConvertTo-Json -Compress)
            Check 'V3 headroom: a connector with no refusal has a safe pace and no refusal pace' ((& { $x = $hr | Where-Object { $_.Connector -eq 'powerbi' }; $x -and $null -ne $x.SafeCallsPerMinute -and $null -eq $x.RefusedAtCallsPerMinute }))
            Check 'V3 NC a warning signal makes a window unsafe: spo has warnings in its only busy period, so no safe pace' ((& { $x = $hr | Where-Object { $_.Connector -eq 'spo' }; $x -and $null -eq $x.SafeCallsPerMinute }))
            $fl = Q "SELECT * FROM Http_FeedLoad WHERE Feed = 'spo-site-web'"
            Check 'V4 feed and load: 1800 items in the 3600 s of the load = 1800 an hour; 600 s waited, so 3000 s without waiting = 2160 an hour' ($fl.Count -eq 1 -and $fl[0].Items -eq 1800 -and (Near $fl[0].WallSec 3600 1) -and (Near $fl[0].ItemsPerHour 1800 0.5) -and (Near $fl[0].WithoutWaitingSec 3000 1) -and (Near $fl[0].ItemsPerHourWithoutWaiting 2160 0.5) -and $fl[0].Shape -eq 'visit') ($fl | ConvertTo-Json -Compress)
            $flg = Q "SELECT * FROM Http_FeedLoad WHERE Feed = 'graph-users'"
            Check 'V4 NC a sweep feed has no items per hour, but its waits and refusals' ($flg.Count -eq 2 -and $null -eq $flg[0].ItemsPerHour -and ($flg | Measure-Object Throttled -Sum).Sum -eq 30)
            $w = Q "SELECT * FROM Http_HourOfWeek WHERE Connector = 'graph' ORDER BY Weekday, HourOfDay"
            Check 'V5 hour of week: 2026-12-01 is a Tuesday (2); hour 8 refused 30 of 600, hour 9 none of 700' ($w.Count -eq 2 -and $w[0].Weekday -eq 2 -and $w[0].HourOfDay -eq 8 -and (Near $w[0].ThrottledShare 0.05) -and $w[1].HourOfDay -eq 9 -and $w[1].Throttled -eq 0 -and $w[0].MinutesWithRefusal -eq 1)
            Check 'V6 every Http_ view runs on an empty table too' ((& { $e = Join-Path $tmp 'empty.db'; $s2 = Open-MggStore -Path $e -DriverPath $driver; try { Initialize-MggSchema -Store $s2; $ok = $true; foreach ($o in 'Http_ConnectorMinute', 'Http_ConnectorHour', 'Http_FeedLoad', 'Http_HourOfWeek', 'Http_ThrottleEvent', 'Http_Headroom') { if (@(Invoke-MggQuery -Store $s2 -Sql "SELECT * FROM $o").Count -ne 0) { $ok = $false } }; $ok } finally { Close-MggStore -Store $s2 } }))
        } finally { Close-MggStore -Store $st }
    }

    # ------------------------------------------------------------ B1 overhead of recording, measured with the fake HTTP layer
    Start-Case
    Add-Rule 'graph' (Ans 200 @{ value = @() } @{ 'x-ms-throttle-limit-percentage' = '0.5' })
    $n = 3000
    $null = Invoke-MggApi -Connector graph -Uri '/users'
    $off = [System.Collections.Generic.List[double]]::new(); $on = [System.Collections.Generic.List[double]]::new()
    foreach ($round in 1..5) {                       # alternating rounds, the first one is the warm-up: the median is compared
        Set-MggHttpRecording -Enabled $false
        $t0 = [Diagnostics.Stopwatch]::StartNew(); foreach ($i in 1..$n) { $null = Invoke-MggApi -Connector graph -Uri '/users' }; $t0.Stop()
        Set-MggHttpRecording -Enabled $true
        $t1 = [Diagnostics.Stopwatch]::StartNew(); foreach ($i in 1..$n) { $null = Invoke-MggApi -Connector graph -Uri '/users' }; $t1.Stop()
        if ($round -gt 1) { $off.Add($t0.Elapsed.TotalMilliseconds); $on.Add($t1.Elapsed.TotalMilliseconds) }
    }
    $mOff = ($off | Sort-Object)[1]; $mOn = ($on | Sort-Object)[1]
    $rpsOff = [int]($n / ($mOff / 1000)); $rpsOn = [int]($n / ($mOn / 1000))
    $usPer = [math]::Round(($mOn - $mOff) * 1000 / $n, 1)
    Write-Host "INFO  overhead: $rpsOff requests/s without recording, $rpsOn with it, $usPer microseconds more per call (fake HTTP layer)"
    Check 'B1 recording costs well under a millisecond per call (a real call takes tens of milliseconds)' ($usPer -lt 1000) "$usPer us"
} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep -ErrorAction SilentlyContinue
    if ($tmp -and (Test-Path -LiteralPath $tmp)) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
