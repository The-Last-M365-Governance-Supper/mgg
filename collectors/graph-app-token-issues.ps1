<#mgg
name: graph-app-token-issues
shape: delta
completeness: rolling
connector: graph
cadenceMinutes: 1440
tables: Entra_AppTokenIssueDay, Entra_AppTokenIssueRead
identity: Entra_AppTokenIssueDay(Day, AppId, ServicePrincipalId, ResourceId, CredentialType, ConditionalAccessStatus, ErrorCode), Entra_AppTokenIssueRead(Day)
indexes: Entra_AppTokenIssueDay(AppId), Entra_AppTokenIssueDay(ServicePrincipalId), Entra_AppTokenIssueDay(Day), Entra_AppTokenIssueRead(Day)
permissions: Microsoft Graph AuditLog.Read.All (application); needs Microsoft Entra ID P1 or P2
purpose: How many tokens each application got per day, from which credential type and with what Conditional Access result, without any user, address or place; no shipped report reads it yet.
source: Microsoft Graph beta GET /auditLogs/signIns, service principal and managed identity sign-ins, aggregated per complete UTC day
description: OPTIONAL, BETA ENDPOINT (graph.microsoft.com/beta/auditLogs/signIns, service principal and managed identity sign-ins). Token issues of applications per complete UTC day, aggregated while reading (one row per day, application, service principal, resource, credential type, Conditional Access status and result, with a count and the first and last time); single events are not kept. No user, no IP address, no location. Window kept in the feed state; days are replaced when read again.
#>
param($Item, $Context)

