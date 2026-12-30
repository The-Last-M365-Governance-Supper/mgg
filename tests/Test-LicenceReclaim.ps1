<#
.SYNOPSIS  Tests of the licence reclaim states (reports\licences\views.sql: Licence_Reclaim, Licence_ReclaimCost, Licence_Seat, Licence_Totals, Licence_Action), the keep-list setup
           table, the SharedMailboxGB setting and the engine view Mgg_PackFreshness. Invented rows only (contoso), temporary databases.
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
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-licreclaim-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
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
$skuE3 = 'aaaaaaaa-0000-0000-0000-000000000001'; $skuE5 = 'aaaaaaaa-0000-0000-0000-000000000002'; $skuEx = 'aaaaaaaa-0000-0000-0000-000000000003'; $grp = 'bbbbbbbb-0000-0000-0000-000000000001'
$when = [datetime]::UtcNow.AddHours(-2)
function Sku($id, $part, $enabled, $consumed) { [ordered]@{ skuId = $id; skuPartNumber = $part; capabilityStatus = 'Enabled'; appliesTo = 'User'; prepaidUnits = "{`"enabled`":$enabled,`"warning`":0,`"suspended`":0,`"lockedOut`":0}"; consumedUnits = $consumed; servicePlans = '[]' } }
function UL($user, $upn, $sku, $group = $null) { [ordered]@{ UserId = $user; UserPrincipalName = $upn; SkuId = $sku; AssignedByGroup = $group; State = 'Active'; Error = $null; LastUpdatedDateTime = '2026-12-01T00:00:00Z'; DisabledPlans = '' } }
function User($id, $upn, $enabled) { [ordered]@{ Id = $id; UserPrincipalName = $upn; DisplayName = "Name of $upn"; Department = 'Finance'; UserType = 'Member'; AccountEnabled = $enabled } }
function Mb($id, $upn, $type, $archive = 'None', $hold = 0) { [ordered]@{ ExternalDirectoryObjectId = $id; UserPrincipalName = $upn; PrimarySmtpAddress = $upn; DisplayName = "Name of $upn"; RecipientTypeDetails = $type; Alias = ($upn -split '@')[0]; ArchiveStatus = $archive; ArchiveGuid = '00000000-0000-0000-0000-000000000000'; LitigationHoldEnabled = $hold } }
function St($upn, [long]$bytes, $items = $null, $last = $null) { [ordered]@{ Mailbox = $upn; Archive = 0; ItemCount = $items; TotalItemSizeBytes = $bytes; LastLogonTime = $last; LastUserActionTime = $last; LastInteractionTime = $null } }
function Us($upn, [long]$bytes, $items = $null, $last = $null) { [ordered]@{ Report_Refresh_Date = $null; User_Principal_Name = $upn; Last_Activity_Date = $last; Item_Count = $(if ($null -ne $items) { [string]$items } else { $null }); Storage_Used__Byte_ = [string]$bytes } }
function Sign($user, $last) { [ordered]@{ UserId = $user; LastSignInDateTime = $last; LastNonInteractiveSignInDateTime = $null; LastSuccessfulSignInDateTime = $last } }
$skuMtr = 'aaaaaaaa-0000-0000-0000-000000000004'

try {
    # the users: id, upn, what they hold, what Exchange says. Expected state in the comments below.
    $ids = @{}; $n = 0
    foreach ($name in 'nomb', 'ord', 'small', 'big', 'arch', 'hold', 'nosize', 'viausage', 'edge', 'polshared', 'polord', 'both', 'unpriced', 'active', 'room', 'room2', 'equip', 'mtrdev', 'finance-archive', 'prot1', 'prot2', 'records-team', 'prot4', 'usageonly') { $n++; $ids[$name] = ('cccccccc-0000-0000-0000-{0:D12}' -f $n) }
    function Upn($k) { "$k@contoso.com" }
    $enabledUsers = 'active', 'room2', 'equip'
    function New-Store([string]$Path, [bool]$Exchange, [bool]$Stats = $true) {
        $s = Open-MggStore -Path $Path -DriverPath $DriverPath
        try {
            Register-MggFeed -Store $s -Name 'graph-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_License'
            Register-MggFeed -Store $s -Name 'graph-user-licenses' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserLicense'
            Register-MggFeed -Store $s -Name 'graph-licensing-groups' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember'
            Register-MggFeed -Store $s -Name 'graph-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_User'
            Register-MggFeed -Store $s -Name 'graph-user-signin-activity' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_UserSignInActivity'
            Register-MggFeed -Store $s -Name 'exo-mailboxes' -Shape sweep -Connector exo -CadenceMinutes 1440 -Tables 'Exo_Mailbox'
            Register-MggFeed -Store $s -Name 'exo-mailbox-statistics' -Shape sweep -Connector exo -CadenceMinutes 10080 -Tables 'Exo_MailboxStatistics'
            Register-MggFeed -Store $s -Name 'graph-report-mailbox-usage' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_MailboxUsageDetail'
            Register-MggFeed -Store $s -Name 'graph-subscriptions' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Entra_Subscription'
            Register-MggFeed -Store $s -Name 'graph-report-active-users' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_ActiveUserDetail'
            Register-MggFeed -Store $s -Name 'graph-report-teams-user-activity' -Shape sweep -Connector graph -CadenceMinutes 1440 -Tables 'Report_TeamsUserActivityDetail'
            # E3: 20 seats held (the 'both' user holds one seat twice); 17 disabled accounts hold E3, 'unpriced' holds EXCHANGEENTERPRISE, 'mtrdev' a meeting-room device licence
            $e3 = 'nomb', 'ord', 'small', 'big', 'arch', 'hold', 'nosize', 'viausage', 'edge', 'both', 'active', 'room', 'room2', 'equip', 'finance-archive', 'prot1', 'prot2', 'records-team', 'prot4', 'usageonly'
            Land $s 'graph-licenses' @{ Entra_License = @((Sku $skuE3 'SPE_E3' 100 $e3.Count), (Sku $skuE5 'SPE_E5' 10 2), (Sku $skuEx 'EXCHANGEENTERPRISE' 10 1), (Sku $skuMtr 'Microsoft_Teams_Rooms_Pro' 10 1)) } $when
            $ul = @(); foreach ($k in $e3) { $ul += (UL $ids[$k] (Upn $k) $skuE3) }
            $ul += (UL $ids['both'] (Upn 'both') $skuE3 $grp)
            $ul += (UL $ids['polshared'] (Upn 'polshared') $skuE5); $ul += (UL $ids['polord'] (Upn 'polord') $skuE5); $ul += (UL $ids['unpriced'] (Upn 'unpriced') $skuEx); $ul += (UL $ids['mtrdev'] (Upn 'mtrdev') $skuMtr)
            Land $s 'graph-user-licenses' @{ Entra_UserLicense = $ul } $when
            $users = @(); foreach ($k in $ids.Keys) { $users += (User $ids[$k] (Upn $k) $(if ($k -in $enabledUsers) { 1 } else { 0 })) }
            Land $s 'graph-users' @{ Entra_User = $users } $when
            Land $s 'graph-subscriptions' @{ Entra_Subscription = @([ordered]@{ id = 'sub1'; commerceSubscriptionId = 'c1'; createdDateTime = '2025-01-01T00:00:00Z'; isTrial = $false; nextLifecycleDateTime = '2027-01-01T00:00:00Z'; ownerId = 'o1'; ownerTenantId = 't1'; ownerType = 'User'; serviceStatus = '[]'; skuId = $skuE3; skuPartNumber = 'SPE_E3'; status = 'Enabled'; totalLicenses = 100 }) } $when
            Land $s 'graph-user-signin-activity' @{ Entra_UserSignInActivity = @((Sign $ids['prot2'] ([datetime]::UtcNow.AddDays(-2).ToString('yyyy-MM-ddTHH:mm:ssZ'))), (Sign $ids['prot4'] ([datetime]::UtcNow.AddDays(-2).ToString('yyyy-MM-ddTHH:mm:ssZ')))) } $when      # prot4 SIGNED IN 2 days ago, but no service reports activity for 700 days: the sign-in must not make it active
            function Ax($k, $days) { [ordered]@{ Report_Refresh_Date = [datetime]::UtcNow.AddDays(-2).ToString('yyyy-MM-dd'); User_Principal_Name = (Upn $k); Is_Deleted = 'False'; Exchange_Last_Activity_Date = [datetime]::UtcNow.AddDays($days).ToString('yyyy-MM-dd'); OneDrive_Last_Activity_Date = $null; SharePoint_Last_Activity_Date = $null; Teams_Last_Activity_Date = $null; Yammer_Last_Activity_Date = $null } }
            Land $s 'graph-report-active-users' @{ Report_ActiveUserDetail = @((Ax 'prot2' -2), (Ax 'prot4' -700)) } $when
            Land $s 'graph-report-teams-user-activity' @{ Report_TeamsUserActivityDetail = @([ordered]@{ Report_Refresh_Date = [datetime]::UtcNow.AddDays(-2).ToString('yyyy-MM-dd'); User_Principal_Name = (Upn 'prot2'); Last_Activity_Date = [datetime]::UtcNow.AddDays(-3).ToString('yyyy-MM-dd'); Is_Deleted = 'False' }) } $when
            Land $s 'graph-licensing-groups' @{ Entra_LicensingGroup = @([ordered]@{ GroupId = $grp; DisplayName = 'LIC-E3'; Criteria = ''; GroupTypes = ''; MembershipRule = $null; LicenseProcessingState = 'ProcessingComplete'; OnPremisesSyncEnabled = $null })
                                              Entra_LicensingGroupLicense = @([ordered]@{ GroupId = $grp; SkuId = $skuE3; DisabledPlans = '' }); Entra_LicensingGroupMember = @([ordered]@{ GroupId = $grp; MemberId = $ids['both']; ODataType = '#microsoft.graph.user' }) } $when
            if ($Exchange) {
                $mb = @((Mb $ids['ord'] (Upn 'ord') 'UserMailbox'), (Mb $ids['small'] (Upn 'small') 'SharedMailbox'), (Mb $ids['big'] (Upn 'big') 'SharedMailbox'),
                        (Mb $ids['arch'] (Upn 'arch') 'SharedMailbox' 'Active'), (Mb $ids['hold'] (Upn 'hold') 'SharedMailbox' 'None' 1), (Mb $ids['nosize'] (Upn 'nosize') 'SharedMailbox'),
                        (Mb $ids['viausage'] (Upn 'viausage') 'SharedMailbox'), (Mb $ids['edge'] (Upn 'edge') 'SharedMailbox'), (Mb $ids['polshared'] (Upn 'polshared') 'SharedMailbox'),
                        (Mb $ids['polord'] (Upn 'polord') 'UserMailbox'), (Mb $ids['both'] (Upn 'both') 'UserMailbox'), (Mb $ids['active'] (Upn 'active') 'UserMailbox'), (Mb $ids['room'] (Upn 'room') 'RoomMailbox'),
                        (Mb $ids['room2'] (Upn 'room2') 'RoomMailbox'), (Mb $ids['equip'] (Upn 'equip') 'EquipmentMailbox'), (Mb $ids['mtrdev'] (Upn 'mtrdev') 'RoomMailbox'),
                        (Mb $ids['finance-archive'] (Upn 'finance-archive') 'SharedMailbox'), (Mb $ids['prot2'] (Upn 'prot2') 'UserMailbox'))
                Land $s 'exo-mailboxes' @{ Exo_Mailbox = $mb } $when
                if ($Stats) {
                    Land $s 'exo-mailbox-statistics' @{ Exo_MailboxStatistics = @((St (Upn 'small') (10 * $GB)), (St (Upn 'big') (60 * $GB)), (St (Upn 'arch') (5 * $GB)), (St (Upn 'hold') (5 * $GB)), (St (Upn 'edge') (50 * $GB)), (St (Upn 'polshared') (1 * $GB)),
                                                                                  (St (Upn 'finance-archive') (3 * $GB) 900 '2026-02-01T08:00:00Z'), (St (Upn 'ord') (2 * $GB) 1200 '2026-06-01T10:00:00Z')) } $when
                    Land $s 'graph-report-mailbox-usage' @{ Report_MailboxUsageDetail = @((Us (Upn 'viausage') (20 * $GB)), (Us (Upn 'small') (99 * $GB)), (Us (Upn 'usageonly') (4 * $GB) 80 '2026-05-05')) } $when
                }
            }
        } finally { Close-MggStore -Store $s }
    }
    $keep = "SkuPartNumber,AppliesTo,Reason`r`nspe_e5 ,SharedMailbox,Security licence kept on shared mailboxes`r`n"
    $price = "SkuPartNumber,YearlyPrice,Currency,ValidFrom`r`nSPE_E3,360,EUR,`r`nSPE_E5,600,EUR,`r`n"
    $dnd = "Kind,Value,Scope,RequestedByEntity,Reason,Reference,DecidedBy,DecidedOn,ReviewOn`r`n" +
           "UserPrincipalName,PROT1@contoso.com,Licence,Finance,Shared device,REQ-1,A. Example,2026-01-10,2020-01-01`r`n" +
           "Object Id,$($ids['prot2']),*, LEGAL ,Service account,REQ-2,B. Example,2025-01-01,2030-01-01`r`n" +
           "NamePattern,*Records*,Licence,Records,Archive of records,,C. Example,2024-01-01,`r`n" +
           "UserPrincipalName,prot4@contoso.com,,Sales,Keep after separation,REQ-4,C. Example,2026-02-01,2030-01-01`r`n" +
           "UserPrincipalName,gone@contoso.com,Licence,Sales,Left the company,REQ-5,C. Example,2026-03-01,2030-01-01`r`n" +
           "UserPrincipalName,room2@contoso.com,Inactive,Facilities,Shared device,REQ-6,C. Example,2026-03-01,2030-01-01`r`n" +
           "SomethingElse,ignored@contoso.com,*,,,,,,`r`n"

    # ------------------------------------------------------------ L1 the full picture
    $db = Join-Path $tmp 'full\mgg.db'; New-Store $db $true
    Csv $db 'LicencePrice' $price; Csv $db 'LicenceKeep' $keep; Csv $db 'DoNotDelete' $dnd
    $r = Install $db
    Check 'L1 the report installs with the keep table and the do-not-delete list, every view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    $d = QOn $db "SELECT UserPrincipalName, Reason, Decision, FreesSeat, YearlyValue, CheckValue, MailboxSizeGB, SizeSource FROM Licence_Reclaim WHERE Reason NOT LIKE '7 %' ORDER BY UserPrincipalName, SkuPartNumber, AssignmentPath"
    $g = @{}; foreach ($x in $d) { if (-not $g.ContainsKey($x.UserPrincipalName)) { $g[$x.UserPrincipalName] = @() }; $g[$x.UserPrincipalName] += $x }
    function St1($k) { [string]$g["$k@contoso.com"][0].Reason }
    function Dec($k) { [string]$g["$k@contoso.com"][0].Decision }
    Check 'L1 state 1 Certain: disabled, no mailbox' ((St1 'nomb') -eq '1 Candidate: disabled, no mailbox' -and (Dec 'nomb') -eq '1 Certain')  (St1 'nomb')
    Check 'L1 state 2 Check first: disabled, ordinary user mailbox' ((St1 'ord') -eq '2 Check first: disabled, ordinary mailbox' -and (Dec 'ord') -eq '2 Check first')
    Check 'L1 state 3 Check first: shared mailbox, 10 GB by statistics, no archive, no hold; the usage report (99 GB) is only the second source' ((St1 'small') -eq '3 Check first: shared mailbox under the limit' -and (Dec 'small') -eq '2 Check first' -and $g['small@contoso.com'][0].MailboxSizeGB -eq 10 -and $g['small@contoso.com'][0].SizeSource -eq 'Statistics') (Cells $g['small@contoso.com'] 'Reason', 'MailboxSizeGB', 'SizeSource')
    Check 'L1 state 3: size known only from the usage report counts (20 GB)' ((St1 'viausage') -like '3 Check first*' -and $g['viausage@contoso.com'][0].SizeSource -eq 'Usage report' -and $g['viausage@contoso.com'][0].MailboxSizeGB -eq 20)
    Check 'L1 state 3: exactly 50 GB is not over the limit' ((St1 'edge') -like '3 Check first*')
    $dd = QOn $db "SELECT UserPrincipalName, StateDetail FROM Licence_Reclaim WHERE Reason LIKE '4 %'"
    Check 'L1 state 4 Kept: over the limit, with an archive, on litigation hold; StateDetail says which' ((St1 'big') -like '4 Kept*' -and (St1 'arch') -like '4 Kept*' -and (St1 'hold') -like '4 Kept*' -and (Dec 'big') -eq 'Kept' -and ((@($dd | Where-Object { $_.UserPrincipalName -eq 'big@contoso.com' })[0].StateDetail) -like '*over the size limit (60*') -and ((@($dd | Where-Object { $_.UserPrincipalName -eq 'arch@contoso.com' })[0].StateDetail) -like '*has an archive*') -and ((@($dd | Where-Object { $_.UserPrincipalName -eq 'hold@contoso.com' })[0].StateDetail) -like '*litigation hold*')) (Cells $dd 'UserPrincipalName', 'StateDetail')
    Check 'L1 state 5: the keep list (part number case and spaces ignored, AppliesTo SharedMailbox) keeps the shared mailbox and not the ordinary one' ((St1 'polshared') -eq '5 Kept by policy' -and (St1 'polord') -like '2 Check first*' -and (@($d | Where-Object { $_.UserPrincipalName -eq 'polshared@contoso.com' })[0]).FreesSeat -eq 0)
    Check 'L1 state 6 Check first: a shared mailbox with no size on record is not checked' ((St1 'nosize') -eq '6 Not checked against mailboxes' -and (Dec 'nosize') -eq '2 Check first')
    Check 'L1 state 6: no mailbox row but the usage report holds a row for the user name: data may exist, so Check first, never Certain' ((St1 'usageonly') -eq '6 Not checked against mailboxes' -and (Dec 'usageonly') -eq '2 Check first')
    Check 'L1 FreesSeat is 1 on state 1 only; YearlyValue only on Certain rows; CheckValue only on Check-first rows' (@($d | Where-Object { ($_.Reason -match '^1 ') -ne ($_.FreesSeat -eq 1) }).Count -eq 0 -and @($d | Where-Object { $_.Decision -ne '1 Certain' -and $null -ne $_.YearlyValue }).Count -eq 0 -and @($d | Where-Object { $_.Decision -ne '2 Check first' -and $null -ne $_.CheckValue }).Count -eq 0) (Cells $d 'UserPrincipalName', 'Decision', 'YearlyValue', 'CheckValue')
    $dd = QOn $db "SELECT AssignmentPath, Reason, YearlyValue, CheckValue FROM Licence_Reclaim WHERE UserPrincipalName = 'both@contoso.com' ORDER BY Reason, AssignmentPath"
    Check 'L1 a seat held directly and through a group: two Check-first rows and one tidy-up row, the value on one row only (the Direct one)' ((Cells $dd 'AssignmentPath', 'Reason', 'YearlyValue', 'CheckValue') -eq 'Direct:2 Check first: disabled, ordinary mailbox::360,Group:2 Check first: disabled, ordinary mailbox::,Direct:7 Tidy-up: direct and group::') (Cells $dd 'AssignmentPath', 'Reason', 'YearlyValue', 'CheckValue')
    $dd = QOn $db "SELECT Reason, YearlyValue FROM Licence_Reclaim WHERE UserPrincipalName = 'unpriced@contoso.com'"
    Check 'L1 a Certain row with no price: FreesSeat 1, YearlyValue NULL (not 0)' ((Cells $dd 'Reason', 'YearlyValue') -eq '1 Candidate: disabled, no mailbox:')

    # resource accounts
    $rs = QOn $db "SELECT UserPrincipalName, Reason, Decision, AccountState, FreesSeat, YearlyValue, CheckValue, StateDetail, WhatBreaks FROM Licence_Reclaim WHERE MailboxType IN ('RoomMailbox', 'EquipmentMailbox') ORDER BY UserPrincipalName"
    Check 'L1 state 8 Attention: room and equipment accounts, enabled (room2, equip) and disabled (room, mtrdev), are listed, Attention, and never a candidate (no seat, no value)' ($rs.Count -eq 4 -and @($rs | Where-Object { $_.Decision -eq '3 Attention' -and $_.Reason -like '8 Attention*' -and $_.FreesSeat -eq 0 -and $null -eq $_.YearlyValue -and $null -eq $_.CheckValue }).Count -eq 4 -and (Cells $rs 'UserPrincipalName', 'AccountState') -eq 'equip@contoso.com:Enabled,mtrdev@contoso.com:Disabled,room2@contoso.com:Enabled,room@contoso.com:Disabled') (Cells $rs 'UserPrincipalName', 'Decision', 'AccountState')
    Check 'L1 Attention detail names the licence and says resource accounts are normally disabled' ($rs[0].StateDetail -like '*SPE_E3*' -and $rs[0].StateDetail -like '*normally disabled*' -and $rs[0].WhatBreaks -like '*device*')
    # what breaks / check before / retention caveat
    $w = QOn $db "SELECT UserPrincipalName, WhatBreaks, CheckBefore, RetentionCaveat, NameHint, MailboxItems, MailboxLastActivity, MailboxStatsLastActivity FROM Licence_Reclaim WHERE Reason NOT LIKE '7 %'"
    function Wb($k) { @($w | Where-Object { $_.UserPrincipalName -eq "$k@contoso.com" })[0] }
    Check 'L1 Check first (ordinary mailbox): WhatBreaks says the mailbox is removed and gives size, items and the two kinds of last activity apart (the usage report, the mailbox itself); CheckBefore says convert or export; the retention caveat is there' ((Wb 'ord').WhatBreaks -like '*removes this user mailbox*' -and (Wb 'ord').WhatBreaks -like '*2 GB, 1,200 items, last activity in the usage report not landed (the mailbox itself: last user action or interaction 2026-06-01)*' -and (Wb 'ord').CheckBefore -like '*convert*shared*export*' -and (Wb 'ord').RetentionCaveat -like 'Retention policy holds are not collected*' -and (Wb 'ord').MailboxItems -eq 1200 -and $null -eq (Wb 'ord').MailboxLastActivity -and (Wb 'ord').MailboxStatsLastActivity -eq '2026-06-01') (Wb 'ord').WhatBreaks
    Check 'L1 Check first (shared mailbox under the limit): WhatBreaks names the limit, the size is shown, items are said not landed' ((Wb 'small').WhatBreaks -like '*under 50 GB*' -and (Wb 'small').CheckBefore -like '*archive of records*')
    Check 'L1 Check first (shared mailbox with statistics and items): size, items and last activity are in the sentence' ((Wb 'finance-archive').WhatBreaks -like '*3 GB, 900 items, last activity in the usage report *(the mailbox itself: last user action or interaction 2026-02-01)*')
    Check 'L1 Check first (usage report only, no mailbox row): says data may exist' ((Wb 'usageonly').WhatBreaks -like '*other feeds hold a size, item or usage row*')
    Check 'L1 every Check-first row carries the retention caveat, a WhatBreaks and a CheckBefore; Certain and kept rows carry no caveat' (@($w | Where-Object { $_.UserPrincipalName -in 'ord@contoso.com', 'small@contoso.com', 'viausage@contoso.com', 'edge@contoso.com', 'nosize@contoso.com', 'usageonly@contoso.com', 'polord@contoso.com', 'both@contoso.com', 'finance-archive@contoso.com' } | Where-Object { -not $_.RetentionCaveat -or -not $_.WhatBreaks -or -not $_.CheckBefore }).Count -eq 0 -and $null -eq (Wb 'nomb').RetentionCaveat -and $null -eq (Wb 'big').RetentionCaveat -and (Wb 'nomb').WhatBreaks -like 'Nothing*')
    Check 'L1 NameHint flags the archive-named shared mailbox with both words and nothing else' ((Wb 'finance-archive').NameHint -match 'archive' -and (Wb 'finance-archive').NameHint -match 'finance' -and @($w | Where-Object { $_.NameHint }).Count -eq 1) (Cells $w 'UserPrincipalName', 'NameHint')

    # do-not-delete
    $pr = QOn $db "SELECT UserPrincipalName, Reason, Decision, FreesSeat, YearlyValue, StateDetail, OnDoNotDeleteList FROM Licence_Reclaim WHERE UserPrincipalName IN ('prot1@contoso.com', 'prot2@contoso.com', 'records-team@contoso.com', 'prot4@contoso.com', 'room2@contoso.com') ORDER BY UserPrincipalName"
    function Pr($k) { @($pr | Where-Object { $_.UserPrincipalName -eq "$k@contoso.com" })[0] }
    Check 'L1 do-not-delete by UserPrincipalName (case ignored, Scope Licence): Kept, with reason, reference, requester, who and when; the past review date is said and the row still protects' ((Pr 'prot1').Reason -eq '9 Kept: on the do-not-delete list' -and (Pr 'prot1').Decision -eq 'Kept' -and (Pr 'prot1').FreesSeat -eq 0 -and $null -eq (Pr 'prot1').YearlyValue -and (Pr 'prot1').StateDetail -like '*Shared device*REQ-1*requested by Finance*decided by A. Example on 2026-01-10*review date 2020-01-01 has passed*') (Pr 'prot1').StateDetail
    Check 'L1 do-not-delete by ObjectId (kind written "Object Id", Scope *): Kept although the account has a mailbox' ((Pr 'prot2').Reason -like '9 Kept*' -and (Pr 'prot2').StateDetail -like '*REQ-2*requested by LEGAL*')
    Check 'L1 do-not-delete by NamePattern (wildcards, case ignored, Scope Licence): Kept' ((Pr 'records-team').Reason -like '9 Kept*')
    Check 'L1 Scope Inactive (empty Scope) does not change the licence decision, but the row says it is on the list' ((Pr 'prot4').Reason -eq '1 Candidate: disabled, no mailbox' -and (Pr 'prot4').OnDoNotDeleteList -eq 1 -and (Pr 'room2').Reason -like '8 Attention*' -and (Pr 'room2').OnDoNotDeleteList -eq 1 -and (Pr 'prot1').OnDoNotDeleteList -eq 1 -and (Pr 'prot4').FreesSeat -eq 1)
    $nl = QOn $db "SELECT COUNT(*) AS N FROM Licence_Reclaim WHERE OnDoNotDeleteList = 1 AND UserPrincipalName NOT IN ('prot1@contoso.com', 'prot2@contoso.com', 'records-team@contoso.com', 'prot4@contoso.com', 'room2@contoso.com')"
    Check 'L1 a Kind that is not one of the three is ignored: nobody else is on the list' ($nl[0].N -eq 0)

    # ------------------------------------------------------------ L2 money: headline = Certain only
    $c = QOn $db 'SELECT SkuPartNumber, Candidates, SeatsFreed, ReclaimPerYear, NotPriced, KeptSeats, NotChecked, TidyUps, CheckSeats, CheckPerYear, CheckNotPriced, AttentionSeats, NameHints FROM Licence_ReclaimCost ORDER BY SkuPartNumber'
    $f = 'SkuPartNumber', 'Candidates', 'SeatsFreed', 'ReclaimPerYear', 'NotPriced', 'KeptSeats', 'NotChecked', 'TidyUps', 'CheckSeats', 'CheckPerYear', 'CheckNotPriced', 'AttentionSeats', 'NameHints'
    Check 'L2 Licence_ReclaimCost per licence: E3 Certain 2 (720 EUR, nomb and prot4), check first 8 seats (2880), kept 6, not checked 2, tidy-up 1, attention 3, 1 name hint; E5 no Certain, 1 check-first seat (600), kept 1; the unpriced licence 1 Certain, no price; the room device licence only attention' ((Cells $c $f) -eq 'EXCHANGEENTERPRISE:1:1::1:0:0:0:0::0:0:0,Microsoft_Teams_Rooms_Pro:0:0::0:0:0:0:0::0:1:0,SPE_E3:2:2:720:0:6:2:1:8:2880:0:3:1,SPE_E5:0:0::0:1:0:0:1:600:0:0:0') (Cells $c $f)
    $eq = QOn $db "SELECT (SELECT SUM(ReclaimPerYear) FROM Licence_ReclaimCost) AS A, (SELECT SUM(YearlyValue) FROM Licence_Reclaim) AS B, (SELECT SUM(YearlyValue) FROM Licence_Reclaim WHERE Decision = '1 Certain') AS Cn, (SELECT COUNT(*) FROM Licence_Reclaim WHERE FreesSeat = 1 AND YearlyPrice IS NULL) AS NP, (SELECT SUM(CheckPerYear) FROM Licence_ReclaimCost) AS K, (SELECT SUM(CheckValue) FROM Licence_Reclaim) AS K2"
    Check 'L2 the headline equals the sum of the Certain rows only (720), not the check-first value (3480, reported apart); the unpriced Certain row is countable' ($eq[0].A -eq 720 -and $eq[0].B -eq 720 -and $eq[0].Cn -eq 720 -and $eq[0].NP -eq 1 -and $eq[0].K -eq 3480 -and $eq[0].K2 -eq 3480) (Cells $eq 'A', 'B', 'Cn', 'NP', 'K', 'K2')
    $eq = QOn $db 'SELECT COUNT(*) AS N FROM (SELECT lower(SkuId) AS S, SUM(YearlyValue) AS V, SUM(CheckValue) AS W FROM Licence_Reclaim GROUP BY lower(SkuId)) a JOIN Licence_ReclaimCost c ON lower(c.SkuId) = a.S WHERE COALESCE(a.V, -1) <> COALESCE(c.ReclaimPerYear, -1) OR COALESCE(a.W, -1) <> COALESCE(c.CheckPerYear, -1)'
    Check 'L2 the equality holds per licence, for both money columns' ($eq[0].N -eq 0)

    # ------------------------------------------------------------ L3 totals and action
    $t = QOn $db 'SELECT ReclaimNoMailbox, ReclaimOrdinary, ReclaimSharedFree, KeptSharedNeeds, KeptByPolicy, NotChecked, TidyUps, ReclaimWarning, CertainRows, CheckFirstRows, AttentionRows, ProtectedRows, OnDoNotDeleteRows, NameHintRows FROM Licence_Totals'
    $f = 'ReclaimNoMailbox', 'ReclaimOrdinary', 'ReclaimSharedFree', 'KeptSharedNeeds', 'KeptByPolicy', 'NotChecked', 'TidyUps', 'ReclaimWarning', 'CertainRows', 'CheckFirstRows', 'AttentionRows', 'ProtectedRows', 'OnDoNotDeleteRows', 'NameHintRows'
    Check 'L3 Licence_Totals counts each state (rows): 1:3 (nomb, unpriced, prot4), 2:4 (ord, both x2, polord), 3:4, 4:3, 5:1, 6:2, 7:1; no warning; Certain 3, Check first 10, Attention 4, protected 3, on the list 5, hints 1' ((Cells $t $f) -eq '3:4:4:3:1:2:1::3:10:4:3:5:1') (Cells $t $f)
    $a = QOn $db "SELECT Rule, ObjectKey, Priority, Detail, WhatToDo FROM Licence_Action WHERE Rule IN ('disabled-paid', 'disabled-check', 'resource-licence') ORDER BY Rule, ObjectKey"
    Check 'L3 disabled-paid = Certain only (E3 2, the unpriced licence 1), the action says what was checked and then to remove the licence, priority 2' ((Cells ($a | Where-Object { $_.Rule -eq 'disabled-paid' }) 'ObjectKey', 'Priority', 'Detail') -eq 'EXCHANGEENTERPRISE:2:1 disabled account with no mailbox on record still holds this paid licence,SPE_E3:2:2 disabled accounts with no mailbox on record still hold this paid licence' -and @($a | Where-Object { $_.Rule -eq 'disabled-paid' })[0].WhatToDo -like 'Checked in the data: the Exchange mailbox list has no mailbox for the account*Remove the licence*') (Cells $a 'Rule', 'ObjectKey', 'Detail')
    Check 'L3 disabled-check: lower priority (3), the money is "possible", WhatToDo starts with the check' ((Cells ($a | Where-Object { $_.Rule -eq 'disabled-check' }) 'ObjectKey', 'Priority') -eq 'SPE_E3:3,SPE_E5:3' -and @($a | Where-Object { $_.Rule -eq 'disabled-check' })[0].Detail -like '8 disabled accounts hold*possible 2,880 EUR per year after checking, not counted as saved' -and @($a | Where-Object { $_.Rule -eq 'disabled-check' })[0].WhatToDo -like 'Check first*') (Cells ($a | Where-Object { $_.Rule -eq 'disabled-check' }) 'ObjectKey', 'Priority', 'Detail')
    $ra = @($a | Where-Object { $_.Rule -eq 'resource-licence' })
    Check 'L3 resource-licence (Attention): a full suite on rooms asks to look, the meeting-room device licence is expected; no money' ($ra.Count -eq 2 -and ($ra | Where-Object { $_.ObjectKey -eq 'SPE_E3' }).WhatToDo -like '*full user licence here is worth a look*' -and ($ra | Where-Object { $_.ObjectKey -eq 'SPE_E3' }).Detail -like '3 room or equipment accounts hold*(2 enabled, 1 disabled)*normally disabled*' -and ($ra | Where-Object { $_.ObjectKey -eq 'Microsoft_Teams_Rooms_Pro' }).WhatToDo -like '*meeting-room device licence is expected*') (Cells $ra 'ObjectKey', 'WhatToDo')

    # ------------------------------------------------------------ L3b the do-not-delete list view
    $es = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $es -Sql 'DROP VIEW IF EXISTS Mgg_ObjectEntity'
        $null = Invoke-MggNonQuery -Store $es -Sql ("CREATE VIEW Mgg_ObjectEntity AS " + ((@(@($ids['prot1'], 'Legal'), @($ids['prot2'], 'Legal'), @($ids['room2'], 'Workplace'), @($ids['prot4'], 'Unmapped')) | ForEach-Object { "SELECT 'identity' AS Pack, 'User' AS ObjectType, '$($_[0])' AS ObjectKey, 'x' AS ObjectName, '$($_[1])' AS Entity, NULL AS EntityGroup, '1 Decided' AS Confidence, 'x' AS Source, 'x' AS Detail" }) -join ' UNION ALL '))
    } finally { Close-MggStore -Store $es }
    $dn = QOn $db 'SELECT * FROM Licence_DoNotDelete ORDER BY Value'
    function Dn($v) { @($dn | Where-Object { $_.Value -like $v })[0] }
    $dnId = @($dn | Where-Object { $_.Kind -eq 'ObjectId' })[0]
    Check 'L3b Licence_DoNotDelete has one row per valid row of the list (6; the unknown Kind is not a row)' ($dn.Count -eq 6) (Cells $dn 'Kind', 'Value')
    Check 'L3b Status Exists / Not found: gone@contoso.com is stale, the others exist' ((Dn 'gone@*').Status -eq 'Not found' -and (Dn 'gone@*').Signal -eq 'Account not found' -and (Dn 'prot4@*').Status -eq 'Exists' -and (Dn '*Records*').Matches -eq 1)
    Check 'L3b Expired = 1 for a review date in the past, Signal Past review date (the row still protects: state 9 above)' ((Dn 'PROT1@*').Expired -eq 1 -and (Dn 'PROT1@*').Signal -eq 'Past review date' -and (Dn 'PROT1@*').Scope -eq 'Licence')
    Check 'L3b entity changed (requested by Facilities, now Workplace): EntityChanged 1, Signal Entity changed since request' ((Dn 'room2@*').CurrentEntity -eq 'Workplace' -and (Dn 'room2@*').EntityChanged -eq 1 -and (Dn 'room2@*').Signal -eq 'Entity changed since request')
    Check 'L3b entity same (" LEGAL " against Legal: trimmed, case ignored): EntityChanged 0, Signal OK (reference, review date and activity all there)' ($dnId.EntityChanged -eq 0 -and $dnId.Signal -eq 'OK' -and $dnId.Scope -eq '*') (Cells $dn 'Kind', 'EntityChanged', 'Signal')
    Check 'L3b entity not comparable (an Unmapped entity, no entity at all, no account): EntityChanged NULL' ($null -eq (Dn 'prot4@*').EntityChanged -and $null -eq (Dn '*Records*').EntityChanged -and $null -eq (Dn 'gone@*').EntityChanged)
    Check 'L3b No review date (pattern row), DaysOnList counts from DecidedOn, Scope empty = Inactive' ((Dn '*Records*').Signal -eq 'No review date' -and (Dn '*Records*').HasReference -eq 0 -and (Dn '*Records*').HasReviewDate -eq 0 -and (Dn '*Records*').DaysOnList -gt 365 -and (Dn 'prot4@*').Scope -eq 'Inactive')
    Check 'L3b DaysInactive comes from SERVICE activity (prot4 signed in 2 days ago, but no service reports activity for 700 days): 700 days for prot4, Signal No recent use for longer than 365 days; prot1 has none, so empty' ((Dn 'prot4@*').DaysInactive -ge 699 -and (Dn 'prot4@*').Signal -eq 'No recent use for longer than 365 days' -and $null -eq (Dn 'PROT1@*').DaysInactive)
    $sm = QOn $db 'SELECT Dimension, Value, Entries FROM Licence_DoNotDeleteSummary ORDER BY Dimension, Value'
    Check 'L3b the summary: per RequestedByEntity, per CurrentEntity (unknown counted) and per Signal' ((Cells ($sm | Where-Object { $_.Dimension -eq 'Signal' }) 'Value', 'Entries') -eq 'Account not found:1,Entity changed since request:1,No recent use for longer than 365 days:1,No review date:1,OK:1,Past review date:1' -and (Cells ($sm | Where-Object { $_.Dimension -eq 'RequestedByEntity' }) 'Value', 'Entries') -eq 'Facilities:1,Finance:1,LEGAL:1,Records:1,Sales:2' -and (Cells ($sm | Where-Object { $_.Dimension -eq 'CurrentEntity' }) 'Value', 'Entries') -eq '(unknown):3,Legal:2,Workplace:1') (Cells $sm 'Dimension', 'Value', 'Entries')
    $da = QOn $db "SELECT Rule, Priority, ObjectType, ObjectKey, Detail, WhatToDo FROM Licence_ActionAll__src WHERE Rule LIKE 'protection-%' ORDER BY Rule, ObjectKey"
    Check 'L3b actions: past review date (prot1), account not found (gone), parked (the pattern row, no review date for over a year), all priority 3' ((Cells ($da | Where-Object { $_.Rule -ne 'protection-entity' }) 'Rule', 'Priority') -eq 'protection-not-found:3,protection-parked:3,protection-review:3' -and ($da | Where-Object { $_.Rule -eq 'protection-review' }).WhatToDo -like '*past its review date*') (Cells $da 'Rule', 'Priority', 'Detail')
    $ea = @($da | Where-Object { $_.Rule -eq 'protection-entity' -and $_.ObjectKey -eq $ids['room2'] })
    Check 'L3b the entity action: priority 2, filed under the account (ObjectType User, its id), the sentence names both entities; the other changed row (prot1: Finance now Legal) has its own' ($ea.Count -eq 1 -and @($da | Where-Object { $_.Rule -eq 'protection-entity' }).Count -eq 2 -and $ea[0].Priority -eq 2 -and $ea[0].ObjectType -eq 'User' -and $ea[0].ObjectKey -eq $ids['room2'] -and $ea[0].Detail -eq 'Exemption was requested by Facilities, the account now belongs to Workplace' -and $ea[0].WhatToDo -like 'Workplace should confirm*') (Cells $ea 'Rule', 'ObjectKey', 'Detail')

    # ------------------------------------------------------------ L4 seats
    $sm = QOn $db "SELECT COUNT(*) AS N, SUM(Paths) AS P FROM Licence_Seat WHERE SkuPartNumber = 'SPE_E3'"
    Check 'L4 Licence_Seat: 20 seats of SPE_E3 from 21 assignment paths' ($sm[0].N -eq 20 -and $sm[0].P -eq 21) (Cells $sm 'N', 'P')
    $b = QOn $db "SELECT Paths, HasDirectPath, GroupPaths, AccountState, ReclaimState, ReclaimDecision FROM Licence_Seat WHERE UserPrincipalName = 'both@contoso.com'"
    Check 'L4 the user with two paths is one seat, with a direct path, one group path, disabled, and the lowest reclaim state' ((Cells $b 'Paths', 'HasDirectPath', 'GroupPaths', 'AccountState', 'ReclaimState', 'ReclaimDecision') -eq '2:1:1:Disabled:2 Check first: disabled, ordinary mailbox:2 Check first') (Cells $b 'Paths', 'HasDirectPath', 'GroupPaths', 'AccountState', 'ReclaimState')
    $b = QOn $db "SELECT AccountState, ReclaimState, YearlyValue FROM Licence_Seat WHERE UserPrincipalName = 'active@contoso.com'"
    Check 'L4 an enabled ordinary account: state Enabled, no reclaim state, priced' ((Cells $b 'AccountState', 'ReclaimState', 'YearlyValue') -eq 'Enabled::360')
    $b = QOn $db "SELECT (SELECT SUM(YearlyValue) FROM Licence_Seat WHERE SkuPartNumber = 'SPE_E3') AS S, (SELECT ConsumedPerYear FROM Licence_Cost WHERE SkuPartNumber = 'SPE_E3') AS C, (SELECT SUM(YearlyValue) FROM Licence_Seat WHERE SkuPartNumber = 'EXCHANGEENTERPRISE') AS U"
    Check 'L4 sum of seat YearlyValue (20 x 360) equals Licence_Cost.ConsumedPerYear (consumed 20); the unpriced seat adds NULL, not 0' ($b[0].S -eq 7200 -and $b[0].C -eq 7200 -and $null -eq $b[0].U) (Cells $b 'S', 'C', 'U')

    # ------------------------------------------------------------ L5 the setting
    Csv $db 'LicenceSetting' "Setting,Value`r`nSharedMailboxGB,5`r`n"
    $null = Install $db
    $d = QOn $db "SELECT UserPrincipalName, Reason FROM Licence_Reclaim WHERE UserPrincipalName IN ('small@contoso.com', 'edge@contoso.com', 'viausage@contoso.com') ORDER BY 1"
    Check 'L5 SharedMailboxGB = 5 (a setting, default 50): the 10, 50 and 20 GB mailboxes now need the licence' ((@($d | Where-Object { $_.Reason -like '4 Kept*' }).Count -eq 3)) (Cells $d 'UserPrincipalName', 'Reason')
    $d = QOn $db "SELECT Value, Source, DefaultValue FROM Licence_Setting WHERE Setting = 'SharedMailboxGB'"
    Check 'L5 the setting row says 5, from the setup table, default 50' ((Cells $d 'Value', 'Source', 'DefaultValue') -eq '5:Setup table:50')

    # ------------------------------------------------------------ L5b text settings: ProtectNamePatterns, NameHintWords
    $db4 = Join-Path $tmp 'text\mgg.db'; New-Store $db4 $true
    Csv $db4 'LicencePrice' $price
    Csv $db4 'LicenceSetting' "Setting,Value`r`nProtectNamePatterns,*nomb*;ord@contoso.com`r`nNameHintWords,edge`r`n"
    $null = Install $db4
    $d = QOn $db4 "SELECT UserPrincipalName, Reason, NameHint, StateDetail FROM Licence_Reclaim WHERE UserPrincipalName IN ('nomb@contoso.com', 'ord@contoso.com', 'edge@contoso.com', 'finance-archive@contoso.com')"
    function T($k) { @($d | Where-Object { $_.UserPrincipalName -eq "$k@contoso.com" })[0] }
    Check 'L5b the setting ProtectNamePatterns protects by name pattern (nomb), and a value with no wildcard matches the whole name (ord@contoso.com)' ((T 'nomb').Reason -like '9 Kept*' -and (T 'nomb').StateDetail -like '*Setting ProtectNamePatterns*' -and (T 'ord').Reason -like '9 Kept*') (Cells $d 'UserPrincipalName', 'Reason')
    Check 'L5b the setting NameHintWords replaces the default list: edge is flagged, finance-archive is not' ((T 'edge').NameHint -eq 'edge' -and $null -eq (T 'finance-archive').NameHint)
    $tx = QOn $db4 'SELECT Setting, Value, Source FROM Licence_TextSetting ORDER BY Setting'
    Check 'L5b Licence_TextSetting shows the values and their source' ((Cells $tx 'Setting', 'Source') -eq 'DeviceLicenceWords:Default,NameHintWords:Setup table,ProtectNamePatterns:Setup table')
    $db5 = Join-Path $tmp 'defaults\mgg.db'; New-Store $db5 $true; Csv $db5 'LicencePrice' $price; $null = Install $db5
    $tx = QOn $db5 'SELECT Setting, Value FROM Licence_TextSetting ORDER BY Setting'
    $pp = QOn $db5 "SELECT COUNT(*) AS N FROM Licence_Reclaim WHERE Reason LIKE '9 %'"
    Check 'L5b defaults: ProtectNamePatterns is empty (nothing is protected by name), NameHintWords is the six words' ((Cells $tx 'Setting', 'Value') -eq 'DeviceLicenceWords:room;mtr,NameHintWords:archive;legal;audit;finance;donor;records,ProtectNamePatterns:' -and $pp[0].N -eq 0) (Cells $tx 'Setting', 'Value')

    # ------------------------------------------------------------ L6 a silent Exchange source is a warning, never a saving
    $db2 = Join-Path $tmp 'silent\mgg.db'; New-Store $db2 $false
    Csv $db2 'LicencePrice' $price; Csv $db2 'LicenceKeep' $keep; Csv $db2 'DoNotDelete' $dnd
    $null = Install $db2
    $d = QOn $db2 "SELECT Reason, Decision, FreesSeat, YearlyValue, CheckValue, StateDetail, WhatBreaks FROM Licence_Reclaim WHERE Reason NOT LIKE '7 %'"
    Check 'L6 no Exchange feed rows: everything that would be Certain is "6 Not checked" and Check first (apart from the policy and do-not-delete rows); none frees a seat or carries a saving' (@($d | Where-Object { $_.Reason -notlike '6 *' -and $_.Reason -ne '5 Kept by policy' -and $_.Reason -notlike '9 *' }).Count -eq 0 -and @($d | Where-Object { $_.Reason -like '6 *' -and $_.Decision -ne '2 Check first' }).Count -eq 0 -and @($d | Where-Object { $_.FreesSeat -eq 1 -or $null -ne $_.YearlyValue }).Count -eq 0 -and @($d | Where-Object { $_.Reason -like '6 *' })[0].StateDetail -like '*landed no mailboxes*' -and @($d | Where-Object { $_.Reason -like '6 *' })[0].WhatBreaks -like '*mailboxes are not collected*') (Cells $d 'Reason')
    $t = QOn $db2 'SELECT ReclaimWarning, ExchangeMailboxRows, CertainRows, CheckFirstRows, AttentionRows FROM Licence_Totals'
    $c = QOn $db2 'SELECT SUM(ReclaimPerYear) AS S, SUM(SeatsFreed) AS F, SUM(CheckSeats) AS K, SUM(CheckPerYear) AS KV FROM Licence_ReclaimCost'
    Check 'L6 the totals say "mailboxes are not collected", the headline is 0 (no money, no seats), the possible value moves to Check first, no Attention row (the type is unknown)' ($t[0].ReclaimWarning -like 'Mailboxes are not collected*landed no mailboxes*' -and $t[0].ExchangeMailboxRows -eq 0 -and $t[0].CertainRows -eq 0 -and $t[0].CheckFirstRows -gt 0 -and $t[0].AttentionRows -eq 0 -and $null -eq $c[0].S -and $c[0].F -eq 0 -and $c[0].K -gt 0 -and $c[0].KV -gt 0) (Cells $t 'ReclaimWarning')
    $mt = QOn $db2 "SELECT MailboxType, Decision, Reason FROM Licence_Reclaim WHERE Reason NOT LIKE '7 %'"
    $rt = QOn $db2 "SELECT Sentence, Note, State FROM Licence_Status WHERE Topic = 'reclaim'"
    Check 'L6b mailbox data not collected: every row of the reclaim view that is judged on the mailbox carries the reason where the mailbox type would be, no row is "1 Certain", and the reclaim topic of Licence_Status says so' (@($mt | Where-Object { $_.Reason -like '6 *' -and $_.MailboxType -ne 'mailbox data not collected' }).Count -eq 0 -and @($mt | Where-Object { $_.Reason -like '6 *' }).Count -gt 0 -and @($mt | Where-Object { $_.Decision -eq '1 Certain' }).Count -eq 0 -and $rt[0].Sentence -like '*; mailbox data not collected, so no seat is counted as certain*') (($mt | ForEach-Object { "$($_.MailboxType)|$($_.Decision)" }) -join ';') + ' / ' + $rt[0].Sentence
    Check 'L6c with mailboxes landed the reason is never shown, and the reclaim topic says so only when they are not collected' ((QOn $db "SELECT COUNT(*) AS N FROM Licence_Reclaim WHERE MailboxType = 'mailbox data not collected'")[0].N -eq 0 -and (QOn $db "SELECT Sentence FROM Licence_Status WHERE Topic = 'reclaim'")[0].Sentence -notlike '*mailbox data not collected*') ((QOn $db "SELECT Sentence FROM Licence_Status WHERE Topic = 'reclaim'")[0].Sentence + ' n=' + (QOn $db "SELECT COUNT(*) AS N FROM Licence_Reclaim WHERE MailboxType = 'mailbox data not collected'")[0].N)
    Check 'L6d the reclaim topic carries the engine text "Signals, not proof." and the caveat on retention holds as its Note, so that no front end types them' ($rt[0].Note -like 'Signals, not proof. Retention policy holds are not collected*' -and (QOn $db "SELECT Note FROM Licence_Status WHERE Topic = 'reclaim'")[0].Note -like 'Signals, not proof.*')
    $db3 = Join-Path $tmp 'nostats\mgg.db'; New-Store $db3 $true $false
    $null = Install $db3
    $d = QOn $db3 "SELECT Reason FROM Licence_Reclaim WHERE UserPrincipalName IN ('small@contoso.com', 'viausage@contoso.com', 'edge@contoso.com')"
    $t = QOn $db3 'SELECT ReclaimWarning FROM Licence_Totals'
    Check 'L6 mailboxes landed but no size source: shared mailboxes are "not checked", with a warning' (@($d | Where-Object { $_.Reason -notlike '6 *' }).Count -eq 0 -and $t[0].ReclaimWarning -like 'Neither exo-mailbox-statistics*') (Cells $d 'Reason')

    # ------------------------------------------------------------ L7 pack freshness (engine view)
    $f = QOn $db "SELECT Pack, Feed, State, Tables FROM Mgg_PackFreshness WHERE Pack = 'licences' ORDER BY Feed"
    Check 'L7 Mgg_PackFreshness: licences reads graph-report-active-users, graph-report-teams-user-activity, graph-licenses, graph-user-licenses, graph-licensing-groups, graph-users, graph-user-signin-activity, graph-subscriptions, exo-mailboxes, exo-mailbox-statistics, graph-report-mailbox-usage; all fresh, derived from the landing tables' ((Cells $f 'Feed', 'State') -eq 'exo-mailbox-statistics:Fresh,exo-mailboxes:Fresh,graph-licenses:Fresh,graph-licensing-groups:Fresh,graph-report-active-users:Fresh,graph-report-mailbox-usage:Fresh,graph-report-teams-user-activity:Fresh,graph-subscriptions:Fresh,graph-user-licenses:Fresh,graph-user-signin-activity:Fresh,graph-users:Fresh') (Cells $f 'Feed', 'State')
    $f = QOn $db2 "SELECT Feed, State FROM Mgg_PackFreshness WHERE Pack = 'licences' AND Feed = 'exo-mailboxes'"
    Check 'L7 a feed that has never loaded is "Never", with no time' ((Cells $f 'Feed', 'State') -eq 'exo-mailboxes:Never')
    $s = Open-MggStore -Path $db2 -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s -Sql "UPDATE KeptResult SET Landing = Landing || ',nobody_fills_me' WHERE Report = 'licences'" } finally { Close-MggStore -Store $s }
    $f = QOn $db2 "SELECT Feed, State, Tables FROM Mgg_PackFreshness WHERE Pack = 'licences' AND Feed IS NULL"
    Check 'L7 a landing table that no registered feed fills shows as "No feed"' ($f.Count -eq 1 -and $f[0].State -eq 'No feed' -and $f[0].Tables -eq 'nobody_fills_me')
    # ------------------------------------------------------------ Z  evidence: a decision is never Certain on old or missing mailbox data
    # fresh (the store $db of L1): the disabled account with no mailbox is Certain. A copy whose mailbox feeds are 100 days older than the rest (old), and a copy whose mailbox feed has no complete load (none).
    $zOld = Join-Path $tmp 'zold\mgg.db'; $zNone = Join-Path $tmp 'znone\mgg.db'
    foreach ($z in $zOld, $zNone) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $z) }
    Copy-Item -LiteralPath $db -Destination $zOld -Force; Copy-Item -LiteralPath $db -Destination $zNone -Force
    $s0 = Open-MggStore -Path $zOld -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days') WHERE Feed IN ('exo-mailboxes', 'exo-mailbox-statistics', 'graph-report-mailbox-usage')" } finally { Close-MggStore -Store $s0 }
    $s0 = Open-MggStore -Path $zNone -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET Status = 'Failed' WHERE Feed = 'exo-mailboxes'" } finally { Close-MggStore -Store $s0 }
    $null = Install $zOld; $null = Install $zNone
    function Row1($path, $k) { (QOn $path "SELECT Reason, Decision, StateDetail, FreesSeat, YearlyValue FROM Licence_Reclaim WHERE UserPrincipalName = '$k@contoso.com' AND Reason NOT LIKE '7 %' ORDER BY Decision LIMIT 1")[0] }
    $fresh = Row1 $db 'nomb'; $old = Row1 $zOld 'nomb'; $none = Row1 $zNone 'nomb'
    Check 'Z1 fresh mailbox data: the disabled account with no mailbox is 1 Certain, it frees a seat and carries a value (the baseline)' ($fresh.Decision -ceq '1 Certain' -and [int]$fresh.FreesSeat -eq 1 -and $null -ne $fresh.YearlyValue)
    Check 'Z2 mailbox data 100 days old: the same row is 2 Check first, frees no seat, carries no saving, and says "Mailbox data is old (as of <date>)"' ($old.Decision -ceq '2 Check first' -and [int]$old.FreesSeat -eq 0 -and $null -eq $old.YearlyValue -and $old.StateDetail -match '^Mailbox data is old \(as of \d{4}-\d\d-\d\d\)') ($old | ConvertTo-Json -Compress)
    Check 'Z3 mailbox data not collected (the mailbox feed has no complete load): 2 Check first and "Mailbox data not collected"' ($none.Decision -ceq '2 Check first' -and [int]$none.FreesSeat -eq 0 -and $none.StateDetail -like 'Mailbox data not collected*') ($none | ConvertTo-Json -Compress)
    Check 'Z4 the findings follow: disabled-paid (Certain only) has the account on fresh data and not on old or missing data' ((QOn $db "SELECT COUNT(*) AS N FROM Licence_Action WHERE Rule = 'disabled-paid'")[0].N -ge 1 -and (QOn $zOld "SELECT COUNT(*) AS N FROM Licence_Action WHERE Rule = 'disabled-paid'")[0].N -eq 0 -and (QOn $zNone "SELECT COUNT(*) AS N FROM Licence_Action WHERE Rule = 'disabled-paid'")[0].N -eq 0)
    # a row that is certain without any mailbox fact stays as it is: the tidy-up (a group repeats the direct assignment), the kept-by-policy and the do-not-delete rows
    function Keep3($path) { Cells (QOn $path "SELECT Reason, Decision, COUNT(*) AS N FROM Licence_Reclaim WHERE Reason LIKE '7 %' OR Reason LIKE '9 %' GROUP BY Reason, Decision ORDER BY Reason") 'Reason', 'Decision', 'N' }
    Check 'Z5 control: the tidy-up and do-not-delete rows are the same on fresh, old and missing mailbox data (they rest on no mailbox fact; the kept-by-shared-mailbox-policy row does, and is not asserted here)' ((Keep3 $db).Length -gt 20 -and (QOn $zOld "SELECT COUNT(*) AS N FROM Licence_Reclaim WHERE Reason LIKE '5 %'")[0].N -eq 1 -and (Keep3 $db) -ceq (Keep3 $zOld) -and (Keep3 $db) -ceq (Keep3 $zNone)) "$(Keep3 $db) | $(Keep3 $zOld) | $(Keep3 $zNone)"
    Check 'Z6 control: an ordinary mailbox row (already Check first) says the data is old and is not changed otherwise' ((Row1 $zOld 'ord').Reason -ceq (Row1 $db 'ord').Reason -and (Row1 $zOld 'ord').StateDetail -like '*mailbox data is old (as of *' -and (Row1 $db 'ord').StateDetail -notlike '*is old*')
    $ev = Cells (QOn $zOld "SELECT Feed, State FROM Licence_EvidenceState ORDER BY Feed") 'Feed', 'State'
    Check 'Z7 Licence_EvidenceState gives each evidence feed its state: the three mailbox feeds Old; the sign-in data, the two usage reports of the services and the subscriptions Current' ($ev -ceq 'exo-mailbox-statistics:Old,exo-mailboxes:Old,graph-report-active-users:Current,graph-report-mailbox-usage:Old,graph-report-teams-user-activity:Current,graph-subscriptions:Current,graph-user-signin-activity:Current') $ev
}
finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
Write-Host ("`n{0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail