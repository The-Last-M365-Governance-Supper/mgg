<#
.SYNOPSIS  Writes docs\feeds.md: one page that says, for every feed, what it collects, from where, why, which permission it needs, what it saves, how often, and what has run where.
.DESCRIPTION
           Everything comes from files: the mgg header comment of each collectors\*.ps1 (read with Read-MggCollectorFile), reports\<pack>\landing-tables.txt (which pack reads which table),
           docs\status.md (what ran on a tenant) and the folder docs\collectors (which feed has a detailed page). Nothing is typed into the output by hand.
           Source of a feed: the header's `source:` line; a header-only collector has none and its `uri:` is used. A feed with neither is an error, not a guess.
           Run it after any change to a collector header, a landing-tables.txt or docs\status.md; tests\Test-FeedCatalogue.ps1 fails when docs\feeds.md is out of date.
READS:     collectors\*.ps1, reports\*\landing-tables.txt, docs\status.md, docs\collectors\*.md (names only), src\lib\Mgg.Collector.psm1. No store, no network.
WRITES:    docs\feeds.md (or -OutFile), UTF-8 without BOM, LF line ends. Nothing else.
.EXAMPLE   pwsh -NoProfile -File tools\New-MggFeedCatalogue.ps1
.EXAMPLE   pwsh -NoProfile -File tools\New-MggFeedCatalogue.ps1 -Root C:\copy\of\the\repository -OutFile C:\temp\feeds.md
#>
[CmdletBinding()]
param([string]$Root, [string]$OutFile)
# START-UP CHECK (identical in every entry script, enforced by tests\Test-PowerShellVersion.ps1): first statement after param, in syntax Windows PowerShell 5.1 can parse; the number is MinimumPowerShell in src\lib\Mgg.Version.psd1
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$here = Split-Path -Parent $PSScriptRoot
if (-not $Root) { $Root = $here }
if (-not $OutFile) { $OutFile = Join-Path $Root 'docs\feeds.md' }
Import-Module (Join-Path $here 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$connectorName = @{ graph = 'Microsoft Graph'; spo = 'SharePoint Online'; exo = 'Exchange Online'; powerbi = 'Power BI' }

function Get-CadenceText([int]$m) {
    if ($m -eq 1440) { return 'daily' }
    if ($m -eq 10080) { return 'weekly' }
    if ($m % 1440 -eq 0) { return "every $($m / 1440) days" }
    if ($m % 60 -eq 0) { return "every $($m / 60) hours" }
    "every $m minutes"
}

# ---- the feeds
$feeds = @(Get-ChildItem -LiteralPath (Join-Path $Root 'collectors') -Filter '*.ps1' | Sort-Object Name | ForEach-Object { Read-MggCollectorFile -Path $_.FullName })

# ---- which pack reads which table (landing-tables.txt: "<Table>: <columns>")
$packsOfTable = @{}
$packSql = @{}
foreach ($d in Get-ChildItem -LiteralPath (Join-Path $Root 'reports') -Directory | Sort-Object Name) {
    $packSql[$d.Name] = (@(Get-ChildItem -LiteralPath $d.FullName -Recurse -Include '*.sql' -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n")
    $f = Join-Path $d.FullName 'landing-tables.txt'
    if (-not (Test-Path -LiteralPath $f)) { continue }
    foreach ($line in [IO.File]::ReadAllLines($f)) {
        if ($line -match '^\s*([A-Za-z][A-Za-z0-9_]*)\s*:') {
            $k = $Matches[1].ToLowerInvariant()
            # a table the file declares counts as read only when a query of the pack names it (a declared placeholder that no view reads yet is not a reader)
            if (-not ($packSql[$d.Name] -match ('(?i)\b' + [regex]::Escape($Matches[1]) + '(_Current)?\b'))) { continue }
            if (-not $packsOfTable.ContainsKey($k)) { $packsOfTable[$k] = [System.Collections.Generic.SortedSet[string]]::new() }
            $null = $packsOfTable[$k].Add($d.Name)
        }
    }
}

# ---- status: docs\status.md, rows "| `feed` | area | tables | status |"
$status = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $Root 'docs\status.md'))) {
    if ($line -match '^\|\s*`([a-z][a-z0-9-]*)`\s*\|.*\|\s*(Ran on a tenant|Preview: offline tests only)(?: \([^)]*\))?\s*\|\s*$') { $status[$Matches[1]] = $Matches[2] }
}

