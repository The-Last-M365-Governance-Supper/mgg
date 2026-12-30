# Test-PowerBiCollectors.ps1 - the four Power BI admin feeds: powerbi-published-to-web, powerbi-shared-to-org, powerbi-capacities, powerbi-scan.
# Run through Invoke-MggCollectorItem with captured rows. No tenant call is possible: the real src\lib\Mgg.Http.psm1 runs with Invoke-WebRequest,
# Invoke-RestMethod and Start-Sleep replaced by global functions (the scripted answers are matched by address regex, in the order they were added).
# Covers: paging by continuation, the sharer as the owner of the link (an absent mail), the shape checks, zero rows after rows (not accepted), a scan group that fails
# and succeeds on retry (complete), a group that keeps failing and a group that times out (partial: the load does not end Complete, the previous one stays current),
# the POST pin (the scan request is the only POST, the HTTP module refuses a POST that is not marked, the security test pin has negative controls), pacing.
# All names, ids and mails are invented. Exit code = number of failures.
Set-StrictMode -Off
Import-Module (Join-Path (Split-Path -Parent $PSScriptRoot) 'src\lib\Mgg.Runtime.psm1') -DisableNameChecking
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { $script:pass++; Write-Host "PASS  $Name" } else { $script:fail++; Write-Host "FAIL  $Name  $Detail" -ForegroundColor Red }
}
$cert = $null

$global:MggT = @{ Calls = [System.Collections.Generic.List[object]]::new(); Rules = [System.Collections.Generic.List[object]]::new()
                  Sleeps = [System.Collections.Generic.List[double]]::new(); Unexpected = 0; Tokens = 0 }
function global:Get-MggTestAnswer([string]$Uri, [string]$Method) {
    $c = $global:MggT
    $c.Calls.Add(@{ Uri = $Uri; Method = $Method })
    foreach ($r in $c.Rules) {
        if ($Uri -notmatch $r.Pattern) { continue }
        if ($r.Method -and $r.Method -ne $Method) { continue }
        $i = [math]::Min($r.Hits, $r.Answers.Count - 1); $r.Hits++
        $an = $r.Answers[$i]
        $content = if ($an.Body -is [string]) { $an.Body } elseif ($null -ne $an.Body) { $an.Body | ConvertTo-Json -Depth 20 -Compress } else { $null }
        return @{ Status = [int]$an.Status; Content = $content; Headers = $(if ($an.Headers) { $an.Headers } else { @{} }) }
    }
    $c.Unexpected++
    @{ Status = 599; Content = "no rule for $Method $Uri"; Headers = @{} }
}
function Reset-Mock { $c = $global:MggT; $c.Calls.Clear(); $c.Rules.Clear(); $c.Sleeps.Clear(); $c.Unexpected = 0; Reset-MggHttpState }
function Add-Rule([string]$Pattern, $Answers, [string]$Method = '') { $global:MggT.Rules.Add(@{ Pattern = $Pattern; Answers = @($Answers); Hits = 0; Method = $Method }) }
function Ans([int]$Status, $Body = $null, $Headers = $null) { @{ Status = $Status; Body = $Body; Headers = $Headers } }
function Calls([string]$Pattern, [string]$Method = '') { , @($global:MggT.Calls | Where-Object { $_.Uri -match $Pattern -and (-not $Method -or $_.Method -eq $Method) }) }

Import-Module (Join-Path $root 'src\lib\Mgg.Http.psm1') -Force -DisableNameChecking
function global:Invoke-RestMethod { param($Uri, $Method, $Body, $TimeoutSec, $ContentType) $global:MggT.Tokens++; @{ access_token = "tok-$($global:MggT.Tokens)"; expires_in = 3600 } }
function global:Start-Sleep { param($Seconds, $Milliseconds) $global:MggT.Sleeps.Add([double]$Seconds + [double]$Milliseconds / 1000) }
function global:Invoke-WebRequest {
    param($Uri, $Method = 'GET', $Headers, $Body, $ContentType, $TimeoutSec, $UserAgent, [switch]$SkipHttpErrorCheck)
    $a = Get-MggTestAnswer ([string]$Uri) ([string]$Method)
    [pscustomobject]@{ StatusCode = $a.Status; Content = $a.Content; Headers = $a.Headers }
}

$names = 'powerbi-published-to-web', 'powerbi-shared-to-org', 'powerbi-capacities', 'powerbi-scan'
$collectors = @{}
foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph', 'spo', 'powerbi' }
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$script:flushed = 0
function Run-Collector([string]$Name, [scriptblock]$Rules, [hashtable]$Settings = @{}) {
    Reset-Mock
    & $Rules
    $script:flushed = 0; $script:fr = @{}
    $ctx = @{ tenant = $tenant; feed = $Name; loadId = 1; settings = $Settings }
    $res = Invoke-MggCollectorItem -Collector $collectors[$Name] -Item $null -Context $ctx -FlushAt 1 -OnFlush { param($t, $r) $script:flushed += @($r).Count; if (-not $script:fr.ContainsKey($t)) { $script:fr[$t] = [System.Collections.Generic.List[object]]::new() }; $script:fr[$t].AddRange([object[]]@($r)) }
    # every row the run handed to the store, flushed (FlushAt 1: all of them) or not; a run that did not end Done has none
    foreach ($t in @($res.rows.Keys)) { $res.rows[$t] = [object[]]$(if ($res.outcome -eq 'Done') { @(@($script:fr[$t]) + @($res.rows[$t]) | Where-Object { $null -ne $_ }) } else { @() }) }
    $res
}
function Info($r) { "outcome=$($r.outcome) error=$($r.error) unexpected=$($global:MggT.Unexpected)" }
function Gid([int]$n) { 'aaaaaaaa-0000-0000-0000-{0:D12}' -f $n }

