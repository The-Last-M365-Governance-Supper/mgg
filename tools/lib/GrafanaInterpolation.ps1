<#
Grafana variable interpolation as Grafana really does it, shared by tools\Test-MggDashboardQueries.ps1 and every tests\Test-*Dashboards.ps1.
Dot-source it. No state, no module.

THE RULE FOR "ALL" (documented in grafana\README.md and docs\dashboard-writing.md):
  An includeAll variable has EITHER no allValue (Grafana expands All to every option value and applies the format, so Col IN (${v:sqlstring}) is right)
  OR, where All must mean "no filter" whatever the size of the option list, allValue exactly  '*'  (WITH the quotes) and every use of the variable is
        ('*' IN (${v:sqlstring}) OR Col IN (${v:sqlstring}))
  Grafana inserts a custom allValue RAW: no format, no quoting. So the quotes have to be part of the allValue; then the text reads ('*' IN ('*') OR Col IN ('*')).
  An allValue is never used in a title, a link or a text: those places do not use such variables (checked by Test-GfDashboardRules).

Facts this file models (Grafana documented behaviour):
  * custom allValue, All selected: inserted as-is, for every format.
  * no custom allValue, All selected: every option value, formatted by the format option.
  * :sqlstring of NO value (a variable whose query returned nothing) is the empty text ''; otherwise it single-quotes every value (a quote inside is doubled) and joins with commas;  :raw does nothing (values joined with commas);  :csv joins with commas.
  * no format: one value as it is; several values as {a,b}.
#>

function New-GfAll([string]$AllValue, [string[]]$Options = @()) {
    # the state "All selected": AllValue is $null when the variable has no custom allValue (then Options are expanded and formatted)
    [pscustomobject]@{ GfAll = $true; AllValue = $(if ([string]::IsNullOrEmpty($AllValue)) { $null } else { $AllValue }); Options = @($Options) }
}

function Format-GfValues([string[]]$Values, [string]$Format) {
    $v = @($Values)
    switch ($Format) {
        'sqlstring' { if ($v.Count -eq 0) { return "''" }; return (($v | ForEach-Object { "'" + ([string]$_).Replace("'", "''") + "'" }) -join ',') }
        'raw' { return ($v -join ',') }
        'csv' { return ($v -join ',') }
        '' { if ($v.Count -eq 1) { return [string]$v[0] } else { return '{' + ($v -join ',') + '}' } }
        default { throw "interpolation format ':$Format' is not modelled; do not use it in SQL" }
    }
}

# Expands ${name}, ${name:format} and $name for the variables in -Values (hashtable name -> string[] concrete selection, or New-GfAll).
# $__from / $__to are replaced by the epoch milliseconds given. A variable that is not in -Values is left as it is (the caller checks for leftovers).
function Expand-GfQuery([string]$Query, $Values, $From = $null, $To = $null) {
    $sub = {
        param($name, $fmt)
        if (-not $Values.ContainsKey($name)) { return $null }
        $val = $Values[$name]
        if ($val -is [pscustomobject] -and $val.GfAll) {
            if ($null -ne $val.AllValue) { return [string]$val.AllValue }        # custom all value: RAW, whatever the format
            return (Format-GfValues $val.Options $fmt)
        }
        Format-GfValues @($val) $fmt
    }
    $q = [regex]::Replace($Query, '\$\{(\w+)(?::(\w+))?\}', { param($m) $r = & $sub $m.Groups[1].Value $m.Groups[2].Value; if ($null -eq $r) { $m.Value } else { $r } })
    $q = [regex]::Replace($q, '\$(\w+)\b', { param($m) if ($m.Groups[1].Value -like '__*') { return $m.Value }; $r = & $sub $m.Groups[1].Value ''; if ($null -eq $r) { $m.Value } else { $r } })
    if ($null -ne $From) { $q = $q.Replace('$__from', "$From") }; if ($null -ne $To) { $q = $q.Replace('$__to', "$To") }; $q
}

function Get-GfFlatPanels($Panels) { foreach ($p in @($Panels)) { $p; if ($p.panels) { Get-GfFlatPanels $p.panels } } }

# What the data source plugin fixes about the JSON of a target (frser-sqlite-datasource): types, not content. Returns a list of problems (empty = fine).
function Test-GfTargetSchema($Target) {
    $bad = [System.Collections.Generic.List[string]]::new()
    $props = @($Target.PSObject.Properties.Name)
    foreach ($s in 'queryText', 'rawQueryText', 'queryType') { if ($props -contains $s -and $null -ne $Target.$s -and $Target.$s -isnot [string]) { $bad.Add("$s is not a string") } }
    if ($props -contains 'queryType' -and [string]$Target.queryType -notin 'table', 'time series') { $bad.Add("queryType '$($Target.queryType)' is not table or time series") }
    if ($props -contains 'timeColumns') {
        $tc = $Target.timeColumns
        if ($tc -is [string] -or $null -eq $tc -or ($tc -isnot [System.Collections.IEnumerable])) { $bad.Add('timeColumns is not an array') }
        else { foreach ($e in @($tc)) { if ($e -isnot [string]) { $bad.Add('timeColumns holds a non-string') } } }
    }
    if ($props -contains 'rawQueryText' -and $props -contains 'queryText' -and [string]$Target.rawQueryText -cne [string]$Target.queryText) { $bad.Add('queryText differs from rawQueryText') }
    @($bad)
}

