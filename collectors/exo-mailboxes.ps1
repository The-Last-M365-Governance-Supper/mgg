<#mgg
name: exo-mailboxes
shape: sweep
completeness: list
shrinkMinPercent: 90
shrinkMinRows: 30
connector: exo
cadenceMinutes: 1440
tables: Exo_Mailbox
sourceTime: utc
indexes: Exo_Mailbox(UserPrincipalName), Exo_Mailbox(PrimarySmtpAddress), Exo_Mailbox(ExternalDirectoryObjectId)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: Which mailboxes exist, of which type and with which basic settings; it is also the list the other Exchange feeds visit.
source: Exchange Online cmdlet Get-EXOMailbox, one call for the whole tenant
description: Every mailbox of the tenant (user, shared, room, equipment), one row per mailbox, with the properties a governance report starts from. Setting properties (list) replaces the property list. GrantSendOnBehalfTo is Send on Behalf.
#>
param($Item, $Context)

# Checked offline against the installed ExchangeOnlineManagement module (3.9.0): Get-EXOMailbox has -Properties and -ResultSize, and every
# name below is a property of its Mailbox type. VERIFY ON TENANT: that every name is accepted by -Properties and returned by Get-EXOMailbox
# (an unknown name makes the cmdlet fail, which fails the load, so it is noticed at the first run). Least sure: ArchiveQuota,
# ArchiveWarningQuota, AutoExpandingArchiveEnabled, ResourceCapacity, ResourceCustom (set by a property set, not by default; the
# explicit list should be enough, but this was not seen to work).
$properties = 'ExternalDirectoryObjectId', 'UserPrincipalName', 'PrimarySmtpAddress', 'DisplayName', 'RecipientTypeDetails', 'WhenCreated', 'WhenChanged',
              'AccountDisabled', 'HiddenFromAddressListsEnabled', 'ArchiveStatus', 'LitigationHoldEnabled', 'RetentionHoldEnabled', 'AuditEnabled',
              'ForwardingSmtpAddress', 'ForwardingAddress', 'DeliverToMailboxAndForward',
              'ExchangeGuid', 'Name', 'Alias', 'EmailAddresses', 'Office', 'GrantSendOnBehalfTo',
              'ArchiveGuid', 'ArchiveName', 'ArchiveQuota', 'ArchiveWarningQuota', 'AutoExpandingArchiveEnabled',
              'IssueWarningQuota', 'ProhibitSendQuota', 'ProhibitSendReceiveQuota', 'RetentionPolicy',
              'ResourceCapacity', 'ResourceCustom', 'IsShared', 'IsResource',
              'CustomAttribute1', 'CustomAttribute2', 'CustomAttribute3', 'CustomAttribute4', 'CustomAttribute5', 'CustomAttribute6', 'CustomAttribute7', 'CustomAttribute8',
              'CustomAttribute9', 'CustomAttribute10', 'CustomAttribute11', 'CustomAttribute12', 'CustomAttribute13', 'CustomAttribute14', 'CustomAttribute15'      # where most organisations keep their entity, cost centre or location codes

# Optional setting: collectors.exo-mailboxes.properties = ["DisplayName", "CustomAttribute1", ...]. When present it replaces the list above.
# UserPrincipalName, ExternalDirectoryObjectId and RecipientTypeDetails are always added when missing: other feeds key on them.
$custom = @($Context.settings.properties | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
if ($custom.Count -gt 0) {
    $properties = $custom
    foreach ($must in 'UserPrincipalName', 'ExternalDirectoryObjectId', 'RecipientTypeDetails') {
        if ($properties -notcontains $must) { $properties = @($properties) + $must }                  # -contains ignores case
    }
}

# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged, ...). Their Kind decides how they are stored: Utc stays, Local is converted, Unspecified is taken as UTC ONLY
# because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date). VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified
# holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.
# LISTS: every list is read by Get-MggExoList (src\lib\Mgg.Exo.psm1): no error of the read is suppressed, a paging failure of the module fails the feed, nothing partial lands.
# Get-EXOMailbox is an EXO-prefixed (REST) cmdlet: it pages bulk lists; the read still fails closed.
$null = Get-MggExoList -Command Get-EXOMailbox -Style Rest -What 'mailboxes' -Parameters @{ ResultSize = 'Unlimited'; Properties = $properties } -OnItem {
    param($o) $o | Select-Object $properties | Write-MggRow -Table Exo_Mailbox
}
