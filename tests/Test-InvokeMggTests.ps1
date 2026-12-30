<#
.SYNOPSIS  Tests of tools\Invoke-MggTests.ps1 against a fake tests folder (one passing, one failing, one skipping suite).
READS:  tools\Invoke-MggTests.ps1.
WRITES: a temporary folder under $env:TEMP, removed at the end. Needs no SQLite driver (a fake driver file stands in). Exit code = number of failed checks.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$runner = Join-Path $root 'tools\Invoke-MggTests.ps1'
$script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-runner-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    $t = Join-Path $tmp 'tests'; $drv = Join-Path $tmp 'sqlite'
    $null = New-Item -ItemType Directory -Force -Path $t, $drv
    Set-Content -LiteralPath (Join-Path $drv 'Microsoft.Data.Sqlite.dll') -Value 'fake'
    Set-Content -LiteralPath (Join-Path $t 'Test-Good.ps1') -Value "Write-Host 'PASS  one'; exit 0"
    Set-Content -LiteralPath (Join-Path $t 'Test-Bad.ps1') -Value "Write-Host 'FAIL  one  detail'; exit 3"
    Set-Content -LiteralPath (Join-Path $t 'Test-Skip.ps1') -Value "Write-Host 'SKIPPED: fake reason for the skip'; exit 0"

    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath $drv 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R1 a failing suite makes the run exit 1' ($c -eq 1) "exit $c"
    Check 'R2 the summary counts 3 run, 1 passed, 1 failed, 1 skipped' ($o -match '(?m)^Suites run\s+3' -and $o -match '(?m)^Passed\s+1' -and $o -match '(?m)^Failed\s+1' -and $o -match '(?m)^SKIPPED\s+1') $o
    Check 'R3 the skip reason line is printed' ($o -match 'Test-Skip\.ps1: SKIPPED: fake reason for the skip') $o
    Check 'R4 the failing suite and its FAIL line are shown' ($o -match 'FAILED\s+Test-Bad\.ps1' -and $o -match 'FAIL  one  detail')
    Check 'R5 the total time is printed' ($o -match '(?m)^Total time')

    Remove-Item -LiteralPath (Join-Path $t 'Test-Bad.ps1')
    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath $drv 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R6 a skipped suite alone makes the run exit 1' ($c -eq 1) "exit $c"
    Check 'R6b an ordinary skip prints no sqlite3 hint' ($o -notmatch 'MGG_SQLITE_CLI')
    Set-Content -LiteralPath (Join-Path $t 'Test-Skip.ps1') -Value "Write-Host 'SKIPPED: the environment variable MGG_SQLITE_CLI is not set'; exit 0"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath $drv 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R6c a skip for MGG_SQLITE_CLI: still NOT CLEAN, exit 1, and the last lines name the variable, the sqlite3 tool, and say nothing failed' ($c -eq 1 -and $o -match 'NOT CLEAN' -and $o -match 'set the environment variable MGG_SQLITE_CLI to the path of the sqlite3 command-line tool' -and $o -match 'no suite failed') $o
    Set-Content -LiteralPath (Join-Path $t 'Test-Skip.ps1') -Value "Write-Host 'SKIPPED: fake reason for the skip'; exit 0"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath $drv -AllowSkip 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R7 -AllowSkip: a skipped suite alone exits 0, and is still reported' ($c -eq 0 -and $o -match 'SKIPPED\s+1') "exit $c"

    Remove-Item -LiteralPath (Join-Path $t 'Test-Skip.ps1')
    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath $drv 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R8 only passing suites: exit 0' ($c -eq 0 -and $o -match 'Result: OK') "exit $c"

    $o = & pwsh -NoProfile -File $runner -TestsPath $t -DriverPath (Join-Path $tmp 'nowhere') 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R9 a missing driver: exit 2, says to run tools\Restore-Dependencies.ps1 first, runs nothing' ($c -eq 2 -and $o -match 'run tools\\Restore-Dependencies\.ps1 first' -and $o -notmatch 'Test-Good') "exit $c $o"

    # R12-R17 time limit, memory ceiling, no orphans (fake suites in their own folder)
    $t2 = Join-Path $tmp 'tests2'; $null = New-Item -ItemType Directory -Force -Path $t2
    $pidFile = Join-Path $tmp 'child.pid'; $pf = $pidFile -replace "'", "''"
    Set-Content -LiteralPath (Join-Path $t2 'Test-Fast.ps1') -Value "Write-Host 'PASS  fast'; exit 0"
    Set-Content -LiteralPath (Join-Path $t2 'Test-Forever.ps1') -Value @"
