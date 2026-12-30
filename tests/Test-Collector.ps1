# Test-Collector.ps1 - src\lib\Mgg.Collector.psm1: header parser, row buffer, Invoke-MggCollectorItem (DESIGN.md 3, 6).
# No HTTP, no store. Get-MggOutcome / Stop-MggItem come from Mgg.Http.psm1 when it exists, else from stand-ins here.
# Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
$standIns = -not (Test-Path $httpModule)
if ($standIns) {
    Write-Host 'NOTE  src\lib\Mgg.Http.psm1 not found: using stand-ins for Stop-MggItem / Get-MggOutcome'
    function global:Stop-MggItem {
        param([switch]$Fail, [switch]$Retry, [int]$AfterSec = 60, [Parameter(Position = 0)][string]$Message)
        $ex = [Exception]::new($Message)
        $ex.Data['MggStop'] = $(if ($Retry) { 'Retry' } else { 'Fail' }); $ex.Data['AfterSec'] = $AfterSec
        throw $ex
    }
    function global:Get-MggOutcome {
        param($ErrorRecord)
        $ex = $ErrorRecord.Exception
        if ($ex.Data['MggStop'] -eq 'Fail')  { return @{ outcome = 'Fail'; error = $ex.Message; retryAfterSec = $null } }
        if ($ex.Data['MggStop'] -eq 'Retry') { return @{ outcome = 'Retry'; error = $ex.Message; retryAfterSec = $ex.Data['AfterSec'] } }
        @{ outcome = 'Error'; error = $ex.Message; retryAfterSec = $null }
    }
}
else {
    Write-Host 'NOTE  using the real src\lib\Mgg.Http.psm1 for Stop-MggItem / Get-MggOutcome'
    Import-Module $httpModule -Force -DisableNameChecking
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-collector-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Path $tmp

$sweepHeader = @('name: demo-sweep', 'shape: sweep', 'connector: graph', 'cadenceMinutes: 1440', 'tables: Demo_A, Demo_B',
                 'permissions: Some.Permission (application)', 'description: A demo: with a colon.')
$visitHeader = @('name: demo-visit', 'shape: visit', 'connector: spo', 'cadenceMinutes: 10080', 'tables: Demo_V',
                 'keys: SELECT WebUrl AS ItemKey FROM Demo_A_Current WHERE X = 0', 'maxAttempts: 5')

function New-Collector([string]$Name, [string[]]$Header, [string]$Body, [string]$Param = 'param($Item, $Context)', [string]$Dir = $tmp) {
    $path = Join-Path $Dir "$Name.ps1"
    $text = "<#mgg`r`n" + ($Header -join "`r`n") + "`r`n#>`r`n$Param`r`n$Body`r`n"
    [IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))
    $path
}
function Read-Error([string]$Path, [string[]]$Connectors) {
    try { $null = Read-MggCollectorFile -Path $Path -Connectors $Connectors; '' } catch { $_.Exception.Message }
}
function Edit-Header([string[]]$Header, [string]$Key, [string]$Value) {
    # replaces (or with $null removes) one header line
    @(foreach ($l in $Header) { if ($l -like "${Key}:*") { if ($null -ne $Value) { "${Key}: $Value" } } else { $l } })
}
function New-Sweep([string]$Body, [string]$Name = 'demo-sweep') {
    Read-MggCollectorFile -Path (New-Collector $Name (Edit-Header $sweepHeader 'name' $Name) $Body)
}

try {

# ------------------------------------------------------------ H: header parser
$c = Read-MggCollectorFile -Path (New-Collector 'demo-sweep' $sweepHeader '$null = 1')
Check 'H1 sweep header: name, shape, connector, cadence' ($c.Name -eq 'demo-sweep' -and $c.Shape -eq 'sweep' -and $c.Connector -eq 'graph' -and $c.CadenceMinutes -eq 1440 -and $c.CadenceMinutes -is [int])
Check 'H1 tables are a trimmed list' ($c.Tables.Count -eq 2 -and $c.Tables[0] -eq 'Demo_A' -and $c.Tables[1] -eq 'Demo_B') ($c.Tables -join '|')
Check 'H1 maxAttempts defaults to 3, keys is null for a sweep' ($c.MaxAttempts -eq 3 -and $null -eq $c.Keys)
Check 'H1 permissions and description (a colon in the value is kept)' ($c.Permissions -eq 'Some.Permission (application)' -and $c.Description -eq 'A demo: with a colon.') $c.Description
Check 'H1 Code is the file text, Path is the full path' ($c.Code -like '<#mgg*param($Item, $Context)*' -and $c.Path -eq (Join-Path $tmp 'demo-sweep.ps1'))

$v = Read-MggCollectorFile -Path (New-Collector 'demo-visit' $visitHeader '$null = 1')
Check 'H2 visit header: keys and maxAttempts' ($v.Shape -eq 'visit' -and $v.Keys -eq 'SELECT WebUrl AS ItemKey FROM Demo_A_Current WHERE X = 0' -and $v.MaxAttempts -eq 5) $v.Keys

$e = Read-Error (Join-Path $tmp 'not-there.ps1')
Check 'H3 missing file throws' ($e -match 'not found') $e
$p = Join-Path $tmp 'no-header.ps1'; [IO.File]::WriteAllText($p, "param(`$Item, `$Context)`r`n1`r`n")
$e = Read-Error $p
Check 'H3 file without a header throws' ($e -match 'no <#mgg') $e
$p = Join-Path $tmp 'late-header.ps1'; [IO.File]::WriteAllText($p, "`$x = 1`r`n<#mgg`r`nname: late-header`r`n#>`r`nparam(`$Item, `$Context)`r`n")
$e = Read-Error $p
Check 'H3 header that is not at the top throws' ($e -match 'no <#mgg') $e

$e = Read-Error (New-Collector 'other-name' $sweepHeader '1')
Check 'H4 name different from the file name throws' ($e -match 'not the file name') $e
$e = Read-Error (New-Collector 'Bad_Name' (Edit-Header $sweepHeader 'name' 'Bad_Name') '1')
Check 'H4 name outside ^[a-z][a-z0-9-]*$ throws' ($e -match 'does not match') $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'shape' 'batch') '1')
Check 'H4 shape other than sweep / visit / delta throws' ($e -match 'not sweep, visit or delta') $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'cadenceMinutes' 'daily') '1')
Check 'H4 cadenceMinutes not a number throws' ($e -match 'cadenceMinutes') $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'cadenceMinutes' '0') '1')
Check 'H4 cadenceMinutes 0 throws' ($e -match 'cadenceMinutes') $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'connector' $null) '1')
Check 'H4 missing connector throws' ($e -match "'connector' is missing") $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'tables' 'Demo_A, 1Bad') '1')
Check 'H4 invalid table name throws' ($e -match "table name '1Bad'") $e
$e = Read-Error (New-Collector 'demo-sweep' (Edit-Header $sweepHeader 'tables' 'Demo_A, demo_a') '1')
Check 'H4 the same table twice (case-insensitive) throws' ($e -match 'twice') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'colour: blue') '1')
Check 'H4 unknown header key throws' ($e -match "unknown header key 'colour'") $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'shape: sweep') '1')
Check 'H4 header key twice throws' ($e -match 'appears twice') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'this is not a pair') '1')
Check 'H4 header line that is not key: value throws' ($e -match "not 'key: value'") $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'maxAttempts: many') '1')
Check 'H4 maxAttempts not a number throws' ($e -match 'maxAttempts') $e

