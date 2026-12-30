<#
.SYNOPSIS
Runs every panel query of every pack dashboard, under every variable state, the way Grafana sends it, and reports per pack panels x states run, failing and returning no rows.

.DESCRIPTION
Meant for the demo store (tools\New-MggDemoStore.ps1): "0 rows on a demo store" is a content gap.
Two ways to run the queries:
  * through Grafana (POST /api/ds/query): -TokenFile and -BaseUrl; with -CreateTempDataSource the script makes a temporary frser-sqlite-datasource on -Database
    (path option _pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)), runs everything, and deletes it again (also when something fails). Without it, give -DataSourceUid.
    Nothing else in Grafana is touched: no dashboards saved, no other data source read or changed. The token (an admin service account token) is read from a file,
    sent only as a Bearer header to -BaseUrl and never printed.
  * -Local -Database <file>: straight on the SQLite file with the engine's own driver, no Grafana at all (what the unit tests use).
Variables are interpolated exactly as Grafana does it (tools\lib\GrafanaInterpolation.ps1): a custom allValue is inserted RAW, without format and without quoting;
without an allValue, All becomes every option value formatted by the format option; :sqlstring quotes every value. Every panel runs under each state of the
variables: the saved default, All, one value, two values (multi-value variables), and for each includeAll variable All-with-the-others-on-one and one-with-the-others-on-All.
The dashboards are also checked against the rules (allValue is exactly '*' with the quotes and used only as ('*' IN (${v:sqlstring}) OR Col IN (${v:sqlstring}));
target JSON types match the plugin); a breach counts as a failure.

.EXAMPLE
pwsh -NoProfile -File tools\Test-MggDashboardQueries.ps1 -Local -Database C:\mgg\demo\mgg-demo.db
pwsh -NoProfile -File tools\Test-MggDashboardQueries.ps1 -TokenFile C:\secure\grafana-token.txt -Database C:\mgg\demo\mgg-demo.db -CreateTempDataSource

