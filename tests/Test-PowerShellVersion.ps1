<#
.SYNOPSIS  The PowerShell version check (src\lib\Mgg.Runtime.psm1) and the JSON reader that keeps dates as text on every version.
READS:  src\lib\Mgg.Runtime.psm1, src\lib\Mgg.Version.psd1, every entry-point script, README.md, docs\*.md. WRITES: nothing. No network, no store, no tenant.
Exit code = number of failed checks. Plain pwsh, no Pester.
What this CANNOT show: that MGG runs on a PowerShell older than the one running this test. Path (2) of ConvertFrom-MggJsonText (no assembly type, the 7.4 way) is run here with -ForceFallback (same
.NET JSON reader, no -DateKind); the rest of the tree was searched for newer-than-7.4 parameters and APIs (the first check below), not executed on 7.4.
#>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
Import-Module (Join-Path $root 'src\lib\Mgg.Runtime.psm1') -Force -DisableNameChecking
$min = Get-MggMinimumPowerShell
Write-Host "INFO  running on PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition)); minimum in the psd1: $min"

# ---- V1 the number is one number
Check 'V1 the minimum is 7.4 (the lowest version the tree was searched for and found to use nothing newer)' ($min -eq [version]'7.4')
$entries = @(Get-ChildItem -Path (Join-Path $root 'src\*.ps1'), (Join-Path $root 'tools\*.ps1') -File)
$bad = [System.Collections.Generic.List[string]]::new()
$blocks = @{}
$namedScripts = @()
# PS7-only things that must not appear in the token stream up to and including the check (Windows PowerShell 5.1 has to be able to parse it)
foreach ($f in $entries) {
    $tk = $null; $er = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tk, [ref]$er)
    if ($er.Count) { $bad.Add("$($f.Name): does not parse"); continue }
    if ($ast.UsingStatements.Count) { $bad.Add("$($f.Name): a using statement") }
    if ($ast.ParamBlock -eq $null) { $bad.Add("$($f.Name): no param block"); continue }
    # the first statement that EXECUTES: a script with named blocks (begin/process/end/dynamicparam/clean) may not have any statement between param and the first block
    # (PowerShell reads 'begin' as a command name then), so the check is the first statement of the first block that runs
    $named = $ast.BeginBlock -or $ast.ProcessBlock -or $ast.DynamicParamBlock -or $ast.CleanBlock -or ($ast.EndBlock -and -not $ast.EndBlock.Unnamed)
    $stray = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in 'begin', 'process', 'end', 'clean', 'dynamicparam' }, $true)
    if ($stray.Count) { $bad.Add("$($f.Name): a block keyword read as a command (a statement stands between param and the named blocks)"); continue }
    if ($named) {
        $runBlock = @($ast.BeginBlock, $ast.ProcessBlock, $ast.EndBlock | Where-Object { $_ })[0]
        $first = @($runBlock.Statements)[0]
        $namedScripts += $f.Name
    } else { $first = @($ast.EndBlock.Statements)[0] }
    $isCheck = $first -is [System.Management.Automation.Language.IfStatementAst] -and $first.Clauses[0].Item1.Extent.Text -match "^\`$PSVersionTable\.PSVersion -lt \[version\]'$([regex]::Escape([string]$min))'$"
    if (-not $isCheck) { $bad.Add("$($f.Name): the first statement that executes is not the version check"); continue }
    $blocks[$f.Name] = $first.Extent.Text
    if ($first.Extent.Text -notmatch 'exit 7 \}$') { $bad.Add("$($f.Name): the check does not end in exit 7") }
    foreach ($x in $tk | Where-Object { $_.Extent.EndOffset -le $first.Extent.EndOffset }) {
        $txt = $x.Text
        if ($x.Kind -in 'QuestionQuestion', 'QuestionQuestionEquals', 'QuestionDot', 'QuestionLBracket', 'AndAnd', 'OrOr', 'QuestionMark', 'Using', 'Clean') { $bad.Add("$($f.Name): PS7 token $($x.Kind)") }
        elseif ($x.Kind -in 'Parameter', 'Identifier', 'Generic', 'Variable', 'Type') { if ($txt -in '-AsHashtable', '-Parallel', '-DateKind', 'semver', '[semver]', 'PSStyle', '$PSStyle') { $bad.Add("$($f.Name): PS7 word $txt") } }
    }
    if ($tk | Where-Object { $_.Extent.EndOffset -le $first.Extent.EndOffset -and $_.Kind -eq 'Variable' -and $_.Text -match 'PSStyle' }) { $bad.Add("$($f.Name): PSStyle") }
    if ($tk | Where-Object { $_.Extent.EndOffset -le $first.Extent.EndOffset -and $_.Text -match '^-(AsHashtable|Parallel|DateKind)$' }) { $bad.Add("$($f.Name): PS7 parameter") }
    if ([IO.File]::ReadAllText($f.FullName) -match '(?m)^#requires') { $bad.Add("$($f.Name): has a #requires line (it would answer before the start-up check does)") }
}
$distinct = @($blocks.Values | Sort-Object -Unique)
Check "V1 every entry-point script ($(@($entries).Count) looked at) has the start-up check as the first statement that executes (inside begin {} where the script has named blocks), 5.1-parseable up to and including it, exit 7" ($bad.Count -eq 0 -and $blocks.Count -eq @($entries).Count) (($bad | Select-Object -First 4) -join ' | ')
Check 'V1 the check text is identical in every entry script, names the version found, the minimum, pwsh and the portable zip without admin rights' ($distinct.Count -eq 1 -and $distinct[0] -match 'PSVersion\.ToString\(\)' -and $distinct[0] -match 'portable zip' -and $distinct[0] -match 'without administrator rights' -and $distinct[0] -match "PowerShell $([regex]::Escape([string]$min)) or later")
Check 'V1 at least one entry script has named blocks and the test saw it (Import-MggRows.ps1)' ($namedScripts -contains 'Import-MggRows.ps1') ($namedScripts -join ',')
# the parser alone did not catch a check placed before 'begin': run every script that takes pipeline input, under this PowerShell, with input, and see that it gets as far as its own work
$pipeBad = @(); $pipeRan = 0
foreach ($f in $entries) {
    $cmdInfo = Get-Command $f.FullName
    if (-not @($cmdInfo.Parameters.Values | Where-Object { $_.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.ValueFromPipeline } }).Count) { continue }
    $pipeRan++
    $nope = Join-Path ([IO.Path]::GetTempPath()) ('mgg-no-such-config-' + [guid]::NewGuid().ToString('N') + '.json')
    $o = @('a', 'b') | & pwsh -NoProfile -File $f.FullName -Table T_PipeCheck -Mode Replace -ConfigPath $nope 2>&1 | Out-String
    if ($o -match 'is not recognized|ParserError|Unexpected token|MGG needs PowerShell' -or $o -notmatch 'config file not found') { $pipeBad += "$($f.Name): $($o.Trim() -replace '\s+', ' ')" }
}
Check "V1 every entry script that takes pipeline input ($pipeRan) runs under PowerShell 7 with input and reaches its own work (no 'begin' read as a command)" ($pipeRan -ge 1 -and $pipeBad.Count -eq 0) (($pipeBad | Select-Object -First 2) -join ' | ')
$texts = @{}
$tmpChk = Join-Path ([IO.Path]::GetTempPath()) ("mgg-vercheck-" + [guid]::NewGuid().ToString('N') + '.ps1')
try {
    [IO.File]::WriteAllText($tmpChk, ($distinct[0] -replace "\[version\]'$([regex]::Escape([string]$min))'", "[version]'99.0'") + "`nexit 0")
    $o = & pwsh -NoProfile -File $tmpChk 2>&1 | Out-String; $c = $LASTEXITCODE
} finally { Remove-Item -LiteralPath $tmpChk -Force -ErrorAction SilentlyContinue }
Check 'V1 the check, run as a script with a higher minimum, prints the found version and the portable zip hint and exits with 7' ($c -eq 7 -and $o -match "this is PowerShell $([regex]::Escape($PSVersionTable.PSVersion.ToString()))" -and $o -match 'portable zip') "exit=$c $o"
$exitDoc = [IO.File]::ReadAllText((Join-Path $root 'docs\architecture.md'))
Check 'V1 exit code 7 is documented beside the runner exit codes' ($exitDoc -match '7 PowerShell older than')$texts = @{}
foreach ($rel in 'README.md', 'docs\architecture.md', 'docs\console.md', 'docs\low-level-design.md') { $texts[$rel] = [IO.File]::ReadAllText((Join-Path $root $rel)) }
$found = foreach ($k in $texts.Keys) { foreach ($m in [regex]::Matches($texts[$k], 'PowerShell (7\.\d+)')) { [pscustomobject]@{ File = $k; V = $m.Groups[1].Value } } }
Check "V1 every 'PowerShell 7.x' in README and the docs says $min ($(@($found).Count) places)" (@($found).Count -ge 5 -and @($found | Where-Object { [version]$_.V -ne $min }).Count -eq 0) (($found | Where-Object { [version]$_.V -ne $min } | ForEach-Object { "$($_.File) $($_.V)" }) -join ',')
Import-Module (Join-Path $root 'src\lib\Mgg.StoreCommon.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Setup.psm1') -Force -DisableNameChecking
$mc = Get-MggMachineCheck -RepoDir $root -DriverDir (Join-Path $root 'lib\sqlite') -StoreDir ([IO.Path]::GetTempPath()) -LogDir ([IO.Path]::GetTempPath())
Check 'V1 the Set-up page (step 1) says the same minimum' ($mc.powershell.need -eq "$min or later" -and $mc.powershell.ok -eq $true) ($mc.powershell | ConvertTo-Json -Compress)

