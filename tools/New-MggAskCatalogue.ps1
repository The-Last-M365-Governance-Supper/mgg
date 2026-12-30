<#
.SYNOPSIS
Writes src\ask\catalogue.json: the view catalogue the ask server (src\Start-MggAskServer.ps1) offers, made from the packs' own SQL files and a store that has every pack installed.

.DESCRIPTION
For every view named in reports\<pack>\views.sql (and every contract view listed in src\ask\curated.json) the catalogue holds: the pack, the kind, a one-line purpose, and the columns.
  purpose   the first sentence of the comment lines directly above the view's DROP VIEW statement in views.sql ("" when the author wrote none: the server then says so)
  columns   the columns of the view as the store has them (a store built by tools\New-MggDemoStore.ps1, or any store with the packs installed), each with the note the author wrote
            after it on the same line of the view ("AS Col, -- note"), when there is one
Nothing is invented: a purpose or a note that is not in the SQL file is absent. The curated file adds only what the SQL cannot say (contract views, which columns are labels, which figures must not be added up).
tests\Test-AskServer.ps1 compares this file with the views of a freshly installed store and with the SQL files, so it cannot drift: run this tool again after a change to a pack's views, and commit the result.

-Check writes nothing: it exits 1 when the committed file differs from what would be written now.
READS the store read-only. No network. WRITES only src\ask\catalogue.json (or -Output).
Exit: 0 written / current, 1 -Check found a difference, 2 bad arguments.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ConfigPath, [string]$Output, [switch]$Check)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
if (-not $Output) { $Output = Join-Path $repo 'src\ask\catalogue.json' }

Import-Module (Join-Path $repo 'src\lib\Mgg.Store.psm1') -DisableNameChecking -Global
Import-Module (Join-Path $repo 'src\lib\Mgg.Ask.psm1') -DisableNameChecking -Force
. (Join-Path $PSScriptRoot 'lib\AskCatalogue.ps1')
$cfg = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText((Resolve-Path -LiteralPath $ConfigPath).ProviderPath))
$configDir = Split-Path -Parent (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
$sc = Resolve-MggStoreConfig -Config $cfg -ConfigDir $configDir -RepoDir $repo
Use-MggStoreProvider -StoreConfig $sc
$openArgs = Get-MggStoreOpenArgs $sc
$store = Open-MggStore @openArgs -ReadOnly
try {
    $cat = New-MggAskCatalogue -Store $store -RepoDir $repo
} finally { Close-MggStore -Store $store }
$json = ($cat | ConvertTo-Json -Depth 8) + "`n"
if ($Check) {
    $have = if (Test-Path -LiteralPath $Output) { [IO.File]::ReadAllText($Output) } else { '' }
    if ($have.Replace("`r`n", "`n") -ne $json.Replace("`r`n", "`n")) { [Console]::Error.WriteLine("catalogue differs from the views: run tools\New-MggAskCatalogue.ps1 -ConfigPath <store config>"); exit 1 }
    Write-Output "catalogue current: $($cat.views.Count) views"
    exit 0
}
$null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Output)
[IO.File]::WriteAllText($Output, $json, [Text.UTF8Encoding]::new($false))
$noPurpose = @($cat.views | Where-Object { -not $_.purpose }).Count
Write-Output "wrote $Output : $($cat.views.Count) views, $noPurpose without a purpose line in the SQL comments"
exit 0
