<#
.SYNOPSIS  The generated Grafana pages never say a bare figure, a dash or nothing over a view whose feed was not collected (the default need of the page generator, docs\page-definition.md, "The default need").
           For every pack named in $PacksCovered (data: add a name when a pack's generated pages are in the tree), and for each feed of that pack: the feed is made never attempted, then failed (Set-MggDemoFeedState on a copy of
           the demo store, the kept results rebuilt), and EVERY generated stat tile, table, bar chart, time series and strip of the pack is run with every filter on All.
           Rule: where the basis of the view a visual reads is 'not collected' (Mgg_ViewBasis, the same store), a tile shows SHORT words (not a number, a dash, a blank or a whole sentence); a table, a chart, a time series and a strip return no row
           and their title, once its hidden variable is resolved on that store, says "not collected" (the static no-value text is "nothing to show", true in every state, and holds no variable). A visual that says Basis = 'off' in the definition is left out and counted.
           A last state makes every feed of the pack never attempted at once.
           Also: the panels of a store with every feed complete show figures, not words, over the views that are complete (the default does not hide good data), and no generated query reads the wall clock.
READS:  reports\<pack>\*.pages.psd1 and reports\<pack>\grafana-generated\*.json (or -GeneratedRoot\<pack>), tools\New-MggDemoStore.ps1 (a demo store, invented data, built in a temp folder: about 8 minutes, or -DemoDb).
WRITES: temporary files only (removed at the end). No network, no tenant. Exit code = number of failed checks.
-GeneratedRoot lets the suite run on other generated files (a folder holding one sub-folder per pack), for instance the pages as they were before the default need existed.
#>
# mgg-test-timeout-minutes: 90
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb, [string[]]$Packs, [string]$GeneratedRoot, [switch]$KeepTemp)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
# THE LIST OF PACKS THIS SUITE COVERS. Add a pack's name here when its generated pages (reports\<pack>\grafana-generated) and its definition (reports\<pack>\<pack>.pages.psd1) are in the tree.
$PacksCovered = @('licences', 'identity', 'powerbi', 'service', 'mailboxes', 'rooms')
if ($Packs) { $PacksCovered = @($Packs) }
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\DemoCore.ps1')
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
foreach ($f in 'PageDefTheme', 'PageDefSqlite', 'PageDefValidate', 'PageDefGrafana') { . (Join-Path $root "tools\lib\$f.ps1") }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-gate-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
function WithStore([string]$Db, [scriptblock]$Do) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { & $Do $st } finally { Close-MggStore -Store $st } }
function Rows([string]$Db, [string]$Sql) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $st -Sql $Sql) } finally { Close-MggStore -Store $st } }
function IsEmptyValue($V) { $null -eq $V -or $V -is [DBNull] -or ([string]$V).Trim() -eq '' }
# words: text that has letters and is not a number or a dash (what a tile may say over a view that was not collected)
function IsWords($V) { if (IsEmptyValue $V) { return $false }; $s = ([string]$V).Trim(); ($s -match '[A-Za-z]{3}') -and ($s -notmatch '^[-+]?[\d.,\s]+$') }

