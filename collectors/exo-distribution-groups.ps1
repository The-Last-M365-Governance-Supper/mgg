<#mgg
name: exo-distribution-groups
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_DistributionGroup
sourceTime: utc
indexes: Exo_DistributionGroup(PrimarySmtpAddress), Exo_DistributionGroup(ExternalDirectoryObjectId)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
purpose: Which distribution and mail-enabled security groups exist, who manages them and who may send to them.
source: Exchange Online cmdlet Get-DistributionGroup, one call for the whole tenant
description: Distribution groups and mail-enabled security groups, one row per group, raw: owners (ManagedBy), who may send to the group, moderation, join and depart rules. One call for the whole tenant.
#>
param($Item, $Context)

# Documented: Get-DistributionGroup has -ResultSize (default 1000, so Unlimited is required) and, in Exchange Online only, the switches
# -IncludeManagedByWithDisplayNames, -IncludeAcceptMessagesOnlyFromWithDisplayNames, -IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames,
# -IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames, -IncludeBypassModerationFromSendersOrMembersWithDisplayNames,
# -IncludeGrantSendOnBehalfToWithDisplayNames and -IncludeModeratedByWithDisplayNames. Without them the "...WithDisplayNames" properties are empty and
# the sender lists are shown as GUIDs. https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-distributiongroup
# Both forms are landed: the raw list (ManagedBy) and the resolved one (ManagedByWithDisplayNames), so a report can tell an owner that is gone from one
# that was not resolved. There is no "...WithDisplayNames" switch for the RejectMessagesFrom lists: they land as Exchange returns them.
# VERIFY ON TENANT: the exact form of ManagedBy entries (see docs\field-guide\data-mapping.md), that the view-only role accepts the switches, and that every
# property below exists. A missing property lands as NULL.

function ConvertTo-MggList($Value) { , @($Value | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ }) }       # a list, stored as JSON (the comma keeps an empty list a list)

# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged, ...). Their Kind decides how they are stored: Utc stays, Local is converted, Unspecified is taken as UTC ONLY
# because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date). VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified
# holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.
# LISTS: every list is read by Get-MggExoList (src\lib\Mgg.Exo.psm1): no error of the read is suppressed, a paging failure of the module fails the feed, nothing partial lands.
# Get-DistributionGroup is an older session-style cmdlet: a bulk list that may not page on some module releases (see Get-MggExoList). It is compared with the count of the REST
# recipient cmdlet for the same recipient types (exactly one page, or far fewer, fails the feed; under one page is "not proven (fewer than one page)").
# VERIFY ON TENANT: that these RecipientTypeDetails are the ones Get-DistributionGroup returns (room lists are among them).
$check = ($Context.settings.exoCountCheck -ne $false)
$exact = ($Context.settings.exoAcceptExactPage -eq $true)
$dgParams = @{ ResultSize = 'Unlimited'; IncludeManagedByWithDisplayNames = $true; IncludeAcceptMessagesOnlyFromWithDisplayNames = $true
               IncludeAcceptMessagesOnlyFromDLMembersWithDisplayNames = $true; IncludeAcceptMessagesOnlyFromSendersOrMembersWithDisplayNames = $true
               IncludeBypassModerationFromSendersOrMembersWithDisplayNames = $true; IncludeGrantSendOnBehalfToWithDisplayNames = $true; IncludeModeratedByWithDisplayNames = $true }
$null = Get-MggExoList -Command Get-DistributionGroup -Style Session -What 'distribution groups' -Parameters $dgParams -CountCommand Get-EXORecipient `
    -CountParameters @{ RecipientTypeDetails = @('MailUniversalDistributionGroup', 'MailUniversalSecurityGroup', 'MailNonUniversalGroup', 'RoomList'); ResultSize = 'Unlimited' } `
    -CountCheck $check -AcceptExactPage $exact -OnItem {
    param($o)
        Write-MggRow -Table Exo_DistributionGroup -Row ([ordered]@{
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
            GroupType = [string]$o.GroupType                                  # a flags text, for example Universal, SecurityEnabled
            ManagedBy = ConvertTo-MggList $o.ManagedBy
            ManagedByWithDisplayNames = ConvertTo-MggList $o.ManagedByWithDisplayNames
            HiddenFromAddressListsEnabled = $o.HiddenFromAddressListsEnabled
            RequireSenderAuthenticationEnabled = $o.RequireSenderAuthenticationEnabled       # 1 = internal senders only, 0 = accepts external senders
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
            MemberJoinRestriction = [string]$o.MemberJoinRestriction
            MemberDepartRestriction = [string]$o.MemberDepartRestriction
            WhenCreated = $o.WhenCreated
            WhenChanged = $o.WhenChanged
            IsDirSynced = $o.IsDirSynced
        })
}
