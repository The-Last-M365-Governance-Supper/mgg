# Mgg.Basis.psm1 - what a figure rests on (docs\reports.md, "What a figure rests on").
# The report installer calls these after a pack is installed. They fill three small engine tables (src\sql\schema.sql):
#   Mgg_PackFeed  the feeds a pack reads, known without any load: the collector headers (tables:) crossed with the pack's landing-tables.txt
#   Mgg_ViewFeed  the feeds a report view rests on, DERIVED from the landing tables its definition reads, through the views and kept tables it reads (IsMain 1 main, 0 other, 2 evidence-only table of the pack)
#   Mgg_FeedWord  a feed in words (reports\engine\feed-words.txt)
# and nothing else: no load, no landing row and no clock is read. The kept table Mgg_ViewBasis (reports\home) turns them into one row per view with the state of the feeds.
Set-StrictMode -Off
Import-Module (Join-Path $PSScriptRoot 'Mgg.Runtime.psm1') -DisableNameChecking
$ErrorActionPreference = 'Stop'

function Get-MggCollectorTableFeed {
    # lower-case landing table -> the feed whose collector header declares it (tables:). Plain text read of the first lines of each collectors\*.ps1 (the header between <#mgg and #>).
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Dir)
    $map = @{}
    if (-not (Test-Path -LiteralPath $Dir -PathType Container)) { return $map }
    foreach ($f in Get-ChildItem -LiteralPath $Dir -Filter '*.ps1' -File | Sort-Object Name) {
        $name = $null; $tables = $null; $inHead = $false
        foreach ($line in [IO.File]::ReadLines($f.FullName)) {
            if (-not $inHead) { if ($line -match '^<#mgg') { $inHead = $true }; continue }
            if ($line -match '^#>') { break }
            if ($line -match '^name:\s*(\S+)\s*$') { $name = $Matches[1] }
            elseif ($line -match '^tables:\s*(.+?)\s*$') { $tables = $Matches[1] }
        }
        if (-not $name -or -not $tables) { continue }
        foreach ($t in ($tables -split ',')) { $t = $t.Trim(); if ($t -and -not $map.ContainsKey($t.ToLowerInvariant())) { $map[$t.ToLowerInvariant()] = $name } }
    }
    $map
}

function Read-MggBasisFile {
    # reports\<pack>\basis.txt: "* = <feed>" names the main feed of the pack; "<View> = <feed>" names the main feed of one view (where it cannot be derived). # starts a comment.
    # Returns @{ Main = <feed or ''>; Views = @{ <view lower case> = <feed> } }.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $r = @{ Main = ''; Views = @{} }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $r }
    $ln = 0
    foreach ($line in ([IO.File]::ReadAllText($Path) -split "\r?\n")) {
        $ln++; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
        if ($t -cnotmatch '^(\*|[A-Za-z][A-Za-z0-9_]*)\s*=\s*(\*|[a-z][a-z0-9-]*)$') { throw "${Path}: line $ln is not '<View> = <feed>' or '* = <feed>'" }
        if ($Matches[1] -eq '*') { if ($Matches[2] -eq '*') { throw "${Path}: line $ln - '* = *' says nothing" }; $r.Main = $Matches[2] } else { $r.Views[$Matches[1].ToLowerInvariant()] = $Matches[2] }
    }
    $r
}

function Read-MggFeedWordFile {
    # reports\engine\feed-words.txt: "<feed> = <Title> | <sentence when it was not read>" (the sentence is optional). Returns a list of @{ Feed; Title; Sentence }.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $out = [System.Collections.Generic.List[object]]::new()
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return , @() }
    $ln = 0
    foreach ($line in ([IO.File]::ReadAllText($Path) -split "\r?\n")) {
        $ln++; $t = $line.Trim(); if (-not $t -or $t.StartsWith('#')) { continue }
        if ($t -cnotmatch '^([a-z][a-z0-9-]*)\s*=\s*([^|]+?)\s*(?:\|\s*(.+?))?\s*$') { throw "${Path}: line $ln is not '<feed> = <Title> | <sentence>'" }
        $out.Add([pscustomobject]@{ Feed = $Matches[1]; Title = $Matches[2]; Sentence = [string]$Matches[3] })
    }
    , $out.ToArray()
}

