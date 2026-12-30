<#mgg
name: exo-mailbox-permissions
shape: visit
completeness: loop
connector: exo
cadenceMinutes: 10080
tables: Exo_MailboxPermission, Exo_MailboxPermissionVisit
indexes: Exo_MailboxPermission(Mailbox), Exo_MailboxPermissionVisit(Mailbox)
keys: from Exo_Mailbox_Current select UserPrincipalName where RecipientTypeDetails in ('SharedMailbox','RoomMailbox','EquipmentMailbox','SchedulingMailbox')
maxAttempts: 3
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: Who has Full Access and other rights on shared, room and equipment mailboxes, so each one can be checked for a responsible person.
source: Exchange Online cmdlet Get-EXOMailboxPermission, one call per mailbox
description: Full Access and other mailbox permissions of shared, room, equipment and scheduling mailboxes, one row per entry, inherited and SELF entries included. Item key = user principal name.
#>
param($Item, $Context)

$upn = ([string]$Item.key).Trim()

function Test-NotFound($ErrorRecord) {
    # VERIFY ON TENANT: the exact exception type and text of a mailbox that does not exist (see exo-mailbox-folder-permissions).
    $e = $ErrorRecord.Exception
    "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)" -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist'
}

# Checked offline against the installed module (3.9.0): Get-EXOMailboxPermission has -Identity and -ResultSize.
# VERIFY ON TENANT: that the returned entries carry User, AccessRights, IsInherited, Deny and InheritanceType directly. The module's REST
# type is nested (MailboxPermission.PermissionList); the cmdlet is expected to flatten it, but that was not seen offline.
# No date columns. The read goes through Get-MggExoList (no error suppressed; a paging failure fails the item). Get-EXOMailboxPermission is an EXO-prefixed (REST) cmdlet.
$permList = [System.Collections.Generic.List[object]]::new()
try { $null = Get-MggExoList -Command Get-EXOMailboxPermission -Style Rest -Parameters @{ Identity = $upn; ResultSize = 'Unlimited' } -OnItem { param($o) $permList.Add($o) }; $perms = @($permList) }
catch {
    if (-not (Test-NotFound $_)) { throw }
    Write-MggRow -Table Exo_MailboxPermissionVisit -Row ([ordered]@{ Mailbox = $upn; State = 'NotFound'; PermissionCount = 0 })
    return
}

# Every entry, inherited and SELF included: what to ignore is decided in a view, not here.
$count = 0
foreach ($p in $perms) {
    if ($null -eq $p) { continue }
    Write-MggRow -Table Exo_MailboxPermission -Row ([ordered]@{
        Mailbox = $upn
        User = [string]$p.User
        AccessRights = @($p.AccessRights | ForEach-Object { [string]$_ })       # a list, stored as JSON
        IsInherited = $p.IsInherited
        Deny = $p.Deny
        InheritanceType = [string]$p.InheritanceType
    })
    $count++
}

Write-MggRow -Table Exo_MailboxPermissionVisit -Row ([ordered]@{ Mailbox = $upn; State = 'Active'; PermissionCount = $count })
