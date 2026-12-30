# Send-MggNotification.ps1 - turns the rows of report views into e-mails by a definition file (docs\notifications.md).
#
#   pwsh -NoProfile -File src\Send-MggNotification.ps1 -List
#   pwsh -NoProfile -File src\Send-MggNotification.ps1 -Name group-ownership -WhatIf
#   pwsh -NoProfile -File src\Send-MggNotification.ps1 -Name group-ownership -Tier owner -TestRecipient me@contoso.com
#
# By default every mail is written as files (.html, .eml, .json envelope) under <config dir>\outbox (paths.outbox); nothing leaves the computer.
# -Deliver hands the mails to the OPTIONAL sender (config notify.delivery: sender graph, mode test or live; its own app registration in connectors.mail.auth). Off by default; never on a demo store;
# live sending is this command only (docs\notifications.md, "Delivery"). -Mode new|open: only what is new, or everything still open (the reminder rhythm applies). -Force: send again inside resendAfterDays when the content changed.`n# -WhatIf renders everything and reports the counts per tier (with -Deliver also recipient, subject and size per mail); it writes and sends nothing.
# -Scope narrows the scope tier (and the owner tier, through its ccScopeColumn) to one scope value.
#
# Config (the runner's file, default ..\config\mgg.json): database, paths.driver, paths.logs, paths.notify (definitions, default <repo>\notify), paths.outbox,
#   notify.maxMailsPerRun (200): a DELIVERY (-Deliver, also with -WhatIf) that would send more mails than this sends nothing and fails; building to the outbox, or -WhatIf without -Deliver, sends nothing, so it reports the count and goes on
# The store is opened read-only.
# Exit: 0 done (also: nothing to send, a definition that is switched off, a scope with no recipients that was skipped); 1 at least one mail failed;
#       2 configuration, driver, an unknown or invalid definition, a delivery over notify.maxMailsPerRun, or a wrong argument.
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [string]$Name,
    [string[]]$Tier,
    [string]$Scope,
    [string[]]$TestRecipient,
    [switch]$List,
    [switch]$WhatIf,
    [ValidateSet('new', 'open')][string]$Mode = 'open',      # new = only what has not been told before; open = everything still open (the reminder rhythm of the definition applies)
    [switch]$Deliver,                                         # hand the mails to the configured sender (notify.delivery) instead of writing the outbox
    [switch]$Force                                            # with -Deliver: send again inside resendAfterDays when the content changed
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$repo = Split-Path -Parent $PSScriptRoot
$inv  = [Globalization.CultureInfo]::InvariantCulture
$script:LogDir = $null

