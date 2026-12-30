<#
.SYNOPSIS
Writes the "not collected" guard into the stat, gauge and bar gauge panels of the hand-made dashboards (reports\<pack>\grafana\*.json) of the given packs. Idempotent: a guarded panel is left as it is.

.DESCRIPTION
A tile that counts rows of a view shows 0 (often green) when the feed behind the view was never read, because an empty view is correct. The engine says what a view rests on in the kept table
Mgg_ViewBasis (one row per view: Basis complete / partial / not collected). This tool wraps the query of every stat, gauge and bar gauge panel that reads a view with such a row (rule and text:
tools\lib\TileGuard.ps1): not collected gives NULL in every column, partial keeps the figure except a 0, which becomes the text "Partly collected"; complete is the figure as it was.
It also sets the panel's value mappings (null and "Partly collected" in the neutral colour "text") and, where the query always returns one row, the no-value text "Not collected".
The Home_PackAction tiles of home-overview.json are rewritten by their own shape (no COALESCE; "Not collected in full"); a tile that already has that shape (LEFT JOIN Home_PackAction AS h ON h.Pack = '<pack>') is left as it is.

The files are written in the layout they have (indent unit, line ends, final newline; tools\lib\JsonLayout.ps1). Nothing is run against a tenant; the store is only copied and read, and only a demo store is accepted: the gate (Test-ExamStoreGate, the engine's demo marker) refuses any other before the store is opened, because the variable options of a dashboard are rows of the store and an error text of a query can carry them.

.PARAMETER Database  a store with every report pack installed (a demo store from tools\New-MggDemoStore.ps1): the catalogue of views, Mgg_ViewBasis, and the variable options
.PARAMETER Packs     default apps, licences, sites, retention, groups, copilot, home
.PARAMETER Apply     write the files (without it: only the list)
.PARAMETER ListPath  writes the list (panel, shape, how, views) as tab separated text
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Database,
    [string[]]$Packs = @('apps', 'licences', 'sites', 'retention', 'groups', 'copilot', 'home'),
    [switch]$Apply,
    [string]$ListPath,
    [string]$Root = (Split-Path $PSScriptRoot -Parent),
    [string]$DriverPath = (Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib') 'sqlite')
)
if ($PSVersionTable.PSVersion -lt [version]'7.4') { [Console]::Error.WriteLine('MGG needs PowerShell 7.4 or later; this is PowerShell ' + $PSVersionTable.PSVersion.ToString() + ' (' + $PSVersionTable.PSEdition + '). Start it with pwsh, not powershell.exe. The portable zip build of PowerShell 7 works without administrator rights (learn.microsoft.com, "Installing PowerShell on Windows"). Exit code 7.'); exit 7 }
Import-Module (Join-Path $PSScriptRoot '..\src\lib\Mgg.Runtime.psm1') -DisableNameChecking
Use-MggUtf8Console
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\GrafanaInterpolation.ps1')
. (Join-Path $PSScriptRoot 'lib\ViewMentions.ps1')
. (Join-Path $PSScriptRoot 'lib\JsonLayout.ps1')
. (Join-Path $PSScriptRoot 'lib\TileGuard.ps1')
. (Join-Path $PSScriptRoot 'lib\AssistantExam.ps1')
Import-Module (Join-Path $Root 'src\lib\Mgg.Store.psm1') -DisableNameChecking
# the privacy gate, before the store is opened: demo stores only (a refusal throws)
$gateCfg = @{ database = $Database; paths = @{ driver = $DriverPath } }; $gateSc = Resolve-MggStoreConfig -Config $gateCfg -ConfigDir (Split-Path -Parent $Database) -RepoDir $Root; Use-MggStoreProvider -StoreConfig $gateSc
$gate = Test-ExamStoreGate -StoreConfig $gateSc -DbPath $Database -Config $gateCfg -RealStoreSwitch $false
if (-not ($gate.Allowed -and $gate.Demo)) { throw $gate.Message }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-guard-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory -Path $tmp | Out-Null
$copy = Join-Path $tmp 'store.db'; Copy-Item -LiteralPath $Database -Destination $copy
foreach ($ext in '-wal', '-shm') { if (Test-Path -LiteralPath ($Database + $ext)) { Copy-Item -LiteralPath ($Database + $ext) -Destination ($copy + $ext) } }
$store = Open-MggStore -Path $copy -DriverPath $DriverPath
$list = [System.Collections.Generic.List[object]]::new()
try {
    $catalogue = @(Invoke-MggQuery -Store $store -Sql "SELECT name FROM sqlite_master WHERE type = 'view'" | ForEach-Object { [string]$_.name })
    $withBasis = @(Invoke-MggQuery -Store $store -Sql 'SELECT "View" AS v FROM Mgg_ViewBasis' | ForEach-Object { [string]$_.v })
    if ($withBasis.Count -lt 100) { throw "Mgg_ViewBasis has only $($withBasis.Count) rows: use a store with every report pack installed and its kept tables built" }
    $now = [DateTimeOffset]::UtcNow; $to = $now.ToUnixTimeMilliseconds(); $from = $now.AddDays(-30).ToUnixTimeMilliseconds()
    function J([string]$Text) { ,(ConvertFrom-MggJsonText -AsHashtable -Text $Text) }
    function Get-Panels($Arr, $Out) { foreach ($p in $Arr) { if ($null -eq $p) { continue }; $Out.Add($p); if ($p['panels']) { Get-Panels $p['panels'] $Out } } }
    function Set-Mappings($Panel, [bool]$Stat, [bool]$Always, [string]$NcText = $script:NcText) {
        # the panel's value mappings as an ARRAY (several files keep a single mapping as an object): the partial text in the neutral colour first (stat), then the old ones;
        # the null mapping that is there says "Not collected" where the query always returns a row (so a NULL is the guard), and is added where there is none
        $fc = $Panel['fieldConfig']; if ($null -eq $fc) { $fc = J '{}'; $Panel['fieldConfig'] = $fc }
        $d = $fc['defaults']; if ($null -eq $d) { $d = J '{}'; $fc['defaults'] = $d }
        $old = $d['mappings']; $keep = [System.Collections.Generic.List[object]]::new()
        if ($old -is [System.Collections.IList]) { foreach ($o in $old) { $keep.Add($o) } } elseif ($null -ne $old) { $keep.Add($old) }
        $hasNull = $false
        foreach ($k in $keep) { if ([string]$k['type'] -eq 'special' -and ([string]$k['options']['match']) -like 'null*') { $hasNull = $true; if ($Always) { $k['options']['result']['text'] = $NcText } } }
        $arr = [System.Collections.ArrayList]::new()
        if ($Stat) { [void]$arr.Add((J ('{"type":"value","options":{"' + $script:MggPartialText + '":{"text":"' + $script:MggPartialText + '","color":"text"}}}'))) }
        if (-not $hasNull) { [void]$arr.Add((J ('{"type":"special","options":{"match":"null+nan","result":{"text":"' + $NcText + '","color":"text"}}}'))) }
        foreach ($k in $keep) { [void]$arr.Add($k) }
        $d['mappings'] = $arr
        ,$d
    }
    $script:NcText = $MggNotCollectedText

    foreach ($pack in $Packs) {
        foreach ($f in @(Get-ChildItem -Path (Join-Path $Root "reports\$pack\grafana\*.json") | Sort-Object Name)) {
            $raw = [IO.File]::ReadAllText($f.FullName); $lay = Get-MggJsonLayout $raw
            $node = ConvertFrom-MggJsonText -AsHashtable -Text $raw; $dash = ConvertFrom-MggJsonText -Text $raw
            $runRows = { param($sql) @(Invoke-MggQuery -Store $store -Sql $sql) }
            $sts = @(Get-GfStates $dash $runRows @{} $from $to); $all = @($sts | Where-Object { $_.Name -eq 'all' } | Select-Object -First 1); if (-not $all.Count) { $all = @($sts | Where-Object { $_.Name -eq 'one' } | Select-Object -First 1) }; $all = $all[0]
            $changed = 0
            $plist = [System.Collections.Generic.List[object]]::new(); Get-Panels $node['panels'] $plist
            foreach ($p in $plist) {
                $type = [string]$p['type']; if ($type -notin $MggTileTypes) { continue }
                $title = [string]$p['title']; $t = $p['targets'][0]; $sql = [string]$t['rawQueryText']
                $row = [ordered]@{ Pack = $pack; File = $f.Name; Type = $type; Title = $title; Views = ''; Shape = ''; How = ''; Note = '' }
                $key = Get-MggTileAllowKey $f.Name $title
                if ($sql.Contains($MggGuardMark) -or $sql -match "LEFT JOIN Home_PackAction AS h ON h\.Pack = '\w+'") { $row.Shape = 'guarded'; $row.How = 'already'; $list.Add([pscustomobject]$row); continue }
                $bv = @(Get-MggBasisViews -Sql $sql -Catalogue $catalogue -WithBasis $withBasis)
                $row.Views = $bv -join ','
                if ($sql -match 'FROM Home_PackAction WHERE Pack = ''(\w+)''') {
                    # home overview: the tiles of one pack, no COALESCE; the pack's own state from the kept tables
                    $pk = $Matches[1]
                    $isTop = $sql -match 'TopRule'
                    $col = [regex]::Match($sql, 'SELECT\s+COALESCE\(\(SELECT\s+(?<e>.+?)\s+FROM Home_PackAction').Groups['e'].Value
                    $alias = [regex]::Match($sql, 'AS "([^"]+)"\s*$').Groups[1].Value
                    $k = "(SELECT (SELECT MAX(CASE WHEN Role = 'main' THEN Collected END) FROM Mgg_PackFreshnessKept WHERE Pack = '$pk') AS Main, (SELECT COUNT(*) FROM Mgg_RuleStateKept WHERE Pack = '$pk' AND State = 'Not collected') AS Nc) AS k LEFT JOIN Home_PackAction AS h ON h.Pack = '$pk'"
                    if ($isTop) {
                        $new = "SELECT CASE WHEN k.Main = 'none' THEN NULL WHEN h.TopRule IS NULL AND (k.Main = 'partial' OR k.Nc > 0) THEN NULL WHEN h.TopRule IS NULL THEN 'nothing open' ELSE COALESCE(COALESCE(h.TopRuleTitle, h.TopRule) || ' (' || h.TopRuleCount || ')', 'nothing open') END AS `"$alias`" FROM $k"
                        $row.Shape = 'home pack tile, top rule'
                    } else {
                        $c = [regex]::Match($sql, 'SELECT\s+COALESCE\(\(SELECT\s+(\w+)\s+FROM').Groups[1].Value
                        $new = "SELECT CASE WHEN k.Main = 'none' THEN NULL WHEN (k.Main = 'partial' OR k.Nc > 0) AND COALESCE(h.$c, 0) = 0 THEN NULL ELSE COALESCE(h.$c, 0) END AS `"$alias`" FROM $k"
                        $row.Shape = 'home pack tile, count'
                    }
                    $row.How = 'mechanical (own shape)'
                    $t['rawQueryText'] = $new; $t['queryText'] = $new
                    $d = Set-Mappings $p $false $true 'Not collected in full'; $d['noValue'] = 'Not collected in full'
                    $changed++; $list.Add([pscustomobject]$row); continue
                }
                if (-not $bv.Count) { $row.Shape = 'no basis view'; $row.How = 'left'; $row.Note = 'reads no view that has a row in Mgg_ViewBasis (freshness, setup, status, history of a kept table)'; $list.Add([pscustomobject]$row); continue }
                if ($MggTileAllow.Contains($key)) { $row.Shape = 'true zero'; $row.How = 'left'; $row.Note = [string]$MggTileAllow[$key]; $list.Add([pscustomobject]$row); continue }
                $skip = Get-MggTileSkipReason $sql $bv
                if ($skip) { $row.Shape = 'no figure or status view'; $row.How = 'left'; $row.Note = $skip; $list.Add([pscustomobject]$row); continue }
                $row.Shape = if ($sql -match '(?i)^\s*WITH\b') { 'CTE then select' } elseif ($sql -match '(?i)^\s*SELECT \* FROM \(') { 'wrapped select (filter or look-up)' } else { 'single select' }
                if ($type -ne 'stat') {
                    $gcols = @(Get-MggGuardColumns -Store $store -Sql (Expand-GfQuery $sql $all.Values $from $to))
                    $new = New-MggGuardedRankedList -Sql $sql -Views $bv -Columns $gcols
                    if (-not $new) { $row.How = 'BY HAND'; $row.Note = 'gauge: not a known ranked-list shape'; $list.Add([pscustomobject]$row); continue }
                    $row.Shape = 'ranked list with a placeholder row'
                    $t['rawQueryText'] = $new; $t['queryText'] = $new
                    $d = Set-Mappings $p $false $true $script:NcText; $d['noValue'] = 'Not collected'; $row.Note = 'noValue set; not collected = no row, partial = no placeholder'
                    $row.How = 'mechanical'; $changed++; $list.Add([pscustomobject]$row); continue
                }
                $exp = Expand-GfQuery $sql $all.Values $from $to
                try { $cols = @(Get-MggGuardColumns -Store $store -Sql $exp) } catch { $row.How = 'BY HAND'; $row.Note = 'columns not found: ' + $_.Exception.Message; $list.Add([pscustomobject]$row); continue }
                if (-not $cols.Count -or @($cols | Select-Object -Unique).Count -ne $cols.Count) { $row.How = 'BY HAND'; $row.Note = 'no or duplicate column names: ' + ($cols -join ','); $list.Add([pscustomobject]$row); continue }
                if ($type -ne 'stat' -and $sql -match '(?i)\bORDER BY\b') { $row.How = 'BY HAND'; $row.Note = 'gauge with ORDER BY: the order must survive the wrapper'; $list.Add([pscustomobject]$row); continue }
                $new = New-MggGuardedQuery -Sql $sql -Columns $cols -Views $bv -Type $type
                $t['rawQueryText'] = $new; $t['queryText'] = $new
                $always = ($sql -notmatch 'mgg-nomatch') -and ($sql -notmatch '(?i)\bLIMIT\b') -and ($sql -notmatch '(?i)\bWHERE EXISTS\b') -and ($sql -notmatch '(?i)\bNOT IN \(\$') -and ($sql -match '(?i)\b(COUNT|SUM|MAX|MIN|AVG)\(')
                $d = Set-Mappings $p ($type -eq 'stat') $always $script:NcText
                if ($always) { $d['noValue'] = 'Not collected'; $row.Note = 'noValue set' } else { $row.Note = 'noValue kept (' + [string]$d['noValue'] + '): no row can mean a filter or look-up that matches nothing' }
                $row.How = 'mechanical'; $changed++; $list.Add([pscustomobject]$row)
            }
            if ($changed -and $Apply) {
                $text = ConvertTo-MggJsonText $node $lay.Unit $lay.Nl; if ($lay.FinalNl) { $text += $lay.Nl }
                [IO.File]::WriteAllText($f.FullName, $text, [Text.UTF8Encoding]::new($false))
            }
        }
    }
}
finally { Close-MggStore -Store $store; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
if ($ListPath) { $list | ForEach-Object { ($_.Pack, $_.File, $_.Type, $_.Title, $_.Shape, $_.How, $_.Views, $_.Note) -join "`t" } | Set-Content -LiteralPath $ListPath -Encoding UTF8 }
$list | Group-Object Pack, How | ForEach-Object { '{0}: {1}' -f $_.Name, $_.Count }
$list | Where-Object How -eq 'BY HAND' | ForEach-Object { 'BY HAND  {0} / {1}: {2}' -f $_.File, $_.Title, $_.Note }
