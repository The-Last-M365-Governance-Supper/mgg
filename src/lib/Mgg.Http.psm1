# Mgg.Http - connectors: token, HTTP, paging, throttling, error classes (DESIGN.md section 5). pwsh 7, plain REST, no modules.
# One long-lived process: tokens, cooldowns and statistics live in this module's memory. Nothing is written to disk.
# HTTP goes through Invoke-WebRequest (API) and Invoke-RestMethod (token endpoint), waits through Start-Sleep, all called
# by those names so tests can shadow them with global functions.
# Read-only: anything but GET is refused unless the call is marked -ReadPost, or -SendMail (the one pinned send of the optional notification sender: POST /users/{from}/sendMail on the 'mail' connector, nothing else). A token or certificate is never logged.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
# Sealed secrets: a client secret in an auth block is sealed text, opened here at sign-in with the sealing certificate (Mgg.Seal.psm1).
Import-Module (Join-Path $PSScriptRoot 'Mgg.Seal.psm1') -DisableNameChecking
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking

class MggHttpError : System.Exception {
    [string]$Connector
    [int]$Status
    [string]$Disposition      # Throttled | Denied | Transient | Terminal
    [int]$RetryAfterSec
    [string]$Method
    [string]$Url
    [string]$Code             # the service's own error code from the error body (Graph error.code, SharePoint odata.error.code); empty when the body had none
    MggHttpError([string]$message) : base($message) {}
}

class MggStop : System.Exception {
    [string]$Kind             # Fail | Retry
    [int]$AfterSec
    MggStop([string]$message, [string]$kind, [int]$afterSec) : base($message) { $this.Kind = $kind; $this.AfterSec = $afterSec }
}

# ---------------------------------------------------------------- the connector table
# Adding a connector is adding an entry here. Nothing else in the module names a connector.
#   Scope     token scope; '{host}' is replaced by the host of the called URL
#   BaseUrl   prefix of a relative -Uri; $null = the -SiteUrl of the call. With a BaseUrl, an absolute URL must be on its host.
#   NextLink  the property of a page that holds the URL of the next page
#   Accept / ContentType   defaults for the request (a -Headers entry wins)
$script:Connectors = @{
    graph   = @{ Scope = 'https://graph.microsoft.com/.default'
                 BaseUrl = 'https://graph.microsoft.com/v1.0'
                 NextLink = '@odata.nextLink'
                 Accept = 'application/json'
                 ContentType = 'application/json; charset=utf-8' }
    spo     = @{ Scope = 'https://{host}/.default'
                 BaseUrl = $null
                 NextLink = 'odata.nextLink'
                 Accept = 'application/json;odata=nometadata'
                 ContentType = 'application/json;odata=nometadata;charset=utf-8' }
    mail    = @{ Scope = 'https://graph.microsoft.com/.default'      # the optional notification sender (src\lib\Mgg.Deliver.psm1): its own app registration, see Get-MggAuth; it only sends, it reads no mail
                 BaseUrl = 'https://graph.microsoft.com/v1.0'
                 NextLink = '@odata.nextLink'
                 Accept = 'application/json'
                 ContentType = 'application/json; charset=utf-8' }
    powerbi = @{ Scope = 'https://analysis.windows.net/powerbi/api/.default'
                 BaseUrl = 'https://api.powerbi.com/v1.0/myorg'
                 NextLink = '@odata.nextLink'
                 Accept = 'application/json'
                 ContentType = 'application/json; charset=utf-8' }
}

# pacing: 'fixed' = minIntervalMs between calls; 'adaptive' = the interval is steered by what the service says (Step-MggPacing), between
# paceFloorMs and paceCeilingMs, starting from minIntervalMs (or the interval learned in an earlier run).
$script:Defaults = @{ retries = 3; backoffSeconds = @(2, 5, 10); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120
                      maxThrottleRetries = 3; minIntervalMs = 0; pacing = 'fixed'; paceFloorMs = 0; paceCeilingMs = 5000; paceStepMs = 25; maxEmptyPages = 25 }

# The three shipped aggressiveness profiles (docs\throttling.md). 'balanced' is exactly the module default, so a tenant that names no profile
# behaves as it always did. The config 'policies' may define a profile of the same name: the config wins. A connector names one with
# connectors.<connector>.profile and may override single values next to it; a feed's own policy (header) wins over both.
$script:Profiles = @{
    gentle     = @{ retries = 5; backoffSeconds = @(5, 15, 30, 60, 120); defaultCooldownSeconds = 120; maxThrottleWaitSeconds = 300; maxThrottleRetries = 5
                    minIntervalMs = 500; paceFloorMs = 250; paceCeilingMs = 10000; paceStepMs = 25 }
    balanced   = @{ retries = 3; backoffSeconds = @(2, 5, 10); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120; maxThrottleRetries = 3
                    minIntervalMs = 0; paceFloorMs = 0; paceCeilingMs = 5000; paceStepMs = 25 }
    aggressive = @{ retries = 2; backoffSeconds = @(1, 3); defaultCooldownSeconds = 30; maxThrottleWaitSeconds = 60; maxThrottleRetries = 2
                    minIntervalMs = 0; paceFloorMs = 0; paceCeilingMs = 2000; paceStepMs = 50 }
}

# Named policies (config 'policies'). A setting is resolved: active policy -> connectors.<connector> -> $script:Defaults.
$script:Policies    = @{}
$script:Policy      = $null                                   # the active policy name, $null = none
$script:LastStartAt = @{}                                     # bucket -> UTC time the last call under it started (minIntervalMs)

$script:Cfg       = $null
$script:Cert      = $null
$script:Tokens    = @{}
$script:CoolUntil = @{}
$script:Calls     = 0
$script:HttpMs    = 0

# ---------------------------------------------------------------- small helpers

function Get-MggV($o, [string]$k) {
    if ($null -eq $o) { return $null }
    if ($o -is [System.Collections.IDictionary]) { if ($o.Contains($k)) { return $o[$k] } else { return $null } }
    $p = $o.PSObject.Properties[$k]
    if ($p) { $p.Value } else { $null }
}

function ConvertFrom-MggJson {
    # Dates stay strings on every PowerShell version (Mgg.Runtime.psm1: ConvertFrom-MggJsonText).
    param([Parameter(Mandatory)][string]$Text)
    ConvertFrom-MggJsonText -Text $Text -AsHashtable -Depth 50
}

function ConvertTo-MggB64Url([byte[]]$b) { [Convert]::ToBase64String($b).TrimEnd('=').Replace('+', '-').Replace('/', '_') }

function ConvertFrom-MggSpoName {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Name)
    if ($Name.StartsWith('OData_')) { $Name = $Name.Substring(6) }
    [regex]::Replace($Name, '_x([0-9a-fA-F]{4})_', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
}

function Get-MggConnectorDef([string]$Connector) {
    $d = $script:Connectors[$Connector]
    if (-not $d) { throw "unknown connector '$Connector' (known: $((@($script:Connectors.Keys) | Sort-Object) -join ', '))" }
    $d
}

function Get-MggProfileTable([string]$Name) {
    # A profile / policy by name: the config's 'policies' first, then the shipped profiles. $null when there is none.
    if (-not $Name) { return $null }
    if ($script:Policies.ContainsKey($Name)) { return $script:Policies[$Name] }
    if ($script:Profiles.ContainsKey($Name)) { return $script:Profiles[$Name] }
    $null
}

function Get-MggSetting([string]$Connector, [string]$Name) {
    # active (feed) policy -> connectors.<connector>.<name> -> the connector's profile -> module default
    $v = $null
    if ($script:Policy) { $v = Get-MggV (Get-MggProfileTable $script:Policy) $Name }
    $cc = Get-MggV (Get-MggV $script:Cfg 'connectors') $Connector
    if ($null -eq $v) { $v = Get-MggV $cc $Name }
    if ($null -eq $v) { $pn = [string](Get-MggV $cc 'profile'); if ($pn) { $v = Get-MggV (Get-MggProfileTable $pn) $Name } }
    if ($null -eq $v) { $script:Defaults[$Name] } else { $v }
}

function Get-MggHttpSetting {
    # The effective value of one setting for a connector under the active policy (what a call would use).
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][string]$Name)
    Assert-MggInitialized
    if (-not $script:Defaults.ContainsKey($Name)) { throw "unknown setting '$Name' (known: $((@($script:Defaults.Keys) | Sort-Object) -join ', '))" }
    Get-MggSetting $Connector $Name
}

# The cooldown bucket: '<connector>|<policy>' while a policy is active, else '<connector>'.
function Get-MggBucket([string]$Connector, [string]$Policy) { if ($Policy) { "$Connector|$Policy" } else { $Connector } }

function Set-MggHttpPolicy {
    # -Name <policy> activates a policy from config 'policies'; $null or '' = none. An unknown name throws.
    param([AllowNull()][AllowEmptyString()][string]$Name)
    Assert-MggInitialized
    if (-not $Name) { $script:Policy = $null; return }
    if (-not (Get-MggProfileTable $Name)) {
        $known = @($script:Policies.Keys | Sort-Object)
        throw "unknown policy '$Name' (known: $(if ($known.Count) { $known -join ', ' } else { 'none defined' }))"
    }
    $script:Policy = $Name
}

function Get-MggHttpPolicy { $script:Policy }

function Assert-MggInitialized {
    if (-not $script:Cfg) { throw 'Initialize-MggHttp has not been called' }
}

# ---------------------------------------------------------------- configuration and state

