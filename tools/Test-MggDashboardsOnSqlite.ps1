<#
.SYNOPSIS
Checks EVERY query of EVERY shipped dashboard JSON against the house rule "a statement names a view once" and runs it on a given SQLite command line (3.54.1 measured).

.DESCRIPTION
A Grafana SQLite data source brings its own SQLite. 3.54.1 expands a view again at every mention (also inside a common table expression), and refuses a statement that mentions a heavy view
twice with "VIEWs and/or subqueries nested too deep", where the SQLite of the engine's driver and other versions run it. The other suites run panel queries on the DRIVER's SQLite only, and
tools\Test-MggViewsOnSqlite.ps1 runs the VIEWS on the command line but no panel query; this tool is the missing piece. Two checks over every dashboard file
(reports\<pack>\grafana\*.json, reports\<pack>\grafana-generated\*.json and dashboards\*.json) and every panel query and every variable query in it:
  STATIC   no query text names the same view twice. A view is a name in the store's catalogue of views (sqlite_master, type view); a kept table is a table and may be named as often as needed.
           Counted after comments and single-quoted strings are stripped (tools\lib\ViewMentions.ps1).
  DYNAMIC  every query runs on the command line, against a COPY of the store opened read-only, with its variables substituted twice: for "All" (every includeAll variable on All, the others on
           one value) and for one real value (the first option of every variable). The variable queries run on the command line too (the options come from them); the text of every
           variable query as expanded in those states is run and counted as a query of its own. $__from and $__to are the last 30 days.
No network, no tenant, the store is only read. The copy lives under $env:TEMP and is removed at the end.

.PARAMETER Database   a store with the reports installed (a demo store from tools\New-MggDemoStore.ps1)
.PARAMETER SqliteCli  path of the sqlite3 command line to run on (3.54.1)
.PARAMETER Static     only the static check (no command line needed)
.PARAMETER SkipRun    file name patterns of dashboards that are checked statically but not run on the command line (listed as "SKIPPED-RUN" with the count of their queries)
.PARAMETER Only       file name patterns (PowerShell -like), e.g. 'apps-*': only those dashboards are checked (default: all)
.PARAMETER ReportsPath / DashboardsPath   where the dashboard files are (defaults: the tree of this script)

