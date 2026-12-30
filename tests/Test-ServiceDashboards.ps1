<#
.SYNOPSIS  Tests of the generated Grafana pages of the service pack (reports\service\grafana-generated\*.json, made from reports\service\service.pages.psd1): the pages of the definition exist as dashboards with the uids of the pack,
           "Data as of" holds on every page, every panel and variable query runs on a demo store in every state of its variables, no query names a view twice, and what the pack must show holds: the figures that must agree
           (the Sums and Equal entries of tests\pages\service.checks.psd1, read with tests\pages\CHECKS.md), the two rules of that file, and no stale entry in it or in tests\pages\service.expected.psd1.
           The hand-made pages of this pack are gone (the pack is switched); what this suite used to prove about them is proved here about the generated ones. What the pages say when a feed is missing: tests\Test-PlainFiguresHold.ps1 and tests\Test-GeneratedPagesNotCollected.ps1.
READS:  reports\service\service.pages.psd1, reports\service\grafana-generated\*.json, tests\pages\service.*.psd1, tests\PackPages.ps1, tests\PageFigures.ps1, tools\New-MggDemoStore.ps1 (a demo store, invented data, in a temp folder, or -DemoDb), the SQLite driver in lib\sqlite.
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
exit (Invoke-PackPageSuite -Pack 'service' -Root $root -DriverPath $DriverPath -DemoDb $DemoDb -Overview 'mggp_service_services' -Actions 'mggp_service_actions' -MinPages 12)