$e = Read-Error (New-Collector 'demo-visit' (Edit-Header $visitHeader 'keys' $null) '1')
Check 'H5 visit without keys throws' ($e -match "needs 'keys'") $e
$e = Read-Error (New-Collector 'demo-visit' (Edit-Header $visitHeader 'keys' 'SELECT WebUrl FROM Demo_A_Current') '1')
Check 'H5 keys that do not return ItemKey throws' ($e -match 'one SELECT returning ItemKey') $e
$e = Read-Error (New-Collector 'demo-visit' (Edit-Header $visitHeader 'keys' 'DELETE FROM Demo_A WHERE ItemKey = 1') '1')
Check 'H5 keys that is not a SELECT throws' ($e -match 'one SELECT returning ItemKey') $e
$e = Read-Error (New-Collector 'demo-visit' (Edit-Header $visitHeader 'keys' 'SELECT 1 AS ItemKey; DROP TABLE Feed') '1')
Check 'H5 keys with a second statement throws' ($e -match 'one SELECT returning ItemKey') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'keys: SELECT 1 AS ItemKey') '1')
Check 'H5 sweep with keys throws' ($e -match 'visit collectors only') $e

$e = Read-Error (New-Collector 'demo-sweep' $sweepHeader '1' -Param '')
Check 'H6 no param block throws' ($e -match 'must start with param') $e
$e = Read-Error (New-Collector 'demo-sweep' $sweepHeader '1' -Param 'param($Item, $Payload, $Context)')
Check 'H6 another param list throws' ($e -match 'must start with param') $e
$e = Read-Error (New-Collector 'demo-sweep' $sweepHeader '1' -Param 'param($Context, $Item)')
Check 'H6 parameters in the wrong order throw' ($e -match 'must start with param') $e
$e = Read-Error (New-Collector 'demo-sweep' $sweepHeader 'if ($x) {')
Check 'H6 syntax error in the code throws with the line' ($e -match 'syntax error at line \d+') $e
$e = Read-Error (New-Collector 'demo-sweep' $sweepHeader '1' -Param "param(`r`n    `$Item,`r`n    `$Context`r`n)")
Check 'H6 NC a param block over several lines is accepted' ($e -eq '') $e

$good = New-Collector 'demo-sweep' $sweepHeader '1'
$e = Read-Error $good -Connectors 'spo', 'powerbi'
Check 'H7 -Connectors: a connector that is not listed throws' ($e -match 'not one of') $e
$e = Read-Error $good -Connectors 'graph', 'spo'
Check 'H7 NC -Connectors: a listed connector is accepted' ($e -eq '') $e

# ------------------------------------------------------------ the collectors of this build parse
$shipped = @(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | Sort-Object Name)
$bad = @(); $shapes = @{}
foreach ($f in $shipped) { try { $x = Read-MggCollectorFile -Path $f.FullName -Connectors 'graph', 'spo', 'powerbi', 'exo'; $shapes[$x.Name] = $x.Shape } catch { $bad += "$($f.Name): $($_.Exception.Message)" } }
Check 'H8 every file in collectors\ has a valid header' ($shipped.Count -ge 6 -and $bad.Count -eq 0) ("files=$($shipped.Count) " + ($bad -join ' | '))
Check 'H8 shapes as in DESIGN.md section 9' ($shapes['graph-users'] -eq 'sweep' -and $shapes['spo-sites'] -eq 'sweep' -and $shapes['powerbi-workspaces'] -eq 'sweep' -and
    $shapes['spo-site-propertybag'] -eq 'visit' -and $shapes['spo-site-owners'] -eq 'visit' -and $shapes['spo-site-web'] -eq 'visit')

