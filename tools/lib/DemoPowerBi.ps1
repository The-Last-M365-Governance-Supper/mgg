# DemoPowerBi.ps1 - the demo area of the Power BI report (reports\powerbi): items published to the web, links shared with the whole organisation, the metadata scan (workspaces, reports,
# datasets, the people with a role on a workspace) and the capacities. Invented (contoso, invented names); dot-sourced by tools\New-MggDemoStore.ps1; see DemoCore.ps1 for the helpers.
# Feeds landed: powerbi-published-to-web, powerbi-shared-to-org, powerbi-scan, powerbi-capacities. Reads the world's people ($ctx.Users): run it after Identity.
# Planted on purpose, a few of each finding: items published to the web (one whose link owner is disabled, one whose link owner is no longer in the directory, one that the scan cannot place,
# one owned by an application), links shared with the organisation (one owned by a guest, one by a disabled person), workspaces with no active owner (an orphan, one whose only Admin
# is disabled, the personal workspace of a deleted account). The scan has four loads; the items appear over the weeks, so "first seen" differs.

function Add-MggDemoPowerBi($ctx) {
    $total = 0
    $members = @($ctx.Users | Where-Object { $_.Type -eq 'Member' -and $_.Enabled -eq 1 })
    $disabled = @($ctx.Users | Where-Object { $_.Type -eq 'Member' -and $_.Enabled -eq 0 })
    $guests = @($ctx.Users | Where-Object { $_.Type -eq 'Guest' -and $_.Enabled -eq 1 })
    if ($members.Count -lt 12 -or $disabled.Count -lt 2 -or $guests.Count -lt 1) { return 0 }       # a world too small for the story: nothing is landed
    $dis1 = $disabled[0]; $dis2 = $disabled[1]; $guest = $guests[0]
    $gone = [pscustomobject]@{ Id = (Demo-Guid 'pbi-gone' 1); Display = 'Robin Quartermain'; Upn = 'robin.quartermain@contoso.com'; Mail = $null }
    $appId = Demo-Guid 'pbi-app' 1
    function Person($u, [string]$Kind = 'User') {
        if ($Kind -eq 'App') { return @{ Identifier = $appId; GraphId = $null; Name = 'Contoso Export Service'; Mail = $null; Pt = 'App'; Ut = $null } }
        @{ Identifier = $u.Upn; GraphId = $u.Id; Name = $u.Display; Mail = $(if ($u.Mail) { $u.Mail } else { $null }); Pt = 'User'; Ut = $(if ($u.Type -eq 'Guest') { 'Guest' } else { 'Member' }) }
    }
    # the gone person has no mail and an identifier that is their id (what the service gives for an account that was deleted)
    function GonePerson { @{ Identifier = $gone.Id; GraphId = $gone.Id; Name = $gone.Display; Mail = $null; Pt = 'User'; Ut = $null } }

    # ---- capacities
    $capA = Demo-Guid 'pbi-cap' 1; $capB = Demo-Guid 'pbi-cap' 2; $capC = Demo-Guid 'pbi-cap' 3
    $capDates = @(-14, 0) | ForEach-Object { $ctx.Now.AddDays($_).AddMinutes(-25) }
    $total += Demo-LandSweep $ctx -Feed 'powerbi-capacities' -Dates $capDates -Build {
        param($when, $isNewest)
        @{ PowerBi_Capacity = @(
            [ordered]@{ CapacityId = $capA; DisplayName = 'Contoso Premium West'; Sku = 'P1'; Region = 'West Europe'; State = 'Active' }
            [ordered]@{ CapacityId = $capB; DisplayName = 'Contoso Fabric North'; Sku = 'F64'; Region = 'North Europe'; State = 'Active' }
            [ordered]@{ CapacityId = $capC; DisplayName = 'Contoso Embedded Test'; Sku = 'A2'; Region = 'West Europe'; State = $(if ($isNewest) { 'Suspended' } else { 'Active' }) }) }
    }

    # ---- workspaces: name, owner (admin), kind, capacity, state, members
    $ws = [System.Collections.Generic.List[object]]::new()
    function AddWs([string]$Name, $Admin, [string]$Kind = 'Shared', $Cap = $null, [string]$State = 'Active', [string]$Type = 'Workspace', $Admins = $null, $Extra = @()) {
        $i = $ws.Count + 1
        $ws.Add([pscustomobject]@{ Id = (Demo-Guid 'pbi-ws' $i); Name = $Name; Admin = $Admin; Admins = @($Admins); Kind = $Kind; Cap = $Cap; State = $State; Type = $Type; Extra = @($Extra); Reports = [System.Collections.Generic.List[object]]::new(); Datasets = [System.Collections.Generic.List[object]]::new() })
    }
    AddWs 'Finance Reporting' (Person $members[0]) 'Shared' $capA
    AddWs 'Sales Dashboards' (Person $members[1]) 'Shared' $capA
    AddWs 'HR Analytics' (Person $members[2]) 'Shared' $capB
    AddWs 'Operations Weekly' (Person $members[3]) 'Shared' $null
    AddWs 'Marketing Campaigns' (Person $members[4]) 'Shared' $capB
    AddWs 'Procurement KPIs' (Person $dis1) 'Shared' $null                    # the only Admin is disabled
    AddWs 'Legacy Reports' $null 'Shared' $null                               # no Admin at all
    AddWs 'Training Sandbox' (Person $members[5]) 'Shared' $capC
    AddWs 'Executive Board' (Person $members[6]) 'Shared' $capA
    AddWs 'Customer Support' (Person $members[7]) 'Shared' $null
    AddWs 'Classic Reporting' $null 'Shared' $null 'Active' 'Group'           # a classic workspace: the scan returns no users for it
    AddWs 'Removed Pilot' $null 'Shared' $null 'Deleted'
    AddWs "$($members[8].Display) personal" (Person $members[8]) 'Personal' $null 'Active' 'PersonalGroup'
    AddWs "$($dis2.Display) personal" (Person $dis2) 'Personal' $null 'Active' 'PersonalGroup'
    AddWs "$($gone.Display) personal" (GonePerson) 'Personal' $null 'Active' 'PersonalGroup'
    $wsBy = @{}; foreach ($w in $ws) { $wsBy[$w.Name] = $w }
    # reports and datasets
    $cnt = @{ n = 0 }
    function AddReport($w, [string]$Name, [string]$Kind = 'PowerBIReport', $Orig = $null) {
        $cnt.n++; $r = [pscustomobject]@{ Id = (Demo-Guid 'pbi-rep' $cnt.n); Name = $Name; Kind = $Kind; Ws = $w; Dataset = (Demo-Guid 'pbi-ds' $cnt.n); Orig = $Orig }
        $w.Reports.Add($r); $w.Datasets.Add([pscustomobject]@{ Id = $r.Dataset; Name = "$Name model"; Owner = $(if ($w.Admin) { $w.Admin.Identifier } else { $null }) }); $r
    }
    $rep = @{}
    foreach ($spec in @(
            @('Finance Reporting', 'Monthly close'), @('Finance Reporting', 'Cash position'), @('Finance Reporting', 'Budget vs actual'),
            @('Sales Dashboards', 'Pipeline overview'), @('Sales Dashboards', 'Regional targets'), @('Sales Dashboards', 'Public product catalogue'),
            @('HR Analytics', 'Headcount'), @('HR Analytics', 'Attrition and hiring'),
            @('Operations Weekly', 'Weekly operations'), @('Operations Weekly', 'Incident trend'),
            @('Marketing Campaigns', 'Campaign results'), @('Marketing Campaigns', 'Web traffic'),
            @('Procurement KPIs', 'Supplier scorecard'), @('Legacy Reports', 'Old KPI pack'), @('Legacy Reports', 'Leaver dashboard'),
            @('Training Sandbox', 'Training demo'), @('Executive Board', 'Board pack'), @('Customer Support', 'Support volume'))) {
        $rep[$spec[1]] = AddReport $wsBy[$spec[0]] $spec[1]
    }
    $copy = AddReport $wsBy['Customer Support'] '[App] Support volume' 'PowerBIReport' $rep['Support volume'].Id
    $people = @($members | Select-Object -Skip 9 -First 6)
    $scanDates = @(-21, -14, -7, 0) | ForEach-Object { $ctx.Now.AddDays($_).AddMinutes(-40) }
    $total += Demo-LandSweep $ctx -Feed 'powerbi-scan' -Dates $scanDates -Build {
        param($when, $isNewest)
        $first = ($when -le $ctx.Now.AddDays(-20))          # the first load only knows the first nine workspaces
        $wsRows = [System.Collections.Generic.List[object]]::new(); $repRows = [System.Collections.Generic.List[object]]::new(); $dsRows = [System.Collections.Generic.List[object]]::new(); $usRows = [System.Collections.Generic.List[object]]::new()
        $n = 0
        foreach ($w in $ws) {
            $n++; if ($first -and $n -gt 9) { continue }
            $users = [System.Collections.Generic.List[object]]::new()
            if ($w.Admin) { $users.Add(@{ P = $w.Admin; Right = 'Admin' }) }
            if ($w.Kind -eq 'Shared' -and $w.Type -ne 'Group' -and $w.State -eq 'Active') {
                $users.Add(@{ P = (Person $people[$n % $people.Count]); Right = 'Member' }); $users.Add(@{ P = (Person $people[($n + 2) % $people.Count]); Right = 'Viewer' })
            }
            if ($w.Name -eq 'Sales Dashboards') { $users.Add(@{ P = (Person $guest); Right = 'Contributor' }) }
            if ($w.Type -eq 'Group' -or $w.Name -eq 'Legacy Reports') { $users.Clear() }
            $wsRows.Add([ordered]@{ WorkspaceId = $w.Id; Name = $w.Name; Type = $w.Type; Kind = $w.Kind; State = $w.State; CapacityId = $w.Cap; IsOnDedicatedCapacity = [int][bool]$w.Cap; IsReadOnly = $null
                DataRetrievalState = $null; ReportCount = $w.Reports.Count; DatasetCount = $w.Datasets.Count; UserCount = $users.Count })
            foreach ($r in $w.Reports) { $repRows.Add([ordered]@{ ReportId = $r.Id; Name = $r.Name; ReportType = $r.Kind; Format = 'PBIR'; DatasetId = $r.Dataset; DatasetWorkspaceId = $null; WorkspaceId = $w.Id; SensitivityLabelId = $(if ($w.Name -in 'Finance Reporting', 'HR Analytics') { Demo-Guid 'pbi-label' 1 } else { $null })
                OriginalReportId = $r.Orig; AppId = $null; CreatedDateTime = (Demo-Iso $ctx.Now.AddDays(-200)) }) }
            foreach ($d in $w.Datasets) { $dsRows.Add([ordered]@{ DatasetId = $d.Id; Name = $d.Name; WorkspaceId = $w.Id; TargetStorageMode = 'Abf'; ContentProviderType = 'PbixInImportMode'; ConfiguredBy = $d.Owner; SensitivityLabelId = $null }) }
            foreach ($u in $users) { $p = $u.P; $usRows.Add([ordered]@{ WorkspaceId = $w.Id; Identifier = $p.Identifier; GraphId = $p.GraphId; DisplayName = $p.Name; Mail = $p.Mail; PrincipalType = $p.Pt; UserType = $p.Ut; AccessRight = $u.Right }) }
        }
        @{ PowerBi_ScanWorkspace = $wsRows; PowerBi_ScanReport = $repRows; PowerBi_ScanDataset = $dsRows; PowerBi_ScanWorkspaceUser = $usRows }
    }

    # ---- the two lists of widely shared items; From = the index of the scan load at which the item first appears (0 = oldest)
    function Item($Rep, [string]$Kind, $Person, [int]$From, [string]$Name = $null, [string]$Id = $null) { [pscustomobject]@{ Id = $(if ($Id) { $Id } else { $Rep.Id }); Name = $(if ($Name) { $Name } else { $Rep.Name }); Kind = $Kind; P = $Person; From = $From } }
    $webItems = @(
        (Item $rep['Public product catalogue'] 'Report' (Person $members[1]) 0)
        (Item $rep['Campaign results'] 'Report' (Person $members[4]) 1)
        (Item $rep['Old KPI pack'] 'Report' (Person $dis1) 1)                                  # link owner disabled
        (Item $rep['Leaver dashboard'] 'Report' (GonePerson) 2)                                 # link owner no longer in the directory
        (Item $null 'Dashboard' (Person $members[6]) 2 'Board summary dashboard' (Demo-Guid 'pbi-dash' 1))   # the scan does not return dashboards
        (Item $rep['Web traffic'] 'Report' (Person $null 'App') 3))                            # owned by an application
    $orgItems = @(
        (Item $rep['Monthly close'] 'Report' (Person $members[0]) 0)
        (Item $rep['Cash position'] 'Report' (Person $members[0]) 1)
        (Item $rep['Pipeline overview'] 'Report' (Person $members[1]) 0)
        (Item $rep['Headcount'] 'Report' (Person $members[2]) 1)
        (Item $rep['Weekly operations'] 'Report' (Person $members[3]) 2)
        (Item $rep['Supplier scorecard'] 'Report' (Person $dis1) 1)                             # link owner disabled
        (Item $rep['Training demo'] 'Report' (Person $guest) 2)                                 # link owner is a guest
        (Item $rep['Board pack'] 'Report' (Person $members[6]) 3)
        (Item $null 'Report' (Person $members[7]) 3 'Support volume' $rep['Support volume'].Id)
        (Item $null 'Dataset' (Person $members[0]) 2 'Budget vs actual model' ($wsBy['Finance Reporting'].Datasets[2].Id)))
    foreach ($spec in @(@('powerbi-published-to-web', 'PowerBi_PublishedToWeb', $webItems, 'PublishToWeb', 'None', 'Internet'), @('powerbi-shared-to-org', 'PowerBi_SharedToOrg', $orgItems, 'Link', 'Read', 'Organisation'))) {
        $feed = $spec[0]; $table = $spec[1]; $items = $spec[2]; $shareType = $spec[3]; $right = $spec[4]; $exposure = $spec[5]
        $total += Demo-LandSweep $ctx -Feed $feed -Dates $scanDates -Build {
            param($when, $isNewest)
            $idx = [array]::IndexOf(@($scanDates), $when)
            @{ $table = @($items | Where-Object { $_.From -le $idx } | ForEach-Object { $p = $_.P
                    [ordered]@{ ArtifactId = $_.Id; ArtifactName = $_.Name; ArtifactType = $_.Kind; AccessRight = $right; ShareType = $shareType; Exposure = $exposure
                        SharerIdentifier = $p.Identifier; SharerGraphId = $p.GraphId; SharerDisplayName = $p.Name; SharerMail = $p.Mail; SharerPrincipalType = $p.Pt; SharerUserType = $p.Ut } }) }
        }
    }
    $total
}
