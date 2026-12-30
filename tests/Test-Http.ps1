# Test-Http.ps1 - fake-HTTP tests of src\lib\Mgg.Http.psm1 (DESIGN.md section 5). No network call is possible:
# Invoke-WebRequest, Invoke-RestMethod and Start-Sleep are replaced by global functions. Exit code = number of failures.
# "NC" marks a negative control: the opposite case of the check before it.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

function B64u([byte[]]$b) { [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
function UnB64u([string]$s) { $s = $s.Replace('-', '+').Replace('_', '/'); switch ($s.Length % 4) { 2 { $s += '==' } 3 { $s += '=' } }; [Convert]::FromBase64String($s) }

$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Tok = [System.Collections.Generic.List[object]]::new(); Sleeps = [System.Collections.Generic.List[double]]::new()
                  Unexpected = 0; ExpiresIn = 3600; TokenFail = $false }

function global:Invoke-RestMethod {
    param($Uri, $Method, $Body, $TimeoutSec, $ContentType)
    $c = $global:MggT
    $c.Tok.Add(@{ Uri = [string]$Uri; Method = [string]$Method; Body = $Body; Scope = [string]$Body.scope; Assertion = [string]$Body.client_assertion })
    if ($c.TokenFail) { throw 'AADSTS700027: the token endpoint said no' }
    @{ access_token = "tok-$($Body.scope)-$($c.Tok.Count)"; expires_in = $c.ExpiresIn }
}

function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }

function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $rec = @{ Uri = [string]$Uri; Method = [string]$Method; Headers = $Headers; Body = $Body; ContentType = $ContentType; UserAgent = $UserAgent; TimeoutSec = $TimeoutSec; Skip = [bool]$SkipHttpErrorCheck }
    $c.Calls.Add($rec)
    foreach ($r in $c.Rules) {
        if ($rec.Uri -notmatch $r.Pattern) { continue }
        if ($r.Method -and $rec.Method -ne $r.Method) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        if ($an.Throw) { throw $an.Throw }
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = $an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $($rec.Method) $($rec.Uri)"; Headers = @{} }
}

function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Tok.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0; $c.ExpiresIn = 3600; $c.TokenFail = $false }
function Add-Rule([string]$Pattern, $Answers, [string]$Method = $null) {
    $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Method = $Method; Hits = 0 })
}
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern = '.') { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }
function Sleeps { $global:MggT.Sleeps -join ',' }

