<#mgg
name: exo-dynamic-distribution-group-members
shape: visit
completeness: loop
connector: exo
cadenceMinutes: 10080
tables: Exo_DynamicDistributionGroupMember, Exo_DynamicDistributionGroupMemberVisit
indexes: Exo_DynamicDistributionGroupMember(DynamicGroup), Exo_DynamicDistributionGroupMemberVisit(DynamicGroup)
keys: from Exo_DynamicDistributionGroup_Current select Guid where Guid is not null
maxAttempts: 3
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
purpose: Who falls inside the filter of each dynamic distribution group today.
source: Exchange Online cmdlet Get-DynamicDistributionGroupMember, one call per group
description: Current members of each dynamic distribution group (the calculated list Exchange stores on the group), one row per member, and one visit row per group with the member count. Item key = group Guid.
#>
param($Item, $Context)

$group = ([string]$Item.key).Trim()

function Test-NotFound($ErrorRecord) {
    # VERIFY ON TENANT: the exact exception type and text of a group that does not exist (see exo-mailbox-folder-permissions).
    $e = $ErrorRecord.Exception
    "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)" -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist'
}

# Documented: Get-DynamicDistributionGroupMember (Exchange Online only) returns "the calculated membership list that's stored on dynamic distribution
# group objects", refreshed every 24 hours; it has -Identity (mandatory), -ResultSize (default 1000, so Unlimited is required, or a large group would be
# cut at 1000 without any error) and -IncludeSoftDeletedObjects. It has NO count option: the only way to know the count is to read the list.
# https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-dynamicdistributiongroupmember
# The alternative, Get-Recipient -RecipientPreviewFilter <the group's RecipientFilter>, evaluates the filter live and is not cheaper.
# VERIFY ON TENANT: the cost on a group with a very large member list, that the view-only role may run it, and that the members carry the properties below.
# No date columns. A dynamic group has no member count of its own (the call above says so), so the listed count cannot be compared with anything: a list of exactly one page (1000) is
# refused as "cannot be proven" unless the feed's setting exoAcceptExactPage is true; a list under one page is recorded as "not proven (fewer than one page)"; a paging error fails the item.
# VERIFY ON TENANT: whether the module release in use pages this cmdlet past 1000 members.
$members = [System.Collections.Generic.List[object]]::new()
try { $null = Get-MggExoList -Command Get-DynamicDistributionGroupMember -Style Session -What "members of $group" -Parameters @{ Identity = $group; ResultSize = 'Unlimited' } -AcceptExactPage ($Context.settings.exoAcceptExactPage -eq $true) -OnItem { param($o) $members.Add($o) } }
catch {
    if (-not (Test-NotFound $_)) { throw }
    Write-MggRow -Table Exo_DynamicDistributionGroupMemberVisit -Row ([ordered]@{ DynamicGroup = $group; State = 'NotFound'; MemberCount = 0 })
    return
}

$count = 0
foreach ($m in $members) {
    if ($null -eq $m) { continue }
    Write-MggRow -Table Exo_DynamicDistributionGroupMember -Row ([ordered]@{
        DynamicGroup = $group
        MemberIdentity = [string]$m.Identity
        MemberExternalDirectoryObjectId = [string]$m.ExternalDirectoryObjectId
        PrimarySmtpAddress = [string]$m.PrimarySmtpAddress
        DisplayName = [string]$m.DisplayName
        RecipientType = [string]$m.RecipientType
        RecipientTypeDetails = [string]$m.RecipientTypeDetails
    })
    $count++
}

Write-MggRow -Table Exo_DynamicDistributionGroupMemberVisit -Row ([ordered]@{ DynamicGroup = $group; State = 'Active'; MemberCount = $count })
