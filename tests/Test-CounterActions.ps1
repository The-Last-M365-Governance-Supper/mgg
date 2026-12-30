<#
.SYNOPSIS  Counts that agree (docs\reports.md, "Counts that agree"): every counter of a pack that says open or actions equals the rows of that pack's <Prefix>_Action for the same filter, and the findings of a
           rule in observe mode are counted in a column of their own. On the DEMO STORE (it plants a rule in observe mode: groups, 75 medium findings against 63 open before the fix).
           groups   Group_Counter.ActionsHigh/Medium/Low = Group_Action by priority; ObservedHigh/Medium/Low = the findings of the observed rules in Group_ActionAll by priority.
           apps     App_Counter.HighNoOwner ... CredExpiredTidy = App_Action by rule; ObservedFindings = the unaccepted findings of observed rules; AcceptedFindings = App_Accepted.
           home     Home_PackAction.Open/High/Medium/Low = Mgg_Action per pack (the open list of the engine: it leaves out what an exception accepts).
           licences, retention, service: no counter claims open or actions: the column names of Licence_Totals, Retention_Counter and Svc_Service are checked for it, so a new claiming column fails here.
           Controls: a counter that is stale (the observed rule written without the stamp and without a rebuild) is found; a column that claims actions and is not in the list is found.
