# Test-ImportDashboards.ps1 - tools\Import-MggDashboards.ps1 refuses a BaseUrl that would send the token unencrypted to another computer.
# Only loopback addresses are used (a closed local port), so no request leaves this computer. Invented token.
#   pwsh -NoProfile -File tests\Test-ImportDashboards.ps1        Exit code = number of failures.
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$tool = Join-Path $root 'tools\Import-MggDashboards.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-test-import-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $tmp
try {
    $tok = Join-Path $tmp 'token.txt'; Set-Content -LiteralPath $tok -Value 'glsa_invented_token'
    function Invoke-Import([string]$Url) {
        $out = & pwsh -NoProfile -File $tool -TokenFile $tok -BaseUrl $Url -Report licences -WhatIf 2>&1 | Out-String
        @{ Exit = $LASTEXITCODE; Out = $out }
    }
    foreach ($u in 'http://grafana.contoso.example:3000', 'http://10.0.0.5:3000', 'http://contoso-grafana', 'http://localhost.contoso.example:3000', 'ftp://127.0.0.1/x') {
        $r = Invoke-Import $u
        Check "I1 [$u] is refused before any request" ($r.Exit -eq 2 -and $r.Out -match 'Refused: -BaseUrl') $r.Out
    }
    $r = Invoke-Import 'grafana'
    Check 'I2 a value that is not an absolute URL is refused' ($r.Exit -eq 2 -and $r.Out -match 'not an absolute URL') $r.Out
    foreach ($u in 'http://localhost:1', 'http://127.0.0.1:1', 'http://[::1]:1', 'https://127.0.0.1:1') {
        $r = Invoke-Import $u
        Check "I3 [$u] passes the check (the closed local port is what fails)" ($r.Out -notmatch 'Refused: -BaseUrl' -and $r.Out -match 'did not accept the request') $r.Out
    }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "$($script:pass) passed, $($script:fail) failed"
exit $script:fail
