# Test-RetentionCollectors.ps1 - the collector of the retention report (spo-site-preservation-hold), run through Invoke-MggCollectorItem with captured rows, in the harness of Test-AppCollectors.ps1.
# No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest, Invoke-RestMethod and Start-Sleep replaced (with -StandIns: stand-ins for the connector functions).
# Everything is invented (contoso). The answers of SharePoint are written from the documentation and are marked VERIFY ON TENANT in the collector. Exit code = number of failures.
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
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0; Events = [System.Collections.Generic.List[string]]::new() }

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
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Events.Clear(); $c.Unexpected = 0; if ($real) { Reset-MggHttpState } }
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
        $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method)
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
    . (Join-Path $PSScriptRoot 'PagingFake.ps1')      # Invoke-MggPaged / Get-MggAll: the module's real paging code over this test's own Invoke-MggApi
}


# ------------------------------------------------------------ helpers
$names = 'spo-site-preservation-hold'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$spo = 'https://contoso.sharepoint.com/sites/finance'
$siteGuid = 'f0000000-0000-0000-0000-000000000001'
$listGuid = 'aaaaaaaa-0000-0000-0000-0000000000a1'

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $spo, [scriptblock]$OnFlush, [int]$FlushAt = 500, [hashtable]$Settings = @{}) {
    Reset-Mock
    & $Rules
    $c = $collectors[$Name]
    $item = if ($c.Shape -eq 'visit') { @{ key = $Key; attempt = 1 } } else { $null }
    $ctx = @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings }
    $a = @{ Collector = $c; Item = $item; Context = $ctx; FlushAt = $FlushAt }
    if ($OnFlush) { $a['OnFlush'] = $OnFlush }
    Invoke-MggCollectorItem @a
}
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }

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
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph', 'spo' }
$c = $collectors['spo-site-preservation-hold']
Check 'H1 the collector is accepted by Read-MggCollectorFile' ($collectors.Count -eq 1)
Check 'H1 shape visit on the spo connector, keys read Spo_Site_Current, two tables (items and visit), a weekly cadence' ($c.Shape -eq 'visit' -and $c.Connector -eq 'spo' -and $c.Keys -match 'Spo_Site_Current' -and $c.Keys -match 'IsPersonalSite = 0' -and $c.Tables.Count -eq 2 -and $c.CadenceMinutes -eq 10080)
$owners = Read-MggCollectorFile -Path (Join-Path $root 'collectors\spo-site-owners.ps1') -Connectors 'graph', 'spo'
Check 'H2 permissions: the same read permission as the other site collectors, and a read one' ($c.Permissions -eq $owners.Permissions -and $c.Permissions -match 'Sites\.FullControl\.All' -and $c.Permissions -notmatch 'ReadWrite')
Check 'H3 declares join-key indexes on the item and visit tables (SiteId, SiteUrl on the items; the filter of a look-up uses SiteId)' (@($c.Indexes | Where-Object { $_.Table -eq 'Spo_SitePreservationHold' -and $_.Columns -contains 'SiteId' }).Count -eq 1 -and @($c.Indexes | Where-Object { $_.Table -eq 'Spo_SitePreservationHoldVisit' }).Count -eq 1)

# ------------------------------------------------------------ answers
$siteOk = { Add-Rule '/_api/site\?' (Ans 200 @{ Id = $siteGuid.ToUpperInvariant(); GroupId = '00000000-0000-0000-0000-000000000000' }) }
$listOk = { Add-Rule 'GetList\(' (Ans 200 @{ Id = $listGuid; ItemCount = 5; Hidden = $true }) }
$fieldsAll = { Add-Rule '/fields\?' (Ans 200 @{ value = @(@{ InternalName = 'Id' }, @{ InternalName = 'File_x0020_Type' }, @{ InternalName = 'SMTotalSize' }, @{ InternalName = 'SMTotalFileStreamSize' },
    @{ InternalName = 'OData__UIVersionString' }, @{ InternalName = 'OData__ComplianceTag' }, @{ InternalName = 'OData__ComplianceTagWrittenTime' }, @{ InternalName = 'Created' }) }) }