function Test-Assertion([string]$Assertion, $Certificate) {
    # A three-part JWT, RS256, x5t = hash of the certificate, signature verifies with the certificate's public key.
    $parts = $Assertion -split '\.'
    if ($parts.Count -ne 3) { return $false }
    try {
        $hdr = [Text.Encoding]::UTF8.GetString((UnB64u $parts[0])) | ConvertFrom-Json
        $pub = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($Certificate)
        $okSig = $pub.VerifyData([Text.Encoding]::UTF8.GetBytes("$($parts[0]).$($parts[1])"), (UnB64u $parts[2]), [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $okSig -and $hdr.alg -eq 'RS256' -and $hdr.typ -eq 'JWT' -and $hdr.x5t -eq (B64u $Certificate.GetCertHash())
    } catch { $false }
}

$clientId = '11111111-1111-1111-1111-111111111111'
$tenantId = '22222222-2222-2222-2222-222222222222'
$spo  = 'https://contoso.sharepoint.com/sites/x'
$mine = 'https://contoso-my.sharepoint.com/personal/jane_contoso_com'
$G = '^https://graph\.microsoft\.com/'; $S = '^https://contoso\.sharepoint\.com/'; $P = '^https://api\.powerbi\.com/'

function New-Cfg {
    param($Auth, $Retries = 3, $Backoff = @(2, 5, 10), $MaxWait = 120, $DefaultCooldown = 60)
    if (-not $Auth) { $Auth = @{ tenantId = $tenantId; clientId = $clientId; thumbprint = $script:cert.Thumbprint } }
    $one = { @{ retries = $Retries; backoffSeconds = $Backoff; defaultCooldownSeconds = $DefaultCooldown; maxThrottleWaitSeconds = $MaxWait } }
    @{ auth = $Auth; tenantName = 'contoso'; userAgent = 'NONISV|Contoso|mgg-test/1.0'; httpTimeoutSeconds = 30
       connectors = @{ graph = (& $one); spo = (& $one); powerbi = (& $one) } }
}
function Start-Case($Cfg) { Reset-Mock; Initialize-MggHttp -Config $(if ($Cfg) { $Cfg } else { New-Cfg }) }
function Try-Run([scriptblock]$Sb) {
    try { $v = & $Sb; @{ ok = $true; value = $v } } catch { @{ ok = $false; err = $_; ex = $_.Exception; outcome = (Get-MggOutcome -ErrorRecord $_) } }
}

$script:cert = $null; $tmp = $null; $otherRsa = $null
try {

# ------------------------------------------------------------ test certificates (removed in finally)
$script:cert = New-SelfSignedCertificate -Subject 'CN=mgg-http-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
$cert = $script:cert
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("mgg-http-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp
# PFX certificates are made in memory and never enter a certificate store.
function New-TestPfx([string]$File, [string]$Password) {
    $rsa = [Security.Cryptography.RSA]::Create(2048)
    $req = [Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=mgg-http-test-pfx', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $c = $req.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddDays(1))
    [IO.File]::WriteAllBytes($File, $c.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $Password))
    [Security.Cryptography.X509Certificates.X509Certificate2]::new($c.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert))
}
$pfxProtected = Join-Path $tmp 'protected.pfx'; $pfxOpen = Join-Path $tmp 'open.pfx'
$pubProtected = New-TestPfx $pfxProtected 'Pfx-Test-Pass-1'
$pubOpen = New-TestPfx $pfxOpen $null
$otherRsa = [Security.Cryptography.RSA]::Create(2048)

# ------------------------------------------------------------ H1 tokens
Start-Case
Add-Rule $G (Ans 200 @{ id = 'g' }); Add-Rule '\.sharepoint\.com/' (Ans 200 @{ Title = 'a' }); Add-Rule $P (Ans 200 @{ value = @() })
$null = Invoke-MggApi -Connector graph -Uri '/users'
$null = Invoke-MggApi -Connector graph -Uri '/groups'
$tok = $global:MggT.Tok
Check 'H1 one token request serves two calls' ($tok.Count -eq 1 -and (Calls $G).Count -eq 2) "tokens=$($tok.Count)"
$a = $tok[0].Assertion; $parts = $a -split '\.'
Check 'H1 assertion is a three-part JWT' ($parts.Count -eq 3 -and @($parts | Where-Object { $_ -match '^[A-Za-z0-9_\-]+$' }).Count -eq 3)
Check 'H1 assertion: RS256, x5t = cert hash, signature verifies with the certificate public key' (Test-Assertion $a $cert)
Check 'H1 NC the same assertion does not verify against another certificate' (-not (Test-Assertion $a $pubOpen))
$tampered = "$($parts[0]).$(B64u ([Text.Encoding]::UTF8.GetBytes('{"iss":"someone-else"}'))).$($parts[2])"
Check 'H1 NC a changed payload does not verify' (-not (Test-Assertion $tampered $cert))
$pl = [Text.Encoding]::UTF8.GetString((UnB64u $parts[1])) | ConvertFrom-Json
$nowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$tokenUri = "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token"
Check 'H1 assertion claims: aud = token endpoint, iss = sub = clientId, jti, exp ahead' ($pl.aud -eq $tokenUri -and $pl.iss -eq $clientId -and $pl.sub -eq $clientId -and $pl.jti -and $pl.exp -gt $nowUnix -and $pl.exp -le $nowUnix + 660 -and $pl.nbf -le $nowUnix) ($pl | ConvertTo-Json -Compress)
$b = $tok[0].Body
Check 'H1 token request: POST to the tenant endpoint, client_credentials, jwt-bearer assertion' ($tok[0].Uri -eq $tokenUri -and $tok[0].Method -eq 'Post' -and $b.grant_type -eq 'client_credentials' -and $b.client_id -eq $clientId -and $b.client_assertion_type -eq 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer')
$c0 = (Calls $G)[0]
Check 'H1 bearer token, user agent, timeout, -SkipHttpErrorCheck on the call' ($c0.Headers['Authorization'] -eq 'Bearer tok-https://graph.microsoft.com/.default-1' -and $c0.UserAgent -eq 'NONISV|Contoso|mgg-test/1.0' -and $c0.TimeoutSec -eq 30 -and $c0.Skip) "auth=$($c0.Headers['Authorization'])"

$null = Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web'
$null = Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/site'
$null = Invoke-MggApi -Connector spo -SiteUrl $mine -Uri '/_api/web'
$null = Invoke-MggApi -Connector powerbi -Uri '/admin/groups?$top=1'
$scopes = @($tok | ForEach-Object { $_.Scope })
Check 'H1 scopes: graph, spo per host (two hosts = two tokens, same host reused), powerbi' (($scopes -join ' ') -eq 'https://graph.microsoft.com/.default https://contoso.sharepoint.com/.default https://contoso-my.sharepoint.com/.default https://analysis.windows.net/powerbi/api/.default') ($scopes -join ' ')
Check 'H1 each call carries the token of its own scope' ((Calls $S)[0].Headers['Authorization'] -like 'Bearer tok-https://contoso.sharepoint.com/.default-*' -and (Calls 'contoso-my')[0].Headers['Authorization'] -like 'Bearer tok-https://contoso-my.sharepoint.com/.default-*' -and (Calls $P)[0].Headers['Authorization'] -like 'Bearer tok-https://analysis.windows.net/powerbi/api/.default-*')
Check 'H1 Get-MggToken returns the cached token without a request' ((Get-MggToken -Connector graph) -eq 'tok-https://graph.microsoft.com/.default-1' -and $tok.Count -eq 4)
Check 'H1 Get-MggToken -ForceRefresh requests a new one' ((Get-MggToken -Connector graph -ForceRefresh) -eq 'tok-https://graph.microsoft.com/.default-5' -and $tok.Count -eq 5)
Check 'H1 Get-MggHttpStats counts API calls, not token requests' ((Get-MggHttpStats).calls -eq 6 -and (Get-MggHttpStats).ms -ge 0) "calls=$((Get-MggHttpStats).calls)"
Reset-MggHttpState
Check 'H1 Reset-MggHttpState clears stats and tokens' ((Get-MggHttpStats).calls -eq 0 -and (Get-MggToken -Connector graph) -eq 'tok-https://graph.microsoft.com/.default-6')

Start-Case
$global:MggT.ExpiresIn = 200
Add-Rule $G (Ans 200 @{ id = 'g' })
$null = Invoke-MggApi -Connector graph -Uri '/users'; $null = Invoke-MggApi -Connector graph -Uri '/users'
Check 'H1 NC a token with less than 5 minutes left is not reused (two requests for two calls)' ($global:MggT.Tok.Count -eq 2) "tokens=$($global:MggT.Tok.Count)"

Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; thumbprint = ('AB' * 20) })
Add-Rule $G (Ans 200 @{})
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H1 unknown thumbprint: clear error, no HTTP, no token request, outcome Error' (-not $r.ok -and $r.ex.Message -match 'Certificate .* not found' -and $global:MggT.Calls.Count -eq 0 -and $global:MggT.Tok.Count -eq 0 -and $r.outcome.outcome -eq 'Error') "ok=$($r.ok) msg=$($r.ex.Message)"

Start-Case
$global:MggT.TokenFail = $true
Add-Rule $G (Ans 200 @{})
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H1 token endpoint failure: error names the connector, no API call, assertion not in the message' (-not $r.ok -and $r.ex.Message -match 'token request for connector graph failed' -and $global:MggT.Calls.Count -eq 0 -and $r.ex.Message -notmatch [regex]::Escape($global:MggT.Tok[0].Assertion.Substring(0, 40)))

$r = Try-Run { Initialize-MggHttp -Config @{ auth = @{ tenantId = $tenantId; clientId = $clientId } } }
Check 'H1 Initialize-MggHttp without thumbprint or pfxPath is refused' (-not $r.ok -and $r.ex.Message -match 'thumbprint or pfxPath')

# ------------------------------------------------------------ H2 PFX file
$envName = 'MGG_TEST_PFX_PASSWORD'
[Environment]::SetEnvironmentVariable($envName, 'Pfx-Test-Pass-1')
Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = $pfxProtected; pfxPasswordEnv = $envName })
Add-Rule $G (Ans 200 @{ id = 'g' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H2 PFX with password from the environment: assertion verifies with the PFX certificate' ($r.ok -and $global:MggT.Tok.Count -eq 1 -and (Test-Assertion $global:MggT.Tok[0].Assertion $pubProtected)) "$($r.ex.Message)"
Check 'H2 NC and not with the store certificate' (-not (Test-Assertion $global:MggT.Tok[0].Assertion $cert))
[Environment]::SetEnvironmentVariable($envName, $null)
Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = $pfxProtected; pfxPasswordEnv = $envName })
Add-Rule $G (Ans 200 @{ id = 'g' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H2 NC password variable not set: clear error, no token request, no HTTP' (-not $r.ok -and $r.ex.Message -match "$envName .* is not set" -and $global:MggT.Tok.Count -eq 0 -and $global:MggT.Calls.Count -eq 0) "$($r.ex.Message)"
[Environment]::SetEnvironmentVariable($envName, 'wrong-password')
Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = $pfxProtected; pfxPasswordEnv = $envName })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H2 NC wrong password: error, password not in the message, no token request' (-not $r.ok -and $r.ex.Message -match 'could not be opened' -and $r.ex.Message -notmatch 'wrong-password' -and $global:MggT.Tok.Count -eq 0) "$($r.ex.Message)"
[Environment]::SetEnvironmentVariable($envName, $null)
Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = $pfxOpen })
Add-Rule $G (Ans 200 @{ id = 'g' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H2 unprotected PFX without pfxPasswordEnv' ($r.ok -and (Test-Assertion $global:MggT.Tok[0].Assertion $pubOpen)) "$($r.ex.Message)"
Start-Case (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = (Join-Path $tmp 'absent.pfx') })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H2 missing PFX file: clear error' (-not $r.ok -and $r.ex.Message -match 'PFX file not found')

# R3: a relative pfxPath is taken from the folder of the config file, not from the working directory
$cfgDir = Join-Path $tmp 'cfgdir'; $null = New-Item -ItemType Directory -Path $cfgDir -Force
Copy-Item -LiteralPath $pfxOpen -Destination (Join-Path $cfgDir 'rel.pfx')
$elsewhere = Join-Path $tmp 'elsewhere'; $null = New-Item -ItemType Directory -Path $elsewhere -Force
Reset-Mock; Initialize-MggHttp -Config (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = 'rel.pfx' }) -ConfigDir $cfgDir
Add-Rule $G (Ans 200 @{ id = 'g' })
Push-Location $elsewhere
try { $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' } } finally { Pop-Location }
Check 'H2 R3 a relative pfxPath is resolved against the config file''s folder, while the working directory is another folder' ($r.ok -and (Test-Assertion $global:MggT.Tok[0].Assertion $pubOpen)) "$($r.ex.Message)"
Reset-Mock; Initialize-MggHttp -Config (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; pfxPath = 'rel.pfx' })
Add-Rule $G (Ans 200 @{ id = 'g' })
Push-Location $cfgDir
try { $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' } } finally { Pop-Location }
Check 'H2 R3 without a config folder the path is left as given (the old behaviour, for callers that have none)' ($r.ok) "$($r.ex.Message)"
Check 'H2 R3 Resolve-MggConfigPath: absolute stays, relative joins the base, empty stays empty' ((Resolve-MggConfigPath 'C:\a\b.pfx' 'D:\x') -eq 'C:\a\b.pfx' -and (Resolve-MggConfigPath 'sub\b.pfx' 'D:\x') -eq 'D:\x\sub\b.pfx' -and (Resolve-MggConfigPath '' 'D:\x') -eq '')

# R4: the thumbprint is cleaned by the one shared function: spaces and the invisible marks a copy from the certificate dialog brings along
$tp = $script:cert.Thumbprint
$dirty = ([string][char]0x200E) + $tp.Substring(0, 10).ToLowerInvariant() + ' ' + ([string][char]0x202A) + $tp.Substring(10, 20) + ([string][char]0x202C) + [char]0x200B + ' ' + $tp.Substring(30) + ([string][char]0xFEFF)
Reset-Mock; Initialize-MggHttp -Config (New-Cfg -Auth @{ tenantId = $tenantId; clientId = $clientId; thumbprint = $dirty })
Add-Rule $G (Ans 200 @{ id = 'g' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H1 R4 a thumbprint with spaces, U+200E, U+202A, U+202C, U+200B and a BOM in it finds the certificate' ($r.ok -and (Test-Assertion $global:MggT.Tok[0].Assertion $cert)) "$($r.ex.Message)"
Check 'H1 R4 ConvertTo-MggThumbprint is the same function for everyone: marks and white space out, upper case, null and empty give empty' ((ConvertTo-MggThumbprint $dirty) -ceq $tp.ToUpperInvariant() -and (ConvertTo-MggThumbprint $null) -eq '' -and (ConvertTo-MggThumbprint "a`tb`nc") -ceq 'ABC')

# ------------------------------------------------------------ H3 success, URLs, request shape
Start-Case
Add-Rule $G (Ans 200 @{ id = 'g'; when = '2026-01-02T03:04:05Z'; nested = @{ n = 1 } } @{ 'request-id' = 'r1' })
Add-Rule '\.sharepoint\.com/' (Ans 200 @{ Title = 'a' }); Add-Rule $P (Ans 200 @{ value = @() })
$x = Invoke-MggApi -Connector graph -Uri '/users/1'
Check 'H3 200: Status, parsed Body (hashtable), Raw, Headers, Url' ($x -is [System.Collections.IDictionary] -and $x.Status -eq 200 -and $x.Body -is [System.Collections.IDictionary] -and $x.Body['id'] -eq 'g' -and $x.Body['nested']['n'] -eq 1 -and $x.Raw -match '"id":"g"' -and $x.Headers['request-id'] -eq 'r1' -and $x.Url -eq 'https://graph.microsoft.com/v1.0/users/1') ($x | ConvertTo-Json -Depth 5 -Compress)
Check 'H3 dates in the body stay strings' ($x.Body['when'] -is [string] -and $x.Body['when'] -eq '2026-01-02T03:04:05Z') "$($x.Body['when'])"
$null = Invoke-MggApi -Connector graph -Uri 'groups'
$null = Invoke-MggApi -Connector graph -Uri 'https://graph.microsoft.com/beta/sites'
$null = Invoke-MggApi -Connector powerbi -Uri '/admin/groups'
$null = Invoke-MggApi -Connector spo -SiteUrl "$spo/" -Uri '/_api/web'
$null = Invoke-MggApi -Connector spo -Uri "$spo/_api/site"
$u = @($global:MggT.Calls | ForEach-Object { $_.Uri })
Check 'H3 URLs: base + relative (with or without slash), absolute kept, spo = SiteUrl + path' (($u -join ' ') -eq "https://graph.microsoft.com/v1.0/users/1 https://graph.microsoft.com/v1.0/groups https://graph.microsoft.com/beta/sites https://api.powerbi.com/v1.0/myorg/admin/groups $spo/_api/web $spo/_api/site") ($u -join ' ')
Check 'H3 spo asks for nometadata JSON, GET has no body' ((Calls $S)[0].Headers['Accept'] -eq 'application/json;odata=nometadata' -and (Calls $S)[0].Method -eq 'GET' -and $null -eq (Calls $S)[0].Body)
$null = Invoke-MggApi -Connector graph -Uri '/users' -Headers @{ ConsistencyLevel = 'eventual'; Authorization = 'Bearer mine' }
$last = $global:MggT.Calls[-1]
Check 'H3 -Headers are sent; a caller cannot replace the Authorization header' ($last.Headers['ConsistencyLevel'] -eq 'eventual' -and $last.Headers['Authorization'] -like 'Bearer tok-*')

Start-Case
Add-Rule $G @((Ans 200 '<html>not json</html>'), (Ans 200 '<html>not json</html>'), (Ans 204 $null))
$r0 = Try-Run { Invoke-MggApi -Connector graph -Uri '/a' }
Check 'H3 body that is not JSON on a 2xx answer: an error (since rc3), with the content type and the start of the text' (-not $r0.ok -and "$($r0.err)" -match 'should be JSON' -and "$($r0.err)" -match 'not json')
$x = Invoke-MggApi -Connector graph -Uri '/a' -NotJson
Check 'H3 body that is not JSON, endpoint marked -NotJson: Body null, Raw kept' ($x.Status -eq 200 -and $null -eq $x.Body -and $x.Raw -eq '<html>not json</html>')
$x = Invoke-MggApi -Connector graph -Uri '/a'
Check 'H3 empty body: Body null' ($x.Status -eq 204 -and $null -eq $x.Body)

Start-Case
Add-Rule '.' (Ans 200 @{})
$r = Try-Run { Invoke-MggApi -Connector graph -Uri 'https://graph.microsoft.com.contoso.example/v1.0/users' }
Check 'H3 graph token is not sent to another host: refused, zero HTTP, no token request' (-not $r.ok -and $r.ex.Disposition -eq 'Terminal' -and $global:MggT.Calls.Count -eq 0 -and $global:MggT.Tok.Count -eq 0) "$($r.ex.Message)"
$r = Try-Run { Invoke-MggApi -Connector graph -Uri 'https://graph.microsoft.com@contoso.example/v1.0/users' }
Check 'H3 user-info trick in the URL is refused too' (-not $r.ok -and $global:MggT.Calls.Count -eq 0)
$r = Try-Run { Invoke-MggApi -Connector graph -Uri 'https://GRAPH.microsoft.com/v1.0/users' }
Check 'H3 NC the connector''s own host as an absolute URL is called' ($r.ok -and $global:MggT.Calls.Count -eq 1)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'http://contoso.sharepoint.com/sites/x' -Uri '/_api/web' }
Check 'H3 http:// is refused, zero HTTP' (-not $r.ok -and $r.ex.Message -match 'not an https URL' -and $global:MggT.Calls.Count -eq 1)
$r = Try-Run { Invoke-MggApi -Connector spo -Uri '/_api/web' }
Check 'H3 spo with a relative -Uri needs -SiteUrl' (-not $r.ok -and $r.ex.Message -match 'needs -SiteUrl' -and $global:MggT.Calls.Count -eq 1)
Start-Case
Add-Rule '.' (Ans 200 @{})
foreach ($bad in 'https://evil.sharepoint.com/sites/x', 'https://contoso.sharepoint.com.evil.example/sites/x', 'https://contoso.sharepoint.com@evil.example/sites/x', 'https://contosox.sharepoint.com/sites/x') {
    $r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $bad -Uri '/_api/web' }
    Check "H3 spo token is not sent to a host that is not the tenant's SharePoint: $bad" (-not $r.ok -and $r.ex.Disposition -eq 'Terminal' -and $r.ex.Message -like '*does not call host*' -and $global:MggT.Calls.Count -eq 0 -and $global:MggT.Tok.Count -eq 0) "$($r.ex.Message)"
}
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'https://evil.sharepoint.com/sites/x' -Uri 'https://contoso.sharepoint.com/_api/web' }
Check 'H3 spo: an absolute -Uri on the tenant host is called' ($r.ok -and $global:MggT.Calls.Count -eq 1)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'https://contoso-admin.sharepoint.com/' -Uri '/_api/web' }
Check 'H3 spo: the tenant admin host is called' ($r.ok -and $global:MggT.Calls.Count -eq 2)
$cfgH = New-Cfg; $cfgH['spoHost'] = 'portal.contoso.example'
Start-Case $cfgH
Add-Rule '.' (Ans 200 @{})
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'https://portal.contoso.example/sites/x' -Uri '/_api/web' }
Check 'H3 spo: a spoHost named in the config is called' ($r.ok -and $global:MggT.Calls.Count -eq 1)
$r = Try-Run { Invoke-MggApi -Connector exchange -Uri '/x' }
Check 'H3 unknown connector: clear error, zero HTTP' (-not $r.ok -and $r.ex.Message -match "unknown connector 'exchange'" -and $global:MggT.Calls.Count -eq 1)

