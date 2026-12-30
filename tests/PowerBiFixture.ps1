# PowerBiFixture.ps1 - dot-sourced by Test-PowerBiReport.ps1: a small store of invented contoso data in the landing tables of the four Power BI admin feeds (and the users feed), so the views of
# reports\powerbi can be checked by hand. No tenant, no network.
#
#   . (Join-Path $PSScriptRoot 'PowerBiFixture.ps1')
#   New-PowerBiFixture -Path <db> -DriverPath <dir> [-NoScan]
#
# People (graph-users): ada (enabled member), ben (DISABLED member), cy (enabled guest), dee (enabled member, a workspace admin); "ghost" is in no list (a deleted account).
# Published to the web (load 1 = yesterday has only W1; load 2 = today has all five):
#   W1 report 'Public sales'   link owner ada      workspace Sales      (also shared to the organisation: both exposures of one item)
#   W2 report 'Old KPIs'       link owner ben      (disabled)           workspace Finance
#   W3 report 'Leaver board'   link owner ghost    (not in the directory, no mail)          workspace Sales
#   W4 dashboard 'Exec dash'   link owner ada      the scan does not return dashboards: "Workspace not scanned"
#   W5 report 'Service export' link owner an application (principal App)                    workspace Sales
# Shared to the whole organisation (today):  W1 (ada), O1 report 'Team report' (cy, a guest) in Sales, O2 report 'HR pack' (ada) in Finance, O3 dataset 'Model' (ada) in Finance,
#   O4 'App copy' = the ORIGINAL report of a report that sits in Sales as an app copy (placed through OriginalReportId).
# Scan (load 1 = Sales only; load 2 = all; a third load FAILED with a workspace X99 that must never show):
#   Sales (Workspace, cap alpha)   admins: ada; members: cy; viewer: a group. 5 reports (R1 W1, R3 W3, R5 W5, R6 O1, R7 app copy of O4), 1 dataset
#   Finance (Workspace, no capacity) admin: ben only (disabled)                    -> workspace-no-owner;  reports R2 (W2), R8 (O2), dataset D1 = O3
#   Orphans (Workspace)            no users at all                                -> workspace-no-owner (users were collected elsewhere in the scan)
#   Classic (type Group)           no users (classic workspaces return none)      -> not judged
#   Team space (Workspace)         admin: a group                                 -> an owner (a group counts)
#   ghost's personal (PersonalGroup) admin: ghost                                 -> workspace-no-owner (personal)
#   dee's personal (PersonalGroup)  admin: dee                                    -> fine
#   Removed (Workspace, state Deleted) no users                                   -> not judged
# Capacities: alpha (P1, West Europe, Active), beta (A2, North Europe, Suspended).
$script:PbFx = @{
    Ada = 'a1000000-0000-0000-0000-000000000001'; Ben = 'a1000000-0000-0000-0000-000000000002'; Cy = 'a1000000-0000-0000-0000-000000000003'; Dee = 'a1000000-0000-0000-0000-000000000004'
    Ghost = 'a1000000-0000-0000-0000-0000000000ff'; App = 'b2000000-0000-0000-0000-0000000000a9'; GroupId = 'c3000000-0000-0000-0000-0000000000a1'
    CapA = 'cc000000-0000-0000-0000-000000000001'; CapB = 'cc000000-0000-0000-0000-000000000002'
    WsSales = 'd1000000-0000-0000-0000-000000000001'; WsFinance = 'd1000000-0000-0000-0000-000000000002'; WsOrphans = 'd1000000-0000-0000-0000-000000000003'
    WsClassic = 'd1000000-0000-0000-0000-000000000004'; WsTeam = 'd1000000-0000-0000-0000-000000000005'; WsGhost = 'd1000000-0000-0000-0000-000000000006'
    WsDee = 'd1000000-0000-0000-0000-000000000007'; WsRemoved = 'd1000000-0000-0000-0000-000000000008'; WsX99 = 'd1000000-0000-0000-0000-000000000099'
    W1 = 'e1000000-0000-0000-0000-000000000001'; W2 = 'e1000000-0000-0000-0000-000000000002'; W3 = 'e1000000-0000-0000-0000-000000000003'; W4 = 'e1000000-0000-0000-0000-000000000004'; W5 = 'e1000000-0000-0000-0000-000000000005'
    O1 = 'e2000000-0000-0000-0000-000000000001'; O2 = 'e2000000-0000-0000-0000-000000000002'; O3 = 'e2000000-0000-0000-0000-000000000003'; O4 = 'e2000000-0000-0000-0000-000000000004'
    R7 = 'e3000000-0000-0000-0000-000000000007'; D0 = 'f1000000-0000-0000-0000-000000000000'
}

