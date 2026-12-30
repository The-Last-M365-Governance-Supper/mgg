# mgg-test-timeout-minutes: 90
<#
.SYNOPSIS  A tile over a feed that was never read does not read as 0 (docs\dashboard-writing.md, "A tile over a feed that was not read"; round 18).
           The hand-made dashboards of the packs apps, licences, sites, retention, groups, copilot and home (reports\<pack>\grafana\*.json): every stat, gauge and bar gauge panel is run on a copy of the demo store
           in which one feed is made never attempted (Set-MggDemoFeedState, the method of tests\Test-ZeroFigures.ps1); the kept tables of the packs that read the feed and of home are rebuilt, so Mgg_ViewBasis says
           which views rest on the feed. A fault: a panel that reads a view whose basis is 'not collected' (or 'partial') and returns a number 0 in any column of any row.
           Also checked on the dashboard files, without a store: A1 every panel that reads a view with a row in Mgg_ViewBasis is guarded (the mark of tools\Set-MggTileGuards.ps1 in its text), is a Home_PackAction tile
           in its own shape, or is listed with its reason in tools\lib\TileGuard.ps1 ($MggTileAllow, true zeros) or is of a kind that shows no figure (row-count footers, history lines) or reads only status views that say their own state.
           A fault is allowed only through the allow-list of that file, one entry per panel with the reason.
           Variables: the states "all" and "one" of the full store (the options are taken from the full store, so the panels are asked for real objects).
           Negative control (N1): a planted tile that counts a view with no rows is found.
.PARAMETER DriverPath   the SQLite driver folder (default lib\sqlite)
.PARAMETER DemoDb       a demo store that was built already (the test copies it); without it one is built (scale 0.5)
.PARAMETER Root         the tree whose dashboards are tested (default: this tree); a tree extracted from an older commit shows what the test finds without the guard
.PARAMETER Feeds        only these feeds (default: the feeds the in-scope packs declare)
.PARAMETER Modes        NeverAttempted (default), Failed
.PARAMETER ReportPath   writes every fault found, allowed or not (tab separated)
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, tools\lib\DemoCore.ps1, tools\lib\GrafanaInterpolation.ps1, tools\lib\ViewMentions.ps1, tools\lib\TileGuard.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end; -ReportPath.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb, [string]$Root, [string[]]$Feeds, [string[]]$Modes = @('NeverAttempted'), [string]$ReportPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
if (-not $Root) { $Root = $here }
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $here 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $here 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $here 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $here 'tools\lib\DemoCore.ps1')
. (Join-Path $here 'tools\lib\GrafanaInterpolation.ps1')
. (Join-Path $here 'tools\lib\ViewMentions.ps1')
. (Join-Path $here 'tools\lib\TileGuard.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-tilenc-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Rows([string]$Db, [string]$Sql) { @((QOn $Db $Sql) | ForEach-Object { $_ }) }
function WithStore([string]$Db, [scriptblock]$Do) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { & $Do $st } finally { Close-MggStore -Store $st } }
function Rebuild([string]$Db, [string[]]$Reports) { WithStore $Db { param($st) foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $st -Report $r -Force } } }
$scope = @('apps', 'licences', 'sites', 'retention', 'groups', 'copilot', 'home')
$sw = [Diagnostics.Stopwatch]::StartNew()
$faults = New-Object System.Collections.Generic.List[object]
$script:tally = @{ 'complete' = 0; 'partial' = 0; 'not collected' = 0; 'own complete' = 0; 'own partial' = 0; 'own not collected' = 0 }
function IsZero($x) { ($x -is [int] -or $x -is [long] -or $x -is [double] -or $x -is [decimal] -or $x -is [int16] -or $x -is [byte]) -and [double]$x -eq 0 }

