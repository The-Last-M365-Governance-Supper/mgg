# Test-TeamsCollectors.ps1 - the Microsoft Teams feeds (graph-teams, graph-team-settings, graph-team-channels, graph-team-channel-members, graph-report-teams-user-activity), run through Invoke-MggCollectorItem with captured rows.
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
# ------------------------------------------------------------ helpers
$names = 'graph-teams', 'graph-team-settings', 'graph-team-channels', 'graph-team-channel-members', 'graph-report-teams-user-activity'
$collectors = @{}
$tenant = @{ name = 'contoso'; id = '22222222-2222-2222-2222-222222222222'; spoHost = 'contoso.sharepoint.com'; adminHost = 'contoso-admin.sharepoint.com' }
$grp1 = 'aaaaaaaa-0000-0000-0000-000000000001'; $grp2 = 'aaaaaaaa-0000-0000-0000-000000000002'

function Run-Collector([string]$Name, [scriptblock]$Rules, [string]$Key = $grp1, [scriptblock]$OnFlush, [int]$FlushAt = 500, [hashtable]$Settings = @{}) {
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


# ------------------------------------------------------------ the tests (invented data: contoso, example ids)
$team1 = 'bbbbbbbb-0000-0000-0000-000000000001'; $team2 = 'bbbbbbbb-0000-0000-0000-000000000002'; $hostTeam = 'bbbbbbbb-0000-0000-0000-0000000000ff'
$chStd = '19:aaaa1111aaaa1111aaaa1111aaaa1111@thread.tacv2'; $chPriv = '19:bbbb2222bbbb2222bbbb2222bbbb2222@thread.tacv2'
$chShared = '19:cccc3333cccc3333cccc3333cccc3333@thread.tacv2'; $chIn = '19:dddd4444dddd4444dddd4444dddd4444@thread.tacv2'

foreach ($n in $names) { $collectors[$n] = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph' }
Check 'H1 all five feeds are accepted by Read-MggCollectorFile' ($collectors.Count -eq 5)
$t = $collectors['graph-teams']
Check 'H2 graph-teams: header-only sweep on /teams (v1.0 path), table Teams_Team, Team.ReadBasic.All' ($t.Shape -eq 'sweep' -and $t.Uri -like '/teams?*' -and $t.Uri -match 'id,displayName,description,visibility' -and ($t.Tables -join ',') -eq 'Teams_Team' -and $t.Permissions -match 'Team\.ReadBasic\.All')
$s = $collectors['graph-team-settings']; $ch = $collectors['graph-team-channels']; $cm = $collectors['graph-team-channel-members']
Check 'H3 the three visits read the _Current view of their parent feed' ($s.Shape -eq 'visit' -and $s.Keys -match 'Teams_Team_Current' -and $ch.Shape -eq 'visit' -and $ch.Keys -match 'Teams_Team_Current' -and $cm.Shape -eq 'visit' -and $cm.Keys -match 'Teams_Channel_Current' -and $cm.Keys -match 'MembersKey')
Check 'H4 each visit has its Visit table' (($s.Tables -join ',') -eq 'Teams_TeamSettings,Teams_TeamSettingsVisit' -and ($ch.Tables -join ',') -eq 'Teams_Channel,Teams_ChannelVisit' -and ($cm.Tables -join ',') -eq 'Teams_ChannelMember,Teams_ChannelMemberVisit')
Check 'H5 permissions are read-only application ones' ($s.Permissions -match 'TeamSettings\.Read\.All' -and $ch.Permissions -match 'Channel\.ReadBasic\.All' -and $cm.Permissions -match 'ChannelMember\.Read\.All' -and ($s.Permissions + $ch.Permissions + $cm.Permissions) -notmatch 'ReadWrite')

# ---- graph-teams (header-only sweep over a paged list)
$r = Run-Collector 'graph-teams' {
    Add-Rule '/teams\?.*skiptoken' (Ans 200 @{ value = @(@{ id = $team2; displayName = 'Team Beta'; description = $null; visibility = 'private' }) })
    Add-Rule '/teams\?' (Ans 200 @{ value = @(@{ id = $team1; displayName = 'Team Alpha'; description = 'First'; visibility = 'public' }); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/teams?$select=id&$skiptoken=abc' }) }
$rows = $r.rows['Teams_Team']
Check 'T1 two teams over two pages, one row each, the four columns' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and $rows[0]['id'] -eq $team1 -and $rows[0]['displayName'] -eq 'Team Alpha' -and $rows[0]['visibility'] -eq 'public' -and $rows[1]['visibility'] -eq 'private' -and $null -eq $rows[1]['description'] -and $global:MggT.Unexpected -eq 0) (Info $r)
$r = Run-Collector 'graph-teams' { Add-Rule '/teams' (Ans 403 @{ error = @{ code = 'Authorization_RequestDenied' } }) }
Check 'T2 403 is an Error, nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Teams_Team']).Count -eq 0) (Info $r)

# ---- graph-team-settings
$teamBody = @{
    id = $team1; displayName = 'Team Alpha'; description = 'First'; visibility = 'private'; isArchived = $false; createdDateTime = '2024-01-02T03:04:05Z'
    classification = $null; internalId = '19:zzzz@thread.tacv2'; specialization = 'none'; webUrl = 'https://teams.example/l/team/x'; tenantId = '22222222-2222-2222-2222-222222222222'
    memberSettings = @{ allowCreateUpdateChannels = $true; allowDeleteChannels = $false; allowAddRemoveApps = $true; allowCreateUpdateRemoveTabs = $true; allowCreateUpdateRemoveConnectors = $false }
    guestSettings = @{ allowCreateUpdateChannels = $false; allowDeleteChannels = $true }
    messagingSettings = @{ allowUserEditMessages = $true; allowUserDeleteMessages = $true; allowOwnerDeleteMessages = $false; allowTeamMentions = $true; allowChannelMentions = $true }
    funSettings = @{ allowGiphy = $true; giphyContentRating = 'strict'; allowStickersAndMemes = $true; allowCustomMemes = $false }
    discoverySettings = @{ showInTeamsSearchAndSuggestions = $true }
    summary = @{ ownersCount = 2; membersCount = 3; guestsCount = 4 }
    '@odata.context' = 'https://graph.microsoft.com/v1.0/$metadata#teams/$entity' }
$r = Run-Collector 'graph-team-settings' { Add-Rule "/teams/$team1" (Ans 200 $teamBody) } -Key $team1
$row = $r.rows['Teams_TeamSettings'][0]; $vr = $r.rows['Teams_TeamSettingsVisit']
Check 'S1 Done: one settings row and one Active visit row' ($r.outcome -eq 'Done' -and @($r.rows['Teams_TeamSettings']).Count -eq 1 -and $vr.Count -eq 1 -and $vr[0]['State'] -eq 'Active' -and $vr[0]['TeamId'] -eq $team1 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'S1 top-level properties as columns' ($row['TeamId'] -eq $team1 -and $row['isArchived'] -eq $false -and $row['visibility'] -eq 'private' -and $row['createdDateTime'] -eq '2024-01-02T03:04:05Z' -and $row['displayName'] -eq 'Team Alpha' -and $row['webUrl'] -like 'https://*' -and $row.Contains('classification') -and -not $row.Contains('id') -and -not ($row.Keys -match '@'))
Check 'S1 the four settings groups are flat: fun_allowGiphy, guest_allowDeleteChannels, member_*, messaging_*' ($row['fun_allowGiphy'] -eq $true -and $row['fun_giphyContentRating'] -eq 'strict' -and $row['fun_allowCustomMemes'] -eq $false -and $row['guest_allowDeleteChannels'] -eq $true -and $row['guest_allowCreateUpdateChannels'] -eq $false -and $row['member_allowDeleteChannels'] -eq $false -and $row['member_allowCreateUpdateRemoveConnectors'] -eq $false -and $row['messaging_allowOwnerDeleteMessages'] -eq $false -and $row['messaging_allowChannelMentions'] -eq $true) ($row.Keys -join ',')
Check 'S1 discovery and summary are flat too; no nested value is left' ($row['discovery_showInTeamsSearchAndSuggestions'] -eq $true -and $row['summary_ownersCount'] -eq 2 -and $row['summary_guestsCount'] -eq 4 -and @($row.Values | Where-Object { $_ -is [System.Collections.IDictionary] }).Count -eq 0)
$u = (Calls "/teams/$team1")[0].Uri
Check 'S1 one GET /teams/<id> with $select' ((Calls '/teams/').Count -eq 1 -and $u -match '\$select=id,' -and $u -match 'funSettings' -and $u -match 'memberSettings')
$r = Run-Collector 'graph-team-settings' { Add-Rule '/teams/' (Ans 200 @{ id = $team1; isArchived = $true }) } -Key $team1 -Settings @{ select = 'id,isArchived' }
Check 'S2 a config select replaces the default and a bare answer lands only what came' ((Calls '/teams/')[0].Uri -match 'select=id,isArchived$' -and $r.rows['Teams_TeamSettings'][0]['isArchived'] -eq $true -and -not $r.rows['Teams_TeamSettings'][0].Contains('fun_allowGiphy'))
$r = Run-Collector 'graph-team-settings' { Add-Rule '/teams/' (Ans 404 @{ error = @{ code = 'NotFound' } }) } -Key $team1
Check 'S3 404 (team deleted after the list): State NotFound, no settings row, no error' ($r.outcome -eq 'Done' -and @($r.rows['Teams_TeamSettings']).Count -eq 0 -and $r.rows['Teams_TeamSettingsVisit'][0]['State'] -eq 'NotFound') (Info $r)
$r = Run-Collector 'graph-team-settings' { Add-Rule '/teams/' (Ans 403 @{ error = @{ code = 'Forbidden' } }) } -Key $team1
Check 'S4 403 is an Error, nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Teams_TeamSettings']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-team-settings' { Add-Rule '.' (Ans 200 @{}) } -Key 'x/../y'
Check 'S5 a key that is not a team id fails the item without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0) (Info $r)
$r = Run-Collector 'graph-team-settings' { Add-Rule '/teams/' (Ans 429 'slow' @{ 'Retry-After' = '5' }) } -Key $team1
Check 'S6 throttling keeps no rows' ($r.outcome -in 'Retry', 'Error' -and @($r.rows['Teams_TeamSettings']).Count -eq 0) (Info $r)

# ---- graph-team-channels
$chPage1 = @{ value = @(
        @{ '@odata.id' = "https://graph.microsoft.com/v1.0/tenants/22222222-2222-2222-2222-222222222222/teams/$team1/channels/$chStd"; id = $chStd; displayName = 'General'; description = 'main'; membershipType = 'standard'; createdDateTime = '2024-01-02T03:04:05Z'; isArchived = $false; layoutType = $null; tenantId = '22222222-2222-2222-2222-222222222222'; webUrl = 'https://teams.example/l/channel/1' },
        @{ '@odata.id' = "https://graph.microsoft.com/v1.0/tenants/22222222-2222-2222-2222-222222222222/teams/$team1/channels/$chPriv"; id = $chPriv; displayName = 'Secret'; membershipType = 'private'; createdDateTime = '2024-02-02T03:04:05Z'; isArchived = $false; tenantId = '22222222-2222-2222-2222-222222222222' })
    '@odata.nextLink' = "https://graph.microsoft.com/v1.0/teams/$team1/allChannels?page=2" }
$chPage2 = @{ value = @(
        @{ '@odata.id' = "https://graph.microsoft.com/v1.0/tenants/22222222-2222-2222-2222-222222222222/teams/$team1/channels/$chShared"; id = $chShared; displayName = 'Shared out'; membershipType = 'shared'; isArchived = $false; tenantId = '22222222-2222-2222-2222-222222222222' },
        @{ '@odata.id' = "https://graph.microsoft.com/v1.0/tenants/33333333-3333-3333-3333-333333333333/teams/$hostTeam/channels/$chIn"; id = $chIn; displayName = 'Shared in'; membershipType = 'shared'; isArchived = $false; tenantId = '33333333-3333-3333-3333-333333333333' }) }
$r = Run-Collector 'graph-team-channels' { Add-Rule 'page=2' (Ans 200 $chPage2); Add-Rule 'allChannels' (Ans 200 $chPage1) } -Key $team1
$rows = $r.rows['Teams_Channel']; $vr = $r.rows['Teams_ChannelVisit']
Check 'C1 Done: four channels over two pages from allChannels, one visit row with the count' ($r.outcome -eq 'Done' -and $rows.Count -eq 4 -and $vr[0]['State'] -eq 'Active' -and $vr[0]['ChannelCount'] -eq 4 -and (Calls '/allChannels').Count -eq 2 -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'C1 channel columns: TeamId, ChannelId, membershipType, createdDateTime, tenantId, no annotation keys' ($rows[0]['TeamId'] -eq $team1 -and $rows[0]['ChannelId'] -eq $chStd -and $rows[0]['membershipType'] -eq 'standard' -and $rows[0]['createdDateTime'] -eq '2024-01-02T03:04:05Z' -and $rows[0]['tenantId'] -like '2222*' -and $rows[0]['OdataId'] -like '*allChannels*' -eq $false -and $rows[0]['OdataId'] -like "*/channels/$chStd" -and -not ($rows[0].Keys -match '@') -and -not $rows[0].Contains('id')) ($rows[0].Keys -join ',')
Check 'C2 host and incoming: own channels have HostTeamId = team and IsIncoming 0; the channel shared in has the other host, another tenantId and IsIncoming 1' ($rows[0]['HostTeamId'] -eq $team1 -and $rows[0]['IsIncoming'] -eq 0 -and $rows[3]['HostTeamId'] -eq $hostTeam -and $rows[3]['IsIncoming'] -eq 1 -and $rows[3]['tenantId'] -like '3333*')
Check 'C3 MembersKey only for private and shared channels the team hosts (not standard, not incoming)' ($null -eq $rows[0]['MembersKey'] -and $rows[1]['MembersKey'] -eq "$team1/$chPriv" -and $rows[2]['MembersKey'] -eq "$team1/$chShared" -and $null -eq $rows[3]['MembersKey'])
$sent = @($global:MggT.Headers | Where-Object { $_ -and $_['Prefer'] -eq 'include-unknown-enum-members' })
if ($real) { Check 'C4 the Prefer: include-unknown-enum-members header is sent on every page (shared is an evolvable enum member)' ($sent.Count -eq 2) "sent=$($sent.Count) of $($global:MggT.Headers.Count)" }
else { Check 'C4 (stand-ins: header not observable)' $true }
Check 'C4 $select leaves out the expensive email and moderationSettings' ((Calls '/allChannels')[0].Uri -notmatch 'email|moderationSettings' -and (Calls '/allChannels')[0].Uri -match 'membershipType')
$r = Run-Collector 'graph-team-channels' { Add-Rule 'allChannels' (Ans 200 @{ value = @() }) } -Key $team1
Check 'C5 a team without channels: a visit row with count 0' ($r.outcome -eq 'Done' -and @($r.rows['Teams_Channel']).Count -eq 0 -and $r.rows['Teams_ChannelVisit'][0]['ChannelCount'] -eq 0)
$r = Run-Collector 'graph-team-channels' { Add-Rule 'allChannels' (Ans 404 @{ error = @{ code = 'NotFound' } }) } -Key $team1
Check 'C6 404: State NotFound, no rows, no error' ($r.outcome -eq 'Done' -and @($r.rows['Teams_Channel']).Count -eq 0 -and $r.rows['Teams_ChannelVisit'][0]['State'] -eq 'NotFound')
$r = Run-Collector 'graph-team-channels' { Add-Rule 'page=2' (Ans 500 'boom'); Add-Rule 'allChannels' (Ans 200 $chPage1) } -Key $team1
Check 'C7 the second page fails: Error and no row is kept' ($r.outcome -eq 'Error' -and @($r.rows['Teams_Channel']).Count -eq 0 -and @($r.rows['Teams_ChannelVisit']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-team-channels' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key 'nope'
Check 'C8 a key that is not a team id fails without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0)

# ---- graph-team-channel-members
$mKey = "$team1/$chPriv"
$memPage1 = @{ value = @(
        @{ '@odata.type' = '#microsoft.graph.aadUserConversationMember'; id = 'TWVtYmVyMQ=='; roles = @('owner'); displayName = 'Ada Lovelace'; userId = 'cccccccc-0000-0000-0000-000000000001'; email = 'ada@contoso.com'; tenantId = '22222222-2222-2222-2222-222222222222' },
        @{ '@odata.type' = '#microsoft.graph.aadUserConversationMember'; id = 'TWVtYmVyMg=='; roles = @(); displayName = 'Bob Example'; userId = 'cccccccc-0000-0000-0000-000000000002'; email = 'bob@contoso.com'; visibleHistoryStartDateTime = '0001-01-01T00:00:00Z' })
    '@odata.nextLink' = "https://graph.microsoft.com/v1.0/teams/$team1/channels/$chPriv/members?page=2" }
$memPage2 = @{ value = @(@{ '@odata.type' = '#microsoft.graph.aadUserConversationMember'; id = 'TWVtYmVyMw=='; roles = @('guest'); displayName = 'Guest One'; userId = 'cccccccc-0000-0000-0000-000000000003'; email = 'guest@fabrikam.example' }) }
$r = Run-Collector 'graph-team-channel-members' { Add-Rule 'page=2' (Ans 200 $memPage2); Add-Rule '/members' (Ans 200 $memPage1) } -Key $mKey
$rows = $r.rows['Teams_ChannelMember']; $vr = $r.rows['Teams_ChannelMemberVisit']
Check 'M1 Done: three members over two pages, one Active visit row with the count' ($r.outcome -eq 'Done' -and $rows.Count -eq 3 -and $vr[0]['State'] -eq 'Active' -and $vr[0]['MemberCount'] -eq 3 -and $vr[0]['MembersKey'] -eq $mKey -and $global:MggT.Unexpected -eq 0) (Info $r)
Check 'M1 the channel id is escaped in the address' ((Calls '/members')[0].Uri -match "/teams/$team1/channels/19%3Abbbb2222bbbb2222bbbb2222bbbb2222%40thread\.tacv2/members\?\`$select=id,roles,displayName,userId,email,tenantId,visibleHistoryStartDateTime&\`$top=999") (Calls '/members')[0].Uri
Check 'M2 member values: ids, user id, name, email, type without prefix, tenant' ($rows[0]['TeamId'] -eq $team1 -and $rows[0]['ChannelId'] -eq $chPriv -and $rows[0]['UserId'] -like 'cccccccc*01' -and $rows[0]['DisplayName'] -eq 'Ada Lovelace' -and $rows[0]['Email'] -eq 'ada@contoso.com' -and $rows[0]['MemberType'] -eq 'aadUserConversationMember' -and $rows[0]['MembershipId'] -eq 'TWVtYmVyMQ==' -and $rows[0]['TenantId'] -like '2222*' -and $rows[1]['VisibleHistoryStartDateTime'] -like '0001*') ($rows[0].Keys -join ',')
Check 'M3 roles: owner, member (empty roles), guest; the raw roles list is kept' ($rows[0]['Role'] -eq 'owner' -and $rows[1]['Role'] -eq 'member' -and $rows[2]['Role'] -eq 'guest' -and @($rows[0]['Roles']) -contains 'owner' -and @($rows[1]['Roles']).Count -eq 0)
$r = Run-Collector 'graph-team-channel-members' { Add-Rule '/members' (Ans 404 @{ error = @{ code = 'NotFound' } }) } -Key $mKey
Check 'M4 404 (channel deleted): State NotFound, no rows' ($r.outcome -eq 'Done' -and @($r.rows['Teams_ChannelMember']).Count -eq 0 -and $r.rows['Teams_ChannelMemberVisit'][0]['State'] -eq 'NotFound' -and $null -eq $r.rows['Teams_ChannelMemberVisit'][0]['MemberCount'])
$r = Run-Collector 'graph-team-channel-members' { Add-Rule '/members' (Ans 403 @{ error = @{ code = 'Forbidden' } }) } -Key $mKey
Check 'M5 403 is an Error (not hidden), nothing kept' ($r.outcome -eq 'Error' -and @($r.rows['Teams_ChannelMember']).Count -eq 0) (Info $r)
$r = Run-Collector 'graph-team-channel-members' { Add-Rule '/members' (Ans 200 @{ value = @() }) } -Key $mKey
Check 'M6 a channel without direct members: visit row with count 0' ($r.outcome -eq 'Done' -and @($r.rows['Teams_ChannelMember']).Count -eq 0 -and $r.rows['Teams_ChannelMemberVisit'][0]['MemberCount'] -eq 0)
$r = Run-Collector 'graph-team-channel-members' { Add-Rule '.' (Ans 200 @{ value = @() }) } -Key "$team1/../../secret"
Check 'M7 a key that is not <team id>/<channel id> fails without a call' ($r.outcome -eq 'Fail' -and $global:MggT.Calls.Count -eq 0)
$r = Run-Collector 'graph-team-channel-members' { Add-Rule 'page=2' (Ans 500 'boom'); Add-Rule '/members' (Ans 200 $memPage1) } -Key $mKey
Check 'M8 the second page fails: Error and no row is kept' ($r.outcome -eq 'Error' -and @($r.rows['Teams_ChannelMember']).Count -eq 0)

# ---- graph-report-teams-user-activity (CSV)
$u = $collectors['graph-report-teams-user-activity']
Check 'U1 header-only sweep, v1.0 report address as CSV, one table, Reports.Read.All' ($u.Shape -eq 'sweep' -and $u.CadenceMinutes -eq 1440 -and $u.Uri -eq "/reports/getTeamsUserActivityUserDetail(period='D180')?`$format=text/csv" -and ($u.Tables -join ',') -eq 'Report_TeamsUserActivityDetail' -and $u.Permissions -match 'Reports\.Read\.All \(application\)')
$csvCols = 'Report Refresh Date,Tenant Display Name,Shared Channel Tenant Display Names,User Id,User Principal Name,Last Activity Date,Is Deleted,Deleted Date,Assigned Products,Team Chat Message Count,Private Chat Message Count,Call Count,Meeting Count,Post Messages,Reply Messages,Urgent Messages,Meetings Organized Count,Meetings Attended Count,Ad Hoc Meetings Organized Count,Ad Hoc Meetings Attended Count,Scheduled One-time Meetings Organized Count,Scheduled One-time Meetings Attended Count,Scheduled Recurring Meetings Organized Count,Scheduled Recurring Meetings Attended Count,Audio Duration,Video Duration,Screen Share Duration,Audio Duration In Seconds,Video Duration In Seconds,Screen Share Duration In Seconds,Has Other Action,Is Licensed,Report Period'
$csv = $csvCols + "`r`n2026-01-03,Contoso,,cccccccc-0000-0000-0000-000000000001,ada@contoso.com,2026-01-02,False,,MICROSOFT 365 E3,40,12,3,5,20,30,1,2,4,1,2,1,1,0,1,PT1H2M,PT3M,PT0S,3720,180,0,No,Yes,180`r`n2026-01-03,Contoso,,,,,True,2025-12-01,,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,PT0S,PT0S,PT0S,0,0,0,No,No,180`r`n"
$r = Run-Collector 'graph-report-teams-user-activity' { Add-Rule 'getTeamsUserActivityUserDetail' (Ans 200 $csv) }
$rows = $r.rows['Report_TeamsUserActivityDetail']
$expect = ($csvCols -split ',') | ForEach-Object { $_ -replace '[^A-Za-z0-9_]', '_' }
Check 'U2 two rows, all 33 documented columns landed raw under the header names' ($r.outcome -eq 'Done' -and $rows.Count -eq 2 -and @($rows[0].Keys).Count -eq 33 -and @($expect | Where-Object { @($rows[0].Keys) -notcontains $_ }).Count -eq 0) (Info $r)
Check 'U3 the five asked-for measures: team chat, private chat, calls, meetings, last activity' ($rows[0]['Team_Chat_Message_Count'] -eq '40' -and $rows[0]['Private_Chat_Message_Count'] -eq '12' -and $rows[0]['Call_Count'] -eq '3' -and $rows[0]['Meeting_Count'] -eq '5' -and $rows[0]['Last_Activity_Date'] -eq '2026-01-02' -and $rows[0]['User_Principal_Name'] -eq 'ada@contoso.com')
Check 'U4 a concealed or deleted user keeps empty text columns' ($rows[1]['User_Principal_Name'] -eq '' -and $rows[1]['Is_Deleted'] -eq 'True' -and $rows[1]['Last_Activity_Date'] -eq '')

# ---- all feeds
$writes = @(); $modules = @(); $bad = @()
foreach ($n in $names) {
    $text = [IO.File]::ReadAllText((Join-Path $root "collectors\$n.ps1"))
    if ($text -match '(?i)-Method\b|-Body\b|-ReadPost') { $writes += $n }
    if ($text -match '(?i)Invoke-WebRequest|Invoke-RestMethod|Import-Module|Connect-') { $modules += $n }
    if ($text -match '(?i)secret|password|\.onmicrosoft\.com|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}(?!\}|\?)') {
        # only the character-class patterns that validate a key are allowed
        $stripped = $text -replace '\^?\[0-9a-fA-F\]\{8\}-\[0-9a-fA-F\]\{4\}-\[0-9a-fA-F\]\{4\}-\[0-9a-fA-F\]\{4\}-\[0-9a-fA-F\]\{12\}', ''
        if ($stripped -match '(?i)secret|password|\.onmicrosoft\.com|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}') { $bad += $n }
    }
}
Check 'Z1 collectors only read: no -Method, -Body or -ReadPost' ($writes.Count -eq 0) ($writes -join ' ')
Check 'Z1 collectors use the connector functions only' ($modules.Count -eq 0) ($modules -join ' ')
Check 'Z2 the code feeds mark what is not verified (VERIFY ON TENANT)' (@('graph-team-settings', 'graph-team-channels', 'graph-team-channel-members' | Where-Object { [IO.File]::ReadAllText((Join-Path $root "collectors\$_.ps1")) -notmatch 'VERIFY ON TENANT' }).Count -eq 0)
Check 'Z3 no tenant, customer, id or secret in the collector files' ($bad.Count -eq 0) ($bad -join ' ')

} finally {
    Remove-Item function:global:Invoke-WebRequest, function:global:Invoke-RestMethod, function:global:Start-Sleep, function:global:Get-MggTestAnswer -ErrorAction SilentlyContinue
    if (-not $real) { Remove-Item function:global:Invoke-MggApi, function:global:Get-MggAll, function:global:ConvertFrom-MggSpoName, function:global:Stop-MggItem, function:global:Get-MggOutcome -ErrorAction SilentlyContinue }
    if ($cert) { foreach ($store in 'My', 'CA', 'Root') { Remove-Item "Cert:\CurrentUser\$store\$($cert.Thumbprint)" -ErrorAction SilentlyContinue } }
    Remove-Variable MggT -Scope Global -ErrorAction SilentlyContinue
}
Write-Host ''
Write-Host "PASS $script:pass / FAIL $script:fail"
exit $script:fail