# Static rules for the use of variables in one dashboard (parsed JSON). Returns problems. This is what catches the old pattern (allValue * with :sqlstring) before any query runs.
function Test-GfDashboardRules($Dashboard) {
    $bad = [System.Collections.Generic.List[string]]::new()
    $vars = @($Dashboard.templating.list)
    $texts = [System.Collections.Generic.List[object]]::new()
    foreach ($v in $vars) { if ($v.query -is [string]) { $texts.Add([pscustomobject]@{ Where = "variable $($v.name)"; Sql = [string]$v.query }) } }
    foreach ($p in @(Get-GfFlatPanels $Dashboard.panels)) { foreach ($t in @($p.targets)) { if ($t -and $t.rawQueryText) { $texts.Add([pscustomobject]@{ Where = "panel '$($p.title)'"; Sql = [string]$t.rawQueryText }) } } }
    # a variable that does not exist (or does not exist YET, for a variable query) is not substituted by Grafana: the text reaches SQLite with ${name:sqlstring} in it
    $known = @(); $order = @{}; foreach ($v in $vars) { $order[[string]$v.name] = $true }
    foreach ($v in $vars) {
        if ($v.query -is [string]) { foreach ($m in [regex]::Matches([string]$v.query, '\$\{(\w+)(?::\w+)?\}')) { $r = $m.Groups[1].Value; if ($r -notlike '__*' -and $r -notin $known) { $bad.Add("variable $($v.name): uses `${$r} which is not defined before it") } } }
        $known += [string]$v.name
    }
    foreach ($t in $texts) { if ($t.Where -like 'panel*') { foreach ($m in [regex]::Matches($t.Sql, '\$\{(\w+)(?::\w+)?\}')) { $r = $m.Groups[1].Value; if ($r -notlike '__*' -and -not $order.ContainsKey($r)) { $bad.Add("$($t.Where): uses `${$r} which the dashboard does not define") } } } }
    foreach ($v in $vars) {
        $n = [string]$v.name
        if ($v.allValue -and -not $v.includeAll) { $bad.Add("variable ${n}: allValue without includeAll") }
        if ($v.allValue -and [string]$v.allValue -cne "'*'") { $bad.Add("variable ${n}: allValue is [$($v.allValue)], Grafana inserts it raw, so it must be exactly '*' (with the quotes)") }
        if ($v.allValue) {
            foreach ($t in $texts) {
                foreach ($m in [regex]::Matches($t.Sql, '\$\{' + [regex]::Escape($n) + '(?::(\w+))?\}|\$' + [regex]::Escape($n) + '\b')) {
                    if ($m.Groups[1].Value -ne 'sqlstring') { $bad.Add("$($t.Where): variable $n (custom allValue) used with format [$($m.Groups[1].Value)]; only :sqlstring is allowed") }
                }
                $uses = [regex]::Matches($t.Sql, '\$\{' + [regex]::Escape($n) + ':sqlstring\}').Count
                $guards = [regex]::Matches($t.Sql, "'\*' IN \(\`$\{" + [regex]::Escape($n) + ':sqlstring\}\)').Count
                if ($uses -gt 0 -and $guards -eq 0) { $bad.Add("$($t.Where): variable $n has allValue '*' but the query has no ('*' IN (`${$n`:sqlstring}) OR ...) guard") }
            }
        }
        else {
            foreach ($t in $texts) { if ($t.Sql -match "'\*' IN \(\`$\{" + [regex]::Escape($n) + ':sqlstring\}\)') { $bad.Add("$($t.Where): guard '*' IN for variable $n which has no allValue '*'") } }
        }
    }
    foreach ($p in @(Get-GfFlatPanels $Dashboard.panels)) {
        foreach ($t in @($p.targets)) { if ($t) { foreach ($s in @(Test-GfTargetSchema $t)) { if ($s) { $bad.Add("panel '$($p.title)': target $s") } } } }
    }
    @($bad)
}

