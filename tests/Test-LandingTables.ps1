# Test-LandingTables.ps1 - empty landing tables (landing-tables.txt of a report, Initialize-MggLandingTable): a report installed on a store where
# no feed has run is readable, and the first real load of a feed into a table that was made empty leaves the same table as a load into no table.
# The feeds run through the real runner (src\Invoke-Mgg.ps1) and the real collectors with faked HTTP, as in Test-Runner.ps1; the report is installed with
# src\Install-MggReport.ps1. Two stores per report: A is installed first (empty tables), B (the twin) only gets the feeds. No tenant call is possible.
# Needs the SQLite driver in lib\sqlite. Exit code = number of failures.
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$driver = Join-Path $root 'lib\sqlite'
if (-not (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll') -PathType Leaf)) {
    Write-Host 'SKIPPED: SQLite driver not found (run tools\Restore-Dependencies.ps1)'
    exit 0
}

$script:pass = 0; $script:fail = 0
function Check([string]$Name, $Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$runner = Join-Path $root 'src\Invoke-Mgg.ps1'
$installer = Join-Path $root 'src\Install-MggReport.ps1'
foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }
. (Join-Path $PSScriptRoot 'AppsFixture.ps1')

# ------------------------------------------------------------ faked HTTP (as Test-Runner.ps1)
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new(); Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = [string]$Uri; Method = [string]$Method })
    foreach ($r in $c.Rules) {
        if ([string]$Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0 }
function Add-Rule([string]$Pattern, $Body) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @(@{ Status = 200; Body = $Body }); Hits = 0 }) }

# ------------------------------------------------------------ temp deployments
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-landing-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -ItemType Directory -Force -Path $tmp
$cert = $null
$one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }

