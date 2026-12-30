# PackPages.ps1 - the checks that every pack with GENERATED pages shares (tests\Test-IdentityDashboards.ps1, Test-PowerBiDashboards.ps1, Test-ServiceDashboards.ps1, Test-MailboxDashboards.ps1, Test-RoomDashboards.ps1).
# Dot-sourced; it is a helper, not a suite. The caller defines Check (name, ok, detail) and has loaded the store module, tools\lib\GrafanaInterpolation.ps1, tools\lib\PageDef*.ps1, tools\lib\DashboardRules.ps1,
# tools\lib\ViewMentions.ps1, src\lib\Mgg.PackDashboards.ps1 and tests\PageFigures.ps1.
#
# What a pack with generated pages must show, per reports\<pack>\<pack>.pages.psd1 and tests\pages\<pack>.checks.psd1 (tests\pages\CHECKS.md):
#   the pages of the definition exist as dashboards, one each, with the uid of the pack and the page; the dashboards are the pack's set (no hand-made folder);
#   "Data as of" holds on every page; every panel query runs on a demo store in every state of its variables; no query names a view twice;
#   the figures that must agree do agree (Sums, Equal), the two rules of the checks file hold; no entry of the checks or expected files is stale.
Set-StrictMode -Off
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

function Get-PpSlug([string]$Text) { (($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')) }

# A page is named in the checks file by the name of the author's working file (pack-page): the slug of its Name (service-action-list) or of its topic (powerbi-published-to-web); both are accepted.
# the pages of a pack: one entry per page of the definition with its dashboard (parsed JSON) read from reports\<pack>\grafana-generated
function Get-PpPages([string]$Root, [string]$Pack, $Def) {
    $dir = Join-Path $Root "reports\$Pack\grafana-generated"
    $byTitle = @{}
    foreach ($f in @(Get-ChildItem -LiteralPath $dir -Filter *.json -File -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $d = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 100
        $byTitle[[string]$d.title] = @{ Dash = $d; Path = $f.FullName; File = $f.Name }
    }
    $out = [System.Collections.Generic.List[object]]::new()
    foreach ($pg in @($Def.Pages)) {
        $title = "$($Def.Title): $($pg.Name)"
        $suffix = $(if ($pg.Topic) { [string]$pg.Topic } else { Get-PpSlug ([string]$pg.Name) })
        $hit = $byTitle[$title]
        $out.Add(@{ Name = [string]$pg.Name; Slug = ('{0}-{1}' -f $Pack, (Get-PpSlug ([string]$pg.Name))); Slugs = @(('{0}-{1}' -f $Pack, (Get-PpSlug ([string]$pg.Name))), ('{0}-{1}' -f $Pack, $suffix) | Select-Object -Unique); Suffix = $suffix; Uid = "mggp_${Pack}_$suffix"; Title = $title; Hidden = [bool]$pg.Hidden; Dash = $hit.Dash; Path = $hit.Path; File = $hit.File })
    }
    @($out)
}

# the first number of a text ("6,150 EUR" -> 6150, "2,372" -> 2372); $null when it is words
function ConvertTo-PpNumber($Text) {
    $t = ([string]$Text).Trim()
    if ($t -match '^([-+]?\d[\d,]*(?:\.\d+)?)') { return [double](($Matches[1]) -replace ',', '') }
    $null
}

# what one visual of a page shows on a store: Value (the first value of a tile), Rows (all rows of a table or chart); $null when the visual is not on the page
function Get-PpVisual($Page, [string]$Id, $Store, $Cache) {
    if (-not $Cache.ContainsKey($Page.Uid)) { $Cache[$Page.Uid] = @{ Vals = (Get-PfValues $Page.Dash $Store); Panels = @(Get-GfFlatPanels $Page.Dash.panels) } }
    $c = $Cache[$Page.Uid]
    $cand = @($c.Panels | Where-Object { [string]$_.description -match ('^\[' + [regex]::Escape($Id) + '\] Source:') })
    if (-not $cand.Count) { return $null }
    $pn = @($cand | Sort-Object { @{ stat = 0; table = 1; barchart = 2; timeseries = 3 }[[string]$_.type] })[0]
    $sql = Expand-GfQuery ([string]$pn.targets[0].rawQueryText) $c.Vals 0 4102444800000
    $rows = @(Invoke-MggQuery -Store $Store -Sql $sql)
    $val = $null; $last = @()
    if ($rows.Count) {
        $props = @($rows[0].PSObject.Properties)
        $val = $(if ($rows[0].PSObject.Properties['Value']) { $rows[0].PSObject.Properties['Value'].Value } else { $props[0].Value })
        $last = @($rows | ForEach-Object { @($_.PSObject.Properties)[-1].Value })
    }
    @{ Type = [string]$pn.type; Value = $val; Rows = $rows.Count; LastColumn = $last }
}

# one side of an Equal entry: @{ File; Id } | @{ StatusView; Topic } | @{ Sum = @( @{File;Id}, ... ) }. Returns @{ Number; Text; Words; Missing }
function Get-PpSide($Side, $Pages, $Store, $Cache, [string]$Pack) {
    if ($Side.Sum) {
        $n = 0.0; $words = 0
        foreach ($s in $Side.Sum) { $r = Get-PpSide $s $Pages $Store $Cache $Pack; if ($r.Missing) { return $r }; if ($null -eq $r.Number) { $words++ } else { $n += $r.Number } }
        return @{ Number = $n; Text = [string]$n; Words = $words; Missing = $false }
    }
    if ($Side.StatusView) {
        $row = @(Invoke-MggQuery -Store $Store -Sql ("SELECT Figure FROM {0} WHERE Topic = '{1}'" -f ('"' + $Side.StatusView + '"'), ([string]$Side.Topic).Replace("'", "''")))
        if (-not $row.Count) { return @{ Missing = $true; Why = "no row of $($Side.StatusView) for topic $($Side.Topic)" } }
        $t = [string]$row[0].Figure
        return @{ Number = (ConvertTo-PpNumber $t); Text = $t; Words = 0; Missing = $false }
    }
    $pg = @($Pages | Where-Object { $_.Slugs -contains [string]$Side.File })[0]
    if (-not $pg) { return @{ Missing = $true; Other = $true; Why = "page $($Side.File) is not a page of pack $Pack" } }
    $v = Get-PpVisual $pg ([string]$Side.Id) $Store $Cache
    if (-not $v) { return @{ Missing = $true; Why = "page $($Side.File) has no visual $($Side.Id)" } }
    @{ Number = (ConvertTo-PpNumber $v.Value); Text = [string]$v.Value; Words = 0; Missing = $false }
}

# one Sums entry: Status ok | bad | partial (a part says words, so no figure to add) | stale (names a page or visual the pack does not have)
function Test-PpSum($s, $Pages, $Store, $Cache) {
    $pg = @($Pages | Where-Object { $_.Slugs -contains [string]$s.File })[0]
    if (-not $pg) { return @{ Status = 'stale'; Text = "Sums: no page $($s.File)" } }
    $par = Get-PpVisual $pg ([string]$s.Parent) $Store $Cache
    if (-not $par) { return @{ Status = 'stale'; Text = "Sums: $($s.File) has no visual $($s.Parent)" } }
    $pn = ConvertTo-PpNumber $par.Value
    $sum = 0.0; $words = 0
    if ($s.PartsOfChart) {
        $ch = Get-PpVisual $pg ([string]$s.PartsOfChart) $Store $Cache
        if (-not $ch) { return @{ Status = 'stale'; Text = "Sums: $($s.File) has no chart $($s.PartsOfChart)" } }
        foreach ($v in $ch.LastColumn) { $x = ConvertTo-PpNumber $v; if ($null -ne $x) { $sum += $x } }
    } else {
        foreach ($id in @($s.Parts)) {
            $pv = Get-PpVisual $pg ([string]$id) $Store $Cache
            if (-not $pv) { return @{ Status = 'stale'; Text = "Sums: $($s.File) has no visual $id" } }
            $x = ConvertTo-PpNumber $pv.Value; if ($null -eq $x) { $words++ } else { $sum += $x }
        }
    }
    if ($null -eq $pn -or $words) { return @{ Status = 'partial'; Text = '' } }
    if ([math]::Abs($pn - $sum) -ge 0.5) { return @{ Status = 'bad'; Text = "$($s.File) $($s.Parent) = $pn, the parts add up to $sum ($($s.Says))" } }
    @{ Status = 'ok'; Text = '' }
}
# every check of a pack with generated pages. $Def = Get-PfDefinition's Definition; $Visuals = its Visuals.
function Invoke-PackPageChecks {
    param([string]$Pack, [string]$Root, [string]$StorePath, [string]$DriverPath, [string]$Overview, [string]$Actions, [int]$MinPages, [string]$Forbidden, [string]$ForbiddenSays)
    $gd = Get-PfDefinition $Root $Pack
    Check "P1 $Pack`: the definition reports\$Pack\$Pack.pages.psd1 reads as data and has pages" ($null -ne $gd -and @($gd.Definition.Pages).Count -ge $MinPages) "$(@($gd.Definition.Pages).Count) pages"
    if (-not $gd) { return }
    $def = $gd.Definition; $vis = $gd.Visuals
    $set = Get-MggPackDashboardSet -PackPath (Join-Path $Root "reports\$Pack")
    Check "P2 $Pack`: the pack is switched: no reports\$Pack\grafana, the set is the generated one, $(@($def.Pages).Count) dashboards, one per page, no note" ($set.Source -eq 'grafana-generated' -and -not (Test-Path -LiteralPath (Join-Path $Root "reports\$Pack\grafana")) -and @($set.Files).Count -eq @($def.Pages).Count -and -not $set.Note) "$($set.Source) $(@($set.Files).Count)"
    $pages = @(Get-PpPages $Root $Pack $def)
    $missing = @($pages | Where-Object { -not $_.Dash })
    Check "P3 $Pack`: every page of the definition has its dashboard (title '$($def.Title): <page>')" ($missing.Count -eq 0) (($missing | ForEach-Object Title) -join ', ')
    $pages = @($pages | Where-Object { $_.Dash })
    $uids = @($pages | ForEach-Object { [string]$_.Dash.uid })
    Check "P4 $Pack`: the uid of every dashboard is mggp_${Pack}_<page>, unique; the Overview is $Overview and the Action list is $Actions" (@($pages | Where-Object { $_.Dash.uid -ne $_.Uid }).Count -eq 0 -and ($uids | Select-Object -Unique).Count -eq $uids.Count -and $uids -contains $Overview -and $uids -contains $Actions) (($pages | Where-Object { $_.Dash.uid -ne $_.Uid } | ForEach-Object { "$($_.Dash.uid) vs $($_.Uid)" } | Select-Object -First 3) -join ', ')
    Check "P5 $Pack`: every dashboard is tagged mgg and mgg-generated, schema version 39, has a description (its question) and a data source variable ds, and names no hard-coded data source" (@($pages | Where-Object { -not ($_.Dash.tags -contains 'mgg' -and $_.Dash.tags -contains 'mgg-generated' -and $_.Dash.schemaVersion -eq 39 -and [bool]$_.Dash.description -and @($_.Dash.templating.list)[0].name -eq 'ds' -and @($_.Dash.templating.list)[0].type -eq 'datasource') }).Count -eq 0)
    Check "P6 $Pack`: no old uid (mgg-id-, mgg-mbx-, mgg-room-, mgg-svc-) is left in a dashboard of the pack" (@($pages | Where-Object { [IO.File]::ReadAllText($_.Path) -match '"/d/mgg-(id|mbx|room|svc)-' }).Count -eq 0)
    # ---- the store
    $ppSt = Open-MggStore -Path $StorePath -DriverPath $DriverPath -ReadOnly
    try {
        $run = { param($sql) @(Invoke-MggQuery -Store $ppSt -Sql $sql) }
        $viewNames = @($(foreach ($r in (& $run "SELECT name FROM sqlite_master WHERE type = 'view'")) { [string]$r.name }))
        # ---- D1 "Data as of" and the queries
        $vdefs = Get-MggViewDefinitions $Root; $t2f = @{}
        foreach ($r in (& $run 'SELECT Feed, TableName FROM FeedTable')) { $k = ([string]$r.TableName).ToLowerInvariant(); if (-not $t2f.ContainsKey($k)) { $t2f[$k] = @() }; $t2f[$k] += [string]$r.Feed }
        $d1 = @(); $twice = @(); $forb = @(); $failing = @(); $nPanels = 0; $nRuns = 0
        $runOne = { param($sql, $type, $tc) try { $rr = @(Invoke-MggQuery -Store $ppSt -Sql $sql); @{ Ok = $true; Rows = $rr.Count; Error = '' } } catch { @{ Ok = $false; Rows = 0; Error = $_.Exception.Message } } }
        foreach ($pg in $pages) {
            foreach ($x in @(Test-MggDataAsOfRule $pg.Dash $pg.File $vdefs $t2f)) { $d1 += $x }
            foreach ($q in @(Get-MggDashboardQueries $pg.Dash)) { $nPanels++; $rep = @(Get-MggRepeatedViews -Sql ([string]$q.Sql) -Views $viewNames); if ($rep.Count) { $twice += "$($pg.File): $($q.Where): $($rep -join ', ')" }; if ($Forbidden -and ([string]$q.Sql) -match $Forbidden) { $forb += "$($pg.File): $($q.Where)" } }
            foreach ($rec in @(Invoke-GfDashboardStates $pg.Dash $run $runOne)) { $nRuns++; if (-not $rec.Ok) { $failing += "$($pg.File) / $($rec.Panel) / $($rec.State): $($rec.Error)" } }
        }
        Check "D1 $Pack`: rule D1 holds on all $($pages.Count) pages: Data as of is one panel with the three fields, and the feeds it lists are the feeds the page's queries read" ($d1.Count -eq 0) (($d1 | Select-Object -First 3) -join ' | ')
        Check "D2 $Pack`: no statement of the pack's $nPanels queries names a view twice (the rule of SQLite 3.54.1)" ($twice.Count -eq 0) (($twice | Select-Object -First 3) -join ' | ')
        if ($Forbidden) { Check "D4 $Pack`: $ForbiddenSays ($nPanels queries)" ($forb.Count -eq 0) (($forb | Select-Object -First 3) -join ' | ') }
        Check "D3 $Pack`: every panel and variable query runs on the demo store, in every state of its variables ($nRuns runs)" ($failing.Count -eq 0 -and $nRuns -gt 100) (($failing | Select-Object -First 3) -join ' | ')
        # ---- the checks file
        $cf = Join-Path (Join-Path $Root 'tests\pages') "$Pack.checks.psd1"
        Check "C0 $Pack`: tests\pages\$Pack.checks.psd1 is there" (Test-Path -LiteralPath $cf)
        if (Test-Path -LiteralPath $cf) {
            $checks = Import-PowerShellDataFile -LiteralPath $cf -SkipLimitCheck
            $cache = @{}; $stale = @(); $sumBad = @(); $sumOk = 0; $sumPart = 0; $eqBad = @(); $eqOk = 0; $eqNot = 0
            $pageSlugs = @($pages | ForEach-Object { $_.Slug })
            foreach ($s in @($checks.Sums)) {
                $r = Test-PpSum $s $pages $ppSt $cache
                switch ($r.Status) { 'stale' { $stale += $r.Text } 'partial' { $sumPart++ } 'bad' { $sumBad += $r.Text } default { $sumOk++ } }
            }
            # CONTROL: the first sum with a figure, with its first part counted twice, does not add up and is found; the same sum as it is does
            $ctl = @($checks.Sums | Where-Object { $_.Parts.Count -ge 1 -and -not $_.PartsOfChart })[0]
            if ($ctl) {
                $plant = @{ File = $ctl.File; Parent = $ctl.Parent; Parts = @($ctl.Parts) + @($ctl.Parts[0]); Says = 'planted' }
                $rp = Test-PpSum $plant $pages $ppSt $cache; $ro = Test-PpSum $ctl $pages $ppSt $cache
                Check "C2 CONTROL $Pack`: a planted sum with a part counted twice is found ($($rp.Status)); the real one is not ($($ro.Status))" (($rp.Status -eq 'bad' -or $rp.Status -eq 'partial') -and $ro.Status -ne 'bad')
            }            foreach ($e in @($checks.Equal)) {
                $a = Get-PpSide $e.A $pages $ppSt $cache $Pack; $b = Get-PpSide $e.B $pages $ppSt $cache $Pack
                if ($a.Missing -or $b.Missing) { if ($a.Other -or $b.Other) { $eqNot++ } else { $stale += "Equal '$($e.Name)': $($a.Why) $($b.Why)" }; continue }
                if ($null -eq $a.Number -or $null -eq $b.Number) { if ([string]$a.Text -ceq [string]$b.Text) { $eqOk++ } else { $eqBad += "$($e.Name): '$($a.Text)' against '$($b.Text)'" }; continue }
                if ([math]::Abs($a.Number - $b.Number) -ge 0.5) { $eqBad += "$($e.Name): $($a.Text) against $($b.Text)" } else { $eqOk++ }
            }
            Check "C1 $Pack`: every Sums entry names a page and visuals the definition has, every Equal side too ($(@($checks.Sums).Count) sums, $(@($checks.Equal).Count) equal; stale = fails)" ($stale.Count -eq 0) (($stale | Select-Object -First 3) -join ' | ')
            Check "C2 $Pack`: a breakdown next to its total adds up on screen: $sumOk of $(@($checks.Sums).Count) sums agree ($sumPart partly compared: a part says words)" ($sumBad.Count -eq 0) (($sumBad | Select-Object -First 3) -join ' | ')
            Check "C3 $Pack`: the same fact on two pages, or on a page and in the engine's own sentence, is the same number: $eqOk of $(@($checks.Equal).Count) equal ($eqNot not compared: a page of another pack)" ($eqBad.Count -eq 0) (($eqBad | Select-Object -First 3) -join ' | ')
            $ruleNames = @($checks.Rules | ForEach-Object { [string]$_.Check })
            Check "C4 $Pack`: the checks file carries the rules NoViewTwice and NeedNotOnOwnView" ($ruleNames -contains 'NoViewTwice' -and $ruleNames -contains 'NeedNotOnOwnView')
            # NeedNotOnOwnView: a Needs entry never looks at the view its own visual reads
            $own = @()
            foreach ($p in @($def.Pages)) { foreach ($row in @($p.Rows)) { foreach ($x in @($row)) {
                if ($x -isnot [System.Collections.IDictionary] -or -not $x.Id) { continue }
                $vw = @([string]$x.View, [string]$x.Source, [string]$x.Value.View | Where-Object { $_ })
                $names = @(@($x.Needs) + @(foreach ($c in @($x.Columns)) { @($c.Needs) }) | Where-Object { $_ })
                foreach ($n in $names) { $nd = $def.Needs[[string]$n]; if ($nd -and $nd.View -and $vw -contains [string]$nd.View) { $own += "$($x.Id) need $n reads $($nd.View)" } }
            } } }
            Check "C5 $Pack`: no Needs entry looks at the view its own visual reads ($($vis.Count) visuals)" ($own.Count -eq 0) (($own | Select-Object -First 3) -join ' | ')
        }
        # ---- the expected file: no stale entry
        $ef = Join-Path (Join-Path $Root 'tests\pages') "$Pack.expected.psd1"
        Check "C6 $Pack`: tests\pages\$Pack.expected.psd1 is there" (Test-Path -LiteralPath $ef)
        if (Test-Path -LiteralPath $ef) {
            $ex = @((Import-PowerShellDataFile -LiteralPath $ef -SkipLimitCheck).Entries)
            $suffixOf = @{}; foreach ($p in $pages) { $suffixOf[[string]$p.Name] = $p.Suffix }
            $badE = @($ex | Where-Object { -not $vis.ContainsKey([string]$_.VisualId) -or $suffixOf[[string]$vis[[string]$_.VisualId].Page] -ne [string]$_.Page -or [string]$_.Pack -ne $Pack })
            Check "C7 $Pack`: every one of the $($ex.Count) entries of the expected file names a visual of the definition on the page it says (none stale)" ($ex.Count -gt 0 -and $badE.Count -eq 0) (($badE | Select-Object -First 3 | ForEach-Object { "$($_.Page) $($_.VisualId)" }) -join ', ')
        }
    } finally { Close-MggStore -Store $ppSt }
}

# the whole suite of one pack: a demo store (built in a temp folder, scale 0.5, or -DemoDb), then the checks above. Returns the number of failed checks.
# A copy of the demo store in which one feed is never attempted or failed and the kept results of the given reports are rebuilt (what tests\PageFingerprint.ps1 does); returns the path of the copy.
function New-PpMissingFeedStore([string]$Base, [string]$Feed, [ValidateSet('NeverAttempted', 'Failed')][string]$State, [string[]]$Reports, [string]$Dir, [string]$Root, [string]$DriverPath) {
    Import-Module (Join-Path $Root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
    . (Join-Path $Root 'tools\lib\DemoCore.ps1')
    $copy = Join-Path $Dir ('missing-' + $Feed + '-' + $State + '.db'); Copy-Item -LiteralPath $Base -Destination $copy -Force
    $s = Open-MggStore -Path $copy -DriverPath $DriverPath
    try { $null = Set-MggDemoFeedState -Store $s -Feed $Feed -State $State; foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $s -Report $r -Force } } finally { Close-MggStore -Store $s }
    $copy
}
# what one visual shows on a store: its title with the hidden variables resolved on that store, its first value, its rows (filters on All as on $BasePath, the full store). $Dash = parsed dashboard JSON.
function Get-PpShown($Dash, [string]$Id, [string]$StorePath, [string]$BasePath, [string]$DriverPath) {
    $b = Open-MggStore -Path $BasePath -DriverPath $DriverPath -ReadOnly; $s = Open-MggStore -Path $StorePath -DriverPath $DriverPath -ReadOnly
    try {
        $vals = Get-PfValues $Dash $b
        $pn = @(Get-GfFlatPanels $Dash.panels | Where-Object { [string]$_.description -match ('^\[' + [regex]::Escape($Id) + '\] Source:') })[0]
        if (-not $pn) { return $null }
        $title = [string]$pn.title
        foreach ($m in [regex]::Matches($title, '\$\{([A-Za-z0-9_]+)\}')) { $v = @($Dash.templating.list | Where-Object { $_.name -eq $m.Groups[1].Value })[0]; $r = $(if ($v) { @(Invoke-MggQuery -Store $s -Sql ([string]$v.query)) } else { @() }); $title = $title.Replace($m.Value, $(if ($r.Count) { [string]$r[0].__text } else { '' })) }
        $rows = @(Invoke-MggQuery -Store $s -Sql (Expand-GfQuery ([string]$pn.targets[0].rawQueryText) $vals 0 4102444800000))
        @{ Title = $title; Value = $(if ($rows.Count) { [string]@($rows[0].PSObject.Properties)[0].Value } else { $null }); Rows = $rows.Count }
    } finally { Close-MggStore -Store $s; Close-MggStore -Store $b }
}
function Invoke-PackPageSuite {
    param([string]$Pack, [string]$Root, [string]$DriverPath, [string]$DemoDb, [string]$Overview, [string]$Actions, [int]$MinPages, [string]$Forbidden, [string]$ForbiddenSays, [scriptblock]$Extra)
    if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $Root 'lib') 'sqlite' }
    if (-not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; return 0 }
    Import-Module (Join-Path $Root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
    foreach ($f in 'PageDefTheme', 'PageDefSqlite', 'PageDefValidate') { . (Join-Path $Root "tools\lib\$f.ps1") }
    . (Join-Path $Root 'tools\lib\GrafanaInterpolation.ps1'); . (Join-Path $Root 'tools\lib\DashboardRules.ps1'); . (Join-Path $Root 'tools\lib\ViewMentions.ps1'); . (Join-Path $Root 'src\lib\Mgg.PackDashboards.ps1')
    $script:pass = 0; $script:fail = 0
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-pp-' + $Pack + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $tmp
    try {
        if (-not $DemoDb) {
            $DemoDb = Join-Path $tmp 'demo.db'
            $o = & (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $Root 'tools\New-MggDemoStore.ps1') -Output $DemoDb -Scale 0.5 -DriverPath $DriverPath 2>&1 | Out-String
            Check 'S0 a small demo store is built (invented data)' ((Test-Path -LiteralPath $DemoDb) -and $LASTEXITCODE -eq 0) $o
        }
        if (Test-Path -LiteralPath $DemoDb) { Invoke-PackPageChecks -Pack $Pack -Root $Root -StorePath $DemoDb -DriverPath $DriverPath -Overview $Overview -Actions $Actions -MinPages $MinPages -Forbidden $Forbidden -ForbiddenSays $ForbiddenSays }
        if ((Test-Path -LiteralPath $DemoDb) -and $Extra) { & $Extra $DemoDb $DriverPath $tmp $Root }
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    Write-Host ''
    Write-Host "Test-$Pack`: $script:pass passed, $script:fail failed"
    $script:fail
}