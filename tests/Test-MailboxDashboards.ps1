<#
.SYNOPSIS  Tests of the generated Grafana pages of the mailboxes pack (reports\mailboxes\grafana-generated\*.json, made from reports\mailboxes\mailboxes.pages.psd1): the pages of the definition exist as dashboards with the uids of the pack,
           "Data as of" holds on every page, every panel and variable query runs on a demo store in every state of its variables, no query names a view twice, and what the pack must show holds: the figures that must agree
           (the Sums and Equal entries of tests\pages\mailboxes.checks.psd1, read with tests\pages\CHECKS.md), the two rules of that file, and no stale entry in it or in tests\pages\mailboxes.expected.psd1.
           The hand-made pages of this pack are gone (the pack is switched); what this suite used to prove about them is proved here about the generated ones. What the pages say when a feed is missing: tests\Test-PlainFiguresHold.ps1 and tests\Test-GeneratedPagesNotCollected.ps1.
READS:  reports\mailboxes\mailboxes.pages.psd1, reports\mailboxes\grafana-generated\*.json, tests\pages\mailboxes.*.psd1, tests\PackPages.ps1, tests\PageFigures.ps1, tools\New-MggDemoStore.ps1 (a demo store, invented data, in a temp folder, or -DemoDb), the SQLite driver in lib\sqlite.
WRITES: a temporary demo store under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\. No Grafana, no network, no tenant.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
# mgg-test-timeout-minutes: 45
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'PageFigures.ps1')
. (Join-Path $PSScriptRoot 'PackPages.ps1')
# M1 (direct check; a zero equals a zero on both stores): on the page "Shared without delegate" the tile "And show no use" (SD.2) is part of "Shared, nobody can open" (SD.1) and must say words wherever its parent does:
# the folder feed never attempted or failed. Also the marks of the two visuals that rest softly on graph-users (WO.4 a tile, SU.6 a table).
$extra = {
    param($Db, $Driver, $Tmp, $Root)
    $dir = Join-Path $Root 'reports\mailboxes\grafana-generated'
    $sd = [IO.File]::ReadAllText((Join-Path $dir 'mailboxes-shared-no-delegate.json')) | ConvertFrom-Json -Depth 100
    $acc = [IO.File]::ReadAllText((Join-Path $dir 'mailboxes-access.json')) | ConvertFrom-Json -Depth 100
    $unu = [IO.File]::ReadAllText((Join-Path $dir 'mailboxes-unused.json')) | ConvertFrom-Json -Depth 100
    $fullSd2 = Get-PpShown $sd 'SD.2' $Db $Db $Driver
    Check 'M1 mailboxes: on the full store SD.2 shows a figure' ($fullSd2.Value -match '^\d+$') "$($fullSd2.Value)"
    foreach ($state in 'NeverAttempted', 'Failed') {
        $st = New-PpMissingFeedStore $Db 'exo-mailbox-folder-permissions' $state @('mailboxes', 'home') $Tmp $Root $Driver
        $p = Get-PpShown $sd 'SD.1' $st $Db $Driver; $c = Get-PpShown $sd 'SD.2' $st $Db $Driver
        Check "M2 mailboxes: exo-mailbox-folder-permissions $state - the parent tile (SD.1) says words" ($p.Value -cmatch '^[A-Za-z ]+$') "$($p.Value)"
        Check "M3 mailboxes: exo-mailbox-folder-permissions $state - and so does the tile beside it (SD.2), not a plain 0" ($c.Value -cmatch '^[A-Za-z ]+$') "$($c.Value)"
        $st2 = New-PpMissingFeedStore $Db 'graph-users' $state @('mailboxes', 'home') $Tmp $Root $Driver
        $w = Get-PpShown $acc 'WO.4' $st2 $Db $Driver; $u = Get-PpShown $unu 'SU.6' $st2 $Db $Driver
        Check "M4 mailboxes: graph-users $state - WO.4 keeps a figure and starts its title with 'partial · '" ($w.Title -match '^[^\w]*partial\s*·' -and $w.Value -match '^\d+$') "$($w.Title) / $($w.Value)"
        Check "M5 mailboxes: graph-users $state - SU.6 keeps its rows and ends its title with 'partly collected'" ($u.Title -match 'partly collected\s*$' -and $u.Rows -gt 0) "$($u.Title) / $($u.Rows)"
    }
}
exit (Invoke-PackPageSuite -Pack 'mailboxes' -Root $root -DriverPath $DriverPath -DemoDb $DemoDb -Overview 'mggp_mailboxes_overview' -Actions 'mggp_mailboxes_actions' -MinPages 21 -Extra $extra)