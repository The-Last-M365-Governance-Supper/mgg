<#mgg
name: graph-directory-audit-licences
shape: delta
completeness: rolling
connector: graph
cadenceMinutes: 1440
tables: Entra_LicenceAudit, Entra_LicenceAuditTarget, Entra_LicenceAuditProperty, Entra_LicenceAuditRun, Entra_LicenceAuditDropped
identity: Entra_LicenceAudit(Id), Entra_LicenceAuditTarget(EntryId, TargetNo), Entra_LicenceAuditProperty(EntryId, TargetNo, PropertyNo), Entra_LicenceAuditRun(RunUtc), Entra_LicenceAuditDropped(RunUtc, ActivityDisplayName)
indexes: Entra_LicenceAudit(Id), Entra_LicenceAuditTarget(EntryId), Entra_LicenceAuditTarget(TargetId), Entra_LicenceAuditProperty(EntryId)
permissions: Microsoft Graph AuditLog.Read.All and Group.Read.All (application)
purpose: How many licences moved when and by what kind of initiator (person, application, licensing service or none, never which person), over the 30 days the service keeps; no shipped report reads it yet.
source: Microsoft Graph GET /auditLogs/directoryAudits, filtered to licence changes and licensing-group membership changes (first run reads the groups that assign licences)
description: Directory audit entries that move licences: a licence changed on a user (Change user license), a licence changed on a group (Set group license), and a member added to or removed from a group that assigns licences. Kept by a list, everything else is dropped and counted. Movement and trend figures only: it never lands which person made a change. The service keeps 30 days; the first run, or a gap longer than that, is said in the run log and in the landing.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------------------------------------------
# WHY THIS KEEP-LIST (plain words)
#   Where licences come from groups, "who assigned the licence" is the wrong question: the entry for the licence change on the USER is written by the group-licensing service,
#   not by a person. What matters is that a member was ADDED to or REMOVED from a group that assigns licences (and that the group's own licence assignment changed). So the keep-list is:
#     category UserManagement   activity "Change user license"           any user (the licence change itself; for group-based licences written by the licensing service)
#     category GroupManagement  activity "Set group license"             any group (the group's licence assignment changed)
#     category GroupManagement  activity "Add member to group"           ONLY when the group is a licensing group (assigns licences)
#     category GroupManagement  activity "Remove member from group"      ONLY when the group is a licensing group
#   Membership changes of groups that do not assign licences are very high volume and not about licences: they are never landed, they are counted per activity in Entra_LicenceAuditDropped.
#   Other licence-related activities exist in the Learn activity reference ("Start applying group based license to users", "Finish applying group based license to user",
#   "Trigger group license recalculation", all category GroupManagement) and can be added through the setting "activities"; they are not in the default.
#
# WHAT THIS FEED IS FOR, AND WHAT IT WILL NOT SAY
#   It supports movement and trend figures: how many changes per day, per product, per group, and by what KIND of actor. It cannot and will not say which person made a change; an
#   organisation that needs that asks its security team, with its own tooling. The initiator is therefore reduced at landing:
#     InitiatorKind = person            initiatedBy.user has an id, a name or a user principal name. NOTHING that identifies the person is landed: no id, no user principal name,
#                                       no display name, no IP address, no user type or home tenant. They are dropped here (the service returns the whole initiatedBy object, $select cannot take sub-fields).
#     InitiatorKind = licensingService  initiatedBy.app is an application whose name is in the setting "licensingServiceApps" (default below): the group-licensing service acting by itself.
#     InitiatorKind = application       initiatedBy.app is any other application (a provisioning tool, a work-order tool): its application id and name ARE landed (an application is a governed
#                                       object, not a person). The person behind the tool is not recorded by Microsoft and not read by MGG.
#     InitiatorKind = none              neither a user nor an application is recorded: for example membership that follows the rule of a dynamic group.
#   The application columns are filled whenever an application is named, also next to kind person (an application acting for a person); they never identify that person.
#   Not requested and not landed: additionalDetails (can carry a user agent) and every IP address. The TARGET of a change is landed by id (a user's licence holder row is in the licences pack).
#   A later view classifies nothing from this feed alone: "membership by rule" needs Entra_LicensingGroup.MembershipRule, "changed by the licensing service" is InitiatorKind licensingService.
#
# LEARN PAGES (checked 2026-12-25)
#   "List directoryAudits - Microsoft Graph v1.0" (page updated 2026-07-04): GET /auditLogs/directoryaudits. Application permission, least privileged: AuditLog.Read.All (higher: Directory.Read.All).
#   Query options named: $filter (eq, ge, le, startswith), $top, $orderby, skiptoken. No licence prerequisite is stated on the page. The example answer carries a service tip that $select is accepted.
#   "directoryAudit resource type - Microsoft Graph v1.0" (updated 2025-12-03): activityDateTime supports $filter eq/ge/le and $orderby; activityDisplayName supports $filter eq/startswith;
#   targetResources supports $filter eq for id and displayName; initiatedBy supports $filter for user/id, user/displayName, user/userPrincipalName, app/appId, app/displayName; result is success, failure,
#   timeout or unknownFutureValue; operationType includes Add, Assign, Update, Unassign, Delete. category is not listed as filterable, so it is checked at landing.
#   "auditActivityInitiator", "appIdentity" (appId, displayName, servicePrincipalId, servicePrincipalName), "targetResource" (id, displayName, type, userPrincipalName, groupType, modifiedProperties),
#   "modifiedProperty" (displayName, oldValue, newValue) - all Microsoft Graph v1.0, checked 2026-12-25.
#   "Microsoft Entra audit log activity reference" (updated 2026-12-07): "Change user license" is category UserManagement; "Set group license", "Add member to group", "Remove member from group",
#   "Start applying group based license to users", "Finish applying group based license to user" and "Trigger group license recalculation" are category GroupManagement.
#   "Microsoft Entra data retention" (updated 2026-03-25): audit logs are kept 30 days on Microsoft Entra ID P1 and P2 and seven days on Microsoft Entra ID Free. The setting retentionDays says which applies (default 30).
#   "List groups - Microsoft Graph v1.0" (updated 2026-05-14): $select and $top (maximum 999) are supported; Group.Read.All is listed as a higher privileged application permission (the listed
#   least privileged one, Group-NestingSupport.ReadWrite.All, is a write permission and is not used). assignedLicenses ("Supports $filter (eq)" only) is therefore read and tested here, as graph-licensing-groups does.
#
# SETTINGS (config: collectors.graph-directory-audit-licences.<name>), all optional
#   activities             the keep-list, a list of { "category": "...", "activity": "...", "scope": "any" | "licensingGroup" }; default: the four above. An empty category matches any category.
#   licensingServiceApps   application names that count as the licensing service; default "Azure AD Group-Based Licensing", "Microsoft Entra Group-Based Licensing" (VERIFY ON TENANT: the exact name).
#   groupIds               the licensing groups (group ids). Default: every group that has a licence assigned, read from Graph ($select=id,assignedLicenses) - the same rule as graph-licensing-groups.
#   targetFilter           true (default): ask the service per licensing group (targetResources/any(t:t/id eq '<id>')), so only the changes of those groups come back. false: ask by activity name only and
#                          keep the licensing groups at landing - VOLUME WARNING: that pulls every membership change of the tenant (very high volume on a large tenant).
#   groupsPerCall          licensing groups in one targetResources filter, joined with "or" (default 1; VERIFY ON TENANT that "or" inside any() is accepted before raising it).
#   retentionDays          how long the service keeps entries (default 30; 7 on Microsoft Entra ID Free).
#   overlapHours           the window starts this long before the last run (default 24): late-arriving entries are caught, and an entry that comes twice has the same Id, so it lands once in the _Current view.
#   pageSize               $top (default 100).
#
# CURSOR, FIRST RUN AND GAP
#   The feed is a delta feed: the state holds the time of the last run (cursorUtc, the clock of this machine in UTC at the start of that run). The first run reads the whole retention window; a later run
#   reads from cursor minus overlap. If the last run is OLDER than the retention, entries between that run and (now minus retention) can never be read: this is "GapLongerThanRetention".
#   First run and gap say so three ways: a WARN line in the run log (Write-MggNote), the columns HistoryFromUtc and HistoryNote on every entry row of that run (and of later runs, carried in the state),
#   and the row of this run in Entra_LicenceAuditRun (Kind, WindowFromUtc, LostFromUtc, LostToUtc). History before the first collected day is not available.
#   An operator resync (a new baseline) makes the _Current views show only the entries read since; the older loads stay in the landing tables.
#
# TABLES
#   Entra_LicenceAudit          one row per kept entry (Id, ActivityDateTime as the service gave it, ActivityDisplayName, Category, OperationType, Result, ResultReason, LoggedByService, InitiatorKind,
#                               InitiatorAppId, InitiatorAppName, InitiatorServicePrincipalId, InitiatorServicePrincipalName, LicensingGroupId (the licensing group that made a membership entry
#                               pass, else empty), TargetCount, HistoryFromUtc, HistoryNote)
#   Entra_LicenceAuditTarget    one row per target of an entry (EntryId, TargetNo, TargetId, TargetType, TargetUserPrincipalName, TargetDisplayName, TargetGroupType)
#   Entra_LicenceAuditProperty  one row per modified property (EntryId, TargetNo, PropertyNo, TargetId, PropertyName, OldValue, NewValue); the values are text as delivered (often JSON text)
#   Entra_LicenceAuditRun       one row per run (RunUtc, Kind First | Continuation | GapLongerThanRetention, WindowFromUtc, PreviousCursorUtc, LostFromUtc, LostToUtc, TargetFilter, LicensingGroupsRead,
#                               Calls, EntriesSeen, EntriesKept, EntriesDropped, HistoryFromUtc, HistoryNote)
#   Entra_LicenceAuditDropped   one row per run and activity that had entries outside the keep-list (RunUtc, ActivityDisplayName, DroppedCount)
#
# VERIFY ON TENANT: (1) that $select with initiatedBy, targetResources and the other fields is accepted on /auditLogs/directoryAudits (the page's example answer tips it, the method section does not list it);
#   (2) that $filter with targetResources/any(t:t/id eq '<guid>') is accepted (Learn says id supports eq; the lambda form is not shown on the page) - if the tenant answers 400 the feed fails with a message that
#   names targetFilter; (3) that $filter combining activityDateTime ge ... and activityDisplayName eq '...' is accepted; (4) the exact category and activityDisplayName of a licence change on a user and on a group,
#   and which application name the licensing service shows as initiator; (5) how Assign versus Unassign shows in modifiedProperties (names such as AssignedLicense) and in operationType - nothing here interprets it;
#   (6) $top maximum for this resource (not stated on the page); (7) the retention of the tenant's Entra ID edition; (8) that an entry lists a dynamic group's rule-driven membership change with no initiator.

