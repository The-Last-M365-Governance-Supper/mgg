<#mgg
name: graph-app-audit-entries
shape: delta
completeness: rolling
connector: graph
cadenceMinutes: 1440
tables: Entra_AppAuditEntry, Entra_AppAuditProperty, Entra_AppAuditRead
identity: Entra_AppAuditEntry(Day, EntryId, TargetIndex), Entra_AppAuditProperty(Day, EntryId, TargetIndex, PropertyIndex), Entra_AppAuditRead(Day)
indexes: Entra_AppAuditEntry(TargetId), Entra_AppAuditEntry(ActorAppId), Entra_AppAuditEntry(EntryId), Entra_AppAuditProperty(EntryId, TargetIndex), Entra_AppAuditRead(Day)
permissions: Microsoft Graph AuditLog.Read.All (application)
purpose: What was changed on which application (credentials, owners, consent, role members) and by what kind of actor, never which person; read by the apps report (App_AuditChange, the kind of actor only).
source: Microsoft Graph GET /auditLogs/directoryAudits, categories ApplicationManagement and RoleManagement, one complete UTC day at a time
description: OPTIONAL. What was done to which application, and by what kind of actor (person, application or none; for an application, which one; never which person): the directory audit entries of the categories ApplicationManagement and RoleManagement (the latter only when a target is an application or service principal), one row per entry and target, with the modified properties (old and new value, truncated, secret-looking properties not stored) in a child table. Complete UTC days only, kept in the feed state; a day read again is replaced. It never lands the identity of a person who acted (no id, name, sign-in name, IP address, browser or location); a person is only the kind person.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------
# Directory audit entries for application objects (docs\collectors\graph-app-audit-entries.md).
#
# Endpoint (Microsoft Learn, "List directoryAudits", v1.0, read on 2026-12-24): GET /auditLogs/directoryaudits, permission AuditLog.Read.All
# (application; Directory.Read.All also works and is broader, it is not asked for), $filter with eq, ge, le and startswith, $top, $skiptoken.
# Filter used: category eq '<category>' and activityDateTime ge <midnight> and activityDateTime le <next midnight>; one call series per category (no 'or'
# between categories: not documented). The service has no 'lt', so an entry exactly at the next midnight is dropped here and belongs to the next day.
# Categories and activity names (Microsoft Entra audit log activity reference, read on 2026-12-24): ApplicationManagement ("Add owner to application",
# "Remove owner from application", "Add owner to service principal", "Update application - Certificates and secrets management", "Add service principal
# credentials", "Consent to application", "Add delegated permission grant", "Add app role assignment to service principal", "Add application", ...);
# RoleManagement ("Add member to role", ...), which also holds user and PIM entries: only entries with an application or service principal target are kept.
#
# Not asked for ($select): additionalDetails (user agents and the like). Not stored: IP addresses (initiatedBy.user.ipAddress), UPN of the targets.
# The actor of an entry: MGG is governance, not security, so the person who did an action is NOT landed (no id, name, sign-in name, IP address, browser or location). Only the KIND of
# the actor lands (person, application, none) and, when it is an application, which application (its application id, service principal id and names). The user part of initiatedBy is
# looked at for its presence only; no value of it is copied anywhere.
# VERIFY ON TENANT: (1) the largest page the endpoint takes ($top 1000 is asked; the maximum is not documented for this endpoint); (2) that $select with
# initiatedBy and targetResources is accepted; (3) the type names of the targets (Application, ServicePrincipal, User, Role, ...); (4) the cost of a day.

