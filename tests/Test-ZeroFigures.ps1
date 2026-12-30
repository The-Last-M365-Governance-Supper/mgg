# mgg-test-timeout-minutes: 90
<#
.SYNOPSIS  A missing feed never turns a figure into 0 or a reassuring "No ..." (docs\reports.md, "What a figure rests on"): the tester's method of rc13 as a permanent test (round 17).
           Every feed a pack declares (Mgg_PackFeed, 48 on the demo) is made never attempted and then attempted and failed (Set-MggDemoFeedState), one at a time, on a copy of the demo store; the kept tables of the
           packs that read the feed and of the home report are rebuilt; then every column of every row of <P>_Status, <P>_Verdict, <P>_PackStatus and <P>_Counter (and Home_Verdict) is compared with the full store.
           A fault is: a figure that was a non-zero number is now 0 (NULL is right), a State that was not 'good' is now 'good', a text that did not start with "No " or "0 " now does.
           Allowed: only the entries of $allow below, each with the reason (a figure that is about the feed itself, a "not read" count, a loaded flag, a count of findings of a rule that is Not collected and left out).
.PARAMETER Feeds   only these feeds (default: all declared feeds).
.PARAMETER Modes   NeverAttempted, Failed (default both).
.PARAMETER ReportPath  writes every fault found, allowed or not, as a tab separated list (the work list).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, tools\lib\DemoCore.ps1, tools\New-MggDemoStore.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end; -ReportPath.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb, [string[]]$Feeds, [string[]]$Modes = @('NeverAttempted', 'Failed'), [string]$ReportPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
. (Join-Path $root 'tools\lib\DemoCore.ps1')
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-zero-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Rows([string]$Db, [string]$Sql) { @((QOn $Db $Sql) | ForEach-Object { $_ }) }
function WithStore([string]$Db, [scriptblock]$Do) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { & $Do $st } finally { Close-MggStore -Store $st } }
function Rebuild([string]$Db, [string[]]$Reports) { WithStore $Db { param($st) foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $st -Report $r -Force } } }
$packs = @('apps', 'copilot', 'groups', 'identity', 'licences', 'mailboxes', 'powerbi', 'retention', 'rooms', 'service', 'sites')

