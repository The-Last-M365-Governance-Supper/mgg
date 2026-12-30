<#mgg
name: graph-team-settings
shape: visit
completeness: loop
connector: graph
cadenceMinutes: 10080
tables: Teams_TeamSettings, Teams_TeamSettingsVisit
indexes: Teams_TeamSettings(TeamId), Teams_TeamSettingsVisit(TeamId)
keys: from Teams_Team_Current select id
permissions: Microsoft Graph TeamSettings.Read.All (application)
purpose: How each team is set up: archived or not, visibility and the member, guest and messaging settings.
source: Microsoft Graph GET /teams/{id}, one call per team
description: The settings of every team, one row per team, one call per team (GET /teams/{id}). isArchived, visibility, createdDateTime and the settings groups flattened to columns (member_*, guest_*, messaging_*, fun_*, discovery_*, summary_*). Item key = team id.
#>
param($Item, $Context)

# A visit over the teams of graph-teams: the list call fills in only four properties, the rest of a team needs GET /teams/{id}.
# Nested objects become flat columns: the name of the object without "Settings" and an underscore in front of each property
# (funSettings.allowGiphy -> fun_allowGiphy, guestSettings.allowDeleteChannels -> guest_allowDeleteChannels, summary.ownersCount -> summary_ownersCount).
# An array is landed as JSON text by the engine. The id of the team is the column TeamId.
# VERIFY ON TENANT (documentation of GET /teams/{id}, none of it seen on a tenant):
#  1. that $select with every property of the team resource below is accepted. The documented answer shows isArchived and the four settings
#     groups, discoverySettings and summary; the resource page lists the others. If Graph answers 400, a deployment sets
#     "collectors": { "graph-team-settings": { "select": "id,isArchived,..." } } in the config.
#  2. that the application permission TeamSettings.Read.All is enough for a team that was never touched by the app (the resource-specific
#     permission TeamSettings.Read.Group is not usable for a tenant sweep: it needs consent per team).
#  3. a team answers 404 when it was deleted after the team list was read: landed as State = NotFound.
$teamId = ([string]$Item.key).Trim()
if ($teamId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a team id: $teamId"
}
$select = 'id,classification,createdDateTime,description,displayName,funSettings,guestSettings,internalId,isArchived,memberSettings,messagingSettings,specialization,summary,tenantId,visibility,webUrl,discoverySettings'
if ($Context.settings['select']) { $select = [string]$Context.settings['select'] }
$r = Invoke-MggApi -Connector graph -Uri "/teams/$teamId`?`$select=$select" -AllowStatus 404
if ($r.Status -eq 404 -or $null -eq $r.Body) {
    Write-MggRow -Table Teams_TeamSettingsVisit -Row ([ordered]@{ TeamId = $teamId; State = 'NotFound'; ErrorCode = $r.Code })
    return
}
$row = [ordered]@{ TeamId = $teamId }
foreach ($e in $r.Body.GetEnumerator()) {
    $k = [string]$e.Key
    if ($k.Contains('@') -or $k -ceq 'id') { continue }
    if ($e.Value -is [System.Collections.IDictionary]) {
        $prefix = $k -replace 'Settings$', ''
        foreach ($c in $e.Value.GetEnumerator()) {
            $ck = [string]$c.Key
            if ($ck.Contains('@')) { continue }
            $name = ("${prefix}_$ck") -replace '[^A-Za-z0-9_]', '_'
            if ($row.Contains($name)) { Set-MggRowField $row $name $c.Value } else { $row[$name] = $c.Value }      # two names that differ only in letter case: the first is kept and counted (one WARN per feed), not overwritten
        }
    }
    else {
        $name = $k -replace '[^A-Za-z0-9_]', '_'
        if ($name -notmatch '^[A-Za-z]') { $name = "P_$name" }
        if ($row.Contains($name)) { Set-MggRowField $row $name $e.Value } else { $row[$name] = $e.Value }
    }
}
Write-MggRow -Table Teams_TeamSettings -Row $row
Write-MggRow -Table Teams_TeamSettingsVisit -Row ([ordered]@{ TeamId = $teamId; State = 'Active' })
