<#mgg
name: graph-service-messages
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 360
tables: Svc_Message
indexes: Svc_Message(id), Svc_Message(actionRequiredByDateTime), Svc_Message(category)
permissions: Microsoft Graph ServiceMessage.Read.All (application)
purpose: Which Message Center announcements Microsoft has posted, with the dates by which action is required.
source: Microsoft Graph GET /admin/serviceAnnouncement/messages
description: Every Message Center post of the tenant, raw: title, category, severity, services, tags, major change, action-required date, start and end, last change, the name/value details and the body. The base of a later Message Center watch.
#>
param($Item, $Context)

# Written from the Microsoft Learn pages "List serviceAnnouncement messages" (GET /admin/serviceAnnouncement/messages, v1.0, permission ServiceMessage.Read.All)
# and "serviceUpdateMessage resource type", read in December 2026; not run against a tenant.
# VERIFY ON TENANT: that the application permission ServiceMessage.Read.All is enough, that the property names are as documented (id, title, category, severity, tags,
# services, isMajorChange, actionRequiredByDateTime, startDateTime, endDateTime, lastModifiedDateTime, details as a list of name and value, body with contentType and
# content), that the value sets are as documented (category: preventOrFixIssue, planForChange, stayInformed; severity: normal, high, critical), that viewPoint (read,
# dismissed, archived: a per-user state) is not returned or is empty for an application, and the page size (no $top is sent; a next link is followed).
# Services, tags and details are kept as JSON text; the body is spread over bodyContentType and bodyContent. Nothing is filtered or interpreted here.
function Get-Prop($Object, [string]$Name) {
    if ($Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)) { return $Object[$Name] }
    $null
}
function Get-Text($Object, [string]$Name) { $v = Get-Prop $Object $Name; if ($null -eq $v) { $null } else { [string]$v } }

$known = 'id', 'title', 'category', 'severity', 'isMajorChange', 'actionRequiredByDateTime', 'startDateTime', 'endDateTime', 'lastModifiedDateTime', 'services', 'tags', 'details'
$null = Get-MggAll -Connector graph -Uri ('/admin/serviceAnnouncement/messages?$select=' + ($known -join ',') + ',body') -OnPage {
    param($values)
    foreach ($m in $values) {
        if (-not $m) { continue }
        $row = [ordered]@{}
        foreach ($k in $known) {
            $v = Get-Prop $m $k
            $row[$k] = $(if ($k -in 'services', 'tags', 'details') { @($v | Where-Object { $null -ne $_ }) } elseif ($k -eq 'isMajorChange') { $v } elseif ($null -eq $v) { $null } else { [string]$v })
        }
        $b = Get-Prop $m 'body'
        $row['bodyContentType'] = Get-Text $b 'contentType'
        $row['bodyContent'] = Get-Text $b 'content'
        foreach ($k in $m.Keys) {
            if ($k -like '@*' -or $k -eq 'body' -or $known -contains $k) { continue }
            if ($row.Contains([string]$k)) { Set-MggRowField $row ([string]$k) $m[$k] } else { $row[[string]$k] = $m[$k] }
        }
        Write-MggRow -Table Svc_Message -Require id -Row $row
    }
}
