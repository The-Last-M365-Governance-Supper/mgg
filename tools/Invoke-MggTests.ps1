<#
.SYNOPSIS  Runs every tests\Test-*.ps1 one after the other and prints one summary: passed, failed, SKIPPED (with the reason), total time.
.DESCRIPTION
A suite PASSES when it exits 0 and prints no line that starts with SKIPPED. It FAILS on any other exit code. It is SKIPPED when it exits 0 but prints a SKIPPED line
(a suite without the SQLite driver exits 0, which on its own looks like a pass). The runner exits 1 when any suite failed or was skipped, unless -AllowSkip is given
(then only failures count). It exits 2, before running anything, when lib\sqlite is missing: run tools\Restore-Dependencies.ps1 first.
A "NOTE ... skipped" line inside a suite (one check, for a stated platform reason) is not a skipped suite.
TIME LIMIT: each suite gets -TimeoutMinutes (default 30, the longest suites take well under that; 0 = no limit). A suite can carry its own limit in a header line in its first 30 lines:
`# mgg-test-timeout-minutes: 60` (the header wins over the parameter). A suite over its limit has its whole process tree stopped, is FAILED with "timed out after N minutes", keeps the
output it printed so far, and the run goes on with the next suite.
MEMORY CEILING: -MaxMemoryGB (default 8; 0 = none) is checked every 2 seconds against the summed working set of the suite's process tree; over it the tree is stopped and the suite is FAILED with
"stopped: memory above N GB". A suite that allocates faster than 2 seconds can overshoot the ceiling before it is seen.
NO ORPHANS: the runner stops the current suite's tree in a finally block (normal end, error, Ctrl+C). On Windows the runner also puts itself into a job object with kill-on-close, so the OS kills
every child when the runner process ends in any way, even when it is killed. On Linux/macOS there is no job object: Ctrl+C and a normal end are covered by the finally block, a SIGKILL of the runner is not.
READS:  tests\Test-*.ps1 (or -TestsPath), lib\sqlite (or -DriverPath).
WRITES: one run folder (mgg-tests-<id>) under -TempRoot, else the environment variable MGG_TEST_TEMP, else the temp folder. Every suite process gets its own subfolder of it as TEMP and TMP, so what a suite
leaves behind (also when it fails, is stopped by a limit, or the runner is interrupted) goes with the run folder, which is removed at the end after the suite's process tree is gone; the size removed is printed.
-KeepTemp leaves the run folder in place for inspection.
.EXAMPLE
pwsh -NoProfile -File tools\Invoke-MggTests.ps1
pwsh -NoProfile -File tools\Invoke-MggTests.ps1 -AllowSkip          a skipped suite does not fail the run
pwsh -NoProfile -File tools\Invoke-MggTests.ps1 -Filter 'Test-Store*'
pwsh -NoProfile -File tools\Invoke-MggTests.ps1 -TimeoutMinutes 60 -MaxMemoryGB 16
#>
[CmdletBinding()]
param(
    [string]$TestsPath,
    [string]$DriverPath,
    [string]$Filter = 'Test-*.ps1',
    [switch]$AllowSkip,
    [double]$TimeoutMinutes = 30,
    [double]$MaxMemoryGB = 8,
    [string]$TempRoot,                  # where the run folder is made (default: environment variable MGG_TEST_TEMP, else the temp folder); put it on a large drive when the system drive is small
    [switch]$KeepTemp                   # leave the run folder in place (to inspect what a failing suite left)
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $TestsPath) { $TestsPath = Join-Path $root 'tests' }
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host "The SQLite driver is missing ($DriverPath): run tools\Restore-Dependencies.ps1 first." -ForegroundColor Red
    Write-Host 'No suite was run.'
    exit 2
}
$suites = @(Get-ChildItem -LiteralPath $TestsPath -Filter $Filter -File | Sort-Object Name)
if (-not $suites) { Write-Host "No suites match $Filter in $TestsPath." -ForegroundColor Red; exit 2 }

Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Text; using System.Runtime.InteropServices;
public class MggSuiteRun {
    public Process P; StringBuilder sb = new StringBuilder(); object lk = new object();
    public static MggSuiteRun Start(string file, string temp) {
        var psi = new ProcessStartInfo("pwsh"); psi.ArgumentList.Add("-NoProfile"); psi.ArgumentList.Add("-File"); psi.ArgumentList.Add(file);
        if (!string.IsNullOrEmpty(temp)) { psi.Environment["TEMP"] = temp; psi.Environment["TMP"] = temp; psi.Environment["TMPDIR"] = temp; }
        psi.RedirectStandardOutput = true; psi.RedirectStandardError = true; psi.UseShellExecute = false;
        var r = new MggSuiteRun(); r.P = new Process(); r.P.StartInfo = psi;
        DataReceivedEventHandler h = (s, e) => { if (e.Data != null) lock (r.lk) { r.sb.AppendLine(e.Data); } };
        r.P.OutputDataReceived += h; r.P.ErrorDataReceived += h;
        r.P.Start(); r.P.BeginOutputReadLine(); r.P.BeginErrorReadLine(); return r;
    }
    public string Text() { lock (lk) { return sb.ToString(); } }
    [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateJobObject(IntPtr a, string n);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr j, int c, IntPtr i, int l);
    [DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr j, IntPtr p);
    static IntPtr job;
    // Windows only: the current process joins a job whose handle closes when the process ends; closing it kills every process in the job.
    public static bool KillChildrenWithMe() {
        job = CreateJobObject(IntPtr.Zero, null); if (job == IntPtr.Zero) return false;
        int len = IntPtr.Size == 8 ? 144 : 112; IntPtr buf = Marshal.AllocHGlobal(len);
        for (int i = 0; i < len; i++) Marshal.WriteByte(buf, i, 0);
        Marshal.WriteInt32(buf, 16, 0x2000); // BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
        bool ok = SetInformationJobObject(job, 9, buf, len); Marshal.FreeHGlobal(buf);
        return ok && AssignProcessToJobObject(job, Process.GetCurrentProcess().Handle);
    }
}
'@
$isWin = [Environment]::OSVersion.Platform -eq 'Win32NT'
if ($isWin) { try { [void][MggSuiteRun]::KillChildrenWithMe() } catch { } }   # best effort: the finally block below still covers a normal end and Ctrl+C

