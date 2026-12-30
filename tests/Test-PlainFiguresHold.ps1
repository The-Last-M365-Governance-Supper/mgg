<#
.SYNOPSIS  What a generated page shows when one feed of its pack is missing: a PLAIN figure never moves (gate one, FAILS), what each visual says matches the expected file (gate two, under-marking FAILS, over-marking is a warning count),
           and the same question asked of the hand-made pages that remain (report only, never fails).
.DESCRIPTION
THE QUESTION (gate one). A feed of a pack is made "never attempted", then "failed" (Set-MggDemoFeedState on a copy of the demo store, the kept results rebuilt: Update-MggKeptResults -Force). Every visual of the pack's generated
dashboards is run on that store and on the full store, every filter on All. A visual that still shows a PLAIN figure (no mark, not words) must show the SAME value as on the full store: if it does not, it rests on that feed and
under-marks (it says nothing about a missing source). A marked figure ("partial" at the start of a tile title, "partly collected" at the end of a table or chart title) may differ; words always pass.
A visual is found by the uid of its dashboard and the id in its panel description, "[<id>] Source:", never by its title or panel id. What is plain, marked and words is written in tests\PageFigures.ps1 (the rule of the hand-over).
Left out because they are status by design and move with the feed whatever the page says: verdict strips (Kind Verdict, ids ending .0), the About page (<pack>-data-age), visuals the definition marks Basis = 'off', tables over
Mgg_RuleState and Room_TrendState. The count of visuals left out is printed.
CONTROL: a dashboard planted for the run (three visuals over the Load table of the first feed: a plain figure that moves, a marked figure that moves, words) goes through the same functions; the plain one must be caught, the other two not.
GATE TWO. tests\pages\<pack>.expected.psd1 says, per visual, per feed the visual rests on and per state (never, failed), what the page says: figure, figure-partial or words. The page is read on the same stores. A page that says LESS than expected
(a figure where words or a mark were expected) FAILS; one that says more is over-marking and is counted as a warning. An entry that names a visual the pages do not have is stale and FAILS.
REPORT ONLY. The same question for every pack that still has hand-made pages (reports\<pack>\grafana, engine and home included): the count and the list of plain figures that moved, one line per visual. Hand-made visuals carry no id:
they are matched by uid, title, type and their number among equals. Never a failure.
RUNTIME. About 4 stores a minute with 6 workers on a 16-core machine for the five packs, licences and the hand-made pages together; the demo store build is about 8 minutes (scale 1.0) or 4 (scale 0.5). -Packs limits the generated packs
(and skips the report-only part unless -HandMade Report is given); -HandNames limits the report-only part to the named hand-made packs; -Workers sets the number of parallel child processes (tests\PageFingerprint.ps1).
READS:  reports\<pack>\<pack>.pages.psd1, reports\<pack>\grafana-generated\*.json, reports\<pack>\grafana\*.json, tests\pages\<pack>.expected.psd1, tools\New-MggDemoStore.ps1 (a demo store, invented data, in a temp folder, or -DemoDb).
WRITES: temporary files only (stores, results), removed at the end (-KeepTemp keeps them). No network, no tenant. Exit code = number of failed checks.
#>
# mgg-test-timeout-minutes: 60
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb, [string[]]$Packs, [string[]]$HandNames, [int]$Workers = 6, [ValidateSet('Report', 'Skip')][string]$HandMade, [double]$Scale = 0.5, [string]$ReportPath, [switch]$KeepTemp)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
# a list given to pwsh -File arrives as one text with commas
$Packs = @($Packs | ForEach-Object { $_ -split ',' } | Where-Object { $_ }); $HandNames = @($HandNames | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if (-not $HandMade) { $HandMade = $(if ($Packs) { 'Skip' } else { 'Report' }) }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
foreach ($f in 'PageDefTheme', 'PageDefSqlite', 'PageDefValidate') { . (Join-Path $root "tools\lib\$f.ps1") }
. (Join-Path $PSScriptRoot 'PageFigures.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$pwsh = (Get-Process -Id $PID).Path
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-plain-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
$t0 = Get-Date
function Rows([string]$Db, [string]$Sql) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $st -Sql $Sql) } finally { Close-MggStore -Store $st } }
function Read-Records([string]$Path) { if (-not (Test-Path -LiteralPath $Path)) { return @() }; $j = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -Depth 20; @($j) }
function Quote([string]$s) { '"' + $s.Replace('"', '\"') + '"' }