# ------------------------------------------------------------ K: completeness and the shrink limit of a source (docs\completeness.md)
$k = Read-MggCollectorFile -Path (New-Collector 'demo-sweep' $sweepHeader '1')
Check 'K1 without the key a sweep is a list (derived), and the parser says it was not declared' ($k.Completeness -eq 'list' -and -not $k.CompletenessDeclared -and $null -eq $k.ShrinkMinPercent -and $null -eq $k.ShrinkMinRows)
$k = Read-MggCollectorFile -Path (New-Collector 'demo-visit' $visitHeader '1')
Check 'K1 without the key a visit is a loop (derived)' ($k.Completeness -eq 'loop' -and -not $k.CompletenessDeclared)
$deltaHeader = @('name: demo-delta', 'shape: delta', 'connector: graph', 'cadenceMinutes: 60', 'tables: Demo_G, Demo_M', 'identity: Demo_G(id), Demo_M(groupId, memberId)', 'description: A demo.')
$k = Read-MggCollectorFile -Path (New-Collector 'demo-delta' $deltaHeader '1')
Check 'K1 without the key a delta is a list (derived)' ($k.Completeness -eq 'list' -and -not $k.CompletenessDeclared)
foreach ($v in 'list', 'loop', 'rolling') {
    $h = if ($v -eq 'loop') { $visitHeader + @("completeness: $v") } else { $sweepHeader + @("completeness: $v") }
    $nm = if ($v -eq 'loop') { 'demo-visit' } else { 'demo-sweep' }
    $k = Read-MggCollectorFile -Path (New-Collector $nm $h '1')
    Check "K2 completeness: $v is returned as stated" ($k.Completeness -eq $v -and $k.CompletenessDeclared)
}
$k = Read-MggCollectorFile -Path (New-Collector 'demo-delta' ($deltaHeader + @('completeness: rolling')) '1')
Check 'K2 a delta can be rolling (the large groups feed)' ($k.Completeness -eq 'rolling' -and $k.Shape -eq 'delta')
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + @('completeness: whole')) '1')
Check 'K3 NC a value that is not list, loop or rolling is refused' ($e -match 'completeness .whole. is not list, loop or rolling') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + @('completeness: List')) '1')
Check 'K3 NC the value is case-sensitive like every header word' ($e -match 'is not list, loop or rolling') $e
$e = Read-Error (New-Collector 'demo-visit' ($visitHeader + @('completeness: list')) '1')
Check 'K3 NC a visit collector cannot say list (it reads one item at a time)' ($e -match 'visit collector.*completeness is loop') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + @('completeness: list', 'completeness: loop')) '1')
Check 'K3 NC the key twice is refused like any key' ($e -match 'appears twice') $e
$k = Read-MggCollectorFile -Path (New-Collector 'demo-sweep' ($sweepHeader + @('completeness: list', 'shrinkMinPercent: 90', 'shrinkMinRows: 30')) '1')
Check 'K4 shrinkMinPercent and shrinkMinRows are returned as numbers' ($k.ShrinkMinPercent -eq 90 -and $k.ShrinkMinPercent -is [double] -and $k.ShrinkMinRows -eq 30 -and $k.ShrinkMinRows -is [int])
$k = Read-MggCollectorFile -Path (New-Collector 'demo-sweep' ($sweepHeader + @('shrinkMinPercent: 0')) '1')
Check 'K4 0 percent (guard off) is allowed, and a sweep that does not state completeness may carry the limit (it is a list by derivation)' ($k.ShrinkMinPercent -eq 0 -and $null -eq $k.ShrinkMinRows)
foreach ($bad in 'shrinkMinPercent: 101', 'shrinkMinPercent: -1', 'shrinkMinPercent: half', 'shrinkMinRows: -5', 'shrinkMinRows: 2.5', 'shrinkMinRows: many') {
    $e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + @($bad)) '1')
    Check "K5 NC '$bad' is refused" ($e -match 'shrinkMin(Percent|Rows) .* is not') $e
}
$e = Read-Error (New-Collector 'demo-visit' ($visitHeader + @('shrinkMinPercent: 90')) '1')
Check 'K6 NC a visit collector cannot carry a shrink limit (the guard looks at no other feed)' ($e -match 'for a sweep whose completeness is list') $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + @('completeness: rolling', 'shrinkMinRows: 10')) '1')
Check 'K6 NC a rolling sweep cannot carry a shrink limit' ($e -match 'for a sweep whose completeness is list') $e
$e = Read-Error (New-Collector 'demo-delta' ($deltaHeader + @('shrinkMinPercent: 90')) '1')
Check 'K6 NC a delta feed cannot carry a shrink limit' ($e -match 'for a sweep whose completeness is list') $e

