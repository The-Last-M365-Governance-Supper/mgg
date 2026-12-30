<#
.SYNOPSIS  The home pages cost a few cursors however many packs have findings. Every pack is installed on one store, then three DUMMY packs with findings, an owner list and a kept table are generated
           and installed beside them (and a fourth later), and every panel of the home dashboards must stay under the cursor budget (tools\Get-MggPanelCursors.ps1). The home pages read two kept copies of the
           engine's contract views (Home_OpenActions = Mgg_Action, Home_OwnerRows = Mgg_Ownership; reports\home, depends-on-all.txt), not the unions of every pack.
.DESCRIPTION
Groups: A the copies agree with the contract views, also after another pack is installed (the refresh after an install) and after an import of an exception (stale by any setup import);
B the budget holds with all packs and three dummy packs, and with a fourth; C NEGATIVE CONTROL: the same dashboards reading Mgg_Action directly, as before, are over the budget with the same packs.
READS:  reports\*, tests\HomeFixture.ps1, tools\Get-MggPanelCursors.ps1, src\Install-MggReport.ps1, lib\sqlite. WRITES: temp folder only.
Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
$DriverPath = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'HomeFixture.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-hcb-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
function Q([string]$Db, [string]$Sql) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Sql) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Sql) { [int](Q $Db $Sql)[0].N }
function New-DummyPack([string]$ReportsDir, [int]$n) {
    $d = Join-Path $ReportsDir "dummy$n"; $null = New-Item -ItemType Directory -Force -Path $d
    $p = "Dummy$n"
    $sql = @"
-- A generated pack for tests\Test-HomeCursorBudget.ps1: findings, an owner list and a kept table, shaped like the real packs (a rule view with a Mode, ActionAll, Action, Ownership).
DROP VIEW IF EXISTS ${p}_Rule;
CREATE VIEW ${p}_Rule AS
SELECT 'D$n-A' AS Rule, 'Dummy rule A' AS Title, 2 AS Priority, 1 AS Enabled, 'Default' AS Source, 'On' AS Mode
UNION ALL SELECT 'D$n-B', 'Dummy rule B', 3, 1, 'Default', 'On';

DROP VIEW IF EXISTS ${p}_ActionAll;
CREATE VIEW ${p}_ActionAll AS
WITH v(n) AS (VALUES (1), (2), (3), (4), (5), (6), (7), (8), (9), (10), (11), (12))
SELECT 'dummy$n' AS Pack, CASE WHEN n % 2 = 0 THEN 'D$n-A' ELSE 'D$n-B' END AS Rule, CASE WHEN n % 2 = 0 THEN 2 ELSE 3 END AS Priority, 'Thing' AS ObjectType,
       'dummy$n-' || n AS ObjectKey, 'Thing ' || n AS ObjectName, 'Detail ' || n AS Detail, 'Check first, then act.' AS WhatToDo
FROM v;

DROP VIEW IF EXISTS ${p}_Action;
CREATE VIEW ${p}_Action AS
SELECT a.Pack, a.Rule, a.Priority, a.ObjectType, a.ObjectKey, a.ObjectName, a.Detail, a.WhatToDo
FROM ${p}_ActionAll AS a
WHERE a.Rule NOT IN (SELECT Rule FROM ${p}_Rule WHERE Mode = 'Observe');

DROP VIEW IF EXISTS ${p}_Ownership;
CREATE VIEW ${p}_Ownership AS
SELECT 'dummy$n' AS Pack, 'Thing' AS ObjectType, ObjectKey, ObjectName, 'person' || (n % 3) AS PersonKey, 'Person ' || (n % 3) AS PersonName, 'Active' AS PersonState, 1 AS OwnerCount, 1 AS IsSoleOwner
FROM (SELECT ObjectKey, ObjectName, CAST(substr(ObjectKey, instr(ObjectKey, '-') + 1) AS INTEGER) AS n FROM ${p}_ActionAll);
"@
    [IO.File]::WriteAllText((Join-Path $d 'views.sql'), $sql, [Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $d 'kept.txt'), "${p}_ActionAll: (ObjectKey)`n", [Text.UTF8Encoding]::new($false))
}
function Install([string]$Cfg, [string]$Report) { $o = & pwsh -NoProfile -File $installer -ConfigPath $Cfg -Report $Report 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o } }
function Measure-Home([string]$Db, [string]$ReportsPath) {
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Get-MggPanelCursors.ps1') -Database $Db -Report home -ReportsPath $ReportsPath -Top 3 2>&1 | Out-String
    $m = [regex]::Match($o, 'real maximum: (\d+) cursors'); [pscustomobject]@{ Max = $(if ($m.Success) { [int]$m.Groups[1].Value } else { -1 }); Text = $o }
}
try {
    # all the real packs (reports copied: the dummy packs live beside them, nothing is written into the repository)
    $reports = Join-Path $tmp 'reports'; $null = New-Item -ItemType Directory -Force -Path $reports
    Copy-Item -Path (Join-Path $root 'reports\*') -Destination $reports -Recurse
    $db = Join-Path $tmp 'hcb.db'
    New-HomeFixture -Path $db -DriverPath $DriverPath
    $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $bad = @()
    foreach ($p in 'identity', 'licences', 'apps', 'mailboxes', 'sites', 'rooms', 'retention', 'groups', 'service', 'copilot', 'powerbi', 'home') { $r = Install $cfg $p; if ($r.Code -ne 0) { $bad += "$p exit $($r.Code): $($r.Output.Substring(0, [Math]::Min(300, $r.Output.Length)))" } }
    Check 'A0 every real pack and the home pack install on the fixture store' ($bad.Count -eq 0) ($bad -join ' | ')
    $kept = (Q $db "SELECT Name, Landing, SetupKeys FROM KeptResult WHERE Report = 'home' ORDER BY Position")
    Check 'A1 the home pack keeps Home_OpenActions and Home_OwnerRows (and the engine-named Mgg_ViewBasis, Mgg_ViewFeedState, Mgg_RuleStateKept and Mgg_PackFreshnessKept), registered as depending on every landing and setup table' ($kept.Count -eq 6 -and @($kept | Where-Object { $_.Landing -ne '*' -or $_.SetupKeys -ne '*' }).Count -eq 0) ($kept | ConvertTo-Json -Compress)
    Check 'A2 the copies are the contract views (same rows) and not stale' ((N $db 'SELECT COUNT(*) AS N FROM Home_OpenActions') -eq (N $db 'SELECT COUNT(*) AS N FROM Mgg_Action') -and (N $db 'SELECT COUNT(*) AS N FROM Home_OwnerRows') -eq (N $db 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -and (N $db "SELECT COUNT(*) AS N FROM Mgg_KeptResult WHERE Name LIKE 'Home_%' AND Stale = 1") -eq 0)
    $a0 = N $db 'SELECT COUNT(*) AS N FROM Mgg_Action'
    $m0 = Measure-Home $db $reports
    Check "B0 the home panels with every pack installed: $($m0.Max) cursors (budget 320)" ($m0.Max -gt 0 -and $m0.Max -le 126)   # 120 before round 15; 123 since: the staleness test of the status tables (Mgg_KeptResult) reads Load and Mgg_PackFeed $m0.Text

    # three dummy packs with findings, installed one after the other
    foreach ($n in 1, 2, 3) { New-DummyPack $reports $n; $r = Install $cfg "dummy$n"; if ($r.Code -ne 0) { $bad += "dummy$n exit $($r.Code): $($r.Output.Substring(0, [Math]::Min(300, $r.Output.Length)))" } }
    Check 'A3 three dummy packs install' ($bad.Count -eq 0) ($bad -join ' | ')
    Check "A4 an install of another pack refreshes the copies: Mgg_Action grew by the dummy findings ($a0 to $(N $db 'SELECT COUNT(*) AS N FROM Mgg_Action')) and Home_OpenActions says the same" ((N $db 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq $a0 + 36 -and (N $db 'SELECT COUNT(*) AS N FROM Home_OpenActions') -eq $a0 + 36 -and (N $db "SELECT COUNT(*) AS N FROM Home_OwnerRows WHERE Pack LIKE 'dummy%'") -eq 36)
    $m3 = Measure-Home $db $reports
    Check "B1 with three dummy packs with findings the highest home panel opens $($m3.Max) cursors (budget 320), and no more than $($m0.Max + 20) (the cost does not follow the number of packs)" ($m3.Max -gt 0 -and $m3.Max -le 320 -and $m3.Max -le $m0.Max + 20) $m3.Text
    New-DummyPack $reports 4; $r = Install $cfg 'dummy4'
    $m4 = Measure-Home $db $reports
    Check "B2 and with a fourth: $($m4.Max) cursors" ($r.Code -eq 0 -and $m4.Max -gt 0 -and $m4.Max -le $m0.Max + 20) $m4.Text

    # an exception imported later changes the open list: the copy follows (stale after any setup import, rebuilt before it is read)
    $st = Open-MggStore -Path $db -DriverPath $DriverPath
    try { $stale0 = @(Get-MggKeptResult -Store $st | Where-Object { $_.Name -eq 'Home_OpenActions' })[0].Stale; Set-MggMeta -Store $st -Key 'SetupTableUtc:exception' -Value ([datetime]::UtcNow.AddMinutes(5).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")); $stale1 = @(Get-MggKeptResult -Store $st | Where-Object { $_.Name -eq 'Home_OpenActions' })[0].Stale }
    finally { Close-MggStore -Store $st }
    Check 'A5 the copies are stale after any setup import (a table that depends on everything)' ([int]$stale0 -eq 0 -and [int]$stale1 -eq 1) "before $stale0, after $stale1"
    $st = Open-MggStore -Path $db -DriverPath $DriverPath
    try { $order = @(Get-MggKeptResult -Store $st | ForEach-Object { $_.Name }) } finally { Close-MggStore -Store $st }
    Check 'A6 the copies are built after every other kept table (the last six of the list)' (@($order[-6..-1]) -join ',' -eq 'Home_OpenActions,Home_OwnerRows,Mgg_PackFreshnessKept,Mgg_RuleStateKept,Mgg_ViewFeedState,Mgg_ViewBasis') ($order[-6..-1] -join ',')

    # C the same dashboards reading the unions, as before: over the budget with the same packs
    $old = Join-Path $tmp 'oldreports'; $null = New-Item -ItemType Directory -Force -Path $old; Copy-Item -Path (Join-Path $reports '*') -Destination $old -Recurse
    foreach ($f in @((Get-MggPackDashboardSet -PackPath (Join-Path $old 'home')).Files)) { [IO.File]::WriteAllText($f.FullName, ([IO.File]::ReadAllText($f.FullName)).Replace('Home_OpenActions', 'Mgg_Action').Replace('Home_OwnerRows', 'Mgg_Ownership')) }
    $mo = Measure-Home $db $old
    Check "C1 NEGATIVE CONTROL: the home dashboards reading Mgg_Action and Mgg_Ownership directly open $($mo.Max) cursors with the same packs, far more than $($m4.Max)" ($mo.Max -gt $m4.Max * 2) $mo.Text
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-HomeCursorBudget: {0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
