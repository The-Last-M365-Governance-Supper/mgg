<#mgg
name: graph-report-mailbox-usage
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Report_MailboxUsageDetail
uri: /reports/getMailboxUsageDetail(period='D7')?$format=text/csv
permissions: Microsoft Graph Reports.Read.All (application)
purpose: How much of its quota each mailbox uses and when it was last active, from Microsoft's own usage report.
description: The mailbox usage detail report, one row per mailbox: storage used, item count, quotas, archive flag, last activity. One call for the whole tenant; the figures are about two days old.
#>
