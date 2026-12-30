# Mgg.Publish.psm1 - the publish hook (DESIGN.md section 14, docs\publishing.md).
# After a feed's load is Complete in the store, the rows of that load are handed to a publisher: a PowerShell module named in the
# config (config key `publish`) that writes them somewhere else. The store stays the working store; nothing here changes how a feed is
# collected, resumed or shown. A failed publish is bookkeeping (table Publish), never a failed load.
# The store functions come from Mgg.Store.psm1; the log is the runner's (a script block it hands in as $Publisher.Log).
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Mgg.RowWriter.psm1') -DisableNameChecking       # Write-MggCsvRows for the tables' WriteCsv; module scope only

$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:ConfigKeys = @('provider', 'feeds', 'maxAttempts', 'settings')
$script:ErrorLimit = 1000

function Use-MggStoreModule {
    # the store functions (and every SQL statement) come from Mgg.Store.psm1; load it when the caller has not
    if (-not (Get-Command -Name Open-MggStore -ErrorAction SilentlyContinue)) {
        Import-Module (Join-Path $PSScriptRoot 'Mgg.Store.psm1')
    }
}

function Get-MggPublishUtc { [datetime]::UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $script:Inv) }

function Limit-MggPublishText([string]$Text, [int]$Max = $script:ErrorLimit) {
    $t = ($Text -replace '\s+', ' ').Trim()
    if ($t.Length -gt $Max) { return $t.Substring(0, $Max) + '...' }
    $t
}

# ---------------------------------------------------------------- the row stream (streams the rows of one table of one load)

function Initialize-MggRowStream {
    # A forward-only IEnumerable over an open data reader, one ordered dictionary per row, NULL as $null. It closes the reader, the command and
    # the read connection when the enumeration ends, is abandoned (Dispose) or fails. Compiled once per process, only when a publisher is used.
    if ('Mgg.RowStream' -as [type]) { return }
    Add-Type -ReferencedAssemblies 'System.Data.Common', 'System.Collections.Specialized', 'System.Collections' -TypeDefinition @'
using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.Specialized;
using System.Data.Common;
namespace Mgg {
    public sealed class RowStream : IEnumerable<OrderedDictionary> {
        private readonly DbDataReader reader;
        private readonly IDisposable[] owners;
        private bool used;
        public RowStream(DbDataReader reader, IDisposable[] owners) { this.reader = reader; this.owners = owners; }
        public IEnumerator<OrderedDictionary> GetEnumerator() {
            if (used) throw new InvalidOperationException("This enumeration is forward-only and has been read already: call GetRows again for another pass.");
            used = true;
            try {
                int n = reader.FieldCount;
                string[] names = new string[n];
                for (int i = 0; i < n; i++) names[i] = reader.GetName(i);
                while (reader.Read()) {
                    OrderedDictionary row = new OrderedDictionary(n);
                    for (int i = 0; i < n; i++) { object v = reader.GetValue(i); row[names[i]] = (v is DBNull) ? null : v; }
                    yield return row;
                }
            } finally { Close(); }
        }
        IEnumerator IEnumerable.GetEnumerator() { return GetEnumerator(); }
        public void Close() {
            try { reader.Dispose(); } catch { }
            foreach (IDisposable o in owners) { try { o.Dispose(); } catch { } }
        }
    }
}
'@
}

# ---------------------------------------------------------------- the config block and the provider module