# every collector SHIPPED here states what it is, and the shrink limit of each is the one decided (docs\completeness.md, "Shrink limit per source")
$parsed = @{}; foreach ($f in $shipped) { $parsed[$f.BaseName] = Read-MggCollectorFile -Path $f.FullName }
$undeclared = @($parsed.Keys | Where-Object { -not $parsed[$_].CompletenessDeclared } | Sort-Object)
Check 'K7 every shipped collector states completeness: in its header' ($undeclared.Count -eq 0) ($undeclared -join ', ')
Check 'K7 NC the check sees a shipped collector whose line is removed (a copy without it is not declared)' ((Read-MggCollectorFile -Path (New-Collector 'graph-users' @((Get-Content -LiteralPath (Join-Path $root 'collectors\graph-users.ps1')) | Select-Object -Skip 1 -First 12 | Where-Object { $_ -notmatch '^(completeness|shrinkMin)' -and $_ -ne '#>' }) 'param($Item, $Context)' '')).CompletenessDeclared -eq $false)
$wrongKind = @($parsed.Keys | Where-Object { ($parsed[$_].Shape -eq 'visit') -ne ($parsed[$_].Completeness -eq 'loop') } | Sort-Object)
Check 'K8 every visit collector is a loop and nothing else is' ($wrongKind.Count -eq 0) ($wrongKind -join ', ')
Check 'K8 the large groups-with-members feed is rolling; the licensing groups with their members are a list' ($parsed['graph-groups'].Completeness -eq 'rolling' -and $parsed['graph-groups'].Shape -eq 'delta' -and $parsed['graph-licensing-groups'].Completeness -eq 'list')
$rolling = @($parsed.Keys | Where-Object { $parsed[$_].Completeness -eq 'rolling' })
$rollingExpected = @('graph-app-audit-entries', 'graph-app-token-issues', 'graph-directory-audit-licences', 'graph-groups')
Check 'K8 the only rolling feeds are the groups feed and the deltas that grow with a cursor (the licence audit log, the application audit entries, the application token issues)' ((($rolling | Sort-Object) -join ',') -ceq ($rollingExpected -join ',')) ($rolling -join ', ')
$tight = @{ 'graph-users' = @(90, 30); 'exo-mailboxes' = @(90, 30); 'graph-licensing-groups' = @(90, 30); 'graph-user-licenses' = @(80, 30); 'graph-licenses' = @(80, 10) }
$bad = @(foreach ($n in $tight.Keys) { $p = $parsed[$n]; if ($p.ShrinkMinPercent -ne $tight[$n][0] -or $p.ShrinkMinRows -ne $tight[$n][1]) { "$n=$($p.ShrinkMinPercent)/$($p.ShrinkMinRows)" } })
Check 'K9 the lists whose shortfall is an incident (users, user licences, subscriptions, licensing groups, mailboxes) carry a tight limit, much tighter than the engine 50' ($bad.Count -eq 0) ($bad -join ', ')
# the four Power BI admin lists are short (short lists): the engine's 50 percent, but judged from a previous load of one row, so an empty list after rows is held
$small = @('powerbi-capacities', 'powerbi-published-to-web', 'powerbi-scan', 'powerbi-shared-to-org')
$badSmall = @(foreach ($n in $small) { $p = $parsed[$n]; if ($p.Completeness -cne 'list' -or $p.ShrinkMinPercent -ne 50 -or $p.ShrinkMinRows -ne 1) { "$n=$($p.ShrinkMinPercent)/$($p.ShrinkMinRows)" } })
Check 'K9 the four Power BI admin lists carry 50 percent judged from one row (an empty list after rows is held, not stored)' ($badSmall.Count -eq 0) ($badSmall -join ', ')
$others = @($parsed.Keys | Where-Object { $_ -notin $tight.Keys -and $_ -notin $small -and $null -ne $parsed[$_].ShrinkMinPercent } | Sort-Object)
Check 'K9 NC no other shipped collector carries a limit, except the service-issues window where the guard is off on purpose' ($others.Count -eq 1 -and $others[0] -eq 'graph-service-issues' -and $parsed['graph-service-issues'].ShrinkMinPercent -eq 0) ($others -join ', ')
$looser = @($tight.Keys | Where-Object { $parsed[$_].ShrinkMinPercent -le 50 })
Check 'K9 NC every tight limit is above the engine default of 50 percent' ($looser.Count -eq 0) ($looser -join ', ')

# ------------------------------------------------------------ B: row buffer
$e = try { Write-MggRow -Table Demo_A -Row @{ a = 1 }; '' } catch { $_.Exception.Message }
Check 'B1 Write-MggRow outside a run is an error' ($e -match 'no collector is running') $e

$c = New-Sweep 'foreach ($i in 1..3) { Write-MggRow -Table Demo_A -Row @{ N = $i } }; Write-MggRow -Table Demo_B -Row @{ X = "b" }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'B2 without -OnFlush everything is buffered: outcome Done, rows and counts per table' ($r.outcome -eq 'Done' -and $null -eq $r.error -and
    $r.rows['Demo_A'].Count -eq 3 -and $r.rows['Demo_B'].Count -eq 1 -and $r.counts['Demo_A'] -eq 3 -and $r.counts['Demo_B'] -eq 1) "$($r.outcome) $($r.error)"
Check 'B2 rows keep order and values' (($r.rows['Demo_A'] | ForEach-Object { $_['N'] }) -join ',' -eq '1,2,3' -and $r.rows['Demo_B'][0]['X'] -eq 'b')
$e = try { Write-MggRow -Table Demo_A -Row @{ a = 1 }; '' } catch { $_.Exception.Message }
Check 'B2 the buffer is closed again after the run' ($e -match 'no collector is running') $e

$c = New-Sweep 'Write-MggRow -Table Demo_A -Row @{ N = 1 }; Write-MggRow -Table Demo_Other -Row @{ N = 2 }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'B3 writing to an undeclared table: outcome Error, message names the table' ($r.outcome -eq 'Error' -and $r.error -match "table 'Demo_Other' is not declared") "$($r.outcome) $($r.error)"
Check 'B3 buffered rows are discarded on a non-Done outcome' ($r.rows['Demo_A'].Count -eq 0 -and $r.counts['Demo_A'] -eq 0)

$c = New-Sweep 'Write-MggRow -Table demo_a -Row @{ N = 1 }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'B4 table name is matched case-insensitively and stored as declared' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1 -and @($r.rows.Keys | Where-Object { $_ -ceq 'demo_a' }).Count -eq 0) "$($r.outcome) $($r.error)"

$c = New-Sweep 'Write-MggRow -Table Demo_A -Row "text"'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'B5 a row that is not a hashtable: outcome Error' ($r.outcome -eq 'Error' -and $r.error -match 'must be a hashtable') "$($r.outcome) $($r.error)"

$c = New-Sweep '$h = @{ N = 1 }; Write-MggRow -Table Demo_A -Row $h; $h.N = 2; Write-MggRow -Table Demo_A -Row $h'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'B6 a reused hashtable gives two independent rows' ($r.rows['Demo_A'].Count -eq 2 -and $r.rows['Demo_A'][0]['N'] -eq 1 -and $r.rows['Demo_A'][1]['N'] -eq 2)

$c = New-Sweep '"noise"; 42; Write-MggRow -Table Demo_A -Row @{ N = 1 }; @{ more = "noise" }'
$out = @(Invoke-MggCollectorItem -Collector $c -Item $null -Context @{})
Check 'B7 the output stream of the collector is ignored (one result object)' ($out.Count -eq 1 -and $out[0].outcome -eq 'Done' -and $out[0].rows['Demo_A'].Count -eq 1) "count=$($out.Count)"

