# Start-MggConsole.ps1 - the local console (docs\console.md): one page and a JSON API over the runner's SQLite file.
#
#   pwsh -NoProfile -File src\Start-MggConsole.ps1 [-ConfigPath <mgg.json>] [-Port 8787] [-NoBrowser]
#
# Listens on 127.0.0.1 (and localhost) only; refuses a request whose peer is not a loopback address or whose Host header is
# not 127.0.0.1:<port> / localhost:<port>. Every POST must carry the header X-Mgg-Token (random per start, embedded in the page).
# What it writes: the store (feed switches, cadences, set-up rows, run and stop requests), its own log, the Set-up state file, and the CONFIG FILE, but only when the operator confirms a change in
# Configuration or finishes Set up (each write is validated and backed up first). It never edits a collector. What it calls: nothing on its own. The tenant is called only by the sign-in test of
# Set up (step 5: a token and one small GET per API, through Mgg.Http); the internet only by the driver restore of Set up (step 1, nuget.org); both start with a button. Stop with Ctrl+C.
# -RunnerScript replaces src\Invoke-Mgg.ps1 for "start a pass" (tests use a stub); not for normal use.
# -RestoreScript replaces tools\Restore-Dependencies.ps1 for Set up, step 1 (tests use a stub: the real one downloads from nuget.org); not for normal use.
# -RunnerScript, -RestoreScript and -HttpFake each make the console run a script of the caller's choice (-HttpFake is dot-sourced into the console). They are refused (exit 2)
# unless -TestHooks is given or the environment variable MGG_CONSOLE_TEST_HOOKS is 1: only a person or test that starts the process can set them; no request can.
# -HttpFake <script> is dot-sourced at start and defines global Invoke-RestMethod / Invoke-WebRequest stand-ins, so the one sign-in test of Set up (step 5) can run without a network (tests and screenshots only).
# No config file (or none with a tenant and a sign-in): the console starts in Set up mode (docs\console.md, "Set up") and needs no store.
# Exit: 0 clean; 2 configuration, driver or port.
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [ValidateRange(1, 65535)][int]$Port = 8787,
    [switch]$NoBrowser,
    [string]$RunnerScript,
    [string]$RestoreScript,
    [string]$HttpFake,
    [switch]$TestHooks
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
$lib  = Join-Path $PSScriptRoot 'lib'
$inv  = [Globalization.CultureInfo]::InvariantCulture
Import-Module (Join-Path $lib 'Mgg.Product.psm1') -DisableNameChecking
. (Join-Path $lib 'Mgg.PackDashboards.ps1')      # the rule for the dashboards of a pack
$script:Product = Get-MggProduct
$script:Version = $script:Product.Version     # the product version (src\lib\Mgg.Version.psd1); not an API version
$FeedPattern = '^[a-z][a-z0-9-]*$'
$NamePattern = '^[A-Za-z][A-Za-z0-9_]{0,60}$'

function Get-UtcText([datetime]$Utc = [datetime]::UtcNow) { $Utc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
function ConvertFrom-UtcText($Text) {
    if (-not $Text) { return $null }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse([string]$Text, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) { return $d }
    $null
}
function Resolve-Path2([string]$Value, [string]$Base, [string]$Default) {
    if (-not $Value) { return $Default }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    [IO.Path]::GetFullPath((Join-Path $Base $Value))
}
function Stop-Console([int]$Code, [string]$Message) { Write-Host $Message; exit $Code }
# the test-only parameters: refused unless the starter said explicitly that this is a test (no route, header or body reads or sets $TestHooks, $RunnerScript, $RestoreScript or $HttpFake; the page cannot reach them)
if (($RunnerScript -or $RestoreScript -or $HttpFake) -and -not ($TestHooks -or $env:MGG_CONSOLE_TEST_HOOKS -eq '1')) { Stop-Console 2 'The parameters -RunnerScript, -RestoreScript and -HttpFake are for tests only and are refused: add -TestHooks (or set MGG_CONSOLE_TEST_HOOKS=1) if this is a test.' }

# ---------------------------------------------------------------- config (only what the console needs; the auth block is never kept)
# No config file, or one without a tenant and a sign-in, starts the console in SET UP MODE: the page opens on "Set up", the store is not opened, and
# every route except /api/wizard/* answers 409 (Invoke-Request). Writing the config at the end of Set up (Invoke-WizardFinish) ends that mode.
if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
$ConfigPath = [IO.Path]::GetFullPath($ConfigPath)
$configDir = Split-Path -Parent $ConfigPath
$script:Booted = $false                                  # true once the console answers requests: from then on a config problem is a 500, not an exit
$script:SetupMode = $false
function Stop-Init([string]$Message) { if ($script:Booted) { Stop-Api 500 $Message } else { Stop-Console 2 $Message } }
function Test-ConfigUsable($Config) {
    # a tenant and a sign-in: tenantName, auth.clientId and a certificate (thumbprint) or a pfx file. Anything less is the set-up case.
    $Config -is [System.Collections.IDictionary] -and [bool]$Config['tenantName'] -and $Config['auth'] -is [System.Collections.IDictionary] -and [bool]$Config['auth']['clientId'] -and
        ([bool]$Config['auth']['thumbprint'] -or [bool]$Config['auth']['pfxPath'] -or [bool]$Config['auth']['clientSecret'])
}
$config = @{}
if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
    try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 }
    catch { Stop-Console 2 "config file is not valid JSON: $($_.Exception.Message)" }
    if ($config -isnot [System.Collections.IDictionary]) { Stop-Console 2 'config file is not a JSON object' }
    if (-not (Test-ConfigUsable $config)) { $script:SetupMode = $true }
} else { $script:SetupMode = $true }
if (-not $script:SetupMode) {
    # database is the SQLite file; another store provider (config store) may need none (Resolve-MggStoreConfig says so below, in the same words)
    $ownStore = ($config['store'] -is [System.Collections.IDictionary] -and $config['store']['provider'] -and ([string]$config['store']['provider']) -ne 'sqlite')
    foreach ($need in $(if ($ownStore) { @('tenantName') } else { @('tenantName', 'database') })) { if (-not $config[$need]) { Stop-Console 2 "config: '$need' is missing" } }
}

# Values that must never leave the console: every value of an auth block (top level and per connector), a password read from the environment, every
# value under a key whose name says it is a secret (password, secret, token, connection string, ...) anywhere in the config, and every value
# the console itself writes into the config later (Add-Secret). Besides those known values Hide-Secrets also hides sealed text (mggseal:v1:...) and
# any run of 40 hexadecimal characters (the shape of a certificate thumbprint), so a thumbprint that was never in the config at start is hidden too.
$script:Secrets = [System.Collections.Generic.List[string]]::new()
$script:SecretKeyPattern = '(?i)password|passwd|pwd|secret|token|credential|connection[ _-]?string|connstr|api[_-]?key|access[_-]?key|shared[_-]?key|private[_-]?key'
function Test-SecretKeyName([string]$Name) { ($Name -match $script:SecretKeyPattern) -and ($Name -notmatch '(?i)env(ironment)?(name|var)?$') }
function Add-Secrets($Auth) {
    if ($Auth -isnot [System.Collections.IDictionary]) { return }
    foreach ($e in $Auth.GetEnumerator()) {
        $v = [string]$e.Value
        if ($v.Length -ge 6) { $script:Secrets.Add($v) }
        if ($e.Key -eq 'pfxPasswordEnv' -and $v) { $pw = [Environment]::GetEnvironmentVariable($v); if ($pw -and $pw.Length -ge 6) { $script:Secrets.Add($pw) } }
    }
}
function Add-SecretNamedValues($Node, [string]$Name) {
    # every string value under a key that is named like a secret, at any depth (a value that is sealed text is not a secret itself)
    if ($Node -is [System.Collections.IDictionary]) { foreach ($e in $Node.GetEnumerator()) { Add-SecretNamedValues $e.Value ([string]$e.Key) } }
    elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) { foreach ($x in $Node) { Add-SecretNamedValues $x $Name } }
    elseif ($Node -is [string] -and $Node.Length -ge 6 -and $Name -and (Test-SecretKeyName $Name) -and -not $Node.StartsWith('mggseal:')) { $script:Secrets.Add($Node) }
}
$script:SecretPatterns = @()
function Update-SecretPatterns {
    $script:SecretPatterns = @($script:Secrets | Select-Object -Unique | ForEach-Object {
        [regex]::Escape($_)
        $j = (ConvertTo-Json -InputObject $_ -Compress); [regex]::Escape($j.Substring(1, $j.Length - 2))     # as it appears inside JSON text
    } | Select-Object -Unique)
}
function Add-Secret([string]$Value) {
    # a value the console has just written into the config: hidden from now on in every answer, log line and error text
    if ($Value -and $Value.Length -ge 6 -and -not $script:Secrets.Contains($Value)) { $script:Secrets.Add($Value); Update-SecretPatterns }
}
function Hide-Secrets([string]$Text) {
    foreach ($p in $script:SecretPatterns) { $Text = [regex]::Replace($Text, $p, '[hidden]', 'IgnoreCase') }
    $Text = [regex]::Replace($Text, 'mggseal:v\d+:[A-Za-z0-9+/=:_-]+', '[hidden]')
    $Text = [regex]::Replace($Text, '(?i)(client_secret["'']?\s*[=:]\s*["'']?)[^&\s"'',}]+', '$1[hidden]')
    [regex]::Replace($Text, '(?<![0-9A-Fa-f])[0-9A-Fa-f]{40}(?![0-9A-Fa-f])', '[hidden]')
}

