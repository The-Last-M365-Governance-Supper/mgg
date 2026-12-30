<#mgg
name: graph-report-copilot-user-count-trend
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_CopilotUserCountTrend
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How many users Microsoft counts as enabled and active for Copilot per app on each day of the report period, Microsoft's own trend.
source: Microsoft Graph Copilot usage report getMicrosoft365CopilotUserCountTrend(period='D180') (CSV; the period is set in the config)
description: Microsoft's own trend of the Copilot usage report: enabled and active users per app for each day of the report period, and prompts submitted. One row per day. Every column Microsoft gives is landed.
#>
param($Item, $Context)
# The address is pinned: only the period is a parameter (D7, D28, D90, D180 or ALL; default D180), set in the config as
#   "collectors": { "graph-report-copilot-user-count-trend": { "period": "D28" } }
# v1.0 answers with a CSV stream, or with a redirect to a pre-authenticated download address that the HTTP call follows; the address asks for no $format.
# The column names in $need are the CSV header names on Microsoft's reference page for this report (checked against its list of report fields and its sample CSV header, 2026-12-24).
# VERIFY ON TENANT: the answer kind, and that a run returns those headers.
$period = if ($Context.settings.period) { ([string]$Context.settings.period).Trim().ToUpperInvariant() } else { 'D180' }
if ($period -cnotin 'D7', 'D28', 'D90', 'D180', 'ALL') { Stop-MggItem -Fail "collectors.graph-report-copilot-user-count-trend.period is '$period'; Microsoft allows D7, D28, D90, D180 or ALL" }
# The columns the pack's views read; a report without one of them is refused before any row is written, with a message that names it. Every other column is landed as it came.
$need = @('Report Refresh Date', 'Report Date', 'Report Period', 'Any App Enabled Users', 'Any App Active Users')
try { Invoke-MggUriSweep -Connector graph -Uri "/copilot/reports/getMicrosoft365CopilotUserCountTrend(period='$period')" -Table Report_CopilotUserCountTrend -Csv -RequireColumns $need }
catch { if ($_.Exception.Data['MggMissingColumn']) { Stop-MggItem -Fail $_.Exception.Message } else { throw } }
