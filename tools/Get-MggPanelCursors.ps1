<#
.SYNOPSIS  How many cursors does each dashboard panel query open, and which views cost the most. The number the plugin's SQLite limits (1000 per statement), see tools\lib\ViewDepth.ps1.

.DESCRIPTION
For every panel of every shipped dashboard, under every variable state (variables expanded to all values, one value, a pair ...), the statement is explained with the engine's own driver (SQLite 3.46.1) and the
cursors of the FINAL PLAN are counted: the opcodes OpenRead, OpenWrite, OpenEphemeral, OpenAutoindex, OpenPseudo and SorterOpen. The highest count over the states is the panel's count. The plugin's SQLite
counts while it expands views and CTEs (every reference to a CTE is expanded again), so the number at parse time can be HIGHER than the final plan: this tool is an estimate from below, and the budget
(MaxPanelCursors) leaves at least three times headroom to the limit.
Also prints the heaviest views (SELECT * FROM <view> explained alone).

.EXAMPLE
pwsh -NoProfile -File tools\Get-MggPanelCursors.ps1 -Database C:\mgg\demo\mgg-demo.db -Top 20

Exit: 0; 1 when a panel is over the budget; 2 for bad arguments.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Database, [int]$Top = 20, [string]$Report, [string]$ReportsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports'), [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite'))
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -DisableNameChecking
. (Join-Path $PSScriptRoot 'lib\GrafanaInterpolation.ps1')
. (Join-Path $root 'src\lib\Mgg.PackDashboards.ps1')
. (Join-Path $PSScriptRoot 'lib\ViewDepth.ps1')
if (-not (Test-Path -LiteralPath $Database -PathType Leaf)) { [Console]::Error.WriteLine("store not found: $Database"); exit 2 }
$store = Open-MggStore -Path $Database -DriverPath $DriverPath -ReadOnly
try {
    $sqliteVersion = @(Invoke-MggQuery -Store $store -Sql 'SELECT sqlite_version() AS v')[0].v
    $panels = [System.Collections.Generic.List[object]]::new()
    $now = [DateTimeOffset]::UtcNow
    $files = @(Get-MggPackDashboardFiles -ReportsPath $ReportsPath -Quiet)
    if ($Report) { $files = @($files | Where-Object { $_.Directory.Parent.Name -eq $Report }) }
    foreach ($f in $files) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        $from = $now.AddDays(-30).ToUnixTimeMilliseconds(); $to = $now.ToUnixTimeMilliseconds()
        $rowsOf = { param($sql) try { @(Invoke-MggQuery -Store $store -Sql $sql) } catch { @() } }
        $best = @{}
        foreach ($st in @(Get-GfStates $d $rowsOf @{} $from $to)) {
            foreach ($p in @(Get-GfFlatPanels $d.panels)) {
                foreach ($t in @($p.targets)) {
                    if (-not $t -or -not $t.rawQueryText) { continue }
                    $sql = Expand-GfQuery ([string]$t.rawQueryText) $st.Values $from $to
                    if ($sql -match '\$\{|\$\w') { continue }
                    $n = Get-MggCursorCount -Store $store -Sql $sql
                    $k = "$($f.Name) / $($p.title)"
                    if (-not $best.ContainsKey($k) -or $n -gt $best[$k].Cursors) { $best[$k] = [pscustomobject]@{ Panel = $k; Cursors = $n; State = $st.Name; Chars = $sql.Length } }
                }
            }
        }
        foreach ($v in $best.Values) { $panels.Add($v) }
    }
    $views = @(Invoke-MggQuery -Store $store -Sql "SELECT name FROM sqlite_master WHERE type = 'view' ORDER BY name" | ForEach-Object {
        [pscustomobject]@{ View = $_.name; Cursors = (Get-MggCursorCount -Store $store -Sql ('SELECT * FROM "' + $_.name + '"')) } })
} finally { Close-MggStore -Store $store }
Write-Host "SQLite $sqliteVersion (the engine's driver); cursors in the final plan; budget per panel query: $script:MaxPanelCursors; the plugin's SQLite stops at 1000 while it expands, which can count more than the final plan"
Write-Host ''; Write-Host "The $Top panels with the most cursors (of $($panels.Count)):"
$panels | Sort-Object Cursors -Descending | Select-Object -First $Top | Format-Table Cursors, State, Panel -AutoSize | Out-String -Width 250 | Write-Host
Write-Host "The $Top views with the most cursors (of $($views.Count)):"
$views | Sort-Object Cursors -Descending | Select-Object -First $Top | Format-Table Cursors, View -AutoSize | Out-String -Width 250 | Write-Host
$over = @($panels | Where-Object { $_.Cursors -gt $script:MaxPanelCursors })
$max = ($panels | Measure-Object Cursors -Maximum).Maximum
Write-Host ("real maximum: {0} cursors; {1} panel(s) over the budget of {2}" -f $max, $over.Count, $script:MaxPanelCursors)
foreach ($o in $over) { Write-Host "  OVER  $($o.Cursors)  $($o.Panel)" }
exit ([int]($over.Count -gt 0))