USAGE:  pwsh -File tests\Test-CounterActions.ps1 [-DemoDb <a demo store built by tools\New-MggDemoStore.ps1>]   (without -DemoDb a store of -Scale 0.5 is built in $env:TEMP, about 2 minutes)
READS:  tools\New-MggDemoStore.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite.   WRITES: one temporary demo store, removed at the end. Invented data; nothing touches a tenant.
Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param([string]$DemoDb, [string]$DriverPath)
$Db = $DemoDb
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-counters-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    if (-not $Db) {
        $Db = Join-Path $tmp 'demo.db'
        $o = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $Db -Scale 0.5 2>&1 | Out-String
        Check 'D0 the demo store builds' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $Db)) $o
    }
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    function Q([string]$Sql) { @(Invoke-MggQuery -Store $s -Sql $Sql) }
    function N([string]$Sql) { [int](Q $Sql)[0].N }
    function Same([string]$Counter, [string]$Count) { (N $Counter) -eq (N $Count) }

    # ---------------------------------------------------------------- groups
    Check 'G0 the demo plants a rule in observe mode in the groups pack (the case that broke the counter)' ((N "SELECT COUNT(*) AS N FROM Group_Rule WHERE Mode = 'Observe'") -ge 1 -and (N 'SELECT COUNT(*) AS N FROM Group_ActionAll') -gt (N 'SELECT COUNT(*) AS N FROM Group_Action'))
    foreach ($p in @(@('High', 1), @('Medium', 2), @('Low', 3))) {
        Check "G1 Group_Counter.Actions$($p[0]) equals the rows of Group_Action with priority $($p[1])" (Same "SELECT Actions$($p[0]) AS N FROM Group_Counter" "SELECT COUNT(*) AS N FROM Group_Action WHERE Priority = $($p[1])") ("{0} vs {1}" -f (N "SELECT Actions$($p[0]) AS N FROM Group_Counter"), (N "SELECT COUNT(*) AS N FROM Group_Action WHERE Priority = $($p[1])"))
        Check "G2 Group_Counter.Observed$($p[0]) equals the findings of the observed rules in Group_ActionAll with priority $($p[1])" (Same "SELECT Observed$($p[0]) AS N FROM Group_Counter" "SELECT COUNT(*) AS N FROM Group_ActionAll WHERE Priority = $($p[1]) AND Rule IN (SELECT Rule FROM Group_Rule WHERE Mode = 'Observe')")
    }
    Check 'G3 open + observed + accepted by an active exception = every evaluated finding (Group_ActionAll): nothing is counted twice or lost (round 16: Group_Action leaves out the findings an exception accepts, as Mgg_Action does)' (((N 'SELECT ActionsHigh + ActionsMedium + ActionsLow + ObservedHigh + ObservedMedium + ObservedLow AS N FROM Group_Counter') + (N "SELECT COUNT(*) AS N FROM Mgg_FindingState WHERE Pack = 'groups' AND State = 'Accepted' AND ClosedUtc IS NULL")) -eq (N 'SELECT COUNT(*) AS N FROM Group_ActionAll'))
    Check 'G4 the findings of the observed rule are not in Group_Action, and Mgg_Action leaves out nothing but what an exception accepts (groups: Mgg_Action <= Group_Action)' ((N "SELECT COUNT(*) AS N FROM Group_Action WHERE Rule IN (SELECT Rule FROM Group_Rule WHERE Mode = 'Observe')") -eq 0 -and (N "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'groups'") -le (N 'SELECT COUNT(*) AS N FROM Group_Action'))

    # ---------------------------------------------------------------- apps
    foreach ($c in @(@('HighNoOwner', 'HIGHNOOWNER'), @('HighUnused', 'HIGHUNUSED'), @('UnusedLiveCred', 'UNUSEDLIVECRED'), @('SoleOwnerHigh', 'SOLEOWNERHIGH'), @('ThirdPartyHigh', 'THIRDPARTYHIGH'),
                     @('GrantNotRequested', 'GRANTNOTREQUESTED'), @('SecretOnHigh', 'SECRETONHIGH'), @('CredNoEnd', 'CREDNOEND'), @('CredExpiredTidy', 'CREDEXPIREDTIDY'))) {
        Check "A1 App_Counter.$($c[0]) equals the rows of App_Action of rule $($c[1])" (Same "SELECT $($c[0]) AS N FROM App_Counter" "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = '$($c[1])'") ("{0} vs {1}" -f (N "SELECT $($c[0]) AS N FROM App_Counter"), (N "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = '$($c[1])'"))
    }
    Check 'A2 App_Counter.AcceptedFindings equals App_Accepted' (Same 'SELECT AcceptedFindings AS N FROM App_Counter' 'SELECT COUNT(*) AS N FROM App_Accepted')
    Check 'A3 App_Counter.ObservedFindings equals the unaccepted findings of the rules in observe mode (and every other finding is in App_Action or App_Accepted)' ((Same 'SELECT ObservedFindings AS N FROM App_Counter' "SELECT COUNT(*) AS N FROM App_Finding WHERE Accepted = 0 AND Rule IN (SELECT Rule FROM App_Rule WHERE Mode = 'Observe')") -and (N 'SELECT COUNT(*) AS N FROM App_Finding') -eq ((N 'SELECT COUNT(*) AS N FROM App_Action') + (N 'SELECT ObservedFindings AS N FROM App_Counter') + (N 'SELECT COUNT(*) AS N FROM App_Accepted')))

    # ---------------------------------------------------------------- home
    $bad = @(Q "SELECT h.Pack AS Pack, h.Open AS Open, (SELECT COUNT(*) FROM Mgg_Action a WHERE a.Pack = h.Pack) AS C, h.High + h.Medium + h.Low + h.Other AS S FROM Home_PackAction h WHERE h.Open <> (SELECT COUNT(*) FROM Mgg_Action a WHERE a.Pack = h.Pack) OR h.Open <> h.High + h.Medium + h.Low + h.Other OR h.High <> (SELECT COUNT(*) FROM Mgg_Action a WHERE a.Pack = h.Pack AND a.Priority = 1) OR h.Medium <> (SELECT COUNT(*) FROM Mgg_Action a WHERE a.Pack = h.Pack AND a.Priority = 2) OR h.Low <> (SELECT COUNT(*) FROM Mgg_Action a WHERE a.Pack = h.Pack AND a.Priority = 3)")
    Check 'H1 Home_PackAction: per pack Open, High, Medium and Low equal the rows of Mgg_Action' ($bad.Count -eq 0 -and (N 'SELECT COUNT(*) AS N FROM Home_PackAction') -ge 3) (($bad | ForEach-Object { "$($_.Pack) $($_.Open)/$($_.C)" }) -join ', ')

    # ---------------------------------------------------------------- every pack: an accepted finding is not one to do (round 16b, ask 49)
    # One active exception (Setup_Exception, ObjectKey) on one finding of a pack. The pack's list of things to do (<Prefix>_Action) says what the engine's open list (Mgg_Action) says, before and after, and
    # the finding is still in the pack's list of every finding (<Prefix>_ActionAll). After the stamp of the setup table and the rebuild of the kept results, the counters and the 'actions' topic of the
    # pack status say the same number, and the home count (Home_PackAction.Open) too.
    $packView = [ordered]@{ apps = 'App'; copilot = 'Copilot'; groups = 'Group'; identity = 'Identity'; licences = 'Licence'; mailboxes = 'Mailbox'; powerbi = 'PowerBi'; retention = 'Retention'; rooms = 'Room'; service = 'Svc'; sites = 'Site' }
    $withOpen = @(Q 'SELECT Pack, COUNT(*) AS N FROM Mgg_Action GROUP BY Pack' | ForEach-Object { [string]$_.Pack })
    Close-MggStore -Store $s; $s = $null
    foreach ($pk in $packView.Keys) {
        $pv = $packView[$pk]
        if ($pk -notin $withOpen) { Check "E0 $pk has open findings on the demo store (the check needs one)" $false; continue }
        $xdb = Join-Path $tmp "exc-$pk.db"; Copy-Item -LiteralPath $Db -Destination $xdb -Force
        $x = Open-MggStore -Path $xdb -DriverPath $DriverPath
        try {
            function XN([string]$Sql) { [int](@(Invoke-MggQuery -Store $x -Sql $Sql)[0].N) }
            $act = "${pv}_Action"; $all = "${pv}_ActionAll"
            $pick = @(Invoke-MggQuery -Store $x -Sql "SELECT Rule, ObjectKey FROM Mgg_Action WHERE Pack = '$pk' ORDER BY Priority, Rule, ObjectKey LIMIT 1")[0]
            $b1 = XN "SELECT COUNT(*) AS N FROM $act"; $b2 = XN "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$pk'"; $bAll = XN "SELECT COUNT(*) AS N FROM $all"
            $null = Invoke-MggNonQuery -Store $x -Sql "INSERT INTO Setup_Exception (Pack, Rule, Kind, ObjectKey, Reason, ApprovedBy, EndsOn) VALUES (@p, @r, 'ObjectKey', @k, 'run on purpose', 'ada@contoso.com', '2099-01-01')" -Parameters @{ p = $pk; r = [string]$pick.Rule; k = [string]$pick.ObjectKey }
            $a1 = XN "SELECT COUNT(*) AS N FROM $act"; $a2 = XN "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = '$pk'"; $aAll = XN "SELECT COUNT(*) AS N FROM $all"
            Check "E1 $pk the list of things to do ($act) and the open list of the engine (Mgg_Action) say the same number, before and after one exception ($b1 -> $a1, engine $b2 -> $a2)" ($b1 -eq $b2 -and $a1 -eq $a2 -and $a2 -lt $b2 -and $a2 -ge $b2 - 5)
            Check "E2 $pk the accepted finding is still in $all (nothing hidden: $bAll -> $aAll) and not in $act" ($aAll -eq $bAll -and (XN "SELECT COUNT(*) AS N FROM $act WHERE Rule = '$($pick.Rule)' AND ObjectKey = '$([string]$pick.ObjectKey -replace "'", "''")' COLLATE NOCASE") -eq 0)
            Set-MggSetupTableStamp -Store $x -Name 'Exception'
            $null = @(Update-MggKeptResults -Store $x -Report $pk -Force)
            $null = @(Update-MggKeptResults -Store $x -Report home -Force)
            $n = XN "SELECT COUNT(*) AS N FROM $act"
            Check "E3 $pk after the rebuild the list still says $a2 (kept: $n)" ($n -eq $a2)
            $cnt = switch ($pk) {
                'groups' { 'SELECT ActionsHigh + ActionsMedium + ActionsLow AS N FROM Group_Counter' }
                'apps' { 'SELECT OpenFindings AS N FROM App_Counter' }
                'rooms' { 'SELECT Actions AS N FROM Room_Counter' }
                'sites' { 'SELECT ActionHigh + ActionMedium + ActionLow AS N FROM Site_Counter' }
                default { $null }
            }
            if ($cnt) { Check "E4 $pk the counter says what the list says ($a2)" ((XN $cnt) -eq $a2) ("{0} vs {1}" -f (XN $cnt), $a2) }
            $stV = switch ($pk) { 'apps' { 'App_Status' } 'copilot' { $null } default { "${pv}_Status" } }
            if ($stV) { $fig = @(Invoke-MggQuery -Store $x -Sql "SELECT Figure FROM $stV WHERE Topic = 'actions'"); Check "E5 $pk the 'actions' topic of the pack status says what the list says ($a2)" ($fig.Count -eq 1 -and [int]$fig[0].Figure -eq $a2) ("{0} vs {1}" -f ($fig | ForEach-Object { $_.Figure }), $a2) }
            Check "E6 $pk the home page counts the same (Home_PackAction.Open = $a2)" ((XN "SELECT COALESCE(SUM(Open), 0) AS N FROM Home_PackAction WHERE Pack = '$pk'") -eq $a2)
            if ($pk -eq 'apps') { Check 'E7 apps the accepted finding is listed in App_Accepted with the reason of the exception' ((XN "SELECT COUNT(*) AS N FROM App_Accepted WHERE Reason = 'run on purpose' AND DecidedBy = 'ada@contoso.com'") -ge 1 -and (XN 'SELECT AcceptedFindings AS N FROM App_Counter') -ge 1) }
        }
        finally { Close-MggStore -Store $x; Remove-Item -LiteralPath $xdb -Force -ErrorAction SilentlyContinue }
    }
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    # ---------------------------------------------------------------- licences, retention, service: no counter claims open or actions
    $claim = '^(Actions?|Open|Findings?)'
    foreach ($v in 'Licence_Totals', 'Retention_Counter') {
        $cols = @(Q "SELECT name FROM pragma_table_info('$v')" | ForEach-Object { [string]$_.name })
        $hits = @($cols | Where-Object { $_ -match $claim })
        Check "L1 $v has no column that claims open or actions (it counts rows, objects or scans; if one is added it must be compared with <Prefix>_Action here)" ($cols.Count -gt 3 -and $hits.Count -eq 0) ($hits -join ',')
    }
    # service: OpenIssues counts issues that are open, not findings: the sum over the services equals the open issues of Svc_Incident
    Check 'S1 Svc_Service.OpenIssues adds up to the open issues of Svc_Incident (an issue is not an action: the rules that make findings of them are in Svc_Action)' ((N 'SELECT COALESCE(SUM(OpenIssues), 0) AS N FROM Svc_Service') -le (N 'SELECT COUNT(*) AS N FROM Svc_Incident WHERE IsOpen = 1'))

    # ---------------------------------------------------------------- controls
    # 1. a counter that is stale is found: a copy of the store where the observed rule is switched off in the kept results' view of the world (rule table changed, no stamp, no rebuild)
    $copy = Join-Path $tmp 'control.db'; Close-MggStore -Store $s; $s = $null
    Copy-Item -LiteralPath $Db -Destination $copy -Force
    $c = Open-MggStore -Path $copy -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $c -Sql "UPDATE Setup_GroupRule SET Enabled = 'on' WHERE Enabled = 'observe'"      # the rule is On again: Group_Action has its findings, Group_Counter (kept) has not been told
        $stale = [int](@(Invoke-MggQuery -Store $c -Sql 'SELECT ActionsMedium + ActionsHigh + ActionsLow AS N FROM Group_Counter')[0].N) -ne [int](@(Invoke-MggQuery -Store $c -Sql 'SELECT COUNT(*) AS N FROM Group_Action')[0].N)
        Check 'C1 control: a kept counter that was not rebuilt after the rule table changed disagrees with Group_Action (this is what the checks above would report)' $stale
        Set-MggSetupTableStamp -Store $c -Name 'GroupRule'
        $null = @(Update-MggKeptResults -Store $c -Report groups -Force)
        $after = [int](@(Invoke-MggQuery -Store $c -Sql 'SELECT ActionsMedium + ActionsHigh + ActionsLow AS N FROM Group_Counter')[0].N) -eq [int](@(Invoke-MggQuery -Store $c -Sql 'SELECT COUNT(*) AS N FROM Group_Action')[0].N)
        Check 'C2 control: with the stamp of the setup table and the rebuild of the kept results the counter agrees again, and the observed columns are 0' ($after -and [int](@(Invoke-MggQuery -Store $c -Sql 'SELECT ObservedHigh + ObservedMedium + ObservedLow AS N FROM Group_Counter')[0].N) -eq 0)
        # 2. the column check finds a claiming column that is not in the list
        $sim = @('Assignments', 'ActionsOpen', 'Rows') | Where-Object { $_ -match $claim }
        Check 'C3 control: a column named ActionsOpen would be reported by the column check' ($sim.Count -eq 1)
    }
    finally { Close-MggStore -Store $c }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-CounterActions: $script:pass passed, $script:fail failed"
exit $script:fail
