<#mgg
name: graph-report-active-users
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_ActiveUserDetail
uri: /reports/getOffice365ActiveUserDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: In which Microsoft 365 services each user was active over the last 180 days, from Microsoft's own usage report.
description: The Microsoft 365 active user detail report of the last 180 days, one row per user. A header-only collector on a CSV report.
#>