# one snapshot of the processes under $RootId: id, parent, working set in bytes
function Get-TreeSnapshot([int]$RootId) {
    $all = if ($isWin) { @(Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, WorkingSetSize | ForEach-Object { [pscustomobject]@{ Id = [int]$_.ProcessId; Parent = [int]$_.ParentProcessId; Bytes = [int64]$_.WorkingSetSize } }) }
    else { @(& ps -e -o 'pid=,ppid=,rss=' | ForEach-Object { $f = ($_.Trim() -split '\s+'); [pscustomobject]@{ Id = [int]$f[0]; Parent = [int]$f[1]; Bytes = [int64]$f[2] * 1024 } }) }
    $seen = @{ $RootId = $true }; $grow = $true
    while ($grow) { $grow = $false; foreach ($p in $all) { if (-not $seen.ContainsKey($p.Id) -and $seen.ContainsKey($p.Parent)) { $seen[$p.Id] = $true; $grow = $true } } }
    @($all | Where-Object { $seen.ContainsKey($_.Id) })
}
function Stop-Tree([int]$RootId) {
    for ($i = 0; $i -lt 4; $i++) {      # repeat: a process may start another while the first ones are being stopped
        $ids = @(Get-TreeSnapshot $RootId | ForEach-Object Id)
        if (-not $ids) { return }
        foreach ($id in $ids) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Milliseconds 200
    }
}
function Get-SuiteLimit($File, [double]$Default) {
    foreach ($l in (Get-Content -LiteralPath $File -TotalCount 30)) { if ($l -match '^\s*#\s*mgg-test-timeout-minutes:\s*(\d+(\.\d+)?)\s*$') { return [double]$Matches[1] } }
    $Default
}

