<#
.SYNOPSIS  The machine-name and user-name checks of Test-Demo and Test-DemoMachineFacts match a name as a whole token: a name inside an ordinary word is no leak, a real leak is still found.
READS:  tests\NameToken.ps1. WRITES: nothing. No store, no network. Exit code = number of failed checks. Plain pwsh, no Pester.
#>
[CmdletBinding()]
param()
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'NameToken.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$n = 'tsrea'      # five letters, sits inside "lastEventsRead" (the tester's case: a short machine name that is part of an ordinary word)
foreach ($t in 'lastEventsRead', 'LASTEVENTSREAD', 'Streaming', 'x2tsrea9', 'tsreading', 'xtsrea') {
    Check "N1 '$t' holds the name only inside a longer word: no hit" (-not (Test-NameToken $t $n))
}
foreach ($t in 'tsrea', 'TSREA', 'C:\Users\tsrea\mgg.db', '\\tsrea\share', '\\TSREA.corp.local\c$', 'tsrea$', 'tsrea.', 'host=tsrea;', "'tsrea'", '"tsrea"', 'tsrea-01', 'tsrea_x', 'on tsrea today', '(tsrea)', 'a/tsrea/b', 'tsrea:443', "line`ntsrea`nline") {
    Check "N2 '$t' is a real leak: hit" (Test-NameToken $t $n)
}
Check 'N3 a regex character in the name is taken literally' ((Test-NameToken 'a.b' 'a.b') -and -not (Test-NameToken 'axb' 'a.b'))
Check 'N3 empty text or empty name: no hit' (-not (Test-NameToken '' $n) -and -not (Test-NameToken 'x' ''))
Check 'N3 a letter with an accent next to the name is a longer word: no hit' (-not (Test-NameToken 'tsreaé' $n) -and -not (Test-NameToken 'étsrea' $n))

# bytes: the same rule for the raw scan of a store file (UTF-8 and UTF-16LE)
function Find-Bytes([byte[]]$Hay, [byte[]]$Pat) { for ($i = 0; $i -le $Hay.Length - $Pat.Length; $i++) { $ok = $true; for ($k = 0; $k -lt $Pat.Length; $k++) { if ($Hay[$i + $k] -ne $Pat[$k]) { $ok = $false; break } }; if ($ok) { return $i } }; -1 }
function Scan([string]$Text, [Text.Encoding]$Enc, [int]$Unit) { $h = $Enc.GetBytes($Text); $p = $Enc.GetBytes($n); $i = Find-Bytes $h $p; ($i -ge 0 -and (Test-NameTokenAtByte $h $i $p.Length $Unit)) }
Check 'B1 UTF-8: inside a word (lastEventsRead) is no hit; alone, with a backslash, a $ or a quote it is a hit' ((-not (Scan 'lastEventsRead' ([Text.Encoding]::UTF8) 1)) -and (Scan 'x tsrea y' ([Text.Encoding]::UTF8) 1) -and (Scan 'C:\Users\tsrea\x' ([Text.Encoding]::UTF8) 1) -and (Scan 'tsrea$' ([Text.Encoding]::UTF8) 1) -and (Scan '"tsrea"' ([Text.Encoding]::UTF8) 1) -and (Scan 'tsrea' ([Text.Encoding]::UTF8) 1))
Check 'B1 UTF-16LE: inside a word is no hit; alone, with a backslash or a $ it is a hit' ((-not (Scan 'lastEventsRead' ([Text.Encoding]::Unicode) 2)) -and (Scan 'x tsrea y' ([Text.Encoding]::Unicode) 2) -and (Scan '\\tsrea\share' ([Text.Encoding]::Unicode) 2) -and (Scan 'tsrea$' ([Text.Encoding]::Unicode) 2) -and (Scan 'tsrea' ([Text.Encoding]::Unicode) 2))

Write-Host ''
Write-Host "Test-NameToken: $script:pass passed, $script:fail failed"
exit $script:fail
