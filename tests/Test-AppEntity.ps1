<#
.SYNOPSIS  Tests of the apps pack's entity, owner, client and detail views (reports\apps\views.sql): App_ObjectEntity (every rule and every precedence), App_Entity, App_Owner, App_Client / AppKey,
           the unknown-client rule, App_ActionDetail, App_CoverageRule, AppLabel.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\AppsFixture.ps1, reports\apps\*, reports\identity\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
Optional -DemoDb <path>: also proves the AppKey properties on that (demo) store, read-only.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb)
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
. (Join-Path $PSScriptRoot 'EntityFixture.ps1')
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-appent-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'
$db = Join-Path $tmp 'apps.db'

function Install([string]$Report) {
    $cfg = Join-Path $tmp 'mgg.json'
    @{ database = $db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report $Report 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Text, [string]$Path = $db) { $s = Open-MggStore -Path $Path -DriverPath $DriverPath -ReadOnly; try { Invoke-MggQuery -Store $s -Sql $Text } finally { Close-MggStore -Store $s } }
function N([string]$Text) { [int](Q $Text)[0].N }
function Exec([string[]]$Sql) { $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s } }
function Csv([string]$Name, [string]$Text) {
    $f = Join-Path $tmp "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f } finally { Close-MggStore -Store $s }
}
function Settings([string]$Pairs = '') { Csv 'EntitySetting' ("Name,Value`r`n" + (($Pairs -split ';' | Where-Object { $_ } | ForEach-Object { $_ -replace '=', ',' }) -join "`r`n") + "`r`n") }
function Refresh { $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Report apps -Force) } finally { Close-MggStore -Store $s } }
# the entity row of an object by name (the SELECT behind the kept table, so a change shows at once)
function Ent([string]$Name, [string]$Type = 'Application') { (Q "SELECT * FROM App_ObjectEntity__src WHERE ObjectName = '$Name' AND ObjectType = '$Type'")[0] }
function Show($r) { if ($r) { "$($r.Entity) | $($r.Confidence) | $($r.Source) | $($r.Detail)" } else { '(no row)' } }
# the directory users: a real load of the users feed (a placeholder table has no rows in its _Current view); -Rows $null lands an empty load (no users)
function Land-Users($Rows) {
    $s = Open-MggStore -Path $db -DriverPath $DriverPath
    try {
        $c = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-users.ps1') -Connectors 'graph'
        if (-not (Get-MggFeed -Store $s -Name 'graph-users' -ErrorAction SilentlyContinue)) { $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; Description = $c.Description; Indexes = @($c.Indexes) }; if ($c.Identity) { $reg.Identity = $c.Identity }; Register-MggFeed @reg }
        $when = [datetime]::UtcNow.AddSeconds(-($script:landSeq++))
        $id = Start-MggLoad -Store $s -Feed 'graph-users' -NowUtc $when
        if (@($Rows).Count -gt 0) { $null = Write-MggRows -Store $s -Table 'Entra_User' -Rows ([System.Collections.IDictionary[]]@($Rows)) -LoadId $id -NowUtc $when }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
        $null = Update-MggCurrentView -Store $s -Feed 'graph-users'
    } finally { Close-MggStore -Store $s }
}
$script:landSeq = 100
$a = @{}; 1..5 | ForEach-Object { $a[$_] = Fx-Id 'a0' $_ }       # applications of the fixture: 1 Portal 2 Payroll 3 Legacy 4 Reports 5 Mobile (ids as in AppsFixture.ps1)
$ownerLoad = 0

