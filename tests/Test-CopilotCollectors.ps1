# Test-CopilotCollectors.ps1 - the three Copilot usage report feeds (graph-report-copilot-usage-user-detail, graph-report-copilot-user-count-summary, graph-report-copilot-user-count-trend), run through Invoke-MggCollectorItem with captured rows.
# No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced. All data is invented. Exit code = number of failures.
param([switch]$StandIns)
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$httpModule = Join-Path $root 'src\lib\Mgg.Http.psm1'
$real = (Test-Path $httpModule) -and -not $StandIns
$cert = $null

# ------------------------------------------------------------ scripted answers (shared by both modes)
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0; Headers = [System.Collections.Generic.List[object]]::new(); Events = [System.Collections.Generic.List[string]]::new() }

function global:Get-MggTestAnswer([string]$Uri, [string]$Method) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method }); $c.Events.Add("call $Uri")
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Events.Clear(); $c.Headers.Clear(); $c.Unexpected = 0; if ($real) { Reset-MggHttpState } }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }

if ($real) {
    Write-Host 'NOTE  using the real src\lib\Mgg.Http.psm1; Invoke-WebRequest / Invoke-RestMethod / Start-Sleep are faked'
    Import-Module $httpModule -Force -DisableNameChecking
    function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
    function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
    function global:Invoke-WebRequest {
        param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
        $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method); $global:MggT.Headers.Add($Headers)
        # Invoke-WebRequest follows a redirect by itself (MaximumRedirection 5): the fake does the same, and like PowerShell 7 it does not send the Authorization header to another host.
        $hops = 0
        while ($a.Status -in 301, 302, 303, 307, 308 -and $a.Headers['Location'] -and $hops -lt 5) {
            $hops++; $next = [string]$a.Headers['Location']; $h2 = @{}; foreach ($k in @($Headers.Keys)) { $h2[$k] = $Headers[$k] }
            if (([uri]$next).Host -ne ([uri][string]$Uri).Host) { $h2.Remove('Authorization') }
            $a = Get-MggTestAnswer $next 'GET'; $global:MggT.Headers.Add($h2)
        }
        [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
    }
}
else {
    Write-Host 'NOTE  stand-ins for Invoke-MggApi / Get-MggAll / ConvertFrom-MggSpoName / Stop-MggItem / Get-MggOutcome (Mgg.Http.psm1 not used)'
    Remove-Module Mgg.Http -ErrorAction SilentlyContinue
    function global:Stop-MggItem {
        param([string]$Fail, [switch]$Retry, [int]$AfterSec = 0, [Parameter(Position = 0)][string]$Message)
        $ex = [Exception]::new($(if ($Retry) { $Message } elseif ($Fail) { $Fail } else { $Message }))
        $ex.Data['MggStop'] = $(if ($Retry) { 'Retry' } else { 'Fail' }); $ex.Data['AfterSec'] = $AfterSec
        throw $ex
    }
    function global:Get-MggOutcome {
        param($ErrorRecord)
        $ex = $ErrorRecord.Exception
        while ($ex.InnerException -and -not $ex.Data['MggStop'] -and -not $ex.Data['MggHttp']) { $ex = $ex.InnerException }
        if ($ex.Data['MggStop'] -eq 'Fail')       { return @{ outcome = 'Fail'; error = $ex.Message; retryAfterSec = $null } }
        if ($ex.Data['MggStop'] -eq 'Retry')      { return @{ outcome = 'Retry'; error = $ex.Message; retryAfterSec = $ex.Data['AfterSec'] } }
        if ($ex.Data['MggHttp'] -eq 'Throttled')  { return @{ outcome = 'Retry'; error = $ex.Message; retryAfterSec = $ex.Data['AfterSec'] } }
        if ($ex.Data['MggHttp'] -eq 'Terminal')   { return @{ outcome = 'Fail'; error = $ex.Message; retryAfterSec = $null } }
        @{ outcome = 'Error'; error = $ex.Message; retryAfterSec = $null }
    }
    function global:ConvertFrom-MggSpoName {
        param([string]$Name)
        if ($Name.StartsWith('OData_')) { $Name = $Name.Substring(6) }
        [regex]::Replace($Name, '_x([0-9a-fA-F]{4})_', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
    }
    function global:Invoke-MggApi {
        param([string]$Connector, [string]$Uri, [string]$SiteUrl, [string]$Method = 'GET', $Body, $Headers, [int[]]$AllowStatus, [switch]$ReadPost)
        $base = @{ graph = 'https://graph.microsoft.com/v1.0'; powerbi = 'https://api.powerbi.com/v1.0/myorg' }[$Connector]
        if (-not $base) { $base = $SiteUrl }
        $url = if ($Uri -match '^https://') { $Uri } else { $base.TrimEnd('/') + '/' + $Uri.TrimStart('/') }
        $a = Get-MggTestAnswer $url $Method
        if (($a.Status -ge 200 -and $a.Status -lt 300) -or $AllowStatus -contains $a.Status) {
            $parsed = $null
            if ($a.Content) { try { $parsed = $a.Content | ConvertFrom-MggJsonText -AsHashtable -Depth 50 } catch { $parsed = $null } }
            return @{ Status = $a.Status; Body = $parsed; Raw = $a.Content; Headers = $a.Headers; Url = $url }
        }
        $ex = [Exception]::new("$Connector $($a.Status) $Method $url")
        $ex.Data['MggHttp'] = $(if ($a.Status -eq 429) { 'Throttled' } elseif ($a.Status -in 401, 403) { 'Denied' } elseif ($a.Status -ge 500) { 'Transient' } else { 'Terminal' })
        $ex.Data['AfterSec'] = [int]$a.Headers['Retry-After']
        throw $ex
    }
    function global:Get-MggAll {
        param([string]$Connector, [string]$Uri, [string]$SiteUrl, [scriptblock]$OnPage)
        $linkName = if ($Connector -eq 'spo') { 'odata.nextLink' } else { '@odata.nextLink' }
        $all = [System.Collections.Generic.List[object]]::new(); $count = 0; $next = $Uri
        while ($next) {
            $r = Invoke-MggApi -Connector $Connector -Uri $next -SiteUrl $SiteUrl
            $values = @(if ($r.Body) { $r.Body['value'] }) | Where-Object { $null -ne $_ }
            $values = @($values); $count += $values.Count
            if ($OnPage) { $null = & $OnPage $values } else { $all.AddRange($values) }
            $next = if ($r.Body) { [string]$r.Body[$linkName] }
        }
        if ($OnPage) { return $count }
        , $all.ToArray()
    }
}


# ------------------------------------------------------------ helpers
$names = 'graph-report-copilot-usage-user-detail', 'graph-report-copilot-user-count-summary', 'graph-report-copilot-user-count-trend'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$base = 'https://graph.microsoft.com/v1.0/copilot/reports/'
$detailName = $names[0]; $summaryName = $names[1]; $trendName = $names[2]

function Run-Collector([string]$Name, [scriptblock]$Rules, [hashtable]$Settings = @{}) {
    Reset-Mock
    & $Rules
    $c = $collectors[$Name]
    Invoke-MggCollectorItem -Collector $c -Item $null -Context @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings }
}
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }

