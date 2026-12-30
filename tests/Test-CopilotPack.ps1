<#
.SYNOPSIS  Tests of the Copilot pack (reports\copilot): the states of a seat, the arithmetic against the report's refresh date, the small-group floor, the exact words of the verdict and status views,
           the two kinds of unmatched row, the settings, the actions, the rules of the pack (no per-person count, no forbidden word, no sign-in date), and an empty store. Invented rows only (contoso.example).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, reports\copilot (all of it), reports\licences\views.sql, landing-tables.txt and setup-tables.txt, reports\engine\setup-tables.txt, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0. Plain pwsh, no Pester.
The licences pack is installed as views only (no kept tables), so Licence_Seat is the live view; the fixture's report is dated 2026-12-10 and collected on 2026-12-14, so a state that wrongly used today's date shows.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')      # the rule: the dashboards of a pack = grafana-generated when switched, else grafana
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

. (Join-Path $PSScriptRoot 'CopilotFixture.ps1')

try {
    # ============================================================ the main store
    $db = Join-Path $tmp 'main\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db)
    New-Store $db -Seats -Report
    Csv $db 'LicencePrice' $price; Csv $db 'LicenceProduct' $names; Csv $db 'DoNotDelete' $dnd
    $r = Install $db @('fx', 'copilot')                      # the licences pack is NOT installed: the pack stands alone
    Csv $db 'FindingSetting' "Setting,Value`r`nStaleAfterCadences,0`r`n"          # the fixture's feeds were collected days before today: the findings history is not held for stale data here
    Check 'I1 the pack installs and every view is readable on a store where the licences pack was never installed' ($r.Code -eq 0 -and $r.Output -match 'report=copilot .*notReadable=0') $r.Output
    $views = @((QOn $db "SELECT name FROM sqlite_master WHERE type='view' AND name LIKE 'Copilot\_%' ESCAPE '\' ORDER BY name") | ForEach-Object { [string]$_.name })
    Check 'I2 the pack has its views (DataDate, Price, Protect, Seat, Totals, TotalsByCurrency, ByEntity, ByEntityValue, ByApp, Trend, NoSeat, Product, Report, AsOf, UseAsOf, Setting, Rule, Figures, ActionAll, Action, Status, Verdict, PackStatus)' ($views.Count -eq 23 -and $views -contains 'Copilot_DataDate' -and $views -contains 'Copilot_UseAsOf' -and (QOn $db "SELECT name FROM sqlite_master WHERE name LIKE 'Licence\_%' ESCAPE '\'").Count -eq 0) ($views -join ',')

    # ---- the states and the arithmetic against the report's refresh date (2026-12-10), never against today
    $seat = QOn $db "SELECT UserPrincipalName, State, DaysSinceUse, LastUse, AsOfDate, InReport, Protected, StateReason, AppsUsed, YearlyValue, Currency, EntityLabel FROM Copilot_Seat ORDER BY UserPrincipalName"
    function S($k) { @($seat | Where-Object { $_.UserPrincipalName -eq (Upn $k) })[0] }
    Check 'S1 Used: used 3 days before the report date (the report is days old: today is not used)' ((S 'f1').State -eq 'Used' -and (S 'f1').DaysSinceUse -eq 3 -and (S 'f1').LastUse -eq '2026-12-07' -and (S 'f1').AsOfDate -eq $refresh) (Cells $seat 'UserPrincipalName', 'State', 'DaysSinceUse')
    Check 'S2 Used at exactly UnusedDays (30 days before the report date)' ((S 'f2').State -eq 'Used' -and (S 'f2').DaysSinceUse -eq 30)
    Check 'S3 No recent use at 31 days' ((S 'f3').State -eq 'No recent use' -and (S 'f3').DaysSinceUse -eq 31)
    Check 'S4 Never used: the report has the user and no date; no days either' ((S 'f4').State -eq 'Never used' -and $null -eq (S 'f4').DaysSinceUse -and $null -eq (S 'f4').LastUse -and (S 'f4').InReport -eq 1)
    Check 'S5 Not known: a seat with no row in the report, and the reason says so' ((S 'f5').State -eq 'Not known' -and (S 'f5').InReport -eq 0 -and (S 'f5').StateReason -eq 'The usage report has no row for this user' -and $null -eq (S 'f5').DaysSinceUse)
    Check 'S6 the user names are joined without regard to case (the report has F6@CONTOSO.EXAMPLE)' ((S 'f6').State -eq 'Used' -and (S 'f6').DaysSinceUse -eq 0)
    Check 'S7 a seat of another product is a seat too (Copilot Business, 70 days: No recent use)' ((S 'b1').State -eq 'No recent use' -and (S 'b1').DaysSinceUse -eq 70)
    Check 'S8 the apps with a recorded use are named, not counted' ((S 'f1').AppsUsed -eq 'Teams, Word' -and $null -eq (S 'f4').AppsUsed -and (S 'f6').AppsUsed -eq 'Outlook')
    Check 'S9 Microsoft Copilot Studio is not a seat (CopilotProductExclude, default Studio): its holder is not in Copilot_Seat' ($null -eq (S 'r2') -and $seat.Count -eq 11) "$($seat.Count)"
    Check 'S10 the price comes from the licences pack: 360 EUR, 100 USD' ((S 'f1').YearlyValue -eq 360 -and (S 'f1').Currency -eq 'EUR' -and (S 'b1').YearlyValue -eq 100 -and (S 'b1').Currency -eq 'USD')
    Check 'S11 the entity comes from the entity dimension, as in the licences pack' ((S 'f1').EntityLabel -eq 'Finance' -and (S 'l1').EntityLabel -eq 'Legal' -and (S 'b1').EntityLabel -eq 'Sales')
    Check 'S12 a person on the do-not-delete list (scope Licence) is marked Protected' ((S 'f8').Protected -eq 1 -and (S 'f4').Protected -eq 0)
    Check 'S13 the same report read with a different "today" gives the same states: AsOfDate is the report''s own' (@($seat | Where-Object { $_.AsOfDate -ne $refresh -and $_.State -ne 'Not known' }).Count -eq 0)

    # ---- totals, money by state and currency
    $t = One $db 'SELECT * FROM Copilot_Totals'
    Check 'T1 totals: 11 seats, 4 used, 2 without recent use, 4 never used, 1 not known, 2 in the report with no seat' ($t.Seats -eq 11 -and $t.Used -eq 4 -and $t.NoRecentUse -eq 2 -and $t.NeverUsed -eq 4 -and $t.NotKnown -eq 1 -and $t.InReportNoSeat -eq 2 -and $t.SeatsNoPrice -eq 0) (($t.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' ')
    Check 'T2 totals carry the report date, its period and the settings' ($t.AsOfDate -eq $refresh -and $t.ReportPeriod -eq '180 days' -and $t.ReportState -eq 'Present' -and $t.UnusedDays -eq 30 -and $t.SmallGroupFloor -eq 5)
    $c = QOn $db 'SELECT * FROM Copilot_TotalsByCurrency ORDER BY Currency'
    Check 'T3 value per state and currency, one figure per state: EUR used 1,440 / no recent 360 / never 1,130 / not known 360, unused 1,490; USD no recent 100' ($c.Count -eq 2 -and $c[0].Currency -eq 'EUR' -and $c[0].UsedValue -eq 1440 -and $c[0].NoRecentValue -eq 360 -and $c[0].NeverValue -eq 1130 -and $c[0].NotKnownValue -eq 360 -and $c[0].UnusedValue -eq 1490 -and $c[1].Currency -eq 'USD' -and $c[1].UnusedValue -eq 100 -and $null -eq $c[1].UsedValue) (Cells $c 'Currency', 'UsedValue', 'NoRecentValue', 'NeverValue', 'NotKnownValue', 'UnusedValue')

    # ---- unmatched rows, both kinds, never dropped
    $ns = QOn $db 'SELECT * FROM Copilot_NoSeat ORDER BY UserPrincipalName'
    Check 'U1 a report row with no seat is listed (r1 holds no licence, r2 holds only Copilot Studio)' ($ns.Count -eq 2 -and $ns[0].UserPrincipalName -eq (Upn 'r1') -and $ns[1].UserPrincipalName -eq (Upn 'r2') -and $ns[0].State -eq 'Used' -and $ns[0].DaysSinceUse -eq 6 -and $ns[0].Note -like 'In the report, no seat found*')
    Check 'U2 a seat with no report row is a seat in state Not known (f5), and is in the totals' ((S 'f5').State -eq 'Not known' -and $t.NotKnown -eq 1)

    # ---- the small group floor
    $e = QOn $db 'SELECT * FROM Copilot_ByEntity ORDER BY Seats DESC, EntityLabel'
    $fin = @($e | Where-Object EntityLabel -eq 'Finance')[0]; $leg = @($e | Where-Object EntityLabel -eq 'Legal')[0]; $sal = @($e | Where-Object EntityLabel -eq 'Sales')[0]
    Check 'F1 Finance (7 seats, over the floor of 5) shows its states: 3 used, 1 no recent use, 2 never, 1 not known' ($fin.Seats -eq 7 -and $fin.Shown -eq 1 -and $fin.Used -eq 3 -and $fin.NoRecentUse -eq 1 -and $fin.NeverUsed -eq 2 -and $fin.NotKnown -eq 1 -and $null -eq $fin.Note) (Cells $e 'EntityLabel', 'Seats', 'Shown', 'Used')
    Check 'F2 Legal (2 seats) and Sales (2 seats) are under the floor: only the seat count, the states empty, the note says group too small to show' ($leg.Seats -eq 2 -and $leg.Shown -eq 0 -and $null -eq $leg.Used -and $null -eq $leg.NeverUsed -and $leg.Note -eq 'group too small to show' -and $sal.Shown -eq 0 -and $null -eq $sal.NoRecentUse)
    $ev = QOn $db 'SELECT * FROM Copilot_ByEntityValue ORDER BY EntityLabel, Currency'
    Check 'F3 the money of an entity under the floor is empty too; Finance shows 1,080 EUR (3 seats)' (@($ev | Where-Object { $_.EntityLabel -eq 'Legal' })[0].UnusedValue -eq $null -and @($ev | Where-Object { $_.EntityLabel -eq 'Legal' })[0].Note -eq 'group too small to show' -and @($ev | Where-Object { $_.EntityLabel -eq 'Finance' })[0].UnusedValue -eq 1080) (Cells $ev 'EntityLabel', 'Currency', 'UnusedValue')
    Setting $db "SmallGroupFloor,2`r`n"
    $e2 = QOn $db 'SELECT * FROM Copilot_ByEntity WHERE EntityLabel = ''Legal'''
    Check 'F4 the floor is a setting: at 2 a group of 2 is shown (1 used, 1 never)' ($e2[0].Shown -eq 1 -and $e2[0].Used -eq 1 -and $e2[0].NeverUsed -eq 1 -and $null -eq $e2[0].Note) (Cells $e2 'Shown', 'Used', 'NeverUsed')
    Setting $db "SmallGroupFloor,100`r`n"
    $ba = QOn $db 'SELECT * FROM Copilot_ByApp'
    Check 'F5 under the floor for the whole tenant the per-app counts are empty as well, with the same words' (@($ba | Where-Object { $null -ne $_.Holders }).Count -eq 0 -and @($ba | Where-Object { $_.Note -ne 'group too small to show' }).Count -eq 0 -and @($ba | Where-Object { $_.Differs -ne 'Not compared' }).Count -eq 0)
    Setting $db "SmallGroupFloor,abc`r`n"
    Check 'F6 a floor that is not a whole number is the default (5), and the setting view says so' ((One $db 'SELECT NumValue, Source FROM Copilot_Setting WHERE Setting = ''SmallGroupFloor''').NumValue -eq 5 -and (One $db 'SELECT Source FROM Copilot_Setting WHERE Setting = ''SmallGroupFloor''').Source -like 'Default (*')
    Setting $db "UnusedDays,30`r`n"

    # ---- by app: the seats beside Microsoft's own count
    $ba = QOn $db 'SELECT * FROM Copilot_ByApp ORDER BY Ord'
    function A($n) { @($ba | Where-Object App -eq $n)[0] }
    Check 'A1 Word: 3 seats show a use (f1, f2, f3), Microsoft counts 4: the view says they differ and by how much' ((A 'Word').Holders -eq 3 -and (A 'Word').MicrosoftActive -eq 4 -and (A 'Word').Difference -eq -1 -and (A 'Word').Differs -eq 'Differs' -and (A 'Word').Note -eq 'Microsoft counts 1 more active user than the seats show with a recorded use') (Cells $ba 'App', 'Holders', 'MicrosoftActive', 'Differs')
    Check 'A2 Teams: 2 and 2, the same; Excel 1 and 1; Outlook 1 and 1' ((A 'Teams').Differs -eq 'Same' -and (A 'Teams').Holders -eq 2 -and (A 'Excel').Differs -eq 'Same' -and (A 'Outlook').Differs -eq 'Same' -and (A 'Teams').Note -like 'The seats show the same number*')
    Check 'A3 an app nobody used is 0 and 0 (Same), not empty; ten apps, one differs' ((A 'Loop').Holders -eq 0 -and (A 'Loop').MicrosoftActive -eq 0 -and (A 'Loop').Differs -eq 'Same' -and $ba.Count -eq 10 -and @($ba | Where-Object Differs -eq 'Differs').Count -eq 1)
    Check 'A4 both dates are given: AsOfDate of the person report and SummaryAsOf of Microsoft''s summary' ((A 'Word').AsOfDate -eq $refresh -and (A 'Word').SummaryAsOf -eq $refresh)

    # ---- the trend
    $tr = QOn $db 'SELECT * FROM Copilot_Trend ORDER BY Day'
    Check 'R1 the trend: one row per report day, enabled and active as Microsoft counts them, with the report date' ($tr.Count -eq 3 -and $tr[0].Day -eq '2026-12-08' -and $tr[2].Day -eq '2026-12-10' -and $tr[2].EnabledUsers -eq 12 -and $tr[2].ActiveUsers -eq 10 -and $tr[0].AsOfDate -eq $refresh) (Cells $tr 'Day', 'EnabledUsers', 'ActiveUsers')

    # ---- the exact words
    $v = One $db 'SELECT * FROM Copilot_Verdict'
    $want = '4 of 11 Copilot seats show a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. 4 have never been used; together the seats without recent use cost 1,490 EUR and 100 USD per year. 1 seat is not in the report, so its use is not known.'
    Check 'V1 the verdict sentence, exact' ($v.Sentence -ceq $want) $v.Sentence
    Check 'V2 the verdict row: Pack copilot, Verdict use, State warn, Ord 1, and the figures it is made of' ($v.Pack -eq 'copilot' -and $v.Verdict -eq 'use' -and $v.State -eq 'warn' -and $v.Ord -eq 1 -and $v.Seats -eq 11 -and $v.Used -eq 4 -and $v.NeverUsed -eq 4 -and $v.NoRecentUse -eq 2 -and $v.NotKnown -eq 1 -and $v.AsOfDate -eq $refresh -and $null -eq $v.UnusedPerYear)
    Check 'V3 the verdict view has the columns Pack, Verdict, Sentence, State, Ord first' ((@((QOn $db 'SELECT * FROM Copilot_Verdict')[0].PSObject.Properties.Name) | Select-Object -First 5) -join ',' -eq 'Pack,Verdict,Sentence,State,Ord')
    $st = QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord'
    Check 'V4 the status view: exactly these columns, in this order' ((@($st[0].PSObject.Properties.Name) -join ',') -eq 'Pack,Topic,Title,Sentence,State,Figure,Unit,Note,Ord')
    Check 'V5 the status topics, in order: seats, used, no-recent-use, never-used, unused-cost, not-known, by-app, data-age' ((@($st | ForEach-Object Topic) -join ',') -eq 'seats,used,no-recent-use,never-used,unused-cost,not-known,by-app,data-age' -and @($st | Where-Object { $_.Pack -ne 'copilot' }).Count -eq 0 -and (@($st | ForEach-Object Ord) -join ',') -eq '1,2,3,4,5,6,7,8')
    Check 'V6 every state is good, warn, crit or neutral' (@($st | Where-Object { $_.State -notin 'good', 'warn', 'crit', 'neutral' }).Count -eq 0)
    function T($topic) { @($st | Where-Object Topic -eq $topic)[0] }
    Check 'V7 status seats: text, figure, neutral' ((T 'seats').Sentence -ceq '11 Copilot seats were found in the licence data.' -and (T 'seats').Figure -eq 11 -and (T 'seats').State -eq 'neutral' -and (T 'seats').Note -match 'Microsoft 365 Copilot' -and (T 'seats').Note -match 'Copilot Business' -and (T 'seats').Note -notmatch 'Studio')
    Check 'V8 status used' ((T 'used').Sentence -ceq '4 Copilot seats show a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10.') (T 'used').Sentence
    Check 'V8b status used: good, figure 4' ((T 'used').State -eq 'good' -and (T 'used').Figure -eq 4 -and (T 'used').Unit -eq 'seats')
    Check 'V9 status no-recent-use' ((T 'no-recent-use').Sentence -ceq '2 Copilot seats have a last recorded use more than 30 days before the report date, according to Microsoft''s usage report as of 2026-12-10.' -and (T 'no-recent-use').State -eq 'warn' -and (T 'no-recent-use').Figure -eq 2 -and (T 'no-recent-use').Note -like 'Check first*') (T 'no-recent-use').Sentence
    Check 'V10 status never-used names the report period' ((T 'never-used').Sentence -ceq '4 Copilot seats have no use recorded in Microsoft''s usage report as of 2026-12-10 (report period 180 days).' -and (T 'never-used').State -eq 'warn' -and (T 'never-used').Figure -eq 4) (T 'never-used').Sentence
    Check 'V11 status unused-cost with two currencies: no single figure, both amounts in the sentence' ((T 'unused-cost').Sentence -ceq 'The 6 seats without recent use cost 1,490 EUR and 100 USD per year, according to Microsoft''s usage report as of 2026-12-10.' -and $null -eq (T 'unused-cost').Figure -and (T 'unused-cost').Unit -eq 'several currencies' -and (T 'unused-cost').State -eq 'warn') (T 'unused-cost').Sentence
    Check 'V12 status not-known and the report-only holders' ((T 'not-known').Sentence -ceq '1 Copilot seat has no row in Microsoft''s usage report as of 2026-12-10, so its use is not known.' -and (T 'not-known').Figure -eq 1 -and (T 'not-known').State -eq 'warn' -and (T 'not-known').Note -ceq '2 licence holders are in the report with no seat found in the licence data.') (T 'not-known').Sentence
    Check 'V13 status by-app' ((T 'by-app').Sentence -ceq 'For 1 of 10 apps, the seats with a recorded use differ from Microsoft''s own count in its summary report as of 2026-12-10.' -and (T 'by-app').Figure -eq 1 -and (T 'by-app').State -eq 'neutral') (T 'by-app').Sentence
    Check 'V14 status data-age: measured from the report date to the collection date, not to today' ((T 'data-age').Sentence -ceq 'Microsoft''s usage report is as of 2026-12-10; it was collected on 2026-12-14, 4 days later.' -and (T 'data-age').Figure -eq 4 -and (T 'data-age').Unit -eq 'days') (T 'data-age').Sentence

    # ---- the findings
    $aa = QOn $db 'SELECT * FROM Copilot_ActionAll ORDER BY Rule, ObjectName'
    Check 'X1 five findings in all' ($aa.Count -eq 5 -and @($aa | Where-Object Rule -eq 'seat-never-used').Count -eq 3 -and @($aa | Where-Object Rule -eq 'seat-no-recent-use').Count -eq 2) (Cells $aa 'Rule', 'ObjectName')
    Check 'X2 which people: never used f4, l2, x1; no recent use f3, b1; f8 (protected) is not there' ((@($aa | Where-Object Rule -eq 'seat-never-used' | ForEach-Object { $_.ObjectName -replace '^Name of (\w+)@.*$', '$1' } | Sort-Object) -join ',') -eq 'f4,l2,x1' -and (@($aa | Where-Object Rule -eq 'seat-no-recent-use' | ForEach-Object { $_.ObjectName -replace '^Name of (\w+)@.*$', '$1' } | Sort-Object) -join ',') -eq 'b1,f3' -and @($aa | Where-Object { $_.ObjectName -like '*f8@*' }).Count -eq 0) (Cells $aa 'Rule', 'ObjectName')
    Check 'X3 every finding is decision class Check first, never Certain, and says to ask before taking the seat back' (@($aa | Where-Object { $_.Decision -ne '2 Check first' }).Count -eq 0 -and @($aa | Where-Object { $_.WhatToDo -notlike 'Check first:*Ask before taking the seat back*' }).Count -eq 0 -and @($aa | Where-Object { "$($_.Detail) $($_.WhatToDo)" -match '(?i)certain|candidate|inactive|idle|dormant' }).Count -eq 0)
    Check 'X4 the contract: eight columns, Pack copilot, ObjectType User, key = the lower-case user id, priorities 2 and 3, the report date in every Detail' ($aa[0].Pack -eq 'copilot' -and @($aa | Where-Object { $_.ObjectType -ne 'User' -or $_.ObjectKey -cne $_.ObjectKey.ToLowerInvariant() }).Count -eq 0 -and @($aa | Where-Object Rule -eq 'seat-never-used' | Where-Object { $_.Priority -ne 2 }).Count -eq 0 -and @($aa | Where-Object Rule -eq 'seat-no-recent-use' | Where-Object { $_.Priority -ne 3 }).Count -eq 0 -and @($aa | Where-Object { $_.Detail -notlike "According to Microsoft's usage report as of 2026-12-10*" }).Count -eq 0) (@($aa)[0].Detail)
    $x = @($aa | Where-Object { $_.ObjectName -like '*f3@*' })[0]
    Check 'X5 a no-recent-use finding says the last use and the days before the report date' ($x.Detail -ceq 'According to Microsoft''s usage report as of 2026-12-10, the last recorded use of this Copilot seat is 2026-11-09, 31 days before the report date (more than 30 days).') $x.Detail
    Check 'X6 Copilot_Action has the eight contract columns; the engine joined it into Mgg_Action (five rows of pack copilot) and Mgg_Contract says it is included' ((@((QOn $db 'SELECT * FROM Copilot_Action')[0].PSObject.Properties.Name) -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle' -and (One $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'copilot'").N -eq 5 -and (One $db "SELECT Included FROM Mgg_Contract WHERE ViewName = 'Copilot_Action'").Included -eq 1)
    Check 'X7 the rule titles are the two the task names' ((Cells (QOn $db 'SELECT Title FROM Copilot_Rule ORDER BY Rule') 'Title') -eq 'Copilot seat never used,Copilot seat without recent use')
    Csv $db 'CopilotRule' "Rule,Enabled,Priority`r`nseat-no-recent-use,observe,1`r`nseat-never-used,0,`r`n"
    Check 'X8 a rule in observe mode is in ActionAll but not in Action; a rule switched off is in neither; the priority is a setting' ((QOn $db 'SELECT * FROM Copilot_ActionAll').Count -eq 2 -and (QOn $db 'SELECT * FROM Copilot_Action').Count -eq 0 -and (One $db "SELECT Priority FROM Copilot_ActionAll LIMIT 1").Priority -eq 1 -and (One $db "SELECT Mode FROM Copilot_Rule WHERE Rule = 'seat-no-recent-use'").Mode -eq 'Observe' -and (One $db "SELECT Mode FROM Copilot_Rule WHERE Rule = 'seat-never-used'").Mode -eq 'Off')
    Csv $db 'CopilotRule' "Rule,Enabled,Priority`r`n"

    # ---- settings change the results
    Setting $db "UnusedDays,1`r`n"
    $v1 = Verdict $db
    Check 'G1 UnusedDays 1: 2 of 11 seats show a use in the last 1 day (singular "day"), more seats without recent use' ($v1 -like '2 of 11 Copilot seats show a recorded use in the last 1 day, according to Microsoft''s usage report as of 2026-12-10. 4 have never been used; together the seats without recent use cost *' -and (One $db 'SELECT NoRecentUse FROM Copilot_Totals').NoRecentUse -eq 4) $v1
    Setting $db "UnusedDays,abc`r`n"
    Check 'G2 UnusedDays that is not a number is the default (30)' ((One $db 'SELECT UnusedDays FROM Copilot_Totals').UnusedDays -eq 30 -and (Verdict $db) -ceq $want)
    Setting $db "UnusedDays,30`r`nCopilotProductExclude,`r`n"
    $tc = One $db 'SELECT Seats, InReportNoSeat FROM Copilot_Totals'
    Check 'G3 CopilotProductExclude empty: Copilot Studio counts as a seat (12 seats), and r2 is no longer a report row without a seat' ($tc.Seats -eq 12 -and $tc.InReportNoSeat -eq 1) "$($tc.Seats) $($tc.InReportNoSeat)"
    Setting $db "CopilotProductExclude,Studio`r`nCopilotProductPattern,Business`r`n"
    $v2 = Verdict $db
    Check 'G4 CopilotProductPattern Business: one seat, singular words, no "never used" part, "The seat ... costs"' ($v2 -ceq '0 of 1 Copilot seat shows a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. The seat without recent use costs 100 USD per year.') $v2
    Check 'G4b with no seat used and some without recent use the state is crit' ((One $db 'SELECT State FROM Copilot_Verdict').State -eq 'crit')
    Setting $db "CopilotProductPattern,Extra`r`n"
    $v3 = Verdict $db
    Check 'G5 one never-used seat: "1 has never been used; the seat without recent use costs 50 EUR per year."' ($v3 -ceq '0 of 1 Copilot seat shows a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. 1 has never been used; the seat without recent use costs 50 EUR per year.') $v3
    Setting $db "CopilotProductPattern,nothing-matches-this`r`n"
    $v4 = Verdict $db
    Check 'G6 no seat, a report with holders: both facts, singular and plural right' ($v4 -ceq 'No Copilot seat was found in the licence data. Microsoft''s usage report as of 2026-12-10 lists 12 licence holders with no seat found in the licence data.') $v4
    $st4 = QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord'
    Check 'G6b with no seat the status rows say there is nothing to measure and have no figure (never a 0)' ($st4[0].Figure -eq 0 -and $st4[0].Sentence -ceq 'No Copilot seat was found in the licence data.' -and @($st4 | Select-Object -Skip 1 -First 5 | Where-Object { $null -ne $_.Figure }).Count -eq 0 -and $st4[1].Sentence -ceq 'No Copilot seat was found in the licence data, so there is nothing to measure.' -and (One $db 'SELECT State FROM Copilot_Verdict').State -eq 'neutral')
    Setting $db "CopilotProductPattern,Copilot`r`n"
    # prices: one of the two products without a price, then none
    Csv $db 'LicencePrice' "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nCOPILOT_BIZ,100,USD,`r`n"
    $v5 = Verdict $db
    Check 'P1 some seats have no price: the cost counts the priced ones and says how many are not counted' ($v5 -ceq '4 of 11 Copilot seats show a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. 4 have never been used; together the seats without recent use cost 100 USD per year; 5 seats have no price and are not counted. 1 seat is not in the report, so its use is not known.') $v5
    $s5 = (QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord')[4]
    Check 'P1b the cost status: one currency gives the number and the unit' ($s5.Figure -eq 100 -and $s5.Unit -eq 'USD per year' -and $s5.Note -ceq '5 seats have no price and are not counted.')
    # a price row with no currency is not used (not '(no currency)' as a currency): the licence counts as not priced and the sentence says how many rows were left out
    Csv $db 'LicencePrice' "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nCOPILOT_BIZ,100,USD,`r`nM365_COPILOT,200,,`r`n"
    $s5c = (QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord')[4]
    Check 'P1c a price row without a currency is not used: Copilot_Price has no row for it and no currency is ever the words "(no currency)"; the figure is the same as without the row; the unused-cost sentence says "1 price row without a currency left out, not used."' ((QOn $db "SELECT COUNT(*) AS N FROM Copilot_Price WHERE lower(SkuKey) = 'm365_copilot' OR Currency IS NULL OR Currency LIKE '%currency%'")[0].N -eq 0 -and $s5c.Figure -eq $s5.Figure -and $s5c.Sentence -clike '*1 price row without a currency left out, not used.' -and $s5.Sentence -cnotlike '*without a currency*') $s5c.Sentence
    Csv $db 'LicencePrice' "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`n"
    $v6 = Verdict $db
    Check 'P2 no price at all: the sentence says the cost is not known, it does not say 0' ($v6 -ceq '4 of 11 Copilot seats show a recorded use in the last 30 days, according to Microsoft''s usage report as of 2026-12-10. 4 have never been used. No price is set for Copilot, so what the seats without recent use cost is not known. 1 seat is not in the report, so its use is not known.') $v6
    $s6 = (QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord')[4]
    Check 'P2b the cost status without a price: no figure, neutral, the sentence says why' ($null -eq $s6.Figure -and $s6.State -eq 'neutral' -and $s6.Sentence -ceq 'No price is set for Copilot, so what the 6 seats without recent use cost is not known.') $s6.Sentence
    Csv $db 'LicencePrice' $price

    # ---- the report's own date moves the states, not today's
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Land $s 'graph-report-copilot-usage-user-detail' @{ Report_CopilotUsageUserDetail = @(foreach ($row in (Detail-Rows)) { $row[(Col 'Report Refresh Date')] = '2027-01-19'; $row }) } $collected.AddDays(1) } finally { Close-MggStore -Store $s }
    $v7 = One $db 'SELECT AsOfDate, Used, NoRecentUse FROM Copilot_Totals'
    Check 'D1 the same dates against a report refreshed 40 days later: f1 (2026-12-07) is now 43 days before the report date, so only the seats used within 30 days of 2027-01-19 count (none)' ($v7.AsOfDate -eq '2027-01-19' -and $v7.Used -eq 0 -and (One $db "SELECT DaysSinceUse FROM Copilot_Seat WHERE UserPrincipalName = 'f1@contoso.example'").DaysSinceUse -eq 43)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Land-All $s $collected.AddDays(2) } finally { Close-MggStore -Store $s }
    Check 'D2 the report of 2026-12-10 again: the states are back' ((One $db 'SELECT Used FROM Copilot_Totals').Used -eq 4 -and (Verdict $db) -ceq $want)

    # ---- the report is not there / the names are hidden
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        Land $s 'graph-report-copilot-usage-user-detail' @{ Report_CopilotUsageUserDetail = @(foreach ($row in (Detail-Rows)) { $row[(Col 'User Principal Name')] = ([guid]::NewGuid().ToString('N')); $row[(Col 'Display Name')] = ([guid]::NewGuid().ToString('N')); $row }) } $collected.AddDays(3)
    } finally { Close-MggStore -Store $s }
    $vc = Verdict $db; $tcn = One $db 'SELECT * FROM Copilot_Totals'
    Check 'N1 the names in the report are concealed (hashes): every seat is Not known, the sentence says why and what to do' ($vc -ceq 'Microsoft''s usage report as of 2026-12-10 conceals user names, so it cannot be matched to the 11 Copilot seats. Show user names in the report settings of the Microsoft 365 admin centre to see their use.' -and $tcn.NotKnown -eq 11 -and $tcn.Used -eq 0 -and $tcn.ReportState -eq 'Concealed' -and $tcn.InReportNoSeat -eq 0 -and (One $db 'SELECT StateReason FROM Copilot_Seat LIMIT 1').StateReason -eq 'The usage report conceals user names') $vc
    $stc = QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord'
    Check 'N1b the status says Not known with no figure, and the first word of the sentence is Not' ($stc[1].Sentence -like 'Not known: Microsoft''s usage report as of 2026-12-10 conceals user names*' -and $null -eq $stc[1].Figure -and $null -eq $stc[2].Figure -and $null -eq $stc[3].Figure -and (QOn $db 'SELECT * FROM Copilot_ActionAll').Count -eq 0)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Land $s 'graph-report-copilot-usage-user-detail' @{ Report_CopilotUsageUserDetail = @() } $collected.AddDays(4) } finally { Close-MggStore -Store $s }
    $vn = Verdict $db
    Check 'N2 no user report collected (an empty load): the seats are Not known, the sentence says the report has not been collected' ($vn -ceq '11 Copilot seats were found in the licence data; Microsoft''s usage report has not been collected yet, so their use is not known.' -and (One $db 'SELECT ReportState FROM Copilot_Totals').ReportState -eq 'None' -and (One $db 'SELECT StateReason FROM Copilot_Seat LIMIT 1').StateReason -eq 'No usage report has been collected') $vn
    $stn = QOn $db 'SELECT * FROM Copilot_Status ORDER BY Ord'
    Check 'N2b the status rows with no report: neutral, no figure but the seat count, the Why sentence' ($stn[0].Figure -eq 11 -and $stn[1].Sentence -ceq 'Not known: Microsoft''s usage report has not been collected yet.' -and @($stn | Select-Object -Skip 1 -First 5 | Where-Object { $null -ne $_.Figure }).Count -eq 0 -and @($stn | Where-Object { $_.State -notin 'neutral' }).Count -eq 0)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try { Land-All $s $collected.AddDays(5) } finally { Close-MggStore -Store $s }

    # ---- the join on the user principal name uses the feed's declared index (the house form: COLLATE NOCASE on the column as landed)
    $plan = QOn $db 'EXPLAIN QUERY PLAN SELECT * FROM Copilot_Seat__src'
    $planLine = @($plan | Where-Object { $_.detail -match 'Report_CopilotUsageUserDetail' -and $_.detail -match 'INDEX' } | ForEach-Object { [string]$_.detail })
    Write-Host ('NOTE  plan lines on the report table: ' + ($planLine -join ' | '))
    Check 'J1 the report row of a seat is found through the declared index IX_Report_CopilotUsageUserDetail_Key_User_Principal_Name, never by a scan' (@($planLine | Where-Object { $_ -match 'USING (COVERING )?INDEX IX_Report_CopilotUsageUserDetail_Key_User_Principal_Name' }).Count -ge 1 -and @($plan | Where-Object { $_.detail -match '^SCAN u' }).Count -eq 0) ($planLine -join ' | ')

    # ---- the engine's exceptions apply to the findings of this pack
    $e4 = $uid['f4']
    $hdr = "Pack,Rule,Kind,ObjectKey,Reason,ApprovedBy,DecidedOn,EndsOn,Cost,Currency,Note`r`n"
    $before = (One $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'copilot'").N
    Csv $db 'Exception' ($hdr + "copilot,seat-never-used,ObjectKey,$e4,Seat kept for a project that starts in January,ada@contoso.example,2026-12-01,2099-01-01,,,`r`n")
    $acc = QOn $db "SELECT State, ExceptionReason, ExceptionApprovedBy, ExceptionEndsOn FROM Mgg_FindingState WHERE Pack = 'copilot' AND ObjectKey = '$e4'"
    Check 'Z1 an accepted exception removes the finding from the open set (Mgg_Action: 5 findings become 4)' ($before -eq 5 -and (One $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'copilot'").N -eq 4 -and (QOn $db "SELECT 1 FROM Mgg_Action WHERE Pack = 'copilot' AND ObjectKey = '$e4'").Count -eq 0)
    Check 'Z2 and the finding shows as Accepted, with the reason and the approver' ($acc.Count -eq 1 -and $acc[0].State -ceq 'Accepted' -and $acc[0].ExceptionReason -ceq 'Seat kept for a project that starts in January' -and $acc[0].ExceptionApprovedBy -ceq 'ada@contoso.example' -and $acc[0].ExceptionEndsOn -like '2099-*') (Cells $acc 'State', 'ExceptionReason')
    Check 'Z3 the other four findings are still Open' ((One $db "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'copilot' AND State = 'Open'").N -eq 4)
    Csv $db 'Exception' $hdr
    Check 'Z4 without the exception the five findings are open again' ((One $db "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'copilot'").N -eq 5)

    # ---- the copies of the licences pack's definitions agree with the licences pack (a second store that has both)
    $dba = Join-Path $tmp 'agree\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dba)
    New-Store $dba -Seats -Report
    Csv $dba 'LicencePrice' ($price + "M365_COPILOT,400,EUR,2999-01-01`r`nM365_COPILOT,not a number,EUR,`r`n"); Csv $dba 'LicenceProduct' $names
    Csv $dba 'DoNotDelete' ($dnd + "Object Id,$($uid['f3']),*,,Id form,,,,`r`nNamePattern,*l2@*,Licence,,Pattern form,,,,`r`nUserPrincipalName,x@contoso.example,Inactive,,Other scope,,,,`r`nSomethingElse,ignored,*,,,,,,`r`n")
    $ra = Install $dba @('licences', 'fx', 'copilot')
    Check 'K0 both packs install on the same store' ($ra.Code -eq 0 -and $ra.Output -match 'report=licences .*notReadable=0' -and $ra.Output -match 'report=copilot .*notReadable=0') $ra.Output
    $pc = QOn $dba "SELECT lower(trim(SkuPartNumber)) AS K, YearlyPrice, Currency FROM Licence_Price WHERE YearlyPrice IS NOT NULL ORDER BY 1"
    $pk = QOn $dba "SELECT SkuKey AS K, YearlyPrice, Currency FROM Copilot_Price ORDER BY 1"
    Check 'K1 Copilot_Price agrees with Licence_Price on every priced licence (valid from, bad numbers, newest row, currency)' ($pc.Count -ge 3 -and (Cells $pc 'K', 'YearlyPrice', 'Currency') -ceq (Cells $pk 'K', 'YearlyPrice', 'Currency')) ((Cells $pc 'K', 'YearlyPrice', 'Currency') + ' / ' + (Cells $pk 'K', 'YearlyPrice', 'Currency'))
    $lp = QOn $dba "SELECT Kind, Key, Pattern FROM Licence_Protect WHERE Scope IN ('licence', '*') AND Source = 'Setup_DoNotDelete' ORDER BY Kind, Key"
    $cp = QOn $dba "SELECT Kind, Key, Pattern FROM Copilot_Protect ORDER BY Kind, Key"
    Check 'K2 Copilot_Protect agrees with Licence_Protect (kinds, scopes, keys, patterns)' ($lp.Count -eq 3 -and (Cells $lp 'Kind', 'Key', 'Pattern') -ceq (Cells $cp 'Kind', 'Key', 'Pattern')) ((Cells $lp 'Kind', 'Key', 'Pattern') + ' / ' + (Cells $cp 'Kind', 'Key', 'Pattern'))
    $ls = QOn $dba "SELECT lower(UserId) AS U, lower(SkuId) AS S, Currency, YearlyValue, EntityLabel, AccountState, ProductName FROM Licence_Seat WHERE lower(SkuId) IN (SELECT lower(SkuId) FROM Copilot_Product) ORDER BY 1, 2"
    $cs = QOn $dba "SELECT lower(UserId) AS U, lower(SkuId) AS S, Currency, YearlyValue, EntityLabel, AccountState, ProductName FROM Copilot_Seat ORDER BY 1, 2"
    Check 'K3 Copilot_Seat agrees with Licence_Seat on the Copilot licences: the same seats, price, currency, entity, account state and product name' ($ls.Count -eq 11 -and (Cells $ls 'U', 'S', 'Currency', 'YearlyValue', 'EntityLabel', 'AccountState', 'ProductName') -ceq (Cells $cs 'U', 'S', 'Currency', 'YearlyValue', 'EntityLabel', 'AccountState', 'ProductName')) "$($ls.Count) $($cs.Count)"
    Check 'K4 and the people the do-not-delete list names (by name, by id, by pattern) are Protected' ((@((QOn $dba "SELECT UserPrincipalName FROM Copilot_Seat WHERE Protected = 1 ORDER BY 1") | ForEach-Object { ($_.UserPrincipalName -split '@')[0] }) -join ',') -eq 'f3,f8,l2')
    # ---- the rules of the pack: no per-person count, no forbidden word, no sign-in date
    $viewNames = @((QOn $db "SELECT name FROM sqlite_master WHERE type='view' AND name LIKE 'Copilot\_%' ESCAPE '\' ORDER BY name") | ForEach-Object { [string]$_.name })
    $person = 'Copilot_Seat', 'Copilot_NoSeat', 'Copilot_ActionAll', 'Copilot_Action'
    $okNumeric = 'DaysSinceUse', 'YearlyValue', 'StateSort', 'InReport', 'Protected', 'Priority'          # a date difference, a price, a sort key, a flag, a priority: none of them is a count of what a person did
    $badCol = [System.Collections.Generic.List[string]]::new(); $allText = [System.Collections.Generic.List[string]]::new()
    foreach ($vn2 in $viewNames) {
        $rows = QOn $db "SELECT * FROM $vn2"
        $cols = if ($rows.Count -gt 0) { @($rows[0].PSObject.Properties.Name) } else { @() }
        $cols = if ($cols.Count) { $cols } else { @((QOn $db "SELECT name FROM pragma_table_info('$vn2')") | ForEach-Object { [string]$_.name }) }
        foreach ($cn in $cols) {
            if ($cn -match '(?i)prompt|active.?days|usage.?days' -or ($cn -cmatch 'Count' -and -not ($vn2 -like 'Copilot_PackStatus*' -and $cn -in 'FeedCount', 'SetupCount'))) { $badCol.Add("$vn2.$cn is named like a count of use") }
            if ($vn2 -in $person -and $cn -notin $okNumeric) { foreach ($row in $rows) { $val = $row.$cn; if ($val -is [int] -or $val -is [long] -or $val -is [double] -or $val -is [decimal]) { $badCol.Add("$vn2.$cn holds a number per person"); break } } }
        }
        foreach ($row in $rows) { foreach ($p in $row.PSObject.Properties) { if ($p.Value -is [string]) { $allText.Add([string]$p.Value) } } }
    }
    Check 'Q1 no view column exposes a per-person count: no column named like a prompt, active-day or count figure, and no person-level view has a number other than the days since use, the price, a sort key, a flag or a priority' ($badCol.Count -eq 0) ($badCol -join '; ')
    $viewSql = [IO.File]::ReadAllText((Join-Path $root 'reports\copilot\views.sql')); $code = ([regex]::Replace($viewSql, '--[^\r\n]*', ''))
    Check 'Q2 no view reads the prompt or active-day columns of the landing table (they stay in the landing table)' ($code -notmatch '(?i)Prompts_submitted|Active_Usage_Days|Prompts_Submitted|Total_Prompts|Average_Prompts')
    Check 'Q3 the last sign-in date is not used anywhere in the pack''s SQL' ($code -notmatch '(?i)sign.?in')
    $words = '(?i)inactive user|inactive|idle|dormant|lazy|unproductive|underperform|wasted by|slacker'
    Check 'Q4 none of the words that would describe a person (inactive, idle, dormant ...) is in the SQL of the pack (but the value "inactive" of the do-not-delete list''s Scope column, which Copilot_Protect has to recognise to leave that row out), or in any sentence, state or label its views return' (([regex]::Replace($code, '(?m)^.*Sc IN \(.*$', '')) -notmatch $words -and @($allText | Where-Object { $_ -match $words }).Count -eq 0) (@($allText | Where-Object { $_ -match $words } | Select-Object -First 2) -join '; ')
    $dashText = (@((Get-MggPackDashboardSet -PackPath (Join-Path $root 'reports\copilot')).Files | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n")
    Check 'Q5 nor in the dashboards' ($dashText -notmatch $words -and $dashText -notmatch '(?i)sign.?in' -and $dashText -notmatch '(?i)Prompts_|Active_Usage')
    Check 'Q6 the states of a seat are exactly the four words' ((@((QOn $db 'SELECT DISTINCT State FROM Copilot_Seat') | ForEach-Object State | Sort-Object) -join ',') -eq 'Never used,No recent use,Not known,Used')
    $asof = 'Copilot_Seat', 'Copilot_NoSeat', 'Copilot_Totals', 'Copilot_TotalsByCurrency', 'Copilot_ByEntity', 'Copilot_ByEntityValue', 'Copilot_ByApp', 'Copilot_Trend', 'Copilot_ActionAll', 'Copilot_Verdict'
    Check 'Q7 AsOfDate is in every person-level and summary view' (@($asof | Where-Object { @((QOn $db "SELECT name FROM pragma_table_info('$_')") | ForEach-Object name) -notcontains 'AsOfDate' }).Count -eq 0) (@($asof | Where-Object { @((QOn $db "SELECT name FROM pragma_table_info('$_')") | ForEach-Object name) -notcontains 'AsOfDate' }) -join ',')
    Check 'Q8 nothing compares with today: no clock anywhere in the SQL; the price in force (a price valid from a day after the data is not in force yet) counts from the data date of the pack' ($code -notmatch "(?i)'now'|current_date|current_timestamp" -and $code -match 'VK <= \(SELECT DataDate FROM Copilot_DataDate\)')

    # ---- timings on the fixture
    $timing = foreach ($vn3 in 'Copilot_Seat', 'Copilot_Totals', 'Copilot_ByEntity', 'Copilot_ByApp', 'Copilot_Verdict', 'Copilot_Status', 'Copilot_ActionAll') { $sw = [Diagnostics.Stopwatch]::StartNew(); $null = QOn $db "SELECT * FROM $vn3"; "$vn3 $([math]::Round($sw.Elapsed.TotalSeconds, 2)) s" }
    Write-Host ('NOTE  view timings on the fixture (11 seats): ' + ($timing -join ', '))

    # ============================================================ an empty store: nothing landed, nothing fails
    $dbe = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbe)
    $s = Open-MggStore -Path $dbe -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $dbe @('copilot')
    Check 'E1 the pack installs on an empty store, every view readable' ($r.Code -eq 0 -and $r.Output -match 'report=copilot .*notReadable=0') $r.Output
    $bad = @(); foreach ($vn4 in $viewNames) { try { $null = QOn $dbe "SELECT * FROM $vn4" } catch { $bad += "$vn4 $($_.Exception.Message)" } }
    Check 'E2 every view reads on an empty store' ($bad.Count -eq 0) ($bad -join '; ')
    Check 'E3 the verdict on an empty store is readable, neutral and says that nothing was collected (round 15: not "no seat found")' ((Verdict $dbe) -ceq 'Copilot seats not collected: the licences the tenant bought or the licences held by users were not read, so no seat can be counted.' -and (One $dbe 'SELECT State FROM Copilot_Verdict').State -eq 'neutral')
    $ste = QOn $dbe 'SELECT * FROM Copilot_Status ORDER BY Ord'
    Check 'E4 eight status rows on an empty store, all neutral, the figures of the measures empty (not 0)' ($ste.Count -eq 8 -and @($ste | Where-Object State -ne 'neutral').Count -eq 0 -and @($ste | Select-Object -Skip 1 -First 5 | Where-Object { $null -ne $_.Figure }).Count -eq 0 -and $ste[7].Sentence -ceq 'Microsoft''s usage report has not been collected yet.')
    Check 'E5 no seat, no finding, no row in the by-entity view; the by-app view says there is no seat' ((QOn $dbe 'SELECT * FROM Copilot_Seat').Count -eq 0 -and (QOn $dbe 'SELECT * FROM Copilot_Action').Count -eq 0 -and (QOn $dbe 'SELECT * FROM Copilot_ByEntity').Count -eq 0 -and @((QOn $dbe 'SELECT Note FROM Copilot_ByApp') | Where-Object { $_.Note -ne 'No Copilot seat was found in the licence data' }).Count -eq 0)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-CopilotPack: $script:pass passed, $script:fail failed"
exit $script:fail
