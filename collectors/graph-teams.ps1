<#mgg
name: graph-teams
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Teams_Team
indexes: Teams_Team(id)
uri: /teams?$select=id,displayName,description,visibility
permissions: Microsoft Graph Team.ReadBasic.All (application)
purpose: Which Teams teams exist; the list the other Teams feeds visit.
description: Every Microsoft Teams team of the tenant, one row per team (id, displayName, description, visibility: the four properties the list call fills in). The team id is the id of its Microsoft 365 group. The settings of a team come from graph-team-settings, one call per team. A header-only collector.
#>
