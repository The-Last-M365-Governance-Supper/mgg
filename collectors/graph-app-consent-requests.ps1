<#mgg
name: graph-app-consent-requests
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_AppConsentRequest, Entra_AppConsentUserRequest
indexes: Entra_AppConsentRequest(AppId), Entra_AppConsentUserRequest(AppConsentRequestId), Entra_AppConsentUserRequest(Status)
permissions: Microsoft Graph ConsentRequest.Read.All (application)
purpose: Which applications people have asked an administrator to approve and how long the request has been waiting, without who asked or who reviewed; no shipped report reads it yet.
source: Microsoft Graph GET /identityGovernance/appConsent/appConsentRequests and, per request, its userConsentRequests
description: Admin consent requests of the tenant (identity governance, admin consent workflow): which applications people are waiting for and for how long. One row per app consent request (application, pending scopes, count of user requests) and one row per user request under it (id, status, created and completed times, approval stage count, stage status, review result and time). WHO asked and WHO reviewed is not collected, nor is any free text people wrote.
#>
param($Item, $Context)

# Learn pages checked 2026-12-25 (all v1.0):
#   "List appConsentRequests - Microsoft Graph v1.0": GET /identityGovernance/appConsent/appConsentRequests. Least privileged (delegated and application): ConsentRequest.Read.All
#       (higher: ConsentRequest.ReadWrite.All). Options named: $select, $skip, $top, $filter (eq), $orderby. No licence prerequisite is stated on the page.
#   "appConsentRequest resource type": appDisplayName, appId, id, pendingScopes (appConsentRequestScope: displayName); relationship userConsentRequests.
#       Requests exist only when the admin consent workflow is enabled for the tenant.
#   "List userConsentRequests - Microsoft Graph v1.0": GET /identityGovernance/appConsent/appConsentRequests/{id}/userConsentRequests (same permission; $select, $skip, $top, $filter, $orderby).
#       Sample: id, status, createdDateTime, approval{id, stages[{id, displayName, reviewedDateTime, reviewResult, status, assignedToMe}]}, approvalId, completedDateTime, customData (the requester, reason and reviewer fields of the sample are not read).
#   "userConsentRequest resource type": status = Initializing | InProgress | Expired | Completed. "approvalStage resource type": reviewResult NotReviewed | Approved | Denied (the sample shows "Approve"), status InProgress | Initializing | Completed | Expired.
# PRODUCT BOUNDARY: MGG is governance, not security or HR. It does not land the identity of a person as the doer of an action: the requester (createdBy), the reviewer (reviewedBy)
#   and the free text people wrote (reason, justification) are read from the answer by nobody and landed nowhere. The feed shows which applications people are waiting for and for how long.
# Landed as delivered. PendingScopes = the scope names, space separated. An approval has stages: the LAST stage is landed in the Stage columns, ApprovalStageCount says how many there are.
# The list of requests answers userConsentRequests as an empty list (not expanded), so each request is read with one more call; a request that is gone meanwhile (404) is skipped.
# A 403 (no permission, or the workflow is not available) ends the feed with a message: it is NOT COLLECTED, never "no requests".
# VERIFY ON TENANT: that approval and its stages are returned inline by the userConsentRequests list (the sample shows them; if not, ask with $expand=approval($expand=stages));
#   that $select is accepted on the requests list; whether consentType (shown in one sample of the list, not in the property table) comes back: it is landed when it does; the licence needed
#   for the admin consent workflow (not stated on these pages); page sizes.
function Test-MggRefused($Ex) {
    while ($Ex) {
        if ($Ex.Data -and $Ex.Data['MggHttp'] -eq 'Denied') { return $true }
        if ($Ex.PSObject.Properties['Status'] -and [int]$Ex.Status -in 401, 403) { return $true }
        $Ex = $Ex.InnerException
    }
    $false
}
function ConvertTo-Names($Scopes) { (@($Scopes | Where-Object { $_ } | ForEach-Object { [string]$_['displayName'] } | Where-Object { $_ }) -join ' ') }
try {
    $requests = @(Invoke-MggPaged -Connector graph -Uri '/identityGovernance/appConsent/appConsentRequests?$select=id,appId,appDisplayName,pendingScopes')
    foreach ($q in $requests) {
        if (-not $q) { continue }
        $rid = [string]$q['id']
        if (-not $rid) { throw 'an app consent request came back without an id' }
        # no-select: the userConsentRequests of the sample carry the approval (a navigation property) inline by default; a $select would drop it. The answer holds identities and free text that are not read (see PRODUCT BOUNDARY). VERIFY ON TENANT, see above.
        $res = @{}
        $users = @(Invoke-MggPaged -Connector graph -Uri "/identityGovernance/appConsent/appConsentRequests/$rid/userConsentRequests" -AllowStatus 404 -Result $res)
        if ($res.status -eq 404) { continue }
        Write-MggRow -Table Entra_AppConsentRequest -Require Id -Row ([ordered]@{
            Id = $rid; AppId = $q['appId']; AppDisplayName = $q['appDisplayName']; ConsentType = $q['consentType']
            PendingScopes = (ConvertTo-Names $q['pendingScopes']); PendingScopeCount = @($q['pendingScopes'] | Where-Object { $_ }).Count; UserRequestCount = $users.Count })
        foreach ($u in $users) {
            $stages = @(); if ($u['approval']) { $stages = @($u['approval']['stages'] | Where-Object { $_ }) }
            $st = if ($stages.Count -gt 0) { $stages[$stages.Count - 1] } else { $null }
            Write-MggRow -Table Entra_AppConsentUserRequest -Require AppConsentRequestId, Id -Row ([ordered]@{
                AppConsentRequestId = $rid; Id = $u['id']; Status = $u['status']; CreatedDateTime = $u['createdDateTime']; CompletedDateTime = $u['completedDateTime']
                ApprovalStageCount = $stages.Count
                StageStatus = $(if ($st) { $st['status'] }); StageReviewResult = $(if ($st) { $st['reviewResult'] }); StageReviewedDateTime = $(if ($st) { $st['reviewedDateTime'] }) })
        }
    }
}
catch {
    if (Test-MggRefused $_.Exception) {
        Stop-MggItem -Fail 'refused (401/403): the admin consent requests need the application permission ConsentRequest.Read.All (and the admin consent workflow; Learn states no licence). This feed is NOT COLLECTED; an empty table would be wrong.'
    }
    throw
}
