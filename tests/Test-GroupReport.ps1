<#
.SYNOPSIS  Tests of the groups report (reports\groups\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, setup data, the minimal store (only graph-groups) and a store where no feed has run.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\GroupFixture.ps1, reports\groups\*, the SQLite driver in lib\sqlite.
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
. (Join-Path $PSScriptRoot 'GroupFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-grp-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\groups\views.sql'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report groups 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function G([int]$n) { Fx-Gid $n }
function Short($rows, [string]$f = 'ObjectKey') { @($rows | ForEach-Object { ([string]$_.$f).Substring(([string]$_.$f).Length - 2) } | Sort-Object) -join ',' }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f } finally { Close-MggStore -Store $s }
}

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has 34 views, all named Group_*' ($created.Count -eq 34 -and @($created | Where-Object { $_ -notlike 'Group_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $keptText = [IO.File]::ReadAllText((Join-Path $root 'reports\groups\kept.txt'))
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\groups\setup-tables.txt'))
    Check 'A3 setup-tables.txt declares GroupSetting and GroupRule' ($decl -match '(?m)^GroupSetting:\s*Setting,\s*Value' -and $decl -match '(?m)^GroupRule:\s*Rule,\s*Enabled,\s*Priority')
    foreach ($n in 'GroupSetting', 'GroupRule') {
        $ex = Join-Path $root "reports\groups\setup-tables\$n.example.csv"
        $cols = ([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value -replace '\s', '')
        Check "A4 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq $cols) $cols
    }
    $landing = [IO.File]::ReadAllText((Join-Path $root 'reports\groups\landing-tables.txt'))
    $declTables = @([regex]::Matches($landing, '(?m)^(\w+):') | ForEach-Object { $_.Groups[1].Value })
    $readTables = @([regex]::Matches($sqlText, '(?i)\b(?:FROM|JOIN)\s+((?:Entra|Spo|Teams)_\w+)') | ForEach-Object { $_.Groups[1].Value -replace '_Current$', '' } | Sort-Object -Unique)
    Check 'A5 landing-tables.txt declares exactly the landing tables the views read' ((($declTables | Sort-Object) -join ',') -eq (($readTables | Sort-Object) -join ',')) "$($declTables -join ',') vs $($readTables -join ',')"
    Check 'A6 no GUID in the report files' (@(Get-ChildItem (Join-Path $root 'reports\groups') -Recurse -File | Where-Object { (Get-Content $_.FullName -Raw) -match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' }).Count -eq 0)

    # ================================================================ B  install
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $min = Join-Path $tmp 'min\mgg.db'; $none = Join-Path $tmp 'none\mgg.db'
    foreach ($p in $two, $one, $min, $none) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-GroupFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-GroupFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-GroupFixture -Path $min -Loads 2 -DriverPath $DriverPath -Minimal
    $s0 = Open-MggStore -Path $none -DriverPath $DriverPath; Close-MggStore -Store $s0                       # a store that no feed has touched
    $r = Install $two
    Check 'B1 installs on two loads: 34 views, every one readable' ($r.Code -eq 0 -and $r.Output -match 'views=34 notReadable=0') $r.Output
    Check 'B1 the two setup tables were created empty' ((N $two 'SELECT COUNT(*) AS N FROM Setup_GroupSetting') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Setup_GroupRule') -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match 'views=34 notReadable=0' -and $r.Output -notmatch 'created empty') $r.Output
    foreach ($x in @(@('one load', $one), @('only graph-groups', $min), @('an empty store', $none))) {
        $r = Install $x[1]
        Check "B1 installs on $($x[0]), every view readable" ($r.Code -eq 0 -and $r.Output -match 'views=34 notReadable=0') $r.Output
        $bad = @(); foreach ($v in $created) { try { $null = Q $x[1] "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
        Check "B1 every view answers SELECT * on $($x[0])" ($bad.Count -eq 0) ($bad -join '; ')
    }
    $bad = @(); foreach ($v in $created) { try { $null = Q $two "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'B1 every view answers SELECT * on the two-load store' ($bad.Count -eq 0) ($bad -join '; ')
    $cn = (Q $none 'SELECT * FROM Group_Counter')[0]
    Check 'B2 empty store: the counter is one row of zeros, no action and no change' ((@($cn.PSObject.Properties | Where-Object { [int]$_.Value -ne 0 }).Count -eq 0) -and (N $none 'SELECT COUNT(*) AS N FROM Group_Action') -eq 0 -and (N $none 'SELECT COUNT(*) AS N FROM Group_Change') -eq 0)

    # ---------------------------------------------------------------- Group_Setting, Group_Rule
    $st = (Q $two 'SELECT * FROM Group_Setting')[0]
    Check 'C1 settings default with an empty setup table: 14 days, depth 4' ([int]$st.NewGroupDays -eq 14 -and [int]$st.DeepNestingDepth -eq 4)
    $ru = Q $two 'SELECT * FROM Group_Rule'
    Check 'C2 eleven rules, all enabled, priorities 1 (1), 2 (5), 3 (5)' ($ru.Count -eq 11 -and @($ru | Where-Object { [int]$_.Enabled -ne 1 }).Count -eq 0 -and @($ru | Where-Object Priority -eq 1).Count -eq 1 -and @($ru | Where-Object Priority -eq 2).Count -eq 5 -and @($ru | Where-Object Priority -eq 3).Count -eq 5)

    # ---------------------------------------------------------------- Group_Directory / Group_Inventory
    $dir = Q $two 'SELECT * FROM Group_Directory'
    Check 'C3 directory: 19 groups, one row each (the deleted one is gone)' ($dir.Count -eq 19 -and @($dir | Select-Object -ExpandProperty GroupKey -Unique).Count -eq 19)
    $dk = @{}; foreach ($x in $dir) { $dk[$x.GroupKey.Substring($x.GroupKey.Length - 2)] = $x }
    Check 'C3 kinds: 6 Microsoft 365, 11 Security, 1 Mail-enabled security, 1 Distribution' (@($dir | Where-Object Kind -eq 'Microsoft 365').Count -eq 6 -and @($dir | Where-Object Kind -eq 'Security').Count -eq 11 -and @($dir | Where-Object Kind -eq 'Mail-enabled security').Count -eq 1 -and @($dir | Where-Object Kind -eq 'Distribution').Count -eq 1)
    Check 'C3 dynamic: only g17; synced: only g16; visibility as landed, Not set where none' ($dk['17'].IsDynamic -eq 1 -and @($dir | Where-Object IsDynamic -eq 1).Count -eq 1 -and $dk['16'].Source -eq 'On-premises' -and @($dir | Where-Object Source -eq 'On-premises').Count -eq 1 -and $dk['08'].Visibility -eq 'HiddenMembership' -and $dk['03'].Visibility -eq 'Not set')
    Check 'C3 age and month come from the creation time' ($dk['04'].AgeDays -in 199, 200 -and $dk['04'].CreatedMonth -match '^\d{4}-\d{2}$' -and $dk['19'].AgeDays -in 0, 1)
    $iv = @{}; foreach ($x in (Q $two 'SELECT * FROM Group_Inventory')) { $iv[$x.GroupKey.Substring($x.GroupKey.Length - 2)] = $x }
    Check 'C4 inventory: one row per group (19)' ($iv.Count -eq 19)
    Check 'C4 direct members: g01 5 (2 guests, 1 disabled), g07 3, g09 1 (a nested group), g18 3 (1 user, 2 other)' ($iv['01'].Members -eq 5 -and $iv['01'].GuestMembers -eq 2 -and $iv['01'].DisabledMembers -eq 1 -and $iv['07'].Members -eq 3 -and $iv['09'].NestedGroups -eq 1 -and $iv['09'].UserMembers -eq 0 -and $iv['18'].UserMembers -eq 1 -and $iv['18'].OtherMembers -eq 2)
    Check 'C4 a user member the directory does not hold is unresolved (g17: 1 of 2), nobody else' ($iv['17'].UnresolvedMembers -eq 1 -and @($iv.Values | Where-Object { $_.UnresolvedMembers -gt 0 }).Count -eq 1)
    Check 'C4 parent groups: g10 is in 1 group, g09 in none' ($iv['10'].ParentGroups -eq 1 -and $iv['09'].ParentGroups -eq 0)
    Check 'C4 owners: g01 2, g02 1 (enabled 1), g03 1 (enabled 0, disabled 1), g04 none read, g17 not read' ($iv['01'].Owners -eq 2 -and $iv['02'].Owners -eq 1 -and $iv['02'].EnabledOwners -eq 1 -and $iv['03'].Owners -eq 1 -and $iv['03'].EnabledOwners -eq 0 -and $iv['03'].DisabledOwners -eq 1 -and $iv['04'].OwnersRead -eq 1 -and $iv['04'].OwnerState -eq 'No owner' -and $iv['17'].OwnersRead -eq 0 -and $iv['17'].OwnerState -eq 'Not read yet')
    Check 'C4 nesting depth: g09 4, g10 3, g13 0; g14 and g15 are circular and one level deep' ($iv['09'].NestDepth -eq 4 -and $iv['10'].NestDepth -eq 3 -and $iv['13'].NestDepth -eq 0 -and $iv['14'].IsCircular -eq 1 -and $iv['15'].IsCircular -eq 1 -and $iv['14'].NestDepth -eq 1 -and $iv['09'].IsCircular -eq 0)
    Check 'C4 size bands: g04 0, g03 1, g01 2-10' ($iv['04'].SizeBand -eq '0' -and $iv['03'].SizeBand -eq '1' -and $iv['01'].SizeBand -eq '2-10' -and $iv['04'].SizeSort -eq 0)

    # ---------------------------------------------------------------- Group_Flag
    $fl = @{}; foreach ($x in (Q $two 'SELECT * FROM Group_Flag')) { $fl[$x.GroupKey.Substring($x.GroupKey.Length - 2)] = $x }
    function Fg([string]$col) { (@($fl.Keys | Where-Object { [int]$fl[$_].$col -eq 1 } | Sort-Object) -join ',') }
    Check 'C5 flags: one row per group' ($fl.Count -eq 19)
    Check 'C5 Empty = 04,05,06; Ownerless = 04,06,07 (g16 is synced, g17 not read); SingleOwner = 02,03,05,19' ((Fg 'Empty') -eq '04,05,06' -and (Fg 'Ownerless') -eq '04,06,07' -and (Fg 'SingleOwner') -eq '02,03,05,19')
    Check 'C5 OwnersDisabled = 03; GuestsInside = 01,02; Unresolved = 17; Hidden = 08; DeepNesting = 09; Circular = 14,15' ((Fg 'OwnersDisabled') -eq '03' -and (Fg 'GuestsInside') -eq '01,02' -and (Fg 'Unresolved') -eq '17' -and (Fg 'Hidden') -eq '08' -and (Fg 'DeepNesting') -eq '09' -and (Fg 'Circular') -eq '14,15')
    Check 'C5 derived: Abandoned = 04 (g06 is new), PublicWithGuests = 02, IsNew = 06,19' ((Fg 'Abandoned') -eq '04' -and (Fg 'PublicWithGuests') -eq '02' -and (Fg 'IsNew') -eq '06,19')
    Check 'C5 FlagCount adds the reasons only (g02 2, g04 2, g01 1, g16 0, g18 0); 13 groups have a reason' ($fl['02'].FlagCount -eq 2 -and $fl['04'].FlagCount -eq 2 -and $fl['01'].FlagCount -eq 1 -and $fl['16'].FlagCount -eq 0 -and $fl['18'].FlagCount -eq 0 -and @($fl.Values | Where-Object { $_.FlagCount -gt 0 }).Count -eq 13)
    Check 'C5 Reasons says them in words' ($fl['04'].Reasons -eq 'empty, no owner' -and $fl['02'].Reasons -eq 'one owner, guests inside' -and -not $fl['16'].Reasons)

    # ---------------------------------------------------------------- Group_Action
    $ac = Q $two 'SELECT * FROM Group_Action'
    function Ar([string]$rule) { Short @($ac | Where-Object { $_.Rule -eq $rule }) }
    Check 'C6 the action has the contract columns, then RuleTitle and the word columns' ((@((Q $two 'SELECT * FROM Group_Action LIMIT 1')[0].PSObject.Properties.Name) -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle')
    Check 'C6 15 findings, Pack groups, ObjectType Group, a sentence to act on in every row' ($ac.Count -eq 15 -and @($ac | Where-Object { $_.Pack -ne 'groups' -or $_.ObjectType -ne 'Group' -or -not $_.WhatToDo -or -not $_.Detail -or -not $_.ObjectName }).Count -eq 0)
    # round 16 (asks 49, 66): a finding an active exception accepts is not in Group_Action, so the list, the count and the open list of the engine (Mgg_Action: the home page) agree
    $exDb = Join-Path $tmp 'exception.db'; Copy-Item -LiteralPath $two -Destination $exDb
    $before = N $exDb 'SELECT COUNT(*) AS N FROM Group_Action'; $beforeEng = N $exDb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'groups'"
    $exRow = $ac[0]
    $sx = Open-MggStore -Path $exDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $sx -Sql "INSERT INTO Setup_Exception (Pack, Rule, Kind, ObjectKey, Reason, ApprovedBy, EndsOn) VALUES ('groups', @r, 'ObjectKey', @k, 'run on purpose', 'ada@contoso.com', '2099-01-01')" -Parameters @{ r = [string]$exRow.Rule; k = [string]$exRow.ObjectKey } } finally { Close-MggStore -Store $sx }
    $afterList = N $exDb 'SELECT COUNT(*) AS N FROM Group_Action'; $afterEng = N $exDb "SELECT COUNT(*) AS N FROM Mgg_Action WHERE Pack = 'groups'"
    Check 'C6b an active exception takes the finding out of Group_Action as it does out of the open list of the engine: the list and Mgg_Action say the same number (before 15, after 14)' ($before -eq 15 -and $beforeEng -eq 15 -and $afterList -eq 14 -and $afterEng -eq 14 -and (N $exDb 'SELECT COUNT(*) AS N FROM Group_ActionAll') -eq (N $two 'SELECT COUNT(*) AS N FROM Group_ActionAll')) "list $before -> $afterList, engine $beforeEng -> $afterEng"
    Check 'C6 GUESTPUBLIC 02; OWNERSDISABLED 03; NOOWNER 06,07; ABANDONED 04; UNRESOLVED 17; CIRCULAR 14,15' ((Ar 'GUESTPUBLIC') -eq '02' -and (Ar 'OWNERSDISABLED') -eq '03' -and (Ar 'NOOWNER') -eq '06,07' -and (Ar 'ABANDONED') -eq '04' -and (Ar 'UNRESOLVED') -eq '17' -and (Ar 'CIRCULAR') -eq '14,15')
    Check 'C6 EMPTY 05 (04 is abandoned, 06 is new); ONEOWNER 02,05,19 (03 is owners disabled); GUESTS 01 (02 is public); HIDDEN 08; DEEPNEST 09' ((Ar 'EMPTY') -eq '05' -and (Ar 'ONEOWNER') -eq '02,05,19' -and (Ar 'GUESTS') -eq '01' -and (Ar 'HIDDEN') -eq '08' -and (Ar 'DEEPNEST') -eq '09')
    Check 'C6 default priorities: 1 high x1, 2 medium x7, 3 low x7' (@($ac | Where-Object Priority -eq 1).Count -eq 1 -and @($ac | Where-Object Priority -eq 2).Count -eq 7 -and @($ac | Where-Object Priority -eq 3).Count -eq 7)
    Check 'C6 one situation is reported once (g04 is ABANDONED only)' (@($ac | Where-Object { $_.ObjectKey -eq (G 4) }).Count -eq 1)

    # ---------------------------------------------------------------- Group_Ownership (the ownership contract of the home page, docs\reports.md)
    $oc = (Q $two "SELECT name FROM pragma_table_info('Group_Ownership') ORDER BY cid") | ForEach-Object { $_.name }
    Check 'B7a Group_Ownership has the nine contract columns, in order' (($oc -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,PersonKey,PersonName,PersonState,OwnerCount,IsSoleOwner') ($oc -join ',')
    Check 'B7a Group_Ownership: one row per group and user owner: 24 (ada 12, bob 11, dan 1), Pack groups, ObjectType Group, the group key is the key of Group_Action' ((N $two 'SELECT COUNT(*) AS N FROM Group_Ownership') -eq 24 -and (N $two "SELECT COUNT(*) AS N FROM Group_Ownership WHERE Pack <> 'groups' OR ObjectType <> 'Group'") -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Group_Ownership WHERE ObjectKey NOT IN (SELECT GroupKey FROM Group_Inventory)') -eq 0)
    Check 'B7a Group_Ownership: the owner of Finance Admins (dan) is Disabled, alone; the others are Active; no state is empty (the users are loaded)' ((N $two "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState = 'Disabled'") -eq 1 -and (N $two "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState = 'Disabled' AND ObjectName = 'Finance Admins' AND IsSoleOwner = 1 AND OwnerCount = 1") -eq 1 -and (N $two "SELECT COUNT(*) AS N FROM Group_Ownership WHERE PersonState = 'Active'") -eq 23)
    Check 'B7a Group_Ownership: groups with one owner are 4 (All Staff, Empty But Owned, Finance Admins, Fresh Group), groups with two owners are 8 and they are not alone' ((N $two 'SELECT COUNT(*) AS N FROM Group_Ownership WHERE IsSoleOwner = 1') -eq 4 -and (N $two 'SELECT COUNT(*) AS N FROM Group_Ownership WHERE OwnerCount = 2 AND IsSoleOwner = 0') -eq 20)
    Check 'B7a Group_Ownership: the person key is the lower case id of the directory user, the same as Group_Person' ((N $two 'SELECT COUNT(*) AS N FROM Group_Ownership o JOIN Group_Person p ON p.PersonKey = o.PersonKey') -eq 24)
    Check 'B7a Group_Ownership on the minimal store (no owner feed landed) has no row' ((N $min 'SELECT COUNT(*) AS N FROM Group_Ownership') -eq 0)
    Check 'B7a kept.txt keeps Group_Ownership after Group_Inventory and Group_Owner (it reads both)' ($keptText -match '(?s)Group_Inventory.*Group_Owner\b.*Group_Ownership')
    $cp = Join-Path $tmp 'cp\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $cp); Copy-Item $two $cp
    Csv $cp 'GroupRule' "Rule,Enabled,Priority`nONEOWNER,0,3`nguests,1,1`nEMPTY,yes,2`nHIDDEN,,9`nNOSUCHRULE,0,1"
    Csv $cp 'GroupSetting' "Setting,Value`nNewGroupDays,0`nDeepNestingDepth,3"
    $r = Install $cp
    Check 'D1 installs with setup rows' ($r.Code -eq 0 -and $r.Output -match 'views=34 notReadable=0') $r.Output
    $ra = Q $cp 'SELECT * FROM Group_Action'
    Check 'D2 a rule switched off (ONEOWNER) gives no finding; another priority (GUESTS 1, EMPTY 2) is used; an empty or invalid cell and an unknown rule change nothing' (@($ra | Where-Object Rule -eq 'ONEOWNER').Count -eq 0 -and @($ra | Where-Object { $_.Rule -eq 'GUESTS' -and $_.Priority -eq 1 }).Count -eq 1 -and @($ra | Where-Object { $_.Rule -eq 'EMPTY' -and $_.Priority -eq 2 }).Count -ge 1 -and @($ra | Where-Object { $_.Rule -eq 'HIDDEN' -and $_.Priority -eq 3 }).Count -eq 1)
    Check 'D2 NewGroupDays 0: the new empty group g06 is now ABANDONED too (04,06) and EMPTY stays 05' ((Short @($ra | Where-Object Rule -eq 'EMPTY')) -eq '05' -and (Short @($ra | Where-Object Rule -eq 'ABANDONED')) -eq '04,06')
    Check 'D2 DeepNestingDepth 3 flags g09 and g10' ((Short @((Q $cp 'SELECT GroupKey AS ObjectKey FROM Group_Flag WHERE DeepNesting = 1'))) -eq '09,10')

    # ---------------------------------------------------------------- members, owners, guests
    $gm = Q $two "SELECT * FROM Group_Member WHERE GroupId = '$(G 18)' COLLATE NOCASE"
    Check 'C7 members of g18: the user by name, the device and the service principal by type without a name' ($gm.Count -eq 3 -and @($gm | Where-Object { $_.MemberType -eq 'User' -and $_.MemberName -eq 'Ada Contoso' -and $_.Department -eq 'Finance' }).Count -eq 1 -and @($gm | Where-Object { $_.MemberType -eq 'Device' }).Count -eq 1 -and @($gm | Where-Object { $_.MemberType -eq 'Service principal' }).Count -eq 1)
    $g9 = Q $two "SELECT * FROM Group_Member WHERE GroupId = '$(G 9)' COLLATE NOCASE"
    Check 'C7 a nested group is a member of type Group with its name' ($g9.Count -eq 1 -and $g9[0].MemberType -eq 'Group' -and $g9[0].MemberName -eq 'Nest L2')
    $g17 = Q $two "SELECT * FROM Group_Member WHERE GroupId = '$(G 17)' COLLATE NOCASE AND IsUnresolved = 1"
    Check 'C7 an unknown user member is IsUnresolved with no name' ($g17.Count -eq 1 -and -not $g17[0].MemberName)
    Check 'C7 every direct membership is a row (28), nesting links 6' ((N $two 'SELECT COUNT(*) AS N FROM Group_Member') -eq 28 -and (N $two 'SELECT COUNT(*) AS N FROM Group_Link') -eq 28 -and (N $two 'SELECT COUNT(*) AS N FROM Group_Edge') -eq 6)
    Check 'C8 owner links: 24 (ada 12, bob 11, dan 1), the same as owner rows' ((N $two 'SELECT COUNT(*) AS N FROM Group_OwnerLink') -eq 24 -and (N $two 'SELECT COUNT(*) AS N FROM Group_Owner') -eq 24)
    $ow = Q $two "SELECT * FROM Group_Owner WHERE GroupId = '$(G 3)' COLLATE NOCASE"
    Check 'C8 owner of g03: Dan, a disabled account (Enabled 0)' ($ow.Count -eq 1 -and $ow[0].OwnerName -eq 'Dan Contoso' -and $ow[0].Enabled -eq 0)
    $os = @{}; foreach ($x in (Q $two 'SELECT * FROM Group_OwnerSummary')) { $os[$x.OwnerName] = $x }
    Check 'C8 owner summary: ada 12 groups (sole owner of 2), bob 11 (sole of 1), dan 1 (sole of 1)' ($os.Count -eq 3 -and $os['Ada Contoso'].GroupsOwned -eq 12 -and $os['Ada Contoso'].SoleOwnerOf -eq 2 -and $os['Bob Contoso'].GroupsOwned -eq 11 -and $os['Bob Contoso'].SoleOwnerOf -eq 1 -and $os['Dan Contoso'].GroupsOwned -eq 1 -and $os['Dan Contoso'].SoleOwnerOf -eq 1)
    $gg = Q $two 'SELECT * FROM Group_Guest'
    Check 'C9 guest memberships: 3 (jo in g01 and g02, pat in g01), with the mail domain' ($gg.Count -eq 3 -and @($gg | Where-Object { $_.Domain -eq 'fabrikam.com' }).Count -eq 2 -and @($gg | Where-Object { $_.Domain -eq 'litware.com' }).Count -eq 1)
    $gs = @{}; foreach ($x in (Q $two 'SELECT * FROM Group_GuestSummary')) { $gs[$x.GuestName] = $x }
    Check 'C9 guest summary: jo in 2 groups (1 public), pat in 1 (0 public, pending)' ($gs.Count -eq 2 -and $gs['Jo Fabrikam'].Groups -eq 2 -and $gs['Jo Fabrikam'].PublicGroups -eq 1 -and $gs['Pat Litware'].Groups -eq 1 -and $gs['Pat Litware'].PublicGroups -eq 0 -and $gs['Pat Litware'].ExternalUserState -eq 'PendingAcceptance')
    $p = Q $two "SELECT * FROM Group_Person WHERE PersonId = '$(Fx-Uid 4)' COLLATE NOCASE"
    Check 'C9 Group_Person: dan is a disabled member' ($p.Count -eq 1 -and $p[0].AccountEnabled -eq 0 -and $p[0].UserType -eq 'Member')

    # ---------------------------------------------------------------- growth, changes, history
    $gr = Q $two 'SELECT * FROM Group_Growth'
    Check 'C10 growth: the groups add up to 19; the last cumulative of Security is 11' ((@($gr | Measure-Object Created -Sum).Sum) -eq 19 -and @($gr | Where-Object Kind -eq 'Security' | Sort-Object Month | Select-Object -Last 1)[0].Cumulative -eq 11)
    $ch = Q $two 'SELECT * FROM Group_Change'
    Check 'C11 changes between the two newest loads: 5 rows (3 member changes, 2 group changes)' ($ch.Count -eq 5 -and @($ch | Where-Object Subject -eq 'Member').Count -eq 3 -and @($ch | Where-Object Subject -eq 'Group').Count -eq 2)
    Check 'C11 member Gained: dan in g01 and bob in g19; Lost: cy in g01' ((@($ch | Where-Object { $_.Subject -eq 'Member' -and $_.Change -eq 'Gained' } | ForEach-Object { $_.MemberName } | Sort-Object) -join ',') -eq 'Bob Contoso,Dan Contoso' -and @($ch | Where-Object { $_.Change -eq 'Lost' -and $_.MemberName -eq 'Cy Contoso' -and $_.GroupName -eq 'Sales Team' }).Count -eq 1)
    Check 'C11 group Created: g19; Deleted: g20 by the name it last had; a changed description is not a change' (@($ch | Where-Object { $_.Change -eq 'Created' -and $_.GroupName -eq 'Fresh Group' }).Count -eq 1 -and @($ch | Where-Object { $_.Change -eq 'Deleted' -and $_.GroupName -eq 'Retired Group' }).Count -eq 1 -and @($ch | Where-Object GroupName -eq 'All Staff').Count -eq 0)
    Check 'C11 every row names the two loads' (@($ch | Where-Object { -not $_.LoadedUtc -or -not $_.PreviousLoadedUtc -or $_.LoadId -le $_.PreviousLoadId }).Count -eq 0)
    Check 'C11 one complete load: no changes (a full load says nothing about what changed)' ((N $one 'SELECT COUNT(*) AS N FROM Group_Change') -eq 0)
    $lh = Q $two 'SELECT * FROM Group_LoadHistory ORDER BY LoadId'
    Check 'C12 load history: the full load wrote 19 groups and 28 members, the delta load 3 and 4' ($lh.Count -eq 2 -and $lh[0].IsBaseline -eq 1 -and $lh[0].GroupRows -eq 19 -and $lh[0].MemberRows -eq 28 -and $lh[1].IsBaseline -eq 0 -and $lh[1].GroupRows -eq 3 -and $lh[1].MemberRows -eq 4)

    # ---------------------------------------------------------------- one load, minimal store
    $o1 = (Q $one 'SELECT * FROM Group_Counter')[0]
    Check 'C13 one load (today as a full load): the same 19 groups, 28 memberships, 15 findings' ($o1.Groups -eq 19 -and $o1.Memberships -eq 28 -and ($o1.ActionsHigh + $o1.ActionsMedium + $o1.ActionsLow) -eq 15)
    $m1 = (Q $min 'SELECT * FROM Group_Counter')[0]
    Check 'C14 only graph-groups: owners are not read, so those counters are NULL (never 0: nobody is claimed ownerless or single-owner, no guest or unknown member is claimed)' ($m1.Groups -eq 19 -and $null -eq $m1.Ownerless -and $null -eq $m1.SingleOwner -and $null -eq $m1.OwnersDisabled -and $null -eq $m1.GuestsInside -and $null -eq $m1.Unresolved -and $m1.Empty -eq 3 -and $m1.Hidden -eq 1)
    Check 'C14 only graph-groups: the owner state of every group is Not read yet' ((N $min "SELECT COUNT(*) AS N FROM Group_Inventory WHERE OwnerState <> 'Not read yet'") -eq 0)

    # ---------------------------------------------------------------- counters equal the list views
    $c = (Q $two 'SELECT * FROM Group_Counter')[0]
    function Cnt([string]$t) { N $two "SELECT COUNT(*) AS N FROM $t" }
    Check 'E1 counter Groups = Group_Inventory, Memberships = Group_Member, Microsoft365 = 6, Dynamic = 1' ($c.Groups -eq (Cnt 'Group_Inventory') -and $c.Memberships -eq (Cnt 'Group_Member') -and $c.Microsoft365 -eq 6 -and $c.Dynamic -eq 1)
    foreach ($f in 'Empty', 'Ownerless', 'SingleOwner', 'OwnersDisabled', 'GuestsInside', 'Unresolved', 'Hidden', 'DeepNesting', 'Circular', 'Abandoned', 'PublicWithGuests') {
        Check "E1 counter $f = groups with that flag in Group_Flag" ($c.$f -eq (N $two "SELECT COUNT(*) AS N FROM Group_Flag WHERE $f = 1")) "$($c.$f)"
    }
    Check 'E1 counter New = flagged IsNew; GuestMemberships = Group_Guest; Guests = Group_GuestSummary; Owners = Group_OwnerSummary' ($c.New -eq (N $two 'SELECT COUNT(*) AS N FROM Group_Flag WHERE IsNew = 1') -and $c.GuestMemberships -eq (Cnt 'Group_Guest') -and $c.Guests -eq (Cnt 'Group_GuestSummary') -and $c.Owners -eq (Cnt 'Group_OwnerSummary'))
    Check 'E1 counter actions by priority = Group_Action by priority' ($c.ActionsHigh -eq (N $two 'SELECT COUNT(*) AS N FROM Group_Action WHERE Priority = 1') -and $c.ActionsMedium -eq (N $two 'SELECT COUNT(*) AS N FROM Group_Action WHERE Priority = 2') -and $c.ActionsLow -eq (N $two 'SELECT COUNT(*) AS N FROM Group_Action WHERE Priority = 3'))
    Check 'E2 the reasons add up: sum of FlagCount = sum of the nine reason counters' ((N $two 'SELECT SUM(FlagCount) AS N FROM Group_Flag') -eq ($c.Empty + $c.Ownerless + $c.SingleOwner + $c.OwnersDisabled + $c.GuestsInside + $c.Unresolved + $c.Hidden + $c.DeepNesting + $c.Circular))

    # ---------------------------------------------------------------- Group_Link is the same set as the engine's current view (after one, two and four loads)
    function SameSet([string]$Db) {
        $a = N $Db 'SELECT COUNT(*) AS N FROM (SELECT groupId, memberId FROM Group_LinkScan EXCEPT SELECT groupId, memberId FROM Entra_GroupMember_Current)'
        $b = N $Db 'SELECT COUNT(*) AS N FROM (SELECT groupId, memberId FROM Entra_GroupMember_Current EXCEPT SELECT groupId, memberId FROM Group_LinkScan)'
        $n1 = N $Db 'SELECT COUNT(*) AS N FROM Group_LinkScan'; $n2 = N $Db 'SELECT COUNT(*) AS N FROM Entra_GroupMember_Current'
        "$a/$b/$n1/$n2"
    }
    Check 'G1 Group_LinkScan = Entra_GroupMember_Current after one full load (28 rows)' ((SameSet $one) -eq '0/0/28/28') (SameSet $one)
    Check 'G1 Group_LinkScan = Entra_GroupMember_Current after a full and a delta load (28 rows)' ((SameSet $two) -eq '0/0/28/28') (SameSet $two)
    $gx = Join-Path $tmp 'gx\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $gx); Copy-Item $two $gx
    $s = Open-MggStore -Path $gx -DriverPath $DriverPath
    try {
        $now = [datetime]::UtcNow
        $l3 = Start-MggLoad -Store $s -Feed 'graph-groups' -NowUtc $now.AddMinutes(10)
        $null = Write-MggRows -Store $s -Table 'Entra_GroupMember' -LoadId $l3 -NowUtc $now.AddMinutes(10) -Rows ([System.Collections.IDictionary[]]@(
            [ordered]@{ groupId = (Fx-Gid 1); memberId = (Fx-Uid 3); ODataType = '#microsoft.graph.user' },                 # cy comes back to g01 (removed in the second load)
            [ordered]@{ groupId = (Fx-Gid 2); memberId = (Fx-Uid 2); ODataType = '#microsoft.graph.user'; _Removed = 1 },   # bob leaves g02 (a baseline member)
            [ordered]@{ groupId = (Fx-Gid 7); _Removed = 1 }))                                                             # g07 loses all its members
        Complete-MggLoad -Store $s -LoadId $l3 -Status Complete -NowUtc $now.AddMinutes(11)
        $l4 = Start-MggLoad -Store $s -Feed 'graph-groups' -NowUtc $now.AddMinutes(20)
        $null = Write-MggRows -Store $s -Table 'Entra_GroupMember' -LoadId $l4 -NowUtc $now.AddMinutes(20) -Rows ([System.Collections.IDictionary[]]@(
            [ordered]@{ groupId = (Fx-Gid 7); memberId = (Fx-Uid 1); ODataType = '#microsoft.graph.user' },                 # g07 gets a member again after the group-level removal
            [ordered]@{ groupId = (Fx-Gid 2); memberId = (Fx-Uid 2); ODataType = '#microsoft.graph.user' }))               # bob returns to g02
        Complete-MggLoad -Store $s -LoadId $l4 -Status Complete -NowUtc $now.AddMinutes(21)
        $null = Update-MggCurrentView -Store $s -Feed 'graph-groups'
    }
    finally { Close-MggStore -Store $s }
    $null = Install $gx
    Check 'G1 Group_LinkScan = Entra_GroupMember_Current after four loads (a member back again, a member gone and back, all members of a group removed and one added)' ((SameSet $gx) -eq '0/0/27/27') (SameSet $gx)

    # ---------------------------------------------------------------- nesting: a ring of 8 groups is circular, a chain of 20 stops at 12 levels
    $big = Join-Path $tmp 'big\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $big)
    $s = Open-MggStore -Path $big -DriverPath $DriverPath
    try {
        $c0 = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-groups.ps1') -Connectors 'graph'
        Register-MggFeed -Store $s -Name $c0.Name -Shape $c0.Shape -Connector $c0.Connector -CadenceMinutes $c0.CadenceMinutes -Tables $c0.Tables -Indexes @($c0.Indexes) -Identity $c0.Identity
        $lo = Start-MggLoad -Store $s -Feed 'graph-groups' -Baseline
        $gr = @(); $mem = @()
        function Rg($p, $i) { 'c{0}000000-0000-0000-0000-{1:D12}' -f $p, $i }
        function Gr($id, $name) { [ordered]@{ id = $id; displayName = $name; mail = $null; mailNickname = $null; mailEnabled = $false; securityEnabled = $true; groupTypes = '[]'; visibility = $null; createdDateTime = $null; onPremisesSyncEnabled = $null; membershipRule = $null; description = $null; ODataType = '#microsoft.graph.group' } }
        foreach ($i in 1..8) { $gr += (Gr (Rg 1 $i) "Ring $i"); $mem += [ordered]@{ groupId = (Rg 1 $i); memberId = (Rg 1 (($i % 8) + 1)); ODataType = '#microsoft.graph.group' } }
        foreach ($i in 1..20) { $gr += (Gr (Rg 2 $i) "Chain $i"); if ($i -lt 20) { $mem += [ordered]@{ groupId = (Rg 2 $i); memberId = (Rg 2 ($i + 1)); ODataType = '#microsoft.graph.group' } } }
        $null = Write-MggRows -Store $s -Table 'Entra_Group' -Rows ([System.Collections.IDictionary[]]$gr) -LoadId $lo
        $null = Write-MggRows -Store $s -Table 'Entra_GroupMember' -Rows ([System.Collections.IDictionary[]]$mem) -LoadId $lo
        Complete-MggLoad -Store $s -LoadId $lo -Status Complete
        $null = Update-MggCurrentView -Store $s -Feed 'graph-groups'
    }
    finally { Close-MggStore -Store $s }
    $r = Install $big
    Check 'F1 installs on the ring and chain store' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    $nd = Q $big 'SELECT * FROM Group_NestDepth'
    $ring = @($nd | Where-Object { $_.GroupKey -like 'c1*' }); $chain = @($nd | Where-Object { $_.GroupKey -like 'c2*' })
    Check 'F1 the ring: 8 groups, all circular' ($ring.Count -eq 8 -and @($ring | Where-Object { $_.IsCircular -ne 1 }).Count -eq 0)
    Check 'F1 the chain: 19 groups have nested groups, the first reaches the limit of 12 levels, the last but one 1, none is circular' ($chain.Count -eq 19 -and (@($chain | Measure-Object MaxDepth -Maximum).Maximum) -eq 12 -and @($chain | Where-Object { $_.IsCircular -eq 1 }).Count -eq 0)
    # ================================================================ Z  one "today": every age counts from the data date of the pack, never from the clock (tests\Test-NoClock.ps1 scans the views for the clock; this reads them)
    # A copy of the store whose loads are all 100 days earlier: the data date moves back 100 days, the clock does not.
    $shiftDb = Join-Path (Split-Path -Parent $two) 'shift100.db'; Copy-Item -LiteralPath $two -Destination $shiftDb -Force
    $s0 = Open-MggStore -Path $shiftDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days')" } finally { Close-MggStore -Store $s0 }    $oa = @{}; foreach ($r in (Q $two 'SELECT GroupKey, AgeDays FROM Group_Directory WHERE AgeDays >= 100')) { $oa[[string]$r.GroupKey] = [int]$r.AgeDays }
    $sa = (Q $shiftDb 'SELECT GroupKey, AgeDays FROM Group_Directory WHERE AgeDays IS NOT NULL')
    $cmp = @($sa | Where-Object { $oa.ContainsKey([string]$_.GroupKey) })
    Check 'Z1 Group_Directory.AgeDays counts from the data date: with every load 100 days earlier an age of 100 days or more is 100 days less (the clock would give the same age)' ($oa.Count -gt 0 -and $cmp.Count -eq $oa.Count -and @($cmp | Where-Object { [int]$_.AgeDays -ne $oa[[string]$_.GroupKey] - 100 }).Count -eq 0) "$($oa.Count) groups"
    # ================================================================ H  "check first": a group is never called deletable on absence of evidence (Group_UsedFor)
    $abW = (Q $two "SELECT Detail, WhatToDo FROM Group_ActionAll WHERE Rule = 'ABANDONED' AND ObjectKey = '$(G 4)'")[0]
    $emW = (Q $two "SELECT Detail, WhatToDo FROM Group_ActionAll WHERE Rule = 'EMPTY' AND ObjectKey = '$(G 5)'")[0]
    $nt = (Q $two 'SELECT Checked, NotChecked FROM Group_UsedForNote')[0]
    Check 'H1 nothing used is collected: ABANDONED (g04) says "no use found in what is collected" and names what was NOT checked (licence, site, team, directory role, applications, conditional access ...)' ($abW.Detail -like '*no use found in what is collected*' -and $abW.Detail -like '*NOT checked: licence, site, team, directory role, application assignment, conditional access*' -and $abW.Detail -like '*checked: mail, nesting*') $abW.Detail
    Check 'H2 ... and it tells the reader to check first, not to delete: no "Delete the group"' ($abW.WhatToDo -like 'Check first, then decide*' -and $abW.WhatToDo -notlike 'Delete the group*') $abW.WhatToDo
    Check 'H3 EMPTY (g05) says the same of its detail and does not say delete as an order' ($emW.Detail -like '*no use found in what is collected*' -and $emW.WhatToDo -like '*check first what uses it*' -and $emW.WhatToDo -notmatch '(?i)^delete|, or delete') $emW.WhatToDo
    $rules = (Q $two 'SELECT DISTINCT Rule, WhatToDo FROM Group_ActionAll')
    $orders = @($rules | Where-Object { $_.WhatToDo -match '(?i)\b(delete|remove|retire)\b' -and $_.WhatToDo -notmatch '(?i)\b(check|ask|confirm|look at|first|decide)\b' })
    Check 'H4 no rule of the pack says delete, remove or retire without saying to check, ask or decide first' ($rules.Count -ge 10 -and $orders.Count -eq 0) (($orders | ForEach-Object { "$($_.Rule): $($_.WhatToDo)" }) -join ' | ')
    Check 'H5 Group_UsedForCheck lists the sources, the four that no feed collects are never checked' ((N $two 'SELECT COUNT(*) AS N FROM Group_UsedForCheck') -eq 10 -and (N $two "SELECT COUNT(*) AS N FROM Group_UsedForCheck WHERE Checked = 0 AND Source IS NULL") -eq 4 -and $nt.Checked -ceq 'mail, nesting')
    Check 'H6 Group_UsedFor of a store that has landed no evidence: only the uses the group list itself gives (a mail-enabled group g16 is mail; g09..g13 and g14, g15 are nested)' ((N $two "SELECT COUNT(*) AS N FROM Group_UsedFor WHERE Use IN ('Licence', 'Site', 'Team', 'Directory role')") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM Group_UsedFor WHERE Use = 'Mail' AND GroupKey = '$(G 16)'") -eq 1 -and (N $two "SELECT COUNT(*) AS N FROM Group_UsedFor WHERE Use = 'Nested'") -ge 5)
    # land evidence on a copy: a licence assigned to g04, a team on g05, a site on g07 (which has no finding of this kind): g04 and g05 are then USED, and g07's site does not change them
    $ev = Join-Path (Split-Path -Parent $two) 'evidence.db'; Copy-Item -LiteralPath $two -Destination $ev -Force
    function Land-Evidence([string]$Db, [string]$Feed, [string]$Table, $Rows) {
        $s = Open-MggStore -Path $Db -DriverPath $DriverPath
        try {
            Register-MggFeed -Store $s -Name $Feed -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables @($Table) -Description 'evidence of use'
            $now = [datetime]::UtcNow; $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $now
            $null = Write-MggRows -Store $s -Table $Table -Rows ([System.Collections.IDictionary[]]@($Rows)) -LoadId $id -NowUtc $now
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $now.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $Feed
            $null = @(Update-MggKeptResults -Store $s -Report groups -Force)
        } finally { Close-MggStore -Store $s }
    }
    Land-Evidence $ev 'graph-licensing-groups' 'Entra_LicensingGroupLicense' @([ordered]@{ GroupId = (G 4); SkuId = '11111111-1111-1111-1111-111111111111'; DisabledPlans = '' })
    Land-Evidence $ev 'graph-teams' 'Teams_Team' @([ordered]@{ id = (G 5); displayName = 'Empty But Owned' })
    Land-Evidence $ev 'spo-site-web' 'Spo_SiteWeb' @([ordered]@{ SiteId = 's1'; SiteUrl = 'https://contoso.example/sites/ownerless'; State = 'Active'; GroupId = (G 7); Title = 'Ownerless Big'; Language = 1033; Created = '2020-01-01'; LastItemModifiedDate = '2026-01-01' })
    $abU = (Q $ev "SELECT Detail, WhatToDo FROM Group_ActionAll WHERE Rule = 'ABANDONED' AND ObjectKey = '$(G 4)'")[0]
    $emU = (Q $ev "SELECT Detail, WhatToDo FROM Group_ActionAll WHERE Rule = 'EMPTY' AND ObjectKey = '$(G 5)'")[0]
    $ntU = (Q $ev 'SELECT Checked, NotChecked FROM Group_UsedForNote')[0]
    Check 'H7 a licence assigned to g04: ABANDONED says it is used (1 licence(s) assigned), no "no use found", and the advice is "Do not delete it"' ($abU.Detail -like '*it is used: 1 licence(s) assigned*' -and $abU.Detail -notlike '*no use found*' -and $abU.WhatToDo -like 'Do not delete it*') "$($abU.Detail) / $($abU.WhatToDo)"
    Check 'H8 a team on g05: EMPTY says a team is built on it and advises against deleting it' ($emU.Detail -like '*a team is built on it (Empty But Owned)*' -and $emU.WhatToDo -like 'Do not delete it*') "$($emU.Detail) / $($emU.WhatToDo)"
    Check 'H9 the sources that have landed are now checked (licence, site, team); the directory role feed has not: still named as not checked' ($ntU.Checked -like '*licence, site, team*' -and $ntU.NotChecked -like 'directory role, application assignment*' -and $ntU.NotChecked -notlike '*licence*') "$($ntU.Checked) | $($ntU.NotChecked)"
    Check 'H10 control: a site on another group (g07) changes nothing for g04 or g05 and g07''s own row exists' ((N $ev "SELECT COUNT(*) AS N FROM Group_UsedFor WHERE Use = 'Site' AND GroupKey = '$(G 7)'") -eq 1 -and (N $ev "SELECT COUNT(*) AS N FROM Group_UsedFor WHERE Use = 'Site' AND GroupKey IN ('$(G 4)', '$(G 5)')") -eq 0 -and $abU.Detail -like '*licence*')
    # ================================================================ O  one owner count: people only, applications counted apart, "owned by an application" is a state not a zero
    $oc2 = Join-Path (Split-Path -Parent $two) 'ownercount.db'; Copy-Item -LiteralPath $two -Destination $oc2 -Force
    $before = @(Q $oc2 "SELECT PersonName, OwnerCount, IsSoleOwner FROM Group_Ownership WHERE ObjectKey = '$(G 19)'")
    Check 'O1 before: Fresh Group (g19) has one owner, bob, who is alone: OwnerCount 1, IsSoleOwner 1' ($before.Count -eq 1 -and [int]$before[0].OwnerCount -eq 1 -and [int]$before[0].IsSoleOwner -eq 1)
    $s0 = Open-MggStore -Path $oc2 -DriverPath $DriverPath
    try {
        # an application becomes the second owner of g19; the only owner of g02 (All Staff) becomes an application
        $null = Invoke-MggNonQuery -Store $s0 -Sql "INSERT INTO Entra_GroupOwner (GroupId, OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled, _LoadId, _ItemKey, _CollectedUtc) SELECT GroupId, 'f0000000-0000-0000-0000-000000000001', 'servicePrincipal', 'Contoso Robot', NULL, 1, _LoadId, _ItemKey, _CollectedUtc FROM Entra_GroupOwner WHERE GroupId = '$(G 19)' LIMIT 1"
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Entra_GroupOwner SET OwnerType = 'servicePrincipal' WHERE GroupId = '$(G 2)'"
        $null = @(Update-MggKeptResults -Store $s0 -Report groups -Force)
    } finally { Close-MggStore -Store $s0 }
    $g19 = @(Q $oc2 "SELECT PersonName, OwnerCount, IsSoleOwner FROM Group_Ownership WHERE ObjectKey = '$(G 19)'")
    Check 'O2 with an application as second owner of g19 the person bob is counted alone as a person (OwnerCount 1) but no longer the sole owner (IsSoleOwner 0): losing bob leaves the application' ($g19.Count -eq 1 -and [int]$g19[0].OwnerCount -eq 1 -and [int]$g19[0].IsSoleOwner -eq 0)
    $i2 = (Q $oc2 "SELECT Owners, PeopleOwners, OtherOwners, OwnerState FROM Group_Inventory WHERE GroupKey = '$(G 2)'")[0]
    Check 'O3 g02 owned only by an application is OWNED, not a zero and not ownerless: Owners 1 = PeopleOwners 0 + OtherOwners 1, OwnerState Owned by applications only, no row in Group_Ownership, and no NOOWNER finding' ([int]$i2.Owners -eq 1 -and [int]$i2.PeopleOwners -eq 0 -and [int]$i2.OtherOwners -eq 1 -and $i2.OwnerState -ceq 'Owned by applications only' -and (N $oc2 "SELECT COUNT(*) AS N FROM Group_Ownership WHERE ObjectKey = '$(G 2)'") -eq 0 -and (N $oc2 "SELECT COUNT(*) AS N FROM Group_ActionAll WHERE ObjectKey = '$(G 2)' AND Rule = 'NOOWNER'") -eq 0) ($i2 | ConvertTo-Json -Compress)
    Check 'O4 control: every group has PeopleOwners + OtherOwners = Owners (no owner is lost or counted twice)' ((N $oc2 'SELECT COUNT(*) AS N FROM Group_Inventory WHERE PeopleOwners + OtherOwners <> Owners') -eq 0 -and (N $oc2 'SELECT COUNT(*) AS N FROM Group_Inventory WHERE Owners > 0') -ge 10)
function Shift-Feeds([string]$Db, [string[]]$Feeds) {
        $s0 = Open-MggStore -Path $Db -DriverPath $DriverPath
        try { $in = ($Feeds | ForEach-Object { "'$_'" }) -join ', '; $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days') WHERE Feed IN ($in)" } finally { Close-MggStore -Store $s0 }
    }
    # ================================================================ Y  evidence is dated, and old evidence never makes a rule certain
    function Cells2($rows) { (@($rows | ForEach-Object { "$($_.Feed):$($_.State)" }) -join ',') }
    $yo = Join-Path (Split-Path -Parent $two) 'evold.db'; Copy-Item -LiteralPath $ev -Destination $yo -Force
    Shift-Feeds $yo @('graph-teams')
    $s0 = Open-MggStore -Path $yo -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s0 -Report groups -Force) } finally { Close-MggStore -Store $s0 }
    $es = Cells2 (Q $yo 'SELECT Feed, State FROM Group_EvidenceState ORDER BY Feed')
    Check 'Y1 Group_EvidenceState: the team data (100 days older than the rest) is Old, the others Current, each with a date of its own' ($es -ceq 'graph-directory-role-assignments:Current,graph-licensing-groups:Current,graph-teams:Old,spo-site-web:Current' -and (Q $yo "SELECT Text FROM Group_EvidenceState WHERE Feed = 'graph-teams'")[0].Text -match '^team data as of \d{4}-\d\d-\d\d \(old\)$') $es
    $dd = (Q $yo 'SELECT EvidenceText, OldEvidence, NotCollected FROM Group_DataDate')[0]
    Check 'Y2 Group_DataDate names every evidence feed with its own date: "team data as of ... (old)" among them, OldEvidence "team data"' ($dd.EvidenceText -match 'licence assignment data as of \d{4}-\d\d-\d\d; site data as of \d{4}-\d\d-\d\d; team data as of \d{4}-\d\d-\d\d \(old\); directory role data as of' -and $dd.OldEvidence -ceq 'team data')
    $abO = (Q $yo "SELECT Detail, WhatToDo FROM Group_ActionAll WHERE Rule = 'ABANDONED' AND ObjectKey = '$(G 4)'")[0]
    Check 'Y3 ABANDONED (g04) on old team data says the evidence is old, with the date, and still says "it is used" or "no use found" with Check first / Do not delete: never a certain delete' ($abO.Detail -match 'the evidence is old, so it may have changed since: team data as of \d{4}-\d\d-\d\d \(old\)' -and $abO.WhatToDo -match '^(Check first|Do not delete)')
    Check 'Y4 control: with current evidence the same finding does not say the evidence is old' ($abU.Detail -notlike '*the evidence is old*' -and (Q $two "SELECT Detail FROM Group_ActionAll WHERE Rule = 'ABANDONED'")[0].Detail -notlike '*the evidence is old*')
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ''
Write-Host "Test-GroupReport: $script:pass passed, $script:fail failed"
exit $script:fail
