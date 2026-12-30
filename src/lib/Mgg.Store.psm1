# Mgg.Store.psm1 - the store seam (DESIGN.md section 4a). The engine imports this module and nothing else of the store.
# It holds no SQL and no driver: every store function the engine calls is forwarded to the ACTIVE PROVIDER, a module that exports the names of
# Mgg.StoreContract.psd1. The built-in provider is SQLite (providers\Mgg.Store.Sqlite.psm1) and is used when the config names none; a provider named
# in the config (`store.provider`, `store.providerPath`) is a module the operator chose to load, like a publisher (docs\security-assessment.md, section 6).
# The functions that need no store at all (text forms of index lists, contract column lists, ...) come from Mgg.StoreCommon.psm1.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:CommonPath = Join-Path $PSScriptRoot 'Mgg.StoreCommon.psm1'
$script:BuiltIn = @{ sqlite = (Join-Path $PSScriptRoot 'providers\Mgg.Store.Sqlite.psm1') }
$script:Contract = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Mgg.StoreContract.psd1')
$script:Required = [string[]]@($script:Contract.Required.Values | ForEach-Object { $_ })
$script:Optional = [string[]]@($script:Contract.Optional)
$script:Neutral  = [string[]]@($script:Contract.Neutral)
$script:ConfigKeys = @('provider', 'providerPath', 'settings')
# module names of the engine: a provider file may not take one (the engine's own modules are never replaced by a provider)
$script:EngineModules = @('Mgg.Store', 'Mgg.StoreCommon', 'Mgg.Http', 'Mgg.Exo', 'Mgg.Collector', 'Mgg.Materialize', 'Mgg.Export', 'Mgg.Publish')
$script:Active = $null          # @{ Name; Path; BuiltIn; Module; Commands }

Import-Module $script:CommonPath -DisableNameChecking -Scope Local
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking -Scope Local

# ---------------------------------------------------------------- the provider

function Import-MggStoreProviderModule {
    # Loaded inside a function and with -Scope Local, and called through its module object: its functions are never visible to the engine and
    # cannot shadow it (the same rule as for a publisher module).
    param([string]$Path)
    Import-Module -Name $Path -PassThru -Force -Scope Local -DisableNameChecking -ErrorAction Stop -ArgumentList @{ CommonPath = $script:CommonPath; LibDir = $PSScriptRoot }
}

function Get-MggStoreContract {
    # The contract: @{ Version; Required = <group -> names>; Optional; Neutral } (a copy).
    [CmdletBinding()]
    param()
    $req = [ordered]@{}
    foreach ($k in ($script:Contract.Required.Keys | Sort-Object)) { $req[$k] = [string[]]@($script:Contract.Required[$k]) }
    [ordered]@{ Version = [int]$script:Contract.Version; Required = $req; Optional = $script:Optional; Neutral = $script:Neutral }
}

function Test-MggStoreProviderModule {
    # The contract names a module does not export (empty = complete). -Module: a module object (Import-Module -PassThru).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Module)
    @($script:Required | Where-Object { -not $Module.ExportedFunctions.ContainsKey($_) })
}

function Use-MggStoreProvider {
    # Makes a provider the active one. -StoreConfig: what Resolve-MggStoreConfig returned. -Path: a provider module file (tests, tools).
    # Throws a message that names the provider and what is wrong; the runner turns it into exit 2.
    [CmdletBinding()]
    param([System.Collections.IDictionary]$StoreConfig, [string]$Path, [string]$Name)
    $builtIn = $false
    if ($StoreConfig) { $Path = [string]$StoreConfig.ProviderPath; $Name = [string]$StoreConfig.Provider; $builtIn = [bool]$StoreConfig.BuiltIn }
    if (-not $Path) { $Path = $script:BuiltIn['sqlite']; $Name = 'sqlite'; $builtIn = $true }
    if (-not $Name) { $Name = [IO.Path]::GetFileNameWithoutExtension($Path) }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "store provider '$Name': module not found: $Path" }
    if ([IO.Path]::GetExtension($Path) -ne '.psm1') { throw "store provider '$Name': $Path is not a .psm1 module" }
    $base = [IO.Path]::GetFileNameWithoutExtension($Path)
    if (-not $builtIn -and ($script:EngineModules -contains $base -or $base -eq 'Mgg.Store.Sqlite')) { throw "store provider '$Name': a provider module must not be named $base (that is a module of the engine)" }
    try { $mod = Import-MggStoreProviderModule -Path $Path }
    catch { throw "store provider '$Name' could not be loaded: $($_.Exception.Message)" }
    $missing = @(Test-MggStoreProviderModule -Module $mod)
    if ($missing.Count -gt 0) {
        $shown = ($missing | Select-Object -First 8) -join ', '
        throw "store provider '$Name' ($([IO.Path]::GetFileName($Path))) does not export $($missing.Count) function(s) of the store contract: $shown$(if ($missing.Count -gt 8) { ', ...' })"
    }
    $cmds = @{}
    foreach ($n in @($script:Required) + @($script:Optional)) { if ($mod.ExportedFunctions.ContainsKey($n)) { $cmds[$n] = $mod.ExportedFunctions[$n] } }
    $script:Active = @{ Name = $Name; Path = (Resolve-Path -LiteralPath $Path).ProviderPath; BuiltIn = $builtIn; Module = $mod; Commands = $cmds }
}

