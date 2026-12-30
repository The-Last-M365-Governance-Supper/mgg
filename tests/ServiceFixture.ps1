# ServiceFixture.ps1 - dot-sourced by Test-ServiceReport.ps1 and Test-ServiceDashboards.ps1: builds a small store of invented contoso data in the landing
# tables of the three service feeds, so the views of reports\service can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'ServiceFixture.ps1')
#   New-ServiceFixture -Path <db> -Loads 2 -DriverPath <dir> [-Minimal]
#
# Loads: 1 = one load "today"; 2 = a load "yesterday" and one "today" (the newest). Dates are relative to the moment the fixture is built.
# -Minimal lands only graph-service-health; every other landing table is then an empty placeholder.
# Expected by hand (after the newest load):
#   services (5)   Exchange Online serviceOperational; SharePoint Online serviceDegradation; Microsoft Teams serviceInterruption;
#                  Microsoft Intune restoringService; OneDrive for Business serviceRestored.
#                  -> Operational 2, Degraded 2 (SharePoint, Intune), Interrupted 1 (Teams)
#   issues (6 in the newest load; a 7th, EX-GONE, only in yesterday's load, started 40 days ago, an incident of Exchange)
#     EX1  Exchange Online incident, resolved, started 20 days ago, ended 19 days ago, 2 posts
#     SP1  SharePoint Online incident, open, started 1 day ago, 3 posts
#     TM1  Microsoft Teams incident, open, started 5 days ago, 2 posts           -> ISSUE-LONG
#     TM2  Microsoft Teams advisory, open, started 2 days ago, no post
#     IN1  Microsoft Intune advisory, resolved (isResolved), started 60 days ago, ended 59 days ago, 1 post
#     EX0  Exchange Online incident, resolved, started 120 days ago (outside 90 days), no post
#     open 3 (SP1, TM1, TM2); open incidents 2, advisories 1
#     history inside 90 days (distinct ids, also EX-GONE): EX1, SP1, TM1, TM2, IN1, EX-GONE = 6; per service: Exchange 2 incidents, SharePoint 1, Teams 1 incident
#     and 1 advisory, Intune 1 advisory
#   messages (6 in the newest load)
#     MC1  Plan for change, High, major, action in 7 days, ends in 60 days, services Exchange Online and Microsoft Teams, tags Retirement and Admin impact
#     MC2  Stay informed, Normal, not major, no action date, service SharePoint Online
#     MC3  Prevent or fix issue, Critical, not major, action in 30 days (outside 14), service Microsoft Intune
#     MC4  Plan for change, Normal, major but ended yesterday, action date 3 days ago, service Exchange Online
#     MC5  Stay informed, Normal, major, not ended, no service named, no action date
#     MC6  Plan for change, High, major, ends in 10 days, action in 14 days (inside: 14 days is the last day), service OneDrive for Business
#   actions 9: SVC-INTERRUPTED Teams (1); SVC-DEGRADED SharePoint and Intune (2); ISSUE-LONG TM1 (2); MSG-ACTION MC1 and MC6 (2); MSG-MAJOR MC1, MC5 and MC6 (3)
#     -> high 1, medium 5, low 3
function Sv-Id([string]$Prefix, [int]$N) { '{0}0000000-0000-0000-0000-{1:D12}' -f $Prefix, $N }