try {
    New-AppsFixture -Path $db -Loads 2 -DriverPath $DriverPath
    $r = Install 'apps'
    Check 'A1 the apps report installs on the fixture and every view is readable' ($r.Code -eq 0 -and $r.Output -match 'notReadable=0') $r.Output
    Check 'A2 Mgg_ObjectEntity gains rows of pack apps (applications and service principals of this tenant), none of Microsoft or another tenant by default' `
        ((N "SELECT COUNT(*) AS N FROM Mgg_ObjectEntity WHERE Pack = 'apps'") -eq 10 -and (N "SELECT COUNT(*) AS N FROM Mgg_ObjectEntity WHERE Pack = 'apps' AND ObjectName IN ('Microsoft Graph', 'Fabrikam CRM', 'Adatum Tool')") -eq 0) `
        (Q "SELECT ObjectType, ObjectName FROM Mgg_ObjectEntity WHERE Pack = 'apps'" | ForEach-Object { $_.ObjectName }) -join ','
    $cols = @((Q 'SELECT name FROM pragma_table_info(''App_ObjectEntity'')') | ForEach-Object { $_.name }) -join ','
    Check 'A3 App_ObjectEntity has the nine contract columns, then EntityGroupLabel, EntityLabel' ($cols -eq 'Pack,ObjectType,ObjectKey,ObjectName,Entity,EntityGroup,Confidence,Source,Detail,EntityGroupLabel,EntityLabel') $cols

    # the map and the people (Entra_User is the empty placeholder the install made: rows are written to it directly)
    $uid = { param($n) 'e0000000-0000-0000-0000-{0:D12}' -f $n }
    Land-Users @((Ent-User (& $uid 1) 'finance1@contoso.com' 'user 1' 'Finance'), (Ent-User (& $uid 2) 'finance2@contoso.com' 'user 2' 'Finance'), (Ent-User (& $uid 3) 'sales3@contoso.com' 'user 3' 'Sales' 'Member' $null 0), (Ent-User (& $uid 4) 'sales4@contoso.com' 'user 4' 'Sales'), (Ent-User (& $uid 5) 'proc5@contoso.com' 'user 5' 'Procurement'), (Ent-User (& $uid 6) 'finance6@contoso.com' 'user 6' 'Finance'))
    $ri = Install 'identity'
    Csv 'EntityMap' "Kind,Value,Entity`r`nUserAttribute,Finance,Finance`r`nUserAttribute,Sales,Sales`r`n"
    Csv 'Entity' "Entity,EntityGroup`r`nFinance,Corporate`r`nSales,Commercial`r`n"
    Settings ''
    $e = Ent 'Contoso Portal'
    Check 'B1 sole owner (Portal: ada, Finance): the owner''s entity, 3 Inherited, group from Setup_Entity, Detail says one owner only: verify' ($e.Entity -eq 'Finance' -and $e.EntityGroup -eq 'Corporate' -and $e.Confidence -eq '3 Inherited' -and $e.Source -eq 'Owners (sole owner)' -and $e.Detail -like 'one owner only: verify; sole counted owner*') (Show $e)
    $e = Ent 'Contoso Payroll'
    Check 'B1 a service principal owner does not vote and is in the not counted number (Payroll: bob + one service principal)' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '3 Inherited' -and $e.Detail -like '*1 not counted') (Show $e)
    $e = Ent 'Contoso Legacy Tool'
    Check 'B2 visited, no owner: 7 Unknown, Source No owner (not "owners not collected")' ($null -eq $e.Entity -and $e.Confidence -eq '7 Unknown' -and $e.Source -eq 'No owner') (Show $e)
    $e = Ent 'Contoso Mobile'
    Check 'B3 owners not collected: 7 Unknown, Source and Detail say so' ($null -eq $e.Entity -and $e.Confidence -eq '7 Unknown' -and $e.Source -eq 'Owners not collected' -and $e.Detail -like 'owners not collected*') (Show $e)
    $e = Ent 'Contoso Reports'
    Check 'B4 a disabled owner counts by default (CountDisabled 1): Sales, sole owner' ($e.Entity -eq 'Sales' -and $e.Confidence -eq '3 Inherited') (Show $e)
    Settings 'CountDisabled=0'
    $e = Ent 'Contoso Reports'
    Check 'B4 CountDisabled = 0: the disabled owner does not vote: 7 Unknown, no owner with an entity' ($null -eq $e.Entity -and $e.Confidence -eq '7 Unknown' -and $e.Source -eq 'No owner with an entity') (Show $e)
    Settings ''

    # a service principal of an app registered here shares the owners of the application
    $esp = Ent 'Contoso Portal' 'Service principal'
    Check 'B5 the service principal of Portal has the same entity as its application (one set of owners)' ($esp.Entity -eq 'Finance' -and $esp.Confidence -eq '3 Inherited') (Show $esp)

    # more owners: Legacy gets ada, bob (Finance) and dan (Sales)
    $ownerLoad = [int](Q 'SELECT MAX(_LoadId) AS N FROM Entra_ApplicationOwner')[0].N
    $own = { param($app, $n, $dis = 1) "INSERT INTO Entra_ApplicationOwner (_LoadId, _ItemKey, _CollectedUtc, ApplicationId, OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled) VALUES ($ownerLoad, '$app', '2026-01-01T00:00:00Z', '$app', 'e0000000-0000-0000-0000-{0:D12}', 'user', 'o$n', 'o$n@contoso.com', $dis)" -f $n }
    Exec @((& $own $a[3] 1), (& $own $a[3] 2), (& $own $a[3] 4))
    $e = Ent 'Contoso Legacy Tool'
    Check 'C1 several owners, one entity has more than half: 4 By majority, Detail has the counts' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority' -and $e.Source -eq 'Owners' -and $e.Detail -eq 'Finance 2 of 3 counted (67%)') (Show $e)
    Settings 'MajorityMinShare=70'
    $e = Ent 'Contoso Legacy Tool'
    Check 'C2 the share setting is the one of the groups: 67% is not above 70%: 6 Unmapped (owners with an entity, no majority), Detail says no majority' ($null -eq $e.Entity -and $e.Confidence -eq '6 Unmapped' -and $e.Detail -like 'no majority: Finance 2 of 3 counted (67%)*') (Show $e)
    Settings 'MajorityMode=Plurality;MajorityMinShare=0'
    $e = Ent 'Contoso Legacy Tool'
    Check 'C2 Plurality: the highest count wins' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority') (Show $e)
    Settings ''
    Exec @("DELETE FROM Entra_ApplicationOwner WHERE _ItemKey = '$($a[3])' AND OwnerId LIKE '%02'")                                     # ada (Finance) and dan (Sales) left: a tie
    $e = Ent 'Contoso Legacy Tool'
    Check 'C3 a tie is never decided: 6 Unmapped, Detail says between which' ($null -eq $e.Entity -and $e.Confidence -eq '6 Unmapped' -and $e.Detail -like 'tie between Finance and Sales*') (Show $e)
    Settings 'AppEntityMinOwners=3'
    Exec @("INSERT INTO Entra_ApplicationOwner (_LoadId, _ItemKey, _CollectedUtc, ApplicationId, OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled) VALUES ($ownerLoad, '$($a[3])', '2026-01-01T00:00:00Z', '$($a[3])', 'e0000000-0000-0000-0000-000000000006', 'user', 'o6', 'o6@contoso.com', 1)")
    Exec @("DELETE FROM Entra_ApplicationOwner WHERE _ItemKey = '$($a[3])' AND OwnerId LIKE '%04'")                                    # ada, eve (Finance): 2 of 2, below the minimum of 3
    $e = Ent 'Contoso Legacy Tool'
    Check 'C4 AppEntityMinOwners: two owners with a minimum of 3: 6 Unmapped, Detail says only 2 owners counted, minimum 3' ($e.Confidence -eq '6 Unmapped' -and $e.Detail -like 'only 2 owners counted, minimum 3*') (Show $e)
    Settings 'AppEntitySoleOwner=0;AppEntityMinOwners=1'
    $e = Ent 'Contoso Portal'
    Check 'C5 AppEntitySoleOwner = 0: one owner is judged like a majority (1 of 1): 4 By majority' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '4 By majority') (Show $e)
    Settings ''
    # an owner whose department the map does not know has no entity: Procurement
    Exec @("DELETE FROM Entra_ApplicationOwner WHERE _ItemKey = '$($a[3])'", "INSERT INTO Entra_ApplicationOwner (_LoadId, _ItemKey, _CollectedUtc, ApplicationId, OwnerId, OwnerType, DisplayName, UserPrincipalName, AccountEnabled) VALUES ($ownerLoad, '$($a[3])', '2026-01-01T00:00:00Z', '$($a[3])', 'e0000000-0000-0000-0000-000000000005', 'user', 'o5', 'o5@contoso.com', 1)")
    $e = Ent 'Contoso Legacy Tool'
    Check 'C6 the only owner has an entity the map does not know: no entity, 7 Unknown, Source No owner with an entity (kept apart from Unmapped)' ($null -eq $e.Entity -and $e.Confidence -eq '7 Unknown' -and $e.Source -eq 'No owner with an entity') (Show $e)
    Exec @("DELETE FROM Entra_ApplicationOwner WHERE _ItemKey = '$($a[3])'")

    # precedence: owners < name < exception
    Csv 'EntityMap' "Kind,Value,Entity`r`nUserAttribute,Finance,Finance`r`nUserAttribute,Sales,Sales`r`nAppNamePrefix,Contoso Portal,Operations`r`nAppNameContains,oso payroll,Sales`r`nAppNamePrefix,Contoso,Legal`r`nNamePrefix,Contoso Re,Research`r`n"
    $e = Ent 'Contoso Portal'
    Check 'D1 a name prefix beats the owners: Operations, 5 By name, Source Name prefix' ($e.Entity -eq 'Operations' -and $e.Confidence -eq '5 By name' -and $e.Source -eq 'Name prefix' -and $e.Detail -eq 'name starts with contoso portal') (Show $e)
    $e = Ent 'Contoso Payroll'
    Check 'D2 a pattern (contains, case ignored) is a name rule too; the longest value wins over the shorter prefix "Contoso": Sales, Source Name pattern' ($e.Entity -eq 'Sales' -and $e.Confidence -eq '5 By name' -and $e.Source -eq 'Name pattern') (Show $e)
    $e = Ent 'Contoso Reports'
    Check 'D3 the group kind NamePrefix is ignored for applications by default: Reports matches only the app prefix "Contoso" (Legal)' ($e.Entity -eq 'Legal' -and $e.Confidence -eq '5 By name') (Show $e)
    Settings 'AppEntityGroupPrefixes=1'
    $e = Ent 'Contoso Reports'
    Check 'D3 AppEntityGroupPrefixes = 1: NamePrefix "Contoso Re" now counts and is the longer match: Research' ($e.Entity -eq 'Research' -and $e.Source -eq 'Name prefix') (Show $e)
    Settings ''
    Csv 'EntityException' ("ObjectType,ObjectKey,Entity,DecidedBy,DecidedOn,Note`r`nApplication,$($a[1]),Finance,B. Example,2026-01-02,decided by hand`r`n" +
                           "App,$(Fx-Id 'a1' 2),IT,B. Example,2026-01-03,both objects of the app`r`nServicePrincipal,$(Fx-Id 's0' 3),Legal,B. Example,2026-01-04,the service principal only`r`n")
    $e = Ent 'Contoso Portal'
    Check 'D4 an exception beats the name and the owners: 1 Set explicitly, Source and Detail say who' ($e.Entity -eq 'Finance' -and $e.Confidence -eq '1 Set explicitly' -and $e.Source -eq 'Setup_EntityException' -and $e.Detail -like 'decided by B. Example on 2026-01-02*') (Show $e)
    $e1 = Ent 'Contoso Payroll'; $e2 = Ent 'Contoso Payroll' 'Service principal'
    Check 'D5 ObjectType App with the application id (AppId) decides the application and its service principal' ($e1.Entity -eq 'IT' -and $e2.Entity -eq 'IT' -and $e1.Confidence -eq '1 Set explicitly') ((Show $e1) + ' / ' + (Show $e2))
    $e1 = Ent 'Contoso Reports'; $e2 = Ent 'Contoso Reports' 'Service principal'
    Check 'D6 ObjectType ServicePrincipal with the object id decides that object only (the application keeps its name rule)' ($e2.Entity -eq 'Legal' -and $e2.Confidence -eq '1 Set explicitly' -and $e1.Confidence -eq '5 By name') ((Show $e1) + ' / ' + (Show $e2))
    Csv 'EntityException' ("ObjectType,ObjectKey,Entity,DecidedBy,DecidedOn,Note`r`nApplication,$($a[1]),Finance,B. Example,2026-01-02,old`r`nApplication,$($a[1]),Sales,B. Example,2026-02-02,newer`r`n")
    Check 'D7 two exceptions for one object: the later DecidedOn counts' ((Ent 'Contoso Portal').Entity -eq 'Sales') (Show (Ent 'Contoso Portal'))
    Csv 'EntityException' "ObjectType,ObjectKey,Entity,DecidedBy,DecidedOn,Note`r`n"
    Csv 'EntityMap' "Kind,Value,Entity`r`nUserAttribute,Finance,Finance`r`nUserAttribute,Sales,Sales`r`n"

    # other tenants
    Settings 'AppEntityForOtherTenant=1'
    $rows = @(Q "SELECT ObjectName, Confidence FROM App_ObjectEntity__src WHERE ObjectName IN ('Microsoft Graph', 'Fabrikam CRM', 'Adatum Tool')")
    Check 'E1 AppEntityForOtherTenant = 1: Microsoft and other-tenant service principals get a row too (Unknown here: no owners read)' ($rows.Count -eq 3 -and @($rows | Where-Object { $_.Confidence -ne '7 Unknown' }).Count -eq 0) (($rows | ForEach-Object { "$($_.ObjectName):$($_.Confidence)" }) -join ',')
    Settings ''

    # App_Entity and the contract rows after a refresh of the kept tables
    Refresh
    $ae = @(Q 'SELECT * FROM App_Entity')
    Check 'F1 App_Entity has one row per app of App_Inventory' ($ae.Count -eq (N 'SELECT COUNT(*) AS N FROM App_Inventory') -and (N 'SELECT COUNT(DISTINCT AppKey) AS N FROM App_Entity') -eq $ae.Count)
    $p = $ae | Where-Object { $_.Name -eq 'Contoso Portal' }; $m = $ae | Where-Object { $_.Name -eq 'Contoso Mobile' }; $l = $ae | Where-Object { $_.Name -eq 'Contoso Legacy Tool' }; $g = $ae | Where-Object { $_.Name -eq 'Microsoft Graph' }
    Check 'F2 EntityLabel: the entity when there is one; "Unknown (owners not collected)", "Unknown (no owner)"; "Not in scope" for an app with no row' `
        ($p.EntityLabel -eq 'Finance' -and $m.EntityLabel -eq 'Unknown (owners not collected)' -and $l.EntityLabel -eq 'Unknown (no owner)' -and $g.EntityLabel -like 'Not in scope*' -and $p.EntityConfidence -eq '3 Inherited') ("$($p.EntityLabel)/$($m.EntityLabel)/$($l.EntityLabel)/$($g.EntityLabel)")
    Check 'F3 the kept App_ObjectEntity gives the same rows as its SELECT' ((N 'SELECT COUNT(*) AS N FROM (SELECT * FROM App_ObjectEntity EXCEPT SELECT * FROM App_ObjectEntity__src)') -eq 0 -and (N 'SELECT COUNT(*) AS N FROM App_ObjectEntity') -eq (N 'SELECT COUNT(*) AS N FROM App_ObjectEntity__src'))

    # the identity pack's user entity is the same as the copy of this pack
    Check 'G0 the identity pack installs on the same store (placeholder users table of the full column list)' ($ri.Code -eq 0 -and $ri.Output -match 'notReadable=0') $ri.Output
    $s = Open-MggStore -Path $db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Report identity -Force) } finally { Close-MggStore -Store $s }
    $diff = N 'SELECT COUNT(*) AS N FROM App_UserEntity u LEFT JOIN Identity_ObjectEntity i ON i.ObjectKey = u.UserKey WHERE COALESCE(u.Entity, '''') <> COALESCE(i.Entity, '''')'
    Check 'G1 App_UserEntity (the copy in this pack) agrees with Identity_ObjectEntity on every user' ($diff -eq 0 -and (N 'SELECT COUNT(*) AS N FROM App_UserEntity') -eq 6) "differences: $diff"

    # no directory users: the entity dimension is not there
    Land-Users @()
    $e = Ent 'Contoso Portal'
    Check 'H1 no users landed: owners cannot be resolved: 7 Unknown, Source Entity dimension not installed, Detail says so' ($null -eq $e.Entity -and $e.Confidence -eq '7 Unknown' -and $e.Source -eq 'Entity dimension not installed' -and $e.Detail -like 'entity dimension not installed*') (Show $e)
    $e = Ent 'Contoso Mobile'
    Check 'H2 ...but "owners not collected" and "no owner" keep their own words' ($e.Source -eq 'Owners not collected' -and (Ent 'Contoso Legacy Tool').Source -eq 'No owner') (Show $e)
    Csv 'EntityMap' "Kind,Value,Entity`r`nAppNamePrefix,Contoso Portal,Operations`r`n"
    Check 'H3 a name rule still decides without users' ((Ent 'Contoso Portal').Entity -eq 'Operations') (Show (Ent 'Contoso Portal'))
    Refresh
    Check 'H4 App_Entity says "entity dimension not installed" for them and stays readable' ((N "SELECT COUNT(*) AS N FROM App_Entity WHERE EntityLabel = 'entity dimension not installed'") -ge 1 -and (N 'SELECT COUNT(*) AS N FROM App_ActionDetail') -ge 0)
    Csv 'EntityMap' "Kind,Value,Entity`r`nUserAttribute,Finance,Finance`r`n"

    # ---- App_Owner
    $ow = @(Q 'SELECT * FROM App_Owner')
    $oc = @((Q 'SELECT name FROM pragma_table_info(''App_Owner'')') | ForEach-Object { $_.name }) -join ','
    Check 'I1 App_Owner columns' ($oc.StartsWith('AppId,ObjectType,ObjectId,Name,OwnerId,OwnerType,OwnerName,OwnerUserPrincipalName,OwnerState,OwnerCount,IsSoleOwner,OwnerStatus')) $oc
    $pay = @($ow | Where-Object { $_.Name -eq 'Contoso Payroll' -and $_.ObjectType -eq 'Application' })
    Check 'I2 people and service principal owners both have a row (Payroll: bob and Contoso Automation), OwnerCount 1 (the people: the application that owns it is counted apart), not sole, Has owner' ($pay.Count -eq 2 -and @($pay | Where-Object { $_.OwnerType -eq 'servicePrincipal' }).Count -eq 1 -and @($pay | Where-Object { $_.OwnerCount -ne 1 -or $_.IsSoleOwner -ne 0 -or $_.OwnerStatus -ne 'Has owner' }).Count -eq 0)
    $por = @($ow | Where-Object { $_.Name -eq 'Contoso Portal' -and $_.ObjectType -eq 'Application' })
    Check 'I3 sole owner: IsSoleOwner 1, OwnerState Active' ($por.Count -eq 1 -and $por[0].IsSoleOwner -eq 1 -and $por[0].OwnerState -eq 'Active' -and $por[0].OwnerUserPrincipalName -eq 'ada@contoso.com')
    $rep = @($ow | Where-Object { $_.Name -eq 'Contoso Reports' -and $_.ObjectType -eq 'Application' })
    Check 'I4 all owners disabled: OwnerState Disabled, OwnerStatus All owners disabled' ($rep.Count -eq 1 -and $rep[0].OwnerState -eq 'Disabled' -and $rep[0].OwnerStatus -eq 'All owners disabled')
    $mob = @($ow | Where-Object { $_.Name -eq 'Contoso Mobile' -and $_.ObjectType -eq 'Application' }); $leg = @($ow | Where-Object { $_.Name -eq 'Contoso Legacy Tool' -and $_.ObjectType -eq 'Application' })
    Check 'I5 Not collected and No owner are told apart: one row each with no owner, OwnerStatus Not collected / No owner, OwnerCount 0' `
        ($mob.Count -eq 1 -and $mob[0].OwnerStatus -eq 'Not collected' -and $null -eq $mob[0].OwnerId -and $leg.Count -eq 1 -and $leg[0].OwnerStatus -eq 'No owner' -and $leg[0].OwnerCount -eq 0) "$($mob[0].OwnerStatus)/$($leg[0].OwnerStatus)"

    # ---- OwnerLabel: never NULL, the ownerless row says its status in words, two owners with one display name are told apart
    $ow = @(Q 'SELECT * FROM App_Owner')
    $ocl = @((Q 'SELECT name FROM pragma_table_info(''App_Owner'')') | ForEach-Object { $_.name })
    Check 'I6 OwnerLabel is a column of App_Owner (the columns after it are the person attributes and OwnerPrincipalKind, appended later) and is never NULL or empty' ($ocl -contains 'OwnerLabel' -and $ocl[15] -eq 'OwnerLabel' -and $ow.Count -gt 0 -and @($ow | Where-Object { -not $_.OwnerLabel }).Count -eq 0)
    $words = @{ 'Not collected' = 'Owners not collected'; 'No owner' = 'No owner'; 'Not found' = 'Object not found (owners not read)' }
    $nr = @($ow | Where-Object { -not $_.OwnerId })
    Check 'I6 the row without an owner carries the words of its OwnerStatus' ($nr.Count -gt 0 -and @($nr | Where-Object { $words[[string]$_.OwnerStatus] -ne $_.OwnerLabel }).Count -eq 0) (($nr | ForEach-Object { "$($_.OwnerStatus)=$($_.OwnerLabel)" } | Sort-Object -Unique) -join ' ; ')
    Check 'I6 a service principal owner reads "name (application)", a person their name' (@($ow | Where-Object { $_.OwnerType -eq 'servicePrincipal' -and $_.OwnerLabel -notlike '* (application*)' }).Count -eq 0 -and @($ow | Where-Object { $_.OwnerType -eq 'user' -and $_.OwnerLabel -like '* (application*' }).Count -eq 0)
    $two = @(Q "SELECT DISTINCT OwnerId, DisplayName FROM Entra_ApplicationOwner WHERE OwnerType = 'user' AND OwnerId IS NOT NULL ORDER BY OwnerId LIMIT 2")
    if ($two.Count -eq 2) {
        Exec @("UPDATE Entra_ApplicationOwner SET DisplayName = 'Same Name' WHERE OwnerId IN ('$($two[0].OwnerId)', '$($two[1].OwnerId)')"); Refresh
        $sn = @(Q "SELECT DISTINCT OwnerId, OwnerLabel FROM App_Owner WHERE ObjectType = 'Application' AND OwnerId IN ('$($two[0].OwnerId)', '$($two[1].OwnerId)')")
        Check 'I6 two owners with the same display name get different labels, the sign-in name or short id in brackets' ($sn.Count -eq 2 -and $sn[0].OwnerLabel -ne $sn[1].OwnerLabel -and @($sn | Where-Object { $_.OwnerLabel -notlike 'Same Name (*)' }).Count -eq 0) (($sn | ForEach-Object { $_.OwnerLabel }) -join ' | ')
        foreach ($t in $two) { Exec @("UPDATE Entra_ApplicationOwner SET DisplayName = $(if ($null -eq $t.DisplayName) { 'NULL' } else { "'" + ($t.DisplayName -replace "'", "''") + "'" }) WHERE OwnerId = '$($t.OwnerId)'") }
        Refresh
    } else { Check 'I6 the fixture has two person owners' $false }
    Check 'I6 every object of App_OwnerStatus is in App_Owner with the same OwnerStatus (a report never re-derives it)' ((N 'SELECT COUNT(*) AS N FROM App_OwnerStatus s WHERE NOT EXISTS (SELECT 1 FROM App_Owner o WHERE o.ObjectId = s.ObjectId AND o.OwnerStatus = s.OwnerStatus)') -eq 0)
    Exec @("UPDATE Entra_ApplicationOwner SET AccountEnabled = NULL WHERE _ItemKey = '$($a[1])'")
    Check 'I7 an owner whose state the call did not give is "Not known"' ((Q "SELECT OwnerState FROM App_Owner WHERE ObjectId = '$($a[1])'")[0].OwnerState -eq 'Not known')

    # ---- unknown clients
    $sp = @{}; 1..8 | ForEach-Object { $sp[$_] = Fx-Id 's0' $_ }
    $ghost = 'deadbeef-0000-0000-0000-00000000aaaa'; $ghost2 = 'cafe0000-0000-0000-0000-00000000bbbb'
    $gl = [int](Q 'SELECT MAX(_LoadId) AS N FROM Entra_OAuth2Grant')[0].N; $rl = [int](Q 'SELECT MAX(_LoadId) AS N FROM Entra_DirectoryRoleAssignment')[0].N
    $roleId = (Q 'SELECT Id FROM Entra_DirectoryRoleDefinition_Current LIMIT 1')[0].Id
    Exec @("INSERT INTO Entra_OAuth2Grant (_LoadId, _CollectedUtc, id, clientId, consentType, resourceId, scope) VALUES ($gl, '2026-01-01T00:00:00Z', 'g-ghost-1', '$ghost', 'AllPrincipals', '$($sp[5])', ' User.Read Mail.Read')",
           "INSERT INTO Entra_DirectoryRoleAssignment (_LoadId, _CollectedUtc, Id, PrincipalId, RoleDefinitionId, DirectoryScopeId, PrincipalType, PrincipalDisplayName) VALUES ($rl, '2026-01-01T00:00:00Z', 'ra-ghost-1', '$ghost2', '$roleId', '/', 'servicePrincipal', 'Old Tool')")
    Refresh
    $pm = @(Q "SELECT * FROM App_Permission WHERE ClientServicePrincipalId = '$ghost'"); $dr = @(Q "SELECT * FROM App_DirectoryRole WHERE PrincipalId = '$ghost2'")
    Check 'J1 a grant of a client that is not in the inventory: ClientKnown 0, no AppId or name, label "Not in the inventory (deleted or not readable) deadbeef", AppKey sp:<id>' `
        ($pm.Count -eq 2 -and @($pm | Where-Object { $_.ClientKnown -ne 0 -or $null -ne $_.ClientAppId -or $_.ClientLabel -ne 'Not in the inventory (deleted or not readable) deadbeef' -or $_.AppKey -ne "sp:$ghost" }).Count -eq 0) (($pm | ForEach-Object { $_.ClientLabel }) -join ',')
    Check 'J2 a directory role of a principal that is not in the inventory: the same (ClientKnown 0, label with its short id, AppKey)' ($dr.Count -eq 1 -and $dr[0].ClientKnown -eq 0 -and $dr[0].ClientLabel -eq 'Not in the inventory (deleted or not readable) cafe0000' -and $dr[0].AppKey -eq "sp:$ghost2") ($dr | ForEach-Object { $_.ClientLabel })
    $kn = @(Q "SELECT ClientKnown, ClientLabel, ClientName, AppKey, ClientAppId FROM App_Permission WHERE ClientKnown = 1")
    Check 'J3 a known client: ClientKnown 1, the label is the name, AppKey is the lower-case AppId' ($kn.Count -gt 0 -and @($kn | Where-Object { $_.ClientLabel -ne $_.ClientName -or $_.AppKey -cne $_.ClientAppId.ToLowerInvariant() }).Count -eq 0)
    $cl = @(Q "SELECT * FROM App_Client WHERE ClientKnown = 0")
    Check 'J4 App_Client lists the two unknown clients (and the removed app of the change list, which is no longer in the inventory) once each, AppType "Not in the inventory", Origin Unknown, Name = the label' ($cl.Count -eq 3 -and @($cl | Where-Object { $_.AppType -ne 'Not in the inventory' -or $_.Origin -ne 'Unknown' }).Count -eq 0 -and @($cl | Where-Object { $_.AppKey -like 'sp:*' -and $_.Name -like 'Not in the inventory (deleted or not readable) *' }).Count -eq 2) (($cl | ForEach-Object { $_.AppKey }) -join ',')
    $f = @(Q "SELECT * FROM App_Finding WHERE Rule = 'UNKNOWNCLIENT' ORDER BY ObjectKey")
    Check 'J5 rule UNKNOWNCLIENT: one finding per unknown principal, priority 3, with the count and what to do' ($f.Count -eq 2 -and @($f | Where-Object { $_.Priority -ne 3 -or $_.Detail -notlike '*that is not in the inventory*' -or $_.WhatToDo -notlike '*leftover grant*' }).Count -eq 0 -and $f[1].Detail -like '2 permissions and 0 directory roles*' -and $f[0].Detail -like '0 permissions and 1 directory role *') (($f | ForEach-Object { $_.Detail }) -join ' / ')
    Check 'J6 UNKNOWNCLIENT is in App_Action and App_Rule (Plain, This tenant, default priority 3) and can be accepted through Setup_AppExpected' ((N "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'UNKNOWNCLIENT'") -eq 2 -and (Q "SELECT Kind, Scope, DefaultPriority FROM App_Rule WHERE Rule = 'UNKNOWNCLIENT'")[0].DefaultPriority -eq 3)
    Csv 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n,$ghost,UNKNOWNCLIENT,known leftover,B. Example,2026-01-01`r`n"; Refresh
    Check 'J7 accepted: one finding left in App_Action, one in App_Accepted' ((N "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'UNKNOWNCLIENT'") -eq 1 -and (N "SELECT COUNT(*) AS N FROM App_Accepted WHERE Rule = 'UNKNOWNCLIENT'") -eq 1)
    Csv 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n"; Refresh

    # ---- App_ActionDetail
    $act = @(Q 'SELECT Pack, Rule, Priority, ObjectType, ObjectKey, ObjectName, Detail, WhatToDo FROM App_Action ORDER BY Rule, ObjectKey'); $det = @(Q 'SELECT * FROM App_ActionDetail ORDER BY Rule, ObjectKey')
    $same = ($act.Count -eq $det.Count) -and (@(0..($act.Count - 1) | Where-Object { $act[$_].Rule -ne $det[$_].Rule -or $act[$_].ObjectKey -ne $det[$_].ObjectKey -or $act[$_].Detail -ne $det[$_].Detail -or $act[$_].Priority -ne $det[$_].Priority }).Count -eq 0)
    Check 'K1 App_ActionDetail has exactly the rows of App_Action (same count, same keys)' ($same -and $act.Count -gt 5) "$($act.Count) vs $($det.Count)"
    $dc = @((Q 'SELECT name FROM pragma_table_info(''App_ActionDetail'')') | ForEach-Object { $_.name }) -join ','
    Check 'K2 App_ActionDetail columns: the eight contract columns, then AppId, RuleTitle, ObjectKind, Origin, AppType, Tier, Entity, EntityGroup, EntityLabel, EntityConfidence, AppLabel, AppKey, then TierLabel, EntityGroupLabel' ($dc -eq 'Pack,Rule,Priority,ObjectType,ObjectKey,ObjectName,Detail,WhatToDo,AppId,RuleTitle,ObjectKind,Origin,AppType,Tier,Entity,EntityGroup,EntityLabel,EntityConfidence,AppLabel,AppKey,TierLabel,EntityGroupLabel') $dc
    Check 'K3 every row has its rule title (App_Rule.Title) and an AppKey' (@($det | Where-Object { -not $_.RuleTitle -or -not $_.AppKey }).Count -eq 0)
    $hp = @($det | Where-Object { $_.Rule -in 'HIGHPRIV', 'SECRETONHIGH', 'HIGHUNUSED', 'HIGHNOOWNER', 'THIRDPARTYHIGH' })
    Check 'K4 Tier comes from App_Tier for objects that have one; the unknown-client findings have AppType "Not in the inventory" and no Tier' (@($hp | Where-Object { -not $_.Tier }).Count -eq 0 -and @($det | Where-Object { $_.Rule -eq 'UNKNOWNCLIENT' -and ($_.AppType -ne 'Not in the inventory' -or $_.Tier) }).Count -eq 0)
    $pe = @($det | Where-Object { $_.ObjectName -eq 'Contoso Payroll' })[0]
    Check 'K5 the entity is on the finding (App_Entity): label, confidence, group' ($pe.EntityLabel -and $pe.EntityConfidence) "$($pe.EntityLabel)/$($pe.EntityConfidence)"

    Check 'K6 TierLabel is never NULL or empty; where there is a tier it is that tier, where there is none (or None) it says "Not rated: ..."' (@($det | Where-Object { -not $_.TierLabel }).Count -eq 0 -and @($det | Where-Object { $_.Tier -in 'Tier 0', 'Tier 1', 'Tier 2', 'Unresolved' -and $_.TierLabel -ne $_.Tier }).Count -eq 0 -and @($det | Where-Object { (-not $_.Tier -or $_.Tier -eq 'None') -and $_.TierLabel -notlike 'Not rated: *' }).Count -eq 0) (($det | ForEach-Object { "$($_.Tier)=$($_.TierLabel)" } | Sort-Object -Unique) -join ' ; ')
    $nr = @($det | Where-Object { $_.Rule -eq 'UNKNOWNCLIENT' })
    Check 'K6 a finding of a principal that is not in the inventory: Not rated: not in the inventory' ($nr.Count -gt 0 -and @($nr | Where-Object { $_.TierLabel -ne 'Not rated: not in the inventory' }).Count -eq 0) (($nr | ForEach-Object { $_.TierLabel }) -join ',')
    $tl = @(Q 'SELECT Name, Tier, TierLabel FROM App_Tier')
    Check 'K7 App_Tier.TierLabel: the tier when it holds anything; for None the reason (visited: holds no permission or role; not visited: permissions not collected); never NULL' ($tl.Count -gt 0 -and @($tl | Where-Object { -not $_.TierLabel }).Count -eq 0 -and @($tl | Where-Object { $_.Tier -ne 'None' -and $_.TierLabel -ne $_.Tier }).Count -eq 0 -and @($tl | Where-Object { $_.Tier -eq 'None' -and $_.TierLabel -notin 'Not rated: holds no permission or role', 'Not rated: permissions not collected' }).Count -eq 0) (($tl | ForEach-Object { "$($_.Tier)=$($_.TierLabel)" } | Sort-Object -Unique) -join ' ; ')
    $dc2 = @((Q 'SELECT name FROM pragma_table_info(''App_Tier'')') | ForEach-Object { $_.name })
    Check 'K7 TierLabel is the last column of App_Tier (existing columns keep their positions)' ($dc2[-1] -eq 'TierLabel' -and $dc2[0] -eq 'ServicePrincipalId')
    $ee = @(Q 'SELECT Entity, EntityGroup, EntityLabel, EntityConfidence, EntityGroupLabel FROM App_Entity')
    Check 'K8 App_Entity.EntityGroupLabel: never NULL; the group, "(no group)", else the words of EntityLabel' ($ee.Count -gt 0 -and @($ee | Where-Object { -not $_.EntityGroupLabel }).Count -eq 0 -and @($ee | Where-Object { $_.EntityGroup -and $_.EntityGroupLabel -ne $_.EntityGroup }).Count -eq 0 -and @($ee | Where-Object { -not $_.EntityGroup -and $_.Entity -and $_.EntityGroupLabel -ne '(no group)' }).Count -eq 0 -and @($ee | Where-Object { -not $_.Entity -and $_.EntityGroupLabel -ne $_.EntityLabel }).Count -eq 0)
    Check 'K8 an unmapped app (6) says Unmapped, an unknown one (7) says why; the two never share a label' (@($ee | Where-Object { $_.EntityConfidence -like '6*' -and $_.EntityGroupLabel -ne 'Unmapped' }).Count -eq 0 -and @($ee | Where-Object { $_.EntityConfidence -like '7*' -and $_.EntityGroupLabel -eq 'Unmapped' }).Count -eq 0 -and @($ee | Where-Object { $_.EntityConfidence -like '7*' }).Count -gt 0) (($ee | ForEach-Object { "$($_.EntityConfidence)=$($_.EntityLabel)=$($_.EntityGroupLabel)" } | Sort-Object -Unique) -join ' ; ')
    Check 'K8 App_ActionDetail.EntityGroupLabel is never NULL' (@($det | Where-Object { -not $_.EntityGroupLabel }).Count -eq 0)
    $oe = @(Q 'SELECT Entity, EntityGroup, Confidence, EntityGroupLabel FROM App_ObjectEntity')
    Check 'K9 App_ObjectEntity.EntityGroupLabel and EntityLabel (beyond the nine contract columns): never NULL, EntityLabel = COALESCE(Entity, Confidence), 6 Unmapped differs from 7 Unknown' ($oe.Count -gt 0 -and @($oe | Where-Object { -not $_.EntityGroupLabel }).Count -eq 0 -and @($oe | Where-Object { $_.Confidence -like '6*' -and $_.EntityGroupLabel -ne '6 Unmapped' }).Count -eq 0 -and @($oe | Where-Object { $_.Confidence -like '7*' -and $_.EntityGroupLabel -ne '7 Unknown' }).Count -eq 0 -and @(Q 'SELECT 1 FROM App_ObjectEntity WHERE EntityLabel IS NULL OR EntityLabel <> COALESCE(Entity, Confidence)').Count -eq 0)

    # ---- coverage titles
    $cv = @(Q 'SELECT Input, Affects, AffectsTitles FROM App_Coverage ORDER BY Ord')
    Check 'L1 App_Coverage.AffectsTitles: the rule titles, one list per input; "every rule" stays as it is' ($cv.Count -eq 10 -and $cv[0].AffectsTitles -eq 'every rule' -and $cv[7].AffectsTitles -like '*No token issued for a long time*' -and $cv[7].AffectsTitles -cnotmatch 'UNUSED\b') ($cv | ForEach-Object { $_.AffectsTitles }) -join ' | '
    $cr = @(Q 'SELECT * FROM App_CoverageRule WHERE Input = ''Token activity'' ORDER BY Seq')
    Check 'L2 App_CoverageRule: Input, Rule, RuleTitle, one row per rule (UNUSED, HIGHUNUSED, UNUSEDLIVECRED for the sign-in input)' (($cr | ForEach-Object { $_.Rule }) -join ',' -eq 'UNUSED,HIGHUNUSED,UNUSEDLIVECRED' -and @($cr | Where-Object { -not $_.RuleTitle }).Count -eq 0)
    Check 'L3 every rule code of every Affects list is a row of App_CoverageRule (nothing to parse)' ((N "SELECT COUNT(*) AS N FROM App_CoverageRule c LEFT JOIN App_Rule r ON r.Rule = c.Rule WHERE r.Rule IS NULL") -eq 0 -and (N "SELECT COUNT(*) AS N FROM App_CoverageRule WHERE Input = 'Applications'") -eq (N 'SELECT COUNT(*) AS N FROM App_Rule'))

    # ---- AppLabel
    Exec @("INSERT INTO Entra_Application (_LoadId, _CollectedUtc, Id, AppId, DisplayName, CreatedDateTime, SignInAudience) SELECT MAX(_LoadId), '2026-01-01T00:00:00Z', 'a9000000-0000-0000-0000-000000000001', 'aabbccdd-1111-2222-3333-444444444444', 'Contoso Portal', '2025-01-01T00:00:00Z', 'AzureADMyOrg' FROM Entra_Application",
           "INSERT INTO Entra_Application (_LoadId, _CollectedUtc, Id, AppId, DisplayName, CreatedDateTime, SignInAudience) SELECT MAX(_LoadId), '2026-01-01T00:00:00Z', 'a9000000-0000-0000-0000-000000000002', '11223344-1111-2222-3333-444444444444', NULL, '2025-01-01T00:00:00Z', 'AzureADMyOrg' FROM Entra_Application")
    Refresh
    $inv = @(Q 'SELECT DisplayName, AppId, AppLabel, AppKey, Kind FROM App_Inventory')
    $dup = @($inv | Where-Object { $_.DisplayName -eq 'Contoso Portal' })
    Check 'M1 two apps with the same name get different labels: name and the first 8 characters of the AppId in brackets' ($dup.Count -eq 2 -and $dup[0].AppLabel -ne $dup[1].AppLabel -and @($dup | Where-Object { $_.AppLabel -ne ('Contoso Portal (' + $_.AppId.Substring(0, 8).ToLowerInvariant() + ')') }).Count -eq 0) (($dup | ForEach-Object { $_.AppLabel }) -join ' / ')
    Check 'M2 a unique name is left as it is' ((@($inv | Where-Object { $_.DisplayName -eq 'Contoso Payroll' })[0].AppLabel) -eq 'Contoso Payroll')
    $nn = @($inv | Where-Object { -not $_.DisplayName })
    Check 'M3 an app with no name shows its kind and the short id' ($nn.Count -eq 1 -and $nn[0].AppLabel -eq 'Application only (11223344)') ($nn | ForEach-Object { $_.AppLabel })
    Check 'M4 labels are unique across App_Inventory' ((N 'SELECT COUNT(*) - COUNT(DISTINCT AppLabel) AS N FROM App_Inventory') -eq 0)
    $pids = (Q "SELECT AppId FROM App_Inventory WHERE ServicePrincipalId = '$($sp[2])'")[0].AppId
    $lbl = @(Q "SELECT AppLabel FROM App_Owner WHERE AppId = '$pids' UNION SELECT AppLabel FROM App_Entity WHERE AppId = '$pids' UNION SELECT AppLabel FROM App_Client WHERE AppId = '$pids' UNION SELECT AppLabel FROM App_Inventory WHERE AppId = '$pids'")
    Check 'M5 an application and its own service principal share one label (same AppId) in App_Inventory, App_Client, App_Owner and App_Entity' ($lbl.Count -eq 1) (($lbl | ForEach-Object { $_.AppLabel }) -join ' / ')
    $dl = @(Q "SELECT DISTINCT AppLabel FROM App_ActionDetail WHERE AppId = '$pids'")
    Check 'M6 App_ActionDetail carries the same label for every finding of that app' ($dl.Count -eq 1 -and $dl[0].AppLabel -eq $lbl[0].AppLabel)
    $ul = (Q "SELECT AppLabel FROM App_Client WHERE ClientKnown = 0 AND AppKey LIKE 'sp:%' LIMIT 1")[0].AppLabel
    Check 'M7 the label of an unknown client is its "Not in the inventory ..." text' ($ul -like 'Not in the inventory (deleted or not readable) *')

    # ---- AppKey: one row per key in App_Client, and every key of every other view is there
    function Test-Keys([string]$Path, [string]$Where) {
        $dups = [int](Q 'SELECT COUNT(*) - COUNT(DISTINCT AppKey) AS N FROM App_Client' $Path)[0].N
        $blank = [int](Q "SELECT COUNT(*) AS N FROM App_Client WHERE AppKey IS NULL OR trim(AppKey) = ''" $Path)[0].N
        Check "N1 $Where App_Client: no duplicate AppKey, none empty" ($dups -eq 0 -and $blank -eq 0) "dups $dups blank $blank"
        $views = @(Q "SELECT m.name FROM sqlite_master m WHERE m.type IN ('view', 'table') AND m.name LIKE 'App\_%' ESCAPE '\' AND m.name NOT LIKE '%\_\_%' ESCAPE '\' AND m.name <> 'App_Client' AND EXISTS (SELECT 1 FROM pragma_table_info(m.name) WHERE name = 'AppKey') ORDER BY m.name" $Path | ForEach-Object { $_.name })
        $report = @()
        foreach ($v in $views) {
            $bad = [int](Q "SELECT COUNT(DISTINCT AppKey) AS N FROM $v WHERE AppKey IS NOT NULL AND AppKey NOT IN (SELECT AppKey FROM App_Client)" $Path)[0].N
            $nul = [int](Q "SELECT COUNT(*) AS N FROM $v WHERE AppKey IS NULL OR trim(AppKey) = ''" $Path)[0].N
            $report += "$v=$bad/$nul"
            Check "N2 $Where $v : no AppKey missing from App_Client, none empty" ($bad -eq 0 -and $nul -eq 0) "missing $bad empty $nul"
        }
        Check "N3 $Where the views that carry AppKey include every one that names an app (inventory, tier, finding, accepted, credential, owner status, owner, unused, directory role, permission, high privilege, third party, change, action detail, entity)" `
            ((@('App_Inventory', 'App_Tier', 'App_Finding', 'App_Accepted', 'App_Credential', 'App_OwnerStatus', 'App_Owner', 'App_Unused', 'App_DirectoryRole', 'App_Permission', 'App_HighPrivilege', 'App_ThirdParty', 'App_Change', 'App_ActionDetail', 'App_Entity') | Where-Object { $views -notcontains $_ }).Count -eq 0) ($views -join ',')
        $report -join ' '
    }
    $rep1 = Test-Keys $db 'fixture'
    Write-Host "      keys (missing/empty per view): $rep1"
    Write-Host ('      App_Client rows on the fixture: {0}, of which not in the inventory: {1}' -f (N 'SELECT COUNT(*) AS N FROM App_Client'), (N 'SELECT COUNT(*) AS N FROM App_Client WHERE ClientKnown = 0'))
    if ($DemoDb) {
        if (-not (Test-Path -LiteralPath $DemoDb)) { Check 'N0 the demo store exists' $false $DemoDb }
        else {
            $rep2 = Test-Keys $DemoDb 'demo'
            Write-Host "      keys (missing/empty per view): $rep2"
            Write-Host ('      App_Client rows on the demo: {0}, of which not in the inventory: {1}; App_Inventory rows {2}' -f ([int](Q 'SELECT COUNT(*) AS N FROM App_Client' $DemoDb)[0].N), ([int](Q 'SELECT COUNT(*) AS N FROM App_Client WHERE ClientKnown = 0' $DemoDb)[0].N), ([int](Q 'SELECT COUNT(*) AS N FROM App_Inventory' $DemoDb)[0].N))
        }
    }
}
finally {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "Test-AppEntity: $($script:pass) passed, $($script:fail) failed"
exit $script:fail
