<#mgg
name: graph-service-health
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 30
tables: Svc_HealthOverview
indexes: Svc_HealthOverview(service)
permissions: Microsoft Graph ServiceHealth.Read.All (application)
purpose: The current health of each Microsoft 365 service, so an outage can be told from a local fault.
source: Microsoft Graph GET /admin/serviceAnnouncement/healthOverviews
description: The current health of every Microsoft 365 service of the tenant, one row per service (service name, status now). The service health dashboard as data.
#>
param($Item, $Context)

# Written from the Microsoft Learn pages "List healthOverviews" (GET /admin/serviceAnnouncement/healthOverviews, v1.0, permission ServiceHealth.Read.All)
# and "serviceHealth resource type", read in December 2026. Completed a read-only run on a tenant; the VERIFY ON TENANT marks below stay until each point is confirmed.
# VERIFY ON TENANT: that the application permission ServiceHealth.Read.All is enough (and not only the delegated one), that the property names are id, service and
# status as documented, that the list comes in one page (a next link is followed if it does not), and which status values appear (the documented values are
# serviceOperational, investigating, restoringService, verifyingService, serviceRestored, postIncidentReviewPublished, serviceDegradation, serviceInterruption,
# extendedRecovery, falsePositive, investigationSuspended, resolved, mitigatedExternal, mitigated, resolvedExternal, confirmed, reported; the values are landed as they come).
# The issues of a service are not expanded here: graph-service-issues reads them all.
function Get-Prop($Object, [string]$Name) {
    if ($Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)) { return $Object[$Name] }
    $null
}
function Get-Text($Object, [string]$Name) { $v = Get-Prop $Object $Name; if ($null -eq $v) { $null } else { [string]$v } }

# One row per service, every property the answer holds. The documented ones come first (a stable column order); any other property is landed as well.
$known = 'id', 'service', 'status'
$null = Get-MggAll -Connector graph -Uri '/admin/serviceAnnouncement/healthOverviews?$select=id,service,status' -OnPage {
    param($values)
    foreach ($h in $values) {
        if (-not $h) { continue }
        $row = [ordered]@{}
        foreach ($k in $known) { $row[$k] = Get-Text $h $k }
        foreach ($k in $h.Keys) {
            if ($k -like '@*' -or $k -eq 'issues' -or $known -contains $k) { continue }
            if ($row.Contains([string]$k)) { Set-MggRowField $row ([string]$k) $h[$k] } else { $row[[string]$k] = $h[$k] }
        }
        Write-MggRow -Table Svc_HealthOverview -Require id, service -Row $row
    }
}