# ------------------------------------------------------------ H4 404 and other terminal answers
Start-Case
Add-Rule $S (Ans 404 '{"error":"gone"}')
$x = Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' -AllowStatus 404
Check 'H4 -AllowStatus 404: response returned with the parsed body' ($x.Status -eq 404 -and $x.Body['error'] -eq 'gone' -and $global:MggT.Calls.Count -eq 1)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H4 NC 404 without -AllowStatus throws Terminal (one call, no sleep)' (-not $r.ok -and $r.ex.GetType().Name -eq 'MggHttpError' -and $r.ex.Disposition -eq 'Terminal' -and $r.ex.Status -eq 404 -and $r.ex.Connector -eq 'spo' -and $r.ex.Method -eq 'GET' -and $r.ex.Url -eq "$spo/_api/web" -and $global:MggT.Calls.Count -eq 2 -and $global:MggT.Sleeps.Count -eq 0) "$($r.ex.Message)"
Check 'H4 Get-MggOutcome: Terminal -> Fail' ($r.outcome.outcome -eq 'Fail' -and $r.outcome.error -match '^spo 404 GET ' -and $null -eq $r.outcome.retryAfterSec) ($r.outcome | ConvertTo-Json -Compress)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' -AllowStatus 423 }
Check 'H4 NC -AllowStatus for another status does not let the 404 through' (-not $r.ok -and $r.ex.Status -eq 404)
foreach ($code in 400, 410, 423) {
    Start-Case
    Add-Rule $G (Ans $code 'no')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/x' }
    Check "H4 $code -> Terminal, not retried" (-not $r.ok -and $r.ex.Disposition -eq 'Terminal' -and $r.ex.Status -eq $code -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Sleeps.Count -eq 0 -and $r.outcome.outcome -eq 'Fail')
}