$inv = [Globalization.CultureInfo]::InvariantCulture
function Get-FeedSetting([string]$Name, $Default) {
    $v = $null; if ($Context -and $Context.settings) { $v = $Context.settings[$Name] }
    if ($null -eq $v -or "$v" -eq '') { return $Default }
    $v
}
$pageSize    = [math]::Min(1000, [math]::Max(1, [int](Get-FeedSetting 'pageSize' 1000)))
$firstRun    = [math]::Max(1, [int](Get-FeedSetting 'firstRunDays' 7))
$maxDays     = [math]::Max(1, [int](Get-FeedSetting 'maxDaysPerRun' 31))
$retention   = [math]::Max(1, [int](Get-FeedSetting 'retentionDays' 30))
$settleHours = [math]::Max(0, [double](Get-FeedSetting 'settleHours' 3))
$maxValue    = [math]::Max(1, [int](Get-FeedSetting 'maxValueLength' 400))
$categories  = @(([string](Get-FeedSetting 'categories' 'ApplicationManagement,RoleManagement')) -split '[,\s]+' | Where-Object { $_ -match '^[A-Za-z]+$' })
if ($categories.Count -eq 0) { throw 'graph-app-audit-entries: setting categories names no category.' }
$roleTargets = @(([string](Get-FeedSetting 'roleTargetKinds' 'ServicePrincipal,Application')) -split '[,\s]+' | Where-Object { $_ })
# A property whose name looks like a key or secret value has its values replaced. The default does not match KeyDescription (the key's id, type and dates).
$secretPattern = [string](Get-FeedSetting 'secretPropertyPattern' '(?i)secret|passw|pwd|token|private|key.?value|keytext|credential.?value|certificate.?value|bearer|client.?assertion')
$asOf = Get-FeedSetting 'asOfUtc' $null
$now = if ($asOf) { [datetime]::Parse([string]$asOf, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal) } else { [datetime]::UtcNow }

function Get-Prop($o, [string]$Name) {
    if ($o -isnot [System.Collections.IDictionary]) { return $null }
    foreach ($k in $o.Keys) { if ([string]$k -ieq $Name) { return $o[$k] } }
    $null
}
function Get-Text($v) { if ($null -eq $v -or "$v" -eq '') { $null } else { [string]$v } }
function Limit-Text($Value, [int]$Max) {
    # -> @{ Text; Truncated }
    if ($null -eq $Value) { return @{ Text = $null; Truncated = $false } }
    $s = [string]$Value
    if ($s.Length -gt $Max) { return @{ Text = $s.Substring(0, $Max); Truncated = $true } }
    @{ Text = $s; Truncated = $false }
}

# A baseline (no cursor in the feed state: the first run, or after a resync) makes the _Current view start at that load: every day landed before it disappears from the
# view and is purged later, and a day older than the log's retention can never be read again. The collector cannot tell a first run from a resync (the context does not say),
# so a run without cursor needs setting acceptBaseline = true, once. To re-read days WITHOUT losing the others: keep the state and use fromDay.
if ($Context.state.Count -eq 0 -and ([string](Get-FeedSetting 'acceptBaseline' 'false')) -notin 'true', '1', 'yes') {
    throw 'graph-app-audit-entries: no cursor in the feed state, so this run would be a baseline that hides every day landed before it (days older than the log keeps cannot be read again). First install: set acceptBaseline=true for this one run. To re-read days safely keep the state and set fromDay=yyyy-MM-dd instead of clearing it.'
}
$fromDaySetting = Get-FeedSetting 'fromDay' $null
if ($fromDaySetting -and [string]$Context.state.fromDayConsumed -eq [string]$fromDaySetting) {
    $Context.state.lastNote = "fromDay $fromDaySetting was already used by an earlier run and is ignored; remove it from the settings."
    Write-Verbose $Context.state.lastNote
    $fromDaySetting = $null
}

# ---- the window: complete past days only (the same rules as graph-app-token-issues)
$lastComplete = $now.AddHours(-$settleHours).Date.AddDays(-1)
if ($fromDaySetting) { $start = [datetime]::ParseExact([string]$fromDaySetting, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal) }
elseif ($Context.state.lastDay) { $start = [datetime]::ParseExact([string]$Context.state.lastDay, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal).AddDays(1) }
else { $start = $lastComplete.AddDays(-($firstRun - 1)) }
$floor = $now.Date.AddDays(-($retention - 1))
if ($start -lt $floor) { $start = $floor }
$end = $lastComplete
if ($end -gt $start.AddDays($maxDays - 1)) { $end = $start.AddDays($maxDays - 1) }
if ($start -gt $end) { return }