function New-PowerBiFixture {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$DriverPath, [switch]$NoScan, [switch]$NoUsers)
    $f = $script:PbFx
    $now = [datetime]::UtcNow
    $day2 = $now.AddMinutes(-30); $day1 = $day2.Date.AddDays(-1).AddHours(12)    # day1 is noon of the calendar day before day2's day, so 'yesterday' holds at any time of the UTC day (now minus 24 hours falls on day2's own day in the first half hour after midnight)
    $f.Day1Date = $day1.ToString('yyyy-MM-dd')
    function Rows($list) { , ([System.Collections.IDictionary[]]@($list)) }
    $root = Split-Path -Parent $PSScriptRoot
    $s = Open-MggStore -Path $Path -DriverPath $DriverPath
    try {
        foreach ($n in 'graph-users', 'powerbi-published-to-web', 'powerbi-shared-to-org', 'powerbi-scan', 'powerbi-capacities') {
            $c = Read-MggCollectorFile -Path (Join-Path $root "collectors\$n.ps1")
            $reg = @{ Store = $s; Name = $c.Name; Shape = $c.Shape; Connector = $c.Connector; CadenceMinutes = $c.CadenceMinutes; Tables = $c.Tables }
            if (@($c.Indexes).Count -gt 0) { $reg.Indexes = $c.Indexes }
            Register-MggFeed @reg
        }
        function Land([string]$feed, [hashtable]$tables, $when, [string]$status = 'Complete') {
            $id = Start-MggLoad -Store $s -Feed $feed -NowUtc $when
            foreach ($t in $tables.Keys) { if (@($tables[$t]).Count -gt 0) { $null = Write-MggRows -Store $s -Table $t -Rows (Rows $tables[$t]) -LoadId $id -NowUtc $when } }
            if ($status -eq 'Complete') { Complete-MggLoad -Store $s -LoadId $id -Status Complete -NowUtc $when.AddMinutes(1) } else { Complete-MggLoad -Store $s -LoadId $id -Status Failed -Error 'powerbi-scan: partial. (test)' -NowUtc $when.AddMinutes(1) }
            $null = Update-MggCurrentView -Store $s -Feed $feed
            $id
        }
        function U($id, $upn, $name, $type, $enabled) { [ordered]@{ Id = $id; UserPrincipalName = $upn; Mail = $(if ($type -eq 'Guest') { 'cy@fabrikam.example' } else { $upn }); DisplayName = $name; UserType = $type; AccountEnabled = $enabled } }
        if (-not $NoUsers) { $null = Land 'graph-users' @{ Entra_User = @(
                (U $f.Ada 'ada@contoso.example' 'Ada Invented' 'Member' 1), (U $f.Ben 'ben@contoso.example' 'Ben Invented' 'Member' 0),
                (U $f.Cy 'cy_fabrikam.example#EXT#@contoso.onmicrosoft.com' 'Cy Guest' 'Guest' 1), (U $f.Dee 'dee@contoso.example' 'Dee Invented' 'Member' 1)) } $day2 }

        function Sh($id, $name, $type, $right, $shareType, $who) {
            $sh = switch ($who) {
                'ada'   { @{ Identifier = 'ada@contoso.example'; GraphId = $f.Ada; Name = 'Ada Invented'; Mail = 'ada@contoso.example'; Pt = 'User'; Ut = 'Member' } }
                'ben'   { @{ Identifier = 'ben@contoso.example'; GraphId = $f.Ben; Name = 'Ben Invented'; Mail = 'ben@contoso.example'; Pt = 'User'; Ut = 'Member' } }
                'cy'    { @{ Identifier = 'cy_fabrikam.example#EXT#@contoso.onmicrosoft.com'; GraphId = $f.Cy; Name = 'Cy Guest'; Mail = 'cy@fabrikam.example'; Pt = 'User'; Ut = 'Guest' } }
                'ghost' { @{ Identifier = $f.Ghost; GraphId = $f.Ghost; Name = 'Former Person'; Mail = $null; Pt = 'User'; Ut = $null } }
                'app'   { @{ Identifier = $f.App; GraphId = $null; Name = 'Export service'; Mail = $null; Pt = 'App'; Ut = $null } } }
            [ordered]@{ ArtifactId = $id; ArtifactName = $name; ArtifactType = $type; AccessRight = $right; ShareType = $shareType; Exposure = $null
                SharerIdentifier = $sh.Identifier; SharerGraphId = $sh.GraphId; SharerDisplayName = $sh.Name; SharerMail = $sh.Mail; SharerPrincipalType = $sh.Pt; SharerUserType = $sh.Ut }
        }
        function Web($id, $name, $type, $who) { $r = Sh $id $name $type 'None' 'PublishToWeb' $who; $r['Exposure'] = 'Internet'; $r }
        function Org($id, $name, $type, $who) { $r = Sh $id $name $type 'Read' 'Link' $who; $r['Exposure'] = 'Organisation'; $r }
        $null = Land 'powerbi-published-to-web' @{ PowerBi_PublishedToWeb = @((Web $f.W1 'Public sales' 'Report' 'ada')) } $day1
        $null = Land 'powerbi-published-to-web' @{ PowerBi_PublishedToWeb = @((Web $f.W1 'Public sales' 'Report' 'ada'), (Web $f.W2 'Old KPIs' 'Report' 'ben'), (Web $f.W3 'Leaver board' 'Report' 'ghost'),
                (Web $f.W4 'Exec dash' 'Dashboard' 'ada'), (Web $f.W5 'Service export' 'Report' 'app')) } $day2
        $null = Land 'powerbi-shared-to-org' @{ PowerBi_SharedToOrg = @((Org $f.W1 'Public sales' 'Report' 'ada'), (Org $f.O1 'Team report' 'Report' 'cy'), (Org $f.O2 'HR pack' 'Report' 'ada'),
                (Org $f.O3 'Model' 'Dataset' 'ada'), (Org $f.O4 'App copy' 'Report' 'ada')) } $day2
        $null = Land 'powerbi-capacities' @{ PowerBi_Capacity = @(
                [ordered]@{ CapacityId = $f.CapA; DisplayName = 'Capacity Alpha'; Sku = 'P1'; Region = 'West Europe'; State = 'Active' }
                [ordered]@{ CapacityId = $f.CapB; DisplayName = 'Capacity Beta'; Sku = 'A2'; Region = 'North Europe'; State = 'Suspended' }) } $day2
        if (-not $NoScan) {
            function Ws($id, $name, $type, $kind, $state, $cap, $rep, $ds, $usr) { [ordered]@{ WorkspaceId = $id; Name = $name; Type = $type; Kind = $kind; State = $state; CapacityId = $cap; IsOnDedicatedCapacity = [int][bool]$cap; IsReadOnly = $null
                DataRetrievalState = $null; ReportCount = $rep; DatasetCount = $ds; UserCount = $usr } }
            function PbRep($id, $name, $ws, $orig = $null) { [ordered]@{ ReportId = $id; Name = $name; ReportType = 'PowerBIReport'; Format = 'PBIR'; DatasetId = $null; DatasetWorkspaceId = $null; WorkspaceId = $ws; SensitivityLabelId = $null; OriginalReportId = $orig; AppId = $null; CreatedDateTime = '2025-01-01T00:00:00Z' } }
            function Us($ws, $ident, $gid, $name, $mail, $pt, $ut, $right) { [ordered]@{ WorkspaceId = $ws; Identifier = $ident; GraphId = $gid; DisplayName = $name; Mail = $mail; PrincipalType = $pt; UserType = $ut; AccessRight = $right } }
            $sales1 = @{ PowerBi_ScanWorkspace = @((Ws $f.WsSales 'Sales' 'Workspace' 'Shared' 'Active' $f.CapA 5 1 3))
                PowerBi_ScanReport = @((PbRep $f.W1 'Public sales' $f.WsSales)); PowerBi_ScanDataset = @()
                PowerBi_ScanWorkspaceUser = @((Us $f.WsSales 'ada@contoso.example' $f.Ada 'Ada Invented' 'ada@contoso.example' 'User' 'Member' 'Admin')) }
            $null = Land 'powerbi-scan' $sales1 $day1
            $all = @{ PowerBi_ScanWorkspace = @(
                    (Ws $f.WsSales 'Sales' 'Workspace' 'Shared' 'Active' $f.CapA 5 1 3), (Ws $f.WsFinance 'Finance' 'Workspace' 'Shared' 'Active' $null 3 1 1), (Ws $f.WsOrphans 'Orphans' 'Workspace' 'Shared' 'Active' $null 0 0 0),
                    (Ws $f.WsClassic 'Classic' 'Group' 'Shared' 'Active' $null 0 0 0), (Ws $f.WsTeam 'Team space' 'Workspace' 'Shared' 'Active' $null 0 0 1), (Ws $f.WsGhost 'Former Person personal' 'PersonalGroup' 'Personal' 'Active' $null 0 0 1),
                    (Ws $f.WsDee 'Dee personal' 'PersonalGroup' 'Personal' 'Active' $null 0 0 1), (Ws $f.WsRemoved 'Removed' 'Workspace' 'Shared' 'Deleted' $null 0 0 0))
                PowerBi_ScanReport = @((PbRep $f.W1 'Public sales' $f.WsSales), (PbRep $f.W3 'Leaver board' $f.WsSales), (PbRep $f.W5 'Service export' $f.WsSales), (PbRep $f.O1 'Team report' $f.WsSales),
                    (PbRep $f.R7 '[App] App copy' $f.WsSales $f.O4), (PbRep $f.W2 'Old KPIs' $f.WsFinance), (PbRep $f.O2 'HR pack' $f.WsFinance))
                PowerBi_ScanDataset = @([ordered]@{ DatasetId = $f.O3; Name = 'Model'; WorkspaceId = $f.WsFinance; TargetStorageMode = 'Abf'; ContentProviderType = $null; ConfiguredBy = 'ben@contoso.example'; SensitivityLabelId = $null })
                PowerBi_ScanWorkspaceUser = @(
                    (Us $f.WsSales 'ada@contoso.example' $f.Ada 'Ada Invented' 'ada@contoso.example' 'User' 'Member' 'Admin'), (Us $f.WsSales 'cy_fabrikam.example#EXT#@contoso.onmicrosoft.com' $f.Cy 'Cy Guest' 'cy@fabrikam.example' 'User' 'Guest' 'Member'),
                    (Us $f.WsSales $f.GroupId $f.GroupId 'Everyone in Sales' $null 'Group' $null 'Viewer'),
                    (Us $f.WsFinance 'ben@contoso.example' $f.Ben 'Ben Invented' 'ben@contoso.example' 'User' 'Member' 'Admin'),
                    (Us $f.WsTeam $f.GroupId $f.GroupId 'Team group' $null 'Group' $null 'Admin'),
                    (Us $f.WsGhost $f.Ghost $f.Ghost 'Former Person' $null 'User' $null 'Admin'),
                    (Us $f.WsDee 'dee@contoso.example' $f.Dee 'Dee Invented' 'dee@contoso.example' 'User' 'Member' 'Admin')) }
            $null = Land 'powerbi-scan' $all $day2
            # a partial scan: its load ends Failed, so its rows are never current
            $null = Land 'powerbi-scan' @{ PowerBi_ScanWorkspace = @((Ws $f.WsX99 'Must never show' 'Workspace' 'Shared' 'Active' $null 0 0 0)) } $now.AddMinutes(-5) 'Failed'
        }
        foreach ($n in 'graph-users', 'powerbi-published-to-web', 'powerbi-shared-to-org', 'powerbi-scan', 'powerbi-capacities') { $null = Sync-MggIndexes -Store $s -Feed $n -Analyze }
    }
    finally { Close-MggStore -Store $s }
}
