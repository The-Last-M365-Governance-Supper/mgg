# Mgg.Exo.psm1 - the 'exo' connector, kind "module": Exchange Online through the real ExchangeOnlineManagement cmdlets.
# Exchange is the one exception to "plain REST" (DESIGN.md rule 3): the module is much faster than a hand-made call to its
# REST endpoint. The module is installed by the administrator; nothing here installs or imports it at load time.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$script:Connected = $false
$script:ExoInfo = $null                                   # what Connect-MggExo found out about the module (Get-MggExoInfo); $null before the first connect
$script:Checks = [System.Collections.Generic.List[object]]::new()      # the list checks of this run (Get-MggExoCheck)
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking

# The versions of the ExchangeOnlineManagement module the collectors were written and checked against (their comments name 3.9.0). exo.testedVersions in the config replaces the list.
# Any other version is a WARN at the start (it names both). exo.strictVersion = true makes it a refusal. exo.moduleVersion pins one version: it is imported before the connect call
# (the connect call alone loads the HIGHEST installed version) and read back; a different version than the pin is an error.
# VERIFY ON TENANT: that the module release in use pages the bulk lists of the session-style cmdlets (see Get-MggExoList): one release was reported to fail on the second page.
$script:DefaultTestedVersions = @('3.9.0')

function Get-MggExoValue($Dictionary, [string]$Key) {
    if ($Dictionary -is [System.Collections.IDictionary] -and $Dictionary.Contains($Key)) { $Dictionary[$Key] } else { $null }
}

function Test-MggExoAvailable {
    # $true when ExchangeOnlineManagement is installed (or Connect-ExchangeOnline is already a command, which is also how
    # tests fake it). Looks at the module list only: it does not import anything.
    # Test seam: a test sets $global:MggExoModule to 'present' or 'missing' to decide the answer in both directions.
    if ($global:MggExoModule -eq 'present') { return $true }
    if ($global:MggExoModule -eq 'missing') { return $false }
    if (Get-Command Connect-ExchangeOnline -ErrorAction SilentlyContinue) { return $true }
    [bool](Get-Module -ListAvailable -Name ExchangeOnlineManagement -ErrorAction SilentlyContinue)
}

function Get-MggExoLoadedVersion {
    # The version of ExchangeOnlineManagement that is loaded right now (the highest if several), as text; '' when none is. Test seam: $global:MggExoLoadedVersion decides the answer.
    if ($null -ne $global:MggExoLoadedVersion) { return [string]$global:MggExoLoadedVersion }
    $m = @(Get-Module -Name ExchangeOnlineManagement -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1)
    if ($m.Count -gt 0 -and $m[0]) { return [string]$m[0].Version }
    ''
}

function Import-MggExoModule {
    # Imports exactly this version of the module (before the connect call). Test seam: $global:MggExoImportLog (a list) records the request instead of importing.
    # If a child process were ever used for Exchange, the PARENT folder of the module (the folder that holds the version folders) must go first in PSModulePath: putting the
    # version folder itself first silently loads the newer version. No child process is used here.
    param([Parameter(Mandatory)][string]$Version)
    if ($null -ne $global:MggExoImportLog) { $global:MggExoImportLog.Add($Version); return }
    Import-Module -Name ExchangeOnlineManagement -RequiredVersion $Version -Global -ErrorAction Stop
}

function Get-MggExoInfo {
    # What the last Connect-MggExo found: @{ Version; Pinned; Tested; Warning } (Warning is '' when the version is one the collectors were checked against), or $null.
    $script:ExoInfo
}