# grafana.baseUrl (optional): where the dashboards are, used only to build links for the browser (<baseUrl>/d/<uid>). http or https, no credentials,
# no query or fragment. The console never connects to it. An address that fails these rules stops the console at start, like any other config error.
function ConvertTo-GrafanaBaseUrl($Value) {
    if ($null -eq $Value) { return '' }
    if ($Value -isnot [string]) { throw 'grafana.baseUrl must be text.' }
    $t = $Value.Trim()
    if ($t -eq '') { return '' }
    if ($t.Length -gt 2000 -or $t -match '[\s\\\x00-\x1f]') { throw 'grafana.baseUrl must be one address without spaces or backslashes.' }
    $u = $null
    if (-not [uri]::TryCreate($t, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -cnotin 'http', 'https' -or -not $u.Host) { throw 'grafana.baseUrl must be an http or https address that names a host.' }
    if ($u.UserInfo -or $t -match '^[A-Za-z]+://[^/?#]*@') { throw 'grafana.baseUrl must not contain a user name or password.' }
    if ($u.Query -or $u.Fragment) { throw 'grafana.baseUrl must not contain a query or a fragment.' }
    $u.GetLeftPart([UriPartial]::Authority) + $u.AbsolutePath.TrimEnd('/')
}

function Assert-NotDemo([string]$What) {
    # The protection against collecting on a demo store: the server refuses, whatever the page shows (the buttons are only a hint).
    if ($script:Demo) {
        $why = switch ($script:DemoSource) { 'unknown' { 'The demo state of this store is unknown: its demo marker could not be read, so nothing is collected or written until it can be. Fix the store or the PowerShell setup and restart the console.' } 'store' { 'Collecting is not possible here: the store file itself is marked as a demo store. Use a new store, with a config for a real tenant, to collect.' } 'both' { 'Collecting is not possible here: the config says "demo": true and the store file is marked as a demo store. Use a new store, with a config for a real tenant, to collect.' } 'config' { 'Collecting is not possible with a demo config ("demo": true in the config file); point a config at a real tenant to collect.' } default { 'Collecting is not possible here: this is a demo store. Use a new store, with a config for a real tenant, to collect.' } }
        if ($script:DemoSource -ceq 'unknown') { Stop-Api 409 "Demo state unknown: $What is switched off. $why" }
        Stop-Api 409 "This is a demo store (invented data): $What is switched off. $why"
    }
}
function Hide-DemoPath([string]$Path) { if ($script:Demo -and $Path) { Split-Path -Leaf $Path } else { $Path } }      # a demo page shows file names, not the operator's folders
$script:Pivots = @()
function Initialize-Engine($Config) {
    # Everything the console takes from the config, set again by this function after Set up wrote the config. The config itself is not kept.
    Add-Secrets $Config['auth']
    if ($Config['connectors'] -is [System.Collections.IDictionary]) {
        foreach ($c in $Config['connectors'].Values) { if ($c -is [System.Collections.IDictionary]) { Add-Secrets $c['auth'] } }
    }
    Add-SecretNamedValues $Config ''
    Update-SecretPatterns
    $p = if ($Config['paths'] -is [System.Collections.IDictionary]) { $Config['paths'] } else { @{} }
    $script:paths         = $p
    $script:NotifyConfig = if ($Config['notify'] -is [System.Collections.IDictionary]) { $Config['notify'] } else { @{} }      # notify.maxMailsPerRun and notify.delivery: no secret in them (a client secret of the mail app is sealed in connectors.mail.auth, not here)
    $script:notifyDir    = Resolve-Path2 ([string]$p['notify']) $configDir (Join-Path $repo 'notify')
    $script:outboxDir    = Resolve-Path2 ([string]$p['outbox']) $configDir (Join-Path $configDir 'outbox')
    $script:tenantName    = [string]$Config['tenantName']
    $script:ConfigDemo    = [bool]($Config['demo'] -eq $true)      # "demo": true in the config marks a demo store (tools\New-MggDemoStore.ps1 -WriteConfig): nothing may be collected from it
    $script:Demo          = $script:ConfigDemo                     # Initialize-Store adds the store's own marker (Get-MggDemoMarker): demo mode is config OR marker
    $script:DemoSource    = if ($script:ConfigDemo) { 'config' } else { $null }
    $script:dbPath        = Resolve-Path2 ([string]$Config['database']) $configDir $null
    $script:collectorsDir = Resolve-Path2 ([string]$p['collectors']) $configDir (Join-Path $repo 'collectors')
    $script:driverDir     = Resolve-Path2 ([string]$p['driver']) $configDir (Join-Path $repo 'lib\sqlite')
    # a demo console reads the logs next to the demo store, not the repo's own logs\ (which may hold a real runner's lines: real paths, host names)
    $script:LogsConfigured = [string]$p['logs']
    $script:logDir        = Resolve-Path2 ([string]$p['logs']) $configDir $(if ($script:Demo -and $script:dbPath) { Join-Path (Split-Path -Parent $script:dbPath) 'logs' } else { Join-Path $repo 'logs' })
    $script:reportsDir    = Resolve-Path2 ([string]$p['reports']) $configDir (Join-Path $repo 'reports')
    try { $script:GrafanaBaseUrl = ConvertTo-GrafanaBaseUrl $(if ($Config['grafana'] -is [System.Collections.IDictionary]) { $Config['grafana']['baseUrl'] } else { $null }) }
    catch { Stop-Init "config: $($_.Exception.Message)" }
    # console.hungAfterHours (optional, default 6): a sweep or delta load still marked Running after this many hours counts as hung (Pipeline, Runs)
    $script:HungHours = 6
    if ($Config['console'] -is [System.Collections.IDictionary] -and $null -ne $Config['console']['hungAfterHours']) {
        $hv = $Config['console']['hungAfterHours']
        if (-not (($hv -is [int] -or $hv -is [long] -or $hv -is [double]) -and $hv -ge 1 -and $hv -le 720)) { Stop-Init 'config: console.hungAfterHours must be a number of hours from 1 to 720.' }
        $script:HungHours = [double]$hv
    }
    $script:ProposalOverride = $(if ($Config['console'] -is [System.Collections.IDictionary] -and $Config['console']['setupProposals'] -is [System.Collections.IDictionary]) { $Config['console']['setupProposals'] } else { $null })
    $script:Pivots = @(foreach ($pv in @($Config['pivots'])) {
        if ($pv -is [System.Collections.IDictionary] -and $pv['setupSource'] -and $pv['sourceTable'] -and $pv['nameColumn']) {
            @{ source = [string]$pv['setupSource']; table = [string]$pv['sourceTable']; nameColumn = [string]$pv['nameColumn']; valueColumn = [string]$pv['valueColumn']; countColumn = $(if (@($pv['keyColumns']).Count) { [string]@($pv['keyColumns'])[0] } else { $null }) }
        }
    })
    if (-not ($script:Pivots | Where-Object { $_.source -eq 'spo-propertybag' })) {
        $script:Pivots += @{ source = 'spo-propertybag'; table = 'Spo_SitePropertyBag_Current'; nameColumn = 'PropertyKey'; valueColumn = 'PropertyValue'; countColumn = 'SiteId' }
    }
}
Initialize-Engine $config
$script:StoreSource = @{ store = $config['store']; database = $config['database']; paths = @{ driver = $script:paths['driver'] } }      # what the store provider needs; no auth, no tenant value
$config = $null                                          # nothing of the config stays in memory except the values above
if (-not $RunnerScript) { $RunnerScript = Join-Path $PSScriptRoot 'Invoke-Mgg.ps1' }
$pagePath = Join-Path $PSScriptRoot 'console\index.html'
if (-not (Test-Path -LiteralPath $pagePath -PathType Leaf)) { Stop-Console 2 "page not found: $pagePath" }

foreach ($m in 'Mgg.Seal', 'Mgg.Http', 'Mgg.Store', 'Mgg.Collector', 'Mgg.Setup', 'Mgg.SetupProposal', 'Mgg.Notify', 'Mgg.Deliver') {   # Mgg.Http is only read for its connector table (and used by the one sign-in test of Set up, step 5). Mgg.Seal seals and opens sealed text (Configuration, Secrets). Mgg.Setup: the checks of Set up
    try { if ($m -in 'Mgg.Notify', 'Mgg.Deliver', 'Mgg.Store', 'Mgg.Http') { Import-Module (Join-Path $lib "$m.psm1") -DisableNameChecking -Global } else { Import-Module (Join-Path $lib "$m.psm1") -DisableNameChecking } } catch { Stop-Console 2 "module $m could not be loaded: $($_.Exception.Message)" }
}
$script:HttpModule = Get-Module Mgg.Http
try { $script:ProposalSetting = Get-MggProposalSetting -Override $script:ProposalOverride } catch { Stop-Console 2 "config: $($_.Exception.Message)" }
if ($HttpFake) { if (-not (Test-Path -LiteralPath $HttpFake -PathType Leaf)) { Stop-Console 2 'the -HttpFake script was not found' }; . $HttpFake }
function Initialize-Store {
    # The store provider and how to open it, from the config as it is now (called at start, and after Set up wrote the config).
    try { $script:StoreConfig = Resolve-MggStoreConfig -Config $script:StoreSource -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $script:StoreConfig }
    catch { Stop-Init $_.Exception.Message }
    $script:OpenArgs = Get-MggStoreOpenArgs $script:StoreConfig
    $script:StoreSource = $null
    # the demo marker inside the store: read through the provider (Get-MggMeta), whatever the config says; it wins over "demo": false
    # Three outcomes, fail closed: marker present, marker absent, or COULD NOT TELL (the read threw). "Could not tell" is never "not a demo": the console then runs in the third state
    # (DemoSource 'unknown', Demo true for every refusal and every hidden fact) and says why.
    $marker = $null; $readFailed = $false
    $noStoreYet = ($script:StoreConfig.Provider -eq 'sqlite' -and $script:dbPath -and -not (Test-Path -LiteralPath $script:dbPath -PathType Leaf))      # a store file that does not exist yet (Set up has just written the config) has no marker: the first writable open creates it, new
    if (-not $noStoreYet) { try { $a = $script:OpenArgs; $ms = Open-MggStore @a -ReadOnly; try { $marker = Get-MggDemoMarker -Store $ms } finally { Close-MggStore -Store $ms } } catch { $readFailed = $true } }     # Get-MggDemoMarker: object = marker present, $null = absent, EXCEPTION = could not tell (then: demo state unknown)
    $script:DemoSource = Get-MggDemoSource -ConfigDemo $script:ConfigDemo -Marker $marker
    if (-not $script:DemoSource -and $readFailed) { $script:DemoSource = 'unknown' }
    $script:Demo = [bool]$script:DemoSource
    if ($script:Demo -and -not $script:LogsConfigured -and $script:dbPath) { $script:logDir = Join-Path (Split-Path -Parent $script:dbPath) 'logs' }
    $script:storeLabel = if ($script:StoreConfig.Provider -eq 'sqlite') { "database $(Hide-DemoPath $script:dbPath)" } else { "store provider $($script:StoreConfig.Provider)" }
}
if (-not $script:SetupMode) { Initialize-Store }
else { $script:StoreSource = $null; $script:storeLabel = 'not set up yet' }

# ---------------------------------------------------------------- helpers
function Stop-Api([int]$Status, [string]$Message) {
    $ex = [Exception]::new($Message); $ex.Data['Status'] = $Status
    throw $ex
}


function Read-Json($Text) {
    # A JSON object as a hashtable; anything else is a 400.
    if ([string]::IsNullOrWhiteSpace($Text)) { Stop-Api 400 'The request needs a JSON body.' }
    try { $o = $Text | ConvertFrom-Json -AsHashtable -Depth 50 } catch { Stop-Api 400 'The body is not valid JSON.' }
    if ($o -isnot [System.Collections.IDictionary]) { Stop-Api 400 'The body must be a JSON object.' }
    $o
}

function Test-WholeNumber($V) { ($V -is [int] -or $V -is [long]) -or ($V -is [double] -and $V -eq [math]::Floor($V) -and [math]::Abs($V) -lt 1e9) }

function Get-IntParam($Req, [string]$Name, [int]$Default, [int]$Max) {
    $t = $Req.QueryString[$Name]
    if ([string]::IsNullOrEmpty($t)) { return $Default }
    $n = 0
    if (-not [int]::TryParse($t, [ref]$n) -or $n -lt 1 -or $n -gt $Max) { Stop-Api 400 "$Name must be a whole number from 1 to $Max." }
    $n
}

function Get-FeedParam($Req) {
    # optional ?feed=: $null when absent; 404 when unknown
    $f = $Req.QueryString['feed']
    if ([string]::IsNullOrEmpty($f)) { return $null }
    Assert-Feed $f
    $f
}
function Assert-Feed([string]$Name) {
    if ($Name -cnotmatch $FeedPattern -or (@(Get-MggFeed -Store $script:Store -Name $Name)).Count -eq 0) { Stop-Api 404 "There is no feed called '$Name'." }
}

function Test-RunnerLock {
    # $true when a runner holds the store's lock (the provider looks without creating anything and lets go at once).
    $a = $script:OpenArgs
    Test-MggStoreLocked @a
}

function Get-RunnerState {
    $held = Test-RunnerLock
    $info = $null
    try { $t = Get-MggMeta -Store $script:Store -Key 'Runner'; if ($t) { $info = $t | ConvertFrom-Json -AsHashtable; if ($info.startedUtc -is [datetime]) { $info.startedUtc = Get-UtcText $info.startedUtc.ToUniversalTime() } } } catch { }
    $stop = $null -ne (Get-MggMeta -Store $script:Store -Key 'StopRequest')
    $s = [ordered]@{ active = $held; mode = $null; pid = $null; host = $null; startedUtc = $null; stopRequested = $false; died = $false }
    if ($held) {
        $s.stopRequested = $stop
        if ($info) { $s.mode = [string]$info.mode; $s.pid = $info.pid; $s.host = $info.host; $s.startedUtc = [string]$info.startedUtc } else { $s.mode = 'unknown' }
    }
    elseif ($info -and $info.pid) {
        $alive = $null -ne (Get-Process -Id ([int]$info.pid) -ErrorAction SilentlyContinue)
        if (-not $alive) { $s.died = $true; $s.mode = [string]$info.mode; $s.pid = $info.pid; $s.host = $info.host; $s.startedUtc = [string]$info.startedUtc }
    }
    $s
}

# ---------------------------------------------------------------- the console's own log (what the operator changed), hosts, kept results
# In demo mode the machine is the demo store's own invented host, so a page or a screenshot of the demo never carries the operator's machine name.
$script:DemoHost = 'CONTOSO-GRID-1'
$script:OwnHost = if ($script:Demo) { $script:DemoHost } else { (Get-MggHostName) }
function Write-ConsoleLog([string]$What, [System.Collections.IDictionary]$Data) {
    # One line for every change made from the console: <utc> INFO console <what> key=value ..., to the console's output and to today's log (the Log page).
    # Callers give names and non-secret facts only; the whole line passes through Hide-Secrets as well. Control characters and long texts are cut.
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add((Get-UtcText)); $parts.Add('INFO'); $parts.Add('console'); $parts.Add($What)
    if ($Data) {
        foreach ($e in $Data.GetEnumerator()) {
            if ($null -eq $e.Value) { continue }
            $v = ([string]::Format($inv, '{0}', $e.Value)) -replace '[\x00-\x1f\s]+', ' '
            if ($v.Length -gt 200) { $v = $v.Substring(0, 200) + '...' }
            if ($v -eq '' -or $v -match '[\s"=]') { $v = '"' + $v.Replace('"', "'") + '"' }
            $parts.Add("$($e.Key)=$v")
        }
    }
    $line = Hide-Secrets ($parts -join ' ')
    Write-Host $line
    try {
        $null = New-Item -ItemType Directory -Force -Path $logDir
        [IO.File]::AppendAllText((Join-Path $logDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log')), $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
    } catch { }
}

function Read-ConfigFile {
    # The config file as it is on disk now (a new read each time; nothing of it stays in memory).
    try { $c = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 } catch { Stop-Api 500 'The config file cannot be read as JSON now.' }
    if ($c -isnot [System.Collections.IDictionary]) { Stop-Api 500 'The config file is not a JSON object.' }
    $c
}
function Get-HostsAllowed {
    # hosts.allowed of the config: a list of machine names; empty = any host may run
    $c = Read-ConfigFile
    if ($c['hosts'] -isnot [System.Collections.IDictionary]) { return @() }
    @(@($c['hosts']['allowed']) | Where-Object { $_ } | ForEach-Object { [string]$_ })
}
function Test-HostAllowed([string]$Name, $Allowed) { (@($Allowed).Count -eq 0) -or (@($Allowed | Where-Object { $_ -ieq $Name }).Count -gt 0) }

function Get-HostRows {
    # Rows of the host list, or $null when the store provider keeps none (the optional Get-MggHost).
    try { , @(Get-MggHost -Store $script:Store) }
    catch { if ($_.Exception.Message -like '*does not offer*') { $null } else { throw } }
}

function Get-HostsView {
    $rows = Get-HostRows
    $runner = Get-RunnerState
    $allowed = @(Get-HostsAllowed)
    $since = Get-UtcText ([datetime]::UtcNow.AddHours(-24))
    $loads = @{}
    try {
        foreach ($r in @(Get-MggLoadSummary -Store $script:Store -Kind Host -SinceUtc $since)) { if ($r.Host) { $loads[([string]$r.Host).ToLowerInvariant()] = @{ loads = [int]$r.Loads; failed = [int]$r.Failed } } }
    } catch {
        if ($_.Exception.Message -notlike '*does not offer*') { throw }
        foreach ($l in @(Get-MggLoadList -Store $script:Store -Limit 5000)) {
            if (-not $l.Host -or [string]$l.StartedUtc -lt $since) { continue }
            $k = ([string]$l.Host).ToLowerInvariant()
            if (-not $loads.ContainsKey($k)) { $loads[$k] = @{ loads = 0; failed = 0 } }
            $loads[$k].loads++; if ([string]$l.Status -in 'Failed', 'Partial') { $loads[$k].failed++ }
        }
    }
    $byName = [ordered]@{}
    foreach ($r in @($rows)) { if ($r) { $byName[([string]$r.Name).ToLowerInvariant()] = $r } }
    $names = [System.Collections.Generic.List[string]]::new()
    foreach ($r in @($rows)) { if ($r) { $names.Add([string]$r.Name) } }
    foreach ($k in $loads.Keys) { if (-not $byName.Contains($k)) { $names.Add($k) } }
    if (-not $byName.Contains($script:OwnHost.ToLowerInvariant()) -and -not $loads.ContainsKey($script:OwnHost.ToLowerInvariant())) { $names.Add($script:OwnHost) }
    $hosts = @(foreach ($n in ($names | Sort-Object { $_.ToLowerInvariant() })) {
        $k = $n.ToLowerInvariant(); $r = $byName[$k]; $ld = $loads[$k]
        $shown = if ($r) { [string]$r.Name } elseif ($k -eq $script:OwnHost.ToLowerInvariant()) { $script:OwnHost } else { $n }
        [ordered]@{
            name = $shown; own = [bool]($k -eq $script:OwnHost.ToLowerInvariant()); registered = [bool]$r
            enabled = $(if ($r) { [int]$r.Enabled -ne 0 } else { $true })
            firstSeenUtc = $(if ($r) { [string]$r.FirstSeenUtc } else { $null }); lastSeenUtc = $(if ($r) { [string]$r.LastSeenUtc } else { $null })
            note = $(if ($r -and $r.Note) { [string]$r.Note } else { $null }); changedUtc = $(if ($r -and $r.ChangedUtc) { [string]$r.ChangedUtc } else { $null }); changedBy = $(if ($r -and $r.ChangedBy) { [string]$r.ChangedBy } else { $null })
            runnerAlive = [bool]($runner.active -and $runner.host -and ([string]$runner.host).ToLowerInvariant() -eq $k)
            loads24 = $(if ($ld) { $ld.loads } else { 0 }); failed24 = $(if ($ld) { $ld.failed } else { 0 })
            allowed = [bool](Test-HostAllowed $shown $allowed)
        }
    })
    [ordered]@{
        ownHost = $script:OwnHost
        keepsHosts = [bool]($null -ne $rows)
        note = $(if ($null -eq $rows) { 'This store provider keeps no list of hosts, so every host may collect and none can be excluded from here.' } else { $null })
        allowList = [ordered]@{ active = [bool]($allowed.Count -gt 0); hosts = $allowed }
        included = @($hosts | Where-Object { $_.enabled -and $_.allowed }).Count
        runnerActive = [bool]$runner.active
        hosts = $hosts
    }
}

function Set-HostFromBody($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'name', 'enabled', 'note', 'confirmLast') { Stop-Api 400 "Unknown field '$k'. Give name, enabled and/or note, and confirmLast when excluding the last included host." } }
    $name = $Body['name']
    if ($name -isnot [string] -or $name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$') { Stop-Api 400 'name must be a machine name (letters, digits, . _ -, at most 63 characters).' }
    if (-not $Body.Contains('enabled') -and -not $Body.Contains('note')) { Stop-Api 400 'Give enabled, note or both.' }
    if ($Body.Contains('enabled') -and $Body['enabled'] -isnot [bool]) { Stop-Api 400 'enabled must be true or false.' }
    if ($Body.Contains('note') -and $null -ne $Body['note']) {
        if ($Body['note'] -isnot [string] -or $Body['note'].Length -gt 200 -or $Body['note'] -match '[\x00-\x1f]') { Stop-Api 400 'note must be text of at most 200 characters on one line.' }
    }
    if ($Body.Contains('confirmLast') -and $Body['confirmLast'] -isnot [bool]) { Stop-Api 400 'confirmLast must be true or false.' }
    $view = Get-HostsView
    if (-not $view.keepsHosts) { Stop-Api 409 $view.note }
    $cur = @($view.hosts | Where-Object { $_.name -ieq $name })[0]
    if ($Body.Contains('enabled') -and $Body['enabled'] -eq $true -and $view.allowList.active -and -not (Test-HostAllowed $name $view.allowList.hosts)) {
        Stop-Api 400 "That host is not in hosts.allowed, so it cannot be included. Add it to the allow-list first (Configuration), or leave the list empty."
    }
    if ($Body.Contains('enabled') -and $Body['enabled'] -eq $false -and (-not $cur -or ($cur.enabled -and $cur.allowed))) {
        $others = @($view.hosts | Where-Object { $_.name -ine $name -and $_.enabled -and $_.allowed }).Count
        if ($others -eq 0 -and $Body['confirmLast'] -ne $true) { Stop-Api 409 'This is the last included host. Excluding it stops all data collection until a host is included again. Confirm to do it.' }
    }
    $a = @{ Store = $script:Store; Name = $name; ChangedBy = "console on $($script:OwnHost)" }
    if ($Body.Contains('enabled')) { $a['Enabled'] = [bool]$Body['enabled'] }
    if ($Body.Contains('note')) { $a['Note'] = $(if ($null -eq $Body['note'] -or ([string]$Body['note']).Trim() -eq '') { $null } else { ([string]$Body['note']).Trim() }) }
    $null = Set-MggHost @a
    $what = [ordered]@{ host = $name }
    if ($Body.Contains('enabled')) { $what['enabled'] = [bool]$Body['enabled'] }
    if ($Body.Contains('note')) { $what['note'] = $(if ($a['Note']) { 'set' } else { 'cleared' }) }
    Write-ConsoleLog 'host' $what
    $v2 = Get-HostsView
    [ordered]@{ host = @($v2.hosts | Where-Object { $_.name -ieq $name })[0]; included = $v2.included }
}

function Assert-OwnHostMayRun {
    # An operator on an excluded host (or one that is not in hosts.allowed) cannot start a runner from the console: it would collect nothing, or refuse.
    $allowed = @(Get-HostsAllowed)
    if (-not (Test-HostAllowed $script:OwnHost $allowed)) { Stop-Api 409 "This host ($($script:OwnHost)) is not in hosts.allowed, so a runner cannot be started here." }
    $rows = Get-HostRows
    $me = @($rows | Where-Object { $_ -and ([string]$_.Name) -ieq $script:OwnHost })[0]
    if ($me -and [int]$me.Enabled -eq 0) { Stop-Api 409 "This host ($($script:OwnHost)) is excluded from data collection, so a run is refused here. Include it on the Hosts page first." }
}

# "Refresh this pack's kept results": Install-MggReport.ps1 -RefreshKept as a child process, one at a time; the outcome is kept for the page.
$script:KeptJob = $null
$script:KeptLast = $null
function Get-KeptRefreshState {
    $j = $script:KeptJob
    if ($j) {
        if ($j.Process.HasExited) {
            $lines = @()
            # The process can be reported as exited a moment before its redirected output file is closed: a single read then fails on the
            # share lock or finds the file still empty, and the reason of a failure would be lost for good. Read shared, and retry for up to 2 s.
            for ($try = 0; $try -lt 20; $try++) {
                try {
                    $fs = [IO.File]::Open($j.Out, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                    try { $sr = [IO.StreamReader]::new($fs); $lines = @($sr.ReadToEnd() -split "\r?\n" | Where-Object { $_ } | Select-Object -Last 12) } finally { $fs.Dispose() }
                } catch { $lines = @() }
                if ($lines.Count -gt 0) { break }
                Start-Sleep -Milliseconds 100
            }
            try { Remove-Item -LiteralPath $j.Out -Force -ErrorAction SilentlyContinue } catch { }
            $code = $j.Process.ExitCode
            $script:KeptLast = [ordered]@{ pack = $j.Pack; startedUtc = $j.StartedUtc; endedUtc = (Get-UtcText); exitCode = $code; ok = [bool]($code -eq 0); lines = @($lines | ForEach-Object { if ($_.Length -gt 300) { $_.Substring(0, 300) + '...' } else { $_ } }) }
            Write-ConsoleLog 'kept-refresh' ([ordered]@{ pack = $j.Pack; result = $(if ($code -eq 0) { 'done' } else { 'failed' }); exit = $code })
            $script:KeptJob = $null
        }
    }
    [ordered]@{ running = [bool]$script:KeptJob; pack = $(if ($script:KeptJob) { $script:KeptJob.Pack } else { $null }); startedUtc = $(if ($script:KeptJob) { $script:KeptJob.StartedUtc } else { $null }); last = $script:KeptLast }
}
function Start-KeptRefresh([string]$Pack, $Body) {
    if ($Body -and $Body.Count -gt 0) { Stop-Api 400 'This request takes no body fields.' }
    if ($Pack -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or -not (Get-Packs).ContainsKey($Pack)) { Stop-Api 404 "There is no report pack called '$Pack'." }
    $state = Get-KeptRefreshState
    if ($state.running) { Stop-Api 409 "Kept results of '$($state.pack)' are being refreshed. One at a time: wait for it to finish." }
    $script = Join-Path $PSScriptRoot 'Install-MggReport.ps1'
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { Stop-Api 500 'Install-MggReport.ps1 was not found.' }
    $out = Join-Path ([IO.Path]::GetTempPath()) ('mgg-kept-' + (New-RandomHex 6) + '.txt')
    $pwsh = (Get-Process -Id $PID).Path
    $a = @('-NoProfile', '-File', "`"$script`"", '-ConfigPath', "`"$ConfigPath`"", '-Report', $Pack, '-RefreshKept')
    $proc = Start-Process -FilePath $pwsh -ArgumentList $a -WindowStyle Hidden -PassThru -RedirectStandardOutput $out
    $null = $proc.Handle
    $script:KeptJob = @{ Pack = $Pack; Process = $proc; Out = $out; StartedUtc = (Get-UtcText) }
    Write-ConsoleLog 'kept-refresh' ([ordered]@{ pack = $Pack; result = 'started'; pid = $proc.Id })
    [ordered]@{ started = $true; pack = $Pack; pid = $proc.Id }
}

# collectors: header data from the files, parsed again only when a file changes
$script:CollectorCache = @{}
function Get-Collectors {
    $r = @{}
    if (-not (Test-Path -LiteralPath $collectorsDir -PathType Container)) { return $r }
    foreach ($f in @(Get-ChildItem -LiteralPath $collectorsDir -Filter *.ps1 -File)) {
        $stamp = "$($f.LastWriteTimeUtc.Ticks)|$($f.Length)"
        $c = $script:CollectorCache[$f.FullName]
        if (-not $c -or $c.Stamp -ne $stamp) {
            $parsed = $null
            try { $parsed = Read-MggCollectorFile -Path $f.FullName; $parsed.Remove('Code') } catch { }
            $c = @{ Stamp = $stamp; Collector = $parsed }
            $script:CollectorCache[$f.FullName] = $c
        }
        if ($c.Collector) { $r[[string]$c.Collector.Name] = $c.Collector }
    }
    $r
}

function Get-FeedObjects([string]$Name) {
    $rows = @(Get-MggFeed -Store $script:Store -Name $Name)
    $fresh = @{}; foreach ($r in (Get-MggFreshness -Store $script:Store -Kind Feed)) { $fresh[[string]$r.Feed] = $r }
    $visit = @{}; foreach ($r in (Get-MggFreshness -Store $script:Store -Kind Visit)) { $visit[[string]$r.Feed] = $r }
    $nextVisit = @{}; foreach ($r in (Get-MggVisitNextDue -Store $script:Store)) { $nextVisit[[string]$r.Feed] = [string]$r.NextDueUtc }
    $requests = @{}; foreach ($r in @(Get-MggRunRequest -Store $script:Store)) { $requests[[string]$r.Feed] = [string]$r.RequestedUtc }
    $landed = @{}; foreach ($r in (Get-MggFeedTable -Store $script:Store)) { $landed[([string]$r.TableName).ToLowerInvariant()] = $true }
    $hasSettings = @{}; foreach ($r in (Get-MggMetaList -Store $script:Store -Prefix 'Setting:')) { $hasSettings[([string]$r.Key).Substring(8)] = $true }
    $collectors = Get-Collectors
    $setupOff = @{}; foreach ($n0 in @(([string](Get-MggMeta -Store $script:Store -Key 'SetupFeedsOff')) -split ',' | Where-Object { $_ })) { $setupOff[$n0] = $true }
    $readers = @{}; if ($setupOff.Count -gt 0) { foreach ($p in (Get-Packs).Values) { foreach ($t in $p.tables) { if (-not $readers.ContainsKey($t)) { $readers[$t] = [System.Collections.Generic.List[string]]::new() }; $readers[$t].Add($p.name) } } }
    $running = $null
    $now = [datetime]::UtcNow
    foreach ($f in $rows) {
        $n = [string]$f.Name
        $fr = $fresh[$n]; $vf = $visit[$n]; $c = $collectors[$n]
        if ($null -eq $running) { $running = (Test-RunnerLock) }
        $enabled = ([int]$f.Enabled -ne 0)
        $lastStatus = [string]$fr.LastLoadStatus
        $lastError = $fr.LastLoadError
        $state = 'fresh'
        if (-not $enabled) { $state = 'disabled' }
        elseif ($lastStatus -eq 'Running') {
            if ($running) { $state = 'running' } else { $state = 'failing'; $lastError = 'The last run did not finish: the runner stopped.' }
        }
        elseif ($lastStatus -in 'Failed', 'Partial') { $state = 'failing' }
        elseif ($lastStatus -eq 'Held') { $state = 'held' }              # a load that completed but came back far smaller than the previous one: kept out, the previous data stays (acceptShrink)
        elseif ($null -eq $fr.LastLoadId) { $state = $(if ($f.Shape -eq 'visit' -and $vf -and [int]$vf.ItemsPresent -eq 0) { 'waiting' } else { 'never-ran' }) }
        elseif ([int]$fr.IsStale -eq 1) { $state = 'stale' }
        if ($state -in 'fresh') { $lastError = $null }

        # when is it next due
        $dueText = $null
        if ($enabled) {
            if ($f.Shape -in 'sweep', 'delta') {                 # a delta feed is scheduled like a sweep
                $start = ConvertFrom-UtcText $fr.LastCompleteStartedUtc
                $dueText = $(if ($start) { Get-UtcText $start.AddMinutes([int]$f.EffectiveCadenceMinutes) } else { Get-UtcText $now })
            } else { $dueText = $nextVisit[$n] }
        }
        $dueDate = ConvertFrom-UtcText $dueText

        $tables = @(foreach ($t in @($f.Tables)) { [ordered]@{ name = $t; landed = [bool]$landed[$t.ToLowerInvariant()] } })
        $o = [ordered]@{
            name = $n; shape = [string]$f.Shape; connector = [string]$f.Connector
            policy = $(if ($c) { $c.Policy } else { $null }); uri = $(if ($c) { $c.Uri } else { $null })
            description = $(if ($c -and $c.Description) { $c.Description } else { $f.Description })
            enabled = $enabled
            offReason = $(if (-not $enabled -and $setupOff.ContainsKey($n)) { 'not needed by an installed pack' } else { $null })
            neededByPacks = @(if (-not $enabled -and $setupOff.ContainsKey($n)) { @($f.Tables | ForEach-Object { $readers[([string]$_).ToLowerInvariant()] } | Where-Object { $_ } | Sort-Object -Unique) })
            cadence = [ordered]@{ header = [int]$f.CadenceMinutes; override = $(if ($null -ne $f.CadenceOverride) { [int]$f.CadenceOverride } else { $null }); effective = [int]$f.EffectiveCadenceMinutes }
            maxAttempts = [int]$f.MaxAttempts
            completeness = [string]$f.Completeness                    # list | loop | rolling (docs\completeness.md)
            shrink = $(if ($f.Shape -eq 'sweep' -and [string]$f.Completeness -eq 'list') { [ordered]@{ minPercent = $(if ($c -and $null -ne $c.ShrinkMinPercent) { [double]$c.ShrinkMinPercent } else { 50 }); minRows = $(if ($c -and $null -ne $c.ShrinkMinRows) { [int]$c.ShrinkMinRows } else { 20 }); fromHeader = [bool]($c -and ($null -ne $c.ShrinkMinPercent -or $null -ne $c.ShrinkMinRows)) } } else { $null })
            state = $state; lastError = $lastError
            nextDueUtc = $dueText; dueNow = [bool]($dueDate -and $dueDate -le $now)
            freshness = [ordered]@{
                lastCompleteLoadId = $fr.LastCompleteLoadId; lastCompleteStartedUtc = $fr.LastCompleteStartedUtc; lastCompleteEndedUtc = $fr.LastCompleteEndedUtc
                ageMinutes = $fr.AgeMinutes; isStale = [bool]([int]$fr.IsStale -eq 1); rows = $fr.Rows
                lastLoadId = $fr.LastLoadId; lastLoadStatus = $fr.LastLoadStatus; lastLoadStartedUtc = $fr.LastLoadStartedUtc; lastLoadError = $fr.LastLoadError
            }
            visit = $(if ($f.Shape -eq 'visit' -and $vf) { [ordered]@{
                itemsPresent = [int]$vf.ItemsPresent; itemsDone = [int]$vf.ItemsDone; itemsQueued = [int]$vf.ItemsQueued; itemsFailed = [int]$vf.ItemsFailed
                itemsParked = [int]$vf.ItemsParked; itemsNeverSucceeded = [int]$vf.ItemsNeverSucceeded; oldestSuccessUtc = $vf.OldestSuccessUtc } } else { $null })
            tables = $tables
            runRequest = $requests[$n]
            hasConsoleSettings = [bool]$hasSettings[$n]
        }
        $o
    }
}


# ---------------------------------------------------------------- the pipeline: worker -> host -> table -> Grafana
# Report packs: reports\<pack>\ with a views.sql. The landing tables a pack reads (landing-tables.txt), the names of its views and its dashboards
# (the pack's one dashboard set, grafana-generated or grafana: title and uid) are read from the files, parsed again only when a file changes. Nothing is fetched and nothing is written.
$script:PackCache = @{}
function Get-Packs {
    $r = @{}
    if (-not (Test-Path -LiteralPath $reportsDir -PathType Container)) { return $r }
    foreach ($d in @(Get-ChildItem -LiteralPath $reportsDir -Directory)) {
        if ($d.Name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$') { continue }
        $views = Join-Path $d.FullName 'views.sql'
        if (-not (Test-Path -LiteralPath $views -PathType Leaf)) { continue }
        $landing = Join-Path $d.FullName 'landing-tables.txt'
        $set = Get-MggPackDashboardSet -PackPath $d.FullName      # the rule (src\lib\Mgg.PackDashboards.ps1): grafana-generated when the pack is switched, else grafana, never both
        $dash = @($set.Files)
        $stamp = (@(Get-Item -LiteralPath $views) + @(if (Test-Path -LiteralPath $landing -PathType Leaf) { Get-Item -LiteralPath $landing }) + $dash | ForEach-Object { "$($_.FullName)|$($_.LastWriteTimeUtc.Ticks)|$($_.Length)" }) -join ';'
        $c = $script:PackCache[$d.Name]
        if (-not $c -or $c.Stamp -ne $stamp) {
            $tables = [System.Collections.Generic.List[string]]::new()
            if (Test-Path -LiteralPath $landing -PathType Leaf) {
                foreach ($line in [IO.File]::ReadAllLines($landing)) { $m = [regex]::Match($line, '^\s*([A-Za-z][A-Za-z0-9_]*)\s*:'); if ($m.Success) { $tables.Add($m.Groups[1].Value.ToLowerInvariant()) } }
            }
            $viewNames = [System.Collections.Generic.List[string]]::new()
            foreach ($line in [IO.File]::ReadAllLines($views)) { $m = [regex]::Match($line, '(?i)^\s*CREATE\s+VIEW\s+(?:IF\s+NOT\s+EXISTS\s+)?["\[]?([A-Za-z_][A-Za-z0-9_]*)'); if ($m.Success) { $viewNames.Add($m.Groups[1].Value.ToLowerInvariant()) } }
            $tableViews = @{}
            $segments = [regex]::Split([IO.File]::ReadAllText($views), '(?im)^(?=\s*CREATE\s+VIEW\b)')
            foreach ($seg in $segments) {
                $m = [regex]::Match($seg, '(?i)^\s*CREATE\s+VIEW\s+(?:IF\s+NOT\s+EXISTS\s+)?["\[]?([A-Za-z_][A-Za-z0-9_]*)')
                if (-not $m.Success) { continue }
                $body = ($seg -replace '(?m)--.*$', '').ToLowerInvariant()
                foreach ($tn in $tables) {
                    if ($body -match ('\b' + [regex]::Escape($tn) + '(_current)?\b')) {
                        if (-not $tableViews.ContainsKey($tn)) { $tableViews[$tn] = [System.Collections.Generic.List[string]]::new() }
                        $tableViews[$tn].Add($m.Groups[1].Value)
                    }
                }
            }
            $dashboards = @(foreach ($f in $dash) {
                try {
                    $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -AsHashtable -Depth 100
                    if ($j -is [System.Collections.IDictionary] -and $j['uid']) { [ordered]@{ title = [string]$j['title']; uid = [string]$j['uid'] } }
                } catch { }
            })
            $c = @{ Stamp = $stamp; Pack = @{ name = $d.Name; tables = @($tables | Select-Object -Unique); views = @($viewNames | Select-Object -Unique); tableViews = $tableViews; dashboards = $dashboards; dashboardSource = $set.Source; dashboardNote = $set.Note } }
            $script:PackCache[$d.Name] = $c
        }
        $r[$d.Name] = $c.Pack
    }
    $r
}

function Get-DashboardUrl([string]$Uid) {
    # <baseUrl>/d/<uid>; no link when no address is configured or the uid is not a plain id. The console never fetches it.
    if (-not $script:GrafanaBaseUrl -or $Uid -cnotmatch '^[A-Za-z0-9_-]{1,64}$') { return $null }
    $script:GrafanaBaseUrl + '/d/' + $Uid
}

function Get-Pipeline {
    $feeds = @(Get-FeedObjects)
    $runner = Get-RunnerState
    $objects = @{}; foreach ($o in @(Get-MggTableList -Store $script:Store)) { $objects[([string]$o.Name).ToLowerInvariant()] = [string]$o.Type }
    $lastHost = @{}; foreach ($l in @(Get-MggLoadStartByFeed -Store $script:Store)) { $lastHost[[string]$l.Feed] = $l.LastHost }      # LastHost is absent from a provider that does not record the host
    $landed = @{}; foreach ($t in @(Get-MggFeedTable -Store $script:Store)) { $landed[([string]$t.TableName).ToLowerInvariant()] = [string]$t.Feed }
    $keptBy = @{}
    foreach ($k in @(Get-MggKeptResult -Store $script:Store)) {
        $rep = [string]$k.Report
        if (-not $keptBy.ContainsKey($rep)) { $keptBy[$rep] = @{ total = 0; stale = 0; failed = 0; oldestBuiltUtc = $null; newestBuiltUtc = $null } }
        $e = $keptBy[$rep]; $e.total++
        if ([int]$k.Stale -eq 1) { $e.stale++ }
        if ($k.Error) { $e.failed++ }
        if ($k.BuiltUtc -and (-not $e.oldestBuiltUtc -or [string]$k.BuiltUtc -lt $e.oldestBuiltUtc)) { $e.oldestBuiltUtc = [string]$k.BuiltUtc }
        if ($k.BuiltUtc -and (-not $e.newestBuiltUtc -or [string]$k.BuiltUtc -gt $e.newestBuiltUtc)) { $e.newestBuiltUtc = [string]$k.BuiltUtc }
    }
    $packs = Get-Packs
    $packInfo = @{}
    foreach ($p in $packs.Values) {
        $missing = @($p.views | Where-Object { -not $objects.ContainsKey($_) })
        $kp = $keptBy[$p.name]
        $installed = ($p.views.Count -gt 0 -and $missing.Count -eq 0)
        $keptState = if (-not $kp) { 'none' } elseif ($kp.stale -gt 0 -or $kp.failed -gt 0) { 'stale' } else { 'fresh' }
        $packInfo[$p.name] = [ordered]@{
            name = $p.name; installed = $installed; viewsMissing = $missing.Count
            kept = [ordered]@{ state = $keptState; total = $(if ($kp) { $kp.total } else { 0 }); stale = $(if ($kp) { $kp.stale } else { 0 }); failed = $(if ($kp) { $kp.failed } else { 0 }); oldestBuiltUtc = $(if ($kp) { $kp.oldestBuiltUtc } else { $null }); newestBuiltUtc = $(if ($kp) { $kp.newestBuiltUtc } else { $null }) }
            dashboards = @(foreach ($d in $p.dashboards) { [ordered]@{ title = $d.title; uid = $d.uid; url = (Get-DashboardUrl $d.uid) } }); dashboardSource = $p.dashboardSource; dashboardNote = $p.dashboardNote
            tables = @($p.tables)
        }
    }
    $readers = @{}      # lower-case table -> pack names
    foreach ($p in $packs.Values) { foreach ($t in $p.tables) { if (-not $readers.ContainsKey($t)) { $readers[$t] = [System.Collections.Generic.List[string]]::new() }; $readers[$t].Add($p.name) } }

    # The operating numbers of the last 24 hours: one grouped query (Get-MggLoadSummary, optional in the provider contract). A provider without it is read
    # through Get-MggLoadList (the newest 5000 loads) and summed here.
    $cut24 = Get-UtcText ([datetime]::UtcNow.AddHours(-24))
    $ops = @{}
    $opsSource = 'grouped'
    try {
        foreach ($r in @(Get-MggLoadSummary -Store $script:Store -Kind Feed -SinceUtc $cut24 -Since24Utc $cut24)) {
            $ops[[string]$r.Feed] = @{ running = [int]$r.Running; done = [int]$r.Done24; failed = [int]$r.Failed24; lastErrorUtc = $(if ($r.LastFailUtc) { [string]$r.LastFailUtc } else { $null }); lastError = $(if ($r.LastFailUtc) { [string]$r.LastFailError } else { $null }) }
        }
    } catch {
        if ($_.Exception.Message -notlike '*does not offer*') { throw }
        $opsSource = 'list'
        $ops = @{}
        foreach ($l in @(Get-MggLoadList -Store $script:Store -Limit 5000)) {
            $fn = [string]$l.Feed
            if (-not $ops.ContainsKey($fn)) { $ops[$fn] = @{ running = 0; done = 0; failed = 0; lastErrorUtc = $null; lastError = $null } }
            $o = $ops[$fn]
            if ([string]$l.Status -eq 'Running') { $o.running++ }
            if ([string]$l.StartedUtc -ge $cut24) {
                if ([string]$l.Status -eq 'Complete') { $o.done++ } elseif ([string]$l.Status -in 'Failed', 'Partial') { $o.failed++ }
            }
            if (-not $o.lastErrorUtc -and [string]$l.Status -in 'Failed', 'Partial') { $o.lastErrorUtc = $(if ($l.EndedUtc) { [string]$l.EndedUtc } else { [string]$l.StartedUtc }); $o.lastError = [string]$l.Error }
        }
    }
    # hosts the operator has excluded (the Host table; a provider without one has none)
    $excludedHosts = @{}
    $hostRows = Get-HostRows
    foreach ($hr in @(if ($hostRows) { $hostRows })) { if ([int]$hr.Enabled -eq 0) { $excludedHosts[([string]$hr.Name).ToLowerInvariant()] = $true } }
    $names = 'worker', 'host', 'table', 'grafana'
    $lanes = [System.Collections.Generic.List[object]]::new()
    foreach ($f in $feeds) {
        $fr = $f.freshness
        # ---- worker. A disabled feed is not broken: it has its own neutral state, and the other stages show its last known data (see "off" below).
        $w = switch ($f.state) {
            'fresh'     { @('ok', 'Fresh', $null) }
            'running'   { @('ok', 'Running', $null) }
            'disabled'  { @('off', 'Disabled', 'The feed is switched off, so it does not run. Its last known data is shown; it counts as neither healthy nor broken.') }
            'never-ran' { @('none', 'Not collected', 'Never attempted: no run of this feed has finished, so nothing has been collected. This is not a failure.') }
            'waiting'   { @('none', 'Waiting for items', 'A visit feed whose list of items has not been delivered yet: no run has been attempted, so nothing has been collected. This is not a failure.') }
            'stale'     { @('broken', 'Stale', 'The newest complete load is older than twice the cadence.') }
            'held'      { @('broken', 'Held', $(if ($f.lastError) { [string]$f.lastError } else { 'The newest load came back far smaller than the previous one and is held; the previous data is still shown.' })) }
            default     { @('broken', 'Failed', $(if ($f.lastError) { [string]$f.lastError } else { 'The last run failed or ended with errors.' })) }
        }
        $worker = [ordered]@{
            key = 'worker'; state = $w[0]; label = $w[1]; reason = $w[2]
            feedState = $f.state; shape = $f.shape; enabled = $f.enabled; cadenceMinutes = $f.cadence.effective
            lastLoadStatus = $fr.lastLoadStatus; lastLoadUtc = $fr.lastLoadStartedUtc; rows = $fr.rows; error = $f.lastError
            ops = [ordered]@{ runRequested = [bool]$f.runRequest; runningNow = [bool]($f.state -eq 'running'); queued = [bool]($f.enabled -and ($f.runRequest -or $f.dueNow)); done24 = [int]$ops[$f.name].done; failed24 = [int]$ops[$f.name].failed; lastErrorUtc = $ops[$f.name].lastErrorUtc; lastError = $ops[$f.name].lastError; lastSuccessUtc = $fr.lastCompleteStartedUtc; nextDueUtc = $f.nextDueUtc }
            work = $(if ($f.visit) { [ordered]@{ due = $f.visit.itemsQueued; done = $f.visit.itemsDone; failed = $f.visit.itemsFailed; parked = $f.visit.itemsParked; present = $f.visit.itemsPresent } } else { $null })
        }
        # ---- host
        $hostName = $lastHost[$f.name]
        $hostText = if ($null -eq $fr.lastLoadId) { 'no run yet' } elseif ($hostName) { [string]$hostName } else { 'unknown (before this version)' }
        $queued = [bool]($f.enabled -and ($f.runRequest -or $f.dueNow))
        $running = ($f.state -eq 'running')
        $hostExcluded = [bool](($hostName -and $excludedHosts.ContainsKey(([string]$hostName).ToLowerInvariant())) -or ($runner.active -and $runner.host -and $excludedHosts.ContainsKey(([string]$runner.host).ToLowerInvariant())))
        if ($hostExcluded) { $hs = @('off', 'Excluded', "The host that runs this feed is excluded from data collection (Hosts page): it collects nothing until it is included. This is the operator's choice, not a fault.") }
        elseif ($runner.active) { $hs = @('ok', $(if ($running) { 'Running now' } elseif ($queued) { 'Queued' } else { 'Runner alive' }), $null) }
        elseif ($runner.died) { $hs = @('broken', 'Runner died', 'The runner stopped without finishing. Check the Log.') }
        elseif ($script:Demo) { $hs = @('ok', 'Idle', 'Demo store: no runner runs here and nothing is collected, so a feed that is due is not a fault.') }
        elseif ($queued) { $hs = @('broken', 'Runner not alive', 'The feed is due, and no runner is running. Use Start pass.') }
        else { $hs = @('ok', 'Idle', 'No runner is running, and nothing is due.') }
        $hostStage = [ordered]@{
            key = 'host'; state = $hs[0]; label = $hs[1]; reason = $hs[2]
            host = $(if ($hostName) { [string]$hostName } else { $null }); hostText = $hostText; excluded = $hostExcluded
            runnerAlive = [bool]$runner.active; runnerHost = $runner.host; runnerPid = $runner.pid; runnerStartedUtc = $runner.startedUtc; runnerMode = $runner.mode
            runningNow = $running; queued = $queued
        }
        # ---- table. Rows come from two places and the words keep them apart: the ledger reports the rows of the newest complete load (Load.Rows);
        # a table is "landed" when the sink has registered it (FeedTable), which happens when it first wrote a row.
        #   No data yet      no load of the feed has completed
        #   Empty            the newest complete load reported 0 rows (a visit feed: no table holds rows)
        #   Rows not landed  the ledger reports rows, but no table of the feed is registered (the two disagree: a fault)
        $tnames = [System.Collections.Generic.List[string]]::new()
        foreach ($t in @($f.tables)) { if (-not $tnames.Contains([string]$t.name)) { $tnames.Add([string]$t.name) } }
        foreach ($e in $landed.GetEnumerator()) { if ($e.Value -eq $f.name -and -not (@($tnames | Where-Object { $_ -ieq $e.Key }).Count)) { $tnames.Add($e.Key) } }
        $tlist = @(foreach ($n in $tnames) {
            $lk = $n.ToLowerInvariant()
            [ordered]@{ name = $n; landed = [bool]$landed.ContainsKey($lk); currentView = [bool]$objects.ContainsKey($lk + '_current'); readBy = @(if ($readers.ContainsKey($lk)) { $readers[$lk] }) }
        })
        $landedCount = @($tlist | Where-Object { $_.landed }).Count
        $noCurrent = @($tlist | Where-Object { $_.landed -and -not $_.currentView })
        $ledgerRows = if ($null -ne $fr.rows) { [long]$fr.rows } else { 0 }
        $ts = if ($null -eq $fr.lastCompleteLoadId) { @('broken', 'No data yet', 'No load of this feed has completed, so there are no rows yet.') }
              elseif ($f.shape -ne 'visit' -and $ledgerRows -eq 0) { @('broken', 'Empty', 'The newest complete load reported 0 rows.') }
              elseif ($landedCount -eq 0 -and $ledgerRows -gt 0) { @('broken', 'Rows not landed', "The ledger reports $ledgerRows rows in the newest complete load, but no table of this feed is registered in the store. The rows are not there.") }
              elseif ($landedCount -eq 0) { @('broken', 'Empty', 'The feed has loaded, but no table of it holds rows.') }
              elseif ($noCurrent.Count -gt 0) { @('broken', 'No current view', "The view $($noCurrent[0].name)_Current is missing.") }
              elseif ($fr.isStale) { @('broken', 'Old', 'The newest complete load is older than twice the cadence.') }
              else { @('ok', 'Has data', $null) }
        $tableStage = [ordered]@{
            key = 'table'; state = $ts[0]; label = $ts[1]; reason = $ts[2]
            tables = $tlist; landedCount = $landedCount; cadenceMinutes = $f.cadence.effective; rows = $fr.rows; newestCompleteUtc = $fr.lastCompleteStartedUtc; ageMinutes = $fr.ageMinutes
        }
        # ---- Grafana
        $reading = [System.Collections.Generic.List[string]]::new()
        foreach ($t in $tlist) { foreach ($pn in $t.readBy) { if (-not $reading.Contains($pn)) { $reading.Add($pn) } } }
        $plist = @($reading | Sort-Object | ForEach-Object { $packInfo[$_] })
        $dashCount = 0; foreach ($p in $plist) { $dashCount += @($p.dashboards).Count }
        $good = @($plist | Where-Object { $_.installed -and $_.kept.state -ne 'stale' })
        $gs = if ($plist.Count -eq 0) { @('none', 'Not used by a report', 'No report pack reads a table of this feed. That is a fact about use, not a fault.') }
              elseif ($good.Count -gt 0) { @('ok', 'Shown in reports', $null) }
              elseif (@($plist | Where-Object { $_.installed }).Count -gt 0) { @('broken', 'Kept results stale', 'The pack is installed, but its kept results are older than the data. The runner rebuilds them after a pass.') }
              else { @('broken', 'Pack not installed', 'No pack that reads this feed is installed in this store: run Install-MggReport.ps1.') }
        $grafanaStage = [ordered]@{ key = 'grafana'; state = $gs[0]; label = $gs[1]; reason = $gs[2]; packs = $plist; dashboardCount = $dashCount }

        # ---- severity. The line breaks at the first stage that is not healthy; the stages after it wait.
        # A disabled feed is not broken: every stage keeps what it computed (the last known data) but is neutral ("off"), has no severity, and the lane counts as OFF.
        # An excluded host is neutral too, but does not stop the line: the stages after it are judged on the data that is there.
        $stages = @($worker, $hostStage, $tableStage, $grafanaStage)
        $brokenAt = $null; $stopped = $false
        $warnLabels = 'Stale', 'Old', 'Kept results stale'
        if ($f.enabled -and $f.state -in 'never-ran', 'waiting') {      # 'waiting' is a visit feed with no load and no items: never attempted too
            # Never attempted: a neutral class of its own (not a failure, not good). Every stage keeps what it computed (wasState) but says nothing has been collected.
            foreach ($s in $stages) { $s['severity'] = $null; if ($s.key -ne 'worker') { $s['wasState'] = $s.state; $s.state = 'none'; $s.label = 'Not collected'; $s['reason'] = 'This feed has never run, so nothing has been collected yet. This is not a failure.' } }
            $laneSev = 'NOTCOLLECTED'
        } elseif (-not $f.enabled) {
            foreach ($s in $stages) { $s['severity'] = $null; if ($s.key -ne 'worker') { $s['wasState'] = $s.state; $s.state = 'off'; $s['reason'] = $(if ($s.reason) { "Disabled feed, last known state. $($s.reason)" } else { 'The feed is disabled: this is its last known state.' }) } }
            $laneSev = 'OFF'
        } else {
            foreach ($s in $stages) {
                $s['severity'] = $(if ($stopped) { $null } elseif ($s.state -eq 'ok') { 'OK' } elseif ($s.state -in 'off', 'none') { $null } elseif ($s.label -in $warnLabels) { 'WARN' } else { 'FAIL' })
                if ($stopped) { $s.state = 'waiting'; $s.label = 'Waiting'; $s.reason = 'An earlier stage of this line is not healthy.'; continue }
                if ($s.state -eq 'broken') { $brokenAt = $s.key; $stopped = $true }
            }
            $sev = @($stages | ForEach-Object { $_.severity } | Where-Object { $_ })
            $laneSev = if ($sev -contains 'FAIL') { 'FAIL' } elseif ($sev -contains 'WARN') { 'WARN' } elseif ($grafanaStage.state -eq 'none') { 'NOTUSED' } else { 'OK' }      # nothing wrong, but no report reads this feed: neutral, its own count
        }
        $lanes.Add([ordered]@{ feed = $f.name; shape = $f.shape; enabled = $f.enabled; brokenAt = $brokenAt; severity = $laneSev; search = ((@($f.name) + @($tnames) + @($plist | ForEach-Object { $_.name })) -join ' ').ToLowerInvariant(); packs = @($plist | ForEach-Object { $_.name }); stages = $stages })
    }
    $tableFeed = @{}
    foreach ($f in $feeds) { foreach ($t in @($f.tables)) { $tableFeed[([string]$t.name).ToLowerInvariant()] = $f } }
    foreach ($e in $landed.GetEnumerator()) { $fo = @($feeds | Where-Object { $_.name -eq $e.Value })[0]; if ($fo) { $tableFeed[$e.Key] = $fo } }
    $reports = @(foreach ($p in @($packs.Values | Sort-Object { $_.name })) {
        $pi = $packInfo[$p.name]
        $sources = @(foreach ($tn in $p.tables) {
            $fo = $tableFeed[$tn]
            $views = @(if ($p.tableViews.ContainsKey($tn)) { $p.tableViews[$tn] })
            $src = [ordered]@{ table = $tn; views = $views; feed = $null; host = $null; newestUtc = $null; ageMinutes = $null; cadenceMinutes = $null; status = 'OK'; issue = $null }
            if (-not $fo) { $src.status = 'WARN'; $src.issue = $(if ($objects.ContainsKey($tn)) { 'no feed fills this table (it is an empty placeholder)' } else { 'table missing, and no feed fills it' }) }
            else {
                $fr = $fo.freshness
                $src.feed = $fo.name; $src.newestUtc = $fr.lastCompleteStartedUtc; $src.ageMinutes = $fr.ageMinutes; $src.cadenceMinutes = $fo.cadence.effective
                $hn = $lastHost[$fo.name]; $src.host = $(if ($null -eq $fr.lastLoadId) { 'no run yet' } elseif ($hn) { [string]$hn } else { 'unknown (before this version)' })
                if (-not $objects.ContainsKey($tn) -and $null -ne $fr.lastCompleteLoadId) { $src.status = 'FAIL'; $src.issue = 'table missing' }
                elseif ($fo.state -ne 'disabled' -and ($fo.state -eq 'never-ran' -or $null -eq $fr.lastCompleteLoadId -and $fo.state -ne 'failing')) { $src.status = 'NOTCOLLECTED'; $src.issue = 'not collected: the feed has never run (not a failure)' }
                elseif ($fo.state -eq 'held') { $src.status = 'FAIL'; $src.issue = 'newest load held (far smaller than the previous one; the previous data is shown)' + $(if ($fo.lastError) { ': ' + $fo.lastError } else { '' }) }
                elseif ($fo.state -eq 'failing') { $src.status = 'FAIL'; $src.issue = 'failed' + $(if ($fo.lastError) { ': ' + $fo.lastError } else { '' }) }
                elseif ($fo.state -eq 'disabled') { $src.status = 'OFF'; $src.issue = 'the feed is disabled (its last data is shown; this does not count as a fault)' }
                elseif ($null -ne $fr.ageMinutes -and [int]$fr.ageMinutes -gt [int]$fo.cadence.effective) { $src.status = 'WARN'; $src.issue = 'older than its cadence' }
            }
            $src
        })
        $pack = @()
        if (-not $pi.installed) { $pack += [ordered]@{ status = 'FAIL'; issue = 'pack not installed in this store' } }
        if ($pi.kept.failed -gt 0) { $pack += [ordered]@{ status = 'FAIL'; issue = 'a kept result failed to build' } }
        elseif ($pi.kept.state -eq 'stale') { $pack += [ordered]@{ status = 'WARN'; issue = 'kept results older than the data' } }
        $all = @($sources | ForEach-Object { $_.status }) + @($pack | ForEach-Object { $_.status })
        $verdict = if ($all -contains 'FAIL') { 'FAIL' } elseif ($all -contains 'WARN') { 'WARN' } elseif ($all -contains 'NOTCOLLECTED') { 'NOTCOLLECTED' } else { 'OK' }      # NOTCOLLECTED (a feed never run) is neutral; OFF (a disabled feed) is neither
        $newest = @($sources | Where-Object { $_.newestUtc } | ForEach-Object { [string]$_.newestUtc } | Sort-Object -Descending)[0]
        $age = if ($newest) { [int]([datetime]::UtcNow - (ConvertFrom-UtcText $newest)).TotalMinutes } else { $null }
        [ordered]@{
            pack = $p.name; verdict = $verdict; issues = @($all | Where-Object { $_ -in 'FAIL', 'WARN' }).Count; installed = $pi.installed; kept = $pi.kept
            keptBuiltUtc = $pi.kept.newestBuiltUtc; newestDataUtc = $newest; newestAgeMinutes = $age
            counts = [ordered]@{ fail = @($all | Where-Object { $_ -eq 'FAIL' }).Count; warn = @($all | Where-Object { $_ -eq 'WARN' }).Count; ok = @($all | Where-Object { $_ -eq 'OK' }).Count; off = @($all | Where-Object { $_ -eq 'OFF' }).Count; notCollected = @($all | Where-Object { $_ -eq 'NOTCOLLECTED' }).Count }
            canRefreshKept = [bool]($pi.installed -and $pi.kept.total -gt 0)
            packIssues = $pack; sources = $sources; dashboards = $pi.dashboards; dashboardSource = $pi.dashboardSource
            search = ((@($p.name) + @($p.tables) + @($sources | ForEach-Object { $_.feed })) -join ' ').ToLowerInvariant()
        }
    })
    $counters = @(foreach ($n in $names) {
        [ordered]@{
            key = $n
            healthy = @($lanes | Where-Object { (@($_.stages | Where-Object { $_.key -eq $n })[0]).state -eq 'ok' }).Count
            broken = @($lanes | Where-Object { $_.brokenAt -eq $n }).Count
            total = @($lanes | Where-Object { $_.enabled }).Count      # a disabled feed is neither healthy nor broken, so it is not in the count
        }
    })
    [ordered]@{
        generatedUtc = Get-UtcText
        grafanaBaseUrl = $(if ($script:GrafanaBaseUrl) { $script:GrafanaBaseUrl } else { $null })
        opsSource = $opsSource
        keptRefresh = (Get-KeptRefreshState)
        ownHost = $script:OwnHost
        runner = $runner
        counters = $counters
        status = [ordered]@{ fail = @($lanes | Where-Object { $_.severity -eq 'FAIL' }).Count; warn = @($lanes | Where-Object { $_.severity -eq 'WARN' }).Count; ok = @($lanes | Where-Object { $_.severity -eq 'OK' }).Count; off = @($lanes | Where-Object { $_.severity -eq 'OFF' }).Count; total = $lanes.Count; notCollected = @($lanes | Where-Object { $_.severity -eq 'NOTCOLLECTED' }).Count; notUsed = @($lanes | Where-Object { $_.severity -eq 'NOTUSED' }).Count }
        reportStatus = [ordered]@{ fail = @($reports | Where-Object { $_.verdict -eq 'FAIL' }).Count; warn = @($reports | Where-Object { $_.verdict -eq 'WARN' }).Count; ok = @($reports | Where-Object { $_.verdict -eq 'OK' }).Count; total = $reports.Count; notCollected = @($reports | Where-Object { $_.verdict -eq 'NOTCOLLECTED' }).Count }
        reports = $reports
        viewToTable = 'The views named for each table are found by name in the pack''s views.sql; a view that reads the table through another view is not listed.'
        totals = [ordered]@{ lanes = $lanes.Count; broken = @($lanes | Where-Object { $_.brokenAt }).Count; off = @($lanes | Where-Object { -not $_.enabled }).Count; notCollected = @($lanes | Where-Object { $_.severity -eq 'NOTCOLLECTED' }).Count; notUsed = @($lanes | Where-Object { $_.severity -eq 'NOTUSED' }).Count }
        lanes = @($lanes)
        packs = @($packInfo.Values | Sort-Object { $_.name })
    }
}


function Get-PipelineRuns($Req) {
    # Run history per feed, from the load ledger only: one grouped query for the table, one for the sparklines (Get-MggLoadSummary). A provider that
    # lacks that optional function is read through Get-MggLoadList (the newest 20000 loads) and summed here.
    $period = $Req.QueryString['period']; if (-not $period) { $period = '7d' }
    $hours = switch ($period) { '24h' { 24 } '7d' { 168 } '30d' { 720 } default { Stop-Api 400 'period must be 24h, 7d or 30d.' } }
    $now = [datetime]::UtcNow
    $since = Get-UtcText $now.AddHours(-$hours); $since24 = Get-UtcText $now.AddHours(-24)
    $days = @(for ($d = $now.AddHours(-$hours).Date; $d -le $now.Date; $d = $d.AddDays(1)) { $d.ToString('yyyy-MM-dd', $inv) })
    $feedRows = $null; $dayRows = $null; $source = 'grouped'
    try {
        $feedRows = @(Get-MggLoadSummary -Store $script:Store -Kind Feed -SinceUtc $since -Since24Utc $since24)
        $dayRows = @(Get-MggLoadSummary -Store $script:Store -Kind Day -SinceUtc $since)
    } catch {
        if ($_.Exception.Message -notlike '*does not offer*') { throw }
        $source = 'list'
        $agg = @{}; $dd = @{}
        foreach ($l in @(Get-MggLoadList -Store $script:Store -Limit 20000)) {
            $fn = [string]$l.Feed; $st = [string]$l.StartedUtc
            if (-not $agg.ContainsKey($fn)) { $agg[$fn] = [pscustomobject]@{ Feed = $fn; Loads = 0; Loads24 = 0; Complete = 0; WithItemFailures = 0; Failed = 0; AvgSeconds = $null; LastLoadId = $l.LoadId; LastStatus = $l.Status; LastStartedUtc = $l.StartedUtc; LastEndedUtc = $l.EndedUtc; LastError = $l.Error; LastItemsTotal = $l.ItemsTotal; LastItemsDone = $l.ItemsDone; LastItemsFailed = $l.ItemsFailed; _sum = 0.0; _n = 0 } }
            if ($st -lt $since) { continue }
            $a = $agg[$fn]; $a.Loads++
            if ($st -ge $since24) { $a.Loads24++ }
            $sec = $null; $s0 = ConvertFrom-UtcText $l.StartedUtc; $e0 = ConvertFrom-UtcText $l.EndedUtc
            if ($s0 -and $e0) { $sec = ($e0 - $s0).TotalSeconds; $a._sum += $sec; $a._n++ }
            if ($l.Status -eq 'Failed') { $a.Failed++ } elseif ($l.Status -eq 'Partial' -or ($l.Status -eq 'Complete' -and [int]$l.ItemsFailed -gt 0)) { $a.WithItemFailures++ } elseif ($l.Status -eq 'Complete') { $a.Complete++ }
            $k = "$fn|$($st.Substring(0, 10))"
            if (-not $dd.ContainsKey($k)) { $dd[$k] = [pscustomobject]@{ Feed = $fn; Day = $st.Substring(0, 10); Loads = 0; AvgSeconds = $null; Rows = 0; _sum = 0.0; _n = 0 } }
            $x = $dd[$k]; $x.Loads++; $x.Rows += [long]$l.RowCount; if ($null -ne $sec) { $x._sum += $sec; $x._n++ }
        }
        foreach ($a in $agg.Values) { if ($a._n) { $a.AvgSeconds = $a._sum / $a._n } }
        foreach ($x in $dd.Values) { if ($x._n) { $x.AvgSeconds = $x._sum / $x._n } }
        $feedRows = @($agg.Values); $dayRows = @($dd.Values)
    }
    $byFeed = @{}; foreach ($r in $feedRows) { $byFeed[[string]$r.Feed] = $r }
    $byDay = @{}; foreach ($r in $dayRows) { $byDay["$($r.Feed)|$($r.Day)"] = $r }
    $runner = Get-RunnerState
    $requests = @{}; foreach ($q in @(Get-MggRunRequest -Store $script:Store)) { $requests[[string]$q.Feed] = $true }
    $feeds = @(foreach ($f in @(Get-MggFeed -Store $script:Store)) {
        $n = [string]$f.Name; $r = $byFeed[$n]
        $status = 'None'; $hung = $false; $dur = $null; $summary = ''
        if ($r) {
            $a = ConvertFrom-UtcText $r.LastStartedUtc; $b = ConvertFrom-UtcText $r.LastEndedUtc
            $status = switch ([string]$r.LastStatus) {
                'Running' { 'Running' } 'Failed' { 'FAIL' } 'Held' { 'FAIL' } 'Partial' { 'WARN' } 'Abandoned' { 'WARN' }
                default { if ([int]$r.LastItemsFailed -gt 0) { 'WARN' } else { 'OK' } }
            }
            if ($status -eq 'Running') {
                if ($a) { $dur = [int][math]::Max(0, ($now - $a).TotalSeconds) }
                $hung = (-not $runner.active) -or ([string]$f.Shape -ne 'visit' -and $a -and ($now - $a).TotalHours -gt $script:HungHours)
            } elseif ($a -and $b) { $dur = [int][math]::Max(0, ($b - $a).TotalSeconds) }
            $summary = if ($r.LastError) { [string]$r.LastError } elseif ($null -ne $r.LastItemsTotal) { "items: $($r.LastItemsDone) done, $($r.LastItemsFailed) failed of $($r.LastItemsTotal)" } else { '' }
            if ($summary.Length -gt 240) { $summary = $summary.Substring(0, 240) + '...' }
        }
        [ordered]@{
            feed = $n; shape = [string]$f.Shape; enabled = ([int]$f.Enabled -ne 0); runRequested = [bool]$requests[$n]; status = $status; hung = [bool]$hung
            lastStartedUtc = $(if ($r) { [string]$r.LastStartedUtc } else { $null }); lastEndedUtc = $(if ($r -and $r.LastEndedUtc) { [string]$r.LastEndedUtc } else { $null }); durationSeconds = $dur
            loads = $(if ($r) { [int]$r.Loads } else { 0 }); loads24 = $(if ($r) { [int]$r.Loads24 } else { 0 })
            complete = $(if ($r) { [int]$r.Complete } else { 0 }); withItemFailures = $(if ($r) { [int]$r.WithItemFailures } else { 0 }); failed = $(if ($r) { [int]$r.Failed } else { 0 })
            avgSeconds = $(if ($r -and $null -ne $r.AvgSeconds) { [int][math]::Round([double]$r.AvgSeconds) } else { $null })
            spark = @(foreach ($d in $days) { $x = $byDay["$n|$d"]; [ordered]@{ day = $d; loads = $(if ($x) { [int]$x.Loads } else { 0 }); avgSeconds = $(if ($x -and $null -ne $x.AvgSeconds) { [int][math]::Round([double]$x.AvgSeconds) } else { $null }); rows = $(if ($x) { [long]$x.Rows } else { 0 }) } })
            summary = $summary
        }
    })
    $seen = @($feeds | Where-Object { $_.status -ne 'None' })
    [ordered]@{
        period = $period; since = $since; days = $days; runnerAlive = [bool]$runner.active; source = $source
        hungRule = "A load still marked Running is hung when no runner is alive (the lock is free), or, for a sweep or delta feed, when it started more than $($script:HungHours) hours ago. A visit feed is hung only when no runner is alive."
        hungAfterHours = $script:HungHours
        counters = [ordered]@{ ok = @($seen | Where-Object { $_.status -eq 'OK' }).Count; warn = @($seen | Where-Object { $_.status -eq 'WARN' }).Count; fail = @($seen | Where-Object { $_.status -eq 'FAIL' }).Count; running = @($seen | Where-Object { $_.status -eq 'Running' }).Count; hung = @($seen | Where-Object { $_.hung }).Count; total = $seen.Count }
        feeds = $feeds
    }
}

$script:RowCache = @{}
function Get-PipelineTable($Req) {
    # Rows of one landing table in the newest complete load of its feed, counted on request (an index range, not the whole table) and kept
    # until that feed's newest complete load changes. The pipeline answer itself never counts rows.
    $name = $Req.QueryString['name']
    if ([string]::IsNullOrEmpty($name) -or $name -cnotmatch $NamePattern) { Stop-Api 400 'name must be a table name.' }
    $t = @(Get-MggFeedTable -Store $script:Store -Table $name)
    if ($t.Count -eq 0) { Stop-Api 404 "No feed has landed a table called '$name'." }
    $feed = [string]$t[0].Feed; $table = [string]$t[0].TableName
    $fr = @(Get-MggFreshness -Store $script:Store -Kind Feed -Feed $feed)[0]
    $load = $fr.LastCompleteLoadId
    $rows = $null; $cached = $false
    if ($null -ne $load) {
        $key = "$($table.ToLowerInvariant())|$load"
        if ($script:RowCache.ContainsKey($key)) { $rows = $script:RowCache[$key]; $cached = $true }
        else {
            $rows = [long](Get-MggLoadRange -Store $script:Store -Table $table -LoadId ([long]$load)).N
            if ($script:RowCache.Count -gt 500) { $script:RowCache.Clear() }
            $script:RowCache[$key] = $rows
        }
    }
    [ordered]@{ table = $table; feed = $feed; loadId = $load; rows = $rows; cached = $cached; currentView = (Test-MggObject -Store $script:Store -Name ($table + '_Current') -Type 'view') }
}

# ---------------------------------------------------------------- Configuration (read-mostly; a short allow-list of keys can be changed)
# Reads the config file again at each request. Nothing secret is ever returned: application ids and thumbprints only masked to their last 4 characters,
# secret values never, sealed text never (only the name of the setting and whether it opens). Changes: Set-ConfigValue and Invoke-SealFromBody.
function Get-Masked([string]$Value) {
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $t = $Value.Trim()
    if ($t.Length -le 4) { return '********' }                    # too short to show any of it
    '********' + $t.Substring($t.Length - 4)
}
function Get-MaskedMessage([string]$Text) {
    # an error text from a module (the seal module names the thumbprint it could not find): every thumbprint-shaped run masked
    if (-not $Text) { return '' }
    [regex]::Replace($Text, '(?<![0-9A-Fa-f])[0-9A-Fa-f]{40}(?![0-9A-Fa-f])', { param($m) '********' + $m.Value.Substring(36) })
}
function ConvertTo-ThumbprintText([string]$Thumbprint) { ConvertTo-MggThumbprint $Thumbprint }      # the one shared cleaner (Mgg.Runtime.psm1)

function Get-CertificateCheck([string]$Thumbprint) {
    # A local look at the certificate: found in which store, private key, validity, days left. No network, no use of the key.
    $o = [ordered]@{ thumbprint = (Get-Masked $Thumbprint); found = $false; store = $null; hasPrivateKey = $false; validFromUtc = $null; validToUtc = $null; daysLeft = $null; status = 'FAIL'; problem = $null }
    if ($script:Demo) { $o.problem = 'Demo store: the certificate stores of this machine are not looked at.'; return $o }      # a demo page shows no fact about the machine it runs on
    $t = ConvertTo-ThumbprintText $Thumbprint
    if ($t -notmatch '^[0-9A-F]{40}$') { $o.problem = 'The thumbprint is not 40 hexadecimal characters.'; return $o }
    $hit = $null
    foreach ($sn in 'LocalMachine', 'CurrentUser') {
        $c = @(Get-ChildItem -Path "Cert:\$sn\My" -ErrorAction SilentlyContinue | Where-Object { $_.Thumbprint -eq $t }) | Select-Object -First 1
        if ($c -and (-not $hit -or ($c.HasPrivateKey -and -not $hit.Cert.HasPrivateKey))) { $hit = @{ Cert = $c; Store = "$sn\My" } }
    }
    if (-not $hit) { $o.problem = 'The certificate was not found in LocalMachine\My or CurrentUser\My on this machine.'; return $o }
    $c = $hit.Cert
    $o.found = $true; $o.store = $hit.Store; $o.hasPrivateKey = [bool]$c.HasPrivateKey
    $o.validFromUtc = Get-UtcText $c.NotBefore.ToUniversalTime(); $o.validToUtc = Get-UtcText $c.NotAfter.ToUniversalTime()
    $o.daysLeft = [int][math]::Floor(($c.NotAfter.ToUniversalTime() - [datetime]::UtcNow).TotalDays)
    if (-not $o.hasPrivateKey) { $o.problem = 'The certificate is installed, but there is no private key for it on this machine, so it cannot sign.' }
    elseif ($c.NotAfter.ToUniversalTime() -lt [datetime]::UtcNow) { $o.problem = "The certificate expired $([math]::Abs($o.daysLeft)) days ago." }
    elseif ($c.NotBefore.ToUniversalTime() -gt [datetime]::UtcNow) { $o.problem = 'The certificate is not valid yet.' }
    elseif ($o.daysLeft -lt 30) { $o.status = 'WARN'; $o.problem = "The certificate expires in $($o.daysLeft) days." }
    else { $o.status = 'OK' }
    $o
}

function New-AuthRow([string]$Scope, [string]$Name, $Own, $Base) {
    # A connector's own auth overrides the default one; one that names its own sign-in method (a certificate, or a sealed client secret) does not inherit the default one (as Get-MggAuth does).
    $ownMethod = [bool]($Own['thumbprint'] -or $Own['pfxPath'] -or $Own['clientSecret'])
    $src = if ($ownMethod) { $Own } else { $Base }
    $secret = [bool]$src['clientSecret']
    $thumb = if ($secret) { '' } elseif ($Own['thumbprint']) { [string]$Own['thumbprint'] } elseif ($Own['pfxPath']) { '' } else { [string]$Base['thumbprint'] }
    $pfx = if ($secret) { '' } elseif ($Own['pfxPath']) { [string]$Own['pfxPath'] } elseif ($Own['thumbprint']) { '' } else { [string]$Base['pfxPath'] }
    # a client secret is opened by the certificate its sealed text names (or sealCert); that certificate is checked and shown masked, the secret never
    $sealThumb = ''
    if ($secret) {
        $sealThumb = [string]$src['sealCert']
        if (-not $sealThumb -and [string]$src['clientSecret'] -match '^\s*mggseal:v1:([0-9A-Fa-f]{40}):') { $sealThumb = $Matches[1].ToUpperInvariant() }
    }
    $client = if ($Own['clientId']) { [string]$Own['clientId'] } else { [string]$Base['clientId'] }
    $tenant = if ($Own['tenantId']) { [string]$Own['tenantId'] } else { [string]$Base['tenantId'] }
    $chk = if ($thumb) { $thumb } else { $sealThumb }
    [ordered]@{
        scope = $Scope; name = $Name
        method = $(if ($secret) { 'client secret (sealed)' } elseif ($thumb -or $pfx) { 'certificate' } else { 'none' })
        clientSecret = $(if ($secret) { '********' } else { '' })
        clientId = (Get-Masked $client); clientIdOwn = [bool]$Own['clientId']
        tenantId = (Get-Masked $tenant)
        thumbprint = (Get-Masked $(if ($thumb) { $thumb } else { $sealThumb })); thumbprintOwn = [bool]$Own['thumbprint']
        certificate = $(if ($chk) { Get-CertificateCheck $chk } else { $null })
        pfx = $(if ($pfx) { [ordered]@{ configured = $true; fileExists = [bool](Test-Path -LiteralPath (Resolve-Path2 $pfx $configDir $pfx) -PathType Leaf -ErrorAction SilentlyContinue); passwordFromEnvironment = [bool]($Own['pfxPasswordEnv'] -or $Base['pfxPasswordEnv']) } } else { $null })
    }
}
function Get-SignInView($Cfg) {
    if ($script:Demo) { return [ordered]@{ tenantName = [string]$Cfg['tenantName']; status = 'OFF'; demo = $true; auth = @() } }      # a demo config has no sign-in: nothing to check, nothing red
    $rows = [System.Collections.Generic.List[object]]::new()
    $defaultAuth = if ($Cfg['auth'] -is [System.Collections.IDictionary]) { $Cfg['auth'] } else { @{} }
    $rows.Add((New-AuthRow 'default' 'default' $defaultAuth @{}))
    if ($Cfg['connectors'] -is [System.Collections.IDictionary]) {
        foreach ($k in @($Cfg['connectors'].Keys | Sort-Object)) {
            $cn = $Cfg['connectors'][$k]
            if ($cn -is [System.Collections.IDictionary] -and $cn['auth'] -is [System.Collections.IDictionary]) { $rows.Add((New-AuthRow 'connector' ([string]$k) $cn['auth'] $defaultAuth)) }
        }
    }
    $worst = 'OK'
    foreach ($r in $rows) { $s = if ($r.certificate) { $r.certificate.status } else { 'OK' }; if ($s -eq 'FAIL') { $worst = 'FAIL' } elseif ($s -eq 'WARN' -and $worst -ne 'FAIL') { $worst = 'WARN' } }
    [ordered]@{ tenantName = [string]$Cfg['tenantName']; status = $worst; auth = @($rows) }
}

function Hide-ConfigValues($Node, [string]$Name) {
    # a copy of a config node for display: every value under a key named like a secret is [hidden]; sealed text is shown as "(sealed)"
    if ($Node -is [System.Collections.IDictionary]) {
        $o = [ordered]@{}
        foreach ($e in $Node.GetEnumerator()) { $o[[string]$e.Key] = Hide-ConfigValues $e.Value ([string]$e.Key) }
        return $o
    }
    if ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) { return , @(foreach ($x in $Node) { Hide-ConfigValues $x $Name }) }
    if ($Node -is [string] -and $Node.StartsWith('mggseal:')) { return '(sealed)' }
    if ($Name -and (Test-SecretKeyName $Name) -and $null -ne $Node -and "$Node" -ne '') { return '[hidden]' }
    $Node
}

function Get-StoreView($Cfg) {
    $sc = $script:StoreConfig
    $st = if ($Cfg['store'] -is [System.Collections.IDictionary]) { $Cfg['store'] } else { @{} }
    $cfgProvider = if ($st['provider']) { [string]$st['provider'] } else { 'sqlite' }
    $o = [ordered]@{
        provider = $sc.Provider; builtIn = [bool]$sc.BuiltIn
        configuredProvider = $cfgProvider
        providerPath = $(if ($sc.BuiltIn) { $null } else { [string]$sc.ProviderPath })
        configuredProviderPath = $(if ($st['providerPath']) { [string]$st['providerPath'] } else { $null })
        settings = $(if ($st['settings'] -is [System.Collections.IDictionary]) { Hide-ConfigValues $st['settings'] '' } else { [ordered]@{} })
        restartNeeded = [bool]($cfgProvider -ne [string]$sc.Provider -or ($st['providerPath'] -and -not $sc.BuiltIn -and (Resolve-Path2 ([string]$st['providerPath']) $configDir '') -ne [string]$sc.ProviderPath))
    }
    if ($sc.Provider -eq 'sqlite') {
        $info = Get-MggStoreInfo -Store $script:Store
        $o['database'] = (Hide-DemoPath $dbPath); $o['sizeBytes'] = $info.sizeBytes; $o['walBytes'] = $info.walBytes
        if ($info.driver) { $o['driver'] = $info.driver }
    } else {
        $o['providerFile'] = [ordered]@{ path = [string]$sc.ProviderPath; exists = [bool](Test-Path -LiteralPath ([string]$sc.ProviderPath) -PathType Leaf) }
    }
    $o
}

function Test-StoreConnection {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try {
        $a = $script:OpenArgs; $s = Open-MggStore @a
        try { $null = $s } finally { Close-MggStore -Store $s }
        [ordered]@{ ok = $true; milliseconds = [int]$sw.ElapsedMilliseconds; provider = $script:StoreConfig.Provider; message = 'The store was opened and closed.' }
    } catch {
        $m = (Get-MaskedMessage ($_.Exception.Message -replace '\s+', ' ')); if ($m.Length -gt 300) { $m = $m.Substring(0, 300) + '...' }
        [ordered]@{ ok = $false; milliseconds = [int]$sw.ElapsedMilliseconds; provider = $script:StoreConfig.Provider; message = (Hide-Secrets $m) }
    }
}

function Find-ConfigSecrets($Node, [string]$Path, [string]$Name, $Sealed, $Plain) {
    # Keys that start with _example or _note are the example blocks and comments of config\mgg.example.json (and of the demo config made from it): the engine ignores them, so they are not secrets and not checked.
    if ($Node -is [System.Collections.IDictionary]) { foreach ($e in $Node.GetEnumerator()) { if ([string]$e.Key -cmatch '^_(example|note)') { continue }; Find-ConfigSecrets $e.Value ($(if ($Path) { "$Path.$($e.Key)" } else { [string]$e.Key })) ([string]$e.Key) $Sealed $Plain }; return }
    if ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) { $i = 0; foreach ($x in $Node) { Find-ConfigSecrets $x "$Path[$i]" $Name $Sealed $Plain; $i++ }; return }
    if ($Node -isnot [string] -or [string]::IsNullOrWhiteSpace($Node)) { return }
    if ($Node.TrimStart().StartsWith('mggseal:')) { $Sealed.Add(@{ Path = $Path; Text = $Node }) }
    elseif ($Name -and (Test-SecretKeyName $Name)) { $Plain.Add($Path) }
}

function Get-SecretsView($Cfg) {
    $sealed = [System.Collections.Generic.List[object]]::new(); $plain = [System.Collections.Generic.List[string]]::new()
    Find-ConfigSecrets $Cfg '' '' $sealed $plain
    $items = @(foreach ($s in $sealed) {
        $parts = $s.Text.Trim() -split ':'
        $thumbPart = if ($parts.Count -ge 3) { $parts[2] } else { '' }
        $opens = $false; $why = $null
        try { $ss = Unprotect-MggSecret -Name $s.Path -Sealed $s.Text; $ss.Dispose(); $opens = $true }       # opened and thrown away at once
        catch { $why = Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ') }
        [ordered]@{ name = $s.Path; sealedWith = (Get-Masked $thumbPart); opens = $opens; problem = $why }
    })
    $lines = @(foreach ($n in $plain) { [ordered]@{ status = 'FAIL'; name = $n; problem = 'A secret is in the config as plain text. Seal it (the form below, or tools\Protect-MggSecret.ps1).' } })
    $worst = if ($lines.Count) { 'FAIL' } elseif (@($items | Where-Object { -not $_.opens }).Count) { 'WARN' } else { 'OK' }
    [ordered]@{ status = $worst; sealed = $items; plain = $lines }
}

function Pick($Node, [string]$Key, $Default) { if ($Node -is [System.Collections.IDictionary] -and $null -ne $Node[$Key]) { [ordered]@{ value = $Node[$Key]; isDefault = $false } } else { [ordered]@{ value = $Default; isDefault = $true } } }
function Get-ConfigView {
    $cfg = Read-ConfigFile
    $r = if ($cfg['runner'] -is [System.Collections.IDictionary]) { $cfg['runner'] } else { @{} }
    $kept = if ($r.Contains('keptResults') -and $null -ne $r['keptResults']) { [ordered]@{ value = [bool]$r['keptResults']; isDefault = $false } } else { [ordered]@{ value = $true; isDefault = $true } }
    $state = Get-RunnerState
    $bak = @(Get-ChildItem -LiteralPath $configDir -Filter ((Split-Path -Leaf $ConfigPath) + '.*.bak') -File -ErrorAction SilentlyContinue)
    $hungSet = ($cfg['console'] -is [System.Collections.IDictionary] -and $null -ne $cfg['console']['hungAfterHours'])
    [ordered]@{
        demo = [bool]$script:Demo
        demoSource = $script:DemoSource
        configFile = (Hide-DemoPath $ConfigPath); backups = $bak.Count; runnerRunning = [bool]$state.active
        signIn = (Get-SignInView $cfg)
        store = (Get-StoreView $cfg)
        runner = [ordered]@{
            pollSeconds = (Pick $r 'pollSeconds' 60); maxItemsPerPass = (Pick $r 'maxItemsPerPass' 500); keepDays = (Pick $r 'keepDays' 30)
            keptResults = $kept; keptMinMinutes = (Pick $r 'keptMinMinutes' 0); visitBudgetMinutes = (Pick $cfg 'visitBudgetMinutes' 0)
            hungAfterHours = [ordered]@{ value = $script:HungHours; isDefault = [bool](-not $hungSet) }
        }
        grafana = [ordered]@{ baseUrl = $(if ($script:GrafanaBaseUrl) { $script:GrafanaBaseUrl } else { '' }) }
        hosts = [ordered]@{ allowed = @(Get-HostsAllowed) }
        secrets = (Get-SecretsView $cfg)
    }
}

# ---- writing the config: validated, backed up (the newest 10 kept), written to a temporary file and renamed, keys the console does not know kept
function Read-ConfigTree {
    # the config as a tree of ordered objects (key order kept, dates stay text)
    try { $t = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-MggJsonText -Depth 50 } catch { Stop-Api 500 'The config file cannot be read as JSON now; nothing was changed.' }
    if ($t -isnot [pscustomobject]) { Stop-Api 500 'The config file is not a JSON object; nothing was changed.' }
    $t
}
function Set-TreeNode($Tree, [string[]]$Path, $Value, [switch]$Remove) {
    $node = $Tree
    for ($i = 0; $i -lt $Path.Count - 1; $i++) {
        $seg = $Path[$i]; $pr = $node.PSObject.Properties[$seg]
        if (-not $pr) { $node | Add-Member -NotePropertyName $seg -NotePropertyValue ([pscustomobject]@{}); $pr = $node.PSObject.Properties[$seg] }
        if ($pr.Value -isnot [pscustomobject]) { Stop-Api 400 "'$seg' in the config is not an object, so it cannot be changed from here." }
        $node = $pr.Value
    }
    $last = $Path[$Path.Count - 1]; $pr = $node.PSObject.Properties[$last]
    if ($Remove) { if ($pr) { $node.PSObject.Properties.Remove($last) }; return }
    if ($pr) { $pr.Value = $Value } else { $node | Add-Member -NotePropertyName $last -NotePropertyValue $Value }
}
function Save-ConfigTree($Tree) {
    # returns the leaf name of the backup. The new text is parsed again before anything is written; the old file is copied first; the new one is
    # written to a temporary file next to it and moved over it (an atomic rename), so a reader sees the old file or the new one, never half of one.
    $text = ($Tree | ConvertTo-Json -Depth 50) + [Environment]::NewLine
    try { $null = $text | ConvertFrom-Json -AsHashtable -Depth 50 } catch { Stop-Api 500 'The changed config would not be valid JSON; nothing was changed.' }
    $leaf = Split-Path -Leaf $ConfigPath
    $stamp = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss-fff', $inv); $bak = "$ConfigPath.$stamp.bak"
    for ($n = 1; (Test-Path -LiteralPath $bak) -and $n -lt 100; $n++) { $bak = "$ConfigPath.$stamp-$n.bak" }       # two changes in one millisecond
    $tmp = "$ConfigPath.tmp-" + (New-RandomHex 4)
    $hadFile = Test-Path -LiteralPath $ConfigPath -PathType Leaf                # Set up writes the first config: there is nothing to back up then
    if (-not $hadFile) { $bak = $null; $null = New-Item -ItemType Directory -Force -Path $configDir }
    try {
        if ($hadFile) { [IO.File]::Copy($ConfigPath, $bak, $false) }
        [IO.File]::WriteAllText($tmp, $text, [Text.UTF8Encoding]::new($false))
        [IO.File]::Move($tmp, $ConfigPath, $true)
    } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } }
    $old = @(Get-ChildItem -LiteralPath $configDir -Filter "$leaf.*.bak" -File | Sort-Object Name -Descending | Select-Object -Skip 10)
    foreach ($f in $old) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue }
    if ($bak) { Split-Path -Leaf $bak } else { $null }
}

$script:HostNamePattern = '^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$'
function Resolve-ConfigEdit([string]$Key, $Value, $Cfg) {
    # The keys the console may change, and what each one accepts. Anything else is refused. Every error text names the key, never the value.
    if ($Key -cnotmatch '^[A-Za-z0-9._-]{1,80}$') { Stop-Api 400 'key must be the name of a setting, for example runner.pollSeconds.' }
    $r = @{ Key = $Key; Path = @($Key.Split('.')); Restart = 'runner'; Confirm = $false; Kind = 'runner'; Sensitive = $false; Remove = $false; Value = $null; ConfirmText = $null }
    $whole = { param([int]$lo, [int]$hi) if (-not (Test-WholeNumber $Value) -or $Value -lt $lo -or $Value -gt $hi) { Stop-Api 400 "$Key must be a whole number from $lo to $hi." }; [int]$Value }
    switch -Regex ($Key) {
        '^runner\.pollSeconds$'      { $r.Value = & $whole 1 86400; break }
        '^runner\.maxItemsPerPass$'  { $r.Value = & $whole 1 1000000; break }
        '^runner\.keepDays$'         { $r.Value = & $whole 1 3650; break }
        '^runner\.keptMinMinutes$'   { $r.Value = & $whole 0 100000; break }
        '^visitBudgetMinutes$'       { $r.Value = & $whole 0 100000; break }
        '^runner\.keptResults$'      { if ($Value -isnot [bool]) { Stop-Api 400 "$Key must be true or false." }; $r.Value = [bool]$Value; break }
        '^console\.hungAfterHours$'  {
            if (-not (($Value -is [int] -or $Value -is [long] -or $Value -is [double]) -and $Value -ge 1 -and $Value -le 720)) { Stop-Api 400 "$Key must be a number of hours from 1 to 720." }
            $r.Value = $Value; $r.Restart = 'none'; $r.Kind = 'console'; break }
        '^hosts\.allowed$'           {
            if ($Value -isnot [System.Collections.IEnumerable] -or $Value -is [string] -or $Value -is [System.Collections.IDictionary]) { Stop-Api 400 "$Key must be a list of machine names (it may be empty)." }
            $names = @(); foreach ($x in $Value) { if ($x -isnot [string] -or $x -cnotmatch $script:HostNamePattern) { Stop-Api 400 "$Key may hold machine names only (letters, digits, . _ -, at most 63 characters each)." }; if (@($names | Where-Object { $_ -ieq $x }).Count -eq 0) { $names += $x } }
            if ($names.Count -gt 50) { Stop-Api 400 "$Key may hold at most 50 names." }
            $r.Value = [object[]]$names; $r.Kind = 'hosts'
            if ($names.Count -gt 0 -and -not (Test-HostAllowed $script:OwnHost $names)) { $r.Confirm = $true; $r.ConfirmText = "The list does not name this host ($($script:OwnHost)): a runner could not start here, and none could be started from this console. Confirm to save it." }
            break }
        '^grafana\.baseUrl$'         {
            try { $r.Value = ConvertTo-GrafanaBaseUrl $Value } catch { Stop-Api 400 $_.Exception.Message }
            $r.Restart = 'none'; $r.Kind = 'grafana'; break }
        '^(auth|connectors\.([a-z][a-z0-9_-]{0,40})\.auth)\.(clientId|thumbprint)$' {
            $conn = $Matches[2]; $what = $Matches[3]
            if ($conn -and -not ($Cfg['connectors'] -is [System.Collections.IDictionary] -and $Cfg['connectors'][$conn] -is [System.Collections.IDictionary])) { Stop-Api 400 "The config has no connector called '$conn'." }
            if ($Value -isnot [string]) { Stop-Api 400 "$Key must be text." }
            $r.Kind = 'sign-in'; $r.Confirm = $true; $r.Sensitive = $true
            if ($what -eq 'clientId') {
                if ($Value.Trim() -cnotmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { Stop-Api 400 "$Key must be an application (client) id: a GUID." }
                $r.Value = $Value.Trim().ToLowerInvariant()
            } else {
                $t = ConvertTo-ThumbprintText $Value
                if ($t -notmatch '^[0-9A-F]{40}$') { Stop-Api 400 "$Key must be 40 hexadecimal characters." }
                $chk = Get-CertificateCheck $t                                           # verified here, on this machine, before anything is saved
                if (-not $chk.found) { Stop-Api 400 "No certificate with that thumbprint (ending $($chk.thumbprint.Substring(8))) was found in LocalMachine\My or CurrentUser\My on this machine; $Key was not changed." }
                if (-not $chk.hasPrivateKey) { Stop-Api 400 "The certificate ending $($chk.thumbprint.Substring(8)) has no private key on this machine, so it cannot sign; $Key was not changed." }
                $r.Value = $t
            }
            break }
        '^store\.(provider|providerPath)$' {
            if ($Value -isnot [string] -or $Value -match '[\x00-\x1f]' -or $Value.Length -gt 500) { Stop-Api 400 "$Key must be text on one line." }
            $r.Kind = 'store'; $r.Confirm = $true; $r.Restart = 'both'
            if ($Key -eq 'store.provider') { if ($Value -cnotmatch '^[a-z][a-z0-9-]*$') { Stop-Api 400 'store.provider must be a provider name (lower case letters, digits, -): sqlite, or the name of another provider.' }; $r.Value = $Value }
            else {
                if ([string]::IsNullOrWhiteSpace($Value) -or $Value -notmatch '(?i)\.psm1$') { Stop-Api 400 'store.providerPath must be the path of a provider module (a .psm1 file).' }
                $full = Resolve-Path2 $Value $configDir ''
                if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { Stop-Api 400 'The provider file does not exist (a relative path counts from the config file''s folder); store.providerPath was not changed.' }
                $r.Value = $Value.Trim()
            }
            break }
        '^store\.settings\.([A-Za-z][A-Za-z0-9_]{0,40})$' {
            $sk = $Matches[1]
            if (Test-SecretKeyName $sk) { Stop-Api 400 "A setting named like a secret cannot be set here as plain text: seal it (Secrets, Seal a value) as store.settings.$sk." }
            $r.Kind = 'store'; $r.Confirm = $true; $r.Restart = 'both'
            if ($null -eq $Value) { $r.Remove = $true; $r.Value = $null }
            elseif ($Value -is [string]) {
                if ($Value.Length -gt 1000 -or $Value -match '[\x00-\x1f]') { Stop-Api 400 "$Key must be text of at most 1000 characters on one line." }
                if ($Value -match '(?i)(password|pwd|secret|accountkey|sharedaccesskey|token)\s*=') { Stop-Api 400 "$Key looks like it holds a secret (a connection string with a password or key). Seal it instead; a sealed setting is named like a secret, for example store.settings.connectionString." }
                $r.Value = $Value
            }
            elseif ($Value -is [bool] -or $Value -is [int] -or $Value -is [long] -or $Value -is [double]) { $r.Value = $Value }
            else { Stop-Api 400 "$Key must be text, a number or true/false." }
            break }
        default { Stop-Api 400 "That setting cannot be changed from the console. The console changes: runner.pollSeconds, runner.maxItemsPerPass, runner.keepDays, runner.keptResults, runner.keptMinMinutes, visitBudgetMinutes, console.hungAfterHours, hosts.allowed, grafana.baseUrl, the application id and thumbprint of the default sign-in and of a connector, store.provider, store.providerPath, store.settings.<name> (not secrets), and sealed secrets." }
    }
    $r
}

function Get-ConfigNodeValue($Cfg, [string[]]$Path) {
    $n = $Cfg
    foreach ($s in $Path) { if ($n -is [System.Collections.IDictionary] -and $n.Contains($s)) { $n = $n[$s] } else { return $null } }
    $n
}
function Format-ConfigValue($Edit, $V) {
    # what may be shown or logged of a value: identifiers only masked
    if ($null -eq $V) { return $null }
    if ($Edit.Sensitive) { return (Get-Masked ([string]$V)) }
    if ($V -is [System.Collections.IEnumerable] -and $V -isnot [string]) { return (@($V) -join ',') }
    [string]$V
}

function Set-ConfigValue($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'key', 'value', 'confirm') { Stop-Api 400 "Unknown field '$k'. Give key and value (and confirm for a sign-in or store setting)." } }
    if ($Body['key'] -isnot [string] -or -not $Body.Contains('value')) { Stop-Api 400 'Give key (the name of a setting) and value.' }
    if ($Body.Contains('confirm') -and $Body['confirm'] -isnot [bool]) { Stop-Api 400 'confirm must be true or false.' }
    $cfg = Read-ConfigFile
    $edit = Resolve-ConfigEdit $Body['key'] $Body['value'] $cfg
    if ($edit.Confirm -and $Body['confirm'] -ne $true) { Stop-Api 409 $(if ($edit.ConfirmText) { $edit.ConfirmText } else { "This changes the $($edit.Kind) settings of the engine (it can repoint it to another application, certificate or store). Confirm to save it." }) }
    $old = Get-ConfigNodeValue $cfg $edit.Path
    $same = (-not $edit.Remove -and $null -ne $old -and (ConvertTo-Json -InputObject $old -Compress -Depth 5) -ceq (ConvertTo-Json -InputObject $edit.Value -Compress -Depth 5)) -or ($edit.Remove -and $null -eq $old)
    $tree = Read-ConfigTree
    if ($edit.Remove) { Set-TreeNode $tree $edit.Path $null -Remove } else { Set-TreeNode $tree $edit.Path $edit.Value }
    if ($edit.Kind -eq 'store') {         # the store part must still make sense as a whole: the engine's own check, without loading a provider
        $cand = ($tree | ConvertTo-Json -Depth 50) | ConvertFrom-Json -AsHashtable -Depth 50
        try { $null = Resolve-MggStoreConfig -Config $cand -ConfigDir $configDir -RepoDir $repo } catch { Stop-Api 400 ((Get-MaskedMessage $_.Exception.Message) -replace '^config:\s*', 'The store settings would not be valid: ') }
    }
    $state = Get-RunnerState
    $res = [ordered]@{ key = $edit.Key; changed = $false; kind = $edit.Kind; restart = $edit.Restart; runnerRunning = [bool]$state.active; value = (Format-ConfigValue $edit $edit.Value); backup = $null; note = $null }
    if ($same) { $res.note = 'It already has that value; nothing was changed.'; return $res }
    $res.backup = Save-ConfigTree $tree
    $res.changed = $true
    # what takes effect at once
    if ($edit.Key -eq 'console.hungAfterHours') { $script:HungHours = [double]$edit.Value }
    if ($edit.Key -eq 'grafana.baseUrl') { $script:GrafanaBaseUrl = [string]$edit.Value }
    if ($edit.Sensitive) { Add-Secret ([string]$edit.Value) }
    $res.note = switch ($edit.Restart) {
        'none'   { 'It takes effect now.' }
        'runner' { if ($state.active) { 'The runner that is running keeps the old value until it is restarted: Stop it, then Start it. A runner started later uses the new value.' } else { 'A runner started from now on uses the new value.' } }
        default  { 'It takes effect when the runner and the console are started again (they read it at start). Stop the runner, stop the console, start them.' }
    }
    Write-ConsoleLog 'config' ([ordered]@{ key = $edit.Key; from = (Format-ConfigValue $edit $old); to = (Format-ConfigValue $edit $edit.Value); backup = $res.backup; restart = $edit.Restart })
    $res
}