function Update-MggPackFeed {
    # Mgg_PackFeed rows of one pack: every landing table of the pack that a collector header declares, with the feed. Role: main (the pack's main feed), evidence (all tables of the feed in this pack
    # are marked "# evidence-only") or other. Replaces the rows of the pack. Returns the number of rows.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Pack, [Parameter(Mandatory)]$Landing, [Parameter(Mandatory)][hashtable]$TableFeed, [string]$MainFeed)
    $rows = [System.Collections.Generic.List[object]]::new()
    $byFeed = @{}
    foreach ($d in @($Landing)) {
        $f = $TableFeed[([string]$d.Table).ToLowerInvariant()]
        if (-not $f) { continue }
        if (-not $byFeed.ContainsKey($f)) { $byFeed[$f] = [System.Collections.Generic.List[object]]::new() }
        $byFeed[$f].Add($d)
    }
    foreach ($f in $byFeed.Keys) {
        $allEv = (@($byFeed[$f] | Where-Object { -not $_.Evidence }).Count -eq 0)
        $role = if ($f -ceq $MainFeed) { 'main' } elseif ($allEv) { 'evidence' } else { 'other' }
        foreach ($d in $byFeed[$f]) { $rows.Add([pscustomobject]@{ Feed = $f; Table = ([string]$d.Table).ToLowerInvariant(); Role = $role }) }
    }
    $null = Set-MggBasis -Store $Store -Kind PackFeed -Pack $Pack -Rows @($rows)
    $rows.Count
}

function Get-MggSqlIdentifier {
    # the identifiers of a piece of SQL, lower case, without comments and string literals
    param([string]$Sql)
    $s = [regex]::Replace($Sql, '--[^\r\n]*', ' ')
    $s = [regex]::Replace($s, "'(?:[^']|'')*'", "''")
    $set = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($m in [regex]::Matches($s, '[A-Za-z_][A-Za-z0-9_]*')) { $null = $set.Add($m.Value.ToLowerInvariant()) }
    , $set
}

function Update-MggViewBasis {
    # Mgg_ViewFeed rows of one pack (replaced): for every view of the pack, the feeds it rests on and which one is the main feed.
    #   Feeds: the landing tables named in the view's definition and, through every view or kept table it names (not the engine's Mgg_ views), in theirs. A table that is evidence-only in this pack does not count.
    #   Evidence: an evidence-only table of the pack (landing-tables.txt '# evidence-only') is a feed the view uses where it can: a row with IsMain 2 (not the main feed, not a required one; Mgg_ViewFeedState
    #   says Role evidence and the basis of the view is at most partial while it was not read). A feed the view also rests on through a table that is not evidence-only is an ordinary row.
    #   Main feed: the declaration of the view (basis.txt) if there is one; else, when the view rests on the main feed of the pack, that; else, when it rests on one feed only, that feed; else none (ambiguous: reported).
    #   The declared main feed is always one of the feeds of its view. '<View> = *' declares that the view rests on several feeds and none is the main one (it is judged by how many of its feeds were read).
    # Returns @{ Views; Derived; Declared; Ambiguous = @(view names with several feeds and no main feed) }.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Pack, [Parameter(Mandatory)][string[]]$Views, [string[]]$KeptNames = @(), [string[]]$EvidenceTables = @(),
          [Parameter(Mandatory)][hashtable]$TableFeed, $Basis)
    $mainFeed = if ($Basis) { [string]$Basis.Main } else { '' }
    $decl = if ($Basis) { $Basis.Views } else { @{} }
    $defs = @{}
    foreach ($o in @(Get-MggTableList -Store $Store)) { $defs[([string]$o.Name).ToLowerInvariant()] = [string]$o.Definition }
    foreach ($k in $KeptNames) { $src = $defs[($k + '__src').ToLowerInvariant()]; if ($src) { $defs[$k.ToLowerInvariant()] = $src } }
    $evi = [System.Collections.Generic.HashSet[string]]::new([string[]]@($EvidenceTables | ForEach-Object { $_.ToLowerInvariant() }))
    $memo = @{}; $tok = @{}
    function Get-Feeds([string]$n, [System.Collections.Generic.HashSet[string]]$path) {
        if ($memo.ContainsKey($n)) { return $memo[$n] }
        $res = [System.Collections.Generic.HashSet[string]]::new()
        if (-not $path.Add($n)) { return $res }
        if (-not $tok.ContainsKey($n)) { $tok[$n] = Get-MggSqlIdentifier $defs[$n] }
        foreach ($t in $tok[$n]) {
            if ($t -eq $n -or $t -eq ($n + '__src')) { continue }
            if ($t.StartsWith('mgg_')) { continue }
            $base = if ($t.EndsWith('_current')) { $t.Substring(0, $t.Length - 8) } else { $t }
            # an evidence-only table is kept as 'e:<feed>' (the view uses it where it can; round 16, ask 57): the caller turns it into a row with IsMain 2 unless the view also rests on the feed for another table
            if ($TableFeed.ContainsKey($base)) { $null = $res.Add($(if ($evi.Contains($base)) { 'e:' + $TableFeed[$base] } else { $TableFeed[$base] })); continue }
            if ($defs.ContainsKey($t)) { foreach ($x in (Get-Feeds $t $path)) { $null = $res.Add($x) } }
        }
        $null = $path.Remove($n)
        $memo[$n] = $res
        $res
    }
    $rows = [System.Collections.Generic.List[object]]::new()
    $derived = 0; $declared = 0; $amb = [System.Collections.Generic.List[string]]::new()
    foreach ($v in $Views) {
        if ($v -match '^(?i)mgg_') { continue }
        $n = $v.ToLowerInvariant()
        $set = [System.Collections.Generic.HashSet[string]]::new(); $evSet = [System.Collections.Generic.HashSet[string]]::new()
        if ($defs.ContainsKey($n)) { foreach ($x in (Get-Feeds $n ([System.Collections.Generic.HashSet[string]]::new()))) { if ($x.StartsWith('e:')) { $null = $evSet.Add($x.Substring(2)) } else { $null = $set.Add($x) } } }
        foreach ($x in @($evSet)) { if ($set.Contains($x)) { $null = $evSet.Remove($x) } }
        $main = ''
        if ($decl.ContainsKey($n)) { $main = [string]$decl[$n]; $declared++; if ($main -eq '*') { $main = '' } else { $null = $set.Add($main) } }
        elseif ($set.Count -eq 0) { $main = '' }
        elseif ($mainFeed -and $set.Contains($mainFeed)) { $main = $mainFeed; $derived++ }
        elseif ($set.Count -eq 1) { $main = @($set)[0]; $derived++ }
        else { $amb.Add($v) }
        if ($set.Count -eq 0 -and $evSet.Count -eq 0) { $rows.Add([pscustomobject]@{ View = $v; Feed = ''; IsMain = 0 }) }
        else {
            foreach ($x in ($set | Sort-Object)) { $rows.Add([pscustomobject]@{ View = $v; Feed = $x; IsMain = [int]($x -ceq $main) }) }
            foreach ($x in ($evSet | Sort-Object)) { $rows.Add([pscustomobject]@{ View = $v; Feed = $x; IsMain = 2 }) }
        }
    }
    $null = Set-MggBasis -Store $Store -Kind ViewFeed -Pack $Pack -Rows @($rows)
    @{ Views = @($Views | Where-Object { $_ -notmatch '^(?i)mgg_' }).Count; Derived = $derived; Declared = $declared; Ambiguous = @($amb) }
}

