<#
.SYNOPSIS  Tests of the status and verdict views of reports\licences\views.sql: Licence_Verdict (runway, group-licensing), Licence_Status (nineteen topics), Licence_Subscription, Licence_SubscriptionMonth, Licence_Drift noise, Licence_PackStatus, Licence_WhatIf, and the
           runway columns of Licence_Projection (RunwayState, RunwayStateKey, RunwaySentence, Cost3MText). Every branch of every sentence is checked against the exact text; the thresholds are settings.
           Branches that need a particular tenant are reached by replacing the INPUT views of a scratch copy of the store with a few invented rows (the views read their inputs when they are queried).
           Invented rows only (contoso), temporary databases. Exit code = number of failed checks. Without the driver: one SKIPPED line, exit 0.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, reports\licences, tools\New-MggDemoStore.ps1, the SQLite driver in lib\sqlite.
WRITES: temporary databases and configs under $env:TEMP, removed at the end.
#>
[CmdletBinding()]
param([string]$DriverPath, [switch]$SkipDemo)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) { Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'; exit 0 }
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-licverdict-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$null = New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'scn')
$inv = [Globalization.CultureInfo]::InvariantCulture
$sw = [Diagnostics.Stopwatch]::StartNew()
function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
function Land($s, [string]$Feed, [hashtable]$Tables, [datetime]$When) {
    $id = Start-MggLoad -Store $s -Feed $Feed -NowUtc $When
    foreach ($t in $Tables.Keys) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $Tables[$t]) -LoadId $id -NowUtc $When }
    Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $When.AddMinutes(5)
    $null = Update-MggCurrentView -Store $s -Feed $Feed
}
function QOn([string]$Db, [string]$Text) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $st -Sql $Text) } finally { Close-MggStore -Store $st } }
function Exec([string]$Db, [string]$Sql) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $st -Sql $Sql } finally { Close-MggStore -Store $st } }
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
function Refresh([string]$Db) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Update-MggKeptResults -Store $st -Report licences -Force } finally { Close-MggStore -Store $st } }
function Sku($id, $part, $enabled, $consumed) { [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = "{`"enabled`":$enabled,`"warning`":0,`"suspended`":0,`"lockedOut`":0}"; consumedUnits = $consumed; servicePlans = '[]' } }
function Gd([string]$p, [int]$n) { '{0}-0000-0000-0000-{1:D12}' -f $p, $n }
function Reg($s) {
    Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
    Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
    Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
    Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
    Register-MggFeed -Store $s -Name 'exo-mailboxes' -Shape sweep -Connector exo -CadenceMinutes 1440 -Tables 'Exo_Mailbox'
    Register-MggFeed -Store $s -Name 'graph-subscriptions' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_Subscription'
    Register-MggFeed -Store $s -Name 'exo-mailbox-statistics' -Shape sweep -Connector exo -CadenceMinutes 10080 -Tables 'Exo_MailboxStatistics'
}
function Sc($rows, [string]$col, [string]$val) { @($rows | Where-Object { [string]$_.$col -eq $val })[0] }
function Num([string]$Sentence) { $m = [regex]::Match($Sentence, '-?\d[\d,]*(\.\d+)?'); if ($m.Success) { [double]::Parse(($m.Value -replace ',', ''), $inv) } }
function DateWords([datetime]$d) { $d.ToString('dddd d MMMM yyyy', $inv) }          # English whatever the machine's language
$States = @('good', 'warn', 'crit', 'neutral')

# --- scratch copies: replace input views of a copy by a few invented rows -------------------------------------------------------------------------
function Vals([string[]]$Cols, $Rows) {
    if (@($Rows).Count -eq 0) { return 'SELECT ' + (($Cols | ForEach-Object { "NULL AS $_" }) -join ', ') + ' WHERE 0' }
    (@($Rows) | ForEach-Object { $r = $_; 'SELECT ' + (((0..($Cols.Count - 1)) | ForEach-Object { $v = $r[$_]; $c = $Cols[$_]; $t = if ($null -eq $v) { 'NULL' } elseif ($v -is [string]) { "'" + $v.Replace("'", "''") + "'" } else { [string]::Format($inv, '{0}', $v) }; "$t AS $c" }) -join ', ') }) -join ' UNION ALL '
}
function Stub([string]$Db, [hashtable]$Views) {
    $sql = ''
    foreach ($n in $Views.Keys) {
        $ty = (QOn $Db "SELECT type FROM sqlite_master WHERE name = '$n'")
        if ($ty.Count -gt 0) { $sql += $(if ($ty[0].type -eq 'table') { "DROP TABLE `"$n`"; " } else { "DROP VIEW `"$n`"; " }) }
        $sql += "CREATE VIEW $n AS $($Views[$n]); "
    }
    Exec $Db $sql
}
function SeatV($Rows) { "SELECT *, NULL AS UserType, 0 AS HasDirectPath, NULL AS SkuId, NULL AS ReclaimDecision, NULL AS YearlyValue, NULL AS Currency, NULL AS EntityGroupLabel FROM (" + (Vals @('Entity', 'EntityLabel') $Rows) + ")" }
function CostV($Rows) { "SELECT *, 'P_PAID' AS SkuPartNumber, 0 AS PurchasedUnits, 0 AS UnitsWithoutSeat, 0 AS SeatsAboveConsumed, NULL AS UnitsWithoutSeatPerYear, NULL AS SeatsAboveConsumedPerYear, NULL AS Class FROM (" + (Vals @('Currency', 'UnusedPerYear', 'UnusedUnits', 'YearlyPrice') $Rows) + ")" }
function RcV($Rows) { "SELECT *, 'P_PAID' AS SkuPartNumber FROM (" + (Vals @('Currency', 'ReclaimPerYear', 'NotPriced') $Rows) + ")" }
$EmptyIn = [ordered]@{
    Licence_ActionEntity = (Vals @('Priority') @())
    Licence_Price        = (Vals @('Currency') @())
    Licence_Cost         = (CostV @())
    Licence_ReclaimCost  = (RcV @())
    Licence_Seat         = (SeatV @())
    Licence_DoNotDelete  = (Vals @('Signal') @())
    Licence_Person       = (Vals @('UserId') @())
    Licence_Pool         = (Vals @('EnabledUnits', 'ConsumedUnits') @())
    Licence_Class        = (Vals @('SkuPartNumber', 'Class', 'SkuId') @(, @('P_PAID', 'Paid', 'sku-paid')))      # the stubbed cost and reclaim rows are of this licence: a Paid one
    Licence_Subscription = (Vals @('LifecycleStateKey', 'LifecycleState', 'IsTrial', 'SkuId') @())
    Licence_AssignmentError = (Vals @('UserId') @())
    Licence_FamilyOverlap = (Vals @('UserId', 'YearlyPrice', 'Currency') @())
    Licence_UserChange   = (Vals @('UserId') @())
    Licence_Drift        = (Vals @('UserId', 'Kind', 'IsNoise') @())
    Licence_BaselineRule = (Vals @('Attribute') @())
    Licence_PackStatus   = (Vals @('FeedCount', 'FeedsNotFresh', 'OldestCompleteUtc', 'FeedsNeverCompleted') @(, @(0, 0, $null, 0)))
    Licence_Reconcile    = (Vals @('MembersWithoutLicence', 'LicensedNotMember', 'Unexplained') @())
    Licence_Projection   = (Vals @('SkuId', 'SkuPartNumber', 'ProductName', 'RunOutDate', 'WeeksToRunOut', 'UnitsToBuy3M', 'Cost3M', 'Currency', 'CertainSeats', 'DaysGainedByReclaim', 'RunwayStateKey', 'RunwaySentence', 'IsFull', 'DemandUnits', 'PurchasedUnits', 'ProjectionState', 'Loads') @())
}
function Scn([string]$Db, [hashtable]$Over) { $v = [ordered]@{}; foreach ($k in $EmptyIn.Keys) { $v[$k] = $EmptyIn[$k] }; foreach ($k in $Over.Keys) { $v[$k] = $Over[$k] }; Stub $Db $v }
# Licence_Status and Licence_Verdict are kept tables: after a scenario replaced input views, build them again (only these two)
function KeptAgain([string]$Db) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { foreach ($n in 'Licence_Verdict', 'Licence_Status') { $null = @(Update-MggKeptResults -Store $st -Name $n -Force) } } finally { Close-MggStore -Store $st } }
# the feeds the pack declares but that have no complete load (never attempted, failed, only running): the pack status names up to three of them and counts them as not fresh (round 15: a declared feed that never ran is a source)
function NeverOf([string]$Db) {
    $rows = @((QOn $Db "SELECT p.Feed FROM Mgg_PackFreshness p LEFT JOIN Feed_Freshness f ON f.Feed = p.Feed WHERE p.Pack = 'licences' AND p.Feed IS NOT NULL AND f.LastCompleteEndedUtc IS NULL AND p.Collected <> 'partial' ORDER BY p.Feed") | ForEach-Object { $_ })
    $n = $rows.Count; $names = @($rows | Select-Object -First 3 | ForEach-Object { $_.Feed })
    $pre = if ($n -gt 0) { "$n " + $(if ($n -eq 1) { 'source' } else { 'sources' }) + ' never loaded: ' + ($names -join ', ') + $(if ($n -gt 3) { " and $($n - 3) more" } else { '' }) + '. Oldest loaded source: ' } else { 'Oldest source: ' }
    [pscustomobject]@{ N = $n; Prefix = $pre; Tail = $(if ($n -gt 0) { " $n of " } else { '' }) }
}
function PackOf([string]$Db) { $st = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $st -Name 'Licence_PackStatus' -Force) } finally { Close-MggStore -Store $st }; QOn $Db 'SELECT * FROM Licence_PackStatus' }
function StatusOf([string]$Db) { KeptAgain $Db; $r = QOn $Db 'SELECT * FROM Licence_Status'; $h = @{}; foreach ($x in $r) { $h[[string]$x.Topic] = $x }; $h }
function VerdictOf([string]$Db) { KeptAgain $Db; $r = QOn $Db 'SELECT * FROM Licence_Verdict'; $h = @{}; foreach ($x in $r) { $h[[string]$x.Verdict] = $x }; $h }
function Same($a, $b) { ([string]$a) -eq ([string]$b) }

