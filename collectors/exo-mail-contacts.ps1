<#mgg
name: exo-mail-contacts
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_MailContact
sourceTime: utc
indexes: Exo_MailContact(PrimarySmtpAddress), Exo_MailContact(ExternalDirectoryObjectId)
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app (View-Only Recipients)
purpose: Which contacts and mail users with an external address exist in the directory.
source: Exchange Online cmdlets Get-MailContact and Get-MailUser, one call each for the whole tenant
description: Mail contacts and mail users of the tenant (objects with an external e-mail address), one row per object, raw. RecipientTypeDetails tells MailContact from MailUser.
#>
param($Item, $Context)

# Get-MailContact and Get-MailUser are classic Exchange cmdlets (no Get-EXO* twin, no -Properties): they return every property of the object.
# Documented: both have -ResultSize (default 1000, so Unlimited is required) and no mandatory parameter; Get-MailUser also returns guest users of
# Microsoft 365 Groups. https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-mailcontact
# https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-mailuser
# VERIFY ON TENANT: that the app's view-only role may run both, and that every property below exists on the result. A property that is missing
# lands as NULL, it does not fail the load. Least sure: ExternalDirectoryObjectId on a mail contact, WhenChanged, ExchangeObjectId.

function ConvertTo-MggList($Value) { , @($Value | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ }) }       # a list, stored as JSON (the comma keeps an empty list a list)

function ConvertTo-ContactRow($o) {
    [ordered]@{
        Identity = [string]$o.Identity
        ExchangeObjectId = [string]$o.ExchangeObjectId
        ExternalDirectoryObjectId = [string]$o.ExternalDirectoryObjectId
        Name = [string]$o.Name
        DisplayName = [string]$o.DisplayName
        Alias = [string]$o.Alias
        ExternalEmailAddress = [string]$o.ExternalEmailAddress              # as returned, with its type prefix, for example SMTP:name@example.com
        PrimarySmtpAddress = [string]$o.PrimarySmtpAddress
        EmailAddresses = ConvertTo-MggList $o.EmailAddresses
        RecipientType = [string]$o.RecipientType
        RecipientTypeDetails = [string]$o.RecipientTypeDetails
        HiddenFromAddressListsEnabled = $o.HiddenFromAddressListsEnabled
        WhenCreated = $o.WhenCreated
        WhenChanged = $o.WhenChanged
    }
}

# DATES: the cmdlets return [datetime] values (WhenCreated, WhenChanged, ...). Their Kind decides how they are stored: Utc stays, Local is converted, Unspecified is taken as UTC ONLY
# because this header says `sourceTime: utc` (without it Write-MggRow refuses such a date). VERIFY ON TENANT: that the module returns these dates in UTC (Kind Utc, or Unspecified
# holding the UTC time); if it returns the time of the machine that runs MGG with Kind Unspecified, remove `sourceTime: utc` and convert in the collector.
# LISTS: every list is read by Get-MggExoList (src\lib\Mgg.Exo.psm1): no error of the read is suppressed, a paging failure of the module fails the feed, nothing partial lands.
# Get-MailContact and Get-MailUser are the older session-style cmdlets: bulk lists that may not page on some module releases (see Get-MggExoList). Each is compared with the count of the
# REST recipient cmdlet for the same recipient types: exactly one page, or far fewer than that count, fails the feed. A list under one page is recorded as "not proven (fewer than one page)".
# VERIFY ON TENANT: that Get-EXORecipient -RecipientTypeDetails MailContact / MailUser, GuestMailUser count the same objects as these two cmdlets.
$check = ($Context.settings.exoCountCheck -ne $false)
$exact = ($Context.settings.exoAcceptExactPage -eq $true)
$null = Get-MggExoList -Command Get-MailContact -Style Session -What 'mail contacts' -Parameters @{ ResultSize = 'Unlimited' } -CountCommand Get-EXORecipient `
    -CountParameters @{ RecipientTypeDetails = @('MailContact'); ResultSize = 'Unlimited' } -CountCheck $check -AcceptExactPage $exact -OnItem {
    param($o) if ($null -ne $o) { Write-MggRow -Table Exo_MailContact -Row (ConvertTo-ContactRow $o) }
}
$null = Get-MggExoList -Command Get-MailUser -Style Session -What 'mail users' -Parameters @{ ResultSize = 'Unlimited' } -CountCommand Get-EXORecipient `
    -CountParameters @{ RecipientTypeDetails = @('MailUser', 'GuestMailUser'); ResultSize = 'Unlimited' } -CountCheck $check -AcceptExactPage $exact -OnItem {
    param($o) if ($null -ne $o) { Write-MggRow -Table Exo_MailContact -Row (ConvertTo-ContactRow $o) }
}
