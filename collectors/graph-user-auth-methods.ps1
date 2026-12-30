<#mgg
name: graph-user-auth-methods
shape: visit
completeness: loop
connector: graph
policy: patient
cadenceMinutes: 10080
tables: Entra_UserAuthMethod, Entra_UserAuthMethodVisit
indexes: Entra_UserAuthMethod(UserId), Entra_UserAuthMethodVisit(UserId)
keys: from Entra_User_Current select Id where UserType = 'Member' and AccountEnabled = 1
permissions: Microsoft Graph UserAuthenticationMethod.Read.All (application)
purpose: Which sign-in and multi-factor methods each enabled member user has registered, so users without strong methods can be found.
source: Microsoft Graph GET /users/{id}/authentication/methods, one call per user
description: Authentication (MFA) methods of every enabled member user, one row per method (user id, method type, created date only: no phone number, mail address, display name, method id or method object), one call per user. Item key = user object id. Runs under the throttling policy 'patient'.
#>
param($Item, $Context)

# Why only enabled members: this is one call per user, so the number of users is the cost. Disabled accounts cannot sign in,
# and a guest normally signs in with the methods of its home tenant.
# VERIFY ON TENANT: what a guest answers here; if guests are wanted, drop the UserType condition from 'keys' in the header.
# The columns of Entra_User_Current used above (Id, UserType, AccountEnabled) come from collectors\graph-users.ps1.

$userId = ([string]$Item.key).Trim()
if ($userId -notmatch '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    Stop-MggItem -Fail "Item key is not a user object id: $userId"
}

# The list is small (a handful of methods) but is paged like every Graph list.
# 404 is an answer: the user was deleted after the user sweep. Only the first page may answer it (Invoke-MggPaged -AllowStatus).
# VERIFY ON TENANT: that a deleted user answers 404 here (and not 400 or an empty list).
# no-select: the collection holds objects of several types (phone, e-mail, Authenticator, FIDO2, ...); a $select can only name the properties of the base type (the id), and what is landed
# is the type (@odata.type) and createdDateTime, a property of the derived types. The type is checked on every row instead: a row without it fails the load (-Require).
$res = @{}
$methods = @(Invoke-MggPaged -Connector graph -Uri "/users/$userId/authentication/methods" -AllowStatus 404 -Result $res)
if ($res.status -eq 404) {
    Write-MggRow -Table Entra_UserAuthMethodVisit -Row ([ordered]@{ UserId = $userId; State = 'NotFound'; MethodCount = $null; ErrorCode = $res.code })
    return
}

# Only what a view reads is landed: the user, the type of the method and the date it was made. NOT landed, on purpose (data nobody reads is not collected, and these identify a person's
# contact or a device): the method id, its display name, the phone number and type, the e-mail address, and the whole method object. tests\Test-Collectors.ps1 fails if one comes back.
foreach ($m in $methods) {
    # '#microsoft.graph.phoneAuthenticationMethod' -> 'phoneAuthenticationMethod'
    $type = [string]$m['@odata.type']
    if ($type.StartsWith('#microsoft.graph.')) { $type = $type.Substring('#microsoft.graph.'.Length) }
    Write-MggRow -Table Entra_UserAuthMethod -Require MethodType -Row ([ordered]@{
        UserId = $userId; MethodType = $(if ($type) { $type } else { $null }); CreatedDateTime = $m['createdDateTime']
    })
}
Write-MggRow -Table Entra_UserAuthMethodVisit -Row ([ordered]@{ UserId = $userId; State = 'Active'; MethodCount = $methods.Count })