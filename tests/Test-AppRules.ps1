<#
.SYNOPSIS  Tests of the rules of the apps report (reports\apps\views.sql) that separate the few from the many: tier (mapping and default), application type, credential rules, combined rules and what they replace, the expected list, coverage, and the empty-feeds store.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\AppsFixture.ps1, reports\apps\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
One fixture store is installed once; each scenario copies it, changes landing rows or setup tables with SQL or CSV, rebuilds the kept results and reads the views. Plain pwsh, no Pester. Exit code = number of failed checks.
Without the driver: one SKIPPED line, exit 0. Invented contoso data; nothing touches a tenant.
Fixture (tests\AppsFixture.ps1): Payroll = Tier 0 (Global Administrator, Mail.ReadWrite), unused 200 days, one secret, two owners; Portal = Tier 1 (User.Read.All), used, secrets and certificates, one owner;
Reports = no permissions, unused, a disabled owner; Legacy = no service principal, no owner; Fabrikam = other tenant, Tier 1 application permission, publisher not verified.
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
. (Join-Path $PSScriptRoot 'AppsFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-apprules-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report apps 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Refresh([string]$Db) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Force) } finally { Close-MggStore -Store $s } }
function Mod([string]$Db, [string[]]$Sql) {
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s }
    Refresh $Db
}
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }
}
# a copy of the installed base store: each scenario starts from it
function Scenario([string]$Name) { $db = Join-Path $tmp "$Name\mgg.db"; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $db); Copy-Item $script:base $db; $db }
# a copy of one landing row with some columns replaced (override = column -> SQL literal)
function Dup([string]$Db, [string]$Table, [string]$Where, [hashtable]$Set) {
    $cols = @((Q $Db "SELECT name FROM pragma_table_info('$Table') WHERE name <> '_RowId' ORDER BY cid") | ForEach-Object { $_.name })
    $sel = ($cols | ForEach-Object { if ($Set.ContainsKey($_)) { $Set[$_] } else { "[$_]" } }) -join ', '
    "INSERT INTO $Table ($(($cols | ForEach-Object { "[$_]" }) -join ', ')) SELECT $sel FROM $Table WHERE $Where"
}
function Rules($rows, [string]$name) { (@($rows | Where-Object { $_.ObjectName -eq $name } | ForEach-Object { $_.Rule } | Sort-Object) -join ',') }
function Row($rows, [string]$rule, [string]$name) { @($rows | Where-Object { $_.Rule -eq $rule -and $_.ObjectName -eq $name })[0] }
$Hdr = 'Resource,Permission,Class,Tier,WhatItAllows,Kind'
$hdrAcc = "Rule,Enabled,Priority"
$payApp = Fx-Id 'a0' 2; $payAppId = Fx-Id 'a1' 2; $paySp = Fx-Id 's0' 2
$porApp = Fx-Id 'a0' 1; $porAppId = Fx-Id 'a1' 1; $porSp = Fx-Id 's0' 1
$repApp = Fx-Id 'a0' 4; $repAppId = Fx-Id 'a1' 4; $repSp = Fx-Id 's0' 3
$fabSp = Fx-Id 's0' 6
$rMail = '11111111-0000-0000-0000-00000000000a'

