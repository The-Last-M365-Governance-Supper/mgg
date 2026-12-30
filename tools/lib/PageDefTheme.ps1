# Theme of the Grafana generator (tools\New-MggGrafanaDashboards.ps1): the ONE place where a state becomes a colour, and where the layout constants live.
# The colours are the house colours that tools\lib\DashboardRules.ps1 enforces (green is good, amber needs a look, red is failing, blue is neutral, grey is no data).
# Dot-sourced; no state, no module. Nothing here is in the page definition file: the definition names states, never colours.
$script:PdStates = [ordered]@{
    good    = @{ Color = '#0aac23'; Glyph = [string][char]0x25CF }
    warn    = @{ Color = '#fbb315'; Glyph = [string][char]0x25CF }
    crit    = @{ Color = '#dc3c3d'; Glyph = [string][char]0x25CF }
    neutral = @{ Color = '#2370cd'; Glyph = [string][char]0x25CF }
}
$script:PdNoDataColor = '#a3a3a3'
$script:PdBarColor = '#2370cd'              # a gauge cell cannot take its colour from another column (see the Grafana section of docs\page-definition.md): one neutral colour
# Height classes of the format (S, M, L, XL) in Grafana grid rows (one row is about 38 px with its gap); the other kinds have their own default.
$script:PdHeights = @{ S = 4; M = 8; L = 11; XL = 14 }
$script:PdKindHeights = @{ Tile = 3; VerdictLead = 5; VerdictNormal = 4; Note = 2; Banner = 4; Chart = 8; Table = 11; Strip = 4 }
$script:PdNoteHeight = 2                    # the thin note panel under a visual (cut-table note, "note from topic", strip unit)
$script:PdGridWidth = 24
$script:PdRailWidth = 6                     # Grafana columns of the rail; the content takes the other 18, which is 1.5 columns per format column
$script:PdContentWidth = 18
$script:PdMaxTilesPerRow = 4                # house rule L2
$script:PdTableLimit = 50                   # rows a table query returns before it ends with the "Showing the first N of M rows" line
$script:PdSplitShare = 3                    # a split bar chart takes one third of the table's span (at least 2 format columns)
$script:PdHeadHeight = 3; $script:PdStatusHeight = 4
# sizes of the text inside a tile, in pixels. A figure without a size is scaled by Grafana to fill its panel, so a tile of any height becomes one huge number.
$script:PdTileValueSize = 28; $script:PdTileTextSize = 20; $script:PdSentenceSize = 14; $script:PdCaptionSize = 12
$script:PdCaptionMax = 3                    # the caption line above a visual: 1 row for a short one, never more than this
# the few fixed words the generator itself writes (house wording; the definition never holds them)
$script:PdTexts = @{ MoreThanOneUnit = 'more than one currency'; NoData = 'no data'; NoNote = 'no note'; NoUnit = 'no unit' }
$script:PdFooterFallback = 'Moises Governance Grid'
# words of the three-case rule for a figure over nothing (docs\dashboard-writing.md, "A count over nothing"): the source is collected and the count is truly zero: 0;
# the source is not collected or not set up: the words of the definition's Needs (never 0); a filter that matches nothing: NothingMatches (never 0).
$script:PdTexts.NothingMatches = 'nothing matches'
$script:PdTexts.NothingChosen = 'nothing chosen'
$script:PdTexts.NoRows = 'no rows'
$script:PdTexts.Signals = 'Signals, not proof.'                  # the fixed line of every page that lists findings or reclaim candidates
$script:PdTexts.CutLine = 'rows in all, scroll for the rest'
# rows a table shows without scrolling, from its height in grid rows (the formula of rule T1 in tools\lib\DashboardRules.ps1)
function Get-PdTableCap([int]$H) { [int][math]::Floor(($H * 30 + ($H - 1) * 8 - 80) / 36) }
$script:PdTexts.Total = 'Total'
$script:PdTexts.NoRailPages = 'no pages'                         # the rail of a file whose pages are all hidden (detail pages reached by a drill only)
# Grid rows a text panel needs so that its words are not cut: the estimate of house rule L1 (tools\lib\DashboardRules.ps1: a text line is 22 px, a grid row 38 px, a panel spends 40 px and
# one line on its frame, a grid column holds about 5.5 characters), turned round: the smallest height at which the rule finds room for the text. With -Lines a text of several lines
# takes whole lines of the panel, one or more per line of the text (a note that is a list); otherwise only the length counts. Never less than $Min.
# rows of the caption line above a visual: as few as its text needs at this width (about 8 characters a column at the caption size), 1 to PdCaptionMax
function Get-PdCaptionHeight([string]$Text, [int]$W) {
    $lines = [int][Math]::Ceiling($Text.Length / [double][Math]::Max(1, $W * 8))
    if ($lines -le 1) { 1 } elseif ($lines -le 2) { 2 } else { $script:PdCaptionMax }
}
function Get-PdTextHeight([string]$Text, [int]$W, [int]$Min, [switch]$Lines) {
    $need = [double]$Text.Length
    $parts = @($Text -split "`r?`n")
    if ($Lines -and $parts.Count -gt 1) { $perLine = [Math]::Max(1, [int][Math]::Floor($W * 5.5)); $n = 0; foreach ($ln in $parts) { $n += [Math]::Max(1, [int][Math]::Ceiling($ln.Length / [double]$perLine)) }; $need = $n * $W * 5.5 }
    $h = $Min
    while ([Math]::Floor((($h * 38 - 8 - 32) / 22 - 1) * $W * 5.5) -lt $need -and $h -lt 60) { $h++ }
    $h
}
# What a figure rests on (docs\reports.md, "What a figure rests on"): the kept tables a page reads for the default need of every tile, table, chart and strip. A page reads them as tables, at one cursor each.
$script:PdTexts.NotCollected = 'not collected - '      # the words of a table or a chart over a view whose basis is not collected, then the feeds in words
$script:PdTexts.PartialNote = 'partial - '            # the note beside a figure that stays while a feed it rests on, but not its main feed, is missing, then the feeds in words

