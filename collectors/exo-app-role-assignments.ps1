<#mgg
name: exo-app-role-assignments
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_AppRoleAssignment, Exo_ManagementScope
sourceTime: utc
indexes: Exo_AppRoleAssignment(RoleAssignee), Exo_AppRoleAssignment(Role), Exo_ManagementScope(Name)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (VERIFY ON TENANT which role lets Get-ManagementRoleAssignment and Get-ManagementScope run: View-Only Configuration is the first to try)
purpose: Which applications hold which Exchange role and over which management scope, so an application's reach into mailboxes can be explained; no shipped report reads it yet.
source: Exchange Online Get-ManagementRoleAssignment (assignee a service principal) and Get-ManagementScope
description: Exchange role assignments whose assignee is a service principal (application RBAC): role, assignee, the custom resource scope name or the fact that there is none; and the management scopes with their filters. Two lists as delivered, nothing computed.
#>
param($Item, $Context)
# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged). Unspecified is taken as UTC ONLY because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date).
# VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.

# Learn pages checked 2026-12-25: "Get-ManagementRoleAssignment (ExchangePowerShell)": no role named (see "Find the permissions required to run any Exchange cmdlet"); parameters include
#   -RoleAssigneeType whose documented values are User, SecurityGroup, RoleAssignmentPolicy, ForeignSecurityPrincipal, RoleGroup, LinkedRoleGroup, Computer (ServicePrincipal is NOT in that list
#   although the application-rbac page prints RoleAssigneeType ServicePrincipal), so the list is read whole and the service principals are picked here. "Get-ManagementScope (ExchangePowerShell)":
#   returns the scopes; no role named. "Role Based Access Control for Applications in Exchange Online": a role assignment "ties together a principal, role, and custom resource scope"; the scope
#   is a management scope (a recipient filter) or an administrative unit (-RecipientAdministrativeUnitScope); "Exclusive management scopes don't restrict app access".
# RULES FOR THE LATER VIEW (Learn, application-rbac):
#   - A role assignment WITHOUT a custom resource scope (and without an administrative unit) is TENANT-WIDE for that role.
#   - Application RBAC does NOT restrict a directory grant: it ADDS to it ("the assigned permissions are a union operation on the permissions from Microsoft Entra ID and the permissions
#     assigned in Exchange Online RBAC"). Only Application Access Policies constrain Entra-granted permissions, and only a RestrictAccess policy means "limited to"; DenyAccess means "everyone except".
#   - RBAC for Applications replaces Application Access Policies; an app can have both.
#   - The assignee name here is the service principal's object id or name as Exchange shows it; the join to the directory goes through exo-service-principals (ObjectId = enterprise application id).
# The scope of an assignment is landed in the assignment row as delivered (CustomResourceScope, CustomRecipientWriteScope, RecipientAdministrativeUnitScope, RecipientWriteScope, ConfigWriteScope);
# the scope's filter is in Exo_ManagementScope (RecipientFilter, RecipientRoot, ScopeRestrictionType, Exclusive), joined by name. Nothing is joined or computed here.
# VERIFY ON TENANT: every property name below (not documented on the cmdlet pages, taken from the application-rbac examples and the parameter names); that RoleAssigneeType reads ServicePrincipal
#   for these assignments; that a plain Get-ManagementRoleAssignment returns the application assignments; how long the lists are (a tenant with many role groups returns a lot of rows that are dropped here);
#   the role needed for each cmdlet.
$null = Get-MggExoList -Command Get-ManagementRoleAssignment -Style Rest -What 'management role assignments' -OnItem {
    param($o)
    if ([string]$o.RoleAssigneeType -ne 'ServicePrincipal') { return }
    Write-MggRow -Table Exo_AppRoleAssignment -Require Identity -Row ([ordered]@{
        Identity = [string]$o.Identity
        Name = [string]$o.Name
        Role = [string]$o.Role
        RoleAssignee = [string]$o.RoleAssignee
        RoleAssigneeName = [string]$o.RoleAssigneeName
        RoleAssigneeType = [string]$o.RoleAssigneeType
        AssignmentMethod = [string]$o.AssignmentMethod
        CustomResourceScope = [string]$o.CustomResourceScope
        CustomRecipientWriteScope = [string]$o.CustomRecipientWriteScope
        RecipientAdministrativeUnitScope = [string]$o.RecipientAdministrativeUnitScope
        RecipientWriteScope = [string]$o.RecipientWriteScope
        ConfigWriteScope = [string]$o.ConfigWriteScope
        Enabled = $o.Enabled
        Exclusive = $o.Exclusive
        Delegating = $o.Delegating
        WhenCreated = $o.WhenCreated })
}
$null = Get-MggExoList -Command Get-ManagementScope -Style Rest -What 'management scopes' -OnItem {
    param($o)
    Write-MggRow -Table Exo_ManagementScope -Require Name -Row ([ordered]@{
        Name = [string]$o.Name
        Identity = [string]$o.Identity
        ScopeRestrictionType = [string]$o.ScopeRestrictionType
        Exclusive = $o.Exclusive
        RecipientRoot = [string]$o.RecipientRoot
        RecipientFilter = [string]$o.RecipientFilter
        WhenCreated = $o.WhenCreated })
}