# ---- which feed writes which table (for "the item list comes from")
$feedOfTable = @{}
foreach ($c in $feeds) { foreach ($t in $c.Tables) { $feedOfTable[$t.ToLowerInvariant()] = $c.Name } }

$page = (Join-Path $Root 'docs\collectors')
$sb = [System.Text.StringBuilder]::new()
function Add([string]$s = '') { $null = $sb.Append($s).Append("`n") }

foreach ($c in $feeds) {
    if (-not $c.Purpose) { throw "$($c.Name): no purpose: line in the header" }
    if (-not $c.Source -and -not $c.Uri) { throw "$($c.Name): neither source: nor uri: in the header" }
    if (-not $status.ContainsKey($c.Name)) { throw "$($c.Name): not in docs\status.md" }
}

Add '# What every feed collects, and why'
Add
Add "This page is written by ``tools\New-MggFeedCatalogue.ps1`` from the header of each collector, the packs' ``landing-tables.txt`` and [status.md](status.md). Do not edit it by hand: change the header and run the tool again. ``tests\Test-FeedCatalogue.ps1`` fails when the page is out of date."
Add
Add "There are $($feeds.Count) feeds. Every feed only reads: Microsoft Graph and SharePoint calls are GET (one named read-only POST for room free/busy), Exchange calls are ``Get-*`` cmdlets. The collector page of a feed, where there is one, is linked from its name; the shared behaviour is in [collectors/README.md](collectors/README.md)."
Add
Add '## What to grant: every permission in one table'
Add
Add 'The permission text is the one in the collector header, word for word. Several feeds can share one text. Grant only what the feeds you switch on need: the set-up of the console switches off a feed that no chosen report pack reads.'
Add
Add '| Permission (as declared) | Feeds that need it |'
Add '|---|---|'
$byPerm = [ordered]@{}
foreach ($c in ($feeds | Sort-Object { $connectorName[$_.Connector] }, { $_.Permissions }, Name)) {
    $p = [string]$c.Permissions
    if (-not $p) { $p = '(none declared)' }
    if (-not $byPerm.Contains($p)) { $byPerm[$p] = [System.Collections.Generic.List[string]]::new() }
    $byPerm[$p].Add($c.Name)
}
foreach ($p in $byPerm.Keys) { Add ("| " + $p.Replace('|', '\|') + " | " + (($byPerm[$p] | ForEach-Object { "``$_``" }) -join ', ') + " |") }
Add
Add '## How to read an entry'
Add
Add '- **Why** says what question the data answers.'
Add '- **Shape**: a sweep reads a whole list and replaces the table at the next complete load; a visit makes one call per item of a list another feed landed; a delta reads everything once and then only what changed.'
Add '- **Completeness** is the kind the header declares: a list is what exists and is read whole or not at all, a loop is one more read per item, rolling is a delta that grows. **Shrink limit** is what the runner does with a list that comes back much shorter than the last complete load: it holds the load (see [completeness.md](completeness.md)).'
Add '- **Default**: every feed is on when it is registered, except a feed whose description starts "OPTIONAL, OFF BY DEFAULT": that one does nothing until `enabled` is set in the config. The set-up of the console leaves on only the feeds that a chosen pack reads.'
Add '- **Read by** lists the report packs whose `landing-tables.txt` names a table of the feed and whose queries (`*.sql` of the pack) read it. "No shipped report reads it yet" means the data is collected and can be exported, but no pack uses it.'
Add '- **Status** is the one of [status.md](status.md): "Ran on a tenant" means at least one read-only run on a Microsoft 365 tenant; "Tested offline only" means recorded or faked answers only.'
Add
Add '## The feeds'