function Update-MggFeedWord {
    # Mgg_FeedWord from the feed-words file (replaced as a whole).
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)]$Words)
    $null = Set-MggBasis -Store $Store -Kind FeedWord -Rows @($Words)
}

function Update-MggHomeBasis {
    # The views of the home pack read the open list of every pack (Mgg_Action, Mgg_Ownership): they rest on the main feed of every installed pack. No main feed of their own (a view that rests on no single feed
    # is judged by how many of its feeds were read). Called after every install, so the list follows the packs that are installed.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string[]]$Views)
    $null = Set-MggBasis -Store $Store -Kind HomeViewFeed -Views $Views
}
function Read-MggRuleFeedFile {
    # reports\<pack>\rule-feeds.txt: "<RULE>: <feed>, <feed>|<feed>" per line (the rule code as the pack's rule view spells it): a comma is AND, a bar is OR (two sources that can tell the same fact); # starts a comment.
    # Returns a list of @{ Rule; Clause; Feed; Soft } (Clause numbers the comma-separated parts of the line). A feed written "~feed" is soft (Soft 1): without a completed load the rule is Partial (findings still given), not Not collected.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $out = [System.Collections.Generic.List[object]]::new()
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return , @() }
    $ln = 0
    foreach ($line in ([IO.File]::ReadAllText($Path) -split "\r?\n")) {
        $ln++; $t = ($line -replace '#.*$', '').Trim(); if (-not $t) { continue }
        if ($t -cnotmatch '^([A-Za-z][A-Za-z0-9_-]*)\s*:\s*(~?[a-z][a-z0-9-]*(?:\s*[,|]\s*~?[a-z][a-z0-9-]*)*)$') { throw "${Path}: line $ln is not '<RULE>: <feed>, <feed>|<feed>'" }
        $rule = $Matches[1]; $ci = 0
        foreach ($part in ($Matches[2] -split ',')) { $ci++; foreach ($f in ($part -split '\|')) { $ft = $f.Trim(); $soft = $ft.StartsWith('~'); $out.Add([pscustomobject]@{ Rule = $rule; Clause = $ci; Feed = $ft.TrimStart('~'); Soft = [int]$soft }) } }
    }
    , $out.ToArray()
}

function Update-MggRuleFeed {
    # Mgg_RuleFeed rows of one pack (replaced). A feed that is not a feed of the pack is not refused here (an install with a partial collectors folder must still work; the rule then reads Not collected for ever):
    # tests\Test-LandingCoverage.ps1 checks the files.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Store, [Parameter(Mandatory)][string]$Pack, [Parameter(Mandatory)]$Rows)
    Set-MggBasis -Store $Store -Kind RuleFeed -Pack $Pack -Rows @($Rows)
}

Export-ModuleMember -Function 'Read-MggRuleFeedFile', 'Update-MggRuleFeed', 'Get-MggCollectorTableFeed', 'Read-MggBasisFile', 'Read-MggFeedWordFile', 'Update-MggPackFeed', 'Update-MggViewBasis', 'Update-MggFeedWord', 'Update-MggHomeBasis'