$entriesTotal = 0; $rowsTotal = 0; $lastDone = $null
for ($day = $start; $day -le $end; $day = $day.AddDays(1)) {
    $dayText = $day.ToString('yyyy-MM-dd', $inv)
    $from19 = $dayText + 'T00:00:00'; $to19 = $day.AddDays(1).ToString('yyyy-MM-dd', $inv) + 'T00:00:00'
    # One day is a small number of entries: the rows of the day are held until the day is read to the end, then written.
    $entryRows = [System.Collections.Generic.List[object]]::new(); $propRows = [System.Collections.Generic.List[object]]::new()
    $seenEntries = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $stats = @{ read = 0 }
    foreach ($category in $categories) {
        $filter = "category eq '$category' and activityDateTime ge ${from19}Z and activityDateTime le ${to19}Z"
        $select = 'id,activityDateTime,activityDisplayName,category,result,resultReason,operationType,loggedByService,correlationId,initiatedBy,targetResources'
        $uri = 'https://graph.microsoft.com/v1.0/auditLogs/directoryAudits?$filter=' + $filter + '&$top=' + $pageSize + '&$select=' + $select
        try {
            $null = Get-MggAll -Connector graph -Uri $uri -OnPage {
                param($values)
                foreach ($a in $values) {
                    if ($a -isnot [System.Collections.IDictionary]) { continue }
                    $stats.read++
                    $id = [string]$a['id']
                    $when = [string]$a['activityDateTime']
                    if (-not $id -or $when.Length -lt 19) { continue }
                    $w19 = $when.Substring(0, 19)
                    if ([string]::CompareOrdinal($w19, $from19) -lt 0 -or [string]::CompareOrdinal($w19, $to19) -ge 0) { continue }
                    if (-not $seenEntries.Add($id)) { continue }
                    $targets = @($a['targetResources'] | Where-Object { $_ -is [System.Collections.IDictionary] })
                    if ($category -ieq 'RoleManagement') {
                        $hit = $false; foreach ($t in $targets) { if ($roleTargets -contains [string](Get-Prop $t 'type')) { $hit = $true } }
                        if (-not $hit) { continue }
                    }
                    # the actor: only its kind, and for an application which one; nothing of a person is read into a column
                    $by = $a['initiatedBy']; $actorKind = 'none'; $actorAppId = $null; $actorSpId = $null; $actorAppName = $null
                    $u = Get-Prop $by 'user'; $ap = Get-Prop $by 'app'
                    $personNamed = $false
                    if ($u -is [System.Collections.IDictionary]) { foreach ($k in 'id', 'userPrincipalName', 'displayName') { if (-not [string]::IsNullOrWhiteSpace([string](Get-Prop $u $k))) { $personNamed = $true } } }
                    if ($personNamed) { $actorKind = 'person' }
                    elseif ($ap -is [System.Collections.IDictionary]) {
                        $actorKind = 'application'; $actorAppId = Get-Text (Get-Prop $ap 'appId'); $actorSpId = Get-Text (Get-Prop $ap 'servicePrincipalId')
                        $actorAppName = Get-Text (Get-Prop $ap 'displayName'); if (-not $actorAppName) { $actorAppName = Get-Text (Get-Prop $ap 'servicePrincipalName') }
                    }
                    $reason = Limit-Text $a['resultReason'] $maxValue
                    if ($targets.Count -eq 0) { $targets = @(@{}) }                    # an entry without a target is still an entry
                    for ($ti = 0; $ti -lt $targets.Count; $ti++) {
                        $t = $targets[$ti]
                        $entryRows.Add([ordered]@{
                            Day = $dayText; EntryId = $id; TargetIndex = $ti; ActivityUtc = ($w19 + 'Z'); Activity = [string]$a['activityDisplayName']; Category = [string]$a['category']
                            OperationType = [string]$a['operationType']; LoggedByService = [string]$a['loggedByService']; Result = [string]$a['result']; ResultReason = (Get-Text $reason.Text)
                            CorrelationId = (Get-Text $a['correlationId']); ActorKind = $actorKind; ActorAppId = $actorAppId; ActorServicePrincipalId = $actorSpId; ActorAppName = $actorAppName
                            TargetKind = Get-Text (Get-Prop $t 'type'); TargetId = Get-Text (Get-Prop $t 'id'); TargetName = Get-Text (Get-Prop $t 'displayName') })
                        $pi = 0
                        foreach ($m in @((Get-Prop $t 'modifiedProperties') | Where-Object { $_ -is [System.Collections.IDictionary] })) {
                            $name = [string](Get-Prop $m 'displayName')
                            $redact = ($name -match $secretPattern)
                            $old = Limit-Text (Get-Prop $m 'oldValue') $maxValue; $new = Limit-Text (Get-Prop $m 'newValue') $maxValue
                            $propRows.Add([ordered]@{
                                Day = $dayText; EntryId = $id; TargetIndex = $ti; PropertyIndex = $pi; PropertyName = $name
                                OldValue = $(if ($redact) { $(if ($null -ne (Get-Prop $m 'oldValue')) { '[not stored]' } else { $null }) } else { $old.Text })
                                NewValue = $(if ($redact) { $(if ($null -ne (Get-Prop $m 'newValue')) { '[not stored]' } else { $null }) } else { $new.Text })
                                Truncated = $(if (-not $redact -and ($old.Truncated -or $new.Truncated)) { 1 } else { 0 }); Redacted = $(if ($redact) { 1 } else { 0 }) })
                            $pi++
                        }
                    }
                }
            }
        }
        catch {
            $ex = $_.Exception
            for ($i = 0; $i -lt 8 -and $ex -and $ex.GetType().Name -ne 'MggHttpError' -and $ex.InnerException; $i++) { $ex = $ex.InnerException }
            if ($ex -and $ex.GetType().Name -eq 'MggHttpError' -and [int]$ex.Status -eq 403) {
                throw 'graph-app-audit-entries: access denied (HTTP 403): the directory audit log needs the Microsoft Graph application permission AuditLog.Read.All (read-only, admin consent). Nothing was written; nothing is worked around.'
            }
            throw
        }
    }

    # read to the end: write the day (the removal rows replace what an earlier read of this day left)
    Write-MggRow -Table Entra_AppAuditEntry -Row @{ Day = $dayText } -Removed
    Write-MggRow -Table Entra_AppAuditProperty -Row @{ Day = $dayText } -Removed
    foreach ($r in $entryRows) { Write-MggRow -Table Entra_AppAuditEntry -Row $r }
    foreach ($r in $propRows) { Write-MggRow -Table Entra_AppAuditProperty -Row $r }
    Write-MggRow -Table Entra_AppAuditRead -Row ([ordered]@{ Day = $dayText; Categories = ($categories -join ','); EntriesRead = [long]$stats.read; EntryRows = [long]$entryRows.Count; PropertyRows = [long]$propRows.Count })
    $entriesTotal += $stats.read; $rowsTotal += $entryRows.Count + $propRows.Count
    $lastDone = $dayText
}
if ($fromDaySetting) { $Context.state.fromDayConsumed = [string]$fromDaySetting }       # one-shot: the same value in the settings is ignored by the next runs
# the cursor never moves back: a day read again with fromDay replaces that day and leaves the cursor where it was
if (-not $Context.state.lastDay -or [string]::CompareOrdinal($lastDone, [string]$Context.state.lastDay) -gt 0) { $Context.state.lastDay = $lastDone }
$Context.state.lastEntriesRead = $entriesTotal
$Context.state.lastRowsWritten = $rowsTotal
