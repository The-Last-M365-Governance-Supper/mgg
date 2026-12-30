<#mgg
name: graph-report-teams-team-activity
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_TeamsTeamActivityDetail
uri: /reports/getTeamsTeamActivityDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How active each Teams team was over the last 180 days, from Microsoft's own usage report.
description: The Microsoft Teams team activity detail report of the last 180 days, one row per team: active users, channels, guests, reactions, meetings, messages. One call for the whole tenant. A header-only collector on a CSV report; the team name is hidden when the tenant conceals names in reports.
#>
