# mgg-test-timeout-minutes: 30
<#
.SYNOPSIS  Tests of the three views every report pack carries so that a page can draw a status strip without knowing the pack: <Prefix>_Status (one row per topic), <Prefix>_Verdict (the pack's first-look
           sentence) and <Prefix>_PackStatus (how old the data is, whether the customer setup is filled, the currencies where the pack has money). Packs: mailboxes, identity, groups, sites, rooms, retention,
           service (Svc_), powerbi (PowerBi_), copilot (PackStatus only: its Status and Verdict are older) and, as the reference, licences and apps.
           1. On the demo store with every pack installed: the three views exist; the columns of each are the columns of the licences views (Status: Pack, Topic, Title, Sentence, State, Figure, Unit, Ord, Note;
              Verdict: Pack, Verdict, Sentence, State, Ord; PackStatus: the seven data-age columns, then the four money columns where the pack has money, then SetupCount, SetupFilled, HasSetup, SetupNote);
              one row in Verdict (licences has one row per verdict, it is the only exception) and in PackStatus; State words from the closed set; no empty sentence, no repeated topic.
           2. On a store with every pack installed and nothing collected: no topic reads as zero or as good (every topic is neutral, no Figure), the verdict is neutral, the setup says 'not set up'.
           3. On a copy of the demo store where one feed of a pack never completed: the topic that stands on it says 'not collected' and has no Figure, the others keep their figures.
           4. The second round of rulings (the product rule: empty must never read as no), one assertion each, on copies of the demo store: R1 changes are neutral with no Figure when there are fewer than two
              complete loads or the newest load is a full reload; R2 actions say "not collected" when the main list feed of the pack never completed while another feed did; R3 Figure and Unit are NULL together in
              every row and a partial topic is never good; R4 not collected wins over not set up (and the other way round); R5 an overview adds up; R6 groups indicators count the rules that judge; R7 identity
              changes give the four parts; R8 the topics identity methods and groups entities; R9 overview first in retention and powerbi; R10 the verdict ranks actions first among equal states.
           Invented rows only (contoso), temporary databases. Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
READS:  src\lib\Mgg.Store.psm1, src\Install-MggReport.ps1, reports\*, tools\New-MggDemoStore.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases and configs under $env:TEMP, removed at the end.
#>
[CmdletBinding()]
param([string]$DriverPath, [switch]$SkipDemo)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Materialize.psm1') -Force -DisableNameChecking
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-trio-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$sw = [Diagnostics.Stopwatch]::StartNew()
$States = @('good', 'warn', 'crit', 'neutral')
# pack key (as in Mgg_PackFreshness) -> view prefix; the new ones first, then the two references
$Packs = [ordered]@{ mailboxes = 'Mailbox'; identity = 'Identity'; groups = 'Group'; sites = 'Site'; rooms = 'Room'; retention = 'Retention'; service = 'Svc'; powerbi = 'PowerBi'; copilot = 'Copilot'; licences = 'Licence'; apps = 'App' }
$NewTrio = @('mailboxes', 'identity', 'groups', 'sites', 'rooms', 'retention', 'service', 'powerbi')   # all three views are new
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Exec([string]$Db, [string]$Sql) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $st -Sql $Sql } finally { Close-MggStore -Store $st } }
function Cols([string]$Db, [string]$View) { $r = QOn $Db "SELECT name FROM pragma_table_info('$View') ORDER BY cid"; , @($r | ForEach-Object { [string]$_.name }) }
function Install([string]$Db, [string[]]$Report) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $code = 0; $out = ''
    foreach ($r in $Report) { $out += & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $r 2>&1 | Out-String; if ($LASTEXITCODE -ne 0) { $code = $LASTEXITCODE } }
    [pscustomobject]@{ Code = $code; Output = $out }
}
function SameList($a, $b) { (@($a) -join ',') -ceq (@($b) -join ',') }

