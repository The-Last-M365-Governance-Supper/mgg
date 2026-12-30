<#
.SYNOPSIS  Tests of the sites report (reports\sites\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, setup data (rules, thresholds, property map, entitlement), the minimal store (only the site list), the empty store.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\SiteFixture.ps1, reports\sites\*, the SQLite driver in lib\sqlite.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'SiteFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-site-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\sites\views.sql'
$nViews = 31

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report sites 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }      # the runner refreshes the stale kept tables after an import, so does the test
}
function SN([string]$url) { $n = $url -replace '^.*/(sites|personal)/', ''; if ($n -eq 'ada_contoso_com') { 'od-ada' } elseif ($n -eq 'bob_contoso_com') { 'od-bob' } else { $n } }
function Short([string]$name) { 'https://contoso.sharepoint.com/sites/' + $name }

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check "A1 the report has $nViews views, all named Site_*" ($created.Count -eq $nViews -and @($created | Where-Object { $_ -notlike 'Site_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\sites\setup-tables.txt'))
    $setupNames = @([regex]::Matches($decl, '(?m)^(\w+):') | ForEach-Object { $_.Groups[1].Value })
    Check 'A3 setup-tables.txt declares SiteSetting, SiteRule, SitePropertyMap, SiteStorageEntitlement, SiteExpectRestricted, and the engine table Exception (round 16b: the kept counters go stale when the exception list is loaded)' (($setupNames -join ',') -eq 'SiteSetting,SiteRule,SitePropertyMap,SiteStorageEntitlement,SiteExpectRestricted,Exception') ($setupNames -join ',')
    foreach ($n in ($setupNames | Where-Object { $_ -ne 'Exception' })) {      # Exception is an engine table: its example file is reports\engine\setup-tables\Exception.example.csv
        $ex = Join-Path $root "reports\sites\setup-tables\$n.example.csv"
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    $allText = (Get-ChildItem (Join-Path $root 'reports\sites') -Recurse -File | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n"
    Check 'A5 the examples use contoso only (no other organisation address or host)' (((Get-Content (Join-Path $root 'reports\sites\setup-tables\SitePropertyMap.example.csv')) -join "`n") -match 'contoso' -and $allText -notmatch '@(?!contoso|fabrikam|litware)[a-z0-9-]+\.(com|net|org|de)\b' -and $allText -notmatch '(?i)https?://(?!contoso|fabrikam|litware)[a-z0-9.-]+\.sharepoint\.com')
    Check 'A6 no GUID in the report files' ($allText -notmatch '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')

    # ================================================================ B  install on the fixtures
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $min = Join-Path $tmp 'min\mgg.db'
    foreach ($p in $two, $one, $min) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-SiteFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-SiteFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-SiteFixture -Path $min -Loads 2 -DriverPath $DriverPath -Minimal
    $r = Install $two
    Check "B1 installs on two loads: $nViews views, every one readable" ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0") $r.Output
    Check 'B1 the four setup tables were created empty' (@($setupNames | Where-Object { (N $two "SELECT COUNT(*) AS N FROM Setup_$_") -ne 0 }).Count -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0" -and $r.Output -notmatch 'created empty') $r.Output
    $r = Install $one
    Check 'B1 installs on one load, every view readable' ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0") $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $two "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'B1 every view answers SELECT * on the two-load store' ($bad.Count -eq 0) ($bad -join '; ')

    # ---------------------------------------------------------------- Site_Setting, Site_Rule
    $st = (Q $two 'SELECT * FROM Site_Setting')[0]
    Check 'B2 settings default with an empty setup table: 180, 10, 90, 50, 1; no tenant sharing, no classification label' ([int]$st.InactiveDays -eq 180 -and [int]$st.LargeSiteGB -eq 10 -and [int]$st.QuotaWarnPercent -eq 90 -and [int]$st.StorageJumpPercent -eq 50 -and [int]$st.StorageJumpMinGB -eq 1 -and $null -eq $st.TenantSharing -and $null -eq $st.ClassificationLabel) ($st | ConvertTo-Json -Compress)
    # the data date reads the feeds of the sites pack only (a spo-* feed of another pack, such as the preservation-hold feed of the retention pack, never moves it), and the pack has no feedless row in Mgg_PackFreshness
    $dd = (Q $two 'SELECT DataDate FROM Site_Setting')[0].DataDate
    $ddOwn = (Q $two "SELECT substr(MAX(l.EndedUtc), 1, 10) AS D FROM `"Load`" l WHERE l.Status = 'Complete' AND l.Feed IN (SELECT Feed FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NOT NULL AND Evidence = 0)")[0].D
    $ddDb = Join-Path $tmp 'dd\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ddDb); Copy-Item -LiteralPath $two -Destination $ddDb
    $ws = Open-MggStore -Path $ddDb -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $ws -Sql "INSERT INTO `"Load`" (Feed, Status, StartedUtc, EndedUtc, `"Rows`") VALUES ('spo-site-preservation-hold', 'Complete', '2099-06-01T00:00:00Z', '2099-06-01T00:05:00Z', 1)" } finally { Close-MggStore -Store $ws }
    Check 'B2 Site_Setting.DataDate is the date of the newest complete load of the feeds of the sites pack (Mgg_PackFreshness)' ($dd -and $dd -ceq $ddOwn) "$dd / $ddOwn"
    Check 'B2 a complete load of a spo-* feed of another pack, years later, does not move the data date' ((Q $ddDb 'SELECT DataDate FROM Site_Setting')[0].DataDate -ceq $dd) ((Q $ddDb 'SELECT DataDate FROM Site_Setting')[0].DataDate)
    Check 'B2 Mgg_PackFreshness has no feedless row for the landing table nobody fills (Spo_TenantSite is evidence-only; the fixture registers only some feeds, so other tables may show No feed)' ((N $two "SELECT COUNT(*) AS N FROM Mgg_PackFreshness WHERE Pack = 'sites' AND Feed IS NULL AND (',' || Tables || ',') LIKE '%,spo_tenantsite,%'") -eq 0)
    $ru = Q $two 'SELECT * FROM Site_Rule'
    Check 'B2 eighteen rules, all enabled but SEARCHOPEN (switched off by default), with their default priority (5 high, 7 medium, 6 low)' ($ru.Count -eq 18 -and (Names @($ru | Where-Object { $_.Enabled -ne 1 }) 'Rule') -eq 'SEARCHOPEN' -and @($ru | Where-Object { $_.Priority -eq 1 }).Count -eq 5 -and @($ru | Where-Object { $_.Priority -eq 2 }).Count -eq 7 -and @($ru | Where-Object { $_.Priority -eq 3 }).Count -eq 6) "$($ru.Count)"

    # ---------------------------------------------------------------- Site_Inventory
    $inv = Q $two 'SELECT * FROM Site_Inventory'
    $iv = @{}; foreach ($x in $inv) { $iv[(SN $x.SiteUrl)] = $x }
    Check 'B3 inventory: 15 sites, one row each, SiteKey in lower case without a slash' ($inv.Count -eq 15 -and @($inv | Select-Object -ExpandProperty SiteKey -Unique).Count -eq 15 -and @($inv | Where-Object { $_.SiteKey -cne $_.SiteKey.ToLowerInvariant() -or $_.SiteKey.EndsWith('/') }).Count -eq 0) "$($inv.Count)"
    Check 'B3 kinds: 2 Personal, 3 Group-connected, 7 Team site, 1 Communication, 2 Other' ((@($inv | Where-Object Kind -eq 'Personal').Count -eq 2) -and (@($inv | Where-Object Kind -eq 'Group-connected').Count -eq 3) -and (@($inv | Where-Object Kind -eq 'Team site').Count -eq 7) -and (@($inv | Where-Object Kind -eq 'Communication').Count -eq 1) -and (@($inv | Where-Object Kind -eq 'Other').Count -eq 2)) (($inv | Group-Object Kind | ForEach-Object { "$($_.Name)=$($_.Count)" }) -join ',')
    Check 'B3 owner status: 11 Scanned, 1 Site gone, 1 Not scanned (fresh), 2 Not collected (personal)' ((@($inv | Where-Object OwnerStatus -eq 'Scanned').Count -eq 11) -and $iv['vanished'].OwnerStatus -eq 'Site gone' -and $iv['fresh'].OwnerStatus -eq 'Not scanned' -and (@($inv | Where-Object OwnerStatus -eq 'Not collected').Count -eq 2))
    Check 'B3 owner counts: hr 2 people, finance 1, orphan 0, dead owners 2 of 2, guest owner 1, comms 0 people and 1 group, everyone principal 1' ($iv['hr'].DirectOwners -eq 2 -and $iv['finance'].DirectOwners -eq 1 -and $iv['orphan'].DirectOwners -eq 0 -and $iv['deadown'].DeadOwners -eq 2 -and $iv['deadown'].DirectOwners -eq 2 -and $iv['guestown'].GuestOwners -eq 1 -and $iv['comms'].DirectOwners -eq 0 -and $iv['comms'].OwnerGroups -eq 1 -and $iv['everyone'].EveryonePrincipals -eq 1)
    Check 'B3 a person listed in two roles counts once (hr: ada is administrator and owner)' ($iv['hr'].DirectOwners -eq 2)
    Check 'B3 group name and visibility from the directory; a group that is gone gives none, with the last load that had it' ($iv['hr'].GroupName -eq 'HR Team' -and $iv['hr'].GroupVisibility -eq 'Public' -and $iv['finance'].GroupVisibility -eq 'Private' -and $null -eq $iv['nogroup'].GroupName -and $null -ne $iv['nogroup'].GroupId -and $iv['nogroup'].GroupGone -eq 1 -and $iv['hr'].GroupGone -eq 0 -and $iv['orphan'].GroupGone -eq 0 -and $null -ne $iv['nogroup'].GroupLastSeen -and $null -eq $iv['hr'].GroupLastSeen)
    Check 'B3 size from the usage report (the report writes the URL with a trailing slash): hr 4 GB of 25, lockedro 96.0 percent' ($iv['hr'].BytesUsed -eq 4294967296 -and $iv['hr'].QuotaBytes -eq 26843545600 -and [double]$iv['lockedro'].PercentOfQuota -eq 96.0 -and $null -eq $iv['vanished'].BytesUsed)
    Check 'B3 activity: hr active, orphan inactive (400 days), deadown inactive; vanished has no row in the usage report: No data (not Inactive) although the site list has a modified time' ($iv['hr'].ActivityStatus -eq 'Active' -and $iv['orphan'].ActivityStatus -eq 'Inactive' -and $iv['deadown'].ActivityStatus -eq 'Inactive' -and $iv['vanished'].ActivityStatus -eq 'No data' -and $iv['vanished'].InUsageReport -eq 0 -and $iv['hr'].InUsageReport -eq 1 -and $iv['hr'].ActivityData -eq 'Usage report' -and $iv['vanished'].ActivityData -eq 'Site data only' -and $iv['vanished'].ObjectLastModified -and -not $iv['vanished'].ReportLastActivity -and $iv['orphan'].DaysSinceActivity -in 397, 398, 399 -and $iv['hr'].ReportAsOfUtc -eq (Get-Date).ToUniversalTime().AddDays(-2).ToString('yyyy-MM-dd') -and [int]$iv['hr'].ReportLagDays -in 1, 2)
    Check 'B3 lifecycle: lockedro Read-only, archived Archived, vanished Gone, hr Open' ($iv['lockedro'].LifecycleStatus -eq 'Read-only' -and $iv['archived'].LifecycleStatus -eq 'Archived' -and $iv['vanished'].LifecycleStatus -eq 'Gone' -and $iv['hr'].LifecycleStatus -eq 'Open')
    Check 'B3 sharing: guestown Anyone (rank 3), comms Organisation only (0), the rest New and existing guests (2); tenant default stands in as the most common (2); a site with no tenant row says Not collected' ($iv['guestown'].SharingSetting -eq 'Anyone' -and $iv['guestown'].SharingRank -eq 3 -and $iv['comms'].SharingRank -eq 0 -and $iv['hr'].SharingRank -eq 2 -and $iv['hr'].TenantRank -eq 2 -and $iv['vanished'].SharingSetting -eq 'Not collected')
    Check 'B3 created: from the site list; AgeDays is a number' ($iv['hr'].AgeDays -in 698, 699, 700, 701 -and $iv['fresh'].AgeDays -in 0, 1)
    Check 'B3 classification stays empty until a label is chosen in the setting' (@($inv | Where-Object { $null -ne $_.Classification }).Count -eq 0)

    # ---------------------------------------------------------------- Site_Flag
    $fl = Q $two 'SELECT * FROM Site_Flag'
    $fv = @{}; foreach ($x in $fl) { $fv[(SN $x.SiteUrl)] = $x }
    function Flagged([string]$flag) { Names ($fl | Where-Object { $_.$flag -eq 1 } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n' }
    Check 'B4 NoOwner: orphan and everyone (nobody owns it)' ((Flagged 'NoOwner') -eq 'everyone,orphan') (Flagged 'NoOwner')
    Check 'B4 OwnerGone: deadown only' ((Flagged 'OwnerGone') -eq 'deadown')
    Check 'B4 SingleOwner: finance only (comms is owned through a group, everyone has none)' ((Flagged 'SingleOwner') -eq 'finance')
    Check 'B4 ExternalOwner: guestown; OpenToEveryone: everyone; GroupGone: nogroup; PublicGroup: hr' ((Flagged 'ExternalOwner') -eq 'guestown' -and (Flagged 'OpenToEveryone') -eq 'everyone' -and (Flagged 'GroupGone') -eq 'nogroup' -and (Flagged 'PublicGroup') -eq 'hr')
    Check 'B4 Inactive: archived, deadown, od-bob, orphan (vanished is not in the usage report: No data, not inactive); InactiveLarge: orphan only (30 GB; deadown has 1 GB)' ((Flagged 'Inactive') -eq 'archived,deadown,od-bob,orphan' -and (Flagged 'InactiveLarge') -eq 'orphan') (Flagged 'Inactive')
    Check 'B4 NearQuota: lockedro; Locked: archived and lockedro; SiteGone: vanished; OpenerThanTenant: guestown; NoClassification: none without a label' ((Flagged 'NearQuota') -eq 'lockedro' -and (Flagged 'Locked') -eq 'archived,lockedro' -and (Flagged 'SiteGone') -eq 'vanished' -and (Flagged 'OpenerThanTenant') -eq 'guestown' -and (Flagged 'NoClassification') -eq '')
    Check 'B4 FlagCount: orphan 3, others by hand; nothing is hidden (15 rows), clean sites have 0' ($fl.Count -eq 15 -and $fv['orphan'].FlagCount -eq 3 -and $fv['guestown'].FlagCount -eq 2 -and $fv['lockedro'].FlagCount -eq 2 -and $fv['proj'].FlagCount -eq 0 -and $fv['comms'].FlagCount -eq 0 -and $fv['od-ada'].FlagCount -eq 0 -and $fv['fresh'].FlagCount -eq 0)
    Check 'B4 FlagList names the reasons' ($fv['orphan'].FlagList -eq 'NoOwner Inactive InactiveLarge' -and $fv['proj'].FlagList -eq '')
    Check 'B4 a personal site and a site not yet scanned get no owner rule (od-ada, fresh)' ($fv['od-ada'].NoOwner -eq 0 -and $fv['fresh'].NoOwner -eq 0 -and $fv['fresh'].SingleOwner -eq 0)

    # ---------------------------------------------------------------- Site_Action
    $ac = Q $two 'SELECT * FROM Site_Action'
    $cols = @($ac[0].PSObject.Properties.Name) -join ','
    Check 'B5 Site_Action columns are the eight of the contract, then RuleTitle (the rule title beside the key)' ($cols -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle') $cols
    Check 'B5 17 findings: 5 high (GroupGone holds 1 GB, the default limit), 4 medium, 8 low' ($ac.Count -eq 17 -and @($ac | Where-Object Priority -eq 1).Count -eq 5 -and @($ac | Where-Object Priority -eq 2).Count -eq 4 -and @($ac | Where-Object Priority -eq 3).Count -eq 8) "$($ac.Count)"
    Check 'B5 every row: Pack sites, ObjectType Site, a key, a detail and one plain sentence for the administrator' (@($ac | Where-Object { $_.Pack -ne 'sites' -or $_.ObjectType -ne 'Site' -or -not $_.ObjectKey -or -not $_.Detail -or -not $_.WhatToDo -or $_.WhatToDo -notmatch '\.$' -or (($_.WhatToDo -split '\. ').Count -gt 1 -and $_.Rule -ne 'GroupGone') }).Count -eq 0)
    Check 'B5 the rules found: all fourteen but NoClassification' (((@($ac | ForEach-Object { $_.Rule } | Sort-Object -Unique)) -join ',') -eq ((@('ExternalOwner', 'GroupGone', 'Inactive', 'InactiveLarge', 'Locked', 'NearQuota', 'NoOwner', 'OpenToEveryone', 'OpenerThanTenant', 'OwnerGone', 'PublicGroup', 'SingleOwner', 'SiteGone') | Sort-Object) -join ','))
    Check 'B5 an inactive large site gets InactiveLarge only: orphan has InactiveLarge and no Inactive finding' (@($ac | Where-Object { $_.ObjectKey -eq (Short 'orphan') -and $_.Rule -eq 'Inactive' }).Count -eq 0 -and @($ac | Where-Object { $_.ObjectKey -eq (Short 'orphan') -and $_.Rule -eq 'InactiveLarge' }).Count -eq 1)
    Check 'B5 counters equal the lists: every flag count is the rows of Site_Flag with the flag; action counts are the rows of Site_Action by priority' $(
        $k = (Q $two 'SELECT * FROM Site_Counter')[0]
        $ok = ($k.Sites -eq 15 -and $k.PersonalSites -eq 2 -and $k.GroupSites -eq 3 -and $k.ScannedSites -eq 11 -and $k.FlaggedSites -eq 11 -and $k.NoCreatedDate -eq 0 -and $k.BytesUsed -eq 100 * 1073741824)
        foreach ($f in 'NoOwner', 'OwnerGone', 'SingleOwner', 'ExternalOwner', 'OpenToEveryone', 'GroupGone', 'PublicGroup', 'Inactive', 'InactiveLarge', 'NearQuota', 'Locked', 'SiteGone', 'OpenerThanTenant', 'NoClassification') { if ([int]$k.$f -ne (N $two "SELECT COUNT(*) AS N FROM Site_Flag WHERE $f = 1")) { $ok = $false } }
        $ok -and $k.ActionHigh -eq (N $two 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1') -and $k.ActionMedium -eq (N $two 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 2') -and $k.ActionLow -eq (N $two 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3')
    )

    # ---------------------------------------------------------------- Site_Owner
    $ow = Q $two 'SELECT * FROM Site_Owner'
    Check 'B6 owner list: statuses Enabled, Disabled, Not in directory, Not a person; the guest is a Guest' (@($ow | Where-Object { $_.SiteKey -eq (Short 'deadown') -and $_.AccountStatus -eq 'Disabled' }).Count -eq 1 -and @($ow | Where-Object { $_.SiteKey -eq (Short 'deadown') -and $_.AccountStatus -eq 'Not in directory' }).Count -eq 1 -and @($ow | Where-Object { $_.PrincipalLabel -eq 'Guest' }).Count -eq 1 -and @($ow | Where-Object { $_.AccountStatus -eq 'Not a person' }).Count -eq 2 -and @($ow | Where-Object { $_.SiteKey -eq (Short 'hr') -and $_.Name -eq 'Ada Contoso' }).Count -eq 2)

    # ---------------------------------------------------------------- Site_CreatedMonth, Site_StorageEntitlement, Site_ScanHealth
    $cm = Q $two 'SELECT * FROM Site_CreatedMonth'
    Check 'B7 created per month: the months add up to 15 sites, the running total per kind ends at the kind total, MonthStart is an ISO time' (($cm | Measure-Object Sites -Sum).Sum -eq 15 -and @($cm | Where-Object { $_.Kind -eq 'Team site' } | Sort-Object Month | Select-Object -Last 1)[0].CumulativeSites -eq 7 -and @($cm | Where-Object { $_.MonthStart -notmatch '^\d{4}-\d{2}-01T00:00:00Z$' }).Count -eq 0)
    $se = (Q $two 'SELECT * FROM Site_StorageEntitlement')[0]
    Check 'B7 storage entitlement without a setup row: used 100 GB, no entitlement, status says so' ($se.UsedBytes -eq 100 * 1073741824 -and $se.TotalBytes -eq 0 -and $null -eq $se.PercentUsed -and $se.Status -eq 'No entitlement entered' -and $se.SitesInReport -eq 13)
    $sh = Q $two 'SELECT * FROM Site_ScanHealth ORDER BY Sort'
    Check 'B7 scan health: three rows; owners 13 in scope, 12 visited, 1 waiting; property bag 11 visited, 1 waiting, 1 failed' ($sh.Count -eq 3 -and $sh[0].SitesInScope -eq 13 -and $sh[0].Visited -eq 12 -and $sh[0].NotYetVisited -eq 1 -and $sh[0].Failed -eq 0 -and $sh[2].Visited -eq 11 -and $sh[2].Failed -eq 1 -and $sh[2].NotYetVisited -eq 1 -and $sh[0].Registered -eq 1) (($sh | ForEach-Object { "$($_.Feed):$($_.SitesInScope)/$($_.Visited)/$($_.NotYetVisited)/$($_.Failed)" }) -join ' ')

    # ---------------------------------------------------------------- Site_Change
    $ch = Q $two 'SELECT * FROM Site_Change'
    Check 'B8 change log: 5 changes: created fresh, deleted oldsite, owner added bob, owner removed zed, storage grew on proj' ($ch.Count -eq 5 -and (Names $ch 'Change') -eq 'Created,Deleted,OwnerAdded,OwnerRemoved,StorageGrew') (Names $ch 'Change')
    $sg = @($ch | Where-Object Change -eq 'StorageGrew')[0]
    Check 'B8 storage grew: proj, 2 GB to 8 GB, a delta of 6 GB; the load ids and times are those of the newest and the one before' ($sg.SiteKey -eq (Short 'proj') -and $sg.OldValue -eq 2 * 1073741824 -and $sg.NewValue -eq 8 * 1073741824 -and $sg.DeltaBytes -eq 6 * 1073741824 -and $sg.LoadId -gt $sg.PreviousLoadId -and $sg.LoadedUtc -gt $sg.PreviousLoadedUtc)
    Check 'B8 owner changes name the person and role, only for proj (the one site whose owners changed)' (@($ch | Where-Object { $_.Change -like 'Owner*' -and $_.SiteKey -eq (Short 'proj') }).Count -eq 2 -and @($ch | Where-Object { $_.Change -eq 'OwnerAdded' -and $_.Detail -like 'OwnersGroup: Bob Contoso*' }).Count -eq 1 -and @($ch | Where-Object { $_.Change -eq 'OwnerRemoved' -and $_.Detail -like '*Zed Contoso*' }).Count -eq 1)
    Check 'B8 created and deleted by site id: fresh created, oldsite deleted' (@($ch | Where-Object { $_.Change -eq 'Created' -and $_.SiteKey -eq (Short 'fresh') }).Count -eq 1 -and @($ch | Where-Object { $_.Change -eq 'Deleted' -and $_.SiteKey -eq (Short 'oldsite') }).Count -eq 1)
    Check 'B8 one load: no change at all' ((N $one 'SELECT COUNT(*) AS N FROM Site_Change') -eq 0)

    # ---------------------------------------------------------------- Site_CounterHistory
    $hs = Q $two 'SELECT * FROM Site_CounterHistory'
    Check 'B9 counter history: two loads of the site list (15 and 15 sites, 2 personal), two of the usage report (14 and 13 sites, 100.0 GB in the newest)' (@($hs | Where-Object { $_.Subject -eq 'Site list' -and $_.Metric -eq 'Sites' }).Count -eq 2 -and @($hs | Where-Object { $_.Subject -eq 'Site list' -and $_.Metric -eq 'Sites' -and $_.Value -eq 15 }).Count -eq 2 -and (@($hs | Where-Object { $_.Metric -eq 'Sites in the report' } | Sort-Object LoadId | ForEach-Object { $_.Value }) -join ',') -eq '14,13' -and @($hs | Where-Object { $_.Metric -eq 'Storage used (GB)' } | Sort-Object LoadId | Select-Object -Last 1)[0].Value -eq 100) (($hs | ForEach-Object { "$($_.Metric)=$($_.Value)" }) -join ' ')

    # ================================================================ C  setup tables change the answers
    $sd = Join-Path $tmp 'setup\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $sd); Copy-Item $two $sd
    $r = Install $sd
    Csv $sd 'SiteRule' "Rule,Enabled,Priority`nNoOwner,0,1`nPublicGroup,1,1`nSiteGone,no,`nInactive,1,9"
    Check 'C1 SiteRule: a rule switched off leaves Site_Action; a changed priority moves; an unusable priority is the default; no row = default' ((N $sd "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'NoOwner'") -eq 0 -and (N $sd "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'SiteGone'") -eq 0 -and (N $sd "SELECT Priority AS N FROM Site_Action WHERE Rule = 'PublicGroup'") -eq 1 -and (N $sd "SELECT MIN(Priority) AS N FROM Site_Action WHERE Rule = 'Inactive'") -eq 3 -and (N $sd "SELECT Priority AS N FROM Site_Action WHERE Rule = 'GroupGone'") -eq 1)
    $k = (Q $sd 'SELECT * FROM Site_Counter')[0]
    Check 'C1 the action counters follow the rules (high 4: OwnerGone, OpenToEveryone, PublicGroup, GroupGone; low without NoOwner and SiteGone) and the flags do not' ($k.ActionHigh -eq 4 -and $k.ActionLow -eq 6 -and $k.NoOwner -eq 2 -and $k.SiteGone -eq 1 -and $k.ActionHigh -eq (N $sd 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1') -and $k.ActionLow -eq (N $sd 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3')) ($k | ConvertTo-Json -Compress)
    Csv $sd 'SiteSetting' "Setting,Value`nInactiveDays,40`nLargeSiteGB,40`nQuotaWarnPercent,50`nTenantSharing,Disabled`nClassificationLabel,Classification"
    Csv $sd 'SitePropertyMap' "PropertyKey,Label`nCONTOSO_classification,Classification`ncontoso_retention,Retention class"
    $k = (Q $sd 'SELECT * FROM Site_Counter')[0]
    Check 'C2 SiteSetting: inactive after 40 days adds lockedro (5 inactive); a large limit of 40 GB leaves none inactive-and-large; 50 percent warns finance (80), lockedro and orphan? (30 of 100: no)' ($k.Inactive -eq 5 -and $k.InactiveLarge -eq 0 -and $k.NearQuota -eq 2) ($k | ConvertTo-Json -Compress)
    Check 'C2 TenantSharing Disabled: every site with a sharing setting above Organisation only is more open (12)' ($k.OpenerThanTenant -eq 12) "$($k.OpenerThanTenant)"
    $p = Q $sd 'SELECT * FROM Site_Property'
    Check 'C3 SitePropertyMap: two keys become labels (matched without case), nothing else is shown: 2 Classification values, 1 Retention class' ($p.Count -eq 3 -and @($p | Where-Object Label -eq 'Classification').Count -eq 2 -and @($p | Where-Object { $_.Label -eq 'Retention class' -and $_.Value -eq '7 years' }).Count -eq 1)
    Check 'C3 the classification label gives each site its value (hr, finance: Internal) and NoClassification flags the 11 other non-personal sites' ((N $sd "SELECT COUNT(*) AS N FROM Site_Inventory WHERE Classification = 'Internal'") -eq 2 -and $k.NoClassification -eq 11 -and (N $sd "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'NoClassification'") -eq 11) "$($k.NoClassification)"
    Csv $sd 'SiteStorageEntitlement' "Kind,Label,Gigabytes`nEntitled,Base,60`nPurchased,Extra,20`nEntitled,More,10"
    $se = (Q $sd 'SELECT * FROM Site_StorageEntitlement')[0]
    Check 'C4 entitlement: entitled 70 GB, purchased 20 GB, used 100 GB: 111.1 percent, over entitlement' ($se.EntitledBytes -eq 70 * 1073741824 -and $se.PurchasedBytes -eq 20 * 1073741824 -and $se.TotalBytes -eq 90 * 1073741824 -and [double]$se.PercentUsed -eq 111.1 -and $se.Status -eq 'Over entitlement') ($se | ConvertTo-Json -Compress)
    Csv $sd 'SiteStorageEntitlement' "Kind,Label,Gigabytes`nEntitled,Base,51200"
    Check 'C4 within entitlement at 51200 GB (0.2 percent)' ((Q $sd 'SELECT Status FROM Site_StorageEntitlement')[0].Status -eq 'Within entitlement' -and [double](Q $sd 'SELECT PercentUsed FROM Site_StorageEntitlement')[0].PercentUsed -eq 0.2)
    Csv $sd 'SiteSetting' "Setting,Value`nGroupGoneMinGB,5"
    Csv $sd 'SiteRule' "Rule,Enabled,Priority"
    $k = (Q $sd 'SELECT * FROM Site_Counter')[0]
    Check 'C4b GroupGoneMinGB 5: the 1 GB site is a medium finding (priority 2), counters agree with the list' ((N $sd "SELECT Priority AS N FROM Site_Action WHERE Rule = 'GroupGone'") -eq 2 -and $k.ActionHigh -eq (N $sd 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1') -and $k.ActionMedium -eq (N $sd 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 2'))
    Csv $sd 'SiteRule' "Rule,Enabled,Priority`nGroupGone,1,3"
    Check 'C4c SiteRule gives GroupGone priority 3: it overrides the size rule, counters agree' ((N $sd "SELECT Priority AS N FROM Site_Action WHERE Rule = 'GroupGone'") -eq 3 -and (Q $sd 'SELECT * FROM Site_Counter')[0].ActionLow -eq (N $sd 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3'))
    Csv $sd 'SiteSetting' "Setting,Value`nStorageJumpMinGB,10"
    Check 'C5 StorageJumpMinGB 10: a 6 GB jump is no longer listed' ((N $sd "SELECT COUNT(*) AS N FROM Site_Change WHERE Change LIKE 'Storage%'") -eq 0)

    # ---------------------------------------------------------------- usage report without site ids: matched by URL
    $nu = Join-Path $tmp 'noid\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $nu); Copy-Item $two $nu
    $s2 = Open-MggStore -Path $nu -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $s2 -Sql 'UPDATE Report_SharePointSiteUsageDetail SET Site_Id = NULL' } finally { Close-MggStore -Store $s2 }
    $r = Install $nu
    Check 'B10 a usage report without site ids is matched by URL: same 100 GB, same findings; the storage change still names the site' ($r.Code -eq 0 -and (Q $nu 'SELECT BytesUsed AS N FROM Site_Counter')[0].N -eq 100 * 1073741824 -and (N $nu 'SELECT COUNT(*) AS N FROM Site_Action') -eq 17 -and @(Q $nu "SELECT SiteKey FROM Site_Change WHERE Change = 'StorageGrew'")[0].SiteKey -eq (Short 'proj')) $r.Output

    # ================================================================ D  the minimal store: only the site list
    $r = Install $min
    Check "D1 installs on a store with only spo-sites: $nViews views, every one readable" ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0") $r.Output
    Check 'D1 the other landing tables were made empty' ($r.Output -match 'landingTable=Spo_SiteOwner ' -and $r.Output -match 'landingTable=Report_SharePointSiteUsageDetail ' -and $r.Output -match 'landingTable=Spo_TenantSite ' -and $r.Output -match 'landingTable=Entra_Group ') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $min "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'D1 every view answers SELECT * on the minimal store' ($bad.Count -eq 0) ($bad -join '; ')
    $mi = Q $min 'SELECT * FROM Site_Inventory'
    Check 'D2 inventory from the site list alone: 15 sites, no size, owners "Not scanned", kinds Other and Personal, no group' ($mi.Count -eq 15 -and @($mi | Where-Object { $null -ne $_.BytesUsed }).Count -eq 0 -and @($mi | Where-Object { $_.OwnerStatus -eq 'Not scanned' }).Count -eq 13 -and @($mi | Where-Object { $_.Kind -eq 'Other' }).Count -eq 13 -and @($mi | Where-Object { $_.Kind -eq 'Personal' }).Count -eq 2)
    $km = (Q $min 'SELECT * FROM Site_Counter')[0]
    Check 'D2 without owners, usage report and directory: no owner rule fires and no site is called inactive (no usage report: every site is No data; the counters that rest on a feed that was not read are NULL, never 0)' ($null -eq $km.NoOwner -and $null -eq $km.OwnerGone -and $null -eq $km.GroupGone -and $null -eq $km.Inactive -and $km.NoActivityDataSites -eq 15 -and $null -eq $km.InactiveLarge -and $null -eq $km.ScannedSites -and $null -eq $km.NearQuota) ($km | ConvertTo-Json -Compress)
    Check 'D2 without the visit feeds the scan-health rows say Registered 0 and nothing in scope' ((Q $min 'SELECT * FROM Site_ScanHealth').Count -eq 3 -and @(Q $min 'SELECT * FROM Site_ScanHealth' | Where-Object { $_.Registered -ne 0 -or $_.SitesInScope -ne 0 }).Count -eq 0)
    Check 'D2 the change view works with the site list only (created and deleted)' ((N $min "SELECT COUNT(*) AS N FROM Site_Change WHERE Change IN ('Created', 'Deleted')") -eq 2 -and (N $min 'SELECT COUNT(*) AS N FROM Site_Change') -eq 2)

    # round 16 (asks 61, 62): the typed storage is there without the usage report; the lifecycle topic counts what was read and says what was not
    $ss0 = (Q $min 'SELECT * FROM Site_StorageSetting')[0]
    Check 'D2b Site_StorageSetting without any entitlement row: no bytes, Status No entitlement entered (one row)' ((Q $min 'SELECT COUNT(*) AS N FROM Site_StorageSetting')[0].N -eq 1 -and [string]::IsNullOrEmpty([string]$ss0.EntitledBytes) -and $ss0.TotalBytes -eq 0 -and $ss0.Status -eq 'No entitlement entered')
    Csv $min 'SiteStorageEntitlement' "Kind,Label,Gigabytes`nEntitled,Base,60`nPurchased,Extra,20"
    $ss1 = (Q $min 'SELECT * FROM Site_StorageSetting')[0]; $se1 = (Q $min 'SELECT * FROM Site_StorageEntitlement')[0]
    Check 'D2b the typed entitlement (60 + 20 GB) is in Site_StorageSetting while there is no usage report; Site_StorageEntitlement says No usage data and has no percent' ($ss1.EntitledBytes -eq 60 * 1073741824 -and $ss1.PurchasedBytes -eq 20 * 1073741824 -and $ss1.TotalBytes -eq 80 * 1073741824 -and $ss1.Status -eq 'Entered' -and $se1.Status -eq 'No usage data' -and [string]::IsNullOrEmpty([string]$se1.PercentUsed))
    $lc = (Q $min "SELECT Figure, Unit, Note, State, Sentence FROM Site_Status WHERE Topic = 'lifecycle'")[0]
    Check 'D2c lifecycle with the site list only: a counted figure (sites no longer answering), Note partial, never good, and the sentence says what was not collected (it was NULL)' ($null -ne $lc.Figure -and -not [string]::IsNullOrEmpty([string]$lc.Figure) -and $lc.Note -eq 'partial' -and $lc.State -ne 'good' -and $lc.Sentence -match 'not collected') "$($lc | ConvertTo-Json -Compress)"

    # ================================================================ D3  site with a group id, no groups load
    $ng = Join-Path $tmp 'nogroups\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ng)
    New-SiteFixture -Path $ng -Loads 2 -DriverPath $DriverPath -NoGroups
    $r = Install $ng
    Check 'D3 no groups feed: installs, views read' ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0") $r.Output
    $gx = @{}; foreach ($x in (Q $ng 'SELECT SiteKey, GroupId, GroupGone FROM Site_Inventory')) { $gx[$x.SiteKey] = $x }
    Check 'D3 without a groups load GroupGone is NULL for a site with a group id, 0 for a site without one; no GroupGone flag or finding' ($null -eq $gx[(Short 'nogroup')].GroupGone -and $gx[(Short 'orphan')].GroupGone -eq 0 -and (N $ng 'SELECT COUNT(*) AS N FROM Site_Flag WHERE GroupGone = 1') -eq 0 -and (N $ng "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'GroupGone'") -eq 0)

    # ================================================================ D4  two kinds of owner, two kinds of access
    $mm = Q $two 'SELECT * FROM Site_OwnerMismatch'
    $mh = @($mm | Where-Object { $_.SiteKey -eq (Short 'hr') })[0]; $mf = @($mm | Where-Object { $_.SiteKey -eq (Short 'finance') })[0]
    Check 'D4 owner mismatch: one row per scanned group-connected site (hr, finance, nogroup); hr differs (group only 1, site only 1), finance agrees' ($mm.Count -eq 3 -and $mh.GroupOwners -eq 2 -and $mh.SiteOwners -eq 2 -and $mh.OnlyOnGroup -eq 1 -and $mh.OnlyOnSite -eq 1 -and $mh.Differ -eq 1 -and $mf.Differ -eq 0 -and $mf.OnlyOnGroup -eq 0 -and $mf.OnlyOnSite -eq 0) (($mm | ForEach-Object { "$($_.SiteKey -replace '^.*/','')=$($_.Differ)" }) -join ' ')
    $ngo = Join-Path $tmp 'nogo\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ngo)
    New-SiteFixture -Path $ngo -Loads 2 -DriverPath $DriverPath -NoGroupOwners
    $r = Install $ngo
    $mn = Q $ngo 'SELECT * FROM Site_OwnerMismatch'
    Check 'D4 without group owners the group side is NULL and Differ is NULL, the site side is still counted' ($r.Code -eq 0 -and $mn.Count -eq 3 -and @($mn | Where-Object { $null -ne $_.GroupOwners -or $null -ne $_.OnlyOnGroup -or $null -ne $_.Differ }).Count -eq 0 -and @($mn | Where-Object { $_.SiteKey -eq (Short 'hr') })[0].SiteOwners -eq 2)
    $ga = Q $two 'SELECT * FROM Site_GroupAccess'
    $gh = @($ga | Where-Object { $_.SiteKey -eq (Short 'hr') })[0]
    Check 'D4 access through the group: hr has 4 members of which 1 guest, finance 2; the site whose group is gone says No member data' ($ga.Count -eq 3 -and $gh.Members -eq 4 -and $gh.GuestMembers -eq 1 -and @($ga | Where-Object { $_.SiteKey -eq (Short 'finance') })[0].Members -eq 2 -and @($ga | Where-Object { $_.SiteKey -eq (Short 'nogroup') })[0].MemberStatus -eq 'No member data')
    $kk = (Q $two 'SELECT * FROM Site_Counter')[0]
    Check 'D4 counter: GroupsLoaded 1; storage held by sites whose group is gone is 1 GB (nogroup)' ($kk.GroupsLoaded -eq 1 -and $kk.GroupGoneBytes -eq 1073741824) ($kk | ConvertTo-Json -Compress)
    Check 'D4 without a groups load GroupsLoaded is 0' ((Q $ng 'SELECT GroupsLoaded FROM Site_Counter')[0].GroupsLoaded -eq 0)

    # ================================================================ F  landing-tables.txt: every view reads on a store where no feed has ever run
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $r = Install $empty
    Check "F1 installs on a completely empty store (no feed, no table): $nViews views, none unreadable" ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0") $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $empty "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'F1 every view can be read (SELECT * FROM view) on the empty store' ($bad.Count -eq 0) ($bad -join '; ')
    $k = (Q $empty 'SELECT * FROM Site_Counter')[0]
    Check 'F1 on the empty store the headline numbers are zero, the history and the changes are empty, scan health has three rows' ($null -eq $k.Sites -and $k.ActionHigh -eq 0 -and $null -eq $k.FlaggedSites -and (N $empty 'SELECT COUNT(*) AS N FROM Site_CounterHistory') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Site_Change') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Site_ScanHealth') -eq 3 -and (N $empty 'SELECT COUNT(*) AS N FROM Site_Action') -eq 0)
    Check 'F1 on the empty store the entitlement view still answers one row: no entitlement entered' ((Q $empty 'SELECT Status FROM Site_StorageEntitlement')[0].Status -eq 'No entitlement entered')
    $landed = @([regex]::Matches(($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n", '\b((?:Spo|Entra|Report|Teams)_[A-Za-z0-9]+?)(?:_Current)?\b(?=\s|\)|,|;|$)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $declTables = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\sites\landing-tables.txt')), '(?m)^((?:Spo|Entra|Report|Teams)_\w+)\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    Check 'F2 every landing table views.sql names is declared in landing-tables.txt, and every declared one is read' ((@($landed | Where-Object { $declTables -notcontains $_ }).Count -eq 0) -and (@($declTables | Where-Object { $landed -notcontains $_ }).Count -eq 0)) ("read=" + ($landed -join ',') + " declared=" + ($declTables -join ','))
    $ph = N $empty "SELECT COUNT(*) AS N FROM Meta WHERE ""Key"" LIKE 'LandingPlaceholder:%'"
    Check 'F3 every declared table is an empty placeholder after that install, none is registered for a feed' ($ph -eq $declTables.Count -and (N $empty 'SELECT COUNT(*) AS N FROM FeedTable') -eq 0) "placeholders=$ph declared=$($declTables.Count)"
    $rotDb = Join-Path $tmp 'rot\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $rotDb)
    Check 'F4 the guard works: a declaration without a column a view reads is found (Spo_Site.IsPersonalSite removed from a copy)' $(
        $copy = Join-Path $tmp 'rotreports'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $copy 'sites')
        Copy-Item (Join-Path $root 'reports\sites\views.sql') (Join-Path $copy 'sites')
        Copy-Item (Join-Path $root 'reports\sites\setup-tables.txt') (Join-Path $copy 'sites')
        [IO.File]::WriteAllText((Join-Path $copy 'sites\landing-tables.txt'), (([IO.File]::ReadAllText((Join-Path $root 'reports\sites\landing-tables.txt'))) -replace ', IsPersonalSite', ''))
        $cfgR = Join-Path $copy 'mgg.json'
        @{ database = $rotDb; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $copy } } | ConvertTo-Json | Set-Content -LiteralPath $cfgR -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfgR -Report sites 2>&1 | Out-String
        $o -match 'notReadable=[1-9]' -and $o -match 'IsPersonalSite')

    # ---------------------------------------------------------------- Site_Ownership (the ownership contract of the home page, docs\reports.md)
    $so = Q $two 'SELECT * FROM Site_Ownership'
    $oc = (Q $two "SELECT name FROM pragma_table_info('Site_Ownership') ORDER BY cid") | ForEach-Object { $_.name }
    Check 'B9 Site_Ownership has the contract columns, in order' (($oc -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,PersonKey,PersonName,PersonState,OwnerCount,IsSoleOwner') ($oc -join ',')
    Check 'B9 Site_Ownership: 15 rows (a person once per site, even as administrator and member of the owners group); groups and everyone get none; Pack sites, ObjectType Site' ($so.Count -eq 15 -and @($so | Where-Object { $_.Pack -ne 'sites' -or $_.ObjectType -ne 'Site' }).Count -eq 0 -and @($so | Where-Object { $_.ObjectKey -like '*/sites/comms' -or $_.ObjectKey -like '*/sites/everyone' }).Count -eq 0)
    $sx = @{}; foreach ($x in $so) { $sx[(SN $x.ObjectKey) + '|' + $x.PersonName] = $x }
    Check 'F1 owner state in the words of the other packs: hr Owned by people, comms Owned through a group (not No owner), orphan No owner, fresh and a personal site Not known; people and groups are counted apart' ($iv['hr'].OwnerState -eq 'Owned by people' -and $iv['comms'].OwnerState -eq 'Owned through a group' -and $iv['comms'].DirectOwners -eq 0 -and $iv['comms'].OwnerGroups -eq 1 -and $iv['orphan'].OwnerState -eq 'No owner' -and $iv['fresh'].OwnerState -eq 'Not known' -and $iv['od-ada'].OwnerState -eq 'Not known') ($iv['comms'] | Select-Object OwnerState, DirectOwners, OwnerGroups | ConvertTo-Json -Compress)
    Check 'F1 OwnerCount in Site_Ownership counts people only (hr 2) and a group beside one person is not a sole owner' ((@($so | Where-Object { (SN $_.ObjectKey) -eq 'hr' }) | Select-Object -First 1).OwnerCount -eq 2 -and @($so | Where-Object { $_.IsSoleOwner -eq 1 -and (SN $_.ObjectKey) -in @($iv.Keys | Where-Object { $iv[$_].OwnerGroups -gt 0 }) }).Count -eq 0)
    Check 'F1 NEGATIVE CONTROL: a site owned only through a group has no row in Site_Ownership and is still not No owner (no NoOwner flag)' (@($so | Where-Object { (SN $_.ObjectKey) -eq 'comms' }).Count -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Site_Inventory WHERE OwnerState = 'Owned through a group' AND SiteKey IN (SELECT SiteKey FROM Site_Flag WHERE NoOwner = 1)") -eq 0)
    $del = @($ac | Where-Object { $_.WhatToDo -match '(?i)\b(delete|deleting|archive|retire)\b' -and $_.WhatToDo -notmatch '(?i)check' })
    Check 'F2 every site finding that proposes to delete, archive or retire says Check first' ($del.Count -eq 0) (($del | ForEach-Object { $_.Rule }) -join ',')
    Check 'B9 Site_Ownership states: Dan Disabled, Eve Gone (not in the directory), Jo Guest, the others Active; never empty here (the users are loaded)' ($sx['deadown|Dan Contoso'].PersonState -eq 'Disabled' -and $sx['deadown|Eve Contoso'].PersonState -eq 'Gone' -and $sx['guestown|Jo Fabrikam'].PersonState -eq 'Guest' -and $sx['hr|Ada Contoso'].PersonState -eq 'Active' -and @($so | Where-Object { -not $_.PersonState }).Count -eq 0)
    Check 'B9 Site_Ownership counts: Finance has one owner, Cy, who owns it alone; HR has two, neither alone (Ada is listed twice on the site and counted once)' ($sx['finance|Cy Contoso'].OwnerCount -eq 1 -and $sx['finance|Cy Contoso'].IsSoleOwner -eq 1 -and $sx['hr|Ada Contoso'].OwnerCount -eq 2 -and $sx['hr|Ada Contoso'].IsSoleOwner -eq 0 -and $sx['hr|Bob Contoso'].IsSoleOwner -eq 0 -and (@($so | Where-Object { $_.IsSoleOwner -eq 1 }).Count -eq 1))
    Check 'B9 Site_Ownership: the person key is the lower case object id, the same as the directory user (every owner but Eve, who is not in the directory)' ((N $two "SELECT COUNT(*) AS N FROM Site_Ownership o JOIN Entra_User_Current u ON lower(u.Id) = o.PersonKey") -eq $so.Count - 1)
    $mn = Q $min 'SELECT COUNT(*) AS N FROM Site_Ownership'
    Check 'B9 Site_Ownership on the minimal store (no owner feed landed): no row' ($mn[0].N -eq 0)

    # ================================================================ G  exposure: search restriction (spo-site-admin) and root-web access (spo-site-access)
    $ex = Join-Path $tmp 'exposure\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ex)
    New-SiteFixture -Path $ex -Loads 2 -DriverPath $DriverPath -Exposure
    $r = Install $ex
    Check "G1 installs on the exposure fixture: $nViews views, every one readable" ($r.Code -eq 0 -and $r.Output -match "views=$nViews notReadable=0" -and $r.Output -match 'table=Site_SearchExposure rows=13') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $ex "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'G1 every view answers SELECT * on the exposure store' ($bad.Count -eq 0) ($bad -join '; ')
    $as = Q $ex 'SELECT * FROM Site_AdminSetting'
    $av = @{}; foreach ($x in $as) { $av[(SN $x.SiteUrl)] = $x }
    Check 'G2 admin settings: 15 rows; read status Read 9, Not allowed 1 (lockedro, 403), Not found 1 (archived, 404), Site gone 1 (vanished), Not read yet 1 (fresh), Not collected 2 (personal)' ($as.Count -eq 15 -and @($as | Where-Object ReadStatus -eq 'Read').Count -eq 9 -and $av['lockedro'].ReadStatus -eq 'Not allowed' -and $av['archived'].ReadStatus -eq 'Not found' -and $av['vanished'].ReadStatus -eq 'Site gone' -and $av['fresh'].ReadStatus -eq 'Not read yet' -and @($as | Where-Object ReadStatus -eq 'Not collected').Count -eq 2) (($as | ForEach-Object { "$(SN $_.SiteUrl)=$($_.ReadStatus)" }) -join ',')
    Check 'G3 search restriction: Restricted hr, nogroup, proj; Not restricted finance, orphan, deadown, everyone, comms; Unknown guestown, lockedro, archived, vanished, fresh; personal sites Not applicable' ((Names ($as | Where-Object { $_.SearchRestriction -eq 'Restricted' } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n') -eq 'hr,nogroup,proj' -and (Names ($as | Where-Object { $_.SearchRestriction -eq 'Not restricted' } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n') -eq 'comms,deadown,everyone,finance,orphan' -and (Names ($as | Where-Object { $_.SearchRestriction -eq 'Unknown' } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n') -eq 'archived,fresh,guestown,lockedro,vanished' -and @($as | Where-Object SearchRestriction -eq 'Not applicable').Count -eq 2)
    Check 'G3 a read site whose answer lacks the property is Unknown with the reason "Not returned by the tenant", never Not restricted; the other unknown reasons are named' ($av['guestown'].SearchRestriction -eq 'Unknown' -and $av['guestown'].UnknownReason -eq 'Not returned by the tenant' -and $null -eq $av['guestown'].RestrictContentOrgWideSearch -and $av['lockedro'].UnknownReason -match 'not allowed' -and $av['archived'].UnknownReason -match 'does not know' -and $av['fresh'].UnknownReason -match 'not read this site yet' -and $av['vanished'].UnknownReason -match 'gone')
    Check 'G3 sharing as a number is turned into its name (hr 1 = ExternalUserSharingOnly, comms 0 = Disabled), as a name stays; label as returned' ($av['hr'].SharingCapability -eq 'ExternalUserSharingOnly' -and $av['comms'].SharingCapability -eq 'Disabled' -and $av['finance'].SharingCapability -eq 'ExternalUserSharingOnly' -and $av['hr'].SensitivityLabel -eq 'General' -and $av['comms'].SensitivityLabel -eq 'label-confidential' -and $av['hr'].RestrictedAccessControl -eq 0 -and $av['hr'].RestrictedGroupCount -eq 0 -and $av['hr'].ConditionalAccess -eq 'AllowFullAccess' -and $av['hr'].DenyAddAndCustomizePages -eq 'Enabled')
    $ivx = @{}; foreach ($x in (Q $ex 'SELECT * FROM Site_Inventory')) { $ivx[(SN $x.SiteUrl)] = $x }
    Check 'G4 the admin feed also fills the tenant properties of the inventory: comms has the label and Organisation only; the sites it did not read keep what the sweep landed (lockedro Read-only, archived Archived); the numbers of the rest are as without it' ($ivx['comms'].SensitivityLabel -eq 'label-confidential' -and $ivx['comms'].SharingRank -eq 0 -and $ivx['lockedro'].LifecycleStatus -eq 'Read-only' -and $ivx['archived'].LifecycleStatus -eq 'Archived' -and $ivx['guestown'].SharingRank -eq 3 -and $ivx['hr'].SharingRank -eq 2)
    $sm = Q $ex 'SELECT * FROM Site_AccessSummary'
    $sv = @{}; foreach ($x in $sm) { $sv[(SN $x.SiteUrl)] = $x }
    Check 'G5 access summary: one row per visited site (12); hr 2 people, 1 group (the Microsoft 365 claim), 2 with Full Control, no everyone' ($sm.Count -eq 12 -and $sv['hr'].People -eq 2 -and $sv['hr'].Groups -eq 1 -and $sv['hr'].FullControl -eq 2 -and $sv['hr'].HasEveryone -eq 0 -and $sv['hr'].HasEEEU -eq 0 -and $sv['hr'].Principals -eq 3)
    Check 'G5 finance: 1 person, 1 guest, EEEU through the site group with Edit (EveryoneEdit 1); orphan: Everyone directly with Read (EveryoneEdit 0); everyone: both, best role Contribute' ($sv['finance'].People -eq 1 -and $sv['finance'].Guests -eq 1 -and $sv['finance'].HasEEEU -eq 1 -and $sv['finance'].EveryoneRole -eq 'Edit' -and $sv['finance'].EveryoneEdit -eq 1 -and $sv['orphan'].HasEveryone -eq 1 -and $sv['orphan'].EveryoneRole -eq 'Read' -and $sv['orphan'].EveryoneEdit -eq 0 -and $sv['everyone'].HasEveryone -eq 1 -and $sv['everyone'].HasEEEU -eq 1 -and $sv['everyone'].EveryoneRole -eq 'Contribute' -and $sv['everyone'].EveryoneEdit -eq 1)
    Check 'G5 Limited Access does not count (guestown: Everyone holds only Limited Access, so no everyone grant; the guest and ada count); a truncated site is Partly read (archived); a deleted site is Site gone' ($sv['guestown'].HasEveryone -eq 0 -and $sv['guestown'].Guests -eq 1 -and $sv['guestown'].People -eq 1 -and $sv['guestown'].LimitedOnly -eq 1 -and $sv['hr'].LimitedOnly -eq 0 -and $sv['archived'].AccessStatus -eq 'Partly read' -and $sv['archived'].Truncated -eq 1 -and $sv['vanished'].AccessStatus -eq 'Site gone' -and $sv['hr'].AccessStatus -eq 'Read')
    $ac2 = Q $ex 'SELECT * FROM Site_Access'
    $kd = @{}; foreach ($x in $ac2) { $kd[(SN $x.SiteUrl) + '|' + $x.Name] = $x }
    Check 'G6 per principal: the guest is a Guest via site group; the Microsoft 365 claim is "Via Microsoft 365 group claim"; the unknown claim is Other claim; Everyone direct; an everyone claim in a site group says which group' ($kd['finance|Jo Fabrikam'].PrincipalKind -eq 'Guest' -and $kd['finance|Jo Fabrikam'].HowGranted -eq 'Via site group' -and $kd['hr|HR Team'].PrincipalKind -eq 'Microsoft 365 group' -and $kd['hr|HR Team'].HowGranted -eq 'Via Microsoft 365 group claim' -and $kd['everyone|Odd claim'].PrincipalKind -eq 'Other claim' -and $kd['everyone|Everyone'].HowGranted -eq 'Direct' -and $kd['finance|Everyone except external users'].ViaGroups -eq 'Finance Members' -and $kd['finance|Everyone except external users'].PrincipalKind -eq 'Everyone except external users')
    Check 'G6 highest role: Ada Full Control on proj (direct), Edit on guestown; Cy Full Control on finance via the owners group; Limited Access rows are not principals' ($kd['proj|Ada Contoso'].HighestRole -eq 'Full Control' -and $kd['proj|Ada Contoso'].RoleRank -eq 6 -and $kd['guestown|Ada Contoso'].HighestRole -eq 'Edit' -and $kd['guestown|Ada Contoso'].CanEdit -eq 1 -and $kd['finance|Cy Contoso'].HighestRole -eq 'Full Control' -and $kd['finance|Cy Contoso'].ViaGroups -eq 'Finance Owners' -and -not $kd.ContainsKey('guestown|Everyone'))
    $eg = Q $ex 'SELECT * FROM Site_EveryoneGrant'
    Check 'G7 everyone grants: 5 rows on 4 sites (finance EEEU Edit, orphan Everyone Read, everyone twice, proj EEEU Read), with how it is granted' ($eg.Count -eq 5 -and (Names ($eg | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } } | Sort-Object n -Unique) 'n') -eq 'everyone,finance,orphan,proj' -and @($eg | Where-Object { (SN $_.SiteUrl) -eq 'proj' })[0].HowGranted -eq 'Via site group' -and @($eg | Where-Object { (SN $_.SiteUrl) -eq 'orphan' })[0].HowGranted -eq 'Direct' -and @($eg | Where-Object ExpectedByDesign -eq 1).Count -eq 0 -and @($eg | Where-Object { (SN $_.SiteUrl) -eq 'finance' })[0].GroupStatus -eq 'Private' -and @($eg | Where-Object { (SN $_.SiteUrl) -eq 'finance' })[0].PrivateGroupMismatch -eq 1 -and @($eg | Where-Object { (SN $_.SiteUrl) -eq 'orphan' })[0].GroupStatus -eq 'No group')
    $se2 = Q $ex 'SELECT * FROM Site_SearchExposure'
    $sx2 = @{}; foreach ($x in $se2) { $sx2[(SN $x.SiteUrl)] = $x }
    Check 'G8 search exposure: 13 rows (personal sites left out); EveryoneGrant None/Everyone/EEEU/Both, NULL where the access feed has not read the site (fresh, vanished)' ($se2.Count -eq 13 -and $sx2['hr'].EveryoneGrant -eq 'None' -and $sx2['orphan'].EveryoneGrant -eq 'Everyone' -and $sx2['finance'].EveryoneGrant -eq 'Everyone except external users' -and $sx2['everyone'].EveryoneGrant -eq 'Both' -and $null -eq $sx2['fresh'].EveryoneGrant -and $null -eq $sx2['vanished'].EveryoneGrant -and $sx2['fresh'].AccessStatus -eq 'Not read yet')
    Check 'G8 everyone and not restricted from search (the worst combination): finance, orphan, everyone; proj has an everyone grant but is restricted; unknown sites are never counted' ((Names ($se2 | Where-Object { $_.EveryoneOpenSearch -eq 1 } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n') -eq 'everyone,finance,orphan' -and $sx2['proj'].HasEveryoneGrant -eq 1 -and $sx2['proj'].EveryoneOpenSearch -eq 0 -and $sx2['guestown'].EveryoneOpenSearch -eq 0)
    Check 'G8 signals are data only: hr Label and ExternalSharing, deadown ExternalSharing and OwnersGone, nogroup ExternalSharing and GroupGone; open and sensitive = not restricted with a signal: comms, deadown, everyone, finance, orphan' ($sx2['hr'].SignalList -eq 'Label ExternalSharing' -and $sx2['deadown'].SignalList -eq 'ExternalSharing OwnersGone' -and $sx2['nogroup'].SignalList -eq 'ExternalSharing GroupGone' -and $sx2['comms'].SignalList -eq 'Label' -and (Names ($se2 | Where-Object { $_.OpenAndSensitive -eq 1 } | ForEach-Object { [pscustomobject]@{ n = (SN $_.SiteUrl) } }) 'n') -eq 'comms,deadown,everyone,finance,orphan')
    $ac3 = Q $ex 'SELECT * FROM Site_Action'
    $fx = @($ac3 | Where-Object { $_.Rule -in 'EVERYONE', 'EVERYONEPRIVATEGROUP', 'EVERYONEOPENSEARCH', 'SEARCHOPEN' })
    Check 'G9 rules: EVERYONE on 3 sites (everyone priority 1 because the role allows editing, orphan and proj priority 2); finance (a private group) is EVERYONEPRIVATEGROUP priority 1 instead; EVERYONEOPENSEARCH on 3 (finance, orphan, everyone) priority 1; SEARCHOPEN is off by default' (@($fx | Where-Object Rule -eq 'EVERYONE').Count -eq 3 -and (Names (@($fx | Where-Object { $_.Rule -eq 'EVERYONEPRIVATEGROUP' -and $_.Priority -eq 1 }) | ForEach-Object { [pscustomobject]@{ n = (SN $_.ObjectKey) } }) 'n') -eq 'finance' -and @($fx | Where-Object Rule -eq 'EVERYONEPRIVATEGROUP').Count -eq 1 -and (Names (@($fx | Where-Object { $_.Rule -eq 'EVERYONE' -and $_.Priority -eq 1 }) | ForEach-Object { [pscustomobject]@{ n = (SN $_.ObjectKey) } }) 'n') -eq 'everyone' -and (Names (@($fx | Where-Object { $_.Rule -eq 'EVERYONE' -and $_.Priority -eq 2 }) | ForEach-Object { [pscustomobject]@{ n = (SN $_.ObjectKey) } }) 'n') -eq 'orphan,proj' -and @($fx | Where-Object { $_.Rule -eq 'EVERYONEOPENSEARCH' -and $_.Priority -eq 1 }).Count -eq 3 -and @($fx | Where-Object Rule -eq 'SEARCHOPEN').Count -eq 0 -and $ac3.Count -eq 24)
    Check 'G9 the findings read as sentences, with a plain thing to do' (@($fx | Where-Object { -not $_.Detail -or $_.Detail -notmatch '\.$' -or -not $_.WhatToDo -or $_.WhatToDo -notmatch '\.$' -or $_.Detail -match 'Both holds' }).Count -eq 0 -and (@($fx | Where-Object { $_.ObjectKey -eq (Short 'everyone') -and $_.Rule -eq 'EVERYONE' })[0].Detail -match '^Everyone and Everyone except external users have the role Contribute'))
    $kx = (Q $ex 'SELECT * FROM Site_Counter')[0]
    Check 'G10 counters: search restricted 3, not restricted 5, unknown 5 (not read 4), everyone 4, everyone and open 3, guests 2; the action counts equal the rows of Site_Action by priority' ($kx.SearchRestricted -eq 3 -and $kx.SearchNotRestricted -eq 5 -and $kx.SearchUnknown -eq 5 -and $kx.SearchNotRead -eq 4 -and $kx.EveryoneSites -eq 4 -and $kx.EveryoneOpenSearchSites -eq 3 -and $kx.GuestSites -eq 2 -and $kx.ActionHigh -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1') -and $kx.ActionMedium -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 2') -and $kx.ActionLow -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3')) ($kx | ConvertTo-Json -Compress)
    $sh2 = Q $ex 'SELECT * FROM Site_ExposureScanHealth ORDER BY Sort'
    Check 'G11 exposure scan health: two rows; admin 13 in scope, 12 visited, 1 waiting (fresh); access the same' ($sh2.Count -eq 2 -and $sh2[0].Feed -eq 'spo-site-admin' -and $sh2[0].SitesInScope -eq 13 -and $sh2[0].Visited -eq 12 -and $sh2[0].NotYetVisited -eq 1 -and $sh2[1].Feed -eq 'spo-site-access' -and $sh2[1].Visited -eq 12)
    Check 'G12 person to group bridge: 6 memberships (hr 4, finance 2), the claim login is built from the group id' ((N $ex 'SELECT COUNT(*) AS N FROM Site_PersonGroup') -eq 6 -and (N $ex "SELECT COUNT(*) AS N FROM Site_PersonGroup WHERE ClaimLogin LIKE 'c:0o.c|federateddirectoryclaimprovider|b0%'") -eq 6)
    Check 'G12 a Microsoft 365 group claim on a site is found from a member of the group: cy (member of the HR group) reaches hr through its claim' ((N $ex "SELECT COUNT(*) AS N FROM Site_AccessBase b WHERE b.LoginName COLLATE NOCASE IN (SELECT ClaimLogin FROM Site_PersonGroup WHERE Upn = 'cy@contoso.com') AND b.SiteUrl LIKE '%/hr'") -eq 1)
    # the three kept views are tables with an index on the site key
    Check 'G13 kept: the exposure views are tables with an index on SiteKey' ((N $ex "SELECT COUNT(*) AS N FROM sqlite_master WHERE type = 'table' AND name IN ('Site_AdminSetting', 'Site_AccessSummary', 'Site_EveryoneGrant', 'Site_SearchExposure')") -eq 4 -and (N $ex "SELECT COUNT(*) AS N FROM sqlite_master WHERE type = 'index' AND tbl_name = 'Site_SearchExposure'") -ge 2)
    # setup: SEARCHOPEN on, with expect-restricted rows by label and by property value
    Csv $ex 'SitePropertyMap' "PropertyKey,Label`ncontoso_classification,Classification`n"
    Csv $ex 'SiteExpectRestricted' "Kind,Name,Value`nSensitivityLabel,,LABEL-CONFIDENTIAL`nProperty,Classification,internal`n"
    Check 'G14 without the rule switched on, the expect-restricted rows change no finding (SEARCHOPEN stays off) but the view knows: comms (label) and hr, finance (property) are expected' ((N $ex "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule = 'SEARCHOPEN'") -eq 0 -and (Names (Q $ex 'SELECT SiteKey FROM Site_ExpectRestricted') 'SiteKey') -eq ((@((Short 'comms'), (Short 'finance'), (Short 'hr')) | Sort-Object) -join ',') -and (N $ex 'SELECT COUNT(*) AS N FROM Site_SearchExposure WHERE ExpectRestricted = 1') -eq 3)
    Csv $ex 'SiteRule' "Rule,Enabled,Priority`nSEARCHOPEN,1,`nEVERYONE,1,3`nEVERYONEOPENSEARCH,0,`n"
    $a4 = Q $ex 'SELECT * FROM Site_Action'
    Check 'G15 SEARCHOPEN switched on by the setup table: comms (expected by label, matched without regard to case) and finance (expected by property value Internal, not restricted) are findings, priority 2; hr is expected but restricted: no finding' ((Names (@($a4 | Where-Object Rule -eq 'SEARCHOPEN') | ForEach-Object { [pscustomobject]@{ n = (SN $_.ObjectKey) } }) 'n') -eq 'comms,finance' -and @($a4 | Where-Object { $_.Rule -eq 'SEARCHOPEN' -and $_.Priority -eq 2 }).Count -eq 2 -and @($a4 | Where-Object Rule -eq 'SEARCHOPEN')[0].Detail -match 'expected to be restricted' )
    Check 'G15 SiteRule gives EVERYONE priority 3 (it overrides the edit rule) and switches EVERYONEOPENSEARCH off; EVERYONEPRIVATEGROUP keeps priority 1; the counters follow the list' (@($a4 | Where-Object { $_.Rule -eq 'EVERYONE' -and $_.Priority -eq 3 }).Count -eq 3 -and @($a4 | Where-Object { $_.Rule -eq 'EVERYONEPRIVATEGROUP' -and $_.Priority -eq 1 }).Count -eq 1 -and @($a4 | Where-Object Rule -eq 'EVERYONEOPENSEARCH').Count -eq 0 -and ((Q $ex 'SELECT * FROM Site_Counter')[0].ActionLow -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 3')) -and ((Q $ex 'SELECT * FROM Site_Counter')[0].ActionMedium -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 2')) -and ((Q $ex 'SELECT * FROM Site_Counter')[0].ActionHigh -eq (N $ex 'SELECT COUNT(*) AS N FROM Site_Action WHERE Priority = 1')))
    # without the exposure feeds nothing is claimed: the default two-load store has the views but every site is Unknown, no everyone grant, no exposure finding
    $kd0 = (Q $two 'SELECT * FROM Site_Counter')[0]
    Check 'G16 without the exposure feeds: 13 sites are Unknown (not read), none Not restricted, no everyone grant, no exposure rule in Site_Action' ($kd0.SearchUnknown -eq 13 -and $null -eq $kd0.SearchNotRestricted -and $kd0.SearchNotRead -eq 13 -and $null -eq $kd0.EveryoneSites -and (N $two "SELECT COUNT(*) AS N FROM Site_Action WHERE Rule IN ('SEARCHOPEN', 'EVERYONE', 'EVERYONEPRIVATEGROUP', 'EVERYONEOPENSEARCH')") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Site_SearchExposure WHERE EveryoneGrant IS NOT NULL") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Site_SearchExposure WHERE AccessStatus = 'Not read yet'") -eq 13)
    Check 'G16 the minimal store (site list only): the exposure views read, 13 sites Unknown' ((N $min 'SELECT COUNT(*) AS N FROM Site_SearchExposure') -eq 13 -and (N $min "SELECT COUNT(*) AS N FROM Site_SearchExposure WHERE SearchRestriction = 'Unknown'") -eq 13)

    # ================================================================ E  performance shape
    $badJoin = @([regex]::Matches($sqlText, '(?i)\bON\s+[^\n;]*lower\([^)]*\)\s*=\s*lower\(') | ForEach-Object { $_.Value })
    Check 'E1 no join compares two lower() expressions' ($badJoin.Count -eq 0) ($badJoin -join ' | ')
    $noComments = ($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n"
    Check 'E2 no NOT EXISTS anti-join: anti-joins are NOT IN (SELECT ...)' ($noComments -notmatch '(?i)NOT\s+EXISTS')
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-SiteReport: $script:pass passed, $script:fail failed"
exit $script:fail
