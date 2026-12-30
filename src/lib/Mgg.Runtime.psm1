# Mgg.Runtime.psm1 - what MGG needs from the PowerShell it runs in, in ONE place.
#   * Assert-MggPowerShell: the start-up check every entry point calls first (runner, console, report installer, export/import/notify, the tools). The minimum is
#     MinimumPowerShell in src\lib\Mgg.Version.psd1 (the one number; README, docs and the inlined start-up check of each entry script are tested against it).
#   * ConvertFrom-MggJsonText: JSON to hashtables/objects with dates kept as the strings they are, on every supported version. pwsh 7.5 has ConvertFrom-Json -DateKind String;
#     pwsh 7.4 has no such switch and turns "2026-01-01T00:00:00Z" into [datetime] (and the text into the local time zone's rendering), which is not allowed here.
# No state. No network. Reads only the psd1 next to it.

function Get-MggMinimumPowerShell {
    $d = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Mgg.Version.psd1')
    [version][string]$d.MinimumPowerShell
}

function Test-MggPowerShellVersion {
    # Pure. -Version is what is running, -Edition its PSEdition. Returns @{ Ok; Message } (Message is empty when Ok).
    [CmdletBinding()]
    param([Parameter(Mandatory)][version]$Version, [string]$Edition = 'Core', [version]$Minimum = (Get-MggMinimumPowerShell))
    $how = 'Install PowerShell 7 (the MSI or the portable zip build from Microsoft: learn.microsoft.com, "Installing PowerShell on Windows"; the zip needs no administrator rights) and start MGG with pwsh, not powershell.exe.'
    if ($Edition -ne 'Core') { return [pscustomobject]@{ Ok = $false; Message = "MGG needs PowerShell $Minimum or later (pwsh); this is Windows PowerShell $Version. $how" } }
    if ($Version -lt $Minimum) { return [pscustomobject]@{ Ok = $false; Message = "MGG needs PowerShell $Minimum or later; this is PowerShell $Version. $how" } }
    [pscustomobject]@{ Ok = $true; Message = '' }
}

function Assert-MggPowerShell {
    # The start-up check. Throws one clear sentence when the running PowerShell is too old (the caller's script then ends with an error and a non-zero exit code).
    [CmdletBinding()]
    param()
    $r = Test-MggPowerShellVersion -Version $PSVersionTable.PSVersion -Edition $PSVersionTable.PSEdition
    if (-not $r.Ok) { throw $r.Message }
}

function ConvertTo-MggThumbprint {
    # THE ONE place that cleans a certificate thumbprint typed or pasted by a person: white space and the invisible direction and zero-width marks that a copy from the
    # Windows certificate dialog or a web page brings along (U+200B-200F, U+202A-202E, U+2060-2064, U+2066-206F, U+FEFF, U+061C) are removed, the rest is upper-cased.
    # It does not check the length or the characters: callers say what they need. Used by the runner (Http), Exchange (Exo), Seal, the console and the tools.
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if (-not $Text) { return '' }
    ([regex]::Replace($Text, '[\s\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFEFF\u061C]', '')).ToUpperInvariant()
}

function Resolve-MggConfigPath {
    # A path from the config: absolute stays, a relative one is taken from the folder of the config file (as every other path of the config is), never from the working directory.
    # With no base folder the path is returned as it is. Empty in, empty out.
    [CmdletBinding()]
    param([AllowNull()][AllowEmptyString()][string]$Path, [string]$BaseDir)
    if (-not $Path) { return $Path }
    if ([IO.Path]::IsPathRooted($Path) -or -not $BaseDir) { return $Path }
    [IO.Path]::GetFullPath([IO.Path]::Combine($BaseDir, $Path))
}
function Protect-MggJsonStrings {
    # Path (2) of ConvertFrom-MggJsonText, step 1: a scanner over the TOKENS of the JSON text. Every string token (a value or a key) gets the mark as its first character, so that no
    # parser can take it for a date. Outside strings: comments are dropped and a comma before ] or } is dropped (the reader has always tolerated both). Escapes inside a string are
    # copied as they are (a backslash and the character after it are never examined, so \" does not end a string). Returns the protected text.
    param([string]$Text, [char]$Mark)
    $sb = [System.Text.StringBuilder]::new($Text.Length + 64)
    $n = $Text.Length; $i = 0
    while ($i -lt $n) {
        $c = $Text[$i]
        if ($c -eq '"') {
            [void]$sb.Append('"').Append($Mark); $i++
            while ($i -lt $n) {
                $d = $Text[$i]
                if ($d -eq '\') { [void]$sb.Append($d); $i++; if ($i -lt $n) { [void]$sb.Append($Text[$i]); $i++ }; continue }
                if ($d -eq '"') { break }
                [void]$sb.Append($d); $i++
            }
            [void]$sb.Append('"'); $i++
            continue
        }
        if ($c -eq '/' -and ($i + 1) -lt $n -and $Text[$i + 1] -eq '/') { while ($i -lt $n -and $Text[$i] -ne "`n") { $i++ }; continue }
        if ($c -eq '/' -and ($i + 1) -lt $n -and $Text[$i + 1] -eq '*') { $e = $Text.IndexOf('*/', $i + 2, [StringComparison]::Ordinal); if ($e -lt 0) { throw 'JSON text: a comment is not closed' }; $i = $e + 2; continue }
        if ($c -eq ']' -or $c -eq '}') {
            $k = $sb.Length - 1
            while ($k -ge 0 -and [char]::IsWhiteSpace($sb[$k])) { $k-- }
            if ($k -ge 0 -and $sb[$k] -eq ',') { [void]$sb.Remove($k, 1) }
        }
        [void]$sb.Append($c); $i++
    }
    $sb.ToString()
}

function Restore-MggJsonStrings {
    # Step 3: walk the parsed result and take the mark off every string, every key included.
    param($Value, [string]$Mark)
    if ($Value -is [string]) { if ($Value.StartsWith($Mark, [StringComparison]::Ordinal)) { return $Value.Substring($Mark.Length) }; return $Value }
    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($k in @($Value.Keys)) {
            $v = Restore-MggJsonStrings $Value[$k] $Mark
            $nk = if ($k -is [string] -and $k.StartsWith($Mark, [StringComparison]::Ordinal)) { $k.Substring($Mark.Length) } else { $k }
            if ($nk -ne $k) { $Value.Remove($k) }
            $Value[$nk] = $v
        }
        return $Value
    }
    if ($Value -is [System.Management.Automation.PSCustomObject]) {
        $o = [ordered]@{}
        foreach ($p in $Value.PSObject.Properties) {
            $nk = if ($p.Name.StartsWith($Mark, [StringComparison]::Ordinal)) { $p.Name.Substring($Mark.Length) } else { $p.Name }
            $o[$nk] = Restore-MggJsonStrings $p.Value $Mark
        }
        return [pscustomobject]$o
    }
    if ($Value -is [array]) {
        $a = [object[]]::new($Value.Length)
        for ($i = 0; $i -lt $Value.Length; $i++) { $a[$i] = Restore-MggJsonStrings $Value[$i] $Mark }
        return , $a
    }
    $Value
}