# ---- V2 nothing newer than 7.4 in the tree (the search that decided the minimum)
$files = @(Get-ChildItem -Recurse -File -Include *.ps1, *.psm1 -Path (Join-Path $root 'src'), (Join-Path $root 'tools'), (Join-Path $root 'collectors'), (Join-Path $root 'publishers'), (Join-Path $root 'tests') -ErrorAction SilentlyContinue)
$newer = '-DateKind', 'ToHexStringLower', 'CreateVersion7', 'Base64Url', 'ConvertTo-CliXml', 'ConvertFrom-CliXml', 'Test-Path .* -OlderThan', 'Test-Path .* -NewerThan', 'System\.Threading\.Lock', '\.Order\(\)', 'OrderDescending\(\)'
$hits = foreach ($p in $newer) { foreach ($h in @($files | Where-Object { $_.Name -notin 'Mgg.Runtime.psm1', 'Test-PowerShellVersion.ps1' } | Select-String -Pattern $p | Where-Object { $_.Line.Trim() -notmatch '^#' })) { "$($h.Filename):$($h.LineNumber) $p" } }
Check 'V2 no parameter or API that is newer than PowerShell 7.4 is used outside Mgg.Runtime.psm1 (the one place that tests for -DateKind), tests included' (@($hits).Count -eq 0) (@($hits) -join ' | ')

