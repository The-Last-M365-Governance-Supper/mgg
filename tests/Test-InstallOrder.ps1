<#
.SYNOPSIS  The installer builds the kept tables BEFORE the contract views and the readability check (src\Install-MggReport.ps1), and a kept view that cannot be read or built stays a warning plus exit 1, never a hard stop, never a half-built table.
READS:  src\Install-MggReport.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs, logs and report files under $env:TEMP, removed at the end. Data is invented (contoso). Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks.
Why the order: while a kept name is still a placeholder view over <Name>__src, every view that reads it makes SQLite plan the whole nested definition again (measured elsewhere: 256 s against 5 s once the tables exist).
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-order-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$reports = Join-Path $tmp 'reports'; $dir = Join-Path $reports 'ordr'; $null = New-Item -ItemType Directory -Force -Path $dir
$installer = Join-Path $root 'src\Install-MggReport.ps1'
Copy-Item -Path (Join-Path $root 'reports\home') -Destination $reports -Recurse      # the installer puts the home report in after a pack (the basis tables every tile asks); without it in this folder it says WARN
function Write-Text([string]$Path, [string]$Text) { [IO.File]::WriteAllText($Path, $Text, [Text.UTF8Encoding]::new($false)) }
function New-Cfg([string]$Name) { $db = Join-Path $tmp "$Name.db"; $cfg = Join-Path $tmp "$Name.json"; @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp "logs-$Name"); reports = $reports } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8; @{ Db = $db; Cfg = $cfg } }
function Run($c, [string[]]$More) { $o = & pwsh -NoProfile -File $installer -ConfigPath $c.Cfg @More 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o; Lines = @($o -split "`r?`n") } }
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function Schema([string]$Db) { (Q $Db "SELECT type, name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' AND name NOT LIKE '%\_\_new' ESCAPE '\' AND type IN ('table','view') AND name LIKE 'Ordr%' OR name IN ('Mgg_Action','Mgg_Ownership') ORDER BY type, name" | ForEach-Object { "$($_.type):$($_.name)" }) -join ',' }
function Counts([string]$Db, [string[]]$Names) { ($Names | ForEach-Object { "$_=" + (@(Q $Db "SELECT COUNT(*) AS n FROM [$_]")[0].n) }) -join ',' }
# the order of two kinds of log line
function Test-KeptBeforeViews([string[]]$Lines) {
    $k = @(0..($Lines.Count - 1) | Where-Object { $Lines[$_] -match 'INFO kept report=ordr table=\S+ rows=\d+ .*result=built' })
    $v = @(0..($Lines.Count - 1) | Where-Object { $Lines[$_] -match 'report=ordr file=.* views=\d+ notReadable=' })
    $k.Count -gt 0 -and $v.Count -eq 1 -and $k[-1] -lt $v[0]
}

