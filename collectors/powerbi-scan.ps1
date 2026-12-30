<#mgg
name: powerbi-scan
shape: sweep
completeness: list
shrinkMinPercent: 50
shrinkMinRows: 1
connector: powerbi
cadenceMinutes: 1440
tables: PowerBi_ScanWorkspace, PowerBi_ScanReport, PowerBi_ScanDataset, PowerBi_ScanWorkspaceUser
indexes: PowerBi_ScanWorkspace(WorkspaceId), PowerBi_ScanReport(ReportId), PowerBi_ScanDataset(DatasetId), PowerBi_ScanWorkspaceUser(WorkspaceId)
permissions: Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs and the detailed metadata (tenant settings, through a security group)
purpose: Which Power BI workspaces, reports, datasets and workspace roles exist, from the light metadata scan.
source: Power BI admin REST API GET /admin/workspaces/modified, then POST /admin/workspaces/getInfo (a read-only request), scanStatus and scanResult
description: The Power BI metadata scan (light): every workspace, personal ones as their own kind, with its reports, datasets and the people with a role on the workspace (owner, member, viewer). Groups of at most 100 workspaces, one at a time. No lineage, schema or expressions; nothing about what a person opened.
#>
param($Item, $Context)

# The admin metadata scanner, light scan. Written from the Microsoft Learn pages (read in December 2026; not run against a tenant):
#   "Admin - WorkspaceInfo GetModifiedWorkspaces - REST API (Power BI Power BI REST APIs)"  GET  /admin/workspaces/modified[?modifiedSince&excludePersonalWorkspaces&excludeInActiveWorkspaces]
#        answer: a bare JSON array [ { id } ]; without modifiedSince "the IDs of all workspaces in the organization are returned"; limit "Maximum 30 requests per hour".
#   "Admin - WorkspaceInfo PostWorkspaceInfo - REST API (Power BI Power BI REST APIs)"      the scan request for 1 to 100 workspace ids, query lineage, datasourceDetails, datasetSchema, datasetExpressions,
#        getArtifactUsers (booleans); answer 202 { id, createdDateTime, status }; limits "Maximum 500 requests per hour" and "Maximum 16 simultaneous requests".
#   "Admin - WorkspaceInfo GetScanStatus - REST API (Power BI Power BI REST APIs)"           GET  /admin/workspaces/scanStatus/{scanId}   answer { id, createdDateTime, status, error }; limit "Maximum 10,000 requests per hour".
#   "Admin - WorkspaceInfo GetScanResult - REST API (Power BI Power BI REST APIs)"           GET  /admin/workspaces/scanResult/{scanId}   "Only make this API call after a successful GetScanStatus"; the result stays
#        available 24 hours; limit "Maximum 500 requests per hour". Answer { workspaces: [ WorkspaceInfo ], datasourceInstances, misconfiguredDatasourceInstances }.
#   Every one of them: a Fabric administrator or a service principal; a service principal "must not have any admin-consent required permissions for Power BI set on it in the Azure portal";
#   the scope Tenant.Read.All is for delegated sign-in only and must not be present for a service principal.
# What is asked for: lineage=false, datasourceDetails=false, datasetSchema=false, datasetExpressions=false (the light scan) and getArtifactUsers=true, because the page says the workspace users list
# "is returned only when explicitly requested". The answer may then carry users on every report and dataset: they are not kept (who may open an item is not collected, and nothing about what
# a person opened). Kept: workspaces (id, name, type, state, capacity id, dedicated capacity, read-only), reports (id, name, type, format, dataset id, workspace id, sensitivity label id), datasets
# (id, name, workspace id, storage mode, the dataset owner "configuredBy", label id) and the people with a right on a workspace (identifier, graph id, display name, mail, principal type, access right
# Admin, Member, Contributor or Viewer). Not kept: createdBy and modifiedBy of an item, descriptions, tables, columns, measures, expressions, roles, data sources, upstream links, tags.
# Personal workspaces: the list call has the parameter excludePersonalWorkspaces, so they are in the list unless excluded; this feed asks for them (false) and keeps them with Kind = Personal
# (the type the scan gives is expected to be PersonalGroup, as in the page's artifact type list; any type that starts with Personal is the kind Personal, Workspace and Group are Shared).
# The API does not forbid scanning them; what it returns for them (an owner as the only user, reports in My workspace) is to be seen on a tenant.
#
# THE ONE RESULT RULE. A run ends complete, partial, empty or failed; only a complete run replaces what a reader sees.
#   - a group of ids is collected whole (request, status polled up to pollTimeoutSeconds, result read and checked) and only then are its rows written, so a retry cannot duplicate rows;
#   - a group that failed or timed out is tried again after all the others (retryPasses, default 1); a group that still fails makes the run PARTIAL: the load ends Failed with a message that names
#     the numbers, and nothing of it is shown: the _Current views show the newest Complete load (DESIGN.md section 5), so the previous complete data stays visible. The engine has no
#     "partial" state for a sweep (Partial is for visit feeds), so this is the existing mechanism: a load that did not end Complete is not current;
#   - no workspace in the list: an empty list is not an error of the collector: the engine's shrink guard (header completeness list, shrinkMinPercent and shrinkMinRows, docs\completeness.md) holds a load that has fewer than half the rows of the previous Complete load, so an empty list after a list with rows is HELD and the previous load stays current (acceptShrink accepts it once, console: Feeds, Accept a smaller load); an empty list after an empty list, or a first run that finds nothing, is a complete load with no rows.
#   - the shape of every answer is checked before it is used (the list must be a list, the result must hold a list of workspaces); a wrong shape is an error for that group, not one row.
#   - a group whose scan result holds no workspace at all for a request of one or more is counted as failed, never as an empty success.
# Errors that cannot get better stop the run at once and are not retried per group: access denied (the tenant setting or the admin consent of the app) and a throttling answer that is too long to wait for.
# Limits and pacing: one group at a time (the limit is 16 at once); a pause of paceSeconds (default 8) before every request for a scan, which keeps the run under 450 scans an hour (500 allowed;
# the result read has the same limit); the list is one call (30 an hour); status is polled every pollSeconds growing to 30 seconds. 100 workspaces a scan: a tenant of N workspaces needs N/100
# scans, so about an hour at the pace above and more when the service is slow: a run that has no time to finish is a failed run, never a partial view.
# Settings (collectors.powerbi-scan): groupSize (default 100, 1 to 100), pollSeconds (5, 1 to 60), pollTimeoutSeconds (900, 10 to 7200), paceSeconds (8, 0 to 120), retryPasses (1, 0 to 3),
#   getUsers (true: ask for getArtifactUsers), shrinkMinPercent, shrinkMinRows, acceptShrink (the engine's).
# VERIFY ON TENANT: (1) that the list without modifiedSince returns every workspace including personal ones and inactive ones, and whether the answer is complete for a very large tenant (no paging is documented);
#   (2) the status values (the page names none: NotStarted, Running and Succeeded are expected; Failed or Error end the group, any other value is polled until the timeout); (3) that getArtifactUsers=true
#   fills users on a workspace and what it holds for a personal workspace; (4) that isReadOnly and dataRetrievalState exist on a workspace of the scan answer (the page's WorkspaceInfo list has no isReadOnly: the column is empty when
#   the answer has none); (5) the type string of a personal workspace; (6) that the scan of a workspace the service principal cannot see in the list is refused or empty; (7) the tenant settings (Learn: "Enable service principal authentication for admin APIs - Microsoft Fabric" and "Set up metadata scanning in an organization - Microsoft Fabric"): "Service principals can
#   access read-only admin APIs" for the security group the app belongs to (this page lists all four scan calls and both widely shared lists as supported), whether "Enhance admin APIs responses with detailed metadata" is needed for the
#   users and the dataset owners in the answer (the DAX and mashup setting is not needed), and that the app has no Power BI permission that needs admin consent; (8) the real durations of a scan of 100 workspaces, to set pollTimeoutSeconds.