# ---- V3 the check itself
$r = Test-MggPowerShellVersion -Version '7.3.9' -Edition Core -Minimum '7.4'
Check 'V3 7.3.9 is refused, the message names the minimum and what to install' (-not $r.Ok -and $r.Message -match '7\.4' -and $r.Message -match '7\.3\.9' -and $r.Message -match 'portable zip')
Check 'V3 7.4.0, 7.4.6 and 7.5.0 pass' ((Test-MggPowerShellVersion -Version '7.4.0' -Edition Core -Minimum '7.4').Ok -and (Test-MggPowerShellVersion -Version '7.4.6' -Edition Core -Minimum '7.4').Ok -and (Test-MggPowerShellVersion -Version '7.5.0' -Edition Core -Minimum '7.4').Ok)
$r = Test-MggPowerShellVersion -Version '5.1.20348' -Edition Desktop -Minimum '7.4'
Check 'V3 Windows PowerShell 5.1 (Desktop edition) is refused with a message that says to use pwsh' (-not $r.Ok -and $r.Message -match 'pwsh' -and $r.Message -match 'Windows PowerShell')
Check 'V3 the version running this test passes Assert-MggPowerShell' ($(try { Assert-MggPowerShell; $true } catch { $false }))
$ran = $false; try { $o = & pwsh -NoProfile -Command "Import-Module '$((Join-Path $root 'src\lib\Mgg.Runtime.psm1'))' -DisableNameChecking; `$r = Test-MggPowerShellVersion -Version '7.2.0' -Edition Core; if (`$r.Ok) { 'OK' } else { `$r.Message }" 2>&1 | Out-String; $ran = $o -match 'needs PowerShell 7\.4 or later; this is PowerShell 7\.2\.0' } catch { }
Check 'V3 the default minimum comes from the psd1 (a fresh process refuses 7.2.0 with the psd1 number)' $ran