# ------------------------------------------------------------ H5 401
Start-Case
Add-Rule $G @((Ans 401 'expired'), (Ans 200 @{ id = 'ok' }))
$x = Invoke-MggApi -Connector graph -Uri '/users'
Check 'H5 401 once: token refreshed, call repeated, succeeds, no sleep' ($x.Status -eq 200 -and $global:MggT.Tok.Count -eq 2 -and $global:MggT.Calls.Count -eq 2 -and $global:MggT.Sleeps.Count -eq 0) "tok=$($global:MggT.Tok.Count) calls=$($global:MggT.Calls.Count)"
Check 'H5 the repeated call carries the new token' ($global:MggT.Calls[0].Headers['Authorization'] -ne $global:MggT.Calls[1].Headers['Authorization'])
$null = Invoke-MggApi -Connector graph -Uri '/users'
Check 'H5 the refreshed token is cached for the next call' ($global:MggT.Tok.Count -eq 2 -and $global:MggT.Calls[2].Headers['Authorization'] -eq $global:MggT.Calls[1].Headers['Authorization'])
Start-Case (New-Cfg -Retries 0)
Add-Rule $G (Ans 401 'expired')
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H5 NC 401 twice -> Denied (2 calls, exactly one refresh), outcome Error' (-not $r.ok -and $r.ex.Disposition -eq 'Denied' -and $global:MggT.Calls.Count -eq 2 -and $global:MggT.Tok.Count -eq 2 -and $r.outcome.outcome -eq 'Error')

