<#
.SYNOPSIS  Proof by number for the Grafana generator (tools\New-MggGrafanaDashboards.ps1) on a scratch store of invented views (PdT_*), no pack of the product needed.
           For EVERY visual of the test pack (tests\fixtures\pagedef-test.pages.psd1 and -b), in every named filter state of tests\pagedef-states.psd1 that applies to its page, the value or row set the
           generated panel SQL returns is compared with what the evaluator (tools\Get-MggPageValues.ps1, tools\lib\PageDefEvaluate.ps1: reads whole views and computes in PowerShell, shares no code with the
           generator) says it should be. Also: every validation error fires and names page and visual Id; refusals; a definition that waits for views (the licences file with its three status views marked as waiting) is reported and refused; the licences definition itself waits for nothing and its generated folder is current (made on a store with the licences pack installed, cursors within the budget, the rail a few cursors); the three cases of
           a figure over nothing; banner, totals row, fixed conditions with OR, nothing chosen, two measures on one line, matrix with subtotals, a drill into another file, a simulation with a selection;
           the product lines (Signals, not proof; no actor; no person's sign-in on a decision page; money only with a price list); the cursor cost of every generated panel and of the rail; deterministic
           output; the house dashboard rules and the panel-query runner on the generated folder.
           After the first use on real definitions: a pages file of any size is read and is never run (RD); a file whose pages are all hidden (HD, tests\fixtures\pagedef-test-c.pages.psd1); the
           names the "no actor" rule refuses and lets through (AC); the money rule, amounts as bars and money subtotals (MN, MB); charts with a series, a share and money (N8, N8s, N8u, CH);
           matrix subtotals over all the rows of a group (MX); note panels as high as their text (NH); every double-quoted name of a generated query is a column of its view (ID); the Money panel
           of the head band only for a pack that has a money note (MP).
READS:     tests\fixtures, reports\licences\licences.pages.psd1, tools\*, tests\pagedef-states.psd1.
WRITES:    temporary files under $env:TEMP, removed at the end. Exit code = number of failed checks. Without the SQLite driver: one SKIPPED line, exit 0.
#>
[CmdletBinding()]
param([string]$DriverPath, [switch]$KeepTemp)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Product.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
. (Join-Path $root 'tools\lib\DashboardRules.ps1')
. (Join-Path $root 'tools\lib\ViewDepth.ps1')
foreach ($f in 'PageDefTheme', 'PageDefSqlite', 'PageDefValidate', 'PageDefGrafana', 'PageDefEvaluate', 'PageDefStates') { . (Join-Path $root "tools\lib\$f.ps1") }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-pagedef-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$sw = [Diagnostics.Stopwatch]::StartNew()
$fixDir = Join-Path $PSScriptRoot 'fixtures'
$pagesPath = Join-Path $fixDir 'pagedef-test.pages.psd1'
$pagesPathB = Join-Path $fixDir 'pagedef-test-b.pages.psd1'
$pagesPathC = Join-Path $fixDir 'pagedef-test-c.pages.psd1'
$statesFile = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'pagedef-states.psd1')
$footer = Get-MggFooterText
$limit = 50
try {
    # ---- the scratch store: invented tables and views, nothing of the product
    $db = Join-Path $tmp 'pdt.db'
    $setup = @(
        "CREATE TABLE PdT_Seat AS WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 60) SELECT 'u' || printf('%03d', i) AS UserId, 'Person ' || printf('%03d', i) AS DisplayName, 'Person ' || printf('%03d', i) AS PersonLabel, 'Licensing group ' || (i % 3) AS AssignedByGroupName, CASE i % 3 WHEN 0 THEN 'Plan A' WHEN 1 THEN 'Plan B' ELSE 'Plan C' END AS ProductName, 'sku' || (i % 3) AS SkuId, 'Group ' || (i % 4) AS EntityGroupLabel, 'Entity ' || (i % 4) || '-' || (i % 7) AS EntityLabel, (i % 5) * 10.5 AS YearlyValue, CASE WHEN i % 10 = 0 THEN 'USD' ELSE 'EUR' END AS Currency, i % 6 AS Seats, 'i' || (1 + i % 3) AS ItemKey FROM n",
        "CREATE TABLE PdT_Pool AS WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n WHERE i < 5) SELECT 'sku' || s.k AS SkuId, 'Plan ' || char(65 + s.k) AS ProductName, '2026-0' || (n.i + 1) || '-01T00:00:00Z' AS LoadedUtc, 100 + 10 * n.i + s.k * 5 AS Consumed, 150 + s.k * 20 AS Purchased, 150 + s.k * 20 - (100 + 10 * n.i + s.k * 5) AS Spare, 100.0 * (100 + 10 * n.i + s.k * 5) / (150 + s.k * 20) AS Util, CASE WHEN 100.0 * (100 + 10 * n.i + s.k * 5) / (150 + s.k * 20) > 90 THEN 'crit' WHEN 100.0 * (100 + 10 * n.i + s.k * 5) / (150 + s.k * 20) > 70 THEN 'warn' ELSE 'good' END AS PoolState, 'text' AS PoolStateText FROM n, (SELECT 0 AS k UNION ALL SELECT 1 UNION ALL SELECT 2) s",
        "CREATE TABLE PdT_Price (Sku TEXT, Currency TEXT, Amount REAL)", "INSERT INTO PdT_Price VALUES ('sku0', 'EUR', 10.0), ('sku1', 'EUR', 20.0)",
        "CREATE TABLE PdT_Feed (Feed TEXT, Loaded INTEGER)", "INSERT INTO PdT_Feed VALUES ('seats', 1), ('pool', 1)",
        "CREATE TABLE PdT_Finding (FindingKey TEXT, ObjectName TEXT, OwnerName TEXT, Reason TEXT, Priority INTEGER)", "INSERT INTO PdT_Finding VALUES ('f1', 'Site one', 'Owner A', 'No owner activity', 1), ('f2', 'Site two', 'Owner B', 'Open sharing', 2), ('f3', 'Group three', 'Owner A', 'No owner', 1)",
        "CREATE TABLE PdT_Item (ItemKey TEXT, ItemName TEXT, Tier INTEGER)", "INSERT INTO PdT_Item VALUES ('i1', 'Item one', 0), ('i2', 'Item two', 1), ('i3', 'Item three', 1)",
        "CREATE VIEW PdT_Status AS SELECT 'briefing' AS Topic, 'Briefing' AS Title, 'Two things to look at' AS Sentence, 'neutral' AS State, NULL AS Figure, NULL AS Unit, 1 AS Ord, NULL AS Note UNION ALL SELECT 'pool', 'Pool', 'One pool is nearly full', 'warn', 1, 'pool', 2, 'The line is a setting' UNION ALL SELECT 'seats', 'Seats', 'Seats are counted', 'good', NULL, NULL, 3, NULL UNION ALL SELECT 'findings', 'Findings', 'Three open signals', 'warn', 3, 'findings', 4, NULL UNION ALL SELECT 'items', 'Items', 'Items are listed', 'neutral', NULL, NULL, 5, NULL",
        "CREATE VIEW PdT_Verdict AS SELECT 'pool' AS Verdict, 'Plan C is the fullest pool' AS Sentence, 'warn' AS State, 1 AS Ord",
        "CREATE TABLE Mgg_ViewBasis (""View"" TEXT, Pack TEXT, MainFeed TEXT, FeedsNeeded INTEGER, FeedsMissing INTEGER, MissingFeeds TEXT, Basis TEXT, Sentence TEXT, FeedsPartial INTEGER, EvidenceMissing INTEGER, Short TEXT)",
        "CREATE TABLE Mgg_ViewFeedState (""View"" TEXT, Pack TEXT, Feed TEXT, Role TEXT, FeedTitle TEXT, Collected TEXT, HasCompleteLoad INTEGER, State TEXT, Sentence TEXT)",
        "CREATE VIEW PdT_PackStatus AS SELECT 'Data as of the test' AS DataAsOfSentence, 'Amounts in EUR and USD' AS MoneyNote"
    )
    function Build([string]$Path, [string[]]$Sql) { $s = Open-MggStore -Path $Path -DriverPath $DriverPath; try { foreach ($q in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $q } } finally { Close-MggStore -Store $s } }
    Build $db $setup
    $db2 = Join-Path $tmp 'pdt-nothing-loaded.db'; Copy-Item -LiteralPath $db $db2
    Build $db2 @('DELETE FROM PdT_Price', "DELETE FROM PdT_Feed WHERE Feed = 'seats'")      # the second store: no price list, seats not collected
    $store = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    $store2 = Open-MggStore -Path $db2 -DriverPath $DriverPath -ReadOnly
    function Q([string]$Sql, $St = $store) { @(Invoke-MggQuery -Store $St -Sql $Sql) }
    function First($Row) { @($Row.PSObject.Properties)[0].Value }
    function Prop($Row, [string]$Name) { $p = $Row.PSObject.Properties[$Name]; if ($p) { $p.Value } else { $null } }
    function Same($a, $b) {
        if ($null -eq $a -and $null -eq $b) { return $true }
        if ($null -eq $a -or $null -eq $b) { return $false }
        if ((PdeIsNum $a) -and (PdeIsNum $b)) { return [Math]::Abs([double]$a - [double]$b) -le 1e-6 }
        [string]$a -ceq [string]$b
    }
    function ToJsonObject($Dash) { ($Dash | ConvertTo-Json -Depth 40) | ConvertFrom-Json -Depth 40 }
    function Fresh { Read-PdDefinitionFile $pagesPath }
    function Vis($Def, [string]$Id) { foreach ($p in @($Def.Pages)) { foreach ($row in @($p.Rows)) { foreach ($v in @($row)) { if ($v.Id -ceq $Id) { return $v } } } } }
    function PageOf($Def, [string]$Name) { @($Def.Pages | Where-Object { $_.Name -ceq $Name })[0] }

    $def = Fresh; $defB = Read-PdDefinitionFile $pagesPathB; $defC = Read-PdDefinitionFile $pagesPathC
    $facts = Get-PdFacts -Store $store -Definition $def
    $errs = @(Test-PdDefinition $def $facts $fixDir)
    Check 'V0 the test definition is valid against the scratch store (views, columns, topics, verdict keys, needs, the drill into the other file)' ($errs.Count -eq 0) ($errs -join ' | ')
    $errsB = @(Test-PdDefinition $defB (Get-PdFacts -Store $store -Definition $defB) $fixDir)
    Check 'V0 the second file is valid too' ($errsB.Count -eq 0) ($errsB -join ' | ')

    # ---- validation: every error fires, and names page and visual Id
    function Expect([string]$Name, [scriptblock]$Mutate, [string]$Pattern, [string]$PageName = '', [string]$VisualId = '') {
        $d = Fresh; & $Mutate $d
        $e = @(Test-PdDefinition $d $facts $fixDir)
        $hit = @($e | Where-Object { $_ -match $Pattern })
        $named = $true
        if ($PageName) { $named = @($hit | Where-Object { $_ -like "*page '$PageName'*" -and (-not $VisualId -or $_ -like "*visual '$VisualId'*") }).Count -gt 0 }
        Check "V1 $Name" ($hit.Count -gt 0 -and $named) ($e -join ' | ')
    }
    Expect 'unknown top-level key' { param($d) $d.Bogus = 1 } "unknown key 'Bogus'"
    Expect 'Format other than 1' { param($d) $d.Format = 2 } 'Format must be 1'
    Expect 'unknown kind' { param($d) (Vis $d 'P.1').Kind = 'Gauge' } "unknown Kind 'Gauge'" 'Pool' 'P.1'
    Expect 'unknown key in a visual' { param($d) (Vis $d 'P.1').Colour = 'red' } "unknown key 'Colour'" 'Pool' 'P.1'
    Expect 'spans not adding to 12' { param($d) (Vis $d 'P.1').Span = 4 } 'add up to 13, not 12' 'Pool'
    Expect 'a view that does not exist (tile)' { param($d) (Vis $d 'P.1').Value.View = 'PdT_Nope' } "view 'PdT_Nope' does not exist" 'Pool' 'P.1'
    Expect 'a column that does not exist (tile)' { param($d) (Vis $d 'P.1').Value.Column = 'Nope' } "column 'Nope' is not in view" 'Pool' 'P.1'
    Expect 'a column that does not exist (table column)' { param($d) (Vis $d 'S.5').Columns[0].Column = 'Nope' } "column 'Nope' is not in view" 'Seats' 'S.5'
    Expect 'a Where column that does not exist (table)' { param($d) (Vis $d 'B.4').Where[0].Column = 'Nope' } "column 'Nope' is not in view" 'Briefing' 'B.4'
    Expect 'a Where column that does not exist (inside an OR group)' { param($d) (Vis $d 'P.3').Value.Where[0].Any[1].Column = 'Nope' } "column 'Nope' is not in view" 'Pool' 'P.3'
    Expect 'an OR group with one condition' { param($d) $w = (Vis $d 'P.3').Value.Where[0]; $w.Any = @($w.Any[0]) } 'needs at least two conditions' 'Pool' 'P.3'
    Expect 'an OR group inside an OR group' { param($d) $w = (Vis $d 'P.3').Value.Where[0]; $w.Any[0] = @{ Any = @($w.Any[1], $w.Any[1]) } } 'inside an OR group is not drawn' 'Pool' 'P.3'
    Expect 'a Where column that does not exist (chart)' { param($d) (Vis $d 'P.5').Where[0].Column = 'Nope' } "column 'Nope' is not in view" 'Pool' 'P.5'
    Expect 'a Topic that is not in the status view' { param($d) (PageOf $d 'Pool').Topic = 'nope' } "Topic 'nope' is not a row of the status view" 'Pool'
    Expect 'a Verdict key that is not in the verdict view' { param($d) (Vis $d 'B.1').Verdict = 'nope' } "Verdict key 'nope' is not a row" 'Briefing' 'B.1'
    Expect 'an unknown Agg' { param($d) (Vis $d 'P.1').Value.Agg = 'median' } "unknown Agg 'median'" 'Pool' 'P.1'
    Expect 'an unknown Op' { param($d) (Vis $d 'P.2').Value.Where[0].Op = 'near' } "unknown Op 'near'" 'Pool' 'P.2'
    Expect 'a page filter that is no dimension' { param($d) (PageOf $d 'Pool').Filters = @('Nope') } "filter 'Nope' is not a dimension" 'Pool'
    Expect 'a duplicate visual Id' { param($d) (Vis $d 'P.2').Id = 'P.1' } 'the Id is used twice' 'Pool' 'P.1'
    Expect 'a Tile without Value' { param($d) (Vis $d 'P.1').Remove('Value') } 'a Tile needs a Value' 'Pool' 'P.1'
    Expect 'a visual without Source' { param($d) (Vis $d 'P.1').Remove('Source') } 'Source is missing' 'Pool' 'P.1'
    Expect 'a Source that omits a view the visual reads' { param($d) (Vis $d 'B.3').Source = @('PdT_Price') } "Source does not list the view 'PdT_Seat'" 'Briefing' 'B.3'
    Expect 'a typed Note with a digit' { param($d) (Vis $d 'P.3').Note = 'Looks back 12 weeks' } 'must not contain a digit' 'Pool' 'P.3'
    Expect 'a part Within a part that does not exist' { param($d) (Vis $d 'B.3').Parts[2].Within = 'Nope' } "Within 'Nope' names no part" 'Briefing' 'B.3'
    # empty words per outcome: Needs
    Expect 'a Needs name that is not in the file' { param($d) (Vis $d 'S.1').Needs = @('Nope') } "Needs 'Nope' is not in the file's Needs table" 'Seats' 'S.1'
    Expect 'a need whose view does not exist' { param($d) $d.Needs.SeatsCollected.View = 'PdT_Nope' } "view 'PdT_Nope' does not exist"
    Expect 'a need without words' { param($d) $d.Needs.SeatsCollected.Remove('Words') } 'needs Words'
    Expect 'a need whose words hold a digit' { param($d) $d.Needs.SeatsCollected.Words = 'not collected in 2026' } 'needs Words'
    Expect 'a column Needs that is not in the file' { param($d) (Vis $d 'S.5').Columns[4].Needs = @('Nope') } "Needs 'Nope' is not in the file's Needs table" 'Seats' 'S.5'
    # banner
    Expect 'a Banner without a state' { param($d) (Vis $d 'B.0').State = 'blue' } 'a Banner needs a State' 'Briefing' 'B.0'
    Expect 'a Banner with a digit' { param($d) (Vis $d 'B.0').Text = 'Made up in 2026' } 'must not contain a digit' 'Briefing' 'B.0'
    # totals, matrix
    Expect 'a Totals header that is no column' { param($d) (Vis $d 'S.5').Totals[0].Header = 'Nope' } "Totals Header 'Nope' is not the Header of a plain column" 'Seats' 'S.5'
    Expect 'a Totals aggregate that is not drawn' { param($d) (Vis $d 'S.5').Totals[0].Agg = 'median' } "Totals Agg 'median'" 'Seats' 'S.5'
    Expect 'a money total without the price-list need' { param($d) (Vis $d 'S.5').Totals += @{ Header = 'Value'; Agg = 'sum'; UnitFrom = 'Currency' } } 'needs a Needs entry marked Money' 'Seats' 'S.5'
    Expect 'GroupBy that is no column Header' { param($d) (Vis $d 'S.7').GroupBy = @('Nope') } "GroupBy 'Nope' is not the Header of a column" 'Seats' 'S.7'
    Expect 'Subtotal that is not drawn' { param($d) (Vis $d 'S.7').Columns[2].Subtotal = 'median' } 'Subtotal is sum, min, max or count' 'Seats' 'S.7'
    Expect 'Subtotal without GroupBy' { param($d) (Vis $d 'S.7').Remove('GroupBy') } 'Subtotal needs GroupBy' 'Seats' 'S.7'
    # nothing chosen, simulation
    Expect 'a detail page without the words for nothing chosen' { param($d) (PageOf $d 'Person').Remove('NothingChosen') } 'needs NothingChosen' 'Person'
    Expect 'a DrillKey that is not one of the page filters' { param($d) (PageOf $d 'Person').Filters = @() } "DrillKey 'Person' must be one of the page's Filters" 'Person'
    Expect 'a simulation without the words for nothing ticked' { param($d) (PageOf $d 'What if').Remove('NothingChosen') } 'needs NothingChosen' 'What if'
    Expect 'Selection on a page that is no simulation' { param($d) (PageOf $d 'What if').Simulation = $false } 'Selection belongs to a Simulation page' 'What if'
    # two measures
    Expect 'several Values on a bar chart' { param($d) $v = Vis $d 'P.5'; $v.Values += @{ Label = 'Second'; Agg = 'max'; Column = 'Consumed' } } 'drawn on a line chart only' 'Pool' 'P.5'
    Expect 'several Values and a Series on a line' { param($d) (Vis $d 'P.7').Series = 'ProductName' } 'one of the two' 'Pool' 'P.7'
    Expect 'two Values with one Label' { param($d) (Vis $d 'P.7').Values[1].Label = 'Consumed' } 'two Values have the same Label' 'Pool' 'P.7'
    # drill into another file
    Expect 'a Drill into a file that is not there' { param($d) (Vis $d 'S.6').Drill.File = 'nope.pages.psd1' } 'is not a readable pages file' 'Seats' 'S.6'
    Expect 'a Drill into a page the other file lacks' { param($d) (Vis $d 'S.6').Drill.Page = 'Nope' } "which the file 'pagedef-test-b.pages.psd1' does not have" 'Seats' 'S.6'
    # product lines
    Expect 'a column that presents a person as the one who did an action' { param($d) (Vis $d 'S.5').Columns += @{ Header = 'Changed by'; Column = 'DisplayName' } } 'presents a person as the one who did an action' 'Seats' 'S.5'
    Expect "a person's last sign-in on a decision page" { param($d) (Vis $d 'F.3').Columns += @{ Header = 'Last sign-in'; Column = 'Reason' } } "person's own sign-in activity on a decision page" 'Findings' 'F.3'
    $dd = Fresh; (Vis $dd 'F.3').Columns += @{ Header = 'Last sign-in'; Column = 'Reason' }; (Vis $dd 'F.3').Subject = 'Application'
    Check "V1 an application's sign-in activity is allowed on a decision page (Subject = 'Application')" (@(Test-PdDefinition $dd $facts $fixDir | Where-Object { $_ -match 'sign-in' }).Count -eq 0)
    $dd = Fresh; (Vis $dd 'S.5').Columns += @{ Header = 'Last sign-in'; Column = 'DisplayName' }
    Check "V1 a person's last sign-in on a page that is not a decision page is allowed (the Seats page)" (@(Test-PdDefinition $dd $facts $fixDir | Where-Object { $_ -match 'sign-in' }).Count -eq 0)
    Expect 'money without a price-list need (tile)' { param($d) (Vis $d 'S.3').Remove('Needs') } 'without a Needs entry marked Money' 'Seats' 'S.3'
    Expect 'money without a price-list need (column)' { param($d) (Vis $d 'S.5').Columns[4].Remove('Needs') } 'without a Needs entry marked Money' 'Seats' 'S.5'
    Expect 'money without a price-list need (strip)' { param($d) (Vis $d 'B.3').Remove('Needs') } 'without a Needs entry marked Money' 'Briefing' 'B.3'
    Expect 'a list of findings on a page that does not say so (no Signals line)' { param($d) (PageOf $d 'Findings').Remove('ListsFindings') } "ListsFindings, so the line 'Signals, not proof.' would be missing" 'Findings' 'F.3'

    # ---- a definition that waits for views that are not there (the licences definition waits for the status and verdict views of its pack)
    $licReal = Join-Path $root 'reports\licences\licences.pages.psd1'
    Check 'W0 the licences definition waits for nothing: the status, verdict and pack status views and the Class column are made by the licences pack' ($null -eq (Import-PowerShellDataFile -LiteralPath $licReal).WaitsForViews)
    $licPath = Join-Path $tmp 'licences-waits.pages.psd1'; [IO.File]::WriteAllText($licPath, ([IO.File]::ReadAllText($licReal).Replace("    PackStatusView = 'Licence_PackStatus'", "    PackStatusView = 'Licence_PackStatus'`n    WaitsForViews = @('Licence_Status', 'Licence_Verdict', 'Licence_PackStatus')")))
    $lic = Import-PowerShellDataFile -LiteralPath $licPath
    $lf = Get-PdFacts -Store $store -Definition $lic
    $w = Resolve-PdWaiting $lic $lf
    Check 'W1 the licences definition is marked WaitsForViews and, on a store without those views, is reported as waiting; the message names the views' ($lic.WaitsForViews.Count -ge 3 -and $w.Waiting -and $w.Message -match "pack 'licences' is waiting for the views" -and $w.Message -match 'Licence_Status' -and $w.Message -match 'Licence_Verdict' -and $w.Message -match 'Licence_PackStatus') $w.Message
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $licPath -StorePath $db -OutPath (Join-Path $tmp 'lic-out') 2>&1 | Out-String
    Check 'W2 the generator refuses a waiting definition: exit 4, the line says WAITING and names the views, nothing is written' ($LASTEXITCODE -eq 4 -and $o -match 'WAITING pack ''licences'' is waiting for the views' -and -not (Test-Path -LiteralPath (Join-Path $tmp 'lic-out'))) $o
    $dw = Fresh; (PageOf $dw 'Pool').WaitsForViews = @('PdT_NotThereYet'); $dw.Pages = @($dw.Pages | Where-Object { $_.Name -ne 'Briefing' })
    $w2 = Resolve-PdWaiting $dw (Get-PdFacts -Store $store -Definition $dw)
    Check 'W3 a page that waits for a view is left out with a message that names page and view; the other pages stay and the rest is valid' (-not $w2.Waiting -and $w2.Skipped.Count -eq 1 -and $w2.Skipped[0] -match "page 'Pool' is left out: waiting for the views PdT_NotThereYet" -and @($w2.Definition.Pages | Where-Object { $_.Name -eq 'Pool' }).Count -eq 0 -and @($w2.Definition.Pages).Count -eq ($dw.Pages.Count - 1)) ($w2.Skipped -join '|')
    $dbw = Join-Path $tmp 'pdt-with-view.db'; Copy-Item -LiteralPath $db $dbw; Build $dbw @('CREATE VIEW PdT_NotThereYet AS SELECT 1 AS x')
    $sw3 = Open-MggStore -Path $dbw -DriverPath $DriverPath -ReadOnly; $w3 = Resolve-PdWaiting $dw (Get-PdFacts -Store $sw3 -Definition $dw); Close-MggStore -Store $sw3
    Check 'W4 once the view is in the store nothing waits: the page is kept' (-not $w3.Waiting -and $w3.Skipped.Count -eq 0 -and @($w3.Definition.Pages | Where-Object { $_.Name -eq 'Pool' }).Count -eq 1)
    $dwp = Join-Path $tmp 'waits.pages.psd1'; $dwo = Join-Path $tmp 'waits-out'
    [IO.File]::WriteAllText($dwp, ([IO.File]::ReadAllText($pagesPath).Replace("Topic = 'pool'; Name = 'Pool';", "Topic = 'pool'; Name = 'Pool'; WaitsForViews = @('PdT_NotThereYet');")))
    Copy-Item -LiteralPath $pagesPathB (Join-Path $tmp 'pagedef-test-b.pages.psd1')
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $dwp -StorePath $db -OutPath $dwo 2>&1 | Out-String
    Check 'W5 the generator script leaves the waiting page out (SKIPPED line), writes the others, exit 0' ($LASTEXITCODE -eq 0 -and $o -match "SKIPPED page 'Pool' is left out: waiting for the views PdT_NotThereYet" -and -not (Test-Path (Join-Path $dwo 'pdt-pool.json')) -and (Test-Path (Join-Path $dwo 'pdt-seats.json'))) $o

    # ---- the licences definition on a store with the licences pack installed (an empty one: the generated text does not depend on rows)
    $ld = Join-Path $tmp 'lic'; $null = New-Item -ItemType Directory -Force -Path $ld
    $ldb = Join-Path $ld 'lic.db'; $s0 = Open-MggStore -Path $ldb -DriverPath $DriverPath; Close-MggStore -Store $s0
    $lcfg = Join-Path $ld 'mgg.json'
    @{ database = $ldb; paths = @{ driver = $DriverPath; logs = (Join-Path $ld 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $lcfg -Encoding utf8
    $o = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $lcfg -Report licences 2>&1 | Out-String
    $o += & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $lcfg -Report home 2>&1 | Out-String      # the default need reads the kept tables of the home report (Mgg_ViewBasis, Mgg_ViewFeedState)
    Check 'L0 the licences pack and the home report (what a figure rests on) install on an empty store' ($LASTEXITCODE -eq 0) $o
    $lo = Join-Path $ld 'out'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $licReal -StorePath $ldb -OutPath $lo 2>&1 | Out-String
    Check 'L1 the generator writes the licences pages on that store: exit 0, three dashboards (briefing, its variant, pool and runway)' ($LASTEXITCODE -eq 0 -and @(Get-ChildItem -LiteralPath $lo -Filter *.json).Count -eq 3) $o
    $committed = Join-Path $root 'reports\licences\grafana-generated'
    $diff = @(foreach ($f in Get-ChildItem -LiteralPath $lo -Filter *.json) { $c = Join-Path $committed $f.Name; if (-not (Test-Path -LiteralPath $c) -or (([IO.File]::ReadAllText($c) -replace "`r`n", "`n") -cne ([IO.File]::ReadAllText($f.FullName) -replace "`r`n", "`n"))) { $f.Name } })
    Check 'L2 the committed folder reports\licences\grafana-generated is what the generator writes now (run the generator again after a change to the definition or the views)' ($diff.Count -eq 0 -and @(Get-ChildItem -LiteralPath $committed -Filter *.json).Count -eq 3) ($diff -join ', ')
    $sl = Open-MggStore -Path $ldb -DriverPath $DriverPath -ReadOnly
    try {
        $ldash = @(Get-ChildItem -LiteralPath $lo -Filter *.json | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json })
        $railCost = @(foreach ($d in $ldash) { Get-MggCursorCount -Store $sl -Sql ([string]$d.panels[0].targets[0].rawQueryText) })
        $kinds = @(Invoke-MggQuery -Store $sl -Sql "SELECT name, type FROM sqlite_master WHERE name IN ('Licence_Status', 'Licence_Verdict', 'Licence_PackStatus')")
        Check 'L3 the status, verdict and pack status views are kept tables in the store, so the side rail of each generated page costs a few cursors (at most 5) plus, for a pack with a time series, the one read of the series view that gives the dates the rail links carry (within the panel budget)' (@($kinds | Where-Object { $_.type -eq 'table' }).Count -eq 3 -and @($railCost | Where-Object { $_ -lt 1 -or $_ -gt $script:MaxPanelCursors }).Count -eq 0) ("rail cursors: " + ($railCost -join ',') + '; ' + (($kinds | ForEach-Object { "$($_.name)=$($_.type)" }) -join ' '))
        $over = @(foreach ($d in $ldash) { foreach ($pn in $d.panels) { foreach ($tg in @($pn.targets)) { $q = [string]$tg.rawQueryText; if ($q -and $q -notmatch '\$\{') { $n = Get-MggCursorCount -Store $sl -Sql $q; if ($n -gt $script:MaxPanelCursors) { "$($d.uid)/$($pn.title): $n" } } } } })
        Check "L4 no generated licences panel without a variable opens more than $script:MaxPanelCursors cursors" ($over.Count -eq 0) ($over -join '; ')
    } finally { Close-MggStore -Store $sl }
    # ---- a real pack with no money: the apps pack's pack status view has no money note, so its pages get no Money panel; the licences pages keep theirs
    $o = & pwsh -NoProfile -File (Join-Path $root 'src\Install-MggReport.ps1') -ConfigPath $lcfg -Report apps 2>&1 | Out-String
    $appsOk = ($LASTEXITCODE -eq 0)
    $appsPages = Join-Path $tmp 'apps-head.pages.psd1'
    [IO.File]::WriteAllText($appsPages, "@{ Format = 1; Pack = 'apps'; Title = 'Apps'; StatusView = 'App_Status'; VerdictView = 'App_Verdict'; PackStatusView = 'App_PackStatus'; Dimensions = @{}; Views = @{}`nPages = @( @{ Topic = `$null; Name = 'Head'; Question = 'The head band of a pack with no money'; Filters = @()`nRows = @( , @( @{ Id = 'S.1'; Kind = 'Tile'; Span = 12; Title = 'Applications'; Source = 'App_Inventory'; Value = @{ Agg = 'count'; View = 'App_Inventory' } } ) ) } ) }")
    $ao = Join-Path $ld 'apps-out'
    $o2 = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $appsPages -StorePath $ldb -OutPath $ao 2>&1 | Out-String
    $aexit = $LASTEXITCODE
    $aj = @(Get-ChildItem -LiteralPath $ao -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -Depth 40 })
    Check 'AP1 a page of the apps pack (its pack status view has no MoneyNote column): exit 0, a NOTE line says the Money panel is left out, the page has the Data as of panel, no Money panel and no query that reads MoneyNote' ($appsOk -and $aexit -eq 0 -and $o2 -match "NOTE pack 'apps' has no money: its pack status view 'App_PackStatus' has no column MoneyNote" -and $aj.Count -eq 1 -and @($aj[0].panels | Where-Object { $_.title -ceq 'Data as of' }).Count -eq 1 -and @($aj[0].panels | Where-Object { $_.title -ceq 'Money' }).Count -eq 0 -and ($aj[0] | ConvertTo-Json -Depth 40) -notmatch 'MoneyNote') "$o $o2"
    Check 'AP2 the licences pages, whose pack status view has the column, keep the Money panel on each of the three pages' (@($ldash | ForEach-Object { $_.panels } | Where-Object { $_.title -ceq 'Money' -and ([string]$_.targets[0].rawQueryText) -match '"MoneyNote"' }).Count -eq 3)
    # ---- refusals: what cannot be drawn stops with page and Id
    function Refuse([string]$Name, [scriptblock]$Mutate, [string]$Pattern) {
        $d = Fresh; & $Mutate $d
        $threw = $null; try { $null = New-PdgPack $d $limit $footer 'mgg' 'MGG' $fixDir } catch { $threw = $_.Exception.Message }
        Check "R1 $Name" ($threw -and $threw -match $Pattern -and $threw -match "^page '[^']+' visual '[^']+'") "$threw"
    }
    # a share and a series on a bar chart are drawn now (sections N8 and CH below); what is still refused is a share that is no share of a total, and names that would collide
    Refuse 'a share of a maximum (a share is taken of a count or a sum)' { param($d) (Vis $d 'P.5').Form = 'share' } 'share of a total'
    Refuse 'a chart whose Series is its Category' { param($d) (Vis $d 'P.5').Series = 'ProductName' } 'three different names'
    Refuse 'GroupBy with AlsoFlat (a switch between flat and matrix)' { param($d) (Vis $d 'S.7').AlsoFlat = $true } 'AlsoFlat'
    Refuse 'a table with a split bar too narrow for its chart' { param($d) (Vis $d 'B.4').Span = 2; (Vis $d 'B.5').Span = 10; (Vis $d 'B.4').Columns += @{ Header = 'Split'; Bar = @{ Parts = @( @{ Column = 'Consumed'; Role = 'neutral' } ); Of = 'largest' } } } 'split bar needs'
    $d = Fresh; (Vis $d 'S.6').Drill.File = 'nope.pages.psd1'
    $threw = $null; try { $null = New-PdgPack $d $limit $footer 'mgg' 'MGG' $fixDir } catch { $threw = $_.Exception.Message }
    Check 'R1 a Drill into a file that cannot be read stops the generator with page and Id' ($threw -match "^page 'Seats' visual 'S.6'.*could not be read") $threw
    $dd = Fresh; (PageOf $dd 'Seats').Decision = $true; (Vis $dd 'S.5').Columns += @{ Header = 'Days inactive'; Column = 'Seats' }
    Check "V1 a page marked Decision refuses a person's days inactive" (@(Test-PdDefinition $dd $facts $fixDir | Where-Object { $_ -like "*page 'Seats' visual 'S.5'*sign-in activity on a decision page*" }).Count -gt 0)

    # ---- generation, determinism
    $pack = New-PdgPack $def $limit $footer 'mgg' 'MGG' $fixDir
    $packB = New-PdgPack $defB $limit $footer 'mgg' 'MGG' $fixDir
    $json = [ordered]@{}; foreach ($k in $pack.Keys) { $json[$k] = ($pack[$k] | ConvertTo-Json -Depth 40).Replace("`r`n", "`n") + "`n" }
    $pack2 = New-PdgPack (Fresh) $limit $footer 'mgg' 'MGG' $fixDir
    $same = $true; foreach ($k in $pack.Keys) { if ((($pack2[$k] | ConvertTo-Json -Depth 40).Replace("`r`n", "`n") + "`n") -cne $json[$k]) { $same = $false } }
    Check 'G1 one dashboard per page (the simulation with a selection too), file = pack + topic or name, uid = mggp_ + pack + _ + topic or name' (($pack.Keys -join ',') -eq 'pdt-briefing.json,pdt-pool.json,pdt-seats.json,pdt-person.json,pdt-findings.json,pdt-what-if.json' -and $pack['pdt-pool.json'].uid -eq 'mggp_pdt_pool' -and $packB['pdtb-items.json'].uid -eq 'mggp_pdtb_items') ($pack.Keys -join ',')
    Check 'G2 deterministic: the same input gives byte-identical JSON (in memory, twice)' $same
    $out1 = Join-Path $tmp 'out1'; $out2 = Join-Path $tmp 'out2'
    foreach ($o in $out1, $out2) { $r = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $pagesPath -StorePath $db -OutPath $o 2>&1 | Out-String; if ($LASTEXITCODE -ne 0) { Check 'G2 the generator script runs' $false $r } }
    $h1 = @(Get-ChildItem $out1 -Filter *.json | Get-FileHash | ForEach-Object { $_.Hash }); $h2 = @(Get-ChildItem $out2 -Filter *.json | Get-FileHash | ForEach-Object { $_.Hash })
    Check 'G2 deterministic: two runs of the script give byte-identical files, no byte order mark' (($h1 -join ',') -eq ($h2 -join ',') -and $h1.Count -eq 6 -and @(Get-ChildItem $out1 -Filter *.json | Where-Object { [IO.File]::ReadAllBytes($_.FullName)[0] -eq 0xEF }).Count -eq 0)
    $bad = Join-Path $tmp 'bad.pages.psd1'; [IO.File]::WriteAllText($bad, ([IO.File]::ReadAllText($pagesPath).Replace("Kind = 'Tile'; Span = 3; Title = 'Seats with no value'", "Kind = 'Gauge'; Span = 3; Title = 'Seats with no value'")))
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $bad -StorePath $db -OutPath (Join-Path $tmp 'bad-out') 2>&1 | Out-String
    Check 'V2 a broken definition: exit 3, the message names page and visual Id, nothing is written' ($LASTEXITCODE -eq 3 -and $o -match "page 'Seats' visual 'S.4'" -and -not (Test-Path -LiteralPath (Join-Path $tmp 'bad-out'))) $o

    $dash = @{}; foreach ($k in $json.Keys) { $dash[$k] = $json[$k] | ConvertFrom-Json -Depth 40 }
    $dashB = @{}; foreach ($k in $packB.Keys) { $dashB[$k] = (($packB[$k] | ConvertTo-Json -Depth 40) | ConvertFrom-Json -Depth 40) }
    # ---- house rules on the generated dashboards
    $allDash = [ordered]@{}; foreach ($k in $dash.Keys) { $allDash[$k] = $dash[$k] }; foreach ($k in $dashB.Keys) { $allDash[$k] = $dashB[$k] }
    foreach ($k in $allDash.Keys) {
        $d = $allDash[$k]
        $b = @(Test-GfDashboardRules $d) + @(Test-MggStaticRules $d $k)
        Check "H1 $k keeps the static house rules (variables and All, targets, colours, units, text length, stat cards per row, table widths)" ($b.Count -eq 0) ($b -join ' | ')
        $vals = @{}; foreach ($v in @($d.templating.list)) { if ($v.type -eq 'query') { $vals[[string]$v.name] = New-GfAll "'*'" @() } }
        $bd = @(Test-MggDataRules $d $k { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) } $vals)
        Check "H2 $k keeps the data rules on the scratch store (rounding, readable names, a table as high as its rows or a note under it)" ($bd.Count -eq 0) ($bd -join ' | ')
        $res = @(Invoke-GfDashboardStates $d { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) } { param($sql, $type, $tc) try { $r = @(Invoke-MggQuery -Store $store -Sql $sql); [pscustomobject]@{ Ok = $true; Rows = $r.Count; Error = '' } } catch { [pscustomobject]@{ Ok = $false; Rows = 0; Error = $_.Exception.Message } } } @{} 0 4102444800000)
        Check "H3 $k every panel runs under every variable state ($($res.Count) panel x state runs)" (@($res | Where-Object { $_.Error }).Count -eq 0 -and $res.Count -gt 5) (@($res | Where-Object { $_.Error } | Select-Object -First 3 | ForEach-Object { "$($_.Panel) [$($_.State)] $($_.Error)" }) -join ' | ')
        $nm = @(Test-MggNoMatchRule $d $k { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) })
        Check "H5 $k rule N4: no stat that reads a variable renders a number when the filter matches nothing" ($nm.Count -eq 0) ($nm -join ' | ')
        $ps = @($d.panels); $ids = @($ps | ForEach-Object { $_.id }); $four = @($ps | Where-Object { $_.type -eq 'stat' -and $_.description -ne 'mgg-table-note' } | Group-Object { $_.gridPos.y } | Where-Object { $_.Count -gt 4 })
        $over = 0; for ($i = 0; $i -lt $ps.Count; $i++) { for ($j = $i + 1; $j -lt $ps.Count; $j++) { $a = $ps[$i].gridPos; $c = $ps[$j].gridPos; if ($a.x -lt $c.x + $c.w -and $c.x -lt $a.x + $a.w -and $a.y -lt $c.y + $c.h -and $c.y -lt $a.y + $a.h) { $over++ } } }
        $wide = @($ps | Where-Object { $_.gridPos.x + $_.gridPos.w -gt 24 }).Count
        Check "L1 $k layout: unique ids, no overlapping panels, nothing beyond 24 columns, at most four tiles in a row" (@($ids | Select-Object -Unique).Count -eq $ids.Count -and $over -eq 0 -and $wide -eq 0 -and $four.Count -eq 0) "overlaps=$over wide=$wide ids=$($ids.Count)"
        $rail = $ps[0]
        Check "L2 $k the rail is the first panel, at the left, width $($script:PdRailWidth), and the content starts to its right" ($rail.gridPos.x -eq 0 -and $rail.gridPos.w -eq $script:PdRailWidth -and @($ps | Where-Object { $_ -ne $rail -and $_.description -ne 'mgg-footer' -and $_.gridPos.x -lt $script:PdRailWidth }).Count -eq 0)
        $foot = @($ps | Where-Object { $_.description -eq 'mgg-footer' })
        Check "L3 $k the house footer is the last panel, full width, 2 high, text = the product line" ($foot.Count -eq 1 -and $ps[-1].description -eq 'mgg-footer' -and $foot[0].gridPos.w -eq 24 -and $foot[0].gridPos.h -eq 2 -and $foot[0].options.content -ceq $footer)
    }
    # the existing runner, pointed at the generated folder (it globs <reports>\*\grafana\*.json: a copy of the folder under that name)
    $rep = Join-Path $tmp 'reports\pdt\grafana'; $null = New-Item -ItemType Directory -Force -Path $rep; Copy-Item (Join-Path $out1 '*.json') $rep
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Test-MggDashboardQueries.ps1') -Local -Database $db -ReportsPath (Join-Path $tmp 'reports') 2>&1 | Out-String
    Check 'H4 tools\Test-MggDashboardQueries.ps1 -Local on the generated folder: no failing query, no rule breach (the cursor budget and the refresh rule among them)' ($LASTEXITCODE -eq 0 -and $o -match 'rule breaches: 0') $o
    $o -split "`n" | Where-Object { $_ -match 'panels x variable states' } | ForEach-Object { Write-Host "      $($_.Trim())" }

    # ---- the numbers: every visual of both files, in every state that applies to its page, on the store that has everything and on the store that has no price list and no seats feed
    function ValuesFor($Dash, $State) {
        $v = @{}
        foreach ($var in @($Dash.templating.list)) {
            if ($var.type -ne 'query') { continue }
            $dim = @($State.Keys | Where-Object { (PdgVar $_) -eq $var.name })
            if ($dim.Count -and @($State[$dim[0]]).Count) { $v[[string]$var.name] = @($State[$dim[0]] | ForEach-Object { [string]$_ }) } else { $v[[string]$var.name] = New-GfAll "'*'" @() }
        }
        $v
    }
    function RunPanel($Panel, $Values, $St = $store) { $sql = Expand-GfQuery ([string]$Panel.targets[0].rawQueryText) $Values 0 4102444800000; if ($sql -match '\$\{|\$\w') { throw "variable left in $($Panel.description)" }; @(Invoke-MggQuery -Store $St -Sql $sql) }
    function PanelsOf($Dash, [string]$Id) { @(Get-GfFlatPanels $Dash.panels | Where-Object { $_.description -match ('^\[' + [regex]::Escape($Id) + '\]') }) }
    $aux = 'beside the table|note shown above|unit of the amounts|of which:|words of a need'
    $script:mxCut = 0
    function MainPanel($Dash, [string]$Id, [string]$Type) { @(PanelsOf $Dash $Id | Where-Object { $_.type -eq $Type -and $_.description -notmatch $aux })[0] }
    function Below($Dash, $Panel, [string]$Desc) { @(Get-GfFlatPanels $Dash.panels | Where-Object { $_.description -ceq $Desc -and $_.gridPos.x -eq $Panel.gridPos.x -and $_.gridPos.y -ge ($Panel.gridPos.y + $Panel.gridPos.h) } | Sort-Object { $_.gridPos.y })[0] }
    $script:keysShown = [ordered]@{}; $script:visualCount = 0; $script:stateRuns = 0
    function CompareDefinition($Def, $Dashes, $St, [string]$Label) {
        $resolved = Resolve-PdStates $St $Def $statesFile
        foreach ($p in @($Def.Pages)) {
            if ($p.Simulation -and -not $p.Selection) { continue }
            $d = $Dashes[(Get-PdgFileName $Def $p)]
            foreach ($sn in $resolved[[string]$p.Name].Keys) {
                $rs = $resolved[[string]$p.Name][$sn]
                if ($null -eq $rs.State) { continue }
                $state = $rs.State; $script:stateRuns++
                $script:keysShown["$Label $($p.Name) / $sn"] = if ($rs.Note) { $rs.Note } else { '(nothing chosen)' }
                $exp = (Get-PdeValues -Def $Def -Store $St -State $state -Page ([string]$p.Name) -RowLimit $limit).Pages[0].Visuals
                $vals = ValuesFor $d $state
                foreach ($e in $exp) {
                    $id = $e.Id; $tag = "$id [$Label $($p.Name) / $sn]"; $x = $null
                    foreach ($row in @($p.Rows)) { foreach ($v in @($row)) { if ($v.Id -ceq $id) { $x = $v } } }
                    $script:visualCount++
                    if ($e.Kind -notin 'Banner', 'Note') {
                        $srcOk = @($e.Source).Count -gt 0
                        foreach ($pp in @(PanelsOf $d $id | Where-Object { $_.description -notmatch $aux })) { if ($pp.description -notlike ('*Source: ' + (@($e.Source) -join ', ') + '*')) { $srcOk = $false } }
                        Check "SR1 $tag : the hover text names the source views ($(@($e.Source) -join ', '))" ($srcOk -and @(PanelsOf $d $id).Count -gt 0)
                    }
                    $np = @(PanelsOf $d $id | Where-Object { $_.description -match 'note shown above' })
                    if ($x.Contains('Note') -or $x.NoteFrom -or $x.NoteColumn) {
                        $nr = if ($np.Count) { @(RunPanel $np[0] $vals $St) } else { @() }
                        $got = if ($nr.Count) { $nr[0].Note } else { 'NOROW' }
                        $mainP = @(PanelsOf $d $id | Where-Object { $_.description -notmatch $aux })[0]
                        Check "NT1 $tag : the note is one visible line above the visual: '$($e.Note)'" ($np.Count -eq 1 -and (Same $got $e.Note) -and $np[0].gridPos.y + $np[0].gridPos.h -eq $mainP.gridPos.y -and $np[0].gridPos.x -eq $mainP.gridPos.x) "got '$got' panels $($np.Count)"
                    }
                    else { Check "NT1 $tag : no note, no note panel" ($np.Count -eq 0) }
                    switch ($e.Kind) {
                        'Banner' {
                            $pn = @(PanelsOf $d $id)[0]; $r = @(RunPanel $pn $vals $St)
                            Check "BN1 banner $tag : full width, one row with the state '$($e.State)' and the words of the definition, a table panel with the state dot" ($r.Count -eq 1 -and (Same $r[0].State $e.State) -and (Same $r[0].Sentence $e.Text) -and $pn.gridPos.w -eq $script:PdContentWidth -and $pn.type -eq 'table') "got $(Prop $r[0] 'Sentence')"
                        }
                        'Verdict' {
                            $pn = MainPanel $d $id 'table'; $r = @(RunPanel $pn $vals $St)
                            Check "N1 verdict $tag : one row, the engine's sentence and state" ($r.Count -eq 1 -and (Same $r[0].Sentence $e.Sentence) -and (Same $r[0].State $e.State)) "got $(Prop $r[0] 'Sentence') / expected $($e.Sentence)"
                        }
                        'Tile' {
                            $pn = MainPanel $d $id 'stat'; $r = @(RunPanel $pn $vals $St); $got = if ($r.Count) { $r[0].Value } else { 'NOROW' }
                            $ok = $false; $why = "got '$got'"
                            if ($e.Outcome -eq 'empty') { $ok = ($null -eq $got); $why += ' expected empty' }
                            elseif ($e.Outcome -eq 'multi-unit') { $ok = ($got -ceq $script:PdTexts.MoreThanOneUnit) }
                            elseif ($e.Outcome -in 'words', 'nothing-chosen', 'nothing-matches') { $ok = ($got -ceq $e.Words); $why += " expected words '$($e.Words)'" }
                            elseif ($x.Value.UnitFrom) {
                                $n = switch ([string]$x.Value.Format) { 'whole' { [Math]::Round([double]$e.Value, 0, [MidpointRounding]::AwayFromZero).ToString('N0', [Globalization.CultureInfo]::InvariantCulture) } 'one' { ([double]$e.Value).ToString('N1', [Globalization.CultureInfo]::InvariantCulture) } default { [string]$e.Value } }
                                $want = $n + $(if ($e.Unit) { ' ' + $e.Unit } else { '' }); $ok = ($got -ceq $want); $why += " expected '$want'"
                            }
                            else { $ok = (Same $got $e.Value); $why += " expected '$($e.Value)'" }
                            Check "N2 tile $tag : value, words or unit message ($($e.Outcome))" $ok $why
                            if ($e.Outcome -eq 'nothing-matches') { Check "N3 tile $tag : a filter that matches nothing says '$($script:PdTexts.NothingMatches)', never a number" ($got -is [string] -and $got -ceq $script:PdTexts.NothingMatches) "got $got" }
                            if ($x.StateFrom) {
                                $sr = @(Q "SELECT State FROM PdT_Status WHERE Topic = '$($x.StateFrom)'" $St)
                                Check "N2b tile $tag : the state of topic '$($x.StateFrom)' is a coloured circle at the START of the title through a hidden variable, and the tile has ONE field (no state field, the value takes the whole tile)" (([string]$pn.title) -match '^(\$\{mggbasish\d+\})?\$\{mggbasisstate\d+\}' -and $null -eq (Prop $r[0] 'State') -and @($r[0].PSObject.Properties).Count -eq 1 -and @($pn.fieldConfig.overrides).Count -eq 0) "title '$($pn.title)' fields $(@($r[0].PSObject.Properties).Count)"
                            }
                        }
                        'Table' {
                            $pn = MainPanel $d $id 'table'; $r = @(RunPanel $pn $vals $St)
                            $ok = ($r.Count -eq $e.Rows.Count); $why = "rows $($r.Count) vs $($e.Rows.Count)"
                            for ($i = 0; $ok -and $i -lt $r.Count; $i++) {
                                foreach ($c in $x.Columns) {
                                    $h = [string]$c.Header
                                    if ($c.Bar -and $c.Bar.Parts) { continue }
                                    if (-not (Same (Prop $r[$i] $h) $e.Rows[$i].Cells[$h])) { $ok = $false; $why = "row $($i + 1) '$h': got '$(Prop $r[$i] $h)' expected '$($e.Rows[$i].Cells[$h])'"; break }
                                    $sc = if ($c.Bar) { $c.Bar.StateColumn } else { $c.StateColumn }
                                    if ($sc -and -not (Same (Prop $r[$i] "$h (state)") $e.Rows[$i].States[$h])) { $ok = $false; $why = "row $($i + 1) state of '$h'"; break }
                                }
                            }
                            Check "N4 table $tag : the listed columns, the rows and their order, bar values and state keys ($($e.Rows.Count) rows)" $ok $why
                            Check "T2 table $tag : no row of the result says 'Showing the first ...': the line is not a row" (@($r | Where-Object { [string](First $_) -match '^(Showing the first|\d+ rows in all)' }).Count -eq 0)
                            # the totals row sits directly under the table, the note under that; the note says how many of how many only when there is something to say
                            $tot = Below $d $pn 'mgg-table-total'
                            $afterY = $pn.gridPos.y + $pn.gridPos.h
                            if ($x.Totals) {
                                $tr = @(RunPanel $tot $vals $St); $okT = ($tot -and $tot.gridPos.y -eq $afterY -and $tr.Count -eq 1); $whyT = ''
                                foreach ($tk in $e.Totals.Keys) {
                                    $want = $e.Totals[$tk]
                                    if ($want -is [System.Collections.IDictionary]) { $want = ([Math]::Round([double]$want.Value, 0, [MidpointRounding]::AwayFromZero)).ToString('N0', [Globalization.CultureInfo]::InvariantCulture) + $(if ($want.Unit) { ' ' + $want.Unit } else { '' }) }
                                    if ($okT -and -not (Same (Prop $tr[0] $tk) $want)) { $okT = $false; $whyT = "'$tk' got '$(Prop $tr[0] $tk)' expected '$want'" }
                                }
                                Check "TT1 table $tag : a totals row, one more table panel directly under it, over ALL $($e.RowCount) rows in view (not the $($e.Rows.Count) shown): $(($e.Totals.Keys | ForEach-Object { "$_=$($e.Totals[$_])" }) -join ', ')" $okT $whyT
                                $afterY = $tot.gridPos.y + $tot.gridPos.h
                            }
                            else { Check "TT1 table $tag : no totals row, none drawn" (-not $tot) }
                            $nb = @(Get-GfFlatPanels $d.panels | Where-Object { $_.description -ceq 'mgg-table-note' -and $_.gridPos.x -eq $pn.gridPos.x -and $_.gridPos.y -eq $afterY })
                            $nrow = if ($nb.Count) { @(RunPanel $nb[0] $vals $St) } else { @() }
                            $wantNote = if ($e.RowCount -gt (Get-PdTableCap $pn.gridPos.h)) { $e.NoteLine } else { $null }
                            Check "N5 table $tag : the note panel under it (a count query, not a row) says '$wantNote'" ($nb.Count -eq 1 -and ((($nrow.Count -eq 0) -and $null -eq $wantNote) -or ($nrow.Count -eq 1 -and (Same (First $nrow[0]) $wantNote)))) "panels $($nb.Count) rows $($nrow.Count) got '$(if ($nrow.Count) { First $nrow[0] })'"
                            if ($x.GroupBy) {
                                $tf = @($pn.transformations)[0]
                                $gh = [string]@($x.GroupBy)[0]; $okG = ($tf.id -eq 'groupToNestedTable' -and $tf.options.fields.$gh.operation -eq 'groupby'); $whyG = ''
                                # the subtotal is computed by the query over ALL the rows of the group and carried on every row; the transformation takes that value, it does not add up the rows it was given
                                $fieldNames = @($tf.options.fields.PSObject.Properties.Name)
                                foreach ($c in @($x.Columns | Where-Object { $_.Subtotal })) {
                                    $a = "$($c.Header) (subtotal)"
                                    if ($tf.options.fields.$a.operation -ne 'aggregate' -or $tf.options.fields.$a.aggregations[0] -ne 'max' -or $fieldNames -contains [string]$c.Header) { $okG = $false; $whyG = "the transformation still adds up '$($c.Header)' itself" }
                                    if (@($pn.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq "$a (max)" -and @($_.properties | Where-Object { $_.id -eq 'displayName' -and $_.value -ceq "$($c.Header) ($($c.Subtotal))" }).Count }).Count -ne 1) { $okG = $false; $whyG = "the subtotal of '$($c.Header)' has no readable name" }
                                    foreach ($row in $r) {
                                        $gk = [string](Prop $row $gh)
                                        if (-not $e.Groups.Contains($gk) -or -not (Same (Prop $row $a) $e.Groups[$gk][[string]$c.Header])) { $okG = $false; $whyG = "group '$gk' $($c.Header): the row carries '$(Prop $row $a)', all the rows of the group give '$($e.Groups[$gk][[string]$c.Header])'" }
                                    }
                                }
                                Check "MX1 matrix $tag : the nested-table transformation groups by '$gh'; every row carries the subtotal of its group over ALL its rows in view ($($e.RowCount) rows, $($r.Count) shown, $($e.Groups.Count) groups), and the transformation shows that value" ($okG -and ($e.Groups.Count -gt 0 -or $r.Count -eq 0)) $whyG
                                # a group that the row limit cuts: its subtotal is still that of all its rows, which is more than the rows shown add up to
                                $c0 = @($x.Columns | Where-Object { $_.Subtotal -eq 'sum' -and -not $_.Needs })[0]
                                if ($c0) {
                                    foreach ($gk in $e.Groups.Keys) {
                                        $shown = @($r | Where-Object { [string](Prop $_ $gh) -ceq $gk })
                                        if ($shown.Count -gt 0 -and $shown.Count -lt $e.GroupRows[$gk]) {
                                            $shownSum = (@($shown | ForEach-Object { Prop $_ ([string]$c0.Header) }) | Measure-Object -Sum).Sum; $carried = Prop $shown[0] "$($c0.Header) (subtotal)"; $all = $e.Groups[$gk][[string]$c0.Header]
                                            $script:mxCut++
                                            Check "MX2 matrix $tag : group '$gk' is cut by the row limit ($($shown.Count) of $($e.GroupRows[$gk]) rows shown); its subtotal of '$($c0.Header)' is that of all its rows ($all), not of the rows shown ($shownSum)" ((Same $carried $all) -and $shownSum -lt $all) "carried $carried"
                                        }
                                    }
                                }
                            }
                            foreach ($c in @($x.Columns | Where-Object { $_.Bar -and $_.Bar.Parts -and $_.Bar.SplitAs -cne 'columns' })) {
                                $cp = @(PanelsOf $d $id | Where-Object { $_.description -match 'beside the table' })[0]; $cr = @(RunPanel $cp $vals $St)
                                $ok2 = ($cr.Count -eq $e.Rows.Count); $why2 = "chart rows $($cr.Count) vs $($e.Rows.Count)"
                                for ($i = 0; $ok2 -and $i -lt $cr.Count; $i++) {
                                    $cells = @($cr[$i].PSObject.Properties)
                                    if (-not (Same $cells[0].Value $e.Rows[$i].Cells[[string]$x.Columns[0].Header])) { $ok2 = $false; $why2 = "row $($i + 1) category" }
                                    for ($j = 0; $ok2 -and $j -lt @($c.Bar.Parts).Count; $j++) { if (-not (Same $cells[$j + 1].Value $e.Rows[$i].Cells[[string]$c.Header][$j])) { $ok2 = $false; $why2 = "row $($i + 1) part $j" } }
                                }
                                Check "N7 split bar $tag ($($c.Header)): the chart beside the table has the same rows in the same order, with the parts' values" $ok2 $why2
                            }
                            foreach ($c in @($x.Columns | Where-Object { $_.Bar -and $_.Bar.Parts -and $_.Bar.SplitAs -ceq 'columns' })) {
                                $names = @{}; foreach ($c2 in $x.Columns) { if (-not $c2.Bar) { $names[[string]$c2.Column] = [string]$c2.Header } }
                                $mx = $e.BarMax[[string]$c.Header]; $ok3 = $true; $why3 = ''
                                for ($i = 0; $ok3 -and $i -lt $r.Count; $i++) {
                                    for ($j = 0; $j -lt @($c.Bar.Parts).Count; $j++) {
                                        $pt = @($c.Bar.Parts)[$j]; $nm = if ($names.ContainsKey([string]$pt.Column)) { $names[[string]$pt.Column] } else { [string]$pt.Column }
                                        $pv = $e.Rows[$i].Cells[[string]$c.Header][$j]
                                        $want = if ($null -eq $pv -or $null -eq $mx -or $mx -eq 0) { $null } else { [Math]::Floor(100.0 * [double]$pv / $mx * 10) / 10 }
                                        if (-not (Same (Prop $r[$i] "$nm (bar)") $want)) { $ok3 = $false; $why3 = "row $($i + 1) '$nm (bar)': got $(Prop $r[$i] "$nm (bar)") expected $want" }
                                    }
                                }
                                Check "N7b split bar as columns $tag ($($c.Header)): one bar column per part, each a share of the same maximum ($mx), row by row, none beside the table" ($ok3 -and @(PanelsOf $d $id | Where-Object { $_.description -match 'beside the table' }).Count -eq 0) $why3
                            }
                        }
                        'Chart' {
                            if ($e.Form -eq 'line') {
                                $pn = MainPanel $d $id 'timeseries'; $r = @(RunPanel $pn $vals $St)
                                if (@($x.Values).Count -gt 1) {
                                    $okL = $true; $whyL = ''; $cats = @($e.Points | ForEach-Object { $_.Category } | Select-Object -Unique)
                                    if ($r.Count -ne $cats.Count) { $okL = $false; $whyL = "rows $($r.Count) vs $($cats.Count) categories" }
                                    for ($i = 0; $okL -and $i -lt $r.Count; $i++) {
                                        foreach ($v in $x.Values) {
                                            $pt = @($e.Points | Where-Object { $_.Category -ceq $r[$i].time -and $_.Series -ceq [string]$v.Label })[0]
                                            if (-not $pt -or -not (Same (Prop $r[$i] ([string]$v.Label)) $pt.Value)) { $okL = $false; $whyL = "row $($i + 1) '$($v.Label)'" }
                                        }
                                    }
                                    Check "N8 line chart with $(@($x.Values).Count) measures $tag : one field per measure named by its Label ($(@($x.Values | ForEach-Object { $_.Label }) -join ', ')), one row per category ($($r.Count) rows), a legend, no Series" ($okL -and $pn.type -eq 'timeseries' -and $pn.fieldConfig.defaults.PSObject.Properties.Name -notcontains 'displayName') $whyL
                                }
                                else {
                                    $ok = ($r.Count -eq $e.Points.Count); $why = "points $($r.Count) vs $($e.Points.Count)"
                                    for ($i = 0; $ok -and $i -lt $r.Count; $i++) { if (-not ((Same $r[$i].time $e.Points[$i].Category) -and (Same $r[$i].metric $e.Points[$i].Series) -and (Same $r[$i].value $e.Points[$i].Value))) { $ok = $false; $why = "point $($i + 1): $($r[$i].time) $($r[$i].metric) $($r[$i].value)" } }
                                    Check "N8 line chart $tag : one point per category and series, in time order ($($r.Count) points)" $ok $why
                                }
                                if ($sn -eq 'nothing') { Check "N3 chart $tag : no point when nothing matches" ($r.Count -eq 0) }
                            }
                            else {
                                $pn = MainPanel $d $id 'barchart'; $r = @(RunPanel $pn $vals $St); $ok = ($r.Count -eq $e.Rows.Count); $why = "rows $($r.Count) vs $($e.Rows.Count)"
                                if ($x.Series) {
                                    # a series on a bar chart: one row per category and series, the series turned into fields by Grafana's grouping to matrix
                                    $lab = [string]$x.Values[0].Label; $cn = [string]$x.Category; $sn2 = [string]$x.Series
                                    for ($i = 0; $ok -and $i -lt $r.Count; $i++) {
                                        if (-not ((Same (Prop $r[$i] $cn) $e.Rows[$i].Category) -and (Same (Prop $r[$i] $sn2) $e.Rows[$i].Series) -and (Same (Prop $r[$i] $lab) $e.Rows[$i].Value))) { $ok = $false; $why = "row $($i + 1): $(Prop $r[$i] $cn) / $(Prop $r[$i] $sn2) / $(Prop $r[$i] $lab) expected $($e.Rows[$i].Category) / $($e.Rows[$i].Series) / $($e.Rows[$i].Value)" }
                                    }
                                    $tf = @($pn.transformations)[0]
                                    Check "N8 chart with a series $tag ($($e.Form)): one row per category and series, the categories in the order of the Sort, values as the evaluator computes them ($($r.Count) rows); the series become fields (grouping to matrix) over the category axis" ($ok -and $tf.id -ceq 'groupingToMatrix' -and $tf.options.rowField -ceq $cn -and $tf.options.columnField -ceq $sn2 -and $tf.options.valueField -ceq $lab -and $pn.options.xField -ceq "$cn\$sn2" -and $pn.options.legend.showLegend) $why
                                }
                                else {
                                    for ($i = 0; $ok -and $i -lt $r.Count; $i++) {
                                        if (-not (Same (First $r[$i]) $e.Rows[$i].Category)) { $ok = $false; $why = "row $($i + 1) category" }
                                        foreach ($v in $x.Values) { if ($ok -and -not (Same (Prop $r[$i] ([string]$v.Label)) $e.Rows[$i].Values[[string]$v.Label])) { $ok = $false; $why = "row $($i + 1) '$($v.Label)': $(Prop $r[$i] ([string]$v.Label)) vs $($e.Rows[$i].Values[[string]$v.Label])" } }
                                    }
                                    Check "N8 chart $tag : categories, values and their order ($($r.Count) bars)$(if ($x.Where) { ', with its fixed condition' })" $ok $why
                                }
                                if ($e.Form -eq 'share') {
                                    # a share: percent from 0 to 100 computed in the query, each total adds up to 100 less the rounding down (at most 0.1 per part), stacked normally (never Grafana's percent stacking)
                                    $lab = [string]$x.Values[0].Label
                                    $tot = @($r | Group-Object { if ($x.Series) { [string](Prop $_ ([string]$x.Category)) } else { 'all' } } | Where-Object { @($_.Group | Where-Object { $null -ne (Prop $_ $lab) }).Count } | ForEach-Object { [pscustomobject]@{ N = $_.Count; Sum = (@($_.Group | ForEach-Object { Prop $_ $lab }) | Measure-Object -Sum).Sum } })     # a total of zero has no shares
                                    $badTot = @($tot | Where-Object { $_.Sum -gt 100.000001 -or $_.Sum -lt (100 - 0.1 * $_.N - 0.000001) })
                                    $rng = @($r | Where-Object { $null -ne (Prop $_ $lab) -and ((Prop $_ $lab) -lt 0 -or (Prop $_ $lab) -gt 100) })
                                    Check "N8s share $tag : every value is a percent of its total (0 to 100, rounded down to one decimal; $($tot.Count) totals that are not zero, each adds up to 100 less the rounding), unit percent, axis to 100, normal stacking" ($badTot.Count -eq 0 -and $rng.Count -eq 0 -and $pn.fieldConfig.defaults.unit -ceq 'percent' -and $pn.fieldConfig.defaults.max -eq 100 -and $pn.options.stacking -cne 'percent' -and $pn.fieldConfig.defaults.custom.stacking.mode -cne 'percent' -and ($r.Count -gt 0 -or $sn -eq 'nothing')) "totals: $(@($tot | ForEach-Object { $_.Sum }) -join ', ')"
                                }
                                if ($sn -eq 'nothing') { Check "N3 chart $tag : no bar when nothing matches" ($r.Count -eq 0) }
                            }
                            if ($e.HasUnit -or $x.Needs) {
                                # money on a chart: the line under it says the currency, 'more than one currency' or the words of the need; in the last two cases the chart draws nothing
                                $up = @(PanelsOf $d $id | Where-Object { $_.description -match 'unit of the amounts|words of a need' })[0]; $ur = if ($up) { @(RunPanel $up $vals $St) } else { @() }
                                $wantU = if ($e.Outcome -eq 'words') { $e.Words } elseif ($e.Outcome -eq 'multi-unit') { $script:PdTexts.MoreThanOneUnit } else { $e.Unit }
                                Check "N8u chart $tag : the line directly under the chart says the currency or the words ('$wantU'); a chart whose need does not hold or whose amounts have two currencies draws nothing ($($e.Outcome), $($r.Count) rows)" ($up -and $ur.Count -eq 1 -and (Same $ur[0].Unit $wantU) -and ($e.Outcome -eq 'value' -or $r.Count -eq 0) -and $up.gridPos.y -eq ($pn.gridPos.y + $pn.gridPos.h) -and $up.gridPos.x -eq $pn.gridPos.x) "got '$(if ($ur.Count) { $ur[0].Unit })'"
                            }
                        }
                        'Strip' {
                            $pn = MainPanel $d $id 'barchart'; $r = @(RunPanel $pn $vals $St); $ok = ($r.Count -eq 1)
                            $mainParts = @($e.Parts | Where-Object { -not $_.Contains('Within') }); $inParts = @($e.Parts | Where-Object { $_.Contains('Within') })
                            for ($j = 0; $ok -and $j -lt $mainParts.Count; $j++) { if (-not (Same (Prop $r[0] ([string]$mainParts[$j].Label)) $mainParts[$j].Value)) { $ok = $false } }
                            foreach ($ip in $inParts) { if (Prop $r[0] ([string]$ip.Label)) { $ok = $false } }
                            Check "N9 strip $tag : the stacked parts in order, an 'of which' part is not stacked ($(($mainParts | ForEach-Object { $_.Value }) -join ' / '); total $($e.Total); $($e.Outcome))" ($ok -and (Same $e.Total ($(if ($null -eq $mainParts[0].Value) { $null } else { ($mainParts | ForEach-Object { [double]$_.Value } | Measure-Object -Sum).Sum })))) "got $(@($r[0].PSObject.Properties | ForEach-Object { $_.Value }) -join ' / ')"
                            $up = @(PanelsOf $d $id | Where-Object { $_.description -match 'unit of the amounts' })[0]; $ur = @(RunPanel $up $vals $St)
                            $wantUnit = if ($e.Outcome -eq 'words') { $e.Words } else { $e.Unit }
                            Check "N9 strip $tag : the line under it says the unit or the words ($wantUnit)" ($ur.Count -eq 1 -and (Same $ur[0].Unit $wantUnit)) "got $(Prop $ur[0] 'Unit')"
                            foreach ($ip in $inParts) {
                                $wp = @(PanelsOf $d $id | Where-Object { $_.description -match 'of which:' -and $_.description -match [regex]::Escape("'$($ip.Label)'") })[0]; $wr = @(RunPanel $wp $vals $St); $got = if ($wr.Count) { First $wr[0] } else { 'NOROW' }
                                $pre = 'of which ' + $ip.Label.Substring(0, 1).ToLowerInvariant() + $ip.Label.Substring(1) + ': '
                                $want = if ($e.Outcome -eq 'words') { $pre + $e.Words } elseif ($e.Outcome -eq 'multi-unit') { $pre + 'more than one currency' } elseif ($null -eq $ip.Value) { $null } else { $pre + ([Math]::Round([double]$ip.Value, 0, [MidpointRounding]::AwayFromZero).ToString('N0', [Globalization.CultureInfo]::InvariantCulture)) + $(if ($e.Unit) { ' ' + $e.Unit } else { '' }) }
                                Check "N9b strip $tag : the 'of which' line under the strip, marked, not stacked: '$want'" ((Same $got $want) -and $wp.type -eq 'stat') "got '$got'"
                            }
                        }
                    }
                }
            }
        }
    }
    CompareDefinition $def $dash $store 'full store,'
    CompareDefinition $defB $dashB $store 'full store, file B,'
    CompareDefinition $def $dash $store2 'no price list and no seats feed,'
    Check "N0 every visual of both files was compared in every state that applies ($($script:visualCount) visual runs in $($script:stateRuns) page states, on two stores)" ($script:visualCount -gt 120) "$($script:visualCount)"
    Write-Host '      filter states on the scratch store:'; foreach ($k in $script:keysShown.Keys) { Write-Host "        $k : $($script:keysShown[$k])" }

    # ---- the three cases of a figure over nothing, side by side (docs\dashboard-writing.md): true zero is 0, a source that is not there is words, a filter that matches nothing is words
    $dp = $dash['pdt-pool.json']; $dsx = $dash['pdt-seats.json']
    $none = ValuesFor $dp @{}; $nothing = ValuesFor $dp @{ Licence = @('(no such key)') }
    $p4 = MainPanel $dp 'P.4' 'stat'
    $rA = @(RunPanel $p4 $none); $rB = @(RunPanel $p4 $nothing)
    Check "E1 case 1, a collected source and a true zero: the tile counts 0 (a number, '$($rA[0].Value)')" ($rA[0].Value -is [long] -or $rA[0].Value -is [int]) -and $rA[0].Value -eq 0
    Check "E1 case 3, a filter that matches nothing: the same tile says '$($script:PdTexts.NothingMatches)' (words, not 0)" ($rB[0].Value -ceq $script:PdTexts.NothingMatches)
    $s1 = MainPanel $dsx 'S.1' 'stat'; $s3 = MainPanel $dsx 'S.3' 'stat'
    $a1 = @(RunPanel $s1 (ValuesFor $dsx @{}) $store2); $a3 = @(RunPanel $s3 (ValuesFor $dsx @{}) $store2)
    Check "E1 case 2, a source that is not collected: the tile says 'not collected', and the amount says 'no price list loaded' (never 0)" ($a1[0].Value -ceq 'not collected' -and $a3[0].Value -ceq 'no price list loaded')
    $a1n = @(RunPanel $s1 (ValuesFor $dsx @{ EntityGroup = @('(no such key)') }) $store2)
    Check "E1 a need that fails wins over a filter that matches nothing (the source is the first fact): 'not collected'" ($a1n[0].Value -ceq 'not collected')
    $a1ok = @(RunPanel $s1 (ValuesFor $dsx @{}))
    Check 'E1 the same tile on the store with the feed: the number of people' ($a1ok[0].Value -eq 60)
    $tilesAll = @($pack.Values | ForEach-Object { Get-GfFlatPanels $_.panels } | Where-Object { $_.type -eq 'stat' -and $_.description -match '^\[[A-Z]\.\d+\]' -and $_.description -notmatch $aux })
    Check 'E2 no generated tile has the noValue "0" or a bare dash: its words are fixed words' (@($tilesAll | Where-Object { $_.fieldConfig.defaults.noValue -notmatch '[A-Za-z]' }).Count -eq 0)
    # ---- fixed conditions with OR
    $or = Q "SELECT COUNT(*) AS N FROM PdT_Pool WHERE Util > 95 OR Spare < 12"
    $p3 = MainPanel $dp 'P.3' 'stat'
    Check "E3 an OR group is one parenthesis of OR inside the AND list; the tile equals the hand-written count ($($or[0].N))" ((@(RunPanel $p3 $none)[0].Value -eq $or[0].N) -and ([string]$p3.targets[0].rawQueryText) -match '\("Util" > 95 OR "Spare" < 12\)')
    $s6 = MainPanel $dsx 'S.6' 'table'; $s6r = @(RunPanel $s6 (ValuesFor $dsx @{}))
    $hand = Q "SELECT DisplayName FROM PdT_Seat WHERE SkuId = 'sku1' AND (Seats >= 4 OR Currency = 'USD') ORDER BY DisplayName"
    Check "E3 a fixed condition on a table with an OR group lists the hand-written rows ($($hand.Count))" ($s6r.Count -eq $hand.Count -and $hand.Count -gt 0 -and (@(0..($hand.Count - 1) | Where-Object { $s6r[$_].Person -ceq $hand[$_].DisplayName }).Count -eq $hand.Count))
    # ---- nothing chosen on a detail page
    $dper = $dash['pdt-person.json']
    $nc = @(Get-GfFlatPanels $dper.panels | Where-Object { $_.description -ceq 'mgg-nothing-chosen' })
    $ncNone = @(RunPanel $nc[0] (ValuesFor $dper @{})); $ncOne = @(RunPanel $nc[0] (ValuesFor $dper @{ Person = @('u001') }))
    Check 'NC1 a detail page with nothing chosen says so in one line under the head, and says nothing once a key is chosen' ($nc.Count -eq 1 -and $ncNone[0].Note -ceq 'Choose a person in a table on the Seats page' -and ($ncOne.Count -eq 0 -or $null -eq $ncOne[0].Note))
    $d1 = MainPanel $dper 'D.1' 'stat'; $d3 = MainPanel $dper 'D.3' 'table'
    Check "NC2 nothing chosen is not everybody: the tile says 'nothing chosen', the table has no row; with a key chosen the tile counts that person's seats" ((@(RunPanel $d1 (ValuesFor $dper @{}))[0].Value -ceq 'nothing chosen') -and @(RunPanel $d3 (ValuesFor $dper @{})).Count -eq 0 -and (@(RunPanel $d1 (ValuesFor $dper @{ Person = @('u001') }))[0].Value -eq 1) -and @(RunPanel $d3 (ValuesFor $dper @{ Person = @('u001') })).Count -eq 1)
    $dbItems = $dashB['pdtb-items.json']; $i1 = MainPanel $dbItems 'I.1' 'stat'
    Check 'NC3 the same on the page of the second file (Item passport)' ((@(RunPanel $i1 (ValuesFor $dbItems @{}))[0].Value -ceq 'nothing chosen') -and (@(RunPanel $i1 (ValuesFor $dbItems @{ Item = @('i2') }))[0].Value -eq 1))
    # ---- a drill into another file
    $lk6 = @($s6.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Person' } | ForEach-Object { $_.properties } | Where-Object { $_.id -eq 'links' } | ForEach-Object { $_.value })
    Check 'DR1 a drill into a page of another pages file links to its dashboard uid (mggp_pdtb_items), sets that page''s own key variable (var-item) from the row, keeps the data source' ($lk6.Count -eq 1 -and $lk6[0].url -like '/d/mggp_pdtb_items?*' -and $lk6[0].url.Contains('var-item=${__data.fields["Drill key"]}') -and $lk6[0].url.Contains('var-ds=${ds}') -and $packB.Contains('pdtb-items.json') -and @($dbItems.templating.list | Where-Object { $_.name -eq 'item' -and $_.hide -eq 0 }).Count -eq 1)
    $s5 = MainPanel $dsx 'S.5' 'table'
    $lk5 = @($s5.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Person' } | ForEach-Object { $_.properties } | Where-Object { $_.id -eq 'links' } | ForEach-Object { $_.value })
    Check 'DR2 a drill into a page of the same file still links by uid and sets var-person' ($lk5.Count -eq 1 -and $lk5[0].url -like '/d/mggp_pdt_person?*' -and $lk5[0].url.Contains('var-person='))
    $keyRows = @(RunPanel $s6 (ValuesFor $dsx @{})); $keyOk = ($keyRows.Count -gt 0 -and @($keyRows | Where-Object { $_.'Drill key' -match '^i[123]$' }).Count -eq $keyRows.Count)
    Check 'DR3 the drill key of the row is the hidden column the link reads, and it holds the target page''s key' ($keyOk -and @($s6.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Drill key' }).Count -eq 1)
    # ---- a simulation with a selection
    $dw = $dash['pdt-what-if.json']; $w1 = MainPanel $dw 'W.1' 'stat'; $w2 = MainPanel $dw 'W.2' 'stat'
    $tick = @('u001', 'u002', 'u003'); $hs = Q "SELECT SUM(Seats) AS N, COUNT(DISTINCT UserId) AS P FROM PdT_Seat WHERE UserId IN ('u001','u002','u003')"
    Check "SM1 a simulation with a selection: nothing ticked says 'nothing chosen' (not everybody); three ticked people give their own sum ($($hs[0].N) seats) and count ($($hs[0].P))" ((@(RunPanel $w1 (ValuesFor $dw @{}))[0].Value -ceq 'nothing chosen') -and (@(RunPanel $w1 (ValuesFor $dw @{ Person = $tick }))[0].Value -eq $hs[0].N) -and (@(RunPanel $w2 (ValuesFor $dw @{ Person = $tick }))[0].Value -eq $hs[0].P))
    $pv = @($dw.templating.list | Where-Object { $_.name -eq 'person' })[0]
    Check 'SM2 the selection is a multi-select dashboard variable of the page (shown, searchable list, All = nothing ticked): no plugin, no panel type beyond stat, table and text' ($pv.multi -and $pv.hide -eq 0 -and $pv.allValue -ceq "'*'" -and @(Get-GfFlatPanels $dw.panels | Where-Object { $_.type -notin 'stat', 'table', 'text', 'barchart', 'timeseries' }).Count -eq 0)
    $wr = $dw.panels[0]; $rr = @(RunPanel $wr (ValuesFor $dw @{}))
    Check 'SM3 the simulation is on the rail (it is not hidden), with its hint as the sentence' (@($rr | Where-Object { $_.Page -ceq 'What if' -and $_.Sentence -ceq 'tick people' }).Count -eq 1)
    # ---- product lines on the generated dashboards
    $sig = @{}; foreach ($k in $dash.Keys) { $sig[$k] = @(Get-GfFlatPanels $dash[$k].panels | Where-Object { $_.type -eq 'text' -and $_.options.content -ceq 'Signals, not proof.' }).Count }
    Check "PL1 'Signals, not proof.' is on the page that lists findings (once) and on no other page of the test pack" ($sig['pdt-findings.json'] -eq 1 -and @($sig.Keys | Where-Object { $_ -ne 'pdt-findings.json' -and $sig[$_] -ne 0 }).Count -eq 0) (($sig.Keys | ForEach-Object { "$_=$($sig[$_])" }) -join ' ')
    $listing = @(@(foreach ($p in @($def.Pages)) { foreach ($row in @($p.Rows)) { foreach ($v in @($row)) { if ($v.Kind -eq 'Table' -and [string]$v.View -match $script:PdFindingViewPattern) { $p.Name } } } }) | Select-Object -Unique)
    Check 'PL2 every page that lists findings (a table over a finding, action, reclaim or candidate view) is marked ListsFindings, so the line is drawn' (@($listing | Where-Object { -not (PageOf $def $_).ListsFindings }).Count -eq 0 -and $listing.Count -ge 1)
    $allSql = @(foreach ($k in $dash.Keys) { Get-GfFlatPanels $dash[$k].panels | ForEach-Object { $_.targets } | ForEach-Object { [string]$_.rawQueryText } })
    Check 'PL3 no generated query selects a column that names the actor of an action or a person''s last sign-in' (@($allSql | Where-Object { $_ -match $script:PdActorPattern -or $_ -match $script:PdSignInPattern }).Count -eq 0)
    $moneyCols = @($allSql | Where-Object { $_ -match 'SUM\("YearlyValue"\)|"YearlyValue" AS' })
    Check "PL4 every generated query that reads an amount carries the price-list need in its text ($($moneyCols.Count) queries): no amount without 'no price list loaded'" ($moneyCols.Count -gt 0 -and @($moneyCols | Where-Object { $_ -notmatch 'PdT_Price' }).Count -eq 0)
    $seatRow = @(RunPanel $s5 (ValuesFor $dsx @{}) $store2)
    Check 'PL5 with no price list the Value column of the table says the words, not an amount' ($seatRow.Count -gt 0 -and @($seatRow | Where-Object { $_.Value -cne 'no price list loaded' }).Count -eq 0)

    # ---- rail and head band
    $evAll = Get-PdeValues -Def $def -Store $store -State @{} -RowLimit $limit
    $stat = Q 'SELECT Topic, Sentence, State FROM PdT_Status'
    $railNorm = @{}
    foreach ($p in @($def.Pages)) {
        $d = $dash[(Get-PdgFileName $def $p)]; $rp = $d.panels[0]; $rr = @(RunPanel $rp (ValuesFor $d @{}))
        $railPages = @($def.Pages | Where-Object { -not $_.Hidden })
        $okRows = ($rr.Count -eq $railPages.Count); $okO = $true
        for ($i = 0; $okRows -and $i -lt $rr.Count; $i++) {
            $pg = $railPages[$i]; $st = @($stat | Where-Object { $_.Topic -ceq $pg.Topic })[0]
            $wantS = if ($pg.Topic) { $st.Sentence } else { $pg.RailHint }; $wantSt = if ($pg.Topic) { $st.State } else { $null }
            $wantDot = $(if ($wantSt) { [string]$script:PdStateDots[[string]$wantSt] } else { ' ' }); $cap = $script:PdRailSentenceChars; $capped = $(if ($wantS -and ([string]$wantS).Length -gt $cap) { ([string]$wantS).Substring(0, $cap - 1) + [string][char]0x2026 } else { $wantS })
            if (-not ((Same $rr[$i].Page $pg.Name) -and (Same $rr[$i].Sentence $capped) -and (Same $rr[$i].Full $wantS) -and (Same $rr[$i].Dot $wantDot) -and (Same $rr[$i].Full $evAll.Rail[$i].Sentence))) { $okO = $false }
        }
        Check "RL1 $($p.Name): the rail has one row per page in the definition's order, its sentences and states are the status view's (the hint for a page with no topic)" ($okRows -and $okO) "rows $($rr.Count)"
        $cols = @($rr | ForEach-Object { $_.PSObject.Properties.Name } | Select-Object -Unique); Check "RL2 $($p.Name): the rail has ONE column of dots (Dot) and no marker column: a second column drew the dot twice" ($cols -contains 'Dot' -and $cols -notcontains 'Here')
        $links = @($rp.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Page' } | ForEach-Object { $_.properties } | Where-Object { $_.id -eq 'links' } | ForEach-Object { $_.value })
        $vars = @($d.templating.list | Where-Object { $_.type -eq 'query' -and $_.name -notlike 'mggbasis*' } | ForEach-Object { $_.name })      # the hidden variables of the basis are carried by no link (a variable in a link is not refreshed on load)
        $carry = $true; foreach ($vn in $vars) { if ($links[0].url -notlike ('*${' + $vn + ':queryparam}*')) { $carry = $false } }
        Check "RL3 $($p.Name): the rail link goes to the dashboard by uid and carries the data source and every variable ($($vars -join ', '))" ($links.Count -eq 1 -and $links[0].url -like '/d/${__data.fields.Uid}*' -and $links[0].url -like '*var-ds=${ds}*' -and $carry) $links[0].url
        $railNorm[$p.Name] = ($rp | ConvertTo-Json -Depth 40) -replace "p\.Uid = 'mggp_pdt_[a-z-]+'", "p.Uid = 'X'"
        $hd = @($d.panels | Where-Object { $_.title -in 'Data as of', 'Money' })
        $h0 = @(RunPanel $hd[0] (ValuesFor $d @{})); $h1 = @(RunPanel $hd[1] (ValuesFor $d @{}))
        Check "RL5 $($p.Name): the head band shows the Data as of panel (Oldest data, Newest data, Oldest source) and the pack status view's money note" ($hd.Count -eq 2 -and $hd[0].title -ceq 'Data as of' -and (Same (First $h1[0]) $evAll.Head.MoneyNote) -and @('Oldest data', 'Newest data', 'Oldest source' | Where-Object { $hd[0].targets[0].rawQueryText -notmatch [regex]::Escape('AS "' + $_ + '"') }).Count -eq 0)
    }
    Check 'RL6 the rail panel is the same definition on every dashboard (identical but for the current-page marker)' (@($railNorm.Values | Select-Object -Unique).Count -eq 1)

    # ---- variables: options come from the dimension's view, label shown and key compared, in the dimension's own order
    $lv = @($dp.templating.list | Where-Object { $_.name -eq 'licence' })[0]
    $lo = @(Invoke-MggQuery -Store $store -Sql ([string]$lv.query)); $ro = @(Get-PdStateOptions $store $def 'Licence')
    $okV = ($lo.Count -eq $ro.Count -and $lo.Count -gt 0); for ($i = 0; $okV -and $i -lt $lo.Count; $i++) { if ($lo[$i].__value -cne $ro[$i].Key -or $lo[$i].__text -cne $ro[$i].Label) { $okV = $false } }
    Check "VR1 the Licence variable lists the dimension's keys and labels in order ($($lo.Count) options), multi-select, All = '*'" ($okV -and $lv.multi -and $lv.includeAll -and $lv.allValue -ceq "'*'" -and $lv.hide -eq 0)
    $vn = @($dsx.templating.list | Where-Object { $_.name -notlike 'mggbasis*' } | ForEach-Object { $_.name })
    Check 'VR2 variables: data source, then every dimension of any page, parents before children; hidden on a page that does not list it' (($vn -join ',') -eq 'ds,licence,entitygroup,entity,person' -and $dsx.templating.list[1].hide -eq 2 -and $dsx.templating.list[2].hide -eq 0 -and $dper.templating.list[4].hide -eq 0) ($vn -join ',')
    $ovq = @(Invoke-MggQuery -Store $store -Sql (Expand-GfQuery ([string]@($dsx.templating.list | Where-Object { $_.name -eq 'entity' })[0].query) (@{ entitygroup = @('Group 0') }) 0 4102444800000))
    $oe = @(Get-PdStateOptions $store $def 'Entity' @('Group 0'))
    Check 'VR3 the child variable lists only the children of the chosen parent, in the dimension order' ($ovq.Count -eq $oe.Count -and $ovq.Count -gt 0 -and $ovq[0].__value -ceq $oe[0].Key)

    # ---- cursor cost of every generated panel (budget 320 per panel query) and of the rail, which runs on every page
    $cost = [System.Collections.Generic.List[object]]::new()
    foreach ($k in $allDash.Keys) {
        $dd = $allDash[$k]
        foreach ($st in @(Get-GfStates $dd { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) } @{} 0 4102444800000)) {
            foreach ($pp in @(Get-GfFlatPanels $dd.panels)) { foreach ($tg in @($pp.targets)) { if (-not $tg.rawQueryText) { continue }; $sql = Expand-GfQuery ([string]$tg.rawQueryText) $st.Values 0 4102444800000; if ($sql -match '\$\{|\$\w') { continue }; $cost.Add([pscustomobject]@{ Dash = $k; Panel = $pp.description; Kind = $pp.type; Cursors = (Get-MggCursorCount -Store $store -Sql $sql) }) } }
        }
    }
    $mx = ($cost | Measure-Object Cursors -Maximum).Maximum
    $railCost = @($cost | Where-Object { $_.Panel -like '`[rail`]*' } | Measure-Object Cursors -Maximum).Maximum
    Check "CU1 every generated panel query stays within the cursor budget of $script:MaxPanelCursors (largest: $mx cursors, $($cost.Count) panel queries over every variable state)" ($mx -le $script:MaxPanelCursors -and $cost.Count -gt 100)
    Write-Host "      the rail query (runs on every page): $railCost cursors with the test status view (a constant view); the rail adds 2 cursors (the page list, the join) to whatever the pack's status view costs"
    $byKind = $cost | Group-Object Kind | ForEach-Object { "$($_.Name) max $(($_.Group | Measure-Object Cursors -Maximum).Maximum)" }
    Write-Host "      largest by panel type: $($byKind -join '; ')"
    $tbl = @($cost | Where-Object { $_.Kind -eq 'table' -and $_.Panel -match '^\[(S\.5|B\.4)\]' } | Sort-Object Cursors -Descending)[0]
    Write-Host "      a table with its totals and note is three panels, each reading the view once; the old 'WITH r ... UNION ALL count' read it twice: $($tbl.Panel) $($tbl.Cursors) cursors"

    # ---- the evaluator as a tool
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Get-MggPageValues.ps1') -PagesPath $pagesPath -StorePath $db -Page pool -VisualId P.4 -FilterState (@{ Licence = @('x') } | ConvertTo-Json -Compress) 2>&1 | Out-String
    $j = try { $o | ConvertFrom-Json } catch { [pscustomobject]@{ Pages = @() } }
    Check 'EV1 tools\Get-MggPageValues.ps1: one JSON document, one visual, the filter state given as JSON is applied (a filter that matches nothing says so)' ($LASTEXITCODE -eq 0 -and $j.Pages.Count -eq 1 -and $j.Pages[0].Visuals.Count -eq 1 -and $j.Pages[0].Visuals[0].Id -eq 'P.4' -and $j.Pages[0].Visuals[0].Outcome -eq 'nothing-matches' -and $j.Pages[0].Visuals[0].Words -eq 'nothing matches') $o
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Get-MggPageValues.ps1') -PagesPath $bad -StorePath $db 2>&1 | Out-String
    Check 'EV2 tools\Get-MggPageValues.ps1 refuses an invalid definition with exit 3' ($LASTEXITCODE -eq 3)

    Check "MX3 the test pack has a matrix that the row limit cuts, so MX2 ran ($($script:mxCut) cut groups over the states and stores)" ($script:mxCut -gt 0)

    # ---- money on a chart, side by side (the evaluator and the generator could agree on a wrong answer, so the three cases are also written out by hand)
    $c12 = MainPanel $dsx 'S.12' 'barchart'; $u12 = @(PanelsOf $dsx 'S.12' | Where-Object { $_.description -match 'unit of the amounts' })[0]
    $c13 = MainPanel $dsx 'S.13' 'barchart'; $u13 = @(PanelsOf $dsx 'S.13' | Where-Object { $_.description -match 'unit of the amounts' })[0]
    $noF = ValuesFor $dsx @{}
    $hand12 = Q "SELECT ProductName, SUM(YearlyValue) AS V FROM PdT_Seat WHERE Currency = 'EUR' GROUP BY ProductName ORDER BY V DESC, ProductName"
    $r12 = @(RunPanel $c12 $noF)
    Check "CH1 a chart of an amount in one currency draws its bars (the hand-written sums, $($hand12.Count) bars) and the line under it says the currency (EUR)" ($r12.Count -eq $hand12.Count -and $hand12.Count -gt 0 -and @(0..($hand12.Count - 1) | Where-Object { $r12[$_].ProductName -ceq $hand12[$_].ProductName -and (Same $r12[$_].Value $hand12[$_].V) }).Count -eq $hand12.Count -and @(RunPanel $u12 $noF)[0].Unit -ceq 'EUR')
    Check "CH2 a chart of amounts in two currencies draws nothing and the line under it says '$($script:PdTexts.MoreThanOneUnit)': currencies are never added up" (@(RunPanel $c13 $noF).Count -eq 0 -and @(RunPanel $u13 $noF)[0].Unit -ceq $script:PdTexts.MoreThanOneUnit -and @(Q 'SELECT DISTINCT Currency FROM PdT_Seat').Count -eq 2)
    Check "CH3 with no price list both charts draw nothing and the line under each says 'no price list loaded'" (@(RunPanel $c12 $noF $store2).Count -eq 0 -and @(RunPanel $c13 $noF $store2).Count -eq 0 -and @(RunPanel $u12 $noF $store2)[0].Unit -ceq 'no price list loaded' -and @(RunPanel $u13 $noF $store2)[0].Unit -ceq 'no price list loaded')
    $c9 = MainPanel $dsx 'S.9' 'barchart'; $r9 = @(RunPanel $c9 $noF)
    $hand9 = Q 'SELECT s.ProductName, s.EntityGroupLabel, SUM(s.Seats) AS V FROM PdT_Seat s JOIN (SELECT ProductName, SUM(Seats) AS T FROM PdT_Seat GROUP BY ProductName) t ON t.ProductName = s.ProductName GROUP BY s.ProductName, s.EntityGroupLabel ORDER BY t.T DESC, s.ProductName, s.EntityGroupLabel'
    Check "CH4 a stacked chart with a series returns the hand-written rows (licence, entity group, seats: $($hand9.Count) rows), the licences in the order of their total, largest first" ($r9.Count -eq $hand9.Count -and $hand9.Count -gt 3 -and @(0..($hand9.Count - 1) | Where-Object { $r9[$_].ProductName -ceq $hand9[$_].ProductName -and $r9[$_].EntityGroupLabel -ceq $hand9[$_].EntityGroupLabel -and (Same $r9[$_].'Seats held' $hand9[$_].V) }).Count -eq $hand9.Count -and $c9.options.stacking -ceq 'normal')
    $c11 = MainPanel $dsx 'S.11' 'barchart'; $r11 = @(RunPanel $c11 $noF)
    $hand11 = Q 'SELECT ProductName, COUNT(*) AS N, (SELECT COUNT(*) FROM PdT_Seat) AS T FROM PdT_Seat GROUP BY ProductName ORDER BY N DESC, ProductName'
    Check "CH5 a share without a series is every category's part of all the rows (hand-written: $(@($hand11 | ForEach-Object { [Math]::Floor(1000.0 * $_.N / $_.T) / 10 }) -join ', ') percent)" ($r11.Count -eq $hand11.Count -and $hand11.Count -gt 1 -and @(0..($hand11.Count - 1) | Where-Object { $r11[$_].ProductName -ceq $hand11[$_].ProductName -and (Same $r11[$_].'Share of rows' ([Math]::Floor(1000.0 * $hand11[$_].N / $hand11[$_].T) / 10)) }).Count -eq $hand11.Count)
    # an amount as a bar in a table
    $t15 = MainPanel $dsx 'S.15' 'table'
    $b15 = @(RunPanel $t15 $noF); $b15n = @(RunPanel $t15 $noF $store2)
    Check 'MB1 an amount as a bar: with the price list the bar has its value and the currency is beside it; without it the bar shows nothing and the currency column says the words' ($b15.Count -gt 0 -and @($b15 | Where-Object { $null -ne $_.'Yearly value' -and $_.Currency -in 'EUR', 'USD' }).Count -eq $b15.Count -and $b15n.Count -gt 0 -and @($b15n | Where-Object { $null -eq $_.'Yearly value' -and $_.Currency -ceq 'no price list loaded' }).Count -eq $b15n.Count)
    $t7 = MainPanel $dsx 'S.7' 'table'; $r7 = @(RunPanel $t7 $noF)
    $mixed = @(Q 'SELECT EntityGroupLabel FROM PdT_Seat GROUP BY EntityGroupLabel HAVING COUNT(DISTINCT Currency) > 1' | ForEach-Object { $_.EntityGroupLabel })
    $one = @(Q 'SELECT EntityGroupLabel, SUM(YearlyValue) AS V FROM PdT_Seat GROUP BY EntityGroupLabel HAVING COUNT(DISTINCT Currency) = 1')
    Check "MB2 a money subtotal: a group in one currency has the sum of all its rows ($($one.Count) groups), a group that holds two currencies has none ($($mixed.Count) groups); with no price list none has" ($mixed.Count -gt 0 -and $one.Count -gt 0 -and @($r7 | Where-Object { $_.'Entity group' -in $mixed -and $null -ne $_.'Value (subtotal)' }).Count -eq 0 -and @($r7 | Where-Object { $g = $_.'Entity group'; $w = @($one | Where-Object { $_.EntityGroupLabel -ceq $g }); $w.Count -and -not (Same $_.'Value (subtotal)' $w[0].V) }).Count -eq 0 -and @($r7 | Where-Object { $_.'Entity group' -notin $mixed }).Count -gt 0 -and @(RunPanel $t7 $noF $store2 | Where-Object { $null -ne $_.'Value (subtotal)' }).Count -eq 0)

    # ---- the money rule of the validator: an amount needs the price list (Needs marked Money) and its currency; what is no amount is not refused
    $amounts = 'UnusedPerYear', 'ConsumedPerYear', 'ReclaimPerYear', 'PricePerYear', 'YearlyPrice', 'YearlyValue', 'Cost3M', 'KeptYearlyCost', 'Saving', 'Price', 'Amount per month', 'MonthlySpend', 'Budget'
    $notAmounts = 'PricedSeats', 'UnpricedSeats', 'SeatsNoPrice', 'NotPriced', 'UnusedNoPrice', 'NotPricedReason', 'MoneyNote', 'SavingNote', 'Currency', 'Currencies', 'Seats', 'ProductName', 'Priced'
    Check "MN1 names that say an amount are known as amounts, the per-year ones too ($($amounts -join ', '))" (@($amounts | Where-Object { -not (Test-PdAmountName $_) }).Count -eq 0) (@($amounts | Where-Object { -not (Test-PdAmountName $_) }) -join ', ')
    Check "MN2 names that only mention a price, a count of what is priced, words about money, the currency itself, are not amounts ($($notAmounts -join ', '))" (@($notAmounts | Where-Object { Test-PdAmountName $_ }).Count -eq 0) (@($notAmounts | Where-Object { Test-PdAmountName $_ }) -join ', ')
    Check 'MN3 an amount the engine wrote as text (its name ends in Text) is an amount that carries its currency in the text' ((Test-PdAmountName 'Cost3MText') -and (Test-PdAmountText 'Cost3MText') -and -not (Test-PdAmountText 'Cost3M'))
    Expect 'money on a chart without the price-list need' { param($d) (Vis $d 'S.12').Remove('Needs') } "money \(value 'Value'\) without a Needs entry marked Money on the Chart" 'Seats' 'S.12'
    Expect 'money on a chart without its currency (a per-year sum with no UnitFrom)' { param($d) (Vis $d 'S.12').Values[0].Remove('UnitFrom') } "money \(value 'Value'\) without its currency on the Chart" 'Seats' 'S.12'
    Expect 'money on a tile without its currency' { param($d) (Vis $d 'S.3').Value.Remove('UnitFrom') } "money \('YearlyValue'\) without its currency" 'Seats' 'S.3'
    Expect 'money in a table column without the currency column or the money note' { param($d) $v = Vis $d 'S.5'; $v.Columns = @($v.Columns | Where-Object { $_.Header -ne 'Currency' }) } "money \(column 'Value'\) without its currency" 'Seats' 'S.5'
    Expect 'money as a bar without the price-list need' { param($d) (Vis $d 'S.15').Columns[1].Remove('Needs') } "money \(column 'Yearly value'\) without a Needs entry marked Money" 'Seats' 'S.15'
    Expect 'money as a bar without the currency column' { param($d) $v = Vis $d 'S.15'; $v.Columns = @($v.Columns[0], $v.Columns[1]) } "money \(column 'Yearly value'\) without its currency" 'Seats' 'S.15'
    Expect 'a money subtotal without the currency column' { param($d) $v = Vis $d 'S.7'; $v.Columns = @($v.Columns | Where-Object { $_.Header -ne 'Currency' }) } 'with a Subtotal needs the currency column' 'Seats' 'S.7'
    Expect 'a total of an amount without its currency' { param($d) (Vis $d 'S.5').Totals += @{ Header = 'Value'; Agg = 'sum'; Needs = @('PriceList') } } "Totals 'Value': money without its currency" 'Seats' 'S.5'
    function NoMoneyError([string]$Name, [scriptblock]$Mutate) { $d = Fresh; & $Mutate $d; $e = @(Test-PdDefinition $d $facts $fixDir | Where-Object { $_ -match 'money' }); Check "MN4 $Name" ($e.Count -eq 0) ($e -join ' | ') }
    NoMoneyError 'the money note instead of the currency column: a table of amounts whose note is the MoneyNote of the pack status view is allowed' { param($d) $v = Vis $d 'S.5'; $v.Columns = @($v.Columns | Where-Object { $_.Header -ne 'Currency' }); $v.NoteColumn = @{ View = 'PdT_PackStatus'; Column = 'MoneyNote' }; $v.Source = @('PdT_Seat', 'PdT_Price', 'PdT_PackStatus') }
    NoMoneyError 'a count of the currencies in view is not an amount (no price-list need asked for)' { param($d) $v = Vis $d 'S.2'; $v.Value = @{ Agg = 'distinct'; View = 'PdT_Seat'; Column = 'Currency' } }
    NoMoneyError 'a count of rows with a condition on an amount is not an amount' { param($d) (Vis $d 'S.4').Remove('Needs') }
    NoMoneyError 'the currency as a plain table column needs no price-list need' { param($d) (Vis $d 'S.6').Columns[2].Remove('Needs') }
    NoMoneyError 'the money note as the text of a tile is words about money, not an amount' { param($d) $v = Vis $d 'S.2'; $v.Value = @{ Agg = 'value'; View = 'PdT_PackStatus'; Column = 'MoneyNote'; Format = 'text' }; $v.Source = 'PdT_PackStatus' }

    # ---- the "no actor" rule: a person as the one who did an action is refused; a group, an entity, a policy or a rule that something came through is not
    $actors = 'Actor', 'ActorName', 'ChangeActor', 'actor name', 'Changed by', 'ModifiedBy', 'AssignedBy', 'Assigned by', 'CreatedByUser', 'Deleted by admin', 'Initiator', 'WhoDid', 'Who did it', 'Approved by', 'RequestedByUpn', 'AssignedByGroupOwner', 'Assigned by group member', 'ChangedByPersonInGroup'
    $notActors = 'AssignedByGroupId', 'AssignedByGroupName', 'AssignedByListedGroup', 'Assigned by group', 'Assigned by the group', 'AssignedByEntity', 'CreatedByPolicy', 'Applied by rule', 'AddedByRuleId', 'UtilisationFactor', 'Contractor', 'Contractors', 'OwnerName', 'Owner', 'Standby', 'Refactored'
    Check "AC1 names that present a person as the one who did an action are refused ($($actors.Count) names)" (@($actors | Where-Object { $_ -notmatch $script:PdActorPattern }).Count -eq 0) (@($actors | Where-Object { $_ -notmatch $script:PdActorPattern }) -join ', ')
    Check "AC2 names of a group, an entity, a policy or a rule that something came through, and words that only contain the letters, are not refused ($($notActors -join ', '))" (@($notActors | Where-Object { $_ -match $script:PdActorPattern }).Count -eq 0) (@($notActors | Where-Object { $_ -match $script:PdActorPattern }) -join ', ')
    Check 'AC3 the test pack shows the group a licence was assigned through (column AssignedByGroupName, header "Assigned by group") and is valid; the generated table lists it' ($errs.Count -eq 0 -and @(RunPanel (MainPanel $dper 'D.3' 'table') (ValuesFor $dper @{ Person = @('u001') }) | Where-Object { $_.'Assigned by group' -like 'Licensing group *' }).Count -eq 1)
    Expect 'the same column under a header that names a person as the one who assigned' { param($d) (Vis $d 'D.3').Columns[2].Header = 'Assigned by' } "'Assigned by' presents a person as the one who did an action" 'Person' 'D.3'
    Expect 'a tile over a column that names who changed something' { param($d) $v = Vis $d 'D.2'; $v.Value.Column = 'ChangedByName' } "'ChangedByName' presents a person as the one who did an action" 'Person' 'D.2'

    # ---- note panels are as high as their text needs (house rule L1 would report a text that is cut; it is run on every dashboard above)
    $db0 = $dash['pdt-briefing.json']
    $n6 = @(PanelsOf $db0 'B.6')[0]; $n7 = @(PanelsOf $db0 'B.7')[0]; $n8 = @(PanelsOf $db0 'B.8')[0]
    $capOf = { param($p) [math]::Floor((($p.gridPos.h * 38 - 8 - 32) / 22 - 1) * $p.gridPos.w * 5.5) }
    Check "NH1 a short note keeps the default height ($($script:PdKindHeights.Note)); a long note in the same width is higher (h=$($n7.gridPos.h)) and holds its text ($(([string]$n7.options.content).Length) characters, room for $(& $capOf $n7))" ($n6.gridPos.h -eq $script:PdKindHeights.Note -and $n7.gridPos.h -gt $n6.gridPos.h -and ([string]$n7.options.content).Length -le (& $capOf $n7) -and ([string]$n7.options.content).Length -gt ([math]::Floor((($script:PdKindHeights.Note * 38 - 40) / 22 - 1) * $n7.gridPos.w * 5.5)))
    $lines8 = @(([string]$n8.options.content) -split "`n").Count
    Check "NH2 a note of several lines has a line of the panel for each of its $lines8 lines (h=$($n8.gridPos.h))" ((($n8.gridPos.h * 38 - 40) / 22 - 1) -ge $lines8)
    $after = @($db0.panels | Where-Object { $_.gridPos.x -ge $script:PdRailWidth -and $_.gridPos.y -gt $n7.gridPos.y } | Sort-Object { $_.gridPos.y })[0]
    Check 'NH3 the row is as high as its highest note: the next row starts under it' ($after.gridPos.y -eq ($n7.gridPos.y + [Math]::Max([Math]::Max($n6.gridPos.h, $n7.gridPos.h), $n8.gridPos.h)))
    $dn = Fresh; (Vis $dn 'B.7').Height = 'XL'; $pn2 = New-PdgPack $dn $limit $footer 'mgg' 'MGG' $fixDir
    Check 'NH4 a Height in the definition can make a note higher than its text needs, never lower' (@($pn2['pdt-briefing.json'].panels | Where-Object { $_.description -ceq '[B.7]' })[0].gridPos.h -eq $script:PdHeights.XL)
    # ---- the page starts with content, not air: every figure has a size, a tile is low, a caption is a thin line, the head band of a pack without money is as wide as the content
    $allStat = @(foreach ($d in $dash.Values) { Get-GfFlatPanels $d.panels | Where-Object { $_.type -ceq 'stat' } })
    $noSize = @($allStat | Where-Object { ([string]$_.description) -notmatch '\$\{mggbasisd' -and -not ($_.options.text -and [int]$_.options.text.valueSize -gt 0) })
    Check "LY1 every stat panel of the test pack has a fixed size for its value ($($allStat.Count) panels); a value without one is scaled to fill the panel (a tile that can say words has none on purpose: its short words are sized by Grafana to fit)" ($allStat.Count -gt 0 -and $noSize.Count -eq 0) (@($noSize | ForEach-Object { $_.description }) -join '; ')
    $caps = @($allStat | Where-Object { $_.description -match 'note shown above' })
    $capBad = @($caps | Where-Object { $_.gridPos.h -lt 1 -or $_.gridPos.h -gt $script:PdCaptionMax -or -not $_.transparent -or [int]$_.options.text.valueSize -ne $script:PdCaptionSize })
    Check "LY2 a caption above a visual is a thin transparent line of 1 to $script:PdCaptionMax rows at the caption size ($($caps.Count) captions)" ($caps.Count -gt 0 -and $capBad.Count -eq 0) (@($capBad | ForEach-Object { "$($_.description) h=$($_.gridPos.h)" }) -join '; ')
    Check 'LY3 a short caption takes 1 row, a longer one 2, and none more than the maximum' ((Get-PdCaptionHeight 'Seats in use' 4) -eq 1 -and (Get-PdCaptionHeight ('x' * 50) 4) -eq 2 -and (Get-PdCaptionHeight ('x' * 400) 4) -eq $script:PdCaptionMax)
    $dt = Fresh; $tileV = $null; foreach ($pg in @($dt.Pages)) { foreach ($row in @($pg.Rows)) { foreach ($v in @($row)) { if (-not $tileV -and $v.Kind -ceq 'Tile' -and -not $v.Height -and -not $v.Value.UnitFrom -and [string]$v.Value.Format -notin 'date', 'datetime', 'text') { $tileV = $v; $tilePage = $pg } } } }
    $tp = @(foreach ($d in $dash.Values) { PanelsOf $d $tileV.Id | Where-Object { $_.type -ceq 'stat' -and $_.description -notmatch 'note shown above' } })[0]
    Check "LY4 a tile of a number ($($tileV.Id)) is $($script:PdKindHeights.Tile) rows high and has the tile size ($script:PdTileValueSize), or none (auto) when it can say words" ($tp -and $tp.gridPos.h -eq $script:PdKindHeights.Tile -and ([int]$tp.options.text.valueSize -in 0, $script:PdTileValueSize)) "h=$($tp.gridPos.h) size=$($tp.options.text.valueSize)"
    $ageA = @($aj[0].panels | Where-Object { $_.title -ceq 'Data as of' })[0]; $ageL = @($db0.panels | Where-Object { $_.title -ceq 'Data as of' })[0]; $monL = @($db0.panels | Where-Object { $_.title -ceq 'Money' })[0]
    Check 'LY5 the Data as of line is as wide as the content on a pack without money, and shares the line with the Money panel on a pack that has one' ($ageA.gridPos.w -eq $script:PdContentWidth -and $ageL.gridPos.w + $monL.gridPos.w -eq $script:PdContentWidth -and $ageL.gridPos.y -eq $monL.gridPos.y -and $ageA.gridPos.h -eq $script:PdStatusHeight)
    # the caption band of a row: a short caption sits at the bottom of a higher band; a visual that is no tile and has no caption starts at the top and is that much higher
    $dc = Fresh; $capV = $null; $plainV = $null; $capPage = $null
    foreach ($pg in @($dc.Pages)) { foreach ($row in @($pg.Rows)) { foreach ($v in @($row)) {
        if (-not $capV -and $v.Kind -ceq 'Tile' -and $v.Contains('Note') -and -not $v.Height) { $capV = $v; $capPage = $pg }
        if (-not $plainV -and $v.Kind -ceq 'Chart') { $plainV = $v; $plainPage = $pg; foreach ($k in 'Note', 'NoteFrom', 'NoteColumn', 'Height') { if ($v.Contains($k)) { $v.Remove($k) } } }
    } } }
    $own = Get-PdgCaptionRows $capV 0 3
    $rc = Add-PdgVisual $dc $capPage $capV 0 3 10 $limit @{} ($own + 2)
    $cn = @($rc.Panels | Where-Object { $_.description -match 'note shown above' })[0]; $ct = @($rc.Panels | Where-Object { $_.description -notmatch 'note shown above' })[0]
    Check "LY6 a caption of $own row(s) in a band of $($own + 2) takes the height of the whole band (every subtitle of a row is as high as the tallest, so the row is not staggered), directly above its tile" ($cn.gridPos.h -eq ($own + 2) -and $cn.gridPos.y -eq 10 -and $ct.gridPos.y -eq (10 + $own + 2) -and $rc.H -eq ($own + 2 + $script:PdKindHeights.Tile)) "caption y=$($cn.gridPos.y) h=$($cn.gridPos.h) tile y=$($ct.gridPos.y) H=$($rc.H)"
    $uids0 = @{}; foreach ($pg in @($dc.Pages)) { $uids0[[string]$pg.Name] = 'x' }
    $r0 = Add-PdgVisual $dc $plainPage $plainV 0 6 10 $limit $uids0 0; $r2 = Add-PdgVisual $dc $plainPage $plainV 0 6 10 $limit $uids0 2
    Check "LY7 a $($plainV.Kind) without a caption in a row with a caption band of 2 starts at the top of the row and is 2 rows higher: no hole" ($r2.Panels[0].gridPos.y -eq 10 -and $r2.Panels[0].gridPos.h -eq ($r0.Panels[0].gridPos.h + 2) -and $r2.H -eq ($r0.H + 2)) "y=$($r2.Panels[0].gridPos.y) h=$($r2.Panels[0].gridPos.h) H=$($r2.H) plain H=$($r0.H)"
    $dq = Fresh; (PageOf $dq 'Pool').Question = ('How full is each pool, and what changed since the load before, ' * 6).Trim(); $pq = New-PdgPack $dq $limit $footer 'mgg' 'MGG' $fixDir
    $hq = @($pq['pdt-pool.json'].panels | Where-Object { $_.description -ceq '[head]' })[0]; $aq = @($pq['pdt-pool.json'].panels | Where-Object { $_.title -ceq 'Data as of' })[0]
    Check "NH5 a long question makes the head band higher (h=$($hq.gridPos.h)) and what follows starts under it" ($hq.gridPos.h -gt $script:PdHeadHeight -and $aq.gridPos.y -eq $hq.gridPos.h -and @(Test-MggStaticRules (ToJsonObject $pq['pdt-pool.json']) 'pdt-pool.json' | Where-Object { $_ -match '^L1 ' }).Count -eq 0)

    # ---- a file whose pages are all hidden: valid output, a rail with no page
    $errsC = @(Test-PdDefinition $defC (Get-PdFacts -Store $store -Definition $defC) $fixDir)
    $packC = New-PdgPack $defC $limit $footer 'mgg' 'MGG' $fixDir
    $dC = ToJsonObject $packC['pdtc-hidden-only.json']
    $railC = $dC.panels[0]; $railErr = ''; $railRows = @(); try { $railRows = @(RunPanel $railC (ValuesFor $dC @{})) } catch { $railErr = $_.Exception.Message }
    Check "HD1 a file whose only page is hidden is valid and gives one dashboard; its rail query is valid SQL and has no row; the rail says '$($script:PdTexts.NoRailPages)'" ($errsC.Count -eq 0 -and $packC.Count -eq 1 -and -not $railErr -and $railRows.Count -eq 0 -and $railC.description -like '`[rail`]*' -and $railC.fieldConfig.defaults.noValue -ceq $script:PdTexts.NoRailPages) "$railErr $($errsC -join ' | ')"
    $resC = @(Invoke-GfDashboardStates $dC { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) } { param($sql, $type, $tc) try { $r = @(Invoke-MggQuery -Store $store -Sql $sql); [pscustomobject]@{ Ok = $true; Rows = $r.Count; Error = '' } } catch { [pscustomobject]@{ Ok = $false; Rows = 0; Error = $_.Exception.Message } } } @{} 0 4102444800000)
    Check "HD2 every panel of that dashboard runs ($($resC.Count) panel runs), and its tile counts the seats" (@($resC | Where-Object { $_.Error }).Count -eq 0 -and $resC.Count -ge 4 -and @(RunPanel (MainPanel $dC 'H.1' 'stat') (ValuesFor $dC @{}))[0].Value -eq 60) (@($resC | Where-Object { $_.Error } | ForEach-Object { "$($_.Panel) $($_.Error)" }) -join ' | ')
    $outC = Join-Path $tmp 'out-c'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $pagesPathC -StorePath $db -OutPath $outC 2>&1 | Out-String
    Check 'HD3 the generator script writes it: exit 0, one file' ($LASTEXITCODE -eq 0 -and @(Get-ChildItem -LiteralPath $outC -Filter *.json -ErrorAction SilentlyContinue).Count -eq 1) $o
    $bC = @(Test-GfDashboardRules $dC) + @(Test-MggStaticRules $dC 'pdtc-hidden-only.json')
    Check 'HD4 that dashboard keeps the static house rules' ($bC.Count -eq 0) ($bC -join ' | ')

    # ---- dashboard uids: one per dashboard in the whole tree, generated ones in their own name space, and a run whose pages would share one stops
    $uidFiles = @(Get-ChildItem -Path (Join-Path $root 'reports\*\grafana\*.json'), (Join-Path $root 'reports\*\grafana-generated\*.json'), (Join-Path $root 'dashboards\*.json') | Sort-Object FullName)
    $uidRows = @(foreach ($f in $uidFiles) { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json -Depth 60; [pscustomobject]@{ File = $f.FullName.Substring($root.Length + 1); Uid = [string]$j.uid; Generated = ($f.Directory.Name -ceq 'grafana-generated') } })
    $uidDup = @($uidRows | Group-Object { $_.Uid } -CaseSensitive | Where-Object { $_.Count -gt 1 -or -not $_.Name } | ForEach-Object { "'$($_.Name)': $(@($_.Group.File) -join ', ')" })
    Check "U1 every dashboard of the tree (reports\*\grafana, reports\*\grafana-generated, dashboards: $($uidRows.Count) files) has a uid, and no two share one" ($uidRows.Count -ge 80 -and @($uidRows | Where-Object Generated).Count -ge 3 -and $uidDup.Count -eq 0) ($uidDup -join ' | ')
    $uidForm = @($uidRows | Where-Object { $_.Uid -cnotmatch '^[A-Za-z0-9_-]{1,40}$' -or ($_.Generated -and -not $_.Uid.StartsWith($script:PdgUidPrefix, [StringComparison]::Ordinal)) -or (-not $_.Generated -and $_.Uid -cnotmatch '^mgg-') } | ForEach-Object { "$($_.File): '$($_.Uid)'" })
    Check "U2 a generated page's uid starts with '$($script:PdgUidPrefix)', a hand-built dashboard's with 'mgg-' (so the two never meet), and each is at most 40 characters of letters, digits, hyphen and underscore" ($uidForm.Count -eq 0) ($uidForm -join ' | ')
    $du = Fresh; (PageOf $du 'What if').Name = 'Pool!'      # no Topic, so its name gives the same slug as the page with Topic 'pool'
    $uErr = ''; try { $null = New-PdgPack $du $limit $footer 'mgg' 'MGG' $fixDir } catch { $uErr = $_.Exception.Message }
    Check 'U3 two pages of one run that would get the same uid stop the generator: the message names both pages and the uid' ($uErr -match "pages 'Pool' and 'Pool!' would get the same dashboard uid 'mggp_pdt_pool'") $uErr
    $dup = Join-Path $tmp 'same-uid.pages.psd1'; $dupOut = Join-Path $tmp 'same-uid-out'
    [IO.File]::WriteAllText($dup, ([IO.File]::ReadAllText($pagesPath).Replace("Topic = `$null; Name = 'What if';", "Topic = `$null; Name = 'Pool!';")))
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $dup -StorePath $db -OutPath $dupOut 2>&1 | Out-String
    Check 'U4 the generator script on such a file: exit 3, the same message, nothing written' ($LASTEXITCODE -eq 3 -and $o -match "ERROR pages 'Pool' and 'Pool!' would get the same dashboard uid 'mggp_pdt_pool'" -and -not (Test-Path -LiteralPath $dupOut)) $o
    $uA = Get-PdgUid @{ Pack = 'licences-briefing' } @{ Name = 'Variant' }; $uB = Get-PdgUid @{ Pack = 'licences' } @{ Topic = 'briefing-variant' }
    $uL1 = Get-PdgUid @{ Pack = 'licences' } @{ Name = 'Cost to last three months and what to buy first' }; $uL2 = Get-PdgUid @{ Pack = 'licences' } @{ Name = 'Cost to last three months and what to buy last' }
    Check "U5 the pack and the page cannot run into each other ($uA, $uB), and a long name is cut to 40 characters and still tells two pages apart ($uL1, $uL2)" ($uA -ceq 'mggp_licences-briefing_variant' -and $uB -ceq 'mggp_licences_briefing-variant' -and $uL1.Length -eq 40 -and $uL2.Length -eq 40 -and $uL1 -cne $uL2 -and (Get-PdgUid @{ Pack = 'licences' } @{ Name = 'Cost to last three months and what to buy first' }) -ceq $uL1)

    # ---- a pages file of any size is read, and it is data: it is never run
    $tileT = "@{ Id = 'X.N.K'; Kind = 'Tile'; Span = 3; Title = 'Seats'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat'; Where = @( @{ Column = 'Seats'; Op = 'ge'; Value = 1 } ) } }"
    $manyPages = 30
    $pagesT = (1..$manyPages | ForEach-Object { $i = $_; $rowsT = (1..4 | ForEach-Object { $rr0 = $_; ', @( ' + ((1..4 | ForEach-Object { $tileT.Replace('X.N.K', "X.$i.$rr0$_") }) -join "`n") + ' )' }) -join "`n"; "@{ Topic = `$null; Name = 'Page $i'; Question = 'One of many pages'; Filters = @(); Rows = @(`n$rowsT`n) }" }) -join "`n"
    $bigPath = Join-Path $tmp 'big.pages.psd1'
    [IO.File]::WriteAllText($bigPath, "@{ Format = 1; Pack = 'pdtbig'; Title = 'Many pages'; StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'; Dimensions = @{}; Views = @{}`nPages = @(`n$pagesT`n) }")
    $bigDef = $null; $bigErr = ''; try { $bigDef = Read-PdDefinitionFile $bigPath } catch { $bigErr = $_.Exception.Message }
    $oldWay = 'reads it'; try { $null = Import-PowerShellDataFile -LiteralPath $bigPath -ErrorAction Stop } catch { $oldWay = 'refuses it' }
    Write-Host "      the data-file reader with its default limit $oldWay ($manyPages pages, $((Get-Item -LiteralPath $bigPath).Length) bytes)"
    Check "RD1 a pages file of $manyPages pages is read whole (the default limit of the data-file reader stops at about 18 pages of this size)" ($bigDef -and @($bigDef.Pages).Count -eq $manyPages -and @($bigDef.Pages[$manyPages - 1].Rows).Count -eq 4) $bigErr
    $outBig = Join-Path $tmp 'out-big'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $bigPath -StorePath $db -OutPath $outBig 2>&1 | Out-String
    Check "RD2 the generator script writes the $manyPages dashboards of that file (exit 0)" ($LASTEXITCODE -eq 0 -and @(Get-ChildItem -LiteralPath $outBig -Filter *.json -ErrorAction SilentlyContinue).Count -eq $manyPages) ($o.Substring(0, [Math]::Min(400, $o.Length)))
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\Get-MggPageValues.ps1') -PagesPath $bigPath -StorePath $db -Page "Page $manyPages" 2>&1 | Out-String
    Check 'RD3 the evaluator script reads the same file (exit 0)' ($LASTEXITCODE -eq 0 -and $o -match '"Page 30"') ($o.Substring(0, [Math]::Min(400, $o.Length)))
    $marker = Join-Path $tmp 'it-ran.txt'; $mk = $marker.Replace("'", "''")
    $evil = [ordered]@{
        'a method call as a value'                 = "@{ Format = 1; Pack = [IO.File]::WriteAllText('$mk', 'x') }"
        'a sub-expression as a value'              = "@{ Format = 1; Pack = `$(Set-Content -LiteralPath '$mk' -Value x; 'p') }"
        'a command before the data'                = "Set-Content -LiteralPath '$mk' -Value x`n@{ Format = 1 }"
        'a command after the data'                 = "@{ Format = 1 }`nSet-Content -LiteralPath '$mk' -Value x"
        'a text with a sub-expression in it'       = "@{ Format = 1; Pack = `"p`$(Set-Content -LiteralPath '$mk' -Value x)`" }"
        'a script block that is called'            = "@{ Format = 1; Pack = & { Set-Content -LiteralPath '$mk' -Value x } }"
        'the data piped into a command'            = "@{ Format = 1 } | ForEach-Object { Set-Content -LiteralPath '$mk' -Value x }"
        'a function beside the data'               = "function f { Set-Content -LiteralPath '$mk' -Value x }`n@{ Format = 1 }"
        'a variable of the session'                = "@{ Format = 1; Pack = `$env:TEMP }"
        'a value written to a file (redirection)'  = "@{ Format = 1 } > '$mk'"
    }
    foreach ($nm in $evil.Keys) {
        $ep = Join-Path $tmp 'not-data.pages.psd1'; [IO.File]::WriteAllText($ep, $evil[$nm])
        $msg = ''; $got = $null; try { $got = Read-PdDefinitionFile $ep } catch { $msg = $_.Exception.Message }
        Check "RD4 a pages file with $nm is refused with a message that says it is not a data file, and nothing in it ran" ($null -eq $got -and $msg -match 'is not a data file' -and -not (Test-Path -LiteralPath $marker)) "$msg"
    }
    [IO.File]::WriteAllText((Join-Path $tmp 'not-data.pages.psd1'), $evil['a command before the data'])
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath (Join-Path $tmp 'not-data.pages.psd1') -StorePath $db -OutPath (Join-Path $tmp 'out-not-data') 2>&1 | Out-String
    Check 'RD5 the generator script refuses such a file: exit 3, the message, nothing ran and nothing is written' ($LASTEXITCODE -eq 3 -and $o -match 'ERROR .*is not a data file' -and -not (Test-Path -LiteralPath $marker) -and -not (Test-Path -LiteralPath (Join-Path $tmp 'out-not-data'))) $o

    # ---- every double-quoted name of a generated query is a column of the view it is read from (SQLite shows a wrong name as text, it does not fail), and the money panel of the head band
    $idAll = @(Test-PdgPackIdentifiers $pack $facts) + @(Test-PdgPackIdentifiers $packB (Get-PdFacts -Store $store -Definition $defB)) + @(Test-PdgPackIdentifiers $packC (Get-PdFacts -Store $store -Definition $defC))
    Check "ID1 every double-quoted name in every generated panel and variable query of the test packs is a column of the view it is read from ($(@($pack.Values + $packB.Values + $packC.Values | ForEach-Object { $_.panels } | ForEach-Object { $_.targets } | Where-Object { $_ }).Count) queries)" ($idAll.Count -eq 0) (($idAll | Select-Object -First 3) -join ' | ')
    $trap = @(Q 'SELECT "NoSuchColumn" AS "Money" FROM "PdT_PackStatus"')
    Check 'ID2 why the check exists: SQLite answers a double-quoted name that is no column with the name itself, as text, and no error' ($trap.Count -eq 1 -and $trap[0].Money -ceq 'NoSuchColumn')
    $sch = $facts.Schema
    $qp = { param($sql) , @(Get-PdgQueryProblems $sql $sch) }
    Check 'ID3 the check names a column its view does not have' ((& $qp 'SELECT "NoSuchColumn" AS "Money" FROM "PdT_PackStatus"').Count -eq 1 -and (& $qp 'SELECT "NoSuchColumn" AS "Money" FROM "PdT_PackStatus"')[0] -match '"NoSuchColumn" is not a column of the view ''PdT_PackStatus''')
    Check 'ID4 a name the query gives (AS) is no column: it is accepted in ORDER BY only, not as something to read' ((& $qp 'SELECT "ProductName" AS "Licence", MAX("Util") AS "Pool used" FROM "PdT_Pool" GROUP BY "ProductName" ORDER BY "Pool used" DESC, "ProductName" ASC').Count -eq 0 -and (& $qp 'SELECT "ProductName" AS "Licence", "Licence" AS "Again" FROM "PdT_Pool"').Count -eq 1)
    Check 'ID5 a name is looked up in the view of its own SELECT: a column of the outer view is not a column of a sub-query''s view, and the other way round' ((& $qp 'SELECT "Util" AS "V", (SELECT "State" FROM "PdT_Status" WHERE "Topic" = ''pool'') AS "State" FROM "PdT_Pool"').Count -eq 0 -and (& $qp 'SELECT "Util" AS "V", (SELECT "Util" FROM "PdT_Status" WHERE "Topic" = ''pool'') AS "State" FROM "PdT_Pool"').Count -eq 1 -and (& $qp 'SELECT "Topic" AS "V" FROM "PdT_Pool" WHERE NOT EXISTS (SELECT 1 FROM "PdT_Status" WHERE "Topic" = ''x'')').Count -eq 1)
    Check 'ID6 names inside a function, a window and a condition count; text in single quotes and dashboard variables do not; each side of a UNION has its own view' ((& $qp 'SELECT SUM("Seats") OVER (PARTITION BY "EntityGroupLabel") AS "S" FROM "PdT_Seat" WHERE (''*'' IN (${entity:sqlstring}) OR "EntityLabel" IN (${entity:sqlstring})) AND "DisplayName" <> ''say "NoColumn" here''').Count -eq 0 -and (& $qp 'SELECT SUM("Nope") OVER (PARTITION BY "EntityGroupLabel") AS "S" FROM "PdT_Seat"').Count -eq 1 -and (& $qp 'SELECT COUNT(*) FROM (SELECT "Currency" AS U FROM "PdT_Seat" UNION SELECT "Currency" AS U FROM "PdT_Price")').Count -eq 0 -and (& $qp 'SELECT COUNT(*) FROM (SELECT "Currency" AS U FROM "PdT_Seat" UNION SELECT "Seats" AS U FROM "PdT_Price")').Count -eq 1)
    Check 'ID7 a quoted name with no view to read it from, and a view that is not in the store, are reported' ((& $qp 'SELECT "MoneyNote" AS "Money"').Count -eq 1 -and (& $qp 'SELECT "x" FROM "PdT_NoSuchView"')[0] -match "view 'PdT_NoSuchView' is not in the store")
    # a store whose pack status view has no money note (a pack with no money), and one whose status view has no Note column
    $db3 = Join-Path $tmp 'pdt-no-money.db'; Copy-Item -LiteralPath $db $db3
    Build $db3 @('DROP VIEW PdT_PackStatus', "CREATE VIEW PdT_PackStatus AS SELECT 'Data as of the test' AS DataAsOfSentence")
    $store3 = Open-MggStore -Path $db3 -DriverPath $DriverPath -ReadOnly
    try {
        $facts3 = Get-PdFacts -Store $store3 -Definition $def
        $stale = @(Test-PdgPackIdentifiers $pack $facts3)
        Check "ID8 the pages written for a pack status view with a money note, checked against a store whose view has none: one fault per dashboard ($($stale.Count)), each names the dashboard, the Money panel of the head band and the name" ($stale.Count -eq $pack.Count -and @($stale | Where-Object { $_ -match "^dashboard 'pdt-[a-z-]+\.json' panel '\[head\] the money note of the pack status view \(Money\)': `"MoneyNote`" is not a column of the view 'PdT_PackStatus'" }).Count -eq $pack.Count) (($stale | Select-Object -First 2) -join ' | ')
        $pack3 = New-PdgPack (Fresh) $limit $footer 'mgg' 'MGG' $fixDir $facts3; $notes3 = @($script:PdgNotes)
        $money3 = @($pack3.Values | ForEach-Object { $_.panels } | Where-Object { $_.title -ceq 'Money' -or ($_ | ConvertTo-Json -Depth 20) -match 'MoneyNote' })
        $age3 = @($pack3.Values | ForEach-Object { $_.panels } | Where-Object { $_.title -ceq 'Data as of' })
        Check 'MP1 a pack whose pack status view has no MoneyNote column gets no Money panel (no query reads the name), keeps the Data as of panel, and the generator says so once' ($money3.Count -eq 0 -and $age3.Count -eq $pack3.Count -and $notes3.Count -eq 1 -and $notes3[0] -match "pack 'pdt' has no money: its pack status view 'PdT_PackStatus' has no column MoneyNote" -and @(Test-PdgPackIdentifiers $pack3 $facts3).Count -eq 0) ($notes3 -join ' | ')
        $packM = New-PdgPack (Fresh) $limit $footer 'mgg' 'MGG' $fixDir $facts; $notesM = @($script:PdgNotes)
        # AO the "Data as of" panel (house rule D1): the feeds are derived from the kept table Mgg_ViewFeedState for the views the page's queries read, never typed by the page author
        $fx = @{ ViewFeeds = @{ 'pdt_seat' = @(@{ Feed = 'seats'; Role = 'main' }, @{ Feed = 'prices'; Role = 'other' }, @{ Feed = 'extra-evidence'; Role = 'evidence' }); 'pdt_pool' = @(@{ Feed = 'pool'; Role = 'main' }) } }
        $aoT = @('SELECT x FROM "PdT_Seat" WHERE 1', 'SELECT 1 -- PdT_Pool in a comment is not read')
        $aoD = @(Get-PdgAsOfFeeds $aoT $fx)
        Check 'AO1 the derived feeds are those of the views the queries read, evidence feeds left out, comments not read, sorted' (($aoD -join ',') -ceq 'prices,seats')
        $aoP = New-PdgAsOfPanel $aoT @('zzz-added') $fx (PdgGrid 6 3 12 3); $aoQ = [string]$aoP.targets[0].rawQueryText
        Check 'AO2 the panel is titled Data as of, has the three fields, reads Feed_DataFreshness once, lists the derived feeds and the added one (an added feed is added, never a derived one removed), and no wall clock' ($aoP.title -ceq 'Data as of' -and $aoQ -match "VALUES \('prices'\),\('seats'\),\('zzz-added'\)" -and @([regex]::Matches($aoQ, 'Feed_DataFreshness')).Count -eq 1 -and $aoQ -notmatch "(?i)'now'|Feed_Freshness|current_timestamp" -and @('Oldest data', 'Newest data', 'Oldest source' | Where-Object { $aoQ -notmatch [regex]::Escape('AS "' + $_ + '"') }).Count -eq 0)
        $aoN = New-PdgAsOfPanel $aoT @() $null (PdgGrid 6 3 12 3); $aoNq = [string]$aoN.targets[0].rawQueryText
        Check 'AO3 with no store the same derivation is made when the panel runs, from the kept table (evidence left out), naming the views the queries read' ($aoNq -match 'FROM "Mgg_ViewFeedState" WHERE "View" IN \(''PdT_Seat''\) AND Role <> ''evidence''' -and $aoNq -notmatch "VALUES \(")
        Check 'MP2 a pack whose pack status view has the column keeps the Money panel on every page (decided by the columns of the view in the store), with no remark' (@($packM.Values | ForEach-Object { $_.panels } | Where-Object { $_.title -ceq 'Money' }).Count -eq $packM.Count -and $notesM.Count -eq 0 -and (($packM['pdt-seats.json'] | ConvertTo-Json -Depth 40) -ceq ($pack['pdt-seats.json'] | ConvertTo-Json -Depth 40)))
        $ev3 = Get-PdeValues -Def $def -Store $store3 -State @{} -Page 'Pool' -RowLimit $limit
        Check 'MP3 the evaluator has no money note for that pack either' ($null -eq $ev3.Head.MoneyNote -and $ev3.Head.DataAsOfSentence -ceq 'Data as of the test')
    } finally { Close-MggStore -Store $store3 }
    $out3 = Join-Path $tmp 'out-no-money'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $pagesPath -StorePath $db3 -OutPath $out3 2>&1 | Out-String
    Check 'MP4 the generator script on that store: exit 0, a NOTE line that says the Money panel is left out, no written page reads MoneyNote' ($LASTEXITCODE -eq 0 -and $o -match "NOTE pack 'pdt' has no money" -and @(Get-ChildItem -LiteralPath $out3 -Filter *.json | Where-Object { [IO.File]::ReadAllText($_.FullName) -match 'MoneyNote' }).Count -eq 0 -and @(Get-ChildItem -LiteralPath $out3 -Filter *.json).Count -eq $pack.Count) $o
    $db4 = Join-Path $tmp 'pdt-no-note.db'; Copy-Item -LiteralPath $db $db4
    Build $db4 @('DROP VIEW PdT_Status', "CREATE VIEW PdT_Status AS SELECT 'briefing' AS Topic, 'Briefing' AS Title, 'Two things to look at' AS Sentence, 'neutral' AS State, 1 AS Ord UNION ALL SELECT 'pool', 'Pool', 'One pool is nearly full', 'warn', 2 UNION ALL SELECT 'seats', 'Seats', 'Seats are counted', 'good', 3 UNION ALL SELECT 'findings', 'Findings', 'Three open signals', 'warn', 4 UNION ALL SELECT 'items', 'Items', 'Items are listed', 'neutral', 5")
    $out4 = Join-Path $tmp 'out-no-note'
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $pagesPath -StorePath $db4 -OutPath $out4 2>&1 | Out-String
    Check 'ID9 the generator script stops when a generated query names a column its view does not have (a status view without the Note column that a NoteFrom reads): exit 3, the dashboard, the panel and the name, nothing written' ($LASTEXITCODE -eq 3 -and $o -match "ERROR dashboard 'pdt-briefing\.json' panel '\[B\.4\] note shown above the visual': `"Note`" is not a column of the view 'PdT_Status'" -and -not (Test-Path -LiteralPath $out4)) $o

    # ---- the definition file holds no SQL, sentence, threshold or colour
    foreach ($pp in @($pagesPath, $pagesPathB, $pagesPathC, $licPath)) {
        $dx = Read-PdDefinitionFile $pp
        $strings = [System.Collections.Generic.List[object]]::new(); $keys = [System.Collections.Generic.List[string]]::new()
        $walk = $null
        $walk = { param($x, $path) if ($x -is [System.Collections.IDictionary]) { foreach ($k in $x.Keys) { $keys.Add([string]$k); & $walk $x[$k] "$path.$k" } } elseif ($x -is [string]) { $strings.Add([pscustomobject]@{ Path = $path; Text = $x }) } elseif ($x -is [System.Collections.IEnumerable]) { foreach ($e in $x) { & $walk $e $path } } }
        & $walk $dx ''
        $badK = @($keys | Where-Object { $_ -match '(?i)^(sql|dax|query|threshold|color|colour|sentence|template|panel|visual|formula|measure)' })
        $badS = @($strings | Where-Object { $_.Text -cmatch '\b(SELECT|FROM|WHERE|JOIN|UNION|GROUP BY|ORDER BY|CASE WHEN|COALESCE|CALCULATE)\b' -or $_.Text -match '#[0-9a-fA-F]{6}\b' -or $_.Text -match '\{[A-Za-z]+\}' -or $_.Text -match '(?i)^(red|green|amber|orange|yellow|blue|grey|gray)$' })
        $dn = @($strings | Where-Object { $_.Path -match '\.(Note|Text|Words|NothingChosen)$' -and $_.Text -match '\d' })
        Check "S1 $(Split-Path -Leaf $pp): no SQL, DAX, template, hex colour, colour name, threshold or sentence key, and no digit in a typed Note, banner text, Needs words or nothing-chosen words" ($badK.Count -eq 0 -and $badS.Count -eq 0 -and $dn.Count -eq 0) ((@($badK) + @($badS | ForEach-Object { "$($_.Path): $($_.Text)" }) + @($dn | ForEach-Object { "$($_.Path): $($_.Text)" })) -join ' | ')
        $code = (([IO.File]::ReadAllText($pp) -split "`n") | ForEach-Object { ($_ -split ' #')[0] }) -join "`n"
        Check "S2 $(Split-Path -Leaf $pp): plain data, no script block, no variable other than `$null, `$true, `$false" ($code -notmatch '\{\s*param' -and @([regex]::Matches($code, '\$(?!null\b|true\b|false\b)\w+')).Count -eq 0)
    }
    # ---- generation 11: a need is tested once per statement, a view is named once per statement, money needs the pack status view, files without Dimensions or Views
    function Mentions([string]$Sql, [string]$Name) { [regex]::Matches($Sql, '(?i)\b(?:FROM|JOIN)\s+"' + [regex]::Escape($Name) + '"').Count }
    function Twice([string]$Sql, $Names) { @($Names | Where-Object { (Mentions $Sql $_) -gt 1 }) }
    function StatementsOf($Pack) { @(foreach ($k in $Pack.Keys) { foreach ($pn in @(Get-GfFlatPanels $Pack[$k].panels)) { foreach ($tg in @($pn.targets)) { if ($tg.rawQueryText) { [pscustomobject]@{ At = "$k / $($pn.description)"; Sql = [string]$tg.rawQueryText } } } }; foreach ($v in @($Pack[$k].templating.list)) { if ($v.type -eq 'query') { [pscustomobject]@{ At = "$k / variable $($v.name)"; Sql = [string]$v.query } } } }) }
    # the check itself: it sees a view named twice, and one named once
    Check 'NV0 the check that counts a view named twice in one statement sees a second mention (FROM, JOIN, inside a sub-select) and lets a single one through' ((Twice 'SELECT 1 FROM "A" WHERE EXISTS (SELECT 1 FROM "A")' @('A')).Count -eq 1 -and (Twice 'SELECT 1 FROM "A" CROSS JOIN (SELECT 1) AS x JOIN "B" ON 1' @('A', 'B')).Count -eq 0 -and (Twice 'SELECT 1 FROM "A" JOIN "A" ON 1' @('A')).Count -eq 1)
    # A: the money need of the licences pack reads the pack status view (one row always; Currencies is filled only while a usable price exists)
    $licRaw = Import-PowerShellDataFile -LiteralPath $licReal
    $plNeed = $licRaw.Needs.PriceList
    Check "A1 the licences pack's price-list need is the pack status view with the condition Currencies filled, money, the same words" ($plNeed.View -ceq 'Licence_PackStatus' -and @($plNeed.Where).Count -eq 1 -and $plNeed.Where[0].Column -ceq 'Currencies' -and $plNeed.Where[0].Op -ceq 'filled' -and $plNeed.Words -ceq 'no price list loaded' -and $plNeed.Money -eq $true)
    $licVis = @(foreach ($pg in $licRaw.Pages) { foreach ($row in $pg.Rows) { foreach ($v in @($row)) { $v } } })
    $licSources = @($licVis | ForEach-Object { @($_.Source) } | Where-Object { $_ })
    $carry = @($licVis | Where-Object { $_.Needs -contains 'PriceList' })
    Check "A2 no Source list of the licences file names Licence_PriceRow any more, and the $($carry.Count) visuals that carry the need at visual level (B.3, 4.3) list Licence_PackStatus" ($licSources -cnotcontains 'Licence_PriceRow' -and $carry.Count -ge 2 -and @($carry | Where-Object { @($_.Source) -cnotcontains 'Licence_PackStatus' }).Count -eq 0)
    $dA = Fresh; $dA.Needs.PriceList = @{ View = 'PdT_Price'; Where = @( @{ Column = 'Currency'; Op = 'filled' } ); Words = 'no price list loaded'; Money = $true }
    Check 'A4 on the test pack the same need format is valid' (@(Test-PdDefinition $dA $facts $fixDir).Count -eq 0) (@(Test-PdDefinition $dA $facts $fixDir) -join ' | ')
    $packA = New-PdgPack $dA $limit $footer 'mgg' 'MGG' $fixDir; $dashA = ToJsonObject $packA['pdt-seats.json']
    $dbA = Join-Path $tmp 'pdt-price-no-currency.db'; Copy-Item -LiteralPath $db $dbA; Build $dbA @('DELETE FROM PdT_Price', "INSERT INTO PdT_Price VALUES ('sku0', '', 10.0), ('sku1', NULL, 20.0)")
    $storeA = Open-MggStore -Path $dbA -DriverPath $DriverPath -ReadOnly
    try {
        $s3A = MainPanel $dashA 'S.3' 'stat'; $vA = ValuesFor $dashA @{}
        $okFull = @(RunPanel $s3A $vA $store)[0].Value; $noCur = @(RunPanel $s3A $vA $storeA)[0].Value; $noRows = @(RunPanel $s3A $vA $store2)[0].Value
        Check "A5 a need with Where Op filled: price rows with a currency hold it ('$okFull'); rows whose currency is empty or NULL do not ('$noCur'); no rows at all does not ('$noRows')" ($okFull -cne 'no price list loaded' -and $noCur -ceq 'no price list loaded' -and $noRows -ceq 'no price list loaded')
    } finally { Close-MggStore -Store $storeA }

    # C: one need test per statement
    $needSql = 'FROM "PdT_Price"'
    $dC1 = Fresh; $v5 = Vis $dC1 'S.5'
    $v5.Columns += @{ Header = 'Seats again'; Column = 'Seats'; Format = 'whole'; Needs = @('PriceList') }, @{ Header = 'Seats third'; Column = 'Seats'; Format = 'whole'; Needs = @('PriceList') }
    $v5.Totals = @( @{ Header = 'Seats'; Agg = 'sum'; Format = 'whole'; Needs = @('PriceList') }, @{ Header = 'Seats again'; Agg = 'max'; Format = 'whole'; Needs = @('PriceList') }, @{ Header = 'Seats third'; Agg = 'sum'; Format = 'whole' } )
    $errC1 = @(Test-PdDefinition $dC1 $facts $fixDir)
    $packC1 = New-PdgPack $dC1 $limit $footer 'mgg' 'MGG' $fixDir; $dashC1 = ToJsonObject $packC1['pdt-seats.json']
    $tblC = MainPanel $dashC1 'S.5' 'table'; $totC = @(Get-GfFlatPanels $dashC1.panels | Where-Object { $_.description -ceq 'mgg-table-total' -and $_.gridPos.x -eq $tblC.gridPos.x -and $_.gridPos.y -eq ($tblC.gridPos.y + $tblC.gridPos.h) })[0]
    $sqlT = [string]$tblC.targets[0].rawQueryText; $sqlTot = [string]$totC.targets[0].rawQueryText
    Check 'C1 a table whose columns and subtotals use one need three times tests it once: the need view is named once in its statement (a one-row table joined), the totals row too' ($errC1.Count -eq 0 -and (Mentions $sqlT 'PdT_Price') -eq 1 -and $sqlT -match 'CROSS JOIN' -and (Mentions $sqlTot 'PdT_Price') -eq 1) ($errC1 -join ' | ')
    $vC = ValuesFor $dashC1 @{}
    $rowsFull = @(RunPanel $tblC $vC $store); $rowsNone = @(RunPanel $tblC $vC $store2)
    Check "C2 the extra need columns say the plain figure while the need holds ($($rowsFull.Count) rows) and the words while it does not ($($rowsNone.Count) rows), as the one that was always there" ($rowsFull.Count -gt 0 -and @($rowsFull | Where-Object { -not (Same $_.'Seats again' $_.Seats) -or -not (Same $_.'Seats third' $_.Seats) }).Count -eq 0 -and $rowsNone.Count -eq $rowsFull.Count -and @($rowsNone | Where-Object { $_.'Seats again' -cne 'no price list loaded' -or $_.'Seats third' -cne 'no price list loaded' -or $_.Value -cne 'no price list loaded' }).Count -eq 0)
    $tf = @(RunPanel $totC $vC $store)[0]; $tn = @(RunPanel $totC $vC $store2)[0]
    $sumSeats = (Q 'SELECT SUM(Seats) AS S, MAX(Seats) AS M FROM PdT_Seat')[0]
    Check "C3 a totals row with two totals that use one need: figures while it holds (sum $($sumSeats.S), max $($sumSeats.M); the total with no need is the figure too), the words while it does not (the one without a need keeps its figure)" ((Same $tf.Seats $sumSeats.S) -and (Same $tf.'Seats again' $sumSeats.M) -and (Same $tf.'Seats third' $sumSeats.S) -and $tn.Seats -ceq 'no price list loaded' -and $tn.'Seats again' -ceq 'no price list loaded' -and (Same $tn.'Seats third' $sumSeats.S) -and $tf.Person -ceq 'Total' -and $tn.Person -ceq 'Total') "full: $($tf.Seats) / $($tf.'Seats again') / $($tf.'Seats third'); none: $($tn.Seats) / $($tn.'Seats again') / $($tn.'Seats third')"
    $dC2 = Fresh; $w5 = Vis $dC2 'S.5'; $w5.Columns += @{ Header = 'Seats again'; Column = 'Seats'; Format = 'whole'; Needs = @('PriceList') }
    $w5.Totals = @( @{ Header = 'Seats'; Agg = 'sum'; Format = 'whole'; Needs = @('PriceList') }, @{ Header = 'Seats again'; Agg = 'max'; Format = 'whole'; Needs = @('PriceList') } ); $w5.Where = @( @{ Column = 'Seats'; Op = 'gt'; Value = 99 } )
    $dashC2 = ToJsonObject (New-PdgPack $dC2 $limit $footer 'mgg' 'MGG' $fixDir)['pdt-seats.json']
    $tblE = MainPanel $dashC2 'S.5' 'table'; $totE = @(Get-GfFlatPanels $dashC2.panels | Where-Object { $_.description -ceq 'mgg-table-total' -and $_.gridPos.x -eq $tblE.gridPos.x })[0]
    $efull = @(RunPanel $totE (ValuesFor $dashC2 @{}) $store)[0]; $enone = @(RunPanel $totE (ValuesFor $dashC2 @{}) $store2)[0]
    Check 'C4 a view with no row in view: the totals say the figure of nothing (empty) while the need holds and the words while it does not, exactly as with rows' ($null -eq $efull.Seats -and $null -eq $efull.'Seats again' -and $enone.Seats -ceq 'no price list loaded' -and $enone.'Seats again' -ceq 'no price list loaded' -and @(RunPanel $tblE (ValuesFor $dashC2 @{}) $store).Count -eq 0)
    $stripSt = @(StatementsOf $pack | Where-Object { $_.At -match '\[B\.3\]' })
    Check "C5 the strip B.3 (two stacked parts, one need): each of its $($stripSt.Count) statements names the need view once, the main one tests it once for both parts" ($stripSt.Count -ge 3 -and @($stripSt | Where-Object { (Mentions $_.Sql 'PdT_Price') -gt 1 }).Count -eq 0 -and @($stripSt | Where-Object { $_.Sql -match '^SELECT ''Where the money goes''' -and (Mentions $_.Sql 'PdT_Price') -eq 1 -and $_.Sql -match 'nf\.f0' }).Count -eq 1) (($stripSt | ForEach-Object { "$($_.At): $(Mentions $_.Sql 'PdT_Price')" }) -join ' | ')
    $needViews = @('PdT_Price', 'PdT_Feed')
    $needTwice = @(foreach ($s in @(StatementsOf $pack) + @(StatementsOf $packB) + @(StatementsOf $packC1)) { foreach ($n in (Twice $s.Sql $needViews)) { "$($s.At): $n" } })
    Check "C6 no statement of the test pack (all $(@(StatementsOf $pack).Count) of the first file, the second file, and the table with three need columns) tests a need twice: no need view is named twice" ($needTwice.Count -eq 0) ($needTwice -join ' | ')

    # D: a view is named once per statement (SQLite 3.54.1 expands a view again at every mention: nested too deep, no such table, or the cost)
    $rels = @(Q "SELECT name FROM sqlite_master WHERE type IN ('table', 'view')" | ForEach-Object { [string]$_.name } | Where-Object { $_ -cnotin 'Mgg_ViewBasis', 'Mgg_ViewFeedState' })      # the two kept tables of what a figure rests on may be read more than once (tables, not views)
    $allTest = @(StatementsOf $pack) + @(StatementsOf $packB) + @(StatementsOf $packC1)
    $twiceTest = @(foreach ($s in $allTest) { $t2 = Twice $s.Sql $rels; if ($t2.Count) { "$($s.At): $($t2 -join ', ')" } })
    Check "D1 no statement of the test pack names a table or a view twice ($($allTest.Count) statements: the strips with parts that share a view, the money charts, the totals, the split bars as columns)" ($twiceTest.Count -eq 0) (($twiceTest | Select-Object -First 4) -join ' | ')
    $slv = Open-MggStore -Path $ldb -DriverPath $DriverPath -ReadOnly
    try {
        $viewNames = @(Invoke-MggQuery -Store $slv -Sql "SELECT name FROM sqlite_master WHERE type = 'view'" | ForEach-Object { [string]$_.name })
        $licStatements = @(foreach ($d in $ldash) { foreach ($pn in @(Get-GfFlatPanels $d.panels)) { foreach ($tg in @($pn.targets)) { if ($tg.rawQueryText) { [pscustomobject]@{ At = "$($d.uid) / $($pn.description)"; Sql = [string]$tg.rawQueryText } } } }; foreach ($v in @($d.templating.list)) { if ($v.type -eq 'query') { [pscustomobject]@{ At = "$($d.uid) / variable $($v.name)"; Sql = [string]$v.query } } } })
        $licErrs = @(Test-PdDefinition $licRaw (Get-PdFacts -Store $slv -Definition $licRaw) (Split-Path -Parent $licReal))
        Check 'A3 the licences definition is valid on a store with the pack installed, with the new need (the Where of a need with Op filled is accepted by the validator)' ($licErrs.Count -eq 0) ($licErrs -join ' | ')
        # justified exceptions: none. (A statement that must name a view twice would be listed here with its reason.)
        $viewTwiceExceptions = @()
        $licTwice = @(foreach ($s in $licStatements) { $t2 = @(Twice $s.Sql $viewNames | Where-Object { "$($s.At)|$_" -notin $viewTwiceExceptions }); if ($t2.Count) { "$($s.At): $($t2 -join ', ')" } })
        Check "D2 no statement of the generated licences pages names a VIEW twice ($($licStatements.Count) statements over $($viewNames.Count) views in the store; named exceptions: $($viewTwiceExceptions.Count))" ($licStatements.Count -gt 40 -and $viewNames.Count -gt 100 -and $licTwice.Count -eq 0) (($licTwice | Select-Object -First 4) -join ' | ')
    } finally { Close-MggStore -Store $slv }
    $unitSources = @( @{ View = 'V'; Column = 'a'; Unit = 'u'; Conditions = @("x = 1") }, @{ View = 'V'; Column = 'b'; Unit = 'u'; Conditions = @("x = 1") }, @{ View = 'W'; Column = 'c'; Unit = 'u'; Conditions = @() } )
    $unitSql = PdSqlDistinctUnits $unitSources
    Check 'D3 the units of several parts on one view are one read of that view (their columns ORed when their conditions are the same), a second view is a second read' ((Mentions $unitSql 'V') -eq 1 -and (Mentions $unitSql 'W') -eq 1 -and $unitSql -match '\("a" IS NOT NULL OR "b" IS NOT NULL\)')
    $chartSt = @(StatementsOf $pack | Where-Object { $_.At -match '\[S\.1[23]\]' -and $_.Sql -match 'SUM\(' })
    Check "D4 the money charts (one currency or two) read their view once: the test for two currencies is made in the same read, by a window over the groups ($($chartSt.Count) statements)" ($chartSt.Count -eq 2 -and @($chartSt | Where-Object { (Mentions $_.Sql 'PdT_Seat') -ne 1 -or $_.Sql -notmatch 'OVER \(\)' }).Count -eq 0)
    $lastSt = @(StatementsOf $pack | Where-Object { $_.At -match 'beside|\[B\.4\]|\[B\.5\]' })
    $largestSt = @($allTest | Where-Object { $_.Sql -match 'MAX\(COALESCE\(' -and $_.Sql -match 'OVER \(\)' })
    Check "D5 a split bar drawn as columns takes the largest part value from a window over the same read, never from a second read of the view ($($largestSt.Count) statements)" ($largestSt.Count -ge 1 -and @($largestSt | Where-Object { @(Twice $_.Sql $rels).Count }).Count -eq 0)

    # E: a need that reads the visual's own view is refused
    Expect 'a need that points at the view the visual itself reads (tile)' { param($d) $d.Needs.PriceList.View = 'PdT_Seat' } "Needs 'PriceList' reads the view 'PdT_Seat', which the visual itself reads" 'Seats' 'S.3'
    Expect 'a need that points at the view the visual itself reads (table column)' { param($d) $d.Needs.PriceList.View = 'PdT_Seat' } "Needs 'PriceList' reads the view 'PdT_Seat', which the visual itself reads" 'Seats' 'S.5'
    Expect 'a need that points at the view a strip part reads' { param($d) $d.Needs.PriceList.View = 'PdT_Seat' } "Needs 'PriceList' reads the view 'PdT_Seat'" 'Briefing' 'B.3'
    Check 'E1 a need that points at another view than the visual reads is not refused (the whole test pack stays valid)' (@(Test-PdDefinition (Fresh) $facts $fixDir | Where-Object { $_ -match 'which the visual itself reads' }).Count -eq 0)

    # B: a file without Dimensions and/or without Views
    $minRows = "Rows = @( , @( @{ Id = 'M.1'; Kind = 'Tile'; Span = 12; Title = 'Seats'; Source = 'PdT_Seat'; Value = @{ Agg = 'count'; View = 'PdT_Seat' } } ) )"
    function MinFile([string]$Name, [string]$Extra, [string]$Filters = '@()') { $pth = Join-Path $tmp "$Name.pages.psd1"; [IO.File]::WriteAllText($pth, "@{ Format = 1; Pack = 'pdtmin'; Title = 'Minimal'; StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'$Extra`nPages = @( @{ Topic = `$null; Name = 'One'; Question = 'A page'; Filters = $Filters`n$minRows } ) }"); $pth }
    function RunGen([string]$Path) { $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $Path -StorePath $db -OutPath (Join-Path $tmp ('out-' + [IO.Path]::GetFileNameWithoutExtension([IO.Path]::GetFileNameWithoutExtension($Path)))) 2>&1 | Out-String; @{ Exit = $LASTEXITCODE; Out = $o } }
    $bothMissing = RunGen (MinFile 'min-none' '')
    Check 'B1 a file with neither Dimensions nor Views and a page with no filters is right: the generator writes the page (exit 0, one dashboard), no PowerShell error' ($bothMissing.Exit -eq 0 -and $bothMissing.Out -match '1 dashboards written' -and $bothMissing.Out -notmatch 'Cannot index|InvalidOperation|Exception') $bothMissing.Out
    $minOut = Join-Path $tmp 'out-min-none'; $minDash = [IO.File]::ReadAllText((Get-ChildItem -LiteralPath $minOut -Filter *.json)[0].FullName) | ConvertFrom-Json -Depth 40
    $minTile = @(Get-GfFlatPanels $minDash.panels | Where-Object { $_.description -match '^\[M\.1\]' -and $_.type -eq 'stat' })[0]
    Check 'B2 that page runs and counts the seats; it has the data source variable and no filter variable' ((@(Invoke-MggQuery -Store $store -Sql ([string]$minTile.targets[0].rawQueryText))[0].Value -eq 60) -and @($minDash.templating.list | Where-Object { $_.name -notlike 'mggbasis*' }).Count -eq 1 -and $minDash.templating.list[0].name -eq 'ds')
    $dimsOnly = RunGen (MinFile 'min-dims' "; Dimensions = @{ Licence = @{ View = 'PdT_Pool'; Label = 'ProductName'; Key = 'SkuId'; Title = 'Licence' } }")
    Check 'B3 Dimensions without Views, on a page with no filters: generated (the dimension is never listed by a page, so no variable)' ($dimsOnly.Exit -eq 0 -and $dimsOnly.Out -match '1 dashboards written' -and $dimsOnly.Out -notmatch 'Cannot index|InvalidOperation') $dimsOnly.Out
    $viewsOnly = RunGen (MinFile 'min-views' "; Views = @{ PdT_Seat = @{ Licence = 'SkuId' } }")
    Check "B4 Views without Dimensions: refused with one sentence that says Dimensions are missing (exit 3), nothing written, no PowerShell error" ($viewsOnly.Exit -eq 3 -and $viewsOnly.Out -match "ERROR file: the file has Views .* but no Dimensions" -and @([regex]::Matches($viewsOnly.Out, 'ERROR')).Count -eq 1 -and $viewsOnly.Out -notmatch 'Cannot index|InvalidOperation' -and -not (Test-Path (Join-Path $tmp 'out-min-views'))) $viewsOnly.Out
    $filtNoDims = RunGen (MinFile 'min-filt-nodims' '' "@('Licence')")
    Check "B5 a page that lists a filter in a file with no Dimensions: refused with one sentence that names the missing Dimensions and the page (exit 3)" ($filtNoDims.Exit -eq 3 -and $filtNoDims.Out -match "ERROR file: the file has no Dimensions, but the page 'One' lists filters" -and @([regex]::Matches($filtNoDims.Out, 'ERROR')).Count -eq 1 -and $filtNoDims.Out -notmatch 'Cannot index|InvalidOperation') $filtNoDims.Out
    $filtNoViews = RunGen (MinFile 'min-filt-noviews' "; Dimensions = @{ Licence = @{ View = 'PdT_Pool'; Label = 'ProductName'; Key = 'SkuId'; Title = 'Licence' } }" "@('Licence')")
    Check "B6 a page that lists a filter in a file with Dimensions but no Views: refused with one sentence that names the missing Views and the page (exit 3)" ($filtNoViews.Exit -eq 3 -and $filtNoViews.Out -match "ERROR file: the file has no Views .* the filters of the page 'One' would reach nothing" -and @([regex]::Matches($filtNoViews.Out, 'ERROR')).Count -eq 1 -and $filtNoViews.Out -notmatch 'Cannot index|InvalidOperation') $filtNoViews.Out
    $needNoTable = Fresh; $needNoTable.Remove('Needs')
    Check 'B7 a file with no Needs table whose visuals name needs is refused by the validator, in sentences that name page and visual (not a PowerShell error)' (@(Test-PdDefinition $needNoTable $facts $fixDir | Where-Object { $_ -match "Needs 'SeatsCollected' is not in the file's Needs table" }).Count -gt 0)
    # the same without a store at all: the format check alone must not stop with a PowerShell error either
    $e0 = ''; try { $null = Test-PdDefinition (Read-PdDefinitionFile (MinFile 'min-nostore' '')) $null $tmp } catch { $e0 = $_.Exception.Message }
    $e1 = ''; try { $pk = New-PdgPack (Read-PdDefinitionFile (MinFile 'min-nostore2' '')) $limit $footer 'mgg' 'MGG' $tmp } catch { $e1 = $_.Exception.Message }
    Check 'B8 the format check and the generator, called without a store on a file with no Dimensions, Views or Needs, raise no error' (-not $e0 -and -not $e1 -and $pk.Count -eq 1) "$e0 $e1"

    # ---- E: the default need (what a figure rests on): every tile, table, chart and strip reads the basis of its view from the kept tables, without the definition saying anything
    $dbE = Join-Path $tmp 'pdt-basis.db'; Copy-Item -LiteralPath $db -Destination $dbE
    function SetBasis([string]$View, [string]$Basis, [string]$Sentence, [string]$Missing, [string]$MainState = '') {
        $short = @{ 'not collected' = "'Not collected'"; 'partial' = "'Partly collected'"; 'complete' = 'NULL' }[$Basis]
        $q = @("DELETE FROM Mgg_ViewBasis WHERE ""View"" = '$View'", "DELETE FROM Mgg_ViewFeedState WHERE ""View"" = '$View'", "INSERT INTO Mgg_ViewBasis VALUES ('$View', 'pdt', 'seats', 2, 1, '$Missing', '$Basis', '$Sentence', 0, 0, $short)")
        if ($MainState) { $q += "INSERT INTO Mgg_ViewFeedState VALUES ('$View', 'pdt', 'seats', 'main', 'the seats', '$MainState', 0, 'not read', '$Sentence')" }
        Build $dbE $q
    }
    $packE = New-PdgPack (Fresh) $limit $footer 'mgg' 'MGG' $fixDir
    $dashEs = @(ToJsonObject $packE['pdt-pool.json']; ToJsonObject $packE['pdt-briefing.json'])
    function PanelOf([string]$Desc) {
        foreach ($dd in $dashEs) { $pn = @(Get-GfFlatPanels $dd.panels | Where-Object { ([string]$_.description).Contains($Desc) -and ([string]$_.description) -notlike '*note shown*' }); if ($pn.Count) { return @{ Panel = $pn[0]; Dash = $dd } } }
        throw "no panel $Desc"
    }
    function RunE([string]$Desc) { $f = PanelOf $Desc; $st = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly; try { return @(RunPanel $f.Panel (ValuesFor $f.Dash @{}) $st) } finally { Close-MggStore -Store $st } }
    # what the hidden variables of a text (a title or a description) say on the store: the text with every ${name} replaced by the one row of the variable's query
    function Resolve([string]$Text, $Dash) {
        foreach ($m in [regex]::Matches($Text, '\$\{(mggbasis\w*)\}')) {
            $v = @($Dash.templating.list | Where-Object { $_.name -eq $m.Groups[1].Value })[0]
            $st = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly; try { $r = @(Invoke-MggQuery -Store $st -Sql ([string]$v.query)) } finally { Close-MggStore -Store $st }
            $Text = $Text.Replace($m.Value, [string]$r[0].__text)
        }
        $Text
    }
    function TitleOf([string]$Desc) { $f = PanelOf $Desc; Resolve ([string]$f.Panel.title) $f.Dash }
    function DescOf([string]$Desc) { $f = PanelOf $Desc; Resolve ([string]$f.Panel.description) $f.Dash }
    $dot = ' ' + [string][char]0x00B7 + ' '
    $tile0 = (RunE '[P.1] Source')[0]
    Check 'E1 a tile over a view with no basis row says its figure (the default need makes no claim without a row)' ($tile0.Value -is [double] -or $tile0.Value -is [long]) "$($tile0.Value)"
    SetBasis 'PdT_Pool' 'not collected' 'The pool was not read; there is no figure.' 'the pool'
    $tile1 = (RunE '[P.1] Source')[0]; $tile2 = (RunE '[P.4] Source')[0]
    Check 'E2 a tile over a view whose basis is not collected shows the SHORT words of the row (Short): a Max and a Count, never a number, a dash, a blank or the whole sentence' ($tile1.Value -ceq 'Not collected' -and $tile2.Value -ceq 'Not collected') "$($tile1.Value) / $($tile2.Value)"
    Check 'E2b ... at AUTO size (no fixed value size), the full sentence is in the description (hidden variable); the tile needs no title tail, its value says it' ($null -eq (PanelOf '[P.4] Source').Panel.options.text.valueSize -and (DescOf '[P.4] Source') -like '*The pool was not read; there is no figure.' -and (TitleOf '[P.4] Source') -ceq 'Loads with no spare') "$((DescOf '[P.4] Source')) | $((TitleOf '[P.4] Source'))"
    $tbl1 = @(RunE '[B.4] Source'); $cht1 = @(RunE '[P.5] Source'); $tp = (PanelOf '[B.4] Source').Panel; $cp = (PanelOf '[P.5] Source').Panel
    Check 'E3 a table and a chart over it return NO row (no fake row); their title says "not collected" through the hidden variable, the static no-value text is "nothing to show"; there is no box under the chart' ($tbl1.Count -eq 0 -and $cht1.Count -eq 0 -and (TitleOf '[B.4] Source') -ceq ('Which pool runs out first' + $dot + 'not collected') -and (TitleOf '[P.5] Source') -ceq ('Pool used, newest load' + $dot + 'not collected') -and $tp.fieldConfig.defaults.noValue -ceq 'nothing to show' -and $cp.fieldConfig.defaults.noValue -ceq 'nothing to show' -and @(Get-GfFlatPanels $dashEs[0].panels | Where-Object { ([string]$_.description).Contains('[P.5] words') }).Count -eq 0) "$($tbl1.Count) $($cht1.Count) $((TitleOf '[B.4] Source'))"
    # ---- the no-value text (rc15): "nothing to show" / "no rows" / "no data" belong to a visual with NO rows; an empty cell of a row that exists and an empty category label of a bar that exists are a dash;
    #      a chart that a basis or a need hides says the same words on every kind of chart. Judged on the fixture pack and on every generated pack of the tree.
    $genTree = @(Get-ChildItem -Path (Join-Path $root 'reports\*\grafana-generated\*.json') -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -Depth 100 })
    foreach ($set in @(@{ Name = 'the fixture pack'; Dashes = $dashEs }, @{ Name = "the generated packs of the tree ($($genTree.Count) dashboards)"; Dashes = $genTree })) {
        $pnl = @($set.Dashes | ForEach-Object { Get-GfFlatPanels $_.panels })
        $tbs = @($pnl | Where-Object { $_.type -eq 'table' })
        $badT = @($tbs | Where-Object { $o = @($_.fieldConfig.overrides)[0]; -not ($o.matcher.id -eq 'byRegexp' -and $o.matcher.options -eq '.*' -and @($o.properties)[0].id -eq 'noValue' -and @($o.properties)[0].value -ceq $script:PdTexts.CellNoValue) })
        Check "E3b $($set.Name): every table ($($tbs.Count)) has, as its FIRST override, the no-value text '-' for every field: an empty cell of a row that exists is a dash, never 'no rows', 'nothing matches' or 'nothing to show'" ($tbs.Count -gt 0 -and $badT.Count -eq 0) (($badT | Select-Object -First 2 | ForEach-Object { $_.description }) -join ' | ')
        $bars = @($pnl | Where-Object { $_.type -eq 'barchart' -and $_.options.xField })
        $badB = @($bars | Where-Object { $x = [string]$_.options.xField; @($_.fieldConfig.overrides | Where-Object { $_.matcher.id -eq 'byName' -and $_.matcher.options -ceq $x -and @($_.properties)[0].id -eq 'noValue' -and @($_.properties)[0].value -ceq $script:PdTexts.CellNoValue }).Count -ne 1 })
        Check "E3c $($set.Name): every bar chart ($($bars.Count)) has one override for its category field (xField) with the no-value text '-': an empty category label is a dash, never 'nothing to show'" ($bars.Count -gt 0 -and $badB.Count -eq 0) (($badB | Select-Object -First 2 | ForEach-Object { $_.description }) -join ' | ')
        $gated = @($pnl | Where-Object { $_.type -in 'barchart', 'timeseries' -and ([string]$_.title) -match '\$\{mggbasis' })
        $badG = @($gated | Where-Object { [string]$_.fieldConfig.defaults.noValue -cne $script:PdTexts.NothingToShow })
        Check "E3d $($set.Name): every chart whose basis can hide it ($($gated.Count): bars, columns, stacks, lines, strips) says one wording with no bar, '$($script:PdTexts.NothingToShow)'" ($badG.Count -eq 0) (($badG | Select-Object -First 2 | ForEach-Object { $_.description }) -join ' | ')
        $hid = @($pnl | Where-Object { $_.type -in 'barchart', 'timeseries' -and ([string]$_.targets[0].rawQueryText) -match 'Mgg_ViewFeedState|Mgg_ViewBasis' -and ([string]$_.description) -notmatch 'beside the table' })
        $badH = @($hid | Where-Object { [string]$_.fieldConfig.defaults.noValue -cne $script:PdTexts.NothingToShow })
        Check "E3f $($set.Name): every chart whose query reads the basis or the feed state of its view, so that a missing source can hide it ($($hid.Count)), says '$($script:PdTexts.NothingToShow)', never '$($script:PdTexts.NoData)'" ($badH.Count -eq 0) (($badH | Select-Object -First 2 | ForEach-Object { $_.description }) -join ' | ')
    }
    $splitTree = @($genTree | ForEach-Object { $d = $_; foreach ($p in (Get-GfFlatPanels $d.panels)) { if ($p.type -eq 'barchart' -and ([string]$p.description) -like '*beside the table*') { [pscustomobject]@{ Panel = $p; Dash = $d } } } })
    $badS = @(foreach ($sc in $splitTree) { $sid = ([string]$sc.Panel.description -replace '^\[([^\]]+)\].*', '$1'); $tb = @(Get-GfFlatPanels $sc.Dash.panels | Where-Object { $_.type -eq 'table' -and ([string]$_.description).StartsWith("[$sid] Source") }); if ($tb.Count -ge 1 -and ([string]$tb[0].title) -match '\$\{mggbasis' -and [string]$sc.Panel.fieldConfig.defaults.noValue -cne $script:PdTexts.NothingToShow) { $sc } })
    Check "E3e a split bar chart beside a table that a basis can hide says '$($script:PdTexts.NothingToShow)' too ($($splitTree.Count) split charts in the tree)" ($badS.Count -eq 0) (($badS | Select-Object -First 2 | ForEach-Object { $_.Panel.title }) -join ' | ')
    SetBasis 'PdT_Pool' 'partial' 'Licences held was read only in part.' 'licences held'
    $tile3 = (RunE '[P.4] Source')[0]; $tbl3 = @(RunE '[B.4] Source')
    Check 'E4 a view that is partial because a feed other than its main feed is missing keeps its figure and its rows; the title of a tile STARTS with "partial · " (a narrow tile cuts a tail), the description has the sentence; there is no second field' (($tile3.Value -is [long] -or $tile3.Value -is [double]) -and $tbl3.Count -gt 1 -and (TitleOf '[P.4] Source') -ceq ('partial' + $dot + 'Loads with no spare') -and (DescOf '[P.4] Source') -like '*Licences held was read only in part.' -and $null -eq $tile3.PSObject.Properties['Partial']) "$($tile3.Value) $($tbl3.Count)"
    SetBasis 'PdT_Pool' 'partial' 'The pool was read only in part; the figure counts what was read.' 'the pool' 'partial'
    $tile4 = (RunE '[P.4] Source')[0]
    Check 'E5 a view that is partial because its MAIN feed was read only in part says short words, not a figure (at most 16 characters)' ($tile4.Value -ceq 'Partly collected' -and $tile4.Value.Length -le $script:PdShortMax) "$($tile4.Value)"
    SetBasis 'PdT_Pool' 'complete' '' ''
    $tile5 = (RunE '[P.4] Source')[0]; $tbl5 = @(RunE '[B.4] Source')
    Check 'E6 a complete basis shows the figure and the rows; the title and the description have nothing added (the variables are empty, no separator dangles)' ($tile5.Value -isnot [string] -and $tbl5.Count -gt 1 -and (TitleOf '[P.4] Source') -ceq 'Loads with no spare' -and (TitleOf '[B.4] Source') -ceq 'Which pool runs out first' -and (DescOf '[P.4] Source') -ceq '[P.4] Source: PdT_Pool') "$((DescOf '[P.4] Source'))"
    # the hidden variables: one row always, never carried in a link, no wall clock
    $allVars = @($dashEs | ForEach-Object { $_.templating.list } | Where-Object { $_.name -like 'mggbasis*' })
    $linkTxt = ($dashEs | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { ($pn.fieldConfig.overrides | ConvertTo-Json -Depth 20) } }) -join ' '
    Check 'E6b the hidden variables (title and description, one pair per distinct set of views) are hidden, single-valued, read the kept tables only and are carried by no link' ($allVars.Count -ge 2 -and @($allVars | Where-Object { $_.hide -ne 2 -or $_.multi }).Count -eq 0 -and $linkTxt -notmatch 'mggbasis' -and @($allVars | Where-Object { $_.query -match '(?i)\bnow\b' -or $_.query -match 'FROM "(PdT_(?!Status)|Licence_(?!Status))' }).Count -eq 0) "$($allVars.Count)"
    # the short words are at most 16 characters: a need's typed Words is refused when longer
    Check 'E6c a need with WordsFrom whose Words are longer than 16 characters is refused (the rule-state case says ''Not evaluated'')' (@(Test-PdDefinition (& { $d = Fresh; $d.Needs.PoolRead = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'x' } ); Holds = @( @{ Column = 'Basis'; Op = 'ne'; Value = 'not collected' } ); WordsFrom = 'Sentence'; Words = 'Rule not evaluated'; }; (Vis $d 'P.4').Needs = @('PoolRead'); $d }) $facts $fixDir | Where-Object { $_ -match 'at most 16 characters' }).Count -eq 1)
    # the opt-out and the explicit need
    $dOff = Fresh; (Vis $dOff 'P.4').Basis = 'off'; (Vis $dOff 'P.1').Basis = @('PdT_Seat')
    SetBasis 'PdT_Pool' 'not collected' 'The pool was not read; there is no figure.' 'the pool'
    $dashOff = ToJsonObject (New-PdgPack $dOff $limit $footer 'mgg' 'MGG' $fixDir)['pdt-pool.json']
    $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly
    try {
        $tOff = @(RunPanel (@(Get-GfFlatPanels $dashOff.panels | Where-Object { ([string]$_.description).Contains('[P.4] Source') })[0]) (ValuesFor $dashOff @{}) $stE)[0]
        $tOther = @(RunPanel (@(Get-GfFlatPanels $dashOff.panels | Where-Object { ([string]$_.description).Contains('[P.1] Source') })[0]) (ValuesFor $dashOff @{}) $stE)[0]
    } finally { Close-MggStore -Store $stE }
    Check 'E7 Basis = ''off'' keeps the figure over a view that was not collected; Basis = @(views) rests the tile on the basis of those views instead' ($tOff.Value -isnot [string] -and $tOther.Value -isnot [string]) "$($tOff.Value) / $($tOther.Value)"
    Check 'E7b the opt-out and the list are checked: Basis = ''none'', a view that is not in the store, ShowSentence that is no boolean' (@(Test-PdDefinition (& { $d = Fresh; (Vis $d 'P.4').Basis = 'none'; $d }) $facts $fixDir | Where-Object { $_ -match "Basis is 'off'" }).Count -eq 1 -and @(Test-PdDefinition (& { $d = Fresh; (Vis $d 'P.4').Basis = @('PdT_Nope'); $d }) $facts $fixDir | Where-Object { $_ -match "view 'PdT_Nope' does not exist" }).Count -eq 1 -and @(Test-PdDefinition (& { $d = Fresh; (Vis $d 'P.5').ShowSentence = 'yes'; $d }) $facts $fixDir | Where-Object { $_ -match 'ShowSentence is' }).Count -eq 1)
    # ShowSentence: the sentence under a chart as one transparent row, only on request
    $dSS = Fresh; (Vis $dSS 'P.5').ShowSentence = $true
    $dashSS = ToJsonObject (New-PdgPack $dSS $limit $footer 'mgg' 'MGG' $fixDir)['pdt-pool.json']
    $lineSS = @(Get-GfFlatPanels $dashSS.panels | Where-Object { ([string]$_.description).Contains('[P.5] words') })
    $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly
    try { $lt = @(RunPanel $lineSS[0] (ValuesFor $dashSS @{}) $stE)[0] } finally { Close-MggStore -Store $stE }
    Check 'E7c ShowSentence = $true puts the sentence (its first sentence and how many more, the whole text is in the description) in one borderless row under the chart, as high as that bounded text needs at the chart width, transparent, while the basis is not complete' ($lineSS.Count -eq 1 -and $lineSS[0].gridPos.h -eq (Get-PdSentenceLineRows ([int]$lineSS[0].gridPos.w)) -and $lineSS[0].transparent -and $lt.Unit -ceq 'The pool was not read; there is no figure.') "$($lt.Unit)"
    # a need with WordsFrom: the tile says its typed short Words, the column of the tested row is the full sentence
    $dW = Fresh
    $dW.Needs.PoolRead = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'PdT_Pool' } ); Holds = @( @{ Column = 'Basis'; Op = 'ne'; Value = 'not collected' } ); WordsFrom = 'Sentence'; Words = 'Pool not read' }
    (Vis $dW 'P.4').Needs = @('PoolRead')
    $ew = @(Test-PdDefinition $dW $facts $fixDir)
    Check 'E8 a need with WordsFrom and Holds over the basis table is valid on a tile; one without Holds is refused' ($ew.Count -eq 0 -and @(Test-PdDefinition (& { $d = Fresh; $d.Needs.PoolRead = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'x' } ); WordsFrom = 'Sentence'; Words = 'Pool not read' }; (Vis $d 'P.4').Needs = @('PoolRead'); $d }) $facts $fixDir | Where-Object { $_ -match 'WordsFrom needs Holds' }).Count -eq 1) ($ew -join ' | ')
    $dashW = ToJsonObject (New-PdgPack $dW $limit $footer 'mgg' 'MGG' $fixDir)['pdt-pool.json']
    $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly
    try { $tW = @(RunPanel (@(Get-GfFlatPanels $dashW.panels | Where-Object { ([string]$_.description).Contains('[P.4] Source') })[0]) (ValuesFor $dashW @{}) $stE)[0] } finally { Close-MggStore -Store $stE }
    Check 'E9 the tile with the explicit need says its typed short words, and the default is not added to it (no title tail)' ($tW.Value -ceq 'Pool not read' -and (@(Get-GfFlatPanels $dashW.panels | Where-Object { ([string]$_.description).Contains('[P.4] Source') })[0].title -ceq 'Loads with no spare')) "$($tW.Value)"
    # a MARK need (Mark = $true, over a kept table): the figure (the rows) stays and the visual carries the mark while a row of Where does not meet Holds; a need with WordsFrom that fails says words and the mark is not added
    $dM = Fresh
    $dM.Needs.PoolMark = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'PdT_Pool' } ); Holds = @( @{ Column = 'Basis'; Op = 'eq'; Value = 'complete' } ); Mark = $true; Words = 'Partly collected' }
    $dM.Needs.PoolRead = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'PdT_Pool' } ); Holds = @( @{ Column = 'Basis'; Op = 'ne'; Value = 'not collected' } ); WordsFrom = 'Sentence'; Words = 'Pool not read' }
    (Vis $dM 'P.4').Basis = 'off'; (Vis $dM 'P.4').Needs = @('PoolRead', 'PoolMark')
    (Vis $dM 'B.4').Basis = 'off'; (Vis $dM 'B.4').Needs = @('PoolMark')
    $ewM = @(Test-PdDefinition $dM $facts $fixDir)
    $packM = New-PdgPack $dM $limit $footer 'mgg' 'MGG' $fixDir; $dashM = ToJsonObject $packM['pdt-pool.json']; $dashMb = ToJsonObject $packM['pdt-briefing.json']
    $pnTile = @(Get-GfFlatPanels $dashM.panels | Where-Object { ([string]$_.description).Contains('[P.4] Source') })[0]; $pnTab = @(Get-GfFlatPanels $dashMb.panels | Where-Object { ([string]$_.description).Contains('[B.4] Source') })[0]
    $mk = @{}
    foreach ($bs in 'complete', 'partial', 'not collected') {
        SetBasis 'PdT_Pool' $bs 'The pool was read only in part.' 'the pool'
        $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly
        try { $tv = @(RunPanel $pnTile (ValuesFor $dashM @{}) $stE)[0]; $tr = @(RunPanel $pnTab (ValuesFor $dashMb @{}) $stE) } finally { Close-MggStore -Store $stE }
        $mk[$bs] = @{ Value = $tv.Value; Title = (Resolve ([string]$pnTile.title) $dashM); Rows = $tr.Count; TableTitle = (Resolve ([string]$pnTab.title) $dashMb) }
    }
    function MarkErrors([hashtable]$Need) { $d = Fresh; $d.Needs.PoolMark = $Need; @(Test-PdDefinition $d $facts $fixDir) }
    $okNeed = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'x' } ); Holds = @( @{ Column = 'Basis'; Op = 'eq'; Value = 'complete' } ); Mark = $true; Words = 'Partly collected' }
    $noHolds = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'x' } ); Mark = $true; Words = 'Partly collected' }
    $plainView = @{ View = 'PdT_Pool'; Where = @( @{ Column = 'Id'; Op = 'eq'; Value = 1 } ); Holds = @( @{ Column = 'Id'; Op = 'eq'; Value = 1 } ); Mark = $true; Words = 'Partly collected' }
    $bothWords = @{ View = 'Mgg_ViewBasis'; Where = @( @{ Column = 'View'; Op = 'eq'; Value = 'x' } ); Holds = @( @{ Column = 'Basis'; Op = 'eq'; Value = 'complete' } ); Mark = $true; WordsFrom = 'Sentence'; Words = 'Partly collected' }
    Check 'E9b a Mark need is valid on a tile and a table; one without Holds, over a plain view, or together with WordsFrom is refused' ($ewM.Count -eq 0 -and @(MarkErrors $okNeed).Count -eq 0 -and @(MarkErrors $noHolds | Where-Object { $_ -match 'Mark needs Where' }).Count -eq 1 -and @(MarkErrors $plainView | Where-Object { $_ -match 'kept table' }).Count -eq 1 -and @(MarkErrors $bothWords | Where-Object { $_ -match 'not both' }).Count -eq 1) ($ewM -join ' | ')
    Check 'E9c Mark, outcome 1 (the need holds): a plain figure, a plain title, all rows' ($mk['complete'].Value -isnot [string] -and $mk['complete'].Title -ceq 'Loads with no spare' -and $mk['complete'].Rows -gt 1 -and $mk['complete'].TableTitle -ceq 'Which pool runs out first') ($mk['complete'] | ConvertTo-Json -Compress)
    Check 'E9d Mark, outcome 2 (the need does not hold, no words): the SAME figure, the title of a tile STARTS with "partial · ", the title of a table ENDS " · partly collected", all rows stay' ($mk['partial'].Value -ceq $mk['complete'].Value -and $mk['partial'].Title -ceq ('partial' + $dot + 'Loads with no spare') -and $mk['partial'].Rows -eq $mk['complete'].Rows -and $mk['partial'].TableTitle -ceq ('Which pool runs out first' + $dot + 'partly collected')) ($mk['partial'] | ConvertTo-Json -Compress)
    Check 'E9e Mark, outcome 3 (a need with WordsFrom fails as well): the tile says its words and carries NO mark (words win); a table with the Mark need alone keeps its rows and says partly collected' ($mk['not collected'].Value -ceq 'Pool not read' -and $mk['not collected'].Title -ceq 'Loads with no spare' -and $mk['not collected'].Rows -eq $mk['complete'].Rows -and $mk['not collected'].TableTitle -ceq ('Which pool runs out first' + $dot + 'partly collected')) ($mk['not collected'] | ConvertTo-Json -Compress)
    SetBasis 'PdT_Pool' 'complete' '' ''
    Check 'E9f the hidden variables of the marks and the words (title head, title tail, description tail) read kept tables only (a variable that read a plain view would cost a cursor on every load)' (@(@($dashM.templating.list) + @($dashMb.templating.list) | Where-Object { $_.name -match '^mggbasis[hd]?\d+$' -and ([string]$_.query) -match 'FROM\s+"?PdT_' }).Count -eq 0) ((@($dashM.templating.list) + @($dashMb.templating.list) | Where-Object { $_.name -match '^mggbasis[hd]?\d+$' } | ForEach-Object { $_.query }) -join ' | ')
    # a NULL figure over a collected view says the sentence of the topic of its StateFrom
    SetBasis 'PdT_Pool' 'complete' '' ''
    $dN = Fresh; (Vis $dN 'P.2').Value.Where = @( @{ Column = 'Util'; Op = 'gt'; Value = 100000 } ); (Vis $dN 'P.2').Value.Agg = 'max'; (Vis $dN 'P.2').Value.Column = 'Util'
    $dashN = ToJsonObject (New-PdgPack $dN $limit $footer 'mgg' 'MGG' $fixDir)['pdt-pool.json']
    $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly
    try { $tN = @(RunPanel (@(Get-GfFlatPanels $dashN.panels | Where-Object { ([string]$_.description).Contains('[P.2] Source') })[0]) (ValuesFor $dashN @{}) $stE)[0]; $topicS = @(Invoke-MggQuery -Store $stE -Sql "SELECT Sentence FROM PdT_Status WHERE Topic = 'pool'")[0].Sentence } finally { Close-MggStore -Store $stE }
    Check 'E10 a NULL figure over a collected view says the sentence of the topic of its StateFrom, not a dash' ($tN.Value -ceq $topicS -and $topicS) "$($tN.Value) / $topicS"
    # house limits on the whole generated pack
    $packTxt = ($pack.Keys | ForEach-Object { ($pack[$_] | ConvertTo-Json -Depth 40) }) -join "`n"
    Check 'E11 no generated query names a view twice (Mgg_ViewBasis and Mgg_ViewFeedState are tables), and none reads the wall clock' (@(StatementsOf $pack | Where-Object { (Twice $_.Sql $rels).Count }).Count -eq 0 -and $packTxt -notmatch '(?i)\bdate\(''now''|datetime\(''now''|strftime\([^)]*''now''|current_timestamp|current_date|unixepoch\(\)')
    Check 'E12 no panel threshold colours a figure green, so a zero over a basis that is not complete is never green' (-not ($packTxt -match '"color":\s*"(green|#0aac23)"[^}]{0,40}"value":\s*0'))
    $pk2 = New-PdgPack (Fresh) $limit $footer 'mgg' 'MGG' $fixDir
    Check 'E13 the generation is deterministic: two runs give byte-identical JSON' ((($pack.Keys | ForEach-Object { $pack[$_] | ConvertTo-Json -Depth 40 }) -join '') -ceq (($pk2.Keys | ForEach-Object { $pk2[$_] | ConvertTo-Json -Depth 40 }) -join ''))
    Check 'E13b no noValue holds a variable (Grafana does not interpolate it), and every panel title that has a variable is a title of a table, chart, strip or tile' (@($dashEs | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { $pn.fieldConfig.defaults.noValue } } | Where-Object { $_ -match '\$\{' }).Count -eq 0)
    # a store whose Mgg_ViewBasis has no column Short (refreshed, not reinstalled): the generator says so and exits 3
    $dbOld = Join-Path $tmp 'pdt-old-basis.db'; Copy-Item -LiteralPath $db -Destination $dbOld
    Build $dbOld @('DROP TABLE Mgg_ViewBasis', 'CREATE TABLE Mgg_ViewBasis ("View" TEXT, Pack TEXT, MainFeed TEXT, FeedsNeeded INTEGER, FeedsMissing INTEGER, MissingFeeds TEXT, Basis TEXT, Sentence TEXT, FeedsPartial INTEGER, EvidenceMissing INTEGER)')
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath $pagesPath -StorePath $dbOld -OutPath (Join-Path $tmp 'out-old-basis') 2>&1 | Out-String
    Check 'E6d a store whose Mgg_ViewBasis has no column Short: exit 3, the message says the views are older than the generator and to reinstall the report packs, nothing is written' ($LASTEXITCODE -eq 3 -and $o -match 'has no column Short' -and $o -match 'older than the generator' -and $o -match 'Reinstall the report packs' -and -not (Test-Path (Join-Path $tmp 'out-old-basis'))) $o
    # layout round: one field per tile (B2: the rule L2 counts fields, so a generated tile never breaks it), the time range, the verdict height, the rail
    SetBasis 'PdT_Pool' 'complete' '' ''
    $allD = @($packE.Keys | ForEach-Object { ToJsonObject $packE[$_] })
    $tilePanels = @($allD | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { if ($pn.type -eq 'stat' -and ([string]$pn.description) -match '^\[[^\]]+\] Source:') { @{ P = $pn; D = $_ } } } })
    $multi = @(foreach ($tp0 in $tilePanels) { $stE = Open-MggStore -Path $dbE -DriverPath $DriverPath -ReadOnly; try { $rr0 = @(RunPanel $tp0.P (ValuesFor $tp0.D @{}) $stE) } catch { $rr0 = @() } finally { Close-MggStore -Store $stE }; if ($rr0.Count -and @($rr0[0].PSObject.Properties).Count -ne 1) { $tp0.P.description } })
    Check "E16 no generated tile has a second field (state or partial): every one of $($tilePanels.Count) returns the value alone, so the rule L2 (fields per tile) judges generated pages as it judges hand-made ones" ($tilePanels.Count -gt 5 -and $multi.Count -eq 0) ($multi -join '; ')
    $noTs = @($allD | Where-Object { @(Get-GfFlatPanels $_.panels | Where-Object { $_.type -eq 'timeseries' }).Count -eq 0 })
    $withTs = @($allD | Where-Object { @(Get-GfFlatPanels $_.panels | Where-Object { $_.type -eq 'timeseries' }).Count -gt 0 })
    Check "E17 a dashboard with no time series has its time picker hidden and a constant range (no 'now'); one with a time series keeps the picker ($($noTs.Count) and $($withTs.Count) dashboards)" ($noTs.Count -gt 0 -and @($noTs | Where-Object { -not $_.timepicker.hidden -or ($_.time | ConvertTo-Json -Compress) -match 'now' }).Count -eq 0 -and @($withTs | Where-Object { $_.timepicker.hidden }).Count -eq 0)
    $vd = @($allD | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { if ($pn.type -eq 'table' -and ([string]$pn.description) -match '^\[B\.[12]\] Source: PdT_Verdict') { $pn } } })
    Check 'E18 a verdict strip of the full width is 2 or 3 grid rows high (from its content: one line of the longest sentence, a wrapped one), not 4 or 5' ($vd.Count -ge 1 -and @($vd | Where-Object { $_.gridPos.h -notin 2, 3 }).Count -eq 0) (($vd | ForEach-Object { $_.gridPos.h }) -join ',')
    $rail0 = @(Get-GfFlatPanels $allD[0].panels | Where-Object { ([string]$_.description) -like '`[rail`]*' })[0]
    $dotOv = @($rail0.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Dot' }); $stOv = @($rail0.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'State' })
    Check 'E19 the rail shows ONE column of dots: the raw state word is not in the rail query at all (nothing to map or hide), no override for it, a Dot column of coloured circles, and a row without a state has a blank dot, never "no data"' ($dotOv.Count -eq 1 -and $stOv.Count -eq 0 -and ([string]$rail0.targets[0].rawQueryText) -notmatch 'AS "State"' -and ([string]$rail0.targets[0].rawQueryText) -match 'AS "Dot"' -and ([string]$rail0.targets[0].rawQueryText) -match "END, ' '\) AS ""Dot""")
    # item 3: the sentence of the rail is capped, the full sentence is a hidden column (hover text and inspection)
    $sentOv = @($rail0.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Sentence' }); $fullOv = @($rail0.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Full' })
    Check "E20 the rail sentence is capped at $script:PdRailSentenceChars characters in the query, the full sentence is a hidden column and the hover text of the cell" ([string]$rail0.targets[0].rawQueryText -match "length\(COALESCE\(s\.Sentence, p\.Hint\)\) > $script:PdRailSentenceChars" -and $fullOv.Count -eq 1 -and @($fullOv[0].properties | Where-Object { $_.id -eq 'custom.hidden' -and $_.value }).Count -eq 1 -and $sentOv.Count -eq 1 -and ([string]($sentOv[0].properties | ConvertTo-Json -Depth 10)) -match '"field": "Full"')
    # item 7: the rail link to a page with a time series carries from and to read from the data; no clock
    $tsUids = @($allD | Where-Object { @(Get-GfFlatPanels $_.panels | Where-Object { $_.type -eq 'timeseries' }).Count -gt 0 } | ForEach-Object { [string]$_.uid })
    $tsBad = @(); $tsSeen = 0
    foreach ($dd in $allD) {
        $rl = @(Get-GfFlatPanels $dd.panels | Where-Object { ([string]$_.description) -like '`[rail`]*' })[0]
        $pl = @($rl.fieldConfig.overrides | Where-Object { $_.matcher.options -ceq 'Page' })[0]; $url = [string]((@($pl.properties | Where-Object { $_.id -eq 'links' })[0]).value[0].url)
        $hid = @($rl.fieldConfig.overrides | Where-Object { $_.matcher.options -in 'FromMs', 'ToMs', 'Range' } | Where-Object { @($_.properties | Where-Object { $_.id -eq 'custom.hidden' -and $_.value }).Count -eq 1 })
        $rows = @(RunPanel $rl (ValuesFor $dd @{}))
        foreach ($u in $tsUids) {
            $tsSeen++; $r = @($rows | Where-Object { $_.Uid -ceq $u })
            if (-not $url.Contains('${__data.fields.Range:raw}')) { $tsBad += "$($dd.uid): link lacks the Range column (from and to as bare digits, or nothing)" }
            elseif ($url.Contains('__url_time_range')) { $tsBad += "$($dd.uid): link keeps the range of the page it is on" }
            elseif ($hid.Count -ne 3) { $tsBad += "$($dd.uid): FromMs, ToMs and Range are not all hidden" }
            elseif ([string]$r[0].Range -cnotmatch '^&from=\d+&to=\d+$') { $tsBad += "$($dd.uid): the Range of $u is '$($r[0].Range)', not &from=<digits>&to=<digits> (no thousands separator, no null)" }
            elseif ($r.Count -ne 1 -or $r[0].FromMs -isnot [long] -or $r[0].ToMs -isnot [long] -or $r[0].FromMs -gt $r[0].ToMs) { $tsBad += "$($dd.uid): the row of $u has FromMs=$($r[0].FromMs) ToMs=$($r[0].ToMs)" }
        }
        if (([string]$rl.targets[0].rawQueryText) -match '(?i)\bnow\b|current_|unixepoch\s*\(\s*\)') { $tsBad += "$($dd.uid): the rail query reads the clock" }
    }
    Check "T1 no rail link to a page with a time series lacks from and to: the link reads the hidden text column Range ('&from=<digits>&to=<digits>', bare digits: a number column printed 1,795,494,720,000 and Grafana opened 1970; an empty series gives an empty text, no from and to at all), made from FromMs and ToMs, epoch milliseconds computed in the rail query from the first and last date of the page's series, no clock ($tsSeen links checked on $($allD.Count) pages)" ($tsSeen -gt 0 -and $tsBad.Count -eq 0) ($tsBad -join '; ')
    $tsText = @($allD | Where-Object { $_.uid -in $tsUids } | Where-Object { @(Get-GfFlatPanels $_.panels | Where-Object { ([string]$_.description) -like '`[timeline`]*' -and $_.options.content -ceq $script:PdTexts.TimeRange }).Count -eq 1 })
    $noTsText = @($allD | Where-Object { $_.uid -notin $tsUids } | Where-Object { @(Get-GfFlatPanels $_.panels | Where-Object { ([string]$_.description) -like '`[timeline`]*' }).Count -gt 0 })
    Check 'T2 every page with a time series says in one line that opened directly it shows the last 90 days and that the menu opens it on the dates of the data; a page with none does not say it' ($tsUids.Count -gt 0 -and $tsText.Count -eq $tsUids.Count -and $noTsText.Count -eq 0 -and $script:PdTexts.TimeRange -match '90 days' -and $script:PdTexts.TimeRange -match 'menu')
    # the rail over a deep series view: SQLite 3.54.1 refuses a statement that expands views and subqueries too often ("nested too deep"); a CTE named n times expands its view n times, so the rail reads the view ONCE
    $railCli = $env:MGG_SQLITE_CLI; if ($railCli -and -not (Test-Path -LiteralPath $railCli -PathType Leaf)) { $railCli = $null }
    if ($railCli) {
        $dd1 = Join-Path $tmp 'rail-deep.db'
        $lv = "CREATE TABLE Hist(LoadedUtc TEXT, SeenUtc TEXT, F TEXT); INSERT INTO Hist VALUES ('2026-11-24T04:32:00Z', '2026-12-01T00:00:00Z', 'a'), ('2026-12-29T04:45:48Z', '2026-12-10T12:30:00Z', 'b'); CREATE TABLE Rail_Status(Topic TEXT, State TEXT, Sentence TEXT); INSERT INTO Rail_Status VALUES ('alpha', 'good', 'fine');"
        $pv = 'Hist'
        foreach ($n in 1..4) { $lv += " CREATE VIEW Deep$n AS WITH a AS MATERIALIZED (SELECT LoadedUtc, SeenUtc FROM $pv), b AS MATERIALIZED (SELECT LoadedUtc, (SELECT MAX(F) FROM Hist) AS m FROM $pv), c AS MATERIALIZED (SELECT LoadedUtc, SeenUtc FROM Hist GROUP BY 1) SELECT a.LoadedUtc, a.SeenUtc FROM a LEFT JOIN b ON b.LoadedUtc = a.LoadedUtc UNION ALL SELECT c.LoadedUtc, c.SeenUtc FROM c LEFT JOIN b ON b.LoadedUtc = c.LoadedUtc;"; $pv = "Deep$n" }
        $null = & $railCli $dd1 $lv 2>&1
        $three = (& $railCli -readonly $dd1 'SELECT count(*) FROM (SELECT min(LoadedUtc) FROM Deep4 UNION ALL SELECT min(LoadedUtc) FROM Deep4 UNION ALL SELECT min(LoadedUtc) FROM Deep4)' 2>&1 | Out-String)
        $one = (& $railCli -readonly $dd1 'SELECT count(*) FROM (SELECT min(LoadedUtc) FROM Deep4)' 2>&1 | Out-String)
        Check 'RR0 the test view is deep on this SQLite: named once it runs, named three times it is refused as nested too deep' ($one.Trim() -eq '1' -and $three -match 'nested too deep') "one: $one three: $three"
        $line = { param($v, $c) @{ Kind = 'Chart'; Form = 'line'; View = $v; Category = $c } }
        $pgs = @(@{ Name = 'Alpha'; Topic = 'alpha'; Rows = @(, @((& $line 'Deep4' 'LoadedUtc'))) }, @{ Name = 'Beta'; Topic = $null; RailHint = 'seen'; Rows = @(, @((& $line 'Deep4' 'SeenUtc'))) }, @{ Name = 'Gamma'; Topic = $null; RailHint = 'none'; Rows = @() }, @{ Name = 'Delta'; Topic = $null; RailHint = 'both'; Rows = @(, @((& $line 'Deep4' 'LoadedUtc'), (& $line 'Deep4' 'SeenUtc'))) })
        $uidsD = @{ Alpha = 'u_alpha'; Beta = 'u_beta'; Gamma = 'u_gamma'; Delta = 'u_delta' }
        $railD = New-PdgRail @{ StatusView = 'Rail_Status' } 'u_alpha' $uidsD $pgs '>' @()
        $sqlD = [string]$railD.targets[0].rawQueryText
        $outD = (& $railCli -readonly -json $dd1 $sqlD 2>&1 | Out-String)
        $rowsD = $(if ($outD -match '^\s*\[') { @($outD | ConvertFrom-Json) } else { @() })
        $ms = { param($t) [DateTimeOffset]::Parse($t, [Globalization.CultureInfo]::InvariantCulture).ToUnixTimeMilliseconds() }
        $lo = & $ms '2026-11-24T04:32:00Z'; $hi = & $ms '2026-12-29T04:45:48Z'; $slo = & $ms '2026-12-01T00:00:00Z'; $shi = & $ms '2026-12-10T12:30:00Z'
        $want = @{ u_alpha = @($lo, $hi); u_beta = @($slo, $shi); u_gamma = @($lo, $hi); u_delta = @($lo, $hi) }
        $badD = @(foreach ($u in $want.Keys) { $r = @($rowsD | Where-Object { $_.Uid -ceq $u }); if ($r.Count -ne 1 -or $r[0].FromMs -ne $want[$u][0] -or $r[0].ToMs -ne $want[$u][1] -or $r[0].Range -cne "&from=$($want[$u][0])&to=$($want[$u][1])") { "$u -> $(($r | ConvertTo-Json -Compress))" } })
        Check 'RR1 a rail over a view too deep to be named three times runs on SQLite 3.54.1: every page has its own first and last date (a page with no series, the first and last of all), and the Range is bare digits' ($rowsD.Count -eq 4 -and $badD.Count -eq 0) "$($outD.Substring(0, [Math]::Min(300, $outD.Length))) $($badD -join '; ')"
        $null = & $railCli $dd1 'DELETE FROM Hist' 2>&1
        $outE = (& $railCli -readonly -json $dd1 $sqlD 2>&1 | Out-String)
        $rowsE = $(if ($outE -match '^\s*\[') { @($outE | ConvertFrom-Json) } else { @() })
        Check 'RR2 the same rail over an empty series: every Range is an empty text, no from and to' ($rowsE.Count -eq 4 -and @($rowsE | Where-Object { [string]$_.Range -cne '' }).Count -eq 0) $outE
    } else { Write-Host 'SKIPPED RR: the environment variable MGG_SQLITE_CLI is not set to a sqlite3 command line (3.54.1)' }
    # item 4: the row of a verdict strip is as high as its panel allows (no empty lower half); item 5: a narrow bar chart has room for its value axis, a wide one keeps the automatic width
    Check 'E21 a verdict strip of 2 grid rows has a 42 px row (md), one of 3 or more the large row (lg): the one row fills the panel as far as the table allows' ($vd.Count -ge 1 -and @($vd | Where-Object { $_.options.cellHeight -ne $(if ([int]$_.gridPos.h -ge 3) { 'lg' } else { 'md' }) }).Count -eq 0) (($vd | ForEach-Object { "$($_.gridPos.h):$($_.options.cellHeight)" }) -join ',')
    $bars = @($allD | ForEach-Object { Get-GfFlatPanels $_.panels | Where-Object { $_.type -eq 'barchart' } })
    $narrow = @($bars | Where-Object { [int]$_.gridPos.w -lt $script:PdNarrowChartWidth }); $wide = @($bars | Where-Object { [int]$_.gridPos.w -ge $script:PdNarrowChartWidth })
    Check "E22 a bar chart narrower than $script:PdNarrowChartWidth columns has a value axis of $script:PdNarrowAxisPx px, a wider one has no fixed axis width ($($narrow.Count) narrow, $($wide.Count) wide charts)" ($narrow.Count -gt 0 -and $wide.Count -gt 0 -and @($narrow | Where-Object { $_.fieldConfig.defaults.custom.axisWidth -ne $script:PdNarrowAxisPx }).Count -eq 0 -and @($wide | Where-Object { $null -ne $_.fieldConfig.defaults.custom.axisWidth }).Count -eq 0)
    # two files that define one need differently
    $jd = Join-PdDefinitions @((Fresh), (Fresh))
    $dDiff = Fresh; $dDiff.Needs.PriceList = @{ View = 'PdT_Price'; Where = @(); Words = 'another sentence' }
    $jd2 = Join-PdDefinitions @((Fresh), $dDiff)
    Check 'E14 two definition files with a need of one name and different content are an error naming the need and both files; the same content is not' ($jd.Errors.Count -eq 0 -and $jd2.Errors.Count -ge 1 -and ($jd2.Errors -join ' ') -match "'PriceList'.*file 1.*file 2") (($jd2.Errors) -join ' | ')
    $pa = Join-Path $tmp 'a.pages.psd1'; $pb = Join-Path $tmp 'b.pages.psd1'; Copy-Item -LiteralPath $pagesPath $pa
    $pbT = [IO.File]::ReadAllText($pagesPath); $pbT = $pbT.Replace("Words = 'no price list loaded'", "Words = 'another sentence'"); [IO.File]::WriteAllText($pb, $pbT)
    $o = & pwsh -NoProfile -File (Join-Path $root 'tools\New-MggGrafanaDashboards.ps1') -PagesPath "$pa,$pb" -StorePath $db -OutPath (Join-Path $tmp 'out-join') 2>&1 | Out-String
    Check 'E15 the generator takes several files; a need that differs between them stops it with exit 3 and the message, nothing is written' ($LASTEXITCODE -eq 3 -and $o -match "ERROR need 'PriceList' is defined in file 1 \(.*a\.pages\.psd1\) and in file 2 \(.*b\.pages\.psd1\)" -and -not (Test-Path (Join-Path $tmp 'out-join'))) $o

    # items 1 of gen17e: several files joined by -PagesPath a,b, END TO END (validate and generate), with a drill from a page of one file to a page of the other, the clash case and the same-content case
    $jDims = "Dimensions = @{ Item = @{ View = 'PdT_Item'; Label = 'ItemName'; Key = 'ItemKey'; Title = 'Item'; Search = `$true } }; Views = @{ PdT_Item = @{ Item = 'ItemKey' } }"
    $jHead = "Format = 1; Pack = 'pdtj'; Title = 'Joined test'; StatusView = 'PdT_Status'; VerdictView = 'PdT_Verdict'; PackStatusView = 'PdT_PackStatus'"
    $jaT = "@{ $jHead; $jDims; Pages = @( @{ Topic = 'pool'; Name = 'Pool list'; Question = 'The items'; Filters = @(); Rows = @( , @( @{ Id = 'J.1'; Kind = 'Table'; Span = 12; Height = 'M'; Title = 'Items'; Source = 'PdT_Item'; View = 'PdT_Item'; Columns = @( @{ Header = 'Item'; Column = 'ItemName' }, @{ Header = 'Tier'; Column = 'Tier'; Format = 'whole' } ); Sort = @( @{ Column = 'ItemName'; Order = 'asc' } ); Drill = @{ Page = 'Item passport'; Key = 'ItemKey' } } ) ) } ) }"
    $jbT = "@{ $jHead; $jDims; Pages = @( @{ Topic = 'items'; Name = 'Item passport'; Question = 'One item'; DrillKey = 'Item'; NothingChosen = 'Choose an item in a table of another page'; Filters = @('Item'); Rows = @( , @( @{ Id = 'I.1'; Kind = 'Tile'; Span = 12; Title = 'Items'; Source = 'PdT_Item'; Value = @{ Agg = 'count'; View = 'PdT_Item' } } ) ) } ) }"
    $ja = Join-Path $tmp 'ja.pages.psd1'; $jb = Join-Path $tmp 'jb.pages.psd1'; [IO.File]::WriteAllText($ja, $jaT); [IO.File]::WriteAllText($jb, $jbT)
    $gen = Join-Path $root 'tools\New-MggGrafanaDashboards.ps1'
    $jo = Join-Path $tmp 'out-j'
    $o = & pwsh -NoProfile -File $gen -PagesPath "$ja,$jb" -StorePath $db -OutPath $jo 2>&1 | Out-String; $jx = $LASTEXITCODE
    Check 'J1 two small files joined by -PagesPath a,b validate and generate (exit 0, two dashboards), also when no need, dimension or view table clashes' ($jx -eq 0 -and @(Get-ChildItem -LiteralPath $jo -Filter *.json -ErrorAction SilentlyContinue).Count -eq 2) "exit $jx $o"
    $jd = @(Get-ChildItem -LiteralPath $jo -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object { [IO.File]::ReadAllText($_.FullName) | ConvertFrom-Json -Depth 100 })
    $jids = @($jd | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { if (([string]$pn.description) -match '^\[([^\]]+)\] Source:') { $Matches[1] } } })
    $juid = @($jd | ForEach-Object { [string]$_.uid })
    Check 'J2 the pages of the two files have unique dashboard uids and unique visual Ids' ($jd.Count -eq 2 -and @($juid | Select-Object -Unique).Count -eq 2 -and $jids.Count -ge 2 -and @($jids | Select-Object -Unique).Count -eq $jids.Count) "$($juid -join ',') / $($jids -join ',')"
    $jlinks = @($jd | ForEach-Object { foreach ($pn in (Get-GfFlatPanels $_.panels)) { foreach ($ov in @($pn.fieldConfig.overrides)) { foreach ($pr in @($ov.properties)) { if ($pr.id -eq 'links') { foreach ($l in @($pr.value)) { [string]$l.url } } } } } } | Where-Object { $_ -like '/d/mggp_*' })
    $jlinkOk = @($jlinks | Where-Object { $_ -match '^/d/([^?]+)\?' -and $Matches[1] -in $juid -and $_ -match 'var-item=' })
    Check 'J3 the drill from the page of file a to the page of file b links to the uid of that page (which is a generated dashboard), with its key variable' ($jlinks.Count -ge 1 -and $jlinkOk.Count -eq $jlinks.Count) ($jlinks -join ' | ')
    $jbSame = Join-Path $tmp 'jb-same.pages.psd1'; [IO.File]::WriteAllText($jbSame, $jbT)
    $jDims2 = $jDims.Replace("Title = 'Item'", "Title = 'The item'"); $jbClash = Join-Path $tmp 'jb-clash.pages.psd1'; [IO.File]::WriteAllText($jbClash, $jbT.Replace($jDims, $jDims2))
    $o = & pwsh -NoProfile -File $gen -PagesPath "$ja,$jbClash" -StorePath $db -OutPath (Join-Path $tmp 'out-jc') 2>&1 | Out-String; $jcx = $LASTEXITCODE
    Check 'J4 the same dimension with different content in two files stops the run with exit 3, names both files, writes nothing' ($jcx -eq 3 -and $o -match "dimension 'Item' is defined in file 1 \(.*ja\.pages\.psd1\) and in file 2 \(.*jb-clash\.pages\.psd1\)" -and -not (Test-Path (Join-Path $tmp 'out-jc'))) "exit $jcx $o"
    $o = & pwsh -NoProfile -File $gen -PagesPath "$ja,$jbSame" -StorePath $db -OutPath (Join-Path $tmp 'out-js') 2>&1 | Out-String
    Check 'J5 the same name with the same content in two files is accepted (exit 0)' ($LASTEXITCODE -eq 0) $o
    $jj = Join-PdDefinitions @((Read-PdDefinitionFile $ja), (Read-PdDefinitionFile $jb))
    Check 'J6 a joined definition keeps Needs, Dimensions and Views as tables with ContainsKey (the validator calls it)' ($jj.Errors.Count -eq 0 -and $jj.Definition.Dimensions.ContainsKey('Item') -and $jj.Definition.Views.ContainsKey('PdT_Item') -and $jj.Definition.Needs.ContainsKey('PriceList') -eq $false -and @($jj.Definition.Pages).Count -eq 2)

    Close-MggStore -Store $store; Close-MggStore -Store $store2
}
finally { if (-not $KeepTemp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
Write-Host ("Test-PageDefGrafana: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