$c = New-Sweep 'Write-MggRow -Table Demo_A -Row ([ordered]@{ Keys = "k"; Values = "v"; Count = 7; Name = "n" })'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
$cols = @($r.rows['Demo_A'][0].GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ','
Check 'B8 columns named Keys, Values and Count are ordinary columns' ($r.outcome -eq 'Done' -and $cols -eq 'Keys=k,Values=v,Count=7,Name=n') "$($r.outcome) $($r.error) $cols"

# ------------------------------------------------------------ F: flushing
$script:flushes = [System.Collections.Generic.List[object]]::new()
$onFlush = { param($table, $rows) $script:flushes.Add(@{ table = $table; n = @($rows).Count; first = $rows[0]['N'] }) }
$five = 'foreach ($i in 1..5) { Write-MggRow -Table Demo_A -Row @{ N = $i } }; Write-MggRow -Table Demo_B -Row @{ N = 99 }'
$r = Invoke-MggCollectorItem -Collector (New-Sweep $five) -Item $null -Context @{} -OnFlush $onFlush -FlushAt 2
Check 'F1 -FlushAt 2, five rows: two flushes of two rows, in order' ($script:flushes.Count -eq 2 -and $script:flushes[0].n -eq 2 -and $script:flushes[1].n -eq 2 -and
    $script:flushes[0].table -eq 'Demo_A' -and $script:flushes[0].first -eq 1 -and $script:flushes[1].first -eq 3) "flushes=$($script:flushes.Count)"
Check 'F1 rows holds what was not flushed, counts everything' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1 -and $r.rows['Demo_A'][0]['N'] -eq 5 -and
    $r.rows['Demo_B'].Count -eq 1 -and $r.counts['Demo_A'] -eq 5 -and $r.counts['Demo_B'] -eq 1) "left=$($r.rows['Demo_A'].Count) count=$($r.counts['Demo_A'])"
$script:flushes.Clear()
$r = Invoke-MggCollectorItem -Collector (New-Sweep $five) -Item $null -Context @{} -FlushAt 2
Check 'F1 NC without -OnFlush nothing is flushed, all five rows are returned' ($script:flushes.Count -eq 0 -and $r.rows['Demo_A'].Count -eq 5)
$script:flushes.Clear()
$r = Invoke-MggCollectorItem -Collector (New-Sweep $five) -Item $null -Context @{} -OnFlush $onFlush
Check 'F1 NC default -FlushAt (500): five rows are not flushed' ($script:flushes.Count -eq 0 -and $r.rows['Demo_A'].Count -eq 5)

$script:flushes.Clear()
$c = New-Sweep 'foreach ($i in 1..5) { Write-MggRow -Table Demo_A -Row @{ N = $i } }; throw "page 3 failed"'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{} -OnFlush $onFlush -FlushAt 2
Check 'F2 failure after flushes: Error, the rest dropped, counts = rows already flushed' ($r.outcome -eq 'Error' -and $r.error -match 'page 3 failed' -and
    $r.rows['Demo_A'].Count -eq 0 -and $r.counts['Demo_A'] -eq 4 -and $script:flushes.Count -eq 2) "$($r.outcome) counts=$($r.counts['Demo_A'])"

$c = New-Sweep 'foreach ($i in 1..3) { Write-MggRow -Table Demo_A -Row @{ N = $i } }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{} -OnFlush { param($table, $rows) throw 'sink is down' } -FlushAt 2
Check 'F3 a failing sink ends the run as Error' ($r.outcome -eq 'Error' -and $r.error -match 'sink is down') "$($r.outcome) $($r.error)"

# ------------------------------------------------------------ O: outcomes, item, context
$c = New-Sweep 'Write-MggRow -Table Demo_A -Row @{ Key = $Item.key; Attempt = $Item.attempt; Tenant = $Context.tenant.name; Setting = $Context.settings.limit; Feed = $Context.feed }'
$r = Invoke-MggCollectorItem -Collector $c -Item @{ key = 'https://contoso.sharepoint.com/sites/a'; attempt = 2 } -Context @{ tenant = @{ name = 'contoso' }; feed = 'demo-sweep'; settings = @{ limit = 7 } }
$row = $r.rows['Demo_A'][0]
Check 'O1 $Item and $Context reach the code' ($r.outcome -eq 'Done' -and $row['Key'] -eq 'https://contoso.sharepoint.com/sites/a' -and $row['Attempt'] -eq 2 -and $row['Tenant'] -eq 'contoso' -and $row['Setting'] -eq 7 -and $row['Feed'] -eq 'demo-sweep') "$($r.outcome) $($r.error)"
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Row @{ IsNull = ($null -eq $Item) }') -Item $null -Context @{}
Check 'O1 a sweep gets $Item = $null' ($r.rows['Demo_A'][0]['IsNull'] -eq $true)

$c = New-Sweep 'Write-MggRow -Table Demo_A -Row @{ N = 1 }; Stop-MggItem -Fail "not a site URL"; Write-MggRow -Table Demo_A -Row @{ N = 2 }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O2 Stop-MggItem -Fail: outcome Fail with the message, rows discarded' ($r.outcome -eq 'Fail' -and $r.error -match 'not a site URL' -and $r.rows['Demo_A'].Count -eq 0) "$($r.outcome) $($r.error)"
$c = New-Sweep 'Stop-MggItem -Retry -AfterSec 45 "busy"'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O2 Stop-MggItem -Retry -AfterSec 45: outcome Retry, retryAfterSec 45' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 45 -and $r.error -match 'busy') "$($r.outcome) $($r.retryAfterSec)"
$c = New-Sweep 'throw "boom"'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O2 any other exception: outcome Error with the message' ($r.outcome -eq 'Error' -and $r.error -match 'boom') "$($r.outcome) $($r.error)"
$c = New-Sweep 'Get-Item -LiteralPath "Z:\no\such\path\mgg"'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O2 a non-terminating error stops the item ($ErrorActionPreference = Stop)' ($r.outcome -eq 'Error' -and $r.error) "$($r.outcome)"
$c = New-Sweep 'Write-MggRow -Table Demo_A -Row @{ N = 1 }; return; Write-MggRow -Table Demo_A -Row @{ N = 2 }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O2 NC return ends the code as Done and keeps the rows' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1)

