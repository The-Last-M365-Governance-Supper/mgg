# Test-AppFederatedCredentials.ps1 - the optional feed graph-app-federated-credentials (whom applications trust without a secret). Real src\lib\Mgg.Http.psm1 with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced: no tenant call is possible. Invented data
# (contoso). Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
foreach ($m in 'Mgg.Runtime', 'Mgg.Http', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$global:AsT = @{ Calls = [System.Collections.Generic.List[string]]::new(); Headers = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Unexpected = 0; Gen = $null }
function global:Get-AsAnswer([string]$Uri, $Headers) {
    $c = $global:AsT; $c.Calls.Add($Uri); $c.Headers.Add($Headers)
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
function Reset-Mock { $c = $global:AsT; $c.Calls.Clear(); $c.Headers.Clear(); $c.Rules.Clear(); $c.Unexpected = 0; $c.Gen = $null; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers) { $global:AsT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = 'tok'; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-AsAnswer ([string]$Uri) $Headers
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}
$cert = $null
try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-appsettings-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{ tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one } }
    $tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
    $names = @('graph-app-federated-credentials')
    $col = @{}; foreach ($n in $names) { $col[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
    function Run-Feed($C, [hashtable]$Settings = @{}) {
        Invoke-MggCollectorItem -Collector $C -Item $null -Context @{ tenant = $tenant; feed = $C.Name; loadId = 1; settings = $Settings }
    }
    function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:AsT.Unexpected)" }
    function Setting($rows, [string]$Source, [string]$Name) { @($rows | Where-Object { $_.SourceObject -eq $Source -and $_.Setting -eq $Name })[0].Value }
    $guid = { param($n) '{0:x8}-0000-0000-0000-000000000001' -f $n }

    # ============================================================ H: headers
    $f = $col['graph-app-federated-credentials']
    Check 'H1 a sweep on graph, daily, one table; permission Application.Read.All alone, read-only' ($f.Shape -eq 'sweep' -and $f.CadenceMinutes -eq 1440 -and (@($f.Tables) -join ',') -eq 'Entra_AppFederatedCredential' -and $f.Permissions -eq 'Microsoft Graph Application.Read.All (application)')
    $f = $col['graph-app-federated-credentials']
    $ixF = (@($f.Indexes | ForEach-Object { "$($_.Table)($($_.Columns -join ', '))" }) -join ' ')
    Check 'H3 federated credentials: indexed on the application id (object id and application id)' ($ixF -match 'Entra_AppFederatedCredential\(ApplicationId\)' -and $ixF -match 'Entra_AppFederatedCredential\(AppId\)')
    Check 'H4 unverified details are marked VERIFY ON TENANT' (@($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'VERIFY ON TENANT' }).Count -eq 0)

    # ============================================================ D: federated identity credentials
    $fic = { param($i, $issuer, $subject) @{ id = (& $guid (1000 + $i)); name = "cred-$i"; issuer = $issuer; subject = $subject; audiences = @('api://AzureADTokenExchange'); description = "Credential $i" } }
    $appRow = { param($i, $creds) @{ id = (& $guid (2000 + $i)); appId = (& $guid (3000 + $i)); displayName = "App $i"; federatedIdentityCredentials = @($creds) } }
    Reset-Mock
    Add-Rule 'skiptoken=fic2' (Ans 200 @{ value = @((& $appRow 3 @((& $fic 3 'https://sts.contoso.example/' 'CaseSensitive/Subject')))) })
    Add-Rule 'federatedIdentityCredentials' (Ans 200 @{ value = @(
        (& $appRow 1 @((& $fic 1 'https://token.actions.githubusercontent.com' 'repo:contoso/portal:ref:refs/heads/main'), (& $fic 2 'https://login.microsoftonline.com/22222222-2222-2222-2222-222222222222/v2.0' 'a7a7a7a7-0000-0000-0000-000000000001'))),
        (& $appRow 2 @())) ; '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/applications?$skiptoken=fic2' })
    $r = Run-Feed $f
    $fr = @($r.rows['Entra_AppFederatedCredential'])
    Check 'D1 two pages: Done, no unexpected call, 2 requests; an application without credentials has no row' ($r.outcome -eq 'Done' -and $global:AsT.Calls.Count -eq 2 -and $global:AsT.Unexpected -eq 0 -and $fr.Count -eq 3 -and @($fr | Where-Object { $_.AppDisplayName -eq 'App 2' }).Count -eq 0) (Info $r)
    $u0 = $global:AsT.Calls[0]
    Check 'D2 the request: the applications list on v1.0, only applications that have credentials, credentials expanded, the largest page (999), the eventual consistency header' (
        $u0 -like 'https://graph.microsoft.com/v1.0/applications?*' -and $u0 -match 'federatedIdentityCredentials/\$count ne 0' -and $u0 -match '\$expand=federatedIdentityCredentials' -and $u0 -match '\$top=999' -and $u0 -match '\$count=true' -and $global:AsT.Headers[0]['ConsistencyLevel'] -eq 'eventual') $u0
    $c1 = @($fr | Where-Object { $_.Name -eq 'cred-1' })[0]
    Check 'D3 issuer and subject are landed as given (case, trailing slash, slashes), with audiences as JSON, name, description, the application ids' ($c1.Issuer -eq 'https://token.actions.githubusercontent.com' -and $c1.Subject -eq 'repo:contoso/portal:ref:refs/heads/main' -and $c1.Audiences -eq '["api://AzureADTokenExchange"]' -and $c1.Description -eq 'Credential 1' -and $c1.ApplicationId -eq (& $guid 2001) -and $c1.AppId -eq (& $guid 3001) -and $c1.CredentialId -eq (& $guid 1001) -and
        (@($fr | Where-Object { $_.Issuer -eq 'https://sts.contoso.example/' -and $_.Subject -eq 'CaseSensitive/Subject' }).Count -eq 1))
    # 5,000 applications, every one with a credential: requests
    Reset-Mock
    $global:AsT.Gen = {
        param($Uri)
        if ($Uri -notlike '*/applications?*') { return $null }
        $p = 0; if ($Uri -match 'skiptoken=big(\d+)') { $p = [int]$Matches[1] }
        $from = $p * 999; $to = [math]::Min($from + 999, 5000)
        $sb = [System.Text.StringBuilder]::new()
        $null = $sb.Append('{"value":[')
        for ($i = $from; $i -lt $to; $i++) {
            if ($i -gt $from) { $null = $sb.Append(',') }
            $null = $sb.Append('{"id":"app-').Append($i).Append('","appId":"cl-').Append($i).Append('","displayName":"App ').Append($i).Append('","federatedIdentityCredentials":[{"id":"f-').Append($i).Append('","name":"n","issuer":"https://issuer.example/').Append(($i % 7)).Append('","subject":"s-').Append($i).Append('","audiences":["api://AzureADTokenExchange"],"description":null}]}')
        }
        $null = $sb.Append(']')
        if ($to -lt 5000) { $null = $sb.Append(',"@odata.nextLink":"https://graph.microsoft.com/v1.0/applications?$skiptoken=big').Append($p + 1).Append('"') }
        $null = $sb.Append('}')
        @{ Status = 200; Content = $sb.ToString(); Headers = @{} }
    }
    $r = Run-Feed $f
    Check 'D4 5,000 applications that all have a credential: 6 requests (999 per page), 5,000 rows' ($r.outcome -eq 'Done' -and $global:AsT.Calls.Count -eq 6 -and @($r.rows['Entra_AppFederatedCredential']).Count -eq 5000) "calls=$($global:AsT.Calls.Count) rows=$(@($r.rows['Entra_AppFederatedCredential']).Count)"
    Reset-Mock
    Add-Rule 'federatedIdentityCredentials' (Ans 200 @{ value = @() })
    $r = Run-Feed $f @{ useFilter = 'false' }
    Check 'D5 useFilter false: no filter and no count in the address (every application is listed with its credentials expanded)' ($r.outcome -eq 'Done' -and $global:AsT.Calls[0] -notmatch 'filter' -and $global:AsT.Calls[0] -match 'expand=federatedIdentityCredentials')
    Reset-Mock
    Add-Rule "applications/$(& $guid 2001)/federatedIdentityCredentials" (Ans 200 @{ value = @((& $fic 1 'https://token.actions.githubusercontent.com' 's1')) })
    Add-Rule "applications/$(& $guid 2002)/federatedIdentityCredentials" (Ans 200 @{ value = @() })
    Add-Rule 'applications\?' (Ans 200 @{ value = @(@{ id = (& $guid 2001); appId = (& $guid 3001); displayName = 'App 1' }, @{ id = (& $guid 2002); appId = (& $guid 3002); displayName = 'App 2' }) })
    $r = Run-Feed $f @{ perApplication = 'true' }
    Check 'D6 perApplication true: the documented call, one per application (1 list + 2 calls), 1 row' ($r.outcome -eq 'Done' -and $global:AsT.Calls.Count -eq 3 -and @($r.rows['Entra_AppFederatedCredential']).Count -eq 1) (Info $r)
    Reset-Mock
    Add-Rule 'applications' (Ans 403 'denied')
    $r = Run-Feed $f
    Check 'D7 403: one line that names Application.Read.All, outcome Error, no rows' ($r.outcome -eq 'Error' -and $r.error -match 'Application\.Read\.All' -and $r.error -match '403' -and $r.error -notmatch "`n" -and @($r.rows['Entra_AppFederatedCredential']).Count -eq 0) $r.error

    foreach ($n in $names) {
        $t = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
        Check "Z1 ${n}: only reads: no -Method, -Body or -ReadPost, no Invoke-WebRequest, no Import-Module" ($t -notmatch '(?i)-Method\b|-Body\b|-ReadPost|Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
    }
}
finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-AsAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($s in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$s\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable AsT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
