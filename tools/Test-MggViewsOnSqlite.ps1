<#
.SYNOPSIS  Runs every view of a store through a given SQLite command line and says which ones that SQLite refuses.

.DESCRIPTION
A Grafana SQLite data source brings its own SQLite, not the one the engine's driver carries. Some versions (3.54.1 measured) expand a common table expression or a view again at EVERY mention,
also when it is MATERIALIZED, so a view that mentions a heavy one many times fails with "VIEWs and/or subqueries nested too deep" where 3.46.1, 3.49.1 and 3.55.0 run it.
This tool lists the views of the store (sqlite_master), runs `SELECT COUNT(*) FROM "<view>"` on each through the given command line, against a COPY of the store opened read-only
(the store itself is never opened by the command line), and prints one line per failing view with the first line of its error, then a summary.

The copy lives in $env:TEMP and is removed at the end. No network, no tenant call; the store is only read.

.PARAMETER Store          the SQLite store (a demo store from tools\New-MggDemoStore.ps1, or any store with the reports installed)
.PARAMETER SqliteCli      path of the sqlite3 command line (the version you want to try)
.PARAMETER Skip           view name patterns (PowerShell -like, case ignored, e.g. 'Notify_*') that are not run; they are listed as skipped and counted in neither passed nor failed
.PARAMETER Twice          also read every view that passed once TWICE in one statement (SELECT 1 FROM (SELECT 1 FROM "v" LIMIT 1) UNION ALL SELECT 1 FROM (SELECT 1 FROM "v" LIMIT 1)): a page that reads one view in two tiles, or twice in a query, pays its cursors twice
                          on a SQLite that expands a view at every mention. Failures of this pass are printed as "FAIL-TWICE  <view>  <error>" and counted in the line "read twice: N views, failed F".
.PARAMETER TimeoutSecondsa view that takes longer than this on the command line counts as failed ("timed out"); default 600

.EXAMPLE
pwsh -NoProfile -File tools\Test-MggViewsOnSqlite.ps1 -Store C:\mgg\demo\mgg-demo.db -SqliteCli C:\tools\sqlite-3540100\sqlite3.exe
pwsh -NoProfile -File tools\Test-MggViewsOnSqlite.ps1 -Store .\demo\mgg-demo.db -SqliteCli sqlite3.exe -Skip '*__src'

Output: one line "FAIL  <view>  <first error line>" per failing view, then "views N, passed P, failed F".
Exit: 0 no view failed (in either pass); 1 at least one failed; 2 bad arguments (store or command line not found, the command line does not run, no view in the store).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Store,
    [Parameter(Mandatory)][string]$SqliteCli,
    [string[]]$Skip = @(),
    [switch]$Twice,
    [int]$TimeoutSeconds = 600
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$Skip = @($Skip | ForEach-Object { $_ -split ',' } | Where-Object { $_ })     # pwsh -File passes -Skip a,b as one string

function Stop-Bad([string]$Text) { [Console]::Error.WriteLine($Text); exit 2 }
if (-not (Test-Path -LiteralPath $Store -PathType Leaf)) { Stop-Bad "store not found: $Store" }
$cli = $null
if (Test-Path -LiteralPath $SqliteCli -PathType Leaf) { $cli = (Resolve-Path -LiteralPath $SqliteCli).Path }
else { $c = Get-Command $SqliteCli -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($c) { $cli = $c.Source } }
if (-not $cli) { Stop-Bad "SQLite command line not found: $SqliteCli" }
if ($TimeoutSeconds -lt 1) { Stop-Bad '-TimeoutSeconds must be 1 or more' }

function Invoke-Cli([string]$Db, [string]$Sql) {
    # runs the command line once with the SQL on stdin; returns the exit code, stdout and stderr, or a timeout
    $psi = [System.Diagnostics.ProcessStartInfo]::new($cli)
    foreach ($a in '-readonly', '-batch', $Db) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::new(); $p.StartInfo = $psi
    [void]$p.Start()
    $out = $p.StandardOutput.ReadToEndAsync(); $err = $p.StandardError.ReadToEndAsync()
    $p.StandardInput.Write($Sql); $p.StandardInput.Close()
    if (-not $p.WaitForExit($TimeoutSeconds * 1000)) {
        try { $p.Kill($true) } catch { }       # the process this tool started, by its own handle
        return [pscustomobject]@{ Code = -1; Out = ''; Err = "timed out after $TimeoutSeconds seconds" }
    }
    $p.WaitForExit()
    [pscustomobject]@{ Code = $p.ExitCode; Out = $out.Result; Err = $err.Result }
}

# a copy of the store (with its write-ahead log when there is one), so the command line never touches the original
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-views-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$copy = Join-Path $tmp 'store.db'
try {
    Copy-Item -LiteralPath $Store -Destination $copy
    foreach ($ext in '-wal', '-shm') { if (Test-Path -LiteralPath ($Store + $ext)) { Copy-Item -LiteralPath ($Store + $ext) -Destination ($copy + $ext) } }

    $ver = Invoke-Cli $copy 'SELECT sqlite_version();'
    if ($ver.Code -ne 0) { Stop-Bad ("the command line does not run on the store: " + (($ver.Err -split "`r?`n")[0])) }
    $names = Invoke-Cli $copy "SELECT name FROM sqlite_master WHERE type = 'view' ORDER BY name;"
    if ($names.Code -ne 0) { Stop-Bad ("cannot list the views: " + (($names.Err -split "`r?`n")[0])) }
    $views = @($names.Out -split "`r?`n" | Where-Object { $_ })
    if (-not $views.Count) { Stop-Bad 'the store has no view (are the reports installed? src\Install-MggReport.ps1)' }
    Write-Host ("SQLite {0}, {1} views in the store" -f $ver.Out.Trim(), $views.Count)

    $passed = 0; $failed = 0; $skipped = 0; $twiceRun = 0; $twiceFailed = 0
    foreach ($v in $views) {
        if (@($Skip | Where-Object { $v -like $_ }).Count) { $skipped++; continue }
        $r = Invoke-Cli $copy ('SELECT COUNT(*) FROM "' + $v.Replace('"', '""') + '";')
        if ($r.Code -eq 0 -and -not $r.Err.Trim()) {
            $passed++
            if ($Twice) {
                $q = '"' + $v.Replace('"', '""') + '"'
                $r2 = Invoke-Cli $copy ("SELECT 1 FROM (SELECT 1 FROM $q LIMIT 1) UNION ALL SELECT 1 FROM (SELECT 1 FROM $q LIMIT 1);")
                $twiceRun++
                if (-not ($r2.Code -eq 0 -and -not $r2.Err.Trim())) {
                    $twiceFailed++
                    $line2 = @(($r2.Err + "`n" + $r2.Out) -split "`r?`n" | Where-Object { $_.Trim() })[0]
                    Write-Host ("FAIL-TWICE  {0}  {1}" -f $v, $line2)
                }
            }
            continue
        }
        $failed++
        $line = @(($r.Err + "`n" + $r.Out) -split "`r?`n" | Where-Object { $_.Trim() })[0]
        Write-Host ("FAIL  {0}  {1}" -f $v, $line)
    }
    if ($skipped) { Write-Host ("skipped {0} (-Skip)" -f $skipped) }
    Write-Host ("views {0}, passed {1}, failed {2}" -f ($passed + $failed), $passed, $failed)
    if ($Twice) { Write-Host ("read twice: {0} views, failed {1}" -f $twiceRun, $twiceFailed) }
} finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
exit ([int](($failed + $twiceFailed) -gt 0))
