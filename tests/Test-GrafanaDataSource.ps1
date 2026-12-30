<#
.SYNOPSIS  The shipped Grafana data source settings are the measured ones, and no shipped dashboard refreshes by itself faster than once a minute.
READS:  grafana\provisioning\datasources\mgg.yaml, grafana\README.md, src\Start-MggConsole.ps1 (the path option Set up shows), tools\Test-MggDashboardQueries.ps1, reports\*\grafana\*.json.
WRITES: nothing. No store, no Grafana, no network. Exit code = number of failed checks.
Measured on a Grafana 13.4.0 (plugin frser-sqlite-datasource 4.1.3, SQLite 3.54.1), 74 dashboards, 915 panel queries per pass: with mode=ro and no busy timeout 45 to 62 "database is locked (261)"
errors per pass (idle store, a live reinstall loop, after a killed writer); with query_only(1), busy_timeout(10000), temp_store(2) and no mode=ro: zero lock errors in every case.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$opts = '_pragma=query_only(1)', '_pragma=busy_timeout(10000)', '_pragma=temp_store(2)'
$yaml = [IO.File]::ReadAllText((Join-Path $root 'grafana\provisioning\datasources\mgg.yaml'))
$po = [regex]::Match($yaml, '(?m)^\s*pathOptions:\s*"([^"]*)"').Groups[1].Value
Check 'G1 the provisioned data source has the three options (query_only(1), busy_timeout(10000), temp_store(2))' (@($opts | Where-Object { $po -notlike "*$_*" }).Count -eq 0) $po
Check 'G2 ... and no mode=ro and no immutable=1' ($po -notmatch 'mode=ro|immutable') $po
foreach ($f in 'src\Start-MggConsole.ps1', 'tools\Test-MggDashboardQueries.ps1') {
    $t = [IO.File]::ReadAllText((Join-Path $root $f))
    $m = [regex]::Matches($t, "pathOptions\s*=\s*'([^']*)'") | ForEach-Object { $_.Groups[1].Value }
    Check "G3 $f offers the same path options (no mode=ro)" ($m.Count -ge 1 -and @($m | Where-Object { $o = $_; @($opts | Where-Object { $o -notlike "*$_*" }).Count -ne 0 -or $o -match 'mode=ro|immutable' }).Count -eq 0) ($m -join ' | ')
}
$readme = [IO.File]::ReadAllText((Join-Path $root 'grafana\README.md'))
Check 'G4 the README names the three options and says the Grafana account needs write access to the store folder (the first query creates the -wal and -shm files, also with mode=ro)' (@($opts | Where-Object { $readme -notlike "*$_*" }).Count -eq 0 -and $readme -match '(?i)write \(modify\) access to the store''s FOLDER|write access to the store folder' -and $readme -match '(?i)45 to 62')
$bad = @(Get-MggPackDashboardFiles -ReportsPath (Join-Path $root 'reports') -Quiet | ForEach-Object { $j = [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -Depth 100; $r = [string]$j.refresh; if ($r -and $r -match '^\d+(ms|s)$' -or ($r -match '^(\d+)m$' -and [int]$Matches[1] -lt 1)) { "$($_.Name)=$r" } })
Check 'G5 no shipped dashboard refreshes by itself faster than once a minute (the shipped ones have no auto-refresh at all)' ($bad.Count -eq 0) ($bad -join ', ')
Check 'G6 the README recommends no auto-refresh below 1 minute while a pass runs' ($readme -match '(?i)auto-refresh' -and $readme -match '(?i)1 minute|one minute')
# G7: no tracked document or provisioning file RECOMMENDS mode=ro for the data source. A mention is allowed only as a warning against it (the line says not/never/no/without/instead/old/strictly/measured/cause).
function Find-ModeRoAdvice([string]$Text) {
    # an occurrence of mode=ro counts as advice unless a warning word stands in the 130 characters before it (not, never, no, instead, old, strictly, measured, cause, with, and)
    $hits = foreach ($l in ($Text -split "`r?`n")) {
        foreach ($m in [regex]::Matches($l, 'mode=ro')) {
            $before = $l.Substring([Math]::Max(0, $m.Index - 130), [Math]::Min(130, $m.Index))
            if ($before -notmatch '(?i)\bnot\b|\bnever\b|\bno\b|instead|\bold\b|strictly|measured|cause|\bwith\b|what mode=ro|means') { $l; break }
        }
    }
    @($hits)
}
$skipDirs = '\\(\.git|lib|demo|logs|tests|exports|store)\\'
$docs = @(Get-ChildItem -LiteralPath $root -Recurse -File -Include *.md, *.yaml, *.yml, *.html, *.json, *.ps1 -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch $skipDirs -and $_.Name -ne 'mgg.demo.json' })
$advice = @($docs | ForEach-Object { $f = $_; Find-ModeRoAdvice ([IO.File]::ReadAllText($f.FullName)) | ForEach-Object { $f.FullName.Substring($root.Length + 1) + ': ' + $_.Trim().Substring(0, [Math]::Min(120, $_.Trim().Length)) } })
Check "G7 no tracked document or provisioning file recommends mode=ro for the data source ($($docs.Count) files read)" ($docs.Count -ge 50 -and $advice.Count -eq 0) ($advice -join ' | ')
Check 'G7 NC the old README sentence (path option mode=ro&_pragma=temp_store(2)) is caught' (@(Find-ModeRoAdvice '- **Grafana.** Tested: Grafana OSS 13.4 with the frser-sqlite-datasource plugin 4.1.3 (older versions not tried); on a hardened Windows host see the Microsoft Defender note in `grafana\README.md`. A SQLite data source on the store file (path option `mode=ro&_pragma=temp_store(2)`, without it heavier queries fail').Count -eq 1)
Check 'G7 NC pathOptions: "mode=ro" in a provisioning file is caught' (@(Find-ModeRoAdvice 'pathOptions: "mode=ro&_pragma=temp_store(2)"').Count -eq 1)
Check 'G7 the warnings against mode=ro are not flagged' (@(Find-ModeRoAdvice 'Use this and **not** `mode=ro`: a strictly read-only connection').Count -eq 0)
Write-Host ''
Write-Host "Test-GrafanaDataSource: $script:pass passed, $script:fail failed"
exit $script:fail
