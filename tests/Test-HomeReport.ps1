<#
.SYNOPSIS  Tests of the home pack (reports\home\views.sql) and of the contract views the engine makes for it (Mgg_Action, Mgg_Ownership, Mgg_Contract): the union with no pack, one pack, every pack; a pack view with the wrong columns or a broken one is skipped and reported; the counts equal the sums of the packs; freshness states, collection numbers, the verdict sentence, kept results, people and the leaver list.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\HomeFixture.ps1 (and the fixtures it uses), reports\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'HomeFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-home-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\home\views.sql'

function Install([string]$Db, [string]$Pack, [string]$File) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = if ($File) { & pwsh -NoProfile -File $installer -ConfigPath $cfg -File $File 2>&1 | Out-String } else { & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Pack 2>&1 | Out-String }
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function QA([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Cols([string]$Db, [string]$View) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Get-MggTableColumns -Store $s -Name $View) } finally { Close-MggStore -Store $s } }
$packs = 'licences', 'apps', 'mailboxes', 'identity', 'sites', 'rooms', 'retention', 'groups'
$ActionCols = 'Pack', 'Rule', 'Priority', 'ObjectType', 'ObjectKey', 'ObjectName', 'Detail', 'WhatToDo'
$OwnerCols = 'Pack', 'ObjectType', 'ObjectKey', 'ObjectName', 'PersonKey', 'PersonName', 'PersonState', 'OwnerCount', 'IsSoleOwner'

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has 16 views: 12 named Home_* and the four engine-named kept tables of what a figure rests on' ($created.Count -eq 16 -and @($created | Where-Object { $_ -notlike 'Home_*' -and $_ -notin 'Mgg_PackFreshnessKept', 'Mgg_RuleStateKept', 'Mgg_ViewFeedState', 'Mgg_ViewBasis' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $sqlNoComments = [regex]::Replace($sqlText, '--[^\n]*', '')
    $ctes = @([regex]::Matches($sqlNoComments, '(?i)\b(\w+)\s*(?:\([^()]*\))?\s+AS\s+(?:MATERIALIZED\s+)?\(') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() })
    $reads = @([regex]::Matches($sqlNoComments, '(?i)\b(?:FROM|JOIN)\s+([A-Za-z_]\w*)') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $ctes -notcontains $_.ToLowerInvariant() } | Sort-Object -Unique)
    $allowed = 'Mgg_Action', 'Mgg_Ownership', 'Mgg_Contract', 'Mgg_RuleTitle', 'Mgg_KeptResult', 'Feed_DataFreshness', 'Feed', 'VisitItem', 'Mgg_PackFreshness', 'Mgg_RuleState', 'Mgg_PackFreshnessKept', 'Mgg_RuleStateKept', 'Mgg_PackFeed', 'Mgg_ViewFeed', 'Mgg_ViewFeedState', 'Mgg_FeedWord'
    $bad = @($reads | Where-Object { $_ -notin $allowed -and $_ -notlike 'Home_*' })
    Check 'A3 the views read only Mgg_Action, Mgg_Ownership, Mgg_Contract, Mgg_KeptResult, the ledger (Feed, VisitItem, Feed_DataFreshness: the clock-free freshness), what a figure rests on (Mgg_PackFreshness, Mgg_RuleState and their kept copies of this report, Mgg_PackFeed, Mgg_ViewFeed, Mgg_FeedWord) and each other' ($bad.Count -eq 0) ($bad -join ',')
    Check 'A4 no landing-tables.txt, setup-tables.txt (nothing of a pack is read)' (-not (Test-Path (Join-Path $root 'reports\home\landing-tables.txt')) -and -not (Test-Path (Join-Path $root 'reports\home\setup-tables.txt')))
    Check 'A5 no GUID, no host path, no em dash in the report files' (@(Get-ChildItem (Join-Path $root 'reports\home') -Recurse -File | Where-Object { $t = Get-Content $_.FullName -Raw; $t -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' -or $t -match '[A-Za-z]:\\(Users|st)\\' -or $t.Contains([string][char]0x2014) }).Count -eq 0)
    $con = Get-MggContract
    Check 'A6 the contracts name the columns of the documentation' ((@($con.Action.Columns) -join ',') -eq ($ActionCols -join ',') -and (@($con.Ownership.Columns) -join ',') -eq ($OwnerCols -join ','))

    # ================================================================ B  the contract views on a store that no pack has touched
    $none = Join-Path $tmp 'none\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $none)
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath; Close-MggStore -Store $s0
    Check 'B1 a new store has Mgg_Action, Mgg_Ownership and Mgg_Contract, with the contract columns and no row' ((@(Cols $none 'Mgg_Action')[0] -join ',') -eq ($ActionCols -join ',') -and (@(Cols $none 'Mgg_Ownership')[0] -join ',') -eq ($OwnerCols -join ',') -and (@(Cols $none 'Mgg_Contract')[0] -join ',') -eq 'Contract,ViewName,Included,Reason' -and (N $none 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 0 -and (N $none 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -eq 0 -and (N $none 'SELECT COUNT(*) AS N FROM Mgg_Contract') -eq 0)
    $sqlOf = { param($v) ((Q $none "SELECT sql AS S FROM sqlite_master WHERE name = '$v'")[0].S -replace '\s+', ' ') }
    foreach ($k in 'Action', 'Ownership') {
        $gen = (Get-MggContractViewSql -Contract $k).Create -replace '\s+', ' '
        Check "B2 the empty Mgg_$k of schema.sql is the text the engine generates for no pack" ((& $sqlOf "Mgg_$k") -eq $gen) "$(& $sqlOf "Mgg_$k") <> $gen"
    }
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath
    try { $r = Update-MggContractViews -Store $s0 } finally { Close-MggStore -Store $s0 }
    Check 'B3 Update-MggContractViews on that store: nothing joined, nothing skipped, the views still empty' (@($r.Action.Included).Count -eq 0 -and @($r.Action.Skipped).Count -eq 0 -and @($r.Ownership.Included).Count -eq 0 -and (N $none 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 0 -and (@(Cols $none 'Mgg_Action')[0] -join ',') -eq ($ActionCols -join ','))
    $q2 = Get-MggContractViewSql -Contract Action -Views 'A_Action', 'B_Action'
    Check 'B4 the union text: one SELECT of the eight columns per view, UNION ALL between, names quoted' ($q2.Create -clike 'CREATE VIEW "Mgg_Action" AS SELECT "Pack", "Rule", "Priority", "ObjectType", "ObjectKey", "ObjectName", "Detail", "WhatToDo" FROM (SELECT "Pack", "Rule", "Priority", "ObjectType", "ObjectKey", "ObjectName", "Detail", "WhatToDo" FROM "A_Action" UNION ALL SELECT "Pack", "Rule", "Priority", "ObjectType", "ObjectKey", "ObjectName", "Detail", "WhatToDo" FROM "B_Action") AS a WHERE NOT EXISTS (SELECT 1 FROM Mgg_ExceptionActive AS e WHERE *') $q2.Create
    $threw = $false; try { $null = Get-MggContractViewSql -Contract Action -Views 'A"; DROP TABLE Meta; --' } catch { $threw = $true }
    Check 'B5 a view name with a quote is refused' $threw
    $o = Install $none 'home'
    Check 'B6 home installs first on a store without any pack: 16 views, all readable, every one empty (the basis of the home views itself has one row per view)' ($o.Code -eq 0 -and $o.Output -match 'views=16 notReadable=0' -and (@($created | Where-Object { $_ -notin 'Home_Verdict', 'Mgg_ViewBasis' -and (N $none "SELECT COUNT(*) AS N FROM $_") -ne 0 }).Count -eq 0)) $o.Output
    Check 'B7 on that store the verdict says no feed is registered, the level is none' ((Q $none 'SELECT Verdict, Level FROM Home_Verdict')[0].Verdict -eq 'No feed is registered yet.' -and (Q $none 'SELECT Level FROM Home_Verdict')[0].Level -eq 'none')
    # a store made before the contract views (an older schema version): opening it brings it up and makes them
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath
    try { foreach ($v in 'Mgg_Action', 'Mgg_Ownership', 'Mgg_Contract') { $null = Invoke-MggNonQuery -Store $s0 -Sql "DROP VIEW $v" }; $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Meta SET Value = '0' WHERE Key = 'SchemaVersion'" } finally { Close-MggStore -Store $s0 }
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath; Close-MggStore -Store $s0
    Check 'B8 a store made before the contract views gets them when it is opened' ((Q $none "SELECT COUNT(*) AS N FROM sqlite_master WHERE type = 'view' AND name IN ('Mgg_Action', 'Mgg_Ownership', 'Mgg_Contract')")[0].N -eq 3)

    # ================================================================ C  every pack on an empty store (landing tables are made empty)
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $s0 = Open-MggStore -Path $empty -DriverPath $DriverPath; Close-MggStore -Store $s0
    $allOut = ''
    foreach ($p in $packs + 'home') { $o = Install $empty $p; $allOut += $o.Output; Check "C1 pack $p installs on the empty store" ($o.Code -eq 0 -and $o.Output -match 'notReadable=0') $o.Output }
    $inc = @((Q $empty "SELECT ViewName FROM Mgg_Contract WHERE Contract = 'Action' AND Included = 1 ORDER BY ViewName") | ForEach-Object { $_.ViewName })
    Check 'C2 eight packs offer an action list and all eight are joined (the mailboxes pack since the contract views)' (($inc -join ',') -eq 'App_Action,Group_Action,Identity_Action,Licence_Action,Mailbox_Action,Retention_Action,Room_Action,Site_Action') ($inc -join ',')
    $inc = @((Q $empty "SELECT ViewName FROM Mgg_Contract WHERE Contract = 'Ownership' AND Included = 1 ORDER BY ViewName") | ForEach-Object { $_.ViewName })
    Check 'C3 four packs offer an ownership list (apps, groups, retention, sites) and all four are joined (mailbox delegates are not owners)' (($inc -join ',') -eq 'App_Ownership,Group_Ownership,Retention_Ownership,Site_Ownership') ($inc -join ',')
    Check 'C4 nothing was skipped' ((N $empty 'SELECT COUNT(*) AS N FROM Mgg_Contract WHERE Included = 0') -eq 0)
    Check 'C5 with no data the unions are empty and have the contract columns' ((N $empty 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -eq 0 -and (@(Cols $empty 'Mgg_Action')[0] -join ',') -eq ($ActionCols -join ',') -and (@(Cols $empty 'Mgg_Ownership')[0] -join ',') -eq ($OwnerCols -join ','))
    Check 'C6 the installer says what it joined, one line per contract view' ($allOut -match 'INFO contract view=Mgg_Action joined=' -and $allOut -match 'INFO contract view=Mgg_Ownership joined=')
    Check 'C7 every Home_ view reads on the empty store' (@($created | Where-Object { try { $null = Q $empty "SELECT * FROM $_"; $false } catch { $true } }).Count -eq 0)
    $o = Install $empty 'groups'
    Check 'C8 installing a pack again changes nothing in the joins' ($o.Code -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Mgg_Contract') -eq 16)

    # ================================================================ D  one pack, then every pack with data
    $one = Join-Path $tmp 'one\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $one)
    . (Join-Path $PSScriptRoot 'GroupFixture.ps1')
    New-GroupFixture -Path $one -Loads 2 -DriverPath $DriverPath
    $o = Install $one 'groups'; $o2 = Install $one 'home'
    Check 'D1 one pack installed: Mgg_Action holds exactly the rows of Group_Action, Mgg_Ownership those of Group_Ownership' ($o.Code -eq 0 -and $o2.Code -eq 0 -and (N $one 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 15 -and (N $one 'SELECT COUNT(*) AS N FROM Group_Action') -eq 15 -and (N $one 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -eq (N $one 'SELECT COUNT(*) AS N FROM Group_Ownership') -and (N $one 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -gt 0) $o.Output
    Check 'D2 one pack: Home_PackAction has one row, groups, 1 high, 7 medium, 7 low, 15 open' ((N $one 'SELECT COUNT(*) AS N FROM Home_PackAction') -eq 1 -and (Q $one 'SELECT * FROM Home_PackAction')[0].Pack -eq 'groups' -and (Q $one 'SELECT * FROM Home_PackAction')[0].High -eq 1 -and (Q $one 'SELECT * FROM Home_PackAction')[0].Medium -eq 7 -and (Q $one 'SELECT * FROM Home_PackAction')[0].Low -eq 7 -and (Q $one 'SELECT * FROM Home_PackAction')[0].Open -eq 15)
    $g = Q $one "SELECT PersonKey FROM Group_Ownership WHERE PersonState = 'Disabled'"
    Check 'D3 one pack: the owner of Finance Admins is the one Disabled owner, owner of that group alone' (@($g).Count -eq 1 -and (N $one "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState = 'Disabled' AND IsSoleOwner = 1 AND ObjectName = 'Finance Admins' AND OwnerCount = 1") -eq 1)
    Check 'D4 one pack: Group_Ownership has a row per user owner (ada 12, bob 11, dan 1) and ada is the sole owner of 2 groups' ((N $one 'SELECT COUNT(*) AS N FROM Group_Ownership') -eq 24 -and (N $one "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonName = 'Ada Contoso' AND IsSoleOwner = 1") -eq 2 -and (N $one "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonName = 'Ada Contoso'") -eq 12)
    Check 'D5 one pack: every owner of the groups is Active but dan (Disabled); a person state is one of the four words' ((N $one "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState NOT IN ('Active', 'Disabled', 'Gone', 'Guest') OR PersonState IS NULL") -eq 0 -and (N $one "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState = 'Active'") -eq 23)

    $full = Join-Path $tmp 'full\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $full)
    New-HomeFixture -Path $full -DriverPath $DriverPath
    $outs = @(); foreach ($p in $packs + 'home') { $o = Install $full $p; $outs += $o; if ($o.Code -ne 0) { Check "E1 pack $p installs on the all-packs store" $false $o.Output } }
    Check 'E1 all eight packs and the home pack install on the all-packs store, every view readable' (@($outs | Where-Object { $_.Code -ne 0 -or $_.Output -notmatch 'notReadable=0' }).Count -eq 0)
    Set-HomeKeptProblem -Path $full -DriverPath $DriverPath
    $views = 'App_Action', 'Group_Action', 'Identity_Action', 'Licence_Action', 'Mailbox_Action', 'Retention_Action', 'Room_Action', 'Site_Action'
    $sum = 0; foreach ($v in $views) { $sum += (N $full "SELECT COUNT(*) AS N FROM $v") }
    Check 'E2 the count of Mgg_Action is the sum of the counts of the eight pack views (the mailboxes pack has an action list since its contract views)' ((N $full 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq $sum -and $sum -gt 40) "$sum"
    $okPer = $true; $per = @()
    foreach ($v in $views) { $a = (N $full "SELECT COUNT(*) AS N FROM $v"); $b = (N $full "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = (SELECT MIN(Pack) FROM $v)"); if ($a -gt 0 -and $a -ne $b) { $okPer = $false; $per += "$v $a $b" } }
    Check 'E3 for every pack the rows of Mgg_Action with its Pack are the rows of its view' $okPer ($per -join '; ')
    $gotP = (@(QA $full 'SELECT Priority, COUNT(*) AS N FROM Mgg_Action GROUP BY Priority ORDER BY Priority') | ForEach-Object { "$($_.Priority)=$($_.N)" }) -join ','
    $wantP = @(); foreach ($pr in 1, 2, 3) { $t = 0; foreach ($v in $views) { $t += (N $full "SELECT COUNT(*) AS N FROM $v WHERE Priority = $pr") }; $wantP += "$pr=$t" }
    Check 'E4 by priority the same: Mgg_Action by priority equals the sum over the pack views' ($gotP -eq ($wantP -join ',')) "$gotP vs $($wantP -join ',')"
    $osum = 0; foreach ($v in 'App_Ownership', 'Group_Ownership', 'Site_Ownership') { $osum += (N $full "SELECT COUNT(*) AS N FROM $v") }
    Check 'E5 the count of Mgg_Ownership is the sum of the counts of the three pack views, and it is not empty' ((N $full 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -eq $osum -and $osum -gt 20) "$osum"
    Check 'E6 Home_PackAction: per pack open = high + medium + low, and the packs add up to Mgg_Action' ((N $full 'SELECT COUNT(*) AS N FROM Home_PackAction WHERE Open <> High + Medium + Low + Other') -eq 0 -and (N $full 'SELECT SUM(Open) AS N FROM Home_PackAction') -eq $sum)
    $tr = QA $full "SELECT Pack, Rule, COUNT(*) AS N FROM Mgg_Action GROUP BY Pack, Rule"
    $badTop = @(QA $full 'SELECT Pack, TopRule, TopRuleCount FROM Home_PackAction' | Where-Object { $pk = $_.Pack; $rl = $_.TopRule; $cn = $_.TopRuleCount; $m = ($tr | Where-Object { $_.Pack -eq $pk } | Measure-Object -Property N -Maximum).Maximum; $cn -ne $m -or @($tr | Where-Object { $_.Pack -eq $pk -and $_.Rule -eq $rl -and $_.N -eq $cn }).Count -ne 1 })
    Check 'E7 the top rule of a pack is a rule with the most open actions of that pack' ($badTop.Count -eq 0) (($badTop | ConvertTo-Json -Compress))
    Check 'E8 Mgg_Contract lists eight action, four ownership and four entity views, all joined' ((N $full "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE Included = 1") -eq 16 -and (N $full 'SELECT COUNT(*) AS N FROM Mgg_Contract WHERE Included = 0') -eq 0)

    # ---- ledger states on the all-packs store
    $fr = @{}; foreach ($r in QA $full 'SELECT Feed, State, StateSort, AgeText, CadenceText, AgeVsCadence FROM Home_Freshness') { $fr[$r.Feed] = $r }
    Check 'F1 freshness: exo-mailboxes Late, graph-licenses Failing, demo-never Never, graph-places Off, a normal feed Fresh' ($fr['exo-mailboxes'].State -eq 'Late' -and $fr['graph-licenses'].State -eq 'Failing' -and $fr['demo-never'].State -eq 'Never' -and $fr['graph-places'].State -eq 'Off' -and $fr['graph-users'].State -eq 'Fresh' -and $fr['demo-visit'].State -eq 'Fresh')
    $declared = N $full 'SELECT COUNT(DISTINCT Feed) AS N FROM Mgg_PackFeed WHERE Feed NOT IN (SELECT Name FROM Feed)'
    Check "F2 freshness: every feed of the store has one row, and so has every feed a pack declares that nobody registered ($declared), and the states are the five words" ($declared -gt 0 -and (N $full 'SELECT COUNT(*) AS N FROM Home_Freshness') -eq ((N $full 'SELECT COUNT(*) AS N FROM Feed') + $declared) -and (N $full "SELECT COUNT(*) AS N FROM Home_Freshness WHERE Feed NOT IN (SELECT Name FROM Feed) AND State = 'Never'") -eq $declared -and (N $full "SELECT COUNT(*) AS N FROM Home_Freshness WHERE State NOT IN ('Fresh', 'Late', 'Failing', 'Never', 'Off')") -eq 0)
    Check 'F3 freshness: the age in words, the cadence in words, age against cadence (10 days older than the newest load of the store, which is some minutes after the 10-day-old load was made: 9 d or 10 d in words, 10 against the 24 h cadence; counted from the data''s date, not the clock)' ($fr['exo-mailboxes'].AgeText -match '^(9|10) d$' -and $fr['exo-mailboxes'].CadenceText -eq '24 h' -and [math]::Abs([double]$fr['exo-mailboxes'].AgeVsCadence - 10.0) -lt 0.1 -and $fr['demo-never'].AgeText -eq 'never' -and $fr['graph-users'].AgeText -match '^\d+ min$')
    Check 'F4 freshness: the worst come first (Failing, Never, Late, Fresh, Off)' (((Q $full 'SELECT State FROM Home_Freshness GROUP BY State ORDER BY MIN(StateSort)') | ForEach-Object { $_.State }) -join ',' -eq 'Failing,Never,Late,Fresh,Off')
    $dv = (Q $full "SELECT * FROM Home_Collection WHERE Feed = 'demo-visit'")[0]
    Check 'F5 collection of the demo visit feed: 9 items, 4 collected, 3 missing with a reason, 2 that need a look, 2 parked, 1 refused, 1 waiting, 1 overdue, 1 gone, 44.4 percent' ($dv.Unit -eq 'items' -and $dv.Total -eq 9 -and $dv.Collected -eq 4 -and $dv.MissingKnown -eq 3 -and $dv.MissingLook -eq 2 -and $dv.Parked -eq 2 -and $dv.Failed -eq 1 -and $dv.Waiting -eq 1 -and $dv.Overdue -eq 1 -and $dv.Gone -eq 1 -and [math]::Abs([double]$dv.PercentCollected - 44.4) -lt 0.05) ($dv | ConvertTo-Json -Compress)
    Check 'F6 collection: every item is counted once (collected + known + look = total) on every visit feed' ((N $full "SELECT COUNT(*) AS N FROM Home_Collection WHERE Shape = 'visit' AND Collected + MissingKnown + MissingLook <> Total") -eq 0)
    $sw = (Q $full "SELECT * FROM Home_Collection WHERE Feed = 'graph-users'")[0]
    Check 'F7 collection of a sweep feed: unit rows, nothing missing at item level' ($sw.Unit -eq 'rows' -and $sw.MissingKnown -eq 0 -and $sw.MissingLook -eq 0 -and $sw.Collected -gt 0)
    Check 'F8 collection: the late feed says so in its note, the switched-off feed is not listed, the never-loaded feed has no rows collected' ((Q $full "SELECT Note FROM Home_Collection WHERE Feed = 'exo-mailboxes'")[0].Note -like '*older than twice*' -and (N $full "SELECT COUNT(*) AS N FROM Home_Collection WHERE Feed = 'graph-places'") -eq 0 -and (N $full "SELECT COUNT(*) AS N FROM Home_Collection WHERE Feed = 'demo-never' AND Collected IS NULL") -eq 1)
    # the waiting item is a known reason only while the feed is fresh: make the feed late and it needs a look (the overdue item of a late feed is not counted again: the counts are as of the feed's newest load, the note says the feed is late)
    $s0 = Open-MggStore -Path $full -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql 'UPDATE "Load" SET StartedUtc = ''2020-01-01T00:00:00Z'' WHERE Feed = ''demo-visit''' } finally { Close-MggStore -Store $s0 }
    $dv2 = (Q $full "SELECT * FROM Home_Collection WHERE Feed = 'demo-visit'")[0]
    Check 'F9 when the feed is late the item that was never visited needs a look too (known 2, look 2: parked or refused with no text), the counts are as of the newest load (the item overdue by the clock is not counted twice) and the note says the feed is late' ($dv2.State -eq 'Late' -and $dv2.MissingKnown -eq 2 -and $dv2.MissingLook -eq 2 -and $dv2.Overdue -eq 0 -and $dv2.Note -like '*the feed is late*') ($dv2 | ConvertTo-Json -Compress)
    $s0 = Open-MggStore -Path $full -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql ('UPDATE "Load" SET StartedUtc = @t WHERE Feed = ''demo-visit''') -Parameters @{ t = [datetime]::UtcNow.AddMinutes(-60).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) } } finally { Close-MggStore -Store $s0 }

    # ---- the verdict sentence
    # the feeds the packs declare and nobody registered are feeds that never ran: they count in the total and as never loaded (round 16)
    $enabled = (N $full 'SELECT COUNT(*) AS N FROM Feed WHERE Enabled = 1') + $declared
    $v = (Q $full 'SELECT * FROM Home_Verdict')[0]
    $expect = "$($enabled - 3 - $declared) of $enabled feeds are fresh (1 failing, $(1 + $declared) never loaded, 1 late). 1 feed has items that need a look. 3 feeds have parked or refused items (a reason is on record; they are not collected). 1 kept result failed to build."
    Check 'F10 the verdict: fresh of all, the failing, never loaded and late feeds, the feed with items to look at, the failed kept result' ($v.Verdict -eq $expect -and $v.Level -eq 'bad' -and $v.Feeds -eq $enabled -and $v.Fresh -eq $enabled - 3 - $declared -and $v.Late -eq 1 -and $v.Failing -eq 1 -and $v.Never -eq (1 + $declared) -and $v.Off -eq 1 -and $v.FeedsToLook -eq 1 -and $v.FeedsParked -eq 3 -and $v.KeptFailed -eq 1 -and $v.KeptStale -eq 2) "$($v.Verdict) | $($v | ConvertTo-Json -Compress)"
    $kp = @(QA $full 'SELECT Name, State FROM Home_KeptProblem ORDER BY StateSort, Name' | ForEach-Object { "$($_.Name)=$($_.State)" })
    Check 'F11 kept results to look at: the failed one first, then the never built one, then the stale one; the current ones are not listed' (($kp -join ',') -eq 'Group_Counter=Failed,Site_Counter=Never built,Group_GuestSummary=Stale') ($kp -join ',')
    # a store where all is well: one feed, fresh
    $okDb = Join-Path $tmp 'ok\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $okDb)
    $s0 = Open-MggStore -Path $okDb -DriverPath $DriverPath; Close-MggStore -Store $s0
    $null = Install $okDb 'home'
    $s0 = Open-MggStore -Path $okDb -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s0 -Name 'demo-one' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Demo_One')
        $id = Start-MggLoad -Store $s0 -Feed 'demo-one'; Complete-MggLoad -Store $s0 -LoadId $id -Status Complete -Rows 3
    } finally { Close-MggStore -Store $s0 }
    Check 'F12 one fresh feed: "The only feed is fresh. No feed has items that need a look.", level ok' ((Q $okDb 'SELECT Verdict, Level FROM Home_Verdict')[0].Verdict -eq 'The only feed is fresh. No feed has items that need a look.' -and (Q $okDb 'SELECT Level FROM Home_Verdict')[0].Level -eq 'ok')
    $s0 = Open-MggStore -Path $okDb -DriverPath $DriverPath
    try {
        Register-MggFeed -Store $s0 -Name 'demo-two' -Shape sweep -Connector graph -CadenceMinutes 60 -Tables @('Demo_Two')
        $id = Start-MggLoad -Store $s0 -Feed 'demo-two'; Complete-MggLoad -Store $s0 -LoadId $id -Status Complete -Rows 3
    } finally { Close-MggStore -Store $s0 }
    Check 'F13 two fresh feeds: "All 2 feeds are fresh. No feed has items that need a look."' ((Q $okDb 'SELECT Verdict FROM Home_Verdict')[0].Verdict -eq 'All 2 feeds are fresh. No feed has items that need a look.')

    # rule display titles: Mgg_RuleTitle is made from the packs' own rule views (Title, else Meaning); the key stays the key; a rule view that cannot be read is left out
    $rtDb = Join-Path $tmp 'ruletitle\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $rtDb)
    $s0 = Open-MggStore -Path $rtDb -DriverPath $DriverPath
    try {
        foreach ($x in 'CREATE TABLE Setup_Zed (Rule TEXT)',
            "CREATE VIEW Abc_Rule AS SELECT 'NOOWNER' AS Rule, 2 AS DefaultPriority, 'Thing without an owner' AS Title UNION ALL SELECT 'DEAD', 3, 'Dead thing'",
            "CREATE VIEW Abc_Action AS SELECT 'abcpack' AS Pack, 'NOOWNER' AS Rule, 2 AS Priority, 'T' AS ObjectType, 'k' AS ObjectKey, 'n' AS ObjectName, 'd' AS Detail, 'w' AS WhatToDo",
            "CREATE VIEW Xyz_ActionRule AS SELECT 'never-released' AS Rule, 'Held content no row matches' AS Meaning",
            "CREATE VIEW Xyz_Action AS SELECT 'xyzpack' AS Pack, 'never-released' AS Rule, 2 AS Priority, 'T' AS ObjectType, 'k' AS ObjectKey, 'n' AS ObjectName, 'd' AS Detail, 'w' AS WhatToDo",
            "CREATE VIEW Bad_Rule AS SELECT Rule AS Rule, Rule AS Title FROM Setup_Gone",
            "CREATE VIEW Bad_Action AS SELECT 'badpack' AS Pack, 'X' AS Rule, 2 AS Priority, 'T' AS ObjectType, 'k' AS ObjectKey, 'n' AS ObjectName, 'd' AS Detail, 'w' AS WhatToDo",
            "CREATE VIEW NoPack_Rule AS SELECT 'R' AS Rule, 'No pack text' AS Title") { $null = Invoke-MggNonQuery -Store $s0 -Sql $x }
        $null = Update-MggContractViews -Store $s0
    } finally { Close-MggStore -Store $s0 }
    $rt = @(QA $rtDb 'SELECT Pack, Rule, Title FROM Mgg_RuleTitle ORDER BY Pack, Rule' | ForEach-Object { "$($_.Pack)|$($_.Rule)|$($_.Title)" })
    Check 'F15 Mgg_RuleTitle: Title from <Prefix>_Rule, Meaning from <Prefix>_ActionRule, the pack named by its Action view, an unreadable rule view and one with no pack name left out' (($rt -join ';') -ceq 'abcpack|DEAD|Dead thing;abcpack|NOOWNER|Thing without an owner;xyzpack|never-released|Held content no row matches') ($rt -join ';')
    $s0 = Open-MggStore -Path $rtDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql 'CREATE VIEW Home_Probe AS SELECT Pack, Rule FROM Mgg_Action'; $null = Update-MggContractViews -Store $s0 } finally { Close-MggStore -Store $s0 }
    Check 'F15 updating the contract views again gives the same titles (idempotent)' ((@(QA $rtDb 'SELECT * FROM Mgg_RuleTitle').Count) -eq 3)
    Check 'F15 a new store has Mgg_RuleTitle, empty, with Pack, Rule, Title' ((@(Cols $none 'Mgg_RuleTitle')[0] -join ',') -eq 'Pack,Rule,Title' -and (N $none 'SELECT COUNT(*) AS N FROM Mgg_RuleTitle') -eq 0)
    # failed and parked items WITH a reason on record still need a look: the sentence must not say that no feed has items that need a look
    $pkDb = Join-Path $tmp 'parked\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pkDb)
    $s0 = Open-MggStore -Path $pkDb -DriverPath $DriverPath; Close-MggStore -Store $s0
    $null = Install $pkDb 'home'
    $s0 = Open-MggStore -Path $pkDb -DriverPath $DriverPath
    try {
        $nowU = [datetime]::UtcNow; $ago = { param($m) $nowU.AddMinutes(-$m).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
        Register-MggFeed -Store $s0 -Name 'only-visit' -Shape visit -Connector graph -CadenceMinutes 1440 -Tables @('Only_Visit') -KeysSql 'SELECT 1 AS ItemKey' -NowUtc $nowU
        $null = Sync-MggVisitItems -Store $s0 -Feed 'only-visit' -Keys ([string[]]@('a1', 'a2', 'a3', 'a4')) -NowUtc $nowU.AddMinutes(-70)
        $id = Start-MggLoad -Store $s0 -Feed 'only-visit' -NowUtc $nowU.AddMinutes(-60); Complete-MggLoad -Store $s0 -LoadId $id -Status Complete -Rows 2 -NowUtc $nowU.AddMinutes(-59)
        $null = Invoke-MggNonQuery -Store $s0 -Sql ("UPDATE VisitItem SET Status = 'Done', LastSuccessUtc = '" + (& $ago 60) + "', LastAttemptUtc = '" + (& $ago 60) + "' WHERE Feed = 'only-visit' AND ItemKey IN ('a1', 'a2')")
        $null = Invoke-MggNonQuery -Store $s0 -Sql ("UPDATE VisitItem SET Status = 'Parked', Attempts = 3, Error = 'gave up after 3 attempts', LastAttemptUtc = '" + (& $ago 60) + "' WHERE Feed = 'only-visit' AND ItemKey = 'a3'")
        $null = Invoke-MggNonQuery -Store $s0 -Sql ("UPDATE VisitItem SET Status = 'Failed', Error = 'refused: not an object id', LastAttemptUtc = '" + (& $ago 60) + "' WHERE Feed = 'only-visit' AND ItemKey = 'a4'")
    } finally { Close-MggStore -Store $s0 }
    $pv = (Q $pkDb 'SELECT Verdict, Level, FeedsToLook, FeedsParked FROM Home_Verdict')[0]; $pc = (Q $pkDb 'SELECT MissingKnown, MissingLook, Parked, Failed FROM Home_Collection')[0]
    Check 'F14 a fresh feed with one parked and one refused item (both with a reason): none is "missing without a reason", yet the verdict does not stop at "No feed has items that need a look": it says 1 feed has parked or refused items, level warn' ($pc.MissingLook -eq 0 -and $pc.Parked -eq 1 -and $pc.Failed -eq 1 -and $pv.Verdict -eq 'The only feed is fresh. No feed has items that need a look. 1 feed has parked or refused items (a reason is on record; they are not collected).' -and $pv.Level -eq 'warn' -and $pv.FeedsToLook -eq 0 -and $pv.FeedsParked -eq 1) ($pv | ConvertTo-Json -Compress)
    # ================================================================ G  a pack that follows the contracts and three that do not
    $syn = Join-Path $tmp 'syn\views.sql'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $syn)
    [IO.File]::WriteAllText($syn, $script:HomeSyntheticPack, [Text.UTF8Encoding]::new($false))
    $sdb = Join-Path $tmp 'syn\mgg.db'
    $s0 = Open-MggStore -Path $sdb -DriverPath $DriverPath; Close-MggStore -Store $s0
    $o = Install $sdb '' $syn
    Check 'G1 a file of your own with two good action lists, one without a column, one that cannot be read, installs (exit 0); the unreadable view is reported' ($o.Code -eq 0 -and $o.Output -match 'view=Broken_Action result="not readable yet"') $o.Output
    Check 'G2 the installer warns about each view it left out, with the reason' ($o.Output -match 'WARN contract view=Mgg_Action skipped=Bad_Action reason="missing column\(s\): WhatToDo"' -and $o.Output -match 'WARN contract view=Mgg_Action skipped=Broken_Action reason="cannot be read' -and $o.Output -match 'WARN contract view=Mgg_Ownership skipped=Odd_Ownership reason="missing column\(s\): PersonState, IsSoleOwner"') $o.Output
    Check 'G3 Mgg_Action holds the three rows of Demo_Action and the one of Extra_Action (its ninth column is not carried), nothing of the skipped views' ((N $sdb 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 4 -and (@(Cols $sdb 'Mgg_Action')[0] -join ',') -eq ($ActionCols -join ',') -and (N $sdb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack IN ('bad', 'broken')") -eq 0)
    $cl = @(QA $sdb 'SELECT Contract, ViewName, Included, Reason FROM Mgg_Contract ORDER BY Contract, ViewName')
    Check 'G4 Mgg_Contract says what was looked at: Bad_Action, Broken_Action and Odd_Ownership with Included 0 and a reason; the others 1' (($cl | Where-Object { $_.Included -eq 0 } | ForEach-Object { $_.ViewName }) -join ',' -eq 'Bad_Action,Broken_Action,Odd_Ownership' -and @($cl | Where-Object { $_.Included -eq 0 -and -not $_.Reason }).Count -eq 0 -and @($cl | Where-Object { $_.Included -eq 1 -and $_.Reason }).Count -eq 0 -and @($cl | Where-Object { $_.Included -eq 1 }).Count -eq 3) ($cl | ConvertTo-Json -Compress)
    Check 'G5 the skipped views are still there and unchanged (only the union leaves them out)' ((N $sdb 'SELECT COUNT(*) AS N FROM Bad_Action') -eq 1 -and (N $sdb 'SELECT COUNT(*) AS N FROM Odd_Ownership') -eq 1)
    Check 'G6 Mgg_Ownership: the eight rows of Demo_Ownership' ((N $sdb 'SELECT COUNT(*) AS N FROM Mgg_Ownership') -eq 8)
    $o = Install $sdb 'home'
    Check 'G7 home installs on that store' ($o.Code -eq 0 -and $o.Output -match 'views=16 notReadable=0') $o.Output
    $pa = @{}; foreach ($r in QA $sdb 'SELECT * FROM Home_PackAction') { $pa[$r.Pack] = $r }
    Check 'G8 Home_PackAction: demo 3 open (1 high, 0 medium, 2 low), top rule A1 (ties go to the more urgent rule); extra 1 open, 1 medium, top rule B1' ($pa['demo'].Open -eq 3 -and $pa['demo'].High -eq 1 -and $pa['demo'].Medium -eq 0 -and $pa['demo'].Low -eq 2 -and $pa['demo'].TopRule -eq 'A1' -and $pa['extra'].Open -eq 1 -and $pa['extra'].Medium -eq 1 -and $pa['extra'].TopRule -eq 'B1' -and $pa.Count -eq 2)
    $pe = @{}; foreach ($r in QA $sdb 'SELECT * FROM Home_Person') { $pe[$r.PersonKey] = $r }
    Check 'G9 Home_Person: five people; ana owns 3, 1 alone, Active; bo owns 2, 1 alone, Disabled; cy 1 Gone; di 1 Guest; eve (key in lower case) 1, state empty' ($pe.Count -eq 5 -and $pe['p-ana'].Owned -eq 3 -and $pe['p-ana'].SoleOwned -eq 1 -and $pe['p-ana'].PersonState -eq 'Active' -and $pe['p-bo'].Owned -eq 2 -and $pe['p-bo'].SoleOwned -eq 1 -and $pe['p-bo'].PersonState -eq 'Disabled' -and $pe['p-cy'].PersonState -eq 'Gone' -and $pe['p-di'].PersonState -eq 'Guest' -and $pe.ContainsKey('p-eve') -and $null -eq $pe['p-eve'].PersonState -and $pe['p-ana'].Packs -eq 1 -and $pe['p-ana'].PackList -eq 'demo')
    $lv = @(QA $sdb 'SELECT PersonKey, PersonState, SoleOwned, Owned, LeaverRank FROM Home_Leaver ORDER BY LeaverRank')
    Check 'G10 Home_Leaver: bo (Disabled, owns 1 alone) first, then cy (Gone, owns 1, none alone); nobody else' ($lv.Count -eq 2 -and $lv[0].PersonKey -eq 'p-bo' -and $lv[0].LeaverRank -eq 1 -and $lv[1].PersonKey -eq 'p-cy' -and $lv[1].SoleOwned -eq 0)
    $pp = @(QA $sdb "SELECT Pack, ObjectType, Owned, SoleOwned FROM Home_PersonPack WHERE PersonKey = 'p-ana'")
    Check 'G11 Home_PersonPack: ana owns 3 things of the demo pack, 1 alone' ($pp.Count -eq 1 -and $pp[0].Owned -eq 3 -and $pp[0].SoleOwned -eq 1)
    Check 'G12 Home_Owned: the person key is in lower case (P-EVE became p-eve), a row without a person key is left out' ((N $sdb "SELECT COUNT(*) AS N FROM Home_Owned WHERE PersonKey = 'p-eve'") -eq 1 -and (N $sdb 'SELECT COUNT(*) AS N FROM Home_Owned') -eq 8)
    # drop a pack's list and make the unions again: the union follows
    $s0 = Open-MggStore -Path $sdb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql 'DROP VIEW Extra_Action'; $r = Update-MggContractViews -Store $s0; $staleNow = @(Get-MggKeptResult -Store $s0 | Where-Object { $_.Landing -ceq '*' -and [int]$_.Stale -eq 1 }).Count; $null = @(Update-MggKeptResults -Store $s0 -Report 'home') } finally { Close-MggStore -Store $s0 }
    Check 'G13 a pack list that is gone leaves the union at the next update (3 rows), is no longer in Mgg_Contract, and the six kept tables of the home report (the two copies of the home page, the feeds and the basis of the views, the kept freshness and the kept rule state) are stale until they are rebuilt (then Home_PackAction follows)' ((N $sdb 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 3 -and (N $sdb "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE ViewName = 'Extra_Action'") -eq 0 -and (N $sdb 'SELECT COUNT(*) AS N FROM Home_PackAction') -eq 1 -and $staleNow -eq 6)
    # a name the engine owns
    $res = Join-Path $tmp 'res\views.sql'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $res)
    [IO.File]::WriteAllText($res, "DROP VIEW IF EXISTS Mgg_Action;`nCREATE VIEW Mgg_Action AS SELECT 'x' AS Pack;`n")
    $o = Install $sdb '' $res
    Check 'G14 a file that makes a view named Mgg_Action is refused (exit 2), nothing changes' ($o.Code -eq 2 -and $o.Output -match 'reserved for the engine' -and (N $sdb 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 3) $o.Output
    # Mgg_Action as a table of a pack (a kept list) is read like a view
    $kt = Join-Path $tmp 'kt\views.sql'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $kt)
    [IO.File]::WriteAllText($kt, "DROP VIEW IF EXISTS Kept_Action;`nCREATE VIEW Kept_Action AS SELECT 'kept' AS Pack, 'R1' AS Rule, 2 AS Priority, 'Thing' AS ObjectType, 'k' AS ObjectKey, 'K' AS ObjectName, 'd' AS Detail, 'w' AS WhatToDo;`n")
    [IO.File]::WriteAllText((Join-Path (Split-Path -Parent $kt) 'kept.txt'), "Kept_Action: (ObjectKey)`n")
    $o = Install $sdb '' $kt
    Check 'G15 a kept action list (a table made by the engine) is joined like a view, and its work names (Kept_Action__src) are not' ($o.Code -eq 0 -and (N $sdb "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE ViewName = 'Kept_Action' AND Included = 1") -eq 1 -and (N $sdb "SELECT COUNT(*) AS N FROM Mgg_Contract WHERE ViewName LIKE '%__src'") -eq 0 -and (N $sdb 'SELECT COUNT(*) AS N FROM Mgg_Action') -eq 4) $o.Output
    # ================================================================ Z  one "today": every age counts from the data date of the pack, never from the clock (tests\Test-NoClock.ps1 scans the views for the clock; this reads them)
    # A copy of the store whose loads are all 100 days earlier: the data date moves back 100 days, the clock does not.
    $shiftDb = Join-Path (Split-Path -Parent $full) 'shift100.db'; Copy-Item -LiteralPath $full -Destination $shiftDb -Force
    $s0 = Open-MggStore -Path $shiftDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days')" } finally { Close-MggStore -Store $s0 }    $od = (Q $full "SELECT Collected, Overdue FROM Home_Collection WHERE Feed = 'demo-visit'")[0]; $sd = (Q $shiftDb "SELECT Collected, Overdue FROM Home_Collection WHERE Feed = 'demo-visit'")[0]
    Check 'Z1 Home_Collection counts an item as collected against the newest load of its feed, not the clock: with every load 100 days earlier the overdue item of the demo feed is collected (it was visited after that load)' ([int]$od.Overdue -ge 1 -and [int]$sd.Overdue -eq 0 -and [int]$sd.Collected -gt [int]$od.Collected) "$($od | ConvertTo-Json -Compress) / $($sd | ConvertTo-Json -Compress)"
    Check 'Z2 Home_KeptProblem.AgeMinutes counts to the newest load of the store and is never negative (a table built after the newest load is 0)' ((N $full 'SELECT COUNT(*) AS N FROM Home_KeptProblem WHERE AgeMinutes < 0') -eq 0 -and (N $shiftDb 'SELECT COUNT(*) AS N FROM Home_KeptProblem WHERE AgeMinutes <> 0') -eq 0 -and (N $shiftDb 'SELECT COUNT(*) AS N FROM Home_KeptProblem WHERE AgeMinutes IS NOT NULL') -gt 0)
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-HomeReport: $script:pass passed, $script:fail failed"
exit $script:fail
