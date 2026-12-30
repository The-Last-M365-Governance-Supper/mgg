<#
.SYNOPSIS  Structural guard for the notifier's views (notify\views.sql, Notify_*): none may join a table of landed data without a usable index, row by row.
           The scale finding it keeps from coming back: Notify_GroupAction joined Group_Person (a view over every current directory user, PersonKey = lower(Id), an expression) on
           PersonKey, so the planner read the whole current load of users once for every finding: 0.2 s on 400 rows, 10 s on 2,000, over 60 s on 4,000 (time with the square of the store).
           Notify_OwnedFinding and Notify_SiteFinding did the same through Notify_Person (lower() on top of the key) and one correlated COUNT over Mgg_Ownership per unresolved row.
THE RULE:  in the EXPLAIN QUERY PLAN of every Notify_* view, a step that is NOT the first of its loop (a join step, run once for every row before it) must not be
           (a) a SEARCH on a landing table through its load index alone (IX_<Table>_Load (_LoadId=?)): that reads the whole current load for every outer row, or
           (b) a SCAN of a named table of the store that holds  or more rows (a short list, a constant list, a Setup_* table or a materialised subquery is not meant; a scan under an alias shows the alias only and is not covered).
           An automatic index, a key index and a search of a kept table by its declared index are all fine. Nothing is listed by hand: a new Notify_* view is checked the day it exists.
WHY A PLAN AND NOT A TIMER: a plan does not depend on the load of the machine, so the test cannot be flaky; it cannot be fooled by a fast disk or a small store, and it says WHICH step is wrong.
           (The store is small, 0.5 of the demo, but the planner takes the same decision on it as on a large one for the steps this rule names.)
NEGATIVE CONTROL (always run): on a copy of the store Group_Person is made a plain view again (the old state) and the rule must fire on Notify_GroupAction.
READS:  tools\New-MggDemoStore.ps1 (builds a demo store of invented data), notify\views.sql, the SQLite driver in lib\sqlite.   WRITES: a temporary folder under $env:TEMP, removed at the end.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$Store, [int]$BigRows = 200)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-nplans-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$sw = [Diagnostics.Stopwatch]::StartNew()

function Get-NotifyPlanHits($Store, [string]$View, $Big) {
    # the steps of the plan that break the rule, as text; the steps of one loop share a parent id, the first step of a loop runs once
    $hits = [System.Collections.Generic.List[string]]::new(); $seen = @{}
    foreach ($r in @(Invoke-MggQuery -Store $Store -Sql "EXPLAIN QUERY PLAN SELECT * FROM `"$View`"")) {
        $d = [string]$r.detail; $par = [int]$r.parent
        if ($d -match '^(SCALAR|CORRELATED|LIST|MATERIALIZE|CO-ROUTINE|MULTI-INDEX|COMPOUND|UNION|USE TEMP|LEFT-MOST|RECURSIVE|SETUP|BLOOM)') { continue }
        $first = -not $seen.ContainsKey($par)
        if ($d -match 'IX_Load_Feed') { continue }      # the lookup of the newest complete load (one row): the table of that load is then read once, not once per row
        $seen[$par] = 1
        if ($first) { continue }
        if ($d -match '^SEARCH \S+ USING (?:COVERING )?INDEX IX_\w+_Load \(_LoadId=\?\)') { $hits.Add($d) }
        elseif ($d -match '^SCAN (\w+)' -and $Big.ContainsKey($Matches[1])) { $hits.Add($d) }
    }
    , $hits
}

try {
    $db = $Store
    if (-not $db) {
        $db = Join-Path $tmp 'demo.db'
        $pwsh = (Get-Process -Id $PID).Path
        $out = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $db -Scale 0.5 -DriverPath $DriverPath 2>&1 | Out-String
        Check 'N0 the demo store builds (every pack and the notifier views installed)' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $db)) $out
    }
    $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    try {
        $big = @{}
        foreach ($n in @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite\_%' ESCAPE '\' AND name NOT LIKE 'Setup\_%' ESCAPE '\'" | ForEach-Object name)) { if ([long]@(Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS N FROM [$n]")[0].N -ge $BigRows) { $big[$n] = 1 } }
        $views = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'view' AND name LIKE 'Notify\_%' ESCAPE '\' ORDER BY name" | ForEach-Object name)
        Check 'N1 the store has the Notify views of notify\views.sql' ($views.Count -ge 15 -and ($views -contains 'Notify_GroupAction') -and ($views -contains 'Notify_OwnedFinding') -and ($views -contains 'Notify_SiteFinding')) ($views -join ',')
        $fileViews = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'notify\views.sql')), '(?m)^CREATE VIEW (Notify_\w+) AS') | ForEach-Object { $_.Groups[1].Value })
        Check 'N2 every view of notify\views.sql is checked (none missing in the store)' (@($fileViews | Where-Object { $_ -notin $views }).Count -eq 0) (($fileViews | Where-Object { $_ -notin $views }) -join ',')
        foreach ($v in $views) {
            $hits = Get-NotifyPlanHits $s $v $big
            Check "N3 $v : no join step reads a landing table's whole load or scans a table for every row" ($hits.Count -eq 0) ($hits -join ' | ')
        }
    } finally { Close-MggStore -Store $s }

    # negative control: the old state (Group_Person a plain view over the directory users) must be caught on Notify_GroupAction
    $bad = Join-Path $tmp 'bad.db'
    Copy-Item -LiteralPath $db -Destination $bad
    $w = Open-MggStore -Path $bad -DriverPath $DriverPath
    try {
        $isTable = @(Invoke-MggQuery -Store $w -Sql "SELECT 1 AS x FROM sqlite_master WHERE type = 'table' AND name = 'Group_Person'").Count -gt 0
        if ($isTable) {
            $def = @(Invoke-MggQuery -Store $w -Sql "SELECT sql FROM sqlite_master WHERE type = 'view' AND name = 'Group_Person__src'")[0].sql
            $null = Invoke-MggNonQuery -Store $w -Sql 'DROP TABLE Group_Person'
            $null = Invoke-MggNonQuery -Store $w -Sql ($def -replace '(?i)^CREATE VIEW\s+"?Group_Person__src"?', 'CREATE VIEW Group_Person')
        }
        Check 'N4 negative control: the copy has Group_Person as a plain view' (@(Invoke-MggQuery -Store $w -Sql "SELECT 1 AS x FROM sqlite_master WHERE type = 'view' AND name = 'Group_Person'").Count -gt 0)
        $hits = Get-NotifyPlanHits $w 'Notify_GroupAction' $big
        Check 'N5 negative control: the rule fires on Notify_GroupAction when Group_Person is not kept with its index' ($hits.Count -gt 0 -and ($hits -join ' ') -match 'Entra_User') ($hits -join ' | ')
    } finally { Close-MggStore -Store $w }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-NotifyPlans: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
