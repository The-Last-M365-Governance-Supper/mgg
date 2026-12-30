<#
.SYNOPSIS  Tests of the service report (reports\service\views.sql): every view's rule on fixtures with two loads, one load, only the health feed and nothing landed, empty and filled setup tables, and the contract with the home page.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\ServiceFixture.ps1, reports\service\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'ServiceFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-svc-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\service\views.sql'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report service 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = Update-MggKeptResults -Store $s -Report service -Force } finally { Close-MggStore -Store $s }      # Svc_ActionAll is a kept table: a changed setup table is seen after the refresh (what a runner pass or an install does)
}
function ClearSetup([string]$Db, [string]$Table) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Invoke-MggQuery -Store $s -Sql "DELETE FROM $Table" } finally { Close-MggStore -Store $s } }
function Keys($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has 14 views, all named Svc_*, and none named Svc_Ownership' ($created.Count -eq 14 -and @($created | Where-Object { $_ -notlike 'Svc_*' }).Count -eq 0 -and $created -notcontains 'Svc_Ownership') ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\service\setup-tables.txt'))
    $setupNames = 'ServiceSetting', 'ServiceRule'
    Check 'A3 setup-tables.txt declares the two setup tables' (@($setupNames | Where-Object { $decl -notmatch "(?m)^${_}:\s*\S" }).Count -eq 0)
    foreach ($n in $setupNames) {
        $ex = Join-Path $root "reports\service\setup-tables\$n.example.csv"
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    $land = [IO.File]::ReadAllText((Join-Path $root 'reports\service\landing-tables.txt'))
    Check 'A5 landing-tables.txt declares the four landing tables the three collectors write' ((@('Svc_HealthOverview', 'Svc_Issue', 'Svc_IssuePost', 'Svc_Message') | Where-Object { $land -notmatch "(?m)^${_}:\s*\S" }).Count -eq 0)
    $allText = ((Get-ChildItem (Join-Path $root 'reports\service') -Recurse -File | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n")
    Check 'A6 the report files use contoso only (no other address domain) and hold no GUID' ($allText -notmatch '@(?!contoso)[a-z0-9-]+\.(com|net|org|de)\b' -and $allText -notmatch '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    Check 'A7 the views never write: no INSERT, UPDATE, DELETE or ALTER' ($sqlText -notmatch '(?im)^\s*(INSERT|UPDATE|DELETE|ALTER)\b')

    # ================================================================ B  stores
    $stores = [ordered]@{ two = (Join-Path $tmp 'two\mgg.db'); one = (Join-Path $tmp 'one\mgg.db'); minimal = (Join-Path $tmp 'minimal\mgg.db'); none = (Join-Path $tmp 'none\mgg.db') }
    foreach ($k in $stores.Keys) {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $stores[$k])
        if ($k -eq 'none') { $s0 = Open-MggStore -Path $stores[$k] -DriverPath $DriverPath; Close-MggStore -Store $s0 }
        else { New-ServiceFixture -Path $stores[$k] -Loads $(if ($k -eq 'one') { 1 } else { 2 }) -DriverPath $DriverPath -Minimal:($k -eq 'minimal') }
        $i = Install $stores[$k]
        $views = [regex]::Match($i.Output, 'views=(\d+) notReadable=(\d+)')
        Check "B1 the report installs on the $k store, 14 views, every view readable" ($i.Code -eq 0 -and $views.Success -and $views.Groups[1].Value -eq '14' -and $views.Groups[2].Value -eq '0') $i.Output
    }
    $db = $stores['two']
    $viewsList = $created
    foreach ($k in 'minimal', 'none') {
        $bad = @(); foreach ($v in $viewsList) { try { $null = Q $stores[$k] "SELECT * FROM $v LIMIT 1" } catch { $bad += $v } }
        Check "B2 every view reads on the $k store" ($bad.Count -eq 0) ($bad -join ',')
    }
    Check 'B3 on the empty store: no service, no issue, no message, no action' ((N $stores['none'] 'SELECT COUNT(*) AS N FROM Svc_Service') -eq 0 -and (N $stores['none'] 'SELECT COUNT(*) AS N FROM Svc_Incident') -eq 0 -and (N $stores['none'] 'SELECT COUNT(*) AS N FROM Svc_MessageList') -eq 0 -and (N $stores['none'] 'SELECT COUNT(*) AS N FROM Svc_Action') -eq 0)
    Check 'B4 with only the health feed: 5 services, no issue, no message, and the two degraded services and the interrupted one are findings' ((N $stores['minimal'] 'SELECT COUNT(*) AS N FROM Svc_Service') -eq 5 -and (N $stores['minimal'] 'SELECT COUNT(*) AS N FROM Svc_Incident') -eq 0 -and (N $stores['minimal'] 'SELECT COUNT(*) AS N FROM Svc_Action') -eq 3)

    # ================================================================ C  the views on two loads
    $set = (Q $db 'SELECT * FROM Svc_Setting')[0]
    Check 'C1 settings: defaults 14, 3, 90' ($set.ActionDays -eq 14 -and $set.LongOpenDays -eq 3 -and $set.HistoryDays -eq 90)
    $ru = Q $db 'SELECT * FROM Svc_Rule ORDER BY Rule'
    Check 'C2 five rules, all enabled, priorities 1 (1), 2 (3), 3 (1)' ($ru.Count -eq 5 -and @($ru | Where-Object { [int]$_.Enabled -ne 1 }).Count -eq 0 -and @($ru | Where-Object Priority -eq 1).Count -eq 1 -and @($ru | Where-Object Priority -eq 2).Count -eq 3 -and @($ru | Where-Object Priority -eq 3).Count -eq 1)

    $sv = Q $db 'SELECT * FROM Svc_Service ORDER BY Service'
    Check 'C3 services: five, one row each' ($sv.Count -eq 5 -and (Keys $sv 'Service') -eq 'Exchange Online,Microsoft Intune,Microsoft Teams,OneDrive for Business,SharePoint Online') (Keys $sv 'Service')
    $st = @{}; foreach ($r in $sv) { $st[$r.Service] = $r }
    Check 'C3 state: Exchange and OneDrive Operational, SharePoint and Intune Degraded, Teams Interrupted' ($st['Exchange Online'].State -eq 'Operational' -and $st['OneDrive for Business'].State -eq 'Operational' -and $st['SharePoint Online'].State -eq 'Degraded' -and $st['Microsoft Intune'].State -eq 'Degraded' -and $st['Microsoft Teams'].State -eq 'Interrupted')
    Check 'C3 open issues per service: Teams 2 (1 incident, 1 advisory), SharePoint 1, the others 0; the longest open of Teams is about 5 days' ($st['Microsoft Teams'].OpenIssues -eq 2 -and $st['Microsoft Teams'].OpenIncidents -eq 1 -and $st['Microsoft Teams'].OpenAdvisories -eq 1 -and $st['SharePoint Online'].OpenIssues -eq 1 -and $st['Exchange Online'].OpenIssues -eq 0 -and $st['Microsoft Intune'].OpenIssues -eq 0 -and [double]$st['Microsoft Teams'].LongestOpenDays -ge 4.9 -and [double]$st['Microsoft Teams'].LongestOpenDays -le 5.1)

    $inc = Q $db 'SELECT * FROM Svc_Incident ORDER BY IssueId'
    Check 'C4 incidents: six issues of the newest load (EX-GONE is not in it)' ($inc.Count -eq 6 -and (Keys $inc 'IssueId') -eq 'EX0,EX1,IN1,SP1,TM1,TM2') (Keys $inc 'IssueId')
    $ix = @{}; foreach ($r in $inc) { $ix[$r.IssueId] = $r }
    Check 'C4 open: SP1, TM1, TM2 only; Kind: TM2 and IN1 Advisory, the others Incident' ((Keys @($inc | Where-Object { [int]$_.IsOpen -eq 1 }) 'IssueId') -eq 'SP1,TM1,TM2' -and $ix['TM2'].Kind -eq 'Advisory' -and $ix['IN1'].Kind -eq 'Advisory' -and $ix['SP1'].Kind -eq 'Incident' -and $ix['EX1'].Kind -eq 'Incident')
    Check 'C4 IN1 is closed by the resolved flag as well as by its end, EX1 lasted 1 day, TM1 has been open about 5 days' ([int]$ix['IN1'].IsOpen -eq 0 -and [double]$ix['EX1'].OpenDays -ge 0.9 -and [double]$ix['EX1'].OpenDays -le 1.1 -and [double]$ix['TM1'].OpenDays -ge 4.9 -and [double]$ix['TM1'].OpenDays -le 5.1)
    Check 'C4 post counts: EX1 2, SP1 3, TM1 2, IN1 1, TM2 0, EX0 0' ($ix['EX1'].Posts -eq 2 -and $ix['SP1'].Posts -eq 3 -and $ix['TM1'].Posts -eq 2 -and $ix['IN1'].Posts -eq 1 -and $ix['TM2'].Posts -eq 0 -and $ix['EX0'].Posts -eq 0)

    $po = Q $db "SELECT * FROM Svc_Post WHERE IssueId = 'SP1' ORDER BY PostNo"
    Check 'C5 posts of SP1: three, in order, with the title and service of the issue and the text as it came' ($po.Count -eq 3 -and $po[0].PostNo -eq 1 -and $po[2].PostNo -eq 3 -and $po[0].Title -eq 'Slow libraries' -and $po[0].Service -eq 'SharePoint Online' -and $po[0].Text -eq '<p>We are looking into it.</p>' -and $po[1].PostType -eq 'quick')
    Check 'C5 eight posts in all' ((N $db 'SELECT COUNT(*) AS N FROM Svc_Post') -eq 8)

    $hi = Q $db "SELECT * FROM Svc_IssueHistory ORDER BY IssueId"
    Check 'C6 history: one row per issue ever shown, also EX-GONE (left the list) and EX0 (120 days ago)' ($hi.Count -eq 7 -and (Keys $hi 'IssueId') -eq 'EX-GONE,EX0,EX1,IN1,SP1,TM1,TM2') (Keys $hi 'IssueId')
    $h90 = Q $db "SELECT Service, Kind, COUNT(*) AS N FROM Svc_IssueHistory WHERE AgeDays <= (SELECT HistoryDays FROM Svc_Setting) GROUP BY Service, Kind ORDER BY Service, Kind"
    Check 'C6 within 90 days: Exchange 2 incidents, Intune 1 advisory, SharePoint 1 incident, Teams 1 advisory and 1 incident' ($h90.Count -eq 5 -and (($h90 | ForEach-Object { "$($_.Service)/$($_.Kind)=$($_.N)" }) -join ',') -eq 'Exchange Online/Incident=2,Microsoft Intune/Advisory=1,Microsoft Teams/Advisory=1,Microsoft Teams/Incident=1,SharePoint Online/Incident=1') (($h90 | ForEach-Object { "$($_.Service)/$($_.Kind)=$($_.N)" }) -join ',')
    Check 'C6 the one load store has 6 history rows (no EX-GONE)' ((N $stores['one'] 'SELECT COUNT(*) AS N FROM Svc_IssueHistory') -eq 6)

    $ml = Q $db 'SELECT * FROM Svc_MessageList ORDER BY MessageId'
    Check 'C7 messages: six, one row each' ($ml.Count -eq 6 -and (Keys $ml 'MessageId') -eq 'MC1,MC2,MC3,MC4,MC5,MC6')
    $mx = @{}; foreach ($r in $ml) { $mx[$r.MessageId] = $r }
    Check 'C7 category and severity in words' ($mx['MC1'].Category -eq 'Plan for change' -and $mx['MC2'].Category -eq 'Stay informed' -and $mx['MC3'].Category -eq 'Prevent or fix issue' -and $mx['MC1'].Severity -eq 'High' -and $mx['MC3'].Severity -eq 'Critical' -and $mx['MC2'].Severity -eq 'Normal')
    Check 'C7 action days: MC1 7, MC3 30, MC4 -3, MC6 14, MC2 and MC5 none' ($mx['MC1'].ActionInDays -eq 7 -and $mx['MC3'].ActionInDays -eq 30 -and $mx['MC4'].ActionInDays -eq -3 -and $mx['MC6'].ActionInDays -eq 14 -and $null -eq $mx['MC2'].ActionInDays -and $null -eq $mx['MC5'].ActionInDays)
    Check 'C7 band: MC1 and MC6 Due soon, MC3 Later, MC4 Past, MC2 and MC5 No action date' ($mx['MC1'].ActionBand -eq 'Due soon' -and $mx['MC6'].ActionBand -eq 'Due soon' -and $mx['MC3'].ActionBand -eq 'Later' -and $mx['MC4'].ActionBand -eq 'Past' -and $mx['MC2'].ActionBand -eq 'No action date' -and $mx['MC5'].ActionBand -eq 'No action date')
    Check 'C7 major: MC1 MC4 MC5 MC6; current: MC4 has ended (0), the others 1' ((Keys @($ml | Where-Object { [int]$_.IsMajorChange -eq 1 }) 'MessageId') -eq 'MC1,MC4,MC5,MC6' -and [int]$mx['MC4'].IsCurrent -eq 0 -and @($ml | Where-Object { [int]$_.IsCurrent -eq 1 }).Count -eq 5)
    Check 'C7 services and tags as text: MC1 "Exchange Online, Microsoft Teams" and "Retirement, Admin impact", MC5 none (0 services)' ($mx['MC1'].Services -eq 'Exchange Online, Microsoft Teams' -and $mx['MC1'].Tags -eq 'Retirement, Admin impact' -and $null -eq $mx['MC5'].Services -and [int]$mx['MC5'].ServiceCount -eq 0 -and [int]$mx['MC1'].ServiceCount -eq 2)
    $ms = Q $db 'SELECT Service, COUNT(*) AS N FROM Svc_MessageService GROUP BY Service ORDER BY Service'
    Check 'C8 by service: 7 rows in all (MC1 twice, MC5 as "No service named")' ((N $db 'SELECT COUNT(*) AS N FROM Svc_MessageService') -eq 7 -and (($ms | ForEach-Object { "$($_.Service)=$($_.N)" }) -join ',') -eq 'Exchange Online=2,Microsoft Intune=1,Microsoft Teams=1,No service named=1,OneDrive for Business=1,SharePoint Online=1') (($ms | ForEach-Object { "$($_.Service)=$($_.N)" }) -join ',')

    # ================================================================ D  actions
    $ac = Q $db 'SELECT * FROM Svc_Action'
    Check 'D1 nine actions, the contract columns, Pack service' ($ac.Count -eq 9 -and @($ac | Where-Object { $_.Pack -ne 'service' }).Count -eq 0 -and (@($ac[0].PSObject.Properties.Name) -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle')
    $by = @{}; foreach ($r in $ac) { if (-not $by[$r.Rule]) { $by[$r.Rule] = @() }; $by[$r.Rule] += $r }
    Check 'D2 SVC-INTERRUPTED Teams (1); SVC-DEGRADED SharePoint and Intune (2); ISSUE-LONG TM1 (2); MSG-ACTION MC1 and MC6 (2); MSG-MAJOR MC1, MC5, MC6 (3)' ((Keys $by['SVC-INTERRUPTED'] 'ObjectKey') -eq 'Microsoft Teams' -and (Keys $by['SVC-DEGRADED'] 'ObjectKey') -eq 'Microsoft Intune,SharePoint Online' -and (Keys $by['ISSUE-LONG'] 'ObjectKey') -eq 'TM1' -and (Keys $by['MSG-ACTION'] 'ObjectKey') -eq 'MC1,MC6' -and (Keys $by['MSG-MAJOR'] 'ObjectKey') -eq 'MC1,MC5,MC6') (($by.Keys | ForEach-Object { "$_=" + (Keys $by[$_] 'ObjectKey') }) -join '; ')
    Check 'D3 priorities: high 1, medium 5, low 3; Priority is a whole number' (@($ac | Where-Object { [int]$_.Priority -eq 1 }).Count -eq 1 -and @($ac | Where-Object { [int]$_.Priority -eq 2 }).Count -eq 5 -and @($ac | Where-Object { [int]$_.Priority -eq 3 }).Count -eq 3 -and (Q $db 'SELECT typeof(Priority) AS T FROM Svc_Action LIMIT 1')[0].T -eq 'integer')
    Check 'D4 every finding has a detail and a sentence to act on' (@($ac | Where-Object { -not $_.Detail -or -not $_.WhatToDo }).Count -eq 0)
    Check 'D5 not findings: the message with an action date in 30 days (MC3), the one 3 days ago (MC4), the major change that has ended (MC4), an advisory open 2 days, an incident open 1 day' (@($ac | Where-Object { $_.ObjectKey -in 'MC3', 'MC4', 'TM2', 'SP1' }).Count -eq 0)
    Check 'D6 the details say the facts: Teams "serviceInterruption", MC1 "in 7 days", TM1 "open for 5 days"' ((@($by['SVC-INTERRUPTED'])[0].Detail) -match 'serviceInterruption' -and (@($by['MSG-ACTION'] | Where-Object ObjectKey -eq 'MC1')[0].Detail) -match 'in 7 days' -and (@($by['ISSUE-LONG'])[0].Detail) -match 'open for 5 days') ((@($by['ISSUE-LONG'])[0].Detail))
    $o = Q $db "SELECT Pack, COUNT(*) AS N FROM Mgg_Action GROUP BY Pack"
    Check 'D7 the engine joined Svc_Action into Mgg_Action (nine rows of pack service) and there is no Svc ownership' ($o.Count -eq 1 -and $o[0].Pack -eq 'service' -and $o[0].N -eq 9 -and (N $db "SELECT COUNT(*) AS N FROM Mgg_Ownership WHERE Pack = 'service'") -eq 0)
    $pr = Q $db "SELECT Priority FROM Svc_Action ORDER BY CASE Priority WHEN 1 THEN 1 WHEN 'High' THEN 1 WHEN 2 THEN 2 WHEN 'Medium' THEN 2 ELSE 3 END, Rule"
    Check 'D8 the priority sort puts the high one first and the low ones last' ($pr[0].Priority -eq 1 -and $pr[8].Priority -eq 3 -and $pr[5].Priority -eq 2 -and $pr[6].Priority -eq 3)

    # ================================================================ E  setup tables
    Csv $db 'ServiceRule' "Rule,Enabled,Priority`nSVC-DEGRADED,0,`nMSG-MAJOR,yes,1`nMSG-ACTION,,x`nunknown-rule,0,3"
    $ru2 = Q $db 'SELECT * FROM Svc_Rule'; $rx = @{}; foreach ($r in $ru2) { $rx[$r.Rule] = $r }
    Check 'E1 a rule switched off, one with a changed priority, an empty or unknown value means the default, an unknown rule is ignored' ([int]$rx['SVC-DEGRADED'].Enabled -eq 0 -and [int]$rx['MSG-MAJOR'].Enabled -eq 1 -and [int]$rx['MSG-MAJOR'].Priority -eq 1 -and [int]$rx['MSG-ACTION'].Priority -eq 2 -and $ru2.Count -eq 5)
    $ac2 = Q $db 'SELECT * FROM Svc_Action'
    Check 'E2 findings follow: no SVC-DEGRADED (7 left), the major changes are now high (high 4)' ($ac2.Count -eq 7 -and @($ac2 | Where-Object Rule -eq 'SVC-DEGRADED').Count -eq 0 -and @($ac2 | Where-Object { [int]$_.Priority -eq 1 }).Count -eq 4)
    ClearSetup $db 'Setup_ServiceRule'
    Csv $db 'ServiceSetting' "Setting,Value`nActionDays,40`nLongOpenDays,1`nHistoryDays,30"
    $set2 = (Q $db 'SELECT * FROM Svc_Setting')[0]
    Check 'E3 settings read from the setup table (40, 1, 30)' ($set2.ActionDays -eq 40 -and $set2.LongOpenDays -eq 1 -and $set2.HistoryDays -eq 30)
    $ac3 = Q $db 'SELECT * FROM Svc_Action'
    Check 'E4 ActionDays 40 adds MC3 as an action; LongOpenDays 1 adds SP1 (open 1 day) as a long incident' ((Keys @($ac3 | Where-Object Rule -eq 'MSG-ACTION') 'ObjectKey') -eq 'MC1,MC3,MC6' -and (Keys @($ac3 | Where-Object Rule -eq 'ISSUE-LONG') 'ObjectKey') -eq 'SP1,TM1')
    ClearSetup $db 'Setup_ServiceSetting'
    Csv $db 'ServiceSetting' "Setting,Value`nActionDays,abc`nLongOpenDays,`nHistoryDays,-5"
    $set3 = (Q $db 'SELECT * FROM Svc_Setting')[0]
    Check 'E5 a value that is not a number means the default' ($set3.ActionDays -eq 14 -and $set3.LongOpenDays -eq 3 -and $set3.HistoryDays -eq 90)

    # ================================================================ F  odd data is data
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = Invoke-MggQuery -Store $s -Sql "UPDATE Svc_Message SET services = 'not json', tags = NULL WHERE id = 'MC2'"
        $null = Invoke-MggQuery -Store $s -Sql "UPDATE Svc_HealthOverview SET status = 'aBrandNewStatus' WHERE id = 'Exchange'"
    } finally { Close-MggStore -Store $s }
    $f = Q $db "SELECT * FROM Svc_MessageList WHERE MessageId = 'MC2'"
    Check 'F1 a services text that is not JSON gives no error: the message has no service and shows as "No service named"' ($f.Count -eq 1 -and [int]$f[0].ServiceCount -eq 0 -and (N $db "SELECT COUNT(*) AS N FROM Svc_MessageService WHERE MessageId = 'MC2' AND Service = 'No service named'") -eq 1)
    Check 'F2 a status the pack does not know is Degraded, never good' ((Q $db "SELECT State FROM Svc_Service WHERE Service = 'Exchange Online'")[0].State -eq 'Degraded')
    # ================================================================ Z  one "today": every age counts from the data date of the pack, never from the clock (tests\Test-NoClock.ps1 scans the views for the clock; this reads them)
    # A copy of the store whose loads are all 100 days earlier: the data date moves back 100 days, the clock does not.
    $shiftDb = Join-Path (Split-Path -Parent $db) 'shift100.db'; Copy-Item -LiteralPath $db -Destination $shiftDb -Force
    $s0 = Open-MggStore -Path $shiftDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days')" } finally { Close-MggStore -Store $s0 }    $oo = @{}; foreach ($r in (Q $db 'SELECT IssueId, OpenDays FROM Svc_Incident WHERE IsOpen = 1 AND OpenDays IS NOT NULL')) { $oo[[string]$r.IssueId] = [double]$r.OpenDays }
    $so = (Q $shiftDb 'SELECT IssueId, OpenDays FROM Svc_Incident WHERE IsOpen = 1 AND OpenDays IS NOT NULL')
    Check 'Z1 Svc_Incident.OpenDays of an open issue counts to the data date: with every load 100 days earlier it is 100 days less (an issue then has not started yet: negative)' ($oo.Count -ge 3 -and $so.Count -eq $oo.Count -and @($so | Where-Object { [math]::Abs([double]$_.OpenDays - ($oo[[string]$_.IssueId] - 100)) -gt 0.11 }).Count -eq 0) "$($oo.Count) issues"
    $om = @{}; foreach ($r in (Q $db 'SELECT MessageId, ActionInDays FROM Svc_MessageList WHERE ActionInDays IS NOT NULL')) { $om[[string]$r.MessageId] = [int]$r.ActionInDays }
    $sm = (Q $shiftDb 'SELECT MessageId, ActionInDays FROM Svc_MessageList WHERE ActionInDays IS NOT NULL')
    Check 'Z2 Svc_MessageList.ActionInDays counts from the data date: with every load 100 days earlier every date is 100 days further away' ($om.Count -ge 3 -and $sm.Count -eq $om.Count -and @($sm | Where-Object { [int]$_.ActionInDays -ne $om[[string]$_.MessageId] + 100 }).Count -eq 0) "$($om.Count) messages"
    Check 'Z3 control: the band follows the data date: the messages that are due soon (14 days) are 100 days away in the copy, so none is due soon there (the findings are kept in Svc_ActionAll and follow at the next build)' ((N $db "SELECT COUNT(*) AS N FROM Svc_MessageList WHERE ActionBand = 'Due soon'") -gt 0 -and (N $shiftDb "SELECT COUNT(*) AS N FROM Svc_MessageList WHERE ActionBand = 'Due soon'") -eq 0)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
