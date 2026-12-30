<#
.SYNOPSIS  Every query (panels and variables) of every shipped dashboard JSON names a view once (house rule) and runs on SQLite 3.54.1 under "All" and under one real value.
READS:  tools\Test-MggDashboardsOnSqlite.ps1, tools\lib\ViewMentions.ps1, every reports\*\grafana*\*.json and dashboards\*.json, the demo store (built in a temp folder: invented data, about 8 minutes; or -DemoDb), the command line named by MGG_SQLITE_CLI.
WRITES: temporary files only (removed at the end). No network, no tenant.
Groups: M the counting of mentions on fixtures (comments, strings, variables, columns, quotes), T the tool itself on a tiny store (a view named twice, a query the command line refuses),
S every dashboard of the tree, static (needs the demo store for the catalogue of views), D the same dynamically on the command line (SKIPPED with one line without MGG_SQLITE_CLI, exit 0).
Why this suite exists: the other suites run panel queries on the driver's SQLite (3.46.1) and tools\Test-MggViewsOnSqlite.ps1 runs views, not panel queries, so a panel that names a heavy view twice
(apps "Unused", "Unused applications") passed everywhere and failed on a Grafana whose SQLite is 3.54.1. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
# mgg-test-timeout-minutes: 45
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
. (Join-Path $root 'tools\lib\ViewMentions.ps1')
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tool = Join-Path $root 'tools\Test-MggDashboardsOnSqlite.ps1'
$pwsh = (Get-Process -Id $PID).Path
$cli = $env:MGG_SQLITE_CLI; if ($cli -and -not (Test-Path -LiteralPath $cli -PathType Leaf)) { $cli = $null }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-dsql-t-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
try {
    # ---- M counting
    $v = @('App_Unused', 'Feed_Freshness', 'Licence_Class')
    function Rep([string]$s) { @(Get-MggRepeatedViews -Sql $s -Views $v) -join ',' }
    Check 'M1 a view named once is clean, in any case' ((Rep 'SELECT 1 FROM App_Unused') -eq '' -and (Rep 'select 1 from app_unused') -eq '')
    Check 'M2 a view named twice (a CTE and its fallback, as in the apps "Unused applications" panel) is found with its count' ((Rep 'WITH r AS (SELECT 1 FROM App_Unused) SELECT * FROM r UNION ALL SELECT 2 WHERE EXISTS (SELECT 1 FROM App_Unused)') -eq 'App_Unused x 2')
    Check 'M3 a mention inside a comment or a string is not counted' ((Rep "SELECT 'App_Unused' FROM App_Unused /* App_Unused */ -- App_Unused`n") -eq '')
    Check 'M4 a Grafana variable named like a view is not a mention' ((Rep 'SELECT 1 FROM Licence_Class WHERE c IN (${licence_class:sqlstring}) AND d = $licence_class') -eq '')
    Check 'M5 a column that follows a dot is not a mention; a double-quoted name is' ((Rep 'SELECT x.App_Unused FROM App_Unused x') -eq '' -and (Rep 'SELECT 1 FROM "App_Unused" JOIN App_Unused b') -eq 'App_Unused x 2')
    Check 'M6 two different views once each are clean; one of them twice is named' ((Rep 'SELECT 1 FROM App_Unused JOIN Feed_Freshness') -eq '' -and (Rep 'SELECT 1 FROM App_Unused JOIN Feed_Freshness JOIN Feed_Freshness') -eq 'Feed_Freshness x 2')
    Check 'M7 a kept table is a table: only the catalogue of views is counted' ((Rep 'SELECT 1 FROM KeptThing JOIN KeptThing') -eq '')

    # ---- T the tool on a tiny store and a fixture tree
    if ($cli) {
        $mini = Join-Path $tmp 'mini.db'
        & $cli $mini 'CREATE TABLE Meta(Key TEXT, Value TEXT); CREATE TABLE T(a, b); INSERT INTO T VALUES (1,2),(3,4); CREATE VIEW V_One AS SELECT a, b FROM T;' 2>&1 | Out-Null
        $fx = Join-Path $tmp 'fx'; $dir = Join-Path $fx 'reports\p\grafana'; $null = New-Item -ItemType Directory -Force -Path $dir
        function New-Dash([string]$Sql, [string]$VarSql = '') {
            $vars = @(); if ($VarSql) { $vars = @(@{ type = 'query'; name = 'x'; query = $VarSql; multi = $true; includeAll = $true; allValue = "'*'"; current = @{ text = @('All'); value = @('$__all') } }) }
            @{ title = 't'; templating = @{ list = $vars }; panels = @(@{ id = 1; type = 'stat'; title = 'P'; targets = @(@{ refId = 'A'; queryType = 'table'; rawQueryText = $Sql; queryText = $Sql; timeColumns = @() }) }) } | ConvertTo-Json -Depth 10
        }
        [IO.File]::WriteAllText((Join-Path $dir 'ok.json'), (New-Dash 'SELECT COUNT(*) AS n FROM V_One'))
        $o = & $pwsh -NoProfile -File $tool -Database $mini -SqliteCli $cli -Root $fx 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'T1 a clean dashboard: exit 0, one dashboard, no failure' ($c -eq 0 -and $o -match 'dashboards 1, queries 1' -and $o -cnotmatch 'FAIL') "exit $c`n$o"
        [IO.File]::WriteAllText((Join-Path $dir 'twice.json'), (New-Dash 'SELECT (SELECT COUNT(*) FROM V_One) + (SELECT COUNT(*) FROM V_One) AS n'))
        $o = & $pwsh -NoProfile -File $tool -Database $mini -SqliteCli $cli -Root $fx -Only 'twice.json' 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'T2 a query that names a view twice is reported by file, panel and view, and the exit code is 1' ($c -eq 1 -and $o -match "FAIL-STATIC\s+twice\.json / panel 'P': V_One x 2") "exit $c`n$o"
        [IO.File]::WriteAllText((Join-Path $dir 'broken.json'), (New-Dash 'SELECT nope FROM V_One'))
        $o = & $pwsh -NoProfile -File $tool -Database $mini -SqliteCli $cli -Root $fx -Only 'broken.json' 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'T3 a query the command line refuses is reported with its error (the right statement among several)' ($c -eq 1 -and $o -match "FAIL-RUN\s+broken\.json / panel 'P' \[(all|one)\]: .*no such column") "exit $c`n$o"
        [IO.File]::WriteAllText((Join-Path $dir 'var.json'), (New-Dash 'SELECT COUNT(*) AS n FROM V_One WHERE (''*'' IN (${x:sqlstring}) OR a IN (${x:sqlstring}))' 'SELECT a FROM V_One ORDER BY a'))
        $o = & $pwsh -NoProfile -File $tool -Database $mini -SqliteCli $cli -Root $fx -Only 'var.json' 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'T4 a variable query is run on the command line and its options fill the panel for "All" and for one value' ($c -eq 0 -and $o -match 'dashboards 1, queries 2' -and $o -match '1 variable statements') "exit $c`n$o"
        $o = & $pwsh -NoProfile -File $tool -Database $mini -SqliteCli $cli -Root $fx -Only 'broken.json' -SkipRun 'broken.json' 2>&1 | Out-String; $c = $LASTEXITCODE
        Check 'T5 -SkipRun lists a dashboard as SKIPPED-RUN and does not run it' ($c -eq 0 -and $o -match 'SKIPPED-RUN\s+broken\.json') "exit $c`n$o"
    } else { Write-Host 'SKIPPED T: the environment variable MGG_SQLITE_CLI is not set to a sqlite3 command line (3.54.1)' }

    # ---- S / D the whole tree against a demo store
    if (-not $DemoDb) {
        $DemoDb = Join-Path $tmp 'demo.db'
        $o = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale 0.5 -DriverPath $DriverPath 2>&1 | Out-String
        Check 'S0 a small demo store is built' ((Test-Path -LiteralPath $DemoDb) -and $LASTEXITCODE -eq 0) $o
    }
    if (Test-Path -LiteralPath $DemoDb) {
        $files = @(Get-MggDashboardFiles $root)
        Check "S1 the tree has dashboards of every kind: pack pages, generated pages and the dashboards folder ($($files.Count) files)" ($files.Count -ge 78 -and @($files | Where-Object { $_.FullName -match '\\grafana-generated\\' }).Count -ge 1 -and @($files | Where-Object { $_.Directory.Name -eq 'dashboards' }).Count -ge 1) ($files.Count)
        $o = & $pwsh -NoProfile -File $tool -Database $DemoDb -Static 2>&1 | Out-String
        $m = [regex]::Match($o, 'dashboards (\d+), queries (\d+) \(panel and variable\), static failures (\d+)')
        Check 'S2 every panel query and every variable query of every dashboard names each view once' ($m.Success -and $m.Groups[3].Value -eq '0' -and [int]$m.Groups[2].Value -gt 1000) ((($o -split "`r?`n") | Where-Object { $_ -match '^FAIL' } | Select-Object -First 5) -join ' | ')
        if ($cli) {
            # dashboards\shared-mailboxes.json is written for another schema (Report_MailboxUsageDetail_Current columns): it names no view twice (S2) but cannot run on this store
            $o = & $pwsh -NoProfile -File $tool -Database $DemoDb -SqliteCli $cli -SkipRun 'shared-mailboxes.json' 2>&1 | Out-String
            $m = [regex]::Match($o, 'static failures (\d+); run: (\d+) distinct panel statements and (\d+) variable statements, failures (\d+)')
            Write-Host ($o -split "`r?`n" | Where-Object { $_ -match '^(SQLite|dashboards|SKIPPED)' })
            Check 'D1 on the 3.54.1 command line every panel query and variable query of every dashboard runs, with every variable on "All" and on one real value' ($m.Success -and $m.Groups[4].Value -eq '0' -and $m.Groups[1].Value -eq '0' -and [int]$m.Groups[2].Value -gt 1000) ((($o -split "`r?`n") | Where-Object { $_ -match '^FAIL' } | Select-Object -First 5) -join ' | ')
        } else { Write-Host 'SKIPPED D: the environment variable MGG_SQLITE_CLI is not set (set it to the 3.54.1 sqlite3 command line)' }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-DashboardsOnSqlite: $script:pass passed, $script:fail failed"
exit $script:fail