function Get-Text($Value) { if ($null -eq $Value) { $null } else { $t = ([string]$Value).Trim(); if ($t) { $t } else { $null } } }
function Get-Number($Name, [int]$Default, [int]$Min, [int]$Max) {
    $v = $Context.settings[$Name]
    if ($null -eq $v -or "$v" -eq '') { return $Default }
    [math]::Min($Max, [math]::Max($Min, [int]$v))
}
function Test-List($Value) { ($null -eq $Value) -or (($Value -isnot [System.Collections.IDictionary]) -and ($Value -isnot [string]) -and ($Value -is [System.Collections.IEnumerable])) }
function Get-Label($Entry) { $l = $Entry['sensitivityLabel']; if ($l -is [System.Collections.IDictionary]) { Get-Text $l['labelId'] } }

$groupSize = Get-Number 'groupSize' 100 1 100
$pollSeconds = Get-Number 'pollSeconds' 5 1 60
$pollTimeout = Get-Number 'pollTimeoutSeconds' 900 10 7200
$paceSeconds = Get-Number 'paceSeconds' 8 0 120
$retryPasses = Get-Number 'retryPasses' 1 0 3
$getUsers = if ([string]$Context.settings['getUsers'] -in 'false', 'False', '0', 'no') { 'false' } else { 'true' }
$run = @{ Scans = 0 }