function New-ServiceFixture {
    param([Parameter(Mandatory)][string]$Path, [int]$Loads = 2, [Parameter(Mandatory)][string]$DriverPath, [switch]$Minimal)
    $root = Split-Path -Parent $PSScriptRoot
    $now = [datetime]::UtcNow
    function Iso([datetime]$d) { $d.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [Globalization.CultureInfo]::InvariantCulture) }
    function Rel([double]$days) { Iso ($now.AddDays($days)) }
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    function J($v) { ConvertTo-Json -InputObject @($v) -Compress }
    $day2 = $now; $day1 = $now.AddDays(-1)
    Import-Module (Join-Path $root 'src\lib\Mgg.Collector.psm1') -Force -DisableNameChecking
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        $feeds = [ordered]@{}
        foreach ($n in 'graph-service-health', 'graph-service-issues', 'graph-service-messages') {
            if ($Minimal -and $n -ne 'graph-service-health') { continue }
            $c = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1") -Connectors 'graph'
            Register-MggFeed -Store $s -Name $c.Name -Shape $c.Shape -Connector $c.Connector -CadenceMinutes $c.CadenceMinutes -Tables $c.Tables -Description $c.Description -Indexes @($c.Indexes)
            $feeds[$n] = $c
        }
        function Land($feed, [hashtable]$tables, $when) {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } }
            Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1)
            $null = Update-MggCurrentView -Store $s -Feed $feed
        }
        function Hl($id, $service, $status) { [ordered]@{ id = $id; service = $service; status = $status } }
        function Iss($id, $title, $service, $class, $status, $resolved, $start, $end, $feature = 'Feature') {
            [ordered]@{ id = $id; title = $title; service = $service; feature = $feature; featureGroup = 'Group'; classification = $class; origin = 'microsoft'; status = $status
                impactDescription = "Impact of $title"; isResolved = $resolved; startDateTime = $start; endDateTime = $end; lastModifiedDateTime = $(if ($end) { $end } else { Rel -0.1 }); details = '[]' }
        }
        function Post($issue, $no, $created, $type, $ct, $text) { [ordered]@{ issueId = $issue; PostNo = $no; createdDateTime = $created; postType = $type; contentType = $ct; content = $text } }
        function Msg($id, $title, $cat, $sev, $major, $action, $start, $end, $services, $tags) {
            [ordered]@{ id = $id; title = $title; category = $cat; severity = $sev; isMajorChange = $major; actionRequiredByDateTime = $action; startDateTime = $start; endDateTime = $end
                lastModifiedDateTime = $start; services = (J $services); tags = (J $tags); details = '[]'; bodyContentType = 'html'; bodyContent = "<p>$title</p>" }
        }

        for ($k = 1; $k -le $Loads; $k++) {
            $when = if ($k -eq 1 -and $Loads -ge 2) { $day1 } else { $day2 }
            $newest = ($k -eq $Loads)
            Land 'graph-service-health' @{ Svc_HealthOverview = @(
                (Hl 'Exchange' 'Exchange Online' 'serviceOperational'), (Hl 'SharePoint' 'SharePoint Online' 'serviceDegradation'), (Hl 'Teams' 'Microsoft Teams' 'serviceInterruption'),
                (Hl 'Intune' 'Microsoft Intune' 'restoringService'), (Hl 'OneDriveForBusiness' 'OneDrive for Business' 'serviceRestored')) } $when
            if ($Minimal) { continue }
            $issues = @((Iss 'EX1' 'Mail delay' 'Exchange Online' 'incident' 'serviceRestored' 1 (Rel -20) (Rel -19)),
                        (Iss 'SP1' 'Slow libraries' 'SharePoint Online' 'incident' 'serviceDegradation' 0 (Rel -1) $null),
                        (Iss 'TM1' 'Meetings fail' 'Microsoft Teams' 'incident' 'serviceInterruption' 0 (Rel -5) $null),
                        (Iss 'TM2' 'Chat search is slow' 'Microsoft Teams' 'advisory' 'investigating' 0 (Rel -2) $null),
                        (Iss 'IN1' 'Policy sync delay' 'Microsoft Intune' 'advisory' 'serviceRestored' 1 (Rel -60) (Rel -59)),
                        (Iss 'EX0' 'Old mail problem' 'Exchange Online' 'incident' 'serviceRestored' 1 (Rel -120) (Rel -119)))
            if (-not $newest) { $issues += (Iss 'EX-GONE' 'Calendar problem' 'Exchange Online' 'incident' 'serviceRestored' 1 (Rel -40) (Rel -39)) }
            $posts = @((Post 'EX1' 1 (Rel -20) 'regular' 'html' '<p>We are investigating.</p>'), (Post 'EX1' 2 (Rel -19) 'regular' 'html' '<p>Fixed.</p>'),
                       (Post 'SP1' 1 (Rel -1) 'regular' 'html' '<p>We are looking into it.</p>'), (Post 'SP1' 2 (Rel -0.5) 'quick' 'text' 'A fix is being tested.'), (Post 'SP1' 3 (Rel -0.1) 'regular' 'text' 'Fix rolling out.'),
                       (Post 'TM1' 1 (Rel -5) 'regular' 'text' 'Meetings cannot start.'), (Post 'TM1' 2 (Rel -4) 'strategic' 'text' 'Root cause found.'),
                       (Post 'IN1' 1 (Rel -60) 'regular' 'text' 'Sync is late.'))
            Land 'graph-service-issues' @{ Svc_Issue = $issues; Svc_IssuePost = $posts } $when
            Land 'graph-service-messages' @{ Svc_Message = @(
                (Msg 'MC1' 'Retirement of an old setting' 'planForChange' 'high' 1 (Rel 7) (Rel -10) (Rel 60) @('Exchange Online', 'Microsoft Teams') @('Retirement', 'Admin impact')),
                (Msg 'MC2' 'New list view' 'stayInformed' 'normal' 0 $null (Rel -4) $null @('SharePoint Online') @('New feature')),
                (Msg 'MC3' 'Update the agent before the date' 'preventOrFixIssue' 'critical' 0 (Rel 30) (Rel -3) $null @('Microsoft Intune') @('Admin impact')),
                (Msg 'MC4' 'Old change' 'planForChange' 'normal' 1 (Rel -3) (Rel -30) (Rel -1) @('Exchange Online') @()),
                (Msg 'MC5' 'A general note' 'stayInformed' 'normal' 1 $null (Rel -2) $null @() @('Data privacy')),
                (Msg 'MC6' 'Sharing links change' 'planForChange' 'high' 1 (Rel 14) (Rel -1) (Rel 10) @('OneDrive for Business') @('User impact'))) } $when
        }
    }
    finally { Close-MggStore -Store $s }
}
