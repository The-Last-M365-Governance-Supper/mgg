<#mgg
name: graph-oauth2-grants
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_OAuth2Grant
require: id
indexes: Entra_OAuth2Grant(clientId), Entra_OAuth2Grant(resourceId), Entra_OAuth2Grant(principalId)
uri: /oauth2PermissionGrants?$select=id,clientId,consentType,principalId,resourceId,scope
permissions: Microsoft Graph Directory.Read.All (application); Microsoft lists no narrower read-only permission for this list (DelegatedPermissionGrant.ReadWrite.All is a write permission and is not needed)
purpose: Which delegated permissions have been consented to for each application, by an administrator or by a user.
description: Every delegated permission grant of the tenant (admin consent for all users, or consent by one user): client, resource, consent type, user and the space-separated scopes. A header-only collector.
#>
