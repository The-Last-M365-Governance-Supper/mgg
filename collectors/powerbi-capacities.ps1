<#mgg
name: powerbi-capacities
shape: sweep
completeness: list
shrinkMinPercent: 50
shrinkMinRows: 1
connector: powerbi
cadenceMinutes: 1440
tables: PowerBi_Capacity
indexes: PowerBi_Capacity(CapacityId)
permissions: Power BI Tenant.Read.All, or a service principal allowed to use the read-only admin APIs (tenant setting, through a security group)
purpose: Which Power BI capacities (their size, region and state) the tenant has.
source: Power BI admin REST API GET /admin/capacities
description: Every Power BI capacity of the tenant from the admin API: id, name, SKU (size), region and state. No capacity administrators are kept.
#>
param($Item, $Context)

# Admin "Get Capacities As Admin": GET /v1.0/myorg/admin/capacities
# Written from the Microsoft Learn page "Admin - Get Capacities As Admin - REST API (Power BI Power BI REST APIs)" (read in December 2026; not run against a tenant).
# What the page says: scope Tenant.Read.All or Tenant.ReadWrite.All (delegated); a service principal may call it; limit "Maximum 200 requests per hour"; answer { value: [ { id, displayName,
#   admins, sku, state, region, capacityUserAccessRight, tenantKeyId } ] }; state: NotActivated, Active, Provisioning, ProvisionFailed, PreSuspended, Suspended, Deleting, Deleted, Invalid,
#   UpdatingSku. The page names no paging. A capacity administrator is a person with a role on the capacity, not part of what this feed answers (admins, the key id and the user right are not kept).
#
# THE ONE RESULT RULE (as powerbi-published-to-web): the list is read whole, validated, and only then written; any failure fails the load and the previous Complete load stays visible.
# An empty list: an empty list is not an error of the collector: the engine's shrink guard (header completeness list, shrinkMinPercent and shrinkMinRows, docs\completeness.md) holds a load that has fewer than half the rows of the previous Complete load, so an empty list after a list with rows is HELD and the previous load stays current (acceptShrink accepts it once, console: Feeds, Accept a smaller load); an empty list after an empty list, or a first run that finds nothing, is a complete load with no rows. A tenant without any Premium, Fabric or Embedded capacity answers an empty list.
# VERIFY ON TENANT: (1) that the answer has no next link (a next link in the answer is followed by the paging helper, so a tenant with more capacities is not cut short quietly);
#   (2) that a tenant with no capacity answers an empty value list and not an error; (3) that the service principal needs no capacity permission for this call.
# Settings (collectors.powerbi-capacities): shrinkMinPercent, shrinkMinRows, acceptShrink (the engine's, see docs\completeness.md).

function Get-Text($Value) { if ($null -eq $Value) { $null } else { $t = ([string]$Value).Trim(); if ($t) { $t } else { $null } } }

$collected = [System.Collections.Generic.List[object]]::new()
$state = @{}
# the paging helper follows a next link when the answer has one (the page names none) and carries the guards: a repeated link, empty pages that keep a link, a bare array, the run's deadline
$null = Get-MggAll -Connector powerbi -Uri '/admin/capacities' -Result $state -OnPage {
    param($values)
    foreach ($c in $values) {
        if ($c -isnot [System.Collections.IDictionary]) { throw 'powerbi-capacities: an entry of the list is not an object' }
        if (-not (Get-Text $c['id'])) { throw 'powerbi-capacities: an entry of the list has no id' }
        $collected.Add([ordered]@{ CapacityId = (Get-Text $c['id']); DisplayName = (Get-Text $c['displayName']); Sku = (Get-Text $c['sku']); Region = (Get-Text $c['region']); State = (Get-Text $c['state']) })
    }
}
if (-not $state['hasValue']) { throw 'powerbi-capacities: the answer has no value list' }

foreach ($row in $collected) { Write-MggRow -Table PowerBi_Capacity -Row $row }