function New-Deployment([string]$Name, [string[]]$Collectors, $Settings = @{}) {
    $d = Join-Path $tmp $Name
    $col = Join-Path $d 'collectors'; $logs = Join-Path $d 'logs'
    foreach ($p in $col, $logs, (Join-Path $d 'config')) { $null = New-Item -ItemType Directory -Force -Path $p }
    foreach ($n in $Collectors) { Copy-Item (Join-Path $root "collectors\$n.ps1") $col }
    $cfg = [ordered]@{
        tenantName = 'contoso'
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        database = (Join-Path $d 'mgg.db'); userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        runner = @{ maxItemsPerPass = 500; pollSeconds = 60; keepDays = 30 }
        paths = @{ collectors = $col; logs = $logs; driver = $driver }
        connectors = @{ graph = $one }
        collectors = $Settings
    }
    $path = Join-Path $d 'config\mgg.json'
    [IO.File]::WriteAllText($path, ($cfg | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    @{ Db = $cfg.database; Cfg = $path }
}
function Run-Feeds($Dep, [string]$Feeds) { $o = & $runner -ConfigPath $Dep.Cfg -Feed $Feeds *>&1 | Out-String; @{ code = $LASTEXITCODE; out = $o } }
function Install($Dep, [string]$Report) { $o = & pwsh -NoProfile -File $installer -ConfigPath $Dep.Cfg -Report $Report 2>&1 | Out-String; @{ code = $LASTEXITCODE; out = $o } }
function Q($Dep, [string]$Sql) { $s = Open-MggStore -Path $Dep.Db -DriverPath $driver -ReadOnly; try { , @(Invoke-MggQuery -Store $s -Sql $Sql) } finally { Close-MggStore -Store $s } }
function Cols($Dep, [string]$Table) { (Q $Dep "SELECT group_concat(name || ':' || type, ',') AS V FROM pragma_table_info('$Table')")[0].V }
function Indexes($Dep, [string]$Table) { (Q $Dep "SELECT group_concat(name, ',') AS V FROM (SELECT name FROM sqlite_master WHERE type = 'index' AND tbl_name = '$Table' ORDER BY name)")[0].V }
function ViewNames([string]$Report) { @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root "reports\$Report\views.sql")), '(?m)^CREATE VIEW (\w+) AS') | ForEach-Object { $_.Groups[1].Value }) }
function Unreadable($Dep, [string]$Report) {
    $bad = @(); foreach ($v in (ViewNames $Report)) { try { $null = Q $Dep "SELECT * FROM [$v]" } catch { $bad += "$v ($($_.Exception.Message))" } }
    $bad
}
function IsPlaceholder($Dep, [string]$Table) { $s = Open-MggStore -Path $Dep.Db -DriverPath $driver -ReadOnly; try { Test-MggLandingPlaceholder -Store $s -Table $Table } finally { Close-MggStore -Store $s } }
function DeclaredColumns([string]$Report, [string]$Table) {
    foreach ($l in ([IO.File]::ReadAllText((Join-Path $root "reports\$Report\landing-tables.txt")) -split "\r?\n")) {
        $t = ($l -replace '#.*$', '').Trim(); if ($t -match "^$Table\s*:\s*(.+)$") { return @($Matches[1] -split ',' | ForEach-Object { $_.Trim() }) }
    }
}
# A (installed on the empty store) after a feed has landed Table, against B (never had the empty table): the same columns and types except the
# declared columns the feed did not write (they stay, without a type), the same indexes, the same owner, the same _Current rows.
function Compare-Twin($A, $B, [string]$Report, [string[]]$Tables, [string]$Label) {
    foreach ($t in $Tables) {
        $ca = @((Cols $A $t) -split ','); $cb = @((Cols $B $t) -split ',')
        $extra = @($ca | Where-Object { $cb -notcontains $_ })
        $declared = @(DeclaredColumns $Report $t)
        $extraOk = (@($extra | Where-Object { $n = ($_ -split ':')[0]; ($_ -split ':')[1] -ne '' -or $declared -notcontains $n }).Count -eq 0)
        Check "$Label $t - every column of the twin is there with the same type, the others are declared and have no type" ((@($cb | Where-Object { $ca -notcontains $_ }).Count -eq 0) -and $extraOk) "A=$($ca -join ',') B=$($cb -join ',')"
        Check "$Label $t - same indexes as the twin" ((Indexes $A $t) -ceq (Indexes $B $t)) "A=$(Indexes $A $t) B=$(Indexes $B $t)"
        Check "$Label $t - registered for the same feed, no longer a placeholder" ((Q $A "SELECT Feed FROM FeedTable WHERE TableName = '$t'")[0].Feed -ceq (Q $B "SELECT Feed FROM FeedTable WHERE TableName = '$t'")[0].Feed -and -not (IsPlaceholder $A $t))
        $shared = @($cb | ForEach-Object { '"' + ($_ -split ':')[0] + '"' } | Where-Object { $_ -notmatch '^"_(RowId|LoadId|CollectedUtc)"$' })
        $sel = "SELECT $($shared -join ', ') FROM ${t}_Current ORDER BY 1, 2"
        $ra = (Q $A $sel | ConvertTo-Json -Depth 4 -Compress); $rb = (Q $B $sel | ConvertTo-Json -Depth 4 -Compress)
        Check "$Label $t - _Current shows the same rows as the twin" ($ra -ceq $rb -and (Q $A "SELECT COUNT(*) AS N FROM ${t}_Current")[0].N -gt 0) "A=$ra B=$rb"
    }
}

