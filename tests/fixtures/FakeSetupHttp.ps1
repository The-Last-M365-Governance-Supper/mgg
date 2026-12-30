# FakeSetupHttp.ps1 - a stand-in for the network, for the one sign-in test of the console's Set up (step 5). Dot-sourced by Start-MggConsole.ps1 -HttpFake
# (tests and screenshots only). It defines global Invoke-RestMethod (the token request) and Invoke-WebRequest (the read), the two commands Mgg.Http.psm1 calls,
# so no packet leaves the machine. What they answer is read from a JSON file named by $env:MGG_FAKE_HTTP, at every call, so a test can change it:
#   { "token": { "graph": "ok" | "<error text>", "spo": ..., "powerbi": ... },   "read": { "graph": 200 | 403 | 404 | 429 | 0, "spo": ..., "powerbi": ... } }
# A missing key means ok / 200. Every call (method and address) is appended to the file named by $env:MGG_FAKE_LOG, when it is set.
function global:Get-MggFakeScenario { $f = $env:MGG_FAKE_HTTP; if ($f -and (Test-Path -LiteralPath $f)) { [IO.File]::ReadAllText($f) | ConvertFrom-Json -AsHashtable } else { @{} } }
function global:Write-MggFakeLog([string]$Text) { if ($env:MGG_FAKE_LOG) { [IO.File]::AppendAllText($env:MGG_FAKE_LOG, $Text + [Environment]::NewLine) } }
function global:Get-MggFakeConnector([string]$Text) {
    if ($Text -match 'graph\.microsoft\.com') { return 'graph' }
    if ($Text -match 'analysis\.windows\.net|api\.powerbi\.com') { return 'powerbi' }
    'spo'
}
function global:Invoke-RestMethod {
    param($Uri, $Method, $Body, $TimeoutSec, $ContentType)
    $c = Get-MggFakeConnector ([string]$Body.scope)
    Write-MggFakeLog "TOKEN $Method $Uri scope=$c"
    $sc = Get-MggFakeScenario
    $e = if ($sc['token'] -is [System.Collections.IDictionary]) { [string]$sc['token'][$c] } else { '' }
    if ($e -and $e -ne 'ok') { throw $e }
    @{ access_token = 'fake-token'; expires_in = 3600 }
}
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    Write-MggFakeLog "$Method $Uri"
    $c = Get-MggFakeConnector ([string]$Uri)
    $sc = Get-MggFakeScenario
    $st = 200
    if ($sc['read'] -is [System.Collections.IDictionary] -and $null -ne $sc['read'][$c]) { $st = [int]$sc['read'][$c] }
    if ($st -eq 0) { throw 'The remote name could not be resolved' }
    $body = if ($st -ge 200 -and $st -lt 300) { '{"value":[{"id":"fake"}]}' } elseif ($st -eq 403) { '{"error":{"code":"Authorization_RequestDenied","message":"Insufficient privileges to complete the operation."}}' } else { '{"error":{"code":"Error","message":"fake"}}' }
    [pscustomobject]@{ StatusCode = $st; Content = $body; Headers = $(if ($st -eq 429) { @{ 'Retry-After' = '5' } } else { @{} }) }
}