function Initialize-MggHttp {
    # -ConfigDir: the folder of the config file; a relative auth.pfxPath is taken from there (not from the working directory).
    param([Parameter(Mandatory)]$Config, [string]$ConfigDir)
    $script:ConfigDir = $ConfigDir
    $auth = Get-MggV $Config 'auth'
    $tenantId = [string](Get-MggV $auth 'tenantId')
    if ($tenantId -notmatch '^[A-Za-z0-9][A-Za-z0-9.\-]*$') { throw 'auth.tenantId is missing or not a tenant id / domain name' }
    if (-not (Get-MggV $auth 'clientId')) { throw 'auth.clientId is missing' }
    $allowPlain = ((Get-MggV $Config 'allowPlainSecrets') -eq $true)
    Test-MggAuthBlock $auth 'auth' $allowPlain -Complete
    $ccs0 = Get-MggV $Config 'connectors'
    foreach ($cn0 in $(if ($ccs0 -is [System.Collections.IDictionary]) { @($ccs0.Keys) } else { @() })) {
        $own0 = Get-MggV (Get-MggV $ccs0 $cn0) 'auth'
        if ($own0) { Test-MggAuthBlock $own0 "connectors.$cn0.auth" $allowPlain }
    }
    $script:Cfg = $Config
    $script:Cert = $null
    $script:Policies = @{}
    $pol = Get-MggV $Config 'policies'
    if ($pol -is [System.Collections.IDictionary]) {
        foreach ($e in $pol.GetEnumerator()) {
            if ("$($e.Key)" -cnotmatch '^[a-z][a-z0-9-]*$') { throw "policies: '$($e.Key)' is not a policy name (^[a-z][a-z0-9-]*$)" }
            $script:Policies["$($e.Key)"] = $(if ($e.Value -is [System.Collections.IDictionary]) { $e.Value } else { @{} })
        }
    }
    $ccs = Get-MggV $Config 'connectors'
    foreach ($cn in $(if ($ccs -is [System.Collections.IDictionary]) { @($ccs.Keys) } else { @() })) {
        $pn = [string](Get-MggV (Get-MggV $ccs $cn) 'profile')
        if ($pn -and -not (Get-MggProfileTable $pn)) { throw "connectors.$cn.profile: unknown profile '$pn' (known: $((@($script:Policies.Keys) + @($script:Profiles.Keys) | Sort-Object -Unique) -join ', '))" }
    }
    Reset-MggHttpState
}

function Reset-MggHttpState {
    $script:Tokens = @{}
    $script:CoolUntil = @{}
    $script:LastStartAt = @{}
    $script:Policy = $null
    $script:Calls = 0
    $script:HttpMs = 0
    $script:Rec = [System.Collections.Generic.Dictionary[string, hashtable]]::new()
    $script:RecCtx = @{ Feed = ''; LoadId = 0 }
    $script:RecOn = $true; $script:RecClock = $null; $script:RecFlush = $null; $script:PaceLog = $null
    $script:RecFlushSec = 60; $script:RecLastFlush = [datetime]::UtcNow
    $script:Pace = @{}
}

function Get-MggHttpStats { @{ calls = $script:Calls; ms = $script:HttpMs } }

function Get-MggCooldown {
    # Seconds left on the cooldown bucket of the active policy; -Policy <name> (or '' for none) asks for another bucket.
    param([Parameter(Mandatory)][string]$Connector, [AllowNull()][AllowEmptyString()][string]$Policy)
    $p = if ($PSBoundParameters.ContainsKey('Policy')) { $Policy } else { $script:Policy }
    $u = $script:CoolUntil[(Get-MggBucket $Connector $p)]
    if (-not $u) { return 0 }
    $s = [int][math]::Ceiling(($u - [datetime]::UtcNow).TotalSeconds)
    if ($s -gt 0) { $s } else { 0 }
}

function Set-MggCooldown([string]$Connector, [int]$Seconds) {
    $until = [datetime]::UtcNow.AddSeconds($Seconds)
    if (-not $script:CoolUntil[$Connector] -or $until -gt $script:CoolUntil[$Connector]) { $script:CoolUntil[$Connector] = $until }
}

# ---------------------------------------------------------------- errors, stop, outcome

function Get-MggErrorCode($Content) {
    # The error code of a service answer, parsed from the body: Graph and Power BI {"error":{"code":"..."}}, SharePoint {"odata.error":{"code":"..."}} (or that shape under "error").
    # Empty when the body is not JSON or holds no code. It is the code, not the message text: the code is the stable part (a delta resync, a missing resource and a permission are told apart by it).
    if (-not $Content) { return '' }
    try {
        $o = ConvertFrom-MggJson ([string]$Content)
        if ($o -isnot [System.Collections.IDictionary]) { return '' }
        foreach ($k in 'error', 'odata.error') {
            $e = if ($o.Contains($k)) { $o[$k] } else { $null }
            if ($e -is [System.Collections.IDictionary] -and $e.Contains('code') -and $null -ne $e['code']) {
                $c = ([string]$e['code']).Trim()
                if ($c.Length -gt 120) { $c = $c.Substring(0, 120) }
                return $c
            }
        }
    } catch { }
    ''
}

function New-MggHttpError([string]$Connector, [int]$Status, [string]$Disposition, [string]$Method, [string]$Url, [string]$Message, [int]$RetryAfter = 0, [string]$Code = '') {
    $e = [MggHttpError]::new($Message)
    $e.Connector = $Connector; $e.Status = $Status; $e.Disposition = $Disposition; $e.Method = $Method; $e.Url = $Url; $e.RetryAfterSec = $RetryAfter; $e.Code = $Code
    $e
}

function Stop-MggItem {
    # Stop-MggItem -Fail <message>                      permanent, no retry this cycle
    # Stop-MggItem -Retry [-AfterSec <n>] <message>     try later, no attempt consumed
    param([string]$Fail, [switch]$Retry, [int]$AfterSec = 0, [Parameter(Position = 0)][string]$Message)
    if ($Retry) { throw [MggStop]::new($(if ($Message) { $Message } else { 'retry' }), 'Retry', $AfterSec) }
    if ($PSBoundParameters.ContainsKey('Fail')) { throw [MggStop]::new($(if ($Fail) { $Fail } else { 'failed' }), 'Fail', 0) }
    throw [MggStop]::new($(if ($Message) { $Message } else { 'stopped' }), 'Fail', 0)
}

function Resolve-MggException($Ex) {
    while ($Ex) {
        $n = $Ex.GetType().Name
        if ($n -eq 'MggHttpError' -or $n -eq 'MggStop') { return $Ex }
        if ($Ex.InnerException -and ($Ex -is [System.Management.Automation.RuntimeException] -or $Ex -is [System.Reflection.TargetInvocationException])) { $Ex = $Ex.InnerException } else { break }
    }
    $Ex
}

function Remove-MggUrlQuery([string]$Url) {
    # A URL for a log or an Error column: scheme, host and path stay; the query string and the fragment go (they can carry $filter values, user names, skip tokens).
    if (-not $Url) { return $Url }
    $i = $Url.IndexOfAny([char[]]@('?', '#'))
    if ($i -ge 0) { $Url.Substring(0, $i) } else { $Url }
}

function Get-MggOutcome {
    param([Parameter(Mandatory)]$ErrorRecord)
    $ex = if ($ErrorRecord -is [System.Management.Automation.ErrorRecord]) { $ErrorRecord.Exception } else { $ErrorRecord }
    $ex = Resolve-MggException $ex
    # By type name: the classes are redefined when the module is re-imported.
    $type = $ex.GetType().Name
    if ($type -eq 'MggStop') {
        $ra = if ($ex.Kind -eq 'Retry' -and $ex.AfterSec -gt 0) { $ex.AfterSec } else { $null }
        return @{ outcome = $ex.Kind; error = $ex.Message; retryAfterSec = $ra }
    }
    if ($type -eq 'MggHttpError') {
        $txt = "$($ex.Connector) $($ex.Status) $($ex.Method) $(Remove-MggUrlQuery $ex.Url): $($ex.Message)"
        # errorCode / status: the service's own code and the HTTP status, as fields of their own (the callers record and log them next to the text)
        $codes = @{ errorCode = [string]$ex.Code; status = [int]$ex.Status }
        if ($ex.Disposition -eq 'Throttled') { return @{ outcome = 'Retry'; error = $txt; retryAfterSec = $ex.RetryAfterSec } + $codes }
        if ($ex.Disposition -eq 'Terminal')  { return @{ outcome = 'Fail';  error = $txt; retryAfterSec = $null } + $codes }
        return @{ outcome = 'Error'; error = $txt; retryAfterSec = $null; disposition = [string]$ex.Disposition } + $codes
    }
    $line = ''
    $st = if ($ErrorRecord -is [System.Management.Automation.ErrorRecord]) { $ErrorRecord.ScriptStackTrace } else { $null }
    if ($st) { $line = ($st -split "`r?`n" | Select-Object -First 1) }
    $msg = $ex.Message
    @{ outcome = 'Error'; error = $(if ($line) { "$msg ($line)" } else { $msg }); retryAfterSec = $null }
}

# ---------------------------------------------------------------- certificate and tokens

function Test-MggAuthBlock($Block, [string]$Path, [bool]$AllowPlain, [switch]$Complete) {
    # Exactly one sign-in method per auth block: a certificate (thumbprint, or pfxPath) OR a sealed clientSecret. A connector's own block
    # may name none (it then inherits the default one); -Complete (the default block) needs one. Texts never contain a secret value.
    $cert = [bool]((Get-MggV $Block 'thumbprint') -or (Get-MggV $Block 'pfxPath'))
    $sec = [bool](Get-MggV $Block 'clientSecret')
    if ($cert -and $sec) { throw "$Path names two sign-in methods (a certificate and clientSecret): keep exactly one" }
    if ($Complete -and -not $cert -and -not $sec) { throw "$Path needs one sign-in method: thumbprint or pfxPath (a certificate), or clientSecret (sealed)" }
    if ($sec) {
        $v = Get-MggV $Block 'clientSecret'
        if ($v -isnot [string]) { throw "$Path.clientSecret must be sealed text" }
        if (-not $v.TrimStart().StartsWith('mggseal:') -and -not $AllowPlain) {
            throw "$Path.clientSecret is not sealed. Seal it with tools\Protect-MggSecret.ps1 and put the sealed text in the config (allowPlainSecrets is for tests only)"
        }
    }
}

