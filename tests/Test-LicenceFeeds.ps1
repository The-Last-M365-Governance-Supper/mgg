# Test-LicenceFeeds.ps1 - the feeds that support licence capacity and step-down views:
#   graph-report-m365-app-user-detail, graph-report-onedrive-usage-account, graph-report-sharepoint-activity-user (CSV usage reports),
#   graph-user-employment-dates (optional, off by default) and graph-directory-audit-licences (directory audit entries of licence and licensing-group changes).
# Run through Invoke-MggCollectorItem with captured rows. No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced.
# All data is invented. Exit code = number of failures. Needs a certificate store for the fake sign-in (a throw-away self-signed certificate, removed at the end).
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$cert = $null

# ------------------------------------------------------------ scripted answers
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }
function global:Get-MggTestAnswer([string]$Uri, [string]$Method) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method })
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = @{} }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null) { @{ Status = $Status; Body = $Body } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }

$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
Import-Module $httpModule -Force -DisableNameChecking
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method)
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}

$names = 'graph-report-m365-app-user-detail', 'graph-report-onedrive-usage-account', 'graph-report-sharepoint-activity-user', 'graph-user-employment-dates', 'graph-directory-audit-licences'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }

function Run-Collector([string]$Name, [scriptblock]$Rules, [hashtable]$Settings = @{}, $State = $null) {
    Reset-Mock
    & $Rules
    $ctx = @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings }
    if ($null -ne $State) { $ctx['state'] = $State }
    Invoke-MggCollectorItem -Collector $collectors[$Name] -Item $null -Context $ctx
}
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }
function Get-AllText($r) { ($r.rows.Keys | ForEach-Object { @($r.rows[$_]) | ConvertTo-Json -Depth 10 -Compress }) -join "`n" }

