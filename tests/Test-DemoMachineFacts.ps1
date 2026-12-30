<#
.SYNOPSIS  In demo mode no console answer carries a fact about the machine it runs on: host name, user name, a drive-letter path, a certificate subject.
READS:  tools\New-MggDemoStore.ps1 (builds a small demo store), src\Start-MggConsole.ps1 (its route table is READ FROM THE SOURCE, so a new GET route is covered automatically),
        the certificate stores of this machine (to know which subjects must not appear), src\lib\Mgg.Store.psm1.
WRITES: a temporary demo store, config and logs under $env:TEMP, removed at the end. Starts a console on a free port and stops it. No tenant, no network.
Exit code = number of failed checks. Without the SQLite driver: one SKIPPED line, exit 0.
#>
[CmdletBinding()]
param([string]$DemoDb, [string]$DemoConfig)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
. (Join-Path $PSScriptRoot 'NameToken.ps1')      # Test-NameToken: whole-token match of the machine and user name
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
Add-Type -AssemblyName System.Net.Http
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demofacts-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$machine = [Environment]::MachineName; $user = [Environment]::UserName
$console = $null
try {
    if (-not $DemoDb) {
        $DemoDb = Join-Path $tmp 'demo.db'; $DemoConfig = Join-Path $tmp 'demo.json'
        $o = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale 0.5 -WriteConfig $DemoConfig 2>&1 | Out-String
        Check 'B1 a small demo store and its config are built' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $DemoDb) -and (Test-Path -LiteralPath $DemoConfig)) $o
    }
    # every certificate subject on this machine, both stores (with or without a private key): none may appear in an answer
    $subjects = @(& { foreach ($sn in 'CurrentUser', 'LocalMachine') { foreach ($c in @(Get-ChildItem -LiteralPath "Cert:\$sn\My" -ErrorAction SilentlyContinue)) { [string]$c.Subject } } } | Where-Object { $_ -and $_.Length -ge 6 } | Select-Object -Unique)
    Write-Host "INFO  $($subjects.Count) certificate subject(s) found in the personal stores of this machine to look for in the answers"
    # the routes, from the source: GET routes only (the POST routes are refused in demo mode or need a body, and are covered by Test-Demo.ps1)
    $src = [IO.File]::ReadAllText((Join-Path $root 'src\Start-MggConsole.ps1'))
    $routes = @([regex]::Matches($src, "@\{ M = 'GET';\s+P = '(\^[^']+)'") | ForEach-Object { $_.Groups[1].Value })
    Check "R1 the route table was read from the source ($($routes.Count) GET routes)" ($routes.Count -ge 20) ($routes -join ' ')

    $handler = [Net.Http.HttpClientHandler]::new(); $handler.UseProxy = $false
    $http = [Net.Http.HttpClient]::new($handler); $http.Timeout = [TimeSpan]::FromSeconds(120)
    $port = 0
    function Get-Answer([string]$Path) {
        $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Get, "http://127.0.0.1:$($script:port)$Path")
        try { $resp = $http.SendAsync($req).GetAwaiter().GetResult(); [pscustomobject]@{ Status = [int]$resp.StatusCode; Text = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult() } }
        catch { [pscustomobject]@{ Status = 0; Text = $_.Exception.Message } }
    }
    function Start-Console([string]$Config, [string]$Tag) {
        $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $script:port = $tcp.LocalEndpoint.Port; $tcp.Stop()
        $of = Join-Path $tmp "console-$Tag.out"; $ef = Join-Path $tmp "console-$Tag.err"
        $p = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $of -RedirectStandardError $ef -ArgumentList @('-NoProfile', '-File', "`"$(Join-Path $root 'src\Start-MggConsole.ps1')`"", '-ConfigPath', "`"$Config`"", '-Port', $script:port, '-NoBrowser')
        $end = [datetime]::UtcNow.AddSeconds(90); $up = $false
        while ([datetime]::UtcNow -lt $end -and -not $p.HasExited) { if ((Get-Content $of -Raw -ErrorAction SilentlyContinue) -match 'Press Ctrl\+C') { $up = $true; break }; Start-Sleep -Milliseconds 300 }
        [pscustomobject]@{ Process = $p; Up = $up; Out = $of; Err = $ef }
    }
    # a facts-finder shared by the two console runs
    $driveRx = [regex]'(?<![A-Za-z0-9])[A-Za-z]:(?:\\\\|\\|/)[^"\s<>|]+'
    function Find-Facts([string]$Text) {
        $low = $Text.ToLowerInvariant(); $hits = [System.Collections.Generic.List[string]]::new()
        if ($machine.Length -ge 3 -and (Test-NameToken $Text $machine)) { $hits.Add("machine name '$machine'") }
        if ($user.Length -ge 3 -and (Test-NameToken $Text $user)) { $hits.Add("user name '$user'") }
        foreach ($m in $driveRx.Matches($Text)) { $hits.Add("path '$($m.Value)'") }
        foreach ($s in $subjects) { if ($Text.Contains($s) -or $Text.Contains(($s | ConvertTo-Json -Compress).Trim('"'))) { $hits.Add("certificate subject '$s'") } }
        $hits
    }

    $console = Start-Console $DemoConfig 'demo'
    Check 'C0 the console starts on the demo config' $console.Up ((Get-Content $console.Out -Raw -ErrorAction SilentlyContinue) + (Get-Content $console.Err -Raw -ErrorAction SilentlyContinue))
    if (-not $console.Up) { throw 'the console did not start' }
    $page = Get-Answer '/'
    $feeds = @((Get-Answer '/api/feeds').Text | ConvertFrom-MggJsonText -AsHashtable | ForEach-Object { $_.feeds } | ForEach-Object { $_.name })
    $feed = if ($feeds.Count) { [string]$feeds[0] } else { 'graph-users' }
    $queries = @{ '^/api/loads$' = '?limit=200'; '^/api/items$' = '?limit=200'; '^/api/log$' = '?tail=500'; '^/api/pipeline/runs$' = '?limit=100'; '^/api/pipeline/table$' = '?feed=' + $feed }
    $bad = [System.Collections.Generic.List[string]]::new(); $seen = 0; $statuses = [System.Collections.Generic.List[string]]::new()
    $pageFacts = @(Find-Facts $page.Text)
    if ($pageFacts.Count) { $bad.Add("GET / : $($pageFacts -join '; ')") }
    foreach ($rx in $routes) {
        $path = $rx.TrimStart('^').TrimEnd('$').Replace('([^/]+)', $feed)
        $q = if ($queries.ContainsKey($rx)) { $queries[$rx] } else { '' }
        $a = Get-Answer ($path + $q); $seen++; $statuses.Add("$path=$($a.Status)")
        $f = @(Find-Facts $a.Text)
        if ($f.Count) { $bad.Add("GET $path : $(($f | Select-Object -Unique -First 3) -join '; ')") }
    }
    Check "R2 GET every registered route ($seen) in demo mode: no answer contains the machine name, the user name, a drive-letter path or a certificate subject of this machine" ($bad.Count -eq 0 -and $seen -eq $routes.Count) (($bad | Select-Object -First 8) -join ' | ')
    Write-Host ('INFO  statuses: ' + ($statuses -join ' '))
    $cert = Get-Answer '/api/wizard/certificates'
    $cj = $cert.Text | ConvertFrom-MggJsonText -AsHashtable
    Check 'R3 /api/wizard/certificates in demo mode answers with an empty list and a demo note, and reads no certificate store' ($cert.Status -eq 200 -and @($cj.certificates).Count -eq 0 -and $cj.demo -eq $true -and [string]$cj.note -match 'Demo store') $cert.Text
    $wz = (Get-Answer '/api/wizard').Text | ConvertFrom-MggJsonText -AsHashtable
    Check 'R4 /api/wizard in demo mode: the config, the store and the folders are shown by file name only, the host is the invented one' ($wz.configFile -notmatch '[\\/]' -and $wz.data.storePath -notmatch '[\\/]' -and $wz.data.defaultStorePath -notmatch '[\\/]' -and $wz.hostName -like 'CONTOSO-*' -and $wz.demo -eq $true) ($wz.configFile + ' | ' + $wz.data.storePath + ' | ' + $wz.hostName)
    $tokenMatch = [regex]::Match($page.Text, 'content="([0-9a-f]{64})"'); $tok = $tokenMatch.Groups[1].Value
    function Send-Post([string]$Path, [string]$Json = '{}') {
        $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::Post, "http://127.0.0.1:$($script:port)$Path"); $req.Headers.Add('X-Mgg-Token', $tok); $req.Content = [Net.Http.StringContent]::new($Json, [Text.Encoding]::UTF8, 'application/json')
        try { $resp = $http.SendAsync($req).GetAwaiter().GetResult(); [pscustomobject]@{ Status = [int]$resp.StatusCode; Text = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult() } } catch { [pscustomobject]@{ Status = 0; Text = $_.Exception.Message } }
    }
    # R5 as a RULE: in demo mode every Set-up route that writes is refused with 409 and writes nothing; no answer, refusal or error body carries a fact about the machine
    $cfgDir = Split-Path -Parent $DemoConfig
    function Get-Snapshot { @(Get-ChildItem -LiteralPath $cfgDir -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike 'console-*' -and $_.Name -notlike 'demo.db*' -and $_.Name -notlike '*.db' -and $_.Name -notlike '*.db-*' } | ForEach-Object { $_.FullName.Substring($cfgDir.Length) + '|' + $_.Length + '|' + (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash }) | Sort-Object }
    $snapBefore = Get-Snapshot
    $postRoutes = @([regex]::Matches($src, "@\{ M = 'POST';\s+P = '(\^[^']+)'") | ForEach-Object { $_.Groups[1].Value })
    $wizPost = @($postRoutes | Where-Object { $_ -like '^/api/wizard*' })
    $wizBad = [System.Collections.Generic.List[string]]::new(); $postBad = [System.Collections.Generic.List[string]]::new(); $postStatuses = [System.Collections.Generic.List[string]]::new()
    foreach ($rx in $postRoutes) {
        $path = $rx.TrimStart('^').TrimEnd('$').Replace('([^/]+)', $feed)
        foreach ($body in '{}', '{"name":"x","feed":"x","value":"x"}') {
            $a = Send-Post $path $body; $postStatuses.Add("$path=$($a.Status)")
            if ($rx -like '^/api/wizard*' -and $a.Status -ne 409) { $wizBad.Add("POST $path -> $($a.Status)") }
            $f = @(Find-Facts $a.Text); if ($f.Count) { $postBad.Add("POST $path : $(($f | Select-Object -Unique -First 3) -join '; ')") }
        }
    }
    $snapAfter = Get-Snapshot
    Check "R5 every registered POST route ($($postRoutes.Count), $($wizPost.Count) of them Set up) answered with a token: all Set up POSTs are refused with 409 in demo mode" ($wizPost.Count -ge 10 -and $wizBad.Count -eq 0) ($wizBad -join ' | ')
    Check 'R5 no POST answer (success, refusal or error body) contains the machine name, the user name, a drive-letter path or a certificate subject' ($postBad.Count -eq 0) (($postBad | Select-Object -First 6) -join ' | ')
    Check 'R5 the folder next to the demo config has exactly the same files, sizes and contents before and after every POST (no setup-state file, nothing written, so no file holds a fact either)' (($snapBefore -join "`n") -ceq ($snapAfter -join "`n")) ((Compare-Object $snapBefore $snapAfter | ForEach-Object { $_.InputObject }) -join ' | ')
    Write-Host ('INFO  POST statuses: ' + (($postStatuses | Select-Object -Unique) -join ' '))    # the page itself says that Set up is not available on a demo store
    Check 'R6 the page says that Set up is not available on a demo store' ($page.Text.Contains('Set up is not available on a demo store'))
    Stop-Process -Id $console.Process.Id -Force -ErrorAction SilentlyContinue; $console = $null

    # ---- fail closed: a marker that cannot be read is NOT "not a demo". The third state: demo state unknown, everything that collects or writes is refused, the page says why.
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    $unkDb = Join-Path $tmp 'unknown.db'; $unkCfg = Join-Path $tmp 'unknown.json'
    Copy-Item -LiteralPath $DemoDb -Destination $unkDb
    $us = Open-MggStore -Path $unkDb -DriverPath (Join-Path $root 'lib\sqlite'); try { Set-MggMeta -Store $us -Key 'DemoMarker' -Value 'this is not json {' } finally { Close-MggStore -Store $us }
    $uc = [IO.File]::ReadAllText($DemoConfig) | ConvertFrom-Json -AsHashtable -Depth 30; $uc['demo'] = $false; $uc['database'] = $unkDb
    [IO.File]::WriteAllText($unkCfg, ($uc | ConvertTo-Json -Depth 30))
    $console = Start-Console $unkCfg 'unknown'
    Check 'U0 the console starts on a store whose demo marker cannot be read' $console.Up ((Get-Content $console.Out -Raw -ErrorAction SilentlyContinue) + (Get-Content $console.Err -Raw -ErrorAction SilentlyContinue))
    if ($console.Up) {
        $page = Get-Answer '/'; $tok = [regex]::Match($page.Text, 'content="([0-9a-f]{64})"').Groups[1].Value
        $st = (Get-Answer '/api/status').Text | ConvertFrom-MggJsonText -AsHashtable
        Check 'U1 an unreadable marker is not "not a demo": status says demo with source unknown (the third state)' ($st.demo -eq $true -and $st.demoSource -eq 'unknown') ($st.demo, $st.demoSource -join ' ')
        $r1 = Send-Post '/api/runner/start' '{"mode":"once"}'; $r2 = Send-Post '/api/wizard/tenant' '{}'; $r3 = Send-Post '/api/feeds/graph-users/run' '{}'
        Check 'U2 collecting and Set up writes are refused with 409 and a clear message in the unknown state' ($r1.Status -eq 409 -and $r1.Text -match 'unknown' -and $r2.Status -eq 409 -and $r2.Text -match 'unknown' -and $r3.Status -eq 409) "$($r1.Status) $($r1.Text) | $($r2.Status) | $($r3.Status)"
        $uf = @(Find-Facts ($r1.Text + $r2.Text + (Get-Answer '/api/status').Text + (Get-Answer '/api/wizard').Text))
        Check 'U3 and the answers of the unknown state carry no fact about the machine' ($uf.Count -eq 0) ($uf -join '; ')
        Check 'U4 the page says why (demo state unknown text)' ($page.Text -match 'Demo state unknown')
    }
    Stop-Process -Id $console.Process.Id -Force -ErrorAction SilentlyContinue; $console = $null

    # ---- the rule has teeth: the same finder on a made-up answer
    $fake = '{"hostName":"' + $machine + '","path":"C:\\Users\\x\\mgg.db","subject":"' + $(if ($subjects.Count) { $subjects[0].Replace('\', '\\') } else { 'CN=none' }) + '"}'
    $ff = @(Find-Facts $fake)
    Check 'R7 the finder catches a host name, a drive-letter path (also JSON-escaped) and a certificate subject in a made-up answer' ($ff.Count -ge 2 -and @($ff | Where-Object { $_ -like 'path*' }).Count -ge 1 -and @($ff | Where-Object { $_ -like 'machine*' }).Count -eq 1) ($ff -join '; ')
}
finally {
    if ($console) { Stop-Process -Id $console.Process.Id -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "Test-DemoMachineFacts: $script:pass passed, $script:fail failed"
exit $script:fail