function Write-MggLog([string]$Level, [string]$What, [System.Collections.IDictionary]$Data) {
    # The runner's log format: <utc> <LEVEL> <event> <key=value ...>, to stdout and logs\mgg-<yyyyMMdd>.log. Counts and names only; addresses are masked by the engine.
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add([datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv)); $parts.Add($Level); $parts.Add($What)
    if ($Data) {
        foreach ($e in $Data.GetEnumerator()) {
            if ($null -eq $e.Value) { continue }
            $v = ([string]::Format($inv, '{0}', $e.Value)) -replace '\s+', ' '
            if ($v.Length -gt 600) { $v = $v.Substring(0, 600) + '...' }
            if ($v -eq '' -or $v -match '[\s"=]') { $v = '"' + $v.Replace('"', "'") + '"' }
            $parts.Add("$($e.Key)=$v")
        }
    }
    $line = $parts -join ' '
    Write-Host $line
    if ($script:LogDir) {
        try { [IO.File]::AppendAllText((Join-Path $script:LogDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log')), $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false)) } catch { }
    }
}
function Resolve-MggPath([string]$Value, [string]$Base, [string]$Default) {
    if (-not $Value) { return $Default }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    [IO.Path]::GetFullPath((Join-Path $Base $Value))
}
function New-MggExit([int]$Code, [string]$Message) { $e = [Exception]::new($Message); $e.Data['MggExit'] = $Code; $e }

$exitCode = 0
$store = $null; $wstore = $null
try {
    if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { throw (New-MggExit 2 "config file not found: $ConfigPath") }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $configDir = Split-Path -Parent $ConfigPath
    try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 } catch { throw (New-MggExit 2 "config file is not valid JSON: $($_.Exception.Message)") }
    if ($config -isnot [System.Collections.IDictionary]) { throw (New-MggExit 2 'config file must hold a JSON object') }
    $paths = if ($config['paths'] -is [System.Collections.IDictionary]) { $config['paths'] } else { @{} }
    $notifyDir = Resolve-MggPath ([string]$paths['notify']) $configDir (Join-Path $repo 'notify')
    $outboxDir = Resolve-MggPath ([string]$paths['outbox']) $configDir (Join-Path $configDir 'outbox')
    $script:LogDir = Resolve-MggPath ([string]$paths['logs']) $configDir (Join-Path $repo 'logs')
    try { $null = New-Item -ItemType Directory -Force -Path $script:LogDir } catch { $script:LogDir = $null }

    foreach ($m in 'Mgg.Store', 'Mgg.Http', 'Mgg.Notify', 'Mgg.Deliver') {
        try { Import-Module (Join-Path $PSScriptRoot "lib\$m.psm1") -DisableNameChecking -Global } catch { throw (New-MggExit 2 "module $m could not be loaded: $($_.Exception.Message)") }
    }
    try { $cfg = Resolve-MggNotifySettings $config['notify']; $delivery = Resolve-MggDeliverySettings $(if ($config['notify'] -is [System.Collections.IDictionary]) { $config['notify']['delivery'] }) } catch { throw (New-MggExit 2 $_.Exception.Message) }

    if ($List -or -not $Name) {
        foreach ($d in @(Get-MggNotification -NotifyDir $notifyDir)) {
            Write-MggLog $(if ($d.Valid) { 'INFO' } else { 'WARN' }) 'notification' ([ordered]@{ name = $d.Name; enabled = $d.Enabled; tiers = ($d.Tiers -join ','); valid = $d.Valid; faults = $d.Faults.Count })
            foreach ($f in $d.Faults) { Write-Host "  $f" }
        }
        if (-not $List -and -not $Name) { throw (New-MggExit 2 'give -Name <definition> (or -List)') }
        return
    }

    try { $sc = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $sc; $openArgs = Get-MggStoreOpenArgs $sc } catch { throw (New-MggExit 2 $_.Exception.Message) }
    try { $store = Open-MggStore @openArgs -ReadOnly } catch { throw (New-MggExit 2 $_.Exception.Message) }

    $logger = { param($level, $what, $data) Write-MggLog $level $what $data }
    # The only writes of this command: the notice ledger and the sent-log (tables of the engine), and only when mails are really built or sent. -WhatIf opens nothing for writing.
    if (-not $WhatIf) { try { $wstore = Open-MggStore @openArgs } catch { throw (New-MggExit 2 "the store cannot be opened for the notice ledger: $($_.Exception.Message)") } }
    $settings = if ($config['notify'] -is [System.Collections.IDictionary]) { @{} + $config['notify'] } else { @{} }
    $args2 = @{ Store = $store; Name = $Name; NotifyDir = $notifyDir; Settings = $settings; OutboxDir = $outboxDir; Log = $logger; WhatIf = $WhatIf; Mode = $Mode }
    if ($wstore) { $args2['LedgerStore'] = $wstore }
    if ($Deliver) {
        try {
            $marker = Get-MggDemoMarker -Store $store
            $demoSource = Get-MggDemoSource -ConfigDemo ($config['demo'] -eq $true) -Marker $marker
            if ($demoSource) { throw "this is a demo store (demo mode from: $demoSource, invented data): nothing is delivered from it. Build to the outbox instead (without -Deliver)." }
            if ($delivery.sender -eq 'outbox' -or $delivery.mode -eq 'outbox') { throw 'delivery is off: notify.delivery.sender is outbox, or its mode is outbox. Set sender graph and mode test (then live) in the config; see docs\notifications.md, Delivery.' }
            Initialize-MggHttp -Config $config -ConfigDir $configDir
            $settings['maxMailsPerRun'] = [math]::Min([int]$cfg.maxMailsPerRun, [int]$delivery.maxPerRun)       # above notify.delivery.maxPerRun the run stops before sending anything
            $d = New-MggDeliverySender -Settings $delivery -DemoSource '' -SentStore $wstore -Log $logger -Force:$Force
            $args2['Sender'] = $d.Send; $args2['SenderName'] = $delivery.sender
            if ($delivery.mode -eq 'test') { $args2['TestRecipient'] = @([string]$delivery.testRecipient) }
            if ($delivery.mode -eq 'live' -and -not $WhatIf) { Write-MggLog WARN deliver ([ordered]@{ reminder = (Get-MggDeliveryReminder $delivery.from) }) }
        } catch { throw (New-MggExit 2 $_.Exception.Message) }
    }
    if ($Tier) { $args2['Tier'] = $Tier }
    if ($Scope) { $args2['Scope'] = $Scope }
    if ($TestRecipient) { $args2['TestRecipient'] = $TestRecipient }
    try { $r = Invoke-MggNotification @args2 }
    catch { throw (New-MggExit 2 $_.Exception.Message) }
    if (@($r.Tiers | Where-Object { $_.Failed -gt 0 }).Count) { $exitCode = 1 }
}
catch {
    $code = $_.Exception.Data['MggExit']
    $exitCode = if ($code) { [int]$code } else { 1 }
    Write-MggLog ERROR notify ([ordered]@{ name = $Name; exit = $exitCode; error = (Hide-MggAddress $_.Exception.Message) })
}
finally {
    if ($wstore) { Close-MggStore -Store $wstore }
    if ($store) { Close-MggStore -Store $store }
}
exit $exitCode