function Invoke-SealFromBody($Body) {
    # Seals a value for a named setting: sealed here with the sign-in certificate, written to the config as sealed text. The value is never logged,
    # never returned, and is not kept: the request body is the only place it was.
    foreach ($k in $Body.Keys) { if ($k -cnotin 'name', 'value') { Stop-Api 400 "Unknown field '$k'. Give name and value." } }
    $name = $Body['name']
    if ($name -isnot [string] -or $name -cnotmatch '^[A-Za-z][A-Za-z0-9_-]{0,40}(\.[A-Za-z][A-Za-z0-9_-]{0,40}){1,5}$') { Stop-Api 400 'name must be the path of a setting in the config, for example connectors.contosoapi.auth.password.' }
    $segs = $name.Split('.')
    if ($segs[0] -cnotin 'connectors', 'store', 'publish', 'collectors', 'exo') { Stop-Api 400 'Only a setting under connectors, store, publish, collectors or exo can be sealed from here.' }
    if (-not (Test-SecretKeyName $segs[-1])) { Stop-Api 400 'A sealed value belongs to a setting whose name says it is a secret (it contains password, secret, token, key or connection string).' }
    $v = $Body['value']
    if ($v -isnot [string] -or $v.Length -lt 1 -or $v.Length -gt 4000) { Stop-Api 400 'value must be text of 1 to 4000 characters.' }
    $cfg = Read-ConfigFile
    $thumb = $null
    if ($segs[0] -eq 'connectors' -and $segs.Count -ge 3) { $thumb = [string](Get-ConfigNodeValue $cfg @('connectors', $segs[1], 'auth', 'thumbprint')) }
    if (-not $thumb) { $thumb = [string](Get-ConfigNodeValue $cfg @('auth', 'thumbprint')) }
    if (-not $thumb) { Stop-Api 400 'The config has no sign-in certificate (auth.thumbprint) to seal with.' }
    $existing = Get-ConfigNodeValue $cfg $segs
    if ($null -ne $existing -and $existing -isnot [string]) { Stop-Api 400 'That setting exists in the config and is not text, so it will not be replaced.' }
    $ss = [securestring]::new()
    try {
        foreach ($ch in $v.ToCharArray()) { $ss.AppendChar($ch) }
        $ss.MakeReadOnly()
        $Body['value'] = $null; $v = $null
        try { $sealed = Protect-MggSecret -Name $name -Secret $ss -Thumbprint $thumb }
        catch { Stop-Api 400 ('The value could not be sealed: ' + (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ')))) }
    } finally { $ss.Dispose() }
    $tree = Read-ConfigTree
    Set-TreeNode $tree $segs $sealed
    $backup = Save-ConfigTree $tree
    $sealed = $null
    $state = Get-RunnerState
    Write-ConsoleLog 'config' ([ordered]@{ key = $name; action = 'sealed'; backup = $backup })
    [ordered]@{ name = $name; sealed = $true; sealedWith = (Get-Masked (ConvertTo-ThumbprintText $thumb)); replaced = [bool]($null -ne $existing -and $existing -ne ''); backup = $backup; restart = 'runner'; runnerRunning = [bool]$state.active
                note = 'The value was sealed with the sign-in certificate and written to the config. It is not shown again. A runner reads it at start.' }
}

# ---------------------------------------------------------------- the endpoints
function Get-DemoStoreInfo {
    $i = Get-MggStoreInfo -Store $script:Store
    if ($script:Demo -and $i -and $i.path) { $i.path = Hide-DemoPath ([string]$i.path) }
    $i
}
function Get-Status {
    $feeds = @(Get-FeedObjects)
    $runner = Get-RunnerState
    [ordered]@{
        consoleVersion = $script:Version
        footer = $script:Product.FooterText
        demo = [bool]$script:Demo
        demoSource = $script:DemoSource
        tenantName = $tenantName
        database = (Get-DemoStoreInfo)
        runnerActive = [bool]$runner.active
        runner = $runner
        newestLoadUtc = Get-MggNewestLoadStart -Store $script:Store
        feeds = [ordered]@{
            total = $feeds.Count
            enabled = @($feeds | Where-Object { $_.enabled }).Count
            stale = @($feeds | Where-Object { $_.state -eq 'stale' }).Count
            failing = @($feeds | Where-Object { $_.state -eq 'failing' }).Count
            held = @($feeds | Where-Object { $_.state -eq 'held' }).Count
            neverRan = @($feeds | Where-Object { $_.state -eq 'never-ran' }).Count
            waiting = @($feeds | Where-Object { $_.state -eq 'waiting' }).Count
            disabled = @($feeds | Where-Object { $_.state -eq 'disabled' }).Count
        }
        items = [ordered]@{
            failed = (Get-MggVisitItemCount -Store $script:Store -Status 'Failed')
            parked = (Get-MggVisitItemCount -Store $script:Store -Status 'Parked')
        }
        pendingRunRequests = @(Get-MggRunRequest -Store $script:Store).Count
    }
}

function Get-Loads($Req) {
    $feed = Get-FeedParam $Req
    $limit = Get-IntParam $Req 'limit' 50 500
    $status = $Req.QueryString['status']
    if ($status -and $status -cnotin 'Running', 'Complete', 'Partial', 'Failed', 'Abandoned', 'Held') { Stop-Api 400 'status must be Running, Complete, Partial, Failed, Held or Abandoned.' }
    $rows = @(Get-MggLoadList -Store $script:Store -Feed $feed -Status $(if ($status) { $status } else { $null }) -Limit $limit)
    [ordered]@{ loads = @(foreach ($r in $rows) {
        $a = ConvertFrom-UtcText $r.StartedUtc; $b = ConvertFrom-UtcText $r.EndedUtc
        [ordered]@{ loadId = $r.LoadId; feed = $r.Feed; status = $r.Status; startedUtc = $r.StartedUtc; endedUtc = $r.EndedUtc
                    durationSeconds = $(if ($a -and $b) { [int][math]::Max(0, ($b - $a).TotalSeconds) } else { $null })
                    rows = $r.RowCount; itemsTotal = $r.ItemsTotal; itemsDone = $r.ItemsDone; itemsFailed = $r.ItemsFailed; error = $r.Error
                    host = $(if ($r.Host) { [string]$r.Host } else { $null }) }      # null: made before the host was recorded (or by a provider that does not record it)
    }) }
}

function Get-Items($Req) {
    $feed = Get-FeedParam $Req
    $limit = Get-IntParam $Req 'limit' 200 1000
    $statuses = @()
    if ($Req.QueryString['status']) {
        $statuses = @($Req.QueryString['status'] -split ',')
        foreach ($s in $statuses) { if ($s -cnotin 'Failed', 'Parked', 'Queued', 'Done') { Stop-Api 400 'status must be Failed, Parked, Queued or Done (or a comma separated list).' } }
    }
    $rows = @(Get-MggVisitItemList -Store $script:Store -Feed $feed -Status $statuses -Limit $limit)
    [ordered]@{ items = @(foreach ($r in $rows) { [ordered]@{ feed = $r.Feed; key = $r.ItemKey; status = $r.Status; attempts = $r.Attempts; dueUtc = $r.DueUtc; lastAttemptUtc = $r.LastAttemptUtc; lastSuccessUtc = $r.LastSuccessUtc; error = $r.Error } }) }
}

function Get-KnownSources {
    $s = [System.Collections.Generic.List[string]]::new()
    foreach ($p in $script:Pivots) { if (-not $s.Contains($p.source)) { $s.Add($p.source) } }
    foreach ($r in (Get-MggSetupSource -Store $script:Store)) { if (-not $s.Contains([string]$r)) { $s.Add([string]$r) } }
    , @($s)
}

function Get-Setup {
    $all = @(Get-MggSetupRow -Store $script:Store)
    $rows = @($all | Where-Object { [string]$_.SetupName -cnotin @($script:RememberedSet.Values) })      # a remembered answer (not now, never) is no column: see the proposals
    $remembered = @($all | Where-Object { [string]$_.SetupName -cin @($script:RememberedSet.Values) })
    [ordered]@{
        rows = @(foreach ($r in $rows) { [ordered]@{ setupName = $r.SetupName; source = $r.Source; propertyKey = $r.PropertyKey; outputName = $r.OutputName; enabled = ([int]$r.Enabled -ne 0) } })
        remembered = @(foreach ($r in $remembered) { [ordered]@{ source = $r.Source; propertyKey = $r.PropertyKey; answer = $(if ([string]$r.SetupName -ceq $script:RememberedSet['never']) { 'never' } else { 'later' }) } })
        sources = (Get-KnownSources)
    }
}

function Get-SetupUnlisted($Req) {
    $source = $Req.QueryString['source']
    if (-not $source) { Stop-Api 400 'source is required, for example spo-propertybag.' }
    $pivot = $script:Pivots | Where-Object { $_.source -ceq $source } | Select-Object -First 1
    if (-not $pivot) { Stop-Api 400 "No pivot is configured for source '$source'." }
    foreach ($id in $pivot.table, $pivot.nameColumn, $pivot.countColumn) { if ($id -and $id -cnotmatch $NamePattern) { Stop-Api 500 'The pivot in the config uses a name that is not a valid identifier.' } }
    $exists = Test-MggObject -Store $script:Store -Name $pivot.table -Type 'any'
    $keys = @()
    if ($exists) {
        $keys = @(Get-MggUnlistedSetupKey -Store $script:Store -Table $pivot.table -NameColumn $pivot.nameColumn -CountColumn $pivot.countColumn -Source $source -Limit 1000)
    }
    [ordered]@{ source = $source; tableExists = $exists; keys = @(foreach ($k in $keys) { [ordered]@{ propertyKey = $k.PropertyKey; sites = [int]$k.Sites } }) }
}

# ---- Setup: proposals (docs\console.md, "Setup: proposals"). The classes and the words come from src\lib\Mgg.SetupProposal.psm1; here only the store reads and the answers.
$script:RememberedSet = @{ later = 'console-later'; never = 'console-never' }          # the SetupName of the rows that remember an answer (PropertySetup, Enabled = 0: never a column)
$script:ProposalFile = Join-Path $repo 'reports\engine\setup-proposals\platform-keys.json'
$script:AttributeFile = Join-Path $repo 'reports\engine\setup-proposals\attribute-sources.json'
$script:AttributeTable = 'Setup_AttributeMeaning'
$script:AttributeColumns = [string[]]@('Source', 'Attribute', 'Meaning', 'Label', 'DecidedBy', 'DecidedOn', 'Note')
$script:Meanings = @(
    @{ id = 'unit'; label = 'The organisational unit' }, @{ id = 'type'; label = 'A type (of user, of mailbox)' }, @{ id = 'location'; label = 'A location' },
    @{ id = 'costcode'; label = 'A cost code' }, @{ id = 'other'; label = 'Something else (you give it a name)' }, @{ id = 'nothing'; label = 'Nothing: do not ask again' }, @{ id = 'later'; label = 'Not now' })

function Get-ProposalSettingView {
    $s = $script:ProposalSetting
    [ordered]@{ maxProposals = $s.MaxProposals; floorPercent = $s.FloorPercent; uniquePercent = $s.UniquePercent; uniqueMinRows = $s.UniqueMinRows; longLength = $s.LongLength; exampleCount = $s.ExampleCount
        where = 'The config, console.setupProposals (maxProposals, floorPercent, uniquePercent, uniqueMinRows, longLength, exampleCount). The defaults apply to what is not set.' }
}

function Get-ProposalPivot($Req) {
    $source = $Req.QueryString['source']
    if (-not $source) { Stop-Api 400 'source is required, for example spo-propertybag.' }
    $pivot = $script:Pivots | Where-Object { $_.source -ceq $source } | Select-Object -First 1
    if (-not $pivot) { Stop-Api 400 "No pivot is configured for source '$source'." }
    foreach ($id in $pivot.table, $pivot.nameColumn, $pivot.countColumn, $pivot.valueColumn) { if ($id -and $id -cnotmatch $NamePattern) { Stop-Api 500 'The pivot in the config uses a name that is not a valid identifier.' } }
    $pivot
}

function Get-RememberedKey($Source) {
    # lower-case key -> 'later' | 'never', from the setup rows that remember an answer
    $m = @{}
    foreach ($r in @(Get-MggSetupRow -Store $script:Store -Source $Source)) {
        foreach ($k in $script:RememberedSet.Keys) { if ([string]$r.SetupName -ceq $script:RememberedSet[$k]) { $m[([string]$r.PropertyKey).ToLowerInvariant()] = $k } }
    }
    $m
}

function ConvertTo-ProfileView($Profile, [long]$Total, $Fact) {
    [ordered]@{ share = [math]::Round($Fact.Share, 4); objects = $Fact.FilledObjects; distinct = $Fact.Distinct; emptyShare = [math]::Round($Fact.EmptyShare, 4); averageLength = [int][math]::Round($Fact.AvgLength)
        examples = @(foreach ($e in @($Profile.Examples)) { [ordered]@{ value = [string]$e.Value; count = [int]$e.Count } }) }
}

function ConvertTo-AsideView($Set, [long]$Total, [int]$Cap = 2000) {
    $order = @(Get-MggProposalClassOrder)
    $groups = @(foreach ($c in $order) { if ([int]$Set.Counts[$c] -gt 0 -and $c -cne 'candidate' -and $c -cne 'decided') { [ordered]@{ class = $c; reason = (Get-MggProposalClassReason $c); count = [int]$Set.Counts[$c] } } })
    $keys = @($Set.Aside | Sort-Object @{ Expression = { $i = [array]::IndexOf($order, $_.Class); if ($i -lt 0) { 99 } else { $i } } }, @{ Expression = { $_.Name } } | Select-Object -First $Cap)
    [ordered]@{ total = @($Set.Aside).Count; groups = $groups; shown = $keys.Count
        keys = @(foreach ($k in $keys) { $f = Get-MggProfileFact $k.Profile $Total; [ordered]@{ name = $k.Name; label = $k.Label; class = $k.Class; reason = $k.Reason; text = $k.Text; profile = (ConvertTo-ProfileView $k.Profile $Total $f) } }) }
}

function Get-SetupProposals($Req) {
    $pivot = Get-ProposalPivot $Req
    $source = $pivot.source
    $exists = Test-MggObject -Store $script:Store -Name $pivot.table -Type 'any'
    $plat = Get-MggPlatformKeyPattern -ShippedPath $script:ProposalFile -LocalPath (Join-Path $configDir 'platform-keys.json')
    $platView = [ordered]@{ asOf = $plat.AsOf; count = @($plat.Patterns).Count; patterns = @(foreach ($p in @($plat.Patterns)) { [ordered]@{ pattern = $p.Pattern; certainty = $p.Certainty; from = $p.From; origin = $p.Origin } }) }
    $noun = if ($pivot.countColumn -cmatch '^(.+)Id$') { $Matches[1].ToLowerInvariant() + 's' } else { 'objects' }
    $out = [ordered]@{ source = $source; tableExists = $exists; noun = $noun; settings = (Get-ProposalSettingView); platform = $platView; totalObjects = 0; proposals = @(); aside = [ordered]@{ total = 0; groups = @(); shown = 0; keys = @() } }
    if (-not $exists) { return $out }
    $valueCol = if ($pivot.valueColumn) { $pivot.valueColumn } else { 'PropertyValue' }
    $prof = Get-MggKeyProfile -Store $script:Store -Table $pivot.table -NameColumn $pivot.nameColumn -ValueColumn $valueCol -CountColumn $pivot.countColumn -Source $source -KeepSetName @($script:RememberedSet.Values) -ExampleCount $script:ProposalSetting.ExampleCount
    $items = @(foreach ($k in @($prof.Keys)) { @{ Name = $k.PropertyKey; Label = $k.PropertyKey; Profile = $k } })
    $set = Get-MggProposalSet -Item $items -TotalObjects $prof.TotalObjects -Setting $script:ProposalSetting -Platform $plat.Patterns -Remembered (Get-RememberedKey $source) -Noun $noun -Kind key
    $out.totalObjects = [long]$prof.TotalObjects
    $out.proposals = @(foreach ($p in $set.Proposals) { $f = Get-MggProfileFact $p.Profile $prof.TotalObjects; [ordered]@{ propertyKey = $p.Name; text = $p.Text; score = [math]::Round($p.Score, 4); profile = (ConvertTo-ProfileView $p.Profile $prof.TotalObjects $f) } })
    $out.aside = ConvertTo-AsideView $set $prof.TotalObjects
    $out.candidates = $set.Candidates
    $out
}

function Set-SetupDecision($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'source', 'propertyKey', 'decision', 'outputName') { Stop-Api 400 "Unknown field '$k'." } }
    $source = $Body['source']; $key = $Body['propertyKey']; $dec = $Body['decision']
    if ($source -isnot [string] -or $source -cnotmatch $FeedPattern -or $source -cnotin (Get-KnownSources)) { Stop-Api 400 'source must be a known source such as spo-propertybag.' }
    if ($key -isnot [string] -or $key.Trim().Length -eq 0 -or $key.Length -gt 255 -or $key -match '[\x00-\x1f]') { Stop-Api 400 'propertyKey must be text of 1 to 255 characters.' }
    if ($dec -cnotin 'use', 'later', 'never', 'again') { Stop-Api 400 'decision must be use, later, never or again.' }
    $key = $key.Trim()
    $have = @(Get-MggSetupRow -Store $script:Store -Source $source | Where-Object { [string]$_.PropertyKey -ieq $key })[0]
    $remembered = $have -and ([string]$have.SetupName -cin @($script:RememberedSet.Values))
    if ($have -and -not $remembered) { Stop-Api 409 'That key is already in the setup.' }
    switch ($dec) {
        'again' {
            if (-not $remembered) { Stop-Api 404 'That key has no remembered answer.' }
            $null = Remove-MggSetupRow -Store $script:Store -Source $source -PropertyKey ([string]$have.PropertyKey)
            return [ordered]@{ source = $source; propertyKey = $key; decision = 'again' }
        }
        'use' { return (Add-SetupRow ([ordered]@{ source = $source; propertyKey = $key; outputName = $Body['outputName'] })) }
        default {
            if ($remembered) { $null = Remove-MggSetupRow -Store $script:Store -Source $source -PropertyKey ([string]$have.PropertyKey) }
            Add-MggSetupRow -Store $script:Store -SetupName $script:RememberedSet[$dec] -Source $source -PropertyKey $key -OutputName ('(' + $dec + ')')
            $null = Set-MggSetupEnabled -Store $script:Store -Source $source -PropertyKey $key -Enabled $false
            [ordered]@{ source = $source; propertyKey = $key; decision = $dec }
        }
    }
}

# ---- Setup: what a column of a directory or mailbox list means (Setup_AttributeMeaning; "the organisational unit" sets the existing entity setting)
function Get-AttributeSourceList {
    if (-not (Test-Path -LiteralPath $script:AttributeFile -PathType Leaf)) { return @() }
    $j = [IO.File]::ReadAllText($script:AttributeFile) | ConvertFrom-Json -AsHashtable
    @($j['sources'])
}

function Get-EntitySettingValue($Name, $Default) {
    foreach ($r in @(Get-MggSetupTableRow -Store $script:Store -Table 'Setup_EntitySetting')) {
        if (([string]$r.Name).Trim() -ieq $Name -and -not [string]::IsNullOrWhiteSpace([string]$r.Value)) { return ([string]$r.Value).Trim() }
    }
    [string]$Default
}

function Get-SetupAttributes {
    $meaningRows = @(Get-MggSetupTableRow -Store $script:Store -Table $script:AttributeTable)
    $settingsLow = [ordered]@{}; foreach ($k in $script:ProposalSetting.Keys) { $settingsLow[$k] = $script:ProposalSetting[$k] }
    $settingsLow.MaxProposals = 1000                                           # the cap of ten counts across all sources, below
    $srcView = [System.Collections.Generic.List[object]]::new(); $decided = [System.Collections.Generic.List[object]]::new()
    $allProps = [System.Collections.Generic.List[object]]::new(); $allAside = [System.Collections.Generic.List[object]]::new()
    $counts = [ordered]@{}; foreach ($c in (Get-MggProposalClassOrder)) { $counts[$c] = 0 }
    foreach ($s in @(Get-AttributeSourceList)) {
        $names = @(foreach ($c in @($s['columns'])) { [string]$c['name'] })
        $labelOf = @{}; foreach ($c in @($s['columns'])) { $labelOf[[string]$c['name']] = [string]$c['label'] }
        $free = @{}; foreach ($c in @($s['columns'])) { if ($c['freeText'] -eq $true) { $free[[string]$c['name']] = $true } }
        $exists = ($names.Count -gt 0) -and (Test-MggObject -Store $script:Store -Name ([string]$s['table']) -Type 'any')
        $entAttr = $null
        if ($s['entitySetting']) { $entAttr = Get-EntitySettingValue ([string]$s['entitySetting']) ([string]$s['entitySettingDefault']) }
        $rem = @{}
        foreach ($mr in @($meaningRows | Where-Object { [string]$_.Source -ceq [string]$s['source'] })) {
            $meaning = [string]$mr.Meaning
            $rem[([string]$mr.Attribute).ToLowerInvariant()] = $(if ($meaning -eq 'later') { 'later' } elseif ($meaning -eq 'nothing') { 'never' } else { 'decided' })
            if ($meaning -notin 'later', 'nothing') { $decided.Add([ordered]@{ source = [string]$s['source']; column = [string]$mr.Attribute; label = $(if ($labelOf.ContainsKey([string]$mr.Attribute)) { $labelOf[[string]$mr.Attribute] } else { [string]$mr.Attribute }); meaning = $meaning; meaningLabel = $(if ($meaning -eq 'other') { [string]$mr.Label } else { ($script:Meanings | Where-Object { $_.id -eq $meaning } | Select-Object -First 1).label }); decidedBy = [string]$mr.DecidedBy; decidedOn = [string]$mr.DecidedOn; note = [string]$mr.Note; takesEffect = ($meaning -eq 'unit' -and [bool]$s['entitySetting'] -and $entAttr -ieq [string]$mr.Attribute) }) }
        }
        if ($entAttr) {
            $col = @($names | Where-Object { $_ -ieq $entAttr })[0]
            if ($col -and -not ($decided | Where-Object { $_.source -ceq [string]$s['source'] -and $_.column -ceq $col })) {
                $decided.Add([ordered]@{ source = [string]$s['source']; column = $col; label = $labelOf[$col]; meaning = 'unit'; meaningLabel = 'The organisational unit'; decidedBy = "the entity setting $($s['entitySetting'])"; decidedOn = ''; note = 'Named by the entity setting (a value that is not set means its default).'; takesEffect = $true })
            }
            if ($col) { $rem[$col.ToLowerInvariant()] = 'decided' }
        }
        $total = 0; $setCounts = $null
        if ($exists) {
            $prof = Get-MggColumnProfile -Store $script:Store -Table ([string]$s['table']) -Column $names -IdColumn ([string]$s['idColumn']) -ExampleCount $script:ProposalSetting.ExampleCount
            $total = [long]$prof.TotalObjects
            $items = @(foreach ($c in @($prof.Columns)) { @{ Name = $c.Column; Label = $labelOf[$c.Column]; FreeText = $free.ContainsKey($c.Column); Profile = $c } })
            $set = Get-MggProposalSet -Item $items -TotalObjects $total -Setting $settingsLow -Remembered $rem -Noun ([string]$s['noun']) -Kind column
            foreach ($p in $set.Proposals) { $f = Get-MggProfileFact $p.Profile $total; $allProps.Add([ordered]@{ source = [string]$s['source']; column = $p.Name; label = $p.Label; text = $p.Text; score = [math]::Round($p.Score, 4); noun = [string]$s['noun']; profile = (ConvertTo-ProfileView $p.Profile $total $f) }) }
            foreach ($a in $set.Aside) { $a.Source = [string]$s['source']; $allAside.Add($a) }
            foreach ($c in @($set.Counts.Keys)) { $counts[$c] = [int]$counts[$c] + [int]$set.Counts[$c] }
            $counts['decided'] = [int]$counts['decided']
        }
        $srcView.Add([ordered]@{ source = [string]$s['source']; title = [string]$s['title']; noun = [string]$s['noun']; table = [string]$s['table']; tableExists = $exists; totalObjects = $total; columns = $names.Count; entitySetting = $s['entitySetting']; entityAttribute = $entAttr; note = [string]$s['note'] })
    }
    $max = [int]$script:ProposalSetting.MaxProposals
    $ranked = @($allProps | Sort-Object @{ Expression = { $_.score }; Descending = $true }, @{ Expression = { $_.source } }, @{ Expression = { $_.column } })
    $props = @($ranked | Select-Object -First $max)
    foreach ($p in @($ranked | Select-Object -Skip $max)) {
        $counts['candidate'] = [int]$counts['candidate'] - 1; $counts['waiting'] = 1 + [int]$counts['waiting']
        $allAside.Add(@{ Source = $p.source; Name = $p.column; Label = $p.label; Class = 'waiting'; Reason = (Get-MggProposalClassReason 'waiting'); Text = $p.text; Profile = @{ Examples = @($p.profile.examples | ForEach-Object { @{ Value = $_.value; Count = $_.count } }); Rows = $null; Filled = [long]$p.profile.objects; Distinct = [long]$p.profile.distinct; AvgLength = [double]$p.profile.averageLength } })
    }
    $order = @(Get-MggProposalClassOrder)
    $asideKeys = @($allAside | Where-Object { $_.Class -ne 'decided' } | Sort-Object @{ Expression = { $i = [array]::IndexOf($order, $_.Class); if ($i -lt 0) { 99 } else { $i } } }, @{ Expression = { $_.Source } }, @{ Expression = { $_.Name } } | Select-Object -First 2000)
    $totals = @{}; foreach ($sv in $srcView) { $totals[$sv.source] = [long]$sv.totalObjects }
    [ordered]@{
        settings = (Get-ProposalSettingView)
        note = 'Only the answer "the organisational unit" takes effect today: it sets the entity setting that names the attribute of a person (docs\entity-dimension.md). The other answers are recorded, with who decided and when, and shown here; using them in rules and reports is later work.'
        meanings = @($script:Meanings | ForEach-Object { [ordered]@{ id = $_.id; label = $_.label } })
        sources = @($srcView)
        proposals = $props
        decided = @($decided)
        aside = [ordered]@{ total = $allAside.Count; shown = $asideKeys.Count
            groups = @(foreach ($c in $order) { if ([int]$counts[$c] -gt 0 -and $c -cne 'decided' -and $c -cne 'candidate') { [ordered]@{ class = $c; reason = (Get-MggProposalClassReason $c); count = [int]$counts[$c] } } })
            keys = @(foreach ($k in $asideKeys) { $tot = [long]$totals[$k.Source]; $f = Get-MggProfileFact $k.Profile $tot; [ordered]@{ source = $k.Source; column = $k.Name; label = $k.Label; class = $k.Class; reason = $k.Reason; text = $k.Text; profile = (ConvertTo-ProfileView $k.Profile $tot $f) } }) }
    }
}

function Set-SetupAttribute($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'source', 'column', 'meaning', 'label') { Stop-Api 400 "Unknown field '$k'." } }
    $src = @(Get-AttributeSourceList | Where-Object { [string]$_['source'] -ceq [string]$Body['source'] })[0]
    if (-not $src) { Stop-Api 400 'source must be one of the sources listed by GET /api/setup/attributes.' }
    $col = @(@($src['columns']) | Where-Object { [string]$_['name'] -ceq [string]$Body['column'] })[0]
    if (-not $col) { Stop-Api 400 'column is not one of the columns asked about for that source.' }
    $meaning = $Body['meaning']
    if ($meaning -isnot [string] -or $meaning -cnotin @($script:Meanings | ForEach-Object { $_.id })) { Stop-Api 400 "meaning must be one of: $((@($script:Meanings | ForEach-Object { $_.id })) -join ', ')." }
    $label = $Body['label']
    if ($meaning -eq 'other') {
        if ($label -isnot [string] -or $label.Trim().Length -eq 0 -or $label.Trim().Length -gt 60 -or $label -match '[\x00-\x1f]') { Stop-Api 400 'label: give the name of the meaning, 1 to 60 characters.' }
        $label = $label.Trim()
    } elseif ($null -ne $label -and $label -ne '') { Stop-Api 400 'label is only for the meaning other.' } else { $label = $null }
    $colName = [string]$col['name']
    $entName = [string]$src['entitySetting']
    $entAttr = $null
    if ($entName) { $entAttr = Get-EntitySettingValue $entName ([string]$src['entitySettingDefault']) }
    if ($entAttr -and $entAttr -ieq $colName -and $meaning -ne 'unit') { Stop-Api 409 "$colName is the organisational unit in the entity setting $entName. Change that setting first." }
    $by = "console on $($script:OwnHost)"; $on = [datetime]::UtcNow.ToString('yyyy-MM-dd', $inv)
    if ($true) {
        if ($meaning -eq 'unit') {
            # one unit per source: an earlier answer "unit" for another column becomes "not now", with a note
            foreach ($r in @(Get-MggSetupTableRow -Store $script:Store -Table $script:AttributeTable | Where-Object { [string]$_.Source -ceq [string]$src['source'] -and [string]$_.Meaning -eq 'unit' -and [string]$_.Attribute -ine $colName })) {
                $null = Set-MggSetupTableRow -Store $script:Store -Table $script:AttributeTable -Columns $script:AttributeColumns -KeyColumn 'Source', 'Attribute' -Values @{ Source = [string]$r.Source; Attribute = [string]$r.Attribute; Meaning = 'later'; Label = $null; DecidedBy = $by; DecidedOn = $on; Note = "Was the organisational unit until $on; replaced by $colName." }
            }
        }
        $note = $null
        if ($meaning -eq 'unit' -and -not $entName) { $note = 'Recorded only: this list has no entity setting.' }
        $null = Set-MggSetupTableRow -Store $script:Store -Table $script:AttributeTable -Columns $script:AttributeColumns -KeyColumn 'Source', 'Attribute' -Values @{ Source = [string]$src['source']; Attribute = $colName; Meaning = $meaning; Label = $label; DecidedBy = $by; DecidedOn = $on; Note = $note }
        if ($meaning -eq 'unit' -and $entName) {
            $null = Set-MggSetupTableRow -Store $script:Store -Table 'Setup_EntitySetting' -Columns @('Name', 'Value') -KeyColumn 'Name' -Values @{ Name = $entName; Value = $colName }
        }
    }
    [ordered]@{ source = [string]$src['source']; column = $colName; meaning = $meaning; label = $label; decidedBy = $by; decidedOn = $on; takesEffect = ($meaning -eq 'unit' -and [bool]$entName) }
}

