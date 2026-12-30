<#
.SYNOPSIS
Builds demo\mgg-demo.db: a SQLite store full of INVENTED data (tenant contoso), with every report pack and the home pack installed.

.DESCRIPTION
For a stranger who clones the repository and has no tenant: point the Grafana data source at the file this script makes (grafana\README.md)
and every dashboard shows something, including the "needs attention" panels.

How it is built (all invented, nothing is read from a real store, no tenant call, no network):
  1. tools\lib\DemoCore.ps1 invents ONE world from a fixed seed (-Seed, default 20260101): a couple of thousand users and guests, a few hundred groups,
     sites, mailboxes, rooms, licences. The size follows -Scale (1.0 = about 2,500 people).
  2. one file per area (tools\lib\DemoIdentity.ps1, DemoGroups.ps1, DemoSites.ps1, DemoMailboxes.ps1, DemoApps.ps1, DemoCollab.ps1, DemoCopilot.ps1, DemoPowerBi.ps1, DemoEngine.ps1) lands that world into the landing tables
     through the engine itself (feeds registered from collectors\, loads, visit items), several loads over the last weeks so the history panels have a line.
     Faults are planted on purpose (a few percent of ownerless groups, expiring secrets, guests that never signed in...) so every "needs attention" panel has findings.
  3. every report pack and the home pack installed with src\Install-MggReport.ps1, then -RefreshKept (the kept results are built from the data).
Dates are relative to the moment you run it ("now"); names, ids and numbers come from the seed, so the same seed gives the same people on every run.

The output is one file, demo\mgg-demo.db (git-ignored: *.db). Nothing else is written outside $env:TEMP.

.EXAMPLE
pwsh -NoProfile -File tools\New-MggDemoStore.ps1
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -Output D:\demo\mgg-demo.db -Seed 7 -Scale 0.5
pwsh -NoProfile -File tools\New-MggDemoStore.ps1 -Data Sites -Report sites,retention -Output $env:TEMP\sites.db     one area only (for working on it)

-WriteConfig <path> also writes a config from config\mgg.example.json (contoso values, never a real tenant) with `database` set to the store and "demo": true, so
`src\Invoke-Mgg.ps1 -ConfigPath <path> -List` and `src\Start-MggConsole.ps1 -ConfigPath <path>` work on the demo store. "demo": true is how the engine knows the store
is invented, and the store itself carries a marker (Meta key DemoMarker) that does the same without the config: the console shows a banner and refuses to start collection, and the runner refuses to run a feed (exit 6). It refuses to overwrite an existing file unless -Force
is given (checked before anything is built), and prints the three commands to run next.

Output: a short summary (tables, rows, time, the planted faults in one line) and the Next commands. -ShowTables (or -Verbose) adds the progress lines and the rows of every table.