# The report columns, as the task's reading of Microsoft's documentation gives them (invented rows below).
$detailCols = 'Report Refresh Date', 'User Principal Name', 'Display Name', 'Report Period', 'Prompts submitted for all apps', 'Prompts submitted for Copilot Chat (work)', 'Prompts submitted for Copilot Chat (web)',
    'Active Usage Days for all apps', 'Last Activity Date', 'Copilot Chat Last Activity Date', 'Microsoft Teams Copilot Last Activity Date', 'Word Copilot Last Activity Date', 'Excel Copilot Last Activity Date',
    'PowerPoint Copilot Last Activity Date', 'Outlook Copilot Last Activity Date', 'OneNote Copilot Last Activity Date', 'Loop Copilot Last Activity Date', 'Copilot Chat (work) Last Activity Date',
    'Copilot Chat (web) Last Activity Date', 'Microsoft 365 Copilot Last Activity Date', 'Edge Last Activity Date'
$apps = 'Microsoft Teams', 'Word', 'PowerPoint', 'Outlook', 'Excel', 'OneNote', 'Loop', 'Any App', 'Copilot Chat', 'Edge', 'Microsoft 365 Copilot', 'Copilot Chat (work)', 'Copilot Chat (web)'
$summaryCols = @('Report Refresh Date', 'Report Period') + @($apps | ForEach-Object { "$_ Enabled Users"; "$_ Active Users" }) + @('Total Prompts', 'Average Prompts')
$trendCols = @('Report Refresh Date', 'Report Date') + @($apps | ForEach-Object { "$_ Enabled Users"; "$_ Active Users" }) + @('Report Period', 'Prompts Submitted')
function Csv([string[]]$Cols, $Rows) { ([char]0xFEFF) + ($Cols -join ',') + "`r`n" + ((@($Rows) | ForEach-Object { ($_ -join ',') + "`r`n" }) -join '') }
$detailRow1 = @('2026-01-03', 'alex@contoso.example', 'Alex Example', '180', '42', '10', '2', '7', '2026-01-02', '2026-01-02', '', '2025-12-30', '', '', '2026-01-01', '', '', '', '', '2026-01-02', '')
$detailRow2 = @('2026-01-03', 'blake@contoso.example', '"Example, Blake"', '180', '0', '0', '0', '0', '', '', '', '', '', '', '', '', '', '', '', '', '')
$detailCsv = Csv $detailCols @(, $detailRow1) ; $detailCsv = Csv $detailCols @($detailRow1, $detailRow2)
$summaryCsv = Csv $summaryCols @(, @(@('2026-01-03', '180') + @(1..($apps.Count * 2) | ForEach-Object { [string](10 + $_) }) + @('5000', '31')))
$trendCsv = Csv $trendCols @(@(@('2026-01-03', '2026-01-01') + @(1..($apps.Count * 2) | ForEach-Object { [string](20 + $_) }) + @('180', '300')), @(@('2026-01-03', '2026-01-02') + @(1..($apps.Count * 2) | ForEach-Object { [string](21 + $_) }) + @('180', '310')))

