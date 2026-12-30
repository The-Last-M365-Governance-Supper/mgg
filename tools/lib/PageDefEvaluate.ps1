# Evaluator of a page definition: what every visual SHOULD show, computed straight from the definition against a store.
# It reads whole views (SELECT * FROM <view>), and does the filtering, aggregation, grouping and sorting itself, in PowerShell. It shares NO code with a generator
# (no SQL construct, no panel): two independent routes to the same number is the proof the format promises ("every visual is its own test").
# Used by tools\Get-MggPageValues.ps1; dot-source it. Read-only on the store.
#
# Meanings fixed here, because the format leaves them open (each is listed in docs\page-definition.md, section 9):
#   * A condition on an empty (NULL) value is false for eq, ne, gt, ge, lt, le, in; only 'empty' and 'filled' look at emptiness. 'empty' is NULL or ''.
#   * count and distinct of nothing is 0, and a Tile without Empty = 0 then has NO value (a dash); sum, min, max of nothing is no value.
#   * Format 'percent' and every Bar value are rounded DOWN to one decimal (a share that is not full never reads 100). 'date' is yyyy-MM-dd, 'datetime' yyyy-MM-dd HH:mm (UTC text, as stored).
#     'whole' and 'one' are not rounded here: the front end rounds for display, a checker compares with a tolerance.
#   * UnitFrom: the units of the rows that hold a value; more than one distinct unit gives Outcome 'multi-unit' and no value. A Strip joins the units of all its parts.
#   * Sort: empty values count as the smallest value unless EmptyLast; ties keep the order of the view and the table then falls back to its first column, ascending.
#   * A table shows at most RowLimit rows; when it is cut, Cut is true and the house line "Showing the first N of M rows" belongs under it.
#   * A matrix (GroupBy): the subtotal of a group is over ALL its rows in view, not the rows shown; none while a need of the column does not hold, none over two currencies.
#   * A chart of amounts (UnitFrom on a value, Needs on the chart) has no row while a need does not hold (Outcome 'words') or the amounts in view have two currencies ('multi-unit').
#   * Form 'share': percent of a total, rounded down to one decimal; without a Series the total is all the categories, with a Series the category. A total of zero has no shares.
#     With a Series a chart is one row per category and series; a Sort orders the categories by the sum of their series.