function Resolve-MggPublishConfig {
    # Checks the config block `publish` and works out where the provider is. Does not load it. Throws a message without the "publish: " prefix.
    # Returns @{ Name; Path; Feeds (string[] or $null = every feed); MaxAttempts; Settings }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Config, [Parameter(Mandatory)][string]$ConfigDir, [Parameter(Mandatory)][string]$RepoDir)
    if ($Config -isnot [System.Collections.IDictionary]) { throw "the config value 'publish' must be an object" }
    foreach ($k in @($Config.Keys)) {
        if ($script:ConfigKeys -cnotcontains [string]$k) { throw "unknown key '$k' in 'publish' (known: $($script:ConfigKeys -join ', '))" }
    }
    $provider = ([string]$Config['provider']).Trim()
    if (-not $provider) { throw "'provider' is missing (a built-in name such as csv, or the path of a .psm1 module)" }
    if ($provider -cmatch '^[a-z][a-z0-9-]*$') {
        $path = Join-Path (Join-Path $RepoDir 'publishers') "$provider.psm1"
        $name = $provider
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "there is no built-in publisher '$provider' (publishers\$provider.psm1); a module of your own is given as a path to its .psm1 file" }
    }
    else {
        $path = if ([IO.Path]::IsPathRooted($provider)) { [IO.Path]::GetFullPath($provider) } else { [IO.Path]::GetFullPath((Join-Path $ConfigDir $provider)) }
        $name = [IO.Path]::GetFileName($path)
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "provider module not found: $path" }
    }
    $feeds = $null
    if ($Config.Contains('feeds') -and $null -ne $Config['feeds']) {
        $feeds = @(@($Config['feeds']) | ForEach-Object { ([string]$_).Trim() })
        if ($feeds.Count -eq 0) { throw "'feeds' is empty: leave it out to publish every feed" }
        foreach ($f in $feeds) { if ($f -cnotmatch '^[a-z][a-z0-9-]*$') { throw "'feeds' names '$f', which is not a feed name" } }
        $feeds = [string[]]@($feeds | Select-Object -Unique)
    }
    $max = 5
    if ($Config.Contains('maxAttempts') -and $null -ne $Config['maxAttempts']) {
        if ("$($Config['maxAttempts'])" -notmatch '^\d{1,4}$' -or [int]"$($Config['maxAttempts'])" -lt 1) { throw "'maxAttempts' must be a whole number of at least 1" }
        $max = [int]"$($Config['maxAttempts'])"
    }
    $settings = @{}
    if ($Config.Contains('settings') -and $null -ne $Config['settings']) {
        if ($Config['settings'] -isnot [System.Collections.IDictionary]) { throw "'settings' must be an object" }
        $settings = $Config['settings']
    }
    @{ Name = $name; Path = $path; Feeds = $feeds; MaxAttempts = $max; Settings = $settings }
}

function Import-MggProviderModule {
    # -Scope Local: the provider's commands exist in this function's scope only and are gone when it returns. What is kept is the module object,
    # and the engine calls the two functions through it, so a provider that exports a function named like an engine function shadows nothing.
    param([string]$Path)
    Import-Module -Name $Path -PassThru -Force -Scope Local -DisableNameChecking -ErrorAction Stop
}

function Open-MggPublisher {
    # Loads the provider, checks that it exports Publish-MggLoad and runs its Test-MggPublisher when it has one. Throws a message without
    # the "publish: " prefix. Returns the publisher object the other functions take: @{ Name; Path; Module; Publish; Settings; Feeds; MaxAttempts;
    # ConfigDir; TenantName; Log }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Config, [Parameter(Mandatory)][string]$ConfigDir, [Parameter(Mandatory)][string]$RepoDir, [string]$TenantName, [scriptblock]$Log)
    Use-MggStoreModule
    $c = Resolve-MggPublishConfig -Config $Config -ConfigDir $ConfigDir -RepoDir $RepoDir
    if ([IO.Path]::GetFileNameWithoutExtension($c.Path) -like 'Mgg.*') { throw "a provider module must not be named Mgg.*: $($c.Name)" }
    Initialize-MggRowStream
    try { $mod = Import-MggProviderModule -Path $c.Path }
    catch { throw "provider '$($c.Name)' could not be loaded: $($_.Exception.Message)" }
    $fn = $mod.ExportedFunctions['Publish-MggLoad']
    if (-not $fn) { throw "provider '$($c.Name)' does not export the function Publish-MggLoad" }
    $test = $mod.ExportedFunctions['Test-MggPublisher']
    if ($test) {
        try {
            # Test-MggPublisher($Settings); a provider that also declares a parameter ConfigDir gets the config folder (to resolve a relative path)
            if ($test.Parameters.ContainsKey('ConfigDir')) { $null = & $test -Settings $c.Settings -ConfigDir $ConfigDir } else { $null = & $test -Settings $c.Settings }
        }
        catch { throw "provider '$($c.Name)': $($_.Exception.Message)" }
    }
    @{ Name = $c.Name; Path = $c.Path; Module = $mod; Publish = $fn; Settings = $c.Settings; Feeds = $c.Feeds; MaxAttempts = $c.MaxAttempts
       ConfigDir = $ConfigDir; TenantName = $TenantName; Log = $Log }
}

