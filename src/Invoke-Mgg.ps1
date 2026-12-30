# Invoke-Mgg.ps1 - the runner (DESIGN.md section 8). One host, one process, one SQLite file.
#
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1                       one pass over every feed that is due
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Loop -PollSeconds 60 pass after pass until stopped (or -MaxRuntimeMinutes)
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1 -Feed spo-sites       these feeds now, due or not (names may be separated by commas, in this order)
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1 -BudgetMinutes 120    a visit feed works at most 120 minutes per pass (0 = no limit)
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1 -List                 feeds and freshness, nothing runs (first line: the product line, from src\lib\Mgg.Version.psd1)
#   pwsh -NoProfile -File src\Invoke-Mgg.ps1 -ReleaseFindings groups,apps   apply the findings update that the mass-change guard holds for these packs (docs\reports.md, The findings loop); nothing is collected
#
# Exit: 0 clean; 1 a feed failed; 2 configuration or driver; 3 already running; 4 this host is not in hosts.allowed; 5 -Feed asked on a host that is excluded; 6 demo mode ("demo": true in the config, or the demo marker in the store): only -List runs; 7 PowerShell older than the minimum; 8 the demo state of the store could not be determined (unreadable store, driver or marker): nothing is collected.
#
# Config (config\mgg.json, template config\mgg.example.json). Relative paths are relative to the config file.
#   database                     the SQLite file; <database>.lock is the single-instance lock (SQLite provider only)
#   store                        optional: provider (default sqlite), providerPath (the module of another store provider), settings (opaque, handed to the provider);
#                                absent = SQLite. DESIGN.md section 4a.
#   runner.maxItemsPerPass       visit items per feed per pass (500)      runner.pollSeconds  wait between passes of -Loop (60)
#   runner.keepDays              days of superseded loads kept (30)
#   runner.visitStaleDays        a visit item whose last good read is older than this many days is counted as stale in the freshness views (default 14; the rows of the item are kept)
#   collectors.<name>.shrinkMinPercent / shrinkMinRows / acceptShrink   the shrink guard of a sweep feed: fewer than shrinkMinPercent (0 = off) percent of the rows of the previous Complete load,
#                                when that had at least shrinkMinRows, makes the load HELD. The limit of a feed: this config key (or the console's setting), else the collector's own header
#                                (shrinkMinPercent / shrinkMinRows: 90 / 30 and the like for users, licences, licensing groups, mailboxes), else the engine's 50 percent / 20 rows
#                                HELD means (Load.Status Held, not used by the current view); acceptShrink = true (the console's setting of the feed) accepts one
#   runner.httpKeepDays          days of the HTTP record (table HttpMinute, docs\throttling.md) kept (default: runner.keepDays)
#   runner.keptResults           true (default) = after the feeds of a pass, the kept tables of the installed report packs that are stale are rebuilt
#                                (docs\reports.md, "Kept results"); false = never, -RefreshKept of Install-MggReport.ps1 does it by hand
#   runner.keptMinMinutes        a kept table built less than this many minutes ago waits (default 0)
#   visitBudgetMinutes           minutes one visit feed may work per pass (absent or 0 = no limit); collectors.<name>.budgetMinutes
#                                (or the console's setting of that name) wins over it, -BudgetMinutes wins over both
#   paths.collectors | setups | deploymentSetups | driver | logs          optional; default <repo>\collectors, <repo>\setups,
#                                <config dir>\setups, <repo>\lib\sqlite, <repo>\logs
#   pivots[]                     view, sourceTable, keyColumns, nameColumn, valueColumn, setupSource
#   paths.setupTables            folder of customer files loaded as tables: <Name>.csv becomes Setup_<Name> (default <config dir>\setup-tables; docs\setup-tables.md)
#   paths.dimensionRules         the dimension rules file (default <config dir>\dimension-rules.json); a missing file = feature off (docs\dimension-rules.md)
#   publish                      optional: hand the rows of every complete load to a publisher module (provider, feeds, maxAttempts, settings; docs\publishing.md).
#                                Absent = nothing changes.
#   collectors.<name>            handed to that collector as $Context.settings; its key `indexes` (a string or a list of strings, 'Table(col), Table(col, col)')
#                                adds join-key indexes to those the collector's header declares (docs\writing-a-collector.md, "Join keys")
#   demo                         true = a demo store of invented data (written by tools\New-MggDemoStore.ps1 -WriteConfig): no feed runs (exit 6); -List works. A demo store also carries a marker in its Meta table, which turns demo mode on without this key (and over "demo": false)
#   hosts.allowed                optional list of machine names (compared without regard to case). Not empty = a runner on another machine refuses to start (exit 4).
#                                Empty or absent = any machine may run. Whether a machine collects is the Host table's Enabled (console, Hosts): an excluded
#                                host logs one line and collects nothing (in -Loop it looks again each poll; -Feed on it exits 5).
#   everything else              read by Initialize-MggHttp (auth, tenantName, userAgent, httpTimeoutSeconds, connectors, policies);
#                                connectors.<name>.profile (gentle | balanced | aggressive | a policy) and .pacing (fixed | adaptive): docs\throttling.md
[CmdletBinding()]
param(
    [string]$ConfigPath,
    [switch]$Once,
    [switch]$Loop,
    [int]$PollSeconds,
    [string[]]$Feed,
    [switch]$List,
    [string[]]$ReleaseFindings,
    [int]$MaxItems,
    [int]$MaxRuntimeMinutes,
    [int]$BudgetMinutes
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot 'lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

# pwsh -File passes -Feed a,b,c as ONE string "a,b,c": split on commas, trim, drop empty names, keep the order
$Feed = @(@($Feed) | ForEach-Object { "$_" -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)

$repo = Split-Path -Parent $PSScriptRoot
$lib  = Join-Path $PSScriptRoot 'lib'
$inv  = [Globalization.CultureInfo]::InvariantCulture
$script:LogDir = $null
$script:LoadsCompleted = 0                               # feeds that completed a load in this run: only then may the retention purge delete old loads
$script:LoadId = $null                                   # the load a feed is working on, for the error path

function Get-MggUtcText([datetime]$Utc = [datetime]::UtcNow) { $Utc.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }

function Write-MggLog([string]$Level, [string]$What, [System.Collections.IDictionary]$Data) {
    # <utc> <LEVEL> <event> <key=value ...>. Only names, counts and error texts are logged: never a token or a secret.
    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add((Get-MggUtcText)); $parts.Add($Level); $parts.Add($What)
    if ($Data) {
        foreach ($e in $Data.GetEnumerator()) {              # not .Keys: an entry named 'keys' would hide it
            $k = $e.Key
            if ($null -eq $e.Value) { continue }
            $v = ([string]::Format($inv, '{0}', $e.Value)) -replace '\s+', ' '
            if ($v.Length -gt 600) { $v = $v.Substring(0, 600) + '...' }
            if ($v -eq '' -or $v -match '[\s"=]') { $v = '"' + $v.Replace('"', "'") + '"' }
            $parts.Add("$k=$v")
        }
    }
    $line = $parts -join ' '
    Write-Host $line
    if ($script:LogDir) {
        try {
            $file = Join-Path $script:LogDir ('mgg-' + [datetime]::UtcNow.ToString('yyyyMMdd', $inv) + '.log')
            [IO.File]::AppendAllText($file, $line + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        } catch { }                                      # a log file that cannot be written does not stop collection
    }
}

function Stop-MggRun([int]$Code, [string]$Message) {
    $ex = [Exception]::new($Message); $ex.Data['MggExit'] = $Code
    throw $ex
}

function Resolve-MggPath([string]$Value, [string]$Base, [string]$Default) {
    if (-not $Value) { return $Default }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    [IO.Path]::GetFullPath((Join-Path $Base $Value))
}

function Get-MggClockUtc {
    # The time the budget of a visit feed is measured with. Tests may set $global:MggClockUtc (a script block returning a [datetime]) to move it.
    if ($global:MggClockUtc -is [scriptblock]) { return [datetime](& $global:MggClockUtc) }
    [datetime]::UtcNow
}

function Test-MggHostIncluded {
    # Records this machine in the store's host list (LastSeenUtc = now) and says whether it may collect: $false only when the Host table says Enabled = 0.
    # A provider without a host list (the optional Register-MggHost) or a store that cannot answer: included, as before hosts existed.
    # The first time it answers $false it logs one line.
    # A provider that has no host list says so ("does not offer"): included, as before hosts existed. Any OTHER error means the answer is unknown: not included (fails closed), one WARN line.
    try { $row = Register-MggHost -Store $store -Name ((Get-MggHostName)) }
    catch {
        if ($_.Exception.Message -match 'does not offer') { return $true }
        if (-not $script:HostCheckWarned) { Write-MggLog WARN host ([ordered]@{ name = (Get-MggHostName); action = 'unknown'; reason = "the host list cannot be read, so this host is not trusted to collect: $($_.Exception.Message)" }); $script:HostCheckWarned = $true }
        return $false
    }
    if ($row -and [int]$row.Enabled -eq 0) {
        if (-not $script:HostWasExcluded) { Write-MggLog INFO host ([ordered]@{ name = (Get-MggHostName); action = 'excluded'; reason = 'this host is excluded from data collection; nothing is collected here until it is included (console, Hosts)' }) }
        $script:HostWasExcluded = $true
        return $false
    }
    $true
}

function ConvertTo-MggBudget($Value, [string]$Where) {
    # $null = not given; else a whole number of minutes, 0 = no limit. Anything else is logged and counts as not given.
    if ($null -eq $Value -or "$Value" -eq '') { return $null }
    if ("$Value" -match '^\d{1,6}$') { return [int]"$Value" }
    Write-MggLog WARN feed ([ordered]@{ action = 'budget-ignored'; where = $Where; value = "$Value"; reason = 'not a whole number of minutes (0 = no limit)' })
    $null
}

function Get-MggBudget($Settings, [string]$FeedName) {
    # Minutes one visit feed may work in one pass; 0 = no limit. -BudgetMinutes, else the feed's setting (config collectors.<name>, with the
    # console's Setting:<feed> laid over it), else config visitBudgetMinutes. A 0 at a higher level means "no limit" there and is final.
    if ($null -ne $script:CliBudget) { return $script:CliBudget }
    $v = $null
    if ($Settings -is [System.Collections.IDictionary] -and $Settings.Contains('budgetMinutes')) { $v = ConvertTo-MggBudget $Settings['budgetMinutes'] "collectors.$FeedName.budgetMinutes" }
    if ($null -eq $v) { $v = ConvertTo-MggBudget $config['visitBudgetMinutes'] 'visitBudgetMinutes' }
    if ($null -eq $v) { return 0 }
    $v
}

function Get-MggFeedIndexes($Collector) {
    # The join-key indexes of a feed: the header's `indexes`, plus the config's collectors.<name>.indexes (a string or a list of strings in the
    # header's form, 'Table(col), Table(col, col)'), for a table whose collector file is the product's and cannot be edited. Both are asked for
    # the same way. A config entry that is not valid is logged and left out; the header's indexes stay.
    $list = @($Collector.Indexes)
    $own = $null
    if ($config['collectors'] -is [System.Collections.IDictionary] -and $config['collectors'][$Collector.Name] -is [System.Collections.IDictionary]) { $own = $config['collectors'][$Collector.Name]['indexes'] }
    if ($null -ne $own) {
        try {
            $extra = @(@($own) | ForEach-Object { ConvertFrom-MggIndexText ([string]$_) } | ForEach-Object { $_ })
            $null = ConvertTo-MggIndexText -Tables $Collector.Tables -Indexes ($list + $extra)           # checks tables, columns, counts
            $list = $list + $extra
        } catch { Write-MggLog WARN index ([ordered]@{ feed = $Collector.Name; action = 'config-ignored'; error = $_.Exception.Message }) }
    }
    , $list
}

function Invoke-MggIndexSync([string]$FeedName, [bool]$Analyze) {
    # Builds the join-key indexes the feed declares that are missing (and drops the engine's indexes that are no longer declared), and with
    # -Analyze refreshes the statistics of its indexed tables. A failure is logged and does not stop collection: the views work without the
    # indexes, only slowly. A build is one INFO line per index, with the seconds it took (on a large existing store the first pass builds them).
    try {
        foreach ($r in @(Sync-MggIndexes -Store $store -Feed $FeedName -Analyze:$Analyze)) {
            Write-MggLog INFO index ([ordered]@{ feed = $r.Feed; table = $r.Table; index = $r.Index; result = $r.Result; seconds = $r.Seconds })
        }
    } catch { Write-MggLog WARN index ([ordered]@{ feed = $FeedName; action = 'sync'; error = $_.Exception.Message }) }
}

function Get-MggInt($Value, [int]$Default) { if ($null -ne $Value -and "$Value" -match '^\d+$' -and [int]$Value -gt 0) { [int]$Value } else { $Default } }

function New-MggContext($Collector, $LoadId, $State) {
    $settings = $null
    if ($config['collectors'] -is [System.Collections.IDictionary]) { $settings = $config['collectors'][$Collector.Name] }
    if ($settings -isnot [System.Collections.IDictionary]) { $settings = @{} }
    # the console's settings object (Meta Setting:<feed>) laid over the config's, key by key
    try { $settings = Merge-MggSetting -Config $settings -Console (Get-MggFeedSetting -Store $store -Feed $Collector.Name) }
    catch { Write-MggLog WARN feed ([ordered]@{ name = $Collector.Name; action = 'settings-ignored'; error = $_.Exception.Message }) }
    $c = @{ tenant = $tenant; feed = $Collector.Name; loadId = $LoadId; settings = $settings }
    if ($null -ne $State) { $c['state'] = $State }                  # delta feeds only: saved when the load ends Complete
    $c
}

# Connectors of kind "module": the collector calls cmdlets of an installed module instead of the HTTP layer (Mgg.Http.psm1).
# One entry each: how to tell the module is there, how to connect and disconnect, how to check a collector at load.
$script:ModuleConnectors = @{
    exo = @{
        Reason     = 'exchange-module-missing'
        Available  = { Test-MggExoAvailable }
        Connect    = { Connect-MggExo -Config $config -ConfigDir $configDir }
        Disconnect = { Disconnect-MggExo }
        Assert     = { param($Collector) Assert-MggExoReadOnly -Collector $Collector }
    }
}

function Test-MggFeedReady($Collector) {
    # $false = go to the next feed (the module of a "module" connector is not installed). A connection error is thrown.
    $m = $script:ModuleConnectors[$Collector.Connector]
    if (-not $m) { return $true }
    if (-not (& $m.Available)) {
        Write-MggLog INFO waiting ([ordered]@{ feed = $Collector.Name; reason = $m.Reason })
        return $false
    }
    & $m.Connect                                             # lazily, once per process (the connect function is idempotent)
    if ($Collector.Connector -eq 'exo') { Write-MggExoInfo }
    $true
}

function Invoke-MggPublishAfterLoad($Collector) {
    # The load of this feed just ended Complete: hand it to the publisher (and anything of this feed that is still owed before it).
    # A publish failure is bookkeeping and one WARN line, never a failed load or a different exit code.
    if (-not $publisher) { return }
    if (-not (Test-MggPublishFeed -Publisher $publisher -Feed $Collector.Name)) { return }
    # -RetryAfterMinutes 5: a publish that failed seconds ago (at the start of this pass) is not tried again at once; it holds back the loads after it
    try { Invoke-MggPublishFeed -Store $store -Publisher $publisher -Collector $Collector -RetryAfterMinutes 5 }
    catch { Write-MggLog WARN publish ([ordered]@{ feed = $Collector.Name; result = 'Failed'; error = $_.Exception.Message }) }
}

function Save-MggHttpRecord {
    # The counted minutes of the HTTP module go to the store (the running minute too), and the intervals the adaptive pacing learned go to Meta
    # (Pace:<connector> = '<ms>;<utc>'). Bookkeeping: a failure is logged by the hook and never stops a feed.
    try { $null = Invoke-MggHttpFlush -All } catch { }
    try { foreach ($p in @(Get-MggPaceState)) { Set-MggMeta -Store $store -Key "Pace:$($p.Connector)" -Value "$($p.IntervalMs);$($p.LearnedUtc)" } } catch { }
}

function Get-MggMaxWait([string]$Connector) {
    # The effective value for the feed being run: the HTTP module resolves active policy -> connector -> default.
    [int](Get-MggHttpSetting -Connector $Connector -Name maxThrottleWaitSeconds)
}

function Test-MggDeadline {
    # $true = the pass must end: the runtime is used up, or an operator asked for a stop (Meta StopRequest). Asked between items
    # and between feeds, never in the middle of an item. $script:EndReason says which.
    if ($script:EndReason) { return $true }
    if ($null -ne $deadline -and [datetime]::UtcNow -ge $deadline) { $script:EndReason = 'max-runtime'; return $true }
    # A stop request that cannot be looked up is not "no stop request": the pass ends (fails closed) and says why.
    try { if ($null -ne (Get-MggMeta -Store $store -Key 'StopRequest')) { $script:EndReason = 'requested'; return $true } }
    catch { $script:EndReason = 'stop-request-unreadable'; Write-MggLog WARN stop ([ordered]@{ reason = "the stop request cannot be read, the run ends: $($_.Exception.Message)" }); return $true }
    $false
}

function Write-MggCaseClashLog([string]$FeedName, $Clashes) {
    # One WARN per feed: names that arrived twice in one object differing only in letter case (the first was kept, the rest were not written), with the key name and the count.
    $list = @($Clashes | Where-Object { $_ })
    if ($list.Count -eq 0) { return }
    $total = 0; foreach ($c in $list) { $total += [int]$c.count }
    Write-MggLog WARN feed ([ordered]@{ name = $FeedName; action = 'case-clash'; keys = (($list | Select-Object -First 5 | ForEach-Object { "$($_.name) x$($_.count)" }) -join ', '); count = $total
                                        reason = 'a field name arrived twice in one object, differing only in letter case; the first was kept and the others were not written' })
}

function Write-MggNoteLog([string]$FeedName, $Notes) {
    # The sentences a collector left with Write-MggNote, one line each (action=note).
    foreach ($n in @($Notes | Where-Object { $_ })) { Write-MggLog $(if ($n.level -ceq 'WARN') { 'WARN' } else { 'INFO' }) feed ([ordered]@{ name = $FeedName; action = 'note'; message = [string]$n.message }) }
}

function Write-MggExoLog([string]$FeedName) {
    # The list checks of the Exchange cmdlets made by this feed: ok, or "not proven (fewer than one page)" (never ok when the list was under one page).
    try { foreach ($k in @(Get-MggExoCheck -Clear)) { Write-MggLog INFO 'exo-check' ([ordered]@{ feed = $FeedName; list = $k.What; command = $k.Command; listed = $k.Listed; independent = $k.Independent; result = $k.Result }) } } catch { }
}

function Write-MggExoInfo {
    # Once per run, after the connect: which version of ExchangeOnlineManagement is loaded (also in the store, Meta ExoModuleVersion), and a WARN naming both versions when it is not one the collectors were checked against.
    if ($script:ExoInfoLogged) { return }
    $script:ExoInfoLogged = $true
    $i = Get-MggExoInfo
    if (-not $i) { return }
    Write-MggLog INFO exo ([ordered]@{ action = 'module'; version = $i.Version; pinned = $i.Pinned; testedVersions = ($i.Tested -join ',') })
    try { Set-MggMeta -Store $store -Key 'ExoModuleVersion' -Value ([string]$i.Version) } catch { }
    if ($i.Warning) { Write-MggLog WARN exo ([ordered]@{ action = 'module-version'; loaded = $i.Version; testedVersions = ($i.Tested -join ','); reason = $i.Warning }) }
}

function Clear-MggAcceptShrink([string]$FeedName) {
    # acceptShrink is for ONE load: once a load of the feed has ended Complete, the console's setting is removed (a config setting stays: it is a standing one, and a WARN says so).
    try {
        $s = Get-MggFeedSetting -Store $store -Feed $FeedName
        if ($s -is [System.Collections.IDictionary] -and $s.Contains('acceptShrink')) { $null = $s.Remove('acceptShrink'); Set-MggFeedSetting -Store $store -Feed $FeedName -Settings $s }
    } catch { Write-MggLog WARN feed ([ordered]@{ name = $FeedName; action = 'accept-shrink-not-cleared'; error = $_.Exception.Message }) }
    if ($config['collectors'] -is [System.Collections.IDictionary] -and $config['collectors'][$FeedName] -is [System.Collections.IDictionary] -and $config['collectors'][$FeedName]['acceptShrink'] -eq $true) {
        Write-MggLog WARN feed ([ordered]@{ name = $FeedName; action = 'accept-shrink-in-config'; reason = 'acceptShrink is set in the config file, so it stays on for every load of this feed until it is removed there: a shrunken load will be used without a stop' })
    }
}

# ---------------------------------------------------------------- one sweep feed (and one delta feed: scheduled the same way)
function Invoke-MggSweepFeed($Collector, $FeedRow, [bool]$Forced, [bool]$Quiet) {
    # $true = nothing went wrong (ran and Complete, or not due)
    $name = $Collector.Name
    $delta = ($Collector.Shape -eq 'delta')
    if (-not $Forced) {
        $fresh = @(Get-MggFreshness -Store $store -Kind Feed -Feed $name)
        $last = if ($fresh.Count -gt 0) { [string]$fresh[0].LastCompleteStartedUtc }
        if ($last) {
            $started = [datetime]::Parse($last, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
            if ($started.AddMinutes([int]$FeedRow.EffectiveCadenceMinutes) -gt [datetime]::UtcNow) {
                if (-not $Quiet) { Write-MggLog INFO feed ([ordered]@{ name = $name; shape = $Collector.Shape; action = 'not-due'; lastComplete = $last }) }
                return $true
            }
        }
    }

    # A delta feed starts from its saved state (Meta State:<feed>). Empty state: this load is a baseline, a full load.
    $state = $null; $baseline = $false
    if ($delta) {
        try { $state = Get-MggFeedState -Store $store -Feed $name }
        catch { Write-MggLog WARN feed ([ordered]@{ name = $name; action = 'state-ignored'; error = $_.Exception.Message }); $state = @{} }
        $baseline = ($state.Count -eq 0)
    }
    $loadId = Start-MggLoad -Store $store -Feed $name -Baseline:$baseline
    $script:LoadId = $loadId
    Set-MggHttpContext -Feed $name -LoadId $loadId
    Write-MggLog INFO feed ([ordered]@{ name = $name; shape = $Collector.Shape; action = 'run'; load = $loadId; baseline = $(if ($delta) { $baseline }) })
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $sink = $store
    $onFlush = { param($table, $rows) $null = Write-MggRows -Store $sink -Table $table -Rows $rows -LoadId $loadId }.GetNewClosure()
    $context = New-MggContext $Collector $loadId $state
    $r = Invoke-MggCollectorItem -Collector $Collector -Item $null -Context $context -OnFlush $onFlush -FlushAt 500
    Write-MggCaseClashLog $name @($r.caseClash)
    Write-MggNoteLog $name @($r.notes)
    $completed = $false
    $heldVerdict = $null
    $shrinkAccepted = $false
    if ($r.outcome -eq 'Done' -and -not $delta) {
        # The shrink guard (a sweep that ends early and silently): fewer than shrinkMinPercent (default 50) percent of the rows of the previous Complete load, when that had at least
        # shrinkMinRows (default 20), and the load is HELD instead of Complete. Settings of the feed: collectors.<name>.shrinkMinPercent / shrinkMinRows (0 percent = guard off),
        # and acceptShrink = true accepts one held load (the console's setting of the feed; it is cleared after the next load of the feed ends). Delta feeds are not looked at (an increment is small by nature).
        $rowsNow = 0; foreach ($t in $Collector.Tables) { $rowsNow += [int]$r.counts[$t] }
        $prevRows = $null
        try { $prev = @(Get-MggLoadList -Store $store -Feed $name -Status 'Complete' -Limit 1); if ($prev.Count -gt 0 -and $null -ne $prev[0].RowCount) { $prevRows = [long]$prev[0].RowCount } }
        catch { Write-MggLog WARN feed ([ordered]@{ name = $name; action = 'shrink-check-skipped'; error = $_.Exception.Message }) }
        # the limit of THIS source: the config (or the console's setting of the feed), else the collector's own header, else the engine's 50 percent / 20 rows
        $pct = $(if ($context.settings['shrinkMinPercent'] -is [ValueType] -or "$($context.settings['shrinkMinPercent'])" -match '^\d+(\.\d+)?$') { [double]$context.settings['shrinkMinPercent'] } elseif ($null -ne $Collector.ShrinkMinPercent) { [double]$Collector.ShrinkMinPercent } else { 50 })
        $minRows = Get-MggInt $context.settings['shrinkMinRows'] $(if ($null -ne $Collector.ShrinkMinRows) { [int]$Collector.ShrinkMinRows } else { 20 })
        $v = Test-MggShrink -Rows $rowsNow -Previous $prevRows -MinPercent $pct -MinPrevious $minRows
        if ($v.Held) {
            if ($context.settings['acceptShrink'] -eq $true) { $shrinkAccepted = $true; Write-MggLog WARN load ([ordered]@{ feed = $name; load = $loadId; action = 'shrink-accepted'; rows = $rowsNow; previous = $prevRows; reason = 'acceptShrink is set for this feed: this smaller load is used' }) }
            else { $heldVerdict = $v }
        }
    }
    if ($heldVerdict) {
        try {
            $null = Use-MggTransaction -Store $store -Script {
                foreach ($t in $Collector.Tables) {
                    if (@($r.rows[$t]).Count -gt 0) { $null = Write-MggRows -Store $store -Table $t -Rows $r.rows[$t] -LoadId $loadId }
                }
                Complete-MggLoad -Store $store -LoadId $loadId -Status Held -Error $heldVerdict.Message
            }
        } catch { $r.outcome = 'Error'; $r.error = "store: $($_.Exception.Message)"; $heldVerdict = $null }
    }
    if ($r.outcome -eq 'Done' -and -not $heldVerdict) {
        try {
            # The last rows, the Complete status and (delta) the new state: one transaction, so state and data never disagree.
            $null = Use-MggTransaction -Store $store -Script {
                foreach ($t in $Collector.Tables) {
                    if (@($r.rows[$t]).Count -gt 0) { $null = Write-MggRows -Store $store -Table $t -Rows $r.rows[$t] -LoadId $loadId }
                }
                if ($delta) {
                    $newState = if ($context['state'] -is [System.Collections.IDictionary]) { $context['state'] } else { @{} }
                    Complete-MggLoad -Store $store -LoadId $loadId -Status Complete -State $newState
                }
                else { Complete-MggLoad -Store $store -LoadId $loadId -Status Complete }
            }
            $completed = $true
        } catch { $r.outcome = 'Error'; $r.error = "store: $($_.Exception.Message)" }
    }
    $rows = 0; foreach ($t in $Collector.Tables) { $rows += [int]$r.counts[$t] }

    # Complete only when the code returned without an exception. A failed load keeps its rows in the landing table,
    # but no report sees them: the _Current view shows the newest Complete load (delta: Complete loads from the newest baseline on).
    # A failed delta load leaves the saved state as it was, so the next run repeats from the old link.
    $reason = $null
    if (-not $completed -and -not $heldVerdict) {
        if ($r.resetState) {
            # the collector said the delta link is no longer valid: forget the state, the next run is a baseline
            $reason = 'delta link expired: next run is a full sync'
            Complete-MggLoad -Store $store -LoadId $loadId -Status Failed -Error "${reason}: $([string]$r.error)" -ClearState -ErrorCode ([string]$r.errorCode) -ErrorStatus ([int]$r.status)
        }
        else { Complete-MggLoad -Store $store -LoadId $loadId -Status Failed -Error ([string]$r.error) -ErrorCode ([string]$r.errorCode) -ErrorStatus ([int]$r.status) }
    }
    $script:LoadId = $null
    $null = Update-MggCurrentView -Store $store -Feed $name
    Invoke-MggIndexSync $name ($r.outcome -eq 'Done')

    if ($r.outcome -eq 'Done' -and $heldVerdict) {
        # one line, loud, with everything needed to decide: the feed, the rows now and before, the percent, the limit and how to accept it
        Write-MggLog WARN load ([ordered]@{ feed = $name; load = $loadId; status = 'Held'; action = 'held-shrink'; previous = $heldVerdict.Previous; rows = $rows; percent = $heldVerdict.Percent; limitPercent = $heldVerdict.MinPercent; seconds = [int]$sw.Elapsed.TotalSeconds
            accept = "the previous load stays in use; if the smaller list is right set acceptShrink=true for this feed (console: Feeds, $name, Accept a smaller load; or collectors.$name.acceptShrink in the config) and run it again" })
        return $false
    }
    if ($r.outcome -eq 'Done') {
        if (-not (@($r.notes | Where-Object { $_ -and $_.switchedOff }).Count -gt 0 -and [int]$rows -eq 0)) { $script:LoadsCompleted++ }      # a feed that is switched off made no call: it collected nothing, so it does not allow the purge
        Write-MggLog INFO load ([ordered]@{ feed = $name; load = $loadId; status = 'Complete'; rows = $rows; baseline = $(if ($delta) { $baseline }); seconds = [int]$sw.Elapsed.TotalSeconds })
        Clear-MggAcceptShrink $name
        Invoke-MggPublishAfterLoad $Collector
        return $true
    }
    if ($r.outcome -eq 'Retry') { Write-MggLog WARN throttle ([ordered]@{ feed = $name; connector = $Collector.Connector; waitSeconds = $r.retryAfterSec }) }
    Write-MggLog ERROR load ([ordered]@{ feed = $name; load = $loadId; status = 'Failed'; rows = $rows; seconds = [int]$sw.Elapsed.TotalSeconds; outcome = $r.outcome; reason = $reason; httpStatus = $(if ([int]$r.status -gt 0) { [int]$r.status }); errorCode = $(if ($r.errorCode) { $r.errorCode }); error = $r.error })
    $false
}

# ---------------------------------------------------------------- one visit feed
function Invoke-MggVisitFeed($Collector, $FeedRow, [bool]$Forced, [bool]$Quiet) {
    $name = $Collector.Name
    try {
        # the neutral form goes to the provider as data; the SQLite-only form is the collector's own SELECT, run as written
        $keyRows = @($(if ($Collector.KeysSpec) { Invoke-MggKeysQuery -Store $store -Spec $Collector.KeysSpec } else { Invoke-MggKeysQuery -Store $store -Sql $Collector.Keys }))
    }
    catch {
        $msg = $_.Exception.Message
        if ($msg -match 'no such table|source not available|Invalid object name') {               # the feed that fills the source has not run yet
            Write-MggLog INFO waiting ([ordered]@{ feed = $name; reason = $msg })
            return $true
        }
        Write-MggLog ERROR waiting ([ordered]@{ feed = $name; reason = $msg })
        return $false
    }
    $keys = if ($Collector.KeysSpec) { [string[]]@(Get-MggKeyValue -Spec $Collector.KeysSpec -Rows $keyRows) } else { [string[]]@($keyRows | ForEach-Object { [string]$_.ItemKey } | Where-Object { $_ }) }
    $sync = Sync-MggVisitItems -Store $store -Feed $name -Keys $keys
    if ($Forced) {
        # -Feed: every item of the feed is due now
        $now = Get-MggUtcText
        $null = Set-MggVisitDueNow -Store $store -Feed $name -NowUtc $now
    }
    $due = @(Get-MggDueVisitItems -Store $store -Feed $name -Max $maxItems)
    if ($due.Count -eq 0) {                              # no due item: no load
        if (-not $Quiet -or $sync.Added -or $sync.Gone) { Write-MggLog INFO feed ([ordered]@{ name = $name; shape = 'visit'; action = 'nothing-due'; keys = $keys.Count; added = $sync.Added; gone = $sync.Gone }) }
        return $true
    }

    $loadId = Start-MggLoad -Store $store -Feed $name
    $script:LoadId = $loadId
    Set-MggHttpContext -Feed $name -LoadId $loadId
    $context = New-MggContext $Collector $loadId
    $budget = Get-MggBudget $context.settings $name             # minutes this feed may work in this pass, 0 = no limit
    Write-MggLog INFO feed ([ordered]@{ name = $name; shape = 'visit'; action = 'run'; load = $loadId; due = $due.Count; keys = $keys.Count; added = $sync.Added; gone = $sync.Gone; budgetMinutes = $(if ($budget -gt 0) { $budget }) })
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $budgetStart = Get-MggClockUtc
    $maxWait = Get-MggMaxWait $Collector.Connector
    $n = @{ total = 0; Done = 0; Fail = 0; Error = 0; Retry = 0; rows = 0; off = 0 }
    $ended = $null
    $denied = 0                                          # items in a row that ended with access denied

    foreach ($it in $due) {
        if (Test-MggDeadline) { $ended = $script:EndReason; break }
        # The time budget is looked at between items, never inside one: an item that has started is finished. The feed then ends like a
        # -MaxItems stop (load Complete or Partial by its items, exit code 0) and the next pass takes the items that are left.
        if ($budget -gt 0 -and ((Get-MggClockUtc) - $budgetStart).TotalMinutes -ge $budget) { $ended = 'budget'; break }
        $key = [string]$it.ItemKey
        $r = Invoke-MggCollectorItem -Collector $Collector -Item @{ key = $key; attempt = [int]$it.Attempt } -Context $context
        $state = @{ Store = $store; Feed = $name; ItemKey = $key; Outcome = $r.outcome; LoadId = $loadId }
        if ($r.outcome -ne 'Done') { $state['Error'] = [string]$r.error; if ($r.errorCode) { $state['ErrorCode'] = [string]$r.errorCode }; if ([int]$r.status -gt 0) { $state['ErrorStatus'] = [int]$r.status } }
        if ($r.outcome -eq 'Retry' -and [int]$r.retryAfterSec -gt 0) { $state['RetryAfterSec'] = [int]$r.retryAfterSec }
        try {
            # the item's rows and its new state: both or neither
            $null = Use-MggTransaction -Store $store -Script {
                if ($r.outcome -eq 'Done') {
                    foreach ($t in $Collector.Tables) {
                        if (@($r.rows[$t]).Count -gt 0) { $null = Write-MggRows -Store $store -Table $t -Rows $r.rows[$t] -LoadId $loadId -ItemKey $key }
                    }
                }
                $null = Set-MggVisitItem @state
            }
        } catch {
            $r = @{ outcome = 'Error'; error = "store: $($_.Exception.Message)"; counts = @{} }
            try { $null = Set-MggVisitItem -Store $store -Feed $name -ItemKey $key -Outcome Error -LoadId $loadId -Error $r.error } catch { }
        }
        Write-MggCaseClashLog $name @($r.caseClash)
        # a visit feed that is switched off says so on every item (Write-MggNote -SwitchedOff): the log gets the sentence once per load
        $offNotes = @($r['notes'] | Where-Object { $_ -and $_.switchedOff })
        if ($offNotes.Count -gt 0) { if ($n.off -eq 0) { Write-MggNoteLog $name @($offNotes[0]) }; $n.off++ }
        $n.total++; $n[$r.outcome]++
        if ($r.outcome -eq 'Done') { foreach ($t in $Collector.Tables) { $n.rows += [int]$r.counts[$t] } }
        elseif ($r.outcome -eq 'Retry') {
            $wait = if ([int]$r.retryAfterSec -gt 0) { [int]$r.retryAfterSec } else { 60 }
            Write-MggLog WARN throttle ([ordered]@{ feed = $name; item = $key; connector = $Collector.Connector; waitSeconds = $wait; reason = $r.error })
            if ($wait -gt $maxWait) { $ended = 'throttled'; break }
        }
        else { Write-MggLog WARN item-error ([ordered]@{ feed = $name; item = $key; outcome = $r.outcome; attempt = [int]$it.Attempt; httpStatus = $(if ([int]$r.status -gt 0) { [int]$r.status }); errorCode = $(if ($r.errorCode) { $r.errorCode }); error = $r.error }) }
        # Three items in a row refused: the app lacks the permission, and the next item will not fare better. The feed ends
        # for this pass, so a missing permission costs three calls and one clear log line, not one failure per item.
        if ($r['disposition'] -eq 'Denied') { $denied++ } else { $denied = 0 }
        if ($denied -ge 3) {
            $ended = 'denied'
            Write-MggLog ERROR feed ([ordered]@{ name = $name; action = 'stopped'; reason = 'access denied on 3 items in a row: check the permissions of the app'; error = $r.error })
            break
        }
    }

    $status = if ($n.Error -eq 0) { 'Complete' } else { 'Partial' }
    Complete-MggLoad -Store $store -LoadId $loadId -Status $status -ItemsTotal $n.total -ItemsDone $n.Done -ItemsFailed ($n.Fail + $n.Error)
    $script:LoadId = $null
    $null = Update-MggCurrentView -Store $store -Feed $name
    Invoke-MggIndexSync $name ($n.Done -gt 0)
    if ($n.Done -gt 0 -and -not ($n.off -gt 0 -and $n.rows -eq 0)) { $script:LoadsCompleted++ }      # a feed that is switched off made no call: its items end Done with no row, it collected nothing, so it does not allow the purge (the same rule as for a sweep feed above)
    Write-MggLog INFO load ([ordered]@{ feed = $name; load = $loadId; status = $status; items = $n.total; done = $n.Done; failed = $n.Fail; errors = $n.Error; retry = $n.Retry
                                        rows = $n.rows; seconds = [int]$sw.Elapsed.TotalSeconds; ended = $ended })
    Invoke-MggPublishAfterLoad $Collector                  # Complete or Partial: the rows of the items that finished are final (DESIGN.md section 14)
    $ended -ne 'denied'                                 # a feed stopped for missing permission is a failed feed (exit 1)
}

# ---------------------------------------------------------------- one pass
function Invoke-MggPass([bool]$Quiet) {
    # $true = no feed and no pivot failed
    $ok = $true
    # Publish what is owed (a publish that failed earlier, a load that completed before this process started), before the first feed.
    # On the later passes of -Loop a failed publish waits 10 minutes between attempts.
    if ($publisher) {
        try { Invoke-MggPublishOwed -Store $store -Publisher $publisher -Collectors @($collectors) -RetryAfterMinutes $(if ($Quiet) { 10 } else { 0 }) }
        catch { Write-MggLog WARN publish ([ordered]@{ result = 'Failed'; error = $_.Exception.Message }) }
    }
    $feedRows = @{}
    foreach ($f in @(Get-MggFeed -Store $store)) { $feedRows[[string]$f.Name] = $f }
    # Order of the pass. -Feed a,b: as given. Otherwise sweeps and delta feeds first (by name), then visit feeds, the one whose last load
    # started longest ago first (a feed that never loaded: first), so that feeds with a time budget take turns. Whether a feed is due is
    # decided by the feed itself; one that is not due costs nothing.
    if ($Feed) {
        $order = @($Feed | ForEach-Object { $n = $_; $collectors | Where-Object { $_.Name -eq $n } | Select-Object -First 1 } | Where-Object { $_ })
    }
    else {
        $lastLoad = @{}
        try { foreach ($l in @(Get-MggLoadStartByFeed -Store $store)) { $lastLoad[[string]$l.Feed] = [string]$l.LastStarted } }
        catch { Write-MggLog WARN feed ([ordered]@{ action = 'order'; error = $_.Exception.Message }) }
        $order = @($collectors | Where-Object { $_.Shape -ne 'visit' } | Sort-Object { $_.Name }) +
                 @($collectors | Where-Object { $_.Shape -eq 'visit' } | Sort-Object @{ Expression = { [string]$lastLoad[$_.Name] } }, @{ Expression = { $_.Name } })
    }

    # Run requests (Meta RunRequest:<feed>, set by the console): those feeds are forced like -Feed, the other due feeds run as well.
    # The key is deleted once the feed has been attempted. A pass with -Feed ignores them.
    $requests = @{}
    if (-not $Feed) {
        try {
            foreach ($q in @(Get-MggRunRequest -Store $store)) {
                if (@($collectors | Where-Object { $_.Name -eq $q.Feed }).Count -gt 0) {
                    $requests[[string]$q.Feed] = $true
                    Write-MggLog INFO feed ([ordered]@{ name = $q.Feed; action = 'run-request'; requested = $q.RequestedUtc })
                }
                else { $null = Remove-MggRunRequest -Store $store -Feed ([string]$q.Feed) }      # no such collector: the request can never be met
            }
        } catch { Write-MggLog WARN feed ([ordered]@{ action = 'run-request'; error = $_.Exception.Message }) }
    }

    foreach ($c in $order) {
        if (Test-MggDeadline) { Write-MggLog WARN feed ([ordered]@{ name = $c.Name; action = 'skipped'; reason = $script:EndReason }); continue }
        $forced = [bool](($Feed -and $Feed -contains $c.Name) -or $requests[$c.Name])
        if ($Feed -and -not $forced) { continue }
        $attempted = $false
        $row = $feedRows[$c.Name]
        if (-not $row) { Write-MggLog ERROR feed ([ordered]@{ name = $c.Name; action = 'failed'; error = 'not registered' }); $ok = $false; continue }
        if (-not $forced -and [int]$row.Enabled -eq 0) {
            if (-not $Quiet) { Write-MggLog INFO feed ([ordered]@{ name = $c.Name; shape = $c.Shape; action = 'disabled' }) }
            continue
        }
        # The feed's policy (header 'policy', defined in config 'policies'). An undefined one skips this feed only.
        try { Set-MggHttpPolicy -Name $c.Policy }
        catch {
            $ok = $false
            Write-MggLog ERROR feed ([ordered]@{ name = $c.Name; shape = $c.Shape; action = 'skipped'; policy = $c.Policy; error = $_.Exception.Message })
            continue
        }
        Set-MggHttpContext -Feed $c.Name
        try {
            $cooling = Get-MggCooldown -Connector $c.Connector              # the bucket of this feed's policy
            if ($cooling -gt (Get-MggMaxWait $c.Connector)) {
                Write-MggLog WARN throttle ([ordered]@{ feed = $c.Name; connector = $c.Connector; policy = $c.Policy; waitSeconds = $cooling; action = 'skipped' })
                continue
            }
            $script:LoadId = $null
            try {
                if (-not (Test-MggFeedReady $c)) { continue }
                $attempted = $true
                $good = if ($c.Shape -eq 'visit') { Invoke-MggVisitFeed $c $row $forced $Quiet } else { Invoke-MggSweepFeed $c $row $forced $Quiet }
                if (-not $good) { $ok = $false }
                try { $null = Invoke-MggStoreCheckpoint -Store $store -Mode Passive } catch { }      # between feeds: the log is folded into the file as far as readers allow, so it does not grow through a whole pass
            } catch {
                $ok = $false
                $msg = $_.Exception.Message
                Write-MggLog ERROR feed ([ordered]@{ name = $c.Name; shape = $c.Shape; action = 'failed'; load = $script:LoadId; error = $msg })
                if ($script:LoadId) { try { Complete-MggLoad -Store $store -LoadId $script:LoadId -Status Failed -Error $msg } catch { } }
                $script:LoadId = $null
            }
        }
        finally {
            if ($c.Connector -eq 'exo') { Write-MggExoLog $c.Name }
            Save-MggHttpRecord
            Set-MggHttpContext
            Set-MggHttpPolicy -Name $null
            if ($attempted -and $requests[$c.Name]) { try { $null = Remove-MggRunRequest -Store $store -Feed $c.Name } catch { } }
        }
    }

    foreach ($p in @($config['pivots'])) {
        if ($p -isnot [System.Collections.IDictionary]) { continue }
        try {
            $made = Update-MggPivotView -Store $store -ViewName ([string]$p['view']) -SourceTable ([string]$p['sourceTable']) -KeyColumns ([string[]]@($p['keyColumns'])) `
                        -NameColumn ([string]$p['nameColumn']) -ValueColumn ([string]$p['valueColumn']) -SetupSource ([string]$p['setupSource'])
            if ($made -or -not $Quiet) { Write-MggLog INFO pivot ([ordered]@{ view = $p['view']; source = $p['sourceTable']; result = $(if ($made) { 'created' } else { 'waiting' }) }) }
        } catch {
            $ok = $false
            Write-MggLog ERROR pivot ([ordered]@{ view = $p['view']; error = $_.Exception.Message })
        }
    }

    # Dimension rules: the customer's file is loaded into setup tables and one <Table>_Dim view per object is rebuilt. After the feeds, like the
    # pivots, so a table that landed in this pass is already there. A missing file = off, nothing happens. An invalid file is an ERROR (exit 1)
    # and changes nothing: the rules and views of the last good file stay, and collection is not held up by a reporting setup error.
    try {
        $made = Update-MggDimensionViews -Store $store -Path $dimensionRulesPath
        if ($made) {
            foreach ($v in $made.Views) {
                if (-not $Quiet) { Write-MggLog INFO dimension ([ordered]@{ object = $v.Object; view = $v.View; dimensions = $v.Dimensions; built = $v.Built; result = 'created' }) }
            }
            foreach ($d in $made.Dropped) { Write-MggLog INFO dimension ([ordered]@{ view = $d; result = 'dropped'; reason = 'object is no longer in the rules file' }) }
            # a warning is logged when it is new or changed, not once a minute in -Loop
            $warned = (@($made.Warnings | ForEach-Object { $_.Reason }) -join "`n")
            if ($warned -ne $script:DimensionWarned) {
                foreach ($w in $made.Warnings) { Write-MggLog WARN dimension ([ordered]@{ object = $w.Object; dimension = $w.Dimension; rule = $w.Rule; column = $w.Column; reason = $w.Reason }) }
                $script:DimensionWarned = $warned
            }
        }
    } catch {
        $ok = $false
        Write-MggLog ERROR dimension ([ordered]@{ file = $dimensionRulesPath; error = $_.Exception.Message })
    }

    # Kept results: the views a report pack keeps as tables (kept.txt) are rebuilt when a feed landed rows or a setup table was imported after
    # their last build. Built aside and swapped in, so Grafana never sees one missing; a failure is logged and recorded on the table, the old
    # rows stay, and nothing here stops the pass or changes its exit code. Nothing is installed = nothing to do (one query).
    if ($keptResults) {
        try {
            $logKept = { param($Level, $Data) Write-MggLog $Level 'kept' $Data }
            if (Test-MggDeadline) { if (@(Get-MggKeptResult -Store $store | Where-Object { [int]$_.Stale -eq 1 }).Count -gt 0) { Write-MggLog WARN kept ([ordered]@{ action = 'skipped'; reason = $script:EndReason }) } }
            else { $keptRes = @(Update-MggKeptResults -Store $store -MinAgeMinutes $keptMinMinutes -Log $logKept) }
        } catch { Write-MggLog ERROR kept ([ordered]@{ error = $_.Exception.Message }) }
        # the home page's copies of the contract views (depends-on-all.txt) also hold what depends on the day (an exception that ended): rebuilt once a day even when no load came
        try {
            $homeKept = @(Get-MggKeptResult -Store $store | Where-Object { $_.Landing -ceq '*' -and [int]$_.Stale -eq 0 -and ([string]$_.BuiltUtc).Substring(0, [Math]::Min(10, ([string]$_.BuiltUtc).Length)) -ne [datetime]::UtcNow.ToString('yyyy-MM-dd', $inv) })
            if ($homeKept.Count -gt 0 -and -not (Test-MggDeadline)) { $null = @(Update-MggKeptResults -Store $store -Report 'home' -Force -Log $logKept) }
            # the pack status, status and verdict of every pack carry the age of the data at the build ("Late" is a matter of the clock): rebuilt once a day even when no load came (they also go stale after any load, also a failed one: Mgg_KeptResult)
            $today = [datetime]::UtcNow.ToString('yyyy-MM-dd', $inv)
            $dayKept = @(Get-MggKeptResult -Store $store | Where-Object { $_.Name -match '_(PackStatus|Status|Verdict)$' -and [int]$_.Stale -eq 0 -and ([string]$_.BuiltUtc).Substring(0, [Math]::Min(10, ([string]$_.BuiltUtc).Length)) -ne $today })
            foreach ($dk in $dayKept) { if (Test-MggDeadline) { break }; $null = @(Update-MggKeptResults -Store $store -Name ([string]$dk.Name) -Force -Log $logKept) }
        } catch { Write-MggLog ERROR kept ([ordered]@{ error = $_.Exception.Message }) }
    }

    # The history of findings (docs\reports.md, The findings loop): for every pack whose kept tables were built in this pass, held by the loop, or whose data is newer than its last update.
    # One line per pack that was looked at; a failure is logged and changes nothing else.
    try {
        $logF = { param($Level, $Data) Write-MggLog $Level 'findings' $Data }
        $null = @(Update-MggFindings -Store $store -Due -Built @(@($keptRes | Where-Object { $_.Result -eq 'built' } | ForEach-Object { $_.Report })) -Log $logF)
    } catch { Write-MggLog ERROR findings ([ordered]@{ error = $_.Exception.Message }) }

    # once a day: landing rows of old loads that no _Current view shows. Only in a run in which at least one feed has completed a load: a run that collected nothing (sign-in refused,
    # nothing due, every feed failed) deletes nothing.
    if ($script:LoadsCompleted -gt 0) { try {
        $lastPurge = Get-MggMeta -Store $store -Key 'LastPurgeUtc'
        $today = [datetime]::UtcNow.ToString('yyyy-MM-dd', $inv)
        if ($null -eq $lastPurge -or -not "$lastPurge".StartsWith($today)) {
            $deleted = Remove-MggOldLoads -Store $store -KeepDays $keepDays
            Set-MggMeta -Store $store -Key 'LastPurgeUtc' -Value (Get-MggUtcText)
            Write-MggLog INFO purge ([ordered]@{ keepDays = $keepDays; rows = $deleted })
            $null = Write-MggHttpMinute -Store $store -Rows @() -KeepDays $httpKeepDays          # the HTTP record has its own retention
        }
    } catch {
        $ok = $false
        Write-MggLog ERROR purge ([ordered]@{ error = $_.Exception.Message })
    } }
    $ok
}

# ================================================================ main
$exitCode = 0
$store = $null
$lock = $null
$deadline = $null
$publisher = $null
$started = $false
try {
    # ---- 1. config
    if (-not $ConfigPath) { $ConfigPath = Join-Path $repo 'config\mgg.json' }
    if ($Once -and $Loop) { Stop-MggRun 2 '-Once and -Loop exclude each other' }
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { Stop-MggRun 2 "config file not found: $ConfigPath (copy config\mgg.example.json)" }
    $ConfigPath = (Resolve-Path -LiteralPath $ConfigPath).ProviderPath
    $configDir = Split-Path -Parent $ConfigPath
    try { $config = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json -AsHashtable -Depth 50 }
    catch { Stop-MggRun 2 "config file is not valid JSON: $($_.Exception.Message)" }
    if ($config -isnot [System.Collections.IDictionary]) { Stop-MggRun 2 'config file is not a JSON object' }
    # database is the SQLite file: another store provider (config store) may need none. Resolve-MggStoreConfig says so below, in the same words.
    $ownStore = ($config['store'] -is [System.Collections.IDictionary] -and $config['store']['provider'] -and ([string]$config['store']['provider']) -ne 'sqlite')
    foreach ($need in $(if ($ownStore) { @('tenantName') } else { @('tenantName', 'database') })) { if (-not $config[$need]) { Stop-MggRun 2 "config: '$need' is missing" } }
    if ($config['auth'] -isnot [System.Collections.IDictionary]) { Stop-MggRun 2 "config: 'auth' is missing" }
    if ("$($config['tenantName'])" -notmatch '^[a-z0-9][a-z0-9-]*$') { Stop-MggRun 2 "config: tenantName '$($config['tenantName'])' is not a tenant name (the part before .sharepoint.com)" }

    $paths  = if ($config['paths'] -is [System.Collections.IDictionary]) { $config['paths'] } else { @{} }
    $runner = if ($config['runner'] -is [System.Collections.IDictionary]) { $config['runner'] } else { @{} }
    $dbPath         = Resolve-MggPath ([string]$config['database']) $configDir $null
    $collectorsDir  = Resolve-MggPath ([string]$paths['collectors']) $configDir (Join-Path $repo 'collectors')
    $setupsDir      = Resolve-MggPath ([string]$paths['setups']) $configDir (Join-Path $repo 'setups')
    $ownSetupsDir   = Resolve-MggPath ([string]$paths['deploymentSetups']) $configDir (Join-Path $configDir 'setups')
    $setupTablesDir = Resolve-MggPath ([string]$paths['setupTables']) $configDir (Join-Path $configDir 'setup-tables')
    $dimensionRulesPath = Resolve-MggPath ([string]$paths['dimensionRules']) $configDir (Join-Path $configDir 'dimension-rules.json')
    $driverDir      = Resolve-MggPath ([string]$paths['driver']) $configDir (Join-Path $repo 'lib\sqlite')
    $logDir         = Resolve-MggPath ([string]$paths['logs']) $configDir (Join-Path $repo 'logs')
    $maxItems       = if ($MaxItems -gt 0) { $MaxItems } else { Get-MggInt $runner['maxItemsPerPass'] 500 }
    $pollSeconds    = if ($PollSeconds -gt 0) { $PollSeconds } else { Get-MggInt $runner['pollSeconds'] 60 }
    $keepDays       = Get-MggInt $runner['keepDays'] 30
    $httpKeepDays   = Get-MggInt $runner['httpKeepDays'] $keepDays
$keptResults    = $(if ($runner.Contains('keptResults') -and $null -ne $runner['keptResults']) { [bool]$runner['keptResults'] } else { $true })
$keptMinMinutes = $(if ($runner['keptMinMinutes'] -and "$($runner['keptMinMinutes'])" -match '^\d+$') { [int]$runner['keptMinMinutes'] } else { 0 })
    if ($MaxRuntimeMinutes -gt 0) { $deadline = [datetime]::UtcNow.AddMinutes($MaxRuntimeMinutes) }
    # -BudgetMinutes wins over the config; given as 0 it means "no limit" and wins as well
    $script:CliBudget = $null
    if ($PSBoundParameters.ContainsKey('BudgetMinutes')) {
        if ($BudgetMinutes -lt 0) { Stop-MggRun 2 '-BudgetMinutes must be 0 (no limit) or more' }
        $script:CliBudget = $BudgetMinutes
    }
    $tenantName = [string]$config['tenantName']
    $tenant = @{
        name = $tenantName; id = [string]$config['auth']['tenantId']
        spoHost   = $(if ($config['spoHost'])   { [string]$config['spoHost'] }   else { "$tenantName.sharepoint.com" })
        adminHost = $(if ($config['adminHost']) { [string]$config['adminHost'] } else { "$tenantName-admin.sharepoint.com" })
    }

    # ---- modules
    foreach ($m in 'Mgg.Seal', 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector', 'Mgg.Exo', 'Mgg.Publish') {
        $file = Join-Path $lib "$m.psm1"
        if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { Stop-MggRun 2 "module not found: $file" }
        try { Import-Module $file -DisableNameChecking -Global } catch { Stop-MggRun 2 "module $m could not be loaded: $($_.Exception.Message)" }
    }

    # ---- the store provider (config store; SQLite when absent)
    try { $storeConfig = Resolve-MggStoreConfig -Config $config -ConfigDir $configDir -RepoDir $repo; Use-MggStoreProvider -StoreConfig $storeConfig }
    catch { Stop-MggRun 2 $_.Exception.Message }
    $openArgs = Get-MggStoreOpenArgs $storeConfig
    $storeLabel = if ($storeConfig.Provider -eq 'sqlite') { $dbPath } else { "store provider $($storeConfig.Provider)" }
    # ---- demo mode: "demo": true in the config, or the demo marker inside the store (tools\New-MggDemoStore.ps1 writes both; the marker wins over "demo": false). Where it comes from: config, store, both.
    # Three outcomes: marker present, marker absent, COULD NOT TELL (any error). The last one is never "not a demo": a run stops with exit 8 and says why; -List says so and goes on (it changes nothing).
    # The store is opened READ-ONLY for this, before the lock and before anything can write: a refused run leaves the file byte for byte as it was. A SQLite file that does not exist yet is a new store: no marker.
    $demoMarker = $null
    $script:markerError = $null
    $readDemoMarker = {
        $script:markerError = $null
        if ($storeConfig.Provider -ne 'sqlite' -or (Test-Path -LiteralPath $dbPath -PathType Leaf)) {
            $ms = $null
            try { $ms = Open-MggStore @openArgs -ReadOnly; $script:demoMarker = Get-MggDemoMarker -Store $ms }
            catch { $script:demoMarker = $null; $script:markerError = ($_.Exception.Message -replace '\s+', ' ') }
            finally { if ($ms) { try { Close-MggStore -Store $ms } catch { } } }
        }
    }
    & $readDemoMarker
    $demoSource = Get-MggDemoSource -ConfigDemo ($config['demo'] -eq $true) -Marker $demoMarker
    # ---- hosts.allowed: a machine that is not in the list does not run at all (exit 4); empty or absent = any machine
    $hostAllowed = @(if ($config['hosts'] -is [System.Collections.IDictionary]) { @($config['hosts']['allowed']) | Where-Object { $_ } | ForEach-Object { [string]$_ } })
    if ($hostAllowed.Count -gt 0 -and @($hostAllowed | Where-Object { $_ -ieq (Get-MggHostName) }).Count -eq 0) { Stop-MggRun 4 "this host ($((Get-MggHostName))) is not in hosts.allowed: the runner does not start here" }

    # ---- -List: read only (the store is opened read-only), no lock, nothing runs
    $reportsDirList = Resolve-MggPath ([string]$paths['reports']) $configDir (Join-Path $repo 'reports')
    if ($List) {
        Import-Module (Join-Path $lib 'Mgg.Product.psm1') -DisableNameChecking
        Write-Host (Get-MggFooterText)
        if ($script:markerError) { Write-Host "Warning: the demo state of this store could not be determined ($($script:markerError)); nothing here is collected into it either way." }
        if ($demoSource) { Write-Host "Demo store (invented data), demo mode from: $demoSource" }
        if ($storeConfig.Provider -eq 'sqlite' -and -not (Test-Path -LiteralPath $dbPath -PathType Leaf)) { Write-Host "No database yet: $dbPath"; exit 0 }
        try { $store = Open-MggStore @openArgs -ReadOnly } catch { Stop-MggRun 2 $_.Exception.Message }
        try {
            $si = Get-MggStoreInfo -Store $store
            if ($si -is [System.Collections.IDictionary] -and $si.Contains('schemaVersion') -and $si.Contains('codeSchemaVersion')) {
                if ([int]$si['schemaVersion'] -lt [int]$si['codeSchemaVersion']) { Write-Host "Note: this store is at schema $($si['schemaVersion']); the next run or install will bring it to $($si['codeSchemaVersion']). -List changed nothing." }
                elseif ([int]$si['schemaVersion'] -gt [int]$si['codeSchemaVersion']) { Write-Host "Note: this store is at schema $($si['schemaVersion']), newer than this MGG knows ($($si['codeSchemaVersion'])): a run or install of this version will refuse it (downgrade is not supported)." }
            }
            foreach ($rs in @(Get-MggReportState -Store $store -ReportsDir $reportsDirList | Where-Object { -not $_.Current })) { Write-Host "Note: $($rs.Note)" }
        } catch { }
        Write-Host "Feeds ($storeLabel)"
        Write-Host ((@(Get-MggFreshness -Store $store -Kind Feed -Summary) |
            Format-Table -AutoSize | Out-String -Width 250).TrimEnd())
        Write-Host ''
        Write-Host 'Visit feeds'
        Write-Host ((@(Get-MggFreshness -Store $store -Kind Visit -Summary) | Format-Table -AutoSize | Out-String -Width 250).TrimEnd())
        if ($config.Contains('publish') -and $null -ne $config['publish']) {          # a publisher is configured: say which, and where each feed stands
            Write-Host ''
            try {
                $pc = Resolve-MggPublishConfig -Config $config['publish'] -ConfigDir $configDir -RepoDir $repo
                Write-Host "Publisher: $($pc.Name), feeds: $(if ($pc.Feeds) { $pc.Feeds -join ', ' } else { 'all' }), maxAttempts: $($pc.MaxAttempts)"
                Write-Host ((@(Get-MggFreshness -Store $store -Kind Publish -Summary) |
                    Format-Table -AutoSize | Out-String -Width 250).TrimEnd())
            } catch { Write-Host "Publisher: not usable ($($_.Exception.Message))" }
        }
        exit 0
    }

    # ---- demo mode (see above) is for looking at invented data: no feed runs against it (exit 6). An unknown demo state is refused as well (exit 8). -List above still works.
    if ($script:markerError) { Stop-MggRun 8 "the demo state of the store could not be determined, so nothing is collected: $($script:markerError)" }
    if ($demoSource) { Stop-MggRun 6 "this is a demo store (demo mode from: $demoSource): it holds invented data and nothing is collected into it. Only -List works with a demo store." }

    # ---- -ReleaseFindings: applies the update of the findings history that the mass-change guard holds, for the named packs, and ends. No lock: like an install it works while a runner collects.
    if ($ReleaseFindings) {
        try { $null = New-Item -ItemType Directory -Force -Path $logDir; $script:LogDir = $logDir } catch { }
        try { $relStore = Open-MggStore @openArgs } catch { Stop-MggRun 2 $_.Exception.Message }
        try {
            $logF = { param($Level, $Data) Write-MggLog $Level 'findings' $Data }
            $rel = @(Update-MggFindings -Store $relStore -Pack $ReleaseFindings -Release -Log $logF)
            if ($rel.Count -eq 0) { Write-MggLog WARN findings ([ordered]@{ action = 'release'; result = 'nothing to do' }) }
            exit $(if (@($rel | Where-Object { $_.Result -in 'failed', 'no-source' }).Count -gt 0) { 1 } else { 0 })
        } finally { Close-MggStore -Store $relStore }
    }

    try { $null = New-Item -ItemType Directory -Force -Path $logDir; $script:LogDir = $logDir } catch { Stop-MggRun 2 "log directory cannot be created: $logDir" }

    # ---- single instance
    # The provider holds the lock (SQLite: <database>.lock, FileShare.None) and says why it cannot: Data['MggExit'] 3 = held by another runner, 2 = cannot be made.
    try { $lock = Lock-MggStore @openArgs }
    catch { Stop-MggRun $(if ($_.Exception.Data['MggExit']) { [int]$_.Exception.Data['MggExit'] } else { 2 }) $_.Exception.Message }
    if ($lock -and $lock.PSObject.Properties['StaleNote']) { Write-MggLog INFO lock ([ordered]@{ note = [string]$lock.StaleNote }) }      # one line: a leftover lock file is harmless, and it says so

    # the demo state was settled above, read-only, before the lock: nothing has been written to the store yet

    $started = $true
    Write-MggLog INFO start ([ordered]@{ mode = $(if ($Loop) { 'loop' } else { 'once' }); config = $ConfigPath; $(if ($storeConfig.Provider -eq 'sqlite') { 'database' } else { 'store' }) = $(if ($storeConfig.Provider -eq 'sqlite') { $dbPath } else { $storeConfig.Provider }); tenant = $tenantName
                                         feeds = $(if ($Feed) { $Feed -join ',' }); maxItems = $maxItems; budgetMinutes = $script:CliBudget; pid = $PID })

    # ---- 2. store, collectors, setups
    try { Initialize-MggHttp -Config $config -ConfigDir $configDir } catch { Stop-MggRun 2 "config: $($_.Exception.Message)" }
    Set-MggHttpDeadline $deadline                       # the paging helper looks at the end of the run between pages (-MaxRuntimeMinutes)
    try { $store = Open-MggStore @openArgs } catch { Stop-MggRun 2 $_.Exception.Message }
    # A store that lacked an object the engine needs was repaired at open (the provider says so in Meta 'SchemaRepaired'): one line in the log, then the note is removed.
    try { $sr = Get-MggMeta -Store $store -Key 'SchemaRepaired'; if ($sr) { Write-MggLog WARN schema ([ordered]@{ action = 'repaired-at-open'; detail = [string]$sr }); $null = Remove-MggMeta -Store $store -Key 'SchemaRepaired' } } catch { }

    # The age at which a visit item's last good data is called old in the freshness views (Feed_Freshness.StaleItems, Mgg_PackFreshness): runner.visitStaleDays, default 14. The views read it from Meta 'VisitStaleDays'.
    try {
        $sd = Get-MggInt $runner['visitStaleDays'] 14
        if ([string](Get-MggMeta -Store $store -Key 'VisitStaleDays') -ne [string]$sd) { Set-MggMeta -Store $store -Key 'VisitStaleDays' -Value ([string]$sd) }
    } catch { Write-MggLog WARN feed ([ordered]@{ action = 'visit-stale-days-not-set'; error = $_.Exception.Message }) }

    # The HTTP record: the module counts every call per minute; a batch goes to the store when a feed ends and at least once a minute while calls
    # are made. A pace the adaptive pacing learned in an earlier run is the starting point of this one (it is drawn back towards the profile's default as it ages).
    Register-MggHttpHook -FlushSeconds 60 -Flush {
        param($rows)
        try { $null = Write-MggHttpMinute -Store $store -Rows $rows }
        catch { Write-MggLog WARN http ([ordered]@{ action = 'record-not-written'; minutes = @($rows).Count; error = $_.Exception.Message }); throw }
    } -PaceLog { param($d) Write-MggLog INFO pace $d }
    foreach ($pc in 'graph', 'spo', 'powerbi') {
        try {
            $lv = [string](Get-MggMeta -Store $store -Key "Pace:$pc")
            if ($lv -match '^(\d{1,6});(\S+)$') { Set-MggPaceState -Connector $pc -IntervalMs ([int]$Matches[1]) -LearnedUtc $Matches[2] }
        } catch { }
    }

    # Who is running, for the console (Meta Runner, cleared at the end; a record that outlives its process means the runner died).
    # A StopRequest that is already there is older than this start: stale, deleted, not obeyed.
    try {
        $null = Remove-MggMeta -Store $store -Key 'StopRequest'
        Set-MggMeta -Store $store -Key 'Runner' -Value (@{ pid = $PID; host = (Get-MggHostName); mode = $(if ($Loop) { 'loop' } else { 'once' }); startedUtc = (Get-MggUtcText) } | ConvertTo-Json -Compress)
        $script:RunnerRecorded = $true
    } catch { Write-MggLog WARN start ([ordered]@{ error = "runner record: $($_.Exception.Message)" }) }
    if ($Feed -and -not (Test-MggHostIncluded)) { Stop-MggRun 5 "this host ($((Get-MggHostName))) is excluded from data collection: -Feed is refused (include it in the console, Hosts)" }

    $registerFailed = $false
    $connectorNames = if ($config['connectors'] -is [System.Collections.IDictionary]) { [string[]]@($config['connectors'].GetEnumerator() | ForEach-Object { [string]$_.Key }) } else { $null }
    if ($connectorNames) { $connectorNames = [string[]](@($connectorNames) + @($script:ModuleConnectors.Keys)) }      # @( ): one configured connector arrives here as a string      # "module" connectors need no config entry
    if (-not (Test-Path -LiteralPath $collectorsDir -PathType Container)) { Stop-MggRun 2 "collectors directory not found: $collectorsDir" }
    $collectors = [System.Collections.Generic.List[object]]::new()
    $tableOwner = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $collectorsDir -Filter *.ps1 -File | Sort-Object Name)) {
        try {
            $c = Read-MggCollectorFile -Path $f.FullName -Connectors $connectorNames
            foreach ($t in $c.Tables) {
                if ($tableOwner.ContainsKey($t)) { throw "table '$t' is already declared by collector '$($tableOwner[$t])'" }
            }
            $module = $script:ModuleConnectors[$c.Connector]
            if ($module) { & $module.Assert $c }             # a refused collector is logged as invalid below, not registered, not run
            $reg = @{ Store = $store; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; MaxAttempts = $c.MaxAttempts }
            if ($c.Keys) { $reg['KeysSql'] = $c.Keys }
            if ($c.Identity) { $reg['Identity'] = $c.Identity }
            $reg['Completeness'] = $c.Completeness
            $ix = Get-MggFeedIndexes $c
            if ($ix.Count -gt 0) { $reg['Indexes'] = $ix }
            if ($c.Description) { $reg['Description'] = $c.Description }
            Register-MggFeed @reg
            foreach ($t in $c.Tables) { $tableOwner[$t] = $c.Name }
            $collectors.Add($c)
        } catch {
            $registerFailed = $true
            Write-MggLog ERROR feed ([ordered]@{ name = $f.BaseName; action = 'invalid'; error = $_.Exception.Message })
        }
    }
    # A table whose owner feed has no collector file any more (one collector replaced another: graph-group-members by graph-groups)
    # goes to the feed that declares it now. Its old rows stay; no view shows them (they are from before the first baseline load).
    foreach ($c in @($collectors)) {
        foreach ($tn in $c.Tables) {
            try {
                $owner = @(Get-MggFeedTable -Store $store -Table $tn)
                if ($owner.Count -eq 0 -or [string]$owner[0].Feed -ceq $c.Name) { continue }
                if (Test-Path -LiteralPath (Join-Path $collectorsDir ("$($owner[0].Feed).ps1")) -PathType Leaf) { continue }      # a collector still exists: a real conflict, the sink says so
                Move-MggTable -Store $store -Table $tn -ToFeed $c.Name
                Write-MggLog INFO feed ([ordered]@{ name = $c.Name; action = 'table-adopted'; table = $tn; from = $owner[0].Feed })
            } catch { Write-MggLog WARN feed ([ordered]@{ name = $c.Name; action = 'table-adopt'; table = $tn; error = $_.Exception.Message }) }
        }
    }
    # Join-key indexes (header `indexes`, config collectors.<name>.indexes): the ones that are missing are built before the first feed runs.
    # On a store made before this feature that is the "upgrade": no data is rewritten, the indexes are built from the rows that are there
    # (time linear in the rows and the indexes), once. Later passes find them and do nothing.
    foreach ($c in @($collectors)) { Invoke-MggIndexSync $c.Name $false }
    if ($Feed) {
        $unknown = @($Feed | Where-Object { $_ -notin @($collectors | ForEach-Object { $_.Name }) })
        if ($unknown.Count -gt 0) { Stop-MggRun 2 "-Feed: no such collector: $($unknown -join ', ')" }
    }

    foreach ($dir in $setupsDir, $ownSetupsDir) {            # the product's rows first, then the deployment's own
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
        foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter *.csv -File | Sort-Object Name)) {
            try { $null = Import-MggSetup -Store $store -Path $f.FullName }
            catch { Stop-MggRun 2 "setup file: $($_.Exception.Message)" }
        }
    }

    # customer files as tables (docs\setup-tables.md): loaded before the first feed, so views over them work in this run
    if (Test-Path -LiteralPath $setupTablesDir -PathType Container) {
        foreach ($f in @(Get-ChildItem -LiteralPath $setupTablesDir -Filter *.csv -File | Sort-Object { if ($_.BaseName -ieq 'FindingSetting') { 0 } else { 1 } }, Name)) {
            try {
                $r = Import-MggSetupTable -Store $store -Path $f.FullName
                if ($r.Result -eq 'loaded') { Write-MggLog INFO setup ([ordered]@{ table = $r.Table; rows = $r.Rows; columns = $r.Columns.Count; file = $f.Name; result = 'loaded' }) }
            }
            catch { Stop-MggRun 2 "setup table: $($_.Exception.Message)" }
        }
    }
    # the publisher (docs\publishing.md): found, loaded and checked before the first feed. No `publish` block = off, nothing is read or created.
    if ($config.Contains('publish') -and $null -ne $config['publish']) {
        $logPublish = { param($Level, $Data) Write-MggLog $Level 'publish' $Data }
        try { $publisher = Open-MggPublisher -Config $config['publish'] -ConfigDir $configDir -RepoDir $repo -TenantName $tenantName -Log $logPublish }
        catch { Stop-MggRun 2 "publish: $($_.Exception.Message)" }
        foreach ($fn in @($publisher.Feeds | Where-Object { $_ -and $_ -notin @($collectors | ForEach-Object { $_.Name }) })) {
            Write-MggLog WARN publish ([ordered]@{ feed = $fn; reason = 'publish.feeds names a feed that has no collector' })
        }
    }
    # ---- 3. and 4. passes
    $pass = 0
    while ($true) {
        $pass++
        if (Test-MggHostIncluded) {                                             # an excluded host collects nothing and records nothing as failed; it looks again at the next poll
            if ($script:HostWasExcluded) { Write-MggLog INFO host ([ordered]@{ name = (Get-MggHostName); action = 'included'; reason = 'collection resumes' }); $script:HostWasExcluded = $false }
            $passOk = Invoke-MggPass ($pass -gt 1)
        } else { $passOk = $true }
        $exitCode = if ($passOk -and -not $registerFailed) { 0 } else { 1 }      # -Loop: the last pass decides
        if (-not $Loop -or (Test-MggDeadline)) { break }
        $wait = $pollSeconds
        if ($deadline) { $wait = [int][math]::Min($wait, [math]::Max(1, ($deadline - [datetime]::UtcNow).TotalSeconds)) }
        $until = [datetime]::UtcNow.AddSeconds($wait)            # in steps of a second, so a stop request is seen at once
        while ([datetime]::UtcNow -lt $until -and -not (Test-MggDeadline)) { Start-Sleep -Milliseconds 1000 }
        if (Test-MggDeadline) { break }
    }
}
catch {
    $code = $_.Exception.Data['MggExit']
    if ($code) {
        $exitCode = [int]$code
        Write-MggLog $(if ($exitCode -eq 3) { 'WARN' } else { 'ERROR' }) stop ([ordered]@{ exit = $exitCode; reason = $_.Exception.Message })
        $started = $false
    }
    else {
        $exitCode = 1
        Write-MggLog ERROR stop ([ordered]@{ exit = 1; reason = $_.Exception.Message; at = ($_.ScriptStackTrace -split "`r?`n" | Select-Object -First 1) })
        $started = $false
    }
}
finally {
    foreach ($m in $script:ModuleConnectors.Values) { try { & $m.Disconnect } catch { } }
    if ($store -and $script:RunnerRecorded) {
        try { $null = Remove-MggMeta -Store $store -Key 'Runner' } catch { }
        if ($script:EndReason -eq 'requested') { try { $null = Remove-MggMeta -Store $store -Key 'StopRequest' } catch { } }
    }
    if ($store) { Save-MggHttpRecord }                          # the last minutes, also after a failed pass
    if ($store) { try { $null = Set-MggStoreAtRest -Store $store } catch { }; try { Close-MggStore -Store $store } catch { } }
    if ($lock) { try { $lock.Dispose() } catch { } }
    if ($started) { Write-MggLog INFO stop ([ordered]@{ exit = $exitCode; reason = $script:EndReason }) }
}
exit $exitCode