try {
    # ============================================================ the fixture: ten licences, loads on fixed dates so that the dates in words are known
    # Five weekly loads, the last on 2026-12-01 10:00 UTC. Growth is 7 units a week (1 a day), so "free units" = "days to run out"; Big Growth grows 700 a week.
    $L1 = [datetime]::SpecifyKind([datetime]'2026-12-01T10:00:00', 'Utc'); $Tnow = [datetime]::UtcNow.AddHours(-2)
    $series = @{ W = @(72, 79, 86, 93, 100); Big = @(100, 800, 1500, 2200, 2900); Flat = @(50, 50, 50, 50, 50); Zero = @(1, 2, 3, 4, 5) }
    $skuList = @(
        @{ Part = 'P_AF';      Name = 'Alpha Full';   En = 100;  S = 'W';    Price = '100';    Cur = 'EUR' }
        @{ Part = 'P_ZF';      Name = 'Zeta Full';    En = 100;  S = 'W';    Price = '50';     Cur = 'EUR' }
        @{ Part = 'P_DEC31';   Name = 'Dec Last';     En = 130;  S = 'W';    Price = '10';     Cur = 'EUR' }
        @{ Part = 'P_JAN1';    Name = 'Jan First';    En = 131;  S = 'W';    Price = '200';    Cur = 'EUR' }
        @{ Part = 'P_JAN2';    Name = 'No Price Jan'; En = 132;  S = 'W';    Price = '';       Cur = '' }
        @{ Part = 'P_BIG';     Name = 'Big Growth';   En = 4900; S = 'Big';  Price = '25';     Cur = 'EUR' }
        @{ Part = 'P_MAR';     Name = 'March First';  En = 190;  S = 'W';    Price = '1234.5'; Cur = 'USD' }
        @{ Part = 'P_HEALTHY'; Name = 'Healthy One';  En = 400;  S = 'W';    Price = '5';      Cur = 'EUR' }
        @{ Part = 'P_FLAT';    Name = 'Flat One';     En = 100;  S = 'Flat'; Price = '7';      Cur = 'EUR' }
        @{ Part = 'P_ZERO';    Name = 'Zero Units';   En = 0;    S = 'Zero'; Price = '';       Cur = '' })
    $skuId = @{}; $n = 0; foreach ($k in $skuList) { $n++; $skuId[$k.Part] = Gd 'aaaaaaaa' $n }
    $users = [ordered]@{}; function NU([string]$x) { if (-not $users.Contains($x)) { $users[$x] = (Gd 'cccccccc' ($users.Count + 1)) }; $users[$x] }
    $ul = [System.Collections.Generic.List[object]]::new()
    function A([string]$u, [string]$part, [string]$g = '', [string]$state = 'Active', [string]$err = $null) { $ul.Add([ordered]@{ UserId = (NU $u); UserPrincipalName = "$u@contoso.com"; SkuId = $skuId[$part]; AssignedByGroup = $(if ($g) { Gd 'bbbbbbbb' 1 } else { $null }); State = $state; Error = $err; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' }) }
    foreach ($u in 'r1', 'r2', 'r3') { A $u 'P_AF' }; A 'r1' 'P_JAN1'; A 'r4' 'P_JAN2'; A 'm1' 'P_DEC31'
    A 'e1' 'P_HEALTHY' 'G1'; A 'e2' 'P_HEALTHY' 'G1'; A 'e1' 'P_ZF'; A 'e3' 'P_MAR'; A 'e4' 'P_MAR' '' 'Error' 'CountViolation'; A 'x9' 'P_HEALTHY' 'G1'      # x9 holds through G1 without being a member; e5 is a member who holds nothing
    $disabled = 'r1', 'r2', 'r3', 'r4', 'm1'
    $db = Join-Path $tmp 'main\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db)
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        Reg $s
        for ($i = 0; $i -lt 5; $i++) {
            $rows = @(foreach ($k in $skuList) { Sku $skuId[$k.Part] $k.Part $k.En $series[$k.S][$i] })
            Land $s 'graph-licenses' @{ Entra_License = $rows } $L1.AddDays(7 * ($i - 4))
        }
        $ulOld = @(@($ul | Where-Object { $_.UserPrincipalName -ne 'x9@contoso.com' }) + @([ordered]@{ UserId = (NU 'z1'); UserPrincipalName = 'z1@contoso.com'; SkuId = $skuId['P_HEALTHY']; AssignedByGroup = $null; State = 'Active'; Error = $null; LastUpdatedDateTime = '2026-11-01T00:00:00Z'; DisabledPlans = '' }))
        Land $s 'graph-user-licenses' @{ Entra_UserLicense = $ulOld } $Tnow.AddDays(-1)
        Land $s 'graph-user-licenses' @{ Entra_UserLicense = @($ul) } $Tnow
        function Sub([string]$id, [string]$part, [int]$units, $next, [string]$status = 'Enabled', [bool]$trial = $false) { [ordered]@{ id = $id; commerceSubscriptionId = "c-$id"; createdDateTime = '2025-12-20T00:00:00Z'; isTrial = $trial; nextLifecycleDateTime = $next; ownerId = 'o1'; ownerTenantId = 't1'; ownerType = 'User'; serviceStatus = '[]'; skuId = $skuId[$part]; skuPartNumber = $part; status = $status; totalLicenses = $units } }
        Land $s 'graph-subscriptions' @{ Entra_Subscription = @(
            (Sub 's1' 'P_AF' 60 '2026-12-20T00:00:00Z'), (Sub 's2' 'P_AF' 40 '2027-02-15T00:00:00Z'), (Sub 's3' 'P_ZF' 100 '2027-01-01T00:00:00Z'), (Sub 's4' 'P_HEALTHY' 400 '2028-01-01T00:00:00Z'),
            (Sub 's5' 'P_JAN2' 132 '2026-12-31T00:00:00Z' 'Enabled' $true), (Sub 's6' 'P_DEC31' 30 '2026-11-01T00:00:00Z' 'Deleted'), (Sub 's7' 'P_DEC31' 130 $null),
            (Sub 's8' 'P_MAR' 100 '2026-11-20T00:00:00Z'), (Sub 's9' 'P_JAN1' 131 '2027-03-01T00:00:00Z')) } $L1
        Land $s 'graph-licensing-groups' @{
            Entra_LicensingGroup        = @([ordered]@{ GroupId = (Gd 'bbbbbbbb' 1); DisplayName = 'LIC-G1'; Criteria = ''; GroupTypes = ''; MembershipRule = $null; LicenseProcessingState = 'ProcessingComplete'; OnPremisesSyncEnabled = $null })
            Entra_LicensingGroupLicense = @([ordered]@{ GroupId = (Gd 'bbbbbbbb' 1); SkuId = $skuId['P_HEALTHY']; DisabledPlans = '' })
            Entra_LicensingGroupMember  = @(foreach ($m in 'e1', 'e2', 'e5') { [ordered]@{ GroupId = (Gd 'bbbbbbbb' 1); MemberId = (NU $m); ODataType = '#microsoft.graph.user' } }) } $Tnow
        $us = @(foreach ($k in $users.Keys) { [ordered]@{ Id = $users[$k]; UserPrincipalName = "$k@contoso.com"; DisplayName = "Name $k"; Department = 'Finance'; UserType = 'Member'; AccountEnabled = $(if ($k -in $disabled) { 0 } else { 1 }) } })
        $us | Where-Object { $_.UserPrincipalName -eq 'e3@contoso.com' } | ForEach-Object { $_.UserType = 'Guest' }
        Land $s 'graph-users' @{ Entra_User = $us } $Tnow
        Land $s 'exo-mailbox-statistics' @{ Exo_MailboxStatistics = @([ordered]@{ Mailbox = 'm1@contoso.com'; Archive = 0; ItemCount = 5; TotalItemSizeBytes = 1000; LastLogonTime = '2026-11-30T23:00:00Z'; LastUserActionTime = '2026-06-01T10:00:00Z'; LastInteractionTime = '2026-07-15T08:00:00Z' }) } $Tnow
        Land $s 'exo-mailboxes' @{ Exo_Mailbox = @([ordered]@{ ExternalDirectoryObjectId = (NU 'm1'); UserPrincipalName = 'm1@contoso.com'; PrimarySmtpAddress = 'm1@contoso.com'; DisplayName = 'x'; RecipientTypeDetails = 'UserMailbox'; Alias = 'm1'; ArchiveStatus = 'None'; ArchiveGuid = '0'; LitigationHoldEnabled = 0 }) } $Tnow
    } finally { Close-MggStore -Store $s }
    $priceCsv = "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`n" + ((@($skuList | Where-Object { $_.Price }) | ForEach-Object { "$($_.Part),$($_.Price),$($_.Cur)," }) -join "`r`n") + "`r`n"
    Csv $db 'LicencePrice' $priceCsv
    Csv $db 'LicenceProduct' ("SkuPartNumber,ProductName`r`n" + (($skuList | ForEach-Object { "$($_.Part),$($_.Name)" }) -join "`r`n") + "`r`n")
    Csv $db 'DoNotDelete' "Kind,Value,Scope,RequestedByEntity,Reason,Reference,DecidedBy,DecidedOn,ReviewOn`r`nUserPrincipalName,e1@contoso.com,Licence,Legal,Shared,REQ-1,A,2026-01-01,2031-01-01`r`nUserPrincipalName,nobody@contoso.com,Licence,Legal,Gone,REQ-2,A,2026-01-01,2031-01-01`r`n"
    Csv $db 'LicenceFamily' "SkuPartNumber,Family`r`nP_HEALTHY,Suite`r`nP_ZF,Suite`r`n"
    Csv $db 'LicenceClass' "SkuPartNumber,Class`r`nP_ZF,Free`r`nP_MAR,Trial`r`n"
    Csv $db 'LicenceBaseline' "Attribute,Value,SkuPartNumber`r`nDepartment,Finance,P_AF`r`n"
    $r = Install $db
    Check 'V0 the pack installs with the new views, every view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    # entity dimension stub (the engine builds the real one from other packs): r1 and e1 Legal, e2 unmapped, e3 explicitly unknown; every other holder is not in it
    $usr = $users
    Exec $db ("DROP VIEW IF EXISTS Mgg_ObjectEntity; CREATE VIEW Mgg_ObjectEntity AS SELECT 'identity' AS Pack, 'User' AS ObjectType, '$($usr['r1'])' AS ObjectKey, 'x' AS ObjectName, 'Legal' AS Entity, 'Corporate' AS EntityGroup, '2 Own attribute' AS Confidence, 'x' AS Source, 'x' AS Detail " +
              "UNION ALL SELECT 'identity', 'User', '$($usr['e1'])', 'x', 'Legal', 'Corporate', '2 Own attribute', 'x', 'x' UNION ALL SELECT 'identity', 'User', '$($usr['e2'])', 'x', NULL, NULL, '6 Unmapped', 'x', 'x' UNION ALL SELECT 'identity', 'User', '$($usr['e3'])', 'x', NULL, NULL, '7 Unknown', 'x', 'x'")
    Refresh $db

    # ============================================================ V0 the rail objects are cheap to read
    . (Join-Path $root 'tools\lib\ViewDepth.ps1')
    $stc = Open-MggStore -Path $db -DriverPath $DriverPath -ReadOnly
    try { $cur = @('Licence_Status', 'Licence_Verdict', 'Licence_PackStatus') | ForEach-Object { [pscustomobject]@{ Name = $_; Cursors = (Get-MggCursorCount -Store $stc -Sql "SELECT * FROM $_") } } } finally { Close-MggStore -Store $stc }
    Check 'V0 Licence_Status, Licence_Verdict and Licence_PackStatus are read by the side rail of every page: each costs at most 20 cursors to read (kept tables)' (@($cur | Where-Object { $_.Cursors -lt 0 -or $_.Cursors -gt 20 }).Count -eq 0) (($cur | ForEach-Object { "$($_.Name)=$($_.Cursors)" }) -join ', ')
    # ============================================================ V1 the per-licence columns of Licence_Projection
    $pj = QOn $db 'SELECT * FROM Licence_Projection'
    function PJ([string]$part) { Sc $pj 'SkuPartNumber' $part }
    $expect = [ordered]@{
        P_AF      = @{ State = 'Critical'; Key = 'crit';    Text = 'Alpha Full is full now: 100 of 100 units consumed. To last three more months: buy 91 units, which cost 9,100 EUR per year. Taking back the 3 certain seats first gains 3 days.'; Cost = '9,100 EUR per year' }
        P_ZF      = @{ State = 'Critical'; Key = 'crit';    Text = 'Zeta Full is full now: 100 of 100 units consumed. To last three more months: buy 91 units, which cost 4,550 EUR per year. No certain seat to take back on this licence.'; Cost = '4,550 EUR per year' }
        P_BIG     = @{ State = 'Critical'; Key = 'crit';    Text = 'Big Growth runs out: Monday 21 December 2026, 2.9 weeks away at the current growth. To last three more months: buy 7,100 units, which cost 177,500 EUR per year. No certain seat to take back on this licence.'; Cost = '177,500 EUR per year' }
        P_DEC31   = @{ State = 'Watch';    Key = 'warn';    Text = 'Dec Last runs out: Thursday 31 December 2026, 4.3 weeks away at the current growth. To last three more months: buy 61 units, which cost 610 EUR per year. No certain seat to take back on this licence.'; Cost = '610 EUR per year' }
        P_JAN1    = @{ State = 'Watch';    Key = 'warn';    Text = 'Jan First runs out: Friday 1 January 2027, 4.4 weeks away at the current growth. To last three more months: buy 60 units, which cost 12,000 EUR per year. Taking back the 1 certain seat first gains 1 day.'; Cost = '12,000 EUR per year' }
        P_JAN2    = @{ State = 'Watch';    Key = 'warn';    Text = 'No Price Jan runs out: Saturday 2 January 2027, 4.6 weeks away at the current growth. To last three more months: buy 59 units (no price, so no cost). Taking back the 1 certain seat first gains 1 day.'; Cost = 'no price' }
        P_MAR     = @{ State = 'Watch';    Key = 'warn';    Text = 'March First runs out: Monday 1 March 2027, 12.9 weeks away at the current growth. To last three more months: buy 1 unit, which cost 1,235 USD per year. No certain seat to take back on this licence.'; Cost = '1,235 USD per year' }
        P_HEALTHY = @{ State = 'Healthy';  Key = 'good';    Text = ('Healthy One runs out: ' + (DateWords $L1.AddDays(300)) + ', 42.9 weeks away at the current growth. To last three more months: buy 0 units, which cost 0 EUR per year. No certain seat to take back on this licence.'); Cost = $null }
        P_FLAT    = @{ State = 'No date';  Key = 'neutral'; Text = $null; Cost = $null }
        P_ZERO    = @{ State = $null;      Key = 'neutral'; Text = $null; Cost = $null } }
    Check 'V1 ten licences, one row each' ($pj.Count -eq 10) "$($pj.Count)"
    foreach ($p in $expect.Keys) {
        $row = PJ $p; $e = $expect[$p]
        $txt = $e.Text; if (-not $txt) { $txt = 'No run-out date for this licence. ' + $row.ProjectionState + ': ' + $row.StateDetail + '.' }
        Check "V1 $p : state '$($e.State)' key '$($e.Key)' and the sentence word for word" ((Same $row.RunwayState $e.State) -and $row.RunwayStateKey -eq $e.Key -and $row.RunwaySentence -ceq $txt) "$($row.RunwayState)|$($row.RunwayStateKey)|$($row.RunwaySentence)"
    }
    Check 'V1 Cost3MText: thousands separator and currency, "no price" when units are to be bought with no price, NULL without a cost to show' ((($expect.Keys | Where-Object { $expect[$_].Cost } | ForEach-Object { (PJ $_).Cost3MText -ceq $expect[$_].Cost }) -notcontains $false) -and $null -eq (PJ 'P_FLAT').Cost3MText -and $null -eq (PJ 'P_ZERO').Cost3MText -and (PJ 'P_HEALTHY').Cost3MText -ceq '0 EUR per year')
    Check 'V1 the no-date sentences name the projection state: Not growing, and no purchased units' ((PJ 'P_FLAT').RunwaySentence -like 'No run-out date for this licence. Not growing: *.' -and (PJ 'P_ZERO').RunwaySentence -like 'No run-out date for this licence. Unlimited or not counted: No units are purchased.')
    Check 'V1 no purchased units: no state word (NULL), key neutral' ($null -eq (PJ 'P_ZERO').RunwayState -and (PJ 'P_ZERO').RunwayStateKey -eq 'neutral')
    $cols = @((QOn $db "SELECT name FROM pragma_table_info('Licence_Projection')") | ForEach-Object { $_.name })
    Check 'V1 the four new columns follow the old ones (then DemandUnits, IsFull)' (($cols[-7..-4] -join ",") -eq "RunwayState,RunwayStateKey,RunwaySentence,Cost3MText" -and $cols[0] -eq "SkuId" -and $cols[-8] -eq "RunwayNote" -and ($cols[-3..-1] -join ",") -eq "DemandUnits,IsFull,Class")
    Check 'V1 dates in words are those of the calendar for every licence with a run-out date (weekday and month names in English)' (@($pj | Where-Object { $_.RunOutDate -and $_.IsFull -eq 0 } | Where-Object { $_.RunwaySentence -notlike ("*: " + (DateWords ([datetime]::Parse($_.RunOutDate, $inv))) + ', *') }).Count -eq 0)

    # ============================================================ V2 the verdicts on the fixture
    $vd = VerdictOf $db
    $vw = $vd['runway']; $vg = $vd['group-licensing']
    Check 'V2 Licence_Verdict has exactly the two verdicts, once each, pack licences, Ord 1 and 2' ((QOn $db 'SELECT COUNT(*) AS N FROM Licence_Verdict')[0].N -eq 2 -and $vw.Ord -eq 1 -and $vg.Ord -eq 2 -and $vw.Pack -eq 'licences' -and $vg.Pack -eq 'licences')
    Check 'V2 runway: both licences that are 100 % used (Alpha Full, Zeta Full) lead, alphabetically (no demand above purchased), then the licence that runs out next, named after "Next:"' ($vw.Sentence -ceq '2 licences are full now: Alpha Full and Zeta Full. Next: Big Growth runs out Monday 21 December 2026, 2.9 weeks away at the current growth. To last three more months: buy 7,100 units, which cost 177,500 EUR per year. No certain seat to take back on this licence.' -and $vw.State -eq 'crit' -and $vw.FullLicences -eq 2) $vw.Sentence
    Check 'V2 runway: the figures beside the sentence are those of the licence named after "runs out"' ($vw.Product -eq 'Big Growth' -and $vw.RunOutDate -eq '2026-12-21' -and $vw.WeeksToRunOut -eq 2.9 -and $vw.UnitsToBuy3M -eq 7100 -and $vw.Cost3M -eq 177500 -and $vw.Currency -eq 'EUR' -and $vw.CertainSeats -eq 0)
    $rc = QOn $db 'SELECT SUM(MembersWithoutLicence) AS A, SUM(LicensedNotMember) AS B, SUM(Unexplained) AS X, SUM(CASE WHEN Unexplained <> 0 THEN 1 ELSE 0 END) AS N FROM Licence_Reconcile'
    $ga = $rc[0].A; $gb = $rc[0].B; $gx = $rc[0].X; $gn = $rc[0].N
    Check 'V2 group-licensing on the fixture: the sums over Licence_Reconcile (1 group membership without the licence, 1 licence held through a group the holder is not in) and the sentence composed from them' ($ga -eq 1 -and $gb -eq 1 -and $vg.MembersWithoutLicence -eq $ga -and $vg.LicensedNotMember -eq $gb -and $vg.Unexplained -eq $gx -and $vg.LicencesWithRemainder -eq $gn -and $vg.State -eq 'warn' -and $vg.Sentence -ceq ("Group membership and licences do not match: 1 group membership without the licence the group gives, 1 licence held through a group the holder is not in, {0} units unexplained." -f ('{0:N0}' -f [int]$gx))) "$($vg.Sentence) | $ga $gb $gx $gn"

    # ============================================================ V3 Licence_Status on the fixture
    $st = StatusOf $db
    $want = 'briefing', 'overview', 'actions', 'unused', 'runway', 'subscriptions', 'unexplained', 'assignment-errors', 'reclaim', 'overlap', 'seats-without-entity', 'guests-free-trial', 'direct-or-group', 'baseline', 'changes', 'do-not-delete', 'rules-and-settings', 'data-age', 'people'
    $all = QOn $db 'SELECT * FROM Licence_Status ORDER BY Ord'
    Check 'V3 Licence_Status has exactly the nineteen topics (no indicators topic), each once, in order, Pack licences' ((($all | ForEach-Object { $_.Topic }) -join ',') -eq ($want -join ',') -and (($all | ForEach-Object { $_.Ord }) -join ',') -eq '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19' -and @($all | Where-Object { $_.Pack -ne 'licences' }).Count -eq 0)
    $vl = QOn $db "SELECT * FROM Licence_Verdict"
    Check "V3 every state is one of good, warn, crit, neutral; every title and sentence is filled" (@($all | Where-Object { $States -notcontains $_.State -or -not $_.Title -or -not $_.Sentence }).Count -eq 0 -and @($vl | Where-Object { $States -notcontains $_.State -or -not $_.Sentence }).Count -eq 0)
    $na = (QOn $db 'SELECT COUNT(*) AS N, SUM(CASE WHEN Priority <= 1 THEN 1 ELSE 0 END) AS P FROM Licence_ActionEntity')[0]
    $exA = ('{0:N0} open action{1}' -f $na.N, $(if ($na.N -eq 1) { '' } else { 's' })) + $(if ($na.P -gt 0) { ', {0:N0} priority 1' -f $na.P } else { '' })
    Check 'V3 actions: the count and the priority-1 count of Licence_ActionEntity, in words; the figure is the count' ($st['actions'].Sentence -ceq $exA -and $st['actions'].Figure -eq $na.N -and $st['actions'].State -eq $(if ($na.P -gt 0) { 'crit' } elseif ($na.N -gt 0) { 'warn' } else { 'good' })) "$($st['actions'].Sentence) vs $exA"
    $un = (QOn $db 'SELECT ROUND(SUM(UnusedPerYear)) AS V, Currency FROM Licence_Cost WHERE UnusedPerYear IS NOT NULL GROUP BY Currency ORDER BY Currency')
    $exU = (@($un | ForEach-Object { ('{0:N0} {1}' -f [double]$_.V, $_.Currency) }) -join ', ') + ' unused per year; 32 units without a price not counted'
    Check 'V3 unused: one amount per currency, never added across (two currencies here: EUR and USD), Figure NULL, Unit the currencies' ($un.Count -eq 2 -and $st['unused'].Sentence -ceq $exU -and $null -eq $st['unused'].Figure -and $st['unused'].Unit -eq 'EUR, USD' -and $st['unused'].State -eq 'warn' -and $st['unused'].NotPriced -eq 32) "$($st['unused'].Sentence) vs $exU"
    Check 'V3 runway: two pools are full now (precedence over the weeks, which are in a second column) and the state of the verdict; the Note carries the thresholds from the settings' ($st['runway'].Sentence -ceq '2 pools full now' -and $st['runway'].Figure -eq 2 -and $st['runway'].Unit -eq 'pools' -and $st['runway'].RunwayWeeks -eq 2.9 -and $st['runway'].State -eq $vw.State -and $st['runway'].Note -ceq 'red inside 4 weeks or full, amber inside 13') "$($st['runway'].Sentence) | $($st['runway'].Note)"
    Check 'V3 unexplained: the signed sum, units; Figure equal; warn' ($st['unexplained'].Figure -eq $gx -and $st['unexplained'].Sentence -like ('{0:N0} units unexplained; *' -f [int]$gx) -and $st['unexplained'].RemainderLicences -eq $gn -and $st['unexplained'].State -eq 'warn') $st['unexplained'].Sentence
    $rcz = (QOn $db "SELECT SUM(ReclaimPerYear) AS V FROM Licence_ReclaimCost WHERE Currency = 'EUR'")[0].V
    Check 'V3 reclaim: the certain saving only (the check-first seat of Dec Last is not in it): r1 r2 r3 on Alpha Full (3 x 100) and r1 on Jan First (200) = 500 EUR, r4 on No Price Jan has no price' ($rcz -eq 500 -and $st['reclaim'].Sentence -ceq '500 EUR certain per year; 1 seat without a price not counted' -and $st['reclaim'].NotPriced -eq 1 -and $st['reclaim'].Figure -eq 500 -and $st['reclaim'].Unit -eq 'EUR' -and $st['reclaim'].State -eq 'good') "$($st['reclaim'].Sentence) $rcz"
    $seats = (QOn $db "SELECT SUM(CASE WHEN Entity IS NULL AND EntityLabel LIKE '6 %' THEN 1 ELSE 0 END) AS U6, SUM(CASE WHEN Entity IS NULL AND EntityLabel NOT LIKE '6 %' THEN 1 ELSE 0 END) AS U7, COUNT(*) AS T FROM Licence_Seat")[0]
    Check 'V3 seats-without-entity: 1 unmapped (e2), 7 unknown (r2 r3 r4 m1 x9 e4 not in the dimension, e3 explicitly unknown); the sentence and Figure use the sum, the two kinds are in two columns' ($seats.U6 -eq 1 -and $seats.U7 -eq 7 -and $st['seats-without-entity'].UnmappedSeats -eq 1 -and $st['seats-without-entity'].UnknownSeats -eq 7 -and $st['seats-without-entity'].Figure -eq 8 -and $st['seats-without-entity'].Sentence -ceq '8 seats without an entity' -and $st['seats-without-entity'].State -eq 'warn') "$($seats.U6) $($seats.U7) $($st['seats-without-entity'].Sentence)"
    Check 'V3 do-not-delete: 2 entries, 1 (the account that is gone) needs a decision; warn' ($st['do-not-delete'].Sentence -ceq '2 entries, 1 needs a decision' -and $st['do-not-delete'].Figure -eq 2 -and $st['do-not-delete'].NeedDecision -eq 1 -and $st['do-not-delete'].State -eq 'warn') $st['do-not-delete'].Sentence
    $np = (QOn $db 'SELECT COUNT(*) AS N FROM Licence_Person')[0].N
    Check 'V3 people: one row per person, counted from Licence_Person' ($st['people'].Figure -eq $np -and $st['people'].Sentence -ceq ('{0:N0} people, one row each' -f $np) -and $st['people'].State -eq 'neutral') $st['people'].Sentence
    $bad = @(); foreach ($t in 'actions', 'unexplained', 'runway', 'seats-without-entity', 'do-not-delete', 'people', 'reclaim', 'briefing') { $x = $st[$t]; if ($null -ne $x.Figure -and (Num $x.Sentence) -ne [double]$x.Figure) { $bad += "$t $($x.Sentence) vs $($x.Figure)" } }
    Check 'V3 the first number of each sentence equals the Figure beside it' ($bad.Count -eq 0) ($bad -join '; ')

    $others = @($all | Where-Object { $_.Topic -ne 'briefing' }); $bc = @($others | Where-Object { $_.State -eq 'crit' }).Count; $bw = @($others | Where-Object { $_.State -eq 'warn' }).Count
    function BriefText([int]$c, [int]$w) { if ($c -eq 0 -and $w -eq 0) { 'Nothing needs action' } elseif ($w -eq 0) { "$c topic$(if ($c -eq 1) { ' needs' } else { 's need' }) action today" } elseif ($c -eq 0) { "$w topic$(if ($w -eq 1) { '' } else { 's' }) to watch" } else { "$c topic$(if ($c -eq 1) { ' needs' } else { 's need' }) action today, $w to watch" } }
    Check 'V3 briefing: counts the crit and warn states of the other topics only, the worst state wins, Figure is the crit count' ($st['briefing'].Sentence -ceq (BriefText $bc $bw) -and $st['briefing'].Figure -eq $bc -and $st['briefing'].State -eq $(if ($bc) { 'crit' } elseif ($bw) { 'warn' } else { 'good' }) -and $bc -ge 1 -and $bw -ge 1) "$($st['briefing'].Sentence) vs $bc/$bw"
    $def = (QOn $db "SELECT sql FROM sqlite_master WHERE name = 'Licence_Status'")[0].sql
    Check 'V3 briefing: the view does not read itself' ($def -notmatch 'FROM\s+Licence_Status|JOIN\s+Licence_Status')
    Check 'V3 overview: all licences of the pool, rounded down: 3,655 of 6,183 units (59.1 %); neutral, Figure the consumed units' ($st['overview'].Sentence -ceq '3,655 of 6,183 units consumed (59.1%)' -and $st['overview'].State -eq 'neutral' -and $st['overview'].UnlimitedLicences -eq 0 -and $st['overview'].Figure -eq 3655 -and $st['overview'].Unit -eq 'units') $st['overview'].Sentence
    Check 'V3 rules-and-settings: rules on of all rules, no setting changed on this fixture, neutral, Figure the rules on' ($st['rules-and-settings'].Sentence -ceq '24 of 24 rules on, no setting changed from default' -and $st['rules-and-settings'].Figure -eq 24 -and $st['rules-and-settings'].SettingsChanged -eq 0 -and $st['rules-and-settings'].State -eq 'neutral') $st['rules-and-settings'].Sentence
    Check 'V3 subscriptions: two subscriptions are ended (s6 is Deleted, s8 is Enabled with a passed date); the trial and the ones with a near date do not make it louder' ($st['subscriptions'].Sentence -ceq '2 subscriptions suspended or ended' -and $st['subscriptions'].Figure -eq 2 -and $st['subscriptions'].State -eq 'crit' -and $st['subscriptions'].Note -like '*renewal or an end*') $st['subscriptions'].Sentence
    $nae = (QOn $db 'SELECT COUNT(*) AS N, COUNT(DISTINCT lower(UserId)) AS P FROM Licence_AssignmentError')[0]
    Check 'V3 assignment-errors: the rows of Licence_AssignmentError and its people' ($nae.N -eq 1 -and $nae.P -eq 1 -and $st['assignment-errors'].Sentence -ceq '1 assignment error on 1 person' -and $st['assignment-errors'].Figure -eq 1 -and $st['assignment-errors'].State -eq 'warn') $st['assignment-errors'].Sentence
    $fo = (QOn $db 'SELECT COUNT(DISTINCT lower(UserId)) AS N, SUM(YearlyPrice) AS V FROM Licence_FamilyOverlap')[0]
    Check 'V3 overlap: one person (e1) holds two licences of the family Suite; the duplicate seat is worth 5 EUR a year' ($fo.N -eq 1 -and $fo.V -eq 5 -and $st['overlap'].Sentence -ceq '1 person holds two licences of one family, 5 EUR per year' -and $st['overlap'].Figure -eq 1 -and $st['overlap'].Unit -eq 'EUR' -and $st['overlap'].State -eq 'warn') $st['overlap'].Sentence
    Check 'V3 guests-free-trial: 1 guest seat (e3), 3 trial seats (r4 on a trial subscription, e3 and e4 on a licence of class Trial)' ($st['guests-free-trial'].Sentence -ceq '1 guest seat, 3 trial seats' -and $st['guests-free-trial'].Figure -eq 1 -and $st['guests-free-trial'].TrialSeats -eq 3 -and $st['guests-free-trial'].State -eq 'neutral') $st['guests-free-trial'].Sentence
    Check 'V3 baseline: 7 people (e1 to e5, x9, z1) are missing P_AF that the baseline for Finance expects; 3 hold a paid licence it does not expect (HEALTHY: e1, e2, x9; the Free and Trial ones are left out)' ($st['baseline'].Sentence -ceq '7 people are missing a licence their baseline expects' -and $st['baseline'].Figure -eq 7 -and $st['baseline'].ExtraPaidPeople -eq 3 -and $st['baseline'].State -eq 'warn' -and $st['baseline'].Unit -eq 'people') $st['baseline'].Sentence
    $ds = (QOn $db 'SELECT COUNT(*) AS S, SUM(HasDirectPath) AS D FROM Licence_Seat')[0]
    Check 'V3 direct-or-group: 9 of 12 seats are assigned directly (the three HEALTHY seats of e1, e2 and x9 come through a group)' ($ds.S -eq 12 -and $ds.D -eq 9 -and $st['direct-or-group'].Sentence -ceq '9 of 12 seats assigned directly (75.0%)' -and $st['direct-or-group'].Figure -eq 9 -and $st['direct-or-group'].State -eq 'neutral') $st['direct-or-group'].Sentence
    $nc = (QOn $db 'SELECT COUNT(*) AS N FROM Licence_UserChange')[0].N
    Check 'V3 changes: two complete loads of graph-user-licenses: x9 gained, z1 lost' ($nc -eq 2 -and $st['changes'].Sentence -ceq '2 seat changes since the previous load' -and $st['changes'].Figure -eq 2 -and $st['changes'].State -eq 'neutral') $st['changes'].Sentence
    $pk = (QOn $db 'SELECT FeedCount, FeedsNotFresh, FeedsNeverCompleted FROM Licence_PackStatus')[0]
    Check 'V3 data-age: the numbers of Licence_PackStatus' ($st['data-age'].Sentence -ceq ("$($pk.FeedsNotFresh) of $($pk.FeedCount) sources not fresh" + $(if ($pk.FeedsNeverCompleted -gt 0) { "; $($pk.FeedsNeverCompleted) never loaded" } else { '' })) -and $st['data-age'].Figure -eq $pk.FeedsNotFresh -and $st['data-age'].State -eq 'warn') $st['data-age'].Sentence

    # ============================================================ V4 thresholds are settings: states and the Note text change, nothing is typed into a view
    Csv $db 'LicenceSetting' "Setting,Value`r`nRunwayCriticalWeeks,5`r`nRunwayWatchWeeks,13`r`n"
    $pj5 = QOn $db 'SELECT SkuPartNumber, RunwayStateKey, RunwayState FROM Licence_Projection'
    Check 'V4 RunwayCriticalWeeks = 5: the three licences of 4.3, 4.4 and 4.6 weeks become Critical; 12.9 weeks stays Watch' ((Sc $pj5 'SkuPartNumber' 'P_DEC31').RunwayState -eq 'Critical' -and (Sc $pj5 'SkuPartNumber' 'P_JAN1').RunwayStateKey -eq 'crit' -and (Sc $pj5 'SkuPartNumber' 'P_JAN2').RunwayStateKey -eq 'crit' -and (Sc $pj5 'SkuPartNumber' 'P_MAR').RunwayState -eq 'Watch')
    Check 'V4 and the Note of the runway status says 5, not 4' ((StatusOf $db)['runway'].Note -ceq 'red inside 5 weeks or full, amber inside 13')
    Csv $db 'LicenceSetting' "Setting,Value`r`nRunwayCriticalWeeks,1`r`nRunwayWatchWeeks,50`r`n"
    $pj5 = QOn $db 'SELECT SkuPartNumber, RunwayStateKey, RunwayState FROM Licence_Projection'
    Check 'V4 RunwayCriticalWeeks 1, RunwayWatchWeeks 50: the 2.9-, 4.3- and 12.9-week licences and the 42.9-week one are Watch; the full ones (100 %) stay Critical' ((Sc $pj5 'SkuPartNumber' 'P_BIG').RunwayState -eq 'Watch' -and (Sc $pj5 'SkuPartNumber' 'P_DEC31').RunwayState -eq 'Watch' -and (Sc $pj5 'SkuPartNumber' 'P_MAR').RunwayState -eq 'Watch' -and (Sc $pj5 'SkuPartNumber' 'P_HEALTHY').RunwayState -eq 'Watch' -and (Sc $pj5 'SkuPartNumber' 'P_AF').RunwayState -eq 'Critical') (($pj5 | ForEach-Object { "$($_.SkuPartNumber)=$($_.RunwayState)" }) -join ',')
    Csv $db 'LicenceSetting' "Setting,Value`r`nRunwayCriticalWeeks,1`r`nRunwayWatchWeeks,50`r`nRunwayFullPercent,70`r`n"
    $pj7 = QOn $db 'SELECT SkuPartNumber, RunwayStateKey, RunwayState FROM Licence_Projection'
    Check 'V4 RunwayFullPercent 70: licences at 76.9 %, 76.3 % and 75.7 % become Critical whatever their run-out; 59.1 %, 52.6 % and 25 % stay Watch' ((Sc $pj7 'SkuPartNumber' 'P_DEC31').RunwayState -eq 'Critical' -and (Sc $pj7 'SkuPartNumber' 'P_JAN1').RunwayState -eq 'Critical' -and (Sc $pj7 'SkuPartNumber' 'P_JAN2').RunwayState -eq 'Critical' -and (Sc $pj7 'SkuPartNumber' 'P_BIG').RunwayState -eq 'Watch' -and (Sc $pj7 'SkuPartNumber' 'P_MAR').RunwayState -eq 'Watch' -and (Sc $pj7 'SkuPartNumber' 'P_HEALTHY').RunwayState -eq 'Watch')
    Check 'V4 the Note follows (1 and 50), and a setting that is not a number is ignored (default stays)' ((StatusOf $db)['runway'].Note -ceq 'red inside 1 weeks or full, amber inside 50')
    Csv $db 'LicenceSetting' "Setting,Value`r`nRunwayCriticalWeeks,soon`r`n"
    Check 'V4 a value that is not a number is ignored: back to 4 and 13' ((StatusOf $db)['runway'].Note -ceq 'red inside 4 weeks or full, amber inside 13')
    Csv $db 'LicenceSetting' "Setting,Value`r`n"
    $stg = QOn $db "SELECT Setting, Value, Source FROM Licence_Setting WHERE Setting IN ('RunwayCriticalWeeks', 'RunwayWatchWeeks', 'RunwayFullPercent', 'ActionsUrgentPriority')"
    Check 'V4 the four settings exist with the defaults 4, 13, 100, 1' ((($stg | Sort-Object Setting | ForEach-Object { "$($_.Setting)=$($_.Value)" }) -join ',') -eq 'ActionsUrgentPriority=1,RunwayCriticalWeeks=4,RunwayFullPercent=100,RunwayWatchWeeks=13')

    # ============================================================ V5 Licence_PackStatus on the fixture
    $ps = QOn $db 'SELECT * FROM Licence_PackStatus'
    $pf = QOn $db "SELECT p.Feed, p.State, f.LastCompleteEndedUtc AS E FROM Mgg_PackFreshness p LEFT JOIN Feed_Freshness f ON f.Feed = p.Feed WHERE p.Pack = 'licences' AND p.Feed IS NOT NULL"
    $notFresh = @($pf | Where-Object { $_.State -ne 'Fresh' }).Count
    Check 'V5 one row; the feeds of the pack are counted, those not Fresh too; graph-licenses (last load on 1 December) is the oldest source' ($ps.Count -eq 1 -and $ps[0].FeedCount -eq $pf.Count -and $ps[0].FeedCount -ge 5 -and $ps[0].FeedsNotFresh -eq $notFresh -and $notFresh -ge 1 -and $ps[0].OldestFeed -eq 'graph-licenses' -and ([string]$ps[0].OldestCompleteUtc) -like '2026-12-01T10:05*') (($ps[0] | Out-String))
    Check 'V5 the time is the END of the load (10:05), not its start (10:00), and the newest is later' (([string]$ps[0].OldestCompleteUtc) -like '2026-12-01T10:05*' -and [string]$ps[0].NewestCompleteUtc -gt [string]$ps[0].OldestCompleteUtc)
    $k = $ps[0].FeedsNotFresh; $nn = $ps[0].FeedCount
    Check 'V5 DataAsOfSentence: oldest source and time, then "k of n sources are/is not fresh"' ($ps[0].DataAsOfSentence -ceq ((NeverOf $db).Prefix + "graph-licenses, 2026-12-01 10:05 UTC. $k of $nn sources " + $(if ($k -eq 1) { 'is' } else { 'are' }) + ' not fresh.')) $ps[0].DataAsOfSentence
    Check 'V5 Currencies: the distinct currencies of the price data joined with ", ", and the money note names them' ($ps[0].Currencies -eq 'EUR, USD' -and $ps[0].MoneyNote -ceq 'Money in EUR, USD at price table prices')

    # ============================================================ V6 Licence_WhatIf
    $wi = QOn $db 'SELECT * FROM Licence_WhatIf'
    $se = QOn $db 'SELECT EntityLabel, COUNT(*) AS Seats, COUNT(DISTINCT lower(UserId)) AS Accounts, SUM(YearlyValue) AS Cost FROM Licence_Seat GROUP BY EntityLabel'
    $bad = @(); foreach ($e in $se) { $w = @($wi | Where-Object { $_.EntityLabel -eq $e.EntityLabel }); $sSeats = ($w | Measure-Object Seats -Sum).Sum; $sCost = ($w | Where-Object { $null -ne $_.YearlyCost } | Measure-Object YearlyCost -Sum).Sum
        if ($sSeats -ne $e.Seats -or [double]$sCost -ne [double]$e.Cost) { $bad += "$($e.EntityLabel): $sSeats/$($e.Seats) $sCost/$($e.Cost)" } }
    Check 'V6 WhatIf: for every entity the seats and the yearly cost over all classes equal the totals of Licence_Seat' ($bad.Count -eq 0 -and $se.Count -ge 3) ($bad -join '; ')
    $cls = @($wi | ForEach-Object { $_.DecisionClass } | Sort-Object -Unique) -join ','
    Check 'V6 WhatIf: the classes are the person''s most certain decision (r1 r2 r3 r4 Certain, m1 Check first, the rest No reclaim signal)' ($cls -eq '1 Certain,2 Check first,No reclaim signal' -and (($wi | Where-Object { $_.DecisionClass -eq '1 Certain' } | Measure-Object Accounts -Sum).Sum) -eq 5 -and (($wi | Where-Object { $_.DecisionClass -eq '1 Certain' } | Measure-Object Seats -Sum).Sum) -eq 5) $cls
    $r1 = @($wi | Where-Object { $_.EntityLabel -eq 'Legal' -and $_.ProductName -eq 'Jan First' })
    Check 'V6 WhatIf: a seat of a person who is Certain on another licence carries the person''s class (r1, Jan First, 200 EUR, Legal)' ($r1.Count -eq 1 -and $r1[0].DecisionClass -eq '1 Certain' -and $r1[0].YearlyCost -eq 200 -and $r1[0].Currency -eq 'EUR' -and $r1[0].Seats -eq 1 -and $r1[0].Accounts -eq 1)
    Check 'V6 WhatIf: no row is counted twice (one row per entity, product, class, currency)' ((QOn $db 'SELECT COUNT(*) AS N FROM (SELECT 1 FROM Licence_WhatIf GROUP BY EntityLabel, ProductName, DecisionClass, Currency HAVING COUNT(*) > 1)')[0].N -eq 0)

    # ============================================================ V6b subscriptions: one row each, the lifecycle state, units against the pool, the months
    $sb = QOn $db 'SELECT * FROM Licence_Subscription ORDER BY SubscriptionId'
    function SB([string]$id) { Sc $sb 'SubscriptionId' $id }
    Check 'V6b Licence_Subscription: nine subscriptions, one row each, data as of the end of the feed''s load (2026-12-01), start dates, product names' ($sb.Count -eq 9 -and @($sb | Where-Object { $_.DataAsOf -ne '2026-12-01' }).Count -eq 0 -and (SB 's1').StartDate -eq '2025-12-20' -and (SB 's1').ProductName -eq 'Alpha Full' -and (SB 's1').Units -eq 60)
    $exp = [ordered]@{ s1 = @(19, 'neutral', 'Next step within 30 days'); s2 = @(76, 'neutral', 'Next step within 90 days'); s3 = @(31, 'neutral', 'Next step within 90 days'); s4 = @(396, 'neutral', 'Later'); s5 = @(30, 'warn', 'Trial ends within 90 days')
                       s6 = @(-30, 'crit', 'Ended'); s7 = @($null, 'neutral', 'No date'); s8 = @(-11, 'crit', 'Ended'); s9 = @(90, 'neutral', 'Next step within 90 days') }
    foreach ($k in $exp.Keys) { $r = SB $k; $e = $exp[$k]; Check "V6b $k : days $($e[0]), $($e[1]), '$($e[2])'" ((Same $r.DaysToNextLifecycle $e[0]) -and $r.LifecycleStateKey -eq $e[1] -and $r.LifecycleState -ceq $e[2]) "$($r.DaysToNextLifecycle) $($r.LifecycleStateKey) $($r.LifecycleState)" }
    Check 'V6b a healthy subscription is neutral whatever its date (never "Ends"), a trial inside the watch days is a warn, Deleted and a passed date are crit' ((SB 's1').LifecycleStateKey -eq 'neutral' -and (SB 's5').IsTrial -eq 1 -and (SB 's5').LifecycleState -ceq 'Trial ends within 90 days' -and (SB 's9').LifecycleState -ceq 'Next step within 90 days' -and (SB 's6').Status -eq 'Deleted' -and (SB 's6').LifecycleStateKey -eq 'crit' -and @($sb | Where-Object { $_.LifecycleStateKey -eq 'neutral' -and $_.LifecycleState -match 'end' -and $_.LifecycleState -notmatch 'Next step' }).Count -eq 0)
    Check 'V6b IsTrial, the sentence says "next lifecycle date" (never "expires"), a subscription with no date says so' ((SB 's5').IsTrial -eq 1 -and (SB 's1').IsTrial -eq 0 -and (SB 's1').LifecycleSentence -ceq 'Alpha Full: next lifecycle date 2026-12-20, 19 days after the data of 2026-12-01' -and (SB 's7').LifecycleSentence -ceq 'Dec Last: no next lifecycle date' -and @($sb | Where-Object { $_.LifecycleSentence -match 'expire' }).Count -eq 0)
    Check 'V6b units against the pool: every licence adds up except March First (100 units of subscriptions, 190 in the pool: -90), shown on its row, nothing hidden' ((SB 's8').PoolEnabledUnits -eq 190 -and (SB 's8').UnitsOfSku -eq 100 -and (SB 's8').UnitsDifference -eq -90 -and (SB 's1').UnitsDifference -eq 0 -and (SB 's2').UnitsDifference -eq 0 -and (SB 's7').UnitsDifference -eq 0 -and (SB 's9').UnitsDifference -eq 0)
    Check 'V6b yearly value: units times the price in force, NULL (not 0) without a price' ((SB 's1').YearlyValue -eq 6000 -and (SB 's3').YearlyValue -eq 5000 -and (SB 's8').YearlyValue -eq 123450 -and (SB 's8').Currency -eq 'USD' -and $null -eq (SB 's5').YearlyValue)
    # every status value of the documentation page (Enabled, Deleted, Suspended, Warning, LockedOut) and one unknown, on a copy of the store
    $dbx = Join-Path $tmp 'scn\status.db'; Copy-Item -LiteralPath $db -Destination $dbx -Force
    Exec $dbx "UPDATE Entra_Subscription SET status = 'Suspended' WHERE id = 's1'; UPDATE Entra_Subscription SET status = 'LockedOut' WHERE id = 's2'; UPDATE Entra_Subscription SET status = 'Warning' WHERE id = 's3'; UPDATE Entra_Subscription SET status = 'Foo' WHERE id = 's4'; UPDATE Entra_Subscription SET isTrial = 1 WHERE id = 's9'; UPDATE Entra_Subscription SET isTrial = 1 WHERE id = 's2'"
    $sx = QOn $dbx 'SELECT * FROM Licence_Subscription ORDER BY SubscriptionId'
    $gx = @{}; foreach ($x in $sx) { $gx[[string]$x.SubscriptionId] = "$($x.LifecycleStateKey):$($x.LifecycleState)" }
    Check 'V6b each status of the documentation page has its own state and word; a trial in grace or locked out follows the status; an unknown status is neutral with the raw value' ($gx['s1'] -ceq 'crit:Suspended' -and $gx['s2'] -ceq 'crit:Locked out' -and $gx['s3'] -ceq 'warn:In grace period' -and $gx['s4'] -ceq 'neutral:Foo' -and $gx['s9'] -ceq 'warn:Trial ends within 90 days' -and $gx['s6'] -ceq 'crit:Ended' -and $gx['s8'] -ceq 'crit:Ended') (($gx.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' ')
    Check 'V6b the subscriptions topic follows: 4 suspended, locked out or ended (s1, s2, s6, s8)' ((StatusOf $dbx)['subscriptions'].Sentence -ceq '4 subscriptions suspended or ended')
    Csv $dbx 'LicenceSetting' "Setting,Value`r`nSubscriptionEndedDays,10`r`n"
    $sx = QOn $dbx 'SELECT * FROM Licence_Subscription ORDER BY SubscriptionId'; $gx = @{}; foreach ($x in $sx) { $gx[[string]$x.SubscriptionId] = "$($x.LifecycleStateKey):$($x.LifecycleState)" }
    Check 'V6b an end older than SubscriptionEndedDays fades: Deleted 30 days ago and a date passed 11 days ago are neutral "Ended earlier" with a setting of 10; Suspended and Locked out stay crit; the topic counts only those' ($gx['s6'] -ceq 'neutral:Ended earlier' -and $gx['s8'] -ceq 'neutral:Ended earlier' -and $gx['s1'] -ceq 'crit:Suspended' -and $gx['s2'] -ceq 'crit:Locked out' -and (StatusOf $dbx)['subscriptions'].Sentence -ceq '2 subscriptions suspended or ended') (($gx.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' ')
    Csv $dbx 'LicenceSetting' "Setting,Value`r`n"
    Exec $dbx "UPDATE Entra_Subscription SET nextLifecycleDateTime = NULL WHERE id = 's6'"
    $x6 = (QOn $dbx "SELECT LifecycleStateKey, LifecycleState FROM Licence_Subscription WHERE SubscriptionId = 's6'")[0]
    Check 'V6b a Deleted subscription with no next lifecycle date (nothing says when it ended) is "Ended earlier", neutral, not red for ever' ($x6.LifecycleStateKey -eq 'neutral' -and $x6.LifecycleState -ceq 'Ended earlier')
    Remove-Item -LiteralPath $dbx -Force
    # the mailbox logon time is a plain fact; the mailbox's own date (MailboxStatsLastActivity) is the later of the last user action and the last interaction, shown beside the usage report's date (MailboxLastActivity) and never mixed with it; the decisions do not move without the logon time
    $rm = (QOn $db "SELECT MailboxLastActivity, MailboxStatsLastActivity, MailboxLastLogon, Decision, Reason FROM Licence_Reclaim WHERE UserPrincipalName = 'm1@contoso.com'")[0]
    Check 'V6b MailboxStatsLastActivity is the later of last user action (2026-06-01) and last interaction (2026-07-15), not the logon time (2026-11-30), which is shown as its own column; it is not mixed into MailboxLastActivity (the usage report''s date)' ($rm.MailboxStatsLastActivity -eq '2026-07-15' -and $rm.MailboxLastLogon -eq '2026-11-30' -and $rm.MailboxLastActivity -ne '2026-07-15') ($rm | Out-String)
    $dbl = Join-Path $tmp 'scn\logon.db'; Copy-Item -LiteralPath $db -Destination $dbl -Force
    Exec $dbl "UPDATE Exo_MailboxStatistics SET LastLogonTime = NULL"; Refresh $dbl
    $d0 = (QOn $db 'SELECT lower(UserId) AS U, lower(SkuId) AS S, Reason, Decision FROM Licence_Reclaim ORDER BY 1, 2, 3') | ForEach-Object { "$($_.U)|$($_.S)|$($_.Reason)|$($_.Decision)" }
    $d1 = (QOn $dbl 'SELECT lower(UserId) AS U, lower(SkuId) AS S, Reason, Decision FROM Licence_Reclaim ORDER BY 1, 2, 3') | ForEach-Object { "$($_.U)|$($_.S)|$($_.Reason)|$($_.Decision)" }
    $cnt = (QOn $db 'SELECT Decision, COUNT(*) AS N FROM Licence_Reclaim GROUP BY Decision ORDER BY Decision') | ForEach-Object { "$($_.Decision)=$($_.N)" }
    Check "V6b without any mailbox logon time every reclaim row keeps its reason and decision ($($d0.Count) rows; $($cnt -join ', '))" (($d0 -join "`n") -ceq ($d1 -join "`n") -and $d0.Count -gt 5)
    Exec $dbl "UPDATE Exo_MailboxStatistics SET LastUserActionTime = NULL, LastInteractionTime = NULL"; Refresh $dbl
    $rl = (QOn $dbl "SELECT MailboxLastActivity, MailboxStatsLastActivity, MailboxLastLogon FROM Licence_Reclaim WHERE UserPrincipalName = 'm1@contoso.com'")[0]
    Check 'V6b with no user action and no interaction the mailbox has no date of its own, although a logon time is landed (nothing falls back on it)' ($null -eq $rl.MailboxStatsLastActivity)
    Remove-Item -LiteralPath $dbl -Force
    # a scan: no view reads the mailbox logon time in a CASE, WHERE, ORDER BY, join or max(); the only use is the plain column MailboxLastLogon
    function Find-LogonUse([string]$Sql) {
        $out = @(); foreach ($line in ($Sql -split "`n")) { $code = ($line -replace '--.*$', ''); if ($code -match 'LastLogonTime|LogonLast|MailboxLastLogon') { if ($code -notmatch 'AS LogonLast\b' -and $code -notmatch 'AS MailboxLastLogon\b') { $out += $code.Trim() } } }
        $out
    }
    $vs = [IO.File]::ReadAllText((Join-Path $root 'reports\licences\views.sql'))
    $bad = @(Find-LogonUse $vs)
    Check 'V6b scan: in views.sql the mailbox logon time appears only as the plain column LogonLast / MailboxLastLogon' ($bad.Count -eq 0) ($bad -join ' | ')
    Check 'V6b scan negative controls: a CASE, a WHERE, an ORDER BY, a max() and a join on the logon column are caught; the plain column is not' ((@(Find-LogonUse "SELECT CASE WHEN x.LastLogonTime < '2020' THEN 1 END").Count -eq 1) -and (@(Find-LogonUse 'SELECT 1 FROM t x WHERE x.LastLogonTime IS NOT NULL').Count -eq 1) -and (@(Find-LogonUse 'SELECT 1 FROM t x ORDER BY x.LastLogonTime').Count -eq 1) -and (@(Find-LogonUse 'SELECT max(x.LastLogonTime, x.LastUserActionTime) AS m FROM t x').Count -eq 1) -and (@(Find-LogonUse 'SELECT 1 FROM t JOIN u ON u.LogonLast = t.a').Count -eq 1) -and (@(Find-LogonUse "(SELECT NULLIF(x.LastLogonTime, '') FROM t x) AS LogonLast").Count -eq 0) -and (@(Find-LogonUse 'substr(d2.LogonLast, 1, 10) END AS MailboxLastLogon').Count -eq 0))
    # the sign-in dates of the directory: the activity of an account is recorded use (Licence_Activity) since the activity-dates merge, so Licence_DoNotDelete no longer reads them; the one reader left is the look-up view Licence_Person, which shows the date as a plain column (how it may be shown is the business of tests\Test-SignInGuard.ps1)
    $signCols = 'LastSignInDateTime|LastNonInteractiveSignInDateTime|LastSuccessfulSignInDateTime'
    $views = [regex]::Matches($vs, '(?ms)^CREATE VIEW (\w+) AS(.*?)(?=^DROP VIEW IF EXISTS|\z)')
    $signUse = @($views | Where-Object { (($_.Groups[2].Value -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n") -match $signCols } | ForEach-Object { $_.Groups[1].Value })
    Check 'V6b scan: the sign-in dates of the directory are read by one view only, the look-up view Licence_Person (a plain column); no state, signal or rule reads them' (($signUse -join ',') -eq 'Licence_Person') ($signUse -join ',')

    $sm = QOn $db 'SELECT * FROM Licence_SubscriptionMonth'
    $months = @($sm | ForEach-Object { $_.Month } | Sort-Object -Unique) -join ','
    function SM([string]$p, [string]$m) { @($sm | Where-Object { $_.ProductName -eq $p -and $_.Month -eq $m })[0] }
    Check 'V6b Licence_SubscriptionMonth: 7 products with subscriptions, 12 months from the month of the data (2026-12 to 2027-11), zeros included' ($sm.Count -eq 84 -and $months -eq '2026-12,2027-01,2027-02,2027-03,2027-04,2027-05,2027-06,2027-07,2027-08,2027-09,2027-10,2027-11') $months
    Check 'V6b the units by month: Alpha Full 60 in 2026-12 and 40 in 2027-02, Zeta Full 100 in 2027-01, No Price Jan 132 in 2026-12, Jan First 131 in 2027-03; nothing for the deleted, the dateless, the passed and the date beyond 12 months' ((SM 'Alpha Full' '2026-12').UnitsEnding -eq 60 -and (SM 'Alpha Full' '2027-02').UnitsEnding -eq 40 -and (SM 'Zeta Full' '2027-01').UnitsEnding -eq 100 -and (SM 'No Price Jan' '2026-12').UnitsEnding -eq 132 -and (SM 'Jan First' '2027-03').UnitsEnding -eq 131 -and (($sm | Where-Object { $_.ProductName -in 'Dec Last', 'March First', 'Healthy One' } | Measure-Object UnitsEnding -Sum).Sum) -eq 0 -and (($sm | Measure-Object UnitsEnding -Sum).Sum) -eq 463)
    Check 'V6b the value by month: Alpha Full 2026-12 is 6000 EUR; No Price Jan has no value (NULL), and 2026-12 starts on the first of the month' ((SM 'Alpha Full' '2026-12').YearlyValueEnding -eq 6000 -and (SM 'Alpha Full' '2026-12').Currency -eq 'EUR' -and $null -eq (SM 'No Price Jan' '2026-12').YearlyValueEnding -and (SM 'Alpha Full' '2026-12').MonthStart -eq '2026-12-01' -and (SM 'Alpha Full' '2026-12').Subscriptions -eq 1)
    # drift noise: free and trial classes (P_ZF Free, P_MAR Trial by LicenceClass.csv) are marked, not removed
    $dr = QOn $db 'SELECT * FROM Licence_Drift'
    Check 'V6b Licence_Drift: 13 rows (7 Missing, 6 Extra), the 3 Extra rows of the Free and Trial licences have IsNoise 1 and ProductClass Free or Trial; no row is removed' ($dr.Count -eq 13 -and @($dr | Where-Object { $_.Kind -eq 'Missing' }).Count -eq 7 -and @($dr | Where-Object { $_.IsNoise -eq 1 }).Count -eq 3 -and (($dr | Where-Object { $_.IsNoise -eq 1 } | ForEach-Object { $_.ProductClass } | Sort-Object) -join ',') -eq 'Free,Trial,Trial' -and @($dr | Where-Object { $_.IsNoise -eq 0 -and $_.ProductClass -ne 'Paid' }).Count -eq 0) ($dr | Out-String)
    $dact = QOn $db "SELECT ObjectKey, Detail FROM Licence_ActionAll WHERE Rule = 'drift' ORDER BY ObjectKey"
    Check 'V6b the drift rule leaves the noise out by default: P_AF (7 miss it) and P_HEALTHY (3 hold it), not P_ZF or P_MAR' ((($dact | ForEach-Object { $_.ObjectKey }) -join ',') -eq 'P_AF,P_HEALTHY' -and $dact[0].Detail -like '7 users miss it*') (($dact | ForEach-Object { $_.ObjectKey }) -join ',')
    Csv $db 'LicenceSetting' "Setting,Value`r`nDriftIncludeFree,1`r`n"
    Refresh $db
    $dact = QOn $db "SELECT ObjectKey FROM Licence_ActionAll WHERE Rule = 'drift' ORDER BY ObjectKey"
    Check 'V6b DriftIncludeFree = 1: the free and trial licences count again (P_AF, P_HEALTHY, P_MAR, P_ZF)' ((($dact | ForEach-Object { $_.ObjectKey }) -join ',') -eq 'P_AF,P_HEALTHY,P_MAR,P_ZF') (($dact | ForEach-Object { $_.ObjectKey }) -join ',')
    Csv $db 'LicenceSetting' "Setting,Value`r`n"; Refresh $db

    # the licence class on every per-licence view a class filter reaches: the same value as Licence_Product.Class for the row's licence, with the key and the product name beside it
    $bad = @(); $cnt = 0
    foreach ($v in 'Licence_Projection', 'Licence_Demand', 'Licence_UserChange', 'Licence_PoolHistory', 'Licence_Cost', 'Licence_ReclaimCost', 'Licence_Reconcile') {
        $cols = @((QOn $db "SELECT name FROM pragma_table_info('$v')") | ForEach-Object { $_.name })
        $n = (QOn $db "SELECT COUNT(*) AS N FROM $v")[0].N; $cnt += $n
        $m = (QOn $db "SELECT COUNT(*) AS N FROM $v x LEFT JOIN Licence_Product p ON lower(p.SkuId) = lower(x.SkuId) WHERE x.Class IS NULL OR p.SkuId IS NULL OR x.Class <> p.Class OR x.SkuId IS NULL OR x.ProductName IS NULL OR x.ProductName = ''")[0].N
        if ($cols[-1] -ne 'Class' -or $cols -notcontains 'SkuId' -or $cols -notcontains 'ProductName' -or $n -eq 0 -or $m -ne 0) { $bad += "$v last=$($cols[-1]) rows=$n bad=$m" }
    }
    $cl = @((QOn $db 'SELECT DISTINCT Class FROM Licence_Projection') | ForEach-Object { $_.Class } | Sort-Object) -join ','
    Check "V6b the seven views (Projection, Demand, UserChange, PoolHistory, Cost, ReclaimCost, Reconcile; $cnt rows) carry Class as the last column, equal to Licence_Product.Class of the row's licence, with SkuId and ProductName" ($bad.Count -eq 0 -and $cl -eq 'Free,Paid,Trial') (($bad -join '; ') + " classes=$cl")

    # ============================================================ V7 every branch of the sentences, on a scratch copy with invented inputs
    $dbs = Join-Path $tmp 'scn\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbs); Copy-Item -LiteralPath $db -Destination $dbs
    function Prio([int[]]$p) { Vals @('Priority') @($p | ForEach-Object { , @($_) }) }
    # actions
    $cases = @(
        @{ P = @();                  T = '0 open actions';                   S = 'good'; F = 0 }
        @{ P = @(3);                 T = '1 open action';                    S = 'warn'; F = 1 }
        @{ P = @(2, 3, 3);           T = '3 open actions';                   S = 'warn'; F = 3 }
        @{ P = @(1, 2);              T = '2 open actions, 1 priority 1';     S = 'crit'; F = 2 }
        @{ P = @(1);                 T = '1 open action, 1 priority 1';      S = 'crit'; F = 1 }
        @{ P = 'BIG'; T = '1,235 open actions, 3 priority 1'; S = 'crit'; F = 1235 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_ActionEntity = $(if ($c.P -eq 'BIG') { 'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 1235) SELECT CASE WHEN i <= 3 THEN 1 ELSE 3 END AS Priority FROM n' } else { Prio $c.P }) }; $a = (StatusOf $dbs)['actions']; Check "V7 actions $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F) "$($a.Sentence) $($a.State) $($a.Figure)" }
    Csv $dbs 'LicenceSetting' "Setting,Value`r`nActionsUrgentPriority,2`r`n"
    Scn $dbs @{ Licence_ActionEntity = (Prio @(1, 2, 3)) }; $a = (StatusOf $dbs)['actions']
    Check 'V7 actions: the urgent priority is a setting (2): priority 1 and 2 are urgent and the words say "priority 2"' ($a.Sentence -ceq '3 open actions, 2 priority 2' -and $a.State -eq 'crit') $a.Sentence
    Csv $dbs 'LicenceSetting' "Setting,Value`r`n"
    # unused
    $cases = @(
        @{ R = @();                                                  T = 'No unused cost';                              S = 'good'; F = $null; U = $null }
        @{ R = @(, @($null, $null, 0, $null));                       T = 'No unused cost';                              S = 'good'; F = $null; U = $null }
        @{ R = @(, @('EUR', 0, 0, 5));                               T = '0 EUR unused per year';                       S = 'good'; F = 0;       U = 'EUR' }
        @{ R = @(, @('EUR', 1234567.4, 5, 5));                       T = '1,234,567 EUR unused per year';               S = 'warn'; F = 1234567; U = 'EUR' }
        @{ R = @(@('EUR', 100, 1, 5), @('USD', 50.4, 1, 5), @('EUR', 23, 1, 5)); T = '123 EUR, 50 USD unused per year';     S = 'warn'; F = $null;   U = 'EUR, USD' }
        @{ R = @(, @($null, $null, 7, $null));                       T = 'No unused cost; 7 units without a price not counted'; S = 'good'; F = $null; U = $null; NP = 7 }
        @{ R = @(@('EUR', 100, 1, 5), @($null, $null, 1, $null));    T = '100 EUR unused per year; 1 unit without a price not counted'; S = 'warn'; F = 100; U = 'EUR'; NP = 1 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Cost = (CostV $c.R) }; $a = (StatusOf $dbs)['unused']; Check "V7 unused: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and (Same $a.Figure $c.F) -and (Same $a.Unit $c.U) -and (Same $a.NotPriced $(if ($c.NP) { $c.NP } else { 0 }))) "$($a.Sentence) $($a.State) [$($a.Figure)] [$($a.Unit)]" }
    # runway (stubbed projection)
    $pc = @('SkuId', 'SkuPartNumber', 'ProductName', 'RunOutDate', 'WeeksToRunOut', 'UnitsToBuy3M', 'Cost3M', 'Currency', 'CertainSeats', 'DaysGainedByReclaim', 'RunwayStateKey', 'RunwaySentence', 'IsFull', 'DemandUnits', 'PurchasedUnits', 'ProjectionState', 'Loads')
    Scn $dbs @{}; $vv = VerdictOf $dbs; $a = (StatusOf $dbs)['runway']
    Check 'V7 runway, no licence has a run-out date: the sentence, neutral, no figure; the status says "No run-out date", neutral, Note still carries the thresholds' ($vv['runway'].Sentence -ceq 'No licence has a run-out date. The per-licence list says why.' -and $vv['runway'].State -eq 'neutral' -and $a.Sentence -ceq 'No run-out date' -and $a.State -eq 'neutral' -and $null -eq $a.Figure -and $null -eq $a.Unit -and $a.Note -ceq 'red inside 4 weeks or full, amber inside 13')
    $rows = @(@('s1', 'P_B', 'B Prod', '2027-01-02', 8.5, 3, 30, 'EUR', 2, 14, 'warn', 'B Prod runs out: Saturday 2 January 2027, 8.5 weeks'), @('s2', 'P_A', 'A Prod', '2027-01-02', 8.5, 1, $null, $null, 0, 0, 'crit', 'A Prod runs out: Saturday 2 January 2027, 8.5 weeks'),
              @('s3', 'P_C', 'C Prod', '2026-12-31', 7.0, 0, 0, 'EUR', 0, 0, 'good', 'C Prod runs out: x'), @('s4', 'P_D', 'D Prod', $null, $null, $null, $null, $null, $null, $null, 'neutral', 'No run-out date for this licence.'))
    $rows = @($rows | ForEach-Object { , @($_ + @(0, $null, $null)) })
    Scn $dbs @{ Licence_Projection = (Vals $pc $rows) }; $vv = VerdictOf $dbs; $a = (StatusOf $dbs)['runway']
    Check 'V7 runway: the earliest date wins (31 December before 2 January), its state and figures; a licence with no date is never chosen' ($vv['runway'].Product -eq 'C Prod' -and $vv['runway'].State -eq 'good' -and $vv['runway'].WeeksToRunOut -eq 7 -and $vv['runway'].Sentence -ceq 'C Prod runs out first: x' -and $a.Sentence -ceq '7.0 weeks to run-out' -and $a.Figure -eq 7 -and $a.State -eq 'good') "$($vv['runway'].Sentence)"
    Scn $dbs @{ Licence_Projection = (Vals $pc @($rows[0], $rows[1], $rows[3])) }; $vv = VerdictOf $dbs; $a = (StatusOf $dbs)['runway']
    Check 'V7 runway: two licences on one date: the product first in alphabetical order (A Prod), with its own state' ($vv['runway'].Product -eq 'A Prod' -and $vv['runway'].State -eq 'crit' -and $vv['runway'].Sentence -ceq 'A Prod runs out first: Saturday 2 January 2027, 8.5 weeks' -and $a.State -eq 'crit' -and $a.Sentence -ceq '8.5 weeks to run-out')
    # full pools lead (a pool at 100 % is the most urgent case whatever its dates)
    function Fu([string]$p, $dem, $pur) { , @("f$p", "P_$p", $p, $null, $null, $null, $null, $null, $null, $null, 'crit', ("$p is full now: $pur of $pur units consumed" + $(if ($dem -gt $pur) { ", and groups ask for $dem" } else { '' }) + '.'), 1, $dem, $pur) }
    $nxt = $rows[2]
    Scn $dbs @{ Licence_Projection = (Vals $pc @(, (Fu 'F1' 63 50))) }; $vv = VerdictOf $dbs; $a = (StatusOf $dbs)['runway']
    Check 'V7 runway, one pool full, nothing else: its sentence alone, crit; status "1 pool full now"' ($vv['runway'].Sentence -ceq 'F1 is full now: 50 of 50 units consumed, and groups ask for 63.' -and $vv['runway'].State -eq 'crit' -and $vv['runway'].FullLicences -eq 1 -and $null -eq $vv['runway'].Product -and $a.Sentence -ceq '1 pool full now' -and $a.Figure -eq 1 -and $a.State -eq 'crit') $vv['runway'].Sentence
    Scn $dbs @{ Licence_Projection = (Vals $pc @((Fu 'F1' 40 50), $nxt, $rows[3])) }; $vv = VerdictOf $dbs
    Check 'V7 runway, one pool full and another runs out: the full one leads, then "Next:" (no demand above purchased: no demand clause); the state is crit although the next one is good' ($vv['runway'].Sentence -ceq 'F1 is full now: 50 of 50 units consumed. Next: C Prod runs out x' -and $vv['runway'].State -eq 'crit' -and $vv['runway'].Product -eq 'C Prod' -and $vv['runway'].FullLicences -eq 1) $vv['runway'].Sentence
    $fs = @((Fu 'F1' 60 50), (Fu 'F2' 80 50), (Fu 'F3' 50 50), (Fu 'F4' 55 50), (Fu 'F5' 0 50))
    Scn $dbs @{ Licence_Projection = (Vals $pc @($fs[0], $fs[1])) }; $vv = VerdictOf $dbs
    Check 'V7 runway, two pools full: ordered by how far demand is over purchased (F2 30, F1 10)' ($vv['runway'].Sentence -ceq '2 licences are full now: F2 and F1.' -and $vv['runway'].FullLicences -eq 2) $vv['runway'].Sentence
    Scn $dbs @{ Licence_Projection = (Vals $pc @($fs[0], $fs[1], $fs[2])) }; $vv = VerdictOf $dbs
    Check 'V7 runway, three pools full: F2, F1 and F3 (demand not above purchased: by name)' ($vv['runway'].Sentence -ceq '3 licences are full now: F2, F1 and F3.') $vv['runway'].Sentence
    Scn $dbs @{ Licence_Projection = (Vals $pc @($fs[0], $fs[1], $fs[2], $fs[3], $fs[4], $nxt)) }; $vv = VerdictOf $dbs; $a = (StatusOf $dbs)['runway']
    Check 'V7 runway, five pools full: the three most over-demanded, "and 2 more", then Next; status "5 pools full now" with the weeks of the next one as a second figure' ($vv['runway'].Sentence -ceq '5 licences are full now: F2, F1, F4 and 2 more. Next: C Prod runs out x' -and $a.Sentence -ceq '5 pools full now' -and $a.Figure -eq 5 -and $a.RunwayWeeks -eq 7) "$($vv['runway'].Sentence) | $($a.Sentence)"
    # runway with too little history: a sentence that says so, not "No run-out date"
    $sh1 = @('s1', 'P_A', 'A Prod', $null, $null, $null, $null, $null, $null, $null, 'neutral', $null, 0, $null, 100, 'History too short', 2)
    $sh2 = @('s2', 'P_B', 'B Prod', $null, $null, $null, $null, $null, $null, $null, 'neutral', $null, 0, $null, 100, 'History too short', 3)
    $shn = @('s3', 'P_C', 'C Prod', $null, $null, $null, $null, $null, $null, $null, 'neutral', $null, 0, $null, 100, 'Not growing', 9)
    Scn $dbs @{ Licence_Projection = (Vals $pc @(, $sh1)) }; $a = (StatusOf $dbs)['runway']
    Check 'V7b runway, one licence with too little history: "Not enough history", the settings 4 loads and 14 days, the most loads so far; neutral, no figure, a sentence and not an empty value' ($a.Sentence -ceq 'Not enough history to project a run-out: 1 licence has fewer than 4 complete loads or less than 14 days of pool history (the most loads of any is 2)' -and $a.State -eq 'neutral' -and $null -eq $a.Figure) $a.Sentence
    Scn $dbs @{ Licence_Projection = (Vals $pc @($sh1, $sh2)) }; $a = (StatusOf $dbs)['runway']
    Check 'V7b runway, two licences: plural, the largest number of loads' ($a.Sentence -ceq 'Not enough history to project a run-out: 2 licences have fewer than 4 complete loads or less than 14 days of pool history (the most loads of any is 3)') $a.Sentence
    Scn $dbs @{ Licence_Projection = (Vals $pc @($sh1, $shn)) }; $a = (StatusOf $dbs)['runway']
    Check 'V7b runway: a licence whose history is long enough and that does not grow is a projection, so the plain "No run-out date" stays' ($a.Sentence -ceq 'No run-out date') $a.Sentence
    $nr = (StatusOf $db)['reclaim']
    Check 'V7c the reclaim topic carries "Signals, not proof." and the retention caveat as its Note' ($nr.Note -like 'Signals, not proof. *' -and $nr.Note -like '*cannot be seen here.') $nr.Note
    # group-licensing and unexplained
    $cases = @(
        @{ R = @();                                  V = 'No mismatch found between group membership and licences.'; VS = 'good'; U = '0 units unexplained'; US = 'good'; UF = 0; UN = 0 }
        @{ R = @(, @(0, 0, 0));                      V = 'No mismatch found between group membership and licences.'; VS = 'good'; U = '0 units unexplained'; US = 'good'; UF = 0; UN = 0 }
        @{ R = @(, @(1, 1, 1));                      V = 'Group membership and licences do not match: 1 group membership without the licence the group gives, 1 licence held through a group the holder is not in, 1 unit unexplained.'; VS = 'warn'; U = '1 unit unexplained'; US = 'warn'; UF = 1; UN = 1 }
        @{ R = @(@(2, 0, 1000), @(1, 3, 234));       V = 'Group membership and licences do not match: 3 group memberships without the licence the group gives, 3 licences held through a group the holder is not in, 1,234 units unexplained.'; VS = 'warn'; U = '1,234 units unexplained'; US = 'warn'; UF = 1234; UN = 2 }
        @{ R = @(, @(0, 0, -1));                     V = 'Group membership and licences do not match: 0 group memberships without the licence the group gives, 0 licences held through a group the holder is not in, -1 unit unexplained.'; VS = 'warn'; U = '-1 unit unexplained'; US = 'warn'; UF = -1; UN = 1 }
        @{ R = @(@(0, 0, 2), @(0, 0, -2), @(0, 0, 0)); V = 'Group membership and licences do not match: 0 group memberships without the licence the group gives, 0 licences held through a group the holder is not in, 2 licences have an unexplained remainder that cancels out in total.'; VS = 'warn'; U = '2 licences with a remainder that cancels out'; US = 'warn'; UF = 0; UN = 2 }
        @{ R = @(@(1, 0, 2), @(0, 0, -2));           V = 'Group membership and licences do not match: 1 group membership without the licence the group gives, 0 licences held through a group the holder is not in, 2 licences have an unexplained remainder that cancels out in total.'; VS = 'warn'; U = '2 licences with a remainder that cancels out'; US = 'warn'; UF = 0; UN = 2 })
    $ci = 0; foreach ($c in $cases) { $ci++; Scn $dbs @{ Licence_Reconcile = (Vals @('MembersWithoutLicence', 'LicensedNotMember', 'Unexplained') $c.R) }; $g = (VerdictOf $dbs)['group-licensing']; $u = (StatusOf $dbs)['unexplained']
        Check "V7 group-licensing case ${ci}: $($c.V)" ($g.Sentence -ceq $c.V -and $g.State -eq $c.VS -and $g.Unexplained -eq $c.UF -and $g.LicencesWithRemainder -eq $c.UN) "$($g.Sentence) $($g.State)"
        Check "V7 unexplained case ${ci}: $($c.U)" ($u.Sentence -ceq ($c.U + '; the seat rows match the consumed units') -and $u.State -eq $c.US -and $u.Figure -eq $c.UF -and $u.RemainderLicences -eq $c.UN) "$($u.Sentence) $($u.State) $($u.Figure)" }
    # reclaim
    $cases = @(
        @{ P = @();                              R = @();                                    T = '0 certain per year';                 S = 'neutral'; F = 0;    U = $null }
        @{ P = @(, @('EUR'));                    R = @();                                    T = '0 EUR certain per year';             S = 'neutral'; F = 0;    U = 'EUR' }
        @{ P = @(, @('EUR'));                    R = @(, @('EUR', 2500.4, 0));                T = '2,500 EUR certain per year';         S = 'good';    F = 2500; U = 'EUR' }
        @{ P = @(, @('EUR'));                    R = @(, @('EUR', 100, 6));                  T = '100 EUR certain per year; 6 seats without a price not counted'; S = 'good'; F = 100; U = 'EUR'; NP = 6 }
        @{ P = @(, @('EUR'));                    R = @(, @('EUR', 100, 1));                  T = '100 EUR certain per year; 1 seat without a price not counted'; S = 'good'; F = 100; U = 'EUR'; NP = 1 }
        @{ P = @(@('EUR'), @('USD'));            R = @(@('EUR', 1000, 0), @('USD', 1234.6, 0));    T = '1,000 EUR, 1,235 USD certain per year'; S = 'good'; F = $null; U = 'EUR, USD' })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Price = (Vals @('Currency') $c.P); Licence_ReclaimCost = (RcV $c.R) }; $a = (StatusOf $dbs)['reclaim']; Check "V7 reclaim: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and (Same $a.Figure $c.F) -and (Same $a.Unit $c.U) -and (Same $a.NotPriced $(if ($c.NP) { $c.NP } else { 0 }))) "$($a.Sentence) [$($a.Figure)] [$($a.Unit)]" }
    # seats without entity
    $cases = @(
        @{ R = @();                                                                         T = '0 seats without an entity'; S = 'good'; F = 0; A = 0; B = 0 }
        @{ R = @(, @('Legal', 'Legal'));                                                    T = '0 seats without an entity'; S = 'good'; F = 0; A = 0; B = 0 }
        @{ R = @(, @($null, '6 Unmapped'));                                                 T = '1 seat without an entity';  S = 'warn'; F = 1; A = 1; B = 0 }
        @{ R = @(@('Legal', 'Legal'), @($null, '6 Unmapped'), @($null, '7 Unknown'), @($null, '7 Unknown')); T = '3 seats without an entity'; S = 'warn'; F = 3; A = 1; B = 2 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Seat = (SeatV $c.R) }; $a = (StatusOf $dbs)['seats-without-entity']; Check "V7 seats: $($c.T) ($($c.A) unmapped, $($c.B) unknown)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F -and $a.UnmappedSeats -eq $c.A -and $a.UnknownSeats -eq $c.B) "$($a.Sentence)" }
    # do-not-delete
    $cases = @(
        @{ R = @();                                      T = '0 entries';                  S = 'neutral'; F = 0; M = 0 }
        @{ R = @('OK');                                  T = '1 entry';                    S = 'neutral'; F = 1; M = 0 }
        @{ R = @('OK', 'Past review date');              T = '2 entries, 1 needs a decision'; S = 'warn'; F = 2; M = 1 }
        @{ R = @('No review date', 'No reference', 'OK'); T = '3 entries, 2 need a decision'; S = 'warn'; F = 3; M = 2 }
        @{ R = @('Account not found');                   T = '1 entry, 1 needs a decision'; S = 'warn'; F = 1; M = 1 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_DoNotDelete = (Vals @('Signal') @($c.R | ForEach-Object { , @($_) })) }; $a = (StatusOf $dbs)['do-not-delete']; Check "V7 do-not-delete: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F -and $a.NeedDecision -eq $c.M) "$($a.Sentence)" }
    # people
    foreach ($c in @(@(0, '0 people, one row each'), @(1, '1 person, one row each'), @(5, '5 people, one row each'))) { Scn $dbs @{ Licence_Person = (Vals @('UserId') @(if ($c[0] -gt 0) { 1..$c[0] | ForEach-Object { , @("u$_") } })) }; $a = (StatusOf $dbs)['people']; Check "V7 people: $($c[1])" ($a.Sentence -ceq $c[1] -and $a.Figure -eq $c[0] -and $a.State -eq 'neutral') "$($a.Sentence)" }
    # states only from the closed set across every scenario above is checked per row; the last scenario once more on all rows
    # overview
    $cases = @(
        @{ R = @();                              T = 'No purchased units on record'; F = $null }
        @{ R = @(, @(0, 5));                     T = 'No purchased units on record'; F = 5 }
        @{ R = @(, @($null, $null));             T = 'No purchased units on record'; F = $null }
        @{ R = @(, @(100, 100));                 T = '100 of 100 units consumed (100.0%)'; F = 100 }
        @{ R = @(, @(1, 1));                     T = '1 of 1 unit consumed (100.0%)'; F = 1 }
        @{ R = @(, @(10000, 9996));              T = '9,996 of 10,000 units consumed (99.9%)'; F = 9996 }
        @{ R = @(@(1200, 300), @(800, 0));       T = '300 of 2,000 units consumed (15.0%)'; F = 300 }
        @{ R = @(@(1000, 250), @(1000000, 7));   T = '250 of 1,000 units consumed (25.0%); 1 free offer with unlimited units not counted'; F = 250; K = 1 }
        @{ R = @(@(1000, 250), @(1000000, 7), @(2500000, 0)); T = '250 of 1,000 units consumed (25.0%); 2 free offers with unlimited units not counted'; F = 250; K = 2 }
        @{ R = @(, @(1000000, 7));               T = 'No purchased units on record; 1 free offer with unlimited units not counted'; F = $null; K = 1 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Pool = (Vals @('EnabledUnits', 'ConsumedUnits') $c.R) }; $a = (StatusOf $dbs)['overview']; Check "V7 overview: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq 'neutral' -and (Same $a.Figure $c.F) -and $a.UnlimitedLicences -eq [int]$c.K) "$($a.Sentence) [$($a.Figure)]" }
    # rules-and-settings (the real Licence_Rule and settings of the scratch copy)
    Csv $dbs 'LicenceRule' "Rule,Enabled,Priority`r`nshortfall,0,`r`ndrift,off,`r`n"
    Csv $dbs 'LicenceSetting' "Setting,Value`r`nNewDays,40`r`n"
    $a = (StatusOf $dbs)['rules-and-settings']
    Check 'V7 rules-and-settings: two rules off, one setting changed' ($a.Sentence -ceq '22 of 24 rules on, 1 setting changed from default' -and $a.Figure -eq 22 -and $a.SettingsChanged -eq 1 -and $a.State -eq 'neutral') $a.Sentence
    Csv $dbs 'LicenceSetting' "Setting,Value`r`nNewDays,40`r`nListStaleDays,9`r`nNameHintWords,legal`r`n"
    $a = (StatusOf $dbs)['rules-and-settings']
    Check 'V7 rules-and-settings: three settings changed (a text setting counts too)' ($a.Sentence -ceq '22 of 24 rules on, 3 settings changed from default' -and $a.SettingsChanged -eq 3) $a.Sentence
    Csv $dbs 'LicenceRule' "Rule,Enabled,Priority`r`n"; Csv $dbs 'LicenceSetting' "Setting,Value`r`n"
    # data-age
    $cases = @(
        @{ R = @(0, 0, $null, 0); T = 'No source is registered';           S = 'neutral'; F = 0 }
        @{ R = @(3, 3, $null, 3); T = 'Nothing has been collected yet';    S = 'neutral'; F = 3 }
        @{ R = @(5, 0, 't', 0);   T = 'All 5 sources fresh';               S = 'good';    F = 0 }
        @{ R = @(1, 0, 't', 0);   T = 'The only source is fresh';          S = 'good';    F = 0 }
        @{ R = @(5, 1, 't', 0);   T = '1 of 5 sources not fresh';          S = 'warn';    F = 1 }
        @{ R = @(1, 1, 't', 0);   T = '1 of 1 source not fresh';           S = 'warn';    F = 1 }
        @{ R = @(8, 3, 't', 0);   T = '3 of 8 sources not fresh';          S = 'warn';    F = 3 }
        @{ R = @(8, 3, 't', 2);   T = '3 of 8 sources not fresh; 2 never loaded'; S = 'warn'; F = 3 }
        @{ R = @(8, 1, 't', 1);   T = '1 of 8 sources not fresh; 1 never loaded'; S = 'warn'; F = 1 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_PackStatus = (Vals @('FeedCount', 'FeedsNotFresh', 'OldestCompleteUtc', 'FeedsNeverCompleted') @(, $c.R)) }; $a = (StatusOf $dbs)['data-age']; Check "V7 data-age: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F) "$($a.Sentence)" }
    # subscriptions
    function SubV($rows) { Vals @('LifecycleStateKey', 'LifecycleState', 'IsTrial', 'SkuId') $rows }
    $nx = @('neutral', 'Next step within 90 days', 0, 's1'); $tr = @('warn', 'Trial ends within 90 days', 1, 's1'); $gr = @('warn', 'In grace period', 0, 's1'); $su = @('crit', 'Suspended', 0, 's1'); $en = @('crit', 'Ended', 0, 's1'); $lt = @('neutral', 'Later', 0, 's1'); $nd = @('neutral', 'No date', 0, 's1')
    $cases = @(
        @{ R = @();                         T = 'No subscription has a lifecycle date within 90 days'; S = 'neutral'; F = 0 }
        @{ R = @(, $nx);                    T = '1 subscription has its next lifecycle date within 90 days'; S = 'neutral'; F = 1 }
        @{ R = @($nx, $nx, $lt);            T = '2 subscriptions have their next lifecycle date within 90 days'; S = 'neutral'; F = 2 }
        @{ R = @($lt, $nd);                 T = 'No subscription has a lifecycle date within 90 days'; S = 'neutral'; F = 0 }
        @{ R = @(, $tr);                    T = '1 trial ends within 90 days'; S = 'warn'; F = 1 }
        @{ R = @($tr, $tr, $nx);            T = '2 trials end within 90 days'; S = 'warn'; F = 2 }
        @{ R = @(, $gr);                    T = '1 subscription is in a grace period'; S = 'warn'; F = 1 }
        @{ R = @($gr, $gr, $gr, $tr);       T = '3 subscriptions are in a grace period'; S = 'warn'; F = 3 }
        @{ R = @(, $su);                    T = '1 subscription suspended or ended'; S = 'crit'; F = 1 }
        @{ R = @($en, @('crit', 'Locked out', 0, 's1'), $gr, $tr, $nx); T = '2 subscriptions suspended or ended'; S = 'crit'; F = 2 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Subscription = (SubV $c.R) }; $a = (StatusOf $dbs)['subscriptions']; Check "V7 subscriptions: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F) "$($a.Sentence) $($a.State) $($a.Figure)" }
    Csv $dbs 'LicenceSetting' "Setting,Value`r`nSubscriptionWatchDays,20`r`n"
    Scn $dbs @{ Licence_Subscription = (SubV @(, @('warn', 'Trial ends within 20 days', 1, 's1'))) }; $a = (StatusOf $dbs)['subscriptions']
    Check 'V7 subscriptions: the days are a setting (20): the sentence says 20' ($a.Sentence -ceq '1 trial ends within 20 days' -and $a.State -eq 'warn') $a.Sentence
    Csv $dbs 'LicenceSetting' "Setting,Value`r`n"
    # assignment-errors
    $cases = @(
        @{ R = @();                          T = '0 assignment errors on 0 people'; S = 'good'; F = 0 }
        @{ R = @(, @('u1'));                 T = '1 assignment error on 1 person'; S = 'warn'; F = 1 }
        @{ R = @(@('u1'), @('U1'), @('u2')); T = '3 assignment errors on 2 people'; S = 'warn'; F = 3 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_AssignmentError = (Vals @('UserId') $c.R) }; $a = (StatusOf $dbs)['assignment-errors']; Check "V7 assignment-errors: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F) "$($a.Sentence)" }
    # overlap
    $cases = @(
        @{ R = @();                                                T = '0 people hold two licences of one family'; S = 'good'; F = 0; U = $null }
        @{ R = @(, @('u1', 5, 'EUR'));                             T = '1 person holds two licences of one family, 5 EUR per year'; S = 'warn'; F = 1; U = 'EUR' }
        @{ R = @(@('u1', 5, 'EUR'), @('u1', 7, 'EUR'), @('u2', 3, 'USD')); T = '2 people hold two licences of one family, 12 EUR, 3 USD per year'; S = 'warn'; F = 2; U = 'EUR, USD' }
        @{ R = @(, @('u1', $null, $null));                         T = '1 person holds two licences of one family'; S = 'warn'; F = 1; U = $null })
    foreach ($c in $cases) { Scn $dbs @{ Licence_FamilyOverlap = (Vals @('UserId', 'YearlyPrice', 'Currency') $c.R) }; $a = (StatusOf $dbs)['overlap']; Check "V7 overlap: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and $a.Figure -eq $c.F -and (Same $a.Unit $c.U)) "$($a.Sentence) [$($a.Unit)]" }
    # guests-free-trial and direct-or-group
    function SeatF($rows) { 'SELECT *, NULL AS ReclaimDecision, NULL AS YearlyValue, NULL AS Currency, NULL AS EntityGroupLabel FROM (' + (Vals @('Entity', 'EntityLabel', 'UserType', 'HasDirectPath', 'SkuId') $rows) + ')' }
    $cases = @(
        @{ R = @();                                                                                T = '0 guest seats, 0 trial seats'; G = 0; TS = 0 }
        @{ R = @(, @('E', 'E', 'Guest', 1, 'trial1'));                                             T = '1 guest seat, 1 trial seat'; G = 1; TS = 1 }
        @{ R = @(@('E', 'E', 'Guest', 1, 'x'), @('E', 'E', 'guest', 0, 'x'), @('E', 'E', 'Member', 1, 'trial1'), @('E', 'E', 'Member', 1, 'cls1')); T = '2 guest seats, 2 trial seats'; G = 2; TS = 2 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Seat = (SeatF $c.R); Licence_Subscription = (SubV @(, @('warn', 'Trial ends within 90 days', 1, 'trial1'))); Licence_Class = (Vals @('SkuPartNumber', 'Class', 'SkuId') @(, @('P', 'Trial', 'cls1'))) }; $a = (StatusOf $dbs)['guests-free-trial']; Check "V7 guests-free-trial: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq 'neutral' -and $a.Figure -eq $c.G -and $a.TrialSeats -eq $c.TS) "$($a.Sentence)" }
    $cases = @(
        @{ R = @();                                                         T = 'No seats on record'; F = 0 }
        @{ R = @(@('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 0, 'a'), @('E', 'E', 'M', 0, 'a'), @('E', 'E', 'M', 0, 'a')); T = '1 of 4 seats assigned directly (25.0%)'; F = 1 }
        @{ R = @(@('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 1, 'a')); T = '3 of 3 seats assigned directly (100.0%)'; F = 3 }
        @{ R = @(@('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 0, 'a'), @('E', 'E', 'M', 0, 'a')); T = '1 of 3 seats assigned directly (33.3%)'; F = 1 }
        @{ R = @(@('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 1, 'a'), @('E', 'E', 'M', 0, 'a')); T = '2 of 3 seats assigned directly (66.6%)'; F = 2 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_Seat = (SeatF $c.R) }; $a = (StatusOf $dbs)['direct-or-group']; Check "V7 direct-or-group: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq 'neutral' -and $a.Figure -eq $c.F) "$($a.Sentence)" }
    # baseline
    function BlV($n) { Vals @('Attribute') @(if ($n -gt 0) { 1..$n | ForEach-Object { , @('Department') } }) }
    $cases = @(
        @{ B = 0; R = @();                                                                        T = 'No baseline is set'; S = 'neutral'; F = $null; X = 0 }
        @{ B = 2; R = @();                                                                        T = 'Nobody is missing a baseline licence'; S = 'good'; F = 0; X = 0 }
        @{ B = 1; R = @(, @('u1', 'Missing', 0));                                                 T = '1 person is missing a licence their baseline expects'; S = 'warn'; F = 1; X = 0 }
        @{ B = 1; R = @(@('u1', 'Missing', 0), @('U1', 'Missing', 0), @('u2', 'Missing', 1), @('u3', 'Extra', 0), @('u4', 'Extra', 1), @('u3', 'Extra', 0)); T = '2 people are missing a licence their baseline expects'; S = 'warn'; F = 2; X = 1 }
        @{ B = 1; R = @(, @('u3', 'Extra', 0));                                                   T = 'Nobody is missing a baseline licence'; S = 'good'; F = 0; X = 1 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_BaselineRule = (BlV $c.B); Licence_Drift = (Vals @('UserId', 'Kind', 'IsNoise') $c.R) }; $a = (StatusOf $dbs)['baseline']; Check "V7 baseline: $($c.T) (baseline rules $($c.B), extra paid $($c.X))" ($a.Sentence -ceq $c.T -and $a.State -eq $c.S -and (Same $a.Figure $c.F) -and $a.ExtraPaidPeople -eq $c.X) "$($a.Sentence) $($a.State) [$($a.Figure)] $($a.ExtraPaidPeople)" }
    # changes (two complete loads of graph-user-licenses exist in the copy)
    $cases = @(
        @{ R = 'SELECT NULL AS UserId WHERE 0';                                                  T = '0 seat changes since the previous load'; F = 0 }
        @{ R = (Vals @('UserId') @(, @('u1')));                                                  T = '1 seat change since the previous load'; F = 1 }
        @{ R = 'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 1234) SELECT i AS UserId FROM n'; T = '1,234 seat changes since the previous load'; F = 1234 })
    foreach ($c in $cases) { Scn $dbs @{ Licence_UserChange = $c.R }; $a = (StatusOf $dbs)['changes']; Check "V7 changes: $($c.T)" ($a.Sentence -ceq $c.T -and $a.State -eq 'neutral' -and $a.Figure -eq $c.F -and $a.Unit -eq 'seats') "$($a.Sentence)" }
    # fewer than two loads, and the subscriptions feed never loaded (a fresh copy of the store for each)
    $dbn = Join-Path $tmp 'scn\none.db'; Copy-Item -LiteralPath $db -Destination $dbn -Force
    Exec $dbn "UPDATE Load SET Status = 'Failed' WHERE Feed = 'graph-user-licenses' AND LoadId = (SELECT MIN(LoadId) FROM Load WHERE Feed = 'graph-user-licenses'); DELETE FROM Load WHERE Feed = 'graph-subscriptions'"
    $h = StatusOf $dbn
    Check 'V7 changes: with one complete load the sentence says it needs two and gives no figure' ($h['changes'].Sentence -ceq 'Seat changes need two loads' -and $null -eq $h['changes'].Figure -and $h['changes'].State -eq 'neutral')
    Check 'V7 subscriptions: the feed never loaded: "Subscription dates not collected", neutral, no figure' ($h['subscriptions'].Sentence -ceq 'Subscription dates not collected' -and $null -eq $h['subscriptions'].Figure -and $h['subscriptions'].State -eq 'neutral') $h['subscriptions'].Sentence
    Remove-Item -LiteralPath $dbn -Force
    # briefing: each combination of crit and warn among the other topics (neutral and good rows do not count; the briefing never counts itself)
    $crit1 = Prio @(1); $warn1 = Prio @(3)
    $pcrit = (Vals $pc @(, @('s1', 'P_A', 'A Prod', '2027-01-02', 1.0, 0, 0, 'EUR', 0, 0, 'crit', 'x', 0, $null, $null)))
    $dwarn = (Vals @('Signal') @(, @('No reference'))); $uwarn = (Vals @('MembersWithoutLicence', 'LicensedNotMember', 'Unexplained') @(, @(0, 0, 5)))
    $cases = @(
        @{ O = @{};                                                                                  C = 0; W = 0; S = 'good' }
        @{ O = @{ Licence_ActionEntity = $crit1 };                                                   C = 1; W = 0; S = 'crit' }
        @{ O = @{ Licence_ActionEntity = $warn1 };                                                   C = 0; W = 1; S = 'warn' }
        @{ O = @{ Licence_ActionEntity = $crit1; Licence_Projection = $pcrit };                      C = 2; W = 0; S = 'crit' }
        @{ O = @{ Licence_ActionEntity = $warn1; Licence_DoNotDelete = $dwarn; Licence_Reconcile = $uwarn }; C = 0; W = 3; S = 'warn' }
        @{ O = @{ Licence_ActionEntity = $crit1; Licence_DoNotDelete = $dwarn; Licence_Reconcile = $uwarn }; C = 1; W = 2; S = 'crit' }
        @{ O = @{ Licence_ActionEntity = $crit1; Licence_Projection = $pcrit; Licence_DoNotDelete = $dwarn }; C = 2; W = 1; S = 'crit' })
    $ci = 0; foreach ($c in $cases) { $ci++; Scn $dbs $c.O; $h = StatusOf $dbs; $a = $h['briefing']
        $oc = @($h.Keys | Where-Object { $_ -ne 'briefing' -and $h[$_].State -eq 'crit' }).Count; $ow = @($h.Keys | Where-Object { $_ -ne 'briefing' -and $h[$_].State -eq 'warn' }).Count
        Check "V7 briefing case ${ci}: $(BriefText $c.C $c.W)" ($a.Sentence -ceq (BriefText $c.C $c.W) -and $a.State -eq $c.S -and $a.Figure -eq $c.C -and $oc -eq $c.C -and $ow -eq $c.W) "$($a.Sentence) $($a.State) $oc/$ow" }
    Check 'V7 briefing texts: singular and plural, "Nothing needs action"' ((BriefText 1 0) -ceq '1 topic needs action today' -and (BriefText 3 0) -ceq '3 topics need action today' -and (BriefText 0 1) -ceq '1 topic to watch' -and (BriefText 0 3) -ceq '3 topics to watch' -and (BriefText 1 1) -ceq '1 topic needs action today, 1 to watch' -and (BriefText 2 3) -ceq '2 topics need action today, 3 to watch' -and (BriefText 0 0) -ceq 'Nothing needs action')
    # singular and plural: every sentence driven with the value 1, and the sentences of the fixture, scanned for '1 ' before a plural noun
    $plural = '(?<![\d.,])1 (units|seats|days|weeks|members|memberships|licences|people|entries|sources|actions|topics|subscriptions|errors|assignments|pools|changes|rules|settings|guests|trials)\b'
    $one = @{
        Licence_ActionEntity = (Prio @(1)); Licence_Cost = (CostV @(@('EUR', 1, 1, 5), @($null, $null, 1, $null)))
        Licence_ReclaimCost = (RcV @(, @('EUR', 1, 1))); Licence_Seat = (SeatF @(, @($null, '6 Unmapped', 'Guest', 1, 's1')))
        Licence_DoNotDelete = (Vals @('Signal') @(, @('Account not found'))); Licence_Person = (Vals @('UserId') @(, @('u1'))); Licence_Reconcile = (Vals @('MembersWithoutLicence', 'LicensedNotMember', 'Unexplained') @(, @(1, 1, 1)))
        Licence_Pool = (Vals @('EnabledUnits', 'ConsumedUnits') @(, @(1, 1))); Licence_PackStatus = (Vals @('FeedCount', 'FeedsNotFresh', 'OldestCompleteUtc', 'FeedsNeverCompleted') @(, @(1, 1, 't', 1)))
        Licence_Subscription = (SubV @(, @('warn', 'Trial ends within 90 days', 1, 's1'))); Licence_AssignmentError = (Vals @('UserId') @(, @('u1'))); Licence_FamilyOverlap = (Vals @('UserId', 'YearlyPrice', 'Currency') @(, @('u1', 1, 'EUR'))); Licence_UserChange = (Vals @('UserId') @(, @('u1'))); Licence_BaselineRule = (BlV 1); Licence_Drift = (Vals @('UserId', 'Kind', 'IsNoise') @(, @('u1', 'Missing', 0)))
        Licence_Projection = (Vals $pc @(, @('s1', 'P_A', 'A Prod', '2027-01-02', 1.0, 1, 1, 'EUR', 1, 1, 'warn', 'A Prod runs out: Saturday 2 January 2027, 1.0 weeks away at the current growth. To last three more months: buy 1 unit, which cost 1 EUR per year. Taking back the 1 certain seat first gains 1 day.', 0, $null, $null))) }
    Scn $dbs $one
    $texts = @((QOn $dbs 'SELECT Sentence FROM Licence_Status') + (QOn $dbs 'SELECT Sentence FROM Licence_Verdict')) | ForEach-Object { $_.Sentence }
    $texts += (QOn $db 'SELECT DataAsOfSentence AS Sentence FROM Licence_PackStatus')[0].Sentence
    $texts += @((QOn $db 'SELECT Sentence FROM Licence_Status') + (QOn $db 'SELECT Sentence FROM Licence_Verdict') + (QOn $db 'SELECT RunwaySentence AS Sentence FROM Licence_Projection')) | ForEach-Object { $_.Sentence }
    $badS = @($texts | Where-Object { $_ -match $plural })
    Check "V7 singular and plural: $($texts.Count) sentences (every sentence with the value 1, and the fixture's) have no '1' before a plural noun" ($badS.Count -eq 0 -and $texts.Count -ge 30) ($badS -join ' | ')
    $o1 = StatusOf $dbs
    Check 'V7 the ones: the exact texts' ($o1['actions'].Sentence -ceq '1 open action, 1 priority 1' -and $o1['unused'].Sentence -ceq '1 EUR unused per year; 1 unit without a price not counted' -and $o1['reclaim'].Sentence -ceq '1 EUR certain per year; 1 seat without a price not counted' -and $o1['seats-without-entity'].Sentence -ceq '1 seat without an entity' -and $o1['do-not-delete'].Sentence -ceq '1 entry, 1 needs a decision' -and $o1['people'].Sentence -ceq '1 person, one row each' -and $o1['overview'].Sentence -ceq '1 of 1 unit consumed (100.0%)' -and $o1['data-age'].Sentence -ceq '1 of 1 source not fresh; 1 never loaded' -and $o1['runway'].Sentence -ceq '1.0 weeks to run-out' -and $o1['unexplained'].Sentence -ceq '1 unit unexplained; the seat rows match the consumed units' -and $o1['subscriptions'].Sentence -ceq '1 trial ends within 90 days' -and $o1['assignment-errors'].Sentence -ceq '1 assignment error on 1 person' -and $o1['overlap'].Sentence -ceq '1 person holds two licences of one family, 1 EUR per year' -and $o1['guests-free-trial'].Sentence -ceq '1 guest seat, 1 trial seat' -and $o1['direct-or-group'].Sentence -ceq '1 of 1 seat assigned directly (100.0%)' -and $o1['changes'].Sentence -ceq '1 seat change since the previous load' -and $o1['baseline'].Sentence -ceq '1 person is missing a licence their baseline expects') (($o1.Values | ForEach-Object { $_.Sentence }) -join ' | ')
    Scn $dbs @{}
    $lastRows = QOn $dbs 'SELECT * FROM Licence_Status'
    Check 'V7 every status row of the last scratch scenario has a state from the closed set and a sentence' (@($lastRows | Where-Object { $States -notcontains $_.State -or -not $_.Sentence }).Count -eq 0)

    # ============================================================ V8 PackStatus branches: all fresh, all fresh and one source, one not fresh
    Copy-Item -LiteralPath $db -Destination $dbs -Force
    $now = [datetime]::UtcNow
    $stamp = $now.AddMinutes(-30).ToString("yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'")
    $loadFmt = (QOn $db "SELECT StartedUtc FROM Load WHERE Feed = 'graph-users' LIMIT 1")[0].StartedUtc
    Check 'V8 the stored time format is ISO (so that the stamps written below compare like the real ones)' ($loadFmt -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d')
    Exec $dbs "UPDATE Load SET StartedUtc = '$stamp', EndedUtc = '$stamp' WHERE Feed IN ('graph-licenses', 'graph-subscriptions')"
    $ps = PackOf $dbs; $nn = $ps[0].FeedCount
    Check 'V8 every feed fresh: "All n sources are fresh." after the oldest source' ($ps[0].FeedsNotFresh -eq (NeverOf $dbs).N -and $ps[0].DataAsOfSentence -like ((NeverOf $dbs).Prefix + '*') -and $ps[0].DataAsOfSentence -like "*$((NeverOf $dbs).N) of $nn sources are not fresh.") $ps[0].DataAsOfSentence
    Exec $dbs "UPDATE Load SET StartedUtc = '2020-01-01T00:00:00.0000000Z', EndedUtc = '2020-01-01T00:05:00.0000000Z' WHERE Feed IN ('graph-licenses', 'graph-users')"
    $ps = PackOf $dbs
    Check 'V8 two feeds late: "2 of n sources are not fresh." and the oldest is one of them, with the 2020 time' ($ps[0].FeedsNotFresh -eq 2 + (NeverOf $dbs).N -and $ps[0].DataAsOfSentence -like ((NeverOf $dbs).Prefix + "graph-*, 2020-01-01 00:05 UTC. $(2 + (NeverOf $dbs).N) of $nn sources are not fresh.")) $ps[0].DataAsOfSentence

    Exec $dbs "DELETE FROM Load WHERE Feed = 'exo-mailboxes'"
    $ps = PackOf $dbs
    Check 'V8 one feed of the pack has no load at all: it is named, counted apart and in the not-fresh count; the oldest source is the oldest LOADED one' ($ps[0].FeedsNeverCompleted -eq (NeverOf $dbs).N -and $ps[0].FeedsNotFresh -eq 2 + (NeverOf $dbs).N -and $ps[0].DataAsOfSentence -ceq ((NeverOf $dbs).Prefix + "graph-licenses, 2020-01-01 00:05 UTC. $(2 + (NeverOf $dbs).N) of $nn sources are not fresh.")) $ps[0].DataAsOfSentence

    # ============================================================ V9 a store with nothing: every view reads, the sentences are honest and never NULL
    $dbe = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbe)
    $s = Open-MggStore -Path $dbe -DriverPath $DriverPath; Close-MggStore -Store $s
    $r = Install $dbe
    Check 'V9 a store with nothing in it installs, every view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    $ve = QOn $dbe 'SELECT * FROM Licence_Verdict ORDER BY Ord'; $se = QOn $dbe 'SELECT * FROM Licence_Status ORDER BY Ord'; $pe = QOn $dbe 'SELECT * FROM Licence_PackStatus'
    Check 'V9 empty store: both verdicts, nineteen topics, one pack-status row; no NULL sentence, states in the closed set' ($ve.Count -eq 2 -and $se.Count -eq 19 -and $pe.Count -eq 1 -and @($ve + $se | Where-Object { -not $_.Sentence -or $States -notcontains $_.State }).Count -eq 0 -and $pe[0].DataAsOfSentence -and $pe[0].MoneyNote)
    Check 'V9 empty store: the honest sentences (round 15: nothing collected is said so, never 0 and never "No ...")' ($ve[0].Sentence -match '^Run-out not collected \(' -and $ve[0].State -eq 'neutral' -and $null -eq $ve[0].FullLicences -and $ve[1].Sentence -match '^Group membership and licences not compared \(' -and $ve[1].State -eq 'neutral' -and $null -eq $ve[1].MembersWithoutLicence -and $null -eq $ve[1].Unexplained -and @(1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 18 | Where-Object { $se[$_].Sentence -notmatch 'not collected' -or $se[$_].State -ne 'neutral' -or $null -ne $se[$_].Figure -or $null -ne $se[$_].Unit }).Count -eq 0 -and $se[5].Sentence -ceq 'Subscription dates not collected' -and $se[5].State -eq 'neutral' -and $se[15].Sentence -ceq '0 entries' -and $se[16].Sentence -ceq '24 of 24 rules on, no setting changed from default' -and $se[0].Sentence -match '^Nothing can be judged yet' -and $se[0].State -eq 'neutral' -and $null -eq $se[0].Figure -and $se[17].Sentence -ceq 'Nothing has been collected yet' -and $se[17].State -eq 'neutral') ((($se | ForEach-Object { $_.Sentence }) -join ' | '))
    Check 'V9 empty store: no data time, no feed, money note says that no money is shown, WhatIf and Projection empty' ($null -eq $pe[0].OldestCompleteUtc -and $null -eq $pe[0].OldestFeed -and $null -eq $pe[0].Currencies -and $pe[0].DataAsOfSentence -match '^Nothing has been collected yet: none of the \d+ sources has completed a load\.$' -and $pe[0].MoneyNote -like 'No prices are loaded*' -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_WhatIf')[0].N -eq 0 -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_Projection')[0].N -eq 0)
    # feeds registered, nothing landed
    $dbf = Join-Path $tmp 'feeds\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbf)
    $s = Open-MggStore -Path $dbf -DriverPath $DriverPath; try { Reg $s } finally { Close-MggStore -Store $s }
    $r = Install $dbf; $pf = (QOn $dbf 'SELECT * FROM Licence_PackStatus')[0]
    Check 'V9 feeds registered, nothing landed: "Nothing has been collected yet: none of the n sources has completed a load."' ($r.Code -eq 0 -and $pf.FeedCount -ge 5 -and $pf.FeedsNotFresh -eq $pf.FeedCount -and $pf.DataAsOfSentence -ceq "Nothing has been collected yet: none of the $($pf.FeedCount) sources has completed a load." -and $null -eq $pf.OldestCompleteUtc) ($pf | Out-String)
    # only the pool landed, no price
    $dbp = Join-Path $tmp 'pool\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbp)
    $s = Open-MggStore -Path $dbp -DriverPath $DriverPath; try { Reg $s; for ($i = 0; $i -lt 4; $i++) { Land $s 'graph-licenses' @{ Entra_License = @((Sku (Gd 'aaaaaaaa' 1) 'ONLY_POOL' 10 (2 * $i + 1))) } $L1.AddDays(7 * ($i - 3)) } } finally { Close-MggStore -Store $s }
    $r = Install $dbp; $vp = VerdictOf $dbp; $sp = StatusOf $dbp
    Check 'V9 only the pool landed, no price: the licence runs out, the sentence says "no price, so no cost", unused says "No unused cost", the money note says no money' ($r.Code -eq 0 -and $vp['runway'].Sentence -like 'ONLY_POOL runs out first: *. To last three more months: buy * (no price, so no cost). No certain seat to take back on this licence.' -and $sp['unused'].Sentence -ceq 'No unused cost; 3 units without a price not counted' -and (QOn $dbp 'SELECT MoneyNote FROM Licence_PackStatus')[0].MoneyNote -like 'No prices are loaded*') "$($vp['runway'].Sentence)"

    # suspended and grace-period units: outside EnabledUnits already; UsableUnits and UnitsNote say it; utilisation is not changed
    $dbu = Join-Path $tmp 'units\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbu)
    $s = Open-MggStore -Path $dbu -DriverPath $DriverPath
    function SkuU($id, $part, $en, $su, $wa, $con) { [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = "{`"enabled`":$en,`"warning`":$wa,`"suspended`":$su,`"lockedOut`":0}"; consumedUnits = $con; servicePlans = '[]' } }
    try { Reg $s; Land $s 'graph-licenses' @{ Entra_License = @((SkuU (Gd 'aaaaaaaa' 1) 'U_SUSP' 10 3 0 4), (SkuU (Gd 'aaaaaaaa' 2) 'U_WARN' 10 0 2 4), (SkuU (Gd 'aaaaaaaa' 3) 'U_BOTH' 10 1 1 4), (SkuU (Gd 'aaaaaaaa' 4) 'U_NONE' 10 0 0 4), (SkuU (Gd 'aaaaaaaa' 5) 'U_OVER' 5 0 0 8), (SkuU (Gd 'aaaaaaaa' 6) 'U_MANY' 10 5 7 4), (SkuU (Gd 'aaaaaaaa' 7) 'U_UNL' 1000000 0 0 12)) } $L1 } finally { Close-MggStore -Store $s }
    $r = Install $dbu; $pu = QOn $dbu 'SELECT * FROM Licence_Pool ORDER BY SkuPartNumber'; $pjn = QOn $dbu 'SELECT SkuPartNumber, UtilisationPercent, FreeUnits FROM Licence_Projection'
    function PU([string]$p) { Sc $pu 'SkuPartNumber' $p }
    Check 'V9 pool units: UsableUnits is enabled minus consumed, never below 0; suspended units are outside enabled and outside usable' ($r.Code -eq 0 -and (PU 'U_SUSP').UsableUnits -eq 6 -and (PU 'U_SUSP').EnabledUnits -eq 10 -and (PU 'U_SUSP').SuspendedUnits -eq 3 -and (PU 'U_OVER').UsableUnits -eq 0 -and (PU 'U_OVER').AvailableUnits -eq -3) ($pu | Out-String)
    Check 'V9 pool units: UnitsNote says suspended (cannot be assigned) and grace-period units, singular and plural, NULL when there are none' ((PU 'U_SUSP').UnitsNote -ceq '3 units are suspended and cannot be assigned' -and (PU 'U_WARN').UnitsNote -ceq '2 units are in a grace period' -and (PU 'U_BOTH').UnitsNote -ceq '1 unit is suspended and cannot be assigned; 1 is in a grace period' -and (PU 'U_MANY').UnitsNote -ceq '5 units are suspended and cannot be assigned; 7 are in a grace period' -and $null -eq (PU 'U_NONE').UnitsNote -and $null -eq (PU 'U_OVER').UnitsNote) (($pu | ForEach-Object { "$($_.SkuPartNumber)=$($_.UnitsNote)" }) -join ' | ')
    Check 'V9 pool units: utilisation counts consumed against enabled only (suspended units are not in the purchased figure): 4 of 10 is 40.0 with 3 suspended' ((Sc $pjn 'SkuPartNumber' 'U_SUSP').UtilisationPercent -eq 40 -and (Sc $pjn 'SkuPartNumber' 'U_SUSP').FreeUnits -eq 6)

    # ============================================================ V11 money per year, no page names, plurals and separators, the consumed-versus-seat gap, the kept part, the unpriced rule
    function CellsOf($r) { if ($r -is [System.Collections.IDictionary]) { foreach ($k in $r.Keys) { [pscustomobject]@{ Name = [string]$k; Value = $r[$k] } } } else { $r.PSObject.Properties } }
    $PagePattern = "(?i)\b(the [A-Za-z' -]{1,25} page\b|see page\b|on page\b|open the [A-Za-z' -]{1,25} page\b)"
    $TextCols = 'Sentence|Note|Title|Detail|WhatToDo|MoneyNote|Finding|Fix'
    function TextScan([string]$Db, [string]$Label, [bool]$Everything) {
        $names = @((QOn $Db "SELECT name FROM sqlite_master WHERE type IN ('view', 'table') AND (name LIKE '%\_Status' ESCAPE '\' OR name LIKE '%\_Verdict' ESCAPE '\' OR name LIKE '%\_PackStatus' ESCAPE '\')") | ForEach-Object { $_.name })
        if ($Everything) { $names += 'Licence_Action', 'Licence_Reconcile', 'Licence_Runway', 'Licence_Projection', 'Licence_Pool' }
        $page = @(); $paren = @(); $big = @(); $n = 0
        foreach ($v in $names) {
            foreach ($r in (QOn $Db "SELECT * FROM $v")) { foreach ($c in (CellsOf $r)) {
                if ($c.Name -match $TextCols -or $c.Name -in 'StateDetail', 'UnitsNote', 'RunwayNote', 'DataAsOfSentence') { if ($c.Value -is [string]) { $n++
                    if ($c.Value -match $PagePattern) { $page += "$v.$($c.Name): $($c.Value)" }
                    if ($c.Value -match '\w\(s\)') { $paren += "$v.$($c.Name): $($c.Value)" }
                    if ($c.Value -match '(?<![\d,.])\d{7,}(?![\d,])') { $big += "$v.$($c.Name): $($c.Value)" } } } } }
        }
        Check "V11 $Label no sentence names a page of a front end ($n texts read in $($names.Count) views)" ($page.Count -eq 0 -and $n -gt 0) ($page -join ' | ')
        Check "V11 $Label no '(s)' in any sentence" ($paren.Count -eq 0) ($paren -join ' | ')
        Check "V11 $Label a number of seven digits or more in a sentence has thousands separators" ($big.Count -eq 0) ($big -join ' | ')
    }
    TextScan $db 'fixture:' $true
    $srcBad = @(Get-ChildItem -LiteralPath (Join-Path $root 'reports') -Recurse -Filter views.sql | ForEach-Object { $f = $_; $i = 0; foreach ($l in (Get-Content -LiteralPath $f.FullName)) { $i++; $t = $l -replace '^\s*--.*$', ''; if ($t -match "(?i)\bthe [A-Za-z-]+( [A-Za-z-]+)? page\b|\bsee page\b") { "$($f.Directory.Name):$i" } } })
    Check 'V11 the views.sql of every pack (comments left out) name no page of a front end in any text' ($srcBad.Count -eq 0) ($srcBad -join ', ')
    # 1 money on the runway is the yearly price of the units to buy
    $okM = @($pj | Where-Object { $_.YearlyPrice -ne $null -and $_.ProjectionState -eq 'OK' } | Where-Object { [math]::Abs($_.Cost3M - $_.UnitsToBuy3M * $_.YearlyPrice) -gt 1e-6 -or [math]::Abs($_.Cost6M - $_.UnitsToBuy6M * $_.YearlyPrice) -gt 1e-6 -or [math]::Abs($_.Cost12M - $_.UnitsToBuy12M * $_.YearlyPrice) -gt 1e-6 })
    Check 'V11 Cost3M, Cost6M and Cost12M are units to buy times the YEARLY price (Licence_Price), for every licence with a projection' ($okM.Count -eq 0 -and @($pj | Where-Object { $_.ProjectionState -eq 'OK' -and $_.YearlyPrice }).Count -ge 5)
    Check 'V11 every runway text that shows the cost says "per year": the sentence of every priced licence with units to buy, Cost3MText, and the verdict' (@($pj | Where-Object { $_.Cost3M -ne $null -and $_.UnitsToBuy3M -ge 0 -and $_.RunwaySentence -notmatch ', which cost [\d,]+ [A-Z]{3} per year\.' }).Count -eq 0 -and @($pj | Where-Object { $_.Cost3MText -and $_.Cost3MText -ne 'no price' -and $_.Cost3MText -notmatch ' per year$' }).Count -eq 0 -and $vw.Sentence -match 'which cost 177,500 EUR per year')
    # 4 the gap between consumed units and seat rows
    $cg = QOn $db 'SELECT c.SkuPartNumber, c.ConsumedUnits, c.SeatRows, c.UnitsWithoutSeat, c.SeatsAboveConsumed, c.YearlyPrice, c.ConsumedPerYear, c.SeatPerYear, c.UnitsWithoutSeatPerYear, c.SeatsAboveConsumedPerYear, (SELECT COUNT(*) FROM Licence_Seat s WHERE lower(s.SkuId) = lower(c.SkuId)) AS Own FROM Licence_Cost c'
    Check 'V11 Licence_Cost: SeatRows is the count of Licence_Seat, the two gaps are the two signed parts of consumed minus seats, and money per year follows (consumed cost minus seat cost = the gaps)' (@($cg | Where-Object { $_.SeatRows -ne $_.Own -or $_.UnitsWithoutSeat -ne [math]::Max($_.ConsumedUnits - $_.SeatRows, 0) -or $_.SeatsAboveConsumed -ne [math]::Max($_.SeatRows - $_.ConsumedUnits, 0) }).Count -eq 0 -and @($cg | Where-Object { $null -ne $_.YearlyPrice -and [math]::Abs(($_.ConsumedPerYear - $_.SeatPerYear) - ($_.UnitsWithoutSeatPerYear - $_.SeatsAboveConsumedPerYear)) -gt 1e-6 }).Count -eq 0 -and @($cg | Where-Object { $null -eq $_.YearlyPrice -and ($null -ne $_.UnitsWithoutSeatPerYear -or $null -ne $_.SeatPerYear) }).Count -eq 0)
    $gu = ($cg | Measure-Object UnitsWithoutSeat -Sum).Sum; $ge = ($cg | Measure-Object SeatsAboveConsumed -Sum).Sum
    Check 'V11 unexplained on the fixture: the gap columns are the sums over Licence_Cost, the sentence names them, the unpriced Paid units (No Price Jan 99, Zero Units 5) are in the units and said to be outside the money' ($st['unexplained'].UnitsWithoutSeat -eq $gu -and $st['unexplained'].SeatsAboveConsumed -eq $ge -and $gu -gt 0 -and $st['unexplained'].UnpricedUnitsWithoutSeat -eq 104 -and $st['unexplained'].Sentence -like ("*; {0:N0} consumed units have no seat row (*per year, 104 units without a price not in the money)*" -f $gu) -and $st['unexplained'].State -eq 'warn') $st['unexplained'].Sentence
    $gxu = (QOn $db 'SELECT SUM(Unexplained) AS X FROM Licence_Reconcile')[0].X
    Check 'V11 unexplained: the figure, unit and state are still those of the remainder (the gap never changes them)' ($st['unexplained'].Figure -eq $gxu -and $st['unexplained'].Unit -eq 'units' -and $st['unexplained'].Sentence -like ('{0:N0} units unexplained; *' -f [int]$gxu))
    function CostG($Rows) { "SELECT *, 0 AS PurchasedUnits FROM (" + (Vals @('SkuPartNumber', 'Class', 'Currency', 'YearlyPrice', 'UnusedPerYear', 'UnusedUnits', 'UnitsWithoutSeat', 'SeatsAboveConsumed', 'UnitsWithoutSeatPerYear', 'SeatsAboveConsumedPerYear') $Rows) + ")" }
    function GapOf($Rows) { Scn $dbs @{ Licence_Cost = (CostG $Rows) }; (StatusOf $dbs)['unexplained'] }
    $g = GapOf @(, @('P_PAID', 'Paid', 'EUR', 92, 0, 0, 12, 0, 1104, $null))
    Check 'V11 gap case: 12 consumed units without a seat row, 1,104 EUR per year; no seat above; neutral beside a clean remainder (state good)' ($g.Sentence -ceq '0 units unexplained; 12 consumed units have no seat row (1,104 EUR per year)' -and $g.UnitsWithoutSeat -eq 12 -and $g.SeatsAboveConsumed -eq 0 -and $g.UnitsWithoutSeatPerYear -eq 1104 -and $g.GapCurrency -ceq 'EUR' -and $g.UnpricedUnitsWithoutSeat -eq 0 -and $g.State -eq 'good') $g.Sentence
    $g = GapOf @(@('P_PAID', 'Paid', 'EUR', 100, 0, 0, 3, 2, 300, 200), @('P_ADD', 'Add-on', $null, $null, $null, 0, 4, 1, $null, $null))
    Check 'V11 gap case: both parts, and the units of an unpriced Add-on product are in the units but not in the money, said in the text' ($g.Sentence -ceq '0 units unexplained; 7 consumed units have no seat row (300 EUR per year, 4 units without a price not in the money), 3 seat rows are above the consumed units (200 EUR per year, 1 unit without a price not in the money)' -and $g.UnitsWithoutSeat -eq 7 -and $g.SeatsAboveConsumed -eq 3 -and $g.SeatsAboveConsumedPerYear -eq 200 -and $g.UnpricedUnitsWithoutSeat -eq 4 -and $g.UnpricedSeatsAboveConsumed -eq 1) $g.Sentence
    $g = GapOf @(@('P_FREE', 'Free', $null, $null, $null, 0, 5, 2, $null, $null), @('P_TRIAL', 'Trial', $null, $null, $null, 0, 1, 0, $null, $null), @('P_X', 'Special', $null, $null, $null, 0, 6, 0, $null, $null))
    Check 'V11 gap case: free, trial and other classes with no price are counted in the units and are not called unpriced' ($g.Sentence -ceq '0 units unexplained; 12 consumed units have no seat row, 2 seat rows are above the consumed units' -and $g.UnpricedUnitsWithoutSeat -eq 0 -and $null -eq $g.UnitsWithoutSeatPerYear) $g.Sentence
    $g = GapOf @(@('P_PAID', 'Paid', 'EUR', 10, 0, 0, 1, 0, 10, $null), @('P_PAID2', 'Paid', 'USD', 20, 0, 0, 2, 0, 40, $null))
    Check 'V11 gap case: two currencies, one amount each in the sentence, no single money figure' ($g.Sentence -ceq '0 units unexplained; 3 consumed units have no seat row (10 EUR, 40 USD per year)' -and $null -eq $g.UnitsWithoutSeatPerYear -and $g.GapCurrency -ceq 'EUR, USD') $g.Sentence
    $g = GapOf @()
    Check 'V11 gap case: no gap, the sentence says the seat rows match; the gap columns are 0 and NULL' ($g.Sentence -ceq '0 units unexplained; the seat rows match the consumed units' -and $g.UnitsWithoutSeat -eq 0 -and $g.SeatsAboveConsumed -eq 0 -and $null -eq $g.UnitsWithoutSeatPerYear) $g.Sentence
    # 5 the kept part
    function SeatK($Rows) { 'SELECT *, NULL AS EntityGroupLabel FROM (' + (Vals @('Entity', 'EntityLabel', 'UserType', 'HasDirectPath', 'SkuId', 'ReclaimDecision', 'YearlyValue', 'Currency') $Rows) + ')' }
    Scn $dbs @{ Licence_Seat = (SeatK @(@($null, '6 Unmapped', 'Member', 1, 's1', 'Kept', 100.0, 'EUR'), @($null, '7 Unknown', 'Member', 0, 's1', 'Kept', $null, $null), @($null, '7 Unknown', 'Member', 0, 's1', $null, 50.0, 'EUR'), @('Legal', 'Legal', 'Member', 1, 's1', 'Kept', 70.0, 'EUR'))) }; $k = StatusOf $dbs
    Check 'V11 kept: seats-without-entity names the kept part, with its seats and money in columns (the kept seat of an entity is not in this total)' ($k['seats-without-entity'].Sentence -ceq '3 seats without an entity, 2 of them kept on purpose (not collected: the list of mailboxes)' -and $k['seats-without-entity'].KeptSeats -eq 2 -and $k['seats-without-entity'].KeptPerYear -eq 100 -and $k['seats-without-entity'].KeptCurrency -ceq 'EUR' -and $k['seats-without-entity'].Figure -eq 3) $k['seats-without-entity'].Sentence
    Check 'V11 kept: direct-or-group names the kept part of all seats (3 of 4), money 170 EUR' ($k['direct-or-group'].Sentence -ceq '2 of 4 seats assigned directly (50.0%); 3 of the 4 seats kept on purpose' -and $k['direct-or-group'].KeptSeats -eq 3 -and $k['direct-or-group'].KeptPerYear -eq 170) $k['direct-or-group'].Sentence
    Check 'V11 kept: no kept seat, no words and NULL money; other topics carry no kept columns' ($null -eq $k['overview'].KeptSeats -and $null -eq $k['people'].KeptPerYear)
    Scn $dbs @{ Licence_Seat = (SeatK @(@('Legal', 'Legal', 'Guest', 1, 's1', 'Kept', 10.0, 'EUR'), @('Legal', 'Legal', 'Guest', 1, 's1', 'Kept', 5.0, 'USD'), @('Legal', 'Legal', 'Member', 1, 's1', $null, 5.0, 'USD'))) }; $k = StatusOf $dbs
    Check 'V11 kept: guests-free-trial names it; two currencies give no single amount but the currencies' ($k['guests-free-trial'].Sentence -ceq '2 guest seats, 0 trial seats; 2 of these seats kept on purpose' -and $k['guests-free-trial'].KeptSeats -eq 2 -and $null -eq $k['guests-free-trial'].KeptPerYear -and $k['guests-free-trial'].KeptCurrency -ceq 'EUR, USD') $k['guests-free-trial'].Sentence
    Scn $dbs @{ Licence_Seat = (SeatK @(, @('Legal', 'Legal', 'Member', 1, 's1', $null, 5.0, 'USD'))) }; $k = StatusOf $dbs
    Check 'V11 kept: nothing kept, the sentences are the plain ones and KeptSeats is 0' ($k['direct-or-group'].Sentence -ceq '1 of 1 seat assigned directly (100.0%)' -and $k['direct-or-group'].KeptSeats -eq 0 -and $null -eq $k['direct-or-group'].KeptPerYear)
    Stub $dbs ([ordered]@{
        Licence_Seat = ('SELECT *, NULL AS EntityGroupLabel FROM (' + (Vals @('EntityLabel', 'ProductName', 'UserId', 'YearlyValue', 'Currency', 'ReclaimDecision') @(@('Legal', 'Prod', 'u1', 100.0, 'EUR', 'Kept'), @('Legal', 'Prod', 'u2', 100.0, 'EUR', $null), @('Legal', 'Prod', 'u3', 100.0, 'EUR', 'Kept'), @('Legal', 'Prod2', 'u4', $null, $null, 'Kept'))) + ')')
        Licence_Reclaim = ('SELECT * FROM (' + (Vals @('UserId', 'Decision') @(@('u1', 'Kept'), @('u2', '1 Certain'), @('u3', '1 Certain'), @('u4', 'Kept'))) + ')') })
    $wi2 = QOn $dbs 'SELECT * FROM Licence_WhatIf'
    function WIR([string]$p, [string]$c) { @($wi2 | Where-Object { $_.ProductName -eq $p -and $_.DecisionClass -eq $c })[0] }
    Check 'V11 Licence_WhatIf: KeptSeats and KeptYearlyCost are inside Seats and YearlyCost, on every row, whatever its class' ((WIR 'Prod' '1 Certain').Seats -eq 2 -and (WIR 'Prod' '1 Certain').KeptSeats -eq 1 -and (WIR 'Prod' '1 Certain').KeptYearlyCost -eq 100 -and (WIR 'Prod' '1 Certain').YearlyCost -eq 200 -and (WIR 'Prod' 'Kept').Seats -eq 1 -and (WIR 'Prod' 'Kept').KeptSeats -eq 1 -and (WIR 'Prod2' 'Kept').KeptSeats -eq 1 -and $null -eq (WIR 'Prod2' 'Kept').KeptYearlyCost) ($wi2 | Out-String)
    $wcols = @((QOn $db "SELECT name FROM pragma_table_info('Licence_WhatIf')") | ForEach-Object { $_.name })
    Check 'V11 Licence_WhatIf: the new columns are the last two, after Currency' (($wcols[-3..-1] -join ',') -eq 'Currency,KeptSeats,KeptYearlyCost')
    $kd = (QOn $db "SELECT COUNT(*) AS N FROM Entra_UserLicense_Current ul JOIN Entra_User_Current us ON us.Id = ul.UserId COLLATE NOCASE WHERE us.AccountEnabled IN (0, '0', 'false', 'False') AND EXISTS (SELECT 1 FROM Licence_Reclaim r WHERE r.Decision = 'Kept' AND lower(r.UserId) = lower(ul.UserId) AND lower(r.SkuId) = lower(ul.SkuId))")[0].N
    $kdv = (QOn $db 'SELECT COALESCE(SUM(KeptOnDisabledAccounts), 0) AS N, SUM(CASE WHEN KeptOnDisabledAccounts > OnDisabledAccounts THEN 1 ELSE 0 END) AS Bad FROM Licence_Department')[0]
    Check 'V11 Licence_Department.KeptOnDisabledAccounts is the kept part of OnDisabledAccounts (never above it, equal to the independent count)' ($kdv.N -eq $kd -and $kdv.Bad -eq 0) "$($kdv.N) vs $kd"
    $rk = QOn $db 'SELECT SkuPartNumber, KeptSeats, KeptPerYear, YearlyPrice FROM Licence_ReclaimCost'
    Check 'V11 Licence_ReclaimCost.KeptPerYear is KeptSeats times the yearly price, NULL without a price' (@($rk | Where-Object { ($null -eq $_.YearlyPrice -and $null -ne $_.KeptPerYear) -or ($null -ne $_.YearlyPrice -and [math]::Abs($_.KeptPerYear - $_.KeptSeats * $_.YearlyPrice) -gt 1e-6) }).Count -eq 0)
    # the unpriced rule: only Paid and Add-on products are "without a price"
    $cl5 = Vals @('SkuPartNumber', 'Class', 'SkuId') @(@('P_FREE', 'Free', 'a'), @('P_TRIAL', 'Trial', 'b'), @('P_ADD', 'Add-on', 'c'), @('P_PAID', 'Paid', 'd'), @('P_X', 'Special', 'e'))
    Scn $dbs @{ Licence_Class = $cl5; Licence_Cost = (CostG @(@('P_FREE', 'Free', $null, $null, $null, 10, 0, 0, $null, $null), @('P_TRIAL', 'Trial', $null, $null, $null, 4, 0, 0, $null, $null), @('P_ADD', 'Add-on', $null, $null, $null, 3, 0, 0, $null, $null), @('P_PAID', 'Paid', $null, $null, $null, 1, 0, 0, $null, $null), @('P_X', 'Special', $null, $null, $null, 7, 0, 0, $null, $null))) }
    $a = (StatusOf $dbs)['unused']
    Check 'V11 unpriced rule, unused: only the unused units of Paid and Add-on products with no price are counted (3 + 1; free, trial and other classes are not)' ($a.Sentence -ceq 'No unused cost; 4 units without a price not counted' -and $a.NotPriced -eq 4) $a.Sentence
    Scn $dbs @{ Licence_Class = $cl5; Licence_ReclaimCost = ('SELECT * FROM (' + (Vals @('Currency', 'ReclaimPerYear', 'NotPriced', 'SkuPartNumber') @(@($null, $null, 9, 'P_FREE'), @($null, $null, 2, 'P_ADD'), @($null, $null, 5, 'P_X'), @($null, $null, 1, 'P_PAID'))) + ')') }
    $a = (StatusOf $dbs)['reclaim']
    Check 'V11 unpriced rule, reclaim: only the seats of Paid and Add-on products are counted (2 + 1)' ($a.NotPriced -eq 3 -and $a.Sentence -like '*; 3 seats without a price not counted') $a.Sentence
    Csv $db 'LicenceClass' "SkuPartNumber,Class`r`nP_ZF,Free`r`nP_MAR,Trial`r`nP_JAN2,Free`r`n"; Refresh $db
    $rj = @(QOn $db "SELECT NotPriced, SeatsFreed FROM Licence_ReclaimCost WHERE SkuPartNumber = 'P_JAN2'")[0]; $stj = StatusOf $db
    Check 'V11 unpriced rule at the source: the certain seat of an unpriced FREE licence is a seat but not "without a price" (Licence_ReclaimCost.NotPriced 0, the reclaim sentence says nothing of it)' ($rj.SeatsFreed -eq 1 -and $rj.NotPriced -eq 0 -and $stj['reclaim'].Sentence -ceq '500 EUR certain per year' -and $stj['reclaim'].NotPriced -eq 0) "$($rj.SeatsFreed) $($rj.NotPriced) $($stj['reclaim'].Sentence)"
    Csv $db 'LicenceClass' "SkuPartNumber,Class`r`nP_ZF,Free`r`nP_MAR,Trial`r`n"; Refresh $db
    # a pool of a million units: the number has separators in the text
    $pu2 = QOn $dbu "SELECT StateDetail FROM Licence_Projection WHERE SkuPartNumber = 'U_UNL'"
    Check 'V11 a licence with 1,000,000 purchased units: the state detail writes the number with separators' ($pu2.Count -eq 1 -and $pu2[0].StateDetail -ceq 'The licence has 1,000,000 purchased units, at or above UnlimitedUnits (1,000,000): not a pool that runs out') ($pu2 | Out-String)
    Check 'V11 plurals: one complete load, one load' ((QOn $dbu "SELECT COUNT(*) AS N FROM Licence_Projection WHERE ProjectionState = 'History too short' AND StateDetail LIKE '1 complete load over%'")[0].N -ge 1 -and (QOn $dbu "SELECT COUNT(*) AS N FROM Licence_Runway WHERE Note LIKE '% in 1 load; at least%'")[0].N -ge 1)
    TextScan $dbu 'units store:' $true

    # ============================================================ V12 a price without a currency is not a price (not used, counted, said), and CountedInPool (one rule for "counted in the pool")
    # Five invented price tables on one invented pool: three licences over three loads, one of them a free offer with a nominal million units (UnlimitedUnits).
    function Cells($rows, [string[]]$f) { (@($rows | ForEach-Object { $o = $_; ($f | ForEach-Object { [string]$o.$_ }) -join ':' }) -join ',') }
    function MakePriceStore([string]$Name, [string]$Rows) {
        $d = Join-Path $tmp "$Name\mgg.db"; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $d)
        $s = Open-MggStore -Path $d -DriverPath $DriverPath
        try {
            Reg $s
            $en = @{ P_A = 100; P_B = 50; P_FREE = 1000000 }; $con = @{ P_A = @(40, 50, 60); P_B = @(10, 10, 12); P_FREE = @(3, 4, 5) }
            for ($i = 0; $i -lt 3; $i++) { Land $s 'graph-licenses' @{ Entra_License = @(foreach ($p in 'P_A', 'P_B', 'P_FREE') { Sku (Gd 'aaaaaaaa' (@{ P_A = 1; P_B = 2; P_FREE = 3 }[$p])) $p $en[$p] $con[$p][$i] }) } $L1.AddDays(7 * ($i - 2)) }
        } finally { Close-MggStore -Store $s }
        Csv $d 'LicencePrice' ("SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`n" + $Rows)
        $r = Install $d
        if ($r.Code -ne 0 -or $r.Output -notmatch 'notReadable=0') { Write-Host $r.Output }
        $d
    }
    $L1 = [datetime]::SpecifyKind([datetime]'2026-12-01T10:00:00', 'Utc')
    $cases = [ordered]@{
        'none'       = @{ Rows = ''; Cur = $null; Left = 0; Priced = 0 }
        'allNoCur'   = @{ Rows = "P_A,100,,`r`nP_B,50,  ,`r`n"; Cur = $null; Left = 2; Priced = 0 }
        'mixed'      = @{ Rows = "P_A,100,eur,`r`nP_B,50,,`r`n"; Cur = 'EUR'; Left = 1; Priced = 1 }
        'twoCur'     = @{ Rows = "P_A,100,EUR,`r`nP_B,50,USD,`r`n"; Cur = 'EUR, USD'; Left = 0; Priced = 2 }
        'oneCur'     = @{ Rows = "P_A,100,EUR,`r`nP_B,50,EUR,`r`n"; Cur = 'EUR'; Left = 0; Priced = 2 }
        'newerNoCur' = @{ Rows = "P_A,100,EUR,2026-01-01`r`nP_A,300,,2026-06-01`r`n"; Cur = 'EUR'; Left = 1; Priced = 1 } }
    foreach ($cn in $cases.Keys) {
        $c = $cases[$cn]; $dbc = MakePriceStore $cn $c.Rows
        $pk = (PackOf $dbc)[0]; $pr = QOn $dbc 'SELECT SkuPartNumber, YearlyPrice, Currency, Source FROM Licence_Price ORDER BY SkuPartNumber'; $prr = QOn $dbc 'SELECT * FROM Licence_PriceRow'
        $cost = QOn $dbc "SELECT Currency, COUNT(*) AS Licences, SUM(ConsumedPerYear) AS Consumed, SUM(UnusedPerYear) AS Unused FROM Licence_Cost WHERE Currency IS NOT NULL GROUP BY Currency ORDER BY Currency"
        $unusedNull = (QOn $dbc "SELECT COUNT(*) AS N FROM Licence_Cost WHERE YearlyPrice IS NULL AND (ConsumedPerYear IS NOT NULL OR UnusedPerYear IS NOT NULL OR Currency IS NOT NULL)")[0].N
        $st = StatusOf $dbc
        Write-Host ("INFO  V12 {0}: Currencies={1} | MoneyNote={2} | PriceRowsNoCurrency={3} | PriceRowsNote={4} | PriceRow rows={5} | Cost by currency: {6} | unused topic: {7}" -f $cn, $(if ($null -eq $pk.Currencies) { 'NULL' } else { $pk.Currencies }), $pk.MoneyNote, $pk.PriceRowsNoCurrency, $pk.PriceRowsNote, $prr.Count, ((@($cost | ForEach-Object { "$($_.Currency) consumed=$($_.Consumed) unused=$($_.Unused)" })) -join '; '), $st['unused'].Sentence)
        Check "V12 $cn Currencies is '$($c.Cur)' (never the words '(no currency)')" ((Same $pk.Currencies $c.Cur) -and ([string]$pk.Currencies + [string]$pk.MoneyNote) -notlike '*(no currency)*')
        Check "V12 $cn the left-out count is $($c.Left); the sentence says so, and says nothing at zero" ($pk.PriceRowsNoCurrency -eq $c.Left -and $(if ($c.Left -eq 0) { $pk.PriceRowsNote -ceq '' -and $pk.MoneyNote -notlike '*without a currency*' } else { $pk.PriceRowsNote -ceq ("$($c.Left) price " + $(if ($c.Left -eq 1) { 'row' } else { 'rows' }) + ' without a currency left out, not used') -and $pk.MoneyNote.EndsWith('. ' + $pk.PriceRowsNote) })) "$($pk.PriceRowsNoCurrency) | $($pk.PriceRowsNote) | $($pk.MoneyNote)"
        Check "V12 $cn the money note: $(if ($c.Cur) { 'money in the usable currencies' } else { 'no money is shown' })" ($(if ($c.Cur) { $pk.MoneyNote -like "Money in $($c.Cur) at price table prices*" } else { $pk.MoneyNote -like 'No prices are loaded*no money is shown*' })) $pk.MoneyNote
        Check "V12 $cn Licence_PriceRow has one row per licence priced ($($c.Priced)), Licence_Price still one row per licence (3) with the others 'No price' and no currency" ($prr.Count -eq $c.Priced -and $pr.Count -eq 3 -and @($pr | Where-Object { $_.Source -eq 'No price' -and ($null -ne $_.YearlyPrice -or $null -ne $_.Currency) }).Count -eq 0 -and @($pr | Where-Object { $_.Currency -like '(no*' }).Count -eq 0) (($pr | ForEach-Object { "$($_.SkuPartNumber)=$($_.YearlyPrice)/$($_.Currency)" }) -join ',')
        Check "V12 $cn money views: licences without a usable price have no money (NULL, never 0, no currency)" ($unusedNull -eq 0 -and $cost.Count -eq @($c.Cur -split ', ' | Where-Object { $_ }).Count) ($cost | Out-String)
    }
    $c3 = (QOn (Join-Path $tmp 'mixed\mgg.db') 'SELECT SkuPartNumber, YearlyPrice, Currency FROM Licence_Cost ORDER BY SkuPartNumber')
    Check 'V12 mixed: the licence whose only row has no currency is not priced exactly as if it had no row (P_B NULL, NULL); the other is priced (P_A 100 EUR)' ((Cells $c3 'SkuPartNumber', 'YearlyPrice', 'Currency') -ceq 'P_A:100:EUR,P_B::,P_FREE::') (Cells $c3 'SkuPartNumber', 'YearlyPrice', 'Currency')
    $c4 = (QOn (Join-Path $tmp 'newerNoCur\mgg.db') 'SELECT SkuPartNumber, YearlyPrice, Currency FROM Licence_Cost ORDER BY SkuPartNumber')
    Check 'V12 a newer row without a currency is skipped: the older row with a currency stays in force' ((Cells $c4 'SkuPartNumber', 'YearlyPrice', 'Currency') -ceq 'P_A:100:EUR,P_B::,P_FREE::') (Cells $c4 'SkuPartNumber', 'YearlyPrice', 'Currency')
    $c5 = (QOn (Join-Path $tmp 'twoCur\mgg.db') "SELECT Currency FROM Licence_Cost WHERE Currency IS NOT NULL ORDER BY Currency")
    Check 'V12 two currencies: one row each, no sum across them' ((($c5 | ForEach-Object { $_.Currency }) -join ',') -ceq 'EUR,USD')

    # CountedInPool on the 'oneCur' store: the free offer (1,000,000 units) is 0, the others 1, in all three views, and the sums equal the overview sentence
    $dbo = Join-Path $tmp 'oneCur\mgg.db'
    $h = QOn $dbo 'SELECT SkuPartNumber, CountedInPool, COUNT(*) AS N FROM Licence_PoolHistory GROUP BY SkuPartNumber, CountedInPool ORDER BY SkuPartNumber'
    Check 'V12 CountedInPool in Licence_PoolHistory: P_A 1, P_B 1, P_FREE 0, on all three loads' ((Cells $h 'SkuPartNumber', 'CountedInPool', 'N') -ceq 'P_A:1:3,P_B:1:3,P_FREE:0:3') (Cells $h 'SkuPartNumber', 'CountedInPool', 'N')
    $h = QOn $dbo 'SELECT SkuPartNumber, CountedInPool, COUNT(*) AS N FROM Licence_PoolChange GROUP BY SkuPartNumber, CountedInPool ORDER BY SkuPartNumber'
    Check 'V12 CountedInPool in Licence_PoolChange: P_A 1, P_B 1, P_FREE 0, two pairs each' ((Cells $h 'SkuPartNumber', 'CountedInPool', 'N') -ceq 'P_A:1:2,P_B:1:2,P_FREE:0:2') (Cells $h 'SkuPartNumber', 'CountedInPool', 'N')
    $h = QOn $dbo 'SELECT SkuPartNumber, CountedInPool FROM Licence_Cost ORDER BY SkuPartNumber'
    Check 'V12 CountedInPool in Licence_Cost: P_A 1, P_B 1, P_FREE 0' ((Cells $h 'SkuPartNumber', 'CountedInPool') -ceq 'P_A:1,P_B:1,P_FREE:0') (Cells $h 'SkuPartNumber', 'CountedInPool')
    $ov = (StatusOf $dbo)['overview']
    $cnt = (QOn $dbo 'SELECT SUM(PurchasedUnits) AS P, SUM(ConsumedUnits) AS C FROM Licence_Cost WHERE CountedInPool = 1')[0]
    $hist = (QOn $dbo 'SELECT SUM(EnabledUnits) AS P, SUM(ConsumedUnits) AS C FROM Licence_PoolHistory WHERE CountedInPool = 1 AND LoadId = (SELECT MAX(LoadId) FROM Licence_PoolHistory)')[0]
    $histAll = (QOn $dbo 'SELECT SUM(EnabledUnits) AS P FROM Licence_PoolHistory WHERE LoadId = (SELECT MAX(LoadId) FROM Licence_PoolHistory)')[0]
    Write-Host ("INFO  V12 overview sentence: {0} | Figure={1} | sum over CountedInPool=1 (Cost) purchased {2} consumed {3} | (PoolHistory, newest load) purchased {4} consumed {5} | sum over every licence: purchased {6}" -f $ov.Sentence, $ov.Figure, $cnt.P, $cnt.C, $hist.P, $hist.C, $histAll.P)
    Check 'V12 SUM over CountedInPool = 1 equals the overview sentence, from Licence_Cost and from Licence_PoolHistory (150 purchased, 72 consumed); over every licence the purchased units differ by the million' ($ov.Sentence -like "$($cnt.C) of $($cnt.P) units consumed*" -and $ov.Figure -eq $cnt.C -and $cnt.P -eq 150 -and $cnt.C -eq 72 -and $hist.P -eq $cnt.P -and $hist.C -eq $cnt.C -and $histAll.P -eq 1000150) $ov.Sentence
    Csv $dbo 'LicenceSetting' "Setting,Value`r`nUnlimitedUnits,100`r`n"
    $h = QOn $dbo 'SELECT SkuPartNumber, CountedInPool FROM Licence_Cost ORDER BY SkuPartNumber'
    Check 'V12 the setting UnlimitedUnits moves the rule everywhere: at 100 the licence with 100 units is out too (P_A 0, P_B 1, P_FREE 0), Licence_PoolHistory and Licence_PoolChange agree, and the overview sentence follows' ((Cells $h 'SkuPartNumber', 'CountedInPool') -ceq 'P_A:0,P_B:1,P_FREE:0' -and (Cells (QOn $dbo 'SELECT DISTINCT SkuPartNumber, CountedInPool FROM Licence_PoolHistory ORDER BY SkuPartNumber') 'SkuPartNumber', 'CountedInPool') -ceq 'P_A:0,P_B:1,P_FREE:0' -and (Cells (QOn $dbo 'SELECT DISTINCT SkuPartNumber, CountedInPool FROM Licence_PoolChange ORDER BY SkuPartNumber') 'SkuPartNumber', 'CountedInPool') -ceq 'P_A:0,P_B:1,P_FREE:0' -and (StatusOf $dbo)['overview'].Sentence -like '12 of 50 units consumed*')
    # the counted views need no condition of their own: the rows of the full view with CountedInPool = 1, same columns, same order; and Licence_Projection reads the threshold from Licence_PoolRule (the setting at 100 is seen there too)
    $pcc = QOn $dbo 'SELECT * FROM Licence_PoolChangeCounted ORDER BY LoadId, SkuId'; $pcf = QOn $dbo 'SELECT * FROM Licence_PoolChange WHERE CountedInPool = 1 ORDER BY LoadId, SkuId'
    $phc = QOn $dbo 'SELECT * FROM Licence_PoolHistoryCounted ORDER BY LoadId, SkuId'; $phf = QOn $dbo 'SELECT * FROM Licence_PoolHistory WHERE CountedInPool = 1 ORDER BY LoadId, SkuId'
    $cols = { param($v) ((QOn $dbo "SELECT name FROM pragma_table_info('$v') ORDER BY cid") | ForEach-Object { $_.name }) -join ',' }
    Check 'V13 Licence_PoolChangeCounted and Licence_PoolHistoryCounted: the rows of Licence_PoolChange and Licence_PoolHistory with CountedInPool = 1, the same columns in the same order, and only counted pools (at UnlimitedUnits 100 only P_B)' ($pcc.Count -gt 0 -and $phc.Count -gt 0 -and $pcc.Count -eq $pcf.Count -and $phc.Count -eq $phf.Count -and (& $cols 'Licence_PoolChangeCounted') -ceq (& $cols 'Licence_PoolChange') -and (& $cols 'Licence_PoolHistoryCounted') -ceq (& $cols 'Licence_PoolHistory') -and ((Cells $pcc 'SkuPartNumber', 'CountedInPool') -split ',' | Sort-Object -Unique) -ceq 'P_B:1' -and (Cells $phc 'LoadId', 'SkuId', 'ConsumedUnits') -ceq (Cells $phf 'LoadId', 'SkuId', 'ConsumedUnits')) ((Cells $pcc 'SkuPartNumber', 'CountedInPool'))
    $prj = QOn $dbo "SELECT SkuPartNumber, ProjectionState FROM Licence_Projection WHERE SkuPartNumber IN ('P_A', 'P_FREE') ORDER BY SkuPartNumber"
    Check 'V13 Licence_Projection takes the threshold from Licence_PoolRule: with UnlimitedUnits 100 the licences with 100 units or more are Unlimited or not counted' ((Cells $prj 'SkuPartNumber', 'ProjectionState') -ceq 'P_A:Unlimited or not counted,P_FREE:Unlimited or not counted') (Cells $prj 'SkuPartNumber', 'ProjectionState')
    $e = QOn $dbe 'SELECT * FROM Licence_PriceRow'
    Check 'V12 a store with nothing: Licence_PriceRow has no row, the new PackStatus columns say 0 and an empty sentence, CountedInPool views are empty' ($e.Count -eq 0 -and (QOn $dbe 'SELECT PriceRowsNoCurrency AS N, PriceRowsNote AS T FROM Licence_PackStatus')[0].N -eq 0 -and (QOn $dbe 'SELECT PriceRowsNote AS T FROM Licence_PackStatus')[0].T -ceq '' -and (QOn $dbe 'SELECT COUNT(*) AS N FROM Licence_PoolHistory')[0].N -eq 0)

    # ============================================================ V10 the demo store (a small build): which licence shows which runway state, the sentences as text
    if (-not $SkipDemo) {
        $dbd = Join-Path $tmp 'demo\demo.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dbd)
        $demoScript = Join-Path $root 'tools\New-MggDemoStore.ps1'
        $out = & pwsh -NoProfile -Command "& '$demoScript' -Output '$dbd' -Scale 0.5 -Data Identity,Subscriptions,Groups,Mailboxes -Report identity,groups,licences" 2>&1 | Out-String
        Check 'V10 the demo store builds with the licences report' ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $dbd)) $out
        if (Test-Path -LiteralPath $dbd) {
            $dp = QOn $dbd 'SELECT ProductName, SkuPartNumber, UtilisationPercent, WeeksToRunOut, RunwayState, RunwayStateKey FROM Licence_Projection ORDER BY SkuPartNumber'
            foreach ($x in $dp) { Write-Host ("INFO  demo runway: {0} ({1}) {2}% {3} weeks -> {4} [{5}]" -f $x.ProductName, $x.SkuPartNumber, $x.UtilisationPercent, $x.WeeksToRunOut, $x.RunwayState, $x.RunwayStateKey) }
            $have = @($dp | ForEach-Object { [string]$_.RunwayState } | Sort-Object -Unique)
            Check 'V10 demo: Critical, Watch, Healthy and No date all occur' (($have -contains 'Critical') -and ($have -contains 'Watch') -and ($have -contains 'Healthy') -and ($have -contains 'No date')) ($have -join ',')
            foreach ($x in (QOn $dbd 'SELECT Verdict, Sentence, State FROM Licence_Verdict ORDER BY Ord')) { Write-Host ("INFO  demo verdict {0} [{1}]: {2}" -f $x.Verdict, $x.State, $x.Sentence) }
            foreach ($x in (QOn $dbd 'SELECT Topic, Sentence, State, Figure, Unit, Note FROM Licence_Status ORDER BY Ord')) { Write-Host ("INFO  demo status {0} [{1}] fig={2} unit={3}: {4} {5}" -f $x.Topic, $x.State, $x.Figure, $x.Unit, $x.Sentence, $x.Note) }
            $x = (QOn $dbd 'SELECT * FROM Licence_PackStatus')[0]; Write-Host ("INFO  demo pack status: {0} | {1}" -f $x.DataAsOfSentence, $x.MoneyNote)
            $dv = QOn $dbd 'SELECT * FROM Licence_Verdict'; $ds = QOn $dbd 'SELECT * FROM Licence_Status'
            TextScan $dbd 'demo store:' $true
            Check 'V10 demo: two verdicts, nineteen topics, states from the closed set, no empty sentence' ($dv.Count -eq 2 -and $ds.Count -eq 19 -and @($dv + $ds | Where-Object { -not $_.Sentence -or $States -notcontains $_.State }).Count -eq 0)
        }
    }
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`nTest-LicenceVerdict: {0} passed, {1} failed ({2:N0} s)" -f $script:pass, $script:fail, $sw.Elapsed.TotalSeconds)
exit $script:fail
