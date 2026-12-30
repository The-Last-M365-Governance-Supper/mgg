# Start-MggAskServer.ps1 - a local MCP server (Model Context Protocol over standard input/output) that lets an AI assistant ASK a store (docs\ask.md).
#
#   pwsh -NoProfile -File src\Start-MggAskServer.ps1 -ConfigPath config\mgg.json
#
# It is started BY the assistant's program (a generic MCP client configuration is in docs\ask.md), not by hand. Standard input: one JSON-RPC request per line; standard output:
# one response per line and nothing else; diagnostics go to standard error. No network listener of any kind. It never writes: the store is opened read-only, no tool takes SQL,
# a file path or a table name outside the catalogue, and no call goes to the tenant.
#
# PRIVACY: this program sends nothing anywhere. But whatever it returns is in the hands of the assistant the operator connected, which may be a cloud service: rows you ask for
# leave this machine if your assistant is hosted elsewhere. Settings (config `ask` object, all optional, defaults in docs\ask.md): enabled (default FALSE: the server refuses to start),
# packs, allowLandingTables, maxRows, maxBytes, hideColumns, maskPersons, log, allowPeopleRanking, priorityWeights, disableTools.
# Exit: 0 input ended; 2 configuration, store, catalogue, or ask.enabled is not true; 7 PowerShell too old.
[CmdletBinding()]
param([string]$ConfigPath)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
# nothing but protocol messages may reach standard output: no progress, warning or information records
$ProgressPreference = 'SilentlyContinue'; $WarningPreference = 'SilentlyContinue'; $InformationPreference = 'SilentlyContinue'; $VerbosePreference = 'SilentlyContinue'

$repo = Split-Path -Parent $PSScriptRoot
function Stop-Ask([int]$Code, [string]$Message) { [Console]::Error.WriteLine('mgg-ask: ' + $Message); exit $Code }

$store = $null
try {
    if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { Stop-Ask 2 "config file not found: $ConfigPath" }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $configDir = Split-Path -Parent $ConfigPath
    try { $config = ConvertFrom-MggJsonText -AsHashtable -Text ([IO.File]::ReadAllText($ConfigPath)) } catch { Stop-Ask 2 "config file is not valid JSON: $($_.Exception.Message)" }
    if ($config -isnot [System.Collections.IDictionary]) { Stop-Ask 2 'config file is not a JSON object' }
    $paths = if ($config['paths'] -is [System.Collections.IDictionary]) { $config['paths'] } else { @{} }
    $logDir = if ($paths['logs']) { $(if ([IO.Path]::IsPathRooted([string]$paths['logs'])) { [string]$paths['logs'] } else { Join-Path $configDir ([string]$paths['logs']) }) } else { Join-Path $repo 'logs' }

    foreach ($m in 'Mgg.Store', 'Mgg.Mcp', 'Mgg.Ask') {
        try { Import-Module (Join-Path $PSScriptRoot "lib\$m.psm1") -DisableNameChecking -Global } catch { Stop-Ask 2 "module $m could not be loaded: $($_.Exception.Message)" }
    }
    try { $settings = Get-MggAskSettings -Config $config -ConfigDir $configDir -LogDir $logDir } catch { Stop-Ask 2 $_.Exception.Message }
    if (-not $settings.Enabled) { Stop-Ask 2 'the ask server is switched off: set "ask": { "enabled": true } in the config to start it (docs\ask.md, "Privacy"). Nothing was opened.' }

    try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $openArgs = Get-MggStoreOpenArgs $sc }
    catch { Stop-Ask 2 $_.Exception.Message }
    if (-not (Get-Command Get-MggViewRows -ErrorAction SilentlyContinue)) { Stop-Ask 2 'the store provider does not offer Get-MggViewRows' }
    try { $store = Open-MggStore @openArgs -ReadOnly } catch { Stop-Ask 2 "the store could not be opened read-only: $($_.Exception.Message)" }

    $demo = ($config['demo'] -eq $true)
    try { if (Get-MggMeta -Store $store -Key 'DemoMarker') { $demo = $true } } catch { }
    $diag = { param($Text) [Console]::Error.WriteLine('mgg-ask: ' + $Text) }
    try { $ctx = New-MggAskSession -Store $store -Settings $settings -RepoDir $repo -Demo $demo -Diagnostic $diag }
    catch { Stop-Ask 2 $_.Exception.Message }
    $server = New-MggAskServer -Ctx $ctx
    [Console]::Error.WriteLine("mgg-ask: ready (read-only store, $($ctx.Views.Count) views offered, demo=$demo). Standard input: JSON-RPC lines.")

    $in = [Console]::OpenStandardInput(); $out = [Console]::OpenStandardOutput()
    Start-MggMcpStdio -Server $server -In $in -Out $out -Diagnostic $diag
}
catch { [Console]::Error.WriteLine('mgg-ask: failed: ' + $_.Exception.Message); exit 1 }
finally { if ($store) { Close-MggStore -Store $store } }
exit 0
