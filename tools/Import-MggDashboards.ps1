<#
.SYNOPSIS
Imports every dashboard of one or more reports into Grafana in one go.

.DESCRIPTION
Reads the dashboards of each report (ONE set per pack: reports\<report>\grafana-generated\*.json when the pack is switched, otherwise reports\<report>\grafana\*.json; never both; src\lib\Mgg.PackDashboards.ps1) and saves each one through the Grafana HTTP API.
A dashboard that already exists (same uid) is overwritten, so the script can be run again
after every change. Nothing else in Grafana is touched: no data sources, no users, no deletes.

The token is a Grafana service account token (Administration > Users and access >
Service accounts, role Editor). It is read from a file, sent only as a Bearer header
and never printed.

.EXAMPLE
pwsh -NoProfile -File tools\Import-MggDashboards.ps1 -TokenFile C:\secure\grafana-token.txt

.EXAMPLE
pwsh -NoProfile -File tools\Import-MggDashboards.ps1 -TokenFile C:\secure\grafana-token.txt -Report licences -Folder 'Governance' -WhatIf

Exit codes: 0 all saved, 1 at least one dashboard failed, 2 bad arguments or Grafana not reachable.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$TokenFile,
    [string[]]$Report,
    [string]$BaseUrl = 'http://localhost:3000',
    [string]$Folder,
    [string]$ReportsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports')
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $TokenFile)) { Write-Error "Token file not found: $TokenFile" -ErrorAction Continue; exit 2 }
$token = (Get-Content -LiteralPath $TokenFile -Raw).Trim()
if (-not $token) { Write-Error 'Token file is empty.' -ErrorAction Continue; exit 2 }
$headers = @{ Authorization = "Bearer $token" }
$BaseUrl = $BaseUrl.TrimEnd('/')
# The token is sent as a Bearer header: only over https, or to this computer (http on loopback).
$baseUri = $null
if (-not [uri]::TryCreate($BaseUrl, [UriKind]::Absolute, [ref]$baseUri) -or -not $baseUri.Host) { Write-Error "-BaseUrl is not an absolute URL: $BaseUrl" -ErrorAction Continue; exit 2 }
$isLoopback = $baseUri.IsLoopback -or $baseUri.Host -ieq 'localhost'
if ($baseUri.Scheme -ne 'https' -and -not ($baseUri.Scheme -eq 'http' -and $isLoopback)) {
    Write-Error "Refused: -BaseUrl $BaseUrl would send the Grafana token without encryption. Use https://, or http:// only for localhost / 127.0.0.1 / [::1]." -ErrorAction Continue; exit 2
}

# With "pwsh -File", "-Report apps,licences" arrives as ONE string: split on commas so both ways of calling give the same list.
$Report = @($Report | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
. (Join-Path $PSScriptRoot '..\src\lib\Mgg.PackDashboards.ps1')      # the rule: one set per pack (grafana-generated when switched, else grafana)
if (-not $Report) { $Report = @(Get-MggDashboardSets -ReportsPath $ReportsPath -Quiet | ForEach-Object Pack) }
$files = @(foreach ($r in $Report) {
    $set = Get-MggPackDashboardSet -PackPath (Join-Path $ReportsPath $r)
    if ($set.Source -eq 'none') { Write-Error "Report '$r' has no dashboards (no grafana or grafana-generated folder with JSON in $(Join-Path $ReportsPath $r))." -ErrorAction Continue; exit 2 }
    if ($set.Note) { Write-Host "NOTE  $($set.Note)" }
    Write-Host ('{0,-12} {1} ({2} dashboards)' -f $r, $set.Source, @($set.Files).Count)
    $set.Files
})
if ($files.Count -eq 0) { Write-Error 'No dashboard files found.' -ErrorAction Continue; exit 2 }

$folderUid = $null
try {
    if ($Folder) {
        $existing = @(Invoke-RestMethod -Uri "$BaseUrl/api/folders" -Headers $headers | Where-Object { $_.title -eq $Folder })
        if ($existing.Count -gt 0) { $folderUid = $existing[0].uid }
        elseif ($PSCmdlet.ShouldProcess($Folder, 'Create Grafana folder')) {
            $body = @{ title = $Folder } | ConvertTo-Json
            $folderUid = (Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/folders" -Headers $headers -ContentType 'application/json' -Body $body).uid
        }
    }
    else { $null = Invoke-RestMethod -Uri "$BaseUrl/api/org" -Headers $headers }
}
catch { Write-Error "Grafana at $BaseUrl did not accept the request: $($_.Exception.Message)" -ErrorAction Continue; exit 2 }

$failed = 0
foreach ($f in $files) {
    try {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        if (-not $d.uid) { throw 'the file has no uid' }
        $d | Add-Member -NotePropertyName id -NotePropertyValue $null -Force
        if (-not $PSCmdlet.ShouldProcess("$($d.uid) ($($f.Name))", 'Save dashboard')) { continue }
        $payload = @{ dashboard = $d; overwrite = $true; message = "Import-MggDashboards $($f.Name)" }
        if ($folderUid) { $payload.folderUid = $folderUid }
        $r = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/dashboards/db" -Headers $headers -ContentType 'application/json' -Body ($payload | ConvertTo-Json -Depth 100)
        '{0,-28} {1}  {2}{3}' -f $f.Name, $r.status, $BaseUrl, $r.url
    }
    catch {
        $failed++
        '{0,-28} FAILED  {1}' -f $f.Name, $_.Exception.Message
    }
}
"{0} dashboards, {1} failed" -f $files.Count, $failed
exit ([int]($failed -gt 0))