$c = New-Sweep '$script:leak = 1; $helperValue = 5; function Get-Helper { 6 }; Write-MggRow -Table Demo_A -Row @{ N = (Get-Helper) }'
$r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O3 helper functions of a collector work and do not leak to the caller' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'][0]['N'] -eq 6 -and -not (Get-Command Get-Helper -ErrorAction SilentlyContinue) -and $null -eq $helperValue)

$c = New-Sweep 'Write-MggRow -Table Demo_A -Row @{ N = 1 }'
$r1 = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
$r2 = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{}
Check 'O4 the same collector object runs twice with a fresh buffer each time' ($r1.rows['Demo_A'].Count -eq 1 -and $r2.rows['Demo_A'].Count -eq 1 -and $r2.counts['Demo_A'] -eq 1)

# ------------------------------------------------------------ P: Write-MggRow pipeline input (more in Test-Exo.ps1)
$r = Invoke-MggCollectorItem -Collector (New-Sweep '1..3 | ForEach-Object { [pscustomobject]@{ N = $_; Id = [guid]"11111111-2222-3333-4444-555555555555" } } | Write-MggRow -Table Demo_A') -Item $null -Context @{}
Check 'P1 objects from the pipeline: one row each, Guid as text' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 3 -and $r.rows['Demo_A'][2]['N'] -eq 3 -and $r.rows['Demo_A'][0]['Id'] -ceq '11111111-2222-3333-4444-555555555555') "$($r.outcome) $($r.error)"
$r = Invoke-MggCollectorItem -Collector (New-Sweep '@{ N = 1 } | Write-MggRow -Table Demo_A') -Item $null -Context @{}
Check 'P2 a hashtable from the pipeline is one row' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1 -and $r.rows['Demo_A'][0]['N'] -eq 1)

# ------------------------------------------------------------ D: the delta shape (header rules, -Removed, Reset-MggState); the store side is in Test-Delta.ps1
$deltaHeader = @('name: demo-delta', 'shape: delta', 'connector: graph', 'cadenceMinutes: 60', 'tables: Demo_G, Demo_M',
                 'identity: Demo_G(id), Demo_M(groupId, memberId)', 'description: A demo.')
$c = Read-MggCollectorFile -Path (New-Collector 'demo-delta' $deltaHeader '1')
Check 'D1 delta header: shape delta, no keys, identity per table as column lists' ($c.Shape -eq 'delta' -and $null -eq $c.Keys -and ($c.Identity['Demo_G'] -join ',') -eq 'id' -and ($c.Identity['Demo_M'] -join ',') -eq 'groupId,memberId' -and $c.Identity.Count -eq 2) ($c.Identity | ConvertTo-Json -Compress)
Check 'D1 a sweep has no identity' ($null -eq (Read-MggCollectorFile -Path (New-Collector 'demo-sweep' $sweepHeader '1')).Identity)
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' $null) '1')
Check 'D2 a delta collector without identity throws' ($e -match "needs 'identity'") $e
$e = Read-Error (New-Collector 'demo-sweep' ($sweepHeader + 'identity: Demo_A(id), Demo_B(id)') '1')
Check 'D2 identity on a sweep throws' ($e -match 'identity is for delta collectors only') $e
$e = Read-Error (New-Collector 'demo-visit' ($visitHeader + 'identity: Demo_V(id)') '1')
Check 'D2 identity on a visit throws' ($e -match 'identity is for delta collectors only') $e
$e = Read-Error (New-Collector 'demo-delta' ($deltaHeader + 'keys: SELECT 1 AS ItemKey') '1')
Check 'D2 keys on a delta collector throws' ($e -match 'keys is for visit collectors only') $e
$e = Read-Error (New-Collector 'demo-delta' ($deltaHeader + 'uri: /groups/delta') '')
Check 'D2 uri on a delta collector throws (it has code)' ($e -match 'has code') $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(id)') '1')
Check 'D3 a table of tables without identity throws, naming the table' ($e -match "does not name table 'Demo_M'") $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(id), Demo_M(a), Other_T(id)') '1')
Check 'D3 an identity for a table that is not in tables throws' ($e -match "table 'Other_T', which is not in tables") $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(id), Demo_M(a), Demo_G(id)') '1')
Check 'D3 a table twice in identity throws' ($e -match 'twice') $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(id, ID), Demo_M(a)') '1')
Check 'D3 the same column twice in one identity throws (names are matched ignoring case)' ($e -match 'lists a column twice') $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(), Demo_M(a)') '1')
Check 'D3 an empty column list throws' ($e -match 'does not match') $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G(1id), Demo_M(a)') '1')
Check 'D3 a column name that is not a column name throws' ($e -match 'does not match') $e
$e = Read-Error (New-Collector 'demo-delta' (Edit-Header $deltaHeader 'identity' 'Demo_G id, Demo_M a') '1')
Check 'D3 text that is not Table(col, col) throws' ($e -match 'identity must look like') $e
$e = Read-Error (New-Collector 'demo-delta' $deltaHeader '1' -Param '')
Check 'D3 a delta collector needs the param block like the others' ($e -match 'must start with param') $e