function PdeToRows($Objects) { foreach ($o in @($Objects)) { if ($null -eq $o) { continue }; $h = [ordered]@{}; foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = $p.Value }; $h } }
$script:PdeCache = @{}
function Get-PdeView($Store, [string]$View) {
    if (-not $script:PdeCache.ContainsKey($View)) { $script:PdeCache[$View] = @(PdeToRows (Invoke-MggQuery -Store $Store -Sql "SELECT * FROM $View")) }
    $script:PdeCache[$View]
}
function PdeIsNum($v) { $v -is [int] -or $v -is [long] -or $v -is [double] -or $v -is [decimal] -or $v -is [single] -or $v -is [int16] -or $v -is [byte] }
function PdeCompare($a, $b) {
    if ($null -eq $a -and $null -eq $b) { return 0 }
    if ($null -eq $a) { return -1 }
    if ($null -eq $b) { return 1 }
    if ((PdeIsNum $a) -and (PdeIsNum $b)) { return ([double]$a).CompareTo([double]$b) }
    [Math]::Sign([string]::CompareOrdinal([string]$a, [string]$b))
}
function PdeSort($Rows, $Keys) {
    # $Keys: list of @{ Get = scriptblock(row); Order; EmptyLast }; stable (the position in the input is the last key)
    $items = [System.Collections.Generic.List[object]]::new(); $i = 0
    foreach ($r in @($Rows)) { if ($null -eq $r) { continue }; $items.Add([pscustomobject]@{ I = $i++; R = $r }) }
    $cmp = [Comparison[object]] {
        param($x, $y)
        foreach ($k in $Keys) {
            $a = & $k.Get $x.R; $b = & $k.Get $y.R
            if ($k.EmptyLast) { if ($null -eq $a -and $null -ne $b) { return 1 }; if ($null -ne $a -and $null -eq $b) { return -1 } }
            $c = PdeCompare $a $b
            if ($k.Order -eq 'desc') { $c = -$c }
            if ($c -ne 0) { return $c }
        }
        $x.I.CompareTo($y.I)
    }.GetNewClosure()
    $items.Sort($cmp)
    @($items | ForEach-Object { $_.R })
}
function PdeMatchWhere($Row, $W) {
    if ($W.Contains('Any')) { foreach ($a in @($W.Any)) { if (PdeMatchWhere $Row $a) { return $true } }; return $false }
    $v = $Row[[string]$W.Column]
    switch ([string]$W.Op) {
        'empty'  { return ($null -eq $v -or [string]$v -eq '') }
        'filled' { return ($null -ne $v -and [string]$v -ne '') }
    }
    if ($null -eq $v) { return $false }
    if ($W.Op -eq 'in') { foreach ($x in @($W.Value)) { if ((PdeCompare $v $x) -eq 0) { return $true } }; return $false }
    $c = PdeCompare $v $W.Value
    switch ([string]$W.Op) { 'eq' { $c -eq 0 } 'ne' { $c -ne 0 } 'gt' { $c -gt 0 } 'ge' { $c -ge 0 } 'lt' { $c -lt 0 } 'le' { $c -le 0 } }
}
# the page's keys that are strict: the key of a detail page and the selection of a simulation. Nothing chosen there is NOT "everything": no row of a view that the key reaches.
function PdeStrictDims($Page) { @(@($Page.DrillKey, $Page.Selection) | Where-Object { $_ } | ForEach-Object { [string]$_ }) }
# what the filters do to a view: Rows (fixed conditions and filters), FilterRows (the filters alone), Active (a normal filter that reaches the view is chosen), Strict (a strict key reaches the view), StrictAll (and it has nothing chosen)
function Get-PdeScope($Def, $Page, $State, $Store, [string]$View, $Where = @()) {
    $reach = $Def.Views[$View]; $sd = PdeStrictDims $Page
    $active = $false; $strict = $false; $strictAll = $false
    if ($reach) {
        foreach ($dn in @($Page.Filters)) {
            if (-not $reach[[string]$dn]) { continue }
            $has = @($State[[string]$dn] | Where-Object { $null -ne $_ }).Count -gt 0
            if ([string]$dn -in $sd) { $strict = $true; if (-not $has) { $strictAll = $true } } elseif ($has) { $active = $true }
        }
    }
    $filterRows = @(Select-PdeRows $Def $Page $State $Store $View @())
    $rows = @(Select-PdeRows $Def $Page $State $Store $View $Where)
    [pscustomobject]@{ Rows = $rows; FilterRows = $filterRows; Active = $active; Strict = $strict; StrictAll = $strictAll; Guarded = ($active -or $strict -or [bool]($reach -and @($Page.Filters | Where-Object { $reach[[string]$_] }).Count)) }
}
# a Needs entry holds when its view has at least one row (after its own conditions)
function Test-PdeNeed($Def, $Store, [string]$Name) {
    $n = $Def.Needs[$Name]; $rows = @(Get-PdeView $Store ([string]$n.View))
    foreach ($w in @($n.Where | Where-Object { $_ })) { $rows = @($rows | Where-Object { PdeMatchWhere $_ $w }) }
    $rows.Count -gt 0
}
function Get-PdeNeedWords($Def, $Store, $Names) { foreach ($n in @($Names | Where-Object { $_ })) { if (-not (Test-PdeNeed $Def $Store ([string]$n))) { return [string]$Def.Needs[[string]$n].Words } }; $null }
# rows of a view after the fixed conditions and the page's chosen filters (State: dimension -> keys; only the dimensions the page lists count; a strict key with nothing chosen leaves no row)
function Select-PdeRows($Def, $Page, $State, $Store, [string]$View, $Where = @()) {
    $rows = @(Get-PdeView $Store $View)
    $conds = @($Where | Where-Object { $_ })
    $filters = @(); $sd = PdeStrictDims $Page
    foreach ($dn in @($Page.Filters)) {
        $keys = @($State[[string]$dn] | Where-Object { $null -ne $_ })
        if ($keys.Count -eq 0) { if ([string]$dn -in $sd -and $Def.Views[$View] -and $Def.Views[$View][[string]$dn]) { return @() }; continue }
        $reach = $Def.Views[$View]; $col = if ($reach) { $reach[[string]$dn] } else { $null }
        if ($col) { $filters += , @($col, $keys) }
    }
    @($rows | Where-Object {
            $r = $_; $ok = $true
            foreach ($w in $conds) { if (-not (PdeMatchWhere $r $w)) { $ok = $false; break } }
            if ($ok) { foreach ($f in $filters) { $v = $r[$f[0]]; $hit = $false; foreach ($k in $f[1]) { if ($null -ne $v -and [string]$v -ceq [string]$k) { $hit = $true; break } }; if (-not $hit) { $ok = $false; break } } }
            $ok })
}
function PdeFormat($v, $Format, [bool]$Bar = $false) {
    if ($null -eq $v) { return $null }
    if ($Bar -or $Format -eq 'percent') { return [Math]::Floor([double]$v * 10) / 10 }
    switch ([string]$Format) {
        'date' { return ([string]$v).Substring(0, [Math]::Min(10, ([string]$v).Length)) }
        'datetime' { return (([string]$v).Replace('T', ' ')).Substring(0, [Math]::Min(16, ([string]$v).Length)) }
    }
    $v
}
# one aggregate over rows: returns the raw value (no format) or $null
function PdeAggregate([string]$Agg, [string]$Column, $Rows, $Spec = $null) {
    $vals = @(if ($Column) { $Rows | ForEach-Object { $_[$Column] } | Where-Object { $null -ne $_ } })
    $r = switch ($Agg) {
        'count' { $Rows.Count }
        'distinct' { @($vals | ForEach-Object { [string]$_ } | Select-Object -Unique).Count }
        'sum' { if ($vals.Count) { $s = 0.0; foreach ($x in $vals) { $s += [double]$x }; $s } else { $null } }
        'min' { if ($vals.Count) { $m = $vals[0]; foreach ($x in $vals) { if ((PdeCompare $x $m) -lt 0) { $m = $x } }; $m } else { $null } }
        'max' { if ($vals.Count) { $m = $vals[0]; foreach ($x in $vals) { if ((PdeCompare $x $m) -gt 0) { $m = $x } }; $m } else { $null } }
        'value' { if ($Rows.Count) { $Rows[0][$Column] } else { $null } }
    }
    # Empty: count and distinct default to 0, sum, min, max and value to no value (a dash); an explicit Empty (a number, or $null for a dash) wins
    $e = $(if ($Agg -in 'count', 'distinct') { 0 } else { $null })
    if ($Spec -is [System.Collections.IDictionary] -and $Spec.Contains('Empty')) { $e = $Spec.Empty }
    if ($Agg -in 'count', 'distinct') { if ($r -eq 0) { $r = $e } }
    elseif ($null -eq $r) { $r = $e }
    $r
}
# the outcome words: 'nothing-chosen' (a detail page's key), the Needs words ('words': source not collected, not set up, no price list), 'nothing-matches' (a filter that matches nothing), then
# 'multi-unit', 'empty' (no value: a dash) and 'value'. In this order, as the generated panel decides it; the figure is then $null and Words says what is shown.
function Measure-PdeValue($Def, $Page, $State, $Store, $Spec, $Needs = @()) {
    $sc = Get-PdeScope $Def $Page $State $Store ([string]$Spec.View) $Spec.Where
    $rows = $sc.Rows
    $raw = PdeAggregate ([string]$Spec.Agg) ([string]$Spec.Column) $rows $Spec
    $unit = $null; $outcome = $null; $words = $null
    if ($Spec.UnitFrom) {
        $valued = if ($Spec.Agg -in 'count', 'distinct') { $rows } else { @($rows | Where-Object { $null -ne $_[[string]$Spec.Column] }) }
        $units = @($valued | ForEach-Object { $_[[string]$Spec.UnitFrom] } | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
        if ($units.Count -gt 1) { $raw = $null; $outcome = 'multi-unit' } elseif ($units.Count -eq 1) { $unit = $units[0] }
    }
    $nw = Get-PdeNeedWords $Def $Store $Needs
    if ($sc.StrictAll) { $outcome = 'nothing-chosen'; $words = 'nothing chosen'; $raw = $null }
    elseif ($nw) { $outcome = 'words'; $words = $nw; $raw = $null }
    elseif (($sc.Strict -or $sc.Active) -and $sc.FilterRows.Count -eq 0) { $outcome = 'nothing-matches'; $words = 'nothing matches'; $raw = $null }
    if (-not $outcome) { $outcome = if ($null -eq $raw) { 'empty' } else { 'value' } }
    if ($words) { $unit = $null }
    [ordered]@{ Value = (PdeFormat $raw $Spec.Format); Unit = $unit; Outcome = $outcome; Format = [string]$Spec.Format; Words = $words }
}
function PdeStatusRow($Def, $Store, [string]$Topic) { @(Get-PdeView $Store ([string]$Def.StatusView) | Where-Object { $_['Topic'] -ceq $Topic })[0] }
function PdeVerdictRow($Def, $Store, [string]$Key) { @(Get-PdeView $Store ([string]$Def.VerdictView) | Where-Object { $_['Verdict'] -ceq $Key })[0] }

function Get-PdeVisual($Def, $Page, $State, $Store, $X, [int]$RowLimit) {
    $o = [ordered]@{ Id = [string]$X.Id; Kind = [string]$X.Kind }
    switch ([string]$X.Kind) {
        'Verdict' {
            $r = if ($X.Verdict) { PdeVerdictRow $Def $Store ([string]$X.Verdict) } else { PdeStatusRow $Def $Store ([string]$X.Topic) }
            $o.Sentence = $(if ($r) { $r['Sentence'] } else { $null }); $o.State = $(if ($r) { $r['State'] } else { $null }); $o.Size = [string]$X.Size
        }
        'Tile' {
            foreach ($k in (Measure-PdeValue $Def $Page $State $Store $X.Value $X.Needs).GetEnumerator()) { $o[$k.Key] = $k.Value }
            if ($X.StateFrom) { $sr = PdeStatusRow $Def $Store ([string]$X.StateFrom); $o.StateFrom = [string]$X.StateFrom; $o.State = $(if ($sr) { $sr['State'] } else { $null }) }     # a missing topic row: no state, never a default
        }
        'Table' {
            $rows = @(Select-PdeRows $Def $Page $State $Store ([string]$X.View) $X.Where)
            $first = $X.Columns[0]; $firstCol = if ($first.Bar) { if ($first.Bar.Parts) { $first.Bar.Parts[0].Column } else { $first.Bar.Column } } else { $first.Column }
            $keys = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { $c = [string]$s.Column; @{ Get = { param($r) $r[$c] }.GetNewClosure(); Order = [string]$s.Order; EmptyLast = [bool]$s.EmptyLast } })
            $keys += @{ Get = { param($r) $r[$firstCol] }.GetNewClosure(); Order = 'asc'; EmptyLast = $false }
            $sorted = @(PdeSort $rows $keys)
            $shown = @($sorted | Select-Object -First $RowLimit)
            $largest = @{}
            foreach ($c in $X.Columns) { if ($c.Bar -and $c.Bar.Of -eq 'largest') { $largest[[string]$c.Header] = $sorted | ForEach-Object { $r = $_; $t = 0.0; $cols = if ($c.Bar.Parts) { $c.Bar.Parts.Column } else { @($c.Bar.Column) }; foreach ($cc in $cols) { if ($null -ne $r[$cc]) { $t += [double]$r[$cc] } }; $t } | Measure-Object -Maximum | ForEach-Object { $_.Maximum } } }
            $out = foreach ($r in $shown) {
                $cells = [ordered]@{}; $states = [ordered]@{}
                foreach ($c in $X.Columns) {
                    $h = [string]$c.Header
                    if ($c.Bar) {
                        # a bar cannot say words: while a need of its column does not hold it shows nothing
                        $bw = Get-PdeNeedWords $Def $Store $c.Needs
                        if ($c.Bar.Parts) { $cells[$h] = @($c.Bar.Parts | ForEach-Object { if ($bw) { $null } else { $r[[string]$_.Column] } }) } else { $cells[$h] = $(if ($bw) { $null } else { PdeFormat $r[[string]$c.Bar.Column] $null $true }) }
                        if ($c.Bar.StateColumn) { $states[$h] = $r[[string]$c.Bar.StateColumn] }
                    }
                    else {
                        $cw = Get-PdeNeedWords $Def $Store $c.Needs
                        $cells[$h] = $(if ($cw) { $cw } else { PdeFormat $r[[string]$c.Column] $c.Format }); if ($c.StateColumn) { $states[$h] = $r[[string]$c.StateColumn] }
                    }
                }
                [ordered]@{ Cells = $cells; States = $states; SortKey = @($X.Sort | Where-Object { $_ } | ForEach-Object { $r[[string]$_.Column] }) }
            }
            $o.RowCount = $rows.Count; $o.Limit = $RowLimit; $o.Cut = ($rows.Count -gt $RowLimit); $o.Rows = @($out)
            # the line under the table (a note panel): the cut text, or "M rows in all" when the rows are more than the table shows without scrolling
            $o.NoteLine = $null
            if ($rows.Count -gt $RowLimit) { $o.NoteLine = "Showing the first $RowLimit of $($rows.Count) rows" }
            elseif ($rows.Count -gt 0) { $o.NoteLine = "$($rows.Count) rows in all, scroll for the rest" }
            # a totals row: over ALL the rows in view, not the rows shown
            if ($X.Totals) {
                $tot = [ordered]@{}; $firstCol = $true
                foreach ($c in $X.Columns) {
                    if ($c.Bar) { continue }
                    $h = [string]$c.Header; $tt = @($X.Totals | Where-Object { [string]$_.Header -ceq $h })[0]
                    if ($tt) {
                        $tw = Get-PdeNeedWords $Def $Store $tt.Needs
                        if ($tw) { $tot[$h] = $tw }
                        else {
                            $raw = PdeAggregate ([string]$tt.Agg) ([string]$c.Column) $rows @{}
                            if ($tt.UnitFrom) {
                                $us = @($rows | Where-Object { $null -ne $_[[string]$c.Column] } | ForEach-Object { $_[[string]$tt.UnitFrom] } | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
                                if ($us.Count -gt 1) { $raw = $null; $tot[$h] = 'more than one currency' } else { $tot[$h] = @{ Value = (PdeFormat $raw $tt.Format); Unit = $(if ($us.Count) { $us[0] } else { $null }) } }
                            }
                            else { $tot[$h] = PdeFormat $raw $tt.Format }
                        }
                    }
                    elseif ($firstCol) { $tot[$h] = 'Total' }
                    $firstCol = $false
                }
                $o.Totals = $tot
            }
            # a matrix: the subtotal of a column is its aggregate over ALL the rows of the group in view, not only the rows the table shows; the key of a group is the value of its group
            # columns (joined with ' / ' when there are several). No subtotal while a need of the column does not hold, and none over two currencies (an amount, with the table's currency column).
            if ($X.GroupBy) {
                $gcols = @(@($X.GroupBy) | ForEach-Object { $gh0 = [string]$_; [string]@($X.Columns | Where-Object { [string]$_.Header -ceq $gh0 })[0].Column })
                $curCol = $null; foreach ($c in $X.Columns) { if (-not $c.Bar -and [string]$c.Column -match 'currenc') { $curCol = [string]$c.Column; break } }
                $o.Groups = [ordered]@{}; $o.GroupRows = [ordered]@{}
                $byGroup = [ordered]@{}
                foreach ($r in $sorted) { $gk = (@($gcols | ForEach-Object { [string]$r[$_] }) -join ' / '); if (-not $byGroup.Contains($gk)) { $byGroup[$gk] = [System.Collections.Generic.List[object]]::new() }; $byGroup[$gk].Add($r) }
                foreach ($gk in $byGroup.Keys) {
                    $grows = @($byGroup[$gk]); $sub = [ordered]@{}
                    foreach ($c in @($X.Columns | Where-Object { $_.Subtotal })) {
                        $vals = @($grows | ForEach-Object { $_[[string]$c.Column] } | Where-Object { $null -ne $_ })
                        $sv = switch ([string]$c.Subtotal) { 'sum' { if ($vals.Count) { $t0 = 0.0; foreach ($x0 in $vals) { $t0 += [double]$x0 }; $t0 } else { $null } } 'min' { if ($vals.Count) { ($vals | Measure-Object -Minimum).Minimum } } 'max' { if ($vals.Count) { ($vals | Measure-Object -Maximum).Maximum } } 'count' { $grows.Count } }
                        if (Get-PdeNeedWords $Def $Store $c.Needs) { $sv = $null }
                        if ($curCol -and ($c.Money -or (Test-PdAmountName ([string]$c.Column))) -and @($grows | ForEach-Object { $_[$curCol] } | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique).Count -gt 1) { $sv = $null }
                        $sub[[string]$c.Header] = $sv
                    }
                    $o.Groups[$gk] = $sub; $o.GroupRows[$gk] = $grows.Count
                }
            }
            foreach ($c in $X.Columns) { if ($c.Bar -and $c.Bar.Parts -and $c.Bar.SplitAs -ceq 'columns') { $mx = $null; foreach ($r0 in $rows) { foreach ($pt in $c.Bar.Parts) { $v0 = $r0[[string]$pt.Column]; if ($null -ne $v0 -and ($null -eq $mx -or [double]$v0 -gt $mx)) { $mx = [double]$v0 } } }; if (-not $o.Contains('BarMax')) { $o.BarMax = [ordered]@{} }; $o.BarMax[[string]$c.Header] = $mx } }
            if ($largest.Count) { $o.BarLargest = $largest }
        }
        'Chart' {
            $rows = @(Select-PdeRows $Def $Page $State $Store ([string]$X.View) $X.Where)
            $o.Form = [string]$X.Form
            # money and needs: a chart draws nothing while a need does not hold (Outcome 'words') or the amounts in view have more than one currency ('multi-unit'); the line under it says which
            $cw = Get-PdeNeedWords $Def $Store $X.Needs
            $cunits = @(foreach ($v in $X.Values) { if ($v.UnitFrom) { $rows | Where-Object { $null -ne $_[[string]$v.Column] } | ForEach-Object { $_[[string]$v.UnitFrom] } } }) | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique
            $cunits = @($cunits)
            $o.HasUnit = [bool]@($X.Values | Where-Object { $_.UnitFrom }).Count
            $o.Outcome = $(if ($cw) { 'words' } elseif ($cunits.Count -gt 1) { 'multi-unit' } else { 'value' }); $o.Words = $cw
            $o.Unit = $(if (-not $cw -and $cunits.Count -eq 1) { $cunits[0] } else { $null })
            if ($o.Outcome -ne 'value') { $rows = @() }
            $share = ($X.Form -eq 'share')
            if ($X.Form -ne 'line' -and $X.Series) {
                # one row per category and series. A share is the series' part of its category (percent, rounded down to one decimal). Order: the Sort (by the sum of the category's
                # values), then the category, then the series.
                $v = $X.Values[0]; $groups = [ordered]@{}
                foreach ($r in $rows) { $k = [string]$r[[string]$X.Category] + "`u{1}" + [string]$r[[string]$X.Series]; if (-not $groups.Contains($k)) { $groups[$k] = @() }; $groups[$k] += , $r }
                $cells = @(foreach ($g in $groups.Values) { [ordered]@{ Category = $g[0][[string]$X.Category]; Series = $g[0][[string]$X.Series]; Raw = (PdeAggregate ([string]$v.Agg) ([string]$v.Column) $g) } })
                $totals = @{}; foreach ($c in $cells) { if ($null -ne $c.Raw) { $totals[[string]$c.Category] = [double]$totals[[string]$c.Category] + [double]$c.Raw } }
                $pts = @(foreach ($c in $cells) {
                        $t = $totals[[string]$c.Category]
                        $val = $(if ($share) { if ($null -eq $c.Raw -or -not $t) { $null } else { [Math]::Floor(100.0 * [double]$c.Raw / $t * 10) / 10 } } else { PdeFormat $c.Raw $v.Format })
                        [ordered]@{ Category = $c.Category; Series = $c.Series; Value = $val; CategoryTotal = $t } })
                $keys = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { @{ Get = { param($p) $p.CategoryTotal }; Order = [string]$s.Order; EmptyLast = $false } })
                $keys += @{ Get = { param($p) $p.Category }; Order = 'asc'; EmptyLast = $false }, @{ Get = { param($p) $p.Series }; Order = 'asc'; EmptyLast = $false }
                $o.Rows = @(PdeSort $pts $keys)
            }
            elseif ($X.Form -eq 'line') {
                $groups = [ordered]@{}
                foreach ($r in $rows) { $k = [string]$r[[string]$X.Category] + "`u{1}" + $(if ($X.Series) { [string]$r[[string]$X.Series] } else { '' }); if (-not $groups.Contains($k)) { $groups[$k] = @() }; $groups[$k] += , $r }
                $pts = foreach ($g in $groups.Values) {
                    $f = $g[0]
                    foreach ($v in $X.Values) { [ordered]@{ Category = $f[[string]$X.Category]; Series = $(if ($X.Series) { $f[[string]$X.Series] } else { [string]$v.Label }); Value = (PdeFormat (PdeAggregate ([string]$v.Agg) ([string]$v.Column) $g) $v.Format) } }
                }
                $o.Points = @(PdeSort $pts @(@{ Get = { param($p) $p.Category }; Order = 'asc'; EmptyLast = $false }, @{ Get = { param($p) $p.Series }; Order = 'asc'; EmptyLast = $false }))
            }
            else {
                $groups = [ordered]@{}
                foreach ($r in $rows) { $k = [string]$r[[string]$X.Category]; if (-not $groups.Contains($k)) { $groups[$k] = @() }; $groups[$k] += , $r }
                $cats = @(foreach ($g in $groups.Values) {
                    $vals = [ordered]@{}; foreach ($v in $X.Values) { $vals[[string]$v.Label] = $(if ($share) { PdeAggregate ([string]$v.Agg) ([string]$v.Column) $g } else { PdeFormat (PdeAggregate ([string]$v.Agg) ([string]$v.Column) $g) $v.Format }) }
                    [ordered]@{ Category = $g[0][[string]$X.Category]; Values = $vals }
                })
                # a share without a Series: every category's part of all the categories (percent, rounded down to one decimal)
                if ($share) {
                    $lab = [string]$X.Values[0].Label; $all = 0.0; foreach ($c in $cats) { if ($null -ne $c.Values[$lab]) { $all += [double]$c.Values[$lab] } }
                    foreach ($c in $cats) { $c.Values[$lab] = $(if ($null -eq $c.Values[$lab] -or -not $all) { $null } else { [Math]::Floor(100.0 * [double]$c.Values[$lab] / $all * 10) / 10 }) }
                }
                $keys = @(foreach ($s in @($X.Sort | Where-Object { $_ })) { $lab = [string]$s.Value; @{ Get = { param($c) $c.Values[$lab] }.GetNewClosure(); Order = [string]$s.Order; EmptyLast = $false } })
                $keys += @{ Get = { param($c) $c.Category }; Order = 'asc'; EmptyLast = $false }
                $o.Rows = @(PdeSort $cats $keys)
            }
        }
        'Strip' {
            $parts = foreach ($pt in $X.Parts) { $rows = @(Select-PdeRows $Def $Page $State $Store ([string]$pt.View) $pt.Where); @{ Part = $pt; Rows = $rows } }
            $stripWords = Get-PdeNeedWords $Def $Store $X.Needs
            $units = @($parts | ForEach-Object { $p = $_.Part; if ($p.UnitFrom) { $_.Rows | Where-Object { $null -ne $_[[string]$p.Column] } | ForEach-Object { $_[[string]$p.UnitFrom] } } } | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
            if ($stripWords) { $units = @() }
            $multi = $units.Count -gt 1
            $o.Parts = @($parts | ForEach-Object { $q = $_.Part; $d1 = [ordered]@{ Label = [string]$q.Label; Role = [string]$q.Role; Value = $(if ($multi -or $stripWords) { $null } else { PdeFormat (PdeAggregate ([string]$q.Agg) ([string]$q.Column) $_.Rows $q) $q.Format }) }; if ($q.Contains('Within')) { $d1.Within = [string]$q.Within }; $d1 })
            # a part Within another is an "of which": it never adds to the total, and it is never larger than its parent
            $total = $null; foreach ($pp in $o.Parts) { if (-not $pp.Contains('Within') -and $null -ne $pp.Value) { $total = [double]$total + [double]$pp.Value } }
            foreach ($pp in @($o.Parts | Where-Object { $_.Contains('Within') })) {
                $par = @($o.Parts | Where-Object { $_.Label -ceq $pp.Within })
                if ($par.Count -ne 1) { throw "page '$($Page.Name)' visual '$($X.Id)': part '$($pp.Label)' is Within '$($pp.Within)', which is no part of the strip" }
                if ($null -ne $pp.Value -and $null -ne $par[0].Value -and [double]$pp.Value -gt [double]$par[0].Value) { throw "page '$($Page.Name)' visual '$($X.Id)': part '$($pp.Label)' ($($pp.Value)) is larger than its parent '$($pp.Within)' ($($par[0].Value))" }
            }
            $o.Total = $total
            $o.Unit = $(if ($units.Count -eq 1) { $units[0] } else { $null }); $o.Outcome = $(if ($stripWords) { 'words' } elseif ($multi) { 'multi-unit' } else { 'value' }); $o.Words = $stripWords
        }
        'Banner' { $o.Text = [string]$X.Text; $o.State = [string]$X.State }
        default { $o.Text = [string]$X.Text }
    }
    if ($X.Source) { $o.Source = @($X.Source | ForEach-Object { [string]$_ }) }
    if ($X.Contains('Note')) { $o.Note = [string]$X.Note }
    elseif ($X.NoteFrom) { $nr = PdeStatusRow $Def $Store ([string]$X.NoteFrom); $o.Note = $(if ($nr) { $nr['Note'] } else { $null }) }
    elseif ($X.NoteColumn) {
        $nrows = @(Get-PdeView $Store ([string]$X.NoteColumn.View))
        if ($nrows.Count -gt 1) { throw "page '$($Page.Name)' visual '$($X.Id)': NoteColumn reads '$($X.NoteColumn.View)', which must be a single-row view and has $($nrows.Count) rows" }
        $o.Note = $(if ($nrows.Count) { $nrows[0][[string]$X.NoteColumn.Column] } else { $null })
    }
    $o
}

function Get-PdeValues($Def, $Store, $State = @{}, [string]$Page = '', [string]$VisualId = '', [int]$RowLimit = 50) {
    $script:PdeCache = @{}
    $st = @{}; foreach ($k in @($State.Keys)) { $st[[string]$k] = @(@($State[$k]) | ForEach-Object { [string]$_ }) }
    $pages = foreach ($p in @($Def.Pages)) {
        if ($Page -and $p.Name -cne $Page -and $p.Topic -cne $Page) { continue }
        if ($p.Simulation -and -not $p.Selection) { continue }
        $vis = foreach ($row in @($p.Rows)) { foreach ($x in @($row)) { if (-not $VisualId -or $x.Id -ceq $VisualId) { Get-PdeVisual $Def $p $st $Store $x $RowLimit } } }
        [ordered]@{ Name = [string]$p.Name; Topic = $p.Topic; Filters = @($p.Filters); Visuals = @($vis) }
    }
    $rail = foreach ($p in @($Def.Pages | Where-Object { -not $_.Hidden })) {
        $s = if ($p.Topic) { PdeStatusRow $Def $Store ([string]$p.Topic) } else { $null }
        [ordered]@{ Name = [string]$p.Name; Topic = $p.Topic; Sentence = $(if ($s) { $s['Sentence'] } else { $p.RailHint }); State = $(if ($s) { $s['State'] } else { $null }) }
    }
    $ps = @(Get-PdeView $Store ([string]$Def.PackStatusView))[0]
    [ordered]@{ Pack = [string]$Def.Pack; FilterState = $st; RowLimit = $RowLimit; Head = [ordered]@{ DataAsOfSentence = $ps['DataAsOfSentence']; MoneyNote = $ps['MoneyNote'] }; Rail = @($rail); Pages = @($pages) }
}
