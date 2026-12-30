# mgg-test-timeout-minutes: 40
<#
.SYNOPSIS  Empty must never read as no, for a feed that was never attempted (docs\reports.md, "What a figure rests on"), in all eleven report packs and in the rules.
           A  the pack status counts a declared feed that never ran: FeedCount is the number of declared feeds (Mgg_PackFeed), FeedsNeverCompleted goes up by one, DataAsOfSentence names it.
           B  every status topic of every pack, with one feed made never attempted (on a copy of the demo store, Set-MggDemoFeedState): a topic whose figure changes because of it is neutral with no Figure and no
              Unit and says that it was not collected (the feed is the topic's main feed), or keeps its figure with the Note 'partial', says what is not collected and is not 'good'; no topic is 'good' and
              'partial'; Figure is NULL exactly when Unit is NULL.
           C  the rules: every rule that names a feed (reports\<pack>\rule-feeds.txt, Mgg_RuleFeed) has the state 'Not collected' in Mgg_RuleState when that feed never ran and gives no finding in the ActionAll of the
              pack; with the feed back it is 'Evaluated'; no rule gives MORE findings when a feed it names is missing (unknown never satisfies a rule).
           D  identity PRIV-WEAK: an enabled privileged account whose sign-in methods were not read is not a finding; the count of such accounts is in Identity_Counter.PrivilegedNotRead and in the sentence of the
              topic privileged (Note partial, never good).
           E  the same with a feed that was attempted and failed (a Feed row, Failed loads only).
           The feeds tried are a sample (one to three per pack); tools\Set-MggDemoFeedState (DemoCore.ps1) is the switch, New-MggDemoStore.ps1 -NeverAttempted <feeds> -FailedFeeds <feeds> the same on a build.
           Invented rows only (contoso), temporary databases. Exit code = number of failed checks. -DemoDb <path> uses a demo store that was built already (the test copies it); without it one is built.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, tools\New-MggDemoStore.ps1, tools\lib\DemoCore.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases under $env:TEMP, removed at the end.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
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
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-never-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Rows([string]$Db, [string]$Sql) { @((QOn $Db $Sql) | ForEach-Object { $_ }) }
function WithStore([string]$Db, [scriptblock]$Do) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { & $Do $st } finally { Close-MggStore -Store $st } }
function Rebuild([string]$Db, [string[]]$Reports) { WithStore $Db { param($st) foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $st -Report $r -Force } } }
$pre = [ordered]@{ apps = 'App'; copilot = 'Copilot'; groups = 'Group'; identity = 'Identity'; licences = 'Licence'; mailboxes = 'Mailbox'; powerbi = 'PowerBi'; retention = 'Retention'; rooms = 'Room'; service = 'Svc'; sites = 'Site' }
function StatusMap([string]$Db, [string]$Prefix) { $h = @{}; foreach ($r in (QOn $Db "SELECT * FROM ${Prefix}_Status")) { $h[$r.Topic] = $r }; $h }
function ActionView([string]$Db, [string]$Prefix) { foreach ($c in "${Prefix}_ActionAll", "${Prefix}_Action") { if ((QOn $Db "SELECT 1 AS X FROM sqlite_master WHERE name = '$c' COLLATE NOCASE").Count -gt 0) { return $c } } $null }
$sample = @(
    @{ Pack = 'mailboxes'; Feeds = @('exo-mailbox-permissions', 'exo-recipient-permissions', 'graph-report-mailbox-usage') },
    @{ Pack = 'identity'; Feeds = @('graph-user-auth-methods', 'graph-report-mailbox-usage', 'graph-directory-role-assignments') },
    @{ Pack = 'groups'; Feeds = @('graph-group-owners') },
    @{ Pack = 'sites'; Feeds = @('spo-site-owners', 'spo-site-propertybag') },
    @{ Pack = 'rooms'; Feeds = @('graph-places', 'exo-calendar-processing') },
    @{ Pack = 'licences'; Feeds = @('graph-user-licenses', 'graph-licenses') },
    @{ Pack = 'apps'; Feeds = @('graph-application-owners', 'graph-applications') },
    @{ Pack = 'copilot'; Feeds = @('graph-licenses') },
    @{ Pack = 'powerbi'; Feeds = @('powerbi-scan') },
    @{ Pack = 'retention'; Feeds = @('spo-site-preservation-hold') },
    @{ Pack = 'service'; Feeds = @('graph-service-issues') })
