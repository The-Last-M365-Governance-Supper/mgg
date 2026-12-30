<#
.SYNOPSIS  The single-instance lock of the runner (<database>.lock): live, leftover after a hard stop, and clean stop.
READS: src\lib\providers\Mgg.Store.Sqlite.psm1 through Mgg.Store.psm1. WRITES: a temporary folder under $env:TEMP, removed at the end. Starts one child pwsh and kills it (the hard stop). No network.
Exit code = number of failed checks. Without the SQLite driver: one SKIPPED line, exit 0.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-lock-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$db = Join-Path $tmp 'mgg.db'; $lockFile = "$db.lock"
$child = $null
try {
    # L1 live: held, a second runner is refused with exit 3, the console's test says locked
    $l = Lock-MggStore -Path $db -DriverPath $driver
    Check 'L1 a runner takes the lock: the file exists and Test-MggStoreLocked says locked' ((Test-Path -LiteralPath $lockFile) -and (Test-MggStoreLocked -Path $db -DriverPath $driver))
    $code = $null; try { $null = Lock-MggStore -Path $db -DriverPath $driver } catch { $code = $_.Exception.Data['MggExit'] }
    Check 'L1 a second runner is refused: exit code 3, "already running"' ($code -eq 3)
    Check 'L1 a fresh lock carries no StaleNote' (-not $l.PSObject.Properties['StaleNote'])
    # L2 clean stop: the lock is let go and the file goes with it
    $l.Dispose()
    Check 'L2 a clean stop removes the lock file, and the store is not locked' (-not (Test-Path -LiteralPath $lockFile) -and -not (Test-MggStoreLocked -Path $db -DriverPath $driver))
    # L3 hard stop: a child holds the lock, is killed, leaves the 0-byte file behind
    $script = Join-Path $tmp 'hold.ps1'
    [IO.File]::WriteAllText($script, "Import-Module '$((Join-Path $root 'src\lib\Mgg.Store.psm1'))' -DisableNameChecking`n`$l = Lock-MggStore -Path '$db' -DriverPath '$driver'`nSet-Content -LiteralPath '$tmp\held.txt' -Value ok`nStart-Sleep -Seconds 120`n", [Text.UTF8Encoding]::new($false))
    $child = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile', '-File', "`"$script`"") -PassThru -WindowStyle Hidden
    $end = [datetime]::UtcNow.AddSeconds(60); while ([datetime]::UtcNow -lt $end -and -not (Test-Path -LiteralPath (Join-Path $tmp 'held.txt'))) { Start-Sleep -Milliseconds 200 }
    Check 'L3 a live runner in another process: the store is locked, a start is refused (exit 3)' ((Test-MggStoreLocked -Path $db -DriverPath $driver) -and $(try { $null = Lock-MggStore -Path $db -DriverPath $driver; $false } catch { $_.Exception.Data['MggExit'] -eq 3 }))
    Stop-Process -Id $child.Id -Force; $child.WaitForExit(); $child = $null
    Start-Sleep -Milliseconds 300
    Check 'L3 after the hard stop the operating system closed the handle: DeleteOnClose removed the file too (before this fix a 0-byte file stayed behind)' (-not (Test-Path -LiteralPath $lockFile))
    # a leftover file can still exist (power loss, a store folder copied from a machine, an older version): plant one
    [IO.File]::WriteAllBytes($lockFile, [byte[]]@())
    Check 'L3 a leftover 0-byte lock file that nothing holds: Test-MggStoreLocked says not locked' (-not (Test-MggStoreLocked -Path $db -DriverPath $driver))
    $l2 = Lock-MggStore -Path $db -DriverPath $driver
    Check 'L3 the next start is NOT blocked by a leftover file: it takes the lock, and the leftover file is explained in one line (StaleNote)' ($null -ne $l2 -and [string]$l2.StaleNote -match 'left behind' -and ([string]$l2.StaleNote -split "`n").Count -eq 1) ([string]$l2.StaleNote)
    Check 'L3 ... and while it holds the lock the store is locked again' (Test-MggStoreLocked -Path $db -DriverPath $driver)
    $l2.Dispose()
    Check 'L3 its clean stop removes the file: the next one finds nothing left' (-not (Test-Path -LiteralPath $lockFile))
}
finally { if ($child) { Stop-Process -Id $child.Id -Force -ErrorAction SilentlyContinue }; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-StoreLock: $script:pass passed, $script:fail failed"
exit $script:fail
