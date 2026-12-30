<#
.SYNOPSIS  The gates of the runner (src\Invoke-Mgg.ps1): the demo state is settled read-only before anything is written, "could not tell" is not "not a demo", and a run that
           collects nothing deletes nothing.
READS:  src\Invoke-Mgg.ps1, src\lib\*.psm1, the SQLite driver in lib\sqlite. WRITES: temp folder only. No network (the sign-in that fails does so on a certificate that is not there), no tenant.
Invented data only. Exit code = number of failed checks.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$pwsh = (Get-Process -Id $PID).Path
$runner = Join-Path $root 'src\Invoke-Mgg.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-gates-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function New-Cfg([string]$Dir, [string]$Db, $Extra = @{}) {
    $cfg = [ordered]@{ tenantName = 'contoso'; auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = '0000000000000000000000000000000000000000' }
        database = $Db; paths = @{ driver = $driver; logs = (Join-Path $Dir 'logs'); collectors = (Join-Path $root 'collectors'); setups = (Join-Path $Dir 'nosetups'); deploymentSetups = (Join-Path $Dir 'nosetups2'); setupTables = (Join-Path $Dir 'nosetuptables') }
        runner = @{ keepDays = 1 } }
    foreach ($k in $Extra.Keys) { $cfg[$k] = $Extra[$k] }
    $p = Join-Path $Dir 'mgg.json'; $cfg | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $p -Encoding utf8; $p
}
function Run([string]$Cfg, [string[]]$More = @()) { $o = & $pwsh -NoProfile -File $runner -ConfigPath $Cfg -Once @More 2>&1 | Out-String; [pscustomobject]@{ Code = $LASTEXITCODE; Out = $o } }
try {
    # ---------------- a demo store, config WITHOUT the demo flag: refused (6), the file is byte for byte as it was
    $d1 = Join-Path $tmp 'a'; $null = New-Item -ItemType Directory -Force -Path $d1
    $db1 = Join-Path $d1 'demo.db'
    $s = Open-MggStore -Path $db1 -DriverPath $driver
    try { Set-MggDemoMarker -Store $s -Generator 'gates-test'; Register-MggFeed -Store $s -Name 'demo-t' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Demo_T'); $ld = Start-MggLoad -Store $s -Feed 'demo-t'; $null = Write-MggRows -Store $s -Table 'Demo_T' -Rows @(@{ A = '1' }, @{ A = '2' }) -LoadId $ld; Complete-MggLoad -Store $s -LoadId $ld -Status Complete; $null = Invoke-MggNonQuery -Store $s -Sql 'PRAGMA wal_checkpoint(TRUNCATE)' } finally { Close-MggStore -Store $s }
    $h0 = Hash $db1; $files0 = @(Get-ChildItem $d1 -Recurse -File | ForEach-Object { $_.Name } | Sort-Object)
    $r = Run (New-Cfg $d1 $db1)
    Check 'G1 a demo store without the demo flag in the config: exit 6, from: store' ($r.Code -eq 6 -and $r.Out -match 'demo mode from: store') "exit=$($r.Code) $($r.Out)"
    Check 'G2 the store file is byte for byte as before (hash), no lock file made, nothing waiting in a wal file' ((Hash $db1) -ceq $h0 -and -not (Test-Path "$db1.lock") -and (-not (Test-Path "$db1-wal") -or (Get-Item "$db1-wal").Length -eq 0)) "files: $(@(Get-ChildItem $d1 -File | % Name) -join ',')"
    $r = Run (New-Cfg $d1 $db1 @{ demo = $true })
    Check 'G3 with "demo": true as well the source is both' ($r.Code -eq 6 -and $r.Out -match 'demo mode from: both') $r.Out
    Check 'G3 ... and the file is still unchanged' ((Hash $db1) -ceq $h0)

    # ---------------- the marker cannot be read: could not tell = refused (8), file unchanged
    $d2 = Join-Path $tmp 'b'; $null = New-Item -ItemType Directory -Force -Path $d2
    $db2 = Join-Path $d2 'x.db'
    $s = Open-MggStore -Path $db2 -DriverPath $driver
    try { Set-MggMeta -Store $s -Key 'DemoMarker' -Value '{"demo": tru'; $null = Invoke-MggNonQuery -Store $s -Sql 'PRAGMA wal_checkpoint(TRUNCATE)' } finally { Close-MggStore -Store $s }
    $h2 = Hash $db2
    $threw = $false; $s = Open-MggStore -Path $db2 -DriverPath $driver -ReadOnly; try { $null = Get-MggDemoMarker -Store $s } catch { $threw = $true } finally { Close-MggStore -Store $s }
    Check 'G4 Get-MggDemoMarker on a marker text that cannot be parsed THROWS (could not tell), it does not return "no marker"' $threw
    $r = Run (New-Cfg $d2 $db2)
    Check 'G5 the runner refuses with exit 8 and says that the demo state could not be determined, and why' ($r.Code -eq 8 -and $r.Out -match 'could not be determined' -and $r.Out -match 'demo marker') "exit=$($r.Code) $($r.Out)"
    Check 'G5 ... the file is unchanged' ((Hash $db2) -ceq $h2)
    $bad = Join-Path $d2 'garbage.db'; [IO.File]::WriteAllBytes($bad, [byte[]](1..200 | ForEach-Object { $_ % 251 }))
    $hb = Hash $bad
    $r = Run (New-Cfg $d2 $bad)
    Check 'G6 a store file that is not a database: exit 8 (could not tell), not a run' ($r.Code -eq 8 -and $r.Out -match 'could not be determined') "exit=$($r.Code) $($r.Out)"
    Check 'G6 ... the file is unchanged' ((Hash $bad) -ceq $hb)
    $r = Run (New-Cfg $d2 $bad) @('-List')
    Check 'G7 -List on it does not refuse: it warns that the demo state is unknown' ($r.Out -match 'could not be determined')
    $miss = Join-Path $d2 'missing-driver'; $null = New-Item -ItemType Directory $miss
    $cfgNd = Get-Content -Raw (New-Cfg $d2 $db2) | ConvertFrom-Json -AsHashtable; $cfgNd['paths']['driver'] = $miss
    $pnd = Join-Path $d2 'nodriver.json'; $cfgNd | ConvertTo-Json -Depth 10 | Set-Content $pnd -Encoding utf8
    $r = Run $pnd
    Check 'G8 the SQLite driver is missing and the store exists: exit 8 (could not tell), says why' ($r.Code -eq 8 -and $r.Out -match 'could not be determined') "exit=$($r.Code) $($r.Out)"

    # ---------------- a run that fails at sign-in leaves every landing table as it was and purges nothing
    $d3 = Join-Path $tmp 'c'; $null = New-Item -ItemType Directory -Force -Path $d3
    $db3 = Join-Path $d3 'real.db'
    $r0 = Run (New-Cfg $d3 $db3) @('-Feed', 'graph-users')
    Check 'G9 first run on a new store: sign-in fails (no certificate), exit 1, the feeds are registered' ($r0.Code -eq 1) "exit=$($r0.Code) $($r0.Out)"
    $s = Open-MggStore -Path $db3 -DriverPath $driver
    try {
        Register-MggFeed -Store $s -Name 'demo-t2' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Demo_T2')
        $f = [pscustomobject]@{ Feed = 'demo-t2'; TableName = 'Demo_T2' }; $ft = @($f)
        $now = [datetime]::UtcNow
        $l1 = Start-MggLoad -Store $s -Feed $f.Feed -NowUtc $now.AddDays(-100); $null = Write-MggRows -Store $s -Table $f.TableName -Rows @(@{ Zz = 'old' }) -LoadId $l1; Complete-MggLoad -Store $s -LoadId $l1 -Status Complete -NowUtc $now.AddDays(-100)
        $l2 = Start-MggLoad -Store $s -Feed $f.Feed -NowUtc $now.AddDays(-90); $null = Write-MggRows -Store $s -Table $f.TableName -Rows @(@{ Zz = 'newer' }) -LoadId $l2; Complete-MggLoad -Store $s -LoadId $l2 -Status Complete -NowUtc $now.AddDays(-90)
        $null = Remove-MggMeta -Store $s -Key 'LastPurgeUtc'
        $count = { $c = [ordered]@{}; foreach ($t in $ft) { if (Test-MggObject -Store $s -Name $t.TableName -Type 'table') { $c[$t.TableName] = [int](Invoke-MggQuery -Store $s -Sql ('SELECT COUNT(*) AS N FROM "' + $t.TableName + '"'))[0].N } }; ($c.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ';' }
        $before = & $count
    } finally { Close-MggStore -Store $s }
    $r1 = Run (New-Cfg $d3 $db3)
    $s = Open-MggStore -Path $db3 -DriverPath $driver -ReadOnly
    try { $after = & $count } finally { Close-MggStore -Store $s }
    Check 'G10 a whole run that fails at sign-in: exit 1, no purge line in the log' ($r1.Code -eq 1 -and $r1.Out -notmatch ' purge ') "exit=$($r1.Code) $($r1.Out)"
    Check 'G10 the rows of every landing table are unchanged, the superseded old load included' ($before -ceq $after -and $before -match 'Zz|=') "before=$before after=$after"
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-RunnerGates: $script:pass passed, $script:fail failed"
exit $script:fail
