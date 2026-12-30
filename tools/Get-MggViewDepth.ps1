<#
.SYNOPSIS  For every view of a store (or only those the dashboards read): how many levels of VIEWS lie beneath it before a table is reached. A kept table or a landing table is level 0.

.DESCRIPTION
Grafana's SQLite plugin has a lower limit on nested views/subqueries than the engine's driver ("VIEWs and/or subqueries nested too deep"). The rule of the dashboard tests: a view that a panel
reads directly is at most $MaxViewDepth levels above a table (tools\lib\ViewDepth.ps1, the constant is there; its comment says where the number comes from). This tool prints the deepest views and which panels read them.
The children of a view are the objects named after FROM or JOIN in its text that are views or tables of the store (a name defined by a WITH inside the view is not one).

.EXAMPLE
pwsh -NoProfile -File tools\Get-MggViewDepth.ps1 -Database C:\mgg\demo\mgg-demo.db -Top 20
pwsh -NoProfile -File tools\Get-MggViewDepth.ps1 -Database C:\mgg\demo\mgg-demo.db -DashboardsOnly

Exit: 0; 1 when a dashboard reads a view deeper than the limit (with -DashboardsOnly); 2 for bad arguments.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Database, [int]$Top = 20, [switch]$DashboardsOnly, [string]$ReportsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports'), [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite'))
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -DisableNameChecking
. (Join-Path $PSScriptRoot 'lib\ViewDepth.ps1')
if (-not (Test-Path -LiteralPath $Database -PathType Leaf)) { [Console]::Error.WriteLine("store not found: $Database"); exit 2 }
$s = Open-MggStore -Path $Database -DriverPath $DriverPath -ReadOnly
try {
    $objs = @(Invoke-MggQuery -Store $s -Sql "SELECT name, type, sql FROM sqlite_master WHERE type IN ('table', 'view')")
} finally { Close-MggStore -Store $s }
$depth = Get-MggViewDepth -Objects $objs
$read = Get-MggDashboardViews -ReportsPath $ReportsPath -KnownObjects @($objs | ForEach-Object name)
$rows = foreach ($v in $objs | Where-Object type -eq 'view') {
    [pscustomobject]@{ View = $v.name; Depth = $depth[$v.name.ToLowerInvariant()]; ReadByDashboard = $read.ContainsKey($v.name.ToLowerInvariant()); Panels = $(if ($read.ContainsKey($v.name.ToLowerInvariant())) { ($read[$v.name.ToLowerInvariant()] | Select-Object -First 3) -join '; ' } else { '' }) }
}
$list = if ($DashboardsOnly) { @($rows | Where-Object ReadByDashboard) } else { @($rows) }
$list | Sort-Object Depth -Descending | Select-Object -First $Top | Format-Table View, Depth, ReadByDashboard, Panels -AutoSize | Out-String -Width 250 | Write-Host
$bad = @($rows | Where-Object { $_.ReadByDashboard -and $_.Depth -gt $script:MaxViewDepth })
Write-Host ("limit: a view that a panel reads is at most {0} levels above a table; {1} dashboard view(s) are deeper" -f $script:MaxViewDepth, $bad.Count)
foreach ($b in $bad) { Write-Host ("  TOO DEEP  {0}  depth {1}  read by {2}" -f $b.View, $b.Depth, $b.Panels) }
exit ([int]($bad.Count -gt 0))