function HoldItem($id, $ext, $len, $total, $ver, $label = $null, [int]$type = 0) {
    @{ Id = $id; FSObjType = $type; Created = '2024-03-01T08:00:00Z'; Modified = '2025-03-01T08:00:00Z'; File_x0020_Type = $ext; SMTotalSize = "$total"; SMTotalFileStreamSize = "$len"; OData__UIVersionString = $ver
       OData__ComplianceTag = $label; OData__ComplianceTagWrittenTime = $(if ($label) { '2025-03-02T00:00:00Z' }); File = @{ Length = "$len"; TimeCreated = '2025-03-05T10:00:00Z'; TimeLastModified = '2025-03-01T08:00:00Z' } }
}
$itemsNormal = { Add-Rule '/items\?' (Ans 200 @{ value = @((HoldItem 11 'DOCX' 1000 5000 '4.0'), (HoldItem 12 'pdf' 2000 2000 '1.0' 'Contract'), (HoldItem 13 '' 300 300 '1.0'), (HoldItem 14 $null 0 0 $null $null 1), (HoldItem 15 'a.b-c d' 10 10 '2.5')) }) }

# ------------------------------------------------------------ R: the normal visit
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; & $itemsNormal }
$it = $r.rows['Spo_SitePreservationHold']; $v = $r.rows['Spo_SitePreservationHoldVisit']
Check 'R1 normal answer: Done, four items (the folder is skipped), one visit row, no unexpected call' ($r.outcome -eq 'Done' -and $it.Count -eq 4 -and $v.Count -eq 1 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'R1 visit row: Active, site id lower case, items read 4, one page, one folder skipped, not truncated, library count 5, fields used' ($v[0]['State'] -eq 'Active' -and $v[0]['SiteId'] -ceq $siteGuid -and $v[0]['ItemsRead'] -eq 4 -and $v[0]['Pages'] -eq 1 -and $v[0]['FoldersSkipped'] -eq 1 -and $v[0]['Truncated'] -eq 0 -and $v[0]['LibraryItemCount'] -eq 5 -and $v[0]['FieldsUsed'] -match 'ext' -and $v[0]['FieldsUsed'] -match 'label')
Check 'R1 visit row sums: held = 5000 + 2000 + 300 + 10, current = 3310 (the largest of total, stream and size per item)' ($v[0]['HeldBytes'] -eq 7310 -and $v[0]['SizeBytes'] -eq 3310) "$($v[0]['HeldBytes']) $($v[0]['SizeBytes'])"
Check 'R2 item 11: id, extension lower case (docx), sizes, version string and count, dates, entered date from the file' ($it[0]['ItemId'] -eq 11 -and $it[0]['Extension'] -ceq 'docx' -and $it[0]['SizeBytes'] -eq 1000 -and $it[0]['TotalSizeBytes'] -eq 5000 -and $it[0]['TotalFileStreamSizeBytes'] -eq 1000 -and $it[0]['VersionString'] -eq '4.0' -and $it[0]['VersionCount'] -eq 4 -and
    $it[0]['Created'] -eq '2024-03-01T08:00:00Z' -and $it[0]['Modified'] -eq '2025-03-01T08:00:00Z' -and $it[0]['EnteredUtc'] -eq '2025-03-05T10:00:00Z' -and $it[0]['SiteUrl'] -eq $spo)
Check 'R2 the retention label and the time it was written; no label stays empty' ($it[1]['RetentionLabel'] -eq 'Contract' -and $it[1]['LabelAppliedUtc'] -eq '2025-03-02T00:00:00Z' -and $null -eq $it[0]['RetentionLabel'])
Check 'R2 an empty or odd extension is NULL (never text that could be a name): "" and "a.b-c d"' ($null -eq $it[2]['Extension'] -and $null -eq $it[3]['Extension'])
$cols = @($it | ForEach-Object { $_.Keys } | Select-Object -Unique)
$allowed = 'SiteId', 'SiteUrl', 'ItemId', 'Extension', 'SizeBytes', 'TotalSizeBytes', 'TotalFileStreamSizeBytes', 'VersionString', 'VersionCount', 'Created', 'Modified', 'EnteredUtc', 'FileModifiedUtc', 'RetentionLabel', 'LabelAppliedUtc'
Check 'R3 privacy: the item row has only the allowed columns (no name, path, url of the item, author or editor)' (@($cols | Where-Object { $_ -notin $allowed }).Count -eq 0) ($cols -join ',')
$sel = (Calls '/items\?')[0].Uri
Check 'R3 privacy: the request never asks for a file name, a path, an author, an editor or a title' ($sel -notmatch 'FileLeafRef|FileRef|Author|Editor|Title|LinkFilename|ServerRelative|EncodedAbsUrl|Name\b' -and $sel -match 'Id,FSObjType') $sel
Check 'R3 privacy: no landed value looks like a path or an address' (@($it | ForEach-Object { $_.Values } | Where-Object { "$_" -match '[\\/]|@' -and "$_" -ne $spo }).Count -eq 0)
Check 'R4 the library is found by its fixed URL name: GetList on <site path>/PreservationHoldLibrary' ((Calls 'GetList')[0].Uri -match "GetList\('/sites/finance/PreservationHoldLibrary'\)") (Calls 'GetList')[0].Uri
Check 'R4 items are read in Id order, filtered on Id only (the indexed column), 5000 at a time: $orderby=Id, $filter=Id gt 0, $top=5000' ($sel -match 'orderby=Id' -and $sel -match 'top=5000' -and $sel -match 'filter=Id%20gt%200\b' -and $sel -match 'expand=File') $sel
Check 'R4 all calls are GET' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' }).Count -eq 0)

# ------------------------------------------------------------ paging and limits
function Page([int]$From, [int]$Count) { @{ value = @(for ($i = 0; $i -lt $Count; $i++) { HoldItem ($From + $i) 'docx' 100 100 '1.0' }) } }
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' @((Ans 200 (Page 1 5000)), (Ans 200 (Page 5001 2))) }
$uris = @((Calls '/items\?') | ForEach-Object { $_.Uri })
Check 'S1 two pages: 5002 items, the second call asks for Id greater than the last Id seen (5000), two pages recorded' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHold'].Count -eq 5002 -and $uris.Count -eq 2 -and $uris[1] -match 'filter=Id%20gt%205000\b' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['Pages'] -eq 2) ((Info $r) + " $($uris -join ' ')")
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' @((Ans 200 (Page 1 5000)), (Ans 200 (Page 5001 5000))) } -Settings @{ maxItemsPerSite = 5000 }
Check 'S2 a site that reaches maxItemsPerSite is landed as read and marked Truncated with the reason; no further page is asked for' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHold'].Count -eq 5000 -and $r.rows['Spo_SitePreservationHoldVisit'][0]['Truncated'] -eq 1 -and $r.rows['Spo_SitePreservationHoldVisit'][0]['TruncatedReason'] -match 'maxItemsPerSite' -and (Calls '/items\?').Count -eq 1) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' (Ans 200 @{ value = @() }) }
Check 'S3 an empty library: Active with 0 items, no item row' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHold'].Count -eq 0 -and $r.rows['Spo_SitePreservationHoldVisit'][0]['State'] -eq 'Active' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['ItemsRead'] -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; Add-Rule '/fields\?' (Ans 200 @{ value = @(@{ InternalName = 'Id' }, @{ InternalName = 'Created' }) }); Add-Rule '/items\?' (Ans 200 @{ value = @(@{ Id = 1; FSObjType = 0; Created = '2024-01-01T00:00:00Z'; Modified = '2024-01-02T00:00:00Z'; File = @{ Length = '50' } }) }) }
$sel = (Calls '/items\?')[0].Uri
Check 'S4 a library without the optional fields: they are not asked for (a missing field would fail the call), the row has them empty' ($r.outcome -eq 'Done' -and $sel -notmatch 'SMTotalSize|ComplianceTag|File_x0020_Type|UIVersionString' -and $null -eq $r.rows['Spo_SitePreservationHold'][0]['TotalSizeBytes'] -and $null -eq $r.rows['Spo_SitePreservationHold'][0]['Extension'] -and $r.rows['Spo_SitePreservationHold'][0]['SizeBytes'] -eq 50) ((Info $r) + " $sel")

