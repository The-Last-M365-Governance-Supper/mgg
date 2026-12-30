<#mgg
name: exo-mailbox-folder-permissions
shape: visit
completeness: loop
connector: exo
cadenceMinutes: 10080
tables: Exo_FolderPermission, Exo_FolderPermissionVisit
indexes: Exo_FolderPermission(Mailbox), Exo_FolderPermissionVisit(Mailbox)
keys: from Exo_Mailbox_Current select UserPrincipalName
maxAttempts: 3
permissions: Exchange.ManageAsApp (application) and a view-only Exchange role for the app
purpose: Who has access to which folder of a mailbox, so shared access to mail folders can be reviewed.
source: Exchange Online cmdlets Get-EXOMailboxFolderStatistics and Get-EXOMailboxFolderPermission, per mailbox and folder
description: Folder permissions of every folder of a mailbox, one row per folder and user. Item key = user principal name. Setting folderTypes (list, for example Calendar, Inbox) limits the folders.
#>
param($Item, $Context)

$upn = ([string]$Item.key).Trim()

# Optional setting: collectors.exo-mailbox-folder-permissions.folderTypes = ["Calendar", "Inbox"]. Empty or absent = all folders.
$types = @($Context.settings.folderTypes | Where-Object { $_ } | ForEach-Object { ([string]$_).Trim() })

function Test-NotFound($ErrorRecord) {
    # VERIFY ON TENANT: the exact exception type and text of a mailbox (or folder) that does not exist. Exchange Online says
    # "The operation couldn't be performed because object '<id>' couldn't be found on '<server>'" (ManagementObjectNotFoundException);
    # the pattern below is a guess that covers that text and its relatives.
    $e = $ErrorRecord.Exception
    "$($e.GetType().Name) $($ErrorRecord.FullyQualifiedErrorId) $($e.Message)" -match 'NotFound|couldn''t be found|could not be found|wasn''t found|was not found|doesn''t exist|does not exist'
}

# 1. the folders. A mailbox that is gone is an answer (NotFound), not a failure.
# The EXO cmdlets (checked offline against the installed module: -Identity exists). VERIFY ON TENANT: that this call is the one that fails first for a missing mailbox.
# No date columns. Every read goes through Get-MggExoList (no error suppressed; a paging failure fails the item).
$folderList = [System.Collections.Generic.List[object]]::new()
try { $null = Get-MggExoList -Command Get-EXOMailboxFolderStatistics -Style Rest -Parameters @{ Identity = $upn } -OnItem { param($o) $folderList.Add($o) }; $folders = @($folderList) }
catch {
    if (-not (Test-NotFound $_)) { throw }
    Write-MggRow -Table Exo_FolderPermissionVisit -Row ([ordered]@{ Mailbox = $upn; State = 'NotFound'; FolderCount = 0; PermissionCount = 0; FoldersSkipped = 0 })
    return
}
if ($types.Count -gt 0) { $folders = @($folders | Where-Object { $types -contains [string]$_.FolderType }) }       # -contains ignores case

# 2. the permissions of every folder
$permissions = 0; $skipped = 0
foreach ($f in $folders) {
    # VERIFY ON TENANT: the identity "<upn>:<folder id>" (the FolderId of the statistics). The alternative is "<upn>:<folder path>",
    # which fails for folder names that contain a slash.
    try { $permList = [System.Collections.Generic.List[object]]::new(); $null = Get-MggExoList -Command Get-EXOMailboxFolderPermission -Style Rest -Parameters @{ Identity = "${upn}:$($f.FolderId)" } -OnItem { param($o) $permList.Add($o) }; $perms = @($permList) }
    catch {
        if (-not (Test-NotFound $_)) { throw }                                  # the folder went away since the statistics, or has no permission list
        $skipped++; continue
    }
    foreach ($p in $perms) {
        $u = $p.User
        Write-MggRow -Table Exo_FolderPermission -Row ([ordered]@{
            Mailbox = $upn; FolderId = [string]$f.FolderId; FolderPath = [string]$f.FolderPath; FolderType = [string]$f.FolderType
            User = $(if ($u.DisplayName) { [string]$u.DisplayName } else { [string]$u })
            UserType = [string]$u.UserType                                       # VERIFY ON TENANT: property of the user object (Default, Anonymous, Internal, External)
            UserSmtpAddress = [string]$u.ADRecipient.PrimarySmtpAddress          # VERIFY ON TENANT: empty for Default and Anonymous
            AccessRights = @($p.AccessRights | ForEach-Object { [string]$_ })    # a list, stored as JSON
            SharingPermissionFlags = [string]$p.SharingPermissionFlags           # VERIFY ON TENANT: empty unless the folder is a shared calendar
        })
        $permissions++
    }
}

Write-MggRow -Table Exo_FolderPermissionVisit -Row ([ordered]@{
    Mailbox = $upn; State = 'Active'; FolderCount = $folders.Count; PermissionCount = $permissions; FoldersSkipped = $skipped })
