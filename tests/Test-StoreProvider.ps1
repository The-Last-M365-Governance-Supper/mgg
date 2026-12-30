<#
.SYNOPSIS  Tests of the store seam (DESIGN.md section 4a): the contract, the config, loading a provider from a path, the forwarding, and a run of
           the engine on an in-memory provider that proves the engine goes through the contract (zero SQLite calls).
READS:  src\lib\Mgg.Store.psm1, Mgg.StoreContract.psd1, Mgg.Store.Forwarders.ps1, Mgg.StoreCommon.psm1, providers\Mgg.Store.Sqlite.psm1, tools\New-MggStoreForwarders.ps1,
        src\Invoke-Mgg.ps1 and every other file of src\, collectors\, tools\, reports\, docs\ (read as text: the dialect-neutrality scan).
WRITES: a temporary deployment and test providers under $env:TEMP, removed at the end. Never config\, store\ or logs\. No network.
The SQLite driver is NOT needed (a check that loads the built-in provider only loads the module, it opens nothing). Plain pwsh, no Pester.
Exit code = number of failed checks.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$lib = Join-Path $root 'src\lib'
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
function Throws([scriptblock]$Script) { try { $null = & $Script; return $null } catch { return "$($_.Exception.Message)" } }

Import-Module (Join-Path $lib 'Mgg.Store.psm1') -Force -DisableNameChecking -Global
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-storeprov-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$utf8 = [Text.UTF8Encoding]::new($false)