function Hide-MggSecretText([string]$Text, [string[]]$Secret = @()) {
    # A text that may reach a log, an error or the console: sealed text, a client_secret value (form or JSON) and any named secret are masked.
    if (-not $Text) { return $Text }
    foreach ($x in $Secret) { if ($x -and $x.Length -ge 4) { $Text = $Text.Replace($x, '[hidden]'); $Text = $Text.Replace([uri]::EscapeDataString($x), '[hidden]') } }
    $Text = [regex]::Replace($Text, 'mggseal:v\d+:[A-Za-z0-9+/=:_-]+', '[hidden]')
    $Text = [regex]::Replace($Text, '(?i)(client_secret["'']?\s*[=:]\s*["'']?)[^&\s"'',}]+', '$1[hidden]')
    $Text
}

function Get-MggMailAuth {
    # The sign-in of the mail connector. It NEVER inherits the collector's app silently: connectors.mail.auth must name its own tenantId, clientId and a certificate (or sealed secret);
    # the collector's app is used only when the config says so explicitly (connectors.mail.shareCollectorApp = true).
    $mc = Get-MggV (Get-MggV $script:Cfg 'connectors') 'mail'
    if ((Get-MggV $mc 'shareCollectorApp') -eq $true) { return $null }
    $own = Get-MggV $mc 'auth'
    $hasMethod = [bool]((Get-MggV $own 'thumbprint') -or (Get-MggV $own 'pfxPath') -or (Get-MggV $own 'clientSecret'))
    if (-not $own -or -not (Get-MggV $own 'tenantId') -or -not (Get-MggV $own 'clientId') -or -not $hasMethod) {
        throw 'the mail connector has no sign-in of its own: give connectors.mail.auth a tenantId, a clientId and a certificate (a separate app registration that holds only Mail.Send). It does not use the collector''s app unless connectors.mail.shareCollectorApp is true.'
    }
    $auth = @{}
    foreach ($k in 'tenantId', 'clientId', 'thumbprint', 'pfxPath', 'pfxPasswordEnv', 'clientSecret', 'sealCert') { $v = Get-MggV $own $k; if ($v) { $auth[$k] = $v } }
    if ($auth['clientSecret']) { $auth['clientSecretPath'] = 'connectors.mail.auth.clientSecret' }
    $auth
}

function Test-MggSendMailCall([string]$Connector, [string]$Method, [string]$Url) {
    # THE SECOND PIN (the first is the read-only POST of -ReadPost): a send is allowed only as POST https://graph.microsoft.com/v1.0/users/<one mailbox>/sendMail on the mail connector.
    ($Connector -ceq 'mail') -and ($Method -ceq 'POST') -and ($Url -cmatch '^https://graph\.microsoft\.com/v1\.0/users/[^/?#]+/sendMail\z')
}

function Get-MggAuth([string]$Connector) {
    if ($Connector -ceq 'mail') { $m = Get-MggMailAuth; if ($m) { return $m } }
    # The app a connector signs in with: the top-level auth, with the keys of connectors.<connector>.auth laid over it
    # (one app registration per service is common). An override that names a sign-in method (a certificate or a clientSecret) replaces
    # the base method. clientSecretPath = where the sealed text sits in the config (it is also the name it was sealed under).
    $auth = @{}
    $methodKeys = 'thumbprint', 'pfxPath', 'pfxPasswordEnv', 'clientSecret', 'sealCert', 'clientSecretPath'
    $base = Get-MggV $script:Cfg 'auth'
    foreach ($k in 'tenantId', 'clientId', 'thumbprint', 'pfxPath', 'pfxPasswordEnv', 'clientSecret', 'sealCert') { $v = Get-MggV $base $k; if ($v) { $auth[$k] = $v } }
    if ($auth['clientSecret']) { $auth['clientSecretPath'] = 'auth.clientSecret' }
    $own = Get-MggV (Get-MggV (Get-MggV $script:Cfg 'connectors') $Connector) 'auth'
    if ($own) {
        if ((Get-MggV $own 'thumbprint') -or (Get-MggV $own 'pfxPath') -or (Get-MggV $own 'clientSecret')) { $methodKeys | ForEach-Object { $auth.Remove($_) } }
        foreach ($k in 'tenantId', 'clientId', 'thumbprint', 'pfxPath', 'pfxPasswordEnv', 'clientSecret', 'sealCert') { $v = Get-MggV $own $k; if ($v) { $auth[$k] = $v } }
        if ((Get-MggV $own 'clientSecret')) { $auth['clientSecretPath'] = "connectors.$Connector.auth.clientSecret" }
    }
    $auth
}

