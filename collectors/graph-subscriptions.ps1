<#mgg
name: graph-subscriptions
shape: sweep
completeness: list
connector: graph
cadenceMinutes: 1440
tables: Entra_Subscription
indexes: Entra_Subscription(skuId), Entra_Subscription(skuPartNumber)
uri: /directory/subscriptions
permissions: Microsoft Graph Organization.Read.All or Directory.Read.All (application)
purpose: Which commercial subscriptions the tenant holds, their status, trial flag and next lifecycle date.
description: The commercial subscriptions of the tenant with created date, next lifecycle date, status, trial flag and licences. A header-only collector: the uri line is the whole collection. Built, not yet run against a tenant.
#>
# no-select: the commercial subscriptions of a tenant are a short list (a handful of rows) and the collector lands every field the service returns.
# Microsoft Graph v1.0, GET /directory/subscriptions, resource companySubscription (documentation checked 24 December 2026):
#   https://learn.microsoft.com/en-us/graph/api/directory-list-subscriptions?view=graph-rest-1.0
#   https://learn.microsoft.com/en-us/graph/api/resources/companysubscription?view=graph-rest-1.0
# Properties landed as returned: id, commerceSubscriptionId, createdDateTime, isTrial, nextLifecycleDateTime (the date the subscription moves to the next state given by status,
# if it is not renewed: a renewal or an end, the data does not say which), ownerId, ownerTenantId, ownerType, serviceStatus (JSON), skuId, skuPartNumber, status
# (Enabled, Deleted, Suspended, Warning, LockedOut), totalLicenses.
# Permission: least privileged Organization.Read.All (application and delegated); higher privileged Directory.Read.All and (write) Organization.ReadWrite.All.
# graph-licenses asks for LicenseAssignment.Read.All or Directory.Read.All: an app that holds Directory.Read.All is enough; one that holds only LicenseAssignment.Read.All needs Organization.Read.All added.
# Read-only: one GET. Not verified against a tenant.
