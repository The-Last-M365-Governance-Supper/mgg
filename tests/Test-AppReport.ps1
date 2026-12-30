<#
.SYNOPSIS  Tests of the apps report (reports\apps\views.sql): every view's rule on fixtures with two loads and with one load, empty setup tables, mapping tables, an absent optional feed.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\AppsFixture.ps1, reports\apps\*, the SQLite driver in lib\sqlite.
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
. (Join-Path $PSScriptRoot 'AppsFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-apps-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$viewsFile = Join-Path $root 'reports\apps\views.sql'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report apps 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Names($rows, [string]$f) { @($rows | ForEach-Object { [string]$_.$f } | Sort-Object) -join ',' }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }
}

try {
    # ================================================================ A  the files
    $sqlText = [IO.File]::ReadAllText($viewsFile)
    $created = @([regex]::Matches($sqlText, '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value })
    Check 'A1 the report has its views (at least 47), all named App_*' ($created.Count -ge 47 -and @($created | Where-Object { $_ -notlike 'App_*' }).Count -eq 0) ($created -join ',')
    $noComment = @(); foreach ($v in $created) { if ($sqlText -notmatch "(?s)--[^\n]*\n(?:--[^\n]*\n)*DROP VIEW IF EXISTS $v;") { $noComment += $v } }
    Check 'A2 every view has a comment above it (its rule in plain words)' ($noComment.Count -eq 0) ($noComment -join ',')
    $codeOnly = (($sqlText -split "\r?\n") | Where-Object { $_ -notmatch '^\s*--' }) -join "`n"
    Check 'A3 only the person, entity and owner views read the users feed (Entra_User)' ((@([regex]::Matches($codeOnly, 'Entra_User(_Current)?\b')).Count) -ge 2 -and $codeOnly -notmatch '(?s)CREATE VIEW App_(Inventory|Credential|OwnerStatus|Ownership|Rule|Action|ActionDetail|Permission\w*|DirectoryRole|Client|Entity)\b[^;]*Entra_User(_Current)?\b')
    Check 'A4 only App_Unused and App_UnusedCounter read the optional sign-in feed' ((@([regex]::Matches($sqlText, 'Entra_AppSignInActivity') ).Count) -ge 2 -and $sqlText -notmatch '(?s)CREATE VIEW App_(Inventory|Credential|OwnerStatus|Ownership|Rule|Action|Permission\w*|DirectoryRole|HighPrivilege|Change|Counter|CounterHistory|ThirdParty)\b[^;]*Entra_AppSignInActivity')
    $decl = [IO.File]::ReadAllText((Join-Path $root 'reports\apps\setup-tables.txt'))
    Check 'A5 setup-tables.txt declares AppSetting, MicrosoftTenant, PermissionClass (with Tier, WhatItAllows, Kind), AppRule, AppExpected' ($decl -match '(?m)^AppExpected:\s*AppId,\s*ObjectId,\s*Rule,\s*Reason,\s*DecidedBy,\s*DecidedOn' -and $decl -match '(?m)^PermissionClass:\s*Resource,\s*Permission,\s*Class,\s*Tier,\s*WhatItAllows,\s*Kind' -and $decl -match '(?m)^AppRule:\s*Rule,\s*Enabled,\s*Priority' -and $decl -match '(?m)^AppSetting:\s*Setting,\s*Value' -and $decl -match '(?m)^MicrosoftTenant:\s*TenantId,\s*Name' -and $decl -match '(?m)^PermissionClass:\s*Resource,\s*Permission,\s*Class')
    foreach ($n in 'AppSetting', 'MicrosoftTenant', 'PermissionClass', 'AppRule', 'AppExpected') {
        $ex = Join-Path $root "reports\apps\setup-tables\$n.example.csv"
        Check "A6 example file $n.example.csv exists, header = the declared columns" ((Test-Path $ex) -and ((Get-Content $ex -TotalCount 1) -replace '\s', '') -eq (([regex]::Match($decl, "(?m)^${n}:\s*(.+)$").Groups[1].Value) -replace '\s', ''))
    }
    $pc = Get-Content (Join-Path $root 'reports\apps\setup-tables\PermissionClass.example.csv')
    Check 'A7 the permission class example lists well-known high-privilege Microsoft Graph permissions' (@($pc | Where-Object { $_ -like 'Microsoft Graph,*,High,*' }).Count -ge 10 -and ($pc -join "`n") -match 'Directory\.ReadWrite\.All' -and ($pc -join "`n") -match 'RoleManagement\.ReadWrite\.Directory')

    # ================================================================ B  install on the two-load fixture (every setup table empty)
    $two = Join-Path $tmp 'two\mgg.db'; $one = Join-Path $tmp 'one\mgg.db'; $nosi = Join-Path $tmp 'nosi\mgg.db'
    foreach ($p in $two, $one, $nosi) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-AppsFixture -Path $two -Loads 2 -DriverPath $DriverPath
    New-AppsFixture -Path $one -Loads 1 -DriverPath $DriverPath
    New-AppsFixture -Path $nosi -Loads 2 -DriverPath $DriverPath -NoSignIn
    $r = Install $two
    Check 'B1 installs on two loads: every view readable' ($r.Code -eq 0 -and $r.Output -match ('views=' + $created.Count + ' notReadable=0')) $r.Output
    Check 'B1 the four setup tables were created empty' ((N $two 'SELECT COUNT(*) AS N FROM Setup_PermissionClass') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Setup_MicrosoftTenant') -eq 0 -and (N $two 'SELECT COUNT(*) AS N FROM Setup_AppSetting') -eq 0)
    $r = Install $two
    Check 'B1 installing again is the same' ($r.Code -eq 0 -and $r.Output -match ('views=' + $created.Count + ' notReadable=0') -and $r.Output -notmatch 'created empty') $r.Output
    $r = Install $one
    Check 'B1 installs on one load, every view readable' ($r.Code -eq 0 -and $r.Output -match ('views=' + $created.Count + ' notReadable=0')) $r.Output

    # ---------------------------------------------------------------- App_Rule, App_Action, App_Ownership (the contracts of the home page, docs\reports.md)
    $ru = Q $two 'SELECT * FROM App_Rule ORDER BY Rule'
    Check 'B1a App_Rule: twenty-four rules, all enabled but NOBUSINESSOWNER and NOSPLOCK (off by default), with the default priorities (4 high, 12 medium, 8 low), THIRDPARTYHIGH the only one of scope Other tenant, seven combined' ($ru.Count -eq 24 -and (Names @($ru | Where-Object { $_.Enabled -ne 1 }) 'Rule') -eq 'NOBUSINESSOWNER,NOSPLOCK' -and @($ru | Where-Object { $_.Priority -eq 1 }).Count -eq 4 -and @($ru | Where-Object { $_.Priority -eq 2 }).Count -eq 12 -and @($ru | Where-Object { $_.Priority -eq 3 }).Count -eq 8 -and (Names @($ru | Where-Object { $_.Scope -eq 'Other tenant' }) 'Rule') -eq 'THIRDPARTYHIGH' -and @($ru | Where-Object { $_.Kind -eq 'Combined' }).Count -eq 7)
    $ac = (Q $two "SELECT name FROM pragma_table_info('App_Action') ORDER BY cid") | ForEach-Object { $_.name }
    Check 'B1a App_Action has the eight contract columns, in order, then RuleTitle' (($ac -join ',') -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,RuleTitle') ($ac -join ',')
    $ax = Q $two 'SELECT * FROM App_Action'
    $axr = @($ax | ForEach-Object { "$($_.Rule):$($_.ObjectName)" } | Sort-Object) -join ','
    Check 'B1a App_Action: fifteen findings (two of them CREDONSP: a credential held on the service principal of Fabrikam, another tenant's application, and on Portal's own): Portal and Payroll credentials end within 30 days, Portal has a long-lived credential and an expired one next to valid ones, Legacy has no owner, Reports has only a disabled owner, Payroll is Tier 0 and unused (HIGHUNUSED, which replaces HIGHPRIV and UNUSED) and signs in with a secret, Portal is Tier 1 with a secret and one owner, Fabrikam holds a Tier 1 application permission, two service principals are unused' ($ax.Count -eq 15 -and $axr -eq 'CREDEXPIREDTIDY:Contoso Portal,CREDEXPIRING:Contoso Payroll,CREDEXPIRING:Contoso Portal,CREDONSP:Contoso Portal,CREDONSP:Fabrikam CRM,HIGHUNUSED:Contoso Payroll,LONGLIVED:Contoso Portal,NOOWNER:Contoso Legacy Tool,OWNERSDISABLED:Contoso Reports,SECRETONHIGH:Contoso Payroll,SECRETONHIGH:Contoso Portal,SOLEOWNERHIGH:Contoso Portal,THIRDPARTYHIGH:Fabrikam CRM,UNUSED:Contoso Reports,UNUSED:func-contoso-mi') $axr
    Check 'B1a App_Action: pack apps, priority 4 high (HIGHUNUSED, SECRETONHIGH of the Tier 0 Payroll, THIRDPARTYHIGH, CREDONSP of the third party), 7 medium, 4 low; every row has a sentence for Detail and WhatToDo; the third-party service principal is reported by THIRDPARTYHIGH and by CREDONSP only (its credential ending in 3 days is not this tenant''s task, it is reported as a credential on a service principal)' (@($ax | Where-Object { $_.Pack -ne 'apps' -or -not $_.Detail -or -not $_.WhatToDo }).Count -eq 0 -and @($ax | Where-Object { $_.Priority -eq 1 }).Count -eq 4 -and @($ax | Where-Object { $_.Priority -eq 2 }).Count -eq 7 -and @($ax | Where-Object { $_.Priority -eq 3 }).Count -eq 4 -and @($ax | Where-Object { $_.ObjectName -like '*Fabrikam*' }).Count -eq 2 -and ((@($ax | Where-Object { $_.ObjectName -like '*Fabrikam*' } | ForEach-Object { $_.Rule } | Sort-Object)) -join ',') -eq 'CREDONSP,THIRDPARTYHIGH')
    Check 'B1a App_Action: ObjectType Application for credential and owner rules of an application, Service principal for UNUSED and the combined rules; the key is the object id in lower case' (@($ax | Where-Object { $_.Rule -in 'HIGHUNUSED', 'SECRETONHIGH', 'UNUSED' -and $_.ObjectType -ne 'Service principal' }).Count -eq 0 -and @($ax | Where-Object { $_.Rule -in 'NOOWNER', 'OWNERSDISABLED' -and $_.ObjectType -ne 'Application' }).Count -eq 0 -and @($ax | Where-Object { $_.ObjectKey -cne $_.ObjectKey.ToLowerInvariant() }).Count -eq 0)
    $one1 = Q $one 'SELECT COUNT(*) AS N FROM App_Action'
    Check 'B1a App_Action on the one-load store reads (the findings do not need a second load)' ($one1[0].N -ge 1)
    Csv $two 'AppRule' "Rule,Enabled,Priority`r`nUNUSED,0,`r`nNOOWNER,1,1`r`nCREDEXPIRING,yes,9`r`n"
    $ax = Q $two 'SELECT * FROM App_Action'
    Check 'B1a the setup table AppRule: UNUSED switched off (13 findings left), NOOWNER now priority 1, CREDEXPIRING (an unknown priority) keeps its default 2' ($ax.Count -eq 13 -and @($ax | Where-Object { $_.Rule -eq 'UNUSED' }).Count -eq 0 -and (@($ax | Where-Object { $_.Rule -eq 'NOOWNER' })[0].Priority -eq 1) -and (@($ax | Where-Object { $_.Rule -eq 'CREDEXPIRING' })[0].Priority -eq 2))
    Csv $two 'AppRule' "Rule,Enabled,Priority`r`n"
    Check 'B1a an empty AppRule table gives the defaults again (15 findings)' ((N $two 'SELECT COUNT(*) AS N FROM App_Action') -eq 15)
    $origEnd = Q $two "SELECT _RowId AS R, EndDateTime AS E FROM Entra_ApplicationPassword WHERE ApplicationId = '$(Fx-Id 'a0' 2)'"
    $sx = Open-MggStore -Path $two -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $sx -Sql 'UPDATE Entra_ApplicationPassword SET EndDateTime = ''2020-01-01T00:00:00Z'' WHERE ApplicationId = @a' -Parameters @{ a = (Fx-Id 'a0' 2) }; $null = @(Update-MggKeptResults -Store $sx -Force) } finally { Close-MggStore -Store $sx }
    $ax = Q $two "SELECT * FROM App_Action WHERE ObjectName = 'Contoso Payroll' AND ObjectType = 'Application'"
    Check 'B1a when the only credential of Payroll has expired: CREDEXPIRED (priority 1, every credential has expired) instead of CREDEXPIRING' ($ax.Count -eq 1 -and $ax[0].Rule -eq 'CREDEXPIRED' -and $ax[0].Priority -eq 1) (($ax | ConvertTo-Json -Compress))
    $sx = Open-MggStore -Path $two -DriverPath $DriverPath
    try { foreach ($o in $origEnd) { $null = Invoke-MggNonQuery -Store $sx -Sql 'UPDATE Entra_ApplicationPassword SET EndDateTime = @e WHERE _RowId = @r' -Parameters @{ e = $o.E; r = $o.R } }; $null = @(Update-MggKeptResults -Store $sx -Force) } finally { Close-MggStore -Store $sx }
    $ao = (Q $two "SELECT name FROM pragma_table_info('App_Ownership') ORDER BY cid") | ForEach-Object { $_.name }
    Check 'B1a App_Ownership has the contract columns, in order' (($ao -join ',') -eq 'Pack,ObjectType,ObjectKey,ObjectName,PersonKey,PersonName,PersonState,OwnerCount,IsSoleOwner') ($ao -join ',')
    $ow = Q $two 'SELECT * FROM App_Ownership ORDER BY ObjectName, ObjectType'
    $owr = @($ow | ForEach-Object { "$($_.ObjectType):$($_.ObjectName):$($_.PersonName):$($_.PersonState):$($_.OwnerCount):$($_.IsSoleOwner)" }) -join ' | '
    Check 'B1a App_Ownership: four rows, only people: Payroll (bob: one person, so OwnerCount 1, and a service principal owns it too, so not alone), Portal and its service principal (ada, alone), Reports (cy, disabled, alone)' ($ow.Count -eq 4 -and $owr -eq 'Application:Contoso Payroll:bob:Active:1:0 | Application:Contoso Portal:ada:Active:1:1 | Service principal:Contoso Portal:ada:Active:1:1 | Application:Contoso Reports:cy:Disabled:1:1') $owr
    Check 'B1a App_Ownership: the same person has the same key in every row (ada twice), in lower case' ((@($ow | Where-Object { $_.PersonName -eq 'ada' } | Select-Object -ExpandProperty PersonKey -Unique).Count -eq 1) -and @($ow | Where-Object { $_.PersonKey -cne $_.PersonKey.ToLowerInvariant() }).Count -eq 0)
    # ---------------------------------------------------------------- App_Setting
    $st = (Q $two 'SELECT * FROM App_Setting')[0]
    Check 'B2 App_Setting defaults with an empty setup table: 365, 90, no tenant id' ([int]$st.LongLivedDays -eq 365 -and [int]$st.UnusedDays -eq 90 -and $null -eq $st.TenantId)

    # ---------------------------------------------------------------- App_Inventory
    $d = Q $two 'SELECT DisplayName, Kind, Origin, OriginRule FROM App_Inventory ORDER BY DisplayName'
    Check 'B3 inventory: 9 rows (5 applications, 4 service principals without a local application)' ($d.Count -eq 9) "$($d.Count)"
    Check 'B3 an application with a service principal here is one row' (@($d | Where-Object { $_.DisplayName -eq 'Contoso Portal' }).Count -eq 1 -and (@($d | Where-Object { $_.DisplayName -eq 'Contoso Portal' })[0].Kind) -eq 'Application and service principal')
    Check 'B3 an application with no service principal: Application only' ((@($d | Where-Object { $_.DisplayName -eq 'Contoso Legacy Tool' })[0].Kind) -eq 'Application only')
    Check 'B3 the others are Service principal only' (@($d | Where-Object { $_.Kind -eq 'Service principal only' }).Count -eq 4)
    $o = @{}; foreach ($x in $d) { $o[$x.DisplayName] = $x.Origin }
    Check 'B3 origin: own applications and the managed identity are This tenant' ($o['Contoso Portal'] -eq 'This tenant' -and $o['Contoso Legacy Tool'] -eq 'This tenant' -and $o['func-contoso-mi'] -eq 'This tenant')
    Check 'B3 origin with an empty Microsoft list: Microsoft Graph, Fabrikam and Adatum are Other tenant' ($o['Microsoft Graph'] -eq 'Other tenant' -and $o['Fabrikam CRM'] -eq 'Other tenant' -and $o['Adatum Tool'] -eq 'Other tenant')
    Check 'B3 OriginRule says why' ((@($d | Where-Object { $_.DisplayName -eq 'Contoso Portal' })[0].OriginRule) -like '1 *' -and (@($d | Where-Object { $_.DisplayName -eq 'func-contoso-mi' })[0].OriginRule) -like '4 *' -and (@($d | Where-Object { $_.DisplayName -eq 'Fabrikam CRM' })[0].OriginRule) -like '5 *')
    $mu = (Q $two "SELECT IsMultiTenant FROM App_Inventory WHERE DisplayName = 'Contoso Payroll'")[0]
    Check 'B3 IsMultiTenant = 1 for AzureADMultipleOrgs' ([int]$mu.IsMultiTenant -eq 1)
    Check 'B3 one load gives the same 9 rows' ((N $one 'SELECT COUNT(*) AS N FROM App_Inventory') -eq 9)

    # ---------------------------------------------------------------- App_Credential
    $c = Q $two 'SELECT * FROM App_Credential'
    Check 'B4 credentials: 8 rows (5 application secrets, 1 application certificate, 1 service principal secret, 1 service principal certificate)' ($c.Count -eq 8) "$($c.Count)"
    Check 'B4 nothing like a secret value is in the view' ((($c | ConvertTo-Json -Depth 4) -notmatch '(?i)secretText|\bkey\b"'))
    $by = @{}; foreach ($x in $c) { $by[[string]$x.CredentialName] = $x }
    Check 'B4 secret ending in 5 days: tier 7 days, in all three flags, 180 days lifetime, not long-lived' ($by['portal-prod'].Tier -eq '7 days' -and $by['portal-prod'].ExpiresIn7 -eq 1 -and $by['portal-prod'].ExpiresIn14 -eq 1 -and $by['portal-prod'].ExpiresIn30 -eq 1 -and $by['portal-prod'].LifetimeDays -eq 180 -and $by['portal-prod'].LongLived -eq 0 -and $by['portal-prod'].DaysToExpiry -in 4, 5)
    Check 'B4 secret ending in 12 days: tier 14 days, flags 0/1/1' ($by['payroll'].Tier -eq '14 days' -and $by['payroll'].ExpiresIn7 -eq 0 -and $by['payroll'].ExpiresIn14 -eq 1 -and $by['payroll'].ExpiresIn30 -eq 1)
    Check 'B4 secret ending in 20 days: tier 30 days, lifetime 400 is long-lived' ($by['portal-old'].Tier -eq '30 days' -and $by['portal-old'].ExpiresIn14 -eq 0 -and $by['portal-old'].ExpiresIn30 -eq 1 -and $by['portal-old'].LifetimeDays -eq 400 -and $by['portal-old'].LongLived -eq 1)
    Check 'B4 secret that ended 10 days ago: Expired, no expiring flag, negative days' ($by['portal-dead'].Expired -eq 1 -and $by['portal-dead'].Tier -eq 'Expired' -and $by['portal-dead'].ExpiresIn30 -eq 0 -and $by['portal-dead'].DaysToExpiry -lt 0)
    Check 'B4 certificate: CredentialType Certificate, ends in 200 days, lifetime exactly 365 is not long-lived (above the threshold only)' ($by['portal-cert'].CredentialType -eq 'Certificate' -and $by['portal-cert'].Tier -eq 'Later' -and $by['portal-cert'].LifetimeDays -eq 365 -and $by['portal-cert'].LongLived -eq 0 -and $by['portal-cert'].Usage -eq 'Verify')
    Check 'B4 service principal credentials are listed with HolderKind and the origin of their object' ($by['fabrikam'].HolderKind -eq 'Service principal' -and $by['fabrikam'].Origin -eq 'Other tenant' -and $by['portal-sso'].HolderKind -eq 'Service principal' -and $by['portal-sso'].Origin -eq 'This tenant' -and $by['portal-sso'].Name -eq 'Contoso Portal')
    Check 'B4 an application credential carries the name and ids of its application' ($by['payroll'].Name -eq 'Contoso Payroll' -and $by['payroll'].ApplicationId -eq (Fx-Id 'a0' 2) -and $by['payroll'].ServicePrincipalId -eq (Fx-Id 's0' 2))
    Csv $two 'AppSetting' "Setting,Value`r`nLongLivedDays,100`r`nUnusedDays,365`r`n"
    $ll = N $two 'SELECT COUNT(*) AS N FROM App_Credential WHERE LongLived = 1'
    Check 'B4 LongLivedDays = 100 gives long-lived credentials: every credential longer than 100 days' ($ll -ge 5) "$ll"
    Csv $two 'AppSetting' "Setting,Value`r`nLongLivedDays,abc`r`nUnusedDays,`r`n"
    $st = (Q $two 'SELECT * FROM App_Setting')[0]
    Check 'B4 a value that is not a number or an empty value falls back to the default' ([int]$st.LongLivedDays -eq 365 -and [int]$st.UnusedDays -eq 90)

    # ---------------------------------------------------------------- App_OwnerStatus
    $w = Q $two "SELECT Name, OwnerStatus, Owners, UserOwners, ServicePrincipalOwners, DisabledOwners, OwnerStateKnown FROM App_OwnerStatus WHERE HolderKind = 'Application'"
    $ow = @{}; foreach ($x in $w) { $ow[$x.Name] = $x }
    Check 'B5 ownership of applications: 5 rows' ($w.Count -eq 5) "$($w.Count)"
    Check 'B5 an application with an enabled owner: Has owner, state known' ($ow['Contoso Portal'].OwnerStatus -eq 'Has owner' -and $ow['Contoso Portal'].OwnerStateKnown -eq 1 -and $ow['Contoso Portal'].Owners -eq 1)
    Check 'B5 owner count and types: a user and a service principal' ($ow['Contoso Payroll'].Owners -eq 2 -and $ow['Contoso Payroll'].UserOwners -eq 1 -and $ow['Contoso Payroll'].ServicePrincipalOwners -eq 1)
    Check 'B5 visited, no owner returned: No owner' ($ow['Contoso Legacy Tool'].OwnerStatus -eq 'No owner' -and $ow['Contoso Legacy Tool'].Owners -eq 0)
    Check 'B5 every owner disabled: All owners disabled' ($ow['Contoso Reports'].OwnerStatus -eq 'All owners disabled' -and $ow['Contoso Reports'].DisabledOwners -eq 1)
    Check 'B5 not visited by the owners feed: Not collected (not "No owner")' ($ow['Contoso Mobile'].OwnerStatus -eq 'Not collected')
    $w = Q $two "SELECT Name, OwnerStatus FROM App_OwnerStatus WHERE HolderKind = 'Service principal'"
    Check 'B5 service principals: 8 rows, Portal has an owner, Payroll and Fabrikam were visited without owner, the rest not collected' ($w.Count -eq 8 -and @($w | Where-Object { $_.OwnerStatus -eq 'No owner' }).Count -eq 2 -and @($w | Where-Object { $_.OwnerStatus -eq 'Not collected' }).Count -eq 5 -and @($w | Where-Object { $_.Name -eq 'Contoso Portal' })[0].OwnerStatus -eq 'Has owner') (Names $w 'OwnerStatus')
    Check 'B5 works with no users in the store: the users table is an empty placeholder, and objects whose owners are the only evidence say entity dimension not installed' ((N $two "SELECT COUNT(*) AS N FROM Entra_User") -eq 0 -and (N $two "SELECT COUNT(*) AS N FROM App_Entity WHERE EntityLabel = 'entity dimension not installed'") -ge 1)

    # ---------------------------------------------------------------- permissions
    $p = Q $two 'SELECT GrantKind, ClientName, ResourceName, Permission, PermissionDisplayName, ConsentType, Class, ClassSource FROM App_Permission'
    Check 'B6 granted permissions: 6 rows (3 application, 3 delegated: one row per scope)' ($p.Count -eq 6 -and @($p | Where-Object { $_.GrantKind -eq 'Application' }).Count -eq 3) "$($p.Count)"
    Check 'B6 names resolved through the exposed roles and scopes (Mail.ReadWrite on Microsoft Graph for Payroll)' (@($p | Where-Object { $_.ClientName -eq 'Contoso Payroll' -and $_.Permission -eq 'Mail.ReadWrite' -and $_.ResourceName -eq 'Microsoft Graph' -and $_.GrantKind -eq 'Application' }).Count -eq 1)
    Check 'B6 a space-separated scope list becomes one row per scope (even with a leading space)' (@($p | Where-Object { $_.ClientName -eq 'Fabrikam CRM' -and $_.GrantKind -eq 'Delegated' }).Count -eq 2 -and (Names (@($p | Where-Object { $_.ClientName -eq 'Fabrikam CRM' -and $_.GrantKind -eq 'Delegated' })) 'Permission') -eq 'Mail.Read,User.Read')
    Check 'B6 consent type: AllPrincipals for admin consent, Principal for one user' (@($p | Where-Object { $_.GrantKind -eq 'Delegated' -and $_.ConsentType -eq 'Principal' }).Count -eq 1 -and @($p | Where-Object { $_.GrantKind -eq 'Delegated' -and $_.ConsentType -eq 'AllPrincipals' }).Count -eq 2)
    Check 'B6 default class with an empty mapping: everything Standard, source Default' (@($p | Where-Object { $_.Class -ne 'Standard' -or $_.ClassSource -ne 'Default' }).Count -eq 0)
    $rq = Q $two 'SELECT ApplicationName, Permission, PermissionKind, Class, Granted, GrantStatus FROM App_PermissionRequested'
    Check 'B7 requested permissions: 4 rows' ($rq.Count -eq 4) "$($rq.Count)"
    Check 'B7 requested and granted (application and delegated)' (@($rq | Where-Object { $_.GrantStatus -eq 'Granted' }).Count -eq 3 -and @($rq | Where-Object { $_.Permission -eq 'User.Read' -and $_.GrantStatus -eq 'Granted' -and $_.PermissionKind -eq 'Delegated' }).Count -eq 1)
    $ng = @($rq | Where-Object { $_.GrantStatus -eq 'Not granted' })
    Check 'B7 requested but not granted: Directory.ReadWrite.All, class High by the default rule' ($ng.Count -eq 1 -and $ng[0].Permission -eq 'Directory.ReadWrite.All' -and $ng[0].Class -eq 'High' -and $ng[0].Granted -eq 0)
    $dr = Q $two 'SELECT Name, RoleName, IsPrivileged, Class, DirectoryScopeId FROM App_DirectoryRole'
    Check 'B8 directory roles: only service principals (the user principal is left out), Global Administrator is High, Reports Reader Standard' ($dr.Count -eq 2 -and @($dr | Where-Object { $_.RoleName -eq 'Global Administrator' -and $_.Class -eq 'High' -and $_.Name -eq 'Contoso Payroll' }).Count -eq 1 -and @($dr | Where-Object { $_.RoleName -eq 'Reports Reader' -and $_.Class -eq 'Standard' }).Count -eq 1)
    $hp = Q $two 'SELECT Name, HighApplicationPermissions, HighDelegatedPermissions, HighDirectoryRoles, HighTotal FROM App_HighPrivilege'
    Check 'B9 high privilege with the default rule: only Payroll, through its directory role' ($hp.Count -eq 1 -and $hp[0].Name -eq 'Contoso Payroll' -and $hp[0].HighDirectoryRoles -eq 1 -and $hp[0].HighApplicationPermissions -eq 0 -and $hp[0].HighTotal -eq 1)
    Check 'B6 the permission definition view has the roles and scopes (3 roles, 2 scopes)' ((N $two "SELECT COUNT(*) AS N FROM App_PermissionDef WHERE PermissionType = 'Role'") -eq 3 -and (N $two "SELECT COUNT(*) AS N FROM App_PermissionDef WHERE PermissionType = 'Scope'") -eq 2)

    # ---------------------------------------------------------------- mapping tables
    Csv $two 'PermissionClass' "Resource,Permission,Class,Tier,WhatItAllows,Kind`r`nMicrosoft Graph,Mail.ReadWrite,Critical,,,`r`n00000003-0000-0000-c000-000000000000,user.read.all,Medium,,,`r`nMicrosoft Graph,User.Read.All,Low,,,`r`nDirectory role,reports reader,High,,,`r`n,Nothing,Bad,,,`r`n"
    $p = Q $two 'SELECT ClientName, Permission, Class, ClassSource FROM App_Permission'
    $cl = @{}; foreach ($x in $p) { $cl["$($x.ClientName)|$($x.Permission)"] = $x }
    Check 'B10 mapping by resource name: Mail.ReadWrite is Critical, source Mapping (free class text)' ($cl['Contoso Payroll|Mail.ReadWrite'].Class -eq 'Critical' -and $cl['Contoso Payroll|Mail.ReadWrite'].ClassSource -eq 'Mapping')
    Check 'B10 a row for the application id wins over the one for the name; permission case ignored' ($cl['Contoso Portal|User.Read.All'].Class -eq 'Medium' -and $cl['Fabrikam CRM|User.Read.All'].Class -eq 'Medium')
    Check 'B10 a permission with no mapping row keeps the default' ($cl['Fabrikam CRM|Mail.Read'].Class -eq 'Standard' -and $cl['Fabrikam CRM|Mail.Read'].ClassSource -eq 'Default')
    $dr = Q $two "SELECT RoleName, Class, ClassSource FROM App_DirectoryRole WHERE RoleName = 'Reports Reader'"
    Check 'B10 a directory role can be given a class in the same file (Resource = Directory role)' ($dr.Count -eq 1 -and $dr[0].Class -eq 'High' -and $dr[0].ClassSource -eq 'Mapping')
    $hp = Q $two 'SELECT Name, HighDirectoryRoles FROM App_HighPrivilege ORDER BY Name'
    Check 'B10 high privilege follows the mapping (Portal now through Reports Reader, Payroll through Global Administrator)' ($hp.Count -eq 2 -and (Names $hp 'Name') -eq 'Contoso Payroll,Contoso Portal') (Names $hp 'Name')
    Csv $two 'PermissionClass' "Resource,Permission,Class,Tier,WhatItAllows,Kind`r`nMicrosoft Graph,Mail.ReadWrite,High,,,`r`n"
    $hp = Q $two 'SELECT Name, HighApplicationPermissions, HighDirectoryRoles, HighTotal FROM App_HighPrivilege'
    Check 'B10 Mail.ReadWrite mapped High: Payroll holds one high application permission and one high role' ($hp.Count -eq 1 -and $hp[0].HighApplicationPermissions -eq 1 -and $hp[0].HighDirectoryRoles -eq 1 -and $hp[0].HighTotal -eq 2)
    Csv $two 'MicrosoftTenant' "TenantId,Name`r`nF8CDEF31-A31E-4B4A-93E4-5F571E91255A,Microsoft Services`r`n"
    $d = Q $two 'SELECT DisplayName, Origin, OriginRule, MicrosoftTenantName FROM App_Inventory'
    $g = @($d | Where-Object { $_.DisplayName -eq 'Microsoft Graph' })[0]
    Check 'B11 Microsoft tenant list (case ignored): Microsoft Graph becomes Microsoft first-party, rule 3' ($g.Origin -eq 'Microsoft first-party' -and $g.OriginRule -like '3 *' -and $g.MicrosoftTenantName -eq 'Microsoft Services')
    Check 'B11 the other origins are unchanged' (@($d | Where-Object { $_.Origin -eq 'Other tenant' }).Count -eq 2)
    Csv $two 'AppSetting' "Setting,Value`r`nTenantId,cccccccc-0000-0000-0000-000000000001`r`n"
    $d = Q $two "SELECT Origin, OriginRule FROM App_Inventory WHERE DisplayName = 'Fabrikam CRM'"
    Check 'B11 TenantId in the settings: a service principal of that owner tenant is This tenant, rule 2' ($d[0].Origin -eq 'This tenant' -and $d[0].OriginRule -like '2 *')
    Csv $two 'AppSetting' "Setting,Value`r`nTenantId,`r`n"

    # ---------------------------------------------------------------- App_Unused
    $u = Q $two 'SELECT Name, Status, DaysSinceSignIn, UnusedDays FROM App_Unused'
    $us = @{}; foreach ($x in $u) { $us[$x.Name] = $x }
    Check 'B12 unused: one row per inventory row (9)' ($u.Count -eq 9) "$($u.Count)"
    Check 'B12 signed in 3 days ago: Active' ($us['Contoso Portal'].Status -eq 'Active' -and $us['Contoso Portal'].DaysSinceSignIn -in 2, 3)
    Check 'B12 signed in 200 days ago (limit 90): Unused' ($us['Contoso Payroll'].Status -eq 'Unused' -and $us['Contoso Payroll'].UnusedDays -eq 90)
    Check 'B12 no sign-in on record and older than the limit: Unused; no sign-in and created 5 days ago: New' ($us['Contoso Reports'].Status -eq 'Unused' -and $us['Contoso Mobile'].Status -eq 'New')
    Check 'B12 an application with no service principal: No service principal' ($us['Contoso Legacy Tool'].Status -eq 'No service principal')
    Check 'B12 no sign-in and age not known (service principal only): Unused' ($us['Microsoft Graph'].Status -eq 'Unused' -and $us['Fabrikam CRM'].Status -eq 'Active')
    $uc = (Q $two 'SELECT * FROM App_UnusedCounter')[0]
    Check 'B12 unused counter counts this-tenant service principals: Payroll, Reports, managed identity' ($uc.SignInData -eq 'Loaded' -and [int]$uc.Unused -eq 3) ($uc | ConvertTo-Json -Compress)
    Csv $two 'AppSetting' "Setting,Value`r`nUnusedDays,365`r`n"
    $u = Q $two "SELECT Status FROM App_Unused WHERE Name = 'Contoso Payroll'"
    Check 'B12 UnusedDays = 365 from the setup table: 200 days is Active' ($u[0].Status -eq 'Active')
    Csv $two 'AppSetting' "Setting,Value`r`nUnusedDays,`r`n"
    # the feed's table exists but its newest complete load is empty: "No data", nobody is called unused
    $s = Open-MggStore -Path $two -DriverPath $DriverPath
    try { $id = Start-MggLoad -Store $s -Feed 'graph-app-signin-activity'; Complete-MggLoad -Store $s -LoadId $id -Status Complete; $null = Update-MggCurrentView -Store $s -Feed 'graph-app-signin-activity' } finally { Close-MggStore -Store $s }
    $u = Q $two 'SELECT DISTINCT Status FROM App_Unused'
    $uc = (Q $two 'SELECT * FROM App_UnusedCounter')[0]
    Check 'B12 feed present but empty: every row says No data, the counter says No data and no number' ($u.Count -eq 1 -and $u[0].Status -eq 'No data' -and $uc.SignInData -eq 'No data' -and $null -eq $uc.Unused)

    # ---------------------------------------------------------------- App_Change
    Check 'B13 reinstall for the later checks' ((Install $two).Code -eq 0)
    $ch = Q $two 'SELECT Subject, Change, Name, Detail FROM App_Change'
    function Cnt($rows, $subj, $chg) { @($rows | Where-Object { $_.Subject -eq $subj -and $_.Change -eq $chg }).Count }
    Check 'B13 changes between the two newest loads: applications Mobile added and Old removed' ((Cnt $ch 'Application' 'Added') -eq 1 -and (Cnt $ch 'Application' 'Removed') -eq 1 -and @($ch | Where-Object { $_.Subject -eq 'Application' -and $_.Change -eq 'Added' -and $_.Name -eq 'Contoso Mobile' }).Count -eq 1 -and @($ch | Where-Object { $_.Subject -eq 'Application' -and $_.Change -eq 'Removed' -and $_.Name -eq 'Contoso Old' }).Count -eq 1)
    Check 'B13 service principals: Mobile and Adatum added, Old removed' ((Cnt $ch 'Service principal' 'Added') -eq 2 -and (Cnt $ch 'Service principal' 'Removed') -eq 1)
    Check 'B13 credential added (the Mobile secret), none removed' ((Cnt $ch 'Credential' 'Added') -eq 1 -and (Cnt $ch 'Credential' 'Removed') -eq 0)
    Check 'B13 delegated permissions: Mail.Read and the Payroll user consent added, Reports User.Read removed' ((Cnt $ch 'Delegated permission' 'Added') -eq 2 -and (Cnt $ch 'Delegated permission' 'Removed') -eq 1)
    Check 'B13 application permissions: Fabrikam User.Read.All granted, Reports User.Read.All removed' ((Cnt $ch 'Application permission' 'Added') -eq 1 -and (Cnt $ch 'Application permission' 'Removed') -eq 1 -and @($ch | Where-Object { $_.Subject -eq 'Application permission' -and $_.Change -eq 'Added' -and $_.Name -eq 'Fabrikam CRM' -and $_.Detail -like 'User.Read.All on Microsoft Graph*' }).Count -eq 1)
    Check 'B13 eleven changes in all' ($ch.Count -eq 9 + 2) "$($ch.Count)"
    Check 'B13 with one load: no rows' ((N $one 'SELECT COUNT(*) AS N FROM App_Change') -eq 0)
    $ch2 = Q $two 'SELECT LoadId, PreviousLoadId, LoadedUtc, PreviousLoadedUtc FROM App_Change WHERE Subject = ''Application'' LIMIT 1'
    Check 'B13 each row names the two loads it compares' ([int]$ch2[0].LoadId -gt [int]$ch2[0].PreviousLoadId -and $ch2[0].LoadedUtc -gt $ch2[0].PreviousLoadedUtc)

    # ---------------------------------------------------------------- App_Counter, history, third party
    $k = (Q $two 'SELECT * FROM App_Counter')[0]
    Check 'B14 counters: applications 5, service principals 8' ([int]$k.Applications -eq 5 -and [int]$k.ServicePrincipals -eq 8)
    Check 'B14 counters by origin (Microsoft list loaded again empty? no: still holds Microsoft Services): this tenant 5, other 2, Microsoft 1' ([int]$k.ServicePrincipalsThisTenant -eq 5 -and [int]$k.ServicePrincipalsOtherTenant -eq 2 -and [int]$k.ServicePrincipalsMicrosoft -eq 1 -and [int]$k.ServicePrincipalsUnknown -eq 0) ($k | ConvertTo-Json -Compress)
    Check 'B14 credential counters count this tenant only: 7 credentials, 1 expired, 3/2/1 ending in 30/14/7 days, 1 long-lived' ([int]$k.Credentials -eq 7 -and [int]$k.CredentialsExpired -eq 1 -and [int]$k.Expiring30 -eq 3 -and [int]$k.Expiring14 -eq 2 -and [int]$k.Expiring7 -eq 1 -and [int]$k.LongLived -eq 1) ($k | ConvertTo-Json -Compress)
    Check 'B14 without owner: Legacy (no owner) and Reports (all disabled); Mobile (not collected) is not counted' ([int]$k.WithoutOwner -eq 2)
    Check 'B14 high privilege: Payroll (Mail.ReadWrite mapped High, Global Administrator)' ([int]$k.HighPrivilege -eq 1)
    $hist = Q $two 'SELECT LoadId, Subject, Metric, Value FROM App_CounterHistory'
    Check 'B14 history: 22 rows (two loads of three feeds)' ($hist.Count -eq 22) "$($hist.Count)"
    $sc = @($hist | Where-Object { $_.Subject -eq 'Service principals' -and $_.Metric -eq 'Count' } | Sort-Object { [int]$_.LoadId })
    Check 'B14 history: service principals 7 then 8' ($sc.Count -eq 2 -and [int]$sc[0].Value -eq 7 -and [int]$sc[1].Value -eq 8)
    Check 'B14 history with one load: one load per subject' ((N $one 'SELECT COUNT(DISTINCT LoadId) AS N FROM App_CounterHistory') -eq 3)
    $tp = Q $two 'SELECT Name, AdminConsented, UserConsents, ApplicationPermissions, HighPermissions FROM App_ThirdParty ORDER BY Name'
    Check 'B15 third party: the two other-tenant service principals; Fabrikam has 2 admin-consented scopes and 1 application permission' ($tp.Count -eq 2 -and $tp[1].Name -eq 'Fabrikam CRM' -and [int]$tp[1].AdminConsented -eq 2 -and [int]$tp[1].ApplicationPermissions -eq 1) (Names $tp 'Name')

    # ================================================================ C  one load: the views that need two are empty, the others work
    $k1 = (Q $one 'SELECT * FROM App_Counter')[0]
    Check 'C1 one load: counters work' ([int]$k1.Applications -eq 5 -and [int]$k1.ServicePrincipals -eq 8)
    Check 'C1 one load: App_Change empty' ((N $one 'SELECT COUNT(*) AS N FROM App_Change') -eq 0)

    # ================================================================ D  the optional sign-in feed is absent
    $r = Install $nosi
    Check 'D1 without the sign-in feed the report installs and every view is readable (the empty sign-in table is made at install)' ($r.Code -eq 0 -and $r.Output -match ('views=' + $created.Count + ' notReadable=0') -and $r.Output -match 'landingTable=Entra_AppSignInActivity ') $r.Output
    $bad = @()
    foreach ($v in $created) { try { $null = Q $nosi "SELECT * FROM $v LIMIT 5" } catch { $bad += $v } }
    Check 'D1 every view answers, App_Unused and App_UnusedCounter too' ($bad.Count -eq 0) ($bad -join ',')
    $k = (Q $nosi 'SELECT * FROM App_Counter')[0]
    Check 'D1 the counters do not depend on the sign-in feed' ([int]$k.Applications -eq 5)
    # the optional feed that never ran (a tenant without the licence): its table was made empty at install (landing-tables.txt), so the view reads and says "No data"


    $sd = Q $nosi 'SELECT DISTINCT Status FROM App_Unused'
    Check 'D2 App_Unused says "No data" for every application there' ($sd.Count -eq 1 -and $sd[0].Status -eq 'No data') (Names $sd 'Status')
    $uc = (Q $nosi 'SELECT SignInData, Unused FROM App_UnusedCounter')[0]
    Check 'D2 App_UnusedCounter: SignInData "No data", Unused empty' ($uc.SignInData -eq 'No data' -and $null -eq $uc.Unused)

    # ================================================================ F  landing-tables.txt: every view reads on a store where no feed has ever run
    # The declaration cannot rot: a view that reads a landing column that is not declared here makes the view unreadable on the empty store.
    $empty = Join-Path $tmp 'empty\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $empty)
    $r = Install $empty
    Check 'F1 installs on a completely empty store (no feed, no table): every view readable' ($r.Code -eq 0 -and $r.Output -match ('views=' + $created.Count + ' notReadable=0')) $r.Output
    $bad = @(); foreach ($v in $created) { try { $null = Q $empty "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    Check 'F1 every view can be read (SELECT * FROM view) on the empty store' ($bad.Count -eq 0) ($bad -join '; ')
    $landed = @([regex]::Matches(($sqlText -split "`n" | ForEach-Object { $_ -replace '--.*$', '' }) -join "`n", '\b(Entra_[A-Za-z0-9]+?)(?:_Current)?\b(?=\s|\)|,|;|$)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    $declTables = @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\apps\landing-tables.txt')), '(?m)^(Entra_\w+)\s*:') | ForEach-Object { $_.Groups[1].Value } | Sort-Object)
    Check 'F2 every Entra_* table views.sql names is declared in landing-tables.txt, and every declared one is read' ((@($landed | Where-Object { $declTables -notcontains $_ }).Count -eq 0) -and (@($declTables | Where-Object { $landed -notcontains $_ }).Count -eq 0)) "read-not-declared=$(@($landed | Where-Object { $declTables -notcontains $_ }) -join ',') declared-not-read=$(@($declTables | Where-Object { $landed -notcontains $_ }) -join ',')"
    $ph = N $empty "SELECT COUNT(*) AS N FROM Meta WHERE ""Key"" LIKE 'LandingPlaceholder:%'"
    Check 'F3 every declared table is an empty placeholder after that install, none is registered for a feed' ($ph -eq $declTables.Count -and (N $empty 'SELECT COUNT(*) AS N FROM FeedTable') -eq 0) "placeholders=$ph declared=$($declTables.Count)"
    $nosiDb = Join-Path $tmp 'nosi2\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $nosiDb)
    Check 'F4 the guard works: a declaration without a column a view reads is found (Entra_AppSignInActivity.LastSignInDateTime removed from a copy)' $(
        $copy = Join-Path $tmp 'rot'; $null = New-Item -ItemType Directory -Force -Path (Join-Path $copy 'apps')
        Copy-Item (Join-Path $root 'reports\apps\views.sql') (Join-Path $copy 'apps')
        Copy-Item (Join-Path $root 'reports\apps\setup-tables.txt') (Join-Path $copy 'apps')
        [IO.File]::WriteAllText((Join-Path $copy 'apps\landing-tables.txt'), (([IO.File]::ReadAllText((Join-Path $root 'reports\apps\landing-tables.txt'))) -replace 'LastSignInDateTime, ', ''))
        $cfgR = Join-Path $copy 'mgg.json'
        @{ database = $nosiDb; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs'); reports = $copy } } | ConvertTo-Json | Set-Content -LiteralPath $cfgR -Encoding utf8
        $o = & pwsh -NoProfile -File $installer -ConfigPath $cfgR -Report apps 2>&1 | Out-String
        $o -match 'notReadable=[1-9]' -and $o -match 'LastSignInDateTime')

    # ================================================================ E  performance shape: joins on key columns
    $badJoin = @([regex]::Matches($sqlText, '(?i)\bON\s+[^\n;]*lower\([^)]*\)\s*=\s*lower\(') | ForEach-Object { $_.Value })
    Check 'E1 no join compares two lower() expressions (the slow shape of the first licence drift view)' ($badJoin.Count -eq 0) ($badJoin -join ' | ')
    # ================================================================ Z  one "today": every age counts from the data date of the pack, never from the clock (tests\Test-NoClock.ps1 scans the views for the clock; this reads them)
    # A copy of the store whose loads are all 100 days earlier: the data date moves back 100 days, the clock does not.
    $shiftDb = Join-Path (Split-Path -Parent $two) 'shift100.db'; Copy-Item -LiteralPath $two -Destination $shiftDb -Force
    $s0 = Open-MggStore -Path $shiftDb -DriverPath $DriverPath
    try { $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE ""Load"" SET StartedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', StartedUtc, '-100 days'), EndedUtc = strftime('%Y-%m-%dT%H:%M:%SZ', EndedUtc, '-100 days')" } finally { Close-MggStore -Store $s0 }    $oc = @{}; foreach ($r in (Q $two 'SELECT HolderId || ''|'' || COALESCE(KeyId, '''') || ''|'' || COALESCE(EndDateTime, '''') AS K, DaysToExpiry FROM App_Credential WHERE DaysToExpiry IS NOT NULL')) { $oc[[string]$r.K] = [int]$r.DaysToExpiry }
    $sc = (Q $shiftDb 'SELECT HolderId || ''|'' || COALESCE(KeyId, '''') || ''|'' || COALESCE(EndDateTime, '''') AS K, DaysToExpiry FROM App_Credential WHERE DaysToExpiry IS NOT NULL')
    Check 'Z1 App_Credential.DaysToExpiry counts from the data date: with every load 100 days earlier every credential has 100 days more (not the same, as the clock would give)' ($sc.Count -gt 5 -and $sc.Count -eq $oc.Count -and @($sc | Where-Object { [int]$_.DaysToExpiry -ne $oc[[string]$_.K] + 100 }).Count -eq 0) "$($sc.Count) rows"
    Check 'Z2 control: the credential that ended 10 days ago is Expired in the store and not yet expired in the copy whose data date is 100 days earlier (Expired follows the data date)' ((N $two "SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1") -gt 0 -and (N $shiftDb "SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1") -lt (N $two "SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1")) ("{0} / {1}" -f (N $two "SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1"), (N $shiftDb "SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1"))
    # ================================================================ O  one owner count: people only, the applications counted apart, "owned by an application" is a state not a zero
    $oso = Q $two "SELECT Name, Owners, PeopleOwners, ServicePrincipalOwners, OwnedThrough, OwnerStatus FROM App_OwnerStatus WHERE HolderKind = 'Application' ORDER BY Name"
    $payroll = @($oso | Where-Object { $_.Name -eq 'Contoso Payroll' })[0]
    Check 'O1 Payroll has two owners of two kinds: Owners 2 = PeopleOwners 1 + ServicePrincipalOwners 1, OwnedThrough People and applications' ([int]$payroll.Owners -eq 2 -and [int]$payroll.PeopleOwners -eq 1 -and [int]$payroll.ServicePrincipalOwners -eq 1 -and $payroll.OwnedThrough -ceq 'People and applications') ($payroll | ConvertTo-Json -Compress)
    $own2 = Join-Path (Split-Path -Parent $two) 'ownedby.db'; Copy-Item -LiteralPath $two -Destination $own2 -Force
    $s0 = Open-MggStore -Path $own2 -DriverPath $DriverPath
    try {
        $null = Invoke-MggNonQuery -Store $s0 -Sql "UPDATE Entra_ApplicationOwner SET OwnerType = 'servicePrincipal' WHERE ApplicationId IN (SELECT Id FROM Entra_Application WHERE DisplayName = 'Contoso Reports')"
        $null = @(Update-MggKeptResults -Store $s0 -Report apps -Force)
    } finally { Close-MggStore -Store $s0 }
    $rp = (Q $own2 "SELECT Owners, PeopleOwners, OwnedThrough, OwnerStatus FROM App_OwnerStatus WHERE HolderKind = 'Application' AND Name = 'Contoso Reports'")[0]
    Check 'O2 control: Reports owned by an application only is OWNED (OwnedThrough Applications only, OwnerStatus not No owner), PeopleOwners 0, and it has no row in App_Ownership (no person to give a row to)' ([int]$rp.Owners -eq 1 -and [int]$rp.PeopleOwners -eq 0 -and $rp.OwnedThrough -ceq 'Applications only' -and $rp.OwnerStatus -cne 'No owner' -and (N $own2 "SELECT COUNT(*) AS N FROM App_Ownership WHERE ObjectName = 'Contoso Reports'") -eq 0) ($rp | ConvertTo-Json -Compress)
}
finally { try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { } }

Write-Host ''
Write-Host "Test-AppReport: $script:pass passed, $script:fail failed"
exit $script:fail
