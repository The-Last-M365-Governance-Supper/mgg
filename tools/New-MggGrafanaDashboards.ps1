<#
.SYNOPSIS
PROTOTYPE (two pages): writes Grafana dashboards from a pack's page definition (reports\<pack>\<pack>.pages.psd1), one dashboard per page, into reports\<pack>\grafana-generated\.

.DESCRIPTION
Reads the definition as data (a file of any size; it is never run: tools\lib\PageDefValidate.ps1, Read-PdDefinitionFile), validates it (format; with -StorePath also the views, columns, topics and verdict keys against a store), and writes
<pack>-<topic>.json per page. The same input gives byte-identical files (no timestamp, stable ids, sorted keys of one fixed order). The hand-built dashboards in reports\<pack>\grafana
are not touched. The generator adds no content: sentences, states and numbers come from the engine's views at view time; colours, heights and the few fixed words come from
tools\lib\PageDefTheme.ps1; SQL comes from the dialect file tools\lib\PageDefSqlite.ps1 only. What it cannot draw it refuses, naming page and visual Id (exit 3).
What maps and what does not: docs\page-definition.md, last section.

.EXAMPLE
pwsh -NoProfile -File tools\New-MggGrafanaDashboards.ps1 -PagesPath reports\licences\licences.pages.psd1 -StorePath demo\mgg-demo.db

Several files of one pack: -PagesPath a.pages.psd1, b.pages.psd1 reads them as one definition (pages in the order of the files); a need, dimension or view table that two files define with different content stops the run (exit 3).

Exit: 0 written, 2 bad arguments, 3 the definition is not a data file, is invalid, a visual cannot be drawn, or (with -StorePath) a generated query names a column its view does not have (the messages are printed; nothing is written), 4 the definition waits for views that are not in the store (WaitsForViews; nothing is written). A page that waits for views is left out with a SKIPPED line.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$PagesPath,
    [string]$StorePath,
    [string]$OutPath,
    [int]$TableLimit = 50,
    [string]$DataSourceUid = 'mgg',
    [string]$DataSourceName = 'MGG',
    [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite')
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
foreach ($f in 'PageDefTheme', 'PageDefSqlite', 'PageDefValidate', 'PageDefGrafana') { . (Join-Path $PSScriptRoot "lib\$f.ps1") }
# powershell -File passes a list as one text with commas: a text that is no file is read as a list of files
$PagesPath = @(foreach ($pp in $PagesPath) { if ((Test-Path -LiteralPath $pp) -or $pp -notmatch ',') { $pp } else { $pp -split ',' | Where-Object { $_ } } })
foreach ($pp in $PagesPath) { if (-not (Test-Path -LiteralPath $pp)) { Write-Error "pages file not found: $pp" -ErrorAction Continue; exit 2 } }
try {
    $defs = @(foreach ($pp in $PagesPath) { Read-PdDefinitionFile $pp })
    if ($defs.Count -gt 1) {
        # several files of one pack are one definition; a need, dimension or view table that two files define with different content is an error, never a silent first-wins
        $j = Join-PdDefinitions $defs $PagesPath
        if ($j.Errors.Count) { $j.Errors | ForEach-Object { [Console]::Error.WriteLine("ERROR $_") }; exit 3 }
        $def = $j.Definition
    }
    else { $def = $defs[0] }
} catch { [Console]::Error.WriteLine("ERROR $($_.Exception.Message)"); exit 3 }
$facts = $null
if ($StorePath) {
    if (-not (Test-Path -LiteralPath $StorePath)) { Write-Error "store not found: $StorePath" -ErrorAction Continue; exit 2 }
    $store = Open-MggStore -Path (Resolve-Path -LiteralPath $StorePath).ProviderPath -DriverPath $DriverPath -ReadOnly
    try { $facts = Get-PdFacts -Store $store -Definition $def } finally { Close-MggStore -Store $store }
}
else { Write-Warning 'no -StorePath: only the format is checked, not the views, columns, topics and verdict keys' }
$base = Split-Path -Parent (Resolve-Path -LiteralPath $PagesPath[0]).ProviderPath
if ($facts) {
    $w = Resolve-PdWaiting $def $facts
    if ($w.Waiting) { [Console]::Error.WriteLine("WAITING $($w.Message)"); exit 4 }
    # a store whose kept Mgg_ViewBasis is older than the generator has no column Short: -RefreshKept rebuilds a kept table from the view text already installed and does not add a column
    if (@(Get-PdUsesBasis $def).Count -and $facts.Schema.ContainsKey($script:PdBasisTable) -and 'Short' -cnotin $facts.Schema[$script:PdBasisTable]) {
        [Console]::Error.WriteLine("ERROR $($script:PdBasisTable) has no column Short: this store's views are older than the generator (a refresh of the kept results, -RefreshKept, does not add a column). Reinstall the report packs (src\Install-MggReport.ps1 -Report <pack> for every pack, then home) and run the generator again."); exit 3
    }
    foreach ($m in $w.Skipped) { [Console]::Error.WriteLine("SKIPPED $m") }
    $def = $w.Definition
}
$errors = @(Test-PdDefinition $def $facts $base)
if ($errors.Count) { $errors | ForEach-Object { [Console]::Error.WriteLine("ERROR $_") }; exit 3 }
if (-not $OutPath) { $OutPath = Join-Path $base 'grafana-generated' }
try { $pack = New-PdgPack $def $TableLimit (Get-MggFooterText) $DataSourceUid $DataSourceName $base $facts }
catch { [Console]::Error.WriteLine("ERROR $($_.Exception.Message)"); exit 3 }
# with a store: every double-quoted name of every generated query must be a column of the view it is read from (SQLite would show a wrong name as text, not fail)
if ($facts) { $bad = @(Test-PdgPackIdentifiers $pack $facts); if ($bad.Count) { $bad | ForEach-Object { [Console]::Error.WriteLine("ERROR $_") }; exit 3 } }
foreach ($m in @($script:PdgNotes)) { [Console]::Error.WriteLine("NOTE $m") }
$null = New-Item -ItemType Directory -Force -Path $OutPath
$utf8 = [Text.UTF8Encoding]::new($false)
foreach ($old in @(Get-ChildItem -LiteralPath $OutPath -Filter *.json -File)) { Remove-Item -LiteralPath $old.FullName -Force }
foreach ($k in $pack.Keys) { [IO.File]::WriteAllText((Join-Path $OutPath $k), (($pack[$k] | ConvertTo-Json -Depth 40).Replace("`r`n", "`n") + "`n"), $utf8) }
"{0} dashboards written to {1}" -f $pack.Count, $OutPath