function Connect-MggExo {
    # App-only connection, once per process. -Config = the runner's config hashtable.
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Config, [string]$ConfigDir)      # -ConfigDir: the folder of the config file; a relative auth.pfxPath is taken from there
    if ($script:Connected) { return }

    # the top-level auth, with connectors.exo.auth laid over it (a separate app registration for Exchange is common)
    $auth = @{}
    $base = Get-MggExoValue $Config 'auth'
    foreach ($k in 'clientId', 'thumbprint', 'pfxPath', 'pfxPasswordEnv', 'clientSecret') { $v = Get-MggExoValue $base $k; if ($v) { $auth[$k] = $v } }
    $own = Get-MggExoValue (Get-MggExoValue (Get-MggExoValue $Config 'connectors') 'exo') 'auth'
    if ($own) {
        if ((Get-MggExoValue $own 'clientSecret') -and -not ((Get-MggExoValue $own 'thumbprint') -or (Get-MggExoValue $own 'pfxPath'))) { throw 'Connect-MggExo: Exchange Online app-only sign-in needs a certificate; a client secret cannot be used for it' }
        if ((Get-MggExoValue $own 'thumbprint') -or (Get-MggExoValue $own 'pfxPath')) { 'thumbprint', 'pfxPath', 'pfxPasswordEnv' | ForEach-Object { $auth.Remove($_) } }
        foreach ($k in 'clientId', 'thumbprint', 'pfxPath', 'pfxPasswordEnv') { $v = Get-MggExoValue $own $k; if ($v) { $auth[$k] = $v } }
    }
    $exo  = Get-MggExoValue $Config 'exo'
    $clientId = [string](Get-MggExoValue $auth 'clientId')
    if (-not $clientId) { throw 'Connect-MggExo: config auth.clientId is missing' }
    $org = [string](Get-MggExoValue $exo 'organization')
    if (-not $org) {
        $tn = [string]$Config['tenantName']
        if (-not $tn) { throw 'Connect-MggExo: config needs exo.organization or tenantName' }
        $org = "$tn.onmicrosoft.com"
    }
    $p = @{ AppId = $clientId; Organization = $org; ShowBanner = $false }

    $thumb = ConvertTo-MggThumbprint ([string](Get-MggExoValue $auth 'thumbprint'))
    $pfx = Resolve-MggConfigPath ([string](Get-MggExoValue $auth 'pfxPath')) $ConfigDir
    if ($thumb) { $p['CertificateThumbprint'] = $thumb }
    elseif ($pfx) {
        $p['CertificateFilePath'] = $pfx
        $envName = [string](Get-MggExoValue $auth 'pfxPasswordEnv')
        if ($envName) {
            $plain = [Environment]::GetEnvironmentVariable($envName)
            if ([string]::IsNullOrEmpty($plain)) { throw "Connect-MggExo: environment variable $envName (auth.pfxPasswordEnv) is not set" }
            $p['CertificatePassword'] = ConvertTo-SecureString -String $plain -AsPlainText -Force      # never written anywhere
        }
    }
    elseif (Get-MggExoValue $auth 'clientSecret') { throw 'Connect-MggExo: Exchange Online app-only sign-in needs a certificate; a client secret cannot be used for it' }
    else { throw 'Connect-MggExo: auth needs thumbprint or pfxPath' }

    if (-not (Test-MggExoAvailable)) { throw 'Connect-MggExo: the ExchangeOnlineManagement module is not installed' }

    # the module version: a pin is imported BEFORE the connect call and read back afterwards; the version that is loaded is recorded either way
    $pin = [string](Get-MggExoValue $exo 'moduleVersion')
    $tested = @(Get-MggExoValue $exo 'testedVersions' | Where-Object { $_ } | ForEach-Object { [string]$_ })
    if ($tested.Count -eq 0) { $tested = $script:DefaultTestedVersions }
    $strict = ((Get-MggExoValue $exo 'strictVersion') -eq $true)
    if ($pin) {
        if ($pin -notmatch '^\d+(\.\d+){1,3}$') { throw "Connect-MggExo: exo.moduleVersion '$pin' is not a version number" }
        Import-MggExoModule -Version $pin
    }
    $null = Connect-ExchangeOnline @p
    $loaded = Get-MggExoLoadedVersion
    if ($pin -and $loaded -ne $pin) {
        throw "Connect-MggExo: exo.moduleVersion pins ExchangeOnlineManagement $pin but version $(if ($loaded) { $loaded } else { '(none)' }) is loaded after the connect. Nothing is read. Remove the other version or fix the pin."
    }
    $warning = ''
    if ($loaded -and $tested -notcontains $loaded) {
        $warning = "ExchangeOnlineManagement $loaded is loaded; the collectors were checked against $($tested -join ', '). Bulk lists of the older session-style cmdlets may not page on another release; the list checks (Get-MggExoList) fail the feed rather than land a partial list."
    }
    elseif (-not $loaded) { $warning = "the loaded version of ExchangeOnlineManagement could not be read; the collectors were checked against $($tested -join ', ')" }
    $script:ExoInfo = @{ Version = $loaded; Pinned = $pin; Tested = $tested; Warning = $warning }
    if ($strict -and $warning) { throw "Connect-MggExo: exo.strictVersion is on and $warning" }
    $script:Connected = $true
}

