# TestTemp.ps1 - dot-sourced by the suites that make a temporary folder: Remove-MggTestTemp removes it (a few tries, after the garbage collector has released a store handle that is no longer
# referenced); the suite closes the handles it still holds BEFORE (an open SQLite file cannot be deleted on Windows) and calls this from a finally block. A folder that cannot be removed is said
# (WARNING line), never silently left. -KeepOnFailure leaves the folder (and says where) when -Failed is true: a suite offers it behind its own switch, for looking at what a failing run made.
function Remove-MggTestTemp {
    param([string]$Path, [switch]$KeepOnFailure, [bool]$Failed = $false)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return }
    if ($KeepOnFailure -and $Failed) { Write-Host "INFO  the temporary folder is kept for inspection: $Path"; return }
    # a program the suite started and left running (a browser that is still closing, a server) holds files of the folder: stop the ones whose command line names this folder (its name carries a random id)
    if ([Environment]::OSVersion.Platform -eq 'Win32NT') {
        try { foreach ($p in @(Get-CimInstance Win32_Process -Property ProcessId, CommandLine -ErrorAction Stop | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine.IndexOf($Path, [StringComparison]::OrdinalIgnoreCase) -ge 0 })) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue } } catch { }
    }
    for ($i = 0; $i -lt 6 -and (Test-Path -LiteralPath $Path); $i++) {
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
        Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $Path) { Start-Sleep -Milliseconds 500 }
    }
    if (Test-Path -LiteralPath $Path) { Write-Host "WARNING: the temporary folder could not be removed (a file is still open?): $Path" }
}