# ------------------------------------------------------------ the expected bad answers are data
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; Add-Rule 'GetList\(' (Ans 404 '{"error":"x"}'); Add-Rule 'getbytitle' (Ans 404 '{"error":"x"}') }
Check 'T1 a site without the library: Done, visit row NoLibrary, no item row, no item call' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['State'] -eq 'NoLibrary' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['ItemsRead'] -eq 0 -and $r.rows['Spo_SitePreservationHold'].Count -eq 0 -and (Calls '/items\?').Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; Add-Rule 'GetList\(' (Ans 404 'x'); Add-Rule 'getbytitle' (Ans 200 @{ Id = $listGuid; ItemCount = 1 }); & $fieldsAll; & $itemsNormal }
Check 'T2 the library is not found by its URL name but by its English title: it is read all the same' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['State'] -eq 'Active' -and $r.rows['Spo_SitePreservationHold'].Count -eq 4) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { Add-Rule '/_api/site\?' (Ans 404 '{"error":"gone"}') }
Check 'T3 site 404: Done, visit row Deleted' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['State'] -eq 'Deleted' -and $r.rows['Spo_SitePreservationHold'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { Add-Rule '/_api/site\?' (Ans 423 '{"error":"locked"}') }
Check 'T3 site 423: Done, visit row Locked' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['State'] -eq 'Locked') (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { Add-Rule '/_api/site\?' (Ans 410 '{"error":"x"}') }
Check 'T4 another 4xx on the site is not data: outcome Fail, no rows' ($r.outcome -eq 'Fail' -and $r.rows['Spo_SitePreservationHoldVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' (Ans 403 'denied') }
Check 'T5 items denied: outcome Error, nothing kept (no partial site)' ($r.outcome -eq 'Error' -and $r.rows['Spo_SitePreservationHold'].Count -eq 0 -and $r.rows['Spo_SitePreservationHoldVisit'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' (Ans 429 'slow' @{ 'Retry-After' = '600' }) }
Check 'T6 items throttled for 600 s: outcome Retry with retryAfterSec 600' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 600) ((Info $r) + " after=$($r.retryAfterSec)")
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; Add-Rule '/items\?' @((Ans 200 (Page 1 5000)), (Ans 500 'boom')) }
Check 'T7 the second page fails: outcome Error and no row of the first page is kept' ($r.outcome -eq 'Error' -and $r.rows['Spo_SitePreservationHold'].Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; Add-Rule '/fields\?' (Ans 403 'denied') }
Check 'T8 the field list denied: outcome Error' ($r.outcome -eq 'Error') (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { Add-Rule '.' (Ans 200 @{ Id = $siteGuid }) } -Key 'https://www.contoso.com/sites/x'
Check 'T9 a key that is not a SharePoint Online site URL is Fail without any call' ($r.outcome -eq 'Fail' -and $r.error -match 'not a SharePoint Online site URL' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; & $listOk; & $fieldsAll; & $itemsNormal } -Key "  $spo/ "
Check 'T10 a site URL with blanks and a trailing slash is accepted and normalised' ($r.outcome -eq 'Done' -and $r.rows['Spo_SitePreservationHoldVisit'][0]['SiteUrl'] -eq $spo) (Info $r)
$r = Run-Collector 'spo-site-preservation-hold' { & $siteOk; Add-Rule 'GetList\(' (Ans 200 @{ Id = 'not-a-guid' }) }
Check 'T11 an answer for the list without a usable id is an Error, not an empty library' ($r.outcome -eq 'Error') (Info $r)

# ------------------------------------------------------------ Z: general
$text = [IO.File]::ReadAllText((Join-Path $root 'collectors\spo-site-preservation-hold.ps1'))
Check 'Z1 the collector only reads: no -Method, -Body or -ReadPost' ($text -notmatch '(?i)-Method\b|-Body\b|-ReadPost')
Check 'Z1 the collector uses the connector functions only' ($text -notmatch '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-')
$code = ($text -split "`n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
Check 'Z2 privacy: no name, path, author or editor field is mentioned in the code (comments excepted)' ($code -notmatch 'FileLeafRef|FileRef|Author|Editor|LinkFilename|EncodedAbsUrl|ServerRelativeUrl')
Check 'Z3 unverified details are marked VERIFY ON TENANT, and the privacy rule is written in the header comments' ($text -match 'VERIFY ON TENANT' -and $text -match '(?i)never lands, a file name')
Check 'Z4 the visit table, the item table and the library fields are only named in this file (no other collector writes these tables)' (@(Get-ChildItem (Join-Path $root 'collectors') -Filter *.ps1 | Where-Object { $_.BaseName -ne 'spo-site-preservation-hold' -and [IO.File]::ReadAllText($_.FullName) -match 'Spo_SitePreservationHold' }).Count -eq 0)

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) {
        foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
    }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
