<#
.SYNOPSIS
Prints what every visual of a page definition should show, as one JSON document, computed straight from the definition against a store (read-only).

.DESCRIPTION
The independent side of "every visual is its own test" (docs\page-definition.md): a tile's value with unit and outcome (value, empty, multi-unit), a table's rows in order
(listed columns, with the state keywords), a chart's rows or points, a strip's parts, a verdict's sentence and state, and the rail rows. It reads whole views and computes in
PowerShell; it shares no code with the Grafana generator (tools\New-MggGrafanaDashboards.ps1), so a generator's test can compare the two. Meanings the format leaves open
are listed at the top of tools\lib\PageDefEvaluate.ps1 and in docs\page-definition.md section 9.

-FilterState: a hashtable or a JSON text, dimension -> list of keys, for example '{"Licence":["<SkuId>"]}'; empty means nothing chosen. Only the dimensions a page lists are applied to it.

.EXAMPLE
pwsh -NoProfile -File tools\Get-MggPageValues.ps1 -PagesPath reports\licences\licences.pages.psd1 -StorePath demo\mgg-demo.db -Page runway -VisualId 4.1

Exit: 0, 2 bad arguments, 3 the definition is not valid (the errors are printed), 4 the definition waits for views that are not in the store.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$PagesPath,
    [Parameter(Mandatory)][string]$StorePath,
    $FilterState = @{},
    [string]$Page,
    [string]$VisualId,
    [int]$RowLimit = 50,
    [switch]$SkipValidation,
    [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite')
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'lib\PageDefValidate.ps1')
. (Join-Path $PSScriptRoot 'lib\PageDefEvaluate.ps1')
if (-not (Test-Path -LiteralPath $PagesPath) -or -not (Test-Path -LiteralPath $StorePath)) { Write-Error 'pages file or store not found' -ErrorAction Continue; exit 2 }
if ($FilterState -is [string]) { $FilterState = if ($FilterState.Trim()) { $FilterState | ConvertFrom-Json -AsHashtable } else { @{} } }
try { $def = Read-PdDefinitionFile $PagesPath } catch { [Console]::Error.WriteLine($_.Exception.Message); exit 3 }
$store = Open-MggStore -Path (Resolve-Path -LiteralPath $StorePath).ProviderPath -DriverPath $DriverPath -ReadOnly
try {
    if (-not $SkipValidation) {
        $facts = Get-PdFacts -Store $store -Definition $def
        $w = Resolve-PdWaiting $def $facts
        if ($w.Waiting) { [Console]::Error.WriteLine("WAITING $($w.Message)"); exit 4 }
        $def = $w.Definition
        $errors = @(Test-PdDefinition $def $facts (Split-Path -Parent (Resolve-Path -LiteralPath $PagesPath).ProviderPath))
        if ($errors.Count) { $errors | ForEach-Object { [Console]::Error.WriteLine($_) }; exit 3 }
    }
    Get-PdeValues -Def $def -Store $store -State $FilterState -Page $Page -VisualId $VisualId -RowLimit $RowLimit | ConvertTo-Json -Depth 20
}
finally { Close-MggStore -Store $store }