function Disconnect-MggExo {
    if (-not $script:Connected) { return }
    $script:Connected = $false
    try { $null = Disconnect-ExchangeOnline -Confirm:$false } catch { }
}

function Test-MggExoConnected { $script:Connected }

# Commands an exo collector may use besides Get-* and *-Mgg*: pure utilities that change nothing outside the pipeline.
$script:ExoAllowed = @(
    'Select-Object', 'Where-Object', 'ForEach-Object', 'Sort-Object', 'Group-Object', 'Measure-Object', 'ConvertTo-Json', 'ConvertFrom-Json',
    'Write-Verbose', 'Write-Output', 'Out-Null', 'Compare-Object', 'Select-String', 'Join-String', 'ConvertTo-Csv', 'Test-Path',
    # common aliases
    'select', 'where', 'foreach', '%', '?', 'sort', 'group', 'measure'
)

function Assert-MggExoReadOnly {
    # Parses the collector code and throws unless every command in it is a Get-* command, a *-Mgg* command, a function the
    # file defines itself, or one of a short list of utilities. Refused: Set-/New-/Remove-/Add-/Enable-/Disable-... , Invoke-Expression,
    # and `&` / `.` with a name that is not a literal (the name cannot be known before the code runs).
    #
    # This is a guard against MISTAKES (a copied Set-Mailbox line), not a security boundary: .NET method calls, [type]::Static()
    # calls and the like are not inspected. The real guard is the view-only Exchange role given to the app registration.
    param([Parameter(Mandatory)]$Collector)

    $path = [string]$Collector.Path
    $file = [IO.Path]::GetFileName($path)
    $tokens = $null; $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput([string]$Collector.Code, $path, [ref]$tokens, [ref]$errors)
    if ($errors -and $errors.Count -gt 0) { throw "${file}: syntax error at line $($errors[0].Extent.StartLineNumber): $($errors[0].Message)" }

    $own = @{}
    foreach ($f in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) { $own[$f.Name.ToLowerInvariant()] = $true }

    $bad = [System.Collections.Generic.List[string]]::new()
    foreach ($c in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)) {
        $line = $c.Extent.StartLineNumber
        $first = $c.CommandElements[0]
        $name = $null
        if ($first -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $name = [string]$first.Value }
        $called = $c.InvocationOperator -ne [System.Management.Automation.Language.TokenKind]::Unknown       # & or .
        if ($null -eq $name) {
            $what = $first.Extent.Text
            $bad.Add("${file}:${line}: '$what' is not allowed: a command invoked with & or . must have a literal name")
            continue
        }
        if ($called -and $name -match '[\\/]|\.ps1$') { $bad.Add("${file}:${line}: '$name' is not allowed: running a script file"); continue }
        $ok = $name -match '^Get-[A-Za-z]' -or $name -match '^[A-Za-z]+-Mgg' -or $own.ContainsKey($name.ToLowerInvariant()) -or ($script:ExoAllowed -contains $name)
        if ($name -eq 'Invoke-Expression' -or $name -eq 'iex') { $ok = $false }
        if (-not $ok) { $bad.Add("${file}:${line}: command '$name' is not allowed in an exo collector (read-only: Get-* commands, *-Mgg* commands and a short list of utilities only)") }
    }
    if ($bad.Count -gt 0) { throw ($bad -join '; ') }
}

