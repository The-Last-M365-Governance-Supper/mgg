<#mgg
name: exo-dynamic-distribution-groups
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_DynamicDistributionGroup
sourceTime: utc
indexes: Exo_DynamicDistributionGroup(PrimarySmtpAddress), Exo_DynamicDistributionGroup(Guid)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
purpose: Which dynamic distribution groups exist and the filter that decides who is in each.
source: Exchange Online cmdlet Get-DynamicDistributionGroup, one call for the whole tenant
description: Dynamic distribution groups, one row per group, raw: the recipient filter and container that define the membership, owners, who may send to the group. One call for the whole tenant.
#>
param($Item, $Context)

# Documented: Get-DynamicDistributionGroup has -ResultSize (default 1000, so Unlimited is required) and the same Exchange Online "...WithDisplayNames"
# switches as Get-DistributionGroup; the filter is in RecipientFilter and RecipientContainer (the page's own example 4 reads both).
# https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-dynamicdistributiongroup
# VERIFY ON TENANT: that the view-only role accepts the switches, the form of ManagedBy entries, and that every property below exists
# (ExternalDirectoryObjectId and ExchangeObjectId on a dynamic group are the least sure). A missing property lands as NULL.

function ConvertTo-MggList($Value) { , @($Value | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ }) }       # a list, stored as JSON (the comma keeps an empty list a list)

# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged, ...). Their Kind decides how they are stored: Utc stays, Local is converted, Unspecified is taken as UTC ONLY
# because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date). VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified
# holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.
# LISTS: every list is read by Get-MggExoList (src\lib\Mgg.Exo.psm1): no error of the read is suppressed, a paging failure of the module fails the feed, nothing partial lands.
# Get-DynamicDistributionGroup is an older session-style cmdlet: a bulk list that may not page on some module releases (see Get-MggExoList), compared with the count of the REST
# recipient cmdlet for DynamicDistributionGroup (exactly one page, or far fewer, fails the feed; under one page is "not proven (fewer than one page)").
$check = ($Context.settings.exoCountCheck -ne $false)
$exact = ($Context.settings.exoAcceptExactPage -eq $true)
$ddParams = @{ ResultSize = 'Unlimited'; IncludeManagedByWithDisplayNames = $true; IncludeAcceptMessagesOnlyFromWithDisplayNames = $true
               IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames = $true; IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames = $true
               IncludeBypassModerationFromSendersOrMembersWithDisplayNames = $true; IncludeGrantSendOnBehalfToWithDisplayNames = $true; IncludeModeratedByWithDisplayNames = $true }
$null = Get-MggExoList -Command Get-DynamicDistributionGroup -Style Session -What 'dynamic distribution groups' -Parameters $ddParams -CountCommand Get-EXORecipient `
    -CountParameters @{ RecipientTypeDetails = @('DynamicDistributionGroup'); ResultSize = 'Unlimited' } -CountCheck $check -AcceptExactPage $exact -OnItem {
    param($o)
        Write-MggRow -Table Exo_DynamicDistributionGroup -Row ([ordered]@{
            Identity = [string]$o.Identity
            Guid = [string]$o.Guid
            ExchangeObjectId = [string]$o.ExchangeObjectId
            ExternalDirectoryObjectId = [string]$o.ExternalDirectoryObjectId
            Name = [string]$o.Name
            DisplayName = [string]$o.DisplayName
            Alias = [string]$o.Alias
            PrimarySmtpAddress = [string]$o.PrimarySmtpAddress
            EmailAddresses = ConvertTo-MggList $o.EmailAddresses
            RecipientTypeDetails = [string]$o.RecipientTypeDetails
            RecipientFilter = [string]$o.RecipientFilter
            LdapRecipientFilter = [string]$o.LdapRecipientFilter
            RecipientContainer = [string]$o.RecipientContainer
            IncludedRecipients = [string]$o.IncludedRecipients
            ManagedBy = ConvertTo-MggList $o.ManagedBy
            ManagedByWithDisplayNames = ConvertTo-MggList $o.ManagedByWithDisplayNames
            HiddenFromAddressListsEnabled = $o.HiddenFromAddressListsEnabled
            RequireSenderAuthenticationEnabled = $o.RequireSenderAuthenticationEnabled
            AcceptMessagesOnlyFrom = ConvertTo-MggList $o.AcceptMessagesOnlyFrom
            AcceptMessagesOnlyFromWithDisplayNames = ConvertTo-MggList $o.AcceptMessagesOnlyFromWithDisplayNames
            AcceptMessagesOnlyFromDLMembers = ConvertTo-MggList $o.AcceptMessagesOnlyFromDLMembers
            AcceptMessagesOnlyFromDLMembersWithDisplayNames = ConvertTo-MggList $o.AcceptMessagesOnlyFromDLMembersWithDisplayNames
            AcceptMessagesOnlyFromSendersOrMembers = ConvertTo-MggList $o.AcceptMessagesOnlyFromSendersOrMembers
            AcceptMessagesOnlyFromSendersOrMembersWithDisplayNames = ConvertTo-MggList $o.AcceptMessagesOnlyFromSendersOrMembersWithDisplayNames
            RejectMessagesFrom = ConvertTo-MggList $o.RejectMessagesFrom
            RejectMessagesFromDLMembers = ConvertTo-MggList $o.RejectMessagesFromDLMembers
            RejectMessagesFromSendersOrMembers = ConvertTo-MggList $o.RejectMessagesFromSendersOrMembers
            ModerationEnabled = $o.ModerationEnabled
            ModeratedBy = ConvertTo-MggList $o.ModeratedBy
            ModeratedByWithDisplayNames = ConvertTo-MggList $o.ModeratedByWithDisplayNames
            BypassModerationFromSendersOrMembers = ConvertTo-MggList $o.BypassModerationFromSendersOrMembers
            BypassModerationFromSendersOrMembersWithDisplayNames = ConvertTo-MggList $o.BypassModerationFromSendersOrMembersWithDisplayNames
            SendModerationNotifications = [string]$o.SendModerationNotifications
            GrantSendOnBehalfTo = ConvertTo-MggList $o.GrantSendOnBehalfTo
            GrantSendOnBehalfToWithDisplayNames = ConvertTo-MggList $o.GrantSendOnBehalfToWithDisplayNames
            WhenCreated = $o.WhenCreated
            WhenChanged = $o.WhenChanged
        })
}