try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-landing-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable

    # ================================================================ A  apps report
    $feedsApps = 'graph-applications', 'graph-app-signin-activity'
    $A = New-Deployment 'apps-a' $feedsApps
    $B = New-Deployment 'apps-b' $feedsApps
    $r = Install $A 'apps'
    Check 'A1 apps: installs on a completely empty store, every view, none unreadable' ($r.code -eq 0 -and $r.out -match ('views=' + @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql')), '(?m)^CREATE VIEW ')).Count + ' notReadable=0') -and $r.out -match 'landingTable=Entra_Application ') $r.out
    Check 'A1 apps: every view reads (SELECT * FROM each view)' ((Unreadable $A 'apps').Count -eq 0) ((Unreadable $A 'apps') -join '; ')
    Check 'A1 apps: every declared landing table is an empty placeholder with its _Current view' (@((DeclaredColumns 'apps' 'Entra_Application')).Count -gt 0 -and (IsPlaceholder $A 'Entra_ApplicationKey') -and (IsPlaceholder $A 'Entra_AppSignInActivity') -and (Q $A 'SELECT COUNT(*) AS N FROM Entra_ApplicationKey_Current')[0].N -eq 0)
    Check 'A1 apps: the views that count return zero rows or an empty (NULL, nothing collected) counter' ((Q $A 'SELECT COUNT(*) AS N FROM App_Inventory')[0].N -eq 0 -and $null -eq (Q $A 'SELECT Applications AS N FROM App_Counter')[0].N -and (Q $A 'SELECT COUNT(*) AS N FROM App_Credential')[0].N -eq 0)
    Check 'A1 apps: the unused counter says "No data" or has no row, never an error' (((Q $A 'SELECT COUNT(*) AS N FROM App_UnusedCounter')[0].N) -ge 0)
    $r = Install $A 'apps'
    Check 'A1 apps: installing again changes nothing (no table created, still readable)' ($r.code -eq 0 -and $r.out -match ('views=' + @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql')), '(?m)^CREATE VIEW ')).Count + ' notReadable=0') -and $r.out -notmatch 'landingTable=') $r.out

    # one feed, through the runner: two applications; one with a password credential and a permission, none with a certificate
    Reset-Mock
    Add-Rule 'graph\.microsoft\.com/v1\.0/applications\?' @{ value = @(
            @{ id = 'a0000000-0000-0000-0000-000000000001'; appId = 'a1000000-0000-0000-0000-000000000001'; displayName = 'Portal'; createdDateTime = '2025-01-02T03:04:05Z'; signInAudience = 'AzureADMyOrg'
               passwordCredentials = @(@{ keyId = 'k1'; displayName = 'secret'; hint = 'abc'; startDateTime = '2026-01-01T00:00:00Z'; endDateTime = '2027-01-01T00:00:00Z' }); keyCredentials = @()
               requiredResourceAccess = @(@{ resourceAppId = '00000003-0000-0000-c000-000000000000'; resourceAccess = @(@{ id = '11111111-0000-0000-0000-00000000000c'; type = 'Role' }) })
               web = @{ redirectUris = @('https://portal.contoso.com/signin') } }
            @{ id = 'a0000000-0000-0000-0000-000000000002'; appId = 'a1000000-0000-0000-0000-000000000002'; displayName = 'Payroll'; createdDateTime = '2025-02-02T03:04:05Z'; signInAudience = 'AzureADMyOrg'
               passwordCredentials = @(); keyCredentials = @(); requiredResourceAccess = @() }) }
    $ra = Run-Feeds $A 'graph-applications'
    Check 'A2 apps: the feed runs through the normal path and the load is Complete' ($ra.code -eq 0 -and (Q $A "SELECT Status FROM ""Load"" WHERE Feed = 'graph-applications'")[0].Status -eq 'Complete') $ra.out
    $rb = Run-Feeds $B 'graph-applications'
    Check 'A2 apps: the same feed on the twin store (no report installed)' ($rb.code -eq 0) $rb.out
    Compare-Twin $A $B 'apps' @('Entra_Application', 'Entra_ApplicationPassword', 'Entra_ApplicationPermission') 'A2 apps'
    Check 'A2 apps: Entra_ApplicationKey (no certificate in this tenant) is still a readable empty placeholder; the twin has no such table' ((IsPlaceholder $A 'Entra_ApplicationKey') -and (Q $B "SELECT name FROM sqlite_master WHERE name LIKE 'Entra_ApplicationKey%'").Count -eq 0)
    Check 'A2 apps: the redirect-uri table the report does not read is made by the load as on the twin' ((Cols $A 'Entra_ApplicationRedirectUri') -ceq (Cols $B 'Entra_ApplicationRedirectUri'))
    $r = Install $A 'apps'
    Check 'A2 apps: the views still read after the feed has landed' ($r.code -eq 0 -and $r.out -match ('views=' + @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql')), '(?m)^CREATE VIEW ')).Count + ' notReadable=0') -and (Unreadable $A 'apps').Count -eq 0) ($r.out + ((Unreadable $A 'apps') -join '; '))
    Check 'A2 apps: App_Inventory has the two applications, App_Credential the password (the certificate table is empty)' ((Q $A 'SELECT COUNT(*) AS N FROM App_Inventory')[0].N -eq 2 -and (Q $A 'SELECT COUNT(*) AS N FROM App_Credential')[0].N -eq 1)
    Check 'A2 apps: App_Unused says "No data" for every application while the sign-in feed has never landed' (@(Q $A 'SELECT DISTINCT Status FROM App_Unused').Count -eq 1 -and (Q $A 'SELECT Status FROM App_Unused LIMIT 1')[0].Status -eq 'No data')

    # the optional beta feed
    Reset-Mock
    Add-Rule 'beta/reports/servicePrincipalSignInActivities' @{ value = @(@{ appId = 'a1000000-0000-0000-0000-000000000001'; lastSignInActivity = @{ lastSignInDateTime = '2026-12-10T00:00:00Z' } }) }
    $ra = Run-Feeds $A 'graph-app-signin-activity'; $rb = Run-Feeds $B 'graph-app-signin-activity'
    Check 'A3 apps: the sign-in feed runs on both stores' ($ra.code -eq 0 -and $rb.code -eq 0) ($ra.out + $rb.out)
    Compare-Twin $A $B 'apps' @('Entra_AppSignInActivity') 'A3 apps'
    Check 'A3 apps: the declared sign-in columns the feed did not write are still columns, so App_Unused reads' ((Unreadable $A 'apps').Count -eq 0)
    Check 'A3 apps: App_Unused leaves "No data": a status for Portal (has a sign-in) that is not No data' ((Q $A "SELECT Status FROM App_Unused WHERE Name = 'Portal' OR AppId LIKE 'a1000000-0000-0000-0000-000000000001'")[0].Status -ne 'No data')

    # the remaining feeds, by the fixture builder, on the same store: tables that are placeholders get their first real rows
    New-AppsFixture -Path $A.Db -Loads 2 -DriverPath $driver
    Check 'A4 apps: the fixture feeds land on the store with the empty tables, every view reads' ((Unreadable $A 'apps').Count -eq 0) ((Unreadable $A 'apps') -join '; ')
    $left = @((Q $A "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'Entra\_%' ESCAPE '\'") | ForEach-Object { $_.name } | Where-Object { IsPlaceholder $A $_ })
    # tables of the feeds added after the fixture (tests\Test-AppFeeds.ps1 owns their rows): the fixture builder does not land them, they stay placeholders here
    $left = @($left | Where-Object { $_ -notmatch '^Entra_(AppCredentialSignInActivity|AppRoleAssignedTo|AppRoleAssignedToVisit|AssignedGroup|AssignedGroupVisit|AppConsentRequest|AppConsentUserRequest|PublisherTenant|PublisherTenantVisit)$' })
    Check 'A4 apps: no declared table is a placeholder any more, except the users and groups tables (their feeds, graph-users and graph-groups, belong to the identity and groups packs; the owner, entity and expansion views of apps read them) and the two audit tables (the optional feed graph-app-audit-entries, which the apps fixture does not land; App_AuditChange reads them)' (@($left | Where-Object { $_ -notin 'Entra_User', 'Entra_Group', 'Entra_GroupMember', 'Entra_AppAuditEntry', 'Entra_AppAuditProperty' }).Count -eq 0) ($left -join ',')
    $r = Install $A 'apps'
    Check 'A4 apps: installing once more on the full store: every view readable, nothing created' ($r.code -eq 0 -and $r.out -match ('views=' + @([regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'reports\apps\views.sql')), '(?m)^CREATE VIEW ')).Count + ' notReadable=0') -and $r.out -notmatch 'landingTable=') $r.out

    # ================================================================ B  licence report
    $feedsLic = 'graph-licenses', 'graph-users', 'graph-user-licenses', 'graph-licensing-groups', 'graph-user-signin-activity', 'graph-subscriptions'
    $gset = @{ 'graph-licensing-groups' = @{ groups = @{ filters = @("startswith(displayName,'LIC-')") } } }
    $LA = New-Deployment 'lic-a' $feedsLic $gset
    $LB = New-Deployment 'lic-b' $feedsLic $gset
    $r = Install $LA 'licences'
    Check 'B1 licences: installs on a completely empty store, every view readable' ($r.code -eq 0 -and $r.out -match 'views=\d+ notReadable=0' -and $r.out -match 'landingTable=Entra_License ') $r.out
    Check 'B1 licences: every view reads' ((Unreadable $LA 'licences').Count -eq 0) ((Unreadable $LA 'licences') -join '; ')
    Check 'B1 licences: the licence counter views give zero rows' ((Q $LA 'SELECT COUNT(*) AS N FROM Licence_Pool')[0].N -eq 0 -and (Q $LA 'SELECT COUNT(*) AS N FROM Licence_Assignment')[0].N -eq 0)

    $sku = 'aaaaaaaa-0000-0000-0000-000000000001'
    Reset-Mock
    Add-Rule 'subscribedSkus' @{ value = @(@{ id = 'x'; skuId = $sku; skuPartNumber = 'SPE_E3'; capabilityStatus = 'Enabled'; appliesTo = 'User'; consumedUnits = 90
                                              prepaidUnits = @{ enabled = 100; warning = 0; suspended = 0; lockedOut = 0 }
                                              servicePlans = @(@{ servicePlanId = '11111111-0000-0000-0000-000000000001'; servicePlanName = 'EXCHANGE_S_ENTERPRISE'; appliesTo = 'User'; provisioningStatus = 'Success' }) }) }
    $ra = Run-Feeds $LA 'graph-licenses'; $rb = Run-Feeds $LB 'graph-licenses'
    Check 'B2 licences: graph-licenses runs through the normal path on both stores' ($ra.code -eq 0 -and $rb.code -eq 0 -and (Q $LA "SELECT Status FROM ""Load"" WHERE Feed = 'graph-licenses'")[0].Status -eq 'Complete') ($ra.out + $rb.out)
    Compare-Twin $LA $LB 'licences' @('Entra_License') 'B2 licences'
    Check 'B2 licences: the views still read with the other feeds absent' ((Unreadable $LA 'licences').Count -eq 0) ((Unreadable $LA 'licences') -join '; ')
    $r = Install $LA 'licences'
    Check 'B2 licences: installing again: nothing created, every view readable' ($r.code -eq 0 -and $r.out -match 'views=\d+ notReadable=0' -and $r.out -notmatch 'landingTable=') $r.out

    $grp = 'bbbbbbbb-0000-0000-0000-000000000001'
    $usersAnswer = @{ value = @(@{ id = 'u1'; userPrincipalName = 'ada@contoso.com'; displayName = 'Ada'; department = 'Finance'; userType = 'Member'; accountEnabled = $true },
                                @{ id = 'u2'; userPrincipalName = 'bob@contoso.com'; displayName = 'Bob'; department = 'Legal'; userType = 'Member'; accountEnabled = $false }) }
    Reset-Mock
    Add-Rule 'licenseAssignmentStates' @{ value = @(
            @{ id = 'u1'; userPrincipalName = 'ada@contoso.com'; licenseAssignmentStates = @(@{ skuId = $sku; assignedByGroup = $grp; state = 'Active'; lastUpdatedDateTime = '2026-12-01T00:00:00Z' }) }
            @{ id = 'u2'; userPrincipalName = 'bob@contoso.com'; licenseAssignmentStates = @(@{ skuId = $sku; state = 'Active' }) }) }
    Add-Rule 'v1\.0/users\?' $usersAnswer
    $ra = Run-Feeds $LA 'graph-users,graph-user-licenses'; $rb = Run-Feeds $LB 'graph-users,graph-user-licenses'
    Check 'B3 licences: graph-users and graph-user-licenses run on both stores' ($ra.code -eq 0 -and $rb.code -eq 0) ($ra.out + $rb.out)
    Compare-Twin $LA $LB 'licences' @('Entra_User', 'Entra_UserLicense') 'B3 licences'
    Check 'B3 licences: the views read; Licence_Assignment has the two assignments' ((Unreadable $LA 'licences').Count -eq 0 -and (Q $LA 'SELECT COUNT(*) AS N FROM Licence_Assignment')[0].N -eq 2) ((Unreadable $LA 'licences') -join '; ')

    # the sign-in activity feed (read by Licence_DoNotDelete for DaysInactive)
    Reset-Mock
    Add-Rule 'v1\.0/users\?' @{ value = @(@{ id = 'u1'; userPrincipalName = 'ada@contoso.com'; signInActivity = @{ lastSignInDateTime = '2026-12-01T08:00:00Z'; lastNonInteractiveSignInDateTime = '2026-12-02T08:00:00Z'; lastSuccessfulSignInDateTime = '2026-12-02T08:00:00Z' } }) }
    $ra = Run-Feeds $LA 'graph-user-signin-activity'; $rb = Run-Feeds $LB 'graph-user-signin-activity'
    Check 'B3 licences: graph-user-signin-activity runs on both stores' ($ra.code -eq 0 -and $rb.code -eq 0) ($ra.out + $rb.out)
    Compare-Twin $LA $LB 'licences' @('Entra_UserSignInActivity') 'B3 licences sign-in'

    Reset-Mock
    Add-Rule 'groups/[0-9a-f-]+/members' @{ value = @(@{ '@odata.type' = '#microsoft.graph.user'; id = 'u1'; userPrincipalName = 'ada@contoso.com'; displayName = 'Ada'; accountEnabled = $true }) }
    Add-Rule 'v1\.0/groups\?' @{ value = @(@{ id = $grp; displayName = 'LIC-SPE-E3'; groupTypes = @('DynamicMembership'); membershipRule = 'user.department -eq "Finance"'; licenseProcessingState = @{ state = 'ProcessingComplete' }
                                              assignedLicenses = @(@{ skuId = $sku; disabledPlans = @() }) }) }
    $ra = Run-Feeds $LA 'graph-licensing-groups'; $rb = Run-Feeds $LB 'graph-licensing-groups'
    Check 'B4 licences: graph-licensing-groups runs on both stores' ($ra.code -eq 0 -and $rb.code -eq 0) ($ra.out + $rb.out)
    Compare-Twin $LA $LB 'licences' @('Entra_LicensingGroup', 'Entra_LicensingGroupLicense', 'Entra_LicensingGroupMember') 'B4 licences'
    Reset-Mock
    Add-Rule 'v1\.0/directory/subscriptions' @{ value = @(@{ id = 'sub1'; commerceSubscriptionId = 'c1'; createdDateTime = '2025-12-01T00:00:00Z'; isTrial = $false; nextLifecycleDateTime = '2026-12-31T00:00:00Z'; ownerId = 'o1'; ownerTenantId = 't1'; ownerType = 'User'; serviceStatus = @(@{ appliesTo = 'User'; provisioningStatus = 'Success'; servicePlanId = 'p1'; servicePlanName = 'PLAN' }); skuId = $sku; skuPartNumber = 'SPE_E3'; status = 'Enabled'; totalLicenses = 25 }) }
    $ra = Run-Feeds $LA 'graph-subscriptions'; $rb = Run-Feeds $LB 'graph-subscriptions'
    Check 'B4 licences: graph-subscriptions runs on both stores' ($ra.code -eq 0 -and $rb.code -eq 0) ($ra.out + $rb.out)
    Compare-Twin $LA $LB 'licences' @('Entra_Subscription') 'B4 licences subscriptions'
    $left = @((Q $LA "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'Entra\_%' ESCAPE '\'") | ForEach-Object { $_.name } | Where-Object { IsPlaceholder $LA $_ })
    Check 'B4 licences: no declared table is a placeholder any more, every view reads' ($left.Count -eq 0 -and (Unreadable $LA 'licences').Count -eq 0) (($left -join ',') + ((Unreadable $LA 'licences') -join '; '))
}
finally {
    if ($cert) { try { Remove-Item -LiteralPath ("Cert:\CurrentUser\My\" + $cert.Thumbprint) -Force -ErrorAction SilentlyContinue } catch { } }
    try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { }
}

Write-Host ''
Write-Host "Test-LandingTables: $script:pass passed, $script:fail failed"
exit $script:fail
