<#
.SYNOPSIS  A reader that opens the store the way grafana\README.md says (read-only, or query-only) finds it in a state it can open: no "database is locked (261)", and no write through that connection.
READS:  tools\New-MggDemoStore.ps1 (a small demo store), src\lib\Mgg.Store.psm1, the SQLite driver in lib\sqlite.
WRITES: a temporary store and probe scripts under $env:TEMP, removed at the end. No tenant, no network, no Grafana.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks.
What this CANNOT show: that the Go SQLite driver inside the Grafana plugin behaves like this one. It uses the same SQLite file format and locking rules, but the tester must confirm it in a real Grafana.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-readers-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'store.db'
$probe = Join-Path $tmp 'probe.ps1'
[IO.File]::WriteAllText($probe, @'
param([string]$Root, [string]$Db, [string]$Mode, [string]$Driver)
# $Mode: ro = Mode=ReadOnly (what mode=ro in the guide means), qo = a normal open with PRAGMA query_only=1 and busy_timeout (what _pragma=query_only(1) means)
Import-Module (Join-Path $Root 'src\lib\Mgg.Store.psm1') -DisableNameChecking
$loader = Open-MggStore -Path $Db -DriverPath $Driver -ReadOnly; Close-MggStore -Store $loader     # loads the driver the way the engine does
$b = [Microsoft.Data.Sqlite.SqliteConnectionStringBuilder]::new(); $b.DataSource = $Db; $b.Pooling = $false
if ($Mode -eq 'ro') { $b.Mode = [Microsoft.Data.Sqlite.SqliteOpenMode]::ReadOnly }
$c = [Microsoft.Data.Sqlite.SqliteConnection]::new($b.ToString())
try {
    $c.Open()
    $q = $c.CreateCommand()
    foreach ($sql in 'PRAGMA busy_timeout=10000', 'PRAGMA temp_store=2') { $q.CommandText = $sql; [void]$q.ExecuteNonQuery() }
    if ($Mode -eq 'qo') { $q.CommandText = 'PRAGMA query_only=1'; [void]$q.ExecuteNonQuery() }
    $n = 0
    foreach ($v in 'Mgg_Action', 'Mgg_Ownership', 'Site_Inventory', 'Mgg_PackFreshness') { try { $q.CommandText = "SELECT COUNT(*) FROM $v"; $n += [int]$q.ExecuteScalar() } catch { if ($_.Exception.Message -match 'locked|busy') { throw } } }
    $w = 'refused'; try { $q.CommandText = 'CREATE TABLE ReaderWrote (a)'; [void]$q.ExecuteNonQuery(); $w = 'WRITE POSSIBLE' } catch { }
    try { $q.CommandText = 'DELETE FROM Meta'; [void]$q.ExecuteNonQuery(); $w = 'WRITE POSSIBLE' } catch { }
    "ok rows=$n write=$w"
} catch { 'ERR ' + ($_.Exception.Message -replace '\s+', ' ') } finally { $c.Dispose() }
'@)
function Journal([string]$Path) { $f = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite); try { $b = [byte[]]::new(20); [void]$f.Read($b, 0, 20) } finally { $f.Dispose() }; "$($b[18]),$($b[19])" }       # bytes 18 and 19 of the header: 1,1 = rollback journal, 2,2 = WAL
function Run-Readers([string]$Label, [int]$Each = 6) {
    $procs = foreach ($m in 'ro', 'qo') { foreach ($i in 1..$Each) {
        $o = Join-Path $tmp "out-$Label-$m-$i.txt"
        [pscustomobject]@{ Mode = $m; Out = $o; P = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $o -RedirectStandardError (Join-Path $tmp "err-$Label-$m-$i.txt") -ArgumentList @('-NoProfile', '-File', "`"$probe`"", '-Root', "`"$root`"", '-Db', "`"$db`"", '-Mode', $m, '-Driver', "`"$DriverPath`"") }
    } }
    foreach ($x in $procs) { [void]$x.P.WaitForExit(120000) }
    @($procs | ForEach-Object { [pscustomobject]@{ Mode = $_.Mode; Text = (Get-Content -LiteralPath $_.Out -Raw -ErrorAction SilentlyContinue) } })
}
function Summarise($r, [string]$Mode) { $x = @($r | Where-Object Mode -eq $Mode); [pscustomobject]@{ N = $x.Count; Ok = @($x | Where-Object { $_.Text -match '^ok rows=\d+ write=refused' }).Count; Bad = @($x | Where-Object { $_.Text -notmatch '^ok rows=\d+ write=refused' } | ForEach-Object { ([string]$_.Text).Trim() } | Select-Object -Unique) -join ' | ' } }
try {
    Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    $o = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $db -Scale 0.5 2>&1 | Out-String
    Check 'R0 a demo store is built' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $db)) $o
    Check 'R1 right after the demo build the store is one self-contained file: rollback journal mode, no -wal and no -shm' ((Journal $db) -eq '1,1' -and -not (Test-Path "$db-wal") -and -not (Test-Path "$db-shm")) ("$(Journal $db) wal=$(Test-Path "$db-wal") shm=$(Test-Path "$db-shm")")
    # copy for the "no other process holds it" case: nothing but the file
    $r = Run-Readers 'build'
    $ro = Summarise $r 'ro'; $qo = Summarise $r 'qo'
    Check "R2 six processes at once, no other process holds the store, right after the demo build: mode=ro opens, reads and cannot write ($($ro.Ok)/$($ro.N))" ($ro.Ok -eq $ro.N -and $ro.N -eq 6) $ro.Bad
    Check "R2 ... and the same with query_only (a normal open that can change nothing) ($($qo.Ok)/$($qo.N))" ($qo.Ok -eq $qo.N -and $qo.N -eq 6) $qo.Bad
    Check 'R2 no reader created a table or deleted a row: the Meta table is still there and ReaderWrote is not' ($(
        $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS n FROM sqlite_master WHERE name = 'ReaderWrote'")[0].n -eq 0 -and @(Invoke-MggQuery -Store $s -Sql 'SELECT COUNT(*) AS n FROM Meta')[0].n -gt 0 } finally { Close-MggStore -Store $s }))

    # a runner pass: a writable open, a write, a close (what every pass does), then the readers again
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    $during = Journal $db
    Set-MggMeta -Store $s -Key 'ReaderTest' -Value 'one'
    $r = Run-Readers 'during' 3
    Check 'R3 while a writer holds the store open (WAL, side files present) the readers still open it and cannot write' ((Summarise $r 'ro').Ok -eq 3 -and (Summarise $r 'qo').Ok -eq 3) ((Summarise $r 'ro').Bad + ' ' + (Summarise $r 'qo').Bad)
    $null = Set-MggStoreAtRest -Store $s
    Close-MggStore -Store $s
    Check 'R4 after the last writer closed (a pass is over) the store is left as one file again: rollback journal, no side files' ((Journal $db) -eq '1,1' -and -not (Test-Path "$db-wal") -and -not (Test-Path "$db-shm") -and $during -eq '2,2') "during=$during after=$(Journal $db)"
    $r = Run-Readers 'pass'
    Check 'R5 after the pass: six readers of each kind, no "locked", no write' ((Summarise $r 'ro').Ok -eq 6 -and (Summarise $r 'qo').Ok -eq 6) ((Summarise $r 'ro').Bad + ' ' + (Summarise $r 'qo').Bad)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly; try { Check 'R5 the pass'' own write is there' (@(Invoke-MggQuery -Store $s -Sql "SELECT Value FROM Meta WHERE Key = 'ReaderTest'")[0].Value -eq 'one') } finally { Close-MggStore -Store $s }

    # a writer that was killed: the WAL is left behind with content and no one to recover it
    $killer = Join-Path $tmp 'killer.ps1'
    [IO.File]::WriteAllText($killer, "Import-Module '$(Join-Path $root 'src\lib\Mgg.Store.psm1')' -DisableNameChecking`n`$s = Open-MggStore -Path '$db' -DriverPath '$DriverPath'`nSet-MggMeta -Store `$s -Key 'Killed' -Value 'x'`n'READY'`nStart-Sleep -Seconds 120")
    $ko = Join-Path $tmp 'killer.out'; $kp = Start-Process -FilePath $pwsh -PassThru -WindowStyle Hidden -RedirectStandardOutput $ko -ArgumentList @('-NoProfile', '-File', "`"$killer`"")
    $t = [datetime]::UtcNow.AddSeconds(60); while ([datetime]::UtcNow -lt $t -and -not ((Get-Content $ko -Raw -ErrorAction SilentlyContinue) -match 'READY')) { Start-Sleep -Milliseconds 300 }
    Stop-Process -Id $kp.Id -Force; Start-Sleep -Milliseconds 500
    $leftWal = Test-Path "$db-wal"
    $r = Run-Readers 'killed' 3
    $roK = Summarise $r 'ro'; $qoK = Summarise $r 'qo'
    Write-Host "INFO  after a killed writer (wal left behind: $leftWal): mode=ro $($roK.Ok)/$($roK.N) $($roK.Bad); query_only $($qoK.Ok)/$($qoK.N) $($qoK.Bad)"
    Check 'R6 after a writer was killed (a WAL left behind), query_only readers recover it and read: no "locked", no write' ($qoK.Ok -eq $qoK.N -and $qoK.N -eq 3) $qoK.Bad
    Check 'R7 the guide recommends query_only (not mode=ro, not immutable=1) for the data source, and says what the account needs on the folder' ($(
        $g = [IO.File]::ReadAllText((Join-Path $root 'grafana\README.md')); $y = [IO.File]::ReadAllText((Join-Path $root 'grafana\provisioning\datasources\mgg.yaml'))
        $g -match '_pragma=query_only\(1\)' -and $y -match '_pragma=query_only\(1\)' -and $y -notmatch 'pathOptions:\s*"[^"]*mode=ro' -and $y -notmatch 'pathOptions:\s*"[^"]*immutable' -and $g -match '(?i)immutable=1' -and $g -match '(?i)copy' -and $g -match '(?i)write access|modify'))
}
finally { Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Id -eq $kp.Id } | Stop-Process -Force -ErrorAction SilentlyContinue; . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp }
Write-Host ''
Write-Host "Test-StoreReaders: $script:pass passed, $script:fail failed"
exit $script:fail
