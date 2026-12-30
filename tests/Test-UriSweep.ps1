<# Header-only collectors (a `uri:` line, no code): Read-MggCollectorFile and Invoke-MggUriSweep.
   Offline: Get-MggAll and Invoke-MggApi are faked by global functions. Plain pwsh, exit code = failures. #>
Set-StrictMode -Off
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force
$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS $Name" } else { $script:fail++; Write-Host "FAIL $Name $Detail" }
}
$work = Join-Path ([IO.Path]::GetTempPath()) ("mgg-uri-" + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $work
function New-File([string]$Name, [string]$Text) { $p = Join-Path $work "$Name.ps1"; [IO.File]::WriteAllText($p, $Text); $p }
function Throws([scriptblock]$B, [string]$Like) { try { & $B; $false } catch { $_.Exception.Message -like $Like } }

$global:UriT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Pages = @(); Raw = $null }
function global:Get-MggAll { param($Connector, $Uri, $SiteUrl, [scriptblock]$OnPage)
    $global:UriT.Calls.Add(@{ fn = 'all'; connector = $Connector; uri = $Uri })
    $n = 0; foreach ($p in $global:UriT.Pages) { $null = & $OnPage $p; $n += @($p).Count }; $n }
function global:Invoke-MggApi { param($Connector, $Uri)
    $global:UriT.Calls.Add(@{ fn = 'api'; connector = $Connector; uri = $Uri })
    @{ Status = 200; Body = $null; Raw = $global:UriT.Raw; Headers = @{}; Url = $Uri } }

