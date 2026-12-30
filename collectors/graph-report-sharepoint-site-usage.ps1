<#mgg
name: graph-report-sharepoint-site-usage
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_SharePointSiteUsageDetail
uri: /reports/getSharePointSiteUsageDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How much storage each SharePoint site uses and when it was last active, from Microsoft's own usage report.
description: The SharePoint site usage detail report of the last 180 days, one row per site: storage used and allocated, file counts, page views, last activity, owner. One call for the whole tenant. A header-only collector on a CSV report; the site id and URL are hidden when the tenant conceals names in reports.
#>
