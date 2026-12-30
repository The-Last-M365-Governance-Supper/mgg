<#mgg
name: graph-report-m365-app-user-detail
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_M365AppUserDetail
require: User_Principal_Name
indexes: Report_M365AppUserDetail(User_Principal_Name)
uri: /reports/getM365AppUserDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: Which Microsoft 365 apps (Outlook, Word, Excel, PowerPoint, OneNote, Teams) each user used on which platform over the last 180 days, from Microsoft's own usage report; no shipped report reads it yet.
source: Microsoft Graph GET /reports/getM365AppUserDetail(period='D180') (CSV)
description: The Microsoft 365 Apps usage report per user (last 180 days): last activation and last activity date, and for each of Outlook, Word, Excel, PowerPoint, OneNote and Teams whether it was used, on Windows, Mac, mobile and web. One call for the whole tenant. Landed as delivered with the report refresh date and report period; nothing is computed. A header-only collector on a CSV report.
#>
# Learn page: "reportRoot: getM365AppUserDetail - Microsoft Graph v1.0" (checked 2026-12-25; page updated 2026-06-19).
#   GET /reports/getM365AppUserDetail(period='{D7|D30|D90|D180}')  or  (date='YYYY-MM-DD', one of the past 30 days); $format=text/csv or application/json.
#   Application permission, least privileged: Reports.Read.All (no higher one listed). Learn states no licence prerequisite for this report.
#   The page lists $format, $top and $skipToken as the query options; there is no $select. The CSV answer is one download (302 to a pre-authenticated URL), so there is no paging to follow.
#   CSV columns (as the page lists them): Report Refresh Date, User Principal Name, Last Activation Date, Last Activity Date, Report Period, Windows, Mac, Mobile, Web,
#   Outlook, Word, Excel, PowerPoint, OneNote, Teams, then the same six apps once per platform: "Outlook (Windows)" ... "Teams (Web)". They land as the column names with every
#   character outside letters, digits and _ turned into _ (Report_Refresh_Date, Outlook__Windows_, ...). The values are the report's own text (dates as YYYY-MM-DD, flags as the report writes them).
# This feeds a later "could step down to a cheaper licence" view: the platform flags and dates are landed as delivered, nothing is computed here, and nothing is judged about a person.
# The period is D180 (the longest the report offers) so that the flags cover the widest window; a deployment can change it with "collectors": { "graph-report-m365-app-user-detail": { "uri": "..." } }.
# no-select: a usage report download; it has no $select.
# VERIFY ON TENANT: (1) the CSV header names and the value format of the flags (True/False or Yes/No) on a real download; (2) that User Principal Name is filled (it is a hidden/hashed text when the tenant
#   conceals user names in reports; the key check below only needs it to be non-empty); (3) that the report answers 200 or 302 for a tenant without Microsoft 365 Apps licences, or what refusal it gives.