function New-Delta([string]$Body) { Read-MggCollectorFile -Path (New-Collector 'demo-delta' $deltaHeader $Body) }
$r = Invoke-MggCollectorItem -Collector (New-Delta 'Write-MggRow -Table Demo_G -Row @{ id = ''g1'' } -Removed; Write-MggRow -Table Demo_G -Row @{ id = ''g2''; n = 1 }') -Item $null -Context @{}
Check 'D4 Write-MggRow -Removed puts the reserved key _Removed = 1 into that row only (the sink stores it)' ($r.outcome -eq 'Done' -and $r.rows['Demo_G'][0]['_Removed'] -eq 1 -and $r.rows['Demo_G'][0]['id'] -eq 'g1' -and -not $r.rows['Demo_G'][1].Contains('_Removed')) ($r.rows['Demo_G'] | ConvertTo-Json -Compress)
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Row @{ id = 1 } -Removed') -Item $null -Context @{}
Check 'D4 -Removed in a sweep is an error' ($r.outcome -eq 'Error' -and $r.error -match 'for delta collectors') "$($r.outcome) $($r.error)"
$ctx = @{ state = @{ deltaLink = 'old' } }
$r = Invoke-MggCollectorItem -Collector (New-Delta '$Context.state.deltaLink = ''new''; $Context.state.pages = 2; Write-MggRow -Table Demo_G -Row @{ id = ''g1'' }') -Item $null -Context $ctx
Check 'D5 the code changes $Context.state in place: the caller sees it afterwards' ($r.outcome -eq 'Done' -and $ctx.state.deltaLink -eq 'new' -and $ctx.state.pages -eq 2)
$r = Invoke-MggCollectorItem -Collector (New-Delta 'Write-MggRow -Table Demo_G -Row @{ id = ''g1'' }; Reset-MggState -Because ''HTTP 410 gone''') -Item $null -Context @{ state = @{} }
Check 'D6 Reset-MggState: outcome Fail, resetState true, the reason is kept, buffered rows are dropped' ($r.outcome -eq 'Fail' -and $r.resetState -eq $true -and $r.error -eq 'HTTP 410 gone' -and $r.rows['Demo_G'].Count -eq 0) "$($r.outcome) $($r.error)"
$r = Invoke-MggCollectorItem -Collector (New-Delta 'try { Reset-MggState } catch { throw }') -Item $null -Context @{ state = @{} }
Check 'D6 Reset-MggState still works when the collector''s own catch rethrows it' ($r.resetState -eq $true -and $r.error -eq 'the delta state is no longer valid')
$r = Invoke-MggCollectorItem -Collector (New-Delta 'throw ''something else''') -Item $null -Context @{ state = @{} }
Check 'D6 any other exception is an ordinary Error, no reset' ($r.outcome -eq 'Error' -and $r.resetState -eq $false)
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Reset-MggState') -Item $null -Context @{}
Check 'D6 Reset-MggState in a sweep is an error, no reset' ($r.outcome -eq 'Error' -and $r.resetState -eq $false -and $r.error -match 'for delta collectors') "$($r.outcome) $($r.error)"
Check 'D7 Test-MggDeltaExpired: text with syncStateNotFound or resyncRequired is an expired link, other text is not' ((Test-MggDeltaExpired ([Exception]::new('not found {"error":{"code":"syncStateNotFound"}}'))) -and (Test-MggDeltaExpired ([Exception]::new('HTTP 400 {"error":{"code":"resyncRequired"}}'))) -and -not (Test-MggDeltaExpired ([Exception]::new('HTTP 404 Request_ResourceNotFound'))))

# ---- K: key fields of a row (Write-MggRow -Require), names that differ only in letter case (Set-MggRowField), the code of an error (Test-MggDeltaExpired)
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Require Id -Row @{ Id = "a"; N = 1 }') -Item $null -Context @{}
Check 'K1 -Require: a row that has the field with a value is written' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'].Count -eq 1) "$($r.outcome) $($r.error)"
foreach ($case in @(@('missing', '@{ N = 1 }'), @('null', '@{ Id = $null }'), @('empty text', '@{ Id = "" }'), @('white space', '@{ Id = "  " }'))) {
    $r = Invoke-MggCollectorItem -Collector (New-Sweep "Write-MggRow -Table Demo_A -Require Id -Row $($case[1])") -Item $null -Context @{}
    Check "K1 -Require: a row whose key field is $($case[0]) fails the load, the message names the field and the table, and nothing is kept" ($r.outcome -eq 'Error' -and $r.error -match "key field 'Id'" -and $r.error -match "table 'Demo_A'" -and $r.rows['Demo_A'].Count -eq 0) "$($r.outcome) $($r.error)"
}
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Require Id -Row @{ id = "lower"; N = 1 }') -Item $null -Context @{}
Check 'K1 NC the field is found whatever the case of the name (id for Id)' ($r.outcome -eq 'Done')
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Require Id -Row @{ Id = 0 }') -Item $null -Context @{}
Check 'K1 NC the number 0 is a value, not an empty key' ($r.outcome -eq 'Done')
$r = Invoke-MggCollectorItem -Collector (New-Sweep ('Write-MggNote "first run"' + "`n" + 'Write-MggNote "gap" -Level WARN' + "`n" + 'Write-MggRow -Table Demo_A -Row @{ Id = "a" }')) -Item $null -Context @{}
Check 'K5 Write-MggNote: the notes come back in the result in order, with their level (INFO by default), and the row is written' ($r.outcome -eq 'Done' -and @($r.notes).Count -eq 2 -and $r.notes[0].level -ceq 'INFO' -and $r.notes[0].message -ceq 'first run' -and $r.notes[1].level -ceq 'WARN' -and $r.rows['Demo_A'].Count -eq 1) ($r.notes | ConvertTo-Json -Compress)
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggRow -Table Demo_A -Row @{ Id = "a" }') -Item $null -Context @{}
Check 'K5 NC a collector that writes no note has an empty notes list' ($r.outcome -eq 'Done' -and @($r.notes).Count -eq 0)
$r = Invoke-MggCollectorItem -Collector (New-Sweep 'Write-MggNote "x" -Level ERROR') -Item $null -Context @{}
Check 'K5 a level other than INFO or WARN is refused (the load fails)' ($r.outcome -eq 'Error')
$r = Invoke-MggCollectorItem -Collector (New-Sweep ('$row = [ordered]@{}' + "`n" + 'foreach ($e in @(@("Id", "first"), @("id", "second"), @("ID", "third"), @("N", 1))) { if ($row.Contains($e[0])) { Set-MggRowField $row $e[0] $e[1] } else { $row[$e[0]] = $e[1] } }' + "`n" + 'Write-MggRow -Table Demo_A -Row $row')) -Item $null -Context @{}
$cc = @($r.caseClash)
Check 'K2 a second name that differs only in letter case: the first value is kept, nothing is silently overwritten' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'][0]['Id'] -eq 'first' -and $r.rows['Demo_A'][0].Count -eq 2) "$($r.outcome) $($r.error) $($r.rows['Demo_A'][0] | ConvertTo-Json -Compress)"
Check 'K2 ... and it is counted: the result names the key (the first spelling that clashed) and the count (2: id and ID)' ($cc.Count -eq 1 -and $cc[0].name -ceq 'id' -and $cc[0].count -eq 2) ($cc | ConvertTo-Json -Compress)
$r = Invoke-MggCollectorItem -Collector (New-Sweep ('$row = [ordered]@{}' + "`n" + 'foreach ($e in @(@("Id", "first"), @("Id", "again"))) { if ($row.Contains($e[0])) { Set-MggRowField $row $e[0] $e[1] } else { $row[$e[0]] = $e[1] } }' + "`n" + 'Write-MggRow -Table Demo_A -Row $row')) -Item $null -Context @{}
Check 'K2 NC the SAME name twice is written over as before and is no clash' ($r.rows['Demo_A'][0]['Id'] -eq 'again' -and @($r.caseClash).Count -eq 0)
$r = Invoke-MggCollectorItem -Collector (New-Sweep ('$d = [System.Collections.Generic.Dictionary[string, object]]::new()' + "`n" + '$d["a"] = 1; $d["A"] = 2; $d["b"] = 3' + "`n" + 'Write-MggRow -Table Demo_A -Row $d')) -Item $null -Context @{}
Check 'K2 a row handed over as a case-sensitive dictionary with a and A: a is kept, A is counted, not written over it' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'][0]['a'] -eq 1 -and $r.rows['Demo_A'][0].Count -eq 2 -and @($r.caseClash).Count -eq 1 -and @($r.caseClash)[0].name -ceq 'A') "$($r.outcome) $($r.error) $(@($r.caseClash) | ConvertTo-Json -Compress)"

