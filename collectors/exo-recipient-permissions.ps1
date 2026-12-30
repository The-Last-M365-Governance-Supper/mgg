<#mgg
name: exo-recipient-permissions
shape: sweep
completeness: list
connector: exo
cadenceMinutes: 1440
tables: Exo_RecipientPermission
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: Who may send as another recipient (Send As), so delegated sending can be reviewed.
source: Exchange Online cmdlet Get-EXORecipientPermission, one call for the whole tenant
description: Send As permission on every recipient of the tenant, one row per entry. One call for the whole tenant.
#>
param($Item, $Context)

# Checked offline against the installed module (3.9.0): Get-EXORecipientPermission has -ResultSize and -Identity is optional (the module's own
# example is "Get-EXORecipientPermission -ResultSize 100"), and its RecipientPermission type has exactly these six properties.
# VERIFY ON TENANT: that the call without -Identity returns the whole tenant with -ResultSize Unlimited, and how long it takes.
# No date columns (nothing here depends on the kind of a date). Get-EXORecipientPermission is an EXO-prefixed (REST) cmdlet; the read goes through Get-MggExoList and fails closed.
$null = Get-MggExoList -Command Get-EXORecipientPermission -Style Rest -What 'recipient permissions' -Parameters @{ ResultSize = 'Unlimited' } -OnItem {
    param($o)
    $o | Select-Object Identity, Trustee, AccessControlType, AccessRights, IsInherited, InheritanceType | Write-MggRow -Table Exo_RecipientPermission
}