foreach ($c in $feeds) {
    $n = $c.Name
    $title = if (Test-Path -LiteralPath (Join-Path $page "$n.md")) { "[``$n``](collectors/$n.md)" } else { "``$n``" }
    $conn = $connectorName[$c.Connector]; if (-not $conn) { $conn = $c.Connector }
    $from = if ($c.Source) { $c.Source } else { "$conn, GET $($c.Uri)" }
    $shape = "$($c.Shape), $(Get-CadenceText $c.CadenceMinutes)"
    if ($c.Uri) { $shape += ', header-only' }
    if ($c.Keys) {
        if ($c.KeysSpec) {
            $kt = [string]$c.KeysSpec.Table; $kb = $kt -replace '_Current$', ''
            $kf = $feedOfTable[$kb.ToLowerInvariant()]
            $shape += "; the items are the $($c.KeysSpec.Column) values of ``$kt``" + $(if ($kf) { " (feed ``$kf``)" } else { '' })
        }
        else { $shape += '; the items come from a query on the store' }
    }
    $packs = [System.Collections.Generic.SortedSet[string]]::new()
    foreach ($t in $c.Tables) { if ($packsOfTable.ContainsKey($t.ToLowerInvariant())) { foreach ($p in $packsOfTable[$t.ToLowerInvariant()]) { $null = $packs.Add($p) } } }
    $read = if ($packs.Count -gt 0) { ($packs | ForEach-Object { "``$_``" }) -join ', ' } else { 'no shipped report reads it yet' }
    $offByDefault = [string]$c.Description -cmatch '^OPTIONAL, OFF BY DEFAULT'
    $default = if ($offByDefault) { "off: nothing is collected until ``enabled`` is true under collectors.$n in the config" } elseif ($packs.Count -gt 0) { 'on; set-up leaves it on when a chosen pack reads it' } else { 'on; set-up switches it off, because no pack reads it' }
    $st = if ($status[$n] -eq 'Ran on a tenant') { 'ran on a tenant' } else { 'tested offline only' }
    $kind = switch ($c.Completeness) { 'list' { 'list (whole or nothing)' } 'loop' { 'loop (one read per item)' } 'rolling' { 'rolling (a delta that grows)' } default { [string]$c.Completeness } }
    $limit = if ($c.Completeness -cne 'list' -or $c.Shape -cne 'sweep') { 'not looked at' }
             elseif ($null -ne $c.ShrinkMinPercent -and $c.ShrinkMinPercent -eq 0) { 'off (0 percent)' }
             else {
                 $pc = if ($null -ne $c.ShrinkMinPercent) { $c.ShrinkMinPercent } else { 50 }
                 $rw = if ($null -ne $c.ShrinkMinRows) { $c.ShrinkMinRows } else { 20 }
                 $t = "held when under $($pc.ToString([Globalization.CultureInfo]::InvariantCulture)) percent of the previous rows, if that had at least $rw"
                 if ($null -eq $c.ShrinkMinPercent -and $null -eq $c.ShrinkMinRows) { $t += ' (engine default)' } else { $t += ' (set in the header)' }
                 $t
             }
    $perm = if ($c.Permissions) { $c.Permissions } else { '(none declared)' }

    Add
    Add "### $title"
    Add
    Add "- **Why:** $($c.Purpose)"
    Add "- **Collects:** $($c.Description)"
    Add "- **From:** $from"
    Add "- **Permission:** $perm"
    $saves = ($c.Tables | ForEach-Object { ([char]96 + $_ + [char]96) }) -join ', '
    Add "- **Saves:** $saves"
    Add "- **Shape and cadence:** $shape"
    Add "- **Completeness:** $kind"
    Add "- **Shrink limit:** $limit"
    Add "- **Default:** $default"
    Add "- **Read by:** $read"
    Add "- **Status:** $st"
}

$dir = Split-Path -Parent $OutFile
if ($dir -and -not (Test-Path -LiteralPath $dir)) { $null = New-Item -ItemType Directory -Force -Path $dir }
[IO.File]::WriteAllText($OutFile, $sb.ToString(), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "wrote $OutFile ($($feeds.Count) feeds)"