try {
# ---------------------------------------------------------------- C: the contract
$contract = Get-MggStoreContract
$required = @($contract.Required.Values | ForEach-Object { $_ })
Check 'C1 the contract has a version and 99 required names in groups' ($contract.Version -eq 1 -and $required.Count -eq 99 -and $contract.Required.Count -ge 10) "$($required.Count)"
Check 'C1 no name is in two places (required, optional, neutral)' (@(@($required) + @($contract.Optional) + @($contract.Neutral) | Group-Object | Where-Object Count -gt 1).Count -eq 0)
# loaded in a scope of its own: its commands must not shadow the facade's in this script
$sqliteModule = & { Import-Module (Join-Path $lib 'providers\Mgg.Store.Sqlite.psm1') -PassThru -Force -Scope Local -DisableNameChecking -ArgumentList @{ CommonPath = (Join-Path $lib 'Mgg.StoreCommon.psm1') } }
Check 'C2 the built-in SQLite provider exports every required name' (@(Test-MggStoreProviderModule -Module $sqliteModule).Count -eq 0) ((Test-MggStoreProviderModule -Module $sqliteModule) -join ',')
Check 'C2 ... and the optional ones (raw access, statement text)' (@($contract.Optional | Where-Object { -not $sqliteModule.ExportedFunctions.ContainsKey($_) }).Count -eq 0)
Check 'C2 ... and nothing else (an export outside the contract is a name the engine cannot reach)' (@($sqliteModule.ExportedFunctions.Keys | Where-Object { @($required) + @($contract.Optional) -notcontains $_ }).Count -eq 0) (($sqliteModule.ExportedFunctions.Keys | Where-Object { @($required) + @($contract.Optional) -notcontains $_ }) -join ',')
$facade = Get-Module Mgg.Store
Check 'C3 Mgg.Store exports the required, the optional and the neutral names and the seam functions' (@(@($required) + @($contract.Optional) + @($contract.Neutral) | Where-Object { -not $facade.ExportedFunctions.ContainsKey($_) }).Count -eq 0)
Check 'C3 Mgg.Store holds no SQL and no driver: no statement keyword and no SQLite word in its text' ((([IO.File]::ReadAllText((Join-Path $lib 'Mgg.Store.psm1')) -replace '(?m)^\s*#.*$', '') -cnotmatch '\b(SELECT|INSERT INTO|UPDATE \w+ SET|DELETE FROM|CREATE TABLE|PRAGMA|sqlite_master)\b|Microsoft\.Data\.Sqlite'))

# the forwarders are generated from the contract and the reference provider: stale = a parameter changed and nobody ran the tool
. (Join-Path $root 'tools\New-MggStoreForwarders.ps1')
$want = New-MggForwarderText -LibDir $lib
$have = [IO.File]::ReadAllText((Join-Path $lib 'Mgg.Store.Forwarders.ps1')).Replace("`r`n", "`n")
Check 'C4 Mgg.Store.Forwarders.ps1 is what the contract and the SQLite provider give (tools\New-MggStoreForwarders.ps1)' ($want -ceq $have)
$bad = @(foreach ($n in $required) { $f = $facade.ExportedFunctions[$n]; $p = $sqliteModule.ExportedFunctions[$n]
    if ((@($f.Parameters.Keys | Sort-Object) -join ',') -cne (@($p.Parameters.Keys | Sort-Object) -join ',')) { $n } })
Check 'C4 every forwarder has the parameter names of the provider function' ($bad.Count -eq 0) ($bad -join ',')

# the engine calls only names of the contract: every Mgg function the engine's own files call that the provider has is in the contract
$engineFiles = @(Get-ChildItem -LiteralPath (Join-Path $root 'src') -Include *.ps1, *.psm1 -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\providers\\' -and $_.Name -notin 'Mgg.Store.psm1', 'Mgg.Store.Forwarders.ps1', 'Mgg.StoreCommon.psm1' })
$called = @($engineFiles | ForEach-Object { [regex]::Matches([IO.File]::ReadAllText($_.FullName), '\b[A-Z][a-z]+-Mgg[A-Za-z]+') | ForEach-Object { $_.Value } } | Sort-Object -Unique)
$providerNames = @($sqliteModule.ExportedFunctions.Keys)
$unknown = @($called | Where-Object { $providerNames -contains $_ -and @($required) + @($contract.Optional) + @($contract.Neutral) -notcontains $_ })
Check 'C5 every store function the engine files name is a name of the contract' ($unknown.Count -eq 0) ($unknown -join ',')
$optionalCalled = @($called | Where-Object { $contract.Optional -contains $_ -and $_ -notin 'Get-MggPivotViewSql', 'Get-MggDimViewSql', 'Get-MggLoadSummary', 'Get-MggHttpSummary', 'Register-MggHost', 'Get-MggHost', 'Set-MggHost', 'Get-MggViewRows', 'Save-MggNotifyState', 'Add-MggNotifySent', 'Invoke-MggStoreCheckpoint', 'Set-MggStoreAtRest' })       # Get-MggViewRows: the notification engine, which stops with a clear message when a provider lacks it; # the console's summary, its Throttling tab (Get-MggHttpSummary: the tab says so when absent) and the host list: each has a fallback when a provider lacks it (tested below, and in Test-Console.ps1)
Check 'C5 the engine never calls an optional name (raw SQL access, statement text)' ($optionalCalled.Count -eq 0) ($optionalCalled -join ',')

# the console holds no SQL and no raw store access: a second provider with another dialect works unchanged
$consoleText = [IO.File]::ReadAllText((Join-Path $root 'src\Start-MggConsole.ps1')) -replace '(?m)^\s*#.*$', ''
$raw = @([regex]::Matches($consoleText, '\b(Invoke-MggQuery|Invoke-MggNonQuery|Invoke-MggKeysQuery|Get-Mgg\w*Sql|Install-MggViewText)\b|\b(SELECT|INSERT INTO|UPDATE \w+ SET|DELETE FROM)\b|Http_\w+|"Load"|PRAGMA') | ForEach-Object { $_.Value } | Sort-Object -Unique)
Check 'C5 the console (src\Start-MggConsole.ps1) calls no raw SQL function and holds no statement text or table or view name of the store' ($raw.Count -eq 0) ($raw -join ',')

# ---------------------------------------------------------------- R: the config
$cfgDir = Join-Path $tmp 'cfg'; $null = New-Item -ItemType Directory -Force -Path $cfgDir
function Resolve([hashtable]$Config) { Resolve-MggStoreConfig -Config $Config -ConfigDir $cfgDir -RepoDir $root }
$r = Resolve @{ database = 'data\mgg.db' }
Check 'R1 no store block: SQLite, built in, the database resolved against the config folder, the driver in lib\sqlite' ($r.Provider -eq 'sqlite' -and $r.BuiltIn -and $r.Path -eq (Join-Path $cfgDir 'data\mgg.db') -and $r.DriverPath -eq (Join-Path $root 'lib\sqlite') -and $r.Settings.Count -eq 0)
Check 'R1 an existing config keeps working: provider sqlite named explicitly is the same' ((Resolve @{ database = 'x.db'; store = @{ provider = 'sqlite' } }).BuiltIn)
Check 'R2 no database with SQLite: the old message' ((Throws { Resolve @{ } }) -eq "config: 'database' is missing")
Check 'R2 another provider needs store.providerPath' ((Throws { Resolve @{ store = @{ provider = 'contoso' } } }) -like "*store.provider 'contoso' is not built in: set store.providerPath*")
Check 'R2 sqlite takes no providerPath' ((Throws { Resolve @{ database = 'x.db'; store = @{ provider = 'sqlite'; providerPath = 'p.psm1' } } }) -like "*built-in provider and takes no store.providerPath*")
Check 'R2 an unknown key of store is refused with the known ones' ((Throws { Resolve @{ database = 'x.db'; store = @{ servr = 'a' } } }) -like "*unknown key 'servr'*provider, providerPath, settings*")
Check 'R2 store must be an object, settings must be an object, a provider name is a plain name' ((Throws { Resolve @{ database = 'x.db'; store = 'sqlite' } }) -like "*'store' must be an object*" -and (Throws { Resolve @{ database = 'x.db'; store = @{ settings = 'a' } } }) -like '*store.settings must be an object*' -and (Throws { Resolve @{ database = 'x.db'; store = @{ provider = 'My Store' } } }) -like '*not a provider name*')
$r = Resolve @{ store = @{ provider = 'contoso'; providerPath = 'prov\p.psm1'; settings = @{ server = 'db.contoso.example'; marker = 'SETTING-MARK-77' } } }
Check 'R3 another provider: the module path resolved against the config folder, no database needed, settings handed over untouched' ($r.Provider -eq 'contoso' -and -not $r.BuiltIn -and $r.ProviderPath -eq (Join-Path $cfgDir 'prov\p.psm1') -and $null -eq $r.Path -and $r.Settings.marker -eq 'SETTING-MARK-77')
$oa = Get-MggStoreOpenArgs $r
Check 'R3 the open arguments carry Settings and ConfigDir, and no Path when there is no database' ($oa.ContainsKey('Settings') -and $oa.ContainsKey('ConfigDir') -and -not $oa.ContainsKey('Path'))

# ---------------------------------------------------------------- P: loading a provider from a path
function New-ProviderFile([string]$Name, [string[]]$Without = @(), [string]$Extra = '', [string]$Body = $null) {
    $path = Join-Path $tmp "$Name.psm1"
    $names = @($required | Where-Object { $Without -notcontains $_ })
    $text = if ($Body) { $Body } else { ($names | ForEach-Object { "function $_ { param([Parameter(ValueFromRemainingArguments)]`$Rest) 'stub-$_' }" }) -join "`n" }
    [IO.File]::WriteAllText($path, $text + "`n$Extra`nExport-ModuleMember -Function @(" + (($names | ForEach-Object { "'$_'" }) -join ',') + ")`n", $utf8)
    $path
}
Reset-MggStoreProvider
Check 'P1 before anything is needed the default is SQLite and it is not loaded' ((Get-MggStoreProvider).Name -eq 'sqlite' -and -not (Get-MggStoreProvider).Loaded)
$m = Throws { Use-MggStoreProvider -Path (Join-Path $tmp 'nothere.psm1') -Name contoso }
Check 'P2 a provider file that does not exist: clear message with the name' ($m -like "store provider 'contoso': module not found:*")
$txt = Join-Path $tmp 'p.txt'; [IO.File]::WriteAllText($txt, 'x', $utf8)
Check 'P2 a file that is not a .psm1' ((Throws { Use-MggStoreProvider -Path $txt -Name contoso }) -like "*is not a .psm1 module*")
$partial = New-ProviderFile 'partial' -Without 'Write-MggRows', 'Get-MggMeta', 'Open-MggReadStore'
$m = Throws { Use-MggStoreProvider -Path $partial -Name contoso }
Check 'P3 a missing export fails and names it (and how many)' ($m -like "store provider 'contoso' (partial.psm1) does not export 3 function(s) of the store contract:*Write-MggRows*" -and $m -like '*Get-MggMeta*' -and $m -like '*Open-MggReadStore*') $m
$many = New-ProviderFile 'many' -Without @($required | Select-Object -First 12)
Check 'P3 a long list is cut after eight names' ((Throws { Use-MggStoreProvider -Path $many -Name contoso }) -like '*does not export 12 function(s)*, ...')
$throwing = Join-Path $tmp 'broken.psm1'; [IO.File]::WriteAllText($throwing, "throw 'cannot start (test)'`n", $utf8)
Check 'P4 a module that throws when it loads: the message says so' ((Throws { Use-MggStoreProvider -Path $throwing -Name contoso }) -like "*store provider 'contoso' could not be loaded:*cannot start (test)*")
$engineNamed = New-ProviderFile 'Mgg.Http'
Check 'P5 a provider file may not be named like a module of the engine' ((Throws { Use-MggStoreProvider -Path $engineNamed -Name contoso }) -like '*must not be named Mgg.Http*')
Check 'P5 ... nor like the built-in provider' ((Throws { Use-MggStoreProvider -Path (New-ProviderFile 'Mgg.Store.Sqlite') -Name contoso }) -like '*must not be named Mgg.Store.Sqlite*')
Check 'P6 a failed load leaves the active provider as it was' (-not (Get-MggStoreProvider).Loaded -or (Get-MggStoreProvider).Name -eq 'sqlite')
$full = New-ProviderFile 'full'
Use-MggStoreProvider -Path $full -Name contoso
Check 'P7 a complete provider loads and becomes the active one' ((Get-MggStoreProvider).Name -eq 'contoso' -and (Get-MggStoreProvider).Loaded -and -not (Get-MggStoreProvider).BuiltIn)
Check 'P7 a call is forwarded to it (and the provider is not in the caller''s command table)' ((Get-MggMeta -Store @{} -Key 'k') -eq 'stub-Get-MggMeta' -and -not (Get-Command Get-MggMeta -Module full -ErrorAction SilentlyContinue))
Check 'P7 an optional name the provider does not have: a clear message, not a crash in the middle' ((Throws { Invoke-MggQuery -Store @{} -Sql 'x' }) -eq "The store provider 'contoso' does not offer Invoke-MggQuery.")
Check 'P7 the neutral names do not depend on the provider' ((@(ConvertFrom-MggIndexText 'A(b), A(c,d)')).Count -eq 2 -and (Get-MggContract).Action.View -eq 'Mgg_Action')
Check 'P7 the demo marker is read through the provider''s Get-MggMeta (no new contract member): a value that cannot be read as a marker is "could not tell" (it throws, it is not none)' ((Throws { Get-MggDemoMarker -Store @{} }) -like '*demo marker*cannot be read*' -and $facade.ExportedFunctions.ContainsKey('Get-MggDemoMarker') -and -not (@($required) + @($contract.Optional) + @($contract.Neutral) | Where-Object { $_ -like '*DemoMarker*' }))
Check 'P7 Get-MggDemoSource says where demo mode comes from: config, store, both, or none' ((Get-MggDemoSource -ConfigDemo $true -Marker $null) -eq 'config' -and (Get-MggDemoSource -ConfigDemo $false -Marker @{ Demo = $true }) -eq 'store' -and (Get-MggDemoSource -ConfigDemo $true -Marker @{ Demo = $true }) -eq 'both' -and $null -eq (Get-MggDemoSource -ConfigDemo $false -Marker $null))
Reset-MggStoreProvider
Check 'P8 Reset-MggStoreProvider: back to the default' ((Get-MggStoreProvider).Name -eq 'sqlite')
$fromConfig = Resolve @{ store = @{ provider = 'contoso'; providerPath = $full } }
Use-MggStoreProvider -StoreConfig $fromConfig
Check 'P8 loading from a resolved config' ((Get-MggStoreProvider).Name -eq 'contoso')
Reset-MggStoreProvider

# ---------------------------------------------------------------- E: the engine on an in-memory provider
# The provider keeps everything in memory and writes the name of every call to a file. The runner runs in a process of its own; the wrapper
# reports afterwards whether the SQLite module or the driver was ever loaded in it. A run that touched SQLite would say so.
$fake = Join-Path $tmp 'Contoso.Store.Memory.psm1'
$core = @'
param([hashtable]$Seam)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
Import-Module $Seam.CommonPath -DisableNameChecking -Scope Local
$script:Mem = @{ Feeds = [ordered]@{}; Loads = [System.Collections.Generic.List[object]]::new(); Rows = @{}; Meta = @{}; Opened = 0 }
function Note([string]$n) { Add-Content -LiteralPath $env:MGG_FAKE_CALLS -Value $n }
function Open-MggStore { [CmdletBinding()] param([string]$Path, [string]$DriverPath, [switch]$ReadOnly, [System.Collections.IDictionary]$Settings, [string]$ConfigDir)
    Note $(if ($ReadOnly) { 'Open-MggStore-ReadOnly' } else { 'Open-MggStore' }); if ($Settings -and $Settings.marker) { Note "settings-seen:$($Settings.marker.Length)" }; $script:Mem.Opened++; @{ Path = 'memory://contoso'; Connection = $null } }
function Close-MggStore { [CmdletBinding()] param($Store) Note 'Close-MggStore' }
function Lock-MggStore { [CmdletBinding()] param([string]$Path, [System.Collections.IDictionary]$Settings, [string]$ConfigDir, [string]$DriverPath)
    Note 'Lock-MggStore'; $o = [pscustomobject]@{}; $o | Add-Member ScriptMethod Dispose { Note 'Lock-released' }; $o }
function Test-MggStoreLocked { [CmdletBinding()] param([string]$Path, [System.Collections.IDictionary]$Settings, [string]$ConfigDir, [string]$DriverPath) $false }
function Get-MggStoreInfo { [CmdletBinding()] param($Store) [ordered]@{ path = 'memory://contoso'; sizeBytes = 0; walBytes = 0 } }
function Register-MggFeed { [CmdletBinding()] param($Store, [string]$Name, [string]$Shape, [string]$Connector, [int]$CadenceMinutes, [string[]]$Tables, [string]$KeysSql, [int]$MaxAttempts, [string]$Description, $Identity, $Indexes, [string]$Completeness, $NowUtc)
    Note "Register-MggFeed:$Name"
    $script:Mem.Feeds[$Name] = [pscustomobject]@{ Name = $Name; Shape = $Shape; Connector = $Connector; CadenceMinutes = $CadenceMinutes; CadenceOverride = $null; EffectiveCadenceMinutes = $CadenceMinutes; MaxAttempts = 3; Tables = [string[]]$Tables; KeysSql = $KeysSql; Description = $Description; Identity = $null; Indexes = $null; Enabled = 1 } }
function Get-MggFeed { [CmdletBinding()] param($Store, [string]$Name) foreach ($f in $script:Mem.Feeds.Values) { if (-not $Name -or $f.Name -eq $Name) { $f } } }
function Start-MggLoad { [CmdletBinding()] param($Store, [string]$Feed, [switch]$Baseline, $NowUtc)
    $id = $script:Mem.Loads.Count + 1; Note "Start-MggLoad:$Feed"
    $script:Mem.Loads.Add([pscustomobject]@{ LoadId = $id; Feed = $Feed; Status = 'Running'; StartedUtc = '2026-01-01T00:00:00Z'; EndedUtc = $null; RowCount = 0 }); [long]$id }
function Complete-MggLoad { [CmdletBinding()] param($Store, [long]$LoadId, [string]$Status, [long]$Rows, [int]$ItemsTotal, [int]$ItemsDone, [int]$ItemsFailed, [string]$Error, $NowUtc, $State, [switch]$ClearState)
    Note "Complete-MggLoad:$Status"; $l = $script:Mem.Loads[$LoadId - 1]; $l.Status = $Status; $l.EndedUtc = '2026-01-01T00:00:01Z' }
function Write-MggRows { [CmdletBinding()] param($Store, [string]$Table, $Rows, [long]$LoadId, [string]$ItemKey, $NowUtc)
    $n = @($Rows).Count; Note "Write-MggRows:$Table`:$n"; $script:Mem.Rows[$Table] = $n + [int]$script:Mem.Rows[$Table]; $n }
function Get-MggLoadStartByFeed { [CmdletBinding()] param($Store) foreach ($l in $script:Mem.Loads) { [pscustomobject]@{ Feed = $l.Feed; LastStarted = $l.StartedUtc } } }
function Get-MggLoadList { [CmdletBinding()] param($Store, $Feed, $Status, [long]$Limit = -1) $script:Mem.Loads | Where-Object { (-not $Feed -or $_.Feed -eq $Feed) -and (-not $Status -or $_.Status -eq $Status) } | Sort-Object LoadId -Descending }
function Get-MggMeta { [CmdletBinding()] param($Store, [string]$Key) $script:Mem.Meta[$Key] }
function Set-MggMeta { [CmdletBinding()] param($Store, [string]$Key, [AllowNull()][string]$Value) $script:Mem.Meta[$Key] = $Value }
function Remove-MggMeta { [CmdletBinding()] param($Store, [string]$Key) if ($script:Mem.Meta.ContainsKey($Key)) { $script:Mem.Meta.Remove($Key); 1 } else { 0 } }
function Get-MggMetaList { [CmdletBinding()] param($Store, [string]$Prefix) foreach ($k in $script:Mem.Meta.Keys) { if ($k.StartsWith($Prefix)) { [pscustomobject]@{ Key = $k; Value = $script:Mem.Meta[$k] } } } }
function Use-MggTransaction { [CmdletBinding()] param($Store, [scriptblock]$Script) & $Script }
function Get-MggFeedState { [CmdletBinding()] param($Store, [string]$Feed) @{} }
function Get-MggFeedSetting { [CmdletBinding()] param($Store, [string]$Feed) @{} }
function Get-MggFeedTable { [CmdletBinding()] param($Store, $Feed, $Table) }
function Get-MggFreshness { [CmdletBinding()] param($Store, [string]$Kind, $Feed, [switch]$Summary) }
function Update-MggCurrentView { [CmdletBinding()] param($Store, [string]$Feed) Note "Update-MggCurrentView:$Feed"; @() }
function Get-MggRunRequest { [CmdletBinding()] param($Store) }
function Get-MggKeptResult { [CmdletBinding()] param($Store, [string]$Report, [string]$Name) @() }
function Get-MggDueVisitItems { [CmdletBinding()] param($Store, [string]$Feed, [int]$Max, $NowUtc) }
'@
$stubs = @($required | ForEach-Object { "function $_ { [CmdletBinding()] param([Parameter(ValueFromRemainingArguments)]`$Rest) Note '$_' }" }) -join "`n"
# the explicit functions above win: the stub for a name is only defined when the core does not define it
$coreNames = @([regex]::Matches($core, '(?m)^function ([A-Za-z-]+)') | ForEach-Object { $_.Groups[1].Value })
$stubs = @($required | Where-Object { $coreNames -notcontains $_ } | ForEach-Object { "function $_ { [CmdletBinding()] param([Parameter(ValueFromRemainingArguments)]`$Rest) Note '$_' }" }) -join "`n"
$allExports = @($required)
[IO.File]::WriteAllText($fake, $core + "`n" + $stubs + "`nExport-ModuleMember -Function @(" + (($allExports | ForEach-Object { "'$_'" }) -join ',') + ")`n", $utf8)

# a deployment whose config names the in-memory provider and has NO database key; one collector that writes two rows and makes no HTTP call
$dep = Join-Path $tmp 'dep'; $colDir = Join-Path $dep 'collectors'
$null = New-Item -ItemType Directory -Force -Path $colDir, (Join-Path $dep 'config'), (Join-Path $dep 'logs')
[IO.File]::WriteAllText((Join-Path $colDir 'mem-sweep.ps1'), @'
<#mgg
name: mem-sweep
shape: sweep
connector: graph
cadenceMinutes: 1440
tables: Mem_A
description: Test collector of Test-StoreProvider.ps1.
#>
param($Item, $Context)
Write-MggRow -Table Mem_A -Row @{ Id = 1; Name = 'contoso one' }
Write-MggRow -Table Mem_A -Row @{ Id = 2; Name = 'contoso two' }
'@, $utf8)
$cfg = [ordered]@{
    tenantName = 'contoso'
    auth = @{ tenantId = '00000000-0000-0000-0000-000000000000'; clientId = '00000000-0000-0000-0000-000000000001'; thumbprint = '0000000000000000000000000000000000000000' }
    store = @{ provider = 'memory'; providerPath = $fake; settings = @{ marker = 'SETTING-MARK-77' } }
    paths = @{ collectors = $colDir; logs = (Join-Path $dep 'logs'); setups = (Join-Path $dep 'nosetups'); setupTables = (Join-Path $dep 'nosetuptables') }
}
$cfgFile = Join-Path $dep 'config\mgg.json'
[IO.File]::WriteAllText($cfgFile, ($cfg | ConvertTo-Json -Depth 6), $utf8)
$calls = Join-Path $tmp 'calls.txt'
$wrapper = Join-Path $tmp 'run.ps1'
[IO.File]::WriteAllText($wrapper, @'
param([string]$Runner, [string]$Config, [string]$Calls)
$env:MGG_FAKE_CALLS = $Calls
$out = & $Runner -ConfigPath $Config -Once *>&1 | Out-String
Write-Output "EXIT=$LASTEXITCODE"
Write-Output "SQLITE-TYPE=$([bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]))"
Write-Output "SQLITE-MODULE=$([bool](Get-Module -Name Mgg.Store.Sqlite))"
Write-Output "SQLITE-PCL=$([bool]('SQLitePCL.raw' -as [type]))"
Write-Output "---"
Write-Output $out
'@, $utf8)
$res = & pwsh -NoProfile -File $wrapper -Runner (Join-Path $root 'src\Invoke-Mgg.ps1') -Config $cfgFile -Calls $calls 2>&1 | Out-String
$callLines = if (Test-Path $calls) { @(Get-Content -LiteralPath $calls) } else { @() }
Check 'E1 the runner on the in-memory provider (config without a database key): exit 0' ($res -match '(?m)^EXIT=0') $res
Check 'E1 zero SQLite calls: the SQLite driver type is not loaded in that process' ($res -match '(?m)^SQLITE-TYPE=False' -and $res -match '(?m)^SQLITE-PCL=False')
Check 'E1 ... and the built-in provider module was never loaded' ($res -match '(?m)^SQLITE-MODULE=False')
Check 'E1 ... and no SQLite file was made anywhere in the deployment' (@(Get-ChildItem -LiteralPath $dep -Recurse -File | Where-Object { $_.Extension -in '.db', '.lock', '.sqlite' -or $_.Name -like '*-wal' }).Count -eq 0)
Check 'E2 the engine went through the contract: lock, open, register, start, write 2 rows, complete, current view, close, release' (($callLines -contains 'Lock-MggStore') -and ($callLines -contains 'Open-MggStore') -and ($callLines -contains 'Register-MggFeed:mem-sweep') -and ($callLines -contains 'Start-MggLoad:mem-sweep') -and ($callLines -contains 'Write-MggRows:Mem_A:2') -and ($callLines -contains 'Complete-MggLoad:Complete') -and ($callLines -contains 'Update-MggCurrentView:mem-sweep') -and ($callLines -contains 'Close-MggStore') -and ($callLines -contains 'Lock-released')) ($callLines -join ' ')
Check 'E2 the lock is taken before the store is opened for writing (the read-only look for the demo marker comes first, by design: it cannot change the store)' ((($callLines | Select-String -SimpleMatch 'Lock-MggStore').LineNumber | Select-Object -First 1) -lt (($callLines | Select-String -Pattern '^Open-MggStore$').LineNumber | Select-Object -First 1))
Check 'E3 a provider without the host list (optional): the runner runs as if every host were included, and says nothing about hosts' (($res -match '(?m)^EXIT=0') -and (((@(Get-ChildItem -LiteralPath (Join-Path $dep 'logs') -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })) -join "`n") -notmatch 'INFO host ')) $res
Check 'E3 the provider got its settings (the length of the marker arrived)' ($callLines -contains 'settings-seen:15')
$logText = (Get-ChildItem -LiteralPath (Join-Path $dep 'logs') -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
Check 'E3 the settings are never logged: neither in the log file nor on the console' ($logText -notmatch 'SETTING-MARK-77' -and $res -notmatch 'SETTING-MARK-77')
Check 'E3 the start line names the provider, not a database file' ($logText -match 'INFO start .* store=memory ' -and $logText -notmatch 'database=')

# an unusable provider named in the config stops the run before anything runs: exit 2 and the message of the loader
$cfg2 = $cfg | ConvertTo-Json -Depth 6 | ConvertFrom-Json -AsHashtable
$cfg2.store.providerPath = $partial
$cfgFile2 = Join-Path $dep 'config\mgg-partial.json'; [IO.File]::WriteAllText($cfgFile2, ($cfg2 | ConvertTo-Json -Depth 6), $utf8)
Remove-Item -LiteralPath $calls -Force -ErrorAction SilentlyContinue
$res2 = & pwsh -NoProfile -File $wrapper -Runner (Join-Path $root 'src\Invoke-Mgg.ps1') -Config $cfgFile2 -Calls $calls 2>&1 | Out-String
Check 'E4 a provider with a missing export: the runner exits 2 with the loader''s message and runs nothing' ($res2 -match '(?m)^EXIT=2' -and $res2 -match 'does not export 3 function\(s\) of the store contract' -and -not (Test-Path $calls)) $res2
$cfg3 = $cfg | ConvertTo-Json -Depth 6 | ConvertFrom-Json -AsHashtable
$cfg3.store.provider = 'sqlite'; $cfg3.database = (Join-Path $dep 'x.db')
$cfgFile3 = Join-Path $dep 'config\mgg-nodb.json'; [IO.File]::WriteAllText($cfgFile3, ($cfg3 | ConvertTo-Json -Depth 6), $utf8)
$res3 = & pwsh -NoProfile -File $wrapper -Runner (Join-Path $root 'src\Invoke-Mgg.ps1') -Config $cfgFile3 -Calls $calls 2>&1 | Out-String
Check 'E4 provider sqlite with a providerPath: exit 2' ($res3 -match '(?m)^EXIT=2' -and $res3 -match 'takes no store.providerPath') $res3
$cfg4 = $cfg | ConvertTo-Json -Depth 6 | ConvertFrom-Json -AsHashtable
$cfg4.Remove('store')
$cfgFile4 = Join-Path $dep 'config\mgg-nostore.json'; [IO.File]::WriteAllText($cfgFile4, ($cfg4 | ConvertTo-Json -Depth 6), $utf8)
$res4 = & pwsh -NoProfile -File $wrapper -Runner (Join-Path $root 'src\Invoke-Mgg.ps1') -Config $cfgFile4 -Calls $calls 2>&1 | Out-String
Check 'E4 no store block and no database: the old message, exit 2' ($res4 -match '(?m)^EXIT=2' -and $res4 -match "config: 'database' is missing") $res4

# ---------------------------------------------------------------- K: the neutral form of `keys:` (no SQL in the collectors, the provider turns it into its own query)
Import-Module (Join-Path $lib 'Mgg.Collector.psm1') -Force -DisableNameChecking
$sp = ConvertFrom-MggKeysSpec "from Exo_Mailbox_Current select PrimarySmtpAddress trim lower where RecipientTypeDetails in ('Room''s','Equipment') and PrimarySmtpAddress like '%@%' and Id <> 0 and X is not null and Y is null batch 20"
Check 'K1 the form is read: table, column, transforms, every kind of condition, values with a doubled quote, batch' ($sp.Table -eq 'Exo_Mailbox_Current' -and $sp.Column -eq 'PrimarySmtpAddress' -and ($sp.Transform -join ',') -eq 'trim,lower' -and $sp.Where.Count -eq 5 -and $sp.Where[0].Op -eq 'in' -and $sp.Where[0].Values[0] -ceq "Room's" -and $sp.Where[1].Op -eq 'like' -and $sp.Where[2].Op -eq 'ne' -and $sp.Where[2].Values[0] -is [long] -and $sp.Where[3].Op -eq 'notnull' -and $sp.Where[4].Op -eq 'null' -and $sp.Batch -eq 20)
$bad = @("from T select", "from T select a where", "from T select a where x = y", "from T select a where x = 1 or y = 2", "from T select a; DROP TABLE x", "from T select a where x like 5", "from 1T select a", "from T select a batch")
Check 'K2 forms that are not the form are refused, with where' (@($bad | Where-Object { $null -eq (Throws { ConvertFrom-MggKeysSpec $_ }) }).Count -eq 0) (($bad | Where-Object { $null -eq (Throws { ConvertFrom-MggKeysSpec $_ }) }) -join ' | ')
$kv = @(Get-MggKeyValue -Spec (ConvertFrom-MggKeysSpec 'from T select a trim lower') -Rows @([pscustomobject]@{ ItemKey = ' B@x '}, [pscustomobject]@{ ItemKey = 'a@x' }, [pscustomobject]@{ ItemKey = 'b@X' }, [pscustomobject]@{ ItemKey = $null }, [pscustomobject]@{ ItemKey = '  ' }))
Check 'K3 values are trimmed, lowered, without empty values and duplicates, sorted' (($kv -join '|') -eq 'a@x|b@x')
$bv = @(Get-MggKeyValue -Spec (ConvertFrom-MggKeysSpec 'from T select a batch 2') -Rows @(1..5 | ForEach-Object { [pscustomobject]@{ ItemKey = "k$_" } }))
Check 'K3 batch N joins every N values with a comma' (($bv -join '|') -eq 'k1,k2|k3,k4|k5')
$conv = @{ 'exo-calendar-processing'=1; 'exo-dynamic-distribution-group-members'=1; 'exo-mailbox-folder-permissions'=1; 'exo-mailbox-permissions'=1; 'exo-mailbox-statistics'=1; 'graph-app-role-assignments'=1; 'graph-application-owners'=1; 'graph-group-owners'=1; 'graph-room-schedule'=1; 'graph-service-principal-owners'=1; 'graph-user-auth-methods'=1; 'spo-site-access'=1; 'spo-site-admin'=1; 'spo-site-owners'=1; 'spo-site-preservation-hold'=1; 'spo-site-propertybag'=1; 'spo-site-web'=1 }
$visit = @(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | ForEach-Object { Read-MggCollectorFile -Path $_.FullName } | Where-Object { $_.Shape -eq 'visit' -and $_.Keys })
Check "K4 every shipped collector whose keys is a query uses the neutral form ($($visit.Count) visit collectors with keys)" (@($visit | Where-Object { -not $_.KeysSpec }).Count -eq 0 -and @($visit | Where-Object { $conv.ContainsKey($_.Name) }).Count -eq $conv.Count) ((@($visit | Where-Object { -not $_.KeysSpec }) | ForEach-Object { $_.Name }) -join ',')
# equal to the SQL they had, on a SQLite store (only when the driver is there)
$drv = Join-Path (Join-Path $root 'lib') 'sqlite'
if (Test-Path (Join-Path $drv 'Microsoft.Data.Sqlite.dll')) {
    Reset-MggStoreProvider
    $db = Join-Path $tmp 'keys.db'; $st = Open-MggStore -Path $db -DriverPath $drv
    foreach ($q in 'CREATE TABLE Exo_Mailbox_Current (UserPrincipalName TEXT, PrimarySmtpAddress TEXT, RecipientTypeDetails TEXT)', 'CREATE TABLE Exo_DynamicDistributionGroup_Current (Guid TEXT)', 'CREATE TABLE Spo_Site_Current (WebUrl TEXT, IsPersonalSite INTEGER)', 'CREATE TABLE Entra_User_Current (Id TEXT, UserType TEXT, AccountEnabled INTEGER)', 'CREATE TABLE Entra_Group_Current (id TEXT)', 'CREATE TABLE Entra_Application_Current (Id TEXT)', 'CREATE TABLE Entra_ServicePrincipal_Current (Id TEXT)', 'CREATE TABLE Teams_Team_Current (id TEXT)', 'CREATE TABLE Teams_Channel_Current (MembersKey TEXT)') { $null = Invoke-MggNonQuery -Store $st -Sql $q }
    $types = 'UserMailbox', 'SharedMailbox', 'RoomMailbox', 'EquipmentMailbox', 'SchedulingMailbox'
    foreach ($i in 1..240) { $t = $types[$i % 5]; $addr = if ($i % 7 -eq 0) { 'no-at-sign' } elseif ($i % 3 -eq 0) { "  Room$i@Contoso.example " } else { "room$i@contoso.example" }
        $null = Invoke-MggNonQuery -Store $st -Sql 'INSERT INTO Exo_Mailbox_Current VALUES (@u, @a, @t)' -Parameters @{ u = "u$i@contoso.example"; a = $addr; t = $t } }
    $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO Exo_Mailbox_Current VALUES (NULL, NULL, 'RoomMailbox')"
    foreach ($i in 1..9) { $null = Invoke-MggNonQuery -Store $st -Sql 'INSERT INTO Spo_Site_Current VALUES (@u, @p)' -Parameters @{ u = "https://contoso.example/sites/s$i"; p = ($i % 3) } }
    foreach ($i in 1..9) { $null = Invoke-MggNonQuery -Store $st -Sql 'INSERT INTO Entra_User_Current VALUES (@i, @t, @e)' -Parameters @{ i = "id$i"; t = $(if ($i % 2) { 'Member' } else { 'Guest' }); e = ($i % 3 -eq 0) } }
    foreach ($t in 'Entra_Group_Current', 'Entra_Application_Current', 'Entra_ServicePrincipal_Current', 'Teams_Team_Current') { foreach ($i in 1..4) { $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO $t VALUES (@i)" -Parameters @{ i = "$t-$i" } } }
    foreach ($v in "t1/19:a@thread.tacv2", $null, "t2/19:b@thread.tacv2") { $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO Teams_Channel_Current VALUES (@k)" -Parameters @{ k = $v } }
    $null = Invoke-MggNonQuery -Store $st -Sql "INSERT INTO Exo_DynamicDistributionGroup_Current VALUES ('G-1'), ('g-2'), (NULL)"
    $old = @{
        'exo-dynamic-distribution-group-members' = 'SELECT Guid AS ItemKey FROM Exo_DynamicDistributionGroup_Current WHERE Guid IS NOT NULL'
        'exo-calendar-processing' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('RoomMailbox','EquipmentMailbox')"
        'exo-mailbox-folder-permissions' = 'SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current'
        'exo-mailbox-permissions' = "SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current WHERE RecipientTypeDetails IN ('SharedMailbox','RoomMailbox','EquipmentMailbox','SchedulingMailbox')"
        'exo-mailbox-statistics' = 'SELECT UserPrincipalName AS ItemKey FROM Exo_Mailbox_Current'
        'graph-app-role-assignments' = 'SELECT Id AS ItemKey FROM Entra_ServicePrincipal_Current'
        'graph-application-owners' = 'SELECT Id AS ItemKey FROM Entra_Application_Current'
        'graph-group-owners' = 'SELECT id AS ItemKey FROM Entra_Group_Current'
        'graph-room-schedule' = "SELECT group_concat(Smtp, ',') AS ItemKey FROM (SELECT lower(trim(PrimarySmtpAddress)) AS Smtp, (ROW_NUMBER() OVER (ORDER BY lower(trim(PrimarySmtpAddress))) - 1) / 20 AS G FROM Exo_Mailbox_Current WHERE RecipientTypeDetails = 'RoomMailbox' AND PrimarySmtpAddress LIKE '%@%') GROUP BY G"
        'graph-service-principal-owners' = 'SELECT Id AS ItemKey FROM Entra_ServicePrincipal_Current'
        'graph-team-channel-members' = 'SELECT MembersKey AS ItemKey FROM Teams_Channel_Current WHERE MembersKey IS NOT NULL'
        'graph-team-channels' = 'SELECT id AS ItemKey FROM Teams_Team_Current'
        'graph-team-settings' = 'SELECT id AS ItemKey FROM Teams_Team_Current'
        'graph-user-auth-methods' = "SELECT Id AS ItemKey FROM Entra_User_Current WHERE UserType = 'Member' AND AccountEnabled = 1"
        'spo-site-access' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        'spo-site-admin' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        'spo-site-owners' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        'spo-site-preservation-hold' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        'spo-site-propertybag' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0'
        'spo-site-web' = 'SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0' }
    $compared = @($visit | Where-Object { $old.ContainsKey($_.Name) })
    $diff = @(foreach ($c in $compared) {
        $was = [string[]]@(Invoke-MggKeysQuery -Store $st -Sql $old[$c.Name] | ForEach-Object { [string]$_.ItemKey } | Where-Object { $_ } | ForEach-Object { $_ } | ForEach-Object -Begin { $ss = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal) } -Process { $null = $ss.Add($_) } -End { $ss })
        $now = [string[]]@(Get-MggKeyValue -Spec $c.KeysSpec -Rows @(Invoke-MggKeysQuery -Store $st -Spec $c.KeysSpec))
        if ($c.Name -eq 'graph-room-schedule') { $was = [string[]]@($was | ForEach-Object { ($_ -split ',' | Sort-Object { $_ } ) -join ',' }); $now = [string[]]@($now | ForEach-Object { ($_ -split ',' | Sort-Object { $_ }) -join ',' }) }
        if (($was -join '|') -cne ($now -join '|')) { "$($c.Name): was $($was.Count) keys, now $($now.Count)" }
    })
    Check 'K5 on a SQLite store the neutral form gives the same keys as the SQL each visit collector had (room-schedule: the same 20-address groups)' ($diff.Count -eq 0 -and $compared.Count -eq $old.Count -and $compared.Count -ge 16) ($diff -join '; ')
    # the visit collectors added after the neutral form have no old SQL to compare with: each one's spec runs on a store with the columns it names and gives the keys expected
    $db2 = Join-Path $tmp 'keys2.db'; $st2 = Open-MggStore -Path $db2 -DriverPath $drv
    foreach ($q in 'CREATE TABLE Entra_ServicePrincipal_Current (Id TEXT, ServicePrincipalType TEXT, AppOwnerOrganizationId TEXT)', 'CREATE TABLE Entra_AppRoleAssignedTo_Current (PrincipalId TEXT, PrincipalType TEXT)', 'CREATE TABLE Spo_Site_Current (SiteId TEXT, IsPersonalSite INT)') { $null = Invoke-MggNonQuery -Store $st2 -Sql $q }
    $null = Invoke-MggNonQuery -Store $st2 -Sql "INSERT INTO Entra_ServicePrincipal_Current VALUES ('sp1', 'Application', 'AAAA'), ('sp2', 'ManagedIdentity', 'bbbb'), ('sp3', 'Application', 'aaaa'), ('sp4', 'Application', NULL)"
    $null = Invoke-MggNonQuery -Store $st2 -Sql "INSERT INTO Entra_AppRoleAssignedTo_Current VALUES ('g1', 'Group'), ('u1', 'User'), ('g1', 'Group'), ('g2', 'Group')"
    $null = Invoke-MggNonQuery -Store $st2 -Sql "INSERT INTO Spo_Site_Current VALUES ('s1', 0), ('s2', 1), ('s3', 0)"
    $expect = @{ 'graph-app-role-assigned-to' = 'sp1|sp3|sp4'; 'graph-assigned-group-sizes' = 'g1|g2'; 'graph-publisher-tenants' = 'aaaa|bbbb'; 'graph-site-app-grants' = 's1|s3' }
    $bad2 = @(foreach ($c in @($visit | Where-Object { -not $old.ContainsKey($_.Name) })) {
        $got = (@(Get-MggKeyValue -Spec $c.KeysSpec -Rows @(Invoke-MggKeysQuery -Store $st2 -Spec $c.KeysSpec)) -join '|')
        if (-not $expect.ContainsKey($c.Name) -or $got -cne $expect[$c.Name]) { "$($c.Name): got '$got'" }
    })
    Check 'K5b the visit collectors without an old SQL (app role assigned to, assigned group sizes, publisher tenants, site app grants) give the keys expected on a store with their columns' ($bad2.Count -eq 0) ($bad2 -join '; ')
    $room = @(Get-MggKeyValue -Spec ((@($visit | Where-Object Name -eq 'graph-room-schedule'))[0].KeysSpec) -Rows @(Invoke-MggKeysQuery -Store $st -Spec ((@($visit | Where-Object Name -eq 'graph-room-schedule'))[0].KeysSpec)))
    Check 'K5 room-schedule: groups of 20 addresses, the last one the rest' ($room.Count -ge 2 -and ($room[0] -split ',').Count -eq 20 -and ($room[-1] -split ',').Count -le 20)
    Check 'K6 a source that does not exist yet is "source not available", which the runner treats as waiting' ((Throws { Invoke-MggKeysQuery -Store $st -Spec (ConvertFrom-MggKeysSpec 'from Nothing_Current select a') }) -like 'source not available: Nothing_Current')
    Check 'K6 a value that looks like SQL is a value' (@(Invoke-MggKeysQuery -Store $st -Spec (ConvertFrom-MggKeysSpec "from Spo_Site_Current select WebUrl where WebUrl = 'x''; DROP TABLE Spo_Site_Current; --'")).Count -eq 0 -and (Test-MggObject -Store $st -Name 'Spo_Site_Current'))
    Close-MggStore -Store $st; Reset-MggStoreProvider
} else { Write-Host 'SKIPPED: K5 and K6 need the SQLite driver' }
# ---------------------------------------------------------------- N: no SQL Server in the public tree
# The public tree knows "a provider named in the config is loaded from a path". Words of a SQL Server client or of T-SQL-only syntax do not belong
# in src\, collectors\, tools\, reports\, docs\ (nor in the documents at the top).
$forbidden = [ordered]@{
    'a SQL Server client type'      = '(?i)\b(System\.Data\.SqlClient|Microsoft\.Data\.SqlClient|SqlConnection|SqlCommand|SqlBulkCopy|SqlDataReader|SqlParameter|SqlConnectionStringBuilder)\b'
    'a SQL Server connection word'  = '(?i)\b(Integrated Security|Initial Catalog|TrustServerCertificate|MultipleActiveResultSets|Trusted_Connection)\b'
    'a T-SQL only keyword'          = '(?i)\b(sp_getapplock|sp_releaseapplock|sp_rename|sp_executesql|NVARCHAR|UNIQUEIDENTIFIER|DATETIME2|GETUTCDATE|SYSUTCDATETIME|SYSDATETIME|OBJECT_ID\s*\(|ISNULL\s*\(|SELECT\s+TOP\s+\d|IDENTITY\s*\(\s*1|WITH\s*\(\s*(NOLOCK|UPDLOCK|HOLDLOCK)|BEGIN\s+TRAN\b|SET\s+NOCOUNT|sys\.(tables|columns|objects|indexes|schemas)|INFORMATION_SCHEMA)'
    'a T-SQL only name'             = '(?i)\b(SqlServer|sqlserver)\b'
}
$scanRoots = @('src', 'collectors', 'tools', 'reports', 'docs') | ForEach-Object { Join-Path $root $_ } | Where-Object { Test-Path $_ }
$files = @($scanRoots | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -File -Include *.ps1, *.psm1, *.psd1, *.sql, *.md, *.json, *.txt, *.csv, *.html } ) + @(Get-ChildItem -LiteralPath $root -File -Include *.md)
$hits = [System.Collections.Generic.List[string]]::new()
foreach ($f in $files) {
    $t = [IO.File]::ReadAllText($f.FullName)
    foreach ($k in $forbidden.Keys) { foreach ($m in [regex]::Matches($t, $forbidden[$k])) { $hits.Add("$($f.FullName.Substring($root.Length + 1)): $k ($($m.Value))") } }
}
Check "N1 no file under src\, collectors\, tools\, reports\, docs\ or at the top mentions SQL Server client types, connection words or T-SQL-only keywords ($($files.Count) files read)" ($hits.Count -eq 0) (($hits | Select-Object -First 8) -join '; ')
Check 'N2 the public tree has no dependency on a SQL Server client: tools\Restore-Dependencies.ps1 restores SQLite only' (([IO.File]::ReadAllText((Join-Path $root 'tools\Restore-Dependencies.ps1')) -notmatch '(?i)SqlClient|Microsoft\.Data\.Sql[^i]'))
Check 'N3 the scan can see: a planted word is found (negative control)' ([regex]::IsMatch('x SqlBulkCopy y', $forbidden['a SQL Server client type']) -and [regex]::IsMatch('EXEC sp_getapplock', $forbidden['a T-SQL only keyword']) -and -not [regex]::IsMatch('SELECT a FROM b LIMIT 5', $forbidden['a T-SQL only keyword']))
}
finally {
    Reset-MggStoreProvider
    . (Join-Path $PSScriptRoot 'TestTemp.ps1'); Remove-MggTestTemp $tmp
}
Write-Host ''
Write-Host "Test-StoreProvider: $script:pass passed, $script:fail failed"
exit $script:fail