function Get-MggClientSecretForm($Auth, [hashtable]$Fields) {
    # The body of the client-secret token request, as the BYTES of the form (application/x-www-form-urlencoded), made straight from the opened SecureString:
    # the secret is never turned into a .NET string by MGG. It goes SecureString -> char[] -> UTF-8 byte[] -> percent-encoded into the form bytes, and every intermediate array is
    # overwritten with zeros before this function returns. The caller overwrites the returned form bytes as soon as the request is done (Get-MggToken, in a finally).
    # What this does not (and cannot) do: SecureString.ToBSTR/Marshal copies live in unmanaged memory until freed here, and the HTTP stack copies the body while it sends it;
    # those copies are not under MGG's control. The sealed text opens only with the certificate; the sealing certificate is the one the sealed text names; sealCert, when set, must be that one.
    $path = [string](Get-MggV $Auth 'clientSecretPath')
    $sealed = [string](Get-MggV $Auth 'clientSecret')
    $want = [string](Get-MggV $Auth 'sealCert')
    if ($want -and $sealed.TrimStart().StartsWith('mggseal:')) {
        $have = ($sealed.Trim() -split ':')[2]
        if ((ConvertTo-MggThumbprint $want) -ne (ConvertTo-MggThumbprint ([string]$have))) { throw "$path was sealed with another certificate than sealCert names" }
    }
    $sec = Resolve-MggSecretSetting -Config $script:Cfg -Path $path -Required
    $bstr = [IntPtr]::Zero; $chars = $null; $raw = $null; $buf = $null
    try {
        $head = [Text.Encoding]::UTF8.GetBytes(((@($Fields.Keys | Sort-Object) | ForEach-Object { [uri]::EscapeDataString([string]$_) + '=' + [uri]::EscapeDataString([string]$Fields[$_]) }) -join '&') + '&client_secret=')
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        $chars = [char[]]::new($sec.Length)
        [Runtime.InteropServices.Marshal]::Copy($bstr, $chars, 0, $chars.Length)
        $raw = [Text.Encoding]::UTF8.GetBytes($chars)
        $buf = [byte[]]::new($head.Length + 3 * $raw.Length)
        [Array]::Copy($head, $buf, $head.Length); $n = $head.Length
        $hex = '0123456789ABCDEF'
        foreach ($b in $raw) {
            if (($b -ge 0x30 -and $b -le 0x39) -or ($b -ge 0x41 -and $b -le 0x5A) -or ($b -ge 0x61 -and $b -le 0x7A) -or $b -eq 0x2D -or $b -eq 0x2E -or $b -eq 0x5F -or $b -eq 0x7E) { $buf[$n++] = $b }
            else { $buf[$n++] = 0x25; $buf[$n++] = [byte][char]$hex[$b -shr 4]; $buf[$n++] = [byte][char]$hex[$b -band 15] }
        }
        $out = [byte[]]::new($n); [Array]::Copy($buf, $out, $n)
        , $out
    } finally {
        if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        if ($chars) { [Array]::Clear($chars, 0, $chars.Length) }
        if ($raw) { [Array]::Clear($raw, 0, $raw.Length) }
        if ($buf) { [Array]::Clear($buf, 0, $buf.Length) }
        $sec.Dispose()
    }
}
function Get-MggClientSecretScrubText($Auth) {
    # ONLY for the error path of a failed token request: the secret as one string, so that a service that echoed it back bare (not as client_secret=...) can be scrubbed out of the message.
    # It exists for the length of that one Hide-MggSecretText call and is dropped at once; a request that succeeds never makes it. Returns $null when the secret cannot be opened.
    try {
        $sec = Resolve-MggSecretSetting -Config $script:Cfg -Path ([string](Get-MggV $Auth 'clientSecretPath')) -Required
        $bstr = [IntPtr]::Zero
        try { $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec); [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) }
        finally { if ($bstr -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }; $sec.Dispose() }
    } catch { $null }
}
function Get-MggCertificate($Auth) {
    if (-not $Auth) { $Auth = Get-MggAuth '' }
    $auth = $Auth
    $pfx = Resolve-MggConfigPath ([string](Get-MggV $auth 'pfxPath')) $script:ConfigDir
    $thumb = ConvertTo-MggThumbprint ([string](Get-MggV $auth 'thumbprint'))
    $certKey = if ($thumb) { "thumb:$thumb" } else { "pfx:$pfx" }
    if (-not $script:Cert) { $script:Cert = @{} }
    if ($script:Cert[$certKey]) { return $script:Cert[$certKey] }
    if ($thumb) {
        $c = @(Get-ChildItem Cert:\LocalMachine\My, Cert:\CurrentUser\My -ErrorAction SilentlyContinue |
               Where-Object { $_.Thumbprint -eq $thumb -and $_.HasPrivateKey }) | Select-Object -First 1
        if (-not $c) { throw "Certificate $thumb with private key not found in LocalMachine\My or CurrentUser\My" }
    } else {
        if (-not (Test-Path -LiteralPath $pfx -PathType Leaf)) { throw "PFX file not found: $pfx" }
        $pfxPass = ''
        $envName = [string](Get-MggV $auth 'pfxPasswordEnv')
        if ($envName) {
            $pfxPass = [Environment]::GetEnvironmentVariable($envName)
            if ([string]::IsNullOrEmpty($pfxPass)) { throw "environment variable $envName (auth.pfxPasswordEnv) is not set" }
        }
        # The key stays in memory where the platform allows it: no key file is left on the host.
        $flags = if ($IsWindows -or $IsLinux) { [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet }
                 else { [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::DefaultKeySet }
        try {
            $c = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new((Convert-Path -LiteralPath $pfx), [string]$pfxPass, $flags)
        } catch {
            throw "PFX file $pfx could not be opened: $($_.Exception.Message)"
        }
        if (-not $c.HasPrivateKey) { throw "PFX file $pfx holds no private key" }
    }
    $script:Cert[$certKey] = $c
    $c
}

function Get-MggToken {
    # -SiteUrl: any URL on the host the token is for; needed by a connector whose scope depends on the host.
    param([Parameter(Mandatory)][string]$Connector, [string]$SiteUrl, [switch]$ForceRefresh)
    Assert-MggInitialized
    $def = Get-MggConnectorDef $Connector
    $scope = [string]$def.Scope
    if ($scope.Contains('{host}')) {
        $u = $null
        if (-not $SiteUrl -or -not [uri]::TryCreate($SiteUrl, [UriKind]::Absolute, [ref]$u) -or -not $u.Host) { throw "connector $Connector needs a URL to derive the token scope" }
        $scope = $scope.Replace('{host}', $u.Host.ToLowerInvariant())
    }
    $auth = Get-MggAuth $Connector
    $clientId = [string](Get-MggV $auth 'clientId')
    $key = "$clientId|$scope"
    if ($ForceRefresh) { $script:Tokens.Remove($key) }
    else {
        $m = $script:Tokens[$key]
        if ($m -and $m.exp -gt [datetime]::UtcNow.AddMinutes(5)) { return $m.tok }
    }
    $tenantId = [string](Get-MggV $auth 'tenantId')
    $tokenUri = "https://login.microsoftonline.com/$tenantId/oauth2/v2.0/token"
    $timeout = [int](Get-MggV $script:Cfg 'httpTimeoutSeconds'); if ($timeout -le 0) { $timeout = 100 }
    $formType = $null
    if (Get-MggV $auth 'clientSecret') {
        # SharePoint REST app-only rejects an Entra client-secret token: it needs a certificate (Sites.Selected / FullControl with a cert).
        # Refuse here with a clear message rather than let the sign-in fail at the service, the same way the Exchange connector refuses a secret.
        if ($Connector -eq 'spo') { throw 'SharePoint app-only sign-in needs a certificate; a client secret cannot be used for it (give connectors.spo.auth its own thumbprint)' }
        # client secret: opened from its sealed text only for this request; the certificate is used to open it and is not sent anywhere
        $body = Get-MggClientSecretForm $auth @{ client_id = $clientId; scope = $scope; grant_type = 'client_credentials' }      # the form as bytes, no string holds the secret
        $formType = 'application/x-www-form-urlencoded'
    } else {
        $cert = Get-MggCertificate $auth
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $hdr = [ordered]@{ alg = 'RS256'; typ = 'JWT'; x5t = (ConvertTo-MggB64Url $cert.GetCertHash()) } | ConvertTo-Json -Compress
        $pl  = [ordered]@{ aud = $tokenUri; iss = $clientId; sub = $clientId; jti = [guid]::NewGuid().ToString(); nbf = $now; exp = $now + 600 } | ConvertTo-Json -Compress
        $unsigned = (ConvertTo-MggB64Url ([Text.Encoding]::UTF8.GetBytes($hdr))) + '.' + (ConvertTo-MggB64Url ([Text.Encoding]::UTF8.GetBytes($pl)))
        $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
        if (-not $rsa) { throw 'the certificate has no RSA private key' }
        $sig = $rsa.SignData([Text.Encoding]::UTF8.GetBytes($unsigned), [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $body = @{
            client_id = $clientId; scope = $scope; grant_type = 'client_credentials'
            client_assertion_type = 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
            client_assertion = "$unsigned.$(ConvertTo-MggB64Url $sig)" }
    }
    try {
        $r = if ($formType) { Invoke-RestMethod -Method Post -Uri $tokenUri -TimeoutSec $timeout -ContentType $formType -Body $body } else { Invoke-RestMethod -Method Post -Uri $tokenUri -TimeoutSec $timeout -Body $body }
    } catch {
        $d = if ($_.ErrorDetails) { [string]$_.ErrorDetails.Message } else { '' }
        if ($d.Length -gt 300) { $d = $d.Substring(0, 300) }
        $scrub = if ($formType) { Get-MggClientSecretScrubText $auth } else { $null }
        $msg = Hide-MggSecretText "token request for connector $Connector failed: $($_.Exception.Message) $d".Trim() @($scrub)
        $scrub = $null
        throw $msg
    } finally {
        if ($body -is [byte[]]) { [Array]::Clear($body, 0, $body.Length) }      # the form with the secret in it: overwritten as soon as the request is done
        $body = $null
    }
    $tok = [string](Get-MggV $r 'access_token')
    if (-not $tok) { throw "token request for connector $Connector returned no access_token" }
    $script:Tokens[$key] = @{ tok = $tok; exp = [datetime]::UtcNow.AddSeconds([int](Get-MggV $r 'expires_in')) }
    $tok
}

# ---------------------------------------------------------------- recording: what happened, counted per minute (docs\throttling.md)
# Counted in memory per (minute, connector, API host name, feed, load) and written to the store in batches (Register-MggHttpHook). Only counts, sums,
# maxima and one trimmed scope word are kept: never a URL, a query string, an item key, a user, a site or a token.
$script:Inv         = [Globalization.CultureInfo]::InvariantCulture
$script:Rec         = [System.Collections.Generic.Dictionary[string, hashtable]]::new()
$script:RecCtx      = @{ Feed = ''; LoadId = 0 }
$script:RecOn       = $true
$script:RecClock    = $null                                       # tests: a scriptblock that returns the UTC time
$script:RecFlush    = $null                                       # hook: param($rows), writes a batch to the store
$script:RecFlushSec = 60
$script:RecLastFlush = [datetime]::UtcNow
$script:PaceLog     = $null                                       # hook: param($data), one line per change of pace
$script:Pace        = @{}                                         # connector -> @{ IntervalMs; OkRun; LearnedUtc; Dirty; Started }
$script:LatEdges    = [int[]]@(50, 100, 200, 400, 800, 1600, 3200)   # upper edges in ms of LatB1..LatB7; LatB8 = slower
# A signal counts as a warning at this limit percentage (Microsoft Graph sends x-ms-throttle-limit-percentage only above 0.8)
# or when the remaining quota is below this share of the limit.
$script:WarnPct            = 0.8
$script:WarnRemainingShare = 0.1
$script:RecBufferMax = 20000                                      # a store that stays unreachable cannot grow the buffer without end

function Get-MggRecNow { if ($script:RecClock) { [datetime](& $script:RecClock) } else { [datetime]::UtcNow } }

function New-MggRecEntry([string]$Minute, [string]$Connector, [string]$ApiHost, [string]$Feed, [long]$LoadId) {
    @{ MinuteUtc = $Minute; Connector = $Connector; ApiHost = $ApiHost; Feed = $Feed; LoadId = $LoadId
       Requests = 0L; Ok2xx = 0L; Denied = 0L; NotFound = 0L; Status429 = 0L; Status503504 = 0L; Other5xx = 0L; OtherStatus = 0L; NetErrors = 0L; Throttled = 0L
       ToldWaitSec = 0.0; WaitCooldownSec = 0.0; WaitBackoffSec = 0.0; WaitPacingSec = 0.0
       BytesIn = 0L; LatencySumMs = 0L; LatencyMaxMs = 0L
       LatB1 = 0L; LatB2 = 0L; LatB3 = 0L; LatB4 = 0L; LatB5 = 0L; LatB6 = 0L; LatB7 = 0L; LatB8 = 0L
       MaxLimitPct = $null; MinRemaining = $null; RemainingLimit = $null; Warnings = 0L; ThrottleScope = $null }
}

function Get-MggRecEntry([string]$Connector, [string]$ApiHost) {
    $min = (Get-MggRecNow).ToString("yyyy-MM-dd'T'HH:mm':00Z'", $script:Inv)
    $key = "$min|$Connector|$ApiHost|$($script:RecCtx.Feed)|$($script:RecCtx.LoadId)"
    $e = $null
    if (-not $script:Rec.TryGetValue($key, [ref]$e)) {
        $e = New-MggRecEntry $min $Connector $ApiHost $script:RecCtx.Feed ([long]$script:RecCtx.LoadId)
        $script:Rec[$key] = $e
    }
    $e
}

function ConvertTo-MggScopeText([string]$Scope, [string]$Info) {
    # The scope of a throttle, trimmed to two words, for an operator to read. Microsoft Graph documents x-ms-throttle-scope as
    # <Scope>/<Limit>/<ApplicationId>/<TenantId|UserId|ResourceId>: the identifiers are dropped, and only known words are kept.
    # x-ms-throttle-information is a reason word (for example ResourceUnitLimitExceeded): kept when it is one plain word.
    $out = @()
    if ($Scope) {
        $p = $Scope.Trim().Split('/')
        $s = if ($p[0] -cin 'Tenant_Application', 'Tenant', 'Application') { $p[0] } else { 'Other' }
        $l = if ($p.Count -gt 1 -and $p[1] -cin 'Read', 'Write', 'ReadWrite') { '/' + $p[1] } else { '' }
        $out += "$s$l"
    }
    if ($Info) { $i = $Info.Trim(); $out += $(if ($i -cmatch '^[A-Za-z]{3,40}$') { $i } else { 'OtherReason' }) }
    ($out -join ' ')
}

function Add-MggRecCall($E, [int]$Status, [long]$Ms, [long]$Bytes, $Headers, [bool]$Throttled, [int]$ToldSec) {
    # Counts one answer. Returns $true when the answer carried a warning signal (limit percentage at or above 0.8, or the remaining quota
    # below a tenth of the limit).
    $E.Requests++
    if ($Status -ge 200 -and $Status -lt 300) { $E.Ok2xx++ }
    elseif ($Status -eq 0) { $E.NetErrors++ }
    elseif ($Status -eq 401 -or $Status -eq 403) { $E.Denied++ }
    elseif ($Status -eq 404) { $E.NotFound++ }
    elseif ($Status -eq 429) { $E.Status429++ }
    elseif ($Status -eq 503 -or $Status -eq 504) { $E.Status503504++ }
    elseif ($Status -ge 500) { $E.Other5xx++ }
    else { $E.OtherStatus++ }
    $E.BytesIn += $Bytes
    $E.LatencySumMs += $Ms
    if ($Ms -gt $E.LatencyMaxMs) { $E.LatencyMaxMs = $Ms }
    $b = 8
    for ($i = 0; $i -lt 7; $i++) { if ($Ms -le $script:LatEdges[$i]) { $b = $i + 1; break } }
    $E["LatB$b"]++
    $warn = $false
    $scope = $null; $info = $null; $limit = $null; $remaining = $null
    if ($Headers) {
        foreach ($k in $Headers.Keys) {
            $n = "$k"
            if ($n.Length -lt 9) { continue }
            $v = $Headers[$k]
            if ($v -is [System.Collections.IEnumerable] -and $v -isnot [string]) { $v = @($v)[0] }
            if ($n.StartsWith('x-ms-throttle-', [StringComparison]::OrdinalIgnoreCase)) {
                $m = $n.Substring(14).ToLowerInvariant()
                if ($m -eq 'limit-percentage') {
                    $d = 0.0
                    if ([double]::TryParse([string]$v, [Globalization.NumberStyles]::Float, $script:Inv, [ref]$d)) {
                        if ($null -eq $E.MaxLimitPct -or $d -gt $E.MaxLimitPct) { $E.MaxLimitPct = $d }
                        if ($d -ge $script:WarnPct) { $warn = $true }
                    }
                }
                elseif ($m -eq 'scope') { $scope = [string]$v }
                elseif ($m -eq 'information') { $info = [string]$v }
            }
            elseif ($n.StartsWith('RateLimit-', [StringComparison]::OrdinalIgnoreCase)) {
                $m = $n.Substring(10).ToLowerInvariant(); $x = 0L
                if (($m -eq 'limit' -or $m -eq 'remaining') -and [long]::TryParse(([string]$v).Trim(), [ref]$x)) { if ($m -eq 'limit') { $limit = $x } else { $remaining = $x } }
            }
        }
        if ($null -ne $remaining -and ($null -eq $E.MinRemaining -or $remaining -lt $E.MinRemaining)) {
            $E.MinRemaining = $remaining; $E.RemainingLimit = $limit
            if ($limit -and $remaining -lt $limit * $script:WarnRemainingShare) { $warn = $true }
        }
    }
    if ($warn) { $E.Warnings++ }
    if ($Throttled) {
        $E.Throttled++
        $E.ToldWaitSec += $ToldSec
        $t = ConvertTo-MggScopeText $scope $info
        if ($t) { $E.ThrottleScope = $t }
    }
    $warn
}

function Wait-Mgg([string]$Connector, [string]$ApiHost, [string]$Cause, [double]$Seconds, [int]$Milliseconds = 0) {
    # Every wait of this module goes through here: it is counted by cause (cooldown = what the service asked, backoff = after an error,
    # pacing = the interval between calls) and then slept with Start-Sleep (tests shadow it).
    if ($script:RecOn) {
        $e = Get-MggRecEntry $Connector $ApiHost
        $s = $Seconds + $Milliseconds / 1000.0
        if ($Cause -eq 'cooldown') { $e.WaitCooldownSec += $s } elseif ($Cause -eq 'backoff') { $e.WaitBackoffSec += $s } else { $e.WaitPacingSec += $s }
        Test-MggRecFlush
    }
    if ($Milliseconds -gt 0) { Start-Sleep -Milliseconds $Milliseconds } else { Start-Sleep -Seconds $Seconds }
}

function Test-MggRecFlush {
    # a failing write never fails a call: the rows go back into the buffer and the hook has said why
    if ($script:RecFlush -and ((Get-MggRecNow) - $script:RecLastFlush).TotalSeconds -ge $script:RecFlushSec) { try { $null = Invoke-MggHttpFlush } catch { } }
}

function Restore-MggRec($Rows) {
    # Rows that could not be written go back into the buffer (added to what is there for the same key), up to a limit.
    foreach ($r in $Rows) {
        $key = "$($r.MinuteUtc)|$($r.Connector)|$($r.ApiHost)|$($r.Feed)|$($r.LoadId)"
        $e = $null
        if ($script:Rec.TryGetValue($key, [ref]$e)) {
            foreach ($f in 'Requests', 'Ok2xx', 'Denied', 'NotFound', 'Status429', 'Status503504', 'Other5xx', 'OtherStatus', 'NetErrors', 'Throttled', 'Warnings', 'BytesIn', 'LatencySumMs',
                           'LatB1', 'LatB2', 'LatB3', 'LatB4', 'LatB5', 'LatB6', 'LatB7', 'LatB8', 'ToldWaitSec', 'WaitCooldownSec', 'WaitBackoffSec', 'WaitPacingSec') { $e[$f] += $r.$f }
            if ($r.LatencyMaxMs -gt $e.LatencyMaxMs) { $e.LatencyMaxMs = $r.LatencyMaxMs }
            if ($null -ne $r.MaxLimitPct -and ($null -eq $e.MaxLimitPct -or $r.MaxLimitPct -gt $e.MaxLimitPct)) { $e.MaxLimitPct = $r.MaxLimitPct }
            if ($null -ne $r.MinRemaining -and ($null -eq $e.MinRemaining -or $r.MinRemaining -lt $e.MinRemaining)) { $e.MinRemaining = $r.MinRemaining; $e.RemainingLimit = $r.RemainingLimit }
            if ($r.ThrottleScope) { $e.ThrottleScope = $r.ThrottleScope }
        }
        elseif ($script:Rec.Count -lt $script:RecBufferMax) {
            $h = @{}; foreach ($p in $r.PSObject.Properties) { $h[$p.Name] = $p.Value }
            $script:Rec[$key] = $h
        }
    }
}

function Get-MggHttpRecord {
    # The counted minutes as rows (objects with the columns of the store table HttpMinute). -Drain removes them from the buffer;
    # -CompleteOnly leaves the minute that is still running (a minute is written when it is over, or at the end of a feed).
    [CmdletBinding()]
    param([switch]$Drain, [switch]$CompleteOnly)
    $cur = (Get-MggRecNow).ToString("yyyy-MM-dd'T'HH:mm':00Z'", $script:Inv)
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($k in @($script:Rec.Keys)) {
        $e = $script:Rec[$k]
        if ($CompleteOnly -and [string]::CompareOrdinal([string]$e.MinuteUtc, $cur) -ge 0) { continue }
        $out.Add([pscustomobject]$e)
        if ($Drain) { $null = $script:Rec.Remove($k) }
    }
    $out.ToArray()
}

function Invoke-MggHttpFlush {
    # Hands the counted minutes to the hook (the runner writes them to the store). -All: the running minute too. A failing hook puts the rows back.
    [CmdletBinding()]
    param([switch]$All)
    $script:RecLastFlush = Get-MggRecNow
    if (-not $script:RecFlush) { return 0 }
    $rows = @(Get-MggHttpRecord -Drain -CompleteOnly:(-not $All))
    if ($rows.Count -eq 0) { return 0 }
    try { & $script:RecFlush $rows }
    catch { Restore-MggRec $rows; throw }
    $rows.Count
}

function Register-MggHttpHook {
    # -Flush: a scriptblock, param($rows): writes a batch of counted minutes. -PaceLog: a scriptblock, param($data): one change of pace.
    # -FlushSeconds: at most this long between two writes while calls are made (default 60). $null for a hook removes it.
    [CmdletBinding()]
    param([scriptblock]$Flush, [scriptblock]$PaceLog, [int]$FlushSeconds = 60)
    $script:RecFlush = $Flush; $script:PaceLog = $PaceLog
    $script:RecFlushSec = [math]::Max(1, $FlushSeconds)
    $script:RecLastFlush = Get-MggRecNow
}

function Set-MggHttpContext {
    # The feed and load the following calls belong to (names only). Feed '' = none.
    [CmdletBinding()]
    param([string]$Feed = '', [long]$LoadId = 0)
    $script:RecCtx = @{ Feed = $Feed; LoadId = $LoadId }
}

function Set-MggHttpRecording {
    # Recording is on. A test or a benchmark may switch it off, and set the clock the minutes are cut by ($null = the real clock).
    [CmdletBinding()]
    param([bool]$Enabled = $true, [scriptblock]$Clock)
    $script:RecOn = $Enabled
    $script:RecClock = $Clock
}

# ---------------------------------------------------------------- adaptive pacing (a pure control loop and its glue)

function Step-MggPacing {
    # The control loop as a pure function: state + observation -> new state. No clock, no HTTP, no globals.
    #   State        @{ IntervalMs; OkRun }       the gap between two calls now, and how many quiet calls in a row there have been
    #   Observation  @{ Kind = 'ok' | 'warn' | 'refused'; RetryAfterSec }
    #   Limits       @{ FloorMs; CeilingMs; StepMs; SpeedUpAfter (20); SlowFactor (2.0); WarnFactor (1.25) }
    # Rules: a refusal multiplies the interval (at least +100 ms); a warning signal multiplies it by the smaller WarnFactor; every SpeedUpAfter
    # quiet calls the interval shrinks by StepMs. The result always lies between FloorMs and CeilingMs.
    # WaitSec is the Retry-After of the observation, returned unchanged: the caller waits it in full before anything else. This function
    # can only change the gap that follows that wait, never shorten the wait.
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$State, [Parameter(Mandatory)][System.Collections.IDictionary]$Observation, [Parameter(Mandatory)][System.Collections.IDictionary]$Limits)
    $cur = [double](Get-MggV $State 'IntervalMs'); $run = [int](Get-MggV $State 'OkRun')
    $floor = [double](Get-MggV $Limits 'FloorMs'); $ceil = [double](Get-MggV $Limits 'CeilingMs'); if ($ceil -lt $floor) { $ceil = $floor }
    $step = [double](Get-MggV $Limits 'StepMs'); if ($step -le 0) { $step = 25 }
    $every = [int](Get-MggV $Limits 'SpeedUpAfter'); if ($every -le 0) { $every = 20 }
    $slow = [double](Get-MggV $Limits 'SlowFactor'); if ($slow -le 1) { $slow = 2.0 }
    $warnF = [double](Get-MggV $Limits 'WarnFactor'); if ($warnF -le 1) { $warnF = 1.25 }
    $clamp = { param([double]$x) [double][math]::Round([math]::Min($ceil, [math]::Max($floor, $x))) }
    $start = & $clamp $cur
    $next = $start; $reason = $null
    switch ([string](Get-MggV $Observation 'Kind')) {
        'refused' { $next = & $clamp ([math]::Max($start * $slow, $start + 100)); $run = 0; $reason = "refusal: slower (x$slow)" }
        'warn'    { $next = & $clamp ([math]::Max($start * $warnF, $start + $step)); $run = 0; $reason = "warning signal: slower (x$warnF)" }
        default   { $run++; if ($run -ge $every) { $next = & $clamp ($start - $step); $run = 0; if ($next -lt $start) { $reason = "no signal for $every calls: faster by $([int]($start - $next)) ms" } } }
    }
    if ($next -eq $start -and $start -ne $cur) { $reason = 'moved into the limits of the profile' }
    elseif ($next -ne $start -and -not $reason) { $reason = 'moved' }
    @{ IntervalMs = [int]$next; OkRun = $run; Changed = ([int]$next -ne [int]$cur); Reason = $reason; WaitSec = [int](Get-MggV $Observation 'RetryAfterSec') }
}

function Get-MggPaceStart {
    # The interval a run starts from: the learned one, drawn back towards the profile's default as it gets old (half-way after HalfLifeHours).
    # Unreadable time = the default.
    [CmdletBinding()]
    param([double]$LearnedMs, [string]$LearnedUtc, [double]$DefaultMs, [datetime]$NowUtc = [datetime]::UtcNow, [double]$HalfLifeHours = 24)
    $t = [datetime]::MinValue
    if (-not [datetime]::TryParse($LearnedUtc, $script:Inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$t)) { return [int][math]::Round($DefaultMs) }
    $age = [math]::Max(0, ($NowUtc - $t).TotalHours)
    $w = [math]::Pow(0.5, $age / [math]::Max(0.01, $HalfLifeHours))
    [int][math]::Round($DefaultMs + ($LearnedMs - $DefaultMs) * $w)
}

function Set-MggPaceState {
    # The interval learned in an earlier run (the runner reads Meta Pace:<connector>). It is drawn towards the default at the first call of the connector.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][int]$IntervalMs, [Parameter(Mandatory)][string]$LearnedUtc)
    $script:Pace[$Connector] = @{ IntervalMs = $IntervalMs; OkRun = 0; LearnedUtc = $LearnedUtc; Dirty = $false; Started = $false }
}

function Get-MggPaceState {
    # The learned intervals that changed since the last time (the runner keeps them in Meta). -All: every connector that has one.
    [CmdletBinding()]
    param([switch]$All)
    foreach ($k in @($script:Pace.Keys)) {
        $p = $script:Pace[$k]
        if ($All -or $p.Dirty) { [pscustomobject]@{ Connector = $k; IntervalMs = [int]$p.IntervalMs; LearnedUtc = [string]$p.LearnedUtc }; $p.Dirty = $false }
    }
}

function Get-MggPaceFor([string]$Connector, [double]$DefaultMs) {
    # The adaptive state of a connector, made at its first use from the learned interval (decayed) or the profile default.
    $p = $script:Pace[$Connector]
    if (-not $p) { $p = @{ IntervalMs = [int]$DefaultMs; OkRun = 0; LearnedUtc = $null; Dirty = $false; Started = $true }; $script:Pace[$Connector] = $p }
    elseif (-not $p.Started) {
        $p.IntervalMs = Get-MggPaceStart -LearnedMs $p.IntervalMs -LearnedUtc $p.LearnedUtc -DefaultMs $DefaultMs -NowUtc (Get-MggRecNow)
        $p.Started = $true
    }
    $p
}

# ---------------------------------------------------------------- the HTTP core

function Get-MggHeader($Headers, [string]$Name) {
    if (-not $Headers) { return $null }
    $v = $null
    foreach ($k in @($Headers.Keys)) { if ("$k" -ieq $Name) { $v = $Headers[$k]; break } }
    if ($v -is [System.Collections.IEnumerable] -and $v -isnot [string]) { $v = @($v)[0] }
    $v
}

function Get-MggRetryAfter($Headers, [int]$Default) {
    # Seconds or an HTTP date; absent or unreadable = the default. Clamped 1-3600.
    $v = Get-MggHeader $Headers 'Retry-After'
    $secs = $null
    if ($v) {
        $s = [string]$v
        $n = 0
        if ([int]::TryParse($s.Trim(), [ref]$n)) { $secs = $n }
        else {
            $d = [datetime]::MinValue
            if ([datetime]::TryParse($s, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$d)) {
                $secs = [int][math]::Ceiling(($d - [datetime]::UtcNow).TotalSeconds)
            }
        }
    }
    if ($null -eq $secs) { $secs = $Default }
    [math]::Max(1, [math]::Min(3600, [int]$secs))
}

function Get-MggSharePointHost {
    # The SharePoint hosts of the configured tenant: <tenantName>.sharepoint.com, -my and -admin, and the config's spoHost / adminHost when set.
    # Empty when the config names none of them (the host must then end in .sharepoint.com).
    $h = [System.Collections.Generic.List[string]]::new()
    $t = [string](Get-MggV $script:Cfg 'tenantName')
    if ($t -match '^[A-Za-z0-9][A-Za-z0-9-]*$') { foreach ($x in "$t.sharepoint.com", "$t-my.sharepoint.com", "$t-admin.sharepoint.com") { $h.Add($x.ToLowerInvariant()) } }
    foreach ($k in 'spoHost', 'adminHost') { $v = [string](Get-MggV $script:Cfg $k); if ($v) { $h.Add($v.ToLowerInvariant()) } }
    $h.ToArray()
}

function Resolve-MggUrl($Def, [string]$Connector, [string]$Uri, [string]$SiteUrl) {
    if ($Uri -match '^[A-Za-z][A-Za-z0-9+.\-]*://') { $url = $Uri }
    else {
        $base = if ($Def.BaseUrl) { [string]$Def.BaseUrl } else { $SiteUrl }
        if (-not $base) { throw "connector $Connector needs -SiteUrl for a relative -Uri" }
        $url = $base.TrimEnd('/') + '/' + $Uri.TrimStart('/')
    }
    $u = $null
    if (-not [uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -ne 'https' -or -not $u.Host) { throw "not an https URL: $(Remove-MggUrlQuery $url)" }
    # A token is sent only to the host it was issued for.
    if ($Def.BaseUrl -and $u.Host -ine ([uri]$Def.BaseUrl).Host) {
        throw (New-MggHttpError $Connector 0 'Terminal' 'GET' $url "connector $Connector does not call host $($u.Host)")
    }
    # The connector without a fixed base (spo): the host must be one of the tenant's SharePoint hosts.
    if (-not $Def.BaseUrl -and $Def.Scope -like '*{host}*') {
        $allowed = @(Get-MggSharePointHost)
        if ($allowed.Count -gt 0) { $okHost = $allowed -contains $u.Host.ToLowerInvariant() } else { $okHost = $u.Host -like '*.sharepoint.com' }
        if (-not $okHost) { throw (New-MggHttpError $Connector 0 'Terminal' 'GET' $url "connector $Connector does not call host $($u.Host)") }
    }
    $url
}

function Invoke-MggApi {
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][string]$Uri, [string]$SiteUrl,
          [string]$Method = 'GET', $Body, [System.Collections.IDictionary]$Headers, [int[]]$AllowStatus, [switch]$ReadPost, [switch]$NotJson, [switch]$SendMail, [switch]$AllowArray)
    Assert-MggInitialized
    $def = Get-MggConnectorDef $Connector
    $Method = $Method.ToUpperInvariant()
    $url = Resolve-MggUrl $def $Connector $Uri $SiteUrl

    # Rule 2: read-only. Checked before anything leaves the process, the token request included.
    if ($Method -ne 'GET' -and -not $ReadPost -and -not $SendMail) {
        throw (New-MggHttpError $Connector 0 'Terminal' $Method $url "read-only: $Method is refused (mark a read API that is not GET with -ReadPost)")
    }
    # -ReadPost opens POST and nothing else: a PATCH, PUT or DELETE is refused whatever the mark says
    if ($ReadPost -and $Method -ne 'POST') {
        throw (New-MggHttpError $Connector 0 'Terminal' $Method $url 'refused: -ReadPost is only for POST (a read API that happens to use POST)')
    }
    # the pinned send: -SendMail is valid for one call shape only, and the mail connector carries no other call
    if ($SendMail -and ($ReadPost -or -not (Test-MggSendMailCall $Connector $Method $url))) {
        throw (New-MggHttpError $Connector 0 'Terminal' $Method $url 'refused: -SendMail is only for POST /users/{mailbox}/sendMail on the mail connector')
    }
    if ($Connector -ceq 'mail' -and -not $SendMail) {
        throw (New-MggHttpError $Connector 0 'Terminal' $Method $url 'refused: the mail connector only sends (-SendMail); it reads nothing')
    }

    $retries  = [int](Get-MggSetting $Connector 'retries'); if ($SendMail) { $retries = 0 }      # a send is never retried blindly: a retry after an unclear answer could deliver the mail twice
    $backoff  = @(Get-MggSetting $Connector 'backoffSeconds')
    $defCool  = [int](Get-MggSetting $Connector 'defaultCooldownSeconds'); if ($defCool -le 0) { $defCool = 60 }
    $maxWait  = [int](Get-MggSetting $Connector 'maxThrottleWaitSeconds')
    $maxRep   = [int](Get-MggSetting $Connector 'maxThrottleRetries'); if ($maxRep -lt 0) { $maxRep = 0 }
    $minGapMs = [int](Get-MggSetting $Connector 'minIntervalMs')
    $timeout  = [int](Get-MggV $script:Cfg 'httpTimeoutSeconds'); if ($timeout -le 0) { $timeout = 100 }
    $ua       = [string](Get-MggV $script:Cfg 'userAgent')
    $bucket   = Get-MggBucket $Connector $script:Policy
    $apiHost  = ([uri]$url).Host.ToLowerInvariant()                # the host name of the API is all that is recorded of the address
    $adaptive = ([string](Get-MggSetting $Connector 'pacing') -eq 'adaptive')
    $pace = $null; $paceLimits = $null
    if ($adaptive) {
        $pace = Get-MggPaceFor $Connector $minGapMs
        $paceLimits = @{ FloorMs = [int](Get-MggSetting $Connector 'paceFloorMs'); CeilingMs = [int](Get-MggSetting $Connector 'paceCeilingMs'); StepMs = [int](Get-MggSetting $Connector 'paceStepMs') }
    }

    # A bucket that is cooling: wait out a short rest, refuse a long one without calling. Only the call's own bucket counts.
    $left = Get-MggCooldown -Connector $Connector
    if ($left -gt 0) {
        if ($left -gt $maxWait) { throw (New-MggHttpError $Connector 429 'Throttled' $Method $url "connector $Connector is cooling ($left s left)" $left) }
        Wait-Mgg $Connector $apiHost 'cooldown' $left
        $script:CoolUntil.Remove($bucket)
    }

    $send = @{}
    if ($def.Accept) { $send['Accept'] = $def.Accept }
    if ($Headers) { foreach ($k in @($Headers.Keys)) { if ("$k" -ine 'Authorization') { $send["$k"] = $Headers[$k] } } }
    $payload = $null; $contentType = $null
    if ($null -ne $Body) {
        $payload = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 20 -Compress }
        $contentType = Get-MggHeader $send 'Content-Type'
        if ($contentType) { foreach ($k in @($send.Keys)) { if ("$k" -ieq 'Content-Type') { $send.Remove($k) } } }
        else { $contentType = $def.ContentType }
    }

    $did401 = $false; $force = $false; $used = 0; $throttleRepeats = 0
    while ($true) {
        $tok = Get-MggToken -Connector $Connector -SiteUrl $url -ForceRefresh:$force
        $force = $false
        $h = @{}; foreach ($k in $send.Keys) { $h[$k] = $send[$k] }
        $h['Authorization'] = "Bearer $tok"
        $call = @{ Uri = $url; Method = $Method; Headers = $h; TimeoutSec = $timeout; SkipHttpErrorCheck = $true }
        if ($ua) { $call['UserAgent'] = $ua }
        if ($null -ne $payload) { $call['Body'] = $payload; if ($contentType) { $call['ContentType'] = $contentType } }
        $gapMs = if ($adaptive) { [int]$pace.IntervalMs } else { $minGapMs }
        if ($gapMs -gt 0) {                         # proactive pacing: a minimum gap between the starts of two calls of this bucket
            $prev = $script:LastStartAt[$bucket]
            if ($prev) {
                $gap = $gapMs - [int][math]::Floor(([datetime]::UtcNow - $prev).TotalMilliseconds)
                if ($gap -gt 0) { Wait-Mgg $Connector $apiHost 'pacing' 0 $gap }
            }
            $script:LastStartAt[$bucket] = [datetime]::UtcNow
        }
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $status = 0; $content = $null; $rh = $null; $terr = $null
        try {
            $resp = Invoke-WebRequest @call
            $status = [int]$resp.StatusCode; $content = $resp.Content; $rh = $resp.Headers
            if ($content -is [byte[]]) { $content = [Text.Encoding]::UTF8.GetString($content) }
        } catch { $terr = $_.Exception.Message }
        $sw.Stop(); $script:Calls++; $script:HttpMs += [int]$sw.ElapsedMilliseconds
        $tok = $null; $h = $null; $call = $null

        # What the service said: a refusal (429, or 503 with Retry-After) and how long it asks us to wait; counted, and fed to the pacing.
        $refused = ($status -eq 429 -or ($status -eq 503 -and $null -ne (Get-MggHeader $rh 'Retry-After')))
        $secs = 0
        if ($refused) { $secs = Get-MggRetryAfter $rh $defCool }
        $warn = $false
        if ($script:RecOn) {
            $bytes = if ($content -is [string]) { $content.Length } else { 0 }
            $warn = Add-MggRecCall (Get-MggRecEntry $Connector $apiHost) $status ([long]$sw.ElapsedMilliseconds) $bytes $rh $refused $secs
        }
        if ($adaptive -and ($refused -or $warn -or ($status -ge 200 -and $status -lt 500))) {
            $step = Step-MggPacing -State $pace -Observation @{ Kind = $(if ($refused) { 'refused' } elseif ($warn) { 'warn' } else { 'ok' }); RetryAfterSec = $secs } -Limits $paceLimits
            $pace.OkRun = $step.OkRun
            if ($step.Changed) {
                $old = $pace.IntervalMs; $pace.IntervalMs = $step.IntervalMs; $pace.LearnedUtc = [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv); $pace.Dirty = $true
                if ($script:PaceLog) { try { & $script:PaceLog ([ordered]@{ connector = $Connector; fromMs = $old; toMs = $step.IntervalMs; reason = $step.Reason }) } catch { } }
            }
        }
        if ($script:RecOn) { Test-MggRecFlush }

        if (($status -ge 200 -and $status -lt 300) -or ($status -ne 0 -and $AllowStatus -contains $status)) {
            $parsed = $null
            if ($content) {
                $parseFailed = $false
                try { $parsed = ConvertFrom-MggJson $content } catch { $parsed = $null; $parseFailed = $true }
                # A 2xx answer that should be JSON and is not (an HTML page from a proxy or a sign-in portal, a plain text) is an ERROR, not an empty page: a sweep that read it as "no more data"
                # would be stored as Complete with fewer pages. An empty body (204, or an endpoint that returns none) is fine; -NotJson says the endpoint returns text (CSV reports).
                if ($parseFailed -and -not $NotJson -and $status -ge 200 -and $status -lt 300 -and ([string]$content).Trim()) {
                    $ct = [string](Get-MggHeader $rh 'Content-Type')
                    $snip = Hide-MggSecretText ((([string]$content) -replace '\s+', ' ').Trim())
                    if ($snip.Length -gt 200) { $snip = $snip.Substring(0, 200) }
                    throw (New-MggHttpError $Connector $status 'Terminal' $Method $url "a $status answer that should be JSON is not: content type '$ct', first characters: $snip")
                }
            }
            # An answer that is not a JSON object where an object is expected (a bare array, a single value) is refused here, for every caller that reads .Body['x']: it would read as "nothing there".
            # -AllowArray says the endpoint answers a list at the top level (only powerbi-scan reads one: the list of workspaces that changed).
            if ($null -ne $parsed -and $parsed -isnot [System.Collections.IDictionary] -and -not $NotJson -and -not $AllowArray -and $status -ge 200 -and $status -lt 300) {
                throw (New-MggHttpError $Connector $status 'Terminal' $Method $url 'the answer is JSON but not an object (a bare array or a single value): a list of this kind has to be read as an object with a value list in it')
            }
            $okCode = ''
            if ($status -lt 200 -or $status -ge 300) { $okCode = Get-MggErrorCode $content }       # an allowed 404 and the like: the answer's own code goes with the status
            return @{ Status = $status; Body = $parsed; Raw = $content; Headers = $rh; Url = $url; Code = $okCode }
        }
        if ($status -eq 401 -and -not $did401) { $did401 = $true; $force = $true; continue }

        $snippet = ''
        if ($content) { $snippet = ([string]$content) -replace '\s+', ' '; if ($snippet.Length -gt 200) { $snippet = $snippet.Substring(0, 200) } }
        $errCode = Get-MggErrorCode $content

        if ($refused) {
            Set-MggCooldown $bucket $secs
            if ($secs -le $maxWait -and $throttleRepeats -lt $maxRep) {
                $throttleRepeats++
                Wait-Mgg $Connector $apiHost 'cooldown' $secs                  # the Retry-After is always obeyed in full, whatever the pacing says
                $script:CoolUntil.Remove($bucket)
                continue
            }
            throw (New-MggHttpError $Connector $status 'Throttled' $Method $url "throttled, retry after $secs s" $secs $errCode)
        }

        $retryable = $false; $disp = 'Terminal'
        if ($status -eq 401 -or $status -eq 403) { $disp = 'Denied'; $retryable = $true; $msg = "access denied $snippet" }
        elseif ($status -eq 0) { $disp = 'Transient'; $retryable = $true; $msg = "transport error: $terr" }
        elseif ($status -in 408, 500, 502, 503, 504) { $disp = 'Transient'; $retryable = $true; $msg = "server error $snippet" }
        elseif ($status -eq 404 -or $status -eq 410) { $msg = "not found $snippet" }
        elseif ($status -eq 423) { $msg = "locked $snippet" }
        else { $msg = "HTTP $status $snippet" }

        # Access denied is repeated once only (a new permission can take a moment to arrive): a missing permission does
        # not get better with the full backoff ladder, and on a visit feed that ladder would be paid for every item.
        if ($retryable -and $used -lt $(if ($disp -eq 'Denied') { [math]::Min($retries, 1) } else { $retries })) {
            $wait = if ($backoff.Count -gt 0) { [int]$backoff[[math]::Min($used, $backoff.Count - 1)] } else { 1 }
            $used++
            Wait-Mgg $Connector $apiHost 'backoff' $wait
            continue
        }
        throw (New-MggHttpError $Connector $status $disp $Method $url $msg.Trim() 0 $errCode)
    }
}

function Wait-MggSeconds {
    # For a collector that must wait between two calls (a scan that is polled until it is done, the pause between two calls of a limited API). The only sleep a collector may use:
    # the collector security test allows Get-* and *-Mgg* commands, and tests shadow Start-Sleep. At most one hour at a time.
    param([Parameter(Mandatory)][double]$Seconds)
    $s = [math]::Min(3600.0, [math]::Max(0.0, $Seconds))
    if ($s -gt 0) { Start-Sleep -Seconds $s }
}

function Set-MggHttpDeadline {
    # The end of the run (-MaxRuntimeMinutes of the runner); $null = none. Invoke-MggPaged looks at it between pages: a feed with thousands of pages does not run
    # on for hours past the end the operator set. The page that is being read is finished; the next one is not asked for.
    param([AllowNull()]$Utc)
    $script:Deadline = $(if ($null -eq $Utc) { $null } else { [datetime]$Utc })
}

function Test-MggHttpDeadline { $null -ne $script:Deadline -and [datetime]::UtcNow -ge $script:Deadline }

function Invoke-MggPaged {
    # THE paging helper: every list that is read page by page goes through here (Get-MggAll is this with the output shaped as before). Follows the connector's next link.
    # Without -OnPage: every .value, written to the pipeline (wrap the call in @( ) to get an array). With it: the block per page, returns the count.
    #   -AllowStatus  statuses of the FIRST page that are an answer, not an error (404 for an object that was deleted meanwhile). The first page then ends the call with nothing read;
    #                 $Result.status and $Result.code say what came. A later page that answers anything but 2xx is an error.
    #   -Headers      sent with every page
    #   -MaxValues    stop after the page that brings the count to this number ($Result.capped = $true when the service had more)
    #   -Result       filled when the call ends: deltaLink ($null when none), pages, status (of the first page), code (the service's error code of an allowed first page),
    #                 capped, hasValue (the first page had a "value" list)
    #   -OffsetPaging N  for an API that pages by $top / $skip and has no next link (the Power BI admin API): the address gets $top=N&$skip=<read so far>, the next page is asked for
    #                 until a page comes back EMPTY (a page shorter than N is no sign of the end: a server-side page cap makes short pages). A page that repeats the one before it (the server
    #                 ignores $skip) is an error. Every other guard applies as well.
    #   -Fetch        tests: scriptblock ($url, $headers, $allowStatus) that makes the call instead of Invoke-MggApi
    # Guards, each an error that ends the call (a partial list is never returned as a complete one):
    #   - a next link that repeats                                          ("paging loop")
    #   - maxEmptyPages (setting of the connector, default 25) pages in a row that carry no value but still a next link: the service keeps answering without data, which is what a $filter
    #     on a property that is not in the $select list does on some endpoints
    #   - the run deadline (Set-MggHttpDeadline), looked at between pages
    #   - a page that is not an object (a bare array)
    # VERIFY ON TENANT: that Graph puts @odata.deltaLink on the last page of a delta query (and never together with @odata.nextLink).
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage, [System.Collections.IDictionary]$Result,
          [int[]]$AllowStatus, [System.Collections.IDictionary]$Headers, [int]$MaxValues, [scriptblock]$Fetch, [int]$OffsetPaging)
    $def = Get-MggConnectorDef $Connector
    $maxEmpty = [int](Get-MggSetting $Connector 'maxEmptyPages'); if ($maxEmpty -lt 1) { $maxEmpty = 25 }
    $all = [System.Collections.Generic.List[object]]::new()
    $count = 0
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    $next = $Uri
    $skip = 0; $lastFirst = $null
    if ($OffsetPaging -gt 0) { $sep = $(if ($Uri.Contains('?')) { '&' } else { '?' }); $base = $Uri + $sep + '$top=' + $OffsetPaging + '&$skip='; $next = $base + '0' }
    $deltaLink = $null; $pages = 0; $emptyRun = 0
    $firstStatus = 0; $firstCode = ''; $capped = $false; $hasValue = $false
    while ($next) {
        if ($pages -gt 0 -and (Test-MggHttpDeadline)) {
            throw [MggStop]::new("the run's time is used up: the list was read for $pages page(s) and $count value(s) and stopped between pages, it is not complete", 'Retry', 0)
        }
        $allow = $(if ($pages -eq 0) { $AllowStatus } else { $null })
        $r = if ($Fetch) { & $Fetch $next $Headers $allow } else {
            $a = @{ Connector = $Connector; Uri = $next; SiteUrl = $SiteUrl }
            if ($Headers) { $a['Headers'] = $Headers }
            if ($allow) { $a['AllowStatus'] = $allow }
            Invoke-MggApi @a
        }
        $null = $seen.Add([string]$r.Url)
        $pages++
        if ($pages -eq 1) {
            $firstStatus = [int]$r.Status
            if ($firstStatus -lt 200 -or $firstStatus -ge 300) {          # an allowed status: the answer is "there is nothing", read as such by the caller
                $firstCode = [string]$r.Code
                $next = $null
                break
            }
        }
        $next = $null
        # a JSON answer that is a bare array or a single value is not a page of a list: stopping quietly would store a partial sweep as complete
        if (([string]$r.Raw).TrimStart().StartsWith('[') -or ($null -ne $r.Body -and $r.Body -isnot [System.Collections.IDictionary])) { throw (New-MggHttpError $Connector $r.Status 'Terminal' 'GET' ([string]$r.Url) "page $pages is JSON but not an object with a list in it (a bare array or a single value)") }
        if ($r.Body -is [System.Collections.IDictionary]) {
            if ($r.Body['@odata.deltaLink']) { $deltaLink = [string]$r.Body['@odata.deltaLink'] }
            if ($pages -eq 1) { $hasValue = $r.Body.Contains('value') }
            $page = [System.Collections.Generic.List[object]]::new()
            foreach ($v in @($r.Body['value'])) { if ($null -ne $v) { $page.Add($v) } }
            $count += $page.Count
            $values = $page.ToArray()
            if ($OnPage) { $null = & $OnPage $values } else { $all.AddRange($values) }
            $next = [string]$r.Body[$def.NextLink]
            if ($OffsetPaging -gt 0) {
                $next = $null
                if ($page.Count -gt 0) {
                    $first = ($values[0] | ConvertTo-Json -Depth 4 -Compress)
                    if ($null -ne $lastFirst -and $first -ceq $lastFirst) { throw "paging loop: the page at `$skip=$skip is the same as the page before it (the service ignores `$skip) ($(Remove-MggUrlQuery ([string]$r.Url)))" }
                    $lastFirst = $first
                    $skip += $page.Count                          # by what came, not by what was asked for: a service that cuts a page short must not make rows fall between the pages
                    if ($skip -ge 5000000) { throw "more than $skip values returned; paging stopped ($(Remove-MggUrlQuery ([string]$r.Url)))" }
                    $next = $base + $skip
                }
            }
            if ($next -and $seen.Contains($next)) { throw "paging loop: the next link repeats ($(Remove-MggUrlQuery $next))" }
            if ($next -and $page.Count -eq 0) {
                $emptyRun++
                if ($emptyRun -ge $maxEmpty) {
                    throw (New-MggHttpError $Connector 200 'Terminal' 'GET' ([string]$r.Url) "$emptyRun pages in a row came back empty but still carry a next link: $(Remove-MggUrlQuery ([string]$r.Url)) (query string left out of this text). The service keeps answering without data; a `$filter may need the property it filters on in the `$select list. The list is not complete and is not used.")
                }
            }
            else { $emptyRun = 0 }
            if ($next -and $MaxValues -gt 0 -and $count -ge $MaxValues) { $capped = $true; $next = $null }
        }
    }
    if ($Result) { $Result['deltaLink'] = $deltaLink; $Result['pages'] = $pages; $Result['status'] = $firstStatus; $Result['code'] = $firstCode; $Result['capped'] = $capped; $Result['hasValue'] = $hasValue }
    if ($OnPage) { return $count }
    $all.ToArray()
}

