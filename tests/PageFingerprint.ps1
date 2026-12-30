# PageFingerprint.ps1 - worker of tests\Test-PlainFiguresHold.ps1 (a helper, not a suite: it is run as a child process, one store at a time).
# Runs every visual of the given dashboards on ONE store and writes what each shows (row count, a hash of all rows, the first value, the title with its hidden variables resolved) as JSON.
# The store is either -Db as it is (read only), or a copy of -Base in which -Feed is made never attempted or failed (Set-MggDemoFeedState) and the kept results of -Rebuild are rebuilt.
# Variable values are those of the FULL store (-Base), for the generated pages every filter on All (the first key offered when the page asks for a choice), for other dashboards the state "all" else "default"
# of tools\lib\GrafanaInterpolation.ps1 (Get-GfStates). The same values are used on every store, so a difference is the store's.
# Reads only a demo store (invented data, the marker is checked before anything is opened for writing). Writes -Out and, with -Feed, a temporary copy that it removes.
param(
    [Parameter(Mandatory)][string]$Base,
    [Parameter(Mandatory)][string]$Out,
    [string]$StorePath,
    [string]$Feed,
    [ValidateSet('NeverAttempted', 'Failed', 'None')][string]$State = 'None',
    [Parameter(Mandatory)][string]$Dashboards,        # paths of dashboard JSON files, joined with |
    [string]$Rebuild = '',                             # reports whose kept results are rebuilt after the feed is changed, joined with ,
    [string]$DriverPath,
    [string]$Work                                       # folder for the temporary copy
)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path $root 'lib\sqlite' }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\DemoCore.ps1')
. (Join-Path $root 'tools\lib\GrafanaInterpolation.ps1')
. (Join-Path $PSScriptRoot 'PageFigures.ps1')
$tmp = $null
if ($Feed) {
    if (-not $Work) { $Work = [IO.Path]::GetTempPath() }
    $tmp = Join-Path $Work ('fp-' + [guid]::NewGuid().ToString('N').Substring(0, 10) + '.db')
    Copy-Item -LiteralPath $Base -Destination $tmp -Force
    $s0 = Open-MggStore -Path $tmp -DriverPath $DriverPath
    try {
        $null = Set-MggDemoFeedState -Store $s0 -Feed $Feed -State $State
        foreach ($r in @($Rebuild -split ',' | Where-Object { $_ })) { $null = Update-MggKeptResults -Store $s0 -Report $r -Force }
    } finally { Close-MggStore -Store $s0 }
    $StorePath = $tmp
}
if (-not $StorePath) { $StorePath = $Base }
$bst = Open-MggStore -Path $Base -DriverPath $DriverPath -ReadOnly
$st = Open-MggStore -Path $StorePath -DriverPath $DriverPath -ReadOnly
$res = [System.Collections.Generic.List[object]]::new()
$To = 4102444800000
try {
    foreach ($file in @($Dashboards -split '\|' | Where-Object { $_ })) {
        $d = [IO.File]::ReadAllText($file) | ConvertFrom-Json -Depth 100
        $dash = [IO.Path]::GetFileNameWithoutExtension($file)
        $panels = @(Get-GfFlatPanels $d.panels)
        # a generated dashboard carries the tag mgg-generated; a planted one only has panels with "[id] Source:" descriptions. A generated page with no visual (a placeholder) is generated all the same: its rail is not a visual.
        $generated = (@($d.tags) -contains 'mgg-generated') -or (@($panels | Where-Object { [string]$_.description -match '^\[[^\]]+\] Source:' }).Count -gt 0)
        $vals = @{}
        if ($generated) {
            $vals = Get-PfValues $d $bst
        } else {
            $runBase = { param($sql) @(Invoke-MggQuery -Store $bst -Sql $sql) }
            $gs = @(Get-GfStates $d $runBase @{} 0 $To)
            $pick = @($gs | Where-Object { $_.Name -eq 'all' })[0]; if (-not $pick) { $pick = @($gs | Where-Object { $_.Name -eq 'default' })[0] }
            if ($pick) { $vals = $pick.Values }
        }
        $resolve = { param($text)
            foreach ($m in [regex]::Matches([string]$text, '\$\{([A-Za-z0-9_]+)\}')) {
                $v = @($d.templating.list | Where-Object { $_.name -eq $m.Groups[1].Value })[0]
                $r = if ($v -and $v.query) { try { @(Invoke-MggQuery -Store $st -Sql ([string]$v.query)) } catch { @() } } else { @() }
                $text = ([string]$text).Replace($m.Value, $(if ($r.Count) { [string]$r[0].__text } else { '' }))
            }
            [string]$text }
        $seen = @{}; $lastT = $null; $nth = @{}
        foreach ($pn in $panels) {
            $dsc = [string]$pn.description
            if ($generated) {
                if ($dsc -eq 'mgg-table-note' -and $lastT) { $dsc = '[' + $lastT + '] words of the basis' }
                if ($dsc -match '^\[([^\]]+)\] words of the basis') {
                    $wid = $Matches[1]; $wt = $null
                    try { $q = Expand-GfQuery ([string]$pn.targets[0].rawQueryText) $vals 0 $To; $wr = @(Invoke-MggQuery -Store $st -Sql $q); if ($wr.Count) { $wt = [string](@($wr[0].PSObject.Properties)[0].Value) } } catch { }
                    foreach ($rr in $res) { if ($rr.Dash -eq $dash -and $rr.Id -eq $wid) { $rr.WordsText = $wt } }
                    continue
                }
                if ($dsc -notmatch '^\[([^\]]+)\] Source:') { continue }
                $id = $Matches[1]
            } else {
                if ($pn.type -notin 'stat', 'table', 'barchart', 'timeseries', 'gauge', 'bargauge') { continue }
                $id = ''
            }
            $t = @($pn.targets)[0]; if (-not $t -or -not $t.rawQueryText) { continue }
            if ([string]$t.rawQueryText -match 'AS "Note"\s*$' -or $pn.type -eq 'text') { continue }
            $ptype = [string]$pn.type; if ($ptype -in 'gauge', 'bargauge') { $ptype = 'stat' }
            $title = & $resolve $pn.title
            $nthKey = "$title|$ptype"; if ($nth.ContainsKey($nthKey)) { $nth[$nthKey]++ } else { $nth[$nthKey] = 1 }
            if ($generated) { $key = "$id|$ptype"; if ($seen.ContainsKey($key)) { continue }; $seen[$key] = 1 }
            $err = ''; $rows = @()
            try { $q = Expand-GfQuery ([string]$t.rawQueryText) $vals 0 $To; $rows = @(Invoke-MggQuery -Store $st -Sql $q) } catch { $err = $_.Exception.Message }
            $txt = ($rows | ForEach-Object { ($_.PSObject.Properties | ForEach-Object { [string]$_.Value }) -join '|' }) -join "`n"
            $sha = [BitConverter]::ToString([Security.Cryptography.SHA1]::HashData([Text.Encoding]::UTF8.GetBytes($txt))).Replace('-', '').Substring(0, 12)
            $val = $null
            if ($rows.Count) { $p0 = @($rows[0].PSObject.Properties)[0]; $val = $(if ($rows[0].PSObject.Properties['Value']) { [string]$rows[0].PSObject.Properties['Value'].Value } else { [string]$p0.Value }) }
            # a hand-made tile with no value says its words through the panel (the mapping of null, else the no-value text): that is what the reader sees
            if (-not $generated -and $ptype -eq 'stat' -and [string]::IsNullOrEmpty([string]$val)) {
                $w = ''; foreach ($m in @($pn.fieldConfig.defaults.mappings)) { if ($m.type -eq 'special' -and [string]$m.options.match -match 'null' -and $m.options.result.text) { $w = [string]$m.options.result.text } }
                if (-not $w) { $w = [string]$pn.fieldConfig.defaults.noValue }
                if ($w -match '[A-Za-z]{3}') { $val = $w }
            }
            if ($ptype -eq 'table') { $lastT = $id }
            $res.Add([pscustomobject]@{ Uid = [string]$d.uid; Dash = $dash; Id = $id; Type = $ptype; Nth = $nth[$nthKey]; Title = $title; Rows = $rows.Count; Hash = $sha; Value = $val; WordsText = $null; Err = $err })
        }
    }
} finally { Close-MggStore -Store $st; Close-MggStore -Store $bst }
$res | ConvertTo-Json -Depth 4 -AsArray | Set-Content -LiteralPath $Out -Encoding utf8
if ($tmp) { foreach ($x in '', '-wal', '-shm') { Remove-Item -LiteralPath "$tmp$x" -Force -ErrorAction SilentlyContinue } }
"$($res.Count) visuals -> $Out"