# ------------------------------------------------------------ H6 403
Start-Case
Add-Rule $S (Ans 403 'denied')
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H6 403: repeated once after the first backoff step (2 calls), then Denied' (-not $r.ok -and $r.ex.Disposition -eq 'Denied' -and $r.ex.Status -eq 403 -and $global:MggT.Calls.Count -eq 2 -and (Sleeps) -eq '2') "calls=$($global:MggT.Calls.Count) sleeps=$(Sleeps)"
Check 'H6 Get-MggOutcome: Denied -> Error, with the disposition' ($r.outcome.outcome -eq 'Error' -and $null -eq $r.outcome.retryAfterSec -and $r.outcome.disposition -eq 'Denied')
Check 'H6 a 403 does not cool the connector' ((Get-MggCooldown -Connector spo) -eq 0)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H6 the retry budget is per call: the next call repeats once again (4 calls, 2 sleeps)' ($global:MggT.Calls.Count -eq 4 -and $global:MggT.Sleeps.Count -eq 2) "calls=$($global:MggT.Calls.Count)"
Start-Case (New-Cfg -Retries 0)
Add-Rule $S (Ans 403 'denied')
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H6 NC retries = 0: exactly one call, no sleep' (-not $r.ok -and $r.ex.Disposition -eq 'Denied' -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Sleeps.Count -eq 0)
Start-Case (New-Cfg -Retries 5 -Backoff @(3))
Add-Rule $S (Ans 500 'boom')
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H6 more retries than backoff steps: the last step repeats' ((Sleeps) -eq '3,3,3,3,3' -and $global:MggT.Calls.Count -eq 6) (Sleeps)

