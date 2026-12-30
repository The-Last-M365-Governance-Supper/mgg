# EngineFixture.ps1 - dot-sourced by Test-Throttle.ps1 and Test-EngineDashboards.ps1: a store with an HTTP record whose answers are known by hand.
# Invented contoso data, no tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'EngineFixture.ps1')
#   New-EngineFixture -Path <db> -DriverPath <dir>
#
# Expected by hand (all times UTC, 2026-12-01 is a Tuesday):
#   graph, feed graph-users
#     load 1, 08:00-08:09: 600 calls (60 a minute). In the minute 08:05, 30 of the 60 were refused (429), each told to wait 20 s: 600 s told and waited.
#       1.2 s of pacing wait in each minute (12 s), every call answered within 200 ms (120 s in calls), highest limit percentage 0.9 (3 warnings), scope
#       'Tenant_Application/ReadWrite ResourceUnitLimitExceeded'.
#     load 2, 09:00-09:09: 700 calls (70 a minute), no refusal, no warning.
#     -> hour 08: 600 calls, 5 % throttled, waited 612 s; hour 09: 700 calls, none throttled. One throttle event (08:05, 60 calls in the minute before).
#     -> headroom: safe pace 70 a minute, refusal seen after 60 a minute.
#   powerbi, feed powerbi-workspaces, load 3, 10:00-10:09: 5 calls a minute, nothing refused: safe pace 5, no refusal pace.
#   spo, feed spo-site-web (visit), load 4, started 10:00:00, ended 11:00:00, 1800 items done: 30 calls in each of the 60 minutes, one warning each
#     (limit percentage 0.85), 10 s of pacing wait in each minute = 600 s. -> 1800 items an hour; without the 600 s waiting 3000 s = 2160 an hour; no safe pace.
function New-EngineFixture {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath)
    $root = Split-Path -Parent $PSScriptRoot
    foreach ($m in 'Mgg.Store') { Import-Module (Join-Path $root "src\lib\$m.psm1") -DisableNameChecking }
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path)
    $cols = 'Requests', 'Ok2xx', 'Denied', 'NotFound', 'Status429', 'Status503504', 'Other5xx', 'OtherStatus', 'NetErrors', 'Throttled', 'ToldWaitSec', 'WaitCooldownSec', 'WaitBackoffSec', 'WaitPacingSec',
            'BytesIn', 'LatencySumMs', 'LatencyMaxMs', 'LatB1', 'LatB2', 'LatB3', 'LatB4', 'LatB5', 'LatB6', 'LatB7', 'LatB8', 'Warnings'
    function Row([string]$Minute, [string]$Connector, [string]$HostName, [string]$Feed, [long]$LoadId, [hashtable]$V) {
        $o = [ordered]@{ MinuteUtc = $Minute; Connector = $Connector; ApiHost = $HostName; Feed = $Feed; LoadId = $LoadId }
        foreach ($c in $cols) { $o[$c] = 0 }
        $o['MaxLimitPct'] = $null; $o['MinRemaining'] = $null; $o['RemainingLimit'] = $null; $o['ThrottleScope'] = $null
        foreach ($k in $V.Keys) { $o[$k] = $V[$k] }
        [pscustomobject]$o
    }
    function Min([string]$Hour, [int]$I) { '2026-12-01T{0}:{1:D2}:00Z' -f $Hour, $I }
    $st = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        Initialize-MggSchema -Store $st
        Register-MggFeed -Store $st -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Entra_User')
        Register-MggFeed -Store $st -Name 'powerbi-workspaces' -Shape sweep -Connector powerbi -CadenceMinutes 60 -Tables @('Pbi_Workspace')
        Register-MggFeed -Store $st -Name 'spo-site-web' -Shape visit -Connector spo -CadenceMinutes 1440 -Tables @('Spo_Site_Web') -KeysSql 'from Spo_Site_Current select WebUrl'
        $l1 = Start-MggLoad -Store $st -Feed 'graph-users'; Complete-MggLoad -Store $st -LoadId $l1 -Status Complete
        $l2 = Start-MggLoad -Store $st -Feed 'graph-users'; Complete-MggLoad -Store $st -LoadId $l2 -Status Complete
        $l3 = Start-MggLoad -Store $st -Feed 'powerbi-workspaces'; Complete-MggLoad -Store $st -LoadId $l3 -Status Complete
        $l4 = Start-MggLoad -Store $st -Feed 'spo-site-web'; Complete-MggLoad -Store $st -LoadId $l4 -Status Complete -ItemsTotal 1800 -ItemsDone 1800 -ItemsFailed 0
        $null = Invoke-MggNonQuery -Store $st -Sql 'UPDATE "Load" SET StartedUtc = @s, EndedUtc = @e WHERE LoadId = @id' -Parameters @{ s = '2026-12-01T10:00:00Z'; e = '2026-12-01T11:00:00Z'; id = $l4 }
        $rows = [System.Collections.Generic.List[object]]::new()
        foreach ($i in 0..9) {
            $v = @{ Requests = 60; Ok2xx = 60; WaitPacingSec = 1.2; BytesIn = 6000; LatencySumMs = 12000; LatencyMaxMs = 190; LatB3 = 60 }
            if ($i -eq 5) { $v['Ok2xx'] = 30; $v['Status429'] = 30; $v['Throttled'] = 30; $v['ToldWaitSec'] = 600; $v['WaitCooldownSec'] = 600; $v['MaxLimitPct'] = 0.9; $v['Warnings'] = 3
                            $v['ThrottleScope'] = 'Tenant_Application/ReadWrite ResourceUnitLimitExceeded' }
            $rows.Add((Row (Min '08' $i) 'graph' 'graph.microsoft.com' 'graph-users' $l1 $v))
            $rows.Add((Row (Min '09' $i) 'graph' 'graph.microsoft.com' 'graph-users' $l2 @{ Requests = 70; Ok2xx = 70; WaitPacingSec = 1.4; BytesIn = 7000; LatencySumMs = 14000; LatencyMaxMs = 180; LatB3 = 70 }))
            $rows.Add((Row (Min '10' $i) 'powerbi' 'api.powerbi.com' 'powerbi-workspaces' $l3 @{ Requests = 5; Ok2xx = 5; BytesIn = 500; LatencySumMs = 1000; LatencyMaxMs = 300; LatB4 = 5 }))
        }
        foreach ($i in 0..59) {
            $rows.Add((Row (Min '10' $i) 'spo' 'contoso.sharepoint.com' 'spo-site-web' $l4 @{ Requests = 30; Ok2xx = 30; WaitPacingSec = 10; BytesIn = 3000; LatencySumMs = 9000; LatencyMaxMs = 400; LatB4 = 30; Warnings = 1; MaxLimitPct = 0.85 }))
        }
        $null = Write-MggHttpMinute -Store $st -Rows $rows.ToArray()
    } finally { Close-MggStore -Store $st }
}