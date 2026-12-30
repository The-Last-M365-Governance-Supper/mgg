# JSON re-serialiser that keeps the house layout of the dashboard files (indent unit of the file, "key": value, [] and {} for empty, CRLF/LF and final newline of the file).
# It writes what ConvertFrom-MggJsonText -AsHashtable gives (ordered hashtables, arrays, strings, long, double, bool, null): no assembly type is named here (Test-PowerShellVersion V4).
# Strings are escaped as the files have them: quote, backslash and control characters only; every other character (<, >, &, ', non-ASCII) stays as it is.
function ConvertTo-MggJsonString([string]$S) {
    $sb = [System.Text.StringBuilder]::new(); [void]$sb.Append('"')
    foreach ($c in $S.ToCharArray()) {
        switch ($c) {
            '"' { [void]$sb.Append('\"') }
            '\' { [void]$sb.Append('\\') }
            "`b" { [void]$sb.Append('\b') }
            "`f" { [void]$sb.Append('\f') }
            "`n" { [void]$sb.Append('\n') }
            "`r" { [void]$sb.Append('\r') }
            "`t" { [void]$sb.Append('\t') }
            default { if ([int]$c -lt 32) { [void]$sb.Append('\u').Append(([int]$c).ToString('x4')) } else { [void]$sb.Append($c) } }
        }
    }
    [void]$sb.Append('"'); $sb.ToString()
}
function ConvertTo-MggJsonText {
    param([Parameter(Mandatory)][AllowNull()]$Node, [string]$Unit = '  ', [string]$Nl = "`r`n")
    $sb = [System.Text.StringBuilder]::new()
    $w = $null
    $w = {
        param($n, $depth)
        if ($null -eq $n) { [void]$sb.Append('null') }
        elseif ($n -is [string]) { [void]$sb.Append((ConvertTo-MggJsonString $n)) }
        elseif ($n -is [bool]) { [void]$sb.Append($(if ($n) { 'true' } else { 'false' })) }
        elseif ($n -is [System.Collections.IDictionary]) {
            if ($n.Count -eq 0) { [void]$sb.Append('{}'); return }
            [void]$sb.Append('{').Append($Nl); $i = 0
            foreach ($k in @($n.Keys)) {
                [void]$sb.Append($Unit * ($depth + 1)).Append((ConvertTo-MggJsonString ([string]$k))).Append(': ')
                & $w $n[$k] ($depth + 1)
                $i++; if ($i -lt $n.Count) { [void]$sb.Append(',') }; [void]$sb.Append($Nl)
            }
            [void]$sb.Append($Unit * $depth).Append('}')
        }
        elseif ($n -is [System.Collections.IList]) {
            if ($n.Count -eq 0) { [void]$sb.Append('[]'); return }
            [void]$sb.Append('[').Append($Nl); $i = 0
            foreach ($e in $n) { [void]$sb.Append($Unit * ($depth + 1)); & $w $e ($depth + 1); $i++; if ($i -lt $n.Count) { [void]$sb.Append(',') }; [void]$sb.Append($Nl) }
            [void]$sb.Append($Unit * $depth).Append(']')
        }
        elseif ($n -is [double] -or $n -is [float] -or $n -is [decimal]) { $d = ([double]$n).ToString('R', [Globalization.CultureInfo]::InvariantCulture); if ($d -notmatch '[.E]') { $d += '.0' }; [void]$sb.Append($d) }   # a number written with a point stays a number with a point (7.0)
        else { [void]$sb.Append([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $n)) }
    }
    & $w $Node 0
    $sb.ToString()
}
function Get-MggJsonLayout {
    param([string]$Raw)
    $nl = if ($Raw.Contains("`r`n")) { "`r`n" } else { "`n" }
    $m = [regex]::Match($Raw, '(?m)^( +)\S'); $unit = if ($m.Success) { $m.Groups[1].Value } else { '  ' }
    @{ Nl = $nl; Unit = $unit; FinalNl = ($Raw.EndsWith("`n")) }
}