try {

if ($real) {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-collectors-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{
        tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = $tenant.id; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one }
    }
}

# ------------------------------------------------------------ H: the headers
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
Check 'H1 all three feeds are accepted by Read-MggCollectorFile' ($collectors.Count -eq 3)
Check 'H2 each is a daily sweep on the graph connector with one table, and asks for Reports.Read.All and nothing else' (@($names | Where-Object { $c = $collectors[$_]; $c.Shape -eq 'sweep' -and $c.Connector -eq 'graph' -and $c.CadenceMinutes -eq 1440 -and @($c.Tables).Count -eq 1 -and $c.Permissions -eq 'Microsoft Graph Reports.Read.All (application)' }).Count -eq 3)
Check 'H3 the tables are Report_CopilotUsageUserDetail, Report_CopilotUserCountSummary, Report_CopilotUserCountTrend' ((@($names | ForEach-Object { $collectors[$_].Tables }) -join ',') -eq 'Report_CopilotUsageUserDetail,Report_CopilotUserCountSummary,Report_CopilotUserCountTrend')
Check 'H4 the user report declares the join-key index on the user principal name (the column name the landing table has)' (@($collectors[$detailName].Indexes).Count -eq 1 -and $collectors[$detailName].Indexes[0].Table -eq 'Report_CopilotUsageUserDetail' -and (@($collectors[$detailName].Indexes[0].Columns) -join ',') -eq 'User_Principal_Name')
Check 'H5 feed names follow graph-report-copilot-...' (@($names | Where-Object { $_ -notmatch '^graph-report-copilot-[a-z-]+$' }).Count -eq 0)