# ----------------------------------------------------------------------------------------------------------------------------------
# Application token issues, per day (docs\collectors\graph-app-token-issues.md).
#
# Source: the Entra sign-in log, only the events of service principals and managed identities (signInEventTypes), read for one complete UTC day at a
# time and AGGREGATED WHILE READING into a dictionary: no event is kept, no event is landed. A day is written only when it was read to the end; the
# cursor (state.lastDay) moves only when the whole run is Complete, so a failed run leaves neither a half day nor a moved cursor. A day that is
# read again (setting fromDay, or the cursor set back) replaces the old rows of that day (a removal row for the day, then the new rows).
#
# What is NOT read, because $select does not ask for it: user names, IP addresses, locations, devices, user agents, correlation ids, policies.
#
# Endpoint (Microsoft Learn, "List signIns", beta, read on 2026-12-24): GET /auditLogs/signIns with
#   $filter=createdDateTime ge <t> and createdDateTime le <t> and signInEventTypes/any(t: t eq 'servicePrincipal')   (or 'managedIdentity')
# Without an explicit signInEventTypes filter only interactive user sign-ins come back. The filter that mixes user and service principal event types
# is documented as not supported, so each event type is read by its own call series. Page size maximum and default: 1,000. Permission AuditLog.Read.All.
#
# VERIFY ON TENANT: (1) that the beta endpoint accepts this $select together with the signInEventTypes filter; (2) the values of clientCredentialType
# in the service principal events (documented: none, clientSecret, clientAssertion, federatedIdentityCredential, managedIdentity, certificate);
# (3) how long after midnight a day is complete (setting settleHours, default 3, is a guess); (4) the error code classes below; (5) the cost per
# 100,000 events (not measured against a tenant).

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
$types       = @(([string](Get-FeedSetting 'eventTypes' 'servicePrincipal,managedIdentity')) -split '[,\s]+' | Where-Object { $_ -in 'servicePrincipal', 'managedIdentity' })
if ($types.Count -eq 0) { throw "graph-app-token-issues: setting eventTypes names no supported event type (servicePrincipal, managedIdentity)." }
$asOf = Get-FeedSetting 'asOfUtc' $null            # for tests and replays: the clock of this run
$now = if ($asOf) { [datetime]::Parse([string]$asOf, $inv, [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal) } else { [datetime]::UtcNow }

# The error codes of failed sign-ins grouped into a few classes a report can name. Anything else that is not 0 is 'Other'. VERIFY ON TENANT.
$errorClasses = @{ 0 = 'Success'; 7000222 = 'SecretExpired'; 7000215 = 'SecretInvalid'; 7000112 = 'ApplicationDisabled'; 700016 = 'ApplicationNotFound'
                   700024 = 'AssertionExpired'; 700027 = 'AssertionInvalid'; 700025 = 'ClientNotAllowed'; 53003 = 'BlockedByConditionalAccess'; 500011 = 'ResourceNotFound' }

# A baseline (no cursor in the feed state: the first run, or after a resync) makes the _Current view start at that load: every day landed before it disappears from the
# view and is purged later, and a day older than the log's retention can never be read again. The collector cannot tell a first run from a resync (the context does not say),
# so a run without cursor needs setting acceptBaseline = true, once. To re-read days WITHOUT losing the others: keep the state and use fromDay.
if ($Context.state.Count -eq 0 -and ([string](Get-FeedSetting 'acceptBaseline' 'false')) -notin 'true', '1', 'yes') {
    throw 'graph-app-token-issues: no cursor in the feed state, so this run would be a baseline that hides every day landed before it (days older than the log keeps cannot be read again). First install: set acceptBaseline=true for this one run. To re-read days safely keep the state and set fromDay=yyyy-MM-dd instead of clearing it.'
}
$fromDaySetting = Get-FeedSetting 'fromDay' $null
if ($fromDaySetting -and [string]$Context.state.fromDayConsumed -eq [string]$fromDaySetting) {
    $Context.state.lastNote = "fromDay $fromDaySetting was already used by an earlier run and is ignored; remove it from the settings."
    Write-Verbose $Context.state.lastNote
    $fromDaySetting = $null
}

# ---- the window: complete past days only
$lastComplete = $now.AddHours(-$settleHours).Date.AddDays(-1)
$start = $null
if ($fromDaySetting) { $start = [datetime]::ParseExact([string]$fromDaySetting, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal) }
elseif ($Context.state.lastDay) { $start = [datetime]::ParseExact([string]$Context.state.lastDay, 'yyyy-MM-dd', $inv, [Globalization.DateTimeStyles]::AssumeUniversal -bor [Globalization.DateTimeStyles]::AdjustToUniversal).AddDays(1) }
else { $start = $lastComplete.AddDays(-($firstRun - 1)) }
$floor = $now.Date.AddDays(-($retention - 1))                       # the log keeps about 30 days: older days are gone
if ($start -lt $floor) { $start = $floor }
$end = $lastComplete
if ($end -gt $start.AddDays($maxDays - 1)) { $end = $start.AddDays($maxDays - 1) }
if ($start -gt $end) { return }                                      # nothing complete and new: nothing to do, the state stays

$eventsTotal = 0; $rowsTotal = 0; $lastDone = $null
for ($day = $start; $day -le $end; $day = $day.AddDays(1)) {
    $dayText = $day.ToString('yyyy-MM-dd', $inv)
    $from19 = $dayText + 'T00:00:00'; $to19 = $day.AddDays(1).ToString('yyyy-MM-dd', $inv) + 'T00:00:00'
    $groups = [System.Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
    $readByType = [ordered]@{}
    foreach ($type in $types) {
        $stats = @{ read = 0 }
        $filter = "createdDateTime ge ${from19}Z and createdDateTime le ${to19}Z and signInEventTypes/any(t: t eq '$type')"
        $select = 'createdDateTime,appId,servicePrincipalId,resourceId,resourceDisplayName,clientCredentialType,conditionalAccessStatus,status'
        $uri = 'https://graph.microsoft.com/beta/auditLogs/signIns?$filter=' + $filter + '&$top=' + $pageSize + '&$select=' + $select
        try {
            $null = Get-MggAll -Connector graph -Uri $uri -OnPage {
                param($values)
                foreach ($e in $values) {
                    if ($e -isnot [System.Collections.IDictionary]) { continue }
                    $stats.read++
                    $t = [string]$e['createdDateTime']
                    if ($t.Length -lt 19) { continue }
                    $t19 = $t.Substring(0, 19)
                    # the filter is 'le' the next midnight (the service has no 'lt'): an event of the next day is not this day's
                    if ([string]::CompareOrdinal($t19, $from19) -lt 0 -or [string]::CompareOrdinal($t19, $to19) -ge 0) { continue }
                    $st = $e['status']; $code = [long]0
                    if ($st -is [System.Collections.IDictionary] -and $null -ne $st['errorCode']) { $code = [long]$st['errorCode'] }
                    $cred = [string]$e['clientCredentialType']; if (-not $cred) { $cred = 'unknown' }
                    $ca = [string]$e['conditionalAccessStatus']; if (-not $ca) { $ca = 'unknown' }
                    $res = [string]$e['resourceId']
                    $key = [string]$e['appId'] + '|' + [string]$e['servicePrincipalId'] + '|' + $res + '|' + $cred + '|' + $ca + '|' + $code
                    $g = $null
                    if (-not $groups.TryGetValue($key, [ref]$g)) {
                        $g = @{ AppId = [string]$e['appId']; ServicePrincipalId = [string]$e['servicePrincipalId']; ResourceId = $res; ResourceDisplayName = [string]$e['resourceDisplayName']
                                CredentialType = $cred; ConditionalAccessStatus = $ca; ErrorCode = $code; Count = [long]0; First = $t19; Last = $t19 }
                        $groups[$key] = $g
                    }
                    $g.Count++
                    if ([string]::CompareOrdinal($t19, $g.First) -lt 0) { $g.First = $t19 }
                    if ([string]::CompareOrdinal($t19, $g.Last) -gt 0) { $g.Last = $t19 }
                }
            }
        }
        catch {
            $ex = $_.Exception
            for ($i = 0; $i -lt 8 -and $ex -and $ex.GetType().Name -ne 'MggHttpError' -and $ex.InnerException; $i++) { $ex = $ex.InnerException }
            if ($ex -and $ex.GetType().Name -eq 'MggHttpError' -and [int]$ex.Status -eq 403) {
                throw 'graph-app-token-issues: access denied (HTTP 403): the sign-in log needs the Microsoft Graph application permission AuditLog.Read.All (read-only, admin consent) and Microsoft Entra ID P1 or P2. Nothing was written; nothing is worked around.'
            }
            throw
        }
        $readByType[$type] = $stats.read
    }

    # The day was read to the end: now (and only now) it is written. The removal row replaces what an earlier read of this day left.
    Write-MggRow -Table Entra_AppTokenIssueDay -Row @{ Day = $dayText } -Removed
    Write-MggRow -Table Entra_AppTokenIssueRead -Row @{ Day = $dayText } -Removed
    foreach ($g in $groups.Values) {
        $class = $errorClasses[[int]$g.ErrorCode]; if (-not $class) { $class = 'Other' }
        Write-MggRow -Table Entra_AppTokenIssueDay -Row ([ordered]@{
            Day = $dayText; AppId = $g.AppId; ServicePrincipalId = $g.ServicePrincipalId; ResourceId = $g.ResourceId; ResourceDisplayName = $g.ResourceDisplayName
            CredentialType = $g.CredentialType; ConditionalAccessStatus = $g.ConditionalAccessStatus
            Result = $(if ($g.ErrorCode -eq 0) { 'Success' } else { 'Failure' }); ErrorCode = $g.ErrorCode; ErrorClass = $class
            EventCount = $g.Count; FirstUtc = ($g.First + 'Z'); LastUtc = ($g.Last + 'Z') })
    }
    $dayEvents = [long]0; foreach ($v in $readByType.Values) { $dayEvents += [long]$v }
    Write-MggRow -Table Entra_AppTokenIssueRead -Row ([ordered]@{ Day = $dayText; EventTypes = ($types -join ','); EventsRead = $dayEvents; RowsWritten = [long]$groups.Count })
    $eventsTotal += $dayEvents; $rowsTotal += $groups.Count
    $lastDone = $dayText
    $groups.Clear()
}
# saved by the engine only when this load ends Complete
if ($fromDaySetting) { $Context.state.fromDayConsumed = [string]$fromDaySetting }       # one-shot: the same value in the settings is ignored by the next runs
# the cursor never moves back: a day read again with fromDay replaces that day and leaves the cursor where it was
if (-not $Context.state.lastDay -or [string]::CompareOrdinal($lastDone, [string]$Context.state.lastDay) -gt 0) { $Context.state.lastDay = $lastDone }
$Context.state.lastEventsRead = $eventsTotal
$Context.state.lastRowsWritten = $rowsTotal
