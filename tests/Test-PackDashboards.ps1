# Test-PackDashboards.ps1 - the rule for "the dashboards of a pack" (src\lib\Mgg.PackDashboards.ps1) and every tool that follows it, proved on a FIXTURE tree
# (nothing real is moved or generated): a pack with only a hand-made folder (unswitched), a pack with only a grafana-generated folder (switched: its hand-made folder is gone)
# and a pack with both (in transition: the hand-made set wins, and says so). For each: the set the helper gives, the export for provisioning, the import (against a fake
# Grafana on loopback, so what is saved is seen), the footer updater and the Pipeline listing (tests\Test-Console.ps1 PL5b) pick ONE set, never both.
# No tenant, no network (loopback only). Needs nothing from lib\sqlite. Exit code = number of failures.
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red } }
$utf8 = [Text.UTF8Encoding]::new($false)
$footerOld = 'Moises Governance Grid 0.0.1 - X Domino Consulting'

function New-FixtureDashboard([string]$Folder, [string]$File, [string]$Uid, [string]$Footer) {
    $d = [ordered]@{
        id = $null; uid = $Uid; title = "Fixture $Uid"; tags = @('mgg'); schemaVersion = 39; version = 1
        templating = @{ list = @(@{ type = 'datasource'; name = 'ds'; label = 'Data source'; query = 'frser-sqlite-datasource' }) }
        panels = @(
            [ordered]@{ id = 1; type = 'text'; title = 'About'; gridPos = [ordered]@{ h = 4; w = 24; x = 0; y = 0 }; options = [ordered]@{ mode = 'markdown'; content = 'x' } }
            [ordered]@{ id = 2; type = 'text'; title = ''; description = 'mgg-footer'; transparent = $true; gridPos = [ordered]@{ h = 2; w = 24; x = 0; y = 4 }; options = [ordered]@{ mode = 'markdown'; content = $Footer } })
    }
    $null = New-Item -ItemType Directory -Force -Path $Folder
    [IO.File]::WriteAllText((Join-Path $Folder $File), ($d | ConvertTo-Json -Depth 20), $utf8)
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-packdash-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp
$job = $null
try {
    # ---- the fixture: a small pack copied from the tree (unswitched), a switched pack, a pack in transition
    $rep = Join-Path $tmp 'reports'; $null = New-Item -ItemType Directory -Path $rep
    Copy-Item -LiteralPath (Join-Path $root 'reports\copilot') -Destination (Join-Path $rep 'handpack') -Recurse      # unswitched: its real hand-made dashboards
    $handNames = @(Get-ChildItem -LiteralPath (Join-Path $rep 'handpack\grafana') -Filter *.json | ForEach-Object Name | Sort-Object)
    $sw = Join-Path $rep 'switched'; $null = New-Item -ItemType Directory -Path $sw
    foreach ($n in 'one', 'two', 'three') { New-FixtureDashboard (Join-Path $sw 'grafana-generated') "switched-$n.json" "mggp_switched_$n" $footerOld }
    $tr = Join-Path $rep 'transition'; $null = New-Item -ItemType Directory -Path $tr
    foreach ($n in 'a', 'b') { New-FixtureDashboard (Join-Path $tr 'grafana') "transition-$n.json" "mgg-tr-$n" $footerOld }
    foreach ($n in 'a', 'b', 'c') { New-FixtureDashboard (Join-Path $tr 'grafana-generated') "transition-gen-$n.json" "mggp_transition_$n" $footerOld }
    $emptyHand = Join-Path $rep 'emptyhand'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $emptyHand 'grafana')      # a hand-made folder with no JSON is no hand-made set
    New-FixtureDashboard (Join-Path $emptyHand 'grafana-generated') 'emptyhand-x.json' 'mggp_emptyhand_x' $footerOld
    $nothing = Join-Path $rep 'nothing'; $null = New-Item -ItemType Directory -Path $nothing

    # ---- P: the helper
    $s = Get-MggPackDashboardSet -PackPath (Join-Path $rep 'handpack')
    Check 'P1 an unswitched pack (hand-made folder only): the hand-made set, no note' ($s.Source -eq 'grafana' -and @($s.Files).Count -eq $handNames.Count -and -not $s.Note)
    $s = Get-MggPackDashboardSet -PackPath $sw
    Check 'P2 a switched pack (no hand-made folder): the generated set, no note' ($s.Source -eq 'grafana-generated' -and @($s.Files).Count -eq 3 -and -not $s.Note)
    $s = Get-MggPackDashboardSet -PackPath $tr
    Check 'P3 both folders: the hand-made set wins (2 files, none of the generated ones) and the note says which one is used and how the pack is switched' ($s.Source -eq 'grafana' -and @($s.Files).Count -eq 2 -and @($s.Files | Where-Object { $_.Name -like '*gen*' }).Count -eq 0 -and $s.Note -match 'hand-made set' -and $s.Note -match 'grafana-generated' -and $s.Note -match 'removed')
    $s = Get-MggPackDashboardSet -PackPath $emptyHand
    Check 'P4 a hand-made folder without JSON does not hold the pack: the generated set is used' ($s.Source -eq 'grafana-generated' -and @($s.Files).Count -eq 1)
    Check 'P5 a pack with neither has none' ((Get-MggPackDashboardSet -PackPath $nothing).Source -eq 'none')
    $sets = @(Get-MggDashboardSets -ReportsPath $rep -Quiet)
    Check 'P6 Get-MggDashboardSets lists packs with dashboards only, one set each, in name order' (($sets.Pack -join ',') -eq 'emptyhand,handpack,switched,transition' -and ($sets.Source -join ',') -eq 'grafana-generated,grafana,grafana-generated,grafana')
    $all = @(Get-MggPackDashboardFiles -ReportsPath $rep -Quiet)
    Check 'P7 the files of all sets: no pack contributes both folders' (@($all | Where-Object { $_.Directory.Parent.Name -eq 'transition' -and $_.Directory.Name -eq 'grafana-generated' }).Count -eq 0 -and @($all | Where-Object { $_.Directory.Parent.Name -eq 'switched' }).Count -eq 3 -and $all.Count -eq ($handNames.Count + 3 + 2 + 1))

    # ---- E: the export for provisioning
    $out = Join-Path $tmp 'export'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Export-MggDashboardsForProvisioning.ps1') -ReportsPath $rep -OutPath $out 2>&1 | Out-String
    $ex = { param($p) @(Get-ChildItem -LiteralPath (Join-Path $out $p) -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object Name | Sort-Object) -join ',' }
    Check 'E1 export: a switched pack exports its generated set (3 files)' ((& $ex 'switched') -eq 'switched-one.json,switched-three.json,switched-two.json') $o
    Check 'E2 export: a pack with both folders exports the hand-made set only, and the output names it' ((& $ex 'transition') -eq 'transition-a.json,transition-b.json' -and $o -match 'NOTE .*transition' -and $o -match 'transition\s+grafana \(2') $o
    Check 'E3 export: an unswitched pack exports exactly its hand-made files' ((& $ex 'handpack') -eq ($handNames -join ',')) $o
    Check 'E4 export: every pack prints the set it used; a pack with no dashboards gets no folder' ($o -match 'switched\s+grafana-generated \(3' -and $o -match 'handpack\s+grafana \(' -and -not (Test-Path -LiteralPath (Join-Path $out 'nothing')))
    $dsv = @((Get-Content -LiteralPath (Join-Path $out 'switched\switched-one.json') -Raw | ConvertFrom-Json -Depth 50).templating.list | Where-Object { $_.name -eq 'ds' })[0]
    Check 'E5 export: the generated file gets the data source default like a hand-made one' ($dsv.current.value -eq 'mgg' -and $dsv.current.text -eq 'MGG')
    $o2 = & pwsh -NoProfile -File (Join-Path $root 'tools\Export-MggDashboardsForProvisioning.ps1') -ReportsPath $rep -OutPath $out -Report switched 2>&1 | Out-String
    Check 'E6 export -Report limits to the named pack' ($o2 -match 'switched' -and $o2 -notmatch 'handpack' -and $o2 -match '3 dashboards written')

    # ---- I: the import, against a fake Grafana on loopback (it records every dashboard saved)
    $port = 0; $l = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $l.Start(); $port = $l.LocalEndpoint.Port; $l.Stop()
    $log = Join-Path $tmp 'posted.txt'
    $job = Start-Job -ScriptBlock {
        param($port, $log)
        $h = [Net.HttpListener]::new(); $h.Prefixes.Add("http://127.0.0.1:$port/"); $h.Start()
        while ($h.IsListening) {
            $c = $h.GetContext(); $body = ''
            if ($c.Request.HasEntityBody) { $body = [IO.StreamReader]::new($c.Request.InputStream).ReadToEnd() }
            if ($c.Request.Url.AbsolutePath -eq '/api/dashboards/db') { Add-Content -LiteralPath $log -Value ((($body | ConvertFrom-Json -Depth 100).dashboard.uid)) }
            $txt = if ($c.Request.Url.AbsolutePath -eq '/api/dashboards/db') { '{"status":"success","url":"/d/x"}' } else { '{"id":1}' }
            $b = [Text.Encoding]::UTF8.GetBytes($txt); $c.Response.ContentType = 'application/json'; $c.Response.OutputStream.Write($b, 0, $b.Length); $c.Response.Close()
        }
    } -ArgumentList $port, $log
    $tok = Join-Path $tmp 'token.txt'; Set-Content -LiteralPath $tok -Value 'glsa_invented_token'
    $up = $false; foreach ($i in 1..50) { try { $null = Invoke-RestMethod -Uri "http://127.0.0.1:$port/api/org" -TimeoutSec 2; $up = $true; break } catch { Start-Sleep -Milliseconds 200 } }
    Check 'I0 the fake Grafana answers on loopback' $up
    if ($up) {
        $posted = { param($rep2) Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
            $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Import-MggDashboards.ps1') -TokenFile $tok -BaseUrl "http://127.0.0.1:$port" -ReportsPath $rep -Report $rep2 2>&1 | Out-String
            [pscustomobject]@{ Out = $o; Uids = $(if (Test-Path -LiteralPath $log) { @(Get-Content -LiteralPath $log | Sort-Object) -join ',' } else { '' }) } }
        $r = & $posted 'switched'
        Check 'I1 import: a switched pack saves its three generated uids' ($r.Uids -eq 'mggp_switched_one,mggp_switched_three,mggp_switched_two' -and $r.Out -match 'switched\s+grafana-generated') $r.Out
        $r = & $posted 'transition'
        Check 'I2 import: a pack with both folders saves the hand-made uids only, and prints the note' ($r.Uids -eq 'mgg-tr-a,mgg-tr-b' -and $r.Out -match 'NOTE ') $r.Out
        $r = & $posted 'handpack'
        Check 'I3 import: an unswitched pack saves exactly its hand-made files' (@($r.Uids -split ',').Count -eq $handNames.Count -and $r.Out -match 'handpack\s+grafana \(') $r.Out
        $r = & $posted 'nothing'
        Check 'I4 import: a pack with no dashboards is refused (exit 2) and nothing is saved' ($r.Uids -eq '' -and $r.Out -match 'has no dashboards') $r.Out
        Remove-Item -LiteralPath $log -ErrorAction SilentlyContinue
        $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Import-MggDashboards.ps1') -TokenFile $tok -BaseUrl "http://127.0.0.1:$port" -ReportsPath $rep 2>&1 | Out-String
        $u = @(Get-Content -LiteralPath $log | Sort-Object)
        Check 'I5 import with no -Report: every pack once, from its one set (no generated uid of the transition pack, none twice)' (($u | Select-Object -Unique).Count -eq $u.Count -and $u -notcontains 'mggp_transition_a' -and $u -contains 'mggp_switched_one' -and $u -contains 'mgg-tr-a' -and $u -contains 'mggp_emptyhand_x') ($u -join ',')
    }
    if ($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue; $job = $null }

    # ---- F: the footer updater (every dashboard of the set is brought to the product line; the ignored generated files of a pack in transition stay as they were)
    $ver = Import-PowerShellDataFile -LiteralPath (Join-Path $root 'src\lib\Mgg.Version.psd1')
    $footer = "$($ver.Product) $($ver.Version) - $($ver.Vendor)"
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Update-MggFooter.ps1') -ReportsPath $rep 2>&1 | Out-String
    $ft = { param($f) (@((Get-Content -LiteralPath $f -Raw | ConvertFrom-Json -Depth 50).panels | Where-Object { $_.description -eq 'mgg-footer' })[0]).options.content }
    Check 'F1 footer: the generated files of a switched pack are brought to the product line' ((& $ft (Join-Path $sw 'grafana-generated\switched-one.json')) -ceq $footer -and (& $ft (Join-Path $sw 'grafana-generated\switched-three.json')) -ceq $footer) $o
    Check 'F2 footer: a pack with both folders: the hand-made files are updated, the generated ones (not offered) are left alone' ((& $ft (Join-Path $tr 'grafana\transition-a.json')) -ceq $footer -and (& $ft (Join-Path $tr 'grafana-generated\transition-gen-a.json')) -ceq $footerOld) $o
    Check 'F3 footer: it reports the number changed (2 + 3 + 1 fixture files of the switched, transition and emptyhand packs, hand-made fixtures already right)' ($o -match 'changed: (\d+)' -and [int]$Matches[1] -ge 6) $o

    # ---- T: the tools that run panel queries read the same rule (a static look: they need a store to run)
    foreach ($t in 'tools\Get-MggPanelCursors.ps1', 'tools\Test-MggDashboardQueries.ps1', 'tools\lib\ViewDepth.ps1', 'tools\Update-MggFooter.ps1', 'tools\Export-MggDashboardsForProvisioning.ps1', 'tools\Import-MggDashboards.ps1', 'src\Start-MggConsole.ps1') {
        $txt = [IO.File]::ReadAllText((Join-Path $root $t))
        Check "T1 $t uses the one rule (Mgg.PackDashboards.ps1) and does not glob grafana folders itself" ($txt -match 'Mgg\.PackDashboards\.ps1' -and $txt -notmatch "\*\\grafana\\\*\.json" -and $txt -notmatch "Join-Path [^\r\n]*'grafana'\)")
    }
    Check 'T2 the installer does not read or write dashboards (it installs views and tables only)' (-not ([IO.File]::ReadAllText((Join-Path $root 'src\Install-MggReport.ps1')) -match '(?i)grafana'))
}
finally {
    if ($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "$($script:pass) passed, $($script:fail) failed"
exit $script:fail