function Get-LogTail($Req) {
    $n = Get-IntParam $Req 'tail' 200 2000
    $name = 'mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log'
    $file = Join-Path $logDir $name
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return [ordered]@{ file = $name; exists = $false; lines = @() } }
    $fs = [IO.File]::Open($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $len = $fs.Length; $take = [int][math]::Min($len, 262144)
        $null = $fs.Seek($len - $take, [IO.SeekOrigin]::Begin)
        $buf = [byte[]]::new($take); $got = 0
        while ($got -lt $take) { $r = $fs.Read($buf, $got, $take - $got); if ($r -le 0) { break }; $got += $r }
        $text = [Text.Encoding]::UTF8.GetString($buf, 0, $got)
    } finally { $fs.Dispose() }
    $lines = @($text -split "`r?`n" | Where-Object { $_ })
    if ($take -lt $len -and $lines.Count -gt 0) { $lines = @($lines | Select-Object -Skip 1) }      # the first line of a cut is partial
    [ordered]@{ file = $name; exists = $true; lines = @($lines | Select-Object -Last $n) }
}

function Set-FeedSettings($Name, $Body) {
    $allowed = 'enabled', 'cadenceMinutes'
    foreach ($k in $Body.Keys) { if ($k -cnotin $allowed) { Stop-Api 400 "Unknown field '$k'. Use enabled and cadenceMinutes." } }
    if ($Body.Count -eq 0) { Stop-Api 400 'Give enabled, cadenceMinutes or both.' }
    $a = @{ Store = $script:Store; Name = $Name }
    if ($Body.ContainsKey('enabled')) {
        if ($Body['enabled'] -isnot [bool]) { Stop-Api 400 'enabled must be true or false.' }
        $a['Enabled'] = [bool]$Body['enabled']
    }
    if ($Body.ContainsKey('cadenceMinutes')) {
        $c = $Body['cadenceMinutes']
        if ($null -eq $c) { $a['ClearCadence'] = $true }
        elseif ((Test-WholeNumber $c) -and $c -ge 1 -and $c -le 525600) { $a['CadenceMinutes'] = [int]$c }
        else { Stop-Api 400 'cadenceMinutes must be a whole number of minutes from 1 to 525600, or null to use the collector''s own.' }
    }
    Set-MggFeed @a
    if ($a.ContainsKey('Enabled')) {      # a hand change takes the feed over: set-up no longer manages it
        $rec = @(Get-SetupFeedRecord)
        if ($rec -contains $Name) { $left = @($rec | Where-Object { $_ -ne $Name }); if ($left.Count -gt 0) { Set-MggMeta -Store $script:Store -Key 'SetupFeedsOff' -Value ($left -join ',') } else { $null = Remove-MggMeta -Store $script:Store -Key 'SetupFeedsOff' } }
    }
}

