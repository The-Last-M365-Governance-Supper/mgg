<#
.SYNOPSIS  Tests of the identity report (reports\identity\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, setup data, the minimal store (only graph-users), the empty store, and the privacy rule (no phone number, address, device name or method object in any view).
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\IdentityFixture.ps1, reports\identity\*, the SQLite driver in lib\sqlite.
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
foreach ($m in 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Basis') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'IdentityFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-id-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\identity\views.sql'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report identity 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }      # the runner refreshes the stale kept tables after the import, so does the test
}
function Upn($rows) { Names $rows 'UserPrincipalName' }

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has 33 views, all named Identity_*' ($created.Count -eq 33 -and @($created | Where-Object { $_ -notlike 'Identity_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $nuFeeds = @(foreach ($grp in @(Read-MggRuleFeedFile -Path (Join-Path $root 'reports\identity\rule-feeds.txt'))) { foreach ($x in @($grp)) { if ($x.Rule -eq 'NOUSE-LICENSED') { [string]$x.Feed } } })
    $nuFeeds = (@($nuFeeds | Sort-Object -Unique)) -join ','
    Check 'A2b NOUSE-LICENSED (paid licence, no recent use) declares every feed its figure rests on: graph-licenses (which licences are free, so which count as paid) beside graph-user-licenses, graph-users and the three usage reports' ($nuFeeds -eq 'exo-mailboxes,graph-licenses,graph-report-active-users,graph-report-mailbox-usage,graph-report-teams-user-activity,graph-user-licenses,graph-users') $nuFeeds
    foreach ($gr in 'GUEST-NO-RECENT-USE', 'GUEST-NO-USE-RECORDED') {
        $gf = @(foreach ($grp in @(Read-MggRuleFeedFile -Path (Join-Path $root 'reports\identity\rule-feeds.txt'))) { foreach ($x in @($grp)) { if ($x.Rule -eq $gr) { [string]$x.Feed } } }) | Sort-Object -Unique
        $gf = $gf -join ','
        Check "A2c $gr declares the three usage reports its use state reads (Identity_Activity takes the newest use of all three) and the users list" ($gf -eq 'exo-mailboxes,graph-report-active-users,graph-report-mailbox-usage,graph-report-teams-user-activity,graph-users') $gf
    }
    $softRules = @(foreach ($grp in @(Read-MggRuleFeedFile -Path (Join-Path $root 'reports\identity\rule-feeds.txt'))) { foreach ($x in @($grp)) { if ([int]$x.Soft -eq 1) { "$($x.Rule):$($x.Feed)" } } }) | Sort-Object -Unique
    Check 'A2d the five rules that read the mailbox list only to leave shared, room and equipment mailboxes out declare exo-mailboxes as a soft feed (~exo-mailboxes): Partial without it, never Not collected; no other soft feed in the pack' ((($softRules) -join ',') -eq (('GUEST-NO-RECENT-USE', 'GUEST-NO-USE-RECORDED', 'NOPROT', 'NOPROT-EXPIRED', 'NOUSE-LICENSED' | ForEach-Object { "${_}:exo-mailboxes" } | Sort-Object -Unique) -join ',')) (($softRules) -join ',')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\identity\setup-tables.txt'))
    $setups = 'IdentitySetting', 'IdentityRule', 'IdentityMethodTier', 'IdentityExemption', 'IdentityApprovedDomain', 'ActivitySetting', 'ActivityExempt'
    Check 'A3 setup-tables.txt declares the seven setup tables' (@($setups | Where-Object { $decl -notmatch "(?m)^$($_):" }).Count -eq 0)
    foreach ($n in $setups) {
        $ex = Join-Path $root "reports\identity\setup-tables\$n.example.csv"
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    $repoFiles = @(Get-ChildItem (Join-Path $root 'reports\identity') -Recurse -File)
    Check 'A5 the examples and views use contoso, fabrikam, litware or northwind only' (((Get-Content (Join-Path $root 'reports\identity\setup-tables\IdentityExemption.example.csv')) -join "`n") -match 'contoso' -and (($repoFiles | ForEach-Object { Get-Content $_.FullName -Raw }) -join "`n") -notmatch '@(?!contoso|fabrikam|litware|northwind)[a-z0-9-]+\.(com|net|org|de)\b')
    Check 'A6 no GUID in the report files' (@($repoFiles | Where-Object { (Get-Content $_.FullName -Raw) -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' }).Count -eq 0)

    # ================================================================ B  install on the two-load fixture (every setup table empty)
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $min = Join-Path $tmp 'min\mgg.db'
    foreach ($p in $two, $one, $min) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-IdentityFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-IdentityFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-IdentityFixture -Path $min -Loads 2 -DriverPath $DriverPath -Minimal
    $r = Install $two
    Check 'B1 installs on two loads: 33 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=33 notReadable=0') $r.Output
    Check 'B1 the seven setup tables were created empty' (@($setups | Where-Object { (N $two "SELECT COUNT(*) AS N FROM Setup_$_") -ne 0 }).Count -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match 'views=33 notReadable=0' -and $r.Output -notmatch 'created empty') $r.Output
    $r = Install $one
    Check 'B1 installs on one load, every view readable' ($r.Code -eq 0 -and $r.Output -match 'views=33 notReadable=0') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $two "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'B1 every view answers SELECT * on the two-load store' ($bad.Count -eq 0) ($bad -join '; ')

    # ---------------------------------------------------------------- Identity_Setting, Identity_Rule, Identity_MethodTier
    $st = (Q $two 'SELECT * FROM Identity_Setting')[0]
    Check 'B2 settings default with an empty setup table: 90, 30, 30' ([int]$st.InactiveDays -eq 90 -and [int]$st.RecentActivityDays -eq 30 -and [int]$st.PendingInviteDays -eq 30) ($st | ConvertTo-Json -Compress)
    $rules = Q $two 'SELECT * FROM Identity_Rule ORDER BY Rule'
    Check 'B2 eleven rules; defaults: PRIV-WEAK priority 1, WEAK-PHONE and PHONE-BESIDE-STRONG off, the others on' ($rules.Count -eq 11 -and (@($rules | Where-Object Enabled -eq 0 | ForEach-Object Rule | Sort-Object) -join ',') -eq 'PHONE-BESIDE-STRONG,WEAK-PHONE' -and (@($rules | Where-Object Rule -eq 'PRIV-WEAK')[0].Priority) -eq 1)
    $mt = Q $two 'SELECT * FROM Identity_MethodTier'
    $tierOf = @{}; foreach ($x in $mt) { $tierOf[$x.MethodKey] = $x.Tier }
    Check 'B2 default tiers: fido2, windowsHelloForBusiness Phishing-resistant; microsoftAuthenticator, hardwareOath Strong app; phone Phone; password, email, temporaryAccessPass None' ($mt.Count -eq 11 -and $tierOf['fido2'] -eq 'Phishing-resistant' -and $tierOf['windowshelloforbusiness'] -eq 'Phishing-resistant' -and $tierOf['microsoftauthenticator'] -eq 'Strong app' -and $tierOf['hardwareoath'] -eq 'Strong app' -and $tierOf['phone'] -eq 'Phone' -and $tierOf['password'] -eq 'None' -and $tierOf['email'] -eq 'None' -and $tierOf['temporaryaccesspass'] -eq 'None') (($mt | ForEach-Object { "$($_.MethodKey)=$($_.Tier)" }) -join ',')

    # ---------------------------------------------------------------- Identity_Method, Identity_Tier (privacy shape)
    $mcols = @((Q $two 'SELECT * FROM Identity_Method LIMIT 1')[0].PSObject.Properties.Name) -join ','
    Check 'B3 Identity_Method has UserId, MethodKey, MethodType, Tier, TierRank, CountsAsMethod, RegisteredDate, then MethodName and CountsAsMethodLabel' ($mcols -eq 'UserId,MethodKey,MethodType,Tier,TierRank,CountsAsMethod,RegisteredDate,MethodName,CountsAsMethodLabel') $mcols
    Check 'B3 a method of a type the tier table does not know counts as None, not as an error (a made-up type in a copy)' $(
        $copy = Join-Path $tmp 'copy\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $copy); Copy-Item $two $copy
        $sx = Open-MggStore -Path $copy -DriverPath $DriverPath; try { $null = Invoke-MggQuery -Store $sx -Sql "UPDATE Entra_UserAuthMethod SET MethodType = 'madeUpAuthenticationMethod' WHERE MethodType = 'emailAuthenticationMethod'" } finally { Close-MggStore -Store $sx }
        $null = Install $copy; (Q $copy "SELECT Tier FROM Identity_Method WHERE MethodKey = 'madeup'")[0].Tier -eq 'None')
    $tr = @{}; foreach ($x in (Q $two 'SELECT u.UserPrincipalName AS U, t.TierRank AS R, t.Methods AS M, t.HasPhone AS P FROM Identity_Tier t JOIN Entra_User_Current u ON u.Id = t.UserId')) { $tr[$x.U] = $x }
    Check 'B3 tiers: ada 1, jon 1, bob 2, mia 2, new1 2, cy 3, dan 4, eve 4, kiosk-1 4, gus 4, ivy 4, lee 4' ($tr['ada@contoso.com'].R -eq 1 -and $tr['jon@contoso.com'].R -eq 1 -and $tr['bob@contoso.com'].R -eq 2 -and $tr['mia@contoso.com'].R -eq 2 -and $tr['new1@contoso.com'].R -eq 2 -and $tr['cy@contoso.com'].R -eq 3 -and @('dan', 'eve', 'kiosk-1', 'gus', 'ivy', 'lee' | Where-Object { $tr["$_@contoso.com"].R -ne 4 }).Count -eq 0)
    Check 'B3 hal (visit answered NotFound) has no tier row: not read' ($null -eq $tr['hal@contoso.com'] -and $null -eq $tr['kim@contoso.com'])
    Check 'B3 a password, an e-mail address and a temporary access pass are not methods that count (dan 0, kiosk-1 0, lee 0; ada 2, bob 2)' ($tr['dan@contoso.com'].M -eq 0 -and $tr['kiosk-1@contoso.com'].M -eq 0 -and $tr['lee@contoso.com'].M -eq 0 -and $tr['ada@contoso.com'].M -eq 2 -and $tr['bob@contoso.com'].M -eq 2)
    Check 'B3 bob has a phone beside a strong method; ada does not' ($tr['bob@contoso.com'].P -eq 1 -and $tr['ada@contoso.com'].P -eq 0)

    # ---------------------------------------------------------------- Identity_User
    $users = Q $two 'SELECT * FROM Identity_User'
    $uv = @{}; foreach ($x in $users) { $uv[$x.UserPrincipalName] = $x }
    Check 'B4 one row per directory user: 20 (14 members, 6 guests)' ($users.Count -eq 20 -and @($users | Where-Object UserType -eq 'Guest').Count -eq 6 -and (@($users | Select-Object -ExpandProperty UserId -Unique).Count -eq 20))
    Check 'B4 tier and rank: ada Phishing-resistant 1, bob Strong app 2, cy Phone 3, dan None 4, hal Not read 5, kim Not read 5, a guest Not read 5' ($uv['ada@contoso.com'].Tier -eq 'Phishing-resistant' -and $uv['bob@contoso.com'].TierRank -eq 2 -and $uv['cy@contoso.com'].Tier -eq 'Phone' -and $uv['dan@contoso.com'].TierRank -eq 4 -and $uv['hal@contoso.com'].Tier -eq 'Not read' -and $uv['kim@contoso.com'].TierRank -eq 5 -and $uv['jo_fabrikam.com#EXT#@contoso.onmicrosoft.com'].TierRank -eq 5)
    $pv = @{}; foreach ($x in (Q $two 'SELECT * FROM Identity_Person')) { $pv[$x.UserPrincipalName] = $x }
    Check 'B4 the sign-in times are facts in Identity_Person only, as landed and NOT combined (bob: interactive 9 days ago, non-interactive 5; eve 400 and 1); no other Identity view has a column about sign-in' ($pv.Count -eq 20 -and $pv['bob@contoso.com'].LastSignInInteractive -lt $pv['bob@contoso.com'].LastSignInNonInteractive -and $pv['bob@contoso.com'].LastSignInNonInteractive -eq $pv['bob@contoso.com'].LastSignInSuccessful -and $pv['eve@contoso.com'].LastSignInInteractive -lt $pv['eve@contoso.com'].LastSignInNonInteractive -and $pv['ivy@contoso.com'].SignInDataCollected -eq 1 -and $null -eq $pv['ivy@contoso.com'].LastSignInInteractive -and $pv['bob@contoso.com'].ActivityState -eq $uv['bob@contoso.com'].ActivityState -and @($users[0].PSObject.Properties.Name | Where-Object { $_ -match 'SignIn' }).Count -eq 0)
    Check 'B4 activity (service activity, not sign-ins): ada Used, gus No recent use, ivy No use recorded (listed, no date), pat Not known (not listed)' ($uv['ada@contoso.com'].ActivityState -eq 'Used' -and $uv['gus@contoso.com'].ActivityState -eq 'No recent use' -and $uv['ivy@contoso.com'].ActivityState -eq 'No use recorded' -and $uv['ivy@contoso.com'].ListedInReports -eq 1 -and $uv['pat_litware.com#EXT#@contoso.onmicrosoft.com'].ActivityState -eq 'Not known' -and $uv['pat_litware.com#EXT#@contoso.onmicrosoft.com'].ListedInReports -eq 0)
    Check 'B4 the sign-in and the use of the services are different facts: bob signed in 5 days ago but used Teams 20 days ago (18 days before the refresh date of the report, which is 2 days old: ages are counted to ActivityAsOfUtc, never to today) (LastActivityService Teams); eve signed in yesterday, her last service activity is Exchange 2 days ago' ($uv['bob@contoso.com'].LastActivityService -eq 'Teams' -and [int]$uv['bob@contoso.com'].DaysSinceActivity -in 17, 18, 19 -and $uv['bob@contoso.com'].ActivityAsOfUtc -eq (Get-Date).ToUniversalTime().AddDays(-2).ToString('yyyy-MM-dd') -and $uv['eve@contoso.com'].LastActivityService -eq 'Exchange')
    Check 'B4 licences: bob holds one licence although it came directly and from a group; ivy holds a free one (Licences 1, PaidLicences 0); gus none' ($uv['bob@contoso.com'].Licences -eq 1 -and $uv['bob@contoso.com'].PaidLicences -eq 1 -and $uv['ivy@contoso.com'].Licences -eq 1 -and $uv['ivy@contoso.com'].PaidLicences -eq 0 -and $uv['gus@contoso.com'].Licences -eq 0)
    Check 'B4 roles: ada Global Administrator, cy User Administrator, jon Security Administrator through the group, kim Global Reader (not privileged)' ($uv['ada@contoso.com'].RoleNames -eq 'Global Administrator' -and $uv['cy@contoso.com'].IsPrivileged -eq 1 -and $uv['jon@contoso.com'].RoleNames -eq 'Security Administrator' -and $uv['jon@contoso.com'].IsPrivileged -eq 1 -and $uv['kim@contoso.com'].RoleCount -eq 1 -and $uv['kim@contoso.com'].IsPrivileged -eq 0)
    Check 'B4 the service principal assignment gives no user a role' (@($users | Where-Object { $_.RoleCount -gt 0 }).Count -eq 4)
    Check 'B4 guest source domain: the address domain, else the user principal name (nia northwind.net)' ($uv['jo_fabrikam.com#EXT#@contoso.onmicrosoft.com'].SourceDomain -eq 'fabrikam.com' -and $uv['sam_gmail.com#EXT#@contoso.onmicrosoft.com'].SourceDomain -eq 'gmail.com' -and $uv['nia_northwind.net#EXT#@contoso.onmicrosoft.com'].SourceDomain -eq 'northwind.net' -and $null -eq $uv['ada@contoso.com'].SourceDomain)
    Check 'B4 flags: the worklist is dan, eve, gus, kiosk-1, ivy, lee: the methods feed alone decides (gus has no licence and no use and is on it; hal and kim were not read)' ((Names ($users | Where-Object FlagNoProtection -eq 1) 'UserPrincipalName') -eq 'dan@contoso.com,eve@contoso.com,gus@contoso.com,ivy@contoso.com,kiosk-1@contoso.com,lee@contoso.com')
    Check 'B4 flags: priority 1 is cy only (ada is at the top tier, kim is disabled); inactive licensed is hal only; phone beside strong is bob only' ((Names ($users | Where-Object FlagPrivWeak -eq 1) 'UserPrincipalName') -eq 'cy@contoso.com' -and (Names ($users | Where-Object FlagNoUseLicensed -eq 1) 'UserPrincipalName') -eq 'hal@contoso.com' -and (Names ($users | Where-Object FlagPhoneBesideStrong -eq 1) 'UserPrincipalName') -eq 'bob@contoso.com')
    Check 'B4 guest flags: pat pending, sam never, ola and nia inactive, nia disabled, nobody unapproved (no approved list)' ((Names ($users | Where-Object FlagGuestPending -eq 1) 'UserPrincipalName') -like 'pat_*' -and (Names ($users | Where-Object FlagGuestNoUseRecorded -eq 1) 'UserPrincipalName') -like 'sam_*' -and @($users | Where-Object FlagGuestNoRecentUse -eq 1).Count -eq 2 -and @($users | Where-Object FlagGuestDisabled -eq 1).Count -eq 1 -and @($users | Where-Object FlagGuestUnapproved -eq 1).Count -eq 0 -and $null -eq $uv['jo_fabrikam.com#EXT#@contoso.onmicrosoft.com'].DomainApproved)
    Check 'B4 FlagCount: nia 2 (inactive, disabled), cy 1, ada 0; WEAK-PHONE is off so cy counts priority only' ($uv['nia_northwind.net#EXT#@contoso.onmicrosoft.com'].FlagCount -eq 2 -and $uv['cy@contoso.com'].FlagCount -eq 1 -and $uv['ada@contoso.com'].FlagCount -eq 0)

    # ---------------------------------------------------------------- views over Identity_User
    $np = Q $two 'SELECT * FROM Identity_NoProtection'
    Check 'B5 Identity_NoProtection: the six worklist accounts, all Unexplained with empty exemption setup' ($np.Count -eq 6 -and @($np | Where-Object Status -ne 'Unexplained').Count -eq 0)
    $tc = Q $two 'SELECT * FROM Identity_TierCount'
    $sumTier = @{}; foreach ($x in $tc) { $sumTier[$x.Tier] += [int]$x.Users }
    Check 'B5 Identity_TierCount: 2 / 3 / 1 / 6 users per tier (enabled, read); the departments are the directory attribute as it is' ($sumTier['Phishing-resistant'] -eq 2 -and $sumTier['Strong app'] -eq 3 -and $sumTier['Phone'] -eq 1 -and $sumTier['None'] -eq 6 -and (Names $tc 'Department' | Out-String) -match 'Finance')
    $pr = Q $two 'SELECT * FROM Identity_Privileged'
    Check 'B5 Identity_Privileged: ada, cy, jon, kim (4 role holders); Priority1 only cy; kim is disabled and not privileged' ((Upn $pr) -eq 'ada@contoso.com,cy@contoso.com,jon@contoso.com,kim@contoso.com' -and (Names ($pr | Where-Object Priority1 -eq 1) 'UserPrincipalName') -eq 'cy@contoso.com' -and (@($pr | Where-Object UserPrincipalName -eq 'kim@contoso.com')[0].Enabled) -eq 0)
    $pb = Q $two 'SELECT * FROM Identity_PhoneBesideStrong'
    Check 'B5 Identity_PhoneBesideStrong: bob' ((Upn $pb) -eq 'bob@contoso.com')
    $gd = Q $two 'SELECT * FROM Identity_GuestDomain'
    $gv = @{}; foreach ($x in $gd) { $gv[$x.SourceDomain] = $x }
    Check 'B5 Identity_GuestDomain: fabrikam.com 3 (jo, ola, newg), litware.com 1 pending, gmail.com 1, northwind.net 1 disabled' ($gd.Count -eq 4 -and $gv['fabrikam.com'].Guests -eq 3 -and $gv['litware.com'].Pending -eq 1 -and $gv['gmail.com'].NoUseRecorded -eq 1 -and $gv['northwind.net'].Disabled -eq 1)
    $gu = Q $two 'SELECT * FROM Identity_Guest'
    Check 'B5 Identity_Guest: 6 guests (jo, pat, sam, ola, nia, newg)' ($gu.Count -eq 6)
    $ia = Q $two 'SELECT * FROM Identity_NoUse'
    Check 'B5 Identity_NoUse: gus, hal (enabled members whose state is No recent use, 90 days); ivy (listed, no use recorded) is not in it; HoldsPaid only hal' ((Upn $ia) -eq 'gus@contoso.com,hal@contoso.com' -and (Names ($ia | Where-Object HoldsPaid -eq 1) 'UserPrincipalName') -eq 'hal@contoso.com')

    # ---------------------------------------------------------------- Identity_Action
    $ac = Q $two 'SELECT * FROM Identity_Action'
    $acCols = @($ac[0].PSObject.Properties.Name) -join ','
    Check 'B6 Identity_Action columns are the eight contract columns, then the word columns (RuleTitle ...)' ($acCols -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle,ObjectTypeName') $acCols
    $byRule = @{}; foreach ($x in $ac) { $byRule[$x.Rule] += 1 }
    Check 'B6 findings per rule: PRIV-WEAK 1, NOPROT 6, NOUSE-LICENSED 1, GUEST-PENDING 1, GUEST-NO-USE-RECORDED 1, GUEST-NO-RECENT-USE 2, GUEST-DISABLED 1; the two default-off rules give none' ($byRule['PRIV-WEAK'] -eq 1 -and $byRule['NOPROT'] -eq 6 -and $byRule['NOUSE-LICENSED'] -eq 1 -and $byRule['GUEST-PENDING'] -eq 1 -and $byRule['GUEST-NO-USE-RECORDED'] -eq 1 -and $byRule['GUEST-NO-RECENT-USE'] -eq 2 -and $byRule['GUEST-DISABLED'] -eq 1 -and -not $byRule['WEAK-PHONE'] -and -not $byRule['PHONE-BESIDE-STRONG'] -and $ac.Count -eq 13) ($byRule.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ','
    Check 'B6 every row: Pack identity, Priority 1 to 3, a plain sentence to do (ends with a full stop), a detail' (@($ac | Where-Object { $_.Pack -ne 'identity' -or $_.Priority -notin 1, 2, 3 -or [string]$_.WhatToDo -notmatch '\.$' -or -not $_.Detail -or -not $_.ObjectKey }).Count -eq 0)
    Check 'B6 priority 1 is the privileged account below the top tier (cy)' ((Names ($ac | Where-Object Priority -eq 1) 'ObjectKey') -eq ([string]$uv['cy@contoso.com'].UserId).ToLowerInvariant() -and @($ac | Where-Object { $_.ObjectKey -like '*@*' }).Count -eq 0)
    $np2 = @($ac | Where-Object Rule -eq 'NOPROT')
    Check 'B6 NOPROT is decided by the methods feed alone: gus (no licence, no use) is a finding, ada (a strong method) is not; no detail names a sign-in or a date of use' ($np2.Count -eq 6 -and @($np2 | Where-Object ObjectKey -eq ([string]$uv['gus@contoso.com'].UserId).ToLowerInvariant()).Count -eq 1 -and @($np2 | Where-Object { $_.Detail -match '(?i)sign-in date|signed in|last (sign|recorded|use)|since \d{4}' }).Count -eq 0)
    $wantsCheck = { param($rows) @($rows | Where-Object { $_.WhatToDo -match '(?i)\b(delete|deleting|deletion|remove|removal)\b' -and $_.WhatToDo -notmatch '^Check first' }) }
    Check 'B6 every finding whose text proposes a deletion or removal starts with Check first (GUEST-DISABLED, GUEST-PENDING, GUEST-UNAPPROVED, GUEST-NO-USE-RECORDED, GUEST-NO-RECENT-USE)' ((& $wantsCheck (Q $two 'SELECT Rule, WhatToDo FROM Identity_ActionAll')).Count -eq 0 -and (@(& $wantsCheck @([pscustomobject]@{ WhatToDo = 'Delete the disabled guest, or enable it if it was disabled by mistake.' })).Count -eq 1))

    # ---------------------------------------------------------------- change views (two loads)
    $tp = Q $two 'SELECT * FROM Identity_TierPair'
    Check 'B7 Identity_TierPair: the 11 users read in both loads (hal answered NotFound, new1 is new), with before and after' ($tp.Count -eq 11 -and @($tp | Where-Object { $_.LoadedUtc -and $_.PreviousLoadedUtc }).Count -eq 11)
    $tch = Q $two 'SELECT * FROM Identity_TierChange'
    $bobRow = @($tch | Where-Object UserPrincipalName -eq 'bob@contoso.com')[0]; $danRow = @($tch | Where-Object UserPrincipalName -eq 'dan@contoso.com')[0]
    Check 'B7 Identity_TierChange: bob Phone -> Strong app (Upgrade), dan Phone -> None (Downgrade), nobody else' ($tch.Count -eq 2 -and $bobRow.FromTier -eq 'Phone' -and $bobRow.ToTier -eq 'Strong app' -and $bobRow.Move -eq 'Upgrade' -and $danRow.FromTier -eq 'Phone' -and $danRow.ToTier -eq 'None' -and $danRow.Move -eq 'Downgrade')
    $mx = Q $two 'SELECT * FROM Identity_TierMatrix'
    Check 'B7 Identity_TierMatrix: sums to the 11 pairs; Phone -> Strong app 1, Phone -> None 1, None -> None 5 (eve, kiosk-1, gus, ivy, lee)' ((($mx | Measure-Object Users -Sum).Sum) -eq 11 -and (@($mx | Where-Object { $_.FromTier -eq 'Phone' -and $_.ToTier -eq 'Strong app' })[0].Users) -eq 1 -and (@($mx | Where-Object { $_.FromTier -eq 'None' -and $_.ToTier -eq 'None' })[0].Users) -eq 5)
    $uc = Q $two 'SELECT * FROM Identity_UserChange'
    Check 'B7 Identity_UserChange: added new1 and newg, removed gone1 and goneg (a guest each)' ((Names ($uc | Where-Object Change -eq 'Added') 'UserPrincipalName') -like 'new1@contoso.com,newg_*' -and (Names ($uc | Where-Object Change -eq 'Removed') 'UserPrincipalName') -like 'gone1@contoso.com,goneg_*' -and @($uc | Where-Object UserType -eq 'Guest').Count -eq 2)
    $ch = Q $two 'SELECT * FROM Identity_CounterHistory'
    Check 'B7 Identity_CounterHistory: two loads of users (19 and 20 rows of load) and two of strength' ((@($ch | Where-Object { $_.Subject -eq 'Users' -and $_.Metric -eq 'Count' }).Count -eq 2) -and (@($ch | Where-Object { $_.Subject -eq 'Strength' -and $_.Metric -eq 'Users read' }).Count -eq 2) -and ((@($ch | Where-Object { $_.Subject -eq 'Users' -and $_.Metric -eq 'Count' } | Sort-Object LoadId)[1].Value) -eq 20))

    # ---------------------------------------------------------------- counters equal list views
    $k = (Q $two 'SELECT * FROM Identity_Counter')[0]
    Check 'B8 Identity_Counter: users 20, members 14, guests 6, enabled members 13, read 12, not read 1' ([int]$k.Users -eq 20 -and [int]$k.Members -eq 14 -and [int]$k.Guests -eq 6 -and [int]$k.EnabledMembers -eq 13 -and [int]$k.MembersRead -eq 12 -and [int]$k.NotRead -eq 1) ($k | ConvertTo-Json -Compress)
    Check 'B8 counter tiers equal Identity_TierCount (2, 3, 1, 6)' ([int]$k.TierPhishingResistant -eq $sumTier['Phishing-resistant'] -and [int]$k.TierStrongApp -eq $sumTier['Strong app'] -and [int]$k.TierPhone -eq $sumTier['Phone'] -and [int]$k.TierNone -eq $sumTier['None'])
    Check 'B8 counter = list views: NoProtection, Unexplained, Explained, ExemptionEnded, Privileged, PrivilegedBelowTop, guest flags, Inactive, InactiveLicensed, PhoneBesideStrong, GuestDomains' ([int]$k.NoProtection -eq $np.Count -and [int]$k.Unexplained -eq @($np | Where-Object { $_.Status -ne 'Explained' }).Count -and [int]$k.Explained -eq @($np | Where-Object Status -eq 'Explained').Count -and [int]$k.ExemptionEnded -eq @($np | Where-Object Status -eq 'Exemption ended').Count -and
        [int]$k.Privileged -eq @($pr | Where-Object { $_.IsPrivileged -eq 1 -and $_.Enabled -eq 1 }).Count -and [int]$k.PrivilegedBelowTop -eq @($pr | Where-Object Priority1 -eq 1).Count -and [int]$k.PrivilegedDisabled -eq @($pr | Where-Object Enabled -eq 0).Count -and
        [int]$k.GuestPending -eq @($gu | Where-Object FlagGuestPending -eq 1).Count -and [int]$k.GuestNoUseRecorded -eq @($gu | Where-Object FlagGuestNoUseRecorded -eq 1).Count -and [int]$k.GuestNoRecentUse -eq @($gu | Where-Object FlagGuestNoRecentUse -eq 1).Count -and [int]$k.GuestDisabled -eq @($gu | Where-Object FlagGuestDisabled -eq 1).Count -and [int]$k.GuestUnapproved -eq @($gu | Where-Object FlagGuestUnapproved -eq 1).Count -and
        [int]$k.NoRecentUse -eq $ia.Count -and [int]$k.NoUseLicensed -eq @($ia | Where-Object HoldsPaid -eq 1).Count -and [int]$k.PhoneBesideStrong -eq $pb.Count -and [int]$k.GuestDomains -eq $gd.Count) ($k | ConvertTo-Json -Compress)
    Check 'B8 counter: Action rows per priority equal the findings (1: 1, 2: 7, 3: 5)' ((N $two 'SELECT COUNT(*) AS N FROM Identity_Action WHERE Priority = 1') -eq 1 -and (N $two 'SELECT COUNT(*) AS N FROM Identity_Action WHERE Priority = 2') -eq 7 -and (N $two 'SELECT COUNT(*) AS N FROM Identity_Action WHERE Priority = 3') -eq 5)

    # ================================================================ C  setup tables change the answers
    $c2 = Join-Path $tmp 'setup\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $c2); Copy-Item $two $c2
    $null = Install $c2
    $until = [datetime]::UtcNow.AddDays(60).ToString('yyyy-MM-dd'); $past = [datetime]::UtcNow.AddDays(-60).ToString('yyyy-MM-dd')
    Csv $c2 'IdentityExemption' "UserPrincipalName,Reason,ValidUntil`nEVE@contoso.com,Break-glass account,$until`nkiosk-*@contoso.com,Shared kiosk,$past`nnobody-*@contoso.com,Matches nobody,`nlee@contoso.com,Temporary,soon`n"
    $np2 = Q $c2 'SELECT * FROM Identity_NoProtection'; $sv = @{}; foreach ($x in $np2) { $sv[$x.UserPrincipalName] = $x }
    Check 'C1 exemptions: eve Explained (name matched without case, reason shown), kiosk-1 Exemption ended (a pattern, ended), lee Exemption ended (a date that is not a date shows again), dan and ivy Unexplained' ($sv['eve@contoso.com'].Status -eq 'Explained' -and $sv['eve@contoso.com'].ExemptReason -eq 'Break-glass account' -and $sv['kiosk-1@contoso.com'].Status -eq 'Exemption ended' -and $sv['lee@contoso.com'].Status -eq 'Exemption ended' -and $sv['dan@contoso.com'].Status -eq 'Unexplained' -and $sv['ivy@contoso.com'].Status -eq 'Unexplained') (($np2 | ForEach-Object { "$($_.UserPrincipalName)=$($_.Status)" }) -join ',')
    $kk = (Q $c2 'SELECT * FROM Identity_Counter')[0]
    Check 'C1 counter with exemptions: NoProtection 6, Explained 1, ExemptionEnded 2, Unexplained 5, Exemptions 4' ([int]$kk.NoProtection -eq 6 -and [int]$kk.Explained -eq 1 -and [int]$kk.ExemptionEnded -eq 2 -and [int]$kk.Unexplained -eq 5 -and [int]$kk.Exemptions -eq 4) ($kk | ConvertTo-Json -Compress)
    $ex2 = Q $c2 'SELECT * FROM Identity_Exemption'; $ev = @{}; foreach ($x in $ex2) { $ev[$x.Pattern] = $x }
    Check 'C1 Identity_Exemption: eve Active 1 match, kiosk-* Expired 1 match, nobody-* Active 0 matches (it shows), "soon" Date not understood' ($ex2.Count -eq 4 -and $ev['eve@contoso.com'].Status -eq 'Active' -and $ev['eve@contoso.com'].Matches -eq 1 -and $ev['kiosk-*@contoso.com'].Status -eq 'Expired' -and $ev['kiosk-*@contoso.com'].Matches -eq 1 -and $ev['nobody-*@contoso.com'].Matches -eq 0 -and $ev['lee@contoso.com'].Status -eq 'Date not understood')
    $ac2 = Q $c2 'SELECT * FROM Identity_Action'; $r2 = @{}; foreach ($x in $ac2) { $r2[$x.Rule] += 1 }
    Check 'C1 actions with exemptions: NOPROT 3 (dan, ivy, gus), NOPROT-EXPIRED 2 (kiosk-1, lee), eve gone' ($r2['NOPROT'] -eq 3 -and $r2['NOPROT-EXPIRED'] -eq 2 -and -not (@($ac2 | Where-Object ObjectKey -eq ([string]$uv['eve@contoso.com'].UserId).ToLowerInvariant())).Count)

    Csv $c2 'IdentitySetting' "Setting,Value`nInactiveDays,150`nPendingInviteDays,200`n"
    Check 'C2 settings: InactiveDays 150 leaves only gus (200 days), hal (120 days) drops out; PendingInviteDays 200 drops the pending guest (100 days) and the 300-day guest with no use recorded stays' ((N $c2 'SELECT COUNT(*) AS N FROM Identity_NoUse') -eq 1 -and (Names (Q $c2 'SELECT * FROM Identity_NoUse') 'UserPrincipalName') -eq 'gus@contoso.com' -and (N $c2 'SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule = ''GUEST-PENDING''') -eq 0 -and (N $c2 'SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule = ''GUEST-NO-USE-RECORDED''') -eq 1)
    Csv $c2 'IdentitySetting' "Setting,Value`n"
    Csv $c2 'IdentityRule' "Rule,Enabled,Priority`nweak-phone,yes,3`nGUEST-NO-USE-RECORDED,0,2`nPRIV-WEAK,1,7`nNOUSE-LICENSED,1,1`n"
    $r3 = @{}; foreach ($x in (Q $c2 'SELECT * FROM Identity_Action')) { $r3[$x.Rule] += 1 }
    Check 'C3 rules: WEAK-PHONE switched on (cy), GUEST-NO-USE-RECORDED off (no rows), a priority of 7 keeps the default 1, NOUSE-LICENSED priority 1' ($r3['WEAK-PHONE'] -eq 1 -and -not $r3['GUEST-NO-USE-RECORDED'] -and (N $c2 "SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule = 'PRIV-WEAK' AND Priority = 1") -eq 1 -and (N $c2 "SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule = 'NOUSE-LICENSED' AND Priority = 1") -eq 1)
    Check 'C3 a switched-off rule leaves FlagCount: sam has no flag left; cy counts PRIV-WEAK and WEAK-PHONE (2)' ((Q $c2 "SELECT FlagCount FROM Identity_User WHERE UserPrincipalName LIKE 'sam_%'")[0].FlagCount -eq 0 -and (Q $c2 "SELECT FlagCount FROM Identity_User WHERE UserPrincipalName = 'cy@contoso.com'")[0].FlagCount -eq 2)
    Csv $c2 'IdentityMethodTier' "MethodType,Tier`nhardwareOath,Phone`nemailAuthenticationMethod,Strong app`nphone,bogus`n"
    $tm = @{}; foreach ($x in (Q $c2 'SELECT * FROM Identity_MethodTier')) { $tm[$x.MethodKey] = $x }
    Check 'C4 method tiers: hardwareOath re-ranked to Phone (written without the ending), e-mail to Strong app, an invalid tier ignored (phone stays Phone), still 11 types, Source says Setup' ($tm['hardwareoath'].Tier -eq 'Phone' -and $tm['hardwareoath'].Source -eq 'Setup' -and $tm['email'].Tier -eq 'Strong app' -and $tm['phone'].Tier -eq 'Phone' -and $tm['phone'].Source -eq 'Default' -and $tm.Count -eq 11)
    $uv2 = @{}; foreach ($x in (Q $c2 'SELECT UserPrincipalName, Tier, MethodCount FROM Identity_User')) { $uv2[$x.UserPrincipalName] = $x }
    Check 'C4 the re-ranking reaches the users: mia is now Phone, kiosk-1 (a recovery address) is Strong app and has a method' ($uv2['mia@contoso.com'].Tier -eq 'Phone' -and $uv2['kiosk-1@contoso.com'].Tier -eq 'Strong app' -and $uv2['kiosk-1@contoso.com'].MethodCount -eq 1)
    Csv $c2 'IdentityApprovedDomain' "Domain,Note`nFabrikam.com,Main reseller`nlitware.com,`n"
    $gd2 = @{}; foreach ($x in (Q $c2 'SELECT * FROM Identity_GuestDomain')) { $gd2[$x.SourceDomain] = $x }
    Check 'C5 approved domains: fabrikam.com and litware.com approved (case ignored), gmail.com and northwind.net not' ($gd2['fabrikam.com'].Approved -eq 1 -and $gd2['litware.com'].Approved -eq 1 -and $gd2['gmail.com'].Approved -eq 0 -and $gd2['northwind.net'].Approved -eq 0)
    Check 'C5 unapproved guests are findings (sam, nia): rule GUEST-UNAPPROVED priority 2' ((N $c2 "SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule = 'GUEST-UNAPPROVED' AND Priority = 2") -eq 2 -and (Q $c2 'SELECT GuestUnapproved FROM Identity_Counter')[0].GuestUnapproved -eq 2)

    # ================================================================ D  one load: the views that need two are empty, the others work
    $o1 = (Q $one 'SELECT * FROM Identity_Counter')[0]
    Check 'D1 one load: tier changes, user changes and the matrix are empty, the history has one load' ((N $one 'SELECT COUNT(*) AS N FROM Identity_TierPair') -eq 0 -and (N $one 'SELECT COUNT(*) AS N FROM Identity_TierChange') -eq 0 -and (N $one 'SELECT COUNT(*) AS N FROM Identity_TierMatrix') -eq 0 -and (N $one 'SELECT COUNT(*) AS N FROM Identity_UserChange') -eq 0 -and (N $one "SELECT COUNT(*) AS N FROM Identity_CounterHistory WHERE Subject = 'Users' AND Metric = 'Count'") -eq 1)
    Check 'D1 one load: the headline numbers still work (a different tenant day: gone1 and goneg are in, new1 and newg are out)' ([int]$o1.Users -eq 20 -and [int]$o1.NoProtection -ge 4)

    # ================================================================ E  the minimal store: only graph-users has landed
    $r = Install $min
    Check 'E1 installs on a store with only graph-users: 33 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=33 notReadable=0') $r.Output
    Check 'E1 the other landing tables were made empty' ($r.Output -match 'landingTable=Entra_UserAuthMethod ' -and $r.Output -match 'landingTable=Entra_UserSignInActivity ' -and $r.Output -match 'landingTable=Entra_DirectoryRoleAssignment ' -and $r.Output -match 'landingTable=Entra_UserLicense ') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $min "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'E1 every view answers SELECT * on the minimal store' ($bad.Count -eq 0) ($bad -join '; ')
    $km = (Q $min 'SELECT * FROM Identity_Counter')[0]
    Check 'E2 minimal store: 20 users, nothing read (no tier is claimed: the counters that rest on the methods and the roles are NULL, never 0), no sign-in feed so nobody is inactive or never signed in, no finding is made up' ([int]$km.Users -eq 20 -and $null -eq $km.MembersRead -and [int]$km.NotRead -eq 13 -and $null -eq $km.NoProtection -and [int]$km.Inactive -eq 0 -and [int]$km.GuestNever -eq 0 -and $null -eq $km.Privileged -and $null -eq $km.TierNone)
    Check 'E2 minimal store: guests are still listed with their domain and invitation state; their use says Not known' ((N $min 'SELECT COUNT(*) AS N FROM Identity_Guest') -eq 6 -and (N $min "SELECT COUNT(*) AS N FROM Identity_Guest WHERE ActivityState = 'Not known'") -eq 6 -and (N $min "SELECT COUNT(*) AS N FROM Identity_Action WHERE Rule IN ('GUEST-PENDING', 'GUEST-DISABLED')") -eq 2)

    # ================================================================ F  landing-tables.txt: every view reads on a store where no feed has ever run
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $r = Install $empty
    Check 'F1 installs on a completely empty store (no feed, no table): 33 views, none unreadable' ($r.Code -eq 0 -and $r.Output -match 'views=33 notReadable=0') $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $empty "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'F1 every view can be read (SELECT * FROM view) on the empty store' ($bad.Count -eq 0) ($bad -join '; ')
    Check 'F1 on the empty store the headline numbers are NULL (nothing collected, never 0) and the history and findings are empty' ($null -eq (Q $empty 'SELECT Users FROM Identity_Counter')[0].Users -and (N $empty 'SELECT COUNT(*) AS N FROM Identity_CounterHistory') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Identity_Action') -eq 0 -and (N $empty 'SELECT COUNT(*) AS N FROM Identity_Rule') -eq 11)
    $landed = @([regex]::Matches(($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n", '\b(Entra_[A-Za-z0-9]+?)(?:_Current)?\b(?=\s|\)|,|;|$)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $declTables = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\identity\landing-tables.txt')), '(?m)^(Entra_\w+)\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    Check 'F2 every landing table views.sql names is declared in landing-tables.txt, and every declared one is read' ((@($landed | Where-Object { $declTables -notcontains $_ }).Count -eq 0) -and (@($declTables | Where-Object { $landed -notcontains $_ }).Count -eq 0)) "read-not-declared=$(@($landed | Where-Object { $declTables -notcontains $_ }) -join ',') declared-not-read=$(@($declTables | Where-Object { $landed -notcontains $_ }) -join ',')"
    $ph = N $empty "SELECT COUNT(*) AS N FROM Meta WHERE ""Key"" LIKE 'LandingPlaceholder:%'"
    Check 'F3 every declared table is an empty placeholder after that install, none is registered for a feed' ($ph -eq @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\identity\landing-tables.txt')), '(?m)^\w+\s*:')).Count -and (N $empty 'SELECT COUNT(*) AS N FROM FeedTable') -eq 0) "placeholders=$ph declared=$($declTables.Count)"
    Check 'F4 the guard works: a declaration without a column a view reads is found (Entra_User.Department removed from a copy)' $(
        $rotDb = Join-Path $tmp 'rot\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $rotDb)
        $copy = Join-Path $tmp 'rotreports'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $copy 'identity')
        Copy-Item (Join-Path $root 'reports\identity\views.sql') (Join-Path $copy 'identity'); Copy-Item (Join-Path $root 'reports\identity\setup-tables.txt') (Join-Path $copy 'identity')
        [IO.File]::WriteAllText((Join-Path $copy 'identity\landing-tables.txt'), (([IO.File]::ReadAllText((Join-Path $root 'reports\identity\landing-tables.txt'))) -replace 'Department, ', ''))
        $cfgR = Join-Path $copy 'mgg.json'
        @{ database = $rotDb; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $copy } } | ConvertTo-Json | Set-Content -LiteralPath $cfgR -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfgR -Report identity 2>&1 | Out-String
        $o -match 'notReadable=[1-9]' -and $o -match 'Department')

    # ================================================================ G  privacy: no phone number, address, device name or method object in any view
    $codeOnly = (($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n")
    $methodReads = [regex]::Matches($codeOnly, '(?s)\bFROM\s+Entra_UserAuthMethod(?:_Current)?\b').Count
    Check 'G1 the SQL never names a phone, address, display-name, device or detail column of the method table (the only method columns used are UserId, MethodType, CreatedDateTime, _LoadId)' ($codeOnly -notmatch '(?i)\b(PhoneNumber|PhoneType|EmailAddress|DeviceName|MethodId)\b' -and $codeOnly -notmatch '(?i)\bm\.(Detail|DisplayName)\b' -and $methodReads -ge 3) "reads=$methodReads"
    Check 'G1 no method table is read with SELECT * or an alias star (m.*)' ((@([regex]::Matches($codeOnly, '(?is)\bFROM\s+Entra_UserAuthMethod(?:_Current|Visit(?:_Current)?)?\s+(\w+)?[^;]*?') | ForEach-Object { $_.Value }) -join ' ') -notmatch '(?i)SELECT\s+(\w+\.)?\*\s+FROM\s+Entra_UserAuthMethod')
    Check 'G1 landing-tables.txt declares only UserId, MethodType, CreatedDateTime of the method table' (([regex]::Match([IO.File]::ReadAllText((Join-Path $root 'reports\identity\landing-tables.txt')), '(?m)^Entra_UserAuthMethod:\s*(.+)$').Groups[1].Value -replace '\s', '') -eq 'UserId,MethodType,CreatedDateTime')
    # the fixture's method rows carry the secret values; the data really is in the store
    Check 'G2 the fixture landed the secret values (so the check below could fail)' ((N $two "SELECT COUNT(*) AS N FROM Entra_UserAuthMethod WHERE PhoneNumber LIKE '%555-0142%' AND EmailAddress LIKE 'recovery-%' AND DisplayName = 'Ada-Laptop-Key' AND Detail LIKE '%Pixel-Phone%'") -gt 10)
    $leaks = @(); $nameLeaks = @(); $secrets = $script:IdFx.Secrets
    foreach ($db in $two, $c2) {
        foreach ($v in $created) {
            $rows = Q $db "SELECT * FROM [$v]"
            if ($rows.Count -gt 0) {
                foreach ($p in $rows[0].PSObject.Properties.Name) { if ($p -match '(?i)phone|e-?mail|mail$|^mail|device|address|detail|number|methodid|displayname$' -and $v -notmatch '^Identity_(Action|ActionAll|Exemption|ObjectEntity)$' -and $p -ne 'DisplayName' -and $p -ne 'PhoneBesideStrong' -and $p -notmatch '^(HasPhone|HasPhoneLabel|WithPhone|TierPhone|FlagPhoneBesideStrong|FlagWeakPhone|Phone)$') { $nameLeaks += "$v.$p" } }
            }
            foreach ($row in $rows) { foreach ($pr in $row.PSObject.Properties) { $val = [string]$pr.Value; if ($val) { foreach ($sx in $secrets) { if ($val.IndexOf($sx, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $leaks += "$v.$($pr.Name)" } } } } }
        }
    }
    Check 'G3 no Identity_ view returns a value from the secret list (phone number, recovery address, device name, key name, method object) on the two stores' ($leaks.Count -eq 0) (($leaks | Select-Object -Unique) -join ', ')
    Check 'G3 no Identity_ view has a column named like a phone, address, device, number or method id (the flags HasPhone, HasPhoneLabel (its words), WithPhone, TierPhone, FlagPhoneBesideStrong, FlagWeakPhone are counts and 0/1)' ($nameLeaks.Count -eq 0) (($nameLeaks | Select-Object -Unique) -join ', ')
    Check 'G3 no Identity_ cell holds the text of a phone number (digits in the pattern +n nnn nnn) or a whole method object ({"@odata.type")' $(
        $hit = 0; foreach ($v in $created) { foreach ($row in (Q $two "SELECT * FROM [$v]")) { foreach ($pr in $row.PSObject.Properties) { $val = [string]$pr.Value; if ($val -match '\+\d[\d ()-]{7,}' -or $val -match '@odata\.type') { $hit++ } } } }
        $hit -eq 0)

    # ================================================================ H  performance shape: joins on key columns
    $badJoin = @([regex]::Matches($sqlText, '(?i)\bON\s+[^\n;]*lower\([^)]*\)\s*=\s*lower\(') | ForEach-Object { $_.Value })
    Check 'H1 no join compares two lower() expressions' ($badJoin.Count -eq 0) ($badJoin -join ' | ')
    Check 'H2 views read _Current views, or the load of a table for the change and history views only' (@([regex]::Matches($codeOnly, '\b(?:FROM|JOIN)\s+(Entra_\w+?)(?=\s|\)|,|;)') | Where-Object { $_.Groups[1].Value -notmatch '_Current$' } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique | Where-Object { $_ -notin 'Entra_User', 'Entra_UserAuthMethod', 'Entra_UserAuthMethodVisit' }).Count -eq 0)
    Check 'H3 anti-joins are NOT IN (SELECT ...): no NOT EXISTS, no LEFT JOIN ... IS NULL on the user tables' ($codeOnly -notmatch '(?i)NOT\s+EXISTS' -and $codeOnly -notmatch '(?i)LEFT JOIN[^;]*\bIS NULL\s*\)\s*;')
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-IdentityReport: $script:pass passed, $script:fail failed"
exit $script:fail