function Get-MggStoreProvider {
    # The active provider: @{ Name; Path; BuiltIn; Loaded }. Loaded = $false while the default has not been needed yet.
    [CmdletBinding()]
    param()
    if ($script:Active) { return [pscustomobject]@{ Name = $script:Active.Name; Path = $script:Active.Path; BuiltIn = $script:Active.BuiltIn; Loaded = $true } }
    [pscustomobject]@{ Name = 'sqlite'; Path = $script:BuiltIn['sqlite']; BuiltIn = $true; Loaded = $false }
}

function Reset-MggStoreProvider {
    # Back to the default (SQLite, loaded again at the next call). For tests.
    [CmdletBinding()]
    param()
    $script:Active = $null
}

function Get-MggStoreProviderCommand {
    param([string]$Name)
    if (-not $script:Active) { Use-MggStoreProvider }
    $c = $script:Active.Commands[$Name]
    if (-not $c) { throw "The store provider '$($script:Active.Name)' does not offer $Name." }
    $c
}

# ---------------------------------------------------------------- the config

function Resolve-MggStoreConfig {
    # Reads the store part of the config and says what to load and open. Loads nothing. Throws a message that starts with 'config:'.
    #   store.provider      a name; absent or 'sqlite' = the built-in SQLite provider
    #   store.providerPath  the module (.psm1) of another provider, relative to the config file's folder
    #   store.settings      an object, opaque to the engine, handed to the provider (never logged)
    #   database            the SQLite file (required for SQLite; a provider may use it, or not)
    # Returns @{ Provider; ProviderPath; BuiltIn; Settings; ConfigDir; Path; DriverPath }. Path is $null when the config has no `database`.
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Config, [Parameter(Mandatory)][string]$ConfigDir, [Parameter(Mandatory)][string]$RepoDir)
    $store = $Config['store']
    if ($null -eq $store) { $store = @{} }
    if ($store -isnot [System.Collections.IDictionary]) { throw "config: 'store' must be an object" }
    foreach ($k in @($store.Keys)) { if ($script:ConfigKeys -notcontains [string]$k) { throw "config: store has an unknown key '$k' (known: $($script:ConfigKeys -join ', '))" } }
    $name = if ($null -ne $store['provider']) { [string]$store['provider'] } else { 'sqlite' }
    if ($name -cnotmatch '^[a-z][a-z0-9-]*$') { throw "config: store.provider '$name' is not a provider name (lower case letters, digits, '-')" }
    $settings = $store['settings']
    if ($null -eq $settings) { $settings = @{} }
    if ($settings -isnot [System.Collections.IDictionary]) { throw "config: store.settings must be an object" }
    $pp = $store['providerPath']
    if ($null -ne $pp -and ($pp -isnot [string] -or [string]::IsNullOrWhiteSpace($pp))) { throw "config: store.providerPath must be the path of a .psm1 module" }
    if ($name -eq 'sqlite') {
        if ($pp) { throw "config: store.provider 'sqlite' is the built-in provider and takes no store.providerPath" }
        $module = $script:BuiltIn['sqlite']; $builtIn = $true
    } else {
        if (-not $pp) { throw "config: store.provider '$name' is not built in: set store.providerPath to its module (.psm1)" }
        $module = if ([IO.Path]::IsPathRooted($pp)) { [IO.Path]::GetFullPath($pp) } else { [IO.Path]::GetFullPath((Join-Path $ConfigDir $pp)) }
        $builtIn = $false
    }
    $db = $Config['database']
    $path = $null
    if ($db) { $path = if ([IO.Path]::IsPathRooted([string]$db)) { [IO.Path]::GetFullPath([string]$db) } else { [IO.Path]::GetFullPath((Join-Path $ConfigDir ([string]$db))) } }
    elseif ($name -eq 'sqlite') { throw "config: 'database' is missing" }
    $paths = if ($Config['paths'] -is [System.Collections.IDictionary]) { $Config['paths'] } else { @{} }
    $drv = $paths['driver']
    $driverDir = if ($drv) { if ([IO.Path]::IsPathRooted([string]$drv)) { [IO.Path]::GetFullPath([string]$drv) } else { [IO.Path]::GetFullPath((Join-Path $ConfigDir ([string]$drv))) } } else { Join-Path $RepoDir 'lib\sqlite' }
    @{ Provider = $name; ProviderPath = $module; BuiltIn = $builtIn; Settings = $settings; ConfigDir = $ConfigDir; Path = $path; DriverPath = $driverDir }
}