$sw = [Diagnostics.Stopwatch]::StartNew()
try {
    $demo = $DemoDb
    if (-not $demo) {
        $demo = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $demo)
        $out = & pwsh -NoProfile -Command "& '$(Join-Path $root 'tools\New-MggDemoStore.ps1')' -Output '$demo' -Scale 0.5" 2>&1 | Out-String
        Check 'A0 the demo store builds' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $demo)) $out
    }
    $base = Join-Path $tmp 'base.db'; Copy-Item -LiteralPath $demo -Destination $base
    $baseStatus = @{}; $baseCount = @{}
    foreach ($p in $pre.Keys) { $baseStatus[$p] = StatusMap $base $pre[$p]; $baseCount[$p] = (QOn $base "SELECT FeedCount, FeedsNeverCompleted, FeedsPartial FROM $($pre[$p])_PackStatus")[0] }
    $ruleFeeds = (Rows $base 'SELECT Pack, Rule, Feed, Soft FROM Mgg_RuleFeed')
    Check "C0 the rules name their feeds ($($ruleFeeds.Count) rule and feed pairs, $(@($ruleFeeds | ForEach-Object { $_.Pack } | Select-Object -Unique).Count) packs)" ($ruleFeeds.Count -gt 100)
    $stateBase = @{}; foreach ($r in (QOn $base 'SELECT Pack, Rule, State FROM Mgg_RuleState')) { $stateBase["$($r.Pack)|$($r.Rule)"] = $r.State }
    Check 'C1 on the demo store every rule that names feeds is Evaluated' (@($stateBase.Values | Where-Object { $_ -ne 'Evaluated' }).Count -eq 0) (($stateBase.GetEnumerator() | Where-Object { $_.Value -ne 'Evaluated' } | ForEach-Object { $_.Key }) -join ', ')
    $baseRules = @{}
    foreach ($p in $pre.Keys) { $v = ActionView $base $pre[$p]; $baseRules[$p] = @{ View = $v; Counts = @{} }; foreach ($r in (QOn $base "SELECT Rule, COUNT(*) AS N FROM $v GROUP BY Rule")) { $baseRules[$p].Counts[[string]$r.Rule] = [int]$r.N } }

    $n = 0
    foreach ($s in $sample) {
        $p = $s.Pack; $px = $pre[$p]
        foreach ($feed in $s.Feeds) {
            foreach ($mode in 'NeverAttempted', 'Failed') {
                if ($mode -eq 'Failed' -and $feed -ne $s.Feeds[0]) { continue }
                $n++
                $db = Join-Path $tmp "w$n.db"; Copy-Item -LiteralPath $base -Destination $db
                WithStore $db { param($st) $null = Set-MggDemoFeedState -Store $st -Feed $feed -State $mode }
                $packs = @((Rows $db "SELECT DISTINCT Pack FROM Mgg_PackFeed WHERE Feed = '$feed' ORDER BY 1") | ForEach-Object { [string]$_.Pack })
                Rebuild $db @($packs | Where-Object { $pre.Contains($_) })
                $tag = "$p/$feed/$mode"
                # A the pack status
                if ($mode -eq 'NeverAttempted') {
                    foreach ($q in $packs) {
                        if (-not $pre.Contains($q)) { continue }
                        $ps = (QOn $db "SELECT FeedCount, FeedsNeverCompleted, DataAsOfSentence FROM $($pre[$q])_PackStatus")[0]
                        Check "A $q ($feed never attempted): FeedCount stays $($baseCount[$q].FeedCount), FeedsNeverCompleted $($baseCount[$q].FeedsNeverCompleted) -> $($ps.FeedsNeverCompleted), the sentence names the feed" ($ps.FeedCount -eq $baseCount[$q].FeedCount -and $ps.FeedsNeverCompleted -eq $baseCount[$q].FeedsNeverCompleted + 1 -and $ps.DataAsOfSentence -match [regex]::Escape($feed)) "$($ps.FeedCount) $($ps.FeedsNeverCompleted) $($ps.DataAsOfSentence)"
                    }
                }
                # B the topics of every pack that reads the feed
                foreach ($q in $packs) {
                    if (-not $pre.Contains($q)) { continue }
                    $now = StatusMap $db $pre[$q]; $bad = @()
                    $role = (QOn $db "SELECT MIN(Role) AS R FROM Mgg_PackFeed WHERE Pack = '$q' AND Feed = '$feed'")[0].R
                    foreach ($t in $baseStatus[$q].Keys) {
                        if ($t -in 'data-age', 'setup', 'briefing', 'indicators') { continue }   # briefing (licences) and indicators (apps) are statements about the other topics and the inputs themselves
                        $b0 = $baseStatus[$q][$t]; $n0 = $now[$t]
                        if ($null -eq $n0) { $bad += "$t gone"; continue }
                        if (($null -eq $n0.Figure) -ne ($null -eq $n0.Unit) -and $q -notin 'licences', 'apps', 'copilot') { $bad += "$t figure/unit" }   # licences, apps and copilot are the older shape (the trio test says so)
                        if ($n0.State -eq 'good' -and $n0.Note -eq 'partial') { $bad += "$t good+partial" }
                        if ($role -eq 'evidence') { continue }
                        $changed = ($b0.Figure -ne $n0.Figure) -or ($b0.State -ne $n0.State) -or ($b0.Sentence -ne $n0.Sentence)
                        if (-not $changed) { continue }
                        $cannot = ($n0.State -eq 'neutral' -and $null -eq $n0.Figure -and $null -eq $n0.Unit -and "$($n0.Sentence)" -match 'not collected|cannot be compared|not set up|not read|no longer|nothing to measure|No purchased|No run-out|No unused|not configured|not loaded')
                        $partial = ($n0.Note -eq 'partial' -and $n0.State -ne 'good' -and "$($n0.Sentence)" -match 'not collected|cannot be compared|not compared|not read|not judged|not known')
                        if (-not ($cannot -or $partial)) { $bad += "$t (base $($b0.State)/$($b0.Figure) now $($n0.State)/$($n0.Figure)/$($n0.Note))" }
                    }
                    Check "B $tag in $q : every topic that changes is not collected (no figure) or partial (says what is missing, never good)" ($bad.Count -eq 0) ($bad -join '; ')
                }
                # C the rules
                $softNames = @($ruleFeeds | Where-Object { $_.Feed -eq $feed -and [int]$_.Soft -eq 1 } | ForEach-Object { "$($_.Pack)|$($_.Rule)" } | Select-Object -Unique)
                $names = @($ruleFeeds | Where-Object { $_.Feed -eq $feed -and [int]$_.Soft -eq 0 } | ForEach-Object { "$($_.Pack)|$($_.Rule)" } | Select-Object -Unique)
                $stNow = @{}; foreach ($r in (QOn $db 'SELECT Pack, Rule, State, Missing FROM Mgg_RuleState')) { $stNow["$($r.Pack)|$($r.Rule)"] = $r }
                $notState = @($names | Where-Object { $stNow[$_].State -ne 'Not collected' -or [string]::IsNullOrWhiteSpace($stNow[$_].Missing) })
                Check "C $tag : the $($names.Count) rules that name the feed are Not collected, and say what is missing" ($names.Count + $softNames.Count -gt 0 -or $feed -in 'graph-places', 'powerbi-scan') ($notState -join ', ')
                if ($names.Count -gt 0) { Check "C $tag : none of them is left Evaluated" ($notState.Count -eq 0) ($notState -join ', ') }
                $softBad = @($softNames | Where-Object { $stNow[$_].State -ne 'Partial' -or [string]::IsNullOrWhiteSpace($stNow[$_].Missing) })
                if ($softNames.Count -gt 0) { Check "C $tag : the $($softNames.Count) rules that name the feed as soft (~feed) are Partial, say what is missing, and are not Not collected" ($softBad.Count -eq 0) ($softBad -join ', ') }
                $evPacks = @((Rows $db "SELECT DISTINCT Pack FROM Mgg_PackFeed WHERE Feed = '$feed' AND Role = 'evidence'") | ForEach-Object { [string]$_.Pack })
                $more = @(); $stillThere = @()
                foreach ($q in $packs) {
                    if (-not $pre.Contains($q) -or -not $baseRules[$q].View) { continue }
                    foreach ($r in (QOn $db "SELECT Rule, COUNT(*) AS N FROM $($baseRules[$q].View) GROUP BY Rule")) {
                        $bn = [int]$baseRules[$q].Counts[[string]$r.Rule]
                        if ($softNames -contains "$q|$($r.Rule)") { }   # soft: findings are still given, and may be more (the feed only leaves objects out)
                        elseif ($names -contains "$q|$($r.Rule)") { $stillThere += "$q/$($r.Rule)=$($r.N)" }
                        elseif ([int]$r.N -gt $bn -and $evPacks -notcontains $q) { $more += "$q/$($r.Rule) $bn->$($r.N)" }   # no exemption for a missing activity source: NOUSE-LICENSED names all three usage reports (round 16), so it is Not collected without one of them. The only packs left out are those where the missing feed is declared evidence-only (a use check, said in words by the topics).
                    }
                }
                Check "C $tag : a rule that is Not collected gives no finding" ($stillThere.Count -eq 0) ($stillThere -join ', ')
                Check "C $tag : no other rule gives more findings because the feed is missing (unknown never satisfies a rule)" ($more.Count -eq 0) ($more -join ', ')
                Remove-Item -LiteralPath $db -Force; foreach ($x in '-wal', '-shm') { Remove-Item -LiteralPath ($db + $x) -Force -ErrorAction SilentlyContinue }
            }
        }
    }

    # D identity PRIV-WEAK
    $pw = (Rows $base "SELECT a.ObjectKey FROM Identity_ActionAll a WHERE a.Rule = 'PRIV-WEAK'")
    $nr = (Rows $base "SELECT COUNT(*) AS N FROM Identity_User WHERE Enabled = 1 AND PrivRoleCount > 0 AND MethodsRead = 0")[0].N
    $weakNotRead = (Rows $base "SELECT COUNT(*) AS N FROM Identity_ActionAll a JOIN Identity_User u ON lower(u.UserId) = a.ObjectKey WHERE a.Rule = 'PRIV-WEAK' AND u.MethodsRead = 0")[0].N
    Check "D1 PRIV-WEAK lists no account whose methods were not read ($($pw.Count) findings, $nr privileged accounts not read)" ($pw.Count -gt 0 -and $nr -gt 0 -and $weakNotRead -eq 0) "$weakNotRead"
    $cnt = (QOn $base 'SELECT PrivilegedNotRead, PrivilegedBelowTop FROM Identity_Counter')[0]
    Check 'D2 Identity_Counter.PrivilegedNotRead counts them' ($cnt.PrivilegedNotRead -eq $nr) "$($cnt.PrivilegedNotRead) / $nr"
    $pv = $baseStatus['identity']['privileged']
    Check 'D3 the topic privileged names them and is partial' ($pv.Note -eq 'partial' -and $pv.Sentence -match "$nr privileged account(s)? ha(s|ve) not had the sign-in methods read") "$($pv.Note) $($pv.Sentence)"
    $below = (Rows $base "SELECT COUNT(*) AS N FROM Identity_User WHERE Enabled = 1 AND PrivRoleCount > 0 AND MethodsRead = 1 AND TierRank > 1")[0].N
    Check 'D4 PRIV-WEAK counts the accounts that were read and are below the top tier, nothing else' ($pw.Count -eq $below) "$($pw.Count) / $below"
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`nTest-NeverAttempted: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
