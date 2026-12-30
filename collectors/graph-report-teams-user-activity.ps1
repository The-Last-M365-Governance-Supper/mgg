<#mgg
name: graph-report-teams-user-activity
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_TeamsUserActivityDetail
uri: /reports/getTeamsUserActivityUserDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How active each user was in Teams over the last 180 days, from Microsoft's own usage report.
description: The Microsoft Teams user activity detail report of the last 180 days, one row per user: team chat, private chat, calls, meetings, last activity date. One call for the whole tenant. A header-only collector on a CSV report; user ids and names are hidden when the tenant conceals names in reports.
#>