# One group: the scan request, the status until it succeeds (or the time is up), the result. Returns @{ Ok; Error; Rows } and writes nothing.
function Invoke-ScanGroup([string[]]$Ids, [int]$No) {
    try {
        if ($run.Scans -gt 0 -and $paceSeconds -gt 0) { Wait-MggSeconds $paceSeconds }
        $run.Scans++
        $body = @{ workspaces = @($Ids) }
        $ask = Invoke-MggApi -Connector powerbi -Uri "/admin/workspaces/getInfo?lineage=false&datasourceDetails=false&datasetSchema=false&datasetExpressions=false&getArtifactUsers=$getUsers" -Method POST -Body $body -ReadPost
        if ($ask.Body -isnot [System.Collections.IDictionary] -or -not (Get-Text $ask.Body['id']) -or (Get-Text $ask.Body['id']) -notmatch '^[0-9A-Fa-f-]{36}$') { throw "group ${No}: the scan request did not answer with a scan id" }
        $scanId = Get-Text $ask.Body['id']

        $waited = 0; $interval = $pollSeconds
        while ($true) {
            $st = Invoke-MggApi -Connector powerbi -Uri "/admin/workspaces/scanStatus/$scanId"
            if ($st.Body -isnot [System.Collections.IDictionary]) { throw "group ${No}: the scan status is not a JSON object" }
            $status = Get-Text $st.Body['status']
            if ($status -eq 'Succeeded') { break }
            if ($status -in 'Failed', 'Error') { throw "group ${No}: the scan ended with status $status" }
            if ($waited -ge $pollTimeout) { throw "group ${No}: the scan did not finish within $pollTimeout seconds (last status: $status)" }
            Wait-MggSeconds $interval
            $waited += $interval
            $interval = [math]::Min(30, $interval + $pollSeconds)
        }

        $res = Invoke-MggApi -Connector powerbi -Uri "/admin/workspaces/scanResult/$scanId"
        if ($res.Body -isnot [System.Collections.IDictionary] -or -not $res.Body.Contains('workspaces') -or -not (Test-List $res.Body['workspaces'])) { throw "group ${No}: the scan result has no list of workspaces" }
        $wsList = @($res.Body['workspaces'])
        if ($wsList.Count -eq 0) { throw "group ${No}: the scan result holds no workspace for $($Ids.Count) requested" }

        $rows = @{ W = [System.Collections.Generic.List[object]]::new(); R = [System.Collections.Generic.List[object]]::new(); D = [System.Collections.Generic.List[object]]::new(); U = [System.Collections.Generic.List[object]]::new() }
        foreach ($w in $wsList) {
            if ($w -isnot [System.Collections.IDictionary] -or -not (Get-Text $w['id'])) { throw "group ${No}: a workspace of the result has no id" }
            foreach ($k in 'reports', 'datasets', 'users') { if (-not (Test-List $w[$k])) { throw "group ${No}: $k of a workspace is not a list" } }
            $wid = Get-Text $w['id']
            $type = Get-Text $w['type']
            $reports = @(@($w['reports']) | Where-Object { $null -ne $_ }); $datasets = @(@($w['datasets']) | Where-Object { $null -ne $_ }); $users = @(@($w['users']) | Where-Object { $null -ne $_ })
            $rows.W.Add([ordered]@{ WorkspaceId = $wid; Name = (Get-Text $w['name']); Type = $type; Kind = $(if ($type -match '^Personal') { 'Personal' } elseif ($type -in 'Workspace', 'Group') { 'Shared' } else { 'Other' })
                State = (Get-Text $w['state']); CapacityId = (Get-Text $w['capacityId']); IsOnDedicatedCapacity = $w['isOnDedicatedCapacity']; IsReadOnly = $w['isReadOnly']
                DataRetrievalState = (Get-Text $w['dataRetrievalState']); ReportCount = $reports.Count; DatasetCount = $datasets.Count; UserCount = $users.Count })
            foreach ($x in $reports) {
                if ($x -isnot [System.Collections.IDictionary] -or -not (Get-Text $x['id'])) { throw "group ${No}: a report has no id" }
                $rows.R.Add([ordered]@{ ReportId = (Get-Text $x['id']); Name = (Get-Text $x['name']); ReportType = (Get-Text $x['reportType']); Format = (Get-Text $x['format'])
                    DatasetId = (Get-Text $x['datasetId']); DatasetWorkspaceId = (Get-Text $x['datasetWorkspaceId']); WorkspaceId = $wid; SensitivityLabelId = (Get-Label $x)
                    OriginalReportId = (Get-Text $x['originalReportId']); AppId = (Get-Text $x['appId']); CreatedDateTime = (Get-Text $x['createdDateTime']) })
            }
            foreach ($x in $datasets) {
                if ($x -isnot [System.Collections.IDictionary] -or -not (Get-Text $x['id'])) { throw "group ${No}: a dataset has no id" }
                $rows.D.Add([ordered]@{ DatasetId = (Get-Text $x['id']); Name = (Get-Text $x['name']); WorkspaceId = $wid; TargetStorageMode = (Get-Text $x['targetStorageMode'])
                    ContentProviderType = (Get-Text $x['ContentProviderType']); ConfiguredBy = (Get-Text $x['configuredBy']); SensitivityLabelId = (Get-Label $x) })
            }
            foreach ($x in $users) {
                if ($x -isnot [System.Collections.IDictionary]) { throw "group ${No}: a user of a workspace is not an object" }
                $rows.U.Add([ordered]@{ WorkspaceId = $wid; Identifier = (Get-Text $x['identifier']); GraphId = (Get-Text $x['graphId']); DisplayName = (Get-Text $x['displayName'])
                    Mail = (Get-Text $x['emailAddress']); PrincipalType = (Get-Text $x['principalType']); UserType = (Get-Text $x['userType']); AccessRight = (Get-Text $x['groupUserAccessRight']) })
            }
        }
        @{ Ok = $true; Error = $null; Rows = $rows }
    }
    catch {
        $o = Get-MggOutcome -ErrorRecord $_
        # what cannot get better by trying the next group stops the run: no permission, or a throttling answer that is too long to wait for
        if ($o.outcome -eq 'Retry' -or $o['disposition'] -eq 'Denied') { throw }
        @{ Ok = $false; Error = [string]$o.error; Rows = $null }
    }
}

