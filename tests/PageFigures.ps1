# PageFigures.ps1 - shared functions of the suites that judge what a page shows when a feed is missing (tests\Test-PlainFiguresHold.ps1) and of the pack page suites (tests\Test-<Pack>Dashboards.ps1).
# Dot-sourced by them. It is a helper, not a suite: the runner (tools\Invoke-MggTests.ps1) runs Test-*.ps1 only. No store is opened here.
#
# THE WORDS OF THE RULE (from the hand-over of the five generated packs, docs\page-definition.md):
#   a visual is found by the id in its panel description, "[<id>] Source:", on a dashboard of a given uid (never by title or panel id)
#   a TILE (stat) says WORDS when its first value has three letters in a row, no digit, and is not "nothing matches" / "nothing chosen"; otherwise it shows a FIGURE; a figure whose title,
#     after leading circles and blanks, starts with "partial" is MARKED, any other figure is PLAIN
#   a TABLE, bar chart, time series or strip says WORDS when its title ends "not collected", or when it has no rows while the full store had rows, or no rows and the sentence panel under it has text;
#     it is MARKED when its title ends "partly collected" or starts with "partial"; otherwise it is PLAIN
#   a PLAIN tile is unchanged when its value text equals the value on the full store; a PLAIN table or chart is unchanged when its row count and the hash of all its rows equal the full store's
Set-StrictMode -Off

$script:PfStatusViews = @('Mgg_RuleState', 'Room_TrendState')

# the first text of a tile that is words, not a figure
function Test-PfWords($Value) {
    $v = [string]$Value
    if ($v -notmatch '[A-Za-z]{3}') { return $false }
    if ($v -match '\d') { return $false }
    $t = $v.Trim().ToLowerInvariant()
    -not ($t -eq 'nothing matches' -or $t -eq 'nothing chosen')
}

# the class of a visual record on a store with a feed missing: words | figure-partial | figure. $Full = the same visual on the full store (or $null)
function Get-PfClass($R, $Full) {
    $t = ([string]$R.Title).Trim(); $t2 = ($t -replace '^[^\w]*', '')
    if ($R.Type -eq 'stat') {
        if (Test-PfWords $R.Value) { return 'words' }
        if ($t2 -imatch '^partial') { return 'figure-partial' }
        return 'figure'
    }
    if ($t -imatch 'not collected\s*$') { return 'words' }
    $partlyEnd = ($t -imatch 'partly collected\s*$')
    if ($R.WordsText -and [int]$R.Rows -eq 0 -and -not $partlyEnd) { return 'words' }
    if ($Full -and [int]$R.Rows -eq 0 -and [int]$Full.Rows -gt 0 -and -not $partlyEnd) { return 'words' }
    if ($t2 -imatch '^partial' -or $partlyEnd) { return 'figure-partial' }
    'figure'
}

# does this visual show something other than on the full store (a figure compared as text, a table or chart as row count and hash)
function Test-PfDiffers($R, $Full) {
    if ($R.Type -eq 'stat') { return ([string]$R.Value -cne [string]$Full.Value) }
    ([int]$R.Rows -ne [int]$Full.Rows -or [string]$R.Hash -cne [string]$Full.Hash)
}

# the key of a visual across stores: dashboard uid + visual id + panel type. A dashboard without visual ids (a hand-made one) gets uid + "#" + title + type + the number of the panel among equal ones
function Get-PfKey($R) { if ($R.Id) { '{0}|{1}|{2}' -f $R.Uid, $R.Id, $R.Type } else { '{0}|#{1}|{2}|{3}' -f $R.Uid, $R.Title, $R.Type, $R.Nth } }

# visuals of a pack definition by Id: Kind, Basis, View, Source, Page (topic). Needs tools\lib\PageDefValidate.ps1 (Read-PdDefinitionFile, Join-PdDefinitions) loaded.
function Get-PfDefinition([string]$Root, [string]$Pack) {
    $files = @(Get-ChildItem -LiteralPath (Join-Path $Root "reports\$Pack") -Filter '*.pages.psd1' -File | Sort-Object Name)
    if (-not $files.Count) { return $null }
    $defs = @($files | ForEach-Object { Read-PdDefinitionFile $_.FullName })
    if ($defs.Count -gt 1) { $j = Join-PdDefinitions $defs @($files | ForEach-Object Name); $def = $j.Definition } else { $def = $defs[0] }
    $vis = @{}
    foreach ($p in @($def.Pages)) { foreach ($row in @($p.Rows)) { foreach ($x in @($row)) {
        if ($x -isnot [System.Collections.IDictionary] -or -not $x.Id) { continue }
        $vis[[string]$x.Id] = @{ Kind = [string]$x.Kind; Basis = $x.Basis; View = [string]$x.View; Source = [string]$x.Source; Topic = [string]$p.Topic; Page = [string]$p.Name }
    } } }
    @{ Definition = $def; Visuals = $vis }
}