# a header-only collector (uri): the rows are rebuilt by Invoke-MggUriSweep; a fake Get-MggAll hands it one object with Id and id
$uriHeader = @('name: demo-uri', 'shape: sweep', 'connector: graph', 'cadenceMinutes: 1440', 'tables: Demo_A', 'require: id', 'uri: /things?$select=id,name')
$uriCol = Read-MggCollectorFile -Path (New-Collector 'demo-uri' $uriHeader '' '')
Check 'K3 the header key require is read' (($uriCol.Require -join ',') -eq 'id') ($uriCol.Require -join ',')
$global:KFakeBody = $null
function global:Get-MggAll { param($Connector, $Uri, $SiteUrl, [scriptblock]$OnPage, $Result) $null = & $OnPage @(, $global:KFakeBody); 1 }
try {
    $global:KFakeBody = ('{"Id":"upper","id":"lower","name":"n"}' | ConvertFrom-Json -AsHashtable)
    $r = Invoke-MggCollectorItem -Collector $uriCol -Item $null -Context @{ settings = @{} }
    Check 'K3 a JSON object with Id and id (a case-sensitive hashtable): the uri sweep keeps the first, counts the second' ($r.outcome -eq 'Done' -and $r.rows['Demo_A'][0]['Id'] -eq 'upper' -and @($r.caseClash).Count -eq 1 -and @($r.caseClash)[0].name -ceq 'id') "$($r.outcome) $($r.error) $($r.rows['Demo_A'][0] | ConvertTo-Json -Compress)"
    $global:KFakeBody = ('{"name":"no key here"}' | ConvertFrom-Json -AsHashtable)
    $r = Invoke-MggCollectorItem -Collector $uriCol -Item $null -Context @{ settings = @{} }
    Check 'K3 a header-only collector with require: a row without its key fails the load and names the field' ($r.outcome -eq 'Error' -and $r.error -match "key field 'id'" -and $r.rows['Demo_A'].Count -eq 0) "$($r.outcome) $($r.error)"
}
finally { Remove-Item function:global:Get-MggAll -ErrorAction SilentlyContinue; if (-not $standIns) { Import-Module $httpModule -Force -DisableNameChecking } }

# the delta resync reads the error code the HTTP module parsed, not the text of the answer
if (-not $standIns) {
    $http = Get-Module Mgg.Http
    $e1 = & $http { New-MggHttpError 'graph' 400 'Terminal' 'GET' 'https://graph.microsoft.com/v1.0/groups/delta' 'HTTP 400 {"error":{"code":"resyncRequired"}}' 0 'resyncRequired' }
    Check 'K4 Test-MggDeltaExpired: an HTTP error whose parsed code is resyncRequired (status 400) is an expired link' (Test-MggDeltaExpired $e1)
    $e2 = & $http { New-MggHttpError 'graph' 400 'Terminal' 'GET' 'https://graph.microsoft.com/v1.0/groups/delta' 'HTTP 400 syncStateNotFound mentioned in the text of the answer only' 0 'invalidRequest' }
    Check 'K4 NC an HTTP error whose TEXT mentions syncStateNotFound but whose code is something else is not an expired link' (-not (Test-MggDeltaExpired $e2))
    $e3 = & $http { New-MggHttpError 'graph' 410 'Terminal' 'GET' 'https://graph.microsoft.com/v1.0/groups/delta' 'gone' 0 '' }
    Check 'K4 NC status 410 is an expired link whatever the code' (Test-MggDeltaExpired $e3)
}
} finally {
    if ($standIns) { Remove-Item function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