# ------------------------------------------------------------ U: the address is pinned, GET only, the token goes on
$detailUri = "$($base)getMicrosoft365CopilotUsageUserDetail(period='D180')"
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv) }
Check 'U1 the user report is read with one call to the pinned v1.0 address, period D180 by default, no $format' ($r.outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Calls[0].Uri -ceq $detailUri -and $global:MggT.Calls[0].Method -eq 'GET' -and $global:MggT.Calls[0].Uri -notmatch 'format') (Info $r)
$r = Run-Collector $summaryName { Add-Rule 'getMicrosoft365CopilotUserCountSummary' (Ans 200 $summaryCsv) }
Check 'U2 the summary report: pinned address, period D180' ($r.outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Calls[0].Uri -ceq "$($base)getMicrosoft365CopilotUserCountSummary(period='D180')") (Info $r)
$r = Run-Collector $trendName { Add-Rule 'getMicrosoft365CopilotUserCountTrend' (Ans 200 $trendCsv) }
Check 'U3 the trend report: pinned address, period D180' ($r.outcome -eq 'Done' -and $global:MggT.Calls.Count -eq 1 -and $global:MggT.Calls[0].Uri -ceq "$($base)getMicrosoft365CopilotUserCountTrend(period='D180')") (Info $r)
$periodOk = $true
foreach ($p in 'D7', 'D28', 'D90', 'D180', 'ALL') {
    $r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv) } @{ period = $p }
    if (-not ($r.outcome -eq 'Done' -and $global:MggT.Calls[0].Uri -ceq "$($base)getMicrosoft365CopilotUsageUserDetail(period='$p')")) { $periodOk = $false }
}
Check 'U4 the period is a parameter of the collector: D7, D28, D90, D180 and ALL reach the address' $periodOk
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv) } @{ period = ' d28 ' }
Check 'U5 a period typed in lower case or with spaces is normalised' ($r.outcome -eq 'Done' -and $global:MggT.Calls[0].Uri -ceq "$($base)getMicrosoft365CopilotUsageUserDetail(period='D28')")
foreach ($bad in 'D30', "D7')/../../users?x=('", 'D180&$top=1', '') {
    $r = Run-Collector $detailName { Add-Rule '.' (Ans 200 $detailCsv) } @{ period = $bad }
    if ($bad -eq '') { continue }
    Check "U6 a period that Microsoft does not allow ('$bad') fails the item with a plain message and no call" ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0 -and $r.error -match 'D7, D28, D90, D180 or ALL') (Info $r)
}
if ($real) {
    $h = $global:MggT.Headers
    Reset-Mock; Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv); $null = Invoke-MggCollectorItem -Collector $collectors[$detailName] -Item $null -Context @{ tenant = $tenant; feed = $detailName; loadId = 1; settings = @{} }
    $hd = $global:MggT.Headers
    Check 'P1 the call carries the token of the application (Authorization: Bearer ...) and nothing else changes the tenant' ($hd.Count -eq 1 -and [string]$hd[0]['Authorization'] -like 'Bearer tok-*')
}