$s = $Context.settings
$inv = [Globalization.CultureInfo]::InvariantCulture
function Format-Utc([datetime]$d) { $d.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) }
function Read-Utc($t) {
    if ([string]::IsNullOrWhiteSpace([string]$t)) { return $null }
    [datetime]::Parse([string]$t, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal)
}
function Get-Setting([string]$Name, $Default) { $v = $s[$Name]; if ($null -eq $v -or "$v" -eq '') { $Default } else { $v } }

# ---- settings
$retentionDays = [int](Get-Setting 'retentionDays' 30)
$overlapHours  = [double](Get-Setting 'overlapHours' 24)
$pageSize      = [int](Get-Setting 'pageSize' 100)
$perCall       = [int](Get-Setting 'groupsPerCall' 1)
$targetFilter  = (Get-Setting 'targetFilter' $true) -ne $false
if ($retentionDays -lt 1 -or $overlapHours -lt 0 -or $pageSize -lt 1 -or $pageSize -gt 999 -or $perCall -lt 1) { throw 'graph-directory-audit-licences: retentionDays, overlapHours, pageSize (1-999) or groupsPerCall is out of range' }
$licensingNames = @(Get-Setting 'licensingServiceApps' @('Azure AD Group-Based Licensing', 'Microsoft Entra Group-Based Licensing') | ForEach-Object { ([string]$_).Trim().ToLowerInvariant() } | Where-Object { $_ })