function Read-ConfigCollectorSettings([string]$Name) {
    # collectors.<name> of the config file, read now (this function only reads it; the console writes the config only through Configuration and Set up, with a backup)
    try {
        $c = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50
        if ($c['collectors'] -is [System.Collections.IDictionary] -and $c['collectors'][$Name] -is [System.Collections.IDictionary]) { return $c['collectors'][$Name] }
    } catch { }
    @{}
}

function Hide-SettingValues($Value) {
    # A setting whose name suggests a secret is shown as [hidden]; every string also passes through Hide-Secrets with the response.
    if ($Value -is [System.Collections.IDictionary]) {
        $o = [ordered]@{}
        foreach ($e in $Value.GetEnumerator()) { $o[[string]$e.Key] = $(if ([string]$e.Key -match '(?i)secret|password|pwd|token|thumbprint|credential|clientid|apikey') { '[hidden]' } else { Hide-SettingValues $e.Value }) }
        return $o
    }
    if ($Value -is [System.Collections.IEnumerable] -and $Value -isnot [string]) { return , @(foreach ($v in $Value) { Hide-SettingValues $v }) }
    $Value
}

function Get-FeedSettingsView([string]$Name) {
    $config = Read-ConfigCollectorSettings $Name
    $console = @{}; $problem = $null
    try { $console = Get-MggFeedSetting -Store $script:Store -Feed $Name } catch { $problem = 'The settings stored by the console are not valid and are ignored.' }
    $c = (Get-Collectors)[$Name]
    [ordered]@{
        feed = $Name
        headerOnly = [bool]($c -and $c.Uri)
        headerUri = $(if ($c) { $c.Uri } else { $null })
        config = (Hide-SettingValues $config)
        console = (Hide-SettingValues $console)
        effective = (Hide-SettingValues (Merge-MggSetting -Config $config -Console $console))
        problem = $problem
    }
}