# the run folder: one per run, one subfolder per suite as that suite process's TEMP and TMP; removed at the end (finally), after the suite's process tree is gone
if (-not $TempRoot) { $TempRoot = $env:MGG_TEST_TEMP }
if (-not $TempRoot) { $TempRoot = [IO.Path]::GetTempPath() }
$null = New-Item -ItemType Directory -Force -Path $TempRoot
$script:removedEarly = [int64]0
$runDir = Join-Path ([IO.Path]::GetFullPath($TempRoot)) ('mgg-tests-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $runDir
$current = $null
$results = try {
    foreach ($s in $suites) {
        $limit = Get-SuiteLimit $s.FullName $TimeoutMinutes
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $suiteTemp = Join-Path $runDir ([IO.Path]::GetFileNameWithoutExtension($s.Name)); $null = New-Item -ItemType Directory -Force -Path $suiteTemp
        $run = [MggSuiteRun]::Start($s.FullName, $suiteTemp)
        $current = $run.P
        $stopped = ''; $nextMem = 0
        while (-not $run.P.WaitForExit(500)) {
            if ($limit -gt 0 -and $sw.Elapsed.TotalMinutes -ge $limit) { $stopped = "timed out after $limit minutes"; break }
            if ($MaxMemoryGB -gt 0 -and $sw.ElapsedMilliseconds -ge $nextMem) {
                $nextMem = $sw.ElapsedMilliseconds + 2000
                $bytes = (Get-TreeSnapshot $run.P.Id | Measure-Object Bytes -Sum).Sum
                if ($bytes -gt $MaxMemoryGB * 1GB) { $stopped = "stopped: memory above $MaxMemoryGB GB"; break }
            }
        }
        if ($stopped) { Stop-Tree $run.P.Id; [void]$run.P.WaitForExit(5000); $code = -1 }
        else { $run.P.WaitForExit(); $code = $run.P.ExitCode }      # the no-argument WaitForExit also waits until the output is fully read
        $sw.Stop(); $current = $null
        if (-not $KeepTemp) { $sz = [int64](Get-ChildItem -LiteralPath $suiteTemp -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum; Remove-Item -LiteralPath $suiteTemp -Recurse -Force -ErrorAction SilentlyContinue; if (-not (Test-Path -LiteralPath $suiteTemp)) { $script:removedEarly += $sz } }      # the leftovers of a suite go as soon as it is over (the disk need is that of one suite, not of the run); the run folder removal below is the net for a suite that was interrupted
        $out = @($run.Text() -split "`r?`n" | Where-Object { $_ -ne '' })
        $skip = @($out | Where-Object { $_ -match '^\s*SKIPPED' })
        $status = if ($stopped -or $code -ne 0) { 'FAILED' } elseif ($skip.Count) { 'SKIPPED' } else { 'passed' }
        $reason = if ($stopped) { $stopped } elseif ($skip.Count) { ($skip[0]).Trim() } else { '' }
        Write-Host ('{0,-8} {1,-40} {2,7:N1} s{3}' -f $status, $s.Name, $sw.Elapsed.TotalSeconds, $(if ($stopped) { "  ($stopped)" } elseif ($status -eq 'FAILED') { "  (exit $code)" } else { '' }))
        if ($status -eq 'FAILED') {
            $lines = if ($stopped) { @($out | Select-Object -Last 8) } else { @($out | Where-Object { $_ -match '^\s*(FAIL|Write-Error|.*Exception)' } | Select-Object -First 8) }
            $lines | ForEach-Object { Write-Host "         $_" }
        }
        [pscustomobject]@{ Suite = $s.Name; Status = $status; Seconds = $sw.Elapsed.TotalSeconds; Reason = $reason; ExitCode = $code; Stopped = $stopped }
    }
}
finally {
    if ($current -and -not $current.HasExited) { Stop-Tree $current.Id }   # Ctrl+C or an error in mid-suite: no child is left
    # the run folder goes after the tree is gone (a process that still holds a file would block the delete); a few tries, for a handle that is closed a moment late
    if (Test-Path -LiteralPath $runDir) {
        $removedBytes = [int64](Get-ChildItem -LiteralPath $runDir -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        if ($KeepTemp) { Write-Host ('Temporary folder of this run kept: {0} ({1:N1} MB)' -f $runDir, ($removedBytes / 1MB)) }
        else {
            # a program a suite left running outside its tree (a browser that outlived its parent) can hold files here: stop the ones whose command line names this run folder (it carries a random id)
            if ($isWin) { try { foreach ($p in @(Get-CimInstance Win32_Process -Property ProcessId, CommandLine -ErrorAction Stop | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine.IndexOf($runDir, [StringComparison]::OrdinalIgnoreCase) -ge 0 })) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } } catch { } }
            for ($i = 0; $i -lt 6 -and (Test-Path -LiteralPath $runDir); $i++) { Remove-Item -LiteralPath $runDir -Recurse -Force -ErrorAction SilentlyContinue; if (Test-Path -LiteralPath $runDir) { Start-Sleep -Milliseconds 500 } }
            if (Test-Path -LiteralPath $runDir) { Write-Host ('WARNING: the temporary folder of this run could not be removed: {0}' -f $runDir) -ForegroundColor Yellow }
            else { Write-Host ('Temporary folder of this run removed: {0} ({1:N1} MB)' -f $runDir, (($removedBytes + $script:removedEarly) / 1MB)) }
        }
    }
}
$results = @($results)
$failed = @($results | Where-Object Status -eq 'FAILED')
$skipped = @($results | Where-Object Status -eq 'SKIPPED')
$passed = @($results | Where-Object Status -eq 'passed')
$total = ($results | Measure-Object Seconds -Sum).Sum

Write-Host ''
Write-Host 'Summary'
Write-Host '-------'
Write-Host ('{0,-14} {1}' -f 'Suites run', $results.Count)
Write-Host ('{0,-14} {1}' -f 'Passed', $passed.Count)
Write-Host ('{0,-14} {1}' -f 'Failed', $failed.Count)
Write-Host ('{0,-14} {1}' -f 'SKIPPED', $skipped.Count)
Write-Host ('{0,-14} {1:N0} s ({2:N1} min)' -f 'Total time', $total, ($total / 60))
foreach ($f in $failed) { Write-Host ("  FAILED   $($f.Suite)  " + $(if ($f.Stopped) { "($($f.Stopped))" } else { "(exit $($f.ExitCode))" })) -ForegroundColor Red }
foreach ($k in $skipped) { Write-Host "  SKIPPED  $($k.Suite): $($k.Reason)" -ForegroundColor Yellow }
if ($failed.Count) { Write-Host 'Result: FAILED'; exit 1 }
if ($skipped.Count -and -not $AllowSkip) {
    Write-Host 'Result: NOT CLEAN, suites were skipped (use -AllowSkip to accept that).'
    if (@($skipped | Where-Object { $_.Reason -match 'MGG_SQLITE_CLI' }).Count -and @($skipped | Where-Object { $_.Reason -notmatch 'MGG_SQLITE_CLI' }).Count -eq 0) {
        Write-Host 'Nothing failed. To clear the skip: set the environment variable MGG_SQLITE_CLI to the path of the sqlite3 command-line tool (sqlite3.exe) of version 3.54.1, the version the README names, and run again.'
        Write-Host 'The run is otherwise complete: no suite failed and the only skipped suite is the one that needs this tool.'
    }
    exit 1
}
Write-Host 'Result: OK'
exit 0