function Get-MggAll {
    # Follows the connector's next link: Invoke-MggPaged (see there for the parameters and the guards). Without -OnPage: every .value, written to the pipeline
    # (wrap the call in @( ) to get an array). With it: the block per page, returns the count.
    # -Result <hashtable>: filled when the last page has been read. deltaLink = the final @odata.deltaLink of a delta query ($null when
    # the answer had none), pages = number of pages. The return value does not change, so a caller that does not pass -Result is not affected.
    param([Parameter(Mandatory)][string]$Connector, [Parameter(Mandatory)][string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage, [System.Collections.IDictionary]$Result,
          [int[]]$AllowStatus, [System.Collections.IDictionary]$Headers, [int]$MaxValues, [scriptblock]$Fetch, [int]$OffsetPaging)
    Invoke-MggPaged @PSBoundParameters
}

Export-ModuleMember -Function Initialize-MggHttp, Invoke-MggApi, Invoke-MggPaged, Set-MggHttpDeadline, Test-MggHttpDeadline, Get-MggErrorCode, Get-MggAll, Wait-MggSeconds, Get-MggCooldown, Get-MggHttpStats, Reset-MggHttpState,
    Stop-MggItem, Get-MggOutcome, ConvertFrom-MggSpoName, Get-MggToken, Set-MggHttpPolicy, Get-MggHttpPolicy, Get-MggHttpSetting,
    Get-MggHttpRecord, Invoke-MggHttpFlush, Register-MggHttpHook, Set-MggHttpContext, Set-MggHttpRecording,
    Step-MggPacing, Get-MggPaceStart, Set-MggPaceState, Get-MggPaceState, ConvertTo-MggScopeText, Hide-MggSecretText, Test-MggSendMailCall