function ConvertFrom-MggJsonText {
    # ConvertFrom-Json [-AsHashtable] -Depth 100 with every string kept as a string, whatever it looks like (no [datetime], no zone conversion). Needs nothing but PowerShell's own cmdlets:
    #   (1) when the cmdlet has the -DateKind parameter (asked of the cmdlet, never of a version number): the cmdlet with -DateKind String.
    #   (2) otherwise: Protect-MggJsonStrings (a mark in front of every string token), the plain cmdlet, Restore-MggJsonStrings (the mark off again). The mark is one private-use character
    #       that does not occur anywhere in the text; if the text uses the first candidates, the next one is taken.
    # -ForceFallback: path (2) on any version (tests). Both paths give the same result.
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)][AllowEmptyString()][string]$Text, [switch]$AsHashtable, [int]$Depth = 100, [switch]$ForceFallback)
    process {
        $a = @{ Depth = $Depth }; if ($AsHashtable) { $a['AsHashtable'] = $true }
        if (-not $ForceFallback -and (Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
            $a['DateKind'] = 'String'
            return ($Text | ConvertFrom-Json @a)
        }
        $mark = $null
        foreach ($code in 0xE000..0xE0FF) { $ch = [string][char]$code; if (-not $Text.Contains($ch)) { $mark = $ch; break } }
        if (-not $mark) { throw 'JSON text: every private-use mark character occurs in the text' }
        $protected = Protect-MggJsonStrings $Text ([char]$mark)
        $protected | ConvertFrom-Json @a | ForEach-Object { Restore-MggJsonStrings $_ $mark }
    }
}

# ---- console output in UTF-8
# A console on a legacy code page (ibm850, cp437, ...) prints a path with Cyrillic or Chinese letters as "????", and a copied "Next:" command is then broken. Every entry script calls
# Use-MggUtf8Console right after the version check: [Console]::OutputEncoding and $OutputEncoding (pipes to native programs) become UTF-8 without BOM, for the life of the process. The previous values are
# kept and put back by Restore-MggConsoleEncoding, which also runs when the PowerShell process exits (the console's code page belongs to the console, not to the process: without the restore the
# parent console would stay on 65001). Never throws: with no console (redirected output, a service, a test harness) the console setter is refused and only what can be set is set.
# Log files are not affected: they are written with an explicit UTF-8 (no BOM) encoder, not with the console encoding.
$script:EncodingSaved = $null
function Use-MggUtf8Console {
    [CmdletBinding()]
    param()
    if ($null -ne $script:EncodingSaved) { return }
    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $saved = @{ Console = $null; Pipe = $null }
    try { $saved.Console = [Console]::OutputEncoding } catch { }
    try { $saved.Pipe = $global:OutputEncoding } catch { }
    $script:EncodingSaved = $saved
    try { if ($null -ne $saved.Console -and $saved.Console.CodePage -ne 65001) { [Console]::OutputEncoding = $utf8 } } catch { }
    try { $global:OutputEncoding = $utf8 } catch { }
    try { $null = Register-EngineEvent -SourceIdentifier PowerShell.Exiting -SupportEvent -Action { Restore-MggConsoleEncoding } } catch { }
}

function Restore-MggConsoleEncoding {
    [CmdletBinding()]
    param()
    $saved = $script:EncodingSaved
    if ($null -eq $saved) { return }
    $script:EncodingSaved = $null
    try { if ($null -ne $saved.Console -and [Console]::OutputEncoding.CodePage -ne $saved.Console.CodePage) { [Console]::OutputEncoding = $saved.Console } } catch { }
    try { if ($null -ne $saved.Pipe) { $global:OutputEncoding = $saved.Pipe } } catch { }
}

Export-ModuleMember -Function 'ConvertTo-MggThumbprint', 'Resolve-MggConfigPath', 'Get-MggMinimumPowerShell', 'Test-MggPowerShellVersion', 'Assert-MggPowerShell', 'ConvertFrom-MggJsonText', 'Protect-MggJsonStrings', 'Restore-MggJsonStrings', 'Use-MggUtf8Console', 'Restore-MggConsoleEncoding'