try {
$cert = New-SelfSignedCertificate -Subject 'CN=mgg-licfeeds-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
$one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
Initialize-MggHttp -Config @{
    tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
    auth = @{ tenantId = $tenant.id; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
    connectors = @{ graph = $one }
}
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
Check 'H1 the five feeds are accepted by Read-MggCollectorFile' ($collectors.Count -eq 5)
$hdrText = @{}; foreach ($n in $names) { $hdrText[$n] = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1")) }
Check 'H2 every feed header declares at most 3 indexes per table' (@($names | Where-Object { $m = [regex]::Match($hdrText[$_], '(?m)^indexes:\s*(.+)$'); $m.Success -and @(($m.Groups[1].Value -split '\),\s*') | ForEach-Object { ($_ -split '\(')[0].Trim() } | Group-Object | Where-Object { $_.Count -gt 3 }).Count -gt 0 }).Count -eq 0)

# ------------------------------------------------------------ M: graph-report-m365-app-user-detail
$m = $collectors['graph-report-m365-app-user-detail']
Check 'M1 header-only sweep, v1.0 report address D180 as CSV, table Report_M365AppUserDetail, Reports.Read.All' ($m.Shape -eq 'sweep' -and $m.Uri -eq "/reports/getM365AppUserDetail(period='D180')?`$format=text/csv" -and ($m.Tables -join ',') -eq 'Report_M365AppUserDetail' -and $m.Permissions -match 'Reports\.Read\.All \(application\)' -and ($m.Require -join ',') -eq 'User_Principal_Name')
$apps = 'Outlook', 'Word', 'Excel', 'PowerPoint', 'OneNote', 'Teams'; $plats = 'Windows', 'Mac', 'Mobile', 'Web'
$mCols = @('Report Refresh Date', 'User Principal Name', 'Last Activation Date', 'Last Activity Date', 'Report Period', 'Windows', 'Mac', 'Mobile', 'Web') + $apps + @(foreach ($p in $plats) { foreach ($a in $apps) { "$a ($p)" } })
$mHead = $mCols -join ','
Check 'M1 the documented header has 39 columns' ($mCols.Count -eq 39)
function New-M365Line([string]$Upn, [string]$Activity) { $flags = @(1..30 | ForEach-Object { 'No' }); $flags[0] = 'Yes'; (@('2026-12-23', $Upn, '2025-05-22', $Activity, '180', 'Yes', 'No', 'Yes', 'No') + $flags[0..5] + $flags[6..29]) -join ',' }
$r = Run-Collector 'graph-report-m365-app-user-detail' { Add-Rule 'getM365AppUserDetail' (Ans 200 ($mHead + "`r`n")) }
Check 'M2 no users: header only is Done with no rows' ($r.outcome -eq 'Done' -and @($r.rows['Report_M365AppUserDetail']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-report-m365-app-user-detail' { Add-Rule 'getM365AppUserDetail' (Ans 200 ($mHead + "`r`n" + (New-M365Line 'ada@contoso.com' '2026-12-22') + "`r`n")) }
$rows = $r.rows['Report_M365AppUserDetail']
$expect = $mCols | ForEach-Object { $_ -replace '[^A-Za-z0-9_]', '_' }
Check 'M3 one user: Done, all 39 documented columns land under their header names (flags per app and per platform, refresh date, period)' ($r.outcome -eq 'Done' -and $rows.Count -eq 1 -and @($rows[0].Keys).Count -eq 39 -and @($expect | Where-Object { @($rows[0].Keys) -notcontains $_ }).Count -eq 0) (Info $r)
Check 'M3 values as delivered: dates are the report text, flags are the report text, nothing computed' ($rows[0]['Report_Refresh_Date'] -eq '2026-12-23' -and $rows[0]['Last_Activity_Date'] -eq '2026-12-22' -and $rows[0]['Last_Activation_Date'] -eq '2025-05-22' -and $rows[0]['Report_Period'] -eq '180' -and $rows[0]['Windows'] -eq 'Yes' -and $rows[0]['Mac'] -eq 'No' -and $rows[0]['Outlook'] -eq 'Yes' -and $rows[0]['Outlook__Windows_'] -eq 'No' -and $rows[0]['User_Principal_Name'] -eq 'ada@contoso.com')
$r = Run-Collector 'graph-report-m365-app-user-detail' { Add-Rule 'getM365AppUserDetail' (Ans 200 ($mHead + "`r`n" + (New-M365Line 'a@contoso.com' '2026-12-01') + "`r`n" + (New-M365Line 'b@contoso.com' '') + "`r`n" + (New-M365Line 'c@contoso.com' '2026-11-30') + "`r`n")) }
Check 'M4 three users: three rows, an empty last activity date stays empty text' ($r.outcome -eq 'Done' -and $r.rows['Report_M365AppUserDetail'].Count -eq 3 -and $r.rows['Report_M365AppUserDetail'][1]['Last_Activity_Date'] -eq '') (Info $r)
$r = Run-Collector 'graph-report-m365-app-user-detail' { Add-Rule 'getM365AppUserDetail' (Ans 200 ($mHead + "`r`n" + (New-M365Line '' '2026-12-01') + "`r`n")) }
Check 'M5 a row without a user principal name fails the load and names the key field, nothing is kept' ($r.outcome -eq 'Error' -and $r.error -match "key field 'User_Principal_Name'" -and @($r.rows['Report_M365AppUserDetail']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-report-m365-app-user-detail' { Add-Rule 'getM365AppUserDetail' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'M6 refusal (403): Error for this feed, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Report_M365AppUserDetail']).Count -eq 0) (Info $r)
Check 'M6 only GET, one call' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0 -and $global:MggT.Calls.Count -eq 1)

# ------------------------------------------------------------ O: graph-report-onedrive-usage-account
$o = $collectors['graph-report-onedrive-usage-account']
Check 'O1 header-only sweep, v1.0 report address D180 as CSV, table Report_OneDriveUsageAccountDetail, Reports.Read.All, key Site_URL' ($o.Shape -eq 'sweep' -and $o.Uri -eq "/reports/getOneDriveUsageAccountDetail(period='D180')?`$format=text/csv" -and ($o.Tables -join ',') -eq 'Report_OneDriveUsageAccountDetail' -and $o.Permissions -match 'Reports\.Read\.All \(application\)' -and ($o.Require -join ',') -eq 'Site_URL')
$oHead = 'Report Refresh Date,Site URL,Owner Display Name,Is Deleted,Last Activity Date,File Count,Active File Count,Storage Used (Byte),Storage Allocated (Byte),Owner Principal Name,Report Period'
$r = Run-Collector 'graph-report-onedrive-usage-account' { Add-Rule 'getOneDriveUsageAccountDetail' (Ans 200 ($oHead + "`r`n")) }
Check 'O2 no accounts: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Report_OneDriveUsageAccountDetail']).Count -eq 0) (Info $r)
$o1 = '2026-12-23,https://contoso-my.sharepoint.com/personal/ada_contoso_com,Ada Example,False,2026-12-20,120,15,5368709120,1099511627776,ada@contoso.com,180'
$o2 = '2026-12-23,https://contoso-my.sharepoint.com/personal/bob_contoso_com,Bob Example,True,,0,0,0,1099511627776,bob@contoso.com,180'
$o3 = '2026-12-23,https://contoso-my.sharepoint.com/personal/cy_contoso_com,Cy Example,False,2026-12-01,7,1,1024,1099511627776,cy@contoso.com,180'
$r = Run-Collector 'graph-report-onedrive-usage-account' { Add-Rule 'getOneDriveUsageAccountDetail' (Ans 200 ($oHead + "`r`n" + $o1 + "`r`n")) }
$rows = $r.rows['Report_OneDriveUsageAccountDetail']
Check 'O3 one account: all 11 documented columns land; storage and counts are the report text' ($r.outcome -eq 'Done' -and $rows.Count -eq 1 -and @($rows[0].Keys).Count -eq 11 -and $rows[0]['Storage_Used__Byte_'] -eq '5368709120' -and $rows[0]['Storage_Allocated__Byte_'] -eq '1099511627776' -and $rows[0]['Owner_Principal_Name'] -eq 'ada@contoso.com' -and $rows[0]['Report_Refresh_Date'] -eq '2026-12-23' -and $rows[0]['Report_Period'] -eq '180' -and $rows[0]['Is_Deleted'] -eq 'False') (Info $r)
$r = Run-Collector 'graph-report-onedrive-usage-account' { Add-Rule 'getOneDriveUsageAccountDetail' (Ans 200 ($oHead + "`r`n" + $o1 + "`r`n" + $o2 + "`r`n" + $o3 + "`r`n")) }
Check 'O4 three accounts: three rows, a deleted account and an empty last activity date are kept as delivered' ($r.outcome -eq 'Done' -and $r.rows['Report_OneDriveUsageAccountDetail'].Count -eq 3 -and $r.rows['Report_OneDriveUsageAccountDetail'][1]['Is_Deleted'] -eq 'True' -and $r.rows['Report_OneDriveUsageAccountDetail'][1]['Last_Activity_Date'] -eq '') (Info $r)
$r = Run-Collector 'graph-report-onedrive-usage-account' { Add-Rule 'getOneDriveUsageAccountDetail' (Ans 200 ($oHead + "`r`n" + ($o1 -replace 'https://[^,]+', '') + "`r`n")) }
Check 'O5 a row without a site URL fails the load and names the key field' ($r.outcome -eq 'Error' -and $r.error -match "key field 'Site_URL'") (Info $r)
$r = Run-Collector 'graph-report-onedrive-usage-account' { Add-Rule 'getOneDriveUsageAccountDetail' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'O6 refusal (403): Error for this feed, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Report_OneDriveUsageAccountDetail']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ S: graph-report-sharepoint-activity-user
$sa = $collectors['graph-report-sharepoint-activity-user']
Check 'S1 header-only sweep, v1.0 report address D180 as CSV, table Report_SharePointActivityUserDetail, Reports.Read.All, key User_Principal_Name' ($sa.Shape -eq 'sweep' -and $sa.Uri -eq "/reports/getSharePointActivityUserDetail(period='D180')?`$format=text/csv" -and ($sa.Tables -join ',') -eq 'Report_SharePointActivityUserDetail' -and $sa.Permissions -match 'Reports\.Read\.All \(application\)' -and ($sa.Require -join ',') -eq 'User_Principal_Name')
$sHead = 'Report Refresh Date,User Principal Name,Is Deleted,Deleted Date,Last Activity Date,Viewed Or Edited File Count,Synced File Count,Shared Internally File Count,Shared Externally File Count,Visited Page Count,Assigned Products,Report Period'
$r = Run-Collector 'graph-report-sharepoint-activity-user' { Add-Rule 'getSharePointActivityUserDetail' (Ans 200 ($sHead + "`r`n")) }
Check 'S2 no users: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Report_SharePointActivityUserDetail']).Count -eq 0) (Info $r)
$s1 = '2026-12-23,ada@contoso.com,False,,2026-12-20,14,3,2,1,9,MICROSOFT 365 E3,180'
$s2 = '2026-12-23,bob@contoso.com,True,2026-11-01,,0,0,0,0,0,,180'
$s3 = '2026-12-23,cy@contoso.com,False,,2026-12-02,1,0,0,0,2,OFFICE 365 E1,180'
$r = Run-Collector 'graph-report-sharepoint-activity-user' { Add-Rule 'getSharePointActivityUserDetail' (Ans 200 ($sHead + "`r`n" + $s1 + "`r`n")) }
$rows = $r.rows['Report_SharePointActivityUserDetail']
Check 'S3 one user: all 12 documented columns land as delivered' ($r.outcome -eq 'Done' -and $rows.Count -eq 1 -and @($rows[0].Keys).Count -eq 12 -and $rows[0]['Viewed_Or_Edited_File_Count'] -eq '14' -and $rows[0]['Shared_Externally_File_Count'] -eq '1' -and $rows[0]['Visited_Page_Count'] -eq '9' -and $rows[0]['Assigned_Products'] -eq 'MICROSOFT 365 E3' -and $rows[0]['Report_Refresh_Date'] -eq '2026-12-23' -and $rows[0]['Report_Period'] -eq '180') (Info $r)
$r = Run-Collector 'graph-report-sharepoint-activity-user' { Add-Rule 'getSharePointActivityUserDetail' (Ans 200 ($sHead + "`r`n" + $s1 + "`r`n" + $s2 + "`r`n" + $s3 + "`r`n")) }
Check 'S4 three users: three rows, a deleted user keeps its deleted date and an empty last activity date' ($r.outcome -eq 'Done' -and $r.rows['Report_SharePointActivityUserDetail'].Count -eq 3 -and $r.rows['Report_SharePointActivityUserDetail'][1]['Deleted_Date'] -eq '2026-11-01' -and $r.rows['Report_SharePointActivityUserDetail'][1]['Last_Activity_Date'] -eq '') (Info $r)
$r = Run-Collector 'graph-report-sharepoint-activity-user' { Add-Rule 'getSharePointActivityUserDetail' (Ans 200 ($sHead + "`r`n" + ($s1 -replace 'ada@contoso.com', '') + "`r`n")) }
Check 'S5 a row without a user principal name fails the load and names the key field' ($r.outcome -eq 'Error' -and $r.error -match "key field 'User_Principal_Name'") (Info $r)
$r = Run-Collector 'graph-report-sharepoint-activity-user' { Add-Rule 'getSharePointActivityUserDetail' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'S6 refusal (403): Error for this feed, no rows' ($r.outcome -eq 'Error' -and @($r.rows['Report_SharePointActivityUserDetail']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ E: graph-user-employment-dates
$e = $collectors['graph-user-employment-dates']
Check 'E1 sweep on graph, table Entra_UserEmployment, User.Read.All and User-LifeCycleInfo.Read.All' ($e.Shape -eq 'sweep' -and ($e.Tables -join ',') -eq 'Entra_UserEmployment' -and $e.Permissions -match 'User\.Read\.All' -and $e.Permissions -match 'User-LifeCycleInfo\.Read\.All')
$r = Run-Collector 'graph-user-employment-dates' { Add-Rule 'users' (Ans 200 @{ value = @(@{ id = 'u1' }) }) }
Check 'E2 off by default: no call, no row, Done, and a note says why' ($r.outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 0 -and @($r.rows['Entra_UserEmployment']).Count -eq 0 -and @($r.notes).Count -eq 1 -and $r.notes[0].message -match 'switched off') (Info $r)
$r = Run-Collector 'graph-user-employment-dates' { Add-Rule 'users' (Ans 200 @{ value = @() }) } @{ enabled = $true }
Check 'E3 on, no users: Done with no rows' ($r.outcome -eq 'Done' -and @($r.rows['Entra_UserEmployment']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-user-employment-dates' { Add-Rule 'users' (Ans 200 @{ value = @(@{ id = 'u1'; employeeHireDate = '2020-01-01T00:00:00Z'; employeeLeaveDateTime = '2027-03-31T00:00:00Z' }) }) } @{ enabled = $true }
$rows = $r.rows['Entra_UserEmployment']
Check 'E4 one user: only the id and the two dates, as delivered (no conversion), nothing else' ($r.outcome -eq 'Done' -and $rows.Count -eq 1 -and @($rows[0].Keys).Count -eq 3 -and $rows[0]['UserId'] -eq 'u1' -and $rows[0]['EmployeeHireDate'] -eq '2020-01-01T00:00:00Z' -and $rows[0]['EmployeeLeaveDateTime'] -eq '2027-03-31T00:00:00Z') (Info $r)
Check 'E4 the call selects exactly id, employeeHireDate, employeeLeaveDateTime' ((Calls 'select=id,employeeHireDate,employeeLeaveDateTime').Count -eq 1)
$r = Run-Collector 'graph-user-employment-dates' {
    Add-Rule 'page=2' (Ans 200 @{ value = @(@{ id = 'u3'; employeeHireDate = '2022-02-02T00:00:00Z' }) })
    Add-Rule 'users' (Ans 200 @{ value = @(@{ id = 'u1'; employeeHireDate = '2020-01-01T00:00:00Z' }, @{ id = 'u2'; employeeLeaveDateTime = $null; employeeHireDate = $null }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/users?page=2' })
} @{ enabled = $true }
$rows = $r.rows['Entra_UserEmployment']
Check 'E5 three users over two pages: three rows, a missing date is an empty column' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $null -eq $rows[1]['EmployeeHireDate'] -and $null -eq $rows[2]['EmployeeLeaveDateTime'] -and $rows[2]['EmployeeHireDate'] -eq '2022-02-02T00:00:00Z') (Info $r)
$r = Run-Collector 'graph-user-employment-dates' { Add-Rule 'users' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) } @{ enabled = $true }
Check 'E6 refusal (403, for example no User-LifeCycleInfo.Read.All): this feed fails clearly, the message names the permission, no rows' ($r.outcome -eq 'Fail' -and $r.error -match 'User-LifeCycleInfo\.Read\.All' -and @($r.rows['Entra_UserEmployment']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-user-employment-dates' { Add-Rule 'users' (Ans 200 @{ value = @(@{ employeeHireDate = '2020-01-01T00:00:00Z' }) }) } @{ enabled = $true }
Check 'E7 a user without an id fails the load (key required)' ($r.outcome -eq 'Error' -and $r.error -match "key field 'UserId'") (Info $r)
Check 'E7 only GET' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0)

# ------------------------------------------------------------ A: graph-directory-audit-licences
$a = $collectors['graph-directory-audit-licences']
Check 'A1 delta feed on graph, five tables, identity for every table, AuditLog.Read.All and Group.Read.All' ($a.Shape -eq 'delta' -and $a.Tables.Count -eq 5 -and $a.Identity -and $a.Permissions -match 'AuditLog\.Read\.All' -and $a.Permissions -match 'Group\.Read\.All')
$gLic = 'aaaaaaaa-1111-0000-0000-000000000001'; $gPlain = 'aaaaaaaa-1111-0000-0000-000000000002'
$perId = 'pppppppp-2222-0000-0000-000000000001'; $pUpn = 'pat.person@contoso.com'; $pName = 'Pat Person'; $pIp = '10.1.2.3'
$uId1 = 'uuuuuuuu-3333-0000-0000-000000000001'; $uId2 = 'uuuuuuuu-3333-0000-0000-000000000002'
$appId = 'cccccccc-4444-0000-0000-000000000001'
function New-Entry([string]$Id, [string]$Category, [string]$Activity, $User, $App, $Targets, [string]$When = '2026-12-24T09:15:30.1234567Z') {
    @{ id = $Id; category = $Category; activityDisplayName = $Activity; activityDateTime = $When; result = 'success'; resultReason = ''; operationType = 'Update'; loggedByService = 'Core Directory'
       initiatedBy = @{ user = $User; app = $App }; targetResources = @($Targets) }
}
$person = @{ id = $perId; displayName = $pName; userPrincipalName = $pUpn; ipAddress = $pIp; userType = 'Member'; homeTenantId = $null; homeTenantName = $null }
$tUser1 = @{ id = $uId1; displayName = $null; type = 'User'; userPrincipalName = 'ada@contoso.com'; modifiedProperties = @() }
$tGroup = @{ id = $gLic; displayName = 'LIC-E3'; type = 'Group'; groupType = 'azureAD'; modifiedProperties = @(@{ displayName = 'Action Client Name'; oldValue = $null; newValue = 'DirectorySync' }) }
$e1 = New-Entry 'e1-person-adds' 'GroupManagement' 'Add member to group' $person $null @($tUser1, $tGroup)
$e2 = New-Entry 'e2-app-adds' 'GroupManagement' 'Add member to group' $null @{ appId = $appId; displayName = 'Work Order Tool'; servicePrincipalId = 'ssssssss-5555-0000-0000-000000000001'; servicePrincipalName = 'WorkOrderTool' } @(@{ id = $uId2; type = 'User'; userPrincipalName = 'bob@contoso.com'; modifiedProperties = @() }, $tGroup)
$e3 = New-Entry 'e3-service-user-licence' 'UserManagement' 'Change user license' $null @{ appId = 'dddddddd-6666-0000-0000-000000000001'; displayName = 'Azure AD Group-Based Licensing'; servicePrincipalId = $null; servicePrincipalName = $null } @(@{ id = $uId1; type = 'User'; userPrincipalName = 'ada@contoso.com'
    modifiedProperties = @(@{ displayName = 'AssignedLicense'; oldValue = '[]'; newValue = '[SkuName=ENTERPRISEPACK]' }, @{ displayName = 'Included Updated Properties'; oldValue = $null; newValue = 'AssignedLicense' }) })
$e4 = New-Entry 'e4-group-licence' 'GroupManagement' 'Set group license' @{ id = 'pppppppp-2222-0000-0000-000000000009'; displayName = 'Quinn Person'; userPrincipalName = 'quinn@contoso.com'; ipAddress = '10.9.9.9' } $null @(@{ id = $gLic; displayName = 'LIC-E3'; type = 'Group'; groupType = 'azureAD'
    modifiedProperties = @(@{ displayName = 'AssignedLicense'; oldValue = '[]'; newValue = '[SkuName=ENTERPRISEPACK]' }) })
$e5 = New-Entry 'e5-plain-group' 'GroupManagement' 'Add member to group' $person $null @($tUser1, @{ id = $gPlain; displayName = 'Football club'; type = 'Group'; modifiedProperties = @() })
$e6 = New-Entry 'e6-update-group' 'GroupManagement' 'Update group' $person $null @($tGroup)
$e7 = New-Entry 'e7-rule' 'GroupManagement' 'Remove member from group' $null $null @($tUser1, $tGroup)
$groupsAnswer = @{ value = @(@{ id = $gLic; assignedLicenses = @(@{ skuId = 'bbbbbbbb-7777-0000-0000-000000000001' }) }, @{ id = $gPlain; assignedLicenses = @() }, @{ id = 'aaaaaaaa-1111-0000-0000-000000000003' }) }
function Add-AuditRules([switch]$Landing) {
    Add-Rule '/groups\?' (Ans 200 $groupsAnswer)
    if ($Landing) {
        Add-Rule 'Remove%20member%20from%20group' (Ans 200 @{ value = @($e7) })
        Add-Rule 'Add%20member%20to%20group' (Ans 200 @{ value = @($e1, $e2, $e5) })
        Add-Rule 'Change%20user%20license' (Ans 200 @{ value = @($e3) })
        Add-Rule 'Set%20group%20license' (Ans 200 @{ value = @($e4) })
    } else {
        Add-Rule 'directoryAudits\?page=2' (Ans 200 @{ value = @($e2, $e7) })
        Add-Rule "any%28t%3At%2Fid%20eq%20%27$gLic" (Ans 200 @{ value = @($e1, $e5, $e6); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?page=2' })
        Add-Rule 'Change%20user%20license' (Ans 200 @{ value = @($e3) })
        Add-Rule 'Set%20group%20license' (Ans 200 @{ value = @($e4) })
    }
}
$st = @{}
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{} $st
$au = @($r.rows['Entra_LicenceAudit']); $tg = @($r.rows['Entra_LicenceAuditTarget']); $pr = @($r.rows['Entra_LicenceAuditProperty']); $run = @($r.rows['Entra_LicenceAuditRun']); $dr = @($r.rows['Entra_LicenceAuditDropped'])
function Row($id) { $au | Where-Object { $_['Id'] -eq $id } | Select-Object -First 1 }
Check 'A2 first run: Done, five kept entries of seven seen over a paged group query, no unexpected call, the unlicensed group (no assignedLicenses) is not asked for' ($r.outcome -eq 'Done' -and $au.Count -eq 5 -and $global:MggT.Unexpected -eq 0 -and (Calls 'aaaaaaaa-1111-0000-0000-000000000002').Count -eq 0) (Info $r)
Check 'A2 calls: the group list, one per any-scope activity, and one per licensing group (two pages): the group list 1 + audit 4' ($global:MggT.Calls.Count -eq 5 -and (Calls 'directoryAudits').Count -eq 4) "calls=$($global:MggT.Calls.Count)"
Check 'A2 the group query asks the service for the licensing group only (targetResources/any on its id), with $select and activityDateTime ge' ((Calls "any%28t%3At%2Fid%20eq%20%27$gLic").Count -eq 1 -and (Calls "activityDateTime%20ge%20").Count -eq 3 -and (Calls 'select=id,activityDateTime,activityDisplayName,category,result,resultReason,operationType,loggedByService,initiatedBy,targetResources').Count -eq 3)
# who: person, application, licensing service, none
Check 'A3 person adds a member: InitiatorKind person, and the licensing group that let it pass' ((Row 'e1-person-adds')['InitiatorKind'] -eq 'person' -and (Row 'e1-person-adds')['LicensingGroupId'] -eq $gLic -and (Row 'e1-person-adds')['ActivityDisplayName'] -eq 'Add member to group' -and (Row 'e1-person-adds')['Category'] -eq 'GroupManagement')
$text = Get-AllText $r
Check 'A3 NO identifying value of the person lands in any column of any table: not the id, user principal name, display name or IP address' ($text -notmatch [regex]::Escape($perId) -and $text -notmatch [regex]::Escape($pUpn) -and $text -notmatch [regex]::Escape($pName) -and $text -notmatch [regex]::Escape($pIp) -and $text -notmatch 'quinn@contoso' -and $text -notmatch 'Quinn Person' -and $text -notmatch '10\.9\.9\.9')
Check 'A3 the person row has empty application columns' ($null -eq (Row 'e1-person-adds')['InitiatorAppId'] -and $null -eq (Row 'e1-person-adds')['InitiatorAppName'])
Check 'A4 application adds a member: kind application, its application id and name are landed' ((Row 'e2-app-adds')['InitiatorKind'] -eq 'application' -and (Row 'e2-app-adds')['InitiatorAppId'] -eq $appId -and (Row 'e2-app-adds')['InitiatorAppName'] -eq 'Work Order Tool' -and (Row 'e2-app-adds')['InitiatorServicePrincipalName'] -eq 'WorkOrderTool')
Check 'A5 licensing service changes the user licence as a consequence: kind licensingService, entry kept without a licensing group' ((Row 'e3-service-user-licence')['InitiatorKind'] -eq 'licensingService' -and (Row 'e3-service-user-licence')['ActivityDisplayName'] -eq 'Change user license' -and (Row 'e3-service-user-licence')['Category'] -eq 'UserManagement' -and $null -eq (Row 'e3-service-user-licence')['LicensingGroupId'])
Check 'A6 group licence changed: kept, kind person (nothing about the person landed), group target' ((Row 'e4-group-licence')['ActivityDisplayName'] -eq 'Set group license' -and (Row 'e4-group-licence')['InitiatorKind'] -eq 'person')
Check 'A7 membership by rule (no initiator at all): kind none' ((Row 'e7-rule')['InitiatorKind'] -eq 'none' -and (Row 'e7-rule')['ActivityDisplayName'] -eq 'Remove member from group')
# dropped
Check 'A8 the membership change on a group that assigns no licence (e5) and the Update group entry (e6) are never landed' ($null -eq (Row 'e5-plain-group') -and $null -eq (Row 'e6-update-group') -and $text -notmatch 'Football club')
$dmap = @{}; foreach ($d in $dr) { $dmap[$d['ActivityDisplayName']] = $d['DroppedCount'] }
Check 'A8 the drops are counted per activity: Add member to group 1, Update group 1, in Entra_LicenceAuditDropped; the run row says 7 seen, 5 kept, 2 dropped' ($dr.Count -eq 2 -and $dmap['Add member to group'] -eq 1 -and $dmap['Update group'] -eq 1 -and $run[0]['EntriesSeen'] -eq 7 -and $run[0]['EntriesKept'] -eq 5 -and $run[0]['EntriesDropped'] -eq 2) ($dr | ConvertTo-Json -Compress)
Check 'A8 an entry that two queries returned (e2, e7 on page 2 only here) lands once' (@($au | Where-Object { $_['Id'] -eq 'e2-app-adds' }).Count -eq 1)
# targets and properties
Check 'A9 targets as rows: id, type, user principal name of the target, group display name and type; numbered from 1' (@($tg | Where-Object { $_['EntryId'] -eq 'e1-person-adds' }).Count -eq 2 -and ($tg | Where-Object { $_['EntryId'] -eq 'e1-person-adds' -and $_['TargetNo'] -eq 1 })['TargetId'] -eq $uId1 -and ($tg | Where-Object { $_['EntryId'] -eq 'e1-person-adds' -and $_['TargetNo'] -eq 1 })['TargetUserPrincipalName'] -eq 'ada@contoso.com' -and ($tg | Where-Object { $_['EntryId'] -eq 'e1-person-adds' -and $_['TargetNo'] -eq 2 })['TargetDisplayName'] -eq 'LIC-E3' -and ($tg | Where-Object { $_['EntryId'] -eq 'e1-person-adds' -and $_['TargetNo'] -eq 2 })['TargetGroupType'] -eq 'azureAD')
$lp = @($pr | Where-Object { $_['EntryId'] -eq 'e3-service-user-licence' })
Check 'A9 modified properties as rows (name, old value, new value), numbered, text as delivered, null stays empty' ($lp.Count -eq 2 -and $lp[0]['PropertyName'] -eq 'AssignedLicense' -and $lp[0]['OldValue'] -eq '[]' -and $lp[0]['NewValue'] -eq '[SkuName=ENTERPRISEPACK]' -and $lp[0]['PropertyNo'] -eq 1 -and $lp[1]['PropertyNo'] -eq 2 -and $null -eq $lp[1]['OldValue'] -and $lp[0]['TargetId'] -eq $uId1)
Check 'A9 the activity time is the text the service gave (seven fractional digits, Z), no conversion' ((Row 'e1-person-adds')['ActivityDateTime'] -eq '2026-12-24T09:15:30.1234567Z')
# first run says so
Check 'A10 first run: Kind First, window one retention (30 days) back, the note in the log (WARN), HistoryNote on the entry rows and in the run row' ($run[0]['Kind'] -eq 'First' -and (Row 'e1-person-adds')['HistoryNote'] -match 'history before .* is not available' -and (Row 'e1-person-adds')['HistoryFromUtc'] -eq $run[0]['WindowFromUtc'] -and $run[0]['HistoryNote'] -match 'First collection' -and @($r.notes | Where-Object { $_.level -eq 'WARN' -and $_.message -match 'history before .* is not available' }).Count -eq 1 -and [datetime]::Parse($run[0]['WindowFromUtc'], [Globalization.CultureInfo]::InvariantCulture, 'AdjustToUniversal,AssumeUniversal') -lt [datetime]::UtcNow.AddDays(-29.9)) ($run[0] | ConvertTo-Json -Compress)
Check 'A10 the state holds the cursor, the history start and the note (saved by the engine when the load completes)' ($st['cursorUtc'] -eq $run[0]['RunUtc'] -and $st['historyFromUtc'] -eq $run[0]['WindowFromUtc'] -and $st['historyNote'])
Check 'A10 only GET' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0)
# continuation with overlap
$prev = [datetime]::UtcNow.AddHours(-26); $st2 = @{ cursorUtc = $prev.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"); historyFromUtc = '2026-11-25T00:00:00Z'; historyNote = 'First collection: x' }
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{} $st2
$run = @($r.rows['Entra_LicenceAuditRun'])[0]
$expFrom = $prev.AddHours(-24).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
Check 'A11 continuation: window starts at the last cursor minus the overlap (24 h), Kind Continuation, the history start and note are carried, only an INFO note' ($r.outcome -eq 'Done' -and $run['Kind'] -eq 'Continuation' -and $run['WindowFromUtc'] -eq $expFrom -and (@($r.rows['Entra_LicenceAudit'])[0]['HistoryFromUtc']) -eq '2026-11-25T00:00:00Z' -and @($r.notes | Where-Object { $_.level -eq 'WARN' }).Count -eq 0 -and (Calls ([regex]::Escape($expFrom.Replace(':', '%3A')))).Count -eq 3) "$($run | ConvertTo-Json -Compress)"
Check 'A11 the cursor moves to this run' ($st2['cursorUtc'] -eq $run['RunUtc'] -and $st2['cursorUtc'] -ne $prev.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"))
# gap longer than retention
$old = [datetime]::UtcNow.AddDays(-45).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"); $st3 = @{ cursorUtc = $old; historyFromUtc = '2026-10-01T00:00:00Z'; historyNote = 'old' }
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{} $st3
$run = @($r.rows['Entra_LicenceAuditRun'])[0]; $au3 = @($r.rows['Entra_LicenceAudit'])
Check 'A12 gap longer than the retention: Kind GapLongerThanRetention, the lost span is named (previous cursor to now minus 30 days), the window is the retention, WARN in the run log' ($run['Kind'] -eq 'GapLongerThanRetention' -and $run['LostFromUtc'] -eq $old -and $run['PreviousCursorUtc'] -eq $old -and $run['LostToUtc'] -eq $run['WindowFromUtc'] -and @($r.notes | Where-Object { $_.level -eq 'WARN' -and $_.message -match 'Gap longer than the retention' }).Count -eq 1) ($run | ConvertTo-Json -Compress)
Check 'A12 and in the landing: every entry row carries the new history start and a note about the gap' ($au3.Count -eq 5 -and @($au3 | Where-Object { $_['HistoryNote'] -match 'Gap longer than the retention' -and $_['HistoryFromUtc'] -eq $run['WindowFromUtc'] }).Count -eq 5 -and $st3['historyNote'] -match 'Gap longer')
# retentionDays setting
$st4 = @{ cursorUtc = [datetime]::UtcNow.AddDays(-10).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'") }
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{ retentionDays = 7 } $st4
Check 'A12 NC with retentionDays 7 (Entra ID Free) a 10 day old cursor is a gap' (@($r.rows['Entra_LicenceAuditRun'])[0]['Kind'] -eq 'GapLongerThanRetention')
# no entries
$st5 = @{}
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule '/groups\?' (Ans 200 @{ value = @() }); Add-Rule 'directoryAudits' (Ans 200 @{ value = @() }) } @{} $st5
Check 'A13 no groups and no entries: Done, no entry rows, one run row with 0 seen, the cursor still moves, no group query for audit' ($r.outcome -eq 'Done' -and @($r.rows['Entra_LicenceAudit']).Count -eq 0 -and @($r.rows['Entra_LicenceAuditRun']).Count -eq 1 -and @($r.rows['Entra_LicenceAuditRun'])[0]['EntriesSeen'] -eq 0 -and $st5['cursorUtc'] -and (Calls 'targetResources%2Fany|any%28').Count -eq 0) (Info $r)
# landing mode (targetFilter false): by activity name, licensing groups kept at landing
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules -Landing } @{ targetFilter = $false } @{}
$run = @($r.rows['Entra_LicenceAuditRun'])[0]; $dr = @($r.rows['Entra_LicenceAuditDropped']); $au4 = @($r.rows['Entra_LicenceAudit'])
Check 'A14 targetFilter false: the service is asked by activity name only (no targetResources filter), the licensing groups are kept at landing, the membership change of the unlicensed group is dropped and counted' ($r.outcome -eq 'Done' -and (Calls 'any%28').Count -eq 0 -and $run['TargetFilter'] -eq 'landing' -and (Calls 'directoryAudits').Count -eq 4 -and $au4.Count -eq 5 -and ($dr | Where-Object { $_['ActivityDisplayName'] -eq 'Add member to group' })['DroppedCount'] -eq 1) (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{ groupsPerCall = 2; groupIds = @($gLic, $gPlain) } @{}
Check 'A14 groupIds given: no group list is read; two groups in one call are joined with or' ((Calls '/groups\?').Count -eq 0 -and (Calls "%27%20or%20t%2Fid%20eq%20%27").Count -ge 1) (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{ groupIds = @('not-a-guid') } @{}
Check 'A14 a groupIds entry that is not a group id fails the load' ($r.outcome -eq 'Error' -and $r.error -match 'not a group id') (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule 'directoryAudits' (Ans 200 @{ value = @($e6) }) } @{ activities = @(@{ category = 'GroupManagement'; activity = 'Update group'; scope = 'any' }) } @{}
Check 'A15 the keep-list is a setting: with only Update group kept, no group list is read and only that activity is asked for' ($r.outcome -eq 'Done' -and (Calls '/groups\?').Count -eq 0 -and (Calls 'Update%20group').Count -eq 1 -and (Calls 'Change%20user').Count -eq 0) (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-AuditRules } @{ activities = @(@{ activity = 'Update group'; scope = 'everywhere' }) } @{}
Check 'A15 an unknown scope fails the load' ($r.outcome -eq 'Error' -and $r.error -match 'not any or licensingGroup') (Info $r)
# refusals
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule '/groups\?' (Ans 200 $groupsAnswer); Add-Rule 'directoryAudits' (Ans 403 @{ error = @{ code = 'Forbidden' } }) } @{} @{}
Check 'A16 refusal (403) on the audit log: this feed fails clearly, the message names AuditLog.Read.All, no rows' ($r.outcome -eq 'Fail' -and $r.error -match 'AuditLog\.Read\.All' -and @($r.rows['Entra_LicenceAudit']).Count -eq 0 -and @($r.rows['Entra_LicenceAuditRun']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule '/groups\?' (Ans 403 @{ error = @{ code = 'Forbidden' } }) } @{} @{}
Check 'A16 refusal (403) on the group list: fails clearly and names Group.Read.All and the setting groupIds' ($r.outcome -eq 'Fail' -and $r.error -match 'Group\.Read\.All' -and $r.error -match 'groupIds') (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule '/groups\?' (Ans 200 $groupsAnswer); Add-Rule "any%28" (Ans 400 @{ error = @{ code = 'BadRequest' } }); Add-Rule 'directoryAudits' (Ans 200 @{ value = @() }) } @{} @{}
Check 'A16 the tenant refuses the targetResources filter (400): fails clearly, the message names targetFilter' ($r.outcome -eq 'Fail' -and $r.error -match 'targetFilter') (Info $r)
$r = Run-Collector 'graph-directory-audit-licences' { Add-Rule '/groups\?' (Ans 200 $groupsAnswer); Add-Rule 'directoryAudits' (Ans 200 @{ value = @(@{ category = 'UserManagement'; activityDisplayName = 'Change user license' }) }) } @{} @{}
Check 'A17 an entry without an id fails the load (key required)' ($r.outcome -eq 'Error' -and $r.error -match "key field 'Id'") (Info $r)

# ------------------------------------------------------------ Z: the files
$writes = @(); $modules = @(); $bad = @(); $noVerify = @()
foreach ($n in $names) {
    $text = $hdrText[$n]
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
    if ($text -match '(?i)secret|password|\.onmicrosoft\.com') { $bad += $n }
    if ($text -notmatch 'VERIFY ON TENANT') { $noVerify += $n }
}
Check 'Z1 the feeds only read with GET: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 the feeds use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
Check 'Z2 every feed that has not met a tenant says VERIFY ON TENANT' ($noVerify.Count -eq 0) ($noVerify -join ' ')
Check 'Z3 no secret or tenant name in the feed files' ($bad.Count -eq 0) ($bad -join ' ')
Check 'Z4 the audit feed never reads or lands the person: no user id, UPN, display name or IP of the initiator is copied in the code' ((($hdrText['graph-directory-audit-licences'] -split "`r?`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n") -notmatch "\`$u\['(id|userPrincipalName|displayName|ipAddress)'\]|ipAddress|userAgent|additionalDetails")
} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
