<#
.SYNOPSIS  Tests of the generated Grafana pages of the identity pack (reports\identity\grafana-generated\*.json, made from reports\identity\identity.pages.psd1): the pages of the definition exist as dashboards with the uids of the pack,
           "Data as of" holds on every page, every panel and variable query runs on a demo store in every state of its variables, no query names a view twice, and what the pack must show holds: the figures that must agree
           (the Sums and Equal entries of tests\pages\identity.checks.psd1, read with tests\pages\CHECKS.md), the two rules of that file, and no stale entry in it or in tests\pages\identity.expected.psd1.
           The hand-made pages of this pack are gone (the pack is switched); what this suite used to prove about them is proved here about the generated ones. What the pages say when a feed is missing: tests\Test-PlainFiguresHold.ps1 and tests\Test-GeneratedPagesNotCollected.ps1.
READS:  reports\identity\identity.pages.psd1, reports\identity\grafana-generated\*.json, tests\pages\identity.*.psd1, tests\PackPages.ps1, tests\PageFigures.ps1, tools\New-MggDemoStore.ps1 (a demo store, invented data, in a temp folder, or -DemoDb), the SQLite driver in lib\sqlite.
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
# M1 (direct checks the demo store cannot show by a moving figure): a soft feed of a rule (reports\identity\rule-feeds.txt, ~feed) that is never attempted or failed leaves the rule Partial, the figure stays and the tile carries "partial · ";
# a hard feed leaves the rule not evaluated and the tile says its words, without the mark; a rule that has no soft feed (IAL.8) never carries it. The tiles are the rules of the soft feed exo-mailboxes.
$extra = {
    param($Db, $Driver, $Tmp, $Root)
    $dash = [IO.File]::ReadAllText((Join-Path $Root 'reports\identity\grafana-generated\identity-actions.json')) | ConvertFrom-Json -Depth 100
    $soft = 'IAL.6', 'IAL.7', 'IAL.10', 'IAL.11', 'IAL.13'
    $full = @{}; foreach ($id in $soft + 'IAL.8') { $full[$id] = Get-PpShown $dash $id $Db $Db $Driver }
    Check 'M1 identity: on the full store the five soft-feed tiles and IAL.8 carry no partial mark' (@($full.Values | Where-Object { $_.Title -match '^[^\w]*partial' }).Count -eq 0)
    foreach ($state in 'NeverAttempted', 'Failed') {
        $st = New-PpMissingFeedStore $Db 'exo-mailboxes' $state @('identity', 'home') $Tmp $Root $Driver
        $shown = @{}; foreach ($id in $soft + 'IAL.8') { $shown[$id] = Get-PpShown $dash $id $st $Db $Driver }
        $marked = @($soft | Where-Object { $shown[$_].Title -match '^[^\w]*partial\s*·' })
        Check "M2 identity: exo-mailboxes $state - the five tiles of the rules that read it softly (IAL.6, IAL.7, IAL.10, IAL.11, IAL.13) carry 'partial · ' in the title" ($marked.Count -eq 5) "marked: $($marked -join ', ')"
        Check "M3 identity: exo-mailboxes $state - and keep the figure of the full store" (@($soft | Where-Object { $shown[$_].Value -cne $full[$_].Value }).Count -eq 0) (($soft | ForEach-Object { "$_ $($shown[$_].Value) vs $($full[$_].Value)" }) -join '; ')
        Check "M4 identity: exo-mailboxes $state - IAL.8 (no soft feed) carries no mark" ($shown['IAL.8'].Title -notmatch 'partial')
    }
    $st = New-PpMissingFeedStore $Db 'graph-users' 'NeverAttempted' @('identity', 'home') $Tmp $Root $Driver
    $words = @($soft | Where-Object { $s = Get-PpShown $dash $_ $st $Db $Driver; $s.Value -cmatch '^[A-Za-z ]+$' -and $s.Title -notmatch 'partial' })
    Check 'M5 identity: graph-users never attempted - a rule that is not evaluated keeps saying its words and carries no mark (five tiles)' ($words.Count -eq 5) "words without mark: $($words -join ', ')"
}
exit (Invoke-PackPageSuite -Pack 'identity' -Root $root -DriverPath $DriverPath -DemoDb $DemoDb -Overview 'mggp_identity_overview' -Actions 'mggp_identity_actions' -MinPages 17 -Extra $extra `
    -Forbidden '(?i)\b(PhoneNumber|PhoneType|EmailAddress|DeviceName|MethodId)\b|\bEntra_UserAuthMethod(_Current)?\b|\bDetail\s*FROM\s+Entra_' -ForbiddenSays 'the privacy rule: no panel or variable query names a phone, address, device or method-object column, or the method table itself')