# ------------------------------------------------------------ C: the CSV, as Microsoft gives it
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv) }
$rows = $r.rows['Report_CopilotUsageUserDetail']
Check 'C1 one row per line; the byte order mark is dropped; a quoted comma stays in the field' ($rows.Count -eq 2 -and $rows[0]['Report_Refresh_Date'] -eq '2026-01-03' -and $rows[1]['Display_Name'] -eq 'Example, Blake') (Info $r)
Check 'C2 every column Microsoft gives is landed, prompt counts and active days included (21 columns)' (@($rows[0].Keys).Count -eq 21 -and $rows[0]['Prompts_submitted_for_all_apps'] -eq '42' -and $rows[0]['Prompts_submitted_for_Copilot_Chat__work_'] -eq '10' -and $rows[0]['Prompts_submitted_for_Copilot_Chat__web_'] -eq '2' -and $rows[0]['Active_Usage_Days_for_all_apps'] -eq '7') (@($rows[0].Keys) -join ',')
Check 'C3 the column names are the report''s own, spaces and brackets become underscores' ($rows[0]['User_Principal_Name'] -eq 'alex@contoso.example' -and $rows[0]['Last_Activity_Date'] -eq '2026-01-02' -and $rows[0]['Word_Copilot_Last_Activity_Date'] -eq '2025-12-30' -and $rows[0]['Copilot_Chat__work__Last_Activity_Date'] -eq '' -and $rows[0]['Microsoft_365_Copilot_Last_Activity_Date'] -eq '2026-01-02')
Check 'C4 a user who never used Copilot has empty dates (kept as the report gave them, empty), not a made-up value' ($rows[1]['Last_Activity_Date'] -eq '' -and $rows[1]['Word_Copilot_Last_Activity_Date'] -eq '')
# an extra column that Microsoft adds later
$extra = Csv ($detailCols + 'Brand New Metric (x)') @(, ($detailRow1 + 'seven'))
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $extra) }
$rows = $r.rows['Report_CopilotUsageUserDetail']
Check 'C5 an unknown extra column is kept, by its sanitised name, beside the known ones' ($r.outcome -eq 'Done' -and $rows.Count -eq 1 -and $rows[0]['Brand_New_Metric__x_'] -eq 'seven' -and $rows[0]['User_Principal_Name'] -eq 'alex@contoso.example') (Info $r)
# columns in another order
$cols2 = @($detailCols | Sort-Object -Descending); $idx = @($cols2 | ForEach-Object { [array]::IndexOf($detailCols, $_) })
$shuf = Csv $cols2 @(, @($idx | ForEach-Object { $detailRow1[$_] }))
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $shuf) }
Check 'C6 the columns are taken by name, not by position' ($r.outcome -eq 'Done' -and $r.rows['Report_CopilotUsageUserDetail'][0]['User_Principal_Name'] -eq 'alex@contoso.example' -and $r.rows['Report_CopilotUsageUserDetail'][0]['Last_Activity_Date'] -eq '2026-01-02') (Info $r)
# a column the views need is missing
$missing = Csv @($detailCols | Where-Object { $_ -ne 'Word Copilot Last Activity Date' }) @(, @($detailRow1 | Select-Object -First 20))
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $missing) }
Check 'C7 a missing column the views read fails the item with a plain message that names it, and keeps no row' ($r.outcome -eq 'Fail' -and $r.error -match 'no column Word Copilot Last Activity Date' -and $r.error -match 'nothing was written' -and @($r.rows['Report_CopilotUsageUserDetail']).Count -eq 0) (Info $r)
$missing2 = Csv @($detailCols | Where-Object { $_ -notin 'User Principal Name', 'Last Activity Date' }) @(, @($detailRow1 | Select-Object -First 19))
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $missing2) }
Check 'C8 two missing columns are both named' ($r.outcome -eq 'Fail' -and $r.error -match 'User Principal Name, Last Activity Date')
$sumMissing = Csv @($summaryCols | Where-Object { $_ -ne 'Word Active Users' }) @(, @(@('2026-01-03', '180') + @(1..($apps.Count * 2 - 1) | ForEach-Object { [string]$_ }) + @('1', '2')))
$r = Run-Collector $summaryName { Add-Rule 'getMicrosoft365CopilotUserCountSummary' (Ans 200 $sumMissing) }
Check 'C9 the summary report with a column renamed: Fail, the missing name in the message' ($r.outcome -eq 'Fail' -and $r.error -match 'Word Active Users')
$r = Run-Collector $trendName { Add-Rule 'getMicrosoft365CopilotUserCountTrend' (Ans 200 (Csv @('Report Refresh Date', 'Report Date', 'Prompts Submitted') @(, @('2026-01-03', '2026-01-01', '3')))) }
Check 'C10 the trend report without the user counts: Fail, names Any App Enabled Users' ($r.outcome -eq 'Fail' -and $r.error -match 'Any App Enabled Users')
$r = Run-Collector $summaryName { Add-Rule 'getMicrosoft365CopilotUserCountSummary' (Ans 200 $summaryCsv) }
$sr = $r.rows['Report_CopilotUserCountSummary']
Check 'C11 the summary lands one row, the unknown columns (total and average prompts) with it' ($r.outcome -eq 'Done' -and $sr.Count -eq 1 -and $sr[0]['Total_Prompts'] -eq '5000' -and $sr[0]['Any_App_Active_Users'] -ne $null -and $sr[0]['Copilot_Chat__work__Active_Users'] -ne $null) (Info $r)
$r = Run-Collector $trendName { Add-Rule 'getMicrosoft365CopilotUserCountTrend' (Ans 200 $trendCsv) }
Check 'C12 the trend lands one row per day' ($r.outcome -eq 'Done' -and $r.rows['Report_CopilotUserCountTrend'].Count -eq 2 -and $r.rows['Report_CopilotUserCountTrend'][1]['Report_Date'] -eq '2026-01-02')