$defaultKeep = @(
    @{ category = 'UserManagement';  activity = 'Change user license';        scope = 'any' },
    @{ category = 'GroupManagement'; activity = 'Set group license';          scope = 'any' },
    @{ category = 'GroupManagement'; activity = 'Add member to group';        scope = 'licensingGroup' },
    @{ category = 'GroupManagement'; activity = 'Remove member from group';   scope = 'licensingGroup' })
$keep = @(); $configured = $s['activities']
foreach ($k in $(if ($configured) { @($configured) } else { $defaultKeep })) {
    $act = [string]$k.activity; $scope = if ($k.scope) { [string]$k.scope } else { 'any' }
    if ([string]::IsNullOrWhiteSpace($act)) { throw 'graph-directory-audit-licences: an entry of the setting activities has no activity name' }
    if ($scope -cnotin 'any', 'licensingGroup') { throw "graph-directory-audit-licences: the scope of '$act' is '$scope', not any or licensingGroup" }
    $keep += @{ category = [string]$k.category; activity = $act.Trim(); scope = $scope }
}

# ---- the window
if ($null -eq $Context['state']) { $Context['state'] = @{} }
$state = $Context['state']
$now = [datetime]::UtcNow
$limit = $now.AddDays(-$retentionDays)
$cursor = Read-Utc $state['cursorUtc']
$lostFrom = $null; $lostTo = $null; $prevCursor = if ($cursor) { Format-Utc $cursor } else { $null }
if (-not $cursor) {
    $kind = 'First'; $from = $limit; $historyFrom = Format-Utc $from
    $historyNote = "First collection: history before $historyFrom is not available (the service keeps $retentionDays days)."
}
elseif ($cursor -lt $limit) {
    $kind = 'GapLongerThanRetention'; $from = $limit; $historyFrom = Format-Utc $from; $lostFrom = Format-Utc $cursor; $lostTo = Format-Utc $limit
    $historyNote = "Gap longer than the retention: entries between $lostFrom and $lostTo were not collected and cannot be read any more; history before $historyFrom is not available (the service keeps $retentionDays days)."
}
else {
    $kind = 'Continuation'; $from = $cursor.AddHours(-$overlapHours); if ($from -lt $limit) { $from = $limit }
    $historyFrom = [string]$state['historyFromUtc']; $historyNote = [string]$state['historyNote']
}
$fromText = Format-Utc $from
if ($kind -ne 'Continuation') { Write-MggNote $historyNote -Level WARN }
else { Write-MggNote "reading directory audit entries from $fromText (last run $prevCursor, overlap $overlapHours h)" }