try {
    $head = "<#mgg`nname: demo-users`nshape: sweep`nconnector: graph`ncadenceMinutes: 1440`ntables: Demo_User`nuri: /users?`$select=id,displayName&`$filter=userType eq 'Guest'`n#>`n"
    $c = Read-MggCollectorFile -Path (New-File 'demo-users' $head)
    Check 'R1 a header-only file is a valid collector' ($c.Name -eq 'demo-users' -and $c.Shape -eq 'sweep' -and $c.Uri -eq "/users?`$select=id,displayName&`$filter=userType eq 'Guest'")

    $page1 = @(@{ id = 'u1'; displayName = 'A'; '@odata.type' = '#x'; 'manager@odata.context' = 'y'; 'sign-in' = 1; '9lives' = 2; nested = @{ a = 1 } }, 'not an object')
    $page2 = @(@{ id = 'u2' })
    $global:UriT.Pages = [object[]]@($null, $null); $global:UriT.Pages[0] = $page1; $global:UriT.Pages[1] = $page2
    $r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{ settings = @{} }
    $rows = $r.rows['Demo_User']
    Check 'S1 Done, one row per returned object over two pages' ($r.outcome -eq 'Done' -and $rows.Count -eq 2) "outcome=$($r.outcome) error=$($r.error) rows=$($rows.Count)"
    Check 'S1 the header uri is called on the header connector' ($global:UriT.Calls[0].uri -eq $c.Uri -and $global:UriT.Calls[0].connector -eq 'graph')
    Check 'S1 columns as returned; annotation keys left out; other names made valid' ($rows[0]['id'] -eq 'u1' -and $rows[0]['displayName'] -eq 'A' -and -not ($rows[0].Keys -match '@') -and $rows[0]['ODataType'] -eq '#x' -and $rows[0]['sign_in'] -eq 1 -and $rows[0]['P_9lives'] -eq 2 -and $rows[0]['nested'].a -eq 1) (($rows[0].Keys) -join ',')

    $global:UriT.Calls.Clear()
    $r = Invoke-MggCollectorItem -Collector $c -Item $null -Context @{ settings = @{ uri = '/users?$select=id,mail' } }
    Check 'S2 collectors.<name>.uri of the config replaces the header uri' ($r.outcome -eq 'Done' -and $global:UriT.Calls[0].uri -eq '/users?$select=id,mail')

    $csvHead = "<#mgg`nname: demo-report`nshape: sweep`nconnector: graph`ncadenceMinutes: 1440`ntables: Demo_Report`nuri: /reports/getDemo(period='D7')?`$format=text/csv`n#>`n"
    $c2 = Read-MggCollectorFile -Path (New-File 'demo-report' $csvHead)
    $global:UriT.Calls.Clear()
    $global:UriT.Raw = [char]0xFEFF + "Report Refresh Date,User Principal Name,Is Deleted`r`n2026-01-01,a@contoso.com,False`r`n2026-01-01,`"b, c@contoso.com`",True`r`n"
    $r = Invoke-MggCollectorItem -Collector $c2 -Item $null -Context @{ settings = @{} }
    $rows = $r.rows['Demo_Report']
    Check 'C1 a CSV answer: one row per line, columns from the header line' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and $global:UriT.Calls[0].fn -eq 'api' -and $rows[0]['Report_Refresh_Date'] -eq '2026-01-01' -and $rows[1]['User_Principal_Name'] -eq 'b, c@contoso.com') "outcome=$($r.outcome) error=$($r.error) keys=$(@($rows[0].Keys) -join ',')"
    $global:UriT.Raw = [Text.Encoding]::UTF8.GetBytes("A,B`n1,2`n")
    $r = Invoke-MggCollectorItem -Collector $c2 -Item $null -Context @{ settings = @{} }
    Check 'C2 a CSV answer that arrives as bytes' ($r.outcome -eq 'Done' -and $r.rows['Demo_Report'].Count -eq 1 -and $r.rows['Demo_Report'][0]['B'] -eq '2') "outcome=$($r.outcome) error=$($r.error)"
    $global:UriT.Raw = ''
    $r = Invoke-MggCollectorItem -Collector $c2 -Item $null -Context @{ settings = @{} }
    Check 'C3 an empty CSV answer: Done, no rows' ($r.outcome -eq 'Done' -and $r.rows['Demo_Report'].Count -eq 0)

    Check 'V1 uri together with code is refused' (Throws { Read-MggCollectorFile -Path (New-File 'demo-code' ($head.Replace('demo-users', 'demo-code') + "param(`$Item, `$Context)`n")) } '*has no code*')
    Check 'V2 uri on a visit collector without {key} is refused' (Throws { Read-MggCollectorFile -Path (New-File 'demo-visit' ($head.Replace('demo-users', 'demo-visit').Replace('shape: sweep', "shape: visit`nkeys: SELECT Id AS ItemKey FROM X"))) } '*must contain {key}*')
    Check 'V2 {key} in the uri of a sweep is refused' (Throws { Read-MggCollectorFile -Path (New-File 'demo-sk' ($head.Replace('demo-users', 'demo-sk').Replace('/users?', '/users/{key}?'))) } '*visit collectors*')

    $dayHead = "<#mgg`nname: demo-daily`nshape: visit`nconnector: graph`ncadenceMinutes: 525600`ntables: Demo_Daily`nkeys: WITH RECURSIVE d(x) AS (SELECT date('now', '-7 day') UNION ALL SELECT date(x, '+1 day') FROM d WHERE x < date('now', '-2 day')) SELECT x AS ItemKey FROM d`nuri: /reports/getDemo(date={key})?`$format=text/csv`n#>`n"
    $c3 = Read-MggCollectorFile -Path (New-File 'demo-daily' $dayHead)
    Check 'D1 a header-only visit collector: keys may be a WITH query, the uri carries {key}' ($c3.Shape -eq 'visit' -and $c3.Keys -like 'WITH RECURSIVE*' -and $c3.Uri -like '*{key}*')
    $global:UriT.Calls.Clear(); $global:UriT.Raw = "Report Date,Users`n2026-01-05,7`n"
    $r = Invoke-MggCollectorItem -Collector $c3 -Item @{ key = '2026-01-05'; attempt = 1 } -Context @{ settings = @{} }
    Check 'D2 one call per item, {key} replaced by the item key' ($r.outcome -eq 'Done' -and $global:UriT.Calls.Count -eq 1 -and $global:UriT.Calls[0].uri -eq "/reports/getDemo(date=2026-01-05)?`$format=text/csv" -and $r.rows['Demo_Daily'][0]['Users'] -eq '7') "outcome=$($r.outcome) error=$($r.error) uri=$($global:UriT.Calls[0].uri)"
    $global:UriT.Calls.Clear()
    $r = Invoke-MggCollectorItem -Collector (Read-MggCollectorFile -Path (New-File 'demo-esc' ($dayHead.Replace('demo-daily', 'demo-esc').Replace('getDemo(date={key})', 'items/{key}')))) -Item @{ key = "a b/c'd"; attempt = 1 } -Context @{ settings = @{} }
    Check 'D3 the key is escaped in the address' ($global:UriT.Calls[0].uri -like "/reports/items/a%20b%2Fc%27d?*") $global:UriT.Calls[0].uri
    Check 'V3 uri with two tables is refused' (Throws { Read-MggCollectorFile -Path (New-File 'demo-two' ($head.Replace('demo-users', 'demo-two').Replace('tables: Demo_User', 'tables: A, B'))) } '*one table*')
    Check 'V4 a file with neither uri nor code is refused' (Throws { Read-MggCollectorFile -Path (New-File 'demo-none' ($head.Replace('demo-users', 'demo-none') -replace 'uri: [^\n]*\n', '')) } '*param(*')
    # ---- the shipped Graph usage report feeds: header, address and the real report columns (invented rows)
    $siteCsvCols = 'Report Refresh Date,Site Id,Site URL,Owner Display Name,Is Deleted,Last Activity Date,File Count,Active File Count,Page View Count,Visited Page Count,Storage Used (Byte),Storage Allocated (Byte),Root Web Template,Owner Principal Name,Report Period'
    $teamsCsvCols = 'Report Refresh Date,Team Name,Team Id,Team Type,Last Activity Date,Report Period,Active Users,Active Channels,Guests,Reactions,Meetings Organized,Post Messages,Reply Messages,Channel Messages,Urgent Messages,Mentions,Active Shared Channels,Active External Users'
    $cs = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-report-sharepoint-site-usage.ps1')
    Check 'U1 graph-report-sharepoint-site-usage: sweep on graph, daily, one table, the v1.0 report address as CSV, Reports.Read.All' ($cs.Shape -eq 'sweep' -and $cs.Connector -eq 'graph' -and $cs.CadenceMinutes -eq 1440 -and @($cs.Tables) -join ',' -eq 'Report_SharePointSiteUsageDetail' -and $cs.Uri -eq "/reports/getSharePointSiteUsageDetail(period='D180')?`$format=text/csv" -and $cs.Permissions -like '*Reports.Read.All (application)*') "uri=$($cs.Uri)"
    $global:UriT.Calls.Clear()
    $global:UriT.Raw = [char]0xFEFF + $siteCsvCols + "`r`n2026-01-03,00000000-0000-0000-0000-00000000aaaa,https://contoso.example/sites/alpha,Alex Example,False,2026-01-02,120,15,40,9,4294967296,26843545600,Group,alex@contoso.example,180`r`n2026-01-03,00000000-0000-0000-0000-00000000bbbb,,,True,,0,0,0,0,0,0,STS,,180`r`n"
    $r = Invoke-MggCollectorItem -Collector $cs -Item $null -Context @{ settings = @{} }
    $rows = $r.rows['Report_SharePointSiteUsageDetail']
    $needed = 'Report_Refresh_Date', 'Site_Id', 'Site_URL', 'Owner_Display_Name', 'Owner_Principal_Name', 'Is_Deleted', 'Last_Activity_Date', 'File_Count', 'Active_File_Count', 'Page_View_Count', 'Visited_Page_Count', 'Storage_Used__Byte_', 'Storage_Allocated__Byte_', 'Root_Web_Template'
    $miss = @($needed | Where-Object { -not $rows[0].Contains($_) })
    Check 'U2 site usage: two rows, every column of reports\sites\landing-tables.txt is landed, plus Report_Period' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and $miss.Count -eq 0 -and $rows[0]['Report_Period'] -eq '180' -and $rows[0]['Storage_Used__Byte_'] -eq '4294967296' -and $global:UriT.Calls[0].uri -eq $cs.Uri) "outcome=$($r.outcome) error=$($r.error) missing=$($miss -join ',')"
    Check 'U3 site usage: a concealed or empty site URL, owner and date stay empty text; the id stays' ($rows[1]['Site_URL'] -eq '' -and $rows[1]['Owner_Principal_Name'] -eq '' -and $rows[1]['Last_Activity_Date'] -eq '' -and $rows[1]['Is_Deleted'] -eq 'True' -and $rows[1]['Site_Id'] -like '*bbbb')
    $landing = (Get-Content -Raw -LiteralPath (Join-Path $root 'reports\sites\landing-tables.txt')) -split "`r?`n" | Where-Object { $_ -like 'Report_SharePointSiteUsageDetail:*' }
    $listed = @((($landing -replace '\s+#.*$', '') -replace '^[^:]+:\s*', '') -split ',\s*')
    Check 'U4 site usage: the 14 columns landing-tables.txt lists are all in the report' (@($listed | Where-Object { -not $rows[0].Contains($_) }).Count -eq 0 -and $listed.Count -eq 14) ($listed -join ',')

    $ct = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-report-teams-team-activity.ps1')
    Check 'U5 graph-report-teams-team-activity: sweep on graph, daily, one table, the v1.0 report address as CSV, Reports.Read.All' ($ct.Shape -eq 'sweep' -and $ct.Connector -eq 'graph' -and $ct.CadenceMinutes -eq 1440 -and @($ct.Tables) -join ',' -eq 'Report_TeamsTeamActivityDetail' -and $ct.Uri -eq "/reports/getTeamsTeamActivityDetail(period='D180')?`$format=text/csv" -and $ct.Permissions -like '*Reports.Read.All (application)*') "uri=$($ct.Uri)"
    $global:UriT.Calls.Clear()
    $global:UriT.Raw = [char]0xFEFF + $teamsCsvCols + "`r`nB2026-01-03,x,y`r`n"
    $global:UriT.Raw = [char]0xFEFF + $teamsCsvCols + "`r`n2026-01-03,Team Alpha,00000000-0000-0000-0000-00000000cccc,Public,2026-01-02,180,12,3,1,40,5,20,30,50,2,6,0,0`r`n2026-01-03,,00000000-0000-0000-0000-00000000dddd,Private,,180,0,0,0,0,0,0,0,0,0,0,0,0`r`n"
    $r = Invoke-MggCollectorItem -Collector $ct -Item $null -Context @{ settings = @{} }
    $rows = $r.rows['Report_TeamsTeamActivityDetail']
    $expect = ($teamsCsvCols -split ',') | ForEach-Object { $_ -replace '[^A-Za-z0-9_]', '_' }
    $got = @($rows[0].Keys)
    Check 'U6 teams activity: two rows, all 18 documented columns landed raw under the header names' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and $got.Count -eq 18 -and (@($expect | Where-Object { $got -notcontains $_ }).Count -eq 0) -and $rows[0]['Team_Name'] -eq 'Team Alpha' -and $rows[0]['Channel_Messages'] -eq '50' -and $rows[0]['Reply_Messages'] -eq '30' -and $rows[0]['Meetings_Organized'] -eq '5') "outcome=$($r.outcome) error=$($r.error) keys=$($got -join ',')"
    Check 'U7 teams activity: a concealed (empty) team name keeps the team id' ($rows[1]['Team_Name'] -eq '' -and $rows[1]['Team_Id'] -like '*dddd')

    # ---- graph-subscriptions: header, address, permission, and every property of companySubscription landed (invented rows, fake transport)
    $cu = Read-MggCollectorFile -Path (Join-Path $root 'collectors\graph-subscriptions.ps1')
    Check 'W1 graph-subscriptions: sweep on graph, daily, one table, GET /directory/subscriptions (v1.0), Organization.Read.All or Directory.Read.All' ($cu.Shape -eq 'sweep' -and $cu.Connector -eq 'graph' -and $cu.CadenceMinutes -eq 1440 -and @($cu.Tables) -join ',' -eq 'Entra_Subscription' -and $cu.Uri -eq '/directory/subscriptions' -and [string]$cu.Permissions -match 'Organization\.Read\.All' -and [string]$cu.Permissions -notmatch 'ReadWrite')
    $global:UriT.Calls.Clear()
    $sub1 = @{ id = '860697e3-b0aa-4196-a6c6-7ec361ed58f7'; commerceSubscriptionId = 'f9c1ea2d-2c6e-4717-8c3b-7130812d70ba'; createdDateTime = '2023-01-01T00:00:00Z'; isTrial = $false; nextLifecycleDateTime = '2023-02-01T00:00:00Z'
               ownerId = 'fe04f19f-d924-42b7-9dee-edf4e3fab7f6'; ownerTenantId = '331af819-4e0b-49f7-a6bf-14e1165ad3a0'; ownerType = 'User'; skuId = '0816ccb9-3785-4d19-bf78-6c53e2106509'; skuPartNumber = 'MyPartNumber'; status = 'Enabled'; totalLicenses = 25
               serviceStatus = @(@{ appliesTo = 'User'; provisioningStatus = 'Success'; servicePlanId = '8b8269e5-f841-416c-ab3a-f5dfb9737986'; servicePlanName = 'MyPlanName' }) }
    $sub2 = @{ id = 'b1'; skuId = 's2'; skuPartNumber = 'Other'; status = 'Deleted'; isTrial = $true; totalLicenses = 3; nextLifecycleDateTime = $null }
    $global:UriT.Pages = [object[]]@($null); $global:UriT.Pages[0] = @($sub1, $sub2)
    $r = Invoke-MggCollectorItem -Collector $cu -Item $null -Context @{ settings = @{} }
    $rows = $r.rows['Entra_Subscription']
    $props = 'id', 'commerceSubscriptionId', 'createdDateTime', 'isTrial', 'nextLifecycleDateTime', 'ownerId', 'ownerTenantId', 'ownerType', 'serviceStatus', 'skuId', 'skuPartNumber', 'status', 'totalLicenses'
    Check 'W2 graph-subscriptions: two rows, every property of the resource landed under its own name (serviceStatus kept nested: the sink writes it as JSON), the address called on the header connector' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and @($props | Where-Object { -not $rows[0].Contains($_) }).Count -eq 0 -and $rows[0]['status'] -eq 'Enabled' -and $rows[0]['totalLicenses'] -eq 25 -and $null -ne $rows[0]["serviceStatus"] -and $global:UriT.Calls[0].uri -eq '/directory/subscriptions' -and $global:UriT.Calls[0].connector -eq 'graph') "outcome=$($r.outcome) error=$($r.error) rows=$($rows.Count)"
    $landing = (Get-Content -Raw -LiteralPath (Join-Path $root 'reports\licences\landing-tables.txt')) -split "`r?`n" | Where-Object { $_ -like 'Entra_Subscription:*' }
    $listed = @((($landing -replace '\s+#.*$', '') -replace '^[^:]+:\s*', '') -split ',\s*')
    Check 'W3 graph-subscriptions: the columns reports\licences\landing-tables.txt lists are exactly the 13 properties of the resource' ((@($listed | Sort-Object) -join ',') -eq (@($props | Sort-Object) -join ',') -and $listed.Count -eq 13)
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item function:global:Get-MggAll, function:global:Invoke-MggApi -ErrorAction SilentlyContinue
}
Write-Host "PASS $($script:pass) / FAIL $($script:fail)"
exit $script:fail
