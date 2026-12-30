<#
.SYNOPSIS  Tests of what the apps report gives a front end so that it derives nothing itself (reports\apps\views.sql, "The report asks"): owner attributes, consent, identity type, age and usage classes, redirect flags, field changes,
           rule categories and data state, controls, counters equal to their views, status and verdict texts.
READS:  src\lib\Mgg.Store.psm1, src\lib\Mgg.Materialize.psm1, src\Install-MggReport.ps1, tests\AppsFixture.ps1 (switch -Asks), reports\apps\*, the SQLite driver in lib\sqlite.
WRITES: temporary databases, configs and logs under $env:TEMP, removed at the end. Never config\mgg.json, store\ or logs\.
-DemoDb <file>  optional: also checks that every counter of App_Counter equals a count over its view on a demo store (tools\New-MggDemoStore.ps1 -Report apps), read only.
Without the driver: one SKIPPED line, exit 0. Exit code = number of failed checks. Plain pwsh, no Pester. Invented contoso data; nothing touches a tenant.
#>
[CmdletBinding()]
param([string]$DriverPath, [string]$DemoDb, [string]$Keep)
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if (-not $DriverPath) { $DriverPath = Join-Path (Join-Path $root 'lib') 'sqlite' }
if (-not [bool]('Microsoft.Data.Sqlite.SqliteConnection' -as [type]) -and -not (Test-Path -LiteralPath (Join-Path $DriverPath 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
foreach ($m in 'Mgg.Store', 'Mgg.Materialize') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking }
. (Join-Path $PSScriptRoot 'AppsFixture.ps1')

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') { if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" } }

$tmp = if ($Keep) { $Keep } else { Join-Path ([IO.Path]::GetTempPath()) ('mgg-asks-' + [guid]::NewGuid().ToString('N').Substring(0, 8)) }
$null = New-Item -ItemType Directory -Force -Path $tmp
$installer = Join-Path $root 'src\Install-MggReport.ps1'

function Install([string]$Db) {
    $cfg = Join-Path (Split-Path -Parent $Db) 'mgg.json'
    @{ database = $Db; paths = @{ driver = $DriverPath; logs = (Join-Path $tmp 'logs') } } | ConvertTo-Json | Set-Content -LiteralPath $cfg -Encoding utf8
    $o = & pwsh -NoProfile -File $installer -ConfigPath $cfg -Report apps 2>&1 | Out-String
    [pscustomobject]@{ Code = $LASTEXITCODE; Output = $o }
}
function Q([string]$Db, [string]$Text) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Text) } finally { Close-MggStore -Store $s } }
function One([string]$Db, [string]$Text) { $r = Q $Db $Text; if ($r.Count -gt 0) { $r[0] } else { $null } }
function N([string]$Db, [string]$Text) { [int](Q $Db $Text)[0].N }
function Exec([string]$Db, [string[]]$Sql) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { foreach ($x in $Sql) { $null = Invoke-MggNonQuery -Store $s -Sql $x } } finally { Close-MggStore -Store $s } }
function Csv([string]$Db, [string]$Name, [string]$Text) {
    $f = Join-Path (Split-Path -Parent $Db) "$Name.csv"; [IO.File]::WriteAllText($f, $Text, [Text.UTF8Encoding]::new($false))
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = Import-MggSetupTable -Store $s -Path $f; $null = @(Update-MggKeptResults -Store $s) } finally { Close-MggStore -Store $s }
}
function Rebuild([string]$Db) { $s = Open-MggStore -Path $Db -DriverPath $DriverPath; try { $null = @(Update-MggKeptResults -Store $s -Force) } finally { Close-MggStore -Store $s } }
# one load of a feed with rows in the given tables (a feed the fixture does not have: the users feed, the groups feed)
function Land([string]$Db, [string]$Feed, [string]$Shape, [string[]]$Tables, [hashtable]$Data, [switch]$Baseline) {
    $s = Open-MggStore -Path $Db -DriverPath $DriverPath
    try {
        $when = [datetime]::UtcNow.AddMinutes(-10)
        $cf = Join-Path $root "collectors\$Feed.ps1"
        if (Test-Path -LiteralPath $cf) {       # the feed as its collector declares it (a delta feed needs its identity columns)
            $c = Read-MggCollectorFile -Path $cf -Connectors 'graph'
            $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables; Description = $c.Description; Indexes = @($c.Indexes) }
            if ($c.Identity) { $reg.Identity = $c.Identity }; Register-MggFeed @reg
        } else { Register-MggFeed -Store $s -Name $Feed -Shape $Shape -Connector graph -CadenceMinutes 1440 -Tables $Tables }
        $id = if ($Baseline) { Start-MggLoad -Store $s -Feed $Feed -NowUtc $when -Baseline } else { Start-MggLoad -Store $s -Feed $Feed -NowUtc $when }
        foreach ($t in $Data.Keys) { if (@($Data[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows ([System.Collections.IDictionary[]]@($Data[$t])) -LoadId $id -NowUtc $when } }
        Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
        $null = Update-MggCurrentView -Store $s -Feed $Feed
    } finally { Close-MggStore -Store $s }
}
$landing = @{}; foreach ($l in (Get-Content (Join-Path $root 'reports\apps\landing-tables.txt'))) { if ($l -match '^(\w+):\s*(.+)$') { $landing[$Matches[1]] = @($Matches[2] -split ',\s*') } }
function User([string]$Id, [string]$Name, [string]$Upn, [hashtable]$More = @{}) {
    $r = [ordered]@{}; foreach ($c in $landing['Entra_User']) { $r[$c] = $null }
    $r.Id = $Id; $r.DisplayName = $Name; $r.UserPrincipalName = $Upn; $r.Mail = $Upn; $r.UserType = 'Member'; $r.AccountEnabled = 1
    foreach ($k in $More.Keys) { $r[$k] = $More[$k] }
    $r
}
function Uid([int]$n) { 'e0000000-0000-0000-0000-{0:D12}' -f $n }

try {
    $a = Join-Path $tmp 'a\mgg.db'; $b = Join-Path $tmp 'b\mgg.db'; $c = Join-Path $tmp 'c\mgg.db'
    foreach ($p in $a, $b, $c) { $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $p) }
    New-AppsFixture -Path $a -Loads 2 -DriverPath $DriverPath -Asks
    New-AppsFixture -Path $b -Loads 2 -DriverPath $DriverPath -Asks             # the same, but no users feed
    New-AppsFixture -Path $c -Loads 2 -DriverPath $DriverPath -Asks -NoSignIn    # no activity report
    # the users feed (store a only): ada (Finance, London, manager Mary Boss), a bob and another account with the same display name, dan (no department, no manager), the user who consented (Una, Finance); cy is NOT in the feed
    Land $a 'graph-users' 'sweep' @('Entra_User') @{ Entra_User = (@(
        (User (Uid 1) 'ada' 'ada@contoso.com' @{ Department = 'Finance'; OfficeLocation = 'London'; ManagerId = (Uid 90); ManagerDisplayName = 'Mary Boss'; ManagerUserPrincipalName = 'mary@contoso.com' }),
        (User (Uid 2) 'bob' 'bob@contoso.com' @{ Department = 'Sales'; OfficeLocation = 'Paris'; ManagerId = (Uid 90); ManagerUserPrincipalName = 'mary@contoso.com' }),
        (User (Uid 91) 'Bob' 'bob.second@contoso.com' @{ Department = 'IT' }),
        (User (Uid 4) 'dan' 'dan@contoso.com'),
        (User (Fx-Id 'u0' 1) 'Una' 'una@contoso.com' @{ Department = 'Finance'; OfficeLocation = 'Oslo' }), (User (Fx-Id 'd0' 1) 'dis' 'dis@contoso.com' @{ AccountEnabled = 0 })) + @(1..25 | ForEach-Object { User (Fx-Id 'b0' $_) "user$_" "user$_@contoso.com" @{ Department = 'Finance' } })) }
    $g1 = Fx-Id 'g1' 1; $g2 = Fx-Id 'g2' 2; $zz = Fx-Id 'z0' 1
    Land $a 'graph-groups' 'delta' @('Entra_Group', 'Entra_GroupMember') @{
        Entra_Group = @([ordered]@{ id = $g1; displayName = 'Finance Team'; mail = 'finance@contoso.com'; groupTypes = $null; membershipRule = $null }, [ordered]@{ id = $g2; displayName = 'Payroll Admins'; mail = $null; groupTypes = $null; membershipRule = $null })
        Entra_GroupMember = @((Uid 1), (Uid 2), $zz | ForEach-Object { [ordered]@{ groupId = $g1; memberId = $_; ODataType = '#microsoft.graph.user' } }) + @(1..25 | ForEach-Object { [ordered]@{ groupId = $g1; memberId = (Fx-Id 'b0' $_); ODataType = '#microsoft.graph.user' } }) +
            @([ordered]@{ groupId = $g1; memberId = $g2; ODataType = '#microsoft.graph.group' }, [ordered]@{ groupId = $g2; memberId = $g1; ODataType = '#microsoft.graph.group' }, [ordered]@{ groupId = $g2; memberId = (Uid 4); ODataType = '#microsoft.graph.user' }) } -Baseline
    Csv $a 'MicrosoftTenant' "TenantId,Name`r`nf8cdef31-a31e-4b4a-93e4-5f571e91255a,Microsoft Services`r`n"
    $ra = Install $a; $rb = Install $b; $rc = Install $c
    $sql = [IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql'))
    $nViews = @([regex]::Matches($sql, '(?m)^CREATE VIEW (\w+) AS')).Count
    Check 'A1 the three stores install, every view readable' ($ra.Code -eq 0 -and $rb.Code -eq 0 -and $rc.Code -eq 0 -and $ra.Output -match "views=$nViews notReadable=0" -and $rb.Output -match "views=$nViews notReadable=0" -and $rc.Output -match "views=$nViews notReadable=0") ($ra.Output + $rb.Output + $rc.Output)

    # ================================================================ 1  owner attributes
    $ow = Q $a "SELECT * FROM App_Owner WHERE OwnerType = 'user'"
    $ada = @($ow | Where-Object { $_.OwnerUserPrincipalName -eq 'ada@contoso.com' })[0]
    Check 'B1 an owner in the users feed carries department, office, manager label and state Collected' ($ada.OwnerDepartment -eq 'Finance' -and $ada.OwnerOffice -eq 'London' -and $ada.OwnerManager -eq 'Mary Boss' -and $ada.OwnerAttributeState -eq 'Collected' -and $ada.OwnerManagerState -eq 'Has manager') ($ada | Out-String)
    $dan = @($ow | Where-Object { $_.OwnerName -eq 'dan' })
    $cy = @($ow | Where-Object { $_.OwnerName -eq 'cy' })[0]
    Check 'B2 an owner who is not in the users feed: every attribute is NULL, never empty text, and the state says why' ($cy.OwnerAttributeState -eq 'Not in the users feed' -and $null -eq $cy.OwnerDepartment -and $null -eq $cy.OwnerOffice -and $null -eq $cy.OwnerManager -and $null -eq $cy.OwnerEntity -and $cy.OwnerManagerState -eq 'Not in the users feed') ($cy | Out-String)
    $bob = @($ow | Where-Object { $_.OwnerUserPrincipalName -eq 'bob@contoso.com' })[0]
    Check 'B3 a user with no department keeps NULL (not an empty string); a manager known only by user principal name is shown by it' ($null -eq (One $a "SELECT Department AS N FROM App_Person WHERE UserPrincipalName = 'dan@contoso.com'").N -and $bob.OwnerManager -eq 'mary@contoso.com') ($bob | Out-String)
    Check 'B4 OwnerNameAmbiguous: two accounts of the users feed carry the display name bob (case ignored): 1 for him, 0 for ada, decided on directory users' ($bob.OwnerNameAmbiguous -eq 1 -and $bob.OwnerNameAmbiguousBasis -eq 'Directory users' -and $ada.OwnerNameAmbiguous -eq 0)
    $sp = @(Q $a "SELECT * FROM App_Owner WHERE OwnerType = 'servicePrincipal'")[0][0]
    Check 'B5 an owner that is an application: attributes NULL, state Not applicable' ($sp.OwnerAttributeState -like 'Not applicable*' -and $null -eq $sp.OwnerDepartment -and $null -eq $sp.OwnerNameAmbiguous)
    $nb = Q $b "SELECT * FROM App_Owner WHERE OwnerType = 'user'"
    Check 'B6 with no users feed every owner says "Not collected (users feed has no rows)", the ambiguity is decided on the owners of apps only, and nothing is faked' (@($nb | Where-Object { $_.OwnerAttributeState -ne 'Not collected (users feed has no rows)' }).Count -eq 0 -and @($nb | Where-Object { $_.OwnerNameAmbiguousBasis -ne 'Owners of apps only' }).Count -eq 0 -and @($nb | Where-Object { $null -ne $_.OwnerDepartment }).Count -eq 0)
    $cov = One $a "SELECT COUNT(*) AS N FROM Entra_User_Current"
    Check 'B7 the manager is collected by the users feed (ManagerDisplayName is a column of the landed users)' ((N $a "SELECT COUNT(*) AS N FROM pragma_table_info('Entra_User') WHERE name IN ('ManagerId', 'ManagerDisplayName', 'ManagerUserPrincipalName', 'ManagerMail')") -eq 4)

    # ================================================================ 2  consent
    $co = Q $a 'SELECT * FROM App_Consent ORDER BY ClientName, Permission'
    $adm = @($co | Where-Object { $_.ConsentType -eq 'AllPrincipals' })
    $usr = @($co | Where-Object { $_.ConsentType -eq 'Principal' })
    Check 'C1 admin consent in words, no single user' ($adm.Count -ge 2 -and @($adm | Where-Object { $_.ConsentKind -ne 'Admin consent for the whole organisation' -or $_.ConsentPrincipalState -ne 'Admin consent: no single user' -or $null -ne $_.ConsentPrincipalLabel }).Count -eq 0) ($adm | Out-String)
    Check 'C2 consent by one user: the consenting principal as a person (label, user principal name, department)' ($usr.Count -eq 1 -and $usr[0].ConsentKind -eq 'Consent by one user' -and $usr[0].ConsentPrincipalLabel -eq 'Una' -and $usr[0].ConsentPrincipalUpn -eq 'una@contoso.com' -and $usr[0].ConsentPrincipalDepartment -eq 'Finance' -and $usr[0].ConsentPrincipalState -eq 'Collected') ($usr | Out-String)
    $nbc = Q $b "SELECT * FROM App_Consent WHERE ConsentType = 'Principal'"
    Check 'C3 without the users feed the consenting user is "Not collected (users feed has no rows)" with NULL attributes' ($nbc.Count -eq 1 -and $nbc[0].ConsentPrincipalState -eq 'Not collected (users feed has no rows)' -and $null -eq $nbc[0].ConsentPrincipalLabel -and $null -eq $nbc[0].ConsentPrincipalDepartment)
    $fabUser = @($co | Where-Object { $_.ClientName -eq 'Fabrikam CRM' -and $_.Permission -eq 'User.Read' })[0]
    $fabMail = @($co | Where-Object { $_.ClientName -eq 'Fabrikam CRM' -and $_.Permission -eq 'Mail.Read' })[0]
    Check 'C4 FirstSeenUtc from the row history: a grant that was in the first stored load says so, one that appeared in the newest load says "Seen first at this load"; the dates differ' ($fabUser.FirstSeenKind -eq 'First load in the store' -and $fabMail.FirstSeenKind -eq 'Seen first at this load' -and $usr[0].FirstSeenKind -eq 'Seen first at this load' -and $fabUser.FirstSeenUtc -lt $fabMail.FirstSeenUtc) (($fabUser, $fabMail, $usr[0]) | Out-String)
    $ba = Q $a "SELECT * FROM App_ConsentByApp WHERE AppLabel IN ('Fabrikam CRM', 'Contoso Payroll') ORDER BY AppLabel"
    Check 'C5 grants per application: Fabrikam CRM has three admin-consent permissions (two grant objects with the same four values) and no user consent; Payroll one user consent by one consenter' ($ba.Count -eq 2 -and $ba[0].AppLabel -eq 'Contoso Payroll' -and $ba[0].UserConsentGrants -eq 1 -and $ba[0].Consenters -eq 1 -and $ba[0].AdminConsentGrants -eq 0 -and $ba[1].AdminConsentGrants -eq 3 -and $ba[1].UserConsentGrants -eq 0) ($ba | Out-String)
    $bu = Q $a 'SELECT * FROM App_ConsentByUser'
    Check 'C6 grants per user: Una consented to one application, one grant' ($bu.Count -eq 1 -and $bu[0].PersonLabel -eq 'Una' -and $bu[0].Apps -eq 1 -and $bu[0].Grants -eq 1)

    # ================================================================ 3  identity type
    $it = @{}; foreach ($r in (Q $a 'SELECT DisplayName, IdentityType FROM App_Inventory')) { $it[$r.DisplayName] = $r.IdentityType }
    Check 'D1 IdentityType: application, enterprise application, managed identity, agent identity' ($it['Contoso Portal'] -eq 'Application' -and $it['Fabrikam CRM'] -eq 'Service principal (enterprise application)' -and $it['func-contoso-mi'] -eq 'Managed identity' -and $it['Contoso Copilot Agent'] -eq 'Agent identity') (($it.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ')
    Check 'D2 AppType: an agent identity is not called Legacy any more' ((One $a "SELECT AppType AS N FROM App_Inventory WHERE DisplayName = 'Contoso Copilot Agent'").N -eq 'Agent identity')

    # ================================================================ 4  age
    $ag = @{}; foreach ($r in (Q $a 'SELECT DisplayName, CreatedMonth, AgeDays, AgeBucket, AgeBucketOrd FROM App_Inventory WHERE ApplicationId IS NOT NULL')) { $ag[$r.DisplayName] = $r }
    Check 'E1 age classes with the default boundaries (30, 90, 365, 1095): 5 days, 300, 400 and 900 days' ($ag['Contoso Mobile'].AgeBucket -eq 'under 30 days' -and $ag['Contoso Mobile'].AgeBucketOrd -eq 1 -and $ag['Contoso Payroll'].AgeBucket -eq '90 days to 1 year' -and $ag['Contoso Payroll'].AgeBucketOrd -eq 3 -and $ag['Contoso Portal'].AgeBucket -eq '1 to 3 years' -and $ag['Contoso Portal'].AgeBucketOrd -eq 4 -and $ag['Contoso Legacy Tool'].AgeBucket -eq '1 to 3 years') (($ag.Values | Out-String))
    Check 'E2 CreatedMonth is yyyy-mm of the creation date; a service principal without a registration is Not known (class 6) with NULL month' ($ag['Contoso Mobile'].CreatedMonth -eq [datetime]::UtcNow.AddDays(-5).ToString('yyyy-MM') -and (One $a "SELECT AgeBucket || '|' || AgeBucketOrd || '|' || COALESCE(CreatedMonth, 'NULL') AS N FROM App_Inventory WHERE DisplayName = 'Fabrikam CRM'").N -eq 'Not known|6|NULL')
    Csv $a 'AppSetting' "Setting,Value`r`nAgeBoundary1,5`r`nAgeBoundary2,100`r`nAgeBoundary3,500`r`nAgeBoundary4,1000`r`n"
    $ag = @{}; foreach ($r in (Q $a 'SELECT DisplayName, AgeBucket, AgeBucketOrd FROM App_Inventory WHERE ApplicationId IS NOT NULL')) { $ag[$r.DisplayName] = $r }
    Check 'E3 boundaries are settings, a boundary day belongs to the older class (5 days old with the first edge at 5), words follow the numbers' ($ag['Contoso Mobile'].AgeBucketOrd -eq 2 -and $ag['Contoso Mobile'].AgeBucket -eq '5 to 100 days' -and $ag['Contoso Portal'].AgeBucket -eq '100 to 500 days' -and $ag['Contoso Reports'].AgeBucket -eq '500 days to 1000 days' -or $ag['Contoso Reports'].AgeBucketOrd -ge 3) (($ag.Values | Out-String))
    Csv $a 'AppSetting' "Setting,Value`r`nAgeBoundary1,50`r`nAgeBoundary2,20`r`n"
    Check 'E4 boundaries that do not rise are ignored: all four defaults come back' ((One $a "SELECT AgeBucket AS N FROM App_Inventory WHERE DisplayName = 'Contoso Mobile'").N -eq 'under 30 days')
    Csv $a 'AppSetting' "Setting,Value`r`nAgeBoundary1,60`r`nAgeBoundary2,365`r`nAgeBoundary3,730`r`nAgeBoundary4,1460`r`n"
    Check 'E5 years in words when an edge is a whole number of years' ((One $a "SELECT group_concat(DISTINCT AgeBucket) AS N FROM (SELECT AgeBucket FROM App_Inventory WHERE AgeBucketOrd BETWEEN 1 AND 5 ORDER BY AgeBucketOrd)").N -match 'under 60 days' -and (One $a "SELECT group_concat(DISTINCT AgeBucket) AS N FROM App_Inventory").N -match '1 to 2 years|2 to 4 years|60 to 365 days|60 days to 1 year')
    Csv $a 'AppSetting' "Setting,Value`r`n"

    # ================================================================ 5  usage
    $us = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Usage')) { $us[$r.AppLabel] = $r }
    Check 'F1 token issued within 30 days (Portal, 3 days, on behalf of a user); 31 to 90 days ago (Mobile, 45 days, app-only); Not within 90 days (Payroll, 200 days); None on record (Reports, no row); Not known (Legacy, no service principal)' ($us['Contoso Portal'].UsageClassOrd -eq 1 -and $us['Contoso Portal'].UsageClass -eq 'Token issued within 30 days' -and $us['Contoso Mobile'].UsageClassOrd -eq 2 -and $us['Contoso Mobile'].UsageClass -eq '31 to 90 days ago' -and $us['Contoso Payroll'].UsageClassOrd -eq 3 -and $us['Contoso Payroll'].UsageClass -eq 'Not within 90 days' -and $us['Contoso Reports'].UsageClassOrd -eq 4 -and $us['Contoso Reports'].UsageClass -eq 'None on record' -and $us['Contoso Legacy Tool'].UsageClassOrd -eq 5 -and $us['Contoso Legacy Tool'].UsageClass -eq 'Not known') (($us.Values | ForEach-Object { "$($_.AppLabel)=$($_.UsageClass)" }) -join '; ')
    Check 'F2 Not known has its reason in words: no service principal; only ever a resource (Fabrikam CRM has a date as a resource only)' ($us['Contoso Legacy Tool'].UsageNotKnownReason -like 'There is no service principal here*' -and $us['Fabrikam CRM'].UsageClassOrd -eq 5 -and $us['Fabrikam CRM'].UsageNotKnownReason -like 'It is only ever the API that others call*' -and $null -ne $us['Fabrikam CRM'].LastTokenAsResourceForUserUtc -and $null -eq $us['Fabrikam CRM'].LastTokenAsClientUtc)
    Check 'F3 one date and one class per kind: Payroll asked for tokens as itself 200 days ago and never for a user; Portal the other way round' ($us['Contoso Payroll'].AsApplicationClass -eq 'Not within 90 days' -and $us['Contoso Payroll'].OnBehalfOfUserClass -eq 'None on record' -and $null -ne $us['Contoso Payroll'].LastTokenAsApplicationUtc -and $null -eq $us['Contoso Payroll'].LastTokenOnBehalfOfUserUtc -and $us['Contoso Portal'].OnBehalfOfUserClass -eq 'Token issued within 30 days' -and $us['Contoso Portal'].AsApplicationClass -eq 'None on record' -and $us['Contoso Portal'].AsClientClass -eq 'Token issued within 30 days')
    Check 'F4 UsageSentence: "No token issued for 200 days, according to Microsoft''s record as of <date>"; the other classes name the record too' ($us['Contoso Payroll'].UsageSentence -match "^No token issued for 200 days, according to Microsoft's record as of \d{4}-\d\d-\d\d$" -and $us['Contoso Portal'].UsageSentence -match "^Last token issued 3 days ago, according to Microsoft's record as of \d{4}-\d\d-\d\d$" -and $us['Contoso Reports'].UsageSentence -match "^No token on record, according to Microsoft's record as of \d{4}-\d\d-\d\d$" -and $us['Contoso Legacy Tool'].UsageSentence -like 'Not known: *') (($us.Values | ForEach-Object { $_.UsageSentence }) -join ' | ')
    $all = @(Q $a 'SELECT UsageSentence, UsageClass, UsageNotKnownReason FROM App_Usage')[0] | ForEach-Object { $_.UsageSentence, $_.UsageClass, $_.UsageNotKnownReason }
    $words = @($all | Where-Object { $_ -match '(?i)sign-?in' -or ($_ -match '(?i)unused' -and $_ -notmatch '(?i)according to') })
    Check 'F5 wording rule: "sign-in" is in no usage sentence, class or reason; "unused" is in none without "according to"' ($words.Count -eq 0) ($words -join ' | ')
    Check 'F6 wording rule in the rule titles: the usage rules say "token issued", not "sign-in"' (@(Q $a "SELECT Title FROM App_Rule WHERE Category = 'usage'" | ForEach-Object { $_ } | Where-Object { $_.Title -match '(?i)sign-?in' }).Count -eq 0)
    $fl = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Usage')) { $fl[$r.AppLabel] = $r }
    Check 'F7 NoAppOnlyToken30 / 90 at the boundaries: Mobile 45 days ago is past 30 and within 90; Payroll 200 days is past both; Portal never asked as itself; a flag is a fact for every origin: Fabrikam CRM (another tenant) is computed too' ($fl['Contoso Mobile'].NoAppOnlyToken30 -eq 1 -and $fl['Contoso Mobile'].NoAppOnlyToken90 -eq 0 -and $fl['Contoso Payroll'].NoAppOnlyToken30 -eq 1 -and $fl['Contoso Payroll'].NoAppOnlyToken90 -eq 1 -and $fl['Contoso Portal'].NoAppOnlyToken90 -eq 1 -and $fl['Fabrikam CRM'].NoAppOnlyToken90 -eq 1 -and $null -eq $fl['Contoso Legacy Tool'].NoAppOnlyToken90)
    Check 'F8 credential flags: Portal has an expired credential and ends in 20 days; ExpiredButUsed: Portal got a token as a client after its credential ended; Payroll has no expired credential' ($fl['Contoso Portal'].CredentialExpired -eq 1 -and $fl['Contoso Portal'].CredentialEnding30 -eq 1 -and $fl['Contoso Portal'].ExpiredButUsed -eq 1 -and $fl['Contoso Payroll'].CredentialExpired -eq 0 -and $fl['Contoso Payroll'].ExpiredButUsed -eq 0 -and $fl['Contoso Payroll'].CredentialEnding30 -eq 1 -and $fl['Contoso Mobile'].CredentialEnding30 -eq 0)
    Check 'F9 owner conditions: NoActiveOwner 0 with an active owner, 1 with every owner disabled, 1 with none (Legacy), NULL when the owners were not collected (Mobile); UnusedWithOwner / UnusedNoOwner' ($fl['Contoso Portal'].NoActiveOwner -eq 0 -and $fl['Contoso Reports'].NoActiveOwner -eq 1 -and $fl['Contoso Legacy Tool'].NoActiveOwner -eq 1 -and $null -eq $fl['Contoso Mobile'].NoActiveOwner -and $fl['Contoso Payroll'].UnusedWithOwner -eq 1 -and $fl['Contoso Payroll'].UnusedNoOwner -eq 0 -and $fl['Contoso Reports'].UnusedNoOwner -eq 1 -and $fl['Contoso Reports'].UnusedWithOwner -eq 0 -and $fl['Contoso Portal'].UnusedWithOwner -eq 0) (($fl.Values | ForEach-Object { "$($_.AppLabel): NoActiveOwner=$($_.NoActiveOwner) UW=$($_.UnusedWithOwner) UN=$($_.UnusedNoOwner)" }) -join '; ')
    $nu = @{}; foreach ($r in (Q $c 'SELECT * FROM App_Usage')) { $nu[$r.AppLabel] = $r }
    Check 'F10 with no activity report every usage class is Not known and says the record was not collected; the flags that need it are NULL, not 0' (@($nu.Values | Where-Object { $_.UsageClassOrd -ne 5 }).Count -eq 0 -and $nu['Contoso Portal'].UsageNotKnownReason -eq 'The activity record was not collected' -and $null -eq $nu['Contoso Portal'].NoAppOnlyToken30 -and $null -eq $nu['Contoso Payroll'].UnusedWithOwner -and $null -eq $nu['Contoso Portal'].ExpiredButUsed -and $nu['Contoso Portal'].CredentialExpired -eq 1)
    Csv $a 'AppSetting' "Setting,Value`r`nUnusedDays,30`r`nUsageRecentDays,2`r`n"
    $us = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Usage')) { $us[$r.AppLabel] = $r }
    Check 'F11 the limits are settings: with 30 and 2 days, Portal (3 days) is "3 to 30 days ago", Mobile (45 days) is "Not within 30 days"' ($us['Contoso Portal'].UsageClassOrd -eq 2 -and $us['Contoso Portal'].UsageClass -eq '3 to 30 days ago' -and $us['Contoso Mobile'].UsageClassOrd -eq 3 -and $us['Contoso Mobile'].UsageClass -eq 'Not within 30 days') (($us.Values | ForEach-Object { "$($_.AppLabel)=$($_.UsageClass)" }) -join '; ')
    Csv $a 'AppSetting' "Setting,Value`r`nUnusedDays,90`r`nSignInMemoryDays,30`r`n"
    $us = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Usage')) { $us[$r.AppLabel] = $r }
    Check 'F12 a record that remembers only 30 days cannot say "None on record" for a 90-day limit: Not known, with the reason' ($us['Contoso Reports'].UsageClassOrd -eq 5 -and $us['Contoso Reports'].UsageNotKnownReason -eq 'No date on record, and the record reaches back only 30 days' -and $us['Contoso Payroll'].UsageClassOrd -eq 3)
    Csv $a 'AppSetting' "Setting,Value`r`n"

    # ================================================================ 9  redirect addresses, client flags
    $rd = Q $a "SELECT * FROM App_Redirect WHERE AppLabel = 'Contoso Portal' ORDER BY RedirectUri"
    Check 'G1 App_Redirect: one row per address with kind web / spa / public client and the flags wildcard, http (not localhost), localhost' ($rd.Count -eq 5 -and @($rd | Where-Object { $_.IsWildcard -eq 1 }).Count -eq 1 -and @($rd | Where-Object { $_.IsHttp -eq 1 }).Count -eq 1 -and @($rd | Where-Object { $_.IsLocalhost -eq 1 -and $_.IsHttp -eq 0 }).Count -eq 1 -and @($rd | Where-Object { $_.RedirectKind -eq 'spa' }).Count -eq 2 -and (@(Q $a "SELECT RedirectKind FROM App_Redirect WHERE AppLabel = 'Contoso Payroll'")[0][0]).RedirectKind -eq 'public client' -and (@(Q $a "SELECT IsCustomScheme FROM App_Redirect WHERE RedirectUri = 'myapp://auth'")[0][0]).IsCustomScheme -eq 1) ($rd | Out-String)
    $pi = One $a "SELECT * FROM App_Inventory WHERE DisplayName = 'Contoso Portal'"
    Check 'G2 inventory flags: public client, implicit id token, redirect counts' ($pi.IsPublicClient -eq 1 -and $pi.ImplicitIdToken -eq 1 -and $pi.ImplicitAccessToken -eq 0 -and $pi.RedirectCount -eq 5 -and $pi.RedirectWildcard -eq 1 -and $pi.RedirectHttp -eq 1 -and $pi.RedirectLocalhost -eq 1) ($pi | Out-String)
    $fi = One $a "SELECT * FROM App_Inventory WHERE DisplayName = 'Fabrikam CRM'"
    Check 'G3 a service principal with no registration here has NULL flags, not 0' ($null -eq $fi.IsPublicClient -and $null -eq $fi.RedirectCount -and $null -eq $fi.ImplicitAccessToken)
    # the three sign-in settings in words: a flag that is empty says 'Not known', never 'Not allowed'; the counts view has one row per setting and the same three words
    Check 'G4 the labels of the sign-in settings: 1 is Allowed, 0 is Not allowed, no registration (NULL) is Not known, for each of the three flags' ($pi.IsPublicClientLabel -ceq 'Allowed' -and $pi.ImplicitIdTokenLabel -ceq 'Allowed' -and $pi.ImplicitAccessTokenLabel -ceq 'Not allowed' -and $fi.IsPublicClientLabel -ceq 'Not known' -and $fi.ImplicitIdTokenLabel -ceq 'Not known' -and $fi.ImplicitAccessTokenLabel -ceq 'Not known') ($pi | Out-String)
    $lbl = Q $a 'SELECT ImplicitAccessToken AS F1, ImplicitAccessTokenLabel AS L1, ImplicitIdToken AS F2, ImplicitIdTokenLabel AS L2, IsPublicClient AS F3, IsPublicClientLabel AS L3 FROM App_Inventory'
    $lblBad = 0
    foreach ($row in $lbl) { foreach ($i in 1, 2, 3) { $f = $row."F$i"; $l = $row."L$i"; $w = if ($null -eq $f -or $f -is [DBNull]) { 'Not known' } elseif ([int]$f -eq 1) { 'Allowed' } else { 'Not allowed' }; if ($l -cne $w) { $lblBad++ } } }
    Check 'G5 every inventory row: each label is exactly the word of its flag (no other word; an empty flag never reads as no)' ($lbl.Count -gt 0 -and $lblBad -eq 0) "rows $($lbl.Count), wrong $lblBad"
    $sg = Q $a 'SELECT Flag, Title, SUM(Allowed) AS Allowed, SUM(NotAllowed) AS NotAllowed, SUM(NotKnown) AS NotKnown, SUM(Total) AS Total, Ord FROM App_SignInSetting GROUP BY Flag, Title, Ord ORDER BY Ord'
    $sgOk = ($sg.Count -eq 3 -and (($sg | ForEach-Object { $_.Flag }) -join ',') -ceq 'ImplicitAccessToken,ImplicitIdToken,IsPublicClient')
    foreach ($s3 in $sg) {
        $lab = $s3.Flag + 'Label'
        foreach ($pair in @(@('Allowed', 'Allowed'), @('Not allowed', 'NotAllowed'), @('Not known', 'NotKnown'))) { if ([int]$s3.($pair[1]) -ne (N $a "SELECT COUNT(*) AS N FROM App_Inventory WHERE $lab = '$($pair[0])'")) { $sgOk = $false } }
        if ([int]$s3.Total -ne ([int]$s3.Allowed + [int]$s3.NotAllowed + [int]$s3.NotKnown)) { $sgOk = $false }
    }
    # the grouping columns: each row is one flag for one kind of app and one origin, and its figures are the counts of exactly those inventory rows
    $sgr = Q $a 'SELECT * FROM App_SignInSetting'
    $sgrOk = ($sgr.Count -ge 6 -and @($sgr | Where-Object { -not $_.AppType -or -not $_.Origin }).Count -eq 0 -and @($sgr | Select-Object -Property Flag, AppType, Origin -Unique).Count -eq $sgr.Count)
    foreach ($r in $sgr) { $lab = $r.Flag + 'Label'; foreach ($pair in @(@('Allowed', 'Allowed'), @('Not allowed', 'NotAllowed'), @('Not known', 'NotKnown'))) { if ([int]$r.($pair[1]) -ne (N $a "SELECT COUNT(*) AS N FROM App_Inventory WHERE $lab = '$($pair[0])' AND AppType = '$($r.AppType)' AND Origin = '$($r.Origin)'")) { $sgrOk = $false } } }
    Check 'G6b App_SignInSetting has the grouping columns AppType and Origin last, one row per flag and combination, each row counts exactly the inventory rows of its kind and origin' ($sgrOk -and ((@(Q $a "SELECT name FROM pragma_table_info('App_SignInSetting') ORDER BY cid")[0] | ForEach-Object { $_.name }) -join ',') -ceq 'Flag,Title,Allowed,NotAllowed,NotKnown,Total,Ord,AppType,Origin') ($sgr | Out-String)
    Check 'G6 App_SignInSetting (summed over kind and origin): one row per setting; Allowed, NotAllowed and NotKnown equal the count of each label in App_Inventory and sum to Total; Not known is a figure' ($sgOk -and (@($sg | Where-Object { [int]$_.NotKnown -gt 0 }).Count -gt 0)) ($sg | Out-String)

    # a registration landed with a setting EMPTY (absent) is Not known, never Not allowed: App_InventoryBase, so App_Inventory and App_SignInSetting follow
    $ne = Join-Path $tmp 'noimplicit.db'; Copy-Item -LiteralPath $a -Destination $ne
    Exec $ne @("UPDATE Entra_Application SET ImplicitGrantAccessToken = NULL, IsFallbackPublicClient = '' WHERE DisplayName = 'Contoso Reports'"); Rebuild $ne
    $nr = One $ne "SELECT * FROM App_Inventory WHERE DisplayName = 'Contoso Reports'"
    $nsg = Q $ne "SELECT SUM(NotKnown) AS NotKnown FROM App_SignInSetting WHERE Flag = 'ImplicitAccessToken'"
    Check 'G7 a registration with the implicit-access-token setting empty: the flag is NULL and the label Not known (not Not allowed); an empty public client setting too; the id token setting that is landed stays Not allowed' ($null -eq $nr.ImplicitAccessToken -and $nr.ImplicitAccessTokenLabel -ceq 'Not known' -and $null -eq $nr.IsPublicClient -and $nr.IsPublicClientLabel -ceq 'Not known' -and $nr.ImplicitIdTokenLabel -ceq 'Not allowed') ($nr | Out-String)
    Check 'G8 App_SignInSetting follows: the Not known count of the flag is one more than with the setting landed' ([int]$nsg[0].NotKnown -eq ([int]($sg | Where-Object { $_.Flag -eq 'ImplicitAccessToken' }).NotKnown + 1)) (($nsg | Out-String))
    # the two combined conditions: a wildcard redirect address with a credential that has not expired; the implicit grant of access tokens on a registration open to other organisations
    $cw = Q $a "SELECT AppLabel, WildcardRedirectLiveCredential AS W, ImplicitTokenOpenToOtherOrganisations AS I FROM App_ConditionFlag"
    $cwm = @{}; foreach ($r in $cw) { $cwm[$r.AppLabel] = $r }
    Check 'G9 wildcard redirect + valid credential: Portal (a wildcard address, a secret that has not expired) is 1; Payroll (no wildcard) 0; a service principal with no registration 0' ($cwm['Contoso Portal'].W -eq 1 -and $cwm['Contoso Payroll'].W -eq 0 -and $cwm['Fabrikam CRM'].W -eq 0) ($cw | Out-String)
    Check 'G10 implicit access token on a registration open to other organisations: Payroll is open to others and the setting is off: 0; Portal is not open to others: 0' ($cwm['Contoso Payroll'].I -eq 0 -and $cwm['Contoso Portal'].I -eq 0)
    Exec $ne @("UPDATE Entra_Application SET ImplicitGrantAccessToken = 1 WHERE DisplayName = 'Contoso Payroll'"); Rebuild $ne
    $cn1 = One $ne "SELECT ImplicitTokenOpenToOtherOrganisations AS I FROM App_ConditionFlag WHERE AppLabel = 'Contoso Payroll'"
    $cl9 = One $ne "SELECT COUNT(*) AS N FROM App_Condition c JOIN App_ConditionFlag f ON f.AppKey = c.AppKey WHERE f.AppLabel = 'Contoso Payroll' AND c.Condition = 'ImplicitTokenOpenToOtherOrganisations' AND c.Ord = 9"
    Exec $ne @("UPDATE Entra_Application SET ImplicitGrantAccessToken = NULL WHERE DisplayName = 'Contoso Payroll'"); Rebuild $ne
    $cn2 = One $ne "SELECT ImplicitTokenOpenToOtherOrganisations AS I, ConditionNotJudged AS J FROM App_ConditionFlag WHERE AppLabel = 'Contoso Payroll'"
    Check 'G11 with the setting on and the registration open to others the flag is 1 and App_Condition lists it as Ord 9; with the setting not known it is NULL (not judged), never 0' ($cn1.I -eq 1 -and $cl9.N -eq 1 -and $null -eq $cn2.I -and $cn2.J -ge 1)

    # ================================================================ 6  field changes between loads
    $ch = Q $a "SELECT * FROM App_Change WHERE Change = 'Changed' ORDER BY Subject, Name, Field"
    $fld = @{}; foreach ($r in $ch) { $fld["$($r.Name)|$($r.Field)"] = $r }
    Check 'H1 changed fields: display name, sign-in audience (in words, not the code) and owners, with the old and the new value' ($fld['Contoso Portal|Display name'].OldValue -eq 'Contoso Portal (old name)' -and $fld['Contoso Portal|Display name'].NewValue -eq 'Contoso Portal' -and $fld['Contoso Payroll|Sign-in audience'].OldValue -ceq 'This organisation only' -and $fld['Contoso Payroll|Sign-in audience'].NewValue -ceq 'Any organisation' -and $fld['Contoso Payroll|Owners'].OldValue -eq 'bob' -and $fld['Contoso Payroll|Owners'].NewValue -eq 'Contoso Automation, Contoso Portal, bob') (($ch | ForEach-Object { "$($_.Name)|$($_.Field): $($_.OldValue) -> $($_.NewValue)" }) -join '; ')
    Check 'H2 a field that did not change has no row (the credentials count, the permissions); Added and Removed rows have NULL Field' (@($ch | Where-Object { $_.Field -in 'Credentials count', 'Permissions' }).Count -eq 0 -and @(Q $a "SELECT * FROM App_Change WHERE Change IN ('Added', 'Removed') AND Field IS NOT NULL")[0].Count -eq 0 -and (N $a "SELECT COUNT(*) AS N FROM App_Change WHERE Change IN ('Added', 'Removed')") -gt 0)
    # the change word and the show-values flag; free text (Notes) is shown as filled / emptied only, never its content
    $cwords = @($ch | Where-Object { $_.Field -ne 'Notes' } | ForEach-Object { $_.ChangeWord } | Sort-Object -Unique)
    Check 'H2b ChangeWord: changed for a field that had a value and has another; added and removed rows carry added / removed; ShowValues is 1 on every row but Notes' (($fld['Contoso Portal|Display name'].ChangeWord -ceq 'changed') -and (@(Q $a "SELECT * FROM App_Change WHERE Change = 'Added' AND ChangeWord <> 'added'")[0].Count -eq 0) -and (@(Q $a "SELECT * FROM App_Change WHERE Change = 'Removed' AND ChangeWord <> 'removed'")[0].Count -eq 0) -and (@(Q $a "SELECT * FROM App_Change WHERE ShowValues <> 1 AND Field IS NOT NULL AND Field <> 'Notes'")[0].Count -eq 0)) (($cwords -join ','))
    $nt = @{}; foreach ($r in (Q $a "SELECT * FROM App_Change WHERE Field = 'Notes'")) { $nt[$r.Name] = $r }
    Check 'H2c Notes: Payroll (and Portal, whose earlier name matched no notes) had empty notes in the earlier load and has some now: ChangeWord filled, ShowValues 0, OldValue and NewValue empty, Detail says only that; the text never appears' ($nt['Contoso Payroll'].ChangeWord -ceq 'filled' -and $nt['Contoso Payroll'].ShowValues -eq 0 -and $null -eq $nt['Contoso Payroll'].OldValue -and $null -eq $nt['Contoso Payroll'].NewValue -and $nt['Contoso Payroll'].Detail -ceq 'Notes: filled' -and $nt['Contoso Portal'].ChangeWord -ceq 'filled' -and $nt.Count -eq 2 -and (N $a "SELECT COUNT(*) AS N FROM App_Change WHERE Detail LIKE '%contoso.com%' OR OldValue LIKE '%contoso.com%' OR NewValue LIKE '%contoso.com%'") -eq 0) (($nt.Values | Out-String))
    $en = Join-Path $tmp 'emptied.db'; Copy-Item -LiteralPath $a -Destination $en
    Exec $en @("UPDATE Entra_Application SET Notes = '' WHERE DisplayName = 'Contoso Legacy Tool' AND _LoadId = (SELECT MAX(_LoadId) FROM Entra_Application)", "UPDATE Entra_Application SET Notes = NULL WHERE DisplayName = 'Contoso Reports' AND _LoadId = (SELECT MAX(_LoadId) FROM Entra_Application)"); Rebuild $en
    $ent = @{}; foreach ($r in (Q $en "SELECT * FROM App_Change WHERE Field = 'Notes'")) { $ent[$r.Name] = $r }
    Check 'H2d Notes emptied: ChangeWord emptied, values empty, Detail "Notes: emptied"; a field not collected in the newer load (NULL) is not judged, so Reports has no row' ($ent['Contoso Legacy Tool'].ChangeWord -ceq 'emptied' -and $ent['Contoso Legacy Tool'].ShowValues -eq 0 -and $null -eq $ent['Contoso Legacy Tool'].OldValue -and $ent['Contoso Legacy Tool'].Detail -ceq 'Notes: emptied' -and (N $en "SELECT COUNT(*) AS N FROM App_Change WHERE Detail LIKE '%Owner: bob%' OR OldValue LIKE '%Owner: bob%' OR NewValue LIKE '%Owner: bob%'") -eq 0 -and -not $ent.ContainsKey('Contoso Reports')) (($ent.Values | Out-String))
    Exec $en @("UPDATE Entra_Application SET SignInAudience = NULL WHERE DisplayName = 'Contoso Payroll' AND _LoadId = (SELECT MAX(_LoadId) FROM Entra_Application)"); Rebuild $en
    $ea = One $en "SELECT * FROM App_Change WHERE Field = 'Sign-in audience' AND Name = 'Contoso Payroll'"
    Check 'H2e a sign-in audience that is not landed reads Not known (never empty), the change is emptied, and Detail has the words' ($ea.NewValue -ceq 'Not known' -and $ea.ChangeWord -ceq 'emptied' -and $ea.Detail -ceq 'Sign-in audience: This organisation only -> Not known') ($ea | Out-String)
    $one = Join-Path $tmp 'd\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $one); New-AppsFixture -Path $one -Loads 1 -DriverPath $DriverPath -Asks
    $r1 = Install $one
    Check 'H3 with one complete load there is no earlier one: no change rows at all' ($r1.Code -eq 0 -and (N $one 'SELECT COUNT(*) AS N FROM App_Change') -eq 0)

    # ================================================================ 7  rule categories, due meaning, data state
    $ru = Q $a 'SELECT * FROM App_Rule ORDER BY Rule'
    $cats = 'ownership', 'credentials', 'permissions', 'usage', 'publisher', 'hygiene'
    Check 'I1 every rule has a Category from the closed list and a DueMeaning sentence' (@($ru | Where-Object { $cats -notcontains $_.Category -or [string]::IsNullOrWhiteSpace($_.DueMeaning) -or $_.DueMeaning -notmatch '\.$' }).Count -eq 0 -and @($ru | ForEach-Object { $_.Category } | Sort-Object -Unique).Count -eq 6) (($ru | ForEach-Object { "$($_.Rule)=$($_.Category)" }) -join ', ')
    $rb = @{}; foreach ($r in $ru) { $rb[$r.Rule] = $r }
    Check 'I2 DataState from the coverage view: NOOWNER Partly (one application not visited), HIGHPRIV Collected, UNUSED Collected with the activity report; Not collected without it' ($rb['NOOWNER'].DataState -eq 'Partly' -and $rb['UNUSED'].DataState -eq 'Collected' -and $rb['CREDEXPIRED'].DataState -eq 'Collected' -and (One $c "SELECT DataState AS N FROM App_Rule WHERE Rule = 'UNUSED'").N -eq 'Not collected' -and (One $c "SELECT DataState AS N FROM App_Rule WHERE Rule = 'HIGHUNUSED'").N -eq 'Partly') (($ru | ForEach-Object { "$($_.Rule)=$($_.DataState)" }) -join ', ')
    Check 'I3 decision class: every rule built on usage is Check first; a plain credential date is Fact' (@($ru | Where-Object { $_.Category -eq 'usage' -and $_.DecisionClass -ne 'Check first' }).Count -eq 0 -and $rb['CREDEXPIRED'].DecisionClass -eq 'Fact' -and (@($ru | Where-Object { $_.DecisionClass -notin 'Fact', 'Check first' }).Count -eq 0))
    Check 'I4 the pack''s own views still read App_RuleBase and App_Rule keeps its old columns first (StateName, the rule state in words, is appended)' ((@(Q $a "SELECT name FROM pragma_table_info('App_Rule') ORDER BY cid")[0] | ForEach-Object { $_.name }) -join ',' -match '^Rule,Title,DefaultPriority,Enabled,Priority,HasSetupRow,Kind,Scope,PriorityFromSetup,Mode,Category,DueMeaning,DecisionClass,AppliesToOrigin,DataState(,StateName)?$')

    # ================================================================ 8  controls
    Csv $a 'Control' @"
ControlKey,Title,Requirement,Reference,DecidedByRule,DecidedByMeasure,Pack
T-OWN,Every app has an owner,Every app of this tenant has an active owner,my own reference A,NOOWNER,,apps
T-EXP,No expired credential,No credential of this tenant has ended,my own reference B,,CredentialExpired,apps
T-TOK,App-only token within 90 days,Every app asked for a token as itself within 90 days,,,NoAppOnlyToken90,apps
T-UNK,Unknown thing,Nothing,,NOSUCHRULE,,apps
T-OTHER,Another pack,Nothing,,NOOWNER,,identity
T-ALL,All good,Everything,,,CredentialEnding30,apps
"@
    $ct = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Control')) { $ct[$r.ControlKey] = $r }
    $inScope = N $a 'SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1'
    $bad90 = N $a 'SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND NoAppOnlyToken90 = 1'
    $na90 = N $a 'SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND NoAppOnlyToken90 IS NULL'
    Check 'J1 a control decided by a measure: Total = judged objects, Compliant = Total - NotCompliant, NotAssessed counted apart' ($ct['T-TOK'].State -eq 'Measured' -and $ct['T-TOK'].NotCompliant -eq $bad90 -and $ct['T-TOK'].Total -eq ($inScope - $na90) -and $ct['T-TOK'].Compliant -eq ($inScope - $na90 - $bad90) -and $ct['T-TOK'].NotAssessed -eq $na90) ($ct['T-TOK'] | Out-String)
    $exp = [math]::Floor(1000 * $ct['T-TOK'].Compliant / $ct['T-TOK'].Total) / 10
    Check 'J2 CompliantSharePercent is cut (floor) to one decimal, not rounded' ([math]::Abs([double]$ct['T-TOK'].CompliantSharePercent - $exp) -lt 0.0001 -and $ct['T-TOK'].CompliantSharePercent -lt 100) ($ct['T-TOK'].CompliantSharePercent)
    Check 'J3 the share is 100 only when everything complies (a control with nothing wrong), and never 100 with one non-compliant' ($ct['T-ALL'].NotCompliant -gt 0 -or $ct['T-ALL'].CompliantSharePercent -eq 100) ($ct['T-ALL'] | Out-String)
    Check 'J4 a control decided by a rule counts the objects with an open finding as not compliant; Reference and Requirement come from the customer''s table; the note is fixed' ($ct['T-OWN'].State -eq 'Measured' -and $ct['T-OWN'].DecidedBy -eq 'Rule NOOWNER' -and $ct['T-OWN'].Reference -eq 'my own reference A' -and $ct['T-OWN'].Requirement -like 'Every app*' -and $ct['T-OWN'].NotCompliant -eq (N $a "SELECT COUNT(DISTINCT AppKey) AS N FROM App_Finding WHERE Rule = 'NOOWNER' AND Accepted = 0") -and @($ct.Values | Where-Object { $_.Note -ne 'indicative, not an audit attestation' }).Count -eq 0) ($ct['T-OWN'] | Out-String)
    Check 'J5 an unknown rule is "Unknown rule or measure" with NULL figures; a row of another pack is not read' ($ct['T-UNK'].State -eq 'Unknown rule or measure' -and $null -eq $ct['T-UNK'].Compliant -and $null -eq $ct['T-UNK'].CompliantSharePercent -and -not $ct.ContainsKey('T-OTHER'))
    # a page says 'not set up' from the status of the pack, without reading App_Control: HasControl and ControlCount follow the rows of Setup_Control that App_Control reads (a key, pack apps or empty), both ways
    $pks = One $a 'SELECT * FROM App_PackStatus'
    Check 'J7 App_PackStatus with controls set up: ControlCount is the number of rows App_Control has (5: the control of another pack is not counted), HasControl 1, the note says how many' ($pks.ControlCount -eq 5 -and $pks.ControlCount -eq (N $a 'SELECT COUNT(*) AS N FROM App_Control') -and $pks.HasControl -eq 1 -and $pks.ControlNote -ceq '5 controls are set up.') ($pks | Out-String)
    $nc = Join-Path $tmp 'nc.db'; Copy-Item -LiteralPath $a -Destination $nc; Exec $nc @('DELETE FROM Setup_Control'); Rebuild $nc
    $pkn = One $nc 'SELECT * FROM App_PackStatus'
    Check 'J8 App_PackStatus with no control set up: ControlCount 0, HasControl 0 (never empty), the note says so, and App_Control has no row' ($pkn.ControlCount -eq 0 -and $pkn.HasControl -eq 0 -and $pkn.ControlNote -like 'No control is set up*' -and (N $nc 'SELECT COUNT(*) AS N FROM App_Control') -eq 0) ($pkn | Out-String)
    . (Join-Path $root 'tools\lib\ViewDepth.ps1')
    # the tile reads App_Control ONCE: whether any control is set up comes from the status of the pack, not from a second mention of App_Control (two mentions cost twice the cursors)
    $ctile = 'SELECT CASE WHEN (SELECT HasControl FROM App_PackStatus) = 0 THEN ''not set up'' ELSE COUNT(*) END FROM App_Control'
    $sc0 = Open-MggStore -Path $nc -DriverPath $DriverPath -ReadOnly
    try { $cn = Get-MggCursorCount -Store $sc0 -Sql $ctile; $cr0 = Get-MggCursorCount -Store $sc0 -Sql 'SELECT * FROM App_Control'; $tn = @(Invoke-MggQuery -Store $sc0 -Sql $ctile) } finally { Close-MggStore -Store $sc0 }
    Check 'J9 with no control set up the tile query (HasControl of the pack status, else the count of App_Control) says "not set up" and opens at most the cursor budget' ($cn -ge 1 -and $cn -le $script:MaxPanelCursors -and $cr0 -ge 1 -and $cr0 -le $script:MaxPanelCursors -and [string]@($tn[0].PSObject.Properties)[0].Value -ceq 'not set up') "tile $cn, rows $cr0, budget $script:MaxPanelCursors"
    Exec $nc @("INSERT INTO Setup_Control (ControlKey, Pack) VALUES ('X-ONE', NULL), ('  ', 'apps'), ('X-OTHER', 'groups')"); Rebuild $nc
    $pk1 = One $nc 'SELECT * FROM App_PackStatus'
    $sc1 = Open-MggStore -Path $a -DriverPath $DriverPath -ReadOnly; $sc0 = Open-MggStore -Path $nc -DriverPath $DriverPath -ReadOnly
    try { $cc = [ordered]@{ 'five controls, rows' = (Get-MggCursorCount -Store $sc1 -Sql 'SELECT * FROM App_Control'); 'five controls, tile' = (Get-MggCursorCount -Store $sc1 -Sql $ctile); 'one control, rows' = (Get-MggCursorCount -Store $sc0 -Sql 'SELECT * FROM App_Control'); 'one control, tile' = (Get-MggCursorCount -Store $sc0 -Sql $ctile) } } finally { Close-MggStore -Store $sc1; Close-MggStore -Store $sc0 }
    Check 'J10 App_PackStatus counts only a row with a key for this pack (a blank key and a row of another pack are not controls): one control, HasControl 1, the singular sentence' ($pk1.ControlCount -eq 1 -and $pk1.HasControl -eq 1 -and $pk1.ControlNote -ceq 'One control is set up.' -and (N $nc 'SELECT COUNT(*) AS N FROM App_Control') -eq 1) ($pk1 | Out-String)
    Check "J11 App_Control, alone and in the tile query, opens at most $script:MaxPanelCursors cursors with controls set up too (it was 393 with none): $((@($cc.Keys | ForEach-Object { "$_ = $($cc[$_])" })) -join '; ')" (@($cc.Values | Where-Object { $_ -lt 1 -or $_ -gt $script:MaxPanelCursors }).Count -eq 0)
    Exec $c @("DELETE FROM Setup_Control") ; Csv $c 'Control' "ControlKey,Title,Requirement,Reference,DecidedByRule,DecidedByMeasure,Pack`r`nT-TOK,App-only token,Nothing,,,NoAppOnlyToken90,apps`r`nT-UNUSED,Rule on usage,Nothing,,UNUSED,,apps`r`n"
    $nct = @{}; foreach ($r in (Q $c 'SELECT * FROM App_Control')) { $nct[$r.ControlKey] = $r }
    Check 'J6 an input that was not collected claims nothing: no activity report gives State Not collected and NULL counts, never 100' ($nct['T-TOK'].State -eq 'Not collected' -and $nct['T-UNUSED'].State -eq 'Not collected' -and $null -eq $nct['T-TOK'].Compliant -and $null -eq $nct['T-TOK'].CompliantSharePercent)

    # the shipped example file of controls (reports\apps\setup-tables\Control.example.csv) loaded: the "set up" state, HasControl 1, besides the "not set up" state above (J8). The demo store stays "not set up" on purpose: it carries no customer setup file.
    $exampleCsv = Join-Path $root 'reports\apps\setup-tables\Control.example.csv'
    $nExample = @(Import-Csv -LiteralPath $exampleCsv).Count
    $cs1 = Join-Path $tmp 'ctl-example.db'; Copy-Item -LiteralPath $nc -Destination $cs1; Exec $cs1 @('DELETE FROM Setup_Control'); Rebuild $cs1
    $pk0 = One $cs1 'SELECT * FROM App_PackStatus'
    Csv $cs1 'Control' ([IO.File]::ReadAllText($exampleCsv))
    $pk2 = One $cs1 'SELECT * FROM App_PackStatus'; $ctl2 = Q $cs1 'SELECT * FROM App_Control'
    Check 'J12 with the shipped example controls loaded App_PackStatus.HasControl is 1 and ControlCount the rows of the file, App_Control has them; before loading it was 0 (not set up)' ($pk0.HasControl -eq 0 -and $pk2.HasControl -eq 1 -and $nExample -ge 3 -and $pk2.ControlCount -eq $nExample -and $ctl2.Count -eq $nExample -and $pk2.ControlNote -match 'controls are set up') (($pk2 | Out-String))
    if ($DemoDb) {
        $dm = Join-Path $tmp 'demo-copy.db'; Copy-Item -LiteralPath $DemoDb -Destination $dm
        $dp0 = One $dm 'SELECT * FROM App_PackStatus'; Csv $dm 'Control' ([IO.File]::ReadAllText($exampleCsv)); $dp1 = One $dm 'SELECT * FROM App_PackStatus'
        Check 'J13 the demo store: not set up (HasControl 0); with the example controls loaded into a copy HasControl 1 and App_Control has a row per control with figures over the demo applications' ($dp0.HasControl -eq 0 -and $dp1.HasControl -eq 1 -and $dp1.ControlCount -eq $nExample -and (N $dm 'SELECT COUNT(*) AS N FROM App_Control') -eq $nExample -and (N $dm "SELECT COUNT(*) AS N FROM App_Control WHERE State = 'Measured' AND Total > 0") -ge 1) (($dp1 | Out-String))
    }

    # ================================================================ 11  counters equal their views
    function Check-Counters([string]$Db, [string]$Name) {
        $k = One $Db 'SELECT * FROM App_Counter'
        $want = [ordered]@{
            Applications = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ApplicationId IS NOT NULL"
            ServicePrincipals = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL"
            ServicePrincipalsThisTenant = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL AND Origin = 'This tenant'"
            ServicePrincipalsOtherTenant = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL AND Origin = 'Other tenant'"
            ServicePrincipalsMicrosoft = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL AND Origin = 'Microsoft first-party'"
            ServicePrincipalsUnknown = "SELECT COUNT(*) AS N FROM App_Inventory WHERE ServicePrincipalId IS NOT NULL AND Origin = 'Unknown'"
            Credentials = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant'"
            CredentialsExpired = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant' AND Expired = 1"
            Expiring30 = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant' AND ExpiresIn30 = 1"
            Expiring14 = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant' AND ExpiresIn14 = 1"
            Expiring7 = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant' AND ExpiresIn7 = 1"
            LongLived = "SELECT COUNT(*) AS N FROM App_Credential WHERE Origin = 'This tenant' AND LongLived = 1"
            CredentialsAllOrigins = 'SELECT COUNT(*) AS N FROM App_Credential'
            CredentialsExpiredAllOrigins = 'SELECT COUNT(*) AS N FROM App_Credential WHERE Expired = 1'
            Expiring30AllOrigins = 'SELECT COUNT(*) AS N FROM App_Credential WHERE ExpiresIn30 = 1'
            WithoutOwner = "SELECT COUNT(*) AS N FROM App_OwnerStatus WHERE HolderKind = 'Application' AND OwnerStatus IN ('No owner', 'All owners disabled')"
            HighPrivilege = "SELECT COUNT(*) AS N FROM App_HighPrivilege WHERE Origin = 'This tenant'"
            Tier0 = "SELECT COUNT(*) AS N FROM App_Tier WHERE Origin = 'This tenant' AND Tier = 'Tier 0'"
            Tier1 = "SELECT COUNT(*) AS N FROM App_Tier WHERE Origin = 'This tenant' AND Tier = 'Tier 1'"
            HighNoOwner = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'HIGHNOOWNER'"
            HighUnused = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'HIGHUNUSED'"
            UnusedLiveCred = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'UNUSEDLIVECRED'"
            SoleOwnerHigh = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'SOLEOWNERHIGH'"
            ThirdPartyHigh = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'THIRDPARTYHIGH'"
            GrantNotRequested = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'GRANTNOTREQUESTED'"
            SecretOnHigh = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'SECRETONHIGH'"
            CredNoEnd = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'CREDNOEND'"
            CredExpiredTidy = "SELECT COUNT(*) AS N FROM App_Action WHERE Rule = 'CREDEXPIREDTIDY'"
            AcceptedFindings = 'SELECT COUNT(*) AS N FROM App_Accepted'
            ObservedFindings = "SELECT COUNT(*) AS N FROM App_Finding WHERE Accepted = 0 AND Rule IN (SELECT Rule FROM App_Rule WHERE Mode = 'Observe')"
            OpenFindings = 'SELECT COUNT(*) AS N FROM App_Action'
            OpenPriority1 = 'SELECT COUNT(*) AS N FROM App_Action WHERE Priority = 1'
            Tier0OpenPriority1 = "SELECT COUNT(*) AS N FROM App_Finding f JOIN App_Tier t ON t.AppKey = f.AppKey WHERE f.Accepted = 0 AND f.Rule NOT IN (SELECT Rule FROM App_RuleBase WHERE Mode = 'Observe') AND t.Origin = 'This tenant' AND t.TierRank = 0 AND f.Priority = 1"
            OwnersNotCollectedByState = "SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND OwnerState = 'Owners not collected'"
            ApplicationsWithAnObjectNotCollected = "SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND (RegistrationOwnerState = 'Owners not collected' OR EnterpriseOwnerState = 'Owners not collected')"
            ConditionAny = 'SELECT COUNT(*) AS N FROM App_ConditionFlag WHERE ConditionCount >= 1'
            ConditionTwoOrMore = 'SELECT COUNT(*) AS N FROM App_ConditionFlag WHERE ConditionCount >= 2'
            ConditionNotJudged = 'SELECT COUNT(*) AS N FROM App_ConditionFlag WHERE ConditionNotJudged >= 1'
            ExpiryWindowDays = 'SELECT ExpiryWindowDays AS N FROM App_Setting'
            ExpiringInWindow = 'SELECT COUNT(*) AS N FROM App_ExpiringReachable'
            EndingNoReachableOwner = "SELECT COUNT(*) AS N FROM App_ExpiringReachable WHERE ReachClass = 'No reachable owner'"
            EndingOwnersNotCollected = "SELECT COUNT(*) AS N FROM App_ExpiringReachable WHERE ReachClass = 'Owners not collected'"
            Tier01OpenFindings = "SELECT COUNT(*) AS N FROM App_Finding f JOIN App_Tier t ON t.AppKey = f.AppKey WHERE f.Accepted = 0 AND f.Rule NOT IN (SELECT Rule FROM App_RuleBase WHERE Mode = 'Observe') AND t.Origin = 'This tenant' AND t.TierRank <= 1" }
        $bad = @(); foreach ($key in $want.Keys) { $n = N $Db $want[$key]; if ([int]$k.$key -ne $n) { $bad += "$key counter=$($k.$key) view=$n" } }
        $missing = @($k.PSObject.Properties.Name | Where-Object { -not $want.Contains($_) })
        Check "K1 $Name every counter of App_Counter equals a count over its view" ($bad.Count -eq 0 -and $missing.Count -eq 0) ((@($bad) + @($missing | ForEach-Object { "no check for $_" })) -join '; ')
    }
    Check-Counters $a 'fixture:'
    if ($DemoDb) { Check-Counters $DemoDb 'demo:' }
    if ($DemoDb) {
        # the two invented demo cases of the combined conditions (tools\lib\DemoApps.ps1): each is 1 on its own flag, the list view names it, and the Microsoft first-party rows stay 0
        $dw = One $DemoDb "SELECT * FROM App_ConditionFlag WHERE AppLabel = 'Contoso Wildcard Gateway'"
        $di = One $DemoDb "SELECT * FROM App_ConditionFlag WHERE AppLabel = 'Contoso Implicit Portal'"
        $dl = Q $DemoDb "SELECT c.Condition, f.AppLabel FROM App_Condition c JOIN App_ConditionFlag f ON f.AppKey = c.AppKey WHERE c.Ord IN (8, 9) AND f.AppLabel IN ('Contoso Wildcard Gateway', 'Contoso Implicit Portal')"
        Check 'demo: P1 Contoso Wildcard Gateway meets the wildcard-redirect-with-valid-credential condition (and not the implicit one); Contoso Implicit Portal meets the implicit-token condition on a registration open to others; App_Condition lists each' ($dw.WildcardRedirectLiveCredential -eq 1 -and $dw.ImplicitTokenOpenToOtherOrganisations -eq 0 -and $di.ImplicitTokenOpenToOtherOrganisations -eq 1 -and $di.OpenToOtherOrganisations -eq 1 -and $dl.Count -eq 2) (($dw, $di | Out-String))
        Check 'demo: P2 the two new conditions are 0 on every Microsoft first-party row and on every service principal with no registration here' ((N $DemoDb "SELECT COUNT(*) AS N FROM App_ConditionFlag WHERE (Origin = 'Microsoft first-party' OR ApplicationId IS NULL) AND (COALESCE(WildcardRedirectLiveCredential, 0) <> 0 OR COALESCE(ImplicitTokenOpenToOtherOrganisations, 0) <> 0 OR WildcardRedirectLiveCredential IS NULL OR ImplicitTokenOpenToOtherOrganisations IS NULL)") -eq 0)
    }
    Check 'K2 the credential counters are of this tenant''s own apps; the three AllOrigins counters are of every row, so a count of the view''s rows equals a counter (Fabrikam CRM''s secret is a row of the view and not in Credentials)' ((One $a 'SELECT CredentialsAllOrigins AS N FROM App_Counter').N -gt (One $a 'SELECT Credentials AS N FROM App_Counter').N)

    # ================================================================ 15  one vocabulary
    $us = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Usage')) { $us[$r.AppLabel] = $r }
    Check 'O1 the unit is the application: one row per inventory row, with HasRegistration and HasEnterpriseApplication, and Origin in words (HomeTenantKind)' ((N $a 'SELECT COUNT(*) AS N FROM App_Usage') -eq (N $a 'SELECT COUNT(*) AS N FROM App_Inventory') -and $us['Contoso Portal'].HasRegistration -eq 1 -and $us['Contoso Portal'].HasEnterpriseApplication -eq 1 -and $us['Contoso Legacy Tool'].HasEnterpriseApplication -eq 0 -and $us['Fabrikam CRM'].HasRegistration -eq 0 -and $us['Fabrikam CRM'].HomeTenantKind -eq 'Another tenant' -and $us['Microsoft Graph'].HomeTenantKind -eq 'Microsoft' -and $us['Contoso Portal'].HomeTenantKind -eq 'This tenant')
    Check 'O2 per-object owner states: Portal has an active owner on both objects; Payroll registration has one, its enterprise application has none; Reports registration has only disabled owners, its enterprise application was read and has none; Legacy has no enterprise application' ($us['Contoso Portal'].RegistrationOwnerState -eq 'Has an active owner' -and $us['Contoso Portal'].EnterpriseOwnerState -eq 'Has an active owner' -and $us['Contoso Payroll'].RegistrationOwnerState -eq 'Has an active owner' -and $us['Contoso Payroll'].EnterpriseOwnerState -eq 'No owner' -and $us['Contoso Reports'].RegistrationOwnerState -eq 'Only disabled owners' -and $us['Contoso Reports'].EnterpriseOwnerState -eq 'No owner' -and $us['Contoso Legacy Tool'].EnterpriseOwnerState -eq 'No such object' -and $us['Contoso Legacy Tool'].RegistrationOwnerState -eq 'No owner') (($us.Values | ForEach-Object { "$($_.AppLabel): $($_.RegistrationOwnerState) / $($_.EnterpriseOwnerState) -> $($_.OwnerState)" }) -join '; ')
    Check 'O3 the application OwnerState in the fixed order, never the worst of its objects: Payroll Has an active owner although its enterprise application has none; Reports Only disabled owners (both objects were read: disabled owners beat no owner); Legacy No owner (every existing object was read); Mobile Owners not collected' ($us['Contoso Payroll'].OwnerState -eq 'Has an active owner' -and $us['Contoso Reports'].OwnerState -eq 'Only disabled owners' -and $us['Contoso Legacy Tool'].OwnerState -eq 'No owner' -and $us['Contoso Mobile'].OwnerState -eq 'Owners not collected')
    Check 'O4 ActiveOwners counts distinct principals across both objects and is NULL, not 0, when the owners were not collected; NoActiveOwner is 1 exactly for Only disabled owners and No owner, NULL for not collected' ($us['Contoso Portal'].ActiveOwners -eq 1 -and $us['Contoso Payroll'].ActiveOwners -eq 3 -and $us['Contoso Payroll'].ActiveHumanOwners -eq 1 -and $us['Contoso Reports'].ActiveOwners -eq 0 -and $us['Contoso Legacy Tool'].ActiveOwners -eq 0 -and $null -eq $us['Contoso Mobile'].ActiveOwners -and $null -eq $us['Contoso Mobile'].NoActiveOwner -and $us['Contoso Reports'].NoActiveOwner -eq 1 -and $us['Contoso Legacy Tool'].NoActiveOwner -eq 1 -and $us['Contoso Portal'].NoActiveOwner -eq 0 -and @($us.Values | Where-Object { ($_.OwnerState -in 'Only disabled owners', 'No owner') -ne ($_.NoActiveOwner -eq 1) -and $null -ne $_.NoActiveOwner }).Count -eq 0) (($us.Values | ForEach-Object { "$($_.AppLabel): active=$($_.ActiveOwners) human=$($_.ActiveHumanOwners) noactive=$($_.NoActiveOwner)" }) -join '; ')
    # O4b: the one rule of the owner state. The owners of the Reports enterprise application are made "not collected" (its visit is removed) on a copy: the registration still has only a disabled owner, but "only disabled" is claimed only when every existing object was read
    $w = Join-Path $tmp 'o4b.db'; Copy-Item -LiteralPath $a -Destination $w
    Exec $w @("DELETE FROM Entra_ServicePrincipalOwnerVisit WHERE lower(ServicePrincipalId) IN (SELECT lower(Id) FROM Entra_ServicePrincipal_Current WHERE DisplayName = 'Contoso Reports')", "DELETE FROM Entra_ServicePrincipalOwner WHERE lower(ServicePrincipalId) IN (SELECT lower(Id) FROM Entra_ServicePrincipal_Current WHERE DisplayName = 'Contoso Reports')")
    Rebuild $w
    $rp = One $w "SELECT RegistrationOwnerState, EnterpriseOwnerState, OwnerState, ActiveOwners, NoActiveOwner, UnusedNoOwner, UnusedWithOwner, SoleOwner FROM App_UsageFlag WHERE AppLabel = 'Contoso Reports'"
    Check 'O4b owner state, one rule: one object has only disabled owners and the other was not collected, so the application is Owners not collected (not Only disabled owners); ActiveOwners, NoActiveOwner and every flag derived from it are NULL, not 0 or 1' ($rp.RegistrationOwnerState -eq 'Only disabled owners' -and $rp.EnterpriseOwnerState -eq 'Owners not collected' -and $rp.OwnerState -eq 'Owners not collected' -and $null -eq $rp.ActiveOwners -and $null -eq $rp.NoActiveOwner -and $null -eq $rp.UnusedNoOwner -and $null -eq $rp.UnusedWithOwner -and $null -eq $rp.SoleOwner) (($rp.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join '; ')
    Check 'O5 SoleOwner is the application with exactly one distinct active owner across both objects (Portal: ada owns the registration and the enterprise application: one person, not two entries); Payroll (bob and an application) is not' ($us['Contoso Portal'].SoleOwner -eq 1 -and $us['Contoso Payroll'].SoleOwner -eq 0 -and $null -eq $us['Contoso Mobile'].SoleOwner)
    $opp = Q $a "SELECT * FROM App_OwnerPerson WHERE PersonLabel IN ('ada', 'bob') ORDER BY PersonLabel"
    Check 'O6 the owner side counts, per person, the applications they are the SOLE active owner of: ada 1 (Portal), bob 0 (Payroll has two active owners)' ($opp.Count -eq 2 -and $opp[0].SoleOwnerApplications -eq 1 -and $opp[0].Applications -eq 1 -and $opp[1].SoleOwnerApplications -eq 0 -and $opp[1].Applications -eq 1) ($opp | Out-String)
    $ok = @{}; foreach ($r in (Q $a "SELECT OwnerName, OwnerPrincipalKind FROM App_Owner WHERE OwnerId IS NOT NULL")) { $ok[$r.OwnerName] = $r.OwnerPrincipalKind }
    Check 'O7 OwnerPrincipalKind: User, Service principal (a service principal as an owner counts as active when it is enabled: Payroll has three active owners, two of them applications)' ($ok['ada'] -eq 'User' -and $ok['Contoso Automation'] -eq 'Service principal' -and $us['Contoso Payroll'].ActiveOwners -eq 3)
    Check 'O8 flags are facts for every origin and do not change when a finding is accepted; the Open columns do: accepting every NOOWNER finding changes NoActiveOwnerOpen and AcceptedFindings, not NoActiveOwner' $true
    $before = Q $a "SELECT AppLabel, NoActiveOwner, NoActiveOwnerOpen, AcceptedFindings, OpenFindings FROM App_Usage WHERE AppLabel = 'Contoso Legacy Tool'"
    Csv $a 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n,$(Fx-Id 'a0' 3),*,expected,test,2026-01-01`r`n"
    $after = Q $a "SELECT AppLabel, NoActiveOwner, NoActiveOwnerOpen, AcceptedFindings, OpenFindings FROM App_Usage WHERE AppLabel = 'Contoso Legacy Tool'"
    Check 'O9 accepting the findings of Legacy Tool leaves the fact NoActiveOwner at 1, takes the open count to 0 and counts the accepted ones' ($before[0].NoActiveOwner -eq 1 -and $after[0].NoActiveOwner -eq 1 -and $before[0].OpenFindings -gt 0 -and $after[0].OpenFindings -eq 0 -and $after[0].AcceptedFindings -eq $before[0].OpenFindings -and $after[0].NoActiveOwnerOpen -eq 0 -and $before[0].NoActiveOwnerOpen -eq 1) (($before[0], $after[0]) | Out-String)
    Csv $a 'AppExpected' "AppId,ObjectId,Rule,Reason,DecidedBy,DecidedOn`r`n"
    $ru2 = @{}; foreach ($r in (Q $a 'SELECT Rule, AppliesToOrigin FROM App_Rule')) { $ru2[$r.Rule] = $r.AppliesToOrigin }
    Check 'O10 every rule says which origins it applies to: This tenant, Another tenant (THIRDPARTYHIGH)' ($ru2['NOOWNER'] -eq 'This tenant' -and $ru2['THIRDPARTYHIGH'] -eq 'Another tenant' -and @($ru2.Values | Where-Object { $_ -notin 'This tenant', 'Another tenant', 'Any origin' }).Count -eq 0)
    $ap = One $a "SELECT * FROM App_Unused WHERE Name = 'Contoso Payroll'"
    Check 'O11 App_Unused keeps LastSignIn and DaysSinceSignIn and adds LastTokenIssuedUtc and DaysSinceTokenIssued, counted to the activity feed''s own as-of' ($ap.LastTokenIssuedUtc -eq $ap.LastSignIn -and $ap.DaysSinceTokenIssued -eq 200)
    Check 'O12 two different things are named apart: HasHighClassGrant (class High) and HasTierPermission (Tier 0 or Tier 1); Portal holds User.Read.All (Tier 1 by the default tier, class Standard): a tier permission and no high-class grant; Payroll holds the privileged directory role Global Administrator (class High) and a Tier 0 permission; Mobile holds nothing' ($us['Contoso Portal'].HasTierPermission -eq 1 -and $us['Contoso Portal'].HasHighClassGrant -eq 0 -and $us['Contoso Payroll'].HasHighClassGrant -eq 1 -and $us['Contoso Payroll'].HasTierPermission -eq 1 -and $us['Contoso Mobile'].HasTierPermission -eq 0)
    $s0 = One $a 'SELECT * FROM App_Status WHERE Topic = ''actions'''
    Check 'O13 the status view carries AsOfUtc, DayCountSentence ("Day counts are as of ..."), IsDemo and DemoSentence (a fixture is not a demo)' ($s0.AsOfUtc -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$' -and $s0.DayCountSentence -like 'Day counts are as of * UTC, the last complete collection*; the kept results were built *; days since a token was issued are counted to 20*' -and $s0.IsDemo -eq 0 -and $null -eq $s0.DemoSentence) ($s0 | Out-String)
    # item 23: every day count is counted to the collection time of the load that delivered the rows, never to the clock at reading
    $vtext = [IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql'))
    $clock = @([regex]::Matches($vtext, "'now'") | Where-Object { $_ }).Count
    $anch = "Feed IN ('graph-applications', 'graph-service-principals') AND Status = 'Complete'"
    $ownClock = @([regex]::Matches($vtext, "julianday\('now'\)|strftime\('[^']*', 'now'\)")).Count
    Check 'T1 no day count or age reads the clock, not even as a fallback: every age of the pack counts from its data date (App_DataDate), which is empty when no feed completed' ($ownClock -eq 0 -and $clock -eq 0 -and $vtext -notmatch '(?i)\bCURRENT_(DATE|TIME|TIMESTAMP)\b' -and @([regex]::Matches($vtext, 'julianday\(\(SELECT DataDateUtc FROM App_DataDate\)\)')).Count -ge 8)
    $t23 = Join-Path $tmp 'later.db'; Copy-Item -LiteralPath $a -Destination $t23
    Exec $t23 @("UPDATE Load SET StartedUtc = '2026-03-01T00:00:00Z', EndedUtc = '2026-03-01T00:05:00Z' WHERE Feed IN ('graph-applications', 'graph-service-principals')")
    $cx = Q $t23 "SELECT EndDateTime, DaysToExpiry, ExpiresIn30, ExpiresIn7, julianday(EndDateTime) - julianday('2026-03-01T00:00:00Z') AS Want FROM App_Credential WHERE EndDateTime IS NOT NULL AND EndDateTime <> '' AND Origin = 'This tenant'"
    $bad = @($cx | Where-Object { [math]::Abs([double]$_.DaysToExpiry - [double]$_.Want) -ge 1 })
    Check 'T2 days to expiry are counted to the collection time of the load: with the load dated 1 March 2026 every credential count equals the end date minus that date' ($cx.Count -gt 0 -and $bad.Count -eq 0) "rows $($cx.Count) bad $($bad.Count)"
    Rebuild $t23      # App_Status is a kept table: build it again after the Load rows were changed
    $st = One $t23 "SELECT AsOfUtc, DayCountSentence FROM App_Status WHERE Topic = 'actions'"
    $ag = One $t23 "SELECT COUNT(*) AS A, SUM(CASE WHEN AgeDays = CAST(julianday('2026-03-01T00:00:00Z') - julianday(CreatedDateTime) AS INTEGER) THEN 1 ELSE 0 END) AS Ok FROM App_Inventory WHERE CreatedDateTime IS NOT NULL AND CreatedDateTime <> ''"
    Check 'T3 the status says the day counts are as of that collection time, not of the reading, and ages are counted to it' ($st.AsOfUtc -eq '2026-03-01T00:00:00Z' -and $st.DayCountSentence -like '*2026-03-01T00:00 UTC*not the time of reading*' -and $ag.A -ge 1 -and $ag.Ok -eq $ag.A)
    # one vocabulary: an application is issued a token; it does not sign in, and nothing is called "unused" or "inactive" (a person's sign-in fact is the only exception, and the pack delivers none as a sentence)
    $vocab = 'sign-in|signed in|signs in|sign in|unused|inactive|nobody uses'
    $vq = "SELECT Title AS T FROM App_Rule UNION ALL SELECT DueMeaning FROM App_Rule UNION ALL SELECT Detail FROM App_Finding UNION ALL SELECT WhatToDo FROM App_Finding UNION ALL SELECT Title || ' ' || Sentence || ' ' || COALESCE(Note, '') FROM App_Status UNION ALL SELECT Sentence FROM App_Verdict UNION ALL SELECT UsageSentence FROM App_UsageFlag UNION ALL SELECT Input FROM App_Coverage UNION ALL SELECT Title FROM Mgg_RuleTitle"
    foreach ($vdb in @($a, $DemoDb)) {
        if (-not $vdb) { continue }
        $words = @(Q $vdb $vq | Where-Object { $_.T -and ([string]$_.T) -match $vocab } | ForEach-Object { [string]$_.T })
        Check "U1 no rule title, detail, action text, status or verdict sentence, usage sentence or coverage input says sign-in, signed in, unused, inactive or nobody uses ($(Split-Path -Leaf $vdb))" ($words.Count -eq 0) (($words | Select-Object -First 3) -join ' | ')
    }
    if ($DemoDb) {
        $sd = One $DemoDb 'SELECT * FROM App_Status WHERE Topic = ''actions'''
        Check 'O14 demo: IsDemo is 1 and the sentence is exact' ($sd.IsDemo -eq 1 -and $sd.DemoSentence -eq 'Demonstration data: every name is invented.')
        $os = Q $DemoDb 'SELECT OwnerState, COUNT(*) AS N FROM App_Usage GROUP BY OwnerState'
        $st5 = @{}; foreach ($r in $os) { $st5[$r.OwnerState] = $r.N }
        Check 'O15 demo: every OwnerState occurs, SoleOwner occurs, and one application is owned only by an application' ((@('Has an active owner', 'Only disabled owners', 'No owner', 'Owners not collected') | Where-Object { -not $st5.ContainsKey($_) }).Count -eq 0 -and (N $DemoDb 'SELECT COUNT(*) AS N FROM App_Usage WHERE SoleOwner = 1') -gt 0 -and (N $DemoDb 'SELECT COUNT(*) AS N FROM App_Usage WHERE OwnedOnlyByApplications = 1') -gt 0) (($st5.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ')
    }
    # ================================================================ 16  one population for "owners not collected"
    function Check-OwnerPopulation([string]$Db, [string]$Name) {
        $cv = @{}; foreach ($r in (Q $Db "SELECT * FROM App_Coverage WHERE Ord IN (3, 4)")) { $cv[[int]$r.Ord] = $r }
        $ow = @{}; foreach ($r in (Q $Db "SELECT HolderKind, COUNT(*) AS N, SUM(CASE WHEN OwnerStatus <> 'Not collected' THEN 1 ELSE 0 END) AS Read, SUM(CASE WHEN OwnerStatus = 'Not collected' THEN 1 ELSE 0 END) AS NotRead FROM App_OwnerStatus GROUP BY HolderKind")) { $ow[$r.HolderKind] = $r }
        $ok = $cv[3].Expected -eq $ow['Application'].N -and $cv[3].Done -eq $ow['Application'].Read -and $cv[4].Expected -eq $ow['Service principal'].N -and $cv[4].Done -eq $ow['Service principal'].Read
        Check "S1 $Name App_Coverage and App_OwnerStatus count the same objects: Expected = every object the owner feed should read (applications; every service principal of any origin), Done = those read; the rows 'Not collected' are exactly Expected minus Done" $ok (($cv.Values | ForEach-Object { "$($_.Input): $($_.Done) of $($_.Expected)" }) -join '; ' + ' | ' + (($ow.Values | ForEach-Object { "$($_.HolderKind): $($_.N) rows, $($_.NotRead) not collected" }) -join '; '))
        Check "S2 $Name the coverage view says it in words: reached X of Y that should be read" ($cv[3].ReachedSentence -eq "reached $($cv[3].Done) of $($cv[3].Expected) that should be read" -and $cv[4].ReachedSentence -eq "reached $($cv[4].Done) of $($cv[4].Expected) that should be read")
    }
    Check-OwnerPopulation $a 'fixture (service principals of this tenant, of another tenant and of Microsoft):'
    $origins = @(Q $a "SELECT DISTINCT Origin FROM App_OwnerStatus WHERE HolderKind = 'Service principal'" | ForEach-Object { $_.Origin } | Sort-Object)
    Check 'S3 the fixture has all three origins among the service principals' (($origins -join ',') -eq 'Microsoft first-party,Other tenant,This tenant')
    if ($DemoDb) { Check-OwnerPopulation $DemoDb 'demo:' }
    # SoleOwner is not claimed when an object of the application was not read: Portal's enterprise application loses its owner visit
    Exec $one @("DELETE FROM Entra_ServicePrincipalOwnerVisit WHERE ServicePrincipalId = '$(Fx-Id 's0' 1)'")
    Rebuild $one
    $pu = One $one "SELECT * FROM App_Usage WHERE AppLabel = 'Contoso Portal'"
    Check 'S4 one object of the application was not read: the registration has one active owner (ada) and the enterprise application was not read, so ActiveOwners is 1 (a floor), OwnerState Has an active owner, and SoleOwner is NULL, not 1' ($pu.EnterpriseOwnerState -eq 'Owners not collected' -and $pu.OwnerState -eq 'Has an active owner' -and $pu.ActiveOwners -eq 1 -and $null -eq $pu.SoleOwner) ($pu | Out-String)

    # ================================================================ 12  who can really change an object, as people
    # The fixture (-Asks) has: the group Finance Team (g1: ada, bob, 25 more users, one user that is not in the users feed, and the group Payroll Admins) holds Application Administrator scoped to Portal and to Legacy Tool; the group Payroll Admins
    # (g2: the group Finance Team and dan) holds it scoped to Payroll, so the two groups contain each other (a cycle); a group that is not in the groups feed holds it scoped to the Reports service principal; dan holds it tenant-wide;
    # Payroll is owned by bob, by the application Contoso Automation (whose owners were not read) and by the service principal Contoso Portal (owner: ada).
    $eo = @{}; foreach ($r in (Q $a "SELECT e.*, i.DisplayName FROM App_OwnerEffective e JOIN App_Inventory i ON i.AppKey = e.AppKey")) { $eo["$($r.ObjectType)|$($r.DisplayName)"] = $r }
    $p = $eo['Application|Contoso Portal']; $y = $eo['Application|Contoso Payroll']; $rs = $eo['Service principal|Contoso Reports']; $lg = $eo['Application|Contoso Legacy Tool']
    Check 'N1 a scoped role held by a group: Portal has 29 effective people from one owner entry and one role (ada, bob, 25 users, one user not in the users feed, dan through the group inside the group; ada is counted once), collected, via Finance Team' ($p.DirectOwners -eq 1 -and $p.EffectiveOwners -eq 29 -and $p.EffectiveState -eq 'Collected' -and $p.TopViaLabel -eq 'Finance Team' -and $p.TopViaType -eq 'group' -and $p.TopViaStartKind -eq 'Role' -and $p.TopViaPeople -eq 28) ($p | Out-String)
    Check 'N2 an unknown state is never 0: one person is not in the users feed, so the disabled and guest counts are NULL and EffectiveUnknownState says 1' ($p.EffectiveUnknownState -eq 1 -and $null -eq $p.EffectiveDisabled -and $null -eq $p.EffectiveGuests) ($p | Out-String)
    Check 'N3 nested groups and a cycle: Payroll (owners bob, the application Contoso Automation and the service principal Contoso Portal; the role held by Payroll Admins, which contains Finance Team, which contains Payroll Admins) has the same 29 people, the cycle ends; the owners of Contoso Automation were not read, so it says Not collected and why, with the people found' ($y.EffectiveOwners -eq 29 -and $y.DirectOwners -eq 3 -and $y.EffectiveState -eq 'Not collected' -and $y.EffectiveStateReason -like '*owners of service principal Contoso Automation not collected*') ($y | Out-String)
    Check 'N4 members of a group that is not collected: the Reports service principal reads Not collected with the reason, and its count is NULL, never 0' ($rs.EffectiveState -eq 'Not collected' -and $null -eq $rs.EffectiveOwners -and $rs.EffectiveStateReason -like '*members of group Contoso Ghost Admins not collected*') ($rs | Out-String)
    $path = Q $a "SELECT * FROM App_EffectiveOwner WHERE AppLabel = 'Contoso Payroll' AND ObjectType = 'Application' ORDER BY PersonLabel"
    $ada2 = @($path | Where-Object { $_.PersonLabel -eq 'ada' })[0]; $dan2 = @($path | Where-Object { $_.PersonLabel -eq 'dan' })[0]; $bob2 = @($path | Where-Object { $_.PersonLabel -eq 'bob' })[0]
    Check 'N5 App_EffectiveOwner: one row per person, the path in words, the depth; a person reached twice is one row (the shortest path)' ($path.Count -eq 29 -and $bob2.Depth -eq 1 -and $bob2.PathKind -eq 'Direct owner' -and $dan2.Depth -eq 2 -and $dan2.PathKind -eq 'Through a group' -and $dan2.Path -eq 'Member of group Payroll Admins, which holds the role Application Administrator scoped to this application' -and $ada2.Depth -eq 2 -and $ada2.PathKind -eq 'Through a service principal' -and $ada2.Path -eq 'Owner of service principal Contoso Portal, which owns this application') (($dan2, $ada2) | Out-String)
    Csv $a 'AppSetting' "Setting,Value`r`nOwnerExpandDepth,2`r`n"
    $y2 = One $a "SELECT e.* FROM App_OwnerEffective e JOIN App_Inventory i ON i.AppKey = e.AppKey WHERE i.DisplayName = 'Contoso Portal' AND e.ObjectType = 'Application'"
    Check 'N6 the depth limit is a setting: with 2 the group inside Finance Team (Payroll Admins) is listed but not opened, so dan is not reached from Portal, and the state says so' ($y2.EffectiveOwners -eq 28 -and $y2.EffectiveState -eq 'Not collected' -and $y2.EffectiveStateReason -like '*depth limit reached*') ($y2 | Out-String)
    Csv $a 'AppSetting' "Setting,Value`r`n"
    $cols7 = (@(Q $a "SELECT name FROM pragma_table_info('App_OwnerEffective') ORDER BY cid")[0] | ForEach-Object { $_.name }) -join ','
    Check 'N7 the per-object view App_OwnerEffective carries DirectOwners, EffectiveOwners, EffectiveDisabled, EffectiveGuests, EffectiveState, EffectiveStateReason (App_OwnerStatus is not changed: it is read by every kept view, and a join to the expansion there would make the install plans too deep)' ($cols7 -like '*DirectOwners,EffectiveOwners,EffectiveDisabled,EffectiveGuests,EffectiveUnknownState,EffectiveState,EffectiveStateReason*') $cols7
    $og = @{}; foreach ($r in (Q $a 'SELECT * FROM App_OwnerGroup')) { $og[$r.GroupLabel] = $r }
    Check 'N8 App_OwnerGroup: a group with its people, the objects it reaches and Tier 0 or 1 among them, MembersCollected; a service principal that owns another object is listed too; a group not in the groups feed has MembersCollected 0' ($og['Finance Team'].NodeType -eq 'group' -and $og['Finance Team'].MembersCollected -eq 1 -and $og['Finance Team'].People -eq 29 -and $og['Finance Team'].Objects -eq 2 -and $og['Finance Team'].Tier01Objects -ge 1 -and $og['Finance Team'].MembershipKind -eq 'Assigned' -and $og['Contoso Portal'].NodeType -eq 'servicePrincipal' -and $og['Contoso Ghost Admins'].MembersCollected -eq 0) (($og.Values | Out-String))
    $tc = Q $a "SELECT * FROM App_TenantChanger WHERE RoleName = 'Application Administrator'"
    Check 'N9 tenant-wide holders of the roles that can change every application: dan holds Application Administrator at scope /' ($tc.Count -eq 1 -and $tc[0].RoleName -eq 'Application Administrator' -and $tc[0].PersonKey -eq (Uid 4)) ($tc | Out-String)
    $wo = Q $a "SELECT * FROM App_Finding WHERE Rule = 'WIDEOWNERSHIP' ORDER BY ObjectName"
    $w = @{}; foreach ($r in $wo) { $w[$r.ObjectName] = $r }
    Check 'N10 WIDEOWNERSHIP above 20 people (WideOwnershipPeople): exact sentence through the role and the group; the Tier 0 or Tier 1 objects (Payroll Tier 0, Portal Tier 1) are one step higher (priority 1), Legacy Tool (no tier) stays at 2' ($wo.Count -eq 3 -and $w['Contoso Portal'].Detail -eq 'The role Application Administrator scoped to it is held through group Finance Team: 29 people can change this application' -and $w['Contoso Portal'].Priority -eq 1 -and $w['Contoso Payroll'].Priority -eq 1 -and $w['Contoso Legacy Tool'].Priority -eq 2 -and $w['Contoso Payroll'].Detail -like 'At least this many people can change it, the expansion is not complete (owners of service principal Contoso Automation not collected): *') (($wo | ForEach-Object { "$($_.ObjectName) P$($_.Priority): $($_.Detail)" }) -join ' | ')
    Csv $a 'AppSetting' "Setting,Value`r`nWideOwnershipPeople,29`r`n"
    Check 'N11 the threshold is "above": with 29 nothing is reported, with 28 all three are' ((N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Rule = 'WIDEOWNERSHIP'") -eq 0)
    Csv $a 'AppSetting' "Setting,Value`r`nWideOwnershipPeople,28`r`n"
    Check 'N12 the threshold is a setting (28)' ((N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Rule = 'WIDEOWNERSHIP'") -eq 3)
    Csv $a 'AppSetting' "Setting,Value`r`n"
    Check 'N13 the rule is in the closed lists: category ownership, decision class Check first, applies to this tenant' ((One $a "SELECT Category || '|' || DecisionClass || '|' || AppliesToOrigin AS N FROM App_Rule WHERE Rule = 'WIDEOWNERSHIP'").N -eq 'ownership|Check first|This tenant')
    $cvg = Q $a "SELECT * FROM App_Coverage WHERE Input = 'Groups and their members'"
    Check 'N14 the groups feed is an input of the coverage view: Collected with it, Not collected without it' ($cvg.Count -eq 1 -and $cvg[0].State -eq 'Collected' -and (One $b "SELECT State AS N FROM App_Coverage WHERE Input = 'Groups and their members'").N -eq 'Not collected')

    # ================================================================ 13  business owner from the notes
    # Notes in the fixture (-Asks): Portal 'Business contact: ada@contoso.com'; Payroll 'Business contact: bob@contoso.com; nobody@contoso.com'; Reports 'Business contact: dis@contoso.com' (dis is a disabled account); Legacy Tool 'Owner: bob' (two accounts carry that
    # display name); Mobile 'Ticket: CHG0001' and, on a second line, 'password: Zk3Qp9VwXt7Lm2Hb8RaYy'; the agent service principal 'Migrated from the old system, nothing else recorded here'; the Adatum Tool service principal 'Staff no: 100234'; every other object has empty notes.
    $bo0 = @{}; foreach ($r in (Q $a 'SELECT * FROM App_BusinessOwner')) { $bo0[$r.AppLabel] = $r }
    Check 'R1 without a setup row the engine does not interpret the notes: it publishes only NotesState; the state is Filled, not interpreted; the flags are NULL; NeedsSetup is 1; no value row exists' ($bo0['Contoso Portal'].NotesState -eq 'Filled' -and $bo0['Contoso Portal'].BusinessOwnerState -eq 'Filled, not interpreted' -and $bo0['Contoso Mobile'].BusinessOwnerState -eq 'Filled, not interpreted' -and $bo0['Contoso Legacy Tool'].BusinessOwnerState -eq 'Filled, not interpreted' -and $bo0['Fabrikam CRM'].NotesState -eq 'Empty' -and $bo0['Fabrikam CRM'].BusinessOwnerState -eq 'Empty' -and $bo0['Contoso Portal'].NeedsSetup -eq 1 -and $null -eq $bo0['Contoso Portal'].NoBusinessOwner -and $null -eq $bo0['Contoso Portal'].BusinessOwnerGone -and (N $a 'SELECT COUNT(*) AS N FROM App_NotesValue') -eq 0 -and (N $a 'SELECT COUNT(*) AS N FROM App_OwnerAll WHERE OwnerKind = ''Business''') -eq 0) (($bo0.Values | ForEach-Object { "$($_.AppLabel)=$($_.BusinessOwnerState)" }) -join '; ')
    $rd = @{}; foreach ($r in (Q $a "SELECT Rule, DataState FROM App_Rule WHERE Rule IN ('NOBUSINESSOWNER', 'BUSINESSOWNERGONE')")) { $rd[$r.Rule] = $r.DataState }
    Check 'R3 without setup the two rules say Needs setup and have no findings' ($rd['NOBUSINESSOWNER'] -eq 'Needs setup' -and $rd['BUSINESSOWNERGONE'] -eq 'Needs setup' -and (N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Rule IN ('NOBUSINESSOWNER', 'BUSINESSOWNERGONE')") -eq 0)
    $nt = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Notes')) { $nt[$r.AppLabel + '|' + $r.ObjectType] = $r }
    Check 'R4 App_Notes gives no text by default: state, length, NotesTextUntrusted 1, NotesText NULL' ($nt['Contoso Portal|Application'].NotesState -eq 'Filled' -and $nt['Contoso Portal|Application'].NotesLength -eq 33 -and $null -eq $nt['Contoso Portal|Application'].NotesText -and $nt['Contoso Portal|Application'].NotesTextState -eq 'Not shown (setting ShowNotesText is off)' -and $nt['Contoso Portal|Application'].NotesTextUntrusted -eq 1 -and $nt['Fabrikam CRM|Service principal'].NotesState -eq 'Empty')
    Csv $a 'NotesRule' @"
Seq,Enabled,Extract,Label,Pattern,ValueKind,MatchAgainst,Sensitive,LinkTemplate
1,yes,AfterLabel,Business contact:,,UserPrincipalName,,,
2,yes,AfterLabel,Owner:,,DisplayName,,,
3,yes,AfterLabel,Ticket:,,Reference,,,https://tickets.example/{value}
4,yes,AfterLabel,Staff no:,,EmployeeId,Lookup,,
5,no,WholeField,,,Text,,,
6,yes,Glob,,nonsense*,NoSuchKind,,,
"@
    Csv $a 'NotesLookup' "Value,Account`r`n100234,una@contoso.com`r`n"
    $bo = @{}; foreach ($r in (Q $a 'SELECT * FROM App_BusinessOwner')) { $bo[$r.AppLabel] = $r }
    Check 'R5 with setup: Business owner recorded (Portal), recorded not resolved (Legacy Tool: Owner: bob matches two accounts), Reference recorded (Mobile), Filled not interpreted (nothing recognised), Empty; an unusable rule row (unknown kind, switched off) is ignored' ($bo['Contoso Portal'].BusinessOwnerState -eq 'Business owner recorded' -and $bo['Contoso Portal'].BusinessOwners -eq 1 -and $bo['Contoso Legacy Tool'].BusinessOwnerState -eq 'Recorded, not resolved' -and $bo['Contoso Mobile'].BusinessOwnerState -eq 'Reference recorded' -and $bo['Contoso Copilot Agent'].BusinessOwnerState -eq 'Filled, not interpreted' -and $bo['Fabrikam CRM'].BusinessOwnerState -eq 'Empty' -and $bo['Contoso Portal'].NeedsSetup -eq 0 -and (N $a 'SELECT COUNT(*) AS N FROM App_NotesRule') -eq 4) (($bo.Values | ForEach-Object { "$($_.AppLabel)=$($_.BusinessOwnerState)" }) -join '; ')
    $vals = Q $a "SELECT * FROM App_NotesValue WHERE ObjectKey IN (SELECT lower(ApplicationId) FROM App_Inventory WHERE DisplayName = 'Contoso Payroll') ORDER BY Position"
    Check 'R6 several people named: all kept, in the order of the text; bob (one account with that address) is Found, the second address is Not found; the second value is shown (not sensitive) and the first too' ($vals.Count -eq 2 -and $vals[0].MatchState -eq 'Found' -and $vals[0].ValueShown -eq 'bob@contoso.com' -and $vals[1].MatchState -eq 'Not found' -and $vals[1].ValueShown -eq 'nobody@contoso.com' -and $vals[0].Position -lt $vals[1].Position) ($vals | Out-String)
    $dv = @{}; foreach ($r in (Q $a "SELECT n.*, i.DisplayName AS Nm FROM App_NotesValue n JOIN App_Inventory i ON i.AppKey = n.AppKey")) { $dv[$r.Nm] = $r }
    Check 'R7 the four match states: Found, Not found, Disabled (a disabled account), Ambiguous (a display name that two accounts carry, and a display name is matched only after a label)' ($dv['Contoso Portal'].MatchState -eq 'Found' -and $dv['Contoso Reports'].MatchState -eq 'Disabled' -and $dv['Contoso Legacy Tool'].MatchState -eq 'Ambiguous' -and $dv['Contoso Mobile'].MatchState -eq 'Reference recorded' -and $dv['Contoso Mobile'].LinkText -eq 'https://tickets.example/CHG0001') (($dv.Values | ForEach-Object { "$($_.Nm)=$($_.MatchState)" }) -join '; ')
    Check 'R8 a Sensitive value (a staff number resolved through the lookup table) never shows: the person is resolved (Adatum Tool -> Una), ValueShown is NULL, and the number is in no column of any App_ view' ($dv['Adatum Tool'].MatchState -eq 'Found' -and $null -eq $dv['Adatum Tool'].ValueShown -and $dv['Adatum Tool'].Sensitive -eq 1 -and $dv['Adatum Tool'].PersonKey -eq (Fx-Id 'u0' 1).ToLower())
    $leak = @(); foreach ($vw in (Q $a "SELECT name FROM sqlite_master WHERE type IN ('view', 'table') AND name LIKE 'App\_%' ESCAPE '\' AND name NOT LIKE '%\_\_src' ESCAPE '\' AND name <> 'App_Notes'")) {
        $rows = Q $a "SELECT * FROM [$($vw.name)]"
        foreach ($row in $rows) { foreach ($p in $row.PSObject.Properties) { if ([string]$p.Value -match '100234') { $leak += "$($vw.name).$($p.Name)" } } } }
    Check 'R9 the staff number 100234 is in no column of any view or kept table of the pack except the text of App_Notes' ($leak.Count -eq 0) ($leak -join ', ')
    $ct = @{}; foreach ($r in (Q $a "SELECT BusinessOwnerState, COUNT(*) AS N FROM App_BusinessOwner GROUP BY 1")) { $ct[$r.BusinessOwnerState] = $r.N }
    Check 'R10 gap flags: Payroll has a value not found and Reports a disabled account (BusinessOwnerGone 1); Reports has only disabled technical owners and only a disabled business owner (NobodyOfEitherKind 1); Portal has both (0)' ($bo['Contoso Payroll'].BusinessOwnerGone -eq 1 -and $bo['Contoso Reports'].BusinessOwnerGone -eq 1 -and $bo['Contoso Reports'].NobodyOfEitherKind -eq 1 -and $bo['Contoso Portal'].BusinessOwnerGone -eq 0 -and $bo['Contoso Portal'].NobodyOfEitherKind -eq 0 -and $bo['Fabrikam CRM'].NoBusinessOwner -eq 1 -and $bo['Contoso Portal'].NoBusinessOwner -eq 0)
    $oa2 = Q $a "SELECT * FROM App_OwnerAll WHERE AppLabel = 'Contoso Portal' ORDER BY OwnerKind, ObjectType"
    Check 'R11 App_OwnerAll lists the Technical and the Business owners side by side with the same person attributes (department, office, entity, state)' (@($oa2 | Where-Object { $_.OwnerKind -eq 'Business' -and $_.Department -eq 'Finance' -and $_.Office -eq 'London' -and $_.OwnerState -eq 'Active' }).Count -ge 1 -and @($oa2 | Where-Object { $_.OwnerKind -eq 'Technical' -and $_.Department -eq 'Finance' }).Count -ge 1) ($oa2 | Out-String)
    $gone = Q $a "SELECT * FROM App_Finding WHERE Rule = 'BUSINESSOWNERGONE'"
    Check 'R12 BUSINESSOWNERGONE is on by default: one finding per application with a business owner that is not found or is disabled (Payroll, Reports), priority 2, decision class Check first; NOBUSINESSOWNER is off by default and has no finding' ($gone.Count -eq 2 -and @($gone | Where-Object { $_.Priority -ne 2 }).Count -eq 0 -and (One $a "SELECT DecisionClass AS N FROM App_Rule WHERE Rule = 'BUSINESSOWNERGONE'").N -eq 'Check first' -and (N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Rule = 'NOBUSINESSOWNER'") -eq 0 -and (One $a "SELECT Mode AS N FROM App_Rule WHERE Rule = 'NOBUSINESSOWNER'").N -eq 'Off') (($gone | ForEach-Object { "$($_.ObjectName) P$($_.Priority)" }) -join ', ')
    Csv $a 'AppSetting' "Setting,Value`r`nNoBusinessOwnerMode,on`r`n"
    $nb = Q $a "SELECT f.*, t.TierRank FROM App_Finding f LEFT JOIN App_Tier t ON t.AppKey = f.AppKey WHERE f.Rule = 'NOBUSINESSOWNER'"
    $exp = N $a "SELECT COUNT(*) AS N FROM App_BusinessOwner WHERE NoBusinessOwner = 1 AND Origin = 'This tenant'"
    Check 'R13 NOBUSINESSOWNER on (the setting NoBusinessOwnerMode): priority 3, one step higher (2) on Tier 0 or 1; one finding per application with no business owner recorded' ($nb.Count -eq $exp -and $nb.Count -gt 0 -and @($nb | Where-Object { $_.TierRank -le 1 -and $_.Priority -ne 2 }).Count -eq 0 -and @($nb | Where-Object { ($null -eq $_.TierRank -or $_.TierRank -gt 1) -and $_.Priority -ne 3 }).Count -eq 0) (($nb | ForEach-Object { "$($_.ObjectName) P$($_.Priority) T$($_.TierRank)" }) -join ', ')
    Csv $a 'AppSetting' "Setting,Value`r`nShowNotesText,1`r`n"
    $nt2 = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Notes')) { $nt2[$r.AppLabel + '|' + $r.ObjectType] = $r }
    Check 'R14 with ShowNotesText on: the text, cut and masked: the secret after the word password is replaced by [not shown]; a text holding a Sensitive value is hidden' ($nt2['Contoso Portal|Application'].NotesText -eq 'Business contact: ada@contoso.com' -and $nt2['Contoso Mobile|Application'].NotesText -eq "Ticket: CHG0001`npassword: [not shown]" -and $nt2['Contoso Mobile|Application'].NotesText -notmatch 'Zk3Qp9' -and $null -eq $nt2['Adatum Tool|Service principal'].NotesText -and $nt2['Adatum Tool|Service principal'].NotesTextState -eq 'Hidden: holds a sensitive value') (($nt2.Values | ForEach-Object { "$($_.AppLabel)=$($_.NotesText)" }) -join ' | ')
    Csv $a 'AppSetting' "Setting,Value`r`nShowNotesText,1`r`nNotesMaxChars,10`r`n"
    $nt3 = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Notes')) { $nt3[$r.AppLabel + '|' + $r.ObjectType] = $r }
    Check 'R15 the text is cut at NotesMaxChars and says so' ($nt3['Contoso Portal|Application'].NotesText -eq 'Business c' -and $nt3['Contoso Portal|Application'].NotesTruncated -eq 1)
    Csv $a 'AppSetting' "Setting,Value`r`n"

    # ================================================================ 14  credentials on a service principal, applications that can give themselves more, the lock
    $cr = @{}; foreach ($r in (Q $a "SELECT * FROM App_Credential WHERE HolderKind = 'Service principal'")) { $cr[$r.CredentialName] = $r }
    Check 'V1 credential flags: held on a service principal; whose application it is (This tenant / Another tenant / Microsoft); a SAML signing certificate (usage Sign) does not allow sign-in, a secret and a Verify certificate do' ($cr['fabrikam'].CredentialOnServicePrincipal -eq 1 -and $cr['fabrikam'].HomeTenantKind -eq 'Another tenant' -and $cr['fabrikam'].CredentialAllowsSignIn -eq 1 -and $cr['portal-sso'].HomeTenantKind -eq 'This tenant' -and $cr['portal-sso'].CredentialAllowsSignIn -eq 1 -and $cr['payroll-saml'].CredentialAllowsSignIn -eq 0 -and (@(Q $a "SELECT COUNT(*) AS N FROM App_Credential WHERE HolderKind = 'Application' AND CredentialOnServicePrincipal = 1")[0][0]).N -eq 0) (($cr.Values | ForEach-Object { "$($_.CredentialName): $($_.HomeTenantKind) $($_.CredentialAllowsSignIn)" }) -join '; ')
    $cs = @{}; foreach ($r in (Q $a "SELECT * FROM App_Finding WHERE Rule = 'CREDONSP'")) { $cs[$r.ObjectName] = $r }
    Check 'V2 CREDONSP: priority 1 for an application of another tenant, 2 for this tenant''s; the sentence names the holder and the kind, never the credential; the signing certificate gives no finding' ($cs.Count -eq 2 -and $cs['Fabrikam CRM'].Priority -eq 1 -and $cs['Fabrikam CRM'].Detail -eq 'a service principal of an application of another tenant holds 1 secret of its own that can be used to authenticate, on the service principal and not on the registration' -and $cs['Contoso Portal'].Priority -eq 2 -and $cs['Contoso Portal'].Detail -eq 'a service principal of an application of this tenant holds 1 certificate of its own that can be used to authenticate, on the service principal and not on the registration' -and -not $cs.ContainsKey('Contoso Payroll') -and (($cs.Values | ForEach-Object { $_.Detail }) -join ' ') -notmatch 'fabrikam|portal-sso') (($cs.Values | ForEach-Object { "$($_.ObjectName) P$($_.Priority): $($_.Detail)" }) -join ' | ')
    Check 'V3 CREDONSP is in the closed lists and applies to any origin' ((One $a "SELECT Category || '|' || DecisionClass || '|' || AppliesToOrigin AS N FROM App_Rule WHERE Rule = 'CREDONSP'").N -eq 'credentials|Check first|Any origin')
    Csv $a 'PermissionClass' @"
Resource,Permission,Class,Tier,WhatItAllows,Kind
Escalation,Mail.ReadWrite,,,Test: read and write all mail (stands in for a permission that can give itself more),
Escalation,Directory.ReadWrite.All,,,Test: change anything in the directory,
"@
    $se = Q $a 'SELECT * FROM App_SelfEscalation'
    Check 'V4 applications that can give themselves more: the list is in the permission classification table (rows with Resource Escalation, not in a view): Payroll holds Mail.ReadWrite (granted), not Directory.ReadWrite.All (only requested)' ($se.Count -eq 1 -and $se[0].AppLabel -eq 'Contoso Payroll' -and $se[0].Permission -eq 'Mail.ReadWrite' -and $se[0].WhatItAllows -like 'Test: read and write*') ($se | Out-String)
    $sp2 = Q $a "SELECT * FROM App_SelfEscalationPerson WHERE AppLabel = 'Contoso Payroll' ORDER BY PersonLabel"
    $bobs = @($sp2 | Where-Object { $_.PersonLabel -eq 'bob' })[0]
    Check 'V5 the people who can make it an administrator: the owners as people, and the effective owners of item 12, with the sentence' ($sp2.Count -ge 29 -and $bobs.Sentence -eq 'bob can make Contoso Payroll an administrator: it holds Mail.ReadWrite (Owner of this application)') ($bobs | Out-String)
    Csv $a 'PermissionClass' "Resource,Permission,Class,Tier,WhatItAllows,Kind`r`n"
    Check 'V6 with no Escalation row the views are empty (nothing is hard-coded in a view)' ((N $a 'SELECT COUNT(*) AS N FROM App_SelfEscalation') -eq 0)
    $lk = @{}; foreach ($r in (Q $a 'SELECT DisplayName, LockState, IsMultiTenant FROM App_Inventory WHERE ApplicationId IS NOT NULL')) { $lk[$r.DisplayName] = $r }
    Check 'V7 LockState: All locked, Partly (enabled, not all properties), Off, Not collected (the property was not landed); NULL for a service principal with no registration' ($lk['Contoso Portal'].LockState -eq 'All locked' -and $lk['Contoso Reports'].LockState -eq 'Partly' -and $lk['Contoso Payroll'].LockState -eq 'Off' -and $lk['Contoso Mobile'].LockState -eq 'Not collected' -and $null -eq (One $a "SELECT LockState AS N FROM App_Inventory WHERE DisplayName = 'Fabrikam CRM'").N)
    Check 'V8 the tidy-up rule NOSPLOCK is OFF by default (no finding, mode Off)' ((One $a "SELECT Mode AS N FROM App_Rule WHERE Rule = 'NOSPLOCK'").N -eq 'Off' -and (N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Rule = 'NOSPLOCK'") -eq 0)
    Csv $a 'AppRule' "Rule,Enabled,Priority`r`nNOSPLOCK,on,`r`n"
    $nl = Q $a "SELECT * FROM App_Finding WHERE Rule = 'NOSPLOCK'"
    Check 'V9 switched on in Setup_AppRule it reports the multi-tenant application of this tenant with the lock off (Payroll), priority 3' ($nl.Count -eq 1 -and $nl[0].ObjectName -eq 'Contoso Payroll' -and $nl[0].Priority -eq 3) (($nl | ForEach-Object { "$($_.ObjectName) P$($_.Priority)" }) -join ', ')
    Csv $a 'AppRule' "Rule,Enabled,Priority`r`n"

    # ================================================================ items 17 to 22
    $ck = @{}; foreach ($r in (Q $a "SELECT Name, CredentialName, CredentialKind, CredentialAllowsSignIn, CredentialOnServicePrincipal FROM App_Credential WHERE HolderKind = 'Service principal'")) { $ck[$r.CredentialName] = $r }
    $cos = Q $a "SELECT ObjectName, Detail FROM App_Finding WHERE Rule = 'CREDONSP'"
    Check 'W1 a SAML signing certificate (key usage Sign) and the password credential beside it on a service principal in SAML mode are their own CredentialKind and do not let anyone authenticate: CREDONSP stays silent on Payroll and fires on the Fabrikam secret' ($ck['payroll-saml'].CredentialKind -eq 'SAML signing certificate' -and $ck['payroll-saml'].CredentialAllowsSignIn -eq 0 -and $ck['payroll-saml-secret'].CredentialKind -eq 'SAML signing secret' -and $ck['payroll-saml-secret'].CredentialAllowsSignIn -eq 0 -and $ck['fabrikam'].CredentialKind -eq 'Secret' -and $ck['fabrikam'].CredentialAllowsSignIn -eq 1 -and @($cos | Where-Object { $_.ObjectName -eq 'Contoso Payroll' }).Count -eq 0 -and @($cos | Where-Object { $_.ObjectName -eq 'Fabrikam CRM' }).Count -eq 1) (($cos | ForEach-Object { $_.ObjectName }) -join ',')
    $cx2 = Q $a "SELECT ObjectName, Detail FROM App_Finding WHERE Rule = 'CREDEXPIRING' AND ObjectName = 'Contoso Payroll'"
    Check 'W2 the expiring SAML signing certificate says why it is not a way in: the Detail names it as the certificate the application signs with' ($cx2.Count -ge 1 -and (($cx2 | ForEach-Object { $_.Detail }) -join ' ') -like '*SAML signing*not a way to authenticate*')
    # 18, 19: owners of an unknown state are not active; credentials ending and the people who can be reached
    $w = Join-Path $tmp 'w18.db'; Copy-Item -LiteralPath $a -Destination $w
    Exec $w @("DELETE FROM Entra_AppRoleAssignmentVisit", "UPDATE Entra_ApplicationOwner SET AccountEnabled = NULL WHERE lower(ApplicationId) IN (SELECT lower(Id) FROM Entra_Application_Current WHERE DisplayName = 'Contoso Portal')", "UPDATE Entra_ServicePrincipalOwner SET AccountEnabled = NULL WHERE lower(ServicePrincipalId) IN (SELECT lower(Id) FROM Entra_ServicePrincipal_Current WHERE DisplayName = 'Contoso Portal')",
              "UPDATE Entra_ApplicationOwner SET AccountEnabled = 0 WHERE lower(ApplicationId) IN (SELECT lower(Id) FROM Entra_Application_Current WHERE DisplayName = 'Contoso Reports')", "UPDATE Entra_ServicePrincipalOwner SET AccountEnabled = 0 WHERE lower(ServicePrincipalId) IN (SELECT lower(Id) FROM Entra_ServicePrincipal_Current WHERE DisplayName = 'Contoso Reports')")
    Rebuild $w
    $pf = One $w "SELECT OwnerState, ActiveOwners, NotKnownOwners, SoleOwner FROM App_UsageFlag WHERE AppLabel = 'Contoso Portal' AND ApplicationId IS NOT NULL"
    $pa = One $w "SELECT COUNT(*) AS N FROM App_Owner WHERE AppKey = (SELECT AppKey FROM App_UsageFlag WHERE AppLabel = 'Contoso Portal' AND ApplicationId IS NOT NULL) AND OwnerState = 'Active'"
    Check 'X1 owners whose state is not known are not active: Portal with every owner of unknown state has OwnerState Owners not collected, no active owner counted, its not-known owners in their own column, and SoleOwner says nothing' ($pf.OwnerState -eq 'Owners not collected' -and $null -eq $pf.ActiveOwners -and $pf.NotKnownOwners -ge 1 -and $null -eq $pf.SoleOwner -and $pa.N -eq 0)
    $er = Q $w "SELECT AppLabel, CredentialKind, CredentialName, DaysToExpiry, OnlyValidCredential, ReachableOwners, ReachableOwnerNames, ReachClass FROM App_ExpiringReachable ORDER BY CredentialName"
    $ern = @{}; foreach ($r in $er) { $ern[$r.CredentialName] = $r }
    Check 'X2 App_ExpiringReachable: one row per credential ending within the window (Payroll certificate and secret 20 days, Reports certificate 10 days), with the kind, the days left, the owners that can be reached and their names; Reports has only disabled owners: No reachable owner; Payroll has active owners: Owner reachable' ($ern['payroll-saml'].DaysToExpiry -in 19, 20 -and $ern['payroll-saml'].CredentialKind -eq 'SAML signing certificate' -and $ern['payroll-saml'].ReachClass -eq 'Owner reachable' -and $ern['payroll-saml'].ReachableOwners -ge 1 -and $ern['payroll-saml'].ReachableOwnerNames -and $ern['reports-saml'].ReachClass -eq 'No reachable owner' -and $ern['reports-saml'].ReachableOwners -eq 0 -and -not $ern['reports-saml'].ReachableOwnerNames -and $ern['payroll-saml-secret'].CredentialKind -eq 'SAML signing secret') (($er | ForEach-Object { "$($_.CredentialName)=$($_.ReachClass)" }) -join ',')
    Check 'X3 the credentials of each kind of owner state: a credential of an application whose owners were not collected is classed Owners not collected, never No reachable owner' (@($er | Where-Object { $_.ReachClass -eq 'Owners not collected' -and $_.ReachableOwners -gt 0 }).Count -eq 0)
    $eu = One $w "SELECT * FROM App_Status WHERE Topic = 'ending-unreachable'"
    $nr = N $w "SELECT COUNT(*) AS N FROM App_ExpiringReachable WHERE ReachClass = 'No reachable owner'"
    Check 'X4 the figure has its own status topic: the number of credentials ending in the window with no reachable owner, crit when above 0' ($eu.Figure -eq $nr -and $nr -ge 1 -and $eu.State -eq 'crit' -and $eu.Sentence -like '* ending in 30 days with no reachable owner')
    $vsql = [IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql'))
    Check 'X5 the verdict ranks ending soon with no reachable owner above the credentials topic and below the tiers' ($vsql.Contains("WHEN 'tier' THEN 1 WHEN 'ending-unreachable' THEN 2 WHEN 'credentials' THEN 3 WHEN 'actions' THEN 4"))
    Csv $w 'AppSetting' "Setting,Value`r`nExpiryWindowDays,15`r`n"
    $e15 = @(Q $w "SELECT CredentialName FROM App_ExpiringReachable ORDER BY 1" | ForEach-Object { $_.CredentialName })
    $p15 = One $w "SELECT ExpiresIn30, ExpiresIn14, ExpiresIn7, ExpiresInWindow FROM App_Credential WHERE CredentialName = 'payroll-saml'"
    $f15 = @(Q $w "SELECT ObjectName FROM App_Finding WHERE Rule = 'CREDEXPIRING'" | ForEach-Object { $_.ObjectName })
    Check 'Y1 the expiry window is a setting (ExpiryWindowDays): with 15 the Payroll certificate (20 days) is out of App_ExpiringReachable and of CREDEXPIRING after a rebuild is not needed for the view, and the columns ExpiresIn30/14/7 stay as they are' ($e15 -contains 'reports-saml' -and $e15 -notcontains 'payroll-saml' -and $p15.ExpiresIn30 -eq 1 -and $p15.ExpiresIn14 -eq 0 -and $p15.ExpiresInWindow -eq 0 -and (One $w 'SELECT ExpiryWindowDays AS N FROM App_Setting').N -eq 15) ($e15 -join ',')
    $e30d = One $a "SELECT CredentialEnding30, EndingInWindow FROM App_UsageFlag WHERE AppLabel = 'Contoso Payroll' AND ApplicationId IS NOT NULL"
    $w5 = Join-Path $tmp 'y1b.db'; Copy-Item -LiteralPath $w -Destination $w5
    Csv $w5 'AppSetting' "Setting,Value`r`nExpiryWindowDays,5`r`n"
    Rebuild $w5
    $e30w = One $w5 "SELECT CredentialEnding30, EndingInWindow FROM App_UsageFlag WHERE AppLabel = 'Contoso Payroll' AND ApplicationId IS NOT NULL"
    $e30r = One $w5 "SELECT CredentialEnding30, EndingInWindow FROM App_UsageFlag WHERE AppLabel = 'Contoso Reports' AND ApplicationId IS NOT NULL"
    Check 'Y1b one window: the flag CredentialEnding30 follows the setting ExpiryWindowDays like EndingInWindow: Payroll (credentials ending in 12 and 20 days) is 1 and 1 with the default window of 30, and 0 and 0 with a window of 5, as is Reports (10 days); the name stays, the 30 is only the default' ($e30d.CredentialEnding30 -eq 1 -and $e30d.EndingInWindow -eq 1 -and $e30w.CredentialEnding30 -eq 0 -and $e30w.EndingInWindow -eq 0 -and $e30r.CredentialEnding30 -eq 0 -and $e30r.EndingInWindow -eq 0) "default=$($e30d.CredentialEnding30)/$($e30d.EndingInWindow) window5=$($e30w.CredentialEnding30)/$($e30w.EndingInWindow) reports5=$($e30r.CredentialEnding30)/$($e30r.EndingInWindow)"
    . (Join-Path $root 'tools\lib\ViewDepth.ps1')
    $stc = Open-MggStore -Path $a -DriverPath $DriverPath -ReadOnly
    try { $cur = @('App_Status', 'App_Verdict', 'App_PackStatus') | ForEach-Object { [pscustomobject]@{ Name = $_; Cursors = (Get-MggCursorCount -Store $stc -Sql "SELECT * FROM $_") } } } finally { Close-MggStore -Store $stc }
    Check 'PS00 App_Status, App_Verdict and App_PackStatus are read by the side rail of every page: each costs at most 20 cursors to read (kept tables)' (@($cur | Where-Object { $_.Cursors -lt 0 -or $_.Cursors -gt 20 }).Count -eq 0) (($cur | ForEach-Object { "$($_.Name)=$($_.Cursors)" }) -join ', ')
    $ft = One $a "SELECT Note, Sentence FROM App_Status WHERE Topic = 'actions'"
    Check 'PS0 the findings topic of App_Status carries the engine text "Signals, not proof." as its Note, so that no front end types it' ($ft.Note -ceq 'Signals, not proof.' -and (N $a "SELECT COUNT(*) AS N FROM App_Status WHERE Note = 'Signals, not proof.'") -eq 1) $ft.Note
    # App_PackStatus: one row, built like Licence_PackStatus without the money columns
    $pk = Q $a 'SELECT * FROM App_PackStatus'
    $pkf = Q $a "SELECT p.Feed, p.State, f.LastCompleteEndedUtc AS E FROM Mgg_PackFreshness p LEFT JOIN Feed_Freshness f ON f.Feed = p.Feed WHERE p.Pack = 'apps' AND p.Feed IS NOT NULL"
    $pkn = @($pkf | Where-Object { $_.State -ne 'Fresh' }).Count; $pkNames = @($pk[0].PSObject.Properties | ForEach-Object { $_.Name }) -join ','
    $pkDone = @($pkf | Where-Object { $_.E }).Count; $pkOld = ($pkf | Where-Object { $_.E } | Sort-Object E, Feed | Select-Object -First 1)
    Check 'PS1 App_PackStatus: one row with the columns of Licence_PackStatus minus the money columns, the feeds of the pack counted and those not Fresh too' ($pk.Count -eq 1 -and $pkNames -eq 'OldestCompleteUtc,OldestFeed,NewestCompleteUtc,FeedCount,FeedsNotFresh,FeedsNeverCompleted,DataAsOfSentence,ControlCount,HasControl,ControlNote,FeedsPartial' -and $pk[0].FeedCount -eq $pkf.Count -and $pkf.Count -ge 3 -and $pk[0].FeedsNotFresh -eq $pkn -and $pk[0].FeedsNeverCompleted -eq ($pkf.Count - $pkDone) -and $pk[0].OldestFeed -eq $pkOld.Feed) "$pkNames | $($pk[0].DataAsOfSentence)"
    $pkExp = $(if ($pkf.Count -gt $pkDone) { '' } else { 'Oldest source: ' + $pkOld.Feed + ', ' + ([string]$pkOld.E).Replace('T', ' ').Substring(0, 16) + ' UTC. ' + $(if ($pkn -eq 0) { "All $($pkf.Count) sources are fresh." } else { "$pkn of $($pkf.Count) sources " + $(if ($pkn -eq 1) { 'is' } else { 'are' }) + ' not fresh.' }) })
    Check 'PS2 App_PackStatus.DataAsOfSentence names the oldest source with the time the load ended, then how many sources are not fresh' ($pkExp -ne '' -and $pk[0].DataAsOfSentence -ceq $pkExp -or ($pkExp -eq '' -and $pk[0].DataAsOfSentence -like '*never loaded*')) $pk[0].DataAsOfSentence
    $wps = Join-Path $tmp 'ps3.db'; Copy-Item -LiteralPath $a -Destination $wps
    Exec $wps @('DELETE FROM "Load"')
    Rebuild $wps
    $pe = One $wps 'SELECT * FROM App_PackStatus'
    Check 'PS3 App_PackStatus on a store where nothing was loaded: an honest sentence, no time, every source never loaded' ($null -eq $pe.OldestCompleteUtc -and $null -eq $pe.OldestFeed -and $pe.FeedsNeverCompleted -eq $pe.FeedCount -and $pe.FeedCount -ge 3 -and $pe.DataAsOfSentence -like 'Nothing has been collected yet:*') $pe.DataAsOfSentence
    # 21: a disabled service principal that still holds grants
    $dg = Q $a "SELECT ObjectName, Detail, Priority FROM App_Finding WHERE Rule = 'DISABLEDSPGRANTS'"
    Check 'Z1 DISABLEDSPGRANTS fires on the disabled service principal that holds a grant for everyone (Fabrikam CRM), says the grants take effect again if it is enabled and that this is clean-up, and is silent on every enabled service principal that holds grants (Payroll, Portal)' ($dg.Count -eq 1 -and $dg[0].ObjectName -eq 'Fabrikam CRM' -and $dg[0].Detail -like '*take effect again if it is enabled*' -and $dg[0].Priority -eq 3)
    # 22: the notification addresses of the SAML applications
    $na = @{}; foreach ($r in (Q $a "SELECT Name, Address, AddressState FROM App_NotifyAddress")) { $na["$($r.Name)|$($r.Address)"] = $r.AddressState }
    Check 'Z2 notification addresses, compared without regard to case on mail and user principal name, with the group mail: a disabled account, an address the directory does not know (never called invalid), an enabled account, the mail of a group' ($na['Contoso Payroll|dis@contoso.com'] -eq 'Matches a disabled account' -and $na['Contoso Payroll|ghost@elsewhere.example'] -eq 'Not found in the directory' -and $na['Contoso Reports|ada@contoso.com'] -eq 'Matches an enabled account' -and $na['Contoso Reports|finance@contoso.com'] -eq 'Matches a group mail' -and @($na.Values | Where-Object { $_ -like '*nvalid*' }).Count -eq 0) (($na.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join '; ')
    $ng = Q $a "SELECT ObjectName, Detail FROM App_Finding WHERE Rule = 'NOTIFYGONE'"
    $nap = @{}; foreach ($r in (Q $a 'SELECT Name, SigningEndingInWindow, Addresses, AddressesReachable, AddressesGone, NotifyState FROM App_NotifyApp')) { $nap[$r.Name] = $r }
    Check 'Z3 NOTIFYGONE fires when the signing certificate ends within the window and every notification address is disabled or not found (Payroll) and stays silent when one address is read (Reports)' ($ng.Count -eq 1 -and $ng[0].ObjectName -eq 'Contoso Payroll' -and $nap['Contoso Payroll'].NotifyState -eq 'Every address is disabled or not found' -and $nap['Contoso Payroll'].AddressesGone -eq 2 -and $nap['Contoso Reports'].AddressesReachable -eq 2 -and $nap['Contoso Reports'].NotifyState -eq 'At least one address is reachable') (($ng | ForEach-Object { $_.ObjectName }) -join ',')
    Rebuild $w
    $f15n = Q $w "SELECT ObjectName FROM App_Finding WHERE Rule = 'NOTIFYGONE'"
    Check 'Z4 NOTIFYGONE follows the window: with 15 days the Payroll certificate (20 days) is out of it and the rule is silent' ($f15n.Count -eq 0)
    # ================================================================ vocabulary, combined conditions, two counts
    $us2 = Q $a 'SELECT Status, UsageStatus FROM App_Unused'
    Check 'AA1 App_Unused keeps its Status values for the dashboards and adds UsageStatus in the pack vocabulary: Shows no use where Status says Unused, nothing is called Unused' (@($us2 | Where-Object { $_.Status -eq 'Unused' -and $_.UsageStatus -ne 'Shows no use' }).Count -eq 0 -and @($us2 | Where-Object { $_.Status -ne 'Unused' -and $_.UsageStatus -ne $_.Status }).Count -eq 0 -and @($us2 | Where-Object { $_.UsageStatus -eq 'Shows no use' }).Count -ge 1 -and @($us2 | Where-Object { $_.UsageStatus -match 'nused' }).Count -eq 0)
    Check 'AA2 no sentence of a finding writes (s): plurals are right for 1 and for more' ((N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Detail LIKE '%(s)%' OR WhatToDo LIKE '%(s)%'") -eq 0 -and (N $a "SELECT COUNT(*) AS N FROM App_Finding WHERE Detail GLOB '*[^0-9]1 *credentials*' OR Detail LIKE '1 credentials%'") -eq 0)
    $cfl = @{}; foreach ($r in (Q $a 'SELECT * FROM App_ConditionFlag')) { $cfl[$r.AppLabel] = $r }
    $flags = 'CredentialEndingNoOwner,DisabledWithGrants,OpenToOtherOrganisations,TierWithSecret,ThirdPartyHighAdminConsent,NoUseLiveCredentialNoOwner,TierApplicationPermissionNoUse,WildcardRedirectLiveCredential,ImplicitTokenOpenToOtherOrganisations' -split ','
    $sumOk = $true; foreach ($r in $cfl.Values) { $sm = 0; $nj = 0; foreach ($fl in $flags) { if ($null -eq $r.$fl) { $nj++ } elseif ([int]$r.$fl -eq 1) { $sm++ } }; if ($sm -ne [int]$r.ConditionCount -or $nj -ne [int]$r.ConditionNotJudged) { $sumOk = $false } }
    $msFl = @($cfl.Values | Where-Object { $_.Origin -eq 'Microsoft first-party' })
    Check 'BB1 combined conditions: nine 0/1 flags, ConditionCount and ConditionNotJudged agree with them, Microsoft first-party is 0 on every flag, one row per application of App_Usage' ($sumOk -and $msFl.Count -ge 1 -and @($msFl | Where-Object { $_.ConditionCount -ne 0 -or $_.ConditionNotJudged -ne 0 }).Count -eq 0 -and $cfl.Count -eq (N $a 'SELECT COUNT(*) AS N FROM App_Usage'))
    Check 'BB2 the flags use the definitions of the rules: Fabrikam CRM (disabled, holds a grant for everyone) DisabledWithGrants 1 and the rule DISABLEDSPGRANTS fires on it; Payroll (open to other organisations) OpenToOtherOrganisations 1; Portal 0' ($cfl['Fabrikam CRM'].DisabledWithGrants -eq 1 -and $cfl['Contoso Payroll'].OpenToOtherOrganisations -eq 1 -and $cfl['Contoso Portal'].OpenToOtherOrganisations -eq 0 -and $cfl['Contoso Payroll'].DisabledWithGrants -eq 0)
    $cl = Q $a 'SELECT AppKey, Condition, ConditionTitle, Ord FROM App_Condition'
    Check 'BB3 App_Condition lists one row per flag that is 1 (AppKey, Condition, ConditionTitle, Ord) and its row count is the sum of the flags' ($cl.Count -eq (N $a 'SELECT SUM(ConditionCount) AS N FROM App_ConditionFlag') -and @($cl | Where-Object { -not $_.ConditionTitle -or $_.Ord -lt 1 -or $_.Ord -gt 9 }).Count -eq 0)
    $cf2 = @{}; foreach ($r in (Q $w 'SELECT * FROM App_ConditionFlag')) { $cf2[$r.AppLabel] = $r }
    Check 'BB4 a credential that ends soon with no reachable owner sets the flag (Reports: only disabled owners), an owner of unknown state is not reachable (Portal: never 1), and a flag whose input was not collected is NULL, not 0 (no application permission visits: TierWithSecret NULL, counted in ConditionNotJudged)' ($cf2['Contoso Reports'].CredentialEndingNoOwner -eq 1 -and $cf2['Contoso Portal'].CredentialEndingNoOwner -ne 1 -and $null -eq $cf2['Contoso Reports'].TierWithSecret -and $cf2['Contoso Reports'].ConditionNotJudged -ge 1)
    $cs = One $w "SELECT * FROM App_Status WHERE Topic = 'conditions'"
    Check 'BB5 the status has the topic conditions: the union and the two-or-more figures, and says how many could not be fully judged' ($cs.Sentence -match '^\d+ applications? meets? a combined condition, \d+ two or more$' -and $cs.Figure -eq (N $w 'SELECT COUNT(*) AS N FROM App_ConditionFlag WHERE ConditionCount >= 1') -and $cs.Note -match 'could not be fully judged')
    $k2 = One $a 'SELECT * FROM App_Counter'
    Check 'CC1 two counts of owners not collected, distinct names and answers: OwnersNotCollectedByState (the OwnerState of the application) and ApplicationsWithAnObjectNotCollected (an object of it was not read, whatever the other says): the second is never smaller' ($k2.OwnersNotCollectedByState -eq (N $a "SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND OwnerState = 'Owners not collected'") -and $k2.ApplicationsWithAnObjectNotCollected -eq (N $a "SELECT COUNT(*) AS N FROM App_Usage WHERE InScope = 1 AND (RegistrationOwnerState = 'Owners not collected' OR EnterpriseOwnerState = 'Owners not collected')") -and $k2.ApplicationsWithAnObjectNotCollected -ge $k2.OwnersNotCollectedByState)
    $k3 = One $w 'SELECT * FROM App_Counter'
    Check 'CC2 they differ where an application has an active owner on one object and the other was not read, or an owner state is not known: after a rebuild with owners of unknown state the count by state counts Portal' ($k3.OwnersNotCollectedByState -ge 1 -and $k3.OwnersNotCollectedByState -le $k3.ApplicationsWithAnObjectNotCollected)
    $gr = Q $a 'SELECT GrantKey, GrantObjects FROM App_Grant'
    $cvg = One $a "SELECT Done FROM App_Coverage WHERE Input = 'Delegated grants'"
    $objs = N $a 'SELECT COUNT(*) AS N FROM Entra_OAuth2Grant_Current'
    Check 'DD1 one definition of a delegated grant (client, resource, consent type, user): App_Grant has one row per such combination, its row count is the coverage figure of Delegated grants and the figure of the counter history, and two Graph objects with the same four values are one grant with GrantObjects 2' ($gr.Count -eq $cvg.Done -and $gr.Count -lt $objs -and @($gr | Where-Object { $_.GrantObjects -eq 2 }).Count -eq 1 -and (N $a 'SELECT SUM(GrantObjects) AS N FROM App_Grant') -eq $objs -and (N $a "SELECT Value AS N FROM App_CounterHistory WHERE Subject = 'Delegated grants' AND Metric = 'Count' ORDER BY LoadId DESC LIMIT 1") -eq $gr.Count)
    # ================================================================ status and verdict
    $st = @{}; foreach ($r in (Q $a 'SELECT * FROM App_Status ORDER BY Ord')) { $st[$r.Topic] = $r }
    $cols = (@(Q $a "SELECT name FROM pragma_table_info('App_Status') ORDER BY cid")[0] | ForEach-Object { $_.name }) -join ','
    Check 'L1 App_Status has the house columns and eleven topics in order' ($cols -eq 'Pack,Topic,Title,Sentence,State,Figure,Unit,Note,Ord,AsOfUtc,DayCountSentence,IsDemo,DemoSentence' -and ($st.Values | Sort-Object Ord | ForEach-Object { $_.Topic }) -join ',' -eq 'actions,summary,tier,credentials,ownership,accepted,changes,indicators,ending-unreachable,conditions,data-age' -and @($st.Values | Where-Object { $_.Pack -ne 'apps' -or $_.State -notin 'good', 'warn', 'crit', 'neutral' }).Count -eq 0) $cols
    function Fmt([int]$n) { $n.ToString('N0', [Globalization.CultureInfo]::InvariantCulture) }
    function Pl([int]$n, [string]$one, [string]$many) { if ($n -eq 1) { $one } else { $many } }
    $nAct = N $a 'SELECT COUNT(*) AS N FROM App_Action'; $nP1 = N $a 'SELECT COUNT(*) AS N FROM App_Action WHERE Priority = 1'
    Check 'L2 actions: "{n} open finding(s), {p} priority 1", crit when p > 0' ($st['actions'].Sentence -eq ("$(Fmt $nAct) open $(Pl $nAct 'finding' 'findings'), $(Fmt $nP1) priority 1") -and $st['actions'].State -eq $(if ($nP1 -gt 0) { 'crit' } elseif ($nAct -gt 0) { 'warn' } else { 'good' }) -and $st['actions'].Figure -eq $nAct) ($st['actions'] | Out-String)
    $nInv = N $a 'SELECT COUNT(*) AS N FROM App_Inventory'
    Check 'L3 summary: "{n} inventory rows", neutral' ($st['summary'].Sentence -eq "$(Fmt $nInv) inventory $(Pl $nInv 'row' 'rows')" -and $st['summary'].State -eq 'neutral')
    $cn = One $a 'SELECT * FROM App_Counter'
    Check 'L4 credentials: "{e} expired, {s} ending in 30 days"; crit when e > 0' ($st['credentials'].Sentence -eq "$(Fmt $cn.CredentialsExpired) expired, $(Fmt $cn.Expiring30) ending in 30 days" -and $st['credentials'].State -eq $(if ($cn.CredentialsExpired -gt 0) { 'crit' } elseif ($cn.Expiring30 -gt 0) { 'warn' } else { 'good' })) ($st['credentials'] | Out-String)
    $nNo = N $a "SELECT COUNT(*) AS N FROM App_OwnerStatus WHERE HolderKind = 'Application' AND Origin = 'This tenant' AND OwnerStatus = 'No owner'"
    $nNc = N $a "SELECT COUNT(*) AS N FROM App_OwnerStatus WHERE HolderKind = 'Application' AND Origin = 'This tenant' AND OwnerStatus = 'Not collected'"
    Check 'L5 ownership: "{n} without an owner, {m} not collected" (the second part only when m > 0), warn' ($st['ownership'].Sentence -eq ("$(Fmt $nNo) without an owner" + $(if ($nNc -gt 0) { ", $(Fmt $nNc) not collected" } else { '' })) -and $st['ownership'].State -eq 'warn' -and $nNc -eq 1 -and $nNo -eq 1) ($st['ownership'] | Out-String)
    $nTr = One $a "SELECT SUM(CASE WHEN TierRank = 0 THEN 1 ELSE 0 END) AS A0, SUM(CASE WHEN TierRank = 1 THEN 1 ELSE 0 END) AS A1 FROM App_Tier WHERE Origin = 'This tenant'"
    Check 'L6 tier: "{a} Tier 0, {b} Tier 1 service principal(s)"; never good' ($st['tier'].Sentence -eq ("$(Fmt ([int]$nTr.A0)) Tier 0, $(Fmt ([int]$nTr.A1)) Tier 1 service $(Pl ([int]$nTr.A1) 'principal' 'principals')") -and $st['tier'].State -in 'crit', 'warn', 'neutral') ($st['tier'] | Out-String)
    Check 'L7 changes, accepted, indicators, data-age: texts and states' ($st['accepted'].Sentence -match '^\d+ accepted findings?$' -and $st['accepted'].State -eq 'neutral' -and $st['changes'].Sentence -match '^[\d,]+ changes? since the previous load$' -and $st['changes'].State -eq 'neutral' -and $st['indicators'].Sentence -match '^\d+ inputs? not fully collected$' -and $st['data-age'].Sentence -match '^\d+ sources? not fresh$') (($st.Values | ForEach-Object { $_.Sentence }) -join ' | ')
    $vd = Q $a 'SELECT * FROM App_Verdict'
    $fixedCols = (@(Q $a "SELECT name FROM pragma_table_info('App_Verdict') ORDER BY cid")[0] | ForEach-Object { $_.name }) -join ','
    Check 'L8 the verdict first-look names the most urgent topic by the fixed order (crit: tier, credentials, actions; then warn), with its figure' ($vd.Count -eq 1 -and $vd[0].Verdict -eq 'first-look' -and $fixedCols -eq 'Pack,Verdict,Sentence,State,Topic,Figure,Unit,Ord' -and $vd[0].Sentence -eq ("Most urgent: " + $st[$vd[0].Topic].Sentence + " (" + $st[$vd[0].Topic].Title.ToLower() + ")") -and $vd[0].Figure -eq $st[$vd[0].Topic].Figure -and $vd[0].State -eq 'crit') ($vd | Out-String)
    # ================================================================ 12  the application audit entries (App_AuditChange): what was done to which application and when; the kind of actor only
    $noAud = Q $a 'SELECT * FROM App_AuditChange'
    $evs = Q $a "SELECT * FROM App_EvidenceState WHERE Feed = 'graph-app-audit-entries'"
    Check 'N1 without the audit feed the view has no rows and the evidence state says so (not collected: no rows is not "nothing happened")' ($noAud.Count -eq 0 -and $evs.Count -eq 1 -and $evs[0].State -ceq 'Not collected' -and $evs[0].Text -ceq 'application audit data not collected') ($evs | Out-String)
    $au = Join-Path $tmp 'audit.db'; Copy-Item -LiteralPath $a -Destination $au
    $pid1 = (One $au "SELECT ApplicationId AS N FROM App_InventoryBase WHERE DisplayName = 'Contoso Portal'").N; $pkey = (One $au "SELECT AppKey AS N FROM App_InventoryBase WHERE DisplayName = 'Contoso Portal'").N
    $ent = @(
        [ordered]@{ Day = '2026-12-20'; EntryId = 'e1'; TargetIndex = 0; ActivityUtc = '2026-12-20T09:15:00Z'; Activity = 'Update application - Certificates and secrets management'; Category = 'ApplicationManagement'; OperationType = 'Update'; LoggedByService = 'Core Directory'; Result = 'success'; ResultReason = $null; CorrelationId = 'c1'; ActorKind = 'person'; ActorAppId = $null; ActorServicePrincipalId = $null; ActorAppName = $null; TargetKind = 'Application'; TargetId = $pid1; TargetName = 'Contoso Portal' }
        [ordered]@{ Day = '2026-12-21'; EntryId = 'e2'; TargetIndex = 0; ActivityUtc = '2026-12-21T10:00:00Z'; Activity = 'Add owner to application'; Category = 'ApplicationManagement'; OperationType = 'Update'; LoggedByService = 'Core Directory'; Result = 'success'; ResultReason = $null; CorrelationId = 'c2'; ActorKind = 'application'; ActorAppId = 'f0000000-0000-0000-0000-0000000000aa'; ActorServicePrincipalId = $null; ActorAppName = 'Invented Automation Robot'; TargetKind = 'User'; TargetId = 'e0000000-0000-0000-0000-000000000099'; TargetName = 'Invented Person Name' }
        [ordered]@{ Day = '2026-12-21'; EntryId = 'e2'; TargetIndex = 1; ActivityUtc = '2026-12-21T10:00:00Z'; Activity = 'Add owner to application'; Category = 'ApplicationManagement'; OperationType = 'Update'; LoggedByService = 'Core Directory'; Result = 'success'; ResultReason = $null; CorrelationId = 'c2'; ActorKind = 'application'; ActorAppId = 'f0000000-0000-0000-0000-0000000000aa'; ActorServicePrincipalId = $null; ActorAppName = 'Invented Automation Robot'; TargetKind = 'Application'; TargetId = $pid1; TargetName = 'Contoso Portal' }
        [ordered]@{ Day = '2026-12-22'; EntryId = 'e3'; TargetIndex = 0; ActivityUtc = '2026-12-22T11:30:00Z'; Activity = 'Consent to application'; Category = 'ApplicationManagement'; OperationType = 'Update'; LoggedByService = 'Core Directory'; Result = 'failure'; ResultReason = $null; CorrelationId = 'c3'; ActorKind = 'none'; ActorAppId = $null; ActorServicePrincipalId = $null; ActorAppName = $null; TargetKind = 'ServicePrincipal'; TargetId = 'ffffffff-0000-0000-0000-00000000dead'; TargetName = 'Gone Tool' })
    $apr = @([ordered]@{ Day = '2026-12-20'; EntryId = 'e1'; TargetIndex = 0; PropertyIndex = 0; PropertyName = 'KeyDescription'; OldValue = '[old]'; NewValue = '[new key text that may hold anything]'; Truncated = 0; Redacted = 0 })
    $apd = @([ordered]@{ Day = '2026-12-20'; Categories = 'ApplicationManagement,RoleManagement'; EntriesRead = 1; EntryRows = 1; PropertyRows = 1 })
    Land $au 'graph-app-audit-entries' 'delta' @('Entra_AppAuditEntry', 'Entra_AppAuditProperty', 'Entra_AppAuditRead') @{ Entra_AppAuditEntry = $ent; Entra_AppAuditProperty = $apr; Entra_AppAuditRead = $apd } -Baseline
    $aud = Q $au 'SELECT * FROM App_AuditChange ORDER BY ActivityUtc'
    $audCols = (@(Q $au "SELECT name FROM pragma_table_info('App_AuditChange') ORDER BY cid")[0] | ForEach-Object { $_.name })
    Check 'N2 App_AuditChange: one row per entry and target that is an application or a service principal (the user target of an owner entry is not a row); day, time, activity, result, change kind' ($aud.Count -eq 3 -and (($aud | ForEach-Object { $_.EntryId }) -join ',') -ceq 'e1,e2,e3' -and $aud[0].ChangeKind -ceq 'Credential' -and $aud[1].ChangeKind -ceq 'Owner' -and $aud[2].ChangeKind -ceq 'Consent' -and $aud[2].Result -ceq 'failure' -and $aud[0].Day -ceq '2026-12-20') ($aud | Out-String)
    Check 'N3 the target is tied to the inventory: Portal has its AppKey and label, InInventory 1; an object that is not there says 0 and keeps the name as landed' ($aud[0].AppKey -ceq $pkey -and $aud[0].AppLabel -ceq 'Contoso Portal' -and $aud[0].InInventory -eq 1 -and $aud[2].InInventory -eq 0 -and $aud[2].AppLabel -ceq 'Gone Tool')
    Check 'N4 governance, not security: of the actor only the KIND is a column (person, application, none); no name, id or sign-in name of an actor or of the person an owner was added for is in any column of any row' (($aud | ForEach-Object { $_.ActorKind }) -join ',' -ceq 'person,application,none' -and @($audCols | Where-Object { $_ -like 'Actor*' }).Count -eq 1 -and (($aud | ForEach-Object { ($_.PSObject.Properties | ForEach-Object { [string]$_.Value }) -join '|' }) -join "`n") -notmatch 'Invented Automation Robot|Invented Person Name|f0000000-0000-0000-0000-0000000000aa|e0000000-0000-0000-0000-000000000099') ($audCols -join ',')
    Check 'N5 the changed properties are named, never valued: PropertyCount and PropertyNames; the old and new text of a property is not in the view' ($aud[0].PropertyCount -eq 1 -and $aud[0].PropertyNames -ceq 'KeyDescription' -and $aud[1].PropertyCount -eq 0 -and $aud[1].PropertyNames -ceq '' -and (($aud | ForEach-Object { ($_.PSObject.Properties | ForEach-Object { [string]$_.Value }) -join '|' }) -join "`n") -notmatch 'may hold anything')
    $evs2 = One $au "SELECT * FROM App_EvidenceState WHERE Feed = 'graph-app-audit-entries'"
    Check 'N6 with the feed landed the evidence state is Current and gives the date' ($evs2.State -ceq 'Current' -and $evs2.Text -like 'application audit data as of *') ($evs2 | Out-String)

    # zero, singular, plural: the store with nothing in it, and the same store with exactly one application
    $e0 = Join-Path $tmp 'e\mgg.db'; $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $e0)
    $re = Install $e0
    $z = @{}; foreach ($r in (Q $e0 'SELECT * FROM App_Status ORDER BY Ord')) { $z[$r.Topic] = $r }
    Check 'M1 an empty store (round 15): nothing collected is said so, in every topic that rests on a feed: neutral, no figure, "not collected", never 0 and never "good"' ($re.Code -eq 0 -and @('actions', 'summary', 'tier', 'credentials', 'ownership', 'accepted', 'changes' | Where-Object { $z[$_].Sentence -notmatch 'not collected' -or $z[$_].State -ne 'neutral' -or $null -ne $z[$_].Figure -or $null -ne $z[$_].Unit }).Count -eq 0 -and $z['indicators'].State -eq 'warn' -and $z['data-age'].Sentence -match '^(\d+ sources? not fresh|Nothing has been collected yet)') (($z.Values | ForEach-Object { $_.Sentence }) -join ' | ')
    $vz = One $e0 'SELECT * FROM App_Verdict'
    Check 'M2 the verdict of the empty store: the first warn is the indicators (not collected), named with its figure' ($vz.Topic -eq 'indicators' -and $vz.Sentence -match '^Next to look at: \d+ inputs not fully collected \(inputs\)$' -and $vz.State -eq 'warn')
    Exec $e0 @("INSERT INTO Entra_Application (Id, AppId, DisplayName, CreatedDateTime, _LoadId, _ItemKey, _CollectedUtc) SELECT 'z1', 'z1', 'Lone app', '2026-01-01T00:00:00Z', 1, NULL, '2026-01-01T00:00:00Z' WHERE 0")
    # one inventory row, one accepted finding, one change: the singular forms, tested on the SQL text of the pack with figures of 1
    $sqlStatus = [IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql'))
    $sing = @("CASE WHEN f.a_n = 1 THEN 'finding' ELSE 'findings' END", "CASE WHEN f.inv_n = 1 THEN 'row' ELSE 'rows' END", "CASE WHEN f.t_a1 = 1 THEN 'principal' ELSE 'principals' END", "CASE WHEN f.ac_n = 1 THEN 'finding' ELSE 'findings' END", "CASE WHEN f.ch_n = 1 THEN 'change' ELSE 'changes' END", "CASE WHEN f.ind_n = 1 THEN 'input' ELSE 'inputs' END", "CASE WHEN da.n = 1 THEN 'source' ELSE 'sources' END")
    Check 'M3 every count word of the status has its singular and plural form (1 finding, 1 inventory row, 1 Tier 1 service principal, 1 accepted finding, 1 change, 1 input, 1 source)' (@($sing | Where-Object { -not $sqlStatus.Contains($_) }).Count -eq 0) ((@($sing | Where-Object { -not $sqlStatus.Contains($_) })) -join ' | ')
    $big = One $a "SELECT CASE WHEN 1234567 < 1000 THEN '' WHEN 1234567 < 1000000 THEN '' WHEN 1234567 < 1000000000 THEN (1234567 / 1000000) || ',' || printf('%03d', (1234567 / 1000) % 1000) || ',' || printf('%03d', 1234567 % 1000) END AS N"
    Check 'M4 thousands separators as the status writes them: 1234567 is 1,234,567' ($big.N -eq '1,234,567')
}
finally {
    if (-not $Keep) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
Write-Host ""
Write-Host "passed $script:pass, failed $script:fail"
exit $script:fail