# a pack: Ordr_Base is kept and has dependants (a kept view that reads it, a plain view that reads both, and a contract view Ordr_Action)
Write-Text (Join-Path $dir 'landing-tables.txt') "Ordr_Row: Id, Grp, Name`n"
Write-Text (Join-Path $dir 'kept.txt') "OrdrBase: (Grp)`nOrdrTop`n"
$views = @"
DROP VIEW IF EXISTS OrdrBase;
CREATE VIEW OrdrBase AS SELECT Grp, COUNT(*) AS N FROM Ordr_Row_Current GROUP BY Grp;
DROP VIEW IF EXISTS OrdrTop;
CREATE VIEW OrdrTop AS SELECT Grp, N FROM OrdrBase WHERE N >= 1;
DROP VIEW IF EXISTS OrdrBoth;
CREATE VIEW OrdrBoth AS SELECT b.Grp, b.N, t.N AS TopN FROM OrdrBase b JOIN OrdrTop t ON t.Grp = b.Grp;
DROP VIEW IF EXISTS Ordr_Action;
CREATE VIEW Ordr_Action AS SELECT 'ordr' AS Pack, 'R1' AS Rule, 'Group' AS ObjectType, Grp AS ObjectKey, Grp AS ObjectName, 'detail' AS Detail, 'do it' AS WhatToDo, N AS Priority FROM OrdrBoth;
"@
Write-Text (Join-Path $dir 'views.sql') $views
function Land($c) {
    $s = Open-MggStore -Path $c.Db -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s -Name 'ordr-feed' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables 'Ordr_Row'
        $id = Start-MggLoad -Store $s -Feed 'ordr-feed'
        $rows = @(foreach ($i in 1..12) { [ordered]@{ Id = "$i"; Grp = "g$($i % 4)"; Name = "n$i" } })
        $null = Write-MggRows -Store $s -Table 'Ordr_Row' -Rows ([System.Collections.IDictionary[]]$rows) -LoadId $id
        Complete-MggLoad -Store $s -LoadId $id -Status Complete
        $null = Update-MggCurrentView -Store $s -Feed 'ordr-feed'
    } finally { Close-MggStore -Store $s }
}
try {
    # ---- 1 a good install: kept tables first, the same views, tables and counts as the contract says
    $a = New-Cfg 'good'
    $null = Run $a @('-Report', 'ordr')          # creates the landing table, no data yet
    Land $a
    $r = Run $a @('-Report', 'ordr')             # reinstall with data
    $types = @(Q $a.Db "SELECT name, type FROM sqlite_master WHERE name LIKE 'Ordr%' ORDER BY name" | ForEach-Object { "$($_.type):$($_.name)" }) -join ','
    Check 'O1 a pack with a kept view that has dependants installs with exit 0' ($r.Code -eq 0) $r.Output
    Check 'O1 the kept tables are tables, their definitions are the __src views, the plain views are views, the contract view lists the pack' ($types -match 'table:OrdrBase' -and $types -match 'view:OrdrBase__src' -and $types -match 'table:OrdrTop' -and $types -match 'view:OrdrBoth' -and (@(Q $a.Db "SELECT COUNT(*) AS n FROM Mgg_Action")[0].n) -eq 4) $types
    Check 'O1 row counts: OrdrBase 4, OrdrTop 4, OrdrBoth 4, Ordr_Action 4' ((Counts $a.Db 'OrdrBase', 'OrdrTop', 'OrdrBoth', 'Ordr_Action') -eq 'OrdrBase=4,OrdrTop=4,OrdrBoth=4,Ordr_Action=4') (Counts $a.Db 'OrdrBase', 'OrdrTop', 'OrdrBoth', 'Ordr_Action')
    Check 'O1 no warning, no error line' ($r.Output -notmatch 'WARN|ERROR' -and $r.Output -match 'notReadable=0')
    Check 'O2 the order: every kept table is built before the line that reports the views (contract views and readability check come after the kept build)' (Test-KeptBeforeViews $r.Lines) ($r.Lines -join "`n")
    Check 'O2 NC the same test refuses the old order (the views line first, the kept lines after it)' (-not (Test-KeptBeforeViews @('report=ordr file=x views=4 notReadable=0 seconds=1', 'INFO kept report=ordr table=OrdrBase rows=4 seconds=0.1 result=built')))
    # the placeholder case: the pack is installed WITHOUT kept.txt (plain views), data lands, then it is installed WITH kept.txt (the names become kept: placeholders over __src until the build). Same end state as above.
    $b = New-Cfg 'fresh'
    $keptTxt = [IO.File]::ReadAllText((Join-Path $dir 'kept.txt')); Remove-Item -LiteralPath (Join-Path $dir 'kept.txt')
    $null = Run $b @('-Report', 'ordr'); Land $b
    Write-Text (Join-Path $dir 'kept.txt') $keptTxt
    $r1 = Run $b @('-Report', 'ordr')
    Check 'O3 plain views become kept ones on a store with data: exit 0, kept lines before the views line' ($r1.Code -eq 0 -and (Test-KeptBeforeViews $r1.Lines)) $r1.Output
    Check 'O3 the same schema (tables and views) and the same row counts as the store installed in the other way' ((Schema $a.Db) -eq (Schema $b.Db) -and (Schema $a.Db) -match 'table:OrdrBase' -and (Counts $a.Db 'OrdrBase', 'OrdrTop', 'OrdrBoth', 'Ordr_Action', 'Mgg_Action') -eq (Counts $b.Db 'OrdrBase', 'OrdrTop', 'OrdrBoth', 'Ordr_Action', 'Mgg_Action')) ((Schema $a.Db) + ' / ' + (Schema $b.Db))
    Check 'O3 NC a store whose kept table was dropped differs in schema (the comparison can say "different")' ($(Remove-Item variable:x -ErrorAction SilentlyContinue; (Schema $a.Db) -ne ((Schema $a.Db) -replace 'table:OrdrBase,?', '')))

    # ---- 2 an unreadable kept definition: a warning and exit 1, the install goes on, the contract views and the readability check still run, nothing half built
    Write-Text (Join-Path $dir 'views.sql') ($views + "DROP VIEW IF EXISTS OrdrBad;`nCREATE VIEW OrdrBad AS SELECT x FROM No_Such_Table_Anywhere;`n")
    Write-Text (Join-Path $dir 'kept.txt') "OrdrBase: (Grp)`nOrdrTop`nOrdrBad`n"
    $c = New-Cfg 'bad'
    $null = Run $c @('-Report', 'ordr'); Land $c
    $r2 = Run $c @('-Report', 'ordr')
    Check 'O4 an unreadable kept definition: exit 1 (as before), the reason names the table' ($r2.Code -eq 1 -and $r2.Output -match 'kept tables not built: .*OrdrBad=failed') $r2.Output
    Check 'O4 it is logged as an ERROR on that table, the install did not stop: the contract views and the readability check ran after it' ($r2.Output -match 'ERROR kept report=ordr table=OrdrBad result=failed' -and $r2.Output -match 'INFO contract view=Mgg_Action' -and $r2.Output -match 'report=ordr file=.* views=\d+ notReadable=\d+') $r2.Output
    Check 'O4 the readability check still says "not readable yet" for the view that cannot be read (a warning, as before)' ($r2.Output -match 'WARN report report=ordr view=OrdrBad result=.?not readable yet.?') $r2.Output
    Check 'O4 the good kept tables before it were built; the failure is recorded on the table row (error, still never built), no half-built work table is left' ((Counts $c.Db 'OrdrBase', 'OrdrTop') -eq 'OrdrBase=4,OrdrTop=4' -and (@(Q $c.Db "SELECT type FROM sqlite_master WHERE name = 'OrdrBad'")[0].type) -eq 'view' -and @(Q $c.Db "SELECT name FROM sqlite_master WHERE name LIKE '%__new' OR name LIKE '%__old'").Count -eq 0 -and [string](@(Q $c.Db "SELECT Error FROM Mgg_KeptResult WHERE Name = 'OrdrBad'")[0].Error) -match 'No_Such_Table')
    Check 'O4 NC a good pack has no ERROR line (the check above is not satisfied by noise)' ($r.Output -notmatch 'ERROR')
    # a later kept table of the same pack after a failed one is skipped, not built from a failed one (all-or-nothing per table, the rule of Update-MggKeptResults)
    Write-Text (Join-Path $dir 'kept.txt') "OrdrBad`nOrdrBase: (Grp)`n"
    $r3 = Run $c @('-Report', 'ordr')
    Check 'O5 a table after a failed one in the same pack is reported skipped, never built from it, and the exit is 1' ($r3.Code -eq 1 -and $r3.Output -match 'OrdrBase=skipped') $r3.Output
    Check 'O5 NC a pack whose kept tables all build says no kept failure' ($r.Output -notmatch 'kept tables not built')
}
catch { Check 'test run aborted' $false "$($_.Exception.Message) @ $($_.ScriptStackTrace -replace '\s+', ' ')" }
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host "`nTest-InstallOrder: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