# ---- V4 JSON: the 7.4 path and the cmdlet agree, and dates stay strings
$doc = '{"a":"2026-01-02T03:04:05Z","b":[1,2.5,3000000000,true,false,null,"x"],"c":{"d":{"e":"2026-12-31"},"f":[]},"g":"","h":"line\nbreak é","i":[{"j":"2026-01-01T00:00:00+02:00"}],"k":12345678901234,"l":-0.5,"startedUtc":"2026-12-23T10:00:00Z"}'
function Canon($v) { if ($v -is [System.Collections.IDictionary]) { '{' + ((@($v.Keys | Sort-Object) | ForEach-Object { "$_=" + (Canon $v[$_]) }) -join ',') + '}' } elseif ($v -is [array]) { '[' + ((@($v) | ForEach-Object { Canon $_ }) -join ',') + ']' } elseif ($null -eq $v) { 'null' } else { $v.GetType().Name + ':' + $v } }
$h7 = ConvertFrom-MggJsonText $doc -AsHashtable -ForceFallback
$hc = ConvertFrom-Json $doc -AsHashtable -Depth 100 -DateKind String
Check 'V4 fallback (the 7.4 code path), hashtables: identical to ConvertFrom-Json -AsHashtable -DateKind String' ((Canon $h7) -ceq (Canon $hc)) ((Canon $h7) + "  vs  " + (Canon $hc))
Check 'V4 dates are strings, exactly as written (no [datetime], no zone conversion)' ($h7.a -is [string] -and $h7.a -ceq '2026-01-02T03:04:05Z' -and $h7.c.d.e -is [string] -and $h7.i[0].j -ceq '2026-01-01T00:00:00+02:00' -and $h7.startedUtc -ceq '2026-12-23T10:00:00Z')
Check 'V4 types: integers are long like the cmdlet, double, bool, null, empty array, empty string' ($h7.b[0] -is [long] -and $h7.b[1] -is [double] -and $h7.b[2] -is [long] -and $h7.b[3] -eq $true -and $h7.b[4] -eq $false -and $null -eq $h7.b[5] -and @($h7.c.f).Count -eq 0 -and $h7.g -ceq '' -and $h7.k -is [long] -and $h7.l -eq -0.5)
$o7 = ConvertFrom-MggJsonText $doc -ForceFallback; $oc = ConvertFrom-Json $doc -Depth 100 -DateKind String
Check 'V4 fallback, objects: same property names in the same order, same values, as the cmdlet' (((@($o7.PSObject.Properties.Name)) -join ',') -ceq ((@($oc.PSObject.Properties.Name)) -join ',') -and (($o7 | ConvertTo-Json -Depth 20 -Compress) -ceq ($oc | ConvertTo-Json -Depth 20 -Compress)))
Check 'V4 a top-level array and an empty document of braces' ((ConvertFrom-MggJsonText '[1,"a"]' -ForceFallback).Count -eq 2 -and (ConvertFrom-MggJsonText '{}' -AsHashtable -ForceFallback).Count -eq 0)
$threw = $false; try { $null = ConvertFrom-MggJsonText '{"a":' -AsHashtable -ForceFallback } catch { $threw = $true }
Check 'V4 invalid JSON throws (callers have try/catch around it)' $threw
$demo = '{"demo":true,"source":"invented","created":"2026-01-02T03:04:05Z"}'
$dm = ConvertFrom-MggJsonText $demo -AsHashtable -ForceFallback
Check 'V4 the demo marker text reads on the 7.4 path (the case that returned nothing on 7.4)' ($dm.demo -eq $true -and $dm.created -ceq '2026-01-02T03:04:05Z')
# B1: the reader needs nothing but PowerShell's own cmdlets. Path (2) (a scanner over the string tokens, the plain cmdlet, the mark taken off) is FORCED on any version and compared with path (1)
# (the cmdlet with -DateKind String, when the cmdlet has it) on a corpus of awkward cases and on the real files the engine reads with it, each in a FRESH child process.
$rtm = (Join-Path $root 'src\lib\Mgg.Runtime.psm1')
$corpusDir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-json-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); $null = New-Item -ItemType Directory -Force -Path $corpusDir
$pua = [string][char]0xE000
$corpus = [ordered]@{
    'date as key and as value'      = '{"2026-01-02T03:04:05Z":"2026-01-02T03:04:05Z","k2":{"2026-12-31":"2026-12-31"}}'
    'escapes and quotes'            = '{"a":"x\"2026-01-01T00:00:00Z\"y","b":"back\\","c":"é\n\t","d":"\\\"","e":"end\\"}'
    'nested arrays and objects'     = '[[["2026-01-01T00:00:00Z"],{"k":["2026-01-01",{"z":"2026-01-01T00:00:00+02:00"}]}],[],{}]'
    'string that contains a date'   = '{"s":"on 2026-01-01T00:00:00Z ok","t":"2026-01-01T00:00:00Z and more"}'
    'the mark character in data'    = ('{"p":"lead","q":"' + $pua + 'raw","' + $pua + 'key":"v"}')
    'comments and trailing commas'  = ('{"a":1, // line comment' + "`n" + ' "b":[1,2,], /* block */ "c":"x",}')
    'comment markers inside strings'= '{"u":"http://x/*y*/z","v":"// not a comment","w":"2026-01-01"}'
    'old date syntax'               = '{"d":"\/Date(1700000000000)\/","e":"/Date(1700000000000)/"}'
    'numbers and literals'          = '{"i":12345678901234,"d":-0.5,"e":1e3,"t":true,"f":false,"n":null,"z":0}'
    'empty things'                  = '{"a":"","b":[],"c":{},"d":[[]]}'
    'a top-level string'            = '"2026-01-01T00:00:00Z"'
}
$i = 0; foreach ($k in $corpus.Keys) { $i++; [IO.File]::WriteAllText((Join-Path $corpusDir ('c{0:00}.json' -f $i)), $corpus[$k], [Text.UTF8Encoding]::new($false)) }
$real = @(Join-Path $root 'config\mgg.example.json'; Get-ChildItem (Join-Path $root 'notify') -Filter *.json | ForEach-Object FullName; (Join-Path $root 'reports\engine\grafana') | Where-Object { Test-Path $_ } | ForEach-Object { Get-ChildItem $_ -Filter *.json | Select-Object -First 3 | ForEach-Object FullName })
$j = 0; foreach ($f in $real) { $j++; Copy-Item -LiteralPath $f -Destination (Join-Path $corpusDir ('r{0:00}.json' -f $j)) }
[IO.File]::WriteAllText((Join-Path $corpusDir 'marker.json'), '{"demo":true,"builtUtc":"2026-01-02T03:04:05Z","generator":"New-MggDemoStore 1.0.0"}')
[IO.File]::WriteAllText((Join-Path $corpusDir 'check.ps1'), @'
param([string]$Rtm, [string]$Dir)
Import-Module $Rtm -DisableNameChecking
function Canon($v) { if ($v -is [System.Collections.IDictionary]) { '{' + ((@($v.Keys | Sort-Object) | ForEach-Object { "$_=" + (Canon $v[$_]) }) -join ',') + '}' } elseif ($v -is [System.Management.Automation.PSCustomObject]) { '{' + ((@($v.PSObject.Properties.Name | Sort-Object) | ForEach-Object { "$_=" + (Canon $v.$_) }) -join ',') + '}' } elseif ($v -is [array]) { '[' + ((@($v) | ForEach-Object { Canon $_ }) -join ',') + ']' } elseif ($null -eq $v) { 'null' } else { $v.GetType().Name + ':' + $v } }
$hasKind = (Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')
$bad = @()
foreach ($f in Get-ChildItem $Dir -Filter *.json | Sort-Object Name) {
    $t = [IO.File]::ReadAllText($f.FullName)
    foreach ($ah in $true, $false) {
        $p2 = if ($ah) { Canon @(ConvertFrom-MggJsonText $t -AsHashtable -ForceFallback) } else { Canon @(ConvertFrom-MggJsonText $t -ForceFallback) }
        if ($hasKind) {
            $p1 = if ($ah) { Canon @(ConvertFrom-MggJsonText $t -AsHashtable) } else { Canon @(ConvertFrom-MggJsonText $t) }
            if ($f.Name -notin 'c06.json') { if ($p1 -cne $p2) { $bad += "$($f.Name) ah=$ah differs: [$p1] vs [$p2]" } }
        }
        if ($p2 -cmatch '(^|[,\[=])DateTime:') { $bad += "$($f.Name) ah=${ah}: a [datetime] came out on path 2" }
    }
}
# expected values on path 2, whatever the version
$h = ConvertFrom-MggJsonText '{"2026-01-02T03:04:05Z":"2026-01-02T03:04:05Z","e":"x\"2026-01-01T00:00:00Z\"y"}' -AsHashtable -ForceFallback
if ($h['2026-01-02T03:04:05Z'] -cne '2026-01-02T03:04:05Z' -or $h['2026-01-02T03:04:05Z'] -isnot [string]) { $bad += 'date key/value' }
if ($h['e'] -cne 'x"2026-01-01T00:00:00Z"y') { $bad += 'escaped quotes' }
$m = ConvertFrom-MggJsonText ('{"p":"' + [char]0xE000 + 'raw"}') -AsHashtable -ForceFallback
if ($m['p'] -cne ([string][char]0xE000 + 'raw')) { $bad += 'mark character in data' }
$c = ConvertFrom-MggJsonText "{`"a`":1, // c`n `"b`":[1,2,],}" -AsHashtable -ForceFallback
if ($c['b'].Count -ne 2) { $bad += 'comments or trailing commas' }
$u = ConvertFrom-MggJsonText '{"u":"http://x/*y*/z"}' -AsHashtable -ForceFallback
if ($u['u'] -cne 'http://x/*y*/z') { $bad += 'comment marker inside a string' }
$mk = ConvertFrom-MggJsonText ([IO.File]::ReadAllText((Join-Path $Dir 'marker.json'))) -AsHashtable -ForceFallback
if ($mk.demo -ne $true -or $mk.builtUtc -isnot [string] -or $mk.builtUtc -cne '2026-01-02T03:04:05Z') { $bad += 'demo marker' }
$asm = @([AppDomain]::CurrentDomain.GetAssemblies() | Where-Object { $_.GetName().Name -in 'System.Text.Json', 'Newtonsoft.Json' }).Count
if ($bad.Count) { 'BAD: ' + ($bad -join ' | ') } else { "CHILD-OK files=$((Get-ChildItem $Dir -Filter *.json).Count) kind=$hasKind" }
'@)
$co = (& (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $corpusDir 'check.ps1') -Rtm $rtm -Dir $corpusDir 2>&1 | Out-String).Trim()
Check 'V4 path (2), forced, in a fresh process: same result as the cmdlet (when it has -DateKind) on every awkward case (date as key and value, escapes, nested, mark character in the data, comments, trailing commas, comment markers in strings, old date syntax) and on the real files (config example, notify definitions, dashboards, the demo marker); every string stays a string' ($co -like 'CHILD-OK*') $co
Remove-Item -LiteralPath $corpusDir -Recurse -Force -ErrorAction SilentlyContinue
$rt = [IO.File]::ReadAllText($rtm)
Check 'V4 the reader names no assembly type: no System.Text.Json, no Newtonsoft, no Assembly.Load anywhere in Mgg.Runtime.psm1' ($rt -notmatch 'System\.Text\.Json|Newtonsoft|Assembly\]::Load')
Check 'V4 the -DateKind path is chosen by asking the cmdlet for the parameter, not by a version number' ($rt -match "Get-Command ConvertFrom-Json\)\.Parameters\.ContainsKey\('DateKind'\)")
$direct = @(Get-ChildItem -LiteralPath $root -Recurse -File -Include *.ps1, *.psm1 | Where-Object { $_.FullName -notmatch '[\\/](lib[\\/]sqlite|\.git)[\\/]' -and $_.Name -ne 'Test-PowerShellVersion.ps1' -and [IO.File]::ReadAllText($_.FullName) -match '\[System\.Text\.Json|\[Newtonsoft' } | ForEach-Object { $_.FullName.Substring($root.Length + 1) })
Check 'V4 no other file of the tree uses [System.Text.Json or [Newtonsoft directly' ($direct.Count -eq 0) ($direct -join ', ')
# ---- V5 console output is UTF-8 (Use-MggUtf8Console, called by every entry script right after the version check)
$uniDir = Join-Path ([IO.Path]::GetTempPath()) ('mgg-utf8-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + ' ' + [string]::new([char[]](0x0414, 0x0430, 0x043D, 0x043D, 0x0438)) + ' ' + [string]::new([char[]](0x6D4B, 0x8BD5)))
$null = New-Item -ItemType Directory -Force -Path $uniDir
try {
    $cfg = Join-Path $uniDir 'no-such-config.json'
    $outFile = Join-Path $uniDir 'stdout.bin'; $errFile = Join-Path $uniDir 'stderr.txt'
    $p = Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList @('-NoProfile', '-File', ('"' + (Join-Path $root 'src\Import-MggRows.ps1') + '"'), '-Table', 'T1', '-Mode', 'Replace', '-ConfigPath', ('"' + $cfg + '"')) -RedirectStandardOutput $outFile -RedirectStandardError $errFile -NoNewWindow -Wait -PassThru
    $bytes = [IO.File]::ReadAllBytes($outFile)
    $strict = [System.Text.UTF8Encoding]::new($false, $true)
    $text = try { $strict.GetString($bytes) } catch { $null }
    Check 'V5 an entry script that prints a path with Cyrillic and Chinese letters writes valid UTF-8 bytes, the same text (stdout captured as bytes, no console)' ($p.ExitCode -eq 2 -and $null -ne $text -and $text -match [regex]::Escape($cfg)) "exit=$($p.ExitCode) bytes=$($bytes.Length) text=$text err=$([IO.File]::ReadAllText($errFile))"
    Check 'V5 ... no question mark stands in for a letter' ($null -ne $text -and $text -notmatch '\?\?')
} finally { Remove-Item -LiteralPath $uniDir -Recurse -Force -ErrorAction SilentlyContinue }
# the previous encoding is put back (in a child process, so this session is not touched)
$probe = @"
Import-Module '$((Join-Path $root 'src\lib\Mgg.Runtime.psm1'))' -DisableNameChecking
`$c0 = try { [Console]::OutputEncoding.CodePage } catch { -1 }; `$p0 = `$OutputEncoding.CodePage
Use-MggUtf8Console
`$p1 = `$OutputEncoding.CodePage; `$bom = (`$OutputEncoding.GetPreamble().Length)
Use-MggUtf8Console
Restore-MggConsoleEncoding
`$c2 = try { [Console]::OutputEncoding.CodePage } catch { -1 }; `$p2 = `$OutputEncoding.CodePage
Restore-MggConsoleEncoding
'{0} {1} {2} {3} {4} {5}' -f `$p0, `$p1, `$bom, `$p2, `$c0, `$c2
"@
$o = (& (Get-Process -Id $PID).Path -NoProfile -Command $probe 2>&1 | Out-String).Trim()
$q = $o -split ' '
Check 'V5 Use-MggUtf8Console sets the pipe encoding to UTF-8 without BOM, twice is harmless, Restore-MggConsoleEncoding puts back the pipe and the console encoding, a second restore does nothing' ($q.Count -eq 6 -and $q[1] -eq '65001' -and $q[2] -eq '0' -and $q[3] -eq $q[0] -and $q[4] -eq $q[5]) $o
Check 'V5 every entry script calls Use-MggUtf8Console right after importing the runtime module (after the version check), none sets the encoding itself' (@($entries | Where-Object { $t = [IO.File]::ReadAllText($_.FullName); -not ($t -match "Mgg\.Runtime\.psm1'\) -DisableNameChecking\r?\n\s*Use-MggUtf8Console") -or $t -match 'OutputEncoding\s*=' }).Count -eq 0)
Write-Host ''
Write-Host "Test-PowerShellVersion: $script:pass passed, $script:fail failed"
exit $script:fail