# ------------------------------------------------------------ H7 transient
Start-Case (New-Cfg -Retries 2)
Add-Rule $G (Ans 503 'busy')
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H7 GET 503 without Retry-After: retried with backoff 2,5 (3 calls), then Transient' (-not $r.ok -and $r.ex.Disposition -eq 'Transient' -and $r.ex.Status -eq 503 -and $global:MggT.Calls.Count -eq 3 -and (Sleeps) -eq '2,5') "calls=$($global:MggT.Calls.Count) sleeps=$(Sleeps)"
Check 'H7 Transient -> outcome Error; connector not cooled' ($r.outcome.outcome -eq 'Error' -and (Get-MggCooldown -Connector graph) -eq 0)
Start-Case (New-Cfg -Retries 2)
Add-Rule $G @((Ans 503 'busy'), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H7 NC 503 then 200: succeeds after one backoff' ($r.ok -and $r.value.Status -eq 200 -and (Sleeps) -eq '2' -and $global:MggT.Calls.Count -eq 2)
foreach ($code in 408, 500, 502, 504) {
    Start-Case (New-Cfg -Retries 1)
    Add-Rule $G (Ans $code 'x')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
    Check "H7 $code -> Transient, retried once" (-not $r.ok -and $r.ex.Disposition -eq 'Transient' -and $global:MggT.Calls.Count -eq 2)
}
Start-Case (New-Cfg -Retries 1)
Add-Rule $G @(@{ Throw = 'No such host is known.' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H7 transport error -> Transient (status 0), retried, outcome Error' (-not $r.ok -and $r.ex.Disposition -eq 'Transient' -and $r.ex.Status -eq 0 -and $r.ex.Message -match 'No such host' -and $global:MggT.Calls.Count -eq 2 -and $r.outcome.outcome -eq 'Error') "$($r.ex.Message)"
Start-Case
Add-Rule $G @(@{ Throw = 'boom' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' -AllowStatus 0 }
Check 'H7 a transport error cannot be allowed as a status' (-not $r.ok -and $r.ex.Disposition -eq 'Transient')

# ------------------------------------------------------------ H8 throttling
Start-Case
Add-Rule $G @((Ans 429 'slow down' @{ 'Retry-After' = '5' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 429 Retry-After 5: sleeps 5, repeats, succeeds' ($r.ok -and $r.value.Status -eq 200 -and (Sleeps) -eq '5' -and $global:MggT.Calls.Count -eq 2) "ok=$($r.ok) sleeps=$(Sleeps) calls=$($global:MggT.Calls.Count)"
Check 'H8 the wait was served: no cooldown left, the next call goes out at once' ((Get-MggCooldown -Connector graph) -eq 0 -and (Invoke-MggApi -Connector graph -Uri '/users').Status -eq 200 -and (Sleeps) -eq '5')

Start-Case
Add-Rule $G (Ans 429 'slow down' @{ 'Retry-After' = '600' }); Add-Rule $P (Ans 200 @{ value = @() }); Add-Rule $S (Ans 200 @{})
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 429 Retry-After 600: throws Throttled, RetryAfterSec 600, one call, no sleep' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $r.ex.RetryAfterSec -eq 600 -and $r.ex.Status -eq 429 -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Sleeps.Count -eq 0) "disp=$($r.ex.Disposition) ra=$($r.ex.RetryAfterSec) sleeps=$(Sleeps)"
Check 'H8 Get-MggOutcome: Throttled -> Retry, retryAfterSec 600' ($r.outcome.outcome -eq 'Retry' -and $r.outcome.retryAfterSec -eq 600)
$cd = Get-MggCooldown -Connector graph
Check 'H8 cooldown set for graph (about 600 s), not for the others' ($cd -ge 595 -and $cd -le 600 -and (Get-MggCooldown -Connector powerbi) -eq 0 -and (Get-MggCooldown -Connector spo) -eq 0) "graph=$cd"
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/groups' }
Check 'H8 next call on the cooling connector: Throttled without any HTTP call or sleep' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $r.ex.RetryAfterSec -ge 595 -and $r.ex.RetryAfterSec -le 600 -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Sleeps.Count -eq 0 -and $r.outcome.outcome -eq 'Retry') "calls=$($global:MggT.Calls.Count)"
$r = Try-Run { Invoke-MggApi -Connector powerbi -Uri '/admin/groups' }
$r2 = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web' }
Check 'H8 another connector still works meanwhile' ($r.ok -and $r.value.Status -eq 200 -and $r2.ok -and (Calls $P).Count -eq 1 -and (Calls $S).Count -eq 1)
Reset-MggHttpState
$global:MggT.Rules.Clear(); Add-Rule $G (Ans 200 @{ id = 'ok' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/groups' }
Check 'H8 NC cooldown cleared (Reset-MggHttpState): the same call goes out' ($r.ok -and (Get-MggCooldown -Connector graph) -eq 0 -and (Calls 'v1\.0/groups').Count -eq 1)

Start-Case (New-Cfg -MaxWait 900)
Add-Rule $G @((Ans 429 'x' @{ 'Retry-After' = '600' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 NC the same 600 s under maxThrottleWaitSeconds 900 is waited in-process' ($r.ok -and (Sleeps) -eq '600')
Start-Case (New-Cfg -MaxWait 120)
Add-Rule $G @((Ans 429 'x' @{ 'Retry-After' = '120' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 boundary: Retry-After = maxThrottleWaitSeconds waits' ($r.ok -and (Sleeps) -eq '120')
Start-Case (New-Cfg -MaxWait 120)
Add-Rule $G (Ans 429 'x' @{ 'Retry-After' = '121' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 boundary: one second more throws' (-not $r.ok -and $r.ex.RetryAfterSec -eq 121 -and $global:MggT.Sleeps.Count -eq 0)

Start-Case
Add-Rule $G @((Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 429 'x' @{ 'Retry-After' = '5' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 throttled again and again: at most 3 waits per call, then Throttled (4 calls)' (-not $r.ok -and $r.ex.Disposition -eq 'Throttled' -and $r.ex.RetryAfterSec -eq 5 -and (Sleeps) -eq '5,5,5' -and $global:MggT.Calls.Count -eq 4) "sleeps=$(Sleeps) calls=$($global:MggT.Calls.Count)"
$cd = Get-MggCooldown -Connector graph
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 a call on a connector cooling for a short rest waits it out, then calls' ($cd -ge 1 -and $cd -le 5 -and $r.ok -and $global:MggT.Sleeps.Count -eq 4 -and $global:MggT.Sleeps[3] -ge 1 -and $global:MggT.Sleeps[3] -le 5 -and $global:MggT.Calls.Count -eq 5) "cd=$cd sleeps=$(Sleeps)"

Start-Case
Add-Rule $G @((Ans 503 'busy' @{ 'Retry-After' = '7' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 503 WITH Retry-After is a throttle: sleeps 7 (not the backoff 2)' ($r.ok -and (Sleeps) -eq '7')
Start-Case
Add-Rule $G @((Ans 429 'x' @{ 'retry-after' = [string[]]@('9') }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 header name case and string[] header values are read' ($r.ok -and (Sleeps) -eq '9')
Start-Case
Add-Rule $G @((Ans 429 'x'), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 429 without Retry-After: defaultCooldownSeconds (60)' ($r.ok -and (Sleeps) -eq '60')
Start-Case (New-Cfg -DefaultCooldown 300)
Add-Rule $G (Ans 429 'x')
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 NC a default cooldown above the wait limit throws with it' (-not $r.ok -and $r.ex.RetryAfterSec -eq 300 -and $global:MggT.Sleeps.Count -eq 0)
Start-Case
Add-Rule $G (Ans 429 'x' @{ 'Retry-After' = [datetime]::UtcNow.AddSeconds(900).ToString('r') })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 Retry-After as an HTTP date' (-not $r.ok -and $r.ex.RetryAfterSec -ge 890 -and $r.ex.RetryAfterSec -le 901) "$($r.ex.RetryAfterSec)"
Start-Case
Add-Rule $G (Ans 429 'x' @{ 'Retry-After' = '99999' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 Retry-After is clamped to 3600' (-not $r.ok -and $r.ex.RetryAfterSec -eq 3600 -and (Get-MggCooldown -Connector graph) -le 3600)
Start-Case
Add-Rule $G @((Ans 429 'x' @{ 'Retry-After' = '0' }), (Ans 200 @{ id = 'ok' }))
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H8 Retry-After 0 is clamped to 1' ($r.ok -and (Sleeps) -eq '1')

# ------------------------------------------------------------ H9 read-only
Start-Case
Add-Rule '.' (Ans 200 @{ ok = $true })
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web/x' -Method POST -Body @{ a = 1 } }
Check 'H9 POST without -ReadPost: refused, zero HTTP calls, no token request, outcome Fail' (-not $r.ok -and $r.ex.GetType().Name -eq 'MggHttpError' -and $r.ex.Disposition -eq 'Terminal' -and $r.ex.Method -eq 'POST' -and $global:MggT.Calls.Count -eq 0 -and $global:MggT.Tok.Count -eq 0 -and $r.outcome.outcome -eq 'Fail') "$($r.ex.Message)"
$refused = 0
foreach ($m in 'PATCH', 'PUT', 'DELETE', 'MERGE', 'HEAD', 'post') {
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/1' -Method $m }
    if (-not $r.ok -and $r.ex.Disposition -eq 'Terminal') { $refused++ }
}
Check 'H9 PATCH, PUT, DELETE, MERGE, HEAD, lower-case post: all refused, still zero HTTP calls' ($refused -eq 6 -and $global:MggT.Calls.Count -eq 0)
$r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl $spo -Uri '/_api/web/x' -Method POST -Body @{ a = 1 } -ReadPost }
$p = $global:MggT.Calls[0]
Check 'H9 NC with -ReadPost the POST is sent (JSON body, nometadata content type)' ($r.ok -and $global:MggT.Calls.Count -eq 1 -and $p.Method -eq 'POST' -and $p.Body -eq '{"a":1}' -and $p.ContentType -like 'application/json;odata=nometadata*') "$($r.ex.Message)"
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/$batch' -Method POST -Body '{"requests":[]}' -ReadPost }
$p = $global:MggT.Calls[1]
Check 'H9 graph -ReadPost: string body sent as is, JSON content type' ($r.ok -and $p.Method -eq 'POST' -and $p.Body -eq '{"requests":[]}' -and $p.ContentType -like 'application/json*')
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users' }
Check 'H9 NC a GET needs no switch' ($r.ok -and $global:MggT.Calls[2].Method -eq 'GET')

# ------------------------------------------------------------ H10 paging
Start-Case
Add-Rule 'skiptoken=2' (Ans 200 @{ value = @(@{ n = 3 }) })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$all = Get-MggAll -Connector graph -Uri '/groups'
Check 'H10 graph: follows @odata.nextLink, returns every value in order' ($all -is [array] -and $all.Count -eq 3 -and (($all | ForEach-Object { $_['n'] }) -join ',') -eq '1,2,3' -and $global:MggT.Calls.Count -eq 2) "count=$($all.Count)"
Start-Case
Add-Rule 'skiptoken=2' (Ans 200 @{ value = @(@{ n = 3 }) })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); 'odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$all = Get-MggAll -Connector graph -Uri '/groups'
Check 'H10 NC graph ignores the spo property odata.nextLink (one page)' ($all.Count -eq 2 -and $global:MggT.Calls.Count -eq 1)

Start-Case
Add-Rule 'page=2' (Ans 200 @{ value = @(@{ n = 3 }) })
Add-Rule 'siteusers' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); 'odata.nextLink' = "$spo/_api/web/siteusers?page=2" })
$all = Get-MggAll -Connector spo -SiteUrl $spo -Uri '/_api/web/siteusers'
Check 'H10 spo: follows odata.nextLink' ($all.Count -eq 3 -and $global:MggT.Calls.Count -eq 2 -and $global:MggT.Calls[1].Uri -eq "$spo/_api/web/siteusers?page=2") "count=$($all.Count)"
Start-Case
Add-Rule 'page=2' (Ans 200 @{ value = @(@{ n = 3 }) })
Add-Rule 'siteusers' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = "$spo/_api/web/siteusers?page=2" })
$all = Get-MggAll -Connector spo -SiteUrl $spo -Uri '/_api/web/siteusers'
Check 'H10 NC spo ignores the graph property @odata.nextLink (one page)' ($all.Count -eq 2 -and $global:MggT.Calls.Count -eq 1)

Start-Case
Add-Rule 'skip=2' (Ans 200 @{ value = @(@{ id = 'c' }) })
Add-Rule 'api\.powerbi\.com/v1\.0/myorg/admin/groups' (Ans 200 @{ value = @(@{ id = 'a' }, @{ id = 'b' }); '@odata.nextLink' = 'https://api.powerbi.com/v1.0/myorg/admin/groups?$skip=2' })
$all = Get-MggAll -Connector powerbi -Uri '/admin/groups?$top=2'
Check 'H10 powerbi: follows @odata.nextLink' ($all.Count -eq 3)

# ------------------------------------------------------------ H10b a 2xx answer that should be JSON and is not
$html = '<html><head><title>Sign in</title></head><body>Your proxy needs you to sign in. client_secret=TOPSECRETVALUE9 password</body></html>'
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 $html @{ 'Content-Type' = 'text/html; charset=utf-8' })
$r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' }
Check 'H10b an HTML answer with 200 on the FIRST page is an error (the sweep is not "empty and complete")' (-not $r.ok -and "$($r.err)" -match 'should be JSON' -and "$($r.err)" -match 'text/html' -and "$($r.err)" -match 'Your proxy needs you to sign in') "$($r.err)"
Check 'H10b the message hides the secret in the text and is cut at 200 characters of text' ("$($r.err)" -notmatch 'TOPSECRETVALUE9' -and "$($r.err)" -match '\[hidden\]') "$($r.err)"
Start-Case
Add-Rule 'skiptoken=2' (Ans 200 $html @{ 'Content-Type' = 'text/html' })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$pages = 0; $seenRows = 0
$r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' -OnPage { param($v) $script:seenRows += @($v).Count } }
Check 'H10b an HTML answer with 200 on a LATER page is an error too: the load fails, it does not stop quietly with the first page' (-not $r.ok -and "$($r.err)" -match 'should be JSON' -and $global:MggT.Calls.Count -eq 2) "$($r.err) calls=$($global:MggT.Calls.Count)"
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 '[{"n":1}]')
$r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' }
Check 'H10b a JSON answer that is not an object (a bare array) is an error, not an empty page' (-not $r.ok -and "$($r.err)" -match 'not an object') "$($r.err)"
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/users/x' (Ans 204 $null)
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/x' }
Check 'H10b an empty 204 answer is fine: no error, Body null' ($r.ok -and $null -eq $r.value.Body -and $r.value.Status -eq 204) "$($r.err)"
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/users/y' (Ans 200 '')
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/y' }
Check 'H10b an empty 200 body (an endpoint that returns none) is fine too' ($r.ok -and $null -eq $r.value.Body) "$($r.err)"
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/reports/csv' (Ans 200 "a,b`n1,2" @{ 'Content-Type' = 'text/csv' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/reports/csv' -NotJson }
Check 'H10b -NotJson (the usage-report CSV endpoints): a text answer is returned as it is' ($r.ok -and $r.value.Raw -like 'a,b*') "$($r.err)"
Start-Case
Add-Rule 'graph\.microsoft\.com/v1\.0/users/gone' (Ans 404 $html @{ 'Content-Type' = 'text/html' })
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users/gone' -AllowStatus 404 }
Check 'H10b an allowed 404 with an HTML body is still just a 404 (only a 2xx must be JSON)' ($r.ok -and $r.value.Status -eq 404) "$($r.err)"

Start-Case
Add-Rule 'skiptoken=3' (Ans 200 @{ value = @() })
Add-Rule 'skiptoken=2' (Ans 200 @{ value = @(@{ n = 3 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=3' })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$pages = [System.Collections.Generic.List[object]]::new()
$n = Get-MggAll -Connector graph -Uri '/groups' -OnPage { param($values) $pages.Add(@{ count = @($values).Count; isArray = ($values -is [array]); first = $(if (@($values).Count) { $values[0]['n'] }) }); 'noise' }
Check 'H10 -OnPage: called once per page (the empty one too), returns the count only' ($n -is [int] -and $n -eq 3 -and $pages.Count -eq 3 -and (($pages | ForEach-Object { $_.count }) -join ',') -eq '2,1,0' -and $pages[0].first -eq 1 -and $pages[1].first -eq 3) "n=$n pages=$($pages.Count) counts=$(($pages | ForEach-Object { $_.count }) -join ',')"
Check 'H10 -OnPage gets an array even for a page of one or none' (@($pages | Where-Object { $_.isArray }).Count -eq 3)
Start-Case
Add-Rule $G (Ans 200 @{ value = @() })
$all = @(Get-MggAll -Connector graph -Uri '/groups')
Check 'H10 no rows: wrapped in @( ) it is an empty array, not an array holding an array' ($all.Count -eq 0)
Start-Case
Add-Rule $G (Ans 200 @{ value = @(@{ id = 'a' }, @{ id = 'b' }) })
$all = @(Get-MggAll -Connector graph -Uri '/groups')
Check 'H10 two rows: wrapped in @( ) it is two elements, not one nested array' ($all.Count -eq 2 -and $all[1]['id'] -eq 'b')
Start-Case
Add-Rule $G (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups' })
$r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' }
Check 'H10 a next link that repeats ends the paging with an error (no endless loop)' (-not $r.ok -and $r.ex.Message -match 'paging loop' -and $global:MggT.Calls.Count -eq 1)
Start-Case
Add-Rule 'skiptoken=2' (Ans 404 'gone')
Add-Rule $G (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' }
Check 'H10 an error on a later page is thrown, not a short result' (-not $r.ok -and $r.ex.Disposition -eq 'Terminal' -and $r.outcome.outcome -eq 'Fail')

# H10 delta: -Result gives the final @odata.deltaLink; callers that do not pass it are not affected
Start-Case
Add-Rule 'skiptoken=2' (Ans 200 @{ value = @(@{ n = 3 }); '@odata.deltaLink' = 'https://graph.microsoft.com/v1.0/groups/delta?$deltatoken=T1' })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$res = @{}
$all = @(Get-MggAll -Connector graph -Uri '/groups' -Result $res)
Check 'H10 -Result: the delta link of the last page and the page count; the values are returned as before' ($all.Count -eq 3 -and $res.deltaLink -eq 'https://graph.microsoft.com/v1.0/groups/delta?$deltatoken=T1' -and $res.pages -eq 2) "$($res | ConvertTo-Json -Compress)"
Start-Case
Add-Rule 'skiptoken=2' (Ans 200 @{ value = @(@{ n = 3 }); '@odata.deltaLink' = 'https://graph.microsoft.com/v1.0/groups/delta?$deltatoken=T1' })
Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/groups?$skiptoken=2' })
$res = @{}
$n = Get-MggAll -Connector graph -Uri '/groups' -OnPage { param($values) } -Result $res
Check 'H10 -Result with -OnPage: the return value is still the count' ($n -is [int] -and $n -eq 3 -and $res.deltaLink -match 'deltatoken=T1')
Start-Case
Add-Rule $G (Ans 200 @{ value = @(@{ n = 1 }) })
$res = @{ deltaLink = 'stale' }
$all = @(Get-MggAll -Connector graph -Uri '/groups' -Result $res)
Check 'H10 -Result: an answer without a delta link sets deltaLink to null (a stale value is not kept)' ($null -eq $res.deltaLink -and $res.pages -eq 1)
Start-Case
Add-Rule $G (Ans 200 @{ value = @(@{ n = 1 }); '@odata.deltaLink' = 'https://graph.microsoft.com/v1.0/groups/delta?$deltatoken=T2' })
$all = @(Get-MggAll -Connector graph -Uri '/groups')
Check 'H10 a delta link in the answer changes nothing for a caller that does not ask for it' ($all.Count -eq 1 -and $global:MggT.Calls.Count -eq 1)
# ------------------------------------------------------------ H11 names
Check 'H11 _x005f_ -> underscore' ((ConvertFrom-MggSpoName -Name 'Contoso_x005f_Setting_x005f_1') -eq 'Contoso_Setting_1')
Check 'H11 leading OData_ stripped, then decoded' ((ConvertFrom-MggSpoName -Name 'OData__x005f_hidden') -eq '_hidden' -and (ConvertFrom-MggSpoName -Name 'OData_1abc') -eq '1abc')
Check 'H11 space, upper-case hex, several escapes' ((ConvertFrom-MggSpoName -Name 'My_x0020_Key_x002D_A_x002e_b') -eq 'My Key-A.b')
Check 'H11 NC plain names, OData_ not at the start, and broken escapes stay as they are' ((ConvertFrom-MggSpoName -Name 'vti_indexedpropertykeys') -eq 'vti_indexedpropertykeys' -and (ConvertFrom-MggSpoName -Name 'My_OData_x') -eq 'My_OData_x' -and (ConvertFrom-MggSpoName -Name 'a_x00_b_x005g_c_x005f') -eq 'a_x00_b_x005g_c_x005f' -and (ConvertFrom-MggSpoName -Name '') -eq '')

# ------------------------------------------------------------ H12 outcome mapping
$r = Try-Run { Stop-MggItem -Fail 'permanent' }
Check 'H12 Stop-MggItem -Fail -> Fail with the message' ($r.ex.GetType().Name -eq 'MggStop' -and $r.outcome.outcome -eq 'Fail' -and $r.outcome.error -eq 'permanent' -and $null -eq $r.outcome.retryAfterSec) ($r.outcome | ConvertTo-Json -Compress)
$r = Try-Run { Stop-MggItem -Retry -AfterSec 7 'later' }
Check 'H12 Stop-MggItem -Retry -AfterSec 7 -> Retry, retryAfterSec 7' ($r.outcome.outcome -eq 'Retry' -and $r.outcome.retryAfterSec -eq 7 -and $r.outcome.error -eq 'later') ($r.outcome | ConvertTo-Json -Compress)
$r = Try-Run { Stop-MggItem -Retry 'later' }
Check 'H12 Stop-MggItem -Retry without -AfterSec -> Retry, retryAfterSec null (the store default applies)' ($r.outcome.outcome -eq 'Retry' -and $null -eq $r.outcome.retryAfterSec)
$r = Try-Run { throw 'boom' }
Check 'H12 NC any other exception -> Error with the message' ($r.outcome.outcome -eq 'Error' -and $r.outcome.error -like 'boom*' -and $null -eq $r.outcome.retryAfterSec)
$r = Try-Run { & { param($x) Stop-MggItem -Fail 'deep' } 1 }
Check 'H12 a stop thrown from a nested script block keeps its outcome' ($r.outcome.outcome -eq 'Fail' -and $r.outcome.error -eq 'deep')
try { Stop-MggItem -Retry -AfterSec 30 'x' } catch { $o = Get-MggOutcome -ErrorRecord $_.Exception }
Check 'H12 Get-MggOutcome also takes the bare exception' ($o.outcome -eq 'Retry' -and $o.retryAfterSec -eq 30)
Start-Case
Add-Rule '.' (Ans 404 @{})
$r = Try-Run { Invoke-MggApi -Connector graph -Uri '/users?$filter=mail eq ''jane@contoso.com''&$skiptoken=SECRETTOKEN#frag' }
Check 'H12 the error text keeps host and path of the URL and drops the query string' ($r.outcome.error -like '*https://graph.microsoft.com/v1.0/users:*' -and $r.outcome.error -notmatch 'jane|SECRETTOKEN|filter|frag|\?') $r.outcome.error
$r = Try-Run { Invoke-MggApi -Connector graph -Uri 'http://graph.microsoft.com/v1.0/users?$select=secret' }
Check 'H12 the "not an https URL" text has no query string either' ($r.ex.Message -like 'not an https URL: http://graph.microsoft.com/v1.0/users' ) $r.ex.Message

Check 'no unexpected HTTP call in the last case' ($global:MggT.Unexpected -eq 0)

} catch {
    Check 'test script ran to the end' $false ("$($_.Exception.Message) at $($_.ScriptStackTrace -split "`r?`n" | Select-Object -First 1)")
} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep -ErrorAction SilentlyContinue
    [Environment]::SetEnvironmentVariable('MGG_TEST_PFX_PASSWORD', $null)
    if ($script:cert) {
        # New-SelfSignedCertificate can leave a copy in the intermediate store as well.
        foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($script:cert.Thumbprint)" -ErrorAction SilentlyContinue }
    }
    if ($tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
$left = @(Get-ChildItem Cert:\CurrentUser\My, Cert:\CurrentUser\CA -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq 'CN=mgg-http-test' })
Check 'cleanup: no test certificate left in the certificate stores' ($left.Count -eq 0) "left=$($left.Count)"
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