try {
    $script:base = Join-Path $tmp 'base\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:base)
    New-AppsFixture -Path $script:base -Loads 2 -DriverPath $DriverPath
    $r = Install $script:base
    Check 'S0 the fixture installs, every view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    $db = $script:base

    # ================================================================ 1  tier: default pattern, mapping, unresolved
    $p = @{}; foreach ($x in (Q $db 'SELECT * FROM App_Permission')) { $p["$($x.ClientName)|$($x.Permission)|$($x.GrantKind)"] = $x }
    Check 'T1 default tier by name pattern, source Default: Mail.ReadWrite (application) Tier 0, User.Read.All Tier 1, delegated Mail.Read with admin consent Tier 2, WhatItAllows empty' ($p['Contoso Payroll|Mail.ReadWrite|Application'].Tier -eq 'Tier 0' -and $p['Contoso Payroll|Mail.ReadWrite|Application'].TierSource -eq 'Default' -and $p['Contoso Portal|User.Read.All|Application'].Tier -eq 'Tier 1' -and $p['Fabrikam CRM|Mail.Read|Delegated'].Tier -eq 'Tier 2' -and $null -eq $p['Contoso Payroll|Mail.ReadWrite|Application'].WhatItAllows)
    $dr = @{}; foreach ($x in (Q $db 'SELECT * FROM App_DirectoryRole')) { $dr[$x.RoleName] = $x }
    Check 'T2 directory role default: privileged at scope / is Tier 0, an unprivileged role Tier 2, source Default' ($dr['Global Administrator'].Tier -eq 'Tier 0' -and $dr['Global Administrator'].TierSource -eq 'Default' -and $dr['Reports Reader'].Tier -eq 'Tier 2')
    $m = Scenario 'mapping'
    Csv $m 'PermissionClass' "$Hdr`r`nMicrosoft Graph,Mail.ReadWrite,,Tier 2,Read and change mail of one named group only,Application`r`nMicrosoft Graph,Mail.Read,,Tier 1,Read what the user can read,Delegated`r`nMicrosoft Graph,User.Read,High,,,Delegated`r`nDirectory role,Reports Reader,,Tier 0,Reads reports and more than it should,`r`n"
    $pm = @{}; foreach ($x in (Q $m 'SELECT * FROM App_Permission')) { $pm["$($x.ClientName)|$($x.Permission)|$($x.GrantKind)"] = $x }
    Check 'T3 a mapping row wins: Mail.ReadWrite is Tier 2 from Mapping with its sentence; Class (Standard by default) is untouched' ($pm['Contoso Payroll|Mail.ReadWrite|Application'].Tier -eq 'Tier 2' -and $pm['Contoso Payroll|Mail.ReadWrite|Application'].TierSource -eq 'Mapping' -and $pm['Contoso Payroll|Mail.ReadWrite|Application'].WhatItAllows -eq 'Read and change mail of one named group only' -and $pm['Contoso Payroll|Mail.ReadWrite|Application'].Class -eq 'Standard')
    Check 'T4 Kind: a Delegated row does not touch the application permission of the same name, and applies to the delegated one' ($pm['Fabrikam CRM|Mail.Read|Delegated'].Tier -eq 'Tier 1' -and $pm['Fabrikam CRM|Mail.Read|Delegated'].TierSource -eq 'Mapping')
    Check 'T5 a Class of High without a Tier does not change the tier: delegated User.Read is Class High, Tier 2 by Default' ($pm['Contoso Payroll|User.Read|Delegated'].Class -eq 'High' -and $pm['Contoso Payroll|User.Read|Delegated'].Tier -eq 'Tier 2' -and $pm['Contoso Payroll|User.Read|Delegated'].TierSource -eq 'Default')
    $drm = @{}; foreach ($x in (Q $m 'SELECT * FROM App_DirectoryRole')) { $drm[$x.RoleName] = $x }
    Check 'T6 a directory role can be given a tier in the same file' ($drm['Reports Reader'].Tier -eq 'Tier 0' -and $drm['Reports Reader'].TierSource -eq 'Mapping' -and $drm['Reports Reader'].WhatItAllows -match 'Reads reports')
    $at = @{}; foreach ($x in (Q $m 'SELECT * FROM App_Tier')) { $at[$x.Name] = $x }
    Check 'T7 App_Tier follows the mapping: Portal becomes Tier 0 through its Reports Reader role, with that role as worst item and its sentence' ($at['Contoso Portal'].Tier -eq 'Tier 0' -and $at['Contoso Portal'].WorstItem -eq 'Directory role Reports Reader' -and $at['Contoso Portal'].WorstWhatItAllows -match 'Reads reports' -and $at['Contoso Portal'].DirectoryRoleTier0 -eq 1)
    $u = Scenario 'unresolved'
    Mod $u @('DELETE FROM Entra_ServicePrincipalAppRole', "DELETE FROM Entra_DirectoryRoleAssignment WHERE PrincipalId = '$porSp'")
    $pu = @{}; foreach ($x in (Q $u 'SELECT * FROM App_Permission WHERE GrantKind = ''Application''')) { $pu["$($x.ClientName)"] = $x }
    $au = @{}; foreach ($x in (Q $u 'SELECT * FROM App_Tier')) { $au[$x.Name] = $x }
    Check 'T8 permission names not known: Unresolved (never Tier 2 or clean); Portal holds only that, so its tier is Unresolved; Payroll still Tier 0 through its role' ($pu['Contoso Portal'].Tier -eq 'Unresolved' -and $au['Contoso Portal'].Tier -eq 'Unresolved' -and $au['Contoso Portal'].UnresolvedCount -eq 1 -and $au['Contoso Payroll'].Tier -eq 'Tier 0')
    $a0 = @{}; foreach ($x in (Q $db 'SELECT * FROM App_Tier')) { $a0[$x.Name] = $x }
    Check 'T9 App_Tier rows: this tenant and other tenant service principals only (no Microsoft first-party, no unknown), one each; split application/delegated/role; Fabrikam Tier 1 with two Tier 2 delegated items' ($a0.Count -eq 8 -and $a0['Contoso Payroll'].Tier -eq 'Tier 0' -and $a0['Contoso Payroll'].Tier0Count -eq 2 -and $a0['Contoso Payroll'].ApplicationTier0 -eq 1 -and $a0['Contoso Payroll'].DirectoryRoleTier0 -eq 1 -and $a0['Contoso Portal'].Tier -eq 'Tier 1' -and $a0['Fabrikam CRM'].Tier -eq 'Tier 1' -and $a0['Fabrikam CRM'].ApplicationTier1 -eq 1 -and $a0['Fabrikam CRM'].Tier2Count -eq 2 -and $a0['Contoso Reports'].Tier -eq 'None')
    Check 'T9 Payroll''s worst item is the directory role (a role comes before an application permission at the same tier)' ($a0['Contoso Payroll'].WorstItem -eq 'Directory role Global Administrator' -and $a0['Contoso Payroll'].WorstApplicationItem -eq 'Application permission Mail.ReadWrite on Microsoft Graph')

    # ================================================================ 2  application type
    $iv = @{}; foreach ($x in (Q $db 'SELECT DisplayName, AppType FROM App_Inventory')) { $iv[$x.DisplayName] = $x.AppType }
    Check 'Y1 AppType: registered here is Application, the managed identity Managed identity, a vendor Enterprise app (other tenant)' ($iv['Contoso Portal'] -eq 'Application' -and $iv['Contoso Legacy Tool'] -eq 'Application' -and $iv['func-contoso-mi'] -eq 'Managed identity' -and $iv['Fabrikam CRM'] -eq 'Enterprise app (other tenant)')
    $ms = Scenario 'msapp'
    Csv $ms 'MicrosoftTenant' "TenantId,Name`r`nf8cdef31-a31e-4b4a-93e4-5f571e91255a,Microsoft Services`r`n"
    Check 'Y2 AppType: an app of a tenant on the Microsoft list is Microsoft app' ((Q $ms "SELECT AppType FROM App_Inventory WHERE DisplayName = 'Microsoft Graph'")[0].AppType -eq 'Microsoft app')
    Check 'Y3 AppType never says Agent (nothing landed tells an agent identity apart): the values in use are a closed list' (@((Q $db 'SELECT DISTINCT AppType FROM App_Inventory') | Where-Object { $_.AppType -notin 'Application', 'Managed identity', 'Microsoft app', 'Legacy', 'Social identity provider', 'Enterprise app (other tenant)', 'Unknown' }).Count -eq 0)

    # ================================================================ 3  the base findings, one finding per object and rule
    $ac = Q $db 'SELECT * FROM App_Action'
    Check 'R0 base store: Payroll is HIGHUNUSED (replaces HIGHPRIV and UNUSED) and SECRETONHIGH priority 1 (Tier 0); Portal SOLEOWNERHIGH and SECRETONHIGH priority 2; no HIGHPRIV left at all' ((Rules $ac 'Contoso Payroll') -eq 'CREDEXPIRING,HIGHUNUSED,SECRETONHIGH' -and (Row $ac 'SECRETONHIGH' 'Contoso Payroll').Priority -eq 1 -and (Row $ac 'SECRETONHIGH' 'Contoso Portal').Priority -eq 2 -and (Rules $ac 'Contoso Portal') -match 'SOLEOWNERHIGH' -and @($ac | Where-Object { $_.Rule -eq 'HIGHPRIV' }).Count -eq 0) ((Rules $ac 'Contoso Payroll'))
    Check 'R0 the contract columns are unchanged and a combined finding carries the tier, the worst item and what to do' ((((Q $db "SELECT name FROM pragma_table_info('App_Action') ORDER BY cid") | ForEach-Object { $_.name }) -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle' -and (Row $ac 'HIGHUNUSED' 'Contoso Payroll').Detail -match '^Tier 0 \(Directory role Global Administrator\).*200 days' -and (Row $ac 'HIGHUNUSED' 'Contoso Payroll').WhatToDo)
    Check 'R0 a combined rule does not fire on the many: Mobile, Legacy, the managed identity have no combined finding; at most 5 of the 9 inventory rows have one' (@($ac | Where-Object { $_.Rule -in 'HIGHNOOWNER', 'HIGHUNUSED', 'SOLEOWNERHIGH', 'UNUSEDLIVECRED', 'THIRDPARTYHIGH', 'GRANTNOTREQUESTED', 'SECRETONHIGH' } | ForEach-Object { $_.ObjectName } | Sort-Object -Unique).Count -le 5)

    # ================================================================ 4  the combined rules, one scenario with several changes (different objects)
    $c = Scenario 'combo'
    $verified = "UPDATE Entra_ServicePrincipal SET VerifiedPublisherName = 'Fabrikam Inc' WHERE Id = '$fabSp'"
    Mod $c @("DELETE FROM Entra_ApplicationOwner WHERE ApplicationId = '$payApp'",
             (Dup $c 'Entra_ApplicationPassword' "ApplicationId = '$payApp'" @{ ApplicationId = "'$repApp'"; AppId = "'$repAppId'"; KeyId = "'k0000000-0000-0000-0000-0000000000r1'" }),
             "UPDATE Entra_ApplicationPassword SET EndDateTime = '2100-01-01T00:00:00Z' WHERE DisplayName = 'portal-old'",
             "DELETE FROM Entra_ApplicationPermission WHERE ApplicationId = '$payApp' AND PermissionId = '$rMail'",
             $verified)
    $cx = Q $c 'SELECT * FROM App_Action'
    Check 'C1 HIGHNOOWNER: Payroll is Tier 0 and its owners are gone (priority 1); it replaces NOOWNER for the same app: Payroll has no NOOWNER and no HIGHPRIV' ((Row $cx 'HIGHNOOWNER' 'Contoso Payroll').Priority -eq 1 -and (Row $cx 'HIGHNOOWNER' 'Contoso Payroll').Detail -match 'it has no owner' -and @($cx | Where-Object { $_.ObjectName -eq 'Contoso Payroll' -and $_.Rule -in 'NOOWNER', 'OWNERSDISABLED', 'HIGHPRIV' }).Count -eq 0)
    Check 'C1 NOOWNER itself still fires where the app is not Tier 0/1 (Legacy), and OWNERSDISABLED on Reports (no tier)' ((Rules $cx 'Contoso Legacy Tool') -eq 'NOOWNER' -and (Rules $cx 'Contoso Reports') -match 'OWNERSDISABLED')
    Check 'C2 UNUSEDLIVECRED: Reports is unused and now has a valid credential (priority 2); it replaces UNUSED for Reports; the managed identity (no credential) keeps UNUSED' ((Row $cx 'UNUSEDLIVECRED' 'Contoso Reports').Priority -eq 2 -and @($cx | Where-Object { $_.ObjectName -eq 'Contoso Reports' -and $_.Rule -eq 'UNUSED' }).Count -eq 0 -and (Rules $cx 'func-contoso-mi') -eq 'UNUSED')
    Check 'C3 CREDNOEND: a credential ending in the year 2100 is reported (10 years default) and replaces LONGLIVED for the same holder' ((Row $cx 'CREDNOEND' 'Contoso Portal').Priority -eq 2 -and @($cx | Where-Object { $_.ObjectName -eq 'Contoso Portal' -and $_.Rule -eq 'LONGLIVED' }).Count -eq 0)
    Check 'C4 GRANTNOTREQUESTED: Payroll holds Mail.ReadWrite that the registration no longer requests (priority 3); the base store has none (every grant is requested)' ((Row $cx 'GRANTNOTREQUESTED' 'Contoso Payroll').Priority -eq 3 -and (Row $cx 'GRANTNOTREQUESTED' 'Contoso Payroll').Detail -match 'Mail\.ReadWrite on Microsoft Graph' -and @($ac | Where-Object { $_.Rule -eq 'GRANTNOTREQUESTED' }).Count -eq 0)
    Check 'C5 THIRDPARTYHIGH: the only rule outside this tenant; Fabrikam''s detail says the publisher is verified after the change, not verified before' ((Row $ac 'THIRDPARTYHIGH' 'Fabrikam CRM').Priority -eq 1 -and (Row $ac 'THIRDPARTYHIGH' 'Fabrikam CRM').Detail -match 'publisher is not verified' -and (Row $cx 'THIRDPARTYHIGH' 'Fabrikam CRM').Detail -match 'publisher is verified: Fabrikam Inc' -and @($ac | Where-Object { $_.ObjectName -like 'Adatum*' -or $_.ObjectName -eq 'Microsoft Graph' }).Count -eq 0)
    Check 'C6 SOLEOWNERHIGH: Portal has exactly one owner and is Tier 1 (priority 2), Payroll with two owners does not (base store); it replaces HIGHPRIV' ((Row $ac 'SOLEOWNERHIGH' 'Contoso Portal').Priority -eq 2 -and @($ac | Where-Object { $_.Rule -eq 'SOLEOWNERHIGH' -and $_.ObjectName -eq 'Contoso Payroll' }).Count -eq 0)
    $cr = @{}; foreach ($x in (Q $db 'SELECT * FROM App_Credential')) { $cr[$x.CredentialName] = $x }
    Check 'C7 App_Credential: an expired secret next to valid ones is tidy-up (OtherValidCredential 1); the only credential of Payroll has none (0); NoEnd and NoEndOrFarFuture are 0 for ordinary dates' ($cr['portal-dead'].Expired -eq 1 -and $cr['portal-dead'].OtherValidCredential -eq 1 -and $cr['payroll'].OtherValidCredential -eq 0 -and $cr['portal-prod'].NoEnd -eq 0 -and $cr['portal-prod'].NoEndOrFarFuture -eq 0 -and $cr['portal-prod'].HolderValidCredentials -eq 3)
    Check 'C7 CREDEXPIREDTIDY: Portal has an expired credential next to valid ones (priority 3), and is not CREDEXPIRED' ((Row $ac 'CREDEXPIREDTIDY' 'Contoso Portal').Priority -eq 3 -and @($ac | Where-Object { $_.Rule -eq 'CREDEXPIRED' }).Count -eq 0)
    $e = Scenario 'noend'
    Mod $e @("UPDATE Entra_ApplicationPassword SET EndDateTime = NULL WHERE DisplayName = 'payroll'")
    $ex = Q $e 'SELECT * FROM App_Action'
    Check 'C8 a credential with no end date is CREDNOEND (priority 2), counted valid (so SECRETONHIGH still holds) and not CREDEXPIRING' ((Rules $ex 'Contoso Payroll') -match 'CREDNOEND' -and (Rules $ex 'Contoso Payroll') -match 'SECRETONHIGH' -and (Rules $ex 'Contoso Payroll') -notmatch 'CREDEXPIRING' -and (Q $e "SELECT NoEnd AS N FROM App_Credential WHERE CredentialName = 'payroll'")[0].N -eq 1)
    Csv $c 'AppSetting' "Setting,Value`r`nFarFutureYears,100`r`n"
    Check 'C9 FarFutureYears is a setting: 100 years makes the year 2100 ordinary again, and LONGLIVED is back' (@((Q $c 'SELECT * FROM App_Action') | Where-Object { $_.Rule -eq 'CREDNOEND' }).Count -eq 0 -and (Q $c 'SELECT * FROM App_Setting')[0].FarFutureYears -eq 100 -and (Rules (Q $c 'SELECT * FROM App_Action') 'Contoso Portal') -match 'LONGLIVED')
    Csv $c 'AppSetting' "Setting,Value`r`n"
    $o = Scenario 'ownerstate'
    Mod $o @("UPDATE Entra_ApplicationOwner SET AccountEnabled = 0 WHERE ApplicationId = '$porApp'")
    $ox = Q $o 'SELECT * FROM App_Action'
    Check 'C10 every owner disabled on a Tier 1 app: HIGHNOOWNER says so, and SOLEOWNERHIGH does not also fire' ((Row $ox 'HIGHNOOWNER' 'Contoso Portal').Detail -match 'disabled' -and @($ox | Where-Object { $_.Rule -eq 'SOLEOWNERHIGH' }).Count -eq 0)
    Mod $o @("DELETE FROM Entra_ApplicationOwnerVisit WHERE ApplicationId = '$porApp'", "DELETE FROM Entra_ApplicationOwner WHERE ApplicationId = '$porApp'")
    $ox = Q $o 'SELECT * FROM App_Action'
    Check 'C11 owners not collected for an app (no visit row): no HIGHNOOWNER, no SOLEOWNERHIGH, no NOOWNER: silence is not "no owner"' ((Rules $ox 'Contoso Portal') -notmatch 'OWNER')
    $g = Scenario 'grants'
    Mod $g @("DELETE FROM Entra_ApplicationPermission WHERE ApplicationId = '$payApp' AND PermissionType = 'Scope'")
    Check 'C12 a delegated grant is not looked at by default (GrantNotRequestedDelegated = none)' (@((Q $g 'SELECT * FROM App_Action') | Where-Object { $_.Rule -eq 'GRANTNOTREQUESTED' }).Count -eq 0)
    Csv $g 'AppSetting' "Setting,Value`r`nGrantNotRequestedDelegated,admin`r`n"
    Check 'C12 with admin only, a single-user consent is still not looked at' (@((Q $g 'SELECT * FROM App_Action') | Where-Object { $_.Rule -eq 'GRANTNOTREQUESTED' }).Count -eq 0)
    Csv $g 'AppSetting' "Setting,Value`r`nGrantNotRequestedDelegated,all`r`n"
    Check 'C12 with GrantNotRequestedDelegated = all it is: Payroll''s user consent of User.Read is no longer requested' ((Row (Q $g 'SELECT * FROM App_Action') 'GRANTNOTREQUESTED' 'Contoso Payroll').Detail -match 'User\.Read on Microsoft Graph')

    # ================================================================ 5  switched off, priority, and suppression only by an enabled rule
    $s1 = Scenario 'rules'
    Csv $s1 'AppRule' "$hdrAcc`r`nHIGHUNUSED,0,`r`nSECRETONHIGH,1,3`r`nTHIRDPARTYHIGH,off,`r`n"
    $sx = Q $s1 'SELECT * FROM App_Action'
    Check 'U1 HIGHUNUSED switched off in Setup_AppRule: it is gone and the weaker rules it replaced are back (Payroll: HIGHPRIV and UNUSED)' ((Rules $sx 'Contoso Payroll') -match 'HIGHPRIV' -and (Rules $sx 'Contoso Payroll') -match 'UNUSED' -and (Rules $sx 'Contoso Payroll') -notmatch 'HIGHUNUSED')
    Check 'U2 SECRETONHIGH priority set to 3 in the setup table: Payroll (Tier 0) is 3 too, the setup wins; THIRDPARTYHIGH off: Fabrikam has no finding but CREDONSP' ((Row $sx 'SECRETONHIGH' 'Contoso Payroll').Priority -eq 3 -and (Row $sx 'SECRETONHIGH' 'Contoso Portal').Priority -eq 3 -and @($sx | Where-Object { $_.ObjectName -eq 'Contoso Payroll' -and $_.Rule -eq 'HIGHPRIV' }).Count -eq 1 -and @($sx | Where-Object { $_.ObjectName -like 'Fabrikam*' -and $_.Rule -ne 'CREDONSP' }).Count -eq 0)
    $ru = @{}; foreach ($x in (Q $s1 'SELECT * FROM App_Rule')) { $ru[$x.Rule] = $x }
    Check 'U3 App_Rule shows the effective state: HIGHUNUSED Enabled 0, SECRETONHIGH Priority 3 from setup, HIGHNOOWNER the default 1' ($ru['HIGHUNUSED'].Enabled -eq 0 -and $ru['SECRETONHIGH'].Priority -eq 3 -and $ru['SECRETONHIGH'].PriorityFromSetup -eq 1 -and $ru['HIGHNOOWNER'].Priority -eq 1 -and $ru['HIGHNOOWNER'].PriorityFromSetup -eq 0)
    $s2 = Scenario 'rules2'
    Csv $s2 'AppRule' "$hdrAcc`r`nCREDEXPIREDTIDY,0,`r`nGRANTNOTREQUESTED,0,`r`nUNUSEDLIVECRED,0,`r`nSOLEOWNERHIGH,0,`r`nHIGHNOOWNER,0,`r`nCREDNOEND,0,`r`n"
    Check 'U4 each of the other new rules can be switched off: none of them is in App_Action then' (@((Q $s2 'SELECT * FROM App_Action') | Where-Object { $_.Rule -in 'CREDEXPIREDTIDY', 'GRANTNOTREQUESTED', 'UNUSEDLIVECRED', 'SOLEOWNERHIGH', 'HIGHNOOWNER', 'CREDNOEND' }).Count -eq 0)
    # a combined rule that is off replaces nothing: HIGHNOOWNER off in the combo store brings NOOWNER back for Payroll
    $s3 = Scenario 'rules3'
    Mod $s3 @("DELETE FROM Entra_ApplicationOwner WHERE ApplicationId = '$payApp'")
    Csv $s3 'AppRule' "$hdrAcc`r`nHIGHNOOWNER,0,`r`n"
    Check 'U5 HIGHNOOWNER off: Payroll is NOOWNER (the plain rule is back; HIGHPRIV is replaced by HIGHUNUSED still)' ((Rules (Q $s3 'SELECT * FROM App_Action') 'Contoso Payroll') -match '(^|,)NOOWNER')

    # ================================================================ 6  the expected list
    $x1 = Scenario 'expected'
    Csv $x1 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n,$paySp,HIGHUNUSED,Retired in January; the owner confirmed,ada@contoso.com,2026-11-02`r`n$porAppId,,*,Platform portal; accepted as a whole,bob@contoso.com,2026-10-15`r`n"
    $xa = Q $x1 'SELECT * FROM App_Action'; $xc = Q $x1 'SELECT * FROM App_Accepted'
    Check 'E1 a row by ObjectId and Rule: Payroll''s HIGHUNUSED is not in App_Action; it is in App_Accepted with Reason, DecidedBy and DecidedOn' (@($xa | Where-Object { $_.Rule -eq 'HIGHUNUSED' }).Count -eq 0 -and (Row $xc 'HIGHUNUSED' 'Contoso Payroll').DecidedBy -eq 'ada@contoso.com' -and (Row $xc 'HIGHUNUSED' 'Contoso Payroll').DecidedOn -eq '2026-11-02' -and (Row $xc 'HIGHUNUSED' 'Contoso Payroll').Reason -match 'Retired')
    Check 'E2 the accepted finding still replaces the weaker rules (the situation is known): Payroll does not get HIGHPRIV or UNUSED back; its other findings stay open' ((Rules $xa 'Contoso Payroll') -eq 'CREDEXPIRING,SECRETONHIGH')
    Check 'E3 a row by AppId with Rule * accepts every finding of the application and of its service principal, whatever the object type: nothing of Portal is open, all of it is accepted' (@($xa | Where-Object { $_.ObjectName -eq 'Contoso Portal' }).Count -eq 0 -and @($xc | Where-Object { $_.ObjectName -eq 'Contoso Portal' }).Count -ge 4 -and @($xc | Where-Object { $_.ObjectName -eq 'Contoso Portal' -and $_.ObjectType -eq 'Application' }).Count -ge 1 -and @($xc | Where-Object { $_.ObjectName -eq 'Contoso Portal' -and $_.ObjectType -eq 'Service principal' }).Count -ge 1)
    Check 'E4 accepted and open together are all the findings (15), no finding twice; the counter says how many were accepted' (($xa.Count + $xc.Count) -eq 15 -and (Q $x1 'SELECT * FROM App_Counter')[0].AcceptedFindings -eq $xc.Count -and (Q $x1 'SELECT COUNT(*) AS N FROM (SELECT Rule, ObjectKey FROM App_Finding GROUP BY Rule, ObjectKey HAVING COUNT(*) > 1)')[0].N -eq 0)
    Csv $x1 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n"
    Check 'E5 an empty expected list: nothing accepted, every finding open again' ((N $x1 'SELECT COUNT(*) AS N FROM App_Accepted') -eq 0 -and (N $x1 'SELECT COUNT(*) AS N FROM App_Action') -eq 15)

    # ================================================================ 7  counters
    $k = (Q $db 'SELECT * FROM App_Counter')[0]
    Check 'K1 App_Counter: the old columns first, then Tier0 (Payroll), Tier1 (Portal), and the open counts of the combined rules equal the rows of App_Action' ($k.Tier0 -eq 1 -and $k.Tier1 -eq 1 -and $k.SecretOnHigh -eq 2 -and $k.SoleOwnerHigh -eq 1 -and $k.HighUnused -eq 1 -and $k.ThirdPartyHigh -eq 1 -and $k.HighNoOwner -eq 0 -and $k.CredExpiredTidy -eq 1 -and $k.AcceptedFindings -eq 0 -and $k.HighPrivilege -eq 1 -and $k.Applications -eq 5) ($k | ConvertTo-Json -Compress)

    # ================================================================ 8  coverage: silence is shown as not collected
    $cv = @{}; foreach ($x in (Q $db 'SELECT * FROM App_Coverage')) { $cv[$x.Input] = $x }
    Check 'V1 coverage on the fixture: owners of applications Partly (4 of 5: Mobile is not visited), service principal owners Partly, the lists Collected, sign-in activity Collected' ($cv['Owners of applications'].State -eq 'Partly' -and $cv['Owners of applications'].Done -eq 4 -and $cv['Owners of applications'].Expected -eq 5 -and $cv['Owners of service principals'].State -eq 'Partly' -and $cv['Applications'].State -eq 'Collected' -and $cv['Directory roles'].State -eq 'Collected' -and $cv['Token activity'].State -eq 'Collected' -and $cv['Application permissions held'].State -eq 'Collected')
    Check 'V2 coverage names the feed and its freshness from Mgg_PackFreshness, and the rules it touches' ($cv['Owners of applications'].Feed -eq 'graph-application-owners' -and $cv['Owners of applications'].FeedState -in 'Fresh', 'Late', 'Never' -and $cv['Token activity'].Affects -match 'HIGHUNUSED')
    $ns = Join-Path $tmp 'nosi\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ns)
    New-AppsFixture -Path $ns -Loads 2 -DriverPath $DriverPath -NoSignIn
    $r = Install $ns
    $nx = Q $ns 'SELECT * FROM App_Action'; $nc = @{}; foreach ($x in (Q $ns 'SELECT * FROM App_Coverage')) { $nc[$x.Input] = $x }
    Check 'V3 no sign-in feed: coverage says Not collected, and none of UNUSED, HIGHUNUSED, UNUSEDLIVECRED fires (no data is not "unused"); HIGHPRIV is back for Payroll because HIGHUNUSED cannot replace it' ($r.Code -eq 0 -and $nc['Token activity'].State -eq 'Not collected' -and @($nx | Where-Object { $_.Rule -in 'UNUSED', 'HIGHUNUSED', 'UNUSEDLIVECRED' }).Count -eq 0 -and (Rules $nx 'Contoso Payroll') -match 'HIGHPRIV')

    # ================================================================ 9  the store where no feed has run
    $em = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $em)
    $r = Install $em
    $bad = @(); foreach ($v in 'App_Setting', 'App_Inventory', 'App_Credential', 'App_OwnerStatus', 'App_Permission', 'App_DirectoryRole', 'App_Tier', 'App_Unused', 'App_Rule', 'App_Finding', 'App_Action', 'App_Accepted', 'App_Counter', 'App_Coverage', 'App_ThirdParty') { try { $null = Q $em "SELECT * FROM $v" } catch { $bad += $v } }
    Check 'M1 empty store: installs, every new view readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0' -and $bad.Count -eq 0) ($bad -join ',')
    $ec = Q $em 'SELECT * FROM App_Coverage'
    Check 'M2 empty store: coverage has ten rows, every one Not collected (never zero, never clean)' ($ec.Count -eq 10 -and @($ec | Where-Object { $_.State -ne 'Not collected' }).Count -eq 0) (($ec | ForEach-Object { "$($_.Input)=$($_.State)" }) -join ',')
    Check 'M3 empty store (round 15): no finding, no accepted row, and the counters are not zero but empty (NULL: nothing was collected)' ((N $em 'SELECT COUNT(*) AS N FROM App_Action') -eq 0 -and (N $em 'SELECT COUNT(*) AS N FROM App_Accepted') -eq 0 -and $null -eq (Q $em 'SELECT * FROM App_Counter')[0].Tier0)
function Shift-Feeds([string]$Db, [string[]]$Feeds) {
        $s0 = Open-MggStore -Path $Db -DriverPath $DriverPath
        try { $in = ($Feeds | ForEach-Object { "'$_'" }) -join ', '; $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days') WHERE Feed IN ($in)" } finally { Close-MggStore -Store $s0 }
    }
    # ================================================================ Y  evidence: old or missing sign-in data never makes an application unused
    $yo = Scenario 'signinold'; Shift-Feeds $yo @('graph-app-signin-activity'); Refresh $yo
    $fresh = N $db "SELECT COUNT(*) AS N FROM App_Unused WHERE Status = 'Unused'"; $oldU = N $yo "SELECT COUNT(*) AS N FROM App_Unused WHERE Status IN ('Unused', 'Active', 'New')"
    Check 'Y1 fresh sign-in data: applications are Unused (the baseline: HIGHUNUSED on Payroll)' ($fresh -ge 1 -and (N $db "SELECT COUNT(*) AS N FROM App_Action WHERE Rule IN ('HIGHUNUSED', 'UNUSED', 'UNUSEDLIVECRED')") -ge 1)
    Check 'Y2 sign-in data 100 days older than the rest: no application is Unused, Active or New (all "No data"), and no finding of the unused rules is made on it' ($oldU -eq 0 -and (N $yo "SELECT COUNT(*) AS N FROM App_Action WHERE Rule IN ('HIGHUNUSED', 'UNUSED', 'UNUSEDLIVECRED')") -eq 0) ((Q $yo 'SELECT Feed, State FROM App_EvidenceState' | ForEach-Object { "$($_.Feed):$($_.State)" }) -join ',')
    Check 'Y3 the sign-in evidence is named with its own date and "(old)" in App_Unused.SignInEvidence and in App_DataDate.EvidenceText; fresh data is dated without "old"' ((Q $yo 'SELECT SignInEvidence FROM App_Unused LIMIT 1')[0].SignInEvidence -match '^app sign-in data as of \d{4}-\d\d-\d\d \(old\)$' -and (Q $yo 'SELECT OldEvidence FROM App_DataDate')[0].OldEvidence -ceq 'app sign-in data' -and (Q $db 'SELECT SignInEvidence FROM App_Unused LIMIT 1')[0].SignInEvidence -match '^app sign-in data as of \d{4}-\d\d-\d\d$')
    $yn = Scenario 'signinnone'; $s0 = Open-MggStore -Path $yn -DriverPath $DriverPath; try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET Status = 'Failed' WHERE Feed = 'graph-app-signin-activity'" } finally { Close-MggStore -Store $s0 }; Refresh $yn
    Check 'Y4 control: sign-in data with no complete load is "not collected" and nobody is called unused (the group data and the application audit data, the other evidence feeds of the pack, are not landed by this fixture and are named too)' ((N $yn "SELECT COUNT(*) AS N FROM App_Unused WHERE Status IN ('Unused', 'Active', 'New')") -eq 0 -and (Q $yn 'SELECT NotCollected FROM App_DataDate')[0].NotCollected -ceq 'graph-app-signin-activity, graph-groups, graph-app-audit-entries') ([string](Q $yn 'SELECT NotCollected FROM App_DataDate')[0].NotCollected)
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-AppRules: $script:pass passed, $script:fail failed"
exit $script:fail