function Get-MggStoreOpenArgs {
    # The named arguments of Open-MggStore (and Lock-MggStore, Test-MggStoreLocked) for a resolved store config. Splat them: Open-MggStore @args.
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$StoreConfig)
    $a = @{ DriverPath = [string]$StoreConfig.DriverPath; Settings = $StoreConfig.Settings; ConfigDir = [string]$StoreConfig.ConfigDir }
    if ($StoreConfig.Path) { $a['Path'] = [string]$StoreConfig.Path }
    $a
}

# ---------------------------------------------------------------- forwarding

# One forwarding function per name of the contract, generated from the contract and the reference provider (tools\New-MggStoreForwarders.ps1):
# the body only forwards, the parameters are the provider's own, so binding, validation and errors are what they have always been.
. (Join-Path $PSScriptRoot 'Mgg.Store.Forwarders.ps1')

# ---------------------------------------------------------------- the demo marker

# A demo store carries a marker in its Meta table (key DemoMarker, value JSON {"demo":true,"builtUtc":...,"generator":...}); tools\New-MggDemoStore.ps1 is the only caller of
# Set-MggDemoMarker. There is no function that removes it, on purpose: a demo store never becomes a real one, you build a new store. It is read through the provider's
# Get-MggMeta, so every store dialect has it without a new interface member. Demo mode is on when the config says "demo": true OR the store carries the marker.
$script:DemoMarkerKey = 'DemoMarker'

function Get-MggDemoMarker {
    # Three outcomes, never two: the marker of a store as @{ Demo; BuiltUtc; Generator } (present), $null (the store has no marker: not a demo), or an EXCEPTION (could not tell:
    # the store cannot be read, the Meta table is not there, the marker text cannot be parsed, a driver or a type is missing). "Could not tell" is never "not a demo": a caller
    # that does not catch it stops, a caller that catches it must refuse to collect and say that the demo state is unknown (Invoke-Mgg.ps1: exit 7).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store)
    $v = Get-MggMeta -Store $Store -Key $script:DemoMarkerKey
    if ([string]::IsNullOrWhiteSpace([string]$v)) { return $null }
    try { $j = ([string]$v) | ConvertFrom-MggJsonText -AsHashtable }
    catch { throw "the demo marker of the store cannot be read: $($_.Exception.Message)" }
    if ($j -isnot [System.Collections.IDictionary]) { throw 'the demo marker of the store is not a JSON object' }
    if ($j['demo'] -ne $true) { return $null }
    @{ Demo = $true; BuiltUtc = [string]$j['builtUtc']; Generator = [string]$j['generator'] }
}

function Set-MggDemoMarker {
    # Writes the marker. Only the demo builder calls this.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Generator)
    $v = [ordered]@{ demo = $true; builtUtc = [datetime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture); generator = $Generator } | ConvertTo-Json -Compress
    Set-MggMeta -Store $Store -Key $script:DemoMarkerKey -Value $v
}

function Get-MggDemoSource {
    # Where demo mode comes from: 'config', 'store', 'both', or $null (not demo). -Marker: what Get-MggDemoMarker returned ($null for none).
    [CmdletBinding()]
    param([bool]$ConfigDemo, $Marker)
    if ($ConfigDemo -and $Marker) { 'both' } elseif ($ConfigDemo) { 'config' } elseif ($Marker) { 'store' } else { $null }
}

Export-ModuleMember -Function (@($script:Required) + @($script:Optional) + @($script:Neutral) + @(
    'Get-MggStoreContract', 'Test-MggStoreProviderModule', 'Use-MggStoreProvider', 'Get-MggStoreProvider', 'Reset-MggStoreProvider', 'Resolve-MggStoreConfig', 'Get-MggStoreOpenArgs', 'Get-MggDemoMarker', 'Set-MggDemoMarker', 'Get-MggDemoSource'))