try {
    # ---------------------------------------------------------------- the demo store
    if (-not $DemoDb) {
        $DemoDb = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DemoDb)
        $o = & $pwsh -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale $Scale -DriverPath $DriverPath 2>&1 | Out-String
        Check 'G0 a demo store is built' ((Test-Path -LiteralPath $DemoDb) -and $LASTEXITCODE -eq 0) $o
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $DemoDb -Destination $base
    $work = Join-Path $tmp 'work'; $null = New-Item -ItemType Directory -Force -Path $work

    # ---------------------------------------------------------------- the packs
    $reports = Join-Path $root 'reports'
    $genPacks = @(Get-ChildItem -LiteralPath $reports -Directory | Where-Object { @(Get-ChildItem -LiteralPath (Join-Path $_.FullName 'grafana-generated') -Filter *.json -File -ErrorAction SilentlyContinue).Count } | ForEach-Object Name | Sort-Object)
    if ($Packs) { $genPacks = @($genPacks | Where-Object { $_ -in $Packs }) }
    $handPacks = @(); if ($HandMade -eq 'Report') { $handPacks = @(Get-ChildItem -LiteralPath $reports -Directory | Where-Object { @(Get-ChildItem -LiteralPath (Join-Path $_.FullName 'grafana') -Filter *.json -File -ErrorAction SilentlyContinue).Count } | ForEach-Object Name | Sort-Object) }
    if ($HandNames) { $handPacks = @($handPacks | Where-Object { $_ -in $HandNames }) }
    Check "G1 generated packs found ($($genPacks -join ', '))" ($genPacks.Count -ge 1)
    $declared = @{}; foreach ($r in (Rows $base 'SELECT DISTINCT Pack, Feed FROM Mgg_PackFeed WHERE Feed IS NOT NULL')) { if (-not $declared.ContainsKey([string]$r.Pack)) { $declared[[string]$r.Pack] = @() }; $declared[[string]$r.Pack] += [string]$r.Feed }
    $allFeeds = @($declared.Values | ForEach-Object { $_ } | Sort-Object -Unique)
    $info = @{}; $files = @{}       # pack -> definition, expected entries, dashboards
    foreach ($p in $genPacks) {
        $gd = Get-PfDefinition $root $p
        $exp = @(); $ef = Join-Path $PSScriptRoot "pages\$p.expected.psd1"
        if (Test-Path -LiteralPath $ef) { $exp = @((Import-PowerShellDataFile -LiteralPath $ef -SkipLimitCheck).Entries) }
        $gen = @(Get-ChildItem -LiteralPath (Join-Path $reports "$p\grafana-generated") -Filter *.json -File | Sort-Object Name)
        $feeds = @(@($declared[$p]) + @($exp | ForEach-Object { [string]$_.Feed }) | Where-Object { $_ } | Sort-Object -Unique)
        $info[$p] = @{ Def = $gd; Expected = $exp; Feeds = $feeds; DeclaredOnly = @($declared[$p] | Sort-Object -Unique); Files = $gen }
    }
    foreach ($p in $handPacks) {
        $hf = @(Get-ChildItem -LiteralPath (Join-Path $reports "$p\grafana") -Filter *.json -File | Sort-Object Name)
        $feeds = @($declared[$p] | Where-Object { $_ }); if (-not $feeds.Count) { $feeds = $allFeeds }       # engine and home read every pack: every feed
        $info["hand:$p"] = @{ Files = $hf; Feeds = @($feeds | Sort-Object -Unique) }
    }
    # ---------------------------------------------------------------- the planted control (a dashboard of three visuals over the Load table of the first feed of the first pack)
    $ctlFeed = $info[$genPacks[0]].Feeds[0]
    $q = "SELECT COUNT(*) AS Value FROM ""Load"" WHERE Feed = '$ctlFeed' AND Status = 'Complete'"
    function PlantPanel([string]$Id, [string]$Title, [string]$Sql) { [ordered]@{ type = 'stat'; title = $Title; description = "[$Id] Source: planted"; targets = @([ordered]@{ rawQueryText = $Sql; queryType = 'table' }) } }
    $planted = [ordered]@{ uid = 'mggplant_control'; title = 'Planted control'; templating = [ordered]@{ list = @() }
        panels = @((PlantPanel 'ZZ.1' 'Plain and moving' $q), (PlantPanel 'ZZ.2' 'partial · Marked and moving' $q), (PlantPanel 'ZZ.3' 'Words' "SELECT 'Not collected' AS Value")) }
    $plantFile = Join-Path $work 'plant\mggplant_control.json'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $plantFile)
    [IO.File]::WriteAllText($plantFile, ($planted | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))

    # ---------------------------------------------------------------- the tasks: the full store, then one store per feed and state
    $keptPacks = @(Get-ChildItem -LiteralPath $reports -Directory | Where-Object { (Test-Path -LiteralPath (Join-Path $_.FullName 'kept.txt')) -and @(Get-Content -LiteralPath (Join-Path $_.FullName 'kept.txt') | Where-Object { $_ -match '^\s*\w+\s*:' }).Count -gt 0 } | ForEach-Object Name)
    $rebuildGen = @('identity', 'powerbi', 'service', 'mailboxes', 'rooms', 'licences', 'home') | Where-Object { $_ -in $keptPacks }
    $tasks = [System.Collections.Generic.List[object]]::new()
    $allDash = @(foreach ($p in $genPacks) { $info[$p].Files.FullName }) + @(foreach ($p in $handPacks) { $info["hand:$p"].Files.FullName }) + @($plantFile)
    $tasks.Add(@{ Key = 'base'; Feed = $null; State = 'None'; Dash = $allDash; Rebuild = ''; Out = (Join-Path $work 'base.json') })
    $feedPacks = @{}
    foreach ($p in $genPacks) { foreach ($f in $info[$p].Feeds) { if (-not $feedPacks.ContainsKey($f)) { $feedPacks[$f] = @() }; $feedPacks[$f] += $p } }
    foreach ($p in $handPacks) { foreach ($f in $info["hand:$p"].Feeds) { if (-not $feedPacks.ContainsKey($f)) { $feedPacks[$f] = @() }; $feedPacks[$f] += "hand:$p" } }
    $first = $true
    foreach ($f in @($feedPacks.Keys | Sort-Object)) {
        foreach ($s in 'NeverAttempted', 'Failed') {
            $dash = @(foreach ($p in $feedPacks[$f]) { $info[$p].Files.FullName }); $rb = @($rebuildGen)
            foreach ($p in $feedPacks[$f]) { if ($p -like 'hand:*' -and $p.Substring(5) -in $keptPacks) { $rb += $p.Substring(5) } }
            if ($f -eq $ctlFeed -and $s -eq 'NeverAttempted') { $dash += $plantFile }
            $tasks.Add(@{ Key = "$f|$s"; Feed = $f; State = $s; Dash = $dash; Rebuild = (($rb | Sort-Object -Unique) -join ','); Out = (Join-Path $work ("s-$f-$s.json")) })
        }
    }
    Write-Host "INFO  $($tasks.Count) stores to run ($($feedPacks.Count) feeds, two states each, and the full store) on $Workers workers"
    # ---------------------------------------------------------------- run them
    $running = @(); $queue = [System.Collections.Generic.Queue[object]]::new(); foreach ($t in $tasks) { $queue.Enqueue($t) }
    $failedTasks = @(); $done = 0
    $worker = Join-Path $PSScriptRoot 'PageFingerprint.ps1'
    while ($queue.Count -or $running.Count) {
        while ($queue.Count -and $running.Count -lt $Workers) {
            $t = $queue.Dequeue()
            $a = @('-NoProfile', '-File', (Quote $worker), '-Base', (Quote $base), '-Out', (Quote $t.Out), '-Dashboards', (Quote ($t.Dash -join '|')), '-DriverPath', (Quote $DriverPath), '-Work', (Quote $work))
            if ($t.Feed) { $a += @('-Feed', $t.Feed, '-State', $t.State, '-Rebuild', $t.Rebuild) } else { $a += @('-StorePath', (Quote $base)) }
            $log = $t.Out + '.log'
            $p = Start-Process -FilePath $pwsh -ArgumentList $a -PassThru -WindowStyle Hidden -RedirectStandardOutput $log -RedirectStandardError ($log + '.err')
            $running += @(@{ Proc = $p; Task = $t })
        }
        Start-Sleep -Milliseconds 500
        $still = @()
        foreach ($r in $running) {
            if ($r.Proc.HasExited) { $done++; if ($r.Proc.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $r.Task.Out)) { $failedTasks += @(@{ Key = $r.Task.Key; Err = (Get-Content -LiteralPath ($r.Task.Out + '.log.err') -Raw -ErrorAction SilentlyContinue) }) } }
            else { $still += $r }
        }
        $running = $still
    }
    Check "G1 every store ran and wrote its results ($($tasks.Count) of $($tasks.Count))" ($failedTasks.Count -eq 0) (($failedTasks | Select-Object -First 3 | ForEach-Object { "$($_.Key): $(([string]$_.Err).Trim() -replace '\s+', ' ')" }) -join ' | ')
    Write-Host ('INFO  the stores took {0:N1} minutes' -f ((Get-Date) - $t0).TotalMinutes)
    $baseRecs = @(Read-Records $tasks[0].Out)
    $stateRecs = @{}; foreach ($t in $tasks) { if ($t.Feed) { $stateRecs[$t.Key] = @(Read-Records $t.Out) } }
    $uidOf = @{}      # dashboard uid -> pack
    foreach ($p in $genPacks) { foreach ($f in $info[$p].Files) { $uidOf[(([IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100).uid)] = $p } }
    foreach ($p in $handPacks) { foreach ($f in $info["hand:$p"].Files) { $uidOf[(([IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100).uid)] = "hand:$p" } }
    $errRecs = @($baseRecs | Where-Object { $_.Err })
    Check "G1 on the full store no visual query fails ($($baseRecs.Count) visuals)" ($errRecs.Count -eq 0) (($errRecs | Select-Object -First 2 | ForEach-Object { "$($_.Dash) $($_.Id) $($_.Err)" }) -join ' | ')

    # ---------------------------------------------------------------- the control
    $ctlBase = @($baseRecs | Where-Object { $_.Uid -eq 'mggplant_control' }); $ctlState = @($stateRecs["$ctlFeed|NeverAttempted"] | Where-Object { $_.Uid -eq 'mggplant_control' })
    $cr = Find-PfUnderMarked $ctlState $ctlBase $null
    $ids = @($cr.Differing | ForEach-Object { $_.Id })
    Check "G1 CONTROL: a planted visual whose figure moves unmarked (ZZ.1, the complete loads of $ctlFeed) is caught; the planted marked one (ZZ.2) and the one that says words (ZZ.3) are not" ($ctlBase.Count -eq 3 -and [int]$ctlBase[0].Value -gt 0 -and $ids -contains 'ZZ.1' -and $ids -notcontains 'ZZ.2' -and $ids -notcontains 'ZZ.3') "base $($ctlBase.Count) caught: $($ids -join ',')"

    # ---------------------------------------------------------------- gate one, per generated pack
    $g1Total = @{ Stores = 0; Compared = 0; Differing = 0; Excluded = 0 }; $unders = @()
    foreach ($p in $genPacks) {
        $vis = $(if ($info[$p].Def) { $info[$p].Def.Visuals } else { @{} })
        $stores = 0; $cmp = 0; $dif = 0; $exc = 0; $pu = @()
        foreach ($f in $info[$p].DeclaredOnly) { foreach ($s in 'NeverAttempted', 'Failed') {
            $recs = @($stateRecs["$f|$s"] | Where-Object { $uidOf[[string]$_.Uid] -eq $p }); $stores++
            $bp = @($baseRecs | Where-Object { $uidOf[[string]$_.Uid] -eq $p })
            $res = Find-PfUnderMarked $recs $bp $vis
            $cmp += $res.Compared; $dif += $res.Differing.Count; $exc += $res.Excluded
            foreach ($d in $res.Differing) { $fb = @($bp | Where-Object { (Get-PfKey $_) -eq (Get-PfKey $d) })[0]; $pu += "$p | $($d.Dash) | $($d.Id) | $($d.Title) | $f $s | $(if ($d.Type -eq 'stat') { 'full ' + $fb.Value + ' -> ' + $d.Value } elseif ([int]$fb.Rows -eq [int]$d.Rows) { 'same ' + $d.Rows + ' rows, other content (hash differs)' } else { 'full ' + $fb.Rows + ' rows -> ' + $d.Rows + ' rows' })" }
        } }
        $g1Total.Stores += $stores; $g1Total.Compared += $cmp; $g1Total.Differing += $dif; $g1Total.Excluded += $exc; $unders += $pu
        Check "G1 $p`: $stores stores (each declared feed never attempted and failed), $cmp plain figures compared with the full store, $exc status visuals left out: every one is the same" ($dif -eq 0 -and $cmp -gt 0) "$dif differ; first: $(($pu | Select-Object -First 3) -join ' || ')"
    }
    Write-Host "INFO  GATE ONE: $($g1Total.Stores) stores, $($g1Total.Compared) plain figures compared, $($g1Total.Differing) differing, $($g1Total.Excluded) status visuals left out"
    foreach ($u in ($unders | Select-Object -First 40)) { Write-Host "      UNDER-MARKED $u" }

    # ---------------------------------------------------------------- gate two, per generated pack that has an expected file
    $rank = @{ 'figure' = 0; 'figure-partial' = 1; 'words' = 2 }
    $typeOrder = @{ stat = 0; table = 1; barchart = 2; timeseries = 3 }
    $g2 = @{ Entries = 0; Under = 0; Over = 0; Unmatched = 0 }
    foreach ($p in $genPacks) {
        $ex = $info[$p].Expected
        if (-not $ex.Count) { continue }
        $under = @(); $over = 0; $unm = @()
        foreach ($e in $ex) {
            $s = $(if ([string]$e.FeedState -eq 'never') { 'NeverAttempted' } else { 'Failed' })
            $uid = "mggp_$($e.Pack)_$($e.Page)"
            $cur = @($stateRecs["$($e.Feed)|$s"] | Where-Object { $_.Uid -eq $uid -and $_.Id -eq $e.VisualId })
            if (-not $cur.Count) { $unm += "$($e.Page) $($e.VisualId) $($e.Feed) $($e.FeedState)"; continue }
            $r = @($cur | Sort-Object { [int]$typeOrder[[string]$_.Type] })[0]
            $b = @($baseRecs | Where-Object { $_.Uid -eq $uid -and $_.Id -eq $e.VisualId -and $_.Type -eq $r.Type })[0]
            $c = Get-PfClass $r $b
            if ($rank[$c] -lt $rank[[string]$e.Expected]) { $under += "$($e.Page) $($e.VisualId) says $c, expected $($e.Expected), $($e.Feed) $($e.FeedState)" }
            elseif ($rank[$c] -gt $rank[[string]$e.Expected]) { $over++ }
        }
        $g2.Entries += $ex.Count; $g2.Under += $under.Count; $g2.Over += $over; $g2.Unmatched += $unm.Count
        $withIdeal = @($ex | Where-Object { $_.Ideal }).Count
        Check "G2 $p`: $($ex.Count) expected entries ($withIdeal with an Ideal), $($under.Count) under-marked, $($unm.Count) without a visual" ($under.Count -eq 0 -and $unm.Count -eq 0) "first: $(($under + $unm | Select-Object -First 3) -join ' || ')"
        if ($over) { Write-Host "WARN  G2 $p`: $over entries say MORE than expected (over-marking: words or a mark where the file expects less); not a failure" }
    }
    Write-Host "INFO  GATE TWO: $($g2.Entries) entries, $($g2.Under) under-marked, $($g2.Over) over-marked (warning), $($g2.Unmatched) without a visual"

    # ---------------------------------------------------------------- report only: the hand-made pages that remain
    if ($handPacks.Count) {
        $lines = [System.Collections.Generic.List[string]]::new(); $counts = [ordered]@{}
        foreach ($p in $handPacks) {
            $key = "hand:$p"
            $bp = @($baseRecs | Where-Object { $uidOf[[string]$_.Uid] -eq $key })
            $moved = @{}; $cmp = 0
            foreach ($f in $info[$key].Feeds) { foreach ($s in 'NeverAttempted', 'Failed') {
                $recs = @($stateRecs["$f|$s"] | Where-Object { $uidOf[[string]$_.Uid] -eq $key })
                $res = Find-PfUnderMarked $recs $bp $null -HandMade; $cmp += $res.Compared
                foreach ($d in $res.Differing) { $k = Get-PfKey $d; if (-not $moved.ContainsKey($k)) { $moved[$k] = @{ Rec = $d; Feeds = @() } }; $moved[$k].Feeds += "$f $s" }
            } }
            $counts[$p] = @{ Visuals = $moved.Count; Compared = $cmp }
            foreach ($m in ($moved.Values | Sort-Object { $_.Rec.Dash }, { $_.Rec.Title })) { $lines.Add("$p | $($m.Rec.Dash) | $($m.Rec.Title) | $($m.Rec.Type) | moves with $($m.Feeds.Count) of $($info[$key].Feeds.Count * 2) feed states: $((($m.Feeds | Select-Object -First 3) -join ', '))$(if ($m.Feeds.Count -gt 3) { ', ...' })") }
        }
        $tot = 0; foreach ($k in $counts.Keys) { $tot += $counts[$k].Visuals }
        Write-Host "INFO  REPORT ONLY (hand-made pages, never a failure): $tot visuals show a plain figure that moves when a feed of their pack is missing"
        foreach ($k in $counts.Keys) { Write-Host ("INFO    {0}: {1} visuals ({2} plain comparisons)" -f $k, $counts[$k].Visuals, $counts[$k].Compared) }
        foreach ($l in $lines) { Write-Host "      MOVES $l" }
        if ($ReportPath) { [IO.File]::WriteAllLines($ReportPath, [string[]]$lines, [Text.UTF8Encoding]::new($false)) }
        Check 'R1 the report-only part ran on the hand-made pages (it never fails on what it finds)' ($counts.Count -eq $handPacks.Count)
    }
    Write-Host ('INFO  total {0:N1} minutes' -f ((Get-Date) - $t0).TotalMinutes)
}
finally { if (-not $KeepTemp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } else { Write-Host "INFO  kept $tmp" } }
Write-Host ''
Write-Host "Test-PlainFiguresHold: $script:pass passed, $script:fail failed"
exit $script:fail
