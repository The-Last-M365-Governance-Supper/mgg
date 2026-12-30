<#mgg
name: graph-service-issues
shape: sweep
completeness: list
shrinkMinPercent: 0
connector: graph
cadenceMinutes: 30
tables: Svc_Issue, Svc_IssuePost
indexes: Svc_Issue(id), Svc_Issue(service), Svc_IssuePost(issueId)
permissions: Microsoft Graph ServiceHealth.Read.All (application)
purpose: Which service incidents and advisories Microsoft has posted for the tenant and how they developed.
source: Microsoft Graph GET /admin/serviceAnnouncement/issues
description: Every service incident and advisory the Microsoft 365 service health holds for the tenant, with its status and dates, and every post of its timeline (one row per post). Open and recently resolved issues.
#>
param($Item, $Context)

# Written from the Microsoft Learn pages "List issues" (GET /admin/serviceAnnouncement/issues, v1.0, permission ServiceHealth.Read.All), "serviceHealthIssue
# resource type" and "serviceHealthIssuePost resource type", read in December 2026. Completed a read-only run on a tenant; the VERIFY ON TENANT marks below stay until each point is confirmed.
# VERIFY ON TENANT: that the application permission ServiceHealth.Read.All is enough, that the posts come inline in each issue (the page shows them so; if
# they do not, a call per issue is needed), that the property names are as documented (id, title, service, feature, featureGroup, classification, origin, status,
# impactDescription, isResolved, startDateTime, endDateTime, lastModifiedDateTime, details, posts with createdDateTime, postType and description holding contentType and content),
# how far back the list goes (the page does not say; resolved issues are expected to disappear after a while), and the page size (no $top is sent; a next link is followed).
# A post has no id of its own: its place in the list of the issue (PostNo, from 1) is what tells two posts of one issue apart.
function Get-Prop($Object, [string]$Name) {
    if ($Object -is [System.Collections.IDictionary] -and $Object.Contains($Name)) { return $Object[$Name] }
    $null
}
function Get-Text($Object, [string]$Name) { $v = Get-Prop $Object $Name; if ($null -eq $v) { $null } else { [string]$v } }

$issueKnown = 'id', 'title', 'service', 'feature', 'featureGroup', 'classification', 'origin', 'status', 'impactDescription', 'isResolved',
              'startDateTime', 'endDateTime', 'lastModifiedDateTime', 'details'
$null = Get-MggAll -Connector graph -Uri ('/admin/serviceAnnouncement/issues?$select=' + ($issueKnown -join ',') + ',posts') -OnPage {
    param($values)
    foreach ($i in $values) {
        if (-not $i) { continue }
        # The issue: every property but the posts, which are a table of their own. The name/value list of details is kept as JSON text.
        $row = [ordered]@{}
        foreach ($k in $issueKnown) { $row[$k] = $(if ($k -eq 'details') { Get-Prop $i $k } elseif ($k -eq 'isResolved') { Get-Prop $i $k } else { Get-Text $i $k }) }
        foreach ($k in $i.Keys) {
            if ($k -like '@*' -or $k -eq 'posts' -or $issueKnown -contains $k) { continue }
            if ($row.Contains([string]$k)) { Set-MggRowField $row ([string]$k) $i[$k] } else { $row[[string]$k] = $i[$k] }
        }
        Write-MggRow -Table Svc_Issue -Require id -Row $row

        $no = 0
        foreach ($p in @(Get-Prop $i 'posts')) {
            if (-not $p) { continue }
            $no++
            $d = Get-Prop $p 'description'
            Write-MggRow -Table Svc_IssuePost -Row ([ordered]@{
                issueId = (Get-Text $i 'id'); PostNo = $no; createdDateTime = (Get-Text $p 'createdDateTime'); postType = (Get-Text $p 'postType')
                contentType = (Get-Text $d 'contentType'); content = (Get-Text $d 'content') })
        }
    }
}