Write-Host 'before the hang'
`$c = Start-Process pwsh -ArgumentList '-NoProfile','-Command','Start-Sleep 600' -PassThru
Set-Content -LiteralPath '$pf' -Value `$c.Id
Start-Sleep 600
"@
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $o = & pwsh -NoProfile -File $runner -TestsPath $t2 -DriverPath $drv -TimeoutMinutes 0.1 2>&1 | Out-String; $c = $LASTEXITCODE; $sw.Stop()
    $kid = if (Test-Path -LiteralPath $pidFile) { [int](Get-Content -LiteralPath $pidFile -Raw) } else { 0 }
    Check 'R12 a suite that sleeps forever is reported FAILED "timed out after 0.1 minutes", with its output so far, and the fast suite passes' ($o -match 'FAILED\s+Test-Forever\.ps1.*timed out after 0\.1 minutes' -and $o -match 'before the hang' -and $o -match 'passed\s+Test-Fast\.ps1') $o
    Check 'R13 the summary counts 2 run, 1 passed, 1 failed, and the exit code is 1' ($c -eq 1 -and $o -match '(?m)^Suites run\s+2' -and $o -match '(?m)^Passed\s+1' -and $o -match '(?m)^Failed\s+1') "exit $c $o"
    Check 'R14 the run ended within the limit plus a margin (6 s limit, under 40 s)' ($sw.Elapsed.TotalSeconds -lt 40) "$($sw.Elapsed.TotalSeconds) s"
    Check 'R15 the grandchild process of the stopped suite is gone' ($kid -gt 0 -and -not (Get-Process -Id $kid -ErrorAction SilentlyContinue)) "pid $kid"
    if ($kid -gt 0) { Stop-Process -Id $kid -Force -ErrorAction SilentlyContinue }

    $t3 = Join-Path $tmp 'tests3'; $null = New-Item -ItemType Directory -Force -Path $t3; Copy-Item -LiteralPath (Join-Path $t2 'Test-Fast.ps1') -Destination $t3
    Set-Content -LiteralPath (Join-Path $t3 'Test-Hog.ps1') -Value "`$l = [Collections.Generic.List[object]]::new(); Write-Host 'hogging'; while (`$true) { `$b = [byte[]]::new(100MB); for (`$i = 0; `$i -lt `$b.Length; `$i += 4096) { `$b[`$i] = 1 }; `$l.Add(`$b); Start-Sleep -Milliseconds 100 }"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t3 -DriverPath $drv -MaxMemoryGB 0.6 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R16 a suite that allocates memory in a loop is stopped by the ceiling: "stopped: memory above 0.6 GB", exit 1' ($c -eq 1 -and $o -match 'FAILED\s+Test-Hog\.ps1.*stopped: memory above 0\.6 GB' -and $o -match 'passed\s+Test-Fast\.ps1') "exit $c $o"

    # negative control: the limit disabled (0) on a suite that ends by itself after 4 s: the same suite is passed, not timed out
    Set-Content -LiteralPath (Join-Path $t2 'Test-Slow.ps1') -Value "Write-Host 'PASS  slow'; Start-Sleep 4; exit 0"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t2 -DriverPath $drv -TimeoutMinutes 0 -Filter 'Test-Slow.ps1' 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R17 NC with the limit off (0) a 4 s suite passes and exit is 0' ($c -eq 0 -and $o -match 'passed\s+Test-Slow\.ps1' -and $o -notmatch 'timed out') "exit $c $o"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t2 -DriverPath $drv -TimeoutMinutes 0.02 -Filter 'Test-Slow.ps1' 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R17 NC the same suite with a 1.2 s limit is timed out (the check can see the difference)' ($c -eq 1 -and $o -match 'timed out after 0\.02 minutes') "exit $c $o"
    Set-Content -LiteralPath (Join-Path $t2 'Test-Slow.ps1') -Value "# mgg-test-timeout-minutes: 5`nWrite-Host 'PASS  slow'; Start-Sleep 4; exit 0"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t2 -DriverPath $drv -TimeoutMinutes 0.02 -Filter 'Test-Slow.ps1' 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R18 the header "# mgg-test-timeout-minutes: 5" in a suite overrides the parameter' ($c -eq 0 -and $o -match 'passed\s+Test-Slow\.ps1') "exit $c $o"
    # R19-R21 the run's temporary root: every suite gets its own TEMP inside it; the root is gone after the run, also when a suite was killed by the time limit while it held a file open there
    $t4 = Join-Path $tmp 'tests4'; $null = New-Item -ItemType Directory -Force -Path $t4; $troot = Join-Path $tmp 'troot'
    Set-Content -LiteralPath (Join-Path $t4 'Test-Fast.ps1') -Value "Set-Content -LiteralPath (Join-Path `$env:TEMP 'leftover.txt') -Value ('x' * 100000); Write-Host ('TEMP=' + `$env:TEMP + ' TMP=' + `$env:TMP); exit 0"
    Set-Content -LiteralPath (Join-Path $t4 'Test-Holder.ps1') -Value "`$fs = [IO.File]::Open((Join-Path `$env:TEMP 'held.bin'), 'Create', 'ReadWrite', 'None'); `$fs.Write([byte[]]::new(50000), 0, 50000); `$fs.Flush(); `$null = New-Item -ItemType Directory -Path (Join-Path `$env:TEMP 'sub'); Write-Host ('TEMP=' + `$env:TEMP + ' TMP=' + `$env:TMP); Start-Sleep 600"
    $o = & pwsh -NoProfile -File $runner -TestsPath $t4 -DriverPath $drv -TimeoutMinutes 0.1 -TempRoot $troot 2>&1 | Out-String; $c = $LASTEXITCODE
    Check 'R19 a suite killed by the time limit while it holds a file open in its TEMP: the run''s temporary root is gone' ($o -match 'FAILED\s+Test-Holder\.ps1.*timed out' -and $o -match 'Temporary folder of this run removed' -and @(Get-ChildItem -LiteralPath $troot -Force).Count -eq 0) "exit $c $o"
    Check 'R20 the suite saw TEMP and TMP as a subfolder of the root given with -TempRoot' ($o -match [regex]::Escape("TEMP=$troot") + '\\mgg-tests-\w+\\Test-Holder TMP=' + [regex]::Escape($troot) + '\\mgg-tests-\w+\\Test-Holder') "$o"
    $env:MGG_TEST_TEMP = Join-Path $tmp 'troot2'
    try { $o = & pwsh -NoProfile -File $runner -TestsPath $t4 -DriverPath $drv -Filter 'Test-Fast.ps1' 2>&1 | Out-String } finally { Remove-Item Env:\MGG_TEST_TEMP }
    Check 'R21 the environment variable MGG_TEST_TEMP places the root, and it is removed with its size printed' ($o -match [regex]::Escape((Join-Path $tmp 'troot2')) -and $o -match '\(\d+\.\d MB\)' -and @(Get-ChildItem -LiteralPath (Join-Path $tmp 'troot2') -Force).Count -eq 0) $o
    # negative control: -KeepTemp leaves the root (the check above can see a leftover)
    $o = & pwsh -NoProfile -File $runner -TestsPath $t4 -DriverPath $drv -Filter 'Test-Fast.ps1' -TempRoot $troot -KeepTemp 2>&1 | Out-String
    Check 'R19 NC with -KeepTemp the root stays, with the leftover file in it' (@(Get-ChildItem -LiteralPath $troot -Directory -Filter 'mgg-tests-*').Count -eq 1 -and $o -match 'kept:') $o
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
# the README's numbers about the suites stay true (or are absent)
$readme = [IO.File]::ReadAllText((Join-Path $root 'README.md'))
$nSuites = @(Get-ChildItem -LiteralPath (Join-Path $root 'tests') -Filter 'Test-*.ps1' -File).Count
function Get-ReadmeSuiteClaims([string]$T) { @([regex]::Matches($T, '(?i)\b(\d+) suites?\b') | ForEach-Object { [int]$_.Groups[1].Value }) }
Check "R10 the README states no number of suites that differs from the $nSuites tests\Test-*.ps1 files" (@(Get-ReadmeSuiteClaims $readme | Where-Object { $_ -ne $nSuites }).Count -eq 0)
Check 'R10 NC a stale number (69 suites run, 69 passed) is caught' (@(Get-ReadmeSuiteClaims '**69 suites run, 69 passed**' | Where-Object { $_ -ne $nSuites }).Count -eq 1)
$skipRows = @($readme -split "`r?`n" | Where-Object { $_ -match '^\|.*SKIPPED' })
$skippers = @(Get-ChildItem -LiteralPath (Join-Path $root 'tests') -Filter 'Test-ConsoleScript.ps1' -File)
Check 'R11 the README table of skipped suites names the suite that skips without a browser (ConsoleScript, Edge or Chrome)' ($skippers.Count -eq 1 -and @($skipRows | Where-Object { $_ -match 'ConsoleScript' -and $_ -match 'Edge or Chrome' }).Count -eq 1)
Write-Host "failed checks: $script:fail"
exit $script:fail