try {
    $cert = New-SelfSignedCertificate -Subject 'CN=mgg-powerbi-test' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\CurrentUser\My -NotAfter ([datetime]::Now.AddDays(1)) -KeyExportPolicy NonExportable
    $one = @{ retries = 0; backoffSeconds = @(1); defaultCooldownSeconds = 60; maxThrottleWaitSeconds = 120 }
    Initialize-MggHttp -Config @{
        tenantName = 'contoso'; userAgent = 'NONISV|ORG|mgg-test/1.0'; httpTimeoutSeconds = 30
        auth = @{ tenantId = $tenant.id; clientId = '11111111-1111-1111-1111-111111111111'; thumbprint = $cert.Thumbprint }
        connectors = @{ graph = $one; spo = $one; powerbi = $one }
    }

    # ============================================================ L: the two widely shared lists (same code, own endpoint, own table)
    $lists = @(
        @{ Name = 'powerbi-published-to-web'; Path = 'widelySharedArtifacts/publishedToWeb'; Other = 'linksSharedToWholeOrganization'; Table = 'PowerBi_PublishedToWeb'; Exposure = 'Internet'; ShareType = 'PublishToWeb' }
        @{ Name = 'powerbi-shared-to-org'; Path = 'widelySharedArtifacts/linksSharedToWholeOrganization'; Other = 'publishedToWeb'; Table = 'PowerBi_SharedToOrg'; Exposure = 'Organisation'; ShareType = 'Link' })
    foreach ($L in $lists) {
        $n = $L.Name; $t = $L.Table; $p = [regex]::Escape($L.Path)
        $base = "https://api.powerbi.com/v1.0/myorg/admin/$($L.Path)"
        $ent = {
            param($i, $sharer)
            $e = [ordered]@{ artifactId = (Gid $i); displayName = "Report $i"; artifactType = 'Report'; accessRight = 'Read'; shareType = $L.ShareType }
            if ($sharer) { $e['sharer'] = $sharer }
            $e
        }
        $jane = @{ displayName = 'Jane Invented'; emailAddress = 'jane@contoso.example'; identifier = 'jane@contoso.example'; graphId = (Gid 900); principalType = 'User'; userType = 'Member' }
        $gone = @{ displayName = 'Former Person'; identifier = (Gid 901); principalType = 'User' }                 # no mail: a deleted account or a guest

        # L1 two pages by the continuation address of the answer
        $r = Run-Collector $n {
            Add-Rule "$p\?continuationToken=" (Ans 200 @{ artifactAccessEntities = @(& $ent 3 $jane) })
            Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @((& $ent 1 $jane), (& $ent 2 $gone)); continuationUri = "$base`?continuationToken='LDEsMTAwMDAwLDA%3D'"; continuationToken = 'LDEsMTAwMDAwLDA%3D' })
        }
        $rows = $r.rows[$t]
        Check "L1 $n paging by the continuation address: Done, three rows over two pages, two calls" ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and (Calls $p).Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
        Check "L1 $n the second call is the address the answer gave" ((Calls $p)[1].Uri -eq "$base`?continuationToken='LDEsMTAwMDAwLDA%3D'") ((Calls $p)[1].Uri)
        Check "L1 $n columns: artifact id, name, kind, access right, share type, exposure" ($rows[0]['ArtifactId'] -eq (Gid 1) -and $rows[0]['ArtifactName'] -eq 'Report 1' -and $rows[0]['ArtifactType'] -eq 'Report' -and $rows[0]['AccessRight'] -eq 'Read' -and $rows[0]['ShareType'] -eq $L.ShareType -and $rows[0]['Exposure'] -eq $L.Exposure)
        Check "L1 $n the sharer is the owner of the link: identifier, graph id, name, mail, principal type" ($rows[0]['SharerIdentifier'] -eq 'jane@contoso.example' -and $rows[0]['SharerGraphId'] -eq (Gid 900) -and $rows[0]['SharerDisplayName'] -eq 'Jane Invented' -and $rows[0]['SharerMail'] -eq 'jane@contoso.example' -and $rows[0]['SharerPrincipalType'] -eq 'User')
        Check "L2 $n a sharer without a mail: identifier kept, mail empty, the row is there" ($rows[1]['SharerIdentifier'] -eq (Gid 901) -and $null -eq $rows[1]['SharerMail'] -and $rows[1]['SharerDisplayName'] -eq 'Former Person')
        Check "L2 $n the rows leave nothing out: no row of this list is written to the other table" ($r.rows.Keys.Count -eq 1)

        # L3 a token only: the own address with the token
        $r = Run-Collector $n {
            Add-Rule "$p\?continuationToken=TOK2" (Ans 200 @{ artifactAccessEntities = @(& $ent 2 $jane) })
            Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $jane); continuationToken = 'TOK2' })
        }
        Check "L3 $n a token without an address: the token is sent on the own endpoint" ($r.outcome -eq 'Done' -and $r.rows[$t].Count -eq 2 -and (Calls $p)[1].Uri -eq "$base`?continuationToken=TOK2") (Info $r)
        # L4 an address that names the other endpoint is not followed; the token is used
        $r = Run-Collector $n {
            Add-Rule "$p\?continuationToken=TOK2" (Ans 200 @{ artifactAccessEntities = @(& $ent 2 $jane) })
            Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $jane); continuationUri = "https://api.powerbi.com/v1.0/myorg/admin/widelySharedArtifacts/$($L.Other)?continuationToken=TOK2"; continuationToken = 'TOK2' })
        }
        Check "L4 $n an address that names the other list is not followed" ($r.outcome -eq 'Done' -and $r.rows[$t].Count -eq 2 -and (Calls $L.Other).Count -eq 0 -and $global:MggT.Unexpected -eq 0) (Info $r)
        # L5 a sharer that is absent altogether
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $null) }) }
        Check "L5 $n an item without a sharer is one row with an empty sharer" ($r.outcome -eq 'Done' -and $r.rows[$t].Count -eq 1 -and $null -eq $r.rows[$t][0]["SharerIdentifier"] -and $null -eq $r.rows[$t][0]['SharerPrincipalType']) (Info $r)

        # L6 zero rows: the collector does not fail on its own; the engine's shrink guard decides (checks G1 to G6)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @() }) }
        Check "L6 $n zero rows: the collector ends Done with no row (no zero-row failure of its own any more)" ($r.outcome -eq 'Done' -and $r.rows[$t].Count -eq 0 -and $script:flushed -eq 0) (Info $r)

        # L7 wrong shapes
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @{ artifactId = (Gid 1); displayName = 'x' } }) }
        Check "L7 $n an object where a list is expected is an error, not one row" ($r.outcome -eq 'Error' -and $r.rows[$t].Count -eq 0 -and $r.error -match 'not a list') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 '[{"artifactId":"x"},{"artifactId":"y"}]') }
        Check "L7 $n a bare array as the answer is an error (the HTTP layer refuses it, the load fails)" ($r.outcome -in 'Error', 'Fail' -and $r.error -match 'not a JSON object|JSON but not an object') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ value = @() }) }
        Check "L7 $n an answer without the list is an error" ($r.outcome -eq 'Error' -and $r.error -match 'no artifactAccessEntities') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @('text') }) }
        Check "L7 $n an entry that is not an object is an error" ($r.outcome -eq 'Error' -and $r.error -match 'not an object') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @(@{ displayName = 'x' }) }) }
        Check "L7 $n an entry without an artifact id is an error" ($r.outcome -eq 'Error' -and $r.error -match 'no artifactId') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @((& $ent 1 'just text')) }) }
        Check "L7 $n a sharer that is not an object is an error" ($r.outcome -eq 'Error' -and $r.error -match 'sharer') (Info $r)

        # L8 a later page fails: nothing was written, not even the first page
        $r = Run-Collector $n {
            Add-Rule "$p\?continuationToken=" (Ans 500 'boom')
            Add-Rule "$p`$" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $jane); continuationToken = 'T9' })
        }
        Check "L8 $n a failing second page: Error, no rows reached the store (the first page was not flushed)" ($r.outcome -eq 'Error' -and $script:flushed -eq 0 -and $r.rows[$t].Count -eq 0) (Info $r)
        # L9 the paging loop
        $r = Run-Collector $n { Add-Rule "$p" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $jane); continuationToken = 'SAME' }) }
        Check "L9 $n the same continuation twice ends the run with an error" ($r.outcome -eq 'Error' -and $r.error -match 'repeats') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p" (Ans 200 @{ artifactAccessEntities = @(& $ent 1 $jane); continuationToken = 'NEXT' }) } @{ maxPages = 1 }
        Check "L9 $n maxPages stops a run that pages on" ($r.outcome -eq 'Error' -and $r.error -match 'more than 1 pages') (Info $r)
        # L10 refusals of the service
        $r = Run-Collector $n { Add-Rule "$p" (Ans 403 '{"error":{"code":"Unauthorized"}}') }
        Check "L10 $n a 403 (the tenant setting is not on) is an Error with no rows" ($r.outcome -eq 'Error' -and $r.rows[$t].Count -eq 0 -and $r.error -match '403') (Info $r)
        $r = Run-Collector $n { Add-Rule "$p" (Ans 429 'slow' @{ 'Retry-After' = '900' }) }
        Check "L10 $n a throttling answer beyond the wait limit is Retry, nothing slept" ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 900 -and $global:MggT.Sleeps.Count -eq 0) (Info $r)
        # L11 header
        $c = $collectors[$n]
        Check "L11 $n header: sweep, powerbi, one own table, at most 3 indexes, VERIFY ON TENANT in the file" ($c.Shape -eq 'sweep' -and $c.Connector -eq 'powerbi' -and $c.Tables.Count -eq 1 -and $c.Tables[0] -eq $t -and @($c.Indexes).Count -le 3 -and [IO.File]::ReadAllText($c.Path) -match 'VERIFY ON TENANT')
        Check "L12 $n only GET calls: no POST in the run" (@($global:MggT.Calls | Where-Object Method -ne 'GET').Count -eq 0)
    }

    # ============================================================ C: capacities
    $capRows = @(@{ id = (Gid 11); displayName = 'Capacity Alpha'; sku = 'P1'; region = 'West Europe'; state = 'Active'; admins = @('admin@contoso.example'); capacityUserAccessRight = 'Admin'; tenantKeyId = (Gid 12) },
                 @{ id = (Gid 13); displayName = 'Capacity Beta'; sku = 'A2'; region = 'North Europe'; state = 'Suspended' })
    $r = Run-Collector 'powerbi-capacities' { Add-Rule 'admin/capacities' (Ans 200 @{ value = $capRows }) }
    Check 'C1 capacities: two rows with id, name, SKU, region, state' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_Capacity'].Count -eq 2 -and $r.rows['PowerBi_Capacity'][0]['CapacityId'] -eq (Gid 11) -and $r.rows['PowerBi_Capacity'][0]['Sku'] -eq 'P1' -and $r.rows['PowerBi_Capacity'][0]['Region'] -eq 'West Europe' -and $r.rows['PowerBi_Capacity'][1]['State'] -eq 'Suspended') (Info $r)
    Check 'C2 capacities: the administrators, the key and the user right are not kept' (@($r.rows['PowerBi_Capacity'][0].Keys | Where-Object { $_ -match 'Admin|Key|Right' }).Count -eq 0)
    $r = Run-Collector 'powerbi-capacities' { Add-Rule 'admin/capacities' (Ans 200 @{ value = @() }) }
    Check 'C3 capacities: zero rows ends Done with no row (the engine guard holds it after rows)' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_Capacity'].Count -eq 0) (Info $r)
    $r = Run-Collector 'powerbi-capacities' { Add-Rule 'admin/capacities' (Ans 200 @{ value = @('x') }) }
    Check 'C4 capacities: an entry that is not an object is an error' ($r.outcome -eq 'Error' -and $r.error -match 'not an object') (Info $r)
    $r = Run-Collector 'powerbi-capacities' { Add-Rule 'admin/capacities' (Ans 200 @{ value = @(@{ displayName = 'no id' }) }) }
    Check 'C4 capacities: an entry without an id is an error' ($r.outcome -eq 'Error' -and $r.error -match 'no id') (Info $r)
    $r = Run-Collector 'powerbi-capacities' {
        Add-Rule 'admin/capacities\?page2' (Ans 200 @{ value = @($capRows[1]) })
        Add-Rule 'admin/capacities$' (Ans 200 @{ value = @($capRows[0]); '@odata.nextLink' = 'https://api.powerbi.com/v1.0/myorg/admin/capacities?page2' }) }
    Check 'C5 capacities: a next link, if there is one, is followed' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_Capacity'].Count -eq 2) (Info $r)

    # ============================================================ S: the scan
    $w1 = Gid 101; $w2 = Gid 102; $w3 = Gid 103
    $scanOk = @{ settings = @{ groupSize = 2; pollSeconds = 5; pollTimeoutSeconds = 20; paceSeconds = 8 } }
    function Ws([string]$Id, [string]$Type = 'Workspace', $Extra = @{}) {
        $w = [ordered]@{ id = $Id; name = "Workspace $Id"; type = $Type; state = 'Active'; isOnDedicatedCapacity = $true; capacityId = (Gid 11)
            reports = @(@{ id = ($Id -replace '^aaaaaaaa', 'bbbbbbbb'); name = 'Report one'; reportType = 'PowerBIReport'; format = 'PBIR'; datasetId = ($Id -replace '^aaaaaaaa', 'cccccccc'); sensitivityLabel = @{ labelId = (Gid 700) }
                           createdBy = 'someone@contoso.example'; modifiedBy = 'someone@contoso.example'; users = @(@{ identifier = 'reader@contoso.example'; reportUserAccessRight = 'Read' }) })
            datasets = @(@{ id = ($Id -replace '^aaaaaaaa', 'cccccccc'); name = 'Model one'; configuredBy = 'owner@contoso.example'; targetStorageMode = 'Abf'; tables = @(@{ name = 'T'; columns = @(@{ name = 'c' }) }); expressions = @(@{ name = 'e'; expression = 'let x = 1 in x' }) })
            users = @(@{ identifier = 'owner@contoso.example'; graphId = (Gid 800); displayName = 'Owner Invented'; emailAddress = 'owner@contoso.example'; principalType = 'User'; groupUserAccessRight = 'Admin' },
                      @{ identifier = (Gid 801); displayName = 'Group Invented'; principalType = 'Group'; groupUserAccessRight = 'Viewer' }) }
        foreach ($k in $Extra.Keys) { $w[$k] = $Extra[$k] }
        $w
    }
    $idList = '[{"id":"' + $w1 + '"},{"id":"' + $w2 + '"},{"id":"' + $w3 + '"}]'
    $scanA = Gid 201; $scanB = Gid 202; $scanC = Gid 203
    function Scan-Status([string]$Id, $Answers) { Add-Rule "scanStatus/$Id" @($Answers | ForEach-Object { Ans 200 @{ id = $Id; status = $_ } }) }

    # S1 a complete run: two groups of at most two, one at a time
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA; status = 'NotStarted' }), (Ans 202 @{ id = $scanB; status = 'NotStarted' })) 'POST'
        Scan-Status $scanA @('Running', 'Succeeded'); Scan-Status $scanB @('Succeeded')
        Add-Rule "scanResult/$scanA" (Ans 200 @{ workspaces = @((Ws $w1), (Ws $w2 'PersonalGroup')) })
        Add-Rule "scanResult/$scanB" (Ans 200 @{ workspaces = @((Ws $w3 'Workspace' @{ isReadOnly = $true })) })
    } $scanOk.settings
    $WS = $r.rows['PowerBi_ScanWorkspace']; $RP = $r.rows['PowerBi_ScanReport']; $DS = $r.rows['PowerBi_ScanDataset']; $US = $r.rows['PowerBi_ScanWorkspaceUser']
    Check 'S1 scan: Done, 3 workspaces, 3 reports, 3 datasets, 6 workspace users' ($r.outcome -eq 'Done' -and $WS.Count -eq 3 -and $RP.Count -eq 3 -and $DS.Count -eq 3 -and $US.Count -eq 6 -and $global:MggT.Unexpected -eq 0) (Info $r)
    Check 'S1 scan: workspace columns (id, name, type, state, capacity, dedicated, read-only)' ($WS[0]['WorkspaceId'] -eq $w1 -and $WS[0]['Name'] -eq "Workspace $w1" -and $WS[0]['Type'] -eq 'Workspace' -and $WS[0]['State'] -eq 'Active' -and $WS[0]['CapacityId'] -eq (Gid 11) -and $WS[0]['IsOnDedicatedCapacity'] -eq $true -and $WS[2]['IsReadOnly'] -eq $true -and $null -eq $WS[0]['IsReadOnly'])
    Check 'S1 scan: a personal workspace is its own kind' ($WS[0]['Kind'] -eq 'Shared' -and $WS[1]['Kind'] -eq 'Personal' -and $WS[1]['Type'] -eq 'PersonalGroup')
    Check 'S1 scan: report columns (id, name, type, format, dataset id, workspace id, label id)' ($RP[0]['ReportId'] -eq ($w1 -replace '^aaaaaaaa', 'bbbbbbbb') -and $RP[0]['ReportType'] -eq 'PowerBIReport' -and $RP[0]['Format'] -eq 'PBIR' -and $RP[0]['DatasetId'] -eq ($w1 -replace '^aaaaaaaa', 'cccccccc') -and $RP[0]['WorkspaceId'] -eq $w1 -and $RP[0]['SensitivityLabelId'] -eq (Gid 700))
    Check 'S1 scan: owners and readers per workspace with their right; a group has no mail' ($US[0]['Identifier'] -eq 'owner@contoso.example' -and $US[0]['AccessRight'] -eq 'Admin' -and $US[0]['Mail'] -eq 'owner@contoso.example' -and $US[1]['AccessRight'] -eq 'Viewer' -and $US[1]['PrincipalType'] -eq 'Group' -and $null -eq $US[1]['Mail'] -and $US[1]['WorkspaceId'] -eq $w1)
    Check 'S1 scan: datasets carry the owner of the object and no schema, no expressions' ($DS[0]['ConfiguredBy'] -eq 'owner@contoso.example' -and $DS[0]['TargetStorageMode'] -eq 'Abf' -and @($DS[0].Keys | Where-Object { $_ -match 'Table|Column|Expression|Measure|Role|Source' }).Count -eq 0)
    Check 'S1 scan: nothing about who created or modified an item, and no per-report users' (@($RP[0].Keys | Where-Object { $_ -match 'By$|User|Modified' }).Count -eq 0 -and @($WS[0].Keys | Where-Object { $_ -match 'By$|Description' }).Count -eq 0)
    $info = (Calls 'getInfo' 'POST')
    Check 'S1 scan: two scan requests, each with at most two ids, the light scan and users requested' ($info.Count -eq 2 -and $info[0].Uri -match 'lineage=false' -and $info[0].Uri -match 'datasourceDetails=false' -and $info[0].Uri -match 'datasetSchema=false' -and $info[0].Uri -match 'datasetExpressions=false' -and $info[0].Uri -match 'getArtifactUsers=true')
    Check 'S1 scan: the list asks for personal workspaces too (one call)' ((Calls 'workspaces/modified').Count -eq 1 -and (Calls 'workspaces/modified')[0].Uri -match 'excludePersonalWorkspaces=false')
    Check 'S1 scan: one group at a time: the second request comes after the first result' ($true -and ($global:MggT.Calls | ForEach-Object { $_.Uri } | Where-Object { $_ -match 'getInfo|scanResult' } | ForEach-Object { if ($_ -match 'getInfo') { 'P' } else { 'R' } }) -join '' -eq 'PRPR')
    Check 'S1 scan: the status was polled until Succeeded, with a wait between the polls' ((Calls "scanStatus/$scanA").Count -eq 2 -and (Calls "scanStatus/$scanB").Count -eq 1)
    Check 'S1 scan: a pause before the second scan request (pacing 8 s)' (@($global:MggT.Sleeps | Where-Object { $_ -eq 8 }).Count -eq 1)
    Check 'S1 scan: only GET calls but the scan request; every POST goes to getInfo' (@($global:MggT.Calls | Where-Object { $_.Method -ne 'GET' -and $_.Uri -notmatch '/admin/workspaces/getInfo\?' }).Count -eq 0 -and @($global:MggT.Calls | Where-Object Method -eq 'POST').Count -eq 2)

    # S2 a group fails, then succeeds on the retry at the end: complete, no duplicate
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA }), (Ans 202 @{ id = $scanB }), (Ans 202 @{ id = $scanC })) 'POST'
        Scan-Status $scanA @('Failed'); Scan-Status $scanB @('Succeeded'); Scan-Status $scanC @('Succeeded')
        Add-Rule "scanResult/$scanB" (Ans 200 @{ workspaces = @((Ws $w3)) })
        Add-Rule "scanResult/$scanC" (Ans 200 @{ workspaces = @((Ws $w1), (Ws $w2)) })
    } $scanOk.settings
    Check 'S2 a group that failed and succeeds on the retry: the run is Done, each workspace once, the retried group last' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_ScanWorkspace'].Count -eq 3 -and @($r.rows['PowerBi_ScanWorkspace'] | ForEach-Object { $_['WorkspaceId'] } | Select-Object -Unique).Count -eq 3 -and $r.rows['PowerBi_ScanWorkspace'][0]['WorkspaceId'] -eq $w3) (Info $r)
    Check 'S2 three scan requests (two groups, one retried)' ((Calls 'getInfo' 'POST').Count -eq 3)
    Check 'S2 the rows of the failed attempt are not there twice: reports and users are one per workspace' ($r.rows['PowerBi_ScanReport'].Count -eq 3 -and $r.rows['PowerBi_ScanWorkspaceUser'].Count -eq 6)

    # S3 a group keeps failing: partial, nothing accepted
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA }), (Ans 202 @{ id = $scanB }), (Ans 202 @{ id = $scanC })) 'POST'
        Scan-Status $scanA @('Failed'); Scan-Status $scanC @('Failed'); Scan-Status $scanB @('Succeeded')
        Add-Rule "scanResult/$scanB" (Ans 200 @{ workspaces = @((Ws $w3)) })
    } $scanOk.settings
    Check 'S3 a group that keeps failing: the run is partial, not Done (the load does not end Complete)' ($r.outcome -eq 'Fail' -and $r.error -match 'partial' -and $r.error -match '1 of 2 groups') (Info $r)
    Check 'S3 partial: no row is handed to the store as a result of the run' ($r.rows['PowerBi_ScanWorkspace'].Count -eq 0 -and $r.rows['PowerBi_ScanReport'].Count -eq 0)
    Check 'S3 partial: the message says the previous complete scan stays current' ($r.error -match 'previous complete scan stays current')
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA })) 'POST'
        Scan-Status $scanA @('Failed')
    } $scanOk.settings
    Check 'S3 every group failing is "failed", not "partial"' ($r.outcome -eq 'Fail' -and $r.error -match 'failed\.' -and $r.error -notmatch 'partial') (Info $r)
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA }), (Ans 202 @{ id = $scanB }), (Ans 202 @{ id = $scanC })) 'POST'
        Scan-Status $scanA @('Failed'); Scan-Status $scanC @('Succeeded'); Scan-Status $scanB @('Succeeded')
        Add-Rule "scanResult/$scanB" (Ans 200 @{ workspaces = @((Ws $w3)) })
        Add-Rule "scanResult/$scanC" (Ans 200 @{ workspaces = @((Ws $w1), (Ws $w2)) })
    } @{ groupSize = 2; pollSeconds = 5; pollTimeoutSeconds = 20; paceSeconds = 0; retryPasses = 0 }
    Check 'S3 NC retryPasses 0: the failed group is not retried and the run is partial' ($r.outcome -eq 'Fail' -and $r.error -match 'partial' -and (Calls 'getInfo' 'POST').Count -eq 2) (Info $r)

    # S4 a group that never finishes: the poll stops at the time limit
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[{"id":"' + $w1 + '"}]'))
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA })) 'POST'
        Scan-Status $scanA @('Running')
    } @{ groupSize = 100; pollSeconds = 5; pollTimeoutSeconds = 12; paceSeconds = 8; retryPasses = 0 }
    $waits = @($global:MggT.Sleeps | Where-Object { $_ -ne 8 })
    Check 'S4 a scan that does not finish: the group fails at the time limit, the message says so' ($r.outcome -eq 'Fail' -and $r.error -match 'did not finish within 12 seconds') (Info $r)
    Check 'S4 the waiting stayed within the limit (waits add up to the limit plus at most one step)' (($waits | Measure-Object -Sum).Sum -le 12 + 30 -and ($waits | Measure-Object -Sum).Sum -ge 12) "waits=$($waits -join ',')"
    Check 'S4 no result was read for a scan that did not succeed' ((Calls 'scanResult').Count -eq 0)

    # S5 an empty list of workspaces
    $r = Run-Collector 'powerbi-scan' { Add-Rule 'admin/workspaces/modified' (Ans 200 '[]') } $scanOk.settings
    Check 'S5 no workspace in the list: Done with no row, no scan was asked for (the engine guard holds it after rows)' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_ScanWorkspace'].Count -eq 0 -and (Calls 'getInfo').Count -eq 0) (Info $r)

    # S6 wrong shapes
    $r = Run-Collector 'powerbi-scan' { Add-Rule 'admin/workspaces/modified' (Ans 200 @{ value = @(@{ id = $w1 }) }) } $scanOk.settings
    Check 'S6 the list as an object is an error, not a workspace' ($r.outcome -eq 'Error' -and $r.error -match 'not a JSON array' -and (Calls 'getInfo').Count -eq 0) (Info $r)
    $r = Run-Collector 'powerbi-scan' { Add-Rule 'admin/workspaces/modified' (Ans 200 '[{"name":"x"}]') } $scanOk.settings
    Check 'S6 a list entry without a workspace id is an error' ($r.outcome -eq 'Error' -and $r.error -match 'no workspace id') (Info $r)
    $r = Run-Collector 'powerbi-scan' { Add-Rule 'admin/workspaces/modified' (Ans 200 '[{"id":"not a guid; DROP"}]') } $scanOk.settings
    Check 'S6 an id that is not an id is refused before it can go into a request' ($r.outcome -eq 'Error' -and (Calls 'getInfo').Count -eq 0) (Info $r)
    $shape = {
        param($result)
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[{"id":"' + $w1 + '"}]'))
        Add-Rule 'admin/workspaces/getInfo' @((Ans 202 @{ id = $scanA })) 'POST'
        Scan-Status $scanA @('Succeeded')
        Add-Rule "scanResult/$scanA" $result
    }
    $s1 = @{ groupSize = 100; pollSeconds = 5; pollTimeoutSeconds = 20; paceSeconds = 0; retryPasses = 0 }
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 @{ workspaces = @{ id = $w1; name = 'x' } }) } $s1
    Check 'S6 a result with an object where the workspace list belongs: the group fails, no row' ($r.outcome -eq 'Fail' -and $r.error -match 'no list of workspaces' -and $r.rows['PowerBi_ScanWorkspace'].Count -eq 0) (Info $r)
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 @{ workspaces = @((Ws $w1 'Workspace' @{ reports = @{ id = 'r'; name = 'x' } })) }) } $s1
    Check 'S6 reports as an object: the group fails and its workspace is not written half' ($r.outcome -eq 'Fail' -and $r.error -match 'reports of a workspace is not a list' -and $r.rows['PowerBi_ScanWorkspace'].Count -eq 0) (Info $r)
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 @{ workspaces = @((Ws $w1 'Workspace' @{ users = @('text') })) }) } $s1
    Check 'S6 a user that is not an object: the group fails' ($r.outcome -eq 'Fail' -and $r.error -match 'user of a workspace is not an object') (Info $r)
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 @{ workspaces = @() }) } $s1
    Check 'S7 a result with no workspace for a request of one is a failed group, not an empty success' ($r.outcome -eq 'Fail' -and $r.error -match 'holds no workspace') (Info $r)
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 'not json at all') } $s1
    Check 'S7 a result that is not JSON is a failed group' ($r.outcome -eq 'Fail') (Info $r)
    $r = Run-Collector 'powerbi-scan' { & $shape (Ans 200 @{ workspaces = @((Ws $w1 'Workspace' @{ reports = $null; datasets = $null; users = $null })) }) } $s1
    Check 'S7 a workspace with no reports, datasets or users is a row with counts of zero' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_ScanWorkspace'][0]['ReportCount'] -eq 0 -and $r.rows['PowerBi_ScanWorkspaceUser'].Count -eq 0) (Info $r)

    # S8 errors that cannot get better stop the run at once
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' (Ans 403 '{"error":{"code":"Unauthorized"}}') 'POST'
    } $scanOk.settings
    Check 'S8 access denied on the scan request ends the run at once: Error, one request, no retry pass' ($r.outcome -eq 'Error' -and (Calls 'getInfo' 'POST').Count -eq 1 -and $r.error -match '403') (Info $r)
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 $idList)
        Add-Rule 'admin/workspaces/getInfo' (Ans 429 'slow' @{ 'Retry-After' = '900' }) 'POST'
    } $scanOk.settings
    Check 'S8 a throttling answer beyond the wait limit: Retry for the whole run, one request' ($r.outcome -eq 'Retry' -and $r.retryAfterSec -eq 900 -and (Calls 'getInfo' 'POST').Count -eq 1) (Info $r)
    $r = Run-Collector 'powerbi-scan' { Add-Rule 'admin/workspaces/modified' (Ans 403 'no') } $scanOk.settings
    Check 'S8 the list refused (403): Error, no scan' ($r.outcome -eq 'Error' -and (Calls 'getInfo').Count -eq 0) (Info $r)
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[{"id":"' + $w1 + '"}]'))
        Add-Rule 'admin/workspaces/getInfo' (Ans 500 'boom') 'POST'
    } $s1
    Check 'S8 a server error on the scan request fails that group (retried at the end, then failed)' ($r.outcome -eq 'Fail' -and $r.error -match 'failed\.' -and (Calls 'getInfo' 'POST').Count -eq 1) (Info $r)

    # S9 settings
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[' + ((1..250 | ForEach-Object { '{"id":"' + (Gid $_) + '"}' }) -join ',') + ']'))
        Add-Rule 'admin/workspaces/getInfo' (Ans 202 @{ id = $scanA }) 'POST'
        Scan-Status $scanA @('Failed')
    } @{ groupSize = 500; paceSeconds = 0; retryPasses = 0 }
    Check 'S9 a group size above 100 is cut to 100: 250 workspaces are three groups' ($r.outcome -eq 'Fail' -and (Calls 'getInfo' 'POST').Count -eq 3) (Info $r)
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[{"id":"' + $w1 + '"},{"id":"' + $w1.ToUpper() + '"}]'))
        Add-Rule 'admin/workspaces/getInfo' (Ans 202 @{ id = $scanA }) 'POST'
        Scan-Status $scanA @('Succeeded')
        Add-Rule "scanResult/$scanA" (Ans 200 @{ workspaces = @((Ws $w1)) })
    } $s1
    Check 'S9 a workspace listed twice is asked for once' ($r.outcome -eq 'Done' -and $r.rows['PowerBi_ScanWorkspace'].Count -eq 1)
    $r = Run-Collector 'powerbi-scan' {
        Add-Rule 'admin/workspaces/modified' (Ans 200 ('[{"id":"' + $w1 + '"}]'))
        Add-Rule 'admin/workspaces/getInfo' (Ans 202 @{ id = $scanA }) 'POST'
        Scan-Status $scanA @('Succeeded')
        Add-Rule "scanResult/$scanA" (Ans 200 @{ workspaces = @((Ws $w1)) })
    } @{ groupSize = 100; paceSeconds = 0; getUsers = $false }
    Check 'S9 getUsers false: the scan is asked without getArtifactUsers' (((Calls 'getInfo' 'POST'))[0].Uri -match 'getArtifactUsers=false')

    # ============================================================ P: the POST pin
    $scanText = [IO.File]::ReadAllText((Join-Path $root 'collectors\powerbi-scan.ps1'))
    $postLines = @($scanText -split "`n" | Where-Object { $_ -notmatch '^\s*#' -and $_ -match '-Method\b|-ReadPost\b|-Body\b' })
    Check 'P1 the scan file has exactly one call with a method, a body and -ReadPost, and it names the scan request' ($postLines.Count -eq 1 -and $postLines[0] -match '-Method POST' -and $postLines[0] -match '-ReadPost' -and $postLines[0] -match '-Body' -and $postLines[0] -match '/admin/workspaces/getInfo')
    foreach ($n in 'powerbi-published-to-web', 'powerbi-shared-to-org', 'powerbi-capacities') {
        $tx = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
        Check "P2 $n has no POST, no body, no -ReadPost at all" ($tx -cnotmatch '-Method\b|-ReadPost|-Body|\bPOST\b' -or (@($tx -split "`n" | Where-Object { $_ -notmatch '^\s*#' -and $_ -cmatch '-Method\b|-ReadPost|-Body|\bPOST\b' }).Count -eq 0))
    }
    # the HTTP module refuses a POST that is not marked, before any request or token
    Reset-Mock; $tok0 = $global:MggT.Tokens
    $refused = try { $null = Invoke-MggApi -Connector powerbi -Uri '/admin/workspaces/getInfo' -Method POST -Body @{ workspaces = @($w1) }; $false } catch { $_.Exception.Message -match 'read-only' }
    Check 'P3 NC a POST without the mark is refused by the HTTP module, nothing was sent, no token asked' ($refused -and $global:MggT.Calls.Count -eq 0 -and $global:MggT.Tokens -eq $tok0)
    $refused = try { $null = Invoke-MggApi -Connector powerbi -Uri '/admin/capacities' -Method DELETE; $false } catch { $_.Exception.Message -match 'read-only' }
    Check 'P3 NC a DELETE is refused' ($refused -and $global:MggT.Calls.Count -eq 0)
    $refused = try { $null = Invoke-MggApi -Connector powerbi -Uri '/admin/workspaces/getInfo' -Method PATCH -Body @{} -ReadPost; $false } catch { $_.Exception.Message -match 'only for POST' }
    Check 'P3 NC the mark -ReadPost does not open a PATCH, a PUT or a DELETE' ($refused -and $global:MggT.Calls.Count -eq 0)
    # the pin of the file and the call is in tests\Test-SecurityClaims.ps1 (W1 and W3, with negative controls for the scan file)
    Reset-Mock
    # ============================================================ R: a load that is not Complete does not replace the previous one (the engine's mechanism, with the real store)
    $driver = Join-Path $root 'lib\sqlite'
    if (Test-Path -LiteralPath (Join-Path $driver 'Microsoft.Data.Sqlite.dll')) {
        Import-Module (Join-Path $root 'src\lib\Mgg.Store.psm1') -Force -DisableNameChecking
        $db = Join-Path ([IO.Path]::GetTempPath()) ('mgg-pbi-' + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.db')
        $st = Open-MggStore -Path $db -DriverPath $driver
        try {
            $c = $collectors['powerbi-scan']
            Register-MggFeed -Store $st -Name $c.Name -Shape $c.Shape -Connector $c.Connector -CadenceMinutes $c.CadenceMinutes -Tables $c.Tables
            $id1 = Start-MggLoad -Store $st -Feed $c.Name
            $null = Write-MggRows -Store $st -Table PowerBi_ScanWorkspace -Rows ([System.Collections.IDictionary[]]@([ordered]@{ WorkspaceId = $w1; Name = 'old' })) -LoadId $id1
            Complete-MggLoad -Store $st -LoadId $id1 -Status Complete
            $null = Update-MggCurrentView -Store $st -Feed $c.Name
            # the partial run: its group-1 rows were flushed, the load ends Failed with the collector's message (what Invoke-Mgg does with outcome Fail)
            $id2 = Start-MggLoad -Store $st -Feed $c.Name
            $null = Write-MggRows -Store $st -Table PowerBi_ScanWorkspace -Rows ([System.Collections.IDictionary[]]@([ordered]@{ WorkspaceId = $w2; Name = 'new' })) -LoadId $id2
            Complete-MggLoad -Store $st -LoadId $id2 -Status Failed -Error 'powerbi-scan: partial.'
            $null = Update-MggCurrentView -Store $st -Feed $c.Name
            $cur = @(Invoke-MggQuery -Store $st -Sql 'SELECT WorkspaceId, Name FROM PowerBi_ScanWorkspace_Current')
            Check 'R1 after a partial (Failed) load the _Current view still shows the previous complete load, and none of the partial rows' ($cur.Count -eq 1 -and $cur[0].Name -eq 'old') (($cur | ForEach-Object { $_.Name }) -join ',')
            $id3 = Start-MggLoad -Store $st -Feed $c.Name
            $null = Write-MggRows -Store $st -Table PowerBi_ScanWorkspace -Rows ([System.Collections.IDictionary[]]@([ordered]@{ WorkspaceId = $w2; Name = 'new' })) -LoadId $id3
            Complete-MggLoad -Store $st -LoadId $id3 -Status Complete
            $null = Update-MggCurrentView -Store $st -Feed $c.Name
            $cur = @(Invoke-MggQuery -Store $st -Sql 'SELECT WorkspaceId, Name FROM PowerBi_ScanWorkspace_Current')
            Check 'R2 NC the next complete load replaces it' ($cur.Count -eq 1 -and $cur[0].Name -eq 'new')
        }
        finally { Close-MggStore -Store $st; foreach ($x in '', '-wal', '-shm') { Remove-Item -LiteralPath "$db$x" -Force -ErrorAction SilentlyContinue } }
    }
    else { Write-Host 'NOTE  R1/R2 skipped: SQLite driver not found (run tools\Restore-Dependencies.ps1)' }
    # G the shrink guard replaces the temporary zero-row failure: an empty list after rows does not replace them, an empty list after an empty list does
    foreach ($n in $names) {
        $h = $collectors[$n]; $txt = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
        Check "G1 $n header: completeness list, shrinkMinPercent 50, shrinkMinRows 1 (a previous load of one row is already judged)" ($h.Completeness -ceq 'list' -and $h.ShrinkMinPercent -eq 50 -and $h.ShrinkMinRows -eq 1) "$($h.Completeness) $($h.ShrinkMinPercent) $($h.ShrinkMinRows)"
        Check "G2 $n no TODO and no allowEmpty left in the file (the temporary rule is gone)" ($txt -notmatch 'TODO' -and $txt -notmatch 'allowEmpty')
        $v = Test-MggShrink -Rows 0 -Previous 3 -MinPercent $h.ShrinkMinPercent -MinPrevious $h.ShrinkMinRows
        Check "G3 $n an empty list after 3 rows is HELD by the engine guard (the previous load stays current)" ($v.Held -eq $true) $v.Message
        Check "G4 $n NC an empty list after an empty list is not held; neither is a first load" (-not (Test-MggShrink -Rows 0 -Previous 0 -MinPercent $h.ShrinkMinPercent -MinPrevious $h.ShrinkMinRows).Held -and -not (Test-MggShrink -Rows 0 -Previous $null -MinPercent $h.ShrinkMinPercent -MinPrevious $h.ShrinkMinRows).Held)
        Check "G5 $n NC a list that lost less than half is not held (4 of 6)" (-not (Test-MggShrink -Rows 4 -Previous 6 -MinPercent $h.ShrinkMinPercent -MinPrevious $h.ShrinkMinRows).Held)
    }
}
finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail)
exit $script:fail