Exit: 0 built, 1 a step failed, 2 bad arguments or the SQLite driver missing (tools\Restore-Dependencies.ps1).
#>
[CmdletBinding()]
param(
    [string]$Output,
    [int]$Seed = 20260101,
    [double]$Scale = 1.0,
    [string]$DriverPath,
    [string[]]$Data = @('Identity', 'Subscriptions', 'Groups', 'Sites', 'Mailboxes', 'Apps', 'AppFeeds', 'Collab', 'Copilot', 'PowerBi', 'Engine'),     # the areas to land (tools\lib\Demo<Name>.ps1), in this order
    [string[]]$Report,                                                        # the packs to install; default: every pack, home last
    [string]$WriteConfig,                                                     # also write a demo config (contoso values) at this path, with database = the store
    [switch]$Force,                                                           # allow -WriteConfig to overwrite an existing file
    [ValidateSet('None', 'FullLatest', 'SingleLoad')][string]$ChangeCase = 'None',     # a store for the changes pages: FullLatest = the newest load of every feed is a full load, SingleLoad = every feed has one complete load only (the earlier ones are marked Abandoned), so the "cannot be compared yet" words and the empty change tables can be seen
    [string[]]$NeverAttempted,                                               # feeds made "never attempted": no Feed row, no Load rows, no landing rows (Set-MggDemoFeedState)
    [string[]]$FailedFeeds,                                                  # feeds made "attempted and failed": a Feed row, Failed loads only, no landing rows
    [string[]]$PartialFeeds,                                                 # feeds made "read in part": their Complete loads become Partial loads with rows, the landing rows stay (FeedsPartial 1, a rule that names the feed is Partial)
    [string[]]$TwoLoads,                                                     # feeds given an EARLIER complete load, a copy of the newest (not a baseline), so that a change list has two loads to compare: -TwoLoads spo-site-preservation-hold gives Retention_Change rows
    [switch]$ShowTables                                                       # also print the progress lines and the rows of every table (default: a short summary)
)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console      # console output in UTF-8 for this run (a path with non-Latin letters prints right on a legacy code page); one shared function
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
# pwsh -File passes -Report a,b as one string: split it
$NeverAttempted = @($NeverAttempted | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $FailedFeeds = @($FailedFeeds | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $PartialFeeds = @($PartialFeeds | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $TwoLoads = @($TwoLoads | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $Data = @($Data | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $Report = @($Report | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot
# The engine stamps every load (and the host list, the runner record) with this machine's name. A demo store must NEVER hold the real one, not even for a moment: a name that is
# written and later rewritten stays in the free pages of the file. So the stamp is overridden here, before the first write, for this process and the installers it starts.
$env:MGG_HOST_NAME = 'CONTOSO-GRID-1'
if ($Scale -lt 0.5 -and $Data -contains 'Groups') { Write-Error '-Scale below 0.5 is too small for the faults the Groups area plants (it needs enough security groups); use 0.5 or more, or leave Groups out of -Data' -ErrorAction Continue; exit 2 }
if (-not $Output) { $Output = Join-Path $root 'demo\mgg-demo.db' }
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll'))) { Write-Error "SQLite driver not found in $DriverPath (run tools\Restore-Dependencies.ps1)" -ErrorAction Continue; exit 2 }
$cfgOut = $null
if ($WriteConfig) {
    $cfgOut = [IO.Path]::GetFullPath($WriteConfig)
    if ((Test-Path -LiteralPath $cfgOut) -and -not $Force) { Write-Error "$cfgOut exists; use -Force to overwrite it, or another -WriteConfig path" -ErrorAction Continue; exit 2 }
}
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
. (Join-Path $PSScriptRoot 'lib\DemoCore.ps1')
$Output = [IO.Path]::GetFullPath($Output)
$detail = [bool]($ShowTables -or $VerbosePreference -eq 'Continue')
function Write-Detail([string]$Text) { if ($detail) { Write-Host $Text } }
function Invoke-DemoStep {
    # Runs one step of the build in a child pwsh (an installer run). On failure it says WHY: the exit code (decimal and hex) and the last 20 lines of both streams, stdout and stderr marked.
    # A child that dies before it could write anything with an exit code of the kind Windows gives a process that could not start (0xC000xxxx: out of desktop heap or memory on a loaded machine)
    # is run again, up to two more times: an installer run is safe to repeat (it drops and creates its own views and rebuilds its kept tables). Returns $true when the step succeeded.
    param([string]$Label, [string[]]$Arguments)
    for ($try = 1; $try -le 3; $try++) {
        $all = @(& pwsh @Arguments 2>&1)
        $code = $LASTEXITCODE
        if ($code -eq 0) { return $true }
        $lines = @($all | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { 'stderr: ' + $_.ToString() } else { 'stdout: ' + [string]$_ } } | Where-Object { $_.Trim() -notin 'stdout:', 'stderr:' })
        $startupDeath = ($lines.Count -eq 0 -and ($code -lt 0 -or $code -ge 3221225472))
        if ($startupDeath -and $try -lt 3) { Write-Host ("RETRY  {0}: the process ended with exit code {1} (0x{2}) and wrote nothing (it could not start; the machine is overloaded); run again ({3} of 3)" -f $Label, $code, ([uint32]([int64]$code -band 4294967295L)).ToString('X8'), ($try + 1)); continue }
        Write-Host ("FAILED {0}: exit code {1} (0x{2}); last 20 lines of stdout and stderr:" -f $Label, $code, ([uint32]([int64]$code -band 4294967295L)).ToString('X8'))
        if ($lines.Count -eq 0) { Write-Host '  (the process wrote nothing to either stream)' } else { foreach ($l in ($lines | Select-Object -Last 20)) { Write-Host "  $l" } }
        return $false
    }
    $false
}
$null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Output)
foreach ($x in '', '-wal', '-shm') { if (Test-Path -LiteralPath "$Output$x") { Remove-Item -LiteralPath "$Output$x" -Force } }

# 1 and 2. the world, and what each area lands of it
$sw = [Diagnostics.Stopwatch]::StartNew()
$s = Open-MggStore -Path $Output -DriverPath $DriverPath
try {
    $ctx = New-MggDemoContext -Store $s -Seed $Seed -Scale $Scale
    Demo-RegisterFeeds $ctx (Join-Path $root 'collectors')
    foreach ($name in $Data) {
        $f = Join-Path $PSScriptRoot "lib\Demo$name.ps1"
        if (-not (Test-Path -LiteralPath $f)) { Write-Error "no such area: $f" -ErrorAction Continue; exit 2 }
        . $f
        $n = & "Add-MggDemo$name" $ctx
        Write-Detail ('landed {0,-10} {1,9} rows  ({2:N0} s)' -f $name, $n, $sw.Elapsed.TotalSeconds)
    }
    # the engine stamps every load with the machine that started it: here that is the machine building the demo. A demo carries invented hosts only.
    $null = Invoke-MggNonQuery -Store $s -Sql 'UPDATE "Load" SET Host = CASE WHEN LoadId % 2 = 0 THEN ''CONTOSO-GRID-1'' ELSE ''CONTOSO-GRID-2'' END'
}
finally { Close-MggStore -Store $s }
# 2b. the demo marker, inside the store: the console and the runner treat the store as a demo whatever the config says. Nothing removes it; a real store is a new store.
$s = Open-MggStore -Path $Output -DriverPath $DriverPath
try { Set-MggDemoMarker -Store $s -Generator "New-MggDemoStore $((Get-MggProduct).Version)" } finally { Close-MggStore -Store $s }
# 2c. -ChangeCase: the loads of the change case (the same two edits as tests\Test-PackStatusTrio.ps1, R1), before the packs are installed
if ($ChangeCase -ne 'None') {
    $s = Open-MggStore -Path $Output -DriverPath $DriverPath
    try {
        $newest = 'SELECT MAX(LoadId) FROM "Load" WHERE Status = ''Complete'' GROUP BY Feed'
        if ($ChangeCase -eq 'SingleLoad') { $null = Invoke-MggNonQuery -Store $s -Sql ('UPDATE "Load" SET Status = ''Abandoned'' WHERE Status = ''Complete'' AND LoadId NOT IN (' + $newest + ')') }
        else { $null = Invoke-MggNonQuery -Store $s -Sql ('UPDATE "Load" SET IsBaseline = 1 WHERE LoadId IN (' + $newest + ')') }
    } finally { Close-MggStore -Store $s }
}
# 2d. -NeverAttempted and -FailedFeeds: the two cases the empty-source method never made, before the packs are installed (so the pack feed lists and the basis are made on the store as it stands)
if ($NeverAttempted.Count -gt 0 -or $FailedFeeds.Count -gt 0 -or $PartialFeeds.Count -gt 0 -or $TwoLoads.Count -gt 0) {
    $s = Open-MggStore -Path $Output -DriverPath $DriverPath
    try {
        foreach ($f in $NeverAttempted) { $n = Set-MggDemoFeedState -Store $s -Feed $f -State NeverAttempted; Write-Detail "feed $f made never attempted ($n landing rows removed)" }
        foreach ($f in $FailedFeeds) { $n = Set-MggDemoFeedState -Store $s -Feed $f -State Failed; Write-Detail "feed $f made failed ($n landing rows removed)" }
        foreach ($f in $PartialFeeds) { $null = Set-MggDemoFeedState -Store $s -Feed $f -State Partial; Write-Detail "feed $f made read in part (its loads are Partial loads with rows)" }
        foreach ($f in $TwoLoads) { $n = Add-MggDemoEarlierLoad -Store $s -Feed $f; Write-Detail "feed $f has an earlier complete load ($n rows copied; the newest is not a baseline)" }
    } finally { Close-MggStore -Store $s }
}
# 3. install every pack, then the kept results
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
try {
    $cfg = Join-Path $tmp 'mgg.json'
    @{ tenantName = 'contoso'; database = $Output; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $installer = Join-Path $root 'src\Install-MggReport.ps1'
    $packs = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'views.sql') } | ForEach-Object Name)
    if ($Report.Count) { $packs = @($packs | Where-Object { $_ -in $Report }) }
    $packs = @($packs | Where-Object { $_ -ne 'home' }) + @($packs | Where-Object { $_ -eq 'home' })   # home last: it joins the others
    $bad = 0
    foreach ($p in $packs) {
        Write-Detail "install $p ..."
        if (-not (Invoke-DemoStep "install $p" @('-NoProfile', '-File', $installer, '-ConfigPath', $cfg, '-Report', $p))) { $bad++ }
    }
    # the views of the notification definitions (notify\views.sql), so that Send-MggNotification works on the demo out of the box
    $nv = Join-Path $root 'notify\views.sql'
    if (Test-Path -LiteralPath $nv) {
        if (-not (Invoke-DemoStep 'install notify views' @('-NoProfile', '-File', $installer, '-ConfigPath', $cfg, '-File', $nv))) { $bad++ }
    }
    foreach ($p in ($packs | Where-Object { (Test-Path -LiteralPath (Join-Path $root "reports\$_\kept.txt")) -and @(Get-Content -LiteralPath (Join-Path $root "reports\$_\kept.txt") | Where-Object { $_ -match '^\s*\w+\s*:' }).Count -gt 0 })) {
        if (-not (Invoke-DemoStep "refresh kept $p" @('-NoProfile', '-File', $installer, '-ConfigPath', $cfg, '-Report', $p, '-RefreshKept'))) { $bad++ }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

# 3a. the findings loop (docs\reports.md, "The findings loop"): weeks of history, closed and reopened findings, two exceptions, one rule in observe mode, one pack with stale data.
#     One block, one function (tools\lib\DemoFindingLoop.ps1), after everything above.
#     A partial build runs it on the packs that are installed: without the groups pack no rule is put in observe mode and the summary says so (tests\Test-DemoSubset.ps1 D1).
$flNote = ''
$RunFindingLoop = ($bad -eq 0)
if ($bad -eq 0 -and $RunFindingLoop) {
    Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
    . (Join-Path $PSScriptRoot 'lib\DemoFindingLoop.ps1')
    $s = Open-MggStore -Path $Output -DriverPath $DriverPath
    try { $fl = Add-MggDemoFindingLoop -Store $s; Write-Detail ('findings loop: {0} packs, {1} findings ({2} closed, {3} reopened), {4} exceptions, observe {5}, stale: {6}' -f $fl.Packs, $fl.Findings, $fl.Closed, $fl.Reopened, $fl.Exceptions, $fl.Observed, $fl.Stale); if ($fl.Note) { $script:flNote = [string]$fl.Note; Write-Host "findings loop: $($fl.Note)" } }
    catch { $bad++; Write-Host "FAILED findings loop: $($_.Exception.Message)" }
    finally { Close-MggStore -Store $s }
}

# 3a2. the kept pack status, status and verdict carry the data age of the moment they were built; the findings loop above planted the stale feed after that, so the kept results of every pack are built again
#      now, and the About tile and the topic data-age agree on the demo (Mgg_PackFreshness is read live; the kept tables are what the pages read).
if ($bad -eq 0 -and $RunFindingLoop) {
    $tmp2 = Join-Path ([IO.Path]::GetTempPath()) ('mgg-demo-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $null = New-Item -ItemType Directory -Force -Path $tmp2
    try {
        $cfg2 = Join-Path $tmp2 'mgg.json'
        @{ tenantName = 'contoso'; database = $Output; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp2 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg2 -Encoding utf8
        foreach ($p in ($packs | Where-Object { (Test-Path -LiteralPath (Join-Path $root "reports\$_\kept.txt")) -and @(Get-Content -LiteralPath (Join-Path $root "reports\$_\kept.txt") | Where-Object { $_ -match '^\s*\w+\s*:' }).Count -gt 0 -or $_ -in 'service', 'powerbi', 'retention', 'rooms', 'sites' })) {
            if (-not (Invoke-DemoStep "refresh kept $p after the findings loop" @('-NoProfile', '-File', $installer, '-ConfigPath', $cfg2, '-Report', $p, '-RefreshKept'))) { $bad++ }
        }
    }
    finally { Remove-Item -LiteralPath $tmp2 -Recurse -Force -ErrorAction SilentlyContinue }
}
# 3b. leave no free page behind: whatever was written and later replaced (the loads were first stamped, then re-stamped CONTOSO-GRID-n below) is rebuilt away.
#     The WAL is folded into the file first and the file is rebuilt (VACUUM), then folded again, so the store is one file with nothing but its live pages.
# A failure here is labelled like every other step ("FAILED checkpoint and vacuum: <why>"), counted in $bad (exit 1) and the summary below is still printed (Invoke-DemoCompact, tools\lib\DemoCore.ps1).
if (-not (Invoke-DemoCompact -Path $Output -DriverPath $DriverPath)) { $bad++ }
# 4. a summary: tables and rows (the rows of every table only with -ShowTables or -Verbose)
$s = Open-MggStore -Path $Output -DriverPath $DriverPath -ReadOnly
$tableCount = 0; $rowTotal = 0
try {
    $names = @(Invoke-MggQuery -Store $s -Sql "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name" | ForEach-Object name)
    foreach ($n in $names) {
        $c = @(Invoke-MggQuery -Store $s -Sql ('SELECT COUNT(*) AS c FROM "' + $n + '"'))[0].c
        if ($c -gt 0) { $tableCount++; $rowTotal += $c; Write-Detail ('{0,-40} {1,8}' -f $n, $c) }
    }
    # feeds registered (from the collector headers) that the demo never ran: no Load row, and not a visit feed waiting for its item list (the console calls those "Not collected")
    $neverRan = [int]@(Invoke-MggQuery -Store $s -Sql "SELECT COUNT(*) AS c FROM Feed f WHERE NOT EXISTS (SELECT 1 FROM ""Load"" l WHERE l.Feed = f.Name) AND NOT (f.Shape = 'visit' AND NOT EXISTS (SELECT 1 FROM VisitItem v WHERE v.Feed = f.Name))")[0].c
}
finally { Close-MggStore -Store $s }
Write-Host "demo store: $Output"
Write-Host ('{0} tables with rows, {1:N0} rows, built in {2:N0} s' -f $tableCount, $rowTotal, $sw.Elapsed.TotalSeconds)
Write-Host ('the findings loop: history of weeks, closed and reopened findings, two exceptions (one ends soon, one has ended)' + $(if ($flNote) { '' } else { ', one rule in observe mode' }) + ', one pack with stale data')
Write-Host 'planted faults (on purpose): ownerless groups, expiring secrets, guests never signed in, weak authentication, near-quota mailboxes, open sharing, items published to the web and links shared with the organisation (owners disabled, gone or guests), workspaces with no active owner, one failing, one late and one switched-off feed, parked visit items'
if ($neverRan -gt 0) { Write-Host ("not collected: {0} feeds were never run in this demo (the demo plants no data for them); the console shows them as ""Not collected"", a neutral state, not as failures" -f $neverRan) }
if ($cfgOut -and $bad -eq 0) {
    $c = [IO.File]::ReadAllText((Join-Path $root 'config\mgg.example.json')) | ConvertFrom-Json -AsHashtable -Depth 50
    $c['database'] = $Output
    $c['notify'] = @{ maxMailsPerRun = 500 }      # the demo has hundreds of owners; the cap limits a delivery only and nothing is delivered from a demo store: the mails are files in the outbox, built whatever their number
    $c['demo'] = $true                  # the engine knows this is a demo store: the console refuses to start collection, the runner refuses to run a feed
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cfgOut)
    [IO.File]::WriteAllText($cfgOut, ($c | ConvertTo-Json -Depth 50), [Text.UTF8Encoding]::new($false))
    Write-Host "demo config: $cfgOut (contoso values; database = the demo store; demo = true, so nothing is collected with it)"
    Write-Host 'Next:'
    Write-Host "  pwsh -NoProfile -File src\Invoke-Mgg.ps1 -ConfigPath `"$cfgOut`" -List"
    Write-Host "  pwsh -NoProfile -File src\Start-MggConsole.ps1 -ConfigPath `"$cfgOut`""
    Write-Host "  pwsh -NoProfile -File src\Send-MggNotification.ps1 -ConfigPath `"$cfgOut`" -Name my-actions -WhatIf      # then without -WhatIf: the mails are built as files in the outbox next to the config; nothing is ever sent from a demo store"
}
exit ([int]($bad -gt 0))





