# Test-ClientSecret.ps1 - sign-in with a sealed client secret (src\lib\Mgg.Http.psm1, src\lib\Mgg.Seal.psm1).
# The token endpoint is replaced by a global Invoke-RestMethod: no network, no tenant. A throwaway self-signed certificate
# (CN=mgg-clientsecret-test-*) is created in CurrentUser\My and removed, with its key, in the finally block. Invented data only.
#   pwsh -NoProfile -File tests\Test-ClientSecret.ps1        Exit code = number of failures.
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
function New-Sec([string]$t) { $s = [securestring]::new(); foreach ($c in $t.ToCharArray()) { $s.AppendChar($c) }; $s.MakeReadOnly(); $s }
function Get-Err([scriptblock]$Block) { try { & $Block | Out-Null; $null } catch { $_.Exception.Message } }

$global:MggCS = @{ Tok = [System.Collections.Generic.List[object]]::new(); Fail = $null }
function global:Invoke-RestMethod {
    param($Uri, $Method, $Body, $TimeoutSec, $ContentType)
    $c = $global:MggCS
    $seen = $Body; $enc = $false
    if ($Body -is [byte[]]) {      # the client-secret form arrives as BYTES (the secret is never a string in MGG): decode it here, as the token endpoint would
        $enc = $true; $seen = @{}
        foreach ($pair in ([Text.Encoding]::UTF8.GetString($Body) -split '&')) { $kv = $pair -split '=', 2; $seen[[uri]::UnescapeDataString($kv[0])] = [uri]::UnescapeDataString($kv[1]) }
    }
    $c.Tok.Add(@{ Uri = [string]$Uri; Method = [string]$Method; Body = $seen; Raw = $Body; Bytes = $enc; ContentType = [string]$ContentType })
    if ($c.Fail) { throw $c.Fail }
    @{ access_token = "tok-$($c.Tok.Count)"; expires_in = 3600 }
}

$script:certs = [System.Collections.Generic.List[string]]::new()
function New-TestCert([string]$Tag) {
    $c = New-SelfSignedCertificate -Subject "CN=mgg-clientsecret-test-$Tag-contoso" -CertStoreLocation 'Cert:\CurrentUser\My' -KeyExportPolicy NonExportable -NotAfter (Get-Date).AddDays(2) -KeyAlgorithm RSA -KeyLength 2048 -KeySpec Signature -KeyUsage DigitalSignature
    $script:certs.Add($c.Thumbprint); $c
}
function Remove-TestCert([string]$Thumb) {
    $c = Get-Item "Cert:\CurrentUser\My\$Thumb" -ErrorAction SilentlyContinue
    if (-not $c -or $c.Subject -notlike 'CN=mgg-clientsecret-test-*') { return }      # only certificates this test made
    try {
        if ($c.HasPrivateKey) { $k = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($c); if ($k -is [System.Security.Cryptography.RSACng]) { $k.Key.Delete() } }
    } catch { }
    try { Remove-Item "Cert:\CurrentUser\My\$Thumb" -DeleteKey -ErrorAction Stop } catch { }
    try { Remove-Item "Cert:\CurrentUser\My\$Thumb" -ErrorAction Stop } catch { }
}

