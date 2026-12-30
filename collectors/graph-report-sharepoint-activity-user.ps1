<#mgg
name: graph-report-sharepoint-activity-user
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_SharePointActivityUserDetail
require: User_Principal_Name
indexes: Report_SharePointActivityUserDetail(User_Principal_Name)
uri: /reports/getSharePointActivityUserDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: What each user did in SharePoint over the last 180 days (files viewed, edited, synced, shared inside and outside), from Microsoft's own usage report; no shipped report reads it yet.
source: Microsoft Graph GET /reports/getSharePointActivityUserDetail(period='D180') (CSV)
description: The SharePoint activity report per user (last 180 days): last activity date, files viewed or edited, synced, shared inside and outside the organisation, pages visited, assigned products. One call for the whole tenant. Landed as delivered. A header-only collector on a CSV report; user names are hidden when the tenant conceals names in reports.
#>
# Learn page: "reportRoot: getSharePointActivityUserDetail - Microsoft Graph v1.0" (checked 2026-12-25; page updated 2026-06-19).
#   GET /reports/getSharePointActivityUserDetail(period='{D7|D30|D90|D180}')  or  (date={YYYY-MM-DD}, one of the past 30 days). Application permission, least privileged: Reports.Read.All (no higher one listed).
#   Learn states no licence prerequisite. The answer is a 302 to a pre-authenticated CSV download (no paging, no $select; the page names no OData options).
#   CSV columns (as the page lists them): Report Refresh Date, User Principal Name, Is Deleted, Deleted Date, Last Activity Date, Viewed Or Edited File Count, Synced File Count,
#   Shared Internally File Count, Shared Externally File Count, Visited Page Count, Assigned Products, Report Period. They land with every character outside letters, digits and _ turned into _.
# Counts are activity facts of the period as the report gives them; nothing is computed and nothing is judged about a person.
# no-select: a usage report download; it has no $select.
# VERIFY ON TENANT: the CSV header and values on a real download; that User Principal Name is filled for every row (a hashed text when the tenant conceals names); the format of Assigned Products.
