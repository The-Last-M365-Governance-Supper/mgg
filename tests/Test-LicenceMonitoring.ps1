<#
.SYNOPSIS  Tests of the group-based licensing monitoring of reports\licences\views.sql: Licence_Reconcile (one case per bucket, alone and combined), the rules built on it,
           Licence_Projection (states, run-out arithmetic with and without reclaim, utilisation), Licence_GroupHistory, Licence_Product and product names, entity labels,
           Licence_Group member kinds, Licence_ActionEntity, rule titles, and the empty-feed case. Invented rows only (contoso), temporary databases.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, reports\licences, the SQLite driver in lib\sqlite.
WRITES: temporary databases and configs under $env:TEMP, removed at the end.
Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
#>
[CmdletBinding()]
param([string]$DriverPath)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-licmon-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$GB = 1073741824L
function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
function Land($s, [string]$Feed, [hashtable]$Tables, [datetime]$When) {
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
    foreach ($t in $Tables.Keys) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $Tables[$t]) -LoadId $id -NowUtc $When }
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
    $null = Update-MggCurrentView -Store $s -Feed $Feed
}
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Cells($rows, [string[]]$f) { (@($rows | ForEach-Object { $o = $_; ($f | ForEach-Object { [string]$o.$_ }) -join ':' }) -join ',') }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $st = Open-MggStore -Path $Db -DriverPath $DriverPath
    try { $null = Mgg.Materialize\Import-MggSetupTable -Store $st -Path $f } finally { Close-MggStore -Store $st }
}
function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = (Join-Path $root 'reports') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report licences 2>&1 | Out-String
    $o2 = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report licences -RefreshKept 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o + $o2 }
}
function Sku($id, $part, $enabled, $consumed) { [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = "{`"enabled`":$enabled,`"warning`":0,`"suspended`":0,`"lockedOut`":0}"; consumedUnits = $consumed; servicePlans = '[]' } }
function Gd([string]$p, [int]$n) { '{0}-0000-0000-0000-{1:D12}' -f $p, $n }
function Reg($s) {
    Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
    Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
    Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
    Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
    Register-MggFeed -Store $s -Name 'exo-mailboxes' -Shape sweep -Connector exo -CadenceMinutes 1440 -Tables 'Exo_Mailbox'
}
function Refresh([string]$Db) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Update-MggKeptResults -Store $st -Report licences -Force } finally { Close-MggStore -Store $st } }
function Exec([string]$Db, [string]$Sql) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $st -Sql $Sql } finally { Close-MggStore -Store $st } }
function Sc($rows, [string]$col, [string]$val) { @($rows | Where-Object { [string]$_.$col -eq $val })[0] }

# the two dimensions (Licence_Product, Licence_Person): one row per key, and every key of every other licences view is in them. The views are enumerated from views.sql, so a new view is covered.
function Test-Dimensions([string]$Db, [string]$Label) {
    $names = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\licences\views.sql')), '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    $np = (QOn $Db 'SELECT COUNT(*) AS N, COUNT(DISTINCT SkuId) AS D, COUNT(DISTINCT lower(SkuId)) AS L FROM Licence_Product')[0]
    $pp = (QOn $Db 'SELECT COUNT(*) AS N, COUNT(DISTINCT UserId) AS D FROM Licence_Person')[0]
    Check "$Label Licence_Product: exactly one row per SkuId (no duplicate, also ignoring case), no empty SkuId" ($np.N -eq $np.D -and $np.N -eq $np.L -and (QOn $Db "SELECT COUNT(*) AS N FROM Licence_Product WHERE SkuId IS NULL OR SkuId = ''")[0].N -eq 0) "$($np.N) $($np.D) $($np.L)"
    Check "$Label Licence_Person: exactly one row per UserId (lower-cased), no empty UserId" ($pp.N -eq $pp.D -and (QOn $Db "SELECT COUNT(*) AS N FROM Licence_Person WHERE UserId IS NULL OR UserId = '' OR UserId <> lower(UserId)")[0].N -eq 0) "$($pp.N) $($pp.D)"
    $missS = @(); $missU = @(); $checked = 0
    foreach ($v in $names) {
        if ($v -in 'Licence_Product', 'Licence_Person') { continue }
        $cols = @((QOn $Db "SELECT name FROM pragma_table_info('$v')") | ForEach-Object { $_.name })
        if ($cols -contains 'SkuId') { $checked++; $n = (QOn $Db "SELECT COUNT(*) AS N FROM $v WHERE SkuId IS NOT NULL AND SkuId <> '' AND lower(SkuId) NOT IN (SELECT lower(SkuId) FROM Licence_Product)")[0].N; if ($n -ne 0) { $missS += "$v=$n" } }
        if ($cols -contains 'UserId') { $checked++; $n = (QOn $Db "SELECT COUNT(*) AS N FROM $v WHERE UserId IS NOT NULL AND UserId <> '' AND lower(UserId) NOT IN (SELECT UserId FROM Licence_Person)")[0].N; if ($n -ne 0) { $missU += "$v=$n" } }
    }
    $n = (QOn $Db "SELECT COUNT(*) AS N FROM Licence_Action WHERE ObjectType = 'Licence' AND lower(ObjectKey) NOT IN (SELECT lower(SkuPartNumber) FROM Licence_Product WHERE SkuPartNumber IS NOT NULL UNION SELECT lower(SkuId) FROM Licence_Product)")[0].N; if ($n -ne 0) { $missS += "Licence_Action=$n" }
    $n = (QOn $Db "SELECT COUNT(*) AS N FROM Licence_Action WHERE ObjectType = 'User' AND lower(ObjectKey) NOT IN (SELECT UserId FROM Licence_Person)")[0].N; if ($n -ne 0) { $missU += "Licence_Action=$n" }
    $n = (QOn $Db "SELECT COUNT(*) AS N FROM Entra_LicensingGroupMember_Current WHERE ODataType = '#microsoft.graph.user' AND lower(MemberId) NOT IN (SELECT UserId FROM Licence_Person)")[0].N; if ($n -ne 0) { $missU += "group members=$n" }
    $n = (QOn $Db "SELECT COUNT(*) AS N FROM Licence_DoNotDelete WHERE MatchedId IS NOT NULL AND lower(MatchedId) NOT IN (SELECT UserId FROM Licence_Person)")[0].N; if ($n -ne 0) { $missU += "do-not-delete=$n" }
    Check "$Label every SkuId of every licences view ($checked key checks over the views of views.sql) is in Licence_Product, licence findings name a product" ($missS.Count -eq 0 -and $checked -ge 10) ($missS -join ',')
    Check "$Label every UserId of every licences view, finding, do-not-delete match and group member is in Licence_Person" ($missU.Count -eq 0) ($missU -join ',')
    Write-Host "INFO  $Label dimensions: Licence_Product $($np.N) rows, Licence_Person $($pp.N) rows"
}

try {
    # ============================================================ the fixture: one SKU per case, so one store serves every case
    $T0 = [datetime]::UtcNow.AddHours(-2)
    $offs = -28, -21, -14, -7, -3, -2, -1, 0
    function Const($c) { , @($c, $c, $c, $c, $c, $c, $c, $c) }
    function Wk($a, $b, $c, $d, $e) { , @($a, $b, $c, $d, $null, $null, $null, $e) }
    $skuDef = [ordered]@{}; $skuN = 0
    function Def([string]$name, $enabled, $series) { $script:skuN++; $skuDef[$name] = @{ Id = (Gd 'aaaaaaaa' $script:skuN); Enabled = $enabled; Series = $series } }
    $users = [ordered]@{}; $ul = [System.Collections.Generic.List[object]]::new(); $gRows = @(); $glRows = @(); $gmRows = @(); $grp = @{}; $disabledUsers = @{}
    function NU([string]$n) { if (-not $users.Contains($n)) { $users[$n] = (Gd 'cccccccc' ($users.Count + 1)) }; $users[$n] }
    function GID([string]$n) { if (-not $grp.ContainsKey($n)) { $grp[$n] = (Gd 'bbbbbbbb' ($grp.Count + 1)) }; $grp[$n] }
    function A([string]$u, [string]$sku, [string]$g = '', [string]$state = 'Active', [string]$err = $null) {
        $ul.Add([ordered]@{ UserId = (NU $u); UserPrincipalName = "$u@contoso.com"; SkuId = $skuDef[$sku].Id; AssignedByGroup = $(if ($g) { GID $g } else { $null }); State = $state; Error = $err; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' })
    }
    function G([string]$name, [string]$sku, [string[]]$members = @(), [string]$dis = '') {
        $script:gRows += [ordered]@{ GroupId = (GID $name); DisplayName = "LIC-$name"; Criteria = ''; GroupTypes = ''; MembershipRule = $null; LicenseProcessingState = 'ProcessingComplete'; OnPremisesSyncEnabled = $null }
        if ($sku) { $script:glRows += [ordered]@{ GroupId = (GID $name); SkuId = $skuDef[$sku].Id; DisabledPlans = $dis } }
        foreach ($m in $members) { $script:gmRows += [ordered]@{ GroupId = (GID $name); MemberId = (NU $m); ODataType = '#microsoft.graph.user' } }
    }
    # reconcile cases (consumed is set per case)
    foreach ($c in @(@('REC_VIA', 10, 3), @('REC_DIRECT', 10, 2), @('REC_DUP', 100, 20), @('REC_UNLISTED', 10, 2), @('REC_MISSING', 2, 2), @('REC_STALE', 10, 2), @('REC_UNEXP_POS', 10, 5),
                     @('REC_UNEXP_NEG', 10, 1), @('REC_ERRHOLD', 10, 1), @('REC_NONE', 10, 0), @('REC_COMBINED', 20, 12), @('PLAN_DIFF', 5, 0), @('PLAN_SAME', 5, 0))) { Def $c[0] $c[1] (Const $c[2]) }
    G 'G1' 'REC_VIA' @('a1', 'a2', 'a3'); foreach ($u in 'a1', 'a2', 'a3') { A $u 'REC_VIA' 'G1' }
    $gmRows += [ordered]@{ GroupId = (GID 'G1'); MemberId = (Gd 'dddddddd' 1); ODataType = '#microsoft.graph.group' }       # a nested group
    $gmRows += [ordered]@{ GroupId = (GID 'G1'); MemberId = (Gd 'dddddddd' 2); ODataType = '#microsoft.graph.device' }      # a device
    $disabledUsers['a3'] = 1
    A 'd1' 'REC_DIRECT'; A 'd2' 'REC_DIRECT'
    $dup = 1..20 | ForEach-Object { "b$_" }; G 'G3' 'REC_DUP' $dup; foreach ($u in $dup) { A $u 'REC_DUP' 'G3' }; A 'b1' 'REC_DUP'
    A 'x1' 'REC_UNLISTED' 'GX'; A 'x2' 'REC_UNLISTED' 'GX'
    G 'G5' 'REC_MISSING' @('m1', 'm2', 'm3', 'm4'); A 'm1' 'REC_MISSING' 'G5'; A 'm2' 'REC_MISSING' 'G5'; A 'm3' 'REC_MISSING' 'G5' 'Error' 'CountViolation'
    G 'G6' 'REC_STALE' @('s1'); A 's1' 'REC_STALE' 'G6'; A 's2' 'REC_STALE' 'G6'
    G 'G7' 'REC_UNEXP_POS' @('p1', 'p2'); A 'p1' 'REC_UNEXP_POS' 'G7'; A 'p2' 'REC_UNEXP_POS' 'G7'
    G 'G8' 'REC_UNEXP_NEG' @('n1', 'n2', 'n3'); foreach ($u in 'n1', 'n2', 'n3') { A $u 'REC_UNEXP_NEG' 'G8' }
    G 'G9' 'REC_ERRHOLD' @('h1'); A 'h1' 'REC_ERRHOLD' 'G9' 'ActiveWithError' 'MutuallyExclusiveViolation'
    G 'G11' 'REC_COMBINED' @('c1', 'c2', 'c3', 'c4', 'c5', 'c6', 'c7', 'c8')
    foreach ($u in 'c1', 'c2', 'c3', 'c4', 'c5') { A $u 'REC_COMBINED' 'G11' }; A 'c5' 'REC_COMBINED'; A 'c6' 'REC_COMBINED'; A 'c7' 'REC_COMBINED' 'G11' 'Error' 'CountViolation'
    A 'z1' 'REC_COMBINED' 'G11'; A 'x3' 'REC_COMBINED' 'GX'; A 'd3' 'REC_COMBINED'; A 'e1' 'REC_COMBINED' 'G11' 'Error' 'CountViolation'
    # plans: two groups give PLAN_DIFF with different switched-off plans, two give PLAN_SAME with the same plans in another order
    $p1 = Gd 'eeeeeeee' 1; $p2 = Gd 'eeeeeeee' 2
    G 'GP1' 'PLAN_DIFF' @() "$p1;$p2"; G 'GP2' 'PLAN_DIFF' @() ''; G 'GP3' 'PLAN_SAME' @() "$p1;$p2"; G 'GP4' 'PLAN_SAME' @() "$p2;$p1"
    G 'GEMPTY' $null @('q1')                                                                         # a listed group that gives no licence
    # new licences: only in the newest load
    Def 'NEW_NOGRP' 10 @($null, $null, $null, $null, $null, $null, $null, 4); Def 'NEW_GRP' 10 @($null, $null, $null, $null, $null, $null, $null, 4); G 'GN' 'NEW_GRP' @()
    # projection cases. Loads at -28, -21, -14, -7 and 0 days are weekly
    Def 'PROJ_OK' 200 (Wk 100 110 120 130 140); Def 'PROJ_ODD' 300 (Wk 100 110 120 130 160); Def 'PROJ_SHORT' 100 @($null, $null, $null, 10, $null, $null, $null, 20)
    Def 'PROJ_FEWLOADS' 100 @(10, $null, 20, $null, $null, $null, $null, 30); Def 'PROJ_MINDAYS' 100 @($null, $null, $null, $null, 10, 11, 12, 13)
    Def 'PROJ_FLAT' 100 (Wk 50 50 50 50 50); Def 'PROJ_SHRINK' 200 (Wk 100 95 90 85 80); Def 'PROJ_UNLIM' 1000000 (Wk 10 20 30 40 50); Def 'PROJ_NOUNITS' 0 (Wk 1 2 3 4 5)
    Def 'PROJ_NEAR' 1000 (Wk 998 998 998 998 998); Def 'PROJ_NEAR2' 10000 (Wk 9996 9996 9996 9996 9996); Def 'PROJ_FULL' 50 (Wk 50 50 50 50 50)
    Def 'PROJ_OUT' 200 (Wk 190 195 200 205 210); Def 'PROJ_NOPRICE' 100 (Wk 10 12 14 16 18)
    A 'ghost' 'PROJ_FLAT'                                                                                   # a holder the users feed does not have
    foreach ($u in 'r1', 'r2', 'r3', 'r4') { A $u 'PROJ_OK'; $disabledUsers[$u] = 1 }                    # four disabled accounts with no mailbox: Certain reclaim seats

    $dbm = Join-Path $tmp 'main\mgg.db'
    function New-MainStore([string]$Path) {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        try {
            Reg $s
            for ($i = 0; $i -lt $offs.Count; $i++) {
                $rows = @(); foreach ($n in $skuDef.Keys) { $v = $skuDef[$n].Series[$i]; if ($null -ne $v) { $rows += (Sku $skuDef[$n].Id $n $skuDef[$n].Enabled $v) } }
                Land $s 'graph-licenses' @{ Entra_License = $rows } $T0.AddDays($offs[$i])
            }
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = @($ul) } $T0
            Land $s 'graph-licensing-groups' @{ Entra_LicensingGroup = $gRows; Entra_LicensingGroupLicense = $glRows; Entra_LicensingGroupMember = $gmRows } $T0
            $us = @(); foreach ($k in $users.Keys) { if ($k -eq 'ghost') { continue }; $us += [ordered]@{ Id = $users[$k]; UserPrincipalName = "$k@contoso.com"; DisplayName = $(if ($k -in 'b1', 'b2') { 'Same Name' } else { "Name $k" }); Department = 'Finance'; UserType = 'Member'; AccountEnabled = $(if ($disabledUsers.ContainsKey($k)) { 0 } else { 1 }) } }
            Land $s 'graph-users' @{ Entra_User = $us } $T0
            Land $s 'exo-mailboxes' @{ Exo_Mailbox = @([ordered]@{ ExternalDirectoryObjectId = (NU 'someone'); UserPrincipalName = 'someone@contoso.com'; PrimarySmtpAddress = 'someone@contoso.com'; DisplayName = 'x'; RecipientTypeDetails = 'UserMailbox'; Alias = 'someone'; ArchiveStatus = 'None'; ArchiveGuid = '0'; LitigationHoldEnabled = 0 }) } $T0
        } finally { Close-MggStore -Store $s }
    }
    function EntityStub([bool]$All) {
        $sql = "DROP VIEW IF EXISTS Mgg_ObjectEntity; CREATE VIEW Mgg_ObjectEntity AS SELECT 'identity' AS Pack, 'User' AS ObjectType, '$($users['a1'])' AS ObjectKey, 'x' AS ObjectName, 'Legal' AS Entity, 'Corporate' AS EntityGroup, '2 Own attribute' AS Confidence, 'x' AS Source, 'x' AS Detail"
        if ($All) { $sql += " UNION ALL SELECT 'identity', 'User', '$($users['a2'])', 'x', NULL, NULL, '6 Unmapped', 'x', 'x' UNION ALL SELECT 'identity', 'User', '$($users['a3'])', 'x', NULL, NULL, '7 Unknown', 'x', 'x'" }
        Exec $dbm $sql
    }
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbm)
    New-MainStore $dbm
    Csv $dbm 'LicencePrice' "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nPROJ_OK,100,EUR,`r`nPROJ_ODD,50,EUR,`r`nREC_VIA,10,EUR,`r`n"
    Csv $dbm 'LicenceProduct' "SkuPartNumber,ProductName`r`n rec_via ,Via Product`r`nPROJ_OK,`r`n"
    Csv $dbm 'DoNotDelete' "Kind,Value,Scope,RequestedByEntity,Reason,Reference,DecidedBy,DecidedOn,ReviewOn`r`nUserPrincipalName,a1@contoso.com,Licence,Finance,Shared,REQ-1,A,2026-01-01,2030-01-01`r`n"
    $r = Install $dbm
    Check 'M0 the report installs with the new views, every view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    # entity dimension stub (the engine builds the real one from the identity and groups packs): a1 Legal, a2 unmapped, a3 unknown; everyone else is not in it
    EntityStub $true
    Refresh $dbm

    # ============================================================ M1 reconciliation, one case per bucket
    $rc = QOn $dbm 'SELECT * FROM Licence_Reconcile'
    function RC($n) { Sc $rc 'SkuPartNumber' $n }
    function Cl($n, [string[]]$f) { Cells @(RC $n) $f }
    Check 'M1 every licence in the pool has one row; no row has an empty SKU' ($rc.Count -eq $skuDef.Count -and @($rc | Where-Object { -not $_.SkuId }).Count -eq 0) "$($rc.Count) vs $($skuDef.Count)"
    Check 'M1 Explained + Unexplained = Consumed in every row' (@($rc | Where-Object { $_.Explained + $_.Unexplained -ne [int]$_.ConsumedUnits }).Count -eq 0)
    Check 'M1 via group only: 3 holders of a group that lists them, nothing else; Group only, no finding' ((Cl 'REC_VIA' 'UsersViaGroup', 'DirectOnly', 'DirectAndGroup', 'ViaUnlistedGroup', 'MembersWithoutLicence', 'LicensedNotMember', 'Explained', 'Unexplained', 'AssignmentModel', 'FindingCount') -eq '3:0:0:0:0:0:3:0:Group only:0') (Cl 'REC_VIA' 'UsersViaGroup', 'Explained', 'AssignmentModel')
    Check 'M1 a clean group-only licence says so in words' ((RC 'REC_VIA').Finding -like 'No finding: given through groups only*')
    Check 'M1 direct only: 2 holders, Direct only' ((Cl 'REC_DIRECT' 'UsersViaGroup', 'DirectOnly', 'DirectAndGroup', 'Explained', 'Unexplained', 'AssignmentModel', 'GroupsAssigning') -eq '0:2:0:2:0:Direct only:0')
    Check 'M1 direct and group: 19 through the group, 1 with both routes (counted once); 5 percent still Group only; the direct assignment is the finding' ((Cl 'REC_DUP' 'UsersViaGroup', 'DirectAndGroup', 'DirectOnly', 'Explained', 'Unexplained', 'AssignmentModel', 'FindingCount') -eq '19:1:0:20:0:Group only:1' -and (RC 'REC_DUP').Finding -like '1 direct assignment*1 of them also through a group*') (Cl 'REC_DUP' 'UsersViaGroup', 'DirectAndGroup', 'Finding')
    Check 'M1 via an unlisted group: 2 holders in ViaUnlistedGroup, a finding on a group-only licence' ((Cl 'REC_UNLISTED' 'UsersViaGroup', 'ViaUnlistedGroup', 'Explained', 'Unexplained', 'AssignmentModel', 'FindingCount') -eq '0:2:2:0:Group only:1' -and (RC 'REC_UNLISTED').Finding -like '*not on the list of licensing groups*')
    Check 'M1 members without a licence: 4 members, 2 hold; 1 in error CountViolation, 1 with no assignment; the pool is empty and the text says what Entra ID does' ((Cl 'REC_MISSING' 'GroupMembers', 'UsersViaGroup', 'MembersWithoutLicence', 'MembersInError', 'MembersNoAssignment', 'MemberErrorTop', 'PoolEmpty', 'Unexplained') -eq '4:2:2:1:1:CountViolation:1:0' -and (RC 'REC_MISSING').Finding -like '*Entra ID removes the licence from no one*new group members get none*error state*') (Cl 'REC_MISSING' 'MembersWithoutLicence', 'Finding')
    Check 'M1 holder who is not a member: LicensedNotMember 1, still counted in the 2 holders; a finding' ((Cl 'REC_STALE' 'UsersViaGroup', 'LicensedNotMember', 'Explained', 'Unexplained', 'FindingCount') -eq '2:1:2:0:1' -and (RC 'REC_STALE').Finding -like '1 holder gets it through a licensing group they are not a member of*')
    Check 'M1 unexplained, signed: consumed 5 with 2 holders is +3; consumed 1 with 3 holders is -2; both never hidden' ((Cl 'REC_UNEXP_POS' 'Explained', 'Unexplained') -eq '2:3' -and (Cl 'REC_UNEXP_NEG' 'Explained', 'Unexplained') -eq '3:-2' -and (RC 'REC_UNEXP_POS').Finding -like 'Unexplained +3*' -and (RC 'REC_UNEXP_NEG').Finding -like 'Unexplained -2*more holders than units*')
    Check 'M1 ActiveWithError holds a unit by default (Microsoft counts it): holder 1, no member without a licence' ((Cl 'REC_ERRHOLD' 'UsersViaGroup', 'MembersWithoutLicence', 'Unexplained') -eq '1:0:0')
    Check 'M1 not assigned: nobody holds it, no group gives it' ((Cl 'REC_NONE' 'Explained', 'Unexplained', 'AssignmentModel', 'FindingCount') -eq '0:0:Not assigned:0')
    Check 'M1 combined: every bucket at once (5 via group incl. 1 stale, 1 both, 2 direct only, 1 unlisted; 2 members lack it, 1 in error; unexplained +3)' ((Cl 'REC_COMBINED' 'UsersViaGroup', 'DirectAndGroup', 'DirectOnly', 'ViaUnlistedGroup', 'LicensedNotMember', 'MembersWithoutLicence', 'MembersInError', 'MembersNoAssignment', 'InErrorNotMember', 'Explained', 'Unexplained', 'AssignmentModel') -eq '5:1:2:1:1:2:1:1:1:9:3:Mixed') (Cl 'REC_COMBINED' 'UsersViaGroup', 'DirectAndGroup', 'DirectOnly', 'ViaUnlistedGroup', 'LicensedNotMember', 'MembersWithoutLicence', 'MembersInError', 'MembersNoAssignment', 'InErrorNotMember', 'Explained', 'Unexplained', 'AssignmentModel')
    Check 'M1 a licence in no group with plain direct holders has no finding' ((RC 'REC_DIRECT').FindingCount -eq 0)

    # ============================================================ M2 rules: fires / does not fire
    $ac = QOn $dbm 'SELECT Rule, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM Licence_Action'
    function Keys($rule) { (@($ac | Where-Object { $_.Rule -eq $rule } | ForEach-Object { $_.ObjectKey } | Sort-Object) -join ',') }
    Check 'M2 new-licence fires for the two licences that are only in the newest load, and for no other' ((Keys 'new-licence') -eq 'NEW_GRP,NEW_NOGRP') (Keys 'new-licence')
    Check 'M2 new-licence text says whether a group gives it' ((@($ac | Where-Object { $_.ObjectKey -eq 'NEW_NOGRP' -and $_.Rule -eq 'new-licence' })[0].Detail) -like '*no licensing group gives it' -and (@($ac | Where-Object { $_.ObjectKey -eq 'NEW_GRP' -and $_.Rule -eq 'new-licence' })[0].Detail) -like '*1 licensing group gives it')
    Check 'M2 new-licence-no-group: not for a new licence that new-licence already reports, not for one with a group; it does fire for PROJ_MINDAYS and PROJ_SHORT (first seen within 30 days, no group)' ((Keys 'new-licence-no-group') -eq 'PROJ_MINDAYS,PROJ_SHORT') (Keys 'new-licence-no-group')
    Check 'M2 group-direct fires for the group-only licence with a direct assignment (REC_DUP) and not for REC_VIA or the mixed one' ((Keys 'group-direct') -eq 'REC_DUP') (Keys 'group-direct')
    Check 'M2 group-members-unlicensed fires for REC_MISSING and REC_COMBINED, not for REC_VIA; the empty-pool text is only on the empty pool' ((Keys 'group-members-unlicensed') -eq 'REC_COMBINED,REC_MISSING' -and (@($ac | Where-Object { $_.Rule -eq 'group-members-unlicensed' -and $_.ObjectKey -eq 'REC_MISSING' })[0].Detail) -like '*The pool is empty: Entra ID removes the licence from no one*' -and (@($ac | Where-Object { $_.Rule -eq 'group-members-unlicensed' -and $_.ObjectKey -eq 'REC_COMBINED' })[0].Detail) -notlike '*pool is empty*') (Keys 'group-members-unlicensed')
    Check 'M2 group-not-member fires for REC_STALE and REC_COMBINED' ((Keys 'group-not-member') -eq 'REC_COMBINED,REC_STALE') (Keys 'group-not-member')
    Check 'M2 unexplained fires for REC_COMBINED, REC_UNEXP_NEG and REC_UNEXP_POS and not for REC_VIA' ((Keys 'unexplained') -like '*REC_COMBINED,REC_UNEXP_NEG,REC_UNEXP_POS*' -and (Keys 'unexplained') -notlike '*REC_VIA*') (Keys 'unexplained')
    Check 'M2 group-plans-differ fires for the licence whose groups switch off different plans, not for the same plans in another order' ((Keys 'group-plans-differ') -eq 'PLAN_DIFF') (Keys 'group-plans-differ')
    Check 'M2 group-plans-disabled fires for each group that switches plans off (GP1, GP3, GP4), not GP2' ((@($ac | Where-Object { $_.Rule -eq 'group-plans-disabled' } | ForEach-Object { $_.ObjectName } | Sort-Object) -join ',') -eq 'LIC-GP1,LIC-GP3,LIC-GP4')
    Check 'M2 group-gives-nothing fires for the listed group that assigns no licence' ((Keys 'group-gives-nothing') -eq (GID 'GEMPTY')) (Keys 'group-gives-nothing')
    $rt = QOn $dbm 'SELECT Rule, Title FROM Licence_Rule'
    Check 'M2 every rule has a Title (24 rules)' ($rt.Count -eq 24 -and @($rt | Where-Object { -not $_.Title }).Count -eq 0) "$($rt.Count)"

    # ============================================================ M3 rules switched off, and settings
    Csv $dbm 'LicenceRule' ("Rule,Enabled,Priority`r`n" + ((@('new-licence', 'new-licence-no-group', 'group-direct', 'group-members-unlicensed', 'group-not-member', 'unexplained', 'group-plans-differ', 'group-plans-disabled', 'group-gives-nothing') | ForEach-Object { "$_,0," }) -join "`r`n") + "`r`n")
    $null = Install $dbm; EntityStub $true; Refresh $dbm
    $ac = QOn $dbm "SELECT Rule FROM Licence_Action WHERE Rule IN ('new-licence', 'new-licence-no-group', 'group-direct', 'group-members-unlicensed', 'group-not-member', 'unexplained', 'group-plans-differ', 'group-plans-disabled', 'group-gives-nothing')"
    Check 'M3 every new rule switched off in LicenceRule.csv gives no finding' ($ac.Count -eq 0) (Cells $ac 'Rule')
    Csv $dbm 'LicenceRule' "Rule,Enabled,Priority`r`nnew-licence,0,`r`n"
    $null = Install $dbm; EntityStub $true; Refresh $dbm
    $ac = QOn $dbm "SELECT Rule, ObjectKey FROM Licence_Action WHERE Rule IN ('new-licence', 'new-licence-no-group') ORDER BY ObjectKey"
    Check 'M3 with new-licence off, new-licence-no-group reports the new licence that has no group too' ((Cells $ac 'Rule', 'ObjectKey') -eq 'new-licence-no-group:NEW_NOGRP,new-licence-no-group:PROJ_MINDAYS,new-licence-no-group:PROJ_SHORT') (Cells $ac 'Rule', 'ObjectKey')
    Csv $dbm 'LicenceRule' "Rule,Enabled,Priority`r`n"
    Csv $dbm 'LicenceSetting' "Setting,Value`r`nReconcileTolerance,2`r`nActiveWithErrorHoldsSeat,0`r`nGroupOnlyDirectPercent,0`r`nProjectionMinLoads,2`r`nProjectionMinDays,3`r`nProjectionWindowDays,10`r`n"
    $null = Install $dbm; EntityStub $true; Refresh $dbm
    $rc2 = QOn $dbm 'SELECT * FROM Licence_Reconcile'
    $rcs = Sc $rc2 'SkuPartNumber' 'REC_ERRHOLD'; $rcd = Sc $rc2 'SkuPartNumber' 'REC_DUP'
    Check 'M3 ActiveWithErrorHoldsSeat = 0: the ActiveWithError member holds no unit, is in error, Unexplained 1' ((Cells @($rcs) 'Explained', 'MembersWithoutLicence', 'MembersInError', 'Unexplained') -eq '0:1:1:1') (Cells @($rcs) 'Explained', 'MembersWithoutLicence', 'MembersInError', 'Unexplained')
    Check 'M3 GroupOnlyDirectPercent = 0: one direct holder in 20 makes REC_DUP Mixed' ($rcd.AssignmentModel -eq 'Mixed')
    $ac = QOn $dbm "SELECT Rule, ObjectKey FROM Licence_Action WHERE Rule = 'unexplained' AND ObjectKey LIKE 'REC%' ORDER BY ObjectKey"
    Check 'M3 ReconcileTolerance = 2: +3 is a finding (REC_COMBINED, REC_UNEXP_POS), -2 and 1 are not' ((Cells $ac 'ObjectKey') -eq 'REC_COMBINED,REC_UNEXP_POS') (Cells $ac 'ObjectKey')
    $st = QOn $dbm 'SELECT Setting, Value, Source FROM Licence_Setting'
    Check 'M3 the settings are in the setting table with their source' ((Sc $st 'Setting' 'ProjectionMinLoads').Value -eq 2 -and (Sc $st 'Setting' 'ProjectionMinLoads').Source -eq 'Setup table' -and (Sc $st 'Setting' 'UnlimitedUnits').Value -eq 1000000 -and (Sc $st 'Setting' 'UnlimitedUnits').Source -eq 'Default')
    $pj2 = QOn $dbm 'SELECT SkuPartNumber, ProjectionState, Loads FROM Licence_Projection'
    Check 'M3 window 10 days, at least 2 loads and 3 days: PROJ_OK is OK on its last 2 loads, PROJ_MINDAYS (3 days) now OK, PROJ_FEWLOADS (1 load in the window) too short' ((Cells @(Sc $pj2 'SkuPartNumber' 'PROJ_OK') 'ProjectionState', 'Loads') -eq 'OK:2' -and (Sc $pj2 'SkuPartNumber' 'PROJ_MINDAYS').ProjectionState -eq 'OK' -and (Sc $pj2 'SkuPartNumber' 'PROJ_FEWLOADS').ProjectionState -eq 'History too short') (Cells $pj2 'SkuPartNumber', 'ProjectionState', 'Loads')
    Csv $dbm 'LicenceSetting' "Setting,Value`r`n"
    $null = Install $dbm; EntityStub $true; Refresh $dbm

    # ============================================================ M4 projection
    $pj = QOn $dbm 'SELECT * FROM Licence_Projection'
    function PJ($n) { Sc $pj 'SkuPartNumber' $n }
    Check 'M4 one row per licence, none with an empty SKU' ($pj.Count -eq $skuDef.Count -and @($pj | Where-Object { -not $_.SkuId }).Count -eq 0)
    $o = PJ 'PROJ_OK'
    Check 'M4 PROJ_OK: 140 of 200, 60 free, utilisation 70.0, growth 10 a week from 5 loads over 28 days' ((Cells @($o) 'PurchasedUnits', 'ConsumedUnits', 'FreeUnits', 'UtilisationPercent', 'Loads', 'HistoryDays', 'ConsumedPerWeek', 'ProjectionState') -eq '200:140:60:70:5:28:10:OK') (Cells @($o) 'PurchasedUnits', 'ConsumedUnits', 'FreeUnits', 'UtilisationPercent', 'Loads', 'HistoryDays', 'ConsumedPerWeek', 'ProjectionState')
    $last = [datetime]::Parse([string]$o.LastLoadedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
    Check 'M4 run-out date: 60 free at 10 a week = 6 weeks = 42 days after the newest load; 6.0 weeks' ($o.RunOutDate -eq $last.AddDays(42).ToString('yyyy-MM-dd') -and $o.WeeksToRunOut -eq 6) "$($o.RunOutDate) $($last.ToString('o'))"
    Check 'M4 with the 4 certain reclaim seats: (60 + 4) / 10 weeks = 44.8 days, 45 days; gained 3 days' ($o.CertainSeats -eq 4 -and $o.RunOutDateAfterReclaim -eq $last.AddDays(45).ToString('yyyy-MM-dd') -and $o.DaysGainedByReclaim -eq 3) (Cells @($o) 'CertainSeats', 'RunOutDateAfterReclaim', 'DaysGainedByReclaim')
    Check 'M4 units to buy at 13, 26, 52 weeks: 140 + 130 - 200 = 70, 200, 460; cost at 100 EUR a seat 7000, 20000, 46000' ((Cells @($o) 'UnitsToBuy3M', 'UnitsToBuy6M', 'UnitsToBuy12M', 'Cost3M', 'Cost6M', 'Cost12M', 'Currency') -eq '70:200:460:7000:20000:46000:EUR') (Cells @($o) 'UnitsToBuy3M', 'UnitsToBuy6M', 'UnitsToBuy12M', 'Cost3M', 'Cost6M', 'Cost12M')
    $d = PJ 'PROJ_ODD'
    Check 'M4 least squares, not two points: 100 110 120 130 160 gives 14 a week (the end points would say 15); 140 free = 70 days' ($d.ConsumedPerWeek -eq 14 -and $d.RunOutDate -eq $last.AddDays(70).ToString('yyyy-MM-dd')) (Cells @($d) 'ConsumedPerWeek', 'RunOutDate')
    $x = PJ 'PROJ_NOPRICE'
    Check 'M4 a licence with no price: units to buy given, cost NULL (not 0), NotPricedReason says why' ($x.ProjectionState -eq 'OK' -and $null -ne $x.UnitsToBuy12M -and $null -eq $x.Cost12M -and $null -eq $x.Cost3M -and $x.NotPricedReason -like 'No price*') (Cells @($x) 'ProjectionState', 'UnitsToBuy12M', 'Cost12M', 'NotPricedReason')
    Check 'M4 already out of seats (210 of 200): OK, run-out is the newest load, 0 weeks' ((PJ 'PROJ_OUT').ProjectionState -eq 'OK' -and (PJ 'PROJ_OUT').RunOutDate -eq $last.ToString('yyyy-MM-dd') -and (PJ 'PROJ_OUT').WeeksToRunOut -eq 0)
    $stt = (@('PROJ_SHORT', 'PROJ_FEWLOADS', 'PROJ_MINDAYS', 'PROJ_FLAT', 'PROJ_SHRINK', 'PROJ_UNLIM', 'PROJ_NOUNITS') | ForEach-Object { (PJ $_).ProjectionState }) -join '|'
    Check 'M4 states: too short (2 loads), too short (3 loads), too short (4 loads over 3 days), not growing, shrinking, unlimited (1,000,000 units), no purchased units' ($stt -eq 'History too short|History too short|History too short|Not growing|Shrinking|Unlimited or not counted|Unlimited or not counted') $stt
    $bad = @($pj | Where-Object { $_.ProjectionState -ne 'OK' -and ($null -ne $_.RunOutDate -or $null -ne $_.RunOutDateAfterReclaim -or $null -ne $_.DaysGainedByReclaim -or $null -ne $_.UnitsToBuy3M -or $null -ne $_.UnitsToBuy12M -or $null -ne $_.Cost12M -or $null -ne $_.WeeksToRunOut -or $null -ne $_.CertainSeats) })
    Check 'M4 every projected column is NULL unless the state is OK' ($bad.Count -eq 0) (Cells $bad 'SkuPartNumber')
    Check 'M4 history too short has no growth figure; not growing and shrinking keep it' ($null -eq (PJ 'PROJ_SHORT').ConsumedPerWeek -and (PJ 'PROJ_SHRINK').ConsumedPerWeek -eq -5 -and (PJ 'PROJ_FLAT').ConsumedPerWeek -eq 0)
    Check 'M4 utilisation is rounded down: 998 of 1000 is 99.8, 9996 of 10000 is 99.9 (not 100), 50 of 50 is 100' ((PJ 'PROJ_NEAR').UtilisationPercent -eq 99.8 -and (PJ 'PROJ_NEAR2').UtilisationPercent -eq 99.9 -and (PJ 'PROJ_FULL').UtilisationPercent -eq 100 -and $null -eq (PJ 'PROJ_NOUNITS').UtilisationPercent)
    Check 'M4 the state has a sentence' (@($pj | Where-Object { -not $_.StateDetail }).Count -eq 0)

    # ============================================================ M5 product names, the dimension, entity labels
    $pd = QOn $dbm 'SELECT * FROM Licence_Product'
    Check 'M5 Licence_Product: one row per SKU, none with an empty SKU, ProductName never empty' ($pd.Count -eq $skuDef.Count -and @($pd | Where-Object { -not $_.SkuId -or -not $_.ProductName }).Count -eq 0) "$($pd.Count)"
    $pv = Sc $pd 'SkuPartNumber' 'REC_VIA'; $po = Sc $pd 'SkuPartNumber' 'PROJ_OK'
    Check 'M5 a mapped part number (case and spaces ignored) shows the mapped name with source Mapping; a row with an empty name is ignored: part number, source Part number' ($pv.ProductName -eq 'Via Product' -and $pv.ProductNameSource -eq 'Mapping' -and $po.ProductName -eq 'PROJ_OK' -and $po.ProductNameSource -eq 'Part number') (Cells @($pv, $po) 'ProductName', 'ProductNameSource')
    Check 'M5 priced Yes/No, group count, class' ($pv.Priced -eq 'Yes' -and (Sc $pd 'SkuPartNumber' 'REC_DIRECT').Priced -eq 'No' -and $pv.GroupsAssigning -eq 1 -and $pv.Class -eq 'Paid' -and $po.Priced -eq 'Yes')
    $nulls = @(); foreach ($v in 'Licence_Pool', 'Licence_PoolHistory', 'Licence_ServicePlan', 'Licence_Assignment', 'Licence_AssignmentError', 'Licence_Group', 'Licence_Demand', 'Licence_Reclaim', 'Licence_PathSummary', 'Licence_PoolChange', 'Licence_UserChange', 'Licence_Drift', 'Licence_Class', 'Licence_AssignmentState', 'Licence_Price', 'Licence_Cost', 'Licence_ReclaimCost', 'Licence_Seat', 'Licence_Runway', 'Licence_FirstSeen', 'Licence_FamilyOverlap', 'Licence_GroupPlan', 'Licence_Reconcile', 'Licence_Projection', 'Licence_GroupHistory') {
        $n = (QOn $dbm "SELECT COUNT(*) AS N FROM $v WHERE ProductName IS NULL OR ProductName = ''")[0].N; if ($n -ne 0) { $nulls += "$v=$n" }
    }
    Check 'M5 every per-licence view has a ProductName on every row' ($nulls.Count -eq 0) ($nulls -join ',')
    Check 'M5 the mapped name reaches Licence_Pool, Licence_Seat, Licence_Reconcile, Licence_Projection' (((QOn $dbm "SELECT COUNT(*) AS N FROM Licence_Pool WHERE ProductName = 'Via Product'")[0].N) -eq 1 -and ((QOn $dbm "SELECT COUNT(*) AS N FROM Licence_Seat WHERE ProductName = 'Via Product'")[0].N) -eq 3 -and (RC 'REC_VIA').ProductName -eq 'Via Product' -and (PJ 'REC_VIA').ProductName -eq 'Via Product')
    $se = QOn $dbm "SELECT UserPrincipalName, Entity, EntityGroup, EntityConfidence, EntityLabel FROM Licence_Seat WHERE SkuPartNumber = 'REC_VIA' ORDER BY UserPrincipalName"
    Check 'M5 entity label: an entity shows itself, an unmapped user shows 6 Unmapped, an unknown 7 Unknown (Entity itself stays NULL for them)' ((Cells $se 'UserPrincipalName', 'Entity', 'EntityLabel') -eq 'a1@contoso.com:Legal:Legal,a2@contoso.com::6 Unmapped,a3@contoso.com::7 Unknown') (Cells $se 'UserPrincipalName', 'Entity', 'EntityLabel')
    $dl = QOn $dbm "SELECT EntityLabel FROM Licence_Seat WHERE UserPrincipalName = 'd1@contoso.com'"
    Check 'M5 entity label is never NULL or empty, also for users the dimension does not know (7 Unknown)' ((QOn $dbm "SELECT COUNT(*) AS N FROM Licence_Seat WHERE EntityLabel IS NULL OR EntityLabel = ''")[0].N -eq 0 -and $dl[0].EntityLabel -eq '7 Unknown')

    # ============================================================ M6 Licence_Group: what Members counts; a group that gives nothing
    $lg = QOn $dbm 'SELECT * FROM Licence_Group'
    $g1 = @($lg | Where-Object { $_.GroupName -eq 'LIC-G1' })[0]
    Check 'M6 Members counts the 3 user members (one disabled) and not the nested group or the device; MemberUsers = Members; enabled 2; other 1; nested 1' ((Cells @($g1) 'Members', 'MemberUsers', 'MemberUsersEnabled', 'MemberOther', 'NestedGroups', 'GivesLicence') -eq '3:3:2:1:1:1') (Cells @($g1) 'Members', 'MemberUsers', 'MemberUsersEnabled', 'MemberOther', 'NestedGroups')
    $ge = @($lg | Where-Object { $_.GroupName -eq 'LIC-GEMPTY' })[0]
    Check 'M6 a listed group that gives no licence stays visible: GivesLicence 0, empty SkuId, ProductName says so' ($ge.GivesLicence -eq 0 -and -not $ge.SkuId -and $ge.ProductName -eq 'No licence assigned by this group' -and $ge.Members -eq 1)
    Check 'M6 no per-licence view has a row for the empty SKU (Reconcile, Projection, Product)' (((QOn $dbm "SELECT (SELECT COUNT(*) FROM Licence_Reconcile WHERE SkuId IS NULL OR SkuId = '') + (SELECT COUNT(*) FROM Licence_Projection WHERE SkuId IS NULL OR SkuId = '') + (SELECT COUNT(*) FROM Licence_Product WHERE SkuId IS NULL OR SkuId = '') AS N")[0].N) -eq 0)

    # ============================================================ M7 the action list with the entity
    $ae = QOn $dbm 'SELECT * FROM Licence_ActionEntity'
    $aa = QOn $dbm 'SELECT COUNT(*) AS N FROM Licence_Action'
    Check 'M7 Licence_ActionEntity has the rows of Licence_Action and the eight contract columns first' ($ae.Count -eq $aa[0].N -and (@($ae[0].PSObject.Properties.Name)[0..7] -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo')
    Check 'M7 Entity, EntityGroup, EntityConfidence, EntityScope and RuleTitle are never NULL' (@($ae | Where-Object { -not $_.Entity -or -not $_.EntityGroup -or -not $_.EntityConfidence -or -not $_.EntityScope -or -not $_.RuleTitle }).Count -eq 0)
    $tw = @($ae | Where-Object { $_.ObjectType -ne 'User' })
    Check 'M7 a licence, group or list entry is Tenant-wide, scope says so' ($tw.Count -gt 0 -and @($tw | Where-Object { $_.Entity -ne 'Tenant-wide' -or $_.EntityScope -ne 'Tenant-wide (a licence, group or list entry)' }).Count -eq 0)
    $ua = @($ae | Where-Object { $_.ObjectType -eq 'User' })
    Check 'M7 an account finding (protection-entity for a1) carries its entity and scope Account' ($ua.Count -eq 1 -and $ua[0].Entity -eq 'Legal' -and $ua[0].EntityScope -eq 'Account' -and $ua[0].EntityGroup -eq 'Corporate' -and $ua[0].Rule -eq 'protection-entity') (Cells $ua 'Rule', 'Entity', 'EntityScope')
    Check 'M7 RuleTitle is the plain title' ((@($ae | Where-Object { $_.Rule -eq 'group-direct' })[0]).RuleTitle -eq 'Direct assignments on a licence that groups give')

    # ---- product names in the action list: the part number alone with no mapping row, the name with the part number in brackets with one
    $ac0 = @($ae | Where-Object { $_.Rule -eq 'group-direct' -and $_.ObjectKey -eq 'REC_DUP' })[0]
    Check 'M7 no mapping row: ObjectName of a licence row is the part number alone' ($ac0.ObjectName -eq 'REC_DUP') $ac0.ObjectName
    Csv $dbm 'LicenceProduct' "SkuPartNumber,ProductName`r`n rec_via ,Via Product`r`nPROJ_OK,`r`nrec_dup,Dup Product`r`nREC_STALE,REC_STALE`r`n"
    Refresh $dbm
    $la = QOn $dbm "SELECT Rule, ObjectKey, ObjectName, Detail FROM Licence_Action WHERE ObjectType = 'Licence' AND ObjectKey IN ('REC_DUP', 'REC_STALE', 'REC_COMBINED')"
    $le = QOn $dbm "SELECT Rule, ObjectKey, ObjectName FROM Licence_ActionEntity WHERE ObjectType = 'Licence' AND ObjectKey = 'REC_DUP'"
    Check 'M7 a mapped licence: ObjectName is the product name with the part number in brackets (Licence_Action and Licence_ActionEntity)' (@($la | Where-Object { $_.ObjectKey -eq 'REC_DUP' }).Count -gt 0 -and @($la | Where-Object { $_.ObjectKey -eq 'REC_DUP' -and $_.ObjectName -ne 'Dup Product (REC_DUP)' }).Count -eq 0 -and $le.Count -gt 0 -and @($le | Where-Object { $_.ObjectName -ne 'Dup Product (REC_DUP)' }).Count -eq 0) (Cells $la 'Rule', 'ObjectName')
    Check 'M7 a name equal to the part number is not doubled; an unmapped licence stays the part number' (@($la | Where-Object { $_.ObjectKey -eq 'REC_STALE' -and $_.ObjectName -ne 'REC_STALE' }).Count -eq 0 -and @($la | Where-Object { $_.ObjectKey -eq 'REC_COMBINED' -and $_.ObjectName -ne 'REC_COMBINED' }).Count -eq 0) (Cells $la 'ObjectKey', 'ObjectName')
    $pn = QOn $dbm "SELECT SkuPartNumber, ProductName, ProductNameSource FROM Licence_Product WHERE SkuPartNumber IN ('REC_VIA', 'REC_DUP', 'REC_DIRECT')"
    Check 'M7 Licence_Product labels where the name came from: Mapping for a row, Part number for a missing one (the fallback still works)' ((Sc $pn 'SkuPartNumber' 'REC_DIRECT').ProductNameSource -eq 'Part number' -and (Sc $pn 'SkuPartNumber' 'REC_DUP').ProductNameSource -eq 'Mapping' -and (Sc $pn 'SkuPartNumber' 'REC_VIA').ProductNameSource -eq 'Mapping' -and (Sc $pn 'SkuPartNumber' 'REC_DIRECT').ProductName -eq 'REC_DIRECT') (Cells $pn 'SkuPartNumber', 'ProductName', 'ProductNameSource')
    Csv $dbm 'LicenceProduct' "SkuPartNumber,ProductName`r`n rec_via ,Via Product`r`nPROJ_OK,`r`n"
    Refresh $dbm

    # ---- EntityGroupLabel: never NULL, unmapped differs from unknown (a1 Legal in Corporate, a2 unmapped, a3 unknown, the others not in the dimension)
    $gl = @{}
    foreach ($v in 'Licence_Seat', 'Licence_Person', 'Licence_ActionEntity', 'Licence_DoNotDelete') { $gl[$v] = QOn $dbm "SELECT * FROM $v" }
    foreach ($v in $gl.Keys) { Check "M7 $v has EntityGroupLabel as its last column (Licence_Seat: before its three later labels; Licence_Person: before its seven sign-in and activity columns; Licence_ActionEntity: before its one later column ObjectTypeName), never NULL or empty" ($gl[$v].Count -gt 0 -and @($gl[$v][0].PSObject.Properties.Name)[$(if ($v -eq 'Licence_Seat') { -4 } elseif ($v -eq 'Licence_Person') { -8 } elseif ($v -eq 'Licence_ActionEntity') { -2 } else { -1 })] -eq 'EntityGroupLabel' -and @($gl[$v] | Where-Object { -not $_.EntityGroupLabel }).Count -eq 0) $v }
    $gs = @{}; foreach ($k in 'a1', 'a2', 'a3') { $gs[$k] = @($gl['Licence_Seat'] | Where-Object { $_.UserId -eq $users[$k] -or $_.UserPrincipalName -eq "$k@contoso.com" } | ForEach-Object { $_.EntityGroupLabel } | Sort-Object -Unique) -join ',' }
    Check 'M7 Licence_Seat: an entity with a group gives the group, an unmapped account 6 Unmapped, an unknown one 7 Unknown (the two differ)' ($gs['a1'] -eq 'Corporate' -and $gs['a2'] -eq '6 Unmapped' -and $gs['a3'] -eq '7 Unknown' -and $gs['a2'] -ne $gs['a3']) ($gs.Values -join '|')
    $gp = @{}; foreach ($k in 'a1', 'a2', 'a3') { $gp[$k] = (@($gl['Licence_Person'] | Where-Object { $_.UserPrincipalName -eq "$k@contoso.com" })[0]).EntityGroupLabel }
    Check 'M7 Licence_Person: the same words (Corporate, 6 Unmapped, 7 Unknown); an account the dimension does not know is 7 Unknown' ($gp['a1'] -eq 'Corporate' -and $gp['a2'] -eq '6 Unmapped' -and $gp['a3'] -eq '7 Unknown' -and $gp['a2'] -ne $gp['a3'] -and (@($gl['Licence_Person'] | Where-Object { $_.AccountState -eq 'User record not found' })[0]).EntityGroupLabel -eq '7 Unknown') ($gp.Values -join '|')
    Check 'M7 Licence_ActionEntity: Corporate for the account finding, Tenant-wide for the rest' (@($gl['Licence_ActionEntity'] | Where-Object { $_.ObjectType -eq 'User' -and $_.EntityGroupLabel -ne 'Corporate' }).Count -eq 0 -and @($gl['Licence_ActionEntity'] | Where-Object { $_.ObjectType -ne 'User' -and $_.EntityGroupLabel -ne 'Tenant-wide' }).Count -eq 0)
    Check 'M7 Licence_DoNotDelete: the entity group of the matched account (a1: Corporate)' ((@($gl['Licence_DoNotDelete'] | Where-Object { $_.Value -eq 'a1@contoso.com' })[0]).EntityGroupLabel -eq 'Corporate')
    $lbl = @{ Licence_Seat = 'ReclaimStateLabel', 'ReclaimDecisionLabel', 'AccountStateLabel'; Licence_Product = 'FamilyLabel' }
    foreach ($v in $lbl.Keys) { $rows = QOn $dbm "SELECT * FROM $v"; foreach ($cn in $lbl[$v]) { Check "M7 $v.$cn is never NULL or empty" ($rows.Count -gt 0 -and @($rows | Where-Object { -not $_.$cn }).Count -eq 0) } }
    Check 'M7 Licence_Seat: a seat that is no reclaim row says so, one that is keeps its state' ((QOn $dbm "SELECT COUNT(*) AS N FROM Licence_Seat WHERE (ReclaimState IS NULL) <> (ReclaimStateLabel = 'Not a reclaim row') OR (ReclaimState IS NOT NULL AND ReclaimStateLabel <> ReclaimState)")[0].N -eq 0)
    Check 'M7 Licence_Product.FamilyLabel is the family, else No family' ((QOn $dbm "SELECT COUNT(*) AS N FROM Licence_Product WHERE FamilyLabel <> COALESCE(Family, 'No family')")[0].N -eq 0)
    # the words for an unmapped and an unknown account when the matched account has no group at all
    EntityStub $false; Refresh $dbm
    $nd = @((QOn $dbm 'SELECT EntityGroupLabel FROM Licence_Person') | ForEach-Object { $_.EntityGroupLabel } | Sort-Object -Unique)
    Check 'M7 an account the dimension does not know at all is 7 Unknown in EntityGroupLabel (nothing NULL)' (($nd -notcontains $null) -and @($nd | Where-Object { $_ -notin 'Corporate', '7 Unknown' }).Count -eq 0) ($nd -join ',')
    EntityStub $true; Refresh $dbm

    # ============================================================ M7b one row per person
    $pe = QOn $dbm 'SELECT * FROM Licence_Person'
    $sn = @($pe | Where-Object { $_.DisplayName -eq 'Same Name' })
    Check 'M7b two users with the same display name give two rows with different PersonLabel' ($sn.Count -eq 2 -and ($sn[0].PersonLabel -ne $sn[1].PersonLabel) -and $sn[0].PersonLabel -like 'Same Name (b*@contoso.com)') (Cells $sn 'PersonLabel')
    $gh0 = @($pe | Where-Object { $_.UserId -eq $users['ghost'] })
    Check 'M7b a holder missing from the users feed still has a row: the user name from the assignment as label, state says the record was not found' ($gh0.Count -eq 1 -and $gh0[0].AccountState -eq 'User record not found' -and $gh0[0].PersonLabel -eq 'ghost@contoso.com' -and $gh0[0].EntityLabel -eq '7 Unknown') (Cells $gh0 'PersonLabel', 'AccountState')
    Check 'M7b the row key is the lower-cased id, unique; states and entity labels are filled, a1 has its entity' (@($pe | Group-Object UserId | Where-Object { $_.Count -gt 1 }).Count -eq 0 -and @($pe | Where-Object { -not $_.EntityLabel -or -not $_.AccountState -or -not $_.PersonLabel }).Count -eq 0 -and (Sc $pe 'UserPrincipalName' 'a1@contoso.com').EntityLabel -eq 'Legal' -and (Sc $pe 'UserPrincipalName' 'a3@contoso.com').AccountState -eq 'Disabled' -and (Sc $pe 'UserPrincipalName' 'a2@contoso.com').EntityLabel -eq '6 Unmapped')

    Test-Dimensions $dbm 'M7c fixture:'

    # ============================================================ M8 group history across three loads
    $dbh = Join-Path $tmp 'hist\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbh)
    $s = Open-MggStore -Path $dbh -DriverPath $DriverPath
    try {
        Reg $s
        $hk = Gd 'aaaaaaaa' 900; $hg = Gd 'bbbbbbbb' 900; $hu = 1..5 | ForEach-Object { Gd 'cccccccc' (900 + $_) }
        $plan = @(@(-14, 3, 3, 0), @(-7, 4, 3, 0), @(0, 5, 4, 1))        # day offset, members, holders without error, in error
        foreach ($p in $plan) {
            $w = $T0.AddDays($p[0])
            Land $s 'graph-licenses' @{ Entra_License = @((Sku $hk 'HIST_SKU' 50 $p[2])) } $w
            Land $s 'graph-licensing-groups' @{ Entra_LicensingGroup = @([ordered]@{ GroupId = $hg; DisplayName = 'LIC-HIST'; Criteria = ''; GroupTypes = ''; MembershipRule = $null; LicenseProcessingState = 'ProcessingComplete'; OnPremisesSyncEnabled = $null })
                                                Entra_LicensingGroupLicense = @([ordered]@{ GroupId = $hg; SkuId = $hk; DisabledPlans = '' })
                                                Entra_LicensingGroupMember = @(0..($p[1] - 1) | ForEach-Object { [ordered]@{ GroupId = $hg; MemberId = $hu[$_]; ODataType = '#microsoft.graph.user' } }) } $w
            $rows = @(); for ($i = 0; $i -lt $p[2]; $i++) { $rows += [ordered]@{ UserId = $hu[$i]; UserPrincipalName = "h$i@contoso.com"; SkuId = $hk; AssignedByGroup = $hg; State = 'Active'; Error = $null; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' } }
            for ($i = 0; $i -lt $p[3]; $i++) { $rows += [ordered]@{ UserId = $hu[4]; UserPrincipalName = 'h4@contoso.com'; SkuId = $hk; AssignedByGroup = $hg; State = 'Error'; Error = 'CountViolation'; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' } }
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = $rows } $w.AddHours(1)
        }
    } finally { Close-MggStore -Store $s }
    $r = Install $dbh
    $gh = QOn $dbh 'SELECT LoadId, Members, Licensed, InError, MembersWithoutLicence, LicensedNotMember, LoadGapHours, GroupName, ProductName FROM Licence_GroupHistory ORDER BY LoadId'
    Check 'M8 group history: one row per kept complete load, the trend of members 3, 4, 5; licensed 3, 3, 4; in error 0, 0, 1; without a licence 0, 1, 1' ($r.Code -eq 0 -and $gh.Count -eq 3 -and (Cells $gh 'Members', 'Licensed', 'InError', 'MembersWithoutLicence') -eq '3:3:0:0,4:3:0:1,5:4:1:1') (Cells $gh 'Members', 'Licensed', 'InError', 'MembersWithoutLicence')
    Check 'M8 the paired user-licences load is the nearest one (1 hour), named in the row' (@($gh | Where-Object { $_.LoadGapHours -ne 1 }).Count -eq 0 -and $gh[0].GroupName -eq 'LIC-HIST')

    # ============================================================ M9 nothing landed except the pool, and a store with nothing at all
    $dbp = Join-Path $tmp 'poolonly\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbp)
    $s = Open-MggStore -Path $dbp -DriverPath $DriverPath
    try { Reg $s; Land $s 'graph-licenses' @{ Entra_License = @((Sku (Gd 'aaaaaaaa' 1) 'ONLY_POOL' 10 7)) } $T0 } finally { Close-MggStore -Store $s }
    $r = Install $dbp
    $po = QOn $dbp 'SELECT * FROM Licence_Reconcile'; $pp = QOn $dbp 'SELECT * FROM Licence_Projection'
    Check 'M9 only the pool landed: installs, every view readable; the reconciliation shows 7 consumed with no holders (+7), the projection says history too short with one load' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0' -and $po.Count -eq 1 -and $po[0].Unexplained -eq 7 -and $po[0].Explained -eq 0 -and $po[0].AssignmentModel -eq 'Not assigned' -and $po[0].Finding -like 'Unexplained +7*' -and $pp[0].ProjectionState -eq 'History too short' -and $pp[0].Loads -eq 1) $r.Output
    Check 'M9 no group feed: Licence_GroupHistory and Licence_Group are empty, every Licence_ActionEntity row is tenant-wide' ((QOn $dbp 'SELECT * FROM Licence_GroupHistory').Count -eq 0 -and (QOn $dbp 'SELECT * FROM Licence_Group').Count -eq 0 -and @((QOn $dbp 'SELECT * FROM Licence_ActionEntity') | Where-Object { $_.Entity -ne 'Tenant-wide' }).Count -eq 0)
    $dbe = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbe)
    $s = Open-MggStore -Path $dbe -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $dbe
    $bad = @(); foreach ($v in 'Licence_Reconcile', 'Licence_Projection', 'Licence_Product', 'Licence_ProductMapping', 'Licence_GroupHistory', 'Licence_ActionEntity', 'Licence_Group', 'Licence_Rule', 'Licence_Setting') { try { $null = QOn $dbe "SELECT * FROM $v" } catch { $bad += $v } }
    Check 'M9 a store with nothing in it: installs, every view reads, the new ones are empty, rules and settings are there' ($r.Code -eq 0 -and $bad.Count -eq 0 -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_Reconcile')[0].N -eq 0 -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_Rule')[0].N -eq 24 -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_Setting')[0].N -eq 21) ($bad -join ',')

    # ============================================================ M10 the same on the demo store (a small build of the identity, groups and mailboxes areas)
    $dbd = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbd)
    $demoScript = Join-Path $root 'tools\New-MggDemoStore.ps1'
    $out = & pwsh -NoProfile -Command "& '$demoScript' -Output '$dbd' -Scale 0.5 -Data Identity,Groups,Mailboxes -Report identity,groups,licences" 2>&1 | Out-String
    Check 'M10 the demo store builds with the licences report' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $dbd)) $out
    if (Test-Path -LiteralPath $dbd) {
        Test-Dimensions $dbd 'M10 demo:'
        $dr = QOn $dbd "SELECT SkuPartNumber, AssignmentModel, UsersViaGroup, DirectOnly, MembersWithoutLicence, MembersInError, LicensedNotMember, ConsumedUnits, Explained, Unexplained FROM Licence_Reconcile WHERE SkuPartNumber IN ('COMPLIANCE_ADDON', 'PROJECT_ADDON', 'GROWING_ADDON', 'TEAMS_EXPLORATORY')"
        Write-Host ('INFO  demo reconcile: ' + (Cells $dr 'SkuPartNumber', 'AssignmentModel', 'UsersViaGroup', 'DirectOnly', 'MembersWithoutLicence', 'MembersInError', 'LicensedNotMember', 'ConsumedUnits', 'Explained', 'Unexplained'))
        $dp = QOn $dbd "SELECT SkuPartNumber, ProjectionState, Loads, ConsumedPerWeek, FreeUnits, RunOutDate, RunOutDateAfterReclaim, DaysGainedByReclaim, UtilisationPercent FROM Licence_Projection WHERE SkuPartNumber IN ('COMPLIANCE_ADDON', 'PROJECT_ADDON', 'GROWING_ADDON', 'TEAMS_EXPLORATORY')"
        Write-Host ('INFO  demo projection: ' + (Cells $dp 'SkuPartNumber', 'ProjectionState', 'Loads', 'ConsumedPerWeek', 'FreeUnits', 'RunOutDate', 'RunOutDateAfterReclaim', 'DaysGainedByReclaim', 'UtilisationPercent'))
        $cz = QOn $dbd "SELECT SkuPartNumber, AssignmentModel, UsersViaGroup, DirectOnly, MembersWithoutLicence, MembersInError, LicensedNotMember FROM Licence_Reconcile WHERE SkuPartNumber = 'COMPLIANCE_ADDON'"
        Check 'M10 demo: the planted group-only licence has 2 direct assignments, 3 members in error, 1 holder who left the group; the pool is empty' ($cz.Count -eq 1 -and (Cells $cz 'AssignmentModel', 'DirectOnly', 'MembersWithoutLicence', 'MembersInError', 'LicensedNotMember') -eq 'Group only:2:3:3:1') (Cells $cz 'AssignmentModel', 'DirectOnly', 'MembersWithoutLicence', 'MembersInError', 'LicensedNotMember')
        $gw = QOn $dbd "SELECT ProjectionState, WeeksToRunOut, DaysGainedByReclaim, CertainSeats FROM Licence_Projection WHERE SkuPartNumber = 'GROWING_ADDON'"
        Check 'M10 demo: the growing licence is OK, runs out in about ten weeks and gains weeks from certain reclaim' ($gw.Count -eq 1 -and $gw[0].ProjectionState -eq 'OK' -and $gw[0].WeeksToRunOut -ge 8 -and $gw[0].WeeksToRunOut -le 12 -and $gw[0].DaysGainedByReclaim -ge 14 -and $gw[0].CertainSeats -eq 8) (Cells $gw 'ProjectionState', 'WeeksToRunOut', 'DaysGainedByReclaim', 'CertainSeats')
        $pd = QOn $dbd 'SELECT SkuPartNumber, ProductName, ProductNameSource FROM Licence_Product'
        Check 'M10 demo: every licence has ProductNameSource Mapping, the real ones with their Microsoft name' ($pd.Count -ge 14 -and @($pd | Where-Object { $_.ProductNameSource -ne 'Mapping' }).Count -eq 0 -and (Sc $pd 'SkuPartNumber' 'MCOEV').ProductName -eq 'Microsoft Teams Phone Standard' -and (Sc $pd 'SkuPartNumber' 'SPE_E3').ProductName -eq 'Microsoft 365 E3') (Cells $pd 'SkuPartNumber', 'ProductNameSource')
        $dh = QOn $dbd 'SELECT GroupName, COUNT(*) AS N FROM Licence_GroupHistory GROUP BY GroupName'
        Check 'M10 demo: Licence_GroupHistory has six points for every licensing group that gives a licence' ($dh.Count -ge 7 -and @($dh | Where-Object { $_.N -ne 6 }).Count -eq 0) (Cells $dh 'GroupName', 'N')
        $dm = QOn $dbd "SELECT MIN(Members) AS Lo, MAX(Members) AS Hi FROM Licence_GroupHistory WHERE GroupName = 'LIC-M365-E5'"
        Check 'M10 demo: a group grows over the loads (LIC-M365-E5)' ($dm[0].Hi -gt $dm[0].Lo)
        $da = QOn $dbd "SELECT ObjectName FROM Licence_Action WHERE ObjectType = 'Licence' AND ObjectKey = 'MCOEV'"
        Check 'M10 demo: the action list names a licence with its product and part number' ($da.Count -gt 0 -and @($da | Where-Object { $_.ObjectName -ne 'Microsoft Teams Phone Standard (MCOEV)' }).Count -eq 0) (Cells $da 'ObjectName')
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`n{0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