try {
    # ---------------------------------------------------------------- 1 the demo store
    $dbd = $null
    if (-not $SkipDemo) {
        $dbd = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbd)
        $demoScript = Join-Path $root 'tools\New-MggDemoStore.ps1'
        $out = & pwsh -NoProfile -Command "& '$demoScript' -Output '$dbd' -Scale 0.5" 2>&1 | Out-String
        Check 'T1 the demo store builds with every pack installed' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $dbd)) $out
    }
    if ($dbd -and (Test-Path -LiteralPath $dbd)) {
        $refStatus = Cols $dbd 'Licence_Status'; $refVerdict = Cols $dbd 'Licence_Verdict'; $refPack = Cols $dbd 'Licence_PackStatus'
        Check 'T1 the reference (licences) columns are the ones this test expects' ((SameList $refStatus[0..8] @('Pack', 'Topic', 'Title', 'Sentence', 'State', 'Figure', 'Unit', 'Ord', 'Note')) -and (SameList $refVerdict[0..4] @('Pack', 'Verdict', 'Sentence', 'State', 'Ord')) -and (SameList $refPack[0..10] @('OldestCompleteUtc', 'OldestFeed', 'NewestCompleteUtc', 'FeedCount', 'FeedsNotFresh', 'FeedsNeverCompleted', 'DataAsOfSentence', 'Currencies', 'MoneyNote', 'PriceRowsNoCurrency', 'PriceRowsNote')))
        # round 14: the new topics, and "not collected is not zero" on the rooms and retention counters
        Check 'R14 the topics retention policy-reach and sites below-top exist, are neutral, partial when they have a figure, Figure and Unit together' ((@(QOn $dbd "SELECT * FROM Retention_Status WHERE Topic = 'policy-reach' AND State = 'neutral' AND ((Figure IS NULL) = (Unit IS NULL)) AND (Figure IS NULL OR Note = 'partial')").Count -eq 1) -and (@(QOn $dbd "SELECT * FROM Site_Status WHERE Topic = 'below-top' AND State = 'neutral' AND Figure IS NOT NULL AND Unit IS NOT NULL AND Note = 'partial'").Count -eq 1))
        foreach ($k in $Packs.Keys) {
            $p = $Packs[$k]
            $have = @((QOn $dbd "SELECT name FROM sqlite_master WHERE type IN ('view', 'table') AND name IN ('${p}_Status', '${p}_Verdict', '${p}_PackStatus')") | ForEach-Object { $_.name })
            Check "T2 $k : the three views exist" ($have.Count -eq 3) ($have -join ',')
            if ($have.Count -ne 3) { continue }
            $cs = Cols $dbd "${p}_Status"; $cv = Cols $dbd "${p}_Verdict"; $cp = Cols $dbd "${p}_PackStatus"
            if ($k -eq 'apps' -or $k -eq 'copilot') {
                # these two were made before the trio: same nine names (Note and Ord the other way round), same Verdict head
                Check "T3 $k : Status has the nine names of the licences Status" ((@($cs[0..8] | Sort-Object) -join ',') -ceq (@($refStatus[0..8] | Sort-Object) -join ',')) ($cs -join ',')
            } else {
                Check "T3 $k : Status starts with the columns of Licence_Status" (SameList $cs[0..8] $refStatus[0..8]) ($cs -join ',')
            }
            if ($k -eq 'apps') { Check "T3 $k : Verdict has the five names of the licences Verdict (Topic, Figure, Unit before Ord: made before the trio)" (@($refVerdict[0..4] | Where-Object { $cv -notcontains $_ }).Count -eq 0) ($cv -join ',') }
            else { Check "T3 $k : Verdict starts with the columns of Licence_Verdict" (SameList $cv[0..4] $refVerdict[0..4]) ($cv -join ',') }
            Check "T3 $k : PackStatus starts with the seven data-age columns of Licence_PackStatus" (SameList $cp[0..6] $refPack[0..6]) ($cp -join ',')
            if ($cp -contains 'MoneyNote') { Check "T3 $k : PackStatus (money) has Currencies, MoneyNote, PriceRowsNoCurrency, PriceRowsNote as Licence_PackStatus" (SameList $cp[7..10] $refPack[7..10]) ($cp -join ',') }
            if ($k -ne 'apps' -and $k -ne 'licences') { Check "T3 $k : PackStatus ends with SetupCount, SetupFilled, HasSetup, SetupNote, then the appended FeedsPartial" ((SameList $cp[($cp.Count - 5)..($cp.Count - 2)] @('SetupCount', 'SetupFilled', 'HasSetup', 'SetupNote')) -and $cp[$cp.Count - 1] -ceq 'FeedsPartial') ($cp -join ',') }
            $v = QOn $dbd "SELECT * FROM ${p}_Verdict"; $ps = QOn $dbd "SELECT * FROM ${p}_PackStatus"; $st = QOn $dbd "SELECT * FROM ${p}_Status"
            if ($k -eq 'licences') { Check "T4 $k : Verdict has a row per verdict (the one exception)" ($v.Count -ge 1) "$($v.Count)" } else { Check "T4 $k : exactly one Verdict row" ($v.Count -eq 1) "$($v.Count)" }
            Check "T4 $k : exactly one PackStatus row" ($ps.Count -eq 1) "$($ps.Count)"
            Check "T5 $k : Status has at least five topics, State words from the closed set, no empty sentence" ($st.Count -ge 5 -and @($st | Where-Object { $States -notcontains $_.State -or -not $_.Sentence }).Count -eq 0) "$($st.Count)"
            Check "T5 $k : Verdict State words from the closed set, no empty sentence" (@($v | Where-Object { $States -notcontains $_.State -or -not $_.Sentence }).Count -eq 0)
            Check "T5 $k : no topic twice, Ord unique" ((@($st | Select-Object -ExpandProperty Topic | Sort-Object -Unique).Count -eq $st.Count) -and (@($st | Select-Object -ExpandProperty Ord | Sort-Object -Unique).Count -eq $st.Count))
            Check "T5 $k : the Pack column says the pack" (@($st | Where-Object { $_.Pack -ne $k }).Count -eq 0 -and @($v | Where-Object { $_.Pack -ne $k }).Count -eq 0)
            Check "T5 $k : no sentence has a '(s)' plural or an unfilled hole" (@($st + $v | Where-Object { $_.Sentence -match '\w\(s\)|\{|\}|\bNULL\b' }).Count -eq 0)
            Check "T5 $k : the verdict names a topic of Status (or none)" (@($v | Where-Object { $_.Topic -and (@($st | Where-Object { $_.Topic -eq $v[0].Topic }).Count -eq 0) }).Count -eq 0 -or $k -eq 'licences' -or $k -eq 'apps')
            if ($k -in $NewTrio) {
                Check "T5 $k : Figure and Unit go together (both NULL or both set), and a topic with the Note 'partial' is never 'good'" (@($st | Where-Object { ($null -eq $_.Figure) -ne ($null -eq $_.Unit) -or ($_.State -eq 'good' -and $_.Note -eq 'partial') }).Count -eq 0) (($st | Where-Object { ($null -eq $_.Figure) -ne ($null -eq $_.Unit) -or ($_.State -eq 'good' -and $_.Note -eq 'partial') } | ForEach-Object { $_.Topic }) -join ', ')
                Check "T5 $k : data-age topic present" (@($st | Where-Object { $_.Topic -eq 'data-age' }).Count -eq 1)
            }
            Write-Host ("INFO  {0}: {1} topics; verdict [{2}] {3}" -f $k, $st.Count, $v[0].State, $v[0].Sentence)
        }
        # the setup columns say what they mean on the demo (the demo fills some setup, not all)
        $x = (QOn $dbd 'SELECT SetupCount, SetupFilled, HasSetup, SetupNote FROM Mailbox_PackStatus')[0]
        Check 'T6 mailboxes: PackStatus counts the setup table it reads' ($x.SetupCount -eq 1 -and $x.SetupFilled -in 0, 1 -and $x.SetupNote -match 'MailboxTrusteeClass') "$($x.SetupNote)"
        $x = (QOn $dbd 'SELECT SetupCount, SetupNote FROM Svc_PackStatus')[0]
        Check 'T6 service: a pack with no customer setup says so' ($x.SetupCount -eq 0 -and $x.SetupNote -match '^No customer setup is needed') "$($x.SetupNote)"
        $x = (QOn $dbd 'SELECT Currencies, MoneyNote FROM Room_PackStatus')[0]
        Check 'T6 rooms: the money columns name the currency of the price table' ($x.Currencies -and $x.MoneyNote -like "Money in $($x.Currencies)*") "$($x.Currencies) / $($x.MoneyNote)"

        # ------------------------------------------------------------ 3 one feed never completed (a copy of the demo store)
        $dbp = Join-Path $tmp 'partial\p.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbp)
        Copy-Item -LiteralPath $dbd -Destination $dbp
        Exec $dbp "UPDATE ""Load"" SET Status = 'Failed' WHERE Feed IN ('exo-mailbox-permissions', 'graph-group-owners')"
        $cfg = Join-Path (Split-Path -Parent $dbp) 'mgg.json'
        @{ database = $dbp; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
        $stp = Open-MggStore -Path $dbp -DriverPath $DriverPath
        try { foreach ($r in 'mailboxes', 'groups') { $null = Update-MggKeptResults -Store $stp -Report $r -Force } } finally { Close-MggStore -Store $stp }
        $m = @{}; foreach ($r in (QOn $dbp 'SELECT * FROM Mailbox_Status')) { $m[$r.Topic] = $r }
        Check 'T7 mailboxes: Full Access feed never completed, so "shared mailboxes nobody can open" says not collected, neutral, no Figure' ($m['shared-no-delegate'].State -eq 'neutral' -and $null -eq $m['shared-no-delegate'].Figure -and $m['shared-no-delegate'].Sentence -match 'not collected') "$($m['shared-no-delegate'].Sentence)"
        Check 'T7 mailboxes: the topics that stand on other feeds keep their figures' ($null -ne $m['overview'].Figure -and $null -ne $m['unused'].Figure -and $null -ne $m['quota'].Figure)
        $g = @{}; foreach ($r in (QOn $dbp 'SELECT * FROM Group_Status')) { $g[$r.Topic] = $r }
        Check 'T7 groups: owner feed never completed, so ownership says not collected, neutral, no Figure' ($g['ownership'].State -eq 'neutral' -and $null -eq $g['ownership'].Figure -and $g['ownership'].Sentence -match 'not collected') "$($g['ownership'].Sentence)"
        Check 'T7 groups: the topics that stand on the group list keep their figures' ($null -ne $g['overview'].Figure -and $null -ne $g['membership'].Figure)
        $vp = (QOn $dbp 'SELECT Sentence FROM Mailbox_Verdict')[0].Sentence
        Check 'T7 mailboxes: the verdict does not read the missing topic as fine' ($vp -match 'not collected or not set up' -or $vp -match 'Most urgent|Next to look at') $vp
        $pp = (QOn $dbp 'SELECT FeedsNeverCompleted, FeedsNotFresh FROM Mailbox_PackStatus')[0]
        Check 'T7 mailboxes: PackStatus counts the feed that never completed' ($pp.FeedsNotFresh -ge 1) "$($pp.FeedsNeverCompleted) / $($pp.FeedsNotFresh)"

        # ------------------------------------------------------------ 4 the second round of rulings (the product rule: empty must never read as no)
        $pfx = [ordered]@{ mailboxes = 'Mailbox'; identity = 'Identity'; groups = 'Group'; sites = 'Site'; rooms = 'Room'; retention = 'Retention'; service = 'Svc'; powerbi = 'PowerBi' }
        function StatusMap([string]$Db, [string]$Prefix) { $h = @{}; foreach ($r in (QOn $Db "SELECT * FROM ${Prefix}_Status")) { $h[$r.Topic] = $r }; $h }
        function Rebuild([string]$Db, [string[]]$Reports) { $stx = Open-MggStore -Path $Db -DriverPath $DriverPath; try { foreach ($r in $Reports) { $null = Update-MggKeptResults -Store $stx -Report $r -Force } } finally { Close-MggStore -Store $stx } }
        # a topic that cannot be judged: neutral, Figure and Unit both NULL, the reason in the sentence
        function CannotJudge($row, [string]$Words) { $null -ne $row -and $row.State -eq 'neutral' -and $null -eq $row.Figure -and $null -eq $row.Unit -and $row.Sentence -match $Words }
        # R3 over every row of every new Status of a store: Figure NULL <=> Unit NULL; 'good' never with the Note 'partial'
        function GeneralCheck([string]$Db, [string]$Label) {
            $bad = @()
            foreach ($k in $pfx.Keys) { foreach ($r in (QOn $Db "SELECT * FROM $($pfx[$k])_Status")) { if (($null -eq $r.Figure) -ne ($null -eq $r.Unit)) { $bad += "$k/$($r.Topic) figure-unit" }; if ($r.State -eq 'good' -and $r.Note -eq 'partial') { $bad += "$k/$($r.Topic) good-partial" } } }
            Check "R3 $Label : in every row of every new Status Figure is NULL exactly when Unit is NULL, and 'good' never goes with the Note 'partial'" ($bad.Count -eq 0) ($bad -join ', ')
        }
        # R5: the kinds named in an overview sentence add up to the total it names first
        function KindsAddUp([string]$Sentence) {
            $n = [int](($Sentence -split ' ')[0] -replace ',', ''); $after = (($Sentence -split ':', 2)[1] -split ';')[0]; $sum = 0
            foreach ($m in [regex]::Matches($after, '(?<![\w.,])(\d[\d,]*)\s+(?=[A-Za-z])')) { $sum += [int]($m.Groups[1].Value -replace ',', '') }
            [pscustomobject]@{ Total = $n; Sum = $sum }
        }
        GeneralCheck $dbd 'demo store'
        GeneralCheck $dbp 'store with two feeds never completed'
        foreach ($k in 'mailboxes', 'identity', 'groups', 'sites', 'retention', 'powerbi', 'service') {
            $o = (StatusMap $dbd $pfx[$k]).Values | Where-Object { $_.Ord -eq 1 }
            $t = KindsAddUp $o.Sentence
            Check "R5 $k : the first topic ($($o.Topic)) breaks its total into kinds that add up to it" ($t.Total -gt 0 -and $t.Total -eq $t.Sum) "$($o.Sentence) / total $($t.Total) sum $($t.Sum)"
        }
        $g = StatusMap $dbd 'Group'
        Check 'R5 groups : the overview names the mail-enabled security groups' ($g['overview'].Sentence -match 'mail-enabled security')

        # R9 the first topic: overview in every pack that has one to give (retention and powerbi gained it; the services pack keeps its own first topic 'services'); retention keeps 'held' right after it
        foreach ($k in 'mailboxes', 'identity', 'groups', 'sites', 'rooms', 'retention', 'powerbi') { $o = (StatusMap $dbd $pfx[$k]).Values | Where-Object { $_.Ord -eq 1 }; Check "R9 $k : topic 1 is 'overview'" ($o.Topic -eq 'overview') $o.Topic }
        Check "R9 retention : 'held' is its own topic right after the overview" ((StatusMap $dbd 'Retention')['held'].Ord -eq 2)
        Check "R9 service : the first topic is 'services'" (((StatusMap $dbd 'Svc').Values | Where-Object { $_.Ord -eq 1 }).Topic -eq 'services')

        # R8 the new topics
        $i = StatusMap $dbd 'Identity'
        $nm = [int](QOn $dbd 'SELECT COUNT(*) AS N FROM Identity_Method')[0].N
        Check 'R8 identity : the topic methods reads the methods view of the pack (Figure = rows of Identity_Method)' ($null -ne $i['methods'] -and $i['methods'].Figure -eq $nm -and $i['methods'].Unit -eq 'methods' -and $i['methods'].Sentence -match 'phishing-resistant') "$($i['methods'].Figure) / $nm"
        $np = (QOn $dbd 'SELECT COUNT(*) AS N, COALESCE(SUM(Entity IS NULL), 0) AS U FROM Group_ObjectEntity')[0]
        Check 'R8 groups : the topic entities reads Group_ObjectEntity (placed and not placed; Figure = not placed)' ($null -ne $g['entities'] -and $g['entities'].Figure -eq [int]$np.U -and $g['entities'].Sentence -match "of $([string]::Format('{0:N0}', [int]$np.N)) groups are placed in an entity, $([string]::Format('{0:N0}', [int]$np.U)) not placed") "$($g['entities'].Sentence) / $($np.N) $($np.U)"

        # R6 groups indicators: Figure = rules that judge; a rule that is only observed is not in it and the sentence says so
        $gr = (QOn $dbd "SELECT COALESCE(SUM(Mode = 'On'), 0) AS OnN, COALESCE(SUM(Mode = 'Observe'), 0) AS ObsN FROM Group_Rule")[0]
        Check 'R6 groups : indicators counts the rules that judge, "N switched on, M observed only" when M > 0' ($g['indicators'].Figure -eq [int]$gr.OnN -and [int]$gr.ObsN -gt 0 -and $g['indicators'].Sentence -match "\b$($gr.OnN) switched on, $($gr.ObsN) observed only") "$($g['indicators'].Sentence) / on $($gr.OnN) observed $($gr.ObsN)"

        # R7 identity changes: the four parts (accounts added, removed, tier up, tier down) and their sum
        $uc = @{}; foreach ($r in (QOn $dbd 'SELECT "Change" AS C, COUNT(*) AS N FROM Identity_UserChange GROUP BY 1')) { $uc[$r.C] = [int]$r.N }
        $tc = @{}; foreach ($r in (QOn $dbd 'SELECT Move AS C, COUNT(*) AS N FROM Identity_TierChange GROUP BY 1')) { $tc[$r.C] = [int]$r.N }
        $sum4 = [int]$uc['Added'] + [int]$uc['Removed'] + [int]$tc['Upgrade'] + [int]$tc['Downgrade']
        Check 'R7 identity : changes is the sum of accounts added, removed, moved to a stronger tier and moved to a weaker tier, and the sentence gives the four parts' ($sum4 -gt 0 -and $i['changes'].Figure -eq $sum4 -and $i['changes'].Sentence -match "$($uc['Added']) added, $($uc['Removed']) removed" -and $i['changes'].Sentence -match "$($tc['Upgrade']) moved to a stronger sign-in tier, $($tc['Downgrade']) to a weaker") "$($i['changes'].Figure) vs $sum4 / $($i['changes'].Sentence)"

        # R3 partial: a partly collected topic keeps its Figure, says what is missing, carries the Note 'partial' and is never 'good' (the Full Access feed never completed on the copy)
        $a = $m['access']
        Check 'R3 mailboxes : who can open, with the Full Access feed missing, keeps its figure, names what is not collected, Note partial, not good' ($null -ne $a.Figure -and $a.Note -eq 'partial' -and $a.State -ne 'good' -and $a.Sentence -match 'not collected: .*full access') "$($a.Sentence) / $($a.Note) / $($a.State)"
        Check 'R3 mailboxes : shared mailboxes with no delegate is neutral without a Figure while its feed is missing' (CannotJudge $m['shared-no-delegate'] 'not collected')

        # ---------- R2 and R4: the main list feed of each pack never completed while other feeds of the pack did
        $dbb = Join-Path $tmp 'mainfeed\b.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbb); Copy-Item -LiteralPath $dbd -Destination $dbb
        Exec $dbb "UPDATE ""Load"" SET Status = 'Failed' WHERE Feed IN ('exo-mailboxes', 'graph-users', 'graph-groups', 'spo-sites', 'spo-site-preservation-hold', 'graph-service-health', 'powerbi-scan')"
        Rebuild $dbb @($pfx.Keys)
        foreach ($k in $pfx.Keys) {
            $row = (StatusMap $dbb $pfx[$k])['actions']
            $pk = (QOn $dbb "SELECT FeedCount, FeedsNeverCompleted FROM $($pfx[$k])_PackStatus")[0]
            Check "R2 $k : the main feed never completed (another feed of the pack did: $($pk.FeedCount - $pk.FeedsNeverCompleted) of $($pk.FeedCount)), so 'actions' says not collected instead of 0 open findings" ((CannotJudge $row 'not collected') -and $pk.FeedsNeverCompleted -lt $pk.FeedCount) "$($row.State) $($row.Figure) $($row.Sentence)"
        }
        GeneralCheck $dbb 'store with the main feeds never completed'
        $setupFilled = (QOn $dbb 'SELECT (SELECT COUNT(*) FROM Setup_IdentityApprovedDomain) AS D, (SELECT COUNT(*) FROM Setup_RetentionPolicy) AS P, (SELECT COUNT(*) FROM Setup_Entity) AS E')[0]
        $ib = StatusMap $dbb 'Identity'; $rb = StatusMap $dbb 'Retention'; $gb = StatusMap $dbb 'Group'
        Check 'R4 identity : guest-domains with the users feed missing and the setup filled says "not collected", not "not set up"' ($setupFilled.D -gt 0 -and (CannotJudge $ib['guest-domains'] 'not collected') -and $ib['guest-domains'].Sentence -notmatch 'not set up') "$($setupFilled.D) / $($ib['guest-domains'].Sentence)"
        Check 'R4 retention : policy and what-if with the hold feed missing and the setup filled say "not collected", not "not set up"' ($setupFilled.P -gt 0 -and (CannotJudge $rb['policy'] 'not collected') -and $rb['policy'].Sentence -notmatch 'not set up' -and (CannotJudge $rb['what-if'] 'not collected') -and $rb['what-if'].Sentence -notmatch 'not set up') "$($rb['policy'].Sentence) / $($rb['what-if'].Sentence)"
        Check 'R4 groups : entities with the group list missing and the setup filled says "not collected"' ($setupFilled.E -gt 0 -and (CannotJudge $gb['entities'] 'not collected') -and $gb['entities'].Sentence -notmatch 'not set up') "$($gb['entities'].Sentence)"

        # ---------- R1, R4 (the other way round), R6 without an observed rule, R10 on one more copy
        $dbc = Join-Path $tmp 'changes\c.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbc); Copy-Item -LiteralPath $dbd -Destination $dbc
        $chk = [ordered]@{ mailboxes = 'changes'; identity = 'changes'; groups = 'changes'; sites = 'changes'; rooms = 'changes'; retention = 'changes' }
        # fewer than two complete loads of every feed
        Exec $dbc "UPDATE ""Load"" SET Status = 'Abandoned' WHERE Status = 'Complete' AND LoadId NOT IN (SELECT MAX(LoadId) FROM ""Load"" WHERE Status = 'Complete' GROUP BY Feed)"
        Rebuild $dbc @($chk.Keys)
        foreach ($k in $chk.Keys) { $row = (StatusMap $dbc $pfx[$k])['changes']; Check "R1 $k : with fewer than two complete loads, changes is neutral, Figure and Unit NULL, and says it cannot be compared (never 0 changes)" (CannotJudge $row 'cannot be compared') "$($row.State) $($row.Figure) $($row.Sentence)" }
        # the newest load of every feed is a full reload (no comparable previous load), the setup of three packs is emptied, the observed rules are switched on
        Exec $dbc "UPDATE ""Load"" SET Status = 'Complete' WHERE Status = 'Abandoned'"
        Exec $dbc "UPDATE ""Load"" SET IsBaseline = 1 WHERE LoadId IN (SELECT MAX(LoadId) FROM ""Load"" WHERE Status = 'Complete' GROUP BY Feed)"
        Exec $dbc "DELETE FROM Setup_IdentityApprovedDomain; DELETE FROM Setup_RetentionPolicy; DELETE FROM Setup_RetentionScenario; DELETE FROM Setup_Entity; DELETE FROM Setup_EntityMap; DELETE FROM Setup_EntityException; UPDATE Setup_GroupRule SET Enabled = '1' WHERE lower(trim(Enabled)) = 'observe'"
        Rebuild $dbc @('mailboxes', 'identity', 'groups', 'sites', 'rooms', 'retention')
        foreach ($k in $chk.Keys) { $row = (StatusMap $dbc $pfx[$k])['changes']; Check "R1 $k : when the newest load is a full reload, changes is neutral, Figure and Unit NULL, and says it cannot be compared (never 0 changes)" (CannotJudge $row 'cannot be compared') "$($row.State) $($row.Figure) $($row.Sentence)" }
        $ic = StatusMap $dbc 'Identity'; $rc = StatusMap $dbc 'Retention'; $gc = StatusMap $dbc 'Group'
        Check 'R4 identity : guest-domains with the users feed collected and no approved domain says "not set up"' ((CannotJudge $ic['guest-domains'] 'not set up') -and $ic['guest-domains'].Sentence -notmatch 'not collected') $ic['guest-domains'].Sentence
        Check 'R4 retention : policy and what-if with the hold feed collected and nothing set up say "not set up"' ((CannotJudge $rc['policy'] 'not set up') -and $rc['policy'].Sentence -notmatch 'not collected' -and (CannotJudge $rc['what-if'] 'not set up')) "$($rc['policy'].Sentence)"
        Check 'R4 groups : entities with the group list collected and no entity listed says "not set up"' ((CannotJudge $gc['entities'] 'not set up') -and $gc['entities'].Sentence -notmatch 'not collected') $gc['entities'].Sentence
        $grc = (QOn $dbc "SELECT COALESCE(SUM(Mode = 'On'), 0) AS OnN, COALESCE(SUM(Mode = 'Observe'), 0) AS ObsN FROM Group_Rule")[0]
        Check 'R6 groups : with no observed rule the sentence does not say "observed only" and Figure = the rules switched on' ([int]$grc.ObsN -eq 0 -and $gc['indicators'].Figure -eq [int]$grc.OnN -and $gc['indicators'].Sentence -notmatch 'observed only' -and $gc['indicators'].Sentence -match "\b$($grc.OnN) switched on") "$($gc['indicators'].Sentence) / $($grc.OnN)"
        GeneralCheck $dbc 'store with full reloads and empty setup'
        # R10 the verdict: among topics of equal State the open findings come first (the Status tables are rewritten by hand, the verdict view is read from its source)
        $other = @{ mailboxes = 'shared-no-delegate'; identity = 'privileged'; groups = 'guests'; sites = 'ownership'; rooms = 'booking'; retention = 'coverage'; service = 'services'; powerbi = 'published-to-web' }
        foreach ($k in $pfx.Keys) {
            $pre = $pfx[$k]; $res = @()
            foreach ($state in 'crit', 'warn') {
                Exec $dbc "UPDATE ${pre}_Status SET State = 'neutral'; UPDATE ${pre}_Status SET State = '$state' WHERE Topic IN ('actions', '$($other[$k])')"
                $res += "$state=" + (QOn $dbc "SELECT Topic FROM ${pre}_Verdict__src")[0].Topic
            }
            Check "R10 $k : among topics of equal State (crit, then warn) 'actions' ranks first in the verdict" ($res -join ',' -ceq 'crit=actions,warn=actions') ($res -join ',')
        }
    }

    # ---------------------------------------------------------------- 2 a store with every pack installed and nothing collected
    $dbe = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbe)
    $s = Open-MggStore -Path $dbe -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $dbe @($Packs.Keys)
    Check 'E1 every pack installs on a store with nothing in it' ($r.Code -eq 0) $r.Output
    if ($r.Code -eq 0) {
        foreach ($k in $NewTrio) {
            $p = $Packs[$k]
            $st = QOn $dbe "SELECT * FROM ${p}_Status"; $v = QOn $dbe "SELECT * FROM ${p}_Verdict"; $ps = (QOn $dbe "SELECT * FROM ${p}_PackStatus")[0]
            Check "E2 $k : nothing collected: every topic is neutral, none has a Figure (never zero, never good)" ($st.Count -ge 5 -and @($st | Where-Object { $_.State -ne 'neutral' -or $null -ne $_.Figure -or $null -ne $_.Unit }).Count -eq 0) (($st | Where-Object { $_.State -ne 'neutral' -or $null -ne $_.Figure -or $null -ne $_.Unit } | ForEach-Object { "$($_.Topic)=$($_.State)/$($_.Figure)" }) -join ', ')
            Check "E3 $k : the verdict is neutral and one row" ($v.Count -eq 1 -and $v[0].State -eq 'neutral' -and $v[0].Sentence -match 'Nothing can be judged') "$($v[0].State) $($v[0].Sentence)"
            Check "E4 $k : PackStatus says nothing has been collected" ($ps.FeedsNeverCompleted -eq $ps.FeedCount -and $ps.DataAsOfSentence -match 'No source is registered|Nothing has been collected') "$($ps.DataAsOfSentence)"
            if ($ps.SetupCount -gt 0) { Check "E5 $k : the empty setup says 'not set up', not filled" ($ps.SetupFilled -eq 0 -and $ps.HasSetup -eq 0 -and $ps.SetupNote -match '^Not set up') "$($ps.SetupNote)" }
            else { Check "E5 $k : a pack without customer setup says so" ($ps.SetupFilled -eq 0 -and $ps.SetupNote -match '^No customer setup is needed') "$($ps.SetupNote)" }
            if ($ps.PSObject.Properties.Name -contains 'MoneyNote') { Check "E6 $k : with no price the money columns say no money is shown" ($null -eq $ps.Currencies -and $ps.MoneyNote -match 'no money is shown') "$($ps.MoneyNote)" }
        }
        $ps = (QOn $dbe 'SELECT * FROM Copilot_PackStatus')[0]
        Check 'E4 copilot : PackStatus says nothing has been collected, the price table is not loaded' ($ps.FeedsNeverCompleted -eq $ps.FeedCount -and $null -eq $ps.Currencies -and $ps.SetupFilled -eq 0 -and $ps.SetupNote -match '^Not set up') "$($ps.DataAsOfSentence) / $($ps.SetupNote)"
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`nTest-PackStatusTrio: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
