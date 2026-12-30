# Test-Runner.ps1 - src\Invoke-Mgg.ps1 end to end (DESIGN.md section 8): temp config, temp database, the collectors of
# this build plus one test collector, faked HTTP. The runner runs in this process (its exit only ends the runner script),
# so Invoke-WebRequest / Invoke-RestMethod / Start-Sleep can be replaced by global functions. No tenant call is possible.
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
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}

$runner = Join-Path $root 'src\Invoke-Mgg.ps1'
foreach ($m in 'Mgg.Http', 'Mgg.Store', 'Mgg.Materialize', 'Mgg.Collector') { Import-Module (Join-Path $root "src\lib\$m.psm1") -Force -DisableNameChecking -Global }

# ------------------------------------------------------------ faked HTTP
$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-secret-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000); if ($global:MggT.OnSleep) { & $global:MggT.OnSleep } }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = [string]$Uri; Method = [string]$Method })
    foreach ($r in $c.Rules) {
        if ([string]$Uri -notmatch $r.Pattern) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return [pscustomobject]@{ StatusCode = [int]$an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    [pscustomobject]@{ StatusCode = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0 }
function Add-Rule([string]$Pattern, $Answers) { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0 }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern) { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern }) }
function CallIndex([string]$Pattern) { for ($i = 0; $i -lt $global:MggT.Calls.Count; $i++) { if ($global:MggT.Calls[$i].Uri -match $Pattern) { return $i } }; -1 }

$sp = 'https://contoso.sharepoint.com/sites'
$guid = @{ a = 'aaaaaaaa-0000-0000-0000-00000000000a'; b = 'bbbbbbbb-0000-0000-0000-00000000000b'; c = 'cccccccc-0000-0000-0000-00000000000c'; w = 'dddddddd-0000-0000-0000-00000000000d' }
$groupA = '99999999-1111-2222-3333-444444444444'
function Site([string]$Name, [bool]$Personal = $false) {
    $url = if ($Personal) { "https://contoso-my.sharepoint.com/personal/$Name" } else { "$sp/$Name" }
    @{ id = "contoso.sharepoint.com,$(if ($guid[$Name]) { $guid[$Name] } else { [guid]::NewGuid() }),11111111-0000-0000-0000-000000000000"; webUrl = $url; displayName = "Site $Name"
       createdDateTime = '2020-01-02T03:04:05Z'; lastModifiedDateTime = '2024-05-06T07:08:09Z'; isPersonalSite = $Personal }
}
function Add-SweepRules([switch]$NoSites) {
    Add-Rule 'graph\.microsoft\.com/v1\.0/users\?' (Ans 200 @{ value = @(@{ id = 'u1'; userPrincipalName = 'jane.doe@contoso.com'; accountEnabled = $true }, @{ id = 'u2'; userPrincipalName = 'john.doe@contoso.com'; accountEnabled = $false }) })
    Add-Rule 'api\.powerbi\.com/v1\.0/myorg/admin/groups\?' (@((Ans 200 @{ value = @(@{ id = 'ws-1'; name = 'Finance'; type = 'Workspace'; state = 'Active' }) }), (Ans 200 @{ value = @() })))      # the list ends on an EMPTY page
    if (-not $NoSites) { Add-Rule 'sites/getAllSites\?' (Ans 200 @{ value = @((Site 'a'), (Site 'b'), (Site 'c'), (Site 'jane_doe_contoso_com' $true)) }) }
}
function Add-SiteRules {
    # a and c are active, b is deleted
    Add-Rule '/sites/b/_api/site\?' (Ans 404 '{"error":"gone"}')
    foreach ($s in 'a', 'c', 'w') { Add-Rule "/sites/$s/_api/site\?" (Ans 200 @{ Id = $guid[$s]; GroupId = $(if ($s -eq 'a') { $groupA } else { '00000000-0000-0000-0000-000000000000' }) }) }
    Add-Rule '/sites/a/_api/web/AllProperties$' (Ans 200 ('{"odata.metadata":"m","GroupId":"' + $groupA + '","Contoso_x005f_Class":"Internal","vti_x005f_other":"SOMETHING-ELSE"}'))
    Add-Rule '/_api/web/AllProperties$' (Ans 200 '{"odata.metadata":"m","NoCrawl":"true"}')
    Add-Rule '/_api/web/siteusers\?' (Ans 200 @{ value = @(@{ Id = 11; Title = 'Doe, Jane'; LoginName = 'i:0#.f|membership|jane.doe@contoso.com'; PrincipalType = 1; IsSiteAdmin = $true }) })
    Add-Rule '/_api/web/AssociatedOwnerGroup/users\?' (Ans 200 @{ value = @(@{ Id = 12; Title = 'Doe, John'; LoginName = 'i:0#.f|membership|john.doe@contoso.com'; PrincipalType = 1 }) })
    Add-Rule '/_api/web\?\$select=' (Ans 200 @{ Title = 'A web'; Language = 1033; RegionalSettings = @{ TimeZone = @{ Id = 4; Description = '(UTC+01:00) Amsterdam' } } })
}

# ------------------------------------------------------------ temp deployment
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('mgg-runner-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$cfgDir = Join-Path $tmp 'config'; $colDir = Join-Path $tmp 'collectors'; $logDir = Join-Path $tmp 'logs'
foreach ($d in $cfgDir, (Join-Path $cfgDir 'setups'), $colDir, $logDir) { $null = New-Item -ItemType Directory -Force -Path $d }
$cfgPath = Join-Path $cfgDir 'mgg.json'
$dbPath = Join-Path $tmp 'data\mgg.db'
$visitFeeds = 'spo-site-owners', 'spo-site-propertybag', 'spo-site-web'
foreach ($n in 'graph-users', 'spo-sites', 'powerbi-workspaces' + $visitFeeds) { Copy-Item (Join-Path $root "collectors\$n.ps1") $colDir }
# A visit collector without HTTP: one row per item in Test_VisitA; for site c also a row the sink must refuse.
[IO.File]::WriteAllText((Join-Path $colDir 'test-visit.ps1'), @'
<#mgg
name: test-visit
shape: visit
connector: spo
cadenceMinutes: 60
tables: Test_VisitA, Test_VisitB
keys: SELECT WebUrl AS ItemKey FROM Spo_Site_Current WHERE IsPersonalSite = 0
description: Test collector of Test-Runner.ps1.
#>
param($Item, $Context)
Write-MggRow -Table Test_VisitA -Row @{ SiteUrl = $Item.key; Attempt = $Item.attempt; Tenant = $Context.tenant.name; Marker = $Context.settings.marker }
if ($Item.key -like '*/sites/c') { Write-MggRow -Table Test_VisitB -Row @{ 'bad-column' = 1 } }
'@, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $cfgDir 'setups\own.csv'), "SetupName,Source,PropertyKey,OutputName`r`ncontoso,spo-propertybag,Contoso_Class,ContosoClass`r`n", [Text.UTF8Encoding]::new($false))

$cert = $null; $held = $null; $db = $null
function Q([string]$Sql, $Parameters = @{}) {
    # a second connection, opened and closed around the query (the runner is not running then)
    $s = Open-MggStore -Path $dbPath -DriverPath $driver
    try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $Parameters) } finally { Close-MggStore -Store $s }
}
function Run-Mgg([hashtable]$P = @{}, [string]$Config = $cfgPath) {
    $out = & $runner -ConfigPath $Config @P *>&1 | Out-String
    @{ code = $LASTEXITCODE; out = $out }
}
function Loads([string]$Feed) { , (Q 'SELECT LoadId, Status, "Rows", ItemsTotal, ItemsDone, ItemsFailed, Error FROM "Load" WHERE Feed = @f ORDER BY LoadId' @{ f = $Feed }) }
function Items([string]$Feed) { , (Q 'SELECT ItemKey, Status, Attempts, LastLoadId, Present, Error FROM VisitItem WHERE Feed = @f ORDER BY ItemKey' @{ f = $Feed }) }