function Assert-UriSetting($Collector, $Uri) {
    # A header-only collector's address: relative (starts with /) or absolute https on the connector's own host. The rule is the HTTP module's
    # (BaseUrl of its connector table, read without any call); a connector without a fixed address takes no uri here.
    if ($Uri -isnot [string] -or [string]::IsNullOrWhiteSpace($Uri)) { Stop-Api 400 'uri must be text.' }
    if ($Uri.Length -gt 2000 -or $Uri -match '[\s\\\x00-\x1f]') { Stop-Api 400 'uri must be one address without spaces or backslashes.' }
    $base = & $script:HttpModule { param($c) $script:Connectors[$c].BaseUrl } $Collector.Connector
    if (-not $base) { Stop-Api 400 "The connector '$($Collector.Connector)' has no fixed address, so a uri cannot be set for it here." }
    if ($Uri.StartsWith('/') -and -not $Uri.StartsWith('//')) { return }
    $u = $null
    if ([uri]::TryCreate($Uri, [UriKind]::Absolute, [ref]$u) -and $u.Scheme -eq 'https' -and $u.Host -ieq ([uri]$base).Host) { return }
    Stop-Api 400 "uri must start with / or be an https address on $(([uri]$base).Host)."
}

function Set-FeedSettingsFromBody([string]$Name, $Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'settings') { Stop-Api 400 "Unknown field '$k'. Give settings." } }
    if ($Body['settings'] -isnot [System.Collections.IDictionary]) { Stop-Api 400 'settings must be a JSON object (an empty object clears the console settings).' }
    $s = $Body['settings']
    $json = ConvertTo-Json -InputObject $s -Compress -Depth 20
    if ([Text.Encoding]::UTF8.GetByteCount($json) -gt 16384) { Stop-Api 400 'The settings are larger than 16 KB.' }
    $c = (Get-Collectors)[$Name]
    if ($c -and $c.Uri -and $s.Contains('uri')) { Assert-UriSetting $c $s['uri'] }
    Set-MggFeedSetting -Store $script:Store -Feed $Name -Settings $s
}

function Add-SetupRow($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'source', 'propertyKey', 'outputName') { Stop-Api 400 "Unknown field '$k'." } }
    $source = $Body['source']; $key = $Body['propertyKey']; $out = $Body['outputName']
    if ($source -isnot [string] -or $source -cnotmatch $FeedPattern) { Stop-Api 400 'source must be a source name such as spo-propertybag.' }
    if ($source -cnotin (Get-KnownSources)) { Stop-Api 400 "Unknown source '$source'." }
    if ($key -isnot [string] -or $key.Trim().Length -eq 0 -or $key.Length -gt 255 -or $key -match '[\x00-\x1f]') { Stop-Api 400 'propertyKey must be text of 1 to 255 characters.' }
    if ($out -isnot [string] -or $out -cnotmatch $NamePattern) { Stop-Api 400 'outputName must start with a letter and use only letters, digits and _ (at most 61 characters).' }
    $key = $key.Trim()
    $mem = @(Get-MggSetupRow -Store $script:Store -Source $source | Where-Object { [string]$_.PropertyKey -ieq $key })[0]
    if ($mem -and [string]$mem.SetupName -cin @($script:RememberedSet.Values)) { $null = Remove-MggSetupRow -Store $script:Store -Source $source -PropertyKey ([string]$mem.PropertyKey) }      # picking a key by hand overrides "not now" and "never"
    if (Test-MggSetupRow -Store $script:Store -Source $source -PropertyKey $key) { Stop-Api 409 'That key is already in the setup.' }
    if (Test-MggSetupRow -Store $script:Store -Source $source -OutputName $out) { Stop-Api 409 "The column name '$out' is already used by another key." }
    Add-MggSetupRow -Store $script:Store -SetupName 'console' -Source $source -PropertyKey $key -OutputName $out
    [ordered]@{ setupName = 'console'; source = $source; propertyKey = $key; outputName = $out; enabled = $true }
}

function Set-SetupEnabled($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'source', 'propertyKey', 'enabled') { Stop-Api 400 "Unknown field '$k'." } }
    if ($Body['source'] -isnot [string] -or $Body['propertyKey'] -isnot [string] -or -not $Body['source'] -or -not $Body['propertyKey']) { Stop-Api 400 'source and propertyKey are required.' }
    if ($Body['enabled'] -isnot [bool]) { Stop-Api 400 'enabled must be true or false.' }
    $mem = @(Get-MggSetupRow -Store $script:Store -Source $Body['source'] | Where-Object { [string]$_.PropertyKey -ceq $Body['propertyKey'] })[0]
    if ($mem -and [string]$mem.SetupName -cin @($script:RememberedSet.Values)) { Stop-Api 400 'That row only remembers an answer (not now, never); it is not a column. Add the key to use it.' }
    $n = Set-MggSetupEnabled -Store $script:Store -Source $Body['source'] -PropertyKey $Body['propertyKey'] -Enabled ([bool]$Body['enabled'])
    if ($n -eq 0) { Stop-Api 404 'That key is not in the setup.' }
    [ordered]@{ source = $Body['source']; propertyKey = $Body['propertyKey']; enabled = [bool]$Body['enabled'] }
}