function Test-MggPublishFeed {
    # $true when the feed is in the publisher's scope (`feeds` in the config; absent = every feed)
    param($Publisher, [string]$Feed)
    (-not $Publisher.Feeds) -or ($Publisher.Feeds -ccontains $Feed)
}

# ---------------------------------------------------------------- one load

function New-MggPublishContext {
    # The $Context of Publish-MggLoad. Rows are read through connections of their own (read-only), opened by GetRows and closed when the
    # enumeration ends; $Opened collects every connection so the caller can close what a provider left open.
    param($Store, $Publisher, $Collector, $Load, $Opened)
    $feed = [string]$Collector.Name
    $loadId = [long]$Load.LoadId
    $read = Open-MggReadStore -Store $Store
    $Opened.Add($read)
    $owned = @(Get-MggFeedTable -Store $read -Feed $feed | ForEach-Object { [string]$_.TableName })
    $tables = [System.Collections.Generic.List[object]]::new()
    foreach ($declared in $Collector.Tables) {
        $name = @($owned | Where-Object { $_ -ieq $declared })[0]
        if (-not $name) { continue }                                         # never written: there is nothing to hand over
        $cols = @(Get-MggTableColumns -Store $read -Name $name | Where-Object { $_ -cne '_RowId' })
        if ($cols.Count -eq 0) { continue }
        $stat = Get-MggLoadRange -Store $read -Table $name -LoadId $loadId
        $count = [int]$stat.N
        $lo = if ($count -gt 0) { [long]$stat.Lo } else { 1L }
        $hi = if ($count -gt 0) { [long]$stat.Hi } else { 0L }
        $keys = @()
        if ($Collector.Identity -and $Collector.Identity.Contains($name)) { $keys = @($Collector.Identity[$name]) }
        # The rows of a load sit next to each other in _RowId (one load writes at a time), so the store reads them as a range scan of the table
        # itself, already in order: no sort, nothing held in memory (Get-MggRowReader).
        $getRows = {
            $rs = Open-MggReadStore -Store $Store
            $Opened.Add($rs)
            $rd = Get-MggRowReader -Store $rs -Table $name -Columns $cols -LoadId $loadId -RowIdFrom $lo -RowIdTo $hi
            , [Mgg.RowStream]::new($rd.Reader, [IDisposable[]]@($rd.Command, $rs.Connection))      # the comma: hand over the enumeration itself, do not unroll it
        }.GetNewClosure()
        # WriteCsv: the rows of this load written as CSV lines (no header) to a TextWriter, by the fast row writer (Mgg.RowWriter.psm1); returns the
        # number of rows. The same bytes as writing each row of GetRows by hand with the csv publisher's rules; the csv publisher uses it.
        $rowWriter = Get-Command -Name Write-MggCsvRows -CommandType Function      # the closure below cannot see this module's private imports, a command object it can call
        $writeCsv = {
            param([Parameter(Mandatory)][IO.TextWriter]$Writer)
            $rs = Open-MggReadStore -Store $Store
            $Opened.Add($rs)
            $rd = Get-MggRowReader -Store $rs -Table $name -Columns $cols -LoadId $loadId -RowIdFrom $lo -RowIdTo $hi
            try { [long](& $rowWriter -Reader $rd.Reader -Writer $Writer -Format Publisher).Rows }
            finally { $rd.Dispose(); try { Close-MggStore -Store $rs } catch { } }
        }.GetNewClosure()
        $tables.Add(@{ name = $name; columns = [string[]]$cols; keys = [string[]]$keys; rowCount = $count; GetRows = $getRows; WriteCsv = $writeCsv })
    }
    @{
        settings = $Publisher.Settings; tenantName = $Publisher.TenantName; feed = $feed; shape = [string]$Collector.Shape; loadId = $loadId
        startedUtc = [string]$Load.StartedUtc; endedUtc = [string]$Load.EndedUtc
        mode = $(if ([string]$Collector.Shape -eq 'sweep') { 'replace' } else { 'changes' })
        tables = $tables.ToArray(); configDir = $Publisher.ConfigDir
    }
}