# ---------------------------------------------------------------- list reads that fail closed
# Why: on one release of the module the first page (1000 objects) of a bulk list of the older session-style cmdlets (Get-DistributionGroup, Get-MailContact, Get-MailUser,
# Get-DynamicDistributionGroup, Get-DynamicDistributionGroupMember) comes back and the failure of the SECOND page arrives on the normal error stream, or no error at all and exactly one page.
# With errors suppressed or only written, the first page looks like the whole list. So every list of an exo collector is read here: the cmdlet runs with -ErrorAction Stop, any error ends the
# read and fails the feed, the two known paging error texts are given a name, and the number of objects is compared with an independent count where one is cheap.
# EXO-prefixed (REST) cmdlets page fine on that release; they go through the same function for the error handling, without the count check (they are the source of the independent count).
$script:PagingTexts = 'Expired or Invalid pagination request|pagination request|stream has been closed|stream was closed'

function Test-MggExoListResult {
    <# Pure. Is a bulk list believable? -Listed = objects the cmdlet returned; -Independent = the count from the REST recipient cmdlet for the same recipient types ($null = none);
       -PageSize = the size of one page of the session-style cmdlets (1000); -MinShare = a list smaller than this share of the independent count fails (the share of the shrink guard of the
       engine, default 0.5). Counts of EXISTENCE only: no timestamp is looked at. Returns @{ Ok; Result; Reason }. Result is the text the run log shows:
         'ok (more than one page)'
         'ok (exactly one page, equals the independent count)'
         'not proven (fewer than one page)'      <- never 'ok': a list under one page says nothing about whether the second page works
       Fails: exactly one page and a larger independent count; exactly one page and no independent count (unless -AcceptExactPage); under MinShare of the independent count;
       fewer than one page while the independent count is one page or more. #>
    param([Parameter(Mandatory)][int]$Listed, $Independent, [int]$PageSize = 1000, [double]$MinShare = 0.5, [switch]$AcceptExactPage)
    $has = ($null -ne $Independent)
    if ($has -and $Listed -lt [math]::Floor($MinShare * [int]$Independent)) {
        return @{ Ok = $false; Result = 'failed'; Reason = "the list has $Listed objects, the independent count is $Independent (less than $([int]($MinShare * 100)) percent of it)" }
    }
    if ($Listed -eq $PageSize) {
        if ($has) {
            if ([int]$Independent -gt $Listed) { return @{ Ok = $false; Result = 'failed'; Reason = "the list has exactly one page ($PageSize objects) and the independent count is ${Independent}: the second page is missing" } }
            return @{ Ok = $true; Result = 'ok (exactly one page, equals the independent count)'; Reason = '' }
        }
        if (-not $AcceptExactPage) { return @{ Ok = $false; Result = 'failed'; Reason = "the list has exactly one page ($PageSize objects) and there is no independent count to compare it with; a release that does not page returns exactly this. exoAcceptExactPage = true in the feed's settings accepts it" } }
        return @{ Ok = $true; Result = 'not proven (exactly one page, no independent count; accepted by setting)'; Reason = '' }
    }
    if ($Listed -gt $PageSize) { return @{ Ok = $true; Result = 'ok (more than one page)'; Reason = '' } }
    if ($has -and [int]$Independent -ge $PageSize) { return @{ Ok = $false; Result = 'failed'; Reason = "the list has $Listed objects (under one page) and the independent count is $Independent (one page or more)" } }
    @{ Ok = $true; Result = 'not proven (fewer than one page)'; Reason = '' }
}

function Get-MggExoCheck {
    # The list checks made since the last call: @{ What; Command; Listed; Independent; Result }. -Clear empties the list (the runner logs them after each feed).
    param([switch]$Clear)
    $r = @($script:Checks)
    if ($Clear) { $script:Checks.Clear() }
    , $r
}