# 1. the list of workspace ids (a bare JSON array). The HTTP layer hands a one-element array over as an object, so the text is read again here, keeping the array.
$list = Invoke-MggApi -Connector powerbi -Uri '/admin/workspaces/modified?excludePersonalWorkspaces=false&excludeInActiveWorkspaces=false' -AllowArray
$rawText = ([string]$list.Raw).Trim()
if (-not $rawText.StartsWith('[')) { throw 'powerbi-scan: the workspace list is not a JSON array' }
$entries = ConvertFrom-Json -InputObject $rawText -AsHashtable -NoEnumerate
if ($entries -is [System.Collections.IDictionary] -or $entries -is [string] -or $entries -isnot [System.Collections.IEnumerable]) { throw 'powerbi-scan: the workspace list is not a JSON array' }
$ids = [System.Collections.Generic.List[string]]::new(); $seenId = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($e in @($entries)) {
    if ($e -isnot [System.Collections.IDictionary]) { throw 'powerbi-scan: an entry of the workspace list is not an object' }
    $id = Get-Text $e['id']
    if (-not $id -or $id -notmatch '^[0-9A-Fa-f-]{36}$') { throw 'powerbi-scan: an entry of the workspace list has no workspace id' }
    if ($seenId.Add($id)) { $ids.Add($id) }
}
if ($ids.Count -eq 0) { return }      # nothing to scan: the load is complete with no row, or held by the shrink guard when the previous load had rows

# 2. the groups, one at a time; a failed group waits for the retry passes
$groups = [System.Collections.Generic.List[object]]::new()
for ($i = 0; $i -lt $ids.Count; $i += $groupSize) { $groups.Add(@{ No = $groups.Count + 1; Ids = [string[]]@($ids.GetRange($i, [math]::Min($groupSize, $ids.Count - $i))) }) }
$ok = 0; $lastError = $null
$pending = @($groups)
for ($pass = 0; $pass -le $retryPasses -and $pending.Count -gt 0; $pass++) {
    $failed = [System.Collections.Generic.List[object]]::new()
    foreach ($g in $pending) {
        $r = Invoke-ScanGroup $g.Ids $g.No
        if ($r.Ok) {
            foreach ($x in $r.Rows.W) { Write-MggRow -Table PowerBi_ScanWorkspace -Row $x }
            foreach ($x in $r.Rows.R) { Write-MggRow -Table PowerBi_ScanReport -Row $x }
            foreach ($x in $r.Rows.D) { Write-MggRow -Table PowerBi_ScanDataset -Row $x }
            foreach ($x in $r.Rows.U) { Write-MggRow -Table PowerBi_ScanWorkspaceUser -Row $x }
            $ok++
        }
        else { $failed.Add($g); $lastError = $r.Error }
    }
    $pending = @($failed)
}

# 3. the result of the run
if ($pending.Count -gt 0) {
    $kind = if ($ok -eq 0) { 'failed' } else { 'partial' }
    Stop-MggItem -Fail "powerbi-scan: $kind. $($pending.Count) of $($groups.Count) groups of up to $groupSize workspaces could not be scanned after $($retryPasses + 1) tries (first group: $($pending[0].No); last error: $lastError). Nothing of this run is shown; the previous complete scan stays current."
}