$script:ChildPid = $null
function Start-Runner($Body, [string[]]$ExtraArgs = @()) {
    # $ExtraArgs: only the server adds them (the first collection of Set up: -Feed <chosen feeds> -MaxItems <n>); a request cannot.
    $mode = 'once'
    if ($Body -and $Body.Count -gt 0) {
        foreach ($k in $Body.Keys) { if ($k -cne 'mode') { Stop-Api 400 "Unknown field '$k'. Give mode: once or loop." } }
        if ($Body['mode'] -cnotin 'once', 'loop') { Stop-Api 400 'mode must be once or loop.' }
        $mode = $Body['mode']
    }
    Assert-NotDemo 'starting a runner'
    Assert-OwnHostMayRun
    $state = Get-RunnerState
    if ($state.active) { Stop-Api 409 ("A runner is already running" + $(if ($state.pid) { " (pid $($state.pid), $($state.mode) mode)" } else { '' }) + '. Wait for it, or stop it first.') }
    if ($script:ChildPid -and (Get-Process -Id $script:ChildPid -ErrorAction SilentlyContinue)) { Stop-Api 409 "A runner was started a moment ago (pid $($script:ChildPid)) and is still starting." }
    if (-not (Test-Path -LiteralPath $RunnerScript -PathType Leaf)) { Stop-Api 500 'The runner script was not found.' }
    $pwsh = (Get-Process -Id $PID).Path
    $a = @('-NoProfile', '-File', "`"$RunnerScript`"", '-ConfigPath', "`"$ConfigPath`"")
    if ($mode -eq 'loop') { $a += '-Loop' }
    $a += @($ExtraArgs)
    $p = Start-Process -FilePath $pwsh -ArgumentList $a -WindowStyle Hidden -PassThru
    $script:ChildPid = $p.Id
    [ordered]@{ started = $true; mode = $mode; pid = $p.Id }
}

function Stop-Runner {
    $state = Get-RunnerState
    if (-not $state.active) { Stop-Api 409 'No runner is running.' }
    $t = Get-UtcText
    Set-MggMeta -Store $script:Store -Key 'StopRequest' -Value $t
    [ordered]@{ stopRequested = $true; requestedUtc = $t; note = 'The runner stops after the item it is working on.' }
}

# ---------------------------------------------------------------- Set up (first start): docs\console.md, "Set up"
# Nine steps, one per screen. The server holds the state ($script:Wiz) and keeps it in a small file next to the config (<config>.setup-state.json: names, ids, the
# choices; no secret and no private key; the page gets ids and thumbprints masked), so a reload of the page loses nothing. Every step is checked here before the page
# lets the operator go on. Nothing is sent anywhere except by Invoke-WizardSignIn (step 5, one button) and Start-WizardRestore (step 1, one button, says what it downloads).
$script:WizStateFile = Join-Path $configDir (([IO.Path]::GetFileNameWithoutExtension($ConfigPath)) + '.setup-state.json')
$script:Wiz = $null
$script:WizSteps = @('This machine', 'Tenant and application', 'Certificate', 'What to collect', 'Test sign-in', 'Store', 'Pace', 'Write the config', 'Grafana')
$script:WizRestore = $null
$script:WizRestoreLast = $null
$script:WizInstall = $null
function Get-WizardDefaultStore { Join-Path $repo 'store\mgg.db' }

function New-WizardState {
    [ordered]@{
        step = 1; machineOk = $false
        tenantName = ''; tenantId = ''; clientId = ''
        thumbprint = ''; certSource = ''; cerPath = ''; certSubject = ''
        packs = @()
        signIn = [ordered]@{ ran = $false; ok = $false; skipped = $false; apis = @() }
        storePath = ''; providerName = ''; providerPath = ''; storeOk = $false
        profile = 'balanced'; adaptive = $false
        finished = $false
    }
}
function Save-WizardState {
    $w = $script:Wiz
    try {
        $null = New-Item -ItemType Directory -Force -Path $configDir
        [IO.File]::WriteAllText($script:WizStateFile, ((ConvertTo-Json -InputObject $w -Depth 6) + [Environment]::NewLine), [Text.UTF8Encoding]::new($false))
    } catch { Write-ConsoleLog 'setup' ([ordered]@{ action = 'state-not-saved'; reason = 'the state file cannot be written' }) }
}
function Remove-WizardStateFile { if (Test-Path -LiteralPath $script:WizStateFile) { Remove-Item -LiteralPath $script:WizStateFile -Force -ErrorAction SilentlyContinue } }
function Add-WizardSecrets { foreach ($v in $script:Wiz.tenantId, $script:Wiz.clientId, $script:Wiz.thumbprint) { if ($v) { Add-Secret ([string]$v) } } }

function Initialize-Wizard {
    # The state from the state file when there is one (its values are checked again, it is only a file), else from the config (Set up opened again), else empty.
    $w = New-WizardState
    $saved = $null
    if (Test-Path -LiteralPath $script:WizStateFile -PathType Leaf) { try { $saved = [IO.File]::ReadAllText($script:WizStateFile) | ConvertFrom-Json -AsHashtable -Depth 6 } catch { $saved = $null } }
    if ($saved -is [System.Collections.IDictionary]) {
        if ($saved['tenantName'] -is [string] -and (Test-MggTenantName $saved['tenantName'])) { $w.tenantName = $saved['tenantName'] }
        if ($saved['tenantId'] -is [string] -and (Test-MggTenantIdentifier $saved['tenantId'])) { $w.tenantId = $saved['tenantId'] }
        if ($saved['clientId'] -is [string] -and (Test-MggGuid $saved['clientId'])) { $w.clientId = $saved['clientId'] }
        if ($saved['thumbprint'] -is [string] -and $saved['thumbprint'] -cmatch '^[0-9A-F]{40}$') { $w.thumbprint = $saved['thumbprint']; $w.certSource = [string]$saved['certSource'] }
        if ($saved['cerPath'] -is [string] -and $saved['cerPath'].Length -lt 400) { $w.cerPath = $saved['cerPath'] }
        if ($saved['certSubject'] -is [string] -and $saved['certSubject'] -cmatch '^[A-Za-z0-9=,. _?-]{0,100}$') { $w.certSubject = $saved['certSubject'] }
        $known = Get-Packs
        $w.packs = @(@($saved['packs']) | Where-Object { $_ -is [string] -and $known.ContainsKey($_) } | Select-Object -Unique)
        if ($saved['signIn'] -is [System.Collections.IDictionary]) {
            $s = $saved['signIn']
            $w.signIn = [ordered]@{ ran = [bool]$s['ran']; ok = [bool]$s['ok']; skipped = [bool]$s['skipped']; apis = @(@($s['apis']) | Where-Object { $_ -is [System.Collections.IDictionary] } | ForEach-Object { [ordered]@{ api = [string]$_['api']; ok = [bool]$_['ok']; kind = [string]$_['kind'] } }) }
        }
        if ($saved['storePath'] -is [string] -and $saved['storePath'].Length -lt 400) { $w.storePath = $saved['storePath']; $w.storeOk = [bool]$saved['storeOk'] }
        if ($saved['providerName'] -is [string] -and $saved['providerName'] -cmatch '^[a-z][a-z0-9-]{0,40}$') { $w.providerName = $saved['providerName'] }
        if ($saved['providerPath'] -is [string] -and $saved['providerPath'].Length -lt 400) { $w.providerPath = $saved['providerPath'] }
        if ($saved['profile'] -cin 'gentle', 'balanced', 'aggressive') { $w.profile = $saved['profile'] }
        $w.adaptive = [bool]$saved['adaptive']
        $w.machineOk = [bool]$saved['machineOk']; $w.finished = [bool]$saved['finished']
        if ($saved['step'] -is [int] -or $saved['step'] -is [long]) { $w.step = [math]::Max(1, [math]::Min(9, [int]$saved['step'])) }
    }
    elseif (-not $script:SetupMode) {
        # Set up opened again on a config that works: start from what it says (the page shows ids masked)
        try {
            $c = Read-ConfigFile
            $w.tenantName = [string]$c['tenantName']
            if ($c['auth'] -is [System.Collections.IDictionary]) {
                if (Test-MggTenantIdentifier ([string]$c['auth']['tenantId'])) { $w.tenantId = [string]$c['auth']['tenantId'] }
                if (Test-MggGuid ([string]$c['auth']['clientId'])) { $w.clientId = [string]$c['auth']['clientId'] }
                $t = ConvertTo-ThumbprintText ([string]$c['auth']['thumbprint']); if ($t -cmatch '^[0-9A-F]{40}$') { $w.thumbprint = $t; $w.certSource = 'config' }
            }
            if ($script:dbPath) { $w.storePath = $script:dbPath; $w.storeOk = $true }
        } catch { }
    }
    $script:Wiz = $w
    Add-WizardSecrets
}

function Get-WizardStorePath { if ($script:Wiz.storePath) { $script:Wiz.storePath } else { Get-WizardDefaultStore } }
function Get-WizardPackList {
    $packs = Get-Packs
    $coll = @(Get-MggCollectorHeaders $collectorsDir)
    foreach ($n in @($packs.Keys | Sort-Object)) {
        $feeds = @(Get-MggPackFeed -PackTable @($packs[$n].tables) -Collector $coll)
        $apis = @($coll | Where-Object { $feeds -contains $_.Name } | ForEach-Object { [string]$_.Header['connector'] } | Select-Object -Unique)
        [ordered]@{ name = $n; text = (Get-MggPackText $n); feeds = $feeds; apis = $apis; alwaysInstalled = [bool]($n -eq 'home'); needsExchange = [bool]($apis -contains 'exo') }
    }
}
function Get-WizardFeeds {
    $packs = Get-Packs; $coll = @(Get-MggCollectorHeaders $collectorsDir)
    $tables = @(foreach ($p in $script:Wiz.packs) { if ($packs.ContainsKey($p)) { @($packs[$p].tables) } })
    if ($tables.Count -eq 0) { return @() }
    @(Get-MggPackFeed -PackTable $tables -Collector $coll)
}
function Get-WizardDone {
    $w = $script:Wiz
    $d = [ordered]@{}
    $d['1'] = [bool]$w.machineOk
    $d['2'] = [bool]($w.tenantName -and $w.tenantId -and $w.clientId)
    $cc = $null; if ($w.thumbprint) { $cc = Get-CertificateCheck $w.thumbprint }
    $d['3'] = [bool]($cc -and $cc.found -and $cc.hasPrivateKey -and $cc.status -ne 'FAIL')
    $d['4'] = [bool](@($w.packs).Count -gt 0)
    $d['5'] = [bool]($w.signIn.ok -or $w.signIn.skipped)
    $d['6'] = [bool]$w.storeOk
    $d['7'] = [bool]($d['1'] -and $d['2'] -and $d['3'] -and $d['4'] -and $d['5'] -and $d['6'])      # the pace has a default (balanced); it counts as answered once the steps before it are done
    $d['8'] = [bool]$w.finished
    $d['9'] = $false
    $d
}
$script:WizSignInLast = $null                                  # the full answer of the last test, in memory only (the state file keeps only ok / kind per API)
function Reset-WizardSignIn { $script:Wiz.signIn = [ordered]@{ ran = $false; ok = $false; skipped = $false; apis = @() }; $script:WizSignInLast = $null }

function Get-WizardView {
    $w = $script:Wiz
    $done = Get-WizardDone
    $coll = @(Get-MggCollectorHeaders $collectorsDir)
    $feeds = @(Get-WizardFeeds)
    $plan = if ($feeds.Count) { Get-MggPermissionPlan -Collector $coll -Feed $feeds } else { [ordered]@{ permissions = @(); notes = @(); apis = @() } }
    $cert = if ($w.thumbprint) { Get-CertificateCheck $w.thumbprint } else { $null }
    $storePath = Get-WizardStorePath
    [ordered]@{
        setupMode = [bool]$script:SetupMode; demo = [bool]$script:Demo; configFile = (Hide-DemoPath $ConfigPath); configExists = [bool](Test-Path -LiteralPath $ConfigPath -PathType Leaf)
        hostName = $script:OwnHost; elevated = [bool](Test-MggElevated); windows = [bool]($IsWindows -or $null -eq $IsWindows)
        steps = @(for ($i = 0; $i -lt 9; $i++) { [ordered]@{ n = $i + 1; title = $script:WizSteps[$i]; done = [bool]$done["$($i + 1)"] } })
        step = $w.step; finished = [bool]$w.finished
        data = [ordered]@{
            tenantName = $w.tenantName; tenantNameGuess = (Get-MggTenantNameGuess $w.tenantId)
            tenantId = (Get-Masked $w.tenantId); clientId = (Get-Masked $w.clientId)
            certificate = $cert; certSource = $w.certSource; certSubject = $w.certSubject
            cerPath = (Hide-DemoPath $w.cerPath); cerSaved = [bool]($w.cerPath -and (Test-Path -LiteralPath $w.cerPath -PathType Leaf))
            packs = @($w.packs); feeds = $feeds
            storePath = (Hide-DemoPath $storePath); defaultStorePath = (Hide-DemoPath (Get-WizardDefaultStore)); providerName = $w.providerName; providerPath = (Hide-DemoPath $w.providerPath)
            profile = $w.profile; adaptive = [bool]$w.adaptive
            signIn = $w.signIn; signInLast = $script:WizSignInLast
        }
        plan = $plan
        paceChoices = @(Get-MggPaceChoice); adaptiveWarning = (Get-MggAdaptiveWarning)
        links = [ordered]@{ entra = 'https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade' }
        grafana = [ordered]@{
            database = (Hide-DemoPath $storePath); baseUrl = $script:GrafanaBaseUrl
            pluginId = 'frser-sqlite-datasource'; pluginName = 'SQLite (frser-sqlite-datasource, version 4.1 or later)'
            pathOptions = '_pragma=query_only(1)&_pragma=busy_timeout(10000)&_pragma=temp_store(2)'
            importCommand = 'pwsh -NoProfile -File tools\Import-MggDashboards.ps1 -TokenFile <file with a Grafana service account token> -BaseUrl <Grafana address>'
        }
    }
}

function Invoke-WizardMachine {
    $w = $script:Wiz
    $storeDir = Split-Path -Parent ([IO.Path]::GetFullPath((Get-WizardStorePath)))
    $r = Get-MggMachineCheck -RepoDir $repo -DriverDir $script:driverDir -StoreDir $storeDir -LogDir $script:logDir
    if ($script:Demo) { $r.hostName = $script:DemoHost; $r.driver.folder = Hide-DemoPath $r.driver.folder; $r.storeFolder.path = Hide-DemoPath $r.storeFolder.path; $r.logFolder.path = Hide-DemoPath $r.logFolder.path }      # demo: the invented host, folder names only
    $w.machineOk = [bool]$r.ok
    Save-WizardState
    Write-ConsoleLog 'setup' ([ordered]@{ step = 1; action = 'machine-check'; ok = $r.ok; powershell = $r.powershell.version; driver = $r.driver.ok })
    $r
}

function Get-WizardRestoreState {
    $j = $script:WizRestore
    if ($j -and $j.Process.HasExited) {
        $lines = @(); try { $lines = @([IO.File]::ReadAllLines($j.Out) | Where-Object { $_ } | Select-Object -Last 12) } catch { }
        try { Remove-Item -LiteralPath $j.Out -Force -ErrorAction SilentlyContinue } catch { }
        $code = $j.Process.ExitCode
        $script:WizRestoreLast = [ordered]@{ startedUtc = $j.StartedUtc; endedUtc = (Get-UtcText); exitCode = $code; ok = [bool]($code -eq 0); lines = @($lines | ForEach-Object { if ($_.Length -gt 300) { $_.Substring(0, 300) + '...' } else { $_ } }) }
        Write-ConsoleLog 'setup' ([ordered]@{ step = 1; action = 'restore'; result = $(if ($code -eq 0) { 'done' } else { 'failed' }); exit = $code })
        $script:WizRestore = $null
    }
    [ordered]@{ running = [bool]$script:WizRestore; startedUtc = $(if ($script:WizRestore) { $script:WizRestore.StartedUtc } else { $null }); last = $script:WizRestoreLast
                driverPresent = [bool](Test-Path -LiteralPath (Join-Path $script:driverDir 'Microsoft.Data.Sqlite.dll') -PathType Leaf) }
}
function Start-WizardRestore($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'confirm') { Stop-Api 400 "Unknown field '$k'. Give confirm." } }
    if ($Body['confirm'] -ne $true) { Stop-Api 409 'This downloads five packages from api.nuget.org. Confirm to start.' }
    $s = Get-WizardRestoreState
    if ($s.running) { Stop-Api 409 'The restore is already running.' }
    $script = if ($RestoreScript) { $RestoreScript } else { Join-Path $repo 'tools\Restore-Dependencies.ps1' }
    if (-not (Test-Path -LiteralPath $script -PathType Leaf)) { Stop-Api 404 'tools\Restore-Dependencies.ps1 was not found in this folder. Restore the driver by hand (the command is shown).' }
    $out = Join-Path ([IO.Path]::GetTempPath()) ('mgg-restore-' + (New-RandomHex 6) + '.txt')
    $pwsh = (Get-Process -Id $PID).Path
    $proc = Start-Process -FilePath $pwsh -ArgumentList @('-NoProfile', '-File', "`"$script`"") -WindowStyle Hidden -PassThru -RedirectStandardOutput $out
    $null = $proc.Handle
    $script:WizRestore = @{ Process = $proc; Out = $out; StartedUtc = (Get-UtcText) }
    Write-ConsoleLog 'setup' ([ordered]@{ step = 1; action = 'restore'; result = 'started'; pid = $proc.Id })
    [ordered]@{ started = $true; pid = $proc.Id }
}

function Set-WizardTenant($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'tenantId', 'tenantName', 'clientId') { Stop-Api 400 "Unknown field '$k'. Give tenantId, tenantName and clientId." } }
    $w = $script:Wiz
    $tid = if ($Body['tenantId'] -is [string] -and $Body['tenantId'].Trim()) { $Body['tenantId'].Trim().ToLowerInvariant() } else { $w.tenantId }
    $cid = if ($Body['clientId'] -is [string] -and $Body['clientId'].Trim()) { $Body['clientId'].Trim().ToLowerInvariant() } else { $w.clientId }
    $tn = if ($Body['tenantName'] -is [string] -and $Body['tenantName'].Trim()) { $Body['tenantName'].Trim().ToLowerInvariant() } else { $w.tenantName }
    if (-not $tid) { Stop-Api 400 'tenantId: give the tenant id (a GUID) or a domain of the tenant, for example contoso.onmicrosoft.com.' }
    if (-not (Test-MggTenantIdentifier $tid)) { Stop-Api 400 'tenantId must be a GUID (xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx) or a domain name such as contoso.onmicrosoft.com.' }
    if (-not $cid) { Stop-Api 400 'clientId: give the application (client) id of the app registration.' }
    if (-not (Test-MggGuid $cid)) { Stop-Api 400 'clientId must be a GUID: the Application (client) ID from the Overview page of the app registration.' }
    if (-not $tn) { $tn = Get-MggTenantNameGuess $tid }
    if (-not $tn) { Stop-Api 400 'tenantName: give the name of the tenant as it is in your SharePoint address, the part before .sharepoint.com (contoso for contoso.sharepoint.com).' }
    if (-not (Test-MggTenantName $tn)) { Stop-Api 400 'tenantName must be letters, digits and hyphens only: the part of the SharePoint address before .sharepoint.com.' }
    $changed = ($tid -ne $w.tenantId -or $cid -ne $w.clientId -or $tn -ne $w.tenantName)
    $w.tenantId = $tid; $w.clientId = $cid; $w.tenantName = $tn
    if ($changed) { Reset-WizardSignIn }
    Add-WizardSecrets
    Save-WizardState
    Write-ConsoleLog 'setup' ([ordered]@{ step = 2; action = 'tenant-saved'; tenantName = $tn; tenantId = (Get-Masked $tid); clientId = (Get-Masked $cid) })
    [ordered]@{ saved = $true; tenantName = $tn; tenantId = (Get-Masked $tid); clientId = (Get-Masked $cid) }
}

function Get-WizardCertificateList {
    if ($script:Demo) { return [ordered]@{ certificates = @(); demo = $true; note = 'Demo store: Set up is not available, and the certificate stores of this machine are not read.'; createStore = ''; canCreate = $false } }
    $found = @(Get-MggCertificateCandidate)
    [ordered]@{
        certificates = @($found | Sort-Object @{ Expression = { $_.Status -ne 'valid' } }, @{ Expression = { $_.Subject } } | ForEach-Object {
            [ordered]@{ id = $_.Id; subject = $_.Subject; store = $_.Store; validToUtc = (Get-UtcText $_.NotAfterUtc); daysLeft = $_.DaysLeft; status = $_.Status; thumbprint = (Get-Masked $_.Thumbprint); selected = [bool]($_.Thumbprint -eq $script:Wiz.thumbprint) } })
        createStore = $(if (Test-MggElevated) { 'LocalMachine\My' } else { 'CurrentUser\My' })
        canCreate = [bool]($IsWindows -or $null -eq $IsWindows)
    }
}
function Export-WizardPublicPart([string]$Thumbprint, [string]$Store) {
    # the public part of a certificate that is already on this machine, as a .cer next to the config (Export-Certificate -Type CERT cannot hold a private key)
    $c = Get-Item -LiteralPath "Cert:\$Store\$Thumbprint"
    $cer = Join-Path $configDir ("mgg-$($script:Wiz.tenantName)-" + $Thumbprint.Substring(36).ToLowerInvariant() + '.cer')
    $null = New-Item -ItemType Directory -Force -Path $configDir
    $null = Export-Certificate -Cert $c -FilePath $cer -Type CERT -Force
    $chk = [Security.Cryptography.X509Certificates.X509Certificate2]::new($cer)
    try { if ($chk.HasPrivateKey) { Remove-Item -LiteralPath $cer -Force; Stop-Api 500 'The exported file would hold a private key; it was removed.' } } finally { $chk.Dispose() }
    $cer
}
function Set-WizardCertificate($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'mode', 'id', 'export') { Stop-Api 400 "Unknown field '$k'. Give mode (choose or create)." } }
    $w = $script:Wiz
    if (-not $w.tenantName) { Stop-Api 409 'Do step 2 first: the certificate is named after the tenant.' }
    if ($Body['mode'] -ceq 'choose') {
        if ($Body['id'] -isnot [string] -or $Body['id'] -cnotmatch '^[0-9a-f]{12}$') { Stop-Api 400 'id must be the id of a certificate from the list.' }
        $hit = @(Get-MggCertificateCandidate | Where-Object { $_.Id -eq $Body['id'] })[0]
        if (-not $hit) { Stop-Api 404 'That certificate is not on this machine (any more) with a private key. Reload the list.' }
        if ($hit.Status -ne 'valid') { Stop-Api 400 "That certificate is $($hit.Status). Choose one that is valid." }
        $w.thumbprint = $hit.Thumbprint; $w.certSource = 'chosen'; $w.certSubject = $hit.Subject -replace '[^A-Za-z0-9=,. _-]', '?'
        $w.cerPath = ''
        if ($Body['export'] -eq $true) { $w.cerPath = Export-WizardPublicPart $hit.Thumbprint $hit.Store }
        Reset-WizardSignIn; Add-WizardSecrets; Save-WizardState
        Write-ConsoleLog 'setup' ([ordered]@{ step = 3; action = 'certificate-chosen'; store = $hit.Store; thumbprint = (Get-Masked $hit.Thumbprint); exported = [bool]$w.cerPath })
        return [ordered]@{ saved = $true; thumbprint = (Get-Masked $hit.Thumbprint); store = $hit.Store; cerPath = $w.cerPath }
    }
    if ($Body['mode'] -ceq 'create') {
        $lm = [bool](Test-MggElevated)
        try { $new = New-MggSelfSignedCertificate -Subject "CN=Mgg $($w.tenantName)" -CerFolder $configDir -NamePrefix "mgg-$($w.tenantName)" -LocalMachine:$lm }
        catch { Stop-Api 500 ('The certificate could not be made: ' + (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ')))) }
        $w.thumbprint = $new.Thumbprint; $w.certSource = 'created'; $w.certSubject = $new.Subject -replace '[^A-Za-z0-9=,. _-]', '?'; $w.cerPath = $new.CerPath
        Reset-WizardSignIn; Add-WizardSecrets; Save-WizardState
        Write-ConsoleLog 'setup' ([ordered]@{ step = 3; action = 'certificate-created'; store = $new.Store; thumbprint = (Get-Masked $new.Thumbprint); cer = (Split-Path -Leaf $new.CerPath); validTo = (Get-UtcText $new.NotAfterUtc.ToUniversalTime()) })
        return [ordered]@{ saved = $true; thumbprint = (Get-Masked $new.Thumbprint); store = $new.Store; cerPath = $new.CerPath }
    }
    Stop-Api 400 'mode must be choose or create.'
}

function Set-WizardPacks($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'packs') { Stop-Api 400 "Unknown field '$k'. Give packs." } }
    if ($Body['packs'] -isnot [System.Collections.IEnumerable] -or $Body['packs'] -is [string]) { Stop-Api 400 'packs must be a list of pack names.' }
    $known = Get-Packs; $chosen = @()
    foreach ($p in $Body['packs']) {
        if ($p -isnot [string] -or $p -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]*$' -or -not $known.ContainsKey($p)) { Stop-Api 400 'packs: every name must be a report pack of this installation.' }
        if ($p -ne 'home' -and $chosen -notcontains $p) { $chosen += $p }
    }
    if ($chosen.Count -eq 0) { Stop-Api 400 'Pick at least one report pack.' }
    if (($chosen -join ',') -ne (@($script:Wiz.packs) -join ',')) { Reset-WizardSignIn }
    $script:Wiz.packs = $chosen
    Save-WizardState
    Write-ConsoleLog 'setup' ([ordered]@{ step = 4; action = 'packs-chosen'; packs = ($chosen -join ',') })
    [ordered]@{ saved = $true; packs = $chosen; feeds = @(Get-WizardFeeds) }
}

function Invoke-WizardSignIn {
    $w = $script:Wiz
    $d = Get-WizardDone
    if (-not ($d['2'] -and $d['3'] -and $d['4'])) { Stop-Api 409 'Do steps 2, 3 and 4 first: the test needs the tenant, the application, the certificate and the feeds.' }
    $coll = @(Get-MggCollectorHeaders $collectorsDir)
    $plan = Get-MggPermissionPlan -Collector $coll -Feed @(Get-WizardFeeds)
    $auth = @{ tenantId = $w.tenantId; clientId = $w.clientId; thumbprint = $w.thumbprint }
    $res = @(Invoke-MggSignInTest -Auth $auth -TenantName $w.tenantName -Connector @($plan.apis) -UserAgent ("NONISV|$($w.tenantName)|mgg-setup-test/1.0"))
    $okAll = [bool](@($res | Where-Object { -not $_.ok -and $_.api -ne 'exo' }).Count -eq 0)
    $w.signIn = [ordered]@{ ran = $true; ok = $okAll; skipped = $false; apis = @($res | ForEach-Object { [ordered]@{ api = $_.api; ok = [bool]$_.ok; kind = [string]$_.kind } }) }
    $script:WizSignInLast = [ordered]@{ ok = $okAll; results = $res; ranUtc = (Get-UtcText) }
    Save-WizardState
    Write-ConsoleLog 'setup' ([ordered]@{ step = 5; action = 'sign-in-test'; ok = $okAll; results = ((@($res | ForEach-Object { "$($_.api)=$(if ($_.ok) { 'ok' } elseif ($_.kind) { $_.kind } else { 'failed' })" })) -join ',') })
    [ordered]@{ ok = $okAll; results = $res; ranUtc = (Get-UtcText) }
}
function Set-WizardSignInSkip($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'skip') { Stop-Api 400 "Unknown field '$k'. Give skip." } }
    $script:Wiz.signIn.skipped = [bool]($Body['skip'] -eq $true)
    Save-WizardState
    [ordered]@{ skipped = [bool]$script:Wiz.signIn.skipped }
}

function Set-WizardStore($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'path', 'providerName', 'providerPath') { Stop-Api 400 "Unknown field '$k'. Give path, and for another provider providerName and providerPath." } }
    $w = $script:Wiz
    $pp = if ($Body['providerPath'] -is [string]) { $Body['providerPath'].Trim() } else { '' }
    $pn = if ($Body['providerName'] -is [string]) { $Body['providerName'].Trim() } else { '' }
    if ($pp -or $pn) {
        if ($pn -cnotmatch '^[a-z][a-z0-9-]{0,40}$' -or $pn -ceq 'sqlite') { Stop-Api 400 'providerName must be the name of the provider (lower case letters, digits, -), not sqlite.' }
        if ($pp -notmatch '(?i)\.psm1$' -or $pp.Length -gt 400 -or $pp -match '[\x00-\x1f]') { Stop-Api 400 'providerPath must be the path of a provider module (a .psm1 file).' }
        if (-not (Test-Path -LiteralPath (Resolve-Path2 $pp $configDir '') -PathType Leaf)) { Stop-Api 400 'The provider file does not exist (a relative path counts from the config file''s folder).' }
        $w.providerName = $pn; $w.providerPath = $pp; $w.storeOk = $true
        Save-WizardState
        return [ordered]@{ saved = $true; provider = $pn; note = 'Another provider is not tested here; the config is checked as a whole before it is written.' }
    }
    $w.providerName = ''; $w.providerPath = ''
    $t = if ($Body['path'] -is [string] -and $Body['path'].Trim()) { $Body['path'].Trim() } else { Get-WizardDefaultStore }
    if ($t.Length -gt 240 -or $t -match '[\x00-\x1f<>"|?*]') { Stop-Api 400 'path must be a file path of at most 240 characters without < > " | ? *.' }
    if ($t.StartsWith('\\')) { Stop-Api 400 'SQLite should not be kept on a network share (locking). Choose a path on a local disk.' }
    try { $full = Resolve-Path2 $t $configDir '' } catch { Stop-Api 400 'path is not a valid file path.' }
    if (Test-Path -LiteralPath $full -PathType Container) { Stop-Api 400 'path is a folder: give the file (for example ...\mgg.db).' }
    $why = Test-MggFolderWritable (Split-Path -Parent $full)
    if ($why) { Stop-Api 400 "The folder of that file is not writable: $why" }
    $w.storePath = $full; $w.storeOk = $true
    Save-WizardState
    [ordered]@{ saved = $true; path = $full; provider = 'sqlite' }
}

function Set-WizardPace($Body) {
    foreach ($k in $Body.Keys) { if ($k -cnotin 'profile', 'adaptive') { Stop-Api 400 "Unknown field '$k'. Give profile and adaptive." } }
    if ($Body['profile'] -cnotin 'gentle', 'balanced', 'aggressive') { Stop-Api 400 'profile must be gentle, balanced or aggressive.' }
    if ($Body.Contains('adaptive') -and $Body['adaptive'] -isnot [bool]) { Stop-Api 400 'adaptive must be true or false.' }
    $script:Wiz.profile = $Body['profile']; $script:Wiz.adaptive = [bool]($Body['adaptive'] -eq $true)
    Save-WizardState
    [ordered]@{ saved = $true; profile = $script:Wiz.profile; adaptive = [bool]$script:Wiz.adaptive }
}

function Set-WizardStep($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'step') { Stop-Api 400 "Unknown field '$k'. Give step." } }
    if (-not (Test-WholeNumber $Body['step']) -or $Body['step'] -lt 1 -or $Body['step'] -gt 9) { Stop-Api 400 'step must be a whole number from 1 to 9.' }
    $n = [int]$Body['step']
    $d = Get-WizardDone
    for ($i = 1; $i -lt $n; $i++) { if (-not $d["$i"]) { Stop-Api 409 "Step $i ($($script:WizSteps[$i - 1])) is not done yet." } }
    $script:Wiz.step = $n
    Save-WizardState
    [ordered]@{ step = $n }
}

function Reset-Wizard {
    Remove-WizardStateFile
    $script:Wiz = $null; Initialize-Wizard
    [ordered]@{ reset = $true }
}

function Get-InstalledPackNames {
    # The packs whose views are all in the store now (the same test the Pipeline page uses).
    $objects = @{}; foreach ($o in @(Get-MggTableList -Store $script:Store)) { $objects[([string]$o.Name).ToLowerInvariant()] = $true }
    @(foreach ($p in (Get-Packs).Values) { if ($p.views.Count -gt 0 -and @($p.views | Where-Object { -not $objects.ContainsKey($_) }).Count -eq 0) { $p.name } })
}
function Get-SetupFeedRecord { @(([string](Get-MggMeta -Store $script:Store -Key 'SetupFeedsOff')) -split ',' | Where-Object { $_ }) }
function Update-SetupFeeds([string[]]$ChosenPacks) {
    # Set up leaves on the feeds the chosen and the installed packs read, and switches off the others (Feed.Enabled, through Set-MggFeed). A feed that is not in the
    # store yet is registered first, from its collector header, as the runner does (the runner registers it again, with the same values; Enabled is never touched by that).
    # Set-up manages only what it switched off itself: those feeds are recorded in the meta key SetupFeedsOff (Get-MggSetupFeedPlan has the rules).
    $packs = Get-Packs
    $names = @($ChosenPacks) + @(Get-InstalledPackNames) | Where-Object { $packs.ContainsKey($_) } | Select-Object -Unique
    $tables = @(foreach ($p in $names) { @($packs[$p].tables) })
    $needed = @(Get-MggPackFeed -PackTable $tables -Collector @(Get-MggCollectorHeaders $collectorsDir))
    $known = @{}; foreach ($f in @(Get-MggFeed -Store $script:Store)) { $known[[string]$f.Name] = $true }
    $new = @{}
    foreach ($c in @((Get-Collectors).Values | Sort-Object { $_.Name })) {
        if ($known.ContainsKey([string]$c.Name)) { continue }
        $reg = @{ Store = $script:Store; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts }
        if ($c.Keys) { $reg['KeysSql'] = $c.Keys }
        if ($c.Identity) { $reg['Identity'] = $c.Identity }
        $reg['Completeness'] = $c.Completeness
        if (@($c.Indexes).Count -gt 0) { $reg['Indexes'] = @($c.Indexes) }
        if ($c.Description) { $reg['Description'] = $c.Description }
        try { Register-MggFeed @reg; $new[[string]$c.Name] = $true } catch { Write-ConsoleLog 'setup' ([ordered]@{ action = 'feed-register-failed'; feed = [string]$c.Name }) }
    }
    $rows = @(foreach ($f in @(Get-MggFeed -Store $script:Store)) { [pscustomobject]@{ Name = [string]$f.Name; Enabled = ([int]$f.Enabled -ne 0); IsNew = [bool]$new[[string]$f.Name] } })
    $plan = Get-MggSetupFeedPlan -Row $rows -Needed $needed -Owned @(Get-SetupFeedRecord)
    foreach ($n in $plan.Disable) { Set-MggFeed -Store $script:Store -Name $n -Enabled $false }
    foreach ($n in $plan.Enable) { Set-MggFeed -Store $script:Store -Name $n -Enabled $true }
    if ($plan.Owned.Count -gt 0) { Set-MggMeta -Store $script:Store -Key 'SetupFeedsOff' -Value ($plan.Owned -join ',') } else { $null = Remove-MggMeta -Store $script:Store -Key 'SetupFeedsOff' }
    Write-ConsoleLog 'setup' ([ordered]@{ step = 8; action = 'feeds-set'; needed = $needed.Count; switchedOff = $plan.Disable.Count; switchedOn = $plan.Enable.Count })
    $plan
}

function Invoke-WizardFinish($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'confirm') { Stop-Api 400 "Unknown field '$k'. Give confirm." } }
    $w = $script:Wiz
    $d = Get-WizardDone
    foreach ($i in 1..7) { if (-not $d["$i"]) { Stop-Api 409 "Step $i ($($script:WizSteps[$i - 1])) is not done yet." } }
    if (-not $script:SetupMode -and $Body['confirm'] -ne $true) { Stop-Api 409 'The config already has a tenant and a sign-in. Writing again replaces the tenant id, the application id and the certificate, and the pace of the connectors (a backup of the config is kept). Confirm to write.' }
    $machine = Get-MggMachineCheck -RepoDir $repo -DriverDir $script:driverDir -StoreDir (Split-Path -Parent ([IO.Path]::GetFullPath((Get-WizardStorePath)))) -LogDir $script:logDir
    if (-not $machine.ok) { Stop-Api 409 'Step 1 no longer passes (see This machine): the driver, the PowerShell version or a folder.' }
    $exists = Test-Path -LiteralPath $ConfigPath -PathType Leaf
    $cfg = if ($exists) { Read-ConfigFile } else { @{} }
    $tree = if ($exists) { Read-ConfigTree } else { [pscustomobject]@{} }
    $absent = { param([string[]]$P) $null -eq (Get-ConfigNodeValue $cfg $P) }
    $feeds = @(Get-WizardFeeds)
    $usesExo = [bool](@(Get-MggCollectorHeaders $collectorsDir | Where-Object { $feeds -contains $_.Name -and $_.Header['connector'] -eq 'exo' }).Count)
    # what Set up always sets: the sign-in, and the pace of the three HTTP connectors
    Set-TreeNode $tree @('auth', 'tenantId') $w.tenantId
    Set-TreeNode $tree @('auth', 'clientId') $w.clientId
    Set-TreeNode $tree @('auth', 'thumbprint') $w.thumbprint
    foreach ($cn in 'graph', 'spo', 'powerbi') { Set-TreeNode $tree @('connectors', $cn, 'profile') $w.profile; Set-TreeNode $tree @('connectors', $cn, 'pacing') $(if ($w.adaptive) { 'adaptive' } else { 'fixed' }) }
    # what it sets only when the config has nothing there yet (it never replaces the tenant name, the store or the numbers of a config that exists)
    if (& $absent @('tenantName')) { Set-TreeNode $tree @('tenantName') $w.tenantName }
    if ($w.providerName) {
        if (& $absent @('store', 'provider')) { Set-TreeNode $tree @('store', 'provider') $w.providerName; Set-TreeNode $tree @('store', 'providerPath') $w.providerPath }
    } else {
        if (& $absent @('database')) { Set-TreeNode $tree @('database') (Get-WizardStorePath) }
        if (& $absent @('store', 'provider')) { Set-TreeNode $tree @('store', 'provider') 'sqlite' }
    }
    if (& $absent @('allowPlainSecrets')) { Set-TreeNode $tree @('allowPlainSecrets') $false }
    if (& $absent @('userAgent')) { Set-TreeNode $tree @('userAgent') "NONISV|$($w.tenantName)|mgg/1.0" }
    if (& $absent @('httpTimeoutSeconds')) { Set-TreeNode $tree @('httpTimeoutSeconds') 100 }
    foreach ($kv in @(@('maxItemsPerPass', 500), @('pollSeconds', 60), @('keepDays', 30), @('httpKeepDays', 30))) { if (& $absent @('runner', $kv[0])) { Set-TreeNode $tree @('runner', $kv[0]) $kv[1] } }
    if ($usesExo -and (& $absent @('exo', 'organization'))) { Set-TreeNode $tree @('exo', 'organization') $(if ($w.tenantId -match '\.') { $w.tenantId } else { "$($w.tenantName).onmicrosoft.com" }) }
    if (& $absent @('grafana', 'baseUrl')) { Set-TreeNode $tree @('grafana', 'baseUrl') '' }
    if (& $absent @('console', 'hungAfterHours')) { Set-TreeNode $tree @('console', 'hungAfterHours') 6 }
    if (& $absent @('hosts', 'allowed')) { Set-TreeNode $tree @('hosts', 'allowed') ([object[]]@()) }
    if (& $absent @('pivots')) {
        Set-TreeNode $tree @('pivots') ([object[]]@([pscustomobject][ordered]@{ view = 'Spo_SitePropertyBag_Wide'; sourceTable = 'Spo_SitePropertyBag_Current'; keyColumns = [object[]]@('SiteId', 'SiteUrl'); nameColumn = 'PropertyKey'; valueColumn = 'PropertyValue'; setupSource = 'spo-propertybag' }))
    }
    if (& $absent @('collectors')) { Set-TreeNode $tree @('collectors') ([pscustomobject]@{}) }
    # the engine's own checks of the whole, before anything is written
    $cand = ($tree | ConvertTo-Json -Depth 50) | ConvertFrom-Json -AsHashtable -Depth 50
    try { Initialize-MggHttp -Config $cand -ConfigDir $configDir } catch { Stop-Api 400 ('The engine refused these settings: ' + (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ')))) }
    try { $null = Resolve-MggStoreConfig -Config $cand -ConfigDir $configDir -RepoDir $repo } catch { Stop-Api 400 ('The store settings would not be valid: ' + (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ')))) }
    try { Reset-MggHttpState } catch { }
    $backup = Save-ConfigTree $tree
    Add-WizardSecrets
    $wasSetup = $script:SetupMode
    if ($wasSetup) {
        $new = Read-ConfigFile
        $script:StoreSource = @{ store = $new['store']; database = $new['database']; paths = @{ driver = $(if ($new['paths'] -is [System.Collections.IDictionary]) { $new['paths']['driver'] } else { $null }) } }
        Initialize-Engine $new
        Initialize-Store
        try { $a = $script:OpenArgs; $script:Store = Open-MggStore @a } catch { Stop-Api 500 ('The config was written, but the store could not be opened: ' + (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' ')))) }
        $script:SetupMode = $false
    }
    $feedPlan = $null
    try { $feedPlan = Update-SetupFeeds @($w.packs) } catch { Write-ConsoleLog 'setup' ([ordered]@{ step = 8; action = 'feeds-set-failed'; error = (Hide-Secrets (Get-MaskedMessage (([string]$_.Exception.Message) -replace '\s+', ' '))) }) }
    $w.finished = $true; $w.step = 8
    Save-WizardState
    $install = @(@($w.packs) + @(if ((Get-Packs).ContainsKey('home')) { 'home' }))
    $script:WizInstall = @{ Queue = [System.Collections.Generic.List[string]]::new(); Current = $null; Results = [System.Collections.Generic.List[object]]::new() }
    foreach ($p in $install) { $script:WizInstall.Queue.Add($p) }
    Write-ConsoleLog 'setup' ([ordered]@{ step = 8; action = 'config-written'; backup = $backup; packs = ($install -join ','); feeds = $feeds.Count; firstConfig = [bool]$wasSetup })
    [ordered]@{ written = $true; backup = $backup; firstConfig = [bool]$wasSetup; configFile = $ConfigPath; packsToInstall = $install; feeds = $feeds
                 feedsSwitchedOff = $(if ($feedPlan) { @($feedPlan.Disable) } else { @() }); feedsSwitchedOn = $(if ($feedPlan) { @($feedPlan.Enable) } else { @() }) }
}

function Get-WizardInstallState {
    # The chosen packs are installed one at a time (Install-MggReport.ps1 -Report <pack>, a child process like the kept-results refresh); asking for the state moves it on.
    $i = $script:WizInstall
    if (-not $i) { return [ordered]@{ started = $false; running = $false; done = $false; results = @(); queue = @() } }
    if ($i.Current -and $i.Current.Process.HasExited) {
        $lines = @(); try { $lines = @([IO.File]::ReadAllLines($i.Current.Out) | Where-Object { $_ } | Select-Object -Last 6) } catch { }
        try { Remove-Item -LiteralPath $i.Current.Out -Force -ErrorAction SilentlyContinue } catch { }
        $code = $i.Current.Process.ExitCode
        $i.Results.Add([ordered]@{ pack = $i.Current.Pack; ok = [bool]($code -eq 0); exitCode = $code; lines = @($lines | ForEach-Object { if ($_.Length -gt 300) { $_.Substring(0, 300) + '...' } else { $_ } }) })
        Write-ConsoleLog 'setup' ([ordered]@{ step = 8; action = 'install-pack'; pack = $i.Current.Pack; result = $(if ($code -eq 0) { 'done' } else { 'failed' }); exit = $code })
        $i.Current = $null
    }
    if (-not $i.Current -and $i.Queue.Count -gt 0) {
        $pack = $i.Queue[0]; $i.Queue.RemoveAt(0)
        $script = Join-Path $PSScriptRoot 'Install-MggReport.ps1'
        $out = Join-Path ([IO.Path]::GetTempPath()) ('mgg-install-' + (New-RandomHex 6) + '.txt')
        $pwsh = (Get-Process -Id $PID).Path
        $proc = Start-Process -FilePath $pwsh -ArgumentList @('-NoProfile', '-File', "`"$script`"", '-ConfigPath', "`"$ConfigPath`"", '-Report', $pack) -WindowStyle Hidden -PassThru -RedirectStandardOutput $out
        $null = $proc.Handle
        $i.Current = @{ Pack = $pack; Process = $proc; Out = $out }
    }
    [ordered]@{ started = $true; running = [bool]$i.Current; current = $(if ($i.Current) { $i.Current.Pack } else { $null }); done = [bool](-not $i.Current -and $i.Queue.Count -eq 0)
                results = @($i.Results); queue = @($i.Queue); failed = @($i.Results | Where-Object { -not $_.ok }).Count }
}

function Start-WizardRun($Body) {
    foreach ($k in $Body.Keys) { if ($k -cne 'maxItems') { Stop-Api 400 "Unknown field '$k'. Give maxItems." } }
    if ($script:SetupMode -or -not $script:Wiz.finished) { Stop-Api 409 'Write the config first (step 8).' }
    $n = 50
    if ($Body.Contains('maxItems')) { if (-not (Test-WholeNumber $Body['maxItems']) -or $Body['maxItems'] -lt 1 -or $Body['maxItems'] -gt 1000) { Stop-Api 400 'maxItems must be a whole number from 1 to 1000.' }; $n = [int]$Body['maxItems'] }
    $feeds = @(Get-WizardFeeds)
    if ($feeds.Count -eq 0) { Stop-Api 409 'No feed is chosen.' }
    $r = Start-Runner $null @('-Feed', ($feeds -join ','), '-MaxItems', "$n")
    Write-ConsoleLog 'setup' ([ordered]@{ step = 8; action = 'first-collection'; feeds = $feeds.Count; maxItems = $n; pid = $r.pid })
    [ordered]@{ started = $true; pid = $r.pid; feeds = $feeds; maxItems = $n }
}