# ---- the licensing groups (only when a keep-list entry needs them)
$needGroups = @($keep | Where-Object { $_.scope -eq 'licensingGroup' }).Count -gt 0
$groupIds = [ordered]@{}
if ($needGroups) {
    $given = @($s['groupIds'] | Where-Object { $_ })
    if ($given.Count -gt 0) {
        foreach ($g in $given) {
            if (([string]$g) -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') { throw "graph-directory-audit-licences: the setting groupIds holds '$g', which is not a group id" }
            $groupIds[([string]$g).ToLowerInvariant()] = $true
        }
    }
    else {
        $guri = '/groups?$select=id,assignedLicenses&$top=999'
        try {
            $null = Get-MggAll -Connector graph -Uri $guri -OnPage {
                param($values)
                foreach ($g in $values) { if ($g -and $g['id'] -and @($g['assignedLicenses'] | Where-Object { $_ }).Count -gt 0) { $groupIds[([string]$g['id']).ToLowerInvariant()] = $true } }
            }
        }
        catch {
            $e = $_.Exception; $st = if ($e.PSObject.Properties['Status']) { [int]$e.Status } else { 0 }
            if ($st -in 401, 403 -or $e.Data['MggHttp'] -eq 'Denied') { Stop-MggItem -Fail 'graph-directory-audit-licences: Microsoft Graph refused the list of groups (401/403). The feed needs Group.Read.All (application) to find the groups that assign licences, or set the setting groupIds.' }
            throw
        }
    }
}

# ---- the calls
$select = 'id,activityDateTime,activityDisplayName,category,result,resultReason,operationType,loggedByService,initiatedBy,targetResources'
$queries = [System.Collections.Generic.List[string]]::new()
foreach ($k in $keep) {
    if ($k.scope -eq 'licensingGroup' -and $targetFilter) { continue }
    $a = $k.activity.Replace("'", "''")
    $queries.Add("activityDateTime ge $fromText and activityDisplayName eq '$a'")
}
if ($needGroups -and $targetFilter) {
    $ids = @($groupIds.Keys)
    for ($i = 0; $i -lt $ids.Count; $i += $perCall) {
        $batch = @($ids[$i..([math]::Min($i + $perCall, $ids.Count) - 1)])
        $queries.Add("activityDateTime ge $fromText and targetResources/any(t:t/id eq '" + ($batch -join "' or t/id eq '") + "')")
    }
}

$seenIds = @{}; $dropped = [ordered]@{}; $cnt = @{ kept = 0; calls = 0 }

function Test-Named($o, [string[]]$Names) { if (-not $o) { return $false }; foreach ($n in $Names) { if (-not [string]::IsNullOrWhiteSpace([string]$o[$n])) { return $true } }; $false }

function Add-Entry($e) {
    if (-not $e) { return }
    $id = [string]$e['id']
    if ($id -and $seenIds.ContainsKey($id)) { return }
    if ($id) { $seenIds[$id] = $true }
    $activity = [string]$e['activityDisplayName']; $category = [string]$e['category']
    $targets = @($e['targetResources'] | Where-Object { $_ })
    $match = $null; $lgroup = $null
    foreach ($k in $keep) {
        if ($k.activity -ne $activity) { continue }
        if ($k.category -and $k.category -ne $category) { continue }
        if ($k.scope -eq 'licensingGroup') {
            $hit = @($targets | Where-Object { $_['id'] -and $groupIds.Contains(([string]$_['id']).ToLowerInvariant()) })
            if ($hit.Count -eq 0) { continue }
            $lgroup = [string]$hit[0]['id']
        }
        $match = $k; break
    }
    if (-not $match) {
        $name = if ($activity) { $activity } else { '(no activity name)' }
        $dropped[$name] = 1 + [int]$dropped[$name]
        return
    }
    # the initiator, reduced to a kind (see the header): a person is never landed
    $init = $e['initiatedBy']; $u = if ($init) { $init['user'] } else { $null }; $app = if ($init) { $init['app'] } else { $null }
    $hasUser = Test-Named $u @('id', 'userPrincipalName', 'displayName')
    $hasApp  = Test-Named $app @('appId', 'displayName', 'servicePrincipalId', 'servicePrincipalName')
    $iKind = 'none'
    if ($hasUser) { $iKind = 'person' }
    elseif ($hasApp) {
        $names = @([string]$app['displayName'], [string]$app['servicePrincipalName']) | ForEach-Object { $_.Trim().ToLowerInvariant() }
        $iKind = if (@($names | Where-Object { $licensingNames -contains $_ }).Count -gt 0) { 'licensingService' } else { 'application' }
    }
    Write-MggRow -Table Entra_LicenceAudit -Require Id -Row ([ordered]@{
        Id                           = $e['id']
        ActivityDateTime             = $e['activityDateTime']
        ActivityDisplayName          = $e['activityDisplayName']
        Category                     = $e['category']
        OperationType                = $e['operationType']
        Result                       = $e['result']
        ResultReason                 = $e['resultReason']
        LoggedByService              = $e['loggedByService']
        InitiatorKind                = $iKind
        InitiatorAppId               = if ($hasApp) { $app['appId'] } else { $null }
        InitiatorAppName             = if ($hasApp) { $app['displayName'] } else { $null }
        InitiatorServicePrincipalId  = if ($hasApp) { $app['servicePrincipalId'] } else { $null }
        InitiatorServicePrincipalName = if ($hasApp) { $app['servicePrincipalName'] } else { $null }
        LicensingGroupId             = $lgroup
        TargetCount                  = $targets.Count
        HistoryFromUtc               = $historyFrom
        HistoryNote                  = $historyNote
    })
    $cnt.kept++
    $tn = 0
    foreach ($t in $targets) {
        $tn++
        Write-MggRow -Table Entra_LicenceAuditTarget -Require EntryId -Row ([ordered]@{
            EntryId = $e['id']; TargetNo = $tn; TargetId = $t['id']; TargetType = $t['type']
            TargetUserPrincipalName = $t['userPrincipalName']; TargetDisplayName = $t['displayName']; TargetGroupType = $t['groupType'] })
        $pn = 0
        foreach ($p in @($t['modifiedProperties'] | Where-Object { $_ })) {
            $pn++
            Write-MggRow -Table Entra_LicenceAuditProperty -Require EntryId -Row ([ordered]@{
                EntryId = $e['id']; TargetNo = $tn; PropertyNo = $pn; TargetId = $t['id']
                PropertyName = $p['displayName']; OldValue = $p['oldValue']; NewValue = $p['newValue'] })
        }
    }
}

try {
    foreach ($q in $queries) {
        $cnt.calls++
        $uri = '/auditLogs/directoryAudits?$filter=' + [uri]::EscapeDataString($q) + '&$select=' + $select + '&$top=' + $pageSize
        $null = Get-MggAll -Connector graph -Uri $uri -OnPage { param($values) foreach ($v in $values) { Add-Entry $v } }
    }
}
catch {
    $e = $_.Exception; $st = if ($e.PSObject.Properties['Status']) { [int]$e.Status } else { 0 }
    if ($st -in 401, 403 -or $e.Data['MggHttp'] -eq 'Denied') {
        Stop-MggItem -Fail 'graph-directory-audit-licences: Microsoft Graph refused the read of the directory audit log (401/403). This feed needs AuditLog.Read.All (application); check the tenant licence and the role of the app. Other feeds are not affected.'
    }
    if ($st -eq 400 -and $targetFilter -and $needGroups) {
        Stop-MggItem -Fail 'graph-directory-audit-licences: Microsoft Graph answered 400 to the directory audit read. If it is the targetResources/any(...) filter, set targetFilter to false for this feed (it then asks by activity name and keeps the licensing groups at landing: very high volume on a large tenant).'
    }
    throw
}

$droppedTotal = 0; foreach ($d in $dropped.GetEnumerator()) { $droppedTotal += [int]$d.Value }
$runUtc = Format-Utc $now
foreach ($d in $dropped.GetEnumerator()) {
    Write-MggRow -Table Entra_LicenceAuditDropped -Require RunUtc, ActivityDisplayName -Row ([ordered]@{ RunUtc = $runUtc; ActivityDisplayName = [string]$d.Key; DroppedCount = [int]$d.Value })
}
Write-MggRow -Table Entra_LicenceAuditRun -Require RunUtc -Row ([ordered]@{
    RunUtc = $runUtc; Kind = $kind; WindowFromUtc = $fromText; PreviousCursorUtc = $prevCursor; LostFromUtc = $lostFrom; LostToUtc = $lostTo
    TargetFilter = $(if ($needGroups -and $targetFilter) { 'server' } elseif ($needGroups) { 'landing' } else { 'notNeeded' }); LicensingGroupsRead = $groupIds.Count
    Calls = $cnt.calls; EntriesSeen = $seenIds.Count; EntriesKept = $cnt.kept; EntriesDropped = $droppedTotal; HistoryFromUtc = $historyFrom; HistoryNote = $historyNote })
Write-MggNote "directory audit: $($seenIds.Count) entries seen, $($cnt.kept) kept, $droppedTotal dropped outside the keep-list ($((@($dropped.GetEnumerator() | ForEach-Object { "$($_.Key) x$($_.Value)" })) -join '; ')), $($cnt.calls) calls"
$state['cursorUtc'] = $runUtc; $state['historyFromUtc'] = $historyFrom; $state['historyNote'] = $historyNote
