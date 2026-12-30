# Test-Setup.ps1 - the first-start Set up of the console (docs\console.md, "Set up"): src\lib\Mgg.Setup.psm1, the /api/wizard routes of src\Start-MggConsole.ps1,
# the Throttling tab (/api/pipeline/throttling) and the page. A console is started in a child pwsh on a free loopback port from a COPY of the product (temporary
# folder), with no config file at all. The sign-in test (step 5) runs only against the fake HTTP layer tests\fixtures\FakeSetupHttp.ps1: no tenant, no network
# other than the loopback port. The one certificate test makes certificates in CurrentUser\My with a name made for this run, and removes them in a finally.
# The restore script and the runner are stubs. Needs the SQLite driver in lib\sqlite. Exit code = number of failures.
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
if (-not ($IsWindows -or $null -eq $IsWindows)) { Write-Host 'SKIPPED: the certificate checks need the Windows certificate store'; exit 0 }

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
Import-Module (Join-Path $root 'src\lib\Mgg.Setup.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Add-Type -AssemblyName System.Net.Http
$pwsh = (Get-Process -Id $PID).Path
$utf8 = [Text.UTF8Encoding]::new($false)
$mark = 'mggt' + [guid]::NewGuid().ToString('N').Substring(0, 6)              # the name of this run: the tenant name of the tests, in the subject of every certificate made
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("mgg-setup-test-$mark")
$dep = Join-Path $tmp 'deploy'                                                 # a copy of the product: the console runs from it
$ids = @{ tenant = '8c3f1b2a-4d5e-4f60-9a7b-1c2d3e4f5a6b'; client = '5e6d7c8b-9a0f-4e1d-8c2b-3a4f5e6d7c8b'; domain = "$mark.onmicrosoft.com" }
$script:made = [System.Collections.Generic.List[string]]::new()                # thumbprints of the certificates made by this run (the only ones this test ever removes)
$script:procs = [System.Collections.Generic.List[object]]::new()
$subject = "CN=Mgg $mark"
$global:MggExoModule = 'missing'

function RsaBits($c) { [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($c).KeySize }
function Remove-MadeCertificates {
    foreach ($store in 'CurrentUser', 'LocalMachine') {
        foreach ($c in @(Get-ChildItem "Cert:\$store\My" -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq $subject })) {
            try { Remove-Item -LiteralPath "Cert:\$store\My\$($c.Thumbprint)" -DeleteKey -Force } catch { }
        }
    }
}

try {
    New-Item -ItemType Directory -Force -Path $dep | Out-Null
    foreach ($d in 'src', 'collectors', 'reports', 'tools', 'setups') { Copy-Item -LiteralPath (Join-Path $root $d) -Destination (Join-Path $dep $d) -Recurse }
    New-Item -ItemType Directory -Force -Path (Join-Path $dep 'lib') | Out-Null
    Copy-Item -LiteralPath $driver -Destination (Join-Path $dep 'lib\sqlite') -Recurse
    $consoleScript = Join-Path $dep 'src\Start-MggConsole.ps1'
    $fakeHttp = Join-Path $root 'tests\fixtures\FakeSetupHttp.ps1'
    $stubRunner = Join-Path $tmp 'stub-runner.ps1'
    [IO.File]::WriteAllText($stubRunner, "param([string]`$ConfigPath, [string[]]`$Feed, [int]`$MaxItems, [switch]`$Loop)`n[IO.File]::WriteAllText((Join-Path '$tmp' 'runner-args.txt'), (`$args -join ' ') + '|' + (`$Feed -join ',') + '|' + `$MaxItems + '|' + `$ConfigPath)`n", $utf8)

    # ============================================================ A. the module, without a console
    # ---- A1 the permissions derivation is shared and gives the table the document holds
    $collectors = @(Get-MggCollectorHeaders (Join-Path $root 'collectors'))
    $rows = @(Get-MggPermissionTable -Collector $collectors)
    $doc = [IO.File]::ReadAllText((Join-Path $root 'docs\security-assessment.md'))
    $b = $doc.IndexOf('<!-- permissions-table:begin -->'); $e = $doc.IndexOf('<!-- permissions-table:end -->')
    $docRows = @($doc.Substring($b, $e - $b) -split '\r?\n' | Where-Object { $_.StartsWith('|') } | Select-Object -Skip 2 | ForEach-Object { $_.TrimEnd() })
    Check 'A1 the shared function gives one row per collector, equal to the rows of the security document (what Test-SecurityClaims -PrintTable printed before)' ($rows.Count -eq $collectors.Count -and $rows.Count -gt 30 -and ($rows -join "`n") -eq ($docRows -join "`n"))
    $printed = @(& $pwsh -NoProfile -File (Join-Path $root 'tests\Test-SecurityClaims.ps1') -PrintTable)
    Check 'A1 Test-SecurityClaims -PrintTable prints the same rows (it uses the shared function)' (($printed -join "`n") -eq ($rows -join "`n"))
    $tsc = [IO.File]::ReadAllText((Join-Path $root 'tests\Test-SecurityClaims.ps1'))
    Check 'A1 Test-SecurityClaims.ps1 no longer holds its own copy of the derivation' ($tsc -match 'Get-MggPermissionTable' -and $tsc -notmatch 'function Get-ApiName' -and $tsc -notmatch 'function Read-Header')
    # ---- A2 the permission plan of chosen feeds
    $plan = Get-MggPermissionPlan -Collector $collectors -Feed 'graph-groups', 'spo-site-web', 'graph-room-schedule', 'exo-mailboxes', 'graph-group-owners'
    function Perm($n) { @($plan.permissions | Where-Object { $_.permission -eq $n })[0] }
    Check 'A2 plan: Group.Read.All and GroupMember.Read.All are required, Directory.Read.All is an alternative, User.Read.All of the owner feed is optional' ((Perm 'Group.Read.All').role -eq 'required' -and (Perm 'GroupMember.Read.All').role -eq 'required' -and (Perm 'Directory.Read.All').role -eq 'alternative' -and (Perm 'User.Read.All').role -eq 'optional')
    Check 'A2 plan: Sites.FullControl.All, Calendars.ReadBasic.All and Exchange.ManageAsApp are marked broader than read, with a reason; Group.Read.All is read-only' ((Perm 'Sites.FullControl.All').readOnly -eq $false -and (Perm 'Sites.FullControl.All').reason -match 'Broader' -and (Perm 'Calendars.ReadBasic.All').readOnly -eq $false -and (Perm 'Exchange.ManageAsApp').readOnly -eq $false -and (Perm 'Exchange.ManageAsApp').reason -match 'view-only' -and (Perm 'Group.Read.All').readOnly -eq $true -and -not (Perm 'Group.Read.All').reason)
    Check 'A2 plan: grouped by API (graph, spo, exo), the Entra API name is given, each permission names the feeds that need it, Exchange carries the role note' (($plan.apis -join ',') -eq 'graph,spo,exo' -and (Perm 'Sites.FullControl.All').entraApi -eq 'Office 365 SharePoint Online' -and (Perm 'Sites.FullControl.All').feeds -contains 'spo-site-web' -and @($plan.notes | Where-Object { $_.api -eq 'exo' }).Count -eq 1)
    $broaderDoc = @((Get-MggBroaderPermission).Keys | Sort-Object)
    $tscEx = @([regex]::Matches($tsc, "(?m)^\s+'([A-Za-z.]+)' = @\{ Collectors") | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    Check 'A2 the three permissions broader than read are the three exceptions of Test-SecurityClaims' (($broaderDoc -join ',') -eq ($tscEx -join ',') -and $broaderDoc.Count -eq 3) "$($broaderDoc -join ',') / $($tscEx -join ',')"
    # ---- A3 validators
    Check 'A3 ids: a GUID and a domain are accepted as tenant, nothing else' ((Test-MggTenantIdentifier $ids.tenant) -and (Test-MggTenantIdentifier 'contoso.onmicrosoft.com') -and -not (Test-MggTenantIdentifier 'contoso') -and -not (Test-MggTenantIdentifier 'http://x.com') -and -not (Test-MggTenantIdentifier 'a b.com') -and -not (Test-MggTenantIdentifier '') -and -not (Test-MggTenantIdentifier "$($ids.tenant)x"))
    Check 'A3 ids: the application id must be a GUID; the SharePoint name letters, digits, hyphen; a .onmicrosoft.com domain gives the name' ((Test-MggGuid $ids.client) -and -not (Test-MggGuid 'not-a-guid') -and (Test-MggTenantName 'contoso') -and -not (Test-MggTenantName 'Con toso') -and -not (Test-MggTenantName 'contoso.com') -and (Get-MggTenantNameGuess 'Contoso.OnMicrosoft.com') -eq 'contoso' -and (Get-MggTenantNameGuess $ids.tenant) -eq '')
    # ---- A4 packs to feeds
    $sitesTables = @([IO.File]::ReadAllLines((Join-Path $root 'reports\sites\landing-tables.txt')) | ForEach-Object { [regex]::Match($_, '^\s*([A-Za-z][A-Za-z0-9_]*)\s*:').Groups[1].Value } | Where-Object { $_ })
    $sf = @(Get-MggPackFeed -PackTable $sitesTables -Collector $collectors)
    $firstVisit = ($sf | ForEach-Object { $i = $_; ($collectors | Where-Object { $_.Name -eq $i })[0].Header['shape'] }).IndexOf('visit')
    Check 'A4 a pack selects the feeds that fill its landing tables; sweeps come before visit feeds' ($sf -contains 'spo-sites' -and $sf -contains 'spo-site-web' -and $sf -contains 'graph-users' -and $firstVisit -gt 0 -and ($sf[0..($firstVisit - 1)] | ForEach-Object { $i = $_; ($collectors | Where-Object { $_.Name -eq $i })[0].Header['shape'] } | Where-Object { $_ -eq 'visit' }).Count -eq 0) ($sf -join ',')
    Check 'A4 a pack with no landing table selects no feed' (@(Get-MggPackFeed -PackTable @() -Collector $collectors).Count -eq 0)
    # ---- A4b the on/off rules of set-up
    $pl1 = Get-MggSetupFeedPlan -Row @([pscustomobject]@{ Name = 'a'; Enabled = $true; IsNew = $true }, [pscustomobject]@{ Name = 'b'; Enabled = $true; IsNew = $true }, [pscustomobject]@{ Name = 'c'; Enabled = $true; IsNew = $false }) -Needed 'a'
    Check 'A4b a feed set-up registered that no chosen pack needs is switched off and recorded; a needed one and a feed that was already there are left alone' (($pl1.Disable -join ',') -eq 'b' -and $pl1.Enable.Count -eq 0 -and ($pl1.Owned -join ',') -eq 'b')
    $pl2 = Get-MggSetupFeedPlan -Row @([pscustomobject]@{ Name = 'b'; Enabled = $false; IsNew = $false }, [pscustomobject]@{ Name = 'd'; Enabled = $true; IsNew = $false }, [pscustomobject]@{ Name = 'e'; Enabled = $false; IsNew = $false }, [pscustomobject]@{ Name = 'f'; Enabled = $false; IsNew = $false }) -Needed 'b', 'x' -Owned 'b', 'd', 'e'
    Check 'A4b a feed in the record that is needed now is switched on; one enabled by hand since leaves the record and stays on; one still off stays recorded; one set-up never switched off is not touched' (($pl2.Enable -join ',') -eq 'b' -and $pl2.Disable.Count -eq 0 -and ($pl2.Owned -join ',') -eq 'e')
    # ---- A5 a certificate: not exportable, RSA 2048 or better, signing, 2 years; the .cer holds no private key
    $before = @(Get-ChildItem Cert:\CurrentUser\My | ForEach-Object { $_.Thumbprint })
    $cerDir = Join-Path $tmp 'cer'
    $script:made.Add('')                       # placeholder so the finally below always has the list
    $new = New-MggSelfSignedCertificate -Subject $subject -CerFolder $cerDir -NamePrefix "mgg-$mark"
    $script:made.Add($new.Thumbprint)
    $cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$($new.Thumbprint)"
    Check 'A5 the certificate is in CurrentUser\My with a private key, RSA of at least 2048 bits, valid for two years, for digital signatures' ($cert.HasPrivateKey -and (RsaBits $cert) -ge 2048 -and ($cert.NotAfter - $cert.NotBefore).TotalDays -ge 725 -and ($cert.NotAfter - $cert.NotBefore).TotalDays -le 735 -and ($cert.Extensions | Where-Object { $_ -is [Security.Cryptography.X509Certificates.X509KeyUsageExtension] }).KeyUsages.HasFlag([Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature)) "$((RsaBits $cert))"
    $exportable = $true
    try { $null = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert).ExportParameters($true) } catch { $exportable = $false }
    $pfxOk = $true; try { $null = Export-PfxCertificate -Cert $cert -FilePath (Join-Path $tmp 'x.pfx') -Password (ConvertTo-SecureString 'x' -AsPlainText -Force) -ErrorAction Stop; $pfxOk = Test-Path (Join-Path $tmp 'x.pfx') } catch { $pfxOk = $false }
    Check 'A5 the private key cannot be exported (neither as parameters nor as a pfx)' (-not $exportable -and -not $pfxOk)
    $cerBytes = [IO.File]::ReadAllBytes($new.CerPath); $cerText = [Text.Encoding]::ASCII.GetString($cerBytes)
    $chk = [Security.Cryptography.X509Certificates.X509Certificate2]::new($new.CerPath)
    Check 'A5 the .cer file is the public part only: a certificate, no private key, same thumbprint, no key block in the bytes' (-not $chk.HasPrivateKey -and $chk.Thumbprint -eq $new.Thumbprint -and [Security.Cryptography.X509Certificates.X509Certificate2]::GetCertContentType($cerBytes) -eq 'Cert' -and $cerText -notmatch 'PRIVATE KEY' -and $cerBytes.Length -lt 2500 -and (Split-Path -Leaf $new.CerPath) -match "^mgg-$mark-[0-9a-f]{4}\.cer$")
    $chk.Dispose()
    $cand = @(Get-MggCertificateCandidate | Where-Object { $_.Thumbprint -eq $new.Thumbprint })
    Check 'A5 the list of candidates offers it with a handle that is not the thumbprint' ($cand.Count -eq 1 -and $cand[0].Id -match '^[0-9a-f]{12}$' -and $cand[0].Thumbprint -notlike "*$($cand[0].Id)*" -and $cand[0].Status -eq 'valid' -and $cand[0].Store -eq 'CurrentUser\My')
    $refused = $false; try { $null = New-MggSelfSignedCertificate -Subject 'CN=bad;name' -CerFolder $cerDir -NamePrefix x } catch { $refused = $true }
    Check 'A5 a subject with other characters than a plain name is refused' $refused

    # ---- A6 the sign-in test against the fake HTTP layer (module level)
    . $fakeHttp
    $scen = Join-Path $tmp 'scenario.json'; $flog = Join-Path $tmp 'fake.log'
    $env:MGG_FAKE_HTTP = $scen; $env:MGG_FAKE_LOG = $flog
    function Scenario($o) { [IO.File]::WriteAllText($scen, ($o | ConvertTo-Json -Depth 5), $utf8); if (Test-Path $flog) { Remove-Item $flog -Force } }
    $auth = @{ tenantId = $ids.tenant; clientId = $ids.client; thumbprint = $new.Thumbprint }
    function Rs($res, $api) { @($res | Where-Object { $_.api -eq $api })[0] }
    Scenario @{}
    $res = @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'graph', 'spo', 'powerbi', 'exo')
    Check 'A6 all well: token ok and read ok for Graph, SharePoint and Power BI; Exchange is skipped and says the module is missing (no call made)' ((Rs $res graph).ok -and (Rs $res graph).token -eq 'ok' -and (Rs $res graph).read -eq 'ok' -and (Rs $res spo).ok -and (Rs $res powerbi).ok -and (Rs $res exo).skipped -and -not (Rs $res exo).ok -and (Rs $res exo).message -match 'not installed' -and (Rs $res exo).kind -eq 'module-missing') ($res | ConvertTo-Json -Depth 4 -Compress)
    $log = @(Get-Content $flog)
    Check 'A6 the calls: three token requests (POST) and three reads (GET), the reads small ones on the right hosts, nothing else' (@($log | Where-Object { $_ -like 'TOKEN POST https://login.microsoftonline.com/*' }).Count -eq 3 -and @($log | Where-Object { $_ -like 'GET *' }).Count -eq 3 -and ($log -join "`n") -match 'GET https://graph\.microsoft\.com/v1\.0/organization\?\$select=id' -and ($log -join "`n") -match "GET https://$mark\.sharepoint\.com/_api/web\?\`$select=Id" -and ($log -join "`n") -match 'GET https://api\.powerbi\.com/v1\.0/myorg/admin/groups\?\$top=1' -and @($log | Where-Object { $_ -match '^(PUT|PATCH|DELETE|POST https://(graph|api))' }).Count -eq 0) ($log -join ' | ')
    $global:MggExoModule = 'present'
    $res = @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'exo')
    Check 'A6 Exchange with the module installed: skipped, ok, says that no call is made' ((Rs $res exo).ok -and (Rs $res exo).skipped -and (Rs $res exo).message -match 'no call is made')
    $global:MggExoModule = 'missing'
    Scenario @{ token = @{ graph = 'token request for connector graph failed: Response status code does not indicate success: 401. {"error":"invalid_client","error_description":"AADSTS700027: Client assertion contains an invalid signature. [Reason - The key was not found.]"}' } }
    $r = Rs @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'graph') graph
    Check 'A6 token refused, the certificate is not uploaded (AADSTS700027): says so in words with the usual cause, and does not try the read' ($r.token -eq 'failed' -and $r.read -eq 'not tried' -and $r.kind -eq 'certificate-not-uploaded' -and $r.cause -match 'uploaded' -and $r.detail -match 'AADSTS700027' -and -not (Get-Content $flog | Where-Object { $_ -like 'GET *' })) ($r | ConvertTo-Json -Compress)
    foreach ($case in @(@('AADSTS90002: Tenant ''x'' not found', 'wrong-tenant', 'tenant'), @('AADSTS700016: Application with identifier was not found in the directory', 'wrong-application', 'application'), @('AADSTS700024: Client assertion is not within its valid time range', 'clock-skew', 'clock'), @('The remote name could not be resolved: login.microsoftonline.com', 'network', 'firewall'))) {
        Scenario @{ token = @{ graph = $case[0] } }
        $r = Rs @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'graph') graph
        Check "A6 token refused: $($case[1]) is told apart, with its usual cause" ($r.kind -eq $case[1] -and $r.cause -match $case[2]) ($r | ConvertTo-Json -Compress)
    }
    Scenario @{ read = @{ graph = 403 } }
    $r = Rs @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'graph') graph
    Check 'A6 consent missing: the token works, the read is refused (403): says consent is not granted' ($r.token -eq 'ok' -and $r.read -eq 'failed' -and $r.status -eq 403 -and $r.kind -eq 'consent-missing' -and $r.cause -match 'consent') ($r | ConvertTo-Json -Compress)
    Scenario @{ read = @{ spo = 404 } }
    $r = Rs @(Invoke-MggSignInTest -Auth $auth -TenantName $mark -Connector 'spo') spo
    Check 'A6 SharePoint 404: points at the tenant name' ($r.kind -eq 'not-found' -and $r.cause -match 'name of the tenant')
    $bad = @{ tenantId = $ids.tenant; clientId = $ids.client; thumbprint = ('AB' * 20) }
    Scenario @{}
    $r = Rs @(Invoke-MggSignInTest -Auth $bad -TenantName $mark -Connector 'graph') graph
    Check 'A6 a certificate that is not on this machine: says so, before any network call' ($r.token -eq 'failed' -and $r.kind -eq 'certificate-missing' -and -not (Test-Path $flog))
    Scenario @{}

    # ============================================================ B. the console, started with no config at all
    $script:Port = 0; $script:Token = $null; $script:All = [System.Collections.Generic.List[string]]::new()
    $handler = [Net.Http.HttpClientHandler]::new(); $handler.UseProxy = $false
    $http = [Net.Http.HttpClient]::new($handler); $http.Timeout = [TimeSpan]::FromSeconds(120)
    function Call([string]$Method, [string]$Path, $Body = $null, [string]$Token = 'good', [hashtable]$Headers = @{}) {
        $req = [Net.Http.HttpRequestMessage]::new([Net.Http.HttpMethod]::new($Method), "http://127.0.0.1:$($script:Port)$Path")
        if ($Token -eq 'good') { $req.Headers.Add('X-Mgg-Token', $script:Token) } elseif ($Token -ne 'none') { $req.Headers.Add('X-Mgg-Token', $Token) }
        foreach ($k in $Headers.Keys) { $req.Headers.TryAddWithoutValidation($k, [string]$Headers[$k]) | Out-Null }
        if ($Method -eq 'POST') { $req.Content = [Net.Http.StringContent]::new($(if ($null -ne $Body) { ConvertTo-Json -InputObject $Body -Depth 10 -Compress } else { '{}' }), [Text.Encoding]::UTF8, 'application/json') }
        try {
            $resp = $http.SendAsync($req).GetAwaiter().GetResult()
            $txt = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            $script:All.Add($txt + "`n" + (($resp.Headers | ForEach-Object { "$($_.Key): $($_.Value -join ',')" }) -join "`n"))
            $j = $null; try { $j = $txt | ConvertFrom-MggJsonText -AsHashtable -Depth 30 } catch { }
            @{ Status = [int]$resp.StatusCode; Text = $txt; Json = $j }
        } catch { @{ Status = 0; Text = $_.Exception.Message; Json = $null } }
    }
    function Start-TestConsole([string]$Cfg, [string[]]$More = @(), [string]$Name = 'c') {
        $tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
        $o = Join-Path $tmp "$Name.out"; $er = Join-Path $tmp "$Name.err"
        $args1 = @('-NoProfile', '-File', "`"$consoleScript`"", '-ConfigPath', "`"$Cfg`"", '-Port', $port, '-NoBrowser') + $More
        $p = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $o -RedirectStandardError $er -ArgumentList $args1
        $script:procs.Add($p)
        $end = [datetime]::UtcNow.AddSeconds(40); $up = $false
        while ([datetime]::UtcNow -lt $end -and -not $p.HasExited) { try { $c = [Net.Sockets.TcpClient]::new('127.0.0.1', $port); $c.Dispose(); $up = $true; break } catch { Start-Sleep -Milliseconds 250 } }
        $script:Port = $port
        if ($up) { $pg = Call GET '/' $null 'none'; $script:Token = [regex]::Match($pg.Text, 'name="mgg-token" content="([0-9a-f]{64})"').Groups[1].Value }
        @{ Process = $p; Port = $port; Up = $up; Out = $o; Err = $er }
    }
    function Stop-TestConsole($c) { if ($c -and -not $c.Process.HasExited) { $c.Process.Kill(); $c.Process.WaitForExit(5000) | Out-Null } }
    function WaitFor([scriptblock]$Cond, [int]$Seconds = 60) { $end = [datetime]::UtcNow.AddSeconds($Seconds); while ([datetime]::UtcNow -lt $end) { if (& $Cond) { return $true }; Start-Sleep -Milliseconds 300 }; $false }

    $cfgDir = Join-Path $dep 'config'; $cfgPath = Join-Path $cfgDir 'mgg.json'                  # the folder does not exist, nor does the file
    $dataDir = Join-Path $tmp 'data'; $storeFile = Join-Path $dataDir 'mgg.db'
    $c1 = Start-TestConsole $cfgPath @('-TestHooks', '-HttpFake', "`"$fakeHttp`"", '-RunnerScript', "`"$stubRunner`"") 'c1'
    Check 'B1 a console starts with no config file at all (and no config folder), says it is in Set up mode, does not exit' ($c1.Up -and -not $c1.Process.HasExited -and ((Get-Content $c1.Out -Raw) -match 'SET UP mode') -and -not (Test-Path $cfgPath)) ((Get-Content $c1.Out -Raw -ErrorAction SilentlyContinue) + (Get-Content $c1.Err -Raw -ErrorAction SilentlyContinue))
    if (-not $c1.Up) { throw 'the console did not start' }
    $page = Call GET '/' $null 'none'
    Check 'B1 it serves the page, which has the Set up page, the throttling tab and no remote address' ($page.Status -eq 200 -and $page.Text -match 'buildWizard' -and $page.Text -match "viewBtn\('loads', 'Loads'\), viewBtn\('throttling', 'Throttling'\)" -and @([regex]::Matches($page.Text, '(?i)(https?:)?//[a-z0-9.-]+\.(com|net|org|io)\b') | Where-Object { $_.Value -notmatch 'www\.w3\.org' }).Count -eq 0)
    $w = Call GET '/api/wizard'
    Check 'B1 /api/wizard says: set up mode, step 1, nothing done yet, the config file does not exist' ($w.Json.setupMode -eq $true -and $w.Json.step -eq 1 -and -not $w.Json.configExists -and (@($w.Json.steps | Where-Object { $_.done }).Count -eq 0) -and $w.Json.links.entra -match '^https://entra\.microsoft\.com/') $w.Text
    # every other GET is refused, every other state-changing route is refused, with the token
    $gets = '/api/status', '/api/feeds', '/api/pipeline', '/api/pipeline/runs', '/api/pipeline/throttling', '/api/config', '/api/hosts', '/api/loads', '/api/items', '/api/setup', '/api/log', '/api/reports/refresh-kept'
    $badGet = @($gets | Where-Object { (Call GET $_).Status -ne 409 })
    Check 'B2 in Set up mode every other GET answers 409 (there is no store)' ($badGet.Count -eq 0) ($badGet -join ' ')
    $posts = @(@('/api/config', @{ key = 'runner.pollSeconds'; value = 30 }), @('/api/config/seal', @{ name = 'connectors.x.auth.password'; value = 'abc' }), @('/api/config/store/test', @{}), @('/api/hosts', @{ name = 'X'; enabled = $false }), @('/api/reports/identity/refresh-kept', @{}), @('/api/feeds/spo-sites', @{ enabled = $false }), @('/api/feeds/spo-sites/run', @{}), @('/api/feeds/spo-sites/requeue', @{ status = 'Failed' }), @('/api/feeds/spo-sites/resync', @{}), @('/api/feeds/spo-sites/settings', @{ settings = @{} }), @('/api/setup', @{ source = 'a'; propertyKey = 'b'; outputName = 'c' }), @('/api/setup/enable', @{ source = 'a'; propertyKey = 'b'; enabled = $true }), @('/api/runner/start', @{ mode = 'once' }), @('/api/runner/stop', @{}))
    $badPost = @($posts | Where-Object { (Call POST $_[0] $_[1]).Status -ne 409 } | ForEach-Object { $_[0] })
    Check 'B2 in Set up mode every state-changing route that is not a Set up route answers 409, with a good token, and nothing is written' ($badPost.Count -eq 0 -and -not (Test-Path $cfgPath) -and -not (Test-Path (Join-Path $dep 'store'))) ($badPost -join ' ')
    $r1 = Call POST '/api/wizard/machine' @{} 'none'; $r2 = Call POST '/api/wizard/machine' @{} 'wrong'; $r3 = Call POST '/api/wizard/tenant' @{ tenantId = $ids.tenant } 'none'
    $r4 = Call POST '/api/wizard/machine' @{} 'good' @{ Origin = 'http://evil.example' }
    Check 'B2 the Set up routes need the per-start token like every other route (none or a wrong one: 403), and an other Origin is refused' ($r1.Status -eq 403 -and $r2.Status -eq 403 -and $r3.Status -eq 403 -and $r4.Status -eq 403 -and -not (Test-Path (Join-Path $cfgDir 'mgg.setup-state.json')))
    $g = Call POST '/api/wizard/tenant' @{ tenantId = 'x' }; $dl = Call DELETE '/api/wizard'
    Check 'B2 only GET and POST are used' ($dl.Status -eq 405)

    # ---- B3 step 1: this machine
    $m = Call POST '/api/wizard/machine' @{}
    Check 'B3 step 1: PowerShell version, the driver, the store and log folders are checked; the host name is the one that will be registered' ($m.Status -eq 200 -and $m.Json.powershell.ok -eq $true -and $m.Json.driver.ok -eq $true -and $m.Json.storeFolder.ok -and $m.Json.logFolder.ok -and $m.Json.ok -eq $true -and $m.Json.hostName -eq [Environment]::MachineName -and $m.Json.driver.restoreCommand -eq 'pwsh -File .\tools\Restore-Dependencies.ps1' -and $m.Json.driver.restoreText -match 'api\.nuget\.org') $m.Text
    $w = Call GET '/api/wizard'
    Check 'B3 step 1 is done only after the server checked it; the state file was written next to the config' ($w.Json.steps[0].done -and (Test-Path (Join-Path $cfgDir 'mgg.setup-state.json')))
    $nf = Call POST '/api/wizard/finish' @{}; $rn = Call POST '/api/wizard/run' @{ maxItems = 50 }
    $skip = Call POST '/api/wizard/step' @{ step = 3 }
    Check 'B3 a later step cannot be opened before the earlier ones are done (409 names the step)' ($skip.Status -eq 409 -and $skip.Json.error -match 'Step 2')
    # ---- B4 step 2: tenant and application
    $bad = @(@{ tenantId = 'x'; clientId = $ids.client; tenantName = $mark }, @{ tenantId = $ids.tenant; clientId = 'not-a-guid'; tenantName = $mark }, @{ tenantId = $ids.tenant; clientId = $ids.client; tenantName = 'Bad Name' }, @{ tenantId = $ids.tenant; clientId = $ids.client }, @{ clientId = $ids.client }, @{ tenantId = $ids.tenant; clientId = $ids.client; tenantName = $mark; extra = 1 })
    $codes = @($bad | ForEach-Object { (Call POST '/api/wizard/tenant' $_).Status })
    Check 'B4 step 2: a tenant id that is neither GUID nor domain, an application id that is no GUID, a bad or missing SharePoint name, a missing tenant, an unknown field: 400 each' (($codes | Where-Object { $_ -ne 400 }).Count -eq 0) ($codes -join ',')
    $echo = Call POST '/api/wizard/tenant' @{ tenantId = 'secretvalue-zzz'; clientId = $ids.client; tenantName = $mark }
    Check 'B4 the error text of a refused value does not repeat the value' ($echo.Status -eq 400 -and $echo.Text -notmatch 'secretvalue')
    Check 'B4 step 2 is not done after refusals' (-not (Call GET '/api/wizard').Json.steps[1].done)
    $t = Call POST '/api/wizard/tenant' @{ tenantId = $ids.tenant; clientId = $ids.client; tenantName = $mark }
    $w = Call GET '/api/wizard'
    Check 'B4 a valid tenant and application are saved; the answers show them masked to their last four characters only' ($t.Status -eq 200 -and $w.Json.steps[1].done -and $w.Json.data.tenantId -eq ('********' + $ids.tenant.Substring($ids.tenant.Length - 4)) -and $w.Json.data.clientId -eq ('********' + $ids.client.Substring($ids.client.Length - 4)) -and $w.Json.data.tenantName -eq $mark) $w.Text
    $t2 = Call POST '/api/wizard/tenant' @{ tenantId = $ids.domain; clientId = $ids.client }
    Check 'B4 a domain is accepted for the tenant, and the SharePoint name already saved is kept' ($t2.Status -eq 200 -and $t2.Json.tenantName -eq $mark)
    $t3 = Call POST '/api/wizard/tenant' @{ tenantId = $ids.tenant }
    Check 'B4 a field left out keeps the saved value (the page only knows the masked ones)' ($t3.Status -eq 200 -and (Call GET '/api/wizard').Json.steps[1].done)

    # ---- B5 step 3: the certificate (made by this run, removed in the finally)
    $cl = Call GET '/api/wizard/certificates'
    Check 'B5 step 3 lists certificates that have a private key, with subject, valid to, store and a masked thumbprint (and a handle), never the whole thumbprint' ($cl.Status -eq 200 -and $cl.Json.certificates.Count -ge 0 -and $cl.Json.createStore -eq 'CurrentUser\My' -and $cl.Json.canCreate -and @($cl.Json.certificates | Where-Object { $_.thumbprint -notmatch '^\*{8}[0-9A-F]{4}$' }).Count -eq 0)
    $beforeSet = @(Get-ChildItem Cert:\CurrentUser\My | ForEach-Object { $_.Thumbprint })
    $mk = Call POST '/api/wizard/certificate' @{ mode = 'choose'; id = '0123456789ab' }
    $mk2 = Call POST '/api/wizard/certificate' @{ mode = 'other' }
    $mk3 = Call POST '/api/wizard/certificate' @{ mode = 'choose'; id = 'zz' }
    Check 'B5 choosing a certificate that is not on this machine, a bad id or an unknown mode is refused' ($mk.Status -eq 404 -and $mk2.Status -eq 400 -and $mk3.Status -eq 400)
    $cr = Call POST '/api/wizard/certificate' @{ mode = 'create' }
    $madeNow = @(Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -eq $subject -and $beforeSet -notcontains $_.Thumbprint })
    foreach ($x in $madeNow) { $script:made.Add($x.Thumbprint) }
    $cer = if ($cr.Json) { $cr.Json.cerPath } else { '' }
    Check 'B5 "create" makes one certificate named after the tenant in CurrentUser\My (not exportable, RSA 2048+), says where the .cer is, and shows the thumbprint masked' ($cr.Status -eq 200 -and $madeNow.Count -eq 1 -and $madeNow[0].HasPrivateKey -and (RsaBits $madeNow[0]) -ge 2048 -and $cr.Json.store -eq 'CurrentUser\My' -and $cr.Json.thumbprint -eq ('********' + $madeNow[0].Thumbprint.Substring(36)) -and $cer -like "$cfgDir\mgg-$mark-*.cer" -and (Test-Path $cer)) $cr.Text
    $cc = [Security.Cryptography.X509Certificates.X509Certificate2]::new($cer); $ccBytes = [IO.File]::ReadAllBytes($cer)
    Check 'B5 the file the console wrote holds the public part only (no private key, a plain certificate)' (-not $cc.HasPrivateKey -and $cc.Thumbprint -eq $madeNow[0].Thumbprint -and [Security.Cryptography.X509Certificates.X509Certificate2]::GetCertContentType($ccBytes) -eq 'Cert' -and [Text.Encoding]::ASCII.GetString($ccBytes) -notmatch 'PRIVATE KEY')
    $cc.Dispose()
    $w = Call GET '/api/wizard'
    Check 'B5 step 3 is done: the certificate check (store, private key, days left) is shown, masked' ($w.Json.steps[2].done -and $w.Json.data.certificate.found -and $w.Json.data.certificate.hasPrivateKey -and $w.Json.data.certificate.daysLeft -gt 700 -and $w.Json.data.certSource -eq 'created' -and $w.Json.data.certificate.thumbprint -match '^\*{8}[0-9A-F]{4}$')
    $cl = Call GET '/api/wizard/certificates'
    $listed = @($cl.Json.certificates | Where-Object { $_.selected })
    $ch = Call POST '/api/wizard/certificate' @{ mode = 'choose'; id = $listed[0].id; export = $true }
    Check 'B5 the created certificate is in the list, selected; choosing it (with its public part saved again) works' ($listed.Count -eq 1 -and $ch.Status -eq 200 -and $ch.Json.cerPath -like "$cfgDir\mgg-$mark-*.cer" -and -not [Security.Cryptography.X509Certificates.X509Certificate2]::new($ch.Json.cerPath).HasPrivateKey) $ch.Text

    # ---- B6 step 4: what to collect
    $pk = Call GET '/api/wizard/packs'
    $names = @($pk.Json.packs | ForEach-Object { $_.name })
    Check 'B6 step 4 lists the report packs with one line each, their feeds and APIs; home is always installed' ($pk.Status -eq 200 -and $names -contains 'sites' -and $names -contains 'identity' -and $names -contains 'mailboxes' -and @($pk.Json.packs | Where-Object { -not $_.text }).Count -eq 0 -and (@($pk.Json.packs | Where-Object { $_.name -eq 'home' })[0].alwaysInstalled) -and (@($pk.Json.packs | Where-Object { $_.name -eq 'mailboxes' })[0].needsExchange))
    $b1 = Call POST '/api/wizard/packs' @{ packs = @() }; $b2 = Call POST '/api/wizard/packs' @{ packs = @('nope') }; $b3 = Call POST '/api/wizard/packs' @{ packs = 'sites' }; $b4 = Call POST '/api/wizard/packs' @{ packs = @('..\x') }
    Check 'B6 no pack, an unknown pack, a pack list that is no list and a path as pack name are refused' ($b1.Status -eq 400 -and $b2.Status -eq 400 -and $b3.Status -eq 400 -and $b4.Status -eq 400)
    $pr = Call POST '/api/wizard/packs' @{ packs = @('sites', 'mailboxes') }
    $w = Call GET '/api/wizard'
    $pl = $w.Json.plan.permissions
    function P2($n) { @($pl | Where-Object { $_.permission -eq $n })[0] }
    Check 'B6 picking packs selects their feeds (landing-tables.txt against the collector headers) and shows the permissions grouped by API' ($pr.Status -eq 200 -and $pr.Json.feeds -contains 'spo-sites' -and $pr.Json.feeds -contains 'exo-mailboxes' -and $pr.Json.feeds -contains 'spo-site-web' -and $w.Json.steps[3].done -and (($w.Json.plan.apis -join ',') -eq 'graph,spo,exo') -and (P2 'Sites.Read.All').readOnly -and -not (P2 'Sites.FullControl.All').readOnly -and (P2 'Sites.FullControl.All').reason -match 'Broader' -and (P2 'Exchange.ManageAsApp').feeds -contains 'exo-mailboxes') $w.Text.Substring(0, [math]::Min(600, $w.Text.Length))
    $dupe = @($pl | Group-Object { "$($_.api)|$($_.permission)" } | Where-Object { $_.Count -gt 1 })
    Check 'B6 each permission is listed once per API' ($dupe.Count -eq 0)

    # ---- B7 step 5: the one sign-in test (against the fake layer), only when asked
    Check 'B7 nothing was sent before the button: the fake network log does not exist' (-not (Test-Path $flog))
    Scenario @{ token = @{ spo = 'token request for connector spo failed: AADSTS700027: the key was not found' }; read = @{ graph = 200 } }
    $s1 = Call POST '/api/wizard/signin' @{}
    $res = $s1.Json.results
    function RC($api) { @($res | Where-Object { $_.api -eq $api })[0] }
    Check 'B7 token refused for SharePoint: told in words (certificate not uploaded yet); Graph is fine; Exchange is skipped (the module is not installed here)' ($s1.Status -eq 200 -and (RC graph).ok -and (RC spo).token -eq 'failed' -and (RC spo).kind -eq 'certificate-not-uploaded' -and (RC spo).cause -match 'uploaded' -and (RC exo).skipped) $s1.Text
    $w = Call GET '/api/wizard'
    Check 'B7 step 5 is not done while a service fails' (-not $w.Json.steps[4].done -and (Call POST '/api/wizard/step' @{ step = 6 }).Status -eq 409)
    Scenario @{ read = @{ graph = 403; spo = 403 } }
    $s2 = Call POST '/api/wizard/signin' @{}; $res = $s2.Json.results
    Check 'B7 consent missing: the token works and the read is refused (403): "consent" in the cause' ((RC graph).token -eq 'ok' -and (RC graph).kind -eq 'consent-missing' -and (RC graph).cause -match 'consent' -and (RC spo).kind -eq 'consent-missing')
    $s3 = Call POST '/api/wizard/signin/skip' @{ skip = $true }
    Check 'B7 the operator may go on without a passing test, explicitly' ($s3.Status -eq 200 -and (Call GET '/api/wizard').Json.steps[4].done)
    $null = Call POST '/api/wizard/signin/skip' @{ skip = $false }
    Scenario @{}
    $s4 = Call POST '/api/wizard/signin' @{}; $res = $s4.Json.results
    Check 'B7 all well: token ok and read ok for Graph and SharePoint, Exchange skipped; step 5 is done' ($s4.Status -eq 200 -and $s4.Json.ok -and (RC graph).read -eq 'ok' -and (RC spo).read -eq 'ok' -and (Call GET '/api/wizard').Json.steps[4].done)
    $log = @(Get-Content $flog)
    Check 'B7 the test sent only token requests and small GET reads, on the allowed hosts, and no read for Exchange' (@($log | Where-Object { $_ -notmatch '^(TOKEN POST https://login\.microsoftonline\.com/|GET https://(graph\.microsoft\.com|[a-z0-9-]+\.sharepoint\.com)/)' }).Count -eq 0 -and @($log | Where-Object { $_ -match 'exchange|outlook' }).Count -eq 0) ($log -join ' | ')
    $wl = (Call GET '/api/wizard').Json.data.signInLast
    Check 'B7 the answer of the last test is kept for a reload of the page (in memory, not in the state file)' ($wl.ok -and @($wl.results).Count -eq 3 -and -not ([IO.File]::ReadAllText((Join-Path $cfgDir 'mgg.setup-state.json')) -match 'consent|cause|message'))
    # ---- B8 step 6 store, step 7 pace
    New-Item -ItemType File -Force -Path (Join-Path $tmp 'afile.txt') | Out-Null
    $sb = @(@{ path = (Join-Path $tmp 'afile.txt\mgg.db') }, @{ path = $tmp }, @{ path = '\\server\share\mgg.db' }, @{ path = 'a|b.db' }, @{ providerName = 'sqlite'; providerPath = 'x.psm1' }, @{ providerName = 'mystore'; providerPath = 'nowhere\x.psm1' }, @{ providerName = 'mystore'; providerPath = 'x.txt' })
    $codes = @($sb | ForEach-Object { (Call POST '/api/wizard/store' $_).Status })
    Check 'B8 step 6: a path under a file, a folder, a network share, odd characters, provider named sqlite, a provider file that does not exist or is no .psm1: 400 each' (($codes | Where-Object { $_ -ne 400 }).Count -eq 0) ($codes -join ',')
    Check 'B8 step 6 is not done after refusals' (-not (Call GET '/api/wizard').Json.steps[5].done)
    $s6 = Call POST '/api/wizard/store' @{ path = $storeFile }
    Check 'B8 step 6: a path in a folder that can be written is accepted (the folder is made), the default is shown' ($s6.Status -eq 200 -and $s6.Json.provider -eq 'sqlite' -and (Test-Path $dataDir) -and (Call GET '/api/wizard').Json.steps[5].done -and (Call GET '/api/wizard').Json.data.defaultStorePath -eq (Join-Path $dep 'store\mgg.db'))
    $pw = @(@{ profile = 'turbo' }, @{ profile = 'gentle'; adaptive = 'yes' }, @{ profile = 'gentle'; x = 1 }, @{})
    $codes = @($pw | ForEach-Object { (Call POST '/api/wizard/pace' $_).Status })
    $pw0 = (Call GET '/api/wizard').Json
    Check 'B8 step 7: balanced is preselected, adaptive is off; an unknown profile, a non-boolean, an unknown field: 400' (($codes | Where-Object { $_ -ne 400 }).Count -eq 0 -and $pw0.data.profile -eq 'balanced' -and $pw0.data.adaptive -eq $false -and @($pw0.paceChoices).Count -eq 3 -and (@($pw0.paceChoices | ForEach-Object { $_.name }) -join ',') -eq 'gentle,balanced,aggressive' -and $pw0.adaptiveWarning -match 'other applications of the same tenant')
    $pa = Call POST '/api/wizard/pace' @{ profile = 'gentle'; adaptive = $true }
    Check 'B8 step 7: a choice is saved' ($pa.Status -eq 200 -and (Call GET '/api/wizard').Json.data.profile -eq 'gentle' -and (Call GET '/api/wizard').Json.data.adaptive -eq $true)
    $null = Call POST '/api/wizard/pace' @{ profile = 'balanced'; adaptive = $false }
    # ---- B9 a reload (and a restart of the console) comes back to the same step: the state is on the server
    $st = Call POST '/api/wizard/step' @{ step = 6 }
    $stateText = [IO.File]::ReadAllText((Join-Path $cfgDir 'mgg.setup-state.json'))
    Check 'B9 the progress is kept in a small state file next to the config; it holds no password, secret, token, sealed text or private key' ($st.Status -eq 200 -and $stateText -match '"step":\s*6' -and $stateText -notmatch '(?i)password|secret|token|mggseal|PRIVATE KEY|pfx' -and $stateText.Length -lt 3000)
    Stop-TestConsole $c1
    $c2 = Start-TestConsole $cfgPath @('-TestHooks', '-HttpFake', "`"$fakeHttp`"", '-RunnerScript', "`"$stubRunner`"") 'c2'
    $w = Call GET '/api/wizard'
    Check 'B9 after the console is started again the page comes back to step 6 with the choices (ids masked): tenant, certificate, packs, store' ($w.Json.step -eq 6 -and $w.Json.data.tenantName -eq $mark -and $w.Json.data.tenantId -match '^\*{8}' -and $w.Json.data.certificate.found -and ($w.Json.data.packs -join ',') -eq 'sites,mailboxes' -and $w.Json.data.storePath -eq $storeFile -and $w.Json.steps[0].done) $w.Text.Substring(0, [math]::Min(500, $w.Text.Length))
    Check 'B3 writing the config or running before the steps are done is refused (409, names the step); nothing was written' ($nf.Status -eq 409 -and $nf.Json.error -match 'Step 2' -and $rn.Status -eq 409 -and -not (Test-Path $cfgPath))

    # ---- B10 step 8: the config is written, atomically, validated by the engine's own checks, and Invoke-Mgg -List works on it
    $null = Call POST '/api/wizard/step' @{ step = 8 }
    $wtmp = $false
    $fin = Call POST '/api/wizard/finish' @{}
    $cfgJson = if (Test-Path $cfgPath) { [IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json -AsHashtable -Depth 20 } else { $null }
    $thumbNow = $madeNow[0].Thumbprint
    Check 'B10 the config is written (the first one: no backup), by the console that had none, with the tenant, the sign-in, the store, the pace and the connectors' ($fin.Status -eq 200 -and $fin.Json.firstConfig -and -not $fin.Json.backup -and $cfgJson.tenantName -eq $mark -and $cfgJson.auth.tenantId -eq $ids.tenant -and $cfgJson.auth.clientId -eq $ids.client -and $cfgJson.auth.thumbprint -eq $thumbNow -and $cfgJson.database -eq $storeFile -and $cfgJson.store.provider -eq 'sqlite' -and $cfgJson.connectors.graph.profile -eq 'balanced' -and $cfgJson.connectors.spo.pacing -eq 'fixed' -and $cfgJson.userAgent -match '^NONISV\|' -and $cfgJson.exo.organization -eq "$mark.onmicrosoft.com" -and $cfgJson.allowPlainSecrets -eq $false) $fin.Text
    Check 'B10 no secret, password, sealed text or private key is in the config; the response does not hold the ids or the thumbprint in full' (([IO.File]::ReadAllText($cfgPath) -replace 'allowPlainSecrets', '') -notmatch '(?i)password|secret|mggseal|PRIVATE KEY|pfx' -and -not ($fin.Text -match [regex]::Escape($ids.tenant)) -and -not ($fin.Text -match [regex]::Escape($thumbNow)))
    Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
    $validated = $true; try { Initialize-MggHttp -Config $cfgJson } catch { $validated = $false }
    $sc = $null; try { $sc = Resolve-MggStoreConfig -Config $cfgJson -ConfigDir $cfgDir -RepoDir $dep } catch { $sc = $null }
    Check 'B10 the written config passes the engine''s own validation (Initialize-MggHttp, Resolve-MggStoreConfig)' ($validated -and $sc -and $sc.Provider -eq 'sqlite')
    $lst = & $pwsh -NoProfile -File (Join-Path $dep 'src\Invoke-Mgg.ps1') -ConfigPath $cfgPath -List 2>&1 | Out-String
    Check 'B10 src\Invoke-Mgg.ps1 -List works on it (exit 0)' ($LASTEXITCODE -eq 0 -and $lst -match 'Feeds') "$LASTEXITCODE $lst"
    $tmpLeft = @(Get-ChildItem $cfgDir -Filter 'mgg.json.tmp-*')
    Check 'B10 no temporary file is left next to the config' ($tmpLeft.Count -eq 0)
    $stt = Call GET '/api/status'; $wz = Call GET '/api/wizard'
    Check 'B10 the console leaves Set up mode without a restart: the other pages answer now, the store is open and the scheduler is not running' ($stt.Status -eq 200 -and $stt.Json.tenantName -eq $mark -and $wz.Json.setupMode -eq $false -and (Call GET '/api/pipeline').Status -eq 200 -and (Call GET '/api/config').Status -eq 200)
    $ok = WaitFor { $i = Call GET '/api/wizard/install'; $i.Json.done } 120
    $inst = (Call GET '/api/wizard/install').Json
    Check 'B10 the chosen packs and the home pack were installed in the store (one child process each), without a failure' ($ok -and @($inst.results | ForEach-Object { $_.pack }) -join ',' -eq 'sites,mailboxes,home' -and $inst.failed -eq 0) ($inst | ConvertTo-Json -Depth 4 -Compress)
    $s = Open-MggStore -Path $storeFile -DriverPath $driver
    try { $views = @(Get-MggTableList -Store $s | Where-Object { $_.Type -eq 'view' } | ForEach-Object { $_.Name }) } finally { Close-MggStore -Store $s }
    Check 'B10 the views of the packs are in the store' (($views | Where-Object { $_ -like 'Site_*' }).Count -gt 0 -and ($views | Where-Object { $_ -like 'Mailbox_*' }).Count -gt 0 -and $views -contains 'Mgg_Action') ($views.Count)
    # ---- B10b the feeds: the ones the chosen packs need are on, the others are off (and recorded as set-up's own)
    function PackFeeds([string[]]$Pack) {
        $t = @(foreach ($p in $Pack) { [IO.File]::ReadAllLines((Join-Path $root "reports\$p\landing-tables.txt")) | ForEach-Object { [regex]::Match($_, '^\s*([A-Za-z][A-Za-z0-9_]*)\s*:').Groups[1].Value } | Where-Object { $_ } })
        @(Get-MggPackFeed -PackTable $t -Collector $collectors)
    }
    function FeedState { $s = Open-MggStore -Path $storeFile -DriverPath $driver; try { $h = @{}; foreach ($f in @(Get-MggFeed -Store $s)) { $h[[string]$f.Name] = ([int]$f.Enabled -ne 0) }; $m = [string](Get-MggMeta -Store $s -Key 'SetupFeedsOff'); @{ Enabled = $h; Record = @($m -split ',' | Where-Object { $_ }) } } finally { Close-MggStore -Store $s } }
    $need1 = @(PackFeeds 'sites', 'mailboxes'); $fs1 = FeedState
    $on1 = @($fs1.Enabled.Keys | Where-Object { $fs1.Enabled[$_] } | Sort-Object); $off1 = @($fs1.Enabled.Keys | Where-Object { -not $fs1.Enabled[$_] } | Sort-Object)
    Check 'B10b first set-up: every collector is registered; exactly the feeds of the chosen packs are on, all others are off' ($fs1.Enabled.Count -eq $collectors.Count -and $need1.Count -gt 5 -and (($on1 | Sort-Object) -join ',') -eq (($need1 | Sort-Object) -join ',') -and $off1.Count -eq ($collectors.Count - $need1.Count) -and $off1.Count -gt 5) "on=$($on1 -join ',') need=$($need1 -join ',')"
    Check 'B10b the feeds set-up switched off are recorded, and the answer names them' ((($fs1.Record | Sort-Object) -join ',') -eq (($off1 | Sort-Object) -join ',') -and @($fin.Json.feedsSwitchedOff).Count -eq $off1.Count)
    $need2 = @(PackFeeds 'sites', 'mailboxes', 'identity')
    $idOnly = @($need2 | Where-Object { $need1 -notcontains $_ })
    $handA = @($off1 | Where-Object { $need2 -notcontains $_ })[0]; $handB = @($off1 | Where-Object { $need2 -notcontains $_ })[1]
    $feedsPage = Call GET '/api/feeds'
    $fa = @($feedsPage.Json.feeds | Where-Object { $_.name -eq $handA })[0]; $fid = @($feedsPage.Json.feeds | Where-Object { $_.name -eq $idOnly[0] })[0]
    Check 'B10b the Feeds page says "not needed by an installed pack" for a feed set-up switched off, with the pack(s) that would need it' ($fa.enabled -eq $false -and $fa.state -eq 'disabled' -and $fa.offReason -eq 'not needed by an installed pack' -and $idOnly.Count -gt 0 -and $fid.offReason -eq 'not needed by an installed pack' -and @($fid.neededByPacks) -contains 'identity') ($fa | ConvertTo-Json -Compress -Depth 3)
    $enA = Call POST "/api/feeds/$handA" @{ enabled = $true }                          # one feed is enabled by hand in the console ...
    $sx = Open-MggStore -Path $storeFile -DriverPath $driver; try { Set-MggFeed -Store $sx -Name $handB -Enabled $true } finally { Close-MggStore -Store $sx }       # ... another one outside it
    $fa2 = @((Call GET '/api/feeds').Json.feeds | Where-Object { $_.name -eq $handA })[0]
    Check 'B10b a feed enabled by hand shows no "off" note any more' ($enA.Status -eq 200 -and $fa2.enabled -and -not $fa2.offReason)
    # the second set-up with more packs (the console is stopped and started on that config below; the choice is made there)

    # the first collection: only after the config, with the chosen feeds in order and a small item limit
    $run = Call POST '/api/wizard/run' @{ maxItems = 5000 }; $run0 = Call POST '/api/wizard/run' @{ maxItems = 0 }
    $run1 = Call POST '/api/wizard/run' @{ maxItems = 25 }
    $okr = WaitFor { Test-Path (Join-Path $tmp 'runner-args.txt') } 180      # a child pwsh that starts on an overloaded machine can need far more than 20 s
    $ra = if ($okr) { [IO.File]::ReadAllText((Join-Path $tmp 'runner-args.txt')) } else { '' }
    Check 'B10 "Run the first collection now": the item limit is checked (1 to 1000); the runner is started with -Feed (the chosen feeds, sweeps first) and -MaxItems' ($run.Status -eq 400 -and $run0.Status -eq 400 -and $run1.Status -eq 200 -and $ra -match '\|25\|' -and $ra -match [regex]::Escape($cfgPath) -and $ra.Split('|')[1].Split(',').IndexOf('spo-sites') -ge 0 -and $ra.Split('|')[1].Split(',').IndexOf('spo-sites') -lt $ra.Split('|')[1].Split(',').IndexOf('spo-site-web')) ("limit 5000 -> $($run.Status), 0 -> $($run0.Status), 25 -> $($run1.Status) $($run1.Text); runner-args file seen: $okr; its text: [$ra]")

    # ---- B11 the Throttling tab: one request, grouped over the Http_* views
    $s = Open-MggStore -Path $storeFile -DriverPath $driver
    try {
        $t0 = [datetime]::UtcNow.AddMinutes(-12)
        function MRow([hashtable]$o) { $d = [ordered]@{ Requests = 0; Ok2xx = 0; Denied = 0; NotFound = 0; Status429 = 0; Status503504 = 0; Other5xx = 0; OtherStatus = 0; NetErrors = 0; Throttled = 0; ToldWaitSec = 0; WaitCooldownSec = 0; WaitBackoffSec = 0; WaitPacingSec = 0; BytesIn = 0; LatencySumMs = 0; LatencyMaxMs = 0; LatB1 = 0; LatB2 = 0; LatB3 = 0; LatB4 = 0; LatB5 = 0; LatB6 = 0; LatB7 = 0; LatB8 = 0; Warnings = 0 }; foreach ($k in $o.Keys) { $d[$k] = $o[$k] }; [pscustomobject]$d }
        $mrows = @(0..11 | ForEach-Object { $mn = $t0.AddMinutes($_); MRow @{ MinuteUtc = $mn.ToString("yyyy-MM-dd'T'HH:mm:00'Z'"); Connector = 'graph'; ApiHost = 'graph.microsoft.com'; Feed = 'graph-users'; LoadId = 1; Requests = 20; Ok2xx = 20; Throttled = 0; WaitPacingSec = 1.5; LatencySumMs = 4000; LatencyMaxMs = 400; LatB1 = 10; LatB2 = 10 } })
        $mrows += MRow @{ MinuteUtc = [datetime]::UtcNow.AddMinutes(-3).ToString("yyyy-MM-dd'T'HH:mm:00'Z'"); Connector = 'spo'; ApiHost = 'contoso.sharepoint.com'; Feed = 'spo-site-web'; LoadId = 2; Requests = 10; Ok2xx = 8; Status429 = 2; Throttled = 2; ToldWaitSec = 30; WaitCooldownSec = 30; LatencySumMs = 2000; LatencyMaxMs = 300; LatB1 = 10; ThrottleScope = 'Tenant_Application/ReadWrite ResourceUnitLimitExceeded' }
        $null = Write-MggHttpMinute -Store $s -Rows $mrows
        Set-MggMeta -Store $s -Key 'Pace:spo' -Value "400;$([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))"
    } finally { Close-MggStore -Store $s }
    $th = Call GET '/api/pipeline/throttling'
    $gr = @($th.Json.connectors | Where-Object { $_.connector -eq 'graph' })[0]; $sp = @($th.Json.connectors | Where-Object { $_.connector -eq 'spo' })[0]; $pb = @($th.Json.connectors | Where-Object { $_.connector -eq 'powerbi' })[0]
    Check 'B11 Throttling: per connector the calls a minute now and in 24 h (per active minute and peak), share refused, share of run time waiting, headroom, profile, pacing' ($th.Status -eq 200 -and $th.Json.available -and $gr.calls24 -eq 240 -and $gr.callsPerActiveMinute24 -eq 20 -and $gr.peakPerMinute24 -eq 20 -and $gr.callsPerMinuteNow -gt 0 -and $gr.shareRefused -eq 0 -and $gr.waitedSec24 -eq 18 -and [math]::Abs($gr.shareWaiting - (18 / (18 + 48))) -lt 0.001 -and $gr.safeCallsPerMinute -eq 20 -and $gr.profile -match 'balanced' -and $gr.pacing -match 'fixed' -and @($gr.spark).Count -eq 24 -and $sp.refused24 -eq 2 -and [math]::Abs($sp.shareRefused - 0.2) -lt 0.001 -and $pb.calls24 -eq 0) $th.Text.Substring(0, [math]::Min(900, $th.Text.Length))
    Check 'B11 Throttling: the learned gap of adaptive pacing, the last refusals, no secret' ($sp.learnedGap.ms -eq 400 -and @($th.Json.events).Count -eq 1 -and $th.Json.events[0].connector -eq 'spo' -and $th.Json.events[0].feed -eq 'spo-site-web' -and $th.Json.events[0].scope -match 'Tenant_Application' -and $th.Json.events[0].toldWaitSec -eq 30)
    Check 'B11 Throttling: the three engine dashboards are found; with no grafana.baseUrl there are no links' (@($th.Json.dashboards).Count -eq 3 -and -not $th.Json.baseUrlSet -and @($th.Json.dashboards | Where-Object { $_.url }).Count -eq 0)
    $gp = Call POST '/api/config' @{ key = 'grafana.baseUrl'; value = 'http://grafana.local:3000' }
    $th = Call GET '/api/pipeline/throttling'
    Check 'B11 Throttling: with grafana.baseUrl set the dashboards have links (<baseUrl>/d/<uid>)' ($gp.Status -eq 200 -and $th.Json.baseUrlSet -and @($th.Json.dashboards | Where-Object { $_.url -match '^http://grafana\.local:3000/d/[A-Za-z0-9_-]+$' }).Count -eq 3)

    # ---- B12 Set up opened again on a working config: needs a confirmation, keeps a backup, never replaces the tenant name or the store
    Stop-TestConsole $c2
    $c3 = Start-TestConsole $cfgPath @('-TestHooks', '-HttpFake', "`"$fakeHttp`"") 'c3'
    $w = Call GET '/api/wizard'
    Check 'B12 a console started on that config is not in Set up mode; Set up opened again starts from the config (ids masked)' ($c3.Up -and $w.Json.setupMode -eq $false -and $w.Json.data.tenantName -eq $mark -and $w.Json.data.tenantId -match '^\*{8}' -and (Call GET '/api/status').Status -eq 200)
    $null = Call POST '/api/wizard/machine' @{}
    $sg = Call GET '/api/wizard'
    $again = Call POST '/api/wizard/finish' @{}
    Check 'B12 writing again without a confirmation is refused (409) and changes nothing' ($again.Status -eq 409 -and $again.Json.error -match 'Confirm')
    $null = Call POST '/api/wizard/packs' @{ packs = @('identity') }
    $null = Call POST '/api/wizard/signin/skip' @{ skip = $true }
    $null = Call POST '/api/wizard/pace' @{ profile = 'aggressive'; adaptive = $false }
    $textBefore = [IO.File]::ReadAllText($cfgPath)
    $again = Call POST '/api/wizard/finish' @{ confirm = $true }
    $cj = [IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json -AsHashtable -Depth 20
    Check 'B12 with the confirmation it writes, keeps a backup, changes the pace of the connectors, keeps the tenant name, the store, the grafana address and the keys it does not know' ($again.Status -eq 200 -and -not $again.Json.firstConfig -and $again.Json.backup -match '^mgg\.json\.\d{8}-\d{6}-\d{3}.*\.bak$' -and (Test-Path (Join-Path $cfgDir $again.Json.backup)) -and [IO.File]::ReadAllText((Join-Path $cfgDir $again.Json.backup)) -eq $textBefore -and $cj.connectors.graph.profile -eq 'aggressive' -and $cj.tenantName -eq $mark -and $cj.database -eq $storeFile -and $cj.grafana.baseUrl -eq 'http://grafana.local:3000') ($again.Text)
    $fs2 = FeedState
    Check 'B12b second set-up with one more pack (sites and mailboxes are installed): the feeds the new pack needs are switched on, set-up''s record shrinks to what is still off' (@($idOnly | Where-Object { -not $fs2.Enabled[$_] }).Count -eq 0 -and @($need2 | Where-Object { -not $fs2.Enabled[$_] }).Count -eq 0 -and @($again.Json.feedsSwitchedOn).Count -eq $idOnly.Count -and @($fs2.Record | Where-Object { $idOnly -contains $_ }).Count -eq 0) "on=$(@($fs2.Enabled.Keys | Where-Object { $fs2.Enabled[$_] }) -join ',') record=$($fs2.Record -join ',')"
    Check 'B12b a feed enabled by hand stays on (one enabled in the console, one directly in the store), and no feed that was not needed is switched on' ($fs2.Enabled[$handA] -and $fs2.Enabled[$handB] -and $fs2.Record -notcontains $handB -and @($fs2.Enabled.Keys | Where-Object { $fs2.Enabled[$_] -and $need2 -notcontains $_ -and $_ -ne $handA -and $_ -ne $handB }).Count -eq 0)
    Check 'B12b the feeds still off are still recorded as set-up''s own' (@($fs2.Record).Count -eq @($fs2.Enabled.Keys | Where-Object { -not $fs2.Enabled[$_] }).Count -and @($fs2.Record).Count -gt 3)
    Stop-TestConsole $c3

    # ---- B13 step 1 without the driver: the restore command, and the restore script on request (a stub here: the real one downloads)
    $dep2 = Join-Path $tmp 'deploy2'
    New-Item -ItemType Directory -Force -Path $dep2 | Out-Null
    foreach ($d in 'src', 'collectors', 'reports', 'tools', 'setups') { Copy-Item -LiteralPath (Join-Path $root $d) -Destination (Join-Path $dep2 $d) -Recurse }
    $consoleScript = Join-Path $dep2 'src\Start-MggConsole.ps1'                          # a copy of the product without lib\sqlite
    $stubRestore2 = Join-Path $tmp 'stub-restore2.ps1'
    [IO.File]::WriteAllText($stubRestore2, "New-Item -ItemType Directory -Force -Path (Join-Path '$dep2' 'lib\sqlite') | Out-Null`nCopy-Item -Path '$driver\*' -Destination (Join-Path '$dep2' 'lib\sqlite') -Recurse -Force`nWrite-Host 'restored (stub)'`n", $utf8)
    $c4 = Start-TestConsole (Join-Path $dep2 'config\mgg.json') @('-TestHooks', '-RestoreScript', "`"$stubRestore2`"") 'c4'
    $m = Call POST '/api/wizard/machine' @{}
    Check 'B13 without the SQLite driver the check fails with the exact restore command, says what it downloads and from where, and offers the restore script' ($c4.Up -and $m.Json.driver.ok -eq $false -and $m.Json.ok -eq $false -and $m.Json.driver.restoreAvailable -and $m.Json.driver.restoreCommand -eq 'pwsh -File .\tools\Restore-Dependencies.ps1' -and $m.Json.driver.restoreText -match 'nuget' -and -not (Call GET '/api/wizard').Json.steps[0].done)
    $r0 = Call POST '/api/wizard/restore' @{}; $r1 = Call POST '/api/wizard/restore' @{ confirm = $true; x = 1 }
    Check 'B13 the restore needs an explicit confirmation (409) and takes nothing else (400)' ($r0.Status -eq 409 -and $r1.Status -eq 400)
    $r2 = Call POST '/api/wizard/restore' @{ confirm = $true }
    $done = WaitFor { $s = Call GET '/api/wizard/restore'; $s.Json -and -not $s.Json.running -and $s.Json.last } 60
    $rs = (Call GET '/api/wizard/restore').Json
    $m2 = Call POST '/api/wizard/machine' @{}
    Check 'B13 the restore runs as a child process; afterwards Re-check passes' ($r2.Status -eq 200 -and $done -and $rs.last.ok -and $rs.driverPresent -and $m2.Json.driver.ok -and $m2.Json.ok -and (Call GET '/api/wizard').Json.steps[0].done)
    Stop-TestConsole $c4

    # ============================================================ C. nothing leaked
    $secrets = @($ids.tenant, $ids.client, $thumbNow, $thumbNow.ToLowerInvariant())
    $leak = @($secrets | Where-Object { $s0 = $_; @($script:All | Where-Object { $_.Contains($s0) }).Count -gt 0 })
    $logs = ((Get-Content $c1.Out, $c2.Out, $c3.Out, $c4.Out -Raw -ErrorAction SilentlyContinue) -join "`n") + ((Get-ChildItem (Join-Path $dep 'logs') -Filter *.log -ErrorAction SilentlyContinue | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n") + ((Get-Content $c1.Err, $c2.Err, $c3.Err -Raw -ErrorAction SilentlyContinue) -join "`n")
    $logLeak = @($secrets | Where-Object { $logs.Contains($_) })
    Check 'C1 no answer of the console holds the full tenant id, application id or thumbprint (every answer of this test was searched)' ($leak.Count -eq 0 -and $script:All.Count -gt 60) ("leaked: $($leak -join ',') of $($script:All.Count) answers")
    Check 'C1 neither the console output nor the log file holds them, and the log says what Set up did (one line per action)' ($logLeak.Count -eq 0 -and $logs -match 'INFO console setup step=1 action=machine-check' -and $logs -match 'action=certificate-created' -and $logs -match 'action=sign-in-test' -and $logs -match 'action=config-written') ($logLeak -join ',')
    $src = [IO.File]::ReadAllText((Join-Path $root 'src\console\index.html'))
    Check 'C2 the page: the Entra link opens in a new tab with rel="noopener noreferrer"; every copy button is there; Back and Next; one screen per step' ($src -match "target: '_blank', rel: 'noopener noreferrer', class: 'ext', 'data-fid': 'wz-entra-link'" -and $src -match 'copyBtn' -and $src -match "'data-fid': 'wz-back'" -and $src -match "'data-fid': 'wz-next'" -and $src -match 'disabled: !nextOk')
    Check 'C2 the page greys the other entries in Set up mode and says why in one line' ($src -match "class: 'off'" -and $src -match 'The other pages need a tenant, a sign-in and a store')
} finally {
    foreach ($p in $script:procs) { try { if (-not $p.HasExited) { $p.Kill() } } catch { } }
    Remove-MadeCertificates
    Remove-Item Env:\MGG_FAKE_HTTP, Env:\MGG_FAKE_LOG -ErrorAction SilentlyContinue
    $left = @(Get-ChildItem Cert:\CurrentUser\My, Cert:\LocalMachine\My -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq $subject })
    Check 'Z1 every certificate this test made was removed' ($left.Count -eq 0) "$($left.Count) left"
    Start-Sleep -Milliseconds 500
    try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction Stop } catch { Start-Sleep -Seconds 2; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