function Send-MggLoad {
    # Hands one complete load to the provider and records the outcome. $true = published. Never throws: a provider that fails is a Failed row
    # and one WARN line. No transaction is open while the provider runs; each bookkeeping write is its own short statement.
    param($Store, $Publisher, $Collector, $Load)
    $feed = [string]$Collector.Name
    $loadId = [long]$Load.LoadId
    $name = $Publisher.Name
    $log = $Publisher.Log
    $row = @(Get-MggPublish -Store $Store -LoadId $loadId)
    $attempts = if ($row.Count -gt 0 -and [string]$row[0].Provider -ceq $name) { [int]$row[0].Attempts } else { 0 }       # another provider starts again at 0
    Set-MggPublishPending -Store $Store -LoadId $loadId -Feed $feed -Provider $name -Attempts $attempts -NowUtc (Get-MggPublishUtc)

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $opened = [System.Collections.Generic.List[object]]::new()
    $context = $null
    try {
        $context = New-MggPublishContext -Store $Store -Publisher $Publisher -Collector $Collector -Load $Load -Opened $opened
        $out = @(& $Publisher.Publish -Context $context)
        $result = @($out | Where-Object { $_ -is [System.Collections.IDictionary] -and $_.Contains('rows') }) | Select-Object -Last 1
        if (-not $result) { throw 'Publish-MggLoad did not return a hashtable with the key rows (@{ rows = <number of rows written> })' }
        if ("$($result['rows'])" -notmatch '^\d+$') { throw "Publish-MggLoad returned rows = '$($result['rows'])': a whole number is expected" }
        $rows = [long]$result['rows']
        Set-MggPublishComplete -Store $Store -LoadId $loadId -Rows $rows -NowUtc (Get-MggPublishUtc)
        if ($log) { & $log 'INFO' ([ordered]@{ feed = $feed; load = $loadId; provider = $name; tables = (@($context.tables | ForEach-Object { $_.name }) -join ','); rows = $rows; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); result = 'Complete' }) }
        return $true
    }
    catch {
        $msg = Limit-MggPublishText $_.Exception.Message
        try { Set-MggPublishFailed -Store $Store -LoadId $loadId -ErrorText $msg -NowUtc (Get-MggPublishUtc) } catch { }
        if ($log) { & $log 'WARN' ([ordered]@{ feed = $feed; load = $loadId; provider = $name; attempt = ($attempts + 1); maxAttempts = $Publisher.MaxAttempts; seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); result = 'Failed'; error = $msg }) }
        return $false
    }
    finally {
        foreach ($s in $opened) { try { Close-MggStore -Store $s } catch { } }
    }
}

# ---------------------------------------------------------------- what is owed

