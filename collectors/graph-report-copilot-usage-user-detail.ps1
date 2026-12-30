<#mgg
name: graph-report-copilot-usage-user-detail
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_CopilotUsageUserDetail
indexes: Report_CopilotUsageUserDetail(User_Principal_Name)
permissions: Microsoft Graph Reports.Read.All (application)
purpose: Which users hold a Microsoft 365 Copilot licence and when each last used each Copilot app, from Microsoft's own usage report.
source: Microsoft Graph Copilot usage report getMicrosoft365CopilotUsageUserDetail(period='D180') (CSV; the period is set in the config)
description: The Microsoft 365 Copilot usage report, one row per user who holds a Copilot licence: prompts, active days and the last activity date of each app. One call for the whole tenant; the figures are days behind (the report's own refresh date says how many). Every column Microsoft gives is landed.
#>
param($Item, $Context)
# The address is pinned: only the period is a parameter, one of the five values Microsoft documents. The config sets it:
#   "collectors": { "graph-report-copilot-usage-user-detail": { "period": "D28" } }          default D180
# v1.0 answers with a CSV stream, or with a redirect to a pre-authenticated download address that the HTTP call follows; the address asks for no $format.
# The column names in $need are the CSV header names of Microsoft's reference page for this report (checked against its list of report fields and its sample CSV header, 2026-12-24).
# VERIFY ON TENANT: the answer kind (200 or 302), that a run returns those headers (the page's sample is shortened), and that the application permission Reports.Read.All is enough for this report path.
$period = if ($Context.settings.period) { ([string]$Context.settings.period).Trim().ToUpperInvariant() } else { 'D180' }
if ($period -cnotin 'D7', 'D28', 'D90', 'D180', 'ALL') { Stop-MggItem -Fail "collectors.graph-report-copilot-usage-user-detail.period is '$period'; Microsoft allows D7, D28, D90, D180 or ALL" }
# The columns the pack's views read. A report without one of them is refused before any row is written, with a message that names it; every other column is landed as it came.
$need = @('Report Refresh Date', 'User Principal Name', 'Display Name', 'Report Period', 'Last Activity Date',
          'Copilot Chat Last Activity Date', 'Microsoft Teams Copilot Last Activity Date', 'Word Copilot Last Activity Date', 'Excel Copilot Last Activity Date',
          'PowerPoint Copilot Last Activity Date', 'Outlook Copilot Last Activity Date', 'OneNote Copilot Last Activity Date', 'Loop Copilot Last Activity Date',
          'Copilot Chat (work) Last Activity Date', 'Copilot Chat (web) Last Activity Date', 'Microsoft 365 Copilot Last Activity Date', 'Edge Last Activity Date')
try { Invoke-MggUriSweep -Connector graph -Uri "/copilot/reports/getMicrosoft365CopilotUsageUserDetail(period='$period')" -Table Report_CopilotUsageUserDetail -Csv -RequireColumns $need }
catch { if ($_.Exception.Data['MggMissingColumn']) { Stop-MggItem -Fail $_.Exception.Message } else { throw } }