# The variable states to run every panel under. -RunQuery { param($sql) ... } returns the rows (objects) of a query variable's query; the option is the column
# __value, else the first column. -Text gives values for text boxes (else the saved one). Returns objects { Name; Values (hashtable) }.
# States: default (the saved selection), all (every includeAll variable on All), one (first option everywhere), pair (first two options of every multi variable),
# and for every includeAll variable v: "v=All" (v on All, the others on one value) and "v=one" (v on one value, the others on All).
function Get-GfStates($Dashboard, [scriptblock]$RunQuery, $Text = @{}, [long]$From = 0, [long]$To = 4102444800000) {
    $vars = @($Dashboard.templating.list | Where-Object { $_.type -in 'query', 'custom', 'textbox' })
    $incl = @($vars | Where-Object { $_.includeAll } | ForEach-Object { [string]$_.name })
    $plans = [System.Collections.Generic.List[object]]::new()
    $plans.Add(@{ Name = 'default'; Pick = { param($n) 'default' } })
    $plans.Add(@{ Name = 'one'; Pick = { param($n) 'one' } })
    if ($incl.Count -gt 0) { $plans.Add(@{ Name = 'all'; Pick = { param($n) if ($n -in $incl) { 'all' } else { 'one' } }.GetNewClosure() }) }
    if (@($vars | Where-Object { $_.multi }).Count -gt 0) { $plans.Add(@{ Name = 'pair'; Pick = { param($n) 'pair' } }) }
    foreach ($iv in $incl) {
        $plans.Add(@{ Name = "$iv=All"; Pick = { param($n) if ($n -eq $iv) { 'all' } else { 'one' } }.GetNewClosure() })
        if ($incl.Count -gt 1) { $plans.Add(@{ Name = "$iv=one"; Pick = { param($n) if ($n -eq $iv) { 'one' } elseif ($n -in $incl) { 'all' } else { 'one' } }.GetNewClosure() }) }
    }
    foreach ($pl in $plans) {
        $vals = @{}
        foreach ($v in @($Dashboard.templating.list)) {
            $n = [string]$v.name
            if ($v.type -eq 'datasource' -or $v.type -notin 'query', 'custom', 'textbox') { continue }
            $cur = @($v.current.value | Where-Object { $null -ne $_ })
            if ($v.type -eq 'textbox') { $vals[$n] = @($(if ($Text.ContainsKey($n)) { [string]$Text[$n] } elseif ($cur.Count) { [string]$cur[0] } else { [string]$v.query })); continue }
            if ($v.type -eq 'custom') { $opts = @(([string]$v.query -split ',') | ForEach-Object { ($_ -split ' : ')[-1].Trim() } | Where-Object { $_ }) }
            else {
                $rows = @(& $RunQuery (Expand-GfQuery ([string]$v.query) $vals $From $To))
                $col = if ($rows.Count -gt 0) { if ($rows[0].PSObject.Properties['__value']) { '__value' } else { @($rows[0].PSObject.Properties)[0].Name } } else { 'x' }
                $opts = @($rows | ForEach-Object { [string]$_.$col } | Where-Object { $_ -ne '' })
            }
            $pick = & $pl.Pick $n
            $isAll = ($cur.Count -gt 0 -and $cur[0] -eq '$__all')
            if ($pick -eq 'default' -and $cur.Count -gt 0 -and -not $isAll -and $cur[0] -ne '') { $vals[$n] = @($cur | ForEach-Object { [string]$_ }) }
            elseif (($pick -eq 'all' -or ($pick -eq 'default' -and $isAll)) -and $v.includeAll) { $vals[$n] = New-GfAll ([string]$v.allValue) $opts }
            elseif ($pick -eq 'pair' -and $v.multi) { $vals[$n] = @($opts | Select-Object -First 2) }
            elseif ($v.includeAll -and $pick -eq 'default') { $vals[$n] = New-GfAll ([string]$v.allValue) $opts }
            else { $vals[$n] = @($opts | Select-Object -First 1) }
        }
        [pscustomobject]@{ Name = $pl.Name; Values = $vals }
    }
}

# Runs every panel query of one dashboard under every state. -Run { param($sql, $type) } returns @{ Ok; Rows; Error }. Returns one record per (panel target, state);
# identical SQL text is run once. Record: Panel, State, Sql, Ok, Rows, Error.
function Invoke-GfDashboardStates($Dashboard, [scriptblock]$RunQuery, [scriptblock]$Run, $Text = @{}, [long]$From = 0, [long]$To = 4102444800000) {
    $cache = @{}
    foreach ($st in @(Get-GfStates $Dashboard $RunQuery $Text $From $To)) {
        foreach ($p in @(Get-GfFlatPanels $Dashboard.panels)) {
            foreach ($t in @($p.targets)) {
                if (-not $t -or -not $t.rawQueryText) { continue }
                $sql = Expand-GfQuery ([string]$t.rawQueryText) $st.Values $From $To
                $type = if ($t.queryType) { [string]$t.queryType } else { 'table' }
                if ($sql -match '\$\{|\$\w') { [pscustomobject]@{ Panel = [string]$p.title; State = $st.Name; Sql = $sql; Ok = $false; Rows = 0; Error = 'variable not substituted' }; continue }
                $key = "$type|$sql"
                if (-not $cache.ContainsKey($key)) { $cache[$key] = & $Run $sql $type @($t.timeColumns) }
                $r = $cache[$key]
                [pscustomobject]@{ Panel = [string]$p.title; State = $st.Name; Sql = $sql; Ok = [bool]$r.Ok; Rows = $r.Rows; Error = [string]$r.Error; Cursors = $r.Cursors }
            }
        }
    }
}