# what every visual of a pack reads: Id -> @{ Kind; Views; Off }  (from the definition, with the generator's own function)
function Get-VisualViews($Def) {
    $m = @{}
    foreach ($p in @($Def.Pages)) { foreach ($row in @($p.Rows)) { foreach ($x in @($row)) {
        if ($x -isnot [System.Collections.IDictionary] -or [string]$x.Kind -notin 'Tile', 'Table', 'Chart', 'Strip') { continue }
        $off = ($x.Basis -is [string] -and [string]$x.Basis -ceq 'off')
        $views = @($(if ($x.Basis -and -not $off) { @($x.Basis) } else { Get-PdgBasisViews $x }) | ForEach-Object { [string]$_ })
        $ownNeed = $false; foreach ($n in @($x.Needs | Where-Object { $_ })) { if (Test-PdgBasisNeed $Def ([string]$n)) { $ownNeed = $true } }
        $m[[string]$x.Id] = @{ Kind = [string]$x.Kind; Views = $views; Off = ($off -or $ownNeed) }
    } } }
    $m
}
# The test's own page that needs something chosen: a hidden detail page over the seats of one person (a query variable for the person, a tile and a table over the seat view), written into the pack's
# definition in memory and generated like any page. The tree's licence pages have no such page, so this keeps the "judged after choosing the first key" path exercised. Nothing of it is written to the tree.
function New-FixtureDashboards($Def, [string]$Db) {
    $pv = $null; foreach ($vn in $Def.Views.Keys) { if ($Def.Views[$vn].Contains('Person')) { $pv = $vn; break } }
    if (-not $Def.Dimensions.Contains('Person') -or -not $pv) { return @() }
    $col = [string]$Def.Views[$pv]['Person']
    $fx = @{}; foreach ($k in $Def.Keys) { $fx[$k] = $Def[$k] }
    $fx.Pages = @(@{ Topic = $null; Name = 'Gate fixture person'; Question = 'The seats of one person'; Hidden = $true; DrillKey = 'Person'; Filters = @('Person'); NothingChosen = 'Choose a person in the list'
        Rows = @( , @( @{ Id = 'X.1'; Kind = 'Tile'; Span = 6; Title = 'Seats'; Source = $pv; Value = @{ Agg = 'count'; View = $pv } }
                       @{ Id = 'X.2'; Kind = 'Table'; Span = 6; Height = 'M'; Title = 'Seat rows'; Source = $pv; View = $pv; Columns = @( @{ Header = 'Key'; Column = $col } ); Sort = @( @{ Column = $col; Order = 'asc' } ) } ) ) })
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly
    try { $facts = Get-PdFacts -Store $st -Definition $fx } finally { Close-MggStore -Store $st }
    $errs = @(Test-PdDefinition $fx $facts (Join-Path $root 'reports\licences'))
    if ($errs.Count) { throw "the fixture page is not valid: $($errs -join ' | ')" }
    $pack = New-PdgPack $fx 50 (Get-MggFooterText) 'mgg' 'MGG' (Join-Path $root 'reports\licences') $facts
    @($pack.Values | ForEach-Object { ($_ | ConvertTo-Json -Depth 40) | ConvertFrom-Json -Depth 100 })
}
# every panel query of the generated dashboards of one pack, run on one store; returns a list of findings (strings) and the numbers
function Test-Pack([string]$Pack, [string]$Db, [string]$Label, $Def, $Dashes, [string[]]$Complete) {
    $basis = @{}; foreach ($r in (Rows $Db "SELECT ""View"" AS V, Basis, Sentence, MissingFeeds FROM Mgg_ViewBasis")) { $basis[[string]$r.V] = $r }
    $vv = Get-VisualViews $Def
    $bad = [System.Collections.Generic.List[string]]::new(); $judged = 0; $skipped = 0; $okWords = 0; $chosen = 0; $emptyOk = 0
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly
    try {
        foreach ($dash in $Dashes) {
            # a page that needs something chosen (it has the nothing-chosen line: a detail page's key, a simulation's selection) is judged AFTER the first key each visible query variable offers on this store is chosen
            # (parents first, a child's list reads its parent's choice). A variable that offers no key on this store: the page's "nothing chosen" is the right display, and only if the variable's own empty state
            # (its hover text) says the data was not collected and the view its list reads really is not collected.
            $needsChoice = (@(Get-GfFlatPanels $dash.panels | Where-Object { [string]$_.description -eq 'mgg-nothing-chosen' }).Count -gt 0)
            $vals = @{}; $noKey = @()
            foreach ($v in @($dash.templating.list)) {
                if ($v.name -eq 'ds') { continue }
                if ($needsChoice -and $v.type -eq 'query' -and [int]$v.hide -eq 0) {
                    $opt = @(Invoke-MggQuery -Store $st -Sql (Expand-GfQuery ([string]$v.query) $vals 0 4102444800000))
                    if ($opt.Count) { $vals[[string]$v.name] = @([string]$opt[0].__value); $chosen++; continue }
                    $noKey += $v
                }
                $vals[[string]$v.name] = New-GfAll ([string]$v.allValue)
            }
            if ($noKey.Count) {
                foreach ($nk in $noKey) {
                    $nkView = $(if ([string]$nk.query -match 'FROM\s+"?([A-Za-z0-9_]+)"?') { $Matches[1] } else { '' })
                    $nkBasis = $(if ($basis.ContainsKey($nkView)) { [string]$basis[$nkView].Basis } else { '' })
                    if (([string]$nk.description) -notmatch '(?i)not collected') { $bad.Add("$Label / $($dash.title) / variable '$($nk.name)' offers no key and its own empty state says '$($nk.description)' (it must say not collected)") }
                    elseif ($nkBasis -ne 'not collected') { $bad.Add("$Label / $($dash.title) / variable '$($nk.name)' offers no key over $nkView, whose basis is '$nkBasis', not 'not collected'") }
                    else { $emptyOk++ }
                }
            }
            $panels = @(Get-GfFlatPanels $dash.panels)
            $run = { param($pn) $q = Expand-GfQuery ([string]$pn.targets[0].rawQueryText) $vals 0 4102444800000; @(Invoke-MggQuery -Store $st -Sql $q) }
            foreach ($pn in $panels) {
                $d = [string]$pn.description
                if ($d -notmatch '^\[([^\]]+)\] Source:') { continue }
                $id = $Matches[1]
                if (-not $vv.ContainsKey($id)) { continue }
                $x = $vv[$id]
                if ($x.Off) { $skipped++; continue }
                $worst = @($x.Views | Where-Object { $basis.ContainsKey($_) -and $basis[$_].Basis -eq 'not collected' })
                $partial = @($x.Views | Where-Object { $basis.ContainsKey($_) -and $basis[$_].Basis -eq 'partial' })
                if (-not $worst.Count -and -not $partial.Count) { continue }
                if (-not $worst.Count) {
                    # a view that is partly collected: the figure may stay, and its warning is in the title: a tile's STARTS with the partial mark (a narrow tile cuts a tail), a table's or chart's ends with "partly collected"
                    $judged++
                    $at = "$Label / $($dash.title) / $id ($($pn.type)) over $($partial -join ', ') (partial)"
                    $resolveP = { param($text) foreach ($m in [regex]::Matches([string]$text, '\$\{([A-Za-z0-9_]+)\}')) { $v = @($dash.templating.list | Where-Object { $_.name -eq $m.Groups[1].Value })[0]; $r = if ($v) { @(Invoke-MggQuery -Store $st -Sql ([string]$v.query)) } else { @() }; $text = ([string]$text).Replace($m.Value, $(if ($r.Count) { [string]$r[0].__text } else { '' })) }; [string]$text }
                    $ptitle = & $resolveP $pn.title
                    if ([string]$pn.type -eq 'stat') { if ($ptitle -match '^partial \S ') { $okWords++ } else { $bad.Add("$at : a tile over a partial basis has the title '$ptitle' (it must START with the partial mark)") } }
                    elseif ($ptitle -match '(?i)partly collected$') { $okWords++ } else { $bad.Add("$at : a table or chart over a partial basis has the title '$ptitle' (it must end with the partly collected mark)") }
                    continue
                }
                $judged++
                $at = "$Label / $($dash.title) / $id ($($pn.type)) over $($worst -join ', ')"
                try { $rows = @(& $run $pn) } catch { $bad.Add("$at : the query failed: $($_.Exception.Message)"); continue }
                # the text a hidden variable puts into the title: the variable's one row, run on this store (Grafana interpolates a title; it does not interpolate a no-value text)
                $resolve = { param($text) foreach ($m in [regex]::Matches([string]$text, '\$\{([A-Za-z0-9_]+)\}')) { $v = @($dash.templating.list | Where-Object { $_.name -eq $m.Groups[1].Value })[0]; $r = if ($v) { @(Invoke-MggQuery -Store $st -Sql ([string]$v.query)) } else { @() }; $text = ([string]$text).Replace($m.Value, $(if ($r.Count) { [string]$r[0].__text } else { '${' + $m.Groups[1].Value + '}' })) }; [string]$text }
                switch ([string]$pn.type) {
                    'stat' {
                        # a tile says SHORT words (two or three, at most 16 characters), never a number, a dash, a blank or a whole sentence
                        $v = $(if ($rows.Count) { $rows[0].PSObject.Properties['Value'].Value } else { $null })
                        if ($noKey.Count -and ([string]$v) -ceq $script:PdTexts.NothingChosen) { $okWords++ }      # nothing could be chosen (no key on this store): "nothing chosen" is right, the variable's empty state was judged above
                        elseif ((IsWords $v) -and ([string]$v).Length -le 16 -and ([string]$v) -match '(?i)collected') { $okWords++ } else { $bad.Add("$at : a tile shows '$v' (not the short words of a view that was not collected)") }
                    }
                    default {
                        # a table, a chart, a time series, a strip: no row (a strip: every part empty), AND the title says "not collected" once the hidden variable is resolved on this store, AND the static no-value text holds no variable
                        $drawn = @($rows | Where-Object { @($_.PSObject.Properties | Where-Object { $_.Name -ne 'Strip' -and -not (IsEmptyValue $_.Value) }).Count })
                        $title = & $resolve $pn.title
                        $nv = [string]$pn.fieldConfig.defaults.noValue
                        if ($drawn.Count) { $bad.Add("$at : it still draws $($drawn.Count) row(s) (a fake row or a bare figure)") }
                        elseif ($title -notmatch '(?i)not collected') { $bad.Add("$at : it is mute: no row, and its title resolves to '$title' (no 'not collected')") }
                        elseif ($title -match '\$\{') { $bad.Add("$at : its title keeps a variable: '$title'") }
                        elseif ($nv -match '\$\{' -or $nv -notmatch '[A-Za-z]' -or $nv -match '(?i)\b(no data|no rows|nothing matches)\b') { $bad.Add("$at : its static no-value text is '$nv' (it must be true in every state, and hold no variable)") }
                        else { $okWords++ }
                    }
                }            }
        }
    } finally { Close-MggStore -Store $st }
    @{ Bad = @($bad); Judged = $judged; Skipped = $skipped; Said = $okWords; Chosen = $chosen; EmptyOk = $emptyOk }
}
try {
    if (-not $DemoDb) {
        $DemoDb = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $DemoDb)
        $o = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale 0.5 -DriverPath $DriverPath 2>&1 | Out-String
        Check 'G0 a demo store is built' ((Test-Path -LiteralPath $DemoDb) -and $LASTEXITCODE -eq 0) $o
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $DemoDb -Destination $base
    $found = @{}
    foreach ($pack in $PacksCovered) {
        $defFiles = @(Get-ChildItem -LiteralPath (Join-Path $root "reports\$pack") -Filter '*.pages.psd1' -File | Sort-Object Name)
        $genDir = $(if ($GeneratedRoot) { Join-Path $GeneratedRoot $pack } else { Join-Path $root "reports\$pack\grafana-generated" })
        Check "G1 $pack`: the definition and the generated pages are in the tree" ($defFiles.Count -ge 1 -and (Test-Path -LiteralPath $genDir) -and @(Get-ChildItem -LiteralPath $genDir -Filter *.json).Count -ge 1) "$($defFiles.Count) definition files, $genDir"
        if (-not $defFiles.Count -or -not (Test-Path -LiteralPath $genDir)) { continue }
        $defs = @($defFiles | ForEach-Object { Read-PdDefinitionFile $_.FullName })
        $j = $(if ($defs.Count -gt 1) { Join-PdDefinitions $defs @($defFiles | ForEach-Object Name) } else { @{ Definition = $defs[0]; Errors = @() } })
        Check "G1b $pack`: the definition files agree on every need, dimension and view table they share" ($j.Errors.Count -eq 0) ($j.Errors -join ' | ')
        $def = $j.Definition
        $dashes = @(Get-ChildItem -LiteralPath $genDir -Filter *.json | Sort-Object Name | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -Depth 100 })
        if ($pack -eq 'licences') {
            $fxd = @(New-FixtureDashboards $def $base)
            Check "G1c $pack`: the test's own page with a query variable (a person to choose) is generated and has the nothing-chosen line" ($fxd.Count -eq 1 -and @(Get-GfFlatPanels $fxd[0].panels | Where-Object { [string]$_.description -eq 'mgg-nothing-chosen' }).Count -eq 1 -and @($fxd[0].templating.list | Where-Object { $_.type -eq 'query' -and [int]$_.hide -eq 0 }).Count -ge 1) "$($fxd.Count)"
            $dashes = @($dashes) + $fxd
        }
        $clock = @($dashes | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { foreach ($tg in @($pn.targets)) { [string]$tg.rawQueryText } } } | Where-Object { $_ -match '(?i)\b(date|datetime|time|julianday)\s*\(\s*''now''|strftime\s*\([^)]*''now''|current_(timestamp|date|time)|unixepoch\s*\(\s*\)' })
        Check "G2 $pack`: no generated query reads the wall clock" ($clock.Count -eq 0) ($clock | Select-Object -First 2)
        $feeds = @(Rows $base "SELECT DISTINCT Feed FROM Mgg_PackFeed WHERE Pack = '$pack' AND Feed IS NOT NULL ORDER BY Feed" | ForEach-Object { [string]$_.Feed })
        Check "G3 $pack`: the pack declares feeds (Mgg_PackFeed)" ($feeds.Count -ge 1) "$($feeds.Count)"
        # the store with every feed complete: figures over complete views, no words
        $r0 = Test-Pack $pack $base 'all complete' $def $dashes @()
        Check "G4 $pack`: on the store with every feed complete no visual is judged (no view is not collected), so nothing says words where the data is good" ($r0.Judged -eq 0) "$($r0.Judged) judged"
        $states = @(foreach ($f in $feeds) { foreach ($s in 'NeverAttempted', 'Failed') { @{ Feeds = @($f); State = $s; Label = "$f $s" } } })
        $states += @{ Feeds = $feeds; State = 'NeverAttempted'; Label = 'ALL feeds NeverAttempted' }
        $judged = 0; $said = 0; $skipped = 0; $allBad = @(); $chosenN = 0; $emptyN = 0
        foreach ($s in $states) {
            $db = Join-Path $tmp 'state.db'; Copy-Item -LiteralPath $base -Destination $db -Force
            WithStore $db { param($stx) foreach ($f in $s.Feeds) { $null = Set-MggDemoFeedState -Store $stx -Feed $f -State $s.State }; foreach ($r in @($pack, 'home')) { $null = Update-MggKeptResults -Store $stx -Report $r -Force } }
            $r = Test-Pack $pack $db $s.Label $def $dashes @()
            $judged += $r.Judged; $said += $r.Said; $chosenN += $r.Chosen; $emptyN += $r.EmptyOk; $skipped = $r.Skipped; $allBad += $r.Bad
            Remove-Item -LiteralPath $db -Force -ErrorAction SilentlyContinue
        }
        $found[$pack] = @{ Judged = $judged; Said = $said; Bad = $allBad; States = $states.Count }
        Check "G5 $pack`: $($states.Count) states (each of $($feeds.Count) feeds never attempted and failed, then all never attempted), $judged visual judgements over a view that is not collected, $skipped visuals opt out (Basis = 'off'): every one says words, never a bare figure, a dash or nothing" ($allBad.Count -eq 0 -and $judged -gt 0) (($allBad | Select-Object -First 12) -join "`n      ")
        if ($allBad.Count) { Write-Host "      $($allBad.Count) findings; kinds: " ((($allBad | ForEach-Object { if ($_ -match '\((stat|table|barchart|timeseries)\)') { $Matches[1] } }) | Group-Object | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', ') }
        Write-Host "      judged $judged, said words $said, bad $($allBad.Count), opt-outs $skipped, keys chosen $chosenN, empty variables judged $emptyN"
    }
}
finally { if (-not $KeepTemp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
Write-Host ''
Write-Host "Test-GeneratedPagesNotCollected: $script:pass passed, $script:fail failed"
exit $script:fail