function Get-MggPublishAge([string]$Utc) {
    # minutes since a stored UTC time; a large number when it is missing
    if (-not $Utc) { return [double]::MaxValue }
    $d = [datetime]::Parse($Utc, $script:Inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
    ([datetime]::UtcNow - $d).TotalMinutes
}

function Invoke-MggPublishFeed {
    # Publishes what is owed for one feed, oldest first, and records it. Never throws, never changes a load. Called at the start of a pass for every
    # feed in scope (retry; the first call for a feed also fixes the point from which a changes feed is owed) and again after each load of the feed.
    # -RetryAfterMinutes: a Failed publish is tried again only when its last attempt ended that long ago (0 = at once; a looping runner uses it
    # on its later passes so a target that is down is not tried once a minute).
    # sweep: only the newest complete load is ever published; older ones that are still owed become Superseded.
    # delta, visit: every complete load after the point the publisher was configured, in LoadId order, none skipped; a load that failed and may
    # still be retried holds back the loads after it.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)]$Publisher, [Parameter(Mandatory)]$Collector, [double]$RetryAfterMinutes = 0)
    $feed = [string]$Collector.Name
    $log = $Publisher.Log
    $max = [int]$Publisher.MaxAttempts
    try {
        if ([string]$Collector.Shape -eq 'sweep') {
            $latest = @(Get-MggLoadList -Store $Store -Feed $feed -Status 'Complete' -Limit 1)
            if ($latest.Count -eq 0) { return }
            $load = $latest[0]
            $older = Set-MggPublishSuperseded -Store $Store -Feed $feed -BeforeLoadId $load.LoadId -NowUtc (Get-MggPublishUtc)
            if ($older -gt 0 -and $log) { & $log 'INFO' ([ordered]@{ feed = $feed; load = $load.LoadId; provider = $Publisher.Name; result = 'Superseded'; loads = $older; reason = 'a newer complete load of the feed exists' }) }
            $row = @(Get-MggPublish -Store $Store -LoadId $load.LoadId)
            $owed = $true
            if ($row.Count -gt 0) {
                $r = $row[0]
                if ([string]$r.Status -eq 'Complete') { $owed = ([string]$r.Provider -cne $Publisher.Name) }            # another provider than the one that took it: it gets the current state
                elseif ([string]$r.Status -eq 'Superseded') { $owed = $false }
                elseif ([string]$r.Status -eq 'Failed') {
                    $owed = ([int]$r.Attempts -lt $max -or [string]$r.Provider -cne $Publisher.Name) -and ((Get-MggPublishAge ([string]$r.EndedUtc)) -ge $RetryAfterMinutes)
                }
            }
            if ($owed) { $null = Send-MggLoad -Store $Store -Publisher $Publisher -Collector $Collector -Load $load }
            return
        }

        # changes feeds. The point from which loads are owed: the newest load that existed when the publisher was first configured for the feed
        # (or last changed). Kept in Meta, 'Publish:From:<feed>' = '<load id>:<provider>'.
        $key = "Publish:From:$feed"
        $mark = [string](Get-MggMeta -Store $Store -Key $key)
        $from = 0L
        if ($mark -match '^(\d+):(.*)$' -and $Matches[2] -ceq $Publisher.Name) { $from = [long]$Matches[1] }
        else {
            $newest = @(Get-MggLoadList -Store $Store -Feed $feed -Limit 1)                 # the newest load of any status, 0 when the feed has none
            $from = if ($newest.Count -gt 0) { [long]$newest[0].LoadId } else { 0L }
            $null = Set-MggMeta -Store $Store -Key $key -Value "${from}:$($Publisher.Name)"
        }
        $owedLoads = @(Get-MggPublishOwedLoad -Store $Store -Feed $feed -AfterLoadId $from -AltStatus $(if ([string]$Collector.Shape -eq 'visit') { 'Partial' } else { 'Complete' }))
        foreach ($l in $owedLoads) {
            if ($null -eq $l.PLoad) {                                                       # owed from now on: visible as Pending (also when it has to wait), and the purge can see it
                Add-MggPublishPending -Store $Store -LoadId $l.LoadId -Feed $feed -Provider $Publisher.Name -NowUtc (Get-MggPublishUtc)
            }
        }
        foreach ($l in $owedLoads) {
            if ($null -ne $l.PLoad -and [string]$l.PStatus -eq 'Failed') {
                if ([int]$l.PAttempts -ge $max) { continue }                                # tried as often as allowed: left Failed, the loads after it go on
                if ((Get-MggPublishAge ([string]$l.PEnded)) -lt $RetryAfterMinutes) { break }
            }
            $ok = Send-MggLoad -Store $Store -Publisher $Publisher -Collector $Collector -Load $l
            if (-not $ok) {
                $after = @(Get-MggPublish -Store $Store -LoadId $l.LoadId)
                if ($after.Count -gt 0 -and [int]$after[0].Attempts -lt $max) { break }     # it may still be retried, so the next load waits for it
            }
        }
    }
    catch {
        if ($log) { & $log 'WARN' ([ordered]@{ feed = $feed; provider = $Publisher.Name; result = 'Failed'; error = (Limit-MggPublishText $_.Exception.Message) }) }
    }
}

function Invoke-MggPublishOwed {
    # The retry at the start of a pass: every collector in scope, oldest load first within a feed. Returns nothing.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)]$Publisher, [Parameter(Mandatory)][object[]]$Collectors, [double]$RetryAfterMinutes = 0)
    Use-MggStoreModule
    foreach ($c in $Collectors) {
        if (Test-MggPublishFeed -Publisher $Publisher -Feed ([string]$c.Name)) {
            Invoke-MggPublishFeed -Store $Store -Publisher $Publisher -Collector $c -RetryAfterMinutes $RetryAfterMinutes
        }
    }
}

Export-ModuleMember -Function 'Resolve-MggPublishConfig', 'Open-MggPublisher', 'Test-MggPublishFeed', 'Invoke-MggPublishFeed', 'Invoke-MggPublishOwed'