$plain = 'Sup3r-Secret~Value.contoso!x9'
$tenantId = '22222222-2222-2222-2222-222222222222'; $clientId = '11111111-1111-1111-1111-111111111111'
$script:cert = $null
try {
    Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
    Import-Module (Join-Path $root 'src\lib\Mgg.Seal.psm1') -Force -DisableNameChecking
    $script:cert = New-TestCert 'one'; $t1 = $script:cert.Thumbprint
    $script:cert2 = New-TestCert 'two'; $t2 = $script:cert2.Thumbprint
    $sealedDef = Protect-MggSecret -Name 'auth.clientSecret' -Secret (New-Sec $plain) -Thumbprint $t1
    $sealedGraph = Protect-MggSecret -Name 'connectors.graph.auth.clientSecret' -Secret (New-Sec $plain) -Thumbprint $t1

    function New-Cfg($Auth, $Connectors = @{}, $Extra = @{}) {
        $c = @{ auth = $Auth; tenantName = 'contoso'; connectors = $Connectors; httpTimeoutSeconds = 30 }
        foreach ($k in $Extra.Keys) { $c[$k] = $Extra[$k] }
        $c
    }
    function Start-Case($Cfg) { $global:MggCS.Tok.Clear(); $global:MggCS.Fail = $null; Initialize-MggHttp -Config $Cfg }

    # ---- T: the token request
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef })
    $tok = Get-MggToken -Connector graph
    $q = $global:MggCS.Tok[0]; $b = $q.Body
    Check 'T1 client secret: grant_type=client_credentials, the opened secret in client_secret, scope and client_id, to the tenant''s token endpoint' ($tok -eq 'tok-1' -and $b.grant_type -eq 'client_credentials' -and $b.client_secret -ceq $plain -and $b.client_id -eq $clientId -and $b.scope -eq 'https://graph.microsoft.com/.default' -and $q.Uri -eq "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token" -and $q.Method -eq 'Post')
    Check 'T1 NC no client_assertion and no client_assertion_type in a client-secret request' (-not $b.ContainsKey('client_assertion') -and -not $b.ContainsKey('client_assertion_type'))
    Check 'T1 the sealed text is never the value sent' ($b.client_secret -notmatch 'mggseal')

    # R6: the form is sent as bytes made straight from the SecureString, with the right content type, and overwritten with zeros when the request is done
    Check 'T1 R6 the client-secret request is a byte[] form with Content-Type application/x-www-form-urlencoded (no string of the secret is made)' ($q.Bytes -and $q.ContentType -eq 'application/x-www-form-urlencoded')
    Check 'T1 R6 the form bytes were overwritten with zeros once the token request returned' ((@($q.Raw | Where-Object { $_ -ne 0 }).Count -eq 0) -and @($q.Raw).Count -gt 50)
    $odd = 'p&ss=w0rd +%/é€~!*(x)'
    $sealedOdd = Protect-MggSecret -Name 'auth.clientSecret' -Secret (New-Sec $odd) -Thumbprint $t1
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedOdd })
    $null = Get-MggToken -Connector graph
    Check 'T1 R6 a secret with & = + % / non-ASCII and punctuation is percent-encoded as UTF-8 and arrives intact' ($global:MggCS.Tok[0].Body.client_secret -ceq $odd -and $global:MggCS.Tok[0].Body.grant_type -eq 'client_credentials') $global:MggCS.Tok[0].Body.client_secret
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef })
    $null = Get-MggToken -Connector graph

    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; thumbprint = $t1 })
    $null = Get-MggToken -Connector graph
    $b = $global:MggCS.Tok[0].Body
    Check 'T2 certificate sign-in is unchanged: client_assertion (a JWT) and its type, no client_secret' ($b.grant_type -eq 'client_credentials' -and ([string]$b.client_assertion -split '\.').Count -eq 3 -and $b.client_assertion_type -match 'jwt-bearer' -and -not $b.ContainsKey('client_secret'))

    # a connector's own auth: spo with a secret while the default is a certificate, and the other way round
    $cfgMix = New-Cfg @{ tenantId = $tenantId; clientId = $clientId; thumbprint = $t1 } @{ graph = @{ auth = @{ clientSecret = $sealedGraph } }; powerbi = @{} }
    Start-Case $cfgMix
    $null = Get-MggToken -Connector graph; $null = Get-MggToken -Connector powerbi
    $g = $global:MggCS.Tok[0].Body; $p = $global:MggCS.Tok[1].Body
    Check 'T3 connectors.graph.auth.clientSecret: graph signs in with the secret (sealed under its own path), powerbi keeps the default certificate' ($g.client_secret -ceq $plain -and -not $g.ContainsKey('client_assertion') -and $p.client_assertion -and -not $p.ContainsKey('client_secret'))
    $cfgRev = New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef } @{ spo = @{ auth = @{ thumbprint = $t1 } } }
    Start-Case $cfgRev
    $null = Get-MggToken -Connector spo -SiteUrl 'https://contoso.sharepoint.com/sites/x'; $null = Get-MggToken -Connector graph
    Check 'T3 a connector with its own certificate does not inherit the default secret; one without an auth block does' ($global:MggCS.Tok[0].Body.client_assertion -and -not $global:MggCS.Tok[0].Body.ContainsKey('client_secret') -and $global:MggCS.Tok[1].Body.client_secret -ceq $plain)

    # sealed under another path: refused, with no secret in the text
    $cfgWrongPath = New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedGraph }
    Start-Case $cfgWrongPath
    $e = Get-Err { Get-MggToken -Connector graph }
    Check 'T4 a secret sealed for another setting name does not open here: clear error, no secret in it' ($e -match 'could not be opened' -and $e -notmatch [regex]::Escape($plain)) $e

    # sealCert: must be the certificate the text names
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef; sealCert = $t1.ToLower() })
    $null = Get-MggToken -Connector graph
    Check 'T5 sealCert that matches the sealing certificate (any case): signs in' ($global:MggCS.Tok.Count -eq 1)
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef; sealCert = $t2 })
    $e = Get-Err { Get-MggToken -Connector graph }
    Check 'T5 NC sealCert that names another certificate: refused before any request' ($e -match 'another certificate than sealCert' -and $global:MggCS.Tok.Count -eq 0) $e

    # ---- R: Resolve-MggSecretSetting
    $cfgR = @{ connectors = @{ x = @{ auth = @{ clientSecret = (Protect-MggSecret -Name 'connectors.x.auth.clientSecret' -Secret (New-Sec $plain) -Thumbprint $t1) } } } }
    $r = Resolve-MggSecretSetting -Config $cfgR -Path 'connectors.x.auth.clientSecret'
    Check 'R1 opens a sealed value (SecureString of the right length)' ($r -is [securestring] -and $r.Length -eq $plain.Length)
    $e = Get-Err { Resolve-MggSecretSetting -Config @{ a = @{ clientSecret = $plain } } -Path 'a.clientSecret' }
    Check 'R2 a plain value is refused by default, without printing it' ($e -match 'plain-text' -and $e -notmatch [regex]::Escape($plain)) $e
    $r = Resolve-MggSecretSetting -Config @{ allowPlainSecrets = $true; a = @{ clientSecret = $plain } } -Path 'a.clientSecret'
    Check 'R2 NC allowPlainSecrets true lets a plain value through (tests only)' ($r -is [securestring] -and $r.Length -eq $plain.Length)
    $ghost = 'mggseal:v1:' + ('AB' * 20) + ':' + [Convert]::ToBase64String([byte[]]::new(16)) + ':' + [Convert]::ToBase64String([byte[]]::new(12)) + ':' + [Convert]::ToBase64String([byte[]]::new(16)) + ':' + [Convert]::ToBase64String([byte[]]::new(5))
    $e = Get-Err { Resolve-MggSecretSetting -Config @{ a = @{ clientSecret = $ghost } } -Path 'a.clientSecret' }
    Check 'R3 the sealing certificate is not on this machine: a clear error that names the certificate' ($e -match 'was not found') $e
    $e = Get-Err { Resolve-MggSecretSetting -Config @{ a = @{} } -Path 'a.clientSecret' -Required }
    Check 'R3 a required secret that is absent: clear error' ($e -match 'required') $e

    # ---- V: validation (exactly one sign-in method per auth block)
    $base = @{ tenantId = $tenantId; clientId = $clientId }
    function With($h) { $x = @{} + $base; foreach ($k in $h.Keys) { $x[$k] = $h[$k] }; $x }
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{})) }
    Check 'V1 zero methods: error naming both choices' ($e -match 'needs one sign-in method' -and $e -match 'clientSecret') $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ thumbprint = $t1; clientSecret = $sealedDef })) }
    Check 'V2 two methods (thumbprint and clientSecret): error' ($e -match 'two sign-in methods') $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ pfxPath = 'x.pfx'; clientSecret = $sealedDef })) }
    Check 'V2 two methods (pfxPath and clientSecret): error' ($e -match 'two sign-in methods') $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ clientSecret = $plain })) }
    Check 'V3 a clientSecret that is not sealed, allowPlainSecrets not set: error, the value not in the text' ($e -match 'not sealed' -and $e -notmatch [regex]::Escape($plain)) $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ clientSecret = $plain }) @{} @{ allowPlainSecrets = $true }) }
    Check 'V3 NC with allowPlainSecrets true the same config is accepted' ($null -eq $e) $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ thumbprint = $t1 }) @{ graph = @{ auth = @{ thumbprint = $t1; clientSecret = $sealedGraph } } }) }
    Check 'V4 a connector''s own auth block with two methods: error names the block' ($e -match 'connectors\.graph\.auth' -and $e -match 'two sign-in methods') $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ thumbprint = $t1 }) @{ graph = @{ auth = @{ clientId = $clientId } } }) }
    Check 'V4 NC a connector block that names only an application id inherits the default method' ($null -eq $e) $e
    $e = Get-Err { Initialize-MggHttp -Config (New-Cfg (With @{ thumbprint = $t1 }) @{ graph = @{ auth = @{ clientSecret = $plain } } }) }
    Check 'V4 a connector''s own plain clientSecret is refused too' ($e -match 'connectors\.graph\.auth\.clientSecret is not sealed') $e

    # ---- L: the secret never appears in a log line, an error text or an outcome
    $texts = [System.Collections.Generic.List[string]]::new()
    Start-Case (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef })
    foreach ($msg in @("AADSTS7000215: Invalid client secret provided. Request body: client_secret=$plain&grant_type=client_credentials",
                       "the endpoint echoed {""client_secret"":""$plain"",""x"":1}", "sealed: $sealedDef", "just text $plain inside", "escaped $([uri]::EscapeDataString($plain))")) {
        $global:MggCS.Tok.Clear(); $global:MggCS.Fail = $msg
        try { $null = Get-MggToken -Connector graph -ForceRefresh } catch { $texts.Add([string]$_.Exception.Message); $texts.Add([string](Get-MggOutcome -ErrorRecord $_).error); $texts.Add(($_ | Out-String)) }
    }
    $all = $texts -join "`n"
    Check 'L1 a forced token error that echoes the secret (form, JSON, bare, escaped) or the sealed text: none of it is in the error, the outcome or the error record text' ($texts.Count -eq 15 -and $all -notmatch [regex]::Escape($plain) -and $all -notmatch [regex]::Escape([uri]::EscapeDataString($plain)) -and $all -notmatch 'mggseal:v1:' -and $all -match 'token request for connector graph failed') "$($texts.Count) texts"
    $h = Hide-MggSecretText "client_secret=$plain&x=1 and $sealedDef and {""client_secret"": ""$plain""}"
    Check 'L2 Hide-MggSecretText masks a client_secret value (form and JSON) and sealed text, and keeps the rest' ($h -notmatch [regex]::Escape($plain) -and $h -notmatch 'mggseal' -and $h -match 'x=1')
    $codeOnly = [IO.File]::ReadAllText((Join-Path $root 'src\lib\Mgg.Http.psm1'))
    $secLines = @($codeOnly -split "`r?`n" | Where-Object { $_ -match 'secretText|client_secret' -and $_ -match 'Write-(Host|Output|Verbose|Warning|Information)|Out-File|Add-Content|Set-Content|ConvertTo-Json' })
    Check 'L3 no line of the HTTP module that holds the secret writes it anywhere' ($secLines.Count -eq 0) ($secLines -join ' | ')
    # the opened secret is not kept: the token cache holds the token only
    $cache = & (Get-Module Mgg.Http) { ($script:Tokens | ConvertTo-Json -Depth 5 -Compress) + ($script:Cfg | ConvertTo-Json -Depth 5 -Compress) }
    Check 'L4 neither the token cache nor the kept config holds the opened secret' ($cache -notmatch [regex]::Escape($plain))

    # ---- X: Exchange Online refuses a secret clearly
    Import-Module (Join-Path $root 'src\lib\Mgg.Exo.psm1') -Force -DisableNameChecking
    $e = Get-Err { Connect-MggExo -Config @{ auth = @{ clientId = $clientId; clientSecret = $sealedDef }; tenantName = 'contoso' } }
    Check 'X1 Exchange Online app-only needs a certificate: a clientSecret gives a clear error' ($e -match 'needs a certificate' -and $e -notmatch [regex]::Escape($plain)) $e

    # ---- X2: SharePoint refuses a secret too (it inherits the default secret and has no certificate of its own)
    Initialize-MggHttp -Config (New-Cfg @{ tenantId = $tenantId; clientId = $clientId; clientSecret = $sealedDef } @{})
    $e = Get-Err { Get-MggToken -Connector spo -SiteUrl 'https://contoso.sharepoint.com/sites/x' }
    Check 'X2 SharePoint app-only refuses an inherited client secret with a clear error, no secret in the text' ($e -match 'SharePoint app-only sign-in needs a certificate' -and $e -notmatch [regex]::Escape($plain)) $e
}
finally {
    foreach ($t in $script:certs) { Remove-TestCert $t }
    Remove-Item function:global:Invoke-RestMethod -ErrorAction SilentlyContinue
    Remove-Variable MggCS -Scope Global -ErrorAction SilentlyContinue
}
$left = @($script:certs | Where-Object { Test-Path "Cert:\CurrentUser\My\$_" })
Check 'Z no test certificate is left behind' ($left.Count -eq 0)
Write-Host "$($script:pass) passed, $($script:fail) failed"
exit $script:fail