function Invoke-MggExoRead {
    # one cmdlet call, fail closed. -OnItem gets every object as it comes (streamed). Returns the number of objects.
    param([string]$Command, [hashtable]$Parameters, [scriptblock]$OnItem)
    $c = Get-Command -Name $Command -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { throw "Get-MggExoList: the command '$Command' does not exist" }
    $args2 = @{}; foreach ($k in @($Parameters.Keys)) { $args2[$k] = $Parameters[$k] }
    $ev = $null
    $stop = $c.Parameters -and $c.Parameters.ContainsKey('ErrorAction')
    if ($stop) { $args2['ErrorAction'] = 'Stop'; $args2['ErrorVariable'] = 'ev' }
    $n = 0
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Stop'
    try {
        & $Command @args2 | ForEach-Object { $n++; if ($null -ne $OnItem) { $null = & $OnItem $_ } }
    }
    catch {
        $text = "$($_.Exception.Message) $($_.FullyQualifiedErrorId)"
        if ($text -match $script:PagingTexts) {
            throw "Exchange paging failure; this module release may not page bulk lists ($Command returned $n objects, then: $($_.Exception.Message)). Nothing of this list is used. VERIFY ON TENANT which ExchangeOnlineManagement release is loaded (exo.moduleVersion pins one)."
        }
        throw                                            # any other error: as it is (the collectors look at it for 'not found')
    }
    finally { $ErrorActionPreference = $prev }
    if ($ev -and @($ev).Count -gt 0) {                   # an error that was written and not thrown: the list is not complete
        $e = @($ev)[0]
        $text = "$($e.Exception.Message)"
        $why = if ($text -match $script:PagingTexts) { "Exchange paging failure; this module release may not page bulk lists ($Command returned $n objects, then: $text)" } else { "$Command wrote an error after $n objects: $text" }
        throw "$why. Nothing of this list is used."
    }
    $n
}

function Get-MggExoList {
    <# The way an exo collector reads a list. Calls -Command (a Get-* cmdlet; anything else is refused) with -Parameters, streams every object to -OnItem, and:
         - fails on ANY error of the read, also one that was only written to the error stream (errors are never suppressed, never swallowed);
         - names the two known paging errors: "Exchange paging failure; this module release may not page bulk lists";
         - -Style Session (the older session-style cmdlets, bulk): with -CountCommand (a Get-EXO* REST cmdlet that gives the independent count for the same recipient types, run FIRST) and
           Test-MggExoListResult: exactly one page, far fewer than the independent count, or exactly one page with nothing to compare with fails the feed. The result of every check is kept
           (Get-MggExoCheck) and logged by the runner: 'ok ...' or 'not proven (fewer than one page)'.
         - -Style Rest: the error handling only.
       Returns the number of objects. -MinShare: the share of the independent count below which the list fails (default 0.5, the share of the engine's shrink guard).
       VERIFY ON TENANT: that the independent count (a REST recipient cmdlet with the same -RecipientTypeDetails) really counts the same objects as the session-style list. #>
    param([Parameter(Mandatory)][string]$Command, [hashtable]$Parameters = @{}, [Parameter(Mandatory)][scriptblock]$OnItem,
          [ValidateSet('Session', 'Rest')][string]$Style = 'Rest', [string]$What, [string]$CountCommand, [hashtable]$CountParameters = @{}, [bool]$CountCheck = $true,
          [int]$PageSize = 1000, [double]$MinShare = 0.5, [bool]$AcceptExactPage = $false)
    if ($Command -notmatch '^Get-[A-Za-z]') { throw "Get-MggExoList: only Get-* commands are read ('$Command' is not)" }
    if ($CountCommand -and $CountCommand -notmatch '^Get-[A-Za-z]') { throw "Get-MggExoList: the count command must be a Get-* command ('$CountCommand' is not)" }
    $independent = $null
    if ($Style -eq 'Session' -and $CountCommand -and $CountCheck) {
        $independent = Invoke-MggExoRead -Command $CountCommand -Parameters $CountParameters -OnItem $null
    }
    $n = Invoke-MggExoRead -Command $Command -Parameters $Parameters -OnItem $OnItem
    if ($Style -eq 'Session') {
        $v = Test-MggExoListResult -Listed $n -Independent $independent -PageSize $PageSize -MinShare $MinShare -AcceptExactPage:$AcceptExactPage
        $script:Checks.Add(@{ What = $(if ($What) { $What } else { $Command }); Command = $Command; Listed = $n; Independent = $independent; Result = $v.Result })
        if (-not $v.Ok) { throw "Exchange paging failure; this module release may not page bulk lists: $($v.Reason) ($Command). Nothing of this list is used." }
    }
    $n
}

Export-ModuleMember -Function Get-MggExoInfo, Get-MggExoLoadedVersion, Get-MggExoList, Test-MggExoListResult, Get-MggExoCheck, Test-MggExoAvailable, Connect-MggExo, Disconnect-MggExo, Test-MggExoConnected, Assert-MggExoReadOnly