# the tile panels of the dashboards in scope: Pack, File, Title, Type, Sql, Dash (parsed)
$panels = New-Object System.Collections.Generic.List[object]
foreach ($pk in $scope) {
    foreach ($f in @(Get-ChildItem -Path (Join-Path $Root "reports\$pk\grafana\*.json") -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        foreach ($p in @(Get-GfFlatPanels $d.panels)) {
            if ($p.type -notin $MggTileTypes) { continue }
            $t = @($p.targets)[0]; if (-not $t -or -not $t.rawQueryText) { continue }
            $panels.Add([pscustomobject]@{ Pack = $pk; File = $f.Name; Title = [string]$p.title; Type = [string]$p.type; Sql = [string]$t.rawQueryText; Dash = $d })
        }
    }
}
try {
    Check "T0 the dashboards in scope have tile panels ($($panels.Count))" ($panels.Count -ge 300)
    $demo = $DemoDb
    if (-not $demo) {
        $demo = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $demo)
        $out = & pwsh -NoProfile -Command "& '$(Join-Path $here 'tools\New-MggDemoStore.ps1')' -Output '$demo' -Scale 0.5" 2>&1 | Out-String
        Check 'T1 the demo store builds' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $demo)) $out
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $demo -Destination $base
    $catalogue = @((Rows $base "SELECT name FROM sqlite_master WHERE type = 'view'") | ForEach-Object { [string]$_.name })
    $withBasis = @((Rows $base 'SELECT "View" AS v FROM Mgg_ViewBasis') | ForEach-Object { [string]$_.v })
    Check "T2 the full store has a basis row per report view ($($withBasis.Count))" ($withBasis.Count -gt 300)
    $fullNotComplete = @((Rows $base "SELECT COUNT(*) AS n FROM Mgg_ViewBasis WHERE Basis <> 'complete'") | ForEach-Object { [int]$_.n })[0]

    # ---------------------------------------------------------------- A the files
    $unguarded = New-Object System.Collections.Generic.List[string]; $allowed = 0; $guarded = 0; $noFigure = 0
    foreach ($p in $panels) {
        $bv = @(Get-MggBasisViews -Sql $p.Sql -Catalogue $catalogue -WithBasis $withBasis)
        $p | Add-Member -NotePropertyName Views -NotePropertyValue $bv -Force
        if (-not $bv.Count) { continue }
        if ($p.Sql.Contains($MggGuardMark)) { $guarded++; continue }
        if ($p.Sql -match 'Mgg_RuleStateKept' -and $p.Sql -match 'Home_PackAction') { $guarded++; continue }
        if ($MggTileAllow.Contains((Get-MggTileAllowKey $p.File $p.Title))) { $allowed++; continue }
        if (Get-MggTileSkipReason $p.Sql $bv) { $noFigure++; continue }
        $unguarded.Add("$($p.File) / $($p.Title) [$($bv -join ',')]")
    }
    Check "A1 every tile that reads a view with a basis is guarded, allow-listed or shows no figure ($guarded guarded, $allowed allowed, $noFigure no figure, $($unguarded.Count) not)" ($unguarded.Count -eq 0) ("`n      " + (($unguarded | Select-Object -First 40) -join "`n      "))
    $badAllow = @($MggTileAllow.Keys | Where-Object { $k = $_; -not @($panels | Where-Object { (Get-MggTileAllowKey $_.File $_.Title) -eq $k }).Count })
    Check 'A2 every allow-list entry names a panel that exists' ($badAllow.Count -eq 0) ($badAllow -join '; ')
    $noReason = @($MggTileAllow.Keys | Where-Object { -not ([string]$MggTileAllow[$_]).Trim() })
    Check 'A3 every allow-list entry has a reason' ($noReason.Count -eq 0) ($noReason -join '; ')

    # ---------------------------------------------------------------- the variable states of the full store, per dashboard
    $statesByFile = @{}
    $stFull = Open-MggStore -Path $base -DriverPath $DriverPath -ReadOnly
    try {
        $runRows = { param($sql) @(Invoke-MggQuery -Store $stFull -Sql $sql) }
        $now = [DateTimeOffset]::UtcNow; $to = $now.ToUnixTimeMilliseconds(); $from = $now.AddDays(-30).ToUnixTimeMilliseconds()
        foreach ($g in ($panels | Group-Object File)) {
            $sts = @(Get-GfStates $g.Group[0].Dash $runRows @{} $from $to)
            $pick = @($sts | Where-Object { $_.Name -in 'all', 'one' })
            $statesByFile[$g.Name] = @{ States = $pick; From = $from; To = $to }
        }
    } finally { Close-MggStore -Store $stFull }
    function Get-PanelRuns($p) {
        # the distinct statements of one panel under the states "all" and "one"
        $s = $statesByFile[$p.File]; $seen = @{}
        foreach ($st in $s.States) { $q = Expand-GfQuery $p.Sql $st.Values $s.From $s.To; if ($q -match '\$\{|\$\w') { continue }; if (-not $seen.ContainsKey($q)) { $seen[$q] = $st.Name } }
        @($seen.Keys | ForEach-Object { [pscustomobject]@{ Sql = $_; State = $seen[$_] } })
    }
    $runsOf = @{}; foreach ($p in $panels) { $runsOf["$($p.File)|$($p.Title)|$($p.Sql.GetHashCode())"] = @(Get-PanelRuns $p) }

    function Find-TileFaults([string]$Db, [string]$Feed, [string]$Mode, $List) {
        $basis = @{}; foreach ($r in (Rows $Db 'SELECT "View" AS v, Basis AS b FROM Mgg_ViewBasis')) { $basis[[string]$r.v] = [string]$r.b }
        $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly
        try {
            foreach ($p in $List) {
                if (-not $p.Views.Count) { continue }
                $worst = 'complete'
                if ($p.Sql -match 'Mgg_RuleStateKept' -and $p.Sql -match "Home_PackAction AS h ON h\.Pack = '(\w+)'") {
                    # a tile of the home overview in its own shape: the state of ONE pack decides (its main feed, the rules of the pack that are Not collected), not the basis of Home_PackAction (which rests on every feed)
                    $pk = $Matches[1]
                    $main = [string]@(Rows $Db "SELECT MAX(CASE WHEN Role = 'main' THEN Collected END) AS m FROM Mgg_PackFreshnessKept WHERE Pack = '$pk'")[0].m
                    $nc = [int]@(Rows $Db "SELECT COUNT(*) AS n FROM Mgg_RuleStateKept WHERE Pack = '$pk' AND State = 'Not collected'")[0].n
                    if ($main -eq 'none') { $worst = 'not collected' } elseif ($main -eq 'partial' -or $nc -gt 0) { $worst = 'partial' }
                    $script:tally["own $worst"]++
                }
                else { foreach ($v in $p.Views) { $b = $basis[$v]; if ($b -eq 'not collected') { $worst = 'not collected'; break }; if ($b -eq 'partial') { $worst = 'partial' } }; $script:tally[$worst]++ }
                if ($worst -eq 'complete') { continue }
                foreach ($run in $runsOf["$($p.File)|$($p.Title)|$($p.Sql.GetHashCode())"]) {
                    $rows = @(); $err = $null
                    try { $rows = @(Invoke-MggQuery -Store $st -Sql $run.Sql) } catch { $err = $_.Exception.Message }
                    if ($err) { $faults.Add([pscustomobject]@{ Feed = $Feed; Mode = $Mode; Panel = "$($p.File) / $($p.Title)"; Basis = $worst; Views = ($p.Views -join ','); Change = "does not run: $err"; Allowed = $false; Reason = $null }); continue }
                    $zeroCol = $null
                    foreach ($r in $rows) { foreach ($c in @($r.PSObject.Properties)) { if (IsZero $c.Value) { $zeroCol = $c.Name; break } }; if ($zeroCol) { break } }
                    if ($null -eq $zeroCol) { continue }
                    $key = Get-MggTileAllowKey $p.File $p.Title
                    $why = if ($MggTileAllow.Contains($key)) { [string]$MggTileAllow[$key] } else { $null }
                    $faults.Add([pscustomobject]@{ Feed = $Feed; Mode = $Mode; Panel = "$($p.File) / $($p.Title)"; Basis = $worst; Views = ($p.Views -join ','); Change = "column '$zeroCol' is 0 [$($run.State)]"; Allowed = [bool]$why; Reason = $why })
                    break
                }
            }
        } finally { Close-MggStore -Store $st }
    }

    # ---------------------------------------------------------------- N1 the check finds a planted tile
    $declared = @((Rows $base ('SELECT DISTINCT Feed FROM Mgg_PackFeed WHERE Pack IN (' + (($scope | ForEach-Object { "'$_'" }) -join ',') + ') ORDER BY 1')) | ForEach-Object { [string]$_.Feed })
    Check "T3 the in-scope packs declare their feeds ($($declared.Count))" ($declared.Count -ge 20)
    $feedList = if ($Feeds) { @($Feeds) } else { $declared }
    $n = 0; $nctrl = $false
    foreach ($feed in $feedList) {
        foreach ($mode in $Modes) {
            $n++
            $db = Join-Path $tmp "w$n.db"; Copy-Item -LiteralPath $base -Destination $db
            WithStore $db { param($st) $null = Set-MggDemoFeedState -Store $st -Feed $feed -State $mode }
            $readers = @((Rows $db "SELECT DISTINCT Pack FROM Mgg_PackFeed WHERE Feed = '$feed' ORDER BY 1") | ForEach-Object { [string]$_.Pack })
            Rebuild $db (@($readers | Where-Object { @('apps', 'copilot', 'groups', 'identity', 'licences', 'mailboxes', 'powerbi', 'retention', 'rooms', 'service', 'sites') -contains $_ }) + 'home')
            if (-not $nctrl) {
                # N1: the first scenario that makes a view not collected gets a planted tile over that view; the check must find it (and a tile over a view that is complete must not be found)
                $nc = @(Rows $db "SELECT ""View"" AS v FROM Mgg_ViewBasis WHERE Basis = 'not collected' AND Pack IN ('apps','groups','sites','retention','licences','copilot') LIMIT 1")
                if ($nc.Count) {
                    $nctrl = $true; $vname = [string]$nc[0].v
                    $planted = [pscustomobject]@{ Pack = 'x'; File = 'planted.json'; Title = 'planted'; Type = 'stat'; Sql = "SELECT COUNT(*) AS ""Planted"" FROM $vname"; Dash = $null; Views = @($vname) }
                    $runsOf["planted.json|planted|$($planted.Sql.GetHashCode())"] = @([pscustomobject]@{ Sql = $planted.Sql; State = 'planted' })
                    $b0 = $faults.Count; Find-TileFaults $db $feed $mode @($planted)
                    $hit = @($faults | Select-Object -Skip $b0 | Where-Object { $_.Panel -like 'planted.json*' -and -not $_.Allowed })
                    Check "N1 the check finds a planted tile: SELECT COUNT(*) FROM $vname with feed $feed $mode (basis not collected)" ($hit.Count -eq 1)
                    while ($faults.Count -gt $b0) { $faults.RemoveAt($faults.Count - 1) }
                }
            }
            $before = $faults.Count
            Find-TileFaults $db $feed $mode $panels
            $f = @($faults | Select-Object -Skip $before)
            $bad = @($f | Where-Object { -not $_.Allowed } | ForEach-Object { "$($_.Panel) [$($_.Basis): $($_.Views)] $($_.Change)" })
            Check "Z $feed/$mode : no tile reads 0 over a view that is not (fully) collected ($($bad.Count))" ($bad.Count -eq 0) ("`n      " + (($bad | Select-Object -First 80) -join "`n      "))
            Remove-Item -LiteralPath $db -Force; foreach ($x in '-wal', '-shm') { Remove-Item -LiteralPath ($db + $x) -Force -ErrorAction SilentlyContinue }
        }
    }
    if ($ReportPath) { $faults | ForEach-Object { "$($_.Feed)`t$($_.Mode)`t$($_.Panel)`t$($_.Basis)`t$($_.Views)`t$($_.Change)`t$($_.Allowed)" } | Set-Content -LiteralPath $ReportPath -Encoding UTF8 }
    $distinct = @($faults | Where-Object { -not $_.Allowed } | Select-Object -ExpandProperty Panel -Unique)
    Check "T4 the scenarios reached tiles over views that are not collected ($($script:tally['not collected']) panel runs) and partly collected ($($script:tally['partial'])), and own-shape home tiles ($($script:tally['own not collected']) not collected, $($script:tally['own partial']) partial)" ([bool]$Feeds -or ($script:tally['not collected'] -gt 100 -and $script:tally['partial'] -gt 20 -and $script:tally['own not collected'] -gt 0))
    Write-Host ("faults seen: {0} (distinct panels not allowed: {1}, allowed seen: {2}); full store has {3} views not complete" -f $faults.Count, $distinct.Count, @($faults | Where-Object { $_.Allowed }).Count, $fullNotComplete)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-TilesNotCollected: {0} passed, {1} failed ({2:n0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
if ($script:fail -gt 0) { exit 1 }
