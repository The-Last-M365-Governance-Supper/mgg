<#
.SYNOPSIS
Copies the pack dashboards into grafana\provisioning\dashboards\files\<pack>\ for Grafana file provisioning.

.DESCRIPTION
The dashboards of a pack are ONE set (src\lib\Mgg.PackDashboards.ps1): reports\<pack>\grafana-generated\ when the pack is switched (its hand-made grafana folder is gone),
otherwise reports\<pack>\grafana\; never both. Each pack's set is printed. They stay single-sourced there: nothing is hand-copied or edited. The copy differs from the source in one thing only:
the "Data source" variable (ds) is given a default, the provisioned data source of grafana\provisioning\datasources\mgg.yaml (uid mgg, name MGG), so the
dashboards open with data and nothing has to be selected. The target folder's *.json files are replaced on every run (the folder is git-ignored).
Nothing is sent to Grafana: no token, no network.

.EXAMPLE
pwsh -NoProfile -File tools\Export-MggDashboardsForProvisioning.ps1
pwsh -NoProfile -File tools\Export-MggDashboardsForProvisioning.ps1 -OutPath C:\grafana\conf\provisioning\dashboards\files -DataSourceUid mgg -DataSourceName MGG

Exit: 0 done, 2 bad arguments.
#>
[CmdletBinding()]
param(
    [string]$ReportsPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'reports'),
    [string]$OutPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'grafana\provisioning\dashboards\files'),
    [string]$DataSourceUid = 'mgg',
    [string]$DataSourceName = 'MGG',
    [string[]]$Report
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $ReportsPath)) { Write-Error "Reports folder not found: $ReportsPath" -ErrorAction Continue; exit 2 }
$null = New-Item -ItemType Directory -Force -Path $OutPath
$Report = @($Report | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$utf8 = [Text.UTF8Encoding]::new($false)
$n = 0
. (Join-Path $PSScriptRoot '..\src\lib\Mgg.PackDashboards.ps1')      # the rule: one set per pack (grafana-generated when switched, else grafana)
foreach ($set in @(Get-MggDashboardSets -ReportsPath $ReportsPath -Report $Report)) {
    $target = Join-Path $OutPath $set.Pack
    Write-Host ('{0,-12} {1} ({2} dashboards)' -f $set.Pack, $set.Source, @($set.Files).Count)
    $null = New-Item -ItemType Directory -Force -Path $target
    Get-ChildItem -LiteralPath $target -Filter *.json -File | Remove-Item -Force
    foreach ($f in $set.Files) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        foreach ($v in @($d.templating.list | Where-Object { $_.type -eq 'datasource' -and $_.name -eq 'ds' })) {
            $cur = [pscustomobject]@{ selected = $true; text = $DataSourceName; value = $DataSourceUid }
            $v | Add-Member -NotePropertyName current -NotePropertyValue $cur -Force
        }
        [IO.File]::WriteAllText((Join-Path $target $f.Name), ($d | ConvertTo-Json -Depth 100), $utf8)
        $n++
    }
}
"{0} dashboards written to {1} (data source default: {2} / uid {3})" -f $n, $OutPath, $DataSourceName, $DataSourceUid
