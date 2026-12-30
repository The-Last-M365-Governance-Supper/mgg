<#mgg
name: graph-licenses
shape: sweep
completeness: list
shrinkMinPercent: 80
shrinkMinRows: 10
connector: graph
cadenceMinutes: 1440
tables: Entra_License
require: skuId, skuPartNumber
indexes: Entra_License(skuId), Entra_License(skuPartNumber)
uri: /subscribedSkus?$select=id,skuId,skuPartNumber,appliesTo,capabilityStatus,consumedUnits,prepaidUnits,servicePlans
permissions: Microsoft Graph LicenseAssignment.Read.All or Directory.Read.All (application)
purpose: Which licences the tenant has bought and how many units are used.
description: Every licence the tenant has bought, with units bought and used. A header-only collector: the uri line is the whole collection.
#>
