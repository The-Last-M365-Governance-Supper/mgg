<#mgg
name: graph-report-onedrive-usage-account
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_OneDriveUsageAccountDetail
require: Site_URL
indexes: Report_OneDriveUsageAccountDetail(Owner_Principal_Name)
uri: /reports/getOneDriveUsageAccountDetail(period='D180')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How much OneDrive storage and how many files each account holds and when it was last active, from Microsoft's own usage report; no shipped report reads it yet.
source: Microsoft Graph GET /reports/getOneDriveUsageAccountDetail(period='D180') (CSV)
description: The OneDrive usage report per account (last 180 days): owner, deleted flag, last activity date, file counts, storage used and allocated. One call for the whole tenant. Landed as delivered. A header-only collector on a CSV report; the site URL and owner are hidden when the tenant conceals names in reports.
#>
# Learn page: "reportRoot: getOneDriveUsageAccountDetail - Microsoft Graph v1.0" (checked 2026-12-25; page updated 2026-06-19).
#   GET /reports/getOneDriveUsageAccountDetail(period='{D7|D30|D90|D180}')  or  (date={YYYY-MM-DD}, one of the past 30 days). Application permission, least privileged: Reports.Read.All (no higher one listed).
#   Learn states no licence prerequisite. The answer is a 302 to a pre-authenticated CSV download (no paging, no $select; the page names no OData options). Optional header If-None-Match is not used.
#   CSV columns (as the page lists them): Report Refresh Date, Site URL, Owner Display Name, Is Deleted, Last Activity Date, File Count, Active File Count, Storage Used (Byte),
#   Storage Allocated (Byte), Owner Principal Name, Report Period. They land with every character outside letters, digits and _ turned into _ (Storage_Used__Byte_, ...).
# The one row of an account is keyed by Site URL, which must not be empty (a row without it fails the load). Dates stay the report's own text.
# no-select: a usage report download; it has no $select.
# VERIFY ON TENANT: the CSV header and values on a real download; that Site URL is filled for every row (it is a hashed text when the tenant conceals names); how a deleted account is listed.
