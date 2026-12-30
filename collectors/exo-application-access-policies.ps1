<#mgg
name: exo-application-access-policies
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_ApplicationAccessPolicy
sourceTime: utc
indexes: Exo_ApplicationAccessPolicy(AppId), Exo_ApplicationAccessPolicy(ScopeIdentity)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ApplicationAccessPolicy run: View-Only Configuration is the first to try)
purpose: Which applications are limited to which mailbox group by an Exchange application access policy, the older way of scoping an application; no shipped report reads it yet.
source: Exchange Online Get-ApplicationAccessPolicy
description: Exchange application access policies as delivered: application id, the scope group, access right (RestrictAccess or DenyAccess), description. One row per policy. Raw: nothing is computed. Learn says RBAC for Applications replaces these policies.
#>
param($Item, $Context)
# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged). Unspecified is taken as UTC ONLY because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date).
# VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.

# Learn pages checked 2026-12-25: "Get-ApplicationAccessPolicy (ExchangePowerShell)": cloud only; "This feature applies only to apps connecting to the Microsoft Graph API for Outlook resources".
#   The page names no role: it says to look the permissions up with "Find the permissions required to run any Exchange cmdlet".
#   "Role Based Access Control for Applications in Exchange Online" (exchange/permissions-exo/application-rbac) is the source of the rules below.
# RULES FOR THE LATER VIEW (Learn, application-rbac):
#   - "Application Access Policies constrain ONLY the permissions assigned in Microsoft Entra ID." A policy says nothing about a permission an app holds through an Exchange role assignment.
#   - Learn "New-ApplicationAccessPolicy (ExchangePowerShell)", parameter AccessRight: "RestrictAccess: Allows the associated app to only access data that's associated with mailboxes specified by the
#     PolicyScopeGroupID parameter. DenyAccess: Allows the associated app to only access data that's not associated with mailboxes specified by the PolicyScopeGroupID parameter."
#     So RestrictAccess = LIMITED TO the scope group's mailboxes; DenyAccess = EVERYONE EXCEPT the scope group's mailboxes. Same page: where several policies match, DenyAccess wins over RestrictAccess;
#     with any Restrict policy for the app, a mailbox outside those groups is denied; with no policy the app has the access its permission gives. The page also says policies are replaced by RBAC for Applications.
#     This feed lands the value as delivered.
#   - Only direct members of the scope group count (nested members are out of scope; this is stated for the management-scope migration on the same page).
#   - Role-based scoping (exo-app-role-assignments) does NOT restrict a directory grant: "The permissions assigned using Application RBAC act in addition to grants you make in Microsoft Entra ID";
#     the effective permission is the UNION of both. A role assignment WITHOUT a scope is tenant-wide.
# Every list is read by Get-MggExoList (fails closed, no suppressed error). No ResultSize is documented for this cmdlet.
# VERIFY ON TENANT: the property names below (the Learn page lists Identity, Description, ScopeName, AccessRight and AppID in its own example); the role needed; that the list is complete in one call.
$null = Get-MggExoList -Command Get-ApplicationAccessPolicy -Style Rest -What 'application access policies' -OnItem {
    param($o)
    Write-MggRow -Table Exo_ApplicationAccessPolicy -Require Identity -Row ([ordered]@{
        Identity = [string]$o.Identity
        AppId = [string]$(if ($o.AppId) { $o.AppId } else { $o.AppID })
        ScopeName = [string]$o.ScopeName
        ScopeIdentity = [string]$o.ScopeIdentity
        AccessRight = [string]$o.AccessRight
        Description = [string]$o.Description
        IsValid = $o.IsValid
        WhenCreated = $o.WhenCreated
        WhenChanged = $o.WhenChanged })
}
