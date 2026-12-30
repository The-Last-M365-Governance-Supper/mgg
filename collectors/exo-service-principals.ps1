<#mgg
name: exo-service-principals
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_ServicePrincipal
sourceTime: utc
indexes: Exo_ServicePrincipal(ObjectId), Exo_ServicePrincipal(AppId)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ServicePrincipal run: View-Only Configuration is the first to try)
purpose: Which service principals Exchange itself knows, so an Exchange role assignment can be matched to its Entra application; no shipped report reads it yet.
source: Exchange Online Get-ServicePrincipal
description: The service principal references of Exchange Online (the pointers that role assignments use), as delivered: identity, display name, application id and the object id they point to. One row per reference. Raw.
#>
param($Item, $Context)
# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged). Unspecified is taken as UTC ONLY because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date).
# VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.

# Learn pages checked 2026-12-25: "Get-ServicePrincipal (ExchangePowerShell)": "In Exchange Online, service principals are references to the service principals in Microsoft Entra ID."
#   Identity can be Name, DN, GUID, AppId or ObjectId. The page names no role (see "Find the permissions required to run any Exchange cmdlet").
#   "Role Based Access Control for Applications in Exchange Online": New-ServicePrincipal -AppId <client application id> -ObjectId <service principal object id>; "Don't use the IDs from the App
#   Registrations page ... The red outlined 'Application ID' is the AppID and the 'Object ID' is the ServiceID": ObjectId here is the object id of the ENTERPRISE APPLICATION (service principal),
#   NOT of the app registration. Both ids are landed so a view can join to Entra_ServicePrincipal (Id = ObjectId, AppId = AppId) without guessing. A deleted Entra service principal is removed
#   from Exchange automatically (same page).
# VERIFY ON TENANT: the property names (Identity, Name, DisplayName, AppId, ObjectId, Guid are assumed from the page's own examples: the example prints DisplayName, ObjectId, AppId);
#   the role needed; that the list is complete in one call.
$null = Get-MggExoList -Command Get-ServicePrincipal -Style Rest -What 'Exchange service principals' -OnItem {
    param($o)
    Write-MggRow -Table Exo_ServicePrincipal -Require ObjectId -Row ([ordered]@{
        Identity = [string]$o.Identity
        Name = [string]$o.Name
        DisplayName = [string]$o.DisplayName
        AppId = [string]$o.AppId
        ObjectId = [string]$o.ObjectId
        Guid = [string]$o.Guid
        WhenCreated = $o.WhenCreated })
}