$script:PdPartialLineHeight = 1
$script:PdTitleSeparator = ' ' + [string][char]0x00B7 + ' '         # between a title and the short words a hidden variable puts after it
$script:PdTexts.NothingToShow = 'nothing to show'   # the static no-value text of a table, chart or strip that rests on the basis: true in every state (a variable cannot be put in it)
$script:PdTexts.CellNoValue = '-'                 # the text of an empty cell in such a table: a dash, never 'nothing to show' repeated in every cell
# the state dot of a tile (StateFrom) is a coloured circle at the START of its title, through a hidden variable (one per status topic on the page): green, yellow, red, blue
$script:PdStateDots = [ordered]@{ good = [char]::ConvertFromUtf32(0x1F7E2); warn = [char]::ConvertFromUtf32(0x1F7E1); crit = [char]::ConvertFromUtf32(0x1F534); neutral = [char]::ConvertFromUtf32(0x1F535) }
# rows of a verdict strip from its content (one grid row for each line of the longest sentence; the old "lines + 1" and the old 4 and 5 are gone): the longest sentence the engine writes is about 140 characters (the licences sentences are up to 142); a grid column holds about 5.5 characters, so one row while the sentence fits one line at the width of the strip, two or more when it wraps
$script:PdVerdictChars = 140
$script:PdTexts.TimeRange = 'Opened directly, this page shows the last 90 days; the menu on the left opens it on the dates the data covers.'
$script:PdTexts.VariableEmpty = 'An empty list means the data behind it was not collected (see Data as of).'
$script:PdNarrowChartWidth = 9    # a bar chart narrower than this many Grafana columns (a third of the content is 6) gets a fixed value-axis width ...
$script:PdNarrowAxisPx = 64        # ... of this many pixels: room for "1,500,000" at the axis font; wider charts keep the automatic width
$script:PdRailSentenceChars = 70   # the longest sentence the rail shows; the full one is the hover text and the cell inspection
function Get-PdVerdictRows([int]$W) { [int][Math]::Ceiling($script:PdVerdictChars / ([Math]::Max(1, $W) * 5.5)) }      # the number of lines the longest sentence (PdVerdictChars) takes at this width, about 5.5 characters a grid column; the strip is that many grid rows high, no row is added (the old "lines + 1" is gone, see PdVerdictChars above)
# The sentence under a partly collected chart or strip (ShowSentence) is the FIRST sentence of the basis plus how many more there are (the whole text is in the description of the visual, the info mark): its length is
# bounded, so its height is known without reading the data. About 8 characters a grid column at the size of the line, 15 px a line, a panel of h rows is 38 h - 8 px.
$script:PdSentenceLineChars = 140
function Get-PdSentenceLineRows([int]$W) { $lines = [int][Math]::Ceiling($script:PdSentenceLineChars / [double][Math]::Max(1, $W * 8)); [int][Math]::Max($script:PdPartialLineHeight, [Math]::Ceiling(($lines * 15 + 8) / 38.0)) }
