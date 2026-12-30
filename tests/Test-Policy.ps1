# Test-Policy.ps1 - named throttling policies (config 'policies', collector header 'policy', cooldown buckets).
# No network call is possible: Invoke-WebRequest, Invoke-RestMethod and Start-Sleep are replaced by global functions, and
# nothing really waits (the faked Start-Sleep records what would have been waited). Exit code = number of failures.
# "NC" marks a negative control: the opposite case of the check before it.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }

function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $rec = @{ Uri = [string]$Uri; Method = [string]$Method }
    $c.Calls.Add($rec)
    foreach ($r in $c.Rules) {
        if ($rec.Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = $an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $($rec.Method) $($rec.Uri)"; Headers = @{} }
}

function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0; $c.Tokens = 0 }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Sleeps { $global:MggT.Sleeps -join ',' }
function Try-Run([scriptblock]$Sb) {
    try { $v = & $Sb; @{ ok = $true; value = $v } } catch { @{ ok = $false; ex = $_.Exception; outcome = (Get-MggOutcome -ErrorRecord $_) } }
}

$G = '^https://graph\.microsoft\.com/'; $P = '^https://api\.powerbi\.com/'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-policy-' + [guid]::NewGuid().ToString('N').Substring(0, 8))

function New-Cfg {
    param($Policies)
    $conn = @{ retries = 3; backoffSeconds = @(2, 5, 10); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    $c = @{ auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; pfxPath = $script:pfx }
            tenantName = 'contoso'; userAgent = 'NONISV|Contoso|mgg-test/1.0'; httpTimeoutSeconds = 30
            connectors = @{ graph = $conn.Clone(); powerbi = $conn.Clone() } }
    if ($Policies) { $c['policies'] = $Policies }
    $c
}
function Start-Case($Policies) { Reset-Mock; Initialize-MggHttp -Config (New-Cfg $Policies) }

$patient = @{ retries = 5; backoffSeconds = @(1, 2); defaultCooldownSeconds = 30; maxThrottleWaitSeconds = 300; maxThrottleRetries = 5; minIntervalMs = 200 }

