# Mgg.PackDashboards.ps1 - THE rule for "the dashboards of a pack". Dot-sourced by every tool, test and the console that lists, exports, imports or checks dashboards.
#
# A pack ships Grafana dashboards in one of two folders:
#   reports\<pack>\grafana            hand-made JSON
#   reports\<pack>\grafana-generated  JSON generated from the pack's page definition (tools\New-MggGrafanaDashboards.ps1)
# The dashboards of a pack are the JSON of exactly ONE of them, never both (two sets answer the same question with different numbers):
#   * the hand-made folder holds dashboards            -> the hand-made set (also when a generated folder exists: the pack is not switched yet);
#   * no hand-made dashboards, the generated folder does -> the generated set (the pack is switched);
#   * neither                                           -> the pack has no dashboards.
# "Switched" is declared by data, with no extra file: the hand-made folder is gone (or holds no *.json). Switching a pack = removing its grafana folder.
# While both folders exist (the transition) the hand-made set wins and .Note says so; every tool prints that note.
Set-StrictMode -Off

function Get-MggPackDashboardSet {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$PackPath)
    $pack = Split-Path -Leaf $PackPath.TrimEnd('\', '/')
    $hand = Join-Path $PackPath 'grafana'
    $gen = Join-Path $PackPath 'grafana-generated'
    $h = @(if (Test-Path -LiteralPath $hand -PathType Container) { Get-ChildItem -LiteralPath $hand -Filter *.json -File | Sort-Object Name })
    $g = @(if (Test-Path -LiteralPath $gen -PathType Container) { Get-ChildItem -LiteralPath $gen -Filter *.json -File | Sort-Object Name })
    $source = 'none'; $folder = $null; $files = @(); $note = $null
    if ($h.Count) {
        $source = 'grafana'; $folder = $hand; $files = $h
        if ($g.Count) { $note = "pack '$pack': both grafana and grafana-generated exist; the hand-made set (grafana, $($h.Count) dashboards) is used and grafana-generated ($($g.Count)) is ignored until the hand-made folder is removed (that switches the pack)" }
    }
    elseif ($g.Count) { $source = 'grafana-generated'; $folder = $gen; $files = $g }
    [pscustomobject]@{ Pack = $pack; Source = $source; Folder = $folder; Files = $files; Note = $note }
}

# One set per pack folder of $ReportsPath that has dashboards; -Report limits to the named packs. Notes of packs in transition are written with Write-Host unless -Quiet.
function Get-MggDashboardSets {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ReportsPath, [string[]]$Report, [switch]$Quiet)
    $r = @(foreach ($d in @(Get-ChildItem -LiteralPath $ReportsPath -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
        if ($Report -and $d.Name -notin $Report) { continue }
        $s = Get-MggPackDashboardSet -PackPath $d.FullName
        if ($s.Source -ne 'none') { $s }
    })
    if (-not $Quiet) { foreach ($s in $r) { if ($s.Note) { Write-Host "NOTE  $($s.Note)" } } }
    $r
}

# The files of all sets, in pack then name order (what a glob of reports\*\grafana\*.json used to be).
function Get-MggPackDashboardFiles {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ReportsPath, [string[]]$Report, [switch]$Quiet)
    foreach ($s in @(Get-MggDashboardSets -ReportsPath $ReportsPath -Report $Report -Quiet:$Quiet)) { $s.Files }
}
