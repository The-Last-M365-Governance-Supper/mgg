<#
.SYNOPSIS  Paging helper and error codes of src\lib\Mgg.Http.psm1: Invoke-MggPaged / Get-MggAll guards (repeated next link, empty pages that carry a next link, run deadline, top-level array), and the parsed error code.
READS:  src\lib\Mgg.Http.psm1. Invoke-WebRequest, Invoke-RestMethod and Start-Sleep are replaced by global functions; no network call is possible.
WRITES: one self-signed test certificate in the current user's store, removed at the end. Exit code = number of failed checks.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }

$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Unexpected = 0 }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) @{ access_token = 'tok-test'; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT; $c.Calls.Add(@{ Uri = [string]$Uri; Headers = $Headers })
    if ($c.Calls.Count -gt 300) { throw 'runaway: more than 300 calls (a paging guard is missing)' }
    foreach ($r in $c.Rules) {
        if ([string]$Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Uri"; Headers = @{} }
}
function Reset-Mock { $global:MggT.Calls.Clear(); $global:MggT.Rules.Clear(); $global:MggT.Unexpected = 0 }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function Calls([string]$Pattern = '.') { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }
function Try-Run([scriptblock]$Sb) { try { $v = & $Sb; @{ ok = $true; value = $v } } catch { @{ ok = $false; err = $_; ex = $_.Exception; outcome = (Get-MggOutcome -ErrorRecord $_) } } }

$cert = $null
try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-paging-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = { param($extra) $h = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }; foreach ($k in $extra.Keys) { $h[$k] = $extra[$k] }; $h }
    function Start-Case([hashtable]$Graph = @{}) {
        Reset-Mock; Set-MggHttpDeadline $null
        Initialize-MggHttp -Config @{ auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
            tenantName = 'contoso'; userAgent = 'NONISV|Contoso|mgg-test/1.0'; httpTimeoutSeconds = 30
            connectors = @{ graph = (& $one $Graph); spo = (& $one @{}); powerbi = (& $one @{}) } }
    }
    $gl = 'https://graph.microsoft.com/v1.0/'

    # ---- G1 a repeated next link
    Start-Case
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = $gl + 'groups' })
    $r = Try-Run { Invoke-MggPaged -Connector graph -Uri '/groups' }
    Check 'G1 Invoke-MggPaged: a next link that repeats is an error and stops after one call' (-not $r.ok -and $r.ex.Message -match 'paging loop' -and (Calls).Count -eq 1)

    # ---- G2 pages that are empty but carry a next link
    Start-Case
    for ($i = 1; $i -le 30; $i++) { Add-Rule "[?&]\`$skiptoken=$i`$" (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + "groups?`$skiptoken=$($i + 1)" }) }
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups\?.*filter' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=1' })
    $r = Try-Run { Invoke-MggPaged -Connector graph -Uri '/groups?$filter=startsWith(displayName,''x'')' }
    Check 'G2 25 pages in a row without values but with a next link: an error that names the URL and the select list' (-not $r.ok -and $r.ex.Message -match 'groups' -and $r.ex.Message -match 'select' -and $r.ex.Message -match '25' -and (Calls).Count -eq 25) "ok=$($r.ok) calls=$((Calls).Count) $($r.err)"
    Check 'G2 the error ends the load (Fail: a list that may be incomplete is never a Complete one)' ($r.outcome.outcome -eq 'Fail')
    Start-Case @{ maxEmptyPages = 3 }
    Add-Rule '[?&]\$skiptoken=1$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=3' })
    Add-Rule '[?&]\$skiptoken=3$' (Ans 200 @{ value = @(@{ n = 7 }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=1' })
    $r = Try-Run { @(Invoke-MggPaged -Connector graph -Uri '/groups') }
    Check 'G2 NC the setting maxEmptyPages is the limit: 3 empty pages in a row with a limit of 3 is an error (the 4th page with data is never asked)' (-not $r.ok -and (Calls).Count -eq 3) "ok=$($r.ok) calls=$((Calls).Count)"
    Start-Case @{ maxEmptyPages = 4 }
    Add-Rule '[?&]\$skiptoken=1$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=3' })
    Add-Rule '[?&]\$skiptoken=3$' (Ans 200 @{ value = @(@{ n = 7 }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=1' })
    $r = Try-Run { @(Invoke-MggPaged -Connector graph -Uri '/groups') }
    Check 'G2 NC empty pages below the limit are fine when data follows' ($r.ok -and @($r.value).Count -eq 1 -and @($r.value)[0]['n'] -eq 7) "ok=$($r.ok) $($r.err)"
    Start-Case
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(@{ n = 2 }) })
    Add-Rule '[?&]\$skiptoken=1$' (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups$' (Ans 200 @{ value = @(); '@odata.nextLink' = $gl + 'groups?$skiptoken=1' })
    $r = Try-Run { @(Get-MggAll -Connector graph -Uri '/groups') }
    Check 'G2 Get-MggAll has the same guards and a data page resets the count' ($r.ok -and @($r.value).Count -eq 2)

    # ---- G3 the run deadline between pages
    Start-Case
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(@{ n = 2 }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    Set-MggHttpDeadline ([datetime]::UtcNow.AddMinutes(-1))
    $r = Try-Run { Get-MggAll -Connector graph -Uri '/groups' }
    Check 'G3 the deadline is passed: the first page is read, the second is not asked for, and the list ends as a Retry (never as a complete list)' (-not $r.ok -and (Calls).Count -eq 1 -and $r.outcome.outcome -eq 'Retry' -and $r.ex.Message -match 'time is used up') "ok=$($r.ok) calls=$((Calls).Count) $($r.outcome.outcome)"
    Set-MggHttpDeadline ([datetime]::UtcNow.AddHours(1))
    Reset-Mock
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(@{ n = 2 }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    $r = Try-Run { @(Get-MggAll -Connector graph -Uri '/groups') }
    Check 'G3 NC a deadline in the future does not stop the paging' ($r.ok -and @($r.value).Count -eq 2)
    Set-MggHttpDeadline $null

    # ---- G4 a top-level array answer to a direct caller
    Start-Case
    Add-Rule 'graph\.microsoft\.com/v1\.0/things' (Ans 200 '[{"id":"a"},{"id":"b"}]')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/things' }
    Check 'G4 Invoke-MggApi: a bare array answer is an error for a caller that expects an object' (-not $r.ok -and $r.ex.Message -match 'not an object' -and $r.outcome.outcome -eq 'Fail') "ok=$($r.ok) $($r.err)"
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/things' -AllowArray }
    Check 'G4 NC -AllowArray names the endpoints that answer a list' ($r.ok -and @($r.value.Body).Count -eq 2)
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/things' -NotJson }
    Check 'G4 NC -NotJson (CSV reports) is not looked at as JSON' ($r.ok)

    # ---- G5 an allowed first status, and later pages
    Start-Case
    Add-Rule 'graph\.microsoft\.com/v1\.0/users/gone/owners' (Ans 404 '{"error":{"code":"Request_ResourceNotFound","message":"Resource ''gone'' does not exist"}}')
    $res = @{}
    $v = @(Invoke-MggPaged -Connector graph -Uri '/users/gone/owners' -AllowStatus 404 -Result $res)
    Check 'G5 an allowed 404 on the first page: nothing read, status and the service''s error code in the result' ($v.Count -eq 0 -and $res.status -eq 404 -and $res.code -eq 'Request_ResourceNotFound' -and $res.pages -eq 1) ($res | ConvertTo-Json -Compress)
    Start-Case
    Add-Rule '[?&]\$skiptoken=2$' (Ans 404 '{"error":{"code":"Request_ResourceNotFound"}}')
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    $r = Try-Run { Invoke-MggPaged -Connector graph -Uri '/groups' -AllowStatus 404 }
    Check 'G5 a 404 on a LATER page is an error even when 404 is allowed (only the first page may say "gone")' (-not $r.ok -and $r.ex.Status -eq 404)
    Start-Case
    Add-Rule '[?&]\$skiptoken=2$' (Ans 200 @{ value = @(@{ n = 3 }) })
    Add-Rule 'graph\.microsoft\.com/v1\.0/groups' (Ans 200 @{ value = @(@{ n = 1 }, @{ n = 2 }); '@odata.nextLink' = $gl + 'groups?$skiptoken=2' })
    $res = @{}
    $v = @(Invoke-MggPaged -Connector graph -Uri '/groups' -MaxValues 2 -Result $res)
    Check 'G5 -MaxValues: stops after the page that reaches it and says the list was capped' ($v.Count -eq 2 -and $res.capped -eq $true -and (Calls).Count -eq 1)

    # ---- E parsed error codes
    Start-Case
    Add-Rule 'graph\.microsoft\.com/v1\.0/deltaq' (Ans 410 '{"error":{"code":"syncStateNotFound","message":"The sync state generation is not found."}}')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/deltaq' }
    Check 'E1 the Graph error code is its own field next to the status, and in the outcome' (-not $r.ok -and $r.ex.Code -eq 'syncStateNotFound' -and $r.ex.Status -eq 410 -and $r.outcome.errorCode -eq 'syncStateNotFound' -and $r.outcome.status -eq 410) "code=$($r.ex.Code)"
    Start-Case
    Add-Rule 'sharepoint\.com/sites/x/_api/web' (Ans 403 '{"odata.error":{"code":"-2147024891, System.UnauthorizedAccessException","message":{"lang":"en-US","value":"Access denied."}}}')
    $r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'https://contoso.sharepoint.com/sites/x' -Uri '/_api/web' }
    Check 'E1 the SharePoint odata.error.code is read too' (-not $r.ok -and $r.ex.Code -like '-2147024891*' -and $r.outcome.errorCode -like '-2147024891*') "code=$($r.ex.Code)"
    Start-Case
    Add-Rule 'sharepoint\.com/sites/x/_api/web' (Ans 404 '{"error":{"code":"itemNotFound"}}')
    $r = Try-Run { Invoke-MggApi -Connector spo -SiteUrl 'https://contoso.sharepoint.com/sites/x' -Uri '/_api/web' -AllowStatus 404 }
    Check 'E1 an allowed 404 carries its code' ($r.ok -and $r.value.Status -eq 404 -and $r.value.Code -eq 'itemNotFound')
    Start-Case
    Add-Rule 'graph\.microsoft\.com/v1\.0/broken' (Ans 500 '<html>boom</html>')
    $r = Try-Run { Invoke-MggApi -Connector graph -Uri '/broken' }
    Check 'E1 NC an error body that is not JSON has an empty code, not a crash' (-not $r.ok -and $r.ex.Code -eq '' -and $r.outcome.status -eq 500)
}
finally { if ($cert) { Remove-Item -LiteralPath ('Cert:\CurrentUser\My\' + $cert.Thumbprint) -ErrorAction SilentlyContinue } }
Write-Host "$script:pass passed, $script:fail failed"
exit $script:fail