try {
    # an unprotected PFX made in memory, written to a scratch directory, removed at the end; no certificate store is touched
    $null = New-Item -ItemType Directory -Path $tmp
    $script:pfx = Join-Path $tmp 'test.pfx'
    $rsa = [Security.Cryptography.RSA]::Create(2048)
    $req = [Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=mgg-policy-test', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $c0 = $req.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddDays(1))
    [IO.File]::WriteAllBytes($script:pfx, $c0.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $null))

    # ------------------------------------------------------------ R resolution order
    Start-Case @{ patient = $patient; mild = @{ minIntervalMs = 50 } }
    Check 'R1 no policy: connector value, then module default' ((Get-MggHttpSetting -Connector graph -Name retries) -eq 3 -and (Get-MggHttpSetting -Connector graph -Name maxThrottleWaitSeconds) -eq 120 -and
        (Get-MggHttpSetting -Connector graph -Name maxThrottleRetries) -eq 3 -and (Get-MggHttpSetting -Connector graph -Name minIntervalMs) -eq 0)
    Set-MggHttpPolicy -Name patient
    Check 'R1 active policy wins over the connector' ((Get-MggHttpPolicy) -eq 'patient' -and (Get-MggHttpSetting -Connector graph -Name retries) -eq 5 -and (Get-MggHttpSetting -Connector graph -Name maxThrottleWaitSeconds) -eq 300 -and
        (Get-MggHttpSetting -Connector graph -Name defaultCooldownSeconds) -eq 30 -and (@(Get-MggHttpSetting -Connector graph -Name backoffSeconds) -join ',') -eq '1,2' -and
        (Get-MggHttpSetting -Connector graph -Name maxThrottleRetries) -eq 5 -and (Get-MggHttpSetting -Connector graph -Name minIntervalMs) -eq 200)
    Set-MggHttpPolicy -Name mild
    Check 'R1 a key the policy leaves out falls back to the connector, then to the default' ((Get-MggHttpSetting -Connector graph -Name retries) -eq 3 -and (Get-MggHttpSetting -Connector graph -Name maxThrottleWaitSeconds) -eq 120 -and
        (Get-MggHttpSetting -Connector graph -Name minIntervalMs) -eq 50 -and (Get-MggHttpSetting -Connector graph -Name maxThrottleRetries) -eq 3)
    Set-MggHttpPolicy -Name $null
    Check 'R1 NC Set-MggHttpPolicy $null: back to the connector values' ((Get-MggHttpPolicy) -eq $null -and (Get-MggHttpSetting -Connector graph -Name retries) -eq 3 -and (Get-MggHttpSetting -Connector graph -Name minIntervalMs) -eq 0)
    Set-MggHttpPolicy -Name patient; Set-MggHttpPolicy -Name ''
    Check 'R1 an empty name clears the policy too' ((Get-MggHttpPolicy) -eq $null)
    $r = Try-Run { Get-MggHttpSetting -Connector graph -Name nonsense }
    Check 'R1 an unknown setting name is an error' (-not $r.ok -and $r.ex.Message -match 'unknown setting')

    # a policy changes what a call really does: 403 is retried 5 times with the policy ladder 1,2,2,2,2
    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 500 'boom')
    Set-MggHttpPolicy -Name patient
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'R2 under the policy a 500 is retried 5 times with its backoff ladder (1,2,2,2,2; 6 calls)' (-not $r.ok -and $r.ex.Disposition -eq 'Transient' -and $global:MggT.Calls.Count -eq 6 -and ((@($global:MggT.Sleeps | Where-Object { $_ -ge 1 }) -join ',') -eq '1,2,2,2,2')) "calls=$($global:MggT.Calls.Count) sleeps=$(Sleeps)"
    Set-MggHttpPolicy -Name $null; Reset-Mock; Add-Rule $G (Ans 500 'boom')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'R2 NC without the policy the connector''s 3 retries and ladder 2,5,10 apply (4 calls)' (-not $r.ok -and $global:MggT.Calls.Count -eq 4 -and (Sleeps) -eq '2,5,10') "calls=$($global:MggT.Calls.Count) sleeps=$(Sleeps)"

    # ------------------------------------------------------------ U unknown policy
    Start-Case @{ patient = $patient; slow = @{ retries = 1 } }
    Set-MggHttpPolicy -Name patient
    $r = Try-Run { Set-MggHttpPolicy -Name 'nonexistent' }
    Check 'U1 unknown policy: throws, names it and lists the known ones' (-not $r.ok -and $r.ex.Message -match "unknown policy 'nonexistent'" -and $r.ex.Message -match 'patient, slow') "$($r.ex.Message)"
    Check 'U1 a refused name leaves the active policy as it was' ((Get-MggHttpPolicy) -eq 'patient')
    Start-Case
    $r = Try-Run { Set-MggHttpPolicy -Name 'patient' }
    Check 'U1 NC no policies in the config: every name is unknown, the message says none are defined' (-not $r.ok -and $r.ex.Message -match 'none defined')
    $r = Try-Run { Initialize-MggHttp -Config (New-Cfg @{ 'Bad_Name' = @{ retries = 1 } }) }
    Check 'U2 a policy name that breaks ^[a-z][a-z0-9-]*$ is refused when the config is read' (-not $r.ok -and $r.ex.Message -match 'not a policy name')
    $r = Try-Run { Initialize-MggHttp -Config (New-Cfg @{ patient = $null }) }
    Check 'U2 NC a policy without any key is valid and changes nothing' ($r.ok -and (Set-MggHttpPolicy -Name patient) -eq $null -and (Get-MggHttpSetting -Connector graph -Name retries) -eq 3)

    # ------------------------------------------------------------ T maxThrottleRetries
    foreach ($n in 0, 1, 5) {
        Start-Case @{ patient = @{ maxThrottleRetries = $n; maxThrottleWaitSeconds = 300 } }
        Set-MggHttpPolicy -Name patient
        Add-Rule $G (Ans 429 'slow' @{ 'Retry-After' = '5' })
        $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
        $expect = if ($n) { (@(1..$n | ForEach-Object { '5' }) -join ',') } else { '' }
        Check "T1 maxThrottleRetries $n : $n sleeps of 5 s, $($n + 1) calls, then Throttled" (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $global:MggT.Calls.Count -eq ($n + 1) -and (Sleeps) -eq $expect) "calls=$($global:MggT.Calls.Count) sleeps=$(Sleeps)"
    }
    Start-Case @{ patient = @{ maxThrottleRetries = 2 } }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G @((Ans 429 'slow' @{ 'Retry-After' = '5' }), (Ans 429 'slow' @{ 'Retry-After' = '5' }), (Ans 200 @{ value = @() }))
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'T1 NC throttled twice with 2 rounds allowed: the third call succeeds' ($r.ok -and $r.value.Status -eq 200 -and (Sleeps) -eq '5,5')
    Start-Case @{ patient = @{ minIntervalMs = 10 } }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G @((Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 200 @{ value = @() }))
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/x' }
    Check 'T1 NC a policy without maxThrottleRetries keeps the default of 3 rounds (4 calls, then Throttled)' (-not $r.ok -and $global:MggT.Calls.Count -eq 4)

    # ------------------------------------------------------------ M minIntervalMs
    Start-Case @{ patient = $patient }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G (Ans 200 @{ value = @() })
    foreach ($i in 1..3) { $null = Invoke-MggApi -Connector graph -Uri "/users/$i/authentication/methods" }
    $ms = @($global:MggT.Sleeps)
    Check 'M1 minIntervalMs 200: no wait before the first call, one short wait (at most 200 ms) before each of the next two' ($global:MggT.Calls.Count -eq 3 -and $ms.Count -eq 2 -and @($ms | Where-Object { $_ -gt 0 -and $_ -le 0.2 }).Count -eq 2) "sleeps=$(Sleeps)"
    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 200 @{ value = @() })
    foreach ($i in 1..3) { $null = Invoke-MggApi -Connector graph -Uri "/users/$i/authentication/methods" }
    Check 'M1 NC the same calls without a policy are not paced' ($global:MggT.Calls.Count -eq 3 -and $global:MggT.Sleeps.Count -eq 0)
    Start-Case @{ patient = $patient }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G (Ans 200 @{ value = @() }); Add-Rule $P (Ans 200 @{ value = @() })
    $null = Invoke-MggApi -Connector graph -Uri '/a'; $null = Invoke-MggApi -Connector powerbi -Uri '/b'
    Check 'M1 pacing is per bucket: the first call on another connector is not delayed' ($global:MggT.Sleeps.Count -eq 0)
    Start-Case @{ patient = @{ minIntervalMs = 0 } }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G (Ans 200 @{ value = @() })
    foreach ($i in 1..3) { $null = Invoke-MggApi -Connector graph -Uri "/u/$i" }
    Check 'M1 NC minIntervalMs 0 does not pace' ($global:MggT.Sleeps.Count -eq 0)
    Start-Case @{ patient = @{ minIntervalMs = 60000 } }
    Set-MggHttpPolicy -Name patient
    Add-Rule $G (Ans 200 @{ value = @() })
    $null = Invoke-MggApi -Connector graph -Uri '/u/1'; $null = Invoke-MggApi -Connector graph -Uri '/u/2'
    Check 'M1 the wait is the remaining gap: a gap of 60 s that has just started leaves about 60 s' ($global:MggT.Sleeps.Count -eq 1 -and $global:MggT.Sleeps[0] -gt 55 -and $global:MggT.Sleeps[0] -le 60) "sleeps=$(Sleeps)"

    # ------------------------------------------------------------ B cooldown buckets
    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 429 'slow' @{ 'Retry-After' = '900' }); Add-Rule $P (Ans 200 @{ value = @() })
    Set-MggHttpPolicy -Name patient
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'B1 429 Retry-After 900 under patient (limit 300): Throttled, one call, no sleep' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $r.ex.RetryAfterSec -eq 900 -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Sleeps.Count -eq 0)
    $cd = Get-MggCooldown -Connector graph
    Check 'B1 the cooldown belongs to graph|patient: Get-MggCooldown (current bucket) and -Policy patient show it, -Policy '''' does not' ($cd -ge 895 -and $cd -le 900 -and (Get-MggCooldown -Connector graph -Policy patient) -eq $cd -and (Get-MggCooldown -Connector graph -Policy '') -eq 0) "cd=$cd"
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/2/authentication/methods' }
    Check 'B1 the next call under patient is refused without a call (own bucket cooling)' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $r.ex.RetryAfterSec -ge 895 -and $global:MggT.Calls.Count -eq 1)
    $r = Try-Run { Invoke-MggApi -Connector powerbi -Uri '/admin/groups' }
    Check 'B1 another connector under patient is not blocked' ($r.ok -and $global:MggT.Calls.Count -eq 2)
    Set-MggHttpPolicy -Name $null
    $global:MggT.Rules.Clear(); Add-Rule $G (Ans 200 @{ value = @(@{ id = 'u' }) })
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users?$top=1' }
    Check 'B1 a call WITHOUT policy on graph is not blocked by the cooling graph|patient and goes out' ($r.ok -and $r.value.Status -eq 200 -and $global:MggT.Calls.Count -eq 3 -and (Get-MggCooldown -Connector graph) -eq 0 -and (Get-MggCooldown -Connector graph -Policy patient) -ge 895)
    Check 'B1 NC back under patient the cooldown is still there' ((Set-MggHttpPolicy -Name patient) -eq $null -and (Get-MggCooldown -Connector graph) -ge 895)

    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 429 'slow' @{ 'Retry-After' = '900' })
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users?$top=1' }
    Check 'B2 reverse: 429 Retry-After 900 without policy cools graph, not graph|patient' (-not $r.ok -and (Get-MggCooldown -Connector graph) -ge 895 -and (Get-MggCooldown -Connector graph -Policy patient) -eq 0)
    Set-MggHttpPolicy -Name patient
    $global:MggT.Rules.Clear(); Add-Rule $G (Ans 200 @{ value = @() })
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'B2 a call under patient is not blocked by the cooling plain graph' ($r.ok -and $r.value.Status -eq 200 -and (Get-MggCooldown -Connector graph) -eq 0 -and (Get-MggCooldown -Connector graph -Policy '') -ge 895)
    Set-MggHttpPolicy -Name $null
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users?$top=1' }
    Check 'B2 NC the plain graph call is still refused' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled')

    Start-Case @{ patient = $patient }
    Add-Rule $G @((Ans 429 'slow' @{ 'Retry-After' = '250' }), (Ans 200 @{ value = @() }))
    Set-MggHttpPolicy -Name patient
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1/authentication/methods' }
    Check 'B3 Retry-After 250 is within patient''s limit of 300: waited in the process, then the call succeeds, the bucket is clear' ($r.ok -and ((@($global:MggT.Sleeps | Where-Object { $_ -ge 1 }) -join ',') -eq '250') -and (Get-MggCooldown -Connector graph) -eq 0)
    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 429 'slow' @{ 'Retry-After' = '250' })
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users?$top=1' }
    Check 'B3 NC the same 250 s without the policy (limit 120): Throttled at once, no sleep' (-not $r.ok -and $r.ex.RetryAfterSec -eq 250 -and $global:MggT.Sleeps.Count -eq 0)

    # ------------------------------------------------------------ X reset
    Start-Case @{ patient = $patient }
    Add-Rule $G (Ans 429 'slow' @{ 'Retry-After' = '900' })
    Set-MggHttpPolicy -Name patient
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/x' }
    Reset-MggHttpState
    Check 'X1 Reset-MggHttpState clears the active policy and the policy cooldown' ((Get-MggHttpPolicy) -eq $null -and (Get-MggCooldown -Connector graph -Policy patient) -eq 0)
    Check 'X1 NC the policy definitions survive a reset' ((Set-MggHttpPolicy -Name patient) -eq $null -and (Get-MggHttpPolicy) -eq 'patient')
    Initialize-MggHttp -Config (New-Cfg @{ patient = $patient })
    Check 'X1 Initialize-MggHttp starts without an active policy' ((Get-MggHttpPolicy) -eq $null)

    # ------------------------------------------------------------ H collector header 'policy'
    New-Item -ItemType Directory -Path (Join-Path $tmp 'c') | Out-Null
    function New-HeaderFile([string]$Name, [string[]]$Extra) {
        $f = Join-Path $tmp "c\$Name.ps1"
        $lines = @('<#mgg', "name: $Name", 'shape: sweep', 'connector: graph', 'cadenceMinutes: 60', 'tables: Entra_Thing') + $Extra + @('#>', 'param($Item, $Context)', '')
        [IO.File]::WriteAllText($f, ($lines -join "`n"))
        $f
    }
    $c = Read-MggCollectorFile -Path (New-HeaderFile 'with-policy' @('policy: patient'))
    Check 'H1 header policy: patient is returned as Policy' ($c.Policy -ceq 'patient')
    $c = Read-MggCollectorFile -Path (New-HeaderFile 'no-policy' @())
    Check 'H1 NC no policy key: Policy is $null' ($c.ContainsKey('Policy') -and $null -eq $c.Policy)
    foreach ($bad in 'Patient', 'pa tient', '1patient', 'pat_ient', '') {
        $r = Try-Run { Read-MggCollectorFile -Path (New-HeaderFile 'bad-policy' @("policy: $bad")) }
        Check "H1 invalid policy name '$bad' is refused" (-not $r.ok -and $r.ex.Message -match 'policy') "$($r.ex.Message)"
    }
    $r = Try-Run { Read-MggCollectorFile -Path (New-HeaderFile 'twice' @('policy: a', 'policy: b')) }
    Check 'H1 the key twice is refused like any other' (-not $r.ok -and $r.ex.Message -match 'appears twice')
    $c = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-user-auth-methods.ps1') -Connectors 'graph', 'spo', 'powerbi'
    Check 'H2 the shipped collector names the policy patient; the template defines it' ($c.Policy -ceq 'patient' -and
        ([IO.File]::ReadAllText((Join-Path $root 'config\mgg.example.json')) | ConvertFrom-Json -AsHashtable).policies.Contains('patient'))
    $plain = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-users.ps1')
    Check 'H2 NC a shipped collector without the key has Policy $null' ($null -eq $plain.Policy)

    Check 'no unexpected HTTP call in the last case' ($global:MggT.Unexpected -eq 0)
} catch {
    Check 'test script ran to the end' $false ("$($_.Exception.Message) at $($_.ScriptStackTrace -split "`r?`n" | Select-Object -First 1)")
} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