try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-runner-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    $cfg = [ordered]@{
        tenantName = 'contoso'
        auth = @{ tenantId = '22222222-2222-2222-2222-222222222222'; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        database = '..\data\mgg.db'                                             # relative to the config file
        userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        runner = @{ maxItemsPerPass = 500; pollSeconds = 60; keepDays = 30 }
        paths = @{ collectors = $colDir; logs = $logDir; driver = $driver }
        connectors = @{ graph = $one; spo = $one; powerbi = $one }
        pivots = @(@{ view = 'Spo_SitePropertyBag_Wide'; sourceTable = 'Spo_SitePropertyBag_Current'; keyColumns = @('SiteId', 'SiteUrl'); nameColumn = 'PropertyKey'; valueColumn = 'PropertyValue'; setupSource = 'spo-propertybag' })
        collectors = @{ 'test-visit' = @{ marker = 'from-config' } }
    }
    [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))

    # ------------------------------------------------------------ E: configuration errors
    Reset-Mock
    $r = Run-Mgg -Config (Join-Path $cfgDir 'missing.json')
    Check 'E1 config file not found: exit 2, no HTTP' ($r.code -eq 2 -and $r.out -match 'config file not found' -and $global:MggT.Calls.Count -eq 0) "code=$($r.code) $($r.out)"
    $badCfg = Join-Path $cfgDir 'bad.json'; [IO.File]::WriteAllText($badCfg, '{ "tenantName": ')
    $r = Run-Mgg -Config $badCfg
    Check 'E1 config file that is not JSON: exit 2' ($r.code -eq 2 -and $r.out -match 'not valid JSON') "code=$($r.code) $($r.out)"
    $noDb = Join-Path $cfgDir 'nodb.json'; [IO.File]::WriteAllText($noDb, (@{ tenantName = 'contoso'; auth = $cfg.auth } | ConvertTo-Json))
    $r = Run-Mgg -Config $noDb
    Check 'E1 config without database: exit 2' ($r.code -eq 2 -and $r.out -match "'database' is missing") "code=$($r.code) $($r.out)"
    Check 'E1 none of these created the database' (-not (Test-Path $dbPath))

    # ------------------------------------------------------------ P1: the site sweep fails, the visit feeds wait
    Reset-Mock; Add-SweepRules -NoSites
    Add-Rule 'sites/getAllSites' (Ans 500 'boom')
    $r = Run-Mgg
    Check 'P1 a failed sweep: exit 1' ($r.code -eq 1) "code=$($r.code) $($r.out)"
    $lu = Loads 'graph-users'; $lp = Loads 'powerbi-workspaces'; $ls = Loads 'spo-sites'
    Check 'P1 graph-users and powerbi-workspaces are Complete with their rows' ($lu.Count -eq 1 -and $lu[0].Status -eq 'Complete' -and $lu[0].Rows -eq 2 -and $lp.Count -eq 1 -and $lp[0].Status -eq 'Complete' -and $lp[0].Rows -eq 1) "users=$($lu[0].Status)/$($lu[0].Rows) powerbi=$($lp[0].Status)/$($lp[0].Rows)"
    Check 'P1 spo-sites is Failed with the error' ($ls.Count -eq 1 -and $ls[0].Status -eq 'Failed' -and $ls[0].Error) "$($ls[0].Status) $($ls[0].Error)"
    $waiting = @($visitFeeds + 'test-visit' | Where-Object { $r.out -match "INFO waiting feed=$_ " })
    Check 'P1 every visit feed waits: its keys source does not exist yet' ($waiting.Count -eq 4) "waiting=$($waiting -join ',') $($r.out)"
    Check 'P1 a waiting feed starts no load, has no items and makes no call' ((Q 'SELECT LoadId FROM "Load" WHERE Feed LIKE ''spo-site-%'' OR Feed = ''test-visit''').Count -eq 0 -and
        (Q 'SELECT ItemKey FROM VisitItem').Count -eq 0 -and (Calls 'sharepoint\.com').Count -eq 0)
    Check 'P1 the Entra_User_Current view shows the rows of the complete load' ((Q 'SELECT Id FROM Entra_User_Current').Count -eq 2)
    $hm = Q 'SELECT Feed, Connector, ApiHost, LoadId, SUM(Requests) AS Calls, SUM(Ok2xx) AS Ok FROM HttpMinute GROUP BY Feed, Connector, ApiHost, LoadId ORDER BY Feed'
    Check 'P1 the HTTP record is written at the end of each feed: graph-users, powerbi-workspaces and spo-sites, one call each, under the feed and its load' ($hm.Count -eq 3 -and @($hm | Where-Object { $_.Feed -eq 'graph-users' -and $_.ApiHost -eq 'graph.microsoft.com' -and $_.Calls -eq 1 -and $_.Ok -eq 1 -and $_.LoadId -gt 0 }).Count -eq 1 -and
        @($hm | Where-Object { $_.Feed -eq 'spo-sites' -and $_.Calls -eq 1 -and $_.Ok -eq 0 }).Count -eq 1) ($hm | ConvertTo-Json -Compress)
    $hmText = (Q 'SELECT * FROM HttpMinute') | ConvertTo-Json -Compress -Depth 4
    Check 'P1 the HTTP record holds no URL, user name or token' ($hmText -notmatch 'jane|getAllSites|tok-secret|https?:|/v1\.0') $hmText
    $feeds = Q 'SELECT Name, Shape, Connector, CadenceMinutes, MaxAttempts, KeysSql, Enabled FROM Feed ORDER BY Name'
    Check 'P1 all seven collectors are registered as feeds, from their headers' ($feeds.Count -eq 7 -and @($feeds | Where-Object { $_.Name -eq 'spo-site-web' -and $_.Shape -eq 'visit' -and $_.Connector -eq 'spo' -and $_.CadenceMinutes -eq 10080 -and $_.KeysSql -like 'from Spo_Site_Current select WebUrl*' }).Count -eq 1) "feeds=$($feeds.Count)"

    # ------------------------------------------------------------ P2: next pass, sites arrive, visits run, -MaxItems 2
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $r = Run-Mgg @{ MaxItems = 2 }
    Check 'P2 the next pass is clean: exit 0, no unexpected call' ($r.code -eq 0 -and $global:MggT.Unexpected -eq 0) "code=$($r.code) unexpected=$($global:MggT.Unexpected) $($r.out)"
    Check 'P2 sweeps that are not due do not run again (no /users, no /admin/groups call)' ((Calls 'graph\.microsoft\.com/v1\.0/users').Count -eq 0 -and (Calls 'admin/groups').Count -eq 0 -and (Loads 'graph-users').Count -eq 1)
    $ls = Loads 'spo-sites'
    Check 'P2 spo-sites has no complete load, so it runs: Complete, 4 rows' ($ls.Count -eq 2 -and $ls[1].Status -eq 'Complete' -and $ls[1].Rows -eq 4) "$($ls[-1].Status)/$($ls[-1].Rows)"
    $firstVisitCall = CallIndex 'contoso\.sharepoint\.com/sites/'
    $minVisitLoad = (Q 'SELECT MIN(LoadId) AS L FROM "Load" WHERE Feed LIKE ''spo-site-%'' OR Feed = ''test-visit''')[0].L
    Check 'P2 sweeps run before visits (call order and load order)' ((CallIndex 'getAllSites') -ge 0 -and $firstVisitCall -gt (CallIndex 'getAllSites') -and $minVisitLoad -gt $ls[1].LoadId) "sites=$(CallIndex 'getAllSites') visit=$firstVisitCall"
    foreach ($f in $visitFeeds) {
        $it = Items $f; $l = Loads $f
        Check "P2 ${f}: ran on this pass; keys = the 3 team sites; -MaxItems 2 leaves one Queued" ($it.Count -eq 3 -and @($it | Where-Object Status -eq 'Done').Count -eq 2 -and @($it | Where-Object Status -eq 'Queued').Count -eq 1 -and
            @($it | Where-Object { $_.ItemKey -like '*-my.sharepoint.com*' }).Count -eq 0 -and $l.Count -eq 1 -and $l[0].ItemsTotal -eq 2 -and $l[0].ItemsDone -eq 2 -and $l[0].Status -eq 'Complete') (($it | ForEach-Object { "$($_.ItemKey)=$($_.Status)" }) -join ' ')
    }
    $it = Items 'spo-site-web'
    Check 'P2 the oldest due items went first (a, b); c was not touched' ($it[0].Status -eq 'Done' -and $it[1].Status -eq 'Done' -and $it[2].Status -eq 'Queued' -and $null -eq $it[2].LastLoadId -and (Calls '/sites/c/').Count -eq 0)

    # ------------------------------------------------------------ P3: plain pass, the rest runs
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $r = Run-Mgg
    Check 'P3 NC without -MaxItems the remaining item runs: exit 0' ($r.code -eq 0 -and $global:MggT.Unexpected -eq 0 -and (Calls 'getAllSites').Count -eq 0) "code=$($r.code) $($r.out)"
    foreach ($f in $visitFeeds) {
        $it = Items $f; $l = Loads $f
        Check "P3 ${f}: all three items Done, the second load held one item" (@($it | Where-Object Status -eq 'Done').Count -eq 3 -and $l.Count -eq 2 -and $l[1].ItemsTotal -eq 1 -and $l[1].Status -eq 'Complete') (($it | ForEach-Object { "$($_.ItemKey)=$($_.Status)" }) -join ' ')
    }
    $web = Q 'SELECT SiteUrl, State, SiteId, Language, _LoadId, _ItemKey FROM Spo_SiteWeb_Current ORDER BY SiteUrl'
    Check 'P3 Spo_SiteWeb_Current: one row per site, the deleted site is a row (State = Deleted)' ($web.Count -eq 3 -and $web[0].State -eq 'Active' -and $web[0].SiteId -eq $guid.a -and $web[0].Language -eq 1033 -and $web[1].State -eq 'Deleted' -and $web[2].State -eq 'Active') (($web | ForEach-Object { "$($_.SiteUrl)=$($_.State)" }) -join ' ')
    $it = Items 'spo-site-web'
    $joined = @($web | Where-Object { $row = $_; @($it | Where-Object { $_.ItemKey -eq $row._ItemKey -and $_.LastLoadId -eq $row._LoadId }).Count -eq 1 })
    Check 'P3 rows and item state belong together: every current row is of its item''s LastLoadId' ($joined.Count -eq 3)
    $own = Q 'SELECT Role, Login FROM Spo_SiteOwner_Current ORDER BY SiteUrl, Role'
    Check 'P3 Spo_SiteOwner_Current: an admin and an owner for each of the two active sites' ($own.Count -eq 4 -and @($own | Where-Object Role -eq 'SiteAdmin').Count -eq 2 -and @($own | Where-Object Role -eq 'OwnersGroup').Count -eq 2) "rows=$($own.Count)"
    $bag = Q 'SELECT SiteUrl, PropertyKey, PropertyValue FROM Spo_SitePropertyBag_Current ORDER BY SiteUrl, PropertyKey'
    Check 'P3 Spo_SitePropertyBag_Current: every key and value of both active sites' ($bag.Count -eq 4 -and @($bag | Where-Object { $_.PropertyKey -eq 'vti_other' -and $_.PropertyValue -eq 'SOMETHING-ELSE' }).Count -eq 1) "rows=$($bag.Count)"

    # visit item rows and item state commit together (test-visit: site c writes a row the sink refuses)
    $it = Items 'test-visit'; $l = Loads 'test-visit'
    $ta = Q 'SELECT _ItemKey, SiteUrl, Attempt, Tenant, Marker, _LoadId FROM Test_VisitA ORDER BY _ItemKey'
    Check 'T1 items a and b: Done, with their rows, $Context.tenant and $Context.settings from the config' (@($it | Where-Object { $_.Status -eq 'Done' -and $_.ItemKey -notlike '*/c' }).Count -eq 2 -and $ta.Count -eq 2 -and
        $ta[0]._ItemKey -eq "$sp/a" -and $ta[0].Attempt -eq 1 -and $ta[0].Tenant -eq 'contoso' -and $ta[0].Marker -eq 'from-config' -and $ta[0]._LoadId -eq ($it | Where-Object ItemKey -eq "$sp/a").LastLoadId) "rows=$($ta.Count)"
    $c = @($it | Where-Object { $_.ItemKey -eq "$sp/c" })[0]
    Check 'T1 item c: the refused row fails the item (Queued, Attempts 1, error stored, never Done)' ($c.Status -eq 'Queued' -and $c.Attempts -eq 1 -and $null -eq $c.LastLoadId -and $c.Error -match 'bad-column') "$($c.Status) attempts=$($c.Attempts) $($c.Error)"
    Check 'T1 item c: the row written before the refused one was rolled back with it' (@($ta | Where-Object { $_._ItemKey -eq "$sp/c" }).Count -eq 0 -and (Q 'SELECT name FROM sqlite_master WHERE name = ''Test_VisitB''').Count -eq 0)
    Check 'T1 a load with an item that ended Error is Partial; the others of the feed are Complete' ($l.Count -eq 2 -and $l[0].Status -eq 'Complete' -and $l[1].Status -eq 'Partial' -and $l[1].ItemsFailed -eq 1) (($l | ForEach-Object { $_.Status }) -join ',')
    Check 'T1 the item error is logged' ($r.out -match "WARN item-error feed=test-visit item=$([regex]::Escape("$sp/c")) outcome=Error")

    # ------------------------------------------------------------ V: the pivot view
    $cols = @((Q "SELECT name FROM pragma_table_info('Spo_SitePropertyBag_Wide') ORDER BY cid") | ForEach-Object { [string]$_.name })
    $standard = @(Import-Csv (Join-Path $root 'setups\propertybag.standard.csv') | ForEach-Object { $_.OutputName })
    $missing = @($standard | Where-Object { $cols -notcontains $_ })
    Check 'V1 the pivot view exists after a pass: key columns first' ($cols.Count -ge 2 -and $cols[0] -eq 'SiteId' -and $cols[1] -eq 'SiteUrl') ($cols -join ',')
    Check 'V1 it has every standard column of setups\propertybag.standard.csv' ($standard.Count -gt 0 -and $missing.Count -eq 0) "missing=$($missing -join ',')"
    Check 'V1 and the deployment''s own column from config\setups' ($cols -contains 'ContosoClass' -and $cols.Count -eq $standard.Count + 3) "columns=$($cols.Count)"
    Check 'V1 NC a key without a setup row is not a column' ($cols -notcontains 'vti_other')
    $wide = Q 'SELECT SiteId, SiteUrl, GroupId, ContosoClass, NoCrawl FROM Spo_SitePropertyBag_Wide ORDER BY SiteUrl'
    Check 'V1 one row per site with the values in their columns' ($wide.Count -eq 2 -and $wide[0].SiteUrl -eq "$sp/a" -and $wide[0].GroupId -eq $groupA -and $wide[0].ContosoClass -eq 'Internal' -and $null -eq $wide[0].NoCrawl -and $wide[1].NoCrawl -eq 'true') "rows=$($wide.Count)"

    # ------------------------------------------------------------ N: nothing due
    $before = (Q 'SELECT COUNT(*) AS N FROM "Load"')[0].N
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $r = Run-Mgg
    Check 'N1 a pass with nothing due: exit 0, no call, no new load' ($r.code -eq 0 -and $global:MggT.Calls.Count -eq 0 -and (Q 'SELECT COUNT(*) AS N FROM "Load"')[0].N -eq $before) "code=$($r.code) calls=$($global:MggT.Calls.Count)"

    # ------------------------------------------------------------ F: -Feed, and a failed sweep keeps the previous load current
    Reset-Mock; Add-SiteRules
    $many = @(1..600 | ForEach-Object { @{ id = "contoso.sharepoint.com,$([guid]::NewGuid()),11111111-0000-0000-0000-000000000000"; webUrl = "$sp/new$_"; displayName = "New $_"; isPersonalSite = $false } })
    Add-Rule 'getAllSites\?page=2' (Ans 500 'boom')
    Add-Rule 'sites/getAllSites\?' (Ans 200 @{ value = $many; '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/sites/getAllSites?page=2' })
    $r = Run-Mgg @{ Feed = 'spo-sites' }
    $ls = Loads 'spo-sites'
    Check 'F1 -Feed spo-sites runs it although it is not due; the second page fails: exit 1, load Failed' ($r.code -eq 1 -and (Calls 'getAllSites').Count -eq 2 -and $ls.Count -eq 3 -and $ls[2].Status -eq 'Failed') "code=$($r.code) loads=$($ls.Count) $($ls[-1].Status)"
    Check 'F1 -Feed runs only that feed' ((Calls 'sharepoint\.com/sites').Count -eq 0 -and (Calls 'graph\.microsoft\.com/v1\.0/users').Count -eq 0)
    $cur = Q 'SELECT WebUrl, _LoadId FROM Spo_Site_Current ORDER BY WebUrl'
    Check 'F1 the previous complete load stays current: the same 4 sites, none of the new ones' ($cur.Count -eq 4 -and @($cur | Where-Object { $_._LoadId -ne $ls[1].LoadId }).Count -eq 0 -and @($cur | Where-Object { $_.WebUrl -like '*/new*' }).Count -eq 0) "rows=$($cur.Count)"
    $landed = (Q 'SELECT COUNT(*) AS N FROM Spo_Site WHERE _LoadId = @l' @{ l = $ls[2].LoadId })[0].N
    Check 'F1 NC the failed load did write rows (the first 500 were flushed): the view hides them, they are not absent' ($landed -eq 500) "landed=$landed"
    Check 'F1 the visit keys are unchanged by the failed sweep' ((Q 'SELECT ItemKey FROM VisitItem WHERE Feed = ''spo-site-web'' AND Present = 1').Count -eq 3)

    Reset-Mock
    $r = Run-Mgg @{ Feed = 'no-such-feed' }
    Check 'F2 -Feed with an unknown name: exit 2, nothing runs' ($r.code -eq 2 -and $r.out -match 'no such collector' -and $global:MggT.Calls.Count -eq 0) "code=$($r.code)"

    Reset-Mock; Add-SiteRules
    Add-Rule 'sites/getAllSites\?' (Ans 200 @{ value = @((Site 'a'), (Site 'c'), (Site 'w')) })
    $r = Run-Mgg @{ Feed = 'spo-sites' }
    $cur = Q 'SELECT WebUrl FROM Spo_Site_Current ORDER BY WebUrl'
    Check 'F3 a later complete load replaces it: a, c, w' ($r.code -eq 0 -and $cur.Count -eq 3 -and (($cur | ForEach-Object { $_.WebUrl }) -join ',') -eq "$sp/a,$sp/c,$sp/w") "code=$($r.code) rows=$($cur.Count)"

    # ------------------------------------------------------------ H: throttling ends a visit feed for the pass
    Reset-Mock
    Add-Rule '/sites/w/_api/site\?' (Ans 429 'slow down' @{ 'Retry-After' = '600' })
    $r = Run-Mgg
    $w = @((Items 'spo-site-owners') | Where-Object { $_.ItemKey -eq "$sp/w" })[0]
    $b = @((Items 'spo-site-owners') | Where-Object { $_.ItemKey -eq "$sp/b" })[0]
    Check 'H1 a new key is queued, a key that is gone is no longer present' ($null -ne $w -and $b.Present -eq 0)
    Check 'H1 throttled for 600 s: the item is Queued again, no attempt consumed, no sleep, exit 0' ($r.code -eq 0 -and $w.Status -eq 'Queued' -and $w.Attempts -eq 0 -and $w.Error -and $global:MggT.Sleeps.Count -eq 0) "code=$($r.code) $($w.Status) attempts=$($w.Attempts)"
    Check 'H1 the connector is left alone for the rest of the pass: one call in all' ((Calls 'sharepoint\.com').Count -eq 1 -and $r.out -match 'WARN throttle feed=spo-site-owners' -and $r.out -match 'WARN throttle feed=spo-site-propertybag .*action=skipped') "calls=$((Calls 'sharepoint\.com').Count) $($r.out)"

    # ------------------------------------------------------------ L: single instance, -List, log
    $before = (Q 'SELECT COUNT(*) AS N FROM "Load"')[0].N
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $held = [IO.File]::Open("$dbPath.lock", [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $r = Run-Mgg
    Check 'L1 a second runner while the lock is held: exit 3, no call, no load' ($r.code -eq 3 -and $r.out -match 'already running' -and $global:MggT.Calls.Count -eq 0) "code=$($r.code) $($r.out)"
    $r2 = Run-Mgg @{ List = $true }
    Check 'L1 -List works while another runner holds the lock: exit 0, feeds shown, nothing runs' ($r2.code -eq 0 -and $r2.out -match 'spo-site-propertybag' -and $r2.out -match 'graph-users' -and $global:MggT.Calls.Count -eq 0) "code=$($r2.code) $($r2.out)"
    $held.Dispose(); $held = $null
    Check 'L1 neither started a load' ((Q 'SELECT COUNT(*) AS N FROM "Load"')[0].N -eq $before)
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $r = Run-Mgg
    Check 'L1 NC with the lock released the runner runs: exit 0; the item that was skipped is visited, the throttled one waits its 600 s' ($r.code -eq 0 -and (Calls '/sites/w/_api/site').Count -eq 2 -and @((Items 'spo-site-web') | Where-Object { $_.ItemKey -eq "$sp/w" -and $_.Status -eq 'Done' }).Count -eq 1) "code=$($r.code) $($r.out)"

    $logs = @(Get-ChildItem $logDir -Filter 'mgg-*.log')
    $lines = @($logs | ForEach-Object { Get-Content $_.FullName } | Where-Object { $_ })
    $odd = @($lines | Where-Object { $_ -notmatch '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ (INFO|WARN|ERROR) (start|feed|load|item-error|waiting|throttle|pivot|index|purge|stop|lock)( \S.*)?$' })
    Check 'L2 log file logs\mgg-<yyyyMMdd>.log: every line is <utc> <LEVEL> <event> key=value' ($logs.Count -ge 1 -and $logs[0].Name -match '^mgg-\d{8}\.log$' -and $lines.Count -gt 20 -and $odd.Count -eq 0) "lines=$($lines.Count) odd=$($odd | Select-Object -First 2)"
    $events = @($lines | ForEach-Object { ($_ -split ' ')[2] } | Select-Object -Unique)
    Check 'L2 the events start, feed, load, item-error, waiting, throttle, pivot, purge, stop all occur' (@('start', 'feed', 'load', 'item-error', 'waiting', 'throttle', 'pivot', 'purge', 'stop' | Where-Object { $events -notcontains $_ }).Count -eq 0) ($events -join ',')
    $all = ($lines -join "`n")
    Check 'L2 no token, no thumbprint in the log' ($global:MggT.Tokens -gt 0 -and $all -notmatch 'tok-secret' -and $all -notmatch 'Bearer' -and $all -notmatch $cert.Thumbprint)
    Check 'L2 the purge ran once (once a day), not on every pass' (@($lines | Where-Object { $_ -match ' INFO purge ' }).Count -eq 1 -or $logs.Count -gt 1)
    Check 'L3 the database is where the config says, relative to the config file; the lock file is gone after the run (it is deleted on close)' ((Test-Path $dbPath) -and -not (Test-Path "$dbPath.lock"))

    # ------------------------------------------------------------ Q: run requests, console settings, stale stop key (docs\console.md)
    function Meta-Do([scriptblock]$Do) { $ms = Open-MggStore -Path $dbPath -DriverPath $driver; try { & $Do $ms } finally { Close-MggStore -Store $ms } }
    function Meta-Get([string]$Key) { $r = Q 'SELECT "Value" AS V FROM Meta WHERE "Key" = @k' @{ k = $Key }; if ($r.Count) { $r[0].V } else { $null } }
    $null = Q "UPDATE ""Load"" SET StartedUtc = '2000-01-01T00:00:00Z' WHERE Feed = 'powerbi-workspaces'"       # powerbi-workspaces is due
    Meta-Do { param($ms)
        $null = Set-MggRunRequest -Store $ms -Feed 'graph-users'                                                  # not due: asked for
        $null = Set-MggRunRequest -Store $ms -Feed 'test-visit'
        Set-MggRunRequest -Store $ms -Feed 'spo-sites' | Out-Null; $null = Remove-MggRunRequest -Store $ms -Feed 'spo-sites'
        Set-MggMeta -Store $ms -Key 'RunRequest:no-such-collector' -Value '2025-01-01T00:00:00Z'
        Set-MggMeta -Store $ms -Key 'StopRequest' -Value '2000-01-01T00:00:00Z'                                    # older than the runner that starts now
        Set-MggFeedSetting -Store $ms -Feed 'test-visit' -Settings @{ marker = 'from-console' }
    }
    $nUsers = (Loads 'graph-users').Count; $nPower = (Loads 'powerbi-workspaces').Count; $nSites = (Loads 'spo-sites').Count; $nVisit = (Loads 'test-visit').Count
    Reset-Mock; Add-SweepRules; Add-SiteRules
    $r = Run-Mgg
    Check 'Q1 run requests: the requested feed that was not due ran (a sweep and a visit feed)' ($r.code -eq 0 -and (Loads 'graph-users').Count -eq $nUsers + 1 -and (Loads 'test-visit').Count -eq $nVisit + 1 -and (Calls 'graph\.microsoft\.com/v1\.0/users').Count -ge 1) "code=$($r.code) $($r.out)"
    Check 'Q1 a feed that was due ran as well: a request does not exclude the others' ((Loads 'powerbi-workspaces').Count -eq $nPower + 1)
    Check 'Q1 a feed that was neither due nor requested did not run' ((Loads 'spo-sites').Count -eq $nSites -and (Calls 'getAllSites').Count -eq 0)
    Check 'Q1 the request keys are deleted once the feeds were attempted, also the one for a collector that does not exist' ($null -eq (Meta-Get 'RunRequest:graph-users') -and $null -eq (Meta-Get 'RunRequest:test-visit') -and $null -eq (Meta-Get 'RunRequest:no-such-collector'))
    Check 'Q1 the log says the feeds were requested' ($r.out -match 'INFO feed name=graph-users action=run-request' -and $r.out -match 'INFO feed name=test-visit action=run-request')
    $lastLoad = (Loads 'test-visit')[-1]
    $mk = Q 'SELECT DISTINCT Marker FROM Test_VisitA WHERE _LoadId = @l' @{ l = $lastLoad.LoadId }
    Check 'Q2 the requested visit feed was forced: all its items ran' ($lastLoad.ItemsTotal -eq 3) "items=$($lastLoad.ItemsTotal)"
    Check 'Q2 the collector got the config settings with the console''s laid over them (marker from-console, not from-config)' ($mk.Count -eq 1 -and $mk[0].Marker -eq 'from-console') "markers=$(($mk | ForEach-Object { $_.Marker }) -join ',')"
    Check 'Q3 a stop key older than the runner is deleted at start and not obeyed: the pass ran to the end' ($null -eq (Meta-Get 'StopRequest') -and $lastLoad.ItemsTotal -eq 3 -and $r.out -notmatch 'reason=requested')
    Check 'Q3 the runner record (Meta Runner) is cleared when the runner ends' ($null -eq (Meta-Get 'Runner'))
    Meta-Do { param($ms) Set-MggFeedSetting -Store $ms -Feed 'test-visit' -Settings @{}; $null = Set-MggRunRequest -Store $ms -Feed 'test-visit' }
    $r = Run-Mgg
    $mk = Q 'SELECT DISTINCT Marker FROM Test_VisitA WHERE _LoadId = @l' @{ l = (Loads 'test-visit')[-1].LoadId }
    Check 'Q2 after the console settings are cleared the collector gets the config settings again' ($mk.Count -eq 1 -and $mk[0].Marker -eq 'from-config') "markers=$(($mk | ForEach-Object { $_.Marker }) -join ',')"
    Meta-Do { param($ms) Set-MggMeta -Store $ms -Key 'Setting:test-visit' -Value 'not json at all'; $null = Set-MggRunRequest -Store $ms -Feed 'test-visit' }
    $r = Run-Mgg
    Check 'Q2 broken stored settings are ignored with a log line; the feed still runs on the config settings' ($r.code -eq 0 -and $r.out -match 'action=settings-ignored' -and (Q 'SELECT DISTINCT Marker FROM Test_VisitA WHERE _LoadId = @l' @{ l = (Loads 'test-visit')[-1].LoadId })[0].Marker -eq 'from-config') $r.out
    Meta-Do { param($ms) $null = Remove-MggMeta -Store $ms -Key 'Setting:test-visit' }

    # ------------------------------------------------------------ B: time budget of visit feeds, order of the pass, -Feed with commas
    # Own deployment (config, collectors, database). The clock of the budget is faked: every item moves it 10 minutes, so nothing sleeps.
    $bTmp = Join-Path $tmp 'budget'; $bCol = Join-Path $bTmp 'collectors'; $bDb = Join-Path $bTmp 'data\bud.db'; $bCfg = Join-Path $bTmp 'bud.json'
    $null = New-Item -ItemType Directory -Force -Path $bCol
    function New-BudgetVisit([string]$Name, [int]$Keys, [string]$Table) {
        $sel = (1..$Keys | ForEach-Object { "SELECT '$Name-k$_' AS ItemKey" }) -join ' UNION ALL '
        [IO.File]::WriteAllText((Join-Path $bCol "$Name.ps1"), @"
<#mgg
name: $Name
shape: visit
connector: graph
cadenceMinutes: 600
tables: $Table
keys: $sel
#>
param(`$Item, `$Context)
if (`$null -ne `$global:MggVisited) { `$global:MggVisited.Add("`$(`$Context.feed):`$(`$Item.key)") }
if (`$null -ne `$global:MggFake) { `$global:MggFake = `$global:MggFake.AddMinutes(10) }
Write-MggRow -Table $Table -Row @{ k = `$Item.key }
"@, [Text.UTF8Encoding]::new($false))
    }
    New-BudgetVisit 'bud-a' 6 'Bud_A'; New-BudgetVisit 'bud-b' 1 'Bud_B'; New-BudgetVisit 'bud-c' 1 'Bud_C'
    [IO.File]::WriteAllText((Join-Path $bCol 'zz-sweep.ps1'), @'
<#mgg
name: zz-sweep
shape: sweep
connector: graph
cadenceMinutes: 600
tables: Bud_S
#>
param($Item, $Context)
$global:MggVisited.Add('zz-sweep')
Write-MggRow -Table Bud_S -Row @{ x = 1 }
'@, [Text.UTF8Encoding]::new($false))
    $global:MggVisited = [System.Collections.Generic.List[string]]::new()
    $global:MggFake = [datetime]::new(2030, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    $global:MggClockUtc = { $global:MggFake }
    function Write-BudgetConfig([hashtable]$Top = @{}, [hashtable]$Collectors = @{}) {
        $c = [ordered]@{}
        foreach ($k in $cfg.Keys) { if ($k -notin 'pivots', 'collectors', 'database', 'paths') { $c[$k] = $cfg[$k] } }
        $c['database'] = $bDb; $c['paths'] = @{ collectors = $bCol; logs = $logDir; driver = $driver }; $c['collectors'] = $Collectors
        foreach ($k in $Top.Keys) { $c[$k] = $Top[$k] }
        [IO.File]::WriteAllText($bCfg, ($c | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    }
    function QB([string]$Sql, $Parameters = @{}) { $s = Open-MggStore -Path $bDb -DriverPath $driver; try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $Parameters) } finally { Close-MggStore -Store $s } }
    function RunB([hashtable]$P = @{}) { $global:MggVisited.Clear(); Run-Mgg $P $bCfg }
    function LastLoadB([string]$Feed) { $l = QB 'SELECT * FROM "Load" WHERE Feed = @f ORDER BY LoadId DESC LIMIT 1' @{ f = $Feed }; $l[0] }
    function Visited([string]$Prefix) { @($global:MggVisited | Where-Object { $_ -like "$Prefix*" }).Count }

    # B1: visitBudgetMinutes 25: three items (0, 10 and 20 minutes used, the fourth would start at 30); the next pass takes the rest
    Reset-Mock
    Write-BudgetConfig @{ visitBudgetMinutes = 25 }
    $r = RunB @{ Feed = 'bud-a' }
    $l = LastLoadB 'bud-a'
    Check 'B1 budget 25 min: three items, the load is Complete like a -MaxItems stop, exit 0' ($r.code -eq 0 -and (Visited 'bud-a') -eq 3 -and $l.Status -eq 'Complete' -and $l.ItemsTotal -eq 3 -and $l.ItemsDone -eq 3) "code=$($r.code) visited=$(Visited 'bud-a') $($l.Status) $($r.out)"
    Check 'B1 the log line says ended=budget, the run line says the budget' ($r.out -match 'INFO load feed=bud-a .*ended=budget' -and $r.out -match 'action=run .*budgetMinutes=25') $r.out
    $r = RunB
    $l = LastLoadB 'bud-a'
    Check 'B1 the next pass resumes with the items that are left (and only those): three more, no ended' ($r.code -eq 0 -and (Visited 'bud-a') -eq 3 -and $l.ItemsTotal -eq 3 -and $r.out -notmatch 'ended=budget') "visited=$(Visited 'bud-a') $($r.out)"
    Check 'B1 after two passes every item was visited exactly once' ((QB "SELECT COUNT(*) AS N FROM VisitItem WHERE Feed = 'bud-a' AND Status = 'Done'")[0].N -eq 6 -and (QB 'SELECT COUNT(*) AS N FROM Bud_A')[0].N -eq 6 -and (QB 'SELECT COUNT(DISTINCT k) AS N FROM Bud_A')[0].N -eq 6)
    Check 'B1 the view of the visit feed shows all six' ((QB 'SELECT COUNT(*) AS N FROM Bud_A_Current')[0].N -eq 6)

    # B2: precedence. -Feed makes every item due, so each case starts with six due items. A budget of m minutes allows ceil(m / 10) items.
    function Items-With([hashtable]$Top, [hashtable]$Collectors, [hashtable]$Cli, $Console = $null) {
        Write-BudgetConfig $Top $Collectors
        $s = Open-MggStore -Path $bDb -DriverPath $driver
        try { if ($Console) { Set-MggFeedSetting -Store $s -Feed 'bud-a' -Settings $Console } else { Set-MggFeedSetting -Store $s -Feed 'bud-a' -Settings @{} } } finally { Close-MggStore -Store $s }
        $a = @{ Feed = 'bud-a' }; foreach ($k in $Cli.Keys) { $a[$k] = $Cli[$k] }
        $r = RunB $a
        @{ n = (Visited 'bud-a'); code = $r.code; out = $r.out }
    }
    $x = Items-With @{ visitBudgetMinutes = 25 } @{} @{}
    Check 'B2 visitBudgetMinutes alone: 25 minutes = 3 items' ($x.n -eq 3 -and $x.code -eq 0) "n=$($x.n)"
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 45 } } @{}
    Check 'B2 collectors.<name>.budgetMinutes wins over the top-level value: 45 minutes = 5 items' ($x.n -eq 5) "n=$($x.n)"
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 45 } } @{ BudgetMinutes = 15 }
    Check 'B2 -BudgetMinutes wins over both: 15 minutes = 2 items' ($x.n -eq 2 -and $x.out -match 'INFO start .*budgetMinutes=15') "n=$($x.n)"
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 45 } } @{ BudgetMinutes = 0 }
    Check 'B2 -BudgetMinutes 0 means no limit and wins as well: 6 items' ($x.n -eq 6 -and $x.out -notmatch 'ended=budget') "n=$($x.n)"
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 0 } } @{}
    Check 'B2 budgetMinutes 0 of a collector means no limit for that feed: 6 items' ($x.n -eq 6) "n=$($x.n)"
    $x = Items-With @{} @{} @{}
    Check 'B2 no budget anywhere: no limit, 6 items, no ended=budget' ($x.n -eq 6 -and $x.out -notmatch 'ended=budget')
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 45 } } @{} @{ budgetMinutes = 15 }
    Check 'B2 the console''s settings overlay (Meta Setting:<feed>) carries budgetMinutes like any setting: it wins over the config, 2 items' ($x.n -eq 2) "n=$($x.n)"
    $x = Items-With @{} @{} @{ BudgetMinutes = 35 } @{ budgetMinutes = 15 }
    Check 'B2 -BudgetMinutes wins over the console overlay: 35 minutes = 4 items' ($x.n -eq 4) "n=$($x.n)"
    $x = Items-With @{ visitBudgetMinutes = 25 } @{ 'bud-a' = @{ budgetMinutes = 'soon' } } @{}
    Check 'B2 a value that is not a whole number is logged and ignored: the top-level 25 applies, 3 items' ($x.n -eq 3 -and $x.out -match 'action=budget-ignored') "n=$($x.n) $($x.out)"
    $r = RunB @{ Feed = 'bud-a'; BudgetMinutes = -1 }
    Check 'B2 -BudgetMinutes -1: exit 2, nothing runs' ($r.code -eq 2 -and $global:MggVisited.Count -eq 0) "code=$($r.code)"
    $x = Items-With @{ visitBudgetMinutes = 1 } @{} @{}
    Check 'B2 a budget smaller than one item: the first item is done (the check is between items), then the feed ends: 1 item' ($x.n -eq 1) "n=$($x.n)"

    # B3: order of a pass. Sweeps before visits (zz-sweep sorts last by name); visits by the start of their last load, oldest first
    # (bud-c never loaded, bud-b long ago, bud-a recently). Everything is due.
    Remove-Item $bDb, "$bDb.lock" -ErrorAction SilentlyContinue
    Write-BudgetConfig
    $s = Open-MggStore -Path $bDb -DriverPath $driver
    try {
        foreach ($f in 'bud-a', 'bud-b') { $null = Invoke-MggNonQuery -Store $s -Sql 'INSERT INTO "Load" (Feed, Status, StartedUtc, "Rows") VALUES (@f, ''Complete'', @t, 0)' -Parameters @{ f = $f; t = $(if ($f -eq 'bud-a') { '2029-12-31T00:00:00Z' } else { '2029-01-01T00:00:00Z' }) } }
    } finally { Close-MggStore -Store $s }
    $r = RunB
    $first = @($global:MggVisited | Where-Object { $_ -notlike 'bud-a:*' -or $_ -like '*k1' })
    Check 'B3 pass order: sweep first, then the visit that waited longest: zz-sweep, bud-c, bud-b, bud-a' ($r.code -eq 0 -and ($first -join ',') -eq 'zz-sweep,bud-c:bud-c-k1,bud-b:bud-b-k1,bud-a:bud-a-k1') "$($global:MggVisited -join ',')"
    $null = QB "UPDATE VisitItem SET DueUtc = '2000-01-01T00:00:00Z'"
    $null = QB "UPDATE ""Load"" SET StartedUtc = '2029-06-01T00:00:00Z' WHERE Feed = 'bud-c'"
    $null = QB "UPDATE ""Load"" SET StartedUtc = '2029-03-01T00:00:00Z' WHERE Feed = 'bud-a'"
    $null = QB "UPDATE ""Load"" SET StartedUtc = '2029-09-01T00:00:00Z' WHERE Feed = 'bud-b'"
    $r = RunB
    Check 'B3 the order follows the last load again, so slices rotate: bud-a, bud-c, bud-b' ((@($global:MggVisited | Where-Object { $_ -like '*k1' }) -join ',') -eq 'bud-a:bud-a-k1,bud-c:bud-c-k1,bud-b:bud-b-k1') "$($global:MggVisited -join ',')"
    $null = QB "UPDATE VisitItem SET DueUtc = '2000-01-01T00:00:00Z'"
    $r = RunB @{ Feed = 'bud-b, zz-sweep,bud-c' }
    Check 'B3 -Feed keeps the given order (not sweeps first): bud-b, zz-sweep, bud-c' ((@($global:MggVisited) -join ',') -eq 'bud-b:bud-b-k1,zz-sweep,bud-c:bud-c-k1') "$($global:MggVisited -join ',') code=$($r.code) $($r.out)"

    # B4: -Feed a,b,c arrives as one string from pwsh -File: split on commas, trim
    $null = QB "UPDATE VisitItem SET DueUtc = '2000-01-01T00:00:00Z'"
    $r = RunB @{ Feed = 'bud-c,bud-b' }
    Check 'B4 -Feed "a,b" (one string): both run, in the given order, nothing else' ($r.code -eq 0 -and (@($global:MggVisited) -join ',') -eq 'bud-c:bud-c-k1,bud-b:bud-b-k1') "$($global:MggVisited -join ',') $($r.out)"
    $r = RunB @{ Feed = 'bud-c,no-such' }
    Check 'B4 an unknown name inside the list is reported by name: exit 2' ($r.code -eq 2 -and $r.out -match 'no such collector: no-such' -and $global:MggVisited.Count -eq 0) $r.out
    $r = RunB @{ Feed = @('bud-b', 'bud-c') }
    Check 'B4 -Feed given as a real array still works' ($r.code -eq 0 -and (@($global:MggVisited) -join ',') -eq 'bud-b:bud-b-k1,bud-c:bud-c-k1') "$($global:MggVisited -join ',')"
    # the real command line: a child process, where pwsh -File hands "-Feed a,b" over as one string
    $null = QB "UPDATE VisitItem SET DueUtc = '2000-01-01T00:00:00Z'"
    $nb = (QB 'SELECT COUNT(*) AS N FROM "Load"')[0].N
    $out = & pwsh -NoProfile -File $runner -ConfigPath $bCfg -Feed 'bud-c,bud-b' 2>&1 | Out-String
    $ran = QB 'SELECT Feed FROM "Load" WHERE LoadId > (SELECT MAX(LoadId) - 2 FROM "Load") ORDER BY LoadId'
    Check 'B4 pwsh -File ... -Feed bud-c,bud-b: exit 0, exactly those two feeds ran, in that order' ($LASTEXITCODE -eq 0 -and (QB 'SELECT COUNT(*) AS N FROM "Load"')[0].N -eq $nb + 2 -and (($ran | ForEach-Object { $_.Feed }) -join ',') -eq 'bud-c,bud-b' -and $out -match 'feeds=bud-c,bud-b') "code=$LASTEXITCODE $out"

    # ------------------------------------------------------------ H: hosts (the Host table, hosts.allowed)
    $hDir = Join-Path $tmp 'hosts'; $hCol = Join-Path $hDir 'collectors'; $hLog = Join-Path $hDir 'logs'; $hDb = Join-Path $hDir 'data\mgg.db'
    foreach ($d in $hCol, $hLog, (Join-Path $hDir 'config')) { $null = New-Item -ItemType Directory -Force -Path $d }
    [IO.File]::WriteAllText((Join-Path $hCol 'host-sweep.ps1'), @'
<#mgg
name: host-sweep
shape: sweep
connector: graph
cadenceMinutes: 1
tables: Host_Sweep
description: Test collector of Test-Runner.ps1 (hosts); makes no call.
#>
param($Item, $Context)
Write-MggRow -Table Host_Sweep -Row @{ Id = 1 }
'@, [Text.UTF8Encoding]::new($false))
    $machine = [Environment]::MachineName
    function HostCfg($Allowed) {
        $c = [ordered]@{ tenantName = 'contoso'; auth = $cfg.auth; database = '..\data\mgg.db'; runner = @{ pollSeconds = 1 }; paths = @{ collectors = $hCol; logs = $hLog; driver = $driver } }
        if ($null -ne $Allowed) { $c['hosts'] = @{ allowed = @($Allowed) } }
        $f = Join-Path $hDir ('config\mgg-' + [guid]::NewGuid().ToString('N').Substring(0, 6) + '.json')
        [IO.File]::WriteAllText($f, ($c | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false)); $f
    }
    function HQ([string]$Sql, $P = @{}) { $s = Open-MggStore -Path $hDb -DriverPath $driver; try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $P) } finally { Close-MggStore -Store $s } }
    function HLog { if (Test-Path $hLog) { (@(Get-ChildItem -LiteralPath $hLog -File | ForEach-Object { [IO.File]::ReadAllText($_.FullName) })) -join "`n" } else { '' } }
    function HLoads { [int](HQ 'SELECT COUNT(*) AS N FROM "Load" WHERE Feed = ''host-sweep''')[0].N }
    function SetHost([string]$Name, [bool]$On) { $s = Open-MggStore -Path $hDb -DriverPath $driver; try { $null = Set-MggHost -Store $s -Name $Name -Enabled $On -ChangedBy 'test' } finally { Close-MggStore -Store $s } }

    $c1 = HostCfg @('OTHER-HOST', 'CONTOSO-APP-9')
    $r = Run-Mgg -Config $c1
    Check 'H1 hosts.allowed does not name this machine: the runner refuses to start with exit 4 and says why; nothing runs, no database is made' ($r.code -eq 4 -and $r.out -match 'not in hosts\.allowed' -and $r.out -match [regex]::Escape($machine) -and -not (Test-Path $hDb)) "code=$($r.code) $($r.out)"
    $r = Run-Mgg -Config (HostCfg @($machine.ToLowerInvariant()))
    Check 'H1 hosts.allowed names this machine (compared without regard to case): it runs; the host is registered, included' ($r.code -eq 0 -and (HLoads) -eq 1 -and (HQ 'SELECT Name, Enabled FROM "Host"')[0].Enabled -eq 1 -and (HQ 'SELECT Name FROM "Host"')[0].Name -ceq $machine) "code=$($r.code) $($r.out)"
    $r = Run-Mgg -Config (HostCfg @())
    Check 'H1 an empty allow-list: any host may run (today''s behaviour)' ($r.code -eq 0) "code=$($r.code) $($r.out)"
    $r = Run-Mgg -Config (HostCfg $null)
    Check 'H1 no hosts key at all: any host may run' ($r.code -eq 0) "code=$($r.code) $($r.out)"
    Check 'H2 a runner registers its host at start and touches LastSeenUtc at each pass' ((HQ 'SELECT FirstSeenUtc, LastSeenUtc FROM "Host"')[0].LastSeenUtc -ge (HQ 'SELECT FirstSeenUtc FROM "Host"')[0].FirstSeenUtc -and (HQ 'SELECT 1 FROM "Host"').Count -eq 1)

    # an excluded host: one log line, nothing collected, nothing failed
    $n0 = HLoads; $before = (HQ 'SELECT LastSeenUtc FROM "Host"')[0].LastSeenUtc
    SetHost $machine $false
    Start-Sleep -Milliseconds 0
    $logBefore = (HLog).Length
    $r = Run-Mgg -Config (HostCfg $null)
    $newLog = (HLog).Substring($logBefore)
    Check 'H3 an excluded host: exit 0, no load at all, so nothing is recorded as failed' ($r.code -eq 0 -and (HLoads) -eq $n0 -and (HQ 'SELECT 1 FROM "Load" WHERE Status = ''Failed''').Count -eq 0) "code=$($r.code) $($r.out)"
    Check 'H3 it logs exactly one line saying the host is excluded' ((@([regex]::Matches($newLog, '(?m)^\S+ INFO host name=\S+ action=excluded ')).Count) -eq 1 -and $newLog -notmatch ' ERROR ') $newLog
    Check 'H3 the runner record is cleared at the end, as for any run' ($null -eq (HQ 'SELECT "Value" FROM Meta WHERE "Key" = ''Runner''')[0].Value)
    $r = Run-Mgg @{ Feed = 'host-sweep' } -Config (HostCfg $null)
    Check 'H3 a run asked for by name (-Feed) on an excluded host is refused with that reason: exit 5, nothing runs' ($r.code -eq 5 -and $r.out -match 'excluded from data collection' -and (HLoads) -eq $n0) "code=$($r.code) $($r.out)"

    # loop mode: excluded at the start, included while the loop runs: work resumes without a restart; the exclusion is logged once
    $global:MggT.OnSleep = $null
    $t0 = [datetime]::UtcNow; $global:MggHState = @{ included = $false; stopped = $false; during = $null }
    $global:MggT.OnSleep = {
        $st = $global:MggHState
        $age = ([datetime]::UtcNow - $t0).TotalSeconds
        if (-not $st.included -and $age -gt 2.6) { $st.during = (HLoads); SetHost $machine $true; $st.included = $true }
        elseif ($st.included -and -not $st.stopped -and (HLoads) -gt $n0) { $s = Open-MggStore -Path $hDb -DriverPath $driver; try { Set-MggMeta -Store $s -Key 'StopRequest' -Value ([datetime]::UtcNow.ToString('o')) } finally { Close-MggStore -Store $s }; $st.stopped = $true }
        elseif ($age -gt 20) { $st.stopped = $true; $s = Open-MggStore -Path $hDb -DriverPath $driver; try { Set-MggMeta -Store $s -Key 'StopRequest' -Value 'x' } finally { Close-MggStore -Store $s } }
    }
    SetHost $machine $false
    $null = HQ 'UPDATE "Load" SET StartedUtc = @a, EndedUtc = @a WHERE Feed = ''host-sweep''' @{ a = '2000-01-01T00:00:00Z' }      # the feed is due again
    $logBefore = (HLog).Length
    $r = Run-Mgg @{ Loop = $true; PollSeconds = 1 } -Config (HostCfg $null)
    $global:MggT.OnSleep = $null
    $newLog = (HLog).Substring($logBefore)
    Check 'H4 loop mode: while the host is excluded the loop polls again and collects nothing; the line "excluded" is logged once however many polls' ($global:MggHState.during -eq $n0 -and @([regex]::Matches($newLog, 'action=excluded ')).Count -eq 1) "during=$($global:MggHState.during) n0=$n0 $newLog"
    Check 'H4 including the host resumes work at the next poll, with no restart: a load is made in the same process, and "included" is logged' ($global:MggHState.included -and (HLoads) -gt $n0 -and $newLog -match 'action=included' -and $r.code -eq 0) "loads=$(HLoads) n0=$n0 code=$($r.code) $newLog"
    Check 'H4 the load made after the inclusion is on this host' ((HQ 'SELECT Host FROM "Load" WHERE Feed = ''host-sweep'' ORDER BY LoadId DESC LIMIT 1')[0].Host -ceq $machine)
    Check 'H4 the resumed run was not recorded as failed' ((HQ 'SELECT 1 FROM "Load" WHERE Status = ''Failed''').Count -eq 0)
    $null = HQ 'DELETE FROM Meta WHERE "Key" = ''StopRequest'''
    # ------------------------------------------------------------ a visit feed that is switched off (graph-site-app-grants, off by default)
    # It makes no call and writes no row, and its items end Done. The run log says ONCE per load that it is switched off (the collector says it on every item), and such a load is not a
    # completed collection: it does not allow the daily purge. Control: the same feed switched on lands rows, says nothing of the kind, and the purge runs.
    $oTmp = Join-Path $tmp 'off'; $oCol = Join-Path $oTmp 'collectors'; $oDb = Join-Path $oTmp 'data\off.db'; $oCfg = Join-Path $oTmp 'off.json'
    $null = New-Item -ItemType Directory -Force -Path $oCol
    Copy-Item (Join-Path $root 'collectors\graph-site-app-grants.ps1') $oCol
    $siteA = 'aaaaaaaa-0000-0000-0000-00000000000a'; $siteB = 'bbbbbbbb-0000-0000-0000-00000000000b'
    [IO.File]::WriteAllText((Join-Path $oCol 'zz-sites.ps1'), @"
<#mgg
name: zz-sites
shape: sweep
connector: graph
cadenceMinutes: 600
tables: Spo_Site
#>
param(`$Item, `$Context)
Write-MggRow -Table Spo_Site -Row @{ SiteId = '$siteA'; IsPersonalSite = 0 }
Write-MggRow -Table Spo_Site -Row @{ SiteId = '$siteB'; IsPersonalSite = 0 }
"@, [Text.UTF8Encoding]::new($false))
    function Write-OffConfig([hashtable]$Collectors = @{}) {
        $c = [ordered]@{}
        foreach ($k in $cfg.Keys) { if ($k -notin 'pivots', 'collectors', 'database', 'paths') { $c[$k] = $cfg[$k] } }
        $c['database'] = $oDb; $c['paths'] = @{ collectors = $oCol; logs = $logDir; driver = $driver }; $c['collectors'] = $Collectors
        [IO.File]::WriteAllText($oCfg, ($c | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    }
    function QO([string]$Sql, $Parameters = @{}) { $s = Open-MggStore -Path $oDb -DriverPath $driver; try { , @(Invoke-MggQuery -Store $s -Sql $Sql -Parameters $Parameters) } finally { Close-MggStore -Store $s } }
    function Clear-OffPurgeDay { $s = Open-MggStore -Path $oDb -DriverPath $driver; try { $null = Remove-MggMeta -Store $s -Key 'LastPurgeUtc' } finally { Close-MggStore -Store $s } }
    function Get-OffPurgeDay { $s = Open-MggStore -Path $oDb -DriverPath $driver; try { Get-MggMeta -Store $s -Key 'LastPurgeUtc' } finally { Close-MggStore -Store $s } }
    Reset-Mock; Write-OffConfig
    $r = Run-Mgg @{ Feed = 'zz-sites' } $oCfg
    Check 'SO0 setup: the sites feed lands two sites and, being a completed collection, lets the daily purge run' ($r.code -eq 0 -and $r.out -match ' INFO purge ' -and [int](QO 'SELECT COUNT(*) AS N FROM Spo_Site')[0].N -eq 2) $r.out
    Clear-OffPurgeDay; Reset-Mock
    $r = Run-Mgg @{ Feed = 'graph-site-app-grants' } $oCfg
    $l = (QO 'SELECT * FROM "Load" WHERE Feed = @f ORDER BY LoadId DESC LIMIT 1' @{ f = 'graph-site-app-grants' })[0]
    $offLines = @($r.out -split "`r?`n" | Where-Object { $_ -match 'action=note' -and $_ -match 'graph-site-app-grants is switched off' })
    Check 'SO1 switched off (the default): exit 0, no call to a site, both items Done, no row landed' ($r.code -eq 0 -and (Calls '/sites/').Count -eq 0 -and $global:MggT.Unexpected -eq 0 -and $l.ItemsTotal -eq 2 -and $l.ItemsDone -eq 2 -and $r.out -match 'INFO load feed=graph-site-app-grants .*rows=0') "calls=$((Calls '/sites/').Count) $($r.out)"
    Check 'SO2 the run log says that the feed is switched off, once for the load and not once per item' ($offLines.Count -eq 1 -and $offLines[0] -match ' INFO feed name=graph-site-app-grants ') ($offLines -join ' | ')
    Check 'SO3 a load of a feed that is switched off is not a completed collection: no purge line, no purge day recorded' ($r.out -notmatch ' INFO purge ' -and $null -eq (Get-OffPurgeDay)) $r.out
    Reset-Mock
    foreach ($sid in $siteA, $siteB) { Add-Rule "/sites/$sid\?" (Ans 200 @{ id = "contoso.sharepoint.com,$sid,11111111-0000-0000-0000-000000000000"; webUrl = "https://contoso.sharepoint.com/sites/$($sid.Substring(0, 1))" }) }
    Add-Rule '/sites/[0-9a-f-]+/permissions' (Ans 200 @{ value = @(@{ id = 'grant-1'; roles = @('read'); grantedToIdentitiesV2 = @(@{ application = @{ id = 'app-1'; displayName = 'Contoso App' } }) }) })
    Write-OffConfig @{ 'graph-site-app-grants' = @{ enabled = $true } }
    $r = Run-Mgg @{ Feed = 'graph-site-app-grants' } $oCfg
    Check 'SO4 control: the same feed switched on reads both sites, lands a grant for each, says nothing about being switched off, and the purge runs' ($r.code -eq 0 -and [int](QO 'SELECT COUNT(*) AS N FROM Spo_SiteAppGrant')[0].N -eq 2 -and (Calls '/permissions').Count -eq 2 -and $r.out -notmatch 'is switched off' -and $r.out -match ' INFO purge ' -and $null -ne (Get-OffPurgeDay)) $r.out
}
finally {
    if ($held) { $held.Dispose() }
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep -ErrorAction SilentlyContinue
    if ($cert) {
        # New-SelfSignedCertificate can leave a copy in the intermediate store as well.
        foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue }
    }
    Remove-Variable MggT, MggClockUtc, MggFake, MggVisited, MggHState -Scope Global -ErrorAction SilentlyContinue
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