# what a figure may do without a word, because it is status by design: verdict strips, the About page, visuals the definition opts out of (Basis = 'off'), tables over the rule state
function Get-PfExclusion($R, $DefVisuals) {
    if (-not $R.Id) { return $null }
    $d = $DefVisuals[[string]$R.Id]
    if ($R.Dash -like '*-data-age') { return 'freshness' }
    if (-not $d) { return $null }
    if ($d.Kind -eq 'Verdict' -or $R.Id -match '\.0$') { return 'verdict' }
    if ($d.Basis -is [string] -and $d.Basis -ceq 'off') { return 'basis-off' }
    if ($d.View -in $script:PfStatusViews -or $d.Source -in $script:PfStatusViews) { return 'status-table' }
    $null
}

# GATE ONE on records: the plain figures of the state store that differ from the full store. Returns @{ Compared; Differing = @(records) }. Excluded visuals are not compared.
# $State, $Full: record lists. $DefVisuals: the visuals of the pack definition (Get-PfDefinition .Visuals) for the exclusions, $null for none; -HandMade: a dashboard without ids, only the "Data as of" titles are left out. Words never count; a marked figure may differ.
function Find-PfUnderMarked($State, $Full, $DefVisuals, [switch]$HandMade) {
    $fm = @{}; foreach ($b in $Full) { $fm[(Get-PfKey $b)] = $b }
    $compared = 0; $diff = [System.Collections.Generic.List[object]]::new(); $excl = 0
    foreach ($r in $State) {
        $b = $fm[(Get-PfKey $r)]
        if (-not $b) { continue }
        if ((Get-PfClass $r $b) -ne 'figure') { continue }
        if ($HandMade) { if ([string]$r.Title -match '^Data as of') { $excl++; continue } } elseif ($DefVisuals -and (Get-PfExclusion $r $DefVisuals)) { $excl++; continue }
        $compared++
        if (Test-PfDiffers $r $b) { $diff.Add($r) }
    }
    @{ Compared = $compared; Differing = @($diff); Excluded = $excl }
}

# the visuals of one dashboard object (a parsed JSON): Id, panel, hidden-variable list. A visual is a panel whose description starts "[<id>] Source:".
function Get-PfVisualPanels($Dash, $FlatPanels) {
    foreach ($pn in $FlatPanels) {
        $d = [string]$pn.description
        if ($d -match '^\[([^\]]+)\] Source:') { [pscustomobject]@{ Id = $Matches[1]; Panel = $pn } }
    }
}

# the values of the variables of a GENERATED dashboard on a store: every filter on All; a page that asks for a choice (it carries the "nothing chosen" panel) gets the first key its query variable offers.
# Needs tools\lib\GrafanaInterpolation.ps1 (New-GfAll, Expand-GfQuery, Get-GfFlatPanels) and the store module.
function Get-PfValues($Dash, $Store) {
    $vals = @{}
    foreach ($v in @($Dash.templating.list)) { if ($v.name -ne 'ds') { $vals[[string]$v.name] = New-GfAll ([string]$v.allValue) } }
    $needsChoice = (@(Get-GfFlatPanels $Dash.panels | Where-Object { [string]$_.description -eq 'mgg-nothing-chosen' }).Count -gt 0)
    foreach ($tv in @($Dash.templating.list)) {
        if (-not $needsChoice -or $tv.name -eq 'ds' -or $tv.name -like 'mggbasis*' -or $tv.type -ne 'query' -or [int]$tv.hide -ne 0) { continue }
        try { $opt = @(Invoke-MggQuery -Store $Store -Sql (Expand-GfQuery ([string]$tv.query) $vals 0 4102444800000)); if ($opt.Count) { $vals[[string]$tv.name] = @([string]$opt[0].__value) } } catch { }
    }
    $vals
}