Exit: the number of failing (panel, state) pairs and rule breaches (0 = all ran); 2 for bad arguments.
#>
[CmdletBinding()]
param(
    [string]$TokenFile,
    [string]$BaseUrl = 'http://localhost:3000',
    [string]$Database,
    [switch]$Local,
    [switch]$CreateTempDataSource,
    [string]$TempUid = 'mgg-demo-tmp',
    [string]$DataSourceUid,
    [string]$Report,
    [string]$ReportsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports'),
    [switch]$ListZeroRow,
    [string]$Probe = '',    # text for look-up text boxes that are empty by design, e.g. 'contoso' (empty = leave them empty)
    [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite')
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\GrafanaInterpolation.ps1')
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.PackDashboards.ps1')      # the rule: one set per pack
$BaseUrl = $BaseUrl.TrimEnd('/')
$h = $null
if ($Local) {
    if (-not $Database -or -not (Test-Path -LiteralPath $Database)) { Write-Error '-Local needs -Database <existing file>' -ErrorAction Continue; exit 2 }
    Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    $store = Open-MggStore -Path (Resolve-Path -LiteralPath $Database).ProviderPath -DriverPath $DriverPath -ReadOnly
}
else {
    if (-not $TokenFile -or -not (Test-Path -LiteralPath $TokenFile)) { Write-Error "Token file not found: $TokenFile" -ErrorAction Continue; exit 2 }
    $h = @{ Authorization = 'Bearer ' + (Get-Content -LiteralPath $TokenFile -Raw).Trim() }
    if ($CreateTempDataSource) {
        if (-not $Database) { Write-Error '-CreateTempDataSource needs -Database' -ErrorAction Continue; exit 2 }
        $Database = (Resolve-Path -LiteralPath $Database).ProviderPath.Replace('\', '/')
        $DataSourceUid = $TempUid
    }
    elseif (-not $DataSourceUid) { Write-Error 'give -DataSourceUid, -CreateTempDataSource or -Local' -ErrorAction Continue; exit 2 }
}

function Invoke-Ds([string]$Sql, [string]$Type, $TimeColumns, [long]$From, [long]$To) {
    if ($Local) {
        try { $rows = @(Invoke-MggQuery -Store $store -Sql $Sql); return [pscustomobject]@{ Ok = $true; Rows = $rows.Count; Error = ''; Frames = @(); Cursors = (Get-MggCursorCount -Store $store -Sql $Sql) } }
        catch { return [pscustomobject]@{ Ok = $false; Rows = 0; Error = $_.Exception.Message; Frames = @() } }
    }
    $q = @{ refId = 'A'; datasource = @{ type = 'frser-sqlite-datasource'; uid = $DataSourceUid }; queryType = $Type; rawQueryText = $Sql; queryText = $Sql; timeColumns = @($TimeColumns) }
    $body = @{ queries = @($q); from = "$From"; to = "$To" } | ConvertTo-Json -Depth 8
    try { $r = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/ds/query" -Headers $h -ContentType 'application/json' -Body $body }
    catch {
        $msg = $_.ErrorDetails.Message; if (-not $msg) { $msg = $_.Exception.Message }
        try { $j = $msg | ConvertFrom-Json; $e = $j.results.A.error; if ($e) { $msg = $e } } catch { }
        return [pscustomobject]@{ Ok = $false; Rows = 0; Error = $msg; Frames = @() }
    }
    $res = $r.results.A
    if ($res.error) { return [pscustomobject]@{ Ok = $false; Rows = 0; Error = [string]$res.error; Frames = @() } }
    $rows = 0
    foreach ($f in @($res.frames)) { $v = @($f.data.values); if ($v.Count -gt 0) { $rows = [Math]::Max($rows, @($v[0]).Count) } }
    [pscustomobject]@{ Ok = $true; Rows = $rows; Error = ''; Frames = @($res.frames) }
}
# the rows of a variable's own query as objects with a __value (or first) column, whichever executor is in use
function Get-VarRows([string]$Sql, [long]$From, [long]$To) {
    if ($Local) { try { return @(Invoke-MggQuery -Store $store -Sql $Sql) } catch { return @() } }
    $r = Invoke-Ds $Sql 'table' @() $From $To
    if (-not $r.Ok -or $r.Frames.Count -eq 0) { return @() }
    $fr = $r.Frames[0]; $names = @($fr.schema.fields | ForEach-Object { $_.name }); $cols = @($fr.data.values)
    if ($cols.Count -eq 0) { return @() }
    $ix = if ($names -contains '__value') { [array]::IndexOf($names, '__value') } else { 0 }
    @($cols[$ix] | Where-Object { $null -ne $_ } | ForEach-Object { [pscustomobject]@{ __value = $_ } })
}

$created = $false
$all = [System.Collections.Generic.List[object]]::new()      # one record per (panel target, state)
$rules = [System.Collections.Generic.List[string]]::new()
# THE DEPTH RULE (tools\lib\ViewDepth.ps1): a view that a panel reads is at most $MaxViewDepth levels of views above a table (a kept table is a table). Grafana's SQLite stops with
# "VIEWs and/or subqueries nested too deep" on a query that nests too far; every wrapper view adds a level. A panel that reads a deeper view is a rule breach: keep the view (kept.txt) or read a kept one.
. (Join-Path $PSScriptRoot 'lib\ViewDepth.ps1')
if ($Database -and (Test-Path -LiteralPath $Database -PathType Leaf)) {
    Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'src\lib\Mgg.Store.psm1') -DisableNameChecking
    $ds = Open-MggStore -Path $Database -DriverPath $DriverPath -ReadOnly
    try { $dobjs = @(Invoke-MggQuery -Store $ds -Sql "SELECT name, type, sql FROM sqlite_master WHERE type IN ('table', 'view')") } finally { Close-MggStore -Store $ds }
    $ddepth = Get-MggViewDepth -Objects $dobjs
    $dread = Get-MggDashboardViews -ReportsPath $ReportsPath -KnownObjects @($dobjs | ForEach-Object name) -Report $Report
    foreach ($vk in $dread.Keys) { if ($ddepth.ContainsKey($vk) -and $ddepth[$vk] -gt $script:MaxViewDepth) { $rules.Add("depth: view $vk is $($ddepth[$vk]) levels above a table (limit $($script:MaxViewDepth)); read by $((@($dread[$vk]) | Select-Object -First 2) -join '; ')") } }
}
try {
    if ($CreateTempDataSource) {
        if (@(Invoke-RestMethod -Uri "$BaseUrl/api/datasources" -Headers $h | Where-Object { $_.uid -eq $DataSourceUid }).Count -gt 0) { Write-Error "a data source with uid $DataSourceUid exists already; not touching it" -ErrorAction Continue; exit 2 }
        $ds = @{ uid = $DataSourceUid; name = $TempUid; type = 'frser-sqlite-datasource'; access = 'proxy'
                 jsonData = @{ path = $Database; pathPrefix = 'file:'; pathOptions = '_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)'; attachLimit = 0 } }
        $null = Invoke-RestMethod -Method Post -Uri "$BaseUrl/api/datasources" -Headers $h -ContentType 'application/json' -Body ($ds | ConvertTo-Json -Depth 6)
        $created = $true
    }
    $now = [DateTimeOffset]::UtcNow
    $files = @(Get-MggPackDashboardFiles -ReportsPath $ReportsPath -Quiet)
    if ($Report) { $files = @($files | Where-Object { $_.Directory.Parent.Name -eq $Report }) }
    foreach ($f in $files) {
        $pack = $f.Directory.Parent.Name
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        foreach ($b in @(Test-GfDashboardRules $d)) { if ($b) { $rules.Add("$($f.Name): $b") } }
        $m = [regex]::Match([string]$d.time.from, '^now-(\d+)([dwMy])$')
        $days = if ($m.Success) { [int]$m.Groups[1].Value * @{ d = 1; w = 7; M = 30; y = 365 }[$m.Groups[2].Value] } else { 30 }
        $to = $now.ToUnixTimeMilliseconds(); $from = $now.AddDays(-$days).ToUnixTimeMilliseconds()
        $text = @{}; foreach ($v in @($d.templating.list)) { if ($v.type -eq 'textbox' -and -not $v.query -and -not $v.current.value -and $Probe) { $text[[string]$v.name] = $Probe } }
        $rowsOf = { param($sql) Get-VarRows $sql $from $to }.GetNewClosure()
        $run = { param($sql, $type, $tc) Invoke-Ds $sql $type $tc $from $to }.GetNewClosure()
        foreach ($r in @(Invoke-GfDashboardStates $d $rowsOf $run $text $from $to)) {
            $all.Add([pscustomobject]@{ Pack = $pack; Dashboard = $f.Name; Panel = $r.Panel; State = $r.State; Rows = $r.Rows; Error = $r.Error; Cursors = [int]$r.Cursors })
        }
    }
    # THE CURSOR BUDGET (tools\lib\ViewDepth.ps1): a panel query may open at most $MaxPanelCursors cursors in the final plan (the plugin's SQLite stops at 1000 while it expands views and CTEs). Local runs only (EXPLAIN on the engine's driver).
    if ($Local) { foreach ($g in ($all | Where-Object { $_.Cursors -gt $script:MaxPanelCursors } | Group-Object { $_.Dashboard + '|' + $_.Panel })) { $w = $g.Group | Sort-Object Cursors -Descending | Select-Object -First 1; $rules.Add("cursors: $($w.Dashboard) / $($w.Panel) [$($w.State)] opens $($w.Cursors) cursors (budget $($script:MaxPanelCursors); a heavy view read several times becomes a kept table)") } }
    $failures = @($all | Where-Object { $_.Error }); $zero = @($all | Where-Object { -not $_.Error -and $_.Rows -eq 0 })
    '{0,-12} {1,10} {2,8} {3,8} {4,10}' -f 'pack', 'panel*state', 'failing', 'zerorows', 'maxcursors'
    foreach ($g in ($all | Group-Object Pack)) { '{0,-12} {1,10} {2,8} {3,8} {4,10}' -f $g.Name, $g.Count, @($g.Group | Where-Object Error).Count, @($g.Group | Where-Object { -not $_.Error -and $_.Rows -eq 0 }).Count, ($g.Group | Measure-Object Cursors -Maximum).Maximum }
    '{0,-12} {1,10} {2,8} {3,8} {4,10}' -f 'TOTAL', $all.Count, $failures.Count, $zero.Count, ($all | Measure-Object Cursors -Maximum).Maximum
    "panels x variable states executed: $($all.Count) ($(@($all | ForEach-Object { $_.Dashboard + '|' + $_.Panel } | Select-Object -Unique).Count) panels); rule breaches: $($rules.Count)"
    foreach ($x in $rules) { "RULE  $x" }
    foreach ($x in $failures) { "FAIL  $($x.Dashboard) / $($x.Panel) [$($x.State)]: $($x.Error)" }
    if ($ListZeroRow) { foreach ($x in ($zero | ForEach-Object { "$($_.Dashboard) / $($_.Panel)" } | Select-Object -Unique)) { "ZERO  $x" } }
}
finally {
    if ($Local -and $store) { Close-MggStore -Store $store }
    if ($created) {
        try { $null = Invoke-RestMethod -Method Delete -Uri "$BaseUrl/api/datasources/uid/$DataSourceUid" -Headers $h; Write-Host "temporary data source $DataSourceUid deleted" }
        catch { Write-Host "COULD NOT DELETE the temporary data source $DataSourceUid : $($_.Exception.Message)" }
    }
}
exit ([Math]::Min(255, $failures.Count + $rules.Count))