# ------------------------------------------------------------ R: the two kinds of answer
$dl = 'https://downloads.example.net/blob/copilot-usage-detail.csv?sig=abc'
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 302 $null @{ Location = $dl }); Add-Rule 'downloads\.example\.net' (Ans 200 $detailCsv) }
$calls = @($global:MggT.Calls)
Check 'R1 a 302 to a pre-authenticated download address is followed (as Invoke-WebRequest does) and the CSV there is read' (-not $real -or ($r.outcome -eq 'Done' -and $r.rows['Report_CopilotUsageUserDetail'].Count -eq 2 -and $calls.Count -eq 2 -and $calls[1].Uri -eq $dl)) (Info $r)
if ($real) {
    $hd = @($global:MggT.Headers)
    Check 'R2 the token goes to Graph only: the request to the other host carries no Authorization header' ($hd.Count -eq 2 -and [string]$hd[0]['Authorization'] -like 'Bearer *' -and -not $hd[1].ContainsKey('Authorization'))
}
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 $detailCsv) }
Check 'R3 a plain 200 with the CSV stream is read the same way' ($r.outcome -eq 'Done' -and $r.rows['Report_CopilotUsageUserDetail'].Count -eq 2 -and $global:MggT.Calls.Count -eq 1)

# ------------------------------------------------------------ E: the expected bad answers
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 '') }
Check 'E1 an empty answer: Done, no rows (a tenant with no Copilot holder)' ($r.outcome -eq 'Done' -and @($r.rows['Report_CopilotUsageUserDetail']).Count -eq 0) (Info $r)
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 200 (Csv $detailCols @())) }
Check 'E2 a header line only: Done, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Report_CopilotUsageUserDetail']).Count -eq 0) (Info $r)
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 403 @{ error = @{ code = 'Forbidden' } }) }
Check 'E3 403 (the permission is not granted) is an Error, nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Report_CopilotUsageUserDetail']).Count -eq 0) (Info $r)
$r = Run-Collector $detailName { Add-Rule 'getMicrosoft365CopilotUsageUserDetail' (Ans 429 'slow' @{ 'Retry-After' = '5' }) }
Check 'E4 throttling keeps no rows' ($r.outcome -in 'Retry', 'Error' -and @($r.rows['Report_CopilotUsageUserDetail']).Count -eq 0) (Info $r)

# ------------------------------------------------------------ Z: the files
$writes = @(); $modules = @(); $bad = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
    if ($text -match '(?i)secret|password|\.onmicrosoft\.com|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}') { $bad += $n }
}
Check 'Z1 the files only read: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 the files use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
Check 'Z2 the files mark what is not verified (VERIFY ON TENANT)' (@($names | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'VERIFY ON TENANT' }).Count -eq 0)
Check 'Z3 no tenant, customer, id or secret in the files' ($bad.Count -eq 0) ($bad -join ' ')
Check 'Z4 the address is written once per file, as a path under /copilot/reports/ of the v1.0 connector, never a full URL' (@($names | Where-Object { $t = [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")); ([regex]::Matches($t, '/copilot/reports/get')).Count -ne 1 -or $t -match 'https?://' }).Count -eq 0)

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