Output: "FAIL-STATIC  <file> / <where>: View x N" and "FAIL-RUN  <file> / <where> [<state>]: <first error line>", then the totals.
Exit: the number of failures (capped at 255); 2 for bad arguments.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Database,
    [string]$SqliteCli,
    [switch]$Static,
    [string[]]$Only = @(),      # file name patterns (PowerShell -like, e.g. 'apps-*'): only those dashboards
    [string[]]$SkipRun = @(),    # file name patterns whose queries are checked statically but not run (a dashboard written for another schema than the store's); listed in the output
    [string]$Root = (Split-Path $PSScriptRoot -Parent),
    [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite'),
    [int]$TimeoutSeconds = 600
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\GrafanaInterpolation.ps1')
. (Join-Path $PSScriptRoot 'lib\ViewMentions.ps1')
function Stop-Bad([string]$Text) { [Console]::Error.WriteLine($Text); exit 2 }
if (-not (Test-Path -LiteralPath $Database -PathType Leaf)) { Stop-Bad "store not found: $Database" }
$cli = $null
if (-not $Static) {
    if (-not $SqliteCli) { Stop-Bad 'give -SqliteCli (the 3.54.1 sqlite3 command line) or -Static' }
    if (Test-Path -LiteralPath $SqliteCli -PathType Leaf) { $cli = (Resolve-Path -LiteralPath $SqliteCli).Path }
    else { $c = Get-Command $SqliteCli -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if ($c) { $cli = $c.Source } }
    if (-not $cli) { Stop-Bad "SQLite command line not found: $SqliteCli" }
}
Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\lib\Mgg.Store.psm1') -DisableNameChecking
$s = Open-MggStore -Path (Resolve-Path -LiteralPath $Database).ProviderPath -DriverPath $DriverPath -ReadOnly
try { $views = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'view'" | ForEach-Object { [string]$_.name }) } finally { Close-MggStore -Store $s }
if (-not $views.Count) { Stop-Bad 'the store has no view (are the reports installed?)' }

function Invoke-Cli([string]$Db, [string]$Sql, [string[]]$Flags = @()) {
    $psi = [System.Diagnostics.ProcessStartInfo]::new($cli)
    foreach ($a in (@('-readonly', '-batch') + $Flags + @($Db))) { $psi.ArgumentList.Add($a) }
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::new(); $p.StartInfo = $psi
    [void]$p.Start()
    # the streams are read as bytes and decoded as UTF-8 here (the command line writes UTF-8; the console encoding is Use-MggUtf8Console's business, not this tool's)
    $out = $p.StandardOutput.BaseStream.CopyToAsync(($ob = [IO.MemoryStream]::new())); $err = $p.StandardError.BaseStream.CopyToAsync(($eb = [IO.MemoryStream]::new()))
    $bytes = [Text.UTF8Encoding]::new($false).GetBytes($Sql); $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.Close()
    if (-not $p.WaitForExit($TimeoutSeconds * 1000)) { try { $p.Kill($true) } catch { }; return [pscustomobject]@{ Code = -1; Out = ''; Err = "timed out after $TimeoutSeconds seconds" } }
    $p.WaitForExit(); $out.Wait(); $err.Wait()
    $u8 = [Text.UTF8Encoding]::new($false)
    [pscustomobject]@{ Code = $p.ExitCode; Out = $u8.GetString($ob.ToArray()); Err = $u8.GetString($eb.ToArray()) }
}
function Get-FirstLine([string]$Text) { @($Text -split "`r?`n" | Where-Object { $_.Trim() })[0] }

$failStatic = [System.Collections.Generic.List[string]]::new(); $failRun = [System.Collections.Generic.List[string]]::new()
$nFiles = 0; $nQueries = 0; $nRuns = 0; $nVarRuns = 0
$tmp = $null; $copy = $null
if (-not $Static) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-dsql-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $tmp | Out-Null
    $copy = Join-Path $tmp 'store.db'
    Copy-Item -LiteralPath $Database -Destination $copy
    foreach ($ext in '-wal', '-shm') { if (Test-Path -LiteralPath ($Database + $ext)) { Copy-Item -LiteralPath ($Database + $ext) -Destination ($copy + $ext) } }
    $ver = Invoke-Cli $copy 'SELECT sqlite_version();'
    if ($ver.Code -ne 0) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue; Stop-Bad ('the command line does not run on the store: ' + (Get-FirstLine $ver.Err)) }
    Write-Host ('SQLite {0}, {1} views in the store' -f $ver.Out.Trim(), $views.Count)
}
try {
    $now = [DateTimeOffset]::UtcNow; $to = $now.ToUnixTimeMilliseconds(); $from = $now.AddDays(-30).ToUnixTimeMilliseconds()
    $varCache = @{}
    foreach ($f in @(Get-MggDashboardFiles $Root)) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        if (-not $d.panels -and -not $d.templating) { continue }
        $name = $f.Name; if (@($Only).Count -and -not @(@($Only | ForEach-Object { $_ -split ',' }) | Where-Object { $name -like $_ }).Count) { continue }
        $nFiles++
        $queries = @(Get-MggDashboardQueries $d)
        foreach ($q in $queries) {
            $nQueries++
            $rep = @(Get-MggRepeatedViews -Sql $q.Sql -Views $views)
            if ($rep.Count) { $failStatic.Add("$name / $($q.Where): $($rep -join ', ')") }
        }
        if ($Static) { continue }
        if (@(@($SkipRun | ForEach-Object { $_ -split ',' }) | Where-Object { $name -like $_ }).Count) { Write-Host ("SKIPPED-RUN  {0}: {1} queries not run (written for another schema than the store's)" -f $name, $queries.Count); continue }
        # the variable queries run on the command line; rows come back as JSON
        $runRows = {
            param($sql)
            if ($varCache.ContainsKey($sql)) { return $varCache[$sql] }
            $script:nVarRuns++
            $r = Invoke-Cli $copy ($sql + "`n;`n") @('-json')
            if ($r.Code -ne 0 -or $r.Err.Trim()) { $script:failRun.Add("$name / variable query: " + (Get-FirstLine ($r.Err + "`n" + $r.Out)) + "  :: " + $sql.Substring(0, [Math]::Min(120, $sql.Length)).Replace("`n", ' ')); $rows = @() }
            else { $rows = @(); if ($r.Out.Trim()) { $rows = @($r.Out | ConvertFrom-Json) } }
            $varCache[$sql] = $rows
            $rows
        }
        $states = @(Get-GfStates $d $runRows @{} $from $to | Where-Object { $_.Name -in 'all', 'one' })
        $items = [System.Collections.Generic.List[object]]::new(); $seen = @{}
        foreach ($st in $states) {
            foreach ($q in @($queries | Where-Object Kind -eq 'panel')) {
                $sql = Expand-GfQuery $q.Sql $st.Values $from $to
                if ($sql -match '\$\{|\$\w') { $failRun.Add("$name / $($q.Where) [$($st.Name)]: variable not substituted"); continue }
                if ($seen.ContainsKey($sql)) { continue }; $seen[$sql] = $true
                $items.Add([pscustomobject]@{ Where = "$($q.Where) [$($st.Name)]"; Sql = $sql })
            }
        }
        if (-not $items.Count) { continue }
        # one command-line run per dashboard: every statement starts on a line of its own, so "near line N" names the statement
        $sb = [System.Text.StringBuilder]::new(); $line = 1; $starts = @{}
        for ($i = 0; $i -lt $items.Count; $i++) {
            $starts[$line] = $i
            $t = $items[$i].Sql.TrimEnd().TrimEnd(';'); $block = $t + "`n;`n"
            [void]$sb.Append($block); $line += ($block.Split("`n").Count - 1)
        }
        $r = Invoke-Cli $copy $sb.ToString()
        $nRuns += $items.Count
        $bad = @{}
        foreach ($m in [regex]::Matches($r.Err, '(?m)^(?:Parse error|Runtime error|Error)[^\r\n]*? near line (\d+):\s*(.*)$')) {
            $ln = [int]$m.Groups[1].Value; $idx = $null
            foreach ($k in ($starts.Keys | Sort-Object)) { if ($k -le $ln) { $idx = $starts[$k] } }
            if ($null -ne $idx -and -not $bad.ContainsKey($idx)) { $bad[$idx] = $m.Groups[2].Value.Trim() }
        }
        if ($r.Code -eq -1) { $failRun.Add("${name}: " + $r.Err) }
        elseif ($r.Err.Trim() -and $bad.Count -eq 0) { $failRun.Add("${name}: " + (Get-FirstLine $r.Err)) }
        foreach ($idx in ($bad.Keys | Sort-Object)) { $failRun.Add("$name / $($items[$idx].Where): $($bad[$idx])") }
    }
}
finally { if ($tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }

foreach ($x in $failStatic) { Write-Host "FAIL-STATIC  $x" }
foreach ($x in $failRun) { Write-Host "FAIL-RUN  $x" }
Write-Host ("dashboards {0}, queries {1} (panel and variable), static failures {2}; run: {3} distinct panel statements and {4} variable statements, failures {5}" -f $nFiles, $nQueries, $failStatic.Count, $nRuns, $nVarRuns, $failRun.Count)
exit ([Math]::Min(255, $failStatic.Count + $failRun.Count))
