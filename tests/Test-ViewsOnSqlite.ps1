<#
.SYNOPSIS  Every view of the store runs on a given SQLite command line (the version a Grafana SQLite data source brings, 3.54.1 measured): "VIEWs and/or subqueries nested too deep" is a failure, except the named __src views.
READS:  tools\Test-MggViewsOnSqlite.ps1, the demo store (demo\mgg-demo.db when present, else built in a temp folder: invented data, about 5 minutes), the command line named by the environment variable MGG_SQLITE_CLI.
WRITES: temporary files only (removed at the end). No network, no tenant.
Without MGG_SQLITE_CLI (a path to a sqlite3 command line) or without the SQLite driver: one SKIPPED line with the reason, exit 0. Exit code = number of failed checks.
Groups: T the tool itself on a tiny store (a view it must report, the exit codes, -Skip, -Twice), V every view of the demo store on the given command line: once (V1 to V4) and read twice in one statement (V5 to V7, the tool's -Twice).
#>
# mgg-test-timeout-minutes: 30
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$cli = $env:MGG_SQLITE_CLI
if (-not $cli) { Write-Host 'SKIPPED: the environment variable MGG_SQLITE_CLI is not set (set it to the path of a sqlite3 command line, for example the 3.54.1 one a Grafana SQLite data source brings); no other SQLite version is tried'; exit 0 }
if (-not (Test-Path -LiteralPath $cli -PathType Leaf)) { Write-Host "SKIPPED: MGG_SQLITE_CLI names no file: $cli"; exit 0 }
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tool = Join-Path $root 'tools\Test-MggViewsOnSqlite.ps1'
$pwsh = (Get-Process -Id $PID).Path
. (Join-Path $PSScriptRoot 'TestTemp.ps1')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-vsql-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp

# The views that fail on SQLite 3.54.1 and are LEFT as they are: each is the source (name__src) of a table the engine builds on its own SQLite (the kept tables, written by the installer
# with the engine's driver, 3.46.1), which is what a panel reads. A view is only named here with its reason; a view that is not named here and fails is a failure of this suite.
# The reason is the same for all: the text mentions a heavy common table expression or view many times, and 3.54.1 expands it again at every mention (a budget of 1000 cursors per statement);
# a rewrite of each one (as for App_Coverage, Copilot_Status, Licence_DataDate) is a larger change than the other views needed, and nothing reads the source directly.
$known = @{
    'App_Finding__src'          = 'source of the kept table App_Finding'
    'Group_ActionAll__src'      = 'source of the kept table Group_ActionAll'
    'Group_ObjectEntity__src'   = 'source of the kept table Group_ObjectEntity'
    'Licence_ActionAll__src'    = 'source of the kept table Licence_ActionAll'
    'Licence_Status__src'       = 'source of the kept table Licence_Status'
    'Mailbox_Name__src'         = 'source of the kept table Mailbox_Name'
    'Room_Name__src'            = 'source of the kept table Room_Name'
}

# The views that pass once and fail when READ TWICE in one statement (the second pass of the tool, -Twice: a page that reads a view in two tiles, or twice in a query, pays its cursors twice).
# Each is the source (name__src) of a kept table, read by nothing directly; a panel reads the kept table, one cursor. A view is only named here with its reason; a view that fails twice and is not named here is a failure of this suite.
# The reason is the same for all: the text reads its inputs through several heavy views, and 3.54.1 expands each again at every mention. The reader-facing views (App_ChangeRow, App_Control, App_UsageFlag, Copilot_Figures,
# Copilot_Status, Copilot_Verdict) and the sources App_Change__src and App_Usage__src were rewritten to read each input once and are NOT named here.
$knownTwice = @{
    'App_NotesValue__src'       = 'source of the kept table App_NotesValue'
    'App_ObjectEntity__src'     = 'source of the kept table App_ObjectEntity'
    'Mailbox_AccessChange__src' = 'source of the kept table Mailbox_AccessChange'
    'Retention_ActionAll__src'  = 'source of the kept table Retention_ActionAll'
    'Room_Change__src'          = 'source of the kept table Room_Change'
    'Site_Change__src'          = 'source of the kept table Site_Change (the newest-load-is-not-a-full-load test adds one level of nesting)'
}
try {
    # ---- T the tool on a tiny store made with the command line itself
    $mini = Join-Path $tmp 'mini.db'
    & $cli $mini 'CREATE TABLE T(a); INSERT INTO T VALUES (1),(2); CREATE VIEW V_Good AS SELECT a FROM T; CREATE VIEW V_Good2 AS SELECT a + 1 AS a FROM V_Good; CREATE TABLE Gone(a); CREATE VIEW V_Broken AS SELECT a FROM Gone; DROP TABLE Gone;' 2>&1 | Out-Null
    Check 'T0 the tiny store was made by the command line' ((Test-Path -LiteralPath $mini) -and $LASTEXITCODE -eq 0)
    $o = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli $cli 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'T1 a view the command line refuses is named with its error and the exit code is 1' ($c -eq 1 -and $o -match 'FAIL\s+V_Broken\s+.*no such table' -and $o -notmatch 'FAIL\s+V_Good') "exit $c`n$o"
    Check 'T2 the summary says "views 3, passed 2, failed 1"' ($o -match 'views 3, passed 2, failed 1') $o
    $o = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli $cli -Skip 'V_Broken' 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'T3 with -Skip naming the broken view the exit code is 0 and the summary counts two views' ($c -eq 0 -and $o -match 'views 2, passed 2, failed 0') "exit $c`n$o"
    $o = & $pwsh -NoProfile -File $tool -Store (Join-Path $tmp 'nothing.db') -SqliteCli $cli 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'T4 a store that does not exist: exit 2' ($c -eq 2) "exit $c`n$o"
    $o = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli (Join-Path $tmp 'no-such-sqlite3.exe') 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'T5 a command line that does not exist: exit 2' ($c -eq 2) "exit $c`n$o"
    $before = (Get-FileHash -LiteralPath $mini).Hash
    $null = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli $cli 2>&1
    Check 'T6 the store itself is not changed (the tool reads a copy)' ((Get-FileHash -LiteralPath $mini).Hash -eq $before)
    $o = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli $cli -Skip 'V_Broken' -Twice 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'T7 with -Twice every view that passed once is read twice: the summary adds "read twice: 2 views, failed 0", no FAIL-TWICE line, exit 0' ($c -eq 0 -and $o -match 'views 2, passed 2, failed 0' -and $o -match 'read twice: 2 views, failed 0' -and $o -notmatch 'FAIL-TWICE') "exit $c`n$o"
    $o = & $pwsh -NoProfile -File $tool -Store $mini -SqliteCli $cli 2>&1 | Out-String
    Check 'T8 without -Twice there is no second pass (no "read twice" line)' ($o -notmatch 'read twice') $o

    # ---- V every view of the demo store
    if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1), so no demo store can be built'; $script:skipV = $true }
    else {
        $demo = Join-Path $root 'demo\mgg-demo.db'
        if (-not (Test-Path -LiteralPath $demo)) {
            Write-Host 'INFO  building the demo store in a temp folder (about 5 minutes)'
            $demo = Join-Path $tmp 'demo\mgg-demo.db'
            $null = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $demo 2>&1
        }
        . (Join-Path $PSScriptRoot 'TestDemoGuard.ps1'); Assert-MggDemoStoreFree $demo
        $o = & $pwsh -NoProfile -File $tool -Store $demo -SqliteCli $cli -Twice 2>&1 | Out-String
        $ver = if ($o -match 'SQLite (\S+?),') { $Matches[1] } else { '?' }
        Write-Host "INFO  SQLite ${ver} ($cli)"
        $failed = @([regex]::Matches($o, '(?m)^FAIL\s+(\S+)\s+(.*)$') | ForEach-Object { [pscustomobject]@{ Name = $_.Groups[1].Value; Why = $_.Groups[2].Value.Trim() } })
        $sum = [regex]::Match($o, 'views (\d+), passed (\d+), failed (\d+)')
        Check 'V0 the tool ran over the store and printed its summary' $sum.Success $o
        Check 'V1 the store has views (more than 400)' ($sum.Success -and [int]$sum.Groups[1].Value -gt 400) $o
        $unknown = @($failed | Where-Object { -not $known.ContainsKey($_.Name) })
        Check "V2 no view fails except the named __src views ($($known.Count) named): $($failed.Count) failed, $($unknown.Count) not named" ($unknown.Count -eq 0) (($unknown | ForEach-Object { "$($_.Name): $($_.Why)" }) -join '; ')
        foreach ($u in $unknown) { Write-Host "FAIL  V2 $($u.Name) fails on SQLite ${ver} and is not a named exception: $($u.Why)" }
        Check 'V3 every failure is the nested-too-deep refusal (no other error hides in the named views)' (@($failed | Where-Object { $_.Why -notmatch 'nested too deep' }).Count -eq 0) (($failed | Where-Object { $_.Why -notmatch 'nested too deep' } | ForEach-Object { "$($_.Name): $($_.Why)" }) -join '; ')
        foreach ($k in $known.Keys | Sort-Object) { if (-not ($failed | Where-Object Name -eq $k)) { Write-Host "INFO  $k passes on SQLite ${ver}: it can be taken off the list of known exceptions" } }
        # the second pass: every view that passed once is read twice in one statement
        $failedTwice = @([regex]::Matches($o, '(?m)^FAIL-TWICE\s+(\S+)\s+(.*)$') | ForEach-Object { [pscustomobject]@{ Name = $_.Groups[1].Value; Why = $_.Groups[2].Value.Trim() } })
        $sumT = [regex]::Match($o, 'read twice: (\d+) views, failed (\d+)')
        Check 'V5 the tool ran the second pass over the store (read twice: every view that passed once)' ($sumT.Success -and [int]$sumT.Groups[1].Value -eq [int]$sum.Groups[2].Value) $o
        $unknownT = @($failedTwice | Where-Object { -not $knownTwice.ContainsKey($_.Name) })
        Check "V6 no view fails when read twice except the named __src views ($($knownTwice.Count) named): $($failedTwice.Count) failed, $($unknownT.Count) not named" ($unknownT.Count -eq 0) (($unknownT | ForEach-Object { "$($_.Name): $($_.Why)" }) -join '; ')
        foreach ($u in $unknownT) { Write-Host "FAIL  V6 $($u.Name) fails when read twice on SQLite ${ver} and is not a named exception: $($u.Why)" }
        foreach ($k in $knownTwice.Keys | Sort-Object) { if (-not ($failedTwice | Where-Object Name -eq $k)) { Write-Host "INFO  $k passes when read twice on SQLite ${ver}: it can be taken off the list of known exceptions to the second pass" } }
        $twiceMustPass = 'App_ChangeRow', 'App_Control', 'App_UsageFlag', 'App_DataState', 'App_ChangeBase', 'App_PackStatus__src', 'App_Inventory', 'App_SignInSetting', 'App_AuditChange', 'App_ChangeField', 'Licence_PoolChangeCounted', 'Licence_PoolHistoryCounted', 'Copilot_Figures', 'Copilot_Status', 'Copilot_Verdict'
        Check "V7 the reader-facing views that were rewritten to read each input once pass when read twice: $($twiceMustPass -join ', ')" (@($failedTwice + $failed | Where-Object { $_.Name -in $twiceMustPass }).Count -eq 0) (($failedTwice + $failed | Where-Object { $_.Name -in $twiceMustPass } | ForEach-Object Name) -join ', ')
        Check 'V4 the reader-facing views that were fixed pass: App_ChangeRow, App_Change__src, Copilot_Status, Licence_DataDate, Licence_DoNotDelete, Licence_DoNotDeleteSummary, Notify_DoNotDeleteReview' (@($failed | Where-Object { $_.Name -in 'App_ChangeRow', 'App_Change__src', 'Copilot_Status', 'Licence_DataDate', 'Licence_DoNotDelete', 'Licence_DoNotDeleteSummary', 'Notify_DoNotDeleteReview', 'App_Coverage' }).Count -eq 0) (($failed | ForEach-Object Name) -join ', ')
    }
}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally { Remove-MggTestTemp -Path $tmp }
Write-Host "`nTest-ViewsOnSqlite: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