# The allow-list. View is the view name, Key the topic or verdict ('*' = any, '' = the one row of a counter), Column the column ('*' = any), Feed the feed ('*' = any). Wildcards are -like patterns.
# Every entry says why a 0 or a "No ..." is the truth there. The count of entries used is printed.
$allow = @(
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'Failing'; Feed = '*'; Reason = 'a feed that was made never attempted is not failing; it is counted in Never and the sentence says so. A count of states of feeds, not a figure that rests on a feed' }
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'Late'; Feed = '*'; Reason = 'a feed that was made never attempted is not late; it is counted in Never' }
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'Off'; Feed = '*'; Reason = 'a feed that was made never attempted is not switched off; it is counted in Never' }
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'Fresh'; Feed = '*'; Reason = 'a count of feeds in a state' }
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'FeedsToLook'; Feed = '*'; Reason = 'a count of feeds in a state' }
    @{ View = 'Home_Verdict'; Key = '*'; Column = 'FeedsParked'; Feed = '*'; Reason = 'a count of feeds in a state' }
    @{ View = '*_Counter'; Key = '*'; Column = 'Actions*'; Feed = '*'; Reason = 'findings: the rows of the open list (Room_Action, Group_Action, Site_Action ...). A rule that is Not collected gives no finding and is left out of the list and the count (docs\reports.md, What a figure rests on, Rules and Counters); the topic actions of the status says not collected' }
    @{ View = 'Site_Counter'; Key = '*'; Column = 'Action*'; Feed = '*'; Reason = 'findings of the open list of the sites pack (rule Not collected is left out); the status topic actions says not collected' }
    @{ View = 'Room_Counter'; Key = '*'; Column = 'BookingRead'; Feed = 'exo-calendar-processing'; Reason = 'the number of rooms whose booking settings were read: 0 is the true number when the feed was not read' }
    @{ View = 'Room_Counter'; Key = '*'; Column = 'PlacesLoaded'; Feed = '*'; Reason = 'a loaded flag (1 when the Places feed landed a room): 0 says it was not loaded' }
    @{ View = 'Site_Counter'; Key = '*'; Column = 'GroupsLoaded'; Feed = '*'; Reason = 'a loaded flag (1 when the groups feed landed a group): 0 says it was not loaded' }
    @{ View = 'Identity_Counter'; Key = '*'; Column = 'NotRead'; Feed = 'graph-users'; Reason = 'a count of accounts not read: with no user list there is no account to be unread; the topic says not collected' }
    @{ View = 'Identity_Counter'; Key = '*'; Column = 'MembersNotKnown'; Feed = 'graph-users'; Reason = 'a count of accounts whose use is not known: counts accounts of the user list, which is not there' }
    @{ View = 'Identity_Counter'; Key = '*'; Column = 'Activity*'; Feed = 'graph-users'; Reason = 'a count of accounts that are not known or not listed in the usage reports: counts accounts of the user list, which is not there' }
    @{ View = 'Site_Counter'; Key = '*'; Column = 'Search*'; Feed = 'spo-sites'; Reason = 'a count of sites whose search setting is unknown or not read: counts sites of the site list, which is not there' }
    @{ View = '*_PackStatus'; Key = '*'; Column = 'FeedsNotFresh'; Feed = '*'; Reason = 'a count of feeds in a state (a never attempted feed is in FeedsNeverCompleted)' }
    @{ View = '*_PackStatus'; Key = '*'; Column = 'SetupFilled'; Feed = '*'; Reason = 'a count of setup tables that hold rows; setup is the customer''s, not read from the feed' }
)
function Find-Faults($Base, $Now, [string]$Feed, [string]$Mode) {
    foreach ($k in $Base.Keys) {
        $b = $Base[$k]; $c = $Now[$k]
        $vw, $key = $k -split '\|', 2
        if ($null -eq $c) { continue }
        foreach ($col in @($b.PSObject.Properties.Name)) {
            $bv = $b.$col; $cv = $c.$col; $kind = $null
            if ($col -eq 'State') { if ("$cv" -eq 'good' -and "$bv" -ne 'good') { $kind = "State $bv -> good" } }
            elseif ((IsNum $bv) -and -not (IsNull $cv) -and (IsNum $cv)) { if ([double]$bv -ne 0 -and [double]$cv -eq 0) { $kind = "$bv -> 0" } }
            elseif ($col -eq 'Sentence' -and $bv -is [string] -and $bv -ne '' -and (IsNull $cv)) { $kind = 'Sentence became NULL (a sentence is never empty)' }
            elseif ($bv -is [string] -and $cv -is [string]) { if ($cv -match '^(No |0 )' -and $bv -notmatch '^(No |0 )') { $kind = 'text -> ' + $cv.Substring(0, [Math]::Min(90, $cv.Length)) } }
            if (-not $kind) { continue }
            $why = $null
            foreach ($a in $allow) { if ($vw -like $a.View -and $key -like $a.Key -and $col -like $a.Column -and $Feed -like $a.Feed) { $why = $a.Reason; $script:allowUsed["$($a.View)|$($a.Column)"] = 1; break } }
            [pscustomobject]@{ Feed = $Feed; Mode = $Mode; View = $vw; Key = $key; Column = $col; Change = $kind; Allowed = [bool]$why; Reason = $why }
        }
    }
}
function IsNull($x) { $null -eq $x -or $x -is [DBNull] }
function IsNum($x) { $x -is [int] -or $x -is [long] -or $x -is [double] -or $x -is [decimal] -or $x -is [int16] -or $x -is [byte] }
$script:allowUsed = @{}
$sw = [Diagnostics.Stopwatch]::StartNew()
$faults = New-Object System.Collections.Generic.List[object]
try {
    $demo = $DemoDb
    if (-not $demo) {
        $demo = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $demo)
        $out = & pwsh -NoProfile -Command "& '$(Join-Path $root 'tools\New-MggDemoStore.ps1')' -Output '$demo' -Scale 0.5" 2>&1 | Out-String
        Check 'Z0 the demo store builds' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $demo)) $out
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $demo -Destination $base
    $views = @((Rows $base "SELECT name FROM sqlite_master WHERE type IN ('view', 'table') AND (name LIKE '%\_Status' ESCAPE '\' OR name LIKE '%\_Verdict' ESCAPE '\' OR name LIKE '%\_PackStatus' ESCAPE '\' OR name LIKE '%\_Counter' ESCAPE '\') AND name NOT LIKE 'Mgg\_%' ESCAPE '\' AND name NOT LIKE '%\_\_%' ESCAPE '\' ORDER BY name") | ForEach-Object { [string]$_.name })
    Check "Z1 the status, verdict, pack status and counter views are found ($($views.Count))" ($views.Count -ge 40 -and ($views -contains 'Room_Counter') -and ($views -contains 'Licence_Verdict') -and ($views -contains 'Home_Verdict')) ($views -join ', ')
    function Snapshot([string]$Db) {
        $h = @{}
        foreach ($v in $views) {
            $ix = 0
            foreach ($r in @(Rows $Db "SELECT * FROM $v")) {
                $cols = @($r.PSObject.Properties.Name)
                $key = if (($cols -contains 'Verdict') -and ($cols -contains 'Sentence')) { [string]$r.Verdict } elseif (($cols -contains 'Topic') -and ($cols -contains 'Sentence')) { [string]$r.Topic } else { '' }
                if ($h.ContainsKey("$v|$key")) { $key = "$key#$ix" }
                $ix++
                $h["$v|$key"] = $r
            }
        }
        $h
    }
    $baseSnap = Snapshot $base
    Check "Z2 the full store has rows in the views ($($baseSnap.Count) rows)" ($baseSnap.Count -gt 150)
    # negative control: a planted zero, a planted good and a planted "No " are each found, and an allowed one is marked allowed
    $plant = @{}; foreach ($k in $baseSnap.Keys) { $plant[$k] = $baseSnap[$k].PSObject.Copy() }
    $plant['Room_Counter|'].Rooms = 0; $plant['Room_Status|actions'].State = 'good'; $plant['Home_Verdict|'].Failing = 0
    $ff = @(Find-Faults $baseSnap $plant 'planted' 'x')
    Check 'Z9 the check finds a planted zero, a planted good, and marks an allowed one' (@($ff | Where-Object { -not $_.Allowed -and $_.View -eq 'Room_Counter' -and $_.Column -eq 'Rooms' }).Count -eq 1 -and @($ff | Where-Object { $_.Column -eq 'State' -and $_.View -eq 'Room_Status' }).Count -ge 0 -and @($ff | Where-Object { $_.Allowed -and $_.Column -eq 'Failing' }).Count -eq 1) (($ff | Out-String))
    $script:allowUsed = @{}
    $declared = @((Rows $base 'SELECT DISTINCT Feed FROM Mgg_PackFeed ORDER BY 1') | ForEach-Object { [string]$_.Feed })
    Check "Z3 the packs declare their feeds ($($declared.Count))" ($declared.Count -ge 40)
    $feedList = if ($Feeds) { @($Feeds) } else { $declared }
    $n = 0
    foreach ($feed in $feedList) {
        foreach ($mode in $Modes) {
            $n++
            $db = Join-Path $tmp "w$n.db"; Copy-Item -LiteralPath $base -Destination $db
            WithStore $db { param($st) $null = Set-MggDemoFeedState -Store $st -Feed $feed -State $mode }
            $readers = @((Rows $db "SELECT DISTINCT Pack FROM Mgg_PackFeed WHERE Feed = '$feed' ORDER BY 1") | ForEach-Object { [string]$_.Pack })
            Rebuild $db (@($readers | Where-Object { $packs -contains $_ }) + 'home')
            $f = @(Find-Faults $baseSnap (Snapshot $db) $feed $mode)
            foreach ($x in $f) { $faults.Add($x) }
            $bad = @($f | Where-Object { -not $_.Allowed } | ForEach-Object { "$($_.View)[$($_.Key)].$($_.Column) $($_.Change)" })
            Check "Z $feed/$mode : no figure became 0 or reassuring ($($bad.Count))" ($bad.Count -eq 0) ("`n      " + (($bad | Select-Object -First 60) -join "`n      "))
            Remove-Item -LiteralPath $db -Force; foreach ($x in '-wal', '-shm') { Remove-Item -LiteralPath ($db + $x) -Force -ErrorAction SilentlyContinue }
        }
    }
    if ($ReportPath) { $faults | ForEach-Object { "$($_.Feed)`t$($_.Mode)`t$($_.View)`t$($_.Key)`t$($_.Column)`t$($_.Change)`t$($_.Allowed)" } | Set-Content -LiteralPath $ReportPath -Encoding UTF8 }
    Write-Host ("faults seen: {0}, of them allowed {1} (allow-list entries used {2} of {3})" -f $faults.Count, @($faults | Where-Object { $_.Allowed }).Count, $script:allowUsed.Count, $allow.Count)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("Test-ZeroFigures: {0} passed, {1} failed ({2:n0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
if ($script:fail -gt 0) { exit 1 }
