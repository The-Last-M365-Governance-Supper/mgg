# The named filter states every generator's tests use (tests\pagedef-states.psd1), resolved against a definition and a store.
# A resolver reads whole views (SELECT * FROM <view>) and sorts in PowerShell; it uses no SQL of a generator. Dot-source; needs an open store (Mgg.Store).
#   Get-PdStateOptions -Store -Def -Dimension  -> the options of a dimension in its own order: label (empty label = key), then key, ordinal
#   Resolve-PdStates   -Store -Def -StatesFile -> per page, per state name: a hashtable dimension -> keys, or $null when the state does not apply to that page
function Get-PdStateOptions($Store, $Def, [string]$Dimension, $WithinKeys = $null) {
    $d = $Def.Dimensions[$Dimension]
    $rows = @(Invoke-MggQuery -Store $Store -Sql "SELECT * FROM $($d.View)")
    $seen = @{}; $opts = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $rows) {
        $k = $r.($d.Key); if ($null -eq $k) { continue }
        if ($d.Within -and $null -ne $WithinKeys) { $pk = $r.($Def.Dimensions[[string]$d.Within].Key); if ([string]$pk -cnotin @($WithinKeys | ForEach-Object { [string]$_ })) { continue } }
        $key = [string]$k; if ($seen.ContainsKey($key)) { continue }; $seen[$key] = 1
        $lab = $r.($d.Label); if ($null -eq $lab) { $lab = $key }
        $opts.Add([pscustomobject]@{ Key = $key; Label = [string]$lab })
    }
    $arr = $opts.ToArray()
    [Array]::Sort($arr, [Comparison[object]] { param($a, $b) $c = [string]::CompareOrdinal($a.Label, $b.Label); if ($c -ne 0) { $c } else { [string]::CompareOrdinal($a.Key, $b.Key) } })
    $arr
}
function Resolve-PdStates($Store, $Def, $StatesFile) {
    $out = [ordered]@{}
    foreach ($p in @($Def.Pages)) {
        if ($p.Simulation -and -not $p.Selection) { continue }
        $per = [ordered]@{}; $f = @($p.Filters)
        foreach ($s in @($StatesFile.States)) {
            $st = $null; $note = $null
            switch ([string]$s.Pick) {
                '' { $st = @{} }
                'FirstKey' { if ($f.Count) { $o = @(Get-PdStateOptions $Store $Def ([string]$f[0])); if ($o.Count) { $st = @{ ([string]$f[0]) = @($o[0].Key) }; $note = "$($f[0]) = $($o[0].Key) ($($o[0].Label))" } } }
                'NoMatch' { if ($f.Count) { $st = @{ ([string]$f[0]) = @([string]$StatesFile.NoMatchKey) }; $note = "$($f[0]) = $($StatesFile.NoMatchKey)" } }
                'ParentAndChild' {
                    $child = @($f | Where-Object { $Def.Dimensions[[string]$_].Within })[0]
                    if ($child) {
                        $parent = [string]$Def.Dimensions[[string]$child].Within
                        foreach ($po in @(Get-PdStateOptions $Store $Def $parent)) {
                            $co = @(Get-PdStateOptions $Store $Def ([string]$child) @($po.Key))
                            if ($co.Count) { $st = @{ $parent = @($po.Key); ([string]$child) = @($co[0].Key) }; $note = "$parent = $($po.Key), $child = $($co[0].Key)"; break }
                        }
                    }
                }
                default { throw "unknown Pick '$($s.Pick)' in the states file" }
            }
            $per[[string]$s.Name] = @{ State = $st; Note = $note }
        }
        $out[[string]$p.Name] = $per
    }
    $out
}