# ---------------------------------------------------------------- Pipeline: Throttling (the engine's Http_* views, docs\throttling.md)
function Get-PipelineThrottling {
    # One request. Grouped queries over the Http_* views (src\sql\http.sql): the pace now and in the last 24 hours, the share refused, the share of the busy time
    # spent waiting, the headroom numbers, the profile and the pacing in force with the learned gap, and the last refusals. Read-only; no chart library.
    $now = [datetime]::UtcNow
    $since15 = Get-UtcText $now.AddMinutes(-15)
    $hour0 = $now.AddHours(-23); $hour0 = [datetime]::new($hour0.Year, $hour0.Month, $hour0.Day, $hour0.Hour, 0, 0, [DateTimeKind]::Utc)
    try {
        # all of it through one optional function of the store contract, Get-MggHttpSummary: the console holds no SQL
        $min1h = @(Get-MggHttpSummary -Store $script:Store -Kind Minute -Hours 1)
        $day = @(Get-MggHttpSummary -Store $script:Store -Kind Connector -Hours 24)
        $hours = @(Get-MggHttpSummary -Store $script:Store -Kind Hour -Hours 24)
        $events = @(Get-MggHttpSummary -Store $script:Store -Kind Event -Hours 168)
    } catch {
        if ($_.Exception.Message -like '*does not offer*') { return [ordered]@{ available = $false; reason = 'Not available with this store provider: it has no Get-MggHttpSummary. The Grafana dashboards read the Http_* views directly (docs\throttling.md).'; connectors = @(); events = @(); dashboards = @() } }
        throw
    }
    $recent = @($min1h | Where-Object { [string]$_.MinuteUtc -ge $since15 } | Group-Object { [string]$_.Connector } | ForEach-Object { [pscustomobject]@{ Connector = $_.Name; Calls = ($_.Group | Measure-Object Calls -Sum).Sum } })
    $head = @($day)
    $cfg = Read-ConfigFile
    $by = { param($rows, $c) @($rows | Where-Object { [string]$_.Connector -eq $c })[0] }
    $names = @('graph', 'spo', 'powerbi')
    foreach ($r in @($day) + @($recent) + @($head)) { $n = [string]$r.Connector; if ($n -and $names -notcontains $n) { $names += $n } }
    $rows = @(foreach ($c in $names) {
        $rc = & $by $recent $c; $dy = & $by $day $c; $hd = & $by $head $c
        $conn = if ($cfg['connectors'] -is [System.Collections.IDictionary] -and $cfg['connectors'][$c] -is [System.Collections.IDictionary]) { $cfg['connectors'][$c] } else { @{} }
        $prof = if ($conn['profile']) { [string]$conn['profile'] } else { 'balanced (default)' }
        $pacing = if ($conn['pacing']) { [string]$conn['pacing'] } else { 'fixed (default)' }
        $learned = $null
        try { $m = [string](Get-MggMeta -Store $script:Store -Key "Pace:$c"); if ($m -match '^(\d{1,6});(\S+)$') { $learned = [ordered]@{ ms = [int]$Matches[1]; learnedUtc = $Matches[2] } } } catch { }
        $calls24 = if ($dy) { [double]$dy.Calls } else { 0 }
        $waited = if ($dy) { [double]$dy.WaitedSec } else { 0 }; $lat = if ($dy) { [double]$dy.LatencyMs / 1000 } else { 0 }
        $spark = @(for ($h = 0; $h -lt 24; $h++) {
            $hs = Get-UtcText $hour0.AddHours($h)
            $x = @($hours | Where-Object { [string]$_.Connector -eq $c -and [string]$_.HourUtc -eq $hs })[0]
            [ordered]@{ hourUtc = $hs; calls = $(if ($x) { [int]$x.Calls } else { 0 }); throttled = $(if ($x) { [int]$x.Throttled } else { 0 }) }
        })
        [ordered]@{
            connector = $c
            callsPerMinuteNow = $(if ($rc) { [math]::Round([double]$rc.Calls / 15, 1) } else { 0 }); callsLast15 = $(if ($rc) { [int]$rc.Calls } else { 0 })
            calls24 = [int]$calls24; activeMinutes24 = $(if ($dy) { [int]$dy.ActiveMinutes } else { 0 })
            callsPerActiveMinute24 = $(if ($dy -and [int]$dy.ActiveMinutes -gt 0) { [math]::Round($calls24 / [double]$dy.ActiveMinutes, 1) } else { $null }); peakPerMinute24 = $(if ($dy -and $null -ne $dy.PeakPerMinute) { [int]$dy.PeakPerMinute } else { $null })
            refused24 = $(if ($dy) { [int]$dy.Throttled } else { 0 }); shareRefused = $(if ($calls24 -gt 0) { [math]::Round([double]$dy.Throttled / $calls24, 4) } else { $null })
            waitedSec24 = [int][math]::Round($waited); shareWaiting = $(if (($waited + $lat) -gt 0) { [math]::Round($waited / ($waited + $lat), 4) } else { $null })
            maxLimitPct = $(if ($dy -and $null -ne $dy.MaxLimitPct) { [double]$dy.MaxLimitPct } else { $null }); warnings24 = $(if ($dy) { [int]$dy.Warnings } else { 0 })
            safeCallsPerMinute = $(if ($hd -and $null -ne $hd.SafeCallsPerMinute) { [math]::Round([double]$hd.SafeCallsPerMinute, 1) } else { $null })
            refusedAtCallsPerMinute = $(if ($hd -and $null -ne $hd.RefusedAtCallsPerMinute) { [math]::Round([double]$hd.RefusedAtCallsPerMinute, 1) } else { $null })
            profile = $prof; pacing = $pacing; learnedGap = $learned
            spark = $spark
        }
    })
    $dash = @()
    $es = Get-MggPackDashboardSet -PackPath (Join-Path $script:reportsDir 'engine')
    if ($es.Source -ne 'none') {
        $dash = @(foreach ($f in @($es.Files)) {
            try { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -AsHashtable -Depth 100; if ($j -is [System.Collections.IDictionary] -and $j['uid']) { [ordered]@{ title = [string]$j['title']; uid = [string]$j['uid']; url = (Get-DashboardUrl ([string]$j['uid'])) } } } catch { }
        })
    }
    [ordered]@{
        available = $true; nowUtc = (Get-UtcText $now)
        connectors = $rows
        events = @($events | Select-Object -First 10 | ForEach-Object { [ordered]@{ minuteUtc = [string]$_.MinuteUtc; connector = [string]$_.Connector; feed = [string]$_.Feed; refusals = [int]$_.Refusals; callsMinuteBefore = [int]$_.CallsMinuteBefore; toldWaitSec = [double]$_.ToldWaitSec; scope = [string]$_.ThrottleScope } })
        dashboards = $dash; baseUrlSet = [bool]$script:GrafanaBaseUrl
    }
}

# ---------------------------------------------------------------- notifications (docs\notifications.md)
# The page builds mails; it does not send them. Preview renders one recipient's mail from current data and writes nothing. Build writes the outbox (local files) and the notice ledger.
# "Send in test mode" runs the command-line sender once in test mode, only when a test recipient is configured and never on a demo store; live sending is the command line only.
function Get-NotifyDelivery {
    try { $d = Resolve-MggDeliverySettings $(if ($script:NotifyConfig -is [System.Collections.IDictionary]) { $script:NotifyConfig['delivery'] }); $err = $null } catch { $d = Resolve-MggDeliverySettings $null; $err = $_.Exception.Message }
    [ordered]@{ sender = [string]$d.sender; from = [string]$d.from; mode = [string]$d.mode; testConfigured = [bool]([string]$d.testRecipient); canSendTest = [bool]($d.sender -ne 'outbox' -and $d.mode -eq 'test' -and [string]$d.testRecipient); error = $err }
}
function ConvertTo-MailText([string]$Html) {
    # a built mail as plain text for the page (the page shows no HTML of a mail: its own policy allows no inline styles)
    $t = [regex]::Replace($Html, '(?is)<(style|head|script)\b.*?</\1>', '')
    $t = [regex]::Replace($t, '(?i)</(tr|p|h1|h2|div|li)>', "`n"); $t = [regex]::Replace($t, '(?i)</t[dh]>', ' | '); $t = [regex]::Replace($t, '(?i)<br\s*/?>', "`n")
    $t = [Net.WebUtility]::HtmlDecode([regex]::Replace($t, '<[^>]+>', ''))
    ($t -split "`n" | ForEach-Object { $_.Trim() -replace '\s*\|\s*$', '' } | Where-Object { $_ }) -join "`n"
}
function Get-NotificationList {
    $runs = @{}; try { foreach ($r in @(Get-MggViewRows -Store $script:Store -View 'NotifyRun' -OrderBy 'RunUtc')) { $runs[[string]$r.Definition] = $r } } catch { }      # ascending: the newest run of a definition is the last one read
    $list = foreach ($n in @(Get-MggNotification -NotifyDir $script:notifyDir)) {
        $r = $runs[$n.Name]
        [ordered]@{ name = $n.Name; description = [string]$n.Description; enabled = [bool]$n.Enabled; valid = [bool]$n.Valid; faults = @($n.Faults | Select-Object -First 3); tiers = @($n.Tiers); views = @($n.Views); lastRunUtc = $(if ($r) { [string]$r.RunUtc } else { $null }) }
    }
    [ordered]@{
        line = 'MGG builds the mails; it does not send them. Delivery is yours: point your own mail tool at the outbox.'
        liveNote = 'Live sending is from the command line only (src\Send-MggNotification.ps1 -Name <name> -Deliver); there is no button for it on this page.'
        outbox = (Hide-DemoPath $script:outboxDir); demo = [bool]$script:Demo; delivery = (Get-NotifyDelivery); definitions = @($list)
    }
}
function Get-NotifyName($Body) {
    $n = [string]$Body['name']
    if ($n -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,60}$' -or -not (@(Get-MggNotification -NotifyDir $script:notifyDir -Name $n).Count)) { Stop-Api 404 'There is no such definition.' }
    $n
}
function Invoke-NotificationPreview($Body) {
    $n = Get-NotifyName $Body
    $global:MggPreview = [System.Collections.Generic.List[object]]::new()
    $cap = { param($To, $Cc, $Subject, $HtmlBody, $Attachments, $Info) $global:MggPreview.Add([ordered]@{ tier = [string]$Info.Tier; to = @($To); cc = @($Cc); subject = $Subject; rows = [int]$Info.RowCount; attachments = @($Attachments).Count; text = (ConvertTo-MailText $HtmlBody) }) }
    $a = @{ Store = $script:Store; Name = $n; NotifyDir = $script:notifyDir; Settings = $script:NotifyConfig; Sender = $cap; Limit = 1 }
    if ($Body['recipient']) { $a['Only'] = [string]$Body['recipient'] }
    if ($Body['tier']) { $a['Tier'] = @([string]$Body['tier']) }
    try { $r = Invoke-MggNotification @a } catch { Stop-Api 409 (Hide-Secrets (Get-MaskedMessage $_.Exception.Message)) }
    $mails = @($global:MggPreview); $global:MggPreview = $null
    [ordered]@{ name = $n; writes = 'nothing'; mails = $mails; message = $(if ($r.NothingToSend) { 'Nothing to send: no rows.' } elseif ($r.Disabled) { 'The definition is switched off.' } elseif (-not $mails.Count) { 'No mail for that recipient.' } else { $null }) }
}
function Invoke-NotificationBuild($Body) {
    $n = Get-NotifyName $Body
    $a = @{ Store = $script:Store; Name = $n; NotifyDir = $script:notifyDir; Settings = $script:NotifyConfig; OutboxDir = $script:outboxDir; LedgerStore = $script:Store }
    if ($Body['tier']) { $a['Tier'] = @([string]$Body['tier']) }
    if ($Body['mode'] -and @('new', 'open') -ccontains [string]$Body['mode']) { $a['Mode'] = [string]$Body['mode'] }
    try { $r = Invoke-MggNotification @a } catch { Stop-Api 409 (Hide-Secrets (Get-MaskedMessage $_.Exception.Message)) }
    [ordered]@{ name = $n; sender = 'outbox'; outbox = (Hide-DemoPath $script:outboxDir); mails = [int]$r.Mails; nothingToSend = [bool]$r.NothingToSend
        tiers = @($r.Tiers | ForEach-Object { [ordered]@{ tier = $_.Tier; planned = $_.Planned; built = $_.Sent; skipped = $_.Skipped; failed = $_.Failed; reasons = @($_.Reasons | Select-Object -First 3 | ForEach-Object { Hide-MggAddress $_ }) } }) }
}
function Invoke-NotificationTestSend($Body) {
    $n = Get-NotifyName $Body
    if ($script:Demo) { Stop-Api 409 'This is a demo store (invented data): nothing is delivered from it. Build to the outbox instead.' }
    $d = Get-NotifyDelivery
    if (-not $d.canSendTest) { Stop-Api 409 'Test sending needs notify.delivery with a sender, mode "test" and a testRecipient in the config. Live sending is from the command line only.' }
    $script = Join-Path $PSScriptRoot 'Send-MggNotification.ps1'
    $out = & (Get-Process -Id $PID).Path -NoProfile -File $script -ConfigPath $ConfigPath -Name $n -Deliver 2>&1 | Out-String
    [ordered]@{ name = $n; mode = 'test'; output = ((Hide-Secrets (Hide-MggAddress $out)) -split "`r?`n" | Select-Object -Last 12) }
}
function Get-NotificationOutbox {
    $items = @()
    if (Test-Path -LiteralPath $script:outboxDir -PathType Container) {
        $items = @(Get-ChildItem -LiteralPath $script:outboxDir -Filter '*.json' -File | Sort-Object Name -Descending | Select-Object -First 200 | ForEach-Object {
            try { $j = [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -AsHashtable } catch { $j = $null }
            if ($j) { [ordered]@{ file = [string]$j['html']; recipient = [string]((@($j['to']) | Select-Object -First 1) + $(if (@($j['to']).Count -gt 1) { " +$(@($j['to']).Count - 1)" } else { '' })); definition = [string]$j['definition']; builtAt = $(if ($j['builtAt'] -is [datetime]) { $j['builtAt'].ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") } else { [string]$j['builtAt'] }); subject = [string]$j['subject'] } }
        })
    }
    [ordered]@{ outbox = (Hide-DemoPath $script:outboxDir); mails = @($items) }
}
function Get-NotificationOutboxFile([string]$File) {
    if ($File -cnotmatch '^\d{3,}-[A-Za-z0-9._-]+\.html$') { Stop-Api 404 'There is no such mail.' }
    $p = Join-Path $script:outboxDir $File
    if (-not (Test-Path -LiteralPath $p -PathType Leaf)) { Stop-Api 404 'There is no such mail.' }
    [ordered]@{ file = $File; text = (ConvertTo-MailText ([IO.File]::ReadAllText($p))) }
}

# ---------------------------------------------------------------- routing
$script:Routes = @(
    @{ M = 'GET';  P = '^/api/wizard$';                              H = { Get-WizardView } }
    @{ M = 'POST'; P = '^/api/wizard/machine$';                      H = { Invoke-WizardMachine } }
    @{ M = 'GET';  P = '^/api/wizard/restore$';                      H = { Get-WizardRestoreState } }
    @{ M = 'POST'; P = '^/api/wizard/restore$';                      H = { Assert-NotDemo 'downloading dependencies'; Start-WizardRestore (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/tenant$';                       H = { Set-WizardTenant (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/wizard/certificates$';                 H = { Get-WizardCertificateList } }
    @{ M = 'POST'; P = '^/api/wizard/certificate$';                  H = { Set-WizardCertificate (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/wizard/packs$';                        H = { [ordered]@{ packs = @(Get-WizardPackList) } } }
    @{ M = 'POST'; P = '^/api/wizard/packs$';                        H = { Set-WizardPacks (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/signin$';                       H = { Assert-NotDemo 'the sign-in test'; Invoke-WizardSignIn } }
    @{ M = 'POST'; P = '^/api/wizard/signin/skip$';                  H = { Set-WizardSignInSkip (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/store$';                        H = { Set-WizardStore (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/pace$';                         H = { Set-WizardPace (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/step$';                         H = { Set-WizardStep (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/wizard/reset$';                        H = { Reset-Wizard } }
    @{ M = 'POST'; P = '^/api/wizard/finish$';                       H = { Invoke-WizardFinish (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/wizard/install$';                      H = { Get-WizardInstallState } }
    @{ M = 'POST'; P = '^/api/wizard/run$';                          H = { Start-WizardRun (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/status$';                              H = { Get-Status } }
    @{ M = 'GET';  P = '^/api/pipeline$';                            H = { Get-Pipeline } }
    @{ M = 'GET';  P = '^/api/pipeline/runs$';                      H = { Get-PipelineRuns $Req } }
    @{ M = 'GET';  P = '^/api/pipeline/table$';                      H = { Get-PipelineTable $Req } }
    @{ M = 'GET';  P = '^/api/pipeline/throttling$';                 H = { Get-PipelineThrottling } }
    @{ M = 'GET';  P = '^/api/config$';                              H = { Get-ConfigView } }
    @{ M = 'POST'; P = '^/api/config$';                              H = { Set-ConfigValue (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/config/seal$';                         H = { Invoke-SealFromBody (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/config/store/test$';                   H = { Test-StoreConnection } }
    @{ M = 'GET';  P = '^/api/hosts$';                               H = { Get-HostsView } }
    @{ M = 'POST'; P = '^/api/hosts$';                               H = { Set-HostFromBody (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/reports/refresh-kept$';                H = { Get-KeptRefreshState } }
    @{ M = 'POST'; P = '^/api/reports/([^/]+)/refresh-kept$';        H = { param($m) Start-KeptRefresh $m[1] $(if ([string]::IsNullOrWhiteSpace($Body)) { $null } else { Read-Json $Body }) } }
    @{ M = 'GET';  P = '^/api/feeds$';                              H = { [ordered]@{ feeds = @(Get-FeedObjects) } } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)$';                       H = { param($m) Assert-Feed $m[1]; Set-FeedSettings $m[1] (Read-Json $Body); [ordered]@{ feed = (@(Get-FeedObjects $m[1]))[0] } } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)/run$';                   H = { param($m) Assert-NotDemo 'asking a feed to run'; Assert-Feed $m[1]
        $t = Set-MggRunRequest -Store $script:Store -Feed $m[1]; $r = Get-RunnerState
        $note = if (-not $r.active) { 'Nothing runs until a runner starts: use Start a pass.' } elseif ($r.mode -eq 'loop') { 'The loop reads run requests at the start of its next pass.' } else { 'The runner reads run requests at the start of a pass: this one waits for the next pass.' }
        [ordered]@{ feed = $m[1]; requestedUtc = $t; runnerActive = [bool]$r.active; note = $note } } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)/run/cancel$';            H = { param($m) Assert-Feed $m[1]; [ordered]@{ feed = $m[1]; removed = [int](Remove-MggRunRequest -Store $script:Store -Feed $m[1]) } } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)/requeue$';               H = { param($m) Assert-Feed $m[1]
        $b = Read-Json $Body
        foreach ($k in $b.Keys) { if ($k -cne 'status') { Stop-Api 400 "Unknown field '$k'. Give status." } }
        if ($b['status'] -cnotin 'Parked', 'Failed') { Stop-Api 400 'status must be Parked or Failed.' }
        if ((@(Get-MggFeed -Store $script:Store -Name $m[1]))[0].Shape -ne 'visit') { Stop-Api 400 'Only a visit feed has items to requeue.' }
        [ordered]@{ feed = $m[1]; status = $b['status']; requeued = (Reset-MggVisitItems -Store $script:Store -Feed $m[1] -Status $b['status']) } } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)/resync$';                H = { param($m) Assert-Feed $m[1]
        # a delta feed forgets its delta link: the next run is a full (baseline) load. The data already collected stays visible until that load is Complete.
        if ((@(Get-MggFeed -Store $script:Store -Name $m[1]))[0].Shape -ne 'delta') { Stop-Api 400 'Only a delta feed has state to clear.' }
        $n = Clear-MggFeedState -Store $script:Store -Feed $m[1]
        [ordered]@{ feed = $m[1]; cleared = [int]$n; note = $(if ($n) { 'The next run of the feed is a full load. The data collected so far stays visible until it is complete.' } else { 'The feed had no state: its next run is a full load anyway.' }) } } }
    @{ M = 'GET';  P = '^/api/feeds/([^/]+)/settings$';              H = { param($m) Assert-Feed $m[1]; Get-FeedSettingsView $m[1] } }
    @{ M = 'POST'; P = '^/api/feeds/([^/]+)/settings$';              H = { param($m) Assert-Feed $m[1]; Set-FeedSettingsFromBody $m[1] (Read-Json $Body); Get-FeedSettingsView $m[1] } }
    @{ M = 'GET';  P = '^/api/loads$';                               H = { Get-Loads $Req } }
    @{ M = 'GET';  P = '^/api/items$';                               H = { Get-Items $Req } }
    @{ M = 'GET';  P = '^/api/setup$';                               H = { Get-Setup } }
    @{ M = 'POST'; P = '^/api/setup$';                               H = { Add-SetupRow (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/setup/unlisted$';                      H = { Get-SetupUnlisted $Req } }
    @{ M = 'POST'; P = '^/api/setup/enable$';                        H = { Set-SetupEnabled (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/setup/proposals$';                     H = { Get-SetupProposals $Req } }
    @{ M = 'POST'; P = '^/api/setup/decision$';                      H = { Set-SetupDecision (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/setup/attributes$';                    H = { Get-SetupAttributes } }
    @{ M = 'POST'; P = '^/api/setup/attribute$';                     H = { Set-SetupAttribute (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/log$';                                 H = { Get-LogTail $Req } }
    @{ M = 'POST'; P = '^/api/runner/start$';                        H = { Start-Runner $(if ([string]::IsNullOrWhiteSpace($Body)) { $null } else { Read-Json $Body }) } }
    @{ M = 'POST'; P = '^/api/runner/stop$';                         H = { Stop-Runner } }
    @{ M = 'POST'; P = '^/api/test/stop$';                          H = { if (-not $TestHooks -and $env:MGG_CONSOLE_TEST_HOOKS -ne '1') { Stop-Api 404 'There is no such request.' }; $script:StopRequested = $true; [ordered]@{ stopping = $true } } }
    @{ M = 'GET';  P = '^/api/notifications$';                      H = { Get-NotificationList } }
    @{ M = 'POST'; P = '^/api/notifications/preview$';              H = { Invoke-NotificationPreview (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/notifications/build$';                H = { Invoke-NotificationBuild (Read-Json $Body) } }
    @{ M = 'POST'; P = '^/api/notifications/send-test$';            H = { Invoke-NotificationTestSend (Read-Json $Body) } }
    @{ M = 'GET';  P = '^/api/notifications/outbox$';               H = { Get-NotificationOutbox } }
    @{ M = 'GET';  P = '^/api/notifications/outbox/([^/]+)$';       H = { param($m) Get-NotificationOutboxFile $m[1] } }
)

function New-RandomHex([int]$Bytes) { $b = [byte[]]::new($Bytes); [Security.Cryptography.RandomNumberGenerator]::Fill($b); (($b | ForEach-Object { $_.ToString('x2') }) -join '') }
$script:Token = New-RandomHex 32
$script:Nonce = New-RandomHex 16
$allowedHosts = @("127.0.0.1:$Port", "localhost:$Port")
$allowedOrigins = @("http://127.0.0.1:$Port", "http://localhost:$Port")

function Send-Response($Ctx, [int]$Status, [string]$Type, [string]$Text, [hashtable]$Extra) {
    $res = $Ctx.Response
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
        $res.StatusCode = $Status
        $res.ContentType = $Type
        $res.Headers['Cache-Control'] = 'no-store'
        $res.Headers['X-Content-Type-Options'] = 'nosniff'
        $res.Headers['Referrer-Policy'] = 'no-referrer'
        if ($Extra) { foreach ($k in $Extra.Keys) { $res.Headers[$k] = $Extra[$k] } }
        $res.ContentLength64 = $bytes.Length
        $res.OutputStream.Write($bytes, 0, $bytes.Length)
    } finally { try { $res.Close() } catch { } }
}

function Send-Json($Ctx, [int]$Status, $Object) {
    $text = ConvertTo-Json -InputObject $Object -Depth 12 -Compress
    Send-Response $Ctx $Status 'application/json; charset=utf-8' (Hide-Secrets $text) $null
}

function Invoke-Request($Ctx) {
    $req = $Ctx.Request
    $path = $req.Url.AbsolutePath
    $status = 200
    try {
        # who may talk to us
        if (-not [Net.IPAddress]::IsLoopback($req.RemoteEndPoint.Address)) { Stop-Api 403 'This console answers only to the machine it runs on.' }
        $hostHeader = [string]$req.Headers['Host']
        if ($hostHeader -cnotin $allowedHosts) { Stop-Api 403 "The Host header must be 127.0.0.1:$Port or localhost:${Port}." }
        $origin = [string]$req.Headers['Origin']
        if ($origin -and $origin -cnotin $allowedOrigins) { Stop-Api 403 'Requests from another origin are refused.' }
        if ($req.HttpMethod -cne 'GET' -and $req.HttpMethod -cne 'POST') { Stop-Api 405 'Only GET and POST are used.' }

        if ($req.HttpMethod -ceq 'GET' -and ($path -ceq '/' -or $path -ceq '/index.html')) {
            $html = [IO.File]::ReadAllText($pagePath).Replace('__MGG_FOOTER__', [Net.WebUtility]::HtmlEncode($script:Product.FooterText)).Replace('__MGG_TOKEN__', $script:Token).Replace('__MGG_NONCE__', $script:Nonce)
            $csp = "default-src 'none'; script-src 'nonce-$($script:Nonce)'; style-src 'nonce-$($script:Nonce)'; connect-src 'self'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
            Send-Response $Ctx 200 'text/html; charset=utf-8' $html @{ 'Content-Security-Policy' = $csp; 'X-Frame-Options' = 'DENY' }
            return 200
        }
        if ($req.HttpMethod -ceq 'GET' -and $path -ceq '/favicon.ico') { Send-Response $Ctx 204 'image/x-icon' '' $null; return 204 }
        if (-not $path.StartsWith('/api/')) { Stop-Api 404 'There is nothing at that address.' }

        # state changes: POST with the token, nothing else
        $Body = $null
        if ($req.HttpMethod -ceq 'POST') {
            $sent = [string]$req.Headers['X-Mgg-Token']
            if (-not $sent -or -not [Security.Cryptography.CryptographicOperations]::FixedTimeEquals([Text.Encoding]::UTF8.GetBytes($sent), [Text.Encoding]::UTF8.GetBytes($script:Token))) {
                Stop-Api 403 'The request has no valid X-Mgg-Token header. Reload the page.'
            }
            if ($req.ContentLength64 -gt 65536) { Stop-Api 400 'The body is too large.' }
            $sr = [IO.StreamReader]::new($req.InputStream, [Text.Encoding]::UTF8)
            $Body = $sr.ReadToEnd()
            if ($Body.Length -gt 65536) { Stop-Api 400 'The body is too large.' }
        }

        # Set up mode: no store, no config. Only the set-up routes answer; every other route (the state-changing ones too) is refused.
        if ($script:SetupMode -and $path -cnotmatch '^/api/wizard(/|$)') { Stop-Api 409 'Nothing is set up yet. Open Set up and follow the steps first.' }

        # Demo mode (or demo state unknown): EVERY Set-up route that writes is refused and writes nothing; Set up is not available on a demo store.
        if ($script:Demo -and $req.HttpMethod -ceq 'POST' -and $path -cmatch '^/api/wizard(/|$)') { Stop-Api 409 $(if ($script:DemoSource -ceq 'unknown') { 'Demo state unknown: Set up is switched off (the demo marker of the store could not be read).' } else { 'This is a demo store (invented data): Set up is not available here, and nothing is written.' }) }

        $matched = $null; $pathKnown = $false
        foreach ($r in $script:Routes) {
            $m = [regex]::Match($path, $r.P)
            if (-not $m.Success) { continue }
            $pathKnown = $true
            if ($r.M -ceq $req.HttpMethod) { $matched = @{ Route = $r; Match = $m }; break }
        }
        if (-not $pathKnown) { Stop-Api 404 'There is no such request.' }
        if (-not $matched) { Stop-Api 405 "$($req.HttpMethod) is not used for this address." }
        $Req = $req
        $groups = @($matched.Match.Groups | ForEach-Object { [string]$_.Value })
        $result = & $matched.Route.H $groups
        Send-Json $Ctx 200 $result
        return 200
    }
    catch {
        $ex = $_.Exception
        $code = $ex.Data['Status']
        if (-not $code) {
            if (Test-MggStoreBusy -Message $ex.Message) { $code = 503; $msg = 'The database is busy. Try again in a moment.' }
            else { $code = 500; $msg = 'The console could not complete the request.'; [Console]::Error.WriteLine((Hide-Secrets "error: $path $($ex.Message)")) }
        } else { $msg = $ex.Message }
        try { Send-Json $Ctx ([int]$code) ([ordered]@{ error = $msg }) } catch { }
        return [int]$code
    }
}

# ---------------------------------------------------------------- main
$listener = $null
$exit = 0
try {
    if (-not $script:SetupMode) { try { $a = $script:OpenArgs; $script:Store = Open-MggStore @a } catch { Stop-Console 2 $_.Exception.Message } }
    $listener = [Net.HttpListener]::new()
    $listener.Prefixes.Add("http://127.0.0.1:$Port/")
    try { $listener.Prefixes.Add("http://localhost:$Port/") } catch { }
    try { $listener.Start() } catch { Stop-Console 2 "cannot listen on 127.0.0.1:${Port}: $($_.Exception.Message)" }
    $url = "http://127.0.0.1:$Port/"
    $script:Booted = $true
    Initialize-Wizard
    Write-Host $(if ($script:SetupMode) { "Console $($script:Version) in SET UP mode on $url (no config with a tenant and a sign-in yet: $ConfigPath)" } else { "Console $($script:Version) for tenant $tenantName on $url ($script:storeLabel)" })
    Write-Host 'Press Ctrl+C to stop.'
    if ($script:Store) { try { $null = Register-EngineEvent -SourceIdentifier PowerShell.Exiting -MessageData $script:Store -Action { try { $null = Set-MggStoreAtRest -Store $Event.MessageData } catch { }; try { Close-MggStore -Store $Event.MessageData } catch { } } } catch { } }
    if (-not $NoBrowser) { try { Start-Process $url } catch { } }
    while ($listener.IsListening -and -not $script:StopRequested) {
    # every way out that PowerShell lets a script catch closes the store: the end of the loop (a stop request), Ctrl+C and exit (the finally below), and the closing of the window (the Exiting event). A clean close of the last connection leaves the store as one file.
        $task = $listener.GetContextAsync()
        while (-not $task.AsyncWaitHandle.WaitOne(300)) { }
        $ctx = $task.Result
        $code = Invoke-Request $ctx
        if ($ctx.Request.HttpMethod -ceq 'POST' -or $code -ge 400) { Write-Host ("{0} {1} {2} {3}" -f ([datetime]::Now.ToString('HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)), $ctx.Request.HttpMethod, $ctx.Request.Url.AbsolutePath, $code) }
    }
}
finally {
    if ($listener) { try { $listener.Close() } catch { } }
    # the output file of a wizard install that was still pending when the console ended (mgg-install-<id>.txt in the temp folder) is not left behind
    if ($script:WizInstall -and $script:WizInstall.Current -and $script:WizInstall.Current.Out) { try { Remove-Item -LiteralPath $script:WizInstall.Current.Out -Force -ErrorAction SilentlyContinue } catch { } }
    if ($script:Store) { try { $null = Set-MggStoreAtRest -Store $script:Store } catch { }; try { Close-MggStore -Store $script:Store } catch { } }
}
exit